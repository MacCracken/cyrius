# `--emit-js` drops the space between JSX text and what stands next to it: `Hi {name}` becomes `"Hi", name`, exit 0 — RESOLVED

> ✅ **RESOLVED in v6.8.4** (held to the user's D1). JSX text keeps its blanks, a character reference is its character, and an attribute's string has no escapes; every filed row comes out right. Rows: `emit_js_rows.sh`. CHANGELOG [6.8.4])

**Status:** ✅ **RESOLVED in v6.8.4** (see the banner). Was: 🟡 **OPEN** — filed 2026-12-25; every row below was run that day on the released 6.7.24 and 6.8.3
(`cycc --emit-js`, exit 0 and nothing on stderr for each), and the cause read in the source at `c7995c869`.
**Placement:** 6.8.4 — the TypeScript lane, with [the keyword names](2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md) and [the constructs](2026-12-25-yeo-cy-test-emit-js-drops-constructs-silently.md) (2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, in secureyeoman's `yeo-cy-test` (`web/app.tsx`): the page read "Sign into add notes" where the
source has `<a href="#/login">Sign in</a> to add notes`
**Severity:** Medium — silent wrong output: the JavaScript is valid, so `node --check` cannot catch it, and it shows only
as run-together words on the page
**Affects:** cycc 6.7.24 and 6.8.3 (tested); other versions not tested
**Related:** [constructs left out](2026-12-25-yeo-cy-test-emit-js-drops-constructs-silently.md),
[keyword names](2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md)

## Summary

JSX removes the whitespace around a text only where it contains a line break. On one line, spaces are part of the text. The
emitter trims both ends of every text, so words run together wherever a text meets an element or an `{expression}`.

## Reproduction

```sh
printf '%s\n' 'f(<p>Hi {n}</p>);' | cycc --emit-js | tail -1; echo "exit $?"
```

The middle column is what esbuild makes of the same line (`--jsx=transform --jsx-factory=h`).

| Source | JSX | Emitted |
|---|---|---|
| `<p>Hi {n}</p>` | `h("p", null, "Hi ", n)` | `h("p", null, "Hi", n)` |
| `<p>{n} left</p>` | `h("p", null, n, " left")` | `h("p", null, n, "left")` |
| `<p>{n} of {m}</p>` | `h("p", null, n, " of ", m)` | `h("p", null, n, "of", m)` |
| `<p>{a} {b}</p>` | `h("p", null, a, " ", b)` | `h("p", null, a, b)` |
| `<p>x <b>y</b></p>` | `h("p", null, "x ", h("b", null, "y"))` | `h("p", null, "x", h("b", null, "y"))` |
| `<p><a>x</a> y</p>` | `h("p", null, h("a", null, "x"), " y")` | `h("p", null, h("a", null, "x"), "y")` |

Two neighbouring rules of JSX text are missing as well:

| Source | JSX | Emitted |
|---|---|---|
| `<p>`, `··one`, `··two`, `</p>` on four lines (`·` is a space) | `"one two"` | `"one···two"` |
| `<p>a &amp; b &copy; &#65;</p>` | `"a & b © A"` | `"a &amp; b &copy; &#65;"` |
| `<p title="a &amp; b">` | `{ title: "a & b" }` | `{ title: "a &amp; b" }` |

The default `h` prelude adds text as text nodes, so an entity shows on the page as its source.

## Root cause

`_ej_jsx_text` in `src/backend/js/emit.cyr` skips spaces, tabs and line ends at both ends of the span whatever they are, and
then turns each line end inside it into one space, keeping the indentation after it. Nothing in it decodes entities.

## Proposed fix

The rule JSX compilers use: split the text into lines; trim the start of every line but the first and the end of every line
but the last; drop the lines that are then empty; join the rest with one space; emit nothing when nothing is left. A
text of spaces alone on one line is then kept, and one that spans lines is dropped, as today. Decode `&name;`, `&#n;` and
`&#xn;` in texts and in quoted attribute values, or refuse them by name. The tables above can serve as the regression rows.
Not tried.

## Consumer-side workaround

`yeo-cy-test` writes such texts as expressions, which the emitter keeps: `<a href="#/login">Sign in</a>{" to add notes"}`.
