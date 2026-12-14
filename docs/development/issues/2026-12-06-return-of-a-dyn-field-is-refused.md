# `return p.o;` of a `dyn` field in a fn declared `: dyn Tr` is refused, though the guide lists a field as a source — open

**Status:** 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux), 2026-12-06.
**Placement:** 6.7.21 — the frontend repairs (picked at the 6.7.21 open, 2026-12-14, under the user's D1 — two proposals and the roadmap's 25 – 30 repairs; the agent's pick a1; was: no placement line) — never 7.x.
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
