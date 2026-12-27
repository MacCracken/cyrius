# Decimal text is read a digit at a time, and a wide product is built from four multiplies — RESOLVED

> ✅ **RESOLVED in v6.8.5** (the user's D1). Both steps are in: the wide multiply is one `mulh64` and its rounding carry, a byte is loaded once, and under a real length up to eight digits of the fraction come from one word. A number of 3 and 15 digits, read as a span, costs 2,119 instructions on x86_64 (2,973), 2,595 on aarch64 (3,394) and 4,560 on riscv64 (6,140), with the same bits; the eight new bench rows take 82 to 86 % of the old time on pi and 75 to 81 % on rv. The time on x86_64 was taken on a loaded box alone. Beyond the text below: the bytes in front of the digits are loaded once too, which decides the short rows, and a length of 2147483647 or more is no length. Rows: `f64_parse_eight_digits.tcyr`, `f64_parse_wide_multiply.tcyr`, `fuzz/f64_parse.fcyr`, the group U of the two bare-metal gates. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-25 on the 6.8.4 integration tree (`a8a28a3d1`), x86_64 Linux. Tried in
private copies of `lib/`; nothing of it is in the tree.
**Placement:** 6.8.5 — the release after 6.8.4 (the user, 2026-12-25: "put all three speed changes in the next release")
— never 7.x.
**Discovered:** 2026-12-25, in a review of where the libraries spend their time (the language Blood's source was read
for ideas; none of its code is used).
**Severity:** Low — every answer is right, only speed. A number of 17 or 18 digits, read as a span, takes a quarter to
two fifths longer than it needs; every other one 4 to 9 %.
**Affects:** `lib/math.cyr` on every target: `f64_parse`, `f64_parse_n`, `f64_parse_ok`, the three f32 forms, and what
reads through them: bayan's JSON and TOML, and the readers `#derive` writes.

## Summary

`_f64_parse_n` loads each digit up to three times: twice to compare it, once to take it. `_f64p_mul_hi` builds the
high half of a 64-bit product from four 32-bit multiplies, and `mulh64` is one instruction on x86_64, aarch64 and
riscv64. Two steps repair that. The first is `mulh64` and its rounding carry. The second is one load a digit, and up to
eight digits from one word where the caller gave a length. Every answer stays the same, bit for bit. No bench row reads
a number today, so nothing would show a change in either direction.

## Reproduction

Paste it in the root of a built tree. It checks the wide multiply against `_f64p_mul_hi`, then times five kinds of
number, once as a span (`f64_parse_n`) and once as a NUL-terminated string (`f64_parse`). `2.3` is two digits, a
point, three digits.

```sh
cat > dr.cyr <<'E'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"
include "lib/chrono.cyr"
include "lib/math.cyr"

const COUNT = 20000;
var seed = 88172645463325252;
fn next(): i64 {
    seed = seed ^ (seed << 13);
    seed = seed ^ (seed >> 7);
    seed = seed ^ (seed << 17);
    return seed;
}
# Pairs, of a million, where the wide multiply and its carry are not _f64p_mul_hi.
fn differ(): i64 {
    var bad = 0;
    var i = 0;
    while (i < 1000000) {
        var a = next();
        var b = next();
        if ((i & 7) == 0) { a = 0 - (a & 1); }               # 0 and all ones too
        if (mulh64(a, b) + ((a * b) >> 63) != _f64p_mul_hi(a, b)) { bad = bad + 1; }
        i = i + 1;
    }
    return bad;
}
# COUNT numbers of `a` digits, a point and `b` digits, a NUL after each: the least time of 40 passes for one number.
fn row(name, a, b, text): i64 {
    seed = 88172645463325252;
    var step = a + b + 2;
    var i = 0;
    while (i < COUNT * step) {
        var c = 48 + (next() >> 33) % 10;
        if (i % step == a) { c = 46; }
        if (i % step == step - 1) { c = 0; }
        store8(text + i, c);
        i = i + 1;
    }
    print(name, strlen(name));
    var form = 0;
    while (form < 2) {
        var best = 1 << 62;
        var mix = 0;
        var pass = 0;
        while (pass < 40) {
            mix = 0;
            i = 0;
            var t = clock_now_ns();
            if (form == 0) { while (i < COUNT) { mix = mix * 31 + f64_parse_n(text + i * step, step - 1); i = i + 1; } }
            else { while (i < COUNT) { mix = mix * 31 + f64_parse(text + i * step); i = i + 1; } }
            t = clock_now_ns() - t;
            if (t < best) { best = t; }
            pass = pass + 1;
        }
        print("  ", 2); print_num(best / COUNT); print(".", 1); print_num(best * 10 / COUNT % 10); print(" ns ", 4);
        if (form == 1) { print(" answers ", 9); fmt_hex(mix); print("\n", 1); }
        form = form + 1;
    }
    return 0;
}
fn main(): i64 {
    alloc_init();
    var text = alloc(COUNT * 24);
    print("pairs that differ: ", 19); print_num(differ()); print("\n", 1);
    print("digits    f64_parse_n  f64_parse\n", 33);
    row("1.1     ", 1, 1, text);
    row("2.3     ", 2, 3, text);
    row("2.6     ", 2, 6, text);
    row("3.15    ", 3, 15, text);
    row("1.16    ", 1, 16, text);
    return 0;
}
var r = main();
sys_exit(r);
E
build/cycc < dr.cyr > dr && chmod +x dr && taskset -c 0-3 ./dr
```

The quietest of 15 runs, on a busy box (the compiler's own note about unreachable functions is left out):

```
pairs that differ: 0
digits    f64_parse_n  f64_parse
1.1       19.9 ns   20.7 ns  answers bd311a5b84c696b3
2.3       25.8 ns   26.4 ns  answers 32a50d438e50a26b
2.6       31.8 ns   32.8 ns  answers 3acccf0b7d6b932c
3.15      107.2 ns   108.6 ns  answers 19171021eabd7589
1.16      101.4 ns   101.9 ns  answers 2330721164775d93
```

The times move with the load: busier runs gave 30 ns for 2.3 and 124 to 140 ns for 3.15. The answers do not.

## What it costs, and what the trials gained

x86_64, on a busy box, ns a number. Each figure is the least of 21 interleaved runs, then the middle one of eight
positions of the code (NOPs put before `lib/math.cyr`), because these loops move with their position. In brackets: the
eight positions. "One load" is step 1 with each digit loaded once. "Proposed" adds the words where a length is known.
"Words in both" also takes them for a NUL-terminated text.

| number | read by | today | one load | proposed | words in both |
|---|---|---|---|---|---|
| 1.1 | `f64_parse_n` | 19.9 | 18.8 | 19.2 | 19.2 |
| 1.1 | `f64_parse` | 20.4 (19.9 – 20.6) | 19.5 | 19.6 (19.4 – 19.8) | **23.4** (23.2 – 23.5) |
| 1.2 | `f64_parse_n` | 21.8 | 20.6 | 21.0 | 21.0 |
| 1.2 | `f64_parse` | 22.1 (21.9 – 22.5) | 21.1 | 21.4 (21.1 – 21.7) | **23.6** (23.4 – 23.9) |
| 2.3 | `f64_parse_n` | 25.8 | 24.0 | 24.4 | 24.4 |
| 2.3 | `f64_parse` | 26.2 | 24.6 | 24.8 | 25.6 |
| 2.6 | `f64_parse_n` | 31.9 | 29.1 | 29.8 | 29.8 |
| 2.6 | `f64_parse` | 32.4 | 29.9 | 30.2 | 26.3 |
| 3.15 | `f64_parse_n` | 109.3 (107.1 – 113.7) | 100.3 | 89.0 (86.0 – 90.0) | 88.7 |
| 3.15 | `f64_parse` | 110.4 (108.2 – 114.6) | 102.4 | 100.9 (100.1 – 104.0) | 82.2 |
| 1.16 | `f64_parse_n` | 102.1 (99.9 – 106.1) | 94.2 | 72.3 (70.3 – 74.2) | 72.5 |
| 1.16 | `f64_parse` | 102.8 (100.6 – 106.4) | 95.0 | 94.2 (92.8 – 96.9) | 73.0 |

- **Short numbers must not get slower, and that decides the shape.** Words for a NUL-terminated text make 1.1 slower by
  15 % and 1.2 by 7 %. So the proposal gives them up there, and a long NUL-terminated number gains 8 to 9 %, not 25 to
  29 %.
- The wide multiply alone gives 3 to 4 % on long numbers, less than one position differs from another. In the program
  above it gave nothing. Judge it over positions, or by instructions.

Instructions a number, today → proposed, the loop around it included. They do not depend on the load. x86_64 is counted
with `perf`, the other two with qemu:

| number | read by | x86_64 | aarch64 | riscv64 |
|---|---|---|---|---|
| 1.1 | `f64_parse_n` | 609 → 604 | 602 → **612** | 1,052 → **1,054** |
| 1.1 | `f64_parse` | 636 → 619 | 627 → 624 | 1,110 → 1,089 |
| 1.2 | `f64_parse` | 694 → 664 | 689 → 675 | 1,237 → 1,190 |
| 2.3 | `f64_parse_n` | 777 → 733 | 782 → 759 | 1,421 → 1,345 |
| 2.3 | `f64_parse` | 804 → 748 | 807 → 771 | 1,479 → 1,380 |
| 2.6 | `f64_parse` | 976 → 881 | 992 → 923 | 1,857 → 1,680 |
| 3.15 | `f64_parse_n` | 2,973 → 2,345 | 3,394 → 2,795 | 6,140 → 4,960 |
| 3.15 | `f64_parse` | 3,000 → 2,555 | 3,419 → 2,994 | 6,198 → 5,389 |

Up to 18 digits before the point cost no more either (counted on x86_64 and aarch64). arm64 and riscv64 were **not timed
on hardware**.

- On cx (cxvm on this box, least of 9), span / NUL: 2.3 from 16.9 / 17.4 to 16.9 / 17.1 us, 3.15 from 70.0 / 70.0 to
  57.2 / 61.7 us.
- A JSON array of 20,000 numbers through bayan's tree, ns an element, least of 13 at one position: 3.15 from 253 to
  213, 2.3 from 116 to 111.
- Size with `CYRIUS_DCE=1`: a program that calls `f64_parse` grows by 56 bytes on x86_64 and by 64 on aarch64 and
  riscv64. One that includes `lib/math.cyr` and reads no number keeps its size (8,688 bytes on x86_64). cx drops
  nothing: +1,264 bytes.

## Root cause

- `lib/math.cyr:2086-2087` (the integer digits) and `:2101-2102` (the fraction): `load8(s + i)` in both compares, and
  again for the digit. In a profile of 3.15 numbers `_f64_parse_n` is 36 to 39 % of the time.
- `lib/math.cyr:1642` `_f64p_mul_hi`: four multiplies and sixteen masks and shifts. `_f64p_approx` calls it once or
  twice (1752, 1763) for a number that the fast first tier does not decide, one past 15 digits for example: 6 to 7 % of
  the profile. The same file uses `mulh64` at 1091.
- `mulh64` is the unsigned high half on every backend: `EMULH` in `src/backend/x86/emit.cyr:598`,
  `aarch64/emit.cyr:278`, `riscv64/emit.cyr:251` and `cx/emit.cyr:2093`. PE and Mach-O use the x86 and aarch64 ones.
- `benches/bench_float.bcyr` has twelve rows and none reads a number.

**bayan is not concerned.** It has had no reader of its own since 1.5.14: `bayan_f64_parse` (`lib/bayan.cyr:5314`)
looks for a NaN or an infinity and calls `f64_parse_n` (5327); its JSON tree (8253) and TOML tree (11620) end there
too, with a length. So they gain with no fold release. What `state.md` says bayan could hand over is the *writing* of
floats. That side has a copy of the four multiplies, `_d_mul_hi` (5066, three calls a number). It can take the same
line, in bayan's source and in a release of bayan's own. It is not part of this item.

## Proposed fix

**Step 1**, alone in its commit:

```cyrius
fn _f64p_mul_hi(a, b): i64 { return mulh64(a, b) + ((a * b) >> 63); }
```

The old body adds 2^31 to bits 32 to 63 of the product, so it carries exactly when bit 63 is set: the two are equal for
every pair. A million pairs on x86_64, aarch64, riscv64 (qemu), cx and Windows (wine) agree. `_F64P_MASK32`
(`lib/math.cyr:1574`) has no other reader and goes with the old body.

**Step 2a**, one load and one compare a digit, in both digit loops. The integer loop becomes:

```cyrius
    while (i < n) {
        var d = load8(s + i) ^ 48;               # 0 to 9 for a digit and for no other byte
        if (d > 9) { break; }
```

and the fraction's the same with `d2`. The rest of both loops stays as it is. This and step 1 are the column "one load":
no row is slower on any target counted, and it needs no word.

**Step 2b**, the words. Before `_f64_parse_n`:

```cyrius
var _F64P_TEN: i64[9] = { 1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000 };

# The run of digits at p, eight at most: their count in the top byte, their value below it. 0: no digit there.
# The eight bytes are the caller's: no page test.
fn _f64p_upto8(p): i64 {
    var v = 0;
    #ifdef CYRIUS_ARCH_X86
    v = load64(p);
    #endif
    #ifdef CYRIUS_TARGET_CX
    v = load64(p);
    #endif
    #ifndef CYRIUS_ARCH_X86
    #ifndef CYRIUS_TARGET_CX
    var a = p & (0 - 8);                     # aligned words only: lib/string.cyr's rule
    var s = (p & 7) << 3;
    v = load64(a) >> s;
    if (s != 0) { v = v | (load64(a + 8) << (64 - s)); }
    #endif
    #endif
    # z: 0 in the byte of every digit up to the first byte that is none
    var z = (v & 0xF0F0F0F0F0F0F0F0) | (((v + 0x0606060606060606) & 0xF0F0F0F0F0F0F0F0) >> 4);
    z = z ^ 0x3333333333333333;
    v = v - 0x3030303030303030;
    var k = 8;
    if (z != 0) {
        k = 0;
        while ((z & 0xFF) == 0) { z = z >> 8; k = k + 1; }
        if (k == 0) { return 0; }
        v = v << (64 - (k << 3));            # zeros in front of the k digits
    }
    v = v * 10 + (v >> 8);
    v = (v & 0x000000FF000000FF) * 0x000F424000000064 + ((v >> 16) & 0x000000FF000000FF) * 0x0000271000000001;
    return (k << 56) | (v >> 32);
}
```

and in `_f64_parse_n`, after the point and before the fraction's own loop:

```cyrius
        if (n != 2147483647) {                   # a length the caller knows: the eight bytes are the text's own
            if (W == 0) { while (i < n && load8(s + i) == 48) { dexp = dexp - 1; seen = 1; i = i + 1; } }
            while (ndig <= 11 && i + 8 <= n) {
                var run = _f64p_upto8(s + i);
                var k = run >> 56;
                if (k == 0) { break; }
                W = W * _F64P_TEN[k] + (run & 0xFFFFFFFF);
                ndig = ndig + k;
                dexp = dexp - k;
                seen = 1;
                i = i + k;
                if (k < 8) { break; }
            }
        }
```

2147483647 is the length that means "up to the NUL": `f64_parse`, `f32_parse`, `bayan_f64_from_json` and the `#derive`
readers pass it (`src/frontend/lex/pp/serialize.cyr:1854`). For any other length `i + 8 <= n` keeps the eight bytes
inside the text. On aarch64 and riscv64 the two aligned words hold a byte of the text each, so no page is new there
either. Both digit loops stay behind it, for what is left.

**What was tried on it** (`trial_where_n_is_known.diff` and the probes are in `~/.cache/c6/685_open/probe_decimal/`).
60,000 random texts (cut short, damaged, at every place in a word and in a page) gave the same bits from the f64 forms
and the f32 one, before and after, on x86_64, aarch64, riscv64, cx and Windows. `fuzz/f64_parse.fcyr` prints the same
digest, 5514483229775186715, before and after on x86_64, aarch64, riscv64 and Windows. It puts each text against a
closed page, but not on Windows, where it says that the host closes none. The six `.tcyr` files named in the acceptance
pass on x86_64, aarch64, riscv64 and cx; `fuzz_corpus_plain_and_poison.sh` and the two rustc oracles pass on x86_64.
**Not run:** both Macs, any arm64 or riscv64 hardware, a real Windows, and the fuzz harness on cx (1,000 of its cases
did not end in 50 seconds).

**What not to do:**
- **Words for a NUL-terminated text.** That was the first trial (`trial.diff`, the last column): a word is loaded,
  turned into a number and mostly thrown away. 1.1 goes from 636 to 776 instructions on x86_64, from 627 to 851 on
  aarch64 and from 1,110 to 1,521 on riscv64. It also needs a page test, since the length protects nothing there:
  without it `derive_from_json_str_unterminated.tcyr` crashes and the fuzz harness fails in case 1.
- **Looking first whether enough digits follow.** With four byte tests before the word, a NUL-terminated 1.1 still
  takes 21.3 ns against 20.4 today. Four digits one at a time before the word move the loss to other lengths: 1.4 goes
  from 808 to 886 instructions, 2.6 from 976 to 1,043. If a real program's profile shows long NUL-terminated numbers,
  start from these figures.
- **Eight digits or nothing.** It throws the same word away: 2.3 went from 26.9 to 28.9 ns and 2.6 from 32.9 to 35.6.
- **Words in the integer part too.** Beside those in the fraction they took 2.3 to 31.0 ns, and no row timed got faster.
- **`strlen` first, to have a real length.** The `#derive` readers call in the middle of a document, so each number
  would walk the rest of it.
- **An unaligned load on aarch64 or riscv64.** `lib/string.cyr:51` has the rule: x86 and cx alone. On Linux and macOS
  such a load works, so no `.tcyr` file and no fuzz case sees it (run: the fuzz digest is the same). A kernel image with
  its MMU off faults on it (run: `kernel_words_aligned.cyr` writes `U01234567` with the code above and stops at `U0`
  with `load64(p)`).
- **Dropping the carry.** No test sees it (run: every file and the fuzz digest stay the same), because the window of 16
  units around a rounding boundary hides it. The error bound written above `_F64P_WINDOW` counts on a rounded product.

**Eisel-Lemire is not part of this.** It would take the place of `_f64p_approx`, with a table of 651 powers of ten:
10.4 KB at two words each, 5.2 KB at one, where today's table is 696 bytes. Its time comes when a real document's
profile, taken after these two steps, shows `_f64p_approx` and what it calls as a large share of the whole program.
The review found no such document.

## Acceptance

- **Bench rows first,** in `benches/bench_float.bcyr`, before either step, so that they have a "before":
  `float/f64_parse_n_2`, `_5`, `_8`, `_18` and `float/f64_parse_2`, `_5`, `_8`, `_18`, for numbers of 1.1, 2.3, 2.6
  and 3.15 digits. Each walks 1,024 texts and checks the sum of the answers, as `_walk_row` does. The sums come from
  Python's `float()`, not from this parser. `bench_float_with_number_rows.bcyr` in the probe directory is a draft that
  runs.
- **Figures on x86_64,** in those rows, least of at least 9 pinned runs, then the middle one of eight positions of the
  code: `f64_parse_n_18` at most 90 % of today's time (the trial 85 %), `f64_parse_18` at most 95 % (91 %), and no 2-,
  5- or 8-digit row above today (92 to 96 %). A row holds the harness's call too, so it moves less than the table.
- **Instructions on x86_64,** where the load does not count: no row of the table above today's, 3.15 at most 2,400 as a
  span and 2,600 with a NUL.
- **Figures on pi and on rv:** the same rows, before and after. The 18-digit rows get faster, no short row gets slower.
  The two bold cells are the ones to watch. If a span of 1.1 is slower there, that architecture leaves step 2b out and
  keeps the other two: 585 instructions on aarch64 and 1,011 on riscv64. The same for cx.
- **The multiply has its own row,** in `tests/tcyr/crossos/`: `_f64p_mul_hi` against the four multiplies written out
  in the test, on the edges (0, 1, 2^32 - 1, 2^32, 2^63, all ones) and on random pairs. The program above cannot be
  that row: after step 1 it compares the line with itself.
- **New rows for step 2,** both forms, against bits from Python's `float()`, never against the other form alone: 0 to 20
  fraction digits at each of the eight places in a word; 10, 11, 12 and 19 digits before the word begins; a text that
  ends at a closed page; zeros after the point; every byte that is no digit at each place of the word.
- **No unaligned word:** a group for `_f64p_upto8`, at each of the eight places, in
  `tests/fixtures/mem_chunks_kernel.cyr`, which `mem_chunks_bare_metal_aarch64.sh` and `_riscv64.sh` boot. Only the
  aarch64 one can see the fault. Both compare the whole line, so both wanted lines change.
- **The answers:** the digest of `fuzz/f64_parse.fcyr` is the same before and after, on every target that runs it.
  `f64_parse_rounding.tcyr`, `f64_parse_correctly_rounded.tcyr`, `f32_parse_correctly_rounded.tcyr`,
  `float_parse_ok_gate.tcyr`, `f64_json_roundtrip.tcyr` and `derive_from_json_str_unterminated.tcyr` stay green.
- **Targets:** ecb, ach, cass, pi and rv, and cx. No runner takes a file of `tests/tcyr/crossos/` to cxvm by itself:
  the new rows and `f64_parse_correctly_rounded.tcyr` get a line in `cx_crossos_rows_run.sh`.
- **Mutants,** declared, not only run once. In `fuzz_corpus_plain_and_poison.sh`: the test for 2147483647 made always
  true, `ndig <= 11` made 12, `i + 8 <= n` dropped (the fuzz harness kills all three, run). In a list of
  `tests/data/mutants/`: the carry dropped, which only the new multiply row can kill; `lib_mutants_killed.sh`'s floor
  goes up with it. In `mem_chunks_bare_metal_aarch64.sh`: `load64(p)` on every architecture. The four `f64_` mutants of
  the fuzz gate still find their text and still die (run).
- **Green as before:** `fuzz_corpus_plain_and_poison.sh`, `f32_parse_rustc_oracle.sh`,
  `float_shortest_rustc_oracle.sh`, `bench_rows_pass_and_check.sh`.
- **Text:** the comment above `_f64p_mul_hi` describes the 32-bit pieces and changes with step 1. The one above
  `f64_parse` ("never reads past" the NUL) stays true. The one above `f64_parse_n` says the bytes after the span "are
  never read": on aarch64 and riscv64 the aligned word that holds the span's last byte is read whole, so it becomes
  "never used".
