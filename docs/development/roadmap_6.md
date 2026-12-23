# Cyrius Development Roadmap — after v6.7.x

**Scope — FORWARD ONLY**: the work placed after the active minor (v6.7.x): the DCE compaction arc and the net
migration, a seed-rotation minor (only if a new seed is ever needed), v6.8.x RISC-V rv64, and the shape of
what follows v6.x. Not a record of shipped work and not a spec
for the active minor.

| You want | Go to |
|---|---|
| The **active minor** (v6.7.x) | [roadmap.md](roadmap.md) — the single authority; do not copy its spec here |
| What a **closed** minor shipped | [`CHANGELOG.md`](../../CHANGELOG.md) (source of truth) · [completed-phases.md](completed-phases.md) |
| **Unpinned / speculative** items | [roadmap-future.md](roadmap-future.md) |
| Durable process rules | [cycle-discipline.md](cycle-discipline.md) · [`CLAUDE.md`](../../CLAUDE.md) |
| Volatile current state | [state.md](state.md) |

> **PLACEMENT RULE (hard):** every technical / codegen / runtime / platform item lives in the **6.x line** or
> roadmap.md's unscheduled backlog. **Nothing codegen is EVER parked to 7.x** — 7.x is the language book plus
> legal-for-public-release, only that. This file has violated it four times (DWARF, incremental compilation, LSP /
> formatter / linter evolution, agnos alignment — each found by a sweep, not by the rule): **if you are about to write
> a capability under a 7.x heading, stop.**

## Closed minors

| Minor | Theme | Closed at |
|---|---|---|
| v6.0.x | Language cleanup + stdlib + native TLS | **v6.0.91** |
| v6.1.x | Backend codegen multi-arc | **v6.1.41** |
| v6.2.x | Platform expansion (bare-metal + dependency model) | **v6.2.52** |
| v6.3.x | Language refinements | **v6.3.45** |
| v6.4.x | Staging minor → long reactive minor | **v6.4.86** (closeout cut at .85; .86 the post-closeout sandhi fold) |
| v6.5.x | Perf / quality: IR substrate, regalloc, SIMD register residency, `: stack` enums | **v6.5.73** (no `.74` — cut in error and re-cut as v6.6.0) |
| v6.6.x | Value-form `Result`, then repair; the tooling tail (manifest, distlib, `[embed]`) | **v6.6.20** (the closeout, 2026-10-07) |
| v6.7.x | The language minor (traits, `dyn`, tuples, `const fn`, `bool`, inline arrays and enums, `f32`), its repairs, the stdlib and test-suite passes | **v6.7.24** (the closeout, 2026-12-19) |

Close numbers are the per-minor max `## [6.Y.N]` heading of the CHANGELOG. **When v6.8.x closes:** add its close
number here, and do not copy its detail back.

**Cycle budgeting.** Large minors are the norm (v6.0.x ran to .91, v6.4.x to .86, v6.5.x to .73): read any slot budget
as a planning aid, never a cap (user, 2026-06-10: "no worries about patch size, just hardening and adding features").

---

## The line after 6.8.1 — the order (the user, 2026-12-23)

Set in one planning round after a review of the language (the user, 2026-12-23, while 6.8.1 closed). Arcs in sequence:
where a minor ends is the user's, each arc's size is stated by the user at its open, and dense minors are fine ("I
don't have a problem with dense minors"). This section holds placements and links; an item's text is its proposal or
its section below.

**Inside v6.8.x**

1. **6.8.2**, as § *v6.8.x — Platform: RISC-V rv64* has it. Beside it, when a `src/` lane is free: `#inline` on the
   compiler's hot accessors and the stale `CYRIUS_PROF` buckets
   ([the rung proposal](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md) § B0; it
   needs no rung).
2. **rv64 finished as a platform**: shipped natively (a tarball, the installer, a CI arm; 6.8.1's a3), and
   [a bare-metal riscv64 target](proposals/2026-12-23-a-bare-metal-riscv64-target.md) (the user: "yes; we have hw but
   doen't need to support agnos on rv64 in 6.8").
3. **One pass over the fixed-width backends, aarch64 and riscv64 together**: the compaction repair model (§ *The DCE
   compaction arc*, written once for both), then the coroutine frame (an `async fn` that suspends in its body is
   x86-only: refused for aarch64, cx and riscv64). Then PE and x86 Mach-O compaction. The stdlib review's S2 beside it.
4. **Dead-code elimination as the default build**, once every target compacts: a decision of the user's
   ([the measurements](proposals/2026-12-23-efficiency-from-the-seed-to-the-libraries.md)). S3 and S4 beside it.
5. **The repair releases** placed after the platform work (the user, 2026-12-19), then the v6.8.x closeout.

**After it** (the same minor or the next: the user's boundary)

6. [The stage-1 rung](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md) (the
   compiler written in full cyrius; the user: "yes - full cyrius - second rung if benifetial"), then
   [one value record and one type reader for expressions](proposals/2026-12-23-one-value-record-and-one-type-reader-for-expressions.md)
   (the user: "Yes, scope it"), then the value features that wait on it: § *u128 as a value type*, tuple element types,
   typed fn pointers, [the enum proposal](proposals/archived/2026-12-02-data-carrying-enum-variants.md)'s stage 3, and
   a Future that carries more than one word.
7. **The placed library arcs**, where lanes are free: § *The native-TLS capability arc*, § *`lib/net.cyr` AF_UNIX*,
   § *The syscall families still unnamed by the stdlib* (with riscv64 arms from the start), § *The public-constants
   `const` migration*, the TypeScript arc ([roadmap.md](roadmap.md) § *Placed arcs*) and § *The test-suite pass's long
   tail*. The next full security audit (the last was 6.7.18's).
8. **Later, each needing a call from the user first**: IR passes and register allocation for aarch64 and riscv64,
   line-level debug info and rv32 bare metal ([roadmap-future.md](roadmap-future.md)); § *A seed-rotation minor* only
   on its own trigger.

**A docs bite owed at 6.8.1's close.** [roadmap.md](roadmap.md) is still v6.7.x's file. It becomes v6.8.x's: this
section and the two v6.8.x sections below move there, v6.7.x's shipped plan is archived, and
[doc-health.md](../doc-health.md)'s three roadmap rows are re-dated. Not done on 2026-12-23: 6.8.1's branch had
rewritten the v6.8.x release outline in place, and moving it under that edit would have conflicted.

---

## Placed arcs — the DCE compaction arc, the net migration and the library arcs (placed 2026-10-02; sequenced 2026-12-23)

Still 6.x. About 3–5 releases. v6.8.x is the RISC-V minor and opened with the platform work (the user, 2026-12-19,
below); where these arcs sit around it was set on 2026-12-23: § *The line after 6.8.1*, items 3, 6 and 7.

**Placed at 6.8.0** (the first release after v6.7.x) — ✅ shipped 2026-12-21 ([CHANGELOG [6.8.0]](../../CHANGELOG.md): these six, kana's two filings and every find its sixteen lanes met, 23 issues): [inlined struct returns and float locals in registers](issues/archived/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md)
(6.7.23's D33) and [`lib/pam.cyr` refuses empty passwords — drop `nullok`](issues/archived/2026-10-22-pam-nullok-empty-password-authenticates.md)
(the user, 2026-10-22, at the 6.7.18 audit). Both stay at 6.8.0, ahead of the RISC-V
platform work (the user, 2026-12-19: "Keep it at 6.8.0"). Placed there by the 6.7.x closeout, each the agent's default until the user
says otherwise: [`(h).e` keeps a struct's first word](issues/archived/2026-12-19-a-struct-field-after-parentheses-keeps-its-first-word.md),
[what an indirect call does not judge](issues/archived/2026-12-19-an-indirect-call-judges-only-a-by-value-struct-argument.md),
[three refactors that change the compiler's bytes](issues/archived/2026-12-19-three-refactors-that-change-the-compilers-bytes.md) and
[the allocator lock's two x86 fences](issues/archived/2026-12-19-the-allocator-lock-keeps-two-x86-fences.md).

### The DCE compaction arc

Order: **aarch64 and riscv64 first, one repair model for both** (riscv64 exists since 6.8.1 and fills with no-ops as
aarch64 does, so the model is written once: § *The line after 6.8.1*, item 3; cheaper after 6.6.18's ESYSXLAT fold),
then PE / x86 Mach-O (no consumer today). Every target is correct today — the unsupported ones only skip the shrink,
and since 6.6.18 each names itself and its reason in the "compaction declined: <why>" note.

- ⚠ **aarch64 compaction must repair the resolved `bl <ESYSXLAT stub>` sites** (6.6.18 XLAT-2): a variable syscall
  number calls a shared per-class stub through a `bl` with no fixup-table entry and no position registry, and
  `ESYSX_STUBS`'s site list is drained before FIXUP — a code-moving pass must find them itself. `wp_compact` returns 0
  for EVERY aarch64 target today (`src/common/ir.cyr`), so arm64 Mach-O and aarch64 ELF never compact.
- **`kernel;` layouts decline since 6.6.20** (REVBE-01: FIXUP patches data addresses against the PRE-compaction
  code size while the kernel emitters place `.bss` / `.rodata` after the POST-compaction size, so every string and
  global address pointed 162 KB high on agnos — [issue](issues/archived/2026-10-10-agnos-kernel-dce-compaction-moves-data.md),
  agnos-filed, with real image-room pressure). The arc's kernel bite repairs the data base after compaction (or
  freezes it, as `_wx_dbase_frozen` does for EMITELF_USER) so a kernel image shrinks again — **shipped in 6.7.11** (INF-5: a `kernel;` image and a `CYRIUS_WX=0`
  executable compact, the data moving with the code; a `--pie` kernel and aarch64 still decline / NOP-fill), with the
  kept-dead-body call retarget the agnos review found.
- **PE and x86 Mach-O decline** (since v6.6.1) because both reach a live import / stub table through a rip-relative
  disp32 the compaction pass does not repair, and both compute file geometry before elimination runs. Declining was the
  right release fix (they emitted binaries that faulted before `main`), but it leaves them on NOP-fill. ELF still
  eliminates for real (123,048 → 16,552 B, −86.5 %). **The repair is two things that land together:** (1) repair the
  rip-relative shape in `wp_compact` — every `disp32` whose target did not move by the same delta is re-patched; the
  same repair unblocks `_pie_mode` compaction, so never build a PE-only version; (2) re-run `_pe_layout(S)` after
  compaction (and the Mach-O equivalent) so section geometry, RVAs and `PointerToRawData` describe the emitted code —
  with the ftype=4 IAT-reference fixups patched AFTER that re-layout, since their displacement is computed from
  `_pe_idata_rva`. ⚠ Order matters: fixing geometry without displacements, or the reverse, gives a binary that looks
  fine and faults later — the shape that cost three attempts at v6.5.72.
- **Acceptance**: `tests/gates/codegen/dce_pe_macho_layout_declines_compaction.sh` is **inverted** — axes 1-2 assert
  PE and Mach-O shrink *and still run* (verified by RUNNING on cass and ach — the defect class is "smaller and
  broken"); axis 3 (ELF still eliminates) is unchanged. Re-grep the decline / `_pe_layout` / IAT-disp32 sites in
  `src/backend/x86/fixup.cyr` at the arc's open — the lines move.

- **Constant `if` arms folded at parse time** (DEAD-10 — [issue](issues/2026-10-08-constant-if-arms-not-folded.md),
  open by design, placed here 2026-10-09): an optimization, not a bug — the code that runs is correct; it needs emit-state
  snapshot / rollback on every backend, the same machinery family as compaction.

### `lib/net.cyr` §4 — per-arch socket syscall peers

`lib/net.cyr` still carries bare x86 numbers (`grep -c CYRIUS_ARCH lib/net.cyr` → 0) and works on aarch64 only because
nine ESYSXLAT x86-compat rows remap them. The sharp edge is gone (the issue closed at v6.5.7 + v6.5.11, deliberately
without §4) but the work is not: that remap is load-bearing for everything that calls `net.cyr` on aarch64, so this is
a migration — written up in [ecosystem-migration.md](ecosystem-migration.md) when it ships — not a deletion.

⚠ **Premise-check before this is pulled (2026-12-23).** [platform-status.md](../platform-status.md) calls `net.cyr`'s
x86_64 numbers **by design** ("the stdlib rule is the x86 number plus an `ESYSXLAT` row"), a gate holds both aarch64
rows per number (`tests/gates/platform/net_esysxlat_coupling.sh`), and 6.8.1's agent default a1 gives riscv64 the same
rule (a raw number under 1000 is x86_64's and is translated). If that rule stands, this entry is retired, not
scheduled: the user's call. It is not in § *The line after 6.8.1* for that reason.

### `lib/net.cyr` AF_UNIX

A design call, default **yes**: `net.cyr` grows a Unix-domain socket surface alongside INET.

### The native-TLS capability arc (placed 2026-10-09)

1–2 releases on top of 6.7.13's conformance bite: RSA client / server keys, the full certificate chain,
`certificate_authorities`, 1.3 second-flight reassembly past one record, a libssl `tls_set_groups`
([issue](issues/2026-10-08-native-tls-capability-limits.md) items 1–5, open by design). Capabilities, not defects;
item 2 changes what an existing multi-block PEM sends, so it is decided at the arc's open. Item 6 (X448 / secp521r1)
waits on constant-time implementations in sigil's source (roadmap-future.md).

### The public-constants `const` migration of cyrius `lib/` (placed 2026-10-09)

The folds' W2 ask ([issue](issues/2026-10-08-lib-public-constants-const-migration.md), open by design): a stdlib arc
that CHANGES WHAT COMPILES (a program that re-declares, assigns or takes `&X` of a converted name stops compiling), so
every name is the user's call at the arc's open, with a per-name collision survey of the folds and sandhi's
`HTTP_OK` / `HTTP_NOT_FOUND` patch planned with it.

### u128 as a value type (placed 2026-10-09)

u128 parameters, returns and struct fields carried as a 16-byte value — a call / return ABI change on five backends,
after 6.7.7's aarch64 pair-register fix. 6.7.13 closes the bug half (the capture miscompile; the other shapes refused by
name — [issue](issues/archived/2026-10-08-u128-params-returns-fields-captures.md)); this is the carriage half.
With riscv64 it is six backends since 6.8.1. Sequenced 2026-12-23 behind the value-record arc (§ *The line after
6.8.1*, item 6), where a 16-byte value kind is one row of the judge instead of a path in each position.

### The test-suite pass's long tail (placed 2026-12-12)

What 6.7.21 – 6.7.22's test-suite pass ([roadmap.md](roadmap.md) § 6.7.20 – 6.7.23) leaves by design: the 496 prose
mutation ledgers in gate headers become re-runnable mutants under its ratchet (the prose-only count can only fall; a
gate converts when it is next touched), and line / branch coverage joins phase E's executed-fn coverage. Acceptance:
the prose-only count at 0, and a branch-coverage figure per core `lib/` module recorded with a ratchet floor.

### The syscall families still unnamed by the stdlib

`setrlimit`, `ptrace`, `sched_getaffinity`, `pread64` / `pwrite64` — what remains of the surface v6.6.5 measured and
deliberately did not ship (per-family reasons in
[`issues/archived/2026-09-17-thoth-memfd-ftruncate-sendmsg-unnamed-pass-through-on-aarch64.md`](issues/archived/2026-09-17-thoth-memfd-ftruncate-sendmsg-unnamed-pass-through-on-aarch64.md)).
⛔ They are in the silent class: `_SYSX_MEANT` carries only numbers named in BOTH peers, so a NAMELESS number warns
nothing (raw 160 on the aarch64 fork is silent). Already shipped and no longer listed: Tier 1 at 6.6.8 (`unshare`,
`chroot`, `capget` / `capset`, `process_vm_readv` / `writev`, `pivot_root`) and `getrlimit` at 6.6.12.
- **`setrlimit` has no arg-shift blocker**: aarch64 has `setrlimit` **164** natively, as it has `getrlimit` 163 (measured
  under qemu at 6.6.16). It takes the getrlimit shape: a native declaration in the aarch64 peer, no ESYSXLAT row.
- **What is left is the warning interplay, not number collisions.** The aarch64 peer declares the NATIVE numbers —
  **117** ptrace, **123** sched_getaffinity, **67** / **68** pread64 / pwrite64, **164** setrlimit — which are neither
  sources nor products of the ELF-arm chain. `programs/gen_syscall_xlat.cyr`'s `is_native_a64` can only drop a warning
  row that EXISTS, and only **117** has one (x86 `setresuid`): declaring `ptrace` natively silences that live warning;
  123 / 67 / 68 / 164 have no row and warn nothing either way. So the one decision is `ptrace`'s: accept losing the
  setresuid-117 warning, or give `ptrace` a ≥ 1000 alias (as the 6.6.12 xattr band did). Re-check with
  `programs/gen_syscall_xlat.cyr` when the slot opens.
- **Acceptance**: every family named in `lib/syscalls_linux_common.cyr` (or the peer that owns it) with a Darwin arm, a
  row whose placement `esysxlat_row_order.sh` passes, and a runtime assertion in `tests/tcyr/crossos/` that fails when
  the number is wrong.

---

## A seed-rotation minor — only if a new seed is needed at all (user, 2026-10-09)

**Not scheduled — a consideration.** The seed (`bootstrap/asm`, 29,024 B, `bootstrap/SHA256SUMS`) assembles exactly one
input, `bootstrap/cybs.cyr`, and that input is inside all three of the seed's unchecked caps (6.7.11: input 115,974 /
131,072 B · labels 506 / 512 · code 22,200 / 65,536 B — [issue](issues/2026-10-08-seed-asm-silent-caps-input-labels-code.md)).
So nothing forces a new seed: v6.7.x only guards the one input (gate row S of `cybs_call_arity_named.sh` checks all
three caps since 6.7.11). **The trigger** is cybs.cyr outgrowing a cap — the label table is the tight one (6 left after
6.7.11's two cybs fixes, [the silent statement call](issues/archived/2026-10-08-cybs-undefined-fn-call-in-statement-silent.md)
and [the locationless syntax error](issues/archived/2026-10-08-cybs-bare-syntax-error-no-location.md), sized against it) — or
a deliberate decision to rotate. Derived again 2026-12-23, the gate's own way, on main and on 6.8.1's branch: input
121,408 / 131,072 B · labels 508 / 512 (4 left) · code 23,431 / 65,536 B.

**A stage-1 rung does not need a new seed** (the user, 2026-12-23: the compiler is to be written in full cyrius, "second
rung if benifetial" — [proposal](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md)).
With it cybs compiles a frozen copy of the compiler and never `src/` itself, so cybs's caps stop bounding the
compiler's source, and the trigger above is left with cybs's own fixes.

**If it happens, it is its own MINOR** (the user): a new seed is a new trusted root, so it never rides a patch and it
is never a reason to open 7.x — it opens a 6.x minor (a minor break). While the seed is open, everything about it is
done once:

1. **Bounds checks** on every fixed region (input, labels, code, and any other table): an over-cap input is refused
   with a message naming the cap, a non-zero exit and nothing emitted — never a silent truncation or overwrite.
2. **Headroom for future expansion**: caps sized for cybs's growth (its pending fixes, later rungs), not for today's
   cybs.cyr.
3. **Review and improvement while it is touched**: a full audit of `bootstrap/asm.cyr` (every fixed region and its
   offsets, the instruction subset, error paths and exit codes, messages that name file and line where the input has
   them), anything that simplifies the closure step, and size — the seed stays the smallest trusted base it can be.
4. **The trust procedure as one change**: `asm.cyr`, the committed `bootstrap/asm` and `bootstrap/SHA256SUMS` move
   together; the closure step (`cybs(asm.cyr) == bootstrap/asm`) and `scripts/seed-derive-cycc.sh` stay byte-exact; the
   release signature, install / CI hash checks and the trust-story docs are updated in the same release; the
   CHANGELOG and ecosystem-migration.md say what changed in the root and why.
5. **cybs work that needs more than the old headroom** rides with it — filed:
   [per-construct refusals and `file:line`](issues/2026-10-13-cybs-per-construct-refusal-and-file-line.md), the part
   of the bare-`syntax error` fix that did not fit (the user's option A, 2026-10-13, shipped the rest in 6.7.11).

---

## v6.8.x — Platform: RISC-V rv64

**Confirmed for v6.8.x (the user, 2026-12-19):** "RISC is goal of 6.8.x arc", with "repairs and found issues later since being
apart of the work after initial platform work". So after 6.8.0's two placed issues the minor is the platform
bring-up, and its repair releases follow. A couple of repairs may ride along with the platform work where they do not
conflict with it (the user, 2026-12-19: "a couple of repairs can be included, shouldn't conflict with primary platform
work"): one that changes a backend the port is being written against waits for the repair releases.

**Re-homed 2026-10-01 (user)** behind the v6.7.x language minor — the third deferral of the same shape (v6.2.x → v6.6.x
→ v6.7/6.8 → v6.8/6.9), each a deferral of worry, not intent. **The hardware**: an Orange Pi RV2 with 8 GB (8 cores, RVA22 + vector, Ubuntu 24.04), chosen
by the user on 2026-12-20 and on its way; the user's ESP32 boards are 32-bit or Xtensa and cannot serve. Wire it into the SSH
verification fleet beside pi / ecb / ach / cass when it arrives. Gates 1 – 3 below run under qemu and do not wait for it; gate 4 does.

The 4th platform peer after x86_64 / aarch64 / PE-x86_64. Substrate already landed: the typed-SIMD ABI, the real type
system and the struct-byval ABI (v5.10.x), the parser-to-emit named-op refactor (v5.11.x), and the v6.2.0
growable-region foundation (the new backend inherits the vec-backed pattern — no fixed-cap re-duplication).

**Scope**: `src/backend/riscv64/{emit,jump,fixup}.cyr`; `lib/syscalls_riscv64_linux.cyr`; `src/main_riscv64.cyr`;
`qemu-riscv64-static` for the bring-up probes + the rv64 hardware over SSH for the self-host verify; a CI matrix arm.

**Acceptance gates**:
1. `build/cycc_riscv64` emits valid rv64 ELF that `file(1)` identifies.
2. A single-syscall "exit 42" probe runs under `qemu-riscv64-static`.
3. Hello-world via `sys_write` + `sys_exit` runs under QEMU.
4. Self-host byte-identical on the **real rv64 hardware** over SSH — the non-negotiable cross-OS self-host gate.
5. `[release].cross_bins` in `cyrius.cyml` gains `cycc_riscv64`.

Premise-check the rv64 substrate at the arc's entry (CLAUDE.md *Planning & slots*); only the user re-orders it.

**The release outline** (the 6.8.0 open's scoping, 2026-12-20, refuted once; the plan and its evidence are in
`~/.cache/c6/680_rv64_partial.json`). 6.8.0 carries none of it: its performance issue changes the call / return paths and
the register picker the rv64 emitters are written against, so the port starts after it.
- **6.8.1** — the rv64 compiler self-hosts under qemu. First the shared seams, each with every existing compiler's OUTPUT
  byte-identical (their own bytes change): the 95 PE stubs aarch64 and cx each carry move into one shared file; the 26
  `_AARCH64_BACKEND` lines in 15 shared files become named target questions (16 mean "not x86"; 8 place the hidden result
  pointer, where rv64 takes x86's answer, a0); runtime.cyr's `a64` flag becomes a target id; the fork-list gates read one
  driver list derived from `src/main*.cyr`, with a census. Then one `src/main_riscv64.cyr` for both hosts (shown for aarch64
  under qemu), `src/backend/riscv64/`, the syscall peer and map, the 70 self-host emitters, the DCE scan. Gates 1 – 3, and
  a qemu rehearsal of gate 4 (r1 == r2 under qemu-riscv64). Beside the seams, a tooling bite:
  [cyrlint's init-order rule warns a "silent zero" that is an address or a constant](issues/2026-12-21-cyrlint-init-order-rule-warns-a-silent-zero-that-is-an-address-or-a-constant.md)
  (placed by the 6.8.0 integration, 2026-12-21). Two decisions for 6.8.1's open round, from the 6.8.0 dstub review:
  [a typed struct declaration initialised by a free call reads its own name](issues/2026-12-21-a-typed-struct-declaration-initialised-by-a-free-call-reads-its-own-name.md)
  and [a D1 stub's body is read for its syntax only](issues/2026-12-21-a-generic-stub-s-body-is-never-checked.md). And
  agnos's two filings (the user, 2026-12-21: "added issues by agnos will
  go into 6.8.1 work"), both waiting on agnos's `1.58.0` tag, which assigns the numbers:
  [the `thread_create` #117 – `thread_self` #120 peers, and `lib/thread_agnos.cyr` made concurrent](issues/2026-12-21-agnos-sys-thread-117-120-peers.md)
  and [`fd_wait_ready` on a pipe and on the keys, and `AO_APPEND`](issues/2026-12-21-agnos-epoll-keys-pipes-and-append-opens.md).
  And four finds of the 6.8.0 fold wave (2026-12-22, the agent's placement), three in `lib/` and one in sibci:
  [the native TLS system roots do not survive `alloc_reset()`](issues/2026-12-22-native-tls-system-roots-do-not-survive-alloc-reset.md),
  [`tls_set_idle_timeout` ends a live write](issues/2026-12-22-tls-idle-timeout-ends-a-live-write.md),
  [the Windows peer has no `sys_recvmsg`](issues/2026-12-22-windows-peer-lacks-sys-recvmsg.md) and
  [sibci renders `github.workspace` as empty](issues/2026-12-22-sibci-renders-github-workspace-empty.md).
- **6.8.2** — rv64 whole under qemu and shipped as a cross compiler (gate 5): scalar float, SIMD (per-lane scalar under
  RV64GC), u128, struct pairs, the remaining emitters, the CLI and install plumbing, a CI arm, the corpus column. Beside
  it, as a lane: [aarch64's `f32v4` / `f64v2` value forms run a kernel loop](issues/2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md)
  (a NEON direct value-form emitter; rv64's SIMD answers the same `_try_vec_direct` target question — placed by the
  6.8.0 integration, 2026-12-21).
- **Answered at 6.8.1's open** (the user, 2026-12-22): the baseline is **RV64GC**; the Orange Pi RV2 (`ssh rv`), up since
  2026-12-21, **joins as a fifth verification host in 6.8.1** (gate 4 moves into it from 6.8.3; the full corpus joins it in
  6.8.2). A raw syscall number under 1000 is x86_64's and is translated, the guide's rule (an agent default). The two
  binding questions: a use inside its own declaration's initialiser reads the outer binding, and an uncalled generic's
  body reports every type error. 6.8.1 also carries every open issue that is a repair: 18, the nine sigil's 3.16.0 release
  check filed among them ([issues/README.md](issues/README.md)).

## v6.8.x — the stdlib review arc, beside the RISC-V releases (the user, 2026-12-20)

The user, 2026-12-20: "also wanted to include in the 6.8.x arc was review of non folded stdlibs and making sure we go
through a do refactors / hardening / optimization passes. since we already did the compiler in 6.7". **Placement (the
user, 2026-12-20): beside RISC-V, as lanes** — each RISC-V release from 6.8.1 carries one phase of it as lanes of its own,
as 6.7.20 – 6.7.22 carried the stdlib and test-suite passes; the library's per-architecture code is hardened once, for x86,
aarch64 and rv64 together. Speed timings are taken in quiet moments between lanes, pinned to anshan's fast cores.

**Scope**: the non-folded stdlib, 111 files under `lib/` and `lib/unicode/` (about 74,000 lines at 6.8.0's open; the twelve
folds are their own repos, each released and refolded under its own discipline). 6.7.x's stdlib pass (P0 – P6,
[roadmap.md](roadmap.md)) measured speed and growth paths, and the test-suite pass (A – F) coverage; neither reviewed the
modules one by one for hardening or their API.

| Phase | Scope | Acceptance |
|---|---|---|
| S0 inventory | every module: lines, public fns, callers in lib / cbt / programs, `.tcyr` rows and executed-fn coverage (6.7.22's phase E), fuzz harness, bench rows; grouped into families (memory; strings, text, Unicode; collections; files, processes, syscalls; network, HTTP, WebSocket, TLS; encodings; time; threads and async; math and SIMD; test and bench support) | the table recorded; a family per lane; no `lib/` diff |
| S1 hardening | per family: lengths and sizes a caller or peer controls (overflow in size math, truncation), allocation failure paths, ignored error returns, per-architecture ladders that fail closed on a third architecture (absorbs the RISC-V plan's fail-closed sweep: the locks in alloc / freelist / poison, the 12 own-lib fences, `atomic_load_acquire` / `atomic_store_release`, dynlib / fdlopen declining off x86_64), parsers of outside input fuzzed, secrets cleared | every finding fixed in its release with its row (at most five filings a release); a census gate that fails on an architecture ladder with no arm or `#else` for a third architecture, mutation-proven; each parser has a fuzz harness |
| S2 refactor | duplicate helpers dissolved (the P6 kind), one error convention per family where they differ, DCE-dead fns checked against external API before removal, the public API read against `docs/api-surface.snapshot` | the differential corpus identical; `removed_symbol_census.sh` accounts for every removal (each one the user's call); `docs/retired-symbols.allow` updated |
| S3 optimization | P0's bench rows re-run pinned on anshan as the new baseline (no comparison with archaemenid's figures), rows for the modules 6.7.x did not bench, the hot paths S0 finds | outputs identical; interleaved A/B, min of five, load stated; no row slower beyond its spread |
| S4 docs | `docs/stdlib-reference.md` covers every public module, vidya's stdlib entries | `doc --check` green; the coverage count derived, not quoted |

S0 opens at 6.8.1 beside the seams; the phases after it ride the following RISC-V releases in order, sized at each
release's open against what the port's lanes touch (a family the port is editing that release waits for the next).

---

## What comes after v6.x

**v6.x is not capped** (user, 2026-06-11): the cycle grows further before any major bump — v6.7.x (the language arc) →
v6.8.x (RISC-V) are the current pins, and more v6.x minors can follow before v7.0.0.

v7.x scope is open; its known invariants are in [roadmap-future.md](roadmap-future.md) § *v7.0 commitments* (no binary
rename at v7.0.0; the prior-major slot rotates to the last v6.x `cycc`).

### Usability / adoption readiness

Whether v7 is a *full public* release is an open question (user, 2026-06-11: "sovereign and usage — whether its full
public is still in question"). Sovereign + usable is the committed direction, so this debt is worth paying regardless
of a launch date ([`docs/audit/2026-06-10-deep-dive-review.md`](../audit/2026-06-10-deep-dive-review.md)):

- **Licensing (LEGAL-01)** — a hard blocker *if/when* it goes public. The GPL-3.0-only stdlib is source-included into
  every consumer binary with no runtime-library exception, and `sigil.cyr` elects the GPLv2-only leg of dual BSD/GPLv2
  code (GPL-3-incompatible). Needs legal review and a linking-exception decision. (The only genuine 7.x item.)
- **Trust story — resolved**: sovereign release signing (`cyrsign` Ed25519), integrity / pinning, and seed → cycc
  derivation (`build/cycc` is machine-derivable from the 29 KB seed, byte-identical).
- **Diagnostics — the error-reporting half shipped in v6.4.x** (column + excerpt v6.4.60, multi-error recovery
  v6.4.62, the reserved-word diagnostic naming the token v6.4.77).
- **Debug-info (DWARF) — still absent.** Crash localization to a fn and an offset (`CYRIUS_SYMS`) is written by every
  native backend since v6.3.23 ([crash-localization.md](crash-localization.md); not cx); what is absent is line-level
  information and anything a debugger reads. 6.x-line codegen work: it is a roadmap-future.md row, not a v7 item.
- **stdlib-reference coverage** — `docs/stdlib-reference.md` covers a subset of the `lib/*.cyr` modules (re-derive the
  gap; 65 of 99 at 2026-08-07, 106 modules now). Docs work, so it can ride the public-release track.
- **Toolchain evolution (LSP / formatter / linter)** — `cbt/` and `programs/` tooling: 6.x-line work, an `issues/` file
  (the cyrlint gates) when it has a concrete item.
- **The agnos peer** (`lib/*agnos*.cyr`) — agnos is a CONSUMER. Its peer changes when agnos files an issue against
  cyrius (`docs/development/issues/`), never proactively.
