# `return *p;` of a `*P3` from a fn returning `*P2` compiles silently and returns P3's first word

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 on the deref lane (l680-deref, through its review fixes, 7153ea937) and on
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
