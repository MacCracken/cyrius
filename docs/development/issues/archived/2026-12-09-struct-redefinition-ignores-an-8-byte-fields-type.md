# A struct or union redefined with only an 8-byte field's type changed does not warn — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane fe, wave 1; commits `4df8727d8`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Front end — duplicate fields, struct redefinition, f64 truth tests, `#must_use` with `?`)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09: the [repro] exits 1.
**Placement:** 6.7.20 — repair release 2 (fe lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-08, bhava's Rust → Cyrius port (M0 part 3b; probe P0, `bhava/scripts/probes/p0_lang.cyr`,
the facts `P0_DUP_STRUCT_TYPE`, P0-09.24 and P0-09.25 in `bhava/scripts/probes/p0_lang.compile`).
**Severity:** Low. The build is silent, and code written against the second definition computes with the first one's
field type: an f64 add becomes an integer add of the bits, and a `*i64` field is indexed as a `*u8`. It needs two
definitions of one struct name, the vendored-copy shape the 6.6.9 warning was added for.
**Affects:** cyrius 6.7.18 (the repro, x86_64 Linux). bhava's run facts P0-09.24 and P0-09.25 (the f64 change, both
ways round) hold on x86_64 ELF, aarch64 (under qemu) and Windows PE (under wine). Earlier releases were not run.

## Summary

6.6.9 added `warning: struct 'X' redefined with a different layout — the FIRST definition is the one used`.
CHANGELOG [6.6.9] says it "fires when the kind, field count, any field name or any field type differs". 6.7.10 (B7)
added the kind compare for narrow fields that share a width (`i8` / `u8`, `i32` / `u32` / `f32`).

A change of an 8-byte field's type is still silent. That covers a change between any two of i64 (or untyped), u64,
f64, bool and a `*T`, and a change between two `*T` of different T. The first definition still governs every access
to the field: its arithmetic, its load, a bool field's store check and a pointer field's step. The source reads as
the second definition, and nothing says otherwise.

## Reproduction

[repro]: repros/2026-12-09-struct-redefinition-ignores-an-8-byte-fields-type.sh

```sh
sh docs/development/issues/repros/2026-12-09-struct-redefinition-ignores-an-8-byte-fields-type.sh; echo $?
```

Part 1 builds `struct S { a; X; }` then `struct S { a; Y; }` for each pair and counts the warning. Part 2 runs three
two-definition types (F, P, U), each beside a type defined once with the second definition's fields (G, Q, V). The
script works in `build/upstream-repros/struct-redefinition-8-byte-field/`. Output on cyrius 6.7.18, x86_64 Linux:

```
cyrius 6.7.18
== part 1: { a; X; } then { a; Y; }
  b          -> b: f64      warnings: 0
  b: f64     -> b           warnings: 0
  b          -> b: u64      warnings: 0
  b          -> b: bool     warnings: 0
  b          -> b: *u8      warnings: 0
  b: f64     -> b: *f64     warnings: 0
  b: *u8     -> b: *i64     warnings: 0
  b: *f64    -> b: *i64     warnings: 0
  b: i32     -> b: f32      warnings: 1
  b: u32     -> b: i32      warnings: 1
== part 2: run.cyr
  redefinition warnings: 0 (3 is right: F, P, U)
struct F (two definitions), b + b: 0x7ff0000000000000
struct G (one definition),  b + b: 0x4008000000000000
union U (two definitions),  b + b: 0x7ff0000000000000
union V (one definition),   b + b: 0x4008000000000000
struct P (two definitions), b[1]:  0x0000000000000000
struct Q (one definition),  b[1]:  0x0000000000000014
repro: DEFECT PRESENT (an 8-byte field's type change is silent, and the first definition governs)
```

- **F and U** are `{ a; b; }` then `{ a; b: f64; }`. With `b = 1.5` from a typed f64, `b + b` is the integer sum of
  1.5's bits, 2 × 0x3ff8000000000000 = 0x7ff0000000000000 (+inf read as an f64), where 3.0 (0x4008000000000000) is
  right.
- **P** is `{ a; b: *u8; }` then `{ a; b: *i64; }`. With `b` pointing at the words `{ 10, 20 }`, `b[1]` reads the
  byte at offset 1 (0), where 20 is right.
- **bool:** after `{ a; b; }` then `{ a; b: bool; }`, `p.b = 5;` builds and the field reads 5. With the bool
  definition alone, the same store is refused: `cannot store a value that is not a bool into bool field 'b'`.
- **u64:** the i64 to u64 row changes no generated code at 6.7.18. A `u64` field loads, compares and divides as an
  i64: with `p.b = 0 - 1` on a `b: u64` field, `p.b > 1` is false and `p.b / 2` is 0, as on an untyped field. It is
  in the table because the CHANGELOG's wording covers it; whether it should warn is for triage.

**Expected:** each 8-byte row prints `warnings: 1`, as the two narrow rows do, and run.cyr's build prints three
warnings, one each for F, P and U. The values stay the first definition's. The defect is the missing warning, so the
fix is the warning.

## Root cause

`src/frontend/parse/types/struct_def.cyr:31-46`, `_struct_same_layout`, called from `_chk_struct_redef` (`:49`) after
each struct body (`:856`) and union body (`:928`):

- It compares the field count, each field's name and each field's `GETFTYPE`. `GETFTYPE` is the width cell: 0 for
  every 8-byte scalar and pointer, a struct's id for a struct, a negative width for a narrow field.
- It compares the kind side maps, `GFUNS` (the unsigned mark) and `GFFK` (the float kind), only when
  `GETFTYPE < 0`, which is a narrow field.

The 8-byte kinds are recorded outside the width cell:

- `GFFK` = 1 for an f64 field (`src/common/util.cyr:1527-1547`, set by `ADDFIELDFK` from `_field_name_kind`,
  `struct_def.cyr:100-114`);
- `GFBOOL` for a bool field (`util.cyr:1548-1563`);
- `_fld_ps` for a `*T` field, holding its step word (`src/frontend/parse/types/ptr_ann.cyr:876-894`), read through
  `_fld_ps_get` (`ptr_ann.cyr:1109`), which also sizes a pointee struct declared later.

`_struct_same_layout` reads none of these for an 8-byte field. A `u64` field is recorded as kind 0, like i64,
cstring, Result, Option, Tagged and an enum (`struct_def.cyr:113`), so no map tells u64 from i64.

The gate `tests/gates/frontend/redefinition_layout_and_enum_over_var.sh` says in its header that it uses "an 8-byte
struct type, because f64 / i64 / untyped do not differ to the parser". That was written at 6.6.11. `GFFK` has
recorded an f64 field since 6.6.10, and field loads have been typed by it since then, so f64 and i64 do differ to the
parser at 6.7.18.

## Proposed fix

In `_struct_same_layout`, compare for every field, not only a narrow one, the side maps that already hold an 8-byte
field's kind:

```cyrius
if (GFFK(S, a, i) != GFFK(S, b, i)) { return 0; }
if (GFBOOL(S, a, i) != GFBOOL(S, b, i)) { return 0; }
if (_fld_ps_get(S, a, i) != _fld_ps_get(S, b, i)) { return 0; }
```

`GFUNS` marks narrow fields only, so it can stay in the narrow branch. Not checked against the internals: whether
`_fld_ps_get` is safe to call from `_chk_struct_redef`, which runs after `_fld_pp_end`, for a struct whose pointee is
declared later. Comparing the raw `_fld_ps` word is not enough there, since that word holds a token index, which
differs between two definitions that name the same struct.

The u64 row needs a recorded kind first. Without one, i64 and u64 stay equal to the compare, which is harmless while
the two compile alike.

The gate above could take the f64, bool and `*T` rows as warn rows, beside the identical redefinition that stays
silent.

## Consumer-side workaround

Define each struct once. bhava's full bundle links seven sibling libraries and patra, so bhava checks names as text
before the compiler sees them: `bhava/scripts/p12_names.py` refuses any conflicting duplicate, an 8-byte field type
change included, across bhava's sources and every bundle it links. Its self-test holds the case: "a struct with an
8-byte field's type changed".
