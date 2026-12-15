#!/bin/sh
# test_capture_tail.sh — 6.7.21 (a14; issues/archived/2026-12-03-test-win-drops-the-tail-of-a-test-output.md).
# `cyrius test` holds a test's WHOLE output, and a run whose output could not be held or echoed
# whole FAILS by name — it is never graded on what was left.
#
# WHY. The runner captured a test's stdout in a FILE in TMPDIR (6.6.11) and graded what it read
# back. A write the test made into a full temp (a quota, a size limit) failed, print / println
# ignore a failed write, and the test exited 0 with its output cut at a line: `cyrius test`
# echoed the cut output and counted it passed — measured under `ulimit -f`: 655 of 2,001 lines
# (ELF, the qemu-aarch64 branch and `--win` under wine alike). The filed `--win` tail loss was not
# reproduced; this is the mechanism met. The capture is a PIPE now (cbt/build.cyr `_run_capture`):
# a pipe write never fails for space, the wait loop reads it every slice (a test printing past the
# pipe's capacity never blocks), and the rest is read after the reap without waiting for end of
# file. The runner's own echo of it is checked too.
#
# AXES (each fixture prints 2,000 numbered 200-byte lines and END-OF-OUTPUT, 400,014 bytes —
# past a pipe's 64 KiB — and exits 0; `many` has no summary, `sum` ends with one):
#   P  premises: the fixture prints the 2,001 lines run directly; under the size limit a run
#      straight into a FILE is cut (the limit bites below the output) while the test binary
#      itself fits under it (the compile is not what fails).
#   1  `cyrius test many.tcyr`: rc 0, stdout == the direct run's (anti-vacuous: no limit).
#   1b the same with the deadline disabled (CYRIUS_TEST_TIMEOUT=0): the wait without a deadline
#      reads the pipe too — a blocking waitpid would deadlock on a full pipe.
#   2  ⭐ under `ulimit -f` (with SIGXFSZ ignored, so a write past it fails EFBIG as on a full
#      disk), the runner's stdout a pipe: every line arrives, rc 0. RED before: 655 lines, rc 0.
#   3  under the limit, a test whose source names assert_summary( and whose summary is its last
#      line passes. RED before: the summary was cut away and the test failed for the wrong reason.
#   4  the runner's own echo fails (stdout = /dev/full): FAIL by name, rc != 0 — a log that lost
#      the test's lines is not a pass. RED before: rc 0.
#   4b the same for a run graded SKIP (its summary `0 passed, 0 failed, 1 skipped`): a SKIP whose
#      log was lost is the named FAIL too, and the same run with a working stdout is the SKIP, rc 0
#      (anti-vacuous). RED before (the echo verdict applied to a pass only): SKIP, rc 0.
#   5  `--aarch64` (the qemu-aarch64 branch) under the limit: every line arrives (SKIP by name
#      without /usr/bin/qemu-aarch64).
#   6  `--win` (PE under wine, a private prefix, a persistent `wineserver -p` started OUTSIDE the
#      limit) under the limit: every line arrives (SKIP by name without wine or the DOSWin
#      binfmt_misc entry). RED before: 655 lines, rc 0.
# The deadline with a test printing without pause is test_runner_bounded.sh's axis 10 (timing).
# Run under `bash -eo pipefail` too (the CI shell-loop rule).
# MUTATIONS (measured): the 6.7.20 CLI (capture file) -> axes 2, 3, 4, 5, 6 RED, P / 1 / 1b green;
# `_run_cap_pump` answering 0 in the wait loop (read only after the reap) -> axes 1, 1b, 2, 3, 4,
# 5, 6 RED (the child blocks on the full pipe until a deadline ends it); `_test_echo`'s failure
# ignored -> axes 4 and 4b RED alone; the echo verdict for a pass only (`gv == 0`, the lane's first
# cut) -> axis 4b RED alone.
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: test_capture_tail: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: test_capture_tail: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and wine's own HOME / XDG_CACHE_HOME under $W; the EXIT teardown stops
# THIS prefix's wineserver and removes its server dir, which `wineserver -k` leaves behind.
WP="$W/wp"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$W"' EXIT
FAIL=0
ok()   { echo "  ok $1"; }
fail() { echo "  FAIL $1"; FAIL=$((FAIL + 1)); }
# 512-byte blocks in a POSIX shell, 1024 in bash's default mode: 128 or 256 KiB — either is above
# every test binary here (the aarch64 one is the largest, ~66 KB) and below the 400,014 bytes.
LIM=256

"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" || { echo "FAIL: test_capture_tail: cbt/cyrius.cyr does not build"; tail -3 "$W/build.err"; exit 1; }
chmod +x "$W/cyrius"
mkdir -p "$W/home/bin" "$W/p/tests"
cp "$CC" "$W/home/bin/cycc"
printf '[package]\nname = "tailcap"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/x"\n' > "$W/p/cyrius.cyml"
# fixture <name> <last line> — 2,000 numbered 200-byte lines, then <last line>, exit 0
fixture() {
    cat > "$W/p/tests/$1.tcyr" <<EOF
$3
var line[208];
var k = 0;
while (k < 200) { store8(&line + k, 120); k = k + 1; }
store8(&line + 199, 10);
var i = 0;
while (i < 2000) {
    store8(&line, 76);
    store8(&line + 1, 48 + (i / 1000) % 10);
    store8(&line + 2, 48 + (i / 100) % 10);
    store8(&line + 3, 48 + (i / 10) % 10);
    store8(&line + 4, 48 + i % 10);
    store8(&line + 5, 32);
    syscall(1, 1, &line, 200);
    i = i + 1;
}
syscall(1, 1, "$2\\n", $((${#2} + 1)));
syscall(60, 0);
EOF
}
fixture many "END-OF-OUTPUT" "# 2,000 lines and END-OF-OUTPUT, no summary: graded on the exit code."
fixture sum "7 passed, 0 failed" "# Graded on its last summary line: the source names assert_summary( (the grader reads the text)."
# skip — the summary assert_summary() prints when every row was an assert_skip: graded SKIP.
SKS="0 passed, 0 failed, 1 skipped (1 total)"
printf 'syscall(1, 1, "%s\\n", %d);\nsyscall(60, 0);\n' "$SKS" $((${#SKS} + 1)) > "$W/p/tests/skip.tcyr"
# run <out> <err> <limit or -> <args...> — the CLI in the project, its stdout through a pipe
# (`| cat`, outside the limit); its exit status in RC. A 30 s test deadline (the fixtures take
# well under a second) and a 90 s guard, so a runner that blocks reads RED quickly.
run() {
    _o=$1; _e=$2; _l=$3; shift 3
    rm -f "$W/rc"
    if [ "$_l" = - ]; then
        ( cd "$W/p" && CYRIUS_TEST_TIMEOUT=30 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 90 "$W/cyrius" test "$@"; echo $? > "$W/rc" ) 2> "$_e" | cat > "$_o" || true
    else
        ( cd "$W/p" && ulimit -f "$_l" && trap '' XFSZ && CYRIUS_TEST_TIMEOUT=30 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 90 "$W/cyrius" test "$@"; echo $? > "$W/rc" ) 2> "$_e" | cat > "$_o" || true
    fi
    RC=$(cat "$W/rc" 2>/dev/null || echo none)
    return 0
}
lines() { wc -l < "$1" | tr -d ' '; }

# ── P: premises ───────────────────────────────────────────────────────────────────────────
"$CC" < "$W/p/tests/many.tcyr" > "$W/many" 2> "$W/many.err" || { echo "FAIL: test_capture_tail: the fixture does not compile"; cat "$W/many.err"; exit 1; }
chmod +x "$W/many"
"$W/many" > "$W/oracle"
if [ "$(lines "$W/oracle")" = 2001 ] && [ "$(wc -c < "$W/oracle" | tr -d ' ')" = 400014 ] && [ "$(tail -1 "$W/oracle")" = END-OF-OUTPUT ]; then ok "P1: the fixture prints 2,001 lines (400,014 bytes) run directly"
else fail "P1: the fixture printed $(lines "$W/oracle") lines"; fi
( ulimit -f "$LIM" && trap '' XFSZ && exec "$W/many" > "$W/cut" ) || true
CUTN=$(wc -c < "$W/cut" | tr -d ' ')
if [ "$CUTN" -lt 400014 ] && [ "$CUTN" -gt 66000 ]; then ok "P2: under ulimit -f $LIM a run straight into a file is cut ($CUTN of 400,014 bytes) and a 66 KB binary fits"
else fail "P2: under ulimit -f $LIM the direct file run kept $CUTN bytes (want 66,000 < n < 400,014)"; fi

# ── 1: no limit ──────────────────────────────────────────────────────────────────────────
run "$W/o1" "$W/e1" - tests/many.tcyr
if [ "$RC" = 0 ] && cmp -s "$W/o1" "$W/oracle"; then ok "1: cyrius test — rc 0, the whole output echoed"
else fail "1: rc $RC, $(lines "$W/o1") lines (want 0, 2001)"; sed 's/^/      /' "$W/e1" | head -3; fi

# ── 1b: no deadline ──────────────────────────────────────────────────────────────────────
RC=0; ( cd "$W/p" && CYRIUS_TEST_TIMEOUT=0 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 30 "$W/cyrius" test tests/many.tcyr ) > "$W/o1b" 2> "$W/e1b" || RC=$?
if [ "$RC" = 0 ] && cmp -s "$W/o1b" "$W/oracle"; then ok "1b: CYRIUS_TEST_TIMEOUT=0 — the wait with no deadline reads the pipe too (rc 0, whole)"
else fail "1b: CYRIUS_TEST_TIMEOUT=0: rc $RC, $(lines "$W/o1b") lines (124 = the 30 s guard: blocked on a full pipe)"; fi

# ── 2: ⭐ the size limit ─────────────────────────────────────────────────────────────────
run "$W/o2" "$W/e2" "$LIM" tests/many.tcyr
if [ "$RC" = 0 ] && cmp -s "$W/o2" "$W/oracle"; then ok "2: ⭐ under ulimit -f $LIM every line arrives (rc 0, 2,001 lines)"
else fail "2: under ulimit -f $LIM: rc $RC, $(lines "$W/o2") of 2,001 lines, last '$(tail -1 "$W/o2" | cut -c1-14)'"; sed 's/^/      /' "$W/e2" | head -3; fi

# ── 3: the summary at the tail ───────────────────────────────────────────────────────────
run "$W/o3" "$W/e3" "$LIM" tests/sum.tcyr
if [ "$RC" = 0 ] && [ "$(lines "$W/o3")" = 2001 ] && [ "$(tail -1 "$W/o3")" = "7 passed, 0 failed" ]; then ok "3: under the limit a summary on the last line is read and graded (rc 0)"
else fail "3: rc $RC, $(lines "$W/o3") lines: $(grep FAIL "$W/e3" | head -1)"; fi

# ── 4: the runner's echo fails ───────────────────────────────────────────────────────────
if [ -w /dev/full ]; then
    RC=0; ( cd "$W/p" && CYRIUS_TEST_TIMEOUT=30 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 90 "$W/cyrius" test tests/many.tcyr ) > /dev/full 2> "$W/e4" || RC=$?
    if [ "$RC" != 0 ] && grep -q "FAIL: tests/many.tcyr (its output could not be echoed whole" "$W/e4"; then ok "4: stdout = /dev/full — FAIL by name, rc $RC"
    else fail "4: stdout = /dev/full: rc $RC, stderr '$(head -1 "$W/e4")'"; fi
    run "$W/o4s" "$W/e4s" - tests/skip.tcyr
    RS=$RC
    RC=0; ( cd "$W/p" && CYRIUS_TEST_TIMEOUT=30 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 90 "$W/cyrius" test tests/skip.tcyr ) > /dev/full 2> "$W/e4b" || RC=$?
    if [ "$RS" = 0 ] && grep -q "SKIP: tests/skip.tcyr (no real assertion on this host)" "$W/e4s" \
        && [ "$RC" != 0 ] && grep -q "FAIL: tests/skip.tcyr (its output could not be echoed whole" "$W/e4b"; then
        ok "4b: a SKIP whose echo fails is the named FAIL, rc $RC (SKIP, rc 0, with a working stdout)"
    else fail "4b: a skip-only run: rc $RS, '$(grep -E 'SKIP|FAIL' "$W/e4s" | head -1)' with a working stdout; rc $RC, '$(grep -E 'SKIP|FAIL' "$W/e4b" | head -1)' with stdout = /dev/full"; fi
else
    echo "  SKIP 4, 4b: no writable /dev/full on this host"
fi

# ── 5: the qemu-aarch64 branch ───────────────────────────────────────────────────────────
if [ -x /usr/bin/qemu-aarch64 ]; then
    if "$CC" < src/main_aarch64.cyr > "$W/home/bin/cycc_aarch64" 2> "$W/a64.err"; then
        chmod +x "$W/home/bin/cycc_aarch64"
        run "$W/o5" "$W/e5" "$LIM" --aarch64 tests/many.tcyr
        if [ "$RC" = 0 ] && cmp -s "$W/o5" "$W/oracle"; then ok "5: --aarch64 (qemu-aarch64) under the limit: every line arrives"
        else fail "5: --aarch64 under the limit: rc $RC, $(lines "$W/o5") of 2,001 lines"; sed 's/^/      /' "$W/e5" | head -3; fi
    else
        fail "5: src/main_aarch64.cyr does not build"
    fi
else
    echo "  SKIP 5: --aarch64 — no /usr/bin/qemu-aarch64 on this host"
fi

# ── 6: --win under wine ──────────────────────────────────────────────────────────────────
if ! command -v wine >/dev/null 2>&1 || ! command -v wineserver >/dev/null 2>&1; then
    echo "  SKIP 6: --win — wine is not installed (NOT hardware: cass runs the Windows CLI)"
elif [ "$(cat /proc/sys/fs/binfmt_misc/DOSWin 2>/dev/null | head -1)" != enabled ]; then
    echo "  SKIP 6: --win — no enabled DOSWin binfmt_misc entry, so a PE cannot be exec'd here"
else
    mkdir -p "$WP" "$W/whome"
    export WINEPREFIX="$WP" WINEDEBUG=-all HOME="$W/whome" XDG_CACHE_HOME="$W/whome/.cache"
    # the prefix made, and a persistent server started, OUTSIDE the limit: a wineserver a test
    # started under it would write the registry past it and die
    timeout 120 wine wineboot -i > /dev/null 2>&1 || true
    wineserver -w > /dev/null 2>&1 || true
    if wineserver -p > /dev/null 2>&1; then
        run "$W/o6" "$W/e6" "$LIM" --win tests/many.tcyr
        if [ "$RC" = 0 ] && cmp -s "$W/o6" "$W/oracle"; then ok "6: ⭐ --win (wine) under the limit: every line arrives (rc 0)"
        else fail "6: --win under the limit: rc $RC, $(lines "$W/o6") of 2,001 lines"; sed 's/^/      /' "$W/e6" | head -3; fi
    else
        fail "6: a persistent wineserver could not be started in the private prefix"
    fi
fi

if [ "$FAIL" -ne 0 ]; then echo "FAIL: test_capture_tail — $FAIL row(s)"; exit 1; fi
echo "PASS: test_capture_tail — a test's whole output is held and echoed, and one that could not be is a named failure"
