#!/bin/sh
# tests/gates/frontend/slice_element_in_place.sh — 6.8.5
#
# A SLICE ELEMENT IS REACHED WHERE IT STANDS (docs/development/issues/archived/2026-12-25-a-slice-element-is-a-function-call.md).
#
# THE DEFECT (reads since 5.8.15, stores since 6.7.8, every target). `s[i]` and `s[i] = v` were calls into lib/slice.cyr: a
# frame, two compares, the element. The network, TLS and JSON code reads its input through slices, and paid that for each
# byte: 51 instructions round a loop's element on x86_64, 52 on aarch64, 87 on riscv64. They are 33, 32 and 43 now.
#
# THE FIX. The two compares stand at the access and only the way out is a call (`_sl_at`, src/frontend/parse/expr/
# subscript.cyr). What a program means did not change, so nearly every row here is green on 6.8.4 too. Red there: C, and I5 and
# I6, which built and read or wrote with no check.
#
# ROWS. T: tests/tcyr/crossos/slice_element_in_place.tcyr, whose head says what it holds, on x86_64 plain, with CYRIUS_RELEASE=1,
# CYRIUS_DCE=1 and CYRIUS_BOUNDS=1, and for PE under wine; on aarch64, riscv64 and cx its values, and each of its children
# started from here, since a program cannot start one there. C: every form of an element, built with CYRIUS_COVERAGE=1, enters
# no fn named `_slice_idx_`. K: 4,000 subscripts in one fn, and 2,700 beside 900 branches: each is two jump targets on x86_64,
# where a fn may have 1,023 (what is counted of them: tests/gates/codegen/jump_target_cap.sh, J). I: without lib/slice.cyr
# each form is refused once, and so it is where a program has a `_slice_idx_addr` of its own and nothing to stop it. After an
# `await`: axis 14 of coroutine_midbody_suspend.sh.
#
# mutant: below_zero_passes src/frontend/parse/expr/subscript.cyr _sl_at "var j1 = EJCC(S, 0x8C);" => "var j1 = EJCC(S, 0x82);" -> "v = s[i], [u8]: i = -1 "
# mutant: past_the_end_passes src/frontend/parse/expr/subscript.cyr _sl_at "var j2 = EJCC(S, 0x8C);" => "var j2 = EJMP0(S);" -> "s[i] = v, [i64]: i = len "
# mutant: length_is_an_index src/frontend/parse/expr/subscript.cyr _sl_at "var j2 = EJCC(S, 0x8C);" => "var j2 = EJCC(S, 0x8E);" -> "v = s[i], [i64]: i = len "
# mutant: compared_without_sign src/frontend/parse/expr/subscript.cyr _sl_at "var j2 = EJCC(S, 0x8C);" => "var j2 = EJCC(S, 0x82);" -> "v = s[i], [u8]: i = 0, a slice of length -5 "
# mutant: index_not_reloaded src/frontend/parse/expr/subscript.cyr _sl_at "    EMOVRA_R3(S);                 # again" => "    # again" -> "T (cx)"
# mutant: length_by_its_slot src/frontend/parse/expr/subscript.cyr _sl_at "    EFLADDR(S, li);\n    EADDRA_IMM(S, 8);\n    ELOAD64(S);" => "    EFLLOAD(S, li - 1);" -> "T (x86_64)"
# mutant: wide_read_as_narrow src/frontend/parse/expr/subscript.cyr _sl_load "if (w == 4) { ELOAD32(S); }" => "if (w == 4) { ELOAD16(S); }" -> "[u32] s[0]"
# mutant: landings_counted src/frontend/parse/expr/subscript.cyr _sl_at "    _jie_add(S, cp);\n" => "" -> "K1 (x86_64)"
# mutant: helper_called src/frontend/parse/expr/subscript.cyr _sl_at "    ETESTAZ(S);\n" => "    EFLADDR(S, li); EPUSHR(S); EMOVRA_R3(S); EPUSHR(S); EMOVI(S, w); EPUSHR(S); ECALLPOPS(S, 3); ECALLFIX(S, _FINDFN_CSTR(S, \"_slice_idx_addr\", 15)); ECALLCLEAN(S, 3); return 0;\n    ETESTAZ(S);\n" -> "C (x86_64)"
# mutant: index_folder_left_armed src/frontend/parse/expr/subscript.cyr _slice_sub_read "    _cfo = 0;\n" => "" -> "T (x86_64)"
# mutant: helper_looked_for src/frontend/parse/expr/subscript.cyr _sl_trap "\"_slice_bounds_trap\", 18" => "\"_slice_idx_addr\", 15" -> "I6 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=slice_element_in_place
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
skips=0
# leg <driver>: 0 = it compiles and what it writes runs here
leg() {
    lrc=0; drv_leg "$1" "$T" || lrc=$?
    [ "$lrc" -ne 77 ] || { echo "  SKIP: $1: $DRV_WHY"; skips=$((skips + 1)); return 1; }
    [ "$lrc" -eq 0 ] || { bad "$1: $DRV_WHY"; return 1; }
}
name() { if [ "$1" = main ]; then echo x86_64; else drv "$1" label; fi; }
# built <compiler> <source> <out>
built() {
    brc=0
    timeout 120 "$1" < "$2" > "$3" 2> "$3.err" || brc=$?
    if [ "$brc" -ne 0 ] || [ ! -s "$3" ]; then return 1; fi
    chmod +x "$3"
}

# --- T: the corpus file
TC=tests/tcyr/crossos/$G.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
FLOOR=190
KIDS=$(sed -n 's/^var KINDS = \([0-9]*\);$/\1/p; s/^var EXTRA = \([0-9]*\);$/\1/p' "$TC" | tr '\n' ' ')
KIDS=$(echo "$KIDS" | awk '{ print $1 * 5 + $2 }')
[ "$KIDS" -ge 69 ] || { echo "FAIL: $G: $KIDS children in $TC (floor 69)"; exit 1; }
# judged <label> <exit> <output> <rows wanted>: the file's own verdict; each of its red rows is one here
judged() {
    n=$(tr -d '\r' < "$3" | sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p')
    if [ "$2" -eq 0 ] && [ "${n:-0}" -ge "$4" ]; then ok "$1: $n rows"; return 0; fi
    tr -d '\r' < "$3" | sed -n 's/^  FAIL: //p' | head -90 > "$T/red"
    while read -r l; do bad "$1: $l"; done < "$T/red"
    bad "$1: exit $2, '$(tail -1 "$3" | tr -d '\r')' (want $4 rows)"
}
for m in "" CYRIUS_RELEASE=1 CYRIUS_DCE=1 CYRIUS_BOUNDS=1; do
    l="T (x86_64${m:+, $m})"
    if [ -n "$m" ]; then export "${m?}"; fi
    if built "$CC" "$TC" "$T/tc"; then
        trc=0; timeout 120 "$T/tc" > "$T/tc.txt" 2>&1 || trc=$?
        judged "$l" "$trc" "$T/tc.txt" "$FLOOR"
    else bad "$l: did not build: $(grep -m1 '^error' "$T/tc.err")"; fi
    unset CYRIUS_RELEASE CYRIUS_DCE CYRIUS_BOUNDS
done
for d in $(drivers here=direct driver!=main); do
    l="T ($(name "$d"))"
    leg "$d" || continue
    if ! built "$T/$d" "$TC" "$T/t.$d"; then bad "$l: did not build: $(grep -m1 '^error' "$T/t.$d.err")"; continue; fi
    if [ "$(drv "$d" runs)" = wine ]; then
        trc=0; drv_run "$d" "$T" "$T/t.$d" > "$T/tc.txt" 2>&1 || trc=$?
        judged "$l" "$trc" "$T/tc.txt" "$FLOOR"
        continue
    fi
    trc=0; drv_run "$d" "$T" "$T/t.$d" nospawn > "$T/tc.txt" 2>&1 || trc=$?
    judged "$l" "$trc" "$T/tc.txt" 50
    trc=0; drv_run "$d" "$T" "$T/t.$d" ok > "$T/kid" 2>&1 || trc=$?
    if [ "$trc" -eq 65 ] && [ ! -s "$T/kid" ]; then ok "$l: the child in range: exit 65"; else bad "$l: the child in range: exit $trc, '$(head -1 "$T/kid")' (want 65 and nothing)"; fi
    sed -n 's/^  not run: [^:]*: //p' "$T/tc.txt" > "$T/kids"
    k=0; red=0
    DRV_TIMEOUT=20
    while read -r what; do
        [ "$red" -lt 5 ] || break
        trc=0; drv_run "$d" "$T" "$T/t.$d" "$k" > "$T/kid" 2>&1 < /dev/null || trc=$?
        if [ "$trc" -ne 134 ] || [ "$(cat "$T/kid")" != "slice bounds violation" ]; then
            bad "$l: $what (child $k): exit $trc, '$(head -1 "$T/kid")' (want 134, 'slice bounds violation')"; red=$((red + 1))
        fi
        k=$((k + 1))
    done < "$T/kids"
    unset DRV_TIMEOUT
    if [ "$red" -eq 0 ] && [ "$k" -ne "$KIDS" ]; then bad "$l: $k children ran (want $KIDS)"
    elif [ "$red" -eq 0 ]; then ok "$l: $k children out of range, each exit 134 and one line"; fi
done

# --- C: every form, and what was entered
cat > "$T/c.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/slice.cyr"
struct Pt { x: i64; y: i64; }
fn ints(n): i64 {
    var a: u8[8]; var b: u16[8]; var c: u32[8]; var d: i64[8];
    var s: [u8] = &a; var t: [u16] = &b; var u: [u32] = &c; var v: [i64] = &d;
    for (var i = 0; i < n; i += 1) { s[i] = i + 1; t[i] = s[i] * 2; u[i] = t[i] + s[i]; v[i] = u[i] + t[i]; }
    s[1] += 9; s[1] -= 3; s[1] *= 2; s[1] /= 4; s[1] %= 3; s[1] |= 12; s[1] &= 14; s[1] ^= 5; s[1] <<= 2; s[1] >>= 1;
    v[2] += 9; v[2] -= 3; v[2] *= 2; v[2] /= 4; v[2] %= 7; v[2] |= 12; v[2] &= 14; v[2] ^= 5; v[2] <<= 2; v[2] >>= 1; v[2] >>>= 1;
    t[3] += u[3]; u[4] -= t[4];
    for (var i = 0; i < n; s[7] += 1) { i += 1; }
    for (var i = 0; i < n; v[7] = v[7] + 1) { i += 1; }
    return s[1] + v[2] + t[3] + u[4] + s[7] + v[7];
}
fn signed(n): i64 {
    var a: i8[4]; var b: i16[4]; var c: i32[4];
    var s: [i8] = &a; var t: [i16] = &b; var u: [i32] = &c;
    for (var i = 0; i < n; i += 1) { s[i] = i - 2; t[i] = s[i] * 3; u[i] = t[i] * 3; }
    s[0] -= 1; t[0] *= 2; u[0] /= 3;
    return 0 - s[0] - t[0] - u[0];
}
fn others(n): i64 {
    var f: f64[2]; var g: f32[2]; var h: bool[2]; var p: *i64[2]; var q: Pt[2];
    var s: [f64] = &f; var t: [f32] = &g; var u: [bool] = &h; var v: [*i64] = &p; var w: [Pt] = &q;
    var one = 41;
    s[n] = 1.5; t[n] = 2.5; u[n] = n == 1; v[n] = &one; store64(&q + 24, 7);
    var r = load64(v[n]) + load64(w[n] + 8);
    if (u[n]) { r += 1; }
    if (s[n] == 0x3FF8000000000000) { r += 1; }
    if (t[n] == 0x40200000) { r += 1; }
    return r;
}
alloc_init();
var e = ints(8) + signed(4) + others(1);
sys_exit(e);
EOF
for d in $(drivers here=direct runs!=wine); do
    l="C ($(name "$d"))"
    leg "$d" || continue
    rm -f "$T/cov"
    export CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$T/cov"
    if ! built "$T/$d" "$T/c.cyr" "$T/c.$d"; then unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE; bad "$l: did not build: $(grep -m1 '^error' "$T/c.$d.err")"; continue; fi
    unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE
    trc=0; drv_run "$d" "$T" "$T/c.$d" > "$T/c.txt" 2>&1 || trc=$?
    n=$(grep -c '_slice_idx_' "$T/cov" 2> /dev/null || true)
    e=$(grep -cE ' (ints|signed|others)$' "$T/cov" 2> /dev/null || true)
    if [ "$trc" -ne 190 ]; then bad "$l: exit $trc, '$(head -1 "$T/c.txt")' (want 190)"
    elif [ "${e:-0}" -ne 3 ]; then bad "$l: the program's own fns are not in what was entered: $(head -3 "$T/cov" | tr '\n' ' ')"
    elif [ "${n:-0}" -ne 0 ]; then bad "$l: a slice element is a call: $(grep '_slice_idx_' "$T/cov" | tr '\n' ' ')"
    else ok "$l: every form of an element, and no fn of lib/slice.cyr entered for one"; fi
done

# --- K: thousands in one fn
many() { # <accesses> <branches>
    awk -v n="$1" -v m="$2" 'BEGIN {
        print "include \"lib/slice.cyr\""; print "fn f(k): i64 {"; print "    var a: i64[8]; for (var i = 0; i < 8; i += 1) { a[i] = i + 1; }"
        print "    var s: [i64] = 0; slice_set(&s, &a, 8);"; print "    var t = 0;"
        for (i = 0; i < n; i++) {
            if (i % 2) print "    t = t + s[" i % 8 "];"; else print "    s[k + " i % 4 "] = t & 15;"
            if (j < m && i * m >= j * n) { print "    if (k == " j % 7 ") { t = t + 1; }"; j++ }
        }
        print "    return t & 127;"; print "}"; print "var e = f(3);"; print "syscall(60, e);" }'
}
many 4000 0 > "$T/K1.cyr"
many 2700 900 > "$T/K2.cyr"
for d in $(drivers here=direct runs!=wine runs!=cxvm); do
    leg "$d" || continue
    for k in "K1 96 4,000 subscripts in one fn" "K2 27 2,700 beside 900 branches"; do
        i=${k%% *}; k=${k#* }; want=${k%% *}; l="$i ($(name "$d")): ${k#* }"
        if ! built "$T/$d" "$T/$i.cyr" "$T/$i.$d"; then bad "$l: did not build: $(grep -m1 '^error' "$T/$i.$d.err")"; continue; fi
        trc=0; drv_run "$d" "$T" "$T/$i.$d" > /dev/null 2>&1 || trc=$?
        if [ "$trc" -eq "$want" ]; then ok "$l: exit $trc"; else bad "$l: exit $trc (want $want)"; fi
    done
done

# --- I: nothing there to stop the program
W='slice subscript requires include "lib/slice.cyr"'
own='fn _slice_idx_addr(s, i, w): i64 { return load64(s) + i * w; }'
refused() { # <id> <what> <type> <statement> [<a fn before it>]
    printf '%s\nfn f(p): i64 { var s: [%s] = 0; var v = 0; %s return v; }\nvar e = f(0);\nsyscall(60, e);\n' "${5:-}" "$3" "$4" > "$T/$1.cyr"
    if built "$CC" "$T/$1.cyr" "$T/$1.out"; then bad "$1 $2: BUILT"; return 0; fi
    n=$(grep -c '^error' "$T/$1.out.err" || true)
    if [ "$n" = 1 ] && grep -m1 '^error' "$T/$1.out.err" | grep -qF "$W"; then ok "$1 $2: refused once"
    else bad "$1 $2: $n error(s) (want 1): $(grep '^error' "$T/$1.out.err" | cut -c1-140 | tr '\n' '|')"; fi
}
refused I1 "a read without lib/slice.cyr" u8 'v = s[1];'
refused I2 "a signed read" i16 'v = s[1];'
refused I3 "a store" i64 's[1] = 5;'
refused I4 "an OP= store" i64 's[1] += 5;'
refused I5 "a read, the program has a _slice_idx_addr of its own" i32 'v = s[1];' "$own"
refused I6 "a store, the same" i64 's[1] = 5;' "$own"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G ($GATE_FAILS row(s) red)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G: $skips leg(s) could not run, every one that ran passed"; exit 77; fi
[ "$GATE_ROWS" -ge 30 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran (floor 30)"; exit 1; }
echo "PASS: $G ($GATE_ROWS rows)"
