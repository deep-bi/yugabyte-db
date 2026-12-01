#!/usr/bin/env bash
set -euo pipefail
suite=${TEST_SUITE:-all}
shard=${TEST_SHARD_INDEX:-1}
shard_count=${TEST_SHARD_COUNT:-1}
case "$suite" in
  all|cpp|java|probe) ;;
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
common=(release --clang21 --with-pam --with-odyssey -j4)
if [[ ${1:-} == --prebuilt ]]; then
  # Java tests also start servers from the native build
  cmp /out/source-sha.txt build/cpp-test-source-sha.txt
else
  bash /ci/prepare-tests.sh "$suite"
fi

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
if [[ $suite == probe ]]; then
  cpp_test=ann_methods_index_merge-test
  ./yb_build.sh "${common[@]}" --skip-build --ctest-args \
    "-R ^$cpp_test$ --no-tests=error --output-on-failure --output-junit /out/ctest.xml" || status=1
elif [[ $suite != java ]]; then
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
      "--parallel 1 -I /out/ctest-indices.txt --output-on-failure --no-tests=error --output-junit /out/ctest.xml" \
      || status=1
  fi
  if [[ -n $split_test ]]; then
    run_vector_shard "$split_test" "$vector_binary" || status=1
  fi
fi

if [[ $suite == cpp ]]; then
  exit "$status"
fi
if [[ ${1:-} == --prebuilt ]]; then
  cmp /out/source-sha.txt build/java-test-source-sha.txt
  cp build/maven-settings.xml "$HOME/.m2/settings.xml"
fi
if [[ $suite == probe ]]; then
  java_test='org.yb.pgsql.TestPgSelect#testWhereClause'
  if ! grep -Fxq "$java_test" build/latest/java_test_list.txt; then
    echo "Java probe missing from collected tests: $java_test" >&2
    exit 1
  fi
  printf '%s\n' "$java_test" > /out/java-test-list-shard.txt
else
  [[ -s build/latest/java_test_list.txt ]]
  cp build/latest/java_test_list.txt /out/java-test-list.txt
  sed '/^[[:space:]]*$/d' /out/java-test-list.txt | LC_ALL=C sort -u \
    > /out/java-test-list-sorted.txt
  awk -v shard="$shard" -v count="$shard_count" '(NR - 1) % count == shard - 1' \
    /out/java-test-list-sorted.txt > /out/java-test-list-shard.txt
  [[ -s /out/java-test-list-shard.txt ]]
fi

YB_TEST_ARTIFACT_LIST_PATH=$(mktemp)
export YB_TEST_ARTIFACT_LIST_PATH
trap 'rm -f "$YB_TEST_ARTIFACT_LIST_PATH"' EXIT
while IFS= read -r test_method; do
  # --java-test enables the Java build, so --skip-build must follow it
  ./yb_build.sh "${common[@]}" --java-test "$test_method" --skip-build || status=1
done < /out/java-test-list-shard.txt
python3 /ci/check_reports.py "$YB_TEST_ARTIFACT_LIST_PATH" || status=1
exit "$status"
