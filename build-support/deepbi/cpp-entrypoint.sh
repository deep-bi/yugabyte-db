#!/usr/bin/env bash
set -euo pipefail

# Docker's init and this shell must leave the parent before it can delegate CPU
group=$(sed -n 's/^0:://p' /proc/self/cgroup)
if [[ $group != /*.slice/docker-*.scope || ! -w /sys/fs/cgroup$group/cgroup.procs ]]; then
  echo "C++ tests require a writable Docker scope on cgroup v2 with systemd" >&2
  exit 1
fi
cd "/sys/fs/cgroup$group"
mkdir supervisor yb-unit-test
echo 1 > supervisor/cgroup.procs
echo $$ > supervisor/cgroup.procs
echo +cpu > cgroup.subtree_control
echo +cpu > yb-unit-test/cgroup.subtree_control
# allow ybci to move its own processes between the two siblings
chown ybci cgroup.procs yb-unit-test

cd /src
export HOME=/home/ybci
exec setpriv --reuid=ybci --regid=ybci --init-groups "$@"
