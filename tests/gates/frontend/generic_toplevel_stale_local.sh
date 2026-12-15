#!/bin/sh
# tests/gates/frontend/generic_toplevel_stale_local.sh — 6.7.21
#
# A TOP-LEVEL STATEMENT READS THE GLOBAL IT NAMES, NEVER A PARAMETER OR LOCAL OF THE LAST-DEFINED FN. The fn epilogue
# (`_PARSE_FN_DEF_IMPL`, parse/fn/def.cyr) cleared the in-fn flag but left the local count (GFLC) at the body's slot
# count, so FINDLOCAL at top level still found the last fn's parameters and locals; the readers guarded on the in-fn
# flag (in their own fn or their caller) were right, the nine reachable at top level without one read the stale slot —
# the generic inference's six (`_infer_conc_at`, `_ic_ascalar`, `_gsc_name`, `_gsc_addr_of`, `_ic_pp_name`,
# `_ic_pp_addr`), `_asg_compound_load`, `_try_vec_direct` and `_spv_local`. Measured through 6.7.20 on x86_64, aarch64,
# cx and PE (under wine): a generic call bound T from the stale local (each row since its binding landed: an f64 6.7.9,
# a struct pointer 6.7.14, an i32 pointee 6.7.15, a struct value at least 6.6.11 — `fn other(x)` last and
# `var x: f64 = 1.5;` ran `bits(x)`'s i64 instance; the reverse, `&x` / `*S` / `**S` / a struct value through `p: *T` /
# `q: T` / `p: **T`, all at sizeof 8), a compound assignment loaded the global from a frame slot (SIGSEGV on x86_64 /
# aarch64, exit 5 on PE, a wrong value on cx; under a stale struct / vector local a false struct / vector refusal), a
# SIMD intrinsic ran its direct xmm path on frame slots (x86_64 and PE only: SIGSEGV / exit 5; aarch64 and cx refused
# it) and a value-form vector argument passed a frame slot's address (SIGSEGV on x86_64 / aarch64, exit 5 on PE; cx
# compiled it and ran it) where the same program with the names apart is refused. Now the epilogue resets the local
# count with the flag: no local outlives its fn (a fn emitted inside another — a generic instance, the async constructor
# — is put back by `_fnst_restore`). The compiler's own top level and the whole corpus compile byte-identical (no corpus
# file reached a stale local: an instrumented FINDLOCAL saw none). Spec: the 6.7.21 docs pass's f32gen#10 (no issue
# file; a miscompile of valid cyrius, no decision).
#
#   R  the spec's repros verbatim (b1 – b4, c1 – c10, s1 / s2, e1 – e3) on x86_64, x86_64 CYRIUS_IR=3, aarch64 (qemu),
#      cx (cxvm) and PE (wine): each exits with its "should" value (b1 1 / b3 4 / c3 4 / c5 8 / c6 4 / c9 1 / s1 24
#      were 2 / 8 / 8 / 4 / 8 / 2 / 8 at 879b652d3, the lane base, where D8 had landed — b3 / c3 / c5 are D8's f32 rows,
#      never a 6.7.20 bug: 6.7.20 binds no f32); the renamed and in-fn controls unchanged
#   F  compile only, every leg: a SIMD intrinsic at top level under stale f64v2 locals named like its operands is
#      refused "SIMD intrinsics must be called inside a function" (x86_64 and PE compiled it: SIGSEGV / exit 5 under
#      wine; aarch64 and cx refused it already), and `lanes(w)` with `w` a global array under a stale `w: f64v2` local
#      is the value-form vector refusal (x86_64 / aarch64 compiled it: SIGSEGV; PE compiled it: exit 5 under wine; cx
#      compiled it and ran it: exit 7) — each the message the same program with the names apart gets
#   T  tests/tcyr/crossos/toplevel_global_after_fn_local.tcyr on x86_64 (default, CYRIUS_IR=1, CYRIUS_IR=3,
#      CYRIUS_DCE=1), aarch64 (qemu), cx (cxvm) and PE (wine): "N passed, 0 failed (N total)", N derived from the file
#      (one row per `assert_eq(` call), warning-free on x86_64; the release gate's cross-OS leg runs it on ecb / ach /
#      cass / pi
#
# MUTATION LEDGER (2026-12-14; a scratch copy of the tree with the one change, this gate run from that copy with
# CYCC=<the mutant built from it>), measured:
#   M0  the epilogue's `SFLC(S, 0)` dropped (879b652d3's  -> RED 49 rows: R on every leg (7 repros each: b1 2, b3 8,
#       epilogue)                                          c3 8, c5 4, c6 8, c9 2, s1 8); F f1 x86 / PE (the SIMD
#                                                          row compiled; its direct path is x86-family only), F f3
#                                                          x86 / aarch64 / cx / PE (compiled); T on every leg (the
#                                                          file does not build: the stale struct parameter's false
#                                                          refusal) and its warnings (the i64 instance ran: 3). With
#                                                          the struct and vector rows cut, the file builds: 11
#                                                          generic rows FAIL and the first compound assignment
#                                                          SIGSEGVs
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=generic_toplevel_stale_local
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

TC=tests/tcyr/crossos/toplevel_global_after_fn_local.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
# One row per `assert_eq(` call (the file defines none). The floor keeps a gutted file from passing.
N=$(awk '/^[[:space:]]*#/{next} /assert_eq\(/{n++} END{print n+0}' "$TC")
FLOOR=30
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

# compile_leg <leg> <src> <out-binary>: compile <src> for <leg>; CRC = the compiler's exit, <out>.err its stderr.
compile_leg() {
    CRC=0
    case "$1" in
        x86)   "$CC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        x86:*) env "${1#x86:}" "$CC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        a64)   "$A64" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        cx)    "$CXCC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$2" > "$3.exe" 2> "$3.err" || CRC=$? ;;
    esac
    return 0
}
# run_leg <leg> <src> <out-binary>: compile <src> for <leg>, run it; sets RC (exit, -1 = no build)
# and LAST (the last line of its output, CR stripped).
run_leg() {
    RC=-1; LAST=''
    compile_leg "$1" "$2" "$3"
    [ "$CRC" -eq 0 ] || return 0
    case "$1" in
        pe) [ -s "$3.exe" ] || return 0 ;;
        *)  [ -s "$3" ] || return 0 ;;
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

# --- R: the spec's repros, verbatim (each file: lib/syscalls.cyr, the fns, the top level, `syscall(60, r)`) ---
BITSF='fn bits<T>(q: T): i64 { var two: T = 2.0; var y: T = q * two; if (y == 3.0) { return 1; } return 2; }'
BITSI='fn bits<T>(q: T): i64 { var two: T = 2; var y: T = q * two; if (y == 6) { return 1; } return 2; }'
SZ='fn bits<T>(q: T): i64 { return sizeof(T); }'
GSZP='fn gsz<T>(p: *T): i64 { return sizeof(T); }'
GSZQ='fn gsz<T>(q: T): i64 { return sizeof(T); }'
OTH='fn other(x): i64 { return x; }'
BIG='struct Big { a; b; c; d; e; }'
PT='struct Pt { a; b; c; }'
# rfile <name> <line>...: $D/<name>.cyr, the lines after the include
rfile() {
    f="$D/$1.cyr"; shift
    printf 'include "lib/syscalls.cyr"\n' > "$f"
    for l in "$@"; do printf '%s\n' "$l" >> "$f"; done
}
rfile b1  "$BITSF" "$OTH" 'var x: f64 = 1.5;' 'var r = bits(x);' 'syscall(60, r);'
rfile b2  "$BITSF" "$OTH" 'var z: f64 = 1.5;' 'var r = bits(z);' 'syscall(60, r);'
rfile b3  "$SZ" "$OTH" 'var x: f32 = 1.5;' 'var r = bits(x);' 'syscall(60, r);'
rfile b4  "$SZ" "$OTH" 'var z: f32 = 1.5;' 'var r = bits(z);' 'syscall(60, r);'
rfile c1  "$BITSF" "$OTH" 'var x: f64 = 1.5;' 'fn main(): i64 { return bits(x); }' 'var r = main();' 'syscall(60, r);'
rfile c2  "$OTH" "$BITSF" 'var x: f64 = 1.5;' 'var r = bits(x);' 'syscall(60, r);'
rfile c3  "$GSZP" "$OTH" 'var x: f32 = 1.5;' 'var r = gsz(&x);' 'syscall(60, r);'
rfile c4  "$GSZP" "$OTH" 'var z: f32 = 1.5;' 'var r = gsz(&z);' 'syscall(60, r);'
rfile c5  "$GSZQ" 'fn other(x: f32): i64 { return 0; }' 'var x = 7;' 'var r = gsz(x);' 'syscall(60, r);'
rfile c6  "$BIG" "$GSZP" 'fn other(x: *Big): i64 { return 0; }' 'var x: i32 = 7;' 'var r = gsz(&x);' 'syscall(60, r);'
rfile c7  "$BIG" "$GSZP" 'fn other(x: *Big): i64 { return 0; }' 'var z: i32 = 7;' 'var r = gsz(&z);' 'syscall(60, r);'
rfile c8  "$GSZQ" 'fn other(x: f32): i64 { return 0; }' 'var z = 7;' 'var r = gsz(z);' 'syscall(60, r);'
rfile c9  "$BITSI" 'fn other(x: f64): i64 { return 0; }' 'var x = 3;' 'var r = bits(x);' 'syscall(60, r);'
rfile c10 "$BITSI" 'fn other(x: f64): i64 { return 0; }' 'var z = 3;' 'var r = bits(z);' 'syscall(60, r);'
rfile s1  "$PT" "$GSZP" "$OTH" 'var x = Pt { 1, 2, 3 };' 'var r = gsz(&x);' 'syscall(60, r);'
rfile s2  "$PT" "$GSZP" "$OTH" 'var z = Pt { 1, 2, 3 };' 'var r = gsz(&z);' 'syscall(60, r);'
rfile e1  'var buf[64];' 'fn other(gp): i64 { return gp; }' 'var gp: *i32 = &buf;' 'var q = gp + 1;' 'syscall(60, q - &buf);'
rfile e2  'var buf[64];' 'fn other(zz): i64 { return zz; }' 'var gp: *i32 = &buf;' 'var q = gp + 1;' 'syscall(60, q - &buf);'
rfile e3  'fn other(h: f64): i64 { return 0; }' 'var h = 3;' 'var y = h * 2;' 'syscall(60, y);'

echo "R. the spec's repros, verbatim: each exits with its \"should\" value"
for leg in x86 x86:CYRIUS_IR=3 $OTHER; do
    nr=0
    for row in b1:1 b2:1 b3:4 b4:4 c1:1 c2:1 c3:4 c4:4 c5:8 c6:4 c7:4 c8:8 c9:1 c10:1 s1:24 s2:24 e1:4 e2:4 e3:6; do
        name=${row%%:*}; want=${row#*:}
        n=$(printf 'R_%s_%s' "$name" "$leg" | tr -c 'a-zA-Z0-9' '_')
        run_leg "$leg" "$D/$name.cyr" "$D/$n"
        if [ "$RC" -eq -1 ]; then bad "R $name $leg: did not build: $(grep -m1 'error' "$D/$n.err")"
        elif [ "$RC" -ne "$want" ]; then bad "R $name $leg: exit $RC, want $want"
        else nr=$((nr + 1)); fi
    done
    [ "$nr" -eq 19 ] && ok "R $leg: all 19 repros give their value"
done

echo "F. a top-level shape the same program refuses with the names apart is refused under a stale local too"
rfile f1 'fn other(): i64 { var r: f64v2; var a: f64v2; var b: f64v2; return 0; }' \
    'var r[16];' 'var a[16];' 'var b[16];' 'f64v_add(&r, &a, &b, 2);' 'syscall(60, load64(&r));'
rfile f2 'fn other(): i64 { var r2: f64v2; var a2: f64v2; var b2: f64v2; return 0; }' \
    'var r[16];' 'var a[16];' 'var b[16];' 'f64v_add(&r, &a, &b, 2);' 'syscall(60, load64(&r));'
rfile f3 'fn lanes(v: f64v2): i64 { return 7; }' 'fn other(): i64 { var w: f64v2; return 0; }' \
    'var w[16];' 'var r = lanes(w);' 'syscall(60, r);'
rfile f4 'fn lanes(v: f64v2): i64 { return 7; }' 'fn other(): i64 { var w2: f64v2; return 0; }' \
    'var w[16];' 'var r = lanes(w);' 'syscall(60, r);'
FSIMD='error:<source>:6:10: SIMD intrinsics must be called inside a function'
FVEC="error:<source>:5:15: a value-form vector argument to 'lanes' is a local of its type"
# frow <name> <leg> <want-prefix> <what>
frow() {
    n=$(printf 'F_%s_%s' "$1" "$2" | tr -c 'a-zA-Z0-9' '_')
    compile_leg "$2" "$D/$1.cyr" "$D/$n"
    got=$(grep -m1 '^error' "$D/$n.err" || true)
    case "$got" in
        "$3"*) if [ "$CRC" -ne 0 ]; then ok "F $1 $2: refused, $4"; else bad "F $1 $2: exit 0 beside '$got'"; fi ;;
        *) bad "F $1 $2: exit $CRC, '$got' (want '$3 ..')" ;;
    esac
}
for leg in x86 $OTHER; do
    frow f1 "$leg" "$FSIMD" "f64v_add(&r, &a, &b, 2) under stale f64v2 locals r, a, b"
    frow f2 "$leg" "$FSIMD" "control: the same with the locals named apart"
    frow f3 "$leg" "$FVEC" "lanes(w) with a global array w under a stale w: f64v2"
    frow f4 "$leg" "$FVEC" "control: the same with the local named apart"
done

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
echo "PASS: $G — a top-level statement reads the global it names, not the last fn's local: the spec's 19 repros (R) on x86_64 / IR / aarch64 / cx / PE, the refusals (F) on every leg, and $N rows (T) on x86_64 / IR / DCE / aarch64 / cx / PE"
