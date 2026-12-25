#!/bin/sh
# async_wait_fd_deadline.sh — a park with a deadline (6.7.21): async_wait_fd_ms /
# async_wait_writable_ms / async_wait_rw_ms park the running task until its fd is ready or `ms`
# milliseconds pass, and async_timed_out(rt) tells the woken task which. The reactor waits no longer
# than the soonest parked deadline, wakes that task at it and takes its fd out of the set unless
# another task still waits on it — no sentinel task, nothing allocated per park. On Windows every
# socket wait parks (6.7.21's a9), on AFD poll; agnos keeps blocking (the _ms parks are its no-op
# park, async_timed_out 0).
#
# ⛔ WHY. Through 6.7.20 async_wait_fd / async_wait_writable took no time: with no task ready the
# epoll reactor waited with no limit (`_async_poll(rt, 0 - 1)`) and the kqueue one with a null
# timeout, so a task parked on a quiet socket was never woken — a cooperative server could not give
# a connection its own idle timer (issues/archived/2026-12-08-async-has-no-park-with-a-deadline.md, filed from
# sandhi's run_async audit). On Windows async_wait_fd answered 0 without parking, so a
# poll-structured task finished at its first return.
#
# ROWS
#   G1  x86_64 Linux: tests/tcyr/crossos/async_wait_fd_deadline.tcyr under timeout(1), `<N> passed,
#       0 failed` with N at its floor (99) — D1 - D15, D17, D18 (the file's header names them; D12 the plain
#       async_wait_writable / async_wait_rw parks and async_wait_rw_ms, on a full socket; D13 twelve
#       sockets ready before their deadlines, looked at after them; D14 a regular file at its end; D15 an
#       interval's ticks beside a park that expires, 6.8.2; D17 two directions of one socket, D18 a park
#       longer than the clock can count to, 6.8.4)
#   G2  aarch64 Linux under qemu-aarch64 (a named SKIP without it): the same, floor 99
#   G3  Windows under wine (a named SKIP without it): the same built for PE, floor 100 (D5 (a) skips
#       by name there: a cancelled AFD poll drains through the port; D15 has two rows more)
#   G4  cx (cycc_cx + cxvm from this tree): the file builds and runs its named SKIP (cxvm serves no
#       epoll wait) — an assert_skip, graded '0 failed, 1+ skipped' — exit 0
#   G5  agnos: a probe that parks with the three _ms forms and asks async_timed_out builds for agnos
#       (CYRIUS_TARGET_AGNOS=1) — the surface links there (the arm answers 0: no reactor)
# Every other host target runs the same .tcyr on its hardware (the cross-OS legs: ecb, ach, cass, pi).
# The Macs run 103: D14 has a row more there, and D16 is theirs.
#
# MUTANTS (6.7.21 async Y2, 2026-12-14, wine 11.23; each in a scratch copy of the tree):
#   lib/async.cyr's step polls with -1 again and      RED G1 G2 — D1 - D6, D9 FAIL (each bounded by
#   never expires (no deadline)                       async_with_timeout), D7's bare async_run hangs (124)
#   lib/async.cyr's expiry leaves the fd registered   RED G1 G2 — D5 (a): EPOLL_CTL_DEL answers 0, the
#   (no _async_fd_rearm)                              timed-out fd still in the set (want -ENOENT)
#   lib/async.cyr's expiry DELs the fd whatever       RED G1 G2 — D9: the plain park on the same socket
#   waits on it                                       is never woken (13 where 132)
#   lib/async_win.cyr's async_wait_fd back to the     RED G3 — D8: async_with_timeout answers 1, the task
#   no-op park (return 0)                             finished at its first return
#   lib/async_macos.cyr's poll back to a null         D1 - D6, D9 RED on ecb (the .tcyr by hand there;
#   timeout, no expiry                                D7's bare async_run hangs: alarm 142)
#   lib/async_macos.cyr's expiry leaves the filter    D5 (a) RED on ecb (EV_DELETE answers 0, want
#   (no _async_kev_unregister)                        -ENOENT)
#   lib/async_agnos.cyr without async_timed_out       RED G5 (a reachable undefined function)
#   lib/async.cyr's _async_retire back to an          RED G1 G2 — D10: the second waiter on the socket
#   unconditional EPOLL_CTL_DEL (6.7.20)              is never woken (async_with_timeout 0 after 3 s)
#   lib/async_win.cyr with a poll per task (no        D9 D10 RED on cass (51 / 6: the survivor's poll,
#   record shared by a socket's waiters)              issued second, is never completed); G3 green —
#                                                     wine completes both polls
#   the three arms' _async_step without the current-  RED G1 G2 G3 — D11: outside a task after a run
#   task slot put back (6.7.20)                       async_timed_out answers 1, a park 0 (the DONE
#                                                     task re-parked)
#   lib/async_win.cyr's async_wait_writable /         RED G3 — D12 (a) (b): async_with_timeout answers 1,
#   async_wait_rw / async_wait_rw_ms and lib/async.   the task finished at its first return; (c) (d):
#   cyr's async_wait_rw / async_wait_rw_ms as the     no wake, no async_timed_out (64 / 6 under wine
#   no-op park (return 0; 6.7.21 review)              and on cass); RED G1 G2 — D12 (b) (c) (d) (66 / 5)
#   the three arms' expiry back to timed_out 1 for    RED G1 G2 — D13 (a) (b) (c): 4 of 12 timed out, on
#   every park past its deadline (6.8.1)              ecb and ach too; RED G3 — 11 of 12, on cass too
#                                                     (Linux's also in tests/data/mutants/async_park.txt)
#   lib/async_macos.cyr's expiry asks poll(2) about   D14 RED on ecb and ach: a file at its end never
#   the fd (6.8.2's first form)                       times out
#   lib/async_macos.cyr's expiry drains nothing       D13 (a) (b) (c) RED on ecb and ach
#   lib/async_macos.cyr's expiry polls while a batch  D16 RED on ecb and ach: the step never returns
#   is full
# The Windows arm's, replayed under wine (`cyrius run programs/dev/mutate.cyr <this file>`), 6.8.2:
# mutant: win_expiry_drains_nothing lib/async_win.cyr _asw_expire "while (_asw_drain(rt) == 1) { continue; }" => "" -> "D13 (a) of twelve readable sockets, none timed out"
# mutant: win_drain_stops_at_the_mark lib/async_win.cyr _asw_drain "if (k == _ASW_TOOK_POLL) { polls = 1; }" => "" -> "D13 (d) each writer beside a quiet reader is woken as ready"
# mutant: win_file_park_said_parked lib/async_win.cyr _asw_wait "if (_asw_rec_update(rt, rec) < 0) { return 0 - 1; }" => "_asw_rec_update(rt, rec);" -> "D14 Windows: AFD takes no file, the park is refused"
# mutant: win_ticks_merged lib/async_win.cyr _asw_take "store64(lpov + 104, load64(lpov + 104) + 1);" => "" -> "D15 Windows: ... for ticks that were waiting, not new ones"
# mutant: win_ticks_never_posted lib/async_win.cyr _async_interval_task "if (load64(ctx + 104) > 0) {" => "if (load64(ctx + 104) < 0) {" -> "D15 Windows: ... for ticks that were waiting, not new ones"
# mutant: win_cancelled_interval_goes_on lib/async_win.cyr _async_interval_task "var tok = load64(ctx + 80);" => "var tok = 0;" -> "D15 ... and is called no more"
# Exit 77 = something could not run (no compiler at $CC, no timeout(1), a leg without its qemu-aarch64 or wine);
# never a SKIP line with exit 0 (6.7.22: the legs' were).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
G=async_wait_fd_deadline
TC=tests/tcyr/crossos/async_wait_fd_deadline.tcyr
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wp"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true
[ -f "$TC" ] || { echo "FAIL: $G — $TC is missing"; exit 1; }

pass=0; fail=0; skips=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }

# _grade NAME DIR RC FLOOR — the .tcyr's summary in DIR/out: exit 0, `<N> passed, 0 failed`, N >= FLOOR.
_grade() {
    sl=$(tr -d '\r' < "$2/out" | grep -E '^[0-9]+ passed, [0-9]+ failed' | tail -1) || sl=""
    np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
    nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
    if [ "$3" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge "$4" ]; then ok
    else bad "$1: exit $3, '$sl' (want $4+ passed, 0 failed): $(tr -d '\r' < "$2/out" | grep -m4 FAIL | tr '\n' ' ')"; fi
}

# A target whose only row is its named SKIP: exit 0, '0 passed, 0 failed, N skipped' with N >= 1 — an
# assert_skip, which a passing row must not stand in for (tcyr_no_tautological_asserts.sh). CHANGELOG [6.7.21]
_grade_skip() {
    sl=$(tr -d '\r' < "$2/out" | grep -E '^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' | tail -1) || sl=""
    nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
    ns=$(printf '%s\n' "$sl" | sed -n 's/^.* failed, \([0-9][0-9]*\) skipped.*/\1/p')
    if [ "$3" = 0 ] && [ "$nf" = 0 ] && [ -n "$ns" ] && [ "$ns" -ge 1 ]; then ok
    else bad "$1: exit $3, '$sl' (want 0 failed, 1+ skipped)"; fi
}

# G1 — x86_64 Linux.
mkdir -p "$T/g1"
"$CC" < "$TC" > "$T/g1/t" 2> "$T/g1/build"; chmod +x "$T/g1/t"
if [ -s "$T/g1/t" ]; then
    rc=0; ( cd "$T/g1" && timeout 120 ./t > out 2>&1 ) || rc=$?
    _grade "G1 x86_64 Linux" "$T/g1" "$rc" 99
else bad "G1: $TC does not build: $(grep -m2 error "$T/g1/build" | tr '\n' ' ')"; fi

# G2 — aarch64 Linux under qemu-aarch64.
if ! command -v qemu-aarch64 >/dev/null 2>&1; then
    echo "  SKIP: G2 (no qemu-aarch64 on PATH) — pi runs $TC"; skips=$((skips + 1))
else
    mkdir -p "$T/g2"
    "$CC" < src/main_aarch64.cyr > "$T/cycc_a64" 2> "$T/g2/eb"; chmod +x "$T/cycc_a64"
    if [ ! -s "$T/cycc_a64" ]; then bad "G2: cannot build the aarch64 compiler from this tree"
    else
        "$T/cycc_a64" < "$TC" > "$T/g2/t" 2> "$T/g2/build"; chmod +x "$T/g2/t"
        if [ -s "$T/g2/t" ]; then
            rc=0; ( cd "$T/g2" && timeout 120 qemu-aarch64 ./t > out 2>&1 ) || rc=$?
            _grade "G2 aarch64 (qemu-aarch64)" "$T/g2" "$rc" 99
        else bad "G2: $TC does not build for aarch64: $(grep -m2 error "$T/g2/build" | tr '\n' ' ')"; fi
    fi
fi

# G3 — Windows under wine.
if ! command -v wine >/dev/null 2>&1; then
    echo "  SKIP: G3 (no wine on PATH) — cass runs $TC"; skips=$((skips + 1))
else
    mkdir -p "$T/g3" "$WP" "$T/whome"
    CYRIUS_TARGET_WIN=1 "$CC" < "$TC" > "$T/g3/t.exe" 2> "$T/g3/build" || true
    if [ ! -s "$T/g3/t.exe" ]; then bad "G3: the PE build of $TC produced no binary: $(grep -m2 error "$T/g3/build" | tr '\n' ' ')"
    else
        rc=0
        ( cd "$T/g3" && WINEPREFIX="$WP" HOME="$T/whome" XDG_CACHE_HOME="$T/whome/.cache" WINEDEBUG=-all \
            timeout 240 wine ./t.exe > out 2>&1 ) || rc=$?
        _grade "G3 Windows (wine)" "$T/g3" "$rc" 100
    fi
fi

# G4 — cx: the file builds for cx and its named SKIP runs.
mkdir -p "$T/g4"
"$CC" < src/main_cx.cyr > "$T/cycc_cx" 2> "$T/g4/eb1"; chmod +x "$T/cycc_cx"
"$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/g4/eb2"; chmod +x "$T/cxvm"
if [ ! -s "$T/cycc_cx" ] || [ ! -s "$T/cxvm" ]; then bad "G4: cannot build cycc_cx / cxvm from this tree"
else
    "$T/cycc_cx" < "$TC" > "$T/g4/t.cyx" 2> "$T/g4/build"
    if [ -s "$T/g4/t.cyx" ]; then
        rc=0; ( cd "$T/g4" && timeout 60 "$T/cxvm" < t.cyx > out 2>&1 ) || rc=$?
        if grep -q 'cx: SKIP' "$T/g4/out"; then _grade_skip "G4 cx (cxvm)" "$T/g4" "$rc"
        else bad "G4 cx: no named SKIP line (exit $rc): $(head -c 300 "$T/g4/out" | tr '\n' ' ')"; fi
    else bad "G4: $TC does not build for cx: $(grep -m2 error "$T/g4/build" | tr '\n' ' ')"; fi
fi

# G5 — agnos: the surface links.
mkdir -p "$T/g5"
cat > "$T/g5/p.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/async.cyr"
var _r = 0;
fn _task(rt): i64 {
    _r = async_wait_fd_ms(rt, 0, 10) + async_wait_writable_ms(rt, 1, 10) + async_wait_rw_ms(rt, 1, 10);
    return _r + async_timed_out(rt);
}
alloc_init();
var rt = async_new();
async_spawn(rt, &_task, rt);
async_run(rt);
syscall(60, _r);
EOF
( cd "$ROOT" && CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/g5/p.cyr" > "$T/g5/p" 2> "$T/g5/build" ) || true
if [ -s "$T/g5/p" ] && ! grep -q 'undefined' "$T/g5/build"; then ok
else bad "G5 agnos: the _ms parks do not link: $(grep -m3 -E 'error|undefined' "$T/g5/build" | tr '\n' ' ')"; fi

[ $((pass + fail)) -ge 3 ] || bad "only $((pass + fail)) row(s) ran — the gate checked nothing"
echo "$G: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
