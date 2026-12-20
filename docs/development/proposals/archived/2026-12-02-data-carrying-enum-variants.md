# Data-carrying enum variants stored inline: `enum E: union`, a tag and a payload with no allocation, matched by pointer

**Filed:** 2026-12-02 from mastishk (Rust 1.3.0 → Cyrius 2.0.0 port), cyrius 6.7.18.
**Status:** 🟡 **PROPOSED**. A language expansion with measured consumer workarounds. Nothing is blocked.
**Placement:** 6.7.23 — stages 1 and 2 (enum lane, wave 2, unit E3; placed at the 6.7.23 open, 2026-12-19) — never 7.x. Stage 1 is frontend-only; stage 2 is ask 2 of the
open derive issue, in the same release. Stage 3's items stay later, each on its own, unless an open question below
brings one in.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D14 — Refuse it where it misleads, keep the form that works.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D17 — The value itself.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D18 — A warning; an error under --strict.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D19 — No, one payload type per variant.
**Decision (user, 2026-12-18):** included in 6.7.23 ("Yes, include it"). The open questions below are asked in 6.7.23's
one decision round.
**Severity:** Quality of life and representation, with one latent-correctness edge. Fourteen repos hand-roll the
shape. Separately, a payload pattern in a `match` today compiles as a constructor call. That call never matches a
boxed enum, and on a `: stack` enum it matches but binds nothing (below).
**Affects:**
- **compiler frontend:** `parse/types/enum.cyr`, `parse/switch.cyr`, and in stage 2 `lex/pp/derive.cyr`. There's no IR
  or backend change: the layout is a struct and a union the compiler already lays out on every target;
- **docs:** the guide's *Sum Types & Tagged Unions* and *Match*, and vidya's `tagged_unions_v58x`,
  `exhaustive_match_v58x` and `unions`;
- **consumers:** the 14 repos in the table below.

**Builds on:** the payload-variant syntax (v5.8.21); `: stack`, the opt-in precedent for a non-boxed form (v6.5.55);
`union` (`PARSE_UNION_DEF`); the match coverage check (v5.8.22, v5.8.25); and the payload binding vidya records as "a
future slot" (`vidya/content/cyrius/language/features.cyml:2188`).

**Related:**
- `issues/archived/2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md`, ask 2: "derive support for a tagged
  union";
- `issues/archived/2026-11-13-derive-debug-and-shortest-float-digits.md`: "a data-carrying variant can wait for the tagged
  shapes".

No proposal, archived proposal or roadmap entry designs inline payloads or payload binding.

## Summary

Every probe below ran on cyrius 6.7.18 (x86_64) on 2026-12-02. They show what already exists:

| Form | Storage | Payload | Gap for a port |
|---|---|---|---|
| `enum E { V(a, b); }` (boxed) | a bump-allocator box: tag at +0, one word per field from +8. `sizeof(E)` is 8, the pointer | untyped words. `V(x: f64)` is *expected identifier, got ':'*; a struct argument is passed as its first word | it allocates, and only `alloc_reset()` reclaims. Its fields are untyped, read by `load64(b + 8)` |
| `enum E: stack { V(x); }` | a register pair (tag, payload) | 0 or 1 word. 2+ is *stack enum variant takes 0 or 1 fields* | it's one word, and it must be bound as a pair: never a field, an element or a slot |
| `struct N { kind; p: U; }` with `union U { a: A; b: B; }` | inline, `8 + max` bytes | typed | nothing ties `kind` to the member, there's no binding, and the derive refuses it (below) |
| `match` | compares integers, and warns on missing variants | none: `V(x) =>` is an expression | no payload binding |

This proposal adds one declaration form, which is stage 1:

```cyrius
enum MskSpikingNeuron: union {
    Izhikevich(MskIzhikevichNeuron) = 0;
    Lif(MskLifNeuron) = 1;
}
#assert sizeof(MskSpikingNeuron) == 72, "tag + max(48, 64)";

fn msk_spiking_neuron_tick(s: *MskSpikingNeuron, input: f64, dt_ms: f64): i64 {
    match s {
        Izhikevich(n) => { return msk_izhikevich_tick(n, input, dt_ms); }   # n: *MskIzhikevichNeuron, into *s
        Lif(n)        => { return msk_lif_tick(n, input, dt_ms); }
    }
    return 0;
}

var s: MskSpikingNeuron = Lif(lif);   # no allocation: tag 1 at +0, lif's 64 bytes at +8
```

## Motivation

### The trigger

Rust's `SpikingNeuron` (`mastishk/src/spiking.rs:251`) is `Izhikevich(IzhikevichNeuron) | Lif(LifNeuron)`, with
serde. The port plan (§8.3) stands it in as `MskSpikingNeuron { kind; izh: MskIzhikevichNeuron; lif: MskLifNeuron; }`,
which is 120 bytes per neuron. As a tag plus a union it is 72. The plan also writes serde's `{"Izhikevich":{…}}` by
hand. The private `Absorption` (`pharmacology.rs:354`, four struct variants) and `MastishkError` are the crate's other
two data-carrying enums.

### The shape across `~/Repos`

The scan covered:
- **Rust:** the 25 `rust-old/src` trees and mastishk's `src/`, tests excluded. They hold **90 data-carrying enums**.
  21 are error enums, which ports map to codes (`bijli/docs/development/bijli-port-plan.md:291` states the rule), and
  4 are clap command enums. That leaves 65 domain enums, 40 with serde derives.
- **Cyrius:** the ports' non-vendored `.cyr` files (no `lib/`, `build/`, `dist/`, `rust-old/`, `target/` or
  archives). I looked for a struct with a `kind`/`tag` field beside struct-typed fields or a comment naming the shape,
  and searched each port for every data-carrying Rust enum's name.

Each site below was read, not just matched. It is the set the scan found, not a census.

| Repo | Site | Rust enum → Cyrius shape | Hand-written tagged JSON |
|---|---|---|---|
| pravash | `src/sph_kernels.cyr:278`, `src/coupling.cyr:32`, `src/mpm.cyr:28` | `NonNewtonianViscosity`, `BodyShape`, `ConstitutiveModel` → kind + every variant's fields, flat (ADR 0002 rows 15, 23, 25) | `src/json.cyr:1042`, `:1138` |
| impetus | `src/particle.cyr:18`, `src/types.cyr:76`, `:282`, `:452` | `ForceField`, `ColliderShape` (7 variants, 15 fields), `JointType` (8), `CollisionEvent` → kind + flat fields | `src/json.cyr:813`, `:1015`, `:1285`, `:1648`; helper `:278` |
| impetus | `src/b3_joints.cyr:36` | private `JointRows` (4) inlined into a 36-field `ImJointConstraint` | — |
| ushma | `src/numerical.cyr:28` | `BoundaryCondition` (`Fixed(f64)`, `Insulated`, `Convective{…}`) → kind + flat | `src/numerical.cyr:1351` |
| dhvani | `src/capture.cyr:209`, `src/midi.cyr:98` | `CaptureEvent`, `MidiEvent` (7) → kind + a "fat struct" | — |
| dhvani | `src/biquad.cyr:3`, `src/automation.cyr:3`, `src/midi_routing.cyr:7` | `FilterType`, `CurveType`, `VelocityCurve` → the payload moved to a separate argument | — |
| selah | `src/core.cyr:585`, `:693`, `:868` | `RedactionTarget`, `CaptureSource`, `CaptureRegion` → kind + flat | — |
| stiva | `src/intents.cyr:78`, `src/build.cyr:69`, `src/encrypted.cyr:96`, `src/health.cyr:22` | `Intent` (6), `BuildStep` (6), `KeySource`, `RestartPolicy` → kind + flat, or the payload kept beside the kind | `Intent` (comment at `:73`) |
| agnosai | `src/core/task.cyr:92` | `ProcessMode` → a 24-byte heap layout with offset constants | `task.cyr:21` |
| agnova | `src/types.cyr:168` | `SystemOp` → `tagged_new(tag, &payload)` with one payload struct per variant (`:189`…) | — |
| ranga | `src/icc.cyr:14` | `ToneCurve` (`Gamma(f64)`, `Table(Vec)`) → a 32-byte record by offsets | `src/serde.cyr:1144` |
| garjan | `src/modal.cyr:255` | `ExcitationType` → its payload moved onto `Exciter` | — |
| t-ron | `src/safety.cyr:91`, `:150` | `SafetyRuleType` (8) → an 88-byte heap record | — |
| szal, shabda | `src/condition.cyr:263`, `src/ssml.cyr:38` | `Expr` (recursive, 11), `SsmlNode` → heap blobs, tag at +0. **Recursive: these stay boxed** | — |
| pramana | `src/json.cyr:739`, `:914` | generic externally tagged newtype helpers (`PramanaError`) | yes |

That is 29 sites in 14 repos, before mastishk. Seven repos write externally tagged JSON by hand.

**Not one site uses `union`.** There are 0 `union` declarations in the stdlib, the compiler's `src/`, or any `.cyr`
under `~/Repos` outside cyrius's own tests. Its edges, probed:
- `#derive(Serialize)` on a struct with a union field fails: *field offsets disagree with the struct layout*. On the
  union itself it's *#derive(...) applies to a struct or an enum*.
- A positional literal of such a struct takes **every member's leaves**, written over each other:
  `Neuron { 0, 1.0, 2.0 }` is *missing struct field in initializer*, and `{ 0, 1.0, 2.0, 0.5, 10.0, 1.0 }` compiles.
- `&n.p.lif` is *the address of a field is not taken*, so passing the payload to `fn lif_tick(l: *Lif)` is
  `lif_tick(&n + 8)`, an offset written by hand.

**Sizes, measured with `sizeof`:**

| Type | Hand-rolled | As tag + union |
|---|---:|---:|
| `MskSpikingNeuron` | 120 | 72 |
| impetus `ImColliderShape` | 184 | 56 |
| pravash `PvConstitutiveLaw` | 48 | 32 |

The small ones barely move. For them the case is the constructors, the dispatch and the codecs, not the bytes.

**The latent edge.** vidya records payload destructuring as not shipped, but the spelling compiles:
- `match load64(b) { Rect(w, h) => {…} _ => {…} }`, with `w` and `h` in scope, **calls `Rect(w, h)`**. It
  allocates a box per test and compares the tag with the pointer, so the arm never matches: the probe took `_` (9) for
  a `Rect`.
- On a `: stack` enum, `Pt(x) =>` compares the constructor's tag, so it matches, but `x` keeps its own value. The probe
  printed 0 for a payload of 7.

No consumer writes a variant pattern today: the only `Ident(…) =>` arm outside the TS front end is
`tests/tcyr/crossos/hidden_temp_reentrancy.tcyr:48`, a call to a plain fn.

## Proposed semantics — hard rules

### Stage 1 (minimal)

1. **Declaration.** `enum E: union { V(T); W(); … }`. `union` is token 101, already reserved, so like `stack` it needs
   no lexer change and collides with no identifier. Today `enum E: union` is *expected stack, got union*, so no program
   changes meaning.
2. **Payload.** Each payload variant names **exactly one type** `T`: any type a struct field takes, i.e. a scalar, a
   struct or union declared above, `*T`, a tuple or `Vec<T>`. A Rust struct variant is ported as a newtype over a
   payload struct (`Bateman(AbsBateman)`): serde's JSON for the two is the same.
3. **Variants without a payload.** A payload-less variant is written `W()`; a bare member is refused (*declare it
   `W()`*). `= N` explicit values work as in any enum, and every variant is also the enum's integer constant.
4. **Storage.** The value is a struct: `tag` (i64) at offset 0, then a union of the payload types at offset 8. It is
   packed as structs are, and the 8-byte tag keeps the payload 8-aligned. **Nothing allocates.**
5. **`sizeof(E)`** is `8 + max(sizeof(T))`. `E[N]`, `*E`, a struct field `e: E` and `alloc(sizeof(E))` follow it. A
   `: union` enum with no payload variant is refused: it is a plain enum.
6. **Construction.** `V(x)` is a generated `fn V(p: T): E`. It writes the tag, copies `x` to +8 and **zeroes the
   payload bytes past `sizeof(T)`**, so every byte of the value is defined for copies, hashing and I/O. `W()` writes the
   tag and zeroes the payload. The result is a struct value: it is bound, stored, passed and returned as any struct is.
7. **The tag.** `e.tag` reads it, on a place or through a `*E`; it is the only named field. Writing it is refused
   (*assign a constructed value*). The layout is a contract for FFI and serialisation: `load64(&e)` is the tag and
   `&e + 8` the payload, which is C's `struct { int64_t tag; union {…} u; }`.
8. **`match`.** The subject is a place of type `E` (a local, global, parameter, field chain, element or `*p`) or a
   `*E`. The arms:
   - `V(x) =>` tests the tag and binds `x` as a `*T` to the subject's payload, scoped to the arm. A write through `x`
     writes the subject, like Rust's `&mut` binding. A struct `T` gets dot syntax and methods. A scalar is read as
     `x[0]`, since `*x` through a `*f64` is the untyped word (the guide, *Pointers*).
   - `V =>` and `W() =>` test the tag only. `_ =>` works as today.
   - Exhaustiveness is the existing check: the variants are the enum's members, so a missing one warns, and a
     duplicate arm warns.
   - A `V(..)` pattern on a variant with no payload, or with zero or 2+ names, is refused.
9. **Binding lifetime.** The binding is a pointer into the subject. Cyrius has no borrow checker: reassigning the
   subject inside the arm leaves `x` pointing at the new variant's bytes. That is the hazard of any union, and it gets
   documented, not checked.
10. **Copy semantics.** A copy is a struct copy of all `sizeof(E)` bytes. There is no deep copy and no drop: a handle in
    the payload (`Vec`, `Str`, `*T`) is a shared word, as in a struct.
11. **Refused, each by name:**
    - a `dyn` payload, or type parameters (`enum E<T>: union`), both as for a union;
    - `V(A, B)`;
    - a payload type declared below the enum, or `E` inside itself by value (use `*E`);
    - a struct literal `E { … }`;
    - a store to `.tag`;
    - an `E` value where one word is expected (an untyped parameter, `i64`, `load64(e)`), naming `.tag` or `&e`;
    - `match` on a temporary;
    - `?` on an `E` value.
12. **Boxed and `: stack` enums.** An arm spelled `V(..)`, where `V` is one of the subject enum's payload or nullary
    variants, **is refused**, naming `V =>` (and `match load64(b)` for a box). That closes the silent call above, and
    0 sites are affected.

### Stage 2: derives (the open issues)

- **`#derive(Serialize)` / `(Deserialize)`** on a `: union` enum generate serde's externally tagged form:
  - `{"V":<T's JSON>}` for a payload variant;
  - `"W"` for a variant without one (and `{"W":null}` read);
  - `T` is a derived struct or a scalar the struct derive takes.

  `Bateman(AbsBateman)` writes `{"Bateman":{"ka":…}}`, which is byte-identical to serde's struct variant.
- **`#derive(Debug)`**, when that issue lands, writes `Izhikevich(IzhikevichNeuron { … })`.

### Stage 3: larger, each on its own

- inline field lists `V(a: f64, b: f64)`, with a generated record (exact Debug for struct variants);
- matching a temporary;
- generics, monomorphised as `struct Box<T>` is;
- a checked direct accessor `e.V` under `--bounds`;
- a non-exhaustive `: union` match as an error;
- qualified construction `E.V(x)` (today *expected ';', got '('*).

## Implementation sketch

Stage 1 desugars to machinery that exists, so sizes, copies, parameters, returns, fields, arrays and every target come
free.

- **Declaration**, `src/frontend/parse/types/enum.cyr`:
  - `PARSE_ENUM_DEF` is at `:95`, and its `: stack` reader at `:122–128` gains token 101.
  - The payload list (`:167–182`) reads identifiers only. For `: union` it reads one type with `PARSE_UNION_DEF`'s
    field-type reader (`types/struct_def.cyr:889–915`: `_add_ptr_field`, `_field_scalar_width`, `_sfield_named`).
  - The arity refusal sits beside the stack one at `:201–203`.
- **Layout.** In pass 1, register:
  - a union `E$u`, unspellable like the `Box$ty` instances, with the union flag as `struct_def.cyr:877` sets it and one
    member per payload variant;
  - a struct `E { tag; u: E$u; }` under the enum's own name.

  `STRUCTSZ` (`types/struct.cyr:269`, max for a union) and `FIELDOFF` (`:318`) then answer for them. `_tn_resolve`
  (`types/type.cyr:114`) tries a struct or union before an enum, so `E` resolves to the struct wherever a type is read.
- **Constructors.** The pass-2 branch emits the stack body at `enum.cyr:273–289` and the boxed body at `:290–320`. A
  third body writes the tag, copies `sizeof(T)` bytes and zeroes the tail. Pass-1 registration (`:324–377`: the
  constant, `SVENUMID`, `REGFN`) is unchanged, plus the ctor's struct return type.
- **`match`**, `src/frontend/parse/switch.cyr`:
  - `PARSE_MATCH` (`:430`) evaluates the subject with `PCMPE` (`:437`) into a hidden temp (`:441–442`). For a
    `: union` subject it stores the subject's **address** instead.
  - The arm peek (`:525–557`: `FINDVAR` and `GVENUMID`) already identifies the variant. On `V(`, it consumes the
    pattern and tests the tag at +0 with `_match_arm_test` (`:185`, `:559`). Inside the arm's `SCOPE_PUSH` (`:567`) it
    declares `x: *T` = temp + 8, so the typed-pointer paths (`types/ptr.cyr`, `types/ptr_ann.cyr`) give dot syntax,
    methods and `x[0]`.
  - The coverage check (`:525–557`, verdict `:586`) is untouched. Rule 12 is the same peek on a boxed or stack enum.
- **`.tag` read-only:** `PARSE_FIELD_STORE` (`parse/decl/field.cyr:2317`) refuses a store to an `E`'s `tag`. The
  compound and dereference stores (`parse/assign.cyr`, `parse/deref_store.cyr`) do the same.
- **Stage 2:** `lex/pp/derive.cyr:670–677` refuses payload variants today. The enum walk in `PP_PARSE_STRUCT_DEF`
  (`:780`) generates the tagged codec over each variant's `T_to_json` / `T_from_json` instead.

## Tests

- **Layout:**
  - `#assert sizeof(E) == 8 + max`;
  - after `e = Lif(l)`, `load64(&e) == Lif`, and `load64(&e + 8)` is `l`'s first word;
  - after a smaller variant, the payload tail is zero.
- **Construction:** every variant and `W()`; explicit `= N` values honoured.
- **Placement:** a local; a global in both zones; a struct field; `E[4]`; a `*E` parameter; an `alloc(sizeof(E))`
  handle; a by-value parameter (the callee's copy is independent); a by-value return over 16 bytes; `var b = a;`
  (independent), `h.e = a;` and `*p = a;`.
- **`match`:** each arm binds the right pointer, and a write through it updates the subject. Also a `*E` subject, a
  field-chain subject, bare-tag arms, `_ =>`, `break` in an arm, nested matches, and the coverage and duplicate
  warnings, unchanged.
- **Refusals:** each rule-11 case is one error at its token. The two silent probes, `Rect(w, h) =>` on a box and
  `Pt(x) =>` on a stack enum, are now errors.
- **Targets:** the suite under `cyrius test --aarch64`, a Windows PE build, and `--bounds`, with the same results.
- **Byte identity:** a program with no `: union` compiles byte-identical (the self-host check).
- **Stage 2:**
  - mastishk's and pravash's tagged JSON rows (serde_json's documents, decoded to the same bits and round-tripped)
    pass unchanged when the hand codecs are deleted;
  - the open issue's `{"NeoHookean":{…}}` and `"Fluid"` forms.

## Interactions

- **Derive JSON.** Stage 2 is ask 2 of `issues/2026-11-11-derive-json-…`, and ushma's addendum there binds too: the
  derive writes the variant's Cyrius name, and enum members are global, so ports prefix them (`US_PHASE_SOLID`).
  Serde-named variants need its `strip_prefix` or a per-variant rename, or they collide across libraries (impetus
  `Fixed` against ushma `Fixed`). stiva's internally tagged `BuildStep` (`#[serde(tag = "type")]`) is a later
  attribute.
- **Debug.** `issues/2026-11-13-derive-debug-…` defers data-carrying variants to "the tagged shapes", which this
  supplies. The newtype form matches Rust; struct variants match exactly only with stage 3's field lists.
- **`Result` and `Option`.** Both stay `: stack`, one word, allocating nothing; this changes neither. A `: union`
  value is too wide to be a `Result` payload, so a fn returning one keeps the out-pointer and a `Result` code
  (mastishk's plan §8.3), and `?` does not apply. A per-type option (`enum OptF64: union { NoF64(); SomeF64(f64); }`,
  16 bytes) can replace the "value + presence byte" stand-ins.
- **Generics.** Type parameters on boxed and `: stack` enums are read but not bound (the guide), and a union takes none
  (6.7.17, D5). Stage 1 refuses them, and stage 3 can monomorphise as generic structs do.
- **`--bounds`.** Stage 1 has no unchecked payload path: the payload is reachable only through a binding made after
  the tag test, and `load64(&e + 8)` stays raw, as raw memory always is. Stage 3's direct accessor is where a check
  would trap.
- **`dyn`.** A payload may not be a `dyn` (as for a union and a derived struct). A `: union` enum is the closed-set,
  inline, static-dispatch counterpart to `dyn`'s open set.
- **Cost.** Construction copies the payload twice (the parameter's copy and the return), and a copy moves all
  `sizeof(E)` bytes. Both ride `memcpy`, whose byte loop is
  `issues/archived/2026-11-02-memcpy-memset-byte-loops-dominate-frame-copies.md`.

## Alternatives considered

1. **The kind-plus-fields convention (the status quo).** It works, and 14 repos run on it. It also brings:
   - the size of every variant at once (120 bytes against 72; 184 against 56);
   - a constructor per variant that zeroes every other field by hand (pravash `mpm.cyr:39–76`);
   - nothing stopping a read of another variant's field;
   - a hand codec per enum.
2. **`union` with a manual tag.** It works today (probe: `n.p.lif.v` reads and writes, copies are whole, the kind
   enum's `match` warns on coverage). Nobody uses it, because of the three edges above: it can't be derived, its
   literal overlaps, and there is no typed pointer to the member. It also leaves the tag uncoupled.
3. **Trait objects (`dyn`).** A dyn is two words pointing at storage owned elsewhere. It can't be an array or union
   element or sit in a derived struct, and serde's tagged JSON has nothing to hang on. It is right for open sets and
   wrong for closed, serialised data.
4. **Boxing** (a plain payload enum, or `tagged_new` with a payload struct per variant, as agnova does). It allocates
   from the bump allocator, its fields are untyped words, and it is matched by `load64`. It stays the right form for
   recursive types (szal's `Expr`).
5. **Widening `: stack`.** The pair is registers. Widening it can't make it storable, which is the axis ports need.
6. **Inferring the inline form from typed payloads, with no `: union`.** The boxed layout is the documented
   representation (about 300 sites read +8). The opt-in marker keeps it untouched, as `: stack` did, and makes the form
   searchable.

## Open questions

1. **Spelling.** `: union` and `e.tag`, or another word and `tag_of(e)`?
2. **Tag width.** i64 keeps the payload 8-aligned and matches `int64_t`. Is a `u32` or `u8` tag wanted for C enums?
3. **Zeroing the payload tail.** It costs one `memset` per construction and makes every byte defined. Leave it
   undefined, as C does?
4. **Non-exhaustive matches.** Should a non-exhaustive `: union` match be an error from day one? It's new syntax, so
   there's no compatibility burden.
5. **Temporaries.** Should stage 1 match a call result through a hidden temporary instead of refusing it?
6. **Struct variants.** A payload struct per variant costs mastishk's `Absorption` four extra structs and gives Debug
   the newtype text. Should stage 1 take stage 3's inline field lists directly instead?

## Another user: sharira (2026-12-02, cyrius 6.7.18): an error enum whose every variant carries a message

sharira (Rust 1.2.0 → Cyrius 2.0.0, physiology; ledger L10) has one data-carrying enum, its error type:

```rust
#[derive(Debug, Clone, PartialEq, Eq, Error)]
#[non_exhaustive]
pub enum ShariraError {
    #[error("invalid skeleton: {0}")]   InvalidSkeleton(String),
    #[error("invalid joint: {0}")]      InvalidJoint(String),
    #[error("invalid gait: {0}")]       InvalidGait(String),
    #[error("bone not found: {0}")]     BoneNotFound(String),
    #[error("computation error: {0}")]  ComputationError(String),
    #[error("IK error: {0}")]           IKError(String),
}
```

All six variants are public API. The library constructs two of them, `InvalidSkeleton` (skeleton validation names
the first violation it finds) and `BoneNotFound`. A Rust caller can match on the variant and read the message.

**Meanwhile** (port plan D7; ADR 002 row 3). An error is an append-only `SHAR_ERR_*` code in a value-form `Result`,
and the message goes into a level-gated sakshi event. The code is compared exactly against 1.2.0's variant, and the
text is not compared. What a Rust caller loses is the message in the value: with logging off, "which bone?" has no
answer.

**What sharira would use.** Stage 1, with one `Str` payload per variant: the tag and the payload inline, matched by
pointer, with no allocation beyond the message itself. A `Debug` derive with Rust's shape (`InvalidSkeleton("…")`),
from stage 2, would also replace a hand-written writer. sharira's error enum would then carry its message, as 1.2.0's
does, and the codes stay the tags.
