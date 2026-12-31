#!/bin/sh
# cx_crossos_rows_run.sh — 6.6.12 (B12 part 2). The V1-V4 fixes of 6.6.12 hold on the cx bytecode
# target, not only natively: every row set below runs NATIVELY (x86, the oracle) and on cxvm, and
# both must give the answer the row set states.
#
# ⛔ WHY THIS GATE EXISTS. V1 (narrow slot width), V2 (nested / generic positional struct literals),
# V3 (a struct-typed field as a by-value struct argument) and V4 (a top-level struct copy-init) ALL
# reproduced wrong on cx as well as natively. The crossos corpus runs natively on the four hosts; NO
# runner executes a crossos .tcyr on cxvm, so the cx half of those fixes would otherwise ship as a
# false green — a row in tests/tcyr/crossos/ proves nothing about cx until something runs it there.
#
# ROWS (all required — their count is checked against WANT, below, so a row that silently stops running is RED)
#   R1  B01 inline rows (V1: plain / compound for steps and compound-op loads on packed u8 / i8 /
#       u16 globals and narrow locals): exit 0 AND the `cx-rows B01 ok` marker — native, then cxvm.
#       On cx this needs B06's width-correct EVSTORE_W / EFLSTORE_W as well as B01's frontend fix.
#   R2  B02 inline rows (V2: one- and two-level nested positional literals with canaries, a whole
#       struct value for a nested field, call results, the first-field chain, generic literal
#       heads): exit 0 AND `cx-rows B02 ok` — native, then cxvm.
#   R3  B03 inline rows (V3 + V4: field arguments in a fn and at top level, through a generic,
#       copy semantics; top-level copy-init in the leading block and after a statement): exit 128
#       AND `cx-rows B03 ok` — native, then cxvm. ⚠ 128, not 0, is success here: before the cxvm host-memory bug a
#       faulting cx guest could exit 0, and "0" must never read as a pass for these rows.
#   R4  tests/tcyr/crossos/narrow_slot_width.tcyr — native and cxvm each print
#       `<N> passed, 0 failed` with N derived from the source (58 today, floor 58) and exit 0.
#   R5  tests/tcyr/crossos/generic_struct_inference.tcyr — native: every assertion (164, floor 164);
#       cxvm: every assertion outside `#ifndef CYRIUS_TARGET_CX` blocks, indented ones included
#       (163, floor 163 — all but the TC row: cx emits no tail call) — the B02 LIT group, B04's
#       CF group and, since 6.7.8, the 16 B pair-return rows and the SC rows (T inferred through a
#       generic struct parameter) run there.
#   R6  tests/tcyr/crossos/struct_field_value_copy.tcyr — native and cxvm in full (111, floor 111; 6.7.11 +15:
#       a top-level copy-init from a field reached through a pointer — `P.v`, `(P.v)`, `gp().v`, `VV.p.v`,
#       24 and 12 B — in the leading block and after a statement: through 6.7.10 a cxvm guest fault).
#       Until 6.7.8 cx refused it (`mkpt`/`twice` return a 16 B Pt, "cx: int-class 16B struct
#       pair-return ABI not supported") and the row pinned that refusal by name; cx now has the
#       r0:r4 struct pair, so the file must compile and pass in full there.
#   R8  (6.7.8) every crossos file the cx 16 B pair refusal kept from compiling for cx and no other
#       gate runs on cxvm — native and cxvm each print `<N> passed, 0 failed`, N derived from the
#       source (floors: today's counts). The files whose `#ifndef CYRIUS_TARGET_CX` pair fences
#       6.7.8 lifted run on cx in their own gates (default_named_args_checked.sh A5 / AC5,
#       struct_value_codegen.sh A6, global_struct_store_width.sh, defer_every_return_path.sh,
#       struct_pair_multi_value_crossing.sh) and R5 here.
#   R7  tests/tcyr/crossos/tuple_values.tcyr (6.7.7, B4: tuples as values) — native and cxvm each
#       print `<N> passed, 0 failed` with N derived from the source (65 at T3, 111 at T4, 168 at T5, 191 at T6: floor 191)
#       and exit 0.
#   R9  (6.7.8, dyn D5 / D6) tests/tcyr/crossos/dyn_objects.tcyr — forming a checked `dyn` (every FORM
#       source, the declared scalars, the defaults, every destination, the records, the #inline
#       replay; dispatched by hand through the vtable) and (D6) calling through one (every receiver,
#       argument and result shape, the callee read before the arguments, copies, closures, defer /
#       secret, recursion, #regalloc, top level): native and cxvm each print `<N> passed, 0 failed`,
#       N derived from the source (37 at D5, 78 at D6, 81 at the review's §pairs: floor 81) — the whole
#       file, no cx fence.
#   R10 (6.7.9) `var t, v = fncallN(..)` — x86_64 / aarch64 / PE compiled it and cx alone refused it
#       ("binds 2 names, but 'fncall1' returns 1 value"): lib/fnptr.cyr's cx arms read
#       `result = callptr(..); return result;`, a body `_prescan_ret_single` proves one-valued, while
#       every other target's body is an `asm` block. (a) the filed repro verbatim: native and cxvm
#       exit 83; (b) fncall0..8 each destructured (every arm), plus `fncall2(&fncall1, ..)` and
#       `callptr(&fncall8, ..)`, which run lib/fnptr.cyr's BODY and must carry the pair: exit 0 AND
#       the `cx-rows fncall ok` marker.
#   R11 (6.7.9) tests/tcyr/crossos/method_pair_result.tcyr (6.6.16, C4) — it destructures
#       `fncall1(g, d)`, so it had never compiled for cx: native and cxvm each print `<N> passed,
#       0 failed`, N derived from the source (31, floor 31), the whole file.
#   R12 (6.7.9) tests/tcyr/crossos/const_fold_int_min_div.tcyr (6.6.20, RPD-06) — cx replayed a
#       constant-folded global's initializer at run time, so `var Q = INT_MIN / -1;` (folded to
#       INT_MIN since 6.6.20) ran cxvm's idiv and died SIGFPE (136): native and cxvm each print
#       `<N> passed, 0 failed`, N derived from the source (13, floor 13), the whole file (the
#       critical lane's hand-off; its own rows are cx_forward_read_constant_global.sh G-J).
#   R13 (6.7.10, B7-1) tests/tcyr/crossos/small_struct_handle_line.tcyr — the handle line: a struct
#       local of 8 B or less initialised from a non-struct-value is a handle, every initialiser,
#       consumer and size 1..8 B against its 16 B twin: native and cxvm each print `<N> passed,
#       0 failed`, N derived from the source (220, floor 220), the whole file (its own gate,
#       small_struct_handle_line.sh, runs it on x86 / RELEASE / DCE / aarch64 / cx / PE too).
#   R14 (6.7.10, B7-1g) tests/tcyr/crossos/small_struct_global_handle_line.tcyr — the handle line for
#       globals: a struct global of 8 B or less initialised from a non-struct-value is a handle,
#       every initialiser (the declaration zone and after the first statement), consumer (in a fn and
#       at top level) and size 1..8 B against its 16 B twin: native and cxvm each print `<N> passed,
#       0 failed`, N derived from the source (243, floor 243), the whole file (its own gate rows,
#       small_struct_handle_line.sh R2, run it on x86 / RELEASE / DCE / aarch64 / cx / PE too).
#   R15 (6.7.10, B7-1b) tests/tcyr/crossos/small_struct_pointer_arg.tcyr — a typed pointer or `&s` into a
#       by-value struct parameter of 8 B or less passes the struct it points at, every form, consumer
#       and size 1..8 B against its 16 B twin: native and cxvm each print `<N> passed, 0 failed`, N
#       derived from the source (69, floor 69), the whole file (its own gate rows,
#       small_struct_handle_line.sh R3, run it on x86 / RELEASE / DCE / aarch64 / cx / PE too).
#   R16 (6.7.10, B7-1c) tests/tcyr/crossos/small_struct_pointer_copy.tcyr — struct copies are
#       size-independent: `l = p` / `G = p` (`p: *S`) copy the struct p points at and `q = r` through
#       `q: *S` copies into the pointee at every size, every shape and size 1..8 B against its 16 B
#       twin: native and cxvm each print `<N> passed, 0 failed`, N derived from the source (67, floor
#       67), the whole file (its own gate rows, small_struct_handle_line.sh R5, run it on x86 / RELEASE /
#       DCE / aarch64 / cx / PE too).
#   R17 (6.7.10, B7-2) tests/tcyr/crossos/narrow_unsigned_f32_fields.tcyr — u8 / u16 / u32 / f32 struct
#       fields are their widths (packed, zero-extended): sizeof / offsets, wrap, unaligned `*T` access,
#       f32, literals, the by-value class sweep at every size 1..17 and 20: native and cxvm each print
#       `<N> passed, 0 failed`, N derived from the source (199, floor 199), the whole file (its own
#       gate, narrow_fields_checked.sh A, runs it on x86 / RELEASE / DCE / aarch64 / cx / PE too).
#   R18 (6.7.10) the sakshi fold on cx (sakshi 2.5.9's CYRIUS_TARGET_CX arm — before it every program
#       that included lib/sakshi.cyr stopped on cx with 10 "undefined variable '_SK_SYS_*'" errors): a
#       log line, a span and, on cx only, sakshi_output_udp's refusal (-1) — native and cxvm each exit 0
#       with the `cx-rows sakshi ok` marker, and each leg's stderr carries the `[INFO] cx-sakshi log
#       line` the program logged (4 rows).
#   R19 (6.7.12, D12) tests/tcyr/crossos/yukti_statfs_and_stdlib_constants.tcyr — ~900 KB of cx
#       bytecode, which stopped at "codebuf overflow" against the old 512 KiB region (and needs more
#       than cxvm's old 1 MB code / guest caps): native and cxvm each print `<N> passed, 0 failed`, N
#       derived per target from the source's #ifdef arms (n_tgt: 9 on x86_64 Linux, 2 on cx — statfs
#       fails cleanly there, the file's cx arm).
#   R20 (6.7.12) a generated program past the 4 MiB cx code region: cycc_cx exits 1 with no .cyx and
#       the refusal names the limit (4194304 B), the bytes emitted and the fn that reached it.
#   R21 (6.7.12) a generated ~4.1 MB .cyx under the cap: native and cxvm each exit 241, and the .cyx
#       must stay over 3 MiB (3 rows) — the region, cxvm's code cap and its guest memory all hold it.
#   R22-R24 (6.7.15; issues/archived/2026-10-16-cx-crossos-mkdir-symlink-rows-fail-and-no-gate-runs-them.md)
#       tests/tcyr/crossos/pe_open_failure_errno.tcyr, open_flags_per_target.tcyr and
#       atomic_write_temp_exclusive.tcyr — native and cxvm each print `<N> passed, 0 failed`, N
#       derived per target from the source's #ifdef arms (n_tgt; floors 10 / 44 / 22 on each leg),
#       each leg run from its own empty directory. On cx their xmkdir / xsymlink / is_symlink /
#       file_write_atomic fixtures reached cxvm's -38 (6.7.14's D55; the host's -EFAULT before it):
#       8 passed, 2 failed / 25 passed, 19 failed / 6 passed, 16 failed. cxvm translates the paths of
#       mkdir / rmdir / unlink / rename / symlink / readlink / stat since 6.7.15. Since 6.7.16 the cx
#       build's fixtures are cwd-relative, as PE's (a Windows host's cxvm has no /tmp), and an
#       is_symlink row that meets a host with no readlink route is named as not run (6.7.16's D28 —
#       never here: this host routes it); the counts are unchanged.
#   R25 (6.7.15, the same issue) the filed `file_write_atomic("wa_target.txt", "hello", 5)`, native and
#       on cxvm, each from its own empty directory: it prints 0 and exits 0, wa_target.txt holds
#       "hello", and no `.cyrtmp.` name is left (cx printed -38 and left wa_target.txt.cyrtmp.<pid>.1).
#   R26 (6.7.16; issues/archived/2026-10-18-cx-audit-walk-fifo-getdents-mknodat-refused.md)
#       tests/tcyr/crossos/audit_walk_fifo.tcyr — native and cxvm each print `<N> passed, 0 failed`, N
#       derived per target (n_tgt; floor 8 on each leg), each leg from its own empty directory. On cx
#       its directory walk needs getdents64, its FIFO mknodat, its forked walk wait4 and sleep_ms (a
#       no-op on cx until 6.7.16, so the 5 s window was ~0): all four answered -38, `2 passed, 6
#       failed` on every host's cxvm.
#   R27 (6.7.16; issues/archived/2026-10-18-impl-above-its-struct-untyped-self-unresolved.md)
#       tests/tcyr/crossos/impl_self_typed.tcyr — an untyped `self` is a `*T`, an impl written ABOVE its struct
#       included (`Lo_raw(lo)` / `Lo_set(lo, ..)` / `Lt_first(lt)` pass &lo / &lt): native and cxvm each print
#       `<N> passed, 0 failed`, N derived from the source (21, floor 21), the whole file. Before the fix the impl
#       above its struct was refused natively and, built, failed on cxvm "guest address out of range: 5"; the
#       crossos leg runs the file natively on the four hosts, and nothing ran it on cx.
#   R28 (6.7.19; issues/archived/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.md)
#       tests/tcyr/crossos/getenv_survives_alloc_reset.tcyr — getenv and env_block answer the first
#       call's value after alloc_reset() and after a request body planted where the heap restarts:
#       native and cxvm each print `<N> passed, 0 failed`, N derived per target (n_tgt; floors 11
#       native, 8 cx — the copy rows and the same-block row are not cx's). cx keeps the block on the
#       heap (it has no mapping) and _env_load reads it again after a reset: lib/alloc_cx.cyr's
#       `_cx_heap_resets`, which no other gate reads. Before the fix cx answered (unset), then the
#       planted body, as natively.
#   R29 (6.7.19; the same class, lib/regex.cyr) tests/tcyr/crossos/regex_survives_alloc_reset.tcyr —
#       a search after alloc_reset() and a plant where the heap restarts gives the right offset and
#       changes no planted word (6.7.18: 92 / 99 words on both legs, R2 / R3). 6.7.19's fix kept a
#       memo that cx took again after a reset; since 6.7.22 the matcher's buffers are in the
#       compiled program and a match takes no memory (R0). native and cxvm each print `<N> passed,
#       0 failed`, N derived from the source (17, floor 17).
#   R30 (6.7.19; issues/archived/2026-12-08-native-tls-io-and-nb-connect-fail-on-eintr.md's rows)
#       tests/tcyr/crossos/net_connect_nb_eintr.tcyr on cxvm — cx raises no signals and cxvm serves
#       no socket-address call (bind / getsockname answer -38), so the file compiles none of its
#       signal or loopback rows for cx and its premise rows assert both: cxvm prints `<N> passed,
#       0 failed`, N derived per target (n_tgt CX; floor 2). Before the fix the rows compiled for
#       cx and cxvm gave 1 passed, 3 failed. The cx leg only: the native rows fork, signal and
#       wait on the clock, and io_eintr_retried.sh runs them on x86 and aarch64.
#   R31 (6.7.19, a5 — an agent default taken at integration; no issue file)
#       tests/tcyr/crossos/simd_iv_dp8_exact.tcyr — iv_dp8 is the exact u8 · i8 → i32 dot, its i32
#       sum wrapping past ±2^31 on cx as on x86 and aarch64: native and cxvm each print `<N> passed,
#       0 failed`, N derived from the source (23, floor 23), the whole file. Until 6.7.19 cx
#       returned the whole i64 sum (70000 × 255 × -128 gave -2284800000, not 2010167296).
#   R32 (6.7.19's a8; lib/args.cyr's cx arm) tests/tcyr/crossos/args_survive_alloc_reset.tcyr — a cx
#       guest's arguments are the same before and after alloc_reset() and a plant (C1); natively A1-A3.
#       native and cxvm each print `<N> passed, 0 failed`, N derived per target (n_tgt; floors 8 native,
#       8 cx). Before the fix cycc_cx refused the file (args_init / argc / argv undefined: no arm named
#       cx), so nothing could run it there. 6.8.2: three rows more, the .cyx run by its path with
#       arguments: C1 again, and the test's own copy (A2, A3) — `first-arg second` exits 0, one argument 3.
#   R33 (6.7.19's a8, the filed repro) tests/tcyr/crossos/exec_cmd_forwards_environment.tcyr — it
#       compiles for cx (it was refused: argv / args_init undefined) and its one cx row, argv(argc()) == 0,
#       passes (E1-E3 re-run the program by its argv(0) through execve, which cxvm does not serve);
#       natively E1-E3. N derived per target (floors 3 native, 1 cx).
#   R34 (6.7.19) tests/tcyr/crossos/lazy_state_outlives_alloc_scope.tcyr — getenv's environment block,
#       first set up inside an alloc_push scope, is taken from the GLOBAL heap on cx (`_alloc_unscoped`),
#       so the scope's reset_via() and a plant over the arena leave it intact; a first regex search
#       inside a scope takes nothing from it (6.7.22: it has no memo to set up). native and cxvm each
#       print `<N> passed, 0 failed` (floors 16, 16). Before the fix cxvm gave 11 passed, 2 failed
#       (getenv answered 0; the search changed 92 planted words).
#   R35 (6.7.20; issues/archived/2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md, the niyama 1.2.2
#       refold) tests/tcyr/crossos/niyama_survives_alloc_reset.tcyr — each niyama engine (BRE, re2, pcre,
#       fuzzy, vim) on a fresh heap, a search after alloc_reset() and a 4 MiB plant where the heap restarts
#       gives its answer and changes no planted byte: native and cxvm each print `<N> passed, 0 failed`, N
#       derived per target (n_tgt; floors 38 native, 30 cx — yantra's registry rows are not cx's: cx
#       refuses its sigil by name). cx keeps niyama's memos on the heap (`_ny_keep` = `_alloc_unscoped`)
#       and takes them again after a reset (`_cx_heap_resets`), the only leg that runs that arm. Before
#       the refold (niyama 1.2.1) both legs changed 600 / 681 / 1000 / 890 / 126 / 672 planted bytes.
#   R36 (6.7.20; proposals/archived/2026-11-06-path-which.md, its B3) tests/tcyr/crossos/path_which_rules.tcyr —
#       lib/process.cyr's path_which / path_which_in, whose hit is stat + access(X_OK): cxvm serves
#       access (21) now (it answered -38, so every hit missed on cx). native and cxvm each print `<N>
#       passed, 0 failed`, N derived per target (n_tgt; floors 45 native, 41 cx — the self-copy and
#       exec_vec rows need argv(0) and execve, which cx has not).
#   R37 (6.7.21; the sankoch 2.10.2 refold) tests/tcyr/crossos/sankoch_reset_guard_past_the_reserve.tcyr —
#       the folded sankoch's alloc_reset() guard. Natively A - D: the canary armed past the region
#       alloc_reset() rewinds, no false reset, an unseen reset safe, a seen one re-armed inside the
#       region. cx's one region is zeroed whole by alloc_reset() and cannot be filled past, so D alone
#       runs there: the reset is seen through the canary's magic, the canary is re-armed inside the
#       region, and a caller's buffer over everything sankoch held survives a zlib round-trip. native
#       and cxvm each print `<N> passed, 0 failed`, N derived per target (n_tgt; floors 35 native, 13
#       cx).
#   R38 (6.7.22; issues/archived/2026-11-04-bote-regex-search-quadratic-global-state-heap-per-start.md)
#       tests/tcyr/crossos/regex_one_pass.tcyr — a search is one pass that keeps no heap, the instruction
#       cap counts the whole program, and the golden patterns answer as 6.7.21's engine did: native and
#       cxvm each print `<N> passed, 0 failed`, N derived per target (n_tgt; floors 145 native, 79 cx —
#       cx runs half of the golden patterns, for time).
#   R39 (6.7.22; the same filing) tests/tcyr/crossos/regex_shared_program.tcyr — two workers with a program
#       each, then two sharing one through regex_search_a / regex_match_a, give every answer and change no
#       byte of the shared program; the _a calls' groups, refusals and given-back scratch. cx has no
#       threads: its workers run in turn. Floors 33 native, 33 cx.
#   R40 (6.7.22; the same filing) tests/tcyr/text/regex_codepoints.tcyr — REGEX_UNICODE matches code
#       points and byte mode is unchanged. Floors 50 native, 50 cx.
#   R41 (6.7.22) tests/tcyr/crossos/fmt_i64_min.tcyr — fmt_int_buf's two digits a divide: i64::MIN, every
#       length edge and every two-digit tail, in both signs. Floors 19 native, 19 cx.
#   R42-R44 (6.7.22; proposals/archived/2026-11-09-integer-vector-bitwise-shift-and-byte-shuffle.md)
#       tests/tcyr/crossos/simd_iv_bitwise_shift.tcyr, simd_iv_tbl8.tcyr and simd_int_wrappers.tcyr —
#       iv_and / iv_or / iv_xor / iv_shr / iv_shl / iv_tbl8 and their wrappers: a computed count wraps at
#       the lane width and the byte table is read once, before the first store, on cx as natively.
#       native and cxvm each print `<N> passed, 0 failed`, N derived from the source (floors 23, 15, 27).
#   R45-R48 (6.7.22, the user's D1; proposals/archived/2026-12-02-inline-fixed-array-struct-fields.md) inline array
#       fields `w: T[N]`: tests/tcyr/crossos/array_struct_fields.tcyr (layout, every element type, base and
#       context; floor 41), array_struct_field_copies.tcyr (33), array_struct_field_literals.tcyr (31) and
#       struct_literal_zero_size_field.tcyr (32) — the same floors on each leg. cx addresses and loads an
#       element with its own opcodes, and the first file's 17 MB record was more than a guest's heap: it
#       exited 1 there with no row printed, which no other gate would have said.
#   R49 (6.7.22, the same proposal) tests/tcyr/crossos/derive_array_fields.tcyr — `#derive` on an array field: the
#       indexed accessors and the JSON codecs' `_cy_arr_*` helpers. Floors 55 native, 55 cx.
#   R50, R51 (6.7.22, the same proposal) array_struct_elements.tcyr and derive_array_struct_fields.tcyr in
#       tests/tcyr/crossos/ — an array of structs: its storage, copies and literals; its codecs, which call the
#       element's by address. Floors 30 and 15 on each leg.
#   R52 (6.7.22's a16, an agent default) the filed clock repro, verbatim: ids 1, 2, 3 and 99 through raw
#       syscall(228). Native and cxvm each print `99 -> -22, -7 s` (refused, the buffer untouched) and at
#       most 5 s of CPU time for 2 and 3, where cxvm answered 0 and the host's uptime for all of them.
#   R53 (6.7.22's a16) tests/tcyr/crossos/sys_clock_monotonic.tcyr — the CPU-time clocks count CPU time (a
#       200 ms sleep adds nothing, a busy loop does) and an id with no clock is -22, the timespec
#       untouched: native and cxvm each print `<N> passed, 0 failed`, N derived per target (n_tgt; floors
#       21 native, 21 cx). On this host no row may be named as not run: the count would fall short.
#   R54 (6.7.22's a12) tests/tcyr/crossos/atomic_write_flush_answer.tcyr — file_write_atomic keeps the
#       old file when its flush fails and writes when it is refused; cx reads Linux's errnos on every
#       host. Floors 29 native (its kernel-answered flushes included), 14 cx.
#   R55 (6.7.22) tests/tcyr/crossos/regex_group_numbers.tcyr — a repeated group keeps its number: 268 on each leg.
#   R56 (6.7.22) tests/tcyr/crossos/struct_literal_named_zero_size_field.tcyr — a named literal may leave out a
#       field of no size. Floors 20 native, 20 cx.
#   R60 (6.7.23) tests/tcyr/crossos/f64_fma.tcyr — a·b + c rounded once, by the integer path on cx: 116 on each leg.
#   R61 (6.7.23) tests/tcyr/crossos/fmt_float_exact_digits.tcyr — fmt_float_buf prints the exact value's digits,
#       half to even: 126 on each leg. Its mutants are tests/data/mutants/fmt_float.txt.
#   R62 (6.7.23) tests/tcyr/crossos/derive_tagged_variants.tcyr — an inline enum's tagged JSON. Floors 95, 95.
#   R63 (6.7.23) tests/tcyr/crossos/derive_debug.tcyr — #derive(Debug)'s text. Floors 47, 47.
#   R64 - R66 (6.7.23) unicode_decode_strict (37 each), unicode_lower_full (37), unicode_properties (29); R67
#       regex_empty_iteration.tcyr (3,484 native, 2,121 cx since 6.8.3).
#   R68 (6.8.1; the sankoch 2.10.3 refold) tests/tcyr/crossos/sankoch_outlives_an_alloc_scope.tcyr — the folded
#       sankoch keeps its tables and its contexts' blocks out of a caller's alloc_push scope: 45 on each leg.
#   R69 (6.8.1) tests/tcyr/crossos/tailcall_struct_ptr_params.tcyr — 157 on each leg; a by-value callee declared BELOW its
#       caller under a `#naked` cost a tail call on cx alone, whose `#naked` fn copies as any other does.
#   R70 - R74 (6.8.1) five files that state what cxvm declines, on the cx leg alone: async_timeout_result (2),
#       exec_child_signal_state (2), fork_refused_stays_negative (1), net_connect_nb_so_error (3), process_exec_str (2).
#   R75, R76 (6.8.3) two more, on the cx leg alone: net_resolver_helpers (162: every row but those that need a signal or
#       a socket address) and http_get_deadlines (2: the defaults). The first ended cxvm with SIGALRM (exit 142) while a
#       group of it sent itself a signal cx cannot catch; the second had failed 7 of its rows there since 6.7.18.
#   R77, R78 (6.8.3) lib/chrono.cyr where cx has code of its own, on the cx leg alone: chrono_out_of_range (69: `+|` and
#       `*|` are calls into lib/overflow.cyr) and clock_refused (4: the clocks read; cx's arm asks for clock 0).
#   R79 (6.8.5) tests/tcyr/crossos/f64_parse_wide_multiply.tcyr — the number parser's rounded high half, through cx's
#       own mulh64. Floors 10, 10.
#   R80, R81 (6.8.5) the same parser's digits taken eight at a time, a word loaded as it lies on cx:
#       f64_parse_eight_digits.tcyr (floors 78, 78) and f64_parse_correctly_rounded.tcyr (99 on each leg).
# mutant: cx_maybe_naked src/frontend/parse/fn/sig.cyr - "    if (_TARGET_CX == 1) { return 0; }\n    var j = ti - 1;" => "    var j = ti - 1;" -> "R69 tests/tcyr/crossos/tailcall_struct_ptr_params.tcyr cxvm"
#   Anti-vacuous: each inline file's native leg is the control (a cx green on a file that is wrong
#   everywhere is impossible), each .tcyr must match a count derived from its source (R55's, R60's, R61's, R64's - R68's and R81's are
#   written: their assertions come from a table or a loop), and each
#   inline success needs a stdout marker printed only when every row in it is right.
#
# COMPILERS. CC=${CYCC:-build/cycc} builds the native legs, and — unless CYCC_CX is set — the cx
# compiler from THIS tree's src/main_cx.cyr, and cxvm from programs/cxvm.cyr (CXVM overrides it).
# So a cx-backend mutation is picked up by running the gate from a mutated COPY of the tree (it
# derives cycc_cx from that tree's src/); a frontend mutation needs the mutant native compiler too:
#     cp the tree to $M; edit $M/src/...; build/cycc < $M/src/main.cyr > mut_cycc   (from $M)
#     CYCC=mut_cycc sh $M/tests/gates/codegen/cx_crossos_rows_run.sh
# or, against the real tree: CYCC=mut_cycc CYCC_CX=mut_cycc_cx sh tests/gates/codegen/...
# (relative CYCC / CYCC_CX / CXVM are resolved against the CALLER's directory before the cd)
# (mut_cycc_cx = build/cycc < $M/src/main_cx.cyr, built from inside $M).
#
# MUTATION LEDGER (6.6.12, measured on the merged tree, each in a scratch copy; real tree 12/12)
#   a. B06: cx EVSTORE_W / EFLSTORE_W back to `EVSTORE(S, idx)` / `EFLSTORE(S, idx)` (8-byte
#      stores); the gate run from the mutated copy with the real build/cycc -> R1 cx RED (exit 191 =
#      bits 1|2|4|8|16|32|128, B01's predicted pre-B06 cx value), R4 cx RED (24 passed, 34 failed);
#      every native leg green. The same mutant cycc_cx passed as CYCC_CX to the real tree's gate
#      -> the same two rows RED.
#   b. B02: _spi_nested's `_spi_fields(S, tidx, li, ft - 1, off);` back to the pre-6.6.12 flatten
#      (8 bytes per inner field, no recursion) -> R2 RED on both legs (the two-level literals no
#      longer compile: "expected '}', got number 4") and R6 native RED. With the two-level rows
#      dropped the one-level rows still reach runtime and exit 3 (bits 1|2, the HO literal overran
#      its canaries) natively AND on cxvm, 0 on the real tree.
#   c. B03 V3: `_fla_want = st;` deleted from _push_struct_expr_arg (parse/fn/call_agg.cyr) -> R3 RED (native
#      SIGSEGV; cxvm traps "guest address out of range: 3"), R5 RED on both legs, R6 native RED
#   d. B03 V4: `_gci_src` returns 0 first (parse/decl/struct_copy.cyr) -> R3 RED (native SIGSEGV; cxvm traps
#      "guest address out of range: 3"), R6 native RED
#   (Before the cxvm host-memory bug's cxvm bounds checks the c/d cx legs exited 63 / 64 — B03's hand-off numbers;
#   cxvm now traps the stray access, exit 1, which the row reads as RED just the same.)
#   6.7.9, R10 / R11 (a scratch copy of the tree; the real tree 44/44, 46/46 with R12):
#   e. lib/fnptr.cyr's nine cx arms back to `result = callptr(..);` -> R10a, R10b and R11 cxvm RED
#      ("binds 2 names, but 'fncall1' returns 1 value"; R10b names fncall0), 41 green.
#   f. fncall8's cx arm alone back -> R10b cxvm RED (names fncall8), 43 green; fncall0's alone ->
#      R10b cxvm RED (names fncall0), 43 green.
#   g. (R12) the critical lane's bite 18 reverted in parse/decl/ (cx keeps the deferred replay of
#      a folded global), that tree's cycc_cx passed as CYCC_CX -> R12 cxvm RED (exit 136, SIGFPE),
#      45 green.
#   h. (R18 — R13 in the refold worktree, measured there; that tree 50/50) lib/sakshi.cyr back to 2.5.8 (the
#      6.7.9 fold, no cx arm) -> R18 cxvm RED twice ("undefined variable '_SK_SYS_WRITE'" at
#      lib/sakshi.cyr:248; no log line), both native legs green, 48 green.
#   i. (6.7.11, R6; issues/archived/2026-10-12-struct-global-init-from-field-through-pointer-faults.md) the tree before it
#      (dce13af1) -> R6 RED on both legs (native SIGSEGV; cxvm "guest address out of range"); `_gci_src` without
#      its `*T` global arm (MG1), `_gci_chain` without its `*T` field hop (MG2), `_gci_call` answering 0 (MG3)
#      -> each R6 RED on both legs.
#   j. (6.7.12, R19-R21; the real tree 66/66) _CX_CODE_CAP back to 524288 (backend/cx/emit.cyr), that
#      cycc_cx as CYCC_CX -> R19 cxvm, R20 (the refusal reads "(524288 B)" at fn 'f5'), R21 cxvm and
#      R21's size row RED, 62 green.
#   k. cxvm's _CX_MEM_SIZE back to 1048576 (so its .cyx cap too), as CXVM -> R19 cxvm ("error: .cyx
#      exceeds cxvm's ... guest memory") and R21 cxvm (exit 1) RED, 64 green.
#   l. the slot-open cycc_cx and cxvm (7f57e532's main_cx.cyr / cxvm.cyr) -> R19 cxvm, R20, R21 cxvm and
#      R21's size row RED ("error: codebuf overflow" each), 62 green.
#   m. (6.7.15, R22-R25; the real tree 74/74) the cxvm before the path calls (the host-dispatch commit's
#      programs/cxvm.cyr: every path call -38) -> R22-R24 cxvm RED (8 / 25 / 6 passed) and R25 cxvm RED
#      (-38, wa_target.txt.cyrtmp.<pid>.1 left), 70 green. lib/syscalls_x86_64_linux.cyr's cx arm in
#      sys_unlink restored -> this gate stays 74/74 (no row here reads an unlink's answer, and R25's
#      write succeeds before its cleanup unlink); cx_guest_syscall_refusal.sh R7 holds that arm.
#   n. (6.7.16, R26; the real tree 76/76; each mutant cxvm passed as CXVM) the cxvm before it
#      (86dafdc49's programs/cxvm.cyr) -> R26 cxvm RED (2 passed, 6 failed), 75 green; its wait4 (61)
#      arm dropped -> RED (5 passed, 3 failed); getdents64 (217) dropped -> RED (7 passed, 1 failed);
#      mknodat (259) dropped -> RED (5 passed, 3 failed). Its poll (7) arm dropped stays GREEN here:
#      on this host the forked walks end inside the parent's un-slept WNOHANG loop. The sleep is held
#      by cx_guest_syscall_refusal.sh R9 (sleep_ms(60) takes 60 ms) and the cx_host_dispatch fixture.
#   o. (6.7.16, R27; the real tree 78/78) a scratch copy with the fix's src reverted (eafa5a40d: the end of pass 1
#      re-reads an impl met above its struct), its cycc as CYCC and its main_cx.cyr's cycc_cx as CYCC_CX -> R27 RED on
#      both legs ("no struct type in scope for 'self'" at 34:38), 76 green.
#   p. (6.7.19, R28; the real tree 80/80) lib/io.cyr and lib/alloc_cx.cyr at 9bbe2b32f (the block from alloc(),
#      no cx reset count) in a scratch copy -> R28 RED on both legs (native 6 passed, 4 failed of 10 run:
#      R4's copy exiting 5, R1, R2, R3's entry; cxvm 5 passed, 3 failed: R1, R2, R3's bytes), 78 green;
#      _env_load's cx reset check alone removed -> R28 cxvm RED (the same three), native green, 79 green.
#   q. (6.7.19, R29; the real tree 82/82) lib/regex.cyr at 9bbe2b32f (the memo from alloc(), taken once)
#      in a scratch copy -> R29 RED on both legs (14 passed, 2 failed: R2 / R3's planted words), 80
#      green. (6.7.22) lib/regex.cyr at 6.7.21 (a memo, two save arrays a run) -> R29 RED
#      on both legs (15 passed, 2 failed: R0's match and search refused), R34 RED on both (15 passed, 1
#      failed: S2's search took 960 bytes from the scope).
#   r. (6.7.19, R30; the real tree 83/83) net_connect_nb_eintr.tcyr at 5732d8515 (no cx guard, no cx
#      premise rows) in a scratch copy -> R30 cxvm RED (exit 3, 1 passed, 3 failed of the 21 the
#      source compiles for cx: SIGALRM, the loopback pair, the closed port), 82 green; the two cx
#      guards alone neutralised (the premise rows kept) -> R30 cxvm RED (3 passed, 3 failed), 82 green.
#   s. (6.7.19, R31; the real tree 85/85) the 5732d8515 cycc_cx (EMIT_IVEC_DP8 returning the i64 sum)
#      as CYCC_CX -> R31 cxvm RED (19 passed, 4 failed: the wrap rows), native green, 84 green.
#   t. (6.7.19, R32 / R33; the real tree 89/89 after the merge; measured 86/86 on the tidy lane) lib/args.cyr's CYRIUS_TARGET_CX arm removed in a scratch
#      copy -> R28, R32 and R33 cxvm RED ("cycc_cx does not compile it": argv / argc / args_init
#      undefined), 83 green; the arm's argc() answering 1 -> R32 cxvm RED (6 passed, 2 failed), 85
#      green; its argv(n) answering n + 1 -> R32 cxvm (5 passed, 3 failed) and R33 cxvm (0 passed, 1
#      failed) RED, 84 green.
#   u. (6.7.20, R35; the real tree 95/95) lib/niyama.cyr and lib/yantra.cyr at f38764d7b (niyama 1.2.1, yantra
#      1.3.0: the memos and the registry from alloc(), taken once), swapped into the lane's tree and restored ->
#      R35 RED on both legs (native 28 passed, 10 failed: six planted-byte rows, B's answer before its reset,
#      three registry rows; cxvm 23 passed, 7 failed: the six planted-byte rows and B's answer), 93 green;
#      niyama 1.2.2's `_ny_heap_resets` answering 0 on cx (the reset check alone removed) -> R35 cxvm RED (the
#      same 7), native green, 94 green.
#   v. (6.7.20, R36; the real tree 95/95) the cxvm before it (programs/cxvm.cyr at 4bac72c96: access
#      answered -38) as CXVM -> R36 cxvm RED (27 passed, 14 failed: every hit, the X_OK premise, the
#      long-entry rows whose next entry answers, the live path_which("sh")), native green, 94 green.
#   w. (6.7.21, R37; the real tree 97/97) lib/sankoch.cyr's magic checks bypassed in a scratch copy
#      (`_sankoch_arena_guard` reading the magic as always present, `_sankoch_arena_quiet`'s check
#      dropped: cx sees a reset only through the magic) -> R37 RED on both legs (native exit 139; cxvm
#      exit 1: D's re-arm and crc32 rows, then "guest address out of range"), 95 green; the
#      CYRIUS_TARGET_LINUX arm of `_sankoch_canary_stranded` removed -> R37 native RED (D's re-arm row,
#      then exit 139), cxvm green, 96 green; the row's cx arm without its `crc32_init_table()` (no
#      canary armed before D's reset) -> R37 cxvm RED (12 passed, 1 failed: D's re-arm row), native
#      green, 96 green.
#   x. (6.7.22, R39-R41; the real tree 105/105; each mutant lib/ in a scratch copy, the four files R38-R41 read
#      built and run natively and on cxvm) lib/regex.cyr's `_re_run_a` also keeping the groups in the shared
#      program -> R39 RED on both legs (32 passed, 1 failed); `_re_run` stepping one byte in code-point mode
#      (the decoder's length dropped) -> R40 RED on both (28 passed, 22 failed); lib/fmt.cyr's fmt_int_buf
#      writing a wrong second digit (`two - tens * 9`) -> R41 RED on both (12 passed, 7 failed) and R38 native
#      RED (its 145 prints as 149). The other rows of R38-R41 stay green under each.
#   y. (6.7.22, R52 / R53) the lines below, run by `cyrius run programs/dev/mutate.cyr` with this gate as its source:
# mutant: cpu_is_uptime programs/cxvm.cyr _cx_host_clock_gettime "if (id == 1 || id == 4" => "if (id == 1 || id == 2 || id == 4" -> "R52 the filed clock repro cxvm"
# mutant: thread_is_uptime programs/cxvm.cyr _cx_host_clock_gettime "if (id == 1 || id == 4" => "if (id == 1 || id == 3 || id == 4" -> "R53 tests/tcyr/crossos/sys_clock_monotonic.tcyr cxvm"
# mutant: cpu_declined programs/cxvm.cyr _cx_host_other_clock "    return sys_clock_gettime(id, ts);" => "" -> "R53 tests/tcyr/crossos/sys_clock_monotonic.tcyr cxvm"
# mutant: any_id programs/cxvm.cyr _cx_host_clock_gettime "if (wall == 0 && mono == 0) {" => "if (id == 2 || id == 3) {" -> "R52 the filed clock repro cxvm"
# mutant: id_64_bits programs/cxvm.cyr _cx_host_clock_gettime "var id = clk & 0xFFFFFFFF;" => "var id = clk; if (id > 0x7FFFFFFF) { return 0 - 22; }" -> "R53 tests/tcyr/crossos/sys_clock_monotonic.tcyr cxvm"
#   z. (6.7.22, R54; each mutant lib/io.cyr in a scratch copy, the file R54 reads built and
#      run natively and on cxvm) -38 dropped from `_io_flush_refused` -> R54 RED on both legs (native 27 passed, 2
#      failed; cxvm 13 passed, 1 failed); its -22 line dropped -> R54 RED on both (native 26 passed, 3 failed;
#      cxvm 12 passed, 2 failed).
#   R55 / R56 (6.7.22), run by mutate.cyr as y. is:
# mutant: copies_renumbered lib/regex.cyr _re_copy "if (two) { w1 = w1 + to - from; }" => "if (two) { w1 = w1 + to - from; }\n        if (op == REOP_SAVE) { w0 = w0 + (2 << 8); }" -> "R55 regex_group_numbers cxvm"
# mutant: empty_field_owed src/frontend/parse/decl/struct_lit.cyr _fld_zsz "if (FIELDSZ(S, ft) == 0) { return 1; }" => "" -> "R56 native: does not compile"
# Exit 77 = could not run (no compiler at $CC, no timeout(1)); never a SKIP line with exit 0.
set -u
# 6.8.5: the rows are the plain build's under `CYRIUS_POISON=1 sh scripts/check.sh` too: a guest has 8 MB, and with
# redzones R68's program does not fit (`cyrius fuzz --poison` refuses cx)
unset CYRIUS_POISON
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
# The gate cd's to $ROOT before it runs anything, so a RELATIVE compiler path (the mutation
# recipe above) is resolved against the caller's CWD here — else it fails as a harness error that
# reads RED without the mutant ever running: a false catch.
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "$CC")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
[ -x "$CC" ] || { echo "SKIP: cx_crossos_rows_run — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: cx_crossos_rows_run — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cx_crossos_rows_run — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0

if [ -n "${CYCC_CX:-}" ]; then
    [ -x "$CYCC_CX" ] || { echo "FAIL: cx_crossos_rows_run — CYCC_CX=$CYCC_CX is not executable"; exit 1; }
    CX=$CYCC_CX
else
    CX=$T/cycc_cx
    "$CC" < src/main_cx.cyr > "$CX" 2> "$T/eb"; chmod +x "$CX"
    [ -s "$CX" ] || { echo "FAIL: cx_crossos_rows_run — cannot build the cx compiler from src/main_cx.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi
if [ -n "${CXVM:-}" ]; then
    [ -x "$CXVM" ] || { echo "FAIL: cx_crossos_rows_run — CXVM=$CXVM is not executable"; exit 1; }
    VM=$CXVM
else
    VM=$T/cxvm
    "$CC" < programs/cxvm.cyr > "$VM" 2> "$T/eb"; chmod +x "$VM"
    [ -s "$VM" ] || { echo "FAIL: cx_crossos_rows_run — cannot build cxvm from programs/cxvm.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# inline LABEL SRC WANT_RC MARKER — native leg, then cx leg; each must exit WANT_RC and print MARKER.
inline() {
    lab=$1; src=$2; want=$3; mark=$4
    if "$CC" < "$src" > "$T/n" 2> "$T/ne"; then
        chmod +x "$T/n"
        rc=0; (cd "$T" && timeout 60 ./n > "$T/no" 2>&1) || rc=$?
        if [ "$rc" = "$want" ] && grep -qx "$mark" "$T/no"; then ok "$lab native: exit $rc, marker"
        else bad "$lab native: exit $rc (want $want), marker $(grep -cx "$mark" "$T/no")/1"; fi
    else
        bad "$lab native: does not compile: $(grep -m1 '^error' "$T/ne")"
    fi
    if "$CX" < "$src" > "$T/c.cyx" 2> "$T/ce"; then
        rc=0; timeout 60 "$VM" < "$T/c.cyx" > "$T/co" 2>&1 || rc=$?
        if [ "$rc" = "$want" ] && grep -qx "$mark" "$T/co"; then ok "$lab cxvm: exit $rc, marker"
        else bad "$lab cxvm: exit $rc (want $want), marker $(grep -cx "$mark" "$T/co")/1 $(grep -m1 '^cxvm:' "$T/co")"; fi
    else
        bad "$lab cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/ce")"
    fi
}

# Every assertion line; and the cx subset: outside `#ifndef CYRIUS_TARGET_CX` ... `#endif` (either
# may be indented — generic_struct_inference.tcyr's TC row is).
# An `assert_skip(` line is not an assertion: it counts as skipped, never passed (6.7.21).
n_all() { grep -E '^[[:space:]]*assert(_[a-z]+)?\(' "$1" | grep -cvE '^[[:space:]]*assert_skip\(' || true; }
n_cx()  { awk '/^[[:space:]]*#ifndef CYRIUS_TARGET_CX/{s=1; next} /^[[:space:]]*#endif/{s=0; next} !s && /^[[:space:]]*assert(_[a-z]+)?\(/ && !/^[[:space:]]*assert_skip\(/{n++} END{print n+0}' "$1"; }

# summary LABEL OUT RC WANT — exit 0 and the LAST line reads `WANT passed, 0 failed`.
summary() {
    if [ "$3" = 0 ] && tail -1 "$2" | grep -q "^$4 passed, 0 failed"; then ok "$1: $4 passed, 0 failed"
    else bad "$1: exit $3, want '$4 passed, 0 failed', got: $(tail -1 "$2") $(grep -m2 'FAIL' "$2" | tr '\n' ' ')"; fi
}
tcyr_native() {  # FILE FLOOR
    w=$(n_all "$1")
    [ "$w" -ge "$2" ] || { bad "$1 native: only $w assertions in the source (floor $2)"; return; }
    if "$CC" < "$1" > "$T/n" 2> "$T/ne"; then
        chmod +x "$T/n"; rc=0; (cd "$T" && timeout 120 ./n > "$T/no" 2>&1) || rc=$?
        summary "$1 native" "$T/no" "$rc" "$w"
    else bad "$1 native: does not compile: $(grep -m1 '^error' "$T/ne")"; fi
}
tcyr_cx() {  # FILE FLOOR
    w=$(n_cx "$1")
    [ "$w" -ge "$2" ] || { bad "$1 cxvm: only $w cx assertions in the source (floor $2)"; return; }
    if "$CX" < "$1" > "$T/c.cyx" 2> "$T/ce"; then
        rc=0; timeout 120 "$VM" < "$T/c.cyx" > "$T/co" 2>&1 || rc=$?
        summary "$1 cxvm" "$T/co" "$rc" "$w"
    else bad "$1 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/ce")"; fi
}

# ── the inline row files (from the B01 / B02 / B03 hand-offs; a stdout marker added to each) ──
cat > "$T/b01.cyr" <<'EOF'
# B01 narrow-slot row shapes, inline (no assert/fmt): exit 0 = all rows right; else a bitmask.
var P_A: u8 = 5;
var P_B: u8 = 7;
var P_C: u8 = 9;
var P_D: u8 = 13;
var K_A: u8 = 5;
var K_B: u8 = 7;
var S_A: u8 = 4;
var S_B: u8 = 1;
var S_E: i8 = 0 - 4;
var S_F: i8 = 0 - 1;
var H_A: u16 = 3;
var H_B: u16 = 0x1234;
var S_S: i8 = 0 - 8;
var S_T: i8 = 5;
fn go(): i64 {
    var bad = 0;
    for (P_A = 250; P_A != 252; P_A = P_A + 1) { }
    if (P_A != 252 || P_B != 7 || P_C != 9 || P_D != 13) { bad = bad | 1; }
    for (K_A = 254; K_A != 1; K_A += 1) { }
    if (K_A != 1 || K_B != 7) { bad = bad | 2; }
    var i: u8 = 5;
    for (i = 254; i != 1; i += 1) { }
    i >>= 1;
    if (i != 0) { bad = bad | 4; }
    var q: u8 = 5;
    store64(&q, 0);
    for (q = 254; q != 0; q += 1) { }
    if (load64(&q) != 0) { bad = bad | 4; }
    S_A >>= 1;
    if (S_A != 2 || S_B != 1) { bad = bad | 8; }
    S_E += 1;
    if (S_E != 0 - 3 || S_F != 0 - 1) { bad = bad | 16; }
    for (H_A = 0xFFFE; H_A != 1; H_A += 1) { }
    if (H_A != 1 || H_B != 0x1234) { bad = bad | 32; }
    var c: i8 = 0 - 8;
    c /= 2;
    if (c != 0 - 4) { bad = bad | 64; }
    S_S /= 2;
    if (S_S != 0 - 4 || S_T != 5) { bad = bad | 128; }
    return bad;
}
var _b = go();
if (_b == 0) { syscall(1, 1, "cx-rows B01 ok\n", 15); }
syscall(60, _b);
EOF

cat > "$T/b02.cyr" <<'EOF'
# B02 nested / generic struct-literal rows, no lib: exit 0 when every row is right, else the OR of
# the failing rows' bits.
struct Pt { x; y; }
struct Box { v: Pt; n; }
struct Big { a; b; c; }
struct BB { k; w: Big; }
struct Outer { t; b: Box; }
struct Odd { a: i8; b: i16; }
struct HasOdd { o: Odd; tail: i8; }
struct HO { o: Odd; t: i8; u: i32; }
struct HH { h: HO; z: i8; }
struct GBx<T> { v: T; n; }
fn mkbig(a): Big { var p: Big; p.a = a; p.b = a + 1; p.c = a + 2; return p; }
fn mkodd(a): Odd { var o: Odd; o.a = a; o.b = a * 100; return o; }
fn ou4(o): i64 { return load64(o) + load64(o + 8) * 10 + load64(o + 16) * 100 + load64(o + 24) * 1000; }
fn hh5(h): i64 { return load8(h) + load16(h + 1) * 10 + load8(h + 3) * 100 + load32(h + 4) * 1000 + load8(h + 8) * 10000; }
fn ho4(h): i64 { return load8(h) + load16(h + 1) * 10 + load8(h + 3) * 100 + load32(h + 4) * 1000; }

var GHO = HO { 1, 2, 3, 4 };
var GHO_C1 = 0x5A5A5A5A5A5A5A5A;
var GHO_C2 = 0x5A5A5A5A5A5A5A5A;
var GOU = Outer { 1, 2, 3, 4 };
var GOU_C = 0x5A5A5A5A5A5A5A5A;
var GHH = HH { 1, 2, 3, 4, 5 };
var GHH_C = 0x5A5A5A5A5A5A5A5A;
var GP = Pt { 2, 3 };
var GBOX = Box { GP, 4 };
var GGB: GBx<Pt> = GBx<Pt>{ GP, 4 };
var GGI = GBx<i64>{ 7, 5 };

fn ho_local(): i64 {
    var c0 = 0x5A5A5A5A5A5A5A5A;
    var h = HO { 1, 2, 3, 4 };
    var c1 = 0x5A5A5A5A5A5A5A5A;
    if (c0 != 0x5A5A5A5A5A5A5A5A) { return 0; }
    if (c1 != 0x5A5A5A5A5A5A5A5A) { return 0; }
    return ho4(&h);
}
fn ou_local(): i64 { var c0 = 7; var o = Outer { 1, 2, 3, 4 }; var c1 = 8; return ou4(&o) + c0 * 10000 + c1 * 100000; }
fn hh_local(): i64 { var c0 = 7; var h = HH { 1, 2, 3, 4, 5 }; var c1 = 8; return hh5(&h) + c0 * 100000 + c1 * 1000000; }
fn box_local(): i64 { var p: Pt; p.x = 1; p.y = 2; var b = Box { p, 5 }; p.x = 9; return b.v.x + b.v.y * 10 + b.n * 100; }
fn box_field(): i64 { var a: Box; a.v.x = 6; a.v.y = 8; a.n = 1; var b = Box { a.v, 2 }; return b.v.x + b.v.y * 10 + b.n * 100; }
fn bb_call(): i64 { var b = BB { 9, mkbig(1) }; return b.w.a + b.w.b * 10 + b.w.c * 100 + b.k * 1000; }
fn odd_call(): i64 { var h = HasOdd { mkodd(2), 5 }; return h.o.a + h.o.b * 10 + h.tail * 10000; }
fn ou_descend(): i64 { var p: Pt; p.x = 2; p.y = 3; var o = Outer { 1, p, 4 }; return ou4(&o); }
fn gen_local(): i64 { var p: Pt; p.x = 1; p.y = 2; var b: GBx<Pt> = GBx<Pt>{ p, 5 }; return b.n + b.v.x * 10 + b.v.y * 100; }
fn gen_i64(): i64 { var b = GBx<i64>{ 7, 5 }; return b.n + b.v * 10; }

fn main(): i64 {
    var bad = 0;
    if (ho4(&GHO) != 4321) { bad = bad | 1; }
    if (GHO_C1 != 0x5A5A5A5A5A5A5A5A) { bad = bad | 1; }
    if (GHO_C2 != 0x5A5A5A5A5A5A5A5A) { bad = bad | 1; }
    if (ho_local() != 4321) { bad = bad | 2; }
    if (ou4(&GOU) != 4321) { bad = bad | 4; }
    if (GOU_C != 0x5A5A5A5A5A5A5A5A) { bad = bad | 4; }
    if (ou_local() != 874321) { bad = bad | 4; }
    if (hh5(&GHH) != 54321) { bad = bad | 8; }
    if (GHH_C != 0x5A5A5A5A5A5A5A5A) { bad = bad | 8; }
    if (hh_local() != 8754321) { bad = bad | 8; }
    if (box_local() != 521) { bad = bad | 16; }
    if (box_field() != 286) { bad = bad | 16; }
    if (GBOX.v.x + GBOX.v.y * 10 + GBOX.n * 100 != 432) { bad = bad | 16; }
    if (bb_call() != 9321) { bad = bad | 32; }
    if (odd_call() != 52002) { bad = bad | 32; }
    if (ou_descend() != 4321) { bad = bad | 64; }
    if (gen_local() != 215) { bad = bad | 128; }
    if (gen_i64() != 75) { bad = bad | 128; }
    if (GGB.v.x + GGB.v.y * 10 + GGB.n * 100 != 432) { bad = bad | 128; }
    if (GGI.v + GGI.n * 10 != 57) { bad = bad | 128; }
    return bad;
}
var _m = main();
if (_m == 0) { syscall(1, 1, "cx-rows B02 ok\n", 15); }
syscall(60, _m);
EOF

cat > "$T/b03.cyr" <<'EOF'
# B03 struct copies whose source is a field or a global, no lib: exit 128 when every row is right,
# else the OR of the failing rows' bits, 1..127.
struct Pt { x; y; }
struct Box { v: Pt; n; }
struct Q { a; b; c; }
struct RQ { q: Q; n; }
fn fa_take(p: Pt): i64 { var r = p.x * 10 + p.y; p.x = 99; return r; }
fn fa_mid(k, p: Pt, j): i64 { return k * 1000 + p.x * 10 + p.y + j * 100; }
fn fa_q(q: Q): i64 { return q.a + q.b * 10 + q.c * 100; }
fn fa_gen<T>(p: T): i64 { return p.x * 10 + p.y; }
var GFA = Box { 3, 4, 9 };
var GFQ = RQ { 1, 2, 3, 4 };
var GCA = Pt { 3, 4 };
var GCB: Pt = GCA;
var GCF: Pt = GFA.v;
var GCQ: Q = GFQ.q;
fn r_local(): i64 { var r: Box; r.v.x = 3; r.v.y = 4; r.n = 9; return fa_take(r.v); }
fn r_global(): i64 { return fa_q(GFQ.q) * 100 + fa_mid(0, GFA.v, 0); }
fn r_param(r: Box): i64 { return fa_mid(0, r.v, 0); }
fn r_ptr(): i64 { var buf: i64[3]; var r: Box = &buf; r.v.x = 3; r.v.y = 4; r.n = 9; return fa_take(r.v); }
fn r_gen(): i64 { var r: Box; r.v.x = 3; r.v.y = 4; r.n = 9; return fa_gen<Pt>(r.v); }
fn r_copy(): i64 { var r: Box; r.v.x = 3; r.v.y = 4; r.n = 9; var a = fa_mid(5, r.v, 6) + fa_take(r.v); return a + r.v.x * 100000; }
fn go(): i64 {
    var bad = 0;
    if (r_local() != 34) { bad = bad | 1; }
    if (r_global() != 32134) { bad = bad | 2; }
    var pb: Box; pb.v.x = 3; pb.v.y = 4; pb.n = 9;
    if (r_param(pb) != 34) { bad = bad | 2; }
    if (r_ptr() != 34) { bad = bad | 4; }
    if (r_gen() != 34) { bad = bad | 8; }
    if (r_copy() != 5634 + 34 + 300000) { bad = bad | 16; }
    return bad;
}
var bad = go();
if (fa_mid(1, GFA.v, 2) != 1234) { bad = bad | 32; }
if (fa_gen<Pt>(GFA.v) != 34) { bad = bad | 32; }
if (GCB.x * 10 + GCB.y != 34) { bad = bad | 64; }
if (GCF.x * 10 + GCF.y != 34) { bad = bad | 64; }
if (GCQ.a + GCQ.b * 10 + GCQ.c * 100 != 321) { bad = bad | 64; }
GCA.x = 9; GFA.v.y = 8;
if (GCB.x * 10 + GCB.y + GCF.x * 1000 + GCF.y * 100 != 3434) { bad = bad | 64; }
var GPA: Pt = GCA;
var GPF: Pt = GFA.v;
GCA.y = 0;
if (GPA.x * 10 + GPA.y + GPF.x * 1000 + GPF.y * 100 != 3894) { bad = bad | 64; }
if (bad == 0) { bad = 128; syscall(1, 1, "cx-rows B03 ok\n", 15); }
syscall(60, bad);
EOF

echo "R1-R3 — the B01 / B02 / B03 inline rows, native (the control) then cxvm:"
inline "R1 B01 narrow slots (V1)" "$T/b01.cyr" 0 "cx-rows B01 ok"
inline "R2 B02 nested/generic struct literals (V2)" "$T/b02.cyr" 0 "cx-rows B02 ok"
inline "R3 B03 field argument + top-level copy-init (V3, V4)" "$T/b03.cyr" 128 "cx-rows B03 ok"

echo "R4-R5 — the crossos .tcyr files, native then cxvm, counts derived from the source:"
tcyr_native tests/tcyr/crossos/narrow_slot_width.tcyr 58
tcyr_cx     tests/tcyr/crossos/narrow_slot_width.tcyr 58
tcyr_native tests/tcyr/crossos/generic_struct_inference.tcyr 164
tcyr_cx     tests/tcyr/crossos/generic_struct_inference.tcyr 163

echo "R6 — struct_field_value_copy.tcyr, native then cxvm in full (cx refused it until 6.7.8):"
tcyr_native tests/tcyr/crossos/struct_field_value_copy.tcyr 111
tcyr_cx     tests/tcyr/crossos/struct_field_value_copy.tcyr 111

echo "R7 — tuple_values.tcyr (6.7.7, B4), native then cxvm, the count derived from the source:"
tcyr_native tests/tcyr/crossos/tuple_values.tcyr 203
tcyr_cx     tests/tcyr/crossos/tuple_values.tcyr 203

echo "R8 — the crossos files cx's 16 B pair refusal kept off cxvm (6.7.8), native then cxvm:"
for _r8 in aggregate_storage_class:46 for_step_struct_assign:14 generic_two_param_struct:25 \
           impl_inherent:4 method_chain:18 pair_return_shapes:6 struct_arg_type_accepted:38 \
           struct_param_byvalue_copy:32 struct_ptrmode_assign_copy:59 struct_ptrmode_return_copy:75 \
           struct_valued_call_sites:57; do
    tcyr_native "tests/tcyr/crossos/${_r8%%:*}.tcyr" "${_r8##*:}"
    tcyr_cx     "tests/tcyr/crossos/${_r8%%:*}.tcyr" "${_r8##*:}"
done

echo "R9 — dyn_objects.tcyr (6.7.8, dyn D5 forming / D6 the call), native then cxvm, the count derived from the source:"
tcyr_native tests/tcyr/crossos/dyn_objects.tcyr 81
tcyr_cx     tests/tcyr/crossos/dyn_objects.tcyr 81

# rc_both LABEL SRC WANT_RC — native leg, then cx leg; each must exit WANT_RC (no marker: the filed
# repro prints nothing, and its 83 = 41 + 42 needs both destructured values right).
rc_both() {
    lab=$1; src=$2; want=$3
    if "$CC" < "$src" > "$T/n" 2> "$T/ne"; then
        chmod +x "$T/n"
        rc=0; (cd "$T" && timeout 60 ./n > "$T/no" 2>&1) || rc=$?
        if [ "$rc" = "$want" ]; then ok "$lab native: exit $rc"; else bad "$lab native: exit $rc (want $want)"; fi
    else
        bad "$lab native: does not compile: $(grep -m1 '^error' "$T/ne")"
    fi
    if "$CX" < "$src" > "$T/c.cyx" 2> "$T/ce"; then
        rc=0; timeout 60 "$VM" < "$T/c.cyx" > "$T/co" 2>&1 || rc=$?
        if [ "$rc" = "$want" ]; then ok "$lab cxvm: exit $rc"
        else bad "$lab cxvm: exit $rc (want $want) $(grep -m1 '^cxvm:' "$T/co")"; fi
    else
        bad "$lab cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/ce")"
    fi
}

# The filed repro, verbatim (docs/development/issues/repros/2026-10-10-fncall-destructure-refused-on-cx-only.cyr).
cat > "$T/fc_repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
fn g(d): (i64, i64) { return (d, d + 1); }
fn main(): i64 {
    var t, v = fncall1(&g, 41);
    return t + v;
}
var rc = main();
syscall(60, rc);
EOF

cat > "$T/fc_arms.cyr" <<'EOF'
# fncall0..8 destructured (a direct call is lowered by the compiler, but the one-value check reads
# lib/fnptr.cyr's body), and two calls that run that BODY. exit 0 when every row is right, else the
# OR of the failing rows' bits.
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
fn g0(): (i64, i64) { return (7, 8); }
fn g1(a): (i64, i64) { return (a, a + 1); }
fn g2(a, b): (i64, i64) { return (a + b, b); }
fn g3(a, b, c): (i64, i64) { return (a + b + c, c); }
fn g4(a, b, c, d): (i64, i64) { return (a + b + c + d, d); }
fn g5(a, b, c, d, e): (i64, i64) { return (a + b + c + d + e, e); }
fn g6(a, b, c, d, e, f): (i64, i64) { return (a + b + c + d + e + f, f); }
fn g7(a, b, c, d, e, f, g): (i64, i64) { return (a + b + c + d + e + f + g, g); }
fn g8(a, b, c, d, e, f, g, h): (i64, i64) { return (a + b + c + d + e + f + g + h, h * 10 + g); }
fn w8(fp): i64 { return callptr(&fncall8, fp, 1, 2, 3, 4, 5, 6, 7, 8); }
fn go(): i64 {
    var bad = 0;
    var t0, v0 = fncall0(&g0);
    if (t0 != 7 || v0 != 8) { bad = bad | 1; }
    var t1, v1 = fncall1(&g1, 41);
    if (t1 != 41 || v1 != 42) { bad = bad | 2; }
    var t2, v2 = fncall2(&g2, 1, 2);
    if (t2 != 3 || v2 != 2) { bad = bad | 4; }
    var t3, v3 = fncall3(&g3, 1, 2, 3);
    if (t3 != 6 || v3 != 3) { bad = bad | 8; }
    var t4, v4 = fncall4(&g4, 1, 2, 3, 4);
    if (t4 != 10 || v4 != 4) { bad = bad | 16; }
    var t5, v5 = fncall5(&g5, 1, 2, 3, 4, 5);
    if (t5 != 15 || v5 != 5) { bad = bad | 32; }
    var t6, v6 = fncall6(&g6, 1, 2, 3, 4, 5, 6);
    if (t6 != 21 || v6 != 6) { bad = bad | 64; }
    var t7, v7 = fncall7(&g7, 1, 2, 3, 4, 5, 6, 7);
    if (t7 != 28 || v7 != 7) { bad = bad | 128; }
    var t8, v8 = fncall8(&g8, 1, 2, 3, 4, 5, 6, 7, 8);
    if (t8 != 36 || v8 != 87) { bad = bad | 256; }
    var a1, b1 = fncall2(&fncall1, &g1, 41);
    if (a1 != 41 || b1 != 42) { bad = bad | 512; }
    var a8, b8 = w8(&g8);
    if (a8 != 36 || b8 != 87) { bad = bad | 1024; }
    return bad;
}
var _b = go();
if (_b == 0) { syscall(1, 1, "cx-rows fncall ok\n", 18); }
syscall(60, _b);
EOF

echo "R10 — \`var t, v = fncallN(..)\` (6.7.9: cx alone refused it), native then cxvm:"
rc_both "R10a the filed repro, fncall1 destructured" "$T/fc_repro.cyr" 83
inline  "R10b fncall0..8 destructured + the body through &fncall1 / &fncall8" "$T/fc_arms.cyr" 0 "cx-rows fncall ok"

echo "R11 — method_pair_result.tcyr (6.6.16 C4; never compiled for cx until 6.7.9), native then cxvm:"
tcyr_native tests/tcyr/crossos/method_pair_result.tcyr 31
tcyr_cx     tests/tcyr/crossos/method_pair_result.tcyr 31

echo "R12 — const_fold_int_min_div.tcyr (6.6.20 RPD-06; cx replayed the folded INT_MIN / -1 until 6.7.9), native then cxvm:"
tcyr_native tests/tcyr/crossos/const_fold_int_min_div.tcyr 13
tcyr_cx     tests/tcyr/crossos/const_fold_int_min_div.tcyr 13

echo "R13 — small_struct_handle_line.tcyr (6.7.10 B7-1: the handle line), native then cxvm:"
tcyr_native tests/tcyr/crossos/small_struct_handle_line.tcyr 220
tcyr_cx     tests/tcyr/crossos/small_struct_handle_line.tcyr 220

echo "R14 — small_struct_global_handle_line.tcyr (6.7.10 B7-1g: the handle line for globals), native then cxvm:"
tcyr_native tests/tcyr/crossos/small_struct_global_handle_line.tcyr 243
tcyr_cx     tests/tcyr/crossos/small_struct_global_handle_line.tcyr 243

echo "R15 — small_struct_pointer_arg.tcyr (6.7.10 B7-1b: a pointer into a by-value struct of 8 B or less), native then cxvm:"
tcyr_native tests/tcyr/crossos/small_struct_pointer_arg.tcyr 69
tcyr_cx     tests/tcyr/crossos/small_struct_pointer_arg.tcyr 69

echo "R16 — small_struct_pointer_copy.tcyr (6.7.10 B7-1c: struct copies through a *T of 8 B or less), native then cxvm:"
tcyr_native tests/tcyr/crossos/small_struct_pointer_copy.tcyr 67
tcyr_cx     tests/tcyr/crossos/small_struct_pointer_copy.tcyr 67

echo "R17 — narrow_unsigned_f32_fields.tcyr (6.7.10 B7-2: u8 / u16 / u32 / f32 fields are their widths), native then cxvm:"
tcyr_native tests/tcyr/crossos/narrow_unsigned_f32_fields.tcyr 199
tcyr_cx     tests/tcyr/crossos/narrow_unsigned_f32_fields.tcyr 199

# ── R18 — the sakshi fold on cx (6.7.10) ──
cat > "$T/sk.cyr" <<'EOF'
# R13: the sakshi fold on cx (sakshi 2.5.9's cx arm): a log line to stderr, a span, the UDP refusal.
include "lib/syscalls.cyr"
include "lib/sakshi.cyr"
fn go(): i64 {
    var bad = 0;
    sakshi_set_level(SK_INFO);
    sakshi_info("cx-sakshi log line", 18);
    sakshi_span_enter("cxspan", 6);
    if (sakshi_span_depth() != 1) { bad = bad | 1; }
    sakshi_span_exit();
    if (sakshi_span_depth() != 0) { bad = bad | 2; }
    #ifdef CYRIUS_TARGET_CX
    if (sakshi_output_udp(0x0100007F, 9999) != 0 - 1) { bad = bad | 4; }
    #endif
    return bad;
}
var _b = go();
if (_b == 0) { syscall(1, 1, "cx-rows sakshi ok\n", 18); }
syscall(60, _b);
EOF

echo "R18 — the sakshi fold on cx (6.7.10: sakshi 2.5.9's cx arm), native then cxvm:"
inline "R18 a log line, a span and the cx UDP refusal" "$T/sk.cyr" 0 "cx-rows sakshi ok"
for _leg in native:no cxvm:co; do
    if grep -q '\[INFO\] cx-sakshi log line$' "$T/${_leg#*:}"; then ok "R18 ${_leg%%:*}: the log line reached stderr"
    else bad "R18 ${_leg%%:*}: no '[INFO] cx-sakshi log line' in its output"; fi
done

# ── R19-R21 — cx's code region (6.7.12, D12: grow) ──
# The assertion lines one target compiles: `#ifdef` / `#ifndef CYRIUS_TARGET_<X>` nest (`#else` flips
# the innermost), any other macro reads as undefined. n_tgt FILE TARGET — LINUX for the x86_64 native
# leg, CX for cxvm. yukti_statfs_and_stdlib_constants.tcyr has per-target arms, so n_all / n_cx miss.
n_tgt() {
    awk -v t="CYRIUS_TARGET_$2" '
        /^[[:space:]]*#ifdef[[:space:]]/  { d++; on[d] = ($2 == t); next }
        /^[[:space:]]*#ifndef[[:space:]]/ { d++; on[d] = ($2 != t); next }
        /^[[:space:]]*#else/  { on[d] = !on[d]; next }
        /^[[:space:]]*#endif/ { d--; next }
        /^[[:space:]]*assert_skip\(/ { next }
        /^[[:space:]]*assert(_[a-z]+)?\(/ { a = 1; for (i = 1; i <= d; i++) if (!on[i]) a = 0; if (a) n++ }
        END { print n + 0 }' "$1"
}
YK=tests/tcyr/crossos/yukti_statfs_and_stdlib_constants.tcyr
echo "R19 — $YK (~900 KB of cx bytecode: 'codebuf overflow' against the 512 KiB region until 6.7.12), native then cxvm:"
w=$(n_tgt "$YK" LINUX)
if [ "$w" -lt 9 ]; then bad "R19 native: only $w x86_64-Linux assertions in $YK (floor 9)"
elif "$CC" < "$YK" > "$T/n" 2> "$T/ne"; then
    chmod +x "$T/n"; rc=0; (cd "$T" && timeout 120 ./n > "$T/no" 2>&1) || rc=$?
    summary "R19 $YK native" "$T/no" "$rc" "$w"
else bad "R19 native: does not compile: $(grep -m1 '^error' "$T/ne")"; fi
w=$(n_tgt "$YK" CX)
if [ "$w" -lt 2 ]; then bad "R19 cxvm: only $w cx assertions in $YK (floor 2)"
elif "$CX" < "$YK" > "$T/c.cyx" 2> "$T/ce"; then
    rc=0; timeout 120 "$VM" < "$T/c.cyx" > "$T/co" 2>&1 || rc=$?
    summary "R19 $YK cxvm ($(wc -c < "$T/c.cyx" | tr -d ' ') B .cyx)" "$T/co" "$rc" "$w"
else bad "R19 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/ce")"; fi

# Generated programs of N fns x 1000 statements, ~100 B of cx bytecode a statement: 48 fns pass the
# 4 MiB cap (a 41-fn one ends ~4.1 MB, past the old 512 KiB region AND cxvm's old 1 MB code / guest
# caps). gen_big N FILE — main calls every fn and exits with the sum mod 251.
gen_big() {
    awk -v nf="$1" 'BEGIN {
        print "var g = 1;"
        for (f = 0; f < nf; f++) {
            printf "fn f%d(a): i64 {\n    var x = a;\n", f
            for (i = 0; i < 1000; i++) print "    x = x + g * 3 - 1;"
            print "    return x;\n}"
        }
        print "var s = 0;"
        for (f = 0; f < nf; f++) printf "s = s + f%d(%d);\n", f, f
        print "syscall(60, s % 251);"
    }' > "$2"
}
echo "R20 — a program past the 4 MiB cx code region is refused by name, with the limit, the size and the fn (6.7.12):"
gen_big 48 "$T/big.cyr"
rc=0; "$CX" < "$T/big.cyr" > "$T/big.cyx" 2> "$T/bige" || rc=$?
if [ "$rc" = 1 ] && [ ! -s "$T/big.cyx" ] \
   && grep -qE "^error: cx bytecode exceeds the cx code region \(4194304 B\): 4194304 B emitted when fn 'f[0-9]+' \(its code starts at byte [0-9]+\) reached it — build this program for a native target$" "$T/bige"; then
    ok "R20 cycc_cx: rc 1, no .cyx, $(grep -m1 -oE "fn 'f[0-9]+'" "$T/bige") named"
else bad "R20 cycc_cx: rc $rc, .cyx $(wc -c < "$T/big.cyx" | tr -d ' ') B, stderr: $(grep -v '^note' "$T/bige" | head -1)"; fi
echo "R21 — a ~4 MB program (under the cap) compiles for cx and runs under cxvm with native's value (6.7.12):"
gen_big 41 "$T/near.cyr"
rc_both "R21 41 fns x 1000 statements" "$T/near.cyr" 241
nb=$(wc -c < "$T/c.cyx" | tr -d ' ')
if [ "$nb" -gt 3145728 ]; then ok "R21 the .cyx is $nb B (over 3 MiB: past the old region and cxvm's old caps)"
else bad "R21 the .cyx is $nb B — the program no longer exercises the grown region (want > 3145728)"; fi

# ── R22-R25 — the path calls (6.7.15): the three crossos files whose fixtures need mkdir / symlink /
# readlink / rename / unlink / stat, and the filed file_write_atomic. Each leg runs from its own empty
# directory under $T (pe_open_failure_errno's fixtures are cwd-relative).
# dirleg LEG BIN OUT — run BIN (native) or the .cyx BIN (cx) from a fresh $T/run; RC = its exit.
dirleg() {
    rm -rf "$T/run"; mkdir "$T/run"
    RC=0
    if [ "$1" = native ]; then (cd "$T/run" && timeout 120 "$2" > "$3" 2>&1) || RC=$?
    else (cd "$T/run" && timeout 120 "$VM" < "$2" > "$3" 2>&1) || RC=$?; fi
}
n=21
for f in pe_open_failure_errno:10 open_flags_per_target:44 atomic_write_temp_exclusive:22; do
    n=$((n + 1)); src=tests/tcyr/crossos/${f%%:*}.tcyr; fl=${f##*:}
    echo "R$n — $src (its fixtures need the path calls on cx; 6.7.15):"
    w=$(n_tgt "$src" LINUX)
    if [ "$w" -lt "$fl" ]; then bad "R$n native: only $w x86_64-Linux assertions in $src (floor $fl)"
    elif "$CC" < "$src" > "$T/pn" 2> "$T/pne"; then
        chmod +x "$T/pn"; dirleg native "$T/pn" "$T/pno"
        summary "R$n $src native" "$T/pno" "$RC" "$w"
    else bad "R$n native: does not compile: $(grep -m1 '^error' "$T/pne")"; fi
    w=$(n_tgt "$src" CX)
    if [ "$w" -lt "$fl" ]; then bad "R$n cxvm: only $w cx assertions in $src (floor $fl)"
    elif "$CX" < "$src" > "$T/pc.cyx" 2> "$T/pce"; then
        dirleg cx "$T/pc.cyx" "$T/pco"
        summary "R$n $src cxvm" "$T/pco" "$RC" "$w"
    else bad "R$n cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/pce")"; fi
done
echo "R25 — the filed file_write_atomic(\"wa_target.txt\", \"hello\", 5): 0, the bytes, no temp left (6.7.15):"
cat > "$T/wa.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
alloc_init();
var r = file_write_atomic("wa_target.txt", "hello", 5);
fmt_int(r);
syscall(1, 1, "\n", 1);
syscall(60, r);
EOF
for leg in native cx; do
    if [ "$leg" = native ]; then "$CC" < "$T/wa.cyr" > "$T/wan" 2> "$T/wae"; chmod +x "$T/wan"; wb="$T/wan"
    else "$CX" < "$T/wa.cyr" > "$T/wa.cyx" 2> "$T/wae"; wb="$T/wa.cyx"; fi
    if [ ! -s "$wb" ]; then bad "R25 $leg: does not compile: $(grep -m1 '^error' "$T/wae")"; continue; fi
    dirleg "$leg" "$wb" "$T/wao"
    got=$(head -1 "$T/wao")
    held=$(cat "$T/run/wa_target.txt" 2>/dev/null || true)
    left=$(ls -A "$T/run" | grep -c '\.cyrtmp\.' || true)
    if [ "$RC" = 0 ] && [ "$got" = 0 ] && [ "$held" = hello ] && [ "$left" = 0 ]; then
        ok "R25 $leg: file_write_atomic answered 0, wa_target.txt holds 'hello', no .cyrtmp. name left"
    else bad "R25 $leg: exit $RC, printed '$got', wa_target.txt holds '$held', $left .cyrtmp. name(s) left ($(ls -A "$T/run" | tr '\n' ' '))"; fi
done

# ── R26 — audit_walk_fifo (6.7.16): getdents64, mknodat, wait4 and sleep_ms's poll on cx ──
src=tests/tcyr/crossos/audit_walk_fifo.tcyr
echo "R26 — $src (its walk, FIFO and forked child need getdents64 / mknodat / wait4 / poll on cx; 6.7.16):"
w=$(n_tgt "$src" LINUX)
if [ "$w" -lt 8 ]; then bad "R26 native: only $w x86_64-Linux assertions in $src (floor 8)"
elif "$CC" < "$src" > "$T/awn" 2> "$T/awne"; then
    chmod +x "$T/awn"; dirleg native "$T/awn" "$T/awno"
    summary "R26 $src native" "$T/awno" "$RC" "$w"
else bad "R26 native: does not compile: $(grep -m1 '^error' "$T/awne")"; fi
w=$(n_tgt "$src" CX)
if [ "$w" -lt 8 ]; then bad "R26 cxvm: only $w cx assertions in $src (floor 8)"
elif "$CX" < "$src" > "$T/aw.cyx" 2> "$T/awce"; then
    dirleg cx "$T/aw.cyx" "$T/awco"
    summary "R26 $src cxvm" "$T/awco" "$RC" "$w"
else bad "R26 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/awce")"; fi

# ── R27 — impl_self_typed (6.7.16): an impl above its struct, its untyped `self` a `*T` on cx too ──
echo "R27 — impl_self_typed.tcyr (6.7.16: an impl written above its struct), native then cxvm, the count derived from the source:"
tcyr_native tests/tcyr/crossos/impl_self_typed.tcyr 21
tcyr_cx     tests/tcyr/crossos/impl_self_typed.tcyr 21

# ── R28 — getenv_survives_alloc_reset (6.7.19): the environment block outlives alloc_reset() on cx too ──
src=tests/tcyr/crossos/getenv_survives_alloc_reset.tcyr
echo "R28 — $src (getenv / env_block after alloc_reset(); cx reads its heap block again; 6.7.19):"
w=$(n_tgt "$src" LINUX)
if [ "$w" -lt 11 ]; then bad "R28 native: only $w x86_64-Linux assertions in $src (floor 11)"
elif "$CC" < "$src" > "$T/gen" 2> "$T/gene"; then
    chmod +x "$T/gen"; dirleg native "$T/gen" "$T/geno"
    summary "R28 $src native" "$T/geno" "$RC" "$w"
else bad "R28 native: does not compile: $(grep -m1 '^error' "$T/gene")"; fi
w=$(n_tgt "$src" CX)
if [ "$w" -lt 8 ]; then bad "R28 cxvm: only $w cx assertions in $src (floor 8)"
elif "$CX" < "$src" > "$T/ge.cyx" 2> "$T/gece"; then
    dirleg cx "$T/ge.cyx" "$T/geco"
    summary "R28 $src cxvm" "$T/geco" "$RC" "$w"
else bad "R28 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/gece")"; fi

# ── R29 — regex_survives_alloc_reset (6.7.19): a search after alloc_reset() writes only its program ──
echo "R29 — tests/tcyr/crossos/regex_survives_alloc_reset.tcyr (regex_search after alloc_reset(); a match takes no memory; 6.7.19, 6.7.22):"
tcyr_native tests/tcyr/crossos/regex_survives_alloc_reset.tcyr 17
tcyr_cx     tests/tcyr/crossos/regex_survives_alloc_reset.tcyr 17

# ── R30 — net_connect_nb_eintr (6.7.19): no signal or loopback row compiles for cx; its premise rows run ──
src=tests/tcyr/crossos/net_connect_nb_eintr.tcyr
echo "R30 — $src on cxvm (cx raises no signals, cxvm serves no bind / getsockname: the premise rows; 6.7.19):"
w=$(n_tgt "$src" CX)
if [ "$w" -lt 2 ]; then bad "R30 cxvm: only $w cx assertions in $src (floor 2)"
elif "$CX" < "$src" > "$T/ne.cyx" 2> "$T/nece"; then
    dirleg cx "$T/ne.cyx" "$T/neco"
    summary "R30 $src cxvm" "$T/neco" "$RC" "$w"
else bad "R30 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/nece")"; fi

# ── R31 — simd_iv_dp8_exact (6.7.19, a5): iv_dp8's i32 sum wraps past ±2^31 on cx as natively ──
echo "R31 — tests/tcyr/crossos/simd_iv_dp8_exact.tcyr (iv_dp8 exact, its i32 sum wrapping on cx as natively; 6.7.19):"
tcyr_native tests/tcyr/crossos/simd_iv_dp8_exact.tcyr 23
tcyr_cx     tests/tcyr/crossos/simd_iv_dp8_exact.tcyr 23

# tgt_pair ROW FILE NATIVE_FLOOR CX_FLOOR — FILE natively and on cxvm, each leg from a fresh directory,
# each judged against its own target's assertion count (n_tgt).
tgt_pair() {
    w=$(n_tgt "$2" LINUX)
    if [ "$w" -lt "$3" ]; then bad "$1 native: only $w x86_64-Linux assertions in $2 (floor $3)"
    elif "$CC" < "$2" > "$T/tpn" 2> "$T/tpne"; then
        chmod +x "$T/tpn"; dirleg native "$T/tpn" "$T/tpno"
        summary "$1 $2 native" "$T/tpno" "$RC" "$w"
    else bad "$1 native: does not compile: $(grep -m1 '^error' "$T/tpne")"; fi
    w=$(n_tgt "$2" CX)
    if [ "$w" -lt "$4" ]; then bad "$1 cxvm: only $w cx assertions in $2 (floor $4)"
    elif "$CX" < "$2" > "$T/tp.cyx" 2> "$T/tpce"; then
        dirleg cx "$T/tp.cyx" "$T/tpco"
        summary "$1 $2 cxvm" "$T/tpco" "$RC" "$w"
    else bad "$1 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/tpce") $(grep -m1 '^  - ' "$T/tpce")"; fi
}

# wrote_pair ROW FILE NATIVE CX: the same for a file whose assertions come from a table: its counts as written here.
wrote_pair() {
    if "$CC" < "$2" > "$T/wpn" 2> "$T/wpne"; then
        chmod +x "$T/wpn"; dirleg native "$T/wpn" "$T/wpno"; summary "$1 $2 native" "$T/wpno" "$RC" "$3"
    else bad "$1 native: does not compile: $(grep -m1 '^error' "$T/wpne")"; fi
    if "$CX" < "$2" > "$T/wp.cyx" 2> "$T/wpce"; then
        dirleg cx "$T/wp.cyx" "$T/wpco"; summary "$1 $2 cxvm" "$T/wpco" "$RC" "$4"
    else bad "$1 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/wpce")"; fi
}

# ── R32 / R33 — lib/args.cyr's cx arm (6.7.19's a8; 6.8.2: a cx guest has arguments) ──
echo "R32 — args_survive_alloc_reset.tcyr (a cx guest's arguments, with none and with some; 6.7.19's a8, 6.8.2):"
tgt_pair R32 tests/tcyr/crossos/args_survive_alloc_reset.tcyr 8 8
asr=$T/tp.cyx
w=$(n_tgt tests/tcyr/crossos/args_survive_alloc_reset.tcyr CX)
RC=0; (cd "$T/run" && timeout 120 "$VM" "$asr" a b > "$T/asro" 2>&1) || RC=$?
summary "R32 the .cyx run by its path, with arguments" "$T/asro" "$RC" "$w"
RC=0; (cd "$T/run" && CY_ASR_PHASE=1 timeout 120 "$VM" "$asr" first-arg second > "$T/asro" 2>&1) || RC=$?
if [ "$RC" = 0 ]; then ok "R32 cxvm: \`first-arg second\` reach the guest, and outlive its alloc_reset()"
else bad "R32 cxvm: a guest given \`first-arg second\` exits $RC (3 what it was given, 4 / 5 argc / argv after the reset)"; fi
RC=0; (cd "$T/run" && CY_ASR_PHASE=1 timeout 120 "$VM" "$asr" only > "$T/asro" 2>&1) || RC=$?
if [ "$RC" = 3 ]; then ok "R32 cxvm: the control, one argument, exits 3"
else bad "R32 cxvm: the control, one argument, exits $RC, want 3"; fi
echo "R33 — exec_cmd_forwards_environment.tcyr (the filed repro: argv() compiles for cx; 6.7.19's a8):"
tgt_pair R33 tests/tcyr/crossos/exec_cmd_forwards_environment.tcyr 3 1

# ── R34 — lazy_state_outlives_alloc_scope (6.7.19): getenv's block set up inside an alloc_push scope
#    lives on the GLOBAL heap on cx, not in the scope; a regex search takes nothing from the scope ──
echo "R34 — lazy_state_outlives_alloc_scope.tcyr (a first getenv / search inside a scope survives its reset; 6.7.19):"
tgt_pair R34 tests/tcyr/crossos/lazy_state_outlives_alloc_scope.tcyr 16 16

# ── R35 — niyama_survives_alloc_reset (6.7.20): niyama's engines keep their memos past alloc_reset() on cx ──
echo "R35 — niyama_survives_alloc_reset.tcyr (each engine's memo outlives alloc_reset(); cx takes its heap memo again; 6.7.20):"
tgt_pair R35 tests/tcyr/crossos/niyama_survives_alloc_reset.tcyr 38 30

# ── R36 — path_which_rules (6.7.20): path_which's stat + access(X_OK) hit test runs on cx ──
echo "R36 — path_which_rules.tcyr (path_which / path_which_in; cxvm serves access (21); 6.7.20):"
tgt_pair R36 tests/tcyr/crossos/path_which_rules.tcyr 45 41

# ── R37 — sankoch_reset_guard_past_the_reserve (6.7.21): the sankoch fold's reset guard on cx ──
echo "R37 — sankoch_reset_guard_past_the_reserve.tcyr (the sankoch fold's reset guard: on cx a reset is seen through the canary's magic; 6.7.21):"
tgt_pair R37 tests/tcyr/crossos/sankoch_reset_guard_past_the_reserve.tcyr 35 13

# ── R38 — regex_one_pass (6.7.22): the one-pass regex search and its golden answers on cx ──
echo "R38 — regex_one_pass.tcyr (one pass, no heap, 6.7.21's answers; 6.7.22):"
tgt_pair R38 tests/tcyr/crossos/regex_one_pass.tcyr 145 79

# ── R39 / R40 — lib/regex.cyr's _a calls and code-point mode (6.7.22) on cx ──
echo "R39 — regex_shared_program.tcyr (one program searched by two workers, only read; 6.7.22):"
tgt_pair R39 tests/tcyr/crossos/regex_shared_program.tcyr 36 36
echo "R40 — regex_codepoints.tcyr (REGEX_UNICODE matches code points; 6.7.22):"
tgt_pair R40 tests/tcyr/text/regex_codepoints.tcyr 50 50

# ── R41 — fmt_i64_min (6.7.22): fmt_int_buf's two digits a divide on cx ──
echo "R41 — fmt_i64_min.tcyr (fmt_int_buf at every length edge and two-digit tail; 6.7.22):"
tgt_pair R41 tests/tcyr/crossos/fmt_i64_min.tcyr 19 19

# ── R42-R44 — the integer vectors' bitwise ops, shifts and byte lookup (6.7.22) on cx ──
echo "R42 — simd_iv_bitwise_shift.tcyr (iv_and / or / xor / shr / shl, every width and n; 6.7.22):"
tcyr_native tests/tcyr/crossos/simd_iv_bitwise_shift.tcyr 23
tcyr_cx     tests/tcyr/crossos/simd_iv_bitwise_shift.tcyr 23
echo "R43 — simd_iv_tbl8.tcyr (the 16-byte table lookup; 6.7.22):"
tcyr_native tests/tcyr/crossos/simd_iv_tbl8.tcyr 15
tcyr_cx     tests/tcyr/crossos/simd_iv_tbl8.tcyr 15
echo "R44 — simd_int_wrappers.tcyr (lib/simd.cyr's integer bitwise, shift and lookup wrappers; 6.7.22):"
tcyr_native tests/tcyr/crossos/simd_int_wrappers.tcyr 27
tcyr_cx     tests/tcyr/crossos/simd_int_wrappers.tcyr 27

# ── R45-R48 — inline array fields (6.7.22) on cx ──
echo "R45 — array_struct_fields.tcyr (an inline array field's layout and elements; 6.7.22):"
tgt_pair R45 tests/tcyr/crossos/array_struct_fields.tcyr 41 41
echo "R46 — array_struct_field_copies.tcyr (the elements are copied with the struct, and whole; 6.7.22):"
tgt_pair R46 tests/tcyr/crossos/array_struct_field_copies.tcyr 33 33
echo "R47 — array_struct_field_literals.tcyr (a positional literal's elements; 6.7.22):"
tgt_pair R47 tests/tcyr/crossos/array_struct_field_literals.tcyr 31 31
echo "R48 — struct_literal_zero_size_field.tcyr (a zero-size field takes no literal element; 6.7.22):"
tgt_pair R48 tests/tcyr/crossos/struct_literal_zero_size_field.tcyr 32 32
echo "R49 — derive_array_fields.tcyr (an array field's accessors and JSON codecs; 6.7.22):"
tgt_pair R49 tests/tcyr/crossos/derive_array_fields.tcyr 55 55
echo "R50 — array_struct_elements.tcyr (an inline array of structs; 6.7.22):"
tgt_pair R50 tests/tcyr/crossos/array_struct_elements.tcyr 30 30
echo "R51 — derive_array_struct_fields.tcyr (its JSON codecs; 6.7.22):"
tgt_pair R51 tests/tcyr/crossos/derive_array_struct_fields.tcyr 15 15

# ── R52 / R53 — the clocks cxvm serves (6.7.22's a16): CPU time is CPU time, an unknown id is refused ──
cat > "$T/clk.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/fmt.cyr"

fn one(clk): i64 {
    var ts: i64[2];
    ts[0] = 0 - 7;
    ts[1] = 0 - 7;
    var r = syscall(228, clk, &ts);
    fmt_int(clk); sys_write(1, " -> ", 4); fmt_int(r);
    sys_write(1, ", ", 2); fmt_int(ts[0]); sys_write(1, " s\n", 3);
    return 0;
}
one(1);      # CLOCK_MONOTONIC
one(2);      # CLOCK_PROCESS_CPUTIME_ID
one(3);      # CLOCK_THREAD_CPUTIME_ID
one(99);     # no such clock
syscall(60, 0);
EOF
echo "R52 — the filed clock repro (ids 1, 2, 3, 99), native then cxvm (6.7.22's a16):"
for leg in native cxvm; do
    if [ "$leg" = native ]; then "$CC" < "$T/clk.cyr" > "$T/clkn" 2> "$T/clke"; chmod +x "$T/clkn"; wb="$T/clkn"
    else "$CX" < "$T/clk.cyr" > "$T/clk.cyx" 2> "$T/clke"; wb="$T/clk.cyx"; fi
    if [ ! -s "$wb" ]; then bad "R52 the filed clock repro $leg: does not compile: $(grep -m1 '^error' "$T/clke")"; continue; fi
    dirleg "$leg" "$wb" "$T/clko"
    if [ "$RC" = 0 ] && awk '
        NR == 1 { if ($1 != 1 || $3 != "0," || $4 < 0) exit 1; next }
        NR == 2 || NR == 3 { if ($1 != NR || $3 != "0," || $4 < 0 || $4 > 5) exit 1; next }
        NR == 4 { if ($0 != "99 -> -22, -7 s") exit 1; next }
        { exit 1 }
        END { if (NR != 4) exit 1 }' "$T/clko"; then
        ok "R52 the filed clock repro $leg: $(tr '\n' ';' < "$T/clko")"
    else bad "R52 the filed clock repro $leg: exit $RC, $(tr '\n' ';' < "$T/clko")"; fi
done
echo "R53 — sys_clock_monotonic.tcyr (the CPU-time clocks and the ids that name no clock; 6.7.22's a16):"
tgt_pair R53 tests/tcyr/crossos/sys_clock_monotonic.tcyr 21 21

# ── R54 — atomic_write_flush_answer (6.7.22's a12): a flush that failed, one that was refused ──
echo "R54 — atomic_write_flush_answer.tcyr (_io_flush tells a refused flush from a failed one by Linux's numbers; 6.7.22):"
tgt_pair R54 tests/tcyr/crossos/atomic_write_flush_answer.tcyr 29 14

# ── R55 / R56 — two of 6.7.22's finds: a repeated group's number, a named literal's empty field ──
echo "R55 — regex_group_numbers.tcyr (a capture group keeps its number however often it is repeated; 6.7.22):"
# Its assertions come from a table (a helper per pattern), so n_tgt cannot count them: 268 on both legs, as written.
if "$CC" < tests/tcyr/crossos/regex_group_numbers.tcyr > "$T/rgn" 2> "$T/rgne"; then
    chmod +x "$T/rgn"; dirleg native "$T/rgn" "$T/rgno"; summary "R55 regex_group_numbers native" "$T/rgno" "$RC" 268
else bad "R55 regex_group_numbers native: does not compile: $(grep -m1 '^error' "$T/rgne")"; fi
if "$CX" < tests/tcyr/crossos/regex_group_numbers.tcyr > "$T/rgn.cyx" 2> "$T/rgne"; then
    dirleg cx "$T/rgn.cyx" "$T/rgno"; summary "R55 regex_group_numbers cxvm" "$T/rgno" "$RC" 268
else bad "R55 regex_group_numbers cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/rgne")"; fi
echo "R56 — struct_literal_named_zero_size_field.tcyr (a named literal may leave out a field of no size; 6.7.22):"
tgt_pair R56 tests/tcyr/crossos/struct_literal_named_zero_size_field.tcyr 20 20
echo "R57 — derive_options.tcyr (the writer alone, \`#derive(Serialize, writer)\`, u64 fields, an enum's names, a type's check and serde's floats; 6.7.23):"
tgt_pair R57 tests/tcyr/crossos/derive_options.tcyr 77 77
echo "R58 — derive_struct_as_array.tcyr (a struct as the JSON array of its fields, \`#derive(Serialize, array)\`; 6.7.23):"
tgt_pair R58 tests/tcyr/crossos/derive_struct_as_array.tcyr 55 55
echo "R59 — derive_matrix.tcyr (a flat block and its counts as a JSON array of rows, \`#derive(Serialize, matrix = ..)\`; 6.7.23):"
tgt_pair R59 tests/tcyr/crossos/derive_matrix.tcyr 64 64

# ── R60 — f64_fma (6.7.23): cx has no fused instruction, so the integer path answers there ──
echo "R60 — f64_fma.tcyr (a·b + c rounded once, glibc's bits on both legs; 6.7.23):"
# Its assertions come from a table (a helper per row), so n_tgt cannot count them: 116 on both legs, as written.
if "$CC" < tests/tcyr/crossos/f64_fma.tcyr > "$T/fma" 2> "$T/fmae"; then
    chmod +x "$T/fma"; dirleg native "$T/fma" "$T/fmao"; summary "R60 f64_fma native" "$T/fmao" "$RC" 116
else bad "R60 f64_fma native: does not compile: $(grep -m1 '^error' "$T/fmae")"; fi
if "$CX" < tests/tcyr/crossos/f64_fma.tcyr > "$T/fma.cyx" 2> "$T/fmae"; then
    dirleg cx "$T/fma.cyx" "$T/fmao"; summary "R60 f64_fma cxvm" "$T/fmao" "$RC" 116
else bad "R60 f64_fma cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/fmae")"; fi

# ── R61 — fmt_float's exact digits (6.7.23): the 128-bit product is cx's own mulh64 ──
echo "R61 — fmt_float_exact_digits.tcyr (the last digit is the exact value's, half to even; 6.7.23):"
# Its assertions come from a table (a helper per row), so n_tgt cannot count them: 126 on both legs, as written.
if "$CC" < tests/tcyr/crossos/fmt_float_exact_digits.tcyr > "$T/ffd" 2> "$T/ffde"; then
    chmod +x "$T/ffd"; dirleg native "$T/ffd" "$T/ffdo"; summary "R61 fmt_float_exact_digits native" "$T/ffdo" "$RC" 126
else bad "R61 fmt_float_exact_digits native: does not compile: $(grep -m1 '^error' "$T/ffde")"; fi
if "$CX" < tests/tcyr/crossos/fmt_float_exact_digits.tcyr > "$T/ffd.cyx" 2> "$T/ffde"; then
    dirleg cx "$T/ffd.cyx" "$T/ffdo"; summary "R61 fmt_float_exact_digits cxvm" "$T/ffdo" "$RC" 126
else bad "R61 fmt_float_exact_digits cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/ffde")"; fi

echo "R62 — derive_tagged_variants.tcyr (an \`enum E: union\`'s externally tagged JSON, \`#derive(Serialize)\`; 6.7.23):"
tgt_pair R62 tests/tcyr/crossos/derive_tagged_variants.tcyr 95 95
echo "R63 — derive_debug.tcyr (Rust's \`{:?}\` and \`{:#?}\`, \`#derive(Debug)\`; 6.7.23):"
tgt_pair R63 tests/tcyr/crossos/derive_debug.tcyr 47 47

# ── R64 - R67 — lib/unicode's decoder, case, properties, and lib/regex.cyr's empty iterations (6.7.23) ──
echo "R64 — unicode_decode_strict.tcyr (the strict UTF-8 decoder; 6.7.23):"
wrote_pair R64 tests/tcyr/crossos/unicode_decode_strict.tcyr 37 37
echo "R65 — unicode_lower_full.tcyr (full lowercase, Final_Sigma; 6.7.23):"
wrote_pair R65 tests/tcyr/crossos/unicode_lower_full.tcyr 37 37
echo "R66 — unicode_properties.tcyr (Alphabetic, Cased, White_Space, N; 6.7.23):"
wrote_pair R66 tests/tcyr/crossos/unicode_properties.tcyr 29 29
echo "R67 — regex_empty_iteration.tcyr (a repeat over a body that can match empty, PCRE2's answers; 6.7.23):"
wrote_pair R67 tests/tcyr/crossos/regex_empty_iteration.tcyr 3484 2121

# ── R68 — sankoch_outlives_an_alloc_scope (6.8.1): what the sankoch fold keeps is not a caller's scope's on cx ──
echo "R68 — sankoch_outlives_an_alloc_scope.tcyr (the sankoch fold in an alloc_push step loop; 6.8.1):"
wrote_pair R68 tests/tcyr/crossos/sankoch_outlives_an_alloc_scope.tcyr 45 45

# ── R69 - R74 — six files that compiled for cx and failed on cxvm, where nothing ran them (6.8.1) ──
# cxonly LABEL SRC N — the cx leg alone: the corpus runs the native one, whose count depends on who runs it.
cxonly() {
    if "$CX" < "$2" > "$T/co.cyx" 2> "$T/coe"; then
        dirleg cx "$T/co.cyx" "$T/coo"; summary "$1 $2 cxvm" "$T/coo" "$RC" "$3"
    else bad "$1 cxvm: cycc_cx does not compile it: $(grep -m1 '^error' "$T/coe")"; fi
}
echo "R69 — tailcall_struct_ptr_params.tcyr (a tail call past an address-passed parameter, 100,000 levels on cx; a \`#naked\` fn is an ordinary one there):"
wrote_pair R69 tests/tcyr/crossos/tailcall_struct_ptr_params.tcyr 157 157
echo "R70 - R74 — what cxvm declines, stated by the file: no pipe, no exec, no signal state, no resource limits, no bind:"
cxonly R70 tests/tcyr/concurrency/async_timeout_result.tcyr 2
cxonly R71 tests/tcyr/crossos/exec_child_signal_state.tcyr 2
cxonly R72 tests/tcyr/crossos/fork_refused_stays_negative.tcyr 1
cxonly R73 tests/tcyr/crossos/net_connect_nb_so_error.tcyr 3
cxonly R74 tests/tcyr/platform/process_exec_str.tcyr 2
echo "R75, R76 — two network files that say what cxvm declines: no signal, no socket address (6.8.3):"
cxonly R75 tests/tcyr/crossos/net_resolver_helpers.tcyr 162
cxonly R76 tests/tcyr/crossos/http_get_deadlines.tcyr 2
echo "R77, R78 — time that does not fit, and the clocks through cx's own arm (6.8.3):"
cxonly R77 tests/tcyr/crossos/chrono_out_of_range.tcyr 69
cxonly R78 tests/tcyr/crossos/clock_refused.tcyr 4

# ── R79 - R81 — lib/math.cyr reads a number (6.8.5) on cx ──
echo "R79 — f64_parse_wide_multiply.tcyr (the rounded high half of a 128-bit product; 6.8.5):"
tgt_pair R79 tests/tcyr/crossos/f64_parse_wide_multiply.tcyr 10 10
echo "R80, R81 — the same parser's fraction digits, up to eight from one word (6.8.5):"
tgt_pair R80 tests/tcyr/crossos/f64_parse_eight_digits.tcyr 78 78
wrote_pair R81 tests/tcyr/crossos/f64_parse_correctly_rounded.tcyr 99 99

WANT=179
if [ "$fail" -ne 0 ]; then echo "FAIL: cx_crossos_rows_run — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: cx_crossos_rows_run — $pass rows ran, want $WANT (a row stopped running)"; exit 1; fi
echo "PASS: cx_crossos_rows_run — $pass/$WANT rows: V1-V4 hold on cxvm and natively (B01/B02/B03 inline rows, narrow_slot_width + generic_struct_inference + struct_field_value_copy + tuple_values counts derived from source), every crossos file the 16 B pair kept off cx runs there in full, dyn_objects (the checked dyn's forming and calls) runs there whole, var t, v = fncallN(..) + method_pair_result build and run on cx as natively, a folded INT_MIN / -1 global never traps cxvm, the handle line for locals and globals (small_struct_handle_line, small_struct_global_handle_line) holds on cxvm as natively, a pointer into a small by-value struct parameter passes its struct (small_struct_pointer_arg), a struct copy through a small *T copies the struct (small_struct_pointer_copy), u8 / u16 / u32 / f32 fields are their widths (narrow_unsigned_f32_fields), the sakshi fold logs and spans on cx, cx's 4 MiB code region holds a ~4 MB program, refuses a larger one by name, and carries the yukti crossos file (R19-R21), and the path-call files (pe_open_failure_errno, open_flags_per_target, atomic_write_temp_exclusive) and the filed file_write_atomic run on cxvm as natively (R22-R25), and audit_walk_fifo's walk, FIFO and forked child (getdents64 / mknodat / wait4 / sleep) on cxvm as natively (R26), and an impl above its struct types its untyped self on cxvm as natively (R27), and getenv / env_block answer the environment after alloc_reset() on cxvm as natively (R28), and regex_search writes no planted byte after alloc_reset() on cxvm as natively (R29), and net_connect_nb_eintr compiles no signal or loopback row for cx and its premise rows pass there (R30), and iv_dp8's i32 sum wraps on cxvm as natively (R31), and a cx guest has the arguments cxvm was given, before and after alloc_reset(), and none when cxvm read it from stdin (R32 / R33), and getenv's block set up inside an alloc_push scope survives the scope's reset and a regex search takes nothing from it on cxvm as natively (R34), and niyama's five engines write no planted byte after alloc_reset() on cxvm as natively (R35), and path_which finds a runnable file on cxvm as natively (R36), and the sankoch fold's reset guard re-arms after alloc_reset() on cxvm as natively (R37), and the one-pass regex search gives 6.7.21's answers on cxvm as natively (R38), and a regex program shared by two workers is only read, REGEX_UNICODE matches code points and fmt_int_buf writes every length edge on cxvm as natively (R39-R41), and the integer vectors' and / or / xor, shifts and 16-byte lookup answer on cxvm as natively (R42-R44), and an inline array field is laid out, subscripted, copied, initialised and derived on cxvm as natively (R45-R51), and cxvm answers the CPU-time clocks with CPU time and refuses an id that names no clock, as natively (R52 / R53), and file_write_atomic keeps the old file when its flush fails and writes when it is refused, on cxvm as natively (R54), and a repeated group keeps its number and a named struct literal may leave out a field of no size on cxvm as natively (R55 / R56), and f64_fma's integer path gives glibc's bits on cxvm as natively (R57), and fmt_float_buf prints the exact value's digits on cxvm as natively (R58), and the sankoch fold keeps its own blocks out of a caller's alloc_push scope on cxvm as natively (R68)"
exit 0
