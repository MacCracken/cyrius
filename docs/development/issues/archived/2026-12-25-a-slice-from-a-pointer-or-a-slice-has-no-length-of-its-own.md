# A slice declared from a pointer or from another slice takes that pointer as its length, and `u = s;` copies the pointer alone — RESOLVED

> ✅ **RESOLVED in v6.8.5** (both questions are the user's answers of 2026-12-25: "Copy the length", D2, and "Use the array's length", D3). The program below prints `0 4 1 0 1 4`: a slice stored into a slice brings its length, `&b` of `b: i64[4]` gives 4, and `s = 0;` clears both words, so `s[0]` behind it is a bounds violation. A value with no length is refused with the `slice_set` to write (agent default a2), and so are elements of another width (a1). Rows: `slice_store_both_words.sh`, `slice_store_both_words.tcyr`, axis 13 of `coroutine_midbody_suspend.sh`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN**, half of it: question 1 is answered (the user, 2026-12-25: "Copy the length") and repaired on the branch `l685-slice`, for
6.8.5: a slice from a slice brings its length, and `s = 0;` clears both words. Question 2, a slice from anything else, waits for the user's answer.
**Placement:** unplaced — the user's to place; found by the 6.8.4 lane coro and filed at that release's close — never 7.x.
**Discovered:** 2026-12-25, by the review of the 6.8.4 lane coro, in plain fns; the repro was run again in the lane's fix step
**Severity:** High: silent, and the subscript's bounds check is void
**Affects:** a slice local (`[T]`, `slice<T>`) on every target that was run; 6.8.3 does the same

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/slice.cyr"
fn sp(): i64 { return syscall(SYS_WRITE, 1, " ", 1); }
fn main(): i64 {
    alloc_init();
    var b: i64[4]; b[0] = 1; b[1] = 2; b[2] = 3; b[3] = 4;
    var s: [i64] = 0; slice_set(&s, &b, 4);
    var g: [i64] = &b;
    fmt_int(g.len == &b); sp(); fmt_int(g[3]); sp();
    var r: [i64] = s;
    fmt_int(r.len == 4); sp(); fmt_int(r.len == &b); sp();
    var u: [i64] = 0; u = s;
    fmt_int(slice_ptr(&u) == &b); sp(); fmt_int(u.len); syscall(SYS_WRITE, 1, "\n", 1);
    return 0;
}
syscall(60, main());
```

| | prints |
|---|---|
| 6.8.3's compiler on x86_64; the lane's on x86_64, aarch64 (qemu), riscv64 (qemu) | `1 4 0 1 1 0` |

- `var g: [i64] = &b;`: `g.len` is the address of `b`.
- `var r: [i64] = s;`: `r.len` is the address of `b`, where `s.len` is 4.
- `u = s;`: `u.ptr` is right and `u.len` stays 0.
- `s = 0;` on a slice that was set clears the pointer and leaves the length: with `slice_set(&s, &b, 4); s = 0;`, `s.len` is 4 and
  `s[0]` is a segmentation fault (139), not a bounds violation. (In a coroutine on x86_64 6.8.3 cleared the length instead; 6.8.4 does
  there what every fn does.)

What follows, with one more read in front of `return 0;`:

| the read | x86_64 | aarch64, riscv64 (qemu) |
|---|---|---|
| `fmt_int(r[9000]);` | exit 139, no bounds violation | prints 0, exit 0, no bounds violation |
| `fmt_int(u[0]);` | "slice bounds violation", exit 134 | the same |

## Cause

`_w16_local_init` (src/frontend/parse/decl/gvar.cyr) writes the value of the initialiser into both words. That is meant for
`= 0`, the form that the guide shows. Any other value goes the same way: a pointer, and a slice by its name, which is its
first word. The assignments `u = s;` and `s = 0;` are a word's: they store into the first word alone.

## The question for the user

(1 is answered and done: CHANGELOG, `slice_store_both_words.sh`. As built: both widths have to be equal, and the kinds may
differ. A slice of no element width (`var s: slice = 0;`, `[E]` of a struct with no fields) takes both words too; its `.len`
and `s[i]` are refused, as in 6.8.4. 2 is open. No program, library, fold or test file in the repository stores anything but 0
or a slice into a slice, only probes inside gates do: a compiler that names each such store found none, 2026-12-25.)

1. A slice from a slice (`var r: [T] = s;`, `u = s;`) copies both words, or is refused with "write `slice_set(&u, slice_ptr(&s),
   slice_len(&s))`". Both element types have to be the same for the copy.
   `s = 0;` clears both, as the declaration `= 0` does.
2. A slice from anything else but 0 (`var g: [T] = &b;`, a pointer, a call) is refused by name, or takes the pointer and a
   length of 0, so that every subscript stops until `slice_set`. From a fixed array the length is known: `&b` of
   `b: i64[4]` could give 4.

The guide's *Coroutines* says since 6.8.4 that the length word gets the same value "as in any fn": that sentence goes with
the repair, and row 4 of axis 13 in tests/gates/frontend/coroutine_midbody_suspend.sh declares a slice this way.

## Tests to add with the repair

A `.tcyr` in tests/tcyr/crossos/ with each source (0, `&array`, a `*T`, a slice, a call), declared and assigned, both words read,
and a subscript past the end; and a coroutine's row beside axis 13's.
