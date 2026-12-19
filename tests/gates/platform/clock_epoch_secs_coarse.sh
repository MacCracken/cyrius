#!/bin/sh
# clock_epoch_secs_coarse.sh — 6.7.22. Which Linux clock each epoch read asks the kernel for:
# clock_epoch_secs CLOCK_REALTIME_COARSE (5), clock_epoch_ns CLOCK_REALTIME (0)
# (issues/archived/2026-12-06-clock-epoch-secs-could-read-realtime-coarse.md). The two clocks agree to the
# second, so no value a program computes can tell which one was read: only the syscall can, and it is
# read here from `qemu-<arch> -strace`.
#
# AXES
#   1  x86_64: the probe's clock_epoch_secs issues id 5 once and id 0 never; its clock_epoch_ns id 0.
#   2  the same on aarch64, through ESYSXLAT's 228 -> 113 row.
#   3  cx: a raw clock_gettime of each wall-clock id (0, 5, 8, 11) through cxvm is the wall clock, and of
#      CLOCK_MONOTONIC (1) is not; and the cx build of clock_epoch_secs asks for id 0, so a .cyx built
#      here keeps its epoch on an older cxvm. The probe runs under a cxvm built from the tree.
#
# MUTATION LEDGER (each applied to a scratch copy of the tree, 2026-12-18, each RED):
#   1. chrono's Linux arm back on CLOCK_REALTIME                  -> axis 1
#   2. clock_epoch_ns on CLOCK_REALTIME_COARSE                    -> axis 1
#   3. cxvm serving only id 0 as wall time (6.7.21)               -> axis 3, id 5
#   4. chrono's CYRIUS_TARGET_CX arm deleted (cx asks for id 5)   -> axis 3, the source check
# An emulator that is absent makes the gate a named SKIP (77), never a PASS on the axes left.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
N=clock_epoch_secs_coarse
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $N: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $N: $1"; exit 1; }
SKIPS=0
[ -x "$CC" ] || fail "no compiler at $CC"
build() { # compiler source output
    rc=0; "$1" < "$2" > "$3" 2> "$3.err" || rc=$?
    { [ "$rc" = 0 ] && [ -s "$3" ]; } || fail "$2 does not build (rc $rc): $(grep -m1 '^error' "$3.err" || true)"
    chmod +x "$3"
}

# The mark splits the trace: what comes before it is clock_epoch_secs, what comes after clock_epoch_ns.
cat > "$T/p.cyr" <<'CYR'
include "lib/chrono.cyr"
var s = clock_epoch_secs();
sys_write(1, "MARK\n", 5);
var n = clock_epoch_ns();
if (s < 1700000000 || n < 1700000000000000000) { syscall(SYS_EXIT, 3); }
syscall(SYS_EXIT, 0);
CYR
trace() { # axis label, qemu, binary
    if ! command -v "$2" > /dev/null 2>&1; then echo "  axis $1: SKIP — $2 is not installed"; SKIPS=$((SKIPS + 1)); return 0; fi
    rc=0; timeout 60 "$2" -strace "$3" > "$T/tr" 2>&1 || rc=$?
    [ "$rc" = 0 ] || fail "axis $1: the probe exited $rc under $2 (3: not an epoch)"
    awk '/MARK/ { m = 1 } /clock_gettime\(/ { c = $0; sub(/.*clock_gettime\(/, "", c); sub(/,.*/, "", c); print (m ? "ns " : "secs ") c }' "$T/tr" > "$T/ids"
    printf '%s\n' 'secs CLOCK_REALTIME_COARSE' 'ns CLOCK_REALTIME' > "$T/want"
    sed 's/ 5$/ CLOCK_REALTIME_COARSE/; s/ 0$/ CLOCK_REALTIME/' "$T/ids" > "$T/got"
    cmp -s "$T/want" "$T/got" || fail "axis $1: want clock_epoch_secs on CLOCK_REALTIME_COARSE and clock_epoch_ns on CLOCK_REALTIME, one read each; the kernel saw: $(tr '\n' ';' < "$T/got")"
    echo "  axis $1: clock_epoch_secs reads CLOCK_REALTIME_COARSE, clock_epoch_ns CLOCK_REALTIME"
}
build "$CC" "$T/p.cyr" "$T/x86"
trace "1 (x86_64)" qemu-x86_64 "$T/x86"
build "$CC" src/main_aarch64.cyr "$T/cca"
build "$T/cca" "$T/p.cyr" "$T/a64"
trace "2 (aarch64)" qemu-aarch64 "$T/a64"

build "$CC" src/main_cx.cyr "$T/ccx"
build "$CC" programs/cxvm.cyr "$T/cxvm"
# Exit 0, or the first wall-clock id that did not answer an epoch, or 100 when id 1 did.
cat > "$T/ids.cyr" <<'CYR'
include "lib/syscalls.cyr"
var ts[16];
fn wall(clk): i64 {
    store64(&ts, 0);
    if (syscall(228, clk, &ts) != 0) { return 0; }
    return load64(&ts) > 1700000000;
}
fn main(): i64 {
    if (wall(0) == 0) { return 99; }
    if (wall(5) == 0) { return 5; }
    if (wall(8) == 0) { return 8; }
    if (wall(11) == 0) { return 11; }
    if (wall(1) == 1) { return 100; }
    return 0;
}
var r = main();
sys_exit(r);
CYR
build "$T/ccx" "$T/ids.cyr" "$T/ids.cyx"
rc=0; timeout 60 "$T/cxvm" < "$T/ids.cyx" > /dev/null 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "axis 3: cxvm serves a wall-clock id from the wrong clock (exit $rc: 99 = id 0, 5 / 8 / 11 = that id is not wall time, 100 = CLOCK_MONOTONIC is)"
# An older cxvm is what this arm is for, so it is the source that is read, not a run.
awk '/^fn clock_epoch_secs\(\)/ { f = 1 } f && /#ifdef CYRIUS_TARGET_CX/ { c = 1; next } c && /#endif/ { exit } c { print } f && /^}/ { exit }' lib/chrono.cyr > "$T/cxarm"
grep -q 'syscall(228, CLOCK_REALTIME, &ts);' "$T/cxarm" \
    || fail "axis 3: clock_epoch_secs's CYRIUS_TARGET_CX arm does not ask for CLOCK_REALTIME — a .cyx on a cxvm before 6.7.22 would read its host's uptime as the epoch"
echo "  axis 3: cxvm serves ids 0, 5, 8 and 11 as wall time and 1 as monotonic; the cx build asks for id 0"

if [ "$SKIPS" -gt 0 ]; then echo "SKIP: $N — $SKIPS axis(es) above could not run (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $N — clock_epoch_secs reads the coarse wall clock on x86_64 and aarch64 Linux, and cx guests keep wall time"
exit 0
