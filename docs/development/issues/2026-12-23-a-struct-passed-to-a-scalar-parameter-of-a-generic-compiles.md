# A struct passed to a scalar parameter of a GENERIC fn compiles; the same call of a plain fn is refused

**Status:** 🟡 **OPEN** — reproduced 2026-12-23 on 6.8.0 and on the 6.8.1 integration tree, the same on both.
**Placement:** 6.8.2 — the user's choice in that release's decision round: refusing it stops programs compiling.
**Discovered:** 2026-12-23, by the 6.8.1 bind lane.
**Severity:** Medium. No message, and the parameter does not hold what the call says.

## Reproduction

```cyrius
struct P3 { a: i64; b: i64; c: i64; }
var GL = P3 { 1, 2, 3 };
fn g<U>(x: U, n: i64): i64 { return n; }
syscall(60, g(1, GL) & 255);
```

compiles and exits 1, the struct's first field. With `fn h(x: i64, n: i64): i64 { return n; }` in g's place it is refused: `a struct value
cannot be passed to an integer parameter - 'GL' is the struct 'P3', passed to parameter 'n' of 'h'`.

## Acceptance

The call is refused in the plain fn's words, naming the parameter and the generic, for a parameter whose declared type does not name the
type parameter. A parameter `: U` still takes a struct. Rows for a call with and without type arguments, a generic method, and a call
from inside another generic; the tracked sources and the folds still compile. src/ changes, so seed-derive passes.
