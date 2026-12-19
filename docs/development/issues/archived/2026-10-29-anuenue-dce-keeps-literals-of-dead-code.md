# `CYRIUS_DCE=1` removes a dead fn but keeps the string literals only it reads: 307 KB of Unicode tables in every agnostik consumer — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane dce, wave 1; commit `d737b043c`, its guide text corrected by `8904a2fe7`. Under `CYRIUS_DCE=1` the image keeps only the string bytes some surviving code reads. The filed repro now builds `without` / `global` / `fnlocal` to 4,520 / 4,520 / 4,520 B, with the literal in none; 6.7.20 built them to 4,520 / 104,528 / 104,528 B, with the literal in two. These are gone: a literal in a removed fn, a `const` string only removed fns read, and a global's lone-literal initializer whose global no surviving code names. Equal literals stay one pointer-equal copy while any reader of any declaration of the bytes lives; that is the issue's shared-bytes constraint, pinned by row L3 and mutation L7b. A literal holding a NUL keeps its whole window. Measured in-tree: a hello-world including lib/unicode/ went 321,336 -> 12,776 B, and one including lib/bayan.cyr 88,200 -> 12,776 B. This holds on x86 ELF (static, --pie, kernel;, shared;, CYRIUS_WX=0, CYRIUS_IR=3), aarch64 ELF, PE and both Mach-Os. The literal of the global the exit-value load names stays: a15, the agent default at the wave-1 integration (2026-12-14), left that load's rule unchanged. No other decision was needed. Rows: tests/gates/codegen/dce_drops_dead_literals.sh L1 – L6 (L1 the filed repro; L2 a bayan-shaped table, byte-identical to its one-byte twin on every target; L3 shared bytes; L4 NUL-holding aliasing; L5 pointer identity), with mutations L7a – L7e RED. CHANGELOG [6.7.21] § Dead-code elimination, DC-8)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured 2026-10-29 against cyrius 6.7.18 on x86_64 Linux with
[`repros/2026-10-29-dce-keeps-literals-of-dead-code.sh`](../repros/2026-10-29-dce-keeps-literals-of-dead-code.sh).
**Placement:** 6.7.21 — the DCE and runtime repairs (dce lane, wave 1, unit X3; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Source:** anuenue (`/home/macro/Repos/anuenue`), found while cutting its 1.5.1 (cyrius 6.7.9 → 6.7.18, agnostik
1.12.0 → 2.0.0).
**Discovered:** 2026-10-29, attributing anuenue's binary-size step at the toolchain move.
**Severity:** Low — no wrong value; a size cost. anuenue's DCE binary goes from 248 288 B to 532 448 B, and 307 252 B
of it is data no live code reads.
**Affects:** cyrius 6.7.18 (the repro). The Unicode tables reach consumers from 6.7.13, when `bayan`'s fold began
including `lib/unicode/` (per agnostik's 1.12.1 CHANGELOG). Earlier releases not checked.

## Summary

With `CYRIUS_DCE=1`, a function nothing reaches is eliminated, but a string literal that only that function reads stays
in `.rodata`. That holds for a literal used as a global's initializer and for one inside the dead function's body.

The large case is `lib/bayan.cyr`. It includes the seven `lib/unicode/` files, whose `_*_data.cyr` hold the Unicode
17.0.0 normalization, case-fold and category tables as global string literals (`var _UNICODE_CAT_PIECE_0 = "…";` and
so on). agnostik's `dist/agnostik.deps` lists `bayan`, because since 6.7.17 the `#derive(Serialize)` expansion calls
`bayan_json_get_by_str`. So every consumer of agnostik carries the tables, though DCE drops every function that reads
them.

In anuenue 1.5.1's binary, all three tables are present byte for byte: `_normalize_data` 154 002 B, `_casefold_data`
95 234 B, `_categories_data` 58 016 B. anuenue calls no `bayan_*` or Unicode function, and none survives DCE.
agnostik's own x86_64 DCE build shows the same `.rodata` growth at 6.7.18 (+341 994 B, its 1.12.1 CHANGELOG), and its
CHANGELOG records that "DCE drops the fns that read those tables but keeps their literals". This file is the issue for
that sentence; none was found in `issues/` or `archived/`.

## Reproduction

```sh
sh docs/development/issues/repros/2026-10-29-dce-keeps-literals-of-dead-code.sh
```

**Actual** (cyrius 6.7.18, x86_64 Linux):

```
without      4456 B   literal in image: 0
global     104472 B   literal in image: 1
fnlocal    104464 B   literal in image: 1
```

`global` and `fnlocal` each report `note: 1 unreachable fns (60 / 64 bytes NOPed)` and `dead code eliminated`, yet the
100 000-byte literal only that fn reads is still in the image.

**Expected:** the literal goes with the last code that reads it, and `global` / `fnlocal` come out near `without`'s
4 456 B.

**Downstream, pinned:** anuenue at commit `8c7c76c` (tag 1.5.0) plus its uncommitted 1.5.1 pin move
(`cyrius = "6.7.18"`, agnostik `2.0.0`). `CYRIUS_DCE=1 cyrius build src/main.cyr build/anuenue` gives 532 448 B. Section
sizes against 1.5.0 on 6.7.9: `.text` 125 616 → 126 704 B, `.rodata` 38 790 → 381 221 B. The same tree on 6.7.18 with
the *old* dep tags (agnostik 1.12.0) is already 531 824 B, so the step is the toolchain's snapshot, not a dep tag.

## Root cause (if known)

Not investigated by the consumer. Speculation, flagged as such: DCE works at function granularity, and the data
section is emitted whole, so string literals are not tied to the functions that reference them.

## Proposed fix

None — just surfacing.

## Consumer-side workaround (if any)

None. anuenue cannot drop `bayan`: agnostik's sidecar requires it. anuenue tracks binary size and does not cap it, so it
records the step (its `state.md` § Binary) and ships.

## Also measured: bhava (2026-12-09, cyrius 6.7.18)

bhava (the Cyrius port of the bhava 2.1.0 crate; probe P9, `bhava/scripts/p9_bundles.py`,
`bhava/docs/development/port-parity.md` §14.7; bhava ledger L10 in `bhava/docs/development/bhava-port-plan.md` §10)
meets this issue through math tables as well as bayan's. kimiya 2.0.2 (2026-12-08) moved its correctly rounded tables
from writable arrays into `const` string literals, to take them out of the var area that
[`2026-12-07-dce-keeps-globals-only-dead-fns-use.md`](2026-12-07-dce-keeps-globals-only-dead-fns-use.md) keeps (bhava's
section there has those figures), and six libraries that vendor a renamed copy re-released with them. A library that
leaves the globals issue that way lands in this one.

Measured on x86_64 ELF with `CYRIUS_DCE=1`, for a program whose `main` calls `alloc_init` and `println` and nothing
else:

| Program | String pool (`.rodata`) |
|---|---|
| bhava's stdlib list alone | 1,601 B |
| with bhava's core (its math layer: 114 fns, all dead) | 48,399 B |
| with the seven sibling bundles at their 2026-12-09 tags (6,056 of 6,195 fns dead) | 480,795 B |
| with the seven bundles and bhava's core | 480,795 B |

bhava's core adds 46,798 B to the pool, 46,792 B of it its six tables, though DCE lists every one of its fns as dead.
Of the seven bundles' 480,795 B, 365,473 B comes with the stdlib modules they require, bayan's Unicode tables mostly
(the case above).

**Equal literals are stored once, and a fix has to respect that.** The six bundles that carry the tables declare them
34 times under their own names (`_JNT_KM_CR_EXP_T`, `_BDH_CR_EXP_T`, `_JVN_KM_CR_EXP_T`, …), and bhava's core declares
six more. They are 8 distinct byte strings (53,152 B), and each occurs exactly once in the binary, whatever the
spelling of its escapes: a 4,096-byte literal written as `\xNN` escapes and the same bytes written as plain characters
are one copy, read by a live fn through one name and by a dead fn through the other. So a literal is dead only when
every reader of every declaration with its bytes is dead. In the seven bundles' program, 71 fns read the 34
declarations. All are dead but jivanu's five exp readers (`_jvn_km_cr_exp` among them), which stay live through `&f`
roots in dead fns
([`2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md`](2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md)).
So the two exp tables (16,768 B) must stay although the other five bundles' readers of them are dead, while the other
six tables (36,384 B) have no live reader in any bundle. A fix that judged each declaration by its own readers alone
would drop jantu's `_JNT_KM_CR_EXP_T`, and with it the bytes jivanu's live code reads.
