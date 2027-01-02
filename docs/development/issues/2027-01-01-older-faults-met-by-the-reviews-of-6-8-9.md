# Older faults that the reviews of 6.8.9 met: a sum at top level, a sum into a pointer field, and some ways to end the compiler with signal 11

**Status:** 🟡 **OPEN** — 1 to 6 were run with 6.8.8 and with 6.8.9's tree on x86_64, 2027-01-01: both do the same. The rest is from the reviews' reports.
**Placement:** 6.8.10 (agent default, 2027-01-01: 6.8.9's list was closed when these were met)
**Discovered:** 2027-01-01, by the reviews of 6.8.9's parts and of the whole, and by its generated programs (4)
**Severity:** Medium for 1, 2 and 4 (a wrong value or a crash, with no message); low for the others
**Affects:** cycc 6.8.8 and 6.8.9, and older

## Summary

Nothing here came with 6.8.9, and no source that we know does any of it. The programs need `lib/syscalls.cyr`, `string`, `fmt` and `fnptr`, and begin with:

```cyrius
struct S { a: i64; b: i64; }
fn S_add(x: *S, y: *S): S { var t: S = S { x.a + y.a, x.b + y.b }; return t; }
fn id(p: *S): S { var t: S = S { p.a, p.b }; return t; }
```

## A wrong value or a crash, with no message

**1. At top level, `callptr(&f, p) + q` adds two numbers** in place of calling the operator function. In a function the same line is right.

```cyrius
var p0 = S { 1, 2 };
var q0 = S { 10, 20 };
var p: *S = &p0;
var q: *S = &q0;
var r: S = callptr(&id, p) + q;
fn infn(): i64 { var t: S = callptr(&id, p) + q; return t.a; }
println(r.a); println(infn());    # a number with no meaning, and 11; expected 11 twice
```

**2. `e.p = l + q;` into a pointer field keeps an address that is no struct's.** With `q: *S` the program crashes at `e.p.a`. `e.p = l + m;`, both
of them structs, copies the sum into what `e.p` points at, and gives 11.

```cyrius
struct E { p: *S; n: i64; }
fn main(): i64 {
    var l = S { 1, 2 }; var m = S { 10, 20 }; var q: *S = &m; var k = S { 5, 6 }; var kp: *S = &k;
    var e = E { kp, 9 };
    e.p = l + q;
    println(e.p.a);
    return 0;
}
```

**3. A generic takes T from an if-expression of two pointers as an i64.** `fn sz<T>(x: *T): i64 { return sizeof(T); }` gives 16 for `sz(p)` and 8
for `sz(if (c) { p } else { q })`. A generic that reads a field is refused there.

**4. In a closure an if-expression with a captured array of pointers as a branch stores an address where the struct belongs**, whichever
branch is taken. Exits **0**; 1 would be right.

```cyrius
struct S { a: i64; }
struct W { q: S; }
fn t(): i64 {
    var g = S { 3 };
    var p: *S = &g;
    var pa: *S[2];
    store64(&pa, p);
    var f = |c| { var w = W { if (c) { p } else { pa } }; return w.q.a == 3; };
    return fncall1(f, 1);
}
syscall(60, t());
```

`w.q = if ..;` and `*bp = if ..;` do the same, at 8, 16 and 24 bytes, on x86_64, aarch64, riscv64, cx and Windows, and `b = if ..;` too, with the
warning *assigning non-pointer to typed pointer*. `var b: S = if ..;`, an argument, and two pointers in the branches are right. In a function and at top level
the line is refused: *an if expression branch cannot be a vector, u128 or slice value*. Read, not tried: `_ie_wide_name` in
`src/frontend/parse/ctrl.cyr` asks of a local whether it has two words or more, and of a closure's captured name only whether it is a vector. To
refuse it there as in a function changes what compiles. To copy the struct, as `w.q = pa;` does since 6.8.9, would be the other way, in both places.

## The compiler ends with signal 11

**5. After an error that it has printed.** `return "text";` in a function that returns a struct over 16 bytes and holds another string literal:
the error is right, and then the compiler crashes.

**6. Very long names.** Seven functions whose names have 1.1 million letters, and a use of the last one. `LEXID` in `src/frontend/lex/lex.cyr` asks
whether a name begins inside the 8 MiB for names, and not whether it ends there. A few lines.

**7. Little memory** (from the reviews). A compile that runs out of memory late can end so in place of being refused by name, for most of the
compiler's `alloc` calls do not ask: under `ulimit -v` of about 275,000 to 400,000 KiB. And a self-compile under 520,000 to 542,500 KiB is refused
though it passes below that, for the heap takes 256 MiB first when it can.

## Small ones, from the reviews

- 28,000 methods on one struct take 40 s: the time grows with the square of their number.
- `cyrius capacity` does not show two limits, 64 `use` aliases and 16 `#define` names (13 of them a program's own, the compiler sets
  the others).
- The name of an `i64[N]` passed for a `p: Str` compiles and crashes.
- `show(i)` with `i: i32` runs a generic at an `i64`, so a `println(x)` in it reads a text.
- `println(p - q)` crashes where the operator's function is declared `: i64`, and so does `println((l + m).b)`: what an operator gives is no number to
  `println`, as the guide says. `println(P_sub(&p, &q))` and `var d: i64 = p - q; println(d);` print it.
- `var q: *S = mk();`, where `mk` gives an S of 8 bytes or less, warns and crashes at `q.a`.
- `getsockopt` has no name in `lib/syscalls`: `lib/net.cyr`, `lib/tls.cyr` and `lib/vani-pipewire.cyr` spell its number.
- The example in the head of `lib/vani-pipewire.cyr` uses `SND_PCM_FORMAT_S16_LE`, which only `lib/vani.cyr` has, so a copy of it does not
  compile. A comment, for vani's next release.
- `cyrius distlib` takes what an optional dependency includes as met for every user of the bundle (`cbt/commands/distlib/unit.cyr`). mabda goes
  around it with `--no-default-features`.
- `tests/gates/frontend/bound_forward_chain_scale.sh` measures time and takes the best of three runs once: on a busy machine it can be red for
  nothing. `double_pointer_pin_scale_linear.sh` measures again since 6.8.9.

## Ask

1, 2 and 4 first. Each repair gets its row, and 5 to 7 end with a message and exit 1.
