# `s.f = g(t.e)` stores the field argument `t.e`, not `g`'s result, when `g` returns a struct — open

**Status:** 🔴 **OPEN** — verified on 6.7.18 (x86_64), 2026-11-09.
**Placement:** unpinned — 6.x-line backlog (a silent wrong-code bug: suggest the next patch).
**Discovered:** 2026-11-09, by impetus's Rust → Cyrius port (M4, the 3D backend's mass properties).
**Reporter:** impetus 2.0.0 port
**Cyrius version at time of report:** 6.7.18
**Severity:** **High: silent wrong code.** It compiles with no diagnostic and stores a plausible value of the right
type: the argument instead of the result.

## Summary

An assignment whose destination is a struct field and whose right side is a call to a struct-returning fn stores the
wrong value when any argument of that call, at any depth, reads a struct-typed field. The destination receives a copy
of that field argument. The callee runs and returns its result correctly, but the result is discarded.

```cyrius
struct V { x: f64; y: f64; z: f64; }
struct L { v: V; u: V; }
fn V_half(q: V): V { var r: V; r.x = q.x * 0.5; r.y = q.y; r.z = q.z; return r; }

l.v.x = 4.0;
l.u = V_half(l.v);        # l.u.x is 4.0, not 2.0: l.u received l.v
```

Measured on 6.7.18 (the repro prints each case):

| Form | Result |
|---|---|
| `l.u = V_half(l.v)`: 24-byte struct, hidden return pointer | **wrong**: stores `l.v` |
| `l.t = W_half(l.w)`: 16-byte struct, two-register return | **wrong** |
| `l.n = M_half(l.m)`: 72-byte struct | **wrong** |
| `p.u = V_half(p.v)` through a `*L` | **wrong** |
| `l.u = V_half(o.v)`: another struct's field | **wrong** |
| `l.u = V_add(w, l.v)`: the field argument second | **wrong**: stores `l.v` |
| `l.u = V_half(V_half(l.v))`: the field nested one call down | **wrong**: stores `l.v` |
| `var t: V = V_half(l.v); l.u = t;` | correct |
| `x = V_half(l.v)`, `var x: V = V_half(l.v)`: a local destination | correct |
| `l.u = V_half(w)`: a local argument | correct |
| `l.u = V_mk(l.v.x)`: an f64-field argument | correct |
| `l.u = l.v.halved()`: a method on a field | correct |
| `l.u = l.u + V_half(l.v)`: the operator form | correct |

It looks as if the field store copies from the last struct-typed lvalue the right side evaluated, rather than from
the call's result storage.

In impetus, `b.inv_inertia = ImMat3_inverse(b.inertia)` left each body's inverse inertia equal to its inertia, and
`self.linear_velocity = ImVec3_scale(self.linear_velocity, damp)` would have dropped the damping. Golden rows caught
the first: 202 of 234 bodies wrong. Any value-struct math stored into record fields is exposed: vectors,
quaternions, matrices, and AABBs folded in place.

## Reproduction

[`repros/2026-11-09-field-store-of-struct-call-copies-a-field-argument.cyr`](repros/2026-11-09-field-store-of-struct-call-copies-a-field-argument.cyr):

```sh
cyrius build docs/development/issues/repros/2026-11-09-field-store-of-struct-call-copies-a-field-argument.cyr /tmp/fsc
/tmp/fsc; echo "exit=$?"
# -- wrong today: a field destination and a struct-field argument --
# l.u = V_half(l.v)            (24 B): WRONG (got x*1000 = 4000, want 2000)
# ... (7 wrong forms) ...
# -- correct today --
# var t = V_half(l.v); l.u = t: ok
# ... (5 correct forms) ...
# 7 stores wrong
# exit=1
```

## Proposed fix

A field store whose right side is a struct-returning call copies from the call's result storage (the hidden return
slot, or the two return registers), as the local-destination and declaration forms already do. Then add the repro's
seven wrong forms as regression rows.

Until that lands, a diagnostic would help: the compiler can see a struct-returning call with a struct-field argument
on the right of a field store, so it could warn there.

## Consumer-side workaround

Bind the call to a local, then store the local: `var t: ImMat3 = ImMat3_inverse(b.inertia); b.inv_inertia = t;`.
impetus does this at every such site (`src/b3_types.cyr`) and its surface-parity gate scans `src/` and `tests/` for
the pattern, so a new site fails the gate.

### pravash (M4 part c, 2026-11-12)

pravash's Rust → Cyrius port hit it in `merge_particles`: `p.position = _pv_mass_weighted(a.position, ma,
b.position, mb, inv)` (a 24-byte `PvVec3` from two `*PvFluidParticle` field arguments) stored `b.position`, and the
velocity likewise. Golden rows caught it: **30 of 30 merge rows wrong**, every scalar field right. Binding each call to
a local fixed all 30. pravash's surface-parity gate carries the same scan as impetus's (`scripts/surface_parity.py`
`field_store_scan`), so a new site fails CI.

## Seen again: sharira (2026-12-02, cyrius 6.7.18), with packed f32 fields

sharira's M0 probe P0 (`sharira/scripts/probes/p0_lang.cyr`; `sharira/docs/development/port-parity.md` §6) checks the
issue on 6.7.18 with the shape of its vector layer: a 12-byte struct of three f32.

```cyrius
struct P0Vec3 { x: f32; y: f32; z: f32; }
struct P0Pair { v: P0Vec3; u: P0Vec3; }
fn p0_half(q: P0Vec3): P0Vec3 { var r: P0Vec3; r.x = q.x * f32_from(0.5); r.y = q.y; r.z = q.z; return r; }

var l: P0Pair;            # l.v = (4.0, 0.0, 0.0)
l.u = p0_half(l.v);       # l.u.x is 4.0 (0x40800000): the argument, not 2.0
```

Binding the call to a local first (`var t: P0Vec3 = p0_half(l.v); l.u = t;`) stores 2.0. The probe's output is pinned
and identical on x86_64 ELF, aarch64 and PE, so the bug is in the frontend on every target, and a fix will show as a
changed line.

This is a third size and a third field type: impetus's 24-byte f64 struct (the hidden return pointer, above), a
16-byte f64 pair returned in two registers (mastishk's probe, `mastishk/scripts/probes/p2_layout.cyr`), and now 12
bytes of packed f32. sharira writes its whole vector layer with out
pointers and binds every struct-returning call to a local first (its `CLAUDE.md`). The array-field proposal would
retire the nested-struct shape where it stands in for an array, but `SharQuat` inside a bone is a real nested struct,
so the fix is still needed.
