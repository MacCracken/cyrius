#!/bin/sh
# FORK FLAG PARITY — every compiler fork honours the same command-line flags.
#
# WHY (6.6.20): each src/main*.cyr fork hand-copies its argv walker, and the copies drifted.
# fork_version_parity.sh holds `--version`; this gate holds the rest, row by row, on every fork
# that can execute here: x86 directly, the aarch64 cross (an x86 binary), the aarch64 and native
# aarch64 compilers under qemu-aarch64, the cx driver, the PE host stage directly and cycc.exe
# under wine. The two Mach-O drivers cannot execute on Linux — their argv arms are run on ecb/ach
# by scripts/cross-os-selfhost.sh. qemu and wine are emulation, not hardware: pi and cass run the
# real thing at the release gate.
#
# Rows:
#   strict   — (6.7.19's D6) every runnable fork reads `--strict`: one public fn defined in two
#              files is refused naming both (rc 1, no output) where without the flag it is the
#              duplicate warning (rc 0); a clean program's output is byte-identical with the flag;
#              only the whole word sets it (`--strict-pin` does not). Statically, every src/main*.cyr
#              argv arm sets `_strict_mode` (the two Mach-O drivers cannot execute here: their
#              rows were run by hand on ecb / ach). From 6.6.20 (DEAD-07, which removed a global
#              six walkers wrote and nothing read) through 6.7.18 the flag was a no-op.
#   syntax   — `--syntax-only` makes a file whose only fault is an unresolved name compile
#              clean (rc 0), and without it the same file is rc 1 naming the name
#              (anti-vacuous). `cyrius lint`'s pre-pass passes the flag on every host; the
#              aarch64 /proc walkers and the macOS argv scan never read it, so lint refused
#              valid multi-file module files on pi, ecb and ach. (REFACTOR-01) The cx driver
#              (all four of its per-target argv blocks) reads it too, for parity. (REVBE-02)
#   pie      — every aarch64 ELF compiler honours `--pie` and CYRIUS_PIE=1 (ET_DYN that runs) and
#              defaults to ET_EXEC; the arm64 macOS compiler reads them too (6.7.21's a40), inert: every
#              arm64 Mach-O is MH_PIE (machoknobs). The native aarch64 fork read neither and wrote
#              ET_EXEC, rc 0. (6.7.21's a35) So do the x86 forks in their ELF mode — cycc, the PE host
#              stage and cycc.exe with CYRIUS_TARGET_WIN=0: src/main_win.cyr read neither (both of its
#              argv walks) and wrote ET_EXEC, rc 0. (6.7.21's a39) In their PE mode — CYRIUS_TARGET_WIN=1,
#              CYRIUS_TARGET_EFI=1 and, on the PE host stage and cycc.exe, no format named (their
#              default) — CYRIUS_PIE=1 and --pie are refused before the compile: rc 1, no output, stderr
#              exactly the one line naming the PE and the PIE knob. cycc wrote a PE whose rip-relative
#              code the fixed-base PE layout did not fit — it faulted at load (0xC0000005 on cass), rc 0
#              — and since a35 cycc.exe wrote it too. Controls: `--version` / `--emit-js` still answer
#              under PE + PIE; CYRIUS_PIE=1 beside CYRIUS_MACHO=1 builds the Mach-O and beside
#              CYRIUS_TARGET_AGNOS=1 the agnos ET_DYN. Static: every src/main*.cyr that can write a PE
#              (reads CYRIUS_TARGET_WIN / CYRIUS_TARGET_EFI) and reads PIE calls `_x86_pe_pie_refused`;
#              main_aarch64.cyr, main_aarch64_native.cyr, main_aarch64_macho.cyr and main_x86_macho.cyr
#              read PIE and write no PE (ELF / Mach-O only; they read the PE knobs only to refuse them —
#              a64fmt, machofmt).
#   macho    — the native aarch64 fork, which has no Mach-O emitter, REFUSES CYRIUS_MACHO_ARM=1
#              by name (rc 1, no output). It compiled the program and wrote 0 bytes, rc 0.
#              (6.7.21) The x86 forks, which have no arm64 emitter (cycc, the PE host stage,
#              cycc.exe), refuse it BEFORE the compile: rc 1, no output, the refusal the only
#              diagnostic. They refused only at emit, after a "syscall N not routed by the Mach-O
#              ARM translation" warning per syscall in the program (130 for a stdlib program).
#   formats  — (6.7.21's a36) the x86 forks (cycc, the PE host stage, cycc.exe) refuse two output
#              formats named at once — every pair of PE (CYRIUS_TARGET_WIN=1 / CYRIUS_TARGET_EFI=1),
#              Mach-O (CYRIUS_MACHO=1) and agnos (CYRIUS_TARGET_AGNOS=1), the PE named by both of its
#              knobs, and all three: rc 1, no output, stderr exactly one line naming the knobs (the
#              CLI's 6.7.12 D20 wording, "select two emit targets"). They built rc 0 from three
#              precedences (a Mach-O from the Windows stdlib arms with Win64 codegen; agnos codegen in a
#              PE or Mach-O image). Controls: CYRIUS_TARGET_WIN=1 with CYRIUS_TARGET_EFI=1 is one format
#              (CYRIUS_TARGET_EFI=1's UEFI PE) and CYRIUS_TARGET_WIN=0 names none (beside CYRIUS_MACHO=1,
#              the Mach-O); `--version` and `--emit-js` still answer under a pair (they branch off above
#              the knobs). Static: every src/main*.cyr that reads two families' knobs calls the refusal —
#              but the aarch64 forks, which read the PE / x86_64 Mach-O / agnos knobs only to refuse each
#              one (a64fmt: they write none of them), and the x86 Mach-O compiler refuses them beside its
#              own format through `_x86_formats_exclusive` (machofmt); the cx compiler reads every one
#              only to refuse it (cxfmt: it writes cx bytecode alone).
#   caps     — (6.7.21) the count knobs (CYRIUS_REGALLOC_PICKER_CAP / _AUTO_CAP)
#              read their value's leading digits on the x86 forks (cycc, the PE host stage, cycc.exe —
#              which read neither before a35): `K=0x`
#              writes `K=0`'s bytes, rc 0, and `K=0` differs from the run without it (anti-vacuous).
#              The driver's four hand loops stopped at a byte above `9` (a letter, `:` ...) by
#              re-testing a byte 99,999 past the 256-byte env scratch (a byte below `0` ended them):
#              a cap of `2x` faulted cycc, rc 139, no output.
#   ir       — (6.8.8, the user's E6) CYRIUS_IR asked for passes that are gone, and every compiler refuses it before the
#              compile, whatever it asks for (1, 2, 3 or a word): rc 1, no output, exactly one line, which names
#              CYRIUS_RELEASE=1 and `cyrius build --release`. `0` and an empty one asked for nothing: image and stderr are
#              the plain build's byte for byte. `--version` answers under it. Static: every src/main*.cyr asks, so the
#              macOS compilers too, which cannot run here.
#   x86knobs — (6.7.21, static) cycc, cycc.exe and the x86 Mach-O compiler read every knob that
#              shapes cycc's code the same way: the shared reader `_x86_regalloc_knobs`, CYRIUS_PIE and --pie, CYRIUS_FRAMETRIM,
#              CYRIUS_RELOADELIM, and the initial jump registered for the compaction
#              (`_wpjs_add_raw`). The x86 Mach-O compiler read none of them. HARDWARE (ach, real Intel macOS, 6.7.21): the native compiler built
#              from this tree (cross == native == native2) writes `CYRIUS_MACHO=1 cycc`'s image byte
#              for byte under CYRIUS_FRAMETRIM=0, CYRIUS_RELOADELIM=0, CYRIUS_REGALLOC_PICKER_CAP=0,
#              _AUTO_CAP=0 / =0x, CYRIUS_IR=3 (+ FOLD_OFF / LASE_OFF / DCE_CAP=0 / DSE_CAP=0),
#              CYRIUS_IR=2 (the dump too), CYRIUS_PIE=1 and --pie — 14 of 14, each image runs; the
#              6.7.20-shaped compiler differed in 12 (it wrote the plain image).
#   kernel   — every aarch64 compiler honours CYRIUS_KERNEL=1 (what `cyrius build
#              --target=aarch64-bare-metal-elf` injects) and CYRIUS_KERNEL_BASE: the image's
#              entry is base + 0x78 and it is byte-identical to the cross's. The native fork read
#              neither: asked for a kernel image it wrote a 65 KB userland ELF, rc 0, without a word.
#              (6.7.21's a40) Every compiler that writes Mach-O answers CYRIUS_KERNEL=1 as it answers a
#              `kernel;` source — the Mach-O writer's refusal, rc 1, no output, stderr exactly
#              "error: `kernel;` is not supported for x86_64 (arm64) Mach-O output (...)", with
#              CYRIUS_KERNEL_BASE / CYRIUS_ELF64_KERNEL beside it too; alone, those two leave the Mach-O
#              byte for byte: cycc, the PE host stage, cycc.exe (CYRIUS_MACHO=1) and cycc_aarch64
#              (CYRIUS_MACHO_ARM=1) here; the two native Mach-O compilers on ach / ecb (static rows:
#              machoknobs). Those read neither knob and wrote the plain userland Mach-O, rc 0.
#              (6.8.4) The riscv64 compiler honours both, and CYRIUS_KERNEL_FLAT=1, the image with no ELF
#              round it: one image, whichever of the knob and the `kernel;` line asked for it, --pie or not;
#              the flat file is the ELF's one segment byte for byte, at any base; a base that is no page's
#              address is refused by name, rc 1, no output. An x86_64 or aarch64 kernel image has no such form:
#              CYRIUS_KERNEL_FLAT=1 leaves it byte for byte.
#              (6.8.5, kernel-base) A base that cannot be read is refused by every compiler that writes a kernel
#              image, with one text. x86_64 and aarch64 linked it at their default without a word. An empty one is
#              none; without a kernel image, and for a PE, which has no such base, the text is not judged.
#   machoknobs — (6.7.21's a40, static) src/main_x86_macho.cyr reads every knob src/main.cyr reads and
#              src/main_aarch64_macho.cyr every knob src/main_aarch64.cyr reads (derived), --pie too;
#              exempt by name only the knob selecting the fork's own format (CYRIUS_MACHO / CYRIUS_MACHO_ARM),
#              CYRIUS_PROF and CYRIUS_DEBUG_PHASES (see the block). Through 6.7.21's a40 every format knob was
#              exempt, and the x86 Mach-O compiler read none of them.
#   machofmt — (6.7.21's a42, static) the x86 Mach-O compiler, whose format is fixed, refuses before
#              PREPROCESS what its twin `CYRIUS_MACHO=1 cycc` refuses: CYRIUS_MACHO_ARM=1 with the twin's
#              "requires the aarch64 backend" naming this compiler, then CYRIUS_TARGET_WIN / _EFI / _AGNOS
#              through `_x86_formats_exclusive` with its fixed format (2), named first as "the x86_64 Mach-O
#              output" (src/backend/x86/fixup.cyr). It read none of them and wrote its plain x86_64 Mach-O,
#              rc 0. The arm64 macOS compiler's twin `CYRIUS_MACHO_ARM=1 cycc_aarch64` refuses them as every
#              aarch64 compiler does (a64fmt). HARDWARE: ach / ecb, the formats section's note — and
#              cross-os-selfhost.sh's FMT rows.
#   a64fmt   — (6.7.21's a43) the aarch64 compilers refuse the x86-only output formats — CYRIUS_TARGET_WIN=1
#              / CYRIUS_TARGET_EFI=1 (a PE), CYRIUS_MACHO=1 (an x86_64 Mach-O), CYRIUS_TARGET_AGNOS=1 — before
#              the compile: rc 1, no output, stderr exactly one line naming the first knob set in cycc's order
#              (EFI over WIN, then MACHO, then AGNOS) and the compiler — "error: <KNOB>=1 requires the x86_64
#              backend. Use ./build/cycc, not ./build/cycc_aarch64." from cycc_aarch64 (directly, under qemu,
#              and as the twin `CYRIUS_MACHO_ARM=1 cycc_aarch64`), the native one naming itself (after its
#              CYRIUS_MACHO_ARM refusal: cycc's order). Each wrote its plain aarch64 image, rc 0, without a
#              word, where cycc refuses the mirror knob CYRIUS_MACHO_ARM=1. Controls: `=0` leaves the plain
#              image byte for byte; `--version` and `--emit-js` still answer under a knob. Static: the three
#              aarch64 forks (the arm64 macOS one too, which cannot run here) pass the four reads to
#              `_a64_x86_format_refused` (src/backend/aarch64/fixup.cyr) after the TS modes (the TS driver
#              include, below the argv scan's --version) and before PREPROCESS with their own `who`
#              (0 cycc_aarch64, 1 native, 2 arm64 macOS) and exit 1 on it; the helper names EFI, WIN,
#              MACHO, AGNOS in that order, each SYS_WRITE count its literal's length. HARDWARE:
#              cross-os-selfhost.sh's pi leg (FMT_FAIL: the native compiler n1 and main_aarch64.cyr's r1, built
#              on the ARM board) and ecb leg (FMT_FAIL: the arm64 macOS compiler r1r, whose --version and
#              --emit-js it also runs under CYRIUS_TARGET_WIN=1) — rc 1, 0 B, exactly the line, `=0` the plain
#              image; the measurement is the formats section's note.
#   cxfmt    — (6.7.21's a44) the cx compiler (cycc_cx; cx.exe, the same driver built as a PE, under wine)
#              answers every output knob another fork reads: the seven that name a format or mode it
#              cannot write are refused, before the compile and before its arena:
#              rc 1, no output, stderr exactly one line naming the first set in cycc's order —
#              CYRIUS_MACHO_ARM=1 ("requires the aarch64 backend. Use ./build/cycc_aarch64, not
#              ./build/cycc_cx."), CYRIUS_TARGET_EFI=1 over _WIN=1, CYRIUS_MACHO=1, CYRIUS_TARGET_AGNOS=1
#              ("requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx."), PIE (CYRIUS_PIE=1
#              over --pie: "the cx bytecode output and <it> select two emit targets (PIE names an ELF output,
#              and a .cyx is none); set one"), CYRIUS_KERNEL=1 (a `kernel;` source's line). It read none of
#              them and wrote its plain .cyx, rc 0, without a word. Controls: `=0` and WIN=yes, and
#              CYRIUS_ELF64_KERNEL / CYRIUS_KERNEL_BASE / CYRIUS_KERNEL_FLAT alone (a kernel image's shape only; cycc's
#              own image is unchanged under each) leave the .cyx byte for byte; `--version` answers under a knob;
#              `--syntax-only` is refused under one, as on cycc. Static: the call's eight reads, after the
#              argv walks and before the arena and PREPROCESS; the helper's order, its decided lines whole.
#              The agnos build of cycc_cx: tests/gates/platform/agnos_peer_fake_kernel.sh axis 14 (C11);
#              HARDWARE: cross-os-selfhost.sh's CXK rows on all four hosts (the formats section's note).
#   census   — (6.7.21's a44, static) the class closes: every src/main*.cyr (derived, floor 7) reads every
#              output knob any of them reads (derived: the `_env_var_is_1` / `_read_env` CYRIUS_* names,
#              floor 9, and --pie in every argv walk), exempt only by a CENSUS_EXEMPT row naming its kind
#              (`-` no byte of an image, `selector` the fork's own format, `honoured` answered as cycc does
#              without a read) and its reason; a row that exempts nothing is RED.
#   kmorder  — (6.7.21, static) every x86 fork runs a kernel-mode program in src/main.cyr's order: the
#              program, then the deferred gvar inits, which warn of each initializer left to that late
#              replay (`_gvk_arm`); in every other mode the gvar inits first. The block from
#              `_tl_enum_inits(S);` to `_eb_end();` in src/main_win.cyr and src/main_x86_macho.cyr —
#              comments, blank lines and the CYRIUS_PROF timings out — is src/main.cyr's, after a
#              `var _init_km` read of kmode. The x86 Mach-O compiler ran the gvar inits first in kernel
#              mode too, so its refusal of a Mach-O kernel came without the late-initializer warnings
#              `CYRIUS_MACHO=1 cycc` prints before it. HARDWARE: ach, the kernel section's note.
#   bounds   — (6.7.8, C2-7) every runnable fork decides the bounds-checked mode the same way (the
#              shared PREPROCESS's `_bnd_setup`): the CYRIUS_BOUNDS predefine, observed through an
#              `#ifdef CYRIUS_BOUNDS` arm that names an undeclared marker (rc 1 naming it = on, rc
#              0 = off) — unset off; CYRIUS_BOUNDS=1 on; a `#bounds` line on; `#bounds` with
#              CYRIUS_BOUNDS=0 off; CYRIUS_BOUNDS=2 refused by name. The Mach-O drivers read the
#              env through their envp walk, which cannot run here: the same rows (and a misplaced
#              `#bounds` refused) were measured by hand at C2-7 on ecb (Mach-O arm64), ach (Mach-O
#              x86_64), pi (native aarch64) and cass (cycc.exe), cross-built from this tree.
#   coverage — (6.7.10, P5B-1) every runnable fork decides the execution-coverage mode the same way
#              (the shared PREPROCESS's `_cov_setup`), observed as the bounds rows observe theirs:
#              unset off; CYRIUS_COVERAGE=1 + CYRIUS_COVERAGE_FILE on; =0 off; empty off; =1 with no
#              FILE refused by name; =2 refused by name. The Mach-O drivers' rows run on ecb / ach.
#
# MUTATION LEDGER (6.6.20, scratch copies of src/, never the repo). Since 6.8.1 a live row is named by the driver's
# label in tests/gates/drivers.inc: `a64` was a64_cross here, `a64@qemu-aarch64` aarch64_qemu, `a64n` native_qemu,
# `a64m` a64_twin, `win` win_host, `win@wine` cycc.exe_wine, `cx@wine` cx.exe_wine.
#   real tree                                          -> GREEN
#   (6.7.19) the `--strict` arm deleted from main_aarch64.cyr
#                                                      -> RED "strict: src/main_aarch64.cyr" + "strict a64_cross"
#                                                         + "strict aarch64_qemu"
#   (6.7.19) the GetCommandLineW `--strict` arms deleted from main_win.cyr and main_cx.cyr
#                                                      -> RED the two static rows + "strict cycc.exe_wine"
#                                                         + "strict cx.exe_wine"
#   (6.7.19 review) `_fm_resolve` copying the spelling as written (CYCC = the mutant, the tree restored, so every
#   other fork is built fixed)                         -> RED "strict x86" (the #@incdir alias refused as two files)
#   (6.7.19 review) `_pp_mod_open` answering -1 (CYCC = the mutant, the tree restored) -> RED "strict x86" (the
#   two #@module texts one file: the warning names <source>, --strict builds)
#   the `--sy` arm deleted from main_aarch64.cyr       -> RED "syntax a64_cross" + "syntax aarch64_qemu"
#   the CYRIUS_PIE read deleted from the native fork   -> RED "pie native_qemu env: rc 0, e_type EXEC"
#   the native CYRIUS_MACHO_ARM refusal deleted        -> RED "macho native_qemu: rc 0, 0 bytes out"
#   (6.7.21) the early CYRIUS_MACHO_ARM refusal deleted from main.cyr and main_win.cyr (the
#   emit-time one left)                                -> RED "macho x86" + "macho win_host" +
#                                                         "macho cycc.exe_wine" (2 warnings first)
#   the `--sy` arms deleted from main_cx.cyr           -> RED "syntax cx" + "syntax cx.exe_wine"
#   the CYRIUS_KERNEL / _BASE reads deleted from the native fork
#                                                      -> RED "kernel native_qemu default" + "kernel native_qemu 0x40200000"
#   (6.7.21, a36) the `_x86_formats_exclusive` calls dropped from main.cyr and main_win.cyr
#                                                      -> RED "formats x86 / win_host / cycc.exe_wine <each pair>"
#                                                         + the two static "formats: src/main*.cyr" rows
#   (6.7.21, a36) the call dropped from main_win.cyr alone -> RED "formats win_host / cycc.exe_wine <each pair>"
#                                                         + "formats: src/main_win.cyr" (x86's rows green)
#   (6.7.21) main.cyr's four count-knob loops back in place of `_env_decimal`
#                                                      -> RED "caps x86 <each knob>: rc 139 at 0x"
#   (6.7.21, a35) main_win.cyr's `_x86_regalloc_knobs()` call deleted
#                                                      -> RED "caps win_host / cycc.exe_wine" PICKER / AUTO
#   (6.7.21, a35) main_win.cyr's --pie arms deleted (both walks)
#                                                      -> RED "pie win_host flag" + "pie cycc.exe_wine flag"
#   (6.7.21, a35) main_win.cyr's CYRIUS_PIE read deleted
#                                                      -> RED "pie win_host env" + "pie cycc.exe_wine env"
#   (6.7.21, a39) both `_x86_pe_pie_refused` calls dropped (main.cyr, main_win.cyr)
#                                                      -> RED the two static "pepie: src/main*.cyr" rows +
#                                                         "pepie x86 / win_host / cycc.exe_wine <each env>" (15)
#   (6.7.21, a39) the call dropped from main_win.cyr alone -> RED "pepie: src/main_win.cyr" + the win_host and
#                                                         cycc.exe_wine rows (11; x86's green)
#   (6.7.21) main_x86_macho.cyr's `_x86_ir_passes` call deleted -> RED "x86knobs: src/main_x86_macho.cyr ... _x86_ir_passes()"
#   (6.7.21) main_x86_macho.cyr's initial jump back to EJMP0   -> RED "x86knobs: ... _wpjs_add_raw(S, jmp_patch)"
#   (6.7.21) main_x86_macho.cyr's bit-32 test deleted          -> RED "x86knobs: ... --pie(bit 32)"
#   (6.7.21) main_win.cyr's CYRIUS_FRAMETRIM read deleted      -> RED "x86knobs: src/main_win.cyr ... CYRIUS_FRAMETRIM"
#   (6.7.21, a40) main_x86_macho.cyr's CYRIUS_KERNEL / _BASE / CYRIUS_ELF64_KERNEL reads deleted
#                                                      -> RED "machoknobs: src/main_x86_macho.cyr ... CYRIUS_ELF64_KERNEL
#                                                         CYRIUS_KERNEL CYRIUS_KERNEL_BASE"
#   (6.7.21, a40) main_aarch64_macho.cyr's CYRIUS_KERNEL read and its bit-32 test deleted
#                                                      -> RED "machoknobs: src/main_aarch64_macho.cyr ... CYRIUS_KERNEL
#                                                         --pie(bit 32)"
#   (6.7.21, a40) main.cyr's and main_win.cyr's CYRIUS_KERNEL reads deleted (CYCC = the mutant)
#                                                      -> RED "kernel-macho x86 / win_host / cycc.exe_wine" x the three
#                                                         CYRIUS_KERNEL=1 rows each (rc 0, an 81,920 B Mach-O) +
#                                                         "machoknobs: src/main.cyr passes 6 knob name(s) (floor 7)"
#   (6.7.21, a42) main_x86_macho.cyr's CYRIUS_MACHO_ARM refusal deleted
#                                                      -> RED "machoknobs: src/main_x86_macho.cyr ... CYRIUS_MACHO_ARM"
#                                                         + "machofmt: ... CYRIUS_MACHO_ARM(read)"
#   (6.7.21, a42) its `_x86_formats_exclusive` call's CYRIUS_TARGET_WIN (or _EFI, or _AGNOS) read replaced by 0,
#   one at a time                                      -> RED "machoknobs: ... CYRIUS_TARGET_WIN" (_EFI / _AGNOS)
#                                                         + "machofmt: ... _x86_formats_exclusive(WIN,EFI,2,AGNOS)"
#   (6.7.21, a42) the call deleted                     -> RED those two + "formats: 2 fork(s) read two format families
#                                                         (floor 3 ...)"
#   (6.7.21, a42) the call moved after PREPROCESS(S)   -> RED "machofmt: ... order(MACHO_ARM 160 < formats 179 <
#                                                         PREPROCESS 178)"
#   (6.7.21, a42) the CYRIUS_MACHO_ARM line's length 168 -> 100
#                                                      -> RED "machofmt: ... CYRIUS_MACHO_ARM(writes 100 of the line's
#                                                         168 bytes)"
#   (6.7.21, a42) fixup.cyr's `macho == 2` naming line deleted / its count back to `macho == 1`
#                                                      -> RED "machofmt: ... fixup(names the x86_64 Mach-O output
#                                                         first)" / "... fixup(counts macho 2)"
#   (6.7.21, the knobs3 review) main_x86_macho.cyr's gvar inits back before the program in every mode
#                                                      -> RED "kmorder: src/main_x86_macho.cyr ..." (the block differs)
#   (6.7.21, the knobs3 review) its `var _init_km` read deleted
#                                                      -> RED "kmorder: src/main_x86_macho.cyr ... _init_km"
#   (6.7.21, a43) main_aarch64.cyr's CYRIUS_TARGET_WIN (or _EFI, _MACHO, _AGNOS) read replaced by 0, one at a time
#                                                      -> RED "machoknobs: src/main_aarch64.cyr passes 7 knob name(s)
#                                                         (floor 8)" + "a64fmt: src/main_aarch64.cyr ... (WIN,EFI,MACHO,AGNOS,0)"
#                                                         + "a64fmt a64_cross / aarch64_qemu / a64_twin <the knob>"
#                                                         (rc 0, the plain image, its raw-syscall warning) and its pair
#   (6.7.21, a43) the same in main_aarch64_native.cyr  -> RED "a64fmt: src/main_aarch64_native.cyr ..." + "a64fmt
#                                                         native_qemu <the knob>" (+ its pair)
#   (6.7.21, a43) the same in main_aarch64_macho.cyr   -> RED "machoknobs: src/main_aarch64_macho.cyr ... <the knob>" +
#                                                         "a64fmt: src/main_aarch64_macho.cyr ..."; its `who` 2 -> 0: the
#                                                         a64fmt static row alone
#   (6.7.21, a43) main_aarch64.cyr's call deleted      -> RED 23: machoknobs (4 names, floor 8), the static row, every
#                                                         a64_cross / aarch64_qemu / a64_twin knob row
#   (6.7.21, a43) main_aarch64.cyr's call moved after PREPROCESS(S)
#                                                      -> RED "a64fmt: ... order(refusal 237 < PREPROCESS 236)"
#   (6.7.21, a43) main_aarch64_macho.cyr's call moved above the TS driver include
#                                                      -> RED "a64fmt: src/main_aarch64_macho.cyr ... order(TS driver
#                                                         161 < refusal 160)" (the static row alone: ecb runs the rest)
#   (6.7.21, a43) main_aarch64_native.cyr's call moved before its CYRIUS_MACHO_ARM refusal
#                                                      -> RED "a64fmt: ... order(CYRIUS_MACHO_ARM refusal 202 < formats
#                                                         201)" + "a64fmt native_qemu CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1"
#   (6.7.21, a43) fixup.cyr's WIN named before EFI     -> RED "a64fmt: ... order(EFI 5 < WIN none ...)" + the four
#                                                         "a64fmt <fork> CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1" rows
#   (6.7.21, a43) fixup.cyr's native tail length 114 -> 100
#                                                      -> RED "a64fmt: ... len(writes 100 of ...)" + every
#                                                         "a64fmt native_qemu <knob>" row (the line cut short)
#   (6.7.21, a44) main_cx.cyr's CYRIUS_TARGET_AGNOS read replaced by 0
#                                                      -> RED 8: "census: src/main_cx.cyr ... CYRIUS_TARGET_AGNOS (read by
#                                                         src/main.cyr, ...)", the cxfmt static row, "cxfmt cx / cx.exe_wine
#                                                         CYRIUS_TARGET_AGNOS=1" (rc 0, the plain .cyx) and its pairs
#   (6.7.21, a44) main_win.cyr's CYRIUS_KERNEL read deleted
#                                                      -> RED 7: "census: src/main_win.cyr ... CYRIUS_KERNEL" + the six
#                                                         "kernel-macho win_host / cycc.exe_wine" rows
#   (6.7.21, a44) main_cx.cyr's `_cx_output_knob_refused` call deleted (the 6.7.20 shape)
#                                                      -> RED 39: census (the seven knobs), the static row, every cxfmt
#                                                         knob / pair row on cx and cx.exe_wine (rc 0, 144 bytes)
#   (6.7.21, a44) the call moved after the arena       -> RED "cxfmt: ... order(refusal 230 < the arena 192)" + "cxfmt cx
#                                                         under ulimit -v" (the arena's line, not the knob's)
#   (6.7.21, a44) emit.cyr's WIN named before EFI      -> RED the static order row + "cxfmt cx / cx.exe_wine
#                                                         CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1"
#   (6.7.21, a44) main_cx.cyr's GetCommandLineW --pie arm deleted
#                                                      -> RED "census: src/main_cx.cyr ... --pie (read in 2 of its 3 argv
#                                                         walk(s))" + "cxfmt cx.exe_wine --pie" and "CYRIUS_KERNEL=1 --pie"
#   (6.7.21, a44) `_cx_mode_refused` writing its own kernel line
#                                                      -> RED the static row + "cxfmt cx / cx.exe_wine a `kernel;` source"
#   (6.7.21, a44) the PIE tail's count 80 -> 70        -> RED 11: the static len row + every PIE row (the line cut)
#   (6.7.21, a44) a CENSUS_EXEMPT row exempting CYRIUS_TARGET_WIN on src/main_cx.cyr
#                                                      -> RED "census: CENSUS_EXEMPT exempts CYRIUS_TARGET_WIN on
#                                                         src/main_cx.cyr, which reads it — a stale row"
#   (6.7.21, a44) a new fork, src/main_zz.cyr (main_cx.cyr without its refusal call)
#                                                      -> RED "census: src/main_zz.cyr ... CYRIUS_ELF64_KERNEL (read by
#                                                         ...); CYRIUS_KERNEL ...; ..." (+ the strict row's arm count)
#   (6.7.8) `_bnd_setup` not called from PREPROCESS   -> RED "bounds <every fork> env1 / line / env2"
#   (6.7.10) `_cov_setup` not called from PREPROCESS  -> RED "coverage <every fork> env1 / nofile / env2"
#   rvfmt    — (6.8.1) the riscv64 compiler refuses the five knobs that name an image it does not write
#              (`_rv_format_refused`), before the compile and in cycc's order; what names no format leaves its image
#              alone; --pie / CYRIUS_PIE=1 write one ET_DYN that runs. What a fork's target has not got yet is said
#              by name, `NOT YET` (`won` below), its diagnostics held to all the same
# mutant: cx_ir_unread src/main_cx.cyr - "if (_ir_env_refused() == 1) { syscall(SYS_EXIT, 1); }" => "" -> "ir cx"
# mutant: ir_zero_refused src/backend/common/env.cyr _ir_env_refused "    if (load8(e) == 48) { if (load8(e + 1) == 0) { return 0; } }\n" => "" -> "ir x86 CYRIUS_IR='0'"
# mutant: a64n_fae_unread src/main_aarch64_native.cyr - "if (_fae_needs_agnos(0) == 1) { syscall(SYS_EXIT, 1); }" => "" -> "a64fmt a64n CYRIUS_FAE=1"
# mutant: rv_refusal_unread src/main_riscv64.cyr - "_env_var_is_1(\"CYRIUS_TARGET_AGNOS\")) == 1) { syscall(SYS_EXIT, 1); }" => "_env_var_is_1(\"CYRIUS_TARGET_AGNOS\")) == 2) { syscall(SYS_EXIT, 1); }" -> "rvfmt rv64 CYRIUS_TARGET_WIN=1"
# mutant: rv_agnos_first src/backend/riscv64/fixup.cyr _rv_format_refused "elif (agnos == 1) {" => "if (agnos == 1) {" -> "rvfmt rv64 CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1"
# mutant: rv_kernel_unread src/main_riscv64.cyr - "if (_env_var_is_1(\"CYRIUS_KERNEL\") == 1)" => "if (_env_var_is_1(\"CYRIUS_KERNEL\") == 2)" -> "kernel rv64 CYRIUS_KERNEL=1:"
# mutant: rv_kernel_base_unread src/main_riscv64.cyr - "if (_kb != 0) {" => "if (_kb == 0) {" -> "kernel rv64 CYRIUS_KERNEL_BASE=0x200000:"
# mutant: rv_kernel_flat_unread src/main_riscv64.cyr - "{ _rv_k_flat = 1; }" => "{ _rv_k_flat = 0; }" -> "kernel rv64 CYRIUS_KERNEL_FLAT=1:"
# mutant: x86_kernel_flat_read src/main.cyr - "if (_env_var_is_1(\"CYRIUS_ELF64_KERNEL\") == 1)" => "if (_env_var_is_1(\"CYRIUS_KERNEL_FLAT\") == 1)" -> "kernel x86 CYRIUS_TARGET_WIN=0 CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1:"
# mutant: a64_kernel_flat_read src/main_aarch64.cyr - "if (_env_var_is_1(\"CYRIUS_PIE\") == 1)" => "if (_env_var_is_1(\"CYRIUS_KERNEL_FLAT\") == 1)" -> "kernel a64 CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1:"
# mutant: rv_kernel_base_unjudged src/backend/riscv64/fixup.cyr _rv_k_base_refused "& 4095) == 0" => "& 255) == 0" -> "kernel rv64 CYRIUS_KERNEL_BASE=0x80200100:"
# mutant: rv_kernel_base_unread_taken src/backend/riscv64/fixup.cyr _rv_k_base_refused "    if (_k_base_refused(S) == 1) { return 1; }\n" => "" -> "kernel-base rv64 'zzz'"
# mutant: x86_kernel_base_unread_taken src/backend/x86/fixup.cyr FIXUP "    if (_k_base_refused(S) == 1) { syscall(SYS_EXIT, 1); }\n" => "" -> "kernel-base x86 'zzz'"
# mutant: a64_kernel_base_unread_taken src/backend/aarch64/fixup.cyr FIXUP "    if (_k_base_refused(S) == 1) { syscall(SYS_EXIT, 1); }\n" => "" -> "kernel-base a64 'zzz'"
# mutant: kernel_base_cut_to_64_bits src/backend/common/runtime.cyr _parse_hex_env "if ((v >> 60) != 0) { return 0; }" => "" -> "kernel-base x86 '0x10000000040300000'"
# mutant: kernel_base_empty_judged src/backend/common/runtime.cyr _k_base_refused "    if (load8(p) == 0) { return 0; }\n" => "" -> "kernel-base x86 '' "
# mutant: kernel_base_judged_in_no_kernel src/backend/common/runtime.cyr _k_base_refused "if (L64(S + 0x18FCA0) != 1) { return 0; }" => "" -> "kernel-base x86 without a kernel image"
# mutant: kernel_base_judged_for_a_pe src/backend/common/runtime.cyr _k_base_refused "    if (_emit_fmt(S) == 3) { return 0; }\n" => "" -> "kernel-base x86 a PE"
# mutant: x86_elf32_base_past_4gib_taken src/backend/x86/fixup.cyr EMITELF_KERNEL "    if (_k32_past(kbase, memsz) == 1) { syscall(SYS_EXIT, 1); }\n" => "" -> "kernel-base x86 '0x140300000'"
# mutant: x86_elf32_end_unjudged src/backend/x86/fixup.cyr _k32_past " && kbase + memsz <= 0x100000000" => "" -> "kernel-base x86 '0xFFFF0000'"
# mutant: x86_elf32_end_off_by_one src/backend/x86/fixup.cyr _k32_past "<= 0x100000000" => "< 0x100000000" -> "kernel-base x86 the last base it ends by 4 GiB at"
# mutant: x86_elf32_low_half_judged src/backend/x86/fixup.cyr _k32_past "(kbase >> 32) == 0 && " => "" -> "kernel-base x86 '0xFFFFFFFFFFFFF000'"
# mutant: x86_elf64_judged src/backend/x86/fixup.cyr EMITELF64_KERNEL "    var etype = 2;\n" => "    var etype = 2;\n    if (_k32_past(base, memsz) == 1) { syscall(SYS_EXIT, 1); }\n" -> "kernel-base x86 an ELF64 past 4 GiB"
# mutant: rv_pie_env_unread src/main_riscv64.cyr - "if (_env_var_is_1(\"CYRIUS_PIE\") == 1) { _pie_mode = 1; }" => "var _mu = _env_var_is_1(\"CYRIUS_PIE\");" -> "rvfmt rv64 CYRIUS_PIE=1 / --pie"
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: fork_flag_parity: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
ulimit -c 0   # the caps rows run compilers that used to fault
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: fork_flag_parity: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fork_flag_parity: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix (and wine's own HOME / XDG_CACHE_HOME) under $T; the EXIT teardown stops
# THIS prefix's wineserver and removes its server dir, which `wineserver -k` leaves behind.
WP="$T/wine"; mkdir -p "$T/whome"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
fail=0; rows=0
bad() { echo "  FAIL: fork_flag_parity $1"; fail=$((fail + 1)); }
# _ln <grep args>: the first matching line's number, or nothing. No reader below a pipe in this gate
# stops before its input ends: the writer would die of SIGPIPE, which under pipefail ended the gate with
# no verdict or read a present line as missing (gates_verdict_under_pipefail.sh). CHANGELOG [6.7.22]
_ln() { grep -n -m1 "$@" | cut -d: -f1 || true; }

# ── static: every fork's argv walk sets the one strict flag (6.7.19) ───────────────────────
# main_win.cyr has two walks (/proc, GetCommandLineW), main_cx.cyr three (/proc, the entry stack,
# GetCommandLineW); none declares its own copy (it is src/common/util.cyr's).
for f in src/main*.cyr; do
    rows=$((rows + 1))
    want=1
    case $f in */main_win.cyr) want=2 ;; */main_cx.cyr) want=3 ;; esac
    sed 's/#.*//' "$f" > "$T/st.code"
    n=$(grep -cE '_strict_mode = 1;' "$T/st.code" || true)
    [ "$n" = "$want" ] || bad "strict: $f sets _strict_mode in $n argv arm(s), want $want"
    if grep -qE '^var _strict_mode' "$T/st.code"; then
        bad "strict: $f declares its own _strict_mode (the flag is src/common/util.cyr's)"
    fi
done

# ── static: every x86 fork reads the knobs that shape cycc's code (6.7.21) ─────────────────
# cycc, cycc.exe and the x86 Mach-O compiler call the shared reader (`_x86_regalloc_knobs`,
# src/backend/x86/fixup.cyr), read CYRIUS_PIE / CYRIUS_FRAMETRIM /
# CYRIUS_RELOADELIM, read --pie (inline on the two /proc / GetCommandLineW walks, bit 32 of
# `_ARGV_FLAG_ONE` on the Darwin scan), and put their initial jump in the compaction registry
# unconditionally (`_wpjs_add_raw(S, jmp_patch)`). The x86 Mach-O compiler cannot run here: its rows are the ach measurement below.
sed 's/#.*//' src/common/util.cyr > "$T/util.code"
if ! grep -qE 'if \(c == 112\) \{ if \(d == 105\) \{ if \(load8\(p \+ 4\) == 101\) \{ return 32; \}' "$T/util.code"; then
    rows=$((rows + 1)); bad "x86knobs: src/common/util.cyr's _ARGV_FLAG_ONE answers no bit 32 for --pie"
fi
for d in $(drivers backend=x86); do
    f="src/$d.cyr"
    rows=$((rows + 1))
    sed 's/#.*//' "$f" > "$T/xk.code"
    miss=""
    for h in _x86_regalloc_knobs _x86_ir_mode _x86_ir_passes; do grep -q "$h(" "$T/xk.code" || miss="$miss $h()"; done
    for k in CYRIUS_PIE CYRIUS_FRAMETRIM CYRIUS_RELOADELIM; do grep -qE "(_env_var_is_[01]|_read_env)\(\"$k\"" "$T/xk.code" || miss="$miss $k"; done
    grep -q '_wpjs_add_raw(S, jmp_patch)' "$T/xk.code" || miss="$miss _wpjs_add_raw(S, jmp_patch)"
    case $f in
        */main_x86_macho.cyr) grep -qE '_vflags & 32\) == 32\) \{ _pie_mode = 1; \}' "$T/xk.code" || miss="$miss --pie(bit 32)" ;;
        *) grep -q 'load8(_vbuf + _vi + 2) == 112 && load8(_vbuf + _vi + 3) == 105 && load8(_vbuf + _vi + 4) == 101' "$T/xk.code" || miss="$miss --pie" ;;
    esac
    [ -z "$miss" ] || bad "x86knobs: $f does not read what src/main.cyr reads:$miss"
done

# ── static: each Mach-O compiler reads every knob its cross twin reads (6.7.21's a40) ───────────
# src/main_x86_macho.cyr is `CYRIUS_MACHO=1 cycc` built to run on an Intel Mac, src/main_aarch64_macho.cyr
# `CYRIUS_MACHO_ARM=1 cycc_aarch64` built to run on Apple Silicon: every CYRIUS_* name the twin's driver
# (src/main.cyr, src/main_aarch64.cyr) passes to `_env_var_is_1` / `_env_var_is_0` / `_read_env` /
# `_env_decimal` is passed to one of them in the fork (derived, floor 11 / 8 names; the shared readers
# `_x86_regalloc_knobs` / `_x86_ir_*` are the x86knobs rows above), and the arm64 fork reads --pie (bit 32 of
# the Darwin argv scan). Exempt by name: the knob that selects the fork's own format (CYRIUS_MACHO on the x86
# fork, CYRIUS_MACHO_ARM on the arm64 one — fixed: Mach-O), CYRIUS_PROF (main.cyr's stderr phase timings) and
# CYRIUS_DEBUG_PHASES (main_aarch64.cyr's stderr phase line) — no byte of an image. The other format knobs are
# read: the x86 fork refuses each as its twin does (6.7.21's a42; the machofmt row below), and the arm64 one
# reads CYRIUS_TARGET_WIN / _EFI / _AGNOS and CYRIUS_MACHO because main_aarch64.cyr reads them, to refuse them
# (6.7.21's a43; the a64fmt row below) — a format knob main_aarch64.cyr ever reads is one main_aarch64_macho.cyr
# must read.
# Neither fork read CYRIUS_KERNEL / CYRIUS_KERNEL_BASE (nor the x86 one CYRIUS_ELF64_KERNEL): asked for a
# kernel image, each wrote the plain userland Mach-O, rc 0, where the twin refuses `kernel;` for Mach-O
# (rc 1) and both forks refused a `kernel;` source; the x86 one read no format knob either (a42). The forks
# run only on a Mac: their rows are the ach / ecb measurements in the kernel and formats sections' notes.
for d in $(drivers here=none); do
    f="src/$d.cyr"; twin="src/$(drv "$d" by).cyr"; own=$(drv "$d" env); own=${own%%=*}
    floor=8; if [ "$(drv "$d" backend)" = x86 ]; then floor=11; fi
    rows=$((rows + 1))
    sed 's/#.*//' "$f" > "$T/mk.code"
    sed 's/#.*//' "$twin" | grep -oE '(_env_var_is_[01]|_read_env|_env_decimal)\("CYRIUS_[A-Z0-9_]+"' \
        | sed -E 's/.*\("//; s/"$//' | sort -u > "$T/mk.names"
    miss=""; n=0
    while read -r k; do
        [ "$k" = "$own" ] && continue
        case $k in CYRIUS_PROF|CYRIUS_DEBUG_PHASES) continue ;; esac
        n=$((n + 1))
        grep -qE "(_env_var_is_[01]|_read_env|_env_decimal)\(\"$k\"" "$T/mk.code" || miss="$miss $k"
    done < "$T/mk.names"
    case $f in
        */main_aarch64_macho.cyr) grep -qE '_vflags & 32\) == 32\) \{ _pie_mode = 1; \}' "$T/mk.code" || miss="$miss --pie(bit 32)" ;;
    esac
    [ "$n" -ge "$floor" ] || bad "machoknobs: $twin passes $n knob name(s) to the env readers (floor $floor) — the extraction is stale"
    [ -z "$miss" ] || bad "machoknobs: $f does not read what $twin reads:$miss"
done

# ── static: the x86_64 macOS compiler refuses the format knobs its twin refuses (6.7.21's a42) ──
# `CYRIUS_MACHO=1 cycc` refuses CYRIUS_MACHO_ARM=1 (the x86 backend has no arm64 emitter) and a PE or agnos
# format beside its Mach-O (`_x86_formats_exclusive`), before the compile. src/main_x86_macho.cyr, whose
# format is fixed, reads each before PREPROCESS, where src/main.cyr reads it, and refuses it, rc 1, no
# output: CYRIUS_MACHO_ARM=1 first, with the twin's "requires the aarch64 backend" naming this compiler (its
# SYS_WRITE length the literal's), then CYRIUS_TARGET_WIN / _EFI / _AGNOS through `_x86_formats_exclusive`
# with the fixed format (2), which src/backend/x86/fixup.cyr counts and names first, as "the x86_64 Mach-O
# output" — never a CYRIUS_MACHO=1 the user did not set. It read none of them and wrote its plain Mach-O,
# rc 0. (The arm64 macOS compiler's twin `CYRIUS_MACHO_ARM=1 cycc_aarch64` refuses the PE / agnos /
# CYRIUS_MACHO knobs as every aarch64 compiler does since 6.7.21's a43: the a64fmt row below.)
# The fork runs only on a Mac: HARDWARE, the formats section's note below.
rows=$((rows + 1))
sed 's/#.*//' src/main_x86_macho.cyr > "$T/mf.code"
lp=$(_ln '^PREPROCESS(S);' "$T/mf.code")
la=$(_ln -F 'if (_env_var_is_1("CYRIUS_MACHO_ARM") == 1) {' "$T/mf.code")
lf=$(_ln -F 'if (_x86_formats_exclusive(_env_var_is_1("CYRIUS_TARGET_WIN"), _env_var_is_1("CYRIUS_TARGET_EFI"), 2, _env_var_is_1("CYRIUS_TARGET_AGNOS")) == 1) { syscall(SYS_EXIT, 1); }' "$T/mf.code")
miss=""
[ -n "$lp" ] || miss="$miss PREPROCESS(S)"
[ -n "$la" ] || miss="$miss CYRIUS_MACHO_ARM(read)"
[ -n "$lf" ] || miss="$miss _x86_formats_exclusive(WIN,EFI,2,AGNOS)"
if [ -n "$la" ]; then
    wl=$(sed -n "$((la + 1))p" "$T/mf.code")
    lit=${wl#*\"}; lit=${lit%\"*}; num=${wl##*, }; num=${num%%)*}
    blen=$(printf '%s' "$lit" | sed 's/\\n/N/g' | wc -c | tr -d ' ')
    case $wl in *'syscall(SYS_WRITE, 2, "error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend; this is the x86_64 macOS cycc'*) ;; *) miss="$miss CYRIUS_MACHO_ARM(its line)" ;; esac
    [ "$blen" = "$num" ] || miss="$miss CYRIUS_MACHO_ARM(writes $num of the line's $blen bytes)"
    case $(sed -n "$((la + 2))p" "$T/mf.code") in *'syscall(SYS_EXIT, 1);'*) ;; *) miss="$miss CYRIUS_MACHO_ARM(exit 1)" ;; esac
fi
if [ -n "$lp" ] && [ -n "$la" ] && [ -n "$lf" ]; then
    { [ "$la" -lt "$lf" ] && [ "$lf" -lt "$lp" ]; } || miss="$miss order(MACHO_ARM $la < formats $lf < PREPROCESS $lp)"
fi
sed 's/#.*//' src/backend/x86/fixup.cyr | awk '/^fn _x86_formats_exclusive\(/,/^}/' > "$T/mf.fn"
grep -qF 'if (macho != 0) { n = n + 1; }' "$T/mf.fn" || miss="$miss fixup(counts macho 2)"
l2=$(_ln -F 'if (macho == 2) { k = _x86_fmt_name(k, n, "the x86_64 Mach-O output", 24); }' "$T/mf.fn")
le=$(_ln -F 'if (efi == 1) { k = _x86_fmt_name(' "$T/mf.fn")
{ [ -n "$l2" ] && [ -n "$le" ] && [ "$l2" -lt "$le" ]; } || miss="$miss fixup(names the x86_64 Mach-O output first)"
[ -z "$miss" ] || bad "machofmt: src/main_x86_macho.cyr does not refuse the format knobs CYRIUS_MACHO=1 cycc refuses:$miss"

# ── static: the aarch64 compilers refuse the x86-only output formats (6.7.21's a43) ──────────────
# CYRIUS_TARGET_WIN / _EFI (a PE), CYRIUS_MACHO (an x86_64 Mach-O) and CYRIUS_TARGET_AGNOS name formats the
# aarch64 backend has no emitter for. Each aarch64 fork passes the four reads to `_a64_x86_format_refused`
# (src/backend/aarch64/fixup.cyr) after the TS modes (its `include "src/frontend/ts/driver.cyr"` line, below
# the argv scan's --version: both answer under a knob) and before PREPROCESS, with its own `who` —
# 0 cycc_aarch64, 1 the native aarch64 Linux compiler (after its CYRIUS_MACHO_ARM refusal: cycc refuses
# CYRIUS_MACHO_ARM=1 before the formats too), 2 the arm64 macOS compiler (its twin `CYRIUS_MACHO_ARM=1
# cycc_aarch64`'s answer, naming itself) — and exits 1 on it. The arm64 macOS fork cannot run here: this row
# holds its TS modes and --version ahead of the refusal, and ecb's FMT row runs them under a knob. The helper
# names the first knob set in cycc's order (EFI over WIN, then MACHO, then AGNOS), each SYS_WRITE count its
# literal's length, cycc_aarch64's tail the decided wording. Every one read none of them and wrote its plain
# aarch64 image, rc 0, where cycc refuses the mirror knob CYRIUS_MACHO_ARM=1. The live rows are below
# (a64fmt); the arm64 macOS compiler runs only on a Mac: the formats section's HARDWARE note.
for d in $(drivers backend=aarch64); do
    f="src/$d.cyr"
    case $d in main_aarch64) who=0 ;; main_aarch64_native) who=1 ;; main_aarch64_macho) who=2 ;; *) who="a-number-of-its-own" ;; esac
    rows=$((rows + 1))
    sed 's/#.*//' "$f" > "$T/af.code"
    miss=""
    lp=$(_ln '^PREPROCESS(S);' "$T/af.code")
    lr=$(_ln -F "if (_a64_x86_format_refused(_env_var_is_1(\"CYRIUS_TARGET_WIN\"), _env_var_is_1(\"CYRIUS_TARGET_EFI\"), _env_var_is_1(\"CYRIUS_MACHO\"), _env_var_is_1(\"CYRIUS_TARGET_AGNOS\"), $who) == 1) { syscall(SYS_EXIT, 1); }" "$T/af.code")
    lt=$(_ln '^include "src/frontend/ts/driver.cyr"' "$T/af.code")
    [ -n "$lp" ] || miss="$miss PREPROCESS(S)"
    [ -n "$lr" ] || miss="$miss _a64_x86_format_refused(WIN,EFI,MACHO,AGNOS,$who)"
    if [ -n "$lp" ] && [ -n "$lr" ]; then [ "$lr" -lt "$lp" ] || miss="$miss order(refusal $lr < PREPROCESS $lp)"; fi
    # after the TS modes (and the argv scan's --version above them): they answer under a knob
    if [ -n "$lr" ]; then
        { [ -n "$lt" ] && [ "$lt" -lt "$lr" ]; } || miss="$miss order(TS driver ${lt:-none} < refusal $lr)"
    fi
    if [ "$who" = 1 ] && [ -n "$lr" ]; then
        lm=$(_ln -F 'if (_env_var_is_1("CYRIUS_MACHO_ARM") == 1) {' "$T/af.code")
        { [ -n "$lm" ] && [ "$lm" -lt "$lr" ]; } || miss="$miss order(CYRIUS_MACHO_ARM refusal ${lm:-none} < formats $lr)"
    fi
    [ -z "$miss" ] || bad "a64fmt: $f does not refuse the x86-only format knobs before the compile:$miss"
done
rows=$((rows + 1))
sed 's/#.*//' src/backend/aarch64/fixup.cyr | awk '/^fn _a64_x86_format_refused\(/,/^}/' > "$T/af.fn"
miss=""
le=$(_ln -F 'if (efi == 1) { k = "CYRIUS_TARGET_EFI=1"; kl = 19; }' "$T/af.fn")
lw=$(_ln -F 'elif (win == 1) { k = "CYRIUS_TARGET_WIN=1"; kl = 19; }' "$T/af.fn")
lo=$(_ln -F 'elif (macho == 1) { k = "CYRIUS_MACHO=1"; kl = 14; }' "$T/af.fn")
lg=$(_ln -F 'elif (agnos == 1) { k = "CYRIUS_TARGET_AGNOS=1"; kl = 21; }' "$T/af.fn")
{ [ -n "$le" ] && [ -n "$lw" ] && [ -n "$lo" ] && [ -n "$lg" ] && [ "$le" -lt "$lw" ] && [ "$lw" -lt "$lo" ] && [ "$lo" -lt "$lg" ]; } \
    || miss="$miss order(EFI ${le:-none} < WIN ${lw:-none} < MACHO ${lo:-none} < AGNOS ${lg:-none})"
grep -qF 'else { syscall(SYS_WRITE, 2, " requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64.\n", 74); }' "$T/af.fn" \
    || miss="$miss tail(cycc_aarch64)"
grep -qF 'if (who == 1) { syscall(SYS_WRITE, 2, " requires the x86_64 backend; this is the native aarch64-Linux cycc' "$T/af.fn" || miss="$miss tail(who 1)"
grep -qF 'elif (who == 2) { syscall(SYS_WRITE, 2, " requires the x86_64 backend; this is the arm64 macOS cycc' "$T/af.fn" || miss="$miss tail(who 2)"
# every literal the helper writes is written whole: its count is its length (\n one byte)
sed -n 's/.*syscall(SYS_WRITE, 2, "\([^"]*\)", \([0-9][0-9]*\)).*/\1|\2/p; s/.*k = "\([^"]*\)"; kl = \([0-9][0-9]*\);.*/\1|\2/p' "$T/af.fn" > "$T/af.lits"
[ "$(wc -l < "$T/af.lits" | tr -d ' ')" -ge 8 ] || miss="$miss literals($(wc -l < "$T/af.lits" | tr -d ' ') found, floor 8)"
while IFS='|' read -r lit num; do
    blen=$(printf '%s' "$lit" | sed 's/\\n/N/g' | wc -c | tr -d ' ')
    [ "$blen" = "$num" ] || miss="$miss len(writes $num of '$lit''s $blen bytes)"
done < "$T/af.lits"
[ -z "$miss" ] || bad "a64fmt: src/backend/aarch64/fixup.cyr's _a64_x86_format_refused does not name the knob and the compiler whole:$miss"

# ── static: every x86 fork runs a kernel-mode program in src/main.cyr's order (6.7.21) ─────────────
# kmode 1 (`kernel;`, CYRIUS_KERNEL=1): the program first — its top-level asm, the multiboot shim, runs before
# the gvar inits — then the deferred replay, which bakes a constant initializer and warns of each one it runs
# late (`_gvk_arm`); every other mode: the gvar inits, then the program. The block from `_tl_enum_inits(S);` to
# `_eb_end();` (comments, blank lines and the CYRIUS_PROF timings out) is src/main.cyr's in each x86 fork,
# after a `var _init_km` read of kmode. src/main_x86_macho.cyr ran the gvar inits first in kernel mode too: a
# Mach-O kernel is refused at FIXUP either way, but its refusal came without the late-initializer warnings
# `CYRIUS_MACHO=1 cycc` prints before it. The fork runs only on a Mac: HARDWARE, the kernel section's note.
_kmo() {  # (the fork's code, comments out, stays in kmo.code)
    sed 's/#.*//' "$1" > "$T/kmo.code"
    awk '/^_tl_enum_inits\(S\);/ { on = 1 } on { print } /^_eb_end\(\);/ { if (on) exit }' "$T/kmo.code" \
        | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' | grep -v '_prof_' || true
}
_kmo src/main.cyr > "$T/kmo.ref"
grep -q '^_gvk_arm(S);' "$T/kmo.ref" && grep -q '^_gv_zone_top = GVCNT(S);' "$T/kmo.ref" \
    || { rows=$((rows + 1)); bad "kmorder: src/main.cyr's block has no kernel-mode arm (_gv_zone_top / _gvk_arm) — the extraction is stale"; }
for d in $(drivers backend=x86 driver!=main); do
    f="src/$d.cyr"
    rows=$((rows + 1))
    miss=""
    _kmo "$f" > "$T/kmo.got"
    cmp -s "$T/kmo.ref" "$T/kmo.got" || miss="$miss the block (diff: $(diff "$T/kmo.ref" "$T/kmo.got" | awk '/^[<>]/ && n++ < 2' | tr '\n' ' ' || true))"
    awk '/^_tl_enum_inits\(S\);/ { exit } { print }' "$T/kmo.code" > "$T/kmo.pre"
    grep -qF 'var _init_km = L64(S + 0x18FCA0);' "$T/kmo.pre" || miss="$miss _init_km(read before the block)"
    [ -z "$miss" ] || bad "kmorder: $f does not run a kernel-mode program in src/main.cyr's order:$miss"
done

# ── static: the census — every fork reads every output knob any fork reads (6.7.21's a44) ──────────
# The class a36 / a42 / a43 / a44 closed one compiler at a time — a format knob one fork refused while a
# sibling never read it and wrote its plain image, rc 0, without a word (the x86_64 macOS compiler, the
# three aarch64 compilers, then cycc_cx) — closes here for every fork, a fork added later too. Derived,
# never listed: the forks are src/main*.cyr (floor 7); an output knob is a CYRIUS_* name a fork's own
# driver passes to `_env_var_is_1` (an on / off knob: a format, PIE, kernel mode) or `_read_env` (a valued
# one: CYRIUS_KERNEL_BASE) — the union of every fork's (floor 9) — and --pie, read off the command line
# (every fork's argv walks: as many `_pie_mode = 1` arms as `_strict_mode = 1` arms, the strict rows'
# count). Not in it: the `_env_var_is_0` reads, default-on opt-outs of one backend's passes
# (CYRIUS_MONOMORPH, CYRIUS_FRAMETRIM, CYRIUS_RELOADELIM — x86knobs holds the x86 forks'), and the knobs
# the shared PREPROCESS reads (CYRIUS_BOUNDS, CYRIUS_COVERAGE, CYRIUS_POISON — every fork's by
# construction: the bounds / coverage rows, poison_env_rung.sh). Every fork reads every knob, exempt only
# by a CENSUS_EXEMPT row, each with its kind and reason: `-` a name read for no byte of any image (out of
# the union for every fork), `selector` the knob selecting the fork's own fixed format, `honoured` a knob
# the fork answers as cycc does without reading it. A row that exempts nothing — its fork reads the knob,
# no fork reads it, its fork is gone — is RED too, so the table cannot rot.
# driver-names: each row exempts one fork from one knob; a new fork is exempt from none
cat > "$T/cs.exempt" <<'XE'
*|CYRIUS_PROF|-|src/main.cyr's stderr phase timings: no byte of an image
*|CYRIUS_DEBUG_PHASES|-|src/main_aarch64.cyr's stderr phase line: no byte of an image
src/main_x86_macho.cyr|CYRIUS_MACHO|selector|it writes the x86_64 Mach-O, the knob set or not
src/main_aarch64_macho.cyr|CYRIUS_MACHO_ARM|selector|it writes the arm64 Mach-O, the knob set or not
src/main_aarch64.cyr|CYRIUS_ELF64_KERNEL|honoured|an aarch64 kernel image is ELF64 always (the ELF32 / ELF64 kernel choice is the x86 ELF writer's)
src/main_aarch64_native.cyr|CYRIUS_ELF64_KERNEL|honoured|an aarch64 kernel image is ELF64 always
src/main_aarch64_macho.cyr|CYRIUS_ELF64_KERNEL|honoured|it shapes a kernel image only, and a Mach-O kernel is refused (6.7.21's a40); its twin cycc_aarch64 reads none either
src/main_cx.cyr|CYRIUS_ELF64_KERNEL|honoured|it shapes a kernel image only, and cx refuses kernel mode (CYRIUS_KERNEL=1, `kernel;`); alone it leaves the .cyx as it leaves cycc's image (the cxfmt rows)
src/main_cx.cyr|CYRIUS_KERNEL_BASE|honoured|a kernel image's load base only, as CYRIUS_ELF64_KERNEL (the cxfmt rows)
src/main_riscv64.cyr|CYRIUS_ELF64_KERNEL|honoured|a riscv64 kernel image is ELF64 always; alone it leaves the image byte for byte (the rvfmt rows)
src/main.cyr|CYRIUS_KERNEL_FLAT|honoured|it takes the ELF off a riscv64 kernel image, which has a boot header of its own; an x86_64 one has none, and a loader finds it by its multiboot header
src/main_win.cyr|CYRIUS_KERNEL_FLAT|honoured|riscv64's alone, as for src/main.cyr
src/main_x86_macho.cyr|CYRIUS_KERNEL_FLAT|honoured|it shapes a kernel image only, and a Mach-O kernel is refused
src/main_aarch64.cyr|CYRIUS_KERNEL_FLAT|honoured|riscv64's alone: an aarch64 kernel image has no boot header of its own, and its ELF says where it starts
src/main_aarch64_native.cyr|CYRIUS_KERNEL_FLAT|honoured|riscv64's alone, as for src/main_aarch64.cyr
src/main_aarch64_macho.cyr|CYRIUS_KERNEL_FLAT|honoured|it shapes a kernel image only, and a Mach-O kernel is refused
src/main_cx.cyr|CYRIUS_KERNEL_FLAT|honoured|it shapes a kernel image only, and cx refuses kernel mode
XE
: > "$T/cs.all"
: > "$T/cs.pie"
nfk=0
for f in src/main*.cyr; do
    nfk=$((nfk + 1))
    b=$(basename "$f" .cyr)
    sed 's/#.*//' "$f" | grep -oE '(_env_var_is_1|_read_env)\("CYRIUS_[A-Z0-9_]+"' | sed -E 's/.*\("//; s/"$//' | LC_ALL=C sort -u > "$T/cs.$b"
    sed "s|^|$f |" "$T/cs.$b" >> "$T/cs.all"
    ns=$(sed 's/#.*//' "$f" | grep -c '_strict_mode = 1;' || true)
    np=$(sed 's/#.*//' "$f" | grep '_pie_mode = 1' | grep -vc 'CYRIUS_PIE' || true)
    echo "$f $ns $np" >> "$T/cs.pie"
done
cut -d' ' -f2 "$T/cs.all" | LC_ALL=C sort -u > "$T/cs.u0"
awk -F'|' '$3 == "-" { print $2 }' "$T/cs.exempt" | LC_ALL=C sort -u > "$T/cs.no"
LC_ALL=C comm -23 "$T/cs.u0" "$T/cs.no" > "$T/cs.union"
nk=$(wc -l < "$T/cs.union" | tr -d ' ')
pie_any=$(awk '$3 > 0 { n++ } END { print n + 0 }' "$T/cs.pie")
rows=$((rows + 1))
{ [ "$nfk" -ge 7 ] && [ "$nk" -ge 9 ] && [ "$pie_any" -ge 1 ]; } \
    || bad "census: $nfk fork(s) (floor 7), $nk output knob(s) in the union (floor 9), --pie read by $pie_any fork(s) (floor 1) — the extraction is stale"
for f in src/main*.cyr; do
    rows=$((rows + 1))
    b=$(basename "$f" .cyr)
    miss=""
    while read -r k; do
        grep -qx "$k" "$T/cs.$b" && continue
        awk -F'|' -v f="$f" -v k="$k" '($1 == f || $1 == "*") && $2 == k { e = 1 } END { exit !e }' "$T/cs.exempt" && continue
        miss="$miss $k (read by $(awk -v k="$k" '$2 == k { printf "%s%s", s, $1; s = ", " }' "$T/cs.all"));"
    done < "$T/cs.union"
    if [ "$pie_any" -ge 1 ]; then
        pn=$(awk -v f="$f" '$1 == f { print $2 }' "$T/cs.pie"); pp=$(awk -v f="$f" '$1 == f { print $3 }' "$T/cs.pie")
        [ "$pp" -ge "$pn" ] || miss="$miss --pie (read in $pp of its $pn argv walk(s));"
    fi
    [ -z "$miss" ] || bad "census: $f does not read every output knob a fork reads (6.7.21's a44):$miss"
done
while IFS='|' read -r ef ek ekind ewhy; do
    [ -n "$ek" ] || continue
    rows=$((rows + 1))
    case $ekind in -|selector|honoured) ;; *) bad "census: CENSUS_EXEMPT's $ef|$ek row has no kind (-, selector, honoured)" ;; esac
    [ -n "$ewhy" ] || bad "census: CENSUS_EXEMPT's $ef|$ek row gives no reason"
    awk -v k="$ek" '$2 == k { e = 1 } END { exit !e }' "$T/cs.all" || bad "census: CENSUS_EXEMPT names $ek, which no fork reads — a stale row"
    if [ "$ef" != "*" ]; then
        if [ ! -f "$ef" ]; then bad "census: CENSUS_EXEMPT names $ef, which is no fork — a stale row"
        elif grep -qx "$ek" "$T/cs.$(basename "$ef" .cyr)"; then bad "census: CENSUS_EXEMPT exempts $ek on $ef, which reads it — a stale row"; fi
    fi
done < "$T/cs.exempt"

# ── static: the cx compiler refuses the seven format / mode knobs before the compile (6.7.21's a44) ──
# src/main_cx.cyr reads CYRIUS_PIE (beside --pie, its argv walks') and passes the eight reads to
# `_cx_output_knob_refused` (src/backend/cx/emit.cyr) after its three argv walks (--version answers first)
# and before the arena and PREPROCESS, exiting 1 on it. The helper names the first knob set in the order
# cycc's own refusals check them: CYRIUS_MACHO_ARM=1 (cycc's line, naming ./build/cycc_cx), then the PE by
# CYRIUS_TARGET_EFI=1 over CYRIUS_TARGET_WIN=1, CYRIUS_MACHO=1, CYRIUS_TARGET_AGNOS=1 (a43's line), PIE
# (a39's rule: PIE names an ELF output, and a .cyx is none), CYRIUS_KERNEL=1 last — with a `kernel;`
# source's line, the one copy `_cx_mode_line` writes for both. Each `_ew` count is its literal's length.
# cycc_cx read none of them and wrote its plain .cyx, rc 0, without a word. The live rows are below (cxfmt).
rows=$((rows + 1))
sed 's/#.*//' src/main_cx.cyr > "$T/cf.code"
miss=""
lr=$(_ln -F 'if (_cx_output_knob_refused(_env_var_is_1("CYRIUS_MACHO_ARM"), _env_var_is_1("CYRIUS_TARGET_WIN"), _env_var_is_1("CYRIUS_TARGET_EFI"), _env_var_is_1("CYRIUS_MACHO"), _env_var_is_1("CYRIUS_TARGET_AGNOS"), _pie_mode, _env_var_is_1("CYRIUS_PIE"), _env_var_is_1("CYRIUS_KERNEL")) == 1) { syscall(SYS_EXIT, 1); }' "$T/cf.code")
lpe=$(_ln -F 'if (_env_var_is_1("CYRIUS_PIE") == 1) { _pie_mode = 1; }' "$T/cf.code")
lw=$(grep -nE '_strict_mode = 1;|_pie_mode = 1' "$T/cf.code" | grep -v 'CYRIUS_PIE' | tail -1 | cut -d: -f1 || true)
la=$(_ln '^var S = ' "$T/cf.code")
lp=$(_ln '^PREPROCESS(S);' "$T/cf.code")
[ -n "$lr" ] || miss="$miss _cx_output_knob_refused(MACHO_ARM,WIN,EFI,MACHO,AGNOS,_pie_mode,PIE,KERNEL)"
[ -n "$lpe" ] || miss="$miss CYRIUS_PIE(read into _pie_mode)"
if [ -n "$lr" ]; then
    { [ -n "$lpe" ] && [ "$lpe" -lt "$lr" ]; } || miss="$miss order(CYRIUS_PIE read ${lpe:-none} < refusal $lr)"
    { [ -n "$lw" ] && [ "$lw" -lt "$lr" ]; } || miss="$miss order(the last argv walk ${lw:-none} < refusal $lr)"
    { [ -n "$la" ] && [ "$lr" -lt "$la" ]; } || miss="$miss order(refusal $lr < the arena ${la:-none})"
    { [ -n "$lp" ] && [ "$lr" -lt "$lp" ]; } || miss="$miss order(refusal $lr < PREPROCESS ${lp:-none})"
fi
[ -z "$miss" ] || bad "cxfmt: src/main_cx.cyr does not refuse the output knobs before the compile:$miss"
rows=$((rows + 1))
sed 's/#.*//' src/backend/cx/emit.cyr > "$T/cf.emit"
awk '/^fn _cx_output_knob_refused\(/,/^}/' "$T/cf.emit" > "$T/cf.fn"
miss=""
l1=$(_ln -F 'if (macho_arm == 1) {' "$T/cf.fn")
l2=$(_ln -F 'if (efi == 1) { k = "CYRIUS_TARGET_EFI=1"; kl = 19; }' "$T/cf.fn")
l3=$(_ln -F 'elif (win == 1) { k = "CYRIUS_TARGET_WIN=1"; kl = 19; }' "$T/cf.fn")
l4=$(_ln -F 'elif (macho == 1) { k = "CYRIUS_MACHO=1"; kl = 14; }' "$T/cf.fn")
l5=$(_ln -F 'elif (agnos == 1) { k = "CYRIUS_TARGET_AGNOS=1"; kl = 21; }' "$T/cf.fn")
l6=$(_ln -F 'if (pie == 1) {' "$T/cf.fn")
l7=$(_ln -F 'if (kernel == 1) { return _cx_mode_line(1); }' "$T/cf.fn")
{ [ -n "$l1" ] && [ -n "$l2" ] && [ -n "$l3" ] && [ -n "$l4" ] && [ -n "$l5" ] && [ -n "$l6" ] && [ -n "$l7" ] \
  && [ "$l1" -lt "$l2" ] && [ "$l2" -lt "$l3" ] && [ "$l3" -lt "$l4" ] && [ "$l4" -lt "$l5" ] && [ "$l5" -lt "$l6" ] && [ "$l6" -lt "$l7" ]; } \
    || miss="$miss order(MACHO_ARM ${l1:-none} < EFI ${l2:-none} < WIN ${l3:-none} < MACHO ${l4:-none} < AGNOS ${l5:-none} < PIE ${l6:-none} < KERNEL ${l7:-none})"
grep -qF '_ew("error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx.\n", 103);' "$T/cf.fn" || miss="$miss line(CYRIUS_MACHO_ARM)"
grep -qF '_ew(" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx.\n", 69);' "$T/cf.fn" || miss="$miss tail(the x86_64 backend)"
grep -qF '_ew(" select two emit targets (PIE names an ELF output, and a .cyx is none); set one\n", 80);' "$T/cf.fn" || miss="$miss tail(PIE)"
awk '/^fn _cx_mode_refused\(/,/^}/' "$T/cf.emit" > "$T/cf.mode"
grep -qF 'return _cx_mode_line(km);' "$T/cf.mode" || miss="$miss _cx_mode_refused(writes its own line, not _cx_mode_line's)"
sed -n 's/.*_ew("\([^"]*\)", \([0-9][0-9]*\)).*/\1|\2/p; s/.*k = "\([^"]*\)"; kl = \([0-9][0-9]*\);.*/\1|\2/p' "$T/cf.fn" > "$T/cf.lits"
awk '/^fn _cx_mode_line\(/,/^}/' "$T/cf.emit" | sed -n 's/.*_ew("\([^"]*\)", \([0-9][0-9]*\)).*/\1|\2/p' >> "$T/cf.lits"
[ "$(wc -l < "$T/cf.lits" | tr -d ' ')" -ge 14 ] || miss="$miss literals($(wc -l < "$T/cf.lits" | tr -d ' ') found, floor 14)"
while IFS='|' read -r lit num; do
    blen=$(printf '%s' "$lit" | sed 's/\\n/N/g' | wc -c | tr -d ' ')
    [ "$blen" = "$num" ] || miss="$miss len(writes $num of '$lit''s $blen bytes)"
done < "$T/cf.lits"
[ -z "$miss" ] || bad "cxfmt: src/backend/cx/emit.cyr's _cx_output_knob_refused does not name the first knob whole:$miss"

# ── build the runnable forks ────────────────────────────────────────────────────────────
mk() {   # $1 = out, $2 = source, $3 = compiler, $4.. = env
    o=$1; s=$2; c=$3; shift 3
    if ! cat "$s" | env "$@" $c > "$T/$o" 2> "$T/$o.err" || [ "$(wc -c < "$T/$o" | tr -d ' ')" -lt 1024 ]; then
        echo "FAIL: fork_flag_parity: building $o from $s failed: $(grep -m1 -i error "$T/$o.err")"; exit 1
    fi
    chmod +x "$T/$o"
}
HAVE_QEMU=0; command -v qemu-aarch64 >/dev/null 2>&1 && HAVE_QEMU=1
HAVE_WINE=0; command -v wine >/dev/null 2>&1 && HAVE_WINE=1
# Every fork that runs here, "<label>|<command>|<driver>" (tests/gates/drivers.inc), and one more: cx.exe, the cx
# compiler built as a PE. wine gets its own HOME, but only for its rows.
export WINEPREFIX="$WP" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
mkdir "$T/cc"
drv_legs "$T/cc" || { echo "FAIL: fork_flag_parity: $DRV_WHY"; exit 1; }
sed 's/^/  SKIP (named): the rows of /' "$T/cc/legs.skip"
GATE_SKIPS=$((${GATE_SKIPS:-0} + $(grep -c . "$T/cc/legs.skip" || true)))
FORKS=$(cat "$T/cc/legs")
if [ "$HAVE_WINE" = 1 ]; then
    mk cx.exe src/main_cx.cyr "$CC" CYRIUS_TARGET_WIN=1
    FORKS="$FORKS
cx@wine|env HOME=$T/whome XDG_CACHE_HOME=$T/whome/.cache wine $T/cx.exe|main_cx"
fi

# ── strict: a clean program is untouched; one public fn in two files is refused ──────────
printf 'fn add(a, b): i64 { return a + b; }\nvar r = add(40, 2);\nsyscall(60, r);\n' > "$T/p.cyr"
printf 'fn dupf(): i64 { return 1; }\n' > "$T/da.cyr"
printf 'fn dupf(): i64 { return 2; }\n' > "$T/db.cyr"
printf 'include "da.cyr"\ninclude "db.cyr"\nsyscall(60, dupf());\n' > "$T/d.cyr"
# 6.7.19 review: one file is the path an include OPENS on every fork — `sub/a2.cyr` and `a2.cyr` reached through the
# entry's `#@incdir sub` are one file (warned under --strict); with a CWD `a2.cyr`, which that include opens first, two
# files (refused naming both). `_fm_resolve` opens through each fork's `_rf_open`.
mkdir -p "$T/inc/sub" "$T/inck/sub"
for q in inc inck; do
    printf 'fn dupf(): i64 { return 1; }\n' > "$T/$q/sub/a2.cyr"
    printf 'include "a2.cyr"\nfn g(): i64 { return dupf() + 1; }\n' > "$T/$q/sub/b2.cyr"
    printf '#@incdir sub\ninclude "sub/a2.cyr"\ninclude "sub/b2.cyr"\nsyscall(60, g());\n' > "$T/$q/i.cyr"
done
printf 'fn dupf(): i64 { return 7; }\n' > "$T/inck/a2.cyr"
# 6.7.19 review: a `[build]` module's text is its own file on every fork — cbt's `#@module "<path>" <lines>`
# prelude (cbt/build.cyr `_mat_module`) by hand: two modules defining dupf are refused under --strict naming both.
printf '#@module "ma.cyr" 2\nfn dupf(): i64 { return 1; }\n\n#@module "mb.cyr" 2\nfn dupf(): i64 { return 2; }\n\n#@srcline\nsyscall(60, dupf());\n' > "$T/mp.cyr"
# won <driver> <rc> <image> <stderr> <row>: the compile wrote its image, or stopped only at what its target has not got yet
# (drv_notyet), said by name: the warnings beside it are the front end's, and are held to all the same.
won() {
    drv_wrote "$@" || return 1
    [ "$DRV_IMAGE" = 1 ] || echo x >> "$T/notyet"   # the loops below are subshells
}
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    a=0; $c < "$T/p.cyr" > "$T/s0" 2> "$T/s0.err" || a=$?
    b=0; $c --strict < "$T/p.cyr" > "$T/s1" 2> "$T/s1.err" || b=$?
    if ! won "$d" "$a" "$T/s0" "$T/s0.err" "strict $l p.cyr" || ! won "$d" "$b" "$T/s1" "$T/s1.err" "strict $l p.cyr --strict"; then
        echo "  FAIL: fork_flag_parity strict $l: rc $a without --strict, $b with it"; echo x >> "$T/red"
    elif ! cmp -s "$T/s0" "$T/s1"; then
        echo "  FAIL: fork_flag_parity strict $l: --strict changed a clean program's output"; echo x >> "$T/red"
    fi
    # the includes resolve against the cwd: run in $T
    d0=0; ( cd "$T" && $c < d.cyr > dd0 2> dd0.err ) || d0=$?
    d1=0; ( cd "$T" && $c --strict < d.cyr > dd1 2> dd1.err ) || d1=$?
    d2=0; ( cd "$T" && $c --strict-pin < d.cyr > dd2 2> dd2.err ) || d2=$?
    { won "$d" "$d0" "$T/dd0" "$T/dd0.err" "strict $l d.cyr" && grep -q "duplicate fn 'dupf' (last definition wins; first defined in da.cyr)" "$T/dd0.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: without --strict rc $d0 (want 0 with the duplicate warning)"; echo x >> "$T/red"; }
    { [ "$d1" != 0 ] && [ ! -s "$T/dd1" ] && grep -q "duplicate fn 'dupf' is defined in da.cyr and db.cyr" "$T/dd1.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: --strict rc $d1, $(wc -c < "$T/dd1" | tr -d ' ') bytes (want rc 1 naming da.cyr and db.cyr, no output)"; echo x >> "$T/red"; }
    { won "$d" "$d2" "$T/dd2" "$T/dd2.err" "strict $l d.cyr --strict-pin" && grep -q "last definition wins" "$T/dd2.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: --strict-pin rc $d2 (want 0 with the warning: only the whole word is --strict)"; echo x >> "$T/red"; }
    m0=0; ( cd "$T" && $c < mp.cyr > mp0 2> mp0.err ) || m0=$?
    m1=0; ( cd "$T" && $c --strict < mp.cyr > mp1 2> mp1.err ) || m1=$?
    { won "$d" "$m0" "$T/mp0" "$T/mp0.err" "strict $l mp.cyr" && grep -q "warning:mb.cyr:1:1: duplicate fn 'dupf' (last definition wins; first defined in ma.cyr)" "$T/mp0.err" \
      && [ "$m1" != 0 ] && [ ! -s "$T/mp1" ] && grep -q "duplicate fn 'dupf' is defined in ma.cyr and mb.cyr" "$T/mp1.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: two #@module texts — default rc $m0, --strict rc $m1 (want the warning naming ma.cyr / mb.cyr, then rc 1 naming both, no output)"; echo x >> "$T/red"; }
    i1=0; ( cd "$T/inc" && $c --strict < i.cyr > ii1 2> ii1.err ) || i1=$?
    { won "$d" "$i1" "$T/inc/ii1" "$T/inc/ii1.err" "strict $l i.cyr" && grep -q "duplicate fn 'dupf' (last definition wins; first defined in sub/a2.cyr)" "$T/inc/ii1.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: sub/a2.cyr and a2.cyr through #@incdir (one file) --strict rc $i1 (want 0 with the one-file warning)"; echo x >> "$T/red"; }
    i2=0; ( cd "$T/inck" && $c --strict < i.cyr > ii2 2> ii2.err ) || i2=$?
    { [ "$i2" != 0 ] && [ ! -s "$T/inck/ii2" ] && grep -q "duplicate fn 'dupf' is defined in sub/a2.cyr and a2.cyr" "$T/inck/ii2.err"; } \
        || { echo "  FAIL: fork_flag_parity strict $l: a CWD a2.cyr (another file) --strict rc $i2 (want 1 naming sub/a2.cyr and a2.cyr, no output)"; echo x >> "$T/red"; }
    echo x >> "$T/nrows"
done

# ── syntax: --syntax-only honoured, its absence still resolves ──────────────────────────
printf 'fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n' > "$T/u.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    a=0; $c --syntax-only < "$T/u.cyr" > "$T/y1" 2> "$T/y1.err" || a=$?
    b=0; $c < "$T/u.cyr" > "$T/y2" 2> "$T/y2.err" || b=$?
    [ "$a" = 0 ] || { echo "  FAIL: fork_flag_parity syntax $l: --syntax-only rc $a: $(grep -m1 error "$T/y1.err")"; echo x >> "$T/red"; }
    { [ "$b" != 0 ] && grep -q not_declared_anywhere "$T/y2.err"; } \
        || { echo "  FAIL: fork_flag_parity syntax $l: without the flag rc $b (want 1, naming the name)"; echo x >> "$T/red"; }
    echo x >> "$T/nrows"
done

# ── pie / macho: the aarch64 compilers ──────────────────────────────────────────────────
etype() { od -An -j16 -N2 -tx1 "$1" | tr -d ' \n'; }   # 0200 = ET_EXEC, 0300 = ET_DYN
printf 'fn main(): i64 { return 42; }\n' > "$T/m.cyr"
AFORKS=$(printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    if [ "$(drv "$d" backend)" = aarch64 ]; then echo "$l|$c|$d"; fi
done)
printf '%s\n' "$AFORKS" | while IFS='|' read -r l c d; do
    for how in none env flag; do
        rc=0
        case $how in
            none) $c < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
            env)  env CYRIUS_PIE=1 $c < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
            flag) $c --pie < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
        esac
        want=0300; [ $how = none ] && want=0200
        got=$(etype "$T/pie")
        echo x >> "$T/nrows"
        if [ "$rc" != 0 ] || [ "$got" != "$want" ]; then
            nm=EXEC; [ "$got" = 0300 ] && nm=DYN
            echo "  FAIL: fork_flag_parity pie $l $how: rc $rc, e_type $nm ($got, want $want)"; echo x >> "$T/red"; continue
        fi
        if [ "$HAVE_QEMU" = 1 ]; then
            chmod +x "$T/pie"; r=0; qemu-aarch64 "$T/pie" || r=$?
            [ "$r" = 42 ] || { echo "  FAIL: fork_flag_parity pie $l $how: the binary exited $r (want 42)"; echo x >> "$T/red"; }
        fi
    done
done
# The x86 forks (6.7.21's a35): cycc, and the PE host stage and cycc.exe in their ELF mode
# (CYRIUS_TARGET_WIN=0) — both argv walks of src/main_win.cyr (/proc, GetCommandLineW) read --pie.
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = x86 ] || continue
    for how in none env flag; do
        rc=0
        case $how in
            none) env CYRIUS_TARGET_WIN=0 $c < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
            env)  env CYRIUS_TARGET_WIN=0 CYRIUS_PIE=1 $c < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
            flag) env CYRIUS_TARGET_WIN=0 $c --pie < "$T/m.cyr" > "$T/pie" 2> "$T/pie.err" || rc=$? ;;
        esac
        want=0300; [ $how = none ] && want=0200
        got=$(etype "$T/pie")
        echo x >> "$T/nrows"
        if [ "$rc" != 0 ] || [ "$got" != "$want" ]; then
            nm=EXEC; [ "$got" = 0300 ] && nm=DYN
            echo "  FAIL: fork_flag_parity pie $l $how: rc $rc, e_type $nm ($got, want $want)"; echo x >> "$T/red"; continue
        fi
        chmod +x "$T/pie"; r=0; "$T/pie" || r=$?
        [ "$r" = 42 ] || { echo "  FAIL: fork_flag_parity pie $l $how: the binary exited $r (want 42)"; echo x >> "$T/red"; }
    done
done
if [ "$HAVE_QEMU" = 1 ]; then
    rc=0; env CYRIUS_MACHO_ARM=1 "$T/cc/main_aarch64_native" < "$T/m.cyr" > "$T/mo" 2> "$T/mo.err" || rc=$?
    rows=$((rows + 1))
    if [ "$rc" = 0 ] || [ -s "$T/mo" ] || ! grep -q CYRIUS_MACHO_ARM "$T/mo.err"; then
        bad "macho a64n: rc $rc, $(wc -c < "$T/mo" | tr -d ' ') bytes out (want a refusal naming CYRIUS_MACHO_ARM, rc 1, no output)"
    fi
fi
# The x86 forks: refused before the compile — this probe's two syscalls warned first.
printf 'var fd = syscall(257, 0, "x", 0);\nsyscall(60, 0);\n' > "$T/ma.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = x86 ] || continue
    rc=0; env CYRIUS_MACHO_ARM=1 $c < "$T/ma.cyr" > "$T/mx" 2> "$T/mx.err" || rc=$?
    nw=$(grep -cE '^(warning|note)' "$T/mx.err" || true)
    ne=$(grep -c '^error' "$T/mx.err" || true)
    echo x >> "$T/nrows"
    if [ "$rc" != 1 ] || [ -s "$T/mx" ] || [ "$nw" != 0 ] || [ "$ne" != 1 ] || ! grep -q '^error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend' "$T/mx.err"; then
        echo "  FAIL: fork_flag_parity macho $l: rc $rc, $(wc -c < "$T/mx" | tr -d ' ') bytes out, $nw warning / note and $ne error line(s) — $(head -1 "$T/mx.err") (want the CYRIUS_MACHO_ARM refusal alone, rc 1, no output)"; echo x >> "$T/red"
    fi
done

# ── a64fmt: the aarch64 compilers refuse the x86-only output formats (6.7.21's a43) ─────────────────
# cycc_aarch64 (directly, under qemu, and as the arm64 macOS compiler's twin `CYRIUS_MACHO_ARM=1
# cycc_aarch64`) and the native compiler (qemu): each knob alone and three pairs — rc 1, no output, stderr
# exactly the one line naming the first knob set in cycc's order (EFI over WIN, then MACHO, then AGNOS) and
# the compiler. Before the compile: ma.cyr's raw syscall warns on every aarch64 target once it compiles
# (anti-vacuous: checked on the plain run). The native compiler refuses CYRIUS_MACHO_ARM=1 first, as cycc
# does. Controls: the knobs `=0` name no format (the plain image byte for byte); `--version` and
# `--emit-js` answer under a knob. Each compiler wrote its plain aarch64 image, rc 0, without a word.
# CYRIUS_FAE=1, agnos's own format, is refused as well (6.8.6, src/backend/common/env.cyr _fae_needs_agnos).
A64W=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64."
NATW=" requires the x86_64 backend; this is the native aarch64-Linux cycc (aarch64 ELF only). Use cycc on x86_64 Linux."
FAEW="error: CYRIUS_FAE=1 writes agnos's own format: it needs CYRIUS_TARGET_AGNOS=1"
printf 'let x: number = 1;\n' > "$T/af.ts"
drv_emit main_aarch64_macho "$T/cc" || { echo "FAIL: fork_flag_parity: $DRV_WHY"; exit 1; }
printf '%s\n' "$AFORKS
a64m|$T/cc/main_aarch64_macho.emit|main_aarch64_macho" | while IFS='|' read -r l c d; do
    tl=$A64W; [ "$d" = main_aarch64_native ] && tl=$NATW
    rc=0; $c < "$T/ma.cyr" > /dev/null 2> "$T/afw.err" || rc=$?
    echo x >> "$T/nrows"
    if [ "$rc" != 0 ] || ! grep -q '^warning.*syscall 257' "$T/afw.err"; then
        echo "  FAIL: fork_flag_parity a64fmt $l plain: rc $rc, no raw-syscall warning for ma.cyr (the 'before the compile' rows would be vacuous)"; echo x >> "$T/red"
    fi
    while IFS='|' read -r ev named; do
        [ -n "$ev" ] || continue
        want="error: $named$tl"
        rc=0; env $ev $c < "$T/ma.cyr" > "$T/af" 2> "$T/af.err" || rc=$?
        echo x >> "$T/nrows"
        got=$(cat "$T/af.err")
        if [ "$rc" != 1 ] || [ -s "$T/af" ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity a64fmt $l $ev: rc $rc, $(wc -c < "$T/af" | tr -d ' ') bytes out, $(wc -l < "$T/af.err" | tr -d ' ') stderr line(s) — $(head -1 "$T/af.err") (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XA
CYRIUS_TARGET_WIN=1|CYRIUS_TARGET_WIN=1
CYRIUS_TARGET_EFI=1|CYRIUS_TARGET_EFI=1
CYRIUS_MACHO=1|CYRIUS_MACHO=1
CYRIUS_TARGET_AGNOS=1|CYRIUS_TARGET_AGNOS=1
CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1|CYRIUS_TARGET_EFI=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1|CYRIUS_MACHO=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1|CYRIUS_TARGET_WIN=1
XA
    # 6.8.6: agnos's own format, without the target it belongs to; with it, the target is what is refused
    while IFS='|' read -r ev want; do
        rc=0; env $ev $c < "$T/ma.cyr" > "$T/af" 2> "$T/af.err" || rc=$?
        echo x >> "$T/nrows"
        if [ "$rc" != 1 ] || [ -s "$T/af" ] || [ "$(cat "$T/af.err")" != "$want" ]; then
            echo "  FAIL: fork_flag_parity a64fmt $l $ev: rc $rc, $(wc -c < "$T/af" | tr -d ' ') bytes out — $(head -1 "$T/af.err") (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XA
CYRIUS_FAE=1|$FAEW
CYRIUS_FAE=1 CYRIUS_TARGET_AGNOS=1|error: CYRIUS_TARGET_AGNOS=1$tl
XA
    r0=0; $c < "$T/m.cyr" > "$T/af0" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_EFI=0 CYRIUS_MACHO=0 CYRIUS_TARGET_AGNOS=0 CYRIUS_FAE=0 $c < "$T/m.cyr" > "$T/af1" 2> /dev/null || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ "$r1" != 0 ] || [ ! -s "$T/af0" ] || ! cmp -s "$T/af0" "$T/af1"; then
        echo "  FAIL: fork_flag_parity a64fmt $l the five knobs =0: rc $r1 (plain rc $r0) — the image is not the plain build's byte for byte (=0 names no format)"; echo x >> "$T/red"
    fi
    r0=0; env CYRIUS_TARGET_WIN=1 $c --version > "$T/afv" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=1 $c --emit-js "$T/af.ts" > "$T/afj" 2> /dev/null || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || ! grep -q '^cycc' "$T/afv" || [ "$r1" != 0 ] || ! grep -q '^let x = 1;' "$T/afj"; then
        echo "  FAIL: fork_flag_parity a64fmt $l --version / --emit-js under CYRIUS_TARGET_WIN=1: rc $r0 '$(head -1 "$T/afv")', rc $r1 '$(head -1 "$T/afj")' (want both answered, rc 0)"; echo x >> "$T/red"
    fi
done
if [ "$HAVE_QEMU" = 1 ]; then
    want="error: CYRIUS_MACHO_ARM=1: this native aarch64-Linux cycc has no Mach-O emitter (use cycc on an Apple Silicon Mac, or cycc_aarch64 on x86_64 Linux)"
    rc=0; env CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 "$T/cc/main_aarch64_native" < "$T/ma.cyr" > "$T/af" 2> "$T/af.err" || rc=$?
    rows=$((rows + 1))
    { [ "$rc" = 1 ] && [ ! -s "$T/af" ] && [ "$(cat "$T/af.err")" = "$want" ]; } \
        || bad "a64fmt a64n CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1: rc $rc — $(head -1 "$T/af.err") (want its CYRIUS_MACHO_ARM refusal alone, first: cycc's order)"
fi

# ── cxfmt: the cx compiler refuses the seven format / mode knobs before the compile (6.7.21's a44) ──
# cycc_cx (x86_64 Linux) and cx.exe (the same driver built as a PE, under wine): each knob alone and the
# pairs that fix the order (cycc's: CYRIUS_MACHO_ARM=1, the PE by EFI over WIN, CYRIUS_MACHO=1,
# CYRIUS_TARGET_AGNOS=1, PIE — CYRIUS_PIE=1 named over --pie — then CYRIUS_KERNEL=1) — rc 1, no output,
# stderr exactly the one line. CYRIUS_FAE=1 comes after them all (6.8.6). Before the compile: cw.cyr's duplicate fn
# warns once it compiles
# (anti-vacuous: checked on the plain run); `--syntax-only` under a knob is refused as cycc refuses it
# (a35's rule). A `kernel;` source gets CYRIUS_KERNEL=1's line. Controls: the seven knobs `=0`,
# CYRIUS_TARGET_WIN=yes, and CYRIUS_ELF64_KERNEL=1 / CYRIUS_KERNEL_BASE / CYRIUS_KERNEL_FLAT=1 alone (they
# shape a kernel image only: the census's `honoured` rows — cycc's own image is byte for byte its plain one
# under each) leave the plain .cyx byte for byte; `--version` answers under a knob. x86_64 only: under `ulimit -v` (the
# 246 MiB arena refused) a knob still gets its line — read before the arena. cycc_cx read none of them
# and wrote its plain .cyx, rc 0, without a word.
printf 'fn dupf(): i64 { return 1; }\nfn dupf(): i64 { return 2; }\nvar r = dupf();\n' > "$T/cw.cyr"
printf 'kernel;\nvar x = 1;\n' > "$T/cks.cyr"
CXT=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx."
CXP=" select two emit targets (PIE names an ELF output, and a .cyx is none); set one"
CXK='error: `kernel;` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)'
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$d" = main_cx ] || continue
    rc=0; $c < "$T/cw.cyr" > "$T/cw0" 2> "$T/cw0.err" || rc=$?
    echo x >> "$T/nrows"
    if [ "$rc" != 0 ] || [ ! -s "$T/cw0" ] || ! grep -q "duplicate fn 'dupf'" "$T/cw0.err"; then
        echo "  FAIL: fork_flag_parity cxfmt $l plain: rc $rc, $(wc -c < "$T/cw0" | tr -d ' ') bytes, no duplicate-fn warning (the 'before the compile' rows would be vacuous)"; echo x >> "$T/red"; continue
    fi
    while IFS='|' read -r ev av named; do
        [ -n "$named" ] || continue
        case $named in
            MACHO_ARM) want="error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx." ;;
            PIE=1) want="error: the cx bytecode output and CYRIUS_PIE=1$CXP" ;;
            --pie) want="error: the cx bytecode output and --pie$CXP" ;;
            KERNEL) want=$CXK ;;
            FAE) want=$FAEW ;;
            *) want="error: $named$CXT" ;;
        esac
        rc=0; env $ev $c $av < "$T/cw.cyr" > "$T/cwk" 2> "$T/cwk.err" || rc=$?
        echo x >> "$T/nrows"
        got=$(tr -d '\r' < "$T/cwk.err")
        if [ "$rc" != 1 ] || [ -s "$T/cwk" ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity cxfmt $l ${ev:-} ${av:-}: rc $rc, $(wc -c < "$T/cwk" | tr -d ' ') bytes out, $(wc -l < "$T/cwk.err" | tr -d ' ') stderr line(s) — $(head -1 "$T/cwk.err" | tr -d '\r') (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XX
CYRIUS_MACHO_ARM=1||MACHO_ARM
CYRIUS_TARGET_WIN=1||CYRIUS_TARGET_WIN=1
CYRIUS_TARGET_EFI=1||CYRIUS_TARGET_EFI=1
CYRIUS_MACHO=1||CYRIUS_MACHO=1
CYRIUS_TARGET_AGNOS=1||CYRIUS_TARGET_AGNOS=1
CYRIUS_PIE=1||PIE=1
|--pie|--pie
CYRIUS_KERNEL=1||KERNEL
CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1||MACHO_ARM
CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1||CYRIUS_TARGET_EFI=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1||CYRIUS_MACHO=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1||CYRIUS_TARGET_WIN=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_PIE=1||CYRIUS_TARGET_AGNOS=1
CYRIUS_PIE=1|--pie|PIE=1
CYRIUS_PIE=1 CYRIUS_KERNEL=1||PIE=1
CYRIUS_KERNEL=1|--pie|--pie
CYRIUS_KERNEL=1 CYRIUS_TARGET_AGNOS=1||CYRIUS_TARGET_AGNOS=1
CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1||KERNEL
CYRIUS_FAE=1||FAE
CYRIUS_FAE=1 CYRIUS_KERNEL=1||KERNEL
CYRIUS_TARGET_WIN=1|--syntax-only|CYRIUS_TARGET_WIN=1
XX
    rc=0; $c < "$T/cks.cyr" > "$T/cwk" 2> "$T/cwk.err" || rc=$?
    echo x >> "$T/nrows"
    if [ "$rc" != 1 ] || [ -s "$T/cwk" ] || [ "$(tr -d '\r' < "$T/cwk.err")" != "$CXK" ]; then
        echo "  FAIL: fork_flag_parity cxfmt $l a \`kernel;\` source: rc $rc — $(head -1 "$T/cwk.err" | tr -d '\r') (want CYRIUS_KERNEL=1's line, rc 1, no output)"; echo x >> "$T/red"
    fi
    for ev in "CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_EFI=0 CYRIUS_MACHO=0 CYRIUS_MACHO_ARM=0 CYRIUS_TARGET_AGNOS=0 CYRIUS_PIE=0 CYRIUS_KERNEL=0" \
              CYRIUS_TARGET_WIN=yes CYRIUS_ELF64_KERNEL=1 CYRIUS_KERNEL_BASE=0x200000 CYRIUS_KERNEL_FLAT=1; do
        rc=0; env $ev $c < "$T/cw.cyr" > "$T/cw1" 2> /dev/null || rc=$?
        echo x >> "$T/nrows"
        if [ "$rc" != 0 ] || ! cmp -s "$T/cw0" "$T/cw1"; then
            echo "  FAIL: fork_flag_parity cxfmt $l $ev: rc $rc — the .cyx is not the plain build's byte for byte (it names no format)"; echo x >> "$T/red"
        fi
    done
    rc=0; env CYRIUS_TARGET_WIN=1 $c --version < /dev/null > "$T/cwv" 2> /dev/null || rc=$?
    echo x >> "$T/nrows"
    if [ "$rc" != 0 ] || ! grep -q '^cycc' "$T/cwv"; then
        echo "  FAIL: fork_flag_parity cxfmt $l --version under CYRIUS_TARGET_WIN=1: rc $rc '$(head -1 "$T/cwv" | tr -d '\r')' (want it answered, rc 0)"; echo x >> "$T/red"
    fi
    if [ "$l" = cx ]; then
        rc=0; ( ulimit -v 65536; env CYRIUS_TARGET_WIN=1 $c < "$T/cw.cyr" > "$T/cwk" 2> "$T/cwk.err" ) || rc=$?
        r0=0; ( ulimit -v 65536; $c < "$T/cw.cyr" > /dev/null 2> "$T/cwa.err" ) || r0=$?
        echo x >> "$T/nrows"
        if [ "$rc" != 1 ] || [ "$(cat "$T/cwk.err")" != "error: CYRIUS_TARGET_WIN=1$CXT" ] || [ "$r0" = 0 ] || ! grep -q 'cannot map the 246 MiB compiler arena' "$T/cwa.err"; then
            echo "  FAIL: fork_flag_parity cxfmt cx under ulimit -v: CYRIUS_TARGET_WIN=1 rc $rc '$(head -1 "$T/cwk.err")', plain rc $r0 '$(head -1 "$T/cwa.err")' (want the knob's line — read before the arena — and, plain, the arena refused)"; echo x >> "$T/red"
        fi
    fi
done
# The honoured rows' premise: cycc's image under CYRIUS_ELF64_KERNEL=1 / CYRIUS_KERNEL_BASE / CYRIUS_KERNEL_FLAT=1 alone
# (no kernel mode) is its plain image byte for byte — the cx compiler gives cycc's answer by leaving its own alone.
r0=0; "$CC" < "$T/cw.cyr" > "$T/ce0" 2> /dev/null || r0=$?
for ev in CYRIUS_ELF64_KERNEL=1 CYRIUS_KERNEL_BASE=0x200000 CYRIUS_KERNEL_FLAT=1; do
    rc=0; env $ev "$CC" < "$T/cw.cyr" > "$T/ce1" 2> /dev/null || rc=$?
    rows=$((rows + 1))
    { [ "$r0" = 0 ] && [ "$rc" = 0 ] && cmp -s "$T/ce0" "$T/ce1"; } \
        || bad "cxfmt x86 $ev: rc $rc (plain rc $r0) — cycc's image is not its plain one byte for byte (the census's honoured rows for cx assume it)"
done

# ── rvfmt: the riscv64 compiler refuses the five format knobs before the compile (6.8.1) ─────────
# It writes riscv64 ELF only, for Linux and bare (`_rv_format_refused`, src/backend/riscv64/fixup.cyr). Each knob alone
# and the pairs that fix the order (cycc's: CYRIUS_MACHO_ARM=1, the PE by EFI over WIN, CYRIUS_MACHO=1, then
# CYRIUS_TARGET_AGNOS=1), CYRIUS_KERNEL=1 beside one too: rc 1, no output, stderr exactly the one line. Before the
# compile: rw.cyr's `#ifdef` warns once it is preprocessed (anti-vacuous: checked on the plain run); `--syntax-only`
# under a knob is refused too. Controls: the five and CYRIUS_KERNEL `=0`, CYRIUS_TARGET_WIN=yes, and what shapes a
# kernel image only, alone (CYRIUS_ELF64_KERNEL=1, CYRIUS_KERNEL_BASE, CYRIUS_KERNEL_FLAT=1), leave the image byte for
# byte; `--version` and `--emit-js` answer under a knob; CYRIUS_PIE=1 and --pie write the same ET_DYN, which runs to the
# exit code the plain ET_EXEC gives. The `kernel` rows below hold what CYRIUS_KERNEL=1 writes.
printf '#ifdef AA;\nvar zz = 1;\n#endif\nvar x = 42;\nsyscall(60, x);\n' > "$T/rw.cyr"
RVE=" requires the x86_64 backend; this compiler writes riscv64 ELF only. Use cycc."
nrv=0
while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = riscv64 ] || continue
    nrv=$((nrv + 1)); rows=$((rows + 1))
    rc=0; $c < "$T/rw.cyr" > "$T/rw0" 2> "$T/rw0.err" || rc=$?
    if [ "$rc" != 0 ] || ! grep -q "^warning.*'AA;'" "$T/rw0.err"; then
        bad "rvfmt $l plain: rc $rc, no #ifdef warning (the 'before the compile' rows would be vacuous): $(head -1 "$T/rw0.err")"; continue
    fi
    while IFS='|' read -r ev av named; do
        [ -n "$named" ] || continue
        case $named in
            CYRIUS_MACHO_ARM=1) want="error: $named requires the aarch64 backend; this compiler writes riscv64 ELF only. Use cycc_aarch64." ;;
            FAE) want=$FAEW ;;
            *) want="error: $named$RVE" ;;
        esac
        rc=0; env $ev $c $av < "$T/rw.cyr" > "$T/rwk" 2> "$T/rwk.err" || rc=$?
        rows=$((rows + 1))
        if [ "$rc" != 1 ] || [ -s "$T/rwk" ] || [ "$(cat "$T/rwk.err")" != "$want" ]; then
            bad "rvfmt $l $ev $av: rc $rc, $(wc -c < "$T/rwk" | tr -d ' ') bytes out, $(head -1 "$T/rwk.err") (want rc 1, no output, only '$want')"
        fi
    done <<XR
CYRIUS_MACHO_ARM=1||CYRIUS_MACHO_ARM=1
CYRIUS_TARGET_WIN=1||CYRIUS_TARGET_WIN=1
CYRIUS_TARGET_EFI=1||CYRIUS_TARGET_EFI=1
CYRIUS_MACHO=1||CYRIUS_MACHO=1
CYRIUS_TARGET_AGNOS=1||CYRIUS_TARGET_AGNOS=1
CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_EFI=1||CYRIUS_MACHO_ARM=1
CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1||CYRIUS_TARGET_EFI=1
CYRIUS_MACHO=1 CYRIUS_TARGET_WIN=1||CYRIUS_TARGET_WIN=1
CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1||CYRIUS_MACHO=1
CYRIUS_KERNEL=1 CYRIUS_TARGET_AGNOS=1||CYRIUS_TARGET_AGNOS=1
CYRIUS_FAE=1||FAE
CYRIUS_TARGET_WIN=1|--syntax-only|CYRIUS_TARGET_WIN=1
XR
    for ev in "CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_EFI=0 CYRIUS_MACHO=0 CYRIUS_MACHO_ARM=0 CYRIUS_TARGET_AGNOS=0 CYRIUS_KERNEL=0" \
              CYRIUS_TARGET_WIN=yes CYRIUS_ELF64_KERNEL=1 CYRIUS_KERNEL_BASE=0x200000 CYRIUS_KERNEL_BASE=0x200100 CYRIUS_KERNEL_FLAT=1; do
        rc=0; env $ev $c < "$T/rw.cyr" > "$T/rw1" 2> /dev/null || rc=$?
        rows=$((rows + 1))
        { [ "$rc" = 0 ] && cmp -s "$T/rw0" "$T/rw1"; } || bad "rvfmt $l $ev: rc $rc — the image is not the plain build's byte for byte (it names no format)"
    done
    r0=0; env CYRIUS_TARGET_WIN=1 $c --version > "$T/rwv" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=1 $c --emit-js "$T/af.ts" > "$T/rwj" 2> /dev/null || r1=$?
    rows=$((rows + 1))
    { [ "$r0" = 0 ] && grep -q '^cycc_riscv64 ' "$T/rwv" && [ "$r1" = 0 ] && grep -q '^let x = 1;' "$T/rwj"; } \
        || bad "rvfmt $l --version / --emit-js under CYRIUS_TARGET_WIN=1: rc $r0 '$(head -1 "$T/rwv")', rc $r1 '$(head -1 "$T/rwj")' (want both answered, rc 0)"
    r0=0; env CYRIUS_PIE=1 $c < "$T/rw.cyr" > "$T/rwp" 2> /dev/null || r0=$?
    r1=0; $c --pie < "$T/rw.cyr" > "$T/rwq" 2> /dev/null || r1=$?
    rows=$((rows + 1))
    { [ "$r0$r1" = 00 ] && [ "$(etype "$T/rw0")" = 0200 ] && [ "$(etype "$T/rwp")" = 0300 ] && cmp -s "$T/rwp" "$T/rwq"; } \
        || bad "rvfmt $l CYRIUS_PIE=1 / --pie: rc $r0 / $r1, e_type $(etype "$T/rwp") / $(etype "$T/rwq"), plain $(etype "$T/rw0") (want one ET_DYN from both, ET_EXEC without)"
    if drv_runs "$d"; then
        for o in rw0 rwp; do
            r=0; drv_run "$d" "$T/cc" "$T/$o" < /dev/null > /dev/null 2>&1 || r=$?
            rows=$((rows + 1))
            [ "$r" = 42 ] || bad "rvfmt $l $o: the image exited $r (want 42)"
        done
    else echo "  SKIP (named): rvfmt $l's images run: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
done <<XL
$FORKS
XL
[ "$nrv" -ge 1 ] || { rows=$((rows + 1)); bad "rvfmt: no riscv64 compiler ran (floor 1)"; }

# ── ir: CYRIUS_IR is refused, with the switch of today (6.8.8) ──────────────────────────────
for f in src/main*.cyr; do
    rows=$((rows + 1)); sed 's/#.*//' "$f" > "$T/ir.code"
    a=$(_ln '^if (_ir_env_refused() == 1) { syscall(SYS_EXIT, 1); }' "$T/ir.code"); b=$(_ln '^ *PREPROCESS(S);' "$T/ir.code")
    { [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ]; } || bad "ir: $f does not refuse CYRIUS_IR before PREPROCESS (lines '$a' and '$b')"
done
echo 'syscall(60, 42);' > "$T/ir.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    r0=0; $c < "$T/ir.cyr" > "$T/ir0" 2> "$T/ir0.err" || r0=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ ! -s "$T/ir0" ]; then echo "  FAIL: fork_flag_parity ir $l: the plain build: rc $r0, $(wc -c < "$T/ir0") bytes"; echo x >> "$T/red"; continue; fi
    for v in 1 2 3 yes 00 0 ""; do
        rc=0; env CYRIUS_IR="$v" $c < "$T/ir.cyr" > "$T/ir1" 2> "$T/ir1.err" || rc=$?
        echo x >> "$T/nrows"
        case $v in
            0 | "") [ "$rc" = 0 ] && cmp -s "$T/ir0" "$T/ir1" && cmp -s "$T/ir0.err" "$T/ir1.err" && continue; want="rc 0 and the plain build" ;;
            *) want="error: CYRIUS_IR=$v: these passes are gone; ask for an optimized build with CYRIUS_RELEASE=1 (\`cyrius build --release\`)"
               [ "$rc" = 1 ] && [ ! -s "$T/ir1" ] && [ "$(tr -d '\r' < "$T/ir1.err")" = "$want" ] && continue ;;
        esac
        echo "  FAIL: fork_flag_parity ir $l CYRIUS_IR='$v': rc $rc, $(wc -c < "$T/ir1") bytes, '$(head -n 1 "$T/ir1.err")' (want $want)"; echo x >> "$T/red"
    done
    rc=0; env CYRIUS_IR=3 $c --version > "$T/ir1" 2> "$T/ir1.err" || rc=$?
    echo x >> "$T/nrows"
    { [ "$rc" = 0 ] && grep -q '^cycc' "$T/ir1"; } || { echo "  FAIL: fork_flag_parity ir $l: --version under CYRIUS_IR=3: rc $rc, '$(head -n 1 "$T/ir1")'"; echo x >> "$T/red"; }
done

# `cyrius build` has no flag of its own for it and hands the environment to the compiler: the line is shown, nothing is written
mkdir -p "$T/ircli/bin" "$T/ircli/p" "$T/ircli/home"; cp "$CC" "$T/ircli/bin/cycc"; cp "$T/ir.cyr" "$T/ircli/p/a.cyr"; rows=$((rows + 1))
if "$CC" < cbt/cyrius.cyr > "$T/ircli/bin/cyrius" 2> "$T/ir1.err" && [ -s "$T/ircli/bin/cyrius" ]; then
    chmod +x "$T/ircli/bin/cyrius"; rc=0
    (cd "$T/ircli/p" && env HOME="$T/ircli/home" CYRIUS_HOME="$T/ircli/home/.cyrius" CYRIUS_RESOLVED=1 CYRIUS_IR=3 "$T/ircli/bin/cyrius" build a.cyr a) > "$T/ir1" 2>&1 || rc=$?
    { [ "$rc" != 0 ] && [ ! -e "$T/ircli/p/a" ] && grep -q 'CYRIUS_IR=3: these passes are gone; .*CYRIUS_RELEASE=1' "$T/ir1"; } \
        || bad "ir: cyrius build under CYRIUS_IR=3: rc $rc, '$(grep -m1 error "$T/ir1")' (want a failure that shows the compiler's line, and no output file)"
else bad "ir: cbt/cyrius.cyr does not build: $(grep -m1 '^error' "$T/ir1.err")"; fi

# ── caps: the count knobs read their value's leading digits ─────────────────────────────
# K=0x writes K=0's bytes, rc 0 (the loop's stop at the `x` re-read a byte 99,999 past the scratch:
# rc 139); anti-vacuous: K=0 differs from the run without it.
cat > "$T/hc.cyr" <<'XC'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
print("hi\n", 3); var e = getenv("HOME"); if (e != 0) { print("home\n", 5); } syscall(SYS_EXIT, 7);
XC
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = x86 ] || continue
    for k in CYRIUS_REGALLOC_PICKER_CAP CYRIUS_REGALLOC_AUTO_CAP; do
        r0=0; $c < "$T/hc.cyr" > "$T/cp0" 2> /dev/null || r0=$?
        r1=0; env "$k=0" $c < "$T/hc.cyr" > "$T/cp1" 2> /dev/null || r1=$?
        r2=0; env "$k=0x" $c < "$T/hc.cyr" > "$T/cp2" 2> /dev/null || r2=$?
        echo x >> "$T/nrows"
        if [ "$r0" != 0 ] || [ "$r1" != 0 ] || [ "$r2" != 0 ]; then
            echo "  FAIL: fork_flag_parity caps $l $k: rc $r0 unset, $r1 at 0, $r2 at 0x (want 0, 0, 0)"; echo x >> "$T/red"
        elif cmp -s "$T/cp0" "$T/cp1"; then
            echo "  FAIL: fork_flag_parity caps $l $k: $k=0 changed nothing (anti-vacuous)"; echo x >> "$T/red"
        elif ! cmp -s "$T/cp1" "$T/cp2"; then
            echo "  FAIL: fork_flag_parity caps $l $k: $k=0x is not $k=0 (the leading digits)"; echo x >> "$T/red"
        fi
    done
done

# ── formats: two output formats named at once are refused (6.7.21's a36) ───────────────────
# Static: a fork that reads knobs of two or more format families — PE (CYRIUS_TARGET_WIN /
# CYRIUS_TARGET_EFI), Mach-O (CYRIUS_MACHO / CYRIUS_MACHO_ARM), agnos (CYRIUS_TARGET_AGNOS) — calls
# the refusal (`_x86_formats_exclusive`, src/backend/x86/fixup.cyr; a non-x86 fork would need its own
# `*_formats_exclusive`). At 6.7.21 that is src/main.cyr, src/main_win.cyr and src/main_x86_macho.cyr (its
# own Mach-O fixed: a PE or agnos knob beside it is the pair — 6.7.21's a42, the machofmt row). The aarch64
# forks read the PE / x86_64 Mach-O / agnos knobs only to refuse each one (`_a64_x86_format_refused`, 6.7.21's
# a43, the a64fmt row), so no two of them ever build: exempt. So does src/main_cx.cyr (cx bytecode only):
# `_cx_output_knob_refused`, 6.7.21's a44, the cxfmt row; and src/main_riscv64.cyr (riscv64 ELF only):
# `_rv_format_refused`, the rvfmt rows.
nfam=0
for f in src/main*.cyr; do
    sed 's/#.*//' "$f" > "$T/fm.code"
    fams=0
    grep -qE '(_env_var_is_[01]|_read_env)\("CYRIUS_TARGET_(WIN|EFI)"' "$T/fm.code" && fams=$((fams + 1))
    grep -qE '(_env_var_is_[01]|_read_env)\("CYRIUS_MACHO(_ARM)?"' "$T/fm.code" && fams=$((fams + 1))
    grep -qE '(_env_var_is_[01]|_read_env)\("CYRIUS_TARGET_AGNOS"' "$T/fm.code" && fams=$((fams + 1))
    [ "$fams" -ge 2 ] || continue
    grep -q '_a64_x86_format_refused(' "$T/fm.code" && continue
    grep -q '_cx_output_knob_refused(' "$T/fm.code" && continue
    grep -q '_rv_format_refused(' "$T/fm.code" && continue
    nfam=$((nfam + 1)); rows=$((rows + 1))
    grep -q '_formats_exclusive(' "$T/fm.code" || bad "formats: $f reads $fams format families' knobs and never refuses two named at once (_formats_exclusive)"
done
[ "$nfam" -ge 3 ] || { rows=$((rows + 1)); bad "formats: $nfam fork(s) read two format families (floor 3: the x86 ones) — the extraction is stale"; }
# HARDWARE (6.7.21's a42, KN5) — the macOS compilers run only on a Mac. On ach (real Intel macOS) the x86_64
# one built from this tree (cross == native == native2, 2,228,224 B) gives `CYRIUS_MACHO=1 cycc`'s answer in
# 38 of 38 compiles, 2 probes (`var x = 1;`, a stdlib program) x 19 environments: CYRIUS_TARGET_WIN=1,
# _EFI=1, _AGNOS=1, WIN + EFI (one PE: EFI's), each with AGNOS and all three, WIN + CYRIUS_PIE=1, WIN +
# CYRIUS_KERNEL=1 — rc 1, 0 B, stderr exactly the one line naming "the x86_64 Mach-O output" (e.g. "error:
# the x86_64 Mach-O output and CYRIUS_TARGET_WIN=1 select two emit targets; set one"); CYRIUS_MACHO_ARM=1,
# alone and beside CYRIUS_TARGET_WIN=1 — rc 1, 0 B, "error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend;
# this is the x86_64 macOS cycc (x86_64 Mach-O only). Use cycc on an Apple Silicon Mac, or cycc_aarch64 on
# Linux."; none, WIN=0, EFI=0, AGNOS=0, MACHO_ARM=0, WIN=yes, CYRIUS_MACHO=1, WIN=0 + MACHO=1 — the twin's
# image and stderr byte for byte (the stdlib program's runs: rc 0). `--version` and `--emit-js` still answer
# under CYRIUS_TARGET_WIN=1. The compiler before a42 (eb731e35b, which already read CYRIUS_PIE and
# CYRIUS_KERNEL) wrote an image, rc 0, in 20 of the 22 refused rows (the plain one; under WIN + PIE the PIE
# build's) and a40's kernel line in WIN + KERNEL's two; 6.7.20's wrote the plain image in all 22. On ecb
# (real Apple Silicon) the arm64 one (cross == native == native2) gave `CYRIUS_MACHO_ARM=1 cycc_aarch64`'s
# answer in the same 38: then the plain image, the twin reading no PE / agnos / CYRIUS_MACHO knob (WIN +
# KERNEL: a40's arm64 line).
# HARDWARE (6.7.21's a43, KN6) — every aarch64 compiler now refuses those knobs (a64fmt). On ecb the arm64
# macOS one built from this tree (cross == native r1 == r2, 2,490,876 B) gives the twin's rc and image in 40 of
# 40 compiles, 2 probes (`var x = 1;`, a stdlib program) x 20 environments — each knob alone, the pairs and the
# three, CYRIUS_MACHO_ARM=1 beside WIN, WIN + CYRIUS_PIE=1 / CYRIUS_KERNEL=1, CYRIUS_KERNEL=1 alone, each `=0`,
# WIN=yes: 28 refused, rc 1, 0 B, stderr the one line naming the first knob set and "this is the arm64 macOS
# cycc (arm64 Mach-O only). Use cycc on x86_64 Linux." where the twin's names ./build/cycc_aarch64 (KERNEL=1
# alone: a40's line on both); 12 built, the twin's image byte for byte (the stdlib program's runs: 3 passed).
# The pre-a43 one (built from 3f7f7d9d6) wrote the plain arm64 Mach-O, rc 0, in the 24 rows a43 refuses. On pi
# (real aarch64 Linux) the native compiler (cross == n1 == n2, 2,529,624 B) and main_aarch64.cyr built there
# (r1 == r2) refuse each knob alone, the pairs, WIN + PIE / KERNEL — rc 1, 0 B, the one line (n1 naming
# itself; CYRIUS_MACHO_ARM=1 refused first) — and leave `=0` / WIN=yes the plain image (65,968 B, the cross's
# byte for byte); the pre-a43 native wrote that plain image, rc 0, under every knob. Live rows at every release
# gate: scripts/cross-os-selfhost.sh's ach leg (FMT_FAIL: each a42 refusal, its exact line, no output), ecb leg
# (FMT_FAIL: each a43 refusal, its exact line, no output; --version / --emit-js answered under
# CYRIUS_TARGET_WIN=1; the knobs at `=0` the plain image) and pi leg
# (FMT_FAIL: n1 and r1 the same).
# HARDWARE (6.7.21's a44, KN7) — cycc_cx built from this tree for each host (the aarch64 ELF by cycc_aarch64,
# the arm64 Mach-O by CYRIUS_MACHO_ARM=1 cycc_aarch64 (ad-hoc signed), the x86_64 Mach-O by CYRIUS_MACHO=1 cycc,
# cx.exe by CYRIUS_TARGET_WIN=1 cycc) on pi, ecb, ach and cass (C:\cyrius-tests): 21 rows each — the seven knobs
# alone, four pairs, --pie, the seven at `=0`, WIN=yes, CYRIUS_ELF64_KERNEL=1, CYRIUS_KERNEL_BASE, a `kernel;`
# source, --version and --syntax-only under CYRIUS_TARGET_WIN=1 — give x86_64 Linux's answers line for line
# (rc 1, 0 B, the one line; `=0` / yes / the two kernel-image knobs the plain .cyx, 144 B, byte for byte the
# Linux cycc_cx's on all four). The pre-a44 builds (from 2a0c6a890) wrote that plain .cyx, rc 0, in every
# knob row on all four. No host's login environment holds a CYRIUS_* variable. Live rows at every release
# gate: scripts/cross-os-selfhost.sh's CXK rows (the ecb / ach / pi legs' native cycc_cx under each knob, a
# pair, --pie and `=0`; cass's cycc_cx.exe under CYRIUS_TARGET_WIN=1 and =0) — RED (CXK_FAIL) with the pre-a44
# cycc_cx on each of the four.
# The x86 forks: every pair, the PE named by both of its knobs, and all three — rc 1, no output, stderr
# exactly the one line (the PE named by CYRIUS_TARGET_EFI=1 when it is set). Controls, each fork: the
# UEFI PE named by both PE knobs is CYRIUS_TARGET_EFI=1's image, and CYRIUS_TARGET_WIN=0 names no
# format (beside CYRIUS_MACHO=1: the Mach-O).
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = x86 ] || continue
    while IFS='|' read -r pair named cnt; do
        [ -n "$pair" ] || continue
        want="error: $named select $cnt emit targets; set one"
        rc=0; env $pair $c < "$T/hc.cyr" > "$T/fo" 2> "$T/fo.err" || rc=$?
        echo x >> "$T/nrows"
        got=$(tr -d '\r' < "$T/fo.err")
        if [ "$rc" != 1 ] || [ -s "$T/fo" ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity formats $l $pair: rc $rc, $(wc -c < "$T/fo" | tr -d ' ') bytes out, $(wc -l < "$T/fo.err" | tr -d ' ') stderr line(s) — $(head -1 "$T/fo.err" | tr -d '\r') (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XF
CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1|CYRIUS_TARGET_WIN=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1|CYRIUS_TARGET_EFI=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1|CYRIUS_MACHO=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1|CYRIUS_TARGET_WIN=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_EFI=1|CYRIUS_TARGET_EFI=1 and CYRIUS_TARGET_AGNOS=1|two
CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1|CYRIUS_TARGET_EFI=1 and CYRIUS_MACHO=1|two
CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1 CYRIUS_TARGET_AGNOS=1|CYRIUS_TARGET_WIN=1, CYRIUS_MACHO=1 and CYRIUS_TARGET_AGNOS=1|three
XF
    r0=0; env CYRIUS_TARGET_EFI=1 $c < programs/efi_probe.cyr > "$T/fe0" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 $c < programs/efi_probe.cyr > "$T/fe1" 2> "$T/fe1.err" || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ "$r1" != 0 ] || [ "$(head -c 2 "$T/fe1")" != MZ ] || ! cmp -s "$T/fe0" "$T/fe1"; then
        echo "  FAIL: fork_flag_parity formats $l CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1: rc $r1 (EFI alone rc $r0) — $(head -1 "$T/fe1.err" | tr -d '\r') (want one format: CYRIUS_TARGET_EFI=1's UEFI PE)"; echo x >> "$T/red"
    fi
    r0=0; env CYRIUS_MACHO=1 $c < "$T/hc.cyr" > "$T/fm0" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=0 CYRIUS_MACHO=1 $c < "$T/hc.cyr" > "$T/fm1" 2> "$T/fm1.err" || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ "$r1" != 0 ] || [ "$(head -c 4 "$T/fm1" | od -An -tx1 | tr -d ' \n')" != cffaedfe ] || ! cmp -s "$T/fm0" "$T/fm1"; then
        echo "  FAIL: fork_flag_parity formats $l CYRIUS_TARGET_WIN=0 CYRIUS_MACHO=1: rc $r1 (MACHO alone rc $r0) — $(head -1 "$T/fm1.err" | tr -d '\r') (want CYRIUS_MACHO=1's Mach-O: WIN=0 names no format)"; echo x >> "$T/red"
    fi
    # `--version` and the TS modes branch off above the format knobs: a pair does not stop them.
    printf 'let x: number = 1;\n' > "$T/fv.ts"
    r0=0; env CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1 $c --version > "$T/fv" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1 $c --emit-js < "$T/fv.ts" > "$T/fj" 2> /dev/null || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || ! grep -q '^cycc' "$T/fv" || [ "$r1" != 0 ] || ! grep -q '^let x = 1;' "$T/fj"; then
        echo "  FAIL: fork_flag_parity formats $l --version / --emit-js under a format pair: rc $r0 '$(head -1 "$T/fv" | tr -d '\r')', rc $r1 '$(head -1 "$T/fj" | tr -d '\r')' (want both answered, rc 0)"; echo x >> "$T/red"
    fi
done

# ── pepie: PIE beside a PE output (6.7.21's a39) — every fork that can write a PE refuses it before the compile ──
# (after the formats rows: it reads their hc.cyr and fv.ts)
# Static: a fork that reads CYRIUS_TARGET_WIN / CYRIUS_TARGET_EFI (it can write a PE) and sets `_pie_mode`
# calls `_x86_pe_pie_refused` (floor 2: src/main.cyr, src/main_win.cyr); a fork that sets `_pie_mode` and
# reads neither writes no PE, nor does one that reads them only to refuse them — beside its fixed format (the
# x86 Mach-O compiler, `_x86_formats_exclusive(..., 2, ...)`: 6.7.21's a42, the machofmt row) or outright (the
# aarch64 forks, ELF / Mach-O only: `_a64_x86_format_refused`, 6.7.21's a43, the a64fmt row), nor the cx
# compiler, which refuses PIE itself (`_cx_output_knob_refused`, 6.7.21's a44, the cxfmt row), nor the riscv64
# one, which refuses the PE knobs outright (`_rv_format_refused`, the rvfmt rows).
npe=0
for f in src/main*.cyr; do
    sed 's/#.*//' "$f" > "$T/pp.code"
    grep -q '_pie_mode = 1' "$T/pp.code" || continue
    grep -qE '(_env_var_is_[01]|_read_env)\("CYRIUS_TARGET_(WIN|EFI)"' "$T/pp.code" || continue
    grep -qE '_x86_formats_exclusive\(.*, 2, ' "$T/pp.code" && continue
    grep -q '_a64_x86_format_refused(' "$T/pp.code" && continue
    grep -q '_cx_output_knob_refused(' "$T/pp.code" && continue
    grep -q '_rv_format_refused(' "$T/pp.code" && continue
    npe=$((npe + 1)); rows=$((rows + 1))
    grep -q '_x86_pe_pie_refused(' "$T/pp.code" || bad "pepie: $f can write a PE and reads PIE, and never refuses the two together (_x86_pe_pie_refused)"
done
[ "$npe" -ge 2 ] || { rows=$((rows + 1)); bad "pepie: $npe fork(s) read PIE and a PE knob (floor 2: src/main.cyr, src/main_win.cyr) — the extraction is stale"; }
# The x86 forks: rc 1, no output, stderr exactly the one line. ENV|ARGV|THE PE NAMED|THE PIE NAMED|FORKS
# (all: cycc, the PE host stage, cycc.exe; win: the two whose default is PE).
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = x86 ] || continue
    while IFS='|' read -r ev av pen pin forks; do
        [ -n "$pen" ] || continue
        [ "$forks" = win ] && [ "$d" = main ] && continue
        want="error: $pen and $pin select two emit targets (PIE names an ELF output; a PE has no position-independent mode); set one"
        rc=0; env $ev $c $av < "$T/hc.cyr" > "$T/pp" 2> "$T/pp.err" || rc=$?
        echo x >> "$T/nrows"
        got=$(tr -d '\r' < "$T/pp.err")
        if [ "$rc" != 1 ] || [ -s "$T/pp" ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity pepie $l $ev $av: rc $rc, $(wc -c < "$T/pp" | tr -d ' ') bytes out, $(wc -l < "$T/pp.err" | tr -d ' ') stderr line(s) — $(head -1 "$T/pp.err" | tr -d '\r') (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XP
CYRIUS_TARGET_WIN=1 CYRIUS_PIE=1||CYRIUS_TARGET_WIN=1|CYRIUS_PIE=1|all
CYRIUS_TARGET_WIN=1|--pie|CYRIUS_TARGET_WIN=1|--pie|all
CYRIUS_TARGET_EFI=1 CYRIUS_PIE=1||CYRIUS_TARGET_EFI=1|CYRIUS_PIE=1|all
CYRIUS_PIE=1||the default PE output|CYRIUS_PIE=1|win
|--pie|the default PE output|--pie|win
XP
    # Controls: --version and --emit-js branch off above the knobs (a PE + PIE pair does not stop them);
    # PIE beside the Mach-O and agnos formats still builds (Mach-O magic; the agnos ET_DYN).
    r0=0; env CYRIUS_TARGET_WIN=1 CYRIUS_PIE=1 $c --version > "$T/pv" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_WIN=1 CYRIUS_PIE=1 $c --emit-js < "$T/fv.ts" > "$T/pj" 2> /dev/null || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || ! grep -q '^cycc' "$T/pv" || [ "$r1" != 0 ] || ! grep -q '^let x = 1;' "$T/pj"; then
        echo "  FAIL: fork_flag_parity pepie $l --version / --emit-js under CYRIUS_TARGET_WIN=1 CYRIUS_PIE=1: rc $r0 '$(head -1 "$T/pv" | tr -d '\r')', rc $r1 '$(head -1 "$T/pj" | tr -d '\r')' (want both answered, rc 0)"; echo x >> "$T/red"
    fi
    r0=0; env CYRIUS_MACHO=1 CYRIUS_PIE=1 $c < "$T/hc.cyr" > "$T/pm" 2> /dev/null || r0=$?
    r1=0; env CYRIUS_TARGET_AGNOS=1 CYRIUS_PIE=1 $c < "$T/hc.cyr" > "$T/pa" 2> /dev/null || r1=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ "$(head -c 4 "$T/pm" | od -An -tx1 | tr -d ' \n')" != cffaedfe ] || [ "$r1" != 0 ] || [ "$(etype "$T/pa")" != 0300 ]; then
        echo "  FAIL: fork_flag_parity pepie $l CYRIUS_PIE=1 beside CYRIUS_MACHO=1 rc $r0 / CYRIUS_TARGET_AGNOS=1 rc $r1, e_type $(etype "$T/pa") (want both built: a Mach-O, an ET_DYN)"; echo x >> "$T/red"
    fi
done

# ── kernel: CYRIUS_KERNEL / CYRIUS_KERNEL_BASE on the aarch64 compilers ─────────────────
entry() { od -An -j24 -N8 -tx8 "$1" | tr -d ' \n'; }
printf 'var x = 1;\n' > "$T/k.cyr"
printf '%s\n' "$AFORKS" | while IFS='|' read -r l c d; do
    for base in default 0x40200000; do
        rc=0
        if [ "$base" = default ]; then
            want=0000000040000078
            env CYRIUS_KERNEL=1 $c < "$T/k.cyr" > "$T/kimg" 2> "$T/kimg.err" || rc=$?
        else
            want=0000000040200078
            env CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=$base $c < "$T/k.cyr" > "$T/kimg" 2> "$T/kimg.err" || rc=$?
        fi
        echo x >> "$T/nrows"
        got=$(entry "$T/kimg")
        if [ "$rc" != 0 ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity kernel $l $base: rc $rc, entry ${got:-none}, $(wc -c < "$T/kimg" | tr -d ' ') bytes (want rc 0, a kernel image at entry $want)"
            echo x >> "$T/red"; continue
        fi
        if [ "$l" = a64 ]; then cp "$T/kimg" "$T/kref_$base"
        elif ! cmp -s "$T/kimg" "$T/kref_$base"; then
            echo "  FAIL: fork_flag_parity kernel $l $base: the image differs from the cross's"; echo x >> "$T/red"
        fi
    done
done
# CYRIUS_KERNEL_FLAT=1 is riscv64's: the census's honoured rows say that an x86_64 and an aarch64 kernel image stay the
# ELF they are, byte for byte. x86_64's two, ELF32 and ELF64; CYRIUS_TARGET_WIN=0 is what asks cycc.exe for an ELF.
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    case $(drv "$d" backend) in
        x86) set -- "CYRIUS_TARGET_WIN=0 CYRIUS_KERNEL=1" "CYRIUS_TARGET_WIN=0 CYRIUS_KERNEL=1 CYRIUS_ELF64_KERNEL=1" ;;
        aarch64) set -- CYRIUS_KERNEL=1 ;;
        *) continue ;;
    esac
    for ev in "$@"; do
        r0=0; env $ev $c < "$T/k.cyr" > "$T/kf0" 2> /dev/null || r0=$?
        r1=0; env $ev CYRIUS_KERNEL_FLAT=1 $c < "$T/k.cyr" > "$T/kf1" 2> /dev/null || r1=$?
        echo x >> "$T/nrows"
        if [ "$r0$r1" != 00 ] || [ "$(head -c 4 "$T/kf0" | od -An -tx1 | tr -d ' \n')" != 7f454c46 ] || ! cmp -s "$T/kf0" "$T/kf1"; then
            echo "  FAIL: fork_flag_parity kernel $l $ev CYRIUS_KERNEL_FLAT=1: rc $r1 (without it $r0), $(wc -c < "$T/kf1" | tr -d ' ') bytes: not the ELF it is without the knob"; echo x >> "$T/red"
        fi
    done
done
# The riscv64 compiler (6.8.4): e_entry is the base, for QEMU starts an image at its first byte, a jump over the boot
# header; the ELF's one segment is at offset 4096 of the file.
rvk() { rc=0; env "$@" $c $av < "$src" > "$T/ri" 2> "$T/ri.err" || rc=$?; rows=$((rows + 1)); }   # rvk <env>..
nrk=0
while IFS='|' read -r l c d; do
    [ "$(drv "$d" backend)" = riscv64 ] || continue
    nrk=$((nrk + 1)); av=; src=$T/k.cyr
    rvk CYRIUS_KERNEL=1
    if [ "$rc" = 0 ] && [ "$(etype "$T/ri")" = 0200 ] && [ "$(entry "$T/ri")" = 0000000080200000 ]; then cp "$T/ri" "$T/rk"
    else bad "kernel $l CYRIUS_KERNEL=1: rc $rc, entry $(entry "$T/ri"), $(wc -c < "$T/ri" | tr -d ' ') bytes: $(head -1 "$T/ri.err") (want a kernel image at 0x80200000)"; continue; fi
    n=$(od -An -j96 -N8 -tu8 "$T/rk" | tr -d ' ')
    tail -c +4097 "$T/rk" > "$T/rt"
    head -c "$n" "$T/rt" > "$T/rseg"
    { echo 'kernel;'; cat "$T/k.cyr"; } > "$T/kl.cyr"
    src=$T/kl.cyr; rvk CYRIUS_KERNEL=0
    { [ "$rc" = 0 ] && cmp -s "$T/ri" "$T/rk"; } || bad "kernel $l a \`kernel;\` source: rc $rc, not the image CYRIUS_KERNEL=1 gives: $(head -1 "$T/ri.err")"
    src=$T/k.cyr
    av=--pie; rvk CYRIUS_KERNEL=1 CYRIUS_PIE=1; av=
    { [ "$rc" = 0 ] && cmp -s "$T/ri" "$T/rk"; } || bad "kernel $l CYRIUS_KERNEL=1 --pie: rc $rc, not the image without it: the code has no absolute address either way"
    rvk CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=0x200000
    { [ "$rc" = 0 ] && [ "$(entry "$T/ri")" = 0000000000200000 ]; } || bad "kernel $l CYRIUS_KERNEL_BASE=0x200000: rc $rc, entry $(entry "$T/ri"): $(head -1 "$T/ri.err")"
    rvk CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1
    { [ "$rc" = 0 ] && [ "$n" -gt 64 ] && cmp -s "$T/ri" "$T/rseg"; } || bad "kernel $l CYRIUS_KERNEL_FLAT=1: rc $rc, $(wc -c < "$T/ri" | tr -d ' ') bytes, not the ELF's segment of $n: $(head -1 "$T/ri.err")"
    rvk CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1 CYRIUS_KERNEL_BASE=0x200000
    { [ "$rc" = 0 ] && cmp -s "$T/ri" "$T/rseg"; } || bad "kernel $l CYRIUS_KERNEL_FLAT=1 at 0x200000: rc $rc, not the image at 0x80200000: it says no address"
    for b in 0x80200100; do
        rvk CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=$b
        { [ "$rc" = 1 ] && [ ! -s "$T/ri" ] && [ "$(cat "$T/ri.err")" = "error: CYRIUS_KERNEL_BASE=$b (\`[sections] base\`) is no load address for a riscv64 kernel image: write a multiple of 4096 above 0, as 0x80200000" ]; } \
            || bad "kernel $l CYRIUS_KERNEL_BASE=$b: rc $rc, $(wc -c < "$T/ri" | tr -d ' ') bytes out, $(head -1 "$T/ri.err") (want rc 1, no output, the one line that names it)"
    done
done <<XK
$FORKS
XK
[ "$nrk" -ge 1 ] || { rows=$((rows + 1)); bad "kernel: no riscv64 compiler ran (floor 1)"; }
# A base that cannot be read, on every compiler that writes a kernel image (6.8.5): one text, whichever of the knob and
# the `kernel;` line asked for the image, and whatever its shape. CYRIUS_TARGET_WIN=0 is what asks cycc.exe for an ELF.
nkb=" "
KNUM=" (\`[sections] base\`) is no load address for a kernel image: write a 64-bit hex number above 0, as 0x80200000"
K32=" is no load address for this ELF32 kernel image, which must end by 4 GiB: write a lower one, or set CYRIUS_ELF64_KERNEL=1 for an ELF64"
kat() {   # kat <what> <a base> <the first address, as od writes it> <its offset> <its bytes> <env>..: taken, and linked there
    what=$1; b=$2; va=$3; off=$4; n=$5; shift 5; rows=$((rows + 1))
    rc=0; env $w0 "$@" CYRIUS_KERNEL_BASE="$b" $c < "$T/k.cyr" > "$T/kb" 2> "$T/kb.err" || rc=$?
    { [ "$rc" = 0 ] && [ "$(od -An -j$off -N$n -tx$n "$T/kb" | tr -d ' \n')" = "$va" ]; } \
        || bad "kernel-base $l $what: rc $rc, not at $b: $(head -1 "$T/kb.err")"
}
kbad() {   # kbad <a base> <source> <env>..: refused, rc 1, no output, the one line and no other
    b=$1; src=$2; shift 2; rows=$((rows + 1))
    rc=0; env $w0 "$@" CYRIUS_KERNEL_BASE="$b" $c < "$src" > "$T/kb" 2> "$T/kb.err" || rc=$?
    { [ "$rc" = 1 ] && [ ! -s "$T/kb" ] && [ "$(tr -d '\r' < "$T/kb.err")" = "error: CYRIUS_KERNEL_BASE=$b$kwhy" ]; } \
        || bad "kernel-base $l '$b' $* ${src##*/}: rc $rc, $(wc -c < "$T/kb" | tr -d ' ') bytes out, $(head -1 "$T/kb.err") (want rc 1, no output, the one line that names it)"
}
ksame() {   # ksame <what> <a base> <the same base, or `unset`> <source> <env>..: taken, and one image
    what=$1; b=$2; b0=$3; src=$4; shift 4; rows=$((rows + 1))
    r0=0
    if [ "$b0" = unset ]; then env "$@" $c < "$src" > "$T/kb0" 2> /dev/null || r0=$?
    else env "$@" CYRIUS_KERNEL_BASE="$b0" $c < "$src" > "$T/kb0" 2> /dev/null || r0=$?; fi
    rc=0; env "$@" CYRIUS_KERNEL_BASE="$b" $c < "$src" > "$T/kb" 2> "$T/kb.err" || rc=$?
    { [ "$r0$rc" = 00 ] && [ -s "$T/kb0" ] && cmp -s "$T/kb0" "$T/kb"; } \
        || bad "kernel-base $l $what: rc $rc ($r0 with the base $b0), not one image: $(head -1 "$T/kb.err")"
}
{ echo 'kernel;'; cat "$T/k.cyr"; } > "$T/kl.cyr"
while IFS='|' read -r l c d; do
    k=$(drv "$d" backend); w0=CYRIUS_KERNEL_FLAT=0
    case $k in x86) w0=CYRIUS_TARGET_WIN=0 ;; aarch64 | riscv64) ;; *) continue ;; esac
    nkb="$nkb$k "
    kwhy=$KNUM
    for b in 40300000 0X40300000 zzz 0x 0x4030000g 0x0 0x10000000040300000 ' 0x40300000'; do kbad "$b" "$T/k.cyr" CYRIUS_KERNEL=1; done
    kbad zzz "$T/kl.cyr" CYRIUS_KERNEL=0
    kbad zzz "$T/k.cyr" CYRIUS_KERNEL=1 CYRIUS_PIE=1
    [ "$k" != x86 ] || kbad zzz "$T/k.cyr" CYRIUS_KERNEL=1 CYRIUS_ELF64_KERNEL=1
    ksame "'' (an empty one)" '' unset "$T/k.cyr" $w0 CYRIUS_KERNEL=1
    ksame "0x00000000000000000040300000" 0x00000000000000000040300000 0x40300000 "$T/k.cyr" $w0 CYRIUS_KERNEL=1
    ksame "without a kernel image" zzz unset "$T/k.cyr" $w0
    [ "$k" != x86 ] || ksame "a PE" zzz unset "$T/k.cyr" CYRIUS_TARGET_WIN=1 CYRIUS_KERNEL=1
    if [ "$k" != x86 ]; then kat "a base past 4 GiB" 0x140300000 0000000140300000 80 8 CYRIUS_KERNEL=1; continue; fi
    # x86_64's plain image is an ELF32 (6.8.6): p_vaddr is at 60 and p_memsz at 72.
    kwhy=$K32
    for b in 0x100000000 0x140300000 0xFFFFFFFFFFFFF000 0xFFFF0000; do kbad "$b" "$T/k.cyr" CYRIUS_KERNEL=1; done
    kbad 0x140300000 "$T/kl.cyr" CYRIUS_KERNEL=0
    kat "a base below 4 GiB" 0xC0000000 c0000000 60 4 CYRIUS_KERNEL=1
    m=$(od -An -j72 -N4 -tu4 "$T/kb" | tr -d ' ')
    top=$(printf '%x' $((4294967296 - ${m:-0})))
    kat "the last base it ends by 4 GiB at" "0x$top" "$top" 60 4 CYRIUS_KERNEL=1
    kbad "0x$(printf '%x' $((4294967297 - ${m:-0})))" "$T/k.cyr" CYRIUS_KERNEL=1
    kat "an ELF64 past 4 GiB" 0x140300000 0000000140300000 80 8 CYRIUS_KERNEL=1 CYRIUS_ELF64_KERNEL=1
    ksame "--pie, which has no base" 0x140300000 unset "$T/k.cyr" $w0 CYRIUS_KERNEL=1 CYRIUS_PIE=1
done <<XK
$FORKS
XK
for k in x86 aarch64 riscv64; do
    case $nkb in *" $k "*) ;; *) rows=$((rows + 1)); bad "kernel-base: no $k compiler ran" ;; esac
done
# The compilers that write Mach-O (6.7.21's a40) — cycc, the PE host stage and cycc.exe under CYRIUS_MACHO=1,
# cycc_aarch64 under CYRIUS_MACHO_ARM=1 — answer CYRIUS_KERNEL=1 as they answer a `kernel;` source: the
# Mach-O writer's refusal, rc 1, no output, stderr exactly the one line; with CYRIUS_KERNEL_BASE, CYRIUS_KERNEL_FLAT=1
# (and, x86, CYRIUS_ELF64_KERNEL) beside it too. Those act only in kernel mode: alone, each leaves the Mach-O
# byte for byte. Anti-vacuous: the format knob alone builds a Mach-O, rc 0. The native Mach-O compilers
# (src/main_x86_macho.cyr, src/main_aarch64_macho.cyr) run only on a Mac — the machoknobs static rows
# above, and HARDWARE (6.7.21, KN4): on ach (real Intel macOS) and ecb (real Apple Silicon, ad-hoc signed)
# each native compiler built from this tree (cross == native == native2) gives its twin's answer with no
# format knob — rc, image and stderr byte for byte, 56 (ach) / 40 (ecb) compiles: 4 probes (`var x = 1;`, a
# `kernel;` source, a stdlib program, a #host_only include) x CYRIUS_KERNEL=1 (+ CYRIUS_KERNEL_BASE, + x86
# CYRIUS_ELF64_KERNEL, + CYRIUS_PIE, + --pie): rc 1, 0 B, the Mach-O line, or for the #host_only include
# and under CYRIUS_BOUNDS=1 the twin's earlier kernel-mode refusal (kernel mode set at the twin's phase);
# CYRIUS_KERNEL_BASE / CYRIUS_ELF64_KERNEL / CYRIUS_KERNEL=0 alone, CYRIUS_PIE=1 and --pie (inert on arm64),
# CYRIUS_FRAMETRIM=0 and CYRIUS_IR=3 (x86): the twin's image, which runs. Plus every 9th tcyr (92) x 4 envs
# (plain, KERNEL_BASE, ELF64_KERNEL or PIE, KERNEL=1) == the twin's, 368 each. The 6.7.20-shaped forks
# differed in 36 / 30 of the probe files and the 90 corpus KERNEL=1 rows: the plain userland Mach-O, rc 0.
# (6.7.21, the knobs3 review; the kmorder row) The x86 one's stderr differed where a kernel-mode program has a
# computed global initializer (`fn f(): i64 { return 3; }` + `var ec = f();`, a `kernel;` source alike, a
# stdlib program): the twin's refusal follows a "warning: ... in a kernel build the initializer of 'ec' runs
# after the top-level program ..." line per such initializer, the fork's came alone — it ran the gvar inits
# first. On ach after (cross == native == native2): 7 probes (those three, `var x = 1;`, chained and constant
# initializers, a #host_only include) x 9 envs (none, CYRIUS_KERNEL=1 alone and with KERNEL_BASE /
# ELF64_KERNEL / PIE / BOUNDS / IR=3, CYRIUS_KERNEL=0, CYRIUS_KERNEL_BASE alone) — 63 of 63 the twin's rc,
# image and stderr byte for byte (before: 31 of them differed, stderr only); with CYRIUS_TARGET_WIN=1 beside
# CYRIUS_KERNEL=1, rc 1, 0 B, a42's line, as before. Live row at every release gate: cross-os-selfhost.sh's
# ach leg (KMO_FAIL: the twin's warning and refusal, byte for byte).
printf 'kernel;\nvar x = 1;\n' > "$T/ks.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    [ "$d" != main_aarch64_native ] || continue   # it has no Mach-O emitter: the macho row above
    case $(drv "$d" backend) in
        x86) fmt=CYRIUS_MACHO=1; arch=x86_64; kb=0x200000; e64=CYRIUS_ELF64_KERNEL=1 ;;
        aarch64) fmt=CYRIUS_MACHO_ARM=1; arch=arm64; kb=0x40200000; e64= ;;
        *) continue ;;
    esac
    want="error: \`kernel;\` is not supported for $arch Mach-O output (no emitter for it on this target: x86_64 ELF implements kernel;/shared;/object;, aarch64 and riscv64 ELF kernel;, PE kernel; only)"
    r0=0; env $fmt $c < "$T/hc.cyr" > "$T/mk0" 2> "$T/mk0.err" || r0=$?
    echo x >> "$T/nrows"
    if [ "$r0" != 0 ] || [ "$(head -c 4 "$T/mk0" | od -An -tx1 | tr -d ' \n')" != cffaedfe ]; then
        echo "  FAIL: fork_flag_parity kernel-macho $l $fmt: rc $r0 — $(head -1 "$T/mk0.err" | tr -d '\r') (want a Mach-O, rc 0)"; echo x >> "$T/red"; continue
    fi
    while IFS='|' read -r ev src; do
        [ -n "$src" ] || continue
        rc=0; env $fmt $ev $c < "$T/$src" > "$T/mk" 2> "$T/mk.err" || rc=$?
        echo x >> "$T/nrows"
        got=$(tr -d '\r' < "$T/mk.err")
        if [ "$rc" != 1 ] || [ -s "$T/mk" ] || [ "$got" != "$want" ]; then
            echo "  FAIL: fork_flag_parity kernel-macho $l $fmt ${ev:-<a kernel; source>}: rc $rc, $(wc -c < "$T/mk" | tr -d ' ') bytes out, $(wc -l < "$T/mk.err" | tr -d ' ') stderr line(s) — $(head -1 "$T/mk.err" | tr -d '\r') (want rc 1, no output, only '$want')"; echo x >> "$T/red"
        fi
    done <<XK
CYRIUS_KERNEL=1|hc.cyr
CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=$kb|hc.cyr
CYRIUS_KERNEL=1 CYRIUS_KERNEL_FLAT=1|hc.cyr
${e64:+CYRIUS_KERNEL=1 $e64|hc.cyr}
|ks.cyr
XK
    for ev in "CYRIUS_KERNEL_BASE=$kb" CYRIUS_KERNEL_FLAT=1 $e64; do
        rc=0; env $fmt $ev $c < "$T/hc.cyr" > "$T/mk1" 2> /dev/null || rc=$?
        echo x >> "$T/nrows"
        if [ "$rc" != 0 ] || ! cmp -s "$T/mk0" "$T/mk1"; then
            echo "  FAIL: fork_flag_parity kernel-macho $l $fmt $ev: rc $rc, the image differs from $fmt's alone (want it byte for byte: the knob acts only in kernel mode)"; echo x >> "$T/red"
        fi
    done
done

# ── bounds: CYRIUS_BOUNDS and `#bounds` on every runnable fork ─────────────────────────
printf '#ifdef CYRIUS_BOUNDS\nvar r = bounds_mode_marker_xq;\n#endif\nvar x = 1;\n' > "$T/bo.cyr"
printf '#bounds\n#ifdef CYRIUS_BOUNDS\nvar r = bounds_mode_marker_xq;\n#endif\nvar x = 1;\n' > "$T/bl.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    for how in unset env1 line line_env0 env2; do
        rc=0
        case $how in
            unset)     env -u CYRIUS_BOUNDS $c < "$T/bo.cyr" > "$T/bm" 2> "$T/bm.err" || rc=$? ;;
            env1)      env CYRIUS_BOUNDS=1 $c < "$T/bo.cyr" > "$T/bm" 2> "$T/bm.err" || rc=$? ;;
            line)      env -u CYRIUS_BOUNDS $c < "$T/bl.cyr" > "$T/bm" 2> "$T/bm.err" || rc=$? ;;
            line_env0) env CYRIUS_BOUNDS=0 $c < "$T/bl.cyr" > "$T/bm" 2> "$T/bm.err" || rc=$? ;;
            env2)      env CYRIUS_BOUNDS=2 $c < "$T/bo.cyr" > "$T/bm" 2> "$T/bm.err" || rc=$? ;;
        esac
        echo x >> "$T/nrows"
        case $how in
            unset|line_env0) [ "$rc" = 0 ] || { echo "  FAIL: fork_flag_parity bounds $l $how: rc $rc (want 0: the mode off): $(grep -m1 error "$T/bm.err")"; echo x >> "$T/red"; } ;;
            line|env1) { [ "$rc" != 0 ] && grep -q bounds_mode_marker_xq "$T/bm.err"; } \
                || { echo "  FAIL: fork_flag_parity bounds $l $how: rc $rc (want 1 naming the marker: the CYRIUS_BOUNDS predefine visible)"; echo x >> "$T/red"; } ;;
            env2) { [ "$rc" != 0 ] && grep -q 'CYRIUS_BOUNDS must be 0 or 1 (or unset): 2' "$T/bm.err"; } \
                || { echo "  FAIL: fork_flag_parity bounds $l env2: rc $rc (want CYRIUS_BOUNDS=2 refused by name)"; echo x >> "$T/red"; } ;;
        esac
    done
done

# ── coverage: CYRIUS_COVERAGE (+ CYRIUS_COVERAGE_FILE) on every runnable fork ───────────────
printf '#ifdef CYRIUS_COVERAGE\nvar r = cov_mode_marker_xq;\n#endif\nvar x = 1;\n' > "$T/co.cyr"
printf '%s\n' "$FORKS" | while IFS='|' read -r l c d; do
    for how in unset env1 env0 empty nofile env2; do
        rc=0
        case $how in
            unset)  env -u CYRIUS_COVERAGE -u CYRIUS_COVERAGE_FILE $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
            env1)   env CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE=cov.out $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
            env0)   env CYRIUS_COVERAGE=0 CYRIUS_COVERAGE_FILE=cov.out $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
            empty)  env CYRIUS_COVERAGE= CYRIUS_COVERAGE_FILE=cov.out $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
            nofile) env -u CYRIUS_COVERAGE_FILE CYRIUS_COVERAGE=1 $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
            env2)   env CYRIUS_COVERAGE=2 CYRIUS_COVERAGE_FILE=cov.out $c < "$T/co.cyr" > "$T/cm" 2> "$T/cm.err" || rc=$? ;;
        esac
        echo x >> "$T/nrows"
        case $how in
            unset|env0|empty) [ "$rc" = 0 ] || { echo "  FAIL: fork_flag_parity coverage $l $how: rc $rc (want 0: the mode off): $(grep -m1 error "$T/cm.err")"; echo x >> "$T/red"; } ;;
            env1) { [ "$rc" != 0 ] && grep -q cov_mode_marker_xq "$T/cm.err"; } \
                || { echo "  FAIL: fork_flag_parity coverage $l env1: rc $rc (want 1 naming the marker: the CYRIUS_COVERAGE predefine visible)"; echo x >> "$T/red"; } ;;
            nofile) { [ "$rc" != 0 ] && grep -q 'CYRIUS_COVERAGE=1 needs CYRIUS_COVERAGE_FILE=<path>' "$T/cm.err"; } \
                || { echo "  FAIL: fork_flag_parity coverage $l nofile: rc $rc (want CYRIUS_COVERAGE=1 with no FILE refused by name)"; echo x >> "$T/red"; } ;;
            env2) { [ "$rc" != 0 ] && grep -q 'CYRIUS_COVERAGE must be 0 or 1 (or unset): 2' "$T/cm.err"; } \
                || { echo "  FAIL: fork_flag_parity coverage $l env2: rc $rc (want CYRIUS_COVERAGE=2 refused by name)"; echo x >> "$T/red"; } ;;
        esac
    done
done

[ -f "$T/nrows" ] && rows=$((rows + $(wc -l < "$T/nrows")))
[ -f "$T/red" ] && fail=$((fail + $(wc -l < "$T/red")))
if [ -f "$T/notyet" ]; then DRV_NOTYET_SAID="; $((DRV_NOTYET + $(wc -l < "$T/notyet"))) row(s) NOT YET possible, named above"; fi

if [ "$fail" -ne 0 ]; then echo "FAIL fork_flag_parity: $fail of $rows row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: fork_flag_parity — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS fork_flag_parity: $rows rows — --strict (a public fn in two files refused) and --syntax-only honoured on every runnable fork; the count knobs read their leading digits on the x86 forks; CYRIUS_IR refused by every compiler, with the switch of today; --pie / CYRIUS_PIE on the x86 forks' ELF mode and the aarch64 compilers; aarch64 and riscv64 CYRIUS_KERNEL(_BASE), riscv64 _FLAT too, which leaves x86_64's and aarch64's image the ELF it is; a load base that cannot be read refused by each with one text, and an x86_64 ELF32 kernel that does not end by 4 GiB refused by name; CYRIUS_KERNEL=1 refused for Mach-O as a \`kernel;\` source is, and the Mach-O compilers read their twin's knobs but their own format selector and the stderr-only CYRIUS_PROF / CYRIUS_DEBUG_PHASES (the x86 one refusing the format knobs its twin refuses); the aarch64 compilers refuse the x86-only format knobs (CYRIUS_TARGET_WIN / _EFI / _AGNOS, CYRIUS_MACHO) before the compile; the native and x86 forks refuse CYRIUS_MACHO_ARM (x86: before the compile); the x86 forks refuse two output formats named at once and PIE beside a PE output; every x86 fork runs a kernel-mode program in src/main.cyr's order, the program before the deferred gvar inits (kmorder); the cx compiler answers every output knob another fork reads, refusing before the compile the seven that name a format or mode it cannot write and leaving the .cyx alone under CYRIUS_ELF64_KERNEL / CYRIUS_KERNEL_BASE / _FLAT, as cycc leaves its image (cxfmt); the riscv64 compiler refuses the five it cannot write before the compile (rvfmt), and every fork reads every output knob any fork reads, exempt only by a CENSUS_EXEMPT row with its reason (census); CYRIUS_BOUNDS / #bounds and CYRIUS_COVERAGE decided alike on every runnable fork$DRV_NOTYET_SAID"
exit 0
