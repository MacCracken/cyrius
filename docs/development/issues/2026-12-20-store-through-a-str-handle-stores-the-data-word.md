# `*u = t;` through a `Str` handle stores `t`'s data word into u's first field, in silence

**Status:** 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
(bb41cf133), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing3, unit T8 (agent default a21) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane's review (unit T5, beside a13). Older than the lane.
**Severity:** Medium (a silent wrong value).
**Needs the user's decision:** whether a store THROUGH a `Str` handle (`*u = t`) is read as `*p = t` through a `*Str`
(which is refused: "cannot store the inline Str 't' through a pointer - its header lives in this frame and would
dangle") or does something else. inline_str_value.sh HSK1-HSK3 pin today's behaviour as kept; changing it changes
what compiles.

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn main(): i64 { alloc_init(); var u = str_from("abc"); var t: Str = Str { "xy", 2 }; *u = t; return str_len(u); }
syscall(60, main());
```

rc 0, no diagnostic, exit 3: u's data pointer now points at "xy" while its length stays 3 (a header that reads past
the string). With `var p: *Str = str_from("abc"); .. *p = t;` the store is refused (rc 1, the message above).

## Cause

a13 (6.8.0) made the READ `*u` of a `Str` handle the header it points at; the store destination keeps
`_hl_dpsid_p`, so `*u = t` is a one-word store of t's first field (its data pointer) at u's address.

## Acceptance

With the user's answer: `*u = t` through a `Str` handle behaves as `*p = t` through a `*Str` does (refused by name in
the repro) or as the user decides, for a handle local, parameter, global and field; HSK1-HSK3 re-pinned; rows on
x86_64, aarch64, cx and PE; the corpus differential names every file that changes.
