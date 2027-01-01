#!/bin/sh
# qemu-boot-gate.sh — D7 (v6.2.28): a REAL boot of the in-repo bare-metal kernels.
#
# Proves the kernel codegen EXECUTES — not merely that it emits a valid-shaped ELF.
# This is the anti-rot gate the macho port never had: the macOS compiler self-host
# rotted for 9 minors behind a CI job that only ran hello-world and never the real
# thing. A green checkmark is NOT verification; the kernel actually running IS.
#
# Builds programs/boot_serial.cyr (a `kernel;` program that writes "AGNOS" to COM1)
# and programs/boot_sbi.cyr (riscv64's: it writes through the firmware), through the CLI:
#   1. via the formalized triple (--target=x86_64-bare-metal-elf) → ELF64 multiboot2,
#      the class agnos ships: SHAPE-verify (ELF64, entry 0x1000a8, multiboot2 magic,
#      single PT_LOAD, no PT_INTERP). QEMU's built-in -kernel loader is multiboot1
#      only, so the ELF64/multiboot2 path is shape-gated here (GRUB-booted in agnos).
#   1b. --target=aarch64-bare-metal-elf: the shape alone (a boot of an aarch64 image is
#      tests/gates/platform/mem_chunks_bare_metal_aarch64.sh's).
#   1c. riscv64's two targets: the shapes, and the ELF's segment is the flat file (6.8.4).
#   2. plain `kernel;` → ELF32 multiboot1: BOOTED under QEMU -kernel; we assert the
#      kernel writes "AGNOS" to serial. This is the real execution proof of the
#      shared kmode codegen (entry, prologue-less _start, the asm{} block, port I/O).
#   3. riscv64's ELF and its flat file BOOTED under QEMU's own firmware: every line the
#      program writes, the trap it takes and comes back from, and the power off (6.8.4).
#      Its compiler's own rows are tests/gates/platform/riscv64_kernel_boots.sh's: this leg
#      holds what a person types, the CLI and the program for a board.
#
# Exit 0 = gate passed. Exit 77 = it could not run all of its check: an emulator is absent, or a
# cross compiler the CLI cannot find. Each leg that did not run is named, and the others still run.
# A SKIP result in check.sh, never a pass, and a FAIL under CYRIUS_CHECK_NO_SKIP=1. This used to
# print SKIP and exit 0, which check.sh scored PASS: the "boot verified" placebo this gate exists
# to kill. CHANGELOG [6.6.11]
# CYRIUS_REQUIRE_BOOT=1 (CI's job sets it) makes an absent emulator a FAIL: a runner without one
# would be the exact green-checkmark-without-boot this gate exists to kill.
#
# MUTATION (programs/dev/mutate.cyr runs these; scripts/release-gate.sh step 3c reads this file too since 6.8.4). What the
# gate says of a leg it cannot run is tests/gates/toolchain/check_driver_skip_is_not_pass.sh axis 10's.
# mutant: no_word programs/boot_serial.cyr - "0xB0; 0x4E; 0xEE;" => "0xB0; 0x4F; 0xEE;" -> "kernel booted but did not emit 'AGNOS'"
# mutant: flat_is_an_elf cbt/build.cyr _cc_child_inject "vec_push(inj, \"CYRIUS_KERNEL_FLAT=1\");" => "" -> "riscv64: the flat file's magics"
# mutant: no_trap_taken programs/boot_sbi.cyr - "asm { ebreak; }" => "asm { nop; }" -> "riscv64 the ELF"
# mutant: back_too_far programs/boot_sbi.cyr on_trap "set_sepc(trap_at + 4);" => "set_sepc(trap_at + 8);" -> "riscv64 the ELF"

set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
CYRIUS="$REPO/build/cyrius"
SRC="$REPO/programs/boot_serial.cyr"
RV_SRC="$REPO/programs/boot_sbi.cyr"

# A mode or a target of the shell's is not what this gate builds.
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_ELF64_KERNEL
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE CYRIUS_WX
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
cd "$REPO" || exit 1
[ -x "$CYRIUS" ] || { echo "FAIL: $CYRIUS not built"; exit 1; }
for f in "$SRC" "$RV_SRC"; do [ -f "$f" ] || { echo "FAIL: $f missing"; exit 1; }; done
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
QPID=""
trap '[ -z "$QPID" ] || kill "$QPID" 2>/dev/null || true; rm -rf "$T"' EXIT
GATE_SKIPS=0
_skip() { echo "  SKIP $1"; GATE_SKIPS=$((GATE_SKIPS + 1)); }

# failed <what>: the end of the gate, with what the CLI said
failed() { echo "FAIL: $1:"; sed 's/^/    /' "$T/build.out" | tail -5; exit 1; }
# cross <target> <source> <out> <its compiler>: rc 0 built, 1 when the CLI has no such compiler (a SKIP). A build that
# fails for any other reason ends the gate: until 6.8.4 a broken aarch64 build was called "cycc_aarch64 not built".
cross() {
    if "$CYRIUS" build "--target=$1" "$2" "$3" > "$T/build.out" 2>&1; then return 0; fi
    if grep -E "not found.*$4\$" "$T/build.out" > /dev/null; then return 1; fi
    failed "--target=$1 build"
}
# no_boot <the emulator, or its firmware> <package> <what did not run>
no_boot() {
    if [ "${CYRIUS_REQUIRE_BOOT:-0}" = "1" ]; then
        echo "FAIL: $1 absent but CYRIUS_REQUIRE_BOOT=1 — CI must boot the kernel, not skip"
        exit 1
    fi
    _skip "$3 NOT booted: no $1 (package $2); the shape-checks above still passed"
}

# --- 1. triple → ELF64 multiboot2 (the agnos-shipped class): shape-verify ---
"$CYRIUS" build --target=x86_64-bare-metal-elf "$SRC" "$T/serial64" > "$T/build.out" 2>&1 \
    || failed "triple build (--target=x86_64-bare-metal-elf)"
python3 - "$T/serial64" <<'PY' || exit 1
import sys
d = open(sys.argv[1], 'rb').read()
ok = True
if d[:4] != b'\x7fELF':       print("FAIL: not an ELF"); ok = False
if d[4] != 2:                 print("FAIL: triple kernel is not ELF64"); ok = False
entry = int.from_bytes(d[24:32], 'little')
if entry != 0x1000a8:         print(f"FAIL: ELF64 entry {hex(entry)} != 0x1000a8"); ok = False
# multiboot2 header: spec requires it in the first 32768 bytes, 8-byte aligned.
mb2 = (0xE85250D6).to_bytes(4, 'little')
if not any(d[o:o+4] == mb2 for o in range(0, min(len(d), 32768), 8)):
    print("FAIL: no aligned multiboot2 header in first 32 KiB"); ok = False
# single PT_LOAD, no PT_INTERP (freestanding) — phoff/phnum from the ELF64 header
phoff = int.from_bytes(d[32:40], 'little'); phentsize = int.from_bytes(d[54:56], 'little')
phnum = int.from_bytes(d[56:58], 'little')
loads = interp = 0
for i in range(phnum):
    p = phoff + i * phentsize
    t = int.from_bytes(d[p:p+4], 'little')
    if t == 1: loads += 1
    if t == 3: interp += 1
if loads != 1: print(f"FAIL: expected 1 PT_LOAD, got {loads}"); ok = False
if interp != 0: print("FAIL: freestanding kernel has a PT_INTERP"); ok = False
print(f"  ELF64 triple kernel OK: entry {hex(entry)}, {loads} PT_LOAD, multiboot2, no PT_INTERP")
sys.exit(0 if ok else 1)
PY

# --- 1b. aarch64 triple → ELF64: shape-verify the entry/base the D6 report claims ---
# (no QEMU boot — cross-compiled from x86, shape-only, mirroring the x86 ELF64 leg;
# this closes the drift window on the 0x40000078 value printed by cbt/commands/build_run.cyr.)
if cross aarch64-bare-metal-elf "$SRC" "$T/serial_a64" cycc_aarch64; then
    python3 - "$T/serial_a64" <<'PY' || exit 1
import sys
d = open(sys.argv[1], 'rb').read()
ok = True
if d[4] != 2:                 print("FAIL: aarch64 kernel not ELF64"); ok = False
mach = int.from_bytes(d[18:20], 'little')
if mach != 0xB7:              print(f"FAIL: e_machine {hex(mach)} != EM_AARCH64"); ok = False
entry = int.from_bytes(d[24:32], 'little')
if entry != 0x40000078:       print(f"FAIL: aarch64 entry {hex(entry)} != 0x40000078 (D6 report would be stale)"); ok = False
phoff = int.from_bytes(d[32:40], 'little'); phentsize = int.from_bytes(d[54:56], 'little')
phnum = int.from_bytes(d[56:58], 'little'); loads = interp = 0
for i in range(phnum):
    p = phoff + i * phentsize; t = int.from_bytes(d[p:p+4], 'little')
    if t == 1:
        loads += 1
        if int.from_bytes(d[p+16:p+24], 'little') != 0x40000000:
            print("FAIL: aarch64 PT_LOAD p_vaddr != 0x40000000"); ok = False
    if t == 3: interp += 1
if loads != 1:  print(f"FAIL: aarch64 expected 1 PT_LOAD, got {loads}"); ok = False
if interp != 0: print("FAIL: aarch64 freestanding kernel has a PT_INTERP"); ok = False
print(f"  ELF64 aarch64 kernel OK: entry {hex(entry)}, base 0x40000000, {loads} PT_LOAD")
sys.exit(0 if ok else 1)
PY
else
    _skip "aarch64 shape-check: no cycc_aarch64 (cat src/main_aarch64.cyr | build/cycc > build/cycc_aarch64, chmod +x)"
fi

# --- 1c. riscv64's two targets: an ELF, and the same image alone with the boot header a loader reads ---
RV=0
if cross riscv64-bare-metal-elf "$RV_SRC" "$T/sbi.elf" cycc_riscv64; then
    RV=1
    cross riscv64-bare-metal-bin "$RV_SRC" "$T/sbi.bin" cycc_riscv64 || { echo "FAIL: cycc_riscv64 went away"; exit 1; }
    python3 - "$T/sbi.elf" "$T/sbi.bin" <<'PY' || exit 1
import sys
d = open(sys.argv[1], 'rb').read(); b = open(sys.argv[2], 'rb').read()
bad = []
def n(f, at, size): return int.from_bytes(f[at:at + size], 'little')
def want(what, got, wanted):
    if got != wanted: bad.append(f"{what} is {got}, not {wanted}")
want("the ELF's first word and class", (d[:4], d[4]), (b'\x7fELF', 2))
want("e_machine", n(d, 18, 2), 243)
want("the entry", hex(n(d, 24, 8)), '0x80200000')
ph = [n(d, 32, 8) + i * n(d, 54, 2) for i in range(n(d, 56, 2))]
want("the program headers' types", [n(d, p, 4) for p in ph], [1])
if not bad:
    p = ph[0]; at = n(d, p + 8, 8)
    want("the segment's address", hex(n(d, p + 24, 8)), '0x80200000')
    if d[at:at + n(d, p + 32, 8)] != b: bad.append("the ELF's segment is not the flat file")
    want("the flat file's image_size", n(b, 16, 8), n(d, p + 40, 8))
want("the flat file's magics", (b[48:56], b[56:60]), (b'RISCV\0\0\0', b'RSC\x05'))
for x in bad: print("FAIL: riscv64: " + x)
if not bad: print(f"  riscv64 kernel OK: entry 0x80200000, 1 PT_LOAD, and the flat file is that segment ({len(b)} bytes)")
sys.exit(1 if bad else 0)
PY
else
    _skip "riscv64 shape-check and boots: no cycc_riscv64 (cat src/main_riscv64.cyr | build/cycc > build/cycc_riscv64, chmod +x)"
fi

# --- 2. plain kernel; → ELF32 multiboot1: REAL boot under QEMU ---
"$CYRIUS" build "$SRC" "$T/serial" > "$T/build.out" 2>&1 || failed "plain kernel build"
if command -v qemu-system-x86_64 > /dev/null 2>&1; then
    # boot_serial ends in `cli; hlt; jmp $` — it HALTS after printing, it does NOT
    # self-exit. So QEMU is stopped when "AGNOS" is there, and after 12 s without it.
    : > "$T/serial.txt"
    qemu-system-x86_64 -accel tcg -kernel "$T/serial" -serial "file:$T/serial.txt" -display none -no-reboot > /dev/null 2>&1 &
    QPID=$!
    i=0
    while [ $i -lt 120 ] && ! grep -a AGNOS "$T/serial.txt" > /dev/null; do sleep 0.1; i=$((i + 1)); done
    kill "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=""
    if ! grep -a AGNOS "$T/serial.txt" > /dev/null; then
        echo "FAIL: kernel booted but did not emit 'AGNOS' (got: $(tr -d '\0' < "$T/serial.txt" | head -c 80))"; exit 1
    fi
    echo "  BOOT OK: kernel executed, serial emitted 'AGNOS'"
else
    no_boot qemu-system-x86_64 qemu-system-x86 "x86_64's kernel was"
fi

# --- 3. riscv64: both files BOOTED under QEMU's own firmware ---
# rv_boot <image> <row>: rc 1 when QEMU has no firmware to start it with. The program powers the machine off, so QEMU
# ends by itself. What the firmware prints before the program's first line is left out, and two numbers are compared by
# their form: where in the image the trap was, and where the device tree is.
rv_boot() {
    : > "$T/rv.txt"; rc=0
    timeout 30 qemu-system-riscv64 -M virt -m 128M -display none -monitor none -no-reboot -serial "file:$T/rv.txt" \
        -kernel "$1" > "$T/rv.qemu" 2>&1 || rc=$?
    if grep 'Unable to find the RISC-V BIOS' "$T/rv.qemu" > /dev/null; then return 1; fi
    tr -d '\r\0' < "$T/rv.txt" | sed -n '/^boot_sbi: /,$p' \
        | sed -E 's/ at 0x802[0-9a-f]{5}, / at an address in the image, /; s/^(device tree: )0x[0-9a-f]+$/\1an address/' > "$T/rv.got"
    if [ "$rc" = 0 ] && cmp -s "$T/rv.want" "$T/rv.got"; then echo "  BOOT OK: riscv64 $2: every line, and the machine is off"; return 0; fi
    echo "FAIL: riscv64 $2: QEMU ended with $rc (124 is the end of our 30 s), and the program wrote:"
    sed 's/^/    /' "$T/rv.got" "$T/rv.qemu" | head -12
    exit 1
}
cat > "$T/rv.want" <<'TXT'
boot_sbi: a cyrius kernel image on riscv64
trap: cause 3 at an address in the image, and back
hart: 0
device tree: an address
console: the debug console extension
power off: the system reset extension
TXT
if [ "$RV" = 1 ]; then
    if ! command -v qemu-system-riscv64 > /dev/null 2>&1; then
        no_boot qemu-system-riscv64 qemu-system-riscv "riscv64's kernel was"
    elif rv_boot "$T/sbi.elf" "the ELF"; then
        rv_boot "$T/sbi.bin" "the flat file"
    else
        no_boot "firmware for qemu-system-riscv64" "opensbi, on Arch qemu-system-riscv-firmware" "riscv64's kernel was"
    fi
fi

if [ "$GATE_SKIPS" -gt 0 ]; then
    echo "SKIP: qemu boot gate — $GATE_SKIPS part(s) above did not run"
    exit 77
fi
echo "PASS: qemu boot gate"
exit 0
