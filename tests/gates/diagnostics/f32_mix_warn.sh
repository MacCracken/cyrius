#!/bin/sh
# f32_mix_warn.sh — 6.7.23: what an f32 meets beside another type is an f32, is widened exactly, or is diagnosed.
# issues/archived/2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.md (bhava's f32 port).
#
# THE DEFECT. The float diagnostics covered an f64 on either side and an f32's `+ - * /`. Every other mix with an f32
# compiled in silence and computed on the bits: `x < 0.5` compared x with +0.0, the low 32 bits of 0.5's binary64.
#
# THE RULE (the user's decisions, 2026-12-19, and 6.7.22's f8, 2026-12-18):
#   D1  a float literal beside an f32 is an f32, on either side of `+ - * /`, `OP=` and a comparison — also negated, in
#       parentheses or an f64 const's name. Arithmetic on literals alone is an f64's.
#   D2  an f32 value stored into an f64 slot is widened exactly, and nothing warns.
#   and what stays a mix warns, its value unchanged (ADR-002), the text naming the types in play: an f32 compared with
#   an f64 or an integer, an integer or an f64 on the left of an f32, an integer constant into a float builtin's float
#   parameter, `%` on a float, unary minus on an untyped variable that holds an f32.
#
# AXES
#   A  the filed program, verbatim: each form's value (right or not) and the texts on its line, on x86_64 (default,
#      CYRIUS_RELEASE=1, CYRIUS_DCE=1), aarch64 (qemu) and cx (cxvm), the last two built from this tree by $CC.
#   B  one form a line, compiled for x86_64: the exact text it draws, or none.
#   R  a fn's returned value, one fn a line: an integer constant in a `: f64` / `: f32` return, or in a float element of
#      `return (a, b);` / `ret2(a, b)`, warns as in every other float slot; 0, a hex pattern and a run-time word do not.
#   C  CYRIUS_TYPE_CHECK=0 silences all of it, and the binary is the warned one, byte for byte.
# The values on every target are tests/tcyr/crossos/f32_mixes.tcyr's and f32_compound_literal.tcyr's.
#
# MUTATION (2026-12-19, as CYCC): the compiler before the rule -> RED, A F1a F1b C5 on every leg and B's literal rows.
# Declared for programs/dev/mutate.cyr:
# mutant: right_literal_kept src/frontend/parse/expr/pexpr.cyr _flt_join "if (_flk_f32(S) == 1) { return st; }" => "" -> "A x86_64 F1a"
# mutant: left_literal_kept src/frontend/parse/expr/pexpr.cyr _flt_join "if (l != 0) { _flk_lset(S, l, e); return rt; }" => "" -> "B lmul"
# mutant: paren_drops_literal src/frontend/parse/expr/wide.cyr _paren_pre "k = k + 128;" => "" -> "B paren"
# mutant: minus_drops_literal src/frontend/parse/expr/factor.cyr _PARSE_FACTOR_IMPL "if (_flk_minus(S) == 1) { _cfo = 0; return 0; }" => "" -> "B neg"
# mutant: f32_stored_as_bits src/frontend/parse/expr/postfix.cyr _flt_slot "    EF32_TO(S);\n" => "" -> "A x86_64 F3a"
# mutant: builtin_argument_unjudged src/frontend/parse/expr/intrin.cyr _fb_arg "    _IFS_CHECK(S, 1, t);\n" => "" -> "A x86_64 F4a"
# mutant: left_integer_unjudged src/frontend/parse/expr/pexpr.cyr _INT_F64_MIX "fr = 2;" => "" -> "A x86_64 F2b"
# mutant: const_is_no_literal src/frontend/parse/fn/const_eval.cyr _cst_kfk "if (k == 1) { return 1; }" => "" -> "B negk"
# mutant: returned_constant_unjudged src/frontend/parse/expr/postfix.cyr _flt_ret "    _IFS_CHECK(S, _IFS_K(_rs_ftype(rs)), ti);\n" => "" -> "R ret64"
# mutant: returned_element_unjudged src/frontend/parse/expr/stamp.cyr _mret_f32_round "_flt_ret(S, GFRT(S, fi, k), t)" => "_flt_slot_r(S, GFRT(S, fi, k))" -> "R elem64"
# mutant: ret2_element_unjudged src/frontend/parse/expr/intrin.cyr PARSE_SIMD_EXT "_mret_f32_round(S, 1, r2v)" => "_mret_f32_round(S, 1, 0 - 1)" -> "R ret2b"
# CHANGELOG [6.7.23]
set -u
NAME=f32_mix_warn
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $NAME: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $NAME: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
fail=0
rows=0
bad() { echo "  FAIL: $NAME $1"; fail=$((fail + 1)); }

K0="comparison mixes f64 and integer operands"
K1="f64 arithmetic with a non-f64 right operand"
K2="integer arithmetic with an f64 right operand"
K3="unary minus on an untyped variable holding a float is integer negation (declare it f64)"
K4="an integer stored into an f64/f32 slot keeps its integer bits (write a float literal)"
K5="f32 arithmetic with a non-f32 right operand"
K7="comparison mixes f64 and f32 operands"
K8="comparison mixes f32 and integer operands"
K9="integer arithmetic with an f32 right operand"
K10="f64 arithmetic with an f32 right operand"
K11="\`%\` on an f64 is the integer remainder of its bits (call f64_fmod)"
K12="\`%\` on an f32 is the integer remainder of its bits (call f32_fmod)"
K13="unary minus on an untyped variable holding a float is integer negation (declare it f32)"

# The texts on line $2 of the diagnostics in $1, joined by `;`.
texts() { sed -n "s/^warning:<source>:$2:[0-9]*: //p" "$1" | tr '\n' ';' | sed 's/;$//'; }

# ---- A: the filed program, verbatim ----
# f32_from of the integer 7 is one of its forms, and guide_examples_compile.sh refuses that text in any test (it is 0
# there, unseen): @SEVEN@ stands for the digit here and in B, so the program built is the filed one, byte for byte.
sed 's/@SEVEN@/7/' > "$D/m.cyr" <<'CYR'
# x, y, a, b: f32; d, e: f64; n: i64. One form per line; the tag ends the line.
struct RpR { w: f64; }

fn f1a(x: f32): i64 { return x < 0.5; }                                                      # F1a
fn f1b(x: f32): i64 { return x == 0.5; }                                                     # F1b
fn f1c(x: f32): i64 { return x < 1; }                                                        # F1c
fn f1d(x: f32, n: i64): i64 { return x < n; }                                                # F1d
fn f1e(x: f32, d: f64): i64 { return x < d; }                                                # F1e
fn f1f(x: f32, d: f64): i64 { return x == d; }                                               # F1f
fn f2a(n: i64, x: f32): i64 { return n < x; }                                                # F2a
fn f2b(n: i64, x: f32): i64 { var r: f32 = n * x; return load64(&r) & 0xFFFFFFFF; }          # F2b
fn f2c(x: f32): i64 { var r: f32 = 2 * x; return load64(&r) & 0xFFFFFFFF; }                  # F2c
fn f2d(x: f32): i64 { var r: f32 = 0 - x; return load64(&r) & 0xFFFFFFFF; }                  # F2d
fn f3a(x: f32): i64 { var e: f64 = x; return load64(&e); }                                   # F3a
fn f3b(x: f32): i64 { var e: f64 = 1.0; e = x; return load64(&e); }                          # F3b
fn _rp_g(e: f64): i64 { return load64(&e); }
fn f3c(x: f32): i64 { return _rp_g(x); }                                                     # F3c
fn f3d(x: f32): i64 { var p = RpR { 1.0 }; p.w = x; var e: f64 = p.w; return load64(&e); }  # F3d
fn _rp_r(x: f32): f64 { return x; }                                                          # F3e
fn f3e(x: f32): i64 { var e: f64 = _rp_r(x); return load64(&e); }
fn f3f(a: f32, b: f32): i64 { var e: f64 = a * b; return load64(&e); }                       # F3f
fn f4a(): i64 { var e: f64 = f64_sqrt(4); return load64(&e); }                               # F4a
fn f4b(): i64 { var e: f64 = f64_floor(7); return load64(&e); }                              # F4b
fn f4c(): i64 { var r: f32 = f32_from(@SEVEN@); return load64(&r) & 0xFFFFFFFF; }                  # F4c
fn f5a(x: f32, y: f32): i64 { var r: f32 = x % y; return load64(&r) & 0xFFFFFFFF; }          # F5a
fn f5b(d: f64, e: f64): i64 { var r: f64 = d % e; return load64(&r); }                       # F5b
fn f6(d: f64, x: f32): i64 { return d < x; }                                                 # W6
fn c0(d: f64): i64 { return d < 1; }                                                         # C0
fn c5(x: f32): i64 { var r: f32 = x + 0.25; return load64(&r) & 0xFFFFFFFF; }                # C5
fn n1a(x: f32): i64 { return x < 0; }                                                        # N1a
fn n1b(x: f32): i64 { return x < f32_from(0.5); }                                            # N1b
fn n4(): i64 { var e: f64 = f64_from(7); return load64(&e); }                                # N4

fn _rp_len(s): i64 { var k = 0; while (load8(s + k) != 0) { k = k + 1; } return k; }
fn _rp_put(s): i64 { syscall(1, 1, s, _rp_len(s)); return 0; }
# v as nd hex digits, or as 0 / 1 when nd is 0.
fn _rp_val(v, nd): i64 {
    if (nd == 0) {
        if (v == 0) { _rp_put("0"); } else { _rp_put("1"); }
        return 0;
    }
    var b[16];
    var i = 0;
    while (i < nd) {
        var nib = (v >> ((nd - 1 - i) * 4)) & 15;
        if (nib < 10) { store8(&b + i, 48 + nib); } else { store8(&b + i, 87 + nib); }
        i = i + 1;
    }
    _rp_put("0x");
    syscall(1, 1, &b, nd);
    return 0;
}
fn _rp_row(tag, form, got, want, nd): i64 {
    _rp_put(tag); _rp_put(" "); _rp_put(form); _rp_put(" = "); _rp_val(got, nd);
    _rp_put(", right "); _rp_val(want, nd);
    if (got != want) { _rp_put(", wrong 1\n"); } else { _rp_put(", wrong 0\n"); }
    return 0;
}

fn main(): i64 {
    _rp_row("F1a", "x < 0.5 [x 0.25]", f1a(f32_from(0.25)), 1, 0);
    _rp_row("F1b", "x == 0.5 [x 0.5]", f1b(f32_from(0.5)), 1, 0);
    _rp_row("F1c", "x < 1 [x 0.5]", f1c(f32_from(0.5)), 1, 0);
    _rp_row("F1d", "x < n [x 0.5, n 1]", f1d(f32_from(0.5), 1), 1, 0);
    _rp_row("F1e", "x < d [x 0.25, d 0.5]", f1e(f32_from(0.25), 0.5), 1, 0);
    _rp_row("F1f", "x == d [x 0.5, d 0.5]", f1f(f32_from(0.5), 0.5), 1, 0);
    _rp_row("F2a", "n < x [n 1, x 0.5]", f2a(1, f32_from(0.5)), 0, 0);
    _rp_row("F2b", "n * x [n 2, x 1.5]", f2b(2, f32_from(1.5)), 0x40400000, 8);
    _rp_row("F2c", "2 * x [x 1.5]", f2c(f32_from(1.5)), 0x40400000, 8);
    _rp_row("F2d", "0 - x [x 1.5]", f2d(f32_from(1.5)), 0xBFC00000, 8);
    _rp_row("F3a", "var e: f64 = x [x 0.5]", f3a(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3b", "e = x [x 0.5]", f3b(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3c", "x to an f64 parameter [x 0.5]", f3c(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3d", "p.w = x, w: f64 [x 0.5]", f3d(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3e", "return x from a : f64 fn [x 0.5]", f3e(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3f", "var e: f64 = a * b [a 0.5, b 3]", f3f(f32_from(0.5), f32_from(3.0)), 0x3FF8000000000000, 16);
    _rp_row("F4a", "f64_sqrt(4)", f4a(), 0x4000000000000000, 16);
    _rp_row("F4b", "f64_floor(7)", f4b(), 0x401C000000000000, 16);
    _rp_row("F4c", "f32_from(@SEVEN@)", f4c(), 0x40E00000, 8);
    _rp_row("F5a", "x % y [x 5.5, y 2]", f5a(f32_from(5.5), f32_from(2.0)), 0x3FC00000, 8);
    _rp_row("F5b", "d % e [d 7.5, e 2]", f5b(7.5, 2.0), 0x3FF8000000000000, 16);
    _rp_row("W6", "d < x [d 0.25, x 0.5]", f6(0.25, f32_from(0.5)), 1, 0);
    _rp_row("C0", "d < 1 [d 0.5]", c0(0.5), 1, 0);
    _rp_row("C5", "x + 0.25 [x 0.5]", c5(f32_from(0.5)), 0x3F400000, 8);
    _rp_row("N1a", "x < 0 [x -1]", n1a(f32_from(-1.0)), 1, 0);
    _rp_row("N1b", "x < f32_from(0.5) [x 0.25]", n1b(f32_from(0.25)), 1, 0);
    _rp_row("N4", "f64_from(7)", n4(), 0x401C000000000000, 16);
    return 0;
}

var r = main();
syscall(60, r);
CYR
# <tag>|<1 when the value is right>|<the texts on its line>
cat > "$D/a.want" <<EOF
F1a|1|
F1b|1|
F1c|0|$K8
F1d|0|$K8
F1e|0|$K7
F1f|0|$K7
F2a|0|$K8
F2b|0|$K9
F2c|0|$K9
F2d|0|$K9
F3a|1|
F3b|1|
F3c|1|
F3d|1|
F3e|1|
F3f|1|
F4a|0|$K4
F4b|0|$K4
F4c|0|$K4
F5a|0|$K12
F5b|0|$K11
W6|0|$K7
C0|0|$K0
C5|1|
N1a|1|
N1b|1|
N4|1|
EOF
# a_leg <leg> <run command...>: the built program is $D/a_<leg>, its diagnostics $D/a_<leg>.err
a_leg() {
    leg=$1; shift
    if [ ! -s "$D/a_$leg" ]; then bad "A $leg: the filed program did not build: $(grep -m1 '^error' "$D/a_$leg.err")"; return; fi
    chmod +x "$D/a_$leg"
    "$@" > "$D/a_$leg.out" 2> /dev/null || { bad "A $leg: the filed program exited non-zero"; return; }
    while IFS='|' read -r tag right want; do
        rows=$((rows + 1))
        ln=$(grep -n "# $tag\$" "$D/m.cyr" | cut -d: -f1)
        got=$(texts "$D/a_$leg.err" "$ln")
        [ "$got" = "$want" ] || bad "A $leg $tag: '$got', want '$want'"
        row=$(grep "^$tag " "$D/a_$leg.out" || true)
        case $row in *"wrong 0"*) r=1 ;; *"wrong 1"*) r=0 ;; *) r=none ;; esac
        [ "$r" = "$right" ] || bad "A $leg $tag: value right $r, want $right ($row)"
    done < "$D/a.want"
}
"$CC" < "$D/m.cyr" > "$D/a_x86_64" 2> "$D/a_x86_64.err" || true
a_leg x86_64 "$D/a_x86_64"
CYRIUS_RELEASE=1 "$CC" < "$D/m.cyr" > "$D/a_rel" 2> "$D/a_rel.err" || true
a_leg rel "$D/a_rel"
CYRIUS_DCE=1 "$CC" < "$D/m.cyr" > "$D/a_dce" 2> "$D/a_dce.err" || true
a_leg dce "$D/a_dce"
NOTRUN=0   # rows
QA=$(command -v qemu-aarch64 || command -v qemu-aarch64-static || true)
if "$CC" < src/main_aarch64.cyr > "$D/cca" 2> /dev/null && [ -s "$D/cca" ]; then
    chmod +x "$D/cca"
    if [ -n "$QA" ]; then
        "$D/cca" < "$D/m.cyr" > "$D/a_aarch64" 2> "$D/a_aarch64.err" || true
        a_leg aarch64 "$QA" "$D/a_aarch64"
    else NOTRUN=$(grep -c . "$D/a.want" || true); echo "  SKIP: A aarch64, $NOTRUN rows (no qemu-aarch64)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
else bad "A aarch64: src/main_aarch64.cyr did not build"; fi
cxrun() { "$D/cxvm" < "$D/a_cx"; }
if "$CC" < src/main_cx.cyr > "$D/ccx" 2> /dev/null && [ -s "$D/ccx" ] && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
    chmod +x "$D/ccx" "$D/cxvm"
    "$D/ccx" < "$D/m.cyr" > "$D/a_cx" 2> "$D/a_cx.err" || true
    a_leg cx cxrun
else bad "A cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi

# ---- B: one form a line ----
# <id>|<statement in a fn with x, y: f32, d: f64, n: i64, u untyped>|<the text, or nothing>
sed 's/@SEVEN@/7/' > "$D/b.want" <<EOF
rmul|var r = x * 2.0;|
lmul|var r = 2.0 * x;|
rcmp|var r = x < 0.5;|
lcmp|var r = 0.5 < x;|
neg|var r = x * -2.0;|
lneg|var r = -2.0 * x;|
paren|var r = x * (2.0);|
lparen|var r = ((2.0)) == x;|
k|var r = x * K;|
lk|var r = K / x;|
negk|var r = x - -K;|
lnegk|var r = -K > x;|
localk|const L = 0.5; var r = L * x + L;|
chain|var r = 1.0 + x * 2.0 - 0.5 * y;|
cop|x *= 2.0; x += -0.5; x /= K;|
step|for (x = 0.0; x < 1.0; x += 0.25) { }|
field|p.s *= 2.0; var r = 2.0 * p.s;|
elem|a[1] -= 0.5; var r = a[1] <= 0.5;|
deref|*q *= 2.0; var r = 0.5 * *q;|
conv|var r = f32_from(d) * 2.0 < 0.5;|
zero|var r = x < 0;|
fzero|var r = x < 0.0;|
sum|var r = x * (0.5 + 0.25);|$K5
var|var r = x * d;|$K5
int|var r = x * 2;|$K5
copv|x *= d;|$K5
f64lit|var r = d * 2.0 < 0.5;|
elcopy|var e: f64[2]; var v = e[1]; var r = v * 2.0; var w = a[1]; var t = w * 2.0;|
f64neg|var r = -K * d;|
cint|var r = x < 1;|$K8
cintv|var r = x >= n;|$K8
cint01|var r = x < 0 - 1;|$K8
cf64|var r = x == d;|$K7
cf64l|var r = d == x;|$K7
clit2|var r = x < 0.5 + 0.25;|$K7
cleft|var r = n < x;|$K8
cleft0|var r = 0 < x;|$K8
cconv|var r = x < f32_from(0.5);|
cbool|var r = (n < x) * 3;|$K8
iadd|var r = n + x;|$K9
isub|var r = 0 - x;|$K9
imul|var r = 2 * x;|$K9
idiv|var r = n / x;|$K9
iconv|var r = 2 * f32_from(d);|$K9
ionce|var r = n + (2 * x);|$K9
icop|n += x;|$K9
icopf|n *= d;|$K2
d32|var r = d + x;|$K10
d32c|d *= x;|$K10
d32b|var r = d / f32_from(d);|$K10
dint|var r = d + 1;|$K1
bsqrt|var r = f64_sqrt(4);|$K4
badd|var r = f64_add(d, 2);|$K4
baddl|var r = f64_add(2, d);|$K4
blt|var r = f64_lt(d, 3);|$K4
bto|var r = f64_to(5);|$K4
bfrom32|var r = f32_from(@SEVEN@);|$K4
bneg|var r = f64_neg(-3);|$K4
batan|var r = f64_floor(KI);|$K4
bzero|var r = f64_add(0, d);|
bhex|var r = f64_neg(0x3FF0000000000000);|
bfrom|var r = f64_from(7);|
bto32|var r = f32_to(0x3F800000);|
brun|var r = f64_floor(u);|
bwide|var r = f64_floor(x);|
star|var e: f64[2]; var t: *f64 = &e; *t = 3;|$K4
starok|var e: f64[2]; var t: *f64 = &e; *t = 3.0; *t = x; *t = u;|
modx|var r = x % y;|$K12
modd|var r = d % 2.0;|$K11
modr|var r = n % d;|$K11
modrx|var r = n % x;|$K12
modmix|var r = d % x;|$K12
modcop|d %= 2.0;|$K11
modcopx|x %= y;|$K12
modcopi|n %= d;|$K11
modint|var r = n % 3; n %= 3;|
neg32|var c = x * 2.0; var r = -c;|$K13
neg32b|var c = f32_from(d); var e = c; var r = -e;|$K13
neg32a|var c = 0; c = x + y; var r = -c;|$K13
neg32c|var c = x * 2.0; var e = if (n > 0) { c } else { c }; var r = -e;|$K13
neg64|var c = d * 2.0; var r = -c;|$K3
widen|d = x; var e: f64 = x * y;|
EOF
{
    echo 'const K = 0.5; const KI = 7;'
    echo 'struct P { w: f64; s: f32; }'
    i=0
    while IFS='|' read -r id stmt want; do
        i=$((i + 1))
        echo "fn f$i(x: f32, y: f32, d: f64, n: i64, u): i64 { var p: P; var a: f32[2]; var q: *f32 = &a; $stmt return 0; }"
    done < "$D/b.want"
    echo 'syscall(60, 0);'
} > "$D/b.cyr"
"$CC" < "$D/b.cyr" > "$D/b_on" 2> "$D/b.err" || true
[ -s "$D/b_on" ] || bad "B: the forms did not build: $(grep -m1 '^error' "$D/b.err")"
ln=2
nw=0
while IFS='|' read -r id stmt want; do
    ln=$((ln + 1))
    rows=$((rows + 1))
    got=$(texts "$D/b.err" "$ln")
    [ "$got" = "$want" ] || bad "B $id: \`$stmt\` draws '$got', want '$want'"
    [ -z "$want" ] || nw=$((nw + 1))
done < "$D/b.want"
got=$(grep -c '^warning' "$D/b.err" || true)
[ "$got" = "$nw" ] || bad "B: $got warnings in all, want $nw"

# ---- R: a returned value ----
# <id>|<a fn>|<the texts on its line>. It was silent in every fn below; `var p: f64 = 1;` and `d(1)` were not.
cat > "$D/r.want" <<EOF
ret64|fn r1(): f64 { return 1; }|$K4
ret32|fn r2(): f32 { return 1; }|$K4
retneg|fn r3(): f64 { return -3; }|$K4
retk|fn r4(): f32 { return KI; }|$K4
retarms|fn r5(n): f64 { if (n > 0) { return 1; } return 2; }|$K4;$K4
hex32|fn r6(): f32 { return 0x3FF0000000000000; }|$K4
method|impl P { fn one(self): f64 { return 1; } }|$K4
generic|fn r7<T>(x: T): T { return 1; } fn r8(): f64 { return r7(1.5); }|$K4
inline|#inline fn r9(): f64 { return 1; } fn r10(): f64 { return r9(); }|$K4
constfn|const fn r11(): f64 { return 1; } const KR = r11();|$K4
elem64|fn r12(): (f64, i64) { return (1, 2); }|$K4
elem32|fn r13(): (i64, f32) { return (1, 2); }|$K4
elem3|fn r14(): (f64, i64, f32) { return (1, 2, -3); }|$K4;$K4
ret2a|fn r15(): (f64, i64) { ret2(1, 2); }|$K4
ret2b|fn r16(): (i64, f32) { ret2(1, 2); }|$K4
zero|fn r17(): f64 { return 0; } fn r18(): (f32, i64) { return (0, 1); }|
bare|fn r19(): f64 { return; }|
pat64|fn r20(): f64 { return 0x3FF0000000000000; }|
pat32|fn r21(): f32 { return 0x7F800000; }|
word|fn r22(p): f64 { return load64(p); } fn r23(p): (f64, i64) { return (load64(p), 1); }|
lits|fn r24(): (f64, i64) { return (1.0, 2); } fn r25(): (i64, f32) { ret2(1, 2.0); }|
int|fn r26(): i64 { return 1; } fn r27(): (i64, i64) { return (1, 2); }|
inlint|#inline fn r28(): i64 { return 1; } fn r29(): f64 { return f64_from(r28()); }|
closure|fn r30(): f64 { var q = \|x\| 1; var z = \|x\| { return 1; }; callptr(q, 1); callptr(z, 2); return 2.0; }|
EOF
{
    echo 'const KI = 7; struct P { w: f64; s: f32; }'
    sed 's/^[a-z0-9]*|//; s/|[^|]*$//; s/\\|/|/g' "$D/r.want"
    echo 'syscall(60, 0);'
} > "$D/r.cyr"
"$CC" < "$D/r.cyr" > "$D/r_on" 2> "$D/r.err" || true
[ -s "$D/r_on" ] || bad "R: the fns did not build: $(grep -m1 '^error' "$D/r.err")"
ln=1
while IFS= read -r row; do
    ln=$((ln + 1))
    rows=$((rows + 1))
    id=${row%%|*}
    want=${row##*|}
    got=$(texts "$D/r.err" "$ln")
    [ "$got" = "$want" ] || bad "R $id: \`$(sed -n "${ln}p" "$D/r.cyr")\` draws '$got', want '$want'"
done < "$D/r.want"

# ---- C: silenced, and diagnostic only ----
for p in b m r; do
    rows=$((rows + 1))
    "$CC" < "$D/$p.cyr" > "$D/c_on" 2> /dev/null || true
    CYRIUS_TYPE_CHECK=0 "$CC" < "$D/$p.cyr" > "$D/c_off" 2> "$D/c.err" || true
    got=$(grep -c '^warning' "$D/c.err" || true)
    [ "$got" = 0 ] || bad "C $p: CYRIUS_TYPE_CHECK=0 printed $got warning(s): $(grep -m1 '^warning' "$D/c.err")"
    [ -s "$D/c_on" ] && cmp -s "$D/c_on" "$D/c_off" || bad "C $p: the warned binary is not the CYRIUS_TYPE_CHECK=0 one"
done

[ "$rows" -ge $((220 - NOTRUN)) ] || bad "only $rows rows ran (220 at 6.7.23, $NOTRUN of them SKIPPED above)"
if [ "$fail" != 0 ]; then echo "FAIL: $NAME — $fail red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME — $rows rows: the filed forms on x86_64 (default, CYRIUS_RELEASE=1, CYRIUS_DCE=1), aarch64 and cx; a float literal beside an f32 is an f32 on either side, an f32 stored into an f64 widens, every other mix names its types; CYRIUS_TYPE_CHECK=0 silences and changes no byte"
