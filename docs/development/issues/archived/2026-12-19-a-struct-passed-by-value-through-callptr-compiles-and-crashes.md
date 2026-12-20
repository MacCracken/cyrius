# A struct passed by value through `callptr(&f, n, .., s)` or `fncallN(&f, .., s)` compiles with no message and crashes — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane icall, wave 3; commits `6d4c386b4` and `d84190b47`, IC-2 and IC-4, with what was met on the way, `88199bc98`, `c6bda242e` and `b552b4cc3`, and the review fixes `89fba1173`, `dc2d6bbe2`, `371e5a35b`, `632dd80ac`, `0a3e2d559`, `8e63d5a3b`, `9cbc07a75`, `6e6f8765e` and `23367de37`. The filed program, verbatim, exits 42 on x86_64, aarch64 and cx, where it was 139, 139 and a guest fault; so do `callptr(&t, 2, W())` of a call's result and `fncall2(&t, 2, e)`, also over 16 bytes, and on Windows. The bare tag, `callptr(&t, 2, W)`, is one error, the direct call's: `` 'W' alone is a tag, not a value of 'E' - write `W()` ``. The rule is a15, an agent default and not the user's decision: with the callee written `&f`, an argument for a by-value struct parameter takes the direct call's own path, at every size, and is refused where that call refuses it. A callee held in a variable keeps passing the first word, so a struct over 8 bytes still crashes there, now with one warning at the argument that names the address to pass, where there is one. Not as the acceptance words it: `&s`, a `*T` and a handle do not keep what they did into a by-value struct of 8 bytes or less; they pass the struct, as the direct call does. A `*T` parameter keeps its bytes and gains the warning. The arguments an indirect call still does not judge (an `f32`, a `bool`, a `*T`, an `i64` given a struct, an inline `Str` to an unknown callee) are their own issue, 2026-12-19-an-indirect-call-judges-only-a-by-value-struct-argument.md, the user's to place. Rows: tests/tcyr/crossos/indirect_struct_args.tcyr (93 assertions: x86_64, qemu-aarch64, cxvm, wine, ecb, ach, cass and pi), tests/gates/frontend/indirect_call_args_checked.sh (232 rows, 23 mutants), in_sync_refusal_next_statement.sh SA1 - SA8, struct_arg_type_refused.sh P18 - P20 and simd_pointer_param.sh Y13 and Y14. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-19 on the 6.7.23 lane base (`cdbaeb42d`) and on the enum lane's last commit.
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
