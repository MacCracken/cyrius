# `--poison` gives an address a second owner, and a stale pointer to it goes unseen — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1). The first program below ends with exit 86 inside `alloc_reset()`, with no second owner in it: a small freed block waits for 4,096 more, and a large one and all that `alloc_reset()` takes back are closed on Linux and macOS, and filled and kept up to a limit on Windows and agnos. `cyrius fuzz` names the signal of a stale access. cx rewinds its heap as before. sankoch 2.10.6 and sandhi 1.14.15 came first or with it. Rows: `poison_no_second_owner.tcyr`, `poison_never_reissues.sh`, `reset_files_pass_poison.sh`, `fuzz/keep_across_reset.fcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-25 on the 6.8.4 integration branch (`a8a28a3d1`), x86_64 Linux; the same
eight lines from aarch64 and riscv64 under qemu-user, and from the PE build under wine.
**Placement:** 6.8.5 — the release after 6.8.4 (the user, 2026-12-25: "and the Making --poison never reuse an address would
catch the same bugs more cheaply") — never 7.x.
**Discovered:** 2026-12-25, while weighing generation-checked pointers (the idea came from a look at the language
Blood). An address that is never issued twice finds the same bugs, with no change to a pointer or to the compiler.
**Severity:** Low. A gap in a test mode: it makes no program wrong. But three released bugs passed it in silence.
**Affects:** `lib/poison.cyr`, `lib/freelist.cyr` and the five `lib/alloc*.cyr`, with `CYRIUS_POISON` on, every
target; since 6.5.29 for `fl_alloc` blocks and 6.6.18 for the bump heap.

## Summary

Poison mode finds a stale pointer by the fill it reads, or by the fill it changes. That works while the address has no
new owner. Three calls give it one:

1. `fl_free`, then `fl_alloc` of the same class: the same block, at once.
2. `fl_free` of a block past 4,096 bytes: it is unmapped, and the next mapping gets its address.
3. `alloc_reset()`: the heap is zeroed and issued again from its first byte.

After each, the stale pointer reads the new owner's value and writes into it, and `poison_sweep()` answers 0.
`alloc_reset()` loses something more. It drops the list of blocks without a look at them, so an overwrite that was
already there is never reported.

Memory that a module keeps across `alloc_reset()` is a bug this library had again and again: 6.7.19, 6.7.20, 6.8.1 and
6.8.3 each repaired some.

## Reproduction

Paste this at the top of a cyrius checkout; it writes only in a temporary directory:

```sh
T=$(mktemp -d)
cat > $T/p.cyr <<'E'
include "lib/freelist.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
fn say(n: i64, s: cstring): i64 { fmt_int(n); println(s); return 0; }
fn main(): i64 {
    alloc_init();
    var p = fl_alloc(100);
    fl_free(p);
    var q = fl_alloc(100);
    store64(q, 22);
    say(p == q, " 1: the freed block has a second owner");
    say(load64(p), " read through the stale pointer: the new owner's value");
    store64(p, 33);
    say(load64(q), " the new owner's value after a stale write");
    var big = fl_alloc(8000);
    fl_free(big);
    say(big == fl_alloc(8000), " 2: so has a block past 4,096 bytes");
    var a = alloc(16);
    alloc(16);
    store8(a + 16, 1);                 # a byte past `a`, which is no longer the newest block
    alloc_reset();
    var n = alloc(16);
    store64(n, 88);
    say(a == n, " 3: so has a block from before alloc_reset()");
    store64(a, 99);
    say(load64(n), " the new owner's value after a stale write");
    say(poison_sweep(), " bad blocks the sweep finds");
    say(poison_violations(), " detections, the byte past `a` included");
    return 0;
}
var r = main();
sys_exit(r);
E
CYRIUS_POISON=1 build/cycc < $T/p.cyr > $T/p && chmod +x $T/p && $T/p; echo "exit $?"
```

Today, exit 0 (the compiler's note left out):

```
1 1: the freed block has a second owner
22 read through the stale pointer: the new owner's value
33 the new owner's value after a stale write
1 2: so has a block past 4,096 bytes
1 3: so has a block from before alloc_reset()
99 the new owner's value after a stale write
0 bad blocks the sweep finds
0 detections, the byte past `a` included
exit 0
```

With the trial below it stops inside `alloc_reset()`, exit 86:

```
0 1: the freed block has a second owner
-6510615555426900571 read through the stale pointer: the new owner's value
22 the new owner's value after a stale write
0 2: so has a block past 4,096 bytes
poison: redzone overwrite — alloc block 0x7f25ade00038 (16 bytes): 1 byte(s) changed [trailing]
```

### Three released bugs it would have stopped

Each release's own library and compiler, as tagged, and beside it the same library whose `alloc_reset()` closes its
pages (five added lines). Paste it at the top of the same checkout; it too works in a temporary directory:

```sh
R=$PWD; cd "$(mktemp -d)"          # start in the cyrius checkout
for v in 6.7.18 6.8.0; do
    mkdir -p $v $v-closed && git -C $R archive $v lib build/cycc | tar -x -C $v && cp -r $v/lib $v-closed/
    awk '{ print } /^fn alloc_reset\(\)/ { on = 1 } on && /_alloc_lock_acquire\(\);/ { on = 0
        print "    #ifdef CYRIUS_POISON"
        print "    var to = (_heap_ptr + 4095) & (0 - 4096);"
        print "    syscall(10, _heap_base, to - _heap_base, 0);    # PROT_NONE"
        print "    _heap_base = to; _heap_ptr = to; _heap_first_base = to; _heap_first_end = _heap_end;"
        print "    #endif" }' $v/lib/alloc.cyr > $v-closed/lib/alloc.cyr
done
inc() { for m in alloc string fmt str vec io $1; do echo "include \"lib/$m.cyr\""; done; }
{ inc; cat <<'E'
alloc_init();
var g = getenv("HOME");
println(g);
alloc_reset();
memset(alloc(4096), 90, 4096);
var h = getenv("HOME");
if (h == 0) { println("(unset)"); } else { println(h); }
sys_exit(0);
E
} > getenv.cyr
{ inc regex; cat <<'E'
alloc_init();
fmt_int(regex_match(regex_compile("a(b+)c"), "abbbc")); println("");
alloc_reset();
var re = regex_compile("a(b+)c");
var mine = alloc(65536);
memset(mine, 90, 65536);
fmt_int(regex_match(re, "abbbc")); println("");
var bad = 0;
for (var i = 0; i < 65536; i = i + 1) { if (load8(mine + i) != 90) { bad = bad + 1; } }
fmt_int(bad); println(" of the program's bytes changed");
fmt_int(poison_sweep()); println(" bad blocks the sweep finds");
sys_exit(0);
E
} > regex.cyr
{ inc pwd; cat <<'E'
alloc_init();
fmt_int(pwd_getpwnam("root", alloc(256), alloc(1024), 1024)); println("");
alloc_reset();
memset(alloc(65536), 90, 65536);
fmt_int(pwd_getpwnam("root", alloc(256), alloc(1024), 1024)); println("");
sys_exit(0);
E
} > pwd.cyr
for x in "6.7.18 getenv" "6.7.18 regex" "6.8.0 pwd"; do
    set -- $x
    for d in $1 $1-closed; do
        ( cd $d && CYRIUS_POISON=1 ../$1/build/cycc < ../$2.cyr > ../$2 2> /dev/null ) && chmod +x $2
        echo "$d $2: $(HOME=/home/real ./$2 2>&1 | tr '\n' '|') exit $(HOME=/home/real ./$2 > /dev/null 2>&1; echo $?)"
    done
done
```

```
6.7.18 getenv: /home/real|(unset)| exit 0
6.7.18-closed getenv: /home/real| exit 139
6.7.18 regex: 1|1|344 of the program's bytes changed|0 bad blocks the sweep finds| exit 0
6.7.18-closed regex: 1| exit 139
6.8.0 pwd: 1|0| exit 0
6.8.0-closed pwd: 1| exit 139
```

- `getenv` answers "unset" for a variable that is set. Repaired in 6.7.19.
- `regex_match` gives the right answer and writes over 344 bytes of the program's data. Repaired in 6.7.19.
- `pwd_getpwnam` no longer finds root. Repaired in 6.8.1.

`argv(1)` of 6.7.18 does the same (`(none)`, then 139). All four are right on the branch, in both modes. The trial
found no new bug in today's library.

## Root cause

Lines of `a8a28a3d1`:

- `lib/freelist.cyr:668` and `:909` push the freed block on its class list. `fl_alloc` pops it at `:806`.
- `lib/freelist.cyr:655` unmaps a poisoned block past 4,096 bytes. The kernel is free to answer that address again.
- `lib/alloc.cyr:428` `alloc_reset()`: `poison_forget_all()` drops the list unread (`:430`), `_alloc_zero` clears the
  span (`:444`), and the bump pointer goes back to the first byte (`:446`). `lib/alloc_macos.cyr:189`,
  `alloc_windows.cyr:214`, `alloc_agnos.cyr:119` and `alloc_cx.cyr:148` do the same.

Arenas do it right already: under the flag a reset arena's blocks are filled, stay listed as dead, and are never issued
again.

[The archived issue on `fl_alloc`](2026-12-09-fl-alloc-refills-a-quarantined-block-without-checking-it.md)
asked for a check of the block at its refill, and named a delayed reuse as optional. 6.7.22 built the check. It closed
the filed program, and the delay was not taken. No other reason is on record. The check needs the write to come before
the refill; a write after it, and every read, still pass.

## Proposed fix

Two changes, every line under `#ifdef CYRIUS_POISON`. Both were tried in a copy of the branch: 165 changed lines in five
files of `lib/`, and 17 in sankoch. The trial is not in the tree. A check of it found two faults that
no test of the corpus shows. The first two ⚠ below are their repairs, tried too (macOS: built, not run).

**1. `alloc_reset()` goes on in fresh memory.**

- First check every block made since the last reset. Nothing can look at a closed one later.
- Close the pages used in the current chunk. The heap goes on behind them, rounded up to 64 KB, for no target has a
  larger page.
- Fill every other block of the heap and keep it on the list, dead: those in an earlier chunk, and all of them where
  the target closes no page. The next sweep sees a write to one.
- ⚠ A block of `poison_allocator_over(inner)` is on the same list, but its memory is the inner allocator's. Check it
  and take it off the list; never fill it. Bit 52 of its meta word is clear; `alloc()` sets that bit on each block of
  its own. The trial filled these too. A value kept through an allocator over the program's own static buffer was lost
  at `alloc_reset()`. With `bump_allocator()` as the inner one, the next sweep reported a `[header]` that nobody had
  written, exit 86: under wine at once, on Linux once the heap had left its first chunk. Both programs are right today.
- ⚠ macOS and Windows: go on in the spill chunk. The reset drops it today (`lib/alloc_macos.cyr:204`,
  `lib/alloc_windows.cyr:228`). That is right only while the first region starts over. With the change that region is
  used up after enough resets, and from then on every reset costs a chunk. Under wine 5,600 rounds of 20 blocks and a
  reset took 1,231 chunks of 16 MB, each committed whole; with the chunk kept, 1. On macOS close the used part of that
  chunk as well.
- ⚠ Close with a new no-access mapping over the pages, not with `mprotect`, which keeps their memory. 10,000 rounds of
  20 blocks and a reset held 641 MB with `mprotect` and 2 MB with the mapping (this box has huge pages always on). The
  mappings of the process did not grow in number: closed neighbours merge.
- ⚠ Stop the walk at the newest block of the last reset. All behind it are dead. A full `poison_sweep()` at each reset
  took `fuzz/bayan_json.fcyr` from 5.6 s to 29 s (one run each, on a busy box).

**2. A freed `fl_alloc` block waits.** The last 4,096 freed blocks stand in a queue. `poison_sweep()` checks them; the
oldest goes to its class list, where the check of 6.7.22 meets it. A block past 4,096 bytes is closed in place of being
unmapped. So "never" is the word for the bump heap and the large blocks; a small block may return after 4,096 more
frees. The queue holds 17 MB at most.

The lists are walked under `_poison_lock`. The heap's words are read and moved under `_alloc_lock`; the trial reads them
before it takes a lock, which is wrong once there are threads. Where both are held, `_poison_lock` is the outer one, as
in `_poison_grow_top` (`lib/alloc.cyr:1152`) and `alloc_fork_prepare` (`:163`). Never the other way round.

### sankoch comes first

⛔ sankoch must be released and folded in before change 1 lands. It learns of a reset from a marker it left in the heap:
`load64` of it must no longer give the magic number (`lib/sankoch.cyr:30402` and `:30480`). With the pages closed that
read is the fault: a `crc32()` after a reset exits 139, and so does
`crossos/sankoch_reset_guard_past_the_reserve.tcyr`.

It needs a count of resets to read in its place, and one is there: `_poison_gen` (`lib/poison.cyr:77`, 6.7.19) moves at
every `alloc_reset()` under the flag, on every target. Tried: sankoch keeps the count beside its marker, and reads the
marker only while the two agree. `crc32()` is right again, with today's cyrius and with the trial. The fix belongs in
sankoch's source, never in `lib/`. The three rows of the guard test that want a reset to go unseen turn red in this mode
with the new sankoch alone, so their arm comes with that fold.

### The other half: run the files that reset

The change alone finds little. Of the 32 fuzz harnesses only `bayan_json.fcyr` and `chrono_tz.fcyr` call
`alloc_reset()`. 29 test files do. Two of them turn the mode on themselves (poison_alloc_redzone and the
`_poison` twin); no gate builds the other 27 in it, only `CYRIUS_POISON=1 sh scripts/check.sh`, by hand. All 31
are green in today's mode; one after the other they took 18 s, on a busy box.

In `tests/tcyr/crossos/`: alloc_grow, alloc_past_the_reserve, alloc_reset_zeroes, arena_free_recycles,
args_survive_alloc_reset, chan_free, dynlib_survives_alloc_reset, folds_outlive_alloc_reset,
getenv_survives_alloc_reset, identity_files_survive_alloc_reset, identity_files_whole (its reset runs on cx and agnos
only), niyama_survives_alloc_reset, poison_alloc_redzone, poison_sweep_bounded, process_tree_survives_alloc_reset,
regex_empty_iteration, regex_survives_alloc_reset, sankoch_reset_guard_past_the_reserve, shared_module_helpers,
thread_local_survives_alloc_reset, tls_native_caches_survive_alloc_reset and its `_poison` twin, tls_native_key_pair,
trait_objects_survive_alloc_reset, unicode_case_map_bounds, unicode_decode_strict. In `memory/`: alloc_scope,
fl_allocator. In `text/`: unicode_normalize_fast_path.

Still to be written:

- a gate that finds these files by search (a call in the code, not a word in a comment), builds each with
  `CYRIUS_POISON=1` and wants exit 0, with a floor of 29. A search of the test files alone finds 27: the two
  tls_native_caches files reset in `tests/fixtures/tls_caches_reset/rows.cyr`;
- one fuzz harness that calls each stdlib module that keeps something, resets the heap, fills it and calls again. That
  is the shape of the three programs above.

### Tests that assert a reused address

The whole corpus, 1,014 files, was run in poison mode, as it is and with the trial (sankoch's part in). 22 files
fail with the trial that pass today. Every failing row rests on an address that comes back, on a free block being on
its list, or on a reset that goes unseen.

Five are about `alloc_reset()`. Each needs an arm for this mode that says the opposite: alloc_past_the_reserve (1 row),
alloc_reset_zeroes (1), poison_sweep_bounded (1), sankoch_reset_guard_past_the_reserve (3) and `memory/alloc_scope` (2).
These are the counts on Linux. Under wine alloc_past_the_reserve fails 2 rows, poison_sweep_bounded 3 and the sankoch
guard 6. Both Macs are not run.

Eighteen are about the queue or the closed large block, poison_sweep_bounded among them again (1 row):

- `crossos/`: chan_free (3), fl_quarantine_write_seen (24), freelist_thread_safe (1), munmap_releases_mapping (1),
  tls_native_caches_survive_alloc_reset and its twin (1 each);
- `memory/`: fl_accounting (2), fl_allocator (4), fl_fail_after (1), fl_poison_underwrite_classified (2),
  two_block_constructors_refused (2);
- `stdlib/`: hashmap_rehash_frees (9), str_builder_grow_frees (2), vec_checked_access (3), vec_growth_frees (2),
  vec_presize (3); `text/`: str_ext (1).

Give the queue a length that a test can set to 0, and let 0 unmap a large block as today. With both off, all of these
rows passed unchanged, so each file takes one line and keeps its rows. With only the queue at 0,
munmap_releases_mapping still fails. Axis 11 of `poison_mode_observable.sh` runs fl_quarantine_write_seen and goes red
until then.

### What each target can do, and must say

| target | after `alloc_reset()` | how it was tried |
|---|---|---|
| Linux x86_64, aarch64, riscv64 | closed: a stale access is a SIGSEGV where it happens | run; two under qemu-user |
| macOS arm64, x86_64 | the same calls, `MAP_ANONYMOUS` 0x1000, pages of 16 KB on arm64 | built, not run |
| Windows | filled and kept dead: a read gives the fill, a sweep reports a write | run under wine: exit 86 |
| agnos | `cyr_mprotect` answers -38 and `alloc()` lists no block: fill the used span and go on behind it | not tried |
| cx | nothing: a guest has 8 MB, so the heap is rewound as today | run: as today |

- macOS is known to answer SIGBUS, not SIGSEGV, for a page that is there but closed. It was not measured.
- Windows still gives a block past 4,096 bytes a second owner, for `VirtualFree` hands the address back. Keep such a
  block, filled, in the queue, with a limit in bytes.
- A heap that is filled and kept needs a limit in bytes too, on Windows and on agnos. With no page closed (tried on
  Linux) `fuzz/bayan_json.fcyr` held 3,712 MB at its peak, against 6 MB with the pages closed and 4 MB today. Past the
  limit, check the oldest chunk, take its blocks off the list, and give it back or issue it again. The guide then says
  that a stale pointer older than that goes unseen.
- Where Linux refuses the closing mapping, print one line on stderr, fill, and leave the blocks on the list. The trial
  had taken them off by then, so no sweep would see a write.
- `cyrius fuzz` says only `FAIL` for a harness that a signal ended. Under `--poison` it must name the signal and say
  that a closed address is the likely cause.
- The banner (`cbt/cyrius.cyr:1291`) and the guide say what the host does: closed or filled. agnos and cx stay in their
  "NOT covered" line, for reuse too.

### What not to do

- Do not mark the buffer dead that a bump `realloc` outgrew. The guide promises that the old block stays until
  `alloc_reset()`.
- No generation number in a pointer. A pointer is one plain word: the number would need bits of it, and every raw load
  and store a check.
- No guard page behind each block here. That is
  [its own issue](../2026-10-08-poison-guard-pages-unbuilt.md), and it stays where it is placed.
- No line outside the `#ifdef`. `lib/alloc.cyr` is compiler source. With the trial, `src/main.cyr` compiled to the same
  bytes, and `scripts/seed-derive-cycc.sh` was green.
- `poison_allocator_over(inner)` keeps handing addresses out again at its reset: the memory is the inner allocator's.

## Acceptance

- The first program exits 86 on Linux, macOS and Windows. Its three parts are rows of a file in `tests/tcyr/crossos/`
  that defines `CYRIUS_POISON` itself, so all five hosts run it: no second owner, the stale write reported, and the
  overwrite from before the reset reported. They run with `poison_trap_set(0)`: exit 86 alone shows only the last. A
  row of its own runs in a child and wants the signal (SIGSEGV; on macOS SIGBUS too), or on Windows the fill.
- No false report, in the same file: a value in a block of `poison_allocator_over(<an allocator over a static buffer>)`
  is still there after `alloc_reset()`. With `bump_allocator()` inside, and more than one chunk used, the sweep
  answers 0.
- Memory: 10,000 rounds of 20 × `alloc(100)` and a reset stay under 16 MB at the peak on Linux. On macOS and Windows no
  reset takes a chunk of its own, and on Windows the limit in bytes holds.
- A gate row for the class of the three released bugs: a small module that keeps a heap block across a reset is green
  in a plain build and red under `--poison`.
- The new gate is green: 29 test files and 2 harnesses, and the new harness.
- `CYRIUS_POISON=1 sh scripts/check.sh` is green. Of the corpus one file is not today, for a fault of its own:
  `crossos/derive_array_fields.tcyr:137` reads `str_data(str_cat(..))` as a C string, past the end of the text. The
  gates were not run in this mode for this file.
- `poison_mode_observable.sh`, `poison_ab_differential.sh`, `fuzz_corpus_plain_and_poison.sh`,
  `heap_kept_in_globals.sh`, `freelist_thread_safe.sh` and `selfbuild_poison_scrubbed.sh` stay green. In the trial the
  32 harnesses passed `--poison` and `--poison=ab`.
- Mutants, each turning a named row red: the pages not closed, the heap rewound, the look before the reset dropped, the
  queue of length 0, the sweep not reading the queue, a wrapper's block filled, the spill chunk dropped.
- cycc is byte for byte what it was, and the seed derives it.
- The figure that has to move is the number of second owners: 3 of 3 today, 0 with the change. These may grow no more
  than in the trial (the least of 9 or 11 runs, pinned, before and after interleaved, on a busy box):

  | under poison | today | trial |
  |---|---|---|
  | `fl_alloc(100)` and `fl_free` | 178 ns | 189 ns |
  | 20 × `alloc(100)` and an `alloc_reset()` | 1.5 µs | 4.0 µs |
  | `fuzz/bayan_json.fcyr` | 3.9 s | 4.6 s |
  | `fuzz/chrono_tz.fcyr` | 0.45 s | 0.77 s |

- The guide's *Fuzzing with `--poison`*, the rows of `fl_free` and `poison_forget_all` in `docs/stdlib-reference.md`,
  and a note in `ecosystem-migration.md`: a harness that asserts a reused address, or reads old memory after
  `alloc_reset()`, now fails under `--poison`.
