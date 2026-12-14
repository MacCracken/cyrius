# A struct may declare two fields of the same name — `struct D { x; x; }` compiles, and `#derive` reads only the first — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane fe, wave 1; commits `895aeffa4`: the filed repro gives the decided result and its regression rows pin it — the user's D6 (2026-12-12): warned, an error under --strict. CHANGELOG [6.7.20] § Front end — duplicate fields, struct redefinition, f64 truth tests, `#must_use` with `?`)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — met by the 6.7.19 jumpcap lane (unit H1, checking its key dispatch), 2026-12-11. The same on
6.7.18 and at the 6.7.19 integration head.
**Placement:** 6.7.20 — repair release 2 (fe lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Decision (user, 2026-12-12, at the 6.7.20 open):** D6 — Warn by default; error under --strict.
**Discovered:** 2026-12-11, by the 6.7.19 jumpcap lane (its "Blocked" line).
**Severity:** Low. A struct with two fields of the same name compiles, plain or derived; `d.x` reaches one of them, and
the two `#derive` decoders disagree on the second: `#derive(Serialize) struct D { x; x; }` then
`D_from_json_str("{\"x\":5}")` gives x = 5 and 0, the pairs form fills both.
**Decision needed (the user's):** refuse a duplicate field name at the declaration, by name (a struct that compiled
stops compiling), or keep it and define which field a name reaches (and what the derive does).

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/result.cyr"
include "lib/fnptr.cyr"
include "lib/io.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
struct D { x; x; }
alloc_init();
var d = D_from_json_str("{\"x\":5}");
fmt_int(load64(d)); fmt_int(load64(d + 8));
syscall(60, 0);
```

prints `5` then `0`; the pairs form (`D_from_json(bayan_json_parse(..))`) gives `5` and `5`.

## Acceptance

The user's choice, with rows in the struct / derive gates; the guide's struct section states the rule.
