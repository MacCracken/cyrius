# `mod NAME;` in an included file stays in force to the end of the compilation unit, so it mangles the includer's own functions — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane names, wave 2; commits `cfc0fa717`, `cfa1e5a4a`, `4b6f5c302`, `65a52599b` and the review fixes `1ea3caf1f`, `d53a4a730`, `bd830ce8a`, `2fc524391`, `0a2bb5a49`, `e5d48d322`, MN-1 – MN-3, MN-5, MN-1r – MN-1r6. The scope half shipped in 6.7.22 (its D3): the filed repro builds and prints 7. This release takes the rest. Below `mod us;` a global and a constant are `us_NAME` to every other file, as a function is (the user's D10 and D11, 2026-12-19), and inside its file a module's function, global or constant is read by its short name, before a plain one of the program (D9). Two libraries' `var cnt` are two variables (`them_get()` 3 -> 1), a library and its user can both have a `const K`, and a short call needs no `use`. `use us.NAME;` binds a global and a constant too. Partly closed as filed: the enum members the filing asks for keep their plain names, `E.A` being the exact spelling (a14, an agent default, not the user's decision), and nothing declared below a file's first top-level statement is prefixed, as for functions. A bare `mod;` stays refused (6.7.22's f3): a module ends at the file's next `mod NAME;` or at its end. Rows: tests/gates/frontend/mod_covers_its_names.sh (68 rows, 27 mutants), tests/tcyr/crossos/mod_covers_its_names.tcyr (18 assertions: x86_64, qemu-aarch64, cxvm, wine and the four hosts), embed_registered_names.sh A8, A9, A27, A28 and A32 – A34, lsp_indexes_every_decl_spelling.sh axis 7, and 6.7.22's mod_scope_is_its_file.sh. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-11-11. The repro exits 1.
**Placement:** 6.7.23 — what else a `mod` covers (names lane, wave 2, unit N1; placed at the 6.7.23 open, 2026-12-19) — never 7.x.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D9 — The file's own helper, first.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D10 — Yes: `var cnt` is us_cnt to other files, and still `cnt` inside its own.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D11 — Yes: `const K` is us_K to other files, and still `K` inside its own.
**Half shipped in 6.7.22:** the scope is fixed (D3, lane lang; `tests/gates/frontend/mod_scope_is_its_file.sh`). The repro, run with
`CYRIUS_RESOLVED=1`, prints `main returned 7`, rc 0. Its manifest pins 6.7.18: where the store holds 6.7.18 it is built by that toolchain
and still fails, rc 1.
**Decision (user, 2026-12-18, at the 6.7.22 open):** D3 — `mod NAME;` prefixes the functions of the file that says it and no other, neither the including program nor the files it includes. How much a namespace covers (globals, consts, short calls) was not asked: this issue stays open for that part.
**Discovered:** 2026-11-11, by ushma's Rust → Cyrius port (M0 probe 6, `ushma/docs/development/port-parity.md` §3).
**Reporter:** ushma 2.0.0 port (`ushma/docs/development/ushma-port-plan.md` §8; ushma ADR 0001 amendment)
**Severity:** **Medium.** `mod` is the language's namespacing, and it can't namespace a library. A library that tries
breaks every program that includes it. With one global namespace, the libraries fall back on written prefixes.
**Affects:** cyrius 6.7.17 (when `mod` / `use mod.NAME;` landed) through 6.7.18.

## Summary

A distlib bundle that starts with `mod us;` was meant to publish `us_f` for each of its functions, so that a consumer
writes `use us.f;` and calls `f()`. Instead:
- **The scope never ends.** `mod us;` runs to the end of the compilation unit, past the included file, so the
  consumer's own `main` becomes `us_main`. The program's top-level `var r = main();` is then an undefined function,
  and the build is refused. No form ends the scope: a second `mod` re-scopes, and there is no `mod;`.
- **Globals aren't mangled.** `var GLOBALV` stays `GLOBALV` (`us_GLOBALV` is undefined), so a module can't namespace
  its state.
- **The module can't call itself by its short name.** A bare call from one of its functions to another doesn't
  resolve without its own `use`.

The compiler's tests only use `mod` at the end of a single file, which is why this doesn't show there.

## Reproduction

`repros/2026-11-11-mod-scope-runs-past-the-included-file.sh` builds `src/main.cyr`, which includes `src/lib_us.cyr`
(`mod us;` and one fn), writes `use us.helper;` and defines `main`:

```
warning: undefined function 'main'
warning: undefined function 'main' (reachable call site)
error: refusing to emit binary with 1 reachable undefined function(s) (pass --allow-undef to downgrade)
```

It exits 1.

## Root cause (speculation)

The `mod` prefix is preprocessor or parser state set by `mod NAME;` and never restored at the end of the included
file, so it applies to every declaration after it.

## Proposed fix

Scope `mod NAME;` to the file that declares it: restore the previous prefix when that file's include ends. Mangle the
module's globals, consts and enum members with its functions, and resolve a bare name inside the module to the
module's own symbol before the global one. Then `mod` can namespace a bundle, and the collisions in
`archived/2026-11-11-duplicate-fn-across-bundles-last-wins.md` have a language fix.

## Consumer-side workaround

A written prefix. ushma names every public symbol `us_*` / `US_*` (ADR 0001 amendment); kimiya, prakash and impetus
use their own.
