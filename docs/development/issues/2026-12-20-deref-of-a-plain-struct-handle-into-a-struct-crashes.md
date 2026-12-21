# `var l: P3 = *q;` with `q` a plain struct HANDLE (`var q: P3 = alloc(24)`) compiles and crashes

**Status:** 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
(bb41cf133), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing3, unit T8 (agent default a20) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane's review (unit T5, beside a13). Older than the lane.
**Severity:** High (a silent crash on code that compiles).
**Needs the user's decision:** whether `*q` of a struct HANDLE (a name typed `P3` holding a pointer, not `*P3`) is the
struct it points at (copy the record, as `*p` of a `*P3` does, and as a13 decided for a `Str` handle) or is refused by
name. a13 was decided for `Str` alone; either answer here changes what a program that compiles today does or whether
it compiles.

## Reproduction

```cyrius
include "lib/alloc.cyr"
struct P3 { x: i64; y: i64; z: i64; }
fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = *q; return l.x + l.y + l.z; }
syscall(60, main());
```

rc 0, no diagnostic, exit 139 (SIGSEGV). The same program with `var p: *P3 = alloc(24); .. var l: P3 = *p;` exits 42.

## Cause

`*q` of a name that is a handle (typed `P3` but holding the address of a heap record) is not read as a dereference of
a `*P3`: the inline `P3` destination takes the loaded word as a record address and copies from there. a13 (6.8.0) made
`*u` of a `Str` handle the header it points at; nothing decides it for any other struct handle.

## Acceptance

With the user's answer: `*q` of a struct handle either copies the record it points at (the repro exits 42) or is
refused by name, for a declaration, an assignment, an argument to a by-value parameter and a field store; rows on
x86_64, aarch64, cx and PE; the corpus differential names every file that changes.
