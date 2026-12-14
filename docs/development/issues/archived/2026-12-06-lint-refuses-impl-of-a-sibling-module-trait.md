# `cyrius lint` refuses `impl Tr for T` when `Tr` is declared in a sibling `[lib]` module — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane cbt, wave 1; commits `a1d62880f`, `3ab4f6ff2`, `b80a35d26`, `26fff58ce`, `94fc7becc`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The cyrius CLI — lint, deps, features, port, the environment reader)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux), 2026-12-06.
**Placement:** 6.7.20 — repair release 2 (cbt lane, wave 1, unit B1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-06, by yantra 1.2.0's Transport trait. `src/main.cyr` declares `trait Transport`, and
`src/protocol/cdp.cyr` and `src/protocol/webdriver.cyr` each hold their own `impl Transport for ...`. The modules are
concatenated by `[lib] modules`, and yantra's CI lints each one with `cyrius lint <file>`.
**Severity:** Medium (tooling). The build, the tests and `cyrius distlib` are all fine. But a library that declares a
trait in one module and implements it in another cannot lint its modules one by one, so its CI lint step fails.

## Summary

`cyrius lint` compiles each file alone (`_skip_deps = 1`, `_cc_allow_undef = 1`, `_cc_syntax_only = 1` in
`cbt/commands/lint.cyr`). It then refuses the file unless every compiler error is in `_lint_msg_is_context`. That list
already accepts the cross-file layout of a concatenated library for:

- structs (`no struct type in scope for`, `unknown type '…' for struct field '…'`);
- consts and enums in a const context (`unknown name '…' in a const context`).

It has no entry for a trait. So a module whose `impl` names a trait declared in another module is refused:

```
error: does not parse or compile, so lint checks were NOT run: src/protocol/cdp.cyr
error:<source>:421:5: impl of undeclared trait 'Transport' for 'YantraCdp'
```

The other cross-file trait uses already lint, because they never reach a refusal: a struct field typed
`dyn Transport`, and a method call on a value returned by a sibling module's fn. Only the `impl` header is refused.

## Reproduction

```sh
printf 'impl Tr for P {\n    fn v(self): i64 { return 1; }\n}\n' > impl_only.cyr
cyrius lint impl_only.cyr      # refused: impl of undeclared trait 'Tr' for 'P'
printf 'trait Tr { fn v(self): i64; }\nimpl Tr for P {\n    fn v(self): i64 { return 1; }\n}\n' > both.cyr
cyrius lint both.cyr           # 0 warnings (P is declared nowhere: the struct case is already context)
```

## Ask

Treat `impl of undeclared trait '…'` as context-dependent in `_lint_msg_is_context`, the way the struct and const
cases are. Do the same for any sibling messages a cross-module `impl` can reach (a trait member's signature check), if
there are others. A gate row beside axis 6 (the 6.5.19 cross-file struct shape) would pin it: an `impl` in one file of a
two-file `[lib]` whose trait lives in the other.

## What yantra does meanwhile

See yantra's CHANGELOG [1.2.0] for whichever way it took: either the trait and both impls in one module, or the pin
waiting on this fix.
