#!/usr/bin/env bash
set -euo pipefail
cd /src

source_sha=$(git rev-parse HEAD)
[[ $source_sha == "${SOURCE_SHA:?source SHA required}" ]]
[[ $(git rev-parse "refs/tags/$RELEASE_TAG^{commit}") == "$source_sha" ]]
[[ -z $(git status --porcelain --untracked-files=no) ]]
version=$(tr -d '\r\n' < version.txt)
IFS=- read -r base_version build_number <<< "$version"
build_number=${build_number:-PRE_RELEASE}
mkdir -p /out/assets

{
  cat /etc/os-release
  python3 --version
  cmake --version
  rustc --version
  cargo --version
  java -version
} > /out/tool-versions.txt 2>&1

# resolve Maven build extensions before spending time on C++ compilation
bash /ci/check_maven.sh
lto_flag=--no-lto
thirdparty_url=
if [[ ${FULL_LTO:-false} == true ]]; then
  # check the tag's allowlist against this image before the expensive build
  build-support/check_lto_dependencies.sh --with-pam /usr/lib64/libpam.so.0
  source /ci/el9-lto-archive.sh build-support/thirdparty_archives.yml
  (
    cd /out/lto-dependencies
    sha256sum --check "$thirdparty_name.tar.gz.sha256"
    mkdir -p /opt/yb-build/thirdparty
    tar -xzf "$thirdparty_name.tar.gz" -C /opt/yb-build/thirdparty
  )
  export YB_THIRDPARTY_DIR="/opt/yb-build/thirdparty/$thirdparty_name"
  [[ -d "$YB_THIRDPARTY_DIR/installed" ]]
  export YB_DOWNLOAD_THIRDPARTY=0
  thirdparty_url="https://github.com/yugabyte/yugabyte-db-thirdparty/tree/$thirdparty_sha"
  lto_flag=--full-lto
fi
build_args="--clang21 $lto_flag --with-pam -j4"
YB_RELEASE_BUILD_NUMBER="$build_number" ./yb_release \
  --force --build release \
  --save_release_path_to_file /out/package-path.txt \
  --build_args="$build_args"

# use the path returned by the packager rather than reconstructing its filename
package=$(cat /out/package-path.txt)
[[ -f $package ]]
asset="yugabyte-${version}-el9-x86_64.tar.gz"
mv -- "$package" "/out/assets/$asset"
python3 - "$source_sha" "$base_version" "$build_number" "$asset" "$RELEASE_TAG" \
  "$build_args" "$thirdparty_url" <<'PY'
import json
import pathlib
import sys

sha, version, build_number, asset, release_tag, build_args, thirdparty_url = sys.argv[1:]
if not thirdparty_url:
    thirdparty_url = pathlib.Path('build/latest/thirdparty_url.txt').read_text().strip()
metadata = json.loads(pathlib.Path('build/latest/version_metadata.json').read_text())
assert metadata['git_hash'] == sha, metadata
assert metadata['version_number'] == version, metadata
assert metadata['build_number'] == build_number, metadata
manifest = {
    'source_sha': sha,
    'release_tag': release_tag,
    'asset': asset,
    'build_os': 'almalinux:9',
    'build_args': build_args,
    'thirdparty_url': thirdparty_url,
    'version_metadata': metadata,
}
pathlib.Path('/out/assets/build-manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
PY
cd /out/assets
sha256sum "$asset" build-manifest.json > SHA256SUMS
