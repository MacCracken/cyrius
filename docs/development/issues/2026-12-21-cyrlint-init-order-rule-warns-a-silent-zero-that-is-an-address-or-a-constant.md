# cyrlint's init-order rule warns a "silent zero" where the value is an address or an already-set constant

**Status:** 🟡 **OPEN** — reproduced 2026-12-21 with the released 6.7.24 cyrlint and on main fa6df5420 (6.8.0 in flight),
x86_64.
**Placement:** 6.8.1 — a tooling bite beside the seams (the 6.8.0 integration's placement, 2026-12-21, the agent's
default: a false warning, no wrong code; CLAUDE.md folds tooling fixes into adjacent work rather than giving them a slot)
— never 7.x.
**Discovered:** 2026-12-21, by the 6.8.0 fval lane (unit V1, its Blocked line); widened at the integration (the
constant-initializer half). Older than the lane: the rule has read every later name as a zero since it shipped.
**Severity:** Low (a false warning; no program changes). It costs trust in a rule whose true warning is a real silent zero:
a linter that cries wolf on `&GB` teaches its reader to skip the one on `var B = g();`.
**Why filed, not fixed in 6.8.0:** telling the cases apart needs facts cyrlint's byte-level scanner does not have today —
whether a use is an address (the declaration's `*S` annotation, the later global's struct type, a struct literal's field
types: positional, named, nested) and whether the later global's initializer is one the compiler emits as data. That is a
day-plus repair; fixing only the written `&GB` would ship a subset of the class.

## Reproduction

The init-order rule (programs/cyrlint.cyr, "global var init refs 'X' declared at line N (silent zero at init)") warns on
every top-level `var` initializer naming a global declared below it. Six files, each run with `cyrlint f.cyr` and
compiled with `cycc` (x86_64):

```cyrius
# a.cyr — an address: false warning (exits 2)
struct P3 { x; y; z; }
var GP: *P3 = &GB;
var GB: P3 = P3 { 1, 2, 3 };
syscall(60, GP.y);
```

```cyrius
# b.cyr — D17's address of an inline struct global: false warning (exits 2)
struct P3 { x; y; z; }
var GP: *P3 = GB;
var GB: P3 = P3 { 1, 2, 3 };
syscall(60, GP.y);
```

```cyrius
# c.cyr — a constant initializer, already in the data: false warning (exits 5)
var GX = GN;
var GN = 5;
syscall(60, GX);
```

```cyrius
# e.cyr — the same through an expression: false warning (exits 6)
var GX = GN + 1;
var GN = 5;
syscall(60, GX);
```

```cyrius
# d.cyr — an initializer that runs at init: a TRUE warning (exits 0)
fn f(): i64 { return 5; }
var GX = GN;
var GN = f();
syscall(60, GX);
```

```cyrius
# g.cyr — the same with a typed, mixed initializer: a TRUE warning (exits 0)
fn f(): i64 { return 5; }
var GX = GN;
var GN: i64 = 5 + f();
syscall(60, GX);
```

Each of the six draws one warning; only d and g are zeros. The same false warning falls on a33's `W { GB, 1 }` and a34's
`var GH: *P3 = (GB.s);` of a later struct global: tests/tcyr/crossos/struct_field_ptr_slot.tcyr draws two (lines 45 and
47, `W { n: 2, p: (GB.s) }` and `(GB.s)` of the `GB` declared at line 48), deliberately, because it covers the zone's
forward reference. Nothing else under `tests/tcyr` or `lib/` draws one (swept at the integration). No gate lints `.tcyr`
files. Probes: /home/macro/.cache/c6/s680/w5i/lint/{a,b,c,d,e,g}.cyr.

## Cause

The rule's header (above `_is_id_start` in programs/cyrlint.cyr) collects every top-level `var` name with its line and
warns on any initializer identifier declared at a later line. Its own comment records the zero as measured "against a
later `var B = g();`" — an initializer that runs at init. A later global whose initializer the compiler emits as data
already holds its value, and the address of any global is fixed at link time; the scanner tells neither apart.

## Acceptance

- a, b, c and e draw no init-order warning; d and g still do, as does `pub var A = 1 + B;` against a later
  `var B = g();` (the rule's 6.6.5 case).
- An address use of a later global draws none in every slot a34 / a33 / D17 name: `&GB`, `var GP: *P3 = GB;`,
  `var GH: *P3 = (GB.s);`, `W { GB, 1 }` and `W { n: 2, p: (GB.s) }` (positional, named, nested); a VALUE use of a later
  struct global whose initializer runs at init still warns.
- "Emitted as data" is the compiler's own judgment, read from (or shared with) the compiler, not a copy that can drift
  (as the scanner's `#` list is the lexer's LEXATTRWORD since 6.7.11).
- tests/tcyr/crossos/struct_field_ptr_slot.tcyr lints with no init-order warning.
- A gate with one row per shape above and a `# mutant:` line per arm, each mutant killed.
