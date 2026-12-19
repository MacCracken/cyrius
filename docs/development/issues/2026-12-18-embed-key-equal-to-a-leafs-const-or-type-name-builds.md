# An `[embed]` key equal to a stdlib leaf's `const` or type name builds — open

**Status:** 🟡 **OPEN** — reproduced 2026-12-18 on 6.7.22's finds lane (`fa09b6f7b`), x86_64.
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
