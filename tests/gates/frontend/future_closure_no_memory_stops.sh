#!/bin/sh
# tests/gates/frontend/future_closure_no_memory_stops.sh — 6.8.5
#
# A FUTURE OR A CLOSURE THAT CANNOT HAVE ITS MEMORY STOPS THE PROGRAM
# (docs/development/issues/archived/2026-12-25-a-future-or-closure-made-without-memory-writes-at-address-0.md; the user's D5).
#
# THE DEFECT (every release with closures or `async fn`, every target). Calling an `async fn` and making a closure that
# captures call `alloc`, and `alloc` answers 0 when it has nothing left. The code the compiler writes there stored through the
# answer: a SIGSEGV, with nothing said; a kernel, which has address 0, wrote there and went on.
#
# THE FIX. The answer is tested where it comes back (`_nmem_test`, src/frontend/parse/expr/nomem.cyr): 0 is one line on
# stderr that names what was being made, and exit 70. A kernel image, which has neither, stops the core.
#
# ROWS. R: the filed programs as they are written, on every target this box runs, and the build says nothing of a fn it does
# not find. T: tests/tcyr/crossos/closure_no_memory_stops.tcyr, whose head says what it holds: whole on x86_64, plain, with
# CYRIUS_RELEASE=1, CYRIUS_DCE=1, CYRIUS_BOUNDS=1, CYRIUS_POISON=1 and --pie, and for PE under wine; on aarch64, riscv64 and cx its
# values, and each of its children started from here. F: the same of Futures: a plain one, one of no parameter and of eight, an
# argument with another waiting, in a generic, in a loop, a coroutine, and a Future and a closure made by one. O: a program
# with an `alloc` of its own and no include at all; for agnos too, under a tracer that shows each call. C: the coverage
# mode's record is written first. K: a kernel image stops there. U: a UEFI image, which has no stderr, builds. N: a program
# that makes neither has nothing of it, one that makes one kind has that kind's. J: the test's landing does not count against
# the 1,023 jump targets of an x86_64 fn. P: each driver writes the bodies.
# K needs the qemu-system of each machine: exit 77 without one, a FAIL under CYRIUS_REQUIRE_BOOT=1.
#
# mutant: future_untested src/frontend/parse/fn/def.cyr _async_emit_constructor "    _nmem_test(S, 0);" => "    " -> "R1 (x86_64)"
# mutant: closure_untested src/frontend/parse/expr/factor.cyr _pf_closure "        _nmem_test(S, 1);" => "        " -> "R3 (x86_64)"
# mutant: one_name_for_both src/frontend/parse/expr/factor.cyr _pf_closure "_nmem_test(S, 1);" => "_nmem_test(S, 0);" -> "R3 (x86_64)"
# mutant: branch_turned src/frontend/parse/expr/nomem.cyr _nmem_test "EJCC(S, 0x85)" => "EJCC(S, 0x84)" -> "T (x86_64)"
# mutant: answer_not_kept src/frontend/parse/expr/nomem.cyr _nmem_test "    if (_TARGET_CX == 1) { EMOVRA_R3(S); }\n" => "" -> "T (cx)"
# mutant: landing_counted src/frontend/parse/expr/nomem.cyr _nmem_test "    _jie_add(S, cp);\n" => "" -> "J2 "
# mutant: body_landings_kept src/frontend/parse/fn/def.cyr _async_emit_constructor "    S64(S + 0x19E000, 0);" => "    " -> "J1 "
# mutant: said_undefined src/frontend/parse/expr/nomem.cyr _nmem_own "{ return 1; }" => "{ return 0; }" -> "R1 (x86_64)"
# mutant: another_exit src/frontend/parse/expr/nomem.cyr _nmem_body "    EMOVI(S, 70);" => "    EMOVI(S, 1);" -> "R1 (x86_64)"
# mutant: agnos_exit_is_60 src/frontend/parse/expr/nomem.cyr _nmem_body "if (_TARGET_AGNOS == 1) { nr = 0; }" => "" -> "O (agnos)"
# mutant: kernel_goes_on src/frontend/parse/expr/nomem.cyr _nmem_body "{ EHALT(S); }" => "{ EMOVI(S, 0); }" -> "K1 "
# mutant: uefi_told src/frontend/parse/expr/nomem.cyr _nmem_body "if (_TARGET_EFI_APPLICATION == 0) { _nmem_say(S, msg); }" => "_nmem_say(S, msg);" -> "U1 "
# mutant: record_lost src/frontend/parse/expr/nomem.cyr _nmem_sys "    _sc_args_done(S, n, a);" => "    " -> "C1 "
# mutant: written_for_all src/frontend/parse/expr/nomem.cyr _nmem_tail "    if (_nmem_fc >= 0)" => "    _nmem_fn(S, 1);\n    if (_nmem_fc >= 0)" -> "N1 "
# mutant: x86_halt_falls_through src/backend/x86/emit.cyr EHALT "    EB(S, 0xF4); " => "    EB(S, 0x90); " -> "K3 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=future_closure_no_memory_stops
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
Q=
trap '[ -z "$Q" ] || kill "$Q" 2> /dev/null; _wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_MONOMORPH CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_WX
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN
unset CYRIUS_ELF64_KERNEL
export CYRIUS_ASYNC=1
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
FUT="out of memory: a Future's object"
CLO="out of memory: a closure's environment"
skips=0
# leg <driver>: 0 = it compiles and what it writes runs here
leg() {
    lrc=0; drv_leg "$1" "$T" || lrc=$?
    [ "$lrc" -ne 77 ] || { echo "  SKIP: $1: $DRV_WHY"; skips=$((skips + 1)); return 1; }
    [ "$lrc" -eq 0 ] || { bad "$1: $DRV_WHY"; return 1; }
}
name() { if [ "$1" = main ]; then echo x86_64; else drv "$1" label; fi; }
# built <compiler> <source> <out> [option]
built() {
    brc=0
    # shellcheck disable=SC2086 # one option or none
    timeout 120 "$1" ${4:-} < "$2" > "$3" 2> "$3.err" || brc=$?
    if [ "$brc" -ne 0 ] || [ ! -s "$3" ]; then return 1; fi
    chmod +x "$3"
}
# stopped <row> <driver> <program> <line> [argument [1]]: exit 70, the line on stderr and nothing else anywhere (1: the
# program sent its stderr to stdout, as a child of the corpus file does)
stopped() {
    src=0; drv_run "$2" "$T" "$3" ${5:+"$5"} > "$T/so" 2> "$T/se" < /dev/null || src=$?
    if [ "$(drv "$2" runs)" = wine ]; then tr -d '\r' < "$T/se" | grep '^out of memory' > "$T/se2" || true; else cp "$T/se" "$T/se2"; fi
    if [ "${6:-0}" -eq 1 ] && [ ! -s "$T/se2" ]; then mv "$T/so" "$T/se2"; : > "$T/so"; fi
    if [ "$src" -eq 70 ] && [ ! -s "$T/so" ] && [ "$(cat "$T/se2")" = "$4" ]; then return 0; fi
    bad "$1: exit $src, stdout '$(head -1 "$T/so")', stderr '$(head -1 "$T/se2")' (want 70, nothing, '$4')"
    return 1
}
quiet() { ! grep -q 'undefined function\|unreachable code' "$1.err"; }   # <image>: the build does not look for the two fns

# --- P: the drivers
for d in $(drivers); do
    n=$(grep -c '^_nmem_tail(S);' "src/$d.cyr" || true)
    if [ "$n" -eq 1 ]; then ok "P ($d): it writes the bodies"; else bad "P ($d): _nmem_tail is called $n times in src/$d.cyr (want 1)"; fi
done

# --- R: the filed programs
cat > "$T/R1.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/async.cyr"
fn np(): i64 { return 0; }
async fn f(a) { var z = await np(); return a; }
fn main(): i64 { alloc_init(); ALLOC_MAX = 0; var C = f(1); return C == 0; }
syscall(60, main());
EOF
cat > "$T/R2.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/async.cyr"
fn np(): i64 { return 0; }
async fn f(a) { return a; }
fn main(): i64 { alloc_init(); ALLOC_MAX = 0; var C = f(1); return C == 0; }
syscall(60, main());
EOF
cat > "$T/R3.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
fn main(): i64 { alloc_init(); var k = 3; ALLOC_MAX = 0; var g = |x| x + k; return g == 0; }
syscall(60, main());
EOF
for d in $(drivers runs!=none); do
    leg "$d" || continue
    for r in R1 R2 R3; do
        l="$r ($(name "$d"))"; want=$FUT; [ "$r" != R3 ] || want=$CLO
        if ! built "$T/$d" "$T/$r.cyr" "$T/r"; then
            if [ "$d$r" = main_cxR1 ] && grep -q 'mid-body suspend is not supported here' "$T/r.err"; then ok "$l: cx has no coroutine, and says so"; continue; fi
            bad "$l: did not build: $(grep -m1 '^error' "$T/r.err")"; continue
        fi
        quiet "$T/r" || { bad "$l: the build says $(grep -m1 'undefined function' "$T/r.err")"; continue; }
        ! stopped "$l" "$d" "$T/r" "$want" || ok "$l: exit 70, '$want'"
    done
done

# --- T: the corpus file
TC=tests/tcyr/crossos/closure_no_memory_stops.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
KIDS=$(sed -n 's/^var PLACES = \([0-9]*\);$/\1/p' "$TC")
[ "${KIDS:-0}" -ge 14 ] || { echo "FAIL: $G: ${KIDS:-no} places in $TC (floor 14)"; exit 1; }
# judged <label> <exit> <output> <rows wanted>: the file's own verdict; each of its red rows is one here
judged() {
    n=$(tr -d '\r' < "$3" | sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p')
    if [ "$2" -eq 0 ] && [ "${n:-0}" -ge "$4" ]; then ok "$1: $n rows"; return 0; fi
    tr -d '\r' < "$3" | sed -n 's/^  FAIL: //p' | head -20 > "$T/red"
    while read -r l; do bad "$1: $l"; done < "$T/red"
    bad "$1: exit $2, '$(tail -1 "$3" | tr -d '\r')' (want $4 rows)"
}
for m in "" CYRIUS_RELEASE=1 CYRIUS_DCE=1 CYRIUS_BOUNDS=1 CYRIUS_POISON=1 --pie; do
    l="T (x86_64${m:+, $m})"; opt=
    case $m in --*) opt=$m ;; ?*) export "${m?}" ;; esac
    if built "$CC" "$TC" "$T/tc" "$opt"; then
        trc=0; timeout 120 "$T/tc" > "$T/tc.txt" 2>&1 || trc=$?
        judged "$l" "$trc" "$T/tc.txt" 47
    else bad "$l: did not build: $(grep -m1 '^error' "$T/tc.err")"; fi
    unset CYRIUS_RELEASE CYRIUS_DCE CYRIUS_BOUNDS CYRIUS_POISON
done
for d in $(drivers here=direct driver!=main); do
    l="T ($(name "$d"))"
    leg "$d" || continue
    if ! built "$T/$d" "$TC" "$T/t.$d"; then bad "$l: did not build: $(grep -m1 '^error' "$T/t.$d.err")"; continue; fi
    if [ "$(drv "$d" runs)" = wine ]; then
        trc=0; drv_run "$d" "$T" "$T/t.$d" > "$T/tc.txt" 2>&1 || trc=$?
        judged "$l" "$trc" "$T/tc.txt" 47
        continue
    fi
    trc=0; drv_run "$d" "$T" "$T/t.$d" nospawn > "$T/tc.txt" 2>&1 || trc=$?
    judged "$l" "$trc" "$T/tc.txt" 15
    sed -n 's/^  not run: [^:]*: //p' "$T/tc.txt" > "$T/kids"
    k=0; red=0
    while read -r what; do
        stopped "$l: $what" "$d" "$T/t.$d" "$CLO" "$k" 1 || red=$((red + 1))
        k=$((k + 1))
    done < "$T/kids"
    if [ "$k" -ne $((KIDS + 1)) ]; then bad "$l: $k children ran (want $((KIDS + 1)))"
    elif [ "$red" -eq 0 ]; then ok "$l: $k children without memory, each exit 70 and one line"; fi
done

# --- F: Futures
cat > "$T/F.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fnptr.cyr"
include "lib/args.cyr"
include "lib/async.cyr"
fn none(dry): i64 { if (dry == 1) { ALLOC_MAX = 0; } return 0; }
fn add(a, b): i64 { return a * 100 + b; }
async fn zero() { return 5; }
async fn one(a) { return a; }
async fn eight(a, b, c, d, e, f, g, h) { return a + b * 2 + c + d + e + f + g + h * 10; }
fn plain(dry, k): i64 { none(dry); var C = one(k); return future_force(C); }
fn bare(dry, k): i64 { none(dry); return future_force(zero()) + k; }
fn full(dry, k): i64 { none(dry); return future_force(eight(1, 1, 1, 1, 1, 1, 1, k)); }
fn operand(dry, k): i64 { none(dry); return add(k, future_force(one(k + 1))); }
fn via<T>(dry, k: T): i64 { none(dry); return future_force(one(k)) + sizeof(T); }
fn of_generic(dry, k): i64 { return via<i32>(dry, k); }
fn third(dry, k): i64 {
    var t = 0;
    for (var i = 0; i < 4; i += 1) { if (i == 2) { none(dry); } t = t * 10 + future_force(one(k + i)); }
    return t;
}
#ifndef CYRIUS_TARGET_CX
async fn co(a, b) { var x = a * 2; var z = await one(b); return x * 10 + z; }
async fn makes(dry, k) { var z = await one(k); none(dry); var y = await one(z + 1); return z * 10 + y; }
async fn shuts(dry, k) { var z = await one(k); var w = z + 1; none(dry); var g = |x| x + w; return callptr(g, 10); }
fn drive(C): i64 { var v = future_force(C); while (future_pending(C) == 1) { v = future_force(C); } return v; }
fn coro(dry, k): i64 { none(dry); return drive(co(k, 7)); }
fn inside(dry, k): i64 { return drive(makes(dry, k)); }
fn closure_in(dry, k): i64 { return drive(shuts(dry, k)); }
var PLACES = 9;
#endif
#ifdef CYRIUS_TARGET_CX
var PLACES = 6;
#endif
fn place(p, dry): i64 {
    if (p == 0) { return plain(dry, 3); }
    if (p == 1) { return bare(dry, 3); }
    if (p == 2) { return full(dry, 3); }
    if (p == 3) { return operand(dry, 3); }
    if (p == 4) { return of_generic(dry, 3); }
    if (p == 5) { return third(dry, 3); }
    #ifndef CYRIUS_TARGET_CX
    if (p == 6) { return coro(dry, 3); }
    if (p == 7) { return inside(dry, 3); }
    if (p == 8) { return closure_in(dry, 3); }
    #endif
    return 0;
}
fn want(p): i64 {
    if (p == 0) { return 3; }
    if (p == 1) { return 8; }
    if (p == 2) { return 38; }
    if (p == 3) { return 304; }
    if (p == 4) { return 7; }
    if (p == 5) { return 3456; }
    if (p == 6) { return 67; }
    if (p == 7) { return 34; }
    return 14;
}
fn places_main(): i64 {
    alloc_init();
    args_init();
    if (argc() > 1) { place(atoi(argv(1)), 1); return 11; }
    for (var p = 0; p < PLACES; p += 1) { if (place(p, 0) != want(p)) { return 80 + p; } }
    return 65;
}
var r = places_main();
syscall(60, r);
EOF
futures() { # <row> <driver> <compiler> <children> [option]
    if ! built "$3" "$T/F.cyr" "$T/f" "${5:-}"; then bad "$1: did not build: $(grep -m1 '^error' "$T/f.err")"; return 0; fi
    trc=0; drv_run "$2" "$T" "$T/f" > "$T/f.txt" 2>&1 < /dev/null || trc=$?
    if [ "$trc" -eq 65 ]; then ok "$1: with memory each has its value"; else bad "$1: with memory: exit $trc (want 65; 80 and up: the place whose value is wrong)"; fi
    k=0; red=0
    while [ "$k" -lt "$4" ]; do
        w=$FUT; [ "$k" -ne 8 ] || w=$CLO
        stopped "$1: place $k" "$2" "$T/f" "$w" "$k" || red=$((red + 1))
        k=$((k + 1))
    done
    [ "$red" -ne 0 ] || ok "$1: $k children without memory, each exit 70 and one line"
}
for m in "" CYRIUS_RELEASE=1 CYRIUS_DCE=1 CYRIUS_BOUNDS=1 CYRIUS_POISON=1 --pie; do
    opt=; case $m in --*) opt=$m ;; ?*) export "${m?}" ;; esac
    futures "F (x86_64${m:+, $m})" main "$CC" 9 "$opt"
    unset CYRIUS_RELEASE CYRIUS_DCE CYRIUS_BOUNDS CYRIUS_POISON
done
for d in $(drivers here=direct driver!=main); do
    leg "$d" || continue
    n=9; [ "$(drv "$d" backend)" != cx ] || n=6
    futures "F ($(name "$d"))" "$d" "$T/$d" "$n"
done

# --- O: an alloc of the program's own, and nothing included
own='var ONE[64];
var LEFT = 1;
fn alloc(n) { if (LEFT == 0) { return 0; } LEFT = LEFT - 1; return &ONE; }
fn mk(k) { return |x| x + k; }'
printf '%s\nvar a = mk(3);\nvar b = mk(4);\nsyscall(60, 5);\n' "$own" > "$T/O.cyr"
for d in $(drivers here=direct); do
    l="O ($(name "$d"))"
    leg "$d" || continue
    if ! built "$T/$d" "$T/O.cyr" "$T/o"; then bad "$l: did not build: $(grep -m1 '^error' "$T/o.err")"; continue; fi
    ! stopped "$l" "$d" "$T/o" "$CLO" || ok "$l: the first closure has its memory, the second stops the program"
done
l="O (agnos)"
if ! built "$CC" tests/fixtures/agnos_sctrace.cyr "$T/sct"; then bad "$l: the tracer did not build: $(grep -m1 '^error' "$T/sct.err")"
elif ! CYRIUS_TARGET_AGNOS=1 built "$CC" "$T/O.cyr" "$T/o"; then bad "$l: did not build: $(grep -m1 '^error' "$T/o.err")"
else
    timeout 60 "$T/sct" "$T/o" plain > "$T/o.txt" 2>&1 || true
    got=$(sed 's/^sc 1 2 [0-9]* 39 0$/write/; s/^sc 0 70 .*/exit/; s/^exit 70 .*/70/' "$T/o.txt" | tr '\n' ' ')
    if [ "$got" = "write exit 70 " ] && grep -qa "$CLO" "$T/o"; then ok "$l: 39 bytes to fd 2, then exit 70 by agnos's own number"
    else bad "$l: the kernel was asked: $(head -4 "$T/o.txt" | tr '\n' ' ')(want write#1 of 39 bytes to 2, then exit#0 with 70)"; fi
fi

# --- C: the coverage mode
export CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$T/cov"
l="C1 the coverage mode"
if built "$CC" "$T/R3.cyr" "$T/c"; then
    if stopped "$l" main "$T/c" "$CLO"; then
        if grep -q ' main$' "$T/cov" 2> /dev/null; then ok "$l: the record is written, then the program stops"; else bad "$l: no record of what ran"; fi
    fi
else bad "$l: did not build: $(grep -m1 '^error' "$T/c.err")"; fi
unset CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE

# --- K: a kernel image. It writes A with its first closure, B, asks for the second, and would write C
said='putc(callptr(mk(60), 5));
putc(66);
mk(3);
putc(67);'
{   printf '%s\n' 'kernel;' 'fn putc(c): i64 { store32(0x09000000, c); return 0; }' "$own" "$said"
    echo 'asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; }'   # PSCI SYSTEM_OFF
} > "$T/K1.cyr"
printf '%s\n' 'kernel;' 'include "lib/sbi.cyr"' 'fn putc(c): i64 { return sbi_putc(c); }' "$own" "$said" 'sbi_shutdown();' > "$T/K2.cyr"
noboot=
boots() { # <row> <driver> <qemu> <its options> <source>
    leg "$2" || return 0
    if ! built "$T/$2" "$5" "$T/k"; then bad "$1: did not build: $(grep -m1 '^error' "$T/k.err")"; return 0; fi
    if grep -qa 'out of memory' "$T/k"; then bad "$1: the image holds a message no one can read"; return 0; fi
    command -v "$3" > /dev/null 2>&1 || { noboot="$noboot $3"; return 0; }
    : > "$T/serial"
    # shellcheck disable=SC2086 # the machine's options
    "$3" $4 -m 128M -display none -monitor none -no-reboot -serial "file:$T/serial" -kernel "$T/k" > "$T/k.txt" 2>&1 < /dev/null &
    Q=$!
    k=0
    while [ "$k" -lt 300 ] && _pid_runs "$Q"; do
        case $(tail -c 3 "$T/serial" | tr -d '\0') in *AB*|*B|*C) break ;; esac
        sleep 0.1; k=$((k + 1))
    done
    sleep 1
    out=$(tail -c 3 "$T/serial" | tr -d '\0\r\n'); up=0; ! _pid_runs "$Q" || up=1
    kill "$Q" 2> /dev/null || true; wait "$Q" 2> /dev/null || true; Q=
    case $out in
        *AB) if [ "$up" -eq 1 ]; then ok "$1: it stops where the second closure is made"; else bad "$1: it wrote AB and the machine ended"; fi ;;
        *) bad "$1: it wrote '$out' (want AB, and to stop there)" ;;
    esac
}
boots "K1 (aarch64)" main_aarch64 qemu-system-aarch64 "-M virt -cpu cortex-a72" "$T/K1.cyr"
boots "K2 (riscv64)" main_riscv64 qemu-system-riscv64 "-M virt" "$T/K2.cyr"
printf 'kernel;\n%s\nmk(3);\n' "$own" > "$T/K3.cyr"
l="K3 (x86_64)"
if ! built "$CC" "$T/K3.cyr" "$T/k"; then bad "$l: did not build: $(grep -m1 '^error' "$T/k.err")"
else
    n=$(od -An -v -tx1 "$T/k" | tr -d ' \n' | grep -c '554889e54881ec00000000faf4ebfd' || true)
    if [ "$n" -eq 1 ] && ! grep -qa 'out of memory' "$T/k"; then ok "$l: the fn it calls is cli, hlt and a jump back to the hlt"
    else bad "$l: no cli; hlt; jmp in the image, or a message in it"; fi
fi

# --- U: a UEFI application
l="U1 a UEFI image"
if CYRIUS_TARGET_EFI=1 built "$CC" "$T/O.cyr" "$T/u"; then
    if grep -qa 'out of memory' "$T/u"; then bad "$l: it holds a message no one can read"; else ok "$l: it builds, and has no message to write"; fi
else bad "$l: did not build: $(grep -m1 '^error' "$T/u.err")"; fi

# --- N: only what is made
holds() { # <row> <what> <source> <how many of a Future's> <of a closure's> [the build's setting]
    [ -z "${6:-}" ] || export "${6?}"
    export CYRIUS_SYMS="$T/syms"
    for d in $(drivers here=direct driver!=main_win); do
        l="$1 ($(name "$d")): $2"
        [ "$(drv "$d" backend)$1" != cxN4 ] || continue   # cx drops no dead code
        leg "$d" || continue
        : > "$T/syms"
        if ! built "$T/$d" "$3" "$T/n"; then bad "$l: did not build: $(grep -m1 '^error' "$T/n.err")"; continue; fi
        a=$(grep -ca "$FUT" "$T/n" || true); b=$(grep -ca "$CLO" "$T/n" || true)
        s=$(grep -c '__cyrius_no_mem_' "$T/syms" || true); [ "$(drv "$d" backend)" != cx ] || s=$(($4 + $5))
        if [ "$a.$b.$s" = "$4.$5.$(($4 + $5))" ]; then ok "$l"; else bad "$l: $a messages of a Future, $b of a closure, $s fns (want $4, $5, $(($4 + $5)))"; fi
    done
    unset CYRIUS_SYMS CYRIUS_DCE
}
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/fnptr.cyr"' 'fn main(): i64 { alloc_init(); var g = |x| x * 2; return callptr(g, 4); }' > "$T/N1.cyr"
holds N1 "a closure that captures nothing: nothing of it" "$T/N1.cyr" 0 0
holds N2 "closures alone: a closure's" "$T/R3.cyr" 0 1
holds N3 "an async fn alone: a Future's" "$T/R2.cyr" 1 0
{ sed 's/^fn main.*//' "$T/N1.cyr"; echo 'fn unused(k): i64 { return |x| x + k; }'; grep '^fn main' "$T/N1.cyr"; } > "$T/N4.cyr"
holds N4 "a closure in a fn nothing calls, CYRIUS_DCE=1: nothing of it" "$T/N4.cyr" 0 0 CYRIUS_DCE=1

# --- J: the jump targets of an x86_64 fn. J1's 1,023 are all a fn may have (a `return` would be one more); the constructor of
# its Future is written behind it, and is a fn of its own
awk 'BEGIN { print "include \"lib/alloc.cyr\"\ninclude \"lib/async.cyr\"\nvar OUT = 0;\nasync fn f(k) {\n    var t = 0;"
    for (i = 0; i < 1023; i++) print "    if (k == " i % 7 ") { t = t + 1; }"
    print "    OUT = t & 127;\n}\nfn main(): i64 { alloc_init(); future_force(f(3)); return OUT; }" }' > "$T/J1.cyr"
awk 'BEGIN { print "include \"lib/alloc.cyr\"\ninclude \"lib/fnptr.cyr\"\nfn f(k): i64 {\n    var t = 0;"
    for (i = 0; i < 1022; i++) print "    { var g = |x| x + k; t = t + callptr(g, " i % 7 "); }"
    print "    return t & 127;\n}\nfn main(): i64 { alloc_init(); return f(3); }" }' > "$T/J2.cyr"
for j in "J1 18 an async fn of 1,023 branches" "J2 116 1,022 closures in one fn"; do
    i=${j%% *}; j=${j#* }; want=${j%% *}; l="$i ${j#* }"
    if ! built "$CC" "$T/$i.cyr" "$T/j"; then bad "$l: did not build: $(grep -m1 '^error' "$T/j.err")"; continue; fi
    trc=0; timeout 60 "$T/j" > /dev/null 2>&1 || trc=$?
    if [ "$trc" -eq "$want" ]; then ok "$l: exit $trc"; else bad "$l: exit $trc (want $want)"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G ($GATE_FAILS row(s) red)"; exit 1; fi
if [ -n "$noboot" ]; then
    if [ "${CYRIUS_REQUIRE_BOOT:-0}" = 1 ]; then echo "FAIL: $G: CYRIUS_REQUIRE_BOOT=1 and no$noboot"; exit 1; fi
    echo "  SKIP: K: no$noboot, so that kernel image was built and not started"; skips=$((skips + 1))
fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G: $skips leg(s) could not run, every one that ran passed"; exit 77; fi
[ "$GATE_ROWS" -ge 80 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran (floor 80)"; exit 1; }
echo "PASS: $G ($GATE_ROWS rows)"
