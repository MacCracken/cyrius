# An included file's `kernel;`, `shared;` or `object;` switches the whole build's output, and the build says OK — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane lang, wave 2; commit `b7a0e16a9`, on `bd255b99c` and `98221be24`; beside them `bb0b82b66` and `1d5a32a8f`, the review fixes `daf7558c3` and `3648d8d7d`, and `14418d56a` for two of the gates. `kernel;`, `shared;` and `object;` in an included file or a `[build] modules` file are one error at their own file and line, on every target, and set nothing: `` error:dep.cyr:1:1: `shared;` must sit in the build's entry file - it switches the whole program's output ``. The entry's own line gives the image it gave. Refusing, where the filing also accepted a warning, is a11, an AGENT DEFAULT (2026-12-18), not the user's decision; the rule and its words are `#bounds`'s. **The filed repro**, run with `CYRIUS_RESOLVED=1`, reports `silent switches: 0`, rc 0. Its path-dep manifest pins 6.7.18: where the store holds 6.7.18 the CLI redirects that row to the released toolchain, and without the variable it still reports 1, rc 1. **Not changed:** below the entry's first top-level statement an included mode line is still the older parse error, `expected '=', got ';'`. **Found under it and fixed:** in a project with a `version`, `cyrius build` read the FIRST included file as part of the entry, so this refusal would have missed it, its `private` functions were callable from any file and its errors named `<source>`; and the map that says which file holds a line stopped at 1,024 include spans or 32 KB of names, and grows now. Rows: the new gate tests/gates/frontend/mode_line_entry_only.sh (37 rows on six targets and through `cyrius build`, four mutants), pkgver_visible_in_includes.sh axes 8 and 9, fileid_substrate.sh 6a - 6g. CHANGELOG [6.7.22] § The language: integer-vector operations, mod's file, modes and defines, LG-5, LG-2, LG-3, LG-4, LG-11, LG-12)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09: the
[repro](../repros/2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.sh) exits 1.
**Placement:** 6.7.22 — frontend and CLI (picked at the open, 2026-12-18; wave 2, lane lang, unit F1) — never 7.x.
**Discovered:** 2026-12-09, bhava's Rust → Cyrius port (M0 part 3b; the dependency-bundle probe P12,
`bhava/docs/development/port-parity.md` §14.6, rounds r6 km1 and r6v ob1): the three forms define no name, but in an
included file they switch the consumer's build output.
**Severity:** Low. It needs a dependency that declares a mode, by mistake or on purpose, and on x86_64 the result does
not run. But the build exits 0 and prints `OK`, so a check that only builds passes, and on aarch64 the switched image
still runs to the program's exit status under qemu-aarch64, with its W^X split gone.
**Affects:** cyrius 6.7.18 (the repro, x86_64 Linux): x86_64 ELF output, all three forms; aarch64 ELF, `kernel;`.
Measured, not in the repro: on aarch64 an included `shared;` is refused naming no file (`` error: `shared;` is not
supported for aarch64 ELF output … ``) and `object;` as `error:dep.cyr:1:1: unexpected object`; on PE an included
`kernel;` gives a PE byte-identical to the build without it, and `shared;` and `object;` are refused naming no file.
Earlier releases were not run.

## Summary

The front end reads `kernel;`, `shared;` and `object;` as top-level declarations wherever they stand in the
preprocessed stream, up to the first top-level statement. An included file's text is part of that stream, so a
dependency's bundle (vendored as `lib/X.cyr`) that declares one sets the output mode of the consumer's whole program:
an i386 multiboot image, a shared object or a relocatable in place of an executable. The build prints `OK` and exits
0, and nothing names the file that chose the mode.

The guide presents the forms as the entry file's (§ Kernel Mode: `kernel;` then "Rest of the file is kernel code"),
and § Kernel-mode module restriction checks "your own includes" in a kernel build. It does not say that an included
file can select the mode.

Where includes usually stand, at the top, the switch takes effect. After the first top-level statement an included
mode declaration is a parse error instead (`error:dep.cyr:1:7: expected '=', got ';'` for `kernel;`), and after a
top-level `var` it still switches the build.

## Reproduction

[The repro](../repros/2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.sh) writes under
`build/upstream-repros/`. `m.cyr` is `include "dep.cyr"` and `syscall(60, 7);`; each row changes only `dep.cyr`'s first
line. The last row is a project whose `[deps.dd]` is a path dep with `dist/dd.cyr` declaring `shared;`, built with
`cyrius build`.

```sh
sh docs/development/issues/repros/2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.sh; echo $?
```

Output on cyrius 6.7.18, x86_64 Linux, with qemu-aarch64 11.1 (`diag` counts the build's lines holding `warning` or
`error`; `run` is the output's exit status, under qemu-aarch64 for the aarch64 rows):

```
cyrius 6.7.18
x86_64 dep.cyr none     rc 0  diag 0  OK (4448 bytes)   ELF 64-bit LSB executable, x86-64      run 7
x86_64 dep.cyr kernel   rc 0  diag 0  OK (408 bytes)    ELF 32-bit LSB executable, Intel i386  run 139
x86_64 dep.cyr shared   rc 0  diag 0  OK (552 bytes)    ELF 64-bit LSB shared object, x86-64   run 139
x86_64 dep.cyr object   rc 0  diag 0  OK (832 bytes)    ELF 64-bit LSB relocatable, x86-64     run 126
x86_64 entry kernel     rc 0  diag 0  OK (360 bytes)    ELF 32-bit LSB executable, Intel i386  run 139
aarch64 dep.cyr none    rc 0  diag 0  OK (65888 bytes)  LOAD 0x400000 RE, LOAD 0x600000 RW     run 7
aarch64 dep.cyr kernel  rc 0  diag 0  OK (576 bytes)    LOAD 0x40000000 RWE                    run 7
x86_64 path dep shared  rc 0  diag 0  OK (552 bytes)    ELF 64-bit LSB shared object, x86-64   run 139
silent switches: 5
repro: DEFECT PRESENT (an included file's mode declaration switched the build output, and the build said OK)
```

`x86_64 entry kernel` is the control: the entry's own `kernel;`, the documented use, gives the same i386 image as the
included one. With `shared;`, the DCE note's text says `(shared;)` in passing; nothing else in any row mentions the
mode.

Expected: an included file's mode declaration is refused, or at least warned, naming the file and line, and the
consumer's build keeps the output its entry and flags ask for.

## Root cause

`_tl_scan1` (`src/frontend/parse/fn/def.cyr:1691`) hands each declaration-zone token to `_tl_scan1_mode` (`:1781`),
which calls `_tl_kmode` (`:1791`) for `kernel`, `shared` and `object` (the last only where `objok` is 1). `_tl_kmode`
stores the mode at `S + 0x18FCA0`. Nothing asks which file the token came from.

The file map already answers that: `FM_FILEID(S, GTLINE(S, ti))` (`src/frontend/lex/lex.cyr:192`) is 0 for the main
source and non-zero inside an included file's span, and `private` uses it (`src/frontend/parse/vis.cyr:84`, `:182`).

## Proposed fix

In `_tl_scan1_mode`, before `_tl_kmode`, when `FM_FILEID` of the mode token's line is not 0, refuse it with the file
and line, for example `error:dep.cyr:1:1: 'kernel;' selects the build's output and is allowed only in the build's entry
file`. If a supported layout relies on a mode declared in an included file, a warning that names the file and the
mode keeps it building and makes it visible; `cyrius build -v` could also print the mode and where it came from. The
same check covers every fork, since all seven share `_tl_pass1`.

## Consumer-side workaround

bhava's bundle checks hold it: its name check (`bhava/scripts/p12_names.py`) refuses a top-level statement outside the
build's entry, these three forms among them, and its bundle probe (`bhava/scripts/p9_bundles.py`) builds every bundle
set for x86_64 ELF, aarch64 and PE, checks each binary's machine and runs it, so a switched x86_64 build fails there.
Without such a check, read the output's type after the build (`file`, `readelf -h`), or grep the vendored `lib/` for a
line that is only `kernel;`, `shared;` or `object;`.
