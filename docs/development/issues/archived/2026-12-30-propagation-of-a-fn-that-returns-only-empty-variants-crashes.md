# `none()?` crashes when every `return` of the fn is a variant without a field, and `?` on an `Option` is the wrong way round — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (commits 0245e7ec4 and 7b305bf8e, `none()?`; 1dd7fab0b and 920da83a1, the user's E8): the first program
exits 5, the second 205, and with `t(7)` it is a `None`. An `Either`, and a call whose enum cannot be known, are refused by name (b5). A `None` that `?`
would hand out of a function that gives another enum is refused (b14, 1d3611faf; b39, b3f7a5f54). Gate propagation_by_enum.sh,
crossos/option_propagation.tcyr. CHANGELOG [6.8.8] E8.
Was: 🟡 **OPEN** — run with 6.8.7, 2026-12-30.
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

## Decided beside it: `?` on an `Option` returns the `None`

**Decision (user, 2026-12-30: "Return the None"):** `?` on an `Option` goes on with the value of a `Some` and returns early on a `None`. Today it is the other way round: tag 0 is
the good case for `?`, as in `Result`, and in `Option` tag 0 is `None`. This exits **105**, the `Some(5)` handed back; want 205:

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/tagged.cyr"
fn half(n): i64 { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn t(n): i64 { var v = half(n)?; return Some(v + 100); }
alloc_init();
var tag, val = t(10);
syscall(60, tag * 100 + val);
```

What to find out first: how `?` knows that a result is an `Option` where the fn is declared `: i64` or not at all (its `return`s name the constructors), behind a call through
a pointer, and in a fn of another file. Where it cannot know, it is refused by name; it is never taken for a `Result` in silence. An `Either` has no good case: it is
refused (agent default). A program's own enum keeps tag 0 as the good case, as the guide has it.

## Acceptance

The first program exits 5, for a `None` ends `t` at the `?`; the second 205, and with `t(7)` it is a `None`. On every target, at top level, in a method, a closure and a generic. A
`Result` and a program's own enum keep their bytes. The guide's two warnings go, and ecosystem-migration.md names the change.
