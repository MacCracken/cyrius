# `cycc --emit-js`: with the emitter's own `h`, a JSX fragment becomes an element named `<null>` — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D8: answer 1). The built-in `h` makes a DocumentFragment for `<>..</>`: in a browser the filed `frag.tsx` gives `createElement` the one name `b`, and no wrapper is left. The `run.mjs` below cannot print its wanted `["b"]` as it is written: its stub `document` has `createElement` alone, and the run stops at `document.createDocumentFragment is not a function`. With that method added to the stub it prints `["b"]`. Rows: the fixture `fragment.tsx`, run by `emit_js_runs_under_node.sh` and compared byte for byte by `emit_js_rows.sh`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user took answer 1 (2026-12-25): the DocumentFragment.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by unit T5 of the 6.8.4 lane ts and by the lane's review; the repro was run again in the lane's fix step
**Severity:** Medium: silent, valid input, a wrong DOM
**Affects:** `--emit-js` on every host, whenever `CYRIUS_JSX_PRAGMA` is not set; the same on 6.8.3

## Summary

`<>a</>` is written `h(null, null, "a")`. The runtime `h` that the emitter puts in front of the file (`_ej_prelude`,
`src/backend/js/emit.cyr`) calls `document.createElement(t)` with `t` = null, and a browser makes an element named `null`
of that. The children show, inside a wrapper that the source does not have: `ul > li` and other rules of CSS that count on
the parent, and tables, lists and flex or grid containers, see `<null>` between the two. Exit 0, nothing on stderr. The guide's section
"JSX Lowering" does not say it.

With a pragma of the consumer's own the call is that runtime's matter; this is about the built-in one alone.

## Reproduction

`frag.tsx`:

```typescript
export const x = <>a<b>c</b></>;
```

`run.mjs`, beside it:

```javascript
const names = [];
globalThis.document = { createElement(t) { names.push(String(t)); return { nodeType: 1, append() {}, setAttribute() {} }; } };
await import("./frag.mjs");
console.log(JSON.stringify(names));
```

```sh
cycc --emit-js frag.tsx > frag.mjs && node run.mjs
```

| | elements made |
|---|---|
| wanted | `["b"]`, and no wrapper |
| 6.8.3 and the lane ts of 6.8.4 | `["b","null"]` |

## The question for the user

A fragment means "these children and no wrapper". In the DOM that is a `DocumentFragment`, one line in `_ej_prelude`:

```javascript
const e = t === null ? document.createDocumentFragment() : document.createElement(t);
```

Appended, a DocumentFragment empties itself into its parent. So a page that keeps the value of a fragment and calls
`.remove()`, `.replaceWith()` or `.setAttribute()` on it, or appends it twice, works today by the wrapper and would stop
working. Two answers:

1. The DocumentFragment, with a line in the guide and in the migration notes. It is what the syntax means.
2. The wrapper stays, and the guide says that a fragment is an element with the built-in `h`.

## Tests to add with the repair

A row of axis J in `tests/gates/toolchain/emit_js_rows.sh` shows the call only. The prelude's behaviour belongs in
`tests/gates/toolchain/emit_js_runs_under_node.sh`: a fixture with a fragment inside an element, one at the top, and one in
another fragment, against the stub `document` of `jsx.tsx`.
