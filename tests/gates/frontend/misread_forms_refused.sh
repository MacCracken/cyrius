#!/bin/sh
# tests/gates/frontend/misread_forms_refused.sh — 6.7.22
#
# FORMS THE PARSER TOOK FOR ANOTHER, each compiled with no message (the user's decisions f1, f2, f3 and f5, 2026-12-18). A
# refusal is ONE error line at its place, no warning, no binary; what stays valid runs and gives the value it gave.
#
#   F   f1: `for x in a` over a fixed array, whose first bytes were read as a vec's header (a crash): a local, a static, a
#       global, a bare and a `stack` one, every element kind, `(a)`, `&a`, `(&a)`, a capture, a generic's array (once), one
#       with no vec.cyr in the program, an `#inline` body; its loop variable adds nothing (F9) and the statement after it
#       reports its own error (F15); an array field keeps its message (F16); a typed one of no elements gives its N (F17);
#       one of empty structs at top level is typed, not bare (F18; F19 its subscript)
#       runs: a vec in a local, a global, a parameter, a field, a call's result, a `*T`, a one-word buffer (fn, top level,
#       capture); a local that shadows a global array; a range from an array's first word
#   S   f2: a float subscript, whose bits were scaled as the index (a wild read or write): a literal, 0.0 too, an f64 and
#       an f32 variable, field, element, call and builtin's result, arithmetic, an integer + f64 mix, a const, an if
#       expression, parentheses; read, stored, `OP=`, in a for's init and step; on an array, a global, a `*T`, a slice, a
#       `*T` field, an array field, a call's result, a capture; nested (one error, at the inner or the outer index); a
#       generic's at f64 alone; under `#bounds`; two in a statement are two; a malformed index says its own (S26, S27)
#       runs: f64_to, comparisons, `&`, `>>`, calls that take a float and return an integer, a `*f64` difference
#   M   f3: a `mod` with no name, which compiled and did nothing: `mod;` after `mod us;` (the fn below called by either name,
#       a struct its result), first in the file, with no `;`, at the file's end, under `pub`, with a number, a string or a
#       keyword for a name; the next declaration's own error; in an included file; `mod us.x;` and `mod us;;` keep their prefix (M12, M14)
#       runs: `mod kernel;`, a name on the next line; MH the reference tools read the names the compiler keeps
#   Z   f5: a named struct literal may leave out a field of no size, which it cannot name either; what is refused stays: a
#       field with bytes left out, beside one of no size too, in a generic, in the zone and after a statement; naming one.
#       A field whose `[N]` was refused adds nothing to that (Z6). A struct of more than 64 fields: each has its own bit, so
#       one with bytes left out (Z7 - Z9) and one given twice (Z10) are refused; ZW a complete one runs; ZK4 is in the image
#       ZK: a `kernel;` build's program reads the literal (it is in the image), with no late-initializer warning; ZK2 and
#       ZK3 the positional form, which an empty struct's field kept out of the image: it read 0
#       runs: tests/tcyr/crossos/struct_literal_named_zero_size_field.tcyr on x86_64, aarch64 and cx (ZT)
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
# L rows are the same refusals under --syntax-only (`cyrius lint`); LS1 is silent there: an unknown call's result took the
# type of its last argument, so `o.m(1.5) + 1` with `o` a sibling's struct was warned of as f64 arithmetic. LS4 - LS6 the
# other way: a value of another file's has no type there, which is not an integer, so it is no float mix and no non-pointer;
# LW1 and LW2 what this file shows is still warned of, in the arguments of an unseen call and beside an unseen value too.
# (The compiler's own --syntax-only output: `cyrius lint` forwards its errors alone.)
#
# mutant: array_walked src/frontend/parse/ctrl.cyr _for_in_arr "if (_fixed_arr(S, TOKVAL(S, nt)) == 0) { return 0; }" => "if (0 == 0) { return 0; }" -> "F1 "
# mutant: zero_n_unsaid src/frontend/parse/ctrl.cyr _for_in_arr_err "if (_fa_n >= 0) {" => "if (_fa_n > 0) {" -> "F17 "
# mutant: zero_size_is_bare src/frontend/parse/decl/tuple_lit.cyr - "_arr_gsgn(S, ew, sgn, _gai_ann(S, sti), _gai_ann(S, sti), sz_raw)" => "_arr_gsgn(S, ew, sgn, eb, _gai_ann(S, sti), sz_raw)" -> "F18 "
# mutant: address_walked src/frontend/parse/ctrl.cyr _for_in_arr "if (TOKTYP(S, nt) == 27) {" => "if (0 == 1) {" -> "F6 "
# mutant: capture_walked src/frontend/parse/ctrl.cyr _fixed_arr "return _fixed_arr_n(S, 2, ix, noff);" => "return 0;" -> "F10 "
# mutant: loop_variable_said src/frontend/parse/ctrl.cyr _for_in_arr "_ann_refd_mark(S, xoff);" => "" -> "F9 "
# mutant: vec_calls_kept src/frontend/parse/ctrl.cyr _for_in_vcall "if (bad == 1) { EMOVI(S, 0); return 0; }" => "" -> "F12 "
# mutant: unknown_call_is_float src/frontend/parse/decl/array.cyr _synonly_args "SESTYPE(S, 0);" => "" -> "LS3 "
# mutant: unseen_method_is_integer src/frontend/parse/decl/array.cyr _synonly_chain_call "    _synonly_unseen();\n" => "" -> "LS4 "
# mutant: unseen_fn_is_integer src/frontend/parse/fn/call.cyr PARSE_FNCALL "_synonly_fn_end(S, fi);" => "" -> "LS5 "
# mutant: unseen_name_is_integer src/frontend/parse/expr/undef.cyr _undef_read "_synonly_unseen();" => "" -> "LS5 "
# mutant: unseen_array_is_integer src/frontend/parse/expr/subscript.cyr _arr_sub_read "_synonly_unseen();" => "" -> "LS5 "
# mutant: unseen_is_no_pointer src/frontend/parse/decl/gvar_init.cyr _tp_warn "if (_unseen == 1) { return 0; }" => "" -> "LS6 "
# mutant: unseen_amp_warned src/frontend/parse/expr/pexpr.cyr _asw_post "if (_unseen == 1) { return 0; }" => "" -> "LS6 "
# mutant: unseen_leaks_on src/frontend/parse/stmt.cyr PARSE_STMT "_unseen = 0;" => "" -> "LW1 "
# mutant: unseen_leaks_in_zone src/frontend/parse/decl/gvar_init.cyr EMIT_GVAR_INITS "_unseen = 0;" => "" -> "LW2 "
# mutant: seen_is_unseen src/frontend/parse/decl/array.cyr _synonly_fn_end "if (_fn_nodef(S, fi) == 1) {" => "if (0 == 0) {" -> "LW1 "
# mutant: truth_test_muted src/frontend/parse/expr/pexpr.cyr _FLT_TYPE_WARN "if (kind < 3 || kind == 5) { return 0; }" => "return 0;" -> "LW1 "
# mutant: one_word_refused src/frontend/parse/ctrl.cyr _for_in_arr "if (_fa_n <= 1) { return 0; }" => "" -> "FV7 "
# mutant: float_index src/frontend/parse/expr/subscript.cyr _sub_index "if (t == F64_TYID) {" => "if (0 == 1) {" -> "S1 "
# mutant: f32_index src/frontend/parse/expr/subscript.cyr _sub_index "if (t == F32_TYID) {" => "if (0 == 1) {" -> "S4 "
# mutant: builtin_index src/frontend/parse/expr/subscript.cyr _sub_index "_FBR_ST(S)" => "GESTYPE(S)" -> "S9 "
# mutant: field_index_unread src/frontend/parse/expr/subscript.cyr _psub_addr "_sub_index(S);" => "PCMPE(S);" -> "S17 "
# mutant: slice_read_unread src/frontend/parse/expr/subscript.cyr _slice_sub_read "_sub_index(S);" => "PCMPE(S);" -> "S15 "
# mutant: slice_store_unread src/frontend/parse/expr/subscript.cyr _slice_sub_addr "_sub_index(S);" => "PCMPE(S);" -> "S16 "
# mutant: malformed_index_said src/frontend/parse/expr/subscript.cyr _sub_index "if (PEEKT(S) != 29) { return 0; }" => "" -> "S26 "
# mutant: own_error_said src/frontend/parse/expr/subscript.cyr _sub_index "if (_own_err(en, he) == 1) { return 0; }" => "" -> "S27 "
# mutant: bare_mod_taken src/frontend/parse/fn/def.cyr _tl_mod "elif (_tn_once(S, ti) == 1) {" => "elif (0 == 1) {" -> "M1 "
# mutant: bare_name_lost src/frontend/parse/fn/table.cyr FINDFN "if (_mod_bare_on == 1) {" => "if (0 == 1) {" -> "M2 "
# mutant: wrong_name_left src/frontend/parse/fn/def.cyr _mod_step "if (GTLINE(S, k) == GTLINE(S, ti)) { k = k + 1; }" => "" -> "M8 "
# mutant: next_line_stepped src/frontend/parse/fn/def.cyr _mod_step "if (GTLINE(S, k) == GTLINE(S, ti)) { k = k + 1; }" => "k = k + 1;" -> "M5:"
# mutant: dotted_name_ends src/frontend/parse/fn/def.cyr _mod_step "if (TOKTYP(S, k) == 41) {" => "if (0 == 1) {" -> "M12 "
# mutant: second_semicolon_ends src/frontend/parse/fn/def.cyr _mod_step "    STI(S, k);\n    if (TOKTYP(S, k) == 5) {" => "    STI(S, k);\n    if (0 == 1) {" -> "M14 "
# mutant: tool_names_a_keyword cbt/srcscan.cyr _src_mod_item "if (_src_reserved(b + at, ne - at) == 1) {" => "if (0 == 1) {" -> "MH "
# mutant: tool_keyword_is_a_statement cbt/srcscan.cyr _src_mod_item "{ _src_go(w, q + 1); }" => "{ }" -> "MH "
# mutant: tool_dotted_name_ends cbt/srcscan.cyr _src_mod_item "while (q < w.len && load8(b + q) == 46) {" => "while (0 == 1) {" -> "MH "
# mutant: zero_size_required src/frontend/parse/decl/struct_lit.cyr _sl_named_left "if (_fld_zsz(S, ft) == 1) { return 0; }" => "" -> "ZT "
# mutant: nothing_required src/frontend/parse/decl/struct_lit.cyr _sl_named_left "if (_fld_zsz(S, ft) == 1) { return 0; }" => "return 0;" -> "Z1 "
# mutant: empty_field_unbaked src/frontend/parse/decl/gvar_init.cyr _spc_fields "if (_fld_zsz(S, ft) == 1) { fi = fi + 1; continue; }" => "if (_fld_zsz(S, ft) == 1) { _spc_ok = 0; return 0; }" -> "ZK2"
# mutant: zero_size_unbaked src/frontend/parse/decl/gvar_init.cyr _spc_nfields "if (_fld_zsz(S, GETFTYPE(S, si, k)) == 0) { _spc_ok = 0; }" => "_spc_ok = 0;" -> "ZK1"
# mutant: field_bits_wrap src/frontend/parse/decl/struct_lit.cyr _fset_has "if ((load8(b + (k >> 3)) & (1 << (k & 7))) != 0) { return 1; }" => "if ((load64(b) & (1 << (k & 63))) != 0) { return 1; }" -> "Z7 "
# mutant: wide_literal_unbaked src/frontend/parse/decl/gvar_init.cyr _spc_nfields "if (fi < 0) { _spc_ok = 0; return 0; }" => "if (fi < 0 || fi > 62) { _spc_ok = 0; return 0; }" -> "ZK4"
set -u
G=misread_forms_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
LEGS="x86_64 aarch64 cx pe"
for p in "main_aarch64 cc_aarch64" "main_cx cc_cx"; do
    set -- $p
    if ! timeout 120 "$CC" < "src/$1.cyr" > "$T/$2" 2> /dev/null || [ ! -s "$T/$2" ]; then echo "FAIL: $G: src/$1.cyr did not build"; exit 1; fi
done
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cc_aarch64" "$T/cc_cx" "$T/cxvm"
SKIPS=0
QEMU=1
command -v qemu-aarch64 > /dev/null 2>&1 || { QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 not installed); their programs are compiled"; }

build() {   # <leg> <file> [flag]
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" ${3:-} < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        *)       timeout 60 "$T/cc_$1" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
    esac
    got=$(grep -aE '^(error|warning)' "$2.err" || true)
}
# refused <row> <line:col> <message> <what> <source>: that line alone and no binary, from each compiler.
refused() {
    printf '%b' "$5" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -eq 0 ]; then bad "$1 ($leg): $4: BUILT"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $4: refused, with a binary"
        elif [ "$got" != "error:<source>:$2: $3" ]; then bad "$1 ($leg): $4: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $4"; fi
    done
}
# linted <row> <line:col> <message> <what> <source>: the same line from --syntax-only.
linted() {
    printf '%b' "$5" > "$T/$1.cyr"
    build x86_64 "$T/$1" --syntax-only
    if [ "$rc" -ne 0 ] && [ "$got" = "error:<source>:$2: $3" ]; then ok "$1 (--syntax-only): $4"
    else bad "$1 (--syntax-only): $4: rc $rc $(echo "$got" | head -3 | tr '\n' '|')"; fi
}
# silent <row> <what> <source>: --syntax-only says nothing and exits 0.
silent() {
    printf '%b' "$3" > "$T/$1.cyr"
    build x86_64 "$T/$1" --syntax-only
    if [ "$rc" -eq 0 ] && [ -z "$got" ]; then ok "$1 (--syntax-only): $2"; else bad "$1 (--syntax-only): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; fi
}
# warned <row> <what> <every warning line, \n between; none: ''> <source>: what the compiler says of types with the flags
# `cyrius lint` passes. (It names each unseen fn too, with no place: not read here.)
warned() {
    printf '%b' "$4" > "$T/$1.cyr"
    build x86_64 "$T/$1" "--syntax-only --allow-undef"
    got=$(echo "$got" | grep -av '^warning: undefined function' || true)
    if [ "$rc" -eq 0 ] && [ "$got" = "$(printf '%b' "$3")" ]; then ok "$1 (--syntax-only): $2"; else bad "$1 (--syntax-only): $2: rc $rc $(echo "$got" | head -4 | tr '\n' '|')"; fi
}
# lines <row> <what> <every error and warning line, \n between> <source>
lines() {
    printf '%b' "$4" > "$T/$1.cyr"
    build x86_64 "$T/$1"
    if [ "$rc" -ne 0 ] && [ "$got" = "$(printf '%b' "$3")" ]; then ok "$1: $2"; else bad "$1: $2: rc $rc $(echo "$got" | tr '\n' '|')"; fi
}
# runs <row> <exit> <what> <source>: compiles with no error from each compiler and gives that exit status.
runs() {
    printf '%b' "$4" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 ($leg): $3: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=$2 ;;   # compiled only: tests/tcyr/ runs on real Windows
        esac
        if [ "$x" -eq "$2" ]; then ok "$1 ($leg): $3"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
    done
}

echo "F. for .. in over a fixed array"
V='include "lib/alloc.cyr"\ninclude "lib/vec.cyr"\n'
VH='fn mkv(): i64 { alloc_init(); var v = vec_new(); vec_push(v, 4); vec_push(v, 5); return v; }\n'
arr() { printf '%s' "\`for .. in\` walks a range or a vec, and '$1' is a fixed array - $2"; }
A3=$(arr a 'write `for i in 0..3 { .. a[i] .. }`')
AS=$(arr a 'write `for i in 0..3 { .. &a + i * sizeof(T) .. }`')
AB=$(arr a 'declare it `var a: T[N]` and write `for i in 0..N { .. a[i] .. }`')
refused F1 7:14 "$A3" "the filed program" "${V}fn main(): i64 {\n    alloc_init();\n    var a: i64[3];\n    a[0] = 1; a[1] = 2; a[2] = 3; var n = 0;\n    for x in a { n += x; }\n    return n;\n}\n"
refused F2 5:10 "$A3" "a global, at top level" "${V}var a: u8[3] = { 1, 2, 3 };\nvar n = 0;\nfor x in a { n += x; }\nsyscall(60, n);\n"
refused F3 3:38 "$AB" "a bare one" "${V}fn main(): i64 { var a[24]; for x in a { } return 0; }\n"
refused F4 3:44 "$AB" "a stack one" "${V}fn main(): i64 { stack var a[24]; for x in a { } return 0; }\n"
refused F5 3:43 "$A3" "in parentheses" "${V}fn main(): i64 { var a: f32[3]; for x in (a) { } return 0; }\n"
refused F6 3:42 "$A3" "its address" "${V}fn main(): i64 { var a: f64[3]; for x in &a { } return 0; }\n"
refused F7 3:44 "$A3" "its address in parentheses" "${V}fn main(): i64 { var a: bool[3]; for x in (&a) { } return 0; }\n"
refused F8 3:43 "$AS" "pointers" "${V}fn main(): i64 { var a: *i64[3]; for x in a { } return 0; }\n"
refused F9 2:52 "$AS" "structs, the loop variable's fields read and stored" "struct Pt { x; y; }\nfn main(): i64 { var a: Pt[3]; var n = 0; for p in a { n += p.x; p.y = n; } return n; }\n"
refused F10 3:67 "$A3" "a capture" "${V}fn main(): i64 { var a: i64[3]; var f = |k| { var n = k; for x in a { n += x; } return n; }; return callptr(f, 1); }\n"
refused F11 3:55 "$A3" "a generic's, three instances" "${V}fn g<T>(t: T): i64 { var a: T[3]; var n = 0; for x in a { n += 1; } return n; }\nfn main(): i64 { return g<i32>(1) + g<f32>(2) + g(3); }\n"
refused F12 1:42 "$A3" "no vec.cyr in the program" "fn main(): i64 { var a: i64[3]; for x in a { } return 0; }\n"
refused F13 3:78 "$AS" "u128s, the second of two statements" "${V}fn main(): i64 { var b: i64[2]; b[0] = 1; var a: u128[3]; b[1] = 2; for x in a { } return 0; }\n"
refused F14 3:43 "$A3" "named as its loop variable" "${V}fn main(): i64 { var a: i64[3];  for a in a { } return 0; }\n"
lines F15 "the next statement's own error, and the body's" "error:<source>:3:42: $A3\nerror:<source>:3:46: undefined variable 'y'\nerror:<source>:3:63: undefined variable 'zz' (missing include or enum?)" "${V}fn main(): i64 { var a: i64[3]; for x in a { y = 1; } var q = zz; return 0; }\n"
refused F16 4:51 "array field 'w' used as a value - subscript an element, or copy it whole into a field of the same T[N]" "an array field keeps its message" "${V}struct S { w: i64[3]; }\nfn main(): i64 { var s: S; s.w[0] = 1; for x in s.w { } return 0; }\n"
refused F17 2:42 "$(arr a 'write `for i in 0..0 { .. a[i] .. }`')" "one of no elements, its N given" "\nfn main(): i64 { var a: i64[0]; for x in a { } return 0; }\n"
refused F18 3:10 "$AS" "a top-level one of empty structs is typed" "struct E { }\nvar a: E[3];\nfor x in a { }\n"
refused F19 3:14 "cannot subscript 'a': a subscript takes an integer, f64, f32 or bool element - its element is a struct, pointer, enum, string or vector; use &a + i * sizeof(T)" "... and subscripted" "struct E { }\nvar a: E[3];\nsyscall(60, a[0]);\n"
linted LF1 3:42 "$A3" "a local" "${V}fn main(): i64 { var a: i64[3]; for x in a { } return 0; }\n"
linted LF2 4:28 "$AB" "a global's address" "${V}var a[3];\nfn main(): i64 { for x in  &a { } return 0; }\n"
runs FV1 45 "a vec in a local, in order" "${V}${VH}fn main(): i64 { var v = mkv(); var n = 0; for x in v { n = n * 10 + x; } return n; }\n"
runs FV2 45 "a global, at top level" "${V}${VH}var v = mkv();\nvar n = 0;\nfor x in v { n = n * 10 + x; }\nsyscall(60, n);\n"
runs FV3 99 "a parameter and a call's result" "${V}${VH}fn f(v): i64 { var n = 0; for x in v { n += x; } return n; }\nfn main(): i64 { var n = f(mkv()) * 10; for x in (mkv()) { n += x; } return n; }\n"
runs FV4 9 "a field" "${V}${VH}struct S { k; v; }\nfn main(): i64 { var s: S; s.v = mkv(); var n = 0; for x in s.v { n += x; } return n; }\n"
runs FV5 9 "a *T" "${V}${VH}fn f(p: *i64): i64 { var n = 0; for x in p { n += x; } return n; }\nfn main(): i64 { return f(mkv()); }\n"
runs FV6 9 "a local over a global array of its name" "${V}${VH}var v: i64[3];\nfn main(): i64 { var v = mkv(); var n = 0; for x in v { n += x; } return n; }\n"
runs FV7 9 "a one-word buffer that holds a vec's address" "${V}${VH}fn main(): i64 { var v[8]; store64(&v, mkv()); var n = 0; for x in v { n += x; } return n; }\n"
runs FV8 18 "... a top-level one, and a capture" "${V}${VH}var v[1];\nfn main(): i64 { store64(&v, mkv()); var w[8]; store64(&w, mkv()); var n = 0; for x in v { n += x; } var f = |k| { var m = k; for x in w { m += x; } return m; }; return callptr(f, n); }\n"
runs FV9 7 "a range from an array's first word" "fn main(): i64 { var a: i64[3]; a[0] = 3; var n = 0; for x in a..5 { n += x; } return n; }\n"

echo "S. a float subscript"
F6="a subscript's index is an integer, and this one is an f64 - convert it, \`f64_to(x)\`"
F3="a subscript's index is an integer, and this one is an f32 - convert it, \`f64_to(f32_to(x))\`"
A='fn main(): i64 { var a: i64[3]; '   # 32 characters: what follows starts at column 33
refused S1 1:52 "$F6" "the filed program" "fn main(): i64 { var a: i64[3]; a[1] = 7; return a[1.5]; }\n"
refused S2 1:35 "$F6" "the filed store" "${A}a[1.5] = 7; return 0; }\n"
refused S3 2:10 "$F6" "an f64 variable" "${A}var x: f64 = 1.0; return\n       a[x]; }\n"
refused S4 2:10 "$F3" "an f32 variable" "${A}var x: f32 = 1.0; return\n       a[x]; }\n"
refused S5 3:3 "$F6" "an f64 field, OP=" "struct S { k; d: f64; }\n${A}var s: S; s.d = 1.0;\na[s.d] += 1; return 0; }\n"
refused S6 2:3 "$F6" "an f64 element" "${A}var b: f64[2]; b[0] = 1.0;\na[b[0]] = 1; return 0; }\n"
refused S7 3:10 "$F6" "an f64 call" "fn g(): f64 { return 1.0; }\n${A}\nreturn a[g()]; }\n"
refused S8 1:42 "$F6" "arithmetic" "${A}return a[1.5 + 1.0]; }\n"
refused S9 2:10 "$F6" "a float builtin's result" "${A}var u = f64_from(2);\nreturn a[f64_sqrt(u)]; }\n"
refused S10 1:42 "$F6" "0.0" "${A}return a[0.0]; }\n"
refused S11 1:42 "$F6" "a negated one in parentheses" "${A}return a[(-1.5)]; }\n"
refused S12 1:42 "$F6" "an if expression" "${A}return a[if (a[0] == 0) { 1.5 } else { 2.5 }]; }\n"
refused S13 2:42 "$F6" "a const" "const C = 1.5;\n${A}return a[C]; }\n"
refused S14 2:10 "$F6" "a *T" "${A}var p: *i64 = &a;\nreturn p[1.5]; }\n"
SL='include "lib/slice.cyr"\n'
refused S15 3:10 "$F6" "a slice, read" "${SL}${A}var s: [i64] = 0; s.ptr = &a; s.len = 3;\nreturn s[1.5]; }\n"
refused S16 3:3 "$F6" "a slice, stored" "${SL}${A}var s: [i64] = 0; s.ptr = &a; s.len = 3;\ns[1.5] = 1; return 0; }\n"
H='struct H { p: *i64; w: i64[3]; }\nfn g(): *i64 { return 0; }\n'
refused S17 5:5 "$F6" "a *T field, stored" "${H}fn main(): i64 { var h: H;\nh.w[0] = 1;\n"'h.p[1.5] = 1; return 0; }\n'
refused S18 4:12 "$F6" "an array field" "${H}fn main(): i64 { var h: H;\nreturn h.w[1.5]; }\n"
refused S19 4:12 "$F6" "a call's result" "${H}fn main(): i64 { var h: H;\nreturn g()[1.5]; }\n"
lines S20 "a for's init and step" "error:<source>:2:8: $F6\nerror:<source>:2:30: $F6" "${A}\nfor (a[1.5] = 0; a[0] < 1; a[0 + 0.5] += 1) { } return 0; }\n"
refused S21 2:12 "$F6" "nested: the inner index" "${A}\nreturn a[a[1.5]]; }\n"
refused S22 2:10 "$F6" "nested: an f64 element as the outer one" "${A}var b: f64[2]; b[1] = 1.0;\nreturn a[b[1]]; }\n"
refused S23 4:10 "$F6" "a capture" "include \"lib/alloc.cyr\"\n${A}var x: f64 = 1.5; var f = |k| {\nvar n = k; n += 1;\nreturn a[x]; }; return callptr(f, 1); }\n"
refused S24 1:46 "$F6" "a generic at two float types, and at i64" "fn g<T>(x: T): i64 { var a: i64[3]; return a[x]; }\nfn main(): i64 { return g<f64>(1.5) + g<f64>(2.5) + g<i64>(0) + g(1.5); }\n"
refused S25 2:42 "$F6" "under #bounds" "#bounds\n${A}return a[1.5]; }\n"
refused S26 1:45 "expected ']', got ';'" "no bracket after it" "${A}return a[1.5; }\n"
refused S27 1:42 "undefined variable 'zz' (missing include or enum?)" "an undefined name in it" "${A}return a[zz + 1.5]; }\n"
lines S28 "two in a statement, and the next statement's own" "error:<source>:2:3: $F6\nerror:<source>:2:12: $F6\nerror:<source>:3:8: undefined variable 'yy' (missing include or enum?)" "${A}\na[1.5] = a[2.5];\nreturn yy; }\n"
lines S29 "an integer + f64 mix, beside its own warning" "error:<source>:2:10: $F6\nwarning:<source>:2:17: integer arithmetic with an f64 right operand" "${A}var n = 1;\nreturn a[n + 1.5]; }\n"
linted LS2 1:42 "$F6" "a literal" "${A}return a[1.5]; }\n"
silent LS3 "unknown calls that take a float" "fn f(o: T9): i64 { var a: i64[3]; return a[o.m(1.5)] + a[o.k.m(1, 2.5)] + a[g9<i64>(1.5)]; }\n"
SV='struct Q { v: f64; }\nimpl Q { fn i(self, z: f64): i64 { return 1; } }\nfn hi(z: f64): i64 { return 1; }\nfn hs(z) { return 1; }\nfn hg<T>(z: T): i64 { return 1; }\n'
SW='fn main(): i64 { var a: i64[3]; a[0] = 4; a[1] = 5; a[2] = 6; var x: f64 = 1.5; var y: f32 = 1.5; var q: Q; q.v = 1.5; '
runs SV1 55 "f64_to of an f64 and of an f32" "${SV}${SW}return a[f64_to(x)] * 10 + a[f64_to(f32_to(y))]; }\n"
runs SV2 15 "calls that take a float and return an integer" "${SV}${SW}return a[hi(x)] + a[hs(1.5)] + a[hg<f64>(x)] + a[q.i(x)] - a[callptr(&hi, x)]; }\n"
# 18, not 19: `y > 2.0` with y: f32 = 1.5 is false since the literal is an f32 (6.7.23's D1); it read 2.0 as 0.0.
runs SV3 18 "a comparison, & and >>, f64_lt, &&" "${SV}${SW}return a[x > 1.0] + a[x & 0] + a[f64_lt(x, 2.0)] + a[x >> 62] + a[x > 1.0 && y > 2.0] - 4; }\n"
runs SV4 6 "the difference of two *f64" "${SV}${SW}var d: f64[4]; var p: *f64 = &d; var r: *f64 = p + 2; return a[r - p]; }\n"
silent LS1 "a sibling's method called with a float gives no float" "fn f(o: T9): i64 { var n = o.m(1.5) + 1; return n + o.k.m(2, 1.5) * 3; }\n"

# A value of another file's: no float mix (LS4 a receiver this file cannot see, LS5 a fn, a name), no non-pointer (LS6).
U4='fn f(o: T9, x: f64, y: f32): i64 {\nx = x + o.m(1.5);\nx += o.m(x);\nx = o.m(x) * 2.0;\nx = x + o.k.m(1.5);\nif (o.m(x) > 2.0) { x = x - o.m(1); }\nx = x / o.m();\nx = x + o.d;\nx = o.d * x;\nx += o.a.b;\nx = x + o.a[1];\ny = y * o.m(1) + o.d;\nvar z: f64 = x + (o.d);\nwhile (x < o.d) { x = x + o.d; }\nreturn 0;\n}\n'
U5='var gx: f64 = 1.5;\nvar gy: f64 = gx + sib(1);\nvar gz: f64 = gx * SIBV;\nfn f(x: f64, y: f32): f64 {\nx = x + sib(1.5);\nx = sib(x) * 2.0;\nx = x + g9<i64>(1);\nx = x + sib(1).d;\nx = x - sib(1)[2];\nif (sib(x) < x) { x += sib(1); }\nx = x + SIBV;\nx = SIBV * 2.0;\nx = x + SIBA[1];\nx = x + SIBS.d;\nx = x + SIBS.m(1);\ny = y - sib(1);\nreturn x * sib(x);\n}\n'
U6='var gp: *i64 = SIBV;\nfn f(o: T9, p: *i64): i64 {\nvar a: *i64 = sib(1);\nvar b: *i64 = o.m(1);\nvar c: *i64 = o.d;\np = SIBV;\np = sib(1);\np = o.m(1);\np = g9<i64>(1);\nreturn &p - o.d;\n}\n'
warned LS4 "a sibling's method and field beside an f64 and an f32" '' "$U4"
warned LS5 "a sibling's fn, generic, global, array and struct" '' "$U5"
warned LS6 "... in a *T, and off the address of one" '' "$U6"
WA=": f64 arithmetic with a non-f64 right operand"
WT=": a truth test of a float tests its bits (-0.0 is true) - compare with 0.0"
WP=": assigning non-pointer to typed pointer"
warned LW1 "what the file shows: a fn below, an unseen call's argument, the statement after one, one nested in it, a truth test beside one" "warning:<source>:2:16$WA\nwarning:<source>:3:14$WA\nwarning:<source>:5:10$WA\nwarning:<source>:6:16$WT\nwarning:<source>:8:6$WP\nwarning:<source>:9:24$WA" 'fn f(o: T9, x: f64, p: *i64): i64 {\nx = x + lati(1);\nx = sib(x + 1);\nx = x + latf(1);\nx = x + 1;\nif (sib(1) && x) { return 1; }\np = sib(1);\np = 5;\nif (sib(1)) { x = x + 1; }\nreturn 0;\n}\nfn lati(y): i64 { return y; }\nfn latf(y): f64 { return 1.0; }\n'
warned LW2 "... and a zone global after one set from an unseen value" "warning:<source>:3:21$WA" 'var gx: f64 = 1.5;\nvar gy: f64 = gx + sib(1);\nvar gz: f64 = gx + 1;\n'

echo "M. a mod with no name"
MN="\`mod\` needs a name: \`mod NAME;\` prefixes the functions of its file, to the file's end or to its next \`mod NAME;\`"
US='mod us;\nfn a(): i64 { return 1; }\n'
refused M1 1:35 "$MN" "the filed program" 'mod us; fn a(): i64 { return 1; } mod; fn b(): i64 { return 2; } syscall(60, us_a() * 10 + us_b());\n'
refused M2 3:1 "$MN" "the fn below called by its own name" "${US}mod;\nfn b(): i64 { return 2; }\nsyscall(60, us_a() * 10 + b());\n"
refused M3 4:1 "$MN" "... its struct result bound and read, under both names" "struct P { x; y; z; }\n${US}mod;\nfn b(q): P { var p = P { 1, 2, q }; return p; }\nfn c(): i64 { var r = b(5); var s = us_b(6); return r.z + s.y; }\nsyscall(60, c());\n"
refused M4 1:1 "$MN" "first in the file" 'mod;\nfn b(): i64 { return 2; }\nsyscall(60, b());\n'
lines M5 "no ;: the next line is its own" "error:<source>:1:1: $MN\nerror:<source>:2:1: unexpected number 5" 'mod\n5;\nsyscall(60, 0);\n'
refused M6 2:1 "$MN" "at the end of the file" 'fn b(): i64 { return 2; }\nmod'
refused M7 3:5 "$MN" "under pub" "${US}pub mod;\nfn b(): i64 { return 2; }\nsyscall(60, b());\n"
refused M8 3:1 "$MN" "a number for a name" "${US}mod 5;\nfn b(): i64 { return 2; }\nsyscall(60, b());\n"
refused M9 3:1 "$MN" "a keyword for a name" "${US}mod if;\nfn b(): i64 { return 2; }\nsyscall(60, us_b());\n"
lines M10 "the next declarations' own errors" "error:<source>:3:1: $MN\nerror:<source>:4:22: undefined variable 'zz' (missing include or enum?)\nerror:<source>:5:12: expected identifier, got number 5" "${US}mod\nfn b(): i64 { return zz; }\nenum E { A 5 }\nfn main(): i64 { return b() + us_b(); }\n"
printf 'mod lb;\nfn h(): i64 { return 7; }\nmod;\nfn k(): i64 { return 8; }\n' > "$T/lb.cyr"
export CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1   # the next row's, under $T
lines M11 "in an included file: its line, and the entry's names unchanged" "error:$T/lb.cyr:3:1: $MN" "include \"$T/lb.cyr\"\nfn main(): i64 { return lb_h() + k(); }\nvar r = main();\nsyscall(60, r);\n"
refused M12 1:7 "expected ';', got '.'" "a dotted name is one error, its prefix kept" 'mod us.x;\nfn b(): i64 { return 2; }\nsyscall(60, us_b());\n'
refused M14 1:8 "unexpected ';'" "a second ; is one error, the prefix kept" 'mod us;;\nfn b(): i64 { return 2; }\nsyscall(60, us_b());\n'
refused M13 1:15 "a \`mod\` declaration belongs to the declaration section at top level, not inside a fn body" "in a fn body, its own message" 'fn b(): i64 { mod; return 2; }\nsyscall(60, b());\n'
linted LM1 3:1 "$MN" "after a mod with a name" "${US}mod;\nfn b(): i64 { return 2; }\n"
runs MV1 21 "mod kernel;, a name on the next line, one with no ;" 'mod kernel;\nfn b(): i64 { return 20; }\nmod\nus;\nfn b(): i64 { return 2; }\nmod them\nfn b(): i64 { return 1; }\nsyscall(60, kernel_b() + us_b() - them_b());\n'
# The reference tools' one reader of `mod` (cbt/srcscan.cyr) through `cyrius header`.
mkdir -p "$T/h"
printf 'mod us;\nfn a(): i64 { return 1; }\nmod\nfn b(): i64 { return 2; }\nmod;\nfn c(): i64 { return 3; }\nmod 5;\nfn d(): i64 { return 4; }\nmod if;\nfn p(): i64 { return 4; }\nmod syscall ;\nfn q(): i64 { return 4; }\nmod us.x;\nfn r(): i64 { return 4; }\nmod us . x.y\nfn s(): i64 { return 4; }\nmod sizeof;\nfn t(): i64 { return 4; }\nmod kernel;\nfn e(): i64 { return 5; }\nmod\nvar g = 1;\nfn f(): i64 { return 5; }\nmod' > "$T/h/m.cyr"
if timeout 120 "$CC" < cbt/cyrius.cyr > "$T/cyrius" 2> /dev/null && [ -s "$T/cyrius" ]; then
    chmod +x "$T/cyrius"
    x=0; got=$(cd "$T/h" && HOME="$T/h" CYRIUS_HOME="$T/h" timeout 30 "$T/cyrius" header m.cyr 2> /dev/null) || x=$?
    got=$(echo "$got" | sed -n 's/^cyr_val \([a-z_]*\)(void);$/\1/p' | tr '\n' ' ')
    if [ "$x" -eq 0 ] && [ "$got" = "us_a us_b us_c us_d us_p us_q us_r us_s sizeof_t kernel_e kernel_f " ]; then ok "MH (cyrius header): a bare mod changes no name below it"
    else bad "MH (cyrius header): a bare mod changes no name below it: rc $x: $got"; fi
else bad "MH (cyrius header): cbt/cyrius.cyr did not build"; fi

echo "Z. a named literal short of a field of no size"
MS="missing struct field in initializer"
ZE='struct E { }\nstruct S { k; e: E; m; }\n'
refused Z1 3:39 "$MS" "a field with bytes left out" "${ZE}fn main(): i64 { var s = S { k: 5     }; return s.k; }\n"
refused Z2 3:21 "$MS" "... the first one, in the zone" "${ZE}var s = S { m: 5    };\nfn main(): i64 { return s.m; }\n"
refused Z3 4:21 "$MS" "... after the first statement" "${ZE}syscall(1, 1, \"\", 0);\nvar s = S { m: 5    };\nsyscall(60, s.m);\n"
refused Z4 3:39 "$MS" "... of a generic struct" "struct E { }\nstruct G<T> { v: T; e: E; m; }\nfn main(): i64 { var s = G<i64> { v: 5}; return s.v; }\n"
refused Z5 3:45 "named init not supported for nested struct fields — use positional" "naming one of no size" "${ZE}fn main(): i64 { var s = S { k: 5, m: 6, e: 1 }; return s.k; }\n"
refused Z6 1:22 "array size must not be negative" "a refused [N] is the one error" "struct S { k; w: i64[0 - 1]; }\nfn main(): i64 { var s = S { k: 5 }; return s.k; }\n"
# wide <from> <to> <head> <tail>: `<head>N<tail>`, one for each N of from .. to; the tail's `@` is N.
wide() { awk -v a="$1" -v b="$2" -v h="$3" -v t="$4" 'BEGIN { for (i = a; i <= b; i++) { u = t; gsub(/@/, i, u); printf "%s%d%s", h, i, u } }'; }
ZF="$(wide 0 62 a ';') "   # 63 fields: the one of no size is at 63, `z` at 64, the place of `a0` in a 64-bit word
ZL=$(wide 0 62 a ': @, ')
ZB="struct E { }\nstruct B { ${ZF}e: E; z; }\n"
refused Z7 4:1 "$MS" "the 65th of 65 fields left out, the 64th of no size" "${ZB}fn main(): i64 { var b = B { ${ZL}\n}; return b.z; }\n"
refused Z8 4:1 "$MS" "... in the zone" "${ZB}var b = B { ${ZL}\n};\nsyscall(60, b.z);\n"
refused Z9 3:1 "$MS" "the last two of 66 left out" "struct B { $(wide 0 65 a ';') }\nfn main(): i64 { var b = B { $(wide 0 63 a ': @, ')\n}; return b.a65; }\n"
refused Z10 3:6 "struct field initialized twice" "the 65th given twice" "struct B { $(wide 0 65 a ';') }\nfn main(): i64 { var b = B { $(wide 0 65 a ': @, ')\na64: 1 }; return b.a65; }\n"
runs ZW 76 "complete literals of 66 and of 256 fields" "struct B { $(wide 0 65 a ';') }\nstruct C { $(wide 0 255 a ';') }\nvar g = B { $(wide 0 65 a ': @, ') };\nfn main(): i64 { var b = B { $(wide 0 65 a ': @, ') }; var c = C { $(wide 0 255 a ': @, ') }; return b.a0 + b.a1 + b.a64 + c.a0 + c.a255 - c.a192 - g.a65 + 13; }\n"
kernel() {   # <row> <exit> <what> <source>: an ELF64 kernel build, no diagnostic, its program's exit status
    printf '%b' "$4" > "$T/$1.cyr"
    rc=0; CYRIUS_ELF64_KERNEL=1 timeout 60 "$CC" < "$T/$1.cyr" > "$T/$1.k" 2> "$T/$1.err" || rc=$?
    got=$(grep -aE '^(error|warning)' "$T/$1.err" || true)
    if [ "$rc" -ne 0 ] || [ -n "$got" ] || [ ! -s "$T/$1.k" ]; then bad "$1: $3: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; return; fi
    chmod +x "$T/$1.k"; x=0; timeout 10 "$T/$1.k" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" -eq "$2" ]; then ok "$1: $3"; else bad "$1: $3: exit $x, want $2"; fi
}
kernel ZK1 56 "the named literal in a kernel image" "kernel;\n${ZE}var g = S { m: 6, k: 5 };\nsyscall(60, g.k * 10 + g.m);\n"
kernel ZK2 56 "the positional one, of an empty struct between two fields" "kernel;\\n${ZE}var g = S { 5, 6 };\\nsyscall(60, g.k * 10 + g.m);\\n"
kernel ZK3 56 "... of an array of them, of a struct and a union that hold none" "kernel;\\nstruct E { }\\nunion U { }\\nstruct F { e: E; w: i64[0]; }\\nstruct S { a: E[3]; k; f: F; u: U; m; }\\nvar g = S { 5, 6 };\\nsyscall(60, g.k * 10 + g.m);\\n"
kernel ZK4 66 "a named one of 66 fields" "kernel;\\nstruct B { $(wide 0 65 a ';') }\\nvar g = B { $(wide 0 65 a ': @, ') };\\nsyscall(60, g.a65 + g.a1 + g.a0);\\n"
cat tests/tcyr/crossos/struct_literal_named_zero_size_field.tcyr > "$T/ZT.in"
for leg in x86_64 aarch64 cx; do
    cp "$T/ZT.in" "$T/ZT.cyr"
    build "$leg" "$T/ZT"
    if [ "$rc" -ne 0 ] || [ ! -s "$T/ZT.$leg" ]; then bad "ZT ($leg): the crossos file: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
    chmod +x "$T/ZT.$leg"
    x=0
    case $leg in
        x86_64)  timeout 20 "$T/ZT.$leg" > "$T/ZT.out" 2>&1 < /dev/null || x=$? ;;
        aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                 timeout 60 qemu-aarch64 "$T/ZT.$leg" > "$T/ZT.out" 2>&1 < /dev/null || x=$? ;;
        cx)      timeout 60 "$T/cxvm" < "$T/ZT.$leg" > "$T/ZT.out" 2>&1 || x=$? ;;
    esac
    if [ "$x" -eq 0 ] && grep -qa "^20 passed, 0 failed" "$T/ZT.out"; then ok "ZT ($leg): the crossos file, 20 assertions"
    else bad "ZT ($leg): the crossos file: exit $x $(grep -a 'FAIL\|passed' "$T/ZT.out" | head -3 | tr '\n' '|')"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((346 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: each form is one error at its place on four compilers, and what stays valid gives the value it gave"
