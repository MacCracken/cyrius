# In a closure, a captured struct named where a word is wanted is an address, not its first word — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D4: refused by name first; a later release may give the name its first word). `100 - s` in the closure below is refused, *'s' is the address of the closure's copy here - write `&s` for the address, or a field: `s.x`*, and with `s.x` the program exits 15, as it did before. An inline `Str` and a slice are refused too (agent default a3); `return s;` and `|x| s` still give the address of the copy (a12). Rows: `closure_captured_struct_word.sh`, `closure_captured_struct_word.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, answered: the user (2026-12-25) has it refused by name first, saying to write `&s` or `s.x`, which mean
the same before and after; a later release may give the name its first word. The places are those of the unmerged branch
`captured-struct-first-word`.
**Placement:** 6.8.5 (the user, 2026-12-25) — never 7.x.
**Discovered:** 2026-12-25, by the review of the 6.8.4 lane coro, in a plain fn; the repro was run again in the lane's fix step
**Severity:** Medium: a silent wrong value
**Affects:** every target that was run; 6.8.3 does the same

## Summary

A struct's name where a word is wanted is its first field: `100 - s`. In a closure that captured `s` it is the address of
the closure's copy, when the struct is over 8 bytes. A captured struct of 8 bytes, an array and a `u128` give the
first word, as in the fn (each was run on the four compilers below).

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct K3 { x; y; z; }
fn main(): i64 { alloc_init(); var s = K3 { 5, 6, 7 }; var a: i64[2]; a[0] = 4; a[1] = 6; var f = |x| 100 - s; var g = |x| x + a; return (100 - s == 95) + (fncall1(f, 0) == 95) * 2 + (0 + a == 4) * 4 + (fncall1(g, 0) == 4) * 8; }
syscall(60, main());
```

| | exit |
|---|---|
| wanted | 15 |
| 6.8.3's compiler on x86_64; the lane's on x86_64, aarch64 (qemu), riscv64 (qemu) | 13: `100 - s` in the closure (2) is wrong |

`100 - s` is 95 in the fn and 100 minus a heap address in the closure. `s.x` there is right.

## The question for the user

1. The first word there too, as everywhere else. A captured `u128` went the same way in 6.7.14 ("the capture read was the
   ADDRESS of its env copy").
2. It stays the address. Then the guide's *Coroutines*, "the name is its first word, as in any fn", needs "but in a closure that captured it".

A closure that passes the captured struct on as an argument, or reads a field, takes the address on purpose: those reads must
stay as they are.

## Tests to add with the repair

The program above as a `.tcyr` in tests/tcyr/crossos/, with a struct of 16 and 24 bytes (one of 8 as the control), a `u128`, an array, and a closure
made in a closure; and the same in a coroutine.
