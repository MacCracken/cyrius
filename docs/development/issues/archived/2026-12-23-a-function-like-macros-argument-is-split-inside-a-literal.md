# A function-like macro's argument is split at a comma, and its call ended at a `)`, inside a string or char literal — RESOLVED

> ✅ **RESOLVED in v6.8.2** (lane lang, commits `0472d7589` – `bae8de506` and `b87441988`, by the user's D3: a literal is one piece. "None was seen to compile to wrong code" below is not so: a comment in a wrapped call took the next statement with it, a newline in an argument's string was a blank, and a parameter was replaced at the end of a longer name, each with no message. Rows: tests/gates/frontend/macro_invocation_boundary.sh, 588 row-legs, 26 mutants). CHANGELOG [6.8.2]

**Status:** ✅ **RESOLVED in v6.8.2** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-23 with the compiler of l681-tool, whose macro.cyr is f5eb74a3b's (6.8.0's).
**Placement:** 6.8.2 — the user's choice in that release's decision round: the fix makes programs compile that are refused today.
**Discovered:** 2026-12-23, by the 6.8.1 tool lane while it taught cyrlint's init-order rule to expand macros, and
reproduced by its review. Older than the lane, which does not touch src/frontend/lex/pp/macro.cyr.
**Severity:** Low. Every shape below is refused at compile time; none was seen to compile to wrong code. The messages
name the macro's argument count, not the literal.
**Why filed, not fixed in the lane:** the fix makes programs compile that are refused today, so it is the user's decision.
The guide records half of it as a known gap (Preprocessor limits, docs/guides/cyrius-guide.md:6857: "known gap: that
includes a comma inside a string literal"). It says nothing of a `)`, a `(` or a char literal.

## Reproduction

Each line is a program of its own, with `#define M(a) a` (and, for the last, `#define N(a, b) b`) above it and
`syscall(60, 0);` below it, compiled with `build/cycc < file`:

| line | result |
|---|---|
| `var s = M("x,y");` | `error: function-like macro 'M': takes 1 argument, given 2` |
| `var s = M(',');` | `error: function-like macro 'M': takes 1 argument, given 2` |
| `var s = M("x)y");` | `error:<source>:3:16: expected ';', got ')'` |
| `var s = M(')');` | `error:<source>:3:9: multi-byte char literal not supported` |
| `var s = M("(");` | `error: function-like macro 'M': an invocation has no closing ')'` |
| `var s = N("a", "b,c");` | `error: function-like macro 'N': takes 2 arguments, given 3` |

`var s = M("ok");` and `var s = M('x');` compile. Expected: a literal inside an argument is one unit, so all six compile.

## Root cause

`PP_EXPAND` (src/frontend/lex/pp/macro.cyr:245) reads the call's arguments one byte at a time and acts on every `(`, `)`
and `,` it meets. It does not know that it is inside a literal. The scan that decides where a macro may start does
(`PP_LEXST`, 6.6.6).

## Acceptance

- The argument scan copies a string or char literal, escapes included (`"\""`, `'\''`), as one unit.
- The six lines compile and give the literal's value, on x86_64 and aarch64, with a row each and a mutant.
- An unterminated literal inside a call is still refused, and by its own message.
- The guide's "known gap" line goes. `PP_ARGS_ON_LINE` (macro.cyr:107) counts the same brackets, but only for a call
  inside a `#` comment, where a quote opens no literal: it must stay able to end an argument at an apostrophe's line.
- src/ changes, so seed-derive passes.
