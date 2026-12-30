# `none()?` crashes when every `return` of the fn is a variant without a field

**Status:** 🟡 **OPEN** — run with 6.8.7, 2026-12-30.
**Placement:** 6.8.8 (the user, 2026-12-30: "caught for repair in 6.8.8")
**Discovered:** 2026-12-30, by the documentation sweep
**Severity:** Medium: SIGSEGV with no message, compile rc 0
**Affects:** cycc 6.8.7 on x86_64, aarch64 and riscv64 (each run)

## Reproduction

Exits **139**; want 5:

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/tagged.cyr"
fn none(): i64 { return None(); }
fn t(): i64 { var v = none()?; return v; }
alloc_init();
t();
syscall(60, 5);
```

It is the same with `: Option`, and with an enum of the program's own whose fn returns only variants without a field. With one `return Some(v);` in the fn it works.

## Root cause (as far as known)

The result of such a fn is one word, the tag. `?` takes it for the address of a box and reads through it. What makes a fn's result a pair is asked of its `return`s, and
none of them has a payload.

## A question beside it, the user's

`?` on an `Option` returns the `Some` to the caller and goes on with the `None`: tag 0 is the good case for `?`, as in `Result`, and in `Option` tag 0 is `None`. The guide
warns of it (*`?` Propagation Operator*). Refuse `?` on an `Option`, or let it return the `None`, as people expect who know it from other languages?

## Acceptance

The program exits 5 on every target, or is refused at the `?` by name. A fn that returns both kinds, a `Result` and a program's own enum keep their bytes.
