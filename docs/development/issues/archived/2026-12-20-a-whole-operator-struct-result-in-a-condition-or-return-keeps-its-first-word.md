# A whole operator struct result in a condition, an index, `match` or a `return` from `: i64` keeps its first word in silence — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing, wave 2; commit `d1e3ebd1b` (TY-5), with `5ca892e23` (TY-6) met beside it and its review fix `a832c6880`. Both filed programs, verbatim, no longer compile, where each exited 42 with no diagnostic. They give *a struct value cannot be used as an integer - 'H_add' returns the struct 'H'* at 4:60, and *a struct value cannot be returned as i64 - 'H_add' returns the struct 'H'* at 3:26. This holds on x86_64, aarch64, cx and PE. The rule is a11, the coordinator's agent default (2026-12-20) and not the user's decision: 6.7.17's D111 where an operator applies last. Every slot where `h.me()` is refused now refuses a whole overloaded-operator struct result over 8 bytes, in D111's words naming the operator's fn. The slots are `if`, `while`, `elif`, `switch`, an if-expression's or a `for` condition, an index (a read or a store's), a range bound, `match`, a builtin's argument, and `return h + h;` / `return (h + h);` from a scalar fn. This covers every operator shape, in a fn, a closure, a generic's instance and at top level. These keep their meaning: a result of 8 bytes or less, a `: *T` operator fn's pointer, a struct destination, a field of the result (`(h + h).a`), an operand after an integer one or under `!`, and a fn with no declared return. Corpus differential (x86_64 1,548; aarch64, cx and PE 1,423 each) and the 12 folds' 1,020 sources: 0 files change. Rows: tests/gates/frontend/struct_result_type_refused.sh SO0 / SO0b (the repros verbatim), SO1 - SO22, SOH (12 shapes x 4 readers), SOK1 - SOK6, and SOX on aarch64, cx and PE, with mutants M-SO2 - M-SO5. Met here: a value in `sizeof` is one error, in tests/gates/diagnostics/type_name_refused.sh sz_value_*. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane's head and on its base (8431d9a6e), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing's wave 2, unit T3 (agent default a11) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane (unit T1, met beside D1) and its review. Older than the lane.
**Severity:** Medium (a silent wrong value).
**Needs the user's decision:** refusing it changes what compiles. 6.7.17's D111 refuses a struct value in these
slots when it is a name, a field, a call or a method's result; a whole OVERLOADED-OPERATOR result there is not judged.

## Reproduction

```cyrius
struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
impl H { fn me(self): H { return self; } }
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; if (h + h) { return h.a + h.a; } return 1; }
syscall(60, main());
```

rc 0, no diagnostic, exit 42: the condition reads the 24-byte result's first word. `if (h.me())` in the same place is
refused (*a struct value cannot be used as an integer - 'H.me' returns the struct 'H'*).

```cyrius
struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
fn f(h: H): i64 { return h + h; }
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; return f(h); }
syscall(60, main());
```

rc 0, no diagnostic, exit 42 (the first word returned as the fn's i64).

Measured on the same H / H_add (x86_64, lane head and base alike): `while (h + h)` 42, `b[h + h]` 42 (the first word as
the index), `match h + h { 42 => .. }` 42, `return (h + h);` from `: i64` 42 — each rc 0, no diagnostic. The slots that
already refuse it: `take(h + h)` with `take(x: i64)` (*a struct value cannot be passed to an integer parameter -
'H_add' returns the struct 'H', passed to parameter 'x' of 'take'*) and `x = h + h;` with an untyped `x` (*cannot
assign 'x' from 'H_add', which returns the struct 'H' - ..*).

## Cause

D111's factor-judged slots (a condition, an index, a `match` scrutinee, a `return` from a scalar fn) read the value's
struct through its first token (`_ssv_at`, src/frontend/parse/deref_store.cyr: a name, `*`, and since 6.8.0 `(` and
`callptr`); an operator applied last to struct operands (`h + h`) is typed no struct there, so the slot takes the
word. The argument and assignment slots judge the operator's result after the parse (`_sop_*` / `_dsr_rec`), which is
why `take(h + h)` and `x = h + h` are refused.

## Acceptance

With the user's answer: if refused, every D111 slot refuses a whole operator struct result in the words it uses for
`h.me()` (`if`, `while`, an index, a range bound, `match`, a for condition, `return` / `return (..)` from a scalar fn),
an 8-byte-or-smaller result keeps D111's rule for its size, and the corpus differential names every file that
changes; rows on x86_64, aarch64, cx and PE.
