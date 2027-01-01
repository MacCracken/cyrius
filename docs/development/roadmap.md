# Cyrius Development Roadmap — v6.8.x (active minor)

**Scope** — the **active minor** (v6.8.x, the RISC-V minor): the order of the work after 6.8.1, the platform plan, the
stdlib review beside it, the folded-stdlib follow-ups and where the backlog is. Shipped work does not stay here: each
release's record, with the user's decisions, is its [CHANGELOG.md](../../CHANGELOG.md) entry; one line per release is in
[completed-phases.md](completed-phases.md). The arcs placed around and after this minor are specified in
[roadmap_6.md](roadmap_6.md), the unpinned watching list is [roadmap-future.md](roadmap-future.md), volatile state is
[state.md](state.md). v6.7.x's shipped plan is [archived](archive/2026-12-23-roadmap-v6.7.x.md).

> ⛔ **Consumer work is never tracked here** (CLAUDE.md, top rule — user, 2026-10-08). This file holds the language,
> its toolchain and the folded stdlibs (what `lib/` vendors). A consumer's follow-ups live in that consumer's own
> roadmap — the last ones were moved out on 2026-10-08 — and a consumer meets a cyrius change at its own pin bump,
> through the CHANGELOG and [ecosystem-migration.md](ecosystem-migration.md). agnos is a consumer.

## Where we are

**Current head: v6.8.8** (2027-01-01) — `cyrius build --release` makes an optimized build on x86_64 Linux, Intel macOS and agnos, 21 % fewer cycles over eleven programs, and cycc is one itself; `?` goes on with the value of an `Option`'s `Some`; `k = 0;` takes a key out of memory; an if-expression of addresses copies the struct; a handle, a `Str`, a string literal and an operator's operand are held to their type in every place; a struct by value inside an `#inline` call arrives whole; `println` prints every value that the compiler knows is a number; `CYRIUS_IR` is gone; no ledger id spent · cycc **1,975,256 B** · `cycc-native-aarch64` **2,431,728 B** · **1,060** `.tcyr`, **699** in `crossos/`, all compile for riscv64 · **33** fuzz harnesses · **118** `lib/*.cyr` · **816** shell gates under `tests/gates/<bucket>/` · api-surface **7,051** · `release-gate.sh` GREEN on `8b9e3e5d8`: check.sh 820 / 820 shell gates, the driver 128 / 128, 0 SKIPs, ecb · ach · cass · pi · rv on the whole corpus

> Every figure above is DERIVED (2026-10-08), never carried. `version-bump.sh` rewrites only the stamp's version and
> the `(…)` after it — re-derive the rest at each release (`find tests/gates -name '*.sh' | wc -l`, …). Keep the stamp
> at the start of its line with no nested parentheses in its parenthetical, or
> `tests/gates/toolchain/version_bump_doc_anchors.sh` goes red.

## The line after 6.8.1 — the order (the user, 2026-12-23)

Set in one planning round after a review of the language (the user, 2026-12-23, while 6.8.1 closed). Arcs in sequence:
where a minor ends is the user's, each arc's size is stated by the user at its open, and dense minors are fine ("I
don't have a problem with dense minors"). The user set the boundary on 2026-12-27: items 1 – 6 stay v6.8.x ("we will keep
6.8.x as is"), items 7 – 11 are v6.9.x, and a seed rotation, if there is one, is part of v7.0.0. This section holds
placements and links; an item's text is its proposal or its section, here or in [roadmap_6.md](roadmap_6.md).

**Inside v6.8.x**

1. **6.8.2** — ✅ riscv64 whole and shipped as a cross compiler, `#inline` on the compiler's hot accessors
   ([the rung proposal](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md) § B0 is done with it), and
   from S1's scoping the one security repair and the group list. Record: CHANGELOG [6.8.2].
2. **6.8.3** — ✅ the stdlib review's S1, hardening, a release of its own (the user, 2026-12-23: "yeah I am fine with splitting out stdlib
   hardening into its own release"): [stdlib-review.md](stdlib-review.md) § *S1*. Record: CHANGELOG [6.8.3].
3. **6.8.4** — ✅ **rv64 finished as a platform**: shipped natively (a tarball, the installer, a CI arm; 6.8.1's a3), and
   [a bare-metal riscv64 target](proposals/archived/2026-12-23-a-bare-metal-riscv64-target.md) (the user: "yes; we have hw but
   doen't need to support agnos on rv64 in 6.8").
4. **One pass over the fixed-width backends, aarch64 and riscv64 together** (✅ 6.8.4, with S2's parts that change no behaviour. After S1; "later in 6.8.3+", the user, 2026-12-23): the compaction repair model
   ([roadmap_6.md](roadmap_6.md) § *The DCE compaction arc*, written once for both), then the coroutine frame (for
   aarch64 and riscv64; cx refuses an `async fn` that suspends in its body). PE, x86_64 Mach-O, x86_64 `--pie` and `shared;`
   followed in 6.8.6. What of the stdlib review's S2 changes behaviour is 6.8.10's ([stdlib-review.md](stdlib-review.md) § *S2*).
   Record: CHANGELOG [6.8.4].
5. **Dead-code elimination as the default build** — ✅ 6.8.6 (the user, 2026-12-27: "default build will be DCE after we
   include Windows and Intel macOS targets capabilities"): every verb of the CLI that compiles a program leaves out what nothing
   uses; `dce = false`, `CYRIUS_DCE=0` or `cyrius build --no-dce` keep it
   ([the measurements](proposals/2026-12-23-efficiency-from-the-seed-to-the-libraries.md)). S3 and S4, which stood beside it,
   are 6.8.11 and 6.8.10. Record: CHANGELOG [6.8.6].
6. **What is left after 6.8.8** (the user, 2026-12-31: "Yes, all four"): 6.8.9 the source limits, the twelve folds on 6.8.8 and repairs, 6.8.10 the stdlib's conventions and its documents,
   6.8.11 the stdlib's speed, 6.8.12 the v6.8.x closeout. Each has its paragraph below.

**6.8.5** — ✅ a slice is given its length or refused and its elements are reached in place, the first bites of the stdlib
review's S3 (niyama's search, decimal text), `--poison` gives no address a second owner, and the repairs of the language, the
library and the tools that the user placed with them (2026-12-25). Record: CHANGELOG [6.8.5].

**6.8.6** — ✅ Windows and Intel macOS take dead code out, and then the default build does (item 5); [FAE and
DUST](proposals/2026-12-28-agnos-fae-executable-format-and-dust.md), agnos's own program format (its items 1 – 3; the user, 2026-12-28: "can we
get it added to this release"); and the four repairs the user decided at the open. Record: CHANGELOG [6.8.6]. Two items of that proposal are
left: DUST's line data (item 4) comes with § *Line-level debug information* in v6.9.x, one record and two writers; signing a finished file
(item 5) follows, unplaced.

**The optimizer and its IR**, after 6.8.6: a release of its own inside v6.8.x, beside S3's speed work and before item 7's stage-1 rung
(the user, 2026-12-28: "add to later roadmap work where performance and improvements are being done to stdlibs / before cybs work";
"it can be a release of its own just keep it in the 6.8.x workloads"): [the issue](issues/archived/2026-12-28-ir3-is-correct-but-leaves-the-hot-loops-as-they-are.md).
It is two releases (the user, 2026-12-29, after the scoping built both parts):

**6.8.7** — ✅ what needs no IR and helps every build, on x86_64, aarch64 and riscv64: operands, arguments and addresses in registers, a division by a constant
without a divide. Eight counted loops run 11 to 52 % fewer instructions on x86_64, 20 to 40 % on aarch64 and 45 to 70 % on riscv64, and the compiler compiles the
same source in 15 to 46 % less time on four of the five machines (5 % on Windows). `programs/dev/oracle.cyr` writes programs together with what they must print, and
a gate runs them. Beside it: a function that ends without a `return` gives 0, what one spelling of a wrong value refuses every spelling refuses, `o = &o2;` copies,
three library asks, and all twelve folds on pin 6.8.6. Record: CHANGELOG [6.8.7].

**6.8.8** — ✅ the pass that rewrites whole functions, asked for by a switch, on x86_64 Linux, Intel macOS and agnos: it reads a function back from its own code and
writes it again with its values in registers. `cyrius build --release` and `[build] release = true` ask for it, and cycc itself is built with it; `CYRIUS_IR=1` to `3` are
gone. With it the eight issues that the user placed here (2026-12-30 and 2026-12-31): `?` on an `Option` returns the `None`, an if-expression of addresses copies the struct,
a handle, a `Str`, a string literal, a `cstring` and an operator's operand are held to their type in every place, `k = 0;` takes a key out of memory in every build,
`none()?` and `**(&pa)` do not crash, and a name is looked up on agnos (against a fake kernel, no agnos was booted). A struct by value inside an `#inline` call arrives
whole, which 6.8.0 to 6.8.7 did not always do on x86_64. What the emitters still left: stores, arguments, constants, and the operands of aarch64 and riscv64. `println`
prints every value that the compiler knows is a number, ganita compiles for cx, `cyrius soak` runs a project's tests, `cyrius check --with-deps` says ok only for what it
compiled, and for sandhi 1.15.0 a second try with TLS 1.2 can be announced and a failed connection says why. Five folds. Record: CHANGELOG [6.8.8]. The loop work that
follows the pass is item 10, after v6.9.x's compiler work; the other architectures are item 9; the place of each source line is § *Line-level debug information*.

**The four releases after 6.8.8** (proposed on 2026-12-31 and confirmed by the user the same day: "Yes, all four"). They run in this order; what each one holds in detail is
settled in its question round, at its open.

**6.8.9** — the source limits and repairs (the user, 2026-12-31: "makes sense to get it in before closeout"): [64 MiB of source, the tables
that would be the next limit with it, and a warning before a limit is reached](issues/2026-12-31-a-program-built-from-many-libraries-reaches-the-24-mib-source-limit.md)
("lets get it to 64MB for time being"); **all twelve folds on pin 6.8.8**, released and vendored again; and what 6.8.8 leaves open: [four forms that read a word where a struct is
meant](issues/2026-12-31-four-forms-that-read-a-word-where-a-struct-is-meant.md), [questions on what a few spellings mean](issues/2026-12-31-questions-on-what-a-few-spellings-mean.md), which
are the user's, in one round at the open, and [a TLS 1.2 server's warning that ends our handshake](issues/2026-12-31-a-warning-unrecognized-name-ends-our-tls-handshake.md);
with two filings of joshua's from 2027-01-01: [a hash table that can be given back](issues/2027-01-01-a-hash-table-cant-be-given-back.md) (the user: "let that be that last of issue adding before taking on
work"), and [a strict form of the generated JSON readers](issues/2027-01-01-generated-json-readers-have-no-strict-form.md).
And nidhi's of the same day, the last that came in: [the license notices of the math that the stdlib is ported from](issues/2027-01-01-the-notices-of-the-ported-math.md), in `lib/math.cyr` and in ganita.
⛔ **The list is closed** (the user, 2027-01-01: "thats it no more issues added via outside repos to 6.8.9", "don't want too much scope creep"): what another repo files from then on, in cyrius or in a
fold, goes to a later release.
The round was answered on 2027-01-01 ("Yes, all"): an operator whose function has an untyped parameter is refused for a struct over 8 bytes, arithmetic with a `Str` is refused everywhere, the last
two places that stored an address copy the struct, every whole number prints and a float is refused, and two lines that compiled and crashed are refused.
The folds (the user, 2026-12-31: "bring all the folded libs up to date onto latest cyrius 6.8.8 to be folded in 6.8.9, as apart of the release so the folded libs take advantage of
the new compiler"): their releases start when 6.8.8 is tagged. Each runs its suite and its benches plain and as an optimized build (`CYRIUS_RELEASE=1`, for `test` and `bench`
take no `--release`), so the pass is proven on every library, and drops what it worked around in older compilers. sigil's constant-time census counts conditional branches, and an
optimized build has the test of a loop twice: it needs a table of its own there. On 6.8.8's tree an optimized build makes each library 7 to 39 % smaller than 6.8.7 did,
niyama with its tables the least, and writes nearly every function of each again, ganita's float code too: what it leaves has an `asm` block, a `defer` or a `secret var` in it.
sandhi's release is a minor, 1.15.0 (the user, 2026-12-31: "flip to 1.15 line
and take care of the cookie jar task"): a cookie jar with rules by setting and by domain, as browsers have, and voyager's three filings of that day: a followed redirect that says where it ended, names on agnos, and
TLS 1.2 where the caller allows it, with the reason when a TLS connection fails. A cookie for a
whole domain is taken only when the program can tell a public suffix, a function of the program undoes a `Content-Encoding`, and a POST stays a POST after a 301 or 302 unless an option says GET.
mabda's release is a minor too, 4.6.0 (the user, 2027-01-01: "4.6.0 is fine to move to"), and repairs every issue that is filed there ("make sure all mabda filed issues are
repaired"), nine so far: BC7 compression with less than the whole search and in several threads, the block compressors as a bundle of their own, 3D textures, a stencil, arrays with
smaller copies, files and blocks into one layer, writing a part of a texture, what the native compilers for AMD and NVIDIA refuse today, and DirectXTex's license notice at its tables. What only
a card can prove runs on the two machines with one before its tag (mabda's roadmap, v4.6.0).
bayan and ganita take what joshua filed there on 2027-01-01: the place of every JSON value, TOML and CYML written and not only read, and public names for ganita's steps with two and three f64s.
vani learns to play where PipeWire has the sound card (the user: "vani learns it", "it can be a module like vani-pipewire"): a module with a bundle of its own, folded beside `lib/vani.cyr`.

**6.8.10** — the stdlib review's S2, the part that changes behaviour, with S4 ([stdlib-review.md](stdlib-review.md)): one error convention for each family, public names that
nothing needs removed, one allocator core in the place of five files that each have their own, then `docs/stdlib-reference.md` and vidya's stdlib entries for what came out. It
changes programs: each convention and each removal is the user's decision, in one round at the open.

**6.8.11** — the rest of S3, the stdlib's speed, after 6.8.10 so that nothing is tuned that then changes; and a second release of each fold that calls what 6.8.10 changed. sigil, sankoch and bayan get
[the notices of the code they took over](issues/2027-01-01-three-folds-have-no-notices-in-their-source.md) with it. A candidate that 6.8.8 measured: an `#inline` function may read a word of a struct argument in place more
often (today once for a global and on aarch64 and riscv64; up to 3 for a global on x86_64, 2 on the two others, and 4 there behind a `*S` local would pay). It widens 6.8.8's agent default b13: another thread can
show two values of one word.

**6.8.12** — the v6.8.x closeout ([cycle-discipline.md](cycle-discipline.md)).

**v6.9.x** (the user, 2026-12-27: "will be apart of 6.9.x work"), after the v6.8.x closeout

7. **Compiler and language.** [The stage-1 rung](proposals/2026-12-23-the-compiler-written-in-full-cyrius-through-a-stage-1-rung.md) (the compiler
   written in full cyrius; the user: "yes - full cyrius - second rung if benifetial"), then [one value record and one
   type reader for expressions](proposals/2026-12-23-one-value-record-and-one-type-reader-for-expressions.md) (the user:
   "Yes, scope it"), then the value features that wait on it: [roadmap_6.md](roadmap_6.md) § *u128 as a value type*,
   tuple element types, typed fn pointers, [the enum
   proposal](proposals/archived/2026-12-02-data-carrying-enum-variants.md)'s stage 3, and a Future that carries more
   than one word.
8. **The placed library arcs**, as lanes free up, each in [roadmap_6.md](roadmap_6.md) under its name: § *The
   native-TLS capability arc*, § *`lib/net.cyr` AF_UNIX*, § *The syscall families still unnamed by the stdlib* (with
   riscv64 arms from the start), § *The public-constants `const` migration*, and the TypeScript arc (§ *Placed arcs*
   below). § *The test-suite pass's long tail* stays beside them, where it was: the user's list does not name it.
9. **Backends and debugging**, each in [roadmap_6.md](roadmap_6.md) under its name: § *The pass over whole
   functions and integer register allocation for aarch64 and riscv64*, § *Line-level debug information* and § *32-bit RISC-V (rv32), bare metal*.
10. **More speed**, after all of item 7 (the user, 2026-12-30: "more speed work after all the compiler work in 6.9, if new seed make 7.0
    sooner than later speed in 7.x more likely"). So it is v6.9.x's, or 7.x's where a new seed brings v7.0.0 forward: the one kind of code
    generation that 7.x may hold. What it is: work that a loop repeats and need not, the comparison that ends a loop, a choice between two
    values without a branch, cheaper calls and small functions in place, and vector code for a loop, which is a watching row of
    [roadmap-future.md](roadmap-future.md) today. The measure is C (the user, the same day: "its really C we have to compete with"), on four
    programs, 6.8.7 beside `gcc -O2`: the prime sieve takes 1.4 times as long, Collatz 2.2, Fibonacci 4.0, the matrix product 4.1. Go, whose
    compiler is its own as Cyrius's is, is the mark on the way: level on Fibonacci, 1.2 times on the sieve and 1.15 on Collatz, 2.4 on the
    matrix product. An optimized build of 6.8.8 is nearer on three of the four, and not on Fibonacci:
    [the closed issue](issues/archived/2026-12-28-ir3-is-correct-but-leaves-the-hot-loops-as-they-are.md) has the loops, and what was tried.
11. **Security**: the next full audit and its repairs, the minor's last release work before its closeout (the last full
    audit was 6.7.18's). The process: [CLAUDE.md](../../CLAUDE.md) § *Security Audit Process*.

**v7.0.0**: a seed rotation, only if a new seed is needed at all (the user, 2026-12-27: "if we need a seed rotation make it
apart of 7.0.0"): [roadmap_6.md](roadmap_6.md) § *A seed rotation*. The rest of 7.x is § *7.x* below.

## v6.8.x — Platform: RISC-V rv64

**Confirmed for v6.8.x (the user, 2026-12-19):** "RISC is goal of 6.8.x arc", with "repairs and found issues later since being
apart of the work after initial platform work". So after 6.8.0's two placed issues the minor is the platform
bring-up, and its repair releases follow. A couple of repairs may ride along with the platform work where they do not
conflict with it (the user, 2026-12-19: "a couple of repairs can be included, shouldn't conflict with primary platform
work"): one that changes a backend the port is being written against waits for the repair releases.

**Re-homed 2026-10-01 (user)** behind the v6.7.x language minor — the third deferral of the same shape (v6.2.x → v6.6.x
→ v6.7/6.8 → v6.8/6.9), each a deferral of worry, not intent. **The hardware**: an Orange Pi RV2 with 8 GB (8 cores,
RVA22 + vector, Ubuntu 24.04), chosen by the user on 2026-12-20, up since 2026-12-21 as `ssh rv`, and the release gate's
fifth host since 6.8.1 (the user, 2026-12-22). The user's ESP32 boards are 32-bit or Xtensa and cannot serve.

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
- **6.8.1** — ✅ the riscv64 compiler self-hosts, under qemu and on the Orange Pi RV2, from ONE driver
  (`src/main_riscv64.cyr`): the compiler x86_64 builds, the one it builds and the one that builds are the same bytes. Gates
  1 – 4 hold, and the board is the release gate's fifth host (`ssh rv`, the user's D2; gate 4 moved into it from 6.8.3).
  Beside it the shared seams, the 18 open repairs, the twelve folds' refold and S0. Record: CHANGELOG [6.8.1].
  The baseline is **RV64GC** (the user's D1): no vector code, no compressed emission. A raw syscall number under 1000 is
  x86_64's and is translated (agent default).
- **6.8.2** — ✅ rv64 whole and shipped as a cross compiler (gate 5): floats, vectors lane by lane, `u128` and struct results, `cyrius
  build --riscv64`, `cycc_riscv64` in the x86_64 Linux release, every `.tcyr` of the corpus compiled for riscv64 and run on the
  board. Beside it aarch64's NEON value forms, six folds for riscv64, the round's four language answers and what they met.
  Record: CHANGELOG [6.8.2]. Not in it: dead-code compaction for riscv64 (the user, 2026-12-23: "can go later in 6.8.3+"). It
  came with aarch64's in 6.8.4.
- **6.8.3** — ✅ the stdlib review's S1 (below), and nothing of the port. The next fold wave carries [three folds' waits on a clock that
  cannot be read](issues/archived/2026-12-24-three-folds-wait-for-ever-where-the-clock-cannot-be-read.md) (6.8.4).
- **6.8.4** — ✅ rv64 finished: a release archive that a riscv64 machine installs, a bare-metal target with a flat image, dead code taken out and
  coroutines on aarch64 and riscv64. Beside it four folds, the round's six language shapes, `--emit-js`, and S2's parts that change no behaviour.
  Record: CHANGELOG [6.8.4]. Not run: a kernel image on a board (6.8.4's a17, one manual run of the user's).
- **6.8.5** — ✅ nothing of the port. What it repairs and makes faster holds on aarch64 and riscv64 too, and a kernel's load base that
  cannot be read is refused on x86_64 and aarch64 as on riscv64. Record: CHANGELOG [6.8.5].
- **6.8.6** — ✅ nothing of the port. riscv64 programs are built without their dead code by default as all others are, and a riscv64
  kernel linked in the upper half calls through a function's address (booted under QEMU). Record: CHANGELOG [6.8.6].
- **6.8.7** — ✅ nothing of the port. riscv64 gains the most from the speed work: the compiler compiles itself in 46 % less time on the board. Record:
  CHANGELOG [6.8.7].
- **6.8.8** — ✅ nothing of the port. A call's arguments and an operator's right side of any number of steps stay in registers on riscv64 and aarch64 as on
  x86_64. Record: CHANGELOG [6.8.8].

## v6.8.x — the stdlib review arc, beside the RISC-V releases (the user, 2026-12-20)

The user, 2026-12-20: "also wanted to include in the 6.8.x arc was review of non folded stdlibs and making sure we go
through a do refactors / hardening / optimization passes. since we already did the compiler in 6.7". **Placement (the
user, 2026-12-20): beside RISC-V, as lanes** — each RISC-V release from 6.8.1 carries one phase of it as lanes of its own (S1 alone has a release to itself, 6.8.3: the user, 2026-12-23),
as 6.7.20 – 6.7.22 carried the stdlib and test-suite passes; the library's per-architecture code is hardened once, for x86,
aarch64 and rv64 together. Speed timings are taken in quiet moments between lanes, pinned to anshan's fast cores.

**Scope**: the non-folded stdlib, 111 files under `lib/` and `lib/unicode/` (about 74,000 lines at 6.8.0's open; the twelve
folds are their own repos, each released and refolded under its own discipline). 6.7.x's stdlib pass (P0 – P6,
[its archived plan](archive/2026-12-23-roadmap-v6.7.x.md)) measured speed and growth paths, and the test-suite pass (A – F) coverage; neither reviewed the
modules one by one for hardening or their API.

| Phase | Scope | Acceptance |
|---|---|---|
| S0 inventory | every module: lines, public fns, callers in lib / cbt / programs, `.tcyr` rows and executed-fn coverage (6.7.22's phase E), fuzz harness, bench rows; grouped into families (memory; strings, text, Unicode; collections; files, processes, syscalls; network, HTTP, WebSocket, TLS; encodings; time; threads and async; math and SIMD; test and bench support) | the table recorded; a family per lane; no `lib/` diff |
| S1 hardening | per family: lengths and sizes a caller or peer controls (overflow in size math, truncation), allocation failure paths, ignored error returns, per-architecture ladders that fail closed on a third architecture (absorbs the RISC-V plan's fail-closed sweep: the locks in alloc / freelist / poison, the 12 own-lib fences, `atomic_load_acquire` / `atomic_store_release`, dynlib / fdlopen declining off x86_64), parsers of outside input fuzzed, secrets cleared | every finding fixed in its release with its row (at most five filings a release); a census gate that fails on an architecture ladder with no arm or `#else` for a third architecture, mutation-proven; each parser has a fuzz harness |
| S2 refactor | duplicate helpers dissolved (the P6 kind), one error convention per family where they differ, DCE-dead fns checked against external API before removal, the public API read against `docs/api-surface.snapshot` | the differential corpus identical; `removed_symbol_census.sh` accounts for every removal (each one the user's call); `docs/retired-symbols.allow` updated |
| S3 optimization | P0's bench rows re-run pinned on anshan as the new baseline (no comparison with archaemenid's figures), rows for the modules 6.7.x did not bench, the hot paths S0 finds | outputs identical; interleaved A/B, min of five, load stated; no row slower beyond its spread |
| S4 docs | `docs/stdlib-reference.md` covers every public module, vidya's stdlib entries | `doc --check` green; the coverage count derived, not quoted |

S0 ✅ shipped in 6.8.1 ([stdlib-review.md](stdlib-review.md)), S1 ✅ in 6.8.3, of S2 what changes no behaviour ✅ in 6.8.4, of S3 the first bites ✅ in 6.8.5. The rest of S2 is 6.8.10
with S4, the rest of S3 is 6.8.11 (the user, 2026-12-31): § *The line after 6.8.1*.

## Placed arcs — open by design (moved out of the bug queue)

- [Native TLS capability limits](issues/2026-10-08-native-tls-capability-limits.md):
  - items 1–5 go to [roadmap_6](roadmap_6.md), a capability arc on top of 6.7.12's conformance bite and its 6.7.14 residue, in v6.9.x;
  - item 6 goes to [roadmap-future](roadmap-future.md), pending constant-time X448 / P-521 in sigil's source.
- [Constant `if` arms](issues/2026-10-08-constant-if-arms-not-folded.md) → roadmap_6, beside the DCE compaction arc.
- [The public-constants `const` migration](issues/2026-10-08-lib-public-constants-const-migration.md) → roadmap_6:
  a stdlib arc that changes what compiles, with sandhi's patch planned at its open, in v6.9.x.
- [Build profiles and `[build] target`](issues/2026-10-08-manifest-build-profiles-and-target-unread.md) →
  roadmap-future: a CLI feature with two forks.
- [Poison guard pages](issues/2026-10-08-poison-guard-pages-unbuilt.md) → roadmap-future: P6's unbuilt step, which
  needs a PE `VirtualProtect` reroute.
- u128 carriage → roadmap_6, after 6.7.7's register fix, in v6.9.x behind the value record. The file itself closes in 6.7.14.
- [TypeScript language support](issues/2026-10-19-typescript-support-measured-against-one-projects-files.md) — its own
  arc AFTER the 6.7.18 audit (the user, 2026-10-19), in v6.9.x (2026-12-27), sized at its open: an in-tree conformance corpus organized by the
  language with byte-checked JS emit as the gate, a supported / refused matrix, the gaps fixed; it replaces the
  secureyeoman corpus measure, which leaves the gate in 6.7.16.

## Folded-stdlib follow-ups (cyrius's own work)

The twelve folds — sakshi, sigil, bayan, sandhi, ganita, niyama, mabda, vani, yantra, yukti, patra, sankoch — are the
language's own stdlib. A fix lands in the fold's SOURCE repo and is released there, then re-vendored byte-identical
(`cmp` against the tag's `dist/`) with its `docs/ecosystem.md` row updated. Each fold's own roadmap holds its longer
list (W2 left there: public `const` / `bool` sweeps in each repo's own minor, traits for hand-rolled dispatch after
checked `dyn`, sigil 3.14.0's cbank retirement, …; sandhi's libssl session-resumption test). Filed here:

- [cyrius's own `lib/` still spells its public constants as `var` — the public-constants-are-`const` migration (asked by the folds' W2 sweeps)](issues/2026-10-08-lib-public-constants-const-migration.md)
- **Constraints on any fold release**: never change the fold API cyrius's own `lib/` calls (sigil's 73 fns, 8 of them
  private `_x509_*` / `_ecdsa_*` used by `tls_native_hs12` / `hs13` / `tls.cyr`; sakshi's 6 in `log.cyr`; bayan
  `base64_encode` in `ws` / `ws_server`; sandhi `sandhi_server_find_header` in `ws_server`). cyrius must not make the
  stdlib internals the folds use `private` (bayan `_sb_grow_a` / `_sb_die`; niyama `_uc_decode_utf8` /
  `_uc_canonical_reorder` / `_uc_emit_utf8`; ganita `_f64_rem_pio2`). A `const` beside a same-name `var` is a
  hard error (sandhi `HTTP_OK` / `HTTP_NOT_FOUND` against `lib/http.cyr` is why sandhi's public consts wait). Adopting
  6.7.x syntax raises a fold's minimum toolchain.
  yantra's `dist/` is untracked: its refold is `cyrius distlib` at the tag.

## The backlog — `docs/development/issues/`

The backlog is [`issues/`](issues/) (user, 2026-10-08: "issues that are backlogged should have issue/ filed, not sit
in the roadmap"): one file per item, each with a repro and a `**Placement:**` line. This file carries placements and
links only. Only the user promotes an unplaced item into a release. The open queue, with each file's placement, is
[`issues/README.md`](issues/README.md) § *Open queue*. Placed later-minor work (the constant `if` arms, `net.cyr` §4,
AF_UNIX, the syscall families, the aarch64 and riscv64 passes, line-level debug information, rv32) is in
[roadmap_6.md](roadmap_6.md); unpinned features (`tantu`, auto-vectorization, …) are in [roadmap-future.md](roadmap-future.md).

## 7.x — public-release ONLY

The language book + legal (licensing / public-release prep). **No codegen, runtime or platform work ever lives at
7.x — if it compiles code, it is 6.x.** Two exceptions, the user's: a seed rotation, if one is needed, is part of
v7.0.0 (2026-12-27; [roadmap_6.md](roadmap_6.md) § *A seed rotation*), and if that brings v7.0.0 forward, the speed work of item 10 above is
more likely 7.x's (2026-12-30).

## Open questions — standing defaults, not a queue

Each item carries its default and work starts under it; a genuine fork is asked in one line, that turn — never parked
here as "owed".

1. **The self_compile budget and the growth-tax audit — the later performance track owns both** (user, 2026-07-29;
   the audit is likely dropped, decided at that track's opening review). Input: **1,175 ms · 1,806,240 B at 6.7.6**
   (923 ms · 1,586,184 B at 6.6.19; the old ≤ 700 ms / ≤ 1.20 MB pair is exceeded on both halves — an input to
   re-decide, not a missed target). At 6.8.0: 2,625,152 B, and 337 ms in its gate run on anshan (on archaemenid, the
   box of the 6.7.6 figure, 6.7.24 took 556 ms). What a self-compile's time is made of was measured on 2026-12-23:
   [the efficiency proposal](proposals/2026-12-23-efficiency-from-the-seed-to-the-libraries.md). Record the outcome
   here.

## Standing notes — traps this minor must not re-learn

- **A batched release** runs strictly sequentially; parallelism is only INSIDE one, in git-worktree lanes where each
  file has one owning lane and every cross-lane hunk travels as a named hand-off patch to a named merge step. At most
  two `src/` lanes, one of which commits `build/cycc`; the binary is rebuilt once on the merged tree (fixpoint +
  seed-derive), `build/cycc-native-aarch64` once with `cyrius pulsar`. Ratchets and censuses (`CORPUS_FLOOR`,
  `CYCC_CEIL`, the alloc census, the cross-compile allowlist, the self-sufficiency floors) are integration steps.
  **A per-lane green is not a merged green.**
- **A ledger id (`CYRIUS-YYYY-NNNN`) is spent in the commit that records it, and only for an actual security
  vulnerability** (attacker and boundary named). That commit moves the ledger
  (`docs/audit/2026-10-08-security-ledger.md`) and state.md's next-id.
- **Text handed into a cyrius string literal obeys the 6.6.11 lexer**: a driver `_gate("…")` description carrying a
  bare `"` or an unknown escape (`\<LF>`, `\q`) stops `programs/checks` compiling.
- **A fold's CI runs isolated, never by hand-extracted steps**: a clean `git archive` copy with `path` deps commented
  out, a throwaway `CYRIUS_HOME` (a copy of the pinned slot, an EMPTY dep cache) and a throwaway `HOME`, with GitHub's
  shell semantics (`bash -e` unless the workflow says `shell: bash`).
- **The `PARSE_RETURN` tail path has skipped a call-site obligation five times** (v6.3.36, v6.4.53, v6.5.1, v6.5.2,
  and `defer` at 6.6.7). The diverts are one predicate now (`_tc_must_divert`, parse/fn.cyr), so a new obligation is a
  new line THERE; grep the tail path for the SHAPE of any new `PARSE_FNCALL`-resident transformation.
  `EDEFER_SAVE` / `EDEFER_RESTORE` must preserve every return register of every return convention (x86: rax, rdx, r8,
  xmm0, xmm1; aarch64: x0–x3, q0, q1; cx: r0–r5) — a new return class that adds a register adds it there.
- **A filing's target list is a report about what the reporter builds, not about the bug.** Reproduce on every host
  that shares the path before scoping the fix (the v6.6.1 DCE issue said "PE only" while x86 Mach-O crashed on ach).
- **An all-identical codegen differential is evidence of a corpus blind spot**, not that a fix is inert: when a fix
  measures 0 diffs, add the shape to the corpus in the same release.
- **A "found by ports" test beats the gate that says the code compiles**: whenever a slot adds a platform-facing verb,
  the `tests/tcyr/crossos/` file is the deliverable.
- **A gate fixture in the wrong order is a vacuous gate**, and a fixture that shares the implementation's assumption
  proves nothing: mutation-prove the gate and check the mutation is reachable.
- **The FREED compiler-state scalar holes are a policy, not a work item**: the next new compiler-state scalar goes into
  a hole (`grep -n FREED src/main.cyr`), not a new slot in the band.
- **Language and syntax** (kept from v6.7.x's operating rule, the user, 2026-10-07): every language decision is the user's,
  asked at the arc's start and recorded with its date. Every new syntax ships with a `tests/tcyr/crossos/` file, a guide
  section and a vidya entry, and a new keyword is a new reserved word (`IS_KEYWORD_TOK`).
- **What a lane finds** is repaired where it was found when that is faster than writing the issue (the user, 2026-10-09), in
  its own commit with its row; a quick fix that changes what compiles is asked first. The rest is filed the same turn.
- **`src/`, `cbt/` and `programs/` are internal, free to move; `lib/` paths are the stdlib's public contract** (6.7.18's D2):
  reorganizing `lib/` keeps every old path working (a one-line include of the new home) and is the user's call per module.
- **Re-derive every count in this file at each release** — a number in a roadmap has nothing checking it.
