#!/bin/sh
# tests/gates/frontend/slice_store_both_words.sh — 6.8.5
#
# A SLICE STORED INTO A SLICE BRINGS ITS LENGTH, `&b` OF AN ARRAY `var b: U[N]` ITS N, AND 0 CLEARS BOTH WORDS; ANY OTHER
# VALUE HAS NO LENGTH AND IS REFUSED (the user's decisions, 2026-12-25; docs/development/
# issues/archived/2026-12-25-a-slice-from-a-pointer-or-a-slice-has-no-length-of-its-own.md).
#
# THE DEFECT (5.8.10 - 6.8.4, every target). A slice is two words, `.ptr` and `.len`. In a fn `var r: [T] = s;` put s's
# pointer into both, so r's length was an address and the bounds check of `r[i]` let every index through: `r[9000]` read far
# past the array. (At top level the length was 0.) `u = s;` stored the pointer alone, so u kept the length it had (0: no element at all; a longer one: reads past
# the end). `s = 0;` cleared the pointer alone, so `s[0]` read address 0 instead of stopping. `var g: [T] = &b;` and `= p;`
# went the same two ways, and so did each assignment.
#
# THE FIX. The read of a slice by its name leaves a stamp that says where both words are (`_SLV_MARK`), as a u128's does,
# and the two places that store a value into a slice (the declaration, and the assignment with the for step) take both from
# there (`_slv_put`, parse/expr/wide.cyr). `&b` leaves one with b's N and the bytes of its element (`_sla_mark`). The name,
# `&b` or the constant 0 has to be ALL of the value (`z && 0` is not), and the slice's stamp goes where a backend takes code
# back (`_cg_stamps_void`): `p + (0)` on aarch64 ends at the code address its `(0)` did. Another element width is refused by
# name; one that comes from a generic's T, in the instance it is wrong in.
#
# ROWS. V: the issue's program. B: an index out of the copied range stops ("slice bounds violation", exit 134), where it
# read. E: another element width, refused once, at the source's name, and no binary is written; R: a value with no length,
# the same; F: generics; U: a width that is not known is not judged, so a declaration that was refused stays one error, and
# --syntax-only takes another file's names; Z: slices of no element width. C: in an `async fn` that awaits in its own body
# (CYRIUS_ASYNC=1, which a .tcyr cannot set), on x86_64, and on aarch64 and riscv64 under qemu, whose compilers are built
# from this tree. A: aarch64's `p + (0)`, refused there too. T: tests/tcyr/crossos/slice_store_both_words.tcyr plain, with
# CYRIUS_RELEASE=1 and with CYRIUS_BOUNDS=1, and on cx (on the five hosts it runs with the corpus).
#
# mutant: length_not_copied src/frontend/parse/expr/wide.cyr _slv_put "EW128_ACCM(S, 2);" => "ELOAD64(S); ESTOC(S);" -> "B2 "
# mutant: zero_leaves_length src/frontend/parse/expr/wide.cyr _slv_put "EW128_ACCI(S, 2);" => "ESTOC(S);" -> "B3 "
# mutant: array_address_for_its_length src/frontend/parse/expr/wide.cyr _sla_put "    EMOVI(S, _sla_n);\n" => "" -> "B8 "
# mutant: array_width_unchecked src/frontend/parse/expr/wide.cyr _sla_put "    if (_slv_width_ok(S, w) == 0) { return 1; }\n" => "" -> "E10 "
# mutant: captured_array_unmarked src/frontend/parse/expr/factor.cyr _pf_amp "                    _sla_mark(S, 2, acap_esl);   # 6.8.5: the closure's copy of an array\n" => "" -> "B9 "
# mutant: global_padding_counted src/frontend/parse/decl/array.cyr _arr_slw "- pad) / _asw_n" => ") / _asw_n" -> "B10 "
# mutant: no_length_unsaid src/frontend/parse/expr/wide.cyr _slv_put "    _slv_refuse(S, pk, pv, w, a, n);\n" => "" -> "R1 "
# mutant: u128_marked_a_slice src/frontend/parse/types/slice_type.cyr _sl_slice "    if (TOKTYP(S, ann) == 105) { return SLSLICE(S, li, 0); }\n" => "" -> "R14 "
# mutant: said_after_the_value's src/frontend/parse/expr/wide.cyr _slv_refuse "    if (_had_error == 1) { if (_err_n != _flt_en) { return 0; } }\n" => "" -> "U6 "
# mutant: the_steps_errors_are_the_bodys src/frontend/parse/ctrl.cyr _for_step_assign "        _flt_en = _err_n;" => "       " -> "U8 "
# mutant: another_files_name_judged src/frontend/parse/expr/wide.cyr _slv_refuse "_panic == 1 || _unseen == 1" => "_panic == 1" -> "U9 "
# mutant: another_files_array_judged src/frontend/parse/expr/factor.cyr _pf_amp "    _synonly_unseen();" => "    " -> "U9 "
# mutant: refused_variable_judged src/frontend/parse/expr/wide.cyr _slv_refuse "        if (k < 0) { return 0; }\n" => "" -> "U7 "
# mutant: width_unchecked src/frontend/parse/expr/wide.cyr _slv_width_ok "    if (sw == dw) { return 1; }" => "    return 1;" -> "E1 "
# mutant: only_wide_into_narrow src/frontend/parse/expr/wide.cyr _slv_width_ok "    if (sw == dw) { return 1; }" => "    if (sw <= dw) { return 1; }" -> "E8 "
# mutant: top_level_target_unchecked src/frontend/parse/expr/wide.cyr _slv_store "return _slv_put(S, 2, idx, gw, st);" => "_slv_w = gw; return _slv_put(S, 2, idx, gw, st);" -> "E9 "
# mutant: template_judged_at_once src/frontend/parse/expr/wide.cyr _slw_tdep "    if (fi < 0) { return 0; }" => "    return 0;" -> "F1 "
# mutant: stand_in_width_judged src/frontend/parse/expr/wide.cyr _slv_width_ok "    if ((((_slv_w | w) >> 41) & 1) == 1) { return 1; }" => "" -> "U1 "
# mutant: unknown_name_has_width_8 src/frontend/parse/types/slice_type.cyr _slw_unk "    if (c == 0) { return 1; }" => "" -> "U5 "
# mutant: no_width_no_slice src/frontend/parse/types/slice_type.cyr _slw "    var k = 1 << 42;" => "    if (w <= 0) { return 0; }\n    var k = 1 << 42;" -> "Z1 "
# mutant: names_of_the_base src/frontend/parse/expr/wide.cyr _slw_tdep "    fi = _gtw_tf(fi);\n" => "" -> "F12 "
# mutant: used_template_not_judged src/frontend/parse/expr/pexpr.cyr _gtw_say "{ _slv_width_err(S, t, k >> 32, k & 0xFFFFFFFF); }" => "{ }" -> "F3 "
# mutant: part_of_a_value_taken src/frontend/parse/expr/wide.cyr _slv_put "    if (one == 1) {" => "    if (0 == 0) {" -> "A0 "
# mutant: capture_unmarked src/frontend/parse/expr/factor.cyr - "                        _cl_slv_mark(S, cl_esl, cl_capi);   # 6.8.5\n" => "" -> "B5 "
# mutant: top_level_width_unknown src/frontend/parse/decl/gvar.cyr _w16_global_init "        _gv_slw_set(vi, _slw(S, ew, ann));\n" => "" -> "B6 "
# mutant: refused_per_instance src/frontend/parse/expr/wide.cyr _slv_width_err "    if (_tn_once(S, n) == 0) { return 0; }" => "" -> "E6 "
# mutant: reported_at_the_end src/frontend/parse/expr/wide.cyr _slv_width_err "    STI(S, n);\n" => "" -> "E1 "
# mutant: str_has_no_length src/frontend/parse/expr/wide.cyr _slv_refuse "if (_slv_is_str(S, a, n, nt) == 1) { k = 3; }" => "" -> "S1 "
# mutant: bytes_counted_as_elements src/frontend/parse/expr/wide.cyr _slv_str_say "(w & 0xFFFFFFFF) != 1 || " => "" -> "S9 "
# mutant: str_field_unseen src/frontend/parse/expr/wide.cyr _slv_is_str "    if (_fls_beg == a) { if (_fls_end == a + n) { return 1; } }\n" => "" -> "S6 "
# mutant: str_call_unseen src/frontend/parse/expr/wide.cyr _slv_is_str "    if (_sarg_call_rs(S, a) == ss) { return 1; }\n" => "" -> "S7 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=slice_store_both_words
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"   # drivers.inc asks it of every gate that calls drv_run; this one runs no PE
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH CYRIUS_PIE CYRIUS_POISON \
    CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
export CYRIUS_ASYNC=1
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
skips=0

H='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/slice.cyr"
include "lib/async.cyr"
var gi: i64[4];
enum K { NONE = 0; SOME = 1; }'
src() { printf '%s\n%s\n' "$H" "$2" > "$T/$1.cyr"; }
body() { src "$1" "fn f(): i64 { $2 }
fn main(): i64 { alloc_init(); return f(); }
var e = main();
syscall(60, e);"; }
# built <id> [<compiler>]: $T/<id>.cyr -> $T/<id>.out
built() {
    brc=0
    timeout 60 "${2:-$CC}" < "$T/$1.cyr" > "$T/$1.out" 2> "$T/$1.err" || brc=$?
    if [ "$brc" -ne 0 ] || [ ! -s "$T/$1.out" ]; then return 1; fi
    chmod +x "$T/$1.out"
}
# runs <id> <exit> <stdout, stderr> <what> [<compiler> <runner>]
runs() {
    if ! built "$1" "${5:-$CC}"; then bad "$1 $4: did not build: $(grep -m1 '^error' "$T/$1.err")"; return 0; fi
    got=0
    timeout 60 ${6:-} "$T/$1.out" > "$T/$1.txt" 2>&1 || got=$?
    say=$(tr '\n' ' ' < "$T/$1.txt" | sed 's/ *$//')
    if [ "$got" = "$2" ] && [ "$say" = "$3" ]; then ok "$1 $4: exit $got${say:+, '$say'}"
    else bad "$1 $4: exit $got, '$say' (want $2, '$3')"; fi
}
# refused <id> <fragment> <what>: one error, whose caret stands under the source slice's name
refused() {
    if built "$1"; then bad "$1 $3: BUILT"; return 0; fi
    nm=$(echo "$2" | sed -n "s/^slice '\([a-z]*\)'.*/\1/p")
    under=$(grep -m1 -A2 '^error' "$T/$1.err" | awk -v n="${#nm}" 'NR == 2 { l = $0 } NR == 3 { print substr(l, index($0, "^"), n) }')
    n=$(grep -c '^error' "$T/$1.err" || true)
    if ! grep -m1 '^error' "$T/$1.err" | grep -qF "$2"; then bad "$1 $3: not as expected: $(grep -m1 '^error' "$T/$1.err")"
    elif [ "$n" -ne 1 ]; then bad "$1 $3: $n error lines (want 1)"
    elif [ "$under" != "$nm" ]; then bad "$1 $3: the caret is under '$under', not '$nm'"
    elif [ -s "$T/$1.out" ]; then bad "$1 $3: refused, but a binary was written"
    else ok "$1 $3: refused once"; fi
}

# --- V: the issue's program. It printed 1 4 0 1 1 0: g's length was the array's address, r's the array's and u's 0.
cat > "$T/V1.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/slice.cyr"
fn sp(): i64 { return syscall(SYS_WRITE, 1, " ", 1); }
fn main(): i64 {
    alloc_init();
    var b: i64[4]; b[0] = 1; b[1] = 2; b[2] = 3; b[3] = 4;
    var s: [i64] = 0; slice_set(&s, &b, 4);
    var g: [i64] = &b;
    fmt_int(g.len == &b); sp(); fmt_int(g[3]); sp();
    var r: [i64] = s;
    fmt_int(r.len == 4); sp(); fmt_int(r.len == &b); sp();
    var u: [i64] = 0; u = s;
    fmt_int(slice_ptr(&u) == &b); sp(); fmt_int(u.len); syscall(SYS_WRITE, 1, "\n", 1);
    return 0;
}
syscall(60, main());
EOF
runs V1 0 "0 4 1 0 1 4" "the issue's program"

# --- B: out of the copied range
BV="slice bounds violation"
S='var s: [i64] = 0; slice_set(&s, &gi, 4);'
body B1 "$S var r: [i64] = s; return r[9000];"
runs B1 134 "$BV" "r[9000] after var r: [i64] = s (it read)"
body B2 "$S var u: [i64] = 0; slice_set(&u, &gi, 4000); u = s; return u[4];"
runs B2 134 "$BV" "u[4] after u = s, u longer before (it read)"
body B3 "$S s = 0; return s[0];"
runs B3 134 "$BV" "s[0] after s = 0 (it was a segmentation fault)"
body B4 "$S for (var i = 0; i < 1; s = (0)) { i = i + 1; } return s[0];"
runs B4 134 "$BV" "s[0] after a for step s = (0)"
body B5 "$S var c = |k| { var r: [i64] = s; return r[k]; }; return fncall1(c, 4);"
runs B5 134 "$BV" "r[4] in a closure, from the slice it captured"
src B6 'alloc_init();
var gs: [i64] = 0;
fn f(): i64 { var r: [i64] = gs; return r[4]; }
slice_set(&gs, &gi, 4);
var gr: [i64] = gs;
fmt_int(slice_len(&gr));
var e = f();
syscall(60, e);'
runs B6 134 "4$BV" "top-level slices: gr from gs, then r[4] from gs"
body B7 "$S gi[3] = 9; var r: [i64] = s; var u: [i64] = 0; u = r; return u[3] * 10 + u.len;"
runs B7 94 "" "in range, it reads"
body B8 "var c: u8[5]; var s: [u8] = &c; return s[5];"
runs B8 134 "$BV" "s[5] of var s: [u8] = &c, a u8[5] (it read)"
body B12 "var c: u8[5]; c[4] = 7; var s: [u8] = 0; slice_set(&s, 8, 9); s = &c; return s.len * 10 + s[4];"
runs B12 57 "" "s = &c over a longer one, its last element"
body B9 "var b: i64[3]; b[2] = 5; var c = |k| { var r: [i64] = &b; if (r.len != 3 || r[2] != 5) { return 1; } return r[k]; }; return fncall1(c, 3);"
runs B9 134 "$BV" "r[3] in a closure, from the i64[3] it captured"
src B10 'struct S3 { a: u8; b: u8; c: u8; }
var gs: S3[2];
fn f(): i64 { var s: [S3] = &gs; return slice_len(&s) * 10 + (slice_ptr(&s) == &gs); }
syscall(60, f());'
runs B10 21 "" "a global of two 3-byte structs, which has 8 bytes"
src B11 'alloc_init();
var ta: i64[3];
var gs: [i64] = &ta;
fn f(): i64 { var r: [i64] = gs; return r[3]; }
fmt_int(slice_len(&gs));
var e = f();
syscall(60, e);'
runs B11 134 "3$BV" "a top-level slice from a top-level array"

# --- E: another element width
W="has 8-byte elements and goes into a slice of 1-byte ones"
body E1 "$S var r: [u8] = s; return r.len;"
refused E1 "slice 's' $W" "var r: [u8] = s, an [i64]"
body E2 "$S var u: [u8] = 0; u = (s); return u.len;"
refused E2 "slice 's' $W" "u = (s)"
body E3 "$S var u: [u8] = 0; for (var i = 0; i < 1; u = s) { i = i + 1; } return u.len;"
refused E3 "slice 's' $W" "a for step u = s"
body E4 "$S var c = |k| { var r: [u8] = s; return r.len; }; return fncall1(c, 4);"
refused E4 "slice 's' $W" "in a closure, from the slice it captured"
src E5 'alloc_init();
var gs: [i64] = 0;
fn f(): i64 { var r: [u8] = gs; return r.len; }
syscall(60, f());'
refused E5 "slice 'gs' $W" "from a top-level slice"
src E6 'fn g<T>(p: *T): i64 { var s: [T] = 0; var r: [u8] = s; return r.len; }
fn main(): i64 { alloc_init(); var a: i32[2]; var b: i16[2]; return g<i32>(&a) + g<i16>(&b); }
syscall(60, main());'
refused E6 "slice 's' has " "a generic at two types"
body E8 "var h = alloc(8); var a: [u8] = 0; slice_set(&a, h, 8); var b: [i64] = a; return b[7];"
refused E8 "slice 'a' has 1-byte elements and goes into a slice of 8-byte ones" "a narrower element into a wider one, whose b[7] would read past 8 bytes"
src E9 'alloc_init();
var gb: [u8] = 0;
fn f(): i64 { var s: [i64] = 0; slice_set(&s, &gi, 4); gb = s; return slice_len(&gb); }
syscall(60, f());'
refused E9 "slice 's' $W" "into a top-level slice"
body E7 "$S var r: [u8] = 0; slice_set(&r, slice_ptr(&s), slice_len(&s) * 8); return r.len;"
runs E7 32 "" "what the message names builds"

AW="has 8-byte elements and goes into a slice of 1-byte ones"
body E10 "var b: i64[4]; var r: [u8] = &b; return r.len;"
refused E10 "array 'b' $AW" "var r: [u8] = &b, b an i64[4]"
body E11 "var u: [u8] = 0; u = (&gi); return u.len;"
refused E11 "array 'gi' $AW" "u = (&gi), a global"
body E12 "var b: i64[2]; var c = |k| { var u: [u8] = 0; for (var i = 0; i < 1; u = &b) { i = i + 1; } return u.len; }; return fncall1(c, 4);"
refused E12 "array 'b' $AW" "a for step in a closure, a captured one"
src E13 'struct S3 { a: u8; b: u8; c: u8; }
var gs: S3[2];
fn f(): i64 { var s: [u32] = &gs; return s.len; }
syscall(60, f());'
refused E13 "array 'gs' has 3-byte elements and goes into a slice of 4-byte ones" "two 3-byte structs, whose 8 bytes are two u32"
body E14 "var b: i64[20000]; var r: [u8] = &b; return r.len;"
refused E14 "array 'b' $AW" "one in static storage"
src E15 'alloc_init();
var ta: i64[3];
var gs: [u8] = &ta;
syscall(60, 0);'
refused E15 "array 'ta' $AW" "at top level"
body E16 "var b: i64[4]; var r: [u8] = 0; slice_set(&r, &b, 32); return r.len;"
runs E16 32 "" "what the message names builds"

# --- R: a value that has no length: one error, at its first token, and no binary
# nolen <id> <statements> <value> <the message before 'has no length'> <what to write> <what>
nolen() {
    body "$1" "var p = &gi; var q: *i64 = p; var z = 0; var t: [i64] = 0; slice_set(&t, p, 3); var s: [i64] = 0; $2 return s.len;"
    if built "$1"; then bad "$1 $6: BUILT"; return 0; fi
    n=$(grep -c '^error' "$T/$1.err" || true)
    say=$(sed -n 's/^error:<source>:[0-9:]* //p' "$T/$1.err")
    under=$(grep -m1 -A2 '^error' "$T/$1.err" | awk -v n="${#3}" 'NR == 2 { l = $0 } NR == 3 { print substr(l, index($0, "^"), n) }')
    if [ "$say" != "$4 has no length - write $5" ]; then bad "$1 $6: $n error(s): '$say'"
    elif [ "$under" != "$3" ]; then bad "$1 $6: the caret is under '$under', not '$3'"
    elif [ -s "$T/$1.out" ]; then bad "$1 $6: refused, but a binary was written"
    else ok "$1 $6: refused once"; fi
}
this="this value"; set1="slice_set(&s, p, n)"
nolen R1 "s = p;" "p" "'p'" "$set1" "s = p, an address in a variable"
nolen R2 "var g: [i64] = q;" "q" "'q'" "slice_set(&g, q, n)" "var g: [i64] = q, a *i64"
nolen R3 "s = &gi + 8;" "&gi + 8" "$this" "$set1" "s = &gi + 8"
nolen R4 "var g: [i64] = alloc(8);" "alloc(8)" "$this" "slice_set(&g, p, n)" "a call"
nolen R5 "s = z;" "z" "'z'" "slice_set(&s, z, n)" "a variable that holds 0"
nolen R6 "s = 1 - 1;" "1 - 1" "$this" "$set1" "an expression that comes to 0"
nolen R7 "var b[32]; s = &b;" "&b" "'&b', a bare array with no element type," "slice_set(&s, &b, n)" "&b of a bare var b[32]"
nolen R8 "s = gi;" "gi" "'gi', the first element of an array," "slice_set(&s, &gi, n)" "an array by its name"
nolen R9 "s = (t.ptr);" "t.ptr" "$this" "$set1" "s = (t.ptr)"
nolen R10 "s = &t;" "&t" "'&t', the address of a slice," "t" "s = &t"
nolen R11 "s = K.SOME;" "K.SOME" "$this" "$set1" "an enum's 1"
nolen R12 "for (var i = 0; i < 1; s = p) { i = i + 1; }" "p" "'p'" "$set1" "a for step"
nolen R13 "var c = |k| { var r: [i64] = p; return r.len; }; z = fncall1(c, 1);" "p" "'p'" "slice_set(&r, p, n)" "a captured pointer"
nolen R14 "var x: u128 = 5; store64(&x + 8, 7); s = x;" "x" "'x'" "slice_set(&s, x, n)" "a u128, whose two words went in"
nolen R15 "var g: [i64] = if (z) { &gi } else { p };" "if (z)" "$this" "slice_set(&g, p, n)" "an if value, one branch an array"
nolen R16 "s = z || 0;" "z || 0" "$this" "$set1" "a value that ends in 0"
nolen R17 "s = z + t;" "z + t" "$this" "$set1" "... in a slice's name"
nolen R18 "var g: slice = p;" "p" "'p'" "slice_set(&g, p, n)" "into the bare slice"
src R19 'alloc_init();
var p = alloc(8);
var gs: [i64] = p;
syscall(60, slice_len(&gs));'
once() {   # one error, that one
    if built "$1"; then bad "$1 $3: BUILT"; return 0; fi
    n=$(grep -c '^error' "$T/$1.err" || true)
    if [ "$n" = 1 ] && grep -m1 '^error' "$T/$1.err" | grep -qF "$2"; then ok "$1 $3: one error"
    else bad "$1 $3: $n error(s) (want 1): $(grep '^error' "$T/$1.err" | cut -c1-120 | tr '\n' '|')"; fi
}
once R19 "'p' has no length - write slice_set(&gs, p, n)" "at top level"
src R20 'fn g<T>(p: *T): i64 { var s: [T] = p; return s.len; }
fn main(): i64 { alloc_init(); var a: i32[2]; var b: i16[2]; return g<i32>(&a) + g<i16>(&b); }
syscall(60, main());'
once R20 "'p' has no length - write slice_set(&s, p, n)" "a generic at two types"

# --- S: a `Str` has a length, and the address in its name is its header's: the bytes and their count are what the slice needs
# strs <id> <statements>: the program; strv <id> <statements, a value into the [u8] h> <what is said before `slice_set(`> <what to write> <what>
strs() { src "$1" 'include "lib/str.cyr"
struct Sf { n; s: Str; }
var gt: Str = Str { "abc", 3 };
fn same(a: Str): Str { return a; }
fn f(st: Str): i64 { var i: Str = Str { "abc", 3 }; var d: Str = str_from("abc"); var w: Sf; w.n = 1; w.s = d; var z = 0; var h: [u8] = 0; '"$2"' return h.len * 100 + h[0]; }
fn main(): i64 { alloc_init(); return f(str_from("abc")) - 200; }
var e = main();
syscall(60, e);'; }
strv() {
    strs "$1" "$2"
    if built "$1"; then bad "$1 $5: BUILT"; return 0; fi
    say=$(sed -n 's/^error:<source>:[0-9:]* //p' "$T/$1.err")
    if [ "$say" = "$3 - write slice_set($4)" ] && [ ! -s "$T/$1.out" ]; then ok "$1 $5: refused once"; else bad "$1 $5: '$say'"; fi
}
nots="is a Str, not a slice"
strv S1 "h = d;" "'d' $nots" "&h, str_data(d), str_len(d)" "a handle"
strv S2 "var g: [u8] = i;" "'i' $nots" "&g, str_data(i), str_len(i)" "an inline one"
strv S3 "h = st;" "'st' $nots" "&h, str_data(st), str_len(st)" "a parameter"
strv S4 "var c = |k| { var g: [u8] = i; return g.len; }; z = fncall1(c, 0);" "'i' $nots" "&g, str_data(i), str_len(i)" "an inline one that a closure captured"
strv S5 "h = (gt);" "'gt' $nots" "&h, str_data(gt), str_len(gt)" "a global"
strv S6 "h = w.s;" "this value $nots" "&h, str_data(s), str_len(s)" "a field"
strv S7 "h = same(d);" "this value $nots" "&h, str_data(s), str_len(s)" "a call"
strv S8 "h = &i;" "'&i', the address of a Str, is not a slice" "&h, str_data(i), str_len(i)" "&i"
strv S9 "var g: [i64] = d;" "'d' $nots" "&g, str_data(d), n" "into elements of 8 bytes, which str_len does not count"
strv S10 "h = *(&i);" "this value $nots" "&h, str_data(s), str_len(s)" "*(&i)"
strv S11 "h = w.n;" "this value has no length" "&h, p, n" "the i64 field beside it is no Str"
strs S12 "slice_set(&h, str_data(d), str_len(d));"
runs S12 197 "" "what S1's message says to write: the 3 bytes, the first an a"
strs S13 "var c = |k| { var g: [u8] = 0; slice_set(&g, str_data(i), str_len(i)); return g.len * 100 + g[0]; }; return fncall1(c, 0);"
runs S13 197 "" "what S4's says to write"

# --- F: a generic. Its template is its i64 instance: a width that comes from T is judged there only when something uses it.
TH='fn third<T>(p: *T, n: i64): i64 { var s: [T] = 0; slice_set(&s, p, n); var r: [i8] = s; return r[2] * 10 + r.len; }'
src F1 "$TH
fn main(): i64 { alloc_init(); var b: i8[4]; b[2] = 7; return third<i8>(&b, 3); }
syscall(60, main());"
runs F1 73 "" "[i8] from [T], called at i8 alone"
src F2 "$TH
fn main(): i64 { return 9; }
syscall(60, main());"
runs F2 9 "" "... called by nothing"
FW="slice 's' has 8-byte elements and goes into a slice of 1-byte ones"
src F3 "$TH
fn main(): i64 { alloc_init(); var b: i8[4]; return third<i8>(&b, 3) + third<i64>(&gi, 3); }
syscall(60, main());"
refused F3 "$FW" "... called at i8 and at i64"
src F4 "$TH
fn out<U>(p: *U): i64 { return third<U>(p, 3); }
fn main(): i64 { alloc_init(); return out<i64>(&gi); }
syscall(60, main());"
refused F4 "$FW" "... called at i64 through another generic"
src F5 "$TH
fn out<U>(p: *U): i64 { return third<U>(p, 3); }
fn main(): i64 { alloc_init(); var b: i8[4]; b[2] = 7; return out<i8>(&b); }
syscall(60, main());"
runs F5 73 "" "... called at i8 through another generic"
src F6 'fn g<T>(p: *T): i64 { var s: [T] = 0; slice_set(&s, p, 3); var c = |k| { var r: [i8] = 0; r = s; return r[k] * 10 + r.len; }; return fncall1(c, 2); }
fn main(): i64 { alloc_init(); var b: i8[4]; b[2] = 7; return g<i8>(&b); }
syscall(60, main());'
runs F6 73 "" "in a closure of a generic, at i8 alone"
src F7 'struct Bx<T> { a: T; b: T; }
fn g<T>(p): i64 { var s: [Bx<T>] = 0; slice_set(&s, p, 3); var r: [u128] = s; return r.len; }
fn main(): i64 { alloc_init(); return g<i64>(8) * 10 + g<i64>(16); }
syscall(60, main());'
runs F7 33 "" "[Bx<T>] at i64 has the width of [u128]"
src F8 'fn g<T>(p: *T): i64 { var s: [T] = 0; var k: [i64] = 0; var r: [i8] = k; return r.len + s.len; }
fn main(): i64 { return 9; }
syscall(60, main());'
refused F8 "slice 'k' has 8-byte elements and goes into a slice of 1-byte ones" "two widths without T, in a generic that nothing calls"
TB='fn tail<T>(p: *T): i64 { var b: T[3]; b[2] = *p; var r: [i8] = &b; return r[2] * 10 + r.len; }'
src F9 "$TB
fn main(): i64 { alloc_init(); var x: i8 = 7; return tail<i8>(&x); }
syscall(60, main());"
runs F9 73 "" "[i8] from a T[3], called at i8 alone"
src F10 "$TB
fn main(): i64 { alloc_init(); var x: i8 = 7; return tail<i8>(&x) + tail<i64>(&gi); }
syscall(60, main());"
refused F10 "array 'b' $AW" "... called at i8 and at i64"
src F11 'fn g<T>(): i64 { var b: i64[sizeof(T)]; var r: [i8] = &b; return r.len; }
fn main(): i64 { return 9; }
syscall(60, main());'
refused F11 "array 'b' $AW" "T in the N alone, in a generic that nothing calls"
# 6.8.5: the body of an #inline generic, written in place of the call in another one's: U is no name of ou's
IH='#inline
fn ia<U>(y: U): i64 { var a: U[2]; a[1] = 6; var u: [i32] = &a; return u[1]; }
#inline
fn is<U>(y: U): i64 { var a: U[2]; a[1] = 6; var s: [U] = &a; var u: [i32] = 0; u = s; return u[1]; }
#inline
fn ic<U>(y: U): i64 { var a: U[2]; a[1] = 6; var c = |k| { var r: [i32] = &a; return r[k]; }; return fncall1(c, 1); }
fn ou<T>(k: T): i64 { return ia<T>(k) * 10 + is<T>(k) + ic<T>(k); }'
src F12 "$IH
fn main(): i64 { alloc_init(); var q: i32 = 0; return ou<i32>(q); }
syscall(60, main());"
runs F12 72 "" "[i32] from a U[2], from a [U], and in a closure, in #inline generics that another calls, at i32 alone"
src F13 "$IH
fn main(): i64 { return 9; }
syscall(60, main());"
runs F13 9 "" "... called by nothing"
src F14 '#inline
fn ia<U>(y: U): i64 { var a: U[2]; var u: [i32] = &a; return u.len; }
fn ou<T>(k: T): i64 { return ia<T>(k); }
fn main(): i64 { alloc_init(); var q: i32 = 0; return ou<i32>(q) + ou(1); }
syscall(60, main());'
refused F14 "array 'a' has 8-byte elements and goes into a slice of 4-byte ones" "... called at i32 and at i64"

# --- U: a width that is not known, and a value with an error of its own. One error each, the first.
src U1 'fn f(s: [i32]): i64 { var r: [i32] = s; var q: [i32] = 0; q = s; return r.len + q.len; }
syscall(60, 0);'
once U1 "a slice cannot be a parameter" "a refused slice parameter, stored twice"
body U2 "$S var r: [Nope] = s; var q: [u8] = r; return q.len;"
once U2 "unknown type 'Nope' as the element of slice 'r'" "an unknown element type, stored into and from"
body U3 "$S var r: [[u8]] = 0; var q: [u8] = r; return q.len;"
once U3 "a slice cannot be the element of a slice" "a slice of slices"
src U4 'alloc_init();
var gs: [Nope] = 0;
fn f(): i64 { var r: [u8] = gs; return r.len; }
syscall(60, f());'
once U4 "unknown type 'Nope' as the element of slice 'gs'" "a top-level one"
printf '%s\n' 'struct Pt { x: i64; y: i64; }' 'fn view(p, n): i64 { var s: [Hdr] = 0; s.ptr = p; s.len = n; var r: [Pt] = s; return r.len; }' > "$T/U5.cyr"
src=0
timeout 60 "$CC" --syntax-only < "$T/U5.cyr" > /dev/null 2> "$T/U5.err" || src=$?
if [ "$src" -eq 0 ]; then ok "U5 --syntax-only, a struct of another file: taken"; else bad "U5 --syntax-only, a struct of another file: rc $src: $(grep -m1 '^error' "$T/U5.err")"; fi

body U6 "$S s = nope; s = &nope2; return s.len;"
if built U6; then bad "U6 two undefined names: BUILT"
elif [ "$(grep -c '^error' "$T/U6.err")" = 2 ] && [ "$(grep -c "undefined variable 'nope" "$T/U6.err")" = 2 ]; then ok "U6 s = nope; s = &nope2: their own errors alone"
else bad "U6 two undefined names: $(grep '^error' "$T/U6.err" | cut -c1-120 | tr '\n' '|')"; fi
body U7 "$S var y: Nope = 0; var w: Nope[4]; s = y; s = &y; s = &w; return s.len;"
if built U7; then bad "U7 variables of an unknown type: BUILT"
elif [ "$(grep -c '^error' "$T/U7.err")" = 2 ] && [ "$(grep -c "^error.* unknown .*type 'Nope'" "$T/U7.err")" = 2 ]; then ok "U7 variables of an unknown type: their declarations' errors alone"
else bad "U7 variables of an unknown type: $(grep '^error' "$T/U7.err" | cut -c1-120 | tr '\n' '|')"; fi
body U8 "$S var p = &gi; for (var i = 0; i < 1; s = p) { i = nope; } s = p return s.len;"
if built U8; then bad "U8 an error in a for's body, one in its step, a missing ';': BUILT"
elif [ "$(sed -n 's/^error:<source>:[0-9:]* //p' "$T/U8.err" | cut -c1-17 | tr '\n' '|')" = "'p' has no length|undefined variabl|expected ';', got|" ]; then ok "U8 an error in a for's body, one in its step, a missing ';': one each"
else bad "U8 an error in a for's body, one in its step, a missing ';': $(grep '^error' "$T/U8.err" | cut -c1-120 | tr '\n' '|')"; fi
printf '%s\n' 'fn view(p, n): i64 { var s: [i64] = OTHER_SLICE; s = OTHER_ZERO; s = &other_array; s = Other.ZERO; s = other(p); s = OTHER[1];' \
    '    for (var i = 0; i < n; s = OTHER_SLICE) { i = i + 1; } var h: Hdr[4]; var t: [i64] = &h; var u: [Hdr] = &h; G_SLICE = p; return s.len; }' > "$T/U9.cyr"
src=0
timeout 60 "$CC" --syntax-only < "$T/U9.cyr" > /dev/null 2> "$T/U9.err" || src=$?
if [ "$src" -eq 0 ]; then ok "U9 --syntax-only, another file's names: taken"; else bad "U9 --syntax-only, another file's names: rc $src: $(grep '^error' "$T/U9.err" | cut -c1-120 | tr '\n' '|')"; fi

# --- Z: slices of no element width: the word \`slice\` alone, and a struct with no fields
Z='fn is(s, n): i64 { return slice_ptr(s) == &gi && slice_len(s) == n; }'
src Z1 "$Z
struct E { }
fn f(): i64 {
    var s: slice = 0; slice_set(&s, &gi, 4); var r: slice = s; var u: slice = 0; u = s; s = 0;
    var e: [E] = 0; slice_set(&e, &gi, 3); var d: [E] = e; var c: [E] = 0; c = e; e = 0;
    return is(&r, 4) * 32 + is(&u, 4) * 16 + (slice_ptr(&s) + slice_len(&s) == 0) * 8 + is(&d, 3) * 4 + is(&c, 3) * 2 + (slice_len(&e) == 0);
}
fn main(): i64 { alloc_init(); return f(); }
syscall(60, main());"
runs Z1 63 "" "declared, assigned, cleared"
src Z2 "$Z
alloc_init();
var gs: slice = 0; slice_set(&gs, &gi, 4);
var gr: slice = gs;
var gu: slice = 0; gu = gs; gs = 0;
syscall(60, is(&gr, 4) * 4 + is(&gu, 4) * 2 + (slice_len(&gs) == 0));"
runs Z2 7 "" "at top level"

# --- C: a coroutine
CORO='fn np(): i64 { return 0; }
fn trash(n) { var pad[512]; store64(&pad, 123456789); if (n > 0) { trash(n - 1); } return load64(&pad); }
fn drive(F): i64 { var r = 0; for (var i = 0; i < 9; i = i + 1) { r = future_force(F); trash(40); } return r; }
fn is(s, p, n): i64 { return slice_ptr(s) == p && slice_len(s) == n; }
async fn before(h, n): i64 {
    var a = 1; var s: [i64] = 0; slice_set(&s, h, n); var b = 2; var r: [i64] = s; var u: [i64] = 0; u = s; s = 0; var c = 3;
    var z = await np();
    return is(&r, h, n) * 1000 + is(&u, h, n) * 100 + is(&s, 0, 0) * 10 + (a + b + c == 6);
}
async fn after(h, n): i64 {
    var a = 1; var s: [i64] = 0; slice_set(&s, h, n); var u: [i64] = 0; slice_set(&u, h, 1); var b = 2;
    var z = await np();
    var r: [i64] = s; u = (s); s = (0); var c = 3;
    return is(&r, h, n) * 1000 + is(&u, h, n) * 100 + is(&s, 0, 0) * 10 + (a + b + c == 6);
}
async fn stepped(h, n): i64 {
    var s: [i64] = 0; slice_set(&s, h, n); var w: [i64] = 0;
    for (var i = 0; i < 2; w = s) { var z = await np(); i = i + 1; }
    var k = is(&w, h, n);
    for (var i = 0; i < 2; w = 0) { var y = await np(); i = i + 1; }
    return k * 10 + is(&w, 0, 0);
}
async fn closed(h, n): i64 {
    var s: [i64] = 0; slice_set(&s, h, n);
    var z = await np();
    var c = |k| { var r: [i64] = s; var u: [i64] = 0; u = r; r = 0; return is(&u, h, n) * 10 + is(&r, 0, 0) + k; };
    return fncall1(c, 0);
}
async fn arrays(h, n): i64 {
    var a = 1; var b: i64[4]; b[3] = 6; var r: [i64] = &b; var d: u8[5]; var c = 2;
    var z = await np();
    var k = is(&r, &b, 4) * 10000 + (r[3] == 6) * 1000;
    var w: [u8] = &d; r = &gi; for (var i = 0; i < 1; r = (&b)) { i = i + 1; }
    var y = await np();
    var e = |j| { var o: [i64] = &b; return o.len * 10 + o[3] + j; };
    return k + is(&w, &d, 5) * 100 + is(&r, &b, 4) * 10 + (a + c == 3) + fncall1(e, 0) * 100000;
}
fn show(F): i64 { fmt_int(drive(F)); return syscall(SYS_WRITE, 1, " ", 1); }
fn main(): i64 { alloc_init(); var h = alloc(64); show(before(h, 4)); show(after(h, 4)); show(stepped(h, 3)); show(closed(h, 3)); show(arrays(h, 1)); return 0; }
var e = main();
syscall(60, e);'
CW="1111 1111 11 11 4611111"
src C1 "$CORO"
runs C1 0 "$CW" "a coroutine: before its await, after it, in a for step across one, in a closure"
cp "$T/C1.cyr" "$T/C2.cyr"
CYRIUS_RELEASE=1 && export CYRIUS_RELEASE
runs C2 0 "$CW" "the same with CYRIUS_RELEASE=1"
unset CYRIUS_RELEASE

# --- A, and C on aarch64 and riscv64
body A0 "var p = &gi; var t: [i64] = 0; slice_set(&t, p, 3); var s: [i64] = 0; s = p + (0); s = 0 + (t); s = p && 0; s = (0) + (&gi); return s.len;"
# a_row <id> [<compiler>]: its four errors, and no other
a_row() {
    if built "$1" "${2:-$CC}"; then bad "$1 values that end in a (0), a (t), a 0, a (&gi): BUILT"; return 0; fi
    if [ "$(grep -c '^error' "$T/$1.err")" = 4 ] && [ "$(grep -c '^error.* this value has no length - write slice_set(&s, p, n)' "$T/$1.err")" = 4 ]; then
        ok "$1 values that end in a (0), a (t), a 0, a (&gi): refused, one error each"
    else bad "$1 values that end in a (0), a (t), a 0, a (&gi): $(grep '^error' "$T/$1.err" | cut -c1-120 | tr '\n' '|')"; fi
}
a_row A0
# leg <rc> <driver>: 0 go on; 1 a failure; 77 a program is missing
leg() {
    [ "$1" -ne 77 ] || { echo "  SKIP: $2: $DRV_WHY"; skips=$((skips + 1)); return 1; }
    [ "$1" -eq 0 ] || { bad "$2: $DRV_WHY"; return 1; }
}
for d in $(drivers host=linux-x86_64 backend!=x86 backend!=cx); do
    lrc=0; drv_leg "$d" "$T" || lrc=$?
    leg "$lrc" "$d" || continue
    l=$(drv "$d" label)
    cp "$T/A0.cyr" "$T/A-$l.cyr"
    cp "$T/C1.cyr" "$T/C-$l.cyr"
    a_row "A-$l" "$T/$d"
    runs "C-$l" 0 "$CW" "the coroutine" "$T/$d" "$(drv "$d" runs)"
done

# --- T: the corpus file in three modes
TC=tests/tcyr/crossos/$G.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
for m in plain CYRIUS_RELEASE=1 CYRIUS_BOUNDS=1; do
    trc=0
    if [ "$m" = plain ]; then timeout 60 "$CC" < "$TC" > "$T/tc" 2> "$T/tc.err" || trc=$?
    else env "$m" timeout 60 "$CC" < "$TC" > "$T/tc" 2> "$T/tc.err" || trc=$?; fi
    if [ "$trc" -ne 0 ] || [ ! -s "$T/tc" ]; then bad "T ($m): did not build: $(grep -m1 '^error' "$T/tc.err")"; continue; fi
    chmod +x "$T/tc"
    trc=0
    timeout 60 "$T/tc" > "$T/tc.txt" 2>&1 || trc=$?
    n=$(sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p' "$T/tc.txt")
    if [ "$trc" -eq 0 ] && [ "${n:-0}" -ge 114 ]; then ok "T ($m): $n rows"; else bad "T ($m): exit $trc, '$(tail -1 "$T/tc.txt")' (want 114 rows or more)"; fi
done

lrc=0; drv_leg main_cx "$T" || lrc=$?
if leg "$lrc" main_cx; then
    trc=0
    { "$T/main_cx" < "$TC" > "$T/t.cyx" 2> /dev/null && drv_run main_cx "$T" "$T/t.cyx" > "$T/tc.txt" 2>&1; } || trc=$?
    n=$(sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p' "$T/tc.txt")
    if [ "$trc" -eq 0 ] && [ "${n:-0}" -ge 114 ]; then ok "T (cx): $n rows"; else bad "T (cx): exit $trc, '$(tail -1 "$T/tc.txt")' (want 114 rows or more)"; fi
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G ($GATE_FAILS row(s) red)"; exit 1; fi
[ "$GATE_ROWS" -ge 91 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran (floor 91)"; exit 1; }
if [ "$skips" -gt 0 ]; then echo "SKIP: $G: $skips leg(s) could not run, every one that ran passed"; exit 77; fi
echo "PASS: $G ($GATE_ROWS rows)"
