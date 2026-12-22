# A type parameter spelled like a builtin type (`fn g<i32>`) is not hidden from the names it shadows: a struct bound to it crashes in silence, and `_inl_body`'s `_tp_clear` cannot be removed — RESOLVED

> ✅ **RESOLVED in v6.8.0** (lane tparam, wave 2; TP-1, commit `e52fc93a8`, with the review fixes `4770ad620`, `55bf4b31b` and `780a0c1a6`, and TP-2, `25fdfedcd`, which lands refactor 3; TP-3, `f6e0607b4`, was met in passing. Decision: hidden, not refused — the coordinator's agent default a14 (2026-12-20), not the user's decision this file asked for; a28 (agent default, 2026-12-20) keeps `Str` out of the set and names the one shape that stops compiling. Reproduction 1, verbatim, exits 33 (139 on 6.7.24) on x86_64, aarch64 (qemu and pi), cx and PE (wine and cass); reproduction 2, verbatim, gives 4 with `_tp_clear` removed from `_inl_body` (2 with neither the clear nor the hiding). Every builtin spelling — `_tn_resolve`'s vocabulary, 28 names, derived from `_crt_name` and `_tn_scalar` — is hidden in the signature, a local, `sizeof`, a field, a pointer, the return type, an `#inline` generic and a generic struct's field, and a replayed `#inline` body keeps the builtin. Each value is the `<T>` spelling's, so a scalar bound wider than the spelling now keeps its width (`fn g<u8>(x: u8)` at `g<i64>(300)` is 300, not 44). Stops compiling (a28): `fn ig<i64>(x: i64): i64 { .. return y.c; }` at `ig(p)` with a struct bound, refused as its `<T>` spelling is (it crashed, 139, on 6.7.24). crossos/inline_body_names.tcyr's four builtin-spelling rows stay green; the corpus differential (1,794 sources, x86_64 and the aarch64 cross) names no file. Rows: tests/gates/frontend/tparam_builtin_spelling_hidden.sh (147 rows, 100 red on 6.7.24, R1 / R2 the reproductions verbatim, 6 mutants), tests/tcyr/crossos/tparam_builtin_spelling.tcyr (377), crossos/inline_body_names.tcyr, derive_accessors_inlined.sh's mutant `callers_types_seen`. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-20 on the base lane's head (l680-base) and with 6.7.24's compiler, x86_64.
**Placement:** 6.8.0 — found by the 6.8.0 base review; every find stays in this release, resolved by lane tparam, unit U1 (agent default a14) — never 7.x.
**Discovered:** 2026-12-20, by the 6.8.0 base lane (unit A3, refactor 3 of
issues/archived/2026-12-19-three-refactors-that-change-the-compilers-bytes.md) and its review. Older than the lane: 6.7.24
behaves the same.
**Severity:** High (a silent crash, rc 139, in a program that compiles with no message; and a silent wrong value the
day `_tp_clear` goes).
**Needs the user's decision:** what `fn g<i32>(..)` means — a type parameter spelled like a builtin type is either
hidden (renamed like 6.7.23's a16 does for a struct / union / enum name) or refused by name. Either answer changes what
a program that compiles today computes or whether it compiles. Refactor 3's acceptance line ("`_tp_clear` in
`_inl_body` removed") waits on it.

## Reproduction 1 — a struct bound to a builtin-spelled type parameter crashes

```cyrius
struct P3 { a: i64; b: i64; c: i64; }
fn g<i32>(x: i32): i64 { var y: i32 = x; return y.c; }
fn main(): i64 { var p: P3 = P3 { 1, 2, 33 }; return g(p); }
var r = main(); syscall(60, r);
```

`cat r1.cyr | build/cycc > r1`: rc 0, nothing on stderr; `./r1` exits 139 (SIGSEGV). The same program with the type
parameter spelled `<T>` (`x: T`, `var y: T`) exits 33. 6.7.24's compiler gives the same two results. The body reads
`i32` as the type parameter, the signature as the builtin (the IG-2 shape of 6.7.23, for a builtin name).

## Reproduction 2 — why refactor 3 is blocked

```cyrius
#inline
fn sz(x): i64 { return x + sizeof(i32); }
fn g<i32>(x: i32): i64 { var i = 0; while (i < 1) { i = i + 1; } return sz(0); }
fn main(): i64 { var h: i16 = 1; return g<i16>(h); }
var r = main(); syscall(60, r);
```

The lane's compiler and 6.7.24's: rc 0, exit 4. A compiler built from the same tree without `_tp_clear(S);`
(src/frontend/parse/fn/inline.cyr:934, `_inl_body`): rc 0, no diagnostic, exit 2 — the replayed body's `sizeof(i32)`
reads the caller's binding (`i16`). Measured by A3 for each builtin spelling, with / without the clear: i32 4 / 2,
u8 1 / 2, f64 8 / 2, cstring 8 / 2, Result 8 / 2, Option 8 / 2.

## Cause

`_tpn_fold` (src/frontend/parse/types/type.cyr:250) gives a type parameter a spelling of its own only when the program
declares a struct, union or enum of that name (`_tpn_types` collects token types 40, 101, 60). A builtin spelling
(`i32`, `u8`, `f64`, `cstring`, `Result`, `Option`) keeps its own, and `_tp_resolve` (src/common/util.cyr:1750) has no
c0 guard, so every consumer of the `_tp_*` words (`_tn_sizeof`, slices, receive, ptr_ann) sees it by spelling. A
replayed #inline body is kept from it only by `_inl_body`'s `_tp_clear`. The corpus cannot see it: 1,783 sources
identical with and without the clear (x86_64 and aarch64); 4 reach a visible binding, none resolves through it.

## Acceptance

With the user's answer: reproduction 1 either exits 33 (hidden) or is refused by name; reproduction 2 gives 4 with
`_tp_clear` removed from `_inl_body` (refactor 3 then lands, fixpoint + seed-derive); the same for every builtin
spelling (i32, u8, f64, cstring, Result, Option, and the rest of the builtin type set) as a type parameter, in a
signature, a local, `sizeof`, a field access and an #inline replay; rows on x86_64, aarch64, cx and PE
(crossos/inline_body_names.tcyr's four builtin-spelling rows stay green); the corpus differential names every file
that changes.
