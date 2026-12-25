# `--emit-js` drops or breaks constructs it has parsed (`static`, `get` / `set`, `function*`, `extends`, `enum`, …) and exits 0 — RESOLVED

> ✅ **RESOLVED in v6.8.4** (the user's D1). Each filed row comes out right or is refused by name with exit 1 and nothing on stdout. Rows: `emit_js_rows.sh`, and what is written is run by `emit_js_runs_under_node.sh`. CHANGELOG [6.8.4])

**Status:** ✅ **RESOLVED in v6.8.4** (see the banner). Was: 🟡 **OPEN** — filed 2026-12-25; every row below was run that day on the released 6.8.3 (`cycc --emit-js`,
exit 0 and nothing on stderr for each).
**Placement:** 6.8.4 — the TypeScript lane, with [its sibling](2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md) (placed at the 6.8.4 open, 2026-12-25) — never 7.x.
**Decision (user, 2026-12-25, at the 6.8.4 open):** D1 — each filed row comes out right or is refused by name.
**Discovered:** 2026-12-25, while reducing
[the keyword-name report](2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md) from secureyeoman's `yeo-cy-test`. That
project's own source uses none of these constructs, so nothing there is blocked by them.
**Severity:** Medium — silent wrong output; several rows are valid JavaScript that does something else, which
`node --check` cannot catch
**Affects:** cycc 6.8.3 (tested); other versions not tested

## Summary

The parser accepts these constructs and the emitter leaves part of them out. A consumer sees a successful build. This is
separate from the keyword-name report: these are modifiers and declarations, not names.

## Reproduction

```sh
printf '%s\n' 'class C { static foo(x) { return x; } }' | cycc --emit-js; echo "exit $?"
```

Valid JavaScript with another meaning:

| Source | Emitted (whitespace folded) | Effect |
|---|---|---|
| `class C { static foo(x) { return x; } }` | `class C { foo(x) { return x; } }` | `C.foo` is undefined |
| `class C { static n = 1; }` | `class C { n = 1; }` | the same, for a field |
| `class C { get v() { return 1; } }` | `class C { v() { return 1; } }` | `c.v` is a function, not 1 |
| `class C { set v(x) { this.y = x; } }` | `class C { v(x) { this.y = x; } }` | an assignment replaces the method |
| `const o = { get v() { return 1; } };` | `const o = { v() { return 1; } };` | as for the class |
| `class C { constructor(private x: number) {} }` | `class C { constructor(x) { } }` | `this.x` is never set |
| `for await (const x of y) { f(x); }` | `for (const x of y) { f(x); }` | does not iterate an async source |
| `enum E { A, B = 5 }` | nothing | `E` is not defined |
| `namespace N { export const a = 1; }` | nothing | `N` is not defined |
| `@dec class C {}` | `class C { }` | the decorator never runs |
| `const n = 1_000n;` | `const n = 1_000; n;` | a number, not a BigInt |

Not valid JavaScript:

| Source | Emitted (whitespace folded) |
|---|---|
| `class D extends B { m() { super.m(); } }` | `class D extends { m() { super.m(); } }` |
| `function* g() { yield 1; }` | `function g() { yield 1; }` |
| `class C { *gen() { yield 1; } }` | `class C { gen() { yield 1; } }` |
| `class C { [k]() { return 1; } }` | `class C { () { return 1; } }` |
| `class C { "a b"() { return 1; } }` | `class C { a b() { return 1; } }` |
| `abstract class A { abstract m(): void; n() {} }` | `class A { m() n() { } }` |
| `const enum E { A }` | `const ; E; { A; }` |
| `label: for (;;) { break label; }` | `for (; ; ) { break label; }` |
| `declare const g: number;` | `const g;` |

Two forms are refused, which is the behaviour the others lack: `class C { #p = 1; }` and `class C { static { init(); } }`
answer `ts parse error before emit`, exit 1.

Emitted correctly in the same run: `async` methods, fields, constructors without parameter properties, `as`, `!`, generic
arrows, template literals, regular expressions, `??=` / `||=` / `&&=`, `do … while`, `export *`, `export * as`,
`export default class`, default plus named imports, type-only imports.

## Root cause (in part)

`TS_PARSE_SKIP_MODIFIERS` (`src/frontend/ts/parse.cyr`) consumes the class modifiers without recording them, `static`
among them; its comment says so ("We consume them for syntax acceptance"). `async` is the one the emitter can see
(`TS_AST_IS_ASYNC`). The other rows were not traced.

## Proposed fix

Record on the AST what changes the output, or refuse the construct by name until the emitter has it. Refusing alone would
already turn every row from a silent wrong answer into an error.

## Consumer-side workaround

None needed in `yeo-cy-test` today; it runs `node --check` on the emitted file, which catches only the rows that are not
valid JavaScript.
