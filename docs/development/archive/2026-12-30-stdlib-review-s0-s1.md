# The stdlib review: the inventory and the findings of S0, and S1's units — archived

> Moved here on 2026-12-30 from [stdlib-review.md](../stdlib-review.md), which keeps the figures of today and what is still open. This is
> the text of 6.8.1 to 6.8.4: the figures are of commit `f5eb74a3b` (2026-12-22), and each numbered finding is as it was found. What
> became of them is in the [CHANGELOG](../../../CHANGELOG.md), [6.8.1], [6.8.2] and [6.8.3].


The review of the non-folded standard library, one family at a time over the v6.8.x releases
([roadmap.md](../roadmap.md), "the stdlib review arc"). This is its phase S0: what each module is, who calls it, what
tests it, and where S1 (hardening) should look first. No `lib/` file changes in S0.

The scope is every file of `lib/` and `lib/unicode/` that is not a fold (the folds are the table of
[ecosystem.md](../../ecosystem.md)): 112 modules at 6.8.1's open (the
roadmap says 111, at 6.8.0's).

The families stand in the order S1 should take them: the most exposed first. The tables are written by a program; the
text around them is judgment, dated 2026-12-22, on commit `f5eb74a3b`. The figures are of that commit too, but for the
ladders, which are 6.8.1's after its sweep.

## The figures

<!-- inventory: totals -->
| family | modules | in a compiler | lines | fns | entered | not measured | ladders | fns taking a length |
|---|--:|--:|--:|--:|--:|--:|--:|--:|
| network | 13 | - | 17971 | 257 | 252/257 | - | 0/9 | 97 |
| encodings | 4 | - | 738 | 27 | 25/27 | - | - | 8 |
| system | 35 | 2 | 25703 | 941 | 544/602 | 285 | 0/39 | 209 |
| threads | 13 | 1 | 8795 | 211 | 146/167 | 34 | 0/17 | 29 |
| memory | 11 | 4 | 4511 | 99 | 88/91 | 8 | 0/3 | 27 |
| strings | 16 | - | 6021 | 173 | 155/173 | - | 0/5 | 40 |
| time | 2 | - | 2075 | 62 | 60/62 | - | 0/1 | 12 |
| collections | 10 | 1 | 3900 | 146 | 129/146 | - | 0/1 | 17 |
| math | 4 | - | 3516 | 270 | 247/270 | - | 0/8 | 3 |
| testing | 5 | - | 3847 | 98 | 68/77 | 21 | 0/1 | 24 |
| all | 113 | 8 | 77077 | 2284 | 1714/1872 | 348 | 0/84 | 466 |
<!-- /inventory -->

`programs/dev/stdlib_inventory.cyr` writes every table here, from the tree. Its opening comment defines each column:

| Column | What it counts |
|---|---|
| `*` after the name | a compiler's own image holds the module: a change moves the compiler's bytes (fixpoint and seed) |
| fns | public fns, every target's arm |
| entered | of those, the ones the `.tcyr` corpus enters when it runs, over the ones counted; `-` is not measured |
| lib, folds, cbt, programs, src | files there that call one of them. Peers that declare the same name share the count. A module with no public fn: files that call a private one of its, or, where none does, that `include` it |
| tests, fuzz, bench | `.tcyr` files that call one, the fuzz harnesses, the bench rows whose timed fn calls one |
| ladders | `#ifdef CYRIUS_ARCH_*` ladders a third architecture on Linux falls through (nothing for it, or x86's arm), over those it reaches |
| lengths | public fns that take a length, then who else chooses one: `peer` (a network peer), `file` (a file's bytes), `env` (the environment or argv), `child` (a child process's output), `kernel` (a count the kernel hands back) |

Seven modules are counted by their includes, since nothing calls a fn of theirs by name: `tls_native` (its includes and
error codes), `alloc_scope` (variables), four of the `unicode/_*_data` tables, and `overflow`, whose fns the compiler
calls for the saturating and checked operators. `security` is the one module nothing includes.

To write them again at the start and the end of a phase:

```sh
cyrius run programs/dev/stdlib_inventory.cyr --write                       # entered: from tests/data/coverage_floors.txt
cyrius run programs/dev/stdlib_inventory.cyr --write --cov "$T/cf/table"   # entered: from a run of the corpus, below
```

"Entered" here is a run of the whole corpus on five hosts, as one union: x86-64 Linux, aarch64 Linux (pi), macOS arm64
(ecb), macOS x86-64 (ach) and Windows (cass), 945 files on each, every one exit 0. Per file, with a compiler that runs on
the host and targets it, then with a `cyrius` built from this
tree:

```sh
CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$T/u/$n" ./cycc < "$f" > "$T/t" && chmod +x "$T/t" && "$T/t"
. tests/gates/memory/coverage_floors.inc      # with ROOT set to the checkout
_cf_union "$T"/u/* > "$T/union"               # the records of every host
_cf_measure "$T/cyrius" "$ROOT" "$T/union" "$T/cf"    # writes $T/cf/table, the --cov file
```

No host runs agnos or cx, so their eight peers (317 fns) stay unmeasured, and the 18 fns in agnos and cx arms of
other files are not counted. The floors file is x86-64 Linux alone: a write
without `--cov` shows the other targets' peers as not measured. "No test enters it" below means on none of the five.
The compiler puts no counter in a `#naked` fn, so one never reads as entered: the two that `fdlopen` lacks (19/21) are
`dl_setjmp` and `dl_longjmp`, which `tests/tcyr/crossos/setjmp_naked.tcyr` calls.

## Families

| Family | Modules |
|---|---|
| network | `net` (peer, file), `http` (peer), `ws` (peer), `ws_server` (peer), `tls` (peer, file), `tls_hostid` (peer), `tls_native`, `tls_native_conn` (peer), `tls_native_ctx`, `tls_native_hs12` (peer, file), `tls_native_hs13` (peer, file), `tls_native_keysched`, `tls_native_lowlevel` (peer) |
| encodings | `protobuf` (peer), `sha1` (peer), `keccak` (peer), `ct` (peer) |
| system | `syscalls`, `syscalls_aarch64_linux` (kernel), `syscalls_riscv64_linux` (kernel), `syscalls_linux_common` (kernel), `syscalls_macos` (kernel), `syscalls_windows` (kernel), `syscalls_x86_64_agnos` (kernel), `syscalls_x86_64_linux` (kernel), `io` (file, env), `fs` (file, kernel), `fs_win` (kernel), `audit_walk` (file, child), `args` (env), `args_agnos` (env), `args_macos` (env), `args_win` (env), `flags` (env), `process` (env, child), `process_agnos` (child), `process_win` (env, child), `sys` (kernel), `fatal`, `security`, `random` (kernel), `log`, `pwd` (file), `grp` (file), `shadow` (file), `pam` (peer), `dynlib` (file), `fdlopen` (file), `cffi`, `fnptr`, `callback`, `dxgi` (kernel) |
| threads | `atomic`, `thread`, `thread_agnos`, `thread_chan`, `thread_local`, `thread_macos`, `thread_win`, `sync`, `sync_macos`, `sync_windows`, `async` (peer, child), `async_agnos` (child), `async_macos` (child), `async_win` (peer, child) |
| memory | `alloc`, `alloc_agnos`, `alloc_cx`, `alloc_macos`, `alloc_scope`, `alloc_windows`, `freelist`, `mmap`, `poison`, `bounds`, `boxed` |
| strings | `string`, `str` (peer), `fmt`, `float_text`, `utf16`, `regex` (peer), `unicode/_cased_data`, `unicode/_casefold_data`, `unicode/_categories_data`, `unicode/_decode` (peer), `unicode/_normalize_data`, `unicode/_properties_data`, `unicode/casefold` (peer), `unicode/categories`, `unicode/normalize` (peer), `unicode/properties`, `unicode/utf8` (peer) |
| time | `chrono` (peer), `chrono_tz` (file, env) |
| collections | `vec`, `slice`, `hashmap`, `hashmap_fast`, `hashseed`, `heap`, `sort`, `tagged`, `result`, `trait` |
| math | `math` (peer), `simd`, `cpuid`, `overflow` |
| testing | `assert`, `test`, `bench`, `regression` (child, env), `regression_agnos` (child) |

A new module is placed here first; the program refuses to print while one is in no family, or in two.

One S1 lane per family. A unit is one implementer's bite with its review:

| Family | S1 units | How they split |
|---|--:|---|
| network | 3 | `net`, `http`, `ws`, `ws_server` · `tls` with the native ctx, conn, keysched and lowlevel · the 1.2 and 1.3 handshakes |
| encodings | 1/2 | rides with a network unit; `protobuf` first |
| system | 3 | accounts, files, args, flags · processes, `dynlib`, `fdlopen`, `fnptr` · the syscall peers |
| threads | 2 | `atomic`, `sync`, `thread`, `thread_local` · the four `async` files |
| memory | 1 | |
| strings | 1 | |
| time | 1/2 | |
| collections | 1/2 | |
| math | 1/2 | |
| testing | 1/2 | |

The port's lanes of 6.8.1 edit the ladders of `alloc`, `freelist`, `poison`, `atomic`, `sync`, `thread`, `thread_local`,
`chrono`, `string`, `fnptr` and `fdlopen`, the syscall peers, and single lines of `dynlib`, `regression`, `tls` and
`tls_native_hs13`. By the arc's own rule, a family the port edits in a release waits for the next one: encodings,
collections, math and the first system unit can open first, and network once the lane with the TLS issues has landed.

### S2 — the parts that change no behaviour: ✅ shipped in 6.8.4 (2026-12-25)

The user's D1 of 6.8.4 took from S2 what changes no behaviour: one body for the helpers that several modules had a copy of (the threads family, the
per-platform system files, helpers copied between modules) and the private fns that nothing calls. 46 private fns are gone, two files are new
(`thread_chan`, `utf16`), 62 library mutants more. Left of S2, each a decision of the user's: one error convention per family where they differ, the
five `alloc` files, and the removal of a public name (66 public fns that nothing in the checkout calls are listed in `~/.cache/c6/684_public_unused.md`).

### S1 — ✅ shipped in 6.8.3 (2026-12-24)

S1 was a release of its own (the user, 2026-12-23), scoped on 6.8.1's code: the table's last column names the findings that no longer held then. **Every numbered finding below that a unit names is closed. A fault is repaired, with a row that was red before. A missing test or harness is there now; where it found nothing (system 7, threads 3, memory 4, testing 3, math 1 and 3, strings 2 and 3) its rows were green from the start. The text of a finding is S0's, as it was found.** The record is CHANGELOG [6.8.3].
The tables below are S0's (6.8.1); they are written again at S2's open. `heap_kept_in_globals.sh` and `stdlib_inventory --kept` are new with S1.
Not in S1, and still open for S2 and S3: memory 5 (the five `alloc` files), collections 3 (`vec_reserve_a`), math 2 (the soft paths; they have
rows), the shapes the ladders section names. Collections 1 is a constraint and math 4 says what is right: neither is a fault.

| Unit | What it repairs | Findings |
|---|---|---|
| net N1 | the WebSocket client and server keep RFC 6455's rules: accept value, masking, reserved bits, fragments | network 3, 4 |
| net N2 | an HTTP body cut short is a failure; harnesses for the resolver's files and protobuf; protobuf's lengths; keccak and sha1 clear what they hashed | network 5, 6; encodings 2, 3, 4, 6 (1 and 5 were repaired in 6.8.1) |
| net N3 | the TLS core answers a refused length or primitive with an error | the S1 checklist |
| net N4 | fuzz harnesses for the TLS 1.2 and 1.3 messages; a post-handshake message split over records | network 1, 2 |
| thr T1 | a thread never runs without its guard page; thread-local slots are checked; tests for the async verbs none enters | threads 2, 3 |
| thr T3 | the async runtime reports what failed instead of answering 0 | threads 1 |
| sys S1 | the identity files are read whole and leave no hash behind; the flag parser refuses an overflow | system 2, 3, 6 (1 was repaired in 6.8.1) |
| sys S2 | the two ELF loaders check the file they map; loaded code is no longer writable | system 4, 5 (4's signed offset was repaired in 6.8.1) |
| sys S3 | the privilege, mount and Landlock wrappers are run for their effect; a refused monotonic clock says so | system 7, 8 |
| mem M1 | heap pointers kept in globals are visible; a file mapping holds the file on Windows; the unentered helpers tested | memory 2 – 5, collections 2, 4 (memory 1 was repaired in 6.8.1); [the Windows mapping](../issues/archived/2026-12-23-mmap-file-answers-zeros-on-windows.md) |
| mem M2 | text output that fails says so; the number readers get a checked form | strings 4, 5 |
| mem M3 | a fuzz harness for each parser of outside text: regex, Unicode, JSON strings, floats | strings 1 – 3, math 1 (its own fault was repaired in 6.8.1) |
| mem M4 | time that cannot be read or held says so; the test helpers refuse a missing source; the unentered vector fns tested | time 1 – 3, testing 2, 3, math 3 (testing 1 was repaired in 6.8.1) |

A fourteenth unit, thr T2, is in 6.8.2: `async_resolve` sends every query with one fixed id and takes the answer to another question,
which a host off the path can forge. So is one repair of sys S1's: `grp_getgrouplist` fills 64-bit slots and `sys_setgroups` reads
32-bit ids, so a program that hands one to the other keeps group 0.

**The four questions of 6.8.3's decision round, answered by the user on 2026-12-24:**
1. A WebSocket message sent in fragments comes back whole from `ws_server_recv` and `ws_recv`.
2. `http_get` on a response over its 64 KiB buffer is a failure.
3. Time arithmetic that does not fit saturates, as `+|` and `*|` do.
4. `str_to_int` and `str_to_hex` keep their answers; `str_to_int_ok` and `str_to_hex_ok` beside them are the checked forms.

A fifteenth unit, net N5, was added at the integration: a TLS hello split over records is read whole. It found CYRIUS-2026-0063.

"Reproduced" below means a probe on this commit showed it, on x86-64 Linux; "read" means the code says so and nothing was
run. The network family's issues already placed at 6.8.1 (`docs/development/issues/2026-12-22-*tls*`) are not repeated.

## network

<!-- inventory: network -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `http` | 448 | 6 | 6/6 | - | - | - | - | - | 7 | http_response | - | - | peer |
| `net` | 2294 | 51 | 47/51 | 4 | 2 | - | - | - | 59 | dns_answer | - | - | 9 + peer, file |
| `tls` | 2302 | 42 | 42/42 | - | 1 | - | - | - | 30 | - | - | 0/6 | 9 + peer, file |
| `tls_hostid` | 204 | - | - | 5 | - | - | - | - | 4 | - | - | - | peer |
| `tls_native` | 329 | - | - | 1 | - | - | - | - | 34 | - | - | - | - |
| `tls_native_conn` | 2151 | 20 | 20/20 | 1 | - | - | - | - | 40 | - | - | - | 5 + peer |
| `tls_native_ctx` | 457 | 6 | 6/6 | 3 | - | - | - | - | 41 | - | - | - | 3 |
| `tls_native_hs12` | 4351 | 39 | 39/39 | 3 | - | - | - | - | 42 | - | - | - | 26 + peer, file |
| `tls_native_hs13` | 3376 | 29 | 29/29 | 3 | - | - | - | - | 42 | tls_client_hello | - | 0/3 | 22 + peer, file |
| `tls_native_keysched` | 661 | 24 | 23/24 | 2 | - | - | - | - | 7 | - | - | - | 9 |
| `tls_native_lowlevel` | 336 | 14 | 14/14 | 4 | - | - | - | - | 14 | - | - | - | 7 + peer |
| `ws` | 563 | 11 | 11/11 | - | 1 | - | - | - | 7 | ws_client_frames | - | - | 1 + peer |
| `ws_server` | 499 | 15 | 15/15 | - | - | - | - | - | 11 | ws_server_frames, ws_server_handshake | - | - | 6 + peer |
<!-- /inventory -->

1. The TLS 1.2 handshake has no fuzz harness: `_tn_parse_certificate_12`, `_tn_12_parse_server_kex`,
   `_tn_12_parse_cert_request`, `_tn_12_parse_client_hello`, `tls_native_client_parse_server_hello_12`.
2. The TLS 1.3 harness covers the ClientHello alone. `tls_native_client_recv_flight` (166 lines of code),
   `tls_native_client_process_hrr` and `_tn_post_handshake` (KeyUpdate, tickets) read the peer's lengths too.
3. `lib/ws.cyr` `ws_connect`: any `101` opens the socket. `Sec-WebSocket-Accept` is never compared with the key sent, and
   the status is read at bytes 9 to 11 without checking `HTTP/1.` before them (read).
4. `lib/ws_server.cyr` `_wss_recv_header`: FIN is checked on control frames only, the reserved bits never, and an unmasked
   client frame is taken. `ws_server_recv` hands each fragment over as a whole message (read).
5. `lib/http.cyr` `_http_exchange`: a read error after the first byte, and the 64 KiB ceiling, both return what came as a
   success. `Content-Length` is never compared, so `http_get_r` answers `Ok` for a body cut short (read).
6. `lib/net.cyr`: `_net_conf_scan_fam` (`/etc/hosts`, `resolv.conf`) and `_net_parse_ipv6_n` have no harness; only the DNS
   answer does.

## encodings

<!-- inventory: encodings -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `ct` | 80 | 3 | 3/3 | - | 1 | - | - | - | 1 | - | - | - | 2 + peer |
| `keccak` | 217 | 2 | 2/2 | - | 1 | - | - | - | 1 | - | 4 | - | 2 + peer |
| `protobuf` | 266 | 21 | 19/21 | - | - | - | - | - | 1 | - | - | - | 3 + peer |
| `sha1` | 175 | 1 | 1/1 | 1 | - | - | - | - | 2 | - | 1 | - | 1 + peer |
<!-- /inventory -->

1. `lib/protobuf.cyr` `pb_read_bytes` (233): the length is the peer's varint and only `dp + len > end` guards it.
   Reproduced: the 11 bytes `0A F5 FF FF FF FF FF FF FF FF 01` give a length of -11 and a next position of 0, so a decode
   loop over `pb_skip` never ends; a length of 2^63 - 1 is handed out as valid. Compare `len < 0 || len > end - dp`.
   **Fixed in 6.8.1** (CYRIUS-2026-0061).
2. `pb_read_varint`: a tenth byte keeps only its lowest bit, and the rest are dropped without a word. Reproduced: nine
   `80` then `7E` reads as 0.
3. `pb_write_bytes`: a negative length writes its ten-byte varint and no data. Reproduced: 11 bytes for a length of -3.
4. `protobuf` has no fuzz harness and one test file.
5. `lib/ct.cyr` `ct_eq_bytes`: a negative `n` compares nothing and answers 1, equal. Reproduced. A comparison of secrets
   should fail closed. No test passes a negative length. **Fixed in 6.8.1**: a negative length is not equal.
6. `lib/sha1.cyr` and `lib/keccak.cyr` leave the message's last block and the state on the stack. Decide with `secret var`
   whether they are used on key material.

## system

<!-- inventory: system -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `args` | 302 | 6 | 3/3 | - | - | 4 | 27 | - | 39 | - | - | - | 2 + env |
| `args_agnos` | 96 | 3 | - | - | - | 4 | 27 | - | 39 | - | - | - | 1 + env |
| `args_macos` | 86 | 3 | 3/3 | - | - | 4 | 27 | - | 39 | - | - | - | 1 + env |
| `args_win` | 110 | 3 | 3/3 | - | - | 4 | 27 | - | 39 | - | - | - | 1 + env |
| `audit_walk` | 704 | 5 | 3/5 | - | - | 2 | 1 | - | 2 | - | - | - | 1 + file, child |
| `callback` | 134 | 8 | 8/8 | - | - | - | - | - | 2 | - | - | - | - |
| `cffi` | 179 | 18 | 14/18 | - | - | - | - | - | 1 | - | - | - | 3 |
| `dxgi` | 104 | 2 | 0/2 | - | - | - | - | - | - | - | - | - | kernel |
| `dynlib` | 1625 | 13 | 12/13 | 1 | - | - | 1 | - | 8 | - | - | 0/7 | 2 + file |
| `fatal` * | 38 | - | - | 8 | - | - | - | - | - | - | - | - | - |
| `fdlopen` | 1125 | 21 | 19/21 | 1 | - | - | - | - | 6 | - | - | 0/11 | file |
| `flags` | 573 | 18 | 18/18 | - | - | - | - | - | 1 | - | - | - | 1 + env |
| `fnptr` * | 1030 | 9 | 9/9 | 23 | 6 | 2 | 4 | - | 130 | - | - | 0/18 | - |
| `fs` | 771 | 17 | 16/16 | 1 | 1 | 29 | 17 | - | 13 | - | 1 | - | 1 + file, kernel |
| `fs_win` | 305 | 2 | 2/2 | - | 1 | 27 | 5 | - | 9 | - | - | - | kernel |
| `grp` | 368 | 10 | 8/10 | - | - | - | - | - | 5 | - | - | - | 6 + file |
| `io` | 2312 | 43 | 40/43 | 12 | 6 | 43 | 36 | - | 116 | - | 4 | - | 18 + file, env |
| `log` | 185 | 12 | 12/12 | - | - | - | - | - | 1 | - | - | - | - |
| `pam` | 243 | 3 | 3/3 | - | - | - | - | - | 3 | - | - | - | peer |
| `process` | 1806 | 21 | 21/21 | 3 | 1 | 2 | 6 | - | 46 | - | - | - | 5 + env, child |
| `process_agnos` | 568 | 17 | - | 3 | 1 | 1 | 6 | - | 46 | - | - | - | 5 + child |
| `process_win` | 1092 | 18 | 17/18 | 1 | 1 | 2 | 6 | - | 45 | - | - | - | 5 + env, child |
| `pwd` | 334 | 12 | 12/12 | - | - | - | - | - | 6 | - | - | - | 4 + file |
| `random` | 54 | 1 | 1/1 | - | 2 | - | - | - | 2 | - | - | - | 1 + kernel |
| `security` | 55 | - | - | - | - | - | - | - | - | - | - | - | - |
| `shadow` | 217 | 6 | 6/6 | - | - | - | - | - | 4 | - | - | - | 2 + file |
| `sys` | 581 | 20 | 13/16 | - | 1 | - | - | - | 5 | - | - | - | 1 + kernel |
| `syscalls` | 496 | 4 | 4/4 | 4 | 2 | 2 | 1 | - | 21 | - | - | 0/3 | - |
| `syscalls_aarch64_linux` | 1107 | 41 | 36/41 | 17 | 6 | 30 | 33 | - | 144 | - | - | - | 4 + kernel |
| `syscalls_linux_common` | 1565 | 118 | 103/118 | 37 | 9 | 39 | 39 | - | 234 | - | - | - | 30 + kernel |
| `syscalls_macos` | 812 | 41 | 39/41 | 17 | 6 | 30 | 33 | - | 144 | - | - | - | 4 + kernel |
| `syscalls_riscv64_linux` | 541 | 34 | - | 15 | 6 | 30 | 33 | - | 142 | - | - | - | 2 + kernel |
| `syscalls_windows` | 1987 | 147 | 96/101 | 40 | 9 | 40 | 45 | - | 243 | - | - | - | 33 + kernel |
| `syscalls_x86_64_agnos` | 3497 | 231 | - | 44 | 9 | 40 | 45 | - | 237 | - | - | - | 74 + kernel |
| `syscalls_x86_64_linux` | 701 | 34 | 23/34 | 15 | 6 | 30 | 33 | - | 142 | - | - | - | 2 + kernel |
<!-- /inventory -->

1. `lib/pwd.cyr`, `lib/grp.cyr`, `lib/shadow.cyr`: the file is kept in an `alloc()` block that `alloc_reset()` hands out
   again. Reproduced: after a reset, `pwd_getpwnam("root")` answered uid 7777 from the program's next buffer. The same class
   as the `alloc_reset` issues of 2026-12-22, which do not name these three. `lib/process_win.cyr` `_win_sysdir_s` (the path
   of `cmd.exe`) has it too (read).
   **Fixed in 6.8.1**, all four: a mapping of its own.
2. The same three read at most 128 KiB and treat what came as the whole file. Reproduced: an `/etc/group` cut inside
   `sudo:x:27:alice` gave user `ali` group 27, and `alice` none. A file past the ceiling should be an error.
3. `lib/shadow.cyr` `shadow_invalidate_cache` clears the length and leaves the password hashes in memory.
4. `lib/dynlib.cyr` `dynlib_open` (641, 188 lines of code): in the loader, `p_filesz > p_memsz` is not refused before
   a `MAP_FIXED`, both segment maps' results are dropped, the relocations' `r_offset < span` is signed, and an unresolved
   symbol stays unrelocated without a word (read).
5. `lib/fdlopen.cyr` `_fdlopen_mmap_elf_v` (526): the program headers are never compared with the file's size, the
   `mprotect` at 650 is dropped, and a refused header leaves the file mapped (read).
6. `lib/flags.cyr` `_flags_parse_int` (308): no overflow test. Reproduced: `--num=18446744073709551617` is accepted as 1.
7. No test enters the wrappers for `setuid`, `setgid`, `setgroups`, `setresuid`, `umount2` and the three Landlock calls. A
   wrong number there is a privilege that was never dropped.
8. `lib/security.cyr` (the constants of the Landlock calls): no file of `lib/`, `cbt/`, `programs/`, `src/` or `tests/`
   includes it. One check of `check.sh` compiles a program that does and compares six of its values
   (`_syscall_surface_v5735_gate`); no ruleset is ever built. The rights stop at Linux 5.13's: `TRUNCATE`, for one, is
   absent, so a ruleset made from them leaves truncation open (read).

## threads

<!-- inventory: threads -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `async` | 1684 | 40 | 28/40 | - | 1 | - | - | - | 21 | dns_answer | - | - | 6 + peer, child |
| `async_agnos` | 496 | 29 | - | - | 1 | - | - | - | 21 | - | - | - | 6 + child |
| `async_macos` | 1001 | 29 | 23/29 | - | 1 | - | - | - | 21 | - | - | - | 6 + child |
| `async_win` | 1425 | 29 | 26/29 | - | 1 | - | - | - | 21 | - | - | - | 6 + peer, child |
| `atomic` * | 348 | 7 | 7/7 | 20 | 8 | - | - | - | 27 | - | - | 0/5 | - |
| `sync` | 344 | 15 | 5/5 | 3 | 3 | - | - | - | 10 | - | - | 0/5 | - |
| `sync_macos` | 148 | 5 | 5/5 | 3 | 3 | - | - | - | 10 | - | - | - | - |
| `sync_windows` | 141 | 5 | 5/5 | 3 | 3 | - | - | - | 10 | - | - | - | - |
| `thread` | 980 | 14 | 14/14 | - | 2 | - | - | - | 56 | - | - | 0/2 | 3 |
| `thread_agnos` | 380 | 5 | - | - | 2 | - | - | - | 55 | - | - | - | - |
| `thread_local` | 856 | 8 | 8/8 | 1 | 3 | - | - | - | 12 | - | - | 0/5 | - |
| `thread_macos` | 517 | 13 | 13/13 | - | 2 | - | - | - | 56 | - | - | - | 1 |
| `thread_win` | 475 | 12 | 12/12 | - | 2 | - | - | - | 56 | - | - | - | 1 |
<!-- /inventory -->

1. `lib/async.cyr` `async_timeout`: one `epoll_wait` whose answer is read as "timed out". Reproduced: a stop and continue of
   the process ends a 5 s wait at once with -1 and kills the body, and a deadline of 2^32 + 5 ms expires in 5 ms.
   `fd_wait_ready` already handles both.
2. `lib/thread.cyr` `mmap_stack`: the guard page's `mprotect` result is dropped, so a thread can run with no guard.
3. No test enters the rwlock, future, join and select fns of `lib/async.cyr` (11 of them), or its `cancel_token_check`.

## memory

<!-- inventory: memory -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `alloc` * | 1406 | 38 | 37/38 | 55 | 11 | 36 | 50 | 67 | 694 | - | 4 | 0/2 | 7 |
| `alloc_agnos` | 149 | 4 | - | 46 | 10 | 36 | 50 | 67 | 693 | - | 4 | - | 1 |
| `alloc_cx` | 168 | 4 | - | 46 | 10 | 36 | 50 | 67 | 693 | - | 4 | - | 1 |
| `alloc_macos` * | 229 | 4 | 4/4 | 46 | 10 | 36 | 50 | 67 | 693 | - | 4 | - | 1 |
| `alloc_scope` * | 32 | - | - | 5 | - | - | - | - | - | - | - | - | - |
| `alloc_windows` * | 245 | 4 | 4/4 | 46 | 10 | 36 | 50 | 67 | 693 | - | 4 | - | 1 |
| `bounds` | 78 | 5 | 5/5 | - | - | - | - | - | 2 | - | - | - | 5 |
| `boxed` | 100 | 5 | 5/5 | - | - | - | - | - | 2 | - | - | - | - |
| `freelist` | 1067 | 18 | 18/18 | 11 | 5 | - | - | - | 31 | freelist | 6 | - | 4 |
| `mmap` | 135 | 6 | 4/6 | 10 | 3 | - | - | - | 13 | - | - | - | 6 |
| `poison` | 902 | 11 | 11/11 | 7 | 1 | - | - | - | 23 | - | - | 0/1 | 1 |
<!-- /inventory -->

1. `lib/freelist.cyr` `_fl_lock_acquire` (162) and `lib/poison.cyr` `_poison_lock_acquire` (164): with neither architecture
   named, two threads both take the lock.
2. `lib/alloc.cyr` `alloc_reset`: nothing tells a module that keeps an `alloc()` pointer in a global. The dynlib handles, the
   native TLS key cache and system roots and the process-tree buffers have an issue each; system 1 names more. Make the
   class visible: a reset count on every target (agnos and cx have one), or a gate over such globals.
3. `lib/mmap.cyr`: `cyr_mprotect` answers 0 on agnos, where it does nothing, so a caller believes in a guard it does not
   have. No test enters `mmap_file_ro` or `mmap_file_rw`.
4. `lib/freelist.cyr` `fl_alloc`: `size` plus its header wraps near 2^63. It answers 0 today (probed); pin that with a row.
5. The five `alloc` files each carry `alloc`, `alloc_reset` and the arena hooks. S2's first merge, once S1 has a row per
   target for a refused chunk.

## strings

<!-- inventory: strings -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `float_text` | 825 | 32 | 32/32 | - | - | - | - | - | 4 | - | - | - | - |
| `fmt` | 583 | 14 | 9/14 | 9 | 7 | 24 | 15 | - | 42 | - | 6 | - | 9 |
| `regex` | 1278 | 14 | 13/14 | - | - | - | - | - | 13 | - | 6 | - | 5 + peer |
| `str` | 1065 | 76 | 64/76 | 14 | 6 | 42 | 28 | - | 162 | str_coerce | 24 | - | 14 + peer |
| `string` | 801 | 17 | 17/17 | 46 | 11 | 47 | 47 | - | 368 | string, string_memmove | 35 | 0/5 | 7 |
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

1. `lib/regex.cyr` `_re_run` and `_re_quantify_braces` have no fuzz harness. The pattern is the caller's, the
   text usually is not.
2. `lib/unicode/normalize.cyr`, `utf8.cyr` and `casefold.cyr` read a peer's text with no harness.
3. `lib/str.cyr` `str_json_unescape`: a parser of outside text with no harness.
4. `str_to_int` skips every byte that is not a digit (`1a2` is 12), `str_to_hex` counts one as 0, and neither reports
   overflow (read). What they should answer is the user's call.
5. `lib/fmt.cyr` drops the result of every write: a full disk or a closed pipe loses output without a word. No test enters
   `fmt_printf`, `fmt_hex`, `fmt_byte`, `fmt_bool` or `efmt_int`.

## time

<!-- inventory: time -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `chrono` | 1028 | 50 | 48/50 | 14 | 6 | - | 4 | - | 77 | - | 2 | 0/1 | 8 + peer |
| `chrono_tz` | 1047 | 12 | 12/12 | - | - | - | - | - | 2 | chrono_tz | - | - | 4 + file, env |
<!-- /inventory -->

1. `lib/chrono.cyr` `clock_epoch_secs` (54) and `clock_epoch_ns` (89): `clock_gettime`'s result is dropped and the time is
   read from an unset buffer (read). The native TLS had the same fault in its own copy, `_tn_clock_unix`, until 6.7.22.
2. `dt_strptime` and `rfc3339_parse` have no fuzz harness; only `chrono_tz` has one.
3. `dt_from_epoch_secs`, `dur_days` and the rest multiply without a check. Reproduced: `dur_days(200000000000000)` is a
   negative duration.

## collections

<!-- inventory: collections -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `hashmap` | 938 | 33 | 29/33 | - | 4 | - | 3 | - | 16 | hashmap | 5 | - | - |
| `hashmap_fast` | 520 | 12 | 12/12 | - | - | - | - | - | 4 | - | 5 | 0/1 | - |
| `hashseed` | 130 | 1 | 1/1 | 2 | - | - | - | - | 2 | - | - | - | - |
| `heap` | 585 | 21 | 21/21 | - | - | - | - | - | 2 | heap | - | - | 4 |
| `result` | 142 | 8 | 7/8 | 3 | 7 | - | - | - | 79 | - | 5 | - | - |
| `slice` | 331 | 21 | 15/21 | 5 | 3 | - | - | - | 24 | - | - | - | 3 |
| `sort` | 365 | 5 | 5/5 | - | - | - | - | - | 2 | sort_stable | - | - | 3 |
| `tagged` | 165 | 8 | 7/8 | - | - | - | - | - | 5 | - | 2 | - | - |
| `trait` | 186 | 14 | 9/14 | - | - | - | - | - | 1 | - | - | - | 1 |
| `vec` * | 538 | 23 | 23/23 | 14 | 6 | 39 | 47 | 39 | 116 | vec | 9 | - | 6 |
<!-- /inventory -->

1. `lib/hashmap.cyr`, `lib/hashmap_fast.cyr`: keys are often a peer's, and both maps seed every hash through
   `lib/hashseed.cyr`: from the OS's random bytes or, when `sys_getrandom` is refused, from a nanosecond time mix.
   `tests/tcyr/crossos/hashseed_os_rng_source.tcyr` pins both sources. Keep that when S2 or S3 touches a map.
2. `lib/slice.cyr`: `slice_set` takes any length. No test enters the `slice_unchecked_get_*` fns or `sys_read_slice`.
3. `lib/vec.cyr` `vec_reserve_a` grows to exactly what was asked, so a reserve before each push copies the vec every time
   (read). For S3.
4. `lib/trait.cyr`: no test enters 5 of its 14 fns, and nothing outside the tests calls the module.

## math

<!-- inventory: math -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `cpuid` | 124 | - | - | 2 | - | - | - | - | 3 | - | - | 0/2 | - |
| `math` | 2242 | 61 | 61/61 | - | 1 | - | - | - | 11 | f64_fmod | 5 | 0/1 | 3 + peer |
| `overflow` | 118 | - | - | - | - | - | - | - | 7 | - | - | - | - |
| `simd` | 1032 | 209 | 186/209 | - | - | - | - | - | 43 | - | - | 0/5 | - |
<!-- /inventory -->

1. `lib/math.cyr` `_f64_parse_n` (2051): the number parser. Check the exponent's digits and the length it is given.
2. `_f64_trig_rem_big` (507) and `_f64_fma_soft` (1058): the soft paths a new architecture lands on. Run their tests there
   first.
3. `lib/simd.cyr`: no test enters 23 of its public fns, among them `f64v2_dot` and `i16v8_mul`. The aarch64 value forms
   have an open issue.
4. `lib/cpuid.cyr`: the two probes answer 0 off x86, which means "absent". That is right, and the comment above each
   says so.

## testing

<!-- inventory: testing -->
| module | lines | fns | entered | lib | folds | cbt | programs | src | tests | fuzz | bench | ladders | lengths |
|---|--:|--:|--:|--:|--:|--:|--:|--:|--:|---|--:|--:|---|
| `assert` | 286 | 16 | 15/16 | - | - | - | 3 | - | 965 | - | - | - | 1 |
| `bench` | 1161 | 29 | 28/29 | - | - | - | - | - | 4 | - | - | - | 5 |
| `regression` | 1837 | 31 | 24/31 | - | - | - | 7 | - | 10 | - | - | 0/1 | 10 + child, env |
| `regression_agnos` | 498 | 21 | - | - | - | - | 7 | - | 9 | - | - | - | 8 + child |
| `test` | 65 | 1 | 1/1 | - | - | - | - | - | 3 | - | - | - | - |
<!-- /inventory -->

1. `lib/regression.cyr` `_regression_sigpipe_hold` (931): with no arm `rc` stays -1 and SIGPIPE is not held, so a child that
   closes early kills the test.
2. `regression_pipe_to_bin_capture` (1003): a source it cannot read becomes an empty stdin, and one over 1 MiB is cut.
   Reproduced: with `wc` as the program both answer 0, for 0 bytes and for 1,048,576 of 1,048,676. A gate that pipes a
   source to a compiler this way can pass on nothing.
3. No test enters seven of its fns, `regression_check` among them.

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
| `lib/chrono.cyr:269` | `_chrono_init_mdays` | x86 | aarch64's arm | `_chrono_mdays = t;    # publish only once the table is compl` |
| `lib/cpuid.cyr:23` | `_simd_cpuid_probe` | x86 | nothing, and says why | `return 0;` |
| `lib/cpuid.cyr:58` | `_simd_xcr0_probe` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:580` | `_dynlib_tls_own` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:596` | - | x86 | nothing, and says why | `fn _dynlib_tls_reloc(h, rtype, rsym, addend, slot): i64 {` |
| `lib/dynlib.cyr:641` | `_dynlib_tls_reloc` | x86 | nothing, and says why | `return 0;` |
| `lib/dynlib.cyr:932` | `dynlib_open` | x86 | aarch64's arm | `var existing = _dynlib_find_loaded(path);` |
| `lib/dynlib.cyr:1228` | `dynlib_bootstrap_tls` | x86 | aarch64's arm | `var block = _dynlib_map(_DYNLIB_TLS_BLOCK);` |
| `lib/dynlib.cyr:1263` | `dynlib_bootstrap_tls` | x86 | nothing, and says why | `}` |
| `lib/dynlib.cyr:1282` | `dynlib_bootstrap_tls` | x86 | aarch64's arm | `}` |
| `lib/fdlopen.cyr:228` | `dl_setjmp` | x86, aarch64, another | nothing: the fn answers at its other ladder | `}` |
| `lib/fdlopen.cyr:303` | `dl_setjmp` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/fdlopen.cyr:322` | `dl_longjmp` | x86, aarch64, another | nothing: the fn answers at its other ladder | `}` |
| `lib/fdlopen.cyr:386` | `dl_longjmp` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/fdlopen.cyr:526` | `fdlopen_helper_available` | x86 | aarch64's arm | `if (_fdlopen_must_trust() == 1) { return _fdlopen_verify_tru` |
| `lib/fdlopen.cyr:589` | `_fdlopen_mmap_elf_v` | x86 | aarch64's arm | `var oflags = 0;                    # O_RDONLY` |
| `lib/fdlopen.cyr:871` | `_fdlopen_enter_ldso` | x86 | nothing, and says why | `return 0;  # unreachable` |
| `lib/fdlopen.cyr:957` | `fdlopen_init` | x86 | nothing, and says why | `store64(state + FDL_STATUS, 0 - 6);` |
| `lib/fdlopen.cyr:996` | `fdlopen_init_full` | x86 | nothing, and says why | `store64(state + FDL_STATUS, 0 - 6);` |
| `lib/fdlopen.cyr:1036` | `_fdlopen_verify_trusted` | x86 | aarch64's arm | `var st[144];` |
| `lib/fdlopen.cyr:1071` | `fdlopen_init_trusted` | x86 | nothing, and says why | `if (state != 0) { store64(state + FDL_STATUS, 0 - 6); }` |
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
| `lib/math.cyr:1180` | `f64_fma` | x86, aarch64 | its own arm | `if (f64_is_nan(r) == 1) { return _F64M_DNAN; }` |
| `lib/poison.cyr:171` | `_poison_lock_release` | x86 | aarch64's arm | `atomic_store(&_poison_lock, 0);` |
| `lib/regression.cyr:1029` | `_regression_sigpipe_hold` | x86, aarch64, another | an error that names the fn | `if (rc != 0) { return 0; }` |
| `lib/simd.cyr:53` | - | x86 | no arm has code | `fn f64v2_splat(x_bits): f64v2 {` |
| `lib/simd.cyr:152` | - | x86 | no arm has code | `fn f64v4_splat(x_bits): f64v4 {` |
| `lib/simd.cyr:282` | - | x86 | no arm has code | `fn f32v4_splat(x_bits): f32v4 {` |
| `lib/simd.cyr:516` | - | x86 | no arm has code | `fn i32v4_splat(x): i32v4 {` |
| `lib/simd.cyr:566` | - | x86 | no arm has code | `fn i64v2_splat(x): i64v2 {` |
| `lib/string.cyr:61` | `streq` | x86, aarch64, another | aarch64's arm | `}` |
| `lib/string.cyr:139` | `memeq` | x86, aarch64, another | aarch64's arm | `}` |
| `lib/string.cyr:352` | `memcpy` | x86 | aarch64's arm | `if ((dst & 7) != 0) {` |
| `lib/string.cyr:411` | `memmove` | x86 | aarch64's arm | `if (((dst + n) & 7) != 0) {` |
| `lib/string.cyr:455` | `memmove` | x86 | aarch64's arm | `if ((dst & 7) != 0) {` |
| `lib/sync.cyr:147` | `mutex_lock` | x86 | aarch64's arm | `return 0;` |
| `lib/sync.cyr:159` | `mutex_trylock` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:171` | `mutex_timedlock` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:214` | `_mutex_wait` | x86 | aarch64's arm | `return 1;` |
| `lib/sync.cyr:222` | `mutex_unlock` | x86 | aarch64's arm | `if (atomic_cas(m, 1, 0) == 1) { return 0; }` |
| `lib/syscalls.cyr:44` | - | x86, aarch64, another | an error that names the fn | `fn sys_clock_monotonic_ns(): i64 {` |
| `lib/syscalls.cyr:235` | `signal_ignore` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/syscalls.cyr:299` | `signal_default` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/thread.cyr:214` | `_thread_spawn` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread.cyr:353` | `_thread_spawn_detached` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread_local.cyr:164` | - | x86 | nothing, and says why | `var _tlocal_foreign = 0;    # set by thread_local_use_foreig` |
| `lib/thread_local.cyr:593` | `_tlocal_install` | x86 | nothing: the fn answers at its other ladder | `}` |
| `lib/thread_local.cyr:597` | `_tlocal_install` | x86, aarch64, another | an error that names the fn | `}` |
| `lib/thread_local.cyr:670` | `thread_local_get` | x86, aarch64, another | an error that names the fn | `return ret;` |
| `lib/thread_local.cyr:725` | `thread_local_set` | x86, aarch64, another | an error that names the fn | `return 0;` |
| `lib/tls.cyr:239` | `_tls_libssl_thread_ok` | x86 | nothing, and says why | `return true;` |
| `lib/tls.cyr:502` | `_tls_init_resolve` | x86 | aarch64's arm | `_tls_ok = 1;` |
| `lib/tls.cyr:927` | `_tls_resolve_introspect_syms` | x86 | aarch64's arm | `_tls_introspect_resolved = 1;` |
| `lib/tls.cyr:1767` | `_tls_ssl_sock_timed_out` | x86 | nothing, and says why | `return 0;` |
| `lib/tls.cyr:1839` | `_tls_sigpipe_hold` | x86 | nothing, and says why | `return 0;` |
| `lib/tls.cyr:1863` | `_tls_sigpipe_release` | x86 | nothing, and says why | `return 0;` |
| `lib/tls_native_hs13.cyr:1507` | `_tn_pk_find` | x86 | aarch64's arm | `while (e != 0) {` |
| `lib/tls_native_hs13.cyr:1616` | `_tn_pk_new` | x86 | aarch64's arm | `atomic_store(&_tn_pk_head, e);` |
| `lib/tls_native_hs13.cyr:1629` | `_tn_pk_add` | x86 | aarch64's arm | `atomic_store(&_tn_pk_claim, 0);` |
<!-- /inventory -->

6.8.1's sweep left no ladder that a third architecture falls through. Before it, 63 of 77 were: with exit code 0 the locks
of `alloc`, `freelist` and `poison` were empty, `atomic_cas` answered 0 for ever, `atomic_load_acquire` was a plain load,
`fncall0` to `fncall8` called nothing, and `dynlib_open` ran x86-64's loader. "A third" is one no ladder names, so an arm
for riscv64 answers riscv64 alone, and the port after it is told as this one was.

| The fourth column | What it means | Where |
|---|---|---|
| aarch64's arm | the ladder says "not x86": a fence, an aligned load, a decline of x86-64's loader | `alloc`, `poison`, `sync`, `chrono`, `string`, `tls`, `tls_native_hs13`, `dynlib`, `fdlopen` |
| its own arm | an answer that needs no instruction of its own: `callptr`, the soft multiply-add | `fnptr`, `math` |
| an error that names the fn | `#assert 0`: the build fails until the architecture has its arm | `atomic`, `thread`, `thread_local`, `fdlopen`'s setjmp pair, `regression`, `syscalls` |
| nothing: the fn answers at its other ladder | one of the two rows above, further down | `fnptr`, `fdlopen`, `thread_local` |
| nothing, and says why | the fn, or its caller, has declined before it, and the `#else` says so | `cpuid`, `dynlib`, `fdlopen`, `thread_local`, `tls` |
| no arm has code | the `#inline` hint | `simd` |

`tests/gates/platform/arch_ladders_fail_closed.sh` keeps it so (`stdlib_inventory.cyr --gaps`), and builds and runs the
library for an architecture that does not exist. The reader also names an `#else` that holds machine code, which is some
other architecture's, and it takes an `#elif` for no answer: that directive reads a number. A plain load where an acquire
is meant is code, and no reader of ladders can call it wrong: that gate lists the fns that must refuse by name.
