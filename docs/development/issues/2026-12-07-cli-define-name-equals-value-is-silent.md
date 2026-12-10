# `-D NAME=VALUE` defines a name spelled `NAME=VALUE`, and a bare `-D NAME` reads as 0 in `#if`; neither warns — open

**Status:** 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07.
**Placement:** Unplaced — filed by sakshi for triage.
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
