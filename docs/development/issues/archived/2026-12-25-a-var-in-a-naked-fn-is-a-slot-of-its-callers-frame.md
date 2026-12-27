# A `var` in a `#naked` fn, or a parameter it reads by name, is a slot of the caller's frame: the caller computes a wrong value — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1 for the `var`; agent default a4 for a parameter by its name). Both filed programs, which gave 72 and 2 for 42 on aarch64 and riscv64, are refused at the `var`, 2:17, on every target that has `#naked`; cx, which has none, takes the two fns without their `asm`, as before, and gives 42. A `var` of any kind, a parameter read, written or addressed by its name, and (an agent default beyond the filing) a statement that takes a stack slot no name shows are refused, once for a generic's instances. An `asm`-only body and the `#naked` fns of lib/fdlopen.cyr, lib/dynlib.cyr and lib/sbi.cyr stay. Rows: `naked_fn_slots_refused.sh`, `naked_fn_caller_frame.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user (2026-12-25): it is refused. Reproduced again on 6.8.4: 72 and 2 on aarch64 and riscv64 (qemu)
where 42 is right; x86_64 gives 42.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, the 6.8.4 fb lane (`#naked` on a generic fn, agent default a23) and its review
**Severity:** Medium — a wrong value in the caller, compile rc 0, no diagnostic; it needs a `#naked` fn whose body is
more than `asm`
**Affects:** 6.8.3 and the 6.8.4 fb lane, plain and generic fns alike, every target but cx (which has no `#naked`); not
tested on earlier versions

## Summary

A `#naked` fn has no prologue, so its frame pointer is still its caller's. A `var` in its body, or a parameter read by its
name, is compiled as a frame slot all the same: the store or the load goes through the caller's frame pointer, to a
parameter or a local of the caller, or to the place where the caller saved a register for its own caller.

6.8.4 took away the two stores the compiler itself emitted there (the hidden pointer of a struct result and a vector
parameter's registers: 30b7a6387, `tests/tcyr/crossos/naked_fn_caller_frame.tcyr`). What is left is what the body itself
writes. The guide says so with a warning sign (*`#naked` — a body with no frame*); the compiler says nothing.

## Reproduction

**1. A `var`** (x86_64; the `asm` is `ret`):

```cyr
#naked
fn nk(x): i64 { var k = 7; asm { 0xC3; } }
fn caller(a, b, c): i64 { nk(1); return a * 100 + b * 10 + c; }
syscall(60, caller(0, 4, 2));
```

Expected: exit 42 (or a diagnostic at `var k`). For the other targets the `asm` is their `ret`: aarch64
`0xC0; 0x03; 0x5F; 0xD6;`, riscv64 `0x67; 0x80; 0x00; 0x00;`.

**2. A parameter read by its name**: the same program with `var k = x;`.

Every compile is rc 0 without a word. Exit codes, measured with the fb lane's compilers:

| | `var k = 7;` | `var k = x;` |
|---|---|---|
| aarch64 (qemu) | 72 | 2 |
| riscv64 (qemu) | 72 | 2 |
| x86_64, `CYRIUS_REGALLOC_AUTO_CAP=0` | 72 | 2 |
| x86_64 | 42 | 42 |
| Windows (wine) | 42 | 42 |

`72` is `b` overwritten with 7. x86_64 and Windows give 42 only because the register picker keeps `b` in a register;
the store still lands in the caller's frame.

## Where

`src/frontend/parse/fn/def.cyr` sets `_cur_fn_naked`. The refusals of the same kind are in
`src/frontend/parse/stmt.cyr` (`defer`, `secret var`), `src/frontend/parse/fn/ret.cyr` (`return`) and
`src/frontend/parse/types/dyn.cyr` (a `dyn`). A generic's instance goes through the same code, once per instance.

## Acceptance

The answer holds for a `var` of every kind (scalar, struct, array, vector), for a read, a write and the address of a
parameter, in a plain fn, a method and a generic's instances (one report, at the template's line), on every target but
cx. An `asm`-only body stays accepted, and so do `lib/fdlopen.cyr`'s, `lib/dynlib.cyr`'s and `lib/sbi.cyr`'s `#naked`
fns. The guide's warning sentence is rewritten to match.
