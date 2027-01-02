# Standard Library — Module Index

What there is in `lib/`: 120 files, and 11 in `lib/unicode/` (at 6.8.9: `ls lib/*.cyr | wc -l`). Every one is named
below. How to call a module is in [`stdlib-reference.md`](stdlib-reference.md).

A program takes a module with `include "lib/<name>.cyr"`, or a project names it in `[deps] stdlib` of its
`cyrius.cyml`. Nothing is downloaded for either. A module includes what it needs itself.

A release in parentheses, `(6.7.21)`, is the first that has the module; one without was there before 6.6.0.

## Core

| Module | What it is for |
|---|---|
| `string` | C strings and memory: length, comparison, copy, search |
| `alloc` | The heap, arenas, and the `Allocator` interface that the `_a` functions take |
| `freelist` | An allocator that frees one block at a time |
| `str` | `Str`, a string with its length; string builders |
| `slice` | `[T]`, a pointer with a length, checked at every index |
| `vec` | A growing array |
| `fmt` | Numbers and formatted text to a buffer or the terminal |
| `float_text` | The exact and the shortest decimal text of a float, as Rust and serde_json write it (6.7.23) |
| `io` | Files: open, read, write, replace safely, lock; one spelling for every system |
| `args` | The command line |
| `flags` | Command-line flags |
| `fnptr` | Calls through a function pointer |
| `callback` | Map, filter and fold over a vec with a function pointer |

## Types and collections

| Module | What it is for |
|---|---|
| `result` | `Result`: `Ok` or `Err` |
| `tagged` | `Option` and `Either` |
| `boxed` | A tagged value in memory, for a union of your own (6.6.2) |
| `trait` | Trait objects made by hand; the language's own are `trait` and `dyn` |
| `hashmap` | A hash table with C-string, `Str` or u64 keys |
| `hashmap_fast` | Another hash table; experimental |
| `hashseed` | The seed of both tables, new in each process |
| `heap` | A priority queue (6.7.21) |
| `sort` | Stable sorts (6.7.21) |
| `bounds` | Checked loads and stores, by explicit call |
| `overflow` | What the operators `+\|`, `-\|`, `*\|`, `+?`, `-?` and `*?` call |

## Systems

| Module | What it is for |
|---|---|
| `syscalls` | The system calls of each target, under one set of names |
| `sys` | What the machine is: uname, memory, uptime |
| `process` | Run programs, feed them, read what they write |
| `fs` | Paths, directories, tree walks |
| `mmap` | Memory maps |
| `chrono` | Clocks, durations, the UTC calendar, RFC 3339 |
| `chrono_tz` | Local time and time zones (6.7.23) |
| `random` | Random bytes from the kernel |
| `security` | Landlock, Linux's sandbox for one's own process |
| `pwd`, `grp`, `shadow` | `/etc/passwd`, `/etc/group`, `/etc/shadow` |
| `pam` | Check a user's password |
| `dynlib` | Load an ELF library, without libc |
| `fdlopen` | glibc's `dlopen`, for a program that is not linked with glibc |
| `cffi` | The layout of a C struct |
| `dxgi` | The memory of the GPUs, on Windows |
| `sbi` | The firmware calls of a riscv64 kernel image (6.8.4) |

## Threads and tasks

| Module | What it is for |
|---|---|
| `thread` | Threads, and a channel between them |
| `thread_local` | 128 slots of its own for each thread |
| `sync` | A mutex |
| `atomic` | Atomic loads, stores, compare-and-swap, fences |
| `async` | Many waits on one thread |

## Numbers

| Module | What it is for |
|---|---|
| `math` | Floats: Rust's and C's functions and constants, and exact parsing |
| `simd` | Vectors of floats and integers |

Matrices, powers and the other trigonometric functions are ganita's, a [folded library](#folded-libraries).

## Text and data

| Module | What it is for |
|---|---|
| `regex` | Globs, search and replace, and a regular-expression engine that never runs away |
| `unicode/categories`, `unicode/casefold`, `unicode/normalize` | Categories, case, and the four normal forms, of Unicode 18.0.0 |
| `unicode/properties` | Alphabetic, white space, numbers, cased (6.7.23) |
| `unicode/utf8` | A strict UTF-8 decoder (6.7.23) |
| `json_why` | Why a strict `#derive` reader refused a document, as a record and as a line of text (6.8.9) |
| `protobuf` | The wire format of proto3 |
| `log` | Log lines with a level |

JSON, TOML, CYML, CSV, YAML, Markdown, base64 and PDF are bayan's, a [folded library](#folded-libraries).

## Cryptography

| Module | What it is for |
|---|---|
| `sha1` | SHA-1, for the formats that ask for it |
| `keccak` | SHAKE-128 and SHAKE-256 |
| `ct` | Comparison and selection in constant time |

All else is sigil's, a [folded library](#folded-libraries).

## Network

| Module | What it is for |
|---|---|
| `net` | TCP and UDP sockets, addresses, name lookup |
| `http` | A minimal HTTP client; sandhi is the full one |
| `tls` | TLS for clients and servers |
| `tls_native` | Cyrius's own TLS 1.2 and 1.3, the default under `tls` |
| `tls_hostid` | Is a host a name or an address: what `tls` and `net` share (6.6.13) |
| `ws`, `ws_server` | WebSocket, client and server |

## Tests and tools

| Module | What it is for |
|---|---|
| `assert` | Assertions and their tally |
| `test` | `assert`, and a loop over cases |
| `bench` | Benchmarks |
| `poison` | Finds writes outside a block and after its free (6.6.18) |
| `regression`, `audit_walk` | What the programs that check cyrius use |

## Folded libraries

Twelve libraries have repositories of their own. Their released files are copied into `lib/` byte for byte, bayan's and
vani's in two files each. Which version is here is in [ecosystem.md](ecosystem.md).

| Module | What it is for |
|---|---|
| `bayan` | JSON, TOML, CYML, CSV, YAML, Markdown, base64, time zones, 128-bit and 256-bit integers |
| `bayan-pdf` | PDF: write, read, lay out (6.7.22) |
| `ganita` | Linear algebra and advanced math |
| `mabda` | GPU and compute |
| `niyama` | Regular expressions in the dialects of BRE, RE2, PCRE and Vim, and fuzzy search |
| `patra` | A database |
| `sakshi` | Tracing and logs |
| `sandhi` | HTTP/1.1 and HTTP/2, JSON-RPC, service discovery |
| `sankoch` | Compression |
| `sigil` | Cryptography, signatures, X.509 |
| `vani` | Audio |
| `vani-pipewire` | Audio through the desktop's sound server, PipeWire or PulseAudio, on Linux (6.8.9) |
| `yantra` | Tests of user interfaces: browsers and phones |
| `yukti` | Hardware enumeration |

## Parts of a module

A program includes the module on the left, never one of its parts.

| Module | Parts |
|---|---|
| `alloc` | `alloc_windows`, `alloc_macos`, `alloc_agnos`, `alloc_cx` (6.6.6), `alloc_scope` (6.7.19) |
| `args` | `args_win`, `args_macos`, `args_agnos` |
| `async` | `async_win`, `async_macos`, `async_agnos` |
| `fs` | `fs_win` |
| `process` | `process_win`, `process_agnos` |
| `regression` | `regression_agnos` |
| `sync` | `sync_windows`, `sync_macos` |
| `syscalls` | `syscalls_x86_64_linux`, `syscalls_aarch64_linux`, `syscalls_riscv64_linux` (6.8.1), `syscalls_linux_common`, `syscalls_macos`, `syscalls_windows`, `syscalls_x86_64_agnos` |
| `thread` | `thread_win`, `thread_macos`, `thread_agnos`, `thread_chan` (6.8.4) |
| `tls_native` | `tls_native_lowlevel`, `tls_native_keysched`, `tls_native_ctx`, `tls_native_hs13`, `tls_native_hs12`, `tls_native_conn` |
| `math`, `simd` | `cpuid`: what the x86_64 CPU can do (6.7.23) |
| any that must stop the program | `fatal`: the exit (6.8.0) |
| `args`, `fs` | `utf16`: a Windows string as UTF-8 (6.8.4) |
| `unicode/*` | `unicode/_decode`, and the tables `unicode/_categories_data`, `unicode/_casefold_data`, `unicode/_cased_data`, `unicode/_normalize_data`, `unicode/_properties_data` |

## See also

- [`stdlib-reference.md`](stdlib-reference.md): how to call each module
- [`ecosystem.md`](ecosystem.md): the folded libraries and their versions
- [`api-surface.snapshot`](api-surface.snapshot): every public function, written by a program and held by a gate
