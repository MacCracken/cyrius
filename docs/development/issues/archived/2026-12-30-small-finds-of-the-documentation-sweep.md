# Small finds of the documentation sweep: wrong words in messages, checks that miss a case, stale comments — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8**, but for item 9, which is the user's and has gone to
[a file of its own](../2026-12-31-questions-on-what-a-few-spellings-mean.md): 1 a literal is refused (b8, 3cf14a2bd) · 2 `*p` of a `*Str` is a `Str` in every
place (d26725aa7) · 3 8c9046ea0 · 4 b9, adfc3825a · 5 1542609c8 · 6 aa389321c · 7 e8587c2ce · 8 b5e48844a, with a refusal at that number that was real · 10
the cause was cx's backend, not ganita (b10, 8778a9ccf) · 11 a024b21c3 · the comments 5a7f501c9 and f7ac20326. CHANGELOG [6.8.8].
Was: 🟡 **OPEN** — found while every document was read against 6.8.7, 2026-12-30. The first four were run again by the reviewer; the others are as the readers reported them.
**Placement:** 6.8.8 (the user, 2026-12-30: "caught for repair in 6.8.8"). Each is a few lines.
**Severity:** Low

## The compiler and the tools

1. `var s: Str = "abcd";` compiles with no message, and `str_len(s)` is wrong afterwards. `str_from("abcd")` is meant.
2. `take(*p)` with `p: *Str` is taken for a parameter of another struct, with no message.
3. `cyrius lint`: the rule on a fn's name does not listen to `#skip-lint`.
4. `cyrius soak` fails outside a project that has a compiler to build.
5. A default `q = offsetof(S, b)` is refused when the fn has a parameter `b`: the field's name is taken for the parameter.
6. The message on a struct result of 9 to 16 bytes, "a fn returning the 9-16 byte struct `P2` is returned in two registers", names the wrong thing.
7. `f32v8_lane7` warns where nothing is wrong.
8. `cyrius capacity` counts fixups against 1,048,576, which is no limit any more.
9. `p - q` with an untyped first parameter in the operator's fn passes the struct's address, and `P3_sub(p, q)` its first word. 6.8.7's rule is that one spelling is judged as
   the other: **the user's**, for either answer changes a program.
10. ganita does not compile for cx.
11. x86_64: `x / 1` and `x % 1` still run an `idiv`, `x * 1` and `x * 0` an `imul`, where a move or a zero would do. `-10 / 3` is worked out by the program, `10 / 3` by the
    compiler. Each answer is right (found while vidya's examples were read, 2026-12-30). It fits lane E's E-3 in the plan of 6.8.8.

## Comments that say something else than the code

`src/common/heap_regions.cyr` (six drivers; seven) · `src/main.cyr`'s HEAP MAP (125 regions; 114) · `src/common/util.cyr` above `_GV_ALIGN` and `parse/decl/field.cyr:339` (a
larger global stands at 8; at 16 on x86) · `parse/deref_store.cyr:763` and `:1029`, and `struct_result_type_refused.sh` ("guide § D5"; *A struct over 8 bytes is not a word*) ·
`parse/switch.cyr` near 580 (range under 256; 1,024) · `lib/tls.cyr:5` ("pinned at 6.6.13") · `lib/tls_native_hs13.cyr` (RSA signing awaits sigil; it has it) ·
`lib/fnptr.cyr:98` (aarch64 variadics use x8) · `cbt/cyrius.cyr:204` (leaves out `rv`) · `scripts/bench-history.sh:12` (`BENCH_ITERS`, which nothing reads) · `cyrius.cyml`'s head
(sends "fold history" to ecosystem.md) · `check_gate_census.sh` (asks for its ceiling to go from 473 to 386).

## Acceptance

Each of 1 to 8 is right or refused, with a row in the gate that its file has. 11 has a row in the gate that counts instructions. The comments say what the code does.
