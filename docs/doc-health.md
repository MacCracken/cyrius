---
name: Cyrius Documentation Health
description: Living state of doc currency in the cyrius repo — fresh / stale / archived / open-question, refreshed as docs are touched
type: state
---

# Documentation Health — cyrius

> **2026-12-25 (in 6.8.4, before its release) — riscv64 as a platform.** What said that no release runs on a riscv64 machine,
> or that the compiler writes no kernel image, says now what 6.8.4 has: the guide's *Targeting riscv64 Linux* (the install on
> such a machine) and *A riscv64 kernel image* (no board has run one); ADR-008 (the status, decisions 4, 5, 9 and 11 – 14, the
> table of what is missing, the tests); the riscv64 row, the bare-metal row and `rv`'s line in `platform-status.md`;
> `architecture/cyrius.md` (three places); README's *Architectures*; `dev-tools-linux.md` (the archive, a kernel image, what
> anshan has). The bare-metal riscv64 proposal is archived with its answers. Run for it, at `0550ad6d5`: `install.sh` through
> the piped command on the board, with files of the tree in the place of the network; the new project's build, run and test
> there; each kernel image the guide shows, under QEMU. The board's corpus count (ADR-008, `platform-status.md`) is
> 6.8.4's gated tree run again there, 1,010 of 1,017, and the native compiler's size is that tree's; README's sizes and counts
> were re-derived at the close. The rest of these files was not re-read.

> **2026-12-24 (in 6.8.2, before its release) — riscv64 ships.** Every place that said "not before 6.8.2", or named the
> cross targets without riscv64, now says what 6.8.2 has: the guide's *Targeting riscv64 Linux* (rewritten: `cyrius build
> --riscv64`, `run` and `test` under qemu, `target = "riscv64"`, what the program needs, what is refused, that no release runs
> on a riscv64 machine) and its lines on `#ifplat`, *Building* and PIE; ADR-008 (the CLI's names, point 7, point 10, the table
> of what is missing, the consequences); the riscv64 rows of `platform-status.md` and `architecture/cyrius.md`; `README.md`,
> `fncall-abi.md`, `faq.md`, `tutorial.md`, `dev-tools-linux.md`, `cycle-discipline.md` (five hosts), `stdlib-modules.md` and
> `size-comparisons.md`. Written from the code and from runs at commit `ed80eee38`: the guide's example and refusals through the
> CLI, the compiler's fixpoint under qemu and on the board, the corpus under qemu. The review the same day found lists of
> targets that still left riscv64 out. Then README, the guides, the references and the development documents were searched for
> every line that names aarch64, NEON, a return register or a verification host, and the lists that describe the present were
> corrected, in `stdlib-reference.md`, `lib-tls-contract.md`, `threat-model.md` and `crash-localization.md` too. What a line
> says of an earlier release, or measured at one (README's toolchain size table, 6.7.24), stays as it is; `stdlib-review.md`
> and the dated entries of `ecosystem-migration.md` were not searched. The rest of these files was not re-read, and no size or
> count of 6.8.1 was moved.

> **2026-12-23 (in 6.8.1, before its release) — the riscv64 target.** New: `adr/008-riscv64-target.md`, a riscv64
> section in `cyrius-guide.md` and one in `dev-tools-linux.md`. The riscv64 row, or the missing riscv64 in a list of
> targets, was corrected in `platform-status.md`, `README.md`, `architecture/cyrius.md`, `fncall-abi.md`,
> `threat-model.md` and `editor-integration.md`. Written from the code and from runs under qemu-riscv64 and on the
> board, at commit `55605fd30`; the verification host's leg read from its script, not run in this pass. Found stale on
> the way: `architecture/cyrius.md` called the TypeScript front end `cycc`'s alone, which it has not been since
> 6.7.15. Nothing else in these files was re-read, and no public figure was re-derived.

> **2026-12-19 (6.7.23, after its tag) — the public figures.** The same set as at 6.7.22, from the tagged 6.7.23 slot and
> the tree (cycc 2,281,552 → 2,509,040 B; 872 → 922 `.tcyr`; 703 → 723 gates; 6,863 → 6,919 API fns; 110 → 113 modules),
> the method first checked by reproducing the 6.7.22 totals from that slot. README's feature list gained 6.7.23's enums,
> `f32`, `mod` and derive options, the enum, `f32` and derive examples compiled and run with the installed 6.7.23. Not re-read:
> README's *Caps + heap* paragraph (dated 6.7.21) and `platform-status.md`'s other claims. Compared again after 6.7.24's tag:
> 24 of 26 tools have the same size, the two `cyrsign*` helpers grew 216 B each, and the stamps name 6.7.24.

> **2026-12-19 (6.7.22, after its tag) — the public figures, at the release this time.** README's metrics, trust-chain
> and toolchain tables, `size-comparisons.md`'s self-host section and `platform-status.md`'s two compiler sizes re-derived
> from the tagged 6.7.22 slot and the tree (cycc 2,227,056 → 2,281,552 B; 830 → 872 `.tcyr`; 678 → 703 gates; 6,730 →
> 6,863 API fns), the method first checked by reproducing the 6.7.21 figures from that slot. Two claims the growth had
> made false: the compiler is a little over half an unstripped Rust exit42, not less than half (already so at 6.7.21),
> and the Rust / Go multiples are 75× – 962× against 4,520 B. README's feature list gained 6.7.22's two proposals.
> Not re-read in this pass: README's *Caps + heap* paragraph (dated 6.7.21) and `platform-status.md`'s other claims.
>
> **2026-12-15 (6.7.21, after its tag) — a documentation audit for stale / outdated content, the internal docs and
> vidya** (the user). Mechanical first: every repo path and relative link in the live docs (history files excluded)
> checked against the tree — one dead instruction (`state.md`'s `scripts/dev/envprobe.sh`, now `programs/dev/envprobe.cyr`);
> the rest were example paths, fold-repo paths or history. **The public figures had frozen at 6.7.9 again — twelve
> releases**: README's metrics, trust-chain and toolchain tables, `size-comparisons.md`'s self-host section and
> `platform-status.md`'s two compiler sizes all re-derived from the tagged 6.7.21 slot (cycc 2,057,736 → 2,227,056 B;
> cyrld 945,672 → 105,688 B; 562 → 830 `.tcyr`; 471 → 678 gates; 5,835 → 6,730 API fns; 121 → 113 heap regions). vidya:
> the pre-tag fold and release lines made true by the 6.7.21 tags; three `scripts/dev/xb.sh` paths; one real TOML defect
> (an invalid `\.` escape in `retros/resolved_traps.cyml`); and cymlcheck itself — it split an entry at an INDENTED
> `[[entries]]` where bayan's reader (vidya's loader) takes only an exact line, so four false errors had stood in every
> vidya count since 6.7.15 and hid the real one (fixed at the tool, `da3d3b4f2`; vidya now reads 0 errors, 967 entries).
> Left as the record, deliberately: ~70 superseded cyrius paths in vidya's release-stamped entries (retros, `_vNNNN`
> gotchas, DELTAS headers), which name what existed at that release.
>
> **2026-10-12 (6.7.9) — the user-doc sweep** ("a cyrius doc sweep and cleanup, README and guides where needed"):
> 19 user / reference / dev docs re-verified in five lanes, each a fixer then an independent verifier that re-derived
> every changed claim (figures from the tree and the tagged 6.7.9 slot, examples compiled and RUN — the README's on
> x86, aarch64, PE, cx and under `CYRIUS_BOUNDS=1` — links and anchors resolved, the doc-reading gates re-run). What it
> found: **the README's language example no longer compiled** on 6.7.x (an `impl` of an undeclared trait, `load64(self
> + 8)` on an untyped `self`); its feature list stopped at 6.6 (no traits, `dyn`, tuples, default / named arguments,
> bounds mode); the toolchain sizes were 6.6.19's; `cyrius audit` was described as running vet and deny, which it does
> not; `struct-packing.md` (last touched 2026-04-19) and `fncall-abi.md` predated the by-value copy and the 9–16 B
> result pair; the guide's typed-errors table named the pre-bayan `json` / `toml` / `cyml` modules. No rules file,
> ADR, issue, CHANGELOG or roadmap was edited by the sweep (each verifier checked `git diff --name-only`). Stale lines
> found in files outside the sweep went to the user or to `issues/`, not edited.
>
> **2026-10-08 (6.7.6) — `docs/development/` audit only:** seven docs archived and the three per-release migration
> notes consolidated into `ecosystem-migration.md` (Tier 3 below); the rest of this ledger is the 6.6.20 sweep's.
>
> **Last full refresh**: 2026-10-06 (**v6.6.20**, the v6.6.x closeout doc sync — CLN-04/06/07/08/09/12,
> HEAP-11, BACKLOG-00…14). Every figure below was **re-derived from the tree or from the tagged
> 6.6.19 install slot** (`~/.cyrius/versions/6.6.19`, stamped `tree-matches-tag: yes`), not carried.
> What it found, and it is the same shape as every sweep before it:
>
> **The public figures had frozen at v6.6.1 — nineteen releases.** `README.md`, `faq.md`,
> `platform-status.md`, `size-comparisons.md` and `stdlib-modules.md` all still cited cycc 1,247,608 B
> (live 1,586,184), 102 stdlib modules (106 — the index had never heard of `boxed`, `alloc_cx`,
> `tls_hostid` or `poison`), 5,152 API fns (5,827), 301 `.tcyr` (482) and a 144-gate count (372).
> `size-comparisons.md` still carried the 35 MB installed-tree figure "because the `cyrsign` helpers
> are ~14 MB each" that the README itself had corrected at v6.6.1 — a correction made in one file and
> never propagated to its sibling. The README's *Caps + heap* paragraph still described a 512 KB
> identifier pool, a 32,768-fn ceiling and a doubling 3 MB codebuf, all retired by v6.5.40; ADR-003's
> layout table was worse (input_buf at 0x0, output_buf in-heap, the heap top at 0x5E1D000).
>
> **This ledger marked stale rows ✅ Fresh.** README (`v6.3.0 / cycc 1,075,136 B`) and CLAUDE.md
> (`Version field at 6.2.0`) were both ✅ in the Tier 1 table — three minors old. A "Fresh" verdict
> with nothing re-checking it is a claim, not a status; every row below now carries the date the
> file was last touched (`git log -1`) and what this sweep did or did not re-verify.
>
> **`handoff.md` went stale again — sixteen releases (6.6.4 → 6.6.19)** — and is DELETED, with its
> archived copies (6.6.20): a handoff is a `state.md` update made when the user asks for one; no
> handoff file exists. **CLAUDE.md** still told contributors to add a `vr01_` test for every new syscall
> wrapper (retired at v6.5.11 — a file so named opts OUT of the cross-OS leg), as did the guide and
> four other docs; its reserved-word class missed the two builtins `IS_KEYWORD_TOK` lists by hand.
> **102 source / test / workflow comments** pointed at issue files that had moved to `archived/` (44 of
> them by the short `issues/<f>.md` form or wrapped across a line, which the first scan did not match).
> **roadmap.md** still called 6.6.18 OPEN and 6.6.19 MERGED, carried five backlog claims that were
> materially wrong, and a cyrlint item pointed at a roadmap slot that had not existed for a month.
>
> *Previous*: 2026-09-08 (**v6.6.1**). A numbers sweep — every figure below was
> **re-derived from the tree**, not carried. What it found, and the shape is consistent:
> **README.md had not been touched since 2026-08-16 and contradicted itself** (270 vs 260
> `.tcyr`; 100 vs 99 stdlib modules in the same file). Its compiler size, fold versions, gate
> counts, API-surface count, heap-region count and toolchain totals were all stale — the
> toolchain total by 508 KB, and the installed-tree figure by **10×** (35,138,369 B claimed
> "because the two `cyrsign*` helpers are ~14 MB each"; they are ~1.4 MB each). ⚠ **A number
> carrying a stated reason is not more trustworthy than a bare one** — the reason was wrong too.
>
> **`size-comparisons.md` cited `cycc 6.5.74` — a version that was never released** (cut in
> error, re-cut as 6.6.0), so an "authoritative" table referenced a toolchain no user can
> obtain. The three Cyrius rows were **re-measured** (504 / 4,448 / 1,536 — unchanged again) and
> both ELF variants RUN, exiting 42.
>
> **The reserved-token count had THREE live values at once**: 51 (a `util.cyr` comment), 67
> (README + CLAUDE.md), 76 (the actual arm count). The README also claimed `IS_KEYWORD_TOK`
> "derives from `TOKNAME_BUILTIN` so the two sets cannot drift" while that function's own comment
> says the guarantee covers only the builtin half. The count is now derived, the source comment's
> number **deleted rather than corrected** (it had no reader that could check it), and the
> missing `f64v256_*` row (9 intrinsics, shipped v6.5.38) added to the table.
>
> **99 dead internal links → 31.** 68 repaired, every one verified to resolve before rewriting;
> the 31 left are targets that exist nowhere (repros never committed, `archive/` vs `archived/`
> typos), all inside already-archived files — left rather than invented, same call as last sweep.
> `platform-status.md` cited four issues by a path they no longer live at and called one "open"
> two clauses after stating its failures were gone. `hashseed.cyr` — a HashDoS mitigation with a
> measured 934× — was in no index at all.
>
> *Previous*: 2026-09-06 (**v6.6.0**). The value-form flip forced a real doc change, not
> just a stamp: `docs/guides/cyrius-guide.md` **published the boxed layout as a user-facing
> contract** — `Ok(42)` as a 16-byte heap box with tag at `+0` and payload at `+8`, `?` "needs
> the boxed form", `match load64(opt)`, and a helper table listing `payload()` / `tagged_new()`.
> ⛔ **v6.6.2:** `tagged_new()` is back (`lib/boxed.cyr`) and `tag()` is gone; the boxed layout
> (tag +0 / payload +8) is a live published contract again, not a historical note.
> All of that is now false. The sum-type section was rewritten around the register pair, the
> helper table replaced with an ARITY table marking the two deleted functions, and the boxed
> shape kept where it is still correct (a variant with two or more fields cannot be a pair, so
> `match load64(x)` is documented as the boxed form with a warning that applying it to a value
> form dereferences the tag). `docs/ecosystem.md`'s fold table moved eight rows to their new
> releases and its refold stamps to v6.6.0.
>
> ⚠ **A doc that publishes a representation is a contract, and this one had six places to fix.**
> Grepping for the type name would have missed most of them — they were found by grepping for
> the *offsets* (`+ 8`, `load64(`), which is the shape a layout leaks in.
>
> *Previous*: 2026-09-06 (v6.5.74, an unreleased number). Local doc sweep run as part of the
> v6.5.x close-out sequence. **93 dead internal links repointed** across 41 files — almost all of them
> referrers that were never updated when an issue was archived, which is the dominant rot shape
> in this tree and is now cheap to re-check (walk every `](*.md)` and resolve it). 8 remain, all
> inside already-archived files pointing at paths that never existed; left rather than invented.
> `size-comparisons.md`'s three Cyrius rows were RE-MEASURED (504 / 4,448 / 1,536 — unchanged)
> rather than re-stamped. `CLAUDE.md`'s security-audit pointer and vidya's structural-facts entry
> were corrected in the v6.5.73 closeout; see the ledger in `cycle-discipline.md`.
>
> *Previous refresh*: 2026-08-20 (**v6.5.33**). Doc sweep + handoff prep, run directly rather
> than fanned out to agents. **Every figure below was derived from live artifacts** — binaries
> `stat`'d, hosts run over SSH, counts `find`-ed — not read out of another doc. That rule is
> the standing lesson of the v6.5.10 sweep recorded further down, where an agent stamped a
> vidya entry "re-verified live" against a stale *source comment* and reproduced the error with
> a fresh timestamp on it.
>
> ⭐ **THE FIND: three of four cross-OS hosts are at ZERO full-corpus failures, and nobody
> knew.** `2026-08-05-cross-os-full-corpus-23-failures-on-ecb` had carried "23 failures on ecb"
> since **v6.5.10**. Re-measured on real hardware this sweep:
>
> | host | v6.5.10 | **v6.5.33** |
> |---|---|---|
> | ecb (macOS arm64) | 237 / 23 of 260 | **282 / 0 of 282** |
> | ach (macOS Intel) | 233 / 27 of 260 | **282 / 0 of 282** |
> | pi (Linux aarch64) | 255 / 5 of 260 | **282 / 0 of 282** |
> | cass (Windows PE) | 263 / 7 | 250 / **32** (runner labels them PE-incompatible) |
>
> The failures were fixed incrementally across twenty-three releases and the issue was never
> re-derived — it was only ever carried forward. `platform-status.md` repeated the same stale
> rows verbatim. **A number that is copied between docs decays silently; only re-running it
> resets the clock.** Both documents now carry the measured figures, and the maintainer
> decision the issue was holding (flip `CYRIUS_CROSS_OS_FULL=1`) is finally well-posed.
>
> ⭐ **`handoff.md` was stale AGAIN — thirteen releases this time** (6.5.20 → 6.5.33), under
> its own instruction that "a stale handoff is worse than none". That is the *second*
> consecutive sweep to find it as the worst offender (the last found it four releases stale at
> 6.5.6, and before that ten at 6.5.10). It is stale because **there is no gate for handoff
> staleness** — every other currency claim in this repo has one. Rewritten in full; the gap is
> now stated inside the file rather than rediscovered each time.
>
> **Also corrected this sweep:**
> - `roadmap.md`'s head block had rotted a second time (claimed a 2026-08-14 derivation while
>   citing 1,154,816 B / 178 gates / 270 `.tcyr` / 12 open issues — every figure wrong). The
>   block now carries a dated derivation and a superseding re-pin for post-`.33` work.
> - `size-comparisons.md` and `platform-status.md` cited **1,141,792 B** (v6.5.10). Live is
>   **1,182,928 B**. Historical narrative and past-sweep changelog entries were deliberately
>   left alone — those are records, not claims.
> - The `CLAUDE.md` bullet asserting that `src/common/util.cyr` "cannot take a new branching
>   function" is **deleted**: `.33` root-caused it to a cybs register-clobber and fixed it. It
>   was a symptom written up as a layout rule, which is the antipattern
>   `feedback_dont_encode_codegen_bugs_as_language_rules` exists to catch.
> - `roadmap-future.md`'s syscall-write-byte-length entry re-derived: **532 sites, 0
>   mismatches** — the tree is clean, so that lint is preventive. Deriving it exposed a trap
>   worth writing down: a checker that round-trips literals through `unicode_escape` reports 23
>   false positives, all off by 3, one per em dash.
>
> **Touched at 6.6.9 (bite 5, not a sweep):** `docs/guides/cyrius-guide.md`'s PE `open` section
> said `O_DIRECTORY` and `O_NOFOLLOW` "are still ignored on Windows, deliberately" and blamed the
> dangling-link follow on `O_EXCL|O_NOFOLLOW` — when plain `O_CREAT|O_EXCL` followed it too. Both
> flags now have their POSIX meaning there, and the section is a table of what each target answers,
> every row asserted by `open_flags_per_target.tcyr` on real cass/ecb/ach/pi. Its Durability note
> said a var-held 74/75 "gets the honest -38" (true, and the defect: the runtime switch did not carry
> them); its arity table now lists them. `docs/stdlib-reference.md`: `xsymlink` is no longer -1 on
> Windows, `file_create_exclusive` is no longer non-atomic on agnos, and `is_symlink` has a row.
> ⚠ Same pattern as 6.6.6 bite 9h: the degrade was load-bearing in a source comment
> (`lib/syscalls_windows.cyr` OFlags), a test's PE arm (`syscall_shm_fd_passing.tcyr` asserted that
> `sys_ftruncate` DECLINES) and a sibling comment (`cbt/deps.cyr`, handed to the cbt lane).
>
> **Touched at 6.6.5 (bite 8, not a sweep):** the CLI-argument rewrite corrected FOUR doc
> claims that had never been true. `docs/guides/cyrius-guide.md` (6.6.4 line 1136) said a bare `cyrius lint`
> lints all of the stdlib — measured on 6.6.4 it printed usage and exited 1 — and line 2724
> documented `cyrius build --pie src dst` while the build loop had no `--pie` arm, so the
> documented command errored (the flag is real as of 6.6.5; the doc was fixed by making the
> code match it, not by deleting the line). In `vidya/content/cyrius/language/tooling.cyml`,
> `cyrius doc --serve [port]` was advertised with a default port and an implementation file —
> **that mode has never existed** in `programs/cyrdoc.cyr` — and `cyrius lint --check` was
> listed among lint's flags, which made cyrlint open a file called "--check". Both corrected
> in place with the measurement, not removed. `docs/stdlib-reference.md`'s `flags.cyr` section
> gained the six new entry points and a note on the three silent drops it used to carry;
> `docs/api-surface.snapshot` regenerated (+6, now 5,194). ⚠ The pattern this ledger keeps
> catching held again: **every one of the four was a claim about behaviour nobody had run.**
>
> **Touched at 6.6.6 (bite 9h, not a sweep):** `docs/stdlib-reference.md`'s `xrmdir` row said
> "**-1 on Windows** (no `RemoveDirectoryW` reroute wired)" and
> `docs/guides/cyrius-guide.md`'s wrapper paragraph listed only `DeleteFileW`/`MoveFileExW` as
> the kernel32 reroutes behind those names. Both were TRUE when written and stopped being true
> the moment that reroute was wired (`syscall(0xF03B)`); both now say so with the release that
> changed them. ⚠ The same statement was load-bearing in four non-doc places — a source
> comment, a conditional assertion in a crossos test, a per-target fixed name in the same test
> and a whole allowlist RULE in a gate — which is the reason this correction is recorded here
> rather than edited away: a degrade repeated often enough stops reading as a gap and starts
> reading as a design.
>
> **Touched at 6.6.5 (bite 5, not a sweep):** `docs/guides/cyrius-guide.md` gained a
> "raw syscall numbers are the most portable-LOOKING thing that is not portable" rule in the
> cross-platform section — three ordered rules plus the six x86 numbers cyrius deliberately
> leaves unrouted on ELF-aarch64, and the fact that a VARIABLE syscall number is rewritten by
> the chain too. It carries no derived count (the first draft quoted "58 rows", which is the
> very shape this ledger keeps catching). In the sibling `vidya/` repo, the language field
> note `fn_main_is_not_the_entry_point` was **corrected**: it had said cyrius has no auto-call
> for `main()`, which stopped being true at **v5.9.37** — eighteen minors of a field note
> stating the opposite of what the compiler does. ⚠ Review round 1 found the correction was
> **half-applied**: `field_notes/index.cyml`'s one-line summary of that same entry still read
> "fn main() isn't auto-called", so the corpus said both things at once. Fixed — and the
> general lesson is that an entry with an index summary is TWO statements of the same fact.
> Round 1 also added rule 4 to the guide's list (the `dup2` → `dup3` self-dup divergence) and
> the `#ifdef`-guarded-declaration half of rule 3, after `lib/yukti.cyr` was found declaring
> `SYS_STATFS = 43` under exactly that guard.
> Round 2 extended rule 3 again — to say which gate enforces it, over which trees, and that
> the compiler's OWN source (`src/backend/common/runtime.cyr`) was breaking the rule while
> the rule was being written. Round 2 also pinned the nine unshipped syscall families into
> `docs/development/roadmap.md`'s potential backlog: they had been documented only in an
> ARCHIVED issue, which is documentation, not a deferral. Three `vidya/` compiler gotchas
> were added (an x86-hosted cross compiler takes the HOST's arch `#ifdef` arm; a gate can
> have a positive control and still read green over an empty corpus; `assert_lte(f(), 0)`
> on a syscall wrapper accepts every failure).
>
> ⚖️ **Not re-verified at 6.6.5, and stated rather than implied**: the `vidya/` edits named
> above (plus round 2's three compiler gotchas) are the ONLY ones — that repo's per-minor
> structural refresh is a closeout item and
> was not run here (a first cut of this paragraph left the blanket "vidya/ was not touched"
> standing directly beneath a paragraph recording a vidya edit). The Tier 2–7 inventories
> below still carry their 2026-06 anchors, and the tier tables are approximate by
> construction — the rollup counts lag.

> **Touched at 6.6.6 (bite 5, review round — not a sweep):** `docs/guides/cyrius-guide.md`'s
> attribute-boundary paragraph was **corrected twice in one release**, which is the entry worth
> keeping. It first documented the boundary *exactly as shipped* — `(` accepted after all ten
> attribute names — and that shipped rule was itself wrong: `#io(fd) reads a byte`, a comment,
> still failed to compile. A doc that faithfully records a defective implementation reads as
> confirmation, which is why "the guide matches the code" is not a currency check. The
> paragraph now names the three names that end at `(` and says why `#assert` is one of them
> although its paren form is not syntax. A second paragraph was added for the PREPROCESSOR
> directive names (`#endif`, `#endplat`, `#host_only`, `#derive(…)`, `#@srcline`), where the
> same missing boundary was SILENT: `#endifoo note` closed a conditional and the skipped code
> was compiled in. `docs/audit/2026-09-03-security-audit.md`'s the file-marker forge (private visibility) bug entry gained the residual
> it had not recorded (a string literal could still mint a file-map span) plus the consumer-side
> fix and, explicitly, what remains as an argument from the grammar rather than a check.
> `docs/development/issues/archived/2026-09-19-lexer-attribute-prefix-swallows-comments.md`'s
> "Corrections" section gained two: the shipped boundary was too wide, and its own claim that
> the gate "covers all three mirror readers" was FALSE WHEN WRITTEN — and that false claim was
> the stated reason for declining the coverage the filing's acceptance asked for. One
> `vidya/` compiler gotcha added (`grep the SHAPE, not the name; a rule applied inline once is
> the tell`); no other `vidya/` file touched, and the per-minor structural refresh remains a
> closeout item.

> **Touched at 6.6.6 (bite 15, not a sweep):** `docs/guides/cyrius-guide.md`'s
> "the preprocessor reads it the same way" paragraph said *"the four line-oriented passes now
> share one state machine"* — true as written, and still an incomplete picture of the rule a
> reader takes from it, because MACRO EXPANSION is a FIFTH pass that is byte-oriented and had
> neither the string state nor a left word boundary: `"ID(5) literal"` lost two bytes of its
> own data and `myID(5)` called `my`. A paragraph for it was added beneath, including the one
> place a macro IS still expanded (inside a `#` comment) and why that cannot change what is
> compiled. The lesson is the same as the attribute-boundary entry above: a doc sentence scoped
> to the passes that were FIXED reads as a statement about the whole preprocessor.
> `docs/development/issues/archived/2026-09-19-cycc-exits-zero-after-a-short-output-write.md`
> gained four corrections, of which the load-bearing one is that the filing's own "grep
> `while (wgo == 1)`" recipe finds six of the ELEVEN sites. One `vidya/` compiler gotcha added
> (a test whose oracle lives in the same file the defect damages cannot fail).
>
> ⛔ **Corrected at 6.6.6 (bite 15d), one bite after it was written here:** the sentence above —
> "the one place a macro IS still expanded (inside a `#` comment) and why that cannot change what
> is compiled" — **was false**, and this file was one of six places asserting it. An expansion
> opened in a comment read forward to the matching `)` with no line bound, so `# TODO: fix M(`
> deleted every statement up to the next `)` and the program exited 0 with an empty stderr. The
> guide paragraph now says so, and the rule it states is the fixed one: an invocation that starts
> in a comment must close on that line. ⚠ The lesson to take is narrower than "the doc was
> stale": the doc faithfully recorded a justification that had been reasoned about and was wrong
> about the READ side of the operation, so re-reading the doc would never have caught it. Only
> running the shape did.
> **Touched at 6.6.6 (bite 18, not a sweep):** `docs/guides/cyrius-guide.md` gained a Windows
> **open-flag table** (the POSIX flag word → CreateFileW's `dwDesiredAccess` /
> `dwCreationDisposition` pair) and an **Environment / `getenv`** subsection, because both
> halves of that page had been describing a compiler that ignored `O_TRUNC`/`O_APPEND` and
> could not read its own environment variables. Both are documented with what they cost:
> the table names the two residual divergences that come out of ONE Win32 rule
> (`TRUNCATE_EXISTING` is refused without `GENERIC_WRITE`), and the env section carries the
> `cmd.exe` trap (`set VAR=1 & prog` puts a trailing space IN THE VALUE, so a correctly fixed
> `cycc.exe` reads exactly like the broken one). The review round added the
> `O_EXCL|O_NOFOLLOW` residual — `CREATE_NEW` resolves a final reparse point instead of
> refusing it, measured on real cass against the identical Linux source — to the guide and to
> `lib/syscalls_windows.cyr`, since the flag table is what a consumer will read before
> trusting sigil's keyfile pattern on Windows. ⚠ This entry exists because the bite's first
> cut edited the guide and did NOT stamp this ledger; nothing in `scripts/`, `tests/` or
> `programs/` enforces the stamp, so the only thing standing between a guide edit and silent
> ledger drift is remembering — which is exactly the failure this file is for.
>
> ⚖️ **Not re-verified at 6.6.6:** the tier tables and the "At a glance" anchors below still
> carry their 2026-09-08 v6.6.1 figures. cycc is **1,315,040 B** as of this bite
> (`docs/development/state.md` carries the live stamp); the 1,247,608 B anchor below is the
> v6.6.1 one and has not been re-tallied here.
> **Touched at 6.6.6 (bite 23, not a sweep):** `docs/guides/cyrius-guide.md` gained two
> corrections, both of things it already said that were not behaviour. (1) The CLI verb list
> had no `cyrius self` line at all, and nothing anywhere said which SOURCE `self` / `soak`
> compile — they named `src/main.cyr`, the x86-64 **Linux** fork, on every host, which on
> aarch64 and macOS COMPILES and yields a verdict about a compiler nobody ships. The verb is
> listed now, with the host → fork mapping and the fact that a missing fork is refused by
> name. (2) "`--emit-js` is **x86-Linux-only**" was documentation, not behaviour: elsewhere
> the CLI forked a compiler that does not know the flag, and that compiler ignored it, read
> its empty stdin and emitted a runnable binary which the CLI renamed over the `.js` and
> called OK (measured on real pi: exit 0, a 65,888-byte aarch64 ELF). The note now records
> what it does instead. ⚠ Neither is a new fact — both paragraphs describe the *intended*
> behaviour the code did not have, which is the class this ledger exists for: a doc that is
> right about intent and silent about what actually happens reads as verified. Both are now
> pinned by gates (`toolchain/self_host_src_per_target.sh`,
> `toolchain/emit_js_per_host_fork.sh`), so the doc and the behaviour move together. Since
> 6.7.15 (6.7.15's D38) every host's compiler carries the TypeScript front end, so the second
> gate pins `--target=js` RUNNING on every POSIX host and refused by name only on Windows —
> no longer refused off x86-64 Linux (the gate was renamed when it stopped pinning a refusal).
> No other tier was re-verified at 6.6.6 by this bite.

> **Touched at 6.6.6 (bite 24, not a sweep):** `docs/guides/cyrius-guide.md`, the same CLI
> verb list. (1) `cyrius capacity [--check] <src>` showed the source as REQUIRED; it is
> optional, and the no-argument default was the bare literal `src/main.cyr` — the x86-64
> Linux fork — so in a checkout on ARM or macOS it metered a compiler that host does not
> build and reported its table occupancy as the local one's. Corrected to `[src]` with a
> note on the host-fork default and its two fallbacks. (2) `cyrius pulsar` was **not in the
> verb list at all**, and nothing said it is an x86-64-Linux-HOST orchestrator — off that
> host it died on an exec with `error: cycc compile failed`, a message about the compiler
> for a problem about the verb. Listed now, with the constraint and the named refusal. ⚠
> Same class as bite 23's two entries: the list described a tool that was intended, not the
> one that ran, and a verb missing from a list is the quietest form of that. Both are pinned
> by gates (`toolchain/capacity_meters_host_fork.sh`,
> `toolchain/pulsar_is_x86_linux_host_verb.sh`) so the doc and the behaviour move together.
> One vidya entry was added (`field_notes/compiler/gotchas.cyml`, on a shape-detecting gate
> judging the fn you inline into); no other tier was re-verified at 6.6.6 by this bite.
> **Touched at 6.6.6 (bite 11, not a sweep):** `docs/guides/cyrius-guide.md`'s ESYSXLAT rule
> list gained a **rule 5** and a correction to rule 3. Rule 3 had ended at the yukti
> `SYS_STATFS = 43` finding; it now records that 6.6.6 gave the call the NAME it was missing
> (both Linux peers declare 137/138 with rows 137→43 / 138→44, Darwin 345/346, `sys_statfs` /
> `sys_fstatfs` wrappers) and that a consumer keeping its own aarch64 declaration still runs
> `accept()` — and now gets a `duplicate symbol … redefined with conflicting value` warning.
> Rule 5 is new ground for this section, which had only ever been about the syscall NUMBER:
> the STRUCT the call fills differs in **width** as well as offset — Darwin's `f_bsize` is
> uint32 with `f_iosize` packed above it, so `load64(buf + STATFS_BSIZE)` there returns
> `f_bsize | (f_iosize << 32)`, measured on ecb. `lib/syscalls_x86_64_agnos.cyr`'s
> "AGNOS-ONLY … `sys_statfs` exists NOWHERE else in this repo" note was rewritten as HISTORY
> rather than deleted: its reasoning was right and its own stated upgrade path was taken, so
> the note is now a record of a trigger that fired. `docs/api-surface.snapshot` regenerated
> (+8, now 5,234 — the review fix added the agnos peer's missing `sys_fstatfs`, which had
> shipped on four of the five peers and made a `CYRIUS_TARGET_AGNOS=1` build of portable
> source a hard compile error). In the sibling `vidya/` repo, one language field note was added
> (`routing_a_syscall_number_is_only_half_of_portability_the_struct_width_is_the_other_half`).
> ⚖️ Same caveat as 6.6.5: that is the ONLY `vidya/` edit — the per-minor structural refresh
> is a closeout item and was not run here.

## At a glance — inventory (anchors and bucket table re-derived 2026-10-06 at the v6.6.20 closeout)

**59 non-archived markdown files** (**579** including the archives — `git ls-files '*.md'`, an archive being any `archive/` or `archived/` path). The per-tier tables below track **48** of the 59; the other **11** are not tracked and were not re-verified at 6.6.20: `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md`, `SECURITY.md`, this file, the three `programs/cyrius-init-templates/*.md`, `keys/README.md`, `scripts/shims/README.md`, `scripts/macos-arm64-README.md` and one repro's `README.md`. *(This line read "~105 markdown files" from 2026-05-18 until 6.6.20 — a figure no derivation ever produced against the 57 / 59 the anchors carried.)* **Current-cycle anchors (2026-10-06, the v6.6.20 slot open = the v6.6.19 tag — ALL DERIVED)**: **376** registered check.sh shell gates (`sh scripts/check.sh --registry | wc -l`: **372** under `tests/gates/` in 8 buckets + 4 `scripts/` gates — three `*-gate.sh` and `differential-smoke.sh`; ~193 registered in `scripts/check.sh`, ~183 in the driver) · the v6.6.19 release gate GREEN (0 failed, 2 named agnos-parity SKIPs) · cycc x86_64 fixpoint **1,586,184 B** · `cycc-native-aarch64` **1,323,400 B** · **482 .tcyr** (197 in `crossos/`) · **106 lib/*.cyr** · **85** programs · heap **102 regions** (`heapmap.sh`) · api-surface **5,827** · reserved tokens **107** (26 statement + 79 `TOKNAME_BUILTIN` + 2 hand-listed builtins) · core toolchain **8,718,168 B**; installed bin **12,440,524 B** (the tagged 6.6.19 slot) · cross-OS ecb/ach/cass/pi `SELFHOST_OK` + `LIBTEST_OK` on real hardware (6.6.19 gate) · self_compile **923 ms** (6.6.19 gate) · **0** open issues / **473** archived · **2** open proposals / **34** archived · **59** non-archived markdown files (579 including the archives) · **0** dead internal links in live docs (38 inside archived / audit / CHANGELOG files, left as records). (**Prior anchors, 2026-09-08, v6.6.1**: check.sh **240 gates** · **144** shell gate scripts in `tests/gates/` (8 buckets) · cycc x86_64 fixpoint **1,247,608 B** · **301 .tcyr** (68 in `crossos/`) · **102 lib/*.cyr** · **84** programs · heap **102 regions** (gate-derived; a raw `grep` says 145 by also matching FREED markers — that miscount was made and caught inside this same sweep) · api-surface **5152** · reserved tokens **102** (26 statement + 76 builtin, disjoint) · core toolchain **6,893,216 B**; installed `~/.cyrius/bin` **10,249,873 B** · cross-OS ecb/ach/cass/pi `SELFHOST_OK` + `LIBTEST_OK` on real hardware · self_compile **731–734 ms** · **0** open issues / **387** archived · **3** open proposals · **57** non-archived markdown files (486 including the archive) · **31** dead internal links, all unresolvable-by-design. (**Prior anchors, 2026-08-07, v6.5.10**: check.sh **162 gates** · **41** shell gate scripts in `tests/` · cycc x86_64 fixpoint **1,141,792 B** · **260 .tcyr** (36 `vr01_`) · **99 lib/*.cyr** · **97** programs · heap **100 regions** · api-surface **4817** · cross-OS ecb/ach/cass/pi `SELFHOST_OK` + VR-01 `LIBTEST_OK` on real hardware · self_compile ~648-652 ms (⚠ 648-701 observed within one release — treat a single figure as noise) · **12** open issues / **299** archived. (**Prior anchors, 2026-08-03, v6.5.6**: check.sh 153 · cycc 1,133,440 B · 254 .tcyr · api-surface 4783 · 281 archived.) (**Prior anchors, 2026-07-23, v6.4.72**: check.sh 147 gates + QEMU boot · cycc x86_64 fixpoint 1,103,512 B · 251 .tcyr · 99 lib/*.cyr · 97 programs · heap 100 regions · highest SIMD builtin token 151 (`f32v8_dot`) · SIMD Phase 5 complete on all four backends (x86/aarch64/PE/cx) · cross-OS ecb/cass/pi `SELFHOST_OK` · self_compile ~620 ms.) (.63→.72 band: agnos GPU-syscall band **#82–#91** contiguous, bayan 1.2.1 f64 JSON round-trip, sandhi 1.9.1 getpeername fold, `cyrius coverage` project-`src/`-scope fix.) (**Prior anchors, 2026-07-12, v6.4.62**: check.sh 146 · cycc 1,103,568 B · 246 .tcyr · self_compile ~627 ms.) (**Prior anchors, 2026-07-10, v6.4.48**: check.sh 141 · cycc 1,091,000 B · 241 .tcyr · self_compile ~649 ms.) (**Prior anchors, 2026-07-09, v6.4.32**: check.sh 132 · cycc 1,077,592 B · 240 .tcyr · 98 lib/*.cyr · self_compile ~616 ms.) (**Prior anchors, 2026-07-06, v6.4.10**: check.sh 130 · cycc 1,057,568 B · 227 .tcyr · self_compile ~561 ms.) (**Prior anchors, 2026-06-28, v6.3.0**: check.sh **100/100** gates + QEMU boot gate · **192 .tcyr** · **98 lib/*.cyr** modules · cycc x86_64 **1,075,136 B** · cross `cycc_aarch64` 627,376 B / `cycc_win` 851,968 B / `cycc-native-aarch64` 947,280 B · api-surface **4352**.) Bucket counts:

| Bucket | Count | What it means |
|---|---|---|
| ✅ **Fresh — re-verified at 6.7.9 (2026-10-12 sweep)** | 19 | Tier 1: `README.md`, `cyrius-guide.md`, `faq.md`, `tutorial.md`, `editor-integration.md`, `stdlib-modules.md`, `stdlib-reference.md` (coverage: see its row), `size-comparisons.md`, `docs/benchmarks.md`, `platform-status.md` · Tier 2: `architecture/cyrius.md`, `package-format.md` · Tier 3: `dev-tools-linux.md`, `lib-tls-contract.md`, `threat-model.md`, `benchmark-regimes.md`, `crash-localization.md` · Tier 4: `fncall-abi.md`, `struct-packing.md`. |
| ✅ **Fresh — re-verified at 6.6.20** | 14 | Tier 1: `CHANGELOG.md`, `CLAUDE.md`, `VERSION`, `BENCHMARKS.md`, `ecosystem.md`, `api-surface.snapshot` · Tier 3: `state.md`, `roadmap.md`, `roadmap_6.md`, `roadmap-future.md`, `completed-phases.md`, `cycle-discipline.md`, `ecosystem-migration-6.6.18.md` · Tier 4: ADR-003. |
| 🟡 **Stale in part — refresh in place** | 0 | None (the three 6.6.20 rows — `platform-status.md`, `architecture/cyrius.md`, `threat-model.md` — re-verified 2026-10-12). |
| 🟠 **Read-through outstanding** | 0 | None (`stdlib-reference.md` re-counted 2026-10-12; its tables stay curated, not exhaustive — see its row). |
| 🔵 **Evergreen / not re-verified at 6.6.20** | 5 | ADR-001/-002/-004/-005/-006. |
| 🗄 **Historical, kept in place** | 0 | The five moved to `docs/development/archive/` on 2026-10-08 (the per-release migration notes consolidated into `ecosystem-migration.md`). |
| 📄 **Point-in-time, not refreshed** | 7 | The 4 active audits (Tier 5) and the 3 open proposals (Tier 6), re-derived 2026-12-25. The security ledger beside the audits is kept current. |
| 📦 **Archive — frozen by design** | 520 at 6.6.20 | `docs/development/archive/` (**14**, re-derived 2026-12-25; 8 at 6.6.20) + `docs/development/issues/archived/` (**473** at 6.6.20) + `docs/development/proposals/archived/` (**46**, re-derived 2026-12-25; 34 at 6.6.20) + `docs/audit/archived/` (**5**). |
| ❓ **Open strategic question** | 0 | None. |

Counted from the per-tier tables below at 6.6.20 (44 table rows + 5 point-in-time files; `VERSION` and `api-surface.snapshot` are rows but not markdown). *(Until 6.6.20 this table was the 2026-06-04 sweep's — ~39 fresh, an archive of 41 issues and 3 proposals — under a heading that called it current.)*

**Why now**: doc-health convention adopted at v5.10.34 alongside the sandhi 1.3.2 TLS unblocker. The cyrius doc tree has been actively maintained (CHANGELOG is canonical per CLAUDE.md, state.md refreshes every release, vidya sync at every minor closeout) but the *aggregate* currency has no surface — this file is that surface.

**2026-06-04 sweep notes** (v6.0.62, multi-agent): 8 parallel auditors swept the user-facing + reference tiers (point-in-time docs — issues / proposals / audit / archive / CHANGELOG / state.md — excluded by design). **~70 objective currency fixes landed** across ~20 docs (versions/sizes → v6.0.62 / 906 KB; binary-name purge; counts: programs 59/68 → 80, gates 79 → 85, .tcyr → 157, module counts; mabda git-dep → folded; 6 broken `docs/guides/` relative links). Two empirically-disproven "Known Limitations" removed from the guide (negative literals + mixed `&&`/`||` — both verified to compile/evaluate). **Cross-cutting pattern**: the phantom `cycc → cyc` rename (never happened — `cycc` is permanent) + the wrong `cc3 → cycc @ v5.0.0` chain (correct: `cc3 → cc5 @ v5.0.0`, `cc5 → cycc @ v6.0.0`) appeared in 7+ files — all corrected; forbidden literal `cc5_*` binary names purged. The P1 structural gaps + P2 prose items (see the 🟠/🟡 buckets) are **FLAGGED, not edited** — they need human-led rewrites or a benchmark re-run, routed to the vidya/follow-up pass. **Source-level finding (out of doc scope, surfaced for fixing) — RESOLVED .72**: `lib/tls_native.cyr`'s header previously said "v6.0.10 SCAFFOLD / every fn returns NOT_IMPLEMENTED" despite being a real client+server implementation. The header was corrected 2026-06-04 and rewritten again in .72 to describe the IMPLEMENTED 1.3 stack, the three KNOWN-HOLE public fns, and the IN-PROGRESS 1.2 backport (record layer .72, PRF/key schedule .73). No longer a misleading comment.

**2026-05-18 sweep notes**: dedicated doc-health pass (not a normal release-bump touch) explicitly read-through of the 8 🟠 carryovers from the 2026-05-17 sweep + verification of bench infrastructure shape. Sweep retired 7 of 8 carryovers (the 8th, migration-strategy.md, deferred to v6.0.0 doc-pass per user direction). Three classes of finding:

1. **Mostly accurate, needed naming refresh** (4 docs): `process-notes.md` / `crash-localization.md` / `architecture/cyrius.md` / `architecture/package-format.md` had `cc3` / `cyrius.toml` references that pre-date the v5.0.0 binary rename and the v5.5.x manifest rename. Light frontmatter notes added documenting the renames + pointer at canonical-current docs. `module-manifest-design.md` got mechanical `cyrius.toml` → `cyrius.cyml` sed across 11 occurrences; rest of the doc remains canonical schema reference.

2. **Bench infrastructure orphan** (2 docs): `docs/benchmarks.md` and `docs/development/benchmarks.md` were pointing at each other as authoritative — but the actual auto-gen 3-tier bench system (`scripts/bench-history.sh` + `BENCHMARKS.md` at repo root + `bench-history.csv` history) had been live since v5.7.x with the doc pointers never updated. Fix: `docs/benchmarks.md` now points at `/BENCHMARKS.md` as canonical-current; `docs/development/benchmarks.md` got a historical-frontmatter clarifying it's bounded to the v5.6.x perf arc only. Re-ran `bench-history.sh` to refresh the auto-gen file against v5.11.63 — and the new run caught a **+65.2 % self_compile regression vs 2026-04-18 baseline** (244 ms → 404 ms). To investigate as its own slot.

3. **Accurate-as-is** (1 doc): `ffi/struct-packing.md` — agent-assessed STILL-ACCURATE and grep-verified (fncallN ABI unchanged since v5.4.13 landing).

4. **Defer-to-v6.0.0** (1 doc): `docs/development/migration-strategy.md` — frozen at v5.7.39 Wave snapshot; most Wave work has shipped piecemeal (niyama fold v5.9.0, sandhi 1.3.3 v5.10.34, bayan/ganita carve in flight). User direction: refresh at v6.0.0 cycle-open when v5.x → v6.x migration story itself needs codification, not in this sweep.

Also closed: 1 issue filing (commandress papercut → archived) from the .60-.63 ship arc.

**Prior sweep (2026-05-17, v5.11.59)**: ledger lagged 9 patches behind reality; brought rows current to v5.11.59. Iron-boot papercut 4-slot arc fully closed (.56-.59) + DCE-aware reachability filter cross-arch (aarch64 gained full DCE for the first time). cycc-size claims refreshed 823 KB → 875 KB.

**Prior sweep (2026-05-13, v5.11.42 → v5.11.50)**: ledger lagged 13 patches behind reality; brought rows current to v5.11.42 + caught proposals/archived/ miscategorization. v5.11.50 added cap-drift + doc-size programmatic gates.

---

## Tier 1 — Structural docs (root + `/docs` root)

> Re-derived 2026-10-06 (v6.6.20). **Last touched** is `git log -1` at the 6.6.20 slot open or this
> sweep's commit; **Status** says what was re-verified, not what was assumed.

| File | Last touched | Status | Action |
|---|---|---|---|
| `README.md` | 2026-12-25 | ✅ Fresh (figures re-derived 6.8.4; *Caps + heap* dated 6.7.21) | The compiler, cross, LSP and toolchain sizes from 6.8.4's tree as the installer stages it (cycc 2,981,520 B, 20,005,488 B for the core toolchain with five cross-compilers), 1,017 `.tcyr` / 657 crossos / 32 fuzz / 27 bench, 778 gates in 9 buckets, 6,996 API fns, 114 heap regions; riscv64 in the first paragraph, the architectures, the test and compiler rows and the tree. The reserved-word table is 6.7.22's integration's; the feature list runs through 6.7.23. *Caps + heap*: cx's code buffer is 4 MiB since 6.7.12, not 512 KB; the rest of that paragraph was not re-read. 2026-12-25: *Architectures* has riscv64 as a native target and the bare-metal images. |
| `CHANGELOG.md` | 2026-12-15 | ✅ Fresh | **Source of truth per CLAUDE.md.** Through **6.7.21** (its entry ~14,500 lines: 34 lane sections as the lanes drafted them). |
| `CLAUDE.md` | 2026-12-24 | ✅ Fresh (facts checked claim by claim against 6.8.3; the rules are the user's and were not audited, six lines of them changed on the user's word) | With the user's leave: rv as the fifth host, the riscv64 files, the module lists of `lex/`, `pp/`, `x86/` and `common/`, gate steps 3b and 3c, `offsetof` contextual, what `verify-store.sh --restore` rewrites and what `cyrius deps` does with a hand-staged cache. |
| `VERSION` | 2026-12-15 | ✅ Fresh | `6.7.21`. Single source of truth; bumped only by `scripts/version-bump.sh`. |
| `BENCHMARKS.md` (root) | 2026-12-15 | ✅ Fresh | Auto-generated by `scripts/bench-history.sh` at every release gate (6.7.21: self_compile 442 ms). |
| `docs/guides/cyrius-guide.md` | 2026-12-25 | ✅ Fresh (re-verified 6.7.9) | 136 headings, every anchor resolves; 6.7.x contradictions in older sections corrected (multi-value returns, argument limits, `dyn`, defaults / named arguments, the bounds mode); the typed-errors table names `lib/bayan.cyr`. `guide_examples_compile`, `manifest_key_inventory`, `bounds_mode_checked`, `dyn_checked`, `global_redeclaration_one_definition` green. Still carries pre-6.7 "before vX" notes — which toolchains count as supported is the user's call. No table of contents. 2026-12-23: *Targeting riscv64 Linux* added and every list of targets checked for riscv64; the rest was not re-read. 2026-12-24: *Targeting riscv64 Linux* rewritten for the release that ships it, its example run on riscv64, aarch64, x86_64 and cx, and every list of targets checked for riscv64 again. Every host runs the whole corpus, where it said that `tests/tcyr/crossos/` alone runs off this machine. 2026-12-25: the install on a riscv64 machine, and riscv64 kernel images; both run. |
| `docs/guides/tutorial.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | Every step run as written (`cyrius init`, build, run, test); the bootstrap comment says what `bootstrap.sh` builds. 2026-12-24: `--riscv64` and `--win` beside `--aarch64`; riscv64 in the SIMD sentence. |
| `docs/guides/faq.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | Every example compiled and run with 6.7.9; answers predating 6.7.x corrected; it quotes no volatile size or timing figure. A top-level `return` is listed as a syntax error again: 6.7.11 refuses it (`return outside a fn body`, the user's decision 2026-10-13); 6.7.9 compiled it, so the 6.7.9 sweep had removed the line. 2026-12-24: riscv64 in the SIGILL answer, among the targets, and beside aarch64 on `f64_exp` and its kin. |
| `docs/stdlib-modules.md` | 2026-12-24 | ✅ Fresh (re-derived 6.8.1) | 115 `lib/*.cyr` + the `lib/unicode/` modules, each listed once; refresh when a module is added or removed. 2026-12-24: riscv64 in the SIMD row. |
| `docs/stdlib-reference.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | Every module has its section and every documented signature matches `lib/` (0 mismatches); the 6.7.x additions documented. The tables stay curated: 744 of 1,819 first-party public symbols are untabulated (simd, str, chrono, async, hashmap, net, the raw syscall wrappers) — `docs/api-surface.snapshot` is the exhaustive list. 2026-12-24: riscv64 beside aarch64 in the struct layouts, the calls Linux issues and the `getrandom` numbers, from `lib/syscalls_riscv64_linux.cyr`. |
| `docs/benchmarks.md` | 2026-10-12 | ✅ Fresh (re-verified 6.7.9) | Pointer hub for the three bench surfaces; its current figures come from the recorded bench history. |
| `docs/ecosystem.md` | 2026-12-18 | ✅ Fresh (verified 6.7.22) | The 13 fold rows (12 folds; bayan ships two files since 6.7.22) name what each fold is tagged at (`fold_table_matches_vendored` gates the versions); the 6.7.20 – 6.7.21 fold record corrected 2026-12-15. |
| `docs/guides/editor-integration.md` | 2026-12-23 | ✅ Fresh (server section re-verified 6.7.16) | Matches what `programs/cyrius-lsp.cyr` implements: every cyrius extension, each diagnostic at its column on the URI of the file it names, and (6.7.16) each project file checked through its unit — how the unit is chosen, `[lsp] skip`; covers Neovim. The `cyrius-plugins` marketplace claims were not checked (another repo). 2026-12-23: riscv64 in the note-mode row. |
| `docs/size-comparisons.md` | 2026-12-25 | ✅ Fresh (self-host figures re-measured 6.8.4) | The self-host section (compiler, five cross-compilers, toolchain, `bin/`, growth) re-measured on 6.8.4's tree as the installer stages it; the Linux exit42 rows re-measured at 6.7.23 (4,520 / 704; aarch64 65,960 / 752 B), the PE row too (1,536); the other toolchains' rows are 6.7.9's. 2026-12-24: riscv64 among the machines the fixpoint is checked on and among the SIMD emitters. The x86_64 exit42 rows and the PE one are the same at 6.8.4 (4,520 / 704 / 1,536). |
| `docs/platform-status.md` | 2026-12-25 | 🟡 Figures fresh (6.7.23), rows re-read at 6.7.9 | The two compiler sizes re-measured at 6.7.23 and the 6.7.23 gate's four-host result cited; the rows' other claims were last re-read against the tree at 6.7.9 (later releases edited rows in place). 2026-12-23: the riscv64 row and the fifth host `rv` written from runs at `55605fd30`. 2026-12-24: the riscv64 row rewritten (shipped as a cross target), riscv64 among cxvm's hosts and the SIMD backends, from runs at `ed80eee38`. 2026-12-25: the riscv64 row, the bare-metal row's riscv64 part and `rv`'s line, for 6.8.4. |
| `docs/api-surface.snapshot` | 2026-12-15 | ✅ Generated | 6,730 lines. Regenerated by `cyrius_api_surface`; gated in `check.sh`. |
| `webpage/` | 2026-12-27 | ✅ Fresh (written at 6.8.4) | The website: `index.html`, `tour.html`. Its figures and version are written by hand; `webpage/README.md` lists what a release has to update. |

---

## Tier 2 — Architecture (`docs/architecture/`)

| File | Last touched | Status | Action |
|---|---|---|---|
| `cyrius.md` | 2026-12-25 | ✅ Fresh (re-verified 6.7.9) | The source layout matches `src/` (forks, `frontend/`, `backend/`, `common/`); the bootstrap text says what cybs builds (gen1, then gen2 == `build/cycc`). 2026-12-23: the riscv64 row, driver and backend; the TypeScript front end is in every compiler but `cycc_cx`. 2026-12-24: riscv64 is ✅ in both scopes, and `rv` is among the cx row's hosts. 2026-12-25: a release runs on a riscv64 machine. |
| `package-format.md` | 2026-10-12 | ✅ Fresh (re-verified 6.7.9) | Against `cbt/` (the `cyrius.cyml` keys, distlib, the lock); `package` described as what it does (it compiles; no `.ark` writer exists). |

---

## Tier 3 — Operational / Development (`docs/development/`)

> **Important framing**: state.md + roadmap.md + completed-phases.md form the **canonical operational surface**. CLAUDE.md delegates volatile state to state.md, and roadmap.md is the slot-pinning artifact. These three rotate every release; everything else in this tier rotates per-need. **`handoff.md` is archived (2026-10-06)** — there is no separate handoff file any more; state.md is the handoff.

| File | Last touched | Status | Action |
|---|---|---|---|
| `state.md` | 2026-10-08 | ✅ Fresh | 6.7.6 SHIPPED (tag `722bba93`); the consumer census rows are gone (CLAUDE.md top rule) — a Consumers row says where consumer state lives instead. |
| `roadmap.md` | 2026-12-23 | ✅ Fresh (rotated) | v6.8.x's file since 6.8.1's close: the order after 6.8.1 (the user, 2026-12-23), the RISC-V plan and the stdlib review moved in from roadmap_6.md; v6.7.x's shipped plan moved out to `archive/2026-12-23-roadmap-v6.7.x.md`, the rules of it that still hold kept under *Standing notes*. Before it: rewritten 2026-10-08. |
| `roadmap_6.md` | 2026-12-23 | ✅ Fresh | The placed arcs of 6.x, each sequenced from roadmap.md; the active minor's sections moved out. Five stale rows corrected against the code in the 6.x review of 2026-12-23, among them `net.cyr` §4 (premise-check first). |
| `stdlib-review.md` | 2026-12-23 | ✅ Fresh | The stdlib review's inventory (6.8.1, phase S0), and S1 as scoped on 6.8.1: 13 units, which findings still hold, four questions for 6.8.3's round. Its tables are `programs/dev/stdlib_inventory.cyr --write`'s; each phase of the arc writes them again at its open and its close. |
| `roadmap-future.md` | 2026-12-23 | ✅ Fresh | rv32 bare metal and the debug-info row brought up to date in the 6.x review. Before it (2026-10-08): shipped rows deleted rather than struck; `#phf` added from the archived const-eval proposal. |
| `completed-phases.md` | 2026-10-08 | ✅ Fresh | v6.7.x section (6.7.0–6.7.6); the v6.5.x close corrected to .73; v6.6.x / v6.7.x rows in the per-minor table. |
| `cycle-discipline.md` | 2026-12-24 | ✅ Fresh | The closeout checklist + ledger. 2026-12-24: step 4 names five hosts, as `scripts/release-gate.sh` runs them. |
| `ecosystem-migration.md` | 2026-10-08 | ✅ Fresh — new | The consolidated consumer migration guide (pin-move procedure + per-release changes 6.6.0 → 6.7.6); replaces the three per-release notes. |
| `dev-tools-linux.md` | 2026-12-25 | ✅ Fresh (6.7.16) | Tools and commands checked to exist and run; the CI runner list and the cass staging path corrected (6.7.9). 6.7.16: every package the gates need, measured over the gate-run files (gcc, clang, parted, mtools, edk2-ovmf, cpio, diffutils, git, tar, gzip added; Arch's `xxd` is `tinyxxd` or `vim`), `RG_SKIP_ALLOW` empty, no consumer checkout needed. 2026-12-19: `qemu-system-aarch64`, `rustup` and an installed cyrius older than 6.6.4 added, each needed by a gate (found setting up a second machine). 2026-12-23: *riscv64* — qemu-riscv64, `llvm-mc`, the board and its leg; its commands were run, the leg was not. 2026-12-24: *riscv64* starts from the shipped compiler and `cyrius run --riscv64`; the corpus counts measured again. 2026-12-25: the riscv64 archive and a riscv64 kernel image, their commands run; every tool of the check loop is on anshan. |
| `benchmark-regimes.md` | 2026-10-12 | ✅ Fresh (re-verified 6.7.9) | Matches the bench scripts; one figure's arithmetic corrected. Extend it when a measurement regime changes (a gate requires the file). |
| `lib-tls-contract.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | Against `lib/tls*.cyr` and the 6.7.x CHANGELOG TLS entries. 2026-12-24: `sendto`'s number on riscv64. |
| `threat-model.md` | 2026-12-24 | ✅ Facts re-checked 6.7.9 | Stale facts corrected only — not a security review. Its framing (compiled source as untrusted input, `cyrius audit` before every commit) differs from CLAUDE.md's security rule; reported to the user, neither file changed. 2026-12-23: riscv64 in the set-id and PIE rows. 2026-12-24: riscv64 hardware in the supply-chain row. |
| `crash-localization.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | The `CYRIUS_SYMS` mechanism and its commands checked. 2026-12-24: riscv64 writes the dump too. |
| `archive/` | 2026-10-08 | 📦 Archived | 2026-10-08 audit moved here: `migration-strategy.md` (the v5.7.39 Rust-port wave plan), `ecosystem-migration-6.6.2.md` / `-6.6.13.md` / `-6.6.18.md` (consolidated into `ecosystem-migration.md`), `module-manifest-design.md` (its non-goals — no lock file, no transitive deps — contradict today's manifest; the guide and `architecture/package-format.md` are current), `benchmarks.md` (the v5.6.x arc), `process-notes.md` (pre-v5.0.0 journal). |

---

## Tier 4 — ADRs (`docs/adr/`)

8 ADRs. Re-read pass quarterly; ADRs document decisions, not status.

| File | Last touched | Status | Notes |
|---|---|---|---|
| `001-assembly-cornerstone.md` | 2026-09-08 | 🔵 Evergreen | Foundational principle. |
| `002-everything-is-i64.md` | 2026-07-06 | 🔵 Evergreen | Carries the SIMD-vector and float exceptions (its §2 and the closing note) — the distinction this ledger used to ask for is written. |
| `003-fixed-heap-layout.md` | 2026-12-24 | ✅ Re-derived 6.6.20 | Its layout summary was five relocations stale (input_buf at 0x0, tok_names at 0x60000, output_buf in-heap, heap top 0x5E1D000, fn ceiling 32,768); re-derived from `src/main.cyr`'s HEAP MAP (HEAP-11). The map wins. 2026-12-24: the band at 0x41A000 is free on every driver since 6.7.12; it said that cx's code lies in it. |
| `004-convention-based-dispatch.md` | 2026-04-05 | 🔵 Evergreen | Foundational; v6.7.x's traits ADR will amend it or sit beside it (roadmap_6.md § v6.7.x). |
| `005-two-step-bootstrap.md` | 2026-06-28 | 🔵 Evergreen | Bootstrap chain principle. |
| `006-registry-sovereignty.md` | 2026-05-05 | 🔵 Evergreen | Sovereignty pattern. |
| `007-traits.md` | 2026-10-11 | Not re-verified here | The static traits of 6.7.0 and `dyn`. The row was missing until 2026-12-23. |
| `008-riscv64-target.md` | 2026-12-25 | ✅ Fresh (6.8.4) | Says of each decision whether it is the user's or an agent default. Its table is what riscv64 does not have after 6.8.4's native release and bare-metal target; refresh it when a row ships. |

---

## Tier 5 — Audits (`docs/audit/`)

Periodic audit reports; per-audit timestamped (don't refresh in place — supersede with a new audit doc, or append a finding with its CVE id).

**4 active**, the security ledger, and **5 archived** (`docs/audit/archived/`), re-derived 2026-12-25. *(This section read "0 active" from 2026-06-09 until 6.6.20, while three active audits accumulated.)*

| File | Status |
|---|---|
| `2026-10-08-security-ledger.md` | Not an audit: the list of every ledger id, and the one place in `docs/audit/` that names the next free one. Kept current: the commit that spends an id moves it. |
| `2026-10-22-security-audit.md` | The last full audit (6.7.17, repaired in 6.7.18): `CYRIUS-2026-0038` – `0050`. Ids found after it, from `0051` on, are appended to it or stand in the ledger. |
| `2026-09-03-security-audit.md` | Full audit at cycc 6.5.45 (no ledger id: all withdrawn as bugs); the ids spent from then to the next audit are appended to it, through **CYRIUS-2026-0037** (fixed in 6.7.17). |
| `2026-07-27-security-audit.md` | Full audit at cycc 6.4.82 (CYRIUS-2026-0005 … CYRIUS-2026-0006; the file_write_atomic temp item (withdrawn) / the codesign shell-concatenation item (withdrawn) withdrawn). |
| `2026-06-10-deep-dive-review.md` | Deep-dive review at cycc 6.1.31 (… the silent broken-input bug). |
| `archived/` (5) | 2026-04-13 security audit, 2026-05-01 pre-5.8.0, 2026-04-26 stdlib fn collisions, 2026-04-27 cx direct-emit inventory, 2026-05-11 zero-call stdlib — all with completion banners. |

---

## Tier 6 — Issues + Proposals (`docs/development/issues/`, `docs/development/proposals/`)

Open issues are tracked artifacts (filed by consumers or internal observation). Archived when resolved.

**Re-derived 2026-10-06 (v6.6.20).** *(This section had listed the June 2026 open set — seven files, every one long since archived — until then.)*

- **Open issues: 24** (re-derived 2026-12-25; the queue by placement is in state.md and `issues/README.md`) — beside them `issues/` holds `README.md`, `archived/` (**1419** files) and `repros/` (binary + source repro storage, not tracked filings).
- **Open proposals: 3** (re-derived 2026-12-25) — `2026-12-23-efficiency-from-the-seed-to-the-libraries.md`, `2026-12-23-one-value-record-and-one-type-reader-for-expressions.md` and `2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md`, each placed in roadmap.md § *The line after 6.8.1*. **46** archived, 6.8.4's bare-metal riscv64 target the newest.
- *(2026-10-08: superseded — the backlog IS `issues/` now, one file per item; the roadmap carries placements and links.)* Out-of-scope finds lived in roadmap.md's *Potential backlog* (re-triaged at 6.6.20), not as issue files.

Per the `feedback_close_to_archive_issues` memory pin: re-opens are a `git mv` back, not a re-file.

---

## Tier 7 — FFI / Reference (`docs/ffi/`)

| File | Last touched | Status | Notes |
|---|---|---|---|
| `fncall-abi.md` | 2026-12-24 | ✅ Fresh (re-verified 6.7.9) | Against today's codegen: the by-value copy (6.7.7), 9–16 B results as a pair, the cx vector band; probes on x86 / aarch64 / cx / PE. A >16 B struct result through `fncallN` is not refused (filed). 2026-12-23: the riscv64 row, from the emitter and a probe under qemu. 2026-12-24: riscv64's registers for results and vector parameters, and aarch64's two-value pair, which is `x0:x2`, from the emitters and a probe on x86_64, aarch64, riscv64 and cx. |
| `struct-packing.md` | 2026-10-12 | ✅ Fresh (re-verified 6.7.9) | Rewritten to the CURRENT layout rule (verified by `sizeof` / offset probes); B7 packed narrow fields is 6.7.10 work and is not documented yet. |

---

## Tier 8 — Archive (`docs/development/archive/`, `docs/development/issues/archived/`, `docs/development/proposals/archived/`)

| Path | Count | Status |
|---|---|---|
| `docs/development/archive/` | 14 (2026-12-25) | 📦 Frozen — historical (cyml-format, module-manifest-design, migration-strategy, process-notes, the v5.3.0 emitter, the v5.6.x and 2026-04 benchmarks, 2026-04 aarch64 stdlib, lsp-claude consolidation, the 2026-10-02 6.6.x-tail sequencing memo, the ecosystem-migration notes of 6.6.2, 6.6.13 and 6.6.18, the v6.7.x roadmap) |
| `docs/development/issues/archived/` | 473 | 📦 Frozen — resolved issues |
| `docs/development/proposals/archived/` | 46 (2026-12-25) | 📦 Frozen — shipped or closed proposals |

Leave alone unless they need re-classification (e.g., something archived prematurely surfaces again).

---

## Refresh procedure

When docs are touched:

1. Find the affected row in the relevant tier table.
2. Update **Last touched** to the new date.
3. Update **Status** if the bucket changed.
4. Update **Action** if the next step changed.
5. If a doc moved or was archived, update its row.
6. Re-anchor "Last refresh" date in the header.

When the bucket counts at the top drift by more than ~3 in any cell, refresh the at-a-glance table.

This file's refresh cadence is **opportunistic** (touched when other docs are touched), not periodic.

---

## What this file is NOT

- Not a substitute for [`development/state.md`](development/state.md) (which holds cross-repo cycle / pin / sweep state).
- Not a CHANGELOG (which records what shipped, not what's stale).
- Not a TODO list (open work for the project lives in [`development/roadmap.md`](development/roadmap.md)).
- Not a per-doc review log (this is the ledger of where each doc stands, not the per-doc reasoning).

---

## Forward doc-policy commitments

Items that are *scheduled* doc decisions, not stale state. Surfaced here so they aren't forgotten when the trigger date arrives.

| # | Commitment | Trigger | Source | Notes |
|---|---|---|---|---|
| 1 | **Vidya sync per minor closeout** — `vidya/content/cyrius/*.cyml` (language, field_notes/{compiler,language}, implementation, types, dependencies, ecosystem) refreshed at every minor closeout per CLAUDE.md "Closeout Pass" step 11. Vidya entries reference cc-binary-name + version + non-obvious gotchas surfaced in the minor. | Every minor closeout | [`CLAUDE.md`](../CLAUDE.md) "Closeout Pass" §11 | Manual — `version-bump.sh` doesn't touch vidya. Cross-check version refs every closeout: vidya files saying `cycc 5.4.x` / `cycc 5.8.x` should match current VERSION (the historical `cc3 4.8.5`-style refs hold pre-v5.0.0 anchor context). |
| 2 | **Periodic security audit** — full source scan for vulnerable patterns (sys_system / READFILE / bounds-check gaps / etc.) before major releases or after significant surface change. | Before each major release; cycle audit every 2-3 minors | [`CLAUDE.md`](../CLAUDE.md) "Security Audit Process" | **Current (re-derived 2026-10-06):** the last full audit is `docs/audit/2026-09-03-security-audit.md` (cycc 6.5.45), with every CVE spent since appended to it through CYRIUS-2026-0028; the next free id is 79; 6.6.20's closeout ran the §9 re-scan as one of its audit passes. *History, as this cell read before:* Last full audit: 2026-04-13 + 2026-05-01 (pre-5.8.0). v5.11.41 shipped the missing-cld bug hardening + v5.11.65 the compiler heap guard-page gap mangle-path guard piecemeal. **TRIGGER PASSED**: the pinned "before the v6.0.0 cut" full audit did NOT run as a standalone artifact — v6.0.0→.3 shipped (rename + two codegen P1s + deps-lock fix) without it. **RESOLVED (leader, ~late May 2026):** the full audit WAS run ~2 weeks before the 2026-06-07 closeout — the prior "overdue / never ran" note here was stale (the artifact is not under cyrius's own `docs/audit/`, so it was filed at the ecosystem level, not this repo). The v6.0.91 closeout ran only the §9 *quick* re-scan (clean: no new vulnerability class in .88–.90; byte-array peephole bounds-checked — pass-1 cap + per-arch disp caps), which is all the closeout calls for. NOT overdue. **Separate, still open:** vidya `dependencies.cyml` dep catalog is stale beyond this cycle (sigil listed 2.9.3 vs current 3.7.7) — a fuller vidya refresh than the per-closeout gotchas add is its own task. |
| 3 | **API surface snapshot regeneration** — `docs/api-surface.snapshot` regenerated as part of `check.sh`; gate fails if drift. | Every release | `cyrius_api_surface` binary; gate in [`scripts/check.sh`](../scripts/check.sh) | Already automated; included here for visibility. |

---

*Initial scaffold: 2026-05-10 (v5.10.34). First full stale sweep: 2026-05-13 (v5.11.42 — caught 13 patches of drift, 3 archived issues miscategorized as open, 2 untracked proposals, 1 untracked doc, 1 new audit, +19 archived issues, retired v5.12.x ADR-008 reference, v6.0.0 audit re-pin) + proposals-archive pass (caught 3 already-shipped proposals miscategorized as open). Second sweep: 2026-05-13 (v5.11.50 — doc-currency programmatic gates landed). Third sweep: 2026-05-17 (v5.11.59 — iron-boot 4-slot arc fully closed; +8 archived issues; +2 open proposals (kriya M2 v6.x targets); cycc-size refresh 823 KB → 875 KB across Tier 1 docs after the +52 KB drift past the ±50 KB currency gate). Fourth sweep: 2026-05-18 (v5.11.63 — .60-.63 commandress papercut absorber band CLOSED + dedicated doc-health read-through retiring 7 of 8 🟠 carryovers; bench-infrastructure orphan finding: `BENCHMARKS.md` auto-gen system was live since v5.7.x but doc pointers sent readers at frozen v5.6.x narrative instead; pointers fixed + fresh bench run caught +65 % self_compile regression vs 2026-04-18 to investigate; only `migration-strategy.md` remains 🟠 (deferred to v6.0.0 doc-pass per user direction)). Refresh in place when docs are touched.*
