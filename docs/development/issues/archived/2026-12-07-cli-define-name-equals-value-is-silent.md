# `-D NAME=VALUE` defines a name spelled `NAME=VALUE`, and a bare `-D NAME` reads as 0 in `#if`; neither warns — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane lang, wave 2; commit `6b2689919`, with the review fix `28d1757e6`, and `b05b02aa3` for a misplaced preprocessor error met on the way. **The filed repro** prints the arms it printed, now with a warning on `-D PROBE_LEVEL=3` and on `CYRIUS_DEFINES=PROBE_LEVEL=3`: `'PROBE_LEVEL=3' defines a name spelled that way, not PROBE_LEVEL; to give PROBE_LEVEL a value, write a space for the '=': 'PROBE_LEVEL 3'`. `-DPROBE_LEVEL=3`, refused as an unknown option, builds with the same warning. Warning only, the build unchanged, is a10, an AGENT DEFAULT (2026-12-18), not the user's decision: neither of the filing's two options (set the value, or refuse) was taken. **bhava's section:** one check reads `-D`, `CYRIUS_DEFINES`, `[build] defines` and `[test] defines`. An empty define, one with a control character (a newline started a source line) and one that is no name (`AA,BB`, `9X`, `AA;`) are refused by name, rc 1, where `-D` built each at rc 0; `-D 'NAME 3'` and a macro, `-D 'SQ(x) ((x)*(x))'`, are taken as before. A directive's operand that is not what the directive reads (`#ifdef AA;`, `#ifdef AA#x`, `#if L==2`, `== 0x10`, `&& B == 2`, `L % 2 == 1`) is WARNED at its file, line and column, not refused as bhava asked, and compiles as it did. **Not changed, documented instead:** a bare `-D NAME` is still 0 in `#if` with no warning (the filing expected 1, or a warning), and `-D 'NAME 0x10'` still gives 0 with none; the guide says both. Rows: the new gate tests/gates/frontend/pp_operand_not_a_name_warns.sh (94 rows, 14 mutants), tests/gates/toolchain/cli_args_never_dropped.sh axis 9 (bhava's table, written from this file's text: its repro, 2026-12-09-cli-define-skips-the-define-check.sh, was never in the tree), build_config_precedence.sh (build / test / fuzz, every source) and build_config_windows_arm.sh axis 9 (cyrius.exe under wine). CHANGELOG [6.7.22] § The language: integer-vector operations, mod's file, modes and defines, LG-8, LG-8r, LG-7)

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07.
**Placement:** 6.7.22 — frontend and CLI (picked at the open, 2026-12-18; wave 2, lane lang, unit F2) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit.
**Severity:** Low. The build succeeds and compiles the wrong `#if` arm, with no diagnostic. sakshi's
`-D SAKSHI_LEVEL=3` keeps every level (the default 5), and a bare `-D SAKSHI_LEVEL` compiles out all
but FATAL.
**Affects:** cyrius 6.7.18: `-D`, `CYRIUS_DEFINES` and `[build] defines`, run on `cyrius build`. The
other compiling verbs and `[test] defines` share the same `_defines` path; they were not run.

## Summary

The driver turns each define into one source line, `#define <text>`, and the preprocessor ends a name
only at a blank or a newline. So:

- `-D NAME=VALUE` defines a name spelled `NAME=VALUE`. `#if NAME ...` never sees the value. The
  same holds for `CYRIUS_DEFINES=NAME=VALUE` and `defines = ["NAME=VALUE"]`.
- `-DNAME=VALUE`, the attached spelling, is refused as `unknown option`, so the two spellings
  disagree.
- A bare `-D NAME` defines NAME with value 0, so `#if NAME >= 1` is false. A C compiler's `-D NAME`
  means 1, and its `-D NAME=VALUE` means `#define NAME VALUE`.

The guide (`docs/guides/cyrius-guide.md` § Preprocessor) documents that `#if` reads a name's value and
that a name with no value is 0. It does not say what `-D NAME=VALUE` does.

## Reproduction

`repros/2026-12-07-cli-define-name-equals-value-is-silent.sh` writes a probe that prints which
`#if PROBE_LEVEL` arm compiled (default 5 via `#ifndef`), then builds it six ways. Output on
cyrius 6.7.18, x86_64 Linux:

```
== cyrius build  probe.cyr p
arm: PROBE_LEVEL == 5 (the #ifndef default)
== cyrius build -D PROBE_LEVEL=3 probe.cyr p
arm: PROBE_LEVEL == 5 (the #ifndef default)
defined: a name spelled PROBE_LEVEL=3
== cyrius build -DPROBE_LEVEL=3 probe.cyr p
error: cyrius build: unknown option '-DPROBE_LEVEL=3'
Usage: cyrius build [...] [-D <value>] [...]
== cyrius build -D PROBE_LEVEL probe.cyr p
arm: PROBE_LEVEL == 0
== cyrius build -D PROBE_LEVEL 3 probe.cyr p        # i.e. -D 'PROBE_LEVEL 3', one argument
arm: PROBE_LEVEL == 3
== CYRIUS_DEFINES=PROBE_LEVEL=3 cyrius build probe.cyr p
arm: PROBE_LEVEL == 5 (the #ifndef default)
defined: a name spelled PROBE_LEVEL=3
```

`#ifdef PROBE_LEVEL=3` being taken shows the name really contains `=3`. A project with
`[build] defines = ["PROBE_LEVEL=3"]` gives the same two lines as `CYRIUS_DEFINES`.

Expected: `-D PROBE_LEVEL=3` compiles the `== 3` arm, or the build says why it did not. A bare
`-D PROBE_LEVEL` means 1, as in C, or the build warns where `#if` reads it.

## Root cause

- `cbt/build.cyr:845-853` writes each `_defines` entry verbatim after `#define `.
- `src/frontend/lex/pp/macro.cyr:420` `PP_HASH` ends a name at NUL, LF, CR, space or TAB only, so `=`
  is part of the name.
- `src/frontend/lex/pp/macro.cyr:496` `PP_DEFINE` stores 0 when no blank-separated value follows the
  name.
- `cbt/manifest.cyr:1559` `_cfg_defines_ok` refuses only empty entries and control bytes, so
  `NAME=VALUE` passes.
- `cbt/cli_args.cyr:524-537` splits any argument at its first `=` before the lookup. `-DPROBE_LEVEL`
  is then not a known option and has a value, so the attached `-DNAME` path (taken only when
  `val == 0`) is skipped and the argument is refused.

## Proposed fix

Either, at the one place defines are validated (`_cfg_defines_ok`, and the `-D` path in
`cbt/cli_args.cyr`):

1. Treat `NAME=VALUE` as `#define NAME VALUE`, as `cc` does, for `-D NAME=VALUE`, `-DNAME=VALUE`,
   `CYRIUS_DEFINES` and `defines = [...]`. `PP_DEFINE` reads decimal digits only, so a non-decimal
   VALUE should be refused by name rather than read as 0.
2. Or refuse a define containing `=` with a message that names the `#define NAME VALUE` form.

For the bare form: warn when `#if` / `#elif` compares a name that was defined with no value, or define
a bare `-D NAME` as 1, as `cc` does. The second changes what `#if NAME` reads for existing `-D`
users; the warning does not.

## Consumer-side workaround

sakshi documents both traps (sakshi `README.md` § "Compile-time levels", `src/trace.cyr` header) and
tells users to `#define SAKSHI_LEVEL <n>` in source before the include. `-D 'SAKSHI_LEVEL 3'` (one
argument holding a space) also works on 6.7.18, because the line is pasted verbatim, but nothing
documents it.

## bhava (2026-12-09)

Measured on cyrius 6.7.18, x86_64 Linux, with a script the filing names
(`2026-12-09-cli-define-skips-the-define-check.sh`) that never reached this repo. Its probe exits with 1·AA + 2·BB + 4·CC, the names `#ifdef` saw defined.

**`-D` never runs `_cfg_defines_ok`.** The four `-D` reads (`cbt/cli_args.cyr:945`, `cbt/manifest.cyr:1707`, `:2544`
and `:2605`) keep the values as given. Every `CYRIUS_DEFINES` and `defines = [...]` read calls the check
(`cbt/manifest.cyr:1665`, `:1698`, `:1768`, `:1924`, `:2553`, `:2600`, `:2603`), whose comment says why: a newline
"would START A NEW SOURCE LINE in the materialized unit". So text that `CYRIUS_DEFINES` refuses builds from `-D`:

```
cyrius 6.7.18
-D AA (the control)                build rc 0, exit 1
-D ""                              build rc 0, exit 0
-D "AA,BB"                         build rc 0, exit 0
-D AA<TAB>BB                       build rc 0, exit 1
-D AA<0x01>                        build rc 0, exit 0
-D AA<LF>#define CC                build rc 0, exit 5
-D AA<LF>fn zz( {                  build rc 1, exit -
    error:<source>:2:8: expected identifier, got '{'
    error:lib/syscalls_x86_64_linux.cyr:20:1: an `enum` declaration belongs to the declaration section at top level,
cyrius test -D AA<LF>#define CC    rc 0
    test: CC defined
-- the same texts in CYRIUS_DEFINES:
CYRIUS_DEFINES=AA,BB               build rc 0, exit 3
CYRIUS_DEFINES=AA<TAB>BB           build rc 1, exit -
    error: a define is empty or holds a control character: CYRIUS_DEFINES
CYRIUS_DEFINES=AA<0x01>            build rc 1, exit -
    error: a define is empty or holds a control character: CYRIUS_DEFINES
CYRIUS_DEFINES=AA<LF>#define CC    build rc 1, exit -
    error: a define is empty or holds a control character: CYRIUS_DEFINES
-- the directive side (AA defined; 1 = #ifdef AA; taken, 2 = #ifdef AA#x taken):
semi.cyr                           build rc 0, 0 diagnostics, exit 0
accepted silently: 7
repro: DEFECT PRESENT (a -D value, or a directive operand, that is no name builds silently)
```

- `-D ""` builds, and `-D` of `AA` and the byte 0x01 builds and defines no AA.
- A newline in a `-D` value starts a source line that no file holds: `-D 'AA<LF>#define CC'` defines CC, in
  `cyrius build` and in `cyrius test` (the `:2544` read). `-D 'AA<LF>fn zz( {'` is parsed as source, and the build
  fails with errors at `<source>:2:8` and in `lib/syscalls_x86_64_linux.cyr`, neither of which holds the text.
- `-D "AA,BB"` defines one name, spelled `AA,BB`, where `CYRIUS_DEFINES=AA,BB` defines AA and BB. `_cfg_defines_ok`
  passes `AA,BB`, as it passes `NAME=VALUE`.

**A directive's own operand ends the same way.** After `#define AA 1`, `#ifdef AA;` and `#ifdef AA#x` are both false,
with no diagnostic (PP_HASH, above), and `cyrius lint` reports 0 warnings. A slip in a hand-written directive tests
another name silently, and a check on the define side alone does not reach it.

**What would close both.** Run `_cfg_defines_ok` on the `-D` values too, and make it a name check: an identifier
(`[A-Za-z_][A-Za-z0-9_]*`), followed by nothing or, if option 1 above is taken, by `=` and a value. That one rule
refuses the empty value, the control bytes, the newline, `,`, `=` (under option 2) and `;`. In the preprocessor,
refuse an `#ifdef`, `#ifndef` or `#define` whose name is followed by anything but a blank, a CR or the line's end (or
`(`, for a function-like `#define`).

**bhava's guard.** bhava passes `-D` only from its probe harness, `scripts/probes/run.sh`, which refuses a `-D` name
outside `[A-Za-z0-9_]` (bhava `docs/development/port-parity.md` §14.5, "The -D flag checks nothing"). Its bundle name
check, `scripts/p12_names.py`, reads a directive's operand as 6.7.18 does (§14.6).
