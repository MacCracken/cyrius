# `enum E { ZQ = 3; }` then `const ZQ = 7;` gives 3, under a warning that says the last definition wins — RESOLVED

> ✅ **RESOLVED in v6.8.2** (lane lang, commit `7f437fd57`, by the user's D1: the const wins, 7 for the filed program. The last definition is the name's value for every read, const contexts too (agent default a2). The second row of the table below is right for an expression only: with the const first, a const context read 7, and it reads 3 now. Rows: tests/gates/frontend/enum_const_one_value.sh, 19 mutants, and tests/tcyr/crossos/enum_const_last_definition.tcyr). CHANGELOG [6.8.2]

**Status:** ✅ **RESOLVED in v6.8.2** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the 6.8.1 tree and by the compiler of its base (6.8.0). The repair
changes what a program that compiles computes, or refuses it, so which one is the user's decision.
**Placement:** 6.8.2 — the user's choice between the two repairs, asked in 6.8.2's one decision round (placed 2026-12-23) — never 7.x.
**Discovered:** 2026-12-22, by the 6.8.1 proc lane, giving the Windows peer constants an enum there already names.
**Severity:** Low — a silent wrong value, but only beside a warning about the same name.
**Affects:** cycc 6.8.0.

## Summary

A name declared twice at top level is one global and the last definition wins (`docs/guides/cyrius-guide.md`, the
section on redeclared globals). A `var` or a second `enum` after an enum member follows that. A `const` does not: the
member's value stays, and the warning still says `last definition wins`.

| Program (each ends `syscall(60, ZQ);`) | Compiles | Exits | By the rule |
|---|---|---|---|
| `enum E { ZQ = 3; }` / `const ZQ = 7;` | with the warning | **3** | 7 |
| `const ZQ = 7;` / `enum E { ZQ = 3; }` | with the warning | 3 | 3 |
| `enum E { ZQ = 3; }` / `var ZQ = 7;` | with the warning | 7 | 7 |
| `enum E { ZQ = 3; }` / `enum D { ZQ = 7; }` | with the warning | 7 | 7 |
| `const ZQ = 3;` / `const ZQ = 7;` | `error: const 'ZQ' is declared twice` | — | — |

## Reproduction

```cyrius
enum E { ZQ = 3; }
const ZQ = 7;
syscall(60, ZQ);
```

`cycc < a.cyr > a; ./a; echo $?` prints
`warning:<source>:1:16: duplicate symbol 'ZQ' redefined with conflicting value (last definition wins)` and exits 3. The
position is the enum member's, as if it were the later of the two.

## Proposed fix

One of two, the user's choice: the `const` wins, as a `var` does and as the warning says; or a `const` that names an
enum member with another value is refused, as a second `const` is. The code is the bind lane's
(`src/frontend/parse/decl/gvar.cyr`'s value rule and `src/frontend/parse/types/lookup.cyr`'s collision warning). A row
for each line of the table.
