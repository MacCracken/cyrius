# Two included bundles that define the same function compile with a warning, and every caller, the first bundle's own included, gets the last — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane parse, commits `04d3c6930`, `0a8bb6523`, `7c4b57725`; the user's D6, 2026-12-11: "lean toward keeping it C - although if they are using strict it would be A" — the filing's fix 2, an opt-in strict mode, spelled `--strict` / `[build] strict` rather than the filing's `--strict-dup`; its fix 1, an error by default, was not taken — and D9, 2026-12-11, at the integration: "Per module"): BY DEFAULT the filed repro is unchanged, by decision — the duplicate warning, `a_pressure_kpa x 1000 = 2`, exit 1. Under `cycc --strict` — `cyrius build --strict`, or `[build] strict = true` — it is an error naming both files, rc 1, nothing written (`error:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' is defined in src/a.cyr and src/b.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)`); two definitions in one file only warn, strict or not. `--strict` (accepted and read by nothing since 6.3.2) is read by all seven compiler forks as the whole word (`--strict-pin` never sets it), and `[build] strict` is a read bool, no longer HELD. One file is the path each include opens (`0a8bb6523`), and each `[build]` / `[test]` module is its own file (`#@module`, `7c4b57725`), so --strict sees a duplicate across modules too; per D9 a module's `private` covers that module alone. Measured: before, --strict built the pair on every target; after, rc 1, 0 bytes, both files named, on x86_64, pi, qemu-aarch64, ecb, ach, cass, cx and wine; by default every host warns and runs 2. Rows: tests/gates/frontend/duplicate_fn_across_files_strict.sh (registered; the filed repro verbatim as the decided default, then `cyrius build --strict` / `[build] strict` / the argument over the manifest; R8b - R8d, B7 / B7b one file; axis 4 M1 - M6 modules), fork_flag_parity.sh's strict rows on every runnable fork, file_marker_forge_refused.sh axes 27 - 30, build_config_precedence.sh and build_print_config.sh (read, not held). Met beside it and fixed: an async fn's diagnostics name it, not `f$impl` (`74b85fe79`); a `#@srcline` that is not honoured keeps its line (`7167cc496`). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-11. The repro exits 1. The behaviour is
documented ("duplicate fn … last definition wins", guide L5268); this files its consequence for libraries.
**Placement:** unpinned — 6.x-line backlog.
**Decision (user, 2026-12-11, D6 — "lean toward keeping it C - although if they are using strict it would be A"):** by
default a cross-file same-signature duplicate fn keeps the warning and the last definition wins; under `cycc --strict` /
`cyrius build --strict` / `[build] strict = true` it is an error naming both files; `--strict` and `[build] strict`
become live.
**Decision (user, 2026-12-11, D9 — "Per module"):** each `[build]` / `[test]` module is its own file, so a module's
`private` covers that module only.
**Discovered:** 2026-11-11, by ushma's Rust → Cyrius port (M0 probe 6, `ushma/docs/development/port-parity.md` §3).
**Reporter:** ushma 2.0.0 port (`ushma/docs/development/ushma-port-plan.md` §8)
**Severity:** **High: silent wrong code across libraries.** A program that includes two bundles sharing a function
name and signature builds, and the first bundle's own internal calls go to the second bundle's function. Only a
warning says so, among a bundle's other warnings.
**Affects:** cyrius 6.7.18. The rule is older.

## Summary

Cyrius has one global namespace. Rust ports keep their Rust function names, and the AGNOS libraries overlap:
- ushma 1.4.0 and kimiya's bundle share **10** public names (`ideal_gas_pressure`, `reaction_enthalpy`,
  `equilibrium_constant`, …), and kiran uses both;
- prakash's ai client has `ai_*` names that other daimon clients would also take.

When two included bundles define the same non-private function:
- with **different** signatures, the build is an error, and the program at least can't build;
- with the **same** signature, it is a warning, and every call resolves to the last definition, including the calls
  inside the first bundle.

So whether a program computes the right answer depends on include order, with no error.

## Reproduction

`repros/2026-11-11-duplicate-fn-across-bundles-last-wins.sh`:
- bundle A defines `ideal_gas_pressure` in Pa, and `a_pressure_kpa`, which calls it;
- bundle B defines `ideal_gas_pressure` with the same signature, in kPa;
- the program includes A, then B, and calls A's `a_pressure_kpa`.

```
warning:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' (last definition wins; first defined in src/a.cyr)
OK (81896 bytes)
a_pressure_kpa x 1000 = 2
```

The expected value is 2494, which A's own function gives. It exits 1.

## Root cause

By design: a later definition replaces an earlier one in the symbol table, and the call sites bind by name after
all definitions are seen.

## Proposed fix

Any one of these closes the hole; the first two are small:
1. Make a duplicate non-private function across **different files** an error by default, keeping last-wins only
   within one file, or behind an explicit opt-in such as an `#override` attribute.
2. An opt-in strict mode (`cyrius build --strict-dup`, or a manifest key) for projects whose gates are warning-free
   anyway.
3. The language fix: `mod` scoped to its file (`2026-11-11-mod-scope-runs-past-the-included-file.md`), so libraries
   can namespace themselves.

## Consumer-side workaround

Written prefixes on every public name (ushma: `us_*`, ADR 0001 amendment). It works only if every library does it,
and the Rust-named ones don't.
