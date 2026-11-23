#!/bin/bash
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Runs one heavy command (a bun emit, a C build, a test lane, a benchmark run) so
# that the shared 16 GB machine is not driven out of memory:
#   - one heavy command at a time machine-wide (a lockf lock shared by all agents);
#   - before starting, waits until free + inactive memory is at least the cap plus
#     HEADROOM_MB (other sessions on the machine use several GB at times);
#   - runs under supgen-bend/limit: a timeout and a resident-memory cap on the
#     process group (default 4096 MB).
# usage: heavy.sh SECONDS [MEGABYTES] -- command...
set -u
LOCK=${HEAVY_LOCK:-/private/tmp/bend-opt/timing.lock}
LIMIT=${HEAVY_LIMIT:-$HOME/Software/supgen-bend/limit}
HEADROOM_MB=${HEADROOM_MB:-3072}

avail_mb() {
  vm_stat | awk '
    /page size of/       { ps = $8 }
    /^Pages free/        { f = $3 + 0 }
    /^Pages inactive/    { i = $3 + 0 }
    /^Pages speculative/ { s = $3 + 0 }
    END { print int((f + i + s) * ps / 1048576) }'
}

if [ "${1:-}" = "--locked" ]; then
  shift; secs=$1; mb=$2; shift 2
  need=$((mb + HEADROOM_MB)); waited=0
  while :; do
    a=$(avail_mb)
    [ "$a" -ge "$need" ] && break
    [ $waited -eq 0 ] && echo "heavy.sh: waiting for ${need} MB free (have ${a} MB)" >&2
    sleep 5; waited=$((waited + 5))
    if [ $waited -ge 1800 ]; then echo "heavy.sh: gave up after 30 min waiting for memory" >&2; exit 75; fi
  done
  exec "$LIMIT" "$secs" "$mb" "$@"
fi

secs=$1; shift
mb=4096
if [ "${1:-}" != "--" ]; then mb=$1; shift; fi
[ "${1:-}" = "--" ] && shift
mkdir -p "$(dirname "$LOCK")"
exec lockf "$LOCK" "$0" --locked "$secs" "$mb" "$@"
