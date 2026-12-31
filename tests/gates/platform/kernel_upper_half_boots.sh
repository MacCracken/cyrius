#!/bin/sh
# kernel_upper_half_boots.sh — 6.8.6. A kernel that is linked in the upper half, or has its heap there, calls its fns and
# its closures through values, on x86_64, aarch64 and riscv64.
#
# WHY. A capturing closure's value is the address of its environment, marked in bit 63, and a call through a value asks for
# the mark. In the upper half every address has that bit, so a call through `&f` read f's code as an environment, and an
# environment lost its own bit: both faulted. In a `kernel;` image the mark flips the bit, and what tells a closure is
# that bits 63 and 62 differ. No gate had booted a kernel there at all.
#
# THE PROBES. A loader of the gate's own, a `kernel;` source too, maps physical memory twice: at the architecture's upper
# half, and 64 GiB up in the lower half. It takes the map that it ran on away and enters the image at the first instruction
# of one of the two. So an address that lost its top bits is mapped nowhere: a fault, which writes `!` (nothing on x86_64)
# and ends the machine. Each image is built plain, with CYRIUS_DCE=1, with CYRIUS_PIE=1 and with both (x86_64 with
# CYRIUS_IR=3 too), for an address in the upper half and for one in the lower half (`low`), and writes one word for each row:
#   reads    @12345  a global, a string's two bytes, a local through its address, a direct call
#   fns      ABCDEFG a call through `&f`: fncall1, callptr, from a table of addresses, inside a fn, with six arguments,
#            the callee's hidden argument left as it was, a closure that captures nothing
#   upper    HIJKLM  a capturing closure whose environment is in the upper half: through a parameter, returned, from a
#            global, a struct's field and memory, and one inside another
#   lower    NOPQRS  the same with the environment in the lower half
#   top      TU      a closure called at top level, and a method through a `dyn`
#   copied   VW      6.8.7, x86_64 without --pie: a fn's code, copied to another page and called there, reads and writes the
#            kernel's globals. A kernel starts its second core so; a program's code names a global by its distance
#            ([rip+disp32]), a kernel's by its address (x86/emit.cyr `_ev_rip`)
#   program  what is no kernel keeps the set bit: an ELF, --pie, `object;`, `shared;`, a PE (a Windows program or a UEFI
#            application with a `kernel;` line too: both are loaded in the lower half), an aarch64 and a riscv64 program
# Exit 77 when one of the three emulators is missing, by name; a FAIL under CYRIUS_REQUIRE_BOOT=1.
#
# MUTATION (programs/dev/mutate.cyr runs these):
# mutant: x86_old_mark src/backend/x86/emit.cyr ECLTAG "if (_cl_flip(S) == 1) { mark = 0xF8; }" => "" -> "upper: x86_64"
# mutant: x86_bit_cleared src/backend/x86/emit.cyr ECLENV "E3(S, 0xF8D148);" => "E3(S, 0xE8D148);" -> "upper: x86_64"
# mutant: x86_bit_63_alone src/backend/x86/emit.cyr ECLNORM "if (_cl_flip(S) == 1) { return _ecl_norm_flip(S); }" => "" -> "fns: x86_64"
# mutant: x86_environment_cut src/backend/x86/emit.cyr _ecl_norm_flip "E3(S, 0xFAD149);" => "E3(S, 0xEAD149);" -> "fns: x86_64"
# mutant: x86_kernel_global_by_distance src/backend/x86/emit.cyr _ev_rip "    return 0;\n" => "    return 1;\n" -> "copied: x86_64"
# mutant: a64_old_mark src/backend/aarch64/emit.cyr ECLTAG "EW(S, 0xD2410000);" => "EW(S, 0xB2410000);" -> "upper: aarch64"
# mutant: a64_bit_cleared src/backend/aarch64/emit.cyr ECLENV "EW(S, 0x9340F800);" => "EW(S, 0x9240F800);" -> "upper: aarch64"
# mutant: a64_bit_63_alone src/backend/aarch64/emit.cyr ECLNORM "EW(S, 0x54000040);" => "EW(S, 0xB6F80040);" -> "fns: aarch64"
# mutant: rv_old_mark src/backend/riscv64/emit.cyr ECLTAG "EW(S, 0x00554533);" => "EW(S, 0x00556533);" -> "upper: riscv64"
# mutant: rv_bit_cleared src/backend/riscv64/emit.cyr ECLENV "EW(S, 0x40155513);" => "EW(S, 0x00155513);" -> "upper: riscv64"
# mutant: rv_bit_63_alone src/backend/riscv64/emit.cyr ECLNORM "EW(S, 0x00A28463);" => "EW(S, 0x00055463);" -> "fns: riscv64"
# mutant: programs_flip_too src/backend/common/runtime.cyr _cl_flip "if (L64(S + 0x18FCA0) != 1) { return 0; }" => "" -> "program: x86_64"
# mutant: pe_flips src/backend/common/runtime.cyr _cl_flip "    if (_emit_fmt(S) != 0) { return 0; }\n" => "" -> "program: x86_64 PE, kernel;"
# mutant: a64_addresses_cut src/backend/aarch64/fixup.cyr _a64_adr0 "(v >> 48) == 0xFFFF" => "(v >> 48) == 0xFFFE" -> "reads: aarch64"
# CHANGELOG [6.8.6]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=kernel_upper_half_boots
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_ELF64_KERNEL CYRIUS_DCE CYRIUS_PIE CYRIUS_WX CYRIUS_IR
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON CYRIUS_FAE
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
drv_cc main_aarch64 "$T" && drv_cc main_riscv64 "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }

# What the three images share. `heap` is where the next environment goes.
cat > "$T/body" <<'EOK'
include "lib/fnptr.cyr"
var heap = 0;
fn alloc(n): i64 { var p = heap; heap = heap + ((n + 15) & (0 - 16)); return p; }
struct Box { tag; fun; }
struct Dog { v; }
trait Speak { fn say(self): i64; }
impl Speak for Dog { fn say(self): i64 { return self.v + 1; } }
var kept = 0;
var word = 0;
var g1 = 49;
fn dead(x): i64 { var k = |y| y * x; return fncall1(k, 3) + 1000; }
fn f(x): i64 { return x + 1; }
fn g(x): i64 { return x + 2; }
fn six(a, b, c, d, e, h): i64 { return a + b + c + d + e + h; }
fn second(x, env): i64 { return env; }
fn thru(k, x): i64 { return fncall1(k, x); }
fn thru_ptr(k, x): i64 { return callptr(k, x); }
fn adder(n): i64 { return |x| x + n; }
fn local(v): i64 { var a = v; var p = &a; return load64(p); }
# One letter for each way, `c` the first.
fn closures(c): i64 {
    var n = c - 10;
    var k = |x| x + n;
    putc(thru(k, 10));
    putc(thru_ptr(adder(c), 1));
    kept = adder(c);
    putc(fncall1(kept, 2));
    var b = Box { 1, adder(c) };
    putc(fncall1(b.fun, 3));
    store64(&word, adder(c));
    putc(callptr(load64(&word), 4));
    var o = |x| fncall1(k, x) + 5;
    putc(thru(o, 10));
    putc(32);
    return 0;
}
start();
putc(64);
putc(g1);
var s = "\x32\x33";
putc(load8(s));
putc(load8(s + 1));
putc(local(52));
putc(f(52));
putc(32);
var p = &f;
putc(fncall1(p, 64));
putc(callptr(&g, 64));
var tab: i64[2];
tab[0] = &g;
tab[1] = &f;
putc(fncall1(tab[1], 66));
putc(thru(&g, 66));
putc(fncall6(&six, 10, 20, 30, 4, 4, 1));
p = &second;
putc(70 + (callptr(p, 1) != p));
var plain = |x| x + 3;
putc(fncall1(plain, 68));
putc(32);
heap = HIGH_HEAP;
closures(72);
heap = LOW_HEAP;
closures(78);
putc(fncall1(adder(80), 4));
var dog = Dog { 84 };
var sp: dyn Speak = &dog;
putc(sp.say());
EOK
# The copy: nothing of it is called where it was compiled.
cat > "$T/apart" <<'EOK'
fn apart(x): i64 { word = g1 + x; return word + 1; }
var there = HIGH_HEAP + 0x10000;
var j = 0;
while (j < 32) { store64(there + j * 8, load64(&apart + j * 8)); j = j + 1; }
var w = callptr(there, 37);
putc(32);
putc(word);
putc(w);
EOK

# ---- x86_64: physical 0 - 64 MiB at 0xFFFFFFFF80000000 and at 64 GiB, the image at 16 MiB, its heap at 32 MiB ----
cat > "$T/x86_64.head" <<'EOK'
kernel;
fn putc(c): i64 { asm { 0x89; 0xF8; 0xBA; 0xF8; 0x03; 0x00; 0x00; 0xEE; } return 0; }   # mov eax, edi; mov edx, 0x3F8; out dx, al
fn power_off(): i64 { asm { 0xB0; 0x10; 0xE6; 0xF4; 0xFA; 0xF4; 0xEB; 0xFE; } return 0; }   # out 0xF4, 0x10: QEMU exits 33
fn start(): i64 { return 0; }
EOK
cat > "$T/x86_64.load" <<'EOK'
kernel;
# multiboot1 enters in 32-bit protected mode: switch to long mode before any compiled code runs.
asm {
    0xFA;                                     # cli
    0xBC; 0x00; 0x00; 0x09; 0x00;             # mov esp, 0x90000
    0xBF; 0x00; 0x00; 0x07; 0x00;             # mov edi, 0x70000
    0xB9; 0x00; 0x14; 0x00; 0x00;             # mov ecx, 0x1400
    0x31; 0xC0;                               # xor eax, eax
    0xFC;                                     # cld
    0xF3; 0xAB;                               # rep stosd   (zero 0x70000..0x75000)
    0xC7; 0x05; 0x00; 0x00; 0x07; 0x00; 0x03; 0x10; 0x07; 0x00;   # PML4[0] = 0x71003
    0xC7; 0x05; 0x00; 0x10; 0x07; 0x00; 0x03; 0x20; 0x07; 0x00;   # PDPT[0] = 0x72003
    0xC7; 0x05; 0x00; 0x20; 0x07; 0x00; 0x83; 0x00; 0x00; 0x00;   # PD[0] = 0x000083 (2 MB page)
    0xC7; 0x05; 0x0C; 0x30; 0x07; 0x00; 0x00; 0x9A; 0x20; 0x00;   # GDT[1] = 64-bit code
    0xC7; 0x05; 0x14; 0x30; 0x07; 0x00; 0x00; 0x92; 0x00; 0x00;   # GDT[2] = data
    0x66; 0xC7; 0x05; 0x00; 0x31; 0x07; 0x00; 0x17; 0x00;         # GDTR.limit = 23
    0xC7; 0x05; 0x02; 0x31; 0x07; 0x00; 0x00; 0x30; 0x07; 0x00;   # GDTR.base = 0x73000
    0x0F; 0x01; 0x15; 0x00; 0x31; 0x07; 0x00;                     # lgdt [0x73100]
    0xB8; 0x00; 0x00; 0x07; 0x00;             # mov eax, 0x70000
    0x0F; 0x22; 0xD8;                         # mov cr3, eax
    0x0F; 0x20; 0xE0;                         # mov eax, cr4
    0x83; 0xC8; 0x20;                         # or eax, 0x20 (PAE)
    0x0F; 0x22; 0xE0;                         # mov cr4, eax
    0xB9; 0x80; 0x00; 0x00; 0xC0;             # mov ecx, 0xC0000080 (EFER)
    0x0F; 0x32;                               # rdmsr
    0x0D; 0x00; 0x01; 0x00; 0x00;             # or eax, 0x100 (LME)
    0x0F; 0x30;                               # wrmsr
    0x0F; 0x20; 0xC0;                         # mov eax, cr0
    0x0D; 0x01; 0x00; 0x00; 0x80;             # or eax, 0x80000001 (PG | PE)
    0x0F; 0x22; 0xC0;                         # mov cr0, eax
    0xE8; 0x00; 0x00; 0x00; 0x00;             # call next
    0x5B;                                     # next: pop ebx
    0x83; 0xC3; 0x08;                         # add ebx, 8 (-> the 64-bit code below)
    0x6A; 0x08;                               # push 0x08 (the 64-bit code selector)
    0x53;                                     # push ebx
    0xCB;                                     # retf
    0x48; 0xBC; 0x00; 0x00; 0x09; 0x00; 0x00; 0x00; 0x00; 0x00;   # mov rsp, 0x90000
    0x48; 0x89; 0xE5;                         # mov rbp, rsp
}
# enter(entry, what the upper half adds to an address, the first entry of the lower half's table, the stack)
#naked
fn enter(e, up, first, sp): i64 { asm {
    0x48; 0x8D; 0x05; 0x05; 0x00; 0x00; 0x00;   # lea rax, [rip + 5]
    0x48; 0x01; 0xF0;                           # add rax, rsi
    0xFF; 0xE0;                                 # jmp rax         (the next instruction, in the upper half)
    0x90;
    0x48; 0xC7; 0x02; 0x00; 0x00; 0x00; 0x00;   # mov qword [rdx], 0
    0x0F; 0x20; 0xD8;                           # mov rax, cr3
    0x0F; 0x22; 0xD8;                           # mov cr3, rax
    0x48; 0x89; 0xCC;                           # mov rsp, rcx
    0x48; 0x89; 0xCD;                           # mov rbp, rcx
    0xFF; 0xE7;                                 # jmp rdi
} }
var i = 0;
while (i < 32) { store64(0x72000 + i * 8, i * 0x200000 + 0x83); i = i + 1; }
store64(0x71000 + 64 * 8, 0x72003);
store64(0x70000 + 511 * 8, 0x74003);
store64(0x74000 + 510 * 8, 0x72003);
enter(BASE + 0xA8, 0xFFFFFFFF80000000, 0xFFFFFFFF80071000, 0xFFFFFFFF80090000);
EOK

# ---- aarch64: physical 0 - 2 GiB at 0xFFFF000000000000, the second GiB at 65 GiB too; the image 48 MiB into it ----
cat > "$T/aarch64.head" <<'EOK'
kernel;
fn putc(c): i64 { store32(0xFFFF000009000000, c); return 0; }
fn power_off(): i64 { asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; } return 0; }   # PSCI SYSTEM_OFF
fn start(): i64 { return 0; }
EOK
cat > "$T/aarch64.load" <<'EOK'
kernel;
#naked
fn vectors(v): i64 { asm {
    0x00; 0xC0; 0x18; 0xD5;   # msr vbar_el1, x0
    0xDF; 0x3F; 0x03; 0xD5;   # isb
    0xC0; 0x03; 0x5F; 0xD6;   # ret
} }
# enter(lower table that maps this code, upper table, TCR, MAIR, entry, lower table without this code)
#naked
fn enter(lo, up, tcr, mair, e, last): i64 { asm {
    0x03; 0xA2; 0x18; 0xD5;   # msr mair_el1, x3
    0x42; 0x20; 0x18; 0xD5;   # msr tcr_el1, x2
    0x00; 0x20; 0x18; 0xD5;   # msr ttbr0_el1, x0
    0x21; 0x20; 0x18; 0xD5;   # msr ttbr1_el1, x1
    0xDF; 0x3F; 0x03; 0xD5;   # isb
    0x06; 0x10; 0x38; 0xD5;   # mrs x6, sctlr_el1
    0xC6; 0x00; 0x40; 0xB2;   # orr x6, x6, #1
    0x06; 0x10; 0x18; 0xD5;   # msr sctlr_el1, x6
    0xDF; 0x3F; 0x03; 0xD5;   # isb
    0x87; 0x00; 0x00; 0x10;   # adr x7, .+16
    0xE7; 0xFF; 0xFF; 0xF2;   # movk x7, #0xffff, lsl #48
    0xE0; 0x00; 0x1F; 0xD6;   # br x7           (the instruction after the next, in the upper half)
    0x1F; 0x20; 0x03; 0xD5;   # nop
    0x05; 0x20; 0x18; 0xD5;   # msr ttbr0_el1, x5
    0xDF; 0x3F; 0x03; 0xD5;   # isb
    0x1F; 0x87; 0x08; 0xD5;   # tlbi vmalle1
    0x9F; 0x3F; 0x03; 0xD5;   # dsb sy
    0xDF; 0x3F; 0x03; 0xD5;   # isb
    0x80; 0x00; 0x1F; 0xD6;   # br x4
} }
var a = 0x42010000;
while (a < 0x42017000) { store64(a, 0); a = a + 8; }
var ram = 0x40000701;                    # a 1 GiB block of memory; 0x405 is one of devices
store64(0x42010000, 0x42011003); store64(0x42011000 + 8, ram);
store64(0x42012000, 0x42013003); store64(0x42013000, 0x405); store64(0x42013000 + 8, ram);
store64(0x42014000, 0x42015003); store64(0x42015000 + 65 * 8, ram);
# A fault: `!`, and the machine is off. movz x9, #0x900, lsl #16; movk x9, #0xffff, lsl #48; mov w8, #33; str w8, [x9];
# mov x0, #8; movk x0, #0x8400, lsl #16; hvc #0
var v: i64[4] = {0xF2FFFFE9D2A12009, 0xB900012852800428, 0xF2B08000D2800100, 0xD4000002};
var i = 0;
while (i < 4) { store64(0x42016200 + i * 8, v[i]); i = i + 1; }
vectors(0xFFFF000042016000);
enter(0x42010000, 0x42012000, 0x5B5103510, 0xFF, BASE + 0x78, 0x42014000);
EOK

# ---- riscv64 (Sv39): physical 2 - 3 GiB at 0xFFFFFFFF80000000 and at 64 GiB, the image 66 MiB into it ----
cat > "$T/riscv64.head" <<'EOK'
kernel;
include "lib/sbi.cyr"
fn putc(c): i64 { sbi_putc(c); return 0; }
fn power_off(): i64 { sbi_shutdown(); return 0; }
#naked
fn set_stvec(v): i64 { asm { 0x73; 0x10; 0x55; 0x10; ret; } }   # csrw stvec, a0
#naked
fn trap(): i64 { asm {
    0x13; 0x05; 0x10; 0x02;   # li a0, 33
    0x93; 0x08; 0x10; 0x00;   # li a7, 1        (the old console call)
    0x73; 0x00; 0x00; 0x00;   # ecall
    0x93; 0x08; 0x80; 0x00;   # li a7, 8        (the old shutdown call)
    0x73; 0x00; 0x00; 0x00;   # ecall
} }
fn start(): i64 { set_stvec(&trap); return 0; }
EOK
cat > "$T/riscv64.load" <<'EOK'
kernel;
# enter(satp, the table's address in the upper half, entry, what the upper half adds to an address)
#naked
fn enter(satp, table, e, up): i64 { asm {
    0x73; 0x00; 0x00; 0x12;   # sfence.vma
    0x73; 0x10; 0x05; 0x18;   # csrw satp, a0
    0x73; 0x00; 0x00; 0x12;   # sfence.vma
    0x97; 0x02; 0x00; 0x00;   # auipc t0, 0
    0xB3; 0x82; 0xD2; 0x00;   # add t0, t0, a3
    0x67; 0x80; 0xC2; 0x00;   # jr 12(t0)       (the next instruction, in the upper half)
    0x23; 0xB8; 0x05; 0x00;   # sd zero, 16(a1)
    0x73; 0x00; 0x00; 0x12;   # sfence.vma
    0x93; 0x02; 0x06; 0x00;   # mv t0, a2
    0x13; 0x05; 0x00; 0x00;   # li a0, 0
    0x93; 0x05; 0x00; 0x00;   # li a1, 0
    0x67; 0x80; 0x02; 0x00;   # jr t0
} }
var a = 0x83000000;
while (a < 0x83001000) { store64(a, 0); a = a + 8; }
var ram = (0x80000 << 10) | 0xCF;        # a 1 GiB page: read, write, execute
store64(0x83000000 + 2 * 8, ram);
store64(0x83000000 + 64 * 8, ram);
store64(0x83000000 + 510 * 8, ram);
enter((8 << 60) | 0x83000, 0xFFFFFFFF83000000, BASE, 0xFFFFFFFF00000000);
EOK

# built <row> <out> <compiler> <source> [<variable>=<value>]..: rc 1, a red row, when nothing is written
built() {
    _r=$1; _o=$2; _c=$3; _s=$4; shift 4; _rc=0
    env "$@" "$_c" < "$_s" > "$_o" 2> "$T/e" || _rc=$?
    [ "$_rc" = 0 ] && [ -s "$_o" ] && return 0
    bad "$_r does not build, rc $_rc: $(grep -m1 '^error' "$T/e" || true)"; return 1
}
# judge <row> <the wanted word> <the word it wrote> <all it wrote>
judge() {
    if [ "$2" = "$3" ]; then ok "$1 wrote $2"; else bad "$1 wanted '$2', and the image wrote '$4'"; fi
}
MISSING=
# arch <name> <emulator> <compiler> <physical address of the image> <upper base> <lower base> <upper heap> <lower heap> <qemu's exit code>
arch() {
    n=$1; q=$2; c=$3; at=$4; up=$5; low=$6; uh=$7; lh=$8; want=$9
    for h in up low; do
        eval "b=\$$h"
        for w in plain apart; do
            { cat "$T/$n.head" "$T/body"; [ $w = plain ] || cat "$T/apart"; echo 'power_off();'; } \
                | sed "s/HIGH_HEAP/$uh/; s/LOW_HEAP/$lh/" > "$T/$n.$w.cyr"
        done
        sed "s/^\(enter(.*\)BASE/\1$b/" "$T/$n.load" > "$T/$n.$h.cyr"
        built "loader: $n $h:" "$T/$n.$h" "$c" "$T/$n.$h.cyr" || return 0
        for m in "CYRIUS_PIE=0 CYRIUS_DCE=0" "CYRIUS_PIE=0 CYRIUS_DCE=1" "CYRIUS_PIE=1 CYRIUS_DCE=0" "CYRIUS_PIE=1 CYRIUS_DCE=1" $MORE; do
            r="$n $h ($m):"; w=plain
            case $n:$m in x86_64:*PIE=1*) ;; x86_64:*) w=apart ;; esac
            # riscv64 alone has a flat image (CYRIUS_KERNEL_FLAT). The other two are ELF files loaded raw, whose section
            # names lie over the first zero globals: the program writes each zero global before it reads it.
            # shellcheck disable=SC2086 # $m is two assignments
            built "image: $r" "$T/k" "$c" "$T/$n.$w.cyr" $m CYRIUS_KERNEL_BASE="$b" CYRIUS_ELF64_KERNEL=1 CYRIUS_KERNEL_FLAT=1 || continue
            case $m in *DCE=1) grep 'bytes of dead code eliminated' "$T/e" > /dev/null || bad "image: $r no dead code went" ;; esac
            command -v "$q" > /dev/null 2>&1 || continue
            : > "$T/serial"; rc=0
            # shellcheck disable=SC2086 # $QARGS is a list
            timeout 20 "$q" $QARGS -m 128M -display none -monitor none -no-reboot -serial "file:$T/serial" -kernel "$T/$n.$h" \
                -device "loader,file=$T/k,addr=$at,force-raw=on" > "$T/o" 2>&1 < /dev/null || rc=$?
            if grep 'Unable to find the RISC-V BIOS' "$T/o" > /dev/null; then q="$q's firmware"; break 2; fi
            out=$(tr -d '\r' < "$T/serial" | sed -n 's/^.*@/@/p' | tail -n 1)
            # shellcheck disable=SC2086 # the words
            set -- $out
            judge "reads: $r" "@12345" "${1:-}" "$out"
            judge "fns: $r" ABCDEFG "${2:-}" "$out"
            judge "upper: $r" HIJKLM "${3:-}" "$out"
            judge "lower: $r" NOPQRS "${4:-}" "$out"
            judge "top: $r" "TU, exit $want" "${5:-}, exit $rc" "$out"
            [ $w = plain ] || judge "copied: $r" VW "${6:-}" "$out"
        done
    done
    command -v "$q" > /dev/null 2>&1 || MISSING="$MISSING${MISSING:+, }$q"
}
MORE=CYRIUS_IR=3                         # the x86 backend's passes over its own bytes
QARGS="-accel tcg -device isa-debug-exit,iobase=0xf4,iosize=0x04"
arch x86_64 qemu-system-x86_64 "$CC" 0x1000000 0xFFFFFFFF81000000 0x1001000000 0xFFFFFFFF82000000 0x1002100000 33
MORE=
QARGS="-M virt -cpu cortex-a72"
arch aarch64 qemu-system-aarch64 "$T/main_aarch64" 0x43000000 0xFFFF000043000000 0x1043000000 0xFFFF000044000000 0x1044100000 0
QARGS="-M virt"
arch riscv64 qemu-system-riscv64 "$T/main_riscv64" 0x84200000 0xFFFFFFFF84200000 0x1004200000 0xFFFFFFFF86000000 0x1006100000 0

# ---- what is no kernel ----
# Built and read, never run. Its alloc is its own: lib/alloc.cyr asks Windows for the memory of a PE, and UEFI has no such call.
cat > "$T/p.cyr" <<'EOK'
fn alloc(n): i64 { return 4096; }
include "lib/fnptr.cyr"
fn adder(n): i64 { return |x| x + n; }
fn both(p): i64 { return fncall1(adder(40), 2) + fncall1(p, 1); }
EOK
# bytes <row> <compiler> <the set bit, its test> <the flipped bit, its test> [<variable>=<value>]..: the first line of p.cyr is $HEAD
bytes() {
    r=$1; c=$2; yes=$3; no=$4; shift 4
    { echo "$HEAD"; cat "$T/p.cyr"; } > "$T/u.cyr"
    built "program: $r" "$T/u" "$c" "$T/u.cyr" "$@" || return 0
    od -An -v -tx1 "$T/u" | tr -d ' \n' > "$T/hex"
    miss=; for w in $yes; do grep "$w" "$T/hex" > /dev/null || miss="$miss $w is not there;"; done
    for w in $no; do grep "$w" "$T/hex" > /dev/null && miss="$miss $w is there;"; done
    if [ -z "$miss" ]; then ok "program: $r the closure's bit is set, and asked for alone"; else bad "program: $r$miss"; fi
}
HEAD='#'
X_SET="480fbae83f 480fbaf[0-7]3f 490fbaf23f"; X_FLIP="480fbaf83f 48d1e048d1f8 49d1e249d1fa"
bytes "x86_64 ELF:" "$CC" "$X_SET" "$X_FLIP"
bytes "x86_64 --pie:" "$CC" "$X_SET" "$X_FLIP" CYRIUS_PIE=1
bytes "x86_64 PE:" "$CC" "$X_SET" "$X_FLIP" CYRIUS_TARGET_WIN=1
bytes "aarch64 ELF:" "$T/main_aarch64" "000041b2 00f84092 09f840924000f8b6" "000041d2 00f84093 09f84093"
bytes "riscv64 ELF:" "$T/main_riscv64" "33655500 1315150013551500 63580500" "33455500 1315150013551540 93d21240"
for w in object shared; do HEAD="$w;"; bytes "x86_64 $w;:" "$CC" "$X_SET" "$X_FLIP"; done
HEAD='kernel;'
bytes "x86_64 PE, kernel;:" "$CC" "$X_SET" "$X_FLIP" CYRIUS_TARGET_WIN=1
bytes "x86_64 UEFI, kernel;:" "$CC" "$X_SET" "$X_FLIP" CYRIUS_TARGET_EFI=1

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$MISSING" ]; then
    [ "${CYRIUS_REQUIRE_BOOT:-0}" != 1 ] || { echo "FAIL: $G: no $MISSING, and CYRIUS_REQUIRE_BOOT=1"; exit 1; }
    echo "SKIP: $G: no $MISSING: those images were built and NOT booted; the $GATE_ROWS other rows are green (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS: $G: $GATE_ROWS rows: in a kernel in either half, with its heap in either half, a call through a fn's address runs the fn and a call through a closure runs the closure, and a program keeps its bytes"
exit 0
