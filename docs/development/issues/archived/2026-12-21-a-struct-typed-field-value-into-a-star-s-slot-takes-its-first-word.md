# A struct-typed FIELD value (`GO.s`, `o.s`) into a `*S` slot takes its first word, silently — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane fval, wave 5; FV-1, commit `24176037d`, with the review fixes FV-1r `670c293b2` and FV-1r2 `e1b687818`. **The filed repro**, verbatim, compiles and exits the low byte of `&GO + offsetof(O, s)`: 0 on x86_64 and aarch64 (qemu), 8 on cx (cxvm), 1 on PE (wine). It exited 7, GO.s's first word. `w.p` is that address too, so its twin `return rp().y + w.p.z;` gives 17 on every leg, where it gave 139 / 139 / 252 / 5. The filing asked for the user's decision: the address or a refusal. The agent default a34 answered it, not the user: the coordinator's of 2026-12-21, amended at the integration the same day. It takes the address, as an `s: *S` argument takes it and as 6.7.17's D17 and a33 take an inline name's. Every slot of the filed table now agrees with `ida(GO.s)`: `W { GO.s, 1 }`, `W { p: GO.s, n: 1 }`, `return GO.s;` / `return (GO.s);` / `return o.s;` from a fn returning `*P3`, and `var h: *P3 = GO.s;`, with no warning. So do `(GO).s`, `w.o.s`, `gpo().s`, `fncall0(&gpo).s`, a nested leaf, a generic struct's `*T`, an `#inline` fn's, a generic's and a method's, in a fn, in the declaration zone and after a statement. Nothing is read through a null `*O` head, which gives `offsetof(O, s)` (FV-1r, a34 (v)). A frame's field returned is refused as would-dangle, in a33's words naming the chain. A temporary's field (`mk().s`, `GO.dup().s`) is refused in each slot, while the argument `ida(mk().s)` is unchanged (a34 (ii)). Another struct's field is refused in the declaration at any size (a34 (i)) and, over 8 B, in the return. One part is not as filed. The Acceptance says such a field 'stays refused', but through 6.7.24 it compiled in the return, silently, and in the declaration with a warning. Only the element refused it; both are refused now. `&GO.s` stays refused (6.7.13's D3 (b)), and an assignment still copies into the pointee (D14). Met beside it and fixed in the lane, with no issue file: FV-2 gives one error for a top-level struct call. FV-3 refuses a struct call result over 8 B into a literal's own `*S` element (a34 (iii)). FV-4 and FV-4r make the D1 stub read a struct-typed field and its receivers (a34 (iv)). Rows: tests/gates/frontend/struct_field_ptr_slot.sh, 81 rows on x86_64, aarch64, cx and PE with 31 mutants. Its F0 is the repro verbatim, F0b its twin, then F1 – F11b, FK1 – FK8, T1 / T2, E1 – E7 and G1 – G17. Also tests/tcyr/crossos/struct_field_ptr_slot.tcyr, 66 assertions, which passes on pi, ecb, ach and cass. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on the sret lane (l680-sret, through its review fixes, 763104cf1) and on
its base (f8bc6e778), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 sret review; every find stays in this release, assigned to lane fval, unit V1 (agent default a34; wave 5) — never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 sret lane (unit S2, a33; its Blocked line) and its review. Older than the lane.
**Severity:** Medium (a silent wrong value: a pointer slot holds an integer field).
**Needs the user's decision:** whether a struct-typed FIELD's value stored into a `*S` slot — a struct literal's `*S`
element, a `return` from a fn returning `*S`, a `var h: *S = ..` declaration — is the field's ADDRESS (as an `s: *S`
argument already takes it, `ida(GO.s)` passes `&GO + offsetof(O, s)`, and as 6.7.17's D17 / 6.8.0's a33 take an inline
NAME's address) or is refused. Taking it extends D17 / a33, which name an inline name only, and sits against 6.7.13's
D3 (b), which refuses `&GO.s` by name ("the address of a field is not taken"); refusing it changes what compiles. Either
answer changes what a program that compiles today computes or whether it compiles.

## Reproduction

```cyrius
struct P3 { x; y; z; }
struct O { s: P3; k; }
struct W { p: *P3; n; }
var GO: O = O { 7, 8, 9, 1 };
fn rp(): *P3 { return GO.s; }
fn main(): i64 { var w: W = W { GO.s, 1 }; return rp(); }
syscall(60, main());
```

rc 0, no diagnostic, exit 7 (GO.s's first word, `x`, as the `*P3`) on the lane's build/cycc and on f8bc6e778's alike;
`return w.p;` in its place: exit 7 too. The four `*S` slots disagree on the same value:

| slot | source | result |
|---|---|---|
| literal element | `var w: W = W { GO.s, 1 }; return w.p;` | rc 0, exit 7, silent |
| `: *S` return | `fn rp(): *P3 { return GO.s; }` | rc 0, exit 7, silent |
| `: *S` return, a parameter's field | `fn ro(o: *O): *P3 { return o.s; }` | compiles silently |
| declaration | `var h: *P3 = GO.s; return h;` | warning *assigning non-pointer to typed pointer*, exit 7 |
| argument | `ida(GO.s) == &GO + offsetof(O, s)` (`fn ida(s: *P3): *P3`) | true (exit 42): the address |
| `&` of the field | `var h: *P3 = &GO.s;` | refused: *the address of a field is not taken - write `&GO + offsetof(O, s)`* |

Probe sources (the review's): /home/macro/.cache/c6/s680/sret/review/rev/s/{d1,d2,d4,d5,d6,b17}.cyr.

## Cause

The literal's `*S` element (`_spd_lit`, src/frontend/parse/decl/struct_lit.cyr) and the `: *S` return (`_psv_rvn`,
src/frontend/parse/decl/struct_copy.cyr) take an inline value's address only for one NAME (`_hl_amp_sid`: an inline
local, a by-value parameter, a captured copy, an inline global — a33); a field chain ending in a struct-typed field falls
through to the word load. The declaration warns and binds the word; the argument's struct-pointer arm takes the field's
address.

## Acceptance

With the user's answer, `W { GO.s, 1 }`, `W { p: GO.s, n: 1 }`, `return GO.s;` / `return (GO.s);` / `return o.s;` from a
fn returning `*P3`, and `var h: *P3 = GO.s;` agree with `ida(GO.s)` (the field's address — a frame's field returned is
refused as would-dangle, as a33's `return l;`) or are all refused by name; a field of ANOTHER struct over 8 B into a
`*P3` stays refused (a32 / a33's other-struct words). Rows on x86_64, aarch64, cx and PE; a crossos row for the values.
