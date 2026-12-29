---
name: Cyrius Documentation Health
description: The state of each document in the cyrius repo now — fresh, stale in part, generated, dated or archived — and what is known to be wrong in it
type: state
---

# Documentation Health — cyrius

One row a document: whether it can be trusted today, when it was last read whole against the tree, and what is known to be
wrong or unread in it. This is a state, not a log. What was found and repaired is in git and in the
[CHANGELOG](../CHANGELOG.md); sizes and counts are in the documents themselves and in
[`development/state.md`](development/state.md); open work is in [`development/issues/`](development/issues/README.md).

**Keeping it so**

- A row is rewritten, never added to: no dates of edits, no figures, no "before it".
- A gap is deleted when it is repaired. A gap that nobody will repair soon is still written here, in one sentence.
- **Read whole** is the release at which every claim of the document was checked. It moves only when that is done again. A
  release that edits a section checks that section and leaves the mark alone.
- When a document was last touched: `git log -1 --format=%as -- <file>`.
- A new document gets a row in the change that adds it; an archived one loses its row.

| State | Meaning |
|---|---|
| ✅ Fresh | Nothing in it is known to be wrong. |
| 🟡 Stale in part | Something in it is wrong or in doubt: the last column says what. |
| ⚙️ Generated | A program writes it, or a gate fails when it drifts. |
| 🔵 Principle | A decision or a policy. It says why, not what the tree holds. |
| 📄 Dated | True on its date and not refreshed. |
| 📦 Archived | Kept as it was. |

## For a user

| Document | State | Read whole | Known gaps |
|---|---|---|---|
| [`README.md`](../README.md) | ✅ Fresh | 6.8.5 | Its sizes are rounded on purpose, so a release changes none of it. |
| [`guides/cyrius-guide.md`](guides/cyrius-guide.md) | ✅ Fresh | 6.7.9 | Each release checks the sections it changes, and `guide_examples_compile.sh` compiles the examples. It has no table of contents, and it still carries notes about toolchains before 6.7. |
| [`guides/tutorial.md`](guides/tutorial.md) | ✅ Fresh | 6.7.9 | — |
| [`guides/faq.md`](guides/faq.md) | ✅ Fresh | 6.7.9 | — |
| [`guides/editor-integration.md`](guides/editor-integration.md) | ✅ Fresh | 6.7.16 | What it says of the `cyrius-plugins` marketplace is another repository's and was not checked. |
| [`stdlib-modules.md`](stdlib-modules.md) | ✅ Fresh | 6.8.4 | — |
| [`stdlib-reference.md`](stdlib-reference.md) | ✅ Fresh | 6.7.9 | Its tables are a selection by design; `api-surface.snapshot` is the whole list. |
| [`platform-status.md`](platform-status.md) | ✅ Fresh | 6.7.9 | The riscv64 and bare-metal rows are 6.8.4's; what the rows say of dead code, of agnos's program formats and of a kernel in the upper half is 6.8.6's. The other claims are as old as the reading. |
| [`fae-format.md`](fae-format.md) | ✅ Fresh | 6.8.6 | FAE and DUST, byte by byte. agnos owns the format: a change to it starts there. |
| [`size-comparisons.md`](size-comparisons.md) | ✅ Fresh | 6.8.4 | Cyrius's own sizes. The rows of C, Rust, Go and Zig were measured at 6.7.9, Blood's on 2026-12-28. |
| [`benchmarks.md`](benchmarks.md) | ✅ Fresh | 6.8.4 | — |
| [`BENCHMARKS.md`](../BENCHMARKS.md) | ⚙️ Generated | — | `scripts/bench-history.sh` writes it at every release. |
| [`webpage/`](webpage/README.md) | ✅ Fresh | 6.8.4 | The website. Its version and figures are written by hand: its README lists what a release updates. |
| [`SECURITY.md`](../SECURITY.md) | ✅ Fresh | 6.8.5 | — |
| [`CONTRIBUTING.md`](../CONTRIBUTING.md) | ✅ Fresh | 6.8.5 | — |
| [`CODE_OF_CONDUCT.md`](../CODE_OF_CONDUCT.md) | 🔵 Principle | — | — |
| [`keys/README.md`](../keys/README.md) | ✅ Fresh | 6.8.4 | — |
| [`scripts/macos-arm64-README.md`](../scripts/macos-arm64-README.md) | ✅ Fresh | 6.8.4 | The macOS archive ships it as its README. |

## For someone who works on cyrius

| Document | State | Read whole | Known gaps |
|---|---|---|---|
| [`CLAUDE.md`](../CLAUDE.md) | ✅ Fresh | 6.8.3 | The rules are the user's; only the facts were checked. `verify-store.sh --restore` rewrites more than it says there. |
| [`CHANGELOG.md`](../CHANGELOG.md) | ✅ Fresh | — | The record of what shipped since 6.0.0. Written at each release, never rewritten. The entries before it are in [`development/archive/CHANGELOG-v1-5.md`](development/archive/CHANGELOG-v1-5.md). |
| [`architecture/cyrius.md`](architecture/cyrius.md) | ✅ Fresh | 6.7.9 | — |
| [`architecture/package-format.md`](architecture/package-format.md) | ✅ Fresh | 6.7.9 | — |
| [`ffi/fncall-abi.md`](ffi/fncall-abi.md) | ✅ Fresh | 6.7.9 | — |
| [`ffi/struct-packing.md`](ffi/struct-packing.md) | ✅ Fresh | 6.7.9 | — |
| [`ecosystem.md`](ecosystem.md) | ✅ Fresh | 6.7.22 | `fold_table_matches_vendored.sh` holds the folds' versions to `lib/`. |
| [`api-surface.snapshot`](api-surface.snapshot) | ⚙️ Generated | — | `cyrius_api_surface --update` writes it; `check.sh` fails when it drifts. |
| [`retired-symbols.allow`](retired-symbols.allow) | ⚙️ Generated | — | Written by hand; `removed_symbol_census.sh` fails when a removed name is missing. |
| [`development/state.md`](development/state.md) | ✅ Fresh | every release | The state of the project and the handoff. |
| [`development/roadmap.md`](development/roadmap.md) | ✅ Fresh | every release | The active minor. |
| [`development/roadmap_6.md`](development/roadmap_6.md) | ✅ Fresh | 6.8.1 | The minors after it. Its section on the dead-code arc is 6.8.6's. |
| [`development/roadmap-future.md`](development/roadmap-future.md) | ✅ Fresh | 6.8.1 | What is watched and not placed. |
| [`development/completed-phases.md`](development/completed-phases.md) | ✅ Fresh | every release | One line a release. |
| [`development/issues/README.md`](development/issues/README.md) | ⚙️ Generated | — | `programs/dev/regen_issue_index.cyr` writes the queue's tables. |
| [`development/ecosystem-migration.md`](development/ecosystem-migration.md) | ✅ Fresh | — | One section a release, for a project that moves its pin. An older section describes its own release. |
| [`development/cycle-discipline.md`](development/cycle-discipline.md) | ✅ Fresh | 6.7.24 | The closeout checklist and its record. |
| [`development/dev-tools-linux.md`](development/dev-tools-linux.md) | ✅ Fresh | 6.7.16 | — |
| [`development/benchmark-regimes.md`](development/benchmark-regimes.md) | ✅ Fresh | 6.7.9 | Extend it when the way of measuring changes. |
| [`development/lib-tls-contract.md`](development/lib-tls-contract.md) | ✅ Fresh | 6.7.9 | — |
| [`development/crash-localization.md`](development/crash-localization.md) | ✅ Fresh | 6.7.9 | — |
| [`development/stdlib-review.md`](development/stdlib-review.md) | ✅ Fresh | 6.8.1 | Its tables are `programs/dev/stdlib_inventory.cyr --write`'s, made again when a phase of the review opens and closes. |
| [`development/threat-model.md`](development/threat-model.md) | ✅ Fresh | 6.8.5 | It names what holds each boundary. It is not an audit. |
| `programs/{dev,folds,release}/README.md`, [`scripts/release/README.md`](../scripts/release/README.md) | ✅ Fresh | — | Each changes with the programs beside it. Never read whole together. |
| [`scripts/shims/README.md`](../scripts/shims/README.md) | ✅ Fresh | 6.8.4 | — |
| `programs/cyrius-init-templates/*.md` | ✅ Fresh | — | What `cyrius init` copies into a new project; the init gates run it. |

## Decisions (`docs/adr/`)

| Document | State | Read whole | Known gaps |
|---|---|---|---|
| [`001`](adr/001-assembly-cornerstone.md) assembly, [`002`](adr/002-everything-is-i64.md) everything is i64, [`005`](adr/005-two-step-bootstrap.md) two-step bootstrap, [`006`](adr/006-registry-sovereignty.md) registry | 🔵 Principle | — | — |
| [`003`](adr/003-fixed-heap-layout.md) heap layout | ✅ Fresh | 6.6.20 | The map in `src/main.cyr` is the authority where they differ. |
| [`004`](adr/004-convention-based-dispatch.md) dispatch by name, [`007`](adr/007-traits.md) traits | 🔵 Principle | — | 007 amends 004. 007 has not been compared with the code since 6.7.0. |
| [`008`](adr/008-riscv64-target.md) riscv64 | ✅ Fresh | 6.8.4 | Its table is what riscv64 does not have yet: change it when a row ships. |

## Dated and archived

| Where | State | What it holds |
|---|---|---|
| [`audit/2026-10-08-security-ledger.md`](audit/2026-10-08-security-ledger.md) | ✅ Fresh | Every ledger id and the next free one. The commit that spends an id moves it. |
| `audit/*.md` but the ledger | 📄 Dated | The audits, the last full one of 2026-10-22. Ids found later are appended to it. |
| `development/issues/`, `development/proposals/` | 📄 Dated | One file an open item, with its placement. Its status is checked against the code when its release opens. |
| `development/archive/`, `audit/archived/`, `development/issues/archived/`, `development/proposals/archived/` | 📦 Archived | Frozen. Paths and figures in them are those of their time. |
