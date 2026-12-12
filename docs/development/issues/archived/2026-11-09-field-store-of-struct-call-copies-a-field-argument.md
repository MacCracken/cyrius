# `s.f = g(t.e)` stores the field argument `t.e`, not `g`'s result, when `g` returns a struct — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane parse, commit `fddfdd893`; no decision needed — a wrong value fixed to what the source says): `_fsc_call` (src/frontend/parse/decl/field.cyr) reset the field store's copy-source record and then parsed the struct-returning call, and a by-value struct-field argument recorded itself in that same record (`_fla_take`), so the store copied the argument; the record is now made after the call parses (struct_lit.cyr's order). The filed repro prints "every store correct" and exits 0 (it printed the 7 WRONG rows, "7 stores wrong", exit 1) on x86_64, aarch64 (qemu-aarch64 and pi), cx (cxvm), PE (wine and cass), Mach-O arm64 (ecb) and Mach-O x86_64 (ach); sharira's 12-byte f32 shape, the 16-byte two-register pair and a 16-byte integer pair store the result too. The one reorder covers the class: a free and an explicit-generic call, wrapped, as a for step, a global's or nested field destination, a global's field argument, in a closure, nested calls. Binding the call to a local first (impetus, pravash, sharira) keeps working and is no longer needed. Rows: tests/tcyr/crossos/field_store_struct_call_field_arg.tcyr (25: the repro's 7 wrong forms, sharira's f32 12 B, a 16 B integer pair, 10 more shapes of the same record, 6 controls incl. the operator form; 19 of 25 FAIL with the fix reverted, on every target above; 25 / 25 under CYRIUS_DCE=1 and CYRIUS_IR=3). Met beside it and fixed: a refused zone `var c: S;` (`e4e57d034`) and a refused struct-valued global initialiser (`f51b3c0e5`) no longer cascade "a pointer of another depth" at each `&` of them. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🔴 **OPEN** — verified on 6.7.18 (x86_64), 2026-11-09.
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
