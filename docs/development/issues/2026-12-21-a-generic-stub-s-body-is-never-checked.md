# A D1 stub's body is never checked: an uncalled generic with an error in it compiles

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 on main 5d558852d and on 6.8.0's integration tip, x86_64; the released
6.7.24 refuses both repros.
**Placement:** 6.8.1 — its decision goes in 6.8.1's open round (the 6.8.0 integration's placement, 2026-12-21, the agent's
default for 6.8.0: keep D1's stub as shipped, no wrong code runs) — never 7.x.
**Discovered:** 2026-12-21, by the review of 6.8.0's lane dstub (AGENT DEFAULT a36), which makes more generics stubs.
New in 6.8.0: D1 (the user, 2026-12-20, "Refuse it as h.e is") made a generic with no scalar instance a stub, and a stub's
base body is not parsed.
**Severity:** Low (no wrong code runs: a stub has no instance, and a call at a scalar type is refused). A program 6.7.24
refused compiles under 6.8.0, and an error in a generic stays hidden until something calls it at a type that builds.
**Why filed, not fixed in 6.8.0:** checking a stub's body means parsing its base in a non-emitting mode, a change to D1's
design, and it makes such programs stop compiling again — which of the two a stub means is the user's call.

## Reproduction

```cyrius
struct P3 { x; y; z; }
var GL: P3 = P3 { 7, 8, 9 };
fn g<T>(p: *P3): T { var l: P3 = GL; l += GL; return *p; }
fn main(): i64 { return 3; }
syscall(60, main());
```

6.7.24: refused, *compound assignment to struct 'l' is refused* at 3:43. 6.8.0 (5d558852d and the tip): rc 0, exit 3,
only the unreachable-fn note. `return *p;` of a `*P3` through `: T` makes `g` a D1 stub, so `l += GL` is never read.
After AGENT DEFAULT a36 the same holds for `fn g<T>(x: T): T { var l: P3 = GL; l += GL; return l; }` (5d558852d refused
it at 3:41, because that body was not yet a stub).

## Acceptance

With the user's answer applied: either a stub's body reports every error a plain fn's would (both repros refused at the
6.7.24 position, on x86_64, aarch64, cx and PE, with a gate row each and a mutant), or the guide's generics section says
that an uncalled stub's body is not checked. The corpus differential names every file that changes.
