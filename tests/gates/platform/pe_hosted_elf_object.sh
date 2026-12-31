#!/bin/sh
# pe_hosted_elf_object.sh — 6.6.10. The Windows-hosted compiler emits an ELF object (`object;`
# with CYRIUS_TARGET_WIN=0) byte-identical to the Linux one, and EMITELF_OBJ uses no raw brk.
# 6.7.21 (a31): and in every output mode it writes the program cycc writes for that target — its
# ELF, Mach-O and UEFI images equal the Linux compiler's, stdlib included (rows 3 – 6).
# 6.7.21 (a35): and under every other knob that shapes cycc's image it writes cycc's bytes (rows 9 – 13).
#
# THE BUG. EMITELF_OBJ (src/backend/x86/fixup.cyr) extended brk for its scratch tables, on the
# stale premise "Compiler has no alloc()". It was the last raw brk in shared x86 code:
#   - brk is ENOSYS on Windows, and the path IS reachable there — main_win.cyr accepts
#     `object;` and CYRIUS_TARGET_WIN=0 makes cycc.exe emit ELF — so every such compile died
#     with "error: EMITELF_OBJ could not extend brk for its scratch tables" (wine AND real cass);
#   - building the x86 Mach-O compiler (CYRIUS_MACHO=1 < src/main_x86_macho.cyr) printed the
#     syscall-12 "not routed" warning twice (the path is DCE-live there, never run).
# THE FIX. `alloc(scratch_need)` plus a zero check. CHANGELOG [6.6.10]
#
# ROWS
#   1  x86 Mach-O compiler build: zero "syscall 12 not routed" warnings (was 2). No wine needed.
#   2  source pin: no SYS_BRK / syscall(12 anywhere in src/backend/x86/fixup.cyr.
#   3  under wine (SKIP without it): the PE compiler built FROM SOURCE, run with
#      CYRIUS_TARGET_WIN=0 over the object fixtures in tests/fixtures/linker/ (floor 6), exits 0 and
#      writes an .o byte-identical to the Linux compiler's for the same fixture. The Linux .o
#      must itself be an ELF relocatable (anti-vacuous: two empty files are equal too). anchor.cyr
#      declares the args anchor, so its .o carries the anchor's symbol (6.7.21, a27: EMITELF_OBJ's
#      symbol table is shared by both hosts) — its Linux .o must name `_args_sp0`. stdlib_obj.cyr
#      includes the stdlib (6.7.21, a31): its arms follow the compiler's predefines, so its .o
#      matches only when cycc.exe's ELF mode predefines CYRIUS_TARGET_LINUX as cycc does, and both
#      .o files name the stdlib's `_args_sp0`. (anchor.cyr declares the anchor itself, which is why
#      the predefine bug stayed green here.)
#   4  under wine: the ELF EXECUTABLE — the a31 filing's repro, verbatim (lib/io.cyr's getenv):
#      cycc.exe with CYRIUS_TARGET_WIN=0 writes the Linux compiler's image byte for byte, and it
#      prints `hi` and `home` and exits 7 (the Windows arm's getenv answered unset: no `home`).
#      Anti-vacuous: the Linux build prints the same.
#   5  under wine: the x86 Mach-O mode (CYRIUS_MACHO=1) writes the Linux compiler's Mach-O of the
#      same source — CYRIUS_TARGET_MACOS, SysV codegen and the landing's r15 park — where it wrote
#      one built from the Windows stdlib arms with Win64 codegen ("syscall 61465 not routed").
#      And (6.7.21's a36) two formats named at once — every pair of the PE (CYRIUS_TARGET_WIN=1 /
#      CYRIUS_TARGET_EFI=1), Mach-O (CYRIUS_MACHO=1) and agnos (CYRIUS_TARGET_AGNOS=1) families, the PE
#      named by both of its knobs, and all three — are refused by cycc AND cycc.exe before the
#      compile: rc 1, no output, stderr exactly the one line naming the knobs. They built rc 0 from
#      three precedences (cycc's `CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1` Mach-O, from the Windows arms
#      with Win64 codegen, exited 139 on ach; an agnos knob beside PE or Mach-O changed that image),
#      and a31 made cycc.exe mirror each. The controls: CYRIUS_TARGET_WIN=1 alone, CYRIUS_TARGET_WIN=0
#      beside CYRIUS_MACHO=1 (WIN=0 names no format) and CYRIUS_TARGET_WIN=1 with CYRIUS_TARGET_EFI=1
#      (one format, a UEFI PE: its image is CYRIUS_TARGET_EFI=1's) still build, cycc.exe's == cycc's.
#   6  under wine: the UEFI mode (CYRIUS_TARGET_EFI=1) writes the Linux compiler's image of
#      programs/efi_probe.cyr (the landing's ImageHandle / SystemTable save, `_x86_landing`).
#   7  under wine: a UEFI program defining `fn efi_main(handle, st)` — cycc.exe's image calls it
#      as the Linux compiler's does (`_x86_efi_main_call`); it had no trampoline (6.7.21).
#   8  under wine: a `kernel;` program with initialized globals, in the ELF mode, the UEFI mode and
#      the default PE mode — the program (its boot shim) before the gvar inits, as src/main.cyr
#      orders it in every mode; cycc.exe emitted the gvar inits first in every mode (6.7.21). Each
#      case's Linux image is built under the same env as cycc.exe's (CYRIUS_TARGET_WIN=0 is cycc's
#      default ELF), so the cases differ only in the env string.
#   9  under wine (6.7.21's a35): the a35 filing's repro, verbatim — with CYRIUS_TARGET_WIN=0 plus
#      CYRIUS_TARGET_AGNOS=1 / CYRIUS_PIE=1 / CYRIUS_KERNEL=1 (± CYRIUS_KERNEL_BASE) cycc.exe writes
#      cycc's agnos ELF / ET_DYN / kernel image byte for byte; it read none of the knobs and wrote the
#      plain 75,552 B Linux ELF, rc 0, in every case.
#  10  under wine: a format named alone picks it, as on cycc — CYRIUS_TARGET_AGNOS=1 without
#      CYRIUS_TARGET_WIN writes cycc's agnos ELF (with no format named cycc.exe writes PE).
#  11  under wine: CYRIUS_KERNEL=1 in cycc.exe's PE mode writes what cycc's CYRIUS_TARGET_WIN=1 build
#      writes; `--pie` in the ELF mode; a `kernel;` source's PIE (ELF), CYRIUS_ELF64_KERNEL=1 and
#      CYRIUS_KERNEL_BASE in the ELF mode.
# 11b  under wine (6.7.21's a39): PIE beside a PE output is refused before the compile — CYRIUS_PIE=1 or
#      `--pie` with CYRIUS_TARGET_WIN=1 / CYRIUS_TARGET_EFI=1 (a `kernel;` source and CYRIUS_KERNEL=1 no
#      exception), by cycc AND cycc.exe under the same environment: rc 1, no output, stderr exactly the
#      one line naming both, the same line from both; and by cycc.exe with no format named (its default
#      PE; cycc's default is an ELF, row 11's pie-* rows), naming "the default PE output". Each row is
#      anti-vacuous: the same environment without the PIE knob builds, rc 0 (cycc; cycc.exe for its
#      default rows). Through the a35 lane these were byte-equality rows: cycc's CYRIUS_TARGET_WIN=1
#      PIE image — rip-relative code in the fixed-base PE layout — faulted at load (wine: a page fault
#      on write; cass: 0xC0000005), rc 0, and cycc.exe wrote it byte for byte. ELF PIE (row 9's pie-ELF,
#      row 11's pie-flag-ELF / pie-kernel-src-ELF) still equals cycc's.
#  12  under wine: the codegen knobs — CYRIUS_FRAMETRIM=0, CYRIUS_RELOADELIM=0, CYRIUS_REGALLOC_PICKER_CAP=0,
#      CYRIUS_REGALLOC_AUTO_CAP=0, CYRIUS_IR=3 and its CYRIUS_FOLD_OFF / CYRIUS_LASE_OFF / CYRIUS_DCE_CAP
#      / CYRIUS_DSE_CAP (PE), three of them in the ELF mode — and CYRIUS_IR=2's dump (stderr and image
#      equal to cycc's, with CYRIUS_TYPE_CHECK=1 set: its read in pass 2 overwrote the IR pointer this
#      fork held, so it dumped nothing). Every row 9 – 12 case is anti-vacuous: cycc's image with the
#      knob differs from cycc's without it, same mode (floor 25 cases).
#  13  static, no wine: every CYRIUS_* name src/main.cyr passes to `_env_var_is_1` / `_env_var_is_0` /
#      `_read_env` / `_env_decimal` is passed to one of them in src/main_win.cyr too, and every shared
#      `_x86_*` helper main.cyr's top level calls is called there; CYRIUS_PROF (timings on stderr) is
#      the one exemption, by name.
# MUTATION (6.6.10, built and run): restore the brk pair → row 1 reports 2 warnings, row 2
# names the line, row 3 fails every fixture with the brk error — RED on all three.
# MUTATION (6.7.21, a31, built and run): src/main_win.cyr's predefines back to the unconditional
# CYRIUS_TARGET_WIN before the format switches → row 3 fails stdlib_obj (no `_args_sp0`), row 4
# prints no `home` and differs from the Linux image, row 5 differs — RED. The landing back to its
# two inline lines (no `_x86_landing`) → rows 4 – 6 differ — RED. The `_x86_efi_main_call` call
# dropped from src/main_win.cyr → row 7 RED; its gvar inits back before the program in every mode
# → row 8 RED on every mode. 6.7.21 review fixes, built and run: the kmode order applied only
# outside the default PE mode (its two `_init_km == 1` tests ANDed with `(_TARGET_PE == 0 ||
# _TARGET_EFI_APPLICATION == 1)`) → row 8's kernel-PE case RED, its ELF and UEFI cases green;
# (Row 5's pair parity, which a `_win_pe = 0` mutation turned RED here, is a36's refusal since.)
# MUTATION (6.7.21, a36, a scratch copy of the tree, cycc and cycc.exe built from it): the
# `_x86_formats_exclusive` calls dropped from src/main.cyr and src/main_win.cyr -> all 14 row 5 pair
# rows RED (rc 0 with an image, or rc 1 at the first kernel32 route's error — never the one line);
# the controls green. The call dropped from src/main_win.cyr alone -> its 7 cycc.exe pair rows
# and row 13 (`_x86_formats_exclusive()`) RED, cycc's 7 green.
# MUTATION (6.7.21, a35, each a scratch copy of the tree, cycc.exe built from it and the gate run):
#   the CYRIUS_TARGET_AGNOS read (`_win_agnos = 0`)     -> agnos-ELF, agnos-alone, row 13 RED
#   `_TARGET_AGNOS = _win_agnos` deleted                 -> agnos-ELF, agnos-alone RED (83,848 B: no park)
#   the CYRIUS_PIE read deleted                          -> pie-ELF, pie-kernel-src-ELF, row 13 RED
#   both --pie arms deleted                              -> pie-flag-ELF RED
#   (a35's pie-PE / pie-flag-PE / pie-kernel-src-PE byte-equality rows are row 11b's refusals since a39)
# MUTATION (6.7.21, a39, a scratch copy of the tree, cycc and cycc.exe built from it, the gate run):
#   both `_x86_pe_pie_refused` calls dropped (src/main.cyr, src/main_win.cyr) -> all 19 row 11b legs RED
#   (rc 0: the 114,176 B PIE-mode PE, the 1,536 B UEFI image, a `kernel;` source's 2,560 B PE)
#   the call dropped from src/main_win.cyr alone -> row 11b's 11 cycc.exe legs RED (cycc's 8 green) and
#   row 13 RED (`_x86_pe_pie_refused()` is not called in main_win.cyr)
#   the CYRIUS_KERNEL read deleted                       -> kernel-ELF, kernel-base-ELF, kernel-PE, row 13 RED
#   the CYRIUS_KERNEL_BASE store deleted                 -> kernel-base-ELF, kernel-base-src RED
#   the CYRIUS_FRAMETRIM read deleted                    -> frametrim-PE, frametrim-ELF, row 13 RED
#   the CYRIUS_RELOADELIM read deleted                   -> reloadelim-PE, reloadelim-ELF, row 13 RED
#   the CYRIUS_ELF64_KERNEL read deleted                 -> elf64-kernel-src, row 13 RED
#   the `_x86_regalloc_knobs()` call deleted             -> picker-cap-PE, auto-cap-PE, row 13 RED
#   `_x86_ir_passes` back to the fork's analysis-only block -> the six ir3 cases, row 13 RED
#   `_x86_ir_mode` back to the held pointer              -> ir2-dump (2 lines, not 21,608), row 13 RED
# HARDWARE: measured on real cass at 6.6.10 (cycc.exe, CYRIUS_TARGET_WIN=0, object; → .o
# identical to Linux); wine is the local approximation. 6.7.21 (a31), on cass: cycc.exe's ELF of
# the repro, stdlib_obj's .o, the repro's Mach-O (CYRIUS_MACHO=1) and efi_probe's UEFI image are
# the Linux compiler's byte for byte; that ELF prints `hi` / `home`, rc 7, on Linux, and that
# Mach-O prints the same on ach (real Intel macOS), where the pre-fix cycc.exe's Mach-O exited 139.
# 6.7.21 (a36), on cass: cycc.exe refuses row 5's seven format pairs (rc 1, 0 B written, stderr the one
# line) where the pre-fix cycc.exe wrote a 118,784 B Mach-O (WIN + MACHO, and all three), an 81,920 B
# Mach-O (AGNOS + MACHO) and a 114,688 B PE (AGNOS + WIN), rc 0, or stopped at a kernel32 route (EFI);
# the controls' images (MACHO, AGNOS, WIN=0, WIN, EFI, WIN + EFI, WIN=0 + MACHO) are cycc's byte for
# byte, and cycc.exe -> c2.exe -> c3.exe there is a fixpoint equal to the cross-built cycc.exe.
# 6.7.21 (a39), on cass: the pre-fix cycc.exe with CYRIUS_PIE=1 wrote the 114,176 B PE rc 0, and it exited
# -1073741819 (0xC0000005) at load; the fixed cycc.exe (self-built there: cycc.exe -> c2.exe -> c3.exe, a
# fixpoint equal to the cross-built one) refuses CYRIUS_PIE=1 / --pie with no format named, beside
# CYRIUS_TARGET_WIN=1 (both) and CYRIUS_TARGET_EFI=1, and a `kernel;` source's — rc 1, 0 B, stderr the
# Linux compilers' line byte for byte; the plain PE (prints `hi` / `home`, rc 7), CYRIUS_TARGET_WIN=0's
# PIE (env and flag), CYRIUS_MACHO=1 / CYRIUS_TARGET_AGNOS=1 with CYRIUS_PIE=1 and the UEFI image are
# cycc's byte for byte, and `--version` under CYRIUS_PIE=1 answers.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL pe_hosted_elf_object: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL pe_hosted_elf_object: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix, and wine's own HOME / XDG_CACHE_HOME, under $T — never the user's
# ~/.wine or ~/.cache (a fresh prefix writes $HOME/.cache: mesa shader caches). The EXIT
# teardown stops THIS prefix's wineserver and removes its server dir
# (/tmp/.wine-<uid>/server-<dev>-<ino>), which `wineserver -k` leaves behind. CHANGELOG [6.6.17]
WP="$T/wp"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# ── row 1: the x86 Mach-O compiler builds without the brk warning ──────────────────────────
CYRIUS_MACHO=1 "$CC" < src/main_x86_macho.cyr > "$T/mx" 2> "$T/mx.err"
if [ ! -s "$T/mx" ]; then _bad "the x86 Mach-O compiler did not build"; sed -n 1,3p "$T/mx.err"
else
  n=$(grep -c 'syscall 12 not routed' "$T/mx.err" || true)
  if [ "$n" -ne 0 ]; then _bad "building the x86 Mach-O compiler warns about an unrouted brk $n time(s)"; else pass=$((pass + 1)); fi
fi

# ── row 2: no raw brk left in the x86 fixup ────────────────────────────────────────────────
if grep -nE 'SYS_BRK|syscall\(12[,)]' src/backend/x86/fixup.cyr > "$T/brk"; then _bad "src/backend/x86/fixup.cyr uses a raw brk again: $(head -1 "$T/brk")"; else pass=$((pass + 1)); fi

# ── row 3: the Windows-hosted compiler's ELF-object path ──────────────────────────────────
if ! command -v wine > /dev/null 2>&1; then
  echo "  SKIP row 3: wine absent — the Windows-hosted object path is covered only by the cass measurement"
  GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
  CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$T/cycc.exe" 2> "$T/pe.err"
  if [ ! -s "$T/cycc.exe" ]; then _bad "the PE compiler did not build"; grep -m3 '^error' "$T/pe.err"
  else
    export WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
    nfx=0
    nan=0
    for fx in tests/fixtures/linker/*.cyr; do
      grep -q '^object;' "$fx" || continue
      nfx=$((nfx + 1))
      b=$(basename "$fx" .cyr)
      "$CC" < "$fx" > "$T/$b.lin.o" 2> /dev/null
      if [ "$(head -c 4 "$T/$b.lin.o" | od -An -tx1 | tr -d ' ')" != "7f454c46" ] || [ "$(od -An -tu1 -j16 -N1 "$T/$b.lin.o" | tr -d ' ')" != "1" ]; then
        _bad "$b: the Linux compiler's output is not an ELF relocatable (anti-vacuous)"; continue
      fi
      if [ "$b" = anchor ] || [ "$b" = stdlib_obj ]; then
        nan=$((nan + 1))
        if ! grep -q _args_sp0 "$T/$b.lin.o"; then
          _bad "$b: the Linux .o names no _args_sp0 (the args anchor's symbol, 6.7.21)"; continue
        fi
      fi
      rc=0; CYRIUS_TARGET_WIN=0 wine "$T/cycc.exe" < "$fx" > "$T/$b.pe.o" 2> "$T/$b.pe.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "$b: cycc.exe (CYRIUS_TARGET_WIN=0) rc $rc — $(grep -m1 '^error' "$T/$b.pe.err")"
      elif [ "$b" = stdlib_obj ] && ! grep -q _args_sp0 "$T/$b.pe.o"; then
        _bad "stdlib_obj: the Windows-hosted .o names no _args_sp0 — its ELF mode compiled the stdlib's Windows arms (a31)"
      elif ! cmp -s "$T/$b.lin.o" "$T/$b.pe.o"; then _bad "$b: the Windows-hosted .o differs from the Linux .o"
      else pass=$((pass + 1)); fi
    done
    [ "$nfx" -ge 6 ] || _bad "only $nfx object fixtures under tests/fixtures/linker (floor 6)"
    [ "$nan" -eq 2 ] || _bad "the anchor fixtures anchor.cyr and stdlib_obj.cyr: $nan of 2 found"

    # ── row 4: the ELF executable, stdlib included — the a31 filing's repro, verbatim ──────────
    cat > "$T/h.cyr" <<'XH'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
print("hi\n", 3); var e = getenv("HOME"); if (e != 0) { print("home\n", 5); } syscall(SYS_EXIT, 7);
XH
    printf 'hi\nhome\n' > "$T/h.want"
    "$CC" < "$T/h.cyr" > "$T/h.lin" 2> /dev/null && chmod +x "$T/h.lin"
    rc=0; "$T/h.lin" > "$T/h.lin.out" 2> /dev/null || rc=$?
    if [ "$rc" -ne 7 ] || ! cmp -s "$T/h.lin.out" "$T/h.want"; then
      _bad "the repro's Linux build: rc $rc, stdout '$(tr '\n' ' ' < "$T/h.lin.out")' (anti-vacuous: want 'hi home', rc 7)"
    else
      rc=0; CYRIUS_TARGET_WIN=0 wine "$T/cycc.exe" < "$T/h.cyr" > "$T/h.elf" 2> "$T/h.elf.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "the repro: cycc.exe (CYRIUS_TARGET_WIN=0) rc $rc — $(grep -m1 '^error' "$T/h.elf.err")"
      else
        chmod +x "$T/h.elf"
        rc=0; "$T/h.elf" > "$T/h.elf.out" 2> /dev/null || rc=$?
        if [ "$rc" -ne 7 ] || ! cmp -s "$T/h.elf.out" "$T/h.want"; then
          _bad "the repro's ELF from cycc.exe: rc $rc, stdout '$(tr '\n' ' ' < "$T/h.elf.out")' (want 'hi home', rc 7 — no 'home' is getenv's Windows arm)"
        elif ! cmp -s "$T/h.lin" "$T/h.elf"; then _bad "the repro's ELF from cycc.exe differs from the Linux compiler's"
        else pass=$((pass + 1)); fi
      fi
    fi

    # ── row 5: the x86 Mach-O mode writes the Linux compiler's Mach-O ────────────────────────
    CYRIUS_MACHO=1 "$CC" < "$T/h.cyr" > "$T/h.mac.lin" 2> /dev/null
    if [ "$(head -c 4 "$T/h.mac.lin" | od -An -tx1 | tr -d ' ')" != "cffaedfe" ]; then
      _bad "the repro under CYRIUS_MACHO=1: the Linux compiler wrote no Mach-O (anti-vacuous)"
    else
      rc=0; CYRIUS_MACHO=1 wine "$T/cycc.exe" < "$T/h.cyr" > "$T/h.mac.pe" 2> "$T/h.mac.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "the repro: cycc.exe (CYRIUS_MACHO=1) rc $rc — $(grep -m1 '^error' "$T/h.mac.err")"
      elif ! cmp -s "$T/h.mac.lin" "$T/h.mac.pe"; then
        nr=$(grep -c 'not routed' "$T/h.mac.err" || true)
        if [ "$nr" -gt 0 ]; then _bad "the repro's Mach-O from cycc.exe differs from the Linux compiler's ($nr 'syscall not routed' warnings: it compiled the stdlib's Windows arms)"
        else _bad "the repro's Mach-O from cycc.exe differs from the Linux compiler's"; fi
      else pass=$((pass + 1)); fi
    fi
    # Two formats named at once (6.7.21's a36): refused by both compilers before the compile — rc 1,
    # no output, the one line naming the knobs (the PE named by CYRIUS_TARGET_EFI=1 when it is set).
    # PAIR|THE KNOBS THE LINE NAMES|COUNT WORD
    while IFS='|' read -r pair named cnt; do
      [ -n "$pair" ] || continue
      want="error: $named select $cnt emit targets; set one"
      for who in cycc cycc.exe; do
        rc=0
        if [ $who = cycc ]; then env $pair "$CC" < "$T/h.cyr" > "$T/pr.out" 2> "$T/pr.err" || rc=$?
        else env $pair wine "$T/cycc.exe" < "$T/h.cyr" > "$T/pr.out" 2> "$T/pr.err" || rc=$?; fi
        got=$(tr -d '\r' < "$T/pr.err")
        if [ "$rc" -ne 1 ] || [ -s "$T/pr.out" ] || [ "$got" != "$want" ]; then
          _bad "$pair: $who rc $rc, $(wc -c < "$T/pr.out" | tr -d ' ') B out, $(wc -l < "$T/pr.err" | tr -d ' ') stderr line(s) — '$(head -1 "$T/pr.err" | tr -d '\r')' (want rc 1, no output, only '$want')"
        else pass=$((pass + 1)); fi
      done
    done <<XP
CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1|CYRIUS_TARGET_WIN=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1|CYRIUS_TARGET_EFI=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1|CYRIUS_MACHO=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1|CYRIUS_TARGET_WIN=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_EFI=1|CYRIUS_TARGET_EFI=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1|CYRIUS_TARGET_EFI=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1 CYRIUS_TARGET_AGNOS=1|CYRIUS_TARGET_WIN=1, CYRIUS_MACHO=1 and CYRIUS_TARGET_AGNOS=1|three
XP
    # The controls: one format named still builds, byte for byte cycc's — CYRIUS_TARGET_WIN=1 alone (the
    # PE cycc.exe writes by default), CYRIUS_TARGET_WIN=0 beside CYRIUS_MACHO=1 (WIN=0 names no format:
    # the Mach-O) — and CYRIUS_TARGET_WIN=1 with CYRIUS_TARGET_EFI=1 is ONE format (a UEFI PE): its image
    # is CYRIUS_TARGET_EFI=1's (programs/efi_probe.cyr), on both compilers.
    while IFS='|' read -r nm src ev bs; do
      [ -n "$nm" ] || continue
      r0=0; env $bs "$CC" < "$src" > "$T/ct.base" 2> /dev/null || r0=$?
      r1=0; env $ev "$CC" < "$src" > "$T/ct.lin" 2> "$T/ct.lin.err" || r1=$?
      rp=0; env $ev wine "$T/cycc.exe" < "$src" > "$T/ct.pe" 2> "$T/ct.pe.err" || rp=$?
      if [ "$r0" -ne 0 ] || [ "$r1" -ne 0 ] || [ ! -s "$T/ct.lin" ]; then _bad "$nm: the Linux compiler rc $r1 (base rc $r0) — $(grep -m1 '^error' "$T/ct.lin.err")"
      elif ! cmp -s "$T/ct.base" "$T/ct.lin"; then _bad "$nm: the Linux compiler's image ($ev) is not its image with $bs"
      elif [ "$rp" -ne 0 ]; then _bad "$nm: cycc.exe ($ev) rc $rp — $(grep -m1 '^error' "$T/ct.pe.err")"
      elif ! cmp -s "$T/ct.lin" "$T/ct.pe"; then _bad "$nm: cycc.exe's image ($ev) differs from the Linux compiler's"
      else pass=$((pass + 1)); fi
    done <<XC
win-alone|$T/h.cyr|CYRIUS_TARGET_WIN=1|CYRIUS_TARGET_WIN=1
win0-macho|$T/h.cyr|CYRIUS_TARGET_WIN=0 CYRIUS_MACHO=1|CYRIUS_MACHO=1
win-efi|programs/efi_probe.cyr|CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1|CYRIUS_TARGET_EFI=1
XC

    # ── row 6: the UEFI mode writes the Linux compiler's image ───────────────────────────────
    CYRIUS_TARGET_EFI=1 "$CC" < programs/efi_probe.cyr > "$T/efi.lin" 2> /dev/null
    if [ "$(head -c 2 "$T/efi.lin")" != "MZ" ]; then _bad "efi_probe under CYRIUS_TARGET_EFI=1: the Linux compiler wrote no PE (anti-vacuous)"
    else
      rc=0; CYRIUS_TARGET_EFI=1 wine "$T/cycc.exe" < programs/efi_probe.cyr > "$T/efi.pe" 2> "$T/efi.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "efi_probe: cycc.exe (CYRIUS_TARGET_EFI=1) rc $rc — $(grep -m1 '^error' "$T/efi.err")"
      elif ! cmp -s "$T/efi.lin" "$T/efi.pe"; then _bad "efi_probe's UEFI image from cycc.exe differs from the Linux compiler's"
      else pass=$((pass + 1)); fi
    fi

    # ── row 7: the UEFI `efi_main` entry convention ──────────────────────────────────────────
    printf 'var st_seen = 0;\nfn efi_main(handle, st): i64 {\n    st_seen = st;\n    return 0;\n}\n' > "$T/em.cyr"
    # ── row 8: a `kernel;` image orders the program before its gvar inits ─────────────────────
    printf 'kernel;\nvar g = 5;\nvar h = g + 1;\nasm { 0xF4; }\n' > "$T/k.cyr"
    for case in "CYRIUS_TARGET_EFI=1 em MZ efi_main" "CYRIUS_TARGET_WIN=0 k ELF kernel-ELF" "CYRIUS_TARGET_EFI=1 k MZ kernel-UEFI" "CYRIUS_TARGET_WIN=1 k MZ kernel-PE"; do
      set -- $case
      env "$1" "$CC" < "$T/$2.cyr" > "$T/$4.lin" 2> /dev/null
      mg=$(head -c 2 "$T/$4.lin")
      [ "$(head -c 4 "$T/$4.lin" | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] && mg=ELF
      if [ "$mg" != "$3" ]; then _bad "$4: the Linux compiler's image is not $3 (anti-vacuous)"; continue; fi
      rc=0; env "$1" wine "$T/cycc.exe" < "$T/$2.cyr" > "$T/$4.pe" 2> "$T/$4.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "$4: cycc.exe ($1) rc $rc — $(grep -m1 '^error' "$T/$4.err")"
      elif ! cmp -s "$T/$4.lin" "$T/$4.pe"; then _bad "$4: cycc.exe's image ($1) differs from the Linux compiler's"
      else pass=$((pass + 1)); fi
    done

    # ── rows 9 – 12: every other knob that shapes cycc's image, read as cycc reads it (6.7.21's a35) ──
    # One row per knob: NAME|SOURCE|ENV (both compilers)|EXTRA (cycc only)|ARGV (both)|BASE (cycc's run
    # without the knob, same mode). cycc.exe writes PE with no format named, so a PE-mode row gives
    # cycc CYRIUS_TARGET_WIN=1 as EXTRA. Each row: cycc's image under ENV differs from its BASE image
    # (anti-vacuous: the knob shapes the bytes), and cycc.exe's image under ENV is cycc's, byte for byte.
    printf 'fn h(x): i64 {\n    var cl = |y| y + 1;\n    var r = x + 2;\n    var s = r * 3;\n    return s;\n}\nsyscall(60, h(2) - 12);\n' > "$T/rp.cyr"
    # A dead store of its own: the DSE row leaned on one that lib/io.cyr happened to have (6.8.1).
    printf 'fn h(x): i64 {\n    var a = x + 1;\n    a = x + 2;\n    return a;\n}\nsyscall(60, h(2) - 4);\n' > "$T/ds.cyr"
    # And a fold of its own: the FOLD row leaned on one between the arguments of h.cyr's calls (6.8.7). Its left side is
    # wider than 32 bits: the emitters fold two narrower ones themselves (6.8.8).
    printf 'fn h(x): i64 {\n    var a = 0x700000003 & 255;\n    return a + x;\n}\nsyscall(60, h(2) - 5);\n' > "$T/fo.cyr"
    # And a dead load: LASE and DCE find nothing in h.cyr since 6.8.8.
    printf 'fn h(x): i64 {\n    var b = x;\n    b = 3;\n    return b;\n}\nsyscall(60, h(2) - 3);\n' > "$T/dl.cyr"
    W0=CYRIUS_TARGET_WIN=0
    W1=CYRIUS_TARGET_WIN=1
    RN=0
    while IFS='|' read -r nm src ev ex av bs; do
      [ -n "$nm" ] || continue
      case $nm in '#'*) continue ;; esac
      RN=$((RN + 1))
      r0=0; env $bs "$CC" < "$T/$src.cyr" > "$T/kb.base" 2> /dev/null || r0=$?
      r1=0; env $ev $ex "$CC" $av < "$T/$src.cyr" > "$T/kb.lin" 2> "$T/kb.lin.err" || r1=$?
      if [ "$r0" -ne 0 ] || [ "$r1" -ne 0 ] || [ ! -s "$T/kb.lin" ]; then _bad "$nm: the Linux compiler rc $r1 (base rc $r0) — $(grep -m1 '^error' "$T/kb.lin.err")"; continue; fi
      if cmp -s "$T/kb.base" "$T/kb.lin"; then _bad "$nm: the knob changed nothing in the Linux compiler's image (anti-vacuous)"; continue; fi
      rc=0; env $ev wine "$T/cycc.exe" $av < "$T/$src.cyr" > "$T/kb.pe" 2> "$T/kb.pe.err" || rc=$?
      if [ "$rc" -ne 0 ]; then _bad "$nm: cycc.exe ($ev $av) rc $rc — $(grep -m1 '^error' "$T/kb.pe.err")"
      elif ! cmp -s "$T/kb.lin" "$T/kb.pe"; then _bad "$nm: cycc.exe's image ($ev $av) differs from the Linux compiler's ($(wc -c < "$T/kb.pe" | tr -d ' ') B vs $(wc -c < "$T/kb.lin" | tr -d ' ') B)"
      else pass=$((pass + 1)); fi
    done <<XR
# row 9 — the a35 filing's repro, verbatim: the ELF mode with each output knob
agnos-ELF|h|$W0 CYRIUS_TARGET_AGNOS=1|||$W0
pie-ELF|h|$W0 CYRIUS_PIE=1|||$W0
kernel-ELF|h|$W0 CYRIUS_KERNEL=1|||$W0
kernel-base-ELF|h|$W0 CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=0x200000|||$W0
# row 10 — a format named alone picks it (no CYRIUS_TARGET_WIN): the agnos ELF
agnos-alone|h|CYRIUS_TARGET_AGNOS=1|||$W0
# row 11 — CYRIUS_KERNEL in cycc.exe's PE mode means what it means in cycc's CYRIUS_TARGET_WIN=1 build;
# --pie in the ELF mode; a kernel; source (k.cyr)'s PIE, ELF64 class and base (PIE in the PE mode: row 11b)
kernel-PE|h|CYRIUS_KERNEL=1|$W1||$W1
pie-flag-ELF|h|$W0||--pie|$W0
pie-kernel-src-ELF|k|$W0 CYRIUS_PIE=1|||$W0
elf64-kernel-src|k|$W0 CYRIUS_ELF64_KERNEL=1|||$W0
kernel-base-src|k|$W0 CYRIUS_KERNEL_BASE=0x200000|||$W0
# row 12 — the codegen knobs: frame trim, reload elimination, the register allocator's caps, CYRIUS_IR=3
# and its bisection knobs (PE mode), and three of them in the ELF mode
frametrim-PE|h|CYRIUS_FRAMETRIM=0|$W1||$W1
reloadelim-PE|rp|CYRIUS_RELOADELIM=0|$W1||$W1
picker-cap-PE|h|CYRIUS_REGALLOC_PICKER_CAP=0|$W1||$W1
auto-cap-PE|h|CYRIUS_REGALLOC_AUTO_CAP=0|$W1||$W1
ir3-PE|dl|CYRIUS_IR=3|$W1||$W1
ir3-fold-off-PE|fo|CYRIUS_IR=3 CYRIUS_FOLD_OFF=1|$W1||$W1 CYRIUS_IR=3
ir3-lase-off-PE|dl|CYRIUS_IR=3 CYRIUS_LASE_OFF=1|$W1||$W1 CYRIUS_IR=3
ir3-dce-cap-PE|dl|CYRIUS_IR=3 CYRIUS_DCE_CAP=0|$W1||$W1 CYRIUS_IR=3
ir3-dse-cap-PE|ds|CYRIUS_IR=3 CYRIUS_DSE_CAP=0|$W1||$W1 CYRIUS_IR=3
frametrim-ELF|h|$W0 CYRIUS_FRAMETRIM=0|||$W0
reloadelim-ELF|rp|$W0 CYRIUS_RELOADELIM=0|||$W0
ir3-ELF|dl|$W0 CYRIUS_IR=3|||$W0
XR
    [ "$RN" -ge 22 ] || _bad "rows 9 – 12 ran $RN knob row(s) (floor 22)"
    # ── row 11b: PIE beside a PE output is refused before the compile (6.7.21's a39) ──────────────
    # NAME|SOURCE|ENV|ARGV|WHO|THE PE NAMED|THE PIE NAMED. WHO both: cycc and cycc.exe under ENV, the same
    # line from each; WHO exe: cycc.exe alone (no format named: its default PE). Anti-vacuous: ENV and ARGV
    # without the PIE knob build (rc 0, an image) — on cycc for a both row, on cycc.exe for an exe row.
    cp programs/efi_probe.cyr "$T/efi.cyr"
    PN=0
    while IFS='|' read -r nm src ev av who pen pin; do
      [ -n "$nm" ] || continue
      case $nm in '#'*) continue ;; esac
      PN=$((PN + 1))
      want="error: $pen and $pin select two emit targets (PIE names an ELF output; a PE has no position-independent mode); set one"
      cev=""
      for e in $ev; do case $e in CYRIUS_PIE=*) ;; *) cev="$cev $e" ;; esac; done
      if [ "$who" = both ]; then
        r0=0; env $cev "$CC" < "$T/$src.cyr" > "$T/pp.base" 2> /dev/null || r0=$?
      else
        r0=0; env $cev wine "$T/cycc.exe" < "$T/$src.cyr" > "$T/pp.base" 2> /dev/null || r0=$?
      fi
      if [ "$r0" -ne 0 ] || [ ! -s "$T/pp.base" ]; then _bad "$nm: without the PIE knob ($cev) the build rc $r0 (anti-vacuous: want rc 0, an image)"; continue; fi
      for w in cycc cycc.exe; do
        [ "$who" = exe ] && [ $w = cycc ] && continue
        rc=0
        if [ $w = cycc ]; then env $ev "$CC" $av < "$T/$src.cyr" > "$T/pp.out" 2> "$T/pp.err" || rc=$?
        else env $ev wine "$T/cycc.exe" $av < "$T/$src.cyr" > "$T/pp.out" 2> "$T/pp.err" || rc=$?; fi
        got=$(tr -d '\r' < "$T/pp.err")
        if [ "$rc" -ne 1 ] || [ -s "$T/pp.out" ] || [ "$got" != "$want" ]; then
          _bad "$nm: $w ($ev $av) rc $rc, $(wc -c < "$T/pp.out" | tr -d ' ') B out, $(wc -l < "$T/pp.err" | tr -d ' ') stderr line(s) — '$(head -1 "$T/pp.err" | tr -d '\r')' (want rc 1, no output, only '$want')"
        else pass=$((pass + 1)); fi
      done
    done <<XQ
# the three a35 rows (pie-PE, pie-flag-PE, pie-kernel-src-PE), now with CYRIUS_TARGET_WIN=1 on both compilers
pie-PE|h|$W1 CYRIUS_PIE=1||both|CYRIUS_TARGET_WIN=1|CYRIUS_PIE=1
pie-flag-PE|h|$W1|--pie|both|CYRIUS_TARGET_WIN=1|--pie
pie-kernel-src-PE|k|$W1 CYRIUS_PIE=1||both|CYRIUS_TARGET_WIN=1|CYRIUS_PIE=1
# CYRIUS_KERNEL=1, the knob and the flag together (the knob named), the UEFI PE (named by CYRIUS_TARGET_EFI=1,
# with or without CYRIUS_TARGET_WIN=1 beside it; CYRIUS_TARGET_WIN=0 names no format)
pie-kernel-knob-PE|h|$W1 CYRIUS_KERNEL=1 CYRIUS_PIE=1||both|CYRIUS_TARGET_WIN=1|CYRIUS_PIE=1
pie-knob-flag-PE|h|$W1 CYRIUS_PIE=1|--pie|both|CYRIUS_TARGET_WIN=1|CYRIUS_PIE=1
pie-EFI|efi|CYRIUS_TARGET_EFI=1 CYRIUS_PIE=1||both|CYRIUS_TARGET_EFI=1|CYRIUS_PIE=1
pie-flag-WIN-EFI|efi|$W1 CYRIUS_TARGET_EFI=1|--pie|both|CYRIUS_TARGET_EFI=1|--pie
pie-WIN0-EFI|efi|$W0 CYRIUS_TARGET_EFI=1 CYRIUS_PIE=1||both|CYRIUS_TARGET_EFI=1|CYRIUS_PIE=1
# cycc.exe with no format named: its default PE
pie-default-PE|h|CYRIUS_PIE=1||exe|the default PE output|CYRIUS_PIE=1
pie-flag-default-PE|h||--pie|exe|the default PE output|--pie
pie-kernel-src-default-PE|k|CYRIUS_PIE=1||exe|the default PE output|CYRIUS_PIE=1
XQ
    [ "$PN" -ge 11 ] || _bad "row 11b ran $PN refusal row(s) (floor 11)"
    # row 12: CYRIUS_IR=2's dump is cycc's — this fork tested the mode through a held `_read_env` pointer,
    # which pass 2's CYRIUS_TYPE_CHECK read overwrote, so it dumped nothing.
    rl=0; env $W1 CYRIUS_IR=2 CYRIUS_TYPE_CHECK=1 "$CC" < "$T/h.cyr" > "$T/d2.lin" 2> "$T/d2.lin.err" || rl=$?
    rp=0; env CYRIUS_IR=2 CYRIUS_TYPE_CHECK=1 wine "$T/cycc.exe" < "$T/h.cyr" > "$T/d2.pe" 2> "$T/d2.pe.err" || rp=$?
    nl=$(wc -l < "$T/d2.lin.err" | tr -d ' ')
    if [ "$rl" -ne 0 ] || [ "$nl" -lt 1000 ]; then _bad "ir2-dump: the Linux compiler rc $rl, $nl stderr line(s) (anti-vacuous: want the dump)"
    elif [ "$rp" -ne 0 ] || ! cmp -s "$T/d2.lin.err" "$T/d2.pe.err" || ! cmp -s "$T/d2.lin" "$T/d2.pe"; then
      _bad "ir2-dump: cycc.exe rc $rp, $(wc -l < "$T/d2.pe.err" | tr -d ' ') stderr line(s) — not the Linux compiler's $nl-line dump and image"
    else pass=$((pass + 1)); fi
    _wine_down "$WP"; rm -rf "$T/wp"
  fi
fi

# ── row 13: every knob src/main.cyr reads, src/main_win.cyr reads (static; no wine) ─────────────────
# The names main.cyr passes to `_env_var_is_1` / `_env_var_is_0` / `_read_env` / `_env_decimal` must each
# be passed to one of them in main_win.cyr too (a predefine's string does not count), and the shared
# `_x86_*` driver helpers its top level calls (each reads its own knobs: the register allocator's,
# CYRIUS_IR's passes) must each be called there — so a knob added to cycc alone is red here
# before cycc.exe silently ignores it. One name is exempt, by name: CYRIUS_PROF (compile timings on
# stderr; it shapes no byte of the image, and the PE clock reads 0).
_knames() { sed 's/#.*//' "$1" | grep -oE '(_env_var_is_[01]|_read_env|_env_decimal)\("CYRIUS_[A-Z0-9_]+"' | grep -oE 'CYRIUS_[A-Z0-9_]+' | sort -u; }
_khelp() { sed 's/#.*//' "$1" | grep -oE '(^|[=({;] *)_x86_[a-z0-9_]+\(' | grep -oE '_x86_[a-z0-9_]+' | sort -u; }
_knames src/main.cyr > "$T/kn.main"
_knames src/main_win.cyr > "$T/kn.win"
_khelp src/main.cyr > "$T/kh.main"
nk=$(wc -l < "$T/kn.main" | tr -d ' ')
if [ "$nk" -lt 12 ] || ! grep -qx CYRIUS_PIE "$T/kn.main" || ! grep -qx _x86_regalloc_knobs "$T/kh.main"; then
  _bad "row 13: read $nk knob name(s) from src/main.cyr (floor 12, CYRIUS_PIE and _x86_regalloc_knobs among them) — the extraction is stale"
else
  miss=""
  for k in $(cat "$T/kn.main"); do
    [ "$k" = CYRIUS_PROF ] && continue
    grep -qx "$k" "$T/kn.win" || miss="$miss $k"
  done
  # Into a file first: `sed … | grep -q` closes the pipe at its first match, sed dies of SIGPIPE, and under
  # pipefail a helper that IS called read as missing (1 in 400 runs of that line). CHANGELOG [6.7.22]
  sed 's/#.*//' src/main_win.cyr > "$T/win.code"
  for h in $(cat "$T/kh.main"); do
    grep -qF "$h(" "$T/win.code" || miss="$miss $h()"
  done
  if [ -n "$miss" ]; then _bad "row 13: src/main.cyr reads what src/main_win.cyr does not:$miss"; else pass=$((pass + 1)); fi
fi

if [ "$fail" -ne 0 ]; then echo "FAIL pe_hosted_elf_object: $fail row(s) red, $pass green"; exit 1; fi
# 6.6.11 (K1): an axis that could not run makes the gate a SKIP (77), never a PASS.
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: pe_hosted_elf_object — $GATE_SKIPS axis/leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS pe_hosted_elf_object: $pass rows — no raw brk in the x86 fixup, the x86 Mach-O compiler builds warning-free, and the Windows-hosted compiler's ELF objects, ELF executable, Mach-O, UEFI images and kernel; images (ELF, UEFI, PE) match Linux byte for byte, as do its images under every knob that shapes cycc's (agnos, PIE, kernel, codegen, CYRIUS_IR), both refuse two output formats named at once and PIE beside a PE output, and main_win.cyr reads every knob main.cyr reads"
exit 0
