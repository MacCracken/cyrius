# A constant `if` condition is tested at run time and its dead arm is emitted (DEAD-10) — OPEN

**Status:** 🟡 **OPEN** — run with 6.8.7, 2026-12-30: `repros/2026-10-08-constant-if-arms-not-folded.cyr` compares at run time and has both
arms and the dead arm's string in the image, with `CYRIUS_DCE=1` too. `const A = 0; if (A == 1)` is a load, a `cmp` and a `jne`.
**Placement:** open by design — a feature / arc, not a bug: roadmap_6.md § *The DCE compaction arc* (beside it, the size track) (placed 2026-10-09) — never 7.x.
**Discovered:** the 6.6.20 closeout planning (2026-10-07), deferred at planning as DEAD-10 (CHANGELOG [6.6.20]
*Known / not fixed*; REVBE-06's `#ifndef CYRIUS_TARGET_WIN` replaced the PE-warning symptom only); filed 2026-10-08
from roadmap.md.
**Severity:** Low — dead bytes and a compare per site; nothing wrong runs.
**Affects:** cycc ≤ 6.8.7, every backend.

## Summary

The compiler's own portability idiom `if (SYS_OPEN == 2) { open(path, …) } else { openat(-100, path, …) }` picks the
arm from an **enum constant** (`enum Sys { … SYS_OPEN = 2; … }` in each driver), so one arm is dead in every fork —
yet both arms and the compare are emitted. Live sites: **7** in `src/` (`grep -rn "if (SYS_OPEN == 2)" src/ | grep
-v ':\s*#'`; 13 at 6.7.6). The dead arm also reaches the backend's diagnostics: the PE compiler's own build warned
"syscall 2 with 4 argument(s) is not routed" four times until 6.6.20 wrapped those arms in `#ifndef CYRIUS_TARGET_WIN`. 6.7.2's
const evaluator (`_ce_*`) gives the parser the value of any constant expression, which makes the fold cheap.

## Reproduction

```sh
cd /home/macro/Repos/cyrius
./build/cycc < docs/development/issues/repros/2026-10-08-constant-if-arms-not-folded.cyr > /tmp/d10 && chmod +x /tmp/d10
/tmp/d10; echo $?                              # 7 (correct result)
grep -a -c zzz-dead-arm-marker /tmp/d10        # 1 — the dead arm's string is in the image
objdump -d -M intel /tmp/d10 | grep -cE 'sete|syscall'   # the compare and BOTH arms' syscalls are there
```

Expected: no compare, no else arm, no marker string. Actual: all present.

## Root cause

`PARSE_IF` (`src/frontend/parse/ctrl.cyr`) always parses and emits both arms; nothing asks
whether the condition is a compile-time constant. The evaluator entry `_ce_eval_here`
(`src/frontend/parse/fn/const_eval.cyr`) reports a refusal on a non-constant expression, so it needs a non-reporting
"is this constant?" pre-check before `PARSE_IF` can use it.

## Proposed fix

In `PARSE_IF` (and `PARSE_ELIF`), when every atom of the condition is a literal, an enum constant, a `const` or a
const fn call, evaluate it with the `_ce_*` evaluator and emit only the taken arm; the dead arm is still PARSED (so
its syntax and scope errors stand) but emits nothing. ⚠ One behaviour question belongs to the user: today a call to
an undefined fn inside the dead arm is "a reachable undefined function" and the build is refused; if the dead arm
emits no call site, that program would start compiling. The default that keeps what compiles unchanged is to keep
counting the dead arm's references for that refusal. Gates: a probe like the repro carries no `sete` / dead string;
self-host and seed-derive (cybs compiles `src/`, and the fold changes `build/cycc`'s bytes); the PE compiler's build
stays warning-free with the REVBE-06 `#ifndef`s removed.
