# Fold yantra: `yantra_exit(code)` is a raw `syscall(60, code)`, which fails open on agnos — the program runs on past its exit — RESOLVED

> ✅ **RESOLVED in v6.8.0** (yantra 1.3.2, tagged by the user 2026-12-20 and refolded at `f70f3527b`, byte-identical to `cyrius distlib` at yantra `dbf9a3a` (pin 6.7.24; sibci green), with docs/ecosystem.md's row moved; and lane tparam's TP-4, commit `e83aa074e`. Agent default a8 (the coordinator's, 2026-12-20): fixed at yantra's source — `yantra_exit` ends through `sys_exit_group`, which lib/syscalls_x86_64_agnos.cyr lowers to agnos's exit#0. The filed reproduction, verbatim, traces `sc 0 5`, `exit 5` under the fake agnos kernel (1.3.1: `sc 60 5`, `sc 0 11`, `exit 11`). Row: tests/gates/stdlib/fatal_exit_one_definition.sh axis A `A yantra` (`yantra_exit(7)` then a raw agnos exit 11: the last call is `sc 0 7` and the run exits 7; RED on 1.3.1's bytes), mutant `yantra_raw_exit`; folds_agnos_parity.sh 13 of 13. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the base lane's head (l680-base), lib/yantra.cyr = yantra 1.3.1.
**Placement:** 6.8.0 — found by the 6.8.0 base review; every find stays in this release, resolved by yantra 1.3.2 (tagged by the user) and lane tparam, unit Y1 (agent default a8) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 base review of unit A4 (refactor 1, one fatal exit). Not caused by the lane.
**Severity:** Medium (an exit that returns: a silent fail-open in a folded stdlib that supports agnos).
**Fold:** yantra — the fix is made in the source repo (`~/Repos/yantra`), released as a patch, its dist regenerated and
re-vendored byte-identical (CLAUDE.md: fix the SOURCE repo, not the fold). Not editable in `lib/` in place.

## Reproduction

```sh
printf 'include "lib/yantra.cyr"\nyantra_exit(5);\nsyscall(0, 11);\n' > yx.cyr
CYRIUS_TARGET_AGNOS=1 ./build/cycc < yx.cyr > yx && chmod +x yx
./build/cycc < tests/fixtures/agnos_sctrace.cyr > sct && chmod +x sct
./sct ./yx cli
```

The fake agnos kernel's trace: `sc 60 5`, then `sc 0 11`, `exit 11` — `yantra_exit(5)` returned and the program ran on
to its next statement. Wanted: `sc 0 5`, `exit 5`.

## Cause

lib/yantra.cyr:3678-3682 (yantra 1.3.1, a distlib bundle):

```cyrius
fn yantra_exit(code): i64 {
    yantra_teardown_all();
    syscall(60, code);
    return code;
}
```

On agnos syscall 60 is SYS_WINSIZE, not exit (agnos's exit is 0), so the call answers and returns. yantra supports
agnos explicitly (its `#ifdef CYRIUS_TARGET_AGNOS` arms at lib/yantra.cyr:231-259). The same root cause as the arena's
ARENA_FULL_ABORT, which 6.8.0's A4 fixed in first-party lib/ (lib/fatal.cyr's `_fatal_exit`); A4's census
(tests/gates/stdlib/fatal_exit_one_definition.sh axis B) skips folds by their distlib header, so it does not see this.

## Acceptance

yantra releases a patch whose `yantra_exit` ends the process on agnos (an agnos arm `syscall(0, code)` beside the
`#ifndef` one's 60, or lib/fatal.cyr's `_fatal_exit` if yantra's cyrius floor moves to 6.8.0); its CI (sibci, isolated)
green; lib/yantra.cyr re-vendored byte-identical and docs/ecosystem.md's row moved; the repro above traces `sc 0 5`,
`exit 5`; a row that runs it under the fake kernel (in yantra's own tests, or beside
fatal_exit_one_definition.sh axis A); folds_agnos_parity green.
