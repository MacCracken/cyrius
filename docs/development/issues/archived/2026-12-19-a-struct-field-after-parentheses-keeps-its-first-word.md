# A struct field after parentheses, `(h).e`, keeps its first word in silence where `h.e` is refused — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane typing, wave 1; commit `41eadfa8a`, TY-1, with `a33ea9b0d` (TY-2) met beside it and the review fix `e4ea2159b`. The filed program, verbatim, no longer compiles. It gives two errors in `h.e`'s words, naming the value as written: *cannot assign 'y' from '(h).e', which is the struct 'E' - declare 'y: E' or bind a field* at 4:66, and *a struct value cannot be passed to an integer parameter - '(h).e' is the struct 'E', passed to parameter 'x' of 'w'* at 4:85. This holds on x86_64, aarch64, cx and PE, where it exited 42 with no diagnostic. The rule is the user's D1 (2026-12-20, "refuse it as h.e is"): every 6.7.17 D106 / D111 one-word slot refuses a struct-typed field over 8 bytes written after any head in parentheses, and `Ok((h).o)` is refused at any size, as `Ok(h.o)` is. The heads include `(h)`, `(o.h)`, `(mk())`, `(*ph)`, `((h))`, `(o).h`, a global's, `(h.me())`, `(h + h)` and `(*(&h))`. `(h).w`, `(h).s` of a `Str`, `(h).e.t`, an 8-byte field in a word slot, and every slot that takes the struct compile as before; a pointer parameter keeps its own refusal. `_ssv_at` now types a head in parentheses (its `t == 10` arm), and `_icall_word_pfld` is gone. Met beside it: `callptr(&f, ..).e` is refused where `fncall0(&f).e` already was (the user's D106 and 6.7.17's D111). Corpus differential: 0 files change (x86_64 1,548; aarch64, cx and PE 1,423 each), and the 12 folds hold no `( .. ).name` head. Rows: tests/gates/frontend/struct_result_type_refused.sh SP0 - SP29, SPH, SPU1 - SPU2, SP8, SPN, SPK1 - SPK11 (SPK9 became SP29 with D2), SPX, SPC1 - SPC5, SPCK and SPCX, with five declared mutants; tests/tcyr/crossos/paren_struct_field_value.tcyr, 18 assertions, on x86_64, qemu-aarch64, cxvm, wine, ecb, ach, cass and pi. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-19 on the icall lane's last commit (`23367de37`), x86_64, aarch64 (qemu) and cx (cxvm).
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
