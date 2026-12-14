# A second `#else` in one conditional, or an `#elif` after its `#else`, is accepted silently, and the arm after it never compiles — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane lex, wave 1; commits `a2e6a3628`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Lexer and preprocessor — diagnostics, `#else` / `#elif`, includes, speed, and the lex.cyr split)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09, with
[`repros/2026-12-09-a-second-else-or-an-elif-after-else-is-accepted-silently.sh`](repros/2026-12-09-a-second-else-or-an-elif-after-else-is-accepted-silently.sh).
**Placement:** 6.7.20 — repair release 2 (lex lane, wave 1, unit X2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Decision (user, 2026-12-12, at the 6.7.20 open):** D10 — Error at the directive.
**Discovered:** 2026-12-09, bhava 3.0's port (M0), reading the preprocessor for its bundle name check (bhava
`scripts/p12_names.py`). bhava's code does not hit it.
**Severity:** Low. The build succeeds and drops an arm, with no diagnostic. The form is a slip (a pasted `#else`, an
`#elif` added below the `#else` instead of above it); no checkout scanned holds one.
**Affects:** cyrius 6.7.18 (the repro), x86_64 Linux, `cyrius build`, in the main source and in an included file (both
preprocessor passes). `cyrius lint` reports 0 warnings on the repro's programs. Earlier releases were not run.

## Summary

6.6.20 made a stray `#else`, `#elif`, `#endif` or `#endplat` an error (`_pp_stray`), but only at depth 0, with no
block open. Inside a block the preprocessor keeps one state per level (emitting, searching, done, outer skipping) and
no record that the level's `#else` was seen. So a second `#else` flips the level again, and an `#elif` after the
`#else` is read as an `#elif` of a level that is emitting or done:

- `#ifdef NOPE` / A / `#else` / B / `#else` / C / `#endif` compiles B, or A under `-D NOPE`. C never compiles.
- `#if LVL == 1` / A / `#else` / B / `#elif LVL == 3` / C / `#endif`, with LVL 3, compiles B. C never compiles.

C and C++ preprocessors refuse both forms: GCC prints `error: '#else' after '#else'` and `error: '#elif' after
'#else'`, each followed by `the conditional began here`.

## Reproduction

The repro builds five programs, each exiting with the arm that compiled (1, 2 or 4), then a stray `#else` at depth 0
as the control. Output on cyrius 6.7.18, x86_64 Linux:

```
cyrius 6.7.18
else2.cyr (arms 1, 2, 4)                 build rc 0, 0 diagnostics, exit 2
else2.cyr -D NOPE                        build rc 0, 0 diagnostics, exit 1
elif.cyr, LVL 3 (arms 1, 2, 4)           build rc 0, 0 diagnostics, exit 2
inc.cyr (arms 1, 2, 4)                   build rc 0, 0 diagnostics, exit 2
inc.cyr -D NOPE                          build rc 0, 0 diagnostics, exit 1
-- control:
stray.cyr (a depth-0 #else)              build rc 1, 1 diagnostics, exit -
    error:<source>:2:1: #else without a matching #if / #ifdef / #ifndef / #ifplat
malformed conditionals built with no diagnostic: 5 of 5
repro: DEFECT PRESENT (a second #else or an #elif after #else is accepted silently)
```

`inc.cyr` holds the second `#else` in an included file. Expected: each of the five is reported at its second `#else`
or its `#elif`, as the control is. The repro exits 1 while any of them builds with no diagnostic.

## Root cause

- `src/frontend/lex/pp/pass.cyr:502–516`, PP_PASS's `#else` arm: state 0 (emitting) goes to 2 (done), 1 (searching)
  to 0, and the comment reads "2 → 2 no-op (already done)". Only `pp_depth == 0` reaches `_pp_stray`. So a second
  `#else` after a taken one (state 0) moves the level to 2, and after a skipped one (state 2) does nothing.
- `:517–531`, the `#elif` arm: state 0 goes to 2, state 1 evaluates the condition, and state 2 stays.
- PP_IFDEF_PASS (included content) has the same two arms at `:993–1012`.

The level's state byte (`S + 0x197F10 + depth`, written by PP_PUSH_LEVEL, `src/frontend/lex/pp/include.cyr:611`)
holds only those four states.

## Proposed fix

Keep one bit per level for "this level's `#else` was seen", as `_pp_a64_on` and `_pp_a64_nel` already keep one bit
per depth (nesting is capped at 64): set it at `#else`, clear it when a level is pushed. At an `#else` or `#elif` whose
level has the bit set, report through `_pp_err_at` at the directive's line, in both passes, as `_pp_stray` does:
`#else after #else`, `#elif after #else`. A separate mask leaves the state byte, which the `#endif` arms read as
`_s != 0`, as it is.

A scan of the ecosystem's checkouts on the filing machine (64,466 `.cyr`, `.tcyr`, `.bcyr` and `.fcyr` files, vendored
copies included) found no second `#else` and no `#elif` after an `#else` outside bhava's probes of this defect, so the
error would refuse nothing that builds today.

## Consumer-side workaround

None is needed in bhava's code, which writes neither form. bhava's bundle name check (`scripts/p12_names.py`) reads a
conditional's arms as 6.7.18 does, so no arm after a second `#else`, or after an `#elif` that follows the `#else`, is
read as compiled (bhava `docs/development/port-parity.md` §14.6, and the directive facts in bhava's `CLAUDE.md`).
