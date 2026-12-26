#!/bin/sh
# tests/gates/frontend/slice_store_both_words.sh — 6.8.5
#
# A SLICE STORED INTO A SLICE BRINGS ITS LENGTH, AND 0 CLEARS BOTH WORDS (the user's decision, 2026-12-25; docs/development/
# issues/2026-12-25-a-slice-from-a-pointer-or-a-slice-has-no-length-of-its-own.md, its question 1).
#
# THE DEFECT (5.8.10 - 6.8.4, every target). A slice is two words, `.ptr` and `.len`. In a fn `var r: [T] = s;` put s's
# pointer into both, so r's length was an address and the bounds check of `r[i]` let every index through: `r[9000]` read far
# past the array. (At top level the length was 0.) `u = s;` stored the pointer alone, so u kept the length it had (0: no element at all; a longer one: reads past
# the end). `s = 0;` cleared the pointer alone, so `s[0]` read address 0 instead of stopping.
#
# THE FIX. The read of a slice by its name leaves a stamp that says where both words are (`_SLV_MARK`), as a u128's does,
# and the two places that store a value into a slice (the declaration, and the assignment with the for step) take both from
# there (`_slv_put`, parse/expr/wide.cyr). The name, or the constant 0, has to be ALL of the value (`z && 0` is not), and a
# stamp goes where a backend takes code back (`_cg_stamps_void`): `p + (0)` on aarch64 ends at the code address its `(0)`
# did. Another element width is refused by name; one that comes from a generic's T, in the instance it is wrong in.
#
# ROWS. V: the issue's program. B: an index out of the copied range stops ("slice bounds violation", exit 134), where it
# read. E: what is refused, once each, at the source's name, and that no binary is written; F: generics; U: a width that is
# not known is not judged, so a declaration that was refused stays one error, and --syntax-only takes another file's struct;
# Z: slices of no element width. C: in an `async fn` that awaits in its own body
# (CYRIUS_ASYNC=1, which a .tcyr cannot set), on x86_64, and on aarch64 and riscv64 under qemu, whose compilers are built
# from this tree. A: aarch64's `p + (0)`. T: tests/tcyr/crossos/slice_store_both_words.tcyr plain, with CYRIUS_IR=3 and with
# CYRIUS_BOUNDS=1, and on cx (on the five hosts it runs with the corpus).
#
# mutant: length_not_copied src/frontend/parse/expr/wide.cyr _slv_put "        EW128_ACCM(S, 2);\n        return 1;" => "        return 0;" -> "B1 "
# mutant: zero_leaves_length src/frontend/parse/expr/wide.cyr _slv_put "    if (_slz_is(S) == 0) { return 0; }" => "    return 0;" -> "B3 "
# mutant: width_unchecked src/frontend/parse/expr/wide.cyr _slv_width_ok "    if (sw == dw) { return 1; }" => "    return 1;" -> "E1 "
# mutant: only_wide_into_narrow src/frontend/parse/expr/wide.cyr _slv_width_ok "    if (sw == dw) { return 1; }" => "    if (sw <= dw) { return 1; }" -> "E8 "
# mutant: top_level_target_unchecked src/frontend/parse/expr/wide.cyr _slv_store "return _slv_put(S, 2, idx, gw, st);" => "_slv_w = gw; return _slv_put(S, 2, idx, gw, st);" -> "E9 "
# mutant: template_judged_at_once src/frontend/parse/expr/wide.cyr _slw_tdep "    if (fi < 0) { return 0; }" => "    return 0;" -> "F1 "
# mutant: stand_in_width_judged src/frontend/parse/expr/wide.cyr _slv_width_ok "    if ((((_slv_w | w) >> 41) & 1) == 1) { return 1; }" => "" -> "U1 "
# mutant: unknown_name_has_width_8 src/frontend/parse/types/slice_type.cyr _slw_unk "    if (c == 0) { return 1; }" => "" -> "U5 "
# mutant: no_width_no_slice src/frontend/parse/types/slice_type.cyr _slw "    var k = 1 << 42;" => "    if (w <= 0) { return 0; }\n    var k = 1 << 42;" -> "Z1 "
# mutant: used_template_not_judged src/frontend/parse/expr/pexpr.cyr _gtw_say "{ _slv_width_err(S, t, k >> 32, k & 0xFFFFFFFF); }" => "{ }" -> "F3 "
# mutant: part_of_a_value_taken src/frontend/parse/expr/wide.cyr _slv_put "    if (n != 1) { if (n != 3 || TOKTYP(S, a + 1) != 41) { return 0; } }" => "" -> "A0 "
# mutant: capture_unmarked src/frontend/parse/expr/factor.cyr - "                        _cl_slv_mark(S, cl_esl, cl_capi);   # 6.8.5\n" => "" -> "B5 "
# mutant: top_level_width_unknown src/frontend/parse/decl/gvar.cyr _w16_global_init "        _gv_slw_set(vi, _slw(S, ew, ann));\n" => "" -> "B6 "
# mutant: refused_per_instance src/frontend/parse/expr/wide.cyr _slv_width_err "    if (_tn_once(S, n) == 0) { return 0; }" => "" -> "E6 "
# mutant: reported_at_the_end src/frontend/parse/expr/wide.cyr _slv_width_err "    STI(S, n);\n" => "" -> "E1 "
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
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH CYRIUS_PIE CYRIUS_POISON \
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
var gi: i64[4];'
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

# --- V: the issue's program. Its third and fourth numbers were 0 and 1, its last 0. (Its first: a slice from a pointer.)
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
runs V1 0 "1 4 1 0 1 4" "the issue's program"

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

# --- U: a width that is not known. One error each, the declaration's.
once() {
    if built "$1"; then bad "$1 $3: BUILT"; return 0; fi
    n=$(grep -c '^error' "$T/$1.err" || true)
    if [ "$n" = 1 ] && grep -m1 '^error' "$T/$1.err" | grep -qF "$2"; then ok "$1 $3: one error"
    else bad "$1 $3: $n error(s) (want 1): $(grep '^error' "$T/$1.err" | cut -c1-120 | tr '\n' '|')"; fi
}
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
fn show(F): i64 { fmt_int(drive(F)); return syscall(SYS_WRITE, 1, " ", 1); }
fn main(): i64 { alloc_init(); var h = alloc(64); show(before(h, 4)); show(after(h, 4)); show(stepped(h, 3)); show(closed(h, 3)); return 0; }
var e = main();
syscall(60, e);'
CW="1111 1111 11 11"
src C1 "$CORO"
runs C1 0 "$CW" "a coroutine: before its await, after it, in a for step across one, in a closure"
cp "$T/C1.cyr" "$T/C2.cyr"
CYRIUS_IR=3 && export CYRIUS_IR
runs C2 0 "$CW" "the same with CYRIUS_IR=3"
unset CYRIUS_IR

# --- A, and C on aarch64 and riscv64
body A1 "var p = &gi; var t: [i64] = 0; slice_set(&t, p, 3); var s: [i64] = 0; slice_set(&s, 8, 4); s = p + (0); var k = s.len; slice_set(&s, 8, 5); s = 0 + (t); k = k * 10 + s.len; slice_set(&s, 8, 6); s = k && 0; return k * 5 + s.len;"
cp "$T/A1.cyr" "$T/A0.cyr"
runs A0 231 "" "x86_64: s = p + (0), s = 0 + (t) and s = k && 0 keep the length"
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
    runs "A-$l" 231 "" "the same" "$T/$d" "$(drv "$d" runs)"
    runs "C-$l" 0 "$CW" "the coroutine" "$T/$d" "$(drv "$d" runs)"
done

# --- T: the corpus file in three modes
TC=tests/tcyr/crossos/$G.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
for m in plain CYRIUS_IR=3 CYRIUS_BOUNDS=1; do
    trc=0
    if [ "$m" = plain ]; then timeout 60 "$CC" < "$TC" > "$T/tc" 2> "$T/tc.err" || trc=$?
    else env "$m" timeout 60 "$CC" < "$TC" > "$T/tc" 2> "$T/tc.err" || trc=$?; fi
    if [ "$trc" -ne 0 ] || [ ! -s "$T/tc" ]; then bad "T ($m): did not build: $(grep -m1 '^error' "$T/tc.err")"; continue; fi
    chmod +x "$T/tc"
    trc=0
    timeout 60 "$T/tc" > "$T/tc.txt" 2>&1 || trc=$?
    n=$(sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p' "$T/tc.txt")
    if [ "$trc" -eq 0 ] && [ "${n:-0}" -ge 81 ]; then ok "T ($m): $n rows"; else bad "T ($m): exit $trc, '$(tail -1 "$T/tc.txt")' (want 81 rows or more)"; fi
done

lrc=0; drv_leg main_cx "$T" || lrc=$?
if leg "$lrc" main_cx; then
    trc=0
    { "$T/main_cx" < "$TC" > "$T/t.cyx" 2> /dev/null && drv_run main_cx "$T" "$T/t.cyx" > "$T/tc.txt" 2>&1; } || trc=$?
    n=$(sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p' "$T/tc.txt")
    if [ "$trc" -eq 0 ] && [ "${n:-0}" -ge 81 ]; then ok "T (cx): $n rows"; else bad "T (cx): exit $trc, '$(tail -1 "$T/tc.txt")' (want 81 rows or more)"; fi
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G ($GATE_FAILS row(s) red)"; exit 1; fi
[ "$GATE_ROWS" -ge 39 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran (floor 39)"; exit 1; }
if [ "$skips" -gt 0 ]; then echo "SKIP: $G: $skips leg(s) could not run, every one that ran passed"; exit 77; fi
echo "PASS: $G ($GATE_ROWS rows)"
