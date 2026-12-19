# A struct passed by value through `callptr(&f, n, .., s)` or `fncallN(&f, .., s)` compiles with no message and crashes

**Status:** 🟡 **OPEN** — reproduced 2026-12-19 on the 6.7.23 lane base (`cdbaeb42d`) and on the enum lane's last commit.
**Placement:** 6.7.23 — found by the 6.7.23 enum review; lane icall.
**Discovered:** 2026-12-19, by the review of 6.7.23's lane enum (the inline enum passed through an indirect call). Older than that lane: a plain struct does it.
**Severity:** Medium (a crash with no message).
**Decided (agent default a15, 2026-12-19; the release's decision round was closed):** the callee written `&f` gets the struct as the
direct call passes it; a callee held in a variable keeps passing the first word, with a warning at the argument that names `&s`.

## Reproduction

```cyrius
struct E { tag: i64; p: i64; }
fn t(a: i64, e: E): i64 { return e.tag * 10 + a; }
fn u(): i64 { var e: E; e.tag = 1; e.p = 0; return callptr(&t, 2, e) + 30; }
syscall(60, u());
```

rc 0 and no diagnostic; 42 is expected:

| target | exit |
|---|---|
| x86_64 | 139 (SIGSEGV) |
| aarch64 (qemu) | 139 |
| cx (cxvm) | 1 |
| PE | compiles; not run |

The same from a call's result, `callptr(&t, 2, W())` with `fn W(): E`, and from `fncall2(&t, 2, e)` with lib/fnptr.cyr, also for a
struct over 16 bytes. An inline enum's value (`enum E: union`) is a struct's value and crashes the same way, and its bare tag,
`callptr(&t, 2, W)`, is not refused there: the direct call refuses it since 6.7.23.

## What works

`callptr(&t, 2, &e)` gives 42 on x86_64, aarch64 and cx, and so does a callee declared `e: *E`.

## Cause

`_PINDIRECT_CALL_IN` (src/frontend/parse/expr/callee.cyr) parses each argument with `PCMPE` and pushes one word: the struct's first
word. It knows the callee (`cfi`, from the `&f`), and never reads that callee's by-value struct parameter, which takes an address.
A callee it does not know (a fn pointer in a variable) cannot be judged by its parameters there.

## Acceptance

- With the callee known, each form above is either 42 / its right value or one error at the argument, on x86_64, aarch64, cx and PE,
  for a struct of 8 bytes or less, of 9 to 16 and over 16, and for an inline enum.
- A `*T` parameter, `&s`, a handle and an untyped parameter keep what they do.
- A known callee's bare-tag argument (`callptr(&t, 2, W)`) is refused as the direct call's is (`_eu_tagp`).
