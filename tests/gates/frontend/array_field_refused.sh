#!/bin/sh
# tests/gates/frontend/array_field_refused.sh — 6.7.22
#
# INLINE ARRAY FIELDS, `name: T[N]` (the user's D1, 2026-12-18; proposals/archived/2026-12-02-inline-fixed-array-struct-fields.md):
# what is refused, each by name, at its token, with ONE error line and no binary. What compiles is
# tests/tcyr/crossos/array_struct_fields.tcyr, array_struct_field_copies.tcyr and array_struct_field_literals.tcyr.
# Agent default a9 (6.7.22): `&s.w` stays refused (6.7.13's D3 (b)), N = 0 is accepted, `s.w[i].x` and `T[N][M]` are
# refused by name, no named form, a whole copy between fields of one T[N] only.
#
#   N   a bad N: negative, a variable, a float, over 2 GiB, empty, unclosed; a struct over 2 GiB by two fields; the
#       field's uses and its literals say nothing more (N2)
#   M   two dimensions
#   E   each refused element: `Str`, the struct itself, a pointer, a tuple, u128, cstring, an enum, Vec, Vec<T>, a
#       vector, an unknown name, a struct declared below; `a[4];` with no type; a union's; every bad field reported (E14)
#   G   an array in a generic struct, once however many instances
#   V   the whole field as a value: bound, returned, an argument, a generic's argument, an operand, a method's receiver
#       (V9-V15: one error per expression, as a tuple name's)
#   W   the whole field stored: a number, a local array, another T[N], a struct call, `OP=`
#   A   `&s.w`, `&s.w[i]`, through a `*S`; `&h.p[i]` of a `*T` field names the pointer's own step
#   S   `s.w[i].x`, `s.w[i][j]`; `a[i].x` on an array, a `*T` field and a call (one rule); a range `a[0]..n` still compiles
#   L   a literal one element short, one too many, the named form, a non-bool and a struct call as an element; a whole
#       array as one is its one error (L7-L9); short after the value a nested struct carries to element 0 (L10, L11)
#       an array of zero-size elements is not walked N times (L13, L14: a 10 s limit, the builds took a minute)
#   T   a by-value call result's element assigned (a temporary), in a statement, an OP= and a for step
#       (T4-T11: its whole array, tuple or dyn field; that refusal alone, not "used as a value" besides)
#   D   #derive: N a name or an expression, a `u64` element's codec; a shape the parser refuses keeps its one error; an
#       array of structs under accessors, or of one no derive above wrote codecs for (D9-D11)
#   P   an array of structs `pts: Pt[3]`: `s.pts[i]` read, stored, stepped into, its address; the whole field as a
#       value, a literal's element, into another S[N]; a literal one value short; a second dimension; in a generic
#       struct; `s.pts += 1`, which names no refused subscript (P13)
#   R   a redefinition with another N or another T warns; the identical one is silent
#   K   the narrowing warning on an element's store, `=` and OP=, as a typed array's
#   X   the same refusals from the aarch64, cx and PE compilers
#
# mutant: no_array_arm src/frontend/parse/decl/field.cyr _field_load_on "if (IS_ARR_FIELD(ft) == 1) { return _afd_read" => "if (0 == 1) { return _afd_read" -> "V1"
# mutant: no_store_arm src/frontend/parse/decl/field.cyr _fst_on "if (IS_ARR_FIELD(ft) == 1) { return _afd_store" => "if (0 == 1) { return _afd_store" -> "W1"
# mutant: any_cell_copies src/frontend/parse/decl/array_field.cyr _afd_store "if (_fla_ft != ft) {" => "if (0 == 1) {" -> "W3"
# mutant: dims_taken src/frontend/parse/decl/array_field.cyr _sfa_cell "if (PEEKT(S) == 28) {" => "if (0 == 1) {" -> "M1"
# mutant: temp_assigned src/frontend/parse/expr/subscript.cyr _stmt_call_sub "if (n >= 0) { tmp = _afd_tmp; }" => "" -> "T1"
# mutant: no_dot_rule src/frontend/parse/expr/subscript.cyr _sub_dot "if (_mchain_at(S, GTI(S)) == 0) { return 0; }" => "if (0 == 0) { return 0; }" -> "S1"
# mutant: derive_takes_names src/frontend/lex/pp/derive.cyr PP_DARR "if (CCLASS(c) >= 3) { return PP_DARR_EXPR(S, fc); }" => "" -> "D1"
# mutant: derive_takes_exprs src/frontend/lex/pp/derive.cyr PP_DARR "if (PP_DVOPC(c) == 1) { return PP_DARR_EXPR(S, fc); }" => "" -> "D2"
# mutant: derive_u64_codec src/frontend/lex/pp/serialize.cyr PP_DARR_CHECK "if (PP_DARR_FAM(S, i) + _pp_dunseen(PP_DFT(S, i)) == 0) {" => "if (0 == 1) {" -> "D4"
# mutant: derive_oversize src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (fsz > 0x7FFFFFFF) { _pp_dfull = 0; }" => "" -> "D6d"
# mutant: short_said_too src/frontend/parse/decl/struct_lit.cyr _spi_short "if (_spi_whole(S) == 1) {" => "if (0 == 1) {" -> "L7"
# mutant: carried_ends_walk src/frontend/parse/decl/array_field.cyr _spi_arr "_sfw_have = 1; g = 0 - 1; }" => "_sfw_have = 1; }" -> "L10"
# mutant: each_operand_said src/frontend/parse/expr/wide.cyr _rv_said "var c = _tup_rv_chain(S, ti0);" => "var c = 0;" -> "V9"
# mutant: temp_said_twice src/frontend/parse/decl/array_field.cyr _fld_tmp_asg "return _afd_is_tmp(S, idx, sid);" => "return 0;" -> "T4"
# mutant: arm_is_assignment src/frontend/parse/decl/array_field.cyr _fld_tmp_asg "if (_cpf_st != beg) { return 0; }" => "" -> "T12"
# mutant: advises_subscript src/frontend/parse/decl/array_field.cyr _afd_store "if (ARR_SID(ft) > 0) { adv = " => "if (0 == 1) { adv = " -> "P13"
# mutant: zero_size_walked src/frontend/parse/decl/array_field.cyr _spi_arr_s "if (_spi_zskip(S, es) == 1) { return 0; }" => "" -> "L13"
# mutant: zero_size_baked src/frontend/parse/decl/gvar_init.cyr _spc_arr_s "if (w == 0) { return 0; }" => "" -> "L14"
# mutant: no_operand_end src/frontend/parse/decl/array_field.cyr _afd_take "if (_opd_here(S) == 0) { return 0; }" => "return 0;" -> "W7"
# mutant: struct_elem_loads src/frontend/parse/decl/array_field.cyr _afd_word "if (ARR_SID(ft) > 0) { return _ps_word(8, 0); }" => "if (ARR_SID(ft) > 0) { return _ps_word(8, 8); }" -> "P1"
# mutant: self_array src/frontend/parse/decl/array_field.cyr _sfa_sid "if (fsid == si + 1) {" => "if (0 == 1) {" -> "E2"
# mutant: struct_accessor src/frontend/lex/pp/accessor.cyr PP_DACC_ARR "if (PP_DFIELD_EK(S, fi) == 0) {" => "if (0 == 1) {" -> "D9"
# mutant: no_size_cap src/frontend/parse/decl/array_field.cyr _sdef_over "if (STRUCTSZ(S, sid - 1) <= 0x7FFFFFFF) { return 0; }" => "if (0 == 0) { return 0; }" -> "N7"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: array_field_refused: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: array_field_refused: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT"
. "$ROOT/tests/gates/gate.inc"
LEG=x86_64
BT=60   # the build's time limit, s
build() {   # <name>
    rc=0
    case $LEG in
        x86_64)  timeout $BT "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout $BT "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$? ;;
        *)       timeout $BT "$T/cc_$LEG" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$? ;;
    esac
}
# refused <row> <line:col> <message> <what> <source>: that one error line, at that place, and no warning or binary.
refused() {
    n=$(echo "$1" | tr -c 'A-Za-z0-9\n' _)$LEG
    printf '%b' "$5" > "$T/$n.cyr"
    build "$n"
    got=$(grep -aE '^(error|warning)' "$T/$n.err" || true)
    if [ "$rc" -eq 0 ]; then bad "$1 ($LEG): $4: BUILT"
    elif [ "$rc" -eq 124 ]; then bad "$1 ($LEG): $4: the compiler did not finish"
    elif [ -s "$T/$n.bin" ]; then bad "$1 ($LEG): $4: refused, with a binary"
    elif [ "$got" != "error:<source>:$2: $3" ]; then bad "$1 ($LEG): $4: $(echo "$got" | head -3 | tr '\n' '|')"
    else ok "$1 ($LEG): $4"; fi
}
# lines <row> <what> <want: every error / warning line, newline separated> <source>
lines() {
    printf '%b' "$4" > "$T/$1.cyr"
    build "$1"
    got=$(grep -aE '^(error|warning)' "$T/$1.err" || true)
    if [ "$got" = "$(printf '%b' "$3")" ]; then ok "$1: $2"; else bad "$1: $2: $(echo "$got" | tr '\n' '|')"; fi
}
runs() {   # <row> <exit> <what> <source> — and no diagnostic
    printf '%b' "$4" > "$T/$1.cyr"
    build "$1"
    if [ "$rc" -ne 0 ] || grep -qaE '^(error|warning)' "$T/$1.err"; then bad "$1: $3: $(grep -aE '^(error|warning)' "$T/$1.err" | head -2 | tr '\n' '|')"; return; fi
    chmod +x "$T/$1.bin"; x=0; timeout 10 "$T/$1.bin" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" -eq "$2" ]; then ok "$1: $3"; else bad "$1: $3: exit $x, want $2"; fi
}
M='fn main(): i64 { return 0; }\n'
D='struct S { n; w: f64[4]; g: f32[4]; p: *i64; }\n'
R='struct R { h; w: i64[3]; }\n'
EL=' takes an integer, f64, f32, bool or struct element, not '
VAL="array field 'w' used as a value - subscript an element, or copy it whole into a field of the same T[N]"
STO="cannot store this value into array field 'w' - copy a field of the same T[N], or store its elements"
DOT="a subscript's result is an element, not a struct - it has no field or method"
TMP='cannot assign to a field of a call result: the result is a temporary'

echo "N. a bad N"
refused N1 1:19 "array size must not be negative" "f32[0 - 1]" "struct S { w: f32[0 - 1]; }\n$M"
refused N2 2:19 "'v' is a variable - a const context takes only constants (literals, consts, enum constants, sizeof, const fn calls)" "a variable N; its uses and literal say nothing more" "var v = 3;\nstruct S { w: f32[v]; k; }\nfn main(): i64 { var s = S { 1.0, 2.0, 5 }; s.w[7] = 1.0; return s.k; }\n"
refused N3 1:19 "an array size must be an integer" "a float N" "struct S { w: f32[1.5]; }\n$M"
refused N4 1:19 "array too large: N * sizeof(T) must stay under 2 GiB" "2.4 GB of f64" "struct S { w: f64[300000000]; }\n$M"
refused N5 1:19 "not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic" "an empty []" "struct S { w: f64[]; }\n$M"
refused N6 1:20 "expected ']', got ';'" "an unclosed [" "struct S { k: i64[3; }\n$M"
refused N7 2:8 "struct too large: 'B' must stay under 2 GiB" "two fields past 2 GiB together" "struct A { x: u8[2000000000]; }\nstruct B { a: A; b: A; }\n$M"
echo "M. one dimension"
refused M1 1:21 "array field 'w' takes one dimension - declare it T[N * M]" "f32[2][3]" "struct S { w: f32[2][3]; x; }\nfn main(): i64 { var s: S; s.x = 1; return s.x; }\n"
echo "E. an element no subscript loads"
refused E1 2:15 "array field 'w'${EL}'Str'" "Str" "struct Str { data; len; }\nstruct S { w: Str[2]; }\n$M"
refused E2 1:15 "field 'w' makes a struct contain itself: 'S'" "the struct itself" "struct S { w: S[2]; }\n$M"
refused E3 1:15 "array field 'w'${EL}a pointer" "*i64[2]" "struct S { w: *i64[2]; }\n$M"
refused E4 1:15 "array field 'w'${EL}a tuple" "(i64, i64)[2]" "struct S { w: (i64, i64)[2]; }\n$M"
refused E5 1:15 "\`u128\` is not supported as a field type yet" "u128[2]" "struct S { w: u128[2]; }\n$M"
refused E6 1:15 "array field 'w'${EL}'cstring'" "cstring[2]" "struct S { w: cstring[2]; }\n$M"
refused E7 2:15 "array field 'w'${EL}'E'" "an enum" "enum E { A; }\nstruct S { w: E[2]; }\n$M"
refused E8 1:15 "array field 'w'${EL}'Vec'" "Vec[2]" "struct S { w: Vec[2]; }\n$M"
refused E9 1:15 "array field 'w'${EL}'Vec'" "Vec<i64>[2]" "struct S { w: Vec<i64>[2]; }\n$M"
refused E10 1:15 "vector type 'f64v2' cannot be a struct field type; field 'w'" "a vector" "struct S { w: f64v2[2]; }\n$M"
refused E11 1:15 "struct field type 'L' is declared after its use; declare it before 'S'" "a struct declared below" "struct S { w: L[2]; }\nstruct L { a; }\n$M"
refused E12 1:13 "array field 'a' states no element type - declare it with one, name: T[N]" "a[4] with no type" "struct S { a[4]; b; }\n$M"
refused E13 2:14 "array field 'w'${EL}'P'" "a union's" "enum P { A; }\nunion S { w: P[2]; k; }\n$M"
lines E14 "every bad field of a struct is reported" "error:<source>:2:15: array field 'a'${EL}'P'\nerror:<source>:2:24: array field 'b'${EL}a pointer\nerror:<source>:2:38: array size must not be negative" "enum P { A; }\nstruct S { a: P[2]; b: *P[3]; c: i64[0 - 1]; d; }\n$M"
echo "G. a generic struct"
refused G1 1:24 "array field 'w' in a generic struct is refused - declare the array in a struct with no type parameters and hold that struct" "once for its definition and two instances" "struct G<T> { v: T; w: f32[4]; }\nfn main(): i64 { var a: G<i32>; var b: G<f64>; a.w[0] = 1.0; b.w[3] = 1.0; return 0; }\n"
refused G2 1:18 "array field 'x' in a generic struct is refused - declare the array in a struct with no type parameters and hold that struct" "an array of the type parameter" "struct G<T> { x: T[2]; }\nfn main(): i64 { var a: G<i32>; a.x[0] = 1; return 0; }\n"
echo "V. the whole field is no value"
refused V1 2:38 "$VAL" "bound to a variable" "${D}fn main(): i64 { var s: S; var a = s.w; return 0; }\n"
refused V2 2:37 "$VAL" "returned" "${D}fn main(): i64 { var s: S; return s.w; }\n"
refused V3 3:32 "$VAL" "an argument" "${D}fn f(x): i64 { return x; }\nfn main(): i64 { var s: S; f(s.w); return 0; }\n"
refused V4 3:33 "$VAL" "a generic's argument" "${D}fn sz<T>(x: T): i64 { return sizeof(T); }\nfn main(): i64 { var s: S; sz(s.w); return 0; }\n"
refused V5 3:33 "$VAL" "a generic's *T argument" "${D}fn pp<T>(x: *T): i64 { return sizeof(T); }\nfn main(): i64 { var s: S; pp(s.w); return 0; }\n"
refused V6 2:37 "$VAL" "an operand" "${D}fn main(): i64 { var s: S; return s.w + 1; }\n"
refused V7 2:37 "$VAL" "a method's receiver" "${D}fn main(): i64 { var s: S; return s.w.len(); }\n"
refused V8 2:53 "field 'w' is not a struct: it has no field 'x'" "a field of it" "${D}fn main(): i64 { var s: S; s.w[0] = 1.0; return s.w.x; }\n"
DT2='struct S { n; w: i64[3]; t: (i64, i64); }\nfn mk(): S { var s: S; return s; }\n'
refused V9 3:44 "$VAL" "both operands: one error" "${DT2}fn main(): i64 { var s: S; var u: S; if (s.w == u.w) { return 1; } return 0; }\n"
refused V10 3:47 "$VAL" "three of them" "${DT2}fn main(): i64 { var s: S; var u: S; return s.w + u.w + s.w; }\n"
refused V11 3:45 "$VAL" "each in its own parentheses" "${DT2}fn main(): i64 { var s: S; var u: S; if ((s.w) == (u.w)) { return 1; } return 0; }\n"
refused V12 3:37 "$VAL" "an array, then a tuple field" "${DT2}fn main(): i64 { var s: S; return s.w + s.t; }\n"
refused V13 3:30 "$VAL" "two call results'" "${DT2}fn main(): i64 { return mk().w + mk().w; }\n"
refused V14 3:37 "$VAL" "two method receivers" "${DT2}fn main(): i64 { var s: S; return s.w.len() + s.w.len(); }\n"
lines V15 "two statements are two errors" "error:<source>:3:38: $VAL\nerror:<source>:3:51: $VAL" "${DT2}fn main(): i64 { var s: S; var a = s.w; var b = s.w; return 0; }\n"
echo "W. the whole field stored"
refused W1 2:34 "$STO" "a number" "${D}fn main(): i64 { var s: S; s.w = 5; return 0; }\n"
refused W2 2:49 "$STO" "a local array" "${D}fn main(): i64 { var s: S; var a: f64[4]; s.w = a; return 0; }\n"
refused W3 2:34 "cannot copy array field 'g: f32[4]' into 'w: f64[4]' - a whole copy needs the same T[N]" "another T" "${D}fn main(): i64 { var s: S; s.w = s.g; return 0; }\n"
refused W4 2:46 "cannot copy array field 'v: i64[4]' into 'w: i64[3]' - a whole copy needs the same T[N]" "another N" "struct R { w: i64[3]; v: i64[4]; }\nfn main(): i64 { var r: R; r.v[0] = 1; r.w = (r.v); return 0; }\n"
refused W5 4:34 "$STO" "a struct call" "${D}struct Q { a; b; c; }\nfn mk(): Q { var q: Q; return q; }\nfn main(): i64 { var s: S; s.w = mk(); return 0; }\n"
refused W7 2:48 "expected ';', got identifier 's'" "a copy with no \`;\` before the next name" "${D}fn main(): i64 { var s: S; var t: S; s.w = t.w s.n; return 0; }\n"
refused W8 2:48 "expected ';', got number 5" "... before a number" "${D}fn main(): i64 { var s: S; var t: S; s.w = t.w 5; return 0; }\n"
refused W6 2:32 "compound assignment to array field 'w' is refused - subscript an element" "OP=" "${D}fn main(): i64 { var s: S; s.w += 1; return 0; }\n"
echo "A. its address"
refused A1 2:44 "the address of a field is not taken - write \`&s + offsetof(S, w)\`" "&s.w" "${D}fn main(): i64 { var s: S; var q: *f64 = &s.w; return 0; }\n"
refused A2 2:44 "the address of a field is not taken - write \`&s + offsetof(S, w) + i * sizeof(f64)\`" "&s.w[1]" "${D}fn main(): i64 { var s: S; var q: *f64 = &s.w[1]; return 0; }\n"
refused A3 2:36 "the address of a field is not taken - 'p' is a '*S': \`p + n\` steps n records and \`&p\` is the pointer's own address; add \`offsetof(S, g) + i * sizeof(f32)\` to an untyped copy (\`var a = p; a + offsetof(S, g) + i * sizeof(f32)\`)" "&p.g[1] through a *S" "${D}fn f(p: *S): i64 { var r: *f32 = &p.g[1]; return 0; }\n$M"
refused A4 2:44 "the address of a field is not taken - write \`s.p + i\`, the pointer's own step" "&s.p[2], a *T field" "${D}fn main(): i64 { var s: S; var q: *i64 = &s.p[2]; return 0; }\n"
echo "S. an element is no struct and no array"
refused S1 2:41 "$DOT" "s.w[0].x" "${D}fn main(): i64 { var s: S; return s.w[0].x; }\n"
refused S2 2:34 "$DOT" "s.w[0].x = 5" "${D}fn main(): i64 { var s: S; s.w[0].x = 5; return 0; }\n"
refused S3 2:41 "$DOT" "s.p[0].m(1), a *T field's" "${D}fn main(): i64 { var s: S; return s.p[0].m(1); }\n"
refused S4 1:44 "$DOT" "a[0].x, an array's" "fn main(): i64 { var a: i64[4]; return a[0].x; }\n"
refused S5 3:31 "$DOT" "f()[0].x, a call's" "var b: i64[2];\nfn f(): *i64 { return &b; }\nfn main(): i64 { return f()[0].x; }\n"
refused S6 2:41 "a subscript's result is an element, not an array - a second [..] is not supported" "s.w[0][1]" "${D}fn main(): i64 { var s: S; return s.w[0][1]; }\n"
runs S7 12 "a range from an element still compiles" "fn main(): i64 { var a: i64[2]; a[0] = 3; var n = 0; for i in a[0]..6 { n += i; } return n; }\n"
echo "L. a literal"
refused L1 2:38 "missing struct field in initializer" "one element short" "${R}fn main(): i64 { var r = R { 1, 2, 3 }; return 0; }\n"
refused L2 2:42 "expected '}', got number 5" "one too many" "${R}fn main(): i64 { var r = R { 1, 2, 3, 4, 5 }; return 0; }\n"
refused L3 2:39 "named init not supported for array fields — use positional" "the named form" "${R}fn main(): i64 { var r = R { h: 1, w: 2 }; return 0; }\n"
refused L4 2:39 "cannot store a value that is not a bool into bool field 'w'" "a number into a bool element" "struct B { h; w: bool[3]; }\nfn main(): i64 { var r = B { 1, true, 5, false }; return 0; }\n"
refused L5 4:33 "cannot assign 'w: i64[3]' from 'mk', which returns the struct 'Q' - store it through a '*Q' or bind a field" "a struct call as an element" "${R}struct Q { a; b; }\nfn mk(): Q { var q: Q; return q; }\nfn main(): i64 { var r = R { 1, mk(), 3, 4 }; return 0; }\n"
refused L6 2:18 "missing struct field in initializer" "a global's, one short" "${R}var g = R { 1, 2 };\n$M"
refused L7 2:45 "$VAL" "a whole array written for its elements: no short literal besides" "${R}fn main(): i64 { var r: R; var q = R { 1, r.w }; return 0; }\n"
refused L8 3:57 "$VAL" "... in a nested struct's, and the next statement in step" "${R}struct O { a; r: R; z; }\nfn main(): i64 { var r: R; r.h = 1; var q = O { 1, 2, r.w }; return r.h; }\n"
lines L9 "two of them, and a literal short for another reason still says so" "error:<source>:2:53: array field 'a' used as a value - subscript an element, or copy it whole into a field of the same T[N]\nerror:<source>:2:58: array field 'b' used as a value - subscript an element, or copy it whole into a field of the same T[N]\nerror:<source>:3:44: missing struct field in initializer" "struct RR { a: i64[2]; b: i64[2]; }\nfn f(): i64 { var r: RR; r.a[0] = 1; var q = RR { r.a, r.b }; return 0; }\nfn main(): i64 { f(); var q = RR { 1, 2, 3 }; return 0; }\n"
NS='struct In { w: i64[2]; }\nstruct O { i: In; }\n'
refused L10 3:32 "missing struct field in initializer" "one value for a nested struct's i64[2]" "${NS}fn main(): i64 { var o = O { 5 }; return o.i.w[1]; }\n"
refused L11 3:15 "missing struct field in initializer" "... a global's" "${NS}var g = O { 5 };\n$M"
runs L12 12 "both values" "${NS}var g = O { 5, 1 };\nfn main(): i64 { var o = O { 5, 1 }; return o.i.w[0] + o.i.w[1] + g.i.w[0] + g.i.w[1]; }\n"
ZH='struct S { es: E[2000000000]; k; }\nstruct O { s: S; }\n'
BT=10
runs L13 5 "a value carried past 2e9 elements of no size builds at once" "struct E { }\n${ZH}fn main(): i64 { var o = O { 5 }; return o.s.k; }\n"
runs L14 5 "... a global's literal" "struct E { z: i64[0]; }\n${ZH}var g = S { 5 };\nfn main(): i64 { return g.k; }\n"
BT=60
echo "T. an element of a temporary"
MK="${R}fn mk(): R { var r: R; return r; }\n"
refused T1 3:28 "$TMP" "mk().w[0] = 5" "${MK}fn main(): i64 { mk().w[0] = 5; return 0; }\n"
refused T2 3:28 "$TMP" "mk().w[0] += 5" "${MK}fn main(): i64 { mk().w[0] += 5; return 0; }\n"
refused T3 3:51 "$TMP" "a for step" "${MK}fn main(): i64 { for (var i = 0; i < 2; mk().w[i] = 1) { i += 1; } return 0; }\n"
refused T4 3:25 "$TMP" "the whole field, mk().w = 5" "${DT2}fn main(): i64 { mk().w = 5; return 0; }\n"
refused T5 3:25 "$TMP" "mk().w += 5" "${DT2}fn main(): i64 { mk().w += 5; return 0; }\n"
refused T6 3:35 "$TMP" "a copy into it" "${DT2}fn main(): i64 { var s: S; mk().w = s.w; return 0; }\n"
refused T7 3:48 "$TMP" "a for step" "${DT2}fn main(): i64 { for (var i = 0; i < 2; mk().w = 1) { i += 1; } return 0; }\n"
refused T8 3:35 "$TMP" "a tuple field, mk().t = s.t" "${DT2}fn main(): i64 { var s: S; mk().t = s.t; return 0; }\n"
refused T9 3:35 "$TMP" "mk().t += s.t" "${DT2}fn main(): i64 { var s: S; mk().t += s.t; return 0; }\n"
refused T10 5:32 "$TMP" "a dyn field" "trait Tr { fn g(self): i64; }\nstruct H { d: dyn Tr; k; }\nimpl Tr for H { fn g(self): i64 { return self.k; } }\nfn mk(o: dyn Tr): H { var h: H = H { o, 1 }; return h; }\nfn f(o: dyn Tr): i64 { mk(o).d = o; return 0; }\nfn main(): i64 { return 0; }\n"
refused T11 5:39 "$TMP" "a method's result, two fields in" "${DT2}struct O { s: S; }\nimpl O { fn cp(self): O { var r: O; r.s.n = self.s.n; return r; } }\nfn main(): i64 { var o: O; o.cp().s.w = 5; return 0; }\n"
refused T12 3:44 "$VAL" "a match arm's \`=>\` is no assignment" "${DT2}fn main(): i64 { var r = 0; match 5 { mk().w => { r = 1; } _ => { r = 3; } } return r; }\n"
echo "D. #derive"
derived() {   # <row> <message> <what> <source>: the derive's one error, which has no position, and no binary
    printf '%b' "$4" > "$T/$1.cyr"; build "$1"
    if [ "$rc" -ne 0 ] && [ ! -s "$T/$1.bin" ] && [ "$(grep -aE '^(error|warning)' "$T/$1.err")" = "error: $2 (in the declaration of R)" ]; then ok "$1: $3"
    else bad "$1: $3: rc $rc $(grep -a '^error' "$T/$1.err" | head -2 | tr '\n' '|')"; fi
}
DN="#derive needs a written number as an array's size; 'w' states a name or an expression"
derived D1 "$DN" "a const's name" "const N = 3;\n#derive(accessors)\nstruct R { w: f64[N]; k; }\n$M"
derived D2 "$DN" "an expression" "#derive(Serialize)\nstruct R { k; w : f64 [ 2 * 3 ] ; }\n$M"
derived D3 "$DN" "a negative number" "#derive(accessors)\nstruct R { w: f64[-1]; k; }\n$M"
DT="#derive writes and reads an array of i8..i64, u8..u64, f64, f32, bool or a struct #derive'd above; 'w' is an array of another type"
derived D4 "$DT" "a Str element has no codec (a u64 has had one since 6.7.23)" "#derive(Deserialize)\nstruct R { w: Str[3]; k; }\n$M"
refused D5 2:19 "not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic" "an empty [] under a derive is the parser's error" "#derive(accessors)\nstruct R { w: f64[]; k; }\n$M"
refused D6 2:19 "array too large: N * sizeof(T) must stay under 2 GiB" "one over 2 GiB, with no layout error after it" "#derive(accessors)\nstruct R { w: f64[300000000]; k; }\n$M"
refused D6d 2:19 "array too large: N * sizeof(T) must stay under 2 GiB" "... under a derive that writes code from the fields: its own error does not follow" "#derive(Debug)\nstruct R { w: f64[300000000]; k; }\n$M"
refused D7 2:21 "array field 'w' takes one dimension - declare it T[N * M]" "two dimensions" "#derive(accessors)\nstruct R { w: f64[2][3]; k; }\n$M"
refused D8 2:15 "array field 'w'${EL}a pointer" "an array of pointers" "#derive(accessors)\nstruct R { w: *i64[2]; k; }\n$M"
derived D9 "#derive(accessors) reads and writes an array of integers, f64, f32 or bool; 'w' is an array of another type" "accessors of an array of structs" "#derive(accessors)\nstruct P { a; }\n#derive(accessors)\nstruct R { k; w: P[2]; }\n$M"
derived D10 "$DT" "codecs of a struct no derive registered" "struct P { a; }\n#derive(Serialize)\nstruct R { k; w: P[2]; }\n$M"
derived D11 "$DT" "... of one with accessors alone" "#derive(accessors)\nstruct P { a; b; }\n#derive(Serialize)\nstruct R { k; w: P[2]; }\n$M"
echo "P. an array of structs"
PH='struct Pt { x: i32; y; }\nstruct Pa { n; pts: Pt[3]; g: Pt[2]; z; }\n'
PSUB="cannot subscript field 'pts': a subscript takes an integer, f64, f32 or bool element - its element is struct 'Pt'"
PVAL="array field 'pts' used as a value - reach an element through a pointer, or copy it whole into a field of the same T[N]"
refused P1 3:41 "$PSUB" "s.pts[1]" "${PH}fn main(): i64 { var s: Pa; return s.pts[1]; }\n"
refused P2 3:41 "$PSUB" "s.pts[1].x" "${PH}fn main(): i64 { var s: Pa; return s.pts[1].x; }\n"
refused P3 3:34 "$PSUB" "s.pts[1].x = 5" "${PH}fn main(): i64 { var s: Pa; s.pts[1].x = 5; return 0; }\n"
refused P4 3:45 "$PSUB" "s.pts[1] = p" "${PH}fn main(): i64 { var s: Pa; var p: Pt; s.pts[1] = p; return 0; }\n"
refused P5 3:44 "the address of a field is not taken - write \`&s + offsetof(Pa, pts) + i * sizeof(Pt)\`" "&s.pts[1]" "${PH}fn main(): i64 { var s: Pa; var q: *Pt = &s.pts[1]; return 0; }\n"
refused P6 3:39 "$PVAL" "the whole field bound" "${PH}fn main(): i64 { var s: Pa; var a = s.pts; return 0; }\n"
refused P7 3:37 "cannot copy array field 'g: Pt[2]' into 'pts: Pt[3]' - a whole copy needs the same T[N]" "into another N" "${PH}fn main(): i64 { var s: Pa; s.pts = s.g; return 0; }\n"
refused P8 3:38 "missing struct field in initializer" "a literal one value short" "struct Pt { x; y; }\nstruct Q { a: Pt[2]; }\nfn main(): i64 { var q = Q { 1, 2, 3 }; return 0; }\n"
refused P9 3:42 "array field 'a' used as a value - reach an element through a pointer, or copy it whole into a field of the same T[N]" "a whole array for its elements" "struct Pt { x; y; }\nstruct Q { a: Pt[2]; }\nfn main(): i64 { var q: Q; var r = Q { q.a }; return 0; }\n"
refused P10 2:20 "array field 'w' takes one dimension - declare it T[N * M]" "two dimensions" "struct Pt { x; y; }\nstruct S { w: Pt[2][3]; }\n$M"
refused P11 2:18 "array field 'x' in a generic struct is refused - declare the array in a struct with no type parameters and hold that struct" "in a generic struct" "struct Pt { x; y; }\nstruct G<T> { x: Pt[2]; v: T; }\nfn main(): i64 { var a: G<i32>; a.v = 1; return 0; }\n"
refused P12 2:22 "array size must not be negative" "a bad N after a generic instance; its uses say nothing more" "struct B<T> { v: T; }\nstruct S { w: B<i32>[0 - 1]; k; }\nfn main(): i64 { var s = S { 1, 2 }; s.k = 1; return s.k; }\n"
refused P13 3:35 "compound assignment to array field 'pts' is refused - reach an element through a pointer" "s.pts += 1" "${PH}fn main(): i64 { var s: Pa; s.pts += 1; return 0; }\n"
echo "R. redefinition"
RD="the FIRST definition is the one used (sizeof, field offsets, every access)"
lines R1 "another N warns" "warning:<source>:2:8: struct 'R' redefined with a different layout — $RD" "struct R { w: f64[4]; }\nstruct R { w: f64[5]; }\n$M"
lines R2 "another T of the same size warns" "warning:<source>:2:8: struct 'R' redefined with a different layout — $RD" "struct R { w: f32[4]; }\nstruct R { w: i32[4]; }\n$M"
lines R3 "the identical one is silent" "" "struct R { w: f64[4]; }\nstruct R { w: f64[2 + 2]; }\n$M"
echo "K. a store narrower than its value warns"
KB='struct B { k; z: u8[3]; w: i32[3]; }\n'
NARROW="narrowing assignment (value may truncate)"
lines K1 "an i32 into a u8 element" "warning:<source>:2:56: $NARROW" "${KB}fn main(): i64 { var b: B; var q: i32 = 300; b.z[0] = q; return 0; }\n"
lines K2 "... by OP=" "warning:<source>:2:69: $NARROW" "${KB}fn main(): i64 { var b: B; var q: i32 = 300; b.z[0] = 1; b.z[0] += q; return 0; }\n"
lines K3 "one that fits is silent" "" "${KB}fn main(): i64 { var b: B; var q: i32 = 300; var r: u8 = 4; b.w[0] = q; b.z[1] = r; b.z[2] = 7; return 0; }\n"
echo "X. the other compilers"
if timeout 120 "$CC" < src/main_aarch64.cyr > "$T/cc_aarch64" 2> /dev/null && [ -s "$T/cc_aarch64" ] \
    && timeout 120 "$CC" < src/main_cx.cyr > "$T/cc_cx" 2> /dev/null && [ -s "$T/cc_cx" ]; then
    chmod +x "$T/cc_aarch64" "$T/cc_cx"
    for LEG in aarch64 cx pe; do
        refused X1 2:15 "array field 'w'${EL}'P'" "an enum element" "enum P { A; }\nstruct S { w: P[2]; }\n$M"
        refused X2 2:38 "$VAL" "the whole field as a value" "${D}fn main(): i64 { var s: S; var a = s.w; return 0; }\n"
        refused X3 2:34 "cannot copy array field 'g: f32[4]' into 'w: f64[4]' - a whole copy needs the same T[N]" "another T" "${D}fn main(): i64 { var s: S; s.w = s.g; return 0; }\n"
        refused X4 3:28 "$TMP" "an element of a temporary" "${MK}fn main(): i64 { mk().w[0] = 5; return 0; }\n"
    done
else
    bad "X1-X4: the aarch64 / cx compilers did not build from src/"
fi
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: array_field_refused — $GATE_FAILS row(s) red"; exit 1; fi
[ "$GATE_ROWS" -ge 126 ] || { echo "FAIL: array_field_refused: $GATE_ROWS rows ran (floor 126)"; exit 1; }
echo "PASS: array_field_refused — $GATE_ROWS rows: every refusal of an inline array field is one error at its token"
