# A binary heap / priority queue in the stdlib: `lib/heap.cyr`, with Rust's `BinaryHeap` algorithm as the contract — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane heap, wave 1; commit `a5a93917f`, with the documentation review fix `d5f519fe4`. Shipped as proposed, by the user's D2 (2026-12-14): `lib/heap.cyr`, a min-first binary heap of 8-byte words (`cmp(ctx, x, y)`) or `esize`-byte elements (`cmp(ctx, pa, pb)`), with the rule-4 API in full (21 fns and `HEAP_BYTES_MAX`). After the same calls its backing array is Rust std's `BinaryHeap`'s. Allocation failure is a return value, pop / peek / replace_top / clear never allocate, and growth gives the outgrown buffer back. The triage's agent defaults answered open questions 1 – 7: the name `heap_*` / `lib/heap.cyr`; `cmp` 0 = signed i64 order, inline, shipped with it; `fl_allocator()` came with the growth lane's freelist bite; no kind check; derive untouched; no extra Rust API; `HEAP_BYTES_MAX` 1 TiB. The lane added one default: a sized heap with `cmp` 0 is refused at construction. Pinned by `tests/tcyr/stdlib/heap.tcyr` (133 asserts: 38 traces hashed against Rust 1.100.1's `BinaryHeap` and checked against a second model; mastishk's `SpikeEvent` in `total_cmp` order; 11 allocations / 9 frees for 4,096 pushes and none for 4,096 pops; the refusals; the `heap_data` round trip), by `tests/tcyr/crossos/heap_growth_and_order.tcyr` (10) on every host, and by `fuzz/heap.fcyr`. CHANGELOG [6.7.21] § `lib/heap.cyr` — the binary-heap proposal (D2), and a stable sort)

**Filed:** 2026-12-02 from mastishk (Rust 1.3.0 → Cyrius 2.0.0 port), cyrius 6.7.18.
**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **PROPOSED** — picked for 6.7.21 (the user's D2, 2026-12-14). A missing stdlib container with hand-rolled consumer copies, not a capability gap.
**Placement:** 6.7.21 — picked by the user at the 6.7.21 open (D2, 2026-12-14; was: the maintainer's call). It is a new leaf file with no compiler, IR or backend change, so it could sit
with the 6.7.x proposals (`roadmap.md:106`, "later in the 6.7.x line"). Its allocation rules are the open `vec` asks
(`issues/archived/2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md`), so landing the two together would keep both containers
on one contract.
**Severity:** Quality of life, with a determinism edge for ports. Nobody is blocked. Every consumer that needs a
priority queue hand-rolls a heap or a linear scan. A port whose JSON carries a Rust `BinaryHeap` must also reproduce
Rust's sift order exactly, and none of the hand-rolled heaps below does.
**Affects:** a new `lib/heap.cyr` (it includes `alloc.cyr` and `fnptr.cyr` only), an entry in
`docs/stdlib-reference.md`, and rows in `tests/tcyr/`. Nothing else changes.

**Related:** `issues/archived/2026-11-11-no-stable-sort.md` asks for the same comparator shape, `cmp(ctx, a, b)` (pravash,
pramana). `issues/archived/2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md` explains why the heap can't sit on a `vec`.
`lib/vec.cyr:283` has `_vec_sift`, a private max-heap sift for heapsort's fallback. It swaps, takes `cmp(a, b)` with no
context, and isn't a queue.

No issue, proposal (current or archived), roadmap entry or `docs/stdlib-reference.md` line asks for a heap or a
priority queue. Every "heap" in those files means the memory heap.

## Summary

The stdlib has `vec_sort_by` and `vec_select_nth`, but no priority queue. This proposal asks for one binary heap with
two element kinds:

```cyrius
# word heap: 8-byte elements; cmp(ctx, x, y) gets the words
fn heap_new_a(a, cmp, ctx): i64            # 0 when the allocator refuses
fn heap_push(h, x): i64                    # 0, or -1 when growth is refused (heap unchanged)
fn heap_pop(h): i64                        # the first element; 0 when empty
# sized heap: esize-byte elements (structs); cmp(ctx, pa, pb) gets pointers
fn heap_new_sized_a(a, esize, cmp, ctx): i64
fn heap_push_at(h, src): i64               # copies esize bytes in
fn heap_pop_into(h, dst): i64              # 1 and the element copied to dst, or 0 when empty
```

The element that orders first pops first. The sift algorithm is part of the contract: it is Rust std's
`BinaryHeap`, so after the same calls the backing array is Rust's, element for element. Allocation failure is a return
value, `pop` never allocates, and growth frees the outgrown buffer.

## Motivation

### The hand-rolled queues

I scanned the 7,828 `.cyr` / `.tcyr` / `.bcyr` / `.fcyr` / `.scyr` / `.smcyr` files under `~/Repos`, leaving out
vendored `lib/`, `build/`, `dist/`, `rust-old/`, `target/`, archives, `deps/` and `.claude/` worktrees. The search
terms were `sift`, `heapify`, `percolate`, `bubble_up/down`, `(i - 1) / 2`, `pq_`, priority queue, open set, timer and
deadline queues, top-k and sorted insertion. I read every hit. There are **6 binary heaps in 5 repos** and **5 O(n)
stand-ins in 5 repos**: 11 sites in 9 repos.

**Binary heaps:**

| Repo | Site | Element | Order | Notes |
|---|---|---|---|---|
| phylax | `src/queue.cyr:62–160` | word: `*ScanRequest` in a `vec` | priority, then lower id (total) | **Bug:** `scan_queue_dequeue` builds a fresh `vec_new()` and pushes every remaining element into it on each pop. That is O(n) per pop, and about 2n words per pop that the bump heap never frees. The struct comment says "kept sorted". Only `tests/test_queue.tcyr` calls it |
| sit | `src/wire.cyr:1394` `_cn_push`, `:1418` `_cn_pop` | word: commit node, key at +8 | newest timestamp; **ties unbroken** | Equal-second commits pop in layout order. git's `prio_queue` breaks ties by insertion order, so this walk can differ from git's |
| selah | `src/history.cyr:471–575` `SlTopN` | 32 B: secs, nanos, seq, entry | oldest first, then seq (total) | Bounded top-N. Grows through `fl_alloc`, frees the old buffer and returns −12 on OOM, which is the shape proposed here. Its oracle used `BinaryHeap<Reverse<Ranked>>` (`rust-old/src/history.rs:243`), but selah sifts differently. That is harmless here: only the drained, totally ordered output is visible |
| hisab | `src/spatial.cyr:2248–2300` | word: entry index, comparator `_sh_before` | (3-word key, index) (total) | Bounded top-cap selection in caller storage (`_sh_scan_into`, `:2574`): push, replace-top, drain |
| hisab | `src/spatial.cyr:2419–2452` `_sh_ksift`, `_sh_kup` | word: packed integer key | plain `<` | The same selection with the compare inlined, i.e. the comparator-free heap of the second bite below |
| daimon | `src/files_search.cyr:781–845` | 16 B: score, record | lower score, then later record (total) | Bounded top-K in a module-global `alloc(1200 * 16)`: push, replace-top, heapsort drain |

**O(n)-per-operation stand-ins:**

| Repo | Site | In place of | Cost | Notes |
|---|---|---|---|---|
| agnosai | `src/orchestrator/scheduler.cyr:367` | the oracle's `BinaryHeap<(TaskPriority, TaskId)>` (`rust-old/…/scheduler.rs:257`) | scan per pick, O(n²) | Not a heap, though mastishk's port plan (`:135`) says agnosai hand-rolls one. Ties take input order, not the oracle's raw UUID bytes (a documented divergence) |
| daimon | `src/vector_store.cyr:105–150` | top-k | sorted insert, O(n·k) | 2.2.3 replaced an O(n²) full sort with this. Each kept entry allocates a 16-byte pair on the bump heap |
| kybernet | `src/lib/restart_queue.cyr:86` | a deadline queue (≤ 64) | scan per pop | Pops *any* due entry (swap-with-last), not the earliest |
| mabda | `src/texture_bc7.cyr:1013` | the k lowest errors | sorted insert, ≤ 64 stack slots | The right tool at this k. Counted to be complete |
| vidya | `content/games/grid_pathfinding/cyrius.cyr:149–175` | A*'s open set | scan per expansion | The reference example. Its Rust twin (`rust.rs:6, 67`) uses `BinaryHeap<Reverse<(f, idx)>>`. Its comment: "A real implementation would use a binary heap or pairing heap" |

mastishk would be the twelfth: port plan D9 (`docs/development/mastishk-port-plan.md:74`) transcribes std's
algorithm into `src/spike_heap.cyr`. Two of the three Rust oracles under `~/Repos` that used a `BinaryHeap` (selah,
agnosai) were ported with a different algorithm.

**Not counted:**
- nine heapsorts, which sort and aren't queues: soorat `src/mathx.cyr:149`, hisab `src/collision_mesh.cyr:67` and
  `_sh_heap_drain`, rasayan `src/protein.cyr:710`, kashi `src/lib.cyr:206`, tula `src/check.cyr:146`, samay
  `src/types.cyr:666`, agora `src/board.cyr:1826` and bijli `src/crmath_edge.cyr:1426`;
- bucket queues over a few fixed tiers. majra's `src/queue.cyr:111` (five FIFO tiers; it owns `pq_*`) and agnosai's
  five tiers keep FIFO order within a tier, which a heap would lose;
- FIFO rings (dhancha `src/event.cyr:735`), the agnos kernel's fixed-table timer scans, and sankoch's Huffman builder,
  which sorts and then uses two queues.

daimon's `src/fed_vector_store.cyr:184` still insertion-sorts every result and then truncates to `top_k`. That is the
O(n²) shape its 2.2.3 fix removed from `vector_store.cyr`.

### Why a port needs the exact algorithm

mastishk 1.3.0 keeps in-flight spikes in a `BinaryHeap<SpikeEvent>` (`src/spiking.rs:360–388`, field `:417`). Its
`Ord` is `other.arrival_ms.total_cmp(&self.arrival_ms).then_with(|| other.synapse.cmp(&self.synapse))`, so the
max-heap pops the earliest arrival and then the lower synapse. The field is `#[serde(default)]`:
- serde writes a `BinaryHeap` with `collect_seq` over `iter()`, the backing array in index order
  (`serde_core-1.0.229/src/ser/impls.rs:209`);
- serde reads it back by calling `BinaryHeap::push` on each element (`de/impls.rs:1079`).

So the JSON shows Rust's internal layout. The order is total, so any correct heap pops the same sequence, but each
writes its own array. Only the same sift rules reproduce the document.

## Proposed semantics: hard rules

1. **Two element kinds, one header.**
   - A **word heap** (`heap_new_a`) holds 8-byte elements, and `cmp(ctx, x, y)` gets the two words. It serves
     pointers, indices and packed keys: phylax, sit, hisab, agnosai, vidya and kybernet.
   - A **sized heap** (`heap_new_sized_a(a, esize, …)`) holds `esize`-byte elements, any `esize >= 1`, copied in and
     out. `cmp(ctx, pa, pb)` gets pointers to them. It serves structs: selah's 32 B, daimon's 16 B and mastishk's 16 B
     `SpikeEvent`.

   The comparator receives elements the way `push` takes them. Words only would force a struct element into an
   allocation per push, which mastishk's allocation-free tick and selah's −12 path can't take. Sized only costs the word
   case about 1.4–1.5× at every size (the table below).
2. **The comparator** is `vec_sort_by`'s contract with a context first: `cmp(ctx, a, b)` is negative when `a` orders
   first, 0 on a tie and positive after, and only the sign is read. The context-first order is the Allocator vtable's
   `fn(state, …)` and pravash's and pramana's `cmp(ctx, a, b)` in the stable-sort issue. `cmp` must be a total
   preorder. It is called through `fncall3`.
3. **Min-first.** The element that orders first is at the root and pops first, so draining a heap gives
   `vec_sort_by`'s ascending order (ties aside). Rust's `BinaryHeap` is a max-heap, so a port passes
   `cmp(ctx, a, b) = Ord::cmp(b, a)`. mastishk's `Ord` is already reversed, so its comparator is plain ascending:
   arrival by `total_cmp`, then synapse.
4. **Operations.**

   | Word heap | Sized heap | Returns |
   |---|---|---|
   | `heap_new_a(a, cmp, ctx)`, `heap_new(cmp, ctx)` | `heap_new_sized_a(a, esize, cmp, ctx)`, `heap_new_sized(esize, cmp, ctx)` | the heap, or 0. No buffer until the first push. The un-suffixed forms use `default_alloc()` |
   | `heap_from_array_a(a, src, n, cmp, ctx)` | `heap_from_array_sized_a(a, src, n, esize, cmp, ctx)` | a heap of a copy of `src[0..n)`, heapified by rule 5, or 0 |
   | `heap_push(h, x)` | `heap_push_at(h, src)` | 0, or −1 (rule 6) |
   | `heap_pop(h)` | `heap_pop_into(h, dst)` | word: the element, or 0 when empty. Sized: 1 with the element copied to `dst` (skipped when `dst` is 0), or 0 when empty |
   | `heap_peek(h)` | `heap_peek_at(h)` | the first element, or 0 / a pointer to it, or 0 |
   | `heap_replace_top(h, x)` | `heap_replace_top_at(h, src, dst)` | the old first element / 1. Empty: nothing changes, 0 |
   | shared | `heap_len`, `heap_cap`, `heap_esize`, `heap_clear` (keeps the buffer), `heap_reserve(h, extra)` (0 / −1), `heap_data` (rule 9), `heap_free` | |

   `replace_top` is Rust's `*heap.peek_mut().unwrap() = x`. hisab and daimon do exactly this for bounded top-k.
5. **The algorithm is the contract.** Index 0 is the root, `(i - 1) / 2` the parent and `2i + 1`, `2i + 2` the
   children. "a orders before b" means `cmp(a, b) < 0`. As in Rust, the element being moved sits in a *hole* and the
   others shift past it:
   - **push** (`sift_up`): append `x`. It rises past each parent it orders strictly before.
   - **pop** (`sift_down_to_bottom`, then `sift_up`): take the root and remove the last element `L`. If anything is
     left, the root's hole runs to a leaf: each step moves up the *chosen child*, which is the right one unless the left
     orders strictly before it, and a lone left child at the end is taken too. Then `L` rises from the hole as in push.
   - **replace_top** (`PeekMut`'s drop, `sift_down(0)`): `x` goes to the root and sinks below the chosen child only
     while that child orders strictly before it.
   - **from_array** (`From<Vec<T>>`, `rebuild`): the same sink for `i = n/2 − 1` down to 0.

   Read as tie rules: a pushed element stays below an equal parent, the right child wins a tie between children, and a
   sinking element stays above an equal child.

   The consequences, all verified (below):
   - the array is Rust's after the same calls;
   - `push` and `pop` also give `heapq`'s array (`heappush`, `heappop`);
   - `heapq.heapify` and `heapreplace` sink bottom-up instead, so they differ on ties.

   Pushing a heap's array, in index order, into an empty heap rebuilds that array. serde's reader does that, so a JSON
   round trip is exact.
6. **Allocation failure is a return value, never an abort.**
   - Constructors return 0. `push` and `reserve` return −1 and leave the heap unchanged.
   - A size past `HEAP_BYTES_MAX` is refused the same way. No path calls `vec_*` or `_vec_abort`.
   - An empty pop or peek returns 0. A word heap that stores 0 checks `heap_len` first, as with `vec_pop`.
7. **`pop`, `peek`, `replace_top` and `clear` never allocate.** The sifted element is held in an `esize`-byte hole at
   the end of the header, allocated with it, so no sized operation needs scratch.
8. **Growth doubles and frees.**
   - The new capacity is `max(2 · cap, len + extra, 8)`. The elements are copied, and the old buffer goes back
     through `free_via`, unless the allocator returned the same pointer (svara's case in the vec issue).
   - The Allocator is stored at creation and used for every buffer, so a heap can't scatter its buffers the way
     `lib/vec.cyr:120` warns `vec` can. Under the bump default the free is a no-op.
9. **The backing array is a view.** Element `i` is at `heap_data(h) + i · esize`, in rule 5's order, for
   `i < heap_len(h)`. The view is read-only by contract and valid until the next push or reserve. The header's first
   16 bytes are `(data, len)`, the slice and `vec` prefix.
10. **Not thread-safe**, like `vec`.

## Implementation sketch

The reference implementation is 333 lines (260 of code). It compiles clean on cyrius 6.7.18, x86_64 and aarch64, with
0 lint warnings. The header, growth and the whole word heap are below, compacted a little. The sized heap is the same four routines on pointers, with
`_heap_cp(dst, src, esize)` in place of `store64` and the header's hole holding the element.

```cyrius
include "lib/alloc.cyr"
include "lib/fnptr.cyr"

# +0 data  +8 len  +16 cap  +24 esize  +32 cmp  +40 ctx  +48 allocator  +56 word (1: cmp gets words)
# +64 hole (esize bytes)
var HEAP_BYTES_MAX = 0x10000000000;   # 1 TiB: past it a growth is refused (-1), never an abort

fn _heap_make(a, esize, word, cmp, ctx): i64 {
    if (esize <= 0) { return 0; }
    var h = alloc_via(a, 64 + esize);
    if (h == 0) { return 0; }
    store64(h, 0); store64(h + 8, 0); store64(h + 16, 0); store64(h + 24, esize);
    store64(h + 32, cmp); store64(h + 40, ctx); store64(h + 48, a); store64(h + 56, word);
    return h;
}
fn heap_new_a(a, cmp, ctx): i64 { return _heap_make(a, 8, 1, cmp, ctx); }
fn heap_new_sized_a(a, esize, cmp, ctx): i64 { return _heap_make(a, esize, 0, cmp, ctx); }

fn heap_reserve(h, extra): i64 {
    var len = load64(h + 8);
    var cap = load64(h + 16);
    if (extra <= cap - len) { return 0; }
    var es = load64(h + 24);
    if (extra > HEAP_BYTES_MAX / es - len) { return 0 - 1; }
    var ncap = cap * 2;
    if (ncap < len + extra) { ncap = len + extra; }
    if (ncap < 8) { ncap = 8; }
    if (ncap > HEAP_BYTES_MAX / es) { ncap = HEAP_BYTES_MAX / es; }
    var a = load64(h + 48);
    var nd = alloc_via(a, ncap * es);
    if (nd == 0) { return 0 - 1; }
    var od = load64(h);
    if (od != 0) {
        if (od != nd) { _heap_cp(nd, od, len * es); free_via(a, od); }
    }
    store64(h, nd);
    store64(h + 16, ncap);
    return 0;
}

# Rust sift_up: x, in the hole at pos, rises past each parent it orders strictly before.
fn _heap_up_w(d, pos, x, cmp, ctx): i64 {
    while (pos > 0) {
        var parent = (pos - 1) / 2;
        var pv = load64(d + parent * 8);
        if (fncall3(cmp, ctx, x, pv) >= 0) { break; }
        store64(d + pos * 8, pv);
        pos = parent;
    }
    store64(d + pos * 8, x);
    return pos;
}

# Rust sift_down_range(pos, end): x sinks below the chosen child only while that child orders strictly first.
fn _heap_down_w(d, pos, end, cmp, ctx): i64 {
    var x = load64(d + pos * 8);
    var child = 2 * pos + 1;
    while (child < end - 1) {
        var cv = load64(d + child * 8);
        var rv = load64(d + child * 8 + 8);
        if (fncall3(cmp, ctx, rv, cv) <= 0) { child = child + 1; cv = rv; }
        if (fncall3(cmp, ctx, x, cv) <= 0) { store64(d + pos * 8, x); return pos; }
        store64(d + pos * 8, cv);
        pos = child;
        child = 2 * pos + 1;
    }
    if (child == end - 1) {
        var lv = load64(d + child * 8);
        if (fncall3(cmp, ctx, lv, x) < 0) { store64(d + pos * 8, lv); pos = child; }
    }
    store64(d + pos * 8, x);
    return pos;
}

fn heap_push(h, x): i64 {
    var pos = load64(h + 8);
    if (pos == load64(h + 16)) {
        if (heap_reserve(h, 1) < 0) { return 0 - 1; }
    }
    store64(h + 8, pos + 1);
    _heap_up_w(load64(h), pos, x, load64(h + 32), load64(h + 40));
    return 0;
}

# Rust pop: the root's hole runs to a leaf along the chosen children (sift_down_to_bottom),
# then the old last element rises from there (sift_up).
fn heap_pop(h): i64 {
    var len = load64(h + 8);
    if (len == 0) { return 0; }
    len = len - 1;
    store64(h + 8, len);
    var d = load64(h);
    var last = load64(d + len * 8);
    if (len == 0) { return last; }
    var top = load64(d);
    var cmp = load64(h + 32);
    var ctx = load64(h + 40);
    var pos = 0;
    var child = 1;
    while (child < len - 1) {
        var cv = load64(d + child * 8);
        var rv = load64(d + child * 8 + 8);
        if (fncall3(cmp, ctx, rv, cv) <= 0) { child = child + 1; cv = rv; }
        store64(d + pos * 8, cv);
        pos = child;
        child = 2 * pos + 1;
    }
    if (child == len - 1) { store64(d + pos * 8, load64(d + child * 8)); pos = child; }
    _heap_up_w(d, pos, last, cmp, ctx);
    return top;
}

# Rust *peek_mut() = x; PeekMut's drop runs sift_down(0).
fn heap_replace_top(h, x): i64 {
    var len = load64(h + 8);
    if (len == 0) { return 0; }
    var d = load64(h);
    var top = load64(d);
    store64(d, x);
    _heap_down_w(d, 0, len, load64(h + 32), load64(h + 40));
    return top;
}

# Rust rebuild (From<Vec<T>>): sift_down_range(i, n) for i from n/2 - 1 down to 0.
fn _heap_rebuild(h): i64 {
    var n = load64(h + 8);
    var i = n / 2;
    while (i > 0) {
        i = i - 1;
        if (load64(h + 56) == 1) { _heap_down_w(load64(h), i, n, load64(h + 32), load64(h + 40)); }
        else { _heap_down_s(h, load64(h), load64(h + 24), i, n, load64(h + 32), load64(h + 40)); }
    }
    return 0;
}
```

`_heap_cp` copies one or two words for 8- and 16-byte elements and otherwise copies 8 bytes at a time with a byte
tail. The 16-byte fast path took about 10–15 % off `SpikeEvent` push and pop. `heap_push_at` copies `src` into the hole
before any growth, so `src` may even point into the heap.

How mastishk would use it:

```cyrius
fn _msk_total(bits): i64 { return bits ^ ((0 - (bits >> 63)) >> 1); }   # f64::total_cmp key
fn msk_spike_cmp(ctx, pa, pb): i64 {      # earliest arrival, then lower synapse: 1.3.0's Ord reversed
    var a = _msk_total(load64(pa));
    var b = _msk_total(load64(pb));
    if (a != b) { if (a < b) { return 0 - 1; } return 1; }
    var sa = load64(pa + 8);
    var sb = load64(pb + 8);
    if (sa < sb) { return 0 - 1; }
    if (sa > sb) { return 1; }
    return 0;
}
# deliver (spiking.rs:600-610): e = heap_peek_at(q); while e != 0 and arrival(e) <= now + 1e-9:
#     syn = load64(e + 8); heap_pop_into(q, 0); ...; e = heap_peek_at(q)
# queue (:627): heap_push_at(q, &ev), and -1 becomes mastishk's out-of-memory error
# serde: write heap_data(q)[0 .. heap_len) in index order; read by heap_push_at per element
```

### Verified

The drivers are `test_heap.cyr`, `model.py`, `rust_ref.rs`, `test_alloc.cyr` and `bench_heap.bcyr`. They are in
the session scratchpad, not in any repo.

- **Against a Python model** (`python3 -I`), a transcription of Rust's sift functions: 168 traces, identical.
  - Element kinds: the word heap; sized heaps of esize 8, 12 (byte tail), 16 and 24; and mastishk's `SpikeEvent`
    twice, once with ±0.0 and once with negatives, NaN and −NaN.
  - For each kind: 8 seeds × key ranges 2, 16 and 2²⁰.
  - Each trace is a `from_array` of up to 49 elements, then 20,000 operations: 60 % push, 30 % pop and 10 %
    replace_top. Every pop and the array hash are printed every 1,000 operations; 2,355,318 lines in all.
- **Against Rust's `BinaryHeap`** (rustc 1.100.0, `as_slice`, `push`, `pop`, `peek_mut`, `From<Vec>`): 96 traces (the
  word heap, esize 16 and both spike kinds, the last with mastishk's `Ord` verbatim) and four 10⁶-operation traces,
  identical. The aarch64 build matched the x86_64 traces under qemu-aarch64 in 45 runs.
- **Against `heapq`:** push/pop arrays identical after all 800,000 steps. `heapify` gives a different array from
  Rust's `rebuild` in 1,389 of 2,000 tie-heavy arrays, and `heapreplace` differs from `PeekMut` in 810 of 2,000. Both
  agree on every distinct-key array.
- **Rules 6–8**, with a counting Allocator over `fl_alloc` / `fl_free`:
  - 4,096 pushes make 11 allocations (the header and 10 buffers) and 9 frees;
  - 4,096 pops make 0 allocations;
  - with the allocator refusing, a push past capacity returns −1 with len, buffer and top unchanged, and
    `heap_reserve(h, i64 max)` returns −1;
  - pushing the array in order into a new heap rebuilds it.

### Measured

`lib/bench.cyr` on x86_64 (Ryzen 7 5800H, hpet clocksource), cyrius 6.7.18, built with `cyrius build` and pinned to
one core (`cyrius bench` gives the same figures). Each figure is ns per operation, the median of 3 runs.
- Each push and pop window holds at least 20,000 operations: 200 heaps of 100 elements, 2 of 10,000, or 1 of 10⁶.
- *hold* is one pop plus one push of (popped + a random increment) at a constant size, which is the discrete-event
  pattern mastishk's tick follows.
- The Rust rows are `BinaryHeap` on the same workloads (`-C opt-level=3`, one run).

| ns per op | 100 | 10k | 1M |
|---|---:|---:|---:|
| word heap: push / pop / hold | 30 / 66 / 110 | 32 / 137 / 210 | 33 / 232 / 294 |
| `SpikeEvent` heap (16 B): push / pop / hold | 59 / 133 / 236 | 63 / 266 / 407 | 64 / 482 / 678 |
| sized heap, esize 8: push / pop | 46 / 100 | 49 / 199 | 49 / 318 |
| word heap, compare inline (second bite): push / pop / hold | 20 / 43 / 47 | 22 / 91 / 89 | 23 / 151 / 126 |
| Rust `BinaryHeap<Reverse<u64>>`: push / pop / hold | 8 / 15 / 13 | 9 / 28 / 29 | 10 / 96 / 42 |
| Rust `BinaryHeap<SpikeEvent>`: push / pop / hold | 13 / 22 / 36 | 15 / 49 / 71 | 16 / 145 / 174 |
| sorted `vec`, binary search and shift: push / pop | 67 / 5 | 4,754 / 4 | not run |

Push stays flat because a random key rarely rises far. Pop grows with log n, and at 10⁶ with cache misses. The
comparator's indirect call, which can't be inlined, is most of the gap to Rust: with the compare written inline, the
same algorithm runs a hold 2.3× faster.

**Optional second bite: `cmp == 0` means signed i64 order on a word heap.** Each word routine then branches once at
entry to a copy with the compare inline. That is the 2.3× above, and it is what hisab's `_sh_ksift` / `_sh_kup`
hand-write. The layout rules are unchanged: across 200 tie-heavy sequences of 3,000 operations, the inline copy's array
matched the `fncall3` heap's at every step.

## Tests

Proposed gate rows, in `tests/tcyr/stdlib/heap.tcyr`:
- **Differential traces with stored hashes.** The test_heap op streams above, for the word heap and esizes 8, 12, 16
  and 24, over key ranges 2, 16 and 2²⁰. The expected checkpoint hashes are generated once from Rust's `BinaryHeap`
  and checked in; the gate doesn't need Rust;
- mastishk's `SpikeEvent` order with ±0.0, negative values, NaN and −NaN;
- rules 6–8:
  - a counting freelist Allocator: 11 allocations and 9 frees for 4,096 pushes, and none across 4,096 pops;
  - `test_allocator_fail_after`: a push past capacity returns −1 with len, buffer and top unchanged;
  - `heap_reserve(h, 0x7FFFFFFFFFFFFFFF)` returns −1 without overflowing;
- the round trip: pushing `heap_data` in index order into a new heap reproduces it;
- edges: pop, peek and replace_top on an empty heap; one element; `heap_clear` keeps `cap`; `from_array` with n = 0,
  1 and 2; `heap_free` returns both blocks;
- the same rows under `cyrius test --aarch64`;
- a fuzz row: random operations, checking the heap property and the multiset after each one.

## Interactions

- **`vec`.** The heap doesn't wrap a `vec`, because `vec_push` aborts on a refused allocation, keeps every outgrown
  buffer and holds words only (the vec issue). It mirrors `vec` where it can: the `(data, len)` prefix, `_a`
  constructors with wrappers over `default_alloc()`, and capacity doubling. `_vec_sift` stays private to heapsort. If
  `vec` gains free-on-growth and non-aborting pushes, nothing here changes.
- **freelist.** `lib/` has no Allocator over `fl_alloc` / `fl_free`. A consumer that wants growth to free memory writes
  one: four small fns and an `allocator_new`. selah instead calls `fl_alloc` directly. Under the bump default, a heap
  grown to n elements holds about 2n slots across its dead buffers, which is what `vec` does today.
- **`--bounds`.** The mode checks subscripts. `heap.cyr` uses `load64` / `store64`, and every index stays below
  `len ≤ cap` by construction, so the mode neither checks nor costs anything inside it.

  For a checked view, declare a slice over the array: `slice_set(&s, heap_data(h), heap_len(h))` with
  `var s: [SpikeEvent]`. A 16-byte element reads as its address (guide, *Slices*). The guide refuses other widths,
  such as 24 bytes, so those are read at `heap_data(h) + i · esize`.
- **derive JSON.** `#derive(Serialize)` handles `Vec<T>` fields, not a heap. A port writes the field by hand: the
  array in index order through `T_to_json` per element, read back by pushing each decoded element, which is what serde
  itself does. This bite leaves derive alone (open question 5).
- **fnptr and targets.** `cmp` goes through `fncall3`, which the compiler lowers to an indirect call inside a function
  (6.5.17), so cx works too. The file is pure Cyrius with no `asm`; the traces were identical on x86_64 and aarch64.
- **Namespace.** Nothing under `~/Repos` defines a proposed name. The `heap_*` fns that exist (agnos's kernel
  `heap_init`, `heap_spin_lock` and `heap_spin_unlock`, pramana's probe `heap_report`, cyrius's tests `heap_tri` and
  `heap_p3`) aren't on the list. `pq_*` is majra's (`pq_new`, `pq_enqueue`, `pq_dequeue`, `pq_len`, `pq_is_empty`),
  so the proposal avoids it.

## Alternatives considered

1. **Keep hand-rolling.** That leaves the 11 sites above, and mastishk would add a 12th transcription. One of them
   allocates on every pop and never frees it (phylax), one has an unspecified tie order (sit), and two ports changed
   their oracle's algorithm (selah, agnosai).
2. **A sorted vec**, with a binary-search insert and pops from the end. Pops cost 4–5 ns, but at 10,000 elements a
   push costs 4.75 µs against the heap's 32 ns. At 100 it is slightly ahead (72 ns for a push and a pop, against 96).
   It is right for a small fixed k (mabda and kybernet keep theirs), wrong as a general queue, and its array isn't
   Rust's.
3. **A pairing heap.** It offers O(1) push and meld, an O(log n) amortized pop, and decrease-key. But its nodes are
   linked: an allocation per push or a node pool, a pointer chase per step, and no array, so there is no serde layout
   to match. No consumer here melds or decreases keys; A* with lazy deletion doesn't need to.
4. **heapq-style functions over a `vec`** (`vec_heap_push(v, x, cmp, ctx)`). They reuse `vec` storage but inherit its
   aborts and kept buffers, and have no struct elements. They could be thin wrappers later.
5. **A 4-ary heap.** It has fewer levels and faster pops at 10⁶, but its array isn't Rust's, and matching Rust's array
   is the point for ports.

## Consumer-side workaround (today)

mastishk plans to transcribe the algorithm into `src/spike_heap.cyr`: port plan D9, probe P3 (`mastishk-port-plan.md:395`),
and an `UPSTREAM(Ln)` ledger row (§10). It would hold a fixed 16-byte element and do its own freelist growth. With this
proposal it becomes `heap_new_sized_a(fl, 16, &msk_spike_cmp, 0)`, and P3's check against `heapq` stays valid because
mastishk only pushes, pops and peeks.

## Open questions

1. **The name.** "heap" means the memory heap throughout the docs, for example `stdlib-reference.md`'s `alloc_init`
   row, "Initialize heap", and agnos's kernel has `heap_*`. Would `bheap_` / `lib/binheap.cyr` or `pqueue_` read
   better?
2. **The second bite** (`cmp == 0`, 2.3× on a hold): with the first bite, or after it?
3. **`fl_allocator()`** in `lib/freelist.cyr`, so that a freeing heap (or `vec`, once it frees) is one call.
4. **Kind checks.** Should the word operations refuse a sized heap (one load and compare per call, returning −2)? Today
   a mismatch is unchecked.
5. **derive.** Should `#derive(Serialize)` learn a heap field: write the array, read it back by pushing?
6. **More of Rust's API.**
   - `into_sorted_vec`, `retain`, `append` and `extend` are left out; no consumer here uses them.
   - Rust's `extend` and `append` repair the heap with `rebuild_tail`, which picks a full rebuild or per-element
     `sift_up` by size. Measured on rustc 1.100.0: `extend` matches pushing one at a time in 500 of 500 cases with 3
     elements added, and in none of 500 with 500 added; `append` differs from it in 760 of 1,000. A port that needs
     them needs `rebuild_tail` transcribed too.
7. **`HEAP_BYTES_MAX`.** It is 1 TiB here, a refusal rather than an abort. `vec`'s `VEC_CAP_MAX` is 2²⁸ elements and
   aborts.
