# Cyrius Issues — How to File

Active issue reports live here. Resolved items move to
[`archived/`](./archived/) — don't read archived/ looking for how
to file, read this.

## What belongs here

> ⭐ **This directory IS the backlog** (user, 2026-10-08: "issues that are backlogged should have issue/ filed, not
> sit in the roadmap"). Every backlogged bug, gap or stdlib ask — found by a consumer, a fold, a release lane or a
> closeout — is its own file here with a repro and a `**Placement:**` line. `roadmap.md` names placements and links
> to these files; it never carries an item's text. ⚡ **A find that can be repaired faster than this file could be
> written is repaired when found instead** (user, 2026-10-09) — its own commit and regression row; file only what
> cannot be done that fast.

- **Consumer-reported bugs** — misleading errors, silent
  truncation, crashes, perf regressions found while porting or
  building a real project against Cyrius.
- **Stdlib surface recommendations** — "we keep re-rolling this
  twelve-line loop, should it be in `lib/*.cyr`?". See
  [`archived/stdlib-math-recommendations-from-abaco.md`](./archived/stdlib-math-recommendations-from-abaco.md)
  for the canonical example of a well-formed recommendation doc.
- **Design-gap reports** — a language or compiler behavior that
  worked around in consumer code with a clear stopgap, where the
  fix belongs in Cyrius.

## What doesn't belong here

- **Feature wishlists without a consumer stopgap.** Speculative
  language extensions go on the watching list in
  `docs/development/roadmap-future.md`, not here. The bar for an issue is: *someone
  is working around this in production code right now.*
- **One-line questions.** If it fits in a chat message, don't
  file it.
- **Upstream tool bugs.** If the bug is in GNU `ld`, `objdump`,
  the kernel, or libc — file it upstream. Cyrius issues are for
  Cyrius-side bugs.

## How to file

Create `docs/development/issues/{short-slug}.md`. Use
kebab-case. Include the consumer name if it's a specific
project (e.g. `bote-cirlf-injection.md`,
`abaco-mulmod-perf-gap.md`). Structure:

```markdown
# {title} — {short status}

**Status:** 🟡 **OPEN** — one line on why it is still open.
**Placement:** the release / arc it is pinned to, or "unpinned — 6.x-line backlog".
**Discovered:** YYYY-MM-DD during {context}
**Severity:** Low / Medium / High / Critical
**Affects:** cycc {version range}

## Summary

One paragraph. What breaks, what the symptom looks like.

## Reproduction

Minimal source, shell commands, expected vs. actual output.
If the repro needs a specific downstream repo, pin the commit.

## Root cause (if known)

File + line number. Speculation OK — flag it as speculation.
The Cyrius agent verifies or corrects.

## Proposed fix

Can be "none — just surfacing" if you don't know the internals
well enough. Don't block on this.

## Consumer-side workaround (if any)

If you've shipped a workaround, document it here so other
consumers can pick it up while waiting for the Cyrius fix.
```

## Severity guide

- **Critical** — silent data corruption, security (CVE-class),
  broken bootstrap, self-hosting regression.
- **High** — hard failure on a shipping consumer's build; no
  workaround available.
- **Medium** — hard failure with a known workaround, or silent
  perf regression > 2×.
- **Low** — misleading error messages, doc mismatches,
  ergonomic papercuts.

## Triage + lifecycle

The Cyrius agent reads new issues on-demand. Expect one of:

1. **Accepted for release X.Y.Z** — scope locked, shows up in
   `docs/development/roadmap.md` and in the target release's
   alpha series.
2. **Accepted, modified** — e.g. the abaco `u64_mulmod` triage
   took the alternative ("fast-path in `u128_mod`") over the
   original recommendation. Reason noted in the issue file.
3. **Declined** — with reason. See the `P3-1` DSP windows entry
   in the abaco triage for the canonical "nice-to-have but not
   stdlib surface" decline shape.

When the fix lands, the issue file:
- Gets a `— RESOLVED` suffix in its top heading.
- Adds a status paragraph pointing at the fix version + the
  CHANGELOG section that closed it.
- Moves to [`archived/`](./archived/).
- Gets a row in `archived/README.md`'s index table.

  > ✅ **RESOLVED 2026-09-05 — option (a), and it was mechanical.** This block read "MAINTAINER
> DECISION OWED" and offered a choice between backfilling and dropping the promise. Neither was a
> decision anyone needed to make: the index is now **complete — all 377 archived files** are listed
> in `archived/README.md` under "Complete file listing", generated from each file's own first
> heading, alongside the curated hand-written briefs which stay as they were.
>
> ⚠ The generated columns are a POINTER, not a verdict: the Title is the file's own heading and the
> Resolved column is the first version string in it, both extracted mechanically. Several archived
> files have been found describing their own status wrongly — the file is the source, and **live
> code beats the file**.
>
> ⛔ The framing is the lesson worth keeping. "Maintainer decision owed" sat here for a minor over
> a task that took one pass to do; there is no maintainer to owe, and a rule left unfollowed is the
> same shape as a half-shipped gate that still reports green.

Filename stays stable across the move so external links keep
working.

## Status + placement lines (required, added at the v6.4.82 sweep)

**Every file in this directory carries a `**Status:**` line and a
`**Placement:**` line in its header block, ideally directly under the
`#` heading.** Before the v6.4.82 closeout sweep only two of eleven
did, which made open-vs-resolved unreadable at a glance and let a
shipped-but-still-framed-as-pending file sit in the queue.

⛔ **Re-run 2026-08-11 (v6.5.19): 3 of 11 open issues FAILED this self-check** — and the two
failing on `Placement` were **both `.20`-pinned filings**, so the next reader of that slot got
no placement line from either. The switch-case filing used a different header dialect entirely
(`**Status** open`, no colon-bold, no `Placement`), making it invisible to this file's own grep.
All fixed; **12 of 12 pass now** (the queue gained one on a restore-from-archive). ⭐ The rule was
also **extended to `../proposals/`**, where all three open files lacked a `**Placement:**` line —
which is precisely how the version-constant proposal lapsed **two** pins with nobody noticing:
its placement lived only in prose.

*(Historical)* Re-verified 2026-08-07 (v6.5.10): **17 of 17 have both.** The two that
did not — `2026-07-30-cx-backend-has-no-indirect-call.md` and
`2026-07-30-net-cyr-x86-only-socket-syscall-numbers.md`, both filed
cyrius-side in the older `**Filed:** / **Reporter:** / **Status:** open`
shape — gained theirs in that sweep. Check with:

```sh
for f in *.md; do [ "$f" = README.md ] && continue
  printf '%-72s %s %s\n' "$f" \
    "$(grep -c '^\*\*Status:\*\*' "$f")" "$(grep -c '^\*\*Placement:\*\*' "$f")"
done            # every row must read "1 1"
```

- `**Status:**` — `🟡 **OPEN** — <why, one line>`, and say **what you
  verified and when**, e.g. *"re-verified against live code at the
  v6.4.82 closeout: `X` still has zero callers."* A status that only
  restates the filing is worthless; a status that names a live check
  is what makes the next sweep cheap.
- `**Placement:**` — the release or arc it is pinned to (`v6.5.x — "IR
  substrate productionization"`), or plainly `unpinned — 6.x-line
  backlog`. Per CLAUDE.md, **every technical / codegen / runtime item
  is an issue file placed in the 6.x line — nothing
  codegen is EVER parked to 7.x** (7.x = the language book + legal).
  Say "never 7.x" so the next reader does not have to re-derive it.

**Open-by-design is a real category.** An accepted filing that is the
acceptance record for a *pinned* arc stays open and un-archived until
the work ships — archiving is how we assert something is done, so
archiving an unbuilt requirement hides it from whoever opens the slot.
Say so in the Status line
(see [`2026-07-25-stiva-stackless-coroutines-interactive-exec.md`](archived/2026-07-25-stiva-stackless-coroutines-interactive-exec.md))
so a later rot sweep does not "clean it up".

## Re-triage rule (the rot sweep)

At every minor/major closeout the whole open queue is re-triaged.
**Verify each item's status against LIVE code — never against the
file's own claim.** Counts, line numbers and "N sites remaining"
figures in a filing go stale silently: the v6.4.82 sweep found one
file claiming 25 residual sites where a live grep said 7, and another
quoting a 27-of-248 test ratio that was really 30 of 251. Re-derive
the numbers, then write the command you used into the file so the next
sweep can re-run it.

**What the 2026-08-07 sweep (v6.5.10, 12 open) found, as the working
examples of each rot shape:**

- **Four files were fully SHIPPED and still framed as open** — all
  closed in the v6.5.7/.8 burst: `fmt-int-buf-i64-min`,
  `no-thread-detach…`, `distlib-has-no-all-profiles-mode`, and the
  already-corrected `coverage-corpus…`. This is the shape the rule
  exists for; four in one minor is the fastest it has ever accumulated.
- **Two files were PARTIALLY shipped** and read as wholly open:
  `agnos-syscall-peer…` (items 2 and 3 landed, item 1 correctly still
  waits on an agnos kernel arm) and `net-cyr-x86-only-socket-syscall-
  numbers` (its predicted collision *fired for real* at v6.5.7 and was
  closed by a mechanism the filing never proposed — the ≥1000
  private-alias band — while the filing's own core stayed open).
- **One file's prose contradicted its own header two screens above:**
  `ir-regalloc-rewrite-needs-reemit` carried a v6.5.2 header saying
  Wall 3 was closed and two later sections still asserting the
  SIGSEGV/hang it closed. **Run the thing rather than reading either.**
- **Line numbers drift even when the finding does not.** Every
  still-open file needed its `file:line` pointers re-derived; the
  findings themselves all survived.

*(Superseded 2026-10-08 — the directory is the whole backlog now, so its size is the backlog's size; the lean-queue
target below is history.)* Keep this directory a lean working queue (~10–12 files). **Derived
2026-08-11 (v6.5.19): 12 open** (plus **3** in `../proposals/`, **316**
in `archived/`) — at the top of the target band. ⚠ The line here
previously read "**12** open … plus 2 … 299 archived" while also
claiming "17 of 17" two paragraphs above: **self-contradictory and wrong
in all three components.** Derive, never quote:

```sh
ls docs/development/issues/*.md | grep -vc README
ls docs/development/proposals/*.md | wc -l
find docs/development/issues/archived -name '*.md' ! -name README.md | wc -l
```

⛔ **The 6.5.19 count went UP by one, and that is correct.**
`2026-06-28-bare-metal-forbidden-module-check-unbuilt.md` was **restored
from `archived/`**, where it had been bulk-renamed on 2026-07-10 with no
resolution banner **for work that was never built**. Archiving is how we
assert something is done, so an unbuilt requirement in `archived/` is
hidden from whoever opens the slot — the exact failure this file warns
about.

## Open queue

Regenerate from the files (title = first heading, group = `**Placement:**`); never hand-count. The
release plan is roadmap.md § *Release sequence* (placed 2026-10-09).

**6.7.9 — repair batch: the quick fixes + the critical / high (user, 2026-10-11)** (0)


**6.7.10 — features: B7 + P5-B** (0)


**6.7.11 — Break 2, repair 1** (0)


**6.7.12 — Break 2, repair 2: the platform release** (0)


**6.7.13 — Break 2, repair 3: struct values** (0)


**6.7.14 — Break 2, repair 4: generics, the frontend, infra (added at the 6.7.12 open, 2026-10-15)** (0)


**6.7.15 — Break 2, repair 5 (added at the 6.7.13 integration, 2026-10-16)** (0)


**6.7.16 — Break 2, repair 6 (added at the 6.7.15 wave-1 integration, 2026-10-18): what 6.7.15 files** (0)


**6.7.17 — the cleanup of the remaining issues (the user, 2026-10-22)** (0)


**6.7.18 — the full security audit + the refactor / optimization review (D91)** (0)


**6.7.20 — repair release 2: two proposals, 36 issues (30 at the open, 6 at the wave-1 integration), the refold, the src/ + cbt/ refactor pass (opened 2026-12-12)** (36)

- [`Statfs` names no inode or fragment field, so `df -i` hardcodes offsets](2026-11-03-statfs-names-no-inode-or-fragment-fields.md)
- [The stdlib has no `sys_fchdir`, and on aarch64 no literal reaches it](2026-11-03-stdlib-has-no-sys-fchdir.md)
- [`CYRIUS_PKG_VERSION` is declared whenever any included file's COMMENT names it, and its literal heads `.rodata`](2026-11-04-pkgver-declared-by-a-comment-mention.md)
- [`cyrius port` overwrites an existing CLAUDE.md, roadmap and state.md, pins `version = "0.1.0"`, leaves `bench` out of `[test] stdlib`, and scaffolds stubs that fail `cyrius audit` — open](2026-11-08-cyrius-port-clobbers-project-docs-and-omits-bench.md)
- [An attribute before a `var` or `const` silently attaches to the next fn](2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md)
- [`lib/fdlopen.cyr` and `lib/dynlib.cyr` make six raw syscalls with no PE route, so every `--win` build that links sandhi warns — open](2026-11-11-fdlopen-dynlib-raw-syscalls-warn-on-every-pe-build.md)
- [`cyrius lint` compiles without the manifest's stdlib, so it refuses a capturing closure that `cyrius build` accepts — open](2026-11-15-lint-refuses-a-capturing-closure-the-build-accepts.md)
- [An exponent literal (`1e-14`) is refused with a misleading warning and an error that never says "exponent" — open](2026-11-16-exponent-literal-diagnostic-never-says-exponent.md)
- [`if (x)` and `!x` on an f64 compile without a diagnostic and test the bits, so −0.0 is true — open](2026-11-16-f64-truth-test-is-not-diagnosed.md)
- [The guide's 6.6.10 note says a compare of builtin results is an integer compare of the bits; at 6.7.18 it is IEEE — open](2026-11-16-guide-builtin-result-compare-note-is-stale.md)
- [`f()?;` on a `#must_use` function warns that the result is discarded, though `?` consumes it — open](2026-11-16-must-use-warns-on-question-mark-propagation.md)
- [An `include "lib/X.cyr"` of a stdlib module the manifest does not list compiles the toolchain's copy, unvendored and unlocked, with no word — open](2026-11-16-unlisted-stdlib-include-resolves-from-the-toolchain.md)
- [`_f64_parse_n` drops exponent digits past six, so a long number with a 7-digit exponent reads wrong — open](2026-11-17-f64-parse-drops-exponent-digits-past-six.md)
- [A `[features]` entry that names an optional dependency of its own name never activates it](2026-12-03-feature-naming-its-own-optional-dep-never-activates-it.md)
- [`cyrius lint` refuses `impl Tr for T` when `Tr` is declared in a sibling `[lib]` module — open](2026-12-06-lint-refuses-impl-of-a-sibling-module-trait.md)
- [The stdlib wraps none of Linux's fd-based mount API (`fsopen` / `fsconfig` / `fsmount` / `move_mount` / `open_tree`) — open](2026-12-06-stdlib-wraps-none-of-the-fd-based-mount-api.md)
- [`lib/atomic.cyr` has no acquire load: `atomic_load` is a plain `ldr` on aarch64 — open](2026-12-07-atomic-has-no-acquire-load.md)
- [Frame-trim drops a dead callee-saved restore but keeps its save — open](2026-12-07-frame-trim-keeps-dead-callee-saved-saves.md)
- [Zero-initialised globals are written into the executable as zero bytes — open](2026-12-07-zero-initialised-globals-are-written-into-the-file.md)
- [A second `#else` in one conditional, or an `#elif` after its `#else`, is accepted silently, and the arm after it never compiles — open](2026-12-09-a-second-else-or-an-elif-after-else-is-accepted-silently.md)
- [`#deprecated` and `#assert` messages are printed with their control bytes raw, so a message can forge a diagnostic line — open](2026-12-09-deprecated-and-assert-messages-print-control-bytes-raw.md)
- [A lock-writing resolve re-hashes an edited `lib/` file outside its footprint, and says the lock keeps it — open](2026-12-09-deps-relocks-an-edited-lib-file-outside-the-footprint.md)
- [A struct or union redefined with only an 8-byte field's type changed does not warn — open](2026-12-09-struct-redefinition-ignores-an-8-byte-fields-type.md)
- [The native `cycc` does not run on agnos: it asks `brk` for its arena, and two small changes make it build the agnos kernel there](2026-12-10-agnos-native-cycc-asks-brk-for-its-arena.md)
- [sigil, sandhi and patra pass a whole remaining length to one read / write — over INT_MAX it fails on macOS and wraps on Windows — open](2026-12-11-fold-io-loops-pass-one-request-over-int-max.md)
- [niyama's matcher memos live on the reset heap: a search after `alloc_reset()` writes into the program's memory — open](2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md)
- [lib/regression.cyr on Windows: `regression_pipe_read_all` / `regression_pipe_write_all` with a timeout return at once — open](2026-12-11-regression-pipe-timeouts-return-at-once-on-windows.md)
- [sakshi `_sk_cpuid_invariant_tsc` reads CPUID 0x80000007 without checking the maximum extended leaf — under a capped `xlevel` it answers from another leaf — open](2026-12-11-sakshi-invariant-tsc-no-max-extended-leaf-check.md)
- [sandhi's own `fuzz/fz_driver.cyr` still forks with a private `alloc(16)` page when MAP_SHARED is refused (cx: `digest 0`, a failing case named `case -1`), prints a digest for a run a case ended with exit 0, and does not compile for agnos — open (fold repo)](2026-12-11-sandhi-fz-driver-private-page-fork-and-exit-zero-digest.md)
- [sigil `sha_ni_available` reads CPUID leaf 7 without checking the maximum basic leaf — a capped leaf can make it run the SHA-NI self-test on a CPU without SHA-NI (SIGILL) — open](2026-12-11-sigil-sha-ni-leaf7-no-max-leaf-check.md)
- [A struct may declare two fields of the same name — `struct D { x; x; }` compiles, and `#derive` reads only the first — open](2026-12-11-struct-duplicate-field-name-compiles.md)
- [bayan's TOML reader refuses a long float with a 7-digit exponent that `f64_parse_n` now reads exactly — open](2026-12-12-bayan-toml-refuses-long-float-f64-parse-n-now-reads.md)
- [A cx guest has no environment on a macOS or Windows host: `env_block` / `getenv` / `path_which` answer 0](2026-12-12-cx-guest-has-no-environment-on-macos-and-windows-hosts.md)
- [`CYRIUS_TARGET_EFI=1` accepts a ProcessPrng / ws2_32 / shell32 / dxgi syscall reroute at rc 0 — the image calls through an IAT slot that does not exist — open](2026-12-12-efi-target-accepts-non-kernel32-reroutes.md)
- [`#pe_import("user32.dll", "MessageBoxA")` imports MessageBoxA from kernel32.dll at rc 0 — the program cannot load on Windows — open](2026-12-12-pe-import-ignores-its-dll-argument.md)
- [Nine PE syscall stubs answer -1 (EPERM) where the guide says a wrapper with no route declines with -38](2026-12-13-pe-syscall-stubs-answer-eperm-not-enosys.md)

**6.7.21 — repair release 3; the stdlib pass P0 – P2a and the test-suite pass A – C (roadmap.md, D5 of 6.7.20)** (6)

- [String literals are packed unaligned and `strlen` walks bytes to the next 8-byte boundary, so a literal's cost depends on unrelated data before it](2026-11-04-unaligned-literals-make-strlen-cost-layout-dependent.md)
- [`vec_push_a` keeps every outgrown buffer even through a freeing Allocator, and `vec_get` / `vec_set` abort on a bad index — open](2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md)
- [A string builder's grow never frees the outgrown buffer, whatever its allocator — open](2026-11-13-str-builder-grow-never-frees-the-outgrown-buffer.md)
- [`fl_alloc` and default-allocator `vec` growth cannot be made to fail in a test — open](2026-12-08-fl-alloc-and-vec-growth-have-no-failure-injection.md)
- [`sock_bind` allocates its 16-byte sockaddr from the global heap on every call — open](2026-12-08-sock-bind-allocates-its-sockaddr.md)
- [Constructors that take two blocks keep the first when the second is refused (`vec_new_a`, `map_new_a`, `str_clone_a` and others) — open](2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.md)

**6.7.22 — repair release 4; the stdlib pass P2b – P5 and the test-suite pass C – F (roadmap.md, D5 of 6.7.20)** (9)

- [`lib/regex.cyr`'s search is quadratic, allocates on the heap at each start, keeps its state in globals and matches bytes](2026-11-04-bote-regex-search-quadratic-global-state-heap-per-start.md)
- [The `syscalls` leaf has no monotonic clock, so a library that wants one carries `chrono` or a literal](2026-11-09-syscalls-has-no-monotonic-clock.md)
- [`fl_alloc` maps and unmaps every block over 4 KB: a freed buffer is never reused, so each re-allocation pays an mmap and a page fault per page — open (performance finding)](2026-11-11-freelist-maps-every-block-over-4k.md)
- [`thread_join` keeps the thread's handle and TLS block, and a channel can't be freed — open](2026-11-13-thread-handle-tls-and-channels-never-freed.md)
- [`clock_epoch_secs` reads `CLOCK_REALTIME` for a whole-second answer; `CLOCK_REALTIME_COARSE` gives the same second without the clocksource read — open](2026-12-06-clock-epoch-secs-could-read-realtime-coarse.md)
- [`arena_free` never returns an arena's memory, so a library that frees its arenas has to keep them on its own reuse list — open](2026-12-08-arena-free-never-returns-its-memory.md)
- [macOS: `thread_create_detached` keeps the thread's control block, and on arm64 its pthread stack, after it exits — open](2026-12-08-macos-detached-thread-keeps-its-control-block-and-stack.md)
- [Poison mode never sees a write after `fl_free`: `fl_alloc` refills a quarantined block without checking it — open](2026-12-09-fl-alloc-refills-a-quarantined-block-without-checking-it.md)
- [`_keccak_f1600` computes its rho-pi walk with two divides per step — open (performance)](2026-12-10-sigil-keccak-rho-pi-divides-on-every-step.md)

**6.8.0 — the first release after v6.7.x (roadmap_6.md)** (1)

- [`pam_unix_authenticate` passes `nullok`: an account with an empty password field authenticates](2026-10-22-pam-nullok-empty-password-authenticates.md)

**Open by design — placed arcs, not bugs** (6)

- [A constant `if` condition is tested at run time and its dead arm is emitted (DEAD-10)](2026-10-08-constant-if-arms-not-folded.md)
- [cyrius's own `lib/` still spells its public constants as `var` — the public-constants-are-`const` migration (asked by the folds' W2 sweeps)](2026-10-08-lib-public-constants-const-migration.md)
- [`cyrius.cyml` has no named build profiles (`[build.PROFILE]`), and `[build] target` is held — warned, never read](2026-10-08-manifest-build-profiles-and-target-unread.md)
- [Native TLS capability limits: no RSA client/server keys, leaf-only Certificate, empty certificate_authorities, 8 KiB one-record client Certificate (1.3), no libssl `tls_set_groups`, no X448 / secp521r1](2026-10-08-native-tls-capability-limits.md)
- [`cyrius fuzz --poison` has no guard pages: a read that jumps a whole redzone is invisible](2026-10-08-poison-guard-pages-unbuilt.md)
- [The TypeScript front end is measured against one project's files (secureyeoman's corpus), not the language — it needs true, in-tree language support](2026-10-19-typescript-support-measured-against-one-projects-files.md)

**Unplaced** (58)

- [The seed (`bootstrap/asm`) truncates input at 131,072 B, overruns its 512-label table and its 65,536 B CODE buffer — all unchecked](2026-10-08-seed-asm-silent-caps-input-labels-code.md)
- [sigil (the crypto / trust fold) has no runtime logging: none of its 68 `src/` files calls sakshi](2026-10-12-sigil-has-no-runtime-logging.md)
- [cybs names neither the construct it refused nor the file and line](2026-10-13-cybs-per-construct-refusal-and-file-line.md)
- [`CYRIUS_DCE=1` removes a dead fn but keeps the string literals only it reads: 307 KB of Unicode tables in every agnostik consumer](2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md)
- [On Linux a program's arguments come only from `/proc/self/cmdline`: no `/proc` or no free fd means `argc() == 0`](2026-10-31-cyrius-linux-argv-needs-proc.md)
- [`lib/chrono.cyr` has no local time (no tzfile, no `TZ`), so kriya's `date`, `ls -l`, `stat` and `touch -t` are UTC-only](2026-11-03-chrono-has-no-local-time.md)
- [The stdlib wraps no `symlinkat`, `readlinkat`, `getcwd` or `fchmodat2`](2026-11-03-stdlib-has-no-symlinkat-readlinkat-getcwd-fchmodat2.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no peer for `#97`'s `CH_WINSZ_SET` / `CH_WINSZ_GET` ops (agnos 1.57.17)](2026-11-04-agnos-chan-winsz-ops-peer.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no peer for agnos 1.57.17's blocking `epoll_wait`#21, `EPOLLOUT` and TCP-id watches](2026-11-04-agnos-epoll-timeout-epollout-tcp-ids-peer.md)
- [Allocation failure: the `#derive(Serialize)` reader memsets a refused allocation, and serialization can only exit](2026-11-07-derive-serialize-reader-memsets-a-refused-allocation.md)
- [`fd_wait_ready` declines on agnos, and `sock_connect`#47 has no caller deadline in the peer — agnos 1.57.18 has both](2026-11-08-agnos-fd-wait-ready-and-sock-connect-deadline.md)
- [`lib/syscalls_x86_64_agnos.cyr`: the `sys_readlink` / `sys_readdir` / `sys_readdir_at` / `sys_lseek` comments describe the pre-1.57.18 agnos ABI](2026-11-08-agnos-readlink-readdir-lseek-wrapper-docs.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `chdir`#112 / `getcwd`#113 peer — `sys_chdir` returns -38](2026-11-08-agnos-sys-chdir-getcwd-112-113-peer.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `CM_NOSERIAL` (console_mode#110 bit 4) peer](2026-11-08-agnos-sys-console-mode-110-peer.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `fsync`#115 peer, and `sys_open` / `file_open` drop the create mode](2026-11-08-agnos-sys-fsync-115-peer.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `sys_power_source`#114 peer](2026-11-08-agnos-sys-power-source-114-peer.md)
- [A ≤ 8-byte struct goes into a value-form `Result` as its bytes, but binding the payload back to a struct reads it as an address — silent, then SIGSEGV — open](2026-11-08-small-struct-result-payload-read-as-address.md)
- [`lib/chrono.cyr` gets every date before 1970-01-01 wrong, with no error — open](2026-11-09-chrono-dates-before-1970-silently-wrong.md)
- [`lib/math.cyr`: the exp / exp2 polyfills (aarch64's `f64_exp` / `f64_exp2`) round subnormal results twice, and misround about 10 % of normal results](2026-11-09-exp-polyfill-double-rounds-subnormal-results.md)
- [`#derive(Serialize)` can't write serde's array form for a vector struct or its tagged form for a data-carrying variant — open](2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md)
- [`f64_min` / `f64_max` ignore a NaN only as the first operand, and the stdlib lacks the rest of the Rust f64 surface — open](2026-11-11-f64-min-max-drop-nan-only-as-first-operand.md)
- [`#inline` refuses the small helpers numeric kernels are made of (more than 2 parameters, a pointer parameter) — open (performance request)](2026-11-11-inline-refuses-small-numeric-helpers.md)
- [`mod NAME;` in an included file stays in force to the end of the compilation unit, so it mangles the includer's own functions — open](2026-11-11-mod-scope-runs-past-the-included-file.md)
- [No stable sort: `vec_sort_by` (introsort) reorders equal keys, and ports must carry their own merge sort — open](2026-11-11-no-stable-sort.md)
- [Struct values cost 2.5× and f64v4 lanes 3.5× over f64 locals in a particle-pair loop — open (performance finding)](2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md)
- [No f32 decimal parse: `f32_from(f64_parse_n(..))` rounds twice, and a reader can't get serde's f32 — open](2026-11-12-no-f32-decimal-parse.md)
- [No `#derive(Debug)`, and no shortest round-trip float printer — open](2026-11-13-derive-debug-and-shortest-float-digits.md)
- [`lib/chrono.cyr` writes and reads RFC 3339 in whole seconds only, and reads no offset other than `Z` — open](2026-11-14-chrono-rfc3339-has-no-fraction-or-offset.md)
- [lib/process.cyr has no spawn that feeds the child's stdin while reading its stderr — open](2026-11-14-process-has-no-spawn-that-feeds-stdin.md)
- [f32 as a first-class type for GPU-facing code: `fn f(): f32` and `const K: f32` are refused, and there are no f16 helpers](2026-11-15-f32-returns-consts-and-f16.md)
- [No scalar fused multiply-add: correctly rounded code that relies on fma must emulate it, at 6.5–20× the cost — open](2026-11-15-no-scalar-fma.md)
- [A `#derive(accessors)` accessor is inlined but costs more than the load64 / store64 it stands for — open (performance)](2026-11-16-derived-accessor-costs-more-than-load-store.md)
- [`&x + offset`, the advice when `&x.f` is refused, is wrong when `x` is a `*T`: `p + 40` lands 40 records on and `&p + 40` on the stack, both silently — open](2026-12-02-field-offset-advice-is-wrong-for-a-typed-pointer.md)
- [Generics refuse `f32` as a type argument, so one source cannot serve both float precisions — open](2026-12-02-generics-refuse-f32-type-argument.md)
- [`fmt_float_buf` is not Rust's `{:.N}`: no point-free `{:.0}`, a signed `nan`, exponent form from 1e20, and zeros past 18 decimals — open](2026-12-03-fmt-float-buf-is-not-rusts-fixed-precision.md)
- [`cyrius test --win` sometimes drops the tail of a test's output, and counts the test as passed — open](2026-12-03-test-win-drops-the-tail-of-a-test-output.md)
- [`return p.o;` of a `dyn` field in a fn declared `: dyn Tr` is refused, though the guide lists a field as a source — open](2026-12-06-return-of-a-dyn-field-is-refused.md)
- [`-D NAME=VALUE` defines a name spelled `NAME=VALUE`, and a bare `-D NAME` reads as 0 in `#if`; neither warns — open](2026-12-07-cli-define-name-equals-value-is-silent.md)
- [`CYRIUS_DCE=1` keeps a global that only dead fns use — open](2026-12-07-dce-keeps-globals-only-dead-fns-use.md)
- [`CYRIUS_DCE=1` keeps a fn whose address is taken only inside a dead fn — open](2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md)
- [The runtime never reopens a closed fd 0, 1 or 2 at start, even in a set-id exec — open](2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start.md)
- [lib/async has no park with a deadline: a task parked on a quiet socket is never woken — open](2026-12-08-async-has-no-park-with-a-deadline.md)
- [lib/hashmap has no lookup that returns the stored key, and its entry layout is not part of the contract — open](2026-12-08-hashmap-has-no-get-key-and-entry-layout-is-private.md)
- [Native TLS: with a deadline set there is no inactivity timeout, and no way to ask whether plaintext is held — open](2026-12-08-native-tls-has-no-idle-timeout-beside-the-deadline.md)
- [Native TLS: a write that fails on a reset fails the ctx, and the peer's alert already queued is never read — open](2026-12-08-native-tls-loses-the-peer-alert-behind-a-failed-write.md)
- [`_net_conf_scan` / `_net_is_localhost` are private, the nameserver scan is IPv4-only, and there is no IPv6 text parser — open](2026-12-08-net-conf-scan-and-is-localhost-are-private-no-ipv6-parser.md)
- [lib/net has no public `sendto`, and `sys_sendto` declines on Windows — open](2026-12-08-net-has-no-public-sendto.md)
- [lib/net can set a socket's `SO_RCVTIMEO` / `SO_SNDTIMEO` but not read them back — open](2026-12-08-net-has-no-socket-timeout-getters.md)
- [`net_resolve_ipv4` takes no deadline on Windows, so a caller's time budget cannot cover DNS — open](2026-12-08-net-resolve-ipv4-takes-no-deadline-on-windows.md)
- [`lib/sync.cyr` has no trylock or timed lock, so a waiter with a deadline has to poll — open](2026-12-08-sync-has-no-trylock-or-timed-lock.md)
- [An included file's `kernel;`, `shared;` or `object;` switches the whole build's output, and the build says OK — open](2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.md)
- [`x < 0.5` on an f32, and four other float mixes, compile with no diagnostic and compute on the bits — open](2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.md)
- [Windows: a file another descriptor holds open cannot be renamed or unlinked, and `file_exists(dir)` is 0 — open](2026-12-09-pe-a-file-another-descriptor-holds-open-cannot-be-renamed-or-unlinked.md)
- [`lib/unicode` has no full lowercase, the properties Rust's text functions read, or a strict UTF-8 decoder — open](2026-12-09-unicode-has-no-full-lowercase-properties-or-utf8-decoder.md)
- [A clock that reads 0 turns off certificate validity checks in native TLS — open](2026-12-10-sigil-tls-a-clock-that-reads-zero-skips-certificate-validity.md)
- [A distrusted certificate is matched by its whole encoding, so a re-encoded copy is not — open](2026-12-10-sigil-tls-deny-certs-compare-the-whole-certificate.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `sys_boot_kernel`#116 peer](2026-12-11-agnos-sys-boot-kernel-116-peer.md)
- [`#derive(Serialize)` has no writer-only form — a library's public struct exports zero-filling decoders it may not want — open](2026-12-11-derive-serialize-writer-only.md)

## Recommended security floor

When filing a consumer bug, report the Cyrius version you're on
AND the recommended minimum you'd need for the fix to deploy.
The current recommended floor is **v5.0.0** (cycc IR, cyrius.cyml
manifest); v5.0.1+ adds the alloc/vec overflow-guard hardening and
v5.1.0+ adds macOS Mach-O support (per CLAUDE.md's DO-NOT block).

## Pointers

- [`archived/`](./archived/) — resolved issues, indexed.
- [`../roadmap.md`](../roadmap.md) — the active minor's plan and the unscheduled backlog.
- [`../state.md`](../state.md) — current cycle state (version, cycc size, in-flight slots).
- `../../../CHANGELOG.md` — source of truth for what each release
  actually shipped.
