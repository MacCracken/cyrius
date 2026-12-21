#!/bin/sh
# tests/gates/frontend/tparam_builtin_spelling_hidden.sh — 6.8.0 (agent default a14)
#
# A TYPE PARAMETER SPELLED LIKE A BUILTIN TYPE HIDES IT, as one spelled like a struct, union or enum does since 6.7.23
# (src/frontend/parse/types/type.cyr `_tpn_fold`, `_tpn_bi`). Through 6.7.24 `fn g<i32>(x: i32)` read the signature's
# `i32` as the builtin and the body's as the parameter: a struct bound to it built with no message and crashed (139),
# and an #inline body's `sizeof(i32)` replayed in the generic was kept from the caller's binding only by a clear.
#
#   R1  the filed reproduction 1, verbatim: a struct bound to `<i32>` gives 33, as `<T>` does (139 through 6.7.24)
#   R2  the filed reproduction 2, verbatim: the replayed body's `sizeof(i32)` is the builtin's, 4 — the hiding alone
#       keeps it, since 6.8.0 removed `_inl_body`'s clear of the caller's binding (refactor 3; with neither, 2)
#   S   reproduction 1 for every spelling of the builtin type set (`_tn_resolve`'s vocabulary), no include: 33
#   N   the same with the parameter the return type (`fn id<i32>(x: i32): i32`): 33
#   I   reproduction 2 for every spelling: the builtin's own size
#   V   a scalar bound wider than the spelling keeps its width through the signature and a local (`fn g<u8>(x: u8)` at
#       `g<i64>(5000000000)`): 100, as `<T>` gives; through 6.7.24 cut to the builtin's width with no message
#   P   a pointer parameter (`p: *u8`) bound to i64 steps 8 bytes: `p[1]` is 77; through 6.7.24 the builtin's size
#   B   a refusal that names the parameter writes it as the source does (the minted name's byte 1 never printed)
#   C   a list already refused (`<T = i64>`) names no parameter after its `=`: under CYRIUS_MONOMORPH=0, which reads
#       the return type, the refusal is one line (C1 a builtin, C2 a struct: since 6.7.23 a second line)
#
# RED before 6.8.0 (b6e3637f0's compiler: 100 of 147): R1 (139); S for i8 u8 i16 i32 u16 u32 and the 12 vectors; N for
# i8 u8 i16 i32 i64 u16 u32, Result Option Tagged cstring and the vectors; I for bool and the vectors; V for i8 u8 i16
# u16 (220), i32 u32 (157), bool, cstring and the vectors (refused); P for i8 u8 i16 i32 u16 u32 f32 (0), Vec cstring
# Result Option Tagged and the vectors (refused); C2.
# REGRESSION ROWS, green before (47): R2, B (all three), C1; S for i64 u64 f32 f64 bool Vec cstring Result Option
# Tagged; N for u64 f32 f64 bool Vec; I for the 15 spellings that are not bool or a vector; V for i64 u64 f32 f64 Vec
# Result Option Tagged; P for i64 u64 f64 bool. R2 and those I rows hold only by the hiding once `_inl_body` no longer
# clears the caller's binding (refactor 3; with neither, R2 is 2); the rest pin values the builtin spelling already gave.
#
# The rows of every position (a return type, a pointer, an #inline generic, a generic struct, a wider scalar bound) on
# every target are tests/tcyr/crossos/tparam_builtin_spelling.tcyr.
# mutant: spelling_kept src/frontend/parse/types/type.cyr _tpn_named "return _tpn_bi(S, TOKVAL(S, k));" => "return 0;" -> "R1 "
# mutant: spelling_kept_replay src/frontend/parse/types/type.cyr _tpn_named "return _tpn_bi(S, TOKVAL(S, k));" => "return 0;" -> "R2 "
# mutant: scalars_kept src/frontend/parse/types/type.cyr _tpn_bi "if (_tn_scalar(L64(S + 0xEC00000 + noff)) != 0) { return 1; }" => "" -> "S u8 "
# mutant: names_kept src/frontend/parse/types/type.cyr _tpn_bi "if (_crt_name(S, noff) != 0) { return 1; }" => "" -> "N cstring "
# mutant: position_ignored src/frontend/parse/types/type.cyr _tpn_named "if (p != 19 && p != 31) { return 0; }" => "" -> "C1 "
# mutant: position_ignored_struct src/frontend/parse/types/type.cyr _tpn_named "if (p != 19 && p != 31) { return 0; }" => "" -> "C2 "
# CHANGELOG [6.8.0]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=tparam_builtin_spelling_hidden
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
ulimit -c 0 2>/dev/null || true
cd "$ROOT" || exit 1
fail=0
rows=0
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# run <row> <want>: compile $T/p.cyr, run it, want exit <want> with no error
run() {
    rows=$((rows + 1))
    rc=0; "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/p.err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$T/p" ]; then
        bad "$1: does not compile (rc $rc): $(grep -am1 '^error' "$T/p.err" | cut -c1-140)"; return 0
    fi
    chmod +x "$T/p"
    x=0; sh -c "'$T/p'; exit \$?" > /dev/null 2>&1 || x=$?
    [ "$x" -eq "$2" ] || bad "$1: exit $x, want $2"
}

cat > "$T/p.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
fn g<i32>(x: i32): i64 { var y: i32 = x; return y.c; }
fn main(): i64 { var p: P3 = P3 { 1, 2, 33 }; return g(p); }
var r = main(); syscall(60, r);
EOF
run "R1 reproduction 1, a struct bound to <i32>" 33

cat > "$T/p.cyr" <<'EOF'
#inline
fn sz(x): i64 { return x + sizeof(i32); }
fn g<i32>(x: i32): i64 { var i = 0; while (i < 1) { i = i + 1; } return sz(0); }
fn main(): i64 { var h: i16 = 1; return g<i16>(h); }
var r = main(); syscall(60, r);
EOF
run "R2 reproduction 2, the replayed body's sizeof(i32)" 4

for e in i8:1 u8:1 i16:2 i32:4 i64:8 u16:2 u32:4 u64:8 f32:4 f64:8 bool:8 Vec:8 cstring:8 Result:8 Option:8 Tagged:8 \
    f64v2:16 f64v4:32 f32v4:16 f32v8:32 i32v4:16 u32v4:16 i16v8:16 u16v8:16 i8v16:16 u8v16:16 i64v2:16 u64v2:16; do
    X=${e%%:*}
    W=${e##*:}
    sed "s/@/$X/g" > "$T/p.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
fn g<@>(x: @) { var y: @ = x; return y.c; }
fn main(): i64 { var p: P3 = P3 { 1, 2, 33 }; return g(p); }
var r = main(); syscall(60, r);
EOF
    run "S $X a struct bound: the signature, a local, a field" 33
    sed "s/@/$X/g" > "$T/p.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
fn id<@>(x: @): @ { return x; }
fn main(): i64 { var p: P3 = P3 { 1, 2, 33 }; var q: P3 = id(p); return q.c; }
var r = main(); syscall(60, r);
EOF
    run "N $X a struct bound: the return type" 33
    sed "s/@/$X/g" > "$T/p.cyr" <<'EOF'
#inline
fn sz(x): i64 { return x + sizeof(@); }
fn g<@>(x: @) { var i = 0; while (i < 1) { i = i + 1; } return sz(0); }
fn main(): i64 { var h: i16 = 1; return g<i16>(h); }
var r = main(); syscall(60, r);
EOF
    run "I $X the replayed body's sizeof($X)" "$W"
    sed "s/@/$X/g" > "$T/p.cyr" <<'EOF'
fn g<@>(x: @): i64 { var y: @ = x; return y / 1000000; }
fn main(): i64 { return g<i64>(5000000000) - 4900; }
var r = main(); syscall(60, r);
EOF
    run "V $X a wider scalar bound keeps its width: the signature, a local" 100
    sed "s/@/$X/g" > "$T/p.cyr" <<'EOF'
fn g<@>(p: *@): i64 { return p[1]; }
fn main(): i64 { var a: i64[3]; a[0] = 1; a[1] = 77; a[2] = 3; return g<i64>(&a); }
var r = main(); syscall(60, r);
EOF
    run "P $X a pointer parameter steps the bound's size" 77
done

# B: a bound that names no trait is refused naming the parameter, spelled as the source spells it
for X in i32 cstring f64v2; do
    rows=$((rows + 1))
    printf 'fn f<%s: Nope>(x: %s): i64 { return 7; }\nsyscall(60, f(5));\n' "$X" "$X" | "$CC" > /dev/null 2> "$T/b.err" || true
    l=$(grep -am1 '^error' "$T/b.err" | cat -v)
    case $l in
        *"^A"*) bad "B $X: the minted name's byte is printed: $l" ;;
        *"type parameter '$X'"*) ;;
        *) bad "B $X: $l, want the refusal naming type parameter '$X'" ;;
    esac
done

# C: `<T = X>` is refused at its `=`, once; X after it is no parameter, so the return type `: X` is the type X
# one <row> <program>: under CYRIUS_MONOMORPH=0, exactly one error line, the list's
one() {
    rows=$((rows + 1))
    printf '%b' "$2" | CYRIUS_MONOMORPH=0 "$CC" > /dev/null 2> "$T/c.err" || true
    n=$(grep -ac '^error' "$T/c.err" || true)
    l=$(grep -am1 '^error' "$T/c.err")
    case $l in
        *"a type parameter is a name, got '='"*) [ "$n" -eq 1 ] || bad "$1: $n error lines, want 1: $(grep -a '^error' "$T/c.err" | sed -n 2p | cut -c1-140)" ;;
        *) bad "$1: $l, want the list's refusal at its '='" ;;
    esac
}
one "C1 <T = i64> with a : i64 return" 'fn o<T = i64>(x): i64 { return 1; }\nsyscall(60, 3);\n'
one "C2 <T = W> with a : W return, W a struct" 'struct W { a: i64; }\nfn o<T = W>(x: W): W { return x; }\nsyscall(60, 3);\n'

if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail of $rows row(s) red"; exit 1; fi
echo "PASS: $G — $rows rows: a type parameter spelled like a builtin type hides it"
