# `#derive(Serialize)` has no writer-only form — a library's public struct exports zero-filling decoders it may not want — open

**Status:** 🟡 **OPEN** — a stdlib / language ask carried out of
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
