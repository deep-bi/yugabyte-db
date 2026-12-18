# DeepBI GitHub Actions

## Build and release

Run **DeepBI build and release** from the branch containing the workflow tools.
Set `release_tag` to an existing Git tag that has no GitHub Release yet.
The workflow builds that commit on AlmaLinux 9 with Clang 21 and PAM, using
the package version from `version.txt`. After the Rocky 9 smoke test passes,
the workflow rechecks the tag, verifies the package and publishes a new GitHub
Release.

- `full_lto` enables full LTO and adds 32 GiB of swap on the runner. The default
  build uses dynamic linking. The build job restores the pinned AlmaLinux 9
  Clang 21 dependencies from the Actions cache. On a cache miss it compiles
  them, verifies the archive, and saves it before starting the database build.
  The tagged PAM linker check must allow EL9's `libeconf` dependency.
- Enable `prerelease` to mark the release as a pre-release. It defaults to false.

The `deepbi-package-<run id>-<attempt>` artifact contains the EL9 tarball,
`build-manifest.json` and `SHA256SUMS`. The smoke job installs that tarball,
checks SQL reads and writes, and tests PAM login and wrong-password rejection
through direct YSQL and both Connection Manager authentication modes.

## Source tests

Run **DeepBI tests** from the branch to test. It builds C++ and Java once and
uploads a test bundle for one day. Each shard verifies the bundle checksum and
source commit before running tests.

Every run uses 16 C++ shards and eight Java shards, up to four at a time.
Each Java class runs in one Maven invocation with a 60-minute fork timeout and
a 1 GiB server log limit. Individual JUnit timeouts still apply.
The C++ shards split the long `pgwrapper_pg_vector_index-test` by case.
They use Docker with the systemd cgroup v2 driver. Each shard mounts its own
writable slice for per-test CPU limits and lets `gdb` and `strace` attach to
processes in the container.

## Troubleshooting

- For dependency failures, check `build.log` for the Maven Central HTTP status,
  curl exit code and selected repository. HTTP 429, server errors and transient
  connection failures select Google's Central mirror. Maven runs `validate`
  before C++ compilation. Java shards reuse the build's Maven settings.
- For memory or disk pressure, check `resources.log` in the build or shard
  diagnostics. For full-LTO dependency build failures, the **Build full-LTO
  dependencies** step shows the last 200 lines. The build diagnostics contain
  the full `lto-dependencies.log`. Check `build.log` for archive checksum
  failures during the database build.
- For test failures, open the shard's `test.log` and CTest or Surefire reports.
  For package smoke failures, check `smoke.log` and `daemon-logs/` in the
  Rocky 9 diagnostics. Diagnostic artifacts are retained for seven days.

## Local checks for workflow helpers

```bash
for script in build-support/deepbi/*.sh; do bash -n "$script" || exit 1; done
python3 -m unittest discover -s build-support/deepbi -p 'test_*.py'
git diff --check
```
