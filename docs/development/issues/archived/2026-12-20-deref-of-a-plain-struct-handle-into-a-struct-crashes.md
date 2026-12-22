# `var l: P3 = *q;` with `q` a plain struct HANDLE (`var q: P3 = alloc(24)`) compiles and crashes — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing3, wave 2; TR-5, commit `dbbf639a6`, with TR-6 `8a7bf09a1` for a store through the handle and the review fixes `1d0053071` and `abd1e3354` for `**(&q)`. **The filed repro** exits 42 (139 before) on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine): `*q` of a struct handle is the struct q points at, as `*p` of a `*P3` is. The filing asked for the user's decision; it was answered by the agent default a20 (the coordinator's, 2026-12-20, a13 extended to every struct handle), not by the user. All four filed positions copy the record: a declaration, an assignment (`l = *q` gave 12 under a false warning), a by-value argument (`sz(*q)` SIGSEGV'd) and a field store (`o.s = *q` stored the first word); so do `return *q;`, `O { *q, 1 }`, `(*q).y`, `*(*n).p`, `*q + l`, a pointer-mode global, a closure's capture, a generic's instance, top level, and `**(&q)`. A handle of 1..7 bytes reads its own bytes. Stops compiling, as for `*p` (the agent default a27): `*q` into another struct, `*q` in a word slot (`if (*q)`, `*q % 2`, `*q == 1`, `y = *q` into an untyped y), and `*q += 1` through it. The corpus differential names no file: 0 of 5,784 compiles (every git-tracked source on four targets) and 0 of the 12 folds' 1,020 sources change. Rows: tests/gates/frontend/struct_handle_deref.sh H0 – H16, HA (tests/tcyr/crossos/struct_handle_deref.tcyr, 54 / 54 on pi, ecb, ach and cass), HK1 – HK8, mutants M-HD1 – M-HD10. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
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
