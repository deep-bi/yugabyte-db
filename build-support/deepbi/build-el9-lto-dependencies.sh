#!/usr/bin/env bash
set -euo pipefail

image=yugabyteci/yb_build_infra_almalinux9_x86_64:v2026-04-08T19_15_27
mkdir -p out/lto-dependencies
docker run --rm --user root \
  -v "$PWD/out/lto-dependencies:/archives" \
  -w "/opt/yb-build/thirdparty/${THIRDPARTY_NAME:?}" \
  -e THIRDPARTY_NAME -e THIRDPARTY_SHA "$image" bash -euc '
    git init --quiet
    git remote add origin https://github.com/yugabyte/yugabyte-db-thirdparty.git
    git fetch --depth 1 origin "${THIRDPARTY_SHA:?}"
    git checkout --detach FETCH_HEAD
    ./build_thirdparty.sh --toolchain=llvm21 --lto=full --skip-sanitizers --create-package \
      --cleanup-before-packaging --delete-build-dir-after
    install -m 0644 "../$THIRDPARTY_NAME.tar.gz" "../$THIRDPARTY_NAME.tar.gz.sha256" /archives/
  '
docker image rm "$image"
cd out/lto-dependencies
sha256sum --check "$THIRDPARTY_NAME.tar.gz.sha256"
