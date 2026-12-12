# The 512 `#derive` cap counts the whole compile unit, and dhvani with its dependencies already uses 478 of it — RESOLVED

> ✅ **RESOLVED in v6.7.19** (derive lane, unit D3, `1130af7ac`; no decision needed): the filed generator's 513 structs build and print `ok` on x86_64, qemu-aarch64, wine, pi, ecb, ach and cass (6.7.18: `error: too many #derive structs in one file (max 512)`). The six registration tables that hold the whole compile unit (sizes, names, layouts, the enum, codec and family flags) are allocated at 512 on the first registration and doubled when full (`PP_DERIVE_GROW`; `_pp_dgrow` refuses an out-of-memory growth by name), so the cap and its "one file" message are gone; 1,600 registrations build (334 ms on x86_64). Not done: the filing's speculative name index for the registration lookups (not measured as needed). The next ceiling a dependency stack meets is the parser's — 1,024 struct definitions (`too many struct definitions (max 1024)`) and 1,024 enums per compile unit, fixed regions a two-step bootstrap would raise; not filed. Rows: tests/gates/frontend/derive_cap_compile_unit.sh (registered in check.sh: the filed generator at 512 and 513, 900 accessor structs across two files, a registration made before a growth read back after it through both decoders, 1,600 registrations across two doublings); the pre-fix tree → four rows RED, a growth that copies nothing → the read-back row RED. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified on cyrius 6.7.18 (x86_64), 2026-12-04. The repro's 513th struct fails the build.
**Placement:** unpinned — 6.x-line backlog. The user places it.
**Filed:** 2026-12-04, from jalwa's move to cyrius 6.7.18. jalwa 1.5.1 shipped on 6.7.18 with dhvani held at 2.7.2, 2 registrations under the limit; this blocks its next dhvani bump.
**Severity:** **Medium**: a hard build failure. The one workaround is holding dhvani at 2.7.2, with 2 registrations of headroom left.
**Affects:** cyrius 6.0.53 (the cap went 64 → 512) through 6.7.18.

## Summary

`src/frontend/lex/pp/derive.cyr:1004` refuses the 513th `#derive` registration:

```text
error: too many #derive structs in one file (max 512)
```

The limit is per compile unit, not per file as the message says:

- `_pp_derive_count` (`derive.cyr:105`) is only ever incremented, at `:1031`.
- The six tables sized for 512 (`:1013`–`:1018`) are allocated once per run and "reused across files".
- So every `#derive` in the entry file, the `[deps] stdlib` prepend and each vendored dependency bundle counts toward the same 512.

What registers (read from the source, then checked by building):

- Every form registers, because each goes through `PP_PARSE_STRUCT_DEF`: `accessors` (`accessor.cyr:327`), and `Serialize` and `Deserialize` (`serialize.cyr:664`, `:708`).
- Stacked `#derive` lines on one struct register once: 300 structs with two lines each build.
- A redefined name registers again: the count advances whatever `PP_DERIVE_SEEN` says.
- A `#derive` in a branch that `#ifdef` removes does not count.

### Why it bites now: dhvani's bundle brings its siblings

dhvani's `dist/dhvani.cyr` leaves its synthesis siblings out of the bundle, and a consumer gets every one of them through dhvani's `[deps.*]`. dhvani's own builds never meet the cap: its `src/main.cyr` does not include `dist/dhvani.cyr`, and its tests include only the modules they test. A consumer that links the bundle does meet it.

Measured on 6.7.18. The method: add synthetic `#derive(accessors)` structs to a project and binary-search the largest number that still builds.

| project | registrations | headroom left |
|---|---|---|
| a project whose only dependency is dhvani 2.11.2, with an empty `main` | **478** | 34 |
| jalwa 1.5.0 on cyrius 6.7.9 with dhvani 2.3.0 (builds) | **456** | 56 |
| jalwa on 6.7.18 with every dependency at its newest tag except dhvani, held at 2.7.2 (builds) | **510** | 2 |
| jalwa with every dependency at its newest tag on 6.7.18 (dhvani 2.11.2) | 478 + jalwa's own 46 = **524** | fails |

How dhvani 2.11.2's registrations split by bundle. This is counted from the source (active `#ifdef` branches only); it sums to 479, one more than the compiler's 478, and I did not track down that one:

| bundle | dhvani | naad | garjan | goonj | svara | varna | nidhi | hisab | prani | ghurni | shravan |
|---|---|---|---|---|---|---|---|---|---|---|---|
| registrations | 113 | 79 | 71 | 67 | 33 | 32 | 23 | 21 | 20 | 15 | 5 |

prani's 20 is the active branch of its `#ifdef PRANI_F32` / `#ifndef PRANI_F32` pair (57 blocks in all). jalwa calls none of the synthesis siblings. It calls 17 dhvani functions: the graphic EQ, buffers, RMS/peak and `dhvani_analysis_suggest_gain`. Unused code is removed by dead-code elimination, but only after the preprocessor has counted every registration.

dhvani 2.3.2 and 2.11.2 pin the same sibling tags, so the siblings' share has not moved since 2.3.2. dhvani's own count has grown from 82 to 113 over the same releases. Counting the same way, jalwa fits through dhvani 2.7.2 (99 of dhvani's own; built) and fails from 2.8.0 (103; predicted, not built — 2.11.2 is the release I built and saw fail). Every new derived struct in dhvani or a sibling comes out of the headroom its consumers have left.

A consumer has no manifest setting that drops a transitive dependency it never calls. A root entry marked `optional` does not claim the name (`cbt/deps/named.cyr:76`–`:82`, `_dep_gated`), so dhvani's own entry still resolves.

## Reproduction

No dependencies; `cyrius` 6.7.18 on the path:

```sh
mkdir -p /tmp/dc/src && cd /tmp/dc
printf '[package]\nname = "dc"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "6.7.18"\n\n[build]\nentry = "src/main.cyr"\noutput = "dc"\n\n[deps]\nstdlib = ["string", "fmt", "alloc", "vec", "str", "syscalls", "io"]\n' > cyrius.cyml
gen() { for i in $(seq 1 $1); do printf '#derive(accessors)\nstruct S%d {\n    a: i64;\n}\n' $i; done
        printf 'fn main() { alloc_init(); println("ok"); return 0; }\nvar r = main();\nsyscall(SYS_EXIT, r);\n'; }
gen 512 > src/main.cyr && cyrius build src/main.cyr build/dc && ./build/dc   # OK (180216 bytes), prints ok
gen 513 > src/main.cyr && cyrius build src/main.cyr build/dc                # error: too many #derive structs in one file (max 512)
```

To reproduce in jalwa: start at commit 6c0ebc1, set `cyrius = "6.7.18"` and every `[deps.*]` tag to its newest release:

| dep | setu | rupa | dhvani | abaco | darshana | sankoch | shravan | chitra | vani | kashi | mishran |
|---|---|---|---|---|---|---|---|---|---|---|---|
| tag | 0.9.1 | 0.2.1 | 2.11.2 | 2.8.0 | 1.7.0 | 2.8.9 | 2.12.6 | 1.4.1 | 1.2.10 | 1.3.0 | 0.5.7 |

Then:

```sh
rm cyrius.lock
cyrius lib sync --full
cyrius deps
cyrius build src/main.cyr build/jalwa
```

`deps` resolves cleanly (26 deps, 133 locked); `build` stops on the error above.

## Root cause

A fixed limit on a per-unit counter: `derive.cyr:1004`, with 512-entry tables at `:1013`–`:1018` (sizes, names at 32 B each, layouts, the enum flag, codec, families). 6.0.53 raised the limit from 64 for libro's 66 structs. The bundled dependency stacks since then reach hundreds.

## Proposed fix

- **Grow the six tables on demand.** They have been heap-allocated, lazily, since 6.0.53, so doubling them on reaching capacity removes the limit. Raising the constant to something like 4096 would also do.
- **Index the names (speculation, not measured).** Each typed field of a derived struct scans every registration by name (the loop at `:994`, and `PP_DERIVE_TSZ` and the other `_pp_derive_*` lookups in `serialize.cyr`). At thousands of registrations a name index may be worth it.
- **Fix the message.** Say "in one compile unit", or name the file whose registration crossed the limit.

## Consumer-side workaround

jalwa 1.5.1 ships on cyrius 6.7.18 with dhvani held at 2.7.2 and every other dependency at its newest tag. It leaves 2 registrations of headroom, and it gives up dhvani 2.8.3's graphic-EQ restart on re-enable.

The dhvani-side alternative is a bundle profile, or `optional` synthesis dependencies, so that a consumer which only needs the DSP core doesn't pull in the synthesis siblings. That is dhvani's decision, not cyrius's; it is noted here so triage knows the option exists.
