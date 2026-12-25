#!/bin/sh
# tests/gates/toolchain/win_cli_refuses_foreign_targets.sh — 6.7.11
#
# A CLI whose compiler cannot emit a target REFUSES that target by name (user, 2026-10-13): on
# Windows and macOS, `--agnos`, `--target=x86_64-bare-metal-elf` and `--target=aarch64-bare-metal-elf`
# are rc 1 with `error: <flag> is not available from the Windows CLI: cycc.exe emits PE only (build
# agnos / bare-metal images on Linux)` (macOS: `the macOS CLI: cycc emits Mach-O only`), before
# anything compiles or is written.
#
# THE FILED DEFECT (docs/development/issues/archived/2026-10-10-windows-cli-drops-target-selectors.md). The
# selectors reach the compiler as environment entries (CYRIUS_TARGET_AGNOS, CYRIUS_KERNEL +
# CYRIUS_ELF64_KERNEL). compile()'s Windows arm never passed them, and the PE-hosted compiler
# (src/main_win.cyr) reads none of them anyway, so cyrius.exe built a plain PE, printed `OK (2560
# bytes)` and exited 0 — plus `kernel: entry 0x1000a8 … (x86_64 ELF64 multiboot2)` for an ELF that
# was never written. The macOS CLIs pass them, but the Mach-O compilers read none either then
# (since 6.7.21 both read CYRIUS_KERNEL — a40 — and CYRIUS_TARGET_AGNOS — a42, a43 — and
# refuse them): measured 2026-10-14 on ecb (arm64) and ach (x86_64), all three wrote a Mach-O at rc 0
# (ach's aarch64 one failed only because no cycc_aarch64 ships there). The fix: cbt/cli_args.cyr
# `_cli_foreign_target`, the first block of `_cli_apply_target`, asks `_cli_host_emits_only()`
# (`#ifdef CYRIUS_TARGET_WIN` / `CYRIUS_TARGET_MACOS`; 0 on Linux: x86_64 Linux, where src/main.cyr
# honours the selectors).
# 6.7.12 (D6, issues/archived/2026-10-14-aarch64-linux-cli-drops-target-selectors.md): the aarch64 Linux CLI's
# forks read CYRIUS_KERNEL alone then (CYRIUS_TARGET_AGNOS refused since 6.7.21's a43), so `--agnos`
# wrote a plain aarch64 ELF and `--target=x86_64-bare-metal-elf` an aarch64 image under an x86_64
# kernel line, OK at rc 0 (pi);
# `_cli_host_emits_no_x86()` (`#ifdef CYRIUS_TARGET_LINUX` + `CYRIUS_ARCH_AARCH64`) refuses those two
# there — `--target=aarch64-bare-metal-elf` stays — and the progress label names the host's arch.
#
# THE ROWS.
#   S  (always) the CLI built for each host carries exactly its own refusal: the PE build the
#      Windows text, the x86_64 and arm64 Mach-O builds the macOS text, the Linux build neither.
#      (A Mach-O cannot run here; ecb / ach ran it by hand — see the CHANGELOG.)
#   L  (always) the x86_64 Linux CLI keeps all three selectors: `--agnos` and the x86_64 bare-metal target
#      write an ELF (rc 0; the kernel line printed), the aarch64 bare-metal one an aarch64 ELF.
#   S5 (always) only the aarch64 Linux CLI carries its refusal (`the aarch64 Linux CLI: its cycc emits
#      aarch64 only`); the x86_64 Linux, PE and both Mach-O CLIs do not.
#   A  (qemu-aarch64, SKIP by name without it) the aarch64 Linux CLI built from this tree (the refusal
#      runs before any child exec, so no binfmt is needed): A1 `build --agnos` and A2
#      `build --target=x86_64-bare-metal-elf` rc 1, the exact error, no output (A2 no kernel line);
#      A3 `run --agnos` refused the same way; A4 `--target=aarch64-bare-metal-elf` passes the early
#      block (its dry-run line, rc 0); A5 the progress label of a plain build is `[aarch64]` (the
#      compile is an x86_64 stand-in cycc beside the CLI — qemu-user hands the child's execve to the
#      host; it said `[x86_64]`). pi runs the filed repro on hardware (see the CHANGELOG).
#   W  (wine) cyrius.exe + cycc.exe built from this tree: the three selectors each rc 1, the exact
#      named error on stderr, no output file, a pre-existing output left byte-for-byte; `run --agnos`
#      refused the same way; a plain build rc 0, an `MZ` image that exits 7; `--win` accepted (an
#      `MZ`); `--target=cx` and `--target=js` reach their own arms (their dry-run lines). wine is not
#      hardware: the release gate's cass leg (and the .bat probe in the CHANGELOG) is the real
#      Windows.
#   6.7.12 (D5, issues/archived/2026-10-10-strict-pin-and-pie-inert-off-linux.md): `--pie` from the Windows CLI
#      (cycc.exe has no PIE mode; it wrote the same image as a plain build, rc 0): S4 the PE CLI
#      carries a refusal (S4b the Windows text); W11 `build --pie` rc 1, the exact error, no output, nothing compiled;
#      W12 an existing output untouched. Mutation: the `--pie` test dropped from
#      `_cli_foreign_target` -> W11 W12 RED; `_cli_host_refuses_pie` answering on every host -> S2
#      S3 S4 RED (and every Linux / macOS `--pie` build refused).
#   6.7.13 (issues/archived/2026-10-15-aarch64-linux-cli-win-writes-aarch64-elf-and-aarch64-selectors-need-cross-compiler.md):
#      on the aarch64 Linux CLI `--win` wrote an aarch64 ELF named `.exe` at rc 0 (its compiler read
#      no CYRIUS_TARGET_WIN then; it refuses it since 6.7.21's a43), and `--aarch64` /
#      `--target=aarch64-bare-metal-elf` looked for the x86_64-hosted cycc_aarch64 and failed (pi).
#      `--win` is refused by name there
#      (`_cli_host_refuses_win`), and find_tools runs the host's own cycc for both aarch64 selectors.
#      S6 only the aarch64 Linux CLI carries the `--win` refusal; A6 `build --win` rc 1, the exact
#      error, no output, nothing compiled; with a `cycc` beside the CLI that runs the tree's native
#      aarch64 compiler under qemu (what pi ships): A7 `build --aarch64` rc 0, an aarch64 ELF equal
#      to the plain build's, exits 7; A8 `--target=aarch64-bare-metal-elf` rc 0, an aarch64 ELF, the
#      aarch64 kernel line; A9 the D20 pair `--aarch64 --target=aarch64-bare-metal-elf` writes A8's
#      image byte for byte; A10 `run --aarch64` execs the program itself, not /usr/bin/qemu-aarch64
#      (no qemu on an aarch64 host: pi exited 127 with no output once the compile succeeded).
#   6.7.13 (D43, issues/archived/2026-10-15-macos-cli-pie-inert-mach-o-compilers-read-no-cyrius-pie.md): neither
#      Mach-O compiler read CYRIUS_PIE then (both do since 6.7.21), so `cyrius build --pie` on macOS
#      wrote the plain build's image at rc 0. The x86_64 macOS CLI refuses it by name (a fixed-address
#      Mach-O, no MH_PIE mode); the arm64 one accepts it as met (every image MH_PIE, flags 0x00200084).
#      S4 the PE and x86_64 Mach-O CLIs carry a refusal, the arm64 Mach-O, Linux and aarch64 Linux ones
#      none; S4b each its own text. (A Mach-O cannot run here: ach ran the refusal, ecb the accepted
#      build — the CHANGELOG.)
#   6.7.14 (issues/archived/2026-10-15-macos-cli-win-writes-mach-o-named-exe.md): neither Mach-O compiler read
#      CYRIUS_TARGET_WIN then (both refuse it since 6.7.21: a42, a43), so `cyrius build --win` on
#      macOS wrote a Mach-O named `.exe` (cf fa ed fe) at rc 0 (ecb, ach). `_cli_host_refuses_win` gains a
#      CYRIUS_TARGET_MACOS arm: `error: --win is not available from the macOS CLI: cycc emits Mach-O only
#      (build PE images on x86_64 Linux or Windows)`. S6 the aarch64 Linux CLI and both Mach-O CLIs carry a
#      `--win` refusal, the x86_64 Linux and PE ones none; S6m each Mach-O CLI carries the macOS form (its
#      prefix, the macOS text, the PE tail; never the aarch64 text). (A Mach-O cannot run here: ecb and ach
#      ran the refusal — rc 1, the named error, no w.exe — see the CHANGELOG.)
#   6.7.14 (issues/archived/2026-10-15-aarch64-linux-cli-deps-target-reads-x86-arch.md): the arch axis of a
#      dep's `target` key read `_arch`, which stays ARCH_X86 on the aarch64 Linux CLI (its cycc emits
#      aarch64 only), so a plain `cyrius deps` vendored the `target = "x86_64"` dep and skipped the
#      `"aarch64"` one, rc 0 (qemu, pi). `_dep_target_matches` reads `_dep_arch_is_a64()` (cbt/deps/leaves.cyr).
#      The filed two-dep manifest (da: aarch64, dx: x86_64): L4 the x86_64 Linux CLI (control) plain ->
#      lib/dx.cyr, `--aarch64` -> lib/da.cyr; A11 the aarch64 Linux CLI plain -> lib/da.cyr only, A12
#      `--aarch64` -> lib/da.cyr only. pi runs the same manifest with the native CLI (the CHANGELOG)
#      and tests/tcyr/crossos/cli_dep_target_arch.tcyr answers the arch axis on every host.
#   6.8.2: THE RISCV64 LINUX CLI, and `--riscv64` everywhere else. Its cycc writes riscv64 only and has no kernel image,
#      and the CLI let every other target through to it; every build said `[x86_64]`; a `target = "x86_64"` dep was taken.
#      S7 only the riscv64 Linux CLI carries its refusal's text. R (qemu-riscv64, SKIP by name without it) the riscv64
#      Linux CLI: R1 - R4 `--agnos`, both bare-metal targets and `--win`, rc 1, the exact error, no output, nothing
#      compiled; R5 `--aarch64` the same; R6 `--aarch64 --target=js` keeps the two-targets line (the rv leg's J2 row reads
#      it); with a `cycc` beside the CLI that runs the native compiler under qemu: R7 a plain build says `[riscv64]` and
#      exits 7, R8 `--riscv64` is a no-op, R9 `run --riscv64` execs the program itself; R10 / R11 deps, plain and
#      `--riscv64`: the riscv64 dep only. `--riscv64` is refused by name on the hosts whose release has no compiler for it:
#      A13 the aarch64 Linux CLI, W13 the Windows one; both Mach-O ones in tests/tcyr/crossos/cli_host_riscv64_refusal.tcyr.
#   6.8.4: --target=riscv64-bare-metal-elf and -bin. The x86_64 Linux CLI builds both (L5) and so does the riscv64 Linux one,
#      with its own cycc (R12: the same bytes; R13 with `--riscv64` the same). Whoever has no riscv64 compiler refuses both
#      by name and writes nothing: A14 the aarch64 Linux CLI, W16 the Windows one, and both Mach-O ones in the .tcyr named
#      above (S9 their text). The line sends the user to x86_64 or riscv64 Linux, for an aarch64 one builds neither.
#
# MUTATION PROOF (scratch copies of the tree with cbt/ mutated, run through THIS gate; GREEN on the
# real tree):
#   M1  `_cli_apply_target` without its `_cli_foreign_target()` call (the 6.7.10        RED 5: W1-W5
#       behaviour: W1 / W2 an `MZ` at rc 0, W2 the kernel line, W5 ran the program, exit 7)
#   M2  `_cli_host_emits_only` without its CYRIUS_TARGET_WIN arm                       RED 6: S1, W1-W5
#   M3  `_cli_host_emits_only` without its CYRIUS_TARGET_MACOS arm                     RED 1: S2
#   M4  the Windows answer on every host (the refusal leaks onto Linux and macOS)     RED 5: S2, S3,
#                                                                                             L1-L3
#   M5  only `--agnos` refused (the two `--target` tests never match)                 RED 2: W2, W3
#   6.7.12 (D6): M6 `_cli_host_emits_no_x86` answering 0 (6.7.11's aarch64 CLI)         RED: S5, A1-A3
#               M7 the aarch64 answer for `--target=aarch64-bare-metal-elf` too       RED: A4
#               M8 `arch_name` without its aarch64 Linux arm                          RED: A5
#   6.7.13: M9  the `--win` test dropped from `_cli_foreign_target`                   RED: A6
#           M10 `_cli_host_refuses_win` unguarded (its text in every CLI)             RED: S6
#           M11 `_cli_host_refuses_win` answering on every host                       RED: S5, S6, W8
#           M12 find_tools without `_cc_arm = _cc` on aarch64 Linux (6.7.12)          RED: A7, A8, A9
#           M13 run_binary_timed's qemu exec without its CYRIUS_ARCH_AARCH64 guard    RED: A10
#   D43:    M14 `_cli_host_refuses_pie` without its CYRIUS_TARGET_MACOS arm           RED: S4, S4b
#           M15 the macOS arm without its CYRIUS_ARCH_AARCH64 guard (D43 (a))         RED: S4
#   6.7.14: M16 `_cli_host_refuses_win` without its CYRIUS_TARGET_MACOS arm           RED: S6, S6m
#           M17 `_dep_target_matches` reading `_arch` again (6.7.13's arch axis)      RED: A11
#           M18 `_dep_arch_is_a64` answering 1 on every host                          RED: L4
#   6.8.2 (`_dep_arch_is_a64` is `_build_arch` now), re-run by programs/dev/mutate.cyr:
# mutant: rv_metal_let_through cbt/cli_args.cyr _cli_foreign_target "    if (_cli_is_rv_metal(tgt) == 1) { return _cli_host_refuses_rv_metal(tgt); }\n" => "" -> "A14 "
# mutant: rv_metal_bin_forgotten cbt/cli_args.cyr _cli_is_rv_metal "return streq(tgt, \"riscv64-bare-metal-bin\");" => "return 0;" -> "L5 "
# mutant: rv_metal_of_any_linux cbt/cli_args.cyr _cli_host_refuses_rv_metal "on x86_64 or riscv64 Linux)" => "on Linux)" -> "S9 "
# mutant: rv_metal_refused_at_home cbt/cli_args.cyr _cli_host_has_no_riscv64 "    return _cli_host_emits_only();\n" => "    return _cli_host_emits_no_x86();\n" -> "R12 "
# mutant: rv_text cbt/cli_args.cyr _cli_host_emits_only_riscv64 "    return \"the riscv64 Linux CLI: its cycc emits riscv64 only\";" => "    return 0;" -> "R1 "
# mutant: rv_a64_let_through cbt/cli_args.cyr _cli_apply_target "    if (_cli_host_refuses_aarch64() != 0) { return 1; }\n" => "" -> "R5 "
# mutant: rv_a64_first cbt/cli_args.cyr _cli_foreign_target "    if (_cli_has(\"--agnos\") == 1) {" => "    if (_cli_host_refuses_aarch64() != 0) { return 1; }\n    if (_cli_has(\"--agnos\") == 1) {" -> "R6 "
# mutant: rv_host_is_x86 cbt/core.cyr _host_arch "    return ARCH_RISCV64;" => "    return ARCH_X86;" -> "R7 "
# mutant: rv_native_cc cbt/core.cyr find_tools "    if (_cc != 0) { _cc_rv = _cc; }" => "" -> "R8 "
# 6.8.4: W14 `cyrius.exe pulsar` and `self` in a cyrius checkout. The command they name is run by cmd.exe as printed; it was
#      `cat src/main_win.cyr | ./build/cycc > cycc.new`, three things that Windows has not.
#      W15: a build/cycc.exe beside the tracked file is this host's compiler, and `self` starts it as before.
# mutant: mac_unsigned cbt/pulsar.cyr _own_cc_command "    to = \" > cycc.new && codesign -s - -f cycc.new\\n\";\n" => "" -> "S8 "
# mutant: win_own_refused cbt/pulsar.cyr _cc_is_foreign "    if (file_exists(\"./build/cycc.exe\") == 1) { return 0; }\n" => "" -> "W15 "
# mutant: win_unquoted cbt/pulsar.cyr _own_cc_command "    _ew(\"    \\\"\");\n    _ew(cc);\n    _ew(\"\\\" < \");" => "    _ew(\"    \");\n    _ew(cc);\n    _ew(\" < \");" -> "W14 pulsar"
# mutant: rv_host_unsaid cbt/cli_args.cyr _cli_host_refuses_riscv64 "on x86_64 or riscv64 Linux)" => "on x86_64 Linux)" -> "A13 "
# mutant: rv_not_refused cbt/cli_args.cyr _cli_foreign_target "        if (_cli_host_refuses_riscv64() == 1) { return 1; }\n" => "" -> "A13 "
set -u
G=win_cli_refuses_foreign_targets
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
. "$ROOT/tests/gates/gate.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G — no compiler at $CC"; exit 1; }
command -v timeout > /dev/null 2>&1 || { echo "FAIL: $G — needs timeout(1)"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wine"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
fails=0
checks=0
skips=0
check() {
    checks=$((checks + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}
WINWHY="the Windows CLI: cycc.exe emits PE only"
MACWHY="the macOS CLI: cycc emits Mach-O only"
TAIL="(build agnos / bare-metal images on Linux)"
PIEWHY="error: --pie is not available from the Windows CLI: cycc.exe emits PE only, which has no"
PIEFULL="$PIEWHY --pie mode (a position-independent executable is a Linux ELF)"
PIEANY="error: --pie is not available from the "
MACPIEWHY="error: --pie is not available from the macOS x86_64 CLI: its cycc writes a fixed-address"
# has FILE TEXT -> yes / no (a fixed-string search of the binary)
has() { if grep -aqF "$2" "$1" 2> /dev/null; then echo yes; else echo no; fi; }
magic() { if [ -f "$1" ]; then od -An -tx1 -N4 "$1" | tr -d ' \n'; else echo none; fi; }
# 6.7.14 — the filed repro's tree (issues/archived/2026-10-15-aarch64-linux-cli-deps-target-reads-x86-arch.md):
# two path deps, `da` for aarch64 and `dx` for x86_64, under DIR/proj.
mkdeps() {
    mkdir -p "$1/da/dist" "$1/dx/dist" "$1/proj" "$1/home"
    printf 'fn da_f(): i64 { return 1; }\n' > "$1/da/dist/da.cyr"
    printf 'fn dx_f(): i64 { return 2; }\n' > "$1/dx/dist/dx.cyr"
    cat > "$1/proj/cyrius.cyml" <<'EOM'
[package]
name = "tg"
version = "0.0.1"
language = "cyrius"
cyrius = "6.7.13"

[deps.da]
path = "../da"
target = "aarch64"
modules = ["dist/da.cyr"]

[deps.dx]
path = "../dx"
target = "x86_64"
modules = ["dist/dx.cyr"]
EOM
}
# deps_run DIR RUNNER... -> "rc <the files vendored into lib/>" after a fresh resolve
deps_run() {
    _dd=$1; shift
    rm -rf "$_dd/proj/lib" "$_dd/proj/cyrius.lock"
    _rc=0
    (cd "$_dd/proj" && HOME="$_dd/home" CYRIUS_HOME="$_dd/home/.cyrius" CYRIUS_RESOLVED=1 timeout 120 "$@") \
        > "$_dd/out" 2>&1 || _rc=$?
    echo "$_rc $(ls "$_dd/proj/lib" 2> /dev/null | tr '\n' ' ' | sed 's/ $//')"
}

# Every compiler and CLI below is built from THIS tree (never build/cyrius, the store or PATH), with
# no inherited compile-mode switch.
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_TARGET_WIN CYRIUS_TARGET_AGNOS \
    CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_KERNEL_FLAT CYRIUS_ELF64_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM 2> /dev/null || true
mkdir -p "$T/lin" "$T/proj"
build() {   # build OUT ENV... < SRC — fails the gate by name if the result is empty
    _o=$1; shift
    if ! env "$@" "$CC_USE" > "$_o" 2> "$_o.err" || [ ! -s "$_o" ]; then
        echo "FAIL: $G — could not build $_o: $(grep -m1 -i error "$_o.err")"; exit 1
    fi
}
CC_USE="$CC"; build "$T/lin/cyrius" X=1 < cbt/cyrius.cyr; chmod +x "$T/lin/cyrius"
# driver-names: the compilers the CLIs of this gate run (Windows, aarch64 and riscv64 Linux), each built its own way
CC_USE="$CC"; build "$T/cc_win" X=1 < src/main_win.cyr; chmod +x "$T/cc_win"
CC_USE="$CC"; build "$T/cc_x" X=1 < src/main_aarch64.cyr; chmod +x "$T/cc_x"
CC_USE="$T/cc_win"; build "$T/cyrius.exe" X=1 < cbt/cyrius.cyr
CC_USE="$CC"; build "$T/cyrius_macho_x86" CYRIUS_MACHO=1 < cbt/cyrius.cyr
CC_USE="$T/cc_x"; build "$T/cyrius_macho_arm" CYRIUS_MACHO_ARM=1 < cbt/cyrius.cyr
mkdir -p "$T/a64"
CC_USE="$T/cc_x"; build "$T/a64/cyrius" X=1 < cbt/cyrius.cyr; chmod +x "$T/a64/cyrius"
A64WHY="the aarch64 Linux CLI: its cycc emits aarch64 only"
A64TAIL="(build agnos / x86_64 bare-metal images on x86_64 Linux)"
A64WINTAIL="(build PE images on x86_64 Linux or Windows)"
RVMTAIL="(build riscv64 bare-metal images on x86_64 or riscv64 Linux)"
mkdir -p "$T/rv"
CC_USE="$CC"; build "$T/cc_rv" X=1 < src/main_riscv64.cyr; chmod +x "$T/cc_rv"
CC_USE="$T/cc_rv"; build "$T/rv/cyrius" X=1 < cbt/cyrius.cyr; chmod +x "$T/rv/cyrius"
RVWHY="the riscv64 Linux CLI: its cycc emits riscv64 only"
RVTAIL="(build riscv64 programs on x86_64 or riscv64 Linux)"

echo "== S: each host's CLI carries its own refusal =="
check "S1 the PE CLI names the Windows refusal" "yes yes no" \
    "$(has "$T/cyrius.exe" "$WINWHY") $(has "$T/cyrius.exe" "$TAIL") $(has "$T/cyrius.exe" "$MACWHY")"
check "S2 the Mach-O CLIs (x86_64, arm64) name the macOS refusal" "yes yes no no" \
    "$(has "$T/cyrius_macho_x86" "$MACWHY") $(has "$T/cyrius_macho_arm" "$MACWHY") $(has "$T/cyrius_macho_x86" "$WINWHY") $(has "$T/cyrius_macho_arm" "$WINWHY")"
check "S3 the Linux CLI carries neither" "no no" "$(has "$T/lin/cyrius" "$WINWHY") $(has "$T/lin/cyrius" "$MACWHY")"
# 6.7.12 (D5): `--pie` is refused by the Windows CLI — cycc.exe has no PIE mode; 6.7.13 (D43): and by
# the x86_64 macOS CLI (a fixed-address Mach-O), never by the arm64 one (its Mach-O is always MH_PIE)
check "S4 the PE and x86_64 Mach-O CLIs carry a --pie refusal; the arm64 Mach-O, Linux and aarch64 Linux ones none" "yes yes no no no" \
    "$(has "$T/cyrius.exe" "$PIEANY") $(has "$T/cyrius_macho_x86" "$PIEANY") $(has "$T/cyrius_macho_arm" "$PIEANY") $(has "$T/lin/cyrius" "$PIEANY") $(has "$T/a64/cyrius" "$PIEANY")"
check "S4b each its own text: the PE the Windows one, the x86_64 Mach-O the macOS x86_64 one" "yes no yes no" \
    "$(has "$T/cyrius.exe" "$PIEWHY") $(has "$T/cyrius_macho_x86" "$PIEWHY") $(has "$T/cyrius_macho_x86" "$MACPIEWHY") $(has "$T/cyrius.exe" "$MACPIEWHY")"

# 6.7.12 (D6): the aarch64 Linux CLI's refusal is its own
check "S5 only the aarch64 Linux CLI carries the aarch64 refusal" "yes yes no no no no" \
    "$(has "$T/a64/cyrius" "$A64WHY") $(has "$T/a64/cyrius" "$A64TAIL") $(has "$T/lin/cyrius" "$A64WHY") $(has "$T/cyrius.exe" "$A64WHY") $(has "$T/cyrius_macho_x86" "$A64WHY") $(has "$T/cyrius_macho_arm" "$A64WHY")"

# 6.7.13: so is its `--win` refusal (cycc_aarch64's native fork has no PE emitter); 6.7.14: and the
# Mach-O CLIs' (neither Mach-O compiler emits PE; both refuse CYRIUS_TARGET_WIN, 6.7.21's a42 / a43)
check "S6 the aarch64 Linux and both Mach-O CLIs carry the --win refusal; the x86_64 Linux and PE ones none" "yes no no yes yes" \
    "$(has "$T/a64/cyrius" "$A64WINTAIL") $(has "$T/lin/cyrius" "$A64WINTAIL") $(has "$T/cyrius.exe" "$A64WINTAIL") $(has "$T/cyrius_macho_x86" "$A64WINTAIL") $(has "$T/cyrius_macho_arm" "$A64WINTAIL")"
# the stderr line is `error: --win is not available from ` + `_cli_host_emits_only()` + the PE tail;
# a Mach-O cannot run here, so the three pieces are read from each binary
WINPFX="error: --win is not available from "
check "S6m each Mach-O CLI carries the macOS --win refusal (prefix, macOS text, tail; no aarch64 text)" "yes yes yes no yes yes yes no" \
    "$(has "$T/cyrius_macho_x86" "$WINPFX") $(has "$T/cyrius_macho_x86" "$MACWHY") $(has "$T/cyrius_macho_x86" "$A64WINTAIL") $(has "$T/cyrius_macho_x86" "$A64WHY") $(has "$T/cyrius_macho_arm" "$WINPFX") $(has "$T/cyrius_macho_arm" "$MACWHY") $(has "$T/cyrius_macho_arm" "$A64WINTAIL") $(has "$T/cyrius_macho_arm" "$A64WHY")"
check "S7 only the riscv64 Linux CLI carries the riscv64 refusal" "yes no no no no no" \
    "$(has "$T/rv/cyrius" "$RVWHY") $(has "$T/lin/cyrius" "$RVWHY") $(has "$T/a64/cyrius" "$RVWHY") $(has "$T/cyrius.exe" "$RVWHY") $(has "$T/cyrius_macho_x86" "$RVWHY") $(has "$T/cyrius_macho_arm" "$RVWHY")"
# 6.8.4: the command `pulsar`, `self` and `soak` name (W14): the arm64 macOS one signs what it wrote
check "S8 only the arm64 Mach-O CLI names a command that signs the compiler it writes" "yes no no no no no" \
    "$(for c in cyrius_macho_arm cyrius_macho_x86 cyrius.exe lin/cyrius a64/cyrius rv/cyrius; do has "$T/$c" "> cycc.new && codesign -s - -f cycc.new"; done | tr '\n' ' ' | sed 's/ $//')"

check "S9 the PE, both Mach-O and the aarch64 Linux CLIs send a riscv64 kernel image to x86_64 or riscv64 Linux" "yes yes yes yes" \
    "$(has "$T/cyrius.exe" "$RVMTAIL") $(has "$T/cyrius_macho_x86" "$RVMTAIL") $(has "$T/cyrius_macho_arm" "$RVMTAIL") $(has "$T/a64/cyrius" "$RVMTAIL")"

printf 'fn main(): i64 { return 7; }\nvar r = main();\nsyscall(60, r);\n' > "$T/proj/hello.cyr"
# metal FILE -> what a riscv64 kernel image is: `elf` + e_machine, or `flat` for the boot header's "RISCV" at 0x30; none
metal() {
    if [ ! -s "$1" ]; then echo none
    elif [ "$(magic "$1")" = 7f454c46 ]; then echo "elf $(od -An -tx1 -j18 -N2 "$1" | tr -d ' \n')"
    elif [ "$(od -An -tx1 -j48 -N8 "$1" | tr -d ' \n')" = 5249534356000000 ]; then echo flat
    else echo other; fi
}

echo "== L: the Linux CLI keeps the selectors =="
# The wrapper finds the cycc (and cycc_aarch64) beside it (v6.5.42).
cp "$CC" "$T/lin/cycc"
cp "$T/cc_x" "$T/lin/cycc_aarch64"
cp "$T/cc_rv" "$T/lin/cycc_riscv64"
mkdir -p "$T/lhome"
lrun() {   # lrun OUT ARGS... -> rc; stdout+stderr in $T/l.out
    _rc=0
    (cd "$T/proj" && HOME="$T/lhome" CYRIUS_HOME="$T/lhome/.cyrius" timeout 120 "$T/lin/cyrius" build "$@") \
        > "$T/l.out" 2>&1 || _rc=$?
    echo "$_rc"
}
rc=$(lrun --agnos hello.cyr l_agnos.out)
check "L1 --agnos: rc, an ELF" "0 7f454c46" "$rc $(magic "$T/proj/l_agnos.out")"
rc=$(lrun --target=x86_64-bare-metal-elf hello.cyr l_bm.out)
check "L2 --target=x86_64-bare-metal-elf: rc, an ELF, the kernel line" "0 7f454c46 1" \
    "$rc $(magic "$T/proj/l_bm.out") $(grep -c 'kernel: entry 0x1000a8' "$T/l.out")"
rc=$(lrun --target=aarch64-bare-metal-elf hello.cyr l_bma.out)
# e_machine (bytes 18-19): 0xb7 = EM_AARCH64
check "L3 --target=aarch64-bare-metal-elf: rc, an aarch64 ELF" "0 7f454c46 b700" \
    "$rc $(magic "$T/proj/l_bma.out") $(od -An -tx1 -j18 -N2 "$T/proj/l_bma.out" 2> /dev/null | tr -d ' \n')"
for f in elf bin; do
    rc=$(lrun --target=riscv64-bare-metal-$f hello.cyr l_rv.$f)
    want="elf f300"; [ $f = elf ] || want=flat
    check "L5 --target=riscv64-bare-metal-$f: rc, the image, the kernel line" "0 $want 1" \
        "$rc $(metal "$T/proj/l_rv.$f") $(grep -cE '^  kernel: (entry 0x80200000, load base 0x80200000 \(riscv64 ELF64\)|a flat riscv64 image )' "$T/l.out")"
done
# 6.7.14 — the control for A11 / A12: x86_64 Linux resolves the x86_64 dep, --aarch64 the aarch64 one
mkdeps "$T/ldeps"
check "L4 deps, the filed two-dep manifest: plain -> dx.cyr only, --aarch64 -> da.cyr only" "0 dx.cyr | 0 da.cyr" \
    "$(deps_run "$T/ldeps" "$T/lin/cyrius" deps) | $(deps_run "$T/ldeps" "$T/lin/cyrius" deps --aarch64)"

echo "== A: the aarch64 Linux CLI, under qemu-aarch64 =="
if ! command -v qemu-aarch64 > /dev/null 2>&1; then
    echo "  SKIP (named): the A rows — qemu-aarch64 is not installed; pi runs the filed repro"
    skips=$((skips + 1))
else
    mkdir -p "$T/aproj" "$T/ahome"
    cp "$T/proj/hello.cyr" "$T/aproj/hello.cyr"
    arun() {   # arun VERB ARGS... -> rc; stdout+stderr in $T/a.out
        _rc=0
        (cd "$T/aproj" && HOME="$T/ahome" CYRIUS_HOME="$T/ahome/.cyrius" timeout 120 qemu-aarch64 "$T/a64/cyrius" "$@") \
            > "$T/a.out" 2>&1 || _rc=$?
        echo "$_rc"
    }
    arefused() { grep -cxF "error: $1 is not available from $A64WHY $A64TAIL" "$T/a.out" 2> /dev/null || :; }
    rc=$(arun build --agnos hello.cyr agnos.out)
    check "A1 build --agnos: rc 1, the named error, no output" "1 1 none" "$rc $(arefused --agnos) $(magic "$T/aproj/agnos.out")"
    rc=$(arun build --target=x86_64-bare-metal-elf hello.cyr bm.out)
    check "A2 build --target=x86_64-bare-metal-elf: rc 1, the named error, no output, no kernel line" "1 1 none 0" \
        "$rc $(arefused --target=x86_64-bare-metal-elf) $(magic "$T/aproj/bm.out") $(grep -c 'kernel: entry' "$T/a.out")"
    rc=$(arun run --agnos hello.cyr)
    check "A3 run --agnos: rc 1, the named error, nothing compiled" "1 1 0" "$rc $(arefused --agnos) $(grep -c '^compile' "$T/a.out")"
    rc=$(arun build --dry-run --target=aarch64-bare-metal-elf hello.cyr bma.out)
    check "A4 --target=aarch64-bare-metal-elf passes the early block (its dry-run line, no refusal)" "0 1 0" \
        "$rc $(grep -c '^dry-run: compile hello.cyr -> bma.out' "$T/a.out") $(grep -c 'is not available' "$T/a.out")"
    # 6.8.4 — the aarch64 Linux release has no compiler for either riscv64 kernel image
    for f in elf bin; do
        rc=$(arun build --target=riscv64-bare-metal-$f hello.cyr rvm.out)
        check "A14 build --target=riscv64-bare-metal-$f: rc 1, the named error, no output, nothing compiled" "1 1 none 0" \
            "$rc $(grep -cxF "error: --target=riscv64-bare-metal-$f is not available from $A64WHY $RVMTAIL" "$T/a.out" || :) $(magic "$T/aproj/rvm.out") $(grep -c '^compile' "$T/a.out")"
    done
    rc=$(arun build --win hello.cyr w.exe)
    check "A6 build --win: rc 1, the named error, no output, nothing compiled" "1 1 none 0" \
        "$rc $(grep -cxF "error: --win is not available from $A64WHY $A64WINTAIL" "$T/a.out" || :) $(magic "$T/aproj/w.exe") $(grep -c '^compile' "$T/a.out")"
    cp "$CC" "$T/a64/cycc"     # an x86_64 stand-in: qemu-user execs the child on the host
    rc=$(arun build hello.cyr plain.out)
    check "A5 a plain build's progress label names the host's arch" "0 1" "$rc $(grep -c '^compile hello.cyr -> plain.out \[aarch64\] OK' "$T/a.out")"
    # 6.7.13: the cycc beside the CLI is the tree's native aarch64 compiler (what pi ships), run
    # under qemu by a wrapper; no cycc_aarch64 exists anywhere the CLI looks.
    CC_USE="$T/cc_x"; build "$T/a64/cycc_native" X=1 < src/main_aarch64_native.cyr; chmod +x "$T/a64/cycc_native"
    rm -f "$T/a64/cycc"
    printf '#!/bin/sh\nexec qemu-aarch64 "%s/a64/cycc_native" "$@"\n' "$T" > "$T/a64/cycc"; chmod +x "$T/a64/cycc"
    rc=$(arun build hello.cyr plain.out)
    rc=$(arun build --aarch64 hello.cyr a.out)
    prc=0; timeout 60 qemu-aarch64 "$T/aproj/a.out" > /dev/null 2>&1 || prc=$?
    same=differs; cmp -s "$T/aproj/a.out" "$T/aproj/plain.out" && same=same
    check "A7 build --aarch64 runs the host's cycc: rc 0, an aarch64 ELF, the plain build's image, exits 7" "0 7f454c46 b700 same 7" \
        "$rc $(magic "$T/aproj/a.out") $(od -An -tx1 -j18 -N2 "$T/aproj/a.out" 2> /dev/null | tr -d ' \n') $same $prc"
    rc=$(arun build --target=aarch64-bare-metal-elf hello.cyr kk.out)
    check "A8 --target=aarch64-bare-metal-elf runs the host's cycc: rc 0, an aarch64 ELF, the aarch64 kernel line" "0 7f454c46 b700 1" \
        "$rc $(magic "$T/aproj/kk.out") $(od -An -tx1 -j18 -N2 "$T/aproj/kk.out" 2> /dev/null | tr -d ' \n') $(grep -c 'kernel: entry 0x40000078, load base 0x40000000 (aarch64 ELF64)' "$T/a.out")"
    rc=$(arun build --aarch64 --target=aarch64-bare-metal-elf hello.cyr pair.out)
    same=differs; [ -s "$T/aproj/kk.out" ] && cmp -s "$T/aproj/kk.out" "$T/aproj/pair.out" && same=same
    check "A9 the D20 pair --aarch64 --target=aarch64-bare-metal-elf: rc 0, A8's image" "0 same" "$rc $same"
    # `run --aarch64` execs the program itself, never /usr/bin/qemu-aarch64 (absent on an aarch64
    # host). Read from qemu's syscall trace: here, without binfmt, the direct exec is ENOEXEC.
    (cd "$T/aproj" && HOME="$T/ahome" CYRIUS_HOME="$T/ahome/.cyrius" timeout 120 qemu-aarch64 -strace "$T/a64/cyrius" run --aarch64 hello.cyr) \
        > "$T/a.out" 2>&1 || :
    check "A10 run --aarch64 execs the program directly (no qemu-aarch64 exec)" "0 1" \
        "$(grep -ac 'execve("/usr/bin/qemu-aarch64"' "$T/a.out" || :) $(grep -ac 'execve("[^"]*/cyrius-[0-9]*/run"' "$T/a.out" || :)"
    # 6.7.14 — a dep's `target` arch axis on the aarch64 Linux CLI: its own arch, not `_arch`'s X86
    # default (it vendored dx.cyr, the x86_64 dep, on a plain run)
    mkdeps "$T/adeps"
    check "A11 deps, the filed two-dep manifest: a plain run vendors the aarch64 dep only" "0 da.cyr" \
        "$(deps_run "$T/adeps" qemu-aarch64 "$T/a64/cyrius" deps)"
    check "A12 deps --aarch64: the aarch64 dep only" "0 da.cyr" \
        "$(deps_run "$T/adeps" qemu-aarch64 "$T/a64/cyrius" deps --aarch64)"
    # 6.8.2 — the aarch64 Linux release has no riscv64 compiler
    rc=$(arun build --riscv64 hello.cyr rv.out)
    check "A13 build --riscv64: rc 1, the named error, no output, nothing compiled" "1 1 none 0" \
        "$rc $(grep -cxF "error: --riscv64 is not available from $A64WHY $RVTAIL" "$T/a.out" || :) $(magic "$T/aproj/rv.out") $(grep -c '^compile' "$T/a.out")"
fi

echo "== R: the riscv64 Linux CLI, under qemu-riscv64 =="
if ! command -v qemu-riscv64 > /dev/null 2>&1; then
    echo "  SKIP (named): the R rows — qemu-riscv64 is not installed; the rv leg runs the CLI on the board"
    skips=$((skips + 1))
else
    mkdir -p "$T/rproj" "$T/rhome"
    cp "$T/proj/hello.cyr" "$T/rproj/hello.cyr"
    rrun() {   # rrun VERB ARGS... -> rc; stdout+stderr in $T/r.out
        _rc=0
        (cd "$T/rproj" && HOME="$T/rhome" CYRIUS_HOME="$T/rhome/.cyrius" timeout 120 qemu-riscv64 "$T/rv/cyrius" "$@") \
            > "$T/r.out" 2>&1 || _rc=$?
        echo "$_rc"
    }
    rrefused() {   # ROW FLAG TAIL: `build FLAG`, refused with nothing compiled or written
        rc=$(rrun build "$2" hello.cyr no.out)
        check "$1 build $2: rc 1, the named error, no output, nothing compiled" "1 1 none 0" \
            "$rc $(grep -cxF "error: $2 is not available from $RVWHY $3" "$T/r.out" || :) $(magic "$T/rproj/no.out") $(grep -c '^compile' "$T/r.out")"
    }
    # the CLI's cycc: the native compiler, run under qemu by a wrapper; no cycc_riscv64 or cycc_aarch64 is anywhere
    CC_USE="$T/cc_rv"; build "$T/rv/cycc_native" X=1 < src/main_riscv64.cyr; chmod +x "$T/rv/cycc_native"
    printf '#!/bin/sh\nexec qemu-riscv64 "%s/rv/cycc_native" "$@"\n' "$T" > "$T/rv/cycc"; chmod +x "$T/rv/cycc"
    rrefused R1 --agnos "$A64TAIL"
    rrefused R2 --target=x86_64-bare-metal-elf "$A64TAIL"
    rrefused R3 --target=aarch64-bare-metal-elf "(build aarch64 bare-metal images on x86_64 or aarch64 Linux)"
    rrefused R4 --win "$A64WINTAIL"
    rrefused R5 --aarch64 "(build aarch64 programs on x86_64 or aarch64 Linux)"
    rc=$(rrun build --aarch64 --target=js hello.cyr no.js)
    check "R6 --aarch64 --target=js: the two-targets line" "1 1 none" \
        "$rc $(grep -cxF 'error: --aarch64 and --target=js select two emit targets; pass one' "$T/r.out" || :) $(magic "$T/rproj/no.js")"
    rc=$(rrun build hello.cyr plain.out)
    prc=0; timeout 60 qemu-riscv64 "$T/rproj/plain.out" > /dev/null 2>&1 || prc=$?
    check "R7 a plain build says [riscv64], is a riscv64 ELF and exits 7" "0 1 f300 7" \
        "$rc $(grep -c '^compile hello.cyr -> plain.out \[riscv64\] OK' "$T/r.out") $(od -An -tx1 -j18 -N2 "$T/rproj/plain.out" 2> /dev/null | tr -d ' \n') $prc"
    rc=$(rrun build --riscv64 hello.cyr rv.out)
    same=differs; cmp -s "$T/rproj/rv.out" "$T/rproj/plain.out" && same=same
    check "R8 build --riscv64 runs the host's cycc: rc 0, the plain build's image" "0 same" "$rc $same"
    (cd "$T/rproj" && HOME="$T/rhome" CYRIUS_HOME="$T/rhome/.cyrius" timeout 120 qemu-riscv64 -strace "$T/rv/cyrius" run --riscv64 hello.cyr) \
        > "$T/r.out" 2>&1 || :
    check "R9 run --riscv64 execs the program directly (no qemu-riscv64 exec)" "0 1" \
        "$(grep -ac 'execve("/usr/bin/qemu-riscv64' "$T/r.out" || :) $(grep -ac 'execve("[^"]*/cyrius-[0-9]*/run"' "$T/r.out" || :)"
    # 6.8.4 — both riscv64 kernel images are this host's own compiler's: what the cross compiler writes for the same source
    for f in elf bin; do
        rc=$(rrun build --target=riscv64-bare-metal-$f hello.cyr rvm.$f)
        want="elf f300"; [ $f = elf ] || want=flat
        same=differs; [ -s "$T/rproj/rvm.$f" ] && cmp -s "$T/rproj/rvm.$f" "$T/proj/l_rv.$f" && same=same
        check "R12 build --target=riscv64-bare-metal-$f: rc 0, the image, L5's bytes" "0 $want same" "$rc $(metal "$T/rproj/rvm.$f") $same"
        rc=$(rrun build --riscv64 --target=riscv64-bare-metal-$f hello.cyr rvp.$f)
        same=differs; [ -s "$T/rproj/rvp.$f" ] && cmp -s "$T/rproj/rvp.$f" "$T/rproj/rvm.$f" && same=same
        check "R13 with --riscv64, which names the same target: the same bytes" "0 same" "$rc $same"
    done
    mkdeps "$T/rdeps"
    mkdir -p "$T/rdeps/dr/dist"
    printf 'fn dr_f(): i64 { return 3; }\n' > "$T/rdeps/dr/dist/dr.cyr"
    printf '\n[deps.dr]\npath = "../dr"\ntarget = "riscv64"\nmodules = ["dist/dr.cyr"]\n' >> "$T/rdeps/proj/cyrius.cyml"
    check "R10 deps, the two-dep manifest and a riscv64 dep: a plain run takes the riscv64 one only" "0 dr.cyr" \
        "$(deps_run "$T/rdeps" qemu-riscv64 "$T/rv/cyrius" deps)"
    check "R11 deps --riscv64: the same" "0 dr.cyr" \
        "$(deps_run "$T/rdeps" qemu-riscv64 "$T/rv/cyrius" deps --riscv64)"
fi

echo "== W: the Windows CLI, under wine =="
if ! command -v wine > /dev/null 2>&1 || ! command -v winepath > /dev/null 2>&1; then
    echo "  SKIP (named): the W rows — wine is not installed; the Windows CLI is covered only by the cass leg"
    skips=$((skips + 1))
else
    # A PRIVATE prefix, and wine's own HOME / XDG_CACHE_HOME under $T (a fresh prefix writes $HOME/.cache).
    export WINEPREFIX="$WP" HOME="$T/whome" XDG_CACHE_HOME="$T/whome/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
    mkdir -p "$T/whome" "$T/w/bin" "$T/w/ch" "$T/w/proj"
    cp "$T/cyrius.exe" "$T/w/bin/cyrius.exe"
    CC_USE="$T/cc_win"; build "$T/w/bin/cycc.exe" X=1 < src/main_win.cyr
    cp "$T/proj/hello.cyr" "$T/w/proj/hello.cyr"
    wine cmd /c exit 0 > /dev/null 2>&1 || true   # create the prefix before winepath needs it
    CH=$(winepath -w "$T/w/ch" 2> /dev/null)
    [ -n "$CH" ] || { echo "FAIL: $G — winepath could not map the throwaway CYRIUS_HOME"; exit 1; }
    wrun() {   # wrun VERB ARGS... -> rc; stdout in $T/w.out, stderr in $T/w.err
        _rc=0
        (cd "$T/w/proj" && CYRIUS_HOME="$CH" timeout 300 wine "$T/w/bin/cyrius.exe" "$@") \
            > "$T/w.out" 2> "$T/w.err" || _rc=$?
        echo "$_rc"
    }
    # refused FLAG -> "rc lines" : rc, and how many stderr lines are exactly the decided text
    refused() {
        _want="error: $1 is not available from $WINWHY $TAIL"
        echo "$(grep -cxF "$_want" "$T/w.err" 2> /dev/null || :)"
    }
    rc=$(wrun build --agnos hello.cyr agnos.out)
    check "W1 build --agnos: rc 1, the named error, no output" "1 1 none" \
        "$rc $(refused --agnos) $(magic "$T/w/proj/agnos.out")"
    rc=$(wrun build --target=x86_64-bare-metal-elf hello.cyr bm.out)
    check "W2 build --target=x86_64-bare-metal-elf: rc 1, the named error, no output, no kernel line" "1 1 none 0" \
        "$rc $(refused --target=x86_64-bare-metal-elf) $(magic "$T/w/proj/bm.out") $(cat "$T/w.out" "$T/w.err" | grep -c 'kernel: entry')"
    rc=$(wrun build --target=aarch64-bare-metal-elf hello.cyr bma.out)
    check "W3 build --target=aarch64-bare-metal-elf: rc 1, the named error, no output" "1 1 none" \
        "$rc $(refused --target=aarch64-bare-metal-elf) $(magic "$T/w/proj/bma.out")"
    for f in elf bin; do
        rc=$(wrun build --target=riscv64-bare-metal-$f hello.cyr rvm.out)
        check "W16 build --target=riscv64-bare-metal-$f: rc 1, the named error, no output" "1 1 none" \
            "$rc $(grep -cxF "error: --target=riscv64-bare-metal-$f is not available from $WINWHY $RVMTAIL" "$T/w.err" || :) $(magic "$T/w/proj/rvm.out")"
    done
    printf 'old\n' > "$T/w/proj/keep.out"
    rc=$(wrun build --agnos hello.cyr keep.out)
    kept=changed
    [ "$(cat "$T/w/proj/keep.out" 2> /dev/null)" = old ] && kept=untouched
    check "W4 build --agnos over an existing output: rc 1, the file untouched" "1 untouched" "$rc $kept"
    rc=$(wrun run --agnos hello.cyr)
    check "W5 run --agnos (another verb): rc 1, the named error, nothing run" "1 1 0" \
        "$rc $(refused --agnos) $(grep -c 'compile' "$T/w.out")"
    rc=$(wrun build hello.cyr plain.exe)
    check "W6 a plain build: rc 0, a PE" "0 4d5a" "$rc $(magic "$T/w/proj/plain.exe" | cut -c1-4)"
    prc=0
    (cd "$T/w/proj" && timeout 120 wine ./plain.exe) > /dev/null 2>&1 || prc=$?
    check "W7 the plain build runs and exits 7" 7 "$prc"
    rc=$(wrun build --win hello.cyr w.exe)
    check "W8 --win stays accepted (a no-op on the Windows CLI): rc 0, a PE" "0 4d5a" \
        "$rc $(magic "$T/w/proj/w.exe" | cut -c1-4)"
    rc=$(wrun build --dry-run --target=cx hello.cyr out.cyx)
    check "W9 --target=cx reaches its own arm (dry-run: emit-cx)" "0 1" "$rc $(grep -c '^dry-run: emit-cx hello.cyr' "$T/w.out")"
    rc=$(wrun build --dry-run --target=js hello.cyr out.js)
    check "W10 --target=js reaches its own arm (dry-run: emit-js)" "0 1" "$rc $(grep -c '^dry-run: emit-js hello.cyr' "$T/w.out")"
    # 6.7.12 (D5): `--pie` built the same image as a plain build at rc 0 (cycc.exe then read no CYRIUS_PIE)
    rc=$(wrun build --pie hello.cyr pie.exe)
    check "W11 build --pie: rc 1, the named error, no output, nothing compiled" "1 1 none 0" \
        "$rc $(grep -cxF "$PIEFULL" "$T/w.err" || :) $(magic "$T/w/proj/pie.exe") $(grep -c 'compile' "$T/w.out")"
    printf 'old\n' > "$T/w/proj/keep.exe"
    rc=$(wrun build --pie hello.cyr keep.exe)
    kept=changed
    [ "$(cat "$T/w/proj/keep.exe" 2> /dev/null)" = old ] && kept=untouched
    check "W12 build --pie over an existing output: rc 1, the file untouched" "1 untouched" "$rc $kept"
    # 6.8.2 — the Windows release has no riscv64 compiler
    rc=$(wrun build --riscv64 hello.cyr rv.out)
    check "W13 build --riscv64: rc 1, the named error, no output" "1 1 none" \
        "$rc $(grep -cxF "error: --riscv64 is not available from $WINWHY $RVTAIL" "$T/w.err" || :) $(magic "$T/w/proj/rv.out")"
    # 6.8.4 — a cyrius checkout, whose tracked build/cycc is an x86_64 Linux program: `pulsar` and `self` refuse and name the
    # command that builds src/main_win.cyr with the installed compiler, in a home with a space in its path; cmd.exe is
    # given that line as it was printed.
    CO="$T/w/co"; mkdir -p "$CO/build" "$CO/src" "$T/w/a home/bin"
    cp "$T/w/bin/cycc.exe" "$T/w/a home/bin/"; cp "$T/cc_win" "$CO/build/cycc"; cp "$T/proj/hello.cyr" "$CO/src/main_win.cyr"
    printf '[package]\nname = "cyrius"\nversion = "0.0.0"\n' > "$CO/cyrius.cyml"
    wine "$T/w/bin/cycc.exe" < "$CO/src/main_win.cyr" > "$T/w/want.exe" 2> /dev/null || true
    for v in pulsar self; do
        rc=0; (cd "$CO" && CYRIUS_HOME="$(winepath -w "$T/w/a home" 2> /dev/null)" CYRIUS_RESOLVED=1 timeout 300 wine "$T/w/bin/cyrius.exe" $v) > "$T/w.out" 2> "$T/w.err" || rc=$?
        grep ' > cycc\.new\.exe' "$T/w.err" > "$CO/line.bat" || :
        (cd "$CO" && timeout 300 wine cmd /c line.bat) > /dev/null 2>&1 || :
        same=differs; [ -s "$T/w/want.exe" ] && cmp -s "$CO/cycc.new.exe" "$T/w/want.exe" && same=same
        n=0; grep -E 'x86-64 Linux-host verb|self-host: \./build/cycc is an x86_64 Linux program' "$T/w.err" > /dev/null && n=1
        check "W14 $v in a checkout: rc 1, named, and cmd.exe runs the command it names" "1 1 1 same" "$rc $n $(wc -l < "$CO/line.bat" | tr -d ' ') $same"
        rm -f "$CO/line.bat"; mv -f "$CO/cycc.new.exe" "$T/w/own.exe" 2> /dev/null || :
    done
    # ... and with a compiler of its own as build/cycc.exe, which is what cmd.exe starts for ./build/cycc, `self` starts it
    # (over a program that is no compiler, so its second step writes nothing)
    cp "$T/w/bin/cycc.exe" "$CO/build/cycc.exe"; rc=0
    (cd "$CO" && CYRIUS_HOME="$(winepath -w "$T/w/a home" 2> /dev/null)" CYRIUS_RESOLVED=1 timeout 300 wine "$T/w/bin/cyrius.exe" self) > "$T/w.out" 2> "$T/w.err" || rc=$?
    check "W15 self beside a build/cycc.exe: not refused, the second step runs" "0 1" \
        "$(grep -c 'is an x86_64 Linux program' "$T/w.err") $(grep -c 'self-host step 2 (the compiler step 1 built' "$T/w.err")"
    _wine_down "$WP"
fi

echo ""
if [ "$fails" -gt 0 ]; then
    for f in l.out a.out r.out w.out w.err; do [ -s "$T/$f" ] && { echo "  ($f, first lines)"; sed -n '1,6p' "$T/$f" | sed 's/^/    /'; }; done
    echo "FAIL: $G — $fails of $checks checks failed"
    exit 1
fi
if [ "$skips" -gt 0 ]; then
    echo "SKIP: $G — $skips leg(s) could not run here (named above); all $checks checks that ran passed (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS: $G — $checks checks"
exit 0
