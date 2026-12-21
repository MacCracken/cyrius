# A scalar FIELD argument to a generic's `x: T` parameter binds nothing: `ad(v.x, v.x)` with `v.x: f64` runs the i64 base and adds the bits

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 on the gen lane (l680-gen, after its review fixes) and on its base
(d2e154eba), x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 gen review; every find stays in this release, resolved by lane fld, unit F1 (agent default a31) — never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 gen lane's review (file_as_issue), beside a30. Older than the lane: the bites
neither caused nor touch it (it is the `x: T` whole-argument inference for a field chain).
**Severity:** Medium (a silent wrong value: valid-looking code computes on the double's bits, with no diagnostic).
**Needs the user's decision:** fixing it changes what a valid program computes — `ad(v.x, v.x)` would move from the i64
base (the bits' sum) to the f64 instance (3), and `szt(v.y)` with an `i32` field from 8 to 4. That is beyond a23 / a30's
decided answers. Proposed default: a field declared with a scalar type binds `T` as a local of that type does.

## Reproduction

```cyrius
fn ad<T>(a: T, b: T): T { return a + b; }
fn szt<T>(a: T): i64 { return sizeof(T); }
struct V { x: f64; y: i32; }
fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; var r: f64 = ad(v.x, v.x); return f64_to(r); }
syscall(60, main());
```

rc 0, no diagnostic, exit 255: the i64 base adds the two doubles' bits. Through a local the same value binds `T = f64`:

```cyrius
fn ad<T>(a: T, b: T): T { return a + b; }
struct V { x: f64; y: i32; }
fn main(): i64 { var v: V; v.x = 1.5; v.y = 3; var t: f64 = v.x; var q: f64 = ad(t, t); return f64_to(q); }
syscall(60, main());
```

exits 3. And `szt(v.y) * 10 + szt(v.x)` (an `i32` field, an `f64` field) exits 88: both fields bind nothing (8, 8).
The same on the lane's build/cycc and on d2e154eba's.

## Cause

The whole-argument inference of a `x: T` parameter binds `T` from an argument whose type it can read: the guide's
f64-argument list (docs/guides/cyrius-guide.md, § Generic Functions, around line 10070: an `f64` local or parameter,
an `f64` global, a float literal, a call returning `f64`, a closure's captured `f64`) names no field, so `v.x` binds
nothing and the call runs the i64 base. It is also why `blend(v.x, 3.0)` keeps a30's warning: the base is bound.

## Acceptance

With the user's answer: a field chain whose last field is declared with a scalar type (`v.x`, `p.x` through a `*V`,
`b.v` of a carrier at a concrete type, a call's field `mk().x`) binds `T` as a local of that type does — `ad(v.x, v.x)`
is 3 and `szt(v.y)` is 4 — on x86_64, aarch64, cx and PE; the guide's f64-argument list names the field; rows in a
generic inference gate and a tests/tcyr/crossos/ row; the corpus differential names every file that changes.
