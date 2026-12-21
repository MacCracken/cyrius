# `var w: Str = *t;` with `t` an INLINE `Str` compiles and crashes

**Status:** 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
(bb41cf133), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing3, unit T8 (agent default a22) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane's review (unit T5, beside a13). Older than the lane.
**Severity:** High (a silent crash on code that compiles).
**Needs the user's decision:** whether `*t` of an inline struct value is refused by name (it is no pointer) or means
`t` itself. Either answer changes what compiles or what a program that compiles today does.

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn main(): i64 { alloc_init(); var t: Str = Str { "ab", 2 }; var w: Str = *t; return str_len(w); }
syscall(60, main());
```

rc 0, no diagnostic, exit 139 (SIGSEGV).

## Cause

`*t` of an inline `Str` loads its first word (the data pointer) and the inline destination reads that word as a header
address: the "header" is the string's bytes, and its length field a wild pointer. a13 (6.8.0) decided `*u` for a
`Str` HANDLE only; the inline value is a different shape and nothing decides it.

## Acceptance

With the user's answer: `*t` of an inline struct value is either refused by name, once, at the `*`, or reads `t`
(the repro exits 2), for a declaration, an assignment, an argument and a field store, for `Str` and any other inline
struct; rows on x86_64, aarch64, cx and PE; the corpus differential names every file that changes.
