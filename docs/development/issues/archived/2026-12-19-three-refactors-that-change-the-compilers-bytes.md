# Three small refactors the 6.7.x closeout could not take: each changes the compiler's bytes — open (refactor) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane base, wave 1, and lane tparam, wave 2. **The `#assert` hole refactor 2's check found:** BS-2, commit `360181589`, with the review fixes `f1c9b7761` and `4bff95c5b`. Pass 1's walk after the first top-level statement gets arms for `#assert` and `#pe_import(..)`, so a file with a `;`-less one there behaves as it does with the `;` (the user's D4, 2026-12-20, "Fix it"; `#pe_import` goes beyond D4's text as the same defect): the by-value 24-byte struct call that crashed (SIGSEGV on Linux and macOS, 0xC0000005 on Windows) gives 24, a call with too few arguments is refused, and an `: f64` result, a `_str` overload, `#deprecated`, defaults and explicit generics behave as with the `;`; 1,783 sources unchanged. **Refactor 2:** `_vis_defer` and `_vis_report_late` stay, with rows that reach the late report, the acceptance's other arm: a refused program, a statement missing its `;` above a private fn (private_forward_reference.sh axis 4 `late`, diag_location_eof_and_tail_private.sh P7). **Refactor 1:** BS-4, commit `3fd49864a`, with the review fix `dc0f5a071`: one `_fatal_exit(code)` in the new leaf lib/fatal.cyr, called by the nine target-neutral aborts — the filing's eight and arena_alloc's ARENA_FULL_ABORT, which printed and returned 0 on agnos and now exits 70 there. Not `sys_exit`: lib/alloc.cyr includes lib/syscalls.cyr on agnos only, it adds 16,480 B to a lib/result.cyr-only program, and cybs refuses its `const` from lib/vec.cyr. The agent default a5 keeps the five per-target allocator backends' own exits, listed in the leaf and pinned by the census. lib/result.cyr alone 41,856 B before and after; no hot-path instruction of the vec / map / str benches changed. **Refactor 3:** blocked in lane base (BS-3, `98f809d30`): the premise held only for a type parameter spelled like a struct, union or enum; one spelled like a builtin type kept its spelling, and without the clear an `#inline` body read the caller's binding (`sizeof(i32)` 2 for 4) where 1,783 sources showed nothing, so the lane added four regression rows and restored the mutant `callers_types_seen`. Lane tparam lands it, `25fdfedcd`, after the agent default a14 hides a builtin-spelled type parameter (`e52fc93a8`): 1,794 sources the same on x86_64 and the aarch64 cross. Three gates BS-4 moved were fixed (BS-6 – BS-8, with BS-6r and BS-8r). **Premises corrected:** "No program behaves wrongly" did not hold (the hole crashed valid code; the arena's abort failed open on agnos), lib/alloc.cyr includes lib/syscalls.cyr on agnos only, and `_vis_report_late` is not dead. Fixpoint and seed-derive OK in both lanes; the integration rebuilt both tracked compilers. Not closed by the lanes: "no bench row slower beyond its spread", whose timing is the integration's quiet-box run. Rows: tests/tcyr/crossos/forward_ref_abi_binding.tcyr (+10), private_forward_reference.sh axis 4 and diag P7 (mutants `assert_arm_gone`, `pe_arm_gone`, `late_report_off`, `late_at_cursor`, `late_no_excerpt`), tests/gates/stdlib/fatal_exit_one_definition.sh, tests/tcyr/crossos/fatal_exit_codes.tcyr, tests/data/mutants/fatal.txt, tests/tcyr/crossos/inline_body_names.tcyr (+4), derive_accessors_inlined.sh's `callers_types_seen` and tparam_builtin_spelling_hidden.sh. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🔴 **OPEN**, measured on 6.7.23 (`9499af48f`), x86_64, 2026-12-19.
**Placement:** 6.8.0 — its first patch (a closeout refactor lands only when the compiler stays byte-identical, else it is the
next minor's first patch: CLAUDE.md, *Closeout Pass*; base lane, wave 1: refactor 2 with the #assert hole it found in unit A2,
refactor 3 in A3, refactor 1 in A4; placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Decision (user, 2026-12-20, at the 6.8.0 open):** D4 — Fix it.
**Discovered:** 2026-12-19, by the 6.7.x closeout's refactor and dead-code passes.
**Severity:** Low. No program behaves wrongly; each is a second copy of one rule, or a guard nothing needs.

## 1. One fatal exit for agnos and everything else

Seven functions carry the same two arms, `syscall(0, n)` under `CYRIUS_TARGET_AGNOS` and `syscall(60, n)` elsewhere: `_vec_die`
(lib/vec.cyr), `_hm_die` (lib/hashmap.cyr), `_sb_die` (lib/str.cyr), `_tagged_die` (lib/tagged.cyr), `_overflow_die`
(lib/overflow.cyr), `_bounds_fail` and `_bounds_neg` (lib/bounds.cyr); `result_unwrap` (lib/result.cyr) has them inline. The
comments that keep them raw ("vec.cyr is deliberately syscalls.cyr-free") are out of date for vec, str and hashmap: lib/alloc.cyr,
which each includes, includes lib/syscalls.cyr, whose `sys_exit(code)` is this function on every target. This was P6 of the 6.7.x stdlib
pass. lib/vec.cyr is in the compiler. The other half of P6, hashmap_fast's copy of `hash_str`, shipped in the closeout.

⚠ result, tagged, bounds and overflow do not include lib/syscalls.cyr today. Measure what including it adds to a program that has
none of it, or keep the two arms in one leaf they all include.

## 2. `_vis_report_late` looks dead

src/frontend/parse/fn/call.cyr:378 reports a `private` call whose callee had no owner when the call was parsed. Pass 1 stamps every
definition since 6.6.5. 6.7.22's lane gmisc built a compiler that aborts there: the 19 gates that name the error passed, and the 3
corpus files with a `private` line did not reach it. Not proven unreachable. If it is, `_vis_defer` and its vec go with it.

## 3. `_tp_clear(S)` in `_inl_body` guards nothing any more

src/frontend/parse/fn/inline.cyr:934 clears the caller's type-parameter bindings before an inlined body is parsed. Since a type
parameter hides a type of its name by a spelling of its own (6.7.23's a16, `_tpn_fold`), a body cannot name one of the caller's:
without the call, 1,270 of 1,270 sources compile to the same bytes and messages (6.7.23's integration, `c0e8e3dbc`).

## Acceptance

- One definition of the fatal exit; `checked_overflow_exit.tcyr`, the vec / map / builder abort tests and the agnos cross-build
  gate green; no bench row slower beyond its spread; the size of a program that includes lib/result.cyr alone recorded before and after.
- `_vis_report_late` removed with a proof that no program reaches it, or a row that does.
- `_tp_clear` in `_inl_body` removed with the same differential on the tree of that day.
- Fixpoint, seed-derive, both tracked compilers.
