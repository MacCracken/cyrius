# A destructure, or a `stack` array, may declare a name its own scope already has — RESOLVED

> ✅ **RESOLVED in v6.8.2** (lane lang, commits `54e0eb1d6` and `42fd47d92`, by the user's D2: refused as a second `var` is, at the name. Rows: tests/gates/frontend/one_declaration_per_scope.sh, 32 mutants, and tests/tcyr/crossos/names_of_nested_scopes.tcyr). CHANGELOG [6.8.2]

**Status:** ✅ **RESOLVED in v6.8.2** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-23 on 6.8.0 and on the 6.8.1 integration tree, the same on both.
**Placement:** 6.8.2 — the user's choice in that release's decision round: refusing it stops programs compiling.
**Discovered:** 2026-12-23, by the 6.8.1 bind lane, while it made a never-called generic report what a plain fn does.
**Severity:** Low. The program compiles with no message; the later declaration is the one that is read.

## Reproduction

| program | result |
|---|---|
| `fn f(): i64 { var y = 7; var y = 2; return y; }` | `error: duplicate variable` |
| `fn pr(): (i64, i64) { return (1, 2); }` `fn f(): i64 { var y = 7; var a, y = pr(); var z, z = pr(); return y * 10 + z; }` | compiles; `f()` is 22 |
| `fn f(): i64 { const y = 1; stack var y[3]; return y; }` | compiles; `f()`, passed to `exit`, gives 0 |

The guide says a destructure binds its names after its right-hand side (*Scope*), and does not say what a name already declared in the
same scope means.

## The choice

- **Refuse it** as a second `var` is refused, `duplicate variable`, `var z, z = ..` included. A program that has the shape stops compiling
  and needs `a, y = pr();` (the re-assignment) or another name.
- **Keep it**, and say so in the guide: a destructure's name shadows the earlier one from there on.

## Acceptance

The guide states the rule; a row for each line above on x86_64, aarch64, cx and PE, in a plain fn, in a generic and at top level; if it is
refused, a mutant that drops the check. src/ changes, so seed-derive passes.
