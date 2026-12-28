#!/bin/sh
# tests/gates/frontend/store_after_switch_label.sh — 6.8.6
#
# THE FIRST STORE BEHIND A `case` OR A `default` IS JUDGED AS ANY OTHER (met beside docs/development/issues/2026-12-28-a-
# pointer-to-another-struct-is-stored-in-a-typed-pointer-unchecked.md: no issue of its own).
#
# THE DEFECT (6.8.5 and before). What a store's destination is was read from its statement's first token, and right behind
# a label that was `case`. So `case 1: s.a = mk2(4, 7);` stored a vector's first lane and `case 1: y += mk3();` added a
# struct's first word, both with no message, where the same line behind another statement is refused (6.7.16's D100,
# 6.7.17's D15); and a store that was refused named the label: *cannot assign 'case 1: a[1]: i64' ..*.
#
# ROWS (every error line a program gets, on every target): each store in L behind each label in B, against the same store with
# no label. A pointer to another struct behind a label is struct_pointer_store_refused.sh's F4.
#
# mutant: label_is_the_statement src/frontend/parse/decl/vector.cyr _vsl_sbeg "return _vsl_lbl(S, k + 1, eq);" => "return k + 1;" -> "case 1: s.a = mk2(4, 7); (x86"
# mutant: one_label_stepped src/frontend/parse/decl/vector.cyr _vsl_lbl "    while (s < eq) {" => "    if (s < eq) {" -> "case 2: case K: s.a = mk2(4, 7); (x86"
# mutant: colon_of_a_group src/frontend/parse/decl/vector.cyr _vsl_lbl "while (t != 49 || d > 0) {" => "while (t != 49) {" -> "case kf(1, n: 2): s.a = mk2(4, 7); (x86"
# mutant: colon_left_alone src/frontend/parse/decl/vector.cyr _vsl_lbl "        if (t != 49) {\n" => "        if (0 == 0) {\n" -> "case if (K == 3) { 1 } else { 2 }: s.a = mk2(4, 7); (x86"
set -u
G=store_after_switch_label
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
trap 'rm -rf "$T"' EXIT
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"

PRE='struct V { a: i64; b: i64; }\nstruct W { x; y; z; }\nconst K = 3;\nconst fn kf(a, n) { return a + n; }\n'
PRE="$PRE"'fn mk2(a: i64, b: i64): f64v2 { var v: f64v2; store64(&v, a); store64(&v + 8, b); return v; }\n'
PRE="$PRE"'fn mk3(): W { var w = W { 1, 2, 3 }; return w; }\n'
PRE="$PRE"'fn main(): i64 { var s = V { 1, 2 }; var c = 1; var y = 1; var pi: *i64 = &y; var a: i64[4];\n'

# prog <the statements>, compiled by $d: its errors with their places cut off, in $T/<name>
prog() {
    printf '%b' "$PRE$1\nreturn 0; }\n" > "$T/p.cyr"
    rc=0
    timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/bin" 2> "$T/err" || rc=$?
    grep -a '^error:' "$T/err" | sed 's/^error:<source>:[0-9]*:[0-9]*: //' > "$T/$2"
}
for d in $(drv_distinct target); do
    leg=$(drv "$d" label)
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    while IFS= read -r L; do
        prog "$L" alone
        if [ "$(grep -c . "$T/alone")" != 1 ] || [ "$rc" = 0 ]; then bad "$L ($leg): with no label it is one error: rc $rc, $(cat "$T/alone")"; continue; fi
        while IFS= read -r B; do
            prog "switch (c) { $B $L }" behind
            if [ "$rc" != 0 ] && [ ! -s "$T/bin" ] && cmp -s "$T/alone" "$T/behind"; then ok "$B $L ($leg)"
            else bad "$B $L ($leg): rc $rc, said: $(cut -c1-200 "$T/behind" | tr '\n' '|')"; fi
        done << 'END'
case 1:
default:
case 2: case K:
case (K):
case kf(1, n: 2):
case if (K == 3) { 1 } else { 2 }:
case 4: y = 2; case 1:
END
    done << 'END'
s.a = mk2(4, 7);
*pi = mk2(4, 7);
y += mk3();
*pi += mk3();
s.a = mk3();
s.a += mk3();
a[1] = mk3();
END
done

echo
floor=343   # 7 stores behind 7 labels on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
echo "PASS: $G — $GATE_ROWS rows: a store right behind a label says what it says behind another statement"
