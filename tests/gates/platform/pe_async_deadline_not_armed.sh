#!/bin/sh
# tests/gates/platform/pe_async_deadline_not_armed.sh — 6.8.3
#
# ON WINDOWS async_with_timeout ANSWERS -1 WHEN ITS DEADLINE CANNOT BE ARMED, AND RUNS NOTHING.
#
# WHY. Its timer was made, set and waited for by a task of its own at that task's first run. When Windows refused one of
# the three, the task parked for ever: the wait had no deadline, and answered 1 when the other task was done, however late.
# lib/async_win.cyr arms it before any task runs now, as lib/async.cyr does.
#
# HOW. Nothing makes those three calls fail from outside, so each fails here in a copy of lib/: the call replaced by the 0
# it answers then. The probe's task counts its runs and is done at once, so without the repair the answer is 1. The PE
# build runs under wine (NOT hardware); concurrency/async_timeout_result.tcyr has the deadline itself on real Windows.
#
# Rows
#   P      the probe over lib/ as it is: 1, the task ran once
#   T1-T3  CreateWaitableTimerW, SetWaitableTimer, RegisterWaitForSingleObject refused: -1, the task did not run; then
#          joined, it runs and gives its result
# mutant: refusal_dropped lib/async_win.cyr async_with_timeout "if (armed < 0) { store64(sentinel + 16, TASK_DONE); return 0 - 1; }" => "" -> "T1 CreateWaitableTimerW refused"
# mutant: set_unchecked lib/async_win.cyr _async_timeout_arm "{ syscall(3, timer); return 0 - 1; }\n    var wh[8]" => "{ }\n    var wh[8]" -> "T2 SetWaitableTimer refused"
# mutant: running_task_kept lib/async_win.cyr async_with_timeout "    store64(rt + 40, prev);\n" => "" -> "T1 CreateWaitableTimerW refused"
# Exit 77: no wine. CHANGELOG [6.8.3]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=pe_async_deadline_not_armed
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$D/wp"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT

cat > "$D/probe.cyr" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/async.cyr"
var ran = 0;
fn body(x): i64 { ran = ran + 1; return x + 1; }
fn main() {
    alloc_init();
    var rt = async_new();
    var h = async_spawn(rt, &body, 41);
    var w = async_with_timeout(rt, h, 5000);
    print_num(w); println("");
    print_num(ran); println("");
    print_num(load64(rt + 40)); println("");
    print_num(task_join(rt, h)); println("");
    print_num(ran); println("");
    return 0;
}
var r = main();
sys_exit(r);
P
# _case <row> <old text of lib/async_win.cyr, or -> <new text> <what the probe prints>
_case() {
    rm -rf "$D/t"; mkdir "$D/t" && cp -R "$ROOT/lib" "$D/t/lib"
    if [ "$2" != - ]; then
        n=$(grep -cF -- "$2" "$D/t/lib/async_win.cyr" || true)
        [ "$n" = 1 ] || { bad "$1: the call to refuse stands $n times in lib/async_win.cyr"; return 0; }
        O="$2" N="$3" awk 'BEGIN { o = ENVIRON["O"]; w = ENVIRON["N"] }
            { i = index($0, o); if (i) $0 = substr($0, 1, i - 1) w substr($0, i + length(o)); print }' \
            "$ROOT/lib/async_win.cyr" > "$D/t/lib/async_win.cyr"
    fi
    rc=0; ( cd "$D/t" && CYRIUS_TARGET_WIN=1 "$CC" < "$D/probe.cyr" ) > "$D/p.exe" 2> "$D/err" || rc=$?
    [ "$rc" = 0 ] && [ -s "$D/p.exe" ] || { bad "$1: the PE build exits $rc: $(grep -m1 '^error' "$D/err" || true)"; return 0; }
    [ -z "${NOWINE:-}" ] || return 0
    rc=0
    ( cd "$D" && ulimit -c 0; WINEPREFIX="$WP" HOME="$D/home" XDG_CACHE_HOME="$D/home/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 120 wine p.exe < /dev/null > "$D/out" 2> /dev/null ) || rc=$?
    got=$(tr -d '\r' < "$D/out" | tr '\n' ' ' | cut -c1-120)
    if [ "$rc" = 0 ] && [ "$got" = "$4 " ]; then ok "$1: $got"; else bad "$1: exit $rc, printed '$got', want '$4 '"; fi
}
command -v wine > /dev/null 2>&1 || NOWINE=1
_case "P the deadline as it is" - - "1 1 0 42 1"
_case "T1 CreateWaitableTimerW refused" "var timer = syscall(0xF02E, 0, 1, 0);" "var timer = 0;" "-1 0 0 42 1"
_case "T2 SetWaitableTimer refused" "if ((syscall(0xF02F, timer, &due, 0, 0, 0, 0) & 0xFFFFFFFF) == 0)" "if (1 == 1)" "-1 0 0 42 1"
_case "T3 RegisterWaitForSingleObject refused" "if ((syscall(0xF02D, &wh, timer, &_async_win_timer_cb, ctx, 0 - 1, 8) & 0xFFFFFFFF) == 0)" "if (1 == 1)" "-1 0 0 42 1"
if [ -n "${NOWINE:-}" ] && [ "$GATE_FAILS" = 0 ]; then echo "SKIP: $G: no wine on PATH: the PE builds were not run"; exit 77; fi
if [ "$GATE_FAILS" = 0 ]; then echo "PASS: $G ($GATE_ROWS rows)"; exit 0; fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
