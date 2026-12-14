# `#deprecated` and `#assert` messages are printed with their control bytes raw, so a message can forge a diagnostic line — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane dprop, wave 1; commits `52e47481a`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § `#deprecated` on a var / const, stray attributes, escaped messages)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09, with
[`repros/2026-12-09-deprecated-and-assert-messages-print-control-bytes-raw.sh`](repros/2026-12-09-deprecated-and-assert-messages-print-control-bytes-raw.sh).
**Placement:** 6.7.20 — repair release 2 (dprop lane, wave 1, unit D1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-09, bhava 3.0's port (M0), building its probe harness (bhava `scripts/probes/run.sh`).
**Severity:** Low. No wrong code. A message in any compiled file, a vendored dependency's bundle included, can print
lines that read as the compiler's own `warning:` or `error:` diagnostics, and a CR in it hides the real warning on a
terminal. A gate that counts or matches diagnostic lines reads the forged ones.
**Affects:** cyrius 6.7.18 (the repro), x86_64 Linux, `cyrius build`. Both print sites are in the shared front end
(`src/frontend/parse/`); other targets and earlier releases were not run.

## Summary

The lexer decodes a string literal's escapes, so when a `#deprecated("…")` or `#assert …, "…"` message reaches its
diagnostic, a `\n`, `\r`, `\x0a`, `\u000a` or `\x1b` in it is already the byte it names, and a raw newline in the
literal is still a newline. The compiler writes the message's bytes as they are, after `'<fn>' is deprecated: ` or
`#assert failed: `. So:

- a newline, escaped or raw, ends the compiler's line, and the message's next bytes start a line of their own. When
  they read `warning:<source>:1:1: …` or `error:<source>:2:1: …`, nothing tells that line from a diagnostic;
- a CR, or `\x1b[2K\r`, stays inside the compiler's line, and a terminal prints the message's text over the real
  warning.

A forged `error:` line from a `#deprecated` message leaves the build at exit 0. A forged `warning:` line adds a warning
to the log a warning-free gate reads, and can supply a text a gate matches. An include path is not affected: its
escapes stay literal (`error: cannot open include file: nope\x0a…`). These are the only two `_ew(_lit_ptr(…))` calls in
`src/`.

## Reproduction

The repro writes an included file with four deprecated fns, a program that calls them, and a program with one failing
`#assert`. It prints the diagnostics through `cat -v` (a CR shows as `^M`), then counts the lines a message started and
the CR bytes. Output on cyrius 6.7.18, x86_64 Linux:

```
cyrius 6.7.18
== cyrius build dep.cyr (four deprecated calls; rc 0), stderr, cat -v:
warning:<source>:3:31: 'old_a' is deprecated: use new_a
warning:<source>:1:1: forged by \x0a
warning:<source>:3:41: 'old_b' is deprecated: use new_b
error:<source>:2:1: forged by a raw newline
warning:<source>:3:51: 'old_c' is deprecated: use new_c^Mwarning:<source>:3:1: forged by \r, over the real one
warning:<source>:3:61: 'old_d' is deprecated: use new_d
error:<source>:4:1: forged by \u000a
== cyrius build asr.cyr (one failing #assert; rc 1), stderr, cat -v:
error:<source>:2:17: #assert failed: x
error:<source>:9:9: forged by \n
dep.cyr: 5 warning lines for 4 calls; asr.cyr: 2 error lines for 1 assert
lines a message started: 4; CR bytes: 1
repro: DEFECT PRESENT (a message printed a diagnostic line of its own, or a CR)
```

Expected: one diagnostic line for each deprecated call and one for the assert, each message on its own diagnostic's
line with its control bytes escaped (`use new_a\nwarning:…`), or the directive refused. The repro exits 1 while a line
a message started reads as a diagnostic, or a CR is printed.

## Root cause

- `src/frontend/parse/fn/call.cyr:93`, `_DEPRECATED_WARN`: `_ew(_lit_ptr(S, _dep_msg), _dep_len)`.
- `src/frontend/parse/stmt.cyr:838`, the `#assert` arm: `_ew(_lit_ptr(S, sv), slen)`.

Both write the side table's bytes (`_lit_ptr`, `src/frontend/lex/lex.cyr:2343`; 6.6.17 moved directive messages
there) without looking at them.

## Proposed fix

Either:

1. Write both messages through one escaping writer: a byte below 0x20, 0x7F and `\` printed as an escape (`\n`, `\r`,
   `\t`, `\xNN`, `\\`), every other byte as it is, so UTF-8 text is unchanged.
2. Or refuse, at the directive and by name, a message that holds a control byte, as 6.7.17's D28 refuses a tail after
   an `#assert`'s message.

Neither changes a message in use. A scan of the ecosystem's checkouts on the filing machine (788 `.cyr`, `.tcyr`,
`.bcyr` and `.fcyr` files that hold `#deprecated` or `#assert`) found no message with a backslash, and none running
past its line, outside bhava's probes of this defect.

## Consumer-side workaround

bhava's probe harness, `scripts/probes/run.sh`, refuses a `#deprecated` or `#assert` string in a probe that holds any
escape but `\\` and `\"`, or that does not close on its line, before anything is built (bhava
`docs/development/port-parity.md` §14.5). The harness counts and matches `warning:<file>:L:C:` and `error:` lines, as
bhava's warning-free gate does. A consumer can check only the files it writes: a vendored bundle's messages reach its
build log unchecked. bhava's `src/` declares no `#deprecated` yet.
