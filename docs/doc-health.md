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
| [`README.md`](../README.md) | ✅ Fresh | 6.8.7 | Its sizes are rounded on purpose, so a release changes none of it. The install line for Windows was read, not run. |
| [`LICENSE-THIRD-PARTY`](../LICENSE-THIRD-PARTY) | ✅ Fresh | 6.8.9 | `third_party_notices.sh` compares it with the comments in `lib/`. Each text was compared with its source on 2027-01-01. |
| [`guides/cyrius-guide.md`](guides/cyrius-guide.md) | ✅ Fresh | 6.8.7 | Each release checks the sections it changes, and `guide_examples_compile.sh` compiles the examples. What it says of macOS, AGNOS, real Windows and a kernel on a board was read in the source, not run. |
| [`guides/tutorial.md`](guides/tutorial.md) | ✅ Fresh | 6.8.7 | — |
| [`guides/faq.md`](guides/faq.md) | ✅ Fresh | 6.8.7 | — |
| [`guides/editor-integration.md`](guides/editor-integration.md) | ✅ Fresh | 6.8.7 | The server was run on Linux. The settings for VS Code, Neovim and Claude Code were read, and no editor was started. |
| [`stdlib-modules.md`](stdlib-modules.md) | ✅ Fresh | 6.8.7 | — |
| [`stdlib-reference.md`](stdlib-reference.md) | ✅ Fresh | 6.8.7 | Its tables are a selection by design; `api-surface.snapshot` is the whole list. What it says of macOS, AGNOS and Windows hardware was read in `lib/`, not run. |
| [`platform-status.md`](platform-status.md) | ✅ Fresh | 6.8.7 | It has no sizes or counts: those are in `development/state.md`. What only a Mac, a Windows machine, a board or AGNOS can show is from the code and the release gate. |
| [`fae-format.md`](fae-format.md) | ✅ Fresh | 6.8.7 | FAE and DUST, byte by byte. agnos owns the format: a change to it starts there. |
| [`size-comparisons.md`](size-comparisons.md) | ✅ Fresh | 6.8.4 | Every row was built and run again at 6.8.7. The text between the tables is as old as the reading. |
| [`benchmarks.md`](benchmarks.md) | ✅ Fresh | 6.8.7 | — |
| [`BENCHMARKS.md`](../BENCHMARKS.md) | ⚙️ Generated | — | `scripts/bench-history.sh` writes it at every release. |
| [`webpage/`](webpage/README.md) | ✅ Fresh | 6.8.7 | The website. Its version and figures are written by hand: its README lists what a release updates. |
| [`SECURITY.md`](../SECURITY.md) | ✅ Fresh | 6.8.7 | Which versions get fixes, and how fast, is policy. |
| [`CONTRIBUTING.md`](../CONTRIBUTING.md) | ✅ Fresh | 6.8.7 | — |
| [`CODE_OF_CONDUCT.md`](../CODE_OF_CONDUCT.md) | 🔵 Principle | — | — |
| [`keys/README.md`](../keys/README.md) | ✅ Fresh | 6.8.7 | — |
| [`scripts/macos-arm64-README.md`](../scripts/macos-arm64-README.md) | ✅ Fresh | 6.8.7 | The macOS archive for Apple silicon ships it as its README. |

## For someone who works on cyrius

| Document | State | Read whole | Known gaps |
|---|---|---|---|
| [`CLAUDE.md`](../CLAUDE.md) | 🟡 Stale in part | 6.8.3 | The rules are the user's; only the facts were checked. Its *Project Structure* lacks `src/backend/x86/compact` and `src/frontend/lex/pp/strict`. |
| [`CHANGELOG.md`](../CHANGELOG.md) | ✅ Fresh | — | The record of what shipped since 6.0.0. Written at each release, never rewritten. The entries before it are in [`development/archive/CHANGELOG-v1-5.md`](development/archive/CHANGELOG-v1-5.md). |
| [`architecture/cyrius.md`](architecture/cyrius.md) | ✅ Fresh | 6.8.7 | `driver_list_once.sh` holds its source layout to the tree. |
| [`architecture/package-format.md`](architecture/package-format.md) | ✅ Fresh | 6.8.7 | The zugot recipe is another repository's format and was not checked. |
| [`ffi/fncall-abi.md`](ffi/fncall-abi.md) | ✅ Fresh | 6.8.7 | What it says of macOS, UEFI and AGNOS was read in the code, not run. |
| [`ffi/struct-packing.md`](ffi/struct-packing.md) | ✅ Fresh | 6.8.7 | Its examples are mabda 4.5.7's. |
| [`ecosystem.md`](ecosystem.md) | ✅ Fresh | 6.8.7 | `fold_table_matches_vendored.sh` holds the libraries' versions to `lib/`. The list of projects is the user's word and is never checked. |
| [`api-surface.snapshot`](api-surface.snapshot) | ⚙️ Generated | — | `cyrius_api_surface --update` writes it; `check.sh` fails when it drifts. |
| [`retired-symbols.allow`](retired-symbols.allow) | ⚙️ Generated | — | Written by hand; `removed_symbol_census.sh` fails when a removed name is missing. |
| [`development/state.md`](development/state.md) | ✅ Fresh | every release | The state of the project and the handoff. |
| [`development/roadmap.md`](development/roadmap.md) | ✅ Fresh | every release | The active minor. |
| [`development/roadmap_6.md`](development/roadmap_6.md) | ✅ Fresh | 6.8.7 | The minors after it. Whether its section on `lib/net.cyr` §4 stays is the user's to settle. |
| [`development/roadmap-future.md`](development/roadmap-future.md) | ✅ Fresh | 6.8.7 | What is watched and not placed. |
| [`development/completed-phases.md`](development/completed-phases.md) | ✅ Fresh | every release | One line a release. The phases before the versions were counted are as they were written. |
| [`development/issues/README.md`](development/issues/README.md) | ✅ Fresh | 6.8.7 | How to file an issue. `programs/dev/regen_issue_index.cyr` writes the tables of the queue. |
| [`development/ecosystem-migration.md`](development/ecosystem-migration.md) | ✅ Fresh | — | One section a release, for a project that moves its pin. An older section describes its own release. |
| [`development/cycle-discipline.md`](development/cycle-discipline.md) | ✅ Fresh | 6.8.7 | The closeout checklist, and one row a closeout. |
| [`development/dev-tools-linux.md`](development/dev-tools-linux.md) | ✅ Fresh | 6.8.7 | The `apt` names were not tried on Ubuntu. |
| [`development/benchmark-regimes.md`](development/benchmark-regimes.md) | ✅ Fresh | 6.8.7 | Extend it when the way of measuring or the machine changes. The clock costs of pi, ecb, ach and archaemenid are of August 2026. |
| [`development/lib-tls-contract.md`](development/lib-tls-contract.md) | ✅ Fresh | 6.8.7 | What it says of Windows' root store and of AGNOS sockets was read in `lib/`, not run. |
| [`development/crash-localization.md`](development/crash-localization.md) | ✅ Fresh | 6.8.7 | — |
| [`development/stdlib-review.md`](development/stdlib-review.md) | ✅ Fresh | 6.8.7 | Its tables are `programs/dev/stdlib_inventory.cyr --write`'s, made again when a phase of the review opens and closes. The column *entered* is x86_64 Linux alone. |
| [`development/threat-model.md`](development/threat-model.md) | ✅ Fresh | 6.8.7 | It names what holds each boundary. It is not an audit. |
| `programs/{dev,folds,release}/README.md`, [`scripts/release/README.md`](../scripts/release/README.md) | ✅ Fresh | 6.8.7 | Each changes with the programs beside it. The Workflow scripts were read, not run. |
| [`scripts/shims/README.md`](../scripts/shims/README.md) | ✅ Fresh | 6.8.7 | — |
| `programs/cyrius-init-templates/*.md` | ✅ Fresh | — | What `cyrius init` copies into a new project; the init gates run it. |

## Decisions (`docs/adr/`)

| Document | State | Read whole | Known gaps |
|---|---|---|---|
| [`001`](adr/001-assembly-cornerstone.md) assembly, [`002`](adr/002-everything-is-i64.md) everything is i64, [`005`](adr/005-two-step-bootstrap.md) two-step bootstrap, [`006`](adr/006-registry-sovereignty.md) registry | 🔵 Principle | — | — |
| [`003`](adr/003-fixed-heap-layout.md) heap layout | ✅ Fresh | 6.8.7 | The map in `src/main.cyr` is the authority where they differ. |
| [`004`](adr/004-convention-based-dispatch.md) dispatch by name, [`007`](adr/007-traits.md) traits | 🔵 Principle | 6.8.7 | 007 amends 004. What changed after a decision is in a dated section of each. |
| [`008`](adr/008-riscv64-target.md) riscv64 | ✅ Fresh | 6.8.7 | Its table is what riscv64 does not have yet: change it when a row ships. |

## Dated and archived

| Where | State | What it holds |
|---|---|---|
| [`audit/2026-10-08-security-ledger.md`](audit/2026-10-08-security-ledger.md) | ✅ Fresh | Every ledger id and the next free one. The commit that spends an id moves it. |
| `audit/*.md` but the ledger | 📄 Dated | The audits, the last full one of 2026-10-22. Ids found later are appended to it. |
| `development/issues/`, `development/proposals/` | 📄 Dated | One file an open item, with its placement. Each was run or read on 6.8.7, 6.8.8 or 6.8.9; its status is checked against the code again when its release opens. |
| `development/archive/`, `audit/archived/`, `development/issues/archived/`, `development/proposals/archived/` | 📦 Archived | Frozen. Paths and figures in them are those of their time. |
