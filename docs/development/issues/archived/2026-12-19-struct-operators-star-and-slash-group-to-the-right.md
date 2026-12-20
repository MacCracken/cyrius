# Struct operators `*` and `/` group to the right: `a / b / c` is `a / (b / c)`, and `q * q * 2.0` with a dot-product `mul` crashes — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane sops, wave 4; commits `39440e3b0` and `ef3f1c543`, SO-1 and SO-4, with what was met on the way, `6cc6bdc40`, `85c752bfc`, `577298efb`, `9669147c9` and `dacc6b743`, and the review fixes `be09e8fc9`, `7c4c6a1c4`, `cdb308a57`, `86cb9905b`, `96b6dd0e8` and `c28114676`. Repro 1 prints 2, 50, 200, 85, 95 and 2: every line is the table's "Left to right" column, where `a / b / c` was 50 and `a / b * c` was 2. Repro 2, verbatim, exits 4, where it was 139 on x86_64 and aarch64. The rule is a17, an agent default and not the user's decision: the right operand of `*` and `/` is one factor, and the chain goes on with the result, a struct by its own operator fn and a number as that number. Each of the seven spellings under repro 2 is one error at the argument, `cannot pass an f64 to struct parameter 'o' of 'R.mul' - it takes the struct 'R'` (`an integer` for the two with 5); `q * &q` still gives 2. A constant `0`, a bool's `const` and, with lane icall, `callptr(&f, .., 5)` and `fncallN` are refused too. `v * n % 4`, `<<`, `>>`, `>>>`, `*|` and `*?` where `v * n` is a struct, which were `v * (n % 4)`, are refused by name (SO-8, commits `e7072186b` and `c6baa420b`, at the integration). Not covered, older and left to the user: a run-time bool for such a struct, a number for a `*S` parameter, an `f64` variable for a tuple parameter. Rows: tests/tcyr/crossos/struct_operator_grouping.tcyr (169 assertions: x86_64, qemu-aarch64, cxvm, wine, ecb, ach, cass and pi), operator_float_result.tcyr (40), tests/gates/frontend/struct_operand_refused.sh (264 rows, 53 mutants) and indirect_call_args_checked.sh R22 - R24. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🔴 **OPEN**, measured on the 6.7.23 base (b14e7d775) and on the flang lane's compiler, 2026-12-19, x86_64 and
aarch64 (qemu): the same on both, so no 6.7.23 change caused it.
**Placement:** 6.7.23 — found by the 6.7.23 flang review; lane sops.
**Decided (agent default a17, 2026-12-19; the release's decision round was closed):** the chain groups left to right, as `+` / `-` on
structs and every scalar operator do, and a float or a constant given for a by-value struct parameter over 8 bytes is refused by name.
**Discovered:** 2026-12-19, by unit F2 of lane flang while writing `operator_float_result.tcyr`; confirmed by its review.
**Severity:** Medium. A silent wrong value for `/` (and for a `*` that is not associative), and a SIGSEGV from source the
compiler accepts without a warning.

## Repro 1: the grouping

```
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
struct N { v: i64; pad: i64; }
impl N {
    fn add(self, o: N): N { var r: N; r.v = self.v + o.v; r.pad = 0; return r; }
    fn sub(self, o: N): N { var r: N; r.v = self.v - o.v; r.pad = 0; return r; }
    fn mul(self, o: N): N { var r: N; r.v = self.v * o.v; r.pad = 0; return r; }
    fn div(self, o: N): N { var r: N; r.v = self.v / o.v; r.pad = 0; return r; }
}
fn show(s, v): i64 { syscall(1, 1, s, strlen(s)); fmt_int(v); syscall(1, 1, "\n", 1); return 0; }
fn f(): i64 {
    var a = N { 100, 0 }; var b = N { 10, 0 }; var c = N { 5, 0 };
    var p = a / b / c;   show("a / b / c = ", p.v);
    var q = a / b * c;   show("a / b * c = ", q.v);
    var r = a * b / c;   show("a * b / c = ", r.v);
    var s = a - b - c;   show("a - b - c = ", s.v);
    var t = a - b + c;   show("a - b + c = ", t.v);
    var u = (a / b) / c; show("(a / b) / c = ", u.v);
    return 0;
}
f();
syscall(60, 0);
```

| Expression (100, 10, 5) | Printed | Left to right |
|---|---|---|
| `a / b / c` | **50** | 2 |
| `a / b * c` | **2** | 50 |
| `a * b / c` | 200 (computed as `a * (b / c)`) | 200 |
| `a - b - c` | 85 | 85 |
| `a - b + c` | 95 | 95 |
| `(a / b) / c` | 2 | 2 |

## Repro 2: the crash

```
struct R { a: f64; b: f64; }
impl R { fn mul(self, o: R): f64 { return self.a * o.a + self.b * o.b; } }
fn f(): i64 { var q = R { 1.0, 1.0 }; var d: f64 = q * q * 2.0; return f64_to(d); }
syscall(60, f());
```

Compiles with no warning and dies with SIGSEGV (exit 139) on x86_64 and aarch64. `(q * q) * 2.0` is 4 on the lane's compiler.
Grouped to the right, `q * 2.0` runs first: `2.0` reaches `R.mul` as its struct operand `o`, and the bits of 2.0 are read as
an address.

That step crashes by itself, whatever the grouping: a scalar given for a by-value struct parameter over 8 B is accepted in
every spelling. With the `R` above and `fn take(o: R): f64 { return o.a; }`, each of `q * 2.0`, `q * d` (`d: f64`), `q * 5`,
`q.mul(2.0)`, `R_mul(q, 2.0)`, `take(2.0)` and `take(5)` compiles without a diagnostic and exits 139, on the base and on the
lane's compiler. `q * &q` (an address) is valid and gives 2: the parameter takes the struct's address as a word, so a refusal
can cover a typed f64 / f32 and a constant, not every word.

## Cause

`_op_rhs` (`src/frontend/parse/fn/call_agg.cyr:846`) parses the right operand of an overloaded operator with `PARSE_TERM` for
all four operators. A term takes every following `*`, `/` and `%`, so for `*` and `/`, themselves term-level, the right operand
swallows the rest of the chain. For `+` / `-` a term is the right operand, and those chains are left to right. The guide does
not state a grouping for overloaded operators.

## What a fix covers

- If the answer is left to right: `*` and `/` (both callers of `_op_rhs` in `src/frontend/parse/expr/term.cyr`, lines 746 and
  821) take a factor as their right operand and the chain continues on the result, in a fn and at top level, on every target;
  a result that is a scalar (`: f64`, `: f32`) continues as that scalar, so `q * q * 2.0` is 4.
- If the answer is that the grouping stays: the guide says how the chain groups.
- Either way, the second decision: a typed f64 / f32 or a constant given for a by-value struct parameter over 8 B is refused
  by name (an operator, a method, a free call). It changes what compiles, though every such program dies when the call runs.
- Either way: a row for each line of the table, for repro 2 and for each spelling listed under it. `tests/tcyr/crossos/operator_float_result.tcyr` writes its
  parentheses because of this.
