# Cyrius Development Roadmap — v6.7.x (active minor)

**Scope** — the **active minor only** (v6.7.x, the LANGUAGE minor): what is left of its release sequence, the spec
of each remaining feature, the Break 2 candidates, the folded-stdlib follow-ups and the unscheduled 6.x backlog.
Shipped work does not stay here: each release's record, with the user's decisions, is its
[CHANGELOG.md](../../CHANGELOG.md) entry (traits: [ADR-007](../adr/007-traits.md)); one line per release is in
[completed-phases.md](completed-phases.md). The minors after this one are in [roadmap_6.md](roadmap_6.md), the
unpinned watching list is [roadmap-future.md](roadmap-future.md), volatile state is [state.md](state.md).

> ⛔ **Consumer work is never tracked here** (CLAUDE.md, top rule — user, 2026-10-08). This file holds the language,
> its toolchain and the folded stdlibs (what `lib/` vendors). A consumer's follow-ups live in that consumer's own
> roadmap — the last ones were moved out on 2026-10-08 — and a consumer meets a cyrius change at its own pin bump,
> through the CHANGELOG and [ecosystem-migration.md](ecosystem-migration.md). agnos is a consumer.

## Where we are

**Current head: v6.7.22** (2026-12-19) — repair release 4: the two proposals (integer-vector bitwise, shift and byte-lookup operations; inline fixed-size array fields), 30 issues, the stdlib pass P2b – P5 and the test-suite pass C (driver) – F, the six finds the user decided (f1 – f6), PDF split out of bayan (D5), the refold (yukti 2.5.1, mabda 4.5.4, vani 1.3.2, ganita 1.5.1, bayan 1.11.6, patra 1.17.3, sigil 3.14.8); 20 lanes over three waves; CYRIUS-2026-0058 – 0060 · cycc **2,281,552 B** · `cycc-native-aarch64` **2,600,560 B** · **872** `.tcyr`, **526** in `crossos/` · **110** `lib/*.cyr` · **699** shell gates under `tests/gates/<bucket>/` · api-surface **6,863** · **28** open issues (19 placed at 6.7.23) · **1** open proposal · next ledger id **CYRIUS-2026-0061**

> Every figure above is DERIVED (2026-10-08), never carried. `version-bump.sh` rewrites only the stamp's version and
> the `(…)` after it — re-derive the rest at each release (`find tests/gates -name '*.sh' | wc -l`, …). Keep the stamp
> at the start of its line with no nested parentheses in its parenthetical, or
> `tests/gates/toolchain/version_bump_doc_anchors.sh` goes red.

v6.6.x closed at 6.6.20. 6.7.0–6.7.6 shipped (2026-10-07 → 2026-10-08): [completed-phases.md](completed-phases.md)
§ *v6.7.x*.

## The v6.7.x operating rule (user, 2026-10-07)

1. **Language only between the breaks.** A feature release carries language features and nothing else. What it finds
   is FILED as an issue (`docs/development/issues/`), with a repro, the same turn; it is fixed in the release only when the feature cannot
   ship around it (a prerequisite bug) — **or when repairing it is faster than writing the issue: then it is repaired
   where it was found** (user, 2026-10-09), its own commit with its regression row; a quick fix that changes what
   compiles is still asked first. The repair releases are re-balanced at each one's open against what was filed since. A P0 security finding is reported the turn it is found — whether it interrupts
   the arc is the user's call.
2. **Catch-up breaks clear the backlog.** Break 1 was 6.7.6. **6.7.9 is a repair batch before the next feature** (user,
   2026-10-11): two lanes — the quick fixes and the critical / high issues — to take weight off the queue; B7 + P5-B
   moved to 6.7.10 and every later release shifted one. Break 2 is 6.7.11 – 6.7.16 (user, 2026-10-09; the fourth
   repair release added at the 6.7.12 open, user 2026-10-15; the fifth at the 6.7.13 integration, user 2026-10-16; the
   sixth at the 6.7.15 wave-1 integration, user 2026-10-18 — what 6.7.15 files): the open queue repaired to 0 bugs, so
   fuller audits can follow. 6.7.18 is the full security audit + the refactor / optimization review (user, 2026-10-09;
   renumbered 2026-10-15, 2026-10-16 and 2026-10-18). The closeout's number is OPEN (user, 2026-10-09): what the 6.7.18
   reviews produce ships first, in as
   many releases as it takes, and the closeout follows.
3. **Every language decision is the user's** — asked at the arc's start, recorded with its date, never a lane's
   "default" (CLAUDE.md *Execution integrity*).
4. **Every new syntax ships with** a `tests/tcyr/crossos/` file (it runs on ecb / ach / cass / pi), a guide section and a
   vidya entry.

## Release sequence

| Release | Content |
|---|---|
| 6.7.0 – 6.7.19 | ✅ shipped — A traits · C3 trait-bounded generics · B1 `const` + C1 `const fn` · B2 `bool` · B3 the if-expression · B5 `loop` / `do` + B8 `OP=` on every lvalue · the W2 stdlib wave + Break 1 · B4 tuples + B6 default / named arguments (6.7.7) · checked `dyn` + C2 the bounds-checked mode (6.7.8) · the repair batch (6.7.9) · B7 packed narrow fields + the handle line + P5-B execution coverage (6.7.10) · Break 2 repair 1: multi-value receives, call arguments, struct copies and operators, generics + the frontend, cybs, the tools (6.7.11) · Break 2 repair 2: the platform release (6.7.12) · repair 3: struct values (6.7.13) · repair 4: generics, the frontend, infra (6.7.14) · repair 5: what 6.7.14 filed (6.7.15) · repair 6: what 6.7.15 filed and what 6.7.16's own waves found (6.7.16) · the cleanup: every remaining placed issue, the fold wave bayan / sandhi / sankoch (6.7.17) · the full security audit + the refactor / optimization review: the audit's findings fixed, the largest files in folders, the network parsers through slices and fuzzed (6.7.18) · repair release 1 after the audit: string literals joined by `+`, `memmove`, 25 issues, the twelve-fold refold (6.7.19) |
| 6.7.20 – 6.7.22 | repair releases 2 – 4: each picks two proposals and repairs 25 – 30 issues (the user, 2026-12-11) — all three ✅ shipped |
| 6.7.23 | repair release 5: the data-carrying enum variants proposal and the issues no release held (the user, 2026-12-18) — next |
| closeout | **after 6.7.23** (number open): the closeout checklist ([cycle-discipline.md](cycle-discipline.md)) — the checklist, not an audit campaign |

**Break 2 is 6.7.11 – 6.7.16** (user, 2026-10-09; 6.7.14 added 2026-10-15, 6.7.15 added 2026-10-16, 6.7.16 added 2026-10-18): repair the open queue to 0, so fuller audits can follow. Each repair
release runs its lanes in waves, at most two `src/` lanes at a time. Each lane owns its files, and a cross-lane hunk
travels as a named hand-off patch. The binary is rebuilt once on the merged tree. There is one review round, and the
decisions are asked in one round at the open. The `2026-10-09-*` links resolve when 6.7.7 merges; they are on the
lanes until then.

**Why this order.** dyn and B7 both own `parse/types.cyr` and `parse/decl.cyr`'s field arms, so they never share a
release; C2 pairs cleanly with either. dyn goes first for two reasons. It builds directly on B4's anonymous-struct
interning and B6's argument marshaller. And its cx pair emitters must exist before B7 moves `f32 × 4` / `u8 × 16`
structs into cx's 16-byte class. P5-B is split to 6.7.10 now, at planning, because 6.7.8's two `src/` lanes are
taken; it reuses C2's flag plumbing. A third feature release is needed only if an open picks one of these:
- dyn as a generic type argument (5c);
- one of C2's heavy options: branch coverage, `*T` checked against poison headers, or raw `&a + e` checks;
- typed fn pointers too big for the dyn lane;
- u128 carriage inside 6.7.x. That needs the aarch64 register fix (6.7.7), so it would come after the repairs.

## Spec — the remaining features

Every feature of the v6.7.x plan has shipped (its spec and the user's decisions are in its CHANGELOG entry): traits,
C3 bounds, `const` / `const fn`, `bool`, the if-expression, `loop` / `do`, `OP=` on every lvalue, B4 tuples and B6
default / named arguments (6.7.7), checked `dyn` and the C2 bounds-checked mode (6.7.8), B7 packed narrow fields with
the handle line and size-independent struct copies, and P5-B execution coverage (6.7.10). What remains is repair
(6.7.11 – 6.7.16), the audit and review (6.7.18) and the closeout.

⚠ Every new keyword is a new reserved word (`IS_KEYWORD_TOK`).

## The releases after 6.7.8 (placed 2026-10-09; shifted one 2026-10-11)

Sized from every open issue and the three remaining features (the 6.7.x release-plan workflow, 2026-10-09). Every issue's `**Placement:**` line names its release; the open shapes of each feature are decided at its open.

6.7.17 — the cleanup — ✅ shipped: its record (the 22 issues, the decisions D1–D111, the fold wave) is CHANGELOG [6.7.17], one line in [completed-phases.md](completed-phases.md); the issues are in [issues/archived/](issues/archived/).

6.7.18 — the full security audit + the refactor / optimization review — ✅ shipped: its record (the audit's 28 findings and CYRIUS-2026-0038 – 0050, the decisions D1 / D2 and the audit's four, the sixteen lanes, the folds sigil 3.13.15, sandhi 1.13.7, bayan 1.11.1) is CHANGELOG [6.7.18], one line in [completed-phases.md](completed-phases.md); the audit is [docs/audit/2026-10-22-security-audit.md](../audit/2026-10-22-security-audit.md); its issue is in [issues/archived/](issues/archived/). D2's standing rule stays: `src/`, `cbt/` and `programs/` are internal, free to move; `lib/` paths are the stdlib's public contract — reorganizing `lib/` keeps every old path working (a one-line include of the new home) and is the user's call per module.

6.7.19 — repair release 1 after the audit — ✅ shipped: its record (the decisions D1 – D9 and the agent defaults a1 – a13, the eight wave-1 lanes and the refold, the four integration waves, CYRIUS-2026-0051 – 0054, the twelve folds) is CHANGELOG [6.7.19], one line in [completed-phases.md](completed-phases.md); its resolved issues are in [issues/archived/](issues/archived/).

### 6.7.20 – 6.7.23 — repair releases 2 – 5, then the closeout (number open)

The user, 2026-12-11: ".20-.22 will do the same thing, pickup two proposed items and repair 25-30 issues" — each release picks two proposals from [proposals/](proposals/) and repairs 25 – 30 issues from the open queue, fixing what
its lanes meet and filing at most five finds for a later one (the user, 2026-12-12: "gain ground on the open issues do
no more than 5 new issues if needed, repair encountered issues as additional waves").

**6.7.20** ✅ shipped 2026-12-13 ([CHANGELOG [6.7.20]](../../CHANGELOG.md); decisions D1 – D18, agent defaults a1 – a17): the proposals
[`#deprecated` on a `var` / `const`](proposals/archived/2026-11-09-deprecated-constants.md) and
[`path_which`](proposals/archived/2026-11-06-path-which.md); 36 issues resolved: the 30 placed at the open (the 7 6.7.19 placed plus 23 picked), the zero-initialised-globals
issue (the full wave 2, D18) and the five filed at the wave-1 integration, all archived in [issues/archived/](issues/archived/);
the refold of sakshi 2.7.1, sigil 3.14.6, patra 1.17.2, sandhi 1.14.9, niyama 1.2.2, yantra 1.3.1 and bayan 1.11.4; and
the refactor / optimization pass over `src/` and `cbt/` the user asked for, built from
the slot-open scouts' verified candidates (x86 compare-and-branch fusion, constant operands, the callee-saved saves,
the `jmp +0` placeholders; lexer / preprocessor speed; the PE, Mach-O and cx consolidations; the CLI's consolidations).

**6.7.21** ✅ shipped 2026-12-15 ([CHANGELOG [6.7.21]](../../CHANGELOG.md); decisions D1 – D8, agent defaults
a1 – a44): the proposals [the stdlib binary heap](proposals/archived/2026-12-02-stdlib-binary-heap.md)
(`lib/heap.cyr`, with a stable sort in `lib/sort.cyr`) and
[exact `f64_fmod` / `f64_rem_euclid`](proposals/archived/2026-12-02-exact-f64-fmod-and-rem-euclid.md); 30 issues
resolved: the 10 placed before the open (six the stdlib pass absorbed, the four filed at the 6.7.20 close) and 20
picked at the open (a1), all archived in [issues/archived/](issues/archived/); the stdlib pass P0 – P2a and the
test-suite pass A – C (C's mutation driver stays at 6.7.22), ✅ in the tables below; the user's three language
decisions: a struct value refused as a variant payload (D6), `offsetof(T, f)` (D7) and `T = f32` bound by an f32
argument (D8); and the refold of bayan 1.11.5, sigil 3.14.7, sandhi 1.14.10 and sankoch 2.10.2 (all four tagged 2026-12-15:
sandhi and sankoch on their 6.7.18 pin, bayan and sigil after this release; 6.7.20's bayan 1.11.4 re-cut at `2cd5a94`). 34 lanes over nine waves; no new issue filed (the cap of five unspent): every later find was repaired in a
further wave.

**6.7.22** ✅ shipped 2026-12-19 ([CHANGELOG [6.7.22]](../../CHANGELOG.md); decisions D1 – D6, a12 – a15 and f1 – f8 the
user's, the other a-numbers agent defaults): the proposals
[integer-vector bitwise, shift and byte-lookup operations](proposals/archived/2026-11-09-integer-vector-bitwise-shift-and-byte-shuffle.md) and
[inline fixed-size array fields](proposals/archived/2026-12-02-inline-fixed-array-struct-fields.md); 30 issues
resolved, all archived in [issues/archived/](issues/archived/); the stdlib pass P2b – P5 and the test-suite pass C (driver)
– F, ✅ in the tables below; PDF out of bayan's full bundle (`lib/bayan-pdf.cyr`, D5); and the refold of yukti 2.5.1, mabda
4.5.4, vani 1.3.2, ganita 1.5.1, bayan 1.11.6, patra 1.17.3 and sigil 3.14.8. 20 lanes over three waves; three issues filed
for 6.7.23's decision round; CYRIUS-2026-0058 – 0060 spent. Still open from its list: agnos's `boot_kernel` #116 peer
(waits for agnos's 1.57.20 tag) and the globals / constants / enum members / short calls half of the `mod` issue.

**6.7.23** — repair release 5 (the user, 2026-12-18: "lets add 6.7.23 as repair release 5 for the remaining unplaced
issues, before the closeout"). It takes one proposal, the 14 issues no release held, and whatever 6.7.22 files (at most
five):

- **The proposal:** [data-carrying enum variants](proposals/2026-12-02-data-carrying-enum-variants.md), stages 1 and 2
  (the user, 2026-12-18: "Yes, include it"). Stage 2, its derives, is the tagged-variant half of the JSON-shapes issue
  below, so the two are built once, together. Stage 3's items stay later.
- **Floats:** [the f32 decimal parse](issues/2026-11-12-no-f32-decimal-parse.md) ·
  [f32 returns, f32 constants and f16](issues/2026-11-15-f32-returns-consts-and-f16.md) (its constants need that parse) ·
  [the undiagnosed f32 mixes](issues/2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.md) ·
  [a scalar fma](issues/2026-11-15-no-scalar-fma.md) ·
  [the fixed-precision float text](issues/2026-12-03-fmt-float-buf-is-not-rusts-fixed-precision.md).
- **The derives:** [`#derive(Debug)` and the shortest float digits](issues/2026-11-13-derive-debug-and-shortest-float-digits.md)
  (its printer shares a bignum with the fixed-precision one) ·
  [the JSON array and tagged-variant shapes](issues/2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md) ·
  [the writer-only `Serialize`](issues/2026-12-11-derive-serialize-writer-only.md).
- **Performance:** [`#inline`'s limits](issues/2026-11-11-inline-refuses-small-numeric-helpers.md) ·
  [struct values and f64v4 lanes](issues/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md) ·
  [the derived accessors' cost](issues/2026-11-16-derived-accessor-costs-more-than-load-store.md).
- **Stdlib:** [local time](issues/2026-11-03-chrono-has-no-local-time.md) ·
  [Unicode lowercase, properties and the UTF-8 decoder](issues/2026-12-09-unicode-has-no-full-lowercase-properties-or-utf8-decoder.md).
- **sigil, in its own repo:** [runtime logging](issues/2026-10-12-sigil-has-no-runtime-logging.md), released and refolded.
- **Carried over from 6.7.22:** agnos's [`boot_kernel` #116 peer](issues/2026-12-11-agnos-sys-boot-kernel-116-peer.md) (agnos's
  1.57.20 is tagged) · [what else a `mod` covers](issues/2026-11-11-mod-scope-runs-past-the-included-file.md) (globals,
  constants, enum members, a module's own short calls; D3 took the functions).
- **Filed by 6.7.22 (three of its five):**
  [`for x in` over a struct, a slice or a scalar](issues/2026-12-18-for-in-over-a-struct-slice-or-scalar-compiles-and-crashes.md) ·
  [an `[embed]` key equal to a leaf's `const` or type](issues/2026-12-18-embed-key-equal-to-a-leafs-const-or-type-name-builds.md) ·
  [a repeat over a group that can match empty](issues/2026-12-18-regex-unbounded-repeat-over-an-empty-match-differs-from-pcre2.md).

Its one decision round was answered 2026-12-19 (D1 – D33, "Take all picks"); each answer is on its issue. D33 moves two parts of
the struct-values issue to 6.8.0: [inlined struct returns and float locals in registers](issues/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md).

**The stdlib pass and the test-suite pass, before the closeout** (the user, 2026-12-12: "where the stdlib and
test-suite passes go on the roadmap - before closeout of 6.7.x"). Each phase runs as lanes beside its release's two
proposals and 25 – 30 issues; the issues a phase absorbs count toward that release's 25 – 30, and their Placement lines
name the phase. Measured at the 6.7.20 open (the inventories in `~/.cache/c6/6720_inv_stdlib.json` /
`6720_inv_tests.json`, read-only, at `f38764d7b`).

*Stdlib pass* — refactor and optimize the non-folded stdlib (95 `lib/*.cyr` + 7 `lib/unicode/*.cyr`; the 12 folds are
their own repos) so it does not slow programs or the build. Every phase keeps results identical on the differential
corpus, `docs/api-surface.snapshot` changed only by the absorbed issues' asked APIs (P2a: those plus `fl_allocator`, the
freeing Allocator its acceptance names) and the removed-symbol census at 0; timings are interleaved A/B, min of ≥ 5,
load stated.

| Phase | Release | Scope | Acceptance | Absorbs |
|---|---|---|---|---|
| P0 baseline + bench repair | ✅ 6.7.21 | `bench_hashmap` (stable keys, a miss fails); rows for the unbenched hot paths (string, str, fmt, hashmap_fast, io, fs, regex, unicode, chrono, getenv, sha1); deterministic counters (`alloc_used`, include-alone compile ms and bytes) | every row exits 0; hashmap rows spread ≤ 10 % over 5 runs; the baseline table in the CHANGELOG; no `lib/` diff | — |
| P1 string core + str builder | ✅ 6.7.21 | `lib/string.cyr` compare / scan word-at-a-time (aligned loads only on aarch64); `lib/str.cyr` whole; `regex.cyr`'s `str_replace(_all)` | memeq_64 ≥ 3×, streq ≥ 1.5×, memchr_64 ≥ 2×, str contains ≥ 1.5×; `str_replace_all` terminates (new contains old, empty old) in O(n) heap; a 1 MB builder ≤ 2.1× its result, `str_join` ≤ 1.1× | the strlen layout cost; the str builder's outgrown buffer |
| P2a growth paths | ✅ 6.7.21 | vec, hashmap rehash / constructors, `sock_bind`, normalize's step buffers, alloc / freelist failure injection | 100k pushes ≤ 1.1× live heap; outgrown buffers freed through a freeing Allocator; `sock_bind` delta 0; the forks that include vec / alloc self-host (ecb, ach, pi, cxvm), `cycc-native-aarch64` in lockstep | vec's outgrown buffer; the two-block constructors; fl / vec failure injection; `sock_bind` |
| P2b allocator + thread lifetimes | ✅ 6.7.22 | freelist, `arena_free`, thread / thread_local / thread_macos | a 64 KB block re-allocated maps once; 10k thread start / join keeps the heap flat; the poison corpus green; crossos on all four hosts | freelist over 4K; the quarantined refill; `arena_free`; thread handles / TLS / channels; the macOS detached thread |
| P3 print + walk syscalls | ✅ 6.7.22 | the print helpers (one write on the short path); the fs lister / walker (`audit_walk`'s folded in, every name kept); chrono + the syscalls leaf | stdout / stderr byte-identical (golden rows); walking tests/ issues no stat / readlink; every walk returns the parent's list on all four hosts | the coarse epoch clock; the monotonic clock |
| P4 algorithmic hot spots | ✅ 6.7.22 (the Unicode bound holds for ASCII and Latin-1 text; `fmt/int_small` is 1.2x, `int_large` 2.4x) | the regex engine (one pass, no module globals, the code-point mode); unicode normalize / casefold; keccak; `fmt_int_buf` | `a*b` over 4 KB from 10.6 s to < 10 ms and linear; NFC / NFKC on 64 KB ≤ 5 ms and ≤ 2× heap; keccak ≥ 1.5×; fmt int ≥ 1.3×; outputs identical | bote's quadratic regex; keccak's rho-pi division |
| P5 include weight | ✅ 6.7.22 (D2: the ws includes stay; this repo's `[deps]` stdlib is lighter) | `ws.cyr` / `ws_server.cyr`'s fold includes; this repo's `[deps]` stdlib | `include "lib/ws.cyr"` ~69 ms / 132 KB (today 401 ms / 1.0 MB); ws_server < 150 ms; ws tests identical | — |
| P6 after-bench + consolidations | the closeout | every P0 row re-run; one agnos-or-other fatal-exit helper; hashmap_fast's FNV twin | no row slower than its baseline beyond its spread; the figures in the closeout's CHANGELOG | — |

*Test-suite pass* — coverage and tests that are demonstrably correct (745 `.tcyr`, 607 gates, 17 fuzz, 19 bench at the
open). None of it changes what compiles or what a program does.

| Phase | Release | Scope | Acceptance |
|---|---|---|---|
| A. A skip is a SKIP | ✅ 6.7.21 | `assert_skip` in `lib/assert.cyr`; every `.tcyr` grader in one bite (`cyrius test`, programs/checks, ci.yml, the cross-OS runner, the cass leg's inline cmd line (scripts/cross-os-selfhost.sh)); the 72 tautological sites in 49 files (75 with the two self-comparisons and the init template the ratchet met); `CORPUS_FLOOR` (503) raised to the count | a ratchet gate at 0 tautological sites; the four-host union shows every `.tcyr` with ≥ 1 real assertion; a mutant reader that drops the skip field goes red |
| B. No gate passes on a do-nothing compiler | ✅ 6.7.21 | the 10 vacuous gates; a stub-compiler sweep gate | 0 gates green under either stub outside a reasoned allowlist; the sweep's own mutant goes red |
| C. Kill the surviving mutants | ✅ 6.7.21 (rows); ✅ 6.7.22 (driver) | rows for the 7 survivors (overflow, slice, str); a mutation driver written in cyrius and a score-floor gate (slice, overflow, str, the network parsers' bounds) | 13 / 13 sample mutants killed, each by a named row; a new survivor is RED |
| D. Every gate's mutation proof re-runs | ✅ 6.7.22 (read as: no gate without a proof, a7; 503 prose ledgers left under the ratchet) | the 150 gates that ignore `$CYCC`; the 118 with no proof | `CYCC_CEIL` = 0; 0 gates without a re-runnable mutant; the prose-only ledger count recorded and ratcheted |
| E. Coverage you can gate on | ✅ 6.7.22 (a deleted test is red when it alone entered a fn; the per-host twins are named, not measured) | `cyrius coverage --exec` per-host twins; a compiler-coverage mode; per-module floors | the floor gate goes red when a test is deleted; core `lib/` ≥ 84.3 % executed (ratchet); the never-entered `src/` list feeds the closeout's dead-code pass |
| F. Cleanup and speed | ✅ 6.7.22 (no check.sh wall-time A/B was taken) | gate-harness duplication, corpus re-walks, the fuzz and bench corpora | check.sh wall time A/B recorded; every bench fails on a wrong result; the fuzz / bench floors re-derived |

The 456 prose mutation ledgers convert under the ratchet as each gate is next touched, and line / branch coverage
follows E ([roadmap_6.md](roadmap_6.md)). Then the closeout:


The [cycle-discipline.md](cycle-discipline.md) checklist, ticked into its ledger:
- **Mechanical:** `release-gate.sh` (record check.sh's count) and the bench.
- **Judgment:** heap map (the retired IR bands), the dead-code floor, the 2–3 consolidations the minor earned, code
  review, cleanup.
- **Compliance:** the security re-scan (the full audit ran in 6.7.18); folds byte-identical to their tags (yantra,
  bayan); `verify-store.sh`.
- **Docs:** CHANGELOG / roadmap / state; vidya (tuples, defaults, `dyn`, the bounds mode, packed fields, coverage);
  the cyrius-agent skills in `cyrius-plugins` where a rule they state changed (`writing-cyrius`'s "rules that bite",
  `cyrius-language-dev`'s loop); the backlog re-triaged to 0 open.

### Proposals — later in the 6.7.x line (the user, 2026-10-15: "keep proposals for later in 6.7.x line")

After Break 2 and the 6.7.18 audit; their release is set when the review follow-ups are:
[adjacent string-literal concatenation](proposals/archived/2026-10-13-adjacent-string-literal-concatenation.md) (✅ 6.7.19, spelled with `+`) ·
[`memmove`](proposals/archived/2026-10-14-memmove.md) (✅ 6.7.19) ·
[`path_which`](proposals/archived/2026-11-06-path-which.md) (✅ 6.7.20).

### Placed arcs — open by design (moved out of the bug queue)

- [Native TLS capability limits](issues/2026-10-08-native-tls-capability-limits.md):
  - items 1–5 go to [roadmap_6](roadmap_6.md), a capability arc on top of 6.7.12's conformance bite and its 6.7.14 residue;
  - item 6 goes to [roadmap-future](roadmap-future.md), pending constant-time X448 / P-521 in sigil's source.
- [Constant `if` arms](issues/2026-10-08-constant-if-arms-not-folded.md) → roadmap_6, beside the DCE compaction arc.
- [The public-constants `const` migration](issues/2026-10-08-lib-public-constants-const-migration.md) → roadmap_6:
  a stdlib arc that changes what compiles, with sandhi's patch planned at its open.
- [Build profiles and `[build] target`](issues/2026-10-08-manifest-build-profiles-and-target-unread.md) →
  roadmap-future: a CLI feature with two forks.
- [Poison guard pages](issues/2026-10-08-poison-guard-pages-unbuilt.md) → roadmap-future: P6's unbuilt step, which
  needs a PE `VirtualProtect` reroute.
- u128 carriage → roadmap_6, after 6.7.7's register fix. The file itself closes in 6.7.14.
- [TypeScript language support](issues/2026-10-19-typescript-support-measured-against-one-projects-files.md) — its own
  arc AFTER the 6.7.18 audit (the user, 2026-10-19), sized at its open: an in-tree conformance corpus organized by the
  language with byte-checked JS emit as the gate, a supported / refused matrix, the gaps fixed; it replaces the
  secureyeoman corpus measure, which leaves the gate in 6.7.16.

## Folded-stdlib follow-ups (cyrius's own work)

The twelve folds — sakshi, sigil, bayan, sandhi, ganita, niyama, mabda, vani, yantra, yukti, patra, sankoch — are the
language's own stdlib. A fix lands in the fold's SOURCE repo and is released there, then re-vendored byte-identical
(`cmp` against the tag's `dist/`) with its `docs/ecosystem.md` row updated. Each fold's own roadmap holds its longer
list (W2 left there: public `const` / `bool` sweeps in each repo's own minor, traits for hand-rolled dispatch after
checked `dyn`, sigil 3.14.0's cbank retirement, …; sandhi's libssl session-resumption test). Filed here:

- [`#derive(Serialize)` does not support a `: cstring` field — it is taken for a nested struct (asked by sigil)](issues/archived/2026-10-08-derive-serialize-cstring-fields.md)
- [`lib/math.cyr` has no public length-bounded `f64_parse` — the correctly rounded core is internal (`_f64_parse_n`)](issues/archived/2026-10-08-f64-parse-no-public-length-bounded-form.md)
- [cyrius's own `lib/` still spells its public constants as `var` — the public-constants-are-`const` migration (asked by the folds' W2 sweeps)](issues/2026-10-08-lib-public-constants-const-migration.md)
- [No stdlib `ppoll` wrapper, and the agnos peer lacks `sys_ioctl` / `sys_fstatat` stubs (asked by yukti)](issues/archived/2026-10-08-no-ppoll-wrapper-and-agnos-ioctl-fstatat-stubs.md)
- [No `sock_set_nodelay`, and Windows `sys_setsockopt` is a -38 stub although net.cyr reaches ws2_32 setsockopt — `TCP_NODELAY` is never set on PE (asked by yantra)](issues/archived/2026-10-08-sock-set-nodelay-windows-route.md)
- [`xflock` has no Windows route (`LockFileEx` not wired) — patra's crash recovery never runs on Windows (asked by patra)](issues/archived/2026-10-08-xflock-windows-lockfileex-not-wired.md)
- [yantra: nine test files include `src/web.cyr` / `src/mobile.cyr` without `src/security.cyr` (undefined-function warnings)](issues/archived/2026-10-08-yantra-tests-miss-security-include.md)
- [sigil has no runtime logging: none of its `src/` files calls sakshi](issues/2026-10-12-sigil-has-no-runtime-logging.md) — 6.7.23 (the user, 2026-12-18)
- **Adoptions 6.7.9 opened** — prepared 2026-10-11 as fold patches pinned to cyrius 6.7.9, refolded in 6.7.10
  (CHANGELOG [6.7.10], with the sakshi and sigil fixes): yukti → `sys_ppoll`; bayan → `f64_parse_n`; yantra → `sock_set_nodelay`.
- **Constraints on any fold release**: never change the fold API cyrius's own `lib/` calls (sigil's 73 fns, 8 of them
  private `_x509_*` / `_ecdsa_*` used by `tls_native_hs12` / `hs13` / `tls.cyr`; sakshi's 6 in `log.cyr`; bayan
  `base64_encode` in `ws` / `ws_server`; sandhi `sandhi_server_find_header` in `ws_server`). cyrius must not make the
  stdlib internals the folds use `private` (bayan `_sb_grow_a` / `_sb_die`; niyama `_uc_decode_utf8` /
  `_uc_canonical_reorder` / `_uc_emit_utf8`; ganita `_f64_rem_pio2`). A `const` beside a same-name `var` is a
  hard error (sandhi `HTTP_OK` / `HTTP_NOT_FOUND` against `lib/http.cyr` is why sandhi's public consts wait). Adopting
  6.7.x syntax raises a fold's minimum toolchain. yukti pulls sakshi and patra as git tags, so it releases after them.
  yantra's `dist/` is untracked: its refold is `cyrius distlib` at the tag.

## The backlog — `docs/development/issues/`

The backlog is [`issues/`](issues/) (user, 2026-10-08: "issues that are backlogged should have issue/ filed, not sit
in the roadmap"): one file per item, each with a repro and a `**Placement:**` line. This file carries placements and
links only. Only the user promotes an unplaced item into a release. **73** files were filed on 2026-10-08 —
the whole former backlog, premise-checked against 6.7.6, plus what the 6.7.7 lanes found — grouped in
[`issues/README.md`](issues/README.md) § *Open queue*. Placed later-minor work (the DCE compaction arc, `net.cyr` §4,
AF_UNIX, the syscall families) is in [roadmap_6.md](roadmap_6.md); unpinned features (DWARF, `tantu`,
auto-vectorization, …) are in [roadmap-future.md](roadmap-future.md).

## 7.x — public-release ONLY

The language book + legal (licensing / public-release prep). **No codegen, runtime or platform work ever lives at
7.x — if it compiles code, it is 6.x.**

## Open questions — standing defaults, not a queue

Each item carries its default and work starts under it; a genuine fork is asked in one line, that turn — never parked
here as "owed".

1. **The self_compile budget and the growth-tax audit — the later performance track owns both** (user, 2026-07-29;
   the audit is likely dropped, decided at that track's opening review). Input: **1,175 ms · 1,806,240 B at 6.7.6**
   (923 ms · 1,586,184 B at 6.6.19; the old ≤ 700 ms / ≤ 1.20 MB pair is exceeded on both halves — an input to
   re-decide, not a missed target). Record the outcome here.

## Standing notes — traps this minor must not re-learn

- **A batched release** runs strictly sequentially; parallelism is only INSIDE one, in git-worktree lanes where each
  file has one owning lane and every cross-lane hunk travels as a named hand-off patch to a named merge step. At most
  two `src/` lanes, one of which commits `build/cycc`; the binary is rebuilt once on the merged tree (fixpoint +
  seed-derive), `build/cycc-native-aarch64` once with `cyrius pulsar`. Ratchets and censuses (`CORPUS_FLOOR`,
  `CYCC_CEIL`, the alloc census, the cross-compile allowlist, the self-sufficiency floors) are integration steps.
  **A per-lane green is not a merged green.**
- **A ledger id (`CYRIUS-YYYY-NNNN`) is spent in the commit that records it, and only for an actual security
  vulnerability** (attacker and boundary named). That commit moves the ledger
  (`docs/audit/2026-10-08-security-ledger.md`) and state.md's next-id.
- **Text handed into a cyrius string literal obeys the 6.6.11 lexer**: a driver `_gate("…")` description carrying a
  bare `"` or an unknown escape (`\<LF>`, `\q`) stops `programs/checks` compiling.
- **A fold's CI runs isolated, never by hand-extracted steps**: a clean `git archive` copy with `path` deps commented
  out, a throwaway `CYRIUS_HOME` (a copy of the pinned slot, an EMPTY dep cache) and a throwaway `HOME`, with GitHub's
  shell semantics (`bash -e` unless the workflow says `shell: bash`).
- **The `PARSE_RETURN` tail path has skipped a call-site obligation five times** (v6.3.36, v6.4.53, v6.5.1, v6.5.2,
  and `defer` at 6.6.7). The diverts are one predicate now (`_tc_must_divert`, parse/fn.cyr), so a new obligation is a
  new line THERE; grep the tail path for the SHAPE of any new `PARSE_FNCALL`-resident transformation.
  `EDEFER_SAVE` / `EDEFER_RESTORE` must preserve every return register of every return convention (x86: rax, rdx, r8,
  xmm0, xmm1; aarch64: x0–x3, q0, q1; cx: r0–r5) — a new return class that adds a register adds it there.
- **A filing's target list is a report about what the reporter builds, not about the bug.** Reproduce on every host
  that shares the path before scoping the fix (the v6.6.1 DCE issue said "PE only" while x86 Mach-O crashed on ach).
- **An all-identical codegen differential is evidence of a corpus blind spot**, not that a fix is inert: when a fix
  measures 0 diffs, add the shape to the corpus in the same release.
- **A "found by ports" test beats the gate that says the code compiles**: whenever a slot adds a platform-facing verb,
  the `tests/tcyr/crossos/` file is the deliverable.
- **A gate fixture in the wrong order is a vacuous gate**, and a fixture that shares the implementation's assumption
  proves nothing: mutation-prove the gate and check the mutation is reachable.
- **The FREED compiler-state scalar holes are a policy, not a work item**: the next new compiler-state scalar goes into
  a hole (`grep -n FREED src/main.cyr`), not a new slot in the band.
- **Re-derive every count in this file at each release** — a number in a roadmap has nothing checking it.
