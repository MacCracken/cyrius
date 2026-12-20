# Three small refactors the 6.7.x closeout could not take: each changes the compiler's bytes — open (refactor)

**Status:** 🔴 **OPEN**, measured on 6.7.23 (`9499af48f`), x86_64, 2026-12-19.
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
