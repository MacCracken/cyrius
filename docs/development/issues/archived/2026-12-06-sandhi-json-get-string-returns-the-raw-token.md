# sandhi: `sandhi_json_get_string` returns the raw JSON token — escapes undecoded, `null` as "null" — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (sandhi 1.14.8, `666203c` / `d5801b6`, vendored byte-identical by the refold lane, commit ff6bc1895; the user's D8, 2026-12-11 — "Decode"): `sandhi_json_get_string(_a)` decodes the JSON string (escapes, `\uXXXX` and surrogate pairs to UTF-8; an invalid escape, a lone surrogate or `\u0000` gives 0, sandhi's own rule beyond D8's text), a JSON `null` gives 0, a number / bool / object / array keeps its token text; `sandhi_json_get_raw(_a)` returns the raw token; `sandhi_json_get_int(_a)` reads `true` as 1, `false` / `null` as 0. CHANGELOG [6.7.19]

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (sandhi 1.13.7, x86_64 Linux), 2026-12-06.
**Decision (user, 2026-12-11, D8 — "Decode"):** `sandhi_json_get_string(_a)` decodes; `null` gives 0; a number / bool /
object / array keeps its token text; `sandhi_json_get_raw(_a)` keeps the raw token; fixed at sandhi's source and
released as sandhi 1.14.8.
**Discovered:** 2026-12-06, by yantra 1.2.0. Its WebDriver / Appium string reads (`yantra_eval_str`, `yantra_url`,
`yantra_mobile_source`) went through `sandhi_json_get_string(body, "value")` and returned escaped text. CDP's reads go
through bayan and returned decoded text.
**Severity:** Medium (stdlib contract). Every caller that reads a JSON string value through sandhi gets the wire form
of any value with a quote, a backslash, a newline or a non-ASCII escape. A JSON `null` comes back as the string
`"null"`, so a caller cannot tell "absent" from the text `null`. This affects every `sandhi_wd_*` / `sandhi_ap_*`
consumer that reads a response's `value`.

## Summary

The doc comment says "Extract a string at the dotted path". The function returns the bytes of the token's range
(`_sandhi_json_path_range_a`), with only the surrounding quotes stripped:

| `value` in the body | returned |
|---|---|
| `"a\nb \"q\" é"` | `a\nb \"q\" é` (backslashes and all) |
| `true` / `false` | `"true"` / `"false"` |
| `null` | `"null"` |
| `5` | `"5"` |

`sandhi_json_get_int` is `atoi` of that text, so `true` reads as 0.

## Reproduction

```cyrius
# with lib/sandhi.cyr and its deps included
var a = sandhi_json_get_string("{\"value\":\"a\\nb \\\"q\\\"\"}", "value");   # -> a\nb \"q\"  (8 escape bytes kept)
var b = sandhi_json_get_string("{\"value\":null}", "value");                  # -> "null", not 0
```

A WebDriver body is enough on its own: `{"value":"line1\nline2"}` from Get Element Text comes back with a backslash and
an `n`.

## Ask

Decide the contract:
- **Either** decode: return the unescaped string for a JSON string, and 0 for `null` (and arguably for a non-string).
  Add a separate raw accessor for callers that want the token;
- **or** keep the raw behaviour and say so: rename it, or document "the raw token, undecoded, `null` as text". Then
  point string readers at bayan's `json_v_*` tree, which decodes.

Either way, `sandhi_json_get_int` should not read `true` as 0 silently.

## What yantra does meanwhile

`src/protocol/webdriver.cyr` reads every W3C response value with bayan (`json_v_parse_buf` + `json_v_str`) in
`_wd_value_str` / `_wd_value_int`. It never calls `sandhi_json_get_string` for a value. yantra CHANGELOG [1.2.0].
