# niyama's matcher memos live on the reset heap: a search after `alloc_reset()` writes into the program's memory — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane refold, wave 1; commits `0bc0c22e2`, `7b3aecf62`, `4f07bcbaa`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The folded stdlibs refolded)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on the 6.7.19 iotls lane (branch l6719-iotls, cut from 9bbe2b32f), 2026-12-11,
x86_64 Linux, with the vendored niyama 1.1.0 (`lib/niyama.cyr`). Upstream `~/Repos/niyama` at tag 1.2.1 has the same
shape (`src/bre.cyr:225`, `_bre_m_cur = alloc(...)`).
**Placement:** 6.7.20 — repair release 2 (refold lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-11, by the review of the 6.7.19 iotls lane. The getenv issue's "same shape elsewhere"
([archived/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.md](archived/2026-12-10-getenv-reads-freed-memory-after-alloc-reset.md))
names "the matcher tables in lib/niyama.cyr"; the lane fixed getenv, the args blob, the thread-local blocks and
`lib/regex.cyr`'s matcher memo, but niyama is a fold, so it is fixed at its source and re-vendored, never in `lib/`.
**Severity:** Medium. Silent memory corruption: only a program that rewinds the default heap (`alloc_reset()`, or
`reset_via(default_alloc())`) and then searches meets it, and the search's own answer stays right.
**Affects:** the vendored niyama (1.1.0, `lib/niyama.cyr`) and upstream niyama through 1.2.1.

## Summary

niyama's matchers set their memos up once per process and keep them: `_bre_lazy_init` (`lib/niyama.cyr:732-738`)
takes `_bre_m_cur`, `_bre_m_next`, `_bre_m_lastgen`, `_bre_q_splits`, `_bre_tmpl`, `_bre_m_saves` and `_bre_m_msaves`
from `alloc()`; re2's `_re2_m_*` (`lib/niyama.cyr:1704-1708`, set up near `:1739`) are the same. `alloc_reset()` zeroes
that memory and issues it again while the globals still point into it, so every later search writes its thread lists
into whatever the program allocates there next, and the program's writes corrupt the matcher's state.

The same class `lib/regex.cyr` had (fixed in 6.7.19: `_re_m_map`, a private mapping bounded by ALLOC_MAX; on cx and
agnos heap taken again when the allocator's reset count moves — `_cx_heap_resets`, `_agnos_heap_resets`).

By reading, not measured: yantra's session registry (`lib/yantra.cyr:161`, `_yantra_sessions = alloc(...)` once;
upstream yantra 1.3.0 `src/runtime.cyr:105`) is the same shape.

## Reproduction

`ny.cyr` (stdlib only; run from the repo root so `include "lib/..."` resolves):

```cyr
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/niyama.cyr"

fn say(s, v): i64 { sys_write(1, s, strlen(s)); fmt_int(v); sys_write(1, "\n", 1); return 0; }

fn main(): i64 {
    alloc_init();
    var re = niyama_bre_compile("a+b");
    say("before reset, search 'xxaaab': ", niyama_bre_search(re, "xxaaab"));
    alloc_reset();
    var sz = 4194304;
    var p = alloc(sz);
    memset(p, 0x55, sz);
    var re2 = niyama_bre_compile("a+b");
    var got = niyama_bre_search(re2, "xxaaab");
    say("after reset + plant, search 'xxaaab': ", got);
    var hit = 0;
    var i = 0;
    while (i < sz) { if (load8(p + i) != 0x55) { hit = hit + 1; } i = i + 1; }
    say("planted bytes changed: ", hit);
    if (hit != 0) { return 1; }
    return 0;
}
var rc = main();
sys_exit(rc);
```

```sh
cat ny.cyr | ./build/cycc > ny && chmod +x ny && ./ny; echo "exit=$?"
```

```text
before reset, search 'xxaaab': -1
after reset + plant, search 'xxaaab': -1
planted bytes changed: 696
exit=1
```

(`-1` is BRE's answer for `a+b`, where `+` is a literal: the same before and after, so the corruption is silent.)
Expected: `planted bytes changed: 0`, exit 0.

## Fix (at the source, then refold)

In niyama's `src/` (bre, re2, and any other engine with a once-per-process memo): take each memo buffer from a private
mapping (`mmap_anon`, refused above `ALLOC_MAX` as `alloc()` is), as `lib/regex.cyr`'s `_re_m_map` does; on cx and
agnos, which have no such mapping, keep `alloc()` and set the memo up again when the allocator's reset count has moved
(`_cx_heap_resets` / `_agnos_heap_resets`). Release niyama, regenerate its dist, re-vendor `lib/niyama.cyr`
byte-identical. Row: the repro's shape for each engine (compile, search, reset, plant, compile, search) changes no
planted byte, natively and on cx. yantra's registry: the same treatment at yantra's source.
