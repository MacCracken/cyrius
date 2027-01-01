# Four places that still take what their twin refuses: a `Str` field, a handle from a destructure, a `: Str` call through `&f`, an operator's operand — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (commits f96859dfd A, f640fe4d2 B, 9e5eaa286 C, 45cd1dd44 D; with them 65d3391e2, 3a9518717 and
d26725aa7): each program is refused at the value, in its twin's words. Rows SF, DM, SW and OP of refused_in_every_spelling.sh. CHANGELOG [6.8.8], *Is
refused now*.
Was: 🟡 **OPEN** — each program below was run with 6.8.6 and with 6.8.7, 2026-12-30: both have each defect.
**Placement:** 6.8.8 (the user, 2026-12-30: "Next release picksup the issues"). The rule is decided (the user, 2026-12-29: "Refuse every spelling"), what is left is the work.
**Discovered:** 2026-12-29 and 2026-12-30, by the reviews of 6.8.7's lanes U and V
**Severity:** Medium: a crash (D) or a wrong value (A, B) with no message, or with a warning only (C)
**Affects:** cycc 6.8.6 and 6.8.7 on x86_64; 6.8.7 gives all four on aarch64 and riscv64 too, under qemu. The causes are in the front end

6.8.7 refuses a wrong value in every spelling that its table names (CHANGELOG [6.8.7], *Is refused now*). These four are the same class, older, and were
met too late for it.

## Reproduction

**A. A `Str` field takes the address of any struct.** Exits **8**, a word of `g`; a struct field in its place refuses it, *cannot copy '&g' into a struct
field of a different struct type*:

```cyrius
include "lib/syscalls.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct W { st: Str; n: i64; }
var g: P = P { 7, 8 };
fn m(): i64 { var w: W; w.st = &g; return str_len(w.st); }
alloc_init();
syscall(60, m());
```

**B. A handle takes a pointer to another struct from a destructure.** Exits **34**. With `var h: *S = &o2;` in the handle's place it is *cannot assign
'h: \*S' from value 2 of 'f', a '\*Z' - a pointer to a different struct type*:

```cyrius
struct S { a: i64; b: i64; }
struct Z { z: i64; y: i64; }
var gz: Z = Z { 3, 4 };
fn f(): (i64, *Z) { return (1, &gz); }
fn m(): i64 { var a = 0; var o2 = S { 1, 2 }; var h: S = &o2; a, h = f(); return h.a * 10 + h.b; }
syscall(60, m());
```

**C. A `: Str` call through `&f` in a struct's place.** Exits **2**, only `o.a` was written, with the warning *assigning non-pointer to typed pointer*;
`o = mks();` is *cannot copy 'mks' into a variable of a different struct/vector type*:

```cyrius
include "lib/syscalls.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P { a: i64; b: i64; }
fn mks(): Str { return str_from("abc"); }
fn m(): i64 { var o: P = P { 1, 2 }; o = callptr(&mks); return o.b; }
alloc_init();
syscall(60, m());
```

**D. A call of two values as the operand of a struct's operator.** SIGSEGV, with no message; `callptr(&two)` in its place too. `S_add(o, two())` is
refused:

```cyrius
struct S { a: i64; b: i64; }
fn S_add(x: S, y: S): S { var r = S { x.a + y.a, x.b + y.b }; return r; }
fn two(): (i64, i64) { return (3, 4); }
fn m(): i64 { var o = S { 1, 2 }; var r: S = o + two(); return r.a * 10 + r.b; }
syscall(60, m());
```

## Acceptance

Each program is refused once, at the value, in the words that its twin gets, on every target, in a function, at top level, in a closure and in a generic.
The rows go into `tests/gates/frontend/refused_in_every_spelling.sh`. The sources of this tree and of the folds are counted before and after, as 6.8.7's
lanes did.
