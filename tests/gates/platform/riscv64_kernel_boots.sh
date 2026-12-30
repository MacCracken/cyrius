#!/bin/sh
# riscv64_kernel_boots.sh — 6.8.4. A riscv64 kernel image boots under firmware: as an ELF, as the image alone, and from a
# loader that leaves the machine as U-Boot may. What it asks the firmware for, a trap and a `syscall` work in it.
#
# WHY. x86_64 and aarch64 had an image that boots and riscv64 none. What breaks here breaks nowhere else: QEMU and
# U-Boot jump to the first byte loaded, not to an ELF's e_entry; the image alone has no loader that clears .bss; and
# the registers are what the firmware left (tp an address of its own, stvec the image's start, the FPU perhaps off).
#
# THE PROBES. `qemu-system-riscv64 -M virt` with its own OpenSBI. Each program writes through lib/sbi.cyr and powers the
# machine off, so QEMU exits 0. The programs of rows S2 to S6 and T2 must stop instead: QEMU still runs, seconds after
# the last word the program may write, and nothing was written behind it.
#   H1  the 64-byte header, field by field                   H2  the ELF's segment is that file, byte for byte
#   H3  CYRIUS_KERNEL_BASE moves p_paddr and e_entry, and no byte of the image
#   E1  the ELF: a string, a global's value, a static array's element, an initializer that calls, .bss 0, the device
#       tree's magic, the hart
#   E2  the image alone writes the same                      E3  with CYRIUS_DCE=1 too, without its dead fns:
#       they stand in front of the entry, so all it starts with has moved
#   I1  the firmware's two values are there when lib/sbi.cyr is included below the first statement
#   L1  a first program leaves junk after the image, in tp and in a0 / a1, turns the FPU off and jumps to the image at
#       0x84200000, an address it was not linked for: it has the two values, tp 0, .bss 0 and a float result
#   M1  four harts: the image runs once, on the hart the firmware picked (its banner has the number, and it differs from
#       run to run); then on a hart that is never 0, which the firmware starts at the image's address
#   C1  text goes out by the debug console extension, and by the old console call when that extension is taken as
#       missing; a call the firmware does not have answers -2
#   R1  sbi_reboot starts the machine again: the image finds what its first run left in memory
#   T1  a #naked handler in stvec takes an illegal instruction, an ebreak and a load fault, and `asm { sret; }` goes on
#       behind each
#   T2  a trap with no handler stops the image: its first line is there once, not again and again
#   S1  a syscall is a trap, cause 3, with the number in a7 and the arguments in a0 - a5; a handler answers it and the
#       program reads the answer: x86_64's 1 by a literal and in a variable, 231, which nothing translates, and 1000 + 231
#       (the user's D2, 6.8.4)
#   S2  without a handler the image stops at the call
#   S3  syscall(60, ..) stops the core and traps nowhere     S4  the number in a variable   S5  the program's end
#   S6  `panic` writes its message by system calls and then stops the core: a handler shows the message; with none the
#       core stops at the first write, and nothing is seen
#   U1  loads and stores at odd addresses and over a page are right, and trap nowhere. It has no mutant: QEMU traps no
#       plain odd access, so no change of ours can turn it red there. It says what a program gets on such a core. No copy
#       or compare of lib/string.cyr makes such an access on riscv64 (mem_chunks_bare_metal_aarch64.sh, whose machine
#       faults on one, runs the same arms)
# Exit 77 without qemu-system-riscv64 or its firmware (package qemu-system-riscv), a FAIL under CYRIUS_REQUIRE_BOOT=1; the
# H rows need neither and run first.
#
# MUTATION (programs/dev/mutate.cyr runs these):
# mutant: no_magic src/backend/riscv64/fixup.cyr EMITELF_KERNEL "    store32(O + 56, 0x05435352);" => "    store32(O + 56, 0x05435353);" -> "H1"
# mutant: size_is_file src/backend/riscv64/fixup.cyr EMITELF_KERNEL "    S64(O + 16, msz);" => "    S64(O + 16, isz);" -> "H1"
# mutant: segment_cut src/backend/riscv64/fixup.cyr EMITELF_KERNEL "    _rv_phdr(O, 64, 7, at, base, isz, msz);\n" => "    _rv_phdr(O, 64, 7, at, base, isz - 8, msz);\n" -> "H2"
# mutant: base_unread src/main_riscv64.cyr - "    if (_kb != 0) { S64(S + 0x18FCE8, _kb); }\n" => "" -> "H3"
# mutant: elf_header_loaded src/backend/riscv64/fixup.cyr EMITELF_KERNEL "    _rv_phdr(O, 64, 7, at, base, isz, msz);\n" => "    _rv_phdr(O, 64, 7, 0, base - at, at + isz, at + msz);\n" -> "E1"
# mutant: tree_dropped src/backend/riscv64/fixup.cyr FIXUP "        _rv_k_park(S, _rv_k_regs + 8, \"_sbi_a1\", 7);\n" => "" -> "E1"
# mutant: hart_dropped src/backend/riscv64/fixup.cyr FIXUP "        _rv_k_park(S, _rv_k_regs, \"_sbi_a0\", 7);\n" => "" -> "E1"
# mutant: flat_behind_a_gap src/backend/riscv64/fixup.cyr EMITELF_KERNEL "    if (_rv_k_flat == 1) { at = 0; }\n" => "" -> "E2"
# mutant: swept_data_not_laid_out src/backend/riscv64/fixup.cyr FIXUP "        totvar = _rv_layout(S, data);\n    }\n" => "    }\n" -> "E3"
# mutant: entry_addresses_left src/backend/riscv64/fixup.cyr _backend_code_moved "_rv_k_la = _rv_k_la - _dcw_shift(_rv_k_la);" => "" -> "E3"
# mutant: registers_named_too_early src/backend/riscv64/emit.cyr EKERNEL_START "    _rv_k_regs = GCP(S);\n" => "    if (_find_gvar_by_name(S, \"_sbi_a0\", 7) >= 0) { _rv_k_regs = GCP(S); }\n" -> "I1"
# mutant: bss_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x0002B023);   # sd zero, 0(t0)\n" => "    EW(S, 0x00000013);   # nop\n" -> "L1"
# mutant: tp_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x00000213);   # li tp, 0\n" => "" -> "L1"
# mutant: fpu_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x1002A073);   # csrs sstatus, t0\n" => "" -> "L1"
# mutant: hart_is_0 src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x00A2B023);   # sd a0, 0(t0)\n" => "    EW(S, 0x0002B023);   # sd zero, 0(t0)\n" -> "M1"
# mutant: extension_misspelt lib/sbi.cyr - "const _SBI_DBCN = 0x4442434E;" => "const _SBI_DBCN = 0x4E434244;" -> "C1"
# mutant: old_console_not_asked lib/sbi.cyr sbi_putc "    return sbi_call(1, 0, c & 255, 0, 0);\n" => "    return 0 - 2;\n" -> "C1"
# mutant: reboot_is_shutdown lib/sbi.cyr sbi_reboot "sbi_call(_SBI_SRST, 0, 1, 0, 0)" => "sbi_call(_SBI_SRST, 0, 0, 0, 0)" -> "R1"
# mutant: sret_is_mret src/backend/riscv64/emit.cyr _asm_rv_word "return 0x10200073;" => "return 0x30200073;" -> "T1"
# mutant: stvec_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x10529073);   # csrw stvec, t0\n" => "" -> "T2"
# mutant: firmware_called src/backend/riscv64/syscalls.cyr _rvs_trap "    if (_rvs_kernel(S) == 1) { return EW(S, 0x00100073); }   # ebreak\n" => "" -> "S1"
# mutant: stub_keeps_part_of_the_thousand src/backend/riscv64/syscalls.cyr _rvs_kernel_head "    _rvs_addi(S, RVS_A7, RVS_A7, 0 - 1000);\n" => "    _rvs_addi(S, RVS_A7, RVS_A7, 0 - 999);\n" -> "S1"
# mutant: call_is_nothing src/backend/riscv64/syscalls.cyr _rvs_trap "return EW(S, 0x00100073); }   # ebreak" => "return EW(S, 0x00000013); }   # nop" -> "S2"
# mutant: exit_goes_on src/backend/riscv64/syscalls.cyr ESCPOPS "lit == 60 || " => "" -> "S3"
# mutant: stub_exit_goes_on src/backend/riscv64/syscalls.cyr _rvs_kernel_head "    EW(S, _rvs_b(0, RVS_A7, RVS_T1, halt - GCP(S)));\n" => "" -> "S4"
# mutant: end_calls_the_firmware src/backend/riscv64/emit.cyr EEXIT "    if (L64(S + 0x18FCA0) == 1) { return _rv_halt(S); }" => "" -> "S5"
# mutant: panic_goes_on lib/assert.cyr panic "    sys_exit(1);\n" => "" -> "S6"
# CHANGELOG [6.8.4]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_kernel_boots
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_DCE CYRIUS_PIE CYRIUS_WX CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
PIDS=""
_down() { for _p in $PIDS; do kill "$_p" 2> /dev/null || true; done; wait; rm -rf "$T"; }
trap _down EXIT
drv_cc main_riscv64 "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
RV="$T/main_riscv64"

cat > "$T/hex.inc" <<'EOK'
include "lib/sbi.cyr"
fn hex(v): i64 {
    var i = 60;
    var on = 0;
    while (i >= 0) {
        var d = (v >> i) & 15;
        if (d != 0 || i == 0) { on = 1; }
        if (on == 1) { if (d < 10) { sbi_putc(48 + d); } else { sbi_putc(87 + d); } }
        i = i - 4;
    }
    sbi_putc(32);
    return 0;
}
EOK
cat > "$T/hello.cyr" <<'EOK'
kernel;
include "hex.inc"
var g = 40;
var a: i64[4] = {65, 66, 67, 68};
fn two(): i64 { return 2; }
var late = two();
var zeros: i64[1024];
var only_dead: i64[4] = {7, 8, 9, 10};
fn dead(x): i64 { return x * 3 + only_dead[1]; }
sbi_puts("boot ");
hex(g + late);
sbi_putc(a[2]);
sbi_putc(32);
var z = 0;
var k = 0;
while (k < 1024) { z = z | zeros[k]; k = k + 1; }
hex(z);
hex(load32(sbi_boot_dtb()));
hex(sbi_boot_hart());
sbi_puts("end\n");
sbi_shutdown();
EOK
cat > "$T/low.cyr" <<'EOK'
kernel;
var n = 2;
n = n + 1;
include "hex.inc"
sbi_puts("low ");
hex(n);
hex(load32(sbi_boot_dtb()));
hex(sbi_boot_hart());
sbi_puts("end\n");
sbi_shutdown();
EOK
cat > "$T/payload.cyr" <<'EOK'
kernel;
include "hex.inc"
var zeros: i64[1024];
fn twice(x: f64): f64 { defer { sbi_putc(68); } return x * 2.0; }
#naked
fn tp(): i64 { asm {
        0x13; 0x05; 0x02; 0x00;   # mv a0, tp
        ret;
} }
var t = tp();
sbi_puts("payload ");
hex(&twice & (0 - 0x200000));
hex(sbi_boot_hart());
hex(sbi_boot_dtb());
hex(t);
var z = 0;
var k = 0;
while (k < 1024) { z = z | zeros[k]; k = k + 1; }
hex(z);
hex(f64_to(twice(2.5)));
sbi_puts("end\n");
sbi_shutdown();
EOK
# The size of the payload's file is put in for FILESIZE. The image's own size is at 16 in its header.
cat > "$T/first.cyr" <<'EOK'
kernel;
include "hex.inc"
var at = 0x84200000;
var n = FILESIZE;
var end = load64(at + 16);
while (n < end) { store8(at + n, 255); n = n + 1; }
sbi_puts("first ");
asm {
        0xb7; 0x62; 0x00; 0x00;   # lui t0, 6
        0x73; 0xb0; 0x02; 0x10;   # csrc sstatus, t0
        0x13; 0x02; 0x30; 0x12;   # li tp, 291
        0x13; 0x05; 0x50; 0x00;   # li a0, 5
        0x93; 0x05; 0x60; 0x45;   # li a1, 1110
        0xb7; 0x02; 0x10; 0x42;   # lui t0, 270592
        0x93; 0x92; 0x12; 0x00;   # slli t0, t0, 1
        0x0f; 0x10; 0x00; 0x00;   # fence.i
        0x67; 0x80; 0x02; 0x00;   # jr t0
}
EOK
# "HSM", the hart state extension: function 0 starts a hart at an address, with that hart's number in a0 and a value in a1.
cat > "$T/wake.cyr" <<'EOK'
kernel;
include "hex.inc"
var other = 3;
if (sbi_boot_hart() == 3) { other = 2; }
sbi_puts("wake ");
hex(other);
if (sbi_call(0x48534D, 0, other, 0x84200000, 1110) != 0) { sbi_puts("refused "); sbi_shutdown(); }
EOK
cat > "$T/console.cyr" <<'EOK'
kernel;
include "hex.inc"
sbi_puts("new ");
hex(_sbi_dbcn);
_sbi_dbcn = 2;
sbi_puts("old ");
hex(sbi_putc(46));
hex(0 - sbi_call(0x12345, 0, 0, 0, 0));
hex(sbi_has(0x12345));
sbi_puts("end\n");
sbi_shutdown();
EOK
# A restart keeps what is in memory, and loads the image's own bytes again.
cat > "$T/reboot.cyr" <<'EOK'
kernel;
include "hex.inc"
var mark = 0x84300000;
if (load64(mark) != 0) { sbi_puts("again "); hex(load64(mark)); sbi_shutdown(); }
store64(mark, 77);
sbi_puts("first\n");
sbi_reboot();
sbi_puts("went on\n");
sbi_shutdown();
EOK
# The handler. It writes the cause; with `serve` 1 it takes an ebreak for a system call, writes the number and the six
# arguments, and answers 16 * the last argument + the count of the traps so far. With `serve` 2 it does what a call of
# 64, write, asks for, and nothing else.
cat > "$T/trap.inc" <<'EOK'
#naked
fn scause(): i64 { asm {
        0x73; 0x25; 0x20; 0x14;   # csrr a0, scause
        ret;
} }
#naked
fn sepc(): i64 { asm {
        0x73; 0x25; 0x10; 0x14;   # csrr a0, sepc
        ret;
} }
#naked
fn set_sepc(v): i64 { asm {
        0x73; 0x10; 0x15; 0x14;   # csrw sepc, a0
        ret;
} }
#naked
fn set_stvec(v): i64 { asm {
        0x73; 0x10; 0x55; 0x10;   # csrw stvec, a0
        ret;
} }
#naked
fn saved(): i64 { asm {
        0x73; 0x25; 0x00; 0x14;   # csrr a0, sscratch
        ret;
} }
var hits = 0;
var serve = 0;
fn on_trap(): i64 {
    var r = saved();
    hits = hits + 1;
    if (serve == 2 && scause() == 3 && load64(r + 88) == 64) {
        store64(r + 32, sbi_write(load64(r + 40), load64(r + 48)));
        set_sepc(sepc() + 4);
        return 0;
    }
    hex(scause());
    if (scause() == 3 && serve == 1) {
        hex(load64(r + 88));
        var i = 0;
        while (i < 6) { hex(load64(r + 32 + i * 8)); i = i + 1; }
        store64(r + 32, load64(r + 72) * 16 + hits);
    }
    set_sepc(sepc() + 4);
    return 0;
}
#naked
fn trap(): i64 {
    asm {
        0x13; 0x01; 0x01; 0xf8;   # addi sp, sp, -128
        0x23; 0x30; 0x11; 0x00;   # sd ra, 0(sp)
        0x23; 0x34; 0x51; 0x00;   # sd t0, 8(sp)
        0x23; 0x38; 0x61; 0x00;   # sd t1, 16(sp)
        0x23; 0x3c; 0x71; 0x00;   # sd t2, 24(sp)
        0x23; 0x30; 0xa1; 0x02;   # sd a0, 32(sp)
        0x23; 0x34; 0xb1; 0x02;   # sd a1, 40(sp)
        0x23; 0x38; 0xc1; 0x02;   # sd a2, 48(sp)
        0x23; 0x3c; 0xd1; 0x02;   # sd a3, 56(sp)
        0x23; 0x30; 0xe1; 0x04;   # sd a4, 64(sp)
        0x23; 0x34; 0xf1; 0x04;   # sd a5, 72(sp)
        0x23; 0x38; 0x01; 0x05;   # sd a6, 80(sp)
        0x23; 0x3c; 0x11; 0x05;   # sd a7, 88(sp)
        0x23; 0x30; 0xc1; 0x07;   # sd t3, 96(sp)
        0x23; 0x34; 0xd1; 0x07;   # sd t4, 104(sp)
        0x23; 0x38; 0xe1; 0x07;   # sd t5, 112(sp)
        0x23; 0x3c; 0xf1; 0x07;   # sd t6, 120(sp)
        0x73; 0x10; 0x01; 0x14;   # csrw sscratch, sp
    }
    on_trap();
    asm {
        0x83; 0x30; 0x01; 0x00;   # ld ra, 0(sp)
        0x83; 0x32; 0x81; 0x00;   # ld t0, 8(sp)
        0x03; 0x33; 0x01; 0x01;   # ld t1, 16(sp)
        0x83; 0x33; 0x81; 0x01;   # ld t2, 24(sp)
        0x03; 0x35; 0x01; 0x02;   # ld a0, 32(sp)
        0x83; 0x35; 0x81; 0x02;   # ld a1, 40(sp)
        0x03; 0x36; 0x01; 0x03;   # ld a2, 48(sp)
        0x83; 0x36; 0x81; 0x03;   # ld a3, 56(sp)
        0x03; 0x37; 0x01; 0x04;   # ld a4, 64(sp)
        0x83; 0x37; 0x81; 0x04;   # ld a5, 72(sp)
        0x03; 0x38; 0x01; 0x05;   # ld a6, 80(sp)
        0x83; 0x38; 0x81; 0x05;   # ld a7, 88(sp)
        0x03; 0x3e; 0x01; 0x06;   # ld t3, 96(sp)
        0x83; 0x3e; 0x81; 0x06;   # ld t4, 104(sp)
        0x03; 0x3f; 0x01; 0x07;   # ld t5, 112(sp)
        0x83; 0x3f; 0x81; 0x07;   # ld t6, 120(sp)
        0x13; 0x01; 0x01; 0x08;   # addi sp, sp, 128
        sret;
    }
}
EOK
cat > "$T/trap.cyr" <<'EOK'
kernel;
include "hex.inc"
include "trap.inc"
fn work(k): i64 {
    asm { 0x00; 0x00; 0x00; 0x00; }
    k = k + 1;
    asm { ebreak; }
    k = k + 1;
    k = k + 0 * load64(0x200000);
    return k + 1;
}
set_stvec(&trap);
sbi_puts("trap ");
hex(work(100));
hex(hits);
sbi_puts("end\n");
sbi_shutdown();
EOK
cat > "$T/fault.cyr" <<'EOK'
kernel;
include "hex.inc"
sbi_puts("before ");
var q = load64(0x200000);
sbi_puts("went on ");
sbi_shutdown();
EOK
cat > "$T/served.cyr" <<'EOK'
kernel;
include "hex.inc"
include "trap.inc"
fn ask(n): i64 {
    var k = 5;
    var r = syscall(1, 17, 18, 19, 20, 21, 22);
    hex(r);
    r = syscall(n, 33, 34, 35, 36, 37, 38);
    hex(r);
    r = syscall(n + 230, 49, 50, 51, 52, 53, 54);
    hex(r);
    r = syscall(n + 1230, 65, 66, 67, 68, 69, 70);
    hex(r);
    return k + n;
}
serve = 1;
set_stvec(&trap);
sbi_puts("asked ");
hex(ask(1));
sbi_puts("end\n");
sbi_shutdown();
EOK
cat > "$T/unserved.cyr" <<'EOK'
kernel;
include "hex.inc"
sbi_puts("asked ");
syscall(1, 1, "x", 1);
sbi_puts("went on ");
sbi_shutdown();
EOK
cat > "$T/exit.cyr" <<'EOK'
kernel;
include "hex.inc"
include "trap.inc"
set_stvec(&trap);
sbi_puts("leaving ");
syscall(60, 3);
sbi_puts("went on ");
sbi_shutdown();
EOK
cat > "$T/panic.cyr" <<'EOK'
kernel;
include "hex.inc"
include "trap.inc"
include "lib/assert.cyr"
serve = 2;
set_stvec(&trap);
sbi_puts("leaving ");
panic("boom");
sbi_puts("went on ");
sbi_shutdown();
EOK
sed '/^set_stvec/d' "$T/panic.cyr" > "$T/mute.cyr"
sed 's/^syscall(60, 3);/var n = 60; syscall(n, 3);/' "$T/exit.cyr" > "$T/exitvar.cyr"
sed '/^syscall(60, 3);/,$d' "$T/exit.cyr" > "$T/ends.cyr"
cat > "$T/odd.cyr" <<'EOK'
kernel;
include "hex.inc"
include "trap.inc"
var buf: i64[2048];
set_stvec(&trap);
var b = (&buf + 4095) & (0 - 4096);
var k = 0;
while (k < 64) { store8(b + k, k); store8(b + 4064 + k, k); k = k + 1; }
hex(load64(b + 1));
hex(load64(b + 4093));
store64(b + 9, 0x1122334455667788);
hex(load64(b + 9));
hex(load32(b + 34));
hex(hits);
sbi_puts("end\n");
sbi_shutdown();
EOK
# The programs include by a relative path, so they are compiled where they are, beside a copy of the library.
mkdir "$T/lib" && cp lib/*.cyr "$T/lib/" && cd "$T" || { echo "FAIL: $G: cannot set up $T"; exit 1; }
# image <source> <out> [<variable>=<value>]..: a kernel image, or the end of the gate
image() {
    _s=$1; _o=$2; shift 2
    env "$@" "$RV" < "$_s" > "$_o" 2> "$T/cc.err" && [ -s "$_o" ] \
        || { echo "FAIL: $G: $_s does not build${1:+ with $1}: $(grep -m1 error "$T/cc.err" || true)"; exit 1; }
}
for f in hello low payload wake console reboot trap fault served unserved exit exitvar ends panic mute odd; do image $f.cyr $f.elf; done
for f in hello payload; do image $f.cyr $f.bin CYRIUS_KERNEL_FLAT=1; done
sed "s#FILESIZE#$(wc -c < payload.bin | tr -d ' ')#" first.cyr > first.k
image first.k first.elf
image hello.cyr low.bin CYRIUS_KERNEL_BASE=0x200000 CYRIUS_KERNEL_FLAT=1
image hello.cyr at200000.elf CYRIUS_KERNEL_BASE=0x200000

is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted [$2], got [$3]"; fi; }
u() { od -An -v -t"$4$3" -j "$2" -N "$3" "$1" | tr -d ' \n'; }     # <file> <offset> <bytes> <x|u>
x() { u "$1" "$2" 8 x | sed 's/^0*//'; }

SZ=$(wc -c < hello.bin | tr -d ' ')
roomy=no; [ "$(u hello.bin 16 8 u)" -ge $((SZ + 65536)) ] && roomy=yes
is "H1 the header: a jump over it, text_offset, image_size (the ELF's p_memsz, the stack in it), flags, version, the two magics" \
    "0400006f 0000000000200000 $(u hello.elf 104 8 u) yes 0000000000000000 00000002 0000005643534952 05435352" \
    "$(u hello.bin 0 4 x) $(u hello.bin 8 8 x) $(u hello.bin 16 8 u) $roomy $(u hello.bin 24 8 x) $(u hello.bin 32 4 x) $(u hello.bin 48 8 x) $(u hello.bin 56 4 x)"
tail -c +$(($(u hello.elf 72 8 u) + 1)) hello.elf > rest
head -c "$(u hello.elf 96 8 u)" rest > seg
if cmp -s seg hello.bin; then ok "H2 the ELF's segment is the image"; else bad "H2 the ELF's segment is not the image"; fi
same=other; cmp -s low.bin hello.bin && same=same
is "H3 a base: e_entry, p_paddr, and the image as it was" "80200000 80200000 200000 200000 same" \
    "$(x hello.elf 24) $(x hello.elf 88) $(x at200000.elf 24) $(x at200000.elf 88) $same"

# cannot <what is missing>: the end of a gate that built its images and has nothing to boot them on
cannot() {
    [ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; }
    if [ "${CYRIUS_REQUIRE_BOOT:-0}" = 1 ]; then echo "FAIL: $G: no $1, and CYRIUS_REQUIRE_BOOT=1"; exit 1; fi
    echo "SKIP: $G: no $1 (package qemu-system-riscv): the images were built and NOT booted"
    exit 77
}
command -v qemu-system-riscv64 > /dev/null 2>&1 || cannot qemu-system-riscv64
# text <serial file>: what the program wrote, without the firmware's banner, on one line
text() {
    tr -d '\r' < "$1" | awk '/^OpenSBI v/ { on = 0 } on { print } /^Boot HART MEDELEG/ { on = 1 }' \
        | tr '\n' ' ' | tr -s ' ' | sed 's/^ //; s/ $//'
}
QEMU="qemu-system-riscv64 -M virt -m 128M -display none -monitor none"
AGAIN=-no-reboot                       # a restart ends QEMU, so an image that restarts for ever cannot
# boot <image> [qemu's arguments]: what the program wrote and QEMU's exit code, into OUT
boot() {
    i=$1; shift; QR=0; : > "$T/serial"
    timeout 30 $QEMU $AGAIN -serial "file:$T/serial" -kernel "$i" "$@" > "$T/qemu.out" 2>&1 || QR=$?
    OUT="$(text "$T/serial") [$QR]"
}
HELLO="boot 2a C 0 edfe0dd0"
boot hello.elf
if grep 'Unable to find the RISC-V BIOS' qemu.out > /dev/null; then cannot "firmware for qemu-system-riscv64"; fi
is "E1 the ELF boots" "$HELLO 0 end [0]" "$OUT"
[ "$OUT" = "$HELLO 0 end [0]" ] || { sed 's/^/        /' qemu.out | head -3; echo "FAIL: $G: $GATE_FAILS row(s) red; the rows after E1 boot the same way and were not run"; exit 1; }

# The programs that must stop, each on a machine of its own that runs beside the rows below; `stops` judges them.
for f in fault unserved exit exitvar ends panic mute; do
    : > "$f.serial"
    timeout 120 $QEMU -no-reboot -serial "file:$T/$f.serial" -kernel "$f.elf" > "$f.out" 2>&1 &
    eval "P_$f=$!"; PIDS="$PIDS $!"
done

boot hello.bin; is "E2 the image alone boots" "$HELLO 0 end [0]" "$OUT"
# Built here: a compiler that leaves a store of the entry without an address writes no such image, and E1 names that.
image hello.cyr dce.elf CYRIUS_DCE=1
GONE=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated (.*$/\1/p' cc.err)
code() { u "$1" $(($(u "$1" 40 8 u) + 96)) 8 u; }     # the size of .text, its first section
nn() { od -An -v -tx4 -w4 "$1" | grep -c '^ 00000013$' || true; }   # the nops of an image: a fn that stays loses its own
x=$((($(nn hello.elf) - $(nn dce.elf)) * 4 + 4))
went=$(($(code hello.elf) - $(code dce.elf) - ${GONE:-0})); [ "${GONE:-0}" -gt 0 ] && [ "$went" -ge -4 ] && [ "$went" -le "$x" ] && went=yes
boot dce.elf; is "E3 with CYRIUS_DCE=1, its code shorter by the $GONE bytes the note names" "$HELLO 0 end [0] yes" "$OUT $went"
boot low.elf; is "I1 lib/sbi.cyr below the first statement" "low 3 edfe0dd0 0 end [0]" "$OUT"
AT84="-device loader,file=$T/payload.bin,addr=0x84200000,force-raw=on"
boot first.elf $AT84
is "L1 from a loader, elsewhere, in a machine left as it was" "first payload 84200000 5 456 0 0 D5 end [0]" "$OUT"
boot hello.elf -smp 4; one=$OUT
h=$(tr -d '\r' < serial | sed -n 's/^Boot HART ID  *: *\([0-3]\)$/\1/p')
boot wake.elf -smp 4 $AT84
o=3; [ "$(tr -d '\r' < serial | sed -n 's/^Boot HART ID  *: *\([0-3]\)$/\1/p')" = 3 ] && o=2
is "M1 four harts: the one the firmware picked, and another" "$HELLO $h end [0] wake $o payload 84200000 $o 456 0 0 D5 end [0]" "$one $OUT"
boot console.elf; is "C1 the console by each of the two calls" "new 1 old .0 2 0 end [0]" "$OUT"
AGAIN=
boot reboot.elf; is "R1 the machine started again" "first again 4d [0]" "$OUT"
AGAIN=-no-reboot
boot trap.elf; is "T1 three traps taken and returned" "trap 2 3 5 67 3 end [0]" "$OUT"
boot served.elf
is "S1 a syscall is a trap that a handler answers" \
    "asked 3 40 11 12 13 14 15 16 161 3 40 21 22 23 24 25 26 262 3 e7 31 32 33 34 35 36 363 3 e7 41 42 43 44 45 46 464 6 end [0]" "$OUT"
boot odd.elf; is "U1 odd addresses" "807060504030201 24232221201f1e1d 1122334455667788 25242322 0 end [0]" "$OUT"

# stops <row> <program> <what it writes before it stops>. The wait is for a box so slow that the program is not there yet.
stops() {
    eval "p=\$P_$2"; k=0
    while [ "$(text "$2.serial")" != "$3" ] && [ $k -lt 300 ] && _pid_runs "$p"; do sleep 0.1; k=$((k + 1)); done
}
judge() {
    eval "p=\$P_$2"; how="and QEMU ended"
    if _pid_runs "$p"; then how="and stopped"; fi
    is "$1" "$3, and stopped" "$(text "$2.serial"), $how"
}
each() {
    $1 "T2 a trap with no handler stops the image" fault before
    $1 "S2 so does a syscall with none" unserved asked
    $1 "S3 syscall(60, ..) stops the core, with no trap" exit leaving
    $1 "S4 and with the number in a variable" exitvar leaving
    $1 "S5 the program's end stops it, with no trap" ends leaving
    $1 "S6 panic writes its message by system calls, and stops the core" panic "leaving panic: boom"
    $1 "S6 with no handler the core stops at the first of them, and no message is seen" mute leaving
}
each stops
sleep 2          # a program that went on writes its next word in this time
each judge

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows"
exit 0
