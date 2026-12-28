# Cyrius Development Roadmap — the placed arcs of 6.x

**Scope — FORWARD ONLY**: the arcs placed in the 6.x line outside the active minor's own plan (the DCE compaction arc, and
v6.9.x's: the library arcs, the backends, debugging), a seed rotation (part of v7.0.0, and only if a new seed is ever
needed), and the shape of what follows v6.x. When each arc runs is [roadmap.md](roadmap.md) § *The line after 6.8.1*; what each one is, is
here. Not a record of shipped work and not a spec for the active minor.

| You want | Go to |
|---|---|
| The **active minor** (v6.8.x) | [roadmap.md](roadmap.md) — the single authority, the order of the arcs below included; do not copy its spec here |
| What a **closed** minor shipped | [`CHANGELOG.md`](../../CHANGELOG.md) (source of truth) · [completed-phases.md](completed-phases.md) |
| **Unpinned / speculative** items | [roadmap-future.md](roadmap-future.md) |
| Durable process rules | [cycle-discipline.md](cycle-discipline.md) · [`CLAUDE.md`](../../CLAUDE.md) |
| Volatile current state | [state.md](state.md) |

> **PLACEMENT RULE (hard):** every technical / codegen / runtime / platform item lives in the **6.x line** or
> roadmap.md's unscheduled backlog. **Nothing codegen is EVER parked to 7.x** — 7.x is the language book plus
> legal-for-public-release, only that. This file has violated it four times (DWARF, incremental compilation, LSP /
> formatter / linter evolution, agnos alignment — each found by a sweep, not by the rule): **if you are about to write
> a capability under a 7.x heading, stop.** The one exception is the user's (2026-12-27): a seed rotation, if one is
> needed, is part of v7.0.0 (§ *A seed rotation*).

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

## Placed arcs — the DCE compaction arc, the net migration and the library arcs (placed 2026-10-02; sequenced 2026-12-23)

Still 6.x. About 3–5 releases. v6.8.x is the RISC-V minor and opened with the platform work (the user, 2026-12-19);
where these arcs sit around it was set on 2026-12-23 and 2026-12-27: [roadmap.md](roadmap.md) § *The line after 6.8.1*.

- **v6.8.x** (item 4): what is left of the DCE compaction arc, then the default build that eliminates (item 5).
- **v6.9.x** (items 7 – 9; the user, 2026-12-27): u128 as a value type behind the value record, the native-TLS
  capabilities, AF_UNIX, the syscall families, the public-constants `const` migration, the aarch64 and riscv64 passes,
  line-level debug information, rv32. The TypeScript arc is in roadmap.md § *Placed arcs*.
- **In neither list of the user's**: `lib/net.cyr` §4 (its premise is the user's to settle, below) and the test-suite
  pass's long tail (it stays beside the library arcs).

**Placed at 6.8.0** (the first release after v6.7.x) — ✅ shipped 2026-12-21 ([CHANGELOG [6.8.0]](../../CHANGELOG.md): these six, kana's two filings and every find its sixteen lanes met, 23 issues): [inlined struct returns and float locals in registers](issues/archived/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md)
(6.7.23's D33) and [`lib/pam.cyr` refuses empty passwords — drop `nullok`](issues/archived/2026-10-22-pam-nullok-empty-password-authenticates.md)
(the user, 2026-10-22, at the 6.7.18 audit). Both stay at 6.8.0, ahead of the RISC-V
platform work (the user, 2026-12-19: "Keep it at 6.8.0"). Placed there by the 6.7.x closeout, each the agent's default until the user
says otherwise: [`(h).e` keeps a struct's first word](issues/archived/2026-12-19-a-struct-field-after-parentheses-keeps-its-first-word.md),
[what an indirect call does not judge](issues/archived/2026-12-19-an-indirect-call-judges-only-a-by-value-struct-argument.md),
[three refactors that change the compiler's bytes](issues/archived/2026-12-19-three-refactors-that-change-the-compilers-bytes.md) and
[the allocator lock's two x86 fences](issues/archived/2026-12-19-the-allocator-lock-keeps-two-x86-fences.md).

### The DCE compaction arc

**aarch64 ELF, riscv64 ELF and arm64 Mach-O shipped in 6.8.4**, `kernel;`, `--pie` and `CYRIUS_WX=0` images with them: one pass
for the word backends (`src/backend/common/dce_words.cyr`) reads each word that stays and writes it again for where its two
ends are, the `bl <ESYSXLAT stub>` sites included. What is left is PE and x86_64 Mach-O (no consumer today), x86_64 `--pie`
and `shared;`. PE and x86_64 Mach-O come first: with them the default build eliminates (the user, 2026-12-27; roadmap.md,
item 5). Each is correct today and only skips the shrink: it fills with no-ops, and since 6.6.18 names itself and its
reason in the "compaction declined: <why>" note.

- **`kernel;` layouts decline since 6.6.20** (REVBE-01: FIXUP patches data addresses against the PRE-compaction
  code size while the kernel emitters place `.bss` / `.rodata` after the POST-compaction size, so every string and
  global address pointed 162 KB high on agnos — [issue](issues/archived/2026-10-10-agnos-kernel-dce-compaction-moves-data.md),
  agnos-filed, with real image-room pressure). The arc's kernel bite repairs the data base after compaction (or
  freezes it, as `_wx_dbase_frozen` does for EMITELF_USER) so a kernel image shrinks again — **shipped in 6.7.11** (INF-5: a `kernel;` image and a `CYRIUS_WX=0`
  executable compact, the data moving with the code; an x86_64 `--pie` kernel still declines), with the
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
- **Where it stands, measured at 6.8.5** (`programs/cyrfmt.cyr`, bytes without and with `CYRIUS_DCE=1`): x86_64 ELF 97,360 →
  43,648 · aarch64 ELF 134,224 → 68,232 · riscv64 ELF 191,568 → 80,520 · arm64 Mach-O 180,792 → 98,872 · **PE 144,896 →
  144,384 · x86_64 Mach-O 102,400 → 102,400** · x86_64 `--pie` 97,360 → 96,896 · cx 227,576, the same. The decision is
  `_dce_compact_why` (`src/backend/common/runtime.cyr`), the pass `wp_compact` (`src/common/ir.cyr`), PE's geometry
  `_pe_layout` and `_pe_layout_caps` (`src/backend/pe/emit.cyr`), called around the pass from `FIXUP`
  (`src/backend/x86/fixup.cyr`).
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
scheduled: the user's call. It is not in [roadmap.md](roadmap.md) § *The line after 6.8.1* for that reason.

### `lib/net.cyr` AF_UNIX (v6.9.x, 2026-12-27)

A design call, default **yes**: `net.cyr` grows a Unix-domain socket surface alongside INET.

### The native-TLS capability arc (placed 2026-10-09; v6.9.x, 2026-12-27)

1–2 releases on top of 6.7.13's conformance bite: RSA client / server keys, the full certificate chain,
`certificate_authorities`, 1.3 second-flight reassembly past one record, a libssl `tls_set_groups`
([issue](issues/2026-10-08-native-tls-capability-limits.md) items 1–5, open by design). Capabilities, not defects;
item 2 changes what an existing multi-block PEM sends, so it is decided at the arc's open. Item 6 (X448 / secp521r1)
waits on constant-time implementations in sigil's source (roadmap-future.md).

### The public-constants `const` migration of cyrius `lib/` (placed 2026-10-09; v6.9.x, 2026-12-27)

The folds' W2 ask ([issue](issues/2026-10-08-lib-public-constants-const-migration.md), open by design): a stdlib arc
that CHANGES WHAT COMPILES (a program that re-declares, assigns or takes `&X` of a converted name stops compiling), so
every name is the user's call at the arc's open, with a per-name collision survey of the folds and sandhi's
`HTTP_OK` / `HTTP_NOT_FOUND` patch planned with it.

### u128 as a value type (placed 2026-10-09; v6.9.x, 2026-12-27)

u128 parameters, returns and struct fields carried as a 16-byte value — a call / return ABI change on five backends,
after 6.7.7's aarch64 pair-register fix. 6.7.13 closes the bug half (the capture miscompile; the other shapes refused by
name — [issue](issues/archived/2026-10-08-u128-params-returns-fields-captures.md)); this is the carriage half.
With riscv64 it is six backends since 6.8.1. Sequenced 2026-12-23 behind the value-record arc ([roadmap.md](roadmap.md)
§ *The line after 6.8.1*, item 7), where a 16-byte value kind is one row of the judge instead of a path in each
position.

### The test-suite pass's long tail (placed 2026-12-12)

What 6.7.21 – 6.7.22's test-suite pass ([its archived plan](archive/2026-12-23-roadmap-v6.7.x.md)) leaves by design: the
496 prose mutation ledgers in gate headers become re-runnable mutants under its ratchet (the prose-only count can only
fall; a gate converts when it is next touched), and line / branch coverage joins phase E's executed-fn coverage.
Acceptance: the prose-only count at 0, and a branch-coverage figure per core `lib/` module recorded with a ratchet
floor.

### The syscall families still unnamed by the stdlib (v6.9.x, 2026-12-27)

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

### IR passes and integer register allocation for aarch64 and riscv64 (v6.9.x, 2026-12-27)

Both are x86-family only. The IR records x86 accumulator operations and its passes edit x86 bytes
(`src/main_aarch64.cyr`: "this fork never enables CYRIUS_IR"), the integer register picker is a pass over x86 encodings
(`src/backend/aarch64/emit.cyr`: "aarch64 has no regalloc slots"), and a `switch` jump table is x86's. Float locals do live
in registers on aarch64 (v16 – v31, 6.8.0). The same compiler is 3,044,160 B for x86_64 and 5,827,424 B for riscv64 at
6.8.5. What the passes would give is NOT measured: it needs bench rows on pi and rv first. The question at the
arc's open is whether the passes get a form that is not x86 bytes, so that a third and fourth architecture inherit them. It is answered
before this arc, in v6.8.x, by [the optimizer issue](issues/2026-12-28-ir3-is-correct-but-leaves-the-hot-loops-as-they-are.md)'s review.
[The measurements](proposals/2026-12-23-efficiency-from-the-seed-to-the-libraries.md).

### Line-level debug information (v6.9.x, 2026-12-27)

DWARF. Crash localization to a fn and an offset (`CYRIUS_SYMS`) is written by every native backend since v6.3.23 (not cx);
which source line an address belongs to is written by none, nor is anything a debugger reads. To settle at the arc's open:
which debugger it is for on each target, since Windows's read PDB files and not DWARF. agnos's DUST wants the same data
([the FAE proposal](proposals/2026-12-28-agnos-fae-executable-format-and-dust.md), item 4): one record of which line each instruction came from, and two writers.

### 32-bit RISC-V (rv32), bare metal (v6.9.x, 2026-12-27)

The user, 2026-12-20, for three boards they have: ESP32-C3 (RV32IMC), ESP32-C6 (RV32IMAC) and ESP32-S31 (RV32IMAFC, two
cores). The rv64 backend's instruction encoders carry over, and so does
[its bare-metal target](proposals/archived/2026-12-23-a-bare-metal-riscv64-target.md) (6.8.4). A cross-compile target only:
each chip has about 512 KB of SRAM and no Linux, so cycc never self-hosts there, and its gate is a program run on the real
board. **Decide first, with the user**: how 64-bit values and 8-byte pointers map onto 32-bit registers, since a layout
change is a language change. Known gaps: the C3 has no atomic instructions (`atomic_cas`), and only the S31 has an FPU,
single precision (`f64` in software). Bring-up under `qemu-system-riscv32`; then the chip's image format and flashing. The
user's ESP32, S3 and S3R8 boards are Xtensa, a backend of its own, and not part of this.

---

## A seed rotation — part of v7.0.0, only if a new seed is needed at all (the user, 2026-10-09 and 2026-12-27)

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

**If it happens, it is part of v7.0.0** (the user, 2026-12-27: "if we need a seed rotation make it apart of 7.0.0"; until
then it was to be a 6.x minor of its own, 2026-10-09). A new seed is a new trusted root, so it never rides a patch. Up to
v7.0.0 `bootstrap/cybs.cyr` stays inside the three caps, and a cybs fix that needs more labels than are left waits for it.
While the seed is open, everything about it is done once:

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

## What comes after v6.x

**v6.x is not capped** (user, 2026-06-11): the cycle grows further before any major bump — v6.7.x (the language arc) →
v6.8.x (RISC-V) → v6.9.x (the compiler in full cyrius, the library arcs, the backends; the user, 2026-12-27) are the current
pins, and more v6.x minors can follow before v7.0.0.

v7.x scope is open; its known invariants are in [roadmap-future.md](roadmap-future.md) § *v7.0 commitments* (no binary
rename at v7.0.0; the prior-major slot rotates to the last v6.x `cycc`; a seed rotation, if one is needed, is part of it).

### Usability / adoption readiness

Whether v7 is a *full public* release is an open question (user, 2026-06-11: "sovereign and usage — whether its full
public is still in question"). Sovereign + usable is the committed direction, so this debt is worth paying regardless
of a launch date ([`docs/audit/2026-06-10-deep-dive-review.md`](../audit/2026-06-10-deep-dive-review.md)):

- **Licensing (LEGAL-01)** — a hard blocker *if/when* it goes public. The GPL-3.0-only stdlib is source-included into
  every consumer binary with no runtime-library exception, and `sigil.cyr` elects the GPLv2-only leg of dual BSD/GPLv2
  code (GPL-3-incompatible). Needs legal review and a linking-exception decision. (The only genuine 7.x item beside a seed rotation.)
- **Trust story — resolved**: sovereign release signing (`cyrsign` Ed25519), integrity / pinning, and seed → cycc
  derivation (`build/cycc` is machine-derivable from the 29 KB seed, byte-identical).
- **Diagnostics — the error-reporting half shipped in v6.4.x** (column + excerpt v6.4.60, multi-error recovery
  v6.4.62, the reserved-word diagnostic naming the token v6.4.77).
- **Debug-info (DWARF) — still absent.** Crash localization to a fn and an offset (`CYRIUS_SYMS`) is written by every
  native backend since v6.3.23 ([crash-localization.md](crash-localization.md); not cx); what is absent is line-level
  information and anything a debugger reads. v6.9.x's: § *Line-level debug information*.
- **stdlib-reference coverage** — `docs/stdlib-reference.md` covers a subset of the `lib/*.cyr` modules (re-derive the
  gap; 65 of 99 at 2026-08-07, 106 modules now). Docs work, so it can ride the public-release track.
- **Toolchain evolution (LSP / formatter / linter)** — `cbt/` and `programs/` tooling: 6.x-line work, an `issues/` file
  (the cyrlint gates) when it has a concrete item.
- **The agnos peer** (`lib/*agnos*.cyr`) — agnos is a CONSUMER. Its peer changes when agnos files an issue against
  cyrius (`docs/development/issues/`), never proactively.
