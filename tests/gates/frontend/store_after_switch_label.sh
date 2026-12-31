#!/bin/sh
# tests/gates/frontend/store_after_switch_label.sh — 6.8.6
#
# THE FIRST STORE BEHIND A `case` OR A `default` IS JUDGED AS ANY OTHER (no issue of its own: met beside
# docs/development/issues/archived/2026-12-28-a-pointer-to-another-struct-is-stored-in-a-typed-pointer-unchecked.md).
#
# THE DEFECT (6.8.5 and before). What a store's destination is was read from its statement's first token, and right behind
# a label that was `case`. So `case 1: s.a = mk2(4, 7);` stored what the vector's call had left in a register (7 on
# x86_64, 4 on aarch64) and `case 1: y += mk3();` added a struct's first word, both with no message, where the same line behind another statement is refused (6.7.16's D100,
# 6.7.17's D15); and a store that was refused named the label: *cannot assign 'case 1: a[1]: i64' ..*.
#
# AND IN A GENERIC. The scan that says whether a generic has an i64 instance read a store only behind a `;`, a `{` or a `}`: `case 1: y = mk3();`
# with `y: T`, called at an i64, gave the struct's first word, silently, and `case 1: z = mk3();` of an untyped copy of a T
# was refused at a struct, where it copies.
#
# AND WHERE THE LABEL'S VALUE HAS A BRACE. The walk back from the `=` stops at a `}`; in `case if (K == 3) { 1 } else { 2 }, 1:` that is the label's
# own, and `, 1: y` was read as the statement.
#
# ROWS (every error line a program gets, on every target): each store in L behind each label in B, against the same store with
# no label. The second list's stores are in a generic called at an i64 ("no i64 (or other scalar) instance"), and then at a
# struct: no error, no warning (their values: V36 of tests/tcyr/crossos/generic_struct_only_lines.tcyr). A pointer to
# another struct behind a label is struct_pointer_store_refused.sh's F4.
#
# mutant: label_is_the_statement src/frontend/parse/decl/vector.cyr _vsl_sbeg "return _vsl_lbl(S, k + 1, eq);" => "return k + 1;" -> "case 1: s.a = mk2(4, 7); (x86"
# mutant: one_label_stepped src/frontend/parse/decl/vector.cyr _vsl_lbl "    while (s < eq) {" => "    if (s < eq) {" -> "case 2: case K: s.a = mk2(4, 7); (x86"
# mutant: colon_of_a_group src/frontend/parse/decl/vector.cyr _vsl_lbl "while (t != 49 || d > 0) {" => "while (t != 49) {" -> "case kf(1, n: 2): s.a = mk2(4, 7); (x86"
# mutant: colon_left_alone src/frontend/parse/decl/vector.cyr _vsl_lbl "        if (t != 49) {\n" => "        if (0 == 0) {\n" -> "case if (K == 3) { 1 } else { 2 }: s.a = mk2(4, 7); (x86"
# mutant: label_end_is_the_statement src/frontend/parse/decl/vector.cyr _vsl_sbeg "_vsl_lbl(S, _vsl_lrest(S, k + 1, eq), eq)" => "_vsl_lbl(S, k + 1, eq)" -> "case if (K == 3) { 1 } else { 2 }, 1: s.a = mk2(4, 7); (x86"
# mutant: label_end_at_a_groups_colon src/frontend/parse/decl/vector.cyr _vsl_lrest "        if (d == 0) {\n" => "        if (0 == 0) {\n" -> "case if (K == 3) { 1 } else { 2 } + kf(1, n: 2), 1: s.a = mk2(4, 7); (x86"
# mutant: label_opens_nothing src/frontend/parse/fn/generic.cyr _gs_sopen "    if (_vsl_sbeg(S, i) == i) { return 1; }\n" => "" -> "generic: case 1: *p = mk3(); (x86"
# mutant: label_star_is_a_store src/frontend/parse/fn/generic.cyr _gs_sopen "    if (pt == 14 && TOKTYP(S, i) == 8) {" => "    if (0 == 1) {" -> "generic: case if (K == 3) { 1 } else { 2 } * 1: b.n = mk3(); (x86"
# mutant: gen_assign src/frontend/parse/fn/generic.cyr _gs_asg_sres "    if (pt == 49) { if (_gs_sopen(S, i) == 0) { return 0; } }" => "    if (pt == 49) { return 0; }" -> "generic: case 1: y = mk3(); (x86"
# mutant: gen_op_assign src/frontend/parse/decl/handle.cyr _gs_cop_asg "    if (pt == 41 || pt == 3) { return 0; }" => "    if (pt == 41 || pt == 3 || pt == 49) { return 0; }" -> "generic: case 1: y += mk3(); (x86"
# mutant: gen_deref src/frontend/parse/fn/def.cyr _gs_dsr_stmt "    if (_gs_sopen(S, i) == 0) { return 0; }" => "    if (TOKTYP(S, i - 1) == 49) { return 0; }\n    if (_gs_sopen(S, i) == 0) { return 0; }" -> "generic: case 1: *p = mk3(); (x86"
# mutant: gen_element src/frontend/parse/decl/handle.cyr _gs_sub_sres "    if (_gs_sopen(S, i) == 0) { return 0; }" => "    if (TOKTYP(S, i - 1) == 49) { return 0; }\n    if (_gs_sopen(S, i) == 0) { return 0; }" -> "generic: case 1: p[0] = mk3(); (x86"
# mutant: gen_field src/frontend/parse/decl/handle.cyr _gs_fst_sres "    if (_gs_sopen(S, i) == 0) { return 0; }" => "    if (TOKTYP(S, i - 1) == 49) { return 0; }\n    if (_gs_sopen(S, i) == 0) { return 0; }" -> "generic: case 1: b.v = mk3(); (x86"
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
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"

PRE='struct V { a: i64; b: i64; }\nstruct W { x; y; z; }\nconst K = 3;\nconst fn kf(a, n) { return a + n; }\n'
PRE="$PRE"'fn mk2(a: i64, b: i64): f64v2 { var v: f64v2; store64(&v, a); store64(&v + 8, b); return v; }\n'
PRE="$PRE"'fn mk3(): W { var w = W { 1, 2, 3 }; return w; }\n'
PRE="$PRE"'fn main(): i64 { var s = V { 1, 2 }; var c = 1; var y = 1; var pi: *i64 = &y; var a: i64[4];\n'

# a generic h, its store, and h called at an i64 or at the struct
GEN='struct W { x; y; z; }\nstruct Bx<T> { v: T; n: i64; }\nconst K = 3;\nconst fn kf(a, n) { return a + n; }\n'
GEN="$GEN"'fn mk3(): W { var w = W { 1, 2, 3 }; return w; }\nfn idv<U>(x: U): U { return x; }\n'
GEN="$GEN"'fn h<T>(x: T, p: *T, b: Bx<T>, t: W, c: i64): i64 { var y: T = x; var z = x;\n'
AT_I64='\nreturn c; }\nfn main(): i64 { var t = mk3(); var x = 5; var b = Bx<i64> { 6, 7 }; return h(x, &x, b, t, 1); }\n'
AT_W='\nreturn c; }\nfn main(): i64 { var t = mk3(); var b = Bx<W> { t, 7 }; return h(t, &t, b, t, 1); }\n'

# prog <a program> <name>, compiled by $d: its rc, and its errors with their places cut off in $T/<name>
prog() {
    printf '%b' "$1" > "$T/p.cyr"
    rc=0
    timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/bin" 2> "$T/err" || rc=$?
    sed -n 's/^error:<source>:[0-9]*:[0-9]*: //p' "$T/err" > "$T/$2"
}
# stores <row> <what stands before the store> <what stands after it>: each store of stdin behind each label of $T/labels
stores() {
    while IFS= read -r L; do
        prog "$2$L$3" alone
        if [ "$(grep -c . "$T/alone")" != 1 ] || [ "$rc" = 0 ]; then bad "$1$L ($leg): with no label it is one error: rc $rc, $(cat "$T/alone")"; continue; fi
        while IFS= read -r B; do
            prog "$2switch (c) { $B $L }$3" behind
            if [ "$rc" != 0 ] && [ ! -s "$T/bin" ] && cmp -s "$T/alone" "$T/behind"; then ok "$1$B $L ($leg)"
            else bad "$1$B $L ($leg): rc $rc, said: $(cut -c1-200 "$T/behind" | tr '\n' '|')"; fi
        done < "$T/labels"
    done
}
cat > "$T/labels" << 'END'
case 1:
default:
case 2: case K:
case (K):
case kf(1, n: 2):
case if (K == 3) { 1 } else { 2 }:
case if (K == 3) { 1 } else { 2 }, 1:
case if (K == 3) { 1 } else { 2 } + kf(1, n: 2), 1:
case if (K == 3) { 1 } else { 2 } * 1:
case 4: y = 2; case 1:
case 6, 1:
END
cat > "$T/gen" << 'END'
y = mk3();
y = idv(t);
y = t;
y += mk3();
z = mk3();
x = mk3();
*p = mk3();
p[0] = mk3();
b.v = mk3();
b.n = mk3();
END
for d in $(drv_distinct target); do
    leg=$(drv "$d" label)
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    stores '' "$PRE" '\nreturn 0; }\n' << 'END'
s.a = mk2(4, 7);
*pi = mk2(4, 7);
y += mk3();
*pi += mk3();
s.a = mk3();
s.a += mk3();
a[1] = mk3();
END
    stores 'generic: ' "$GEN" "$AT_I64" < "$T/gen"
    # at the struct each of them copies: no error and no warning behind a label
    while IFS= read -r L; do
        case $L in *+=*|p\[*|b.n*) continue ;; esac   # none is a struct's
        prog "${GEN}switch (c) { case 1: $L default: $L }$AT_W" behind
        if [ "$rc" = 0 ] && [ -s "$T/bin" ] && ! grep -aq '^error\|^warning' "$T/err"; then ok "generic at a struct: case 1: $L ($leg)"
        else bad "generic at a struct: case 1: $L ($leg): rc $rc, said: $(cut -c1-200 "$T/err" | tr '\n' '|')"; fi
    done < "$T/gen"
done

echo
floor=1358   # on 7 targets: 7 stores and a generic's 10 behind 11 labels, 7 at a struct
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
echo "PASS: $G — $GATE_ROWS rows: a store right behind a label says what it says behind another statement"
