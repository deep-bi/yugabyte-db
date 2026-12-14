# DeepBI GitHub Actions

## Build and release

Run **DeepBI build and release** from the branch containing the workflow tools.
Set `release_tag` to an existing Git tag. The workflow builds that commit on
AlmaLinux 9 with Clang 21 and PAM, using the package version from `version.txt`.

- `full_lto` enables full LTO and adds 32 GiB of swap on the runner. The default
  build uses dynamic linking. A full-LTO build calls **DeepBI EL9 full-LTO
  dependencies** automatically. The first run for a pinned dependency revision
  builds and publishes the AlmaLinux 9 Clang 21 archive and checksum as a
  dependency prerelease, even when `publish_release` is off. Later runs reuse
  that archive. You can also run the dependency workflow manually ahead of time.
  The tagged PAM linker check must allow EL9's `libeconf` dependency.
- `publish_release` creates a new GitHub Release after the Rocky 9 smoke test
  passes and the workflow rechecks the tag. Use a tag that has no GitHub Release
  yet. Enable `prerelease` to mark it as a pre-release. Both options default to
  false.

The `deepbi-package-<run id>-<attempt>` artifact contains the EL9 tarball,
`build-manifest.json` and `SHA256SUMS`. The smoke job installs that tarball,
checks SQL reads and writes, and tests PAM login and wrong-password rejection
through direct YSQL and both Connection Manager authentication modes.

## Source tests

Run **DeepBI tests** from the branch to test. It builds C++ and Java once and
uploads a test bundle for one day. Each shard verifies the bundle checksum and
source commit before running tests.

The default run checks the restored build with one C++ test and one Java method.
Select `full_suite` to run 16 C++ shards and eight Java shards, up to four at a
time. Each Java class runs in one Maven invocation on one shard.
The C++ shards split the long `pgwrapper_pg_vector_index-test` by case.

## Troubleshooting

- For dependency failures, check `build.log` for the Maven Central HTTP status,
  curl exit code and selected repository. HTTP 429, server errors and transient
  connection failures select Google's Central mirror. Maven runs `validate`
  before C++ compilation. Java shards reuse the build's Maven settings.
- For memory or disk pressure, check `resources.log` in the build or shard
  diagnostics. For full-LTO link errors, check the selected third-party archive.
  For full LTO, check that the dependency prerelease exists for the database
  tag's pinned third-party revision.
- For test failures, open the shard's `test.log` and CTest or Surefire reports.
  For package smoke failures, check `smoke.log` and `daemon-logs/` in the
  Rocky 9 diagnostics. Diagnostic artifacts are retained for seven days.

## Local checks for workflow helpers

```bash
for script in build-support/deepbi/*.sh; do bash -n "$script" || exit 1; done
python3 -m unittest discover -s build-support/deepbi -p 'test_*.py'
git diff --check
```
