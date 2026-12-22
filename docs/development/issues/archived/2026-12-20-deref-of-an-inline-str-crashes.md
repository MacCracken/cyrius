# `var w: Str = *t;` with `t` an INLINE `Str` compiles and crashes — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing3, wave 2; TR-7, commit `32b5b7381`, with the review fixes `21298bbc4` (the filed `Str` positions) and `1d0053071` (`**(&t)`). **The filed repro** is refused, one error at 4:75 on the x86_64, aarch64, cx and PE compilers: *cannot dereference 't': it is an inline struct value (struct 'Str'), not a pointer - use 't' itself, or '&t' for its address*; it exited 139. Of the filing's two answers, the refusal by name, once, at the `*`, was taken, by the agent default a22 (the coordinator's, 2026-12-20), not by the user's decision the filing asked for. Refused for `Str` in each filed position — a declaration (I0), an assignment (I0b), an argument (`tk(*t)` I0c, `str_len(*t)` I0e) and a field store (I0d) — and for any other inline struct at every size (I1a – I2j): a by-value parameter, an inline global, a captured copy, a struct-typed field, a call's, method's, operator's or generic's struct result, `**p`, `**(&t)`, in a condition, a `return` and a store through it too. Not judged under `--syntax-only` or in a never-called generic's body (the agent default a27). ⚠ Where t's first field holds an address, `*t` read the word it points at and could be right (a one-word struct holding `&g` gave 42 through 6.7.24); that stops compiling too — write `*t.p` or `load64(t.p)`. The corpus differential names no file: 0 of 5,784 compiles on four targets and 0 of the 12 folds' 1,020 sources change. Rows: tests/gates/frontend/struct_handle_deref.sh I0 – I5b, IK1 – IK3 (+ M-ID1 – M-ID11) on four legs; struct_operand_binding.sh PK6. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the typing lane (through its review fixes) and on its base
(bb41cf133), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 typing review; every find stays in this release, resolved by lane typing3, unit T8 (agent default a22) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 typing lane's review (unit T5, beside a13). Older than the lane.
**Severity:** High (a silent crash on code that compiles).
**Needs the user's decision:** whether `*t` of an inline struct value is refused by name (it is no pointer) or means
`t` itself. Either answer changes what compiles or what a program that compiles today does.

## Reproduction

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn main(): i64 { alloc_init(); var t: Str = Str { "ab", 2 }; var w: Str = *t; return str_len(w); }
syscall(60, main());
```

rc 0, no diagnostic, exit 139 (SIGSEGV).

## Cause

`*t` of an inline `Str` loads its first word (the data pointer) and the inline destination reads that word as a header
address: the "header" is the string's bytes, and its length field a wild pointer. a13 (6.8.0) decided `*u` for a
`Str` HANDLE only; the inline value is a different shape and nothing decides it.

## Acceptance

With the user's answer: `*t` of an inline struct value is either refused by name, once, at the `*`, or reads `t`
(the repro exits 2), for a declaration, an assignment, an argument and a field store, for `Str` and any other inline
struct; rows on x86_64, aarch64, cx and PE; the corpus differential names every file that changes.
