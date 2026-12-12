# `getenv` reads freed memory after `alloc_reset()`: a set variable reads as unset, or as whatever lies there now — open — RESOLVED

> ✅ **RESOLVED in v6.7.19** (iotls lane, unit L1, `6fd1ee2ef` (L-1) and the met `d09c98182` (L-2) + review fixes `c25a40aac` (L-1r), `c4ad5d628` (L-2r), `9095fd6e3` (L-6r2); no decision needed): the filed repro prints `/home/real` three times, exit 0, on x86_64, aarch64 (qemu-aarch64 and pi), macOS arm64 and x86_64 (ecb, ach — the macOS branch, reasoned here from the code, measured RED before) and cxvm, where it printed `/home/real`, `(unset)`, `/from-a-request-body`, exit 1; Windows asks per name and was green both ways. The environment block is a private anonymous mapping (`_env_map`: mmap_anon, still bounded by ALLOC_MAX; the growth and failure paths unmap the outgrown buffer) — the issue's proposed fix 1 — so `getenv` and `env_block` answer after a reset what they did before; cx, which has no mapping, keeps the block on its heap and reads it again after a reset (lib/alloc_cx.cyr counts resets, `_cx_heap_resets`: the issue's fix 2, there only); the getenv / env_block headers and the guide say so (fix 3). The same defect met in the argument blob is fixed (`argc()` / `argv(n)` on Linux and Windows, `d09c98182`). Of "the same shape elsewhere": `_re_m_lastgen` and the other two regex matcher buffers are private mappings, heap + a reset count on cx and agnos (`c25a40aac`); niyama's matcher tables and `_yantra_sessions` are NOT closed here — fold code, filed as [2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md](../2026-12-11-niyama-matcher-memos-do-not-survive-alloc-reset.md) (placed at 6.7.20, to be fixed at niyama's source); sigil's tables are sigil's, repaired at its source (the fold is sigil 3.14.5 since this release's refold lane). Rows: tests/tcyr/crossos/getenv_survives_alloc_reset.tcyr (R1–R3 the repro's three lines and `env_block`; R4 a 40,000-byte variable that grows the block twice, across resets and a planted heap), cx_crossos_rows_run.sh R28 (native + cxvm) and R29 (regex), io_refused_alloc.tcyr's first group (`ALLOC_MAX = 0` refuses the load, the next call loads it), manifest_read_whole_file.sh axis 6 (`_env_map(` sites), args_survive_alloc_reset.tcyr, regex_survives_alloc_reset.tcyr, agnos_peer_fake_kernel.sh axis 15. CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-10 (x86_64 Linux; aarch64 under qemu-user, the same
output). `lib/io.cyr` is unchanged on main since the tag.
**Placement:** unpinned — 6.x-line backlog. Filed by bayan for triage.
**Discovered:** 2026-12-10, by the review of bayan 1.11.3's audit fixes. bayan's `${env:NAME}` expansion had just been
moved onto `getenv`, and expanded `${env:HOME}` to text out of a request body.
**Severity:** Medium. Only a program that rewinds the default heap can meet it: `alloc_reset()`, or
`reset_via(default_alloc())`, which is the same call. That program gets a wrong answer with no error, and the bytes it
gets can be a peer's.
**Affects:** cyrius 6.5.36 – 6.7.18 (`getenv` and `env_block`, `lib/io.cyr`).

## Summary

`getenv` reads `/proc/self/environ` once and keeps it for the life of the process (6.5.36), in a block from `alloc()`.
`alloc_reset()` zeroes that block and issues its memory again, while `_env_blk` and `_env_len` still name it. So after a
reset every `getenv` scans whatever is there:
- zeroes, at first: every variable reads as unset;
- then the program's next allocations: if they hold `NAME=value`, that is the answer.

The server shape is the one that meets it: handle a request, rewind the heap, handle the next.

`alloc_reset`'s header (`lib/alloc.cyr:346`) does warn that it invalidates every pointer handed out, "including ones the
STDLIB itself is holding". But `getenv`'s header promises "one buffer, for the life of the process", returns a fresh copy
of each value, and says nothing about a reset, so a caller cannot know it is holding one. It is the defect
[2026-08-05](archived/2026-08-05-alloc-reset-invalidates-the-memoized-default-allocator.md) fixed for the default
Allocator, in another memo.

## Reproduction

[`repros/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.cyr`](repros/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.cyr),
stdlib only:

```sh
cyrius build docs/development/issues/repros/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.cyr /tmp/genv
HOME=/home/real /tmp/genv; echo "exit=$?"
```

```text
first call:                     /home/real
after alloc_reset():            (unset)
after a reset and one request:  /from-a-request-body
exit=1
```

Expected: `/home/real` three times, exit 0.

## Root cause

`_env_load` (`lib/io.cyr:1650`) takes the block with `alloc(cap)` and stores it in `_env_blk`; the macOS branch does the
same with `mbuf` (by reading, not run). Nothing connects the memo to the heap it lives on, and `_env_len >= 0` means
"loaded" for good. `env_block()` hands out the same pointer: after a reset it answers the full length and a block of
zeroes (measured: 3,529 bytes, none of them non-zero).

## Proposed fix

Any of these; the first is the 2026-08-05 fix's shape:
1. **Keep the block off the resettable heap.** It is read once, so a private mapping costs a page or two. Reading `envp`
   from the init stack, as the macOS branch does and as
   [2026-10-31](2026-10-31-cyrius-linux-argv-needs-proc.md) asks for `argv`, needs no block at all on Linux.
2. **Let a memo see that the heap was rewound.** A counter in `lib/alloc.cyr` that `alloc_reset()` bumps, which a memo
   stores when it fills and compares when it is read. This one also serves the other holders below.
3. At the least, say in `getenv`'s header that `alloc_reset()` breaks every later call.

## The same shape elsewhere

A scan of `lib/` for module globals filled from `alloc()` finds many more, most of them in the sigil fold (3.13.15).
There, after a reset, `sha256`, `sha512`, `blake2b` and AES-GCM return wrong bytes with no error, and the
P-256, P-384 and Ed25519 entry points fail. sigil 3.14.1 repaired part of that; the rest is filed with sigil, as
`2026-12-10-bayan-tables-on-the-bump-heap-do-not-survive-alloc-reset.md` in its `docs/development/issues/`. A fold of sigil
3.14.1 or later brings the repaired part here.

By the same scan, and not measured: `_re_m_lastgen` (`lib/regex.cyr`), the matcher tables in `lib/niyama.cyr` and
`_yantra_sessions`.

## Consumer-side workaround

bayan 1.11.3 (`src/cyml.cyr`, `_cyml_env_value`) reads `/proc/self/environ` itself on Linux, once an expansion, into a
buffer it gives back, and calls `getenv` only where there is no such file. It goes back to `getenv` once this is fixed.
A program that resets can also force a reload, by writing two private globals after each reset:
`_env_blk = 0; _env_len = 0 - 1;`.
