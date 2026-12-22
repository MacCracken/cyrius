# `var w: Str = *u;` with `u` a `Str` handle binds the header's first word (the data pointer), in silence — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing, wave 2; commits `54e27fbc7` and `673afaf03` (TY-15, TY-16), with `2861ae799` (TY-17) met beside them. The filed program, verbatim, gives 22 where it gave 2, with no warning. This holds on x86_64 (also under `CYRIUS_IR=1`, `CYRIUS_IR=3` and `CYRIUS_DCE=1`), aarch64, cx and PE, and `var u: Str = str_from("ab");` gives the same. The rule is a13, the coordinator's agent default (2026-12-20) and not the user's decision: `*u` of a `Str` handle is the header u points at, as `*p` of a `*Str` is since 6.7.15's D14. That holds in every slot `*p` fills: a typed declaration and an assignment copy the header, an argument to a `Str` parameter and a field store pass or store u, and `(*u).len` reads it (it was refused). A handle is a local or parameter typed `Str` that is no inline header, a `Str` handle global, a closure's capture of one, a `Str` field, or a `: Str` call or method. An untyped word (`var v = load64(x)`) keeps its word load. Beyond a13's text, two shapes are refused by name: `*u` into another struct (`var l: P2 = *u;`), and a zone `var W: Str = *U;` whose untyped `U` the zone types only after that line. A store through a handle (`*u = t`) is not this issue: lane typing3's a21 answers it in this release. W21 (`var si: Str = *s;`) is re-pinned: si is an inline copy now, so D3 warns. Met beside it: a `Str` handle in parentheses (`(u.clone()).len`, `(w.s).len`) is read through. Corpus differential (5,821 compiles over four targets) and the 12 folds' 1,076 sources: no file changes but the new rows. Rows: tests/gates/frontend/inline_str_value.sh HS1 - HS5, HS5b and HSK1 - HSK3, with 14 declared mutants; tests/tcyr/crossos/inline_str_value.tcyr `hs_*` and R_TOP26, 300 assertions, on x86_64, qemu-aarch64, cxvm, wine, ecb, ach, cass and pi; indirect_call_args_checked.sh W21 and S7. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane's head and on its base (8431d9a6e), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing's wave 2, unit T5 (agent default a13) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane (unit T2, met beside D3) and its review. Older than the lane.
**Severity:** Medium (a silent wrong value).
**Needs the user's decision:** whether `*u` of a `Str` HANDLE is the struct (copy the header, as `*p` of a `*Str`
does since 6.7.15's D14) or is refused. Either answer changes what a program that compiles today computes or whether
it compiles.

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn st(s: Str, k: i64): i64 { return str_len(s) * 10 + k; }
fn main(): i64 { alloc_init(); var u = str_from("ab"); var w: Str = *u; return st(w, 2); }
syscall(60, main());
```

rc 0, no diagnostic, exit 2 where 22 is meant: `w` holds the header's first word (the data pointer), so `str_len(w)`
reads 0. `var u: Str = str_from("ab");` gives the same. With `p: *Str` (`var w: Str = *p;`) the header is copied
(6.7.15's D14) and the call gives 22.

## Cause

A `Str` handle (`str_from(..)`'s result held in an untyped or `Str`-typed name) is a pointer to a heap header, but it
is not typed `*Str`, so `*u` is a plain word load; the inline `Str` destination takes that word as its header's first
field. Nothing decides what `*u` of a handle is. The `si` in tests/gates/frontend/indirect_call_args_checked.sh's W21
(`var si: Str = *s;`) has this shape.

## Acceptance

With the user's answer: `*u` of a handle either copies the header into the inline `Str` (the repro gives 22) or is
refused by name; the same answer for an assignment, a typed declaration, an argument to a `Str` parameter and a field
store; rows on x86_64, aarch64, cx and PE; the corpus differential names every file that changes.
