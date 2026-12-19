# Constructors that take two blocks keep the first when the second is refused (`vec_new_a`, `map_new_a`, `str_clone_a` and others) — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane growth, wave 1; commits `2cedfbe2d`, `b68669d74` and `aacd46fe3`. The filed repro now prints 'blocks kept 0' on all 14 lines and exits 0; it printed 7 lines of 'blocks kept 1' and exited 1. Each constructor now frees what it was granted through `free_via` before answering 0: `vec_new_a`, `map_new_a` / `map_new_str_a` / `map_u64_new_a`, `str_cat_a`, `str_clone_a`, `str_from_int_a`, `str_builder_build_a`, `str_split_a` (every part made so far, then its vec, through `vec_free_a`), `tls_native_transcript_init_in`, and `tls_native_keysched_new_in` (three blocks, met beside it). This is a no-op on the bump heap and arenas. The kept block was larger than this file's Severity line says: not 3 to 32 bytes, but the 24-byte vec or 32-byte map header, the whole text for `str_cat_a` / `str_clone_a` / `str_builder_build_a` (a 1,000-byte build kept 1,001 bytes), `str_from_int_a`'s 24-byte buffer, the TLS state blocks, or every part of a split. The Allocator's free slot is now called on the refusal path, so a custom Allocator needs a real or no-op free. bayan 1.11.5's pdf_writer test now expects 0 held blocks where it allowed for 4. No decision was needed: this is the filing's proposed fix, in the stdlib pass's phase P2a. Rows: tests/tcyr/memory/two_block_constructors_refused.tcyr (the repro's sweep, each request of each constructor refused in turn) and tests/tcyr/crypto/tls_two_block_ctors_refused.tcyr. CHANGELOG [6.7.21] § Growth paths, the stdlib pass P2a and P1's string builder — freelist failure injection, `vec` / `str_builder` / the map rehash free what they outgrow, two-block constructors, `sock_bind`: GR-5, GR-6, GR-5r)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-10 (x86_64 Linux; aarch64 under qemu-user, the same
output). `lib/vec.cyr`, `lib/hashmap.cyr` and `lib/str.cyr` are unchanged on main since the tag.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (growth lane, wave 1, unit G3; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-10, by bayan 1.11.3's audit: sweeps that refuse each allocation in turn and then ask an Allocator
that frees what is still live.
**Severity:** Low. 3 to 32 bytes for each refused call, in a process already short of memory, and nothing at all on the
bump and arena allocators, whose free does nothing. But the block is out of everyone's reach, and a library cannot show
"a refusal gives back what it took" while it builds on these.
**Affects:** cyrius ≤ 6.7.18.

## Summary

Each of these takes two blocks through its Allocator and returns 0 when the second is refused, without giving the first
back. The caller gets 0, so it has no pointer to free:

| Function | Kept |
|---|---|
| `vec_new_a` (`lib/vec.cyr:38`) | the 24-byte header |
| `map_new_a`, `map_new_str_a`, `map_u64_new_a` (`lib/hashmap.cyr:127`, `:158`, `:604`) | the 32-byte header |
| `str_cat_a`, `str_clone_a`, `str_from_int_a` (`lib/str.cyr:306`, `:340`, `:399`) | the text's buffer |

By reading, and not run: `str_builder_build_a` (`lib/str.cyr:706`) keeps its copy of the text, `str_split_a` (`:491`)
everything it had split so far, and `tls_native_transcript_init_in` (`lib/tls_native_lowlevel.cyr:249`) has the same
shape.

This is not the outgrown buffer of [2026-11-11](2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md) and
[2026-11-13](2026-11-13-str-builder-grow-never-frees-the-outgrown-buffer.md): those lose a block when a call succeeds, and
this loses one when it fails. The three could be mended together.

## Reproduction

[`repros/2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.cyr`](../repros/2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.cyr),
stdlib only: an Allocator that counts, refusing each request of each constructor in turn.

```sh
cyrius build docs/development/issues/repros/2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.cyr /tmp/twoblk
/tmp/twoblk; echo "exit=$?"
```

```text
vec_new_a: request 1 of 2 refused: answers 0, blocks kept 0
vec_new_a: request 2 of 2 refused: answers 0, blocks kept 1 (the last of 24 bytes)
map_new_a: request 1 of 2 refused: answers 0, blocks kept 0
map_new_a: request 2 of 2 refused: answers 0, blocks kept 1 (the last of 32 bytes)
...
exit=1
```

Expected: `blocks kept 0` on every line, exit 0.

## Proposed fix

Free the first block before returning 0, in each:

```
var data = alloc_via(a, cap * 8);
if (data == 0) { free_via(a, v); return 0; }
```

It is a no-op on bump and arena, so nothing changes for them.

## Consumer-side workaround

bayan 1.11.3 builds its JSON containers' vecs itself (`_jv_vec_a`, `src/json.cyr`), which ties it to `lib/vec.cyr`'s
`{data, len, cap}` record, and uses it for yaml's line records too. Elsewhere (`bayan_pdf_*`, csv) a refused `vec_new_a`
still keeps its 24 bytes, and the tests allow for that block by name.
