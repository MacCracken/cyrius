# `return p.o;` of a `dyn` field in a fn declared `: dyn Tr` is refused, though the guide lists a field as a source — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane fe, wave 1, unit F1; commit `2b541fca9`, with `f5a2b39de` for a dyn field read through any head; no decision needed, since the guide's source table already listed the shape. The filed repro builds and exits 14 (7 + 7) on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine), and natively on ecb, ach, cass and pi. It was rc 1 at 8:50: *dyn Tr 'o' (a field) used as a value*. In a fn declared `: dyn Tr`, `return p.o;` of a `dyn Tr` field and `return G;` of a `dyn Tr` global copy the dyn. That holds through a handle, a `*H`, a by-value parameter, an inline local or global, a chain, a wrap and `self.o`, and since `f5a2b39de` through any head (`mk().o`, `gp().o`, `w.m().o`, `(*pw).o`) at every destination. A dyn of another trait is refused by name: *cannot return dyn Tr2 'o2' (a field) from a fn returning dyn Tr - …*. The ask's first form shipped (the copy); the table was not narrowed. Rows: `tests/tcyr/crossos/dyn_field_return.tcyr` (40, the filed program among them) and `tests/gates/frontend/dyn_checked.sh` RF1 – RF13 (RF1 the repro verbatim on four targets). Met beside it and fixed in the lane: FE-2 – FE-9. CHANGELOG [6.7.21] § Front end — `return` of a dyn field, a struct value refused as a variant payload (D6), the derive reader's refused allocation (lane fe, wave 1), FE-1 / FE-8)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux), 2026-12-06.
**Placement:** 6.7.21 — the frontend repairs (fe lane, wave 1, unit F1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-06, by yantra 1.2.0's Transport trait (its session struct holds a `t: dyn Transport` field and a
helper returns it).
**Severity:** Low (diagnostics / guide). A one-line local copy compiles and behaves correctly, so no program is
blocked. But the guide and the compiler disagree, and the error tells the reader the field is being "used as a value"
when the code is forming a dyn exactly as the guide documents.

## Summary

The guide's *Trait objects: `dyn` (6.7.8)* § *Forming one* lists "a `return` in a fn declared `: dyn Tr`" among the
destinations that form a dyn (docs/guides/cyrius-guide.md:3754). Its source table includes
"another dyn of the same trait (a name, **a field**, a call returning one) | — | a copy".

`return p.o;` with `o: dyn Tr` a field is refused anyway:

```
error:<source>:8:50: dyn Tr 'o' (a field) used as a value - call one of its methods, or copy it whole into a dyn
```

Copying the field into a local first, `var t: dyn Tr = p.o; return t;`, compiles, and the returned dyn dispatches
correctly. The refusal is the same with `p` a pointer-mode handle (`var p: H = x;`) or a `*H` (`var p: *H = x;`).

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
trait Tr { fn v(self): i64; }
struct Q { n; }
impl Tr for Q { fn v(self): i64 { return self.n; } }
struct H { a; o: dyn Tr; }

fn get_field(x): dyn Tr { var p: H = x; return p.o; }                        # refused
fn get_local(x): dyn Tr { var p: H = x; var t: dyn Tr = p.o; return t; }     # compiles

fn main(): i64 {
    alloc_init();
    var q: Q = alloc(8);
    q.n = 7;
    var h: H = alloc(24);
    h.o = q;
    var a = get_field(h);
    var b = get_local(h);
    return a.v() + b.v();
}
syscall(60, main());
```

`cyrius build` refuses line 8. With line 8 changed to the `get_local` form, the program builds and exits 14 (7 + 7).

## Ask

Either form the dyn at `return p.o;` as a copy, the way `var t: dyn Tr = p.o;` already does and the guide's table
says, or narrow the table: say that a field is a source for a declaration, an assignment and an argument, but not
for a `return`, and name the local-copy form in the error. The first matches the guide and the other destinations.

## What yantra does meanwhile

`src/main.cyr`'s session accessor copies the field into a local `dyn Transport` and returns the local.
