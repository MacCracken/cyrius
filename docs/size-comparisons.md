# Binary Size Comparisons

> **Purpose**: authoritative source of `exit42`-minimum binary sizes across
> languages and platforms. Referenced by external articles and the
> agnosticos project. Updated as new compiler versions ship.
>
> **Last measured**: the Cyrius rows on 2027-01-01, at 6.8.9; the other languages' on 2026-12-30. Each was built and
> RUN, and exits 42. The toolchains are named in each row. The PE rows ran under wine, the aarch64 and riscv64 programs
> under qemu, and `cycc_win.exe` under wine writes the cross-build's bytes. The × column is against 4,520 B. The
> self-host figures are 6.8.9's, read from the release tree as the installer stages it.
> **Methodology**: `int main() { return 42; }` (or language equivalent — all
> sources are ≤ 5 lines, listed under *Methodology / reproduction*), no external
> dependencies, default invocation unless a size-oriented flag is documented.
> Sizes are raw `wc -c` bytes of the produced executable.

## exit42 — Linux x86_64 ELF

| Language | Toolchain | Invocation | Bytes | × Cyrius |
|----------|-----------|-----------|------:|---------:|
| **Cyrius** (`CYRIUS_WX=0`) | cycc 6.8.9 | single `RWE` `PT_LOAD`, opt-out | 704 | 0.16× |
| **Cyrius** (default, W^X) | cycc 6.8.9 | `echo 'syscall(60, 42);' \| cycc` | **4,520** | 1× |
| Blood | 0.0.25 `--dev`, its own backend (opt-in, development only) | `BLOOD_DEV_BACKEND=x64 BLOOD_DEV_STANDALONE=1 blood build --dev` | 4,520 | 1.0× |
| Zig | 0.17.1 `-OReleaseSmall` Windows PE | `zig build-exe -target x86_64-windows -OReleaseSmall` | 4,608 | 1.0× |
| Zig | 0.17.1 `-OReleaseSmall` | `zig build-exe -OReleaseSmall` | 4,840 | 1.1× |
| C (GCC) | gcc 16.2.1 `-O2 -s` | `gcc -O2 -s` | 14,320 | 3× |
| C (clang) | clang 23.1.7 `-O2 -s` | `clang -O2 -s` | 14,344 | 3× |
| C (GCC) | gcc 16.2.1 `-O2` | `gcc -O2` (w/ symbols) | 15,776 | 3× |
| Blood | 0.0.25 `--opt z` | `blood build --opt z` | 76,104 | 17× |
| Blood | 0.0.25 default (a release build) | `blood build` | 170,312 | 38× |
| Rust | rustc 1.100.1 `-O` stripped | `rustc -O && strip` | 332,848 | **74×** |
| C (GCC) | gcc 16.2.1 `-O2 -s -static` | full static w/ libc | 772,200 | 171× |
| Blood | 0.0.25 `--dev` (w/ symbols) | `blood build --dev` | 977,864 | 216× |
| Go | go 1.27.5 `-s -w` | `go build -ldflags="-s -w"` | 1,302,688 | 288× |
| Go | go 1.27.5 default | `go build` | 2,090,137 | 462× |
| Rust | rustc 1.100.1 `-O` (w/ symbols) | `rustc -O` | 4,485,688 | 992× |
| Rust | rustc 1.100.1 debug | `rustc` (default) | 4,486,336 | 993× |
| Zig | 0.17.1 debug | `zig build-exe` (default) | 10,463,480 | 2,315× |

⚠ **The Cyrius baseline is 4,520 B, not 704 B, since v6.3.12**, when userland ELF went
**W^X** by default: two permission-separated, page-aligned `PT_LOAD` segments
(text `R E`, data `RW `) instead of the historical single `RWE`. The second segment's
file offset must be page-aligned, and that alignment padding is essentially the whole
delta — the *loadable* image is 336 B (`FileSiz 0x150`). `CYRIUS_WX=0` still emits the
704 B single-segment binary. (4,448 / 504 B from v6.3.12 through 6.7.19; 6.7.20's `.data`
section header added 72 B to each; 6.7.22's set-id start check, 128 B of code, took the second
from 576 to 704 B.)

On **aarch64** the same split aligns the data's file offset to 64 KB (`p_align` 0x10000), so the
padding is up to 64 KB: the same program is 65,960 B (744 B with `CYRIUS_WX=0`), and an aarch64 binary's size
moves in 64 KB steps. That is the price of exact W^X on 4, 16 and 64 KB-page arm64 kernels, kept by 6.7.13's D45; compare aarch64
code size by the code `PT_LOAD`'s `FileSiz`, not the file size (the guide's *Executable size and
W^X*). On **riscv64** it is 4,520 B, as on x86_64, and 792 B with `CYRIUS_WX=0`.

The Go toolchain on this box reports itself as `go1.27.5-X:nodwarf5` (a distribution build
with a `GOEXPERIMENT` set). A default `go build` embeds the module path, so its bytes move by
tens to hundreds with the module name (the `-s -w` rows do not move).

## exit42 — Windows x86_64 PE32+

| Language | Toolchain | Invocation | Bytes | × Cyrius |
|----------|-----------|-----------|------:|---------:|
| **Cyrius** | cycc 6.8.9 Linux cross-build | `CYRIUS_TARGET_WIN=1 cycc` | **1,536** | 1× |
| **Cyrius** | cycc_win 6.8.9 (the PE32+ compiler) | `cycc_win.exe < exit42.cyr` | 1,536 | 1× (byte-identical to the cross-build) |
| Zig | 0.17.1 `-OReleaseSmall` | `zig build-exe -target x86_64-windows -OReleaseSmall` | 4,608 | 3× |
| Go | go 1.27.5 `-s -w` | `GOOS=windows GOARCH=amd64 go build -ldflags="-s -w"` | 1,485,312 | 967× |
| Go | go 1.27.5 default | `GOOS=windows GOARCH=amd64 go build` | 2,309,632 | 1,504× |

The `cycc_win` row was run under wine on this box; the PE compiler's self-host itself is
verified on real Windows 11 (`cass`) by every release gate.

## Notes

- **Cyrius Linux ELF is 4,520 B** — but the *loadable image* is 336 B (the 64 B
  ELF header, **two** program headers (2 × 56 B), the 128 B set-id start check (6.7.22), the
  `mov eax, 60; syscall` sequence, alignment bytes; text `PT_LOAD` `FileSiz 0x150`). The rest is
  structure, not code: the W^X data segment's file offset is page-aligned
  (v6.3.12), so the file is padded out to 0x1000 before it, and cycc appends a
  section-header table (6 entries since 6.7.20: the null entry, `.text`, `.data`,
  `.rodata`, `.bss`, `.shstrtab`) for tooling compatibility (`readelf`/`objdump`/`gdb`
  read it; the loader ignores it). Set `CYRIUS_WX=0` and the same source emits the 704 B
  single-`RWE`-segment binary. No interpreter, no dynamic linker, no runtime:
  the binary talks directly to the kernel via syscalls.
- **Cyrius Windows PE is 1536 B** and runs end-to-end on Windows 11. Extra vs
  the 704 B `CYRIUS_WX=0` ELF is the PE format tax (DOS stub + NT headers +
  `.idata` import table for `kernel32!ExitProcess` + FileAlignment padding). PE
  is unaffected by the v6.3.12 W^X change (Mach-O / PE / kernel / shared-`.so`
  paths are guarded out). The PE32+ compiler `cycc_win` emits the same bytes as
  the Linux cross-build.
- **Rust + stripping**: stripping Rust removes ~4 MB of debug / symbol
  data but the baseline panic-handler, allocator, and runtime stay in
  — that's the 333 KB floor. `#![no_std]` + `#![no_main]` + a custom
  `panic_handler` can go lower (~8 KB range) but isn't idiomatic Rust.
- **Zig `-OReleaseSmall`** is the closest competitor, and since v6.3.12 it is
  effectively level with Cyrius on Linux ELF (~1.1×) — both are dominated by
  page-alignment padding at this size, not by code — while staying ~3× on
  Windows PE. Zig's `panic_handler` and `_start` are present but minimal.
  Against the `CYRIUS_WX=0` single-segment build the gap is ~7× (4,840 / 704 B).
- **Blood**'s release builds go through LLVM and link the system's C library, as the C rows do, so libc is
  not in these bytes. `--opt s` and `--opt 2` both give 84,296 B, `--opt 3` is the default's 170,312 B, and
  `--lto full` takes nothing off `--opt z`. Release files are written already stripped. Its own x86-64
  backend writes a static ELF with no libc, 310 B of it loaded; that the file is also 4,520 B is a coincidence of two
  files that are mostly page padding. Blood keeps that backend behind two environment variables and
  for `--dev` builds: without `--dev` the same variables gave the 170,312 B file. The sizes were linked
  by clang 23.1.7 with GNU ld 2.47, and a second build from an empty cache gave the same bytes. There is
  no PE row: `--target windows-x64` needs a Windows linker that this box does not have.
- **Go** bundles a goroutine scheduler, garbage collector, and runtime
  reflection — the 1.3–2.3 MB is the Go runtime, not the user code.

## Cyrius self-host context

For perspective, the Cyrius compiler itself (cycc) is **2,029,800 B**
(~2.03 MB) on Linux ELF at 6.8.9, an [optimized build](guides/cyrius-guide.md#an-optimized-build) of itself with its
unreachable functions in it (built plain, 2,857,192 B). It compiles itself byte-identically, and every
release gate re-checks that fixpoint on real macOS (arm64 and Intel), Windows,
aarch64 Linux and (since 6.8.1) riscv64 Linux hardware as well.
That's the whole self-hosting compiler — TLS / atomics / dynlib /
NSS quartet / sum types + match / `?` propagation / Result-shaped
stdlib / UEFI Application emit / ELF64 + multiboot2 kernel emit /
DCE-aware reachability filter cross-arch / Windows process / thread /
TLS / env / file-I-O / directory enumeration / the full packed-SIMD
emitter set — x86 SSE+AVX2, aarch64 NEON, Win64 PE value-form, and
per-lane loops on riscv64 and cx bytecode / TS/TSX → JS emit (`cycc --emit-js`) / traits,
checked `dyn` trait objects, tuples, `const fn` and the bounds-checked
mode, enums that carry their data inline, and the optimizer — in
less than half the bytes of an unstripped Rust exit42
(4,485,688 B).

- Cyrius cycc (Linux ELF): **2,029,800 B** (6.8.9; `.text` 1,871,032 B). Of the five below the three that run on x86_64 Linux
  are optimized builds since 6.8.9, and `cycc_win` and the native aarch64 one plain ones
- cycc_aarch64 (Linux aarch64 cross): **1,839,208 B** (6.8.9; 2,530,176 in 6.8.8, a plain build)
- cycc_riscv64 (Linux riscv64 cross): **1,812,216 B** (6.8.9; 2,494,992)
- cycc_win (the PE32+ compiler): **3,530,240 B** (6.8.9)
- cycc_cx (cyrius-x bytecode cross): **1,619,440 B** (6.8.9; 2,228,448)
- cycc-native-aarch64 (aarch64-hosted, verified on pi): **2,514,904 B** (6.8.9)
- cycc compiles itself in ~0.27 s (no cache, no incremental build —
  just `cat src/main.cyr | cycc > cycc_new`; 273 ms in the `bench-history.csv`
  row 6.8.9 recorded on a quiet Ryzen AI 9 HX PRO 370, 262 on one of its fast cores). Read one run with suspicion: see
  [benchmarks.md](benchmarks.md).
- Core toolchain: **14,767,848 B (~14.8 MB)** across compiler
  + 5 cross-compilers + linker (cyrld) + LSP (cyrius-lsp) + formatter
  (cyrfmt) + linter (cyrlint) + doc tool (cyrdoc) + CLI (cyrius)
  + init/port (cyrius-init), at 6.8.9 as the installer stages it. The installed
  `bin/` directory measures 17,691,436 B in total, ~2.2 MB of which is the two
  `cyrsign*` Authenticode helpers (1,089,944 B and 1,085,608 B).

Whole-history growth to 6.8.9 (2026-04-25 → 2027-01-01):
531,888 → 2,029,800 B, +1,497,912 B / +282%. Across the v6.4.x SIMD
arc, the v6.5.x visibility + perf work, the v6.7.x language features
(traits, `dyn`, tuples, `const fn`, the bounds-checked mode), 6.8.x's
riscv64 and everything between, that is ~6.1× a stripped Rust exit42 (332,848 B) —
for a compiler, linker driver, six backends and a TypeScript frontend.
The per-release sizes are in each `CHANGELOG.md` entry.

## What this means

The numbers above measure **runtime overhead per binary**, not
"hello-world program written in X" as a proxy for language power. A C
hello-world is not 14 KB of application code — it's 4 KB of
statically-embedded libc startup plus program body. A Rust exit42 is
not 333 KB of business logic — it's 333 KB of "Rust is running in
this process" infrastructure.

Cyrius prints the smaller number because its runtime is zero. The
compiler emits a syscall and an exit, the kernel obliges. At the very
bottom of the range this stops being the interesting axis: since
v6.3.12 the default Cyrius ELF and a `-OReleaseSmall` Zig binary are
within 400 B of each other, and both are mostly page-alignment
padding. The 74×–993× rows are where runtime overhead actually shows.

## Methodology / reproduction

Commit the current results into this file at each release that moves
the needle, and re-run at every minor bump — **re-run the exit42 rows
themselves, not just the compiler size**. Any change to container
layout (segment split, alignment, section-header table, a new default
header) moves exit42 without touching a single line of the numbers
already in this file; that is how the 504 B baseline survived v6.3.12
for four minors. A stamp moved without re-running the measurement is
the rot this file is most prone to.

```bash
# Cyrius (Linux x86_64), from the repo root:
echo 'syscall(60, 42);' > /tmp/exit42.cyr
./build/cycc < /tmp/exit42.cyr > /tmp/exit42_cyr && chmod +x /tmp/exit42_cyr
/tmp/exit42_cyr; echo $?; wc -c < /tmp/exit42_cyr                         # 42, 4520
CYRIUS_WX=0 ./build/cycc < /tmp/exit42.cyr > /tmp/exit42_rwe               # 704
CYRIUS_TARGET_WIN=1 ./build/cycc < /tmp/exit42.cyr > /tmp/exit42.exe       # 1536

# The other rows' sources:
#   C     int main(void) { return 42; }
#   Rust  fn main() { std::process::exit(42); }
#   Go    package main; import "os"; func main() { os.Exit(42) }   (one statement per line)
#   Zig   pub fn main() u8 { return 42; }
#   Blood `blood new exit42`, then main.blood:  namespace exit42; pub fn main() -> u8 { 42 }   (one per line, no semicolon)
echo 'int main(void) { return 42; }' > /tmp/exit42.c
gcc -O2 -s /tmp/exit42.c -o /tmp/exit42_c && wc -c < /tmp/exit42_c        # 14320
# ... and so on for each row, with the invocation in its table.
```

## Updates

- **v5.5.10** (2026-04-20): first comprehensive multi-platform measurement.
  Native Windows self-host byte-identical fixpoint achieved; Cyrius PE
  confirmed at 1536 B on real Windows 11.
- **v5.5.40** (2026-04-21): compiler size refreshed to 507,136 B after the
  v5.5.x minor closed (40-patch arc: Win64 ABI end-to-end, NSS-free
  identity quartet, foreign-dlopen, thread-local + atomics, parser/lexer
  split, legacy cc3 retirement). Exit42 PE/ELF numbers unchanged.
- **v5.6.43** (2026-04-25): compiler size refreshed to 531,888 B after the
  v5.6.x minor closed (44-patch arc: O1–O6 optimization arc, regalloc
  default-on, codebuf compaction, ALPN/mTLS hook surface, SysV stack
  alignment fix, preprocessor cap raises, output_buf cap raise, dep
  bumps to patra 1.8.3 / sigil 2.9.3 / sankoch 2.1.0). Exit42 PE/ELF
  numbers unchanged. cc5_aarch64_macho_cross (411,040 B) and
  cycc_aarch64 (411,616 B) added as listed cross-build artifacts.
- **v5.8.31** (2026-05-03): compiler size refreshed to 739,672 B after
  the v5.7.x minor closed (49-patch arc: cyrius-ts JSX + advanced TS
  surface, JSON depth + streaming + pointer + lib/test.cyr testing
  helper, RISC-V deferred to v5.9.x) and the v5.8.x cycle reached its
  Result+? sub-suite midpoint (slots 28-31 of 44 pinned). Drivers in
  v5.8.x specifically: tagged-unions + exhaustive `match` infrastructure
  (v5.8.21–v5.8.27, +5,568 B), `?` propagation operator (v5.8.29 +968 B
  + v5.8.31 PARSE_STMT extension +816 B). Stdlib Result migrations at
  v5.8.30 / v5.8.31 ship zero compiler delta — pure stdlib reorganization.
  Exit42 PE/ELF numbers unchanged. cycc_win_cross bumped to 534,888 B
  (was 526,856 — +8,032 from the v5.7.x JSON / TS additions migrating
  through the cross-build path).
- **v6.5.10** (2026-08-07): **the exit42 Linux ELF baseline was wrong for
  four minors.** v6.3.12 made W^X the userland ELF default (two page-aligned
  `PT_LOAD` segments), which moved exit42 from 504 → **4,448 B** — but this
  file was refreshed at v6.4.62 without re-running the ELF measurement, so
  it kept quoting 504 and every "× Cyrius" multiplier derived from it. Both
  the default and the `CYRIUS_WX=0` figures are now listed. C and Rust rows
  re-measured against gcc 16.1.1 / clang 22.1.8 / rustc 1.96.0; Go and Zig
  left at the 2026-05-03 sweep (not installed on this box). Compiler size
  refreshed to 1,141,792 B, cross-compilers to 685,312 (aarch64) /
  1,021,440 (win) / 606,104 (cx). Toolchain footprint restated from the
  stale ~3.7 MB to a measured 6,385,008 B core / 35,138,369 B installed.
- **v6.6.1 – v6.6.20** (2026-09-08 → 2026-10-06): the Cyrius rows re-measured
  and run (504 / 4,448 / 1,536, unchanged); compiler 1,247,608 B at v6.6.1 and
  1,586,184 B at v6.6.19; the toolchain footprint re-measured (8,718,168 B core /
  12,440,524 B installed at v6.6.19). Two claims of the v6.5.10 entry were wrong:
  Go and Zig were on PATH (`/usr/bin/go`, `/usr/bin/zig`) and were re-measured, and
  the 35,138,369 B installed figure was a 10× error about the `cyrsign*` helpers.
- **6.7.9** (2026-10-12): every row re-measured and run. Cyrius rows unchanged
  (504 / 4,448 / 1,536; the PE32+ `cycc_win` emits the same 1,536 B under wine);
  gcc 16.2.1 / clang 23.1.1 / rustc 1.97.1 / go 1.27.1 rows refreshed (Zig 0.16.0
  identical). Compiler 2,057,736 B, cross-compilers 1,619,400 (aarch64) /
  2,140,160 (win, PE32+) / 1,521,768 (cx) / 1,881,280 (native aarch64); core
  toolchain 11,534,408 B, installed `bin/` 15,371,434 B.
- **6.7.23** (2026-12-19): the Cyrius exit42 rows re-measured and run, unchanged — 4,520 / 704 B, aarch64 65,960 / 752 B,
  PE 1,536 B. The self-host figures re-measured from the tagged 6.7.23 install slot — compiler 2,509,040 B (`.text`
  2,376,544), cross-compilers 2,365,320 (aarch64) / 3,120,128 (win, PE32+) / 2,121,472 (cx) / 2,815,704 (native aarch64);
  core toolchain 14,403,464 B, installed `bin/` 17,631,414 B; self-compile 549 ms in the release gate's run.
- **6.7.22** (2026-12-18): the Cyrius Linux ELF exit42 rows re-measured and run — 4,520 B
  default, 704 B `CYRIUS_WX=0` (+128 B: the set-id start's std-fd check in every Linux
  executable's entry code); aarch64 65,960 / 752 B. PE unchanged at 1,536 B. The self-host figures re-measured
  2026-12-19 from the tagged 6.7.22 install slot — compiler 2,281,552 B (`.text` 2,167,952),
  cross-compilers 2,141,984 (aarch64) / 2,840,576 (win, PE32+) / 1,902,232 (cx) / 2,600,560
  (native aarch64); core toolchain 13,209,712 B, installed `bin/` 16,337,214 B; self-compile
  484 ms in the release gate's run.
- **6.7.20** (2026-12-13): the Cyrius exit42 rows re-measured and run — 4,520 B
  default, 576 B `CYRIUS_WX=0` (both +72 B: the `.data` section header 6.7.20 added
  when the zero globals moved past the file), PE 1,536 B unchanged (the PE32+
  `cycc_win` under wine emits the same bytes); aarch64 65,960 / 592 B (+72 B). The
  × column recomputed against 4,520 B; the other rows and the self-host figures are
  6.7.9's, unchanged.
- **6.8.9** (2027-01-01): the self-host figures measured again from the release tree as the installer stages it: compiler 2,029,800 B
  (`.text` 1,871,032; built plain 2,857,192); the cross-compilers that run on x86_64 Linux are optimized builds from this release on:
  1,839,208 (aarch64) / 1,812,216 (riscv64) / 1,619,440 (cx); plain builds: 3,530,240 (win, PE32+) / 2,514,904 (native aarch64); core
  toolchain 14,767,848 B, installed `bin/` 17,691,436 B; self-compile 273 ms on a quiet box. The Cyrius exit42 rows were built again,
  with the same sizes. The other languages' rows are 2026-12-30's.
- **6.8.8** (2027-01-01): the self-host figures measured again from the release tree as the installer stages it: compiler 1,975,256 B
  (`.text` 1,832,944), an optimized build of itself from this release on (built plain 2,790,360 B); plain builds: cross-compilers 2,530,176
  (aarch64) / 2,494,992 (riscv64) / 3,448,320 (win, PE32+) / 2,228,448 (cx) / 2,431,728 (native aarch64); core toolchain 16,526,688 B,
  installed `bin/` 19,429,204 B; self-compile 262 ms on a quiet box. The Cyrius exit42 rows were built and run again: 4,520 / 704 /
  1,536 B and riscv64 4,520 / 792 B as before, aarch64 65,960 / 744 B (752). The other languages' rows are 2026-12-30's.
- **6.8.7** (2026-12-30): the self-host figures measured again from the release tree as the installer stages it: compiler 2,705,496 B
  (`.text` 2,565,952), cross-compilers 2,573,840 (aarch64) / 2,534,632 (riscv64) / 3,335,168 (win, PE32+) / 2,272,144 (cx) / 2,954,632
  (native aarch64); core toolchain 17,820,952 B, installed `bin/` 20,817,541 B; self-compile 294 ms on a quiet box. The compiler is 13 %
  smaller than 6.8.6's, for an operator, an argument and a global each take fewer bytes. **Every exit42 row was built and run again.** The Cyrius ones are unchanged
  (4,520 / 704 / 1,536 B, aarch64 65,960 / 752 B); riscv64, new here, is 4,520 / 792 B. Rust, Go, Zig and clang had each moved a version: Rust
  stripped is 5,272 B smaller, the unstripped Rust and the Zig debug builds about 3 % larger, the others within 0.4 %.
- **6.8.6** (2026-12-29): the self-host figures measured again from the release tree as the installer stages it: compiler 3,102,672 B
  (`.text` 2,963,392), cross-compilers 2,954,632 (aarch64) / 2,907,232 (riscv64) / 3,734,016 (win, PE32+) / 2,603,848 (cx) / 3,740,928
  (native aarch64); core toolchain 20,652,032 B, installed `bin/` 23,968,109 B; self-compile 349 ms on a quiet box. The Cyrius exit42 size is
  unchanged (4,520 / 704 / 1,536 B): the program has no dead code to lose. The compiler's own files are built with their dead code, as before.
- **After 6.8.5** (2026-12-28): Blood 0.0.25 added, four rows, each built and run. The Cyrius exit42 rows were measured again
  beside it with the 6.8.5 compiler, unchanged (4,520 / 704 / 1,536 B), and so were the C rows with gcc 16.2.1 and clang 23.1.7. The Rust
  rows are still 1.97.1's: rustc 1.100.1 gives 332,848 B stripped, 4,485,688 with symbols and 4,486,336 for debug. Go and Zig are
  not installed on this box and were not measured again.
- **6.8.5** (2026-12-27): the self-host figures measured again from the release tree as the installer stages it: compiler 3,044,160 B
  (`.text` 2,907,536), cross-compilers 2,917,456 (aarch64) / 2,870,112 (riscv64) / 3,667,968 (win, PE32+) / 2,570,592 (cx) / 3,740,608
  (native aarch64); core toolchain 20,414,072 B, installed `bin/` 23,726,101 B; self-compile 335 ms on a quiet box. The Cyrius exit42 size is
  4,520 B, as before.
- **6.8.4** (2026-12-25): the self-host figures measured again from the release tree as the installer stages it: compiler 2,981,520 B
  (`.text` 2,843,744), cross-compilers 2,854,824 (aarch64) / 2,807,504 (riscv64) / 3,589,120 (win, PE32+) / 2,508,144 (cx) / 3,608,312
  (native aarch64); core toolchain 20,005,488 B, installed `bin/` 23,300,973 B; self-compile 332 ms on a quiet box. The Cyrius exit42 sizes,
  measured with both compilers, are 6.8.3's.
- **6.8.3** (2026-12-24): the compilers are 6.8.2's sizes but for `cycc_win`, 3,489,280 B; core toolchain 19,484,968 B, installed `bin/` 22,775,765 B, for the
  library code the tools include; self-compile 336 ms on a quiet box. The exit42 sizes were not measured again: nothing they are made of changed.
- **6.8.2** (2026-12-24): the self-host figures measured again from the release tree as the installer stages it: compiler 2,899,712 B
  (`.text` 2,765,568), cross-compilers 2,764,288 (aarch64) / 2,712,696 (riscv64, new in the release) / 3,489,792 (win, PE32+) /
  2,491,544 (cx) / 3,538,256 (native aarch64); core toolchain 19,460,872 B, installed `bin/` 22,714,517 B; self-compile 325 ms on a quiet
  box. The Cyrius exit42 sizes are unchanged.
- **6.7.21** (2026-12-15): the self-host figures re-measured from the tagged 6.7.21 install
  slot — compiler 2,227,056 B (`.text` 2,118,528), cross-compilers 2,087,416 (aarch64) /
  2,772,992 (win, PE32+) / 1,847,728 (cx) / 2,529,624 (native aarch64); core toolchain
  12,809,472 B, installed `bin/` 16,307,358 B; self-compile 442 ms in the release gate's
  run. The exit42 rows are 6.7.20's (6.7.21 changed no ELF / PE layout).
