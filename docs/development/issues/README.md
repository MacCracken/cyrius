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


**6.7.20 — repair release 2: two proposals, 36 issues (30 at the open, 6 at the wave-1 integration), the refold, the src/ + cbt/ refactor pass (opened 2026-12-12)** (0)


**6.7.21 — repair release 3; the stdlib pass P0 – P2a and the test-suite pass A – C (roadmap.md, D5 of 6.7.20)** (0)


**6.7.22 — repair release 4; the stdlib pass P2b – P5 and the test-suite pass C – F (roadmap.md, D5 of 6.7.20)** (0)


**6.7.23 — repair release 5: the remaining unplaced issues (the user, 2026-12-18)** (0)


**6.8.0 — the first release after v6.7.x (roadmap_6.md)** (22)

- [`pam_unix_authenticate` passes `nullok`: an account with an empty password field authenticates](2026-10-22-pam-nullok-empty-password-authenticates.md)
- [A struct field after parentheses, `(h).e`, keeps its first word in silence where `h.e` is refused](2026-12-19-a-struct-field-after-parentheses-keeps-its-first-word.md)
- [An indirect call judges only a by-value struct argument as the direct call does](2026-12-19-an-indirect-call-judges-only-a-by-value-struct-argument.md)
- [An inlined fn that returns a struct still calls, and a float local goes back to memory after each statement — open (performance)](2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md)
- [The global allocator's spinlock still runs two `mfence`s on x86_64 — open (performance)](2026-12-19-the-allocator-lock-keeps-two-x86-fences.md)
- [Three small refactors the 6.7.x closeout could not take: each changes the compiler's bytes — open (refactor)](2026-12-19-three-refactors-that-change-the-compilers-bytes.md)
- [A type parameter spelled like a builtin type (`fn g<i32>`) is not hidden from the names it shadows: a struct bound to it crashes in silence, and `_inl_body`'s `_tp_clear` cannot be removed](2026-12-20-a-type-parameter-spelled-like-a-builtin-type-is-not-hidden.md)
- [A whole operator struct result in a condition, an index, `match` or a `return` from `: i64` keeps its first word in silence](2026-12-20-a-whole-operator-struct-result-in-a-condition-or-return-keeps-its-first-word.md)
- [`var l: P3 = *q;` with `q` a plain struct HANDLE (`var q: P3 = alloc(24)`) compiles and crashes](2026-12-20-deref-of-a-plain-struct-handle-into-a-struct-crashes.md)
- [`var w: Str = *u;` with `u` a `Str` handle binds the header's first word (the data pointer), in silence](2026-12-20-deref-of-a-str-handle-into-an-inline-str-binds-its-data-pointer.md)
- [`var w: Str = *t;` with `t` an INLINE `Str` compiles and crashes](2026-12-20-deref-of-an-inline-str-crashes.md)
- [distlib: a profile that calls only its base bundle's `[embed]` accessor is refused ("add it there"), while one that also uses a base type passes](2026-12-20-distlib-a-profile-calling-only-its-bases-embed-is-refused.md)
- [`distlib` checks a `[lib.P]` profile without the base bundle it stands on — open (from kana)](2026-12-20-distlib-checks-a-profile-without-its-base-bundle-from-kana.md)
- [sigil's SHA-NI block writes Win64-nonvolatile xmm6, xmm7, rdi and rsi without saving them — open (fold defect)](2026-12-20-fold-sigil-sha-ni-block-writes-win64-nonvolatile-registers.md)
- [Fold yantra: `yantra_exit(code)` is a raw `syscall(60, code)`, which fails open on agnos — the program runs on past its exit](2026-12-20-fold-yantra-exit-fails-open-on-agnos.md)
- [`*u = t;` through a `Str` handle stores `t`'s data word into u's first field, in silence](2026-12-20-store-through-a-str-handle-stores-the-data-word.md)
- [Two resolves of one git dependency race on `~/.cyrius/deps`, and the second calls the first's clone tampered — open (from kana)](2026-12-20-two-resolves-of-one-git-dep-race-on-the-shared-cache-from-kana.md)
- [A scalar FIELD argument to a generic's `x: T` parameter binds nothing: `ad(v.x, v.x)` with `v.x: f64` runs the i64 base and adds the bits](2026-12-21-a-scalar-field-argument-to-a-generics-t-parameter-binds-nothing.md)
- [A fn returning a struct by value refuses a global's or a struct-typed field's value in its `return`](2026-12-21-a-struct-returning-fn-refuses-a-globals-or-a-fields-value.md)
- [A struct-typed FIELD value (`GO.s`, `o.s`) into a `*S` slot takes its first word, silently](2026-12-21-a-struct-typed-field-value-into-a-star-s-slot-takes-its-first-word.md)
- [An inline struct VALUE into a literal's `*S` element or a `: *S` return takes its first word, silently](2026-12-21-an-inline-struct-value-into-a-literal-star-s-element-or-a-star-s-return-takes-its-first-word.md)
- [`return *p;` of a `*P3` from a fn returning `*P2` compiles silently and returns P3's first word](2026-12-21-return-deref-of-another-struct-pointer-from-a-star-s-fn-returns-its-first-word.md)

**6.8.1** (6)

- [A D1 stub's body is read for its syntax only: an uncalled generic with a type error in it compiles](2026-12-21-a-generic-stub-s-body-is-never-checked.md)
- [A typed struct declaration initialised by a free call reads its own, not-yet-written name: `var l: P3 = mk2(l);` reads the new l](2026-12-21-a-typed-struct-declaration-initialised-by-a-free-call-reads-its-own-name.md)
- [agnos 1.58.0: `fd_wait_ready` can wait on a pipe and on the keys, and `AO_APPEND` appends](2026-12-21-agnos-epoll-keys-pipes-and-append-opens.md)
- [`lib/syscalls_x86_64_agnos.cyr` has no `thread_create`#117 / `thread_exit`#118 / `futex`#119 / `thread_self`#120 peers, and `lib/thread_agnos.cyr` is still serial](2026-12-21-agnos-sys-thread-117-120-peers.md)
- [cyrlint's init-order rule warns a "silent zero" where the value is an address or an already-set constant](2026-12-21-cyrlint-init-order-rule-warns-a-silent-zero-that-is-an-address-or-a-constant.md)
- [On Windows a socket send fails WSAENOBUFS, or an overlapped one may never complete, when the box is low on memory](2026-12-21-windows-socket-sends-fail-or-hang-under-memory-pressure.md)

**6.8.2** (1)

- [aarch64 compiles an f32v4 / f64v2 value form to a 4-lane kernel loop, so the f32v4 column product costs more than the scalar one — open (performance)](2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md)

**Open by design — placed arcs, not bugs** (6)

- [A constant `if` condition is tested at run time and its dead arm is emitted (DEAD-10)](2026-10-08-constant-if-arms-not-folded.md)
- [cyrius's own `lib/` still spells its public constants as `var` — the public-constants-are-`const` migration (asked by the folds' W2 sweeps)](2026-10-08-lib-public-constants-const-migration.md)
- [`cyrius.cyml` has no named build profiles (`[build.PROFILE]`), and `[build] target` is held — warned, never read](2026-10-08-manifest-build-profiles-and-target-unread.md)
- [Native TLS capability limits: no RSA client/server keys, leaf-only Certificate, empty certificate_authorities, 8 KiB one-record client Certificate (1.3), no libssl `tls_set_groups`, no X448 / secp521r1](2026-10-08-native-tls-capability-limits.md)
- [`cyrius fuzz --poison` has no guard pages: a read that jumps a whole redzone is invisible](2026-10-08-poison-guard-pages-unbuilt.md)
- [The TypeScript front end is measured against one project's files (secureyeoman's corpus), not the language — it needs true, in-tree language support](2026-10-19-typescript-support-measured-against-one-projects-files.md)

**Unplaced** (2)

- [The seed (`bootstrap/asm`) truncates input at 131,072 B, overruns its 512-label table and its 65,536 B CODE buffer — all unchecked](2026-10-08-seed-asm-silent-caps-input-labels-code.md)
- [cybs names neither the construct it refused nor the file and line](2026-10-13-cybs-per-construct-refusal-and-file-line.md)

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
