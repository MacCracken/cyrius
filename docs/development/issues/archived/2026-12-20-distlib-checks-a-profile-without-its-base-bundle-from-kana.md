# `distlib` checks a `[lib.P]` profile without the base bundle it stands on — open (from kana) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane dist, wave 1, unit K1. DL-1 is commit `19bff0da4`; the review fixes are `a1685aa15`, `a4e2105c4`, `aeaaecc35`, `0cb1ecebf`, `9d4e9908d` and `665dbd2b4`; two defects met on the way were repaired in `a611c9bdc` and `364bf6476` (DL-1r – DL-1r6, DL-2, DL-3). **The filed repro** passes: `distlib --all` exits 0 (1 before), `dist/baseprof-extra.deps` names no leaf, and one line says `  dist/baseprof-extra.cyr does not compile alone: checked behind the base bundle dist/baseprof.cyr (written by this run), as a consumer lists them — its sidecar names only the leaves it adds`. `--check` then reads both bundles current, and a consumer of the two prints 5. The rule is a9, an AGENT DEFAULT (the coordinator's, 2026-12-20), not the user's decision; the user added this filing to 6.8.0 that day. It needs no manifest key. A profile that compiles alone is checked as before. A profile whose verify or self-check fails alone is checked again behind `dist/<pkg>.cyr`, with its sidecar and requires block naming only the leaves it adds. That covers a base type, constant or variable, and a qualified `Enum.NAME` of the base's, which the sidecar verify used to fail first. `--all` uses the base it wrote first, `--check` the committed one, and `distlib <P>` the one on disk, or it builds one first. A name neither bundle defines still fails, with 6.7.24's words, bundle and sidecar. 6.6.19's E3 stays: no profile of a manifest with `[build] modules` is checked behind its base. kana's profiles were checked read only. At HEAD 2.0.1 (`35b727f`, from GitHub), `parallel` and `ai` pass, with sidecars `thread` and `sandhi` (were `string thread` and `sandhi string bayan`). `bridge` was measured on kana's uncommitted 2.1.0 working tree on arch, read over ssh. It passes with an empty sidecar, and still warns 13 `[deps.hisab]` names unowned, as 6.7.24 did. At the pin bump, `distlib --check` reads such a committed profile STALE until `distlib --all` is rerun. Rows: tests/gates/toolchain/distlib_profile_on_base.sh R1 (the repro verbatim), R1b, R2, R2b, R2c, R3 (byte-identical to the 6.7.24 CLI), R4, R5, R6, R7, R8, R8b, R9, R9b and R10, with 16 mutants. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — filed by kana's agent; reproduced verbatim 2026-12-20 on the installed 6.7.24 CLI and the 6.8.0 tree's
(`distlib --all` exits 1 with the filed messages).
**Placement:** 6.8.0 — distlib's profile check (the user, 2026-12-20: "another issue was filed by kana agent, please
additionally review and add to release"; dist lane, wave 1, unit K1, placed at the 6.8.0 open, 2026-12-20) — never 7.x.
**Agent default (a9, 6.8.0):** a profile that compiles alone is checked as today, its verdict and sidecar unchanged; one that
does not is checked again behind the package's base bundle, and passes when it compiles there, its sidecar naming only
the leaves it adds. The filed repro has no key, so the fix needs none.
**Discovered:** 2026-12-20, adding kana's `[lib.bridge]` profile (2.1.0); kana's `[lib.parallel]` and `[lib.ai]` hit it already.
**Severity:** Low — the bundles are written and `distlib --check` passes, but `distlib --all` exits 1 with a message that blames the
bundle.
**Affects:** cyrius 6.7.24 (the installed CLI on anshan and on the filer's machine); the check is 6.6.19's (E3).

## Summary

A `[lib.P]` profile whose modules use a type, a constant or a function of the package's own `[lib]` modules fails the bundle self-check:
every name from the base bundle is undefined, and `distlib --all` ends with `error: distlib: the generated bundle does not compile` and
exit 1, "a REAL defect in the bundle". It is not one: a consumer lists `dist/<pkg>.cyr` before `dist/<pkg>-P.cyr`, and the two compile
together. kana's three profiles all stand on its base bundle (`KanaError`, `KanaBuf`, `KANA_ERR_NONE`, its records' functions), so a
release script that runs `distlib --all` under `set -e` stops there.

## Reproduction

```toml
# cyrius.cyml
[package]
name = "baseprof"
version = "0.1.0"
language = "cyrius"
cyrius = "6.7.24"

[build]
entry = "src/main.cyr"
output = "build/baseprof"

[deps]
stdlib = ["string", "alloc", "fmt", "io", "syscalls", "str", "vec"]

[lib]
modules = ["src/core.cyr"]

[lib.extra]
modules = ["src/extra.cyr"]
```

```cyrius
# src/core.cyr — the base bundle: a type and a constant.
struct Pair { a; b; }
const PAIR_OK = 0;

# Sets both fields of `p`.
fn pair_set(p: *Pair, a, b): i64 {
    p.a = a;
    p.b = b;
    return PAIR_OK;
}
```

```cyrius
# src/extra.cyr — a profile on the base bundle: a program lists dist/baseprof-extra.cyr after dist/baseprof.cyr.

# The sum of the fields of `p`.
fn pair_sum(p: *Pair): i64 {
    if (pair_set(p, p.a, p.b) != PAIR_OK) { return 0; }
    return p.a + p.b;
}
```

`src/main.cyr` includes both modules, sets a Pair to (2, 3) and prints `pair_sum`: `cyrius build` and the binary print `5`. Then, run on
anshan with `~/.cyrius/bin/cyrius` 6.7.24, 2026-12-20:

```
$ cyrius distlib --all
dist/baseprof.cyr: 10 lines (v0.1.0)
warn: distlib: dist/baseprof-extra.cyr: 3 name(s) still undefined after the sidecar verify converged ...
dist/baseprof-extra.deps: 0 stdlib leaf requirements
  error:dist/baseprof-extra.cyr:12:17: unknown type 'Pair' for parameter 'p'
  error:dist/baseprof-extra.cyr:13:34: undefined variable 'PAIR_OK' (missing include or enum?)
error: distlib: the generated bundle does not compile: dist/baseprof-extra.cyr
      (undefined fns are already downgraded — this is a REAL defect
       in the bundle, not the consumer's missing stdlib).
  2 bundle(s) regenerated (base + profiles)
$ echo $?
1
```

Expected: exit 0, and `dist/baseprof-extra.deps` naming only the leaves the profile adds to the base bundle's.

## Root cause (if known)

`cbt/commands/distlib/distlib.cyr`, the self-check, around line 620: since 6.6.19 (E3) the bundle "is checked ALONE: not beside the
producer's [embed] prelude, and not beside its [build] modules … a [lib.P] bundle borrowed their globals". That is right for a profile
that should stand alone. A profile built on its package's base bundle has nothing to compile against, and `--allow-undef` cannot reach
an unknown type or an undefined variable, which stop the parse. Speculation: the sidecar verify reads the same way, so the profile's
`.deps` is computed without the base bundle's leaves either.

## Proposed fix

A way to check a profile as a consumer compiles it, with the package's own `dist/<pkg>.cyr` in front: by default for a `[lib.P]`, or by a
key such as `[lib.P] base = true`. Its sidecar would then name only the leaves the profile adds. A profile that uses a name neither it nor
the base bundle defines should still fail, with today's text.

## Consumer-side workaround (if any)

None that keeps the profiles apart: kana runs `distlib --all`, ignores its exit status, and gates on `distlib --check`, which compares
bytes and passes. `docs/development/state.md` in kana records it.

## Acceptance

- The repro: `distlib --all` exits 0, and `dist/baseprof-extra.deps` names no leaf the base bundle already brings.
- A profile with a name that neither it nor the base defines still fails.
- kana's three profiles (`parallel`, `ai`, `bridge`) pass the check.
