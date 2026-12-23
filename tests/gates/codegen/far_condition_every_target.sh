#!/bin/sh
# far_condition_every_target.sh — 6.8.1
#
# A CONDITION OVER MORE THAN 1 MiB OF CODE LANDS WHERE THE SOURCE SAYS, ON EVERY TARGET.
#
# WHY. aarch64's conditional branch holds a distance of 19 bits, 1 MiB either way, and EPATCH cut the distance to the
# field: `if (v) { <1.4 MB of code> }` with v == 0 compiled at exit 0 and crashed, and with 2.9 MB ran the body it had to
# skip. x86_64 has 32 bits there; cx refused the same past 128 KiB until 6.7.14 (cx_far_conditional_branch.sh); riscv64
# reaches 1 MiB as aarch64 does. Both now put a copy of the condition where the far jump lands, and the first branch is
# the unconditional one that reaches it (src/backend/aarch64/jump.cyr `_a64_patch_far_cond`,
# src/backend/riscv64/jump.cyr `_rv_patch_cond`).
#
# Rows, for each driver whose programs run on this box (tests/gates/drivers.inc):
#   truth    `if`, `if (a && b)`, `while` and a `switch` case over a far body, each both ways; one body runs on into what
#            follows it, the others leave by `return` or go round
#   compare  `<`, `>=`, `==` and `||` over a far body, both ways: the branch reads the flags of the compare before it
#   near     the same source with bodies of one statement, so that a wrong expectation is not taken for a far fault
# An aarch64 or riscv64 image is held to its size: a body that shrinks would turn the row into a near one. A Mac's
# program does not run here: its code is the same two backends'.
#
# mutant: a64_cut src/backend/aarch64/jump.cyr EPATCH "if (delta > 0x3FFFF) { return _a64_patch_far_cond(S, off, cond); }" => "" -> "truth: a64:"
# mutant: a64_island_falls_in src/backend/aarch64/jump.cyr _a64_patch_far_cond "EW(S, 0x14000003);" => "EW(S, 0x14000001);" -> "truth: a64:"
# mutant: a64_back_one_early src/backend/aarch64/jump.cyr _a64_patch_far_cond "(off + 4 - (cp + 8)) / 4" => "(off - (cp + 8)) / 4" -> "truth: a64:"
# mutant: rv_island_falls_in src/backend/riscv64/jump.cyr _rv_patch_cond "EW(S, _rv_j(0, 16));" => "EW(S, _rv_j(0, 4));" -> "truth: rv64:"
# mutant: rv_back_one_early src/backend/riscv64/jump.cyr _rv_patch_cond "0, off - cp);" => "0, off - cp - 8);" -> "truth: rv64:"
# mutant: rv_island_inverted src/backend/riscv64/jump.cyr _rv_patch_cond "EW(S, _rv_b(f3, rs1, rs2, 12));" => "EW(S, _rv_b(f3 ^ 1, rs1, rs2, 12));" -> "truth: rv64:"
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (an emulator is missing), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=far_condition_every_target
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WINEPREFIX="$T/wp"; export WINEPREFIX
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT

cat > "$T/truth.src" <<'EOF'
var g = 0;
fn bad(n): i64 { syscall(60, n); return 0; }
fn one(v): i64 {
    var r = 7;
    if (v) {
        #BODY
        r = 9;
    }
    return r;
}
fn two(a, b): i64 {
    if (a && b) {
        #BODY
        return 9;
    }
    return 7;
}
fn loop(v): i64 {
    var r = 7;
    while (v) {
        #BODY
        r = 9;
        v = 0;
    }
    return r;
}
fn pick(v): i64 {
    switch (v) {
        case 3: {
            #BODY
            return 9;
        }
        default: return 7;
    }
    return 0;
}
switch (one(0)) { case 7: g = 0; default: bad(1); }
switch (one(1)) { case 9: g = 0; default: bad(2); }
switch (two(0, 1)) { case 7: g = 0; default: bad(3); }
switch (two(1, 0)) { case 7: g = 0; default: bad(4); }
switch (two(1, 1)) { case 9: g = 0; default: bad(5); }
switch (loop(0)) { case 7: g = 0; default: bad(6); }
switch (loop(1)) { case 9: g = 0; default: bad(7); }
switch (pick(4)) { case 7: g = 0; default: bad(8); }
switch (pick(3)) { case 9: g = 0; default: bad(9); }
syscall(60, 42);
EOF
cat > "$T/compare.src" <<'EOF'
var g = 0;
fn lt(a, b): i64 {
    var r = 0;
    if (a < b) {
        #BODY
        r = 1;
    }
    return r;
}
fn ge(a, b): i64 {
    if (a >= b) {
        #BODY
        return 1;
    }
    return 0;
}
fn either(a, b): i64 {
    if (a == 1 || b == 1) {
        #BODY
        return 1;
    }
    return 0;
}
fn want(n, got, w): i64 { if (got != w) { syscall(60, n); } return 0; }
want(1, lt(0 - 1, 1), 1); want(2, lt(1, 1), 0); want(3, lt(1, 0 - 1), 0);
want(4, ge(0 - 1, 1), 0); want(5, ge(1, 1), 1); want(6, ge(1, 0 - 1), 1);
want(7, either(1, 0), 1); want(8, either(0, 1), 1); want(9, either(0, 0), 0);
syscall(60, 42);
EOF
body() {   # body <statements a body> <source>
    awk -v n="$1" '/#BODY/ { for (i = 0; i < n; i++) print "g = 0x123456789ABCDEF0;"; next } { print }' "$2"
}
# 1.4 MB and more a body where 1 MiB is the reach. The others' branches hold 32 and 24 bits, and a PE has a table with a
# row for each use of a global, cx 4 MiB for all its code: 10,000 statements there.
for p in truth compare; do
    body 45000 "$T/$p.src" > "$T/$p.far.word"
    body 10000 "$T/$p.src" > "$T/$p.far"
    body 1 "$T/$p.src" > "$T/$p.near"
done

SKIPS=
NLEG=0
for d in $(drivers runs!=none); do
    l=$(drv "$d" label)
    rc=0; drv_cc "$d" "$T" || rc=$?
    if [ "$rc" = 0 ]; then drv_runs "$d" || rc=$?; fi
    if [ "$rc" = 77 ]; then SKIPS="$SKIPS $l"; echo "  SKIP: $l: $DRV_WHY"; continue; fi
    [ "$rc" = 0 ] || { bad "build: $l: $DRV_WHY"; continue; }
    NLEG=$((NLEG + 1))
    for p in truth compare; do for k in near far; do
        row="$p: $l: $k"
        src="$T/$p.$k"
        case $k,$(drv "$d" backend) in far,aarch64 | far,riscv64) src="$src.word" ;; esac
        rc=0; "$T/$d" < "$src" > "$T/p.$l" 2> "$T/p.err" || rc=$?
        drv_wrote "$d" "$rc" "$T/p.$l" "$T/p.err" "$row" \
            || { bad "$row: does not compile, exit $rc: $(grep -m1 '^error' "$T/p.err" || true)"; continue; }
        [ "$DRV_IMAGE" = 1 ] || continue
        sz=$(wc -c < "$T/p.$l" | tr -d ' ')
        case $k,$p,$(drv "$d" backend) in
            far,truth,aarch64 | far,truth,riscv64) min=$((4 * 1310720)) ;;
            far,compare,aarch64 | far,compare,riscv64) min=$((3 * 1310720)) ;;
            *) min=1 ;;
        esac
        [ "$sz" -ge "$min" ] || { bad "$row: an image of $sz bytes, want $min: its bodies are not far any more"; continue; }
        rc=0; DRV_TIMEOUT=20 drv_run "$d" "$T" "$T/p.$l" > "$T/p.out" 2>&1 || rc=$?
        [ "$rc" = 42 ] && ok "$row: every way lands right ($sz bytes)" \
            || bad "$row: exit $rc, want 42 (1 to 9: the check that failed) $(head -c 100 "$T/p.out" | tr '\n' ' ')"
        rm -f "$T/p.$l" "$T/p.$l.exe"
    done; done
done
[ "$NLEG" -ge 1 ] || bad "no driver was run"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not run:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows on $NLEG compilers: a condition over a body past its branch's reach goes both ways as the source says$DRV_NOTYET_SAID"
exit 0
