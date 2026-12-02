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
# TODO: restore Maven after C++ compilation once the build is stable
bash /ci/check_maven.sh /out
lto_flag=--no-lto
if [[ ${FULL_LTO:-false} == true ]]; then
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
python3 - "$source_sha" "$base_version" "$build_number" "$asset" "$RELEASE_TAG" "$build_args" <<'PY'
import json
import pathlib
import sys

sha, version, build_number, asset, release_tag, build_args = sys.argv[1:]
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
    'thirdparty_url': pathlib.Path('build/latest/thirdparty_url.txt').read_text().strip(),
    'version_metadata': metadata,
}
pathlib.Path('/out/assets/build-manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
PY
cd /out/assets
sha256sum "$asset" build-manifest.json > SHA256SUMS
