# `--emit-js` drops every name spelled like a TypeScript keyword: `p.finally(1)` becomes `p.(1)`, exit 0 — RESOLVED

> ✅ **RESOLVED in v6.8.4** (the user's D1). All eleven filed rows come out right: a name spelled like a keyword is written wherever a name may stand. Rows: `emit_js_rows.sh`. CHANGELOG [6.8.4])

**Status:** ✅ **RESOLVED in v6.8.4** (see the banner). Was: 🟡 **OPEN** — filed 2026-12-25; reproduced that day on the released 6.7.24 and 6.8.3 (`cycc --emit-js`), and
the cause read in the source at `077f881ac`.
**Placement:** 6.8.4 — the TypeScript lane, with [its sibling](2026-12-25-yeo-cy-test-emit-js-drops-constructs-silently.md) (placed at the 6.8.4 open, 2026-12-25) — never 7.x.
**Decision (user, 2026-12-25, at the 6.8.4 open):** D1 — each filed row comes out right or is refused by name.
**Discovered:** 2026-12-25, in secureyeoman's `yeo-cy-test` (`web/app.tsx`), when a `.finally()` was added
**Severity:** Medium — the emitted JavaScript does not parse, the build exits 0, and there is a workaround
**Affects:** cycc 6.7.24 and 6.8.3 (tested); other versions not tested

## Summary

A keyword is a legal property name in JavaScript, and TypeScript's contextual keywords (`from`, `get`, `set`, `type`,
`of`, `as`, …) are legal identifiers. The front end accepts them in those places, and the emitter writes nothing where
the name was. The output is a syntax error, and `cycc --emit-js` exits 0 with nothing on stderr.

It is hard to avoid by accident: `promise.catch`, `promise.finally`, `Array.from`, `map.get`, `map.set`, `map.delete` and
a `type` or `default` key are all hit.

## Reproduction

```sh
printf '%s\n' 'p.finally(1);' 'const a = Array.from(b);' 'm.get("k");' 'o?.delete;' \
  'const o = { default: 1, x: 2 };' 'const s = { type };' 'const { from, type: t } = s;' \
  'import { from as f } from "./m.js";' 'export { x as default };' \
  'class C { delete(k) { return k; } }' 'const type = 1; f(type);' 'p.then(1);' | cycc --emit-js; echo "exit $?"
```

| Source | Emitted on 6.8.3 |
|---|---|
| `p.finally(1);` | `p.(1);` |
| `Array.from(b)` | `Array.(b)` |
| `m.get("k")` | `m.("k")` |
| `o?.delete` | `o?.` |
| `{ default: 1, x: 2 }` | `{ : 1, x: 2 }` |
| `{ type }` | `{  }` |
| `const { from, type: t } = s` | `const { , : t } = s` |
| `import { from as f }` | `import {  as f }` |
| `export { x as default }` | `export { x }` — this one parses, and exports the wrong name |
| `class C { delete(k) { … } }` | `class C { (k) { … } }` |
| `const type = 1; f(type)` | `const  = 1; f()` |
| `p.then(1)` | `p.then(1)` (correct) |

Of 79 words tried as `p.<word>(1);`, these 63 are lost: abstract as asserts async await break case catch class const
constructor continue debugger declare default delete do else enum export extends false finally for from function get if
implements import in infer instanceof interface keyof let namespace new null of override package private protected public
readonly return satisfies set static super switch this throw true try type typeof undefined var void while yield.

These 16 survive: any boolean is module never number object require string symbol then unique unknown using with accessor.

## Root cause

`src/frontend/ts/lex.cyr`, just after `TS_KW_LOOKUP` (line 483 at `077f881ac`), clears a keyword token's text span:

```
var val = (start * 16777216) + name_len;
if (tok != TS_TOK_IDENT) { val = 0; }
TS_ADDTOK(ts_base, tok, val);
```

The parser takes that value as the name wherever it accepts a keyword as one (`TS_PARSE_TOK_VAL` for a member, an object
key, a method; `v` for a contextual keyword used as an identifier), and `_ej_span` then writes a span of length 0.

## Proposed fix

Keep the span on keyword tokens too. Not tried: whether any parser path reads a zero value as "this is a keyword" was not
checked. The table above can serve as the regression rows. `tests/fixtures/ts_emit/` holds one fixture today.

## Consumer-side workaround

`yeo-cy-test` uses `try` / `catch` with `await` instead of `.finally()`, and its `build.sh` runs `node --check` on the
emitted file and fails the build on an error. Bracket access also works: `p["finally"](1)` is emitted correctly.
