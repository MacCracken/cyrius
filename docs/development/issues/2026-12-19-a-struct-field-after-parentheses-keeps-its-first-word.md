# A struct field after parentheses, `(h).e`, keeps its first word in silence where `h.e` is refused

**Status:** 🟡 **OPEN** — reproduced 2026-12-19 on the icall lane's last commit (`23367de37`), x86_64, aarch64 (qemu) and cx (cxvm).
**Placement:** 6.8.0 — placed at the 6.7.x closeout, 2026-12-19 (the agent's default, told to the user: it changes what compiles; typing lane, wave 1, unit T1, placed at the 6.8.0 open, 2026-12-20) — never 7.x. Found by the fix step of 6.7.23's lane icall.
**Decision (user, 2026-12-20, at the 6.8.0 open):** D1 — Refuse it as h.e is.
**Discovered:** 2026-12-19, by the fix step of 6.7.23's lane icall (the warning of a callee held in a variable missed `(h).e`). Older than that lane.
**Severity:** Medium (a silent wrong value).
**Needs the user's decision:** refuse it as `h.e` is. 6.7.17's D106 and D111 refuse the value and
6.7.14's D24 makes the wrap transparent, so the rule looks decided, but the refusal stops programs that compile today.

## Reproduction

```cyrius
struct E { t: i64; p: i64; }
struct H { z: i64; e: E; }
fn w(k: i64, x: i64): i64 { return x + k; }
fn main(): i64 { var h: H; h.e.t = 40; h.e.p = 1; var y = 0; y = (h).e; return w(2, (h).e) + y - 40; }
syscall(60, main());
```

rc 0, no diagnostic, exit 42 on the three targets. With `h.e` both are refused: "cannot assign 'y' from 'h.e', which is the struct
'E' - declare 'y: E' or bind a field" and "a struct value cannot be passed to an integer parameter - 'h.e' is the struct 'E', passed
to parameter 'x' of 'w'". `(*ph).e` with `ph: *H` is taken the same way.

## Cause

`_ssv_at` (src/frontend/parse/deref_store.cyr) reads a chain from its first NAME; one that begins with `(` is typed no struct. `_pf_ty`
(expr/postfix.cyr) types it. The indirect call's warning asks it already (`_icall_word_pfld`, expr/callee.cyr, 6.7.23), and that fn
goes when `_ssv_at` does.

## Acceptance

`_ssv_at` types a head in parentheses, so every reader of it (an assignment, a typed declaration, a store, an argument, an operand, a
return, a variant's payload) treats `(h).e`, `(o.h).e`, `(mk()).e` and `(*ph).e` as it treats `h.e`; `(h).f` of a word, `(h).s` of a
`Str` and `(h).e.t` compile as before; the corpus differential names every file that changes.
