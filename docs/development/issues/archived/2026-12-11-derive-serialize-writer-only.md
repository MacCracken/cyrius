# `#derive(Serialize)` has no writer-only form — a library's public struct exports zero-filling decoders it may not want — RESOLVED

> ✅ **RESOLVED in v6.7.23** (lane derive, wave 2; commit `e4c1baacd`, DV-2, on the one reader of the `#derive(..)` line, `f140988c4`, DV-1. The ask is in, under the filing's own spelling (the user's D28, 2026-12-19): `#derive(Serialize, writer)` generates `T_to_json` and `T_to_json_a`, for an enum `E_to_json` and `E_to_json_a`, with the writers' helpers and no reader. A `private` library's `public struct` exports no `T_from_json_str` / `T_from_json`, and the library defines its own under those names with no duplicate-fn warning. Plain `#derive(Serialize)` still gives both directions. Agent defaults, not the user's: a struct that derives a reader and holds a writer-only type is refused by name, as is `writer` beside `#derive(Deserialize)`; stacked with a plain `#derive(Serialize)` it is the writer alone. Rows: tests/gates/frontend/derive_writer_only.sh (37, with 23 mutants), tests/tcyr/crossos/derive_options.tcyr (the written bytes equal a full derive's), the `dv_wo`, `dv_wa`, `dv_we`, `dv_wp` and `dv_wh` rows of tests/gates/toolchain/api_surface_derive_matches_emitter.sh, B22 and B23 of tests/gates/toolchain/embed_registered_names.sh, and cx R57. The guide's Derive Serialize section names the option. CHANGELOG [6.7.23])

**Status:** ✅ **RESOLVED in v6.7.23** (see the banner). Was: 🟡 **OPEN** — a stdlib / language ask carried out of
issues/archived/2026-11-12-derive-serialize-in-a-second-private-file-fails-to-compile.md ("A related note") when 6.7.19
closed that issue's defect; nothing shipped for it.
**Placement:** 6.7.23 — the derives (derive lane, wave 2, unit V1; placed at the 6.7.23 open, 2026-12-19) — never 7.x. A feature ask: what
the attribute is spelled and does is the user's call.
**Decision (user, 2026-12-19, at the 6.7.23 open):** D28 — `#derive(Serialize, writer)`.
**Discovered:** 2026-11-12, with the 2026-11-12 filing.
**Severity:** Low (an API-shape ask; no wrong result).

## The ask

In a `private` library file the derive of a `public struct` exports its decoders, `T_from_json_str` and `T_from_json`,
as the library's API. They zero-fill a document's missing or ill-typed fields instead of refusing it, and allocate on
the bump heap per call. A library that wants refusing readers has to name its own differently and leave those in its
API. An attribute to derive the writer alone (the filing's spelling: `#derive(Serialize, writer)`) would let a library
keep its own readers under the natural names.

## Acceptance

The user picks the spelling; a struct derived with it emits `T_to_json` (and its helpers) and no `T_from_json*`;
rows in the derive gates; the guide's `#derive` section names it.
