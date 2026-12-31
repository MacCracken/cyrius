# The stdlib review

The review of the standard library's own modules, one family at a time over the v6.8.x releases: what each module is, who calls
it, what tests it, and what is left to do. The plan, with the acceptance of each phase, is in [roadmap.md](roadmap.md) (*the
stdlib review arc*). The scope is every file of `lib/` and `lib/unicode/` that is not a fold; the folds are in
[ecosystem.md](../ecosystem.md).

## Where it stands

| Phase | State | What is left |
|---|---|---|
| S0, the inventory | ✅ 6.8.1 | – |
| S1, hardening | ✅ 6.8.3 | – |
| S2, refactoring | 🟡 6.8.4 took what changes no behaviour | **6.8.10**: one error convention for each family where they differ; the five `alloc` files, each with its own `alloc`, `alloc_reset` and arena hooks; the removal of public names (66 public fns that nothing in the checkout calls at 6.8.4). Each is the user's decision |
| S3, speed | 🟡 6.8.5 took the first part | **6.8.11**: the rest. `vec_reserve_a` grows to exactly what was asked, so a reserve before each push copies the whole vec |
| S4, documents | not started | **6.8.10**, with S2: `docs/stdlib-reference.md` and vidya's stdlib entries cover every public module |

What each phase found and repaired is in the CHANGELOG ([6.8.1], [6.8.3], [6.8.4], [6.8.5]). S0's findings, S1's units and the
figures of 2026-12-22 are [archived](archive/2026-12-30-stdlib-review-s0-s1.md).

### S1

Every parser of outside input has a fuzz harness, every failure that a program can meet is an answer that it can test, and the
library's locks and fences refuse an architecture they do not know. Two gates hold parts of it: `arch_ladders_fail_closed.sh`
(*The architecture ladders*, below) and `heap_kept_in_globals.sh`, which lists every place where memory of `alloc()` is put in a
top-level variable, since `alloc_reset()` gives that memory to the program again.

### S2

⚠ Keep this when a refactoring touches a map: keys are often a network peer's, and both maps seed every hash through
`lib/hashseed.cyr`, from the OS's random bytes or, when those are refused, from a mix of clock readings.
`tests/tcyr/crossos/hashseed_os_rng_source.tcyr` pins both.

## The figures

Those of 6.8.7 (2026-12-30).

<!-- inventory: totals -->
| family | modules | in a compiler | lines | fns | entered | not measured | ladders | fns taking a length |
|---|--:|--:|--:|--:|--:|--:|--:|--:|
| network | 13 | - | 18614 | 259 | 253/257 | - | 0/9 | 97 |
| encodings | 4 | - | 784 | 27 | 25/27 | - | - | 8 |
| system | 36 | 2 | 26012 | 967 | 388/407 | 548 | 0/41 | 211 |
| threads | 14 | 1 | 8685 | 211 | 71/74 | 127 | 0/17 | 29 |
| memory | 11 | 4 | 5743 | 100 | 82/83 | 16 | 0/3 | 28 |
| strings | 17 | - | 6167 | 175 | 174/175 | - | 0/5 | 40 |
| time | 2 | - | 2163 | 62 | 62/62 | - | 0/1 | 12 |
| collections | 10 | 1 | 3868 | 146 | 146/146 | - | 0/1 | 17 |
| math | 4 | - | 3632 | 270 | 267/267 | - | 0/9 | 3 |
| testing | 5 | - | 3853 | 98 | 77/77 | 21 | 0/1 | 24 |
| all | 116 | 8 | 79521 | 2315 | 1545/1575 | 712 | 0/87 | 469 |
<!-- /inventory -->

`programs/dev/stdlib_inventory.cyr` writes every table here, from the tree. Its opening comment defines each column:

| Column | What it counts |
|---|---|
| `*` after the name | a compiler's own image holds the module: a change moves the compiler's bytes (fixpoint and seed) |
| fns | public fns, every target's arm |
| entered | of those, the ones the `.tcyr` corpus enters on x86-64 Linux, over the ones counted there; `-` is not measured: the other targets' files |
| lib, folds, cbt, programs, src | files there that call one of them. Peers that declare the same name share the count. A module with no public fn: files that call a private one of its, or, where none does, that `include` it |
| tests, fuzz, bench | `.tcyr` files that call one, the fuzz harnesses, the bench rows whose timed fn calls one |
| ladders | `#ifdef CYRIUS_ARCH_*` ladders a third architecture on Linux falls through (nothing for it, or x86's arm), over those it reaches |
| lengths | public fns that take a length, then who else chooses one: `peer` (a network peer), `file` (a file's bytes), `env` (the environment or argv), `child` (a child process's output), `kernel` (a count the kernel hands back) |

They are written again when a phase opens and when it closes:

```sh
cyrius run programs/dev/stdlib_inventory.cyr --write                       # entered: from tests/data/coverage_floors.txt
cyrius run programs/dev/stdlib_inventory.cyr --write --cov "$T/cf/table"   # entered: from a run of the corpus, below
```

The floors file is x86-64 Linux's. To count the other targets' files too, run the corpus on each host with a compiler that runs
there and targets it, and give the program the union of the records:

```sh
CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$T/u/$n" ./cycc < "$f" > "$T/t" && chmod +x "$T/t" && "$T/t"
. tests/gates/memory/coverage_floors.inc      # with ROOT set to the checkout
_cf_union "$T"/u/* > "$T/union"               # the records of every host
_cf_measure "$T/cyrius" "$ROOT" "$T/union" "$T/cf"    # writes $T/cf/table, the --cov file
```

No host runs agnos or cx, so their files stay unmeasured. The compiler puts no counter in a `#naked` fn, so one never reads as
entered: the two that `fdlopen` lacks (19/21) are `dl_setjmp` and `dl_longjmp`, which `tests/tcyr/crossos/setjmp_naked.tcyr` calls.

## Families

| Family | Modules |
|---|---|
| network | `net` (peer, file), `http` (peer), `ws` (peer), `ws_server` (peer), `tls` (peer, file), `tls_hostid` (peer), `tls_native`, `tls_native_conn` (peer), `tls_native_ctx`, `tls_native_hs12` (peer, file), `tls_native_hs13` (peer, file), `tls_native_keysched`, `tls_native_lowlevel` (peer) |
| encodings | `protobuf` (peer), `sha1` (peer), `keccak` (peer), `ct` (peer) |
| system | `syscalls`, `syscalls_aarch64_linux` (kernel), `syscalls_riscv64_linux` (kernel), `syscalls_linux_common` (kernel), `syscalls_macos` (kernel), `syscalls_windows` (kernel), `syscalls_x86_64_agnos` (kernel), `syscalls_x86_64_linux` (kernel), `sbi` (kernel), `io` (file, env), `fs` (file, kernel), `fs_win` (kernel), `audit_walk` (file, child), `args` (env), `args_agnos` (env), `args_macos` (env), `args_win` (env), `flags` (env), `process` (env, child), `process_agnos` (child), `process_win` (env, child), `sys` (kernel), `fatal`, `security`, `random` (kernel), `log`, `pwd` (file), `grp` (file), `shadow` (file), `pam` (peer), `dynlib` (file), `fdlopen` (file), `cffi`, `fnptr`, `callback`, `dxgi` (kernel) |
| threads | `atomic`, `thread`, `thread_agnos`, `thread_chan`, `thread_local`, `thread_macos`, `thread_win`, `sync`, `sync_macos`, `sync_windows`, `async` (peer, child), `async_agnos` (child), `async_macos` (child), `async_win` (peer, child) |
| memory | `alloc`, `alloc_agnos`, `alloc_cx`, `alloc_macos`, `alloc_scope`, `alloc_windows`, `freelist`, `mmap`, `poison`, `bounds`, `boxed` |
| strings | `string`, `str` (peer), `fmt`, `float_text`, `utf16`, `regex` (peer), `unicode/_cased_data`, `unicode/_casefold_data`, `unicode/_categories_data`, `unicode/_decode` (peer), `unicode/_normalize_data`, `unicode/_properties_data`, `unicode/casefold` (peer), `unicode/categories`, `unicode/normalize` (peer), `unicode/properties`, `unicode/utf8` (peer) |
| time | `chrono` (peer), `chrono_tz` (file, env) |
| collections | `vec`, `slice`, `hashmap`, `hashmap_fast`, `hashseed`, `heap`, `sort`, `tagged`, `result`, `trait` |
| math | `math` (peer), `simd`, `cpuid`, `overflow` |
| testing | `assert`, `test`, `bench`, `regression` (child, env), `regression_agnos` (child) |

A new module is placed here first: the program refuses to print while one is in no family, or in two.

## network

<!-- inventory: network -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `http` | 570 | 6 | 6/6 | - | - | - | - | - | 8 | http_response | - | - | peer |
| `net` | 2297 | 51 | 47/51 | 4 | 2 | - | - | - | 65 | dns_answer, net_conf | - | - | 9 + peer, file |
| `tls` | 2345 | 42 | 42/42 | - | 1 | - | - | - | 32 | - | - | 0/6 | 9 + peer, file |
| `tls_hostid` | 204 | - | - | 5 | - | - | - | - | 4 | - | - | - | peer |
| `tls_native` | 329 | - | - | 1 | - | - | - | - | 37 | - | - | - | - |
| `tls_native_conn` | 2215 | 20 | 20/20 | 1 | - | - | - | - | 45 | tls_client_hello | - | - | 5 + peer |
| `tls_native_ctx` | 466 | 6 | 6/6 | 3 | - | - | - | - | 45 | - | - | - | 3 |
| `tls_native_hs12` | 4368 | 39 | 39/39 | 3 | - | - | - | - | 46 | tls12_messages, tls_client_hello | - | - | 26 + peer, file |
| `tls_native_hs13` | 3490 | 29 | 29/29 | 3 | - | - | - | - | 46 | tls13_messages, tls_client_hello | - | 0/3 | 22 + peer, file |
| `tls_native_keysched` | 696 | 24 | 24/24 | 2 | - | - | - | - | 10 | - | - | - | 9 |
| `tls_native_lowlevel` | 333 | 14 | 14/14 | 4 | - | - | - | - | 19 | - | - | - | 7 + peer |
| `ws` | 821 | 12 | 11/11 | - | 1 | - | - | - | 9 | ws_client_frames | - | - | 1 + peer |
| `ws_server` | 480 | 16 | 15/15 | - | - | - | - | - | 13 | ws_server_frames, ws_server_handshake | - | - | 6 + peer |
<!-- /inventory -->

## encodings

<!-- inventory: encodings -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `ct` | 80 | 3 | 3/3 | - | 1 | - | - | - | 1 | - | - | - | 2 + peer |
| `keccak` | 238 | 2 | 2/2 | - | 1 | - | - | - | 1 | - | 4 | - | 2 + peer |
| `protobuf` | 276 | 21 | 19/21 | - | - | - | - | - | 1 | protobuf | - | - | 3 + peer |
| `sha1` | 190 | 1 | 1/1 | 1 | - | - | - | - | 2 | - | 1 | - | 1 + peer |
<!-- /inventory -->

## system

<!-- inventory: system -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `args` | 246 | 6 | 3/3 | - | - | 4 | 28 | - | 49 | - | - | - | 2 + env |
| `args_agnos` | 96 | 3 | - | - | - | 4 | 28 | - | 49 | - | - | - | 1 + env |
| `args_macos` | 86 | 3 | - | - | - | 4 | 28 | - | 49 | - | - | - | 1 + env |
| `args_win` | 76 | 3 | - | - | - | 4 | 28 | - | 49 | - | - | - | 1 + env |
| `audit_walk` | 704 | 5 | 3/5 | - | - | 2 | 1 | - | 2 | - | - | - | 1 + file, child |
| `callback` | 134 | 8 | 8/8 | - | - | - | - | - | 2 | - | - | - | - |
| `cffi` | 179 | 18 | 14/18 | - | - | - | - | - | 1 | - | - | - | 3 |
| `dxgi` | 104 | 2 | 0/2 | - | - | - | - | - | - | - | - | - | kernel |
| `dynlib` | 1735 | 15 | 15/15 | 1 | - | - | 1 | - | 9 | elf_load | - | 0/7 | 2 + file |
| `fatal` * | 38 | - | - | 8 | - | - | - | - | - | - | - | - | - |
| `fdlopen` | 1103 | 21 | 19/21 | 1 | - | - | - | - | 6 | elf_load | - | 0/11 | file |
| `flags` | 577 | 18 | 18/18 | - | - | - | - | - | 3 | - | - | - | 1 + env |
| `fnptr` * | 1030 | 9 | 9/9 | 23 | 6 | 2 | 4 | - | 150 | - | - | 0/18 | - |
| `fs` | 763 | 17 | 16/16 | 1 | 1 | 29 | 17 | - | 14 | - | 1 | - | 1 + file, kernel |
| `fs_win` | 240 | 2 | - | - | 1 | 27 | 5 | - | 10 | - | - | - | kernel |
| `grp` | 337 | 11 | 9/11 | - | - | - | - | - | 7 | identity_files | - | - | 7 + file |
| `io` | 2559 | 43 | 41/43 | 9 | 6 | 44 | 36 | - | 137 | - | 4 | - | 18 + file, env |
| `log` | 185 | 12 | 12/12 | - | - | - | - | - | 1 | - | - | - | - |
| `pam` | 243 | 3 | 3/3 | - | - | - | - | - | 3 | - | - | - | peer |
| `process` | 1753 | 21 | 21/21 | 3 | 1 | 2 | 6 | - | 56 | - | - | - | 5 + env, child |
| `process_agnos` | 551 | 17 | - | 3 | 1 | 1 | 6 | - | 56 | - | - | - | 5 + child |
| `process_win` | 1073 | 18 | - | 1 | 1 | 2 | 6 | - | 55 | - | - | - | 5 + env, child |
| `pwd` | 254 | 12 | 12/12 | - | - | - | - | - | 7 | identity_files | - | - | 4 + file |
| `random` | 54 | 1 | 1/1 | - | 2 | - | - | - | 2 | - | - | - | 1 + kernel |
| `sbi` | 103 | 9 | 9/9 | - | - | - | 1 | - | 1 | - | - | 0/1 | 1 + kernel |
| `security` | 133 | 2 | 2/2 | - | - | - | - | - | 1 | - | - | - | - |
| `shadow` | 188 | 6 | 6/6 | - | - | - | - | - | 5 | identity_files | - | - | 2 + file |
| `sys` | 572 | 20 | 13/16 | - | 1 | - | - | - | 5 | - | - | - | 1 + kernel |
| `syscalls` | 509 | 4 | 4/4 | 5 | 2 | 2 | 1 | - | 25 | - | - | 0/3 | - |
| `syscalls_aarch64_linux` | 1075 | 41 | - | 17 | 6 | 30 | 34 | - | 174 | - | - | - | 4 + kernel |
| `syscalls_linux_common` | 1710 | 122 | 116/118 | 35 | 9 | 39 | 41 | - | 279 | - | - | 0/1 | 30 + kernel |
| `syscalls_macos` | 786 | 41 | - | 17 | 6 | 30 | 34 | - | 174 | - | - | - | 4 + kernel |
| `syscalls_riscv64_linux` | 512 | 34 | - | 15 | 6 | 30 | 34 | - | 172 | - | - | - | 2 + kernel |
| `syscalls_windows` | 2127 | 151 | - | 38 | 9 | 40 | 47 | - | 288 | - | - | - | 33 + kernel |
| `syscalls_x86_64_agnos` | 3503 | 235 | - | 40 | 9 | 40 | 47 | - | 281 | - | - | - | 74 + kernel |
| `syscalls_x86_64_linux` | 674 | 34 | 34/34 | 15 | 6 | 30 | 34 | - | 172 | - | - | - | 2 + kernel |
<!-- /inventory -->

## threads

<!-- inventory: threads -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `async` | 1998 | 40 | 40/40 | - | 1 | - | - | - | 25 | dns_answer | - | - | 6 + peer, child |
| `async_agnos` | 433 | 29 | - | - | 1 | - | - | - | 25 | - | - | - | 6 + child |
| `async_macos` | 862 | 29 | - | - | 1 | - | - | - | 25 | - | - | - | 6 + child |
| `async_win` | 1337 | 29 | - | - | 1 | - | - | - | 25 | - | - | - | 6 + peer, child |
| `atomic` * | 348 | 7 | 7/7 | 21 | 8 | - | - | - | 32 | - | - | 0/5 | - |
| `sync` | 344 | 15 | 5/5 | 2 | 3 | - | - | - | 11 | - | - | 0/5 | - |
| `sync_macos` | 142 | 5 | - | 2 | 3 | - | - | - | 11 | - | - | - | - |
| `sync_windows` | 135 | 5 | - | 2 | 3 | - | - | - | 11 | - | - | - | - |
| `thread` | 805 | 14 | 14/14 | - | 2 | - | - | - | 64 | - | - | 0/2 | 3 |
| `thread_agnos` | 380 | 5 | - | - | 2 | - | - | - | 63 | - | - | - | - |
| `thread_chan` | 237 | - | - | 4 | - | - | - | - | - | - | - | - | - |
| `thread_local` | 864 | 8 | 5/8 | 1 | 3 | - | - | - | 13 | - | - | 0/5 | - |
| `thread_macos` | 367 | 13 | - | - | 2 | - | - | - | 64 | - | - | - | 1 |
| `thread_win` | 433 | 12 | - | - | 2 | - | - | - | 64 | - | - | - | 1 |
<!-- /inventory -->

## memory

<!-- inventory: memory -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `alloc` * | 1433 | 38 | 37/38 | 51 | 11 | 36 | 52 | 71 | 763 | - | 4 | 0/2 | 7 |
| `alloc_agnos` | 180 | 4 | - | 42 | 10 | 36 | 52 | 71 | 762 | - | 4 | - | 1 |
| `alloc_cx` | 168 | 4 | - | 42 | 10 | 36 | 52 | 71 | 762 | - | 4 | - | 1 |
| `alloc_macos` * | 265 | 4 | - | 42 | 10 | 36 | 52 | 71 | 762 | - | 4 | - | 1 |
| `alloc_scope` * | 32 | - | - | 5 | - | - | - | - | - | - | - | - | - |
| `alloc_windows` * | 281 | 4 | - | 42 | 10 | 36 | 52 | 71 | 762 | - | 4 | - | 1 |
| `bounds` | 78 | 5 | 5/5 | - | - | - | - | - | 2 | - | - | - | 5 |
| `boxed` | 100 | 5 | 5/5 | - | - | - | - | - | 2 | - | - | - | - |
| `freelist` | 1260 | 18 | 18/18 | 13 | 5 | - | - | - | 34 | freelist | 6 | - | 4 |
| `mmap` | 193 | 6 | 6/6 | 10 | 3 | 1 | - | - | 22 | - | - | - | 6 |
| `poison` | 1753 | 12 | 11/11 | 3 | 1 | - | - | - | 34 | keep_across_reset | - | 0/1 | 2 |
<!-- /inventory -->

## strings

<!-- inventory: strings -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `float_text` | 825 | 32 | 32/32 | - | - | - | - | - | 4 | f64_parse | - | - | - |
| `fmt` | 542 | 14 | 14/14 | 9 | 7 | 24 | 15 | - | 50 | - | 6 | - | 9 |
| `regex` | 1280 | 14 | 13/14 | - | - | - | - | - | 13 | regex | 6 | - | 5 + peer |
| `str` | 1121 | 78 | 78/78 | 14 | 6 | 42 | 28 | - | 180 | json_unescape, str_coerce | 24 | - | 14 + peer |
| `string` | 854 | 17 | 17/17 | 44 | 11 | 48 | 48 | - | 413 | string, string_memmove | 35 | 0/5 | 7 |
| `utf16` | 76 | - | - | 2 | - | 1 | - | - | 2 | - | - | - | - |
| `unicode/_cased_data` | 18 | - | - | 2 | 1 | - | - | - | - | - | - | - | - |
| `unicode/_casefold_data` | 31 | - | - | 1 | 1 | - | - | - | - | - | - | - | - |
| `unicode/_categories_data` | 16 | - | - | 1 | 1 | - | - | - | - | - | - | - | - |
| `unicode/_decode` | 239 | - | - | 6 | 1 | - | - | - | 4 | - | - | - | peer |
| `unicode/_normalize_data` | 111 | - | - | 1 | - | - | - | - | 1 | - | - | - | - |
| `unicode/_properties_data` | 23 | - | - | 1 | 1 | - | - | - | - | - | - | - | - |
| `unicode/casefold` | 233 | 6 | 6/6 | - | 1 | - | 1 | - | 6 | - | 3 | - | 1 + peer |
| `unicode/categories` | 71 | 1 | 1/1 | - | 1 | - | 4 | - | 2 | - | 1 | - | - |
| `unicode/normalize` | 650 | 6 | 6/6 | - | 1 | - | - | - | 6 | - | 4 | - | 2 + peer |
| `unicode/properties` | 49 | 5 | 5/5 | - | - | - | - | - | 2 | - | 1 | - | - |
| `unicode/utf8` | 28 | 2 | 2/2 | - | - | - | - | - | 1 | - | - | - | 2 + peer |
<!-- /inventory -->

## time

<!-- inventory: time -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `chrono` | 1116 | 50 | 50/50 | 14 | 6 | - | 4 | - | 87 | chrono_parse | 2 | 0/1 | 8 + peer |
| `chrono_tz` | 1047 | 12 | 12/12 | - | - | - | - | - | 2 | chrono_tz | - | - | 4 + file, env |
<!-- /inventory -->

## collections

<!-- inventory: collections -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `hashmap` | 907 | 33 | 33/33 | - | 4 | - | 3 | - | 17 | hashmap | 5 | - | - |
| `hashmap_fast` | 515 | 12 | 12/12 | - | - | - | - | - | 4 | - | 5 | 0/1 | - |
| `hashseed` | 130 | 1 | 1/1 | 2 | - | - | - | - | 2 | - | - | - | - |
| `heap` | 585 | 21 | 21/21 | - | - | - | - | - | 2 | heap | - | - | 4 |
| `result` | 138 | 8 | 8/8 | 3 | 7 | - | - | - | 88 | - | 5 | - | - |
| `slice` | 334 | 21 | 21/21 | 5 | 3 | - | - | - | 28 | - | 4 | - | 3 |
| `sort` | 365 | 5 | 5/5 | - | - | - | - | - | 2 | sort_stable | - | - | 3 |
| `tagged` | 163 | 8 | 8/8 | - | - | - | - | - | 6 | - | 2 | - | - |
| `trait` | 193 | 14 | 14/14 | - | - | - | - | - | 3 | - | - | - | 1 |
| `vec` * | 538 | 23 | 23/23 | 14 | 6 | 39 | 48 | 46 | 131 | vec | 9 | - | 6 |
<!-- /inventory -->

## math

<!-- inventory: math -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `cpuid` | 124 | - | - | 2 | - | - | - | - | 3 | - | - | 0/2 | - |
| `math` | 2333 | 61 | 58/58 | - | 1 | - | - | - | 12 | f64_fmod, f64_parse | 13 | 0/2 | 3 + peer |
| `overflow` | 112 | - | - | 1 | - | - | - | - | 7 | - | - | - | - |
| `simd` | 1063 | 209 | 209/209 | - | - | - | - | - | 48 | - | - | 0/5 | - |
<!-- /inventory -->

## testing

<!-- inventory: testing -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `assert` | 286 | 16 | 16/16 | - | - | - | 3 | - | 1052 | - | - | - | 1 |
| `bench` | 1162 | 29 | 29/29 | - | - | - | - | - | 6 | - | - | - | 5 |
| `regression` | 1835 | 31 | 31/31 | - | - | - | 7 | - | 12 | - | - | 0/1 | 10 + child, env |
| `regression_agnos` | 505 | 21 | - | - | - | - | 7 | - | 11 | - | - | - | 8 + child |
| `test` | 65 | 1 | 1/1 | - | - | - | - | - | 3 | - | - | - | - |
<!-- /inventory -->

## The architecture ladders

The second column is the fn whose body the ladder is in; `-` stands between fns. In the third, `another` is riscv64, the
only other architecture a ladder names.

<!-- inventory: ladders -->
| at | fn | names | a third architecture compiles | then |
|---|---|---|---|---|
| `lib/alloc.cyr:136` | `_alloc_lock_acquire` | x86 | aarch64's arm | `return 0;` |
| `lib/alloc.cyr:146` | `_alloc_lock_release` | x86 | aarch64's arm | `atomic_store(&_alloc_lock, 0);` |
| `lib/atomic.cyr:100` | `atomic_load_acquire` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/atomic.cyr:136` | `atomic_store_release` | x86, aarch64, another | an error that names the fn | `return 0;` |
| `lib/atomic.cyr:173` | `atomic_cas` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/atomic.cyr:266` | `atomic_fetch_add` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/atomic.cyr:326` | `atomic_fence` | x86, aarch64, another | an error that names the fn | `return 0;` |
| `lib/chrono.cyr:338` | `_chrono_init_mdays` | x86 | aarch64's arm | `_chrono_mdays = t;    # publish only once the table is compl` |
| `lib/cpuid.cyr:23` | `_simd_cpuid_probe` | x86 | nothing, and says why | `return 0;` |
| `lib/cpuid.cyr:58` | `_simd_xcr0_probe` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:674` | `_dynlib_tls_own` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:690` | - | x86 | nothing, and says why | `fn _dynlib_unfound(h, sym): i64 {` |
| `lib/dynlib.cyr:750` | `_dynlib_tls_reloc` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:1232` | `dynlib_open` | x86 | aarch64's arm | `var existing = _dynlib_find_loaded(path);` |
| `lib/dynlib.cyr:1326` | `dynlib_bootstrap_tls` | x86 | aarch64's arm | `var block = _mmap_anon_upto(_DYNLIB_TLS_BLOCK, ALLOC_MAX);` |
| `lib/dynlib.cyr:1361` | `dynlib_bootstrap_tls` | x86 | nothing, and says why | `}` |
| `lib/dynlib.cyr:1380` | `dynlib_bootstrap_tls` | x86 | aarch64's arm | `}` |
| `lib/fdlopen.cyr:232` | `dl_setjmp` | x86, aarch64, another | nothing: the fn answers at its other ladder | `}` |
| `lib/fdlopen.cyr:307` | `dl_setjmp` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/fdlopen.cyr:326` | `dl_longjmp` | x86, aarch64, another | nothing: the fn answers at its other ladder | `}` |
| `lib/fdlopen.cyr:390` | `dl_longjmp` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/fdlopen.cyr:530` | `fdlopen_helper_available` | x86 | aarch64's arm | `if (_fdlopen_must_trust() == 1) { return _fdlopen_verify_tru` |
| `lib/fdlopen.cyr:600` | `_fdlopen_mmap_elf_v` | x86 | aarch64's arm | `var oflags = 0;                    # O_RDONLY` |
| `lib/fdlopen.cyr:841` | `_fdlopen_enter_ldso` | x86 | nothing, and says why | `return 0;  # unreachable` |
| `lib/fdlopen.cyr:935` | `fdlopen_init` | x86 | nothing, and says why | `store64(state + FDL_STATUS, 0 - 6);` |
| `lib/fdlopen.cyr:974` | `fdlopen_init_full` | x86 | nothing, and says why | `store64(state + FDL_STATUS, 0 - 6);` |
| `lib/fdlopen.cyr:1014` | `_fdlopen_verify_trusted` | x86 | aarch64's arm | `var st[144];` |
| `lib/fdlopen.cyr:1049` | `fdlopen_init_trusted` | x86 | nothing, and says why | `if (state != 0) { store64(state + FDL_STATUS, 0 - 6); }` |
| `lib/fnptr.cyr:119` | `fncall0` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:182` | `fncall0` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:194` | `fncall1` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:257` | `fncall1` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:269` | `fncall2` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:338` | `fncall2` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:350` | `fncall3` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:425` | `fncall3` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:437` | `fncall4` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:518` | `fncall4` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:530` | `fncall5` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:620` | `fncall5` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:632` | `fncall6` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:729` | `fncall6` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:759` | `fncall7` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:876` | `fncall7` | x86, aarch64 | its own arm | `return result;` |
| `lib/fnptr.cyr:895` | `fncall8` | x86, aarch64 | nothing: the fn answers at its other ladder | `return result;` |
| `lib/fnptr.cyr:1024` | `fncall8` | x86, aarch64 | its own arm | `return result;` |
| `lib/hashmap_fast.cyr:68` | `_fhm_probe16` | x86 | aarch64's arm | `return result;` |
| `lib/math.cyr:1181` | `f64_fma` | x86, aarch64, another | its own arm | `if (f64_is_nan(r) == 1) { return _F64M_DNAN; }` |
| `lib/math.cyr:2046` | `_f64p_upto8` | x86 | aarch64's arm | `var z = (v & 0xF0F0F0F0F0F0F0F0) \| (((v + 0x0606060606060606` |
| `lib/poison.cyr:222` | `_poison_lock_release` | x86 | aarch64's arm | `atomic_store(&_poison_lock, 0);` |
| `lib/regression.cyr:981` | `_regression_sigpipe_hold` | x86, aarch64, another | an error that names the fn | `if (rc != 0) { return 0; }` |
| `lib/sbi.cyr:28` | - | another | aarch64's arm | `fn _sbi_ask(ext, fid, x0, x1, x2, out): i64 {` |
| `lib/simd.cyr:54` | - | x86, aarch64, another | no arm has code | `fn f64v2_splat(x_bits): f64v2 {` |
| `lib/simd.cyr:159` | - | x86, aarch64, another | no arm has code | `fn f64v4_splat(x_bits): f64v4 {` |
| `lib/simd.cyr:295` | - | x86, aarch64, another | no arm has code | `fn f32v4_splat(x_bits): f32v4 {` |
| `lib/simd.cyr:535` | - | x86, aarch64, another | no arm has code | `fn i32v4_splat(x): i32v4 {` |
| `lib/simd.cyr:591` | - | x86, aarch64, another | no arm has code | `fn i64v2_splat(x): i64v2 {` |
| `lib/string.cyr:61` | `streq` | x86, aarch64, another | aarch64's arm | `}` |
| `lib/string.cyr:139` | `memeq` | x86, aarch64, another | aarch64's arm | `}` |
| `lib/string.cyr:352` | `memcpy` | x86 | aarch64's arm | `if ((dst & 7) != 0) {` |
| `lib/string.cyr:411` | `memmove` | x86 | aarch64's arm | `if (((dst + n) & 7) != 0) {` |
| `lib/string.cyr:455` | `memmove` | x86 | aarch64's arm | `if ((dst & 7) != 0) {` |
| `lib/sync.cyr:151` | `mutex_lock` | x86 | aarch64's arm | `return 0;` |
| `lib/sync.cyr:163` | `mutex_trylock` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:175` | `mutex_timedlock` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:226` | `_mutex_wait` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:234` | `mutex_unlock` | x86 | aarch64's arm | `if (atomic_cas(m, 1, 0) == 1) { return 0; }` |
| `lib/syscalls.cyr:44` | - | x86, aarch64, another | an error that names the fn | `fn sys_clock_monotonic_ns(): i64 {` |
| `lib/syscalls.cyr:239` | `signal_ignore` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/syscalls.cyr:303` | `signal_default` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/syscalls_linux_common.cyr:262` | - | x86 | aarch64's arm | `fn sys_read(fd, buf, count): i64 {` |
| `lib/thread.cyr:222` | `_thread_spawn` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread.cyr:361` | `_thread_spawn_detached` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread_local.cyr:166` | - | x86 | nothing, and says why | `var _tlocal_foreign = 0;    # set by thread_local_use_foreig` |
| `lib/thread_local.cyr:595` | `_tlocal_install` | x86 | nothing: the fn answers at its other ladder | `}` |
| `lib/thread_local.cyr:599` | `_tlocal_install` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/thread_local.cyr:675` | `thread_local_get` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread_local.cyr:731` | `thread_local_set` | x86, aarch64, another | an error that names the fn | `return 0;` |
| `lib/tls.cyr:239` | `_tls_libssl_thread_ok` | x86 | nothing, and says why | `return true;` |
| `lib/tls.cyr:514` | `_tls_init_resolve` | x86 | aarch64's arm | `_tls_ok = 1;` |
| `lib/tls.cyr:940` | `_tls_resolve_introspect_syms` | x86 | aarch64's arm | `_tls_introspect_resolved = 1;` |
| `lib/tls.cyr:1799` | `_tls_ssl_sock_timed_out` | x86 | nothing, and says why | `return 0;` |
| `lib/tls.cyr:1871` | `_tls_sigpipe_hold` | x86 | nothing, and says why | `return 0;` |
| `lib/tls.cyr:1895` | `_tls_sigpipe_release` | x86 | nothing, and says why | `return 0;` |
| `lib/tls_native_hs13.cyr:1601` | `_tn_pk_find` | x86 | aarch64's arm | `while (e != 0) {` |
| `lib/tls_native_hs13.cyr:1710` | `_tn_pk_new` | x86 | aarch64's arm | `atomic_store(&_tn_pk_head, e);` |
| `lib/tls_native_hs13.cyr:1723` | `_tn_pk_add` | x86 | aarch64's arm | `atomic_store(&_tn_pk_claim, 0);` |
<!-- /inventory -->

A third architecture falls through none of them. "A third" is one that no ladder names, so an arm for riscv64 answers riscv64
alone, and the port after it is told as this one was.

| The fourth column | What it means | Where |
|---|---|---|
| aarch64's arm | the ladder says "not x86": a fence, an aligned load, a decline of x86-64's loader, a shorter body where unaligned loads are allowed | `alloc`, `chrono`, `dynlib`, `fdlopen`, `hashmap_fast`, `math`, `poison`, `sbi`, `string`, `sync`, `syscalls_linux_common`, `tls`, `tls_native_hs13` |
| its own arm | an answer that needs no instruction of its own: `callptr`, the soft multiply-add | `fnptr`, `math` |
| an error that names the fn | `#assert 0`: the build fails until the architecture has its arm | `atomic`, `thread`, `thread_local`, `fdlopen`'s setjmp pair, `regression`, `syscalls` |
| nothing: the fn answers at its other ladder | one of the two rows above, further down | `fnptr`, `fdlopen`, `thread_local` |
| nothing, and says why | the fn, or its caller, has declined before it, and the `#else` says so | `cpuid`, `dynlib`, `fdlopen`, `thread_local`, `tls` |
| no arm has code | the `#inline` hint | `simd` |

`tests/gates/platform/arch_ladders_fail_closed.sh` keeps it so (`stdlib_inventory.cyr --gaps`), and builds and runs the
library for an architecture that does not exist. The reader also names an `#else` that holds machine code, which is some
other architecture's, and it takes an `#elif` for no answer: that directive reads a number. A plain load where an acquire
is meant is code, and no reader of ladders can call it wrong: that gate lists the fns that must refuse by name.
