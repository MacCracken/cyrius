# Cyrius Cycle Discipline

How a release is cut into work, and how a minor is closed: the closeout checklist, and the record of each closeout. The rules
themselves are in [`CLAUDE.md`](../../CLAUDE.md) (*Release & Slot Discipline*, *Closeout Pass*); this page has what they leave out. The
order of the work is in [roadmap.md](roadmap.md).

## What earns a release

Each release closes a piece of work or opens one with measurable progress. A release of its own is right for:

- **one big thing**: a refactor or a repair that cannot sensibly go with what is beside it;
- **an urgent repair**: a P0 / P1 bug that a consumer filed, a regression that users see, a security repair;
- **a tool that several releases build on**.

It is not right for a planning document, for whitespace, formatting or lint, for small repairs of one cascade, or for a cleanup
that pays only together with the next optimization. Those go into the next real release.

**Priority runs from the bottom of the stack to the top** when filed work competes: kernel and base-system blockers, then the
library's runtime services, then specialized libraries, then applications, then pure optimization. A consumer's work is never
taken up unfiled (CLAUDE.md, top rule).

**Check the premise first.** A placement goes stale: test for 15 minutes whether the gap is still there before the work is sized
(CLAUDE.md § *Planning & slots*). Three releases of 6.x in a row were found to be done already.

## Cycle-close shape

A minor closes with the checklist below, run in its last release; the next minor opens at `vN.(M+1).0`. A fold that is released in
the meantime may follow as one more patch that does nothing but vendor it (v6.4.86 after v6.4.85). Any other shape is agreed when the
minor opens.

## Closeout checklist

Run before every `x.Y.0` / `x.0.0`, as the last patch of the current minor, one light pass an item. The reasons for each item are
in CLAUDE.md § *Closeout Pass*. Then add a row to the ledger.

**Mechanical — `sh scripts/release-gate.sh`** stops at the first red step. `--quick` runs 1 to 3 without 1b, 3b and 3c, and is not
release-ready.

- [ ] **1** the compiler reproduces itself, and `build/cycc == cycc(src)` · **1b** the tracked `build/cycc-native-aarch64` is what
      this tree builds · **2** seed-derive: `seed → cybs → cycc`, byte-identical
- [ ] **3** check.sh all green, 0 SKIPs (record the count). The gate reads check.sh's exit status and the driver's own tally
- [ ] **3b** stub sweep: no gate passes on a compiler that does nothing (`scripts/stub-sweep.sh`): 0 VACUOUS and 0 SKIPPED AFTER A
      COMPILER CALL
- [ ] **3c** gate mutants: every defect that a gate declares on a `# mutant:` line still turns its named row red
      (`programs/dev/mutate.cyr`; alone: `sh scripts/release-gate.sh --gate-mutants`; record the count). 3b and 3c start after 3
      and are judged after 4
- [ ] **4** the five hosts, real hardware: **ecb** (macOS arm64) · **ach** (Intel Mac) · **cass** (Windows) · **pi** (aarch64) ·
      **rv** (riscv64), each `SELFHOST_OK` and `LIBTEST_OK`. Each leg prints its own coverage (`corpus: ALL N of M tcyr`): it has to be
      the whole corpus. The rv leg also installs the riscv64 archive. After the legs, every `.tcyr` has to have run a real
      assertion on one of them
- [ ] **5** bench: the self-compile time and cycc's size go into the CHANGELOG (does not turn the gate red)

⚠ A host joins `CO_FULL_HOSTS` in `scripts/cross-os-selfhost.sh` only when its full run has no failure: a known one there makes
every release gate red.

**Judgment** (where bugs hide)

- [ ] heap map · dead code (record the floor: cycc's `note: N unreachable fns`, `dead_code_floor.sh`) · refactor · code review ·
      cleanup

**Compliance**

- [ ] security re-scan (a full audit every 2 – 3 minors) · each fold's latest tag is its row in [`ecosystem.md`](../ecosystem.md),
      and `lib/` is byte-identical to it · `sh scripts/verify-store.sh`

**Documents**

- [ ] CHANGELOG, roadmap and `state.md` are current · [`doc-health.md`](../doc-health.md) says what is stale · no dead link
      (`cyrius run programs/dev/doc_links.cyr`) · vidya (CLAUDE.md item 11)
- [ ] the backlog: check every open file of `issues/` and `proposals/` against **live code**, never against its own text; archive
      what is resolved; place the rest in order (what finishes something first, big arcs once the queue is clean). Every technical
      item is an issue file placed in the 6.x line, never at 7.x ([roadmap_6.md](roadmap_6.md)'s placement rule)

## Closeout ledger

One row a closeout, so that what creeps can be seen. The gate counts of v6.4.x are of the suite before it was split into files.

| Closed | By | check.sh | gate files | `.tcyr` | cycc | self-compile | dead code, x86_64 | heap regions | open after it |
|---|---|--:|--:|--:|--:|--:|--:|--:|---|
| v6.7.x | 6.7.24, 2026-12-19 | 723 + driver 128 | 719 | 922 | 2,509,040 B | 556 ms | 82 fns / 12,600 B | 114 | 13 issues, 0 proposals |
| v6.6.x | 6.6.20, 2026-10-07 | 219 + driver 326 | 411 | 506 | 1,575,984 B | 984 ms | 52 / 10,597 B | 123 | 4 issues, 2 proposals |
| v6.5.x | 6.5.73, 2026-09-06 | 240 | 139 | 301 | 1,235,272 B | 724 ms | 77 / 37,345 B | 102 | 1 issue, 3 proposals |
| v6.4.x | 6.4.80 – 6.4.85, 2026-07-28 | 150 | – | 253 | 1,112,464 B | 622 ms | 65 / 24,850 B | 100 | 11 issues, 3 proposals |

All times are archaemenid's (Ryzen 7 5800H): [benchmark-regimes.md](benchmark-regimes.md). The whole reports of the closeouts of v6.4.x to
v6.6.x are [archived](archive/2026-12-30-closeout-ledger-v6.4-v6.6.md); those before them are in the CHANGELOG.

**What they taught**

- **A checklist entry is a claim like any other: derive it again.** The list once carried a heap region to reclaim that had been
  reclaimed for a minor, and an audit date three minors old.
- **A checklist is no gate.** A kind of rot that was put on the list came back two releases later; a gate ended it.
- **An audit's output is repairs, not a queue.** The closeout of v6.4.x first filed four findings that it could have repaired.
- **A closeout is one light pass an item.** The one of v6.6.x sent out 19 finders and up to four review rounds a lane, and took
  about 38 hours.
- **The commonest defect is a repair that reached one of several siblings**: one fork of seven, one of three readers, one of two
  paths. Look for the others before you call it done.

### v6.7.x, 2026-12-19 (6.7.24)

- Run as one light pass an item by one agent, with the gate run once on the commit (`7d2b033fe`, GREEN).
- The minor, 6.6.20 → 6.7.23: cycc 1,575,984 → 2,509,040 B · `cycc-native-aarch64` 1,325,704 → 2,815,704 B · `.tcyr` 506 → 922
  (`crossos/` 215 → 572) · gate files 411 → 719 · `lib/*.cyr` 106 → 113 · api-surface 5,827 → 6,919 · 24 releases, 4,038 commits.
- Heap: no table under pressure. The compiler's own build uses 7,204 of 131,072 fns, 31,507 of 1,048,576 fixups and 162,833 of
  2,097,152 bytes of string data.
- Dead code elsewhere: aarch64 158 fns / 42,500 B, PE 83 / 12,712, x86_64 macOS 95 / 15,444, arm64 macOS 168 / 46,128, cx 160 /
  43,771.
- Folds: 13 of 13 files equal their tags. `verify-store.sh`: 29 of 45 slots OK; 16 slots of 6.6.x differ from their tag in
  `bin/cybs` alone (`--restore <v>` repairs one; left to the user).
- The after-bench: 150 rows against 6.7.21, none slower beyond its spread.
