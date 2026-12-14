# bayan's TOML reader refuses a long float with a 7-digit exponent that `f64_parse_n` now reads exactly — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rplat, wave 2; commits `c1653865c`, `2f1935fe3`: the filed repro gives the decided result and its regression rows pin it — agent default a4: fixed at bayan's source, released as bayan 1.11.4 and refolded (⛔ bayan tags 1.11.4 after cyrius 6.7.20). CHANGELOG [6.7.20] § Platforms — a cx guest's environment on every host (D16), bayan 1.11.4 refolded (a4))

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** (fold bug, bayan 1.11.3): verified 2026-12-12 on the 6.7.20 rt lane tree (`l6720-rt`, after
`e5484591b`), x86_64 Linux; `lib/bayan.cyr:10805-10806` and `:11588-11589` = bayan `src/toml_tree.cyr:30`, `:79-83`
and `:813-815` at bayan `1.11.3` (`12ffad7`).
**Placement:** 6.7.20 — repair release 2 (rplat lane, wave 2, unit L2: the bayan 1.11.4 refold; filed at the wave-1 integration, 2026-12-13) — never 7.x.
**Decision (agent default a4, the fold rule, 2026-12-13):** fixed in bayan's source, released as the PATCH 1.11.4 (pins 6.7.20) and refolded.
**Discovered:** 2026-12-12, by the 6.7.20 rt lane review (beside `issues/archived/2026-11-17-f64-parse-drops-exponent-digits-past-six.md`).
**Severity:** **Low.** Only a TOML float token longer than 65,536 bytes with an exponent past 999,999 is affected; the
document is refused by name ("float out of range"), not misread — but the value is in range and tomllib reads it.

## Summary

bayan 1.11.3 refuses a TOML float that is longer than `_TV_FLOAT_EXACT` (65,536 bytes) and has an exponent past
999,999, giving "float out of range". The reason in its source is that "the stdlib's f64_parse_n cannot read it": it
cut a 7-digit exponent short to 100,000, so `0.<1,000,000 zeros>1e1000001` (1.0) read as 0.

cyrius 6.7.20's `e5484591b` makes that premise false. `f64_parse` / `f64_parse_n` saturate the exponent past the
mantissa text's length + 400, not at 100,000, so a long mantissa that brings the value back into range is read
exactly. bayan's JSON reader, which has no such refusal, now reads the number. Its TOML reader still refuses it.
bayan's header also lists this refusal as one of four places it differs from Python's tomllib. That entry is now wrong.

## Repro

Built with the lane's `build/cycc` (from the repo root, so `include "lib/…"` resolves):

```cyrius
include "lib/bayan.cyr"
# TOML `x = 0.` + 999,700 zeros + `1e1000000` (exactly 1e299) vs the same number through JSON
var n0 = 999700;
var b = alloc(n0 + 64);
var o = 0;
memcpy(b, "x = 0.", 6); o = 6;
var i = 0;
while (i < n0) { store8(b + o, 48); o = o + 1; i = i + 1; }
memcpy(b + o, "1e1000000\n", 10); o = o + 10;
var t = bayan_toml_v_parse_buf(b, o);
if (t == 0) { var m = bayan_toml_v_last_error(); syscall(1, 1, "toml refused: ", 14); syscall(1, 1, m, strlen(m)); syscall(1, 1, "\n", 1); }
else { println("toml parsed"); }
var j = bayan_json_v_parse_buf(b + 4, o - 5);
if (j == 0) { println("json refused"); }
else { fmt_hex(bayan_json_v_float(j)); println(""); }
syscall(60, 0);
```

Output (compile rc 0, exit 0):

```
toml refused: float out of range
7e031cfd3999f7b0
```

JSON reads the same number text exactly: `0x7E031CFD3999F7B0` is exactly 1e299. tomllib also reads `x` as 1e299.

## Fix (at bayan's source, then refold)

- Drop the refusal in `src/toml_tree.cyr` (`if (n > _TV_FLOAT_EXACT && _tv_exponent(buf, xp, p2) > 999999)`). Also drop
  `_TV_FLOAT_EXACT` and its comment, and `_tv_exponent` if nothing else calls it.
- Drop the fourth tomllib-difference bullet from the header (and its row, if a test or vector pins the refusal).
- Add a row that `x = 0.<999,700 zeros>1e1000000` parses to `0x7E031CFD3999F7B0`, and that
  `x = 1<999,700 zeros>e-1000000` parses to `0x01A56E1FC2F8F359`.
- Release a bayan patch with its pin at the cyrius that carries `e5484591b` (6.7.20). Then regenerate its dist and
  re-vendor `lib/bayan.cyr` byte-identical. Never edit `lib/bayan.cyr` in place.
- This changes what bayan's TOML reader accepts: a document it refused is read. The refusal's own stated reason is
  gone, and tomllib reads the document.
