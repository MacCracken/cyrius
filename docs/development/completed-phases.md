# Completed Phases

Historical record of all completed development phases.
For current work, see [roadmap.md](roadmap.md).
For detailed changes, see [CHANGELOG.md](../../CHANGELOG.md) (source of truth).

---

## Phase 0 — Fork & Understand
Forked rust-lang/rust, built rustc from source, mapped cargo registry codepaths.

## Phase 1 — Registry Sovereignty
Ark as default registry, git/path deps first-class, publish validation relaxed. ADR-001 documented.

## Phase 2 — Assembly Foundation
Seven-stage chain: seed → stage1a → 1b → 1c → 1d → 1e (63 tests) → cyrc (16384 tokens, 256 fns).

## Phase 3 — Self-Hosting Bootstrap
asm.cyr (1110 lines, 43 mnemonics), bootstrap closure, 29KB committed binary. Zero external dependencies. Byte-exact reproducibility.

## Phase 4 — Language Extensions
cc2 modular compiler (7 modules, 182 functions). Structs, pointers, >6 params, load/store 16/32/64, include, inline asm, elif, break/continue, for loops, &&/||, typed pointers, nested structs, global initializers.

## Phase 5 — Prove the Language
46 programs, 157 tests. 10-233x smaller than GNU. wc 2.4x faster.

## Phase 6 — Kernel Prerequisites
All 9 items: typed pointers, nested structs, global inits, for loops, inline asm (18 mnemonics), bare metal ELF, ISR pattern, bitfields, linker control.

## Phase 7 — Kernel (x86_64)
58KB kernel (hardened to 62KB in Phase 10): multiboot1 boot, 32-to-64 shim, serial, GDT, IDT, PIC, PIT timer, keyboard, page tables (16MB), PMM (bitmap), VMM, process table, syscalls.

## Phase 8 — Language Foundations (Tier 1)
7/8 complete: type enforcement (warnings), enums, switch/match, heap allocator, function pointers (&fn_name), argc/argv, String type. Block scoping deferred.
Standard library: 8 libs (string, alloc, str, vec, io, fmt, args, fnptr) — 53 functions.
Comparison-in-args fix: `PARSE_CMP_EXPR` + `setCC` codegen.
`assert.cyr` test framework library.

## Phase 9 — Multi-Architecture (aarch64) — Partial
Done: codegen factored into backends, aarch64 emit (61 fns), cross-compiler builds.
Remaining: instruction correctness, self-hosting on ARM, kernel port, cross-compilation.

## Phase 10 — Audit, Refactor, Stabilize — Partial
Done: kernel audit (23 issues fixed), compiler hardening (fixup + token guards), 17 new edge case tests.
Deferred: error message line numbers, performance pass, block scoping.

## Phase 11 — Prove at Scale (Crate Rewrites)
5 AGNOS crate rewrites in Cyrius:
- **agnostik** — 6 modules (error, types, security, agent, audit, config), 54 tests
- **agnosys** — syscall bindings (50 numbers, 20+ wrappers, sigset, epoll, timerfd)
- **kybernet** — 7 modules (console, signals, reaper, privdrop, mount, cgroup, eventloop), 38 tests
- **nous** — dependency resolver (marketplace + system), 26 tests
- **ark** — package manager CLI (44KB, 8 commands)
- **cyrb** — build tool (29KB, compile/test/self-host)
- Benchmarks and documentation updated
---

## v6.x minors — per-minor summary

Added 2026-07-29, when `roadmap_6.md` was re-scoped to forward-only (v6.6.x+) and its
per-minor narrative for v6.0.x–v6.4.x was removed. That narrative duplicated
[`CHANGELOG.md`](../../CHANGELOG.md), which stays the per-patch source of truth; this is the
one-line-per-minor retrospective index. Close numbers verified against the CHANGELOG's
per-minor max heading, not carried over from the deleted text.

| Minor | Theme | Closed at | Notes |
|---|---|---|---|
| **v6.0.x** | Language cleanup + stdlib + native TLS arc | **v6.0.91** | Opened the cycle (2026-05-19). The `cyrc → cybs` / `cc5 → cycc` rename landed here — the last binary-name change ever paid for. |
| **v6.1.x** | Backend codegen multi-arc | **v6.1.41** | PIE codegen x86→aarch64, `.gnu.hash`, TS/TSX→JS emit, bayan/ganita carve-outs. |
| **v6.2.x** | Platform expansion — bare-metal + dependency model | **v6.2.52** | Bare-metal target formalization, growable heap regions, the modules/module-groupings dependency foundation. Bare-metal deliverable #4 (the forbidden-module check) followed at v6.5.24. |
| **v6.3.x** | Language refinements | **v6.3.45** | Closures with lexical capture, monomorphized generics, async/await syntax, native f64/f32 arithmetic. The opt-in bounds-checked memory mode was *designed* here and never shipped (still 0 hits for `CYRIUS_BOUNDS` in `src/`). |
| **v6.4.x** | Staging minor → long reactive minor | **v6.4.86** | 86 releases. Closeout cut at **.85**; **.86** was the post-closeout sandhi fold. The SIMD compute arc and the other v6.4.x sections below cover it in more detail. |
| **v6.5.x** | Performance quality / generated-code, then a long reactive + repair minor | **v6.5.73** | Ran as lettered BANDS rather than one arc — A–E substrate / IR, F cross-BB regalloc, G–I repair and consumer filings, **J** macOS concurrency, **K** a mid-minor closeout (`.45`–`.47`) — then a long reactive + repair tail to the `.73` closeout (no `.74`: cut in error and re-cut as v6.6.0). Bands below; per release, the CHANGELOG. |
| **v6.6.x** | Value-form `Result`, then repair; the tooling tail (manifest, distlib, `[embed]`) | **v6.6.20** | One line per release below. |
| **v6.7.x** | The language minor — traits, trait-bounded generics, the missing common features, `const fn` | **v6.7.24** | Opened 2026-10-07, closed 2026-12-19; one line per release below, its plan [archived](archive/2026-12-23-roadmap-v6.7.x.md). |
| **v6.8.x** | Platform — RISC-V rv64, with the stdlib review beside it | active | Opened 2026-12-21; one line per release below, the plan in [roadmap.md](roadmap.md). |

---

## v6.8.x — one line per release (active)

The RISC-V minor ([roadmap.md](roadmap.md)). Each release's spec and the user's decisions are in its CHANGELOG entry.

| Release | Shipped | What it was |
|---|---|---|
| **6.8.0** | 2026-12-21 | The minor's open, no rv64 code yet: the six placed issues (PAM's empty password refused, a `;`-less `#assert` no longer hides the next fn from pass 1, `#inline` struct parameters and results, float locals in xmm6 – xmm15 / v16 – v31, the allocator lock's two x86 fences gone, three refactors), kana's two filings (a distlib profile on its base bundle, the git-dep cache race), sigil 3.14.10 and yantra 1.3.2 refolded, and every find of its sixteen lanes over six waves — 23 issues, D1 – D4 the user's, a1 – a36 agent defaults; no ledger id spent. Record: CHANGELOG [6.8.0] |
| **6.8.1** | 2026-12-23 | The riscv64 compiler self-hosts, under qemu and on an Orange Pi RV2 that joins the release gate as its fifth host; the shared seams (target questions, one foreign-stub file, one table of system calls, one driver table); the 18 open repairs; all twelve folds refolded on pin 6.8.0; the library's architecture ladders fail closed; the stdlib review's inventory (S0). D1 – D4 the user's, a1 – a17 agent defaults; ledger id 0061; five filings, all at 6.8.2. Record: CHANGELOG [6.8.1] |
| **6.8.2** | 2026-12-24 | riscv64 is whole and the x86_64 Linux release ships its compiler: floats, vectors, `u128`, struct results, `cyrius build --riscv64`, the whole corpus on the Orange Pi RV2; aarch64's NEON value forms and vectors in registers; `#inline` on the compiler's hot accessors; the named target used or refused by every verb; sakshi, sigil, bayan, sankoch, vani and sandhi released for riscv64 and refolded on pin 6.8.1; six issues closed. D1 – D4 the user's, a1 – a16 agent defaults; ledger id 0062; three filings. Record: CHANGELOG [6.8.2] |
| **6.8.3** | 2026-12-24 | The stdlib review's S1, hardening, a release of its own: 13 units and one they led to. The library gives the whole answer or a failure a program can test: HTTP and WebSocket messages, account files, ELF libraries, guard pages, the async runtime, the print helpers, clocks and times; Landlock whole; eleven fuzz harnesses, 742 library mutants, 98.0 % of the core library's fns entered; patra 1.17.7 refolded; one issue closed. D1 – D4 the user's, a1 – a8 agent defaults and others named there; ledger id 0063; one filing. Record: CHANGELOG [6.8.3] |
| **6.8.4** | 2026-12-25 | riscv64 finished as a platform: a release of its own (archive, installer, CI) and a bare-metal kernel image. On aarch64 and riscv64 an `async fn` awaits in its own body and `CYRIUS_DCE=1` takes dead code out. Five shapes refused and one taken; `--emit-js` writes every token or refuses the file; one copy of the helpers that library modules shared (S2's parts that change no behaviour); sigil 3.16.2, ganita 1.5.3, sandhi 1.14.13 and yantra 1.3.5 refolded; five issues closed. D1 – D11 the user's, a1 – a24 agent defaults, of which the user turned a21; no ledger id spent; five filings. Record: CHANGELOG [6.8.4] |
| **6.8.5** | 2026-12-27 | A slice is given its length wherever it is known, a value that has none is refused, and an element of a slice is read and stored in place. The language's repairs: a captured struct's bare name in a closure, a `#naked` fn's stack slots, a generic judged at an i64 nothing calls it at, a program's own `struct cstring`, a Future or a closure without memory; `object;` files and cyrld. Decimal text read faster; `--poison` gives no address a second owner; `async_timeout` on macOS ends all its body started; `cyrius deps` in any order of its tables; the installed library found outside a project on macOS and Windows; the aarch64 archive ships the tested compiler. sankoch 2.10.6, niyama 1.2.5 and sandhi 1.14.15 refolded; a new README and a website; fifteen issues closed. D1 – D10 the user's, a1 – a13 agent defaults and others named there; ledger id 0064; two filings. Record: CHANGELOG [6.8.5] |
| **6.8.6** | 2026-12-29 | Every program that the CLI builds is without the functions, globals and literals that nothing uses: Windows, Intel macOS, x86_64 `--pie` and `shared;` take dead code out, and it is the default (`dce = false` turns it off). FAE and DUST, agnos's own program format and its debug information. The language's repairs: a pointer to one struct is refused where a pointer to another is stored, a struct over 8 bytes behind the call of a generic function, a `Vec<..>` beside another type argument, the first statement behind a `case`; `case 6, 7:` is new, and a `case` with no body warns. Kernels: an x86_64 ELF32 ends by 4 GiB or is refused, and an aarch64 one can be linked in the upper half, where a call through a function's address and a closure work on every target. patra 1.17.8 refolded; `sys_sigtimedwait` and `sys_sigpending`; six issues closed. D1 – D5 the user's, a1 – a20 agent defaults, of which a10 was taken back, and others named there; no ledger id spent; five filings. Record: CHANGELOG [6.8.6] |
| **6.8.7** | 2026-12-30 | Every build is faster, with no switch: on x86_64, aarch64 and riscv64 an operator's operands, a call's last arguments and an address stay in registers, and a division by a constant has no divide; cycc is 13 % smaller. A function that reaches its `}` without a `return` gives 0; what one spelling of a wrong value refuses, every spelling refuses; `o = &o2;` copies. A `defer` that was not reached no longer runs, `await` of a float gives it on x86_64, and `xreadlink` reads a link on Windows. `sys_renameat2`, `sys_umask`, `env_block` on agnos. `programs/dev/oracle.cyr` makes programs together with what they must print. All twelve folds refolded on pin 6.8.6; five issues closed. D1 – D4 the user's, a1 – a10 agent defaults and others named there; no ledger id spent; two filings. Record: CHANGELOG [6.8.7] |

---

## v6.7.x — one line per release (closed at 6.7.24)

The language minor. Each release's spec and the user's decisions are in its CHANGELOG entry (traits: ADR-007); what
is still ahead is in roadmap.md.

| Release | Shipped | What it was |
|---|---|---|
| **6.7.0** | 2026-10-07 | Arc A, real traits (ADR-007): checked `trait` declarations and defaults, the mangled `T_Trait_m` qualified names, inherent `impl T`, `self` typed `*T` inside an impl, `Struct = *Struct` copies at both sizes, methods on nested fields and chains. Also the CI on Ubuntu 26.04 with current SHA-pinned actions, `cyrius --help` regrouped, cybs's 7-argument calls refused by name. |
| **6.7.1** | 2026-10-07 | C3, trait-bounded generics — a bound is a contract (`<T: Show + Eq>`, also on generic structs), with its prerequisites: struct type arguments on multi-parameter generics and generic-struct fields. `dyn` decided: compiler-checked, later in the minor. |
| **6.7.2** | 2026-10-07 | B1 `const` (an integer, f64 or string; top level and inside fns; folded wherever it appears) + C1 `const fn` (compile time in const contexts only; the pure subset, checked at the definition; a step budget). |
| **6.7.3** | 2026-10-08 | B2 `bool` / `true` / `false` / `!` (writes into a bool checked, reads 0 / 1) + a repair lane for the six filed issues (struct-argument type check, enum-constant assignment, tail call in a loop, `cyriusly cmdtools`, the `hashmap_fast` leak, the tools' attribute-line rule). |
| **6.7.4** | 2026-10-08 | B3, the if-expression: one expression per branch, `else` required, every branch one kind, anywhere an expression goes — const contexts and global array lists included. |
| **6.7.5** | 2026-10-08 | B5 `loop { … }` (contextual) and `do { … } while (c);` + B8 compound assignment on every lvalue (`>>>=`, the address taken once, `OP=` on a struct value refused); sankoch 2.8.2 refolded. |
| **6.7.6** | 2026-10-08 | Break 1: the W2 wave refolded (all twelve folds byte-identical to their tags); the high / critical backlog (u128 carry / compare, every f32 write rounds, struct-value codegen, the x86 stale-flags class, cx parity); `cyrius.cyml` git first with local development an explicit switch, and the `[test]` scope; `cyrius test <file\|dir>` absorbs `cyrius tests`; cybs stack arguments and its dropped bytes. Tag `722bba93`. |
| **6.7.7** | 2026-10-09 | B4 tuples (bridged to the multi-value returns, captured by type; `a, b = f();`) + B6 default and named arguments (constant defaults, every forward call arity-checked); four silent miscompiles fixed (aarch64 struct-pair registers, a by-value argument's order, a closure's comma, the odd-size global store); the backlog moved into `issues/`. |
| **6.7.8** | 2026-10-11 | Checked `dyn` (compiler-built, verified vtables; formed from a known pointer or a declared scalar) + C2, the opt-in bounds-checked mode (`p[i]` on typed pointers, `*p` at the element's width, slice stores, signed slice reads; the stdlib runs clean under it); the slice-operand crash since 6.7.5; cx 16-byte struct returns; trait signatures parsed; inference through `*Box<T>`. |
| **6.7.9** | 2026-10-11 | A repair batch (user): 39 issues in a quick lane (lib / fold gaps, tooling) and a critical / high lane (silent wrong values, memory corruption, the stray top-level `}`, closure / coroutine captures, cx crashes) — twelve behaviour changes approved at its open; yantra 1.0.10 refolded; the queue 118 → 101. |
| **6.7.10** | 2026-10-13 | B7: u8 / u16 / u32 / f32 struct fields packed (an ABI change), the handle line for locals and globals, size-independent struct copies, `&c` into a by-value parameter, struct fields / `*T` dereferences as operator left operands, the cstring / narrow / f32 derive and the Str decode fix; P5-B execution coverage (`cyrius coverage --exec`); the 6.7.9 fold wave refolded (sakshi, sigil, bayan, yantra, yukti); the doc sweep. cycc 2,114,376 B; gate GREEN on ecb / ach / cass / pi. |
| **6.7.11** | 2026-10-14 | Break 2, repair 1: 71 issues closed in seven worktree lanes over two waves — multi-value receives and returns, call arguments, struct copies and struct operators, generics and the frontend remainder, the preprocessor fast path / cybs / the kernel DCE compaction, the tools and CLI, `dir_list` and the agnos peers — under 45 decisions asked once at the open; the folds sakshi 2.5.10, sankoch 2.8.7 (the `_bre_err` collision with niyama, found at the merge), patra 1.16.2; 95 issues filed (6.7.12); cycc 2,223,320 B. |
| **6.7.12** | 2026-10-15 | Break 2, repair 2 — the platform release: 57 issues in five lanes, one wave — the fix-first language items (the `*V` address, the typed `var q = p` copy, D24 at the fn-pointer path), Darwin / aarch64 (XLAT-2 / XLAT-3, the per-thread macOS `sigprocmask`), Windows (`xflock`, `[embed]`, long symlinks, the trust store), stdlib · agnos · cx · TLS (the `WS_*` tie), the tools and CLI; at the open Break 2 became four repair releases and the audit 6.7.15; the fold bayan 1.6.0; 48 issues filed; cycc 2,244,696 B. |
| **6.7.13** | 2026-10-16 | Break 2, repair 3 — struct values: 76 issues in six lanes over two waves — struct values (dereferences, small / zero-size structs, `return &s`, inline `Str`, struct arguments into word pointers), multi-value returns (`ret2`, the fall-off value, wrapped pairs), the tools and CLI (the aarch64 `--win`, the lock after D19, `cyrius header`, the CLI dies by the signal again), receives and closures, vector values, Windows `xflock` re-lock — under 45 decisions asked once at the open; the folds patra 1.16.3, bayan 1.9.0, sandhi 1.13.1; INT-1 (an indirect call inside an inline replay, found by the docs pass); Break 2 gained 6.7.15; 65 issues filed (6.7.14); cycc 2,299,144 B. |
| **6.7.14** | 2026-10-17 | Break 2, repair 4 — generics, the frontend, infra (the heavier release): 137 issues in nine lanes over three waves — the IR arena (one alloc()'d arena for the six fixed IR heap bands: the heap-layout change), DCE / compaction (the kybernet cap), cybs, asm; generics (nested instance names, type arguments checked at every position); the frontend (diagnostics once, consts, globals, declarations, u128 parameters); the CLI (the macOS `--win`); the PE failure answers (cass joins the full-corpus hosts); struct values and inline `Str`; receives, closures and multi-value; the cx guest contract; vector values — under 61 decisions asked once at the open; the fold patra 1.16.4; 112 issues filed (6.7.15); cycc 2,433,512 B. |
| **6.7.15** | 2026-10-19 | Break 2, repair 5 — what 6.7.14 filed: 119 issues in seven lanes over four waves — wave 0 on main (the check driver's SIGPIPE; `parse_fn.cyr` split at its fmt / lint cap, byte-identical); generics (the `>>` High, type arguments at every position, pointer binding, trait signatures, diagnostics once); the frontend (constants, zone globals, late declarations, struct-literal commas); infra / tools (IR=3, cybs, asm operands and barriers, the DCE seed pass — self_compile 1,765 → 1,197 ms); platform (PE close / seek, the native-region warning, cxvm renumbering, the TypeScript front end on every compiler); structs (forward calls of a struct below, `*pp` copies, inline `Str`); vectors (the inline-replay High, vector calls into non-vector destinations, `*(&p)`); receives (known callees, struct results, top-level receives, tuple literals); the stdlib / fold defects the lanes found (`sys_dup2`, capture redirects, CYRIUS-2026-0036) — under 70 decisions asked once at the open and two at an integration; the fold patra 1.16.5; 107 issues filed — 7 lib / fold defects fixed in the release, 99 left open in 6.7.16, a repair release added for them; cycc 2,542,240 B. |
| **6.7.16** | 2026-10-21 | Break 2, repair 6 — what 6.7.15 filed and what 6.7.16's own waves found: 188 issues in sixteen lanes over five waves — wave 0 on main (the cross-project gates ripped out, `RG_SKIP_ALLOW` empty; the fold wave sigil 3.13.13, patra 1.16.6, yukti 2.3.18; the ProtectedRoots flag-1 measurement on cass); the frontend, structs, platform, tools, libfix (wave 1); the declaration zone, generic signatures (wave 2); generic binding, receives, p16, t16 (wave 3); f16, s16 and their split lanes f16b / s16b, pw (wave 4); 105 decisions (D1–D105), all as recommended; sandhi 1.13.3 refolded at the close; CYRIUS-2026-0037 (P3) recorded, not yet fixed; 23 left unplaced (the user: closed short of 0 for this release). cycc 2,822,280 B, ARM 3,084,584 B; self_compile 1,385 ms. |
| **6.7.17** | 2026-10-22 | The cleanup — every remaining placed issue: 22 issues in seventeen lanes over four waves — wave 0 on main (the fold wave bayan 1.11.0, sandhi 1.13.6, sankoch 2.8.9; D39–D90 keep the 50 changes 6.7.16 shipped beyond its decisions' text); gena, genr, genb, genc, vala, valb, valc, vald, fea, feg, plat, plst, tool (wave 1); feb, fec, fed (wave 2); zr (wave 3: the parse's diagnostics in source order); 111 decisions (D1–D109 the user's, all as recommended; D110, D111 the agent's recommended defaults); CYRIUS-2026-0037 fixed; the helper scripts converted to cyrius (`scripts/` holds no Python); D91 moved the full security audit and the refactor review to 6.7.18; 9 left open (6 placed arcs, 3 unplaced). cycc 2,923,536 B, ARM 3,153,176 B; self_compile 1,544 ms. |
| **6.7.18** | 2026-10-23 | The full security audit + the refactor / optimization review: the 2026-10-22 audit's 28 findings (eight surfaces, each re-verified) fixed in the release — 13 vulnerabilities CYRIUS-2026-0038 – 0050 (0038 P1; 0039 mitigated by the repository's fork-PR approval setting, the ach CI job kept), pam's `nullok` kept (refusal placed at 6.8.0); D1 the network parsers through fn-local slices, checked in every build, and a fuzz harness per family (16 in fuzz/); D2 the frontend's and the CLI's largest files in folders (the moves, then splits, splits2, cbtsplit); sixteen lanes after the moves — net, local, tls, splits, sigil, sandhi, bayan, tls-slots, splits2, cbtsplit, pipefail, giantfns, optimize (self_compile −29 % same-box), libs, cleanup, refold; the folds sigil 3.13.15, sandhi 1.13.7, bayan 1.11.1; 1 issue filed (6.8.0), 10 left open (6 placed arcs, 3 unplaced, 1 at 6.8.0). cycc 2,929,832 B, ARM 3,155,368 B; self_compile 978 ms. |
| **6.7.19** | 2026-12-11 | Repair release 1 after the 6.7.18 audit: the two proposals (string literals joined by `+`, D1 and a1 – a3; `memmove`, D2 and a4), the 25 High / top-Medium issues (no Critical existed), the refold of all twelve folds (sandhi 1.14.8 released mid-release, D8); D1 – D9 the user's (D9 at integration: a module's `private` covers that module), a1 – a13 agent defaults; eight wave-1 lanes and the refold (strcat, simd, alloc, parse, iotls, derive, net, memmove), then four integration waves for what they and the docs passes met — dp8, derive2, tidy; memfix, polish; agree, wsproc; jumpcap, wenv — two of them fixing regressions the release itself introduced (an aarch64 bare-metal copy fault; the `#derive` codecs past x86's jump-target table, now 256 fields of every kind); CYRIUS-2026-0051 – 0054 (four filed issues judged vulnerabilities); 32 issues archived, 8 filed (7 at 6.7.20, 1 unplaced), none High or Critical; 111 open. cycc 2,963,840 B, ARM 3,230,264 B; self_compile 1,071 ms (same-box +1.5 %). |
| **6.7.20** | 2026-12-13 | Repair release 2: the two proposals (`#deprecated` on a `var` / `const`, `path_which`), 36 issues, the refactor and speed pass (cycc 2,963,840 → 2,141,968 B, −27.7 %; self_compile 995 → 423 ms same-box), the refold (sakshi 2.7.1, sigil 3.14.6, patra 1.17.2, sandhi 1.14.9, niyama 1.2.2, yantra 1.3.1, bayan 1.11.4); D1 – D18 the user's, a1 – a17 agent defaults; CYRIUS-2026-0055 – 0056; 21 lanes over four waves |
| **6.7.21** | 2026-12-15 | Repair release 3: the two proposals (`lib/heap.cyr`, the stdlib binary heap, with a stable sort; exact `f64_fmod` / `f64_rem_euclid`), 30 issues (the 10 placed before the open, 20 picked at it), the stdlib pass P0 – P2a (the bench baseline, word-at-a-time string scans, the growth paths) and the test-suite pass A – C (`assert_skip`, no gate green on a do-nothing compiler, the surviving mutants killed), the refold (bayan 1.11.5, sigil 3.14.7, sandhi 1.14.10, sankoch 2.10.2); D1 – D8 the user's (D6 a struct value refused as a variant payload, D7 `offsetof(T, f)`, D8 an f32 argument binds `T = f32`), a1 – a44 agent defaults; no issue filed, no ledger id spent; 34 lanes over nine waves. cycc 2,141,968 → 2,227,056 B (+4.0 %), ARM 2,529,624 B; self_compile 442 ms. |
| **6.7.22** | 2026-12-19 | Repair release 4: the two proposals (integer-vector bitwise, shift and byte-lookup operations; inline fixed-size array fields), 30 issues, the stdlib pass P2b – P5 (allocator and thread lifetimes, print and walk syscalls, regex / Unicode / keccak, include weight) and the test-suite pass C (driver) – F (every gate honours `$CYCC` and has a proof, 882 gate mutants re-run by the release gate, coverage floors), the refold (yukti 2.5.1, mabda 4.5.4, vani 1.3.2, ganita 1.5.1, bayan 1.11.6 in two files, patra 1.17.3, sigil 3.14.8); D1 – D6, a12 – a15, f1 – f8 the user's, the other a-numbers agent defaults; three issues filed, CYRIUS-2026-0058 – 0060; 20 lanes over three waves. cycc 2,227,056 → 2,281,552 B, ARM 2,600,560 B; self_compile 484 ms. |
| **6.7.23** | 2026-12-19 | Repair release 5, the last before the closeout: the data-carrying enum variants proposal (an enum whose value holds its payload, `match` over it, its JSON and Debug derives), 21 issues (`f32` as a return type, a constant and beside literals, `f16`, `f64_fma`, exact and shortest float text, float expressions in registers, `#inline` for real helpers, seven options of `#derive`, `#derive(Debug)`, `mod` over globals and constants, local time, Unicode 18 and strict UTF-8, PCRE2's empty repeats, the agnos #116 wrapper), the refold of sigil 3.14.9 with its log; D1 – D33; 13 lanes over four waves |
| **6.7.24** | 2026-12-19 | The v6.7.x closeout: bayan 1.11.7 and niyama 1.2.3 refolded, one `hash_str`, the after-bench of the stdlib pass (150 rows against 6.7.21, none slower), the backlog placed (0 open in 6.7.x). Record: CHANGELOG [6.7.24] and cycle-discipline.md's ledger |

---

## v6.6.x — one line per release (closed at 6.6.20)

One line per release, except the repair window (6.6.1–6.6.6) and the repair batch (6.6.7–6.6.12), which ran as one
plan each; the CHANGELOG is the detail.

| Release | Shipped | What it was |
|---|---|---|
| **6.6.0** | 2026-09-07 | `Result` / `Option` / `Either` become the VALUE form (construction allocates zero bytes), shipped with the ecosystem; the v6.5.57 aggregate-copy P0 found at the cut. |
| **6.6.1–6.6.6** | 2026-09-08 → 09-20 | The repair window: the issue queue, the ecosystem-sweep repairs (.2/.3), the 59-release native-aarch64 `cyrius run/test` defect (.4), the nine 2026-09-17 issues (.5, the dep-cache tamper-check hardening item), the 27-bite follow-on (.6, CYRIUS-2026-0007/the file-marker forge (private visibility) bug). |
| **6.6.7–6.6.12** | 2026-09-27 → 09-30 | The repair batch: the 30 post-6.6.6 issues over three releases, then each release's review finds; CYRIUS-2026-0008 … CYRIUS-2026-0014. |
| **6.6.13** | 2026-10-02 | Memory fixes (narrow global init, arrays sized by element, closure struct copies, natural global alignment) + issues I1–I11; CYRIUS-2026-0015 … CYRIUS-2026-0018. |
| **6.6.14** | 2026-10-02 | Every remaining noted TLS issue + sigil 3.13.7; CYRIUS-2026-0019 … CYRIUS-2026-0022. |
| **6.6.15** | 2026-10-03 | sigil 3.13.8/3.13.9 (constant-time ECDH + signing), ECDHE on P-256 / P-384 across native TLS, the `secret var` epilogue leak, B0a interning; CYRIUS-2026-0023 … CYRIUS-2026-0024. |
| **6.6.16** | 2026-10-05 | Repair: silent miscompiles, the named struct argument as a COPY, one type-name resolver, plain-socket SIGPIPE, CA EKU, deps tag traversal, the hisab and sandhi filings; CYRIUS-2026-0025 … CYRIUS-2026-0026. Tagged without the cross-OS leg. |
| **6.6.17** | 2026-10-06 | The manifest release: P1 (`cyrius.cyml` as configuration, `--print-config`), P5-A (coverage over run programs), one top-level scan for all seven forks, pointer fields + linked lists, `p + n` by sizeof(T), the 6.6.16 lane-review finds, cybs's leading-`_` lexer (the seed broke past 2048 fns); CYRIUS-2026-0027. Cross-OS GREEN again. |
| **6.6.18** | 2026-10-06 | distlib + poison: P4 option 2 (the compile-verify fixpoint is the only sidecar authority; every bundle raw-includable), P6 `--poison` through an allocator seam (`alloc()` / arena redzones, exit 86, `--poison=ab`), the aarch64 ESYSXLAT compile-time fold (`cycc-native-aarch64` −35.2 %), DCE's "compaction declined: <why>" note, arm64-macOS `sxtw`; CYRIUS-2026-0028. Tag `010538b5`; the 12 folded stdlibs regenerated in one wave after it. |
| **6.6.19** | 2026-10-06 | The fold release: the 12 folds re-vendored byte-identical from the wave's tags (R1), `log` / `ws` / `ws_server` include their folds (R2), tls_native's mirror of sigil's leaves retired (R3); B0b string interning by index (self_compile −6.7 %); P2 `[embed]` + distlib `embed`, hardened before release (no CVE); x86-macOS real threads (T1) and `async_await_readable_ms` on macOS, Windows and agnos (A1 / A2). Tag `f5a5175a`. |
| **6.6.20** | 2026-10-07 | The closeout: the Closeout checklist as one audit (141 findings, the 44 P0–P2 bugs each confirmed by a second reviewer), fixed in parallel worktree lanes; plus three backlog items the user promoted (the redefined-fn binding, aarch64 calls with 262+ arguments, the `sizeof` / `mulh64` / `fncallN` names). The ledger is in [cycle-discipline.md](cycle-discipline.md). |

---

## v6.5.x — bands, and what each actually delivered

Added 2026-09-04 when roadmap.md was cleaned: that file had accumulated **seven stacked
per-slot blocks** (each once the "NEXT" pointer, each superseded by the next) plus four spent
reactive windows, ~950 lines of closed-minor narrative. CLAUDE.md's rule is that closed-minor
detail lives here and in the CHANGELOG; roadmap.md carries only what is still ahead.

| Band | Releases | Delivered |
|---|---|---|
| **A–D** | `.0`–`.33` | Visibility (`pub`/`private`), the preprocess/cap cascade, hash-flood seeding, `deps` hardening. |
| **E** | `.34` | IR substrate — `CYRIUS_IR=3` divergence 4 → 0. Three root causes, one per pass. |
| **F** | `.35` | Cross-BB regalloc. ⚠ The pinned premise ("it is ONE line") was HALF the story: that line is a deliberate v5.6.22 guard and reverting it alone failed 69 of 282; the unnamed second blocker was a lifetime cap of 5. |
| **G–I** | `.36`–`.42` | Two Criticals live in shipped releases (enum ≥2^62 → −1; aarch64 `sys_pause` issuing flock), agnos ABI parity to 105/105, REGFN quadratic 43.6 s → 23.9 s. |
| **J** | `.43`–`.44` | macOS concurrency. `.43` routed five Darwin primitives on both Mach-O backends; `.44` made arm64 threads REAL — and the roadmap's pinned mechanism (`bsdthread_register`) proved a dead end, measured EINVAL, because libpthread spends the one-shot registration first. `__got[5]` had been bound to `_pthread_create` since v5.6.6 and never used. |
| **K** | `.45`–`.47` | The closeout, run as nine parallel audit dimensions with an adversarial verify pass (7 of 8 attacked findings confirmed, 1 refuted). the include-length ifdef bug/the define-body copy overflow bug/the derive name-capture overflow bug, a closure param-drop, DCE unsoundness above 32768 fns, 24 mis-declared write lengths. |
| — | `.48` | Post-closeout: sigil 3.12.15 fold, and ESYSXLAT's Mach-O branch consolidated from 279 hand-written hex words to a computed emitter (byte-identical output, proven against a reference built beforehand). |

**The recurring lesson of the minor**, stated once because it recurred in every band: *a value
maintained by hand next to the fact it duplicates will drift, and a gate that pins the MECHANISM
rather than the PROPERTY stays green while it does.* Heap-map sizes vs regions, capacity-meter
denominators vs enforced caps, DCE bounds vs the fn ceiling, declared string lengths vs strings,
the TLS slot window vs `TLOCAL_MAX_SLOTS`, `_macho_arm_routes` vs ESYSXLAT — all the same shape,
all found in this minor, all now derived rather than copied.

---

## v6.4.x — SIMD Compute Arc (all four backends)

The one notable cross-release *arc* of the v6.4.x minor worth a single-glance
summary here (per-release detail is canonical in [`CHANGELOG.md`](../../CHANGELOG.md)).
A SIMD build-out that took cyrius from 128-bit f64 vectors to a complete
packed-SIMD stack — f32/f64/integer 128-bit + 256-bit AVX2 — emitting the
**first VEX/AVX instructions the toolchain has ever produced**, then completing
**Phase 5** so every verb runs on all four backends: x86 (SSE + AVX2), aarch64
NEON, Windows PE (value-form params + returns), and cx bytecode (per-lane scalar
loops). Phase 5 elementwise/dot on all four backends completed at v6.4.32 (all
ARM SIMD XFAILs removed at v6.4.30); the **value-form finish-outs** left mid-arc —
a duplicate-arg tail-call correctness fix on all targets + i64v2 packed multiply —
**closed at v6.4.53**.

- **v6.4.4 — Phase 1: f32v4** (128-bit, 4×f32) — the first f32 SIMD. addps/subps/mulps (`EMIT_F32V_LOOP` = the f64 packed loop minus the 66 prefix). Structured-descriptor sentinel −2121 (reserved band ≤ −2048, decoded by `util.cyr` `_vec_desc`). Builtin tokens 138–140. Full value-form ABI + `.field`-OOB / async-token-collision / param-mask review bugs fixed. `lib/simd.cyr` f32v4 wrappers (value + ptr).
- **v6.4.5 — Phase 2: f32 matmul ops** — `f32v_fmadd` (token 141, mulps+addps) + `f32v_dot` (token 142, two haddps horizontal reduce + `movd eax` 32-bit extract). `bench_f32_gemm` ~27× SIMD-vs-scalar.
- **v6.4.6 — Phase 3a: integer vectors** — i8v16 / i16v8 / i32v4 / i64v2 (+ unsigned `u*`) types + packed `iv_add`/`iv_sub`/`iv_mul` (tokens 143–145; 5th arg = compile-time lane-width literal). Descriptor-driven ABI generalization (`_is_simd128`/`_is_simd256`/`_is_simd_any` in `util.cyr`; signed = descriptor bit 1). Return-type rough-scan SIGSEGV closed for all future vectors.
- **v6.4.7 — Phase 3b: value-form typed integer ops** — `i32v4_add(a,b)` etc. + `iv_dp8` (token 146 — u8·i8→i32 widening int8 dot, the BitNet / b1.58 GEMM inner loop; pmaddubsw/pmaddwd/paddd). Param-mask redesign (class 1 = any 16-byte vector). `bench_i8_gemm` 64³ ~30×. **Integer-SIMD arc CLOSED.**
- **v6.4.8 — Phase 4 R1: f32v8** (256-bit, 8×f32) AVX2 elementwise — the **first VEX/AVX** the toolchain ever emits (2-byte C5 VEX). `EMIT_F32V8_LOOP` (vaddps/vsubps/vmulps ymm). Structured-descriptor sentinel −2153. Tokens 147–149. 256-bit value-return ABI generalized to `_is_simd256`. `simd_has_avx2()` CPUID runtime fallback (leaf 7 EBX bit 5 — AVX2 is NOT x86-64 baseline; wrappers branch AVX2-vs-2×SSE).
- **v6.4.9 — Phase 4 R2: f32v8 FMA + dot** — `f32v8_fma` (token 150, vfmadd231ps — the first 3-byte VEX / C4) + `f32v8_dot` (token 151, 8-lane vextractf128 reduce). `simd_has_fma()` (leaf 1 ECX bit 12 — a different CPUID bit than AVX2). `bench_f32v8_gemm` ~1.48× (256-bit vs 128-bit). **Phase 4 CLOSES — f32 SIMD complete on x86** (f32v4 128-bit + f32v8 256-bit, elementwise + FMA + dot).

**Phase 5 — the remaining three backends (v6.4.28–.32):**
- **v6.4.28 — aarch64 NEON f32v4** (`EMIT_F32V_LOOP`/`FMADD`/`DOT`, mirroring the f64 packed loop: `.2d`→`.4s`, `lsl #3`→`lsl #2`, +2→+4; **fmul+fadd, NOT fused fmla**, to match x86 rounding bit-for-bit; every hand-encoding llvm-mc-verified). Flips the `simd_f32v4` ARM XFAIL.
- **v6.4.29 — f32v8 came free** — the 256-bit wrappers fall through to the 128-bit `EMIT_F32V_LOOP` on ARM (2×128), so the `simd_f32v8` XFAIL was removed with no new emitter.
- **v6.4.30 — aarch64 NEON integer vectors** (`EMIT_IVEC_BINOP` width-dispatched add/sub/mul + `EMIT_IVEC_DP8` uxtl/sxtl+smlal int8 dot). The blocker was actually a *compile* failure (value-form 128-bit vector returns past the STUR/LDUR Q imm9 ±256 range), fixed with the `_EFP_ADDR_X9` fallback. **Removes the LAST SIMD XFAIL — Phase 5 aarch64 COMPLETE.**
- **v6.4.31 — Win64 PE value-form SIMD params + returns** (MS x64 by-pointer copy-in `ESTOREPARM_SIMD_WIN64` + retptr return); `simd_f32v4` 13/13 + `simd_ints` 21/21 on real cass. Also fixed a SIMD-return-convention regression on PE (since v6.4.6) and a regalloc disp↔index off-by-one.
- **v6.4.32 — cx bytecode SIMD codegen** — per-lane scalar loops for every flat-array verb (`_CX_VLOOP_BIN`) + new cxvm opcodes `f32widen` 0x66 / `f32narrow` 0x67 / `fsqrt` 0x68. Fixed two pre-existing cx local-addressing bugs the SIMD stash exposed (`ELOAD_LOCAL_ADDR` return-0 stub → `&local` aliased; scalar load/store disp missed the regalloc reservation `EFLADDR` had). Portable `.cyx` is now a byte-exact SIMD correctness oracle; cross-OS fixture runs SIMD on real hardware.
- **v6.4.53 — value-form SIMD finish-outs** (arc cleanup, deferred mid-Phase-5): the duplicate-arg `f(v,v)` tail-call path had no XMM second pass and returned garbage on ALL targets (the v6.4.31 guard covered only `_TARGET_PE`) — fixed everywhere; plus i64v2 packed multiply, the one integer op the "arc CLOSED" line at v6.4.7 had left unbuilt.

Only caveat: the aarch64 *native* 256-bit f32v8 emitters remain return-0 stubs never reached at runtime — `lib/simd.cyr` routes f32v8 through native f32v4 NEON, so the verb works; native 256-bit stays x86-AVX2-only. *(Since 6.5.49 those emitters delegate to the 4-lane NEON ones instead of returning 0.)*

## v6.4.x — other releases

Openers and interim work outside the SIMD arc:

- **v6.4.0** — `CYRIUS_MONOMORPH` default-on flip (generics default-on; `CYRIUS_MONOMORPH=0` opts out).
- **v6.4.1** — `alloc_reset()` zero-on-reset: closes a CVE-class memory-reuse info-leak across all four allocator backends.
- **v6.4.2** — agnos `sys_snd_*` audio syscall band (#64–#69) mirrored into `lib/syscalls_x86_64_agnos.cyr`.
- **v6.4.3** — f64v2/f64v4 value constructors + splat / lane-extract (pre-SIMD-arc surface solidification).
- **v6.4.10** — interim items after the SIMD break point: (1) P1 kernel-blocker fix — a bare top-level `var X[N]` was silently 8× under-sized when declared after the first bare top-level statement (`parse_decl.cyr`; needed a two-step bootstrap since cycc's own arrays were affected); (2) cyrius distlib per-module read cap 256 KB → 1 MB (matching cycc's `input_buf`).
- **v6.4.11–.13** — **array-typed struct fields** (`Vec<T>` fields + `#derive` Vec<primitive>/Vec<struct>) — the Pin 2 arc.
- **v6.4.14** — struct-field-name→offset collision fix (folded f64v2/v4 into the descriptor band; migrate all producers in lockstep).
- **v6.4.15** — absorber-band cleanup (the v6.3.45 closeout-audit backlog: guards + consolidations + DECODE DCE rebaseline).
- **v6.4.16** — aarch64 `f64_sin`/`f64_cos` polyfill (reactive arch-parity repair).
- **v6.4.17–.22** — **cx portable-target arc**: CLI exposure (.17), f64 arith (.18) + compare (.19), cross-OS `.cyx` running on all four hosts (.20), and the cxvm cap/dispatch hardening (.21/.22). A portable `.cyx` doing I/O now runs on Linux, macOS, Windows, and aarch64.
- **v6.4.23** — signed sub-i64 global sign-extension (8th var-family table).
- **v6.4.24** — struct-field-name-offset deep-dive + fix (`parse.cyr` line 501 collision class).
- **v6.4.25** — aarch64 `exp2`/`atan` polyfills + Payne-Hanek trig range reduction (closes the last aarch64 transcendental gaps).
- **v6.4.26** — Windows PE batch: `TerminateProcess` reroute (0xF01D) + capturing closures on PE (`ECALLPTR_PE` push-order) + R2 PE-prologue extract.
- **v6.4.27** — agnos `O_RDWR` flag-map fix + the **folded-stdlib repair campaign** (fixed-at-source + released + re-vendored sakshi 2.4.5 / sigil 3.10.1 / ganita 1.0.3 / yukti 2.2.9).
- **v6.4.33–.45** — **async wrap-up + IOCP-Windows arc** (CLOSED): client/timers/subprocess/combinators/AcceptEx on all hosts; the .42 consolidation also cleared 8 lib bugs + the real-pi-only aarch64 epoll bug (ESYSXLAT `epoll_pwait`↔`pipe` collision + `event.data` offset).
- **v6.4.54** — cx finish-outs: both filed cx bugs were misdiagnosed (code-stream misalignment + forward-call resolver); ~doubled cx correctness.
- **v6.4.55/.56** — **scalar-float arc**: f64 as a fn *return* (.55, xmm0 sentinel) then f32 scalar arith/compare + WARN-only typecheck (.56).
- **v6.4.57** — atomic-write follow-ons: `file_rename` / `write_atomic` / `xfsync` / `create_exclusive` (Windows `MoveFileExW`, macOS BSD `SYS_FSYNC`).
- **v6.4.58** — cx hardening + Windows finish-out: cx `%` fixed for every modulo + 64-bit immediates (cxvm `movhk`); `O_EXCL`→`CREATE_NEW`; `xunlink`→`DeleteFileW`.
- **v6.4.59** — **Intel-Mac x86_64 Mach-O revival**: the compiler self-hosted since v6.0.43 but the *toolchain* had rotted ungated ~2.5 minors; wrapper arch/env + cycc un-stubs + macho linter + ach added to the release gate. Closed a 13-month High issue.
- **v6.4.60–.62** — **DX diagnostics arc**: column + source-excerpt/caret on every error (.60, token byte-offset packed into `tok_lines` high bits); net-sock per-poll leak fix + EOF-hardened skip loops (.61); multi-error panic-mode recovery — many errors/compile, never hangs on hostile stdin, bounded by a `PEEKT` watchdog (.62).
- **v6.4.63** — agnos GPU syscall band openers (#82/#83 = `rename`/`mkdir`) + version-aware lib-freshness skew check in `cbt/` + sigil 3.12.0 / patra 1.12.10 / mabda 4.0.5 fold-in.
- **v6.4.64** — **Win64 stack-args P0**: `ECALLPOPS`' PE branch shuttled stack args through a fixed 5-register table with no path past `nextra==5`, silently corrupting arg 1 for calls with 10+ args (5–9 were fine); mirrored the SysV rsp-relative fix. Gated by `vr01_win64_stack_args.tcyr` on real cass.
- **v6.4.65–.68** — reactive stdlib/agnos band: `thread_local_alloc` (.65), `getpeername` syscall xlat (.66), chrono `DateTime` (.67), agnos `sys_reboot` 4-arg (.68).
- **v6.4.69** — **f64 JSON round-trip**: Grisu2 shortest-float formatter + a correctly-rounded, DoS-safe parser (bayan 1.2.1); `fmt_hex` high-bit fix; `#derive` rewired to the bayan codec.
- **v6.4.70–.72** — agnos GPU syscall band completion (#84–#91; band now contiguous #82–#91) + a placebo agnos-gate repair (.70) + sandhi 1.9.1 `getpeername` fold (.71) + `cyrius coverage` fixed to report project `src/` not vendored stdlib (.72).

> The v6.4.x minor is still **OPEN** (head v6.4.72, held open for reactive agnos
> asks + bug repairs). The bullets above are single-glance hooks; per-release
> detail is canonical in [`CHANGELOG.md`](../../CHANGELOG.md). Full arc write-ups
> land at minor close.

---

## v0.9.x → v5.x — per-version detail

Per-version slot history (every `## [x.y.z]` block, 0.1.0 – 5.11.69) lives in
[`archive/CHANGELOG-v1-5.md`](archive/CHANGELOG-v1-5.md), moved out of
[`CHANGELOG.md`](../../CHANGELOG.md) on 2026-12-29 — the **source of truth**
for what shipped when.

Durable cycle retrospectives + field-note narratives live in
[`vidya`](https://github.com/MacCracken/vidya) under
`content/cyrius/field_notes/compiler/retros/`:

| Vidya retro | Covers |
|-------------|--------|
| `pre_v3.cyml` | Phase 8 → v2.x (early language + multi-arch foundation) |
| `v3.cyml` | v3.0 → v3.4.x (compiler maturity arc) |
| `v4.cyml` | v4.x (language vocabulary + closeout) |
| `v5_chronicle.cyml` | v5.x release-arc chronology (per-cycle feature lists) |
| `v58x_back_half.cyml` + `v58x_agent_perspective.cyml` | v5.8.x retrospective (longest minor by patch count at the time, 65 patches) |
| `v59x.cyml` | v5.9.x cleanup-and-lib-improvement cycle (43 patches) |
| `v510x.cyml` | v5.10.x typed-simd / REAL TYPE SYSTEM / struct-by-value arcs (50 patches) |
| `v511x.cyml` | v5.11.x close arc (closed; final 5.x minor) |
| `foldin_arc_v57_v59.cyml` | sandhi-pattern fold-in arc spanning v5.7.0–v5.9.0 |

Volatile current-cycle state (current version, cycc size, in-flight
slots, recent shipped patches) lives in
[`state.md`](state.md) — refreshed every release via
`scripts/version-bump.sh`'s post-hook.

This file (`completed-phases.md`) is on a documented phase-out
track — its prior per-version v0.x → v5.9.x narrative
duplicated CHANGELOG entries + vidya retros without unique
value. v5.11.41 trimmed those redundant sections (572 lines
removed); the Phase 0–11 retrospective above stays because
it's the only single-glance summary of cyrius's pre-cycle
foundation arcs and isn't structured the same way in vidya
or CHANGELOG.

When Phase 0-11 itself gets fully captured in vidya (likely
during the v6.x doc reorg), this file can retire entirely.
