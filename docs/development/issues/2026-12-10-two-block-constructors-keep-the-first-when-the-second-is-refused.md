# Constructors that take two blocks keep the first when the second is refused (`vec_new_a`, `map_new_a`, `str_clone_a` and others) — open

**Status:** 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-10 (x86_64 Linux; aarch64 under qemu-user, the same
output). `lib/vec.cyr`, `lib/hashmap.cyr` and `lib/str.cyr` are unchanged on main since the tag.
**Placement:** 6.7.21 — the stdlib pass, phase P2a: growth paths (placed at the 6.7.20 open, 2026-12-12, under the user's D5: the stdlib pass runs before the v6.7.x closeout; was: unpinned — 6.x-line backlog. Filed by bayan for triage.) — never 7.x.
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

[`repros/2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.cyr`](repros/2026-12-10-two-block-constructors-keep-the-first-when-the-second-is-refused.cyr),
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
