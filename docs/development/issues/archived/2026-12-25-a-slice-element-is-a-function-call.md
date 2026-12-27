# Every slice element is a function call: `s[i]` costs about twice what its check needs — RESOLVED

> ✅ **RESOLVED in v6.8.5** (placed there by the user, 2026-12-25). `s[i]`, `s[i] = v`, `s[i] OP= v` and a `for` step compare and load or store at the place of the access, and only the way out is a call; the same indexes stop, with the same text and exit 134. On a quiet pi and rv the reads take 46 to 49 % of the old time, `b[i] = 3` 65 % and 44 %, the JSON parse 92 % and 85 %. The `_slice_idx_*` fns stay in `lib/slice.cyr` (agent default a6), and one trap a fn, out of line, was not tried. Rows: `slice_element_in_place.sh`, `slice_element_in_place.tcyr`, axis 14 of `coroutine_midbody_suspend.sh`, row J of `jump_target_cap.sh`, `bench_slice.bcyr`. CHANGELOG [6.8.5].

**Status:** ✅ **RESOLVED in v6.8.5** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-25 on the 6.8.4 integration tree (`a8a28a3d1`). Tried in private copies;
nothing of it is in the tree.
**Placement:** 6.8.5 — the release after 6.8.4 (the user, 2026-12-25: "put all three speed changes in the next release")
— never 7.x.
**Discovered:** 2026-12-25, in a review of where the libraries spend their time (Blood's source was read for ideas; none
of its code is used).
**Severity:** Low — no wrong answer, only speed. A loop over a slice takes about twice the time it needs to, and a JSON
parse about a tenth more.
**Affects:** every target. A read has called a helper since 5.8.15, a store since 6.7.8.

## Summary

`s[i]` on a slice compiles to a call into `lib/slice.cyr`. The helper builds a frame, compares the index with 0 and with
`s.len`, and loads one element. The network, TLS and JSON code reads its input through slices, so it pays this for each
byte. The two compares can stand at the place of the access. Nothing a program means changes: the same indexes trap,
with the same message and exit 134.

## Reproduction

Paste it in the root of a built tree. It writes only in a temporary directory:

```sh
T=$(mktemp -d)
cat > "$T/sl.cyr" <<'E'
include "lib/alloc.cyr"
include "lib/io.cyr"
include "lib/slice.cyr"
include "lib/fmt.cyr"
include "lib/bench.cyr"
include "lib/bayan.cyr"
fn rd(p, n): i64 {                          # b[i]: a call for each element
    var b: [u8] = 0; slice_set(&b, p, n);
    var t = 0;
    for (var i = 0; i < n; i += 1) { t = t + b[i]; }
    return t;
}
fn here(p, n): i64 {                        # the same two compares, written at the place
    var b: [u8] = 0; slice_set(&b, p, n);
    var t = 0;
    for (var i = 0; i < n; i += 1) {
        if (i < 0 || i >= load64(&b + 8)) { _slice_bounds_trap(); }
        t = t + load8(load64(&b) + i);
    }
    return t;
}
fn sg(p, n): i64 {                          # a signed element
    var w: [i32] = 0; slice_set(&w, p, n);
    var t = 0;
    for (var i = 0; i < n; i += 1) { t = t + w[i]; }
    return t;
}
fn wr(p, n): i64 {                          # a store
    var b: [u8] = 0; slice_set(&b, p, n);
    for (var i = 0; i < n; i += 1) { b[i] = 3; }
    return 3 * n;
}
fn js(p): i64 {                             # 20,000 JSON records, 1.7 MB
    var rec = "{\"id\":1234,\"level\":\"INFO\",\"ms\":12.5,\"msg\":\"request handled for the user by a worker\"},";
    var k = strlen(rec);
    store8(p, 91);
    for (var i = 0; i < 20000; i += 1) { memcpy(p + 1 + i * k, rec, k); }
    store8(p + 20000 * k, 93);
    return 20000 * k + 1;
}
fn main(): i64 {
    alloc_init();
    var n = 1000000; var p = alloc(n * 4); var jp = alloc(n * 4); var jn = js(jp);
    memset(p, 3, n * 4);
    var a = 1 << 62; var b = a; var c = a; var d = a; var e = a; var r = 0; var v = 0;
    for (var k = 0; k < 20; k += 1) {
        var t = now_ns(); r = r + rd(p, n);   t = now_ns() - t; if (t < a) { a = t; }
        t = now_ns();     r = r + here(p, n); t = now_ns() - t; if (t < b) { b = t; }
        t = now_ns();     r = r + sg(p, n);   t = now_ns() - t; if (t < c) { c = t; }
        t = now_ns();     r = r + wr(p, n);   t = now_ns() - t; if (t < d) { d = t; }
        t = now_ns(); v = bayan_json_v_parse_buf(jp, jn); t = now_ns() - t; if (t < e) { e = t; }
    }
    if (r != 20 * n * (3 + 3 + 0x03030303 + 3) || bayan_json_v_arr_len(v) != 20000) { return 1; }
    print("b[i], [u8]: ", 12); print_num(a / 1000); print("  its two compares in place: ", 29); print_num(b / 1000);
    print("  w[i], [i32]: ", 15); print_num(c / 1000); print("  b[i] = 3: ", 12); print_num(d / 1000);
    print(" (ps an element)  JSON: ", 24); print_num(e / 1000); println(" us");
    return 0;
}
var e = main();
sys_exit(e);
E
build/cycc < "$T/sl.cyr" > "$T/sl" 2> "$T/err" && chmod +x "$T/sl" && "$T/sl"; echo "exit $?"; rm -r "$T"
```

On x86_64, on a busy box, pinned with `taskset -c 0-3`: the run with the least JSON time of 9. The times move with the
box's clock. Later the same day the least run said 1693, 807, 1989, 1810 and 15311. Compare the columns, not the times.

```
b[i], [u8]: 2252  its two compares in place: 1070  w[i], [i32]: 2646  b[i] = 3: 2404 (ps an element)  JSON: 20236 us
exit 0
```

## What it costs, and what a trial gained

Two trials were built from the lowering below, each in its own copy of the tree: the unsigned reads alone, then signed
reads and stores too. Instructions an element, the loop around it included. They do not depend on the load. Each is a
program with the one loop, run at n and at 2n elements, the difference divided by n. x86_64 is counted with
`perf stat -e instructions:u`, the other two as the `Trace` lines of `qemu-<arch> -one-insn-per-tb -d exec,nochain`:

| loop | x86_64 | aarch64 | riscv64 |
|---|---|---|---|
| `t = t + b[i]`, [u8] | 51 → 33 | 52 → 32 | 87 → 43 |
| `t = t + w[i]`, [i32] | 60 → 35 | 61 → 34 | 100 → 45 |
| `b[i] = 3`, [u8] | 55 → 31 | 58 → 30 | 96 → 40 |

Time on x86_64, on a busy box, the three compilers interleaved. Each cell is the least of 9 runs; the range is over four
positions of the code (NOPs put before the loops), because a loop this small moves with its position:

| the program above | today | unsigned reads in place | all in place |
|---|---|---|---|
| `b[i]`, [u8] (ns an element) | 2.20 – 2.26 | 0.96 – 0.99 | 0.98 – 0.99 |
| `w[i]`, [i32] | 2.58 – 2.67 | 2.65 – 2.67 | 1.08 – 1.34 |
| `b[i] = 3` | 2.36 – 2.42 | 2.36 – 2.42 | 0.93 – 1.07 |
| the JSON parse (ms) | 20.2 – 20.6 | 18.3 – 18.7 | 18.5 – 18.6 |

Measured again later that day, with the box's clock higher, every time was about a quarter lower and the ratios held:
`b[i]` 1.68 – 1.69 → 0.73 – 0.74, `w[i]` 1.98 – 1.99 → 0.80 – 1.01, `b[i] = 3` 1.79 – 1.81 → 0.70 – 0.80, the JSON
parse 15.2 – 15.3 → 13.8 – 13.9.

A second JSON text (20,000 records of 130 bytes) went from 24.3 – 25.5 ms to 20.3 – 21.4 ms with the unsigned reads in
place, measured the same way: the gain depends on the text. Signed reads and stores change nothing in the parse.

Size, in bytes of loaded code, all in place:

| program | x86_64 | aarch64 | riscv64 |
|---|---|---|---|
| sandhi, sigil and bayan included | +14,208 (0.79 %) | +12,368 (0.57 %) | +8,200 (0.22 %) |
| the program above, `CYRIUS_DCE=1` | +2,440 (4.9 %) | +2,056 (3.3 %) | +1,088 (1.1 %) |
| `cbt/cyrius.cyr` (its size did not move) | 0 | 0 | 0 |

The compiler's own code grew by about 1,000 bytes. **Not measured:** time on arm64 or riscv64 hardware, and both Macs.

## Root cause

- `src/frontend/parse/expr/subscript.cyr:858` `_slice_sub_read`: pushes `&s` and the index, looks up
  `_slice_idx_get_1` / `_2` / `_4` / `_8` / `_16` (881-885) and calls it (892).
- `:977` `_slice_sub_addr`: a store, `OP=` and a `for` step call `_slice_idx_addr` (986, 1008) for the address. A signed
  read, `_slice_sub_sread` (959), goes through it too.
- `lib/slice.cyr:192-230`: the helpers. `_slice_bounds_trap` (184) prints the message and exits 134.

## Proposed fix

One lowering in `subscript.cyr`, written with the emit primitives every backend has. No backend file changes. It takes
the index in the first register and leaves the element's checked address there:

```cyrius
fn _sl_at(S, li, sw): i64 {
    var tf = _FINDFN_CSTR(S, "_slice_bounds_trap", 18);
    if (tf < 0) { return 0; }
    var cp = GCP(S);
    var jt = _jie_now(S);
    EMOVR3RAX(S);                       # the index, kept
    ETESTAZ(S);
    var j1 = EJCC(S, 0x8C);             # below 0
    EFLADDR(S, li); EADDRA_IMM(S, 8); ELOAD64(S);
    EMOVCA(S);
    EMOVRA_R3(S);
    ECMPR(S);
    var j2 = EJCC(S, 0x8C);             # below s.len, signed
    EPATCH(S, j1);
    ECALLPOPS(S, 0); ECALLFIX(S, tf); ECALLCLEAN(S, 0);
    EPATCH(S, j2);
    EMOVRA_R3(S);                       # needed: cx's compare wrote its answer over r0
    if (sw == 2) { ESHLIMM(S, 1); }
    if (sw == 4) { ESHLIMM(S, 2); }
    if (sw == 8) { ESHLIMM(S, 3); }
    if (sw == 16) { ESHLIMM(S, 4); }
    EMOVCA(S);
    EFLADDR(S, li); ELOAD64(S);
    EADDR(S);
    if (GIDEP(S) == 0) { _jie_push(S, cp, jt); }   # x86: its two jump targets do not count against the cap
    return 1;
}
```

An unsigned read is this and `ELOAD8` / `16` / `32` / `64`; a 16-byte element is the address itself. A signed read, a
store, `OP=` and a `for` step take the address in `_slice_sub_addr`. The push of `&s` before the index goes away.

**The jump-target cap, x86 only.** Each access lands two jumps, and a fn may have 1,023 landings
(`src/backend/x86/jump.cyr:122-133`). Without the `_jie_push` line both trials refused a fn with 511 slice reads:
"function exceeds 1023 jump targets (x86 LASE cap) - split the function". Today it compiles, and a fn with many `if`s
gets there with fewer reads. `_jie_push` (`src/frontend/parse/fn/inline.cyr:1964`) is how the landings of an `#inline`
body are left out of the count. A third trial, the second one with these three lines, reproduces itself. It compiles
4,000 accesses in one fn, and 2,700 beside 900 `if`s with the value today's compiler gives. The programs of the size
table are the same bytes as with the second. `_jie_push` also adds the code to `_inl_bytes`, the `#inline` budget of a
fn (1940): give the slice an entry that does not (read, not run).

**What was tried.** The trials reproduce themselves, and the seed chain reaches the second and the third. With each,
the 1,014 `.tcyr` were run on x86_64 in a private process namespace: 1,008 exit 0. The other six fail there with
today's compiler too; outside it they exit 0 with today's compiler and with the second trial. A value probe (every
width, an [f64] and a 16-byte struct element, nested indexes, two reads in one call, a frame past 7,000 bytes) is right
on x86_64, `CYRIUS_IR=3`, `CYRIUS_DCE=1`, `CYRIUS_BOUNDS=1`, coverage, aarch64 and riscv64 (qemu), cx (cxvm) and Windows
(wine). With the second, nineteen probes that must trap do so with today's text on all of these. Two slices read and
stored between three `await`s give today's value on all but coverage (not run) and cx, which refuses such a fn.

**What must stay as it is** (run on today's compiler and on the trials):
- `s.len` and `s.ptr` are read after the index is evaluated. `s[shrink(&s)]` traps on the new length.
- A store's check comes before its value: `s[9] = f()` traps and `f` does not run.
- `--bounds` puts its own check in front and prints its own line. `@unsafe` turns off that one only: the slice's own
  trap stays. In a `#naked` fn a slice read compiles, and under `--bounds` it is refused by name.
- Without `lib/slice.cyr`, "slice subscript requires include …" is still said, for a read and for a store. Where the
  trap is not found, `_sl_at` emits nothing and answers 0: the caller must refuse then. The second trial still asked for
  `_slice_idx_addr` and took no notice of that 0, so with a `_slice_idx_addr` of its own and no trap a program stored at
  address `i`.
- The resets after a read (`SEXW`, `SPSC`, `SESTYPE`, `_cfo`, `_esl_mark`, 896-908). Without them `s[0] + 10` folds the
  index. `slice_read_left_operand.sh` holds them.
- An element of 12 or 24 bytes is refused by name, and so is a captured slice's subscript in a closure.

**What not to do:**
- **One unsigned compare for the two.** `slice_set` stores a negative length as it is given, and every index is below it
  unsigned. An x86_64 build with one unsigned compare read `s[0]` of a slice of length -5 and went on, where today it
  exits 134.
- **Reading the two words from their own slots** (`EFLLOAD(S, li)` and `li - 1`), shorter as it is. In a coroutine the
  words are elsewhere (`_ECORO_AGG_OFF`, `src/backend/common/runtime.cyr:1571`; `_fl_word0`,
  `src/frontend/parse/decl/gvar.cyr:389`): a slice read after an `await` crashed on x86_64, aarch64, riscv64 and
  Windows. On x86 it is wrong in a plain fn too: `s[i] + s[i + 1] + s[i + 2] + s[i + 3] + s[i + 4]` trapped in range,
  and was right with `CYRIUS_REGALLOC_PICKER_CAP=0`, so the register allocator is what it meets. `EFLADDR` is right in
  both.
- **Dropping the second `EMOVRA_R3`.** On cx the program then reads the wrong element, without a word. Every other
  target stays right, so only a run on cx shows it.
- **Removing checks that can be proved.** It is not part of this item.
- **Removing the helpers from `lib/slice.cyr`.** That is a question of its own.

**Left to do:** the real change with its rows (signed reads and stores were only tried), the mutants below, and the
hardware. Not tried: one trap for each fn, out of line, to win back some size.

**A limit that comes nearer:** on cx an access grows from about 104 bytes of bytecode to about 170, so the 4 MB code
region holds about 24,000 of them in place of 40,000. Past it the compile is refused by name, as today.

## Acceptance

- **Forms:** `s[i]`, `s[i] = v`, every `s[i] OP= v` and the `for` step make no helper call, for elements of 1, 2, 4, 8
  and 16 bytes (reads), signed, float, bool, pointer and struct. Built with `CYRIUS_COVERAGE=1`, the program that holds
  them all writes no `_slice_idx_` line (today it writes one for each helper).
- **Rows,** at every width, for a read and for a store: -1, `len`, `len - 1`, 0, an empty slice, a negative length.
  Each trap row asserts exit 134 and the text. Then: an index that shortens or moves the slice; a store out of range
  whose value has an effect; five reads of one slice in one expression; a frame past 4,096 bytes; an index that is a
  slice read itself; an element alone as a condition, zero and not zero; index 2^61 on an 8-byte element (a check made
  after the shift lets it through).
- **The cap:** a fn with 4,000 slice reads and stores, and one with 2,700 beside 900 `if`s, compile on x86_64, aarch64
  and riscv64 and give the value they give today.
- **A slice read and a slice store after an `await`,** beside axis 13 of
  `tests/gates/frontend/coroutine_midbody_suspend.sh`. No row there subscripts a slice today. (cx refuses such a fn.)
- **Targets:** x86_64 (also `CYRIUS_IR=3`, `CYRIUS_DCE=1`, `--bounds`, coverage), aarch64, riscv64, cx, Windows, both
  Macs. The whole corpus on ecb, ach, cass, pi and rv.
- **Figures:** the instructions an element fall as in the first table. The program above is timed before and after **on
  pi and on rv**, least of at least 9 runs, and the element loops take less time on both, by more than the runs differ
  among themselves. A target that gets slower is not a pass. The growth of the third table is measured again and stands
  in the CHANGELOG.
- **A bench row:** no `benches/*.bcyr` uses a slice today. Add the read, the signed read, the store and the JSON parse.
- **Mutants:** M2, M5 and M11 of `tests/data/mutants/lib_sample.txt` break a check inside a helper. With the access in
  place their tests stay green (run: all three), so `lib_mutants_killed.sh` goes red. Replace them with mutants of the
  lowering in `src/`: each compare dropped, `<` made `<=`, the compare made unsigned, the reload dropped (its killer has
  to run cx), the `_jie_push` line dropped. The gate's floor does not fall. The ledgers of `slice_signed_read.sh` (MS4),
  `slice_position_refused.sh` (M21) and `slice_read_left_operand.sh` (M4, the mark on the base that goes away) are stale
  then. Two mutants of `misread_forms_refused.sh` need `_sub_index(S);` once in each of the two fns.
- **Green as before:** the self-host, the seed chain, `slice_signed_read.sh`, `slice_position_refused.sh`,
  `slice_read_left_operand.sh`, `closure_captured_slice_fields.sh`, `net_parsers_read_through_slices.sh`,
  `bounds_mode_checked.sh`, `coroutine_midbody_suspend.sh`, `default_named_args_checked.sh`, `hot_path_call_counts.sh`,
  `misread_forms_refused.sh`.
- **Text:** the header of `lib/slice.cyr`, `docs/stdlib-reference.md:206-207`, `docs/guides/cyrius-guide.md:1091`,
  `src/common/util.cyr:1090`, `hot_path_call_counts.sh:131` and the header and row labels of
  `slice_read_trap_edges.tcyr` say that a slice element calls a helper.
