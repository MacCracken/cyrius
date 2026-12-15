#!/bin/sh
# tests/gates/frontend/generic_f32_type_arg.sh — 6.7.21
#
# f32 IS A TYPE ARGUMENT, AND AN f32 ARGUMENT BINDS T = f32 (the user's decision D8, 2026-12-14: "Yes, bind T = f32").
# Through 6.7.20 `g<f32>(x)` was refused "unknown type 'f32' as a type argument" (the vocabulary was the return-type
# classifier's, which has no f32), and `g(f)` with `f: f32` ran the i64 instance on the bits — so a library serving
# both float precisions had to generate one tier from the other. f32 now has its own code (-10, beside f64's -9), read
# at the type-argument leaf (`_targ_f32`) and NOT by the return-type classifier, so `fn f(): f32` stays refused (6.7.16's
# D9). The f32 instance is the f64 one at four bytes: `x: T` / `var r: T` are f32 slots (an f64 value written there
# rounds once, an integer constant warns — and an f64 `x: T` now warns too, as `x: f64` does), the arithmetic is single
# precision, `Box<f32>`'s T field is 4 packed bytes, sizeof(T) is 4, and a `: T` return carries binary32 in an f64's
# return register (the landing box, `_ret_box_f64`), typed f32 at every call spelling (`_call_ret_flt`). What binds
# T = f32: an f32 local, parameter, global, capture, a call at an f32 instance, and through `p: *T` a `*f32` / `&f`
# (`_ic_pscalar`'s 0x24) — each the WHOLE argument, the 6.7.9 rule. An untyped `var` (a local, the declaration zone, a
# late global, a destructure, a method chain) takes the f32 as it takes an f64. The instance is `g$f32`, never `g$i32`.
# Filed: docs/development/issues/archived/2026-12-02-generics-refuse-f32-type-argument.md
#
#   R1 the filed repro's two fns, verbatim, with a harness line: p0_generic() is 0x40400000 (3.0f) — exit 33 — on
#      x86_64, x86_64 CYRIUS_IR=3, aarch64 (qemu), cx (cxvm) and PE (wine); it was refused at the type argument
#   W  x86_64, compile only: the filed repro draws no warning; `gid(f) * 2.0` is an f32 times an f64 (kind 5 — it was
#      a kind 2, `integer arithmetic with an f64 right operand`, when f32 ran the i64 instance); `gid(f) * two` with
#      `two: f32` is clean; an integer constant into `x: T` warns at T = f32 and (the sibling, same root) at T = f64,
#      inlined and out of line, as into `x: f64` — `gid<f64>(3)` passed 3's bits silently; `gid<f32>(0.5)` is clean
#   D  x86_64, compile only: `id<f32<i32>>(f)` is f32's own refusal, "'f32' takes no type arguments" (once), as
#      `f64<i32>` is; a bound met at f32 with only `impl Show for i64` is refused, its note naming `impl Show for f32`,
#      inferred and explicit
#   N  x86_64, the names a coverage dump shows: `gen<f32>` / `gen<i32>` / `gen<f64>` are `gen$f32`, `gen$i32`,
#      `gen$f64` — three instances; a program's own `struct f32` is `gs$.f32` (the `.` mark, as `struct f64`'s)
#   T  tests/tcyr/crossos/generic_f32.tcyr on x86_64 (default, CYRIUS_IR=1, CYRIUS_IR=3, CYRIUS_DCE=1), aarch64
#      (qemu), cx (cxvm) and PE (wine): "N passed, 0 failed (N total)", N derived from the file (one row per
#      `assert_eq(` call); the release gate's cross-OS leg runs it on ecb / ach / cass / pi
#   `fn f(): f32` still refused (6.7.16's D9) and `g<u32>` / `g<bool>` refused with the vocabulary's new words are
#   tests/gates/diagnostics/type_name_refused.sh's rows (ret_f32, targ_u32, targ_bool).
#
# MUTATION LEDGER (2026-12-14; a scratch copy of the tree with the one change, this gate run from that copy with
# CYCC=<the mutant built from it>), measured:
#   M0  the fix reverted (dfa5614ea's src and         -> RED 27 rows: R1 on every leg (refused at the type argument);
#       compiler)                                        W (the repro; `gid(f) * 2.0` a kind 2; the four
#                                                        integer-constant rows silent, at f64 too); D1 (`unknown type
#                                                        'f32'`), D3 (`gb(f)` COMPILED: it ran the i64 impl on the
#                                                        bits), D4; N1 (refused), N2 (`gs$f32`, unmarked); T on every
#                                                        leg (the file does not build)
#   M1  `_append_conc_name` spells -10 `i32`           -> RED N1 (`2 gen$i32`, no `gen$f32`); T on every leg
#                                                        (`g3_k<f32>(f)` ran `g3_k$i32`'s body: 0x7F800000), the
#                                                        values file's 3 warnings
#   M2  `_ic_pscalar` without its 0x24 rung            -> RED T on every leg (3 rows: a `*f32` local, `&f`, sizeof)
#   M3  no `_f32_init_round` in PARSE_RETURN nor       -> RED T on every leg (5 rows: `return 1.5;` inlined and
#       `_mret_f32_round`                                inferred, `return h;`, the two `(T, ..)` elements)
#   M4  `_bx_tp_kind` dropped (x: T keeps the name     -> RED W (the four integer-constant rows, 1 warning of 5); T on
#       `T`'s kind)                                      every leg (the two `0.1 into x: T` rows)
#   M5  `_gzf_ty` always F64_TYID (the zone's f32      -> RED T on every leg (the six declaration-zone rows), the
#       verdict typed f64)                               values file's 6 warnings
#   M6  `_ie_kind` without its `ck == 2` arm           -> RED T on every leg (the file does not build: `{ g3_gid(f) }`
#                                                        an integer branch beside an f32 one)
#   M7  `_targ_name_ok` takes f64 only (the call       -> RED D4 (the bound refusal at 4:50, not the call's 4:43); T
#       lookahead's list check, 6.7.20's)                on every leg (`var da, db = g3_mm<f32>(f)`: "multi-value
#                                                        destructure needs a call on the right-hand side")
#   M8  `_tc_f64_ret_divert`'s aarch64 / cx early      -> RED T a64, T cx (3 rows: `return g3_fd3(2.5, a, b);` at an
#       return kept for the f32 class (the review       inferred and an explicit f32, the recursive instance's base
#       fix's mutant)                                    case — binary64 bits for the f32: the tail `jmp` skipped
#                                                        the round); x86 / IR / DCE / PE green (the box diverts there)
#   M9  the `ret2` arm without its two                 -> RED T on every leg (3 rows: `ret2(1.5, 7);` inlined, `ret2(h,
#       `_mret_f32_round` calls                          7);` out of line, `ret2(7, h);`'s second element — binary64
#                                                        bits for the f32); and `_mret_f32_round` reading `_cur_fn_ix`
#                                                        in a replay -> RED the two inlined rows (`return (1.5, 7);`,
#                                                        `ret2(1.5, 7);`) on x86 / IR / DCE: they run in the replay
#   M10 PARSE_RETURN's value path back to             -> RED T on every leg (10 rows: every f32 element of a forwarded
#       `_bx_pcmpe_ret` and no multi-value tail          `(f64, ..)` call — tail-shaped, inlined, parenthesised, the
#       divert (`_tc_mret_f32_divert`)                   second element, the first and third of three, an inferred /
#                                                        explicit f64 instance, a method); the divert alone dropped ->
#                                                        RED the 5 tail-shaped rows on every leg; `_bx_pcmpe_ret_fwd`
#                                                        reading `_cur_fn_ix` in a replay -> RED the inlined row
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=generic_f32_type_arg
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit — the
# defer_every_return_path.sh helper.
WP="$D/wine"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null
unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_BOUNDS

fails=0
skips=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

TC=tests/tcyr/crossos/generic_f32.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
# One row per `assert_eq(` call (the file defines none). The floor keeps a gutted file from passing.
N=$(awk '/^[[:space:]]*#/{next} /assert_eq\(/{n++} END{print n+0}' "$TC")
FLOOR=136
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

echo "R1. the filed repro's two fns, verbatim: p0_generic() is 0x40400000 (3.0f) — exit 33"
cat > "$D/r1.cyr" <<'EOF'
fn p0_twice<T>(x: T): T { var r: T = x + x; return r; }
fn p0_generic(): i64 { var a: f32 = 1.5; var b: f32 = p0_twice<f32>(a); return load32(&b); }
if (p0_generic() == 0x40400000) { syscall(60, 33); }
syscall(60, 1);
EOF
for leg in x86 x86:CYRIUS_IR=3 $OTHER; do
    n=$(printf 'R1_%s' "$leg" | tr -c 'a-zA-Z0-9' '_')
    run_leg "$leg" "$D/r1.cyr" "$D/r_$n"
    if [ "$RC" -eq -1 ]; then bad "R1 $leg: did not build: $(grep -m1 'error' "$D/r_$n.err")"
    elif [ "$RC" -eq 33 ]; then ok "R1 $leg: exit 33"
    else bad "R1 $leg: exit $RC, want 33 (1 = p0_generic() is not 3.0f's bits)"; fi
done

echo "W. x86_64 warnings: an f32 instance's value mixes like an f32, and x: T takes its type's argument rule"
nw=$(grep -c 'warning' "$D/r_R1_x86.err" 2>/dev/null || true)
if [ -s "$D/r_R1_x86" ] && [ "$nw" -eq 0 ]; then ok "W R1: no warning"
else bad "W R1: did not build, or $nw warning(s): $(grep -m1 -E 'warning|error' "$D/r_R1_x86.err")"; fi
cat > "$D/wmix.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn gid<T>(x: T): T { return x; }
fn gid3<T>(x: T, a, b): T { return x; }
fn main(): i64 {
    var f: f32 = 1.5;
    var two: f32 = 2.0;
    var a = gid(f) * 2.0;
    var b = gid(f) * two;
    var c = gid<f32>(3);
    var d = gid<f64>(3);
    var e = gid3<f64>(3, 1, 2);
    var g = gid3<f32>(3, 1, 2);
    var h = gid<f32>(0.5);
    return 0;
}
var rc = main();
syscall(60, rc);
EOF
"$CC" < "$D/wmix.cyr" > "$D/wmix" 2> "$D/wmix.err" || true
K5='f32 arithmetic with a non-f32 right operand'
K4='an integer stored into an f64/f32 slot keeps its integer bits (write a float literal)'
# wrow <line> <want: kind text or "none"> <what>
wrow() {
    got=$(grep "^warning:<source>:$1:" "$D/wmix.err" | sed 's/^warning:<source>:[0-9]*:[0-9]*: //' || true)
    if [ "$2" = none ]; then
        if [ -z "$got" ]; then ok "W $3: no warning"; else bad "W $3: '$got', want none"; fi
    elif [ "$got" = "$2" ]; then ok "W $3: '$2'"
    else bad "W $3: '$got', want '$2'"; fi
}
wrow 7 "$K5" "gid(f) * 2.0 (line 7) — an f32 times an f64 (was a kind 2: T = i64)"
wrow 8 none "gid(f) * two, two: f32 (line 8)"
wrow 9 "$K4" "gid<f32>(3) (line 9) — an integer constant into x: T at f32"
wrow 10 "$K4" "gid<f64>(3) (line 10) — at f64 too (it passed 3's bits silently)"
wrow 11 "$K4" "gid3<f64>(3, 1, 2) (line 11) — an ordinary call"
wrow 12 "$K4" "gid3<f32>(3, 1, 2) (line 12) — an ordinary call"
wrow 13 none "gid<f32>(0.5) (line 13) — an f64 literal rounds, silently"
nw=$(grep -c '^warning' "$D/wmix.err" || true)
if [ "$nw" -eq 5 ]; then ok "W the mix file: 5 warnings in all"
else bad "W the mix file: $nw warnings, want 5: $(tr '\n' ' ' < "$D/wmix.err")"; fi

echo "D. x86_64 refusals at f32"
# drow <id> <src> <want-line> <what>: refused, exactly one error line, which is <want-line>
drow() {
    printf '%b' "$2" > "$D/$1.cyr"
    drc=0; "$CC" < "$D/$1.cyr" > "$D/$1" 2> "$D/$1.err" || drc=$?
    ne=$(grep -c '^error' "$D/$1.err" || true)
    if [ "$drc" -eq 0 ]; then bad "D $1: $4 compiled (want it refused)"
    elif [ "$ne" -ne 1 ]; then bad "D $1: $4: $ne errors, want 1: $(grep '^error' "$D/$1.err" | tr '\n' '|')"
    elif grep -qF -- "$3" "$D/$1.err"; then ok "D $1: $4: '$3'"
    else bad "D $1: $4: '$(grep '^error' "$D/$1.err")', want '$3'"; fi
}
drow D1 'fn id<T>(v: T): i64 { return 1; }\nfn main(): i64 { var f: f32 = 1.5; return id<f32<i32>>(f); }\nsyscall(60, main());\n' \
    "error:<source>:2:46: 'f32' takes no type arguments" "id<f32<i32>>(f)"
drow D2 'fn id<T>(v: T): i64 { return 1; }\nfn main(): i64 { var h: f64 = 1.5; return id<f64<i32>>(h); }\nsyscall(60, main());\n' \
    "error:<source>:2:46: 'f64' takes no type arguments" "id<f64<i32>>(h) (the control)"
BND='trait Show { fn show(self): i64; }\nimpl Show for i64 { fn show(self): i64 { return 1; } }\nfn gb<T: Show>(x: T): i64 { return x.show(); }\n'
drow D3 "${BND}"'fn main(): i64 { var f: f32 = 1.5; return gb(f); }\nsyscall(60, main());\n' \
    "error:<source>:4:43: generic 'gb': its type argument does not implement trait 'Show'" "gb(f) with only impl Show for i64"
if grep -qF 'needs `impl Show for f32`' "$D/D3.err"; then ok "D D3: the note names impl Show for f32"
else bad "D D3: the note does not name impl Show for f32: $(grep 'note' "$D/D3.err")"; fi
drow D4 "${BND}"'fn main(): i64 { var f: f32 = 1.5; return gb<f32>(f); }\nsyscall(60, main());\n' \
    "error:<source>:4:43: generic 'gb': its type argument does not implement trait 'Show'" "gb<f32>(f) with only impl Show for i64"
if grep -qF 'needs `impl Show for f32`' "$D/D4.err"; then ok "D D4: the note names impl Show for f32"
else bad "D D4: the note does not name impl Show for f32: $(grep 'note' "$D/D4.err")"; fi

echo "N. x86_64: the instance names a coverage dump shows"
cat > "$D/n1.cyr" <<'EOF'
fn bw(x): i64 { return x; }
fn gen<T>(x: T, a, b): i64 { return sizeof(T); }
fn main(): i64 { var f: f32 = 1.5; var h: f64 = 1.5; return gen<f32>(f, 0, 0) + gen<i32>(3, 0, 0) + gen<f64>(h, 0, 0); }
syscall(60, main());
EOF
cat > "$D/n2.cyr" <<'EOF'
struct f32 { a; b; c; }
fn gs<T>(x: *T, a, b): i64 { return sizeof(T); }
fn main(): i64 { var p: f32; return gs<f32>(&p, 0, 0) + gs<i32>(&p, 0, 0); }
syscall(60, main());
EOF
# nrow <id> <src> <exit> <want-file>: the run's exit and the dump, exactly
nrow() {
    rm -f "$D/$1.cov"
    if ! CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$D/$1.cov" "$CC" < "$2" > "$D/n_$1" 2> "$D/n_$1.err"; then
        bad "N $1: did not build: $(grep -m1 'error' "$D/n_$1.err")"; return 0
    fi
    chmod +x "$D/n_$1"; nrc=0; timeout 60 "$D/n_$1" > /dev/null 2>&1 || nrc=$?
    if [ "$nrc" -ne "$3" ]; then bad "N $1: exit $nrc, want $3"; fi
    if [ -f "$D/$1.cov" ] && cmp -s "$D/$1.cov" "$4"; then ok "N $1: exit $3; $(sed 1d "$4" | sed 's/^[0-9]* <source>:[0-9]* //' | tr '\n' ' ')"
    else bad "N $1: the dump is '$(tr '\n' '|' < "$D/$1.cov" 2> /dev/null)', want '$(tr '\n' '|' < "$4")'"; fi
}
HDR='# cyrius-coverage 1'
printf '%s\n1 <source>:3 main\n1 <source>:2 gen$f32\n1 <source>:2 gen$i32\n1 <source>:2 gen$f64\n' "$HDR" > "$D/n1.want"
printf '%s\n1 <source>:3 main\n1 <source>:2 gs$.f32\n1 <source>:2 gs$i32\n' "$HDR" > "$D/n2.want"
nrow N1 "$D/n1.cyr" 16 "$D/n1.want"
nrow N2 "$D/n2.cyr" 28 "$D/n2.want"

echo "T. $TC ($N rows)"
for leg in x86 x86:CYRIUS_IR=1 x86:CYRIUS_IR=3 x86:CYRIUS_DCE=1 $OTHER; do
    n=$(printf '%s' "$leg" | tr -c 'a-zA-Z0-9' '_')
    run_leg "$leg" "$TC" "$D/t_$n"
    if [ "$RC" -eq -1 ]; then bad "T $leg: the values file did not build: $(grep -m1 'error' "$D/t_$n.err")"
    elif [ "$RC" -eq 0 ] && [ "$LAST" = "$N passed, 0 failed ($N total)" ]; then ok "T $leg: $LAST"
    else bad "T $leg: exit $RC, '$LAST' (want '$N passed, 0 failed ($N total)') $(grep -m3 'FAIL' "$D/t_$n.out" | tr '\n' ' ')"; fi
done
nw=$(grep -c '^warning' "$D/t_x86.err" 2>/dev/null || true)
if [ "$nw" -eq 0 ]; then ok "T x86: the values file draws no warning"
else bad "T x86: $nw warning(s): $(grep -m2 '^warning' "$D/t_x86.err" | tr '\n' ' ')"; fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s) red"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — f32 is a type argument and an f32 argument binds T = f32: the filed repro (R1) on x86_64 / IR / aarch64 / cx / PE, the warnings (W), the refusals (D) and the instance names (N) on x86_64, and $N rows (T) on x86_64 / IR / DCE / aarch64 / cx / PE"
