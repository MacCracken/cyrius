# Cyrius Cycle Discipline — Durable Operating Principles

**Purpose** — Evergreen guidance that applies to every minor cycle,
extracted from accumulated v5.9.x / v5.10.x / v5.11.x feedback. These
principles outlive any single cycle and are referenced from
[roadmap.md](roadmap.md) and [`CLAUDE.md`](../../CLAUDE.md). When a
new principle emerges from a cycle's lessons, it lands here once it's
proven durable across at least one subsequent cycle.

---

## Slot acceptance principle (revised at v5.10.0)

Each slot must close a chapter or open one with measurable forward
motion. No bookkeeping-only slots.

**A standalone ONE-thing slot is justified when**:
- **Big Heavy One Thing** — real refactor / non-trivial fix that
  can't reasonably bundle with adjacent work.
- **High-profile bug fix** — P0/P1 consumer-filed; user-visible
  regression; security item.
- **Tooling that opens a multi-slot arc** — e.g. v5.10.0 profiling
  instrumentation that future optimization slots build on.

**A standalone slot is NOT justified for**:
- *"Updated 1 document to draft what we do next"* — planning rides
  along with implementation, not as its own version bump.
- *"One minor edit to whitespace"* / format-only / lint-satisfying
  nudges — bundle into the next real slot.
- Adjacent micro-fixes sharing the same cascade — bundle per the
  v5.9.38/40/42 lazy-defer feedback.
- Cleanup/refactor that earns measurable improvement only when
  paired with the next optimization — bundle.

## Bottom-to-top priority (v5.10.1 user direction)

When choosing between competing slots, walk the stack bottom → top: baseOS / kernel blockers > stdlib runtime
services > specialized libraries > applications > optimization-only. It orders FILED work and the roadmap; a
consumer's work is never taken up unfiled (CLAUDE.md, top rule — agnos is a consumer).

## Premise-check at slot entry

Pins go stale; empirically test the gap before committing scope. v5.10.45 (struct-byval scope re-cast) and v5.10.49
(PE pin debunked) each saved 1–3 slots of mis-aimed work with a 15-minute re-test, and three consecutive 6.x slots
turned out to be already-shipped work.

## Cross-host smoke wrapper discipline (v5.10.49 lesson)

On cass (Win64), `cmd /c "prog.exe & echo %errorlevel%"` expands `%errorlevel%` at **parse time** and falsely reports
`exit=0`. Use `cmd /v /c "prog.exe & echo exit=!errorlevel!"` (delayed expansion) or a `.bat` that echoes
`exit=%ERRORLEVEL%` (what `programs/checks/platform_win_macho.cyr` does). More cass gotchas: CLAUDE.md *Verification
habits*.

## Cycle-close shape

A minor closes with the closeout checklist below, shipped as the last engineering patch of the minor; then the next
minor opens at `vN.(M+1).0`. A fold that GA'd during the window may follow as a fold-applied patch (vendor
byte-identical, no engineering) — v6.4.85 → v6.4.86 is the clean instance; it is conditional, never padding.
Deviations from this shape are stated at the minor's open, not discovered mid-minor.

## Closeout checklist + ledger

The **runnable** checklist we tick — and **record** — before every `x.Y.0` / `x.0.0`
bump; the operational counterpart to the [Cycle-close shape](#cycle-close-shape) above.
The durable *rationale* for each step lives in [`CLAUDE.md`](../../CLAUDE.md) "Closeout
Pass"; this is the checkbox version + the **per-closeout ledger** so drift is visible
across cycles. Copy the block into a new ledger entry and tick as you go. Ship the
closeout as the last engineering patch of the current minor (e.g. `6.4.NN` before `6.5.0`).

**Mechanical gates (fail-fast) — `sh scripts/release-gate.sh`**

Five steps, a 3b and a 3c, fail-fast, in this order — 3b and 3c start after 3 and are judged after 4 (`--quick` runs
1–3 only, without 3b and 3c, and is NOT release-ready):

- [ ] **1** self-host fixpoint byte-identical (and `build/cycc == cycc(src)`) · **2** seed-derive (`seed→cybs→cycc`) byte-identical
- [ ] **3** check.sh all-green (record N) — the gate checks check.sh's **exit status**, not just its `N passed, 0 failed` line, because the shell gates run *after* the check binary and its summary does not cover them
- [ ] **3b** stub sweep — no gate passes on a compiler that does nothing (`scripts/stub-sweep.sh`, started after 3, judged after 4; skipped by `--quick`): 0 VACUOUS and 0 SKIPPED AFTER A COMPILER CALL under stubs A and B (record caught / compiler-free / excluded)
- [ ] **3c** gate mutants — every defect a gate declares on a `# mutant:` header line still turns its named row red (`programs/dev/mutate.cyr`, beside 3b; alone: `sh scripts/release-gate.sh --gate-mutants`): 0 SURVIVED, 0 WRONG ROW, 0 STALE ANCHOR, 0 NOT MEASURED (record the count)
- [ ] **4** cross-OS on all **five** hosts — **ecb** (macOS-arm64) · **ach** (Intel-Mac x86-macho) · **cass** (Windows PE) · **pi** (aarch64) · **rv** (riscv64, since 6.8.1) — each `SELFHOST_OK` **and** `LIBTEST_OK` on REAL hardware, on the corpus `scripts/cross-os-selfhost.sh` selects for the host: the whole tcyr corpus on every host in its `CO_FULL_HOSTS` (all five since 6.8.2), `tests/tcyr/crossos/` elsewhere; the **rv** leg also installs the riscv64 release archive (since 6.8.4): a failure prints `INSTALL_FAIL: rv`, and there is no `SELFHOST_OK`
- [ ] **5** bench recorded (self_compile ms + cycc B) — non-blocking, but the number goes in the CHANGELOG

`ach` is a **first-class gate host, not a tail** — it was added to this loop at v6.4.59 after
the Intel-Mac toolchain rotted ungated for ~2.5 minors (`scripts/release-gate.sh` step 4 is a flat
`for H in ecb ach cass pi rv`; the legs start beside check.sh and step 4 waits for them,
`CYRIUS_GATE_SERIAL=1` walks them one at a time). Step 4 passes the `tests/tcyr/crossos/`
SUBDIRECTORY (the `vr01_` filename glob it used until v6.5.11 is retired), and
`scripts/cross-os-selfhost.sh` picks the corpus per host: a host in its `CO_FULL_HOSTS` runs the
WHOLE tcyr corpus instead (6.7.12's D8 — ecb, ach and pi from 6.7.12, cass from 6.7.14, when its
full run reached zero, rv from 6.8.2), so today every host runs every `tests/tcyr` file. Each leg **prints its
own coverage** — "corpus: ALL N of M tcyr", or "N of M tcyr selected by subdir" on a host off the
list — so a subset can no longer read as authoritative. `CYRIUS_CROSS_OS_FULL=0` forces the
`crossos/` subset (`=1` the whole corpus on any host). A host joins `CO_FULL_HOSTS` only when its
full run is at zero failures: a known failure there turns every release gate red.

**Judgment passes** (where bugs hide — see CLAUDE.md items 4–8)
- [ ] Heap-map audit · dead-code audit (record floor) · refactor pass · code-review pass · cleanup sweep

**Compliance / external**
- [ ] Security re-scan (full audit every 2–3 minors) · folds: each fold's latest tag equals its `docs/ecosystem.md` row and
      `lib/` is byte-identical to it (consumers are never surveyed — CLAUDE.md top rule)

**Docs (silent-rot prevention)**
- [ ] CHANGELOG / roadmap / `state.md` current · vidya refresh (CLAUDE.md item 11 — language/field_notes/impl/deps + version cross-check)
- [ ] **Backlog re-triage (rot sweep)** — verify open `issues/` + `proposals/` resolved-status against **LIVE code**, not the file's own claim; archive resolved; re-pin deferrals in order (finish-out items soonest, big arcs after the queue is clean). **Enforce: no codegen/runtime in 7.x — every technical item is an `issues/` file placed in the 6.x line** (the backlog IS `issues/` since 2026-10-08; the roadmap carries placements and links only). Delete stale-shipped watching entries (the CHANGELOG is the record). (CLAUDE.md placement rule: nothing codegen at 7.x; the user's one exception, 2026-12-27: a seed rotation, if one is needed, is part of 7.0.0.)

### Closeout ledger (newest first)

One entry per minor/major closeout — gate counts + notable judgment findings + follow-ups
spawned. A ledger, not prose: it makes the rot visible (stale entries, growing dead-code
floor, a re-triage that keeps re-pinning the same item).

<!-- TEMPLATE — copy for each closeout:
### vX.Y.0 closeout — YYYY-MM-DD
- Gates: check.sh NNN · cross-OS ecb/ach/cass/pi/rv green · self_compile NNN ms · cycc NNN B · dead-code floor NN fns
- Judgment / compliance: <findings, or "clean">
- Backlog re-triage: N archived, N re-pinned — <notes>
- Follow-ups spawned: <issues / patches>
-->

### v6.7.x → v6.8.0 closeout — 2026-12-19 (ran 6.7.24)

- **How it ran**: one light pass an item, by one agent, with the gate run once on the commit. No audit campaign.
- **Gates**: GREEN on `7d2b033fe`: check.sh 723 / 723 and the driver 128 / 128, 0 SKIPs · stub sweep 0 VACUOUS · 1,366 gate
  mutants, all killed · ecb / ach / cass / pi `SELFHOST_OK` + `LIBTEST_OK` on 922 of 922 files · self_compile 556 ms · cycc 2,509,040 B
- **The minor in figures** (6.6.20 → 6.7.23, read from the tags): cycc 1,575,984 → 2,509,040 B · `cycc-native-aarch64` 1,325,704 →
  2,815,704 B · `.tcyr` 506 → 922 (`crossos/` 215 → 572) · shell gates 411 → 719 · `lib/*.cyr` 106 → 113 · api-surface 5,827 → 6,919 ·
  24 releases, 4,038 commits · issues archived 452 → 1,341 · open proposals 2 → 0.
- **Heap map**: 114 regions, 0 overlaps (123 at 6.6.20). No cap under pressure: the compiler's build uses 7,204 of 131,072 fns,
  31,507 of 1,048,576 fixups and 162,833 of 2,097,152 bytes of string data.
- **Dead code**: 82 fns / 12,600 B on x86 (52 / 10,597 at 6.6.20); aarch64 158 / 42,500, PE 83 / 12,712, x86 macOS 95 / 15,444, arm64
  macOS 168 / 46,128, cx 160 / 43,771. `dead_code_floor.sh` names each one. Two candidates found by earlier lanes wait for 6.8.0,
  since removing them changes the compiler.
- **Refactor**: one `hash_str` (it was in two maps). The shared fatal exit did not pass the byte-identical rule: lib/vec.cyr is in the
  compiler.
- **Code review, cleanup**: clean; 37 stale issue paths in comments, 20 dead links, one 279 MB core file in the root.
- **Security re-scan**: no finding, no id. Read: `exec_feed`, the CLI's own stderr capture (a file in its private directory), `TZDIR`
  (not read in a privileged process), the TLS refusal log.
- **Folds**: 13 of 13 files equal their tags. `verify-store.sh`: 29 of 45 slots OK; 16 slots of 6.6.x differ from their tag in
  `bin/cybs` alone, the same 16 as before this release. Left to the user (`--restore <v>`).
- **P6 after-bench**: 150 rows against 6.7.21, none slower beyond its spread.
- **Backlog re-triage**: 13 open, 0 of them 6.7.x: 6.8.0 5 · open by design 6 · the seed-rotation minor 2. Nothing codegen is parked at
  7.x.
- **Docs**: vidya at 6.7.23 and its tag; the published skills `writing-cyrius` and `cyrius-language-dev` name the rules 6.7.23 changed
  (cyrius-agent 0.1.1).
- **Follow-ups spawned**: one issue, the three refactors, 6.8.0.

### v6.6.x → v6.7.0 closeout — 2026-10-06 (ran 6.6.20)

> The audit figures below are from the closeout audit at `e696746d` (the 6.6.20 slot open); the merged-tree
> figures are marked as such.

- **How it ran**: one audit of the whole checklist at `e696746d` — 17 passes (heap, dead code, refactor, nine
  code-review lenses over the minor's diffs, cleanup, security, downstream, vidya, backlog) — produced **141
  findings** (6 P0 · 9 P1 · 35 P2 · 65 P3 · 26 cosmetic); every one of the **44 P0–P2 bugs** was then
  re-proven by an independent verifier before any fix started. They were fixed in **28 parallel worktree
  lanes** (14 `src/`, 14 cbt / lib / gates / docs), merged once, and the gate run once on the merged tree
  (user, 2026-10-06: "find ways to parallelize as much of the fixes as possible"). The user promoted three
  backlog items into the release the same day (BACKLOG-01/02/03).
- **Gates** Merged tree: cycc **1,575,984 B** (`.text` 1,394,776) · `cycc-native-aarch64` **1,325,704 B** · self-host fixpoint + seed-derive GREEN · check.sh / cross-OS / self_compile: CHANGELOG [6.6.20] *Gate*. At the slot open: cycc **1,586,184 B** (`.text` 1,405,464) · `cycc-native-aarch64`
  1,323,400 B · **372** shell gates under `tests/gates/` (376 registered, `sh scripts/check.sh --registry | wc -l`, with the 4 `scripts/` gates — three `*-gate.sh` and `differential-smoke.sh`) · **482** `.tcyr` (197
  `crossos/`) · api-surface 5,827 · self_compile 923 ms (the 6.6.19 gate).
- **Heap map** (HEAP-01…12): `heapmap.sh` **102 regions, 0 overlaps** — but it parses `src/main.cyr` only;
  run over the six fork maps the same parser FAILS (the three aarch64 maps 1 overlap each, `main_win` 3,
  x86 Mach-O and cx parse 0 regions). **v6.6.x added no fixed heap offset** (151 distinct `S + 0x…` literals,
  the identical set at 6.5.73) and consumed no FREED hole (18; ~15.7 KB free in the scalar band). It found
  **two silent miscompiles from unbounded writes into fixed regions** — the `#ifdef` nesting stack (HEAP-01)
  and the 64-entry `use` alias table (HEAP-02) — plus the 17th function-like macro dropped silently
  (HEAP-03). Dead bands: the 3 MB codebuf band at 0x41A000 on six forks, `ir_edges`, `pub_flags`. Caps under
  25 % headroom: WPJS 12 % (cycc under IR=3), `jump_src` saturated in one cycc fn, IR nodes at 97 % on a
  16-fold build. Stale heap facts in vidya and ADR-003 refreshed (HEAP-11). Merged tree: `heapmap.sh` **123 regions, 0 overlaps**, and it now FAILS on a fork that carries its own map (HEAP-05…10 closed).
- **Dead code** (DEAD-01…10): floor at the slot open **73 fns / 36,937 B** on x86 (aarch64 cross 149, cx
  151, PE 108, aarch64 native 149, arm64 macOS 153, x86 macOS 138); v6.5.73's 77 / 37,345 B reproduced on
  its own tree. One fn went dead this minor (`_gvar_bytes_named`). Classified: 17 remove, 6 live only in
  another fork (the arm64 Mach-O writer, **15.8 KB dead in every x86-family compiler**), 50 keep (49 stdlib
  + `TS_PEEKLINE`). Every removal measured in scratch first: floor → **50 fns / 10,082 B**, cycc −28,912 B.
  Merged tree: `note: 52 unreachable fns (10597 bytes)`.
- **Refactor + code review**: the dominant shape was **a fix that reached one sibling and not the others**
  — `--syntax-only` in 2 of 7 forks (so `cyrius lint` refuses valid files on pi / ecb / ach, REFACTOR-01),
  `cyrius deps`' own `[deps.NAME]` walker outside 6.6.17's one manifest reader, three environment readers of
  which one still reads 8 KB, three leaf-name rules for one token; and in the code review, the define-body copy overflow bug's bound
  applied to the macro body but not its arguments (LEX-EXPR-01), 6.6.3's continue fix one nesting level
  short (RPF-01), CYRIUS-2026-0028's fix on one of `fmt`'s two paths (RLM-04/05), the 6.6.10 alloc census missing
  `_tn_alloc_a(` (NET-02). Silent miscompiles found: RPF-01 (continue through a `while`), RPF-02 (a `: f64`
  fn's tail call, bare `return;` or fall-off hands back a stale xmm0), RPD-01 (inline replay drops a `*T` pointer step),
  HEAP-01 / HEAP-02, REVBE-01 (DCE compaction on `kernel;` and `CYRIUS_WX=0`). P0 outside the compiler:
  **CBT-01** — a cloned repo's `[package] cyrius` pin was path-traversed into an `execve` (code execution
  on ANY verb).
- **Security re-scan**: `~/.cache/cyrius-6620/audit/security.md` — SEC-01…SEC-09, ids proposed from
  the package-pin path bug. SEC-01 = CBT-01 and SEC-09 = CBTB-02 are in lanes. ⚠ **SEC-02…SEC-08 (two P1: `[build] output`
  reaching a shell / cmd.exe unquoted; `update` / `deps --lock` writing through checkout symlinks) never
  reached `findings.json`** — the security pass's structured result was cut off — so no lane carries them.
  Caught at integration and fixed in five security lanes (SEC-02…SEC-08 → **CYRIUS-2026-0034 … CYRIUS-2026-0035**); the September audit file and CLAUDE.md counters moved together (next free: **103**).
- **Downstream pins** (DOWNSTREAM-01): **clean** — 126 manifests read from git HEAD: 6.6.2 ×56, 6.6.3 ×10,
  6.6.6 ×29, 6.6.9 ×2, 6.6.10 ×3, 6.6.11 ×3, 6.6.12 ×1, 6.6.14 ×8, 6.6.18 ×12 (the folds), 6.6.20 ×1 (cyrius);
  gpumm is not a git repo (working copy 6.6.2). **None below 6.6.2; no working copy differs from its HEAD.**
  All 12 folds pin 6.6.18, their latest tags equal `docs/ecosystem.md`'s rows, and the 11 tracked `dist/`
  bundles `cmp` identical to `lib/` (yantra's `dist/` is gitignored). The 66 repos on 6.6.2 / 6.6.3 are
  consumers — filings only; they bump when they choose to. Every repo named in roadmap.md *Sibling follow-ups*
  exists in `~/Repos`.
- **Vidya** (VIDYA-01…14, lane d-vidya): coverage of the minor's features is good (refreshed at every tag
  6.6.13–6.6.19); the rot is in entries written before the release that changed them — `types.cyml`'s
  structural facts stamped 6.6.1 (14 stale facts), and **nine older claims that now describe false
  behaviour**, each disproved by a compiled probe. Landed: vidya 23 commits + the 6.6.20 entry `closeout_language_changes_v6620`.
- **Backlog re-triage** (BACKLOG-00…14): all **61** *Potential backlog* bullets re-verified against the tree —
  **55 live** (5 with a materially wrong claim, corrected in place), **2 shipped**, **2 partly shipped**, **2
  obsolete**, and **1 removed item that recurred** (the race-gate flake, root-caused). The audit scored a 3rd
  as shipped — the `/tmp/cyrius-<pid>` dirs, "cleaned, 2 left" — and they were back to 49 the same evening; it
  stays a live bullet (see *Met during the closeout*). The v6.7.x candidates
  moved into roadmap_6.md § v6.7.x (two were duplicates there); the DCE arc's spec moved there ahead of the
  rotation; roadmap-future's NFKC row struck as shipped and its cyrlint gates re-pinned (they pointed at a slot
  that had not existed for a month). **0 open issues · 2 open proposals** (both correctly open). Placement
  rule clean: nothing codegen or runtime parked at 7.x.
- **Docs** (CLN-04/06/07/08/09/12): the public figures had **frozen at v6.6.1 for nineteen releases** (README,
  faq, platform-status, size-comparisons, stdlib-modules — re-derived); doc-health marked a v6.3.0 README
  Fresh (re-derived row by row); `handoff.md` was stale again and is **deleted**, archived copies included (a handoff is a `state.md` update, at the user's request);
  CLAUDE.md and the guide still prescribed `vr01_` tests (which opt OUT of the cross-OS leg), and nine code
  comments still named `vr01_` fixtures; 102 comment pointers into `issues/archived/` (44 of them missed by the
  first scan — the short `issues/<f>.md` form and wrapped paths), 9 sibling-repo pointers and 5 deleted-script
  references re-pointed.
- **Met during the closeout, outside the findings**: the 37 qemu core dumps (5.6 GB) in the repo root were
  already gone by the time their lane looked (CLN-14); `/tmp/cyrius-*` went 962 → 2 at the audit and was
  back to **49** by 19:34 the same day (every pid dead, **33** non-empty — a killed `cyrius check`'s
  temporaries). CLN-03 reaps only EMPTY dead-pid dirs under `$TMPDIR`, so these stay: the class is a live
  roadmap.md backlog bullet, not fixed.
- **Follow-ups spawned** 4 issues filed by lanes instead of fixed (state.md *Open queue*); roadmap.md *Potential backlog* → "Found by the 6.6.20 closeout". ⛔ The closeout fanned out to 19 finders and up to four review rounds per lane — ~38 hours; a closeout is one light pass per item..

### v6.5.x → v6.6.0 closeout — 2026-09-06 (ran **v6.5.73**)

- **Gates**: check.sh **240** passed / 0 failed (was 150 at the v6.5.0 closeout — +90 this minor)
  · shell gates on disk **139** (DERIVED) · self-host fixpoint + seed-derive byte-identical ·
  cross-OS ecb/ach/cass/pi `SELFHOST_OK` + crossos `LIBTEST_OK` on REAL hardware ·
  self_compile **~722 ms** · cycc **1,235,272 B** (`.text` 1,079,648) · **dead-code floor 77 fns
  / 37,345 B** — and as of v6.5.72 `CYRIUS_DCE=1` genuinely REMOVES them (1,198,408 B, −36,864).
- **Heap map**: the item this checklist carried BY NAME — reclaim `0x4D9D000 output_buf` — was
  **already done** and the entry was stale. `preprocess_out` spans `0x459D000..0x5D9D000` (24 MiB)
  and 0x4D9D000 sits inside it; `heapmap.sh` parses **102 regions, 0 overlaps, 0 warnings**.
  ⚠ Its warning about lingering references was right: **five stale mentions fixed**, including a
  doubled `— was 0x4D9D000 — was 0x4D9D000`, a brk boundary quoted as `0x00000..0x4D9D000`, and a
  `pfx` scratch address that has been `_output_base` since v6.4.51.
  **A checklist entry is a claim like any other — re-derive it.**
- **Judgment / compliance**: code-review pass clean — no raw x86 encodings in shared frontend
  files, and all three whole-program-registry overflow flags are consulted (the pass declines
  rather than half-repairing). Security: the re-scan cadence had **silently slipped inside
  CLAUDE.md** — it pointed at the 2026-07-27 audit (CYRIUS-2026-0005 … CYRIUS-2026-0006, cycc 6.4.82) for the whole minor
  while `docs/audit/2026-09-03-security-audit.md` (no ledger id: all withdrawn as bugs, cycc 6.5.45) existed. Corrected,
  **and the "next CVE is 39" note with it: it is 43.**
- **Downstream pins**: 125 repos declare a `cyrius` pin; **0 are at ≥ 6.5.60**, 110 sit in
  6.5.0–6.5.59 and 15 below 6.5.0. Recorded as a finding — re-pinning 125 repos is cross-repo
  coordination, not a closeout edit.
- **Vidya**: `types.cyml`'s "Live structural facts" entry read **cycc 6.5.10 / 1,141,792 B** — 62
  releases stale, the exact silent rot this step exists for. Refreshed against derived counts.
- **Backlog re-triage**: **1 open issue + 3 proposals**, down from 5 issues at the start of
  `.70`. Archived this run: `async-fn-arity-7-silent-miscompile`,
  `stiva-stackless-coroutines-interactive-exec`, `derive-accessors-auto-inline`,
  `dce-nop-fill-does-not-eliminate`. All three proposals premise-checked against LIVE code and
  genuinely unshipped (`const fn` and `#embed` have no implementation; the manifest proposal
  shipped only its first slice). Placement rule clean — **nothing codegen/runtime parked in 7.x**.
  The single open issue, `sock-send-result-allocates-per-call`, is **pinned to v6.6.0 by the
  maintainer**, not deferred.
- **Follow-ups spawned**: none. The v6.5.x technical queue is empty.

### v6.4.x → v6.5.0 closeout — 2026-07-27 → 2026-07-28 (ran **v6.4.80 → v6.4.85**, fold tag **v6.4.86**)

- **Gates**: check.sh **150** (was 147 at .72; +`lib_freshness`-era growth, +`_doc_stamp_currency_gate`
  and the `valform_simd_crosstarget` shell gate this cycle) · self-host fixpoint + seed-derive
  byte-identical · cross-OS ecb/ach/cass/pi `SELFHOST_OK` + VR-01 `LIBTEST_OK` on REAL hardware ·
  self_compile **622 ms** · cycc **1,108,368 B** · heap **100 regions, 0 overlaps** · corpus **251
  .tcyr** (verified by a per-file exit-code loop, not check.sh's grep summary) · api-surface **4749**.
  (Figures are the **.82** measurement. The band ran on to .85 at check.sh 150/0 and cycc
  **1,112,464 B**; see the five-release bullet below.)
- **Judgment findings** (all FIXED, not filed — see the feedback rule below):
  fourth `_cfo` rewind occurrence in `EMIT_OP_DISPATCH` (`p * 3 + 1` == 4; `add`/`sub` cleared the
  flag, `mul`/`div` never did) · the include filename-capture overflow bug/the READFILE path-composition overflow bug/the long-HOME overflow bug three unbounded copies reachable from untrusted source
  · the heap map documenting `include_fname` at an address **no code has ever written** (0x190500
  vs the live unbounded 0x190400) so `heapmap.sh` validated a fiction for three minors ·
  `heapmap.sh` blind to **20.02 MB** of live heap (`ir_nodes` 16 MB, `ir_cp` 4 MB) because its size
  regex took a bare integer only, and mis-sizing `fn_param_struct_mask` as **5 bytes** off a trailing
  `issue [5]` · the Windows PE gates validating a **cycc 5.11.69** binary for the entire v6.x line ·
  value-form SIMD silently dropped on the PE/Mach-O **cross** paths since v6.4.31 · CYRIUS-2026-0005/CYRIUS-2026-0006 (23
  fixed `/tmp` literals in `cbt/`) · the TS arena overlapping `tok_types` + 1.6 MB of `tok_values`
  (10,027,008 B), safe only by a temporal invariant, now `alloc()`-backed.
- **Backlog re-triage**: verified all 11 open issues against LIVE code (not their own status text) —
  none resolved; two carried stale status text and were corrected. Archived the agnos #94/#95 filing
  as resolved. Open queue **11** + README, 3 proposals, 273 archived. Enforced the placement rule:
  DWARF debug-info and incremental compilation were parked at "v7-PARKED" in roadmap.md, contradicting
  the file's own rule ~200 lines above — moved back into the 6.x line.
- **Compliance**: new `docs/audit/2026-07-27-security-audit.md` (CYRIUS-2026-0005 … CYRIUS-2026-0006, plus the file_write_atomic temp item (withdrawn)/the codesign shell-concatenation item (withdrawn)
  recorded as REFUTED so a future pass does not re-file them). `CLAUDE.md:164` had claimed the last
  full audit was "v5.0.1" — three minors stale; corrected.
- **Process fixes this cycle** (the durable output): `_doc_stamp_currency_gate` — a checklist entry is
  not a gate, proven by v6.4.77 fixing this rot class in `ecosystem.md`, adding a checklist item, and
  watching a row go stale again two releases later. And the feedback rule now in CLAUDE.md
  "Execution integrity": **an audit's output is FIXES, not a backlog** — this closeout initially
  filed four findings it could have fixed, growing the queue 11 → 15, and the user was right to
  reject that.
- **The closeout took FIVE releases, .80 through .85**, because each pass kept finding live
  bugs: .80 `1 - 2 + 3` == 5 · .81 the fourth `_cfo` occurrence + the include filename-capture overflow bug/the READFILE path-composition overflow bug/the long-HOME overflow bug · .82 the
  closeout proper + the TS arena + agnos #94/#95 · **.83** intrinsics could not flank a
  TERM-tier operator (found by the .82 vidya sweep, by running the compiler against a
  documented claim) · **.84** `chan_try_send` + the non-blocking channel surface SIGSYS-ing on
  macOS (the new gate was the first `vr01_` ever to exercise channels there, and it caught
  both the new fn AND pre-existing breakage in `chan_try_recv`/`chan_close`).
  **.85** then carried no code at all — the closeout-complete cut that reconciled this ledger,
  `state.md`, `roadmap.md`, `doc-health.md` and `handoff.md`, cycc byte-identical to .84.
  **Three of those five were found by verification work, not by feature work.** That is the
  case for running these passes at all, and it is the number to remember next cycle.
- **Fold-applied tag: v6.4.86** — sandhi 1.9.3 → **1.9.5**, vendored byte-identical from
  upstream's committed dist (1.9.4 is the substance: `sandhi_server_recv_request` had one
  failure value and dispatched three distinct incomplete-request cases as if whole; now
  `-2` TOO_LARGE → 413, `-3` INCOMPLETE → 400, unsupported transfer coding → 501). cycc
  byte-identical — `lib/sandhi.cyr` is outside its include closure. api-surface 4752 → **4755**,
  0 removed. This is the fold-applied patch of the [Cycle-close shape](#cycle-close-shape) — the closeout proper
  is .80–.85, and .86 is the separate fold-applied tag, which is why the heading names both.
- **Follow-ups**: none deferred silently. Everything not fixed is filed with a NAMED reason.

- _v6.3.x → v6.4.0 and earlier: full gate detail predates this ledger — canonical in
  [CHANGELOG.md](../../CHANGELOG.md) + [completed-phases.md](completed-phases.md)._

