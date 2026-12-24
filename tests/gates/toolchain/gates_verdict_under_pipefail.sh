#!/bin/sh
# check: serial — it runs other gates in its own bounded pool, among them a timing gate (test_runner_bounded)
# that check.sh only runs alone; the parallel check.sh runs this one alone, after its pool (6.7.18)
# tests/gates/toolchain/gates_verdict_under_pipefail.sh — 6.7.15. The gates filed for stopping
# WITHOUT A VERDICT under `bash -eo pipefail` reach their verdict there.
#
# THE DEFECT. check.sh and the driver run every shell gate with `sh` (no pipefail, and several
# gates have no `set -e`), where they pass. GitHub's `run:` shell is `bash -eo pipefail`, and
# CLAUDE.md asks every shell gate to be tested under it — and there these gates ended early with
# a non-zero rc and neither PASS nor FAIL:
#   * syscall_xlat_generated.sh — `fp=$(grep -c 'raw syscall' …)`: grep -c prints 0 AND exits 1
#     on the PASSING case, so `-e` ended the gate on axis 2 (rc 1);
#   * removed_symbol_census.sh — `git tag … | head -1`: head exits after one line, git dies of
#     SIGPIPE, pipefail makes the assignment fail (rc 141); behind it, the census helper's
#     `… | head -400` and its loop's last-file miss did the same to `HITS=$(…)` / `PROBE=$(…)`;
#   * stdlib_modules_self_sufficient.sh — `( … ./p_io … ); prc=$?`: axis 5's probes exit
#     NON-ZERO on success (io exits 42), so `-e` ended the gate on the first passing probe with
#     its rc (42); behind it, axis 6's zero-warning `u=$(grep … | …)` and axis 7's out-of-scope
#     compiles and cxvm runs, which all fail by design;
#   * io_rdwr_agnos.sh (6.7.16) — `"$TMP/rw_lin" …; el=$?`: the probe exits 42 when it passes,
#     so `-e` ended the gate on the first passing probe with rc 42;
#   * gates_read_only_the_tree.sh (6.7.16) — new, written pipefail-safe, and listed so it stays so;
#   * scripts/agnos-crossbuild-gate.sh (6.7.16) — not a stop but a FALSE verdict: `echo "$sdis" |
#     grep -q 'mov +eax,0x38\b' || FAIL` over a large disassembly — grep -q exits at its first
#     match, the echo dies of SIGPIPE, pipefail fails the pipeline, so a PRESENT syscall read as
#     missing ("FAIL: server probe emits no syscall 56", rc 1); and its `objdump … | grep -q … &&
#     FAIL` Linux-band check would have read a real hit as GREEN. Every disassembly is now written
#     to a file and grepped there.
#   * redefinition_layout_and_enum_over_var.sh (6.7.16) — `n=$(grep -c "$3" "$T/e")`: the same
#     zero-count grep -c, on the gate's first silent row (sp_same), so `-e` ended it with rc 1;
#   * cli_temp_dir_no_leak.sh (6.7.16) — a cleanup `kill -KILL` of a git stand-in the CLI had
#     already stopped (ESRCH, rc 1 after 107 of 166 rows), and behind it the same kill at axis 7's
#     real-clone row, a killed FIFO holder's `wait` (143) and `k9k=$(ls <dir not made yet> | … |
#     head -1)` (rc 2): each now `|| true`.
#   * embed_link_race_pe.sh, pe_lockfileex_reroute.sh, pe_reroute_failure_errno.sh (6.7.17) — a
#     fn-body helper `code FILE | awk '… { exit }'`: awk exits at the fn's closing brace while
#     `grep -v` is still writing the rest of a large file (cbt/manifest.cyr 123 KB, lib/io.cyr,
#     lib/syscalls_windows.cyr), grep dies of SIGPIPE, and `eo=$(fnbody …)` stopped the gate with
#     rc 141 and NO output — embed_link_race_pe on 89 of 100 runs, the other two on 3-4 of 100.
#     awk now reads the file itself, and no reader below a pipe exits before its input ends —
#     anywhere in the three (the 6.7.17 review): `objdump -p X | grep -qE …` under `if` read a
#     present import as missing (a 15.5 KB listing: 49 of 300 runs), a `tr … | grep -q` could miss
#     a SKIP line, `printf "$body" | grep -q` / `| grep -n … | head -1` and a failing run's
#     `tr … | grep -m6 'FAIL:'` stopped or lied once their input outgrew one write. Axis 3 scans
#     them for the shape.
#   * stack_enum_closure_return_scope.sh, stack_enum_mixed_return_warning.sh (6.7.17, met reviewing D26) — a
#     refusal row's build `"$T/$1" < .. 2> ..; BRC=$?` (and `rc=$?`, a run's `RRC=$?`) and a zero-count
#     `n=$(grep -c ..)`: `-e` ended each gate on its first refused build or silent fixture, rc 1 and NO output. Each is
#     `X=0; cmd || X=$?` / `|| true` now.
#   * coroutine_midbody_suspend.sh (6.7.17) — a probe run `timeout 30 "$T/a1"; got=$?`: the probe exits 42 when it
#     passes, so `-e` ended the gate on its first passing probe with rc 42; each is `got=0; .. || got=$?` now.
#   * build_temp_source_write_checked.sh (6.7.18) — its filler was `yes … | head -n 15000`: head exits at
#     its count, yes dies of SIGPIPE, rc 141 with no output; behind it, `_one_verdict` ended
#     `grep -q … && { … }`, so on the PASSING case (no match) the fn returned 1. awk writes the filler
#     now, and the fn's last check is an `if`.
#   * cbt_no_shared_tmp_paths.sh (6.7.18) — `self_run` was `OUT=$(… cyrius self …); RC=$?` and the
#     `_copy_binary` probe `"$D/cp"; R1=$?`: both FAIL by design on most rows, so `-e` ended the gate at
#     the first (rc 1). `RC=0; OUT=$(…) || RC=$?` now.
#   * cyrius_soak_describes_failures.sh (6.7.18) — `soak` was `OUT=$(… cyrius soak 1 …); RC=$?` over a
#     soak that fails by design (rc 1, no output); and an 11 KB fn body went through `echo "$BODY" |
#     grep -q` (more than one write: a present call could read as missing). Grepped from files now.
#   * deps_git_cache_verified.sh (6.7.18) — `tmpn` counted leftovers with `ls <names> | wc -l`: ls exits 2
#     when nothing is left (the CLEAN case), so the first refusal axis ended the gate (rc 2). It also
#     ended on a bare `[ "$fail" -eq 0 ]` with no verdict line; it prints PASS / FAIL now.
#   * deps_lock_new_leaf_locked.sh (6.7.18) — `n=$(grep -c 'lib/vec.cyr' …)` at axis 9's PASSING row
#     (the remedy leaves 0 rows): grep -c prints 0 and exits 1 (rc 1). Every zero-able count is
#     `|| true` now.
#   * distlib_bundle_selfcheck.sh (6.7.18) — `cyrius distlib …; rc2=$?` / `check … "$?"` over the
#     broken-bundle rows, which fail by design: `-e` ended the gate at axis 2 (rc 1). Each status is
#     `rcN=0; … || rcN=$?` now.
#   * install_gates_ship_the_checksum.sh (6.7.18) — axis 3's sweep piped every file through `grep -E
#     'scp '` into a `while read`: most files hold no scp, grep's exit 1 failed the pipeline (rc 1).
#     `{ grep … || true; }` now.
#   * scaffold_verb_discovery.sh (6.7.18) — `( … cyrius <verb> __no_such_target_xyz__ … ); vrc=$?` over
#     verbs that refuse by design: `-e` ended the gate at the first (rc 1). `vrc=0; ( … ) || vrc=$?`.
#   * stdlib_key_scan_quoted.sh (6.7.18) — `raw=$(grep -c '"stdlib", 6' <files> | awk …)`: no raw scan
#     left (the PASSING case) is grep's exit 1, which pipefail made the assignment's (rc 1).
#   * test_runner_bounded.sh (6.7.18; `# check: serial`, so axis 2 runs it after the pool, alone) —
#     `orphan_pids` piped `ps` through a grep that finds nothing on a clean box (rc 1 at axis 1b); a
#     pid gone between ps and /proc, and a kill of an exited child, ended it the same way.
#   * check_driver_bounded.sh (6.7.18) — axis 4 ran the check driver bare on suites that are RED by
#     design (`( … "$T/drv" tcyr ) > out`): its exit 1 ended the gate before any 4a row.
#   * check_driver_dies_with_check_sh.sh (6.7.18) — `kill -9 "$CHK"; wait "$CHK"`: the wait on a
#     SIGKILLed job returns 137 (rc 1 at axis 4), and the EXIT trap's kill of a gone pid stopped the
#     trap before its `rm -rf`. Every kill / wait of a process that may be gone is `|| true` now.
#   * check_driver_requires_summary.sh (6.7.18) — `( … "$T/drv" tcyr ) 2>&1 | strip_ansi > out` over a
#     suite RED by design: the driver's exit 1 failed the pipeline before any row (rc 1). The run is
#     captured to a file first.
#   * check_sh_targeted_path_cleans_up.sh (6.7.18) — `LEFT=$(ls -d <tmp>/cyrius-check-home.* | wc -l)`:
#     no home left is the PASSING case and ls's exit 2 there (rc 2).
#   * tracked_paths_portable.sh (6.7.18) — `grep -P '[<>:"|?*]…' paths > r1`: no forbidden character
#     (the PASSING case) is grep's exit 1 (rc 1). Its status is read now — and 2 (no -P) fails by name
#     instead of reading as a clean scan.
#   * ws_close_socket_route.sh (6.7.19, met in the net lane's review) — axis 3's `CH=$(objdump -p … |
#     awk '… { print $1; exit }')`: awk exits at its first match, objdump dies of SIGPIPE, and the
#     assignment stopped the gate with rc 141 and no verdict (3 of 3 runs); `E=$(sort … | awk … exit)`
#     the same shape, and `objdump --help | grep -q pei-x86-64` under `if !` could read a PE objdump
#     as missing (a false SKIP). Every producer writes a file now; it is in NOPIPE too.
#   * nineteen gates that cover the 6.7.19 net lane's functions, met running them under bash -eo
#     pipefail (each stopped identically at the lane base fd8b0f9f1): a probe whose exit IS the
#     answer, or a refusal that fails by design, read bare (`"$p"; got=$?`, `( … cycc … )`:
#     aggregate_copy_assign_slots, f64_exp_infinite_argument,
#     freelist_agnos_mmap, alloc_reset_default_allocator, mutex_single_owner, simd_param_inline_reach,
#     decode_len_coverage, wholeprogram_nop_compaction, freelist_thread_safe, defer_misuse_refused,
#     include_dir_resolution — rc 42 / 160 / 3 / 184 / 134 / 1); a zero count or an empty listing that
#     is the PASSING case (`grep -c` / `grep -l` / `grep -vc` / `grep -v` over an empty allowlist:
#     tls_sigil_include_warning_free, exit_group_wrapper, io_write_all_never_short,
#     cli_path_reporting_leftovers, stdlib_alloc_checked_census — rc 1); a check that fails by
#     design piped into `grep -o | head -1` (distlib_check_full_compare, rc 1); `sort -u | head -160`
#     (distlib_leaf_lookup_memory, rc 141); `kill -9; wait` of the killed tracer
#     (agnos_peer_fake_kernel, rc 137). Each is `x=0; … || x=$?` / `|| true` / a file read where it
#     lies now, and the four whose last line did not start PASS (an `OK:` or a bare count) print
#     `PASS:` / `FAIL:` verdicts.
#   * aggregate_copy_assign_slots.sh, emitelf_obj_scratch_derived.sh, stdlib_alloc_checked_census.sh,
#     object_mode_non_elf_refused.sh (6.7.19, met running the memmove lane's gates) — a probe run
#     `"$T/p"; got=$?` whose passing probe exits 42 (rc 42); a build `"$CC" < … ; rc=$?` and five
#     zero-count `x=$(readelf … | grep -c …)` (rc 1 at axis 1, the PASSING case); an empty allowlist
#     through `grep -v '^[[:space:]]*$' allow | sort` (the PASSING case, rc 1); a refusal row's build
#     `env … "$T/$4" …; rc=$?` (rc 1 at the first refusal). Each stopped with no verdict line; each is
#     `X=0; cmd || X=$?` / `|| true` now, and the RED path's `grep -m2 '^error' | sed` too.
#   * simd_param_inline.sh (6.7.19, met running the dp8 lane's gates) — axis 5's refusal builds
#     `"$CC" < … 2> …; rc=$?` fail by design (rc 1), so `-e` ended the gate at the first with no
#     verdict line; behind it each axis's probe run `"$D/a.bin"; rc=$?`, its builds, a zero-able
#     `grep -c` / `grep -w … | awk` and the RED path's `grep … | sed` stopped a failing run the same
#     way. Each is `rc=0; … || rc=$?` / `|| true` / a file read where it lies now.
#   * thread_join_single_load.sh, fmt_continuation_contract.sh, dead_static_hint_every_backend.sh,
#     truncated_input_terminates.sh (6.7.19, the wave-2 re-measure of the merged tree; it met
#     simd_param_inline.sh too, the bullet above) — `grep -cE … a b | awk` over two files with no match
#     (the PASSING case, rc 1 at axis 5);
#     `sec=$( ( cyrius audit ) | awk …)` over an audit that fails by design (rc 1 at axis 5); a compile
#     helper whose refused fixture's exit 1 was its status (rc 1, NO output); `"$T/ok.bin"; got=$?` on
#     probes that exit 42 / 10 / 200 (rc 42 at axis 2); axis 5's refused builds `…; rc=$?` and a
#     zero-count `n=$(grep -c …)` (rc 1). And two the merge of the 6.7.19 lanes regressed:
#     mutex_single_owner.sh and freelist_agnos_mmap.sh came back with their `OK` last lines (no
#     verdict to this gate: STOPPED at rc 0), and tls_sigil_include_warning_free.sh lost the `|| true`
#     on axis 2's build (a RED compiler stopped it with no FAIL verdict); the net lane's text is back.
#     fmt_continuation_contract.sh is in NOPIPE too: its `printf "$out" | grep -q` reads are file reads now.
#   * fuzz_driver_record_without_shared_page.sh (6.7.19, new; met by the tidy lane's review) — its PASSING
#     path was pipefail-clean, its failure paths were not: a refused build of the cx compiler or cxvm
#     (`"$CC" < … > "$CX" 2> …; chmod …`) ended it under `-e` before the `[ -s ]` row naming the refusal
#     (rc 1, NO output), and A1's first-error line `$(grep -v '^note' err | sed -n 1p)` failed the
#     assignment when an agnos compile died with an empty or notes-only stderr (rc 1, no verdict). The
#     builds are `|| true`, the line is one awk; listed so it stays so.
#   * fmt_continuation_contract.sh (6.7.19, met running the polish lane's gates) — axis 5's `sec=$(audit_fmt …)`
#     piped `cyrius audit` into awk: audit exits 1 when any stage fails (by design on these scratch projects),
#     pipefail made that the assignment's status, and the gate stopped at its first shape with no verdict (rc 1,
#     the same at the lane base 5732d8515). The text in the tree is the bullet above's (the audit written to
#     a file, awk reading it); this lane's `{ ( … audit ) || true; } | awk`, the same fix, gave way at the merge.
#   * loop_do_checked.sh, ir3_switch_dce.sh (6.7.20, met in the x86cg lane gate) — a zero count that is
#     the PASSING case once the codegen moved: A7's `tl=$(objdump … | grep -c 'test ')` (a `loop` holds no
#     `test` since the compare-and-branch fusion) and axis 3's `raw=$(… | grep -cE 'E[0-9](S, 0x')`
#     (ESWITCH_DISPATCH_PRE has no raw emit since its sub / cmp became ESUBR / ECMPR): grep -c prints 0
#     and exits 1, so `-e` ended each gate with rc 1 and no verdict. Each count is `|| true` now, and
#     ir3_switch_dce's probe run and corpus builds read their status (`rc=0; … || rc=$?`, `|| true`).
#   * fork_flag_parity.sh (6.7.22, met in the walk lane gate) — `_kmo` was `sed … "$1" | awk '… { if (on) exit }'`:
#     awk exits at the block's end, and on a busy box sed still had src/main.cyr's tail to write, died of
#     SIGPIPE and ended the gate at 1 s (rc 141, NO output; 1 run in 5). The same early readers under `if` /
#     `||` read a present line as missing: a FALSE `kmorder` row. Every one reads a file now (`_ln`, `_kmo`);
#     in GATES and NOPIPE, since axis 2 alone meets the race by chance.
# (issues/archived/2026-10-16-two-gates-stop-without-a-verdict-under-pipefail.md,
#  issues/archived/2026-10-17-stdlib-modules-self-sufficient-gate-stops-under-pipefail.md,
#  issues/archived/2026-10-18-redefinition-layout-gate-stops-under-pipefail.md,
#  issues/archived/2026-10-18-cli-temp-dir-gate-stops-under-pipefail.md)
#
# WHAT IS PINNED
#   axis 1  the checker tells a stop from a verdict: three fixture gates run the same way — a
#           `n=$(grep -c …)` at a zero count and a `$(yes | head -1)` each stop with no verdict
#           and must be read as STOPPED; the `|| true` spelling must be read as PASS.
#   axis 2  each gate in GATES, run as `bash -eo pipefail <gate>`, exits 0 with a last line
#           starting PASS (or 77 with a last line starting SKIP: a gate that could not run says
#           so by name). check.sh runs each of them under `sh` as its own row. They run in a
#           pool bounded the way check.sh bounds its own (6.7.18), a `# check: serial` one after
#           it, alone.
#   axis 3  STATIC, over NOPIPE: no early-exiting reader below a pipe — `grep` with -q / -m / -l /
#           -L, head, read, cmp, an awk whose script exits, a sed whose script quits — on any
#           command line (comments skipped, `\` continuations joined). Its latent cases pass axis 2
#           (a writer whose output fits one write never meets the early exit), so only a scan holds
#           them. The scanner proves it sees on two fixtures: every early spelling is reported, and
#           the safe ones (a file grepped where it lies, a here-document, grep -c / -n, tail, an awk
#           that stops printing, `||`, a `while read` loop) are not.
#   axis 4  a RED gate reaches its own FAIL verdict under bash -eo pipefail: STATIC, no
#           assignment in a NOPIPE gate runs grep without `|| true` / `|| :` (fixtures: 5 failing,
#           7 safe — a guarded `{ grep … || true; } | awk` is safe, read as failing until 6.7.19;
#           an unguarded grep after `|| true;` still fails), nor in a GASSIGN file (found ending there;
#           its pipes are not axis 3's to judge); and pe_lockfileex_reroute.sh with _xflock_win's
#           negative-fd check deleted and embed_link_race_pe.sh with _embed_open's Windows arm renamed,
#           each run from a scratch root where every build fails, end with their own `FAIL: <gate>`
#           line naming that row.
#   axis 5  STATIC, over every shell gate under tests/gates and scripts/ (6.7.20): no assignment
#           runs `ps … -p <pid>` unguarded. The pid is a process the gate watches, which can end
#           between the gate's `kill -0` and the ps; ps then exits 1, and under pipefail the
#           assignment ends the gate with no verdict. `|| true` / `|| :` (or `{ ps … || true; } |`)
#           is safe. Fixtures: 2 failing, 3 safe (a whole-table `ps -eo` is not this shape).
# Mutation (6.7.22): _why printing the last lines only -> axis 1 RED (the fixture's far row is lost).
# Mutation (6.7.15): any gate's fix reverted (axis 2's `|| true` dropped, the census's
# `for-each-ref` back to `git tag … | head -1`, axis 5's `prc=0; ( … ) || prc=$?` back to
# `( … ); prc=$?`) -> RED here naming the gate, its rc and its last lines; 6.7.16: the
# agnos-crossbuild-gate.sh server-probe greps back to `echo "$sdis" | grep -q` -> RED (FAIL, rc 1);
# 6.7.17: embed_link_race_pe.sh's fnbody back behind `code "$1" |` -> RED (STOPPED, rc 141, no
# output); pe_lockfileex_reroute.sh's UnlockFileEx import check back to `objdump … | grep -qE` ->
# axis 3 RED naming the line; the scanner's grep-option test dropped -> axis 3 RED (the early
# fixture's grep rows unreported); lno's `|| :` dropped -> axis 4 RED (the mutant stops at
# `neg=$(lno …)`); a build's `|| true` dropped -> axis 4 RED (the mutant stops at that build).
# 6.7.18: each of the fifteen gates above back at its pre-fix text -> RED here, STOPPED, naming the
# gate and its rc (1, 2 or 141) — measured all fifteen at once.
# 6.7.19: seven more — aggregate_copy_assign_slots, f64_exp_infinite_argument (`"$T/p"; got=$?` on a
# probe that exits 42), tls_sigil_include_warning_free (grep -c's exit 1 on a zero count),
# io_write_all_never_short (a no-match grep in `$(… | grep | tr)`), coverage_corpus_and_failopen
# (sixteen `cmd; rcN=$?` of runs that fail by design), distlib_all_profiles (`check … "$?"` after a
# STALE --check) and distlib_check_full_compare (`run … | grep | head -1` on a STALE run) — each
# STOPPED here at its pre-fix text.
# 6.7.19: ws_close_socket_route.sh at its pre-fix text -> RED (axis 2 STOPPED, rc 141; axis 3 names
# its six early readers: the three `grep | head -3`, `--help | grep -q`, `sort | awk exit`,
# `objdump -p | awk exit`).
# 6.7.19: the nineteen above at their lane-base text (fd8b0f9f1) -> RED here, each STOPPED with its
# rc (measured all nineteen at once in a scratch root).
# 6.7.19: the four 6.7.19 gates at their pre-fix text (the lane base 9bbe2b32f, run directly as
# `bash -eo pipefail <gate>`) -> rc 42 / 1 / 1 / 1 with no verdict line: axis 2 reads each STOPPED.
# 6.7.19: simd_param_inline.sh at its pre-fix text (5732d8515) -> rc 1 with no verdict line (green
# compiler: stopped after axis 4; CYCC=/bin/false: no output at all): axis 2 reads it STOPPED.
# 6.7.19 (wave 2): the five above at their pre-fix text, and mutex_single_owner / freelist_agnos_mmap at
# their merged text (5732d8515), run in a scratch root -> RED here, each STOPPED with its rc (1 / 1 / 1 /
# 42 / 1, and 0 with an `OK` last line for the two).
# 6.7.19 (tidy review): fuzz_driver_record_without_shared_page.sh at its pre-fix text, run directly
# as `bash -eo pipefail <gate>` with CYCC a stand-in that refuses every build -> rc 1 and NO output, and
# with CYCC a wrapper that dies silently (exit 139) for CYRIUS_TARGET_AGNOS -> rc 1, last line `A1 — the
# harnesses compile for agnos:`; the fixed text reaches `FAIL: fuzz_driver_record_without_shared_page`
# on both (a red gate's own verdict; axis 2 reads its passing path).
# 6.7.19: fmt_continuation_contract.sh at its pre-fix text -> RED here (axis 2 STOPPED, rc 1).
# 6.7.19 (agree lane gate): build_log_informative.sh at its pre-fix text -> rc 1, no verdict, after row 4c (its
# `OUT=$(.. build src/bad.cyr ..)`, a build that fails by design); with build/cyrius a stand-in that prints OK and
# exits 0 it stopped at rc 42 (the 2b stub's `( .. ); STUB_RC=$?`) where the fixed text ends `FAIL: cyrius build's
# log is not informative`.
# 6.7.19 (wsproc, met): process_errno_constants_every_target.sh at its pre-fix text (9955f8054), run
# directly as `bash -eo pipefail <gate>` -> rc 120 and no verdict line (its passing probe exits 120):
# axis 2 reads it STOPPED.
# 6.7.20 (pathw lane gate, met): distlib_leaf_lookup_memory.sh STOPPED here once under load (rc 1, no
# output at all) and passed on the next run: its RSS sampler's `CUR=$(ps -o rss= -p "$DLPID" | awk …)`
# ran after distlib had ended (between `kill -0` and ps), ps exited 1 and pipefail ended the gate. Its
# ps is guarded now; axis 5 holds the shape. Mutation: the sampler line at its pre-fix text -> axis 5
# RED naming distlib_leaf_lookup_memory.sh:<line>; a `ps` shim that exits 1 first on PATH -> the
# pre-fix gate under bash -eo pipefail exits 1 with no output, the fixed one reaches PASS.
# 6.7.20 (fe lane gate, met): struct_duplicate_field.sh at its pre-fix text, run directly as `bash -eo pipefail
# <gate>` -> rc 1 and no verdict line after axis 2 (`bld`'s last command `[ -e <binary> ] && fail ..` returned 1 on
# the passing --strict row): axis 2 reads it STOPPED.
# 6.7.20: port_keeps_project_files.sh — new, written pipefail-safe, and listed so it stays so.
# 6.7.20 (met): port_language_arms.sh at its pre-fix text, run as `bash -eo pipefail <gate>` -> rc 1 and no
# verdict, stopped at axis 3: `leaked=$(grep -rli rust … | grep -v …)` finds nothing on the passing case
# (grep exits 1, pipefail fails the assignment); behind it, axis 4's refusals (`( port … ); check … "$?"`)
# exit 1 by design. Each is `|| true` / `rc=0; … || rc=$?` now.
# 6.7.20 (x86cg lane gate): loop_do_checked.sh and ir3_switch_dce.sh at their pre-fix text on the lane's
# codegen, run directly as `bash -eo pipefail <gate>` -> rc 1 with no verdict line (after A6 / at axis 3):
# axis 2 reads each STOPPED.
# 6.7.20 (pdecl lane gate, met): inline_replay_indirect_call_spill.sh and kmode_array_initializer_baked.sh at their
# lane-base text (22830e640), run directly as `bash -eo pipefail <gate>` -> rc 43 / rc 1 and NO output: the first's
# `"$D/$1.bin"; got=$?` on S1's passing run (exit 43), the second's `cmp -l` of the two images it compares (exit 1 on
# the difference it lists). Each is `x=0; cmd || x=$?` / `|| true` now; axis 2 reads each pre-fix text STOPPED.
# 6.7.20 (bfast lane gate, met): kmode_array_initializer_baked.sh at its pre-fix text, run directly as
# `bash -eo pipefail <gate>` -> rc 1 and NO output: its row's bare `cmp -l <test> <control> > …` exits 1 on
# the passing case (the images differ by design). Axis 2 reads it STOPPED.
# 6.7.20 (bfast lane gate, met): fork_shared_blocks_single_copy.sh at its pre-fix text read a FALSE RED under
# `bash -eo pipefail` on 2 of 3 runs ("the files whose code opens /proc/self/cmdline are ''"): its five
# `code FILE | grep -q` tests read a match as a miss whenever grep stopped before sed had written the file
# (SIGPIPE, rc 141). Each greps a file now (`has`); listed in GATES and NOPIPE, so axis 3 names any
# early reader that comes back. Mutation: the gate at its pre-fix text -> axis 3 RED naming its five lines and
# axis 4 its cmdline assignment (axis 2 alone is a race there: it read PASS on that run).
# 6.7.22 (walk lane gate, met): fork_flag_parity.sh at its pre-fix text -> axis 3 RED naming its 32 early readers and
# axis 4 its 26 grep assignments. Run as `bash -eo pipefail <gate>` with a `sed` first on PATH that writes 4 KiB
# at a time, it stops every time (rc 141, no output; 5 of 5); with one that pauses after its first 4 KiB it ends RED on
# the false kmorder row (5 of 5). The fixed text reaches PASS, 361 rows, under both.
# 6.7.22 (floors review, met): coverage_mode_corpus.sh's E3 looked up formats/protobuf.tcyr's number with an unguarded
# grep: with that test gone `-e` ended the gate before the row saying so, and before axes S and CC. check_gate_census.sh
# (its axis 6 victim) and release-gate.sh's list of the gates with a mutant had the shape too. In GASSIGN. Mutation:
# any of the three at its pre-fix text -> axis 4 RED naming the line.
# 6.8.0 (dist lane gate, met): distlib_profile_on_base.sh (new at 6.8.0) at its first text, run as `bash -eo pipefail
# <gate>` -> rc 1 and NO output: its `leaves` helper was `[ -f "$1" ] && grep … | sed …`, so the filed repro's base, which
# has no sidecar (the PASSING case), ended it at R1; behind that, a failing row's `diff … | head -8 | sed`, a `cp` of a
# bundle the failure left unwritten and its setup runs `run … distlib > /dev/null` stopped it before its verdict. Each
# is `|| true` / `|| :` / a file read (`showdiff`) now; axis 2 reads the first text STOPPED.
# Add a gate to GATES when its pipefail stop or false verdict is fixed. CHANGELOG [6.7.18]
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
NAME=gates_verdict_under_pipefail
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
command -v bash > /dev/null 2>&1 || { echo "SKIP: $NAME (no bash on PATH — the shell under test)"; exit 77; }

GATES="tests/gates/platform/syscall_xlat_generated.sh
tests/gates/toolchain/removed_symbol_census.sh
tests/gates/toolchain/stdlib_modules_self_sufficient.sh
tests/gates/platform/io_rdwr_agnos.sh
tests/gates/toolchain/gates_read_only_the_tree.sh
scripts/agnos-crossbuild-gate.sh
tests/gates/frontend/redefinition_layout_and_enum_over_var.sh
tests/gates/toolchain/cli_temp_dir_no_leak.sh
tests/gates/toolchain/embed_link_race_pe.sh
tests/gates/platform/pe_lockfileex_reroute.sh
tests/gates/platform/pe_reroute_failure_errno.sh
tests/gates/frontend/stack_enum_closure_return_scope.sh
tests/gates/frontend/stack_enum_mixed_return_warning.sh
tests/gates/frontend/coroutine_midbody_suspend.sh
tests/gates/toolchain/build_temp_source_write_checked.sh
tests/gates/toolchain/cbt_no_shared_tmp_paths.sh
tests/gates/toolchain/cyrius_soak_describes_failures.sh
tests/gates/toolchain/deps_git_cache_verified.sh
tests/gates/toolchain/deps_lock_new_leaf_locked.sh
tests/gates/toolchain/distlib_bundle_selfcheck.sh
tests/gates/toolchain/install_gates_ship_the_checksum.sh
tests/gates/toolchain/scaffold_verb_discovery.sh
tests/gates/toolchain/stdlib_key_scan_quoted.sh
tests/gates/toolchain/test_runner_bounded.sh
tests/gates/toolchain/check_driver_bounded.sh
tests/gates/toolchain/check_driver_dies_with_check_sh.sh
tests/gates/toolchain/check_driver_requires_summary.sh
tests/gates/toolchain/check_sh_targeted_path_cleans_up.sh
tests/gates/toolchain/tracked_paths_portable.sh
tests/gates/codegen/aggregate_copy_assign_slots.sh
tests/gates/codegen/f64_exp_infinite_argument.sh
tests/gates/diagnostics/tls_sigil_include_warning_free.sh
tests/gates/toolchain/io_write_all_never_short.sh
tests/gates/toolchain/coverage_corpus_and_failopen.sh
tests/gates/toolchain/distlib_all_profiles.sh
tests/gates/toolchain/distlib_check_full_compare.sh
tests/gates/platform/ws_close_socket_route.sh
tests/gates/frontend/include_dir_resolution.sh
tests/gates/memory/freelist_thread_safe.sh
tests/gates/diagnostics/defer_misuse_refused.sh
tests/gates/toolchain/cli_path_reporting_leftovers.sh
tests/gates/memory/stdlib_alloc_checked_census.sh
tests/gates/platform/exit_group_wrapper.sh
tests/gates/codegen/wholeprogram_nop_compaction.sh
tests/gates/platform/agnos_peer_fake_kernel.sh
tests/gates/toolchain/distlib_leaf_lookup_memory.sh
tests/gates/concurrency/mutex_single_owner.sh
tests/gates/codegen/decode_len_coverage.sh
tests/gates/codegen/simd_param_inline_reach.sh
tests/gates/memory/alloc_reset_default_allocator.sh
tests/gates/memory/freelist_agnos_mmap.sh
tests/gates/codegen/emitelf_obj_scratch_derived.sh
tests/gates/platform/object_mode_non_elf_refused.sh
tests/gates/codegen/simd_param_inline.sh
tests/gates/concurrency/thread_join_single_load.sh
tests/gates/toolchain/fmt_continuation_contract.sh
tests/gates/diagnostics/dead_static_hint_every_backend.sh
tests/gates/diagnostics/truncated_input_terminates.sh
tests/gates/toolchain/fuzz_driver_record_without_shared_page.sh
tests/gates/toolchain/build_log_informative.sh
tests/gates/platform/process_errno_constants_every_target.sh
tests/gates/frontend/struct_duplicate_field.sh
tests/gates/toolchain/port_keeps_project_files.sh
tests/gates/toolchain/port_language_arms.sh
tests/gates/frontend/loop_do_checked.sh
tests/gates/ir-opt/ir3_switch_dce.sh
tests/gates/codegen/inline_replay_indirect_call_spill.sh
tests/gates/platform/kmode_array_initializer_baked.sh
tests/gates/toolchain/fork_shared_blocks_single_copy.sh
tests/gates/toolchain/fork_flag_parity.sh
tests/gates/toolchain/distlib_profile_on_base.sh"

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# _verdict <rc> <out>: PASS (rc 0, last line PASS…), SKIP (rc 77, last line SKIP…), FAIL (a FAIL
# line was printed — a verdict, if a red one), else STOPPED (no verdict at all).
_verdict() {
    _last=$(grep -v '^[[:space:]]*$' "$2" | tail -1 || true)
    case "$1:$_last" in
        0:PASS*) echo PASS ;;
        77:SKIP*) echo SKIP ;;
        *) if grep -q '^FAIL' "$2"; then echo FAIL; else echo STOPPED; fi ;;
    esac
}

# _why <out>: what a gate that did not pass said — its FAIL rows wherever they are (the first 8, with their
# line numbers), then its last lines. ⛔ The last lines alone lost the row: agnos_peer_fake_kernel.sh went
# red once in this pool and green in every rerun, and the log held only its closing count. CHANGELOG [6.7.22]
_why() {
    grep -n '^[[:space:]]*FAIL' "$1" > "$D/why.rows" || true
    sed -n '1,8s/^/        /p' "$D/why.rows"
    tail -6 "$1" | sed 's/^/        /' || true
}

# ── axis 1: the checker tells a stop from a verdict ─────────────────────────────────────
printf '#!/bin/sh\nn=$(grep -c zzz /dev/null)\necho "PASS: fx_grep $n"\n' > "$D/fx_grep.sh"
printf '#!/bin/sh\nt=$(yes | head -1)\necho "PASS: fx_pipe $t"\n' > "$D/fx_pipe.sh"
printf '#!/bin/sh\nn=$(grep -c zzz /dev/null || true)\necho "PASS: fx_ok $n"\n' > "$D/fx_ok.sh"
for fx in fx_grep:STOPPED fx_pipe:STOPPED fx_ok:PASS; do
    f=${fx%%:*}; want=${fx#*:}
    frc=0; bash -eo pipefail "$D/$f.sh" > "$D/$f.out" 2>&1 || frc=$?
    got=$(_verdict "$frc" "$D/$f.out")
    [ "$got" = "$want" ] || _fail "axis 1: fixture $f read as $got (rc $frc), want $want — the checker cannot see a stop"
done
{ echo "  FAIL: the row that failed"; for i in 1 2 3 4 5 6 7 8; do echo "  ok: row $i"; done; echo "FAIL: fx_far — 1 failed"; } > "$D/fx_far.out"
_why "$D/fx_far.out" > "$D/fx_far.why"
grep -q 'FAIL: the row that failed' "$D/fx_far.why" || _fail "axis 1: a FAIL row ten lines above a gate's end is not in the report"
grep -q 'ok: row 8' "$D/fx_far.why" || _fail "axis 1: a red gate's last lines are not in the report"
[ "$FAILS" = 0 ] && echo "  ok: axis 1: a zero-count grep -c and a SIGPIPE'd pipe read as STOPPED, the || true spelling as PASS; a red gate's FAIL rows are reported"

# ── axis 2: each listed gate reaches its verdict under bash -eo pipefail ────────────────
# The gates run side by side in a BOUNDED pool — check.sh's own worker rule (CYRIUS_CHECK_JOBS, else
# half the online CPUs, capped at 8), not one process per listed gate — and a gate marked
# `# check: serial` (a timing measurement check.sh runs alone) runs after the pool, alone, as check.sh
# runs it. Each one's rc lands in its own file, and every PID is waited on. CHANGELOG [6.7.18]
_jobs() {
    _j="${CYRIUS_CHECK_JOBS:-}"
    if [ -z "$_j" ]; then
        _j=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
        case "$_j" in ''|*[!0-9]*) _j=2 ;; esac
        _j=$((_j / 2))
        if [ "$_j" -gt 8 ]; then _j=8; fi
    fi
    case "$_j" in ''|*[!0-9]*|0) _j=1 ;; esac
    echo "$_j"
}
_running() {  # how many started pool gates have not written their rc yet
    _r=0
    for _n in $STARTED; do
        if [ ! -f "$D/gate$_n.rc" ]; then _r=$((_r + 1)); fi
    done
    echo "$_r"
}
_run_one() {  # $1 = N, $2 = gate
    grc=0; bash -eo pipefail "$2" > "$D/gate$1.out" 2>&1 < /dev/null || grc=$?; echo "$grc" > "$D/gate$1.rc"
}
JOBS=$(_jobs)
N=0; PIDS=""; STARTED=""; : > "$D/serial.list"
for g in $GATES; do
    N=$((N + 1))
    [ -f "$g" ] || continue
    if grep -q '^# check: serial' "$g"; then echo "$N $g" >> "$D/serial.list"; continue; fi
    while [ "$(_running)" -ge "$JOBS" ]; do sleep 0.2; done
    _run_one "$N" "$g" &
    PIDS="$PIDS $!"; STARTED="$STARTED $N"
done
for p in $PIDS; do wait "$p" || true; done
while read -r n g; do _run_one "$n" "$g"; done < "$D/serial.list"
N=0
for g in $GATES; do
    N=$((N + 1))
    if [ ! -f "$g" ]; then _fail "axis 2: $g is listed but missing"; continue; fi
    o="$D/gate$N.out"
    grc=$(cat "$D/gate$N.rc" 2>/dev/null || true)
    [ -n "$grc" ] || grc="(no status)"
    got=$(_verdict "$grc" "$o")
    case "$got" in
        PASS) echo "  ok: axis 2: $g — PASS under bash -eo pipefail" ;;
        SKIP) echo "  SKIP: axis 2: $g, under bash -eo pipefail, by name: $(tail -1 "$o")"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)) ;;
        *)
            _fail "axis 2: under bash -eo pipefail $g exited $grc with $got (want PASS); its FAIL rows and last lines:"
            _why "$o"
            [ -s "$o" ] || echo "        (no output at all)"
            ;;
    esac
done
[ "$N" -ge 3 ] || _fail "axis 2: only $N gates listed (floor 3) — the list was emptied"

# ── axis 3: no early-exiting reader below a pipe in the NOPIPE gates ────────────────────
NOPIPE="tests/gates/toolchain/embed_link_race_pe.sh
tests/gates/platform/pe_lockfileex_reroute.sh
tests/gates/platform/pe_reroute_failure_errno.sh
tests/gates/platform/ws_close_socket_route.sh
tests/gates/toolchain/fmt_continuation_contract.sh
tests/gates/toolchain/fork_shared_blocks_single_copy.sh
tests/gates/toolchain/fork_flag_parity.sh"
# _early FILE: "LINE: text" for each command line with a reader below a single `|` that can stop
# before its input ends.
_early() {
    awk '
    function word_after(s, i,    t) { t = substr(s, i); sub(/^[[:space:]]+/, "", t); return t }
    function script(t,    a, b, n, k, w) {   # the first single-quoted script, else the first operand
        a = index(t, "\047")
        if (a > 0) { b = index(substr(t, a + 1), "\047"); if (b > 0) return substr(t, a + 1, b - 1) }
        n = split(t, w, /[[:space:]]+/)
        for (k = 1; k <= n; k++) if (w[k] != "" && substr(w[k], 1, 1) != "-") return w[k]
        return ""
    }
    function early(t,    cmd, rest, n, k, tok) {
        if (!match(t, /^[A-Za-z_][A-Za-z_0-9]*/)) return 0
        cmd = substr(t, 1, RLENGTH); rest = substr(t, RLENGTH + 1)
        if (cmd == "head" || cmd == "read" || cmd == "cmp" || cmd == "line") return 1
        if (cmd == "grep") {
            n = split(rest, tok, /[[:space:]]+/)
            for (k = 1; k <= n; k++) {
                if (tok[k] == "") continue
                if (substr(tok[k], 1, 1) != "-") break
                if (tok[k] ~ /^-[A-Za-z0-9]*[qlLm]/ || tok[k] ~ /^--(quiet|silent|max-count|files-with)/) return 1
            }
            return 0
        }
        if (cmd == "awk") return script(rest) ~ /(^|[^A-Za-z_0-9])exit([^A-Za-z_0-9]|$)/
        if (cmd == "sed") return script(rest) ~ /(^|[;{}[:space:]0-9$\/])[qQ][0-9]*[[:space:]]*($|[;}])/
        return 0
    }
    !cont && /^[[:space:]]*#/ { next }
    {
        if (!cont) { start = FNR; buf = "" }
        if ($0 ~ /\\$/) { buf = buf substr($0, 1, length($0) - 1) " "; cont = 1; next }
        buf = buf $0; cont = 0
        L = length(buf)
        for (i = 1; i <= L; i++) {
            if (substr(buf, i, 1) != "|") continue
            if (i > 1 && substr(buf, i - 1, 1) == "|") continue
            if (i < L && substr(buf, i + 1, 1) == "|") continue
            if (early(word_after(buf, i + 1))) { printf "%d: %s\n", start, buf; break }
        }
    }' "$1"
}
# The scanner sees: each of the 15 early spellings (one command line each) is reported ...
cat > "$D/early.fx" <<'XEOF'
x=$(printf '%s\n' "$b" | grep -q 'p')
printf '%s\n' "$b" | grep -qE 'p' || bad x
objdump -p f | grep -E -q 'p'
tr -d '\r' < f | grep -m6 'FAIL:' | sed 's/^/ /'
cat f | grep -m 2 '^error'
cat f | grep -l x
cat f | grep --quiet x
a=$(printf '%s\n' "$b" | grep -n 'p' | head -1 | cut -d: -f1)
awk '{ print }' f \
    | awk '/x/ { print; exit }'
yes | sed 1q
yes | sed -n '/x/{p;q}'
cmd | read v
cmd | cmp -s - f
bad "it reads: $(cat a b | grep -m2 '^error' | tr '\n' ' ')"
yes | sed -n 5q
XEOF
# ... and none of the safe ones is.
cat > "$D/safe.fx" <<'XEOF'
grep -q 'p' f
grep -m6 'FAIL:' f | tr -d '\r' | sed 's/^/ /'
n=$(printf '%s\n' "$b" | grep -c 'p' || true)
x=$(tr -d '\r' < f | sed -n 's/^\([0-9][0-9]*\) passed, \([0-9][0-9]*\) failed.*/\1 \2/p' | tail -1)
fnbody "$1" | awk 'w < 2 && /^#ifdef/ { w = 1; next } w == 1 { print; w = 2 }'
awk '/^fn x\(/ { s = 1 } s == 1 { print } s == 1 && /^}/ { exit }' "$IO" \
    | awk 'w == 1 { print }'
cmd || head -1 f
printf '%s' "$x" | tr -s ' '
cmd | while read l; do :; done
    # a comment | grep -q x
awk '/^error/ && n++ < 2' f1 f2 | tr '\n' ' '
    grep -n -m1 -e "$2" <<EOF | cut -d: -f1
od -An -v -tx4 -w4 f | tr -d ' ' > g
BEGIN { np = split("^cmp +\\$0x2,%rax|^ja |G|^cmp +\\$0x1,%rax", pat, "|") }
XEOF
f3=$FAILS
ne=$(_early "$D/early.fx" | wc -l | tr -d ' ')
[ "$ne" = 15 ] || _fail "axis 3: the scanner reports $ne of the fixture's 15 early readers (the lines it saw: $(_early "$D/early.fx" | cut -d: -f1 | tr '\n' ' ')) — it is blind to the rest"
if [ -n "$(_early "$D/safe.fx")" ]; then
    _fail "axis 3: the scanner reports a safe spelling: $(_early "$D/safe.fx" | tr '\n' ' ')"
fi
ng=0
for g in $NOPIPE; do
    ng=$((ng + 1))
    if [ ! -f "$g" ]; then _fail "axis 3: $g is listed but missing"; continue; fi
    _early "$g" > "$D/early.out"
    if [ -s "$D/early.out" ]; then
        _fail "axis 3: $g has a reader below a pipe that can stop before its input ends (its writer dies of SIGPIPE, which pipefail reads as the pipeline failing):"
        sed 's/^/        /' "$D/early.out"
    fi
done
[ "$ng" -ge 3 ] || _fail "axis 3: only $ng gates listed in NOPIPE (floor 3)"
[ "$FAILS" = "$f3" ] && echo "  ok: axis 3: no early-exiting reader below a pipe in the $ng NOPIPE gates (the scanner reports all 15 early spellings and none of the safe ones)"

# ── axis 4: a RED gate reaches its own FAIL verdict under bash -eo pipefail ─────────────
# Axis 2 runs the passing path only. A failure path meets `-e` too: a grep assignment that finds
# nothing, a build that fails, an empty FAIL listing ended the gate before the row naming the
# failure — red, but with no FAIL line. (a) STATIC over NOPIPE: an assignment from a command
# substitution that runs grep ends `|| true` or `|| :`. (b) Two mutants run under bash -eo pipefail
# in a scratch root holding only what their static axes read (so every build there fails), and each
# must reach its own last line `FAIL: <gate>` with the mutated row named.
_grep_assign() {  # $1 = a shell file -> "LINE: text" for each grep assignment that can fail
    awk '
    !cont && /^[[:space:]]*#/ { next }
    {
        if (!cont) { start = FNR; buf = "" }
        if ($0 ~ /\\$/) { buf = buf substr($0, 1, length($0) - 1) " "; cont = 1; next }
        buf = buf $0; cont = 0
        if (buf !~ /^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z_0-9]*=\$\(/) next
        if (buf !~ /(^|[|(;&[:space:]])grep([[:space:]]|$)/) next
        if (buf ~ /\|\|[[:space:]]*(true|:)([[:space:])]|;[[:space:]]*}|$)/) next
        printf "%d: %s\n", start, buf
    }' "$1"
}
cat > "$D/gassign.fx" <<'XEOF'
n=$(grep -c x f)
x=$(printf '%s\n' "$b" | grep -n y | cut -d: -f1)
w=$(grep -A2 'p' <<EOF
    export Z=$(grep q f)
x=$(grep a f || true; grep b g)
XEOF
cat > "$D/gsafe.fx" <<'XEOF'
n=$(grep -c x f || true)
F=$(grep -o y f | tr '\n' ' ' || true)
w=$(grep -A2 'p' <<EOF || true
s=$(awk '{ print }' f)
if x=$(grep a f); then :; fi
nsym=$(printf '%s\n' "$s" | grep -c 'syscall(61502,' || :)
n=$({ grep -cE 'x' a b 2>/dev/null || true; } | awk -F: '{ s += $2 } END { print s + 0 }')
XEOF
f4=$FAILS
na=$(_grep_assign "$D/gassign.fx" | wc -l | tr -d ' ')
[ "$na" = 5 ] || _fail "axis 4: the assignment scanner reports $na of the fixture's 5 failing grep assignments"
if [ -n "$(_grep_assign "$D/gsafe.fx")" ]; then
    _fail "axis 4: the assignment scanner reports a safe spelling: $(_grep_assign "$D/gsafe.fx" | tr '\n' ' ')"
fi
GASSIGN="tests/gates/memory/coverage_mode_corpus.sh
tests/gates/toolchain/check_gate_census.sh
scripts/release-gate.sh"
for g in $NOPIPE $GASSIGN; do
    if [ ! -f "$g" ]; then _fail "axis 4: $g is listed but missing"; continue; fi
    _grep_assign "$g" > "$D/gassign.out"
    if [ -s "$D/gassign.out" ]; then
        _fail "axis 4: $g assigns a grep's output with no \`|| true\` (with nothing found, \`-e\` ends the gate there):"
        sed 's/^/        /' "$D/gassign.out"
    fi
done
# _mutant <name> <gate path> <mutated row's text>: run the scratch root's copy of the gate. Its root holds
# tests/gates/gate.inc too: a gate that sources it stopped at that line with no verdict. CHANGELOG [6.7.22]
_mutant() {
    mkdir -p "$D/m_$1/tests/gates" && cp tests/gates/gate.inc "$D/m_$1/tests/gates/"
    mrc=0
    CYCC="${CYCC:-$ROOT/build/cycc}" bash -eo pipefail "$D/m_$1/$2" > "$D/m_$1.out" 2>&1 < /dev/null || mrc=$?
    mlast=$(grep -v '^[[:space:]]*$' "$D/m_$1.out" | tail -1 || true)
    case "$mrc:$mlast" in
        "1:FAIL: $1"*) ;;
        *) _fail "axis 4: the mutant $1 under bash -eo pipefail exited $mrc without its own verdict (last line: '$mlast')"; return 0 ;;
    esac
    grep -qF "$3" "$D/m_$1.out" || _fail "axis 4: the mutant $1 reached FAIL but never named the mutated row ('$3')"
}
L4="$D/m_pe_lockfileex_reroute"
mkdir -p "$L4/tests/gates/platform" "$L4/lib" "$L4/tests/tcyr/crossos"
cp tests/gates/platform/pe_lockfileex_reroute.sh "$L4/tests/gates/platform/"
grep -vF 'if (fd < 0) { return 0 - 9; }' lib/io.cyr > "$L4/lib/io.cyr" || true
printf 'not cyrius\n' > "$L4/tests/tcyr/crossos/xflock_two_handle.tcyr"
printf 'not cyrius\n' > "$L4/tests/tcyr/crossos/xflock_relock_keeps_lock.tcyr"
_mutant pe_lockfileex_reroute tests/gates/platform/pe_lockfileex_reroute.sh \
    'axis 4: _xflock_win does not answer a negative fd -9 before its first lock call'
E4="$D/m_embed_link_race_pe"
mkdir -p "$E4/tests/gates/toolchain" "$E4/cbt" "$E4/lib" "$E4/tests/tcyr/crossos"
cp tests/gates/toolchain/embed_link_race_pe.sh "$E4/tests/gates/toolchain/"
cp lib/fs_win.cyr "$E4/lib/"
awk 'index($0, "fn _embed_open(") == 1 { s = 1 }
     s == 1 && $0 == "    #ifdef CYRIUS_TARGET_WIN" { $0 = "    #ifdef MUTANT_CYRIUS_TARGET_WIN" }
     { print } s == 1 && /^}/ { s = 0 }' cbt/manifest.cyr > "$E4/cbt/manifest.cyr"
printf 'not cyrius\n' > "$E4/tests/tcyr/crossos/embed_open_under_root.tcyr"
_mutant embed_link_race_pe tests/gates/toolchain/embed_link_race_pe.sh \
    "axis 4: _embed_open's CYRIUS_TARGET_WIN arm does not return _embed_open_win(path, fl)"
[ "$FAILS" = "$f4" ] && echo "  ok: axis 4: no grep assignment can end a NOPIPE or GASSIGN gate; two mutants reach their own FAIL verdict under bash -eo pipefail, naming the mutated row"

# ── axis 5: no unguarded `ps -p <pid>` assignment in any shell gate (6.7.20) ───────────────
# A gate that samples or inspects a process it started can run ps after that process ended; ps
# then exits 1 and, under pipefail, the assignment ends the gate with no verdict — a flake that
# load makes likelier (distlib_leaf_lookup_memory.sh, 6.7.20).
_ps_assign() {  # $1 = a shell file -> "LINE: text" for each `ps … -p` assignment that can fail
    awk '
    !cont && /^[[:space:]]*#/ { next }
    {
        if (!cont) { start = FNR; buf = "" }
        if ($0 ~ /\\$/) { buf = buf substr($0, 1, length($0) - 1) " "; cont = 1; next }
        buf = buf $0; cont = 0
        if (buf !~ /^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z_0-9]*=\$\(/) next
        if (buf !~ /(^|[|({;&[:space:]])ps[[:space:]][^|]*-p[[:space:]]/) next
        if (buf ~ /\|\|[[:space:]]*(true|:)([[:space:])]|;[[:space:]]*}|$)/) next
        printf "%d: %s\n", start, buf
    }' "$1"
}
cat > "$D/pfail.fx" <<'XEOF'
c=$(ps -o rss= -p "$P" 2>/dev/null | awk '{s+=$1} END{print s+0}')
g=$(ps -o pgid= -p "$C" | tr -d ' ')
XEOF
cat > "$D/psafe.fx" <<'XEOF'
c=$({ ps -o rss= -p "$P" 2>/dev/null || true; } | awk '{s+=$1} END{print s+0}')
g=$(ps -o pgid= -p "$C" 2>/dev/null | tr -d ' ' || true)
a=$(ps -eo pid=,ppid= | awk '{print $1}')
XEOF
f5=$FAILS
np=$(_ps_assign "$D/pfail.fx" | wc -l | tr -d ' ')
[ "$np" = 2 ] || _fail "axis 5: the ps scanner reports $np of the fixture's 2 failing ps assignments"
if [ -n "$(_ps_assign "$D/psafe.fx")" ]; then
    _fail "axis 5: the ps scanner reports a safe spelling: $(_ps_assign "$D/psafe.fx" | tr '\n' ' ')"
fi
nps=0
for g in $(find tests/gates scripts -name '*.sh' | sort); do
    [ "$g" = "tests/gates/toolchain/$NAME.sh" ] && continue    # its failing fixtures are here-document data
    nps=$((nps + 1))
    _ps_assign "$g" > "$D/passign.out"
    if [ -s "$D/passign.out" ]; then
        _fail "axis 5: $g assigns \`ps -p\`'s output with no \`|| true\` (a pid gone by then ends the gate under -e):"
        sed 's/^/        /' "$D/passign.out"
    fi
done
[ "$nps" -ge 100 ] || _fail "axis 5: only $nps shell files scanned (floor 100) — the walk found too few"
[ "$FAILS" = "$f5" ] && echo "  ok: axis 5: no shell gate assigns an unguarded \`ps -p\` ($nps files scanned)"

if [ "$FAILS" != 0 ]; then echo "FAIL: $NAME ($FAILS)"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME ($N gates reach their verdict under bash -eo pipefail; the checker tells a stop from a verdict; no early-exiting reader below a pipe in the $ng NOPIPE gates; a red one reaches its own FAIL verdict; no unguarded ps -p assignment in $nps shell files)"
