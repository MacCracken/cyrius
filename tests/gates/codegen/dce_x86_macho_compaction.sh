#!/bin/sh
# dce_x86_macho_compaction.sh — 6.8.6. An x86_64 Mach-O (Intel macOS) runs what the x86_64 ELF of the same source runs,
# with CYRIUS_DCE=1 and without, and its header says what the file holds.
#
# HOW IT RUNS WITHOUT A MAC. tests/fixtures/darwin_x86_run.cyr maps the image where its header says and answers its system
# calls from Linux.
#
# ROWS
#   runs      the probe, plain and with CYRIUS_DCE=1, writes and returns what the x86_64 ELF does
#   header    the segment's filesize is the file's size, its vmsize holds that, the section fits, the entry is the first
#             instruction
#   ir3       the same probe with CYRIUS_IR=3, whose pass takes bytes out of live fns
#   pie       with --pie it runs too
#
# mutant: filesize_short src/backend/macho/emit_x86.cyr EMITMACHO_EXEC "_macho_w64(O, o, seg_filepg);     # filesize" => "_macho_w64(O, o, seg_filepg - 4096);     # filesize" -> "header"
# CHANGELOG [6.8.6]
#
# Exit 77 = no x86_64 Linux: nothing here can be run.
set -u
G=dce_x86_macho_compaction
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || { echo "SKIP: $G: it runs Intel Mach-O images under ptrace, which needs x86_64 Linux; this is $(uname -s) $(uname -m)"; exit 77; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_IR CYRIUS_MACHO CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
drv_emit main_x86_macho "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
MO="$T/main_x86_macho.emit"      # the cross, writing what the Intel Mac's compiler writes
"$CC" < tests/fixtures/darwin_x86_run.cyr > "$T/run" 2> "$T/e" && [ -s "$T/run" ] && chmod +x "$T/run" \
    || { echo "FAIL: $G: tests/fixtures/darwin_x86_run.cyr does not compile: $(grep -m1 '^error' "$T/e")"; exit 1; }

cat > "$T/p.cyr" <<'EOS'
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/simd.cyr"
include "lib/fmt.cyr"
include "lib/fnptr.cyr"
struct Rec { name; f; n; }
fn add1(x): i64 { return x + 1; }
fn times3(x): i64 { return x * 3; }
var tab: i64[3] = {11, 22, 33};
var s1 = "first";
var pf = &add1;                 # a fn's address in a global
var ps = &s1;                   # a string through a global that holds a global's address
var big[40000];
var small[64];
fn gone(x): i64 { return x + 40; }
# A dead body that stays: the decoder cannot size 0x06. It makes a run-time system call, calls a fn that went, and takes
# its address.
fn stays(n): i64 { asm { 0x06; } var r = syscall(n, 1, "dead\n", 5); gone(r); var z = &gone; return z; }
fn same<T>(x: T): T { return x; }
fn host(x): i64 { var q = same<i64>(x); return q + 1; }     # dead, and it holds the first instance
fn redef(x): i64 { return x + 100; }
fn redef(x): i64 { return x + 200; }
fn table(x): i64 {
    switch (x) {
        case 0: { var t = x * 2; t = x * 2; return 1 + t; }     # a dead store, for CYRIUS_IR=3
        case 1: { return 2; }
        case 2: { var u = 5; u = 5; return 3 + u; }
        case 3: { return 4; }
        case 4: { return 5; }
        default: { return 0 - 7; }
    }
    return 0;
}
fn put(n, fd, s, len): i64 { return syscall(n, fd, s, len); }     # the number is known at run time alone: a shared stub
fn dead_table(x): i64 {
    switch (x) {
        case 0: { return 5; }
        case 1: { return 6; }
        case 2: { return 7; }
        case 3: { return 8; }
        case 4: { return 9; }
    }
    return put(1, 1, s1, x);
}
fn num(v): i64 { fmt_int(v); put(1, 1, " ", 1); return 0; }
fn main(): i64 {
    alloc_init();
    var i = 0;
    while (i < 6) { num(table(i)); i = i + 1; }
    num(tab[0] + tab[1] + tab[2]);
    put(1, 1, s1, 5);
    put(1, 1, load64(ps), 5);
    num(fncall1(pf, 1));
    num(fncall1(&times3, 5));
    var r = Rec { "recname", &times3, 9 };
    put(1, 1, r.name, 7);
    num(fncall1(r.f, r.n));
    num(redef(1));
    num(same<i64>(5));
    store64(&big + 39992, 5);
    num(load64(&big + 39992));
    num(&big & 15);
    num(&small & 15);
    var k = 10;
    var cl = |y| y + k;
    num(callptr(cl, 5));
    num(load8("tail" + 3));
    put(1, 1, "\n", 1);
    return 3;
}
var r = main();
syscall(60, r);
EOS
WANT='1 2 8 4 5 -7 66 firstfirst2 15 recname27 201 5 5 0 0 15 108 '

size() { wc -c < "$1" | tr -d ' '; }
u() { od -An -v -tu8 -j"$2" -N8 "$1" | tr -d ' '; }     # u <file> <offset>
# The fixed header of EMITMACHO_EXEC: __TEXT's vmsize at 136 and filesize at 152, __text's address at 208 and size at 216,
# the thread state's rip at 400.
section() { u "$1" 216; }
# image <row> <out> <source> [env ...]: a Mach-O, and what the compiler said in <out>.err
image() {
    _row=$1; _out=$2; _src=$3; shift 3
    env "$@" "$MO" < "$_src" > "$_out" 2> "$_out.err" && [ "$(size "$_out")" -gt 4096 ] && return 0
    bad "$_row: no image of $(basename "$_src"): $(grep -m1 '^error' "$_out.err" || true)"; return 1
}
run() { _rc=0; timeout 60 "$T/run" "$@" || _rc=$?; return "$_rc"; }
runs() {   # runs <row> <image>: what the ELF wrote, and its exit code
    rc=0; run "$2" > "$T/o" 2> "$T/e" || rc=$?
    if [ "$rc" = 3 ] && cmp -s "$T/o" "$T/want"; then ok "$1"
    else bad "$1: exit $rc, want 3; it wrote '$(head -c 100 "$T/o" | tr -d '\0')' $(head -n 1 "$T/e")"; fi
}
header() {   # header <row> <image>
    vm=$(u "$2" 136); file=$(u "$2" 152); at=$(u "$2" 208); ip=$(u "$2" 400)
    if [ "$file" = "$(size "$2")" ] && [ "$vm" -ge "$file" ] && [ "$(section "$2")" -le $((file - 4096)) ] && [ "$at" = 4294971392 ] && [ "$ip" = "$at" ]; then
        ok "$1: filesize $file, vmsize $vm, __text $(section "$2")"
    else bad "$1: filesize $file in a file of $(size "$2"), vmsize $vm, __text $(section "$2") bytes at $at, entry $ip"; fi
}

"$CC" < "$T/p.cyr" > "$T/elf" 2> "$T/e" && [ -s "$T/elf" ] && chmod +x "$T/elf" \
    || { echo "FAIL: $G: the probe does not compile for x86_64 Linux: $(grep -m1 '^error' "$T/e")"; exit 1; }
rc=0; "$T/elf" > "$T/want" || rc=$?
[ "$rc" = 3 ] && [ "$(cat "$T/want")" = "$WANT" ] || { echo "FAIL: $G: the probe on x86_64 Linux: exit $rc, '$(cat "$T/want")'"; exit 1; }

if image runs "$T/p0" "$T/p.cyr" && image runs "$T/p1" "$T/p.cyr" CYRIUS_DCE=1; then
    runs "runs: plain" "$T/p0"
    runs "runs: CYRIUS_DCE=1" "$T/p1"
    header "header: plain" "$T/p0"
    header "header: CYRIUS_DCE=1" "$T/p1"
fi
if image ir3 "$T/i0" "$T/p.cyr" CYRIUS_IR=3 && image ir3 "$T/i1" "$T/p.cyr" CYRIUS_IR=3 CYRIUS_DCE=1; then
    runs "ir3: plain" "$T/i0"
    runs "ir3: CYRIUS_DCE=1" "$T/i1"
fi
if image pie "$T/e1" "$T/p.cyr" CYRIUS_PIE=1 CYRIUS_DCE=1; then
    runs "pie: runs" "$T/e1"
fi

echo ""
if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: $G ($GATE_ROWS rows: an x86_64 Mach-O runs what the ELF runs, and its header fits the file)"
exit 0
