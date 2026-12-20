# An indirect call judges only a by-value struct argument as the direct call does

**Status:** 🟡 **OPEN** — each form reproduced 2026-12-19 on 6.7.23's lane icall (`23367de37`), x86_64, aarch64 (qemu) and cx (cxvm).
**Placement:** 6.8.0 — placed at the 6.7.x closeout, 2026-12-19 (the agent's default, told to the user: it changes what compiles; typing lane, wave 1, unit T2, placed at the 6.8.0 open, 2026-12-20) — never 7.x. Found by 6.7.23's icall review, all older than that lane.
**Decision (user, 2026-12-20, at the 6.8.0 open):** D2 — Every argument, as f(..).
**Decision (user, 2026-12-20, at the 6.8.0 open):** D3 — Same value, plus a warning.
**Severity:** Medium (silent wrong values and one crash).
**Needs the user's decision:** does `callptr(&f, ..)` / `fncallN(&f, ..)`, the callee written `&f`, judge and convert EVERY argument as
`f(..)` does? 6.7.23 made it so for a by-value struct parameter alone (its agent default a15), because the rest stops programs that
compile today or, in form 3, changes what a working one computes. One answer covers forms 1 - 4; form 5 is its neighbour.

One class: `_icall_sarg` (src/frontend/parse/expr/callee.cyr) takes the direct call's argument path for a by-value struct parameter and
pushes every other argument as a word. A callee held in a variable is not known at the call: its parameters cannot be judged.

## 1. An `f32` is not rounded and a `bool` is not judged

**Severity:** Medium: the `f32` half is a silent wrong value.

```cyrius
fn f(x: f32): i64 { return f64_to(f32_to(x) * 28.0); }
fn main(): i64 { return callptr(&f, 1.5); }
syscall(60, main());
```

rc 0, no diagnostic, exit 0 on the three targets. `f(1.5)` gives 42: the direct call rounds an f64 argument to the f32 parameter
(6.7.6), the indirect one passes the f64's bits.

```cyrius
fn b(x: bool): i64 { if (x == true) { return 1; } return x; }
fn main(): i64 { return callptr(&b, 5); }
syscall(60, main());
```

rc 0, exit 5 on the three targets. `b(5)` is refused: "cannot pass a value that is not a bool to bool parameter 'x' of 'b'".

## 2. A `*T` parameter takes a pointer to another struct, or of another depth

**Severity:** Medium: a silent wrong read.

```cyrius
struct A { a: i64; b: i64; }
struct B { z: i64; y: i64; a: i64; }
fn pa(s: *A): i64 { return s.a; }
fn main(): i64 { var x: B; x.z = 9; x.y = 1; x.a = 42; return callptr(&pa, &x); }
syscall(60, main());
```

rc 0, no diagnostic, exit 9 on the three targets: B's `z` read as A's `a`. `pa(&x)` is refused: "cannot pass 'x' to a parameter of a
different struct type in a call to 'pa'".

```cyrius
struct A { a: i64; b: i64; }
fn pa(s: *A): i64 { if (s.a == 42) { return 42; } return 1; }
fn main(): i64 { var x: A; x.a = 42; x.b = 1; var q: *A = &x; return callptr(&pa, &q); }
syscall(60, main());
```

rc 0, no diagnostic, exit 1: the pointer's own slot read as the struct. `pa(&q)` is refused: "cannot pass '&q', a '**A', to a '*A'
parameter in a call to 'pa' - a pointer of another depth".

**Cause:** `_pa_chk` (src/frontend/parse/types/ptr_ann.cyr) judges both. A call's arguments reach it through `_arg_push_snap`, and an indirect
call takes that arm for a by-value parameter alone (`_icall_sarg`).

## 3. A `*E` parameter given the struct takes its first word, where `f(e)` passes its address

**Severity:** Medium: a crash, warned at the argument since 6.7.23. The second program works today and would give 7.

```cyrius
struct E { t: i64; p: i64; }
fn pe(k: i64, e: *E): i64 { return e.t + k; }
fn main(): i64 { var e: E; e.t = 40; e.p = 1; return callptr(&pe, 2, e); }
syscall(60, main());
```

One warning ("passed as its first word to a pointer parameter of 'pe' - pass &e"), then exit 139 on x86_64 and aarch64 and 4 on
cx. `pe(2, e)` gives 42 on all three.

```cyrius
struct N { next: *N; v: i64; }
fn walk(n: *N): i64 { return n.v; }
fn main(): i64 { var a: N; var b: N; a.next = &b; a.v = 7; b.v = 42; return callptr(&walk, a); }
syscall(60, main());
```

42 on all three (the first word is the pointer read through), where `walk(a)` gives 7.

**Cause:** `_icall_sarg` (src/frontend/parse/expr/callee.cyr) takes the direct call's arm for a by-value parameter only; a `*T` one keeps the
word (a15, an agent default).

## 4. An `i64` parameter takes a struct over 8 bytes

**Severity:** Low: the first word in silence, where the direct call refuses the struct.

```cyrius
struct E { t: i64; p: i64; }
fn w(k: i64, x: i64): i64 { return x + k; }
fn main(): i64 { var e: E; e.t = 40; e.p = 1; return callptr(&w, 2, e); }
syscall(60, main());
```

rc 0, no diagnostic, exit 42 on the three targets. `w(2, e)` is refused: "a struct value cannot be passed to an integer parameter -
'e' is the struct 'E', passed to parameter 'x' of 'w'" (6.7.17's D111).

## 5. An inline `Str` to a callee held in a variable passes its data pointer

**Severity:** Medium: a silent wrong value. The callee is not known here, so the answer is a warning, as for any other struct, or the header's address.

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn st(s: Str, k: i64): i64 { return str_len(s) * 10 + k; }
fn go(p: *Str): i64 { var si: Str = *p; var fp = &st; return callptr(fp, si, 2); }
fn main(): i64 { alloc_init(); return go(str_from("abcd")); }
syscall(60, main());
```

rc 0, no diagnostic, exit 2 on the three targets; 42 is expected. `st(si, 2)` gives 42, and the review measured 42 for
`callptr(&st, si, 2)`, `callptr(fp, &si, 2)` and a `Str` field `h.s`, and 2 for `callptr(fp, *p, 2)`, on x86_64.

**Cause:** `_icall_word` (src/frontend/parse/expr/callee.cyr) asks `_dsr_rec`, which leaves a `Str` out (`_dx_plain`): a `Str` held in a
word is its header's address. An INLINE `Str` is the header itself, so its word is the data pointer.

## Acceptance

- The user picks. If as the direct call: forms 1 - 4 give the direct call's value or its refusal, in its words and once, at the argument, on
  x86_64, aarch64, cx and PE, through `callptr` and `fncallN`; the carve-outs the direct call has (an untyped parameter, `0`, 8 bytes or less
  into an `i64`) stay; the migration note leads with form 3's second program.
- The rows that pin today's answers change with it: R7, R20, W17, W19, W20 and W21 of tests/gates/frontend/indirect_call_args_checked.sh, and
  the guide's "A struct argument" and D111 paragraphs.
- A corpus differential names every file that changes.
