# `return *p;` of a `*P3` from a fn returning `*P2` compiles silently and returns P3's first word — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane sret, wave 4; SR-1, commit `be4f74045`. **The filed repro** is refused at the `*`: rc 1, one error at 5:30, no binary, on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine). The error is *cannot return '\*p', which is the struct 'P3', from 'rpo', which returns '\*P2' - return 'p' itself, or bind a field*; through 6.7.24 the repro compiled with no diagnostic and exited 10. The filing asked the user to choose a warning or a refusal; the agent default a32 (the coordinator's, 2026-12-21) answered it with a refusal, not the user. Every filed spelling is refused: `((*p))`, `**pp` of a `**P3` and `*q` of a P3 handle, in an `#inline` fn (once, at its definition) and in a generic's instance. So are `*n.p` and `*gx()`, and, beyond a32's text, a `*Str`, `**P2`, `**P3`, `*u8`, `*i64` or `*S1` return, as the literal element refuses the value. As filed, `return *p;` into a `*P3` stays p (a24), and an untyped return of `*p` stays the first word; a struct of 8 B or less and a `Str` keep their word. The filing's "an `i64` return of `*p` stays the first word" was not so: that return did not compile through 6.7.24 either. It is 6.7.17's D111 refusal, unchanged (RK2). The corpus differential: no file in the repo or in the 12 folds changes (2,904 and 2,632 compiles). Met beside it and fixed in the lane, with no issue file (SR-2 – SR-6 and the review fix SR-4r): a struct call result returned from a pointer fn, and the D1 stub read at a return. Rows: tests/gates/frontend/struct_handle_deref.sh R0 (the repro verbatim), R1a – R1f, R2a – R2c and R3a – R3g (RED on f8bc6e778), RK1 – RK4 (regression), mutants M-PR1 – M-PR9; tests/tcyr/crossos/struct_handle_deref.tcyr `run_rx`, 103 / 103 on pi, ecb, ach and cass. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on the deref lane (l680-deref, through its review fixes, 7153ea937) and on
its base (d2e154eba), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 deref review; every find stays in this release, resolved by lane sret, unit S1 (agent default a32) — never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 deref lane (unit D1, a24; its Blocked #2) and its review. Older than the lane.
**Severity:** Low (a silent wrong value: the returned `*P2` is the integer in P3's first field).
**Needs the user's decision:** warn or refuse it. The same source in every other `*P2` slot is judged: `var h: *P2 = *p;`
warns *assigning non-pointer to typed pointer* (and takes the first word), a literal's `*P2` element `W2 { *p, 1 }` and an
`s: *P2` argument `idb(*p)` are refused (struct_handle_deref.sh PK3-PK5). Only the `: *P2` return takes the word in
silence. Refusing it, as the element and the argument are refused, stops a program that compiles today — beyond a24's
decided answers (a24 covers `*p` of a `*S` into a slot of the SAME S).

## Reproduction

```cyrius
include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
fn rawq(): *P3 { return alloc(24); }
fn rpo(p: *P3): *P2 { return *p; }
fn main(): i64 { alloc_init(); var p: *P3 = rawq(); p.x = 10; return rpo(p); }
syscall(60, main());
```

rc 0, no diagnostic, exit 10 (p.x read as the `*P2`) — on the lane's build/cycc and on d2e154eba's alike.

## Cause

The return arm `_istr_rdx` (src/frontend/parse/decl/struct_copy.cyr) asks `_psv_vdx` with the fn's `*T` record
(`_psv_rsid`, here P2); a `*P3` source does not match, so it answers 0 and the ordinary return evaluates `*p` as a word.
No later reader of the return value judges a struct-typed dereference against the fn's `*S` record, as the declaration's
typed-pointer check, the literal element (`_sfw_*`) and the argument check do.

## Acceptance

With the user's answer (a warning in the declaration's words, or a refusal in the element's / argument's words), `return
*p;`, `return ((*p));`, `return **pp;` of a `**P3` and `return *q;` of a P3 handle from a fn returning `*P2` (an `#inline`
fn's and a generic's at a struct T alike) are judged as `var h: *P2 = *p;` / `W2 { *p, 1 }` are; `return *p;` into a
`*P3` stays p (a24) and an untyped / `i64` return of `*p` stays the first word; rows in struct_handle_deref.sh on the four
legs; the corpus differential names every file that changes.
