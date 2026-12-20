# Inline fixed-size array fields in structs: `name: T[N]`, stored in the struct, subscripted as `s.f[i]` — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane arrays, wave 2. Picked by the user's D1 (2026-12-18): `name: T[N]` is stored in the struct and subscripted `s.f[i]`, with scalar, narrow, float, bool and struct elements, in a struct, a union and a generic, through a pointer, in literals, copies and every `#derive`. a9, an agent default, settles what the text left open, and departs from it twice: `&s.f` stays refused (rule 7 asked for element 0's address) and N = 0 is accepted (rule 3 asked for a refusal). Rows: `tests/tcyr/crossos/array_struct_fields.tcyr`, `array_struct_elements.tcyr`, `derive_array_fields.tcyr`, `derive_array_struct_fields.tcyr` and `tests/gates/frontend/array_field_refused.sh`; bench `benches/bench_array_field.bcyr`). CHANGELOG [6.7.22]

**Filed:** 2026-12-02 from mastishk (Rust 1.3.0 → Cyrius 2.0.0 port), cyrius 6.7.18.
**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **PROPOSED**. A language addition with measured consumer workarounds. Nothing is blocked.
**Placement:** 6.7.22 (wave 2, lane arrays, units R1 and R2) — never 7.x.
**Decision (user, 2026-12-18, at the 6.7.22 open):** D1 — picked as one of 6.7.22's two proposals.
**Severity:** Quality of life and port fidelity, with correctness edges. 52 struct or layout definitions in 9 repos
stand in for a fixed array today. Three hazards come with them: elements read untyped through `load64`, byte offsets
kept by hand, and, for the nested-struct form, the open High-severity field-store-of-call bug (probe r7 below).
**Affects:**
- **compiler frontend:** `parse/types/struct.cyr`, `struct_def.cyr`, `parse/decl/field.cyr`, `struct_lit.cyr`,
  `gvar_init.cyr`, `parse/expr/subscript.cyr`, and in bite C `lex/pp/derive.cyr`, `serialize.cyr`, `accessor.cyr`.
  There's no IR, backend or stdlib change: element access reuses the 6.7.8 `*T` subscript emitters;
- **docs:** the guide's *Field types* (1676), *Subscripts* (451), *The bounds-checked mode* (3338) and *Derive* (4496);
- **consumers:** the 9 repos in the table below, and mastishk (port plan §1.2: the `[f32; 12]` ledgers at
  `src/pharmacology.rs:505–595`).

**Related:**
- `proposals/archived/2026-07-06-array-typed-struct-fields-design.md`, the `Vec<T>` handle field (see below);
- `issues/archived/2026-11-09-field-store-of-struct-call-copies-a-field-argument.md`;
- `issues/archived/2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md`.

No open issue, proposal or roadmap entry asks for inline array fields. The only earlier mention is
`proposals/archived/2026-07-03-derive-json-codec.md`. It found that `struct { x: T[]; }` doesn't parse and filed the
case to v6.4.x, where it became the `Vec<T>` design.

Paths under `issues/` and `proposals/` are in `cyrius/docs/development/`. Compiler anchors are under
`cyrius/src/frontend/` at 6.7.18, re-read 2026-12-02. The probes (r1–r8, b1) are in this session's
`scratchpad/prop-array/`, built with the installed 6.7.18 on x86_64 (AMD Ryzen 7 5800H).

## Summary

A local can be a fixed array (`var a: f64[12];`, with typed `a[i]` since 6.6.12 and 6.7.8). A struct field can't:

```cyrius
struct Ledger { active; w: f32[12]; }    # error:<source>:1:31: expected identifier, got '['        (probe r1)
var p: *f64 = &s.o0;                      # the address of a field is not taken - write `&x + offset` ...  (r2)
```

So every port of a Rust `[T; N]` field picks one of four stand-ins: N consecutive fields, a tuple field, an enum of
byte offsets over `alloc(size)`, or a heap buffer. Each indexes its elements through offsets computed by hand. This
proposal asks for:

```cyrius
struct Ledger { active: bool; offset: f32[12]; mult: f32[12]; }   # 8 + 48 + 48 = 104 bytes, packed, inline
l.offset[i] = l.offset[i] + d;     # typed f32; checked against 12 under --bounds
p.mult[i] *= 0.5;                  # through a *Ledger, OP= included
var q: *f32 = &l.mult;             # the elements' address, as `&a` is for a local array
```

## Motivation: the workarounds

I scanned every `.cyr` file under `~/Repos`, excluding vendored `lib/`, `build/`, `dist/`, `rust-old/`, `target/`,
`.claude/worktrees`, archives, cyrius's own test fixtures and `scripts/probes`. I looked for:
- runs of 3 or more numbered fields;
- tuple fields;
- enum offset layouts;
- heap buffers documented as holding a Rust `[T; N]`.

A site counts only when the Rust source (`rust-old/` or git history) or the port's own comment shows that it replaces an
array. The counts are struct or layout definitions.

| Repo | Site | What it holds, and how it is indexed |
|---|---|---|
| **N consecutive fields (19)** | | |
| impetus | `src/b2_contacts.cyr:32` | `ImContactPrep.bias0..bias3` (Rust `[f64; MAX_MANIFOLD_POINTS]`); `_im_b2_prep_bias(p, i)` is `p + 48 + i * 8` (`:50`) |
| impetus | `src/spring.cyr:26`, `src/b3_narrowphase.cyr:760` | `ImSpring.m0..m3` (`m: [f64; 4]`); `ImEpaFace3d.i0..i2` (`idx: [usize; 3]`) |
| garjan | `src/insect.cyr:21`, `:49` | `det0..det7` in `InsectParams` and `Insect` (`swarm_detunings: [f32; 8]`); an 8-way `if` chain picks one (`:75`) |
| prani | `src/species.cyr:264`, `:288`; `src/voice.cyr:486` | `formant0..2`, `bandwidth0..2` (`[f32; 3]` ×2) in `SpeciesParams` and `Pr64SpeciesParams`; `FormantBlend.f0..f2, b0..b2`. Each is repeated in `src/f64/` |
| soorat | `src/layout.cyr:14`, `:23`, `:54`, `:63`, `:73`; `src/shadow_math.cyr:15`; `src/acoustic.cyr:18`; `src/thermo.cyr:16` | generated `joints_0..joints_127` (128 `SrM4` fields), `lights_0..7`, `normal_matrix_0..2`, `matrices_0..3`, `face_matrices_0..5`, `origin_0..2` (×2), `SrM4.c0..c3`; indexed as `out + 16 + i * 64` (`src/animation.cyr:107`, `src/lights.cyr:87`, `src/shadow_math.cyr:38`) |
| rasayan | `src/glycolysis.cyr:104`, `src/tca.cyr:93`, `src/etc.cyr:72` | `rate_hk`…`rate_pk` (`step_rates: [f64; 10]`), then 9 and 5 more; `ry_*_step_rates(&f)` returns `w + 40` (`glycolysis.cyr:205`) |
| **Tuple fields (9)** | | |
| bijli | `src/charge.cyr:18`; `src/polarization.cyr:429`, `:602`; `src/relativity.cyr:30`; `src/soorat.cyr:22`, `:35`, `:92` | `[f64; 3]`, `[f64; 4]` and `[[f64; 4]; 4]` as 3-, 4- and 16-element tuples; indexed through retype helpers such as `_bj_pol_f64p(p): *f64` (`polarization.cyr:578`) |
| pravash | `src/coupling.cyr:35`, `src/common.cyr:75` | `half_extents` and `conformation` (`[f64; 3]`) as `(f64, f64, f64)` |
| **Enum offsets over `alloc` (18)** | | |
| goonj | `src/material.cyr:17`, `beam.cyr:25`, `:36`, `radiosity.cyr:24`, `ray.cyr:35`, `:38`, `:41`, `dhvani.cyr:29`, `vibroacoustics.cyr:18`, `impulse.cyr:30`, `image_source.cyr:24`, `:32`, `directivity.cyr:31`, `diffuse.cyr:27`, `kiran.cyr:22`, `udfa.cyr:21`, `soorat.cyr:23`, `:27` | no `struct` at all: `enum AmLayout { AM_NAME = 0, AM_ABS = 8, AM_SCAT = 72 }`, an "8×f64 block via manual struct layout" for each `[f32; NUM_BANDS]`; read as `load64(c + LRC_ENERGY + i * 8)` (`diffuse.cyr:75`) |
| **Heap side buffers (6)** | | |
| naad | `src/osc_unison.cyr:45`, `acoustics_fdn.cyr:201`, `drum.cyr:318`, `mod_matrix.cyr:98`, `formant.cyr:188`, `:226` | a `vec` per Rust `[f32; 8]`, `[f32; 6]` or `[f32; 3]` field, allocated in the constructor (`_naad_vec_zeros_or_stop(8)`); the port audit's rule is "Fixed `[f32; N]` inline arrays → a `vec`" (`docs/development/port-audit.md:54`) |

**52 definitions in 9 repos.** Two documents record the convention as policy: rasayan's ADR
(`docs/adr/0002-port-api-divergences.md`, row 14) and mastishk's port plan (`docs/development/mastishk-port-plan.md:129`,
two ledgers still to be written). soorat's notes say it directly: "Array fields are refused. A fixed array becomes
indexed fields, generated, never retyped" (`soorat/docs/development/port-parity.md:54`).

**Not counted:**
- axis-suffixed fields that replace an array by their own comments: 10, in garjan `src/soorat.cyr:30–96`, ushma
  `src/soorat.cyr:26–90` and pravash `src/compute.cyr:290`. They read well, but serde writes arrays;
- named vector types (`ImVec3`, `PvVec3`, `HVec3`, `SrV4`);
- runs that were never arrays in Rust: svara's `f1..f5`, the biquads' `b0..b2`, and prakash's coefficients;
- goonj's 14 `alloc(NUM_BANDS * 8)` buffers for array returns and scratch;
- kernel and on-disk layouts (agnos's ZFS, rekha's font tables).

Named runs were found only where a comment documents them, so 52 is a lower bound.

**What the workarounds cost.**
- **Readability and upkeep.**
  - impetus's `p + 48 + i * 8` breaks silently if a field is added above `bias0`.
  - rasayan guards its offsets with `#assert sizeof(RyGlycolysisFlux) == 40 + 8 * 10` (`glycolysis.cyr:209`).
  - goonj restates every offset in an enum, and soorat generates 128 field names from a script.
- **Typing.**
  - `load64(p + 8 * i)` is an integer until it is bound to an `f64` (guide 1743).
  - A helper that returns the address as `i64` warns "assigning non-pointer to typed pointer" when its result is stored
    in a `*f64` (probe b1). bijli carries nine one-line `*f64` retype helpers for this and for similar buffers.
  - rasayan's helper must drop the pointer type before adding 40: "`f + n` would step n · 120 bytes"
    (`glycolysis.cyr:206`).
- **The field-store-of-call bug.**
  - **Nested struct: exposed.** A struct holds a 4-field `A4` (x0..x3: f64) twice, and `l.mult = A4_half(l.off)` stores
    `l.off`: probe r7 got 40 where 20 is right.
  - **Tuple: refused at compile time.** "a multi-value call 'half3' is not stored into a tuple field - bind it first"
    (probe r6).
  - **Inline array: out of reach.** No call returns `T[N]`, so the bug has no array destination.
- **No bounds checking.**
  - None of the stand-ins is checked under `--bounds`: a `*T` subscript is checked for a negative index only (guide
    3338), and `load64` not at all.
  - garjan's `if` chain returns `det7` for any voice out of range, and goonj checks by hand (`diffuse.cyr:73–75`).
- **Serialization.** serde writes `[T; N]` as an array. garjan flattened `swarm_detunings` "so `#derive(Serialize)`'s
  single-pass `from_json_str` works" (`insect.cyr:15–18`), so its document has eight keys where Rust's has one array.
- **Speed: neutral, except the `if` chain.** Probe b1 updates 12 f64 elements (`x = x * 0.5 + 1.0`) 2,000,000 times.
  Three runs agreed within 2%:

  | variant | ns per 12-element update |
  |---|---:|
  | named fields, unrolled by hand (`s.o0 = s.o0 * 0.5 + 1.0; …`) | 18.7 |
  | consecutive fields, `*f64` from a helper, `q[i]` loop | 35.0 |
  | consecutive fields, `load64` / `store64(p + 8 * i)` loop | 40.0 |
  | consecutive fields, `if`-chain get / set per index (garjan's shape) | 139 |
  | side buffer: a `w: *f64` field, `s.w[i]` loop (naad's shape, typed) | 36.7 |
  | local `var a: f64[12]`, `a[i]` loop: the lowering this proposal reuses | 32.9 |

  The feature buys correctness and clarity, not speed:
  - it is within 6% of the typed-pointer workaround;
  - it takes 18% less time than the untyped `load64` loop;
  - it is 4.2× faster than the `if` chain.

  Unrolling by hand stays fastest because cycc doesn't unroll loops. Constant subscripts (`s.f[0]`…`s.f[11]`) keep that
  option: `_bck_cidx` proves them in range at compile time, so they need no run-time check.

## Relation to the archived `Vec<T>` field design (2026-07-06)

That design was signed off for svara's growable serde vectors and shipped in 6.4.11–6.4.13 (`completed-phases.md:195`).
It chose "a typed `Vec<T>` *handle* — an 8-byte i64 pointer to the heap Vec … NOT inline fixed `T[N]`".

This proposal is the case it set aside. N is fixed at compile time and the elements sit inside the struct:
- `sizeof` counts them, and they are copied with the struct;
- nothing is allocated;
- the struct holds the bytes a `#[repr(C)]` layout or a GPU uniform needs (soorat's 15 types).

**What carries over:**
- **Its metadata approach.** A far-negative sentinel in the existing ftype cell, tested first in `FIELDSZ`, with no new
  heap pool (today `MKVEC` / `IS_VEC_FIELD`, `parse/types/struct.cyr:244`, `:247`, and `FIELDSZ`'s first line, `:259`).
  The array's sentinel can carry the whole type (an element code and N), so it needs no side table either.
- **Its risk #1, the guard obligation, in a sharper form.** A `Vec` field is one word to `FIELDSZ`, so most readers
  stayed safe. An array is N × w, so every reader that treats a non-struct field as one leaf of width `FIELDSZ` must
  learn otherwise.
- **Its risk #2:** the two struct-literal copies, local and global.
- **Its risk #3: the two parsers.** Today a `[` stops the derive walk (`PP_DTYPE`, `lex/pp/derive.cyr:475–481`).

## Proposed semantics: hard rules

1. **Syntax.** `name: T[N];` in a struct or union body.
   - `T` is a field type name.
   - `N` is an integer const expression, read in the const context that `var a: T[N]` uses.
   - One dimension only: `T[N][M]` is refused by name (write `T[N * M]` or use an element struct).
2. **Elements.**
   - **Supported:** `i8`..`i64`, `u8`..`u64`, `f32`, `f64` and `bool`, the elements a subscript loads today.
   - **A struct or union `S[N]`:** bite D (rule 9).
   - **Refused by name:** `*T`, `Str`, `Vec`, `cstring`, an enum, a vector type, `u128`, a tuple, `dyn` and a type
     parameter. The local-array subscript refuses the same (guide 513).
3. **Refused N.** A non-constant or negative N, in the const context's words. `N * sizeof(T)` over 2 GiB (`_arr_size_ok`,
   as for locals). N = 0 (open question 2).
4. **Storage.**
   - **Layout:** N × `sizeof(T)` bytes, inline, at stride `sizeof(T)`, packed after the previous field with no padding.
     An element may be unaligned under the 6.7.10 rules (guide 1696–1722): an `f32[4]` after a `u8` starts at offset 1.
   - **What follows from `STRUCTSZ`:** `sizeof(S)`, later offsets, a `*S`'s step, `S[M]`, `AGG_NSLOTS` and the by-value
     class.
   - **Counting:** it is one field toward the 256-field cap, and one member of a union.
5. **Access.**
   - **Bases:** a local or global struct (`s.f[i]`), a `*S` (`p.f[i]`), `self`, a chain (`a.b.f[i]`), a closure's
     capture and a call's result (`mk().f[i]`).
   - **Operations:** read, `=` and the eleven compound operators, in statements and in a classic `for` step. The base
     is evaluated before the index.
   - **Typing,** as for a local `var a: T[N]`:
     - an `f64` element is an f64 value;
     - an `f32` element is its 4 bytes, typed f32, and an f64 stored into it rounds;
     - a narrow integer is sign- or zero-extended on read, and truncated with the narrowing warning on store;
     - a `bool` element takes only a bool.
6. **Bounds.**
   - **In the mode** (`#bounds`, `--bounds`, `CYRIUS_BOUNDS=1`, `[build] bounds`), `s.f[i]` is checked against its exact
     N. This is the typed-array check, not the `*T` negative-only one.
   - **A constant index** out of range warns in every mode, and is an error under the mode.
   - **Exemptions:** `@unsafe { }` turns the check off. Raw `load*`/`store*` through `&s.f` stay unchecked, as `&a + e`
     does.
7. **Addresses.**
   - `&s.f` (and `&p.f`) is element 0's address, exactly as `&a` is for a local typed array: an address a `*T` takes
     without a warning (probe r8). It is the one exception to D3 (b), "the address of a field is not taken" (open
     question 1).
   - `&s.f[i]` follows `&a[i]`: refused, with the hint `&s.f + i * sizeof(T)`.
8. **The whole field.**
   - **Not a value.** Without a subscript, `s.f` is refused by name, as a whole tuple field is.
   - **One exception:** a copy between fields of the identical `T[N]` (`s.f = t.f`, `p.f = s.f`), which copies
     N × `sizeof(T)` bytes.
   - **No by-value `T[N]`.** No function takes or returns one here: pass `&s.f` and N.
   - **Struct copies** (assignment, by-value parameters and returns, `*p = s`, captures) carry the elements, so two copies
     never share them.
9. **Initializers.**
   - **A positional literal** flattens the N elements as N leaves, as a nested struct's leaves are
     (`Rect { 0, 0, 10, 5 }`). `Ledger { true, 0.0, …, 1.0, … }` lists 1 + 12 + 12 values. A short literal is "missing
     struct field in initializer", as today.
   - **The named form** takes no array field yet, as it takes no nested struct (open question 3).
   - **A global's literal** writes constants into the program image under the array-initializer rules (guide 398–447).
   - **For `S[N]` (bite D),** storage, copies and literals follow rules 4, 8 and 9, but `s.f[i]` on a struct element is
     refused, as it is on a local `Pt[N]` (open question 4). Meanwhile: `var e: *S = &s.f + i * sizeof(S); e.x`.

## Implementation sketch

- **Metadata.** `MKARR` / `IS_ARR_FIELD` / `ARR_ELEM` / `ARR_N` beside `MKVEC` (`parse/types/struct.cyr:235–251`).
  - **The cell:** `ft = ARR_BASE - ((N << 16) | (elem + 0x100))`, where `ARR_BASE = 0 - (1 << 48)` and `elem` is the
    normal field encoding (0, -1 / -2 / -4, or a sid from 1 to 1024).
  - **No overlap:** the window lies far below `Vec`'s (-0x80000, -0x40000] and is disjoint from every real ftype.
  - **Layout equality:** equal `T[N]` give equal cells, so `_struct_same_layout` (`struct_def.cyr:31`) is unchanged.
  - **The element's kind:** it goes on the field's pool entry through `SFFK` / `SFUNS` / `SFBOOL`, as
    `_add_narrow_field` (`struct_def.cyr:325`) does. These are `alloc`'d side tables, so there is no heap layout change.
- **Parse.**
  - **Struct:** in `PARSE_STRUCT_DEF` (`struct_def.cyr:752`), after the type name in the scalar arm (`:833`) and the
    named arm (`:840`), peek for `[` (token 28). Read N with `_ce_eval_int` (`parse/fn/const_eval.cyr:1781`), check it
    with `_arr_size_ok` (`parse/decl/array.cyr:427`), expect `]`, then `ADDFIELDTYPED` with `MKARR`.
  - **Union:** `PARSE_UNION_DEF` (`:861`) is the twin.
  - **Generics:** the generic instance arm (`:802`) refuses an array field.
  - **Today's error:** the loop's `ERR_EXPECT` (`:788`) after `_fld_sep` (`parse/types/enum.cyr:31`) leaves the `[`.
- **Size.** `FIELDSZ` (`struct.cyr:258`) returns `ARR_N × FIELDSZ(ARR_ELEM)` on its first line. Unchanged: `STRUCTSZ`
  (`:269`), `FIELDOFF` (`:318`), `AGG_NSLOTS` (`:291`) and `sizeof` (`_tn_bytes`, `parse/types/type.cyr:281`).
- **Guard audit.** Of `GETFTYPE`'s 44 call sites, those that read a non-struct field as one word or one leaf need an
  array arm first:
  - `_fld_lw` and `_fld_compound` (`parse/decl/field.cyr:217`, `:233`; refuse `s.f += 1`);
  - `_fld_leaf_load` and `_fld_sval_ra` (`:2121`, `:2135`);
  - `_spi_is_nested`, `_spi_leaf` and `_sl_named_nest` (`parse/decl/struct_lit.cyr:177`, `:184`, `:685`);
  - the global-image walk (`parse/decl/gvar_init.cyr:467–552`, whose `_gai_put(d + off, FIELDSZ(S, ft), v)` would write
    N × w bytes from one value);
  - `_fsc_copy` (`field.cyr:660`).
- **Reads.**
  - **The address:** `_field_load_on` (`field.cyr:1950`) leaves the leaf's address in x1 (`:2110–2111`), then calls
    `_fld_leaf_load` (`:2113`). An array leaf followed by `[` moves that address into rax instead of loading it.
  - **The type:** `_field_load_type` (`:2197`) records the element's step word, `_ps_word(sizeof(T), ed)` with `ed` from
    `_ek_of_code` (`array.cyr:142`), and N.
  - **The subscript:** 6.7.8's `h.p[i]` path then runs unchanged: `_sub_post` → `_sub_word` → `_psub_ed` → `_psub_addr`
    → `_esub_load` (`parse/expr/subscript.cyr:490`, `:342`, `:406`, `:438`, `:194`). The one change: `_psub_addr`
    passes N to `_bck_open` / `_bck_site` (`:826`, `:846`) instead of -1.
  - **Without a `[`:** the field is refused, beside `_tup_fld_rchk` (`field.cyr:1228`, called at `:2105`).
- **Stores.** `_fst_on`'s `[` arm (`field.cyr:2423`) reaches `_fld_sub_store` (`:2232`). For an array field it skips the
  `ELOAD64` (the address is the base) and passes N. `_esub_assign` (`subscript.cyr:238`) stores the element.
- **Address.** `_addr_field_post` (`subscript.cyr:473`) returns an array leaf's address where it now refuses.
- **Literals.** `_spi_fields` (`struct_lit.cyr:164`) gets an array arm: N leaves of `FIELDSZ(elem)` at `off + k * w`.
  `EMIT_GVAR_INITS` (`gvar_init.cyr:1233`) needs the same arm: the archived design's two-copies trap.
- **Derive (bite C).**
  - **Parse:** `PP_DTYPE` (`lex/pp/derive.cyr:475`) captures `[N]`, and the offset loop (`:979–1001`) sizes it.
  - **Codecs:** `PP_DERIVE_SERIALIZE_BODY` (`serialize.cyr:6`) emits an array loop.
  - **Accessors:** `PP_DERIVE_ACCESSORS_BODY` (`accessor.cyr:276`) emits `S_f(p, i)` and `S_set_f(p, i, v)`.
  - **Until then:** refuse the field by name with `PP_DREFUSE` (`derive.cyr:710`), as tuple and `dyn` fields are, so
    the layout backstop (`:1056`) never has to catch it.
- **Backends and IR: none.** Element access goes through `_esub_load` / `_esub_assign` and 6.7.8's per-backend emitters.
  `_psub_addr` already marks its base `IR_RAW_EMIT`.
- **Tooling.**
  - **cyrius-lsp:** none. It indexes top-level declarations only (`programs/cyrius-lsp.cyr:481`, `:551`) and takes its
    diagnostics from the compiler.
  - **cyrfmt:** none. It indents by braces (`programs/cyrfmt.cyr:97`).
  - **cyrlint:** optional. Its overrun rule (`programs/cyrlint.cyr:1083`) covers bare locals only and could be extended.
  - **cyrius_api_surface** (`:227`) lists the new accessors.

## Tests

- **Elements.** `tests/tcyr/crossos/` rows, shaped like `narrow_unsigned_f32_fields.tcyr`, one per element type:
  - `sizeof` and the next field's offset (`#assert`);
  - read, `=` and OP= through a local, a global, a `*S` parameter, `self`, `a.b.f[i]`, a closure capture and
    `mk().f[i]`;
  - f32 rounding, sign and zero extension, and the narrowing warning.
- **Layout.**
  - An array after a `u8`: unaligned, its bytes compared with hand-written `store*`s.
  - A union.
  - rasayan's `#assert sizeof(RyGlycolysisFlux) == 40 + 8 * 10` holds with `step_rates: f64[10]`.
- **Copies.**
  - Assignment, and by-value arguments and returns, in each size class.
  - `s.f = t.f`, and no aliasing after a copy.
  - The field-store-of-call issue's forms on an array-bearing struct behave exactly as without the array.
- **Literals.** Positional, local and global (both copies); a short literal is an error; the global image values
  (fit, f32 rounding).
- **Refusals.** A gate shaped like `tests/gates/frontend/address_of_field_refused.sh`, one error per case at its token:
  - N non-constant, negative, 0 or over 2 GiB;
  - `T[N][M]`, each refused element, and a type parameter;
  - `s.f` as a value, `&s.f[i]` and `s.f += 1`;
  - `s.f[i]` on a struct element, and the named form.
- **Bounds.** Rows in `tests/gates/frontend/bounds_mode_checked.sh`:
  - `s.f[12]` on an `f64[12]` exits 134 with `bounds: index 12 out of [0, 12)`;
  - a negative index, and the constant-index warning;
  - `@unsafe` turns the check off;
  - `p.f[i]` through a `*S` is checked against N.
- **Targets.** The rows under `cyrius test --aarch64`, cx and PE. cycc stays byte-identical (it declares no array
  field), and seed-derive passes.
- **Derive (bite C).** Round trip, byte for byte against serde_json's `[..]`. A wrong length is refused. Accessors.
- **Bench.** Probe b1's six variants as a bench row, so the "within 6%" claim stays measured.

## Interactions

- **derive JSON:** serde writes `[T; N]` as a JSON array and refuses any other length ("invalid length"). The derive
  should match, with the float-text caveats of `issues/2026-11-11-derive-json-…`. Most ports hand-write their codecs,
  so bite C is not on mastishk's critical path.
- **Debug:** no `#derive(Debug)` exists at 6.7.18 (`issues/archived/2026-11-13-derive-debug-and-shortest-float-digits.md`). When
  it lands, an array prints `[a, b, …]`, as Rust's `{:?}` does.
- **Generics:** refused in a generic struct and with a parameter T, as `Vec<T>` was in its R1. Without const generics, a
  generic N is out of scope.
- **Unions:** allowed, sized by the usual maximum. `union { b: u8[8]; f: f64; }` is a type pun.
- **`sizeof`:** follows `STRUCTSZ`, elements included. No `sizeof(T[N])` type spelling is proposed.
- **The field-store-of-call issue:** an array field is never the bug's destination (rule 8). A struct that contains one
  is exposed exactly as any struct over 16 B is today. The feature retires the nested-struct stand-in's exposure
  (probe r7).
- **`--bounds`:** rule 6. This is the first exact extent check that reaches struct data.
- **`#derive(accessors)`:** getters stay untyped, as for `f64` fields (guide 1743).

## Alternatives considered

1. **The consecutive-fields convention (status quo):** 19 structs in 5 repos, and policy in rasayan's ADR 0002 and
   mastishk's plan.
   - **Costs:** untyped access, offsets kept by hand, no bounds check and a hand codec.
   - **Speed:** the `if`-chain variant is 4× slower than the typed-pointer helper.
2. **A `Vec<T>` handle per the archived design (naad's 6 structs).**
   - **An allocation per struct,** with a failure path.
   - **A shared handle:** two struct copies share one buffer. Rust's `[T; N]` is `Copy`, and mastishk's
     `*self = Self::default()` must reset the elements, not rebind a buffer.
   - **No inline bytes** for `#[repr(C)]` or GPU layouts.
   - **The open `vec` issues** (`issues/archived/2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md`).

   This proposal takes that design's metadata technique, not its representation.
3. **A nested struct of N fields with pointer access (soorat's `SrM4`).**
   - **Gains:** layout, copies and literals come free.
   - **Costs:** a struct per length, and a run-time index only through `&s + offset`. The field-store-of-call bug
     applies (probe r7).
   - **Done by the compiler** (an anonymous struct interned per `T[N]`, as tuples are, `parse/types/tuple.cyr:127`), it
     would get most rules free, at three costs:
     - N is capped at 256 (the field cap);
     - each distinct `T[N]` takes N of the 8192 field-pool entries;
     - `STRUCTSZ` walks N entries per call.

     The sentinel is O(1).
4. **Tuple fields (bijli and pravash, 9 structs).**
   - **Gains:** inline and copyable.
   - **Costs:** elements are i64, f64 or bool only (no `f32`). There is no run-time index (`t.0` is constant), hence
     the retype helpers. A 4×4 matrix is a 16-element tuple.

## Open questions

1. **`&s.f`.** Is it the one exception to D3 (b)? Or does D3 (b) stay whole and the address get another spelling, such
   as a slice-like `.ptr` read? Without either, a run-time pointer into the array goes back to `&s + offset`.
2. **N = 0.** Refuse it (proposed), or allow it as Rust does? A zero-size field puts `&s.f` at the next field.
3. **A fill spelling, and the named form.** mastishk's default `clearance_multiplier: [1.0; N]` is twelve `1.0`s in a
   positional literal. Could a spelling like `mult: { 1.0; 12 }` exist, or could the named form take `f: { .. }`?
4. **`s.f[i].x` and `T[N][M]`.** soorat's `face_matrices: [[f32; 16]; 6]` wants both.
5. **Derive with a named-const N** (mastishk's `N_TRANSMITTERS`). The preprocessor computes offsets as numbers. Should
   it emit symbolic offsets (`8 + 4 * N_TRANSMITTERS`, checked by the `#assert` backstop), or accept a literal N only?
6. **`T[N]` by value.** Should `T[N]` be a parameter, return or local copy type, beyond field-to-field copies? This
   proposal leaves it out of scope.

## Another user: sharira (2026-12-02, cyrius 6.7.18): glam's matrices and the soorat bridge

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L9) has two array shapes:
- **glam's matrices.** `Mat4` is 16 f32, column-major; `Mat3` is 9. sharira's vector layer (`src/vecmath.cyr`, M1b)
  declares `SharMat4` as four `SharVec4` columns, as soorat's `SrM4` does. Most of FK's time is the `Mat4` product
  (111 ns of a bone's ~170, probe P9), written out as 64 named-field multiplications;
- **the soorat bridge.** Five `[f32; 3]` fields in its visualization records (`BoneSegment.start` / `.end`,
  `JointViz.position`, `MuscleViz.origin` / `.insertion`), each three named fields in the port. serde writes each as a
  3-element JSON array, and `Mat4` as a flat 16-element one, so the JSON writers flatten the named fields again (port
  plan D6).

Both stand-ins sit in the proposal's table, but sharira adds two observations:
- **The nested-struct stand-in still hits the open field-store bug, with f32 fields.** sharira's probe P0
  (`sharira/scripts/probes/p0_lang.cyr`) stores `l.u = p0_half(l.v)` for a 12-byte struct of three f32: `l.u.x` comes
  back 4.0, the argument, instead of 2.0. That is a third size after impetus's 24 bytes and the 16 of mastishk's
  probe (`mastishk/scripts/probes/p2_layout.cyr`); sharira's section of
  `issues/archived/2026-11-09-field-store-of-struct-call-copies-a-field-argument.md` has the details.
- **On open question 1: a nested struct field needs an address too.** sharira's bones hold their rotation as a
  nested `SharQuat`, reached only through generated `: *T` helpers, because the refusal's `&x + offset` is wrong for a
  `*T` (`issues/archived/2026-12-02-field-offset-advice-is-wrong-for-a-typed-pointer.md`, filed with this section). If `&s.f`
  becomes the exception for array fields, the same exception for nested struct fields would cover both; if the
  address gets another spelling, `offsetof(T, f)` would serve both.

**Ask.** The proposal's stage 1 at element type f32 (4-byte stride, packed), which sharira would use as `f32[16]` and
`f32[3]`. It needs neither `T[N][M]` nor `s.f[i].x`.
