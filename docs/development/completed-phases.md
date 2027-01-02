# Completed Phases

One line a release, newest first: what each was. The [CHANGELOG](../../CHANGELOG.md) is the record, with the figures and the user's
decisions of each release; what is ahead is in [roadmap.md](roadmap.md). *Shipped* is the day of the tag.

## v6.x minors

| Minor | Theme | Closed at | Notes |
|---|---|---|---|
| **v6.8.x** | Platform: RISC-V rv64, with the stdlib review beside it | active | Opened 2026-12-21; the plan is in [roadmap.md](roadmap.md). |
| **v6.7.x** | The language minor: traits, trait-bounded generics, the missing common features, `const fn` | **v6.7.24** | 2026-10-07 to 2026-12-19. Its plan is [archived](archive/2026-12-23-roadmap-v6.7.x.md). |
| **v6.6.x** | `Result` as a value, then repairs; the manifest, distlib, `[embed]` | **v6.6.20** | |
| **v6.5.x** | Performance and generated code, then a long run of repairs | **v6.5.73** | There is no `.74`: it was cut in error and cut again as v6.6.0. |
| **v6.4.x** | SIMD on every backend, async, diagnostics, and a long run of repairs | **v6.4.86** | The closeout is **.85**; **.86** took one fold. |
| **v6.3.x** | Language refinements | **v6.3.45** | Closures that capture, monomorphized generics, async / await syntax, native f64 / f32 arithmetic. The bounds-checked mode was designed here and shipped in v6.7.8. |
| **v6.2.x** | Bare metal and the dependency model | **v6.2.52** | Bare-metal targets, heap regions that grow, modules and module groupings. |
| **v6.1.x** | Code generation on several backends | **v6.1.41** | Position-independent code, x86_64 then aarch64; `.gnu.hash`; TypeScript to JavaScript; bayan and ganita carved out. |
| **v6.0.x** | Language cleanup, the stdlib, native TLS | **v6.0.91** | Opened 2026-05-19. `cyrc` became `cybs` and `cc5` became `cycc`: the last rename of a binary. |

## v6.8.x — one line per release (active)

The RISC-V minor ([roadmap.md](roadmap.md)).

| Release | Shipped | What it was |
|---|---|---|
| **6.8.0** | 2026-12-21 | The minor's open, with no riscv64 code yet: PAM refuses an empty password, `#inline` takes struct parameters and results, float locals live in registers on x86_64 and aarch64, the allocator's lock lost two fences, a `;`-less `#assert` no longer hides the next fn; a distlib profile on its base bundle, the race on the git-dependency cache. sigil 3.14.10 and yantra 1.3.2 refolded; 23 issues closed. |
| **6.8.1** | 2026-12-23 | The riscv64 compiler compiles itself, under qemu and on an Orange Pi RV2, which joins the release gate as its fifth host. One table of system calls, one of drivers and one of target questions for all backends; the library refuses an architecture it does not know; the stdlib review's inventory. 18 issues closed, all twelve folds refolded; ledger id 0061. |
| **6.8.2** | 2026-12-24 | riscv64 is whole, and the x86_64 Linux release ships its compiler: floats, vectors, `u128`, struct results, `cyrius build --riscv64`, the whole corpus on the board. aarch64's NEON value forms; `#inline` on the compiler's hot accessors; every verb uses the target that is named, or refuses it. Six folds for riscv64; six issues closed; ledger id 0062. |
| **6.8.3** | 2026-12-24 | The stdlib review's hardening, a release of its own: the library gives the whole answer or a failure that a program can test (HTTP and WebSocket messages, account files, ELF libraries, guard pages, the async runtime, the print helpers, clocks and times); Landlock whole; eleven fuzz harnesses, 742 library mutants. patra 1.17.7 refolded; one issue closed; ledger id 0063. |
| **6.8.4** | 2026-12-25 | riscv64 finished as a platform: a release archive, the installer, CI, and a bare-metal kernel image. On aarch64 and riscv64 an `async fn` awaits in its own body and `CYRIUS_DCE=1` takes dead code out. `--emit-js` writes every token or refuses the file; one copy of the helpers that library modules shared. Four folds refolded; five issues closed. |
| **6.8.5** | 2026-12-27 | A slice is given its length wherever it is known, a value that has none is refused, and an element is read and stored in place. Repairs of closures, `#naked` fns, generics, `object;` files and cyrld. Decimal text read faster; `--poison` gives no address a second owner; `cyrius deps` in any order of its tables; the installed library found outside a project on macOS and Windows. A new README and a website. Three folds refolded; fifteen issues closed; ledger id 0064. |
| **6.8.6** | 2026-12-29 | `cyrius build` and the other verbs that make a program leave out the functions, globals and literals that nothing uses, on every native target (`dce = false` turns it off). FAE and DUST, agnos's program format and its debug information. A pointer to one struct is refused where a pointer to another is stored; `case 6, 7:`, and a `case` with no body warns. Kernels: an x86_64 one ends by 4 GiB or is refused, an aarch64 one can be linked in the upper half. patra 1.17.8 refolded; six issues closed. |
| **6.8.7** | 2026-12-30 | Every build is faster, with no switch: on x86_64, aarch64 and riscv64 an operator's operands, a call's last arguments and an address stay in registers, and a division by a constant has no divide; cycc is 13 % smaller. A function that reaches its `}` without a `return` gives 0; what one spelling of a wrong value refuses, every spelling refuses; `o = &o2;` copies. A `defer` that was not reached no longer runs, `await` of a float gives it on x86_64, `xreadlink` reads a link on Windows. `programs/dev/oracle.cyr` makes programs together with what they must print. All twelve folds refolded; five issues closed. |
| **6.8.8** | 2027-01-01 | `cyrius build --release` makes an optimized build for x86_64 Linux, Intel macOS and agnos, 21 % fewer cycles over eleven programs, and cycc is one itself. `?` on an `Option` goes on with the value of the `Some` and returns the `None`; an if-expression of addresses copies the struct; a handle, a `Str`, a string literal and an operator's operand are held to their type in every place; `k = 0;` takes a key out of memory. A struct by value inside an `#inline` call arrives whole (x86_64, wrong in 6.8.0 to 6.8.7). `println` prints every value that the compiler knows is a number. `CYRIUS_IR` is gone. Names are looked up on agnos (fake kernel), a second try with TLS 1.2 can be announced, and a failed connection says why. Five folds refolded; nine issues closed. |
| **6.8.9** | 2027-01-02 | A program may have 64 MiB of source with its libraries, the tables behind it have grown too, and a compile warns at 85 % of any limit. `#derive(Deserialize, strict)` writes a JSON reader that refuses a document that does not fit its type, and says why. An operator refuses a struct over 8 bytes for a parameter without a type; arithmetic with a `Str`, a `cstring` for a `Str` and a float for a `cstring` are refused; `println(42)` prints; `MT { &t2, 1 }` and an if-expression of two `Str`s copy. `map_free_a`, `tls_get_version`. The cross compilers are optimized builds. `LICENSE-THIRD-PARTY` has the notices of what the library has from others. All twelve folds refolded: sandhi 1.15.0 with a cookie jar, vani with a module for PipeWire, mabda 4.6.0 with 3D textures and a stencil. Seven issues closed. |

## v6.7.x — one line per release (closed at 6.7.24)

The language minor (traits: [ADR-007](../adr/007-traits.md)).

| Release | Shipped | What it was |
|---|---|---|
| **6.7.0** | 2026-10-07 | Traits: `trait` declarations with defaults that are checked, names of the form `T_Trait_m`, `impl T` without a trait, `self` typed `*T`; `Struct = *Struct` copies; methods on nested fields and chains. CI on Ubuntu 26.04; `cyrius --help` regrouped. |
| **6.7.1** | 2026-10-07 | Trait-bounded generics: a bound is a contract (`<T: Show + Eq>`, on structs too). Struct type arguments on generics with several parameters. |
| **6.7.2** | 2026-10-07 | `const` (an integer, f64 or string; at top level and in fns) and `const fn`, which runs at compile time in a const context. |
| **6.7.3** | 2026-10-08 | `bool`, `true`, `false`, `!`; six filed issues. |
| **6.7.4** | 2026-10-08 | The if-expression, anywhere an expression goes. |
| **6.7.5** | 2026-10-08 | `loop { … }`, `do { … } while (c);`, and compound assignment on every lvalue. |
| **6.7.6** | 2026-10-08 | All twelve folds refolded; the high and critical backlog (u128 carry and compare, f32 rounding, struct values); `cyrius.cyml` reads git first, with local development an explicit switch; `cyrius test` takes files and directories. |
| **6.7.7** | 2026-10-09 | Tuples; default and named arguments. Four silent miscompiles repaired. The backlog moved into `issues/`. |
| **6.7.8** | 2026-10-11 | Checked `dyn` trait objects; the bounds-checked mode (`--bounds`); trait signatures parsed. |
| **6.7.9** | 2026-10-11 | Repairs: 39 issues, silent wrong values and memory corruption first. |
| **6.7.10** | 2026-10-13 | Narrow struct fields are packed (an ABI change), struct copies of any size, `cyrius coverage --exec`. |
| **6.7.11** | 2026-10-14 | Repairs: 71 issues in multi-value returns, call arguments, struct copies and operators, generics, the preprocessor, the tools; dead code out of x86_64 kernels. |
| **6.7.12** | 2026-10-15 | Repairs: 57 issues of the platforms, macOS, aarch64, Windows and agnos first. |
| **6.7.13** | 2026-10-16 | Repairs: 76 issues, struct values first. |
| **6.7.14** | 2026-10-17 | Repairs: 137 issues in generics, the front end, dead-code elimination and the CLI. The IR's tables grow; cass runs the whole corpus. |
| **6.7.15** | 2026-10-19 | Repairs: 119 issues. The compiler compiles itself in a third less time; every compiler but cx's has the TypeScript front end; CYRIUS-2026-0036. |
| **6.7.16** | 2026-10-21 | Repairs: 188 issues. No gate reads another project's checkout, and the release gate allows no SKIP. |
| **6.7.17** | 2026-10-22 | Repairs: 22 issues; the parser's messages in the order of the source; the helper scripts are cyrius programs; CYRIUS-2026-0037. |
| **6.7.18** | 2026-10-23 | The full security audit: 28 findings, 13 of them vulnerabilities (CYRIUS-2026-0038 – 0050), all repaired but 0039, which a repository setting holds. The network parsers read through checked slices, a fuzz harness each; the compiler's and the CLI's largest files split into folders. |
| **6.7.19** | 2026-12-11 | `"a" + "b"` joins string literals, `memmove`; 32 issues; all twelve folds refolded; CYRIUS-2026-0051 – 0054. |
| **6.7.20** | 2026-12-13 | `#deprecated` on a `var` or `const`, `path_which`; 36 issues; cycc 28 % smaller and compiling itself in less than half the time; CYRIUS-2026-0055 – 0056. |
| **6.7.21** | 2026-12-15 | `lib/heap.cyr` with a stable sort, exact `f64_fmod`, `offsetof`; 30 issues; string scans a word at a time; no gate passes on a compiler that does nothing; CYRIUS-2026-0057. |
| **6.7.22** | 2026-12-19 | Integer-vector bitwise, shift and byte-lookup operations, inline array fields; 30 issues; the allocator, regex, Unicode and keccak faster; the release gate plants again the defects that each gate declares; CYRIUS-2026-0058 – 0060. |
| **6.7.23** | 2026-12-19 | An enum whose value holds its payload, `match` over it, its derives; `f32` as a return type, `f16`, `f64_fma`; exact and shortest float text; Unicode 18; local time; 21 issues. |
| **6.7.24** | 2026-12-19 | The closeout ([its ledger row](cycle-discipline.md#closeout-ledger)). |

## v6.6.x — one line per release (closed at 6.6.20)

| Release | Shipped | What it was |
|---|---|---|
| **6.6.0** | 2026-09-07 | `Result`, `Option` and `Either` are values: making one allocates nothing. |
| **6.6.1 – 6.6.6** | 2026-09-08 → 09-20 | Repairs, among them `cyrius run` and `cyrius test` on native aarch64, broken for 59 releases, and the check of the dependency cache for tampering; CYRIUS-2026-0007. |
| **6.6.7 – 6.6.12** | 2026-09-27 → 09-30 | Repairs: the 30 issues after 6.6.6, and what the reviews of each release found; CYRIUS-2026-0008 – 0014. |
| **6.6.13** | 2026-10-02 | Memory: narrow global initialisers, arrays sized by their element, closures that copy a struct, aligned globals; CYRIUS-2026-0015 – 0018. |
| **6.6.14** | 2026-10-02 | Every TLS issue known then, with sigil 3.13.7; CYRIUS-2026-0019 – 0022. |
| **6.6.15** | 2026-10-03 | Constant-time ECDH and signing (sigil 3.13.9), ECDHE on P-256 and P-384, no `secret var` left behind by a fn's end; CYRIUS-2026-0023 – 0024. |
| **6.6.16** | 2026-10-05 | A named struct argument is a copy; silent miscompiles; SIGPIPE on plain sockets; CYRIUS-2026-0025 – 0026. |
| **6.6.17** | 2026-10-06 | `cyrius.cyml` as configuration (`--print-config`), coverage over run programs, pointer fields, `p + n` by the element's size; CYRIUS-2026-0027. |
| **6.6.18** | 2026-10-06 | distlib compiles what it bundles, and every bundle can be included raw; `--poison`; CYRIUS-2026-0028. |
| **6.6.19** | 2026-10-06 | All twelve folds refolded from one wave; `[embed]`; threads on x86_64 macOS; waiting for a file descriptor in async on macOS, Windows and agnos. |
| **6.6.20** | 2026-10-07 | The closeout ([its ledger row](cycle-discipline.md#closeout-ledger)). |

## v6.5.x — by group (closed at 6.5.73)

| Releases | What they were |
|---|---|
| **.0 – .33** | `public` / `private`, the preprocessor and its limits, hash maps seeded against flooding, `cyrius deps` hardened, Windows parity of the library. |
| **.34** | `CYRIUS_IR=3` agrees with the default backend on the whole corpus. |
| **.35** | The register allocator uses its live intervals across blocks. |
| **.36 – .42** | Two critical defects of shipped releases (an enum constant from 2^62 on, aarch64's `sys_pause`), agnos's ABI whole at 105 calls, `private` as a real boundary. |
| **.43 – .44** | Concurrency on macOS: five calls routed, real threads on arm64. |
| **.45 – .47** | A closeout in the middle of the minor. |
| **.48 – .73** | Vector values in registers and `#inline` as a real directive, `: stack` enums, `CYRIUS_DCE=1` that really removes, aggregates copied whole, then the closeout. |

What came back in every group: a value kept by hand beside the fact that it repeats will drift, and a gate that holds the
mechanism and not the property stays green while it does.

## v6.4.x — by group (closed at 6.4.86)

| Releases | What they were |
|---|---|
| **.0 – .3** | Generics on by default; `alloc_reset()` clears what it gives out again; agnos's audio calls; constructors for f64v2 and f64v4. |
| **.4 – .9** | SIMD on x86_64: `f32v4`, the f32 matrix operations, integer vectors with the int8 dot product, `f32v8` on AVX2 with fused multiply-add. |
| **.10 – .27** | Array-typed struct fields (`Vec<T>`) and their derives; `.cyx` bytecode as a portable target that runs on every host; aarch64's `sin`, `cos`, `exp2` and `atan`; capturing closures on Windows; a bare top-level array that was 8 times too small. |
| **.28 – .32, .53** | SIMD on aarch64 (NEON), Windows (vector parameters and results) and cx; the last forms of vector values. |
| **.33 – .45** | The async runtime: tasks, timers, child processes, combinators, sockets, DNS; Windows on IOCP. |
| **.46 – .59** | `>>>`, `cyrius sign-efi`, f64 as a result and f32 arithmetic, crash-safe file writes, large allocations on macOS and Windows, the Intel Mac's tools and its place in the release gate. |
| **.60 – .62** | Errors with a column and the source line; many errors in one compile. |
| **.63 – .79** | Windows calls with 10 or more arguments, thread-local slots, `DateTime`, f64 in JSON to the last bit, agnos's GPU calls, a function table that grew past 8,192 without its side tables. |
| **.80 – .86** | The closeout ([its ledger row](cycle-discipline.md#closeout-ledger)) with its repairs (`1 - 2 + 3` was 5), and one fold. |

## Before v6

Every release from 0.1.0 to 5.11.69 is in [archive/CHANGELOG-v1-5.md](archive/CHANGELOG-v1-5.md). What was learnt in each cycle is in
[vidya](https://github.com/MacCracken/vidya), under `content/cyrius/field_notes/compiler/retros/`: `pre_v3`, `v3`, `v4`,
`v5_chronicle`, `foldin_arc_v57_v59`, `v58x_back_half`, `v58x_agent_perspective`, `v59x`, `v510x`, `v511x`, `v60x` and `v61x`.

The phases before the versions were counted:

### Phase 0 — Fork & Understand
Forked rust-lang/rust, built rustc from source, mapped cargo registry codepaths.

### Phase 1 — Registry Sovereignty
Ark as default registry, git/path deps first-class, publish validation relaxed. Recorded in [ADR-006](../adr/006-registry-sovereignty.md).

### Phase 2 — Assembly Foundation
Seven-stage chain: seed → stage1a → 1b → 1c → 1d → 1e (63 tests) → cyrc (16384 tokens, 256 fns).

### Phase 3 — Self-Hosting Bootstrap
asm.cyr (1110 lines, 43 mnemonics), bootstrap closure, 29KB committed binary. Zero external dependencies. Byte-exact reproducibility.

### Phase 4 — Language Extensions
cc2 modular compiler (7 modules, 182 functions). Structs, pointers, >6 params, load/store 16/32/64, include, inline asm, elif, break/continue, for loops, &&/||, typed pointers, nested structs, global initializers.

### Phase 5 — Prove the Language
46 programs, 157 tests. 10-233x smaller than GNU. wc 2.4x faster.

### Phase 6 — Kernel Prerequisites
All 9 items: typed pointers, nested structs, global inits, for loops, inline asm (18 mnemonics), bare metal ELF, ISR pattern, bitfields, linker control.

### Phase 7 — Kernel (x86_64)
58KB kernel (hardened to 62KB in Phase 10): multiboot1 boot, 32-to-64 shim, serial, GDT, IDT, PIC, PIT timer, keyboard, page tables (16MB), PMM (bitmap), VMM, process table, syscalls.

### Phase 8 — Language Foundations (Tier 1)
7/8 complete: type enforcement (warnings), enums, switch/match, heap allocator, function pointers (&fn_name), argc/argv, String type. Block scoping deferred.
Standard library: 8 libs (string, alloc, str, vec, io, fmt, args, fnptr) — 53 functions.
Comparison-in-args fix: `PARSE_CMP_EXPR` + `setCC` codegen.
`assert.cyr` test framework library.

### Phase 9 — Multi-Architecture (aarch64) — Partial
Done: codegen factored into backends, aarch64 emit (61 fns), cross-compiler builds.
Remaining: instruction correctness, self-hosting on ARM, kernel port, cross-compilation.

### Phase 10 — Audit, Refactor, Stabilize — Partial
Done: kernel audit (23 issues fixed), compiler hardening (fixup + token guards), 17 new edge case tests.
Deferred: error message line numbers, performance pass, block scoping.

### Phase 11 — Prove at Scale (Crate Rewrites)
5 AGNOS crate rewrites in Cyrius:
- **agnostik** — 6 modules (error, types, security, agent, audit, config), 54 tests
- **agnosys** — syscall bindings (50 numbers, 20+ wrappers, sigset, epoll, timerfd)
- **kybernet** — 7 modules (console, signals, reaper, privdrop, mount, cgroup, eventloop), 38 tests
- **nous** — dependency resolver (marketplace + system), 26 tests
- **ark** — package manager CLI (44KB, 8 commands)
- **cyrb** — build tool (29KB, compile/test/self-host)
- Benchmarks and documentation updated
