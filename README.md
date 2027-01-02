# Cyrius

**A sovereign, self-hosting systems language. Assembly up.**

Cyrius is a compiled language for kernels, tools and services. Its programs carry no runtime: the smallest is about
4.5 KB on Linux.

It builds itself from a 29 KB seed, a small assembler kept in the repository. No C compiler, no LLVM, no Rust, no Python
and no libc take part. The compiler reproduces itself byte for byte on Linux, macOS and Windows, checked on real machines
before every release. The kernel of its own operating system, [AGNOS](https://github.com/MacCracken/agnos), is written in
it, and so are Cyrius's build tool, linker and language server.

[Install](#install) · [A look at the language](#a-look-at-the-language) · [Tools](#tools) · [Library](#library) ·
[Platforms](#platforms) · [How it is built](#how-it-is-built) · [Documentation](#documentation)

## Install

Linux (x86_64, aarch64, riscv64) and macOS (Apple silicon, Intel):

```sh
curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh
```

It installs into `~/.cyrius` and adds `~/.cyrius/bin` to the PATH in your `.zshrc`, `.bashrc` and `.profile`, those that
are there. If you have none of them, add the line that it prints. Open a new terminal afterwards.

On Windows, unpack the archive from the [releases](https://github.com/MacCracken/cyrius/releases) and, in the folder it
makes, run:

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1 -Stage .
```

Then write `hello.cyr`:

```cyrius
include "lib/string.cyr"

fn main() {
    println("Hello from Cyrius");
    return 0;
}
```

```sh
cyrius run hello.cyr
```

The compiler also prints a `note:` that says how much library code the program did not need. It is left out of the
program, and that is not an error.

To start a project with a manifest, a test and a benchmark:

```sh
cyrius init myproject
cd myproject
cyrius build
./build/myproject
```

The [tutorial](docs/guides/tutorial.md) goes on from there.

Releases come often, and one can ask for changes in your code. So a project names the version it is built with, in
`cyrius.cyml`, and the `cyrius` command uses that one. On Linux and macOS `cyriusly install <version>` adds a version, and
makes it the one that is used outside projects; on Windows, run `install.ps1` from that release's archive. In a project,
`cyriusly use <version>` changes the version that its `cyrius.cyml` names. What each release changes, and how to move a
project to it, is in the [migration notes](docs/development/ecosystem-migration.md).

## A look at the language

```cyrius
include "lib/string.cyr"
include "lib/result.cyr"

struct Rect { w; h; }                     # two 64-bit integers

trait Shape {
    fn area(self): i64;                   # required
    fn twice(self): i64 {                 # a default
        return self.area() * 2;
    }
}

impl Shape for Rect {
    fn area(self): i64 { return self.w * self.h; }
}

enum Step: union { Grow(i64); Reset(); }  # Grow carries a number

fn apply(r: *Rect, s: Step) {
    match s {
        Grow(by) => { r.w += by; r.h += by; }
        Reset() => { r.w = 1; r.h = 1; }
    }
}

fn split(total, parts = 2) {              # parts is 2 unless you say
    if (parts == 0) { return Err(1); }    # an error is a value
    return Ok(total / parts);
}

fn share(r: Rect, parts) {
    var each = split(r.twice(), parts: parts)?;  # an Err returns here
    return Ok(each);
}

fn main() {
    var r = Rect { 3, 2 };
    defer { println("done"); }            # runs on every way out
    apply(&r, Grow(2));                   # r is now { 5, 4 }
    println_int(r.area());                # 20

    var tag, each = share(r, 8);          # a Result: a tag and a value
    if (is_ok(tag)) { println_int(each); }  # 5
    return 0;
}
```

It prints `20`, `5` and `done`.

- **Data.** Structs with narrow fields and inline arrays, tuples, slices (a pointer and a length), generics, enums whose
  variants carry data without an allocation, `f32` and `f64`, and SIMD vectors that work on every target.
- **Dispatch.** A trait's method is found when the program is compiled. Write `dyn` where the type is known only at run
  time, and the compiler builds and checks the table.
- **Control flow.** `match`, `if` as a value, `for … in`, `loop`, closures, several return values, default and named
  arguments, and `defer` on every way out. `async` and `await` are there when you build with `CYRIUS_ASYNC=1`.
- **Errors.** `Result` and `Option` come back in two registers, and `?` hands an `Err` or a `None` to the
  caller. There is no `try` or `catch`, by design.
- **Before the program runs.** `const fn`, `#assert`, `sizeof`, `offsetof`, conditional compilation, and
  `#derive(Serialize)`, `#derive(Debug)` and `#derive(accessors)`.
- **The machine.** Inline assembly, typed pointers, raw system calls, and operators that say what an overflow does:
  `+%` wraps, `+|` saturates, `+?` stops the program.

Good to know before you start:

- A value is a 64-bit integer unless you declare something else.
- You manage memory; there is no garbage collector. `alloc` is fast and never frees a single block, an arena frees all
  its blocks at once, and the free-list allocator frees them one by one.
- A slice is always checked against its length. Fixed arrays are checked when you build with `--bounds`.
- `>>` fills with zeros. The shift that keeps the sign is `>>>`.
- The license is GPL-3.0-only. It covers the compiler, the tools and the standard library.

The [language guide](docs/guides/cyrius-guide.md) is the reference.

## Tools

One command, `cyrius`, drives everything. `cyrius --help` lists every verb, and `cyrius <verb> --help` its flags.

| To | Use |
|---|---|
| Build and run | `build`, `run`, `check`, `clean` |
| Test | `test`, `bench`, `fuzz`, `coverage`, `doctest`, `smoke`, `soak` |
| Check quality | `fmt`, `lint`, `doc`, `vet`; `audit` goes over a whole project: format, lint, doc comments, tests and benchmarks |
| Manage a project | `init`, `port` (from a Rust or Python project), `deps`, `update`, `distlib`, `publish` |
| Edit | the language server, `cyrius-lsp`, comes with the Linux and macOS installs; the [editor guide](docs/guides/editor-integration.md) covers VS Code, Neovim, Claude Code and any other editor that speaks LSP |

A project's manifest is `cyrius.cyml`. A dependency is a git tag, and `cyrius.lock` pins its commit:

```toml
[deps.mylib]
git = "https://github.com/you/mylib.git"
tag = "1.2.0"
modules = ["dist/mylib.cyr"]
```

`cyrius build` resolves it into `lib/`. `cyrius help manifest` lists every key.

## Library

The standard library comes with the toolchain, and none of it is downloaded: strings and collections, allocators, files,
threads and channels, async, TLS 1.2 and 1.3 with no OpenSSL, HTTP and WebSockets, Unicode, regular expressions, time,
cryptographic primitives and SIMD. The [module index](docs/stdlib-modules.md) says what is there, and the
[reference](docs/stdlib-reference.md) how to call it.

Twelve larger libraries are part of it. Bring one in with `include "lib/<name>.cyr"`:

| Library | For | Library | For |
|---|---|---|---|
| `sakshi` | tracing and logs | `sankoch` | gzip, zstd, LZ4, Brotli, bzip2, xz |
| `patra` | a SQL database in one file | `sandhi` | HTTP/1.1 and HTTP/2 clients, an HTTP server, JSON-RPC |
| `sigil` | signatures, X.509, encryption | `niyama` | regular expressions, five engines |
| `bayan` | JSON, TOML, YAML, CSV, big integers; PDF in `bayan-pdf` | `mabda` | GPU |
| `ganita` | linear algebra | `vani` | audio; through PipeWire or PulseAudio in `vani-pipewire` |
| `yukti` | finding the hardware in a machine | `yantra` | UI testing |

Each has a repository of its own. [This table](docs/ecosystem.md#the-twelve-libraries) has their versions.

## Platforms

| The compiler runs on, and rebuilds itself on | Format |
|---|---|
| Linux x86_64, aarch64, riscv64 | ELF |
| macOS on Apple silicon and Intel | Mach-O |
| Windows x86_64 | PE32+ |

From x86_64 Linux, `cyrius build --aarch64`, `--riscv64` or `--win` builds for another machine. The compiler also writes
UEFI applications, bare-metal kernels for x86_64, aarch64 and riscv64, programs for AGNOS, a portable bytecode that
`cxvm` runs, and JavaScript from TypeScript. What works where is in [platform status](docs/platform-status.md).

## How it is built

```
bootstrap/asm    29 KB   the seed: a small assembler, kept as a binary
  → cybs         24 KB   the bootstrap compiler, assembled by the seed
    → cycc       3 MB    the full compiler, which then compiles itself
```

On x86_64 Linux one script goes the whole way:

```sh
git clone https://github.com/MacCracken/cyrius.git
cd cyrius
sh scripts/seed-derive-cycc.sh
```

It fails unless `cybs` reproduces the seed and the compiler it derives is identical to `build/cycc`, the one in the
repository. It runs in CI and before every release. The seed was first written in Rust; `bootstrap/verify.sh` rebuilds it
from that source and compares. That needs a Rust toolchain, so it is run by hand. [SECURITY.md](SECURITY.md) says why
both checks matter.

[Sizes](docs/size-comparisons.md) against C, Rust, Go, Zig and Blood, and [speed](docs/benchmarks.md), are measured, with
the commands to repeat them.

## Working on Cyrius

```sh
# build the compiler
cat src/main.cyr | build/cycc > /tmp/cycc && chmod +x /tmp/cycc
# it reproduces itself
cat src/main.cyr | /tmp/cycc > /tmp/cycc2 && cmp /tmp/cycc /tmp/cycc2
# every gate and test
sh scripts/check.sh
```

Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the [source layout](docs/architecture/cyrius.md#source-layout).
[Development tools](docs/development/dev-tools-linux.md) lists the packages the gates use on Linux; without one,
`check.sh` names the gates it skipped. [Documentation health](docs/doc-health.md) says when each document was last
checked.

## Documentation

| To | Read |
|---|---|
| learn the language | [tutorial](docs/guides/tutorial.md), [language guide](docs/guides/cyrius-guide.md), [questions and answers](docs/guides/faq.md) |
| find something in the library | [module index](docs/stdlib-modules.md), [function reference](docs/stdlib-reference.md), [the twelve larger libraries](docs/ecosystem.md#the-twelve-libraries) |
| move a project to a newer version | [migration, release by release](docs/development/ecosystem-migration.md) |
| see what changed, and what comes next | [changelog](CHANGELOG.md), [roadmap](docs/development/roadmap.md), [current state](docs/development/state.md) |
| understand the design | [architecture](docs/architecture/cyrius.md), [decisions](docs/adr/), [threat model](docs/development/threat-model.md) |
| report a problem | a bug: [GitHub issues](https://github.com/MacCracken/cyrius/issues); a vulnerability: [SECURITY.md](SECURITY.md), not a public issue |

## License

[GPL-3.0-only](LICENSE), for the compiler, the tools and the standard library. Some functions of the library are ported from
other people's work, or have a table from it. [LICENSE-THIRD-PARTY](LICENSE-THIRD-PARTY) names them and has the notices of
those works, for your program to take along. It is in every archive of a release.
