# `*u = t;` through a `Str` handle stores `t`'s data word into u's first field, in silence — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing3, wave 2; TR-6, commit `8a7bf09a1`, on TR-5 `dbbf639a6`, with the review fix `1d0053071` for `**(&q) = ..`. **The filed repro**'s `*u = t;` is refused, one error at 4:92 on the x86_64, aarch64, cx and PE compilers, as `*p = t` through a `*Str` is (6.7.13's D7 (1)): *cannot store the inline Str 't' through a pointer - its header lives in this frame and would dangle*; it exited 3 with no message. The filing asked for the user's decision; it was answered by the agent default a21 (the coordinator's, 2026-12-20), not by the user. The same for a handle local, parameter, global and `Str` field (S0, S1a – S1c). `*u = gt` and `*u = *p` write the address into u's data word and keep its length, as through a `*Str` (D7 (1), 6.7.16's D73), where they wrote the data word; `*u = mkq()` keeps its refusal, in a `*Str`'s words. Beyond the filing, through a plain struct handle a store copies as through a `*P3` (`*q = l`, `*q = mk3(5)`, `*q = *p2` and `*q = GT` compile; `*q = p2` and `*q = h2` copy the record; a 1..7-byte handle stores its own bytes), and `*q += 1` is refused (the agent default a27). inline_str_value.sh HSK1 – HSK3, which pinned the one-word store, are re-pinned to these answers (HSK1b keeps its untyped half). `_hl_dpsid_p` is gone: a read and a store through a handle ask one typer. The corpus differential names no file: 0 of 5,784 compiles on four targets and 0 of the 12 folds' 1,020 sources change. Rows: tests/gates/frontend/struct_handle_deref.sh S0 – S8 (+ M-HS1) and tests/tcyr/crossos/struct_handle_deref.tcyr's run_stores and run_str (the file 54 / 54 on pi, ecb, ach and cass at the lane's head). CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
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
