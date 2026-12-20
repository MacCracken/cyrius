# An `[embed]` key equal to a stdlib leaf's `const` or type name builds — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane names, wave 2; commit `e46a0aea7`, MN-4: the filed key `LEAFK`, equal to a stdlib file's `const LEAFK`, is refused by name (the user's D16, 2026-12-19), whether the program includes the file or not: `LEAFK is already declared by the stdlib leaf leafk (..), as a constant or a type; with the generated LEAFK() the name would mean two things`. A `struct`, `union` or `enum` name the same, for `NAME` and `NAME_len`, in `[embed]` and `[test.embed]`. The reason is the true one: nothing is replaced, and the project's own constants and types, refused before with the claim that something was, get the same words. Through 6.7.22 such a key built, unless `[deps] stdlib` had copied the file into `lib/`. The project's own fold stays free, and a `trait`'s name is still compared nowhere. Rows: tests/gates/toolchain/embed_registered_names.sh C1 – C20 with A18, A19, A27 and A29 – A31, five mutants; the migration note is in ecosystem-migration.md § 6.7.23. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-18 on 6.7.22's finds lane (`fa09b6f7b`), x86_64.
**Placement:** 6.7.23 — `[embed]` keys (names lane, wave 2, unit N2; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D16 — Refuse it, as a function's or variable's name is refused.
**Discovered:** 2026-12-18, by 6.7.22's lane finds (f4, the `[embed]` collision check). Older than that lane.
**Severity:** Low. Nothing is replaced and nothing computes a wrong value.
**Needs the user's decision:** a refusal stops a manifest that builds and works today.

## Reproduction

A stdlib leaf with `const LEAFK = 5;`, and in the project's manifest:

```toml
[embed]
LEAFK = "b.txt"
```

It builds at rc 0. `LEAFK` is 5 and `LEAFK()` gives the file's bytes. In the project's own files the same name is
refused ("LEAFK is already declared by src/main.cyr"). A leaf's functions, variables and enum members are refused too;
its constants and types are not.

## Acceptance

The user picks the rule. If it is a refusal: the error the project's own names get, rows in
`tests/gates/toolchain/embed_registered_names.sh`, and a migration note. If it stays: the guide already says which of a
leaf's names are compared (6.7.22); this file closes with the decision.
