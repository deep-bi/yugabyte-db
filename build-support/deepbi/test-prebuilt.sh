#!/usr/bin/env bash
set -euo pipefail
suite=$TEST_SUITE
shard=$TEST_SHARD_INDEX
shard_count=$TEST_SHARD_COUNT
case "$suite" in
  cpp|java) ;;
  *) echo "Unknown test suite: $suite" >&2; exit 2 ;;
esac
if [[ ! $shard =~ ^[1-9][0-9]*$ || ! $shard_count =~ ^[1-9][0-9]*$ ]] ||
   (( shard > shard_count )); then
  echo "Invalid test shard: $shard/$shard_count" >&2
  exit 2
fi
cd /src
# match the container's hard core limit
export YB_TEST_ULIMIT_CORE=0
git rev-parse HEAD > /out/source-sha.txt
printf '%s\n' "$suite" > /out/test-suite.txt
printf '%s/%s\n' "$shard" "$shard_count" > /out/test-shard.txt
common=(release --clang21 --with-pam -j4)
cmp /out/source-sha.txt build/test-source-sha.txt

run_vector_shard() {
  local test_name=$1 binary=$2 filter
  # use the same test wrapper to enumerate and run parameterized cases
  YB_LIST_TESTS_ONLY=1 ./yb_build.sh "${common[@]}" --cxx-test "$test_name" --skip-build \
    > /out/vector-index-inventory.log || return 1
  python3 /ci/select_cpp_tests.py gtest /out/vector-index-inventory.log "$shard" "$shard_count" \
    "tests-pgwrapper/$binary" > /out/vector-index-cases.txt || return 1
  if [[ ! -s /out/vector-index-cases.txt ]]; then
    if [[ -s /out/ctest-indices.txt ]]; then
      return 0
    fi
    echo "No C++ tests in shard $shard/$shard_count" >&2
    return 1
  fi
  filter=$(paste -sd: /out/vector-index-cases.txt) || return 1
  ./yb_build.sh "${common[@]}" --cxx-test "$test_name" --gtest-filter "$filter" --skip-build
}

status=0
if [[ $suite == cpp ]]; then
  # RocksDB file IDs require FS_IOC_GETVERSION on the runner's filesystem
  export TEST_IOCTL_FRIENDLY_TMPDIR=/src/build
  export YB_TEST_TMP_BASE_DIR=/src/build
  ctest --test-dir build/latest --show-only=json-v1 > /out/ctest-tests.json
  vector_binary=pg_vector_index-test
  split_test=$(python3 /ci/select_cpp_tests.py ctest /out/ctest-tests.json "$shard" "$shard_count" \
    "pgwrapper_$vector_binary" /out/ctest-indices.txt)
  if [[ -s /out/ctest-indices.txt ]]; then
    ctest --test-dir build/latest --show-only -I /out/ctest-indices.txt > /out/ctest-list.txt
    if grep -Eq 'Test +#[0-9]+: util_net_util-test$' /out/ctest-list.txt; then
      # serve chronyc over the container's unix socket without adjusting the host clock
      chronyd -U -x 'user ybci' 'port 0' 'cmdport 0' &&
        chronyc tracking && chronyc sourcestats || status=1
    fi
    ./yb_build.sh "${common[@]}" --skip-build --ctest-args \
      "--parallel 2 -I /out/ctest-indices.txt --output-on-failure --no-tests=error --output-junit /out/ctest.xml" \
      || status=1
  fi
  if [[ -n $split_test ]]; then
    run_vector_shard "$split_test" "$vector_binary" || status=1
  fi
  exit "$status"
fi

cp build/maven-settings.xml "$HOME/.m2/settings.xml"
[[ -s build/latest/java_test_list.txt ]]
cp build/latest/java_test_list.txt /out/java-test-list.txt
sed -e '/^[[:space:]]*$/d' -e 's/#.*//' /out/java-test-list.txt | LC_ALL=C sort -u \
  > /out/java-test-list-sorted.txt
awk -v shard="$shard" -v count="$shard_count" '(NR - 1) % count == shard - 1' \
  /out/java-test-list-sorted.txt > /out/java-test-list-shard.txt
[[ -s /out/java-test-list-shard.txt ]]

YB_TEST_ARTIFACT_LIST_PATH=$(mktemp)
export YB_TEST_ARTIFACT_LIST_PATH
trap 'rm -f "$YB_TEST_ARTIFACT_LIST_PATH"' EXIT
# all methods in a class share the same fork and log budget
export YB_JAVA_TEST_MAX_ALLOWED_LOG_BYTES=$((1024 * 1024 * 1024))
common+=(--java-test-args -Dyb.forked.test.process.timeout.sec=3600)
while IFS= read -r java_test; do
  # --java-test enables the Java build, so --skip-build must follow it
  ./yb_build.sh "${common[@]}" --java-test "$java_test" --skip-build || status=1
done < /out/java-test-list-shard.txt
python3 /ci/check_reports.py "$YB_TEST_ARTIFACT_LIST_PATH" || status=1
exit "$status"
