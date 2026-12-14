# use the dependency revision pinned by the database source
thirdparty_sha=$(sed -n 's/^sha: //p' "${1:?archive metadata required}")
if [[ ! $thirdparty_sha =~ ^[0-9a-f]{40}$ ]]; then
  echo "Invalid third-party revision in $1" >&2
  return 1
fi
thirdparty_tag="thirdparty-${thirdparty_sha}-almalinux9-x86_64-clang21-full-lto"
thirdparty_name="yugabyte-db-${thirdparty_tag}"
