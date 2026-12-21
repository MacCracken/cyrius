# An inline struct VALUE into a literal's `*S` element or a `: *S` return takes its first word, silently

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 on the deref lane (l680-deref, through its review fixes, 7153ea937) and on
its base (d2e154eba), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 deref review; every find stays in this release, resolved by lane sret, unit S2 (agent default a33) — never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 deref lane (unit D1, a24; its Blocked #3) and its review. Older than the lane.
**Severity:** Medium (a silent wrong value; a frame's value would dangle if its address were taken).
**Needs the user's decision:** whether an inline struct value (a global, a local, a by-value parameter) stored into a
literal's `*S` element or returned from a fn returning `*S` is its ADDRESS — as 6.7.17's D17 makes it for a `*S`
declaration (`var h: *P3 = GL;` takes `&GL`) and an `s: *S` argument (`ida(GL)`), and as 6.7.16's D19 does for `Str`
(the address, and a frame's refused as would-dangle) — or is refused. Either answer changes what a program that compiles
today computes or whether it compiles, beyond a24's decided answers (a24 covers `*p`, not an inline value).

## Reproduction

```cyrius
struct P3 { x; y; z; }
struct W { p: *P3; n; }
var GL: P3 = P3 { 7, 8, 9 };
fn rp(): *P3 { return GL; }
fn main(): i64 { var w: W = W { GL, 1 }; return rp(); }
syscall(60, main());
```

rc 0, no diagnostic, exit 7 (GL's first word as the `*P3`) on the lane's build/cycc and on d2e154eba's alike; `w.p` is 7
too (`return w.p;` in its place: exit 7). A frame's value, `fn rp(): *P3 { var l: P3 = P3 { 7, 8, 9 }; return l; }`,
compiles and returns 7 as well (taking its address would dangle).

## Cause

The literal's `*S` element (`_sfw_set` / `_istr_ldx`, src/frontend/parse/decl/struct_lit.cyr + struct_copy.cyr) and the
`: *S` return (`_istr_rdx`) take the address only for a `Str` value (D19 / D20) and for `*p` of a `*S` (a24); a plain
struct's inline value falls through to the word load. The declaration (`var p: *P3 = s;`) and the argument take `&s`
(D17's arm), so the four `*S` slots disagree.

## Acceptance

With the user's answer, `W { GL, 1 }`, `W { n: 1, p: GL }`, `W { (GL), 1 }` and `return GL;` / `return (GL);` from a fn
returning `*P3` (an inline global, a by-value parameter, a captured copy; an `#inline` fn's and a generic's at T = P3) agree
with `var h: *P3 = GL;` (its address) or are refused; a frame local's / a by-value parameter's value into a `: *S` return
is refused as would-dangle (as D19 does for `Str`) if the address answer is taken; a value of another struct stays
refused; rows on the four legs; the corpus differential names every file that changes.
