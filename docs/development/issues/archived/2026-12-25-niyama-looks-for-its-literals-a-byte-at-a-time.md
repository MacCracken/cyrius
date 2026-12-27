# niyama looks for its literals a byte at a time — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1; niyama 1.2.5, vendored byte-identical). bre, re2 and vim look for a literal's rarest byte by `memchr`, with short stretches a byte at a time, and give the same answers. On x86_64 the search below for `Zebra` takes 77 M instructions (413 M), and `line.*005` a quarter fewer; on pi and rv every row of the acceptance is inside its limit, and `[a-z]57` over `5888..` at 16 bytes is up to 11 % and 6 % slower there (agent default a5). What was built differs from the proposed shape: the rank of a byte is a table, a lead byte of UTF-8 counts as frequent, and the last 8 places are walked. The times on x86_64 were taken on a loaded box alone. Rows: niyama's `tests/literal_search.tcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-25 on the 6.8.4 integration tree (`a8a28a3d1`), x86_64 Linux. Tried in
private copies of niyama 1.2.4; nothing of it is in niyama or in the tree.
**Placement:** 6.8.5 — the release after 6.8.4 (the user, 2026-12-25: "put all three speed changes in the next release")
— never 7.x.
**Discovered:** 2026-12-25, in a review of where the libraries spend their time (the language Blood's source was read
for ideas; none of its code is used).
**Severity:** Low — every answer is right, only speed. A search for a literal that is not there takes six times what
`memchr` needs for the same bytes.
**Affects:** `lib/niyama.cyr` (niyama 1.2.4) on every target: the `bre`, `re2` and `vim` engines. Not `pcre` and not
`fuzzy`, which have neither of the two loops.

## Summary

Before a search runs, niyama tests that the subject holds every literal the pattern requires (`_nfa_lits_ok`). While
no thread is alive, it skips to the next byte a match can start with. Both walk a byte at a time, at about 1 GB/s.
`memchr` in `lib/string.cyr` does the same work a word at a time, at about 6 GB/s, and niyama does not call it.

**The obvious repair, `_mem_find` for the one and `memchr` for the other, is not enough.** It makes long scans six
times faster. It also makes a search up to 2.1 times as slow where the byte looked for is frequent, short subjects too:
` the end` begins with a space, about every fifth byte of English text. A shape that avoids nearly all of this was tried
and is below. One kind of subject stays slower with it: 3 ns, at 16 bytes.

The repair is made in niyama's own repository, as a patch release, and refolded.

## Reproduction

Paste it in the root of a built tree. It writes only in a temporary directory. It makes niyama's own fixture
(`docs/benchmarks.md` § v1.2.1 there: 300,000 lines, one search a line), then searches the whole of it for something
that is not there, then searches 16, 64 and 256 bytes. Each figure is the least of 9 rounds.

```sh
T=$(mktemp -d)
cat > "$T/skips.cyr" <<'E'
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/niyama.cyr"
include "lib/bench.cyr"

fn comp(e, p): i64 {
    if (e == 0) { return niyama_bre_compile(p); }
    if (e == 1) { return niyama_re2_compile(p); }
    return niyama_vim_compile(p);
}
fn srch(e, re, s, n): i64 {
    if (e == 0) { return niyama_bre_search_at(re, s, n, 0); }
    if (e == 1) { return niyama_re2_search_at(re, s, n, 0); }
    if (e == 2) { return niyama_vim_search_at(re, s, n, 0); }
    return _mem_find(s, n, re, strlen(re));
}
# The least time of 9 of `reps` rounds over b[0..n): one search a line, or one of the whole when `lines` is 0.
fn row(who, e, pat, b, n, lines, reps): i64 {
    var re = pat;
    if (e < 3) { re = comp(e, pat); }
    var best = 1 << 62; var hits = 0;
    for (var k = 0; k < 9; k += 1) {
        var t = now_ns();
        for (var q = 0; q < reps; q += 1) {
            hits = 0;
            var pos = 0;
            while (pos < n) {
                var len = n - pos;
                if (lines == 1) { len = memchr(b + pos, 10, n - pos); }
                if (srch(e, re, b + pos, len) >= 0) { hits += 1; }
                pos += len + 1;
            }
        }
        t = (now_ns() - t) / reps;
        if (t < best) { best = t; }
    }
    print(who, strlen(who)); print("  ", 2); print_num(n); print(" bytes  ", 8); print(pat, strlen(pat));
    print("  ", 2); print_num(hits); print(" found  ", 8); print_num(best); println(" ns");
    return 0;
}
fn fill(b, n, unit): i64 {
    var u = strlen(unit);
    for (var i = 0; i < n; i += 1) { store8(b + i, load8(unit + i % u)); }
    return 0;
}
fn main(): i64 {
    alloc_init();
    var b = alloc(16 * 1024 * 1024);
    var line = "line 000000 of the fixture text, padded out a little\n";       # niyama's fixture: 300,000 lines
    var n = 0;
    for (var i = 1; i <= 300000; i += 1) {
        memcpy(b + n, line, 53);
        var v = i;
        for (var d = 10; d > 4; d -= 1) { store8(b + n + d, 48 + v % 10); v = v / 10; }
        n += 53;
    }
    var who: i64[3]; who[0] = "bre"; who[1] = "re2"; who[2] = "vim";
    for (var e = 0; e < 3; e += 1) {
        row(who[e], e, "line.*005", b, n, 1, 1);
        row(who[e], e, "[0-9][0-9]5 of", b, n, 1, 1);
        row(who[e], e, "fixture", b, n, 1, 1);
        row(who[e], e, "Zebra", b, n, 0, 1);                                   # the first-byte skip
        row(who[e], e, "[a-z]Zebra", b, n, 0, 1);                              # the required literal
    }
    row("bre", 0, "\\(Z\\)\\1", b, n, 0, 1);                                   # bre's backreference matcher
    row("_mem_find", 3, "Zebra", b, n, 0, 1);
    for (var z = 16; z <= 256; z *= 4) {
        fill(b, z, "it was then that all of them saw the old house on the hill again. ");
        row("bre", 0, "xyz", b, z, 0, 20000);                                  # no x
        row("bre", 0, "[0-9].*zq", b, z, 0, 20000);                            # no z
        row("bre", 0, "[a-z]* the end", b, z, 0, 20000);                       # a space every fifth byte
        fill(b, z, "58");
        row("bre", 0, "[a-z]57", b, z, 0, 20000);                              # a 5 every second byte
    }
    return 0;
}
var rc = main();
sys_exit(rc);
E
build/cyrius build "$T/skips.cyr" "$T/skips"; echo "compile rc $?"
taskset -c 0-3 "$T/skips"
rm -r "$T"
```

What it printed on the tree, on a busy box (the compiler's own two lines left out). The counts are the same each time.
The times move with the load: a run on a busier box took up to twice as long.

```
compile rc 0
bre  15900000 bytes  line.*005  1899 found  32472127 ns
bre  15900000 bytes  [0-9][0-9]5 of  30000 found  50713350 ns
bre  15900000 bytes  fixture  300000 found  109493650 ns
bre  15900000 bytes  Zebra  0 found  16561451 ns
bre  15900000 bytes  [a-z]Zebra  0 found  16637905 ns
re2  15900000 bytes  line.*005  1899 found  32067841 ns
re2  15900000 bytes  [0-9][0-9]5 of  30000 found  50758994 ns
re2  15900000 bytes  fixture  300000 found  109991471 ns
re2  15900000 bytes  Zebra  0 found  16435416 ns
re2  15900000 bytes  [a-z]Zebra  0 found  16520395 ns
vim  15900000 bytes  line.*005  1899 found  31902242 ns
vim  15900000 bytes  [0-9][0-9]5 of  30000 found  50164383 ns
vim  15900000 bytes  fixture  300000 found  109469656 ns
vim  15900000 bytes  Zebra  0 found  16637183 ns
vim  15900000 bytes  [a-z]Zebra  0 found  16711602 ns
bre  15900000 bytes  \(Z\)\1  0 found  12547869 ns
_mem_find  15900000 bytes  Zebra  0 found  2618355 ns
bre  16 bytes  xyz  0 found  60 ns
bre  16 bytes  [0-9].*zq  0 found  34 ns
bre  16 bytes  [a-z]* the end  0 found  35 ns
bre  16 bytes  [a-z]57  0 found  58 ns
bre  64 bytes  xyz  0 found  137 ns
bre  64 bytes  [0-9].*zq  0 found  86 ns
bre  64 bytes  [a-z]* the end  0 found  115 ns
bre  64 bytes  [a-z]57  0 found  172 ns
bre  256 bytes  xyz  0 found  338 ns
bre  256 bytes  [0-9].*zq  0 found  305 ns
bre  256 bytes  [a-z]* the end  0 found  442 ns
bre  256 bytes  [a-z]57  0 found  574 ns
```

`Zebra` and `[a-z]Zebra` are the two loops alone: 16.5 ms, where `_mem_find` over the same bytes takes 2.6 ms.

## Root cause

Five loops: one is the literal test, four are the skip. The source is niyama's `src/` at 1.2.4 (`e9b477f`); its
`dist/niyama.cyr` is `lib/niyama.cyr` byte for byte.

| loop | niyama's source | `lib/niyama.cyr` |
|---|---|---|
| the literal test, `_nfa_lits_ok` | `src/nfa_edit.cyr:169` | 257 |
| the skip, `_bre_pike_exec` | `src/bre.cyr:1261` | 2108 |
| the skip, `_bre_bt_exec` (backreferences) | `src/bre.cyr:1591` | 2438 |
| the skip, `_re2_pike_exec` | `src/re2.cyr:1428` | 3990 |
| the skip, `_vim_pike_exec` | `src/vim.cyr:1473` | 9160 |

A step of these loops costs about 1 ns. A call of `memchr` costs about what ten steps do, and then 0.16 ns a byte.
So `memchr` wins when the next hit is far and loses when it is near.

`_mem_find` (`lib/string.cyr:761`) calls `memchr` after every byte that is not the literal's first. Where that first
byte is frequent, it makes a call every few bytes. That is why it cannot simply take the loop's place.

## Proposed fix

### What was tried

Two versions, each in a copy of niyama's source, bundled with `cyrius distlib` and put in place of `lib/niyama.cyr`.

- **Straight:** `_nfa_lits_ok` calls `_mem_find`, the four skips call `memchr`. 13 lines for 44 in the bundle.
- **Bounded:** the shape below. 96 lines for 34 in the bundle, comments included, in four source files.

The fixture table, in ms: the least of 15 runs, the versions in turn, `taskset -c 0-3`, on a busy box. The counts are
the same in all three: 1,899, 30,000 and 300,000.

| pattern | engine | today | straight | bounded |
|---|---|--:|--:|--:|
| `line.*005` | bre | 25.5 | 18.1 | 18.8 |
| | re2 | 25.0 | 17.5 | 18.4 |
| | vim | 24.8 | 17.2 | 18.2 |
| `[0-9][0-9]5 of` | bre | 39.7 | 32.0 | 33.1 |
| | re2 | 39.7 | 32.1 | 33.3 |
| | vim | 39.2 | 31.7 | 33.0 |
| `fixture` | bre | 84.5 | 86.5 | 86.3 |
| | re2 | 88.2 | 86.8 | 87.1 |
| | vim | 86.7 | 87.3 | 87.1 |

`fixture` does not move: every line holds it, and the time is the threads'. A second copy of today's niyama ran beside
them as a control and was up to 2.1 % away from the first.

That is one placement of the code. The table was taken again at six (a function of another length before the include),
today against bounded, the least of 9 runs each, on a busy box. The medians over the six: `line.*005` 24 to 27 % faster,
`[0-9][0-9]5 of` 13 to 15 %, `fixture` from 0.1 % faster to 3.4 % slower. Single placements gave 20 to 32 % faster, 7 to
24 % faster, and 9 % faster to 8 % slower.

The other rows of the program above (bre; the least of 9 runs of it, the versions in turn, on a busy box):

| subject | pattern | today | straight | bounded |
|---|---|--:|--:|--:|
| the fixture, 15.9 MB | `Zebra` | 16.3 ms | 2.6 ms | 2.7 ms |
| | `[a-z]Zebra` | 16.8 ms | 2.6 ms | 2.7 ms |
| | `\(Z\)\1` | 12.8 ms | 2.5 ms | 2.5 ms |
| 16 bytes | `xyz` | 61 ns | 49 ns | 56 ns |
| | `[0-9].*zq` | 35 ns | 30 ns | 28 ns |
| | `[a-z]* the end` | 35 ns | **48 ns** | 28 ns |
| | `[a-z]57` over `5858…` | 55 ns | **87 ns** | 48 ns |
| 64 bytes | `xyz` | 122 ns | 53 ns | 66 ns |
| | `[0-9].*zq` | 83 ns | 34 ns | 34 ns |
| | `[a-z]* the end` | 115 ns | **154 ns** | 47 ns |
| | `[a-z]57` over `5858…` | 176 ns | **313 ns** | 129 ns |
| 256 bytes | `xyz` | 341 ns | 84 ns | 100 ns |
| | `[0-9].*zq` | 310 ns | 66 ns | 68 ns |
| | `[a-z]* the end` | 448 ns | **583 ns** | 123 ns |
| | `[a-z]57` over `5858…` | 589 ns | **1,179 ns** | 441 ns |

A wider run: 14 shapes at 16, 64 and 256 bytes in three engines, 126 rows, the least of 13 runs, one placement, on a
busy box.
- Straight: up to 111 % slower where a literal's first byte is frequent, and 4 to 19 % slower where the byte the skip
  looks for is every second or fourth one (`ax` over `acac…` and `acccaccc…`).
- Bounded: 5 to 7 % slower in one shape (16 bytes, a `5` every fourth byte: 36.3 → 38.7 ns in vim). No other row is more
  than 1.7 % slower. The control was up to 9.1 % away.

**One pair of programs decides nothing at 16 bytes.** Another single pair had that shape 14 to 15 % slower, and `xyz`
over English 8 to 9 %. So today's niyama and the bounded version were built at eight placements: 8 shapes at 16 and 64
bytes in three engines, 48 rows, the least of 9 runs each, on a busy box. From one placement to the next a 16-byte row
moves by 10 % and more. The medians over the eight:
- `[a-z]57` over `5888…` at 16 bytes: 36.0 → 38.8 ns in bre, 33.3 → 36.4 in re2, 33.0 → 36.3 in vim. It is slower at
  every placement, so this loss is real: 8 to 10 %, 3 ns. At 64 bytes the same shape is 11 to 12 % faster.
- `xyz` over English at 16 bytes: 47.2 → 49.1 ns in bre (4 %), level in re2 and vim.
- No other row is more than 1.8 % slower.

niyama's own bench rows for the three engines (43 rows, the least of 15 runs, on a busy box), today against bounded:
the three `*_search_long_line_8k` rows are 73 to 75 % faster (bre: 7.2 → 2.0 µs), and re2's `dos_alt_explosion` and
`dos_nested_star` 66 and 68 %. No row is more than 4.9 % slower, compiles included. The control was up to 7.8 % away.

On a log filter the straight version is the faster of the two. re2's `ERROR.*ms=[89][0-9]{2}`, a line at a time over a
3.6 MB log, takes 15.2 ms today, 11.0 straight and 12.7 bounded (the least of 9 runs, on a busy box); a second run gave
16.1, 10.4 and 11.6. `svc-(0[0-9]|1[0-5]).*ms=[89][0-9]{2}`, which 3,249 of the lines match, was 5 % slower in the first
run and 8 % faster in the second with the bounded version: no gain is promised there.

The answers are the same in both versions. niyama's suite (1,297 assertions) and its six fuzz harnesses pass, and
2,874,425 searches of 54,433 random patterns gave the same starts, groups, errors and step counts. None of those
patterns has more than four required literals. 453,250 searches of 8,583 longer ones, where a fifth literal came up
2,773 times, gave the same answers too (bounded). The bounded version also gave x86_64's answers on aarch64 and riscv64
under qemu, on a tenth of the first set.

### The shape of the bounded version

The new functions go into `src/nfa_edit.cyr`, which the bundle holds before the engines.

**The skip** takes 16 bytes one at a time, then calls `memchr`. It is the same in all four places, but that
`_bre_bt_exec` moves its `i` where the others move `p2`. This is re2's:

```cyrius
# Nothing alive: the next match starts at a `first` byte.
# 16 bytes one at a time (a near one costs less that way
# than a call), then by memchr.
var p2 = pos;
var lim = pos + 16;
if (lim > input_len) { lim = input_len; }
while (p2 < lim) {
    if (load8(input + p2) == first) { break; }
    p2 = p2 + 1;
}
if (p2 == lim) { p2 = _nfa_next(input, p2, input_len, first); }

# The first place in s[p..len) that holds byte `c`, or `len`; `p` itself when p >= len.
fn _nfa_next(s, p, len, c): i64 {
    if (p >= len) { return p; }
    var r = memchr(s + p, c, len - p);
    if (r < 0) { return len; }
    return p + r;
}
```

**The literal test** looks for the literal's rarest byte, not its first. `_nfa_keep_lit` picks it when the pattern is
compiled, by a fixed order: the first byte of the lowest rank. It keeps the byte's place in the literal's length word,
from bit 8 up. The two places above that compare lengths (`src/nfa_edit.cyr:93` and `:96`) take `& 0xFF` of the word.

```cyrius
# How frequent byte `c` is in text, 0 rare to 3 frequent: only an order to choose by, any answer is right.
fn _nfa_byte_rank(c): i64 {
    if (c == 32 || c == 101 || c == 116 || c == 97 || c == 111) { return 3; }                # space e t a o
    if (c == 105 || c == 110 || c == 115 || c == 114 || c == 104) { return 3; }              # i n s r h
    if (c == 48 || c == 49 || c == 10) { return 2; }
    if (c >= 97 && c <= 122) {
        if (c == 106 || c == 113 || c == 120 || c == 122) { return 0; }                      # j q x z
        return 2;
    }
    if (c >= 48 && c <= 57) { return 1; }
    return 0;
}

    # the end of _nfa_keep_lit, from `var e` on
    var e = blk + 8 + slot * 24;
    var j = 0;
    var at = 0;
    var rank = 9;
    while (j < k) {
        var c = (load64(instrs + (pc + j) * 16) >> 8) & 0xFF;
        store8(e + 8 + j, c);
        var cr = _nfa_byte_rank(c);
        if (cr < rank) { rank = cr; at = j; }
        j = j + 1;
    }
    store64(e, k | (at << 8));
    return 0;
```

Then the test itself:

```cyrius
# 1 when every literal in block `blk` occurs in s[from..len), else 0. The byte looked for is the literal's rarest by
# _nfa_byte_rank, not its first: the first of ` the end` is every fifth byte of a text. memchr goes from one to the
# next. A call costs what about ten steps of a byte loop do, so after a short hop the search goes on a byte at a time
# for a stretch: twice as long after each short hop (up to 64), half as long after each far one.
fn _nfa_lits_ok(blk, s, from, len): i64 {
    var cnt = load64(blk);
    var i = 0;
    while (i < cnt) {
        var e = blk + 8 + i * 24;
        var k = load64(e);
        var at = k >> 8;                         # which byte of the literal is looked for
        k = k & 0xFF;
        var c0 = load8(e + 8 + at);
        var o = 0;                               # another one, tested before memeq is called
        if (at == 0) { o = k - 1; }
        var c1 = load8(e + 8 + o);
        var h = s + at;
        var end = len - k + 1;                   # one past the last place the literal can start
        var p = from;
        var near = 16;
        var found = 0;
        while (p < end) {
            var r = memchr(h + p, c0, end - p);
            if (r < 0) { break; }
            p = p + r;
            if (load8(s + p + o) == c1) {
                if (memeq(s + p, e + 8, k) == 1) { found = 1; break; }
            }
            p = p + 1;
            if (r >= 16) {
                if (near > 8) { near = near >> 1; }
                continue;
            }
            var lim = p + near;
            if (lim > end) { lim = end; }
            while (p < lim) {
                if (load8(h + p) == c0) {
                    if (load8(s + p + o) == c1) {
                        if (memeq(s + p, e + 8, k) == 1) { found = 1; break; }
                    }
                }
                p = p + 1;
            }
            if (found == 1) { break; }
            if (near < 64) { near = near << 1; }
        }
        if (found == 0) { return 0; }
        i = i + 1;
    }
    return 1;
}
```

It needs `memchr` alone, so niyama ties itself to no `_` name of `lib/string.cyr`. The bundle gets two new internal
names, `_nfa_next` and `_nfa_byte_rank`; nothing in `lib/` has them. The literal block keeps its size, and no public
name, error code, opcode or answer changes. niyama's ADR 0010 keeps patch releases to bug fixes with no change of
behaviour; 1.2.1, a patch, is what brought this same literal test, so this goes the same way.

### What is left

- Take the figures on a quiet box, and on **pi** and **rv**. What a call costs against a step of the loop was measured
  on x86_64 only, and the 8, the 16 and the 64 above come from it. Where pi or rv misses the acceptance, these three
  are what to change.
- The order of the bytes is a guess at text. A wrong guess costs time, never an answer.
- niyama's side of the release: 1.2.5, its pin (6.8.0 today) moved to the latest released cyrius, `docs/benchmarks.md`,
  the comment on the literal block (`src/nfa_edit.cyr:54`), and the "constant factor" entry of its roadmap. Its release
  comes first, then the refold here, with the row in `docs/ecosystem.md`.

### What not to do

- Do not put `_mem_find` in `_nfa_lits_ok`, nor `memchr` in a skip without the 16 bytes before it: the bold figures, and
  the 4 to 19 %.
- Do not let the byte-by-byte stretch only grow. A version that did was 2 to 6 % slower than today where the literal
  is ` status=500` and the text a log: a few near hits kept it in the byte loop for good.
- Do not edit `lib/niyama.cyr`. The next refold would drop it.
- Do not give `pcre` the literal test. A lookaround or a `\K` breaks the rule that every match holds the literal
  (niyama's ADR 0014).
- The lazily built DFA is not part of this. It is niyama's own roadmap item (`docs/development/roadmap.md` there, "bre /
  re2 / vim constant factor"; ADR 0014, *Alternatives considered*) and takes an ADR and a release of its own.

## Acceptance

1. **Answers.** niyama's suite and `cyrius fuzz` pass, and a differential against 1.2.4 is identical: starts, groups,
   `niyama_bre_last_error` and `niyama_bre_last_step_count`, with `from` past 0, and with a byte the pattern looks for
   just past the subject's end. At least 2 million searches. Its patterns hold literals whose rarest byte is not the
   first, two required literals at once, and more than four.
2. **A row at a guard page**, new, in niyama's `.tcyr`: a subject of 0 to 90 bytes that ends where its page does, the
   next page not readable; the hit at every place and nowhere; each engine. Each pattern runs over a filler without the
   literal's bytes, and each but `x` and `\(x\)\1` over one full of them too:
   - `x` and `xyz` for the skip, `\(x\)\1` for the one in bre's backreference matcher;
   - `[a-c]xyz`, `[a-c]exe` and `[a-c]eex` for the literal test: the rarest byte is the first, the middle, the last one.

   Today's niyama and the bounded version pass it (111,972 searches). The mutants of the bounded version it turned red:
   - a `lim` without its bound, in the skips and in the literal test; either `memchr` given 8 bytes more; the literal
     test's `memchr` given `len - p` for `end - p`, with a `p >= end` test after it. Each reads past the end: SIGSEGV;
   - either `memchr` given one byte less; `_nfa_next` answering one more; an `end` that is `at` too small. Each gives a
     wrong answer.

   The row is needed, and so are `exe` and `eex`. With a bound gone, the suite, the fuzz harnesses and the differential
   stay green. The `len - p` mutant is green in the differential too, and at a guard page with `xyz` alone.
3. **How to time.** Each version is built at six placements or more: a function of another length before the include of
   niyama. The versions run in turn, the least of at least 9 runs each, on a quiet box. A row's figure is the median
   over the placements. The straight version, timed the same way, has to fail item 5; if it passes, the timing is no
   test.
4. **The fixture table** on x86_64, counts the same, in each engine: `line.*005` at least 20 % faster, `[0-9][0-9]5 of`
   at least 10 % faster, `fixture` at most 5 % slower. `Zebra`, `[a-z]Zebra` and `\(Z\)\1` over the fixture: at least
   four times as fast.
5. **Short subjects**, at 16, 64 and 256 bytes, on x86_64, pi and rv, in each engine: no row more than 5 % slower than
   today. The rows: the four patterns of the program, and `ax` over `acac…` and over `acccaccc…` for the skip. One
   exception, because it is known: `[a-z]57` over `5888…` at 16 bytes, at most 12 % slower; at 64 and 256 it is faster.
6. **niyama's own bench** (bre, re2, vim): no row more than 5 % slower, compiles included. A row that is gets timed
   again as in item 3 before it counts.
7. **In cyrius after the refold:** `lib/niyama.cyr` is the tag's `dist/niyama.cyr` byte for byte, and these stay green:
   - `tests/tcyr/crossos/niyama_survives_alloc_reset.tcyr` and `tests/tcyr/crossos/folds_outlive_alloc_reset.tcyr`;
   - `tests/gates/toolchain/fold_namespace_collisions.sh`, `tests/gates/toolchain/distlib_deps_sidecar.sh` and
     `tests/gates/toolchain/fold_table_matches_vendored.sh`;
   - `tests/gates/platform/folds_agnos_parity.sh` and `tests/gates/codegen/cx_crossos_rows_run.sh`;
   - check.sh, and the whole corpus on the five hosts.
