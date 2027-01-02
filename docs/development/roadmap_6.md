# Cyrius Development Roadmap — the placed arcs of 6.x

**Scope — forward only**: the arcs placed in the 6.x line outside the active minor's own plan (the constant `if` arms, and
v6.9.x's: the library arcs, the backends, debugging), a seed rotation (part of v7.0.0, and only if a new seed is ever
needed), and what follows v6.x. When each arc runs is [roadmap.md](roadmap.md) § *The line after 6.8.1*; what each one is, is
here. This file is no record of shipped work and no specification of the active minor.

| You want | Go to |
|---|---|
| The **active minor** (v6.8.x) | [roadmap.md](roadmap.md), the order of the arcs below included; do not copy its text here |
| What a **closed** minor shipped | [`CHANGELOG.md`](../../CHANGELOG.md), the record · [completed-phases.md](completed-phases.md), one line a release |
| **Unpinned / speculative** items | [roadmap-future.md](roadmap-future.md) |
| Durable process rules | [cycle-discipline.md](cycle-discipline.md) · [`CLAUDE.md`](../../CLAUDE.md) |
| Volatile current state | [state.md](state.md) |

> **PLACEMENT RULE (hard):** every technical item (code generation, runtime, platform, tools) lives in the **6.x line**, as an
> issue file with its placement. **Nothing technical is ever parked at 7.x**: 7.x is the language book and the legal work of a
> public release. If you are about to write a capability under a 7.x heading, stop. The two exceptions are the user's:
> a seed rotation, if one is needed, is part of v7.0.0 (2026-12-27; § *A seed rotation*), and if that brings v7.0.0 forward, the speed work after
> v6.9.x's compiler work is more likely 7.x's (2026-12-30; [roadmap.md](roadmap.md) § *The line after 6.8.1*, item 10).

## Closed minors

| Minor | Theme | Closed at |
|---|---|---|
| v6.0.x | Language cleanup + stdlib + native TLS | **v6.0.91** |
| v6.1.x | Backend codegen multi-arc | **v6.1.41** |
| v6.2.x | Platform expansion (bare-metal + dependency model) | **v6.2.52** |
| v6.3.x | Language refinements | **v6.3.45** |
| v6.4.x | SIMD on every backend, async, diagnostics, and a long run of repairs | **v6.4.86** (the closeout is .85; .86 took one fold) |
| v6.5.x | Performance and quality: the IR, register allocation, vectors in registers, `: stack` enums | **v6.5.73** |
| v6.6.x | `Result` as a value, then repairs; the manifest, distlib and `[embed]` | **v6.6.20** (the closeout, 2026-10-07) |
| v6.7.x | The language minor (traits, `dyn`, tuples, `const fn`, `bool`, inline arrays and enums, `f32`), its repairs, the stdlib and test-suite passes | **v6.7.24** (the closeout, 2026-12-19) |

A close number is the highest `## [6.Y.N]` heading of the CHANGELOG. **When v6.8.x closes,** add its row here and nothing else
of it.

**Budgeting.** Large minors are the norm (v6.0.x ran to .91, v6.4.x to .86, v6.5.x to .73): read a count of releases as a
planning aid, never as a limit (user, 2026-06-10: "no worries about patch size, just hardening and adding features").

---

## Placed arcs

Where they sit was set on 2026-12-23 and 2026-12-27: [roadmap.md](roadmap.md) § *The line after 6.8.1*.

- **v6.9.x** (items 7 – 10; the user, 2026-12-27 and 2026-12-30): u128 as a value type behind the value record, the native-TLS
  capabilities, AF_UNIX, the syscall families, the public-constants `const` migration, the aarch64 and riscv64 passes,
  line-level debug information, rv32, and more speed after the compiler work. The TypeScript arc is in roadmap.md § *Placed arcs*.
- **In neither of the user's lists**: the constant `if` arms (open by design), `lib/net.cyr` §4 (its premise is the user's to
  settle, below) and the test-suite pass's long tail (it stays beside the library arcs).

### The DCE compaction arc

**Done, but for the constant `if` arms.** Dead code leaves every kind of image but an `object;` file and cx bytecode, and the CLI
takes it out by default since 6.8.6 (not for `cyrius package`:
[issue](issues/2026-12-23-cyrius-package-compiles-without-the-build-keys.md)). On x86_64 the image is laid out once more behind the shorter
code, and every address is written again from the fixup table (`_fx_relay`, `src/backend/x86/fixup.cyr`); aarch64 and riscv64
share one pass of their own (`src/backend/common/dce_words.cyr`). No layout declines: only a table of the pass that cannot grow
does, and the compiler's note says which (`_dce_compact_why`, `src/backend/common/runtime.cyr`). Gates:
`dce_every_layout_compacts.sh`, `dce_x86_macho_compaction.sh`, `dce_word_compaction.sh`. Records: CHANGELOG [6.7.11], [6.8.4],
[6.8.6].

What is left of it:

- **Constant `if` arms folded at parse time** ([issue](issues/2026-10-08-constant-if-arms-not-folded.md), open by design): an
  optimization, not a bug. The code that runs is right, and the dead arm is only bytes and a compare. It needs to take emitted
  code back on every backend, which is close to what compaction does.

### `lib/net.cyr` §4 — per-arch socket syscall peers

`lib/net.cyr` spells its socket calls with x86_64's numbers on every target (`grep -c CYRIUS_ARCH lib/net.cyr` → 0), and the
compiler's table of system calls renumbers them for aarch64, riscv64 and macOS. A number of its own for each architecture would
change what everything that calls `net.cyr` depends on, so it would be a migration, not a deletion.

⚠ **Its premise is not settled.** x86_64's numbers are the rule and not an oversight: the guide's
[*Raw System Call Numbers*](../guides/cyrius-guide.md#raw-system-call-numbers) (rule 2) tells every program to write them,
`tests/gates/platform/net_esysxlat_coupling.sh` holds the row of each number of `net.cyr` on aarch64, riscv64 and arm64 macOS, and on
riscv64 every raw number under 1000 is x86_64's. If the rule stands, this entry is retired and not scheduled: the user's call. So
[roadmap.md](roadmap.md) § *The line after 6.8.1* does not name it.

### `lib/net.cyr` AF_UNIX (v6.9.x, 2026-12-27)

`net.cyr` has IPv4 and IPv6 sockets and no Unix-domain ones. The default is **yes**: it gets a Unix-domain surface beside them. Its
shape is decided at the arc's open.

### The native-TLS capability arc (placed 2026-10-09; v6.9.x, 2026-12-27)

1–2 releases: RSA client and server keys, the full certificate chain, `certificate_authorities`, a client's certificate chain
over 8 KiB in TLS 1.3, a libssl `tls_set_groups` ([issue](issues/2026-10-08-native-tls-capability-limits.md), items
1–5, open by design). They are capabilities, not defects. Item 2 changes what an existing PEM file with several blocks sends, so
it is decided at the arc's open. Item 6 (X448 / secp521r1) waits for constant-time implementations in sigil's source
([roadmap-future.md](roadmap-future.md)).

### The public-constants `const` migration of cyrius `lib/` (placed 2026-10-09; v6.9.x, 2026-12-27)

Asked by the folds ([issue](issues/2026-10-08-lib-public-constants-const-migration.md), open by design). It changes **what
compiles**: a program that declares a converted name again, assigns to it or takes its `&X` stops compiling. So every name is the
user's call at the arc's open, with a survey of the folds for collisions, and the change of sandhi's `HTTP_OK` /
`HTTP_NOT_FOUND` planned with it.

### u128 as a value type (placed 2026-10-09; v6.9.x, 2026-12-27)

u128 parameters, returns and struct fields carried as a 16-byte value: a change of the call and return ABI on every backend. Today
the compiler refuses each of the three by name (`` `u128` is not supported as a parameter type yet - pass `*u128` ``;
[the closed issue](issues/archived/2026-10-08-u128-params-returns-fields-captures.md)). It comes behind the value-record arc
([roadmap.md](roadmap.md) § *The line after 6.8.1*, item 7), where a 16-byte kind of value is one row of a table instead of a path
in each position.

### The test-suite pass's long tail (placed 2026-12-12)

What the test-suite pass of 6.7.21 and 6.7.22 ([its archived plan](archive/2026-12-23-roadmap-v6.7.x.md)) left by design:

- **Proofs that run again.** 365 of the 822 gates keep the proof that they can fail in prose, in their header (6.8.9); the others
  declare a mutant that the release gate plants again, or plant their own. `tests/gates/toolchain/check_gate_census.sh` prints the
  count and holds a ceiling on it. A gate is converted when it is next touched.
- **Line and branch coverage** beside the executed-function coverage of `cyrius coverage --exec`.

Done when no gate has its proof in prose only, and each core `lib/` module has a branch-coverage figure with a floor.

### The syscall families still unnamed by the stdlib (v6.9.x, 2026-12-27)

`setrlimit`, `ptrace`, `sched_getaffinity` and `pread64` / `pwrite64` have no name in the standard library (the reasons for each:
[the archived issue](issues/archived/2026-09-17-thoth-memfd-ftruncate-sendmsg-unnamed-pass-through-on-aarch64.md)).

⛔ On aarch64 a raw number of theirs is silent: the compiler warns only of an x86_64 number that the library names on both
architectures, so `syscall(160, …)`, meant as `setrlimit`, runs aarch64's own 160, `uname`, with no word. On riscv64 a warning
names each of them and says what to write (1164 for `setrlimit`).

- **`setrlimit`** takes the shape of `getrlimit`: aarch64 has it natively (**164**), so it is a declaration in the aarch64 peer and
  no row in the table of system calls.
- **`ptrace` is the one decision.** aarch64's own number is **117**, which is x86_64's `setresuid`, and today's warning about a raw
  `setresuid` rests on it: declaring `ptrace` natively takes the warning away. Either accept that, or give `ptrace` a private
  number (≥ 1000). The others (**123** `sched_getaffinity`, **67** / **68** `pread64` / `pwrite64`, **164**) have no warning to
  lose. Check again with `programs/gen_syscall_xlat.cyr` when the arc opens.
- **Done when** every family is named in `lib/syscalls_linux_common.cyr` or the peer that owns it, with a Darwin arm, a row
  that `esysxlat_row_order.sh` passes, and a test in `tests/tcyr/crossos/` that fails when the number is wrong.

### The pass over whole functions and integer register allocation for aarch64 and riscv64 (v6.9.x, 2026-12-27)

Both exist for x86_64 only. The pass of `cyrius build --release` (6.8.8) reads a function back from its own code into nodes and
writes it again. The nodes (`src/common/fn_nodes.cyr`) name no x86 register; what reads them and writes them is x86's
(`src/backend/x86/fn_read.cyr`, `fn_write.cyr`), and so is the hook at the end of each function (`x86/fixup.cyr`). The switch is
there for every target already: aarch64 and riscv64 take it and build as without it, until the stand-in in
`src/backend/common/foreign_shims.cyr` goes. The integer register picker of a plain build is a pass over x86 encodings
(`src/backend/aarch64/emit.cyr`: "aarch64 has no regalloc slots"), and a `switch` is a jump table on x86_64 alone. Float locals
live in registers on aarch64 (v16 – v31), not on riscv64. Built plain, the same compiler is 2,857,192 B for x86_64, 2,514,904 B for
aarch64 and 2,938,616 B for riscv64 at 6.8.9. What the pass would give there is NOT measured: it needs bench rows on pi and rv first. On
x86_64 it took a fifth of the cycles off eleven small programs, and 29 % off cycc's size.

The question at the arc's open is what a third and a fourth architecture need of their own beside a reader and a writer. Two
things are known from x86_64. Some facts stand in no instruction, and the emitters write them down as notes: how a call's
arguments were put in their registers, that a callee is `#naked`, that a large array or a `secret var` was there, that a call
never comes back. And what the plain build promises the pass has to keep: a wiped key, the registers that an `asm` block may find,
the frames that agnos's crash reports walk. [The measurements](proposals/2026-12-23-efficiency-from-the-seed-to-the-libraries.md).

### Line-level debug information (v6.9.x, 2026-12-27)

DWARF. Every native backend can say which function and offset an address belongs to
([crash-localization.md](crash-localization.md)); none writes which source line it came from, nor anything that a debugger reads.
To settle at the arc's open: which debugger it is for on each target, since Windows's read PDB files and not DWARF. agnos's DUST
wants the same data ([the FAE proposal](proposals/2026-12-28-agnos-fae-executable-format-and-dust.md), item 4): one record of which
line each instruction came from, and two writers.

### 32-bit RISC-V (rv32), bare metal (v6.9.x, 2026-12-27)

The user, 2026-12-20, for three boards they have: ESP32-C3 (RV32IMC), ESP32-C6 (RV32IMAC) and ESP32-S31 (RV32IMAFC, two
cores). The riscv64 backend's instruction encoders carry over, and so does
[its bare-metal target](proposals/archived/2026-12-23-a-bare-metal-riscv64-target.md). It is a target of cross compiling only:
each chip has about 512 KB of SRAM and no Linux, so cycc never compiles itself there, and its gate is a program run on the real
board. **Decide first, with the user**: how 64-bit values and 8-byte pointers map onto 32-bit registers, since a layout
change is a language change. Known gaps: the C3 has no atomic instructions (`atomic_cas`), and only the S31 has an FPU,
single precision (`f64` in software). Bring-up under `qemu-system-riscv32`; then the chip's image format and flashing. The
user's ESP32, S3 and S3R8 boards are Xtensa, a backend of its own, and not part of this.

---

## A seed rotation — part of v7.0.0, only if a new seed is needed at all (the user, 2026-10-09 and 2026-12-27)

**Not scheduled.** The seed (`bootstrap/asm`, 29,024 B, `bootstrap/SHA256SUMS`) assembles exactly one input,
`bootstrap/cybs.cyr`, and does not check its own three limits
([issue](issues/2026-10-08-seed-asm-silent-caps-input-labels-code.md)). That input is inside all of them, and gate row S of
`tests/gates/toolchain/cybs_call_arity_named.sh` holds it there:

| Limit | `cybs.cyr` at 6.8.7 | The seed's |
|---|--:|--:|
| input | 121,408 B | 131,072 B |
| labels | 508 | 512 |
| code | 23,431 B | 65,536 B |

So nothing forces a new seed. **The trigger** is `cybs.cyr` outgrowing a limit (the labels are the tight one: 4 are left) or a
deliberate decision to rotate.

**A stage-1 rung does not need a new seed** (the user, 2026-12-23: the compiler is to be written in full cyrius, "second
rung if benifetial" — [proposal](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md)).
With it cybs compiles a frozen copy of the compiler and never `src/` itself, so its limits no longer bound the compiler's
source, and only cybs's own fixes can reach them.

**If it happens, it is part of v7.0.0** (the user, 2026-12-27: "if we need a seed rotation make it apart of 7.0.0"). A new seed
is a new trusted root, so it never rides a patch. Up to v7.0.0 `bootstrap/cybs.cyr` stays inside the three limits, and a cybs
fix that needs more labels than are left waits for it. While the seed is open, everything about it is done once:

1. **Bounds checks** on every fixed region (input, labels, code, and any other table): an input over a limit is refused
   with a message naming the limit, a non-zero exit and nothing emitted, never truncated or overwritten in silence.
2. **Headroom**: limits sized for cybs's growth (its pending fixes, later rungs), not for today's cybs.cyr.
3. **Review and improvement while it is touched**: a full audit of `bootstrap/asm.cyr` (every fixed region and its
   offsets, the instruction subset, error paths and exit codes, messages that name file and line where the input has
   them), anything that simplifies the closure step, and size — the seed stays the smallest trusted base it can be.
4. **The trust procedure as one change**: `asm.cyr`, the committed `bootstrap/asm` and `bootstrap/SHA256SUMS` move
   together; the closure step (`cybs(asm.cyr) == bootstrap/asm`) and `scripts/seed-derive-cycc.sh` stay byte-exact; the
   release signature, install / CI hash checks and the trust-story docs are updated in the same release; the
   CHANGELOG and ecosystem-migration.md say what changed in the root and why.
5. **cybs work that needs more than the old headroom** comes with it: [a refusal that names the construct, the file and the
   line](issues/2026-10-13-cybs-per-construct-refusal-and-file-line.md).

---

## What comes after v6.x

**v6.x is not capped** (user, 2026-06-11): v6.8.x (RISC-V) and v6.9.x (the compiler in full cyrius, the library arcs, the
backends; the user, 2026-12-27) are placed, and more v6.x minors can follow before v7.0.0.

What v7.x holds is open; what is already decided about it is in [roadmap-future.md](roadmap-future.md) § *v7.0 commitments*.

### Usability / adoption readiness

Whether v7 is a *full public* release is an open question (user, 2026-06-11: "sovereign and usage — whether its full
public is still in question"). Sovereign and usable is the committed direction, so this is worth doing whatever the date of a
launch ([the review of 2026-06-10](../audit/2026-06-10-deep-dive-review.md)):

- **Licensing (LEGAL-01)** — a full public release waits for it. The GPL-3.0-only stdlib is compiled from source into every
  consumer's binary with no runtime-library exception, and `sigil.cyr` takes the GPL leg of the Linux kernel's SHA-NI code, which
  is under dual BSD / GPLv2: GPLv2 alone is not compatible with GPL-3. It needs a legal review and a decision about a linking
  exception. (With a seed rotation, the only item that belongs to 7.x.)
- **Debug information** a debugger can read: § *Line-level debug information*.
- **`docs/stdlib-reference.md`** has no section of its own for 37 of the 118 files of `lib/` (6.8.7; the folds are listed in one
  table): each is one platform's half or an inner part of another module. The stdlib review's S4
  ([roadmap.md](roadmap.md)) takes it.
- **Tools (LSP, formatter, linter)**: work of the 6.x line, an issue file when there is a concrete item.
