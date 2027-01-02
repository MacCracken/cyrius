#!/bin/sh
# tests/gates/frontend/generic_instance_names_distinct.sh — 6.7.11, 6.7.14
#
# NO TWO TYPE ARGUMENTS SHARE A GENERIC INSTANCE. An instance is named `Base$<fragment>` and
# FINDFN / FINDSTRUCT dedup by that name, so two type arguments with one fragment share one body:
# the second call runs the first's. `_append_conc_name` spelled i8 / i16 / i32 / i64 and fell
# through for f64 (conc -9), leaving a bare `i` — the name of a `struct i` too. So `gen<f64>` and
# `gen<i>` both minted `gen$i` (the filed repro exited 88, 96 is right; 176 swapped), and a generic
# struct's instances shared it the same way (`Box<f64>` / `Box<i>`). Spelling f64 `f64` alone would
# only move the collision to a `struct f64`, which a type argument binds before the scalar. The
# user's decision C (2026-10-13): f64 is `gen$f64`, and a struct named exactly like a scalar
# (i8 / i16 / i32 / i64 / f64) is marked with a byte no identifier holds, `gen$.f64` — every other
# instance keeps its name. 6.3.33 - 6.7.10, every target.
# Filed: docs/development/issues/archived/2026-10-12-generic-f64-instance-name-collides-with-struct-i.md
# 6.7.14: a TWO-parameter name split the same way at a type argument that is itself an instance. A
# generic struct instance is registered `P$R`, so `g2<P<R>, i32>` (`P$R` + `i32`) and `g2<P, R<i32>>`
# (`P` + `R$i32`) both minted `g2$P$R$i32` — the filed repro printed `1604 1604` — and `Two<P<R>, i32>`
# gave `Two<P, R<i32>>` its layout. The user's decision D1 (2026-10-16): a fragment whose name holds '$'
# is bracketed — `g2$<P$R>$i32`, `g2$P$<R$i32>` — and every other name is unchanged. 6.3.33 - 6.7.13,
# every target. Filed: docs/development/issues/archived/2026-10-14-two-param-generic-nested-instance-names-collide.md
#
#   R1 the filed repro, verbatim: exit 96 (88 before), on x86_64, x86_64 CYRIUS_RELEASE=1, aarch64
#      (qemu), cx (cxvm) and PE (wine); R2 its swapped form: 96 (176 before)
#   S  `sizeof(Box<f64>) * 10 + sizeof(Box<i>)` with `struct i { a; b; c; }`: 192 (176 before), every leg
#   F  `struct f64 { a; b; c; }`: the scalar `gs(1.5)` and the struct `gs<f64>(p)` / `gp<f64>(&p)`
#      run their own instances — 128 (F1), and 104 with the struct call first (F2), every leg
#   I  `struct i32` + `gen<i32>` binds the struct, as before: 32, every leg
#   P  the 6.7.14 filed repro, verbatim: prints `1604 812` (`1604 1604` before); its calls swapped:
#      `812 1604` (`812 812` before); the struct form (`t2.b.w = 5` on a `Two<P, R<i32>>` declared after a
#      `Two<P<R>, i32>`): exit 5 (refused before: `expected '=', got '.'`) — every leg
#   E  (6.7.15) an explicit all-i64 struct type argument is the BASE struct, as its annotation is: `gx<Box<i64>>(bx)`
#      with `bx: Box<i64>` (the base `Box`, 6.6.10) minted `Box$i64` and was refused "cannot pass 'bx' to a parameter
#      of a different struct type" (the inferred `gx(bx)` ran). E1 the filed repro verbatim (7), E2 `gy<Box<i64>>(1,
#      bx)` (8), E3 the closes spaced (7), E4 `var bx = Box<i64> { 1 }` (7), E5 explicit and inferred calls with
#      `Box<i64>` and `Box<Pt>` (7) — every leg; E6 (x86) `gx<BB<i64>>` with i64 short of BB's bound is still that
#      bound's one refusal; E7 with `impl Show for i64` it runs (7), every leg. N E: one `gx$Box` (both spellings)
#      and one `gx$Box$Pt` (unchanged). Filed: docs/development/issues/2026-10-17-explicit-all-i64-struct-instance-
#      type-argument-mints-a-second-struct.md
#   N  x86_64, the names a coverage dump shows: `gen$f64` and `gen$i` (R1); `gs$f64`, `gs$.f64`,
#      `gp$.f64` (F1); `gen$.i32` (I); `g2$<P$R>$i32`, `g2$P$<R$i32>`, and the unchanged `g2$i32$P` (a
#      two-parameter name with no nested argument) and `gen$P$R` (one parameter) (P)
#   V  (6.8.6) a `Vec<..>` type argument is the word i64 is. It was no type, so its instance was named by the count of
#      fixups in front of the caller, read as a place among the names: a copy that met its own bytes had no end, and the
#      compiler died (V1: 94 to 96 stores in front, rc 139). V2: such a call makes no instance of its own (`szof$ct`,
#      `szof$zeof`: another one for each caller). Since 6.8.9 the word in front of the structs' names is one that nothing
#      writes, a 0, so without the rule the instance is named by the program's first word in every caller (`szof$struct`)
#      and its copy ends: V2 is red then and V1 is not. V4: a `Vec<..>` with no good element is refused once,
#      in source order, though the look-ahead of pass 1 reads the list too. V5 (6.8.8): in a program with a `: stack` enum
#      the pass over the bodies (`_ensure_pair_flags`) reads a generic's parameter type while another fn is the current
#      one: its own `T` is known there. T's file declares no such enum, and since 6.8.8 that pass does not run without one
#   T  tests/tcyr/crossos/generic_instance_names.tcyr on x86_64 (default, CYRIUS_RELEASE=1,
#      CYRIUS_DCE=1), aarch64 (qemu), cx (cxvm) and PE (wine): "N passed, 0 failed (N total)", N derived
#      from the file (one row per `assert_eq(` call); the release gate's cross-OS leg runs it on ecb / ach
#      / cass / pi
#
# MUTATION LEDGER (2026-10-14; a scratch copy of the tree with the one change, this gate run from that
# copy with CYCC=<the mutant built from it>):
#   M0  the fix reverted (the tree before it)       -> RED R1 (88), R2 (176) and S (176) on every leg; N R1
#                                                     (`2 gen$i`, no `gen$f64`), F1 (`gs$i`) and I; T: the
#                                                     file does not build on any leg (`bx.v.c`: Box<i> got
#                                                     Box<f64>'s layout); F / I exits green (no collision)
#   M1  f64 spelled, no `.` marker on a struct      -> RED F1 (112) on every leg; F2 on every leg (139 on
#                                                     x86 / IR / aarch64, cx exit 1, PE exit 5: the scalar
#                                                     call ran the struct's body); N F1 (`2 gs$f64`) and I;
#                                                     R / S / T green (no struct named like a scalar)
#   M2  (2026-10-16) the 6.7.14 bracket removed    -> RED P1 (`1604 1604`), P2 (`812 812`) and P3 (the
#       (`_mint_generic_name` writes each fragment    struct form does not build) on every leg; N P (`2
#       with `_append_conc_name`, as before)          <source>:3 g2$P$R$i32`); T: the file does not build on
#                                                     any leg (`t2.b.w`: Two<P, R<i16>> got Two<P<R>, i16>'s
#                                                     layout); R / S / F / I green
#   M3  (2026-10-18) `_targ_inst` always mints       -> RED E1-E5 on every leg (refused "a different struct type")
#       (the 6.7.15 fix reverted)                     and N E (26 rows); call_site_callee_spelling.sh N4c
#   M4  (2026-10-18) `_targ_inst` without `_bnd_sbase` -> RED E6 (BUILT: the base's bound unchecked)
# mutant: vec_unbound src/frontend/parse/fn/generic.cyr _parse_one_type_arg "            _c1 = 0 - 8;" => "" -> "V2 "
# mutant: vec_unresolved src/frontend/parse/fn/generic.cyr _targs_resolvable "if (_vec_ann_at(S, i) == 0) {" => "if (1 == 1) {" -> "T x86:"
# mutant: vec_any_elem src/frontend/parse/fn/generic.cyr _targ_vec_tok "    if (t != 2) { return 0; }" => "    return 1;" -> "T x86:"
# mutant: vec_unread src/frontend/parse/fn/generic.cyr _targ_vec "    if (_vec_ann_list(S, 0 - 1) < 0) { _ta_refd = 1; }" => "" -> "V4"
# mutant: vec_tparam_pass1 src/frontend/parse/fn/generic.cyr _type_arg_leaf "if (_tn_tparam(S, GTI(S) - 1, noff) == 1)" => "if (1 == 0)" -> "V5"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=generic_instance_names_distinct
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit by
# gate.inc's `_wine_down`.
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null
unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_BOUNDS

fails=0
skips=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

TC=tests/tcyr/crossos/generic_instance_names.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
# One row per `assert_eq(` call (the file defines none). The floor keeps a gutted file from passing.
N=$(awk '/^[[:space:]]*#/{next} /assert_eq\(/{n++} END{print n+0}' "$TC")
FLOOR=43
if [ "$N" -lt "$FLOOR" ]; then echo "FAIL: $G: only $N rows in $TC (floor $FLOOR) — rows were lost"; exit 1; fi

# The legs this box can run: aarch64 under qemu, cx under the tree's own cxvm, PE under wine.
A64=""; CXCC=""; WINE=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then
        chmod +x "$D/cc_a64"; A64="$D/cc_a64"
    else bad "aarch64: src/main_aarch64.cyr did not build"; fi
else echo "  SKIP: aarch64 legs (qemu-aarch64 not installed)"; skips=$((skips + 1)); fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] \
   && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
    chmod +x "$D/cc_cx" "$D/cxvm"; CXCC="$D/cc_cx"
else bad "cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: PE legs (wine not installed)"; skips=$((skips + 1)); fi

# run_leg <leg> <src> <out-binary>: compile <src> for <leg>, run it; sets RC (exit, -1 = no build)
# and LAST (the last line of its output, CR stripped).
run_leg() {
    RC=-1; LAST=''
    case "$1" in
        x86)   "$CC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        x86:*) env "${1#x86:}" "$CC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        a64)   "$A64" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        cx)    "$CXCC" < "$2" > "$3" 2> "$3.err" || return 0 ;;
        pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$2" > "$3.exe" 2> "$3.err" || return 0 ;;
    esac
    RC=0
    case "$1" in
        x86|x86:*) chmod +x "$3"; timeout 60 "$3" > "$3.out" 2>&1 || RC=$? ;;
        a64)  chmod +x "$3"; timeout 300 qemu-aarch64 "$3" > "$3.out" 2>&1 || RC=$? ;;
        cx)   timeout 300 "$D/cxvm" < "$3" > "$3.out" 2>&1 || RC=$? ;;
        pe)   (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$3.exe" > "$3.out" 2> /dev/null) || RC=$? ;;
    esac
    LAST=$(tail -1 "$3.out" | tr -d '\r')
}
OTHER=""
[ -n "$A64" ] && OTHER="$OTHER a64"
[ -n "$CXCC" ] && OTHER="$OTHER cx"
[ "$WINE" = 1 ] && OTHER="$OTHER pe"

# The filed repro, verbatim, and its swapped form.
cat > "$D/r1.cyr" <<'EOF'
struct i { a; b; }
fn gen<T>(x: *T): i64 { return sizeof(T); }
var a = gen<f64>(0);
var b = gen<i>(0);
var r = a * 10 + b;
syscall(60, r);
EOF
cat > "$D/r2.cyr" <<'EOF'
struct i { a; b; }
fn gen<T>(x: *T): i64 { return sizeof(T); }
var b = gen<i>(0);
var a = gen<f64>(0);
var r = a * 10 + b;
syscall(60, r);
EOF
cat > "$D/s.cyr" <<'EOF'
struct i { a; b; c; }
struct Box<T> { v: T; n; }
var r = sizeof(Box<f64>) * 10 + sizeof(Box<i>);
syscall(60, r);
EOF
cat > "$D/f1.cyr" <<'EOF'
struct f64 { a; b; c; }
fn gs<T>(x: T): i64 { return sizeof(T); }
fn gp<T>(x: *T): i64 { return sizeof(T); }
fn main(): i64 {
    var p = f64 { 1, 2, 3 };
    var a = gs(1.5);
    var b = gs<f64>(p);
    var c = gp<f64>(&p);
    return a * 10 + b + c;
}
syscall(60, main());
EOF
cat > "$D/f2.cyr" <<'EOF'
struct f64 { a; b; c; }
fn gs<T>(x: T): i64 { return sizeof(T); }
fn main(): i64 {
    var p = f64 { 1, 2, 3 };
    var b = gs<f64>(p);
    var a = gs(1.5);
    return a * 10 + b;
}
syscall(60, main());
EOF
cat > "$D/i.cyr" <<'EOF'
struct i32 { a; b; c; d; }
fn gen<T>(x: *T): i64 { return sizeof(T); }
var b = gen<i32>(0);
syscall(60, b);
EOF

# The 6.7.14 filed repro, verbatim; its two calls swapped; the struct form, verbatim.
cat > "$D/p1.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
struct P<T> { v: T; }
struct R<T> { v: T; w; }
fn g2<A, B>(a: *A, b: *B): i64 { return sizeof(A) * 100 + sizeof(B); }
fn main(): i64 {
    var x = g2<P<R>, i32>(0, 0);
    var y = g2<P, R<i32>>(0, 0);
    fmt_int(x); syscall(1, 1, " ", 1); fmt_int(y); syscall(1, 1, "\n", 1);
    return 0;
}
syscall(60, main());
EOF
sed -e 's/var x = g2<P<R>, i32>(0, 0);/var x = g2<P, R<i32>>(0, 0);/' \
    -e 's/var y = g2<P, R<i32>>(0, 0);/var y = g2<P<R>, i32>(0, 0);/' "$D/p1.cyr" > "$D/p2.cyr"
cat > "$D/p3.cyr" <<'EOF'
struct P<T> { v: T; }
struct R<T> { v: T; w; }
struct Two<A, B> { a: A; b: B; }
fn main(): i64 {
    var t1: Two<P<R>, i32>;
    var t2: Two<P, R<i32>>;
    t2.b.w = 5;
    return t2.b.w;
}
syscall(60, main());
EOF
cat > "$D/pn.cyr" <<'EOF'
struct P<T> { v: T; }
struct R<T> { v: T; w; }
fn g2<A, B>(a: *A, b: *B): i64 { return sizeof(A) * 100 + sizeof(B); }
fn gen<T>(x: *T): i64 { return sizeof(T); }
var x = g2<P<R>, i32>(0, 0);
var y = g2<P, R<i32>>(0, 0);
var z = g2<i32, P>(0, 0);
var w = gen<P<R>>(0);
syscall(60, x - y - z - w);
EOF

# 6.7.15: an explicit all-i64 struct type argument (`gx<Box<i64>>`) is the base `Box`, as the annotation is — the
# filed repro (refused "a different struct type"), its two-parameter / spaced / unannotated forms.
cat > "$D/e1.cyr" <<'EOF'
struct Pt { x; }
struct Box<T> { v: T; }
fn gx<T>(b: T): i64 { return 7; }
fn gy<T>(a, b: T): i64 { return 8; }
fn main(): i64 { var bx: Box<i64> = Box<i64> { 1 }; return gx<Box<i64>>(bx); }
syscall(60, main());
EOF
sed 's/return gx<Box<i64>>(bx);/return gy<Box<i64>>(1, bx);/' "$D/e1.cyr" > "$D/e2.cyr"
sed 's/return gx<Box<i64>>(bx);/return gx<Box<i64> >(bx);/' "$D/e1.cyr" > "$D/e3.cyr"
sed 's/var bx: Box<i64> = Box<i64> { 1 };/var bx = Box<i64> { 1 };/' "$D/e1.cyr" > "$D/e4.cyr"
cat > "$D/en.cyr" <<'EOF'
struct Pt { x; }
struct Box<T> { v: T; }
fn gx<T>(b: T): i64 { return 7; }
fn main(): i64 { var p = Pt { 1 }; var bx: Box<i64> = Box<i64> { 1 }; var bp: Box<Pt> = Box<Pt> { p }; return gx<Box<i64>>(bx) + gx(bx) + gx<Box<Pt>>(bp) + gx(bp) - 21; }
syscall(60, main());
EOF

cat > "$D/e6.cyr" <<'EOF'
trait Show { fn show(self): i64; }
struct BB<T: Show> { v: T; }
fn gx<T>(b: *T): i64 { return 7; }
fn main(): i64 { return gx<BB<i64>>(0); }
syscall(60, main());
EOF
sed 's/^struct BB/impl Show for i64 { fn show(self): i64 { return self; } }\nstruct BB/' "$D/e6.cyr" > "$D/e7.cyr"

# xrow <id> <src> <want> <what>: the exit on every leg
xrow() {
    for leg in x86 x86:CYRIUS_RELEASE=1 $OTHER; do
        n=$(printf '%s_%s' "$1" "$leg" | tr -c 'a-zA-Z0-9' '_')
        run_leg "$leg" "$2" "$D/x_$n"
        if [ "$RC" -eq -1 ]; then bad "$1 $leg: did not build: $(grep -m1 'error' "$D/x_$n.err")"
        elif [ "$RC" -eq "$3" ]; then ok "$1 $leg: exit $3"
        else bad "$1 $leg: exit $RC, want $3 ($4)"; fi
    done
}
echo "R. the filed repro, verbatim, and swapped: gen<f64> and gen<i> (struct i, 16 B) are 8 and 16"
xrow R1 "$D/r1.cyr" 96 "88: gen<i> ran the f64 instance, both were gen\$i"
xrow R2 "$D/r2.cyr" 96 "176: gen<f64> ran the struct's instance"
echo "S. a generic struct: Box<f64> (16 B) and Box<i> (32 B) are two instances"
xrow S "$D/s.cyr" 192 "176: Box<i> took Box<f64>'s layout"
echo "F. struct f64: a scalar f64 (gs(1.5)) and the struct (gs<f64>(p), gp<f64>(&p)) are two instances"
xrow F1 "$D/f1.cyr" 128 "112: gs<f64>(p) ran the scalar instance"
xrow F2 "$D/f2.cyr" 104 "the scalar call ran the struct's instance"
echo "I. struct i32: gen<i32> binds the program's struct, as before"
xrow I "$D/i.cyr" 32 "gen<i32> did not bind struct i32"

# orow <id> <src> <want-line> <what>: exit 0 and the last line of the output on every leg
orow() {
    for leg in x86 x86:CYRIUS_RELEASE=1 $OTHER; do
        n=$(printf '%s_%s' "$1" "$leg" | tr -c 'a-zA-Z0-9' '_')
        run_leg "$leg" "$2" "$D/o_$n"
        if [ "$RC" -eq -1 ]; then bad "$1 $leg: did not build: $(grep -m1 'error' "$D/o_$n.err")"
        elif [ "$RC" -eq 0 ] && [ "$LAST" = "$3" ]; then ok "$1 $leg: $3"
        else bad "$1 $leg: exit $RC, '$LAST', want '$3' ($4)"; fi
    done
}
echo "P. two parameters, a type argument that is itself an instance: g2<P<R>, i32> and g2<P, R<i32>> are two instances"
orow P1 "$D/p1.cyr" "1604 812" "1604 1604: g2<P, R<i32>> ran g2<P<R>, i32>'s body, both g2\$P\$R\$i32"
orow P2 "$D/p2.cyr" "812 1604" "812 812: g2<P<R>, i32> ran g2<P, R<i32>>'s body"
xrow P3 "$D/p3.cyr" 5 "Two<P, R<i32>> took Two<P<R>, i32>'s layout"

echo "E. an explicit Box<i64> type argument is the base Box, as its annotation is (6.7.15)"
xrow E1 "$D/e1.cyr" 7 "refused: gx<Box<i64>> minted Box\$i64, bx is the base Box"
xrow E2 "$D/e2.cyr" 8 "refused: gy<Box<i64>>(1, bx)"
xrow E3 "$D/e3.cyr" 7 "refused: the closes spaced"
xrow E4 "$D/e4.cyr" 7 "refused: var bx = Box<i64> { 1 }"
xrow E5 "$D/en.cyr" 7 "refused: the explicit Box<i64> call"
# E6: the base answers for its bound when the list is written out (`_bnd_sbase`), as the minted instance did
if "$CC" < "$D/e6.cyr" > "$D/e6" 2> "$D/e6.err"; then bad "E6 x86: gx<BB<i64>> with no impl Show for i64 BUILT"
elif [ "$(grep -c '^error' "$D/e6.err")" -eq 1 ] && grep -qF "error:<source>:4:36: generic 'BB': its type argument does not implement trait 'Show'" "$D/e6.err"; then
    ok "E6 x86: gx<BB<i64>>, i64 short of BB's bound: refused once, at the type argument"
else bad "E6 x86: not the bound's one refusal: $(grep '^error' "$D/e6.err" | head -2 | tr '\n' '|')"; fi
xrow E7 "$D/e7.cyr" 7 "with impl Show for i64 the bound is met"

echo "N. x86_64: the instance names a coverage dump shows"
# nrow <id> <src> <want-file>: the dump, exactly
nrow() {
    rm -f "$D/$1.cov"
    if ! CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$D/$1.cov" "$CC" < "$2" > "$D/n_$1" 2> "$D/n_$1.err"; then
        bad "N $1: did not build: $(grep -m1 'error' "$D/n_$1.err")"; return 0
    fi
    chmod +x "$D/n_$1"; timeout 60 "$D/n_$1" > /dev/null 2>&1 || true
    if [ -f "$D/$1.cov" ] && cmp -s "$D/$1.cov" "$3"; then ok "N $1: $(sed 1d "$3" | sed 's/^[0-9]* <source>:[0-9]* //' | tr '\n' ' ')"
    else bad "N $1: the dump is '$(tr '\n' '|' < "$D/$1.cov" 2> /dev/null)', want '$(tr '\n' '|' < "$3")'"; fi
}
HDR='# cyrius-coverage 1'
printf '%s\n1 <source>:2 gen$f64\n1 <source>:2 gen$i\n' "$HDR" > "$D/r1.want"
printf '%s\n1 <source>:4 main\n1 <source>:2 gs$f64\n1 <source>:2 gs$.f64\n1 <source>:3 gp$.f64\n' "$HDR" > "$D/f1.want"
printf '%s\n1 <source>:2 gen$.i32\n' "$HDR" > "$D/i.want"
nrow R1 "$D/r1.cyr" "$D/r1.want"
nrow F1 "$D/f1.cyr" "$D/f1.want"
printf '%s\n1 <source>:3 g2$<P$R>$i32\n1 <source>:3 g2$P$<R$i32>\n1 <source>:3 g2$i32$P\n1 <source>:4 gen$P$R\n' "$HDR" > "$D/pn.want"
nrow I "$D/i.cyr" "$D/i.want"
nrow P "$D/pn.cyr" "$D/pn.want"
printf '%s\n1 <source>:4 main\n2 <source>:3 gx$Box\n2 <source>:3 gx$Box$Pt\n' "$HDR" > "$D/en.want"
nrow E "$D/en.cyr" "$D/en.want"

echo "V. a Vec<..> type argument is an i64's word (6.8.6)"
vsrc() {  # <stores in front of the caller>
    echo 'struct P { x: i64; y: i64; }'
    echo 'fn szof<T>(x: T): i64 { return sizeof(T); }'
    echo 'var g = 0;'
    awk -v n="$1" 'BEGIN { printf "fn fill(): i64 { "; for (i = 0; i < n; i++) printf "g = 1; "; print "return 0; }" }'
    echo 'fn main(): i64 { var p = P { x: 3, y: 4 }; return szof<P>(p) * 10 + szof<Vec<i64>>(5); }'
    echo 'syscall(60, main());'
}
vbad=""; n=80
while [ $n -lt 120 ]; do
    vsrc $n > "$D/v.cyr"
    vrc=0; "$CC" < "$D/v.cyr" > "$D/v" 2> /dev/null || vrc=$?
    [ $vrc -eq 0 ] || vbad="$vbad $n:$vrc"
    n=$((n + 1))
done
if [ -z "$vbad" ]; then ok "V1 x86: it compiles whatever number of stores is in front of it"
else bad "V1 x86: the compiler ended with <stores>:<rc>$vbad"; fi
vsrc 5 > "$D/v.cyr"
CYRIUS_SYMS="$D/v.syms" "$CC" < "$D/v.cyr" > "$D/v" 2> /dev/null || true
vn=$(sed -n 's/^[0-9a-f]* \(szof.*\)/\1/p' "$D/v.syms" 2> /dev/null | tr '\n' ' ')
if [ "$vn" = 'szof szof$P ' ]; then ok "V2 x86: the call is the generic's own body, with no instance of its own"
else bad "V2 x86: the names are '$vn', want 'szof szof\$P '"; fi
xrow V3 "$D/v.cyr" 168 "szof<Vec<i64>> is 8"
cat > "$D/v4.cyr" <<'EOF'
struct P { x: i64; y: i64; }
struct Bx<T> { v: T; }
struct Two<A, B> { a: A; b: B; }
fn a(): i64 { return zork; }
fn b(t: Two<Vec<nosuch>, i32>): i64 { return 0; }
fn c(t: Two<Vec<f32x4>, i32>): i64 { return 0; }
fn d(t: Two<Vec<P<i32>>, i32>): i64 { return 0; }
fn e(t: Two<Vec<Bx<bool>>, i32>): i64 { return 0; }
fn f(t: Two<Vec<i64, i64>, i32>): i64 { return 0; }
fn g(t: Two<i32, Vec<*P>>): i64 { return 0; }
fn h(): Two<Vec<Vec<nosuch>>, i64> { var t: Two<i64, i64>; return t; }
syscall(60, a());
EOF
v4rc=0; "$CC" < "$D/v4.cyr" > "$D/v4" 2> "$D/v4.err" || v4rc=$?
v4=$(sed -n 's/^error:<source>:\([0-9]*\):.*/\1/p' "$D/v4.err" | tr '\n' ' ')
if [ "$v4rc" -eq 1 ] && [ "$v4" = '4 5 6 7 8 9 10 11 ' ]; then ok "V4 x86: a Vec<..> that is refused is refused once, in source order"
else bad "V4 x86: rc $v4rc, the errors' lines are '$v4', want '4 5 6 7 8 9 10 11 '"; fi
cat > "$D/v5.cyr" <<'EOF'
enum U: stack { N0(); V1(x); }
struct Two<A, B> { a: A; b: B; }
struct Box<T> { v: T; n; }
fn mk(a) { return V1(a); }
fn uq(a) { var t, v = mk(a); return v; }
fn vgen<T>(t: Two<Vec<Box<T>>, i16>, k: T): i64 { return t.b * 10 + sizeof(T); }
fn main(): i64 {
    var g: Two<Vec<Box<i16>>, i16>;
    g.b = 9;
    var k: i16 = 1;
    return vgen<i16>(g, k) + uq(3);
}
syscall(60, main());
EOF
xrow V5 "$D/v5.cyr" 95 "refused: unknown type 'T', in a program with a \`: stack\` enum"

echo "T. $TC ($N rows)"
for leg in x86 x86:CYRIUS_RELEASE=1 x86:CYRIUS_DCE=1 $OTHER; do
    n=$(printf '%s' "$leg" | tr -c 'a-zA-Z0-9' '_')
    run_leg "$leg" "$TC" "$D/t_$n"
    if [ "$RC" -eq -1 ]; then bad "T $leg: the values file did not build: $(grep -m1 'error' "$D/t_$n.err")"
    elif [ "$RC" -eq 0 ] && [ "$LAST" = "$N passed, 0 failed ($N total)" ]; then ok "T $leg: $LAST"
    else bad "T $leg: exit $RC, '$LAST' (want '$N passed, 0 failed ($N total)') $(grep -m3 'FAIL' "$D/t_$n.out" | tr '\n' ' ')"; fi
done

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s) red"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — no two type arguments share a generic instance: f64 is \$f64, a struct named like a scalar \$.<name>, and a two-parameter fragment that is itself an instance <..> — the filed repros and their swaps (R, P), Box (S), struct f64 (F), struct i32 (I), Two (P3), an explicit Box<i64> the base Box (E) on x86_64 / RELEASE / aarch64 / cx / PE, the names (N) on x86_64, and $N rows (T) on x86_64 / RELEASE / DCE / aarch64 / cx / PE"
