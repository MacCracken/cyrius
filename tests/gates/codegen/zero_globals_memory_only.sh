#!/bin/sh
# zero_globals_memory_only.sh — 6.7.20. A zero-initialised global is memory only: no image writer puts its
# bytes in the file.
#
# THE DEFECT (issues/archived/2026-12-07-zero-initialised-globals-are-written-into-the-file.md, filed by sakshi). The
# writers laid the globals out in declaration order with the strings after them and put all of it in the file:
# `p_filesz` covered every global, so a live `var zbuf: u8[65536];` added 65,544 B to an x86_64 executable and
# 65,536 B to an aarch64 one, every byte zero (the issue's repro: nobuf 4,464 B / zbuf 70,008 B on x86_64). The
# section table called the var area `.bss` (NOBITS) while the loader read it from the file. cycc's own var area
# was 87,008 B, 1,866 of them non-zero.
# THE FIX (util.cyr _gv_lay_*): the globals the image holds bytes of (a static value, an initializer list, a
# constant struct literal) come first, then the strings, then the zero globals, and every writer ends the file
# before them: ELF p_memsz > p_filesz (x86 / aarch64, W^X or not, --pie, `shared;`, the multiboot1 and multiboot2
# kernels, the aarch64 kernel), Mach-O vmsize > filesize (x86's __TEXT; arm64's __DATA with an S_ZEROFILL __bss),
# PE VirtualSize > SizeOfRawData (and EFI), and `object;` a NOBITS .bss that cyrld links past its file.
#
# ROWS (the count is checked)
#   S  per image target: the issue's two programs (verbatim: nobuf, and zbuf with one live 64 KiB zero buffer)
#      build, and zbuf's file is at most 256 B larger than nobuf's, a PE's at most the 512 B step that its sections
#      have in the file (it was 64 KiB larger); the zero bytes are
#      memory: ELF the data LOAD's p_memsz - p_filesz >= 65,536, Mach-O the segment's vmsize - filesize, PE
#      .rdata's VirtualSize - SizeOfRawData. Targets: x86 ELF, CYRIUS_WX=0, CYRIUS_PIE=1, CYRIUS_DCE=1,
#      CYRIUS_WX=0 + CYRIUS_DCE=1 (the code and data move down), aarch64 ELF, aarch64 CYRIUS_WX=0 and --pie, PE,
#      EFI, x86 Mach-O, arm64 Mach-O, riscv64 ELF, CYRIUS_WX=0 and --pie (6.8.2), `kernel;` (multiboot1, ELF32), CYRIUS_ELF64_KERNEL=1 (multiboot2), aarch64
#      and (6.8.4) riscv64 `kernel;`, `shared;`.
#   R  the probe P runs and exits 42 where this host runs the target (x86 ELF x5, aarch64 and riscv64 under qemu x3,
#      PE under wine): its first zero global — right after the strings, so in the file's last page, over the
#      section table on ELF — reads zero (the loader zeroes the page past p_filesz); a 64 KiB zero global reads
#      zero and takes a write; globals with a value declared after zero ones keep it; a string reads right.
#   K  the kernels boot: the multiboot1 image under qemu-system-x86_64 and the aarch64 image under
#      qemu-system-aarch64 print "zg:KZ123" (a value after a zero global, a u8 value, the first zero global and a
#      64 KiB one read zero, a write lands); the multiboot2 image's .data holds the value bytes.
#   D  `shared;`: a cyrius host dlopens the object (lib/dynlib.cyr) and its probe returns 42.
#   O  `object;`: the zero globals are a NOBITS .bss (>= 64 KiB) and .data holds only the values; two objects, each
#      with a zero buffer and a value, link with cyrld and run (exit 42), and with the system cc when present.
#   L  a 1.12 GB zero global (output_cap_names_the_split.sh's `big`, there given a value) builds an x86 image
#      under 16 KiB that writes its last byte and exits 42 — through 6.7.19 it was refused over the 1 GiB cap.
#   M  the memory bound (util.cyr _check_mem_cap): the file cap no longer bounds the zero globals, so an image
#      whose code and globals reach 2 GiB of memory is refused — two 1.5 GB zero arrays and a zero scalar exit 1
#      with no output, `error: globals too large (N/2147483647 bytes of memory)` (PE and EFI: `N/1996488704`, their
#      SizeOfImage limit) and both arrays named, on x86 ELF, CYRIUS_WX=0, CYRIUS_PIE=1, `shared;`, `object;`, PE,
#      EFI, x86 Mach-O, both x86 kernels, aarch64 and riscv64 ELF / CYRIUS_WX=0 / --pie, arm64 Mach-O and the aarch64 and riscv64 kernels.
#      Before the bound the --pie image built and crashed (rip-relative disp32 truncated), aarch64 --pie too, and
#      the PE's .rdata VirtualSize wrapped (4.5 GB -> 205 MB, .reloc on the globals). The same program with a
#      syntax error prints only its error (a failed compile writes no image).
#   N  under the bound: two 1.0 GB zero arrays (2,000,000,008 B of globals) build and run, writing both ends and
#      the scalar (exit 42), where the reach is tightest: x86 ELF, x86 --pie, aarch64 and riscv64 --pie (qemu). Run on
#      ecb (arm64 Mach-O), ach (x86 Mach-O) and pi (aarch64 ELF, --pie too) when this was written: 42 each.
#   W  PE's bound is Windows': a zero global that makes SizeOfImage 0x77000000 builds and runs under wine (exit 42);
#      one byte more (SizeOfImage 0x77001000) is refused on PE and EFI, naming the limit. Measured on cass (Windows
#      11) when this was written: 0x77000000 exits 42, 0x77001000 does not start ("Access is denied", errorlevel
#      5) — and two 1.0 GB arrays (the N program) did not start either, while wine ran it.
#   G  the guide's examples (the zero-global paragraph), spelled as it spells them: `var a: u8 = 0; var b: u8 = 0;`
#      puts b at &a + 1, `var c: u8 = 1; var d: u8 = 0;` does not put d next to c — x86 ELF, aarch64
#      and riscv64 (qemu), PE (wine). Its earlier spelling, `var a: u8; var b: u8;`, does not compile.
# Exit 77 (a SKIP, never a pass) when qemu-aarch64, qemu-riscv64, wine, qemu-system-x86_64 or qemu-system-aarch64 is absent —
# named; a FAIL instead under CYRIUS_REQUIRE_BOOT=1 for the two boots.
# MUTATIONS (6.7.20, built and run, a scratch tree each): the cut point's tree and compiler -> 19 of 33 RED (L:
# "error: output too large"):
# all 16 S rows (zbuf 64 KiB larger: x86 70,008 vs 4,464 B, aarch64 131,440 vs 65,904 B, PE 68,096 vs 2,560 B),
# the multiboot2 .bss row and the object .bss row (R / K / D / the links stay green: it was correct, only large);
# the aarch64 FIXUP's string address back to `dbase + totvar + idx` (the strings at the old offset) -> the three
# aarch64 R rows (exit 1, the string) and the aarch64 boot (serial 'KZ123', no 'zg:') RED.
# _check_mem_cap returning 0 (no bound) -> the 15 M refusal rows and the two W refusals RED (each builds: rc
# 0); the bound at 1 GiB instead of 2 (PE: 0x40000000 for 0x77000000) -> L, the three N rows and W's build RED
# (refused), and every M / W refusal (the line names the wrong limit): 22 of 58; PE's limit at 2 GiB - 1 like the
# rest -> the two W refusals and the PE / EFI M rows RED. G spelled as the guide spelled it (`var a: u8; var b: u8;`)
# -> the three G rows RED (`uninitialized variable not allowed`).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: zero_globals_memory_only: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: zero_globals_memory_only: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and HOME under $T (never ~/.wine, ~/.cache), torn down with its server dir on exit by
# gate.inc's _wine_down.
WP="$T/wine"
WHM="$T/whome"
. "$R/tests/gates/gate.inc"
ROOT=$R
. "$R/tests/gates/drivers.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: zero_globals_memory_only: no compiler at $CC"; exit 1; }
ulimit -c 0
fail=0
pass=0
skip=""
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
_ok() { pass=$((pass + 1)); }
# A mode or a target of the shell's is not what this gate builds. CHANGELOG [6.8.4]
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON CYRIUS_DCE CYRIUS_PIE
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM

"$CC" < src/main_aarch64.cyr > "$T/a64" 2> "$T/eb" && [ -s "$T/a64" ] \
  || { echo "FAIL: zero_globals_memory_only: cannot build src/main_aarch64.cyr: $(head -3 "$T/eb")"; exit 1; }
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/eb" && [ -s "$T/cyrld" ] \
  || { echo "FAIL: zero_globals_memory_only: cannot build programs/cyrld.cyr: $(head -3 "$T/eb")"; exit 1; }
chmod +x "$T/a64" "$T/cyrld"
drv_cc main_riscv64 "$T" || { echo "FAIL: zero_globals_memory_only: $DRV_WHY"; exit 1; }
RV="$T/main_riscv64"

# The issue's repro programs, verbatim.
cat > "$T/nobuf.cyr" <<'EOF'
var small: i64 = 0;
fn main(): i64 { small = 1; return 0; }
var exit_code = main(); syscall(60, exit_code);
EOF
cat > "$T/zbuf.cyr" <<'EOF'
var small: i64 = 0;
var zbuf: u8[65536];
fn main(): i64 { small = 1; store8(&zbuf + 100, 1); return load8(&zbuf + 100) - 1; }
var exit_code = main(); syscall(60, exit_code);
EOF
# P: exits 42 when every zero global reads zero and every value survives.
cat > "$T/p.cyr" <<'EOF'
var pz_head: u8[64];
var pz_val = 0x1122334455667788;
var pz_big: u8[65536];
var pz_b: u8 = 7;
var pz_tail = 77;
fn pz_or(p, n): i64 { var t = 0; var i = 0; while (i < n) { t = t | load8(p + i); i = i + 1; } return t; }
fn pz_run(): i64 {
    var s = "pz-string";
    if (load8(s) != 112) { return 1; }
    if (load8(s + 8) != 103) { return 2; }
    if (pz_or(&pz_head, 64) != 0) { return 3; }
    if (pz_or(&pz_big, 65536) != 0) { return 4; }
    if (pz_val != 0x1122334455667788) { return 5; }
    if (pz_b != 7) { return 6; }
    if (pz_tail != 77) { return 7; }
    store8(&pz_big + 65535, 1);
    if (load8(&pz_big + 65535) != 1) { return 8; }
    if (pz_tail != 77) { return 9; }
    return 42;
}
syscall(60, pz_run());
EOF

# comp <out> <compiler> <src> [VAR=val ...] — the build, its rc in $T/rc, stderr in $T/e
comp() {
  o=$1; c=$2; s=$3; shift 3
  r=0; env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM -u CYRIUS_DCE -u CYRIUS_WX -u CYRIUS_PIE \
    -u CYRIUS_TARGET_EFI -u CYRIUS_KERNEL -u CYRIUS_ELF64_KERNEL "$@" "$c" < "$s" > "$o" 2> "$T/e" || r=$?
  echo "$r" > "$T/rc"; chmod +x "$o" 2>/dev/null
  [ "$r" = 0 ] && [ -s "$o" ]
}
# elf_rw_gap <elf> — the writable LOAD's p_memsz - p_filesz (the single RWX LOAD without W^X)
elf_rw_gap() {
  readelf -lW "$1" 2>/dev/null | awk '$1 == "LOAD" && $7 ~ /W/ { printf "%d\n", strtonum($6) - strtonum($5); exit }'
}
# sect <elf> <name> — the section's type, offset and size (hex), by name (readelf -SW pads `[ n]` below 10)
sect() {
  readelf -SW "$1" 2>/dev/null | awk -v n="$2" '{ for (i = 1; i <= NF; i++) if ($i == n) { print $(i + 1), $(i + 3), $(i + 4); exit } }'
}
# u32 <file> <off> / u64 <file> <off> — little-endian reads
u32() { od -An -tu4 -j "$2" -N 4 "$1" | tr -d ' '; }
u64() { od -An -tu8 -j "$2" -N 8 "$1" | tr -d ' '; }
# macho_gap <file> <segname> — the segment's vmsize - filesize (walks the load commands)
macho_gap() {
  nc=$(u32 "$1" 16); o=32; k=0
  while [ "$k" -lt "$nc" ]; do
    cmd=$(u32 "$1" "$o"); csz=$(u32 "$1" $((o + 4)))
    if [ "$cmd" = 25 ]; then
      nm=$(dd if="$1" bs=1 skip=$((o + 8)) count=16 2>/dev/null | tr -d '\000')
      if [ "$nm" = "$2" ]; then echo $(( $(u64 "$1" $((o + 32))) - $(u64 "$1" $((o + 48))) )); return; fi
    fi
    o=$((o + csz)); k=$((k + 1))
  done
  echo none
}
# pe_gap <file> — .rdata's VirtualSize - SizeOfRawData
pe_gap() {
  lf=$(u32 "$1" 60); ns=$(od -An -tu2 -j $((lf + 6)) -N 2 "$1" | tr -d ' '); so=$((lf + 24 + 240)); k=0
  while [ "$k" -lt "$ns" ]; do
    nm=$(dd if="$1" bs=1 skip=$((so + k * 40)) count=8 2>/dev/null | tr -d '\000')
    if [ "$nm" = .rdata ]; then echo $(( $(u32 "$1" $((so + k * 40 + 8))) - $(u32 "$1" $((so + k * 40 + 16))) )); return; fi
    k=$((k + 1))
  done
  echo none
}
# srow <label> <compiler> <kind: elf|macho:SEG|pe> <prefix-file|-> [VAR=val ...] — the S row: nobuf and zbuf
# build, zbuf <= nobuf + 256 B (a PE: one step of its file, 512 B), the zero bytes are memory (>= 65,536). A prefix file goes in front of each
# program (a mode line).
srow() {
  lbl=$1; c=$2; kind=$3; pre=$4; shift 4
  for p in nobuf zbuf; do
    if [ "$pre" = - ]; then cp "$T/$p.cyr" "$T/s.$p.cyr"; else cat "$pre" "$T/$p.cyr" > "$T/s.$p.cyr"; fi
    if ! comp "$T/s.$p" "$c" "$T/s.$p.cyr" "$@"; then _bad "S $lbl: $p did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"; return; fi
  done
  n=$(wc -c < "$T/s.nobuf"); z=$(wc -c < "$T/s.zbuf")
  more=256
  case $kind in
    elf) g=$(elf_rw_gap "$T/s.zbuf") ;;
    pe) g=$(pe_gap "$T/s.zbuf"); more=512 ;;
    macho:*) g=$(macho_gap "$T/s.zbuf" "${kind#macho:}") ;;
  esac
  if [ "$z" -gt $((n + more)) ]; then _bad "S $lbl: zbuf is $z B, nobuf $n B — the 64 KiB zero buffer is in the file"
  elif [ -z "$g" ] || [ "$g" = none ] || [ "$g" -lt 65536 ]; then _bad "S $lbl: the zero bytes are not memory (memory - file = '$g', want >= 65536)"
  else _ok; fi
}
# rrow <label> <compiler> <runner: -|qemu|rv|wine> [VAR=val ...] — P builds and exits 42
rrow() {
  lbl=$1; c=$2; run=$3; shift 3
  if ! comp "$T/p.bin" "$c" "$T/p.cyr" "$@"; then _bad "R $lbl: P did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"; return; fi
  x=0
  case $run in
    -) timeout 60 "$T/p.bin" > /dev/null 2>&1 || x=$? ;;
    qemu) timeout 120 qemu-aarch64 "$T/p.bin" > /dev/null 2>&1 || x=$? ;;
    rv) timeout 120 "$(drv main_riscv64 runs)" "$T/p.bin" > /dev/null 2>&1 || x=$? ;;
    wine) cp "$T/p.bin" "$T/p.exe"; (cd "$T" && env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 120 wine ./p.exe > /dev/null 2>&1) || x=$? ;;
  esac
  if [ "$x" = 42 ]; then _ok; else _bad "R $lbl: P exits $x, want 42 (1-2 a string, 3 the first zero global, 4 the 64 KiB one, 5-7 a value, 8-9 the write)"; fi
}

# ---- S + R: the userland images -------------------------------------------------------------------
srow x86-ELF "$CC" elf -
srow x86-ELF-WX0 "$CC" elf - CYRIUS_WX=0
srow x86-ELF-PIE "$CC" elf - CYRIUS_PIE=1
srow x86-ELF-DCE "$CC" elf - CYRIUS_DCE=1
srow x86-ELF-WX0-DCE "$CC" elf - CYRIUS_WX=0 CYRIUS_DCE=1
srow aarch64-ELF "$T/a64" elf -
srow aarch64-ELF-WX0 "$T/a64" elf - CYRIUS_WX=0
srow aarch64-ELF-PIE "$T/a64" elf - CYRIUS_PIE=1
srow riscv64-ELF "$RV" elf -
srow riscv64-ELF-WX0 "$RV" elf - CYRIUS_WX=0
srow riscv64-ELF-PIE "$RV" elf - CYRIUS_PIE=1
srow PE "$CC" pe - CYRIUS_TARGET_WIN=1
srow EFI "$CC" pe - CYRIUS_TARGET_EFI=1
srow x86-Mach-O "$CC" macho:__TEXT - CYRIUS_MACHO=1
srow arm64-Mach-O "$T/a64" macho:__DATA - CYRIUS_MACHO_ARM=1
rrow x86-ELF "$CC" -
rrow x86-ELF-WX0 "$CC" - CYRIUS_WX=0
rrow x86-ELF-PIE "$CC" - CYRIUS_PIE=1
rrow x86-ELF-DCE "$CC" - CYRIUS_DCE=1
rrow x86-ELF-WX0-DCE "$CC" - CYRIUS_WX=0 CYRIUS_DCE=1
if command -v qemu-aarch64 > /dev/null 2>&1; then
  rrow aarch64-ELF "$T/a64" qemu
  rrow aarch64-ELF-WX0 "$T/a64" qemu CYRIUS_WX=0
  rrow aarch64-ELF-PIE "$T/a64" qemu CYRIUS_PIE=1
else skip="$skip qemu-aarch64(3 R rows)"; fi
if drv_runs main_riscv64; then
  rrow riscv64-ELF "$RV" rv
  rrow riscv64-ELF-WX0 "$RV" rv CYRIUS_WX=0
  rrow riscv64-ELF-PIE "$RV" rv CYRIUS_PIE=1
else skip="$skip qemu-riscv64(3 R rows)"; fi
if command -v wine > /dev/null 2>&1; then
  mkdir -p "$WP" "$WHM"
  rrow PE "$CC" wine CYRIUS_TARGET_WIN=1
else skip="$skip wine(1 R row)"; fi

# ---- S + K: the kernels --------------------------------------------------------------------------------
echo 'kernel;' > "$T/kmode"
srow x86-kernel-mb1 "$CC" elf "$T/kmode"
srow x86-kernel-mb2 "$CC" elf "$T/kmode" CYRIUS_ELF64_KERNEL=1
srow aarch64-kernel "$T/a64" elf "$T/kmode"
srow riscv64-kernel "$RV" elf "$T/kmode"
# multiboot1 enters in 32-bit protected mode: the long-mode shim of dce_kernel_compaction_boots.sh. The globals
# are declared above it, in the declaration block, so the two values are baked into the image (.data) — below the
# shim's asm statement they would be run-time stores.
cat > "$T/k86.cyr" <<'EOF'
kernel;
var KZ_HEAD: u8[64];
var KZ_VAL = 0x4B;
var KZ_BIG: u8[65536];
var KZ_B: u8 = 0x5A;
asm {
    0xFA;
    0xBC; 0x00; 0x00; 0x09; 0x00;
    0xBF; 0x00; 0x00; 0x07; 0x00;
    0xB9; 0x00; 0x10; 0x00; 0x00;
    0x31; 0xC0;
    0xFC;
    0xF3; 0xAB;
    0xC7; 0x05; 0x00; 0x00; 0x07; 0x00; 0x03; 0x10; 0x07; 0x00;
    0xC7; 0x05; 0x00; 0x10; 0x07; 0x00; 0x03; 0x20; 0x07; 0x00;
    0xC7; 0x05; 0x00; 0x20; 0x07; 0x00; 0x83; 0x00; 0x00; 0x00;
    0xC7; 0x05; 0x08; 0x20; 0x07; 0x00; 0x83; 0x00; 0x20; 0x00;
    0xC7; 0x05; 0x0C; 0x30; 0x07; 0x00; 0x00; 0x9A; 0x20; 0x00;
    0xC7; 0x05; 0x14; 0x30; 0x07; 0x00; 0x00; 0x92; 0x00; 0x00;
    0x66; 0xC7; 0x05; 0x00; 0x31; 0x07; 0x00; 0x17; 0x00;
    0xC7; 0x05; 0x02; 0x31; 0x07; 0x00; 0x00; 0x30; 0x07; 0x00;
    0x0F; 0x01; 0x15; 0x00; 0x31; 0x07; 0x00;
    0xB8; 0x00; 0x00; 0x07; 0x00;
    0x0F; 0x22; 0xD8;
    0x0F; 0x20; 0xE0;
    0x83; 0xC8; 0x20;
    0x0F; 0x22; 0xE0;
    0xB9; 0x80; 0x00; 0x00; 0xC0;
    0x0F; 0x32;
    0x0D; 0x00; 0x01; 0x00; 0x00;
    0x0F; 0x30;
    0x0F; 0x20; 0xC0;
    0x0D; 0x01; 0x00; 0x00; 0x80;
    0x0F; 0x22; 0xC0;
    0xE8; 0x00; 0x00; 0x00; 0x00;
    0x5B;
    0x83; 0xC3; 0x08;
    0x6A; 0x08;
    0x53;
    0xCB;
    0x48; 0xBC; 0x00; 0x00; 0x09; 0x00; 0x00; 0x00; 0x00; 0x00;
    0x48; 0x89; 0xE5;
}
fn putc(c): i64 {
    asm { 0x89; 0xF8; 0xBA; 0xF8; 0x03; 0x00; 0x00; 0xEE; }
    return 0;
}
fn kz_or(p, n): i64 { var t = 0; var i = 0; while (i < n) { t = t | load8(p + i); i = i + 1; } return t; }
fn main(): i64 {
    var s = "zg:";
    putc(load8(s)); putc(load8(s + 1)); putc(load8(s + 2));
    putc(KZ_VAL); putc(KZ_B);
    if (kz_or(&KZ_HEAD, 64) == 0) { putc(49); } else { putc(120); }
    if (kz_or(&KZ_BIG, 65536) == 0) { putc(50); } else { putc(120); }
    store8(&KZ_BIG + 65535, 1);
    if (load8(&KZ_BIG + 65535) == 1) { putc(51); } else { putc(120); }
    putc(10);
    return 0;
}
main();
asm {
    0xB0; 0x10;
    0xE6; 0xF4;
    0xFA; 0xF4; 0xEB; 0xFE;
}
EOF
# The aarch64 kernel: PL011 at 0x09000000, PSCI SYSTEM_OFF (mem_chunks_bare_metal_aarch64.sh).
cat > "$T/ka.cyr" <<'EOF'
kernel;
var KZ_HEAD: u8[64];
var KZ_VAL = 0x4B;
var KZ_BIG: u8[65536];
var KZ_B: u8 = 0x5A;
fn uart(c): i64 { store8(0x09000000, c); return 0; }
fn power_off(): i64 {
    asm { 0x00; 0x01; 0x80; 0xD2; 0x00; 0x80; 0xB0; 0xF2; 0x02; 0x00; 0x00; 0xD4; }
    return 0;
}
fn kz_or(p, n): i64 { var t = 0; var i = 0; while (i < n) { t = t | load8(p + i); i = i + 1; } return t; }
fn kmain(): i64 {
    var s = "zg:";
    uart(load8(s)); uart(load8(s + 1)); uart(load8(s + 2));
    uart(KZ_VAL); uart(KZ_B);
    if (kz_or(&KZ_HEAD, 64) == 0) { uart(49); } else { uart(120); }
    if (kz_or(&KZ_BIG, 65536) == 0) { uart(50); } else { uart(120); }
    store8(&KZ_BIG + 65535, 1);
    if (load8(&KZ_BIG + 65535) == 1) { uart(51); } else { uart(120); }
    power_off();
    while (1 == 1) { }
    return 0;
}
kmain();
EOF
if comp "$T/k86.bin" "$CC" "$T/k86.cyr"; then
  if command -v qemu-system-x86_64 > /dev/null 2>&1; then
    QR=0
    timeout 60 qemu-system-x86_64 -accel tcg -kernel "$T/k86.bin" -serial "file:$T/s86" -display none -no-reboot \
      -device isa-debug-exit,iobase=0xf4,iosize=0x04 > /dev/null 2>&1 || QR=$?
    OUT=$(tr -d '\n\000' < "$T/s86" 2>/dev/null || true)
    if [ "$QR" = 33 ] && [ "$OUT" = "zg:KZ123" ]; then _ok; else _bad "K x86-kernel-mb1: QEMU exit $QR, serial '$OUT' (want 33, 'zg:KZ123')"; fi
  else
    [ "${CYRIUS_REQUIRE_BOOT:-0}" = 1 ] && _bad "K x86-kernel-mb1: qemu-system-x86_64 absent but CYRIUS_REQUIRE_BOOT=1"
    skip="$skip qemu-system-x86_64(1 K row)"
  fi
else _bad "K x86-kernel-mb1: the probe did not build: $(head -c 200 "$T/e")"; fi
if comp "$T/ka.bin" "$T/a64" "$T/ka.cyr" CYRIUS_KERNEL=1; then
  if command -v qemu-system-aarch64 > /dev/null 2>&1; then
    QR=0
    timeout 60 qemu-system-aarch64 -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot \
      -serial "file:$T/sa" -kernel "$T/ka.bin" > /dev/null 2>&1 || QR=$?
    OUT=$(tr -d '\r\n\000' < "$T/sa" 2>/dev/null || true)
    if [ "$OUT" = "zg:KZ123" ]; then _ok; else _bad "K aarch64-kernel: serial '$OUT' (QEMU exit $QR), want 'zg:KZ123'"; fi
  else
    [ "${CYRIUS_REQUIRE_BOOT:-0}" = 1 ] && _bad "K aarch64-kernel: qemu-system-aarch64 absent but CYRIUS_REQUIRE_BOOT=1"
    skip="$skip qemu-system-aarch64(1 K row)"
  fi
else _bad "K aarch64-kernel: the probe did not build: $(head -c 200 "$T/e")"; fi
# multiboot2: QEMU's -kernel loads multiboot1 only — the value bytes are in .data, the zero ones are not in the file.
if comp "$T/k2.bin" "$CC" "$T/k86.cyr" CYRIUS_ELF64_KERNEL=1; then
  set -- $(sect "$T/k2.bin" .data) $(sect "$T/k2.bin" .bss)
  doff=${2:-0}; dsz=${3:-0}; bsz=${6:-0}
  if [ "$((0x$bsz))" -lt 65536 ]; then _bad "K x86-kernel-mb2: .bss is 0x$bsz B, want >= 65536"
  elif ! od -An -tx1 -j "$((0x$doff))" -N "$((0x$dsz))" "$T/k2.bin" | tr -s ' \n' ' ' | grep -q ' 4b 00 00 00 00 00 00 00 '; then
    _bad "K x86-kernel-mb2: .data (0x$doff, 0x$dsz B) does not hold KZ_VAL's bytes"
  else _ok; fi
else _bad "K x86-kernel-mb2: the probe did not build: $(head -c 200 "$T/e")"; fi

# ---- S + D: shared; -----------------------------------------------------------------------------------
echo 'shared;' > "$T/smode"
srow x86-shared "$CC" elf "$T/smode"
cat > "$T/so.cyr" <<'EOF'
shared;
var sz_head: u8[64];
var sz_val = 0x1122334455667788;
var sz_big: u8[65536];
var sz_b: u8 = 7;
fn sz_or(p, n): i64 { var t = 0; var i = 0; while (i < n) { t = t | load8(p + i); i = i + 1; } return t; }
fn zprobe(): i64 {
    var s = "sz-string";
    if (load8(s) != 115) { return 1; }
    if (sz_or(&sz_head, 64) != 0) { return 3; }
    if (sz_or(&sz_big, 65536) != 0) { return 4; }
    if (sz_val != 0x1122334455667788) { return 5; }
    if (sz_b != 7) { return 6; }
    store8(&sz_big + 65535, 1);
    if (load8(&sz_big + 65535) != 1) { return 8; }
    return 42;
}
EOF
cat > "$T/host.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/mmap.cyr"
include "lib/dynlib.cyr"
include "lib/fnptr.cyr"
fn host_run(): i64 {
    alloc_init();
    if (dynlib_bootstrap_cpu_features() != 0) { return 10; }
    var h = dynlib_open("./zg.so");
    if (h == 0) { return 11; }
    if (dynlib_init(h) != 0) { return 12; }
    var f = dynlib_sym(h, "zprobe");
    if (f == 0) { return 13; }
    return fncall0(f);
}
syscall(60, host_run());
EOF
if comp "$T/zg.so" "$CC" "$T/so.cyr" && comp "$T/host" "$CC" "$T/host.cyr"; then
  x=0; (cd "$T" && timeout 60 ./host > /dev/null 2>&1) || x=$?
  if [ "$x" = 42 ]; then _ok; else _bad "D shared: the dlopened probe returns $x, want 42 (10-13 the loader, 3-4 a zero global, 5-6 a value, 8 the write)"; fi
else _bad "D shared: the object or its host did not build: $(head -c 200 "$T/e")"; fi

# ---- O: object; -----------------------------------------------------------------------------------------
cat > "$T/oa.cyr" <<'EOF'
object;
var oa_buf: u8[65536];
var oa_val = 30;
fn oa_get(): i64 { store8(&oa_buf + 65535, 2); return oa_val + load8(&oa_buf + 65535) + load8(&oa_buf + 7); }
EOF
cat > "$T/ob.cyr" <<'EOF'
object;
var ob_buf: u8[4096];
var ob_val = 10;
var ob_tail = 0;
var r = oa_get() + ob_val + load8(&ob_buf + 4095) + ob_tail;
syscall(60, r);
EOF
if comp "$T/oa.o" "$CC" "$T/oa.cyr" && comp "$T/ob.o" "$CC" "$T/ob.cyr"; then
  set -- $(sect "$T/oa.o" .data) $(sect "$T/oa.o" .bss)
  dsz=${3:-0}; btyp=${4:-none}; bsz=${6:-0}
  if [ "$btyp" != NOBITS ] || [ "$((0x$bsz))" -lt 65536 ]; then _bad "O object: no NOBITS .bss of >= 65536 B ($btyp 0x$bsz)"
  elif [ "$((0x$dsz))" -ge 4096 ]; then _bad "O object: .data is 0x$dsz B — the zero buffer is in it"
  else _ok; fi
  x=0; "$T/cyrld" -o "$T/oab" "$T/ob.o" "$T/oa.o" > "$T/ld.out" 2>&1 || x=$?
  if [ "$x" != 0 ]; then _bad "O cyrld: the link failed (rc $x): $(head -c 200 "$T/ld.out")"
  else
    chmod +x "$T/oab"; x=0; timeout 60 "$T/oab" > /dev/null 2>&1 || x=$?
    if [ "$x" = 42 ]; then _ok; else _bad "O cyrld: the linked program exits $x, want 42"; fi
  fi
  if command -v cc > /dev/null 2>&1; then
    printf 'extern long oa_get(void);\nextern void _cyrius_init(void);\nint main(void) { _cyrius_init(); return (int)oa_get(); }\n' > "$T/c.c"
    x=0; cc -no-pie -o "$T/cab" "$T/c.c" "$T/oa.o" > "$T/cc.out" 2>&1 || x=$?
    if [ "$x" != 0 ]; then _bad "O cc: the link failed: $(head -c 200 "$T/cc.out")"
    else x=0; timeout 60 "$T/cab" > /dev/null 2>&1 || x=$?; if [ "$x" = 32 ]; then _ok; else _bad "O cc: the C host exits $x, want 32"; fi; fi
  else skip="$skip cc(1 O row)"; fi
else _bad "O object: a unit did not build: $(head -c 200 "$T/e")"; fi

# ---- L: a zero global larger than the output cap -------------------------------------------------------
printf 'var big[140000000];\nvar lv = 40;\nfn lr(): i64 { store8(&big + 1119999999, 2); return lv + load8(&big + 1119999999); }\nsyscall(60, lr());\n' > "$T/l.cyr"
if comp "$T/l.bin" "$CC" "$T/l.cyr"; then
  x=0; timeout 60 "$T/l.bin" > /dev/null 2>&1 || x=$?
  if [ "$(wc -c < "$T/l.bin")" -ge 16384 ]; then _bad "L: the image is $(wc -c < "$T/l.bin") B, want < 16384"
  elif [ "$x" != 42 ]; then _bad "L: the image exits $x, want 42"
  else _ok; fi
else _bad "L: a 1.12 GB zero global did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"; fi

# ---- M + N: the memory bound ----------------------------------------------------------------------------
cat > "$T/huge.cyr" <<'EOF'
var zh: u8[1500000000];
var zh2: u8[1500000000];
var zt = 0;
fn run(): i64 {
    zt = 42;
    store8(&zh2 + 1499999999, 5);
    if (load8(&zh2 + 1499999999) != 5) { return 3; }
    return zt;
}
syscall(60, run());
EOF
cat > "$T/near.cyr" <<'EOF'
var zh: u8[1000000000];
var zh2: u8[1000000000];
var zt = 0;
fn run(): i64 {
    zt = 40;
    store8(&zh2 + 999999999, 2);
    store8(&zh, 1);
    if (load8(&zh2 + 999999999) != 2) { return 3; }
    if (load8(&zh) != 1) { return 5; }
    if (&zh2 < &zh + 1000000000) { return 7; }
    return zt + load8(&zh2 + 999999999);
}
syscall(60, run());
EOF
# mrow <label> <compiler> <prefix-file|-> [VAR=val ...] — huge.cyr is refused: rc 1, no output, the line with the
# target's limit ($ML), both named
ML=2147483647
mrow() {
  lbl=$1; c=$2; pre=$3; shift 3
  if [ "$pre" = - ]; then cp "$T/huge.cyr" "$T/m.cyr"; else cat "$pre" "$T/huge.cyr" > "$T/m.cyr"; fi
  comp "$T/m.bin" "$c" "$T/m.cyr" "$@" || true
  if [ "$(cat "$T/rc")" != 1 ]; then _bad "M $lbl: rc $(cat "$T/rc"), want 1 (code and globals of 3 GB): $(head -c 200 "$T/e")"
  elif [ -s "$T/m.bin" ]; then _bad "M $lbl: refused, but wrote $(wc -c < "$T/m.bin") B of output"
  elif ! grep -q "^error: globals too large ([0-9]*/$ML bytes of memory)$" "$T/e"; then
    _bad "M $lbl: the refusal line (limit $ML) is missing: $(head -c 200 "$T/e")"
  elif ! grep -q "^    1500000000 bytes: zh$" "$T/e" || ! grep -q "^    1500000000 bytes: zh2$" "$T/e"; then
    _bad "M $lbl: the two arrays are not named: $(head -c 300 "$T/e")"
  else _ok; fi
}
mrow x86-ELF "$CC" -
mrow x86-ELF-WX0 "$CC" - CYRIUS_WX=0
mrow x86-ELF-PIE "$CC" - CYRIUS_PIE=1
mrow x86-shared "$CC" "$T/smode"
echo 'object;' > "$T/omode"
mrow x86-object "$CC" "$T/omode"
ML=1996488704
mrow PE "$CC" - CYRIUS_TARGET_WIN=1
mrow EFI "$CC" - CYRIUS_TARGET_EFI=1
ML=2147483647
mrow x86-Mach-O "$CC" - CYRIUS_MACHO=1
mrow x86-kernel-mb1 "$CC" "$T/kmode"
mrow x86-kernel-mb2 "$CC" "$T/kmode" CYRIUS_ELF64_KERNEL=1
mrow aarch64-ELF "$T/a64" -
mrow aarch64-ELF-WX0 "$T/a64" - CYRIUS_WX=0
mrow aarch64-ELF-PIE "$T/a64" - CYRIUS_PIE=1
mrow riscv64-ELF "$RV" -
mrow riscv64-ELF-WX0 "$RV" - CYRIUS_WX=0
mrow riscv64-ELF-PIE "$RV" - CYRIUS_PIE=1
mrow arm64-Mach-O "$T/a64" - CYRIUS_MACHO_ARM=1
mrow aarch64-kernel "$T/a64" "$T/kmode"
mrow riscv64-kernel "$RV" "$T/kmode"
# a failed compile prints its error, not the bound
{ cat "$T/huge.cyr"; echo 'fn bad( { return 1; }'; } > "$T/merr.cyr"
comp "$T/merr.bin" "$CC" "$T/merr.cyr" || true
if [ "$(cat "$T/rc")" != 1 ] || ! grep -q "expected identifier" "$T/e" || grep -q "globals too large" "$T/e"; then
  _bad "M error: want rc 1 and only the syntax error, got rc $(cat "$T/rc"): $(head -c 300 "$T/e")"
else _ok; fi
# nrow <label> <compiler> <runner: -|qemu|rv|wine> [VAR=val ...] — near.cyr builds and exits 42
nrow() {
  lbl=$1; c=$2; run=$3; shift 3
  if ! comp "$T/n.bin" "$c" "$T/near.cyr" "$@"; then _bad "N $lbl: 2.0 GB of zero globals did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"; return; fi
  x=0
  case $run in
    -) timeout 60 "$T/n.bin" > /dev/null 2>&1 || x=$? ;;
    qemu) timeout 120 qemu-aarch64 "$T/n.bin" > /dev/null 2>&1 || x=$? ;;
    rv) timeout 120 "$(drv main_riscv64 runs)" "$T/n.bin" > /dev/null 2>&1 || x=$? ;;
    wine) cp "$T/n.bin" "$T/n.exe"; (cd "$T" && env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine ./n.exe > /dev/null 2>&1) || x=$? ;;
  esac
  if [ "$x" = 42 ]; then _ok; else _bad "N $lbl: exits $x, want 42 (3 / 5 a write lost, 7 the arrays overlap)"; fi
}
nrow x86-ELF "$CC" -
nrow x86-ELF-PIE "$CC" - CYRIUS_PIE=1
if command -v qemu-aarch64 > /dev/null 2>&1; then nrow aarch64-ELF-PIE "$T/a64" qemu CYRIUS_PIE=1
else skip="$skip qemu-aarch64(1 N row)"; fi
if drv_runs main_riscv64; then nrow riscv64-ELF-PIE "$RV" rv CYRIUS_PIE=1
else skip="$skip qemu-riscv64(1 N row)"; fi

# ---- W: PE's limit is the largest image Windows loads ------------------------------------------------------
# wprog <N> — one N-byte zero array and a zero scalar, both ends written (exit 42). N = 1996472296 makes the PE's
# SizeOfImage 0x77000000 exactly: .rdata from RVA 0x3000 holds N + the scalar + the 16-byte gap, .reloc's page
# follows.
wprog() {
  printf 'var zh: u8[%d];\nvar zt = 0;\nfn run(): i64 {\n    zt = 40;\n    store8(&zh + %d, 2);\n    store8(&zh, 1);\n    if (load8(&zh + %d) != 2) { return 3; }\n    if (load8(&zh) != 1) { return 5; }\n    return zt + load8(&zh + %d);\n}\nsyscall(60, run());\n' \
    "$1" $(($1 - 1)) $(($1 - 1)) $(($1 - 1)) > "$T/w.cyr"
}
wprog 1996472296
if ! comp "$T/w.exe" "$CC" "$T/w.cyr" CYRIUS_TARGET_WIN=1; then
  _bad "W PE: SizeOfImage 0x77000000 did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"
else
  soi=$(u32 "$T/w.exe" $(( $(u32 "$T/w.exe" 60) + 24 + 56 )))
  if [ "$soi" != 1996488704 ]; then _bad "W PE: SizeOfImage is $soi, want 1996488704 (0x77000000) — the row's N no longer reaches the limit"
  elif command -v wine > /dev/null 2>&1; then
    mkdir -p "$WP" "$WHM"; x=0
    (cd "$T" && env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
      WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine ./w.exe > /dev/null 2>&1) || x=$?
    if [ "$x" = 42 ]; then _ok; else _bad "W PE: SizeOfImage 0x77000000 exits $x under wine, want 42"; fi
  else skip="$skip wine(1 W row)"; fi
fi
wprog 1996472297
for wv in CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1; do
  comp "$T/w2.exe" "$CC" "$T/w.cyr" "$wv" || true
  if [ "$(cat "$T/rc")" != 1 ] || [ -s "$T/w2.exe" ]; then _bad "W $wv: SizeOfImage 0x77001000 not refused (rc $(cat "$T/rc"), $(wc -c < "$T/w2.exe") B)"
  elif ! grep -q "^error: globals too large (1996492800/1996488704 bytes of memory)$" "$T/e" \
    || ! grep -q "the largest Windows loads" "$T/e"; then _bad "W $wv: the refusal does not name the limit: $(head -c 300 "$T/e")"
  else _ok; fi
done

# ---- G: the guide's adjacency examples --------------------------------------------------------------------
printf 'var a: u8 = 0;\nvar b: u8 = 0;\nvar c: u8 = 1;\nvar d: u8 = 0;\nvar r = 0;\nif (&b - &a == 1) { r = r + 1; }\nif (&d - &c != 1) { r = r + 2; }\nsyscall(60, r + 40);\n' > "$T/gd.cyr"
# grow <label> <compiler> <runner: -|qemu|rv|wine> [VAR=val ...] — gd.cyr exits 43 (1: b at &a + 1, 2: d not at &c + 1)
grow() {
  lbl=$1; c=$2; run=$3; shift 3
  if ! comp "$T/gd.bin" "$c" "$T/gd.cyr" "$@"; then _bad "G $lbl: the guide's example did not build (rc $(cat "$T/rc")): $(head -c 200 "$T/e")"; return; fi
  x=0
  case $run in
    -) timeout 60 "$T/gd.bin" > /dev/null 2>&1 || x=$? ;;
    qemu) timeout 120 qemu-aarch64 "$T/gd.bin" > /dev/null 2>&1 || x=$? ;;
    rv) timeout 120 "$(drv main_riscv64 runs)" "$T/gd.bin" > /dev/null 2>&1 || x=$? ;;
    wine) cp "$T/gd.bin" "$T/gd.exe"; (cd "$T" && env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 120 wine ./gd.exe > /dev/null 2>&1) || x=$? ;;
  esac
  if [ "$x" = 43 ]; then _ok; else _bad "G $lbl: exits $x, want 43 (40 + 1: b at &a + 1, + 2: d not at &c + 1)"; fi
}
grow x86-ELF "$CC" -
if command -v qemu-aarch64 > /dev/null 2>&1; then grow aarch64-ELF "$T/a64" qemu
else skip="$skip qemu-aarch64(1 G row)"; fi
if drv_runs main_riscv64; then grow riscv64-ELF "$RV" rv
else skip="$skip qemu-riscv64(1 G row)"; fi
if command -v wine > /dev/null 2>&1; then mkdir -p "$WP" "$WHM"; grow PE "$CC" wine CYRIUS_TARGET_WIN=1
else skip="$skip wine(1 G row)"; fi

if [ "$fail" -ne 0 ]; then echo "FAIL zero_globals_memory_only: $fail of $((fail + pass)) rows"; exit 1; fi
if [ -n "$skip" ]; then echo "SKIP zero_globals_memory_only: $pass rows green; not run (tool absent):$skip"; exit 77; fi
[ "$pass" -eq 71 ] || { echo "FAIL zero_globals_memory_only: $pass rows ran, want 71"; exit 1; }
echo "PASS zero_globals_memory_only: $pass rows — the zero globals are memory only on every writer (x86 / aarch64 / riscv64 ELF incl. W^X off, PIE, DCE; PE, EFI; both Mach-O; the four kernels; shared; object;): the issue's zbuf is no larger than nobuf, the probes read zeros and keep their values, the kernels boot, the .so loads, the objects link; code and globals of 2 GiB of memory are refused on every writer (PE / EFI: SizeOfImage over 0x77000000), 2.0 GB builds and runs; the guide's adjacency examples hold"
exit 0
