#!/bin/sh
# dce_x86_macho_compaction.sh — 6.8.6. CYRIUS_DCE=1 takes the dead bodies out of an x86_64 Mach-O (Intel macOS), and
# what stays runs.
#
# WHY. This target filled its dead bodies with nops from 6.6.1 to 6.8.5 and gave a stub table as the reason. No such
# table is in the way: the image is static, and the shared stubs of a run-time system call are reached by calls that the
# pass repairs. What crashed on an Intel Mac before 6.6.1 was the data, which follows the code in this format and did
# not move with it. Since 6.8.6 it is laid out again behind the shorter code (x86/fixup.cyr _fx_relay), as in every layout.
#
# HOW IT RUNS WITHOUT A MAC. tests/fixtures/darwin_x86_run.cyr maps the image where its header says and answers its
# system calls from Linux. The same images ran on ach when this was written; the ach leg of scripts/cross-os-selfhost.sh
# builds and runs the compacted CLI there on every release.
#
# ROWS
#   shrinks   the note names the bytes that went, and `__text` is shorter by them and by 2,048 bytes of data at most: in
#             this format the section holds the code, the data and the strings, and the flag drops data too
#   runs      the probe, plain and compacted, writes and returns what the x86_64 ELF does
#   header    the segment's filesize is the file's size, its vmsize holds that, the section fits, the entry is the first
#             instruction
#   ir3       the same with CYRIUS_IR=3, whose own pass takes bytes out of live fns first
#   pie       the same with --pie, whose data and fn addresses are distances
#   cyrfmt    a shipped tool: under half its size, and it formats a file as the ELF does
#   itself    the compiler, compacted, writes itself
#
# THE PROBE must keep four things, or a row is green with the defect present (each was measured):
#   - a dead fn between the run-time syscall and the end of the code: the stubs stand behind all code, so with every
#     dead fn in front of the call its distance does not change (stub_site_left)
#   - an `#inline` generic whose first instance is made in a `case` body (`inner`). The instance is emitted there, every
#     call of it is replayed inline, so it is dead, and the flag takes it out from between the switch table and the later
#     targets (table_left)
#   - a dead store in a `case` body (`table`): CYRIUS_IR=3 takes bytes out there, between a table and its later targets
#     (table_left_ir3)
#   - it prints `&array & 15`: a program whose arrays stand on 8 instead of 16 runs on and ends well (arrays_on_8)
#
# mutant: data_stays src/backend/x86/fixup.cyr _fx_relay "if (_wx_active(S) == 0) { dbase = entry + GCP(S); }" => "" -> "runs: compacted"
# mutant: geometry_before src/backend/macho/emit_x86.cyr EMITMACHO_EXEC "    var cp = GCP(S);" => "    var cp = (_dce_code_end + 7) & (0 - 8);" -> "runs: compacted"
# mutant: filesize_short src/backend/macho/emit_x86.cyr EMITMACHO_EXEC "_macho_w64(O, o, seg_filepg);     # filesize" => "_macho_w64(O, o, seg_filepg - 4096);     # filesize" -> "header"
# mutant: stub_site_left src/common/ir.cyr wp_compact "        if (_wp_dead_xfer(S, src, tgt) == 0) {" => "        if ((load8(da - 1) != 0xE8 || tgt < src) && _wp_dead_xfer(S, src, tgt) == 0) {" -> "runs: compacted"
# mutant: strings_left src/backend/x86/fixup.cyr _fx_patch "_fx_patch_addr(coff, _fx_str_va(dbase, _gv_isz, idx), entry, kmode);" => "if (_dce_gone == 0) { _fx_patch_addr(coff, _fx_str_va(dbase, _gv_isz, idx), entry, kmode); }" -> "runs: compacted"
# mutant: fn_address_left src/backend/x86/fixup.cyr _fx_patch "_fx_patch_fn(coff, idx, entry, kmode);" => "if (_dce_gone == 0) { _fx_patch_fn(coff, idx, entry, kmode); }" -> "runs: compacted"
# mutant: arrays_on_8 src/backend/x86/fixup.cyr _fx_relay "_fx_var_layout(S, dbase, pfx)" => "_fx_var_layout(S, dbase + 8, pfx)" -> "runs: compacted"
# mutant: table_left src/common/ir.cyr wp_compact "var nrel = tg - _wp_shift(S, tg) - new_tcp;" => "var nrel = rel;" -> "runs: compacted"
# mutant: table_left_ir3 src/common/ir.cyr wp_compact "var nrel = tg - _wp_shift(S, tg) - new_tcp;" => "var nrel = rel;\n            if (_wp_post_patch == 1) { nrel = tg - _wp_shift(S, tg) - new_tcp; }" -> "ir3: compacted"
# mutant: declines_again src/backend/common/runtime.cyr _dce_compact_why "    return _wp_registry_why();" => "    if (_emit_fmt(S) == 1) { return \"it waits\"; }\n    return _wp_registry_why();" -> "shrinks"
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
#inline
fn plus3<T>(x: T): T { return x + 3; }
fn inner(x): i64 {
    switch (x) {
        case 0: { var b: i8 = 5; return plus3<i8>(b); }         # a dead instance between the table and the next cases
        case 1: { return 21; }
        case 2: { return 22; }
        case 3: { return 23; }
        case 4: { return 24; }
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
    num(inner(0) + inner(4));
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
WANT='1 2 8 4 5 -7 32 66 firstfirst2 15 recname27 201 5 5 0 0 15 108 '

size() { wc -c < "$1" | tr -d ' '; }
u() { od -An -v -tu8 -j"$2" -N8 "$1" | tr -d ' '; }     # u <file> <offset>
# The fixed header of EMITMACHO_EXEC: __TEXT's vmsize at 136 and filesize at 152, __text's address at 208 and size at 216,
# the thread state's rip at 400.
section() { u "$1" 216; }
named() { sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated (.*$/\1/p' "$1.err"; }
# image <row> <out> <source> [env ...]: a Mach-O, and what the compiler said in <out>.err
image() {
    _row=$1; _out=$2; _src=$3; shift 3
    env "$@" "$MO" < "$_src" > "$_out" 2> "$_out.err" && [ "$(size "$_out")" -gt 4096 ] && return 0
    bad "$_row: no image of $(basename "$_src"): $(grep -m1 '^error' "$_out.err" || true)"; return 1
}
run() { _rc=0; timeout 60 "$T/run" "$@" || _rc=$?; return "$_rc"; }
shorter() {   # shorter <row> <plain> <compacted>
    n=$(named "$3"); n=${n:-0}; more=$(($(section "$2") - $(section "$3") - n))
    if [ "$n" -gt 1000 ] && [ "$more" -ge -8 ] && [ "$more" -le 2048 ] && ! grep -q 'compaction declined' "$3.err"; then
        ok "$1: $n bytes of code went, and $more of data; the file is $(size "$2") -> $(size "$3")"
    else bad "$1: __text is $(section "$2") bytes plain and $(section "$3") with the flag, and the note says that $n went: $(grep -o 'compaction declined.*' "$3.err" || true)"; fi
}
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
    shorter shrinks "$T/p0" "$T/p1"
    runs "runs: plain" "$T/p0"
    runs "runs: compacted" "$T/p1"
    header "header: plain" "$T/p0"
    header "header: compacted" "$T/p1"
fi
if image ir3 "$T/i0" "$T/p.cyr" CYRIUS_IR=3 && image ir3 "$T/i1" "$T/p.cyr" CYRIUS_IR=3 CYRIUS_DCE=1; then
    shorter "ir3: shrinks" "$T/i0" "$T/i1"
    runs "ir3: plain" "$T/i0"
    runs "ir3: compacted" "$T/i1"
fi
if image pie "$T/e0" "$T/p.cyr" CYRIUS_PIE=1 && image pie "$T/e1" "$T/p.cyr" CYRIUS_PIE=1 CYRIUS_DCE=1; then
    shorter "pie: shrinks" "$T/e0" "$T/e1"
    runs "pie: plain" "$T/e0"
    runs "pie: compacted" "$T/e1"
fi

# src/common/ir.cyr with one level of its indent gone, so the tool has work on most lines
sed 's/^    \([a-z]\)/  \1/' src/common/ir.cyr > "$T/in.cyr"
if image cyrfmt "$T/f0" programs/cyrfmt.cyr && image cyrfmt "$T/f1" programs/cyrfmt.cyr CYRIUS_DCE=1; then
    "$CC" < programs/cyrfmt.cyr > "$T/fmt" 2> "$T/e" && chmod +x "$T/fmt" || bad "cyrfmt: it does not compile for x86_64 Linux: $(grep -m1 '^error' "$T/e")"
    "$T/fmt" "$T/in.cyr" > "$T/o_elf" 2>&1 || true
    rc=0; run "$T/f1" "$T/in.cyr" > "$T/o_mac" 2>&1 || rc=$?
    if [ "$rc" = 0 ] && [ $(($(size "$T/f1") * 2)) -lt "$(size "$T/f0")" ] && [ "$(size "$T/o_elf")" -gt $(($(size "$T/in.cyr") / 2)) ] && cmp -s "$T/o_elf" "$T/o_mac"; then
        ok "cyrfmt: $(size "$T/f0") -> $(size "$T/f1") bytes, and it formats src/common/ir.cyr as the ELF does"
    else bad "cyrfmt: $(size "$T/f0") bytes plain and $(size "$T/f1") with the flag (under half is wanted), exit $rc, and for $(size "$T/in.cyr") bytes it wrote $(size "$T/o_mac") where the ELF writes $(size "$T/o_elf")"; fi
fi
if image itself "$T/c0" src/main_x86_macho.cyr && image itself "$T/c1" src/main_x86_macho.cyr CYRIUS_DCE=1; then
    rc=0; CYRIUS_DCE=1 run "$T/c1" < src/main_x86_macho.cyr > "$T/c2" 2> "$T/e" || rc=$?
    if [ "$rc" = 0 ] && [ "$(size "$T/c1")" -lt "$(size "$T/c0")" ] && cmp -s "$T/c1" "$T/c2"; then
        ok "itself: the compacted compiler writes itself ($(size "$T/c0") -> $(size "$T/c1") bytes)"
    else bad "itself: $(size "$T/c0") bytes plain and $(size "$T/c1") compacted, which wrote $(size "$T/c2"), exit $rc: $(grep -v '^note' "$T/e" | head -n 1)"; fi
fi

echo ""
if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: $G ($GATE_ROWS rows: an x86_64 Mach-O loses its dead code; the probe, cyrfmt and the compiler run)"
exit 0
