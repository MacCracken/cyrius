# A D1 stub's body is read for its syntax only: an uncalled generic with a type error in it compiles — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane bind, commit `c54ccd94d`, by the user's D4. The filed program is refused at the definition, in a plain fn's words and place. A generic, a generic method and a trait default nothing calls report every error that holds at every `T`; a use of a `T` value is left to each instance, and so are the four shapes the guide names. Rows: tests/gates/frontend/stub_body_type_checked.sh, 80 mutants. ecb, ach, pi and cass refuse both filed repros). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on main 5d558852d and on 6.8.0's integration tip, x86_64; the released
6.7.24 refuses both repros.
**Placement:** 6.8.1 — bind lane, wave 1, unit B2 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Decision (user, 2026-12-22, at the 6.8.1 open):** D4 — an uncalled generic's body reports every type error a plain fn's would.
**Discovered:** 2026-12-21, by the review of 6.8.0's lane dstub (AGENT DEFAULT a36), which makes more generics stubs.
Older than 6.8.0: since 6.7.16's D1 a generic with no scalar instance is a stub and its base body is not parsed (6.7.24
compiles `fn g<T>(x: T): T { var l: P3 = GL; l += GL; var y: T = mkp(); return y; }` uncalled). 6.8.0's typing lane
(TY-9 – TY-11, `_unp_run`) reads a never-called stub once for its syntax; a refusal that reads a type is reported there
only in some shapes (`_unp_local`), and `l += GL` on a struct local is not one. 6.8.0's sret lane and a36 make more
generics stubs, so a body 6.7.24 compiled as a base, and checked, is now a stub.
**Severity:** Low (no wrong code runs: a stub has no instance, and a call at a scalar type is refused). A program 6.7.24
refused compiles under 6.8.0, and an error in a generic stays hidden until something calls it at a type that builds.
**Why filed, not fixed in 6.8.0:** checking a stub's body for every type rule means parsing its base in a non-emitting
mode, a change to D1's design, and it makes such programs stop compiling again — which of the two a stub means is the
user's call.

## Reproduction

```cyrius
struct P3 { x; y; z; }
var GL: P3 = P3 { 7, 8, 9 };
fn g<T>(p: *P3): T { var l: P3 = GL; l += GL; return *p; }
fn main(): i64 { return 3; }
syscall(60, main());
```

6.7.24: refused, *compound assignment to struct 'l' is refused* at 3:43 (its base was no stub then). 6.8.0 (5d558852d and
the tip): rc 0, exit 3, only the unreachable-fn note. `return *p;` of a `*P3` through `: T` makes `g` a D1 stub (sret's
SR-4), so `l += GL` is read only for its syntax.
After AGENT DEFAULT a36 the same holds for `fn g<T>(x: T): T { var l: P3 = GL; l += GL; return l; }` (5d558852d refused
it at 3:41, because that body was not yet a stub).

## Acceptance

With the user's answer applied: either a stub's body reports every error a plain fn's would (both repros refused at the
6.7.24 position, on x86_64, aarch64, cx and PE, with a gate row each and a mutant), or the guide's generics section says
that an uncalled stub's body is not checked. The corpus differential names every file that changes.
