#!/bin/sh
# fuzz_driver_record_without_shared_page.sh — 6.7.19. fuzz/fz_driver.cyr's fz_run reports the
# real digest and names a failing case on a target where a MAP_SHARED page cannot be mapped
# (cx — cyr_mmap answers -1 there by design), not only where it can.
#
# THE DEFECT. fz_run runs the cases in a forked child that records the case it is on, and the
# digest after the last, in a page the parent reads after waitpid. When the shared mapping was
# refused the page fell back to a private `alloc(16)` and the driver still forked, so the child
# wrote its OWN copy: every cx run printed `digest 0` (so `cyrius fuzz --poison=ab`'s two legs
# could never differ there) and a failing case was named `case -1` (`FZ_CASE=-1`). Now the child
# records into a file both processes hold (`_fz_rec_open`: created exclusively under $TMPDIR,
# else /tmp, and unlinked at once); with neither a shared page nor a record file the cases run
# in-process (the path Windows takes without fork): the digest is the same and a failing case
# ends the run with its own exit code, unnamed.
#
# ROWS (native is the oracle: it maps the shared page; every cx row runs cxvm with TMPDIR at a
# fresh private directory, which must be empty afterwards — the record file is unlinked at once)
#   D1  a 50-case digest probe: native and cx print the same `dig: 50 cases, digest <d>` line,
#       d not 0, both exit 0
#   D2  fuzz/string_memmove.fcyr cut to 300 cases (the real harness, its fz_run count edited in
#       a copy — the line must be found): native and cx print the same digest line, d not 0
#   F1  a 10-case probe whose case 5 exits 3: native and cx each print `probe: FAIL case 5 seed
#       387317420 (exit 3); rerun it alone with FZ_CASE=5` and exit 1
#   F2  a 10-case probe whose case 7 stores to address 0: native names case 7 (signal 11), cx
#       names case 7 (exit 1: cxvm traps the guest's access) — the record reaches the parent from a
#       case that faults, not only from one that exits
#   P1  cx with no record file possible (TMPDIR names a directory that does not exist): D1's
#       digest line, from the cases run in-process
#   P2  the same for F1: exit 3 (the case's own code) and no FAIL line — in-process, the failing
#       case ends the run unnamed (the documented fallback)
#   K1  FZ_CASE=5 on cx runs case 5 alone in-process: `probe: case 5 seed 387317420`, exit 3
#   R1  a record that cannot be read back whole names nothing: on cx, case 5 cuts the record file
#       to 4 bytes (sys_ftruncate on the driver's _fz_rec, the fd parent and child share) and exits
#       3 — the parent's read answers 4, and it prints `short: the forked child's record could not
#       be read back` and exits 1 (the read's result was dropped before, so a short or failed read
#       named whatever the page held as the failing case)
#   E1  a 10-case probe whose case 4 exits 0: native and cx each print `early: FAIL case 4 seed
#       2027848955 (exit 0 before the last case, or a write of its record failed); rerun it alone
#       with FZ_CASE=4` and exit 1 — the record ends at case n only after the last case, and the
#       driver printed `early: 10 cases, digest 0` and exited 0 (cyrius fuzz read a PASS) for a
#       run of four cases
#   W1  the child's record writes are checked: on cx, case 3 closes the child's record fd (every
#       later write fails) and case 6 exits 5 — the child stops at the failed write and the parent
#       prints `wclose: FAIL case 3 … (exit 0 before the last case, or a write of its record
#       failed) …`, exit 1; unchecked, the child ran on and case 6's exit was blamed on case 3
#   G1  fz_edge (6.8.3): the case's input ends at a closed page. The probe reads its input's bytes, and in case 6 one
#       more: native names case 6 (signal 11). Cases of 1 to 70,000 bytes, so the mapping grows, and each input is
#       read back whole, with 0xA5 in front of it. Case 0 asks for an empty one before any other: an address, not 0
#   G2  the same probe on cx, which closes no page: fz_edge is fz_exact there, and the run ends with its digest line
#   A1  every fuzz/ harness that includes the driver (a recursive find, floor 4) compiles for agnos
#       (CYRIUS_TARGET_AGNOS=1): its waitpid takes the pid alone and answers the status, and the
#       driver called the POSIX three-argument form — "'sys_waitpid' expects 1 argument, got 3"
#       for every harness. Compile only: no agnos host runs here.
#
# MUTATION LEDGER (6.7.19, measured; the real tree green 10/10):
#   M1 the driver before the fix (5732d8515's fuzz/fz_driver.cyr) -> RED 6: D1 cx and D2 cx (digest
#      0), F1 cx and F2 cx (case -1), P1 (digest 0) and P2 (it still forked: FAIL case -1, rc 1)
#   M2 `_fz_note();` removed from _fz_all's loop -> RED 2: F1 cx and F2 cx (case -1)
#   M3 the parent's read of the record file removed -> RED 4: D1 cx, D2 cx (digest 0), F1 cx, F2 cx
#      (case -1)
#   M4 the fork no longer gated (`pid = sys_fork();` always) -> RED 2: P1 (digest 0), P2 (FAIL case
#      -1, rc 1)
#   M5 _fz_wait's agnos arm removed (the POSIX wait on every target) -> RED 1: A1 (4 of 4 harnesses
#      "'sys_waitpid' expects 1 argument, got 3")
#   M6 (6.7.19 review) the read-back unchecked again (116741056's `xlseek(..); file_read(..);`) ->
#      RED 1: R1 (`short: FAIL case -4294967291 … FZ_CASE=-4294967291`: the 4 bytes read over the
#      parent's -1, a case number nobody ran)
#   M7 (6.7.19) fz_run's run-end check dropped (`if (e != n)`) -> RED 3: E1 native and E1 cx
#      (`early: 10 cases, digest 0`, exit 0), W1 (`wclose: 10 cases, digest 0`, exit 0); the driver
#      before it (83307c726) the same three, W1 as under M8
#   M8 (6.7.19) _fz_all's record writes unchecked again (`_fz_note();` bare) -> RED 1: W1
#      (`wclose: FAIL case 3 seed 1520896842 (exit 5)`: case 6's exit blamed on case 3)
# mutant: edge_page_open fuzz/fz_driver.cyr fz_edge "cyr_mprotect(m + cap, 65536, 0) != 0" => "0 != 0" -> "G1 native"
# mutant: edge_empty_first fuzz/fz_driver.cyr fz_edge " || _fz_edge_end == 0" => "" -> "G1 native"
# mutant: edge_starts_the_page fuzz/fz_driver.cyr fz_edge "var e = _fz_edge_end - n;" => "var e = _fz_edge_end - _fz_edge_cap;" -> "G1 native"
#
# UNDER bash -eo pipefail (GitHub's `run:` shell) every failure path reaches its FAIL verdict: the
# cx compiler's and cxvm's builds are `|| true` (their `[ -s ]` check names a refusal), the D2 copy's
# sed is `|| true` (its grep row names a missing harness), and A1's first-error line is one awk (a
# compile that died with an empty, or notes-only, stderr made `grep -v | sed` fail the assignment).
# Each stopped the gate with no verdict until the 6.7.19 review; gates_verdict_under_pipefail.sh lists it.
#
# COMPILERS. CC=${CYCC:-build/cycc} builds the native legs and — unless CYCC_CX is set — the cx
# compiler from THIS tree's src/main_cx.cyr, and cxvm from programs/cxvm.cyr (CXVM overrides it).
# Exit 77 = could not run (no compiler at $CC, no timeout(1)); never a SKIP line with exit 0.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
G=fuzz_driver_record_without_shared_page
WANT=16
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

if [ -n "$CYCC_CX" ]; then
    [ -x "$CYCC_CX" ] || { echo "FAIL: $G — CYCC_CX=$CYCC_CX is not executable"; exit 1; }
    CX=$CYCC_CX
else
    CX=$T/cycc_cx
    "$CC" < src/main_cx.cyr > "$CX" 2> "$T/eb" || true; chmod +x "$CX" 2>/dev/null || true
    [ -s "$CX" ] || { sed -n '1,3s/^/    /p' "$T/eb" || true; echo "FAIL: $G — cannot build the cx compiler from src/main_cx.cyr"; exit 1; }
fi
if [ -n "$CXVM" ]; then
    [ -x "$CXVM" ] || { echo "FAIL: $G — CXVM=$CXVM is not executable"; exit 1; }
    VM=$CXVM
else
    VM=$T/cxvm
    "$CC" < programs/cxvm.cyr > "$VM" 2> "$T/eb" || true; chmod +x "$VM" 2>/dev/null || true
    [ -s "$VM" ] || { sed -n '1,3s/^/    /p' "$T/eb" || true; echo "FAIL: $G — cannot build cxvm from programs/cxvm.cyr"; exit 1; }
fi

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# The probes' shared head: what every fuzz/ harness includes before the driver.
head_src() {
    cat <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/mmap.cyr"
include "lib/fnptr.cyr"
include "fuzz/fz_driver.cyr"
EOF
}
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000) + k);
    return 0;
}
var _ec = fz_run("dig", 50, &_c);
sys_exit(_ec);
EOF
} > "$T/dig.cyr"
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000));
    if (k == 5) { sys_exit(3); }
    return 0;
}
var _ec = fz_run("probe", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/exit.cyr"
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000));
    if (k == 7) { var p = 0; store64(p, 1); }
    return 0;
}
var _ec = fz_run("fault", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/fault.cyr"
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000));
    if (k == 5) { sys_ftruncate(_fz_rec, 4); sys_exit(3); }
    return 0;
}
var _ec = fz_run("short", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/short.cyr"
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000));
    if (k == 4) { sys_exit(0); }
    return 0;
}
var _ec = fz_run("early", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/early.cyr"
{ head_src; cat <<'EOF'
fn _c(k) {
    fz_mix(fz_below(1000));
    if (k == 3) { sys_close(_fz_rec); }
    if (k == 6) { sys_exit(5); }
    return 0;
}
var _ec = fz_run("wclose", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/wclose.cyr"
{ head_src; cat <<'EOF'
var _src = 0;
fn _c(k) {
    var n = 1 + fz_below(300);
    if (k == 3) { n = 70000; }
    if (_src == 0) { _src = alloc(70000); }
    for (var i = 0; i < n; i += 1) { store8(_src + i, (i * 7 + k) & 255); }
    if (k == 0 && fz_edge(fz_arena(), _src, 0) == 0) { sys_exit(6); }     # an empty input before any other
    var e = fz_edge(fz_arena(), _src, n);
    if (e == 0) { sys_exit(9); }
    if (memeq(e, _src, n) != 1) { sys_exit(8); }
    if (fz_edge_closed() == 1 && k > 3 && load8(e - 1) != 0xA5) { sys_exit(7); }
    fz_mix_bytes(e, n);
    if (k == 6) { fz_mix(load8(e + n) & 0); }
    return 0;
}
var _ec = fz_run("edge", 10, &_c);
sys_exit(_ec);
EOF
} > "$T/edge.cyr"
sed 's/fz_run("memmove fuzz", 20000,/fz_run("memmove fuzz", 300,/' fuzz/string_memmove.fcyr > "$T/mm.cyr" || true

# build LEG NAME — compile $T/NAME.cyr for LEG (native / cx) into $T/NAME.<leg>; 1 when it did not build.
build() {
    if [ "$1" = native ]; then
        "$CC" < "$T/$2.cyr" > "$T/$2.native" 2> "$T/$2.native.err" && [ -s "$T/$2.native" ] || return 1
        chmod +x "$T/$2.native"
    else
        "$CX" < "$T/$2.cyr" > "$T/$2.cx" 2> "$T/$2.cx.err" && [ -s "$T/$2.cx" ] || return 1
    fi
    return 0
}
# run LEG NAME [TMPDIR] — run the build; RC its exit, OUT its stdout. cx runs with TMPDIR at a
# fresh $T/rec (or the given directory) and checks it is left empty (LEFT = what remained).
run() {
    RC=0; LEFT=""
    if [ "$1" = native ]; then
        OUT=$(cd "$T" && timeout 120 "./$2.native" 2> "$T/run.err") || RC=$?
    else
        _td=${3:-$T/rec}
        [ -n "${3:-}" ] || { rm -rf "$T/rec"; mkdir "$T/rec"; }
        OUT=$(cd "$T" && TMPDIR=$_td timeout 120 "$VM" < "$2.cx" 2> "$T/run.err") || RC=$?
        if [ -d "$_td" ]; then LEFT=$(ls -A "$_td"); fi
    fi
}

for n in dig exit fault mm early edge; do
    for leg in native cx; do
        build $leg $n || { bad "$n.cyr does not build for $leg: $(sed -n 1,2p "$T/$n.$leg.err" | tr '\n' ' ')"; }
    done
done
for n in short wclose; do
    build cx $n || bad "$n.cyr does not build for cx: $(sed -n 1,2p "$T/$n.cx.err" | tr '\n' ' ')"
done
grep -q 'fz_run("memmove fuzz", 300,' "$T/mm.cyr" || bad "D2: fuzz/string_memmove.fcyr's fz_run line was not found (the count edit matched nothing)"

echo "D1/D2 — the digest reaches the parent:"
for n in dig mm; do
    row=D1; [ "$n" = mm ] && row=D2
    run native $n; NOUT=$OUT; NRC=$RC
    case $NOUT in *" cases, digest 0"|"") bad "$row native: no non-zero digest (rc $NRC): $NOUT" ;; *) ;; esac
    run cx $n
    if [ "$RC" = 0 ] && [ "$NRC" = 0 ] && [ "$OUT" = "$NOUT" ] && [ -z "$LEFT" ]; then
        ok "$row: native and cx print '$OUT'"
    else bad "$row: native rc $NRC '$NOUT', cx rc $RC '$OUT' (TMPDIR left: '$LEFT')"; fi
done

echo "F1/F2 — a failing case is named:"
W1='probe: FAIL case 5 seed 387317420 (exit 3); rerun it alone with FZ_CASE=5'
run native exit
if [ "$RC" = 1 ] && [ "$OUT" = "$W1" ]; then ok "F1 native: '$OUT'"; else bad "F1 native: rc $RC '$OUT'"; fi
run cx exit
if [ "$RC" = 1 ] && [ "$OUT" = "$W1" ] && [ -z "$LEFT" ]; then ok "F1 cx: '$OUT'"; else bad "F1 cx: rc $RC '$OUT' (TMPDIR left: '$LEFT')"; fi
run native fault
case $OUT in
    "fault: FAIL case 7 seed "*" (signal 11); rerun it alone with FZ_CASE=7") [ "$RC" = 1 ] && ok "F2 native: '$OUT'" || bad "F2 native: rc $RC '$OUT'" ;;
    *) bad "F2 native: rc $RC '$OUT'" ;;
esac
run cx fault
case $OUT in
    "fault: FAIL case 7 seed "*" (exit 1); rerun it alone with FZ_CASE=7") { [ "$RC" = 1 ] && [ -z "$LEFT" ]; } && ok "F2 cx: '$OUT'" || bad "F2 cx: rc $RC '$OUT' (TMPDIR left: '$LEFT')" ;;
    *) bad "F2 cx: rc $RC '$OUT'" ;;
esac

echo "P1/P2 — no record file: the cases run in-process:"
run native dig; NOUT=$OUT
run cx dig "$T/no/such/dir"
if [ "$RC" = 0 ] && [ "$OUT" = "$NOUT" ]; then ok "P1: '$OUT'"; else bad "P1: rc $RC '$OUT', native '$NOUT'"; fi
run cx exit "$T/no/such/dir"
if [ "$RC" = 3 ] && [ -z "$OUT" ]; then ok "P2: exit 3, no FAIL line"; else bad "P2: rc $RC '$OUT' (want exit 3, nothing printed)"; fi

echo "K1 — FZ_CASE runs one case in-process:"
RC=0; OUT=$(cd "$T" && FZ_CASE=5 timeout 120 "$VM" < exit.cx 2> "$T/run.err") || RC=$?
if [ "$RC" = 3 ] && [ "$OUT" = "probe: case 5 seed 387317420" ]; then ok "K1: '$OUT', exit 3"; else bad "K1: rc $RC '$OUT'"; fi

echo "R1 — a record that cannot be read back names nothing:"
W2="short: the forked child's record could not be read back"
run cx short
if [ "$RC" = 1 ] && [ "$OUT" = "$W2" ] && [ -z "$LEFT" ]; then ok "R1 cx: '$OUT', exit 1"; else bad "R1 cx: rc $RC '$OUT' (want exit 1 and '$W2'; TMPDIR left: '$LEFT')"; fi

echo "E1/W1 — a child that exits 0 short of the last case is a FAIL, not a digest:"
W3='early: FAIL case 4 seed 2027848955 (exit 0 before the last case, or a write of its record failed); rerun it alone with FZ_CASE=4'
run native early
if [ "$RC" = 1 ] && [ "$OUT" = "$W3" ]; then ok "E1 native: '$OUT'"; else bad "E1 native: rc $RC '$OUT'"; fi
run cx early
if [ "$RC" = 1 ] && [ "$OUT" = "$W3" ] && [ -z "$LEFT" ]; then ok "E1 cx: '$OUT'"; else bad "E1 cx: rc $RC '$OUT' (TMPDIR left: '$LEFT')"; fi
run cx wclose
case $OUT in
    "wclose: FAIL case 3 seed "*" (exit 0 before the last case, or a write of its record failed); rerun it alone with FZ_CASE=3") { [ "$RC" = 1 ] && [ -z "$LEFT" ]; } && ok "W1 cx: '$OUT'" || bad "W1 cx: rc $RC '$OUT' (TMPDIR left: '$LEFT')" ;;
    *) bad "W1 cx: rc $RC '$OUT'" ;;
esac

echo "G1/G2 — an input that ends at a closed page:"
run native edge
case $OUT in
    "edge: FAIL case 6 seed "*" (signal 11); rerun it alone with FZ_CASE=6") [ "$RC" = 1 ] && ok "G1 native: '$OUT'" || bad "G1 native: rc $RC '$OUT'" ;;
    *) bad "G1 native: rc $RC '$OUT'" ;;
esac
run cx edge
case $OUT in
    "edge: 10 cases, digest 0"|"") bad "G2 cx: rc $RC '$OUT'" ;;
    "edge: 10 cases, digest "*) { [ "$RC" = 0 ] && [ -z "$LEFT" ]; } && ok "G2 cx: '$OUT'" || bad "G2 cx: rc $RC '$OUT' (TMPDIR left: '$LEFT')" ;;
    *) bad "G2 cx: rc $RC '$OUT'" ;;
esac

echo "A1 — the harnesses compile for agnos:"
AF=0; AN=0; AW=""
for h in $(find fuzz -name '*.fcyr' | sort); do
    grep -q '^include "fuzz/fz_driver.cyr"' "$h" || continue
    AN=$((AN + 1))
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$h" > "$T/a.bin" 2> "$T/a.err" && [ -s "$T/a.bin" ] \
        || { AF=$((AF + 1)); AW="$AW $h: $(awk '!/^note/ { print; f = 1; exit } END { if (!f) print "(no error line on stderr)" }' "$T/a.err");"; }
done
if [ "$AN" -lt 4 ]; then bad "A1: $AN harnesses include fuzz/fz_driver.cyr (floor 4) — moved or renamed?"
elif [ "$AF" = 0 ]; then ok "A1: $AN of $AN driver harnesses compile for agnos"
else bad "A1: $AF of $AN driver harnesses do not compile for agnos:$AW"; fi

total=$((pass + fail))
if [ "$fail" = 0 ] && [ "$pass" = "$WANT" ]; then echo "PASS: $G ($pass/$WANT)"; exit 0; fi
echo "FAIL: $G ($fail failed, $pass passed, want $WANT rows; $total ran)"
exit 1
