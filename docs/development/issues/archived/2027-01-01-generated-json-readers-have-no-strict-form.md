# The JSON readers that `#derive` generates have no strict form — a field that is missing reads as 0 — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.9** (commit 9460778fb; the user, 2027-01-01, Q3): `#derive(Deserialize, strict)`, or the same word on `Serialize`. Each document of the table is refused. A strict type
holds strict types alone, and `null` is read for a `Str` and a `cstring` alone. The "good to have" is there too: `T_from_json_why(text, &w)` with `lib/json_why.cyr` says which field it was, why, and at
which byte. A strict type has no `T_from_json(pairs)`. Without the word every program keeps its bytes. With `strict` in the program below it exits 0. tests/tcyr/crossos/derive_strict.tcyr (160 rows),
tests/gates/frontend/derive_strict_refused.sh. CHANGELOG [6.8.9].
Was: 🟡 **OPEN** — a feature request. Run on 2027-01-01 with cyrius 6.8.8 on x86_64: the repro exits 1.
**Placement:** 6.8.9 (the user, 2027-01-01, in its question round).
**Discovered:** 2027-01-01 during joshua's Rust → Cyrius port (probe P5); kiran met it on 2026-12-30 (its ADR 011 and 022)
**Severity:** Low. The guide says all of it ("What the decoders do with a document").
**Affects:** cycc 6.7.24 to 6.8.8

## Summary

serde's derive refuses a document in which a field is missing, is of another kind, or is out of its type's range. The generated readers read each of these as 0 or as the bits that there are, and a program can't tell it from a real 0. For settings that is what one wants. For a saved game, a recording or a message from another machine it is not: `{"x":3}` is a step at tick 0.

| Document, for `struct Step { tick: u64; x: i64; }` | Read as | serde's derive |
|---|---|---|
| `{"x":3}` | tick 0, x 3 | refuses it |
| `{"tick":"seven","x":3}` | tick 0, x 3 | refuses it |
| `{"tick":null,"x":3}` | tick 0, x 3 | refuses it |
| `{"tick":-7,"x":3}` | tick 2^64 − 7, x 3 | refuses it |
| `{"tick":7,"x":3} and more` | tick 7, x 3 | refuses it |

`validate` (6.7.23) runs once every field is read, so it sees the 0 and not where it came from.

## Who works around it

- **kiran** writes what was read once more and compares the two documents, for a game's own types (`src/net_text.cyr`, `kiran_net_json_read`). It reads its own messages by hand on bayan's tree (`src/document.cyr`, "strictly").
- **joshua** reads its types by hand on bayan's tree (`src/json.cyr`). It has 85 that it saves or sends.

## Reproduction

[`repros/2027-01-01-generated-json-readers-have-no-strict-form.cyr`](repros/2027-01-01-generated-json-readers-have-no-strict-form.cyr), in a project that lists `bayan` and the modules that it includes:

```
right: tick 7, x 3
no tick: tick 0, x 3
tick is a text: tick 0, x 3
tick is null: tick 0, x 3
tick, a u64, is -7: tick -7, x 3
something behind it: tick 7, x 3
exit=1
```

## Ask

An option beside `validate` and `serde_floats`, such as `#derive(Deserialize, strict)`. With it the readers refuse, as they refuse a key that stands twice today:

- a field that the document lacks, or whose value is of another shape, also in a nested struct, a `Vec` and an array;
- a number that the field's type can't hold;
- anything but blanks before the object and behind it.

Names that the type doesn't have are passed over, as now and as serde does it. What is not strict stays as it is.

Good to have: which field it was. `T_try_from_json_str` gives `Err(-1)` for every refusal that isn't `validate`'s own. A program that tells its user what is wrong with a file needs the name.
