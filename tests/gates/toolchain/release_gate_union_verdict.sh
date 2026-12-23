#!/bin/sh
# Gate: release-gate.sh step 4's UNION over the legs' per-file real-assertion counts (6.7.21).
#
# THE GAP. lib/assert.cyr gained assert_skip (6.7.21): a row that cannot run on a host is tallied
# apart (`N passed, M failed, K skipped (T total)`, N real passes only), and every .tcyr reader
# grades a file whose every row is a skip SKIP, never PASS. A SKIP is legitimate on one host — a
# darwin_* file on pi, a pe_* file off Windows — and no single leg can tell it from a file that
# asserts nothing ANYWHERE. Before 6.7.21 such files held an `assert_eq(1, 1, ..)` placeholder and
# read `1 passed, 0 failed` (PASS) on every host; five crossos files printed `0 passed, 0 failed`
# with the placeholder made uncounted (darwin_concurrency_routes, darwin_short_arity_sigsys,
# darwin_unrouted_syscall_faults, pe_path_reroutes_keep_nonvolatile, win_terminate — measured on
# x86_64 Linux at the 6.7.21 triage).
#
# THE RULE (scripts/release-gate.sh `_rg_union_verdict`, `--union-verdict <tcyr root> <leg
# output>...`): every leg prints `TCYR_REAL <leg> <relpath> <N>` per file — check.sh's driver as
# `linux`, cross-os-libtest-runner.sh on ecb / ach / pi / rv, the cass leg — and every .tcyr whose SOURCE
# calls assert_summary( needs max N >= 1 over linux, ecb, ach, cass, pi and (6.8.1) rv. A file a leg did not run
# counts 0 there (fails closed); a leg that reported no line at all is named as blind; a line from
# any other leg name is not counted. Nothing here runs a leg: the verdict is driven over fixtures,
# plus one row whose lines come from the REAL producers (the check driver and the runner).
#
# AXES
#   1  a file real on exactly one leg (each of the six in turn) -> GREEN
#   2  ⭐ a file that skips (N = 0) on all six legs -> RED, naming it and each leg's N
#   3  a file only one leg reported, with N = 0 (the others did not run it) -> RED
#   4  a file whose source does not call assert_summary( (N = 0 everywhere) -> GREEN (exempt)
#   5  a leg that reported no TCYR_REAL line -> RED, naming the leg
#   6  a real count reported under a leg name not in the six -> not counted -> RED
#   7  the producers' spellings, pinned in their sources (driver, runner, cross-os-selfhost.sh,
#      the cass leg, step 4's call) — a renamed field reds this gate, not a blind parser
#   8  END TO END: the check driver over a staged corpus and the runner over the same files emit
#      the lines (the runner's as ecb, copied as ach / cass / pi / rv); a skip-only file -> RED, and
#      with it removed the same legs' lines -> GREEN
#   M  MUTATION (every run): a copy of release-gate.sh with the per-file `mx < 1` check deleted
#      reads axis 2 GREEN — so axis 2 is what holds the union
#
# Exit 77 when it could not run (no compiler, for axis 8). CHANGELOG [6.7.21]
set -u

NAME=release_gate_union_verdict
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
RG="$ROOT/scripts/release-gate.sh"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -f "$RG" ] || { echo "FAIL: $NAME — scripts/release-gate.sh missing"; exit 1; }
[ -x "$CC" ] || { echo "SKIP: $NAME — no compiler at $CC (axis 8 runs the real producers)"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
ulimit -c 0 2>/dev/null || true
fails=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
LEGS="linux ecb ach cass pi rv"

# The fixture corpus: two files that call assert_summary(, one that does not.
mkdir -p "$W/tcyr/a" "$W/tcyr/b"
printf 'include "lib/assert.cyr"\nvar r = assert_summary();\n' > "$W/tcyr/a/one.tcyr"
printf 'include "lib/assert.cyr"\nvar r = assert_summary();\n' > "$W/tcyr/b/two.tcyr"
printf 'var q = 0;\nsyscall(60, q);\n' > "$W/tcyr/b/optout.tcyr"

# legs <dir> <one: leg=N ...> <two: leg=N ...> — one output file per leg (<leg>.out); a leg absent
# from a list prints no line for that file; every leg prints b/optout's line.
legs() {
    _d="$W/$1"; rm -rf "$_d"; mkdir -p "$_d"
    for _lg in $LEGS; do : > "$_d/$_lg.out"; done
    for _kv in $2; do echo "TCYR_REAL ${_kv%%=*} a/one.tcyr ${_kv#*=}" >> "$_d/${_kv%%=*}.out"; done
    for _kv in $3; do echo "TCYR_REAL ${_kv%%=*} b/two.tcyr ${_kv#*=}" >> "$_d/${_kv%%=*}.out"; done
    for _lg in $LEGS; do echo "TCYR_REAL $_lg b/optout.tcyr 0" >> "$_d/$_lg.out"; done
}
# verdict <rg> <dir> -> GREEN / RED, the output in <dir>/v.txt (not a *.out: never read as a leg)
verdict() {
    if sh "$1" --union-verdict "$W/tcyr" "$W/$2"/*.out > "$W/$2/v.txt" 2>&1; then echo GREEN; else echo RED; fi
}
ALL1="linux=4 ecb=4 ach=4 cass=4 pi=4 rv=4"

echo "axis 1: a file real on exactly one leg is GREEN (each leg in turn)"
for _l in $LEGS; do
    _two=""
    for _m in $LEGS; do if [ "$_m" = "$_l" ]; then _two="$_two $_m=2"; else _two="$_two $_m=0"; fi; done
    legs "x1$_l" "$ALL1" "$_two"
    v=$(verdict "$RG" "x1$_l")
    if [ "$v" = GREEN ]; then ok "b/two real on $_l alone -> GREEN"; else bad "b/two real on $_l alone -> $v: $(tail -2 "$W/x1$_l/v.txt" | head -1)"; fi
done

echo "axis 2: ⭐ a file that skips on all six legs is RED, by name"
legs x2 "$ALL1" "linux=0 ecb=0 ach=0 cass=0 pi=0 rv=0"
v=$(verdict "$RG" x2)
if [ "$v" = RED ] && grep -qF '  b/two.tcyr: no real assertion on any leg (linux=0 ecb=0 ach=0 cass=0 pi=0 rv=0)' "$W/x2/v.txt" \
   && ! grep -q 'a/one.tcyr' "$W/x2/v.txt"; then ok "RED, b/two named with each leg's N, a/one not"
else bad "axis 2: $v — $(grep -v '^  union:' "$W/x2/v.txt" | head -2 | tr '\n' ' ')"; fi

echo "axis 3: a file the other legs did not run counts 0 there (fails closed)"
legs x3 "$ALL1" "linux=0"
v=$(verdict "$RG" x3)
if [ "$v" = RED ] && grep -qF '  b/two.tcyr: no real assertion on any leg (linux=0 ecb=0 ach=0 cass=0 pi=0 rv=0)' "$W/x3/v.txt"; then ok "RED"
else bad "axis 3: $v — $(head -3 "$W/x3/v.txt" | tr '\n' ' ')"; fi

echo "axis 4: a source without assert_summary( is exempt"
legs x4 "$ALL1" "linux=1"
v=$(verdict "$RG" x4)
if [ "$v" = GREEN ] && grep -q '^  union: 2 \.tcyr call assert_summary(' "$W/x4/v.txt"; then ok "GREEN; the union counts 2 files, not 3"
else bad "axis 4: $v — $(head -3 "$W/x4/v.txt" | tr '\n' ' ')"; fi

echo "axis 5: a leg that reported nothing is named as blind"
legs x5 "linux=4 ecb=4 ach=4 pi=4 rv=4" "linux=1"
: > "$W/x5/cass.out"
v=$(verdict "$RG" x5)
if [ "$v" = RED ] && grep -q '^  the cass leg reported no TCYR_REAL line' "$W/x5/v.txt"; then ok "RED, cass named"
else bad "axis 5: $v — $(head -3 "$W/x5/v.txt" | tr '\n' ' ')"; fi

echo "axis 6: a count under a leg name that is not one of the six is not counted"
legs x6 "$ALL1" "linux=0"
echo "TCYR_REAL host b/two.tcyr 9" > "$W/x6/other.out"
v=$(verdict "$RG" x6)
if [ "$v" = RED ]; then ok "RED (host=9 ignored)"; else bad "axis 6: $v"; fi

echo "axis 7: the producers' spellings"
_pin() {   # $1 = file, $2 = fixed string, $3 = what
    if grep -qF -e "$2" "$ROOT/$1"; then ok "$3"; else bad "axis 7: $1 no longer carries '$2' ($3)"; fi
}
_pin programs/checks/selfhost.cyr 'str_builder_add_cstr(reals, "TCYR_REAL linux ");' "the check driver prints TCYR_REAL linux"
_pin scripts/cross-os-libtest-runner.sh 'echo "TCYR_REAL $LT_HOST $rel ${_np:-0}"' "the runner prints TCYR_REAL <host>"
_pin scripts/cross-os-selfhost.sh "sh _lt_run.sh '\$LT_CC' '\$LT_SIGN' '\$LIBTEST' . '\$HOST'" "the POSIX legs pass the host name"
_pin scripts/cross-os-selfhost.sh 'grep -E "^TCYR_REAL $HOST [^ ]+ [0-9]+\$"' "the POSIX legs relay the lines"
_pin scripts/cross-os-selfhost.sh 'echo "TCYR_REAL cass $rel ${_g_np:-0}"' "the cass leg prints TCYR_REAL cass"
_pin scripts/release-gate.sh '_rg_union_verdict tests/tcyr "$T/check.out" "$T/co.ecb.out" "$T/co.ach.out" "$T/co.cass.out" "$T/co.pi.out" "$T/co.rv.out" || fail' "step 4 applies the union to the six legs"
_pin scripts/release-gate.sh 'RG_UNION_LEGS="linux ecb ach cass pi rv"' "the union's six legs"

echo "axis 8: END TO END — the real producers' lines through the union"
R="$W/root"
mkdir -p "$R/build" "$R/tests/tcyr/zz"
ln -s "$CC" "$R/build/cycc"
ln -s "$ROOT/lib" "$R/lib"
printf 'include "lib/assert.cyr"\nassert_eq(2 + 2, 4, "real");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$R/tests/tcyr/zz/real.tcyr"
printf 'include "lib/assert.cyr"\nassert_skip("this host has no frob route: the frob row");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$R/tests/tcyr/zz/skiponly.tcyr"
printf 'include "lib/assert.cyr"\nassert_eq(2 + 2, 4, "real");\nassert_skip("this host has no frob route: the frob row");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$R/tests/tcyr/zz/mixed.tcyr"
echo 1 > "$R/tests/tcyr/CORPUS_FLOOR"
mkdir -p "$W/drvsrc"
cp -R "$ROOT/programs" "$W/drvsrc/programs"
ln -s "$ROOT/lib" "$W/drvsrc/lib"
if ( cd "$W/drvsrc" && "$CC" < programs/checks/main.cyr > "$W/drv" 2> "$W/drv.err" ); then
    chmod +x "$W/drv"
    _e2e() {   # $1 = label, $2 = GREEN/RED wanted
        rm -rf "$W/e2e"; mkdir -p "$W/e2e"
        ( cd "$R" && CYRIUS_CHECK_TIMEOUT=60 timeout 300 "$W/drv" tcyr ) > "$W/e2e/linux.out" 2>&1 || true
        ( cd "$R" && HOME="$W" sh "$ROOT/scripts/cross-os-libtest-runner.sh" "$CC" 0 zz . ecb ) > "$W/e2e/ecb.out" 2>&1 || true
        for _h in ach cass pi rv; do sed "s/^TCYR_REAL ecb /TCYR_REAL $_h /" "$W/e2e/ecb.out" > "$W/e2e/$_h.out"; done
        if sh "$RG" --union-verdict "$R/tests/tcyr" "$W/e2e"/*.out > "$W/e2e.v" 2>&1; then _v=GREEN; else _v=RED; fi
        if [ "$_v" = "$2" ]; then ok "$1 -> $_v"; else bad "axis 8: $1 -> $_v, want $2: $(grep -v '^  union:' "$W/e2e.v" | head -3 | tr '\n' ' ')"; fi
    }
    _e2e "real + skip-only + mixed" RED
    if grep -qF '  zz/skiponly.tcyr: no real assertion on any leg (linux=0 ecb=0 ach=0 cass=0 pi=0 rv=0)' "$W/e2e.v"; then
        ok "the skip-only file is named, zz/real and zz/mixed are not"
        grep -qE 'zz/(real|mixed)\.tcyr' "$W/e2e.v" && bad "axis 8: a real file was named: $(grep -E 'zz/(real|mixed)' "$W/e2e.v")"
    else bad "axis 8: the skip-only file is not named: $(head -3 "$W/e2e.v" | tr '\n' ' ')"; fi
    grep -qx 'TCYR_REAL linux zz/mixed.tcyr 1' "$W/e2e/linux.out" || bad "axis 8: the driver's line for zz/mixed is not 'TCYR_REAL linux zz/mixed.tcyr 1'"
    grep -qx 'TCYR_REAL ecb zz/skiponly.tcyr 0' "$W/e2e/ecb.out" || bad "axis 8: the runner's line for zz/skiponly is not 'TCYR_REAL ecb zz/skiponly.tcyr 0'"
    rm -f "$R/tests/tcyr/zz/skiponly.tcyr"
    _e2e "real + mixed" GREEN
else
    bad "axis 8: the check driver does not compile: $(grep -v '^note' "$W/drv.err" | head -2 | tr '\n' ' ')"
fi

echo "mutation: the per-file check deleted"
awk '/if \(mx < 1\) print/ { next } { print }' "$RG" > "$W/rg_mut.sh"
if cmp -s "$W/rg_mut.sh" "$RG"; then
    bad "mutation: the 'mx < 1' line was not found — the mutant is not proven"
else
    v=$(verdict "$W/rg_mut.sh" x2)
    if [ "$v" = GREEN ]; then ok "the mutant reads axis 2 GREEN (so axis 2 is load-bearing)"
    else bad "mutation: the mutant still reads axis 2 $v"; fi
fi

if [ "$fails" -gt 0 ]; then
    echo "FAIL: $NAME: $fails problem(s)"
    exit 1
fi
echo "PASS: $NAME (a .tcyr that asserts nothing on every leg is RED; a blind leg is named; the real producers' lines read; mutant proven)"
exit 0
