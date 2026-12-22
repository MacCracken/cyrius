# A fn returning a struct by value refuses a global's or a struct-typed field's value in its `return` — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane fval, wave 5; FV-5, commit `4c4bad7df`, with FV-6 `9216034b8` and FV-7 `6d9aa1dbd` (the refusals' words) and the review fix FV-6r `fba6a1ff4`. **The filed repro**, verbatim, compiles and exits 86 on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine); it was refused, *struct-return: identifier is not a local*. Its 9-16 B twin was refused and gives 78. The 8 B twin gave 70 and still does. The crossos row passes on pi, ecb and ach (the Mach-O legs) and cass. The agent default a35 decided it, not the user: the coordinator's of 2026-12-21, amended the same day. The `return` takes the value and returns a copy, the bytes `return &GL;` emits (row R0 compares the binaries). These copy at 24, 16 and 8 B and at odd sizes, in an `#inline` fn, a generic at T = P3 and a method: `return (GL);`, `return GO.s;`, `return p.s;`, `return b.v;`, `return w.o.s;`, and a local's, a by-value parameter's and a temporary's field (a35 (i)). The copy is a copy: writing the result leaves GL as it was. A value of another struct stays refused, now naming it as written at every size: *… got `GO.q` (a `P2`)* (a35 (ii)). `Str`'s D19 / D20 are unchanged. One part of the filing is not closed: 'a capture's value' has no reachable source, because no closure declares a return type and a closure's `return` is its own. So it has no arm and no row (a35 (iv)). The three refusals that state what `return` takes now name a global and a field (FV-6). Rows: tests/gates/frontend/struct_return_global_field.sh, 35 rows on x86_64, aarch64, cx and PE with 11 mutants; R0 is the repro verbatim. Also tests/tcyr/crossos/struct_return_global_field.tcyr, 67 assertions. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-21 on main 6856ee0c1 (waves 1-4 merged) and on the sret lane's base
f8bc6e778, x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 sret lane's fix step (its Blocked line); every find stays in this release,
assigned to lane fval, unit V2 (agent default a35; wave 5) — never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 sret lane (review fixes, 763104cf1). Older than the lane.
**Severity:** Low (a refusal, no wrong value: valid code does not compile, and the spelling that compiles, `return &GL;`,
reads as an address).
**Agent default a35** (the coordinator's, 2026-12-21; `680_decisions.md`): the `return` takes the value and copies it, as
`return &GL;` (6.7.13 makes it mean `return GL;`) and `var t: P3 = GL; return t;` already do. Nothing that compiles today
changes.

## Reproduction

```cyrius
struct P3 { x; y; z; }
var GL: P3 = P3 { 77, 8, 9 };
fn r3(): P3 { return GL; }
fn main(): i64 { var t: P3 = r3(); return t.x + t.z; }
syscall(60, main());
```

Refused: *struct-return: identifier is not a local* (src/frontend/parse/fn/ret_agg.cyr). With `return &GL;` in r3 it
compiles and exits 86 (77 + 9). The 9-16 B twin (`struct P2 { x; y; } var GL: P2 = P2 { 70, 8 }; fn r2(): P2 { return
GL; }`) is refused with *a fn returning the 9-16 byte struct `P2` is returned in two registers, so `return` takes a local
of that struct or a call returning it — got `GL`* (src/frontend/parse/fn/call_agg.cyr). `return (GL);`, `return b.v;` of
a local `Box<P3>` and `return GO.s;` of a struct-typed field are refused the same way. Probes:
/home/macro/.cache/c6/s680/sret/fix/pr/{r1,r3,r5,k1,w8}.cyr and /home/macro/.cache/c6/s680/w5pre/{b,b2,b3}.cyr.

## Cause

The struct-return arms take a bare LOCAL identifier (copied through the hidden pointer, or loaded into the two return
registers at 9-16 B) or a call returning the struct; a global, a field chain and a parenthesised name fall to the refusal.
`return &GL;` reaches the address arm, which copies.

## Acceptance

The repro exits 86 and its twins give their values on x86_64, aarch64, cx, PE and Mach-O, at the three sizes; `return
(GL);`, `return GO.s;`, `return p.s;`, `return b.v;` and a capture's value copy; the copy is a copy (mutating the result
leaves GL as it was); an `#inline` fn and a generic at T = P3 alike. A value of another struct stays refused; `Str`'s
D19 / D20 return rules unchanged. Rows on the four legs, a crossos row on the four hosts.
