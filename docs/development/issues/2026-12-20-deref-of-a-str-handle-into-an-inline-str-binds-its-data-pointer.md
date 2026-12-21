# `var w: Str = *u;` with `u` a `Str` handle binds the header's first word (the data pointer), in silence

**Status:** 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane's head and on its base (8431d9a6e), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing's wave 2, unit T2 (agent default a13) — never 7.x.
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
