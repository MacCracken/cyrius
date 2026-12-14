# A `[features]` entry that names an optional dependency of its own name never activates it — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane cbt, wave 1; commits `65680fc77`, `fc469b558`, `91fd4bdd6`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The cyrius CLI — lint, deps, features, port, the environment reader)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: open.
**Filed:** 2026-12-03, from soorat's Cyrius port, M6 part a (`soorat/docs/development/port-parity.md` §7.3; ledger row
L29).
**Placement:** 6.7.20 — repair release 2 (cbt lane, wave 1, unit B2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Site:** `cbt/deps/leaves.cyr`, `_dep_feature_expand` and `_dep_feature_active`.
**Severity:** **Low**: a silent no-op with a workaround (the dependency's implicit feature).
**Affects:** cyrius 6.7.18.

## Summary

soorat declared Rust's `ranga` feature as

```toml
[features]
gpu = ["mabda", "chitra"]
ranga = ["ranga", "mabda", "chitra"]

[deps.ranga]
git = "https://github.com/MacCracken/ranga.git"
tag = "2.4.0"
modules = ["dist/ranga.cyr"]
optional = true
```

`cyrius -v deps --features ranga` resolves mabda and chitra, then prints
`skip optional dep (no active feature): ranga`, and ranga is never vendored, with no warning.

`_dep_feature_expand(out, "ranga", seen)` finds `ranga` in `[features]`, marks it seen and expands its members. The first
member is `ranga` again, which is still a feature name, so the expansion meets it in `seen` and skips it as a cycle.
The dependency name never reaches `out`, so `_dep_feature_active("ranga")` is 0.

The same manifest shape is the natural way to write "this feature turns on the dependency of the same name, plus
these others", and Cargo users write it (`ranga = ["dep:ranga", …]`).

## The request

Either of:
- inside a feature's own member list, read its own name as the dependency of that name (the cycle can't be meant), or
  accept a `dep:` prefix as Cargo does; or
- refuse such an entry, or at least warn, instead of silently resolving without the dependency.

soorat's workaround: no explicit `ranga` entry. The optional dependency's implicit feature (`--features ranga`) turns
it on, and soorat's manifest asks for `gpu` beside it (`--features gpu,ranga`).
