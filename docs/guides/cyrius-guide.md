# Cyrius Language Guide

> The complete reference for writing Cyrius programs and kernels.

## Quick Start

```cyrius
# hello.cyr
fn main(): i64 { return 42; }
```

```sh
cyrius build hello.cyr build/hello           # Compile (resolves deps from cyrius.cyml)
./build/hello; echo $?                       # Run → 42
```

A version in parentheses, `(6.7.8)`, is the release that brought the feature: a project that pins an older one does not
have it. What changed for code that compiled before is in the [CHANGELOG](../../CHANGELOG.md) and in
[`ecosystem-migration.md`](../development/ecosystem-migration.md), release by release.

## Types

The core type is the 64-bit integer (`i64`). There is no separate pointer type at the value level
([ADR-002](../adr/002-everything-is-i64.md)). A type annotation is optional, and an `i64` one changes no code: it only
marks the name as a declared scalar, which forming a [`dyn`](#trait-objects-dyn-678) from it needs.

```
var x = 42;
var y: i64 = 42;      # Same thing — an i64 annotation is documentation
```

The other annotations carry meaning:

- A **narrow integer** variable (`i8`..`i32`, `u8`..`u32`) is stored at its width and read sign-extended (`iN`) or
  zero-extended (`uN`), in a fn and at top level. (The widths of a struct's fields are in
  [Field types](#field-types-v6610).)
- An **`f64` / `f32`** makes arithmetic on the name float.
- A **`*T`** steps `sizeof(T)` and takes `p[i]`.
- A **`bool`** checks every write into it.
- A **struct type** is checked on copies and arguments.

See [Type names](#type-names-6616) and the sections that it points to.

`i64` is the core, not the only type. Math code has the scalar floats `f64` / `f32` and the SIMD vector types (`f64v2` /
`f64v4`, `f32v4` / `f32v8` and the integer vectors), backed by builtins: SSE2 / AVX2 / NEON, and lane by lane on riscv64
and cx (`lib/math.cyr`, `lib/simd.cyr`). They are bit patterns: an integer becomes a float with `f64_from` and comes
back with `f64_to` (`f32_from` / `f32_to` for `f32`), never by itself. See [SIMD Vectors](#simd-vectors) for the types,
the builtins and how a program asks what the CPU has.

## Number Literals

An integer literal is written in one of three bases. Underscores (`_`) may stand between digits in any base and are
ignored:

```
var dec = 1_000_000;    # decimal
var hex = 0x1ED;        # hexadecimal (0x prefix)        → 493
var oct = 0o755;        # octal (0o prefix, base-8)      → 493
var perms = 0o644;      # common Unix file-mode form     → 420
```

An octal literal has the digits `0`–`7`; an `8` or a `9` ends it. There is no binary form (`0b`).

An integer literal must fit in 64 bits: one of 2^64 or more, in any base, is a compile error
(`integer literal does not fit in 64 bits`; before 6.6.10 it wrapped silently). 2^63 … 2^64 − 1 is accepted and reads as
the negative i64 with those bits: `0xFFFFFFFFFFFFFFFF` is -1.

A decimal literal with a fraction (`3.14`) is an `f64`. Its value is the **correctly rounded** binary64 of the digits as
written: round-half-even, any number of digits, subnormals, +inf past about 1.8e308. (Before 6.6.10 a literal with more
than 18 fraction digits was silent garbage, and one with 16 to 18 could be 1 ulp off.) There is no exponent form: spell
a small constant out (`0.000000001`). `1e-14`, `1.5e3`, `2E+3` and `1.e5` are one error each, at the literal:
`exponent notation is not supported in literals - write the value positionally (1e-14 is 0.00000000000001)`.

### What the compiler sees as a float

The compiler knows that a value is a float when it is

- a float literal, or arithmetic on f64 constants;
- a name, a parameter, a struct or union field, or an element declared `f64` / `f32`;
- a call of a fn or method declared `: f64` / `: f32`;
- the result of a float builtin (`f64_sqrt`, `f64_add`, `f64_sin`, `f32_from`, …), as an operand of `+ - * /` and of
  unary minus, on either side, in parentheses or not, whatever its arguments were typed (before 6.6.10 it was an integer
  there).

**An untyped `var` takes a float's type from a copy or a call, and from nothing else:**

| Declaration | `x` is |
|---|---|
| `var x = y;` with `y` a declared float: a name, a field or a chain (`p.y`, `o.i.x`), an element `a[i]` or `*p` through a `*f64` (6.7.23) | that float type |
| `var x = f();`, `var x = p.area();`, `var x = mk(1).area();`, with a declared float result | that float type |
| `var x = f() * 2.0;`, a float-returning call first and a float result | `f64` |
| `var c = f() < 1.0;`, `var c = f() > 0.1 && k == 1;` | an integer, 0 or 1 |
| `var c = 1.5;`, `var z = 0.0;`, `var x = f64_sqrt(u);`, `var t = p.y * 2.0;` | an untyped word that holds the bits |

Parentheses around the call change nothing. An untyped global takes its type the same way, wherever at top level it
stands, and so does each name of a destructure (`var a, b = mm3(1.5);` with `fn mm3(x: f64): (f64, i64)`).

⚠ The last row is the one to remember: declare such a variable `: f64`, or its arithmetic is integer arithmetic on the
bits.

### Unary minus

`-x` on a float flips its **sign bit**: `-1.5` is -1.5, `-0.0` is negative zero, and `-f64_sqrt(v)`, `-(f64_exp(v))` and
`-p.x` negate exactly. On any other value `-` is integer negation, so negating an untyped variable that holds a float is
wrong, and warns: `unary minus on an untyped variable holding a float is integer negation (declare it f64)`
(`(declare it f32)` for one that holds an `f32`). `-c` of 1.5 is -3.0, `-z` of 0.0 is +0. Declare the variable `: f64`,
or write `f64_neg(v)`. The warning covers a closure's capture too.

The judgement follows the last plain assignment that the compiler READ, in source order, not the one that runs last:
after `var g = 0; g = 1.5;` a `-g` warns, after `var h = 1.5; h = 7;` a `-h` does not. A compound assignment (`h += 1`)
does not change it.

### Binary operators and floats

**`+ - * /` are typed by their LEFT operand.** `0 - 1.5` is an INTEGER subtraction of 1.5's bits (it is -3.0), and
`2 * x` with `x: f64` multiplies x's bits. Write a float on the left: `0.0 - x`, `2.0 * x`, or just `-x`.

A mix of kinds compiles, for an untyped word that holds a float is legal (ADR-002), and **warns**:

| Left | Right | Warning |
|---|---|---|
| `f64` | not an `f64` | `f64 arithmetic with a non-f64 right operand` |
| `f64` | `f32` | `f64 arithmetic with an f32 right operand` |
| `f32` | not an `f32` | `f32 arithmetic with a non-f32 right operand` |
| integer | `f64` / `f32` | `integer arithmetic with an f64 right operand` / `.. an f32 ..` |
| a comparison of two kinds | | `comparison mixes f64 and integer operands` (`f32 and integer`, `f64 and f32`) |

- One mix warns once, however far its result is carried. A comparison `x < 0` of a float with 0 is exact and silent.
- An `f32` operator takes the LOW 32 BITS of its right operand: with `x: f32` and `d: f64` holding 2.0, `x * d` is 0.
  Write `x * f32_from(d)`, or `d + f32_to(x)` for an f64 result.
- `%` and `%=` have no float form: they give the integer remainder of the bits, and warn naming `f64_fmod` / `f32_fmod`
  (`lib/math.cyr`).
- A comparison, `&&` / `||`, `& | ^ % << >> >>>` and the saturating and checked operators (`+| +? -| -? *| *?`) give an
  INTEGER, whatever their operands: `(n < x) * 3` is 3. Only `+ - * /` keep a float right operand's type.

`CYRIUS_TYPE_CHECK=0` silences these warnings and those of the next sections.

**A float builtin's result in a comparison.** A comparison is typed by its left operand, and there a float builtin's
result counts as a float only when its LAST argument is a float of the result's type, a typed one or a literal
(`f64_floor(w) < e` with `w: f64`, `f64_neg(1.0) < f64_neg(2.0)`), and always for `f64_from` and `f32_to`. Otherwise the
bits are compared as integers: with untyped `a` and `b`, `f64_neg(a) < f64_neg(b)` is wrong for negative values, and
`f32_from(0.5) < x` with `x: f32` is an integer compare (it warns). Bind the result first (`var n: f64 = f64_neg(z);`),
or compare with `f64_lt` / `f64_gt` / `f64_eq` / `f64_le` / `f64_ge`. For the integer ulp distance of two results, go
through an untyped variable: `var a = f64_atan(x); d = a - b;`. (Pinned by
`tests/tcyr/crossos/f64_builtin_result_typing.tcyr`.)

**Compound assignment** follows the same rules: `x += y`, `-=`, `*=`, `/=` on a float variable, field or element are
float operations and warn as `x = x + y` does (`t += 1` on an `f64` warns: write `t += 1.0`). The other compound
operators are integer operations on any place. See [Compound assignment](#compound-assignment-every-lvalue-675).

**A truth test of a float tests its bits.** A bare condition (`if (x)`, `while`, a `for` condition, an if-expression's),
an operand of `&&` / `||` and `!x` test the value's 64-bit word for zero. `-0.0` is therefore true, and it warns:
`a truth test of a float tests its bits (-0.0 is true) - compare with 0.0`. Write `x != 0.0`, or `x == 0.0` for `!x`.

### An integer in a float slot

An integer CONSTANT stored into an `f64` / `f32` keeps its integer bits, a tiny subnormal, and **warns**:
`an integer stored into an f64/f32 slot keeps its integer bits`. It is the same in a declaration (`var t: f64 = 1;`), an
assignment, a field, a struct literal, an array list, an argument (`f(3)`, a method's, an operator fn's right operand, a
float builtin's: `f64_sqrt(4)` takes the root of 4's bits) and a returned value. Write `1.0`, or `f64_from(n)` for a
run-time integer. Not judged:

- `0`, whose bits are 0.0;
- for an `f64`, a hex bit pattern of 2^52 or more (`0x3FF0000000000000` is 1.0 on purpose), one with the sign bit set
  too;
- for an `f32`, a binary32 infinity or NaN pattern (`0x7F800000`, `0x7FC00000`, `0xFF800000`), which no literal spells.
  Every other integer constant warns there, `0x3F800000` too: write `1.0`;
- a run-time untyped value (`var x: f64 = load64(p);`), the usual way to read a stored float.

### `f64` into `f32` and back

- **An f64 stored into an `f32` rounds** to the nearest `f32`, ties to even, as `f32_from` does (6.7.6): in a
  declaration, an assignment, a `for` init or step, a field, an element, a struct literal, an argument and a `return`.
- **A decimal literal stored into an `f32` is the `f32` nearest that decimal**, rounded once (6.7.23):
  `var x: f32 = 1.0000000596046448;` is `0x3F800001`, where rounding through an f64 gives `0x3F800000`. The literal may
  be negated, in parentheses, the name of a `const` that is one literal, or a branch of an if-expression. Arithmetic on
  literals and `f32_from(v)` round the f64 that they have.
- **An `f32` stored into an `f64` is widened exactly** (6.7.23), at the same places and as an f64 builtin's argument:
  `f64_sqrt(x)` is the root of x. `var n: i64 = x;` and an untyped word take the bits. An operator does not widen:
  `d + x` mixes the two and warns.
- **A float literal beside an `f32` is an `f32`** (6.7.23): `x * 2.0`, `2.0 * x`, `x < 0.5`, `x *= 2.0`, `x - -0.5` and
  `x * K` with an f64 `const K` are f32 operations. Only ONE literal is converted: arithmetic on literals alone is an
  f64, so `x * (0.5 + 0.25)` mixes and warns. Name it: `const C = 0.5 + 0.25;`, then `x * C`.
- **`: f32` is a return type** wherever `: f64` is (6.7.23). The value travels in an f64's return register: `xmm0` on
  the x86 family, `x0` on aarch64 and `a0` on riscv64, which is not the C convention on those two.

## Variables

```
var x = 10;            # Global or local (context-dependent)
var buf[256];          # Bare array — see byte-vs-slot note below
var slots: i64[256];   # Element-typed array — 256 i64 SLOTS (2048 bytes), anywhere
slots[3] = 7;          # Subscript: an element-typed array, a *T or a slice (see Subscripts)
x = x + 1;             # Reassignment
```

**A `var` in a fn binds its name after its initializer.** A use of the name inside its own initializer reads the binding
around it: an enclosing block's local, a parameter, a global, a closure's capture (6.8.1).

```
struct P3 { x; y; z; }
fn mk2(l: P3): P3 { var r: P3 = P3 { l.x + 5, l.y, l.z }; return r; }
fn f(c: i64): i64 {
    var l: P3 = P3 { 1, 2, 3 };
    if (c) { var l: P3 = mk2(l); return l.x; }    # mk2 is passed the outer l; the return reads the new one
    return l.x;
}
```

With no binding around it the use is refused, *undefined variable 'l'*. A declaration in a loop's body is a new variable
on each pass, so `while (..) { var l: P3 = step(l); .. }` steps the outer `l` every time, never the last pass's. To
carry a value from pass to pass, declare it before the loop and assign it (`l = step(l);`).

### Type names (6.6.16)

Every place that names a type reads it from one vocabulary and matches the **whole** name: a `var` annotation, `*T`,
`[T]` / `slice<T>`, a parameter, a return type, an element of a multi-value return, a struct field, an array element,
`sizeof(T)` and `#assert sizeof(T)`.

| Name | `sizeof` | Notes |
|------|----------|-------|
| `i8` `i16` `i32` `i64` | 1 / 2 / 4 / 8 | |
| `u8` `u16` `u32` `u64` | 1 / 2 / 4 / 8 | |
| `u128` | 16 | not a parameter, return or field type yet: see [`u128` arithmetic](#u128-arithmetic) |
| `f32` / `f64` | 4 / 8 | |
| `bool`, `cstring`, `Result`, `Option`, `Tagged`, an enum | 8 | an enum may be declared on either side |
| `Vec` / `Vec<T>` | 8 | a `vec_new()` handle; `T` is checked (below) |
| a vector type (`f64v2` … `u64v2`, `f64v4`, `f32v8`) | 16 / 32 | |
| a struct or union (`Pt`) | its size | a struct **named** like a scalar (`u8pair`) is the struct |
| a type parameter in scope (`T`) | its argument's size | |
| a tuple `(i64, f64)` (6.7.7) | — | 8 bytes per element; a `var`, a parameter, a struct field and a multi-value return take it, `sizeof((..))` is refused. See [Tuples](#tuples) |
| `dyn Tr` (6.7.8) | — | two opaque words, wherever a struct type goes after a `:`; `sizeof(dyn Tr)` is refused. See [Trait objects](#trait-objects-dyn-678) |
| a pointer `*T`, `**T`, `*fn( .. )`, a bare `*fn` | 8 | whatever `T` is, and `T` is still checked: `sizeof(*Nope)` is *unknown type 'Nope' in sizeof* |

`var a: T[N]` reserves exactly `N * sizeof(T)`. Inside a generic fn's instance a type parameter IS its argument: in
`g<f64>`, `var y: T` and a parameter `x: T` are `f64`s, a `: T` return is an `f64` at every call and `var a: T[N]` holds
`f64`s; in `g<i8>`, `var y: T` sign-extends like any `i8`.

**A name that is not a type is an error that names it** — `unknown type 'Nope' for variable 'a'`,
`... for parameter 'x'`, `... as a fn return type`, `... in sizeof` — and a name that only starts like one gets a hint
(`'i8x' is not 'i8' - a type name must match whole`). It is reported once: later uses of that variable (`x.a`, `x.m()`)
add nothing. `.field` on a value that is no struct, a scalar or a `*i64`, is *no struct type in scope for 'g'*.
`cyrius lint` (`--syntax-only`) resolves no type names, so it does not report these.

**A type that is no type** — a number, an operator, a string, nothing — is an error at that token, for a parameter and a
variable alike, and `cyrius lint` reports it: `fn f(a: 5)` is `expected a type for parameter 'a', got number 5`,
`var b: 1 = 0;` is `expected a type for variable 'b', got number 1`, and `var b: = 0;` is `... got '='`.

**The names of the library's types need no `include` in a parameter**: `Str`, `cstring`, `Result`, `Option` and
`Tagged`. A program may declare a struct of its own under one of the last four names, or under a vector type's; the name
is then that struct, passed by value as any other. `Str` stays the library's handle by name.

A file of `lib/`, the stdlib's or a dependency's, that uses the name `cstring` beside a program with its own
`struct cstring` (or union, or enum) is read by what the file shows (6.8.5):

- It means the program's struct where the file declares it, writes a literal of it or an `impl` for it, names one of its
  fields in `offsetof`, or reads a field or calls a method on a value of it.
- Else it means the built-in string, in the whole file, where the file takes one by value (`strlen(s: cstring)`), stores
  a string literal in one, or returns a literal, a load or an untyped name as one. A file that derives `Serialize` or
  `Debug` with such a field means the string too.
- A file that shows neither (it only says `sizeof(cstring)`) reads the struct.

**A return type** is a struct, `i8`..`i64`, `f64`, `f32`, `bool`, a vector type, `Result`, `Option`, `Tagged`,
`cstring`, a pointer `*T`, a multi-value `(T1, T2)` / `(T1, T2, T3)` ([Multi-Return](#multi-return)), `dyn Tr`, or a
generic fn's first or second type parameter. Any other is refused by name: `fn f(): u8`, `: u64` and an enum are
`type 'u8' cannot be a fn return type`, with a note that lists the whole set. Return an `i64`.

**A fn-pointer type** `*fn(i64): i64`, a bare `*fn` or a `**fn( .. )`, is one 8-byte word (6.7.17). It is the type of a
parameter, a local, a global, a struct or union field and a slice element, and not of a return: that is *a fn-pointer
type `*fn( .. )` cannot be a fn return type*. The names inside it are checked; a call does not check the fn that it is
given against them.

```
struct H { cb: *fn(i64): i64; k; }     # 16 bytes
fn f(x): i64 { return x; }
var c: *fn(i64): i64 = &f;
var G: *fn = 0;
```

**`Vec<T>` declares the 8-byte word that `Vec` does, and its `T` is checked** in every position that takes a type
(6.7.11). `T` is a struct or union, an integer or float, `bool`, `cstring`, `Result` / `Option` / `Tagged`, an enum,
`Vec` (a nested `Vec<..>` is read the same way) or a type parameter in scope. Everything else is refused by name: an
unknown name (`unknown type 'Nope' as the Vec element of 'v'`), a tuple, a vector type, a slice, `u128`, a pointer
(`Vec<*Pt>`), a token that is no type (`expected a Vec element type for 'v', got number 1`) and a second argument. An
element's own `<..>` is read as that type's annotation reads it: `Vec<Box<nosuch>>` is *unknown type 'nosuch' as a type
argument*, and `Vec<bool<i64>>` is *'bool' takes no type arguments*.

**A parameter's type is read whole**: any number of `*`, then a tuple, `*fn( .. )` with an optional `: T`, or a name
with its `<..>` — `fn f(p: **i64)`, `fn g(p: ***Pt)`, `fn ap(cb: *fn(i64): i64, x)`. A trait member's signature has the
same grammar.

### Arrays: byte vs slot sizing (v6.2.1)

`var a: T[N]` declares a fixed array of **N elements of type T**. It is the recommended form: its size is
`N * sizeof(T)` rounded up to 8, in a function and at top level alike.

| Spelling          | Reserved bytes      | Use for                       |
|-------------------|---------------------|-------------------------------|
| `var a: i64[N]`   | `N * 8`             | **slot arrays** (the `store64(&a + i*8, …)` idiom) |
| `var a: i32[N]`   | `N * 4`             | packed 32-bit data            |
| `var a: u8[N]`    | `N`                 | byte buffers (explicit)       |
| `var a: u128[N]`  | `N * 16`            | 128-bit lanes                 |
| `var a: f64[N]`   | `N * 8`             | doubles                       |
| `var a: f32[N]`   | `N * 4`             | **packed** singles, the layout `f32v4` lanes and interop buffers use |
| `var a: Pt[N]`    | `N * sizeof(Pt)`    | a struct, union or generic instance (`Box<Pt>[N]`) |
| `var a: *T[N]`    | `N * 8`             | pointers (whatever `T` is)    |
| `var a: f64v2[N]` | `N * 16` / `N * 32` | any vector type: 16 for the 128-bit ones (`i8v16` … `u64v2`, `f64v2`, `f32v4`), 32 for `f64v4` / `f32v8` |
| `var a: bool[N]`  | `N * 8`             | `bool`, `cstring` and an enum name are 8 bytes each |

- A struct element's stride is `sizeof(T)`, which is **unpadded**: `struct G { d: f64; c: i8; }` is 9 bytes, so `G[3]`
  is 27 (rounded up to 32) and its elements are not 8-aligned.
- An `f32` array element is 4 bytes, and so is an `f32` struct field; an `f32` scalar variable occupies an 8-byte slot.
- An element type that names nothing is refused (`unknown array element type 'Nope'`). A struct or an enum may be
  declared below the array.
- Inside a generic fn, `var a: T[N]` is sized by the type argument.
- `N * sizeof(T)` over 2 GiB is refused (`array too large`).

The **bare** `var a[N]` means two things, by where it stands. Keep it for byte buffers:

- **in a function:** `N` **bytes** (rounded up to 8) — `var iv[12]` is a 12-byte buffer.
- **at top level:** `N` **i64 slots** (`N * 8` bytes) — `var table[16]` is 128 bytes.

> **Footgun:** a *function-local* `var a[4]` used as slots, `store64(&a + i*8, …)`, runs off its 8 bytes: the array
> holds 1 slot, not 4. Declare slot arrays as `var a: i64[4]` (32 bytes). `cyrius lint` warns about the form with a
> constant offset, `store64(&a + 8, …)` on a local `var a[4]` (see [Linter](#linter)).

`N` is any integer **const expression** ([Constants and `const fn`](#constants-and-const-fn-672)): a literal, a `const`,
an enum constant, bare or qualified, `sizeof(T)`, `offsetof(T, f)`, a `const fn` call, arithmetic on them —
`var b[Sz.BUF * 2]`, `var a: i64[f(4)]`. A plain `var` and a negative value are refused.

**A qualified constant names its own enum**, here and in every expression: `Foo.BUF` with no enum `Foo` is
`'Foo' is not an enum`, and a member that the enum does not have is `'BUF' is not a variant of 'Other'`. When two enums
share a variant name, `A.X` and `B.X` each read their own value; the bare `X` is the last definition's, with a warning.

### Array initializers: `var a: T[N] = { .. }` (6.6.16)

At module scope an array takes a list of constants — **N elements of T**, written into the program image:

```
enum Op { ADD = 1; SUB = 2; }
var table: u16[4] = {0xFFFF, Op.SUB, 1 << 8, -1};  # 0xFFFF, 2, 256, 0xFFFF
var scale: f64[2] = {1.5, -0.25};
var wide: u128[1] = {0xFF};                        # the low 8 bytes; the high 8 are 0
var utf16[1] = {0x67, 0x00, 0x6E, 0x00};           # the bare form: a BYTE list
```

- An element is any **constant expression**, as an array size or a `const` is: literals, enum constants (declared on
  either side), consts, `sizeof`, `offsetof`, const fn calls, arithmetic, comparisons, `&&` / `||`, `!` and the
  if-expression. An `f64` / `f32` element takes a float value; an integer there keeps its bits, with the warning
  `var g: f64 = 2;` gives. A float in an integer element is refused. A `bool[N]` element must be a bool.
- A value must fit its element: an `N`-byte integer element takes `-2^(8N-1) .. 2^(8N)-1`, so `0xFF` in an `i8` and `-1`
  in a `u8` are the same bits, while `256` in an `i8` is refused
  (`array initializer value 256 does not fit a 1-byte element (-128 .. 255)`). `i64`, `u64`, `bool`, an enum and `*T`
  take any 64-bit value. The bare `var b[N] = { .. }` is a list of **bytes** in `[0, 255]`, at most `N * 8` of them.
- Elements past the list are 0. More elements than `N` is refused, naming `N`.
- A struct, union, vector, slice, `cstring`, `Str`, `Result`, `Option`, `Tagged` or `Vec` element type is refused by
  name: store the elements explicitly. A call of an ordinary fn, a variable and a string are no constants and are
  refused.
- The values are **in the image**: no code stores them at startup, so they hold from the first instruction, in a
  `kernel;` build and on cx too. An initializer that runs earlier, even one that reads the array before its declaration,
  sees the list.
- The same declaration after the first top-level statement means the same thing. Inside a top-level block, and in a
  function, a list is refused: assign the elements there.

### Subscripts: `a[i]` (6.6.12), `p[i]` (6.7.8)

An element-typed array `var a: T[N]` and a typed pointer `*T` take a subscript — read, assignment and every compound
operator — in a function, at top level, in a `for` step and inside a closure, for `T` an integer (`i8`..`i64`,
`u8`..`u64`), `f64`, `f32` or `bool`:

```
var t: i16[8];
var i = 3;
t[i] = 0 - 5;          # stores 2 bytes
t[i] += 1;             # all eleven compound operators (+= -= *= /= %= &= |= ^= <<= >>= >>>=)
var v = t[i];          # -4: an i8/i16/i32 element is sign-extended, u8/u16/u32 zero-extended
if (t[0]) { ... }      # tests the element

fn sum(p: *u8, n): i64 {           # a pointer subscripts too
    var s = 0;
    for (var i = 0; i < n; i += 1) { s = s + p[i]; }
    return s;
}
var d: f64[4];
d[1] = 2.5;
var r: f64 = d[1] * 2.0;           # an f64 element is an f64 value: a float multiply
```

`a[i]` is exactly the element at `&a + i * sizeof(T)`, and `p[i]` the one at `p + i * sizeof(T)`, loaded and stored at
T's width: the same bytes as `load16(&t + i * 2)` / `store16(p + i * 2, v)`. A store truncates to the element. There is
**no bounds check**, unless the program is built in the [bounds-checked mode](#the-bounds-checked-mode-678), where
`a[i]` is checked against the array's N and `p[i]` for a negative index only. `slice<T>` is the checked spelling of a
pointer with a length.

The element is a value of its declared type, as a variable of `T` would be: `p[1] * 2.0` on an `f64` is a float
multiply, an `f32` stays an `f32`, a `bool` is a boolean value. A store is checked as a store into a field of `T` is: an
f64 into an `f32` element rounds, a value that is not a boolean into a `bool` element is refused (and so is `OP=` on
one), an integer constant into a float element warns, and a wider value into a narrow integer element warns.

**The pointer** is a name declared `*T` — a local, a parameter, a global, a closure's capture, a generic instance's at
its `T` — or a field or a call DECLARED one: `h.p[i]`, `a.b.p[i]`, `self.p[i]`, `mk(4).p[i]`, `f()[i]`, `g<i32>()[i]`,
`o.m()[i]`, and `fncall0(&f)[i]` / `callptr(&f)[i]` with the callee written `&f`. The base is evaluated once and first,
then the index. `f()[i] = v` and `h.p[i] += 1` store through the pointer. A field declared as an array takes a subscript
as well, `s.w[i]` ([Array fields](#array-fields-name-tn-6722)). A pointer copied into an untyped name (`var q = p;`) is
a plain word and takes none.

**An array's name read as a word** is its first 8 bytes: element 0 when the elements are 8 bytes wide, the first
elements packed together when they are narrower. Inside a capturing closure an array is the closure's captured COPY: its
subscript, its name and `&a` all reach the copy, while a captured pointer's subscript reaches the memory that it points
at.

Refused, by name (`cannot subscript 'a': ...`):

- a **bare** `var a[N]` (and `stack var a[N]`): it states no element width. Declare `var a: u8[N]` or `var a: i64[N]`,
  or keep `load*` / `store*` at an explicit byte offset;
- an array or pointer whose element is a **struct, pointer, enum, string or vector** (`Pt[N]`, `*Pt`, `**T`,
  `cstring[N]`, `*Str`, `i8v16[N]`): use `load*` / `store*` at `&a + i * sizeof(T)`, or step the pointer, `p + i`;
- a `u128` element, which does not fit one register: use `load64` / `store64` on its two halves;
- an **untyped name or a scalar**;
- a **field that is no `*T` and no array**, and a **call whose callee is not declared `: *T`**: a builtin
  (`load64(..)`), a callee held in a variable (`fncall0(fp)[1]`);
- a parenthesised expression, `(p + 1)[i]`: name the pointer first, `var q: *T = p + 1; q[i]`;
- `a[i][j]` and `a[i].x`, for the result is an element, and `&a[i]`: write `&a + i * sizeof(T)` (or `p + i`).

**The index is an integer** (6.7.22). One that the compiler knows to be a float is an error at the index, on every base
and in every position:

```text
error:<source>:1:52: a subscript's index is an integer, and this one is an f64 - convert it, `f64_to(x)`
    fn main(): i64 { var a: i64[3]; a[1] = 7; return a[1.5]; }
                                                       ^
```

A comparison, `&`, `%` or a shift of floats gives an integer and is an index like any other. ⚠ An untyped variable that
holds a float (`var x = 1.5; a[x]`) has no type to judge: its bits are the index.

A `slice<T>` local has its own `s[i]`, checked in every build ([Slices](#slices)).

## Functions

```
fn add(a, b) {
    return a + b;
}
var r = add(20, 22);   # r = 42
```

- **Any number of parameters** on every target. The first 6 travel in registers (4 on Windows, 232 on cx) and the rest
  on the stack.
- **A call may stand above the function.** It reads the callee's whole signature: the count, the parameter types and the
  return type, wherever the structs that they name are declared.
- **A fn is defined at top level**, or inside a top-level block. A named `fn` inside a fn, a closure, a method or a
  generic body is an error (`fn 'inner' is defined inside fn 'outer'`; in a closure, `.. inside a closure`). A local
  function is a closure: `var sq = |x| x * x;`.
- **A fn has a body.** A signature ended by `;` is *expected '{', got ';'*.
- **A parameter list names each parameter once** (6.8.4): a fn's, a method's (`self` counts), a closure's, a trait
  member's. `_` is a name like any other, so `fn f(_, _)` is refused and `fn f(_a, _b)` is not. A closure's parameter
  may use a name of its fn's, and hides it.

  ```text
  error:<source>:1:9: parameter 'y' is declared twice in 'f'
      fn f(y, y): i64 { return y; }
              ^
  ```

- **A narrow parameter holds its type's value** (6.7.16). The argument passes whole and the callee narrows it: with
  `fn wid(y: u8)`, `wid(0x1FF)` reads 255, `y: i32` given `0x1FFFFFFFF` is -1, and `y += 1` of an `i16` 32767 is -32768.
  It is so through a fn pointer, in a generic's `x: T`, an `#inline` copy, an `async fn` and a closure's capture too.
- **An unmatched `}` at module scope is refused**: `error: unmatched '}' at module scope`, with a hint that an extra `}`
  inside a fn closes it early and leaves the fn's own over.

### Calls and their arguments

- **The wrong number of arguments is an error.** There is no overloading by arity. A fn takes exactly its count, or,
  when it declares [defaults](#default-and-named-arguments-677), a count between its required parameters and all of them
  (`'f' expects 1 to 3 arguments, got 4`). It holds for a method, an operator and a call above the definition alike.
- **`x.m()` passes `self` exactly as `T_m(x)` would.** An untyped `self` in an `impl` is a `*T`: `self.x` reads and
  writes the receiver, and arithmetic on it (`self + 8`, `self[i]`, `self += n`) is refused. A typed `self: T` is a
  **value**, a copy at every size, so writing `self.a` there does not change `x`. A method that changes its receiver
  takes an untyped `self` or `self: *T`. See [Traits and impl blocks](#traits-and-impl-blocks-670).
- An `impl` method with **no `self`** cannot be called through the dot, which passes a receiver. Call it by its full
  name, `Type_method(args)`: that is how a constructor `fn new(a, b)` inside an `impl` is written.

### What a function returns

- **Every fn returns a value**: one, or two or three from a fn declared `: (T1, T2)` / `: (T1, T2, T3)`
  ([Multi-Return](#multi-return), [Tuples](#tuples)).
- **A fn that reaches its closing `}` without a `return` hands back 0** (6.8.7), on every target and in the form that
  its result has: 0 or 0.0, `false`, a struct or a vector with every byte 0, each value of a multi-value return. The
  value of the last statement is not the result:

  ```cyrius
  fn wrap(x) { inner(x); }                     # 0, whatever inner returns: write `return inner(x);`
  fn f(a): i64 { if (a > 2) { return 7; } }    # f(5) is 7, f(1) is 0
  ```

  ⚠ A test's `main` that ends in `var r = assert_summary(); }` exits 0 whatever fails: end it in `return r;`.
  (`cyrius test` fails it all the same, by the summary that it prints, and `cyrlint` names it: [Linter](#linter).)
- **The exception is `asm`:** a fn that holds an `asm` block and reaches its `}` keeps what the block leaves in the
  result register, which is how such a fn returns its value (`fn rd(): i64 { asm { .. } }`). A `bool` fn and one
  declared `: (T1, T2)` hand back `false` and zeroes all the same. A `#naked` fn has no end of its own: its `asm`
  returns.
- **`return` belongs to a fn body**; a closure's and an `#inline` fn's are fn bodies. At top level, in a top-level block
  too, `return`, `ret2`, `defer` and `?` are errors (`return outside a fn body`). A program ends with `syscall(60, v);`,
  by returning from `fn main`, which is called by itself, or by running off the end of its top level. Where the exit
  status matters, end it one of the first two ways.

### The declaration section

A `fn` (an `async fn` too), a `const` and a `var` may stand anywhere at top level. A `struct`, `enum`, `union`, `trait`,
`impl`, `mod`, `use` and a `pub` / `public` declaration belong to the **declaration section**, before the first
top-level statement. One after it is one error, which names the statement's line:

```text
error:<source>:4:1: an `impl` declaration must come before the first top-level statement (line 3)
```

An `include` of a file that declares one is reported at the include's own line. Inside a fn body or a block such a
declaration is refused too, whether or not that body is ever compiled:

```text
error:<source>:1:15: a `struct` declaration belongs to the declaration section at top level, not inside a fn body
```

What a refused declaration names is known, so a use of the name adds no error of its own. ⚠ Inside the declaration
section an array size reads only enums declared ABOVE it: `var a: i64[E.B];` above `enum E` is *unknown name 'E' in a
const context*.

### Modules: `mod` and `use`

**`mod NAME;` prefixes what its own file declares** (6.7.22; globals and constants 6.7.23). Below the line `fn f`,
`var v` and `const K` are `NAME_f`, `NAME_v` and `NAME_K` to every other file, up to the file's next `mod`. No other
file is touched: not the one that includes it, not the ones that it includes. So a library can namespace what it
defines:

```
# us.cyr
mod us;
const STEP = 2;                                        # us_STEP
var cnt = 1;                                           # us_cnt
fn helper(): i64 { return 7; }                         # us_helper
fn bump(): i64 { cnt = cnt + STEP; return helper(); }  # its own cnt, STEP and helper

# main.cyr
include "us.cyr"
var cnt = 9;                                           # this program's, not the library's
use us.helper;                                         # or call us_helper()
fn main(): i64 { us_bump(); return helper() + us_cnt + cnt; }   # main, not us_main
```

**Inside its file a name is written short**, and it means, in this order: the one that the module declares; a plain one,
of any file; what a `use` binds; one that another `mod` of the same file declares, so code above the `mod` line reads
the names below it. A parameter or a local hides any of them. `&helper`, a recursive call, a closure and an `impl`
method follow the same order.

A type and an enum member keep the name that they are written with, and an `impl` method goes by its type. A declaration
below the first top-level statement is not prefixed, but for a `var` that redeclares a global of the module. A
`cyrius distlib` bundle is one file: a `mod` in one of its modules holds for the modules bundled after it, so give each
module its own line.

**A `mod` with no name is refused**, for nothing ends a module but the file's next `mod NAME;` or its end. Put the names
that take no prefix above the line, or in another file.

**`use mod.NAME;` is one line.** It binds the bare `NAME` to the function, global or constant `mod_NAME`. A plain `NAME`
of the program comes first. The `;` is optional: without it the `use` ends at its line. Any other shape is one error, at
its first wrong token:

```text
error:<source>:1:5: expected `use module.name;`
    use 5;
        ^
```

### Reserved words

**Reserved words are a CLASS, not a short list.** Using one as an identifier is an error that names it:

```
var f64_add = 1;
# error:<source>:1:5: expected identifier, got reserved keyword 'f64_add'
#   (cannot be used as an identifier; rename the variable/field/fn)
```

They are, and the tables in the source are the authority:

- the **statement keywords** (`IS_KEYWORD_TOK` in `src/common/util.cyr`): `var`, `fn`, `struct`, `match`, `in`,
  `default`, `stack`, `shared`, `private`, `pub` / `public`, `const`, `trait`, `do`, `dyn`, `callptr` and the rest;
- the **builtins** (`TOKNAME_BUILTIN` in the same file, which prints with `sed -n '/fn TOKNAME_BUILTIN/,/^}/p'`):
  `syscall`, the `load*` / `store*` family, every `f64_*`, `f64v_*`, `f32_*`, `f32v_*`, `f32v8_*` and `iv_*` intrinsic,
  and `union`, `defer`, `secret`, `async`, `await`, `u128`, `bitget` / `bitset` / `bitclr`, `ret2` and `rethi`;
- eleven **intrinsics spelled as identifiers**, which the compiler lowers by name: `sizeof`, `mulh64` and `fncall0` …
  `fncall8`.

`loop`, `kernel` and `offsetof` are **contextual**. `loop` is the statement only as `loop {` at the start of a
statement, `kernel` only as the top-level `kernel;`, and `offsetof` is the [builtin](#field-offsets-offsetoft-f-6721)
only where its first argument is the name of a type and of no value in scope. Elsewhere each is an ordinary identifier.

Declaring one of the eleven intrinsics is refused at the name — a fn, a parameter, a `var` of any kind, a `for` binding,
a `use mod.NAME;`, a payload enum variant:

```
fn mulh64(a, b): i64 { return a + b; }
# error:<source>:1:4: reserved intrinsic name 'mulh64'
#   (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)
```

- A longer name that holds one is fine: a method `x.sizeof()`, a `mod m;` fn called as `m_sizeof()`.
- A UNIT enum variant of the name (`mulh64 = 77;`) is accepted, but must be read qualified, `E.mulh64`, and
  `#derive(Serialize)` on that enum fails.
- `lib/fnptr.cyr` declares `fncall0`..`fncall8`: an INCLUDED file of that name may. It is a library, so compiling it by
  itself reports its nine definitions.

### A value is not a statement

A statement is an assignment or a call. A builtin that only gives a value is refused as a statement, once, at its name —
*the value of 'load8(..)' is discarded - a statement is an assignment or a call*. Use the value: `var v = load8(p);`.
The value builtins are `sizeof`, `offsetof`, `mulh64`, the loads, the scalar float operations and conversions, `bitget`
/ `bitset` / `bitclr` (each RETURNS the changed word; nothing is stored), `rethi` and the dot products
(`IS_VALUE_BUILTIN` in `src/common/util.cyr`). A builtin with an effect stays a statement: the stores, every vector
operation that writes its `dst`, `syscall(..)`, `callptr(..)`, `fncallN(..)` and `ret2(a, b);`.

No builtin and no intrinsic takes a type-argument list: `load64<i64>(p)` is *'load64' is not a generic fn: it takes no
type arguments*.

### Default and named arguments (6.7.7)

A trailing parameter may declare a **default**, and a direct call may **name** its arguments:

```
const LEVEL = 3;
const fn twice(n): i64 { return n * 2; }

fn tag(a, b = 2, c = twice(LEVEL)): i64 { return a * 100 + b * 10 + c; }

var t1 = tag(1);                  # 126 — b and c from their defaults
var t2 = tag(1, 5);               # 156
var t3 = tag(1, 5, 7);            # 157
var t4 = tag(1, c: 0);            # 120 — b from its default, c by name
var t5 = tag(c: 9, a: 4, b: 5);   # 459 — any order: placed as tag(4, 5, 9)
```

**Defaults**

- **A default is a compile-time constant**: whatever a top-level `const X = …;` takes, except a block or an
  if-expression (declare a const and name it). Defaults are **trailing**: every parameter after the first default has
  one.
- **It is evaluated once, at its definition**, in the top-level scope of the file that defines the fn. A caller's locals
  never reach it; a const or an enum declared further down is fine, and so is a `private` one of the defining file. A
  default that names a parameter or a type parameter of its own fn (`fn g(a, b = a * 2)`) is refused.
- **The parameter's type decides what its default may be:**

  | Parameter | Its default may be |
  |---|---|
  | untyped | an integer, a bool, or a string (its literal's address, as a positional `"…"` passes) |
  | `i8` … `i64`, `u8` … `u64`, an enum type | an integer in the type's range, or a bool |
  | `bool` | a bool |
  | `f64`, `f32` | a float; an integer only as `0` or as a bit pattern that the slot takes without a warning ([An integer in a float slot](#an-integer-in-a-float-slot)) |
  | `cstring` | a string, or `0` |
  | `*T` | an integer (`p: *u8 = 0`) |
  | `Str`, a struct, a vector, `Result` / `Option` / a tagged enum, a tuple, a type parameter, `self` | nothing: these take no default |

  A float default on an untyped parameter is refused, because untyped it is only its bits: declare the parameter `: f64`
  or `: f32`. A `Str` takes none because its literal is wrapped, a heap allocation, at every call.
- **A short call fills from the right.** The missing trailing arguments are passed after the written ones, each exactly
  as its literal would be. A generic fn's instances fill from their base's defaults, and an `async fn` fills at its
  constructor.

**Named arguments**

- **`f(1, c: 3)`**: after the positional arguments, `name: value` pairs in any order, each parameter at most once. A
  parameter given neither way takes its default; a required one left out is refused
  (`missing argument for parameter 'b' of 'g' (it has no default)`).
- **Evaluated as written, placed in parameter order.** In `w(c: h(), a: k())`, `h()` runs before `k()`, and `w` still
  receives `a` first. A call whose names follow the parameter order costs nothing extra; an out-of-order call evaluates
  each argument into a hidden temporary first.
- **A named argument meets its parameter's rules** exactly as a positional one does, and a generic infers `T` through a
  name.
- **Names go to a direct call of a declared fn**: `f(..)`, `o.m(..)` and `T_m(..)`, a generic, a fn defined later, an
  `async fn`, a `const fn` in a const context. In the dot form `self` is the receiver and cannot be named; in
  `T_m(self: &p, k: 1)` it is an ordinary parameter.
- **Refused, by name:** a name through `fncallN` / `callptr`; a name to a builtin, a variadic fn, a fn defined twice, a
  variant constructor (`Ok(v: 1)`) and a fn with a `_str` / `_int` / `_ptr` overload sibling (call the one you mean);
  and a reordered call inside a `#naked` fn, which has no frame for the temporaries.

**With the rest of the language**

- **A call through a fn pointer passes every argument.** `fncall1(&f, 1)` to `fn f(a, b = 1, c = 2)` is refused ("a call
  through a fn pointer passes every argument: 'f' takes 3 (defaults fill only direct calls)"). Through a pointer held in
  a variable the compiler cannot see the callee: pass all of its parameters.
- **Tail calls.** A `return f(..)` that fills a default or names an argument is an ordinary call, not a `jmp` (as in a
  fn with a `defer`). Write deep recursion with every argument by position. (One more case is an ordinary call: *A
  by-value argument is its value where it is written*, [below](#a-by-value-struct-parameter-is-a-copy).)
- **`#inline`.** A fn with defaults is never inlined and warns `#inline ignored: fn has parameter defaults`. A named
  call of an inlinable fn is an ordinary call.
- **Const contexts** call a `const fn` with fills and names as run time does: `const M = cf(1, c: 9);`, `#assert`, an
  array size, an enum value, a `case` label. A default defined in terms of itself is refused.
- **Methods and traits.** An inherent `impl T` method may declare defaults. A trait's methods may not, in a required
  signature or in a default body, and neither may a method of `impl Trait for T`: the trait's signature is the contract.
  An operator passes exactly its two operands, so an operator fn (`V2_add`) with a default is refused where an operator
  reaches it.
- **`cyrius lint`** accepts a file that calls a sibling module's fn by name, or whose default names a sibling's const.
  The grammar refusals still fire there.
- **For stdlib authors:** the compiler itself calls some library fns with a FIXED argument count (`alloc`, `vec_len`,
  `vec_get`, `str_from`, `future_force`, `future_pending`, `_slice_bounds_trap`, the `_chk_*` / `_sat_*` helpers, the
  `_f64_*_polyfill` family, `f64v2_make` / `f64v4_make`). None of them may take a default. Row S-R5 of
  `tests/gates/frontend/default_named_args_checked.sh` derives the list from `src/`.

Each of these is refused once, at the token it names:

```
fn f(a = 1, b): i64 { return a + b; }
# error: parameter 'b' of 'f' needs a default: it follows one that has a default (defaults are trailing)
fn g(a, b = a * 2): i64 { return b; }
# error: a default must be a compile-time constant: 'a' is a parameter of 'g'
fn h(a, b = if (a > 1) { 2 } else { 3 }): i64 { return b; }
# error: a parameter default cannot hold a block or an if-expression - declare a const and name it
fn k(a, x = 1.5): i64 { return a; }
# error: parameter 'x' of 'k' is untyped: a float default needs it declared ': f64' (or ': f32')
fn m(a, x: f64 = 1): i64 { return a; }
# error: parameter 'x' of 'm' is ': f64': an integer default is its bit pattern - write 1.0
fn m2(a, x: f32 = 0x3FF0000000000000): i64 { return a; }
# error: parameter 'x' of 'm2' is ': f32': an integer default is its bit pattern - write 1.0
fn n(a, x: u8 = 300): i64 { return a; }
# error: the default 300 does not fit parameter 'x' of 'n' (': u8')
var c = |a, b = 1| a + b;
# error: a closure's parameters take no defaults
tag(1, d: 3);
# error: 'tag' has no parameter named 'd' - its parameters are: a, b, c
tag(1, a: 3);
# error: parameter 'a' of 'tag' is given by position and by name
tag(1, c: 3, b: 4, c: 5);
# error: parameter 'c' of 'tag' is named twice
tag(1, c: 3, 4);
# error: a positional argument cannot follow a named one (in a call to 'tag')
```

The same holds for a default on `self`, defaults in a variadic fn, defaults on a fn defined twice, and a default that is
not one expression (`b = 1 2`).

## Control Flow

```
# If / elif / else
if (x == 1) { ... }
elif (x == 2) { ... }
else { ... }

# While
while (x < 10) { x = x + 1; }

# Loop (6.7.5) — no condition at all; leave it with `break` or `return`.
loop { x = x + 1; if (x == 10) { break; } }

# Do … while (6.7.5) — the body runs once before the first test.
do { x = x + 1; } while (x < 10);

# For — all three clauses (init; cond; step) are required and non-empty.
# The step is an assignment (`i = i + 1`, `i += 1`, `p.n += 1`, `*p = v`, `gp().n += 1`);
# a call (`c.inc()`, `f()`) is refused, with a note — make the call in the body.
for (var i = 0; i < 10; i = i + 1) { ... }

# For-in — a half-open range, or every element of a vec (lib/vec.cyr), in a fn and at top level.
# The loop variable belongs to the loop.
for i in 0..10 { ... }          # i = 0, 1, ..., 9
for x in v { ... }              # x = vec_get(v, 0), vec_get(v, 1), ...

# Break / Continue
loop {
    if (done == 1) { break; }
    if (skip == 1) { continue; }
}
```

- **`break`** leaves the nearest enclosing `while`, `loop`, `do`, `for`, `switch` or `match`. It takes no value.
- **`continue`** belongs to the nearest enclosing LOOP: inside a `switch` or a `match` it skips to the loop's next pass.
  In a `do … while` it goes to the CONDITION, as in C.
- **Both must have something to leave in the SAME function**: *break outside a loop or switch*, *continue outside a
  loop*. The loop of an enclosing fn does not count for a closure's body, nor a top-level loop for a fn defined inside
  it.

**A body is always braced.** `if (c) y = 1;` is *expected '{', got identifier 'y'*, and so are a `match` arm, a `defer`,
an `@unsafe` and an `asm` with no `{`. After a refusal the parser reads on: an error in a header does not hide the ones
in its block, and a refused statement ends at its own `;`.

### What `for .. in` walks

**A range or a vec, and nothing else.** Any other value that can be no vec is one error at the collection, which says
what the value is and, where there is one, the loop to write:

```text
error:<source>:4:14: `for .. in` walks a range or a vec, and 'a' is a fixed array - write `for i in 0..3 { .. a[i] .. }`
        for x in a { n += x; }
                 ^
error:<source>:9:14: `for .. in` walks a range or a vec, and 's' is a slice - write `for i in 0..s.len { .. s[i] .. }`
error:<source>:12:14: `for .. in` walks a range or a vec, and 't' is an i32 - write `for i in 0..t { .. }` to count to it
error:<source>:15:14: `for .. in` walks a range or a vec, and 'q' is the struct 'Q'
```

- **Refused:** a fixed array (`a`, `&a`, of any element type); a slice; a struct or union of more than one word, or of
  one that holds no address (an `f64`, a `Str`, two `i32`s); an inline enum (`enum E: union`) and its `tag`; a `Str`, a
  float, a `bool`, a `u128`, a vector, an integer narrower than 64 bits; an integer constant and a string literal. It is
  the value's type that counts, so a variable, a parameter, a field, an element, `*p`, a call and a method are all
  judged.
- **Walked:** an untyped, `i64`, `u64`, `cstring`, `Vec` or `*T` value, a struct handle, a one-word struct that may hold
  a vec's address, and a bare buffer of one word (`var v[8]` in a fn, `var v[1]` at top level). A `*T` is an address
  like any untyped one: `for x in p` walks the vec that it points at.
- **A slice's address**, `for x in &s`, walks a slice whose elements are 8 bytes. Over any other width it is refused.
- Elements that no subscript loads (structs, pointers) are reached at `&a + i * sizeof(T)` in the same loop, and the
  message says so.

### `loop` and `do … while` (6.7.5)

`loop { … }` is `while (1) { … }` written plainly, with no condition emitted or tested, so `break` and `return` are its
only exits. `do { … } while (c);` runs its body once, then tests `c` after every pass; the trailing `;` is required.
Both are statements: neither produces a value.

```
fn first_square_over(lim): i64 {
    var i = 0;
    loop {
        i = i + 1;
        if (i * i > lim) { return i; }
    }
}

fn digits(n): i64 {
    var d = 0;
    do { d = d + 1; n = n / 10; } while (n > 0);   # digits(0) is 1: the body ran once
    return d;
}
```

- **`continue` in a `do` goes to the condition.** `do { i += 1; if (i < 5) { continue; } } while (i < 3);` stops at 3.
- **The `do` body is its own scope**, like every braced body: the condition cannot see a `var` declared inside it.
  `do { var t = next(); } while (t != 0);` is *undefined variable 't'*: declare `t` before the `do`.
- **`do` is a reserved word, `loop` is contextual**: `var loop = 1;`, a fn, a field or a struct named `loop` compile.
- **Anywhere a `while` goes**: in fns, closures and generic instances, and at top level.
- **In a `const fn`** both are part of the pure subset, under the evaluator's budget of 10,000,000 steps, so an endless
  `loop` in a const context is refused by name.
- An if-expression's branch holds one expression, so a `loop` or a `do` there is refused by name.

## Operators

```
# Arithmetic
+ - * / %

# Comparison (return 1 or 0)
== != < > <= >=

# Bitwise
& | ^ ~ << >> >>>

# Logical (short-circuit, chainable); `!` is logical not (6.7.3)
&&  ||  !

# Conditional (6.7.4): an if-expression — see "The if-expression"
if (c) { a } else { b }

# Explicit overflow operators (v5.6.2)
+%  -%  *%      # wrapping (alias for bare + - * — 2's complement wrap)
+|  -|  *|      # saturating (clamp to i64 min/max via lib/overflow.cyr)
+?  -?  *?      # checked (panic with exit code 57 on overflow)
```

**Shifts.** `>>` is a **logical** shift (zero-fill) and `>>>` an **arithmetic**, sign-preserving one. ⚠ This is the
**reverse** of JS and Java. A shift takes its count **modulo 64** on every target, written out or computed: `3 << 64` is
3, `5 >> 65` is 2, `1 << -1` sets bit 63. A narrow variable is shifted as the i64 that it loads as. The integer vectors'
`iv_shl` / `iv_shr` wrap at the LANE width instead (see *Packed-op builtins*).

**Division.** `/` truncates toward zero and `%` takes the dividend's sign: `-7 / 2` is -3, `-7 % 2` is -1. ⚠ A division
by zero, and the least i64 divided by -1, with operands known only at run time, **stop the program on x86_64 and cx**
(SIGFPE, exit 136; on Windows the divide exception), while on **aarch64 and riscv64 it goes on**: `a / 0` is 0, `a % 0`
is `a`, the least i64 `/ -1` is itself and `% -1` is 0. Test a divisor that can be zero: a program that relies on either
answer is not portable.

**Overflow.** The wrapping operators give the bytes of the bare ones and say at the call site that a wrap is expected.
On a struct they call its operator fn, as `+ - *` do. The saturating and checked ones call helpers of `lib/overflow.cyr`
(`_sat_add_i64`, `_chk_add_i64`, …), which the program includes. A checked overflow ends the process with exit code 57
on every target; 57 is reserved for it.

**`~x`** is the bitwise complement, all 64 bits.

### `u128` arithmetic

- **`+` and `-`** carry and borrow across all 128 bits, `+=` and `-=` too, with a `u128` or an integer on either side.
  Unary `-b` is `0 - b`. An integer operand is **zero-extended**: `b + (0 - 1)` adds 2^64 - 1, so write `b - 1`.
- **A declaration and an assignment take the whole value**: `a = c;` copies all 16 bytes, `a = 5;` leaves a high word
  of 0.
- **A comparison** compares all 128 bits, **unsigned**, against a `u128` or a zero-extended integer. A truth test
  (`if (b)`, `b && ..`, `!b`) is a comparison with zero, and a `match` or `switch` on a `u128`, or with a `u128` arm,
  compares all 128 bits too (`case -1:` is 2^64 - 1).
- **Every other operator is refused by name** — `* / % << >> >>> & | ^ ~`, the overflow operators and their `OP=`:
  `` `*` on u128 'b' is refused - it is not implemented for u128 yet ``. The `bayan_u128_*` helpers of `lib/bayan.cyr`
  cover them.
- **Read where an integer is expected** — an argument, `var n: i64 = b`, `return b` — a `u128` is its low word. A
  closure captures its value.
- **It is not a parameter, return or field type yet**, a trait member's included:
  `` `u128` is not supported as a parameter type yet - pass `*u128` ``. Pass `*u128`, or the two halves as i64s.

### Compound assignment: every lvalue (6.7.5)

`x OP= e` takes eleven operators — `+= -= *= /= %= &= |= ^= <<= >>= >>>=` — on **every lvalue**: a variable, a subscript
`a[i]`, a field at any depth (`p.x`, `o.i.b`, `a.next.v` through a `*T` field, `h.name.len` through a `Str`, a slice's
`s.len`), through a `*T` local, parameter or global, `self: *T`, a call's `gp().n` through a `: *T` result, and `*p`. It
works in a statement, at top level, in a `for` step (which takes `=` on the same places) and, on a local, in a
`const fn`.

It works at the place's width and kind, exactly as reading it does: an `i8` field is loaded sign-extended and stored at
its own width, so it wraps there; `+= -= *= /=` on a float place are float operations; `p += n` on a `*T` steps
`sizeof(T)`; `*p OP= v` works on the element through a narrow `*T` and on a word otherwise ([Pointers](#pointers)).

```
struct H { n; m; }
var h = H { 1, 2 };
h.n += 4;            # 5
h.m <<= 3;           # 16
var t: i32[4];
t[1] -= 7;           # -7, stored in 4 bytes
var v = 0 - 64;
v >>>= 2;            # -16: the sign is kept (`>>=` would fill with zeros)
```

⚠ **The address is taken first.** A compound assignment computes the place's address ONCE, BEFORE the right-hand side,
while a plain `x.f = e` evaluates `e` first and then stores. The two differ only when the right-hand side moves the
place:

```
struct H { n; m; }
var A = H { 10, 0 };
var B = H { 20, 0 };
var GP: *H = &A;
fn repoint(): i64 { GP = &B; return 1; }
GP.n += repoint();             # A.n becomes 11: GP named A when the address was taken
```

From the same start, `GP.n = GP.n + repoint();` reads `A.n` (10), moves `GP`, and writes 11 into `B.n`.

**In a closure** a captured value is a copy: `|d| { h.n += d; }` changes the closure's own `h`, which persists from call
to call, and `p.n += d` through a captured `*T` reaches the pointee. A captured NAME is not assignable there, by any
assignment, even when a global has the name too: *'x' is captured by value; a captured name is not assignable in a
closure — copy it into a local (`var x_l = x;`)*.

**Refused by name**, because the value is not one integer or float:

| Place | Write |
|---|---|
| a struct variable or a struct-typed field, `a += b` | `a = a + b` |
| a `bool` | `b = b && c`, `b = !b` |
| a const, an enum constant | declare a `var` |
| a field of a by-value call result, `mk(3).n += 1` (a temporary) | bind the result first |
| a SIMD vector | the packed-op builtins |
| a typed array, `a += 8` | `a[i] += b` |
| a bare array, `b += 8` | `store64(&b, load64(&b) + 8)` |
| a slice | `s.ptr += 1`, `s.len -= 1` |
| a `u128`, but for `+=` and `-=` | the `bayan_u128_*` helpers |

A plain assignment to a whole typed array, `a = 8;`, is refused too: assign an element. A bare array's `b = v` writes
its first word. A handle keeps its pointer arithmetic: a pointer-mode struct variable or a `Str` is an address, and `+=`
moves it by bytes.

### An array's name in a pointer parameter

An array's name read as a word is its first bytes, not its address, so passing it to a parameter declared a POINTER is
refused (6.7.17): *cannot pass array 'a' to pointer parameter 'p' of 'tp' - an array's name is its first element; pass
&a for its address*. It is so for a fn's, a method's and a generic's `*T` and a known `&f` through `callptr` /
`fncallN`, and for a bare `var b[N]`. An array whose ELEMENT is that pointer type passes its element 0:
`var ap: *i64[4]; tp(ap)`. An untyped parameter takes the word. `&pa` of an array of `*Pt` is a `**Pt`.

## Memory

```
var buf[16];
store8(&buf, 65);              # Write byte
var c = load8(&buf);           # Read byte → 65

store16(&buf, 0x1234);         # 16-bit
store32(&buf, 0x12345678);     # 32-bit
store64(&buf, 0x123456789ABC); # 64-bit

var v2 = load16(&buf);         # Corresponding reads
var v4 = load32(&buf);
var v8 = load64(&buf);
```

A load is a value, so `load64(&buf);` alone is refused ([A value is not a statement](#a-value-is-not-a-statement)).

### Where globals land: natural alignment (6.6.13)

A global has exactly its own size — `var a: u8[363]` has 363 usable bytes, a `var x: u8` one — and **every global starts
at its natural alignment**:

| Global, by its size                                    | Starts at a multiple of |
|--------------------------------------------------------|-------------------------|
| 1 byte (`u8` / `i8` scalar, or a 1-byte struct)        | 1                       |
| 2 bytes (`u16` / `i16` scalar, or a 2-byte struct)     | 2                       |
| 4 bytes (`u32` / `i32` scalar, or a 4-byte struct)     | 4                       |
| anything else — i64, pointers, f64, `u128`, every array, every other struct | 8; on the x86 family 16 when it is over 8 bytes |

So `var a: u8[363]; var lock = 0;` puts `lock` at `&a + 368`, and `atomic_cas(&lock, 0, 1)` is safe on aarch64, where an
atomic on a misaligned word is a SIGBUS. Adjacent narrow globals stay **packed**: `var a: u8 = 0; var b: u8 = 0;` puts
`b` at `&a + 1`, on purpose, so a store wider than its global lands on the neighbour, where a test can see it.

⚠ **Do not reach one global by adding to the address of another.** The gap between them is the compiler's, and a global
that no surviving code names takes no place at all in a program that the `cyrius` CLI compiles (6.8.6; `dce = false` or
`--no-dce` keeps the dead code, [Kernel Mode](#kernel-mode)):

```
fn sum(p, n): i64 { var s = 0; for (var i = 0; i < n; i += 1) { s += load64(p + i * 8); } return s; }
var t0 = 10;
var t1 = 20;
var t2 = 30;
var r = sum(&t0, 3);        # not 60: nothing names t1 and t2, so neither is there
```

Declare what is walked as one array (`var t: i64[3] = {10, 20, 30};`, `sum(&t, 3)`), or name each global.

**A zero global costs memory, not file bytes** (6.7.20). The globals are laid out in two runs, each in declaration
order: first the ones that the image holds a value for (`var n = 5;`, `var t[4] = {1, 2};`, `var p = P { 1, 2 };`),
then, past the end of the file, every other one (`var buf: u8[65536];`, `var n = 0;`, `var g = f();`, zero until its
initializer runs). The loader zero-fills them. So `var a: u8 = 1; var b: u8 = 0;` does not put `b` next to `a`. The
order in which globals are *initialised* is the order of their declarations.

The memory is bounded, and the error names the three largest globals:

| Target | Limit | Message |
|---|---|---|
| every image | code and globals under 2 GiB | `globals too large (N/2147483647 bytes of memory)` |
| Windows and EFI | a `SizeOfImage` of `0x77000000` bytes: Windows 11 starts no larger one | `.. a PE image (SizeOfImage) must stay within 0x77000000 bytes` |
| cx | cxvm's 8 MiB of guest memory | `globals too large (N/8388608 bytes of memory)` |

A `.cyx` built since 6.7.20 needs a cxvm of 6.7.20 or later; that cxvm still runs an older `.cyx`.

## Pointers

```
var x = 42;
var p = &x;            # Address of x
var v = *p;            # Dereference → 42
*p = 99;               # Write through pointer
*p += 1;               # 100: a word load, add and store

# Typed pointers (auto-scale arithmetic)
var buf[64];
store64(&buf, 10);
store64(&buf + 8, 20);
var pi: *i64 = &buf;
var a = *pi;           # 10
var b = *(pi + 1);     # 20 (adds 8 bytes, not 1)

# A narrow pointee is read and written at its width (6.7.8)
var e: i32[2];
e[1] = 7;
var q: *i32 = &e;
*q = 0 - 5;            # stores 4 bytes: e[1] stays 7
*(q + 1) += 3;         # e[1] = 10
var c = *q;            # -5: an i32 element is sign-extended
```

A `*T` variable is an 8-byte address, whatever `T` is.

### What `*p` reads and writes

| `p` is | `*p` is |
|---|---|
| a narrow `*T`: `*u8` / `*i8`, `*u16` / `*i16`, `*u32` / `*i32`, `*f32` | the **element**, exactly as `p[0]`: T's bytes, an `iN` sign-extended, a `uN` zero-extended, an `f32` typed. `*p = v` and `*p OP= v` store T's bytes |
| `*i64`, `*u64`, `*bool`, an untyped address | the 8-byte word |
| `*f64` | as an operand, the untyped word: `p[0] * 2.0` is the float multiply, `*p * 2.0` is not. `var x = *p;` makes `x` an `f64` |
| `*S`, S a struct | the struct value: [below](#where-a-struct-lives-v665) |
| `**T` | a `*T`: `*pp + n` steps `n` elements of `T`, and `**pp` through a narrow `T` is the element |
| `*V`, V a vector | the vector: [Vector values](#vector-values-what-carries-one) |
| `*u128` | refused, as `pu[0]` is: *cannot dereference 'pu': a u128 element does not fit one register - use load64/store64 on its two halves* |

The pointer is typed wherever the compiler knows that it is one: a name declared `*T`, a field declared `*T` (`*h.p`,
`*self.p`, `*mk(4).p`), a call declared `: *T` (`*f()`, `*g<i16>(k)`, `*o.m()`, and `*fncall0(&f)` / `*callptr(&f)` with
the callee written `&f`), `p + n`, `p - n`, `n + p`, any of them in parentheses, an if-expression whose branches all
are, and `*pp`. Every other operand is a WORD address: an untyped name (`var w = p;` is the spelling for a word through
a typed pointer), a bitwise result (`*(m & p)`), a negation. `load8` / `store16` / … stay valid for an explicit width.

A program may name at most 16383 distinct pointees of a pointer to a pointer (*too many pointer-to-pointer pointee types
(max 16383)*).

### Pointer arithmetic

**`p + n`, `n + p`, `p - n`, `p += n` and `p -= n` step `sizeof(T)` elements, wherever `p` is declared**: `*u8` steps 1,
`*i32` and `*f32` 4, `*i64` 8, `*Pt` `sizeof(Pt)`, a pointer to a pointer 8. To step in bytes, use an untyped address:
`&buf + i * 4`, or `var q = p;`.

- **`q - p`** of two pointers with the same element size is the number of elements between them. Different element sizes
  (`*i64 - *u8`, `*Pt - &buf`) are an error: subtract plain addresses for a byte count.
- **`&x` is a byte address**, on either side of `+`.
- **A narrow scalar** (a `u8` … `i32` local, global or parameter) is an integer, never a pointer.
- **A value computed FROM a pointer is a plain integer**: a comparison, `&&` / `||`, `* / % << >> >>>`, `& | ^`,
  `+| +? -| -?`, unary `-` / `~`, a call of a fn not declared `: *T`, a field that is no `*T`. So `(q == p) + 1` adds 1.
- A `*T` value is a pointer, not a `T`: `p + 1` on a `p: *f32` is address arithmetic, and on a `p: *Pt` it is not `Pt`'s
  `+` overload.

⚠ **`p + 36` with `p: *Bone` is 36 Bones on, not 36 bytes.** Two spellings that step records, or the pointer's own slot,
where bytes were meant are caught:

- a `*T` with T a struct plus or minus an integer, stored into a pointer of another element size, warns: *'\*Bone' + n
  steps n whole records (32 bytes each), stored into a pointer to 1-byte elements - for a field's address add
  `offsetof(Bone, f)` to an untyped copy (`var a = p; a + offsetof(Bone, f)`)*. Into a pointer to another STRUCT it is
  an error ([Pointers to structs](#pointers-to-structs-the-type-and-the-depth));
- `&p + n` with `p` a typed pointer or a struct handle warns: *'&p' is the address of the pointer 'p' itself, not of the
  'Bone' it points at*.

### Addresses

**`&x` takes the address of a NAME**: a local, a parameter, a global, a closure's capture or a fn.

- `&a[i]` is refused: write `&a + i * sizeof(T)`, or `p + i`.
- `&x.f` is refused, and the message names the spelling for what x is, built on
  [`offsetof(T, f)`](#field-offsets-offsetoft-f-6721): `&o + offsetof(Bone, rot.y)` for a struct value,
  `h + offsetof(Bone, rot.y)` for a handle, and for a `*T` an untyped copy, `var a = p; a + offsetof(Bone, rot.y)`. A
  field is also reached through a pointer: `var p: *S = &x; p.f`.
- **`&p` of a pointer is the slot that holds it**, so `load64(&p)` is `p` and `store64(&p, o)` re-points `p`. `&q` of a
  by-value struct parameter is the address of the callee's copy.

### What a `*T` takes without a warning

*Assigning non-pointer to typed pointer* fires wherever a value that is no pointer is stored in a `*T`: a declaration,
an assignment, a `for` step, in a fn and at top level. Never warned are

- the literal `0`, a null pointer, in parentheses or not;
- a string literal, alone, in parentheses, or plus or minus one integer operand (`"abc" + 1`);
- `&x`, and a pointer;
- an if-expression each of whose branches is one of these;
- into a `*Str`, every value whose declared type is `Str`: a call, a method, a field, a name;
- into a `*S`, a handle of the struct `S`.

An untyped name that holds an address warns: declare it, or take the warning as what it says, that a type is given up.

### Pointers as fields and results

`*T` is a struct or union **field** type and a fn **return** type: `struct PH { name: *Str; }`, `fn first(q: *Q): *Pt`.
A field may point at the struct being declared or at one declared below it, through any number of stars, so two structs
may point at each other. A pointer to a generic instance (`*Box<i32>`) steps the instance's size. Its type arguments are
checked at the field, whether or not the field is used.

A `*Struct` value takes **dot syntax** — a local, a global, a parameter, a `*S` field, and the result of a fn or method
declared `: *Struct`: `p.val`, `p.val = 3`, `p.next.val`, `p.m(..)`, `first(h).next.val`, `h.get().b`. A chain goes
through a pointer field as through an inline one, to any depth. `p = q` rebinds the pointer; it never copies the struct.
A struct VALUE assigned to a `*S` copies INTO the pointee, and `l = p` copies the pointee into the struct value `l`
([Where a struct lives](#where-a-struct-lives-v665)).

A `.name` past a field that is no struct is refused at the name: *field 'n' is not a struct: it has no field 'b'* (*..
it has no method 'm'*).

```
struct Node { val; next: *Node; }
fn sum(head: *Node): i64 {
    var s = 0;
    var p: *Node = head;
    while (p != 0) { s = s + p.val; p = p.next; }
    return s;
}
```

## Structs

```
struct Point { x; y; }
struct Rect { tl: Point; br: Point; }

var p = Point { 10, 20 };           # Positional — fields in declaration order
var q = Point { x: 10, y: 20 };     # Named — any order, every field required
var sum = p.x + p.y;    # 30
p.x = 42;               # Field assignment
p.x += 8;               # 50: every compound operator, at the field's width

# Nested structs
var r = Rect { 0, 0, 10, 5 };
var w = r.br.x - r.tl.x;   # 10
var a = Point { 1, 2 };
var r2 = Rect { a, 10, 5 };  # a nested field also takes a whole struct value
```

The fields of a struct, and of a union, are separated by `;`; the last one may omit it. A missing `;` is one error, a
line break being no separator (`expected ';' between struct fields`), and so is a `,`.

**A field name is declared once.** A second declaration of a name warns, and under `--strict` (`cycc --strict`,
`cyrius build --strict`, `[build] strict = true`) it is an error:

```text
warning:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12) — a name reaches the FIRST field
error:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12): under --strict a field name is declared once (rename one)
```

Each field keeps its bytes, and the name reaches the first one, in the generated accessors and the JSON codecs too. A
named literal cannot fill the second.

A tuple (`(i64, f64)`) is an anonymous struct of 8-byte slots named `0`, `1`, …: what this section says about a struct
value holds for it. See [Tuples](#tuples).

### Struct literals

**A struct literal is an initializer**: the whole initializer of a declaration, in a fn or at top level, and nothing
else. As the right side of an assignment, an argument, an operand, an element of another literal or a `return` value it
is one error:

```text
error:<source>:3:21: a struct literal is an initializer: declare `var t: P = P { .. };` and assign or pass t
```

- **The elements are separated by commas**; a trailing comma is allowed. A missing one is *expected ',' between struct
  literal elements*.
- **A positional literal** fills the **leaves** of the struct in declaration order, descending into every nested struct
  field, and writes each at its own offset and width. For a nested struct field, at any depth, it also takes a whole
  **value** of that field's type, copied byte for byte: a variable, a field, a call, a method or operator result, a
  dereference. A value of another struct is an error that names both. One leaf short is
  `missing struct field in initializer`.
- **The named form** takes the fields in any order and wants every one. It takes no nested struct field and no array
  field (use the positional form); a `Str` field is one handle slot and is fine.
- **A field of no size** (an empty struct, `e: i64[0]`) has no leaf, so it takes no element: `struct S { k; e: E; }` is
  `S { 5 }`, or `S { k: 5 }`.
- **The declared type is the literal's struct, or is left out.** `var x: i64 = Foo { 1, 2, 3 };` is *a struct literal
  cannot initialize 'x' - its declared type is not a struct: declare it as 'Foo'*. For a pointer, declare the struct and
  take its address: `var f = Foo { 1, 2, 3 }; var p: *Foo = &f;`. In a generic, `var x: T = Foo { .. }` is judged at
  each `T`.
- Parentheses around the whole literal change nothing. A literal is the whole initializer, so `Foo { .. }.b` is refused.

**A global may stand above the struct that it names** (6.8.4), in the same file or in one included further down, as a
literal, as a type and inside any other type:

```cyrius
var g = Foo { 1, 2, 3 };
var h: Foo = g;
var p: *Foo = &g;
var a: Foo[2];
struct Foo { a: i64; b: i64; c: i64; }
```

Each is what it is below the struct, and the initializers run in the order they are written. Two uses need the struct
above them: a by-value struct field (`struct H { f: Foo; }`), and `sizeof(Foo)` in the size of an array whose element
does not name `Foo`. A name that is a type where it stands keeps that meaning: above the program's own `struct Result`,
`*Result` points at the built-in one. An untyped copy of a float field, `var e = g.x;`, should stand below the struct,
or `g`'s type be written: between the two its own redeclaration is read as an integer's.

### Field chains and call results (v6.6.12)

A field chain reaches any depth, for reading and writing, through a local, a global, a parameter or a pointer. A
`.field` and a `.method(..)` also apply to a **call** that returns a struct, in any expression and as a statement, and
chain on from there:

```
struct Pt { x; y; }
struct Box { v: Pt; n; }
fn mk(a): Box { var b: Box; b.v.x = a; b.v.y = a + 1; b.n = 5; return b; }
fn take(p: Pt): i64 { return p.x + p.y; }
fn demo(): i64 {
    var y = mk(3).v.y;         # 4
    var s = mk(3).n + 1;       # 6, an integer
    var q: Pt = mk(7).v;       # a struct-typed field, copied whole
    return y + s + take(mk(1).v) + q.x;
}
```

- **The result is held in a frame temporary.** So it is read, and a method may be called on it, but storing into its
  field is refused (`mk(3).n = 5;`: *the result is a temporary*), and at top level, where there is no frame, the whole
  expression is refused: call it inside a fn.
- **A method's result** chains the same way: `s.clone().cat(t)`, `p.bump().bump().sum()`. The receiver is untouched.
- **A call declared `: *Struct`** returns a pointer, not a temporary: `gp().n = 5;`, `gp().m += 5;`, `o.gp().n = 5;`
  store through it, in a `for` step too. An untyped `var p = gp();` is an untyped word: declare it, `var p: *H = gp();`.
- A field of a call that returns no struct is refused, *cannot take a field of the result of 'f'*, and a call of a name
  defined nowhere is *undefined function 'nofn'* at the name, `nofn<i64>(1)` too; `--allow-undef` does not downgrade it
  when a field follows.
- **`cyrius lint`** accepts a call and a field store whose callee a sibling module defines, `gp().n = 5;`.

### Field types (v6.6.10)

A field is untyped (`x;`, 8 bytes, i64) or annotated `x: T`, where `T` is one of:

| `T` | Bytes | Notes |
|-----|-------|-------|
| `i8` / `i16` / `i32` | 1 / 2 / 4 | Narrow and **signed**: `p.x` sign-extends. |
| `i64` | 8 | The same as no annotation. |
| `u8` / `u16` / `u32` | 1 / 2 / 4 | Narrow and **unsigned**: `p.x` zero-extends, and a write or an `OP=` stores only the field's bytes, so it wraps there (`c.r = 250; c.r += 10;` gives 4). |
| `u64` | 8 | The same 64 bits as `i64`, and the same operators: `<`, `>`, `/` and `%` are signed, so a `u64` with its top bit set is below 0. Only `u128` compares unsigned. |
| `f64` | 8 | **Typed** — `p.x + p.y`, `p.x * 2.0`, `-p.x` and `p.x < p.y` are float operations. |
| `f32` | 4 | Typed (single-precision arithmetic): its binary32 bits. |
| `bool`, `cstring`, `Result`, `Option`, `Tagged`, an enum | 8 | An enum may be declared before or after the struct. |
| a struct or union | its size | Stored **inline**. It must be declared ABOVE the struct that uses it. |
| `Vec` / `Vec<T>` | 8 | A handle. A bare `Vec` is the file's own `struct Vec` / `union Vec` when one is declared above the field; declared below it, the field is refused. |
| `*T` (any type name `T`) | 8 | A pointer: `p.f + n` steps `sizeof(T)` (see [Pointers](#pointers)). |
| a tuple `(T1, T2, ..)` | 8 × elements | Stored **inline**, an anonymous struct of 8-byte slots: `h.p.0`, `h.p = (1, 2);`. See [Tuples](#tuples). |
| an array `T[N]` | N × `sizeof(T)` | Stored **inline**: `w: f32[12];`, its elements `s.w[i]`. Since 6.7.22 — see [Array fields](#array-fields-name-tn-6722). |
| `dyn Tr` | 16 | Two opaque words, stored inline; formed or copied whole (`h.o = &p;`) and called through (`h.o.m()`). A struct local holding one is declared with its value. Not in a generic struct, a union or a `#derive`d struct. See [Trait objects](#trait-objects-dyn-678). |
| a type parameter of the struct being declared (`struct Box<T> { v: T; }`) | per instance | |

Anything else is an error that names the type: an unknown name, a vector type (`v: i16v8`), a struct used above its own
declaration (`struct field type 'B' is declared after its use; declare it before 'A'`), and a struct inside itself. A
link to another node is a pointer field, `next: *Node`. (Before 6.6.10 an unknown name was a silent 8-byte i64, a struct
used above its declaration got another layout, and arithmetic on an `f64` field was integer arithmetic on its bits.)

⚠ **The field widths are layout, and they are packed**: every field sits right after the one before it, with no padding.

```cyrius
struct C4 { r: u8; g: u8; b: u8; a: u8; }    # 4 bytes
struct UB { a: u8; b: i64; }                 # 9 bytes, b at offset 1
struct F2 { x: f32; y: f32; }                # 8 bytes
union  UU { a: u8; b: u32; c: f32; }         # 4 bytes
```

- **Everything that keys on a struct's size follows the layout**: `sizeof`, a `*C4`'s step, `C4[2]`, and whether the
  struct travels by value in one register (8 bytes or less), in two (9 to 16) or by address.
- **Do not hard-code an offset**: use the field, or [`offsetof`](#field-offsets-offsetoft-f-6721).
- **Packed means unaligned**: a `u32` after a `u8` sits at offset 1. A plain field access is fine on every target, but
  an atomic or a futex word needs its natural alignment: declare it first, or pad explicitly (`_pad: u8; _pad2: u16;`).
- **`u8` / `u16` / `u32` and `f32` fields took 8 bytes before 6.7.10**, which matters for a file or a wire format
  written with `sizeof` by an older build.

**A struct defined twice** with another layout warns,
`struct 'X' redefined with a different layout — the FIRST definition is the one used`. Another layout is another kind,
field count, field name or field type (an untyped field against an `f64`, a `bool` or a `*T`, or a `*T` with another
pointee). `u64` and `i64` compile alike and do not warn.

**f64 fields are typed; `#derive(accessors)` getters are not.** `p.x + p.y` is a float add. A generated getter is
`load64(...)` and stays untyped on purpose, so `P_x(&p) + P_y(&p)` is an integer add: code compares getter results bit
for bit. For float arithmetic hold the result in an `f64` variable (`var x: f64 = P_x(&p);`) or use the field.

### Array fields: `name: T[N]` (6.7.22)

A struct or union field can be a fixed array, stored inside the struct and subscripted like a local one:

```cyrius
struct Ledger { active: bool; offset: f32[12]; mult: f32[12]; }    # 8 + 48 + 48 = 104 bytes

fn scale(p: *Ledger, k: f32): i64 {
    for (var i = 0; i < 12; i += 1) { p.mult[i] *= k; }            # through a pointer
    return 0;
}
fn main(): i64 {
    var l: Ledger;
    l.active = true;
    for (var i = 0; i < 12; i += 1) { l.offset[i] = 0.5; l.mult[i] = 2.0; }
    scale(&l, f32_from(1.5));
    var m: Ledger = l;             # the elements are copied with the struct
    l.mult[0] = 9.0;               # m.mult[0] is still 3.0
    l.offset = m.mult;             # a whole array field from a field of the same T[N]
    return f64_to(f32_to(l.offset[0]));                            # 3
}
```

- **The element `T`** is an integer (`i8`..`i64`, `u8`..`u64`), `f64`, `f32`, `bool`, or a struct or union declared
  above (`pts: Pt[4]`: [below](#array-fields-of-structs-s-sn-6722)). Any other is refused by name. An array field in a
  generic struct is refused too.
- **`N`** is an integer const expression, as the size of `var a: T[N]` is. It may be 0: the field takes no byte. The
  whole struct stays under 2 GiB. One dimension only: for `m: f32[4][4]` declare `m: f32[16]`.
- **Storage** is N × `sizeof(T)` bytes, packed like every field. `sizeof(S)`, `offsetof(S, f)`, a `*S`'s step and the
  by-value class all count it. In a union it is one member.
- **`s.w[i]`** is read, assigned and compound-assigned as a local `T[N]`'s element is
  ([Subscripts](#subscripts-ai-6612-pi-678)): through a struct variable, a `*S`, `self`, a chain, a closure's capture
  and a call's result (`mk().w[i]` is read; assigning into that temporary is refused, while `gp().w[i] = v` through a
  `: *S` call stores). The [bounds-checked mode](#the-bounds-checked-mode-678) checks it against the exact N, through a
  pointer as well.
- **The whole field** `s.w` is not a value (`array field 'w' used as a value - ...`). One thing is done with it: it is
  assigned from another field of the identical `T[N]`, which copies every byte. No function takes or returns a `T[N]`:
  pass `&s + offsetof(S, w)` and N (`var q: *f32 = &s + offsetof(Ledger, mult);`).
- **A positional literal** lists the elements where the field stands: `struct Ring { head; slot: i64[3]; }`,
  `Ring { 0, 7, 8, 9 }`. The named form takes no array field.
- **A `#derive`** takes an array field whose `N` is a written number: [its accessors](#derive-accessors) take an index,
  and [its JSON codecs](#derive-serialize-on-a-struct) write and read a JSON array of exactly N elements.

### Array fields of structs: `s: S[N]` (6.7.22)

An array field's element may be a struct or a union. Its N records are stored in the struct at stride `sizeof(S)`, by
the rules above:

```cyrius
struct Pt { x: i32; y: i32; }
struct Path { n; pts: Pt[3]; closed: bool; }       # 8 + 3 * 8 + 8 = 40 bytes

fn main(): i64 {
    var p = Path { 3, 1, 2, 3, 4, 5, 6, false };   # every element's fields, in order
    var a: Pt = Pt { 7, 8 };
    var q = Path { 3, a, a, 5, 6, true };          # or a whole Pt for an element
    var e: *Pt = &p + offsetof(Path, pts);         # element 0; e + i is element i
    e = e + 2;
    e.x = 50;                                      # p.pts[2].x
    q.pts = p.pts;
    return load32(&q + offsetof(Path, pts) + 2 * sizeof(Pt));      # 50
}
```

- **`s.pts[i]` is refused by name**, as `a[i]` on a local `Pt[N]` is, and so is `s.pts[i].x`. An element is reached
  through a `*Pt`, as above, and its index is not checked there.
- **In a positional literal** an element takes its fields' values in order, or one whole value of its type.
- **`#derive(Serialize)` / `#derive(Deserialize)`** write and read it as a JSON array of exactly N objects, through the
  codecs of `Pt`, which is `#derive`d above. **`#derive(accessors)`** refuses it by name.

### Field offsets: `offsetof(T, f)` (6.7.21)

`offsetof(T, f)` is the byte offset of field `f` in struct (or union) `T`: a compile-time integer, taken wherever
`sizeof(T)` is — an expression, a `const`, an enum value, an array size, a `case` label, `#assert`. `f` is a path
through inline struct fields:

```cyrius
struct V3 { x: f32; y: f32; z: f32; }
struct Q4 { x: f32; y: f32; z: f32; w: f32; }
struct Bone { id; parent; length: f32; mass: f32; pos: V3; rot: Q4; }   # 52 bytes
const ROT_Y = offsetof(Bone, rot.y);    # 40: rot at 36, y at 4 in Q4

fn set_rot_y(p: *Bone, bits): i64 {
    var a = p;                          # an untyped copy: `a + n` steps bytes, `p + n` steps n Bones
    store32(a + offsetof(Bone, rot.y), bits);
    return 0;
}
fn parent_of_seven(): i64 {
    var o: Bone;
    store64(&o + offsetof(Bone, parent), 7);   # a struct value: its address plus the offset
    return o.parent;                    # 7
}
```

A handle adds the offset to itself, `h + offsetof(Bone, parent)`. A path steps only through inline fields: a hop through
a `*T`, `Str` or `Vec` field is refused (*offsetof: field 'next' of 'Node' is a pointer - a path steps only through
inline struct fields, ...*), and so are a hop through a scalar, an unknown field and a `T` that is no struct. `T` may be
a generic instance (`offsetof(Box<Q4>, n)`), or a generic fn's type parameter: such a fn has no instance at a scalar
([Generic Functions](#generic-functions)). A union's members are all at its own offset.

### Where a struct lives (v6.6.5)

A struct declared inside a fn — `var p = Point { 1, 2 };`, `var p: Point;`, `var p: Point = q;` — is a **per-call frame
object**: fresh on every call, private to the thread, visible only in its own scope. A struct declared at TOP LEVEL is
one shared object in the data section. Take the address of either with `&p`. Pass it to a `q: Point` parameter and the
callee gets its own copy; pass `&p` to a `q: *Point` and the callee works on `p` itself.

**Inline or handle.** A struct variable is one of two things, at every size, and its declaration decides which:

- declared from a struct **value** of its type, it is **inline**: it holds its own bytes, a copy;
- declared from **anything else**, it is a **handle**: its slot holds the address of the struct that it reads and
  writes.

| `var q: S8 = ..` | `q` is |
|---|---|
| a literal; an inline variable, a by-value parameter, a closure's captured copy; a struct-typed field `b.v`; a call, method, operator or if-expression that returns the struct, and `fncallN(&f, ..)` / `callptr(&f, ..)` | inline, a copy |
| a `*S8` NAME, or a dereference of one in any spelling: `p`, `*p`, `*(p + 1)`, `*h.p`, `*gp()`, `*pp` | inline, a copy of what it points at |
| `alloc(..)`, `&x`, an untyped value, a call that returns a `*S8` or an untyped value, a call through a fn pointer in a variable | a handle |
| an integer | a handle to that address: `0` is the null handle, and `var a: Num = 1;` points at address 1 (write `Num { 1 }`) |
| another handle | a second handle to the same struct |
| the address of ANOTHER struct, a pointer to one, `&p` of a pointer or a handle | refused |

A byte buffer, a scalar and an array of numbers have no struct type, so `var q: S8 = &buf;` lays S8 over the buffer.
With no initializer, `var p: Point;` is inline.

```cyrius
struct S8 { v; }
fn demo(): i64 {
    var h = alloc(8);
    store64(h, 7);
    var q: S8 = h;           # a handle: q.v reads h's word
    q.v = q.v + 30;          # writes the heap object
    var c: S8 = q;           # binds: c is a second handle to it
    var l: S8 = S8 { 1 };    # inline (a literal)
    l = q;                   # copies the struct q points at
    return load64(h) + c.v + l.v;   # 37 + 37 + 37 = 111
}
```

**A handle used as a value is the struct it points at**: as an argument, a returned value, an operator's right operand
and the source of a copy. As an operator's LEFT operand it is pointer arithmetic (no dispatch), and `&q` is its slot.
For a private copy of a handle's struct write `var q: P3 = *a;`.

At top level the same table holds. The source must be declared ABOVE the copy
(`cannot copy-init 'G' from a global declared below it`), because globals are initialised in order; a source of 8 bytes
or less that the image holds from the start (a literal of constants) may stand below. `var G: *S8 = P;` aliases what
`var G: S8 = P;` copies.

### Assigning structs, handles and pointers

**An assignment between a pointer and a struct copies the struct**, at every size:

| Left | Right | What happens |
|---|---|---|
| a struct value: an inline variable, a by-value parameter, a struct-typed field, `*p` | a struct value, a handle, a `*P3` (a name, a field, a call, `p + 1`), `*p`, `&l`, the address of an array of the struct | the struct is copied |
| a handle, a `*P3` | a struct value | copied INTO the struct that the left side points at; it still points there |
| a handle, a `*P3` | a handle, a `*P3`, `&l`, `alloc(..)`, an untyped address, `0` | rebound: it points at the other |
| a `*P3` slot reached through a dereference or a field, `*ppq`, `w.pq` | a struct value | copied into the struct that the slot points at |
| a `*P3` DECLARED from an inline struct value, a literal's `*P3` element, `return s;` from a fn returning `*P3` | an inline struct value or a struct-typed field | takes its ADDRESS |

- **It is so in a fn, at top level and in a `for` step.** At top level a call, method or operator result over 8 bytes
  has no frame to land in and is refused.
- **Another struct's value or pointer is refused by name**: *cannot copy '&z' into a variable of a different
  struct/vector type: 'q'*, *cannot copy 'mkq' into a struct field of a different struct type: 's'*. So is a pointer of
  another depth: `&p` of a pointer or a handle, a `**P3`. A HANDLE of another struct still rebinds a handle. To lay a P3
  over another struct's memory, go through an untyped name: `var w = &z; a = w;`.
- **A call that returns several values is no struct**: *a multi-value call 'mk' is not assigned to struct 'P2' - bind it
  first*.
- **What points at no struct is one word**, stored in the first field: the address of a scalar, a tuple, a vector or an
  array of numbers, a `*i64`, an untyped word. ⚠ So is an if-expression of pointers: bind the pointer first,
  `var p: *P3 = if (c) { &l } else { &m }; q = p;`.
- **An address of the frame does not leave it.** `return l;` of an inline local, or of its field, from a fn returning
  `*P3` is refused: *cannot return the inline P3 'l' from a fn returning \*P3 - it lives in this frame and would dangle
  (return a handle: ..)*. An inline global's address is static and may be returned. A field of a call's result lives in
  a temporary and has no address to store.
- A copy moves exactly `sizeof(S)` bytes. A field of 3, 5, 6 or 7 bytes, or of none, never touches its neighbour, and
  the bytes past a struct of 8 bytes or less in its word are 0. (Before 6.6.10 a copy into a struct-typed field stored
  one word.)
- `Str` is a handle by name: `a = b` between two of them rebinds. An inline `Str` assigned to one binds it to that
  header ([An inline `Str` passes its header](#an-inline-str-passes-its-header-6713)).

**`var q: P3 = a;` and `q = a;` differ on purpose.** The declaration takes its storage from its source, so from a handle
it declares a second handle. The assignment cannot change what `q` already is.

### What `*` gives on a struct

- **`*p` of a `*S` and `*q` of a handle are the struct value**, at every use: `var l: P3 = *q;` is l's own copy,
  `o.s = *q` copies, `f(*q)` passes the struct, `return *q;`, `(*q).y`, `*q + l` calls the operator fn. `*p` of 1 to 7
  bytes reads only its own bytes. An untyped `var x = *q;` takes the first word, and where a word is wanted `*q` is
  refused as a struct is.
- **`**pp` of a `**S` is the struct value too**, and `*pp` is the `*S` that it reads.
- **`*t` of an INLINE struct is refused**: *cannot dereference 't': it is an inline struct value (struct 'P3'), not a
  pointer - use 't' itself, or '&t' for its address*.

**A store through a `*S` copies the struct.** `*p = v` — with `p` a local, a parameter, a global, `*(p + n)`, `*gp()`,
`*w.p`, `**pp`, `*self` in a method, or a handle — copies exactly `sizeof(S)` bytes from any `S` value that `G = v`
takes. `*p = q` copies the struct that `q` points at; `p` still points where it did. A struct of another type is
refused, and so is `*p += v`: write `*p = *p + b`. Any other value is stored as one word of at most `sizeof(S)` bytes:
`*p = 0` clears a 3-byte struct's 3 bytes, and a 16-byte struct's first 8.

**A dereference of an address-of is the struct it names.** `*(&x)` is `x`, with x's type, wherever a value or a
destination is wanted: an inline struct, an inline `Str`, a typed pointer (`**(&p)` is `*p`), an array of structs (its
first element), and a scalar at its own width and type — a narrow integer, an `f64` / `f32`, a `bool` — a closure's
captured copy too. `*(&x) OP= v` is judged as `x OP= v` is. `*(&h)` of a handle is the word in its slot. `&x + n` is a
byte address, so `*(&x + 8)` is the word there.

### Returning a struct by value (v6.6.6)

A fn declared `: Point` returns the struct itself. One of 8 bytes or less travels in one register, one of 9 to 16 in
two, and a larger one through a hidden pointer that the caller supplies. The call may be written anywhere in a fn: the
result gets storage wherever it is. That holds for a plain call, a method and an overloaded operator:

```cyrius
struct P3 { x; y; z; }
fn mk(a): P3 { var p: P3; p.x = a; p.y = a + 1; p.z = a + 2; return p; }
fn take(q: P3): i64 { return q.z; }
fn fwd(a): P3 { return mk(a); }       # forwards the whole struct
fn P3_add(a: P3, b: P3): P3 { var p: P3; p.x = a.x + b.x; p.y = 0; p.z = a.z + b.z; return p; }

fn f(): i64 {
    var p: P3 = mk(1);                # every field
    p = mk(5);                        # assignment copies every field (p may appear in the args)
    var z = take(mk(7));              # a `q: P3` param receives the result — 9
    var x = mk(9);                    # inferred as a P3
    var s: P3 = p + x;                # an operator returning a P3 — s.z is 18
    return z + p.z + mk(3);           # behind an integer, a struct is its FIRST word (3)
}
```

**An untyped declaration takes the struct's type**: `var x = mk(9);` is a `P3`, and so for a whole method chain, a whole
operator result, an if-expression whose branches are a struct of 8 bytes or less, a call through `&f`, and a copy of a
struct variable (`var q = p;`), in parentheses or not. It does not for a handle or a `*T` (`var q = h;` is the address),
and not when the value only begins with such a call (`var r = mk3(4) - s;` with an integer operator fn is an integer).

**At top level there is no frame.** A result of 8 bytes or less is stored in the global, which is that struct
(`var x = mk1(30);`, then `x.a`), and a `Str` call's global is a `Str`. A larger result is refused wherever it stands:
*'mk2' returns a struct by value, and a struct result needs storage in a fn's frame — call it inside a fn*. An untyped
global declared from a NAME keeps its first word (`var H = G;`): write the type.

**What a struct fn may return:**

- a value of its struct: a local, a parameter, a global, a struct-typed field, a call, a method or an operator result;
- a pointer to its struct, which returns a copy of what it points at: a `*S`, a handle, `*p`, `&s` of an inline struct;
- when the struct has 8 bytes or less, an untyped word.

Each returns a copy, so writing the result leaves the source as it was. Anything else is an error that names what it
got, another struct's value or pointer included: *a fn returning the struct `S8` takes a value of that struct, or a
pointer to one — got `u` (a `U8`)*. ⚠ Three that look right are not:

- `return (a, b);` and `ret2(a, b)`: *`(a, b)` is a tuple, another type*. Build the struct and return it.
- `return &q;` of a handle, a `*T` or a name that holds no struct: *`&q` is the address of q's slot, not a struct —
  return q*.
- `return &w.s;`: a field's address is not taken; write `return w.s;`.

### A struct result through a fn pointer

**With the callee written `&f`** — `fncall1(&mk, 5)`, `callptr(&mk, 5)`, `callptr((&mk), 5)` — the compiler knows the
callee, and the result is typed as the direct call's (6.7.11): a struct, a `*T` that steps and dereferences as one, an
`f64`, a `bool`, a `Str`, a `: stack` pair. It goes wherever `mk(5)` goes and takes `.field`, `.method(..)` and `[i]`.

**Through a callee held in a variable** (`var fp = &mk; callptr(fp, 5)`) the result is one untyped word. That is right
for a callee that returns a pointer or an integer: `var p: P3 = callptr(fp, 5);` binds a handle to what `fn gp(a): *P3`
returns. ⚠ It is NOT supported for a callee that returns a struct by value, which faults. There, receive a 9-16 byte
struct's two words (`var a, b = fncall1(fp, 5);`), or give the target an out-pointer and have it store the fields:

```
fn mko(a, out: *P3): i64 { out.x = a; out.y = a + 1; out.z = a + 2; return 0; }
# var p: P3 = P3 { 0, 0, 0 };  var ig = callptr(fp, 5, &p);
```

The `f` of `&f` is what the `&` operator finds: a local, a capture or a global named `f` is a variable, and the callee
is then one held in a variable.

### A struct over 8 bytes is not a word

A struct over 8 bytes, or a call that returns one, is refused wherever one word is wanted. The error names the value as
written and what receives it:

| The struct goes into | Message |
|---|---|
| a declaration of another type, `var x: i64 = mk(9);` | `cannot initialise 'x: i64' from 'mk', which returns the struct 'P3' - declare 'x: P3' or bind a field` |
| an assignment, plain or compound, to a scalar, a pointer to no struct or an untyped name | `cannot assign 'x' from 'mk', which returns the struct 'P3' - declare 'x: P3' or bind a field` (`which is the struct 'Q'` for a value that is no call) |
| a field, an element, a literal's element, a store through a pointer to no struct | `cannot assign 'w.n: i64' from 'mkp', which returns the struct 'P2' - store it through a '*P2' or bind a field` |
| `var p: *P2 = mkp();`, and any other pointer from a call | `.. - declare 'x: P2' and take `&x`` |
| a parameter declared an integer, a float, an enum, `cstring`, `Vec`, `Result`, `Option` or `Tagged`; a builtin's argument | `a struct value cannot be passed to an integer parameter - 'q' is the struct 'Q', passed to parameter 'x' of 'take'` |
| `return` from a fn declared a scalar, or a call from one declared a pointer | `a struct value cannot be returned as i64 - ..` |
| a condition, an index, a range bound, a `match` subject, the left operand of an operator that does not dispatch | `a struct value cannot be used as an integer - ..` |

Bind the field that you want (`var x: i64 = mk(9).z;`), or declare the struct.

**Still a word:**

- a struct of 8 bytes or less, which is its one word, a `Str`, a handle and a `*T`;
- an argument for an UNTYPED parameter, or for a callee held in a variable, takes the first word (not so an enum
  variant's constructor, `Ok(q)`, `V(q)`, which refuses a struct of any size);
- the word behind an integer operator or under `-`, `~` or `!`: *An integer operator's result is an integer*,
  [below](#operators-on-structs);
- a fn with no declared return hands back both words of a 9-16 byte struct: `var a, b = f();`.

**In a generic fn** a name typed by a type parameter is judged at each instance. A generic that needs a struct at its
`T` — it stores a struct over 8 bytes in a `T`, returns one through `: T` or `*T`, or reads `x.field` of a `T` — has no
scalar instance: `g(5)` is refused at the call, *generic 'g' has no i64 (or other scalar) instance*, with a note that
names the line.

### Struct arguments

**An argument is checked against its parameter.** A struct of another type is refused by name, as the same copy into a
variable is: `bq(p)` with `p: Pt` and `fn bq(b: Q)` is
`cannot pass 'p' to a parameter of a different struct type in a call to 'bq'`. It covers every argument that has a
struct type — a variable, a handle, a pointer, a global, a capture, a field, a call, method or operator result — in a
call, a method's `self` and arguments, a tail call and an operator's operands. A generic instance is its own struct: a
`Box<Pt>` is not a `Box`.

| Parameter | Takes | Refuses |
|---|---|---|
| `b: S`, by value | an `S`; a pointer to one (`&s`, a `*S`, a handle), whose struct is copied; an untyped address; for an S of 8 bytes or less any word | another struct, or a pointer to one; a pointer of another depth; for a larger S a number, a bool or a constant: *cannot pass an integer to struct parameter 'o' of 'take' - it takes the struct 'R'* |
| `p: *S` | an `S`, whose address is passed; a `*S`, a handle, an untyped address, `0` | another struct, or a pointer to one; a pointer of another depth |
| `p: *i64`, or any `*T` whose T is no struct | `&s` | a struct value: *cannot pass 's' to a parameter that is not a pointer to its struct type in a call to 'ri' - pass &s for its address* |
| untyped | an `S`'s first word; an address | |

⚠ An untyped variable that holds 0, passed for a by-value struct over 8 bytes, faults in the callee, which copies the
struct on entry.

### Pointers to structs: the type and the depth

**A pointer to one struct is not a pointer to another** (6.8.6), as an argument or anywhere a pointer is stored:

```
struct Size { w; h; }
struct Pos { y; x; }
fn width(s: *Size): i64 { return s.w; }

fn main(): i64 {
    var at = Pos { 7, 3 };
    var s: *Size = &at;     # error: cannot initialise 's: *Size' from '&at', a '*Pos' - a pointer to a different
    return width(s);        # struct type
}
```

It is one error, at the value, in a declaration, an assignment, a `for` step, a field (`h.p = q`), an element of a
struct literal, a store through a pointer to a pointer (`*pp = q`), a `return`, and one value of several. The value may
be `&z`, the address of an array of `Z`, a name, a field, a call, `*qq`, `q + n`, any of these in a branch of an
if-expression, or a HANDLE of another struct. A generic instance is its own struct here too. In a generic, what is wrong
at one type is said when the generic is used at that type.

**Nor is a pointer of another depth**: `nc4(&pq)` with `pq: *Pt` into `p: *Pt` is
`cannot pass '&pq', a '**Pt', to a '*Pt' parameter in a call to 'nc4' - a pointer of another depth`, and a declaration,
an assignment and every store above say the same. The `&` of a handle is the address of its slot, a `**Pt`.

**What passes:** a pointer to the slot's own struct at its own depth, a handle of it, `*pp`, `**pp` (the struct value,
whose address a `*Pt` takes), an inline struct, `0`, `alloc(..)`, an untyped name, a byte address (`&z + n`, a word's
`&i`), a `*i64`.

**To read one struct's memory as another on purpose, go through an untyped name:** `var a = &at; var s: *Size = a;`. The
second line warns *assigning non-pointer to typed pointer*: it says that a type is given up.

### A by-value struct parameter is a copy

**`q: P3` is the callee's own struct**, at every size. A larger one travels by address, and the callee copies it into
its frame on entry; from there `q` is an ordinary local. Writing `q.z = 5` never reaches the caller's struct, whatever
the argument was: a variable, a global, a handle's heap object, a parameter passed on, a typed `self: P3` receiver, a
pointer. `&q` is the address of the copy. A callee that must change the caller's struct says so in its signature:
`fn bump(p: *P3)`, called `bump(&p)`, or a method with an untyped `self` or `self: *T`. An `async fn` refuses such a
parameter over 8 bytes.

**A by-value argument is its value where it is written.** `rd(b, bump(&b))` passes `b` as it was before `bump` ran: when
a LATER argument may write memory, the struct is copied where it stands first. ⚠ In a tail call that copy lives in the
frame that the `jmp` would free, so `return f(b, .., bump(&b))` is an ordinary call and costs a stack frame. To keep the
`jmp`, bind the later argument first: `var a2 = w(acc); return f(G, n - 1, a2);`.

A later argument counts as a write when it stores or assigns, applies `+ - * /` to a struct, holds an if-expression, a
block, a struct literal, a `?` or a builtin other than the loads and `f64_add` .. `f64_neg`, or calls a fn that may
write. A callee is read as writing nothing only when it is plain: it returns nothing or one scalar, takes no defaults,
assigns only its own scalar variables, makes no store, no indirect call and no closure, and calls only such fns.
Anything else in it — a method call, recursion, a `match`, a `for .. in`, a `defer`, an assigned `*T` — counts as a
write.

### Vector values: what carries one

A vector local, parameter or fn (`f64v2`, `f64v4`, `f32v4`, …; [SIMD Vectors](#simd-vectors)) holds 16 or 32 bytes, and
the compiler moves them only from a source that IS that vector:

- a local or a by-value parameter of the type, or a closure's captured one;
- a call declared to return it: by name, an explicit instance `mkg<i64>(..)`, a method on any receiver,
  `fncallN(&f, ..)` / `callptr(&f, ..)` with the callee written `&f`;
- a dereference of a pointer to it: `*p`, `*(p + n)`, `**pp`, `*gp(p)`, `*h.pv`, `*&w`.

Parentheses around the whole source change nothing. These are what `var v: f64v2 = ..;`, `v = ..;`, `*pv = ..;` (which
copies all the lanes, as a store through a `*S` does) and `return ..;` from a vector fn take. An **untyped**
`var x = ..;` from any of them is a local of that vector type. Everything else is refused by name — a word, a struct,
another vector even of the same size, a call through a fn pointer held in a variable — *a value-form vector local is
initialised only from a local of its type, a call declared to return it (..) or a dereference of a pointer to its type
(`*p`) - got `5`*, *cannot copy 'q' into a variable of a different struct/vector type: 'v'*.

- **Through a fn pointer held in a variable**, give the target an out-pointer and have it store the lanes:
  `var v: f64v2 = mkv(0, 0); var ig = callptr(fp, &v, 41, 7);`.
- **`return (a, b);` and `ret2(a, b)` build no vector**: they are two integer registers. Store the lanes into a local
  and return it.
- **There is no vector `+`**: `mkv(41, 7) + 1` and `*pv += 1` are refused. Use the packed-op builtins.
- **At top level there is no frame**, so a vector is made and copied inside a fn. A call that nothing receives,
  `mkv(41, 7);`, runs there too.

**A vector is not a word either.** As an argument for a parameter that takes a word (untyped, integer, float), a
builtin's argument, a `return` from another fn, a declaration, assignment or store to anything that is no vector, an
operand, a condition, an index, a range bound, a tuple's or a literal's element, it is refused at the value: *a vector
value cannot be passed to an integer parameter - 'w' is a vector, passed to parameter 't' of 'take'*, *a vector value
cannot be returned as i64 - 'mkv' returns a vector*, *vector type does not match the declared type - 'w' is a vector*.
Bind it and read its lanes through its address: `load64(&w)`, `load64(&w + 8)`. The name of an ARRAY of vectors is
refused in the same places; pass `&wa`, and `&wa + 16` for element 1.

### Array locals over the frame budget

⚠ **An array local over the per-fn frame budget (about 120 KB) gets STATIC storage** — one buffer shared by every call
and every thread — and the compiler says so, at the declaration:

```text
warning:<source>:12:15: array local over the per-fn frame budget gets STATIC storage: one buffer shared by all calls and all threads; use alloc() for per-call storage
        var bigbuf[200000];
                  ^
```

Its name is still scoped to its fn. Use `alloc()` when you need per-call or per-thread storage for a buffer that large.
The same applies to every array local when `CYRIUS_STACK_ARRAYS=0` is set.

### Operators on structs

`a + b` with a struct on the left calls the fn `T_add` of the left operand's struct `T`; `-` calls `T_sub`, `*` `T_mul`
and `/` `T_div`:

```cyrius
struct H { v; }
fn H_add(a, b) { return a + b; }        # required — `h + 3` below dispatches here

fn f() { var h: H; h.v = 5; return h + 3; }
```

- **The left operand** is any struct value: a variable, a by-value parameter, a closure's capture, a field (`w.s + a`),
  a dereference (`*p + a`), a call's, method's or operator's result. A handle, a `*T` and a `Str` are addresses there,
  and `+` is pointer arithmetic.
- **Without the fn** the build fails, *refusing to emit binary with 1 reachable undefined function(s)*, naming `H_add`.
- **An operator fn takes exactly two parameters.** Each operand meets its parameter's rules as an argument of the call
  does. A struct over 8 bytes is passed by address: a write through a `*T` first parameter reaches the field or the
  pointee. ⚠ An UNTYPED parameter takes the address too, where the call `P3_add(a, b)` passes the first word: declare
  it, `a: P3`.
- **Operators group as they do on numbers**: `*` and `/` before `+` and `-`, a chain left to right. Each result picks
  the next operator: a struct result dispatches again, and a scalar goes on as that scalar, so `q * q * 2.0` with
  `fn mul(self, o: R): f64` is the dot product times 2.0. `v * n / 4` is `(v * n) / 4`.
- **`%`, the shifts, `*|` and `*?` have no struct form**, nor have `& | ^`, comparisons and `&&` / `||` for a struct
  over 8 bytes: `v * n % 4` is refused, *a struct value cannot be used as an integer - 'W_mul' returns the struct 'W',
  the left operand of '%' - ..*. Write `v * (n % 4)`.
- **An untyped declaration** from an operator result takes the operator fn's return type.
- **A generic operator fn** binds its type parameters as its call does, the left operand being argument 0 and the right
  one argument 1 (6.7.16):

  ```cyrius
  struct G1<T> { v: T; }
  struct P1 { a; }
  struct Pt { a; }
  fn P1_add<T>(l: P1, r: T): G1<T> { var g: G1<T>; g.v = r; return g; }

  fn f(): i64 {
      var b = P1 { 30 };
      var p = Pt { 33 };
      var y = b + p;          # P1_add<Pt>: y is a G1<Pt>, y.v.a reads 33 — as P1_add(b, p)
      var n = b + 3;          # T binds i64: the base, n.v is 3
      return y.v.a;
  }
  ```

**An integer operator's result is an integer.** With an integer on the left, `n - s` is arithmetic on the struct's first
word, and the result is an integer, so `n - s + 10` is `(n - s) + 10`. `-s` and `~s` are operations on that word too, so
`-s + t` is an integer add, never `S_add`.

### What one spelling refuses, every spelling refuses (6.8.7)

A refusal is about the value, not about the way it is written. What a call by name is refused for, the same call through
`fncallN(&f, ..)` / `callptr(&f, ..)`, a method on any receiver, a value in parentheses, an explicit instance, a branch
of an if-expression and a closure's body are refused for, once at each wrong value and in the same words:

| written so | is judged as |
|---|---|
| `if (c) { fncall1(&mt, 6) } else { .. }`, `mt` returns a struct over 8 bytes or a vector | `{ mt(6) }` |
| `if (n) { v } else { w }` in a closure that captured the vectors | the same in the function |
| `tk((s).vv(5))`, `o.a = (*p).vv(5);`, `vv` returns a vector | `tk(s.vv(5))` |
| `o.s = (mv(5));`, `*p = (mv(5));` | `o.s = mv(5);` |
| `\|z\| mk() & 127`, `mk` returns a struct over 8 bytes | `\|z\| { return mk() & 127; }` |
| `idv<i64>(t)`, `pick(1, t)`, `t` a struct over 8 bytes for a parameter `: U` that the call makes an integer | `w(t)` with `fn w(n: i64)` |
| `var p: *P = &az;`, `take(&az)`, `az` an array of another struct | `&z` |
| `o = &z;`, `h = &z;`, `var x: P = if (c) { &z } else { .. };`, `z` another struct | `o = pz;` with `pz: *Z` |
| `var x: P = &p;`, `o = &p;`, with `p` a `*P` or a handle | `var x: P = pp;` with `pp: **P` |
| `var a, b, c = callptr(&two);`, `return callptr(&one);` in a fn declared `: (i64, i64)` | `= two()`, `return one();` |
| `var x: P = callptr(&two);`, `take(fncall0(&two))`, `two` returns two values | `= two()`, `take(two())` |

What the language gives a meaning keeps it: a struct of 8 bytes or less is its word in an argument, an untyped parameter
takes the first word, and a callee held in a variable gives a word. To pass a word on purpose, name it: a field (`t.a`),
or `load64(&t)`.

And what one spelling gives, every spelling gives: a receiver in parentheses is the receiver, and so is a call, a
dereference or a pointer plus `n` that yields it. `var x = (l).f(5);` takes the f64 of `l.f(5)`.

### Parentheses, struct operands and `Str` fields (6.7.6)

**Parentheses around a whole struct source are transparent**, at every depth, for every source — a name, a field, a
call, a method or operator result, a literal initializer — into every destination: an argument, a field, a variable, a
declaration, an element of a literal, a `return`, a `for` step. Parentheses that are only PART of the source keep their
meaning: `sz((a) + (b))` adds first.

**A `.field`, a `.m(..)` or a `?` written after them sees through them too**: `(s).a`, `(*p).a`, `(mk1()).a`,
`(x + y).b`, `(gp()).a`, `(w.s).len`, `((s).me()).a`, `(s).m(x)?;`. Around a value that is no struct they are refused by
name.

Not transparent:

- **a destination**: `(n) = 7;`, `(*p) += 1;`, `(s.a) = 3;` are *an assignment's destination is not parenthesised -
  write `*p += 1`*, `(s).a = v;` is *write the store without them*, in a `for` step too;
- **a subscript's base**: `(pn)[0]` is refused; name the pointer first;
- **a field read as a statement**: `(s).a;`, as `s.a;`, is *the field read 'a' is discarded*. A call anywhere in the
  chain keeps the statement.

**A struct over 8 bytes is a right operand and a left operand wherever it comes from**: the result of a call, a method
or an operator lands in a frame temporary, whose address is passed. At top level there is no frame, so such an operand
is refused.

```cyrius
struct P3 { x; y; z; }
fn P3_sub(a: *P3, b: *P3): i64 { return a.z - b.z; }
fn mk3(v): P3 { var t: P3 = P3 { v, v, v }; return t; }
fn rd3(p: *P3): i64 { return p.z; }
fn demo(): i64 {
    var s: P3 = P3 { 9, 9, 9 };
    var q: P3 = (s);            # a copy, as `var q: P3 = s;`
    q.z = 4;
    return (s - mk3(4)) + rd3((q)) + s.z;   # 5 + 4 + 9
}
```

**A `: Str` field is a `Str` handle as a source.** `h.name` into a `Str` parameter, variable or field, or an untyped
one, is the handle. Into a struct VALUE of another type it is refused by name, as a `Str` variable is.

## Strings

```
syscall(1, 1, "hello\n", 6);   # Write to stdout
# Strings are null-terminated in the data section
```

### Escape sequences

| Escape         | Byte(s)        | Notes                                |
|----------------|----------------|--------------------------------------|
| `\n`           | `0x0A`         | newline (LF)                         |
| `\r`           | `0x0D`         | carriage return                      |
| `\t`           | `0x09`         | tab                                  |
| `\0`           | `0x00`         | NUL byte                             |
| `\\`           | `0x5C`         | literal backslash                    |
| `\"`           | `0x22`         | literal double-quote                 |
| `\'`           | `0x27`         | literal single-quote                 |
| `\a`           | `0x07`         | alert (BEL)         (v5.7.13)        |
| `\b`           | `0x08`         | backspace           (v5.7.13)        |
| `\f`           | `0x0C`         | form feed           (v5.7.13)        |
| `\v`           | `0x0B`         | vertical tab        (v5.7.13)        |
| `\x##`         | one byte       | exactly 2 hex digits, e.g. `\x1b`    |
| `\u####`       | 1-3 UTF-8 b    | exactly 4 hex digits (BMP)           |
| `\u{...}`      | 1-4 UTF-8 b    | 1..6 hex digits, up to `\u{10FFFF}`  |
| `\` + newline  | `0x0A`         | KEEPS the newline (not a C splice)   |

That is the whole list. **Any other byte after a `\` is a lex error**
(`unknown string escape`, pointing at the backslash) since v6.6.11;
before that it was stored with the backslash dropped, so `"ab\q"`
compiled to `abq`. A `\` at the end of a line inside a string is an
escape that keeps its line feed (`\` + CR LF keeps both bytes): the
string still contains the newline, it is not joined to the next line.
A newline inside a string, raw or escaped, is counted as a source
line, so diagnostics after a multi-line string name the right line
(and the right file) — before v6.6.11 every later token was reported
one line high per newline.

`\u` codepoints in the surrogate range `D800..DFFF` and any
`\u{...}` codepoint > `U+10FFFF` are lex errors. Malformed
hex digits, missing closing `}`, empty `\u{}`, and 7+ digit
`\u{...}` are lex errors. UTF-8 bytes in source are passed
through verbatim inside string literals — escapes are
optional, not required.

```
# ANSI alt-screen-enter — the canonical example.
syscall(1, 1, "\x1b[?1049h", 8);

# Smiley face emoji (U+1F600) as 4 UTF-8 bytes.
var s = "\u{1F600}";

# Three forms of "é" (U+00E9), all equivalent at the byte level.
var a = "é";          # literal UTF-8 in source: C3 A9
var b = "\u00e9";     # 4-hex form:               C3 A9
var c = "\u{e9}";     # braced form:              C3 A9
```

### String literals joined by `+` (6.7.19)

Two or more string literals joined by `+` are **one** literal: the bytes of each piece in order,
one NUL after the last, interned once — `"ab" + "c"` is byte-identical to `"abc"` and the same
pointer. This is how a long message fits the 120-column line without `#skip-lint` (which mutes
every lint rule on its line) or text assembled at run time:

```
var usage = "usage: klug [-w|--warn] [-e|--err] [-h|--help]\n" +
    "  (no flags)   dump the whole kernel log\n";
help_operands("With no operand, reads stdin. With several, a total line is printed. " +
  "With no count option, lines, words and bytes are shown.");
var t = "a"
    + "b" + "c";      # the `+` may end a line or begin the next
```

- **Between the pieces** only spaces, tabs, CR, LF and `#` comments may sit, around one plain
  `+` (`+%`, `+|`, `+?`, `+=` and `++` are not joins). Any number of pieces; empty ones are fine.
- **Each piece is complete before it joins.** Its escapes resolve inside it, so an escape never
  crosses a boundary (`"\x4" + "1"` is still `\x escape: bad hex digit`), and `\` + newline keeps
  its newline inside its piece, as above.
- **What stops a join**: an include boundary (an included file's last `"a" +` never takes the
  includer's `"b"`), an attribute word (`#assert`, `#inline`, …) between the pieces, and — for a
  literal opened on a line that carries an attribute — that line's end: `#assert 1 == 1, "a" +
  "b"` joins, but a piece on the next line does not (nor after a piece that itself spans a line
  break: the literal opened on the attribute's line). Any attribute counts: `#assert`,
  `#deprecated`, `#pe_import`, and code after `#inline` / `#must_use` / … on that line. A resolved
  `#ifdef` arm between pieces joins with the arm the preprocessor kept, the same way on every
  target.
- **A pair split by an include boundary or by an attribute line's end is refused** at its `+`,
  never compiled: `string literals joined by '+' must be separated only by spaces, line breaks
  and comments (an include boundary, an attribute, or the end of an attribute line ends the
  join)`. An attribute word between the pieces is itself the error, at the attribute
  (`unexpected #inline`). Before 6.7.19, `"ab" + "c"` compiled as the sum of the two addresses.
- **Not joins**: `"abc" + 1` is still a pointer offset (`load8("abc" + 1)` is `b`), a char
  literal never joins (`"a" + 'b'` is the pointer plus 98), and bare juxtaposition `"a" "b"`
  stays a parse error (`expected ';', got string`).
- **Diagnostics** place the literal at its first piece; an unterminated later piece is named at
  its own opening quote and line, and line numbers after a join are the source's.
- **Formatting**: at paren depth 0 a line continuing a join is canonical one step (+4) past its
  statement (a comment line between pieces too; an `#ifdef` arm's directive lines stay put);
  inside parens the usual continuation rule applies (2 per open paren, 4 accepted). `cyrius fmt`
  never joins or splits pieces.
- ⚠ **Compiler source cannot use it yet**: `src/` and the `lib/` files the compiler includes are
  also compiled by cybs (the seed's bootstrap compiler), whose lexer has no join, and seed → cybs →
  cycc must stay byte-identical. Everything else can, from 6.7.19.

Pinned by `tests/tcyr/crossos/string_literal_plus_join.tcyr` (every host) and
`tests/gates/frontend/string_literal_plus_join.sh` (the stops and the refusal on x86_64, aarch64,
cx and PE).

## Slices

```
include "lib/slice.cyr"

fn slices_demo(fd): i64 {     # a slice is a fn-local (6.7.8)
    # Two equivalent type forms:
    var s: [u8] = 0;          # bracket form
    var t: slice<i64> = 0;    # ident form

    # Slice points at backing storage. Convention: ptr@0, len@8.
    var data[5];
    store8(&data, 65); store8(&data + 1, 66);  # ...
    slice_set(&s, &data, 5);

    # Bounds-aware indexing — element-width-correct load (v5.8.15).
    # Out-of-range / negative idx → exit 134 + "slice bounds violation\n" to stderr.
    var b = s[0];           # = 65
    var c = s[2];           # = 67

    # Element stores (6.7.8) — checked the same way, in every mode.
    s[1] = 90;              # one byte: data[1]
    s[1] += 2;              # every compound operator: 92
    for (var i = 0; i < 4; s[i] = 0) { i = i + 1; }   # the for step too

    # Dot-syntax field access (v5.8.16). .ptr / .len only — other names error.
    var p = s.ptr;          # = &data
    var n = s.len;          # = 5
    s.len = 3;              # truncate the view
    s.ptr = &data + 1;      # rewrite view start

    # A slice from a slice: the pointer and the length (6.8.5).
    var r: [u8] = s;        # r.len is s.len
    r = s;                  # the same, over what r held
    r = 0;                  # empty: both words 0

    # A slice from an array with an element type: its address and its N (6.8.5).
    var tab: u8[4];
    var q: [u8] = &tab;     # q.len is 4
    r = &tab;

    # Slice-typed wrapper helpers (v5.8.18) — additive, take slice POINTERS.
    sys_read_slice(fd, &s);                 # read up to s.len bytes into s.ptr
    slice_copy_bytes(&dst, &src);           # memcpy with min-length cap
    slice_eq_bytes(&a, &b);                 # content equality
    return 0;
}
```

**A slice from a slice (6.8.5, the user's decision of 2026-12-25).** `var r: [T] = s;`, `u = s;` and a `for` step `u = s`
copy both words, so `r.len` is `s.len` and an index past it stops. `s` is a slice's name, in parentheses or not: a local, a
top-level slice, or in a closure the slice it captured (the copy has the length it was captured with). The copy is a second
view of the same elements, and setting a field of one leaves the other. The elements have to have one width, since a length
counts them: an `[i64]` into a `[u8]` is *slice 's' has 8-byte elements and goes into a slice of 1-byte ones*; write
`slice_set(&u, slice_ptr(&s), slice_len(&s) * 8)`. `[i8]` and `[u8]` take each other, and each reads as it is declared. In a
generic, a width that comes from `T` is judged in each instance: `var r: [i8] = s;` with `s: [T]` is right where `T` is `i8`.

**A slice from an array (6.8.5, the user's decision of 2026-12-25).** `var g: [T] = &b;`, `g = &b;` and a `for` step
`g = &b`, with `b` a fixed array `var b: U[N]`, give the slice `b`'s address and its length: `g.len` is N. `&b` is the whole
value, in parentheses or not; `b` is a local, a global, an array in static storage, or in a closure the array it captured
(the slice is then of the closure's copy). The slice is a view, so it is good as long as `b` is. The widths have to agree
here too: *array 'b' has 8-byte elements and goes into a slice of 1-byte ones*.

**`s = 0` empties a slice**: both words. The 0 is a literal, a const or an enum's constant, in parentheses or not. An
expression that comes to 0 (`1 - 1`) or a variable that holds it is another value.

**Any other value has no length and is refused (6.8.5):** *'p' has no length - write slice_set(&u, p, n)*. So is a variable
that holds an address, a `*T`, a call's result, `&b + 8`, a string literal, an array by its name (its first
element), and `&b` of a bare `var b[N]`, which states no element type. The value of an `if` is one of them, whatever its
branches are. A `Str` is no slice either: it is the address of its header, not of the bytes, so the advice is another:
*'st' is a Str, not a slice - write slice_set(&u, str_data(st), str_len(st))*. (`str_len` counts bytes: into a slice of
wider elements it says `n`.) A `Vec` is a word like any other to the compiler: `vec_as_slice(&u, v)` makes the slice of
its elements.

Where a word is wanted a slice's name is still its pointer: `var q = s;`, `f(s)`, `s + 8`. (In a closure that captured `s`
the name is refused there: write `s.ptr`, or `&s` for the address of the closure's copy. See [Closures](#closures).)
⚠ Through 6.8.4 a fn's `var r: [T] = s;` or `= &b;` or `= p;` put the
pointer in the length too, so `r[9000]` read past the elements, and a top-level one had the length 0; `u = s;` and `u = p;`
left `u.len` as it was; and `s = 0;` left `s.len`, so `s[0]` read address 0. A `u128` `x` was taken
too: a declaration put its low half in both words, `s = x;` put it in the pointer alone.

**Reads.** `s[i]` loads the element at `s.ptr + i * sizeof(T)` at T's width, after checking `i`
against `s.len` (out of range or negative: `slice bounds violation`, exit 134 — under the
[bounds-checked mode](#the-bounds-checked-mode-678) the mode's own `bounds: index …` line, same
exit). An `[i8]` / `[i16]` /
`[i32]` (or `slice<i8>` ..) element is **sign-extended** (6.7.8): a stored `-3` reads `-3` and
`s[0] < 0` holds, as for the same bytes in an `i8[N]` array, through a `*i8` or in an `i8` field. A
`u8` / `u16` / `u32` element zero-extends; an `f64` / `f32` / `bool` element is read as an untyped
word (its bits). ⚠ Before 6.7.8 a signed element was zero-extended — `-3` in an `[i8]` read `253` and
`s[0] < 0` was false; code that wants the unsigned value writes `s[i] & 0xFF` (`& 0xFFFF`,
`& 0xFFFFFFFF`) or declares the slice `[u8]`.

**A struct element.** `[Pt]` declares, and so does a generic struct instance — `[Box<i64>]`, `slice<Box<Pt>>`,
`[*Box<i64>]` (6.7.16, the user's D89; they were a parse error, *expected ']', got '<'*): the element is the instance,
its width the instance's size (a pointer element 8 bytes), its `<..>` read as any annotation's (`[Box<Nope>]` is
*unknown type 'Nope' as a type argument*). `s[i]` on an 8-byte struct element reads its word, on a 16-byte one its
address; an element of any other width (`[Box<Pt>]` and `[P3]` are 24 bytes, `[Box<i32>]` 12) is refused by name — *a
slice subscript reads a 1-, 2-, 4-, 8- or 16-byte element - this one is 24 bytes* — so read it at `slice_ptr(&s) + i *
sizeof(T)` (6.7.16); a store into a struct element is refused (below).

**A pointer element.** `[*T]` / `slice<*T>` is an 8-byte element whose `T` is read by name (an unknown one is *unknown
type 'Nope' as the target of pointer 's'*), and so is one behind any number of `*` (6.7.17, the user's D93,
2026-10-22): `[**i64]`, `[***i64]`, `slice<**i64>`, `[**fn(i64): i64]`, `[**Box<i64>]` each declare the same 8-byte
element, refused as the one-star element is. Through 6.7.16 the second `*` was read as `T` — *expected ']', got '*'*
(`slice<**T>`: *expected '=', got '*'*). A pointer to a tuple, `[*(i64, i64)]`, is *a tuple type cannot be a pointer
target `*( .. )`*, as `var p: *(i64, i64)` is (6.7.17; it was *expected ']', got '('*).

**Any type valid elsewhere (6.7.17, the user's D105, 2026-10-22).** An element is any type a local takes: `[Vec<i64>]`
/ `slice<Vec<T>>` hold the 8-byte `vec_new()` handle `var v: Vec<i64>` declares, its `T` read as that annotation
reads it (`[Vec<Nope>]` is *unknown type 'Nope' as the Vec element of 's'*, `[Vec<*i64>]` *expected a Vec element type
for 's', got '*'*); `[*Vec<T>]`, `[**Vec<T>]`, `[*u128]` and `slice<*u128>` are 8-byte pointer elements. Through 6.7.16
each was *expected ']', got '<'* / *expected ']', got u128* (the word form *expected '=', got ..*). A `>>` / `>>>` that
closes more than the element and the slice is the slice's own error at it: `[Vec<i64>>]` is *expected ']', got '>>'*,
`slice<Vec<i64>>>` *expected '=', got '>>>'* — a generic struct's and a `Result<..>`'s list too, behind `*`s or not
(through 6.7.16 `var s: [Box<i64>>] = 0;` compiled, the extra level dropped). The positions a decision refuses stay
refused by name: a tuple element
(6.7.7), `dyn Tr` (6.7.8), a slice of slices (6.7.8).

**Stores (6.7.8).** `s[i] = v` stores the element at `s.ptr + i * sizeof(T)` at T's width, after
checking `i` against `s.len` exactly as a read does — out of range (or negative) prints `slice bounds
violation` and exits 134, in every build. The value is checked as a store into an element of `T`:
an `f64` into an `f32` element rounds, a `bool` element takes only a boolean, an integer constant
into a float element warns, a wider integer into a narrow element warns "narrowing". `s[i] OP= v`
(all eleven operators) and a `for` step store the same way; `OP=` combines with the element as
`s[i]` reads it (an `[i8]` `-7 /= 2` is `-3`). Refused by name: a store into a struct or `u128`
element (`store*` at `slice_ptr(&s) + i * sizeof(T)`), `OP=` on an `f64` / `f32` / `bool` element
(the read `s[i]` is an untyped word, so write `s[i] = v`), and a slice subscripted inside a closure
that captured it (pass `slice_ptr(&s)` / `slice_len(&s)`, or declare the slice in the closure).
⚠ Before 6.7.8 a store was "cannot subscript 's'"; the spelling was `store8(slice_ptr(&s) + i, v)`,
which stays valid.

**In what order, and at what cost.** The index first, then `s.ptr` and `s.len`, so an index that changes the slice is
checked against what it left there; and a store's check comes before its value: `s[9] = f()` on a shorter slice stops and
`f` does not run. Since 6.8.5 the two compares and the load or store are compiled where the access stands (only the way out
is a call, so `lib/slice.cyr` is still included); each access was a call through 6.8.4, about twice the time.

**Slices are fn-locals (6.7.8).** `[T]` / `slice<T>` declares a `var` in a function (or a closure, or
a generic instance at its `T`). Every other position is refused by name, once, the whole type
consumed: a **parameter** (`fn f(s: [u8])` — pass `&s` and read `slice_ptr` / `slice_len`, or the
pointer and the length), a **return type** (also as a multi-value element), a **struct or union
field**, a **pointer to a slice** `*[T]` / `*slice<T>` (anywhere: pass `&s` as a plain pointer), a
**global in the declaration zone** (before the first top-level statement), a **slice of slices**,
a **type argument** (`g<[u8]>`, and `g<slice<u8>>` since 6.7.14 — it ran the i64 base; a program's own
`struct slice<T>` stays a type argument) and a **tuple element**. Before 6.7.8 each was a generic parse error
(`expected ')', got identifier 'u8'`, `expected identifier, got '['`, `unknown type 'slice'`, ...).
A top-level `var s: [T]` AFTER the first top-level statement is still a 16-byte global, used through
the helper API — `slice_set(&s, ..)`, `slice_ptr(&s)` / `slice_len(&s)`, `slice_unchecked_get_W` —
as before: subscript and dot syntax fire on **fn-local** slices only — and the dot syntax's reads
on a closure's captured copy (6.7.11, the user's decision of 2026-10-13): inside a closure that
captured `s`, `s.len` / `s.ptr` read the copy the closure was built with (a later `slice_set` on
the enclosing `s` is not seen, as for any capture). A store into the copy (`s.len = n`,
`s.ptr = p`, `s.len += 1`) is refused by name ("a closure cannot assign a field of the captured
slice 's'"), as `s[i]` is. ⚠ Before 6.7.11 the read was "undefined variable 's'". See
`lib/slice.cyr` for the full helper list.

**`slice` is not reserved.** A program may declare its own `struct slice` (or `struct slice<T>`), and
then the name is that struct everywhere — a parameter, a pointer target, a field, a global, a type
argument and (6.7.11) a fn-local `var x: slice;` / `var y: slice<Pt>;`; the built-in slice stays
reachable as `[T]`. Through 6.7.10 the fn-local annotation alone still meant the built-in 16-byte slot
(`x.a`: "no struct type in scope for 'x'"; the user's decision (b), 2026-10-13) — so a program that
declares `struct slice` and used a fn-local `slice<u8>` as the built-in now meets its own struct there
(`s.len`: "unknown field 'len' on struct 'slice'"): spell the built-in `[u8]`.

A `Str` (heap, `lib/str.cyr`) and a `vec`'s first 16 bytes
(`lib/vec.cyr`) are byte-identical to a slice — they pass directly to
`slice_ptr` / `slice_len` / `slice_eq` etc. without conversion.

## The bounds-checked mode (6.7.8)

Off by default, the **bounds-checked mode** checks every subscript at run time — `a[i]` on a typed
array, `s[i]` on a slice, `p[i]` on a typed pointer — and stops the program at the first index out
of range, naming the file and the line the subscript is written on. It is switched on for a whole
program; a program built without it carries not a byte of it.

```
#bounds
var a: u8[5];

fn fill(v): i64 {
    for (var i = 0; i <= 5; i += 1) { a[i] = v; }   # <= : one element too many
    return 0;
}

fn main(): i64 {
    fill(7);
    return 0;
}
```

```text
bounds: index 5 out of [0, 5) at <source>:5        <- stderr; the exit status is 134
```

Without the mode the sixth store lands in the spare bytes of the array's 8-byte slot, nothing is
reported, and the program exits 0.

**Switching it on.** Four spellings, one precedence — highest first:

| Rung | Spelling | Off |
|---|---|---|
| argument | `--bounds` on `cyrius build` / `run` / `test` / `fuzz` (`run`: before the source) | — |
| environment | `CYRIUS_BOUNDS=1` — read by every compile, `cycc` included | `CYRIUS_BOUNDS=0` |
| manifest | `bounds = true` under `[build]` (build / run / test / fuzz) | `bounds = false` |
| source | a `#bounds` line in the entry file's leading block | — |

So `CYRIUS_BOUNDS=0` or `[build] bounds = false` turns a `#bounds` program's mode off.
`CYRIUS_BOUNDS` unset or empty is no rung; any value but `0` / `1` is refused by name
(`CYRIUS_BOUNDS must be 0 or 1 (or unset): <v>`). `cyrius build --print-config` shows the resolved
`build.bounds` and the rung it came from. With the mode on the compiler predefines `CYRIUS_BOUNDS`
for `#ifdef` — in every file, one included above the `#bounds` line too; a plain `#define
CYRIUS_BOUNDS` is an ordinary define and switches nothing.

`#bounds` is honoured only in the entry file's **leading block**: before it may stand blank lines,
`#` comment lines and `include "…"` lines; a declaration, a statement, a `#define`, an `#if*` or an
attribute ends the block.

```
# tool.cyr — checked in every build
include "lib/io.cyr"
#bounds

fn main(): i64 { ... }
```

Anywhere else — after code, inside an `#ifdef` (taken or not), in an included file, in a `[build]
modules` file — the line is refused by name: it switches the whole program, so a library must not
be able to. `#bounds <anything>` is refused too; a `#bounds` inside a string is data. The mode is
refused for a kernel or EFI image (`kernel;`, a bare-metal `--target`, `CYRIUS_TARGET_EFI=1`: a
violation would have no stderr and no exit) and for a `shared;` / `object;` build (the checker would
be defined in every object). Every hosted target carries it: x86-64, aarch64 and (6.8.1) riscv64
Linux, macOS (arm64, x86-64), Windows, agnos and cx.

**What is checked.**

| Subscript | Checked against |
|---|---|
| `a[i]` on `var a: T[N]` — local, global, static-storage local, capture, a generic `T[N]` instance | the declared `N`: `0 <= i < N` (a `u8[5]` is 5 elements, not its 8-byte slot) |
| `s.w[i]` on a field `w: T[N]` (6.7.22) — of a struct value, through a `*S`, a chain, a capture | the declared `N`, as above |
| `s[i]` on a slice — read, `=`, `OP=`, the `for` step | its length: `0 <= i < s.len` |
| `p[i]` on a `*T` — a name, `h.p[i]`, `f()[i]`, `o.m()[i]` | a NEGATIVE index only — a pointer has no extent; `slice<T>` is the checked spelling |

A subscript is checked wherever it is written — a fn, top level, a closure, a `defer` body, a `for`
step, an `#inline` fn's body, an `async fn` — once its index is evaluated and before it is used.
**Not checked:** `load*` / `store*` at an explicit address, `*p`, and `*(p - 1)` — the spelling for
a deliberate step before a pointer. `vec` and `lib/bounds.cyr` keep their own checks (exit 1). A
redeclared global array (`var A: u8[5]; var A: u8[6];`, one storage) is the FIRST declaration's
array: its `N` and its element type.

**A violation** prints one line on stderr and exits **134**:

```text
bounds: index 5 out of [0, 5) at <source>:12
bounds: index -1 out of [0, ...) at src/ring.cyr:40      <- a *T: no length to print
```

The file is named as every compiler diagnostic names it — `<source>` for the entry file (through
`cyrius build` / `run` too), an included file by its include path — and the line is the one the
subscript is WRITTEN on: an `#inline` fn's body, a generic instance and a `for` step name their own
line, not their caller's. 134 is the code a slice's own check has always used: outside the mode a
slice is still checked, every read and store, with its `slice bounds violation` line.

**Constant indexes — in every build.** An index made only of integer literals, `+ - *`, parentheses
and names that resolve to an integer `const` or an enum constant (a local of the same name wins, as
anywhere) is judged at compile time, mode or not. In range, no run-time check is emitted: it costs
nothing. Out of range, it is a warning in every build and an **error** under the mode:

```text
warning:<source>:4:6: index 5 is out of range [0, 5) for 'a' (an error under the bounds-checked mode)
```

(a `*T` or a slice: `index -1 is negative for 'p'`). `/`, `%`, shifts, calls and variables make the
index a run-time one. A generic fn's instances report a constant once.

**`@unsafe { }` turns the check off** for a subscript whose `[` lies inside the block (a constant out
of range there is a warning, not an error). The block is LEXICAL: an `#inline` fn that subscripts
keeps its check when it is called inside `@unsafe` — its body is not written there. A `#naked` fn
cannot make the checker's call, so a checked subscript in one is refused by name under the mode
(`the bounds check is a call, which a #naked fn cannot make - wrap the access in @unsafe { }`).

**Cost.** Each checked access is a call into the checker — six small fns the compiler appends to the
program when the mode is on (the `__cyrius_bounds_*` names are the compiler's); an in-range constant
index costs nothing. Those that the program never reaches are taken out with its other dead code.
Measure a hot loop under the mode before shipping it on.

## The execution-coverage mode (6.7.10)

Off by default, the **execution-coverage mode** gives every fn body a hit counter and, when the
program exits, appends the fns it entered — and how many times — to a file. It answers what a
reference count cannot: whether a fn a test names was ever actually run. `cyrius coverage --exec`
(*Build Tool & Dependencies*, below) builds and runs a project's tests and programs this way and
reports the executed figure; the mode itself is a compiler switch, so any compile can use it. A
program built without it carries not a byte of it.

```
fn sq(x): i64 { return x * x; }
fn never(): i64 { return 9; }
#naked
fn nk() { asm { 0xC3; } }
fn main(): i64 {
    var inc = |a| a + 1;
    var t = 0;
    for (var i = 0; i < 3; i = i + 1) { t = t + sq(i) + callptr(inc, i); }
    return t;
}
```

```sh
CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE=$PWD/build/demo.cov cyrius build demo.cyr build/demo
./build/demo; echo $?         # 11, as without the mode
cat build/demo.cov
```

```text
# cyrius-coverage 1
3 <source>:1 sq
- <source>:4 nk
1 <source>:5 main
3 <source>:6 __cl00008
```

`never` was not entered, so it has no line; `nk` is `#naked`, so it is listed but not counted.

**Switching it on.** Two environment variables, read by every compile — `cycc` itself, and so every
`cyrius` verb that compiles:

| Variable | Value | Effect |
|---|---|---|
| `CYRIUS_COVERAGE` | `1` | the mode on |
| | `0`, unset or empty | off |
| | anything else | refused by name: `CYRIUS_COVERAGE must be 0 or 1 (or unset): <v>` |
| `CYRIUS_COVERAGE_FILE` | a path | **required** with the mode: the file the program appends to when it exits |

There is no default file: a predictable name would let an instrumented program run in a shared
directory append into whatever a planted symlink there names. A missing or empty
`CYRIUS_COVERAGE_FILE` is refused by name (`CYRIUS_COVERAGE=1 needs CYRIUS_COVERAGE_FILE=<path> …`),
and so is one over 255 bytes (`ignoring CYRIUS_COVERAGE_FILE: its value is longer than 255 bytes`,
then the same refusal). The path is fixed into the binary when it is compiled, and the program opens
it when it exits — a relative path against its working directory at that moment — so give an
absolute one. The file is created (mode 0644) when missing and opened for append, so each run adds a
block. The compiler never writes it.

There is no source spelling and no `--coverage` flag on `build` / `run` / `test`:
`cyrius coverage --exec` sets both variables for each entry it builds, with a file of its own. With
the mode on the compiler predefines `CYRIUS_COVERAGE` for `#ifdef`; a plain `#define
CYRIUS_COVERAGE` is an ordinary define and switches nothing. The mode is refused by name for a kernel
or EFI image (`kernel;`, `CYRIUS_KERNEL=1`, `CYRIUS_TARGET_EFI=1`: no process exit to dump at) and for a
`shared;` / `object;` build (no process exit of its own; the counters and the dump would be defined in
every object). It combines with the [bounds-checked mode](#the-bounds-checked-mode-678). Every hosted
target carries it: x86-64, aarch64 and (6.8.1) riscv64 Linux, macOS (arm64, x86-64), Windows, agnos
and cx.

**The dump.** Each process that dumps appends one block of whole lines:

```text
# cyrius-coverage 1
<count> <file>:<line> <name>          <- a fn entered <count> times (count >= 1)
- <file>:<line> <name>                <- a #naked fn: not instrumented, ran or not
```

A fn never entered has no line. `<file>` is named as every compiler diagnostic names it — an included
file by its include path as written (`lib/assert.cyr`, `src/parse.cyr`), `<source>` for the entry
file (through `cyrius build` / `run` too). `<line>` is the line of the `fn` keyword; a closure's is its
closing `|` (or its `||`); a fn a `#derive` writes has no `fn` of its own and is named at its struct's closing `}`.
`<name>` is the name the compiler registers: `P_sum` for a method,
`gen$i32` for `gen<i32>` and `gen$f64` for `gen<f64>` (an `i64` instance is `gen` itself; a struct
type argument is its name, `gen$Pt`, and one named exactly like a scalar is marked, `gen$.f64` for a
`struct f64`), `f$impl` for an `async fn f`'s body,
`__clNNNNN` for a closure (the number is an index, so it moves as fns are added). The counts are
this process's. A dump that cannot open its file — an open the program's own sandbox denies, a path
that cannot be created — writes nothing and says nothing.

**What is counted.** Every fn body the program compiles: fns, methods, generic instances, the fns a
`#derive` writes, closures, and an `async fn`'s body — once per future, when it first runs, never per
resume. An `#inline` fn's body is copied into each caller with no call, so each copy counts as an
entry. Every entry counts, a self tail call's included. Not counted: the async and enum-variant
constructors (no source fn to name), the compiler's own `__cyrius_` fns, and `#naked` fns — they have
no frame and a raw-`asm` body, so they get no counter and are listed with `-`. A fn's counter is
bumped at the first byte of its body: after the frame, the parameters and the by-value struct copies,
before its first statement.

**When it dumps.**

- the program falls off the end of its top level, or the `main` it defines returns (the auto-call,
  on every target — cx's since 6.7.11);
- the program makes an exit syscall whose NUMBER is a compile-time constant — a literal, a `const` or
  an `enum` value: `sys_exit`, `sys_exit_group`, `panic`, the stdlib's aborts, a bounds violation's
  exit 134, `syscall(SYS_EXIT, main())`. The dump runs after the syscall's arguments are evaluated, so
  `syscall(60, f())` counts `f`.

The exit numbers are the target's own:

| Target | Exit numbers |
|---|---|
| x86-64 Linux, x86-64 macOS, cx | 60, 231 |
| aarch64 Linux, arm64 macOS | 60, 93, 94 — a raw 231 is `munlockall` on aarch64 Linux, not an exit |
| riscv64 Linux | 60, 1093, 1094 — a raw 231 is not translated there (it returns -38, with a warning) |
| Windows | 60 — a raw 231 is not rerouted there (it returns -38 and the program goes on); `sys_exit_group` issues 60 |
| agnos | 0 |

**What it cannot see.** These end a run without writing a block: an exit through `asm`, an exit
syscall whose number is a run-time value (`var n = 60; syscall(n, 0);`), an exit inside a `#naked` fn
(no call can be made there), a successful `execve`, a signal, a crash and a kill.
`cyrius coverage --exec` fails such a run by name: it `exited 0 but left no coverage record`.

**Threads and fork.** The counters belong to the process. `lib/thread.cyr` workers leave through raw
`asm`, so the process's own exit writes one block that holds every worker's entries. The increment is
not atomic: two threads entering one fn at once can lose a count, but an entered fn never reads 0. A
thread that ends itself with `sys_exit` (on Linux, the exit of that thread alone) writes a block of its
own. A forked child starts with its parent's counts and appends its own block when it exits, so the
counts from before the fork appear in both; the file is opened for append, so neither block
overwrites the other. Only whether a fn was entered is stable from run to run, and that is all
`cyrius coverage --exec` reads.

**Per target.** The dump opens its file through the routes every target already has — no new OS
call: `O_WRONLY | O_CREAT | O_APPEND` on Linux, Windows and cx, the Darwin flags (0x209) on macOS, and
on agnos `AO_WRONLY | AO_CREAT | AO_APPEND` followed by a seek to the end (a kernel before 1.58.0 ignores
`AO_APPEND`). cx takes no `#naked`, so such a fn is an ordinary counted one there.
`cyrius coverage --exec` runs host binaries only, so it never runs cx bytecode.

**The compiler itself.** `cyrius coverage` measures what a project's programs enter, never the compiler.
In the cyrius checkout, `cyrius run programs/dev/cccov.cyr --jobs 4` (6.7.22) builds the compiler in this
mode, has it compile the `.tcyr` corpus and itself, and lists the `src/` fns no compile entered.

**Reserved names.** The dump is four fns the compiler appends to the program —
`__cyrius_cov_cp`, `__cyrius_cov_num`, `__cyrius_cov_w` and `__cyrius_cov_dump`; the `__cyrius_`
prefix is the compiler's, as for the bounds checker. Under the mode a program's own fn whose name
starts `__cyrius_` gets no counter and no line, and one that reuses a `__cyrius_cov_` name is replaced
by the compiler's (the `duplicate fn` warning names it).

**Cost.** Each fn body gains its counter bump (30 bytes of code on x86-64) and the image 8 bytes of
counter per fn plus the fn map — the dump path and one `<file>:<line> <name>` line per fn, which the
dump reads at exit. The counters and the map are left out of the `large static data` warning. Built
under the mode, `cycc` itself is about 13 % larger and compiles itself about 12 % slower (measured at
6.7.10).

## Traits and impl blocks (6.7.0)

A **trait** declares a method set; an **impl** gives a type those methods. Dispatch is static — a
method call is a direct call to a mangled name, as [ADR-004](../adr/004-convention-based-dispatch.md)
set out; [ADR-007](../adr/007-traits.md) records the trait design.

```cyrius
struct Point { x; y; }

trait Show {
    fn show(self): i64;                                   # required
    fn twice(self): i64 { return self.show() * 2; }      # a default
}

impl Show for Point {
    fn show(self): i64 { return self.x * 10 + self.y; }
}

impl Point {                                              # inherent: no trait
    fn new(x, y): Point { var p: Point; p.x = x; p.y = y; return p; }
    fn norm1(self): i64 { return self.x + self.y; }
}

fn demo(): i64 {
    var p = Point_new(1, 2);      # a 16-byte struct result: it needs a fn's frame
    var a = p.show();             # 12  -> Point_show(&p)
    var b = p.twice();            # 24  -> the default, instantiated for Point
    var c = Point_Show_show(p);   # 12  -> the trait-qualified name
    return a + b + c;             # 48
}
```

- **`impl X for T` is checked.** An undeclared trait, a method `X` does not declare, a different
  parameter count, a different return type, and a required method left out are compile errors naming
  the trait. The return type is compared as forming a dyn compares it — a name by the type it resolves to,
  no annotation an `i64` — with each side read as an annotation is (a `>>` closes two lists, and a generic
  struct's all-`i64` list is its base struct, so `Box<i64>` and `Box`, or `Box<Box<i64>>` and
  `Box<Box<i64> >`, are one type) — and refused at the impl: `fn c(self): i64` implementing `fn c(self): f64;` is
  *'P.c' returns i64, trait 'T' declares f64* (6.7.15, the user's D4; through 6.7.14 it compiled, and a
  bounded generic caller declared `: f64` received the integer bits). A return refusal does not end the check: a
  second method's mismatch and a required method left out report in the same compile (6.7.16). Parameter types are
  not compared. A trait may
  be declared above or below its impls. Traits and impls go in the declaration section (before the
  first top-level statement), like `struct` and `enum` — unlike a `fn`, which may also follow
  statements. One after it is one error by name (6.7.14; see *Functions*).
- **An impl body holds only `fn` definitions** (and the directives and `pub` / `public` before one), as a
  trait body holds only `fn` declarations. Anything else there — a `struct`, an `enum`, a `var`, a stray
  token — is one error at it, *an impl body holds only `fn` definitions - in impl 'A'* (`... in impl 'Tr'
  for 'A'`), and the body reads on: the methods after it are defined (6.7.16; through 6.7.15 it was
  "expected '}', got struct" and the rest of the body was read as top-level code, two or three invented
  errors, the methods after it lost).
- **An impl header is `impl Type {` or `impl Trait for Type {`.** Anything else where a name, `for` or the
  `{` belongs — `impl<T: Show> Bx<T> {` (a generic method takes its own list: `fn m<T: Show>(self, v: T)`),
  `impl P Q {`, `impl Tr for P<i64> {`, `impl P;` — is one error at that token; the header is stepped to
  its `{` and the block through its `}`, a call of a method it would have defined adds nothing, and the
  program after it reads on (6.7.17; through 6.7.16 the program after it was read as the impl's body —
  "an impl body holds only `fn` definitions - in impl 'trait'" per line — or, for `impl Tr for {`,
  "unmatched '}' at module scope" with the header's own error never printed).
- **A member's signature is parsed (6.7.8)** where the trait declares it, with a `fn` definition's
  grammar and messages, whether or not an impl uses it: the parameters (`name`, `name: Type`, `...`),
  their types, the return type, then `;` or the body. Junk (`fn sh(self, n + foo bar): i64;`), a type
  name that names nothing, a parameter named twice (6.8.4), or a stray token before the `;` is an error — in a
  required member and in a default every impl overrides alike (a default an impl inherits is parsed as that impl's
  method; the body of one no impl inherits is read for its syntax, 6.7.17 — see *Generic Functions*).
  ⚠ Before 6.7.8 only the parameter count was read; the rest compiled unread. The impl's own check
  compares its parameter count and its return type (above). A member's return is held to a fn's return set: `fn a(self):
  Vec<i64>;` (or a bare `: Vec`) is *type 'Vec' cannot be a fn return type* and `fn n(self): u128;` is *`u128` is
  not supported as a fn return type yet*, at the member, once — no impl could define either (6.7.15, the user's D9
  and D3; through 6.7.14 both compiled, and an impl spelled `: i64` satisfied the `u128` one). So is the rest of the
  set since 6.7.16 (the user's D9): `: u8`..`: u64` and an enum are *type 'u8' cannot be a fn return type*,
  and `: *fn(i64): i64` is *a fn-pointer type `*fn( .. )` cannot be a fn return type* (that one under `cyrius lint`
  too, as a fn's `: *fn( .. )` is — the same line, a bare `: *fn` too); through 6.7.15 each compiled. So is a member's
  multi-value element `fn e(self): (*fn(i64): i64, i64);` since 6.7.17 (the user's D9, 2026-10-22), at the element's
  `*`, once per member; through 6.7.16 it compiled, though no impl could define it. Declare `: i64` or a pointer
  instead. `: *Vec<i64>`, `: *u128`, `: *Color` and a parameter `v: Vec<i64>` or `cb: *fn(i64): u128` are unchanged.
  The impl's line is left out beside a member's refusal — the member's error is the one report — and beside a
  method's own refused return (a `*fn( .. )`, a multi-value element `(*fn( .. ), T)` too; 6.7.16; a member's
  multi-value element too, 6.7.17). Under `cyrius lint`,
  which does not report a member's `: u8`..`: u64` or enum return, or a `Pt<i64>` / `i64<u8>` on either side, an impl
  whose return differs keeps its own line (*'P.sh' returns i64, trait 'T2' declares u8*), as in 6.7.15. A member's own
  type parameters are a fn's too: their bounds are looked up as a fn's are — `fn i<U, V: Nope>(self): i64;` is
  *unknown trait 'Nope' in the bound on type parameter 'V'* at `Nope`, a malformed bound its fn line — once, in source
  order (6.7.17, the user's D4; through 6.7.16 a member's bound was never read).
- **Parameter defaults (6.7.7).** A trait's methods take none, in a required signature or a
  default body, and neither does a method of `impl X for T`: the trait's signature is the
  contract. An inherent `impl T` method may declare them (see *Default and named arguments*
  under **Functions**). ⚠ A default in a required signature compiled and was ignored before
  6.7.7; it is refused now.
- **Defaults** (a member with a body) are instantiated for every impl that does not define its own —
  each impl type gets its own copy, so `self.show()` inside one calls that type's `show`.
- **Names.** A method is `T_m`; every trait method is also `T_Trait_m`. If **two traits** give `T`
  an `m`, the plain `T_m` / `p.m()` is ambiguous and refused (the error names a qualified spelling)
  — call `T_A_m(p)` or `T_B_m(p)`. Inside an impl or default of one of those traits, `self.m()`
  means that trait's own. An inherent `m` keeps the plain name: `p.m()` picks it, the trait's is
  `T_Trait_m`. A **diagnostic at a call** names a method `T.m` (either spelling of the call, the
  trait-qualified one too) and a generic call `g<i32>` (6.7.14; through 6.7.13 they printed the
  mangled `T_m` / `g$i32`): `'Point.norm1' expects 0 arguments, got 1` for `p.norm1(5)` — a method
  call's count is the arguments in its parentheses, without `self`; `Point_norm1(&p, 5)` counts the
  `&p` it writes ("expects 1 argument, got 2"). A method's RESULT passed as an argument is named the
  same way (6.7.14): `cannot pass 'Point.dup' to a parameter of a different struct type in a call to 'f'`.
- **`self`.** Untyped, it is a `*T`: fields read and write through it (`self.x = 1` changes the
  receiver). Arithmetic on it is refused, because a `*T` steps `sizeof(T)` and `load64(self + 8)`
  would otherwise silently mean something new — write `self.field`, or declare `self: *T` when you
  do want element steps. `self: T` (typed by value) is a copy, as for any struct parameter.
- **`var q: T = p;` with `p: *T` copies `*p`** at every size; write `var q: *T = p;` to alias.
- **Methods on nested fields and chains**: `b.v.sum()`, `p.v.sum()` through a pointer,
  `mk(3).v.sum()` on a call result, `c.w.v.scale(2);` as a statement — the field's address is the
  method's `self`, so a write through it lands in the outer struct. A `: Str` field is a handle (one
  pointer slot), so its method takes the field's VALUE, the header, as `h.len()` takes a handle's and
  `str_len(w.s)` takes the field: `w.s.len()`, `w.s.clone()`, `w.s.eq(x)`, `p.s.len()` through a `*W`,
  `mk().s.len()`, `w.s.print();` as a statement — a write through `self` lands in the string `w.s`
  names (6.7.15; through 6.7.14 each was `expected ';', got '.'`).
- **Trait objects** — run-time dispatch through a vtable the compiler builds and checks — are
  `dyn Tr` (6.7.8), the next section. `lib/trait.cyr` stays as an unchecked library pattern.

## Trait objects: `dyn` (6.7.8)

A trait's methods dispatch statically: `p.area()` is a direct call to the type's method. When the
type is known only at run time — a list of shapes, a table of handlers — write **`dyn Tr`**: a value
of any type that implements `Tr`, whose method calls go through a table the compiler builds from
`impl Tr for T` and checks. Static dispatch stays the default ([ADR-004](../adr/004-convention-based-dispatch.md));
a trait never turned into a dyn costs nothing.

```cyrius
trait Shape {
    fn area(self): i64;
    fn twice(self): i64 { return self.area() * 2; }   # a default
}
struct Sq { s; }
struct Rect { w; h; }
impl Shape for Sq { fn area(self): i64 { return self.s * self.s; } }
impl Shape for Rect { fn area(self): i64 { return self.w * self.h; } }

fn scaled(o: dyn Shape, k): i64 { return o.area() * k; }   # one fn, any Shape

fn main(): i64 {
    var q = Sq { 3 };
    var r = Rect { 2, 5 };
    var a: dyn Shape = &q;           # the dyn holds &q and Sq's table
    var b: dyn Shape = &r;
    return scaled(a, 1) + scaled(b, 1) + b.twice();   # 9 + 10 + 20 = 39
}
syscall(60, main());
```

**What a dyn is.** `dyn Tr` is an ordinary 16-byte struct of two words: the **data word** (word 0)
and a pointer to the **vtable** (word 1) — so [ADR-002](../adr/002-everything-is-i64.md)'s
one-word values stay as they are, and a dyn goes wherever a 16-byte struct goes: a local, a global
(after the first statement or in the declaration section), a parameter, a return value, a struct
field, a trait member's signature, a closure's capture (by value), a `secret var`. A copy copies both
words: `var o2: dyn Shape = o;`, or `var x = mk();` for a fn returning one. The vtable has one slot
per trait member, in declaration order.

**Forming one.** Where the destination is typed `dyn Tr` — a `var o: dyn Tr = ..`, an assignment
`o = ..` (a classic-`for` step too), a field store `h.o = ..`, an argument to a `dyn Tr` parameter,
a `return` in a fn declared `: dyn Tr` — the compiler forms a dyn from a source it can type:

| Source | Type `T` | Data word |
|---|---|---|
| `&p` — an inline struct local, a by-value struct parameter, an inline struct global | p's struct | `&p` |
| a `*T` local, parameter or global; an untyped impl `self`; a pointer-mode handle (`var h: Sq = alloc(8);`) | `T` | the pointer |
| a `*T` field (`h.pp`); a call or a method returning `*T` | `T` | the pointer |
| a **declared** scalar — a local, global or parameter annotated with an integer type, `f64`, `f32`, `bool`, an enum or `cstring`; `*(&x)` / `*&x` of a narrow integer, `f64`, `f32` or `bool` one (6.7.16, D70) | the annotation | the **value** |
| a literal: `5`, `-5`, `'A'` (`i64`), `2.5` (`f64`), `true` / `false` (`bool`) | as listed | the value |
| another dyn of the same trait (a name, a field, a call returning one) | — | a copy |

Parentheses around the whole source change nothing. At a `return` the copy is the same: `return p.o;` of a dyn field
— through a pointer-mode handle, a `*H`, a by-value parameter, an inline local or global, a chain `w.h.o` or `w.hp.o`,
`self.o` — and `return G;` of a dyn global return its two words (6.7.21; through 6.7.20 both were refused, the field
*dyn Tr 'o' (a field) used as a value* and the global *dyn Tr 'G' used as a value*; the local copy
`var t: dyn Tr = p.o; return t;` was the way). A dyn of ANOTHER trait is refused by name — *cannot return dyn Tr2 'o2'
(a field) from a fn returning dyn Tr - a dyn is copied only into a dyn of its own trait* (a name: through 6.7.20,
*used as a value*). A field is read through any head, as through a name (6.7.21): `mk().o` (a call's struct result),
`gp().o` (a `: *H` call), `w.m().o`, `fncall1(&mk, q).o`, `(*pw).o`, `(mk()).o` copy a dyn field and form from a `*T`
field, at every destination — through 6.7.20 each was *cannot form dyn Tr from this expression*. At top level a head
whose struct result needs a frame (`mk().o`) is that call's one
refusal. A call through a fn pointer whose callee is
written `&f` — `fncall1(&mkd, &q)`, `callptr((&mkd), &q)` — is the call `mkd(&q)`: a dyn result is a
copy, a `*T` result forms (6.7.13; the user's decision D15, 2026-10-15 — through 6.7.12 it was refused
as *any other expression*); a callee held in a variable is unknown and stays refused. `T` must
implement `Tr`; otherwise the forming is refused, naming the missing `impl Tr for T`. A scalar impl (`impl Num for i64`) receives the
value as `self`:

```cyrius
trait Num { fn num(self): i64; }
impl Num for i64 { fn num(self): i64 { return self * 2; } }
impl Num for f64 { fn num(self: f64): i64 { return f64_to(self * 10.0); } }

var LIMIT: i64 = 4;

fn get(o: dyn Num): i64 { return o.num(); }

fn main(): i64 {
    var n: i64 = 5;
    var o: dyn Num = n;          # the data word holds 5, not &n
    n = 6;                       # o still holds 5
    return o.num() + get(LIMIT) + get(7) + get(2.5);   # 10 + 8 + 14 + 25 = 57
}
syscall(60, main());
```

Every other source is refused by name, at the source:

- an **untyped name** — under ADR-002 it is an `i64` that may hide a pointer: pass `&x` for a
  struct, or bind it to a declared type first (`var n: i64 = x;`);
- a **bare struct** `p` — there is no implicit `&`: write `&p`;
- `&q` of a pointer (write `q`), `&n` of a scalar (write `n`: a scalar's dyn holds its value), `&o`
  of a dyn (copy it), and a pointer to a scalar such as `q: *i64` (bind the value: `var n: i64 = *q;`);
- a closure's captured name (bind it to a declared local of its type first: the refusal names it — `var n: f64 =
  k;` for a captured f64, `var n: P = k;` then `&n` for a captured struct; through 6.7.18 it said `var n: i64 = k;`
  whatever k was, and a captured f64 bound so took i64's impl);
- any other expression — `alloc(..)`, arithmetic, a string literal, an enum constant, `&a + i *
  sizeof(T)`, a call returning an `i64`: bind it to a declared variable first (`&a[i]` and `&h.f` are
  not expressions at all — refused by name);
- at top level, forming into an assignment, a field or an argument — there is no frame to build the
  dyn in (a top-level `var G: dyn Tr = ..;` is fine, in the declaration section or after it).

**A dyn holds the address, not a copy.** `var o: dyn Shape = &q;` sees every later change to `q`, and
so does every copy of `o`. A dyn formed from `&local` and returned outlives the local exactly as
`return &local;` does — it dangles.

**The check, once per pair.** The first forming of a (trait, type) pair checks `impl Tr for T`
against the trait in full: each parameter after `self` and the return by its resolved type (an
untyped parameter, or an omitted return, is `i64`; each type read as an annotation is, so `*Box<i64>` and `*Box`,
or `Box<Box<i64>>` and `Box<Box<i64> >`, are one type — 6.7.16; since 6.7.15 a return that differs is the impl's own
error, formed or not — see *Traits*; since 6.7.16 a parameter or return type its own reader refuses — a member's
`: u8`, `p: *Pt<i64>`, `b: *Box<i64, Pt>`, `n: Nope` — is that refusal alone, the rest of the signature still
compared, and so is a parameter count the impl's own check refuses, or one that differs only by the defaults an impl
method may not declare; a count the impl's check never reached, after a method it stopped at, is the site's),
generic-ness and `...`; the value class — a method returning a `: stack` pair (`return Ok(..);`)
fills a slot only when the trait member declares that enum (`: Result`), so the call through the dyn returns
what the trait declares; and the `self` a dyn can feed. For a struct `T` that is an untyped `self`, `self: *T`,
or a `self: T` over 8 bytes (passed by
address and copied on entry). **A `self: T` of 8 bytes or less is refused**, naming the method: it
arrives in a register, and the data word is a pointer — declare `self` untyped or `self: *T`. (A
struct with `u8` / `u16` / `u32` / `f32` fields can shrink into it: since 6.7.10 `struct C4 { r:
u8; g: u8; b: u8; a: u8; }` is 4 bytes, so `dyn Show` from a `C4` whose `show` takes `self: C4` is
refused, where at 32 bytes it formed one — see [Field types](#field-types-v6610).) For a
scalar `T`, `self` is untyped or `self: T`; `self: *T` is refused. A `#naked` method cannot fill a
slot. A pair is reported once; a pair never formed keeps the parameter-count check of
*Traits and impl blocks* — nothing about static traits changes. Every forming site also applies the
`&f` rule to each method in the table: one private to another file is refused, a `#deprecated` one
warns.

**Defaults and names.** A member with a default body fills its slot with `T`'s own instance of it,
so `self.area()` inside `twice` is `T`'s `area`, a static call. When a name collides, the slot holds
`T_Tr_m`, never an inherent `T_m`.

**The call.** `o.m(args)` is an indirect call through `m`'s slot with the data word as `self`, from
every receiver a method call takes: a local, a parameter, a global, a capture, `h.o.m()`, `hp.o.m()`
through a pointer, `self.o.m()`, a call's result, a chain, and at top level. The arguments and the
result follow the **trait member's** signature exactly as a direct call follows a fn's: by-value
structs, a dyn formed in place, `: Str` literals, `f64` / `f32` / `bool`, vectors, any number of
arguments, each converted or refused as the direct call's is, the refusal naming the trait's parameter (6.8.2: through
6.8.1 the rules for a parameter that is a pointer or takes a word were not applied - a struct or a vector into an `i64`
or a `*i64` passed its first word, silently, a vector into a `*f64v2` crashed, and a `0` into a `*P` and an `f32v8`
argument were refused); a struct result of any size, a dyn, a `*T`, an `f64` (typed: `o.rf() + 1.0` is a float
add). A member declared `: Result` (a `: stack` enum) returns its pair, as a direct call does:
`o.div(d)?` propagates, a destructure binds both, and a one-name bind is refused (`bind both`); any
other member returns one value, so a destructure of it is refused. The callee and `self` are read
before the arguments run. Refused by name:

- a member the trait does not declare;
- a **generic** member (`fn pick<U>`): the trait can still be a dyn, but a call through one has no
  instance of `pick` to run — call it on the concrete type;
- a member the trait declares without an untyped `self` first (no parameter, or `self: T`);
- a variadic member, and one returning multiple values or a vector;
- **named arguments** — a call through a dyn passes them by position;
- the wrong count, in every method call's words (`'dyn Shape.area' expects 0 arguments, got 1` for
  `o.area(5)` — the arguments as written, without `self`, since 6.7.14; it counted `self` before).

**The two words are opaque.** A dyn is not a value and has no fields: a dyn used as a value (an
operator, `if (o)`, `print(o)`, an untyped argument, `var x = o;`), `&o`, `o.data` / `o.vtable`, a
multi-value destructure, `return (a, b)` in a fn returning a dyn, and a struct literal writing a dyn
field's words (`H { 1, 2, 3, 4 }`) are all refused. So is a dyn RESULT anywhere but a dyn: `x = mk();`
into an untyped, `i64` or `*T` variable (a `for` step too), `var y: i64 = mk();` (any annotation that is
no struct), a top-level `var G = mk();`, and `return mk();` from a fn that does not return that dyn. Copy a dyn whole or call its methods. Raw memory
stays raw: `load64(&w)` of a record holding a dyn, or `rethi()` after a call returning one, reads the
words as it reads any bytes — unchecked, as `load64` always is.

**Where a dyn may not go.** `dyn Tr` is written after a `:`. It is not a type argument
(`Vec<dyn Shape>`, `Box<dyn Shape>`, `f<dyn Shape>(..)`), a pointer (`*dyn Shape`), an array,
slice, tuple or multi-value element, an operand of `sizeof`, an `impl` target, or `dyn A + B` (one
dyn holds one vtable). A generic, `async`, `const` or `#naked` fn holds none, and neither does a
generic struct, a union or a `#derive`d struct. To keep many, hold each in a record and keep the
records:

```cyrius
trait Shape { fn area(self): i64; }
struct Sq { s; }
impl Shape for Sq { fn area(self): i64 { return self.s * self.s; } }

struct Item { id; o: dyn Shape; }          # a record holding a dyn

fn item(id, o: dyn Shape): i64 {
    var it: Item = alloc(sizeof(Item));    # a heap record (a pointer-mode handle)
    it.id = id;
    it.o = o;
    return it;
}

fn main(): i64 {
    alloc_init();
    var a = Sq { 2 };
    var b = Sq { 3 };
    var v = vec_new();                     # a Vec of records, never of dyn
    vec_push(v, item(1, &a));
    vec_push(v, item(2, &b));
    var sum = 0;
    for (var i = 0; i < vec_len(v); i = i + 1) {
        var it: Item = vec_get(v, i);
        sum = sum + it.id * it.o.area();
    }
    a.s = 4;                               # each dyn holds &a / &b, not a copy
    var first: Item = vec_get(v, 0);
    return sum + first.o.area();           # 1*4 + 2*9 + 16 = 38
}
syscall(60, main());
```

**Initialise it.** Struct locals are not zeroed, so `var o: dyn Shape;` is refused, and so is a
struct local holding a dyn (directly, through a nested struct or a generic instance) declared
without its value, or an array of such structs. A heap record holds whatever the allocator gave it
until a dyn is stored.

**How it is built.** The vtable is a hidden global, one per (trait, type) pair formed, filled where
each dyn is formed: no target relocates a word in data (PIE, Mach-O arm64, PE). A method in a vtable
is address-taken, as `&f` makes a fn: dead-code elimination keeps it when a live site forms the dyn
(6.7.21; until then it kept every vtable method, a dyn formed only in a dead fn included). The call is
`call [rbp+disp32]` on x86 (PE included), `blr` on aarch64, `jalr` on riscv64. Each trait member a
dyn calls is a bodiless fn named `dyn Tr.m`, which an `object;` build lists as one undefined symbol
(GNU ld links it, and cyrld since 6.8.5). [ADR-007](../adr/007-traits.md) records the design.

`lib/trait.cyr` keeps its run-time vtables as an unchecked library pattern; its `{ vtable, data }`
order is the reverse of a dyn's, and the two do not interconvert.

## Pointer-to-struct dot syntax (v5.8.17)

```
include "lib/str.cyr"

var s: Str = str_from("hello");
var n = s.len;            # = 5  (heap-pointer auto-deref)
var d = s.data;           # = pointer to "hello" bytes

# Works on `: <StructName>` fn parameters too:
fn print_str(s: Str) {
    syscall(1, 1, s.data, s.len);
    return 0;
}
```

The `: Type` annotation is required — an untyped local holding a
struct pointer is refused at `.field` (`no struct type in scope`).
Whether a struct-typed name holds the struct inline or a pointer to
it is recorded at its declaration (see [Where a struct lives](#where-a-struct-lives-v665)).

### A string literal passed to a `: Str` parameter is wrapped for you

```
fn slen(s: Str): i64 { return str_len(s); }

var n = slen("abcde");        # = 5 — the compiler emits str_from("abcde")
```

The wrap is driven by the CALLEE's `: Str` annotation, so it happens
wherever the call is written — and *wherever* means on every target as well
as in every call syntax: a direct call, a method `obj.m("lit")`, a tail call
`return f("lit")`, a named argument, and a vector-returning receive
(`var v: f64v2 = f("lit", k)`, which on Windows writes through a hidden
pointer). ⚠ Before v6.6.5 the method, tail-call and Windows vector-receive
paths skipped the wrap: the callee received a raw cstring pointer and every
`Str` accessor read the wrong shape, silently (`var r = f("abcde")` and
`return f("abcde")` returned 5 and 0 in the same program).

If you would rather not depend on the wrap at all, `f(str_from("abcde"))` is
always correct and always has been.

### A `Str` passed to a `: cstring` parameter warns

A `: cstring` parameter reads a NUL-terminated `char*`. Handing it a `Str` (a `{data, len}` header)
WARNS — *passing Str-typed 's' to 'lookup' which expects a cstring (a Str is a {data, len} header, not a
char\*)* — and so does handing it a `Str`'s data pointer (`str_data(s)`, `s.data`): a `Str`'s bytes are
not NUL-terminated at its length (a slice borrows its parent's), so the callee reads past it. The hint
offers `str_cstr(s)` (a NUL-terminated copy) or annotating the parameter `: Str`, and names a `_str`
sibling (*call 'f_str', which takes a Str*) when one exists. An integer literal other than `0` (the NULL)
is an ERROR there: *passing integer literal 42 to 'f' which expects a cstring (a POINTER, not a number)*.

A callee that takes the length beside the pointer never looks for a NUL, so a data pointer is right
there and does not warn (6.7.21, a16): a parameter AFTER the `: cstring` one named `n`, `len` or
`<x>_len`, untyped or declared an integer, is its length — `memchr(s: cstring, c, n)`, so
`memchr(str_data(s), c, str_len(s))` is quiet. It is read from the callee's own declaration, defined
before the call or after it; a `Str` itself still warns there, and an integer literal is still the error.

### An inline `Str` passes its header (6.7.13)

A `Str` is a heap handle by name: a `Str` variable holds the ADDRESS of a 16-byte `{ data; len; }`
header (`str_new`, `str_from`). A `Str { p, n }` literal — or a `var t: Str;` declared with no
initialiser (since 6.7.14) — is an INLINE header, in the frame or, at top level, in the data section.
Wherever a `Str` VALUE is taken, its bare name is that header's address (the user's decision D7 (1),
2026-10-15), with no allocation:

```cyrius
fn slen(s: Str): i64 { return str_len(s); }
fn demo(): i64 {
    var t: Str = Str { "abcdefg", 7 };
    var n = slen(t) + str_len((t));   # 7 + 7: `&t` is passed
    var h: Str = t;                   # a second handle to t's header (`var h = t;` too)
    h.len = 3;                        # writes t.len
    return n + t.len;                 # 17
}
```

So do `h = t` into a `Str` handle (a rebind), a method's or a generic's `Str` parameter — the stdlib's
`h.eq(t)`, `h.cat(t)`, `h.contains(t)`, `h.starts_with(t)` and `h.ends_with(t)` among them, whose operand
`lib/str.cyr` types `Str` since 6.7.14 (so a string literal there is passed as a `Str`: `h.eq("abc")` is 1;
through 6.7.13 the untyped operand read an inline `Str`'s data word, or a literal's bytes, as the header) — a
`p: *Str` parameter (`&t`, as `fp(&t)` passes) and, since 6.7.14, a
`var p: *Str = t;` declaration — since 6.7.15 an assignment into a `*Str` too (`p = t`, `GP = gt`, a for step;
the user's decision D16, 2026-10-18 — through 6.7.14 it stored the data word), and since 6.7.16 into a `*Str` field
and through a `**Str` (`w.p = gt`, `GW.p = gt`, `pw.p = gt`, `mkw().p = gt`, `*pp = gt`, a for step; the user's
decision D19, 2026-10-19 — through 6.7.15 they stored the data word), and a struct literal's `*Str` element (`W { gt,
1 }`, `W { p: gt, n: 1 }`, a nested struct's leaf, in a fn and at top level; since 6.7.16 — through 6.7.15 the data
word) — and an inline `Str` global (its
static address) anywhere. ⛔ A
frame's inline `Str` cannot outlive the frame, so these are refused by name: `return t;` from a fn returning `Str` (*cannot return the inline Str 't' from a fn
returning Str - its header lives in this frame and would dangle (return a handle: str_new(data, len))*) or, since 6.7.16,
`*Str` (*... from a fn returning \*Str ...*; it compiled, and `return gt;` from such a fn returned gt's data word where
it returns gt's address now),
and a store into a `Str` or `*Str` global, a `Str` field (a struct literal's too) or a `*Str` field (a struct
literal's too, since 6.7.16: `W { t, 1 }` compiled) — a local struct's too (D19, as `v.s = t` into a local's `Str`
field is refused) — or through a `*Str` or a `**Str` (*cannot
store the inline Str 't' into a global* / *into a field* / *through a pointer*). The refusals are by NAME: a
handle bound to the frame's `t` (`var h: Str = t;`, `var h = t;`, `h = t`, `var p: *Str = t;`) holds t's
header address — `&t` — and dangles when the frame dies exactly as `var p = &t; return p;` does, so `return
h;` and `G = h` compile with no diagnostic (the user's decision D23 (b), 2026-10-16). Build a `Str` that
outlives its fn with `str_new(p, n)`. An inline `Str` global is never refused, and a closure that captures `t` holds a
copy of the header in its environment, which lives as long as the closure. A position that takes no `Str`
value — an untyped parameter or variable (`fncall1(&f, t)`, `callptr(&f, t)`, `vec_push(v, t)`), a tuple
element, an untyped if-expression branch, an untyped fn's `return` — still takes the header's first word:
only where a type says `Str` (the user's decision D18 (c), 2026-10-16).
Through 6.7.12 every `Str` position took that word: `slen(t)` read the length from the bytes after the
string (0 for this `t`) on every target, and `var h: Str = t;` was a copy whose own first word was passed.

An inline `Str` cannot be rebound, so `t = a` with `a` a `Str` HANDLE — a handle local, parameter or
global, a call or method declared `: Str` (`t = str_from("abc");`, `t = h.clone();`), a `Str` field —
copies the 16-byte header `a` points at into `t` (the user's decision D20 (a), 2026-10-16), as `t = u`
between two inline `Str`s does and as an inline struct takes a copy through any handle (6.6.16): a later
`a.len = 2` leaves `t.len`. Since 6.7.15 a `*Str` source copies too — `t = p` and `t = *p` with `p: *Str` (a
local, parameter or global; `*p` of any `*Str`-typed expression: `**pp`, `*w.p`, `*gp()`) copy the header p points at
(the user's decision D14, 2026-10-18; through 6.7.14 `t.data` took p, or the header's data word, and `t.len` stayed
stale). Since 6.7.16 `t = *pp` with `pp: **Str` copies too — `*pp` is the `*Str` it reads (6.7.13's D9 (a)), copied
through as `t = p` is (a local, parameter, global, field or `: **Str` call's `*pp`, `(*pp)`, a for step, at top
level); through 6.7.15 `t.data` took the header's address and `t.len` stayed stale. So does the declaration: `var u:
Str = *pp;` (`(*pp)`, a `pp: **Str` parameter's, `*GPPS`, `*gpps()`, `*w.pp`, `**ppp`) is u's own copy, as `var u: Str =
p;` is (the user's D74, 2026-10-20; through 6.7.15 u was a handle on the header, so a later `a.len = 1` was seen
through u), and at top level — in the declaration zone and after the first statement — `var U: Str = *GPP;` and `var
V: Str = GP;` (GP a `*Str` global) copy, as `var W: Str = *GP;` does (D74, D18 (a); through 6.7.15 both bound a
handle). Into a `*Str` or a handle, `q = *pp` (and `var q: *Str = *pp;`) stays the rebind `q = p` is. A `Str` HANDLE is rebound by every assignment that is not refused (a struct value of another type
is, and since 6.8.7 a pointer to one: `h = pq;` with `pq: *Q`, as `var h: Str = pq;`), so `h = *p` with `p: *Str` (h a
handle local, parameter or global; `*p` of any `*Str`-typed expression, wrapped, a for step, at top level) rebinds h
to the header p points at — `h == p` afterwards, as after `h = p`, and a later `h.len = 2` is seen through p (the
user's decision D20, 2026-10-19; through 6.7.15 h took the header's data word, with the warning *assigning
non-pointer to typed pointer*). A `Str` FIELD is such a handle, and so is a fn's `Str` result: `w.s = *p` (a local's,
a global's, through a `*W`, nested, a for step, at top level; `**pp` too), a literal's `W { *p, 1 }` and `return *p;`
from a fn returning `Str` store or return p (since 6.7.16; through 6.7.15 the header's data word), and so does a
NESTED literal's `Str` leaf — `O { *p, 1, 2 }` with O's first field a `WS { s: Str; n; }` stores p in `o.v.s` (since
6.7.17, the user's decision D19, 2026-10-22; through 6.7.16 the data word) — and so does a `Str` NAME there, as the
direct literal `WS { a, 1 }` does (since 6.7.17, the user's decision D98, 2026-10-22; through 6.7.16 *cannot copy 'a'
into a struct field of a different struct type: 'v'*): `O { a, 1, 2 }` stores the handle a (a local, a parameter, a
capture, a global), `O { gt, 1, 2 }` and `O { *(&gt), 1, 2 }` gt's header address, and a frame's inline `Str` there
(`O { t, 1, 2 }`, `O { *(&t), 1, 2 }`) is refused as would-dangle, as `WS { t, 1 }` is (through 6.7.16 `*(&t)` carried t's
data word into the first leaf). A `Str` value — a name, `*p` — whose nested field opens with no `Str` leaf is refused by
name (`O2 { a, 1, 2 }` with `O2 { v: WI; k; }`); a `*Str` NAME p there keeps its refusal (*cannot copy 'p' into a
struct field of a different struct type: 'v'*). `*(&t)` of an inline `Str` is `t` in each of these positions (6.7.16, D71: see *A dereference of an address-of is the struct it names*). An
untyped source keeps the one-word store into `t.data` — an if-expression too, even when both branches
are `Str` handles: `t = if (c) { a } else { b };` stores the chosen handle's address into `t.data` and leaves `t.len`
(with the warning *assigning non-pointer to typed pointer*), since an if-expression's value is untyped, as for every
inline struct (the user's decision D15, 2026-10-18) — assign in each branch instead (`if (c) { t = a; } else { t = b;
}`). Through 6.7.13 the
handle's address was stored into `t.data` and `t.len` left stale, and a bare `var t: Str;` stayed outside
D7 (1) — its bare name its first word, so `str_len(t)` read the handle's string through that pun and `return
t;` from a fn returning `Str` compiled.

Through a `p: *Str`, `*p` is the header p points at (a dereference of a struct pointer is the struct, 6.7.10), so a
`Str` parameter given a whole dereference of a `*Str` — `str_len(*p)`, `f(**pp)` with `pp: **Str`, `str_len(*w.p)`,
`h.eq(*p)`, `f(*gp())` — is passed the pointer, the header's address, as `str_len(p)` passes it (since 6.7.15; through
6.7.14 the dereference read the header's first word, the data pointer, and passed that as the header: `str_len(*p)`
was 0). A `p: *Str` parameter given `*p` is passed p too (since 6.7.16, D73 below), given `*pp` the `*Str` `*pp`
reads; an untyped parameter takes the word `*p` reads, as before.

**`*p` into a `*Str` slot is p, the header's address** (since 6.7.16, the user's decision D73, 2026-10-20). A `Str`
value stored where a `*Str` is held is its header's address (6.7.13's D7 (1), `*ps = gt`), and `*p` is the header p
points at, so `*q = *p` (q, p `*Str`) makes q's first word p — as `*q = *pp` and `*q = gt` store an address; the header
q points at then has another header's address as its data word, and keeps its own length (D7 (1)'s model). The same
holds through a `**Str` (`**qq = *p`, `*pp = *p`), into a `*Str` local, parameter or global (`x = *p`, `GX = *p`), a
`*Str` declaration (`var y: *Str = *p;`, in a fn, in the declaration zone and after a statement), a `*Str` field (`w.p
= *p`) or a struct literal's `*Str` element, a `p: *Str` argument and `return *p;` from a fn returning `*Str` — `**pp`
and every `*Str`-typed spelling of the operand too. Through 6.7.15 each took the word `*p` reads, the header's data
pointer, as the address (`str_len(q)` the string's bytes read as a header), the names and the declaration with the
warning *assigning non-pointer to typed pointer*. To copy the header instead, copy its fields (`q.data = p.data; q.len
= p.len;`). A generic's `x: T` at `T = Str` is passed the header the same way — `gg<Str>(*p)`, the inferred `gg(*p)`
(which binds `T = Str`), `gg<Str>(**pp)`, a generic method's `o.gm(*p)` (since 6.7.16; through 6.7.15 the instance,
whose `x` is address-passed, was given the data word: `str_len(x)` 0).

**`*p` into a `*S` slot is p, the record's address, for every struct** (6.8.0; an agent default, a24, of 2026-12-21: D73
applied to its class). A struct value declared into a `*S` or passed to an `s: *S` is its address (`var h: *P3 = l;` and
`ida(l)` take `&l`, 6.7.17's D17; a literal's `*S` element and a `: *S` return too since 6.8.0's a33, a frame's return
refused as would-dangle; a struct-typed field's value `GO.s` is its address there too, 6.8.0's a34), and `*p` of a `p:
*P3` is the record p points at, so `var h: *P3 = *p;` binds p — in a fn, in the declaration zone and after a statement —
as do a struct literal's `*P3` element (`W { *p, 1 }`, `W { n: 2, p: (*p) }`) and `return *p;` from a fn returning `*P3`
(a generic's at `T = P3`, an `#inline` fn's), and an `s: *P3` argument is passed p. `*q` of a P3 handle is q there,
`**pp` of a `**P3` is `*pp`, at every size (a 1-word struct, a 4-byte one, one with a `Str` field). Through 6.7.24 the
declaration, the element and the return took the record's first word as the address (`h.x` read through it: 139), the
declaration with the false warning *assigning non-pointer to typed pointer*. An ASSIGNMENT into a `*P3` — `h = *p`, `x =
*p` into a parameter, `GX = *p`, `w.p = *p` into a `*P3` field, `*pp = *p` through a `**P3` — still copies the record
into the struct the destination points at, as `h = l` does (6.7.11: *An ASSIGNMENT from a dereference copies the
struct*; into a `*P3` field and through a `**P3`, 6.7.17's D14, the user's: the slot is not rebound); only `*Str`
rebinds there (D73). `*p` of another struct into a `*Q` declaration keeps the first word and the warning, and an untyped
`var x = *p;` the first word. `return *p;` of another struct from a fn returning a typed pointer — a `*P2`, a `*Str`, a
`**P2`, a `**P3`, a `*u8`, a `*i64` — is refused at its `*` (6.8.0; an agent default, a32, of 2026-12-21), in the words
a literal's element (`W2 { *p, 1 }`) and an argument (`idb(*p)`) are refused there: *cannot return '\*p', which is the
struct 'P3', from 'rpo', which returns '\*P2' - return it from a fn returning '\*P3', or bind a field* (from a fn that
returns a pointer to no struct, such as `*i64`: *return 'p' itself, or bind a field*; p itself is refused from `rpo`
since 6.8.6). `((*p))`, `*q` of a P3 handle and `**pp` of a `**P3` alike, in an `#inline` fn and in a generic's instance
(`rgo<P2>`); through 6.7.24 it returned the record's first word as the pointer, silently. To return the first field
write `p.x` (or `load64(p)`), to hand the record on as a pointer to no struct return `p` itself, as one to another
struct an untyped copy of it (6.8.6). A struct of 8 B or less and a `Str` keep their word there, as in the element; an
untyped return of `*p` is the first word, and an `i64` return of one over 8 B is 6.7.17's D111 refusal.

**`*u` of a `Str` HANDLE is the header u points at**, as `*p` of a `*Str` is (6.8.0; an agent default, a13, of
2026-12-20): a handle's word is the header's address. A handle here is a `Str` local or parameter that is no inline
header — `var u = str_from(..)`, `var u: Str = str_from(..)`, `fn f(u: Str)` — a `Str` handle global (in the
declaration zone an untyped `var U = str_from(..)` too), a closure's capture of one, a `Str` field (`*o.s`), and a
call or method declared `: Str` (`*str_from(..)`, `*u.clone()`). So `var w: Str = *u;` is w's own copy of the header
(a later `u.len = 1` leaves w), `w = *u` into an inline `Str` copies it, `f(*u)` / `str_len(*u)` pass u, `o.s = *u`,
`h = *u`, `var q: *Str = *u;`, `W { *u, 1 }` and `return *u;` store or return u, `gg<Str>(*u)` and `e.eq(*u)` pass
it, `(*u).len` reads it, and through a callee held in a variable `*u` is warned about as `*p` is (D3) — wrapped
(`(*u)`, `*(u)`), in a for step and at top level alike; into another struct it is refused by name (*cannot copy '*u'
into a variable of a different struct/vector type: 'l'*). Through 6.7.24 each read the header's first word, the data
pointer, as the header: `var w: Str = *u; str_len(w)` was 0 (or a crash), `w = *u` warned *assigning non-pointer to
typed pointer*, and `(*u).len` was refused. In the declaration zone, `var W: Str = *U;` with U an untyped global the
zone types `Str` only after that line (`var U = V.clone();` of another untyped global, a fn declared below) is
refused by name — *cannot copy-init 'W' from a dereference of a Str global the zone types only after this line
(annotate it `: Str`)* — since W was laid out before U's type was known. Kept: an untyped word is no handle (`var v =
load64(x); var w: Str = *v;` binds the word `*v` reads), an untyped position takes the data word (`var x = *u;`, an
untyped parameter; 6.7.13's D18 (c)). A store THROUGH a handle (`*u = t`, `*u = gt`, `*u = *p`) is the store through a
`*Str` since 6.8.0's a21 (*Under `*` a struct handle is the `*S` its word is*, the handle line above).

At top level, `var H: Str = gt;` with `gt` an inline `Str` global binds a handle global to gt's static
header, as the same line in a fn does — in the declaration zone and after the first statement alike (the
user's decision D21 (a), 2026-10-16): `H.len = 3` writes `gt.len`, `H = str_from("xy")` rebinds H and leaves
gt. Through 6.7.13 H was a 16-byte copy of gt. `var P: *Str = gt;` takes the same address. A `gt` declared
below H binds too, in the declaration zone — its address is static (the user's decision D17, 2026-10-18; through
6.7.14 it was refused *cannot copy-init 'H' from a global declared below it*). The untyped `var H = gt;`
keeps gt's first word at top level, as every untyped top-level global keeps a struct's (the user's decision
D22 (b), 2026-10-16, with 6.7.13's D6 (b)) — so `f(H)` reads the string's bytes as a header; annotate it
`var H: Str = gt;`. In a fn, `var h = gt;` is the handle.

## Syscalls

```
syscall(1, 1, "hello", 5);          # write(fd=1, buf, len=5)
var n = syscall(0, 0, &buf, 256);   # read(fd=0, buf, len=256)
syscall(60, 0);                      # exit(0)
```

## Multi-Return

```
# Native multi-return (v3.7.2) — return (a, b) puts values in two return registers (rax:rdx on x86_64)
fn divmod(a, b) { return (a / b, a % b); }
var q, r = divmod(10, 3);       # q = 3, r = 1 — destructuring bind
q, r = divmod(20, 3);           # q = 6, r = 2 — re-assigns existing variables (6.7.7)

# The bind DECLARES its names, each like a `var` (6.8.2, the user's decision of 2026-12-23): in a fn a name its own scope
# already has — a variable, a parameter, an earlier bind's — is "duplicate variable", a const's is "'r' is already declared in
# this scope (a const)", and one list may not name a variable twice. An inner block may use the name again. `_` is a name like
# any other. Through 6.8.1 these compiled and the last one was read.
#   var r = 0; var q, r = divmod(10, 3);      → error: duplicate variable   (write `var q = 0; q, r = divmod(10, 3);`)
#   var t, a = f(); var t, b = g();           → error: duplicate variable   (`var t2, b = g();`, or `{ var t, b = g(); .. }`)
#   var _, _ = divmod(10, 3);                 → error: duplicate variable
# A block written outside every fn is such a scope too (6.8.4, § *A top-level block scopes its `var`s*). At top level, outside
# every fn and block, a second declaration of a name starts a new variable, or is the one global's (*Declaring a global
# twice*), as a second `var` does; one list naming a variable twice is refused there too.

# ⚠ Parens are REQUIRED on the return and FORBIDDEN on the bind:
#   return a, b;        → error: expected ';', got ','
#   var (q, r) = f();   → error: expected identifier, got '('

# Declared multi-value return (v6.5.21) — arity 2 or 3, types in the signature
fn two_product(a, b): (f64, f64) { return (f64_mul(a, b), f64_add(a, b)); }
var prod, err = two_product(x, y);   # both bindings are typed f64
fn dd_pow10(k): (i64, i64, i64) { return (hi, lo, bexp); }
var hi, lo, bexp = dd_pow10(k);

# Declaring the return type is what lets the compiler check a FORWARD call's
# arity and type the bindings. An undeclared `return (a, b);` still works and
# leaves the bindings untyped.
# A call through `&f` is f's call here too (6.8.7): `var a, b = callptr(&two);` and `fncallN(&two, ..)` take two's types,
# and a wrong count, a callee of one value and a struct over 16 bytes are refused as for `two()`. Through 6.8.6 an f64
# element was an integer and the others read registers that nothing had set. Of a callee held in a variable,
# `callptr(fp, ..)`, nobody knows either: its bindings are untyped, their count is yours to get right.

# A fn declared `: (T1, T2[, T3])` returns its values (6.7.11). Every `return` is one of:
#   return (a, b);                    # a literal of the declared arity
#   return t;                         # a tuple of the declared values (see Tuples)
#   return g(x);                      # a call returning as many values, forwarded — `(g(x))`,
#                                     # an undeclared `g` whose returns are `(a, b)`, a method —
#                                     # or one whose callee is unknown (`callptr(fp, ..)`)
# Anything else is refused — `'f' returns 2 values - return (a, b)` — because it fills only
# the first return register and the caller's `b` read whatever an earlier call left:
#   return 5;   return p;   return;   # one value; a struct local (its first word); bare
#   return (a, b, c);                 # another arity
#   return one(x);   return mk();     # a one-value callee; a struct callee (a struct is
#                                     # not multiple values)
#   ret2(a, b);                       # two values in a fn declared with three (6.7.13): the
#                                     # caller's third read what an earlier call left
# In a generic it is one report, naming the generic (`'gr' returns 2 values ..`) however many
# instances re-parse the body, and none beside an error the statement already has (`return 1, 2;`
# is `expected ';'` alone) — 6.7.16; it was one line per instance, each naming `gr$P`.
# Each ELEMENT of `return (a, b[, c]);` is one word, so a struct value over 8 bytes is refused there —
# a struct local, parameter or global, a call, method or operator returning one, a by-value field,
# `*p` — at the element, in every multi-value fn, declared or not (6.7.16, the user's D90; it handed
# back the struct's first word, and the caller's binding passed on as the struct faulted):
#   fn mv(): (Pt, i64) { var b: Pt; return (b, 5); }  # 'mv' returns struct 'Pt' (16 bytes) as a multi-
#                                     # value element - return its pointer, or its fields as elements
#   return (&b, 5);   return (b.x, b.y, 5);           # its pointer, or its fields
# An 8-byte struct is one word and is returned whole; the declaration `(Pt, i64)` stays as it is. A
# HANDLE named whole is its pointer and stays an element: `var q: Pt = alloc(16); return (q, 5);` (a
# struct local initialised from an address, or a pointer-mode global) hands back the address, as before.
# A VECTOR value is no element either (6.7.17, the user's D25) — a vector local, parameter or closure
# capture, `*pv`, `**ppv`, `*(&w)` — refused at the element in the same shape (it handed back lane 0):
#   fn two(): (f64v2, i64) { var v = mk2(41, 7); return (v, 3); }  # 'two' returns vector 'f64v2' (16
#                                     # bytes) as a multi-value element - return its pointer, or its
#                                     # lanes as elements
#   return (load64(&v), load64(&v + 8), 3);   fn lp(pv: *f64v2): (*f64v2, i64) { return (pv, 2); }
# The declaration `(f64v2, i64)` stays as it is; a vector CALL as the element is refused in D100's words.
# A body that reaches its closing `}` returns 0 for every value (6.7.13, the user's decision of
# 2026-10-15), as running off the end of a bool fn returns `false` — every `return` is untouched,
# and nothing is refused. Through 6.7.12 the caller read whatever an earlier call left in the
# second (and third) return register:
#   fn f(x): (i64, i64) { if (x > 0) { return (1, 2); } }    # f(0) is (0, 0); f(1) is (1, 2)

# A sync fn declared ONE type may still return several values — kept (6.7.13, the user's decision
# of 2026-10-15) — but spell it `: (T1, T2)`: that names each value's type and checks every return.
#   fn g2(): i64 { return (1, 2); }   # `ret2(1, 2);` likewise
# The declared type types each value: a `: f64` fn's values are each an f64 (its bindings are f64,
# and `var t: (i64, i64) = g(..);` is refused), and a `: bool` fn's first value is checked as its
# bool. Pass 1 counts it as it counts an undeclared fn (every `return` `(a, b)` — or `ret2(a, b)`,
# 6.7.14 — the body left only through them), so `var a, b, c = g2();` and a 3-tuple capture are refused. A one-name bind,
# `var a = g2();`, keeps the first value, as for any multi-value callee (`rethi()` reads the second).

# The destructure requires a CALL as the whole right-hand side (v6.5.21) — `f(..)`, `g<T>(..)`,
# `x.m(..)`, and a call through a fn pointer, `fncallN(fp, ..)` or `callptr(fp, ..)` (6.7.13: `callptr`
# was refused "needs a call"); a callee held in a variable is unknown, so its count is not checked.
# A method ending a chain on any receiver is that call too (6.7.16): `var c, d = w.p.m2();`, `h.w.p.m2()`,
# `w.gp().m2()`, `mk().p.m2()`, `(*pw).p.m2()` — through 6.7.15 "needs a call on the right-hand side". A generic
# step in the chain is typed as the method arm types it: `w.p.idv(q).m2()` / `w.p.idv<P>(q).m2()` with
# `fn idv<V>(self, x: V): V` continue through the struct V binds (`P`; a `: *V` return too), a `: G<V>` through
# that instance of G. A chain ending in a method on a step that is no struct reports that step's own error, as the
# one-name bind does (6.7.17): `var a, b = q.one().m2();` with `one` an i64 is "cannot take a field of the result of
# 'P.one': it does not return a struct" — through 6.7.16 "needs a call on the right-hand side". So does a call whose
# type-argument list the call refuses (6.7.20): `var t, v = g<u8>(a);` is "unknown type 'u8' as a type argument", as
# `var v = g<u8>(a);` is (`g<*i64>`, `nf<i64>` of a fn that is not generic, an undefined `nofn<i64>` likewise) —
# through 6.7.19 "needs a call on the right-hand side".
# Parentheses around the whole call are transparent: `var a, b = (f(7));`, `a, b = ((f()));`, a for
# step and both top-level zones destructure as unwrapped (6.7.14, the user's decision of 2026-10-16;
# they were refused "needs a call"). `(f(7)) + 1` and `(f(7) + 1)` are not one call.
# These are rejected rather than silently reading whatever rdx held:
#   var q, r = 42;                    # not a call
#   var q, r = dm(17, 5) + (k / 9);   # call is not the whole RHS
#   var x, y, z = f();                # count disagrees with f's declared arity
#   var a: i64, b: i64 = f();         # a name takes no annotation — f's declared return types them: "a multi-value
#                                     # destructure's names take no type annotation: 'a'", once (6.7.17; it was
#                                     # "expected '=', got ','" + "undefined variable 'b'" at each use of b)
#   var a, b, c, d = f();             # "a multi-value destructure binds 2 or 3 names - a call returns at most 3
#                                     # values", once, at d — a use of d stands down (6.7.20; it was "expected '=',
#                                     # got ','" + "undefined variable 'd'" at each use of d), as `a, b, c, d =
#                                     # f();` is refused
#   var q, r, z = dm(17, 5);          # `dm` is undeclared, but every `return` is `(a, b)` and its
#                                     # body is left only through them: it returns 2 values, and
#                                     # the count is checked as a declared one is (6.7.11)
#   var a, b, c = divmod_old(17, 5);  # ...and `ret2(a, b);` / `return ret2(a, b);` are two-value
#                                     # exits too (6.7.14, the user's decision of 2026-10-16): a
#                                     # body left only through them — ending in one, or in an
#                                     # if / elif / else whose every arm ends in an exit — returns 2
#                                     # values (the third name read a stale register). A body
#                                     # ending in an infinite loop no `break` leaves, whose exits
#                                     # are `ret2(..);` statements, is counted too (6.7.15). A
#                                     # `ret2(..);` statement starts after a `;`, `{` or `}`, or
#                                     # directly after a `case` / `default` label (6.7.16). A
#                                     # `ret2` inside an expression is not counted
#   var q, r = h3(5);                 # and in the other direction: `h3` undeclared, every `return`
#                                     # `(a, b, c)` — "binds 2 names, but 'h3' returns 3 values"
#                                     # (6.7.11, kept by the user 2026-10-15; through 6.7.10 the
#                                     # leading two were taken)
#   var a, b = one(1);                # `one` returns ONE value (6.6.17): every `return` is a
#                                     # single value and the body ends in one — at fn scope and
#                                     # at top level, a forward-declared `one` included. A body
#                                     # ending in `loop { }`, `while (1) { }` or
#                                     # `do { } while (1);` that no `break` leaves ends in its
#                                     # returns too (6.7.11), and `while (true) { }` /
#                                     # `do { } while (true);` (6.7.13)
#   var a, b = mk(5);                 # `mk` returns a struct over 16 B: it comes back through a
#                                     # hidden pointer, not registers, so there is no second word —
#                                     # `cannot destructure 'mk' - it returns struct 'Q', which is
#                                     # not in registers` (6.7.11). A 9-16 B struct's two words ARE
#                                     # its return registers: `var a, b = mk(5);` binds them, and a
#                                     # third name is refused; an 8 B struct is one value
# (Before 6.6.17 the top-level destructure above the first statement checked none of these.)

# Legacy builtins still work
fn divmod_old(a, b) { ret2(a / b, a % b); }
var q2 = divmod_old(10, 3);     # q2 = 3 (rax)
var r2 = rethi();                # r2 = 1 (rdx)
```

To keep a multi-value result whole, capture it in a tuple — `var t: (i64, i64) = divmod(10, 3);`,
then `t.0` / `t.1` — see [Tuples](#tuples).

**A multi-value call is not a struct value** (6.7.11). Where a named struct is expected — a by-value
struct argument (`take(mk(3))`, `take(b.mk(3))`, a named argument), a struct-typed declaration (`var p:
P = mk(3);`, at fn scope and at top level), a struct field (`h.p = mk(3);`) or an assignment to a struct
variable (`p = mk(3);`, a classic-`for` step too) — a call returning several values is refused by name at
every struct size, parentheses around it transparent: ``a multi-value call 'mk' is not a struct 'P'
argument - bind it first: `var a, b = mk(..);` `` (and `does not initialize struct 'P'`, `is not stored
into a struct 'P' field`, `is not assigned to struct 'P'`). It used to hand over its FIRST value as the
struct's address (a crash) or as one field. The call through `&mk` is refused alike, `callptr(&mk, 3)` and
`fncall1(&mk, 3)`, into a tuple's argument or field too (6.8.7; a callee held in a variable is a word). Bind the
values and build the struct: `var a, b = mk(3); var p = P { a, b }; take(p);`. A callee declared `: P` returns a
`P` and is accepted everywhere a `P` is (its `return (x, y);` is refused since 6.7.11: a tuple is not the struct). A `*P` (a `*Str` too) takes a word — the call's
first value, as `var x = mk(3);` does — and is not refused. A `Str` slot is a struct slot here (6.7.17, the user's
decision D99, 2026-10-22; through 6.7.16 it took the first value as the header's address): `var h: Str = mk(3);`, `h =
mk(3);`, `w.s = mk(3);`, `W { mk(3), 1 }` (a nested literal's `Str` leaf too), `*ps = mk(3);` through a `*Str`, a `Str`
argument (a generic's `x: T` at `T = Str` too) and `return mk(3);` from a fn returning `Str` are refused with the same
words naming `Str` (``a multi-value call 'mk' does not initialize struct 'Str' - bind it first: `var a, b = mk(..);` ``).
A `return` is the fifth such destination (6.7.13, the user's decision of 2026-10-15): in a fn returning a
struct of 8 bytes or less, `return mk(3);` (`(mk(3))`, `b.mk(3)` too) returned the call's first value as
the struct's word, and is refused as ``a multi-value call 'mk' is not returned as struct 'P1' - bind it
first: `var a, b = mk(..);` ``; the 9-16 byte and over-16-byte classes already refused it by their own
texts.

## Tuples

A tuple is a fixed group of values, each in its own 8-byte slot (6.7.7). `(a, b)` builds one,
`(i64, f64)` is its type, and `t.0`, `t.1`, … name its elements:

```
fn tuples(): i64 {
    var t = (5, 9);                  # (i64, i64): an un-annotated literal's elements are i64
    var p: (i64, f64) = (1, 2.5);    # a float element needs the type declared
    t.0 = t.0 + 1;                   # an element reads and writes like a field
    t.1 *= 2;                        # every compound operator
    t = (t.1, t.0);                  # every element is read before any is stored: a swap
    var u: (i64, i64) = t;           # a copy, by value
    u.0 = 100;                       # t is untouched
    if (p.1 > 2.0) { return t.0 * 10 + t.1; }   # 186 — p.1 is an f64: a float compare
    return 0;
}
```

A tuple is an **anonymous struct**: `(i64, f64)` is a struct of two 8-byte fields named `0` and
`1`, interned once per element list, so a struct's storage rules hold for it — it is stored
inline, copied byte for byte, passed to a parameter by address and copied on entry — except that
where a struct's first word would stand in for it as one value, a tuple is refused
([A tuple is not a number](#a-tuple-is-not-a-number)). Two
tuple types are the same type exactly when their element lists are equal: `(i64,i64)` and
`(i64, i64)` copy into each other, and a copy between any other pair is the struct copy's type
error. Diagnostics name a tuple by its spelling, `(i64, f64)`.

A tuple parameter takes the tuple's ADDRESS, so an untyped word passed to one — `take(&t)`, a
variable `u = &t`, a call `mk()` declared `: i64` that returns an address — is that address, as an
untyped value is a struct parameter's (a tuple has no `*T` spelling, so this is the way to pass one
by pointer). What can never be an address is refused (6.7.14, the user's decision of 2026-10-16): an
integer literal, `take(5)`, and a call returning several values, `take(g2(3))` — a fn declared one
scalar whose `return (a, b)` / `ret2` pass 1 counted too. So is an argument made only of literals and
operators (6.7.15, the user's decision of 2026-10-18): `take(-5)`, `take((-5))`, `take(5 + 0)`,
`take(~0)` — *cannot pass an integer to tuple parameter …* — and `take(true)` / `take(false)`, *cannot
pass a bool …*. The words name the argument's value: a boolean value (§ bool) — a comparison, `!x`,
`&&` / `||`, or any of these in parentheses: `take(1 == 1)`, `take(!0)`, `take((1 != 0))`,
`take(1 < 2 && 3 > 2)` — is *a bool* (6.7.16; until then *an integer*), and an operator applied to
one is not: `take((1 == 1) + 1)` and `take(!0 + 1)` are *an integer*. A float literal is a literal
too (6.7.16, the user's decision of 2026-10-19; until then it compiled and the callee read through the
double's bits): `take(1.5)`, `take(-1.5)`, `take((2.0))`, `take(1.5 + 1)` — *cannot pass an f64 to
tuple parameter …* — an f64 being the value the compiler types f64 ([Types](#types)): `take(1 + 1.5)`
and `take(2 * 1.5)` too (integer arithmetic on 1.5's bits, whose result keeps the f64 type), and
`take(~1.5)`. A float comparison, `take(1.5 < 2.0)`, is *a bool*, and `take(1.5 & 1)` and `take(2 +| 1.5)`
*an integer* (`& | ^ % << >> >>>` and the saturating / checked `+| +? -| -? *| *?` give an integer). A name (a const
too, an `f64` one
included), `&t` and a one-value call such as `take(one(3))` are words like any other and are passed
as the address; it is the caller's to make it one.

**Where the type goes.** A `var` (a local, or a global in either zone), a parameter, a struct
field, and a fn's multi-value return `: (T1, T2)` / `: (T1, T2, T3)`:

```
struct Seg { id; span: (i64, i64); }    # the tuple is laid out inline: Seg is 24 bytes

fn width(s: (i64, i64)): i64 {          # by value: the callee works on its own copy
    s.1 = s.1 - s.0;
    return s.1;
}

fn bounds(n): (i64, i64) {              # two values, in the multi-value return registers
    var t = (n - 1, n + 1);
    return t;                           # a tuple from a fn declared with its values
}

fn seg_demo(): i64 {
    var g: Seg;
    g.id = 1;
    g.span = (3, 10);                   # a literal stored into a tuple field
    var w = width(g.span);              # 7 — g.span is still (3, 10)
    var b: (i64, i64) = bounds(5);      # captures BOTH values: (4, 6)
    var lo = 0;
    var hi = 0;
    lo, hi = bounds(w);                 # re-assigns two existing variables: 6, 8
    return w + b.0 + hi + g.span.1;     # 7 + 4 + 8 + 10 = 29
}
```

A positional struct literal fills a tuple field's elements as leaves (`Seg { 1, 3, 10 }`) or takes
a whole tuple (`Seg { 1, t }`). A top-level `var ORIGIN = (3, 4);` is a global tuple; when every
element is a constant it is baked into the image, as `var G = P { 3, 4 };` is. `secret var t =
( .. );` is wiped whole at the fn's exit.

**Elements are `i64`, `f64` or `bool`**, 2 to 256 of them. An `f64` element is typed (`t.1 + t.1`
is a float add); a `bool` element is checked like a `bool` field. Everything else is refused by
name, each open to a later release: the narrow integers and `f32`, `u64` (its identity with `i64`
is undecided), `u128`, a pointer, a slice, a vector, a struct or union, a nested tuple. Store a
narrow value in an `i64` element. **An un-annotated literal is `(i64, …, i64)`**: an untyped
float is an integer bit pattern (ADR-002), so `var p = (1, 2.5);` is refused — declare the
tuple's type, `var p: (i64, f64) = (1, 2.5);`. In an annotated literal an integer into an `f64`
element keeps its bits and is warned, as in a struct literal.

**`t.N` is a selector only when the digit touches the `.`.** `t.0.1` is two selectors; `t. 0`
(a space) is a name, a `.` and the number 0. A selector past the arity is an unknown field
(`unknown field '2' on struct '(i64, i64)'`), and so are `t.01` and `t.0x1`: the selector is the
whole run of letters and digits. `p.0` on a named struct is an unknown field too. A tuple has no methods: `t.m()`, `t.0()` and `impl (i64, i64)` are refused.

**Where a literal goes.** A `var` initializer, an assignment to a tuple variable (`t = (..);`),
a store into a tuple field (`h.p = (..);`), a tuple argument (`width((3, 10))`) and `return (a,
b);`. In the var, assignment, field and argument positions, parentheses around the whole literal
are transparent (`((1, 2))`); a multi-value return keeps its exact spelling, `return (a, b);`
(`return ((a, b));` is refused), and only in a fn declared `: (T1, T2[, T3])` or with no return
type — a fn returning a named struct refuses it (6.7.11). Anywhere else — an operand, an untyped or `callptr` argument, an
if-expression branch, `(1, 2).0`, a struct literal's element — it is refused by name. At top level
only the declaration works: `G = (3, 4);` and `take((1, 2))` build the literal in a frame temporary
first, so they need a fn.

### Capture by type: `var t: T = f();`

A tuple-typed destination **captures every value of a multi-value call** — `var t: (i64, f64) =
f();` in a fn or at top level, and `t = f();` into an existing tuple. A plain `var x = f();` is
still the call's **first** value (the documented `ret2` / `rethi()` idiom): nothing that compiled
before tuples changed meaning.

```
fn divmod(a, b): (i64, i64) { return (a / b, a % b); }
fn halves(x): (i64, f64) { return (x, f64_div(f64_from(x), 2.0)); }
fn pair_of(x) { return (x, x + 1); }       # undeclared: the capture does not check it

fn capture(): i64 {
    var x = divmod(20, 3);                 # 6 — one name is still the FIRST value
    var t: (i64, i64) = divmod(20, 3);     # (6, 2) — a tuple keeps every value
    var h: (i64, f64) = halves(5);         # (5, 2.5): the f64 element takes the f64 value
    t = divmod(t.0 * 10, 7);               # re-capture into an existing tuple: (8, 4)
    var u: (i64, i64) = pair_of(t.1);      # (4, 5)
    if (h.1 != 2.5) { return 0; }
    return x * 1000 + t.0 * 100 + t.1 * 10 + u.1;   # 6845
}
```

The right-hand side is what the destructure `var a, b = f();` takes ([Multi-Return](#multi-return)):
one whole call — `f(..)`, `g<T>(..)`, `x.m(..)` (6.7.16: or a method ending a chain on any receiver,
`var t: (i64, i64) = w.p.m2();`, which was "not a tuple" — a re-assignment on a parenthesised head too, `t =
(*pw).p.m2();`, `t = (p).mm(5);`), or a call through a fn pointer, `fncallN(fp, ..)` or
`callptr(fp, ..)` (6.7.14: `var t: (i64, i64) = callptr(fp, 5);`, `t = callptr(..)` and a global's were
refused "not a tuple"; its callee is unknown, so its count is not checked) — and nothing around it but
parentheses around the whole call, which are transparent: `var t: (i64, i64) = (two(3));`, `t = ((two(3)));` and a
global's capture it as unwrapped (6.7.14, the user's decision of 2026-10-16; they were refused "not a tuple"). A callee declared
`: (T1, T2[, T3])` is checked element by element: its arity must equal the tuple's, an `f64`
element takes an `f64` value, a `bool` element a declared `bool`, an `i64` element any other
value. A callee that declares no values — an undeclared `return (a, b)`, `ret2`, a `: stack`
pair, a `Result` / `Option` / `Tagged` pair — is not checked, exactly as the destructure does not
check it (its `bool` element is refused: an unknown value is not a bool). Every value is read
before any is stored, so `t = f(t.1, t.0);` reads the old `t`.

**`a, b = f();` re-assigns existing variables** (two or three plain variables: locals,
parameters, globals; a classic-`for` step too) with the destructure's contract, except that a
struct- or vector-returning callee is refused by name, as the capture refuses it: a struct return
is not multiple values. A loop that re-polls no longer binds a fresh pair on every pass:

```
fn reading(k): (i64, i64) {                # (status, value): status 0 = the last one
    if (k < 3) { return (1, k + 4); }
    return (0, 9);
}

fn drain(): i64 {
    var st = 1;
    var v = 0;
    var acc = 0;
    var k = 0;
    while (st != 0) {
        st, v = reading(k);                # re-assigns both on every pass
        acc = acc * 10 + v;
        k = k + 1;
    }
    return acc;                            # 4569
}
```

**`return t;` returns a tuple** — a local, a parameter or a global — from a fn **declared with
its values** (`: (i64, i64)`, the element classes matching exactly), in the same registers
`return (t.0, t.1);` uses. From any other fn (undeclared, scalar, struct, a closure, an `async
fn`) it is refused by name.

**A closure captures a tuple as it captures a struct**: a by-value copy of the whole tuple, taken
when the closure is made.

```
fn closure_demo(): i64 {
    var t = (1, 2);
    var c = || t.0 * 10 + t.1;     # c holds its own copy of t, taken here
    t.0 = 9;                       # ... so this write is not seen
    return fncall0(c);             # 12
}
```

### A tuple is not a number

A whole tuple is not one value, so it has no meaning in a scalar position. Under the plain
struct rule `t == u` would compare first words and `var x = t;` would copy one; both are refused:

```text
var t = (1, 2);
var u = (3, 4);
if (t == u) { .. }      # error: tuple 't' used as a value - take an element (`t.0`)
                        #        or copy it whole into a tuple
var x = t;              # the same: write `var x: (i64, i64) = t;`, or read `t.0`
t = 5;                  # error: cannot assign a value that is not a tuple to tuple 't'
```

The same holds for `if (t)`, `print(t)`, `t + 1`, an untyped-parameter argument and a whole
tuple FIELD (`h.p == 5`). Compare elements, or copy the tuple into a tuple place.

### Refused by name

| Shape | The error |
|---|---|
| `(i32, i64)`, `(*T, i64)`, `(P, i64)` | `a tuple element is i64, f64 or bool, not 'i32'` (…) |
| `var p = (1, 2.5);` | `a float element needs the tuple's type declared …` |
| `(1, 2) + 3`, `g((1, 2))` (untyped `g`) | ``a tuple `( .. )` is a value only as a `var` initializer, …`` |
| `return ((1, 2));` | ``a multi-value return is written `return (a, b);` - drop the extra parentheses`` |
| `return (a, b);` from a fn declared `: P` (a named struct, any size; 6.7.11) | ``a fn returning the struct `P` returns that struct — `(a, b)` is a tuple, another type`` |
| `ret2(a, b);` in a fn declared `: P` (any size; 6.7.13) | ``a fn returning the struct `P` returns that struct — `ret2` writes two values`` |
| `var k: i64 = (1, 2);` (an annotation that is refused itself — `var k: Nope = (1, 2);`, `var k: = (1, 2);` — is its one error, 6.7.16) | `a tuple literal cannot initialize 'k' - its declared type is not a tuple` |
| `G = (3, 4);` at top level | `a tuple literal assigned at top level has no frame to be built in …` |
| `var t: (i64, i64) = mk();` (`mk` returns `P`) | `cannot capture 'mk' into tuple (i64, i64) - it returns struct 'P', not a tuple` |
| `a, b = mk();` (`mk` returns `P`) | `cannot re-assign from 'mk' - it returns struct 'P', not multiple values` |
| `var a, b = mk();` (`mk` returns a 24 B `Q`), `var a, b, c = mk();` (a 16 B `P`; 6.7.11) | `cannot destructure 'mk' - it returns struct 'Q', which is not in registers …` / `cannot destructure 'mk' into 3 names - it returns struct 'P', whose 2 words are its return registers …` |
| `var a, b = mkv(41, 7);` / `a, b = mkv(41, 7);` (`mkv` returns a vector: a method, an explicit instance, wrapped, `callptr(&mkv, ..)` / `fncallN(&mkv, ..)`, three names, in the declaration zone too; the declaration and the `&f` spellings 6.7.16 — they bound the integer return registers a vector return does not write: x86_64 / aarch64 0, Windows garbage) | `cannot destructure 'mkv' - it returns a vector, not multiple values` / `cannot re-assign from 'mkv' - it returns a vector, not multiple values` |
| `var t: (i64, i64) = f();` (`f` is `: (i64, f64)`) | `cannot capture 'f' into tuple (i64, i64) - it returns 2 values, (i64, f64)` |
| `var t: (i64, i64, i64) = dm(17, 5);` (`dm` undeclared, every `return` is `(a, b)`; 6.7.11) | `cannot capture 'dm' into tuple (i64, i64, i64) - it returns 2 values` |
| `var t: (i64, i64) = one(1)` (or `(one(1))`), `= f() + 1`, `= 5` | `cannot initialize tuple 't' with a value that is not a tuple` |
| `var t: (i64, i64) = u;` (`u` a struct value, or a tuple of another type — `(i64, i64, i64)`; a global in the declaration zone too, 6.7.16: it also said "… not a tuple" first) | `cannot copy 'u' into a variable of a different struct/vector type: 't'` |
| `take(f())` / `take(b.f())` into a tuple parameter (`f` declared, or undeclared with every `return` `(a, b)`; 6.7.13 — or declared one scalar, `fn f(a): i64 { return (a, a + 1); }`, with `ret2` too; 6.7.14) | ``a multi-value call 'f' is not a tuple argument - bind it first: `var t: (i64, i64) = f(..);` …`` |
| `take(5)` into a tuple parameter (an integer literal; 6.7.14), or any argument made only of literals and operators, `take(-5)`, `take(5 + 0)` (6.7.15) | `cannot pass an integer to tuple parameter 't' (i64, i64) of 'take' - it takes a tuple` (`take(true)`, and a boolean value — `take(1 == 1)`, `take(!0)`, 6.7.16: `cannot pass a bool …`; an f64, `take(1.5)`, `take(-1.5)`, `take(1.5 + 1)`, 6.7.16: `cannot pass an f64 …`) |
| `take(mk())` / `take(b.mk())` into a struct `P` parameter, `var p: P = mk();`, `h.p = mk();`, `p = mk();` (`mk` returns several values; 6.7.11; a `Str` slot too, 6.7.17) | ``a multi-value call 'mk' is not a struct 'P' argument - bind it first: `var a, b = mk(..);` `` (… `does not initialize struct 'P'`, `is not stored into a struct 'P' field`, `is not assigned to struct 'P'`) |
| `h.p = f();` (wrapped, `h.p = (f());`, too: this one error, 6.7.15) | `a multi-value call 'f' is not stored into a tuple field - bind it first …` |
| `f().0` | ``cannot take a field of the result of 'f': it returns 2 values - bind them first …`` |
| `return t;` from a fn not declared `: (i64, i64)` | ``cannot return tuple 't' (i64, i64) - a tuple is returned by a fn declared with its values …`` |
| `return 5;`, `return p;` (a struct), `return one(x);` from a fn declared `: (i64, i64)` (6.7.11) | `'f' returns 2 values - return (a, b)` |
| `h.x, b = f();`, `a[i], b`, `*p, q` | ``a multi-value assignment `a, b = f();` re-assigns plain variables - a field is not one`` (…) |
| `a, b = 5;`, `a, b = t;` | `multi-value destructure needs a call on the right-hand side` |
| `first(t)` (`first` is generic) | `a tuple cannot bind a type parameter: 'first' is generic …` |
| a tuple type in a generic fn, a tuple field in a generic struct | `a tuple type in a generic fn is refused …` / `a tuple field in a generic struct is refused …` |
| `const C = (1, 2);`, a tuple in a `const fn` | `a tuple in a const context …` |
| `*(i64, i64)`, `[(i64, i64)]`, `(i64, i64)[4]`, `sizeof((i64, i64))`, `Box<(i64, i64)>` | `a tuple type cannot be a pointer target` (… a slice / array element, a sizeof operand, a type argument) |
| `#derive(..)` on a struct with a tuple field, but `#derive(Debug)` alone | `#derive reads named field types; 't' is a tuple …` |

## Switch Case Blocks

```
# case bodies can be blocks with scoped variables (v3.7.4)
switch (cmd) {
    case 1: {
        var buf = alloc(1024);
        process(buf);
    }
    case 2: result = 42;         # inline case still works
    case 3, 4: { result = 7; }   # one body for two values (6.8.6)
    default: { result = 0; }
}
```

The braces of a **case body** open a scope; the `switch`'s own do not. What an unbraced case declares belongs to what stands
around the `switch`: the cases below it and the code after the `switch` see the name (its value is there only when that case
ran), and two unbraced cases that declare one name declare it twice — `duplicate variable` in a fn and in a top-level block
(6.8.4). Give each case its braces. A `match` arm always has its own.

## Derive Accessors

```
# Auto-generate getters/setters (v3.7.1)
#derive(accessors)
struct Config { host: Str; port; timeout; }
# Generates: Config_host(p), Config_set_host(p, v),
#            Config_port(p), Config_set_port(p, v), etc.
```

`#derive(accessors)` applies to a **struct** only. On an `enum` it is a compile error, by
name, whether it is the first directive or stacked under `#derive(Serialize)` /
`#derive(Deserialize)` (v6.6.10; before that an enum's members were emitted as 8-byte
"fields" — `col_RED(p)` read `p + 0`, and the members' values were never involved). Derive an
enum's name codec with `#derive(Serialize)` / `#derive(Deserialize)` instead (below).

Stacked derives emit the same fns in **any order**: `#derive(accessors)` above or below
`#derive(Serialize)` or `#derive(Deserialize)` gives the accessors AND both JSON codecs
(v6.6.10; before that, accessors directly above Deserialize emitted no codecs, and the first
call to `X_from_json_str` failed as an undefined function).

An accessor reads and writes at the field's own width: an `i8` / `i16` / `i32` field gets
`load8/16/32` and `store8/16/32`, and so (6.7.10) does a `u8` / `u16` / `u32` field and an `f32`
one (4 bytes); everything else (untyped, `i64`, `u64`, `Str`, `Vec<T>`, `f64`, a nested
`#derive`d struct) an 8-byte slot (v6.6.7; before that every accessor was `load64` /
`store64`, so a narrow field's setter wrote into its neighbours). An `i8` / `i16` / `i32` getter
**sign-extends**, exactly as `p.field` reads one: after `P_set_x(p, -1)` on an `i8` field, both
`P_x(p)` and `p.x` are `-1` (a bare `load8` would give 255). A `u8` / `u16` / `u32` getter
**zero-extends**, as `p.field` reads one: after `P_set_a(p, -1)` on a `u8` field, `P_a(p)` is
255. An `f32` getter returns the field's binary32 bits, untyped, as an `f64` getter returns
binary64 bits (see *f64 fields are typed* above). Every `#derive` reads the body the way the
parser does — comments, blank lines, `a : T` spacing, `;`-less fields and `,`-separated enum
members are all fine — and the build FAILS if its field offsets disagree
with the struct's real layout, which today means a field typed with a struct that is not itself
`#derive`d: derive the inner struct too. A struct NAME `#derive`d twice is checked too
(v6.6.11): the parser keeps the FIRST layout, so a second definition whose field names, order or
size differ is a compile error (`#derive: struct 'A' is defined again with different field names,
order or size`) — its accessors would read and write the first layout's bytes. Before v6.6.11
that second definition built with only warnings: a larger one's setters wrote past the first's
`sizeof`, and `{ x; y; }` redefined as `{ y; x; }` had every setter write the other field. The
same field names at the same offsets still build — an identical copy (one struct vendored by two
libraries), or one whose field TYPES differ at the same width (`f64` in one, `i64` in the other).

**An array field's accessors take an index (6.7.22).** `w: i16[4]` in `struct P` gives `P_w(p, i)` and
`P_set_w(p, i, v)`, which read and write element `i` at the element's width by the rules above: an `i16` element
sign-extended, an `f32` one its untyped bits, a `bool` one typed. An array of structs has no accessor, and the derive
refuses it by name. The index is not checked, under the
[bounds-checked mode](#the-bounds-checked-mode-678) either, as no raw `load` / `store` is: `p.w[i]` on a `*P` is the
checked spelling.

**An accessor costs what the load or store it stands for costs (6.7.23).** Inside a fn, a getter or setter of one field
or of an array field's element compiles to the same instructions as the `loadW(p + OFF)` / `storeW(p + OFF, v)` written
out, whatever the arguments are, so a hot loop gains nothing from `const` offsets. The arguments still run once each, in
the order written. At top level an accessor is a call.

Every `#derive` takes an array whose `N` is a **written number** (`f32[12]`, `u8[0x40]`): the preprocessor computes the
field offsets before any constant has a value, so a name or an expression there is refused (`#derive needs a written
number as an array's size; 'w' states a name or an expression (in the declaration of P)`). The struct itself may use
either; only the derive needs the number.

A preprocessor directive (`#ifdef`, `#ifndef`, `#if`, `#elif`, `#else`, `#endif`, `#ifplat`,
`#endplat`, `#define`) **inside** a `#derive`d declaration, or between the `#derive(...)` line
and the declaration, is a compile error naming the directive (v6.6.8). The derived code is
generated from every line of the body, so a conditional field cannot follow the branch the
parser compiles; put the conditional around the whole `#derive` + declaration instead. A `#`
comment in the body is fine. `#derive(Serialize)` writes a negative `i8` / `i16` / `i32`
field as the negative number it holds (v6.6.8; it was zero-extended — `-1` in an `i8` wrote
`255`).

## Derive Debug (6.7.23)

`#derive(Debug)` on a struct or an enum writes the text of Rust's derived `Debug`, `{:?}` and `{:#?}`, byte for byte. It
generates one fn:

```cyrius
include "lib/float_text.cyr"    # a float's digits

#derive(Debug, name = "DVec3")
struct PvV3 { x: f64; y: f64; }

#derive(Debug)
enum Flow { FLOW_LAMINAR; FLOW_TURBULENT; }

#derive(Debug)
enum Shape: union { Nothing(); Moved(PvV3); }

#derive(Debug)
struct Particle { id: i32; pos: PvV3; flow: Flow; trail: Vec<PvV3>; tag: Str; }

fn show(p: *Particle, sb): i64 {
    Particle_debug(p, sb, 0);      # Particle { id: 7, pos: DVec3 { x: 1.0, y: -0.5 }, flow: FLOW_LAMINAR, trail: [], tag: "a\"b" }
    return p.debug(sb, 1);         # the same over several lines, four spaces a level
}
```

**`T_debug(p, sb, alternate)`** appends to a `str_builder`: `alternate` 0 is the form on one line, any other value the indented
one. It returns 0, or -1 when the text cannot grow (the builder then holds an unfinished text: discard it). It never ends the
process, and grows the builder through the builder's own Allocator. On a struct and an `enum E: union`, `p` is an address and
`t.debug(sb, 1)` is the same call. On a plain enum it is `E_debug(v, sb, alternate)`, `v` the value, called by that name.

| the type | `alternate` 0 | `alternate` 1 |
|---|---|---|
| a struct | `T { a: 1.0, b: 2 }` | `T {\n    a: 1.0,\n    b: 2,\n}` |
| a struct with no fields | `T` | `T` |
| a struct that also derives `Serialize, array` | `T(1.0, 2)` | `T(\n    1.0,\n    2,\n)` |
| a tuple field | `(1, 2.0, true)` | one element a line |
| a `Vec<T>`, a `T[N]` | `[1, 2]`, `[]` | one element a line, `[]` |
| a plain enum | `FLOW_LAMINAR` | the same |
| an `enum E: union` | `Moved(DVec3 { x: 1.0, y: -0.5 })`, `Nothing` | `Moved(\n    DVec3 {\n …` |

- **The type's name** is the declared one, or the one given with `name = ".."`. The option is a struct's: an enum's text is its
  variant's name alone, so the build stops there. A variant's name is the one declared; the `names` of a
  `#derive(Serialize)` are the JSON's, as serde's rename leaves Rust's `Debug` alone.
- **A field** is untyped, `i8`..`i64`, `u8`..`u64` (unsigned), `f64`, `f32`, `bool`, `Str`, `cstring`, a pointer (the number it holds), a
  tuple, a `Vec` of any of these or of `Vec`s, a `T[N]`, or a struct or an enum with a `#derive(Debug)` of its own. A field
  typed with a type that has none stops the build, which names the field and the type; so does a `dyn`. A tuple field is
  Debug's alone: the JSON codecs and the accessors still refuse one, so a struct that holds one derives neither.
- **A float** is written by `lib/float_text.cyr` (`fmt_float_debug`, `fmt_f32_debug`): the shortest digits that read back, `1.0`,
  `1e16`, `9.999999999999999e-5`, `NaN`, `inf`, an `f32` with its own. A type that holds one needs that include, and the build
  stops and says so without it. A type with no float needs no more than `lib/str.cyr`, and `lib/bayan.cyr` is never needed.
- **A `Str` or a `cstring`** stands in quotes, with `\"` `\\` `\n` `\r` `\t` `\0` escaped and every other control character
  (U+0001..U+001F, U+007F..U+009F) as `\u{1f}`. ⚠ Rust also escapes a character that does not print for another reason (an
  unassigned or private one, a zero-width one, a space other than U+0020, a combining mark that opens the text); here it stands
  as it is.
- **What Rust has no value for:** a 0 `Str` or `cstring`, a 0 element of a `Vec<struct>` and `T_debug(0, ..)` are `null`, a 0 `Vec`
  is `[]`, and a value no variant has is its number.
- **Beside `#derive(Serialize, matrix = cov(rows, cols))`** the block is written as its rows, `cov: [[1.0, 0.0], [0.0, 1.0]]`, and the
  two counts are left out, as in the JSON. The other options of `Serialize` change nothing here.
- It stacks with the other derives in any order, and a `public` type's is public. A fn `T_debug` the program defines itself
  meets the derive's: with three parameters the later of the two definitions wins (the duplicate-fn warning), so the program's
  is the one called only when it stands below the type; with another number the build stops.
- Beside `#derive(accessors)` no field may be called `debug`: its getter would be `T_debug` too. The build stops and names the
  field. `to_json` and `to_json_a` beside a JSON derive, and a field `set_x` beside a field `x`, are refused the same way.

## Derive Serialize on a struct

`#derive(Serialize)` (or `#derive(Deserialize)`: either one gives both directions;
`#derive(Serialize, writer)` gives [the writer alone](#derive-serialize-on-a-struct)) on a struct
generates `T_to_json(p, sb)`, which appends the struct at `p` to a `str_builder` as a JSON object,
and two decoders that each return a newly `alloc`'d `T` filled from a document: the scanner
`T_from_json_str(text)` over the JSON text, and the pairs form `T_from_json(pairs)` over
`bayan_json_parse(..)`'s result. Both zero the struct first, so a key the document lacks leaves its
field 0 — but a `Vec` field of an object the document holds, which both give an empty vec (6.7.19; the
top-level object, a nested struct's object and a `Vec<struct>` element's alike). A nested struct field
whose key is missing, or whose value is not an object, is left 0 whole, its `Vec` fields included: 0
handles, so test one before `vec_len` (the nested-struct rule below). Through 6.7.18 the scanner left
a missing `Vec` key's field 0, which `vec_len` faulted on (both wrote it back `[]`, as they still do),
and the pairs form left a missing key's field as allocated (6.7.19's `alloc_push` scopes made that
visible: a reset arena hands its old bytes back, and a missing `Str` came back a wild pointer). Both
return 0 when the struct's own allocation, a nested struct field's, or a `Vec` field's vec or its
growth is refused (6.7.19; each wrote through the 0 and faulted, stored it, or exited the process on
the growth), and (6.7.21) when a `Str` or `cstring` field's copy is refused, or, in the pairs form,
a nested object that `bayan_json_parse` refuses — a refused allocation, or (bayan 1.11.1) a duplicate
key inside it: the decoder returns 0, never a field read as absent. Through 6.7.20 those came back as a
struct with that field 0 (a nested struct's every field), as if the document lacked the key. The pairs
form also allocated a `Str` key per field (`str_from("<field>")`), a refused one reading its field
absent too; it now looks each key up as the C string it is (`bayan_json_get_by_cstr`), allocating
none. A `null` or missing `Str` / `cstring` allocates nothing and is no failure. `T_from_json(0)`
— what `bayan_json_parse` answers for a document it refuses — returns 0, as `T_from_json_str(0)`
does (6.7.21; through 6.7.20 it returned a zeroed struct, every key read as absent). An object
holding a key twice is refused by both decoders, at the top, in a nested struct's object and in a
`Vec<struct>` element alike (6.7.21): `bayan_json_parse` refuses it (bayan 1.11.1), and the scanner
keeps each object's keys and refuses a duplicate as bayan does — keys compared decoded (`"n"`
and `"\u006e"` are one key; a key whose escapes bayan's string parser does not take compares as
its bytes), unknown keys as well, a value's own keys (an unknown key's object, a string's text)
not the object's. Through 6.7.20 the scanner read the key's last value (`{"n":5,"n":6}` gave n
6). The scanner keeps one key set a decode: `T_from_json_str` holds it (1,056 bytes of its frame) and
decodes through `_T_from_json_ks(json, ks, d)` (`d` the object's nesting level, 1 at the top), which a
nested struct's object and a `Vec<struct>` element decode through with the same set, so the stack a
nesting level costs is about what 6.7.20's did — and a decode is at most 128 levels deep (the nesting
cap, below). The keys of the objects open along
the decode share 32 entries in place; past them the set allocates a table (and an object of more than 32
keys a sort's scratch), which leaks on a bump allocator like the rest of the decode; a refused one
is the decoder's 0. It needs `lib/bayan.cyr` in scope. A field name declared twice (a warning; an error under
`--strict`, see [Structs](#structs)) has one key, the first field's: the writer writes it once
and both decoders fill only the first field, the later one left 0 (6.7.20; the pairs form filled both).

**A writer that reports a refused allocation (6.7.21).** `T_to_json` appends through the `str_builder`
verbs that end the process when a grow is refused (`str_builder: alloc failed`, exit 1 — kept). Each
derived struct also gets `T_to_json_a(a, p, sb)`: the same bytes, every append through its `_a` verb
(the builder grows through the Allocator `a`), a nested derived struct's or enum's field through that
type's own `_to_json_a`; it returns -1 when any append was refused and 0 otherwise, and never exits.
After a -1 the builder holds an unfinished document: discard it. A field whose type's writer is
hand-written (no `#derive` wrote a `_to_json_a` for it: a struct no `#derive` above registered, or a
type no derive registers — an enum `#derive`d anywhere in the unit has its own, 6.7.21's a41) is
written through that `<type>_to_json` in both writers, a negative answer from it counted as -1; it can
still end the process itself. A program that already defines a fn named `T_to_json_a` for a derived
struct `T` (or `E_to_json_a` for a derived enum `E`) now meets the derive's: one taking 3 parameters
gets the duplicate-fn warning, and the last definition wins: below the type the program's replaces the
derive's writer, and a nested struct's `_to_json_a` then calls it; above the type the derive's replaces the
program's. One taking any other number of parameters stops the build (`duplicate fn 'T_to_json_a' disagrees about arity: this one takes 1, the one in ... takes
3`). Rename it.

```cyrius
include "lib/bayan.cyr"

#derive(Serialize)
struct Px { r: u8; n: u32; w: f32; host: cstring; note: cstring; s: Str; }

fn demo(): i64 {
    var p: Px;
    p.r = 255; p.n = 4000000000; p.w = 0.1;
    p.host = "a\"b"; p.note = 0; p.s = str_from("x\ty");
    var sb = str_builder_new();
    Px_to_json(&p, sb);
    var js = str_builder_build(sb);
    # {"r":255,"n":4000000000,"w":0.10000000149011612,"host":"a\"b","note":null,"s":"x\ty"}
    var q = Px_from_json_str(str_data(js));       # the scanner
    var r = Px_from_json(bayan_json_parse(js));   # the pairs form
    return load8(q) + load8(r);                   # 510: each gives every field back
}
```

A field is untyped or `i8`..`i64` (a JSON number; an `i8` / `i16` / `i32` written sign-extended), `u8`
/ `u16` / `u32` / `u64`, `f64`, `f32`, `bool` (`true` / `false`), `Str`, `cstring`, `Vec<T>` of integers, `f64`
or a `#derive`d struct (a JSON array), a fixed array `T[N]` (a JSON array of exactly N elements, 6.7.22:
below), or a nested `#derive`d struct (an object). A field typed with a `#derive`d enum (its `#derive` above the struct's or below it: below) is the 8-byte value at any number
of variants, written as its variant's name through the enum's own `E_to_json` (6.7.21; through 6.7.20
the field's address was passed, and every value was written `null`), and both decoders read it back by
name (6.7.21's a29): a JSON string naming a variant gives that variant's value, compared as the enum's
own `E_from_json_str` compares it, and any other value — a name that is no variant, a number (a
variant's value too), `null`, `true` / `false`, an object, an array — reads 0, the scalar rule below. A
name is compared as written, as a key is (`"\u0041"` is no `A`). The decoders never go through
`E_from_json_str`'s Result, so decoding such a field makes no `Ok` / `Err` call reachable
(lib/result.cyr is still what `E_from_json_str` itself calls: § on an enum; cx, which refuses any
unresolved call, needs it always). Through 6.7.20 only an enum of ONE variant built as a struct field:
at two or more the derive's layout check refused the build (`#assert failed: #derive: field offsets
disagree with the struct layout`), the derive sizing the field as the enum's member table, 8 bytes a
variant; and neither decoder read it — the scanner left it 0, and the pairs form called an
`E_from_json` no derive writes (`warning: undefined function 'E_from_json'`; a program that called
`T_from_json` was refused). A `Vec<E>` of a derived enum is written by name (a value that is no variant
`null`) and decodes element by element the same way, an element that is no variant walked whole and
skipped, as a `Vec` of integers skips one that is no number; through 6.7.20 it decoded to an empty vec
in both decoders. Both decoders read such a value through `_E_from_json_val`, which the enum's derive
writes beside its codecs. A field's type — an enum, a nested struct, a `Vec`'s element — is found among
the `#derive`s above the struct in the order the parser reads the unit: earlier in the same file, or in
a file included above the struct's `#derive`, at any include depth, exactly as if both sat in one file
(6.7.21's a33; through 6.7.20 a `#derive` in the entry file did not see one in a file the entry
includes, nor an included file's one in the files IT includes — each include depth's derives were
expanded before the next one's — so an enum field there was written `null` and not decoded, a `Vec` of
it decoded empty, and a nested struct was refused by the layout check). A derived ENUM is also found
below the struct (6.7.21's a41): every derived enum's name is known before any `#derive` expands, so an
enum derived later in the same file, in a file included after the struct's, or in a file that includes
the struct's file and derives it below that `include` (the entry's `#derive enum F` under `include
"b.cyr"`) is written and read by name exactly as one derived above — a field, a `Vec` of it, and the
field of a struct nested in this one or held in its `Vec` — the struct's codecs calling the enum's,
defined below them (a call resolves anywhere in the unit). An enum `#derive`d only in an `#ifdef`'d-out
arm is not known (the conditionals decide first): a field of that name is a type no derive registered,
written through a hand-written `<type>_to_json(<the field's address>, sb)`; the scanner skips it, and
the pairs form decodes an object there through a hand-written `<type>_from_json`, which a program
calling `T_from_json` defines (a nested type no derive registered, below). Through
6.7.20 an enum derived below the struct was not seen: an enum field was written `null` and not decoded
(`warning: undefined function 'F_from_json'`; a program that called `T_from_json` was refused), a `Vec`
of it written by name and decoded empty — and in the include-chain shape, where the deeper file's
derives expanded last, a field of two or more variants was refused by the layout check. A nested STRUCT
derived below the struct is refused, in one file or across files (`struct field type 'B' is declared
after its use`). A `Vec<Str>` field is not supported. Since 6.7.10 (through 6.7.9 each of these four was refused as an undefined `u8_to_json` /
`cstring_to_json` / …):

- **`u8` / `u16` / `u32`** are a JSON number read zero-extended (`4000000000`, never negative).
  Decoding stores at the field's width, so an out-of-range number truncates, as any narrow store
  does (`300` into a `u8` is 44) — no range check, as for `i8`..`i32`.
- **`u64`** (6.7.23) is written unsigned and read exactly over its whole range, as a field, a `u64[N]` and a
  `Vec<u64>` (`18446744073709551615` is 2^64 - 1, all bits set); an `i64` beside it stays signed. A number past the
  range wraps, as a narrower field's does. Through 6.7.22 a `u64` field was refused (`undefined function
  'u64_to_json'`), and so was a `Vec` of any unsigned type; a hand-written `u64_to_json` is no longer called.
- **`f32`** is written widened to f64, through bayan's f64 printer: 0.1f is `0.10000000149011612`,
  1.5f `1.5`. Decoding parses an f64 and rounds it to the nearest f32, so every value written comes
  back bit for bit, and a hand-written `0.1` decodes to 0.1f.
- **`cstring`** is `null` for a NULL pointer and otherwise an escaped JSON string — the `Str`
  escaper's bytes (`"`, `\` and U+0000..U+001F escaped, every other byte as is). Decoding gives NULL
  for `null` and otherwise a FRESH NUL-terminated copy (`alloc`'d; the field never points into the
  document): a JSON string unescaped per RFC 8259 — `\uHHHH` written as UTF-8, a surrogate pair
  joined into one 4-byte code point, a lone surrogate U+FFFD — and any other value its text as
  written (`42` gives `"42"`, `{"k":"a\"b"}` gives those 12 bytes; through 6.7.18 an object's or an
  array's escapes were decoded too). A quoted `"null"` is the four-byte string `null` in both
  decoders, never NULL. A decoded `\u0000` ends the C string there.
  Beside a program's own `struct cstring` (declared above the field, or an enum of the name on either side) such a field is
  that type's, here and in `#derive(Debug)`: `{"q":{"a":1,"b":42}}` (6.8.5; through 6.8.4 the writer read the struct's first
  word as an address and crashed). In a library's file it stays the string, unless that file declares the type.
- **`Str`** decodes every escape the same way in both decoders, into a fresh `Str` whose length
  counts a decoded U+0000. Through 6.7.9 the scanner decoded only `\n` `\t` `\r` and kept the letter
  of every other escape (`"\u0001\b"` read `u0001b`), and the pairs form stored bayan's value
  itself — every escape raw, and a borrow into the parsed document rather than a copy. As for a
  `cstring`, a 0 `Str` is `null` and back (6.7.19): a 0 field (what a document without the field
  decodes to) is written `null`, and a bare `null` decodes to 0 in both decoders; a quoted `"null"`
  is the four-byte string. Through 6.7.18 `T_to_json` faulted on a 0 `Str`, and the pairs form
  read a bare `null` as the four-byte string. Any other value — a number, `true` / `false`, an
  object, an array — decodes to its text as written in both decoders, as a `cstring`'s does
  (6.7.19: `{"s":42}` gives the `Str` `42`). Through 6.7.18 the scanner left the field 0, which
  `T_to_json` then faulted on (as above), and the pairs form gave the text with its escapes decoded.

**Size.** A derived struct holds up to 256 fields (a 257th is refused: `#derive struct field cap
exceeded`), of any of the kinds above in any mix, and its codecs build at that size on every target
(6.7.19): a field's work is a call into a helper the derive writes once per compilation. Through
6.7.18 each codec was one function holding every field's branches, and an x86 function (ELF, PE,
x86 Mach-O) holds at most 1023 jump targets, so a struct of more than 76 `Str` fields, 42 `cstring`,
98 integers, 47 `f64` / `f32`, 164 `bool` or nested structs, 109 `Vec` of integers or `f64`, 23
`Vec<#derive struct>` or 247 fields typed with a struct no derive registered was refused there with `function exceeds 1023 jump targets (x86 LASE cap) -
split the function`, a function the user could not split (aarch64 and cx built it). The names in a derived
declaration (its own, its fields', its variants', their types') may be of any length; through 6.7.22 one of 32 bytes or
more was refused (`#derive field name too long (max 31 bytes)`). A struct needs
at least one field for its codecs: `#derive(Serialize)` / `#derive(Deserialize)` on a struct with
none is refused by name (`... applies to a struct with fields; E has none`; through 6.7.18 the
build failed with `unexpected else`); `#derive(accessors)` alone on it builds and emits nothing.

A **nested `#derive`d struct** decodes in both decoders: the scanner decodes the object through
the inner struct's own scanner (its `_T_from_json_ks`, 6.7.21) and copies it in place, as the pairs
form does. A nested value that is not an object (`null`, a number, a string, an array), or a missing key, leaves the field 0
in both decoders — every field of it, a `Vec` field's handle too, which `vec_len` faults on and `T_to_json`
writes `[]` (6.7.19: the pairs form decoded an array of objects' first element), and a field typed with
a struct no `#derive(Serialize)` / `#derive(Deserialize)` above it registered (an accessors-only
struct among them) is skipped by the scanner. The pairs form decodes an object there through that
type's own `<type>_from_json`, and `T_to_json` writes the field through its `<type>_to_json`: a
program that calls either codec defines them by hand, or its build is refused naming the missing
one (`undefined function 'q_from_json' (reachable call site)`). The scanner walks every value it does not
take — that one, an unknown key's — WHOLE, string- and depth-aware, so an object, an array or a
string holding `,` / `}` never derails it. Through 6.7.10 both skipped to the first `,` or `}` at
any depth: the nested field stayed 0, the inner object's keys were read as the outer struct's (an
outer field of the same name took the inner value) and its `}` ended the scan, so every field after
it was lost; an unknown key holding an object fed its keys to the outer struct.

A **scalar field** — an integer (typed or untyped), `f64` / `f32`, `bool`, `Str`, `cstring` — whose value
is another JSON shape is walked whole too (6.7.13): the scanner takes what its type can take and then
skips the rest of the value, so an object or an array where a number, a `bool` or a string was expected
leaves the field 0 (a `Str` or a `cstring`, its text) and its inner keys stay inside it — `{"a":{"q":7,"b":9},"b":4}`
decodes with `b` 4, as the pairs form reads it. Through 6.7.12 those arms stopped at the value's `{` /
`[` (a `bool` at the first inner `,`), and the scan read the inner keys as the outer struct's: `b` was 9.
The pairs form reads every such value as the scanner does (6.7.19): a quoted value is a string, so `"3"`
in an integer field, `"1.5"` in an `f64` and `"true"` in a `bool` read 0, 0.0 and false in both decoders,
and an integer field takes a number's integer prefix (`1.5` and `1e3` read 1). Through 6.7.18 the pairs form
read a quoted value as the bare one, and read an integer by skipping every byte that is not a digit (`1.5`
gave 15, `1e3` 13, `{"a":1}` 1).

**An array field `w: T[N]` is a JSON array of exactly N elements** (6.7.22), in order, as serde writes a `[T; N]`:
`struct Ledger { id; w: f32[3]; }` is `{"id":7,"w":[1.5,0.0,-2.0]}`. An element is written and read as a field of
its type is, so `T` is `i8`..`i64`, `u8`..`u64`, `f64`, `f32`, `bool`, or a struct a `#derive(Serialize)` /
`#derive(Deserialize)` above registered (each element an object, as a nested struct's is; one that is no object is left 0
whole); any other type is refused by name. Both decoders refuse the document (they return 0) when the array holds fewer or more
than N elements, or when an element or a comma is missing (`[1,,3]`, `[1,2,]`): a fixed array has no other length to
take. An element of another shape reads 0 by the scalar rule below and still counts (`["x",2]` into an `i64[2]` gives
0 and 2). A missing key, or a value that is no array (`null`, a number, an object), leaves every element 0, as it
leaves any other field. `N` is a written number ([Derive Accessors](#derive-accessors)).

A TAB, LF or CR before or after a key's `:` is whitespace to the scanner, as a space is (6.7.19; RFC 8259
allows all four there). Through 6.7.18 the scanner skipped only spaces around the `:`, so `"k":\n5` or
`"k"\n:5` left a scalar, `bool`, `Str`, `cstring` or nested-struct field 0 and a `Vec<struct>` empty,
where the pairs form decoded it. A `Vec` of integers or `f64` decoded there only because its decode
scanned forward to the first `[` (the defect described below).

**What both decoders refuse.** `T_from_json_str` returns 0 for a NULL pointer, for text with no `{`,
and (6.7.19) for a key whose closing quote never comes before the NUL — at the top, inside a nested
object or inside a `Vec<struct>` element alike: every scan stops at the NUL. Through 6.7.18 the key
scan walked on to the next `"` anywhere in memory, so `{"k` returned fields read out of the next
allocation, or faulted at a page end; an inner object or element cut off in a key came back as a
field left 0 or a 0 element (which `T_to_json` then faulted on). Since 6.7.21 (its agent default a30,
with bayan 1.11.5) both decoders return 0 for every object `bayan_json_parse` cannot read to its `}` —
the top one, a nested struct's, a `Vec<struct>` element's: a raw control byte (below 0x20) or bytes
that are not UTF-8 in a key or a string, at any depth of a value; a key without its `:`; a `:`
without a value; a bare value cut by `"` `:` `[` `]` or `{`, or ended by the input's end; a value
followed by `:`; a closer of the wrong kind; a byte where a key belongs that is no `"`, `,`, `}` or
whitespace; and the input ending before the `}`. The scanner reads each object it decodes by bayan's
rules, so the two decoders give one answer for one text. Through 6.7.20 bayan answered the pairs
before such a member, so the pairs form returned a struct with every later field 0, while the
scanner read on: `{"a<TAB>":1,"n":2}` gave n 0 through one and n 2 through the other, and a
truncated document decoded as far as it went. What bayan tolerates both still read: bytes before the
object and after its `}`, a missing or doubled comma, a bare value it does not validate (`{"n":abc}`,
a control byte in one included), an escape JSON does not define, and an unknown key's (or another
type's field's) object, whose strings and closers are checked but not its members. A
well-formed object with unknown keys is a success with every missing field 0 (a `Vec` field, an empty
vec).
**The nesting cap (6.7.21's a32).** Both decoders return 0 for a document nested deeper than 128
levels — the top-level object is level 1, and each object or array inside it one level more,
wherever it sits (a nested struct's object, a `Vec` element, an unknown key's value, a `Vec<i64>`
field's arrays): `bayan_json_parse` refuses a member nested past its `_JP_MAX_DEPTH` (128), and the
scanner refuses at the same level. A document 128 levels deep decodes in both. The scanner checks an
object's level before it decodes it, so no document faults it however deep it nests, and it stops
at the cap whatever the document's size. Through 6.7.20 the scanner recursed once per nested
struct object or `Vec<struct>` element with no cap: a `Vec<Self>` document (`{"kids":[` repeated
about 52,400 times) faulted it on an 8 MB x86_64 stack (exit 139), and one past 128 levels decoded
through it whole, while the pairs form got bayan's pairs before the member nested past its cap
(`{"n":2,"z":<129 levels>,"k":3}` gave k 3 through the scanner and 0 through the pairs form). The
scanner's 128 is fixed: it builds without `lib/bayan.cyr` when no field calls a bayan fn, so it
cannot read bayan's var — a program that changes `_JP_MAX_DEPTH` moves the pairs form alone, and
bayan's flat parse reads at most 129 levels whatever it holds. Cost: a `Vec<struct>` element's text
is walked once more for each `Vec<struct>` level above it, at most 64 of them at the cap.

In a `Vec<struct>` array, an element that is not an object is walked whole and skipped. A stray `}`
there (`[}]`, `[1}]`, an element that lost its `{`) is a closer of the wrong kind, which both decoders
refuse (6.7.21's a30; through 6.7.20 it was skipped, the next whole element decoded). Through 6.7.18
it spun the decoder forever.

A **`Vec<T>` field whose value is not an array** (`null`, a number, a string, an object) decodes to an
empty vec in both decoders, and in a `Vec` of integers or `f64` an element that is not a number (a
string, an object, `null`) is skipped whole (6.7.19). Through 6.7.18 the integer / `f64` decode scanned
forward to the first `[`, so `{"xs":null,"k":5,"ys":[7,8]}` gave `xs` the array `[7,8]` and the scanner
lost `k` and `ys`; and it skipped a byte at a time, so the digits inside a string or an object were read
as elements (`["x1",{"a":2},3]` gave `[1,2,3]`) and a `]` inside a string ended the array.
A **`Vec<#derive struct>`** field decodes in both decoders, to the same vec (6.7.19): each object element
through the element struct's own scanner (`T_from_json_str`; a struct a `#derive` above registered through its
`_T_from_json_ks`, 6.7.21), any other element (a number, a string, `null`, an array) skipped
whole; a stray `}` refuses the document (6.7.21's a30, above). Through 6.7.18 the pairs form stored an empty vec for it whatever the document held
(`{"id":7,"pts":[{"x":1,"y":2}]}` gave `pts` one element through the scanner, none through the pairs form).

The escaper and the decoders are public in `lib/str.cyr`: `str_builder_add_json_str(sb, s)`
(`null` for a 0 `s`, 6.7.19), `str_builder_add_json_cstr(sb, p)` (`null` for a NULL `p`),
`str_json_unescape(p, n)` (a fresh `Str`) and `str_json_unescape_cstr(p, n)` (a fresh C string),
the last two over the `n` bytes between a JSON string's quotes; a value that is not a JSON string is
copied as written by `str_from_buf(p, n)` (a `Str`) and `str_cstr_from_buf(p, n)` (a C string),
6.7.19.

**A struct as a JSON array (6.7.23).** `#derive(Serialize, array)` writes a struct as the array of its fields in order,
serde's form of a tuple struct (glam's `DVec3`), and reads it back:

```cyrius
#derive(Serialize, array)
struct PvV3 { x: f64; y: f64; z: f64; }
#derive(Serialize)
struct Particle { id; position: PvV3; trail: Vec<PvV3>; }
# PvV3_to_json:     [1.0,2.0,3.0]
# Particle_to_json: {"id":7,"position":[1.0,2.0,3.0],"trail":[[4.0,5.0,6.0]]}
```

Its reader takes only an array of exactly that many values (blanks before it aside): any other length, a missing value or
comma, or any other value returns 0, and inside a struct, a `Vec` or an `S[N]` an array of another length refuses the whole
document. Each element is read as that field is in an object, so one of another shape is 0 and counts once. Where the
array belongs a nested field holding any other value is left 0, and a `Vec` skips such an element, as for a nested object.
There is no `T_from_json`, since `bayan_json_parse` has no pairs for an array. A struct without `array` still refuses its
fields by position. The option is a struct's: on an enum the build stops.

**A check of your own (6.7.23).** `#derive(Deserialize, validate = T_check)`, or the same option of `Serialize`, has the
readers call `fn T_check(p: *T): i64` on the struct they decoded. 0 accepts it; any other answer refuses the document, and
both readers return 0. A checked type has a third reader that gives the answer back, as serde's `try_from` does:
`T_try_from_json_str(text)` is `Ok(pointer)` or `Err(answer)`, a Result (it needs `lib/result.cyr`).

```cyrius
#derive(Deserialize, validate = Normal_check)
struct Normal { mu: f64; sigma: f64; }
fn Normal_check(p: *Normal): i64 { if (p.sigma > 0.0) { return 0; } return 7; }
# Normal_from_json_str("{\"mu\":1.0,\"sigma\":-2.0}")     -> 0
# Normal_try_from_json_str("{\"mu\":1.0,\"sigma\":-2.0}") -> Err(7)
```

The check runs once every field is read, wherever the type stands: a nested field, a `Vec<T>` element or a `T[N]` element it
refuses refuses the whole document, and the outer type's `try` reader answers the first refusal's code. A document refused
for another reason (no object, a duplicate key, a truncated text) is `Err(-1)`, so a check that answers -1 cannot be told from
one. A nested field the document lacks, or holds in another shape, is not decoded and so not checked: it is left 0 as
without the option, and the outer struct's check sees it. The check may change the struct; the reader returns what it left. An
[inline enum](#derive-serialize-on-an-inline-enum-6723) takes the option too; it is refused on a plain enum, beside `writer`, and when given twice; only a checked type has the third reader.

**serde_json's float text (6.7.23).** A derived writer prints an `f64` through `bayan_f64_to_json`, and an `f32` widened to an
`f64`. `#derive(Serialize, serde_floats)` has the type write its floats byte for byte as serde_json does:

```cyrius
#derive(Serialize, serde_floats)
struct Sample { big: f64; tenth: f32; }
# 2^63 and 0.1f, with the option: {"big":9.223372036854776e+18,"tenth":0.1}
# without it:                     {"big":9223372036854776000.0,"tenth":0.10000000149011612}
```

It covers the type's own `f64` and `f32` fields, its `Vec<f64>` and its arrays of either; a nested type writes its floats as
its own derive says. NaN and the infinities are `null` either way. The readers are the same. An
[inline enum](#derive-serialize-on-an-inline-enum-6723) takes it for its payloads; on a plain enum the build stops.

**A matrix (6.7.23).** A struct that holds a matrix flat, as a pointer to its elements row by row and two counts, writes the
document serde writes for a `Vec<Vec<f64>>` with `matrix = block(rows, cols)`:

```cyrius
#derive(Serialize, matrix = cov(rows, cols))
struct Normal2 { mean: f64; cov: *f64; rows; cols; }
# {"mean":0.5,"cov":[[1.0,0.0],[0.0,1.0]]}

#derive(Serialize, matrix = trans(n, n), matrix = emit(n, m))   # two, sharing a count
struct Model { n: i32; m: i32; trans: *f64; emit: *f64; }
```

The block's key holds the rows, and the counts have none of their own. Both decoders allocate the block, fill it and set the
counts; rows of unequal length, or a row that is no array, refuse the document. The block is a `*T`, T one of `i8`..`i64`,
`u8`..`u64`, `f64`, `f32`, `bool` or a struct derived above, or an untyped, `i64` or `u64` field holding the address, then of
`f64`. A count is an integer or untyped field; a document with more rows or columns than it holds is refused. Matrices that
share a count must agree on it. `[]` is no rows; a missing key, or a value that is no array, leaves the block and the counts 0,
and a 0 block is written `[]`, or as that many empty rows when its column count is 0 (`[[],[]]` reads as two rows of none and
is written back so). An element of another shape is 0, as in an array field. The option is Serialize's, repeats once a block,
and on an enum the build stops.

**The writer alone (6.7.23).** `#derive(Serialize, writer)` generates `T_to_json` and `T_to_json_a` and no reader, so a
library can define its own under the natural names:

```cyrius
private
#derive(Serialize, writer)
public struct Reading { id: i64; value: f64; }

# refuses a document the derived reader would fill with zeros
public fn Reading_from_json_str(text): i64 { return parse_reading(text); }
```

It writes a plain `#derive(Serialize)`'s bytes, on a struct and on an enum (`E_to_json`, `E_to_json_a`), and stacks with
`#derive(accessors)`. A reader the program calls and does not define is an undefined function. Plain `#derive(Serialize)`
still gives both directions; stacked with a line that says `writer` it is the writer alone, and `#derive(Deserialize)`
beside `writer` is refused, as the two contradict each other. A struct that derives a reader cannot hold a type that derives
the writer alone, as a field, in a `Vec` or in an array: the build stops and names the field (`#derive: field 's' of T has no
reader: S derives the writer alone`). The other way round builds.

## Derive Serialize on an enum (v6.5.31)

`#derive(Serialize)` and `#derive(Deserialize)` work on an **enum** as well as a struct, and
generate a name-string codec pair:

```
include "lib/result.cyr"        # required — the parse side returns Result

#derive(Serialize)
enum BlendMode { MULTIPLY = 0; SCREEN = 1; OVERLAY = 2; }

var sb = str_builder_new();
BlendMode_to_json(SCREEN, sb);          # sb now holds:  "SCREEN"

# ⚠ Bind BOTH halves — v6.6.0 made Result a register pair, and a single-var bind is a hard error.
var r_t, r_v = BlendMode_from_json_str("\"OVERLAY\"");
if (is_ok(r_t) == 1) { var v = result_unwrap(r_t, r_v); }   # v == OVERLAY
```

- **`E_to_json(v, sb)`** writes the quoted variant **name**. An unrecognised value writes
  `null` rather than a bogus name, so the surrounding document stays valid JSON.
- **`E_to_json_a(a, v, sb)`** (6.7.21) writes the same bytes, growing the builder through `a`, and
  returns -1 when that grow is refused (0 otherwise) where `E_to_json` ends the process. A fn of
  that name the program already had is the struct writer's case above: 3 parameters replace it (a
  warning), any other number stops the build.
- **`E_from_json_str(json)`** returns `Ok(value)` or `Err(-1)`, so it composes with `?`. It
  accepts a quoted JSON value (`"OVERLAY"`) or a bare name (`OVERLAY`), which lets the same fn
  read a config string as well as a value lifted out of a document. A NULL `json` is `Err(-1)`
  (6.7.19; through 6.7.18 it was dereferenced and faulted).
- **`_E_from_json_val(p, a)`** (6.7.21) is how a derived struct's decoders read a field or a
  `Vec<E>` element typed with the enum: at a JSON value's first byte `p`, a string naming a variant
  stores its value at `a` and answers 1; any other value stores 0 and answers 0 (a bare name is no
  JSON string). It compares the names itself, member by member as `E_from_json_str` does, and
  returns no Result, so a struct's decoders reading the enum make no `Ok` / `Err` call reachable.
  It is the decoders' helper, not API.

**The names a document uses (6.7.23).** Enum constants are global, so a library prefixes them, and the codec writes the
constant's name. `names` gives the ones the document uses, one a variant, in order:

```cyrius
#derive(Serialize, names = "Solid, Liquid, Gas")
enum UsPhase { US_PHASE_SOLID; US_PHASE_LIQUID; US_PHASE_GAS; }
# UsPhase_to_json(US_PHASE_SOLID, sb)     appends "Solid"
# UsPhase_from_json_str("\"Solid\"")      is Ok(US_PHASE_SOLID); "US_PHASE_SOLID" is Err(-1)
```

Every codec of the enum writes and reads exactly those names, in a struct's field and a `Vec` too, and no longer the
constants'. A name is the text between the commas without the blanks around it, so it may hold a blank or any UTF-8, and
no comma, backslash or control byte. The build stops at a wrong count (`2 names for 3 variants of E`), a name given twice,
an empty one, and `names` on a struct.

The generated code compares against the **enum constants**, never against baked-in numbers, so
renumbering a variant cannot desynchronise the codec. Values need not be contiguous. A variant may have any name: through
6.7.22 one called `v`, `sb`, `a` or `json`, as the codecs' own parameters are, was written and read as another. Only an enum
that has such a name itself, with such a variant, is refused: rename one.

⚠ **Why a name and not a number.** `{"fmt":"RGBA8"}` is self-describing; `{"fmt":3}` is
indistinguishable from any other integer field. A tagged object (`{"PixelFormat":"RGBA8"}`)
was rejected because in a struct the field key already names the type, so the tag only
restates it. This matches serde's representation for unit-variant enums.

⚠ `Result` here differs from the **struct** deserializer, which returns a raw pointer. That is
deliberate: an enum parse can genuinely fail on an unrecognised name, where a struct decode
yields a zeroed struct.

### Derive Serialize on an inline enum (6.7.23)

`#derive(Serialize)` or `#derive(Deserialize)` on an [`enum E: union`](#the-inline-form--enum-name-union-6723) writes and reads
serde's externally tagged form: a variant that carries a payload is an object of one key, `{"V":<payload>}`, and one that
carries nothing is its name, `"W"`.

```cyrius
include "lib/bayan.cyr"

#derive(Serialize)
struct NeoHookean { youngs_modulus: f64; poisson_ratio: f64; }

#derive(Serialize, names = "Fluid, NeoHookean")
enum ConstitutiveModel: union { CmFluid(); CmNeoHookean(NeoHookean); }

#derive(Serialize)
struct Body { id; model: ConstitutiveModel; layers: Vec<ConstitutiveModel>; }
# {"id":1,"model":{"NeoHookean":{"youngs_modulus":1000000.0,"poisson_ratio":0.3}},"layers":["Fluid"]}
```

- **The fns take and return a pointer, as a struct's do:** `E_to_json(p, sb)`, `E_to_json_a(a, p, sb)`, and
  `E_from_json_str(text)`, a newly allocated E or 0. There is no `E_from_json(pairs)`, since `bayan_json_parse` has no pairs
  for a string; a struct that holds an E has both of its decoders.
- **A payload is what a struct's field of its type is** in JSON: an integer, `f64`, `f32`, `bool`, `Str`, `cstring`, a `Vec`, a
  derived struct (in the array form too), a derived plain enum, another derived inline enum, a pointer (its number). One of
  another shape reads as that field would: `{"NeoHookean":5}` is a NeoHookean of zeros. A payload type with no codec (a
  struct or an enum no `#derive` above reads) stops the build.
- **Every other document is refused**, 0: a name that is no variant's, two keys or none, `"V"` for a variant that carries a
  payload, a value other than `null` for one that does not (`{"W":null}` is read as `"W"`), a comma with nothing to part, any
  other JSON value. Held by a struct, a `Vec<E>` or an `E[N]`, such a value refuses the whole document: a tag of 0 would
  read as the first variant. A key the document lacks leaves the field 0 whole, as any field's. A name is compared as
  written, as a key is.
- A decoded value is what the constructor builds: the payload's unused bytes are 0. A tag no variant has (`load64` of
  memory nobody set) is written `null`, which no reader takes back.
- **The options:** `names` gives the variants the names the document uses, `writer` leaves out the reader, `validate` runs a
  check on the decoded E and adds `E_try_from_json_str`, and `serde_floats` covers the payloads that are an `f64`, an `f32` or a
  `Vec<f64>`. `array` and `matrix` are a struct's, and `#derive(accessors)` too.

A boxed or `: stack` enum with a payload has no codec: the build stops and names `enum E: union`.

### `#derive(...)` applies to a struct or an enum — nothing else

Anything other declaration is a hard error:

```
#derive(Serialize)
fn helper(): i64 { return 0; }
# error: #derive(...) applies to a struct or an enum; the following declaration is neither
```

**A `#derive(..)` line the compiler does not know stops the build and names the word (6.7.23).** The derives are
`Serialize`, `Deserialize`, `accessors` and `Debug`, one to a line:

```
#derive(Sreialize)
struct P { x; }
# error:<source>:1:9: #derive: unknown word 'Sreialize' -- the derives are Serialize, Deserialize, accessors and Debug
```

`Serialize` takes six options: `writer` ([the writer alone](#derive-serialize-on-a-struct)), `array`
([a struct as a JSON array](#derive-serialize-on-a-struct)), `names = ".."`
([an enum's names in the document](#derive-serialize-on-an-enum-v6531)), `validate = T_check`
([a check of your own](#derive-serialize-on-a-struct)), `serde_floats`
([serde_json's float text](#derive-serialize-on-a-struct)) and `matrix = block(rows, cols)`
([a matrix](#derive-serialize-on-a-struct)). `Deserialize` takes `validate`, `Debug` takes `name = ".."`
([the type's name in its text](#derive-debug-6723)), and `accessors` takes none. Refused the same
way: an option a derive does not have (`#derive(Serialize, arry)`) or one given twice (`matrix` alone may repeat, once a
block), two derives in one line (`#derive(Serialize, accessors)`: write a line each), a line with no word or no `)`, and a
`#derive(..)` line inside a declaration that is itself derived. Blanks inside the parentheses are free, and text after the `)` and a blank is a
comment. What is a comment whole: `# derive(..)` with a space, `#derive` with no `(` right behind it, and a line whose `)`
is followed by anything but a blank (`#derive(Serialize)x note`). Through 6.7.22 every line but the three exact spellings
was a comment, so a misspelt derive generated nothing and the build was green until the codec was called.

⚠ Until v6.5.30 a derive on a non-struct was **silently accepted and generated nothing** — the
build was green and the missing codec surfaced as an undefined symbol at link time, if at all.
(Earlier still it generated a *misnamed* codec, because the parser skipped the width of
`"struct "` and read `enum Blend` as a name of `lend`.) Both symptoms had the same cause.

## Defer

```
# Defer runs at function exit, LIFO order
# Only runs if the defer statement was reached (v3.8.0)
fn example() {
    var fd = open("file");
    defer { close(fd); }
    if (error) { return -1; }   # defer runs — fd closed
    defer { free(buf); }        # only runs if we get here
    return 0;                    # both defers run
}
```

Where a `defer` may appear, and what its body may do (v6.6.7 — each rule below used to
compile clean and do something silent instead):

- **Only inside a function** — including a closure body or an `async fn`. At top level it is
  refused (`defer only allowed inside a function`), like `secret var` and `stack var`: there
  is no frame for its reached-flag and no epilogue to run the block. (It used to compile and
  SIGSEGV on x86/aarch64, or never run on cx.)
- **A defer body cannot leave its function.** It runs FROM the function's return path, so
  `return` (any form, a tail call `return g(x);` included), `?` and `ret2` inside it are
  refused (`return inside a defer body …`), and so is a
  `break`/`continue` that would jump out of it into the loop the `defer` sits in (`break
  cannot leave a defer body`). A loop or switch OPENED inside the defer body is fine.
- **What a defer body declares ends at its `}`**, as in any other block, so two bodies may use one name, and a name of the
  function is itself again after the block. (Through 6.8.0 it stayed: the second declaration was *duplicate variable*, and
  `defer { var p = 7; } return p;` returned the body's variable, which nothing had written yet.)
- **A defer inside a closure belongs to the closure** — it runs when the closure returns, not
  when the enclosing function does (the same for `secret var`, whose zeroise is a defer).
  (v6.6.7; before, a closure's defer was registered on the ENCLOSING function.)
- **A body that falls off its end** (no `return`) runs its defers too (v6.6.7; before, it looped).
  That includes a coroutine `async fn`, which falls off to completion with the value 0
  (6.6.10; before, it looped on its own resume dispatch and the completing force never returned).
- **In a coroutine `async fn`** (one that `await`s mid-body) a defer runs exactly once, when
  the body completes — not at each suspend. An `await` inside a defer body is refused there,
  because the suspend would abandon the walker mid-run.

What a defer guarantees on the way out (v6.6.7):

- **It runs on EVERY return path**, a tail-shaped `return f(x);` included — `return Ok(fd);`
  and `return Err(e);` are exactly that shape. Before 6.6.7 such a return was compiled to a
  jump straight into `f` and skipped every defer, and every `secret var` zeroise, in the
  function.
- **So a function with a `defer` or a `secret var` anywhere in its body never tail-calls.**
  `return f(x);` is an ordinary call there. For a deep SELF-recursion that matters: each level
  keeps its frame, so write the recursion as a loop, or move the `defer` into a small wrapper
  that calls a defer-free recursive helper. (A defer inside a nested closure literal counts
  for the enclosing function too — the scan is lexical.)
- **The return value survives the defer body, whatever its shape**: an `Ok`/`Err` payload, a
  `(a, b)` / `(a, b, c)` tuple, `ret2`, a two-word struct, an `f64`, an `f64v2`/`f64v4`. A
  defer body is ordinary code and may call anything (a `sys_write`, a 6-argument helper, float
  or vector math); before 6.6.7 only the first return register was kept, so such a call
  zeroed an `Ok` payload.
- **A function with a `defer`/`secret var` is never inlined** — not by `#inline` (which warns
  `#inline ignored: body has a defer/secret block`) and not by the implicit inlining of small
  generic and SIMD-parameter functions. Its defer runs at ITS return, once per call; before
  6.6.7 an inlined body's defer ran at the CALLER's return.
- **Nor is a function whose body holds a `?`** — `#inline` on one warns ``#inline ignored: body
  has a postfix `?` ``, and a small generic function stays a call. A `?` is an
  early return, and an inlined body's return lands at the end of the copy, where no frame drops
  what the expression had pushed: through 6.7.19 `return Ok(3 + f(x)?);` in a small generic
  function left the 3 behind on `f`'s `Err`, and the caller's next operand read it (6.7.20).

## Math Builtins

```
var angle = f64_atan(x);         # Arctangent (f64)
var n = f64_to(x);               # f64 → i64, truncating toward zero
var m = f64_neg(x);              # sign-bit flip: f64_neg(+0) is -0, NaN keeps its payload
# See lib/math.cyr for additional math functions
```

`f64_to` gives the same integer on every target (6.6.8): a NaN converts to 0, a value at
or above 2^63 (including +inf) to `0x7FFFFFFFFFFFFFFF`, and one below -2^63 (including
-inf) to `0x8000000000000000` — aarch64 FCVTZS's rule. x86 used to return
`0x8000000000000000` for all three.

The bits of a NaN are the target's. riscv64's are x86_64's (6.8.2): the left operand, quieted, when it is a
NaN, else the right one, quieted, and `0xFFF8000000000000` (an f32's `0xFFC00000`) for a NaN made from
numbers, as `0.0 / 0.0` is; aarch64 makes `0x7FF8000000000000` of that.

`f64_exp`, `f64_ln`, `f64_log2` and `f64_exp2` (6.6.8) promise the same things on every
target: a finite result within **1 ulp** of the correctly rounded value, and the IEEE-754 /
C special values — `ln`/`log2` of ±0 is -inf, of **any** negative number is NaN, of +inf is
+inf; `exp`/`exp2` overflow to +inf and underflow through the subnormals to +0; NaN in gives
NaN out (its sign and payload are not promised). `log2(2^k)` is exactly `k`. On aarch64 and riscv64 they
call `lib/math.cyr`'s `_f64_*_polyfill` fns (ln / log2 fdlibm and msun ports; exp / exp2 Arm's
table-driven design, glibc's since 2.28 — 6.7.21), so include `lib/math.cyr` there.

Neither path is **correctly rounded**. Measured against MPFR, x87 misrounds about 5 % of normal
`exp` results (0.03 % of `exp2`'s), and the exp / exp2 polyfills about 0.1 % of normal results
and 0.002 % of subnormal ones. A program that needs the correctly rounded value calls
`lib/ganita.cyr`'s `_cr` tier (`ganita_f64_exp_cr`, `ganita_f64_ln_cr`, `ganita_f64_log2_cr`, …;
there is no `exp2` one). (Before 6.7.21 the exp / exp2 polyfills were fdlibm's `e_exp.c`, which
rounded a subnormal result twice — `exp(-708.625718966676)` one subnormal ulp low — and
misrounded about 10 % of normal results, `exp(1.0)` included.)

What is NOT promised is the same **bits** on every target. x86 runs x87 instructions,
aarch64 and riscv64 run the polyfill; both are within 1 ulp, but they can land on different sides of a
rounding boundary. When a program needs identical output everywhere (a golden file, a seeded
simulation), call `_f64_exp_polyfill` / `_f64_ln_polyfill` / `_f64_log2_polyfill` /
`_f64_exp2_polyfill` directly: they use only f64 add/sub/mul/div and integer bit operations,
so they give the same bits on every target, and `tests/tcyr/crossos/f64_log_exp_polyfill.tcyr`
pins them — the same bits on every target, not across cyrius versions (6.7.21 changed the last
bit of about 10 % of normal and 0.9 % of subnormal `exp` / `exp2` results, all but ~0.15 % of
those to the correctly rounded value). Despite the `_` prefix these four are supported
entry points (listed in `docs/stdlib-reference.md`, *math.cyr*), as are the sin / cos / atan
ones since 6.6.9.
(Before 6.6.8 the aarch64 polyfills returned finite values for ln of 0, of +inf and of most
negatives — `ln(-1.5)` was +4.27e9 — wrapped `exp(1000)` to a negative number,
and were up to 2,300 ulp off; and on Windows the x87 `f64_exp` ran at 53-bit precision and
was up to 350 ulp off.)

`f64_sin`, `f64_cos` and `f64_atan` (6.6.9) make the same promise: within **1 ulp** of the
correctly rounded value for **every** finite argument, `DBL_MAX` included — not just small
ones. `sin(±0)` is ±0 and a tiny `x` comes back unchanged, `sin`/`cos` of ±inf or NaN is NaN,
`atan(±inf)` is ±π/2 and `atan(±1)` is exactly the double nearest ±π/4. On **every** target
`f64_sin` / `f64_cos` call `lib/math.cyr`'s `_f64_sin_polyfill` / `_f64_cos_polyfill` (fdlibm
ports), so **include `lib/math.cyr` wherever you use them, x86 included** — without it the
compile fails with a message naming the include. Because the builtin is the same code
everywhere, sin and cos give the same **bits** on every target (except a NaN's sign). `f64_atan`
is x87 `fpatan` on x86 and `_f64_atan_polyfill` on aarch64 and riscv64: both within 1 ulp, not always the
same bits; call `_f64_atan_polyfill` directly for identical output. (Before 6.6.9 x86 ran the
x87 `fsin`/`fcos`, which reduce with a 66-bit π — `sin(π)` was 1.6e11 ulp off and `sin(1e19)`
returned 1e19 — and the aarch64 polyfills were up to millions of ulp off near multiples of π/2,
returned `sin(π) = -0`, and gave +inf or NaN for huge arguments.) Huge arguments cost more:
above 2^20·π/2 the reduction multiplies by as many bits of 2/π as it needs, about 0.5 µs a call.

**The floating-point remainder is a `lib/math.cyr` fn, not `%` (6.7.21).** `f64_fmod(x, y)` is C's
`fmod` and Rust's f64 `%`: x − n·y with n = trunc(x / y) taken as an exact integer, so nothing rounds
— the result has x's sign and |r| < |y|. `f64_fmod(1.0, 0.1)` is 0.09999999999999995, where the inline
`1.0 - f64_trunc(1.0 / 0.1) * 0.1` is 0 (the quotient rounds to 10.0). x = ±inf or y = ±0 gives the
NaN `0xFFF8000000000000`, a NaN operand comes back quieted (x's if x is one, else y's), y = ±inf gives
x, and an exact multiple gives a zero with x's sign (`f64_fmod(-6.0, 3.0)` is -0). `f64_rem_euclid(x,
y)` is Rust's `rem_euclid`: `f64_fmod`, plus |y| when that is negative. That add rounds, so a tiny
negative x gives |y| itself (`f64_rem_euclid(-1e-20, 24.0)` is 24.0); compare with |y| when you need a
strict [0, |y|). `f32_fmod` / `f32_rem_euclid` are the binary32 forms (the invalid NaN is
`0xFFC00000`). All four give glibc's bits on every target: they use integer operations, one exact
`f64_from` and, for rem_euclid, one `f64_add`. **`%` on two f64 operands is still the integer
remainder of their bit patterns** (6.7.13's D12): with `a`, `b` f64 7.5 and 2.0, `a % b` is
`0x001E000000000000`, not 1.5.

**`f64_fma(a, b, c)` is a·b + c rounded once (6.7.23)** — C's `fma`, Rust's `mul_add`, in `lib/math.cyr`.
`a * b + c` rounds twice: with a = 1 + 2^-30, b = 1 − 2^-30 and c = −1 it is 0, where `f64_fma(a, b, c)` is −2^-60.
It takes and returns `f64`, is exact up to its one rounding for every input (a subnormal result, or a product past
`DBL_MAX` that c brings back, included), and gives the same bits on every target: `vfmadd231sd` on an x86_64 whose CPU
has FMA3 and whose OS saves the AVX state, `fmadd` on aarch64, `fmadd.d` on riscv64 (6.8.2), integer code on any other
x86_64 and on cx. A NaN result is always `0xFFF8000000000000`, whatever NaN went in. It is an ordinary library fn: the
name is not reserved, and each call costs a fn call. There is no f32 form.

**`f64_round` rounds a half to EVEN** — the IEEE default, what x86's `roundsd` (immediate 0) and
aarch64's `frintn` do, on every target (cx runs the host's): `f64_round(0.5)` is +0, `f64_round(2.5)` is
2.0, `f64_round(-2.5)` is -2.0. Rust's `round` and C's `round` round a half AWAY from zero: that is
`lib/math.cyr`'s `f64_round_ties_away` (0.5 → 1, -0.5 → -1, 2.5 → 3; 0.49999999999999994 → 0, where
`f64_floor(x + 0.5)` gives 1), and `f32_round_ties_away` at binary32 (6.7.21).

**Rust's f64 / f32 surface (6.7.21).** `lib/math.cyr` carries what a Rust port needs, so a port no longer
keeps a private copy: `f64_is_nan` / `f64_is_finite` / `f64_is_infinite` / `f64_is_normal`, `f64_copysign`,
`f64_sin_cos` (`var s, c = f64_sin_cos(x);` binds two `f64`s), `f64_total_cmp` (IEEE totalOrder, -1 / 0 / 1:
-NaN < -inf < -0 < +0 < +inf < +NaN — a deterministic sort key), `f64_fract_trunc` (Rust's `fract`, x −
trunc(x): `f64_fract_trunc(-2.75)` is -0.75, where `f64_fract` stays floor-based, 0.25), `f64_round_ties_away`,
`f64_from_u64` (`u as f64` — `f64_from` reads its word as a SIGNED i64, so `f64_from(2^63)` is -2^63),
`u64_add_sat` (the `+|` operator saturates SIGNED i64), and Rust's saturating `as` from a float,
`f64_to_{i8,i16,i32,i64,u8,u16,u32,u64}_sat`: a NaN → 0, truncated, clamped to the type's range (`f64_to` is
the i64 one; `f64_to_i32_sat(1e10)` is 2147483647, `f64_to_u16_sat(-3.5)` is 0). Each except `f64_sin_cos`,
`f64_from_u64` and `u64_add_sat` has an `f32_` form on binary32 bits (`f32_min`, `f32_max` and `f32_clamp`
too), and Rust's constants are typed globals, so they are float operands: `F64_MAX`, `F64_MIN_POSITIVE`,
`F64_EPSILON`, `F64_INFINITY`, `F64_NEG_INFINITY`, `F64_NAN` and the `F32_*` twins (`F64_EPSILON * 4.0` is
2^-50; the older `F64_PI`, `F64_E`, … are untyped bit words, as before). Every one except `f64_sin_cos` answers
what x86_64 rustc answers, bit for bit, on every target — `tests/gates/stdlib/f64_rust_surface_oracle.sh`
re-derives the crossos row's table from rustc and checks 10^6 random rows against it. `f64_sin_cos` gives
`f64_sin` / `f64_cos`'s polyfill bits, within 1 ulp of a libm's sin / cos (rustc's `sin_cos` calls the platform
libm). The one place Rust leaves the bits open, `min` / `max` of two NaNs, returns the second operand.

**A decimal or an integer becomes an f32 in ONE rounding (6.7.23).** `lib/math.cyr`'s `f32_parse(s)` /
`f32_parse_n(s, n)` / `f32_parse_ok(s, out)` read a decimal to the nearest binary32 (its pattern, as `f32_from`
gives it), and `f32_from_i64(n)` / `f32_from_u64(u)` are Rust's `n as f32`. Going through an f64 rounds twice, and
the two roundings differ wherever the f64 lands exactly halfway between two f32s: `f32_from(f64_parse(s))` reads
`1.0000000596046448` as 1.0 and `3.4028235677973366e38` as +inf, and `f32_from(f64_from(1152921573326323713))` is
one ulp low.

**binary16: `f16_from(x: f32)` and `f16_to(h): f32` (6.7.23).** `lib/math.cyr`'s half-precision pair, for a GPU's
image and vertex formats. `f16_from(1.5)` is the 16-bit pattern `0x3E00`: rounded to nearest, ties to even, subnormals
included, an infinity from 65520 up, a NaN kept one. `f16_to(0x3E00)` is the f32 1.5, exactly, typed, so `f16_to(h) * 2.0`
is f32 arithmetic. Every target gives the same bits. Store a pattern with `store16`.

**A float's exact text is `lib/float_text.cyr` (6.7.23).** `fmt_float_fixed(sb, x, n)` appends Rust's `{:.N}` and
`fmt_float_exp(sb, x, n)` its `{:.Ne}` to a string builder: the float's exact value rounded once, half to even, at any
precision (`0.1` at 20 decimals is `0.10000000000000000555`, `2.5` at 0 is `2`). `fmt_f32_fixed` / `fmt_f32_exp` take a
binary32 pattern; each has an `_a` form that answers -1 when the builder cannot grow and a `_buf` form with a stated
bound. `lib/fmt.cyr`'s `fmt_float` / `fmt_float_buf` are the short printer, with a layout of their own: at most 18
decimals are computed and zeros written past them, 0 decimals print `2.0`, a NaN keeps its sign (`-nan`), and from 1e20
the text is an exponent form (`1.0e+20`).

The same file has the SHORTEST text, the fewest digits that read back to the same float (the closest to its value among
them): `fmt_float_debug(sb, x)` is Rust's `{:?}` (`1.0`, `0.0001`, `1e16`, `5e-324`), `fmt_float_display(sb, x)` its
`{}` (`1`, never an exponent), and `fmt_float_serde(sb, x)` what serde_json writes (`1.0`, `1e+16`, `null` for a NaN or
an infinity). `fmt_f32_debug` / `_display` / `_serde` print a binary32 with its own digits: 0.1f32 is `0.1`, not
`0.10000000149011612`. Where two shortest candidates are exactly as close, Rust takes the upper digit and serde_json the
even one, so `{:?}` of 2^-25 ends `...313e-8` and its JSON `...312e-8`. `fmt_float_digits_buf(x, buf, tie_even, &exp)`
gives the digits and their exponent for a layout of your own. The `_a` and `_buf` forms are as above.

## SIMD Vectors

Cyrius exposes fixed-width SIMD vectors as first-class types for math /
tensor hot paths. Lanes are stored as **reinterpreted bit patterns**: pass
each lane as its integer bit pattern (`f64_from` for `f64` lanes,
`f32_from` for `f32` lanes, plain integers for the integer vectors) and
read results back with `f64_to` / `f32_to`. The compiler emits packed
machine instructions directly; `lib/simd.cyr` provides typed wrappers over
the raw builtins.

### Vector types

| Type     | Width   | Lanes        | Register | Since   |
|----------|---------|--------------|----------|---------|
| `f64v2`  | 128-bit | 2 × `f64`    | XMM      | v5.10.x |
| `f64v4`  | 256-bit | 4 × `f64`    | XMM pair | v5.10.x |
| `f32v4`  | 128-bit | 4 × `f32`    | XMM      | v6.4.4  |
| `f32v8`  | 256-bit | 8 × `f32`    | YMM      | v6.4.8  |
| `i8v16`  | 128-bit | 16 × `i8`    | XMM      | v6.4.6  |
| `i16v8`  | 128-bit | 8 × `i16`    | XMM      | v6.4.6  |
| `i32v4`  | 128-bit | 4 × `i32`    | XMM      | v6.4.6  |
| `i64v2`  | 128-bit | 2 × `i64`    | XMM      | v6.4.6  |

The integer vectors are signed by default; the unsigned variants
(`u8v16`, `u16v8`, `u32v4`, `u64v2`) share the same lane layout and select
unsigned packed ops where the width distinguishes them.

**A vector type's name is not reserved (6.7.14).** A program may declare its own struct or union named
like any vector type above — `struct f32v4 { a; b; c; }` — and then that name is the program's struct
everywhere: a local, a by-value parameter (`fn g(v: f32v4)` takes the struct, passed as any struct of its
size), a return type, a field, a pointer target, `sizeof`, as a program's own `struct slice` is; the
`lib/simd.cyr` functions of that name see the struct too. Each name is decided alone: the vector names no
struct takes stay vectors. The user's decision D41 (A), 2026-10-16: through 6.7.13 the parameter alone
still took the vector (`v.a` was refused "SIMD vector has no named fields"), and `struct f32v8` as a
parameter, which compiled through 6.7.12, was refused in 6.7.13.

A vector-typed **global** (`var g: f64v2 = 0;`) owns its 16 / 32 bytes and is used
through its address — `&g` with the pointer forms (`f64v2_add(&g, &h)` routes to
`f64v2_add_ptr`). A value-form read or write of it (`g = f(..)`, `var v: f64v2 = g;`,
`g = v;`) or an initializer other than `0` is refused by name: a value-form vector is a
local. (Before 6.6.17 it was one 8-byte slot, and each of those moved one word of it.)
A call declared to return a vector — by name, `g<T>(..)`, a method, `callptr(&f, ..)` / `fncallN(&f, ..)`, inside
parentheses too — into any other top-level declaration is refused (6.7.15, the user's decisions D26 and D27,
2026-10-18: A): an untyped `var w = mkv(41, 7);` / `var v = s.mv();` by name, *'mkv' returns a vector by value, and a
vector result needs storage in a fn's frame - call it inside a fn* (as such a call into a `*V` parameter is there), and
`var x: i64 = mkv(41, 7);` (any annotation that is not the vector, a call or method starting the initialiser too) with
*vector return type does not match the declared type*, as the line is in a fn. Through 6.7.14 each held one word, in
the declaration zone and after the first statement: 0 on x86_64 / aarch64, 154 on cx, 195 on Windows, and the result's
word under `: i64`. And (6.7.16) an ASSIGNMENT at top level of any such call to a global that is no vector — `G =
mkv(41, 7);`, `G = s.mv();`, wrapped, `fncall2(&mkv, ..)`, as the program's first statement or in a top-level for step —
is refused *vector return type does not match the assigned variable*, as it is in a fn (through 6.7.15 it compiled with
no diagnostic and stored one word: 0 on x86_64 / aarch64, 41 on cx / Windows). Make the call in a fn: store its lanes
through `&g`, or read them into a scalar there.

**A `*V` parameter is a pointer (6.7.11).** `fn rd(p: *f64v2)` takes one integer word, as
`p: *Pt` does — `p + 1` steps one whole vector (16 / 32 bytes), as a `*f64v2` local's does — and
is passed `&b`, a `*f64v2`, or a vector **local** `b` itself, whose address is passed, as a struct
passed to a `*T` parameter is (6.6.20; the user's decision, 2026-10-13). A vector local of another
type is refused by name — `cannot pass 'f' to a parameter of a different vector type in a call to
'rd'` — as a struct of another type is (6.7.3), the same-size ones too (`i64v2` into `*i32v4`). ⚠
Before 6.7.11 the `*` was dropped and the parameter was a value-form vector: `rd(&b)` was refused
(`value-form SIMD arg must be a local IDENT`), and `rd(b)` compiled and faulted (the body
dereferenced lane 0's bits). A fn with a `*V` parameter that C calls, or that is called through
`fncallN`, now takes it in an integer register (the C ABI's pointer), where it took vector
registers (SysV / aarch64 / cx) or a by-pointer copy (Win64). **A struct value passed to a `*V` parameter is refused by
name (6.7.13; the user's decision D33, 2026-10-15: A)** — a local, a call or method result, `*ps`, a global, a
closure's captured copy, and (6.7.14, D34 A) a struct-typed field `rd(w.s)` — of a local, a `*W`, a global or a
capture, in a method's or a generic's or an operator fn's `*V` parameter, at top level — parenthesised or not: `cannot
pass 's' to a parameter that is a pointer to a vector type in a call to 'rd'`, the mirror of a struct of another type
into `*S` and a vector of another type into `*V`. `rd(&s)`, `rd(&w)` and a typed `*Pt` pointer still convert freely.
⚠ Through 6.7.12 the struct's address was passed and its bytes read as the vector, silently (a field's through
6.7.13).

**A vector value that is not a named local passes an address too (6.7.12; the user's decision
D27, 2026-10-15: B).** A call declared to return the vector — `rd(mkv(42, 7))`, `rd((mkv(..)))`,
`rd(fncall2(&mkv, ..))`, `rd(callptr(&mkv, ..))`, and (6.7.13) an explicit instance
`rd(mkg<i64>(42, 7))` and a method `rd(s.mv(42, 7))` — is received into a frame temporary whose
address is passed (on Win64 the temporary is the call's hidden result pointer, a method's before
`self`), as a struct call result into `*T` is (6.6.20; through 6.7.12 the method and the explicit
instance passed lane 0 as the address); a dereference `rd(*pv)` of a `*V` — a local, a parameter, a capture,
a field, a global, a `: *V` call, `pv + n`, and (6.7.13) `*ppv` of a `**V` — passes `pv` itself, as `take(*p)`
passes a struct's pointer (6.7.10). **A dereference of an address-of a vector is that vector (6.7.13):**
`rd(*&b)` and `rd(*(&b))` — `b` a vector local, a parameter, a closure's capture or a vector global — pass `&b`, as
`rd(b)` does, and `var v: f64v2 = *&w;` copies `w` (*A dereference of a `*V` is the vector*); `&b` itself is still the byte pointer (`&b + 8` is lane
1). ⚠ Through 6.7.12 `rd(*&b)` and `rd(**ppb)` passed lane 0 as the address (139 on x86_64 and aarch64, a cx guest
fault, exit 5 on Windows). A call result or a `*` of another vector type is refused with the words above. At
top level there is no frame: `'mkv' returns a vector by value, and a vector result needs storage in
a fn's frame - call it inside a fn`. `*f32v8` is a `*V` like the others (`r8(e)` passes `&e`; a
value-form `v: f32v8` parameter: below). A vector **local** passed to a pointer of
another kind — `p: *Pt`, `p: *i64`, `p: *u8`, `p: **T` — is refused by name: `cannot pass 'b' to a
parameter that is not a pointer to its vector type in a call to 'rp' - pass &b for its address`
(as a struct of another type is; a `**T` or a `*fn(..)` without the address, 6.7.23). ⚠ Through 6.7.11 each of these passed lane 0's bits as the
address (139 on x86_64 and aarch64, a cx guest fault, an access violation on Win64; x86_64 refused
the `*V` call result and dereference through 6.7.10 by the value-form path's text) — except on
Win64, where `rp(b)` into `p: *Pt` happened to pass `&b` and ran; it now stops compiling there too
(pass `&b`). **Every vector value follows the local (6.7.13; the user's decision D31, 2026-10-15:
A):** a call result (`rp(mkv(42, 7))`, `ri(s.mv(..))`, `ri(callptr(&mkv, ..))`) and a `*V`
dereference (`rp(*pb)`, `ri(*pb)`) into a pointer of another kind are refused with the same words,
naming the callee or `*pb` (`cannot pass '*pb' to a parameter that is not a pointer to its vector
type in a call to 'ri'`) — every dereference whose operand is a `*V`, however written: `**ppb`,
`*gp(pb)`, `*h.pv`, `*GPV`, `*(pb + 0)`, `*&b`, wrapped, in a closure, at top level (each named as the source
spells it, `'**ppb'`, `'*gp(pb)'` — 6.7.15; through 6.7.14 by its operand's last name, `'*ppb'`, `'*pb'`, as a
`*S` dereference of another struct into `*T` was, `'pq'` for `rp(*gq(pq))` (6.7.16: every struct one too); ⚠ through 6.7.13 every spelling but
`* NAME` of a local into `*i64`, `*u8`,
`**T` or a by-value struct of 8 B or less compiled and passed lane 0 as the address — 139 on x86_64 and
aarch64, a cx guest fault, exit 5 on Windows); and a vector local, call result or `*pb` passed to a **by-value struct**
parameter (`fn bv(p: Pt)`, at any size) is refused as `cannot pass 'b' to a by-value
struct parameter in a call to 'bv' - a vector is not a struct`. ⚠ Through 6.7.12 each of these
compiled and passed lane 0's bits as the address or the struct (139 on x86_64 and aarch64, a cx
guest fault, exit 5 on Win64) — and on Win64 `bv(b)` passed `&b` by accident and ran (42); it now
stops compiling there too. **A closure's captured vector follows the local too (6.7.13; the user's decision D32,
2026-10-15: A):** inside `|k| ..` a captured `b` passed to `p: *f64v2` passes the address of the closure's captured
copy (a write through `p` reaches that copy, not the enclosing local), a captured vector of another type is refused
with A2's words, and `|k| ri(b)` / `|k| rp(b)` / a by-value struct are refused with the words above. ⚠ Through 6.7.12
every captured vector argument passed the capture's address unchecked: `|k| ri(b)` and `|k| rp(b)` ran (42) where the
same calls on the local were refused.

**A value-form `v: f32v8` parameter is its 32 bytes (6.7.13), as `v: f64v4` is:** two XMM registers
(SysV), two V registers (aarch64), four f registers (riscv64), four cx slots, a
32-byte copy-in through a pointer on Win64. It takes an f32v8 local; any other vector — an f64v4 too, the same size — is refused by name,
`value-form SIMD arg type mismatch (callee expects f32v8)`, and an f32v8 local into `v: f64v4`
likewise (`.. expects f64v4`), on Win64 as well, which checked no value-form vector argument before
(an f64v2 local into `v: f64v4` compiled there and read past it). ⚠ Through 6.7.12 `v: f32v8` was one
integer word and the caller passed lane 0's bits — `load32(&v + 8)` read 0 on every target. A fn
with a `v: f32v8` parameter that C calls, or that is called through `fncallN`, now takes it as an
f64v4 parameter is taken, and an `async fn` refuses it, as it refuses every value-form vector
parameter.

**A vector call result into a value-form parameter is passed (6.7.13; the user's decision D30,
2026-10-15: A).** A value-form parameter (`x: f64v2`, `lib/simd.cyr`'s `f64v2_add(a, b)`) takes a
vector local of its type, or a call declared to return such a vector — by name, an explicit
instance, `fncallN(&f, ..)` / `callptr(&f, ..)`, a method: `lanes(mkv(4, 2))`, `f64v2_add(a, mkv(3,
4))`, `lanes(s.mv())`, in a method's parameter and through an `#inline` fn too, and inside
parentheses wrapping the whole argument (6.7.14: `lanes((w))`, `lanes((mkv(4, 2)))` were refused
on x86_64 / aarch64 / cx, `got `(...)``, and passed on Win64). A closure's captured vector is
passed as the local is (6.7.14; the user's decision D31, 2026-10-16: A): `|k| lanes(b)` copies the
capture (Win64: its address, which the callee copies in) — through 6.7.13 it was refused on every
target (`got `b``); a capture of another class is refused with the local's words. A dereference of
a pointer to a vector copies that vector through the pointer (6.7.14; D32, 2026-10-16: A), as
`var v: f64v2 = *p;` does: `lanes(*pb)`, `lanes((*pb))`, `lanes(**ppb)`, `lanes(*gp(pb))`,
`lanes(*&b)` (Win64 passes the pointer itself, the address its callee copies from) — through 6.7.13
refused on x86_64 / aarch64 / cx and a page fault on Win64 (lane 0 taken as the address); a `*q` of
another class is refused with the local's words, of no vector (`*pi`, an untyped `*p`) by name. SysV / AAPCS64 /
cx receive the call into a frame temporary the vector registers are loaded from after the integer
arguments; Win64 passes the temporary's address (the call's hidden result pointer). A call of a
vector the local rule refuses (an f64v4 into `x: f64v2`) is refused with the words above (`cannot
pass 'mk4' to a parameter of a different vector type ..`); at top level there is no frame (`'mkv'
returns a vector by value ..`). Any other source that is no local — `lanes(5)`, `lanes(load64(p))`,
a global — is refused once, by name: `a value-form vector argument to 'lanes' is a local of its type,
a call declared to return it (..) or a dereference of a pointer to its type (`*p`) - got `5``; and on Win64 a word local (`var x = 5; lanes(x)`) is
refused as on the other targets (`value-form SIMD arg must be a 16-byte vector`), a pointer word
holding a vector's address too (`var pv: *f64v2 = &w; lanes(pv)`, `var p = &w; lanes(p)`) — pass
the vector local, `lanes(w)`. `lanes(&w)` is refused on every target (6.7.14; D33, 2026-10-16: A —
through 6.7.13 Win64 compiled it, the by-address ABI copying the vector `&w` named): `&` converts
into a pointer parameter, not into a value. `f64v2_add(&a, &b)` still goes to the pointer form
`f64v2_add_ptr` on every target, a declaration's initialiser, an assignment and a `return` too. Win64 takes exactly these sources (6.7.14): a vector local of another
type into a 16-byte parameter (an f64v4 or an f32v8 into `x: f64v2`, an f64v2 into `x: f32v4`) and a
struct local are refused with the class words above (`.. must be a 16-byte vector`, `.. type mismatch
(callee expects f32v4)`), a struct call result, `*ps` and an expression led by a name (`lanes(q +
1)`) with the `got ..` words — through 6.7.13 they compiled there and the callee read whatever bytes
the address held (or the expression's value as the address). ⚠ Through 6.7.12 a call result was refused on x86_64 / aarch64 / cx
with `value-form SIMD arg: IDENT not found as a local` and a cascaded second error (`expected ';',
got number 4`), and on Win64 it compiled to a page fault (lane 0 taken as the vector's address) — as
did the word local there; the pointer word ran there (Win64 passes the parameter by address, so the
callee copied the vector it pointed at).

### Packed-op builtins

The raw builtins take **pointer arguments** (a destination and the operand
addresses) plus a lane count `n`; the integer ops also take a compile-time
lane byte-width literal `w` (1/2/4/8):

```
# 128-bit f32 (x86 SSE) — v6.4.4/v6.4.5
f32v_add(&dst, &a, &b, n);        # packed addps  (also f32v_sub / f32v_mul)
f32v_fmadd(&dst, &a, &b, &c, n);  # a*b + c, two roundings (mulps + addps)
var s = f32v_dot(&a, &b, n);      # horizontal dot → f32 bit pattern

# Integer 128-bit — v6.4.6/v6.4.7
iv_add(&dst, &a, &b, n, w);       # packed add   (also iv_sub / iv_mul)
iv_and(&dst, &a, &b, n, w);       # bitwise and  (also iv_or / iv_xor) — 6.7.22
iv_shr(&dst, &a, k, n, w);        # each lane >> k, logical (also iv_shl, << k) — 6.7.22
iv_tbl8(&dst, &table, &idx, n);   # dst[i] = table[idx[i] & 15], a 16-byte table — 6.7.22
var acc = iv_dp8(&a, &b, n);      # u8·i8 → i32 widening dot (exact on every target)

# 256-bit f32 (x86 AVX2) — v6.4.8/v6.4.9
f32v8_add(&dst, &a, &b, n);       # packed vaddps ymm (also f32v8_sub / f32v8_mul)
f32v8_fma(&dst, &a, &b, &c, n);   # vfmadd231ps ymm (single-rounding FMA)
var s8 = f32v8_dot(&a, &b, n);    # 8-lane vextractf128 reduce → f32 bit pattern
```

`iv_mul` supports the `i16` / `i32` / `i64` widths (`w` 2 / 4 / 8; there is no
8-bit vector multiply, so `w = 1` is refused). `n` is **exact** on every target
(6.7.19): the packed loop runs over the whole registers and a scalar tail over
the rest, so exactly `n` elements are read and written and a dot sums exactly
`n` products — `dst` needs room for `n` elements, no more. A literal `n` that
is a multiple of the lanes (`f32v_add(.., 8)`) emits no tail. Until 6.7.19 x86
and aarch64 rounded `n` up to the lane count: `f64v_add(dst, a, b, 1)` wrote two
elements, `f64v256_add(.., 5)` eight, and `f64v_dot(a, b, 3)` summed a fourth
product (cx was always exact).

**Bitwise ops, shifts and the byte lookup (6.7.22).** Six names, reserved as
every `iv_*` name is: `iv_and`, `iv_or`, `iv_xor`, `iv_shr`, `iv_shl`,
`iv_tbl8`. Each is a statement that writes exactly `n` elements, on every
target, and `dst` may be one of its sources.

- `iv_and` / `iv_or` / `iv_xor` take all four widths. The width changes no bit
  of the result; it says what `n` counts.
- `iv_shr` / `iv_shl` shift every lane by the one count `k`, at all four
  widths, 1-byte lanes included: no bit crosses into the next lane. `iv_shr` is
  the **logical** shift, zeros coming in, whether the lanes are read as signed or
  not — as scalar `>>` is; there is no arithmetic vector shift. `k` is any
  integer expression. **Written as a number it must be a lane's**, 0 to `8 * w - 1`:
  `iv_shr(&d, &a, 8, 16, 1)` and a written `-1` are refused, *iv shift count must be
  0..7 for width 1*. **Computed, it wraps at the lane width** (`k & (8 * w - 1)`),
  as scalar `<<` and `>>` wrap at 64: a run-time 9 shifts a 1-byte lane by 1. A
  const or an expression is computed, not written.
- `iv_tbl8` looks each byte of `idx` up in the 16 bytes at `table`, through its low
  four bits: an index of 16 reads entry 0, 255 entry 15. The table is read once,
  whole, before the first byte of `dst` is written, so `dst` may be the table
  itself — and it is read even when `n` is 0.

Unpacking 2-bit fields, sixteen bytes at a time (`B` holds the codes, field `j` of
byte `i` in bits `2j` and `2j + 1`):

```
iv_shr(&p, &B, 2 * j, 16, 1);       # field j down to bit 0 of its byte
iv_and(&p, &p, &three, 16, 1);      # three: sixteen 0x03 bytes
```

`iv_tbl8` needs SSSE3 on x86 (`pshufb`), as `iv_dp8` does; the others are SSE2.

`iv_dp8` is exact on every target: each u8 × i8 product is widened before it
is summed. Until 6.7.19 x86 added each adjacent pair of products in a
SATURATING i16 (`pmaddubsw`), so a pair sum past ±32767 clamped: sixteen
255 × 127 pairs gave 262136 on x86 and 518160 on aarch64 and cx. The sum is an
i32 on every target, wrapping past ±2^31 (until 6.7.19 cx returned the whole i64
sum). On x86 the widening needs SSE4.1 (`pmovzxbw` / `pmovsxbw`, as `iv_mul`'s
32-bit lanes need `pmulld`); the saturating kernel needed only SSSE3. `n` is exact everywhere, but the float values are not identical on every
target.
`f64v_fmadd` / `f64v_dot` / `f64v_axpy` round once (`fmla`) on aarch64
and twice on x86, riscv64 and cx, while `f32v8_fma` rounds once on x86 and riscv64 and twice on
aarch64 and cx (for one scalar, `lib/math.cyr`'s `f64_fma` rounds once on every target); and a
float dot sums in its target's order (lane accumulators on x86, aarch64 and riscv64, one
running sum on cx), so its last bits can differ. riscv64 goes lane by lane and does what x86_64
does (6.8.2): every builtin leaves the same bits on the two, a NaN's included, where `dst` is one
of the sources or lies clear of them. (A `dst` that overlaps a source by part has no promised
answer on any target: how many lanes are read before the first store is the target's. The
`lib/simd.cyr` wrappers that ask for AVX2 or FMA take their other path there, as on an x86 without them.)

> The bare `f32v8_*` builtins emit **unconditional AVX2** (they `#UD` on a
> pre-AVX2 CPU). Call them only when `simd_has_avx2()` is true, or use the
> `lib/simd.cyr` wrappers below, which run on any x86: their add / sub / mul
> take the 2×SSE path with no per-call dispatch (since v6.5.62 — at a fixed
> lane count the dispatch call cost more than the ymm kernel saved), and
> their fma / dot pick the AVX2 path when the CPU has it.

### `lib/simd.cyr` typed wrappers

Each op has a **value form** and a **pointer form** with the same base
name; the parser's overload dispatch routes `&IDENT` call sites to the
`_ptr` sibling automatically:

```
include "lib/simd.cyr"

# Value form — pass the vectors themselves (all targets)
# ⚠ `f32_from` takes an f64 BIT PATTERN, not an integer — `f32_from(1)` reads integer 1 as f64
# bits, a denormal ~5e-324, and narrows to f32 ZERO. Use real float literals.
var a: f32v4 = f32v4_make(f32_from(1.0), f32_from(2.0), f32_from(3.0), f32_from(4.0));
var b: f32v4 = f32v4_splat(f32_from(10.0));
var r: f32v4 = f32v4_add(a, b);          # {11, 12, 13, 14}
var l0 = f32v4_lane0(r);                 # → f32 bit pattern of lane 0

# Pointer form — pass addresses; `&IDENT` auto-routes to f32v4_add_ptr
var r2: f32v4 = f32v4_add(&a, &b);

# 256-bit wrappers run on any x86 (add / sub / mul: 2×SSE; fma / dot: AVX2 when present)
var x: f32v8 = f32v8_make(f32_from(1.0), f32_from(2.0), f32_from(3.0), f32_from(4.0),
                          f32_from(5.0), f32_from(6.0), f32_from(7.0), f32_from(8.0));
var y: f32v8 = f32v8_splat(f32_from(2.0));
var z: f32v8 = f32v8_add_ptr(&x, &y);    # 2×SSE addps, no per-call dispatch

# Integer vectors
var p: i32v4 = i32v4_make(1, 2, 3, 4);
var q: i32v4 = i32v4_splat(10);
var s: i32v4 = i32v4_add(p, q);          # {11, 12, 13, 14}
var t: i32v4 = i32v4_shl(p, 4);          # {16, 32, 48, 64}
var u: i32v4 = i32v4_and(&p, &q);        # {0, 2, 2, 0} — the pointer form, i32v4_and_ptr
```

The bitwise and shift wrappers (6.7.22) are `_and`, `_or`, `_xor`, `_shr` and `_shl`
on all eight 128-bit integer types, the unsigned ones included (`u8v16_shr(v, k)`,
`u64v2_xor(a, b)`), and `i8v16_tbl(table, idx)` / `u8v16_tbl(table, idx)` are the byte
lookup. A wrapper's shift count is a parameter, so it is a computed count: it wraps at
the lane width, and `i8v16_shr(v, 9)` shifts by 1. `_shr` is logical on the signed
types too.

Constructors (`*_make`, `*_splat`), lane extractors (`*_lane0` … per lane),
and the arithmetic wrappers exist for every signed and float vector type; the
unsigned types have the bitwise, shift and lookup ones. Value-form
wrappers are gated on `CYRIUS_HAS_VAL_SIMD_PARAMS`, which every compiler
fork predefines — the Win64 PE one included (value-form SIMD parameters
and returns since v6.4.31) — and the overload dispatch routes
`f32v4_add(&a, &b)` to the pointer form on every target.

**What a value-form vector costs on x86 (6.7.23), aarch64 and riscv64 (6.8.2).** Three things compile to the
instructions they name, inside a fn, whoever wrote the code: the compiler looks at its shape, not at a library name.

- *An operation on locals.* `f64v_add(&r, &a, &b, 4)`, with `r`, `a` and `b` vector locals of exactly the lanes written
  (2 or 4 for `f64v_*`, 4 or 8 for `f32v_*`; add, sub, mul, and div for `f64v_*`), is one packed operation for each 16
  bytes: no address and no loop. The destination may be an operand too. riscv64, whose base has no packed operation,
  has one for each lane, and still no address and no loop.
- *A lane read.* `load64(&v + 8)`, or a `load8` / `load16` / `load32`, of a vector local at a written offset inside it is
  one load. A lane reader that is inlined (`f64v4_lane1(v)`) makes no copy of `v` on x86 and aarch64; on riscv64 the
  copy is still made, as of every vector local passed to an inlined fn, and the lane is read from the caller's own one.
- *A vector built and returned.* A body that declares a vector, stores each of its lanes once, in order, with
  `store64` or `store32`, and returns it is built in registers:

```
#inline
fn point(x, y, z): f64v4 {
    var v: f64v4;
    store64(&v, x);
    store64(&v + 8, y);
    store64(&v + 16, z);
    store64(&v + 24, 0);
    return v;
}
```

  A lane's value may be any expression that does not name the vector; the values are worked out in the order they are
  written. A written `0` takes no code, and the same parameter in every lane is a broadcast. A lane left out, stored
  out of order or stored twice, or anything else between the declaration and the `return`, is the plain stores it was:
  the same value, for more instructions. `*_make` and `*_splat` are such bodies, inlined where they are called (but not on
  Win64, where a call that returns a vector is never inlined, and not `f32v8_make` / `f32v8_splat`). `i16v8_splat` and
  `i8v16_splat` are not: each is a loop over its lanes, and a call.

Every other target computes the same values by the ordinary loads, stores and loops. Through 6.7.22 x86 did too, for
four `f64` lanes and for every constructor: a loop over particle pairs on `f64v4` ran 292 instructions a pair, and 159 now.
aarch64 did through 6.8.1 for every operation and lane read: `f32v4_mul` in a fn of its own was 43 instructions with a
loop in it, and is 14 now, one `fmul v0.4s` among them. There a statement also finds in its register what the one before
it made: `a = f64v2_mul(a, h);` twice loads `a` once, and the 4 x 4 `f32v4` column product runs 2.5 times fewer
instructions than the scalar one, where it ran more.

A 16-byte vector local or parameter, or each half of a 32-byte one, is held in a register from its first write to its
last read (xmm6-xmm15 on x86, v16-v31 on aarch64 since 6.8.2) when every use of it is an operation, a copy into a
parameter or a return. It stays in the frame when its address is taken, a lane of it is read, it is copied word by word
(`var b: f32v4 = a;`), or a call comes between the two; on aarch64 also when it lies more than 256 bytes into the frame.

### Runtime capability gating (x86)

AVX2 and FMA are **not** the x86-64 baseline, so the 256-bit path is
guarded by a cached CPUID probe:

```
if (simd_has_avx2() == 1) { /* YMM path available */ }
if (simd_has_fma()  == 1) { /* vfmadd231ps available */ }
```

`simd_has_avx2()` is 1 when the CPU implements AVX2 — `CPUID.7.0:EBX` bit 5,
trusted only when leaf 7 exists (`CPUID.0:EAX >= 7`) — **and** the OS saves
the ymm state: `CPUID.1:ECX` OSXSAVE (bit 27) and AVX (bit 28), and `XCR0`
bits 2:1 both set (`xgetbv`, run only once OSXSAVE reads 1). `simd_has_fma()`
is 1 on the same OS check and `CPUID.1:ECX` bit 12 (FMA3, a *different* bit).
Without the OS state every VEX instruction faults. So `simd_has_avx2()` answers
0 when the maximum basic leaf (`CPUID.0:EAX`) is below 7 or the OS has not
enabled the ymm state (`noxsave`, a hypervisor that masks XSAVE), and
`simd_has_fma()` answers 0 when the maximum basic leaf is 0 or the OS ymm state
is off: FMA3 is a leaf-1 bit, so a leaf capped at 1-6 leaves it standing
(`qemu-x86_64 -cpu Haswell,level=4` gives `simd_has_avx2()` 0 and
`simd_has_fma()` 1). Each is also 0 where the CPU lacks its bit, and both are 0
off x86. Until 6.7.19 they read the CPU bit alone: under `noxsave` or a masked
XSAVE both said 1, and under a leaf capped below 7 `simd_has_avx2()` read a bit
of the highest basic leaf instead, so the ymm kernel died with SIGILL there.
The fma / dot wrappers read these, cached, and fall back to the 128-bit SSE
ops (2 × 128-bit iterations) when a feature is absent, so consumer code stays
correct on any x86 CPU:
`f32v8_fma_ptr` (the FMA bit) and `f32v8_dot_ptr` (the AVX2 bit), and
`f64v4_fmadd` / `f64v4_fmadd_ptr` and `f64v4_dot` / `f64v4_dot_ptr` (the AVX2
bit). The f32v8 pair dispatches only under its `_ptr` name: `f32v8_fma` and
`f32v8_dot` are the bare builtins above — unconditional AVX2, with the lane
count as an argument — and the `&IDENT` routing does not reach the wrapper
from them. The add / sub / mul / div wrappers take the 128-bit path
unconditionally (v6.5.60 / v6.5.62). Where
ymm genuinely pays — a batch loop over many lanes — call the `f64v256_*` /
`f32v8_*` builtins directly behind `simd_has_avx2()`.
`cycc` itself never calls the AVX2 ops, so the compiler stays pure SSE2 and
self-hosts everywhere.

### Portability

Packed SIMD is **Phase 5 complete on all four backends** as of v6.4.32. The
`f32v4` / `f32v8` / `f64v2` / `f64v4` and integer-vector packed ops (plus
`iv_dp8`) run natively on every target:

- **x86** — SSE + AVX2, CPUID runtime dispatch (v6.4.4–.9).
- **aarch64 NEON** — the `EMIT_F32V_LOOP` / `EMIT_F32V_FMADD` / `EMIT_F32V_DOT`
  and `EMIT_IVEC_BINOP` / `EMIT_IVEC_DP8` / `EMIT_IVEC_SHIFT` / `EMIT_IVEC_TBL8` emitters in
  `src/backend/aarch64/emit.cyr` (v6.4.28–.30). The f32 kernels use `fmul`+`fadd`
  (not `fmla`), rounding as the x86 SSE path does; the f64v fmadd / dot / axpy
  kernels use `fmla` (one rounding, x86 rounds twice) — see *Packed-op
  builtins*.
- **Windows PE** — value-form SIMD params *and* returns (by-pointer copy-in +
  retptr) (v6.4.31).
- **cx bytecode** — every flat-array verb lowers to a per-lane scalar loop
  (`_CX_VLOOP_BIN`, cxvm opcodes through `0x68`) (v6.4.32).
- **riscv64** — a loop over single lanes too (an operation on vector locals runs
  no loop, see above), with x86_64's bits (`src/backend/riscv64/vector.cyr`): the
  RV64GC base has no vector instruction, and none is used where a processor has
  them (6.8.2).

The former `simd_f32v4` / `simd_ints` / `simd_f32v8` ARM `XFAIL`s were all
removed at v6.4.30; the `tests/tcyr/crossos/simd_f32v4_neon.tcyr` /
`simd_ints_neon.tcyr` / `simd_cx.tcyr` cross-OS fixtures run the real emitters on
pi (aarch64) and are verified on real hardware. Every vector type is available on every backend
(on riscv64 since 6.8.2; 6.8.1 refused one by name).
The one caveat: aarch64 has no *native 256-bit* path — its `f32v8` emitters
delegate to the 4-lane NEON emitters (since 6.5.49; they were return-0 stubs
before), and `lib/simd.cyr` routes `f32v8` through native `f32v4` NEON, so the
verb works on aarch64; only a native 256-bit path (as opposed to 2×128-bit)
stays x86-AVX2-only. The scalar `f64` /
`f64v2` / `f64v4` ops (backed by SSE2, NEON, or scalar code on riscv64 and cx) are likewise
available on every target.

## Includes

```
include "lib/string.cyr"
# Textual inclusion — file contents replace the include line
```

An include is a whole line: after the file name only blanks, one `;` and a `#` comment may
follow (`include "x.cyr"`, `include "x.cyr";`, `include "x.cyr"  # note`). Anything else is
refused at its first character (6.7.17, the user's D29, 2026-10-22):

```text
error:<source>:1:29: expected the end of the line after an include's file name
```

for `include "lib/syscalls.cyr"; var x = 42; syscall(60, x);` — through 6.7.16 the rest of
the line was dropped unread (that program exited 0), and a second include on the line
(`include "a.cyr"; include "b.cyr";`) was never read. Put each include, and each statement,
on its own line.

Includes are **include-once by spelling**: a second `include` of the same spelling is skipped, so a
file's top-level statements run once and its fns are defined once. The key is the spelling as
written, whole, at any length (`"./a.cyr"` and `"a.cyr"` are two spellings). A compilation unit
holds at most 256 distinct includes; the 257th is refused (`include-once table full (256
files)`). Until 6.7.15 only the first 127 bytes of a spelling were kept, so a spelling of 128+
characters — easy to reach through directories — was included again at its second `include`,
with no message.

### Where an include is looked for

`include "<path>"` opens the first of these that is there:

1. `<path>` from the current directory (for a `lib/` path, first the copy that a local or a `--locked`
   resolve put under `build/`);
2. for a path that begins `lib/`, the installed library of the compiler's own version:
   `$CYRIUS_HOME/versions/<version>/lib/`, or `~/.cyrius/versions/<version>/lib/` when `CYRIUS_HOME` is
   unset or empty. This is how a program outside any project finds the standard library;
3. `<path>` beside the file you build (`#@incdir`, below).

With none of them, `error: cannot open include file: lib/string.cyr`. Rule 2 holds on Linux, macOS and
Windows; on Windows the home directory is `%USERPROFILE%`, either slash will do, and a name outside ASCII is
read as it is. Through 6.8.4 only the Linux compilers had it: on macOS and Windows `cyrius run hello.cyr` in
a directory of its own failed with the line above.

- A `CYRIUS_HOME` that is set is the only place looked in. One that names the wrong directory, or whose
  library lacks the file, is an error: the library of `~/.cyrius` is not mixed in.
- A home longer than 1984 bytes is not used, and is not cut short to another directory.
- With neither variable set there is no installed library to look in. The compiler guesses no directory: on
  Windows a path such as `\root\.cyrius` is on the current drive, where another user may have made it.
- agnos has no such home, so its compilers have rules 1 and 3 only.

In a project the file rule 2 finds is one that neither `lib/` nor `cyrius.lock` covers, so the build names it:
see *An include of a module `[deps] stdlib` does not list*.

### File-relative resolution — `#@incdir` (v6.5.7)

cycc reads its source from **stdin**, so it never learns where that source lives, and an
`include` resolves against the process CWD. Building `src/sub/a.cyr` from the project root
therefore could not resolve its `include "b.cyr"` — a file sitting right next to it.

`cyrius build` now passes the entry file's directory in-band, as a `#@incdir <dir>` marker
written as the **very first bytes** of the materialised source:

```
#@incdir src/sub
```

You do not write this yourself — the CLI emits it. What matters for using the language:

- Resolution is **CWD-first**. The `#@incdir` retry sits *after* every existing step, so no
  include that resolves today can change meaning; it can only turn an error into a success.
- `#` opens a comment in cyrius, so the marker is inert in every compiler that does not look
  for it — older cycc, cybs, and the cx/JS forks all skip the line.
- ⛔ **The marker is in-band, so a hostile `.cyr` can write one.** Two rules close that: the
  directory must be **relative and `..`-free** (an absolute one would rebuild the
  read-anything primitive the absolute-include path bug removed), and it is read **only at byte 0** — a second
  marker further down the file stays an ordinary comment. A rejected marker is simply unset,
  so the include fails exactly where it fails today.
- `cyrius build /abs/dir/x.cyr` gets no marker when the CLI cannot relativise the path
  against CWD, and keeps the old behaviour. No reach was bought with a hole.

### Entry-file line attribution — `#@srcline` (v6.5.24)

`cyrius build` prepends lines in front of your entry file: `#@incdir`, `#@pkgver`, one
`include` per `[deps].stdlib` module, one `#define` per `-D`, and the **entire text** of
every `[build].modules` file. Until v6.5.24 only `#@incdir` was compensated, so every
`<source>` diagnostic was reported one line late **per prepended line** — with an 18-module
manifest that is +17, and on a short file the reported line can be **past EOF**, which looks
like a compiler fault rather than a defect in your source.

The CLI now writes `#@srcline` as the last thing before your file, and cycc re-anchors
`<source>` to line 1 there. Diagnostics match your editor's line numbers regardless of how
many modules you declare.

- **You never write this marker.** It is emitted by `cyrius build`; it exists in the guide
  only so an unexpected `#@srcline` in a preprocessed dump is recognisable.
- It carries **no line count** — cycc derives the shift from the marker's own position — so
  the accounting cannot drift, and `[build].modules` files of unknown length are handled.
- Raw `cat file.cyr | cycc` gets no marker and keeps the old numbering, which is one more
  reason to build through `cyrius build` rather than piping by hand.
- `#` opens a comment, so the marker is inert to older compilers, cybs and the cx/JS forks.
- Honoured **once**, and it carries no filename, so unlike the `#@file` marker it cannot be
  used to re-point a file span (the hole v6.5.21 began closing for `private` and v6.6.6
  finished — see *Visibility*). The worst a forged `#@srcline` can do is misreport line
  numbers. One that is not honoured (a second, or one inside a module's lines) keeps its line
  as a comment (6.7.19; through 6.7.18 it was dropped, and every later line of its file was
  reported one line early).
- **Each `[build]` / `[test]` module is its own file (6.7.19).** cbt writes
  `#@module "<path>" <lines>` before each module's text, so a diagnostic in it names the
  module and its own line (it named `<source>:N`, N counted in the materialized file),
  `private` in a module covers that module alone, and `--strict` refuses one public fn
  defined in two modules, or in a module and the entry, naming both. ⚠ Through 6.7.18 a
  module's text was `<source>`'s: `private` in one module covered the entry and every other
  module (so the entry could call that module's non-`public` fns, which is now refused as a
  call into another file's private fn), and two modules' same-named private fns were one
  file's duplicate (the last answered both modules' calls). The marker names a file, so it
  is honoured only in the prelude cbt writes — above an honoured `#@srcline`, at column 0,
  never inside an earlier module's own `<lines>` (nor is a `#@srcline` there): a module's
  text, the entry and an included file cannot re-point a file span with it. You never write
  it either.

### Kernel-mode module restriction — `#host_only` (v6.5.24)

A stdlib module that depends on a host OS marks itself with `#host_only` in column 0. A
bare-metal build — a bare-metal `--target` (which sets `CYRIUS_KERNEL=1`) or a
source `kernel;` declaration — that **includes** such a module now fails with a message
naming it, instead of compiling silently and faulting at runtime inside the kernel:

```
error: bare-metal build includes host-only module: lib/fs.cyr (marked #host_only; not available under CYRIUS_KERNEL)
```

Currently annotated: `lib/fs.cyr`, `lib/process.cyr`, `lib/net.cyr`.

- Only **your own** includes are checked. Modules `cyrius build` prepends from your
  manifest's `[deps].stdlib` are not your kernel's choice and do not fail the build — so an
  existing manifest that lists `fs` keeps working for a kernel target.
- Unannotated modules are always allowed, so adding the marker to a module is opt-in and
  nothing breaks by default.
- `#` opens a comment, so an annotated module compiles normally for every host target.
- Add `#host_only` to your own modules to get the same protection; remove it if a module is
  ever made freestanding.

## Visibility — `private` / `public` (v6.5.0; scoped at insertion since v6.5.38)

By default every fn and global var is visible everywhere, exactly as it always
has been. A file opts IN to encapsulation by declaring `private` at the top:

```
private                        # this FILE is private-by-default

fn helper(): i64 { return 7; } # file-private — callers outside this file error
var _state = 0;                # file-private too

public fn api(): i64 {         # re-exposed to everyone
    return helper();           # in-file calls are unrestricted
}
public var CONFIG = 7;
```

Rules:

- `private` is a bare top-level declaration. It applies to the **file it appears
  in**, not to the files that file includes, and not to the file that includes it —
  and to the WHOLE file, wherever in it the marker sits (6.6.5; before that a
  definition written above the marker was stamped as if the file were public).
  That includes a line after the file's first top-level statement (6.7.17, the user's
  D31, 2026-10-22): it compiles and the file is private, exactly as with the line on
  top. Through 6.7.16 it was *unexpected private*, and with no `;` the next statement's
  own error was never reported. Inside a fn body or a block the line is still *unexpected
  private* (it is no file-level marker there), and the next statement's error is
  reported after it (through 6.7.16 it was skipped).
- There is **no per-item `private`**. `private fn h()` on one line is a hard error naming
  the file-level form (v6.5.56) — `private` alone on its own line, or `private;`, which
  closes the statement and lets an item follow on the same line. ⚠ Until 6.6.5 that
  rejection still flipped the file private and printed itself twice, so a *legitimate* fn
  in the same file was then reported "private to its file" at its caller.
  In a fn body, a block or after the first top-level statement the per-item form is that
  one error too (6.7.16; it added "unexpected private", and `private fn g` in a fn body
  "fn 'g' is defined inside fn 'f'"): a `var` / `const` after it still declares, a `fn`
  where a fn may be defined is defined, and a `fn` in a fn body or a declaration refused
  there is stepped with the one error standing for it.
- `public` marks one item. It is meaningful only inside a `private` file; in an
  ordinary file everything is public already, so it is a no-op you may write for
  documentation.
- A file with **no** `private` declaration is unchanged from pre-6.5.0. Adoption is
  per-file and never forced.
- Referencing a private item from another file is a **hard error**, not a warning:

```
error:main.cyr:12:9: 'helper' is private to lib/thing.cyr
        var x = helper();
            ^
```

- Errors are reported through the multi-error path (v6.4.62), so one compile lists
  every violation instead of stopping at the first.
- `public`/`private` control **visibility, not linkage**: private fns are also
  omitted from the exported symbol table, so they no longer appear in `.dynstr` /
  `nm` output or in `cyrius api-surface`. That is the point — the API surface a
  consumer sees becomes the API surface you declared.
- `pub` is accepted as a synonym for `public` (it is the same lexer token).
- **A source file cannot forge its own identity (v6.6.6, the file-marker forge (private visibility) bug).** Visibility is decided from
  the preprocessor's `#@file` markers, and `FM_BUILD` accepts one at any offset, so a line
  spelling `#@file "other.cyr" 1` used to make the code after it belong to `other.cyr` — which
  is exactly a way to reach that file's private items. v6.5.21 closed that for the main source;
  until v6.6.6 an **included file**, a **`#define` macro body** and a **`#derive` line's tail**
  each still got through (measured: a forged include called a private fn and the program built
  and ran). Such a line is now rewritten to an inert comment wherever source enters the
  preprocessor, in every fork. ⚠ `#@file` inside a **string literal** is data and is left
  alone. This is not a sandbox — whoever writes the forged line already controls the source
  being compiled — but `private` is meant to be checkable, and now is.
- **A private fn cannot be replaced by another file's same-named fn (v6.5.38).** Two files
  may each define a private `_helper`; each file's calls bind to its own, and neither can
  capture the other's. A public fn of the same name stays reachable from everywhere else:

  ```
  # a.cyr                          # b.cyr
  private                          fn _helper(x) { return 7; }   # public
  fn _helper(x) { return 1; }      fn b_entry() { return _helper(0); }  # -> 7
  public fn a_entry() {
      return _helper(0);           # -> 1, always a.cyr's own
  }
  ```

  ⚠ Before 6.5.38 this was **not** true, and it is the reason to pin forward if you rely on
  `private`: the compiler kept one entry per NAME, so `b.cyr`'s definition silently replaced
  `a.cyr`'s — *including for `a.cyr`'s own internal calls* — under a `duplicate fn ... last
  definition wins` warning that read as benign shadowing. Declaring `private` on both sides
  did not help, because visibility was checked only where a name was USED, on top of an
  unchanged global symbol table. Two libraries that each wrote a private `_stream_grow`
  disagreeing about return polarity would silently report every success as a failure.
- Duplicate definitions between two **non-private** files are, by default, still a
  `duplicate fn ... last definition wins` warning (a hard error if the two disagree about
  arity, since v6.5.37, or about the rest of the call signature, since 6.6.20) — and the last
  definition answers every call, the first file's own included. **Under `--strict`**
  (`cycc --strict`, `cyrius build --strict`, `[build] strict = true`; 6.7.19, the user's D6)
  one public fn defined in two files is an **error** naming both, and nothing is written:

  ```text
  error:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' is defined in src/a.cyr and src/b.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)
  ```

  A pair that disagrees about arity or signature gets that error alone. One file is one
  file however an include spells or resolves it: the file is the path the include OPENS —
  from the current directory first, then the store's `lib/`, then beside the entry file
  (`#@incdir`) — with `./`, doubled `/` and `dir/..` folded, so `a.cyr`, `./a.cyr` and,
  from `src/b.cyr` built as `cyrius build src/main.cyr`, `include "a.cyr"` reaching
  `src/a.cyr` are one file, warned (a current-directory `a.cyr`, which that include opens
  first, is another file). The main source is `<source>`, and each `[build]` / `[test]`
  module is its own file (6.7.19 — see *Entry-file line attribution*: through 6.7.18 its
  text was `<source>`'s, so two modules defining one public fn passed `--strict`). Through 6.7.18 `--strict` was accepted and did nothing
  (issues/archived/2026-11-11-duplicate-fn-across-bundles-last-wins.md: bundle A's own call reached
  bundle B's same-signature fn). Two definitions **in one file** are still only a
  duplicate, strict or not — that is a redefinition of one symbol, not a collision between
  two files. Every call reaches the last definition (6.6.20), and an earlier one keeps
  nothing alive: a fn only a losing body calls is unreachable and removed (6.7.14). A call is
  typed by the last definition's return too, wherever it sits: with `fn gp(): *H` then
  `fn gp(): i64`, `gp() + 1` adds 1 and `gp().n = 5;` is refused as for one `fn gp(): i64`
  (6.7.16; the first definition's `*H` was kept — `gp() + 1` stepped sizeof(H), the field
  store wrote through the integer). A call is checked against the last definition's `bool`
  return and parameters as well, a call compiled between the two included (6.7.16; it was
  checked against the earlier one), while each earlier body's own `return`s are still checked
  against its own declaration.
- **The boundary covers every way of reaching a fn, not just a direct call (v6.6.4).**
  `&_helper` (address-of, then `callptr` / `fncallN`), `s.method()`, a struct-returning
  call bound with `var s: T = _mk()` or `var s = _mk()`, and the Win64 SIMD receive/return
  forms all report `'_helper' is private to its file` exactly like a direct call — before
  6.6.4 every one of them compiled and ran (hisab found `&_helper` while writing a
  reachability gate). So does a `const fn` called in a const context — a `const`, an array
  size, an enum value, `#assert`, a `case` label (6.7.11; it ran silently before). Top-level **arrays** are covered too: `var _buf[N]` in a private file
  is file-private like any other global (it was never stamped before 6.6.4). A `public fn
  f<T>` in a private file is reachable at every instantiation (`f<i32>(x)` from another file
  used to be refused while `f(x)` was accepted — the instance inherited the file default).
  Enum constants and type names carry no visibility; they are always public.
- **`public` marks exactly one item, and only an item that can carry visibility (v6.6.4).**
  On a `struct`, `union`, `enum`, `impl` or `use` it is accepted as documentation and
  consumed by that item — it never carries over to the declaration after it. Before 6.6.4 it
  did: `public enum E { … }` in a private file silently re-exposed the NEXT fn or var (hisab
  found a private `_ad_pow` reachable this way), and so did a bare `public struct`, `public
  union`, `public impl`, `public use` and `public var a[N]`. Consequences worth knowing:
  `public impl Tr for T { … }` marks **no** method — put `public fn` on each method you
  export (its first method used to be public by the leak); one `public var a, b = f();`
  exposes **every** bound name (it used to expose `a` only); and a `public struct` /
  `public enum` with `#derive(Serialize)` gets **public codecs** (`T_to_json`, `T_from_json`
  and `T_from_json_str` for a struct, since 6.7.21 `T_to_json_a` and the scanner's body
  `_T_from_json_ks`, and since 6.7.23, with `validate`, `T_try_from_json_str`; `E_to_json`, `E_from_json_str` and since 6.7.21 `E_to_json_a` and the field
  reader `_E_from_json_val` for an enum; for an inline enum, 6.7.23, the scanner's body instead), exactly as its `#derive(accessors)` getters already did.
  The codecs' shared helpers (`_cy_enum_name_eq`, `_cy_vecdec_int`, `_cy_vecdec_f64`,
  `_cy_json_skipval`, and since 6.7.19 `_cy_json_key`, `_cy_json_arr`, `_cy_vecfill`, `_cy_vecpush`,
  `_cy_vecs_open` / `_step` / `_next`, `_cy_venc_more`, `_cy_jdec_int` / `_num` / `_bool` / `_str` /
  `_cstr`, `_cy_pdec_str` / `_cstr` / `_isobj` and `_cy_nestcp`; since 6.7.21 `_cy_venc_more_a`,
  `_cy_vecdec_enum`, the key set's `_cy_jkhex`, `_cy_jku8`, `_cy_jkstrict`, `_cy_jkcp`,
  `_cy_jkinit`, `_cy_jkadd`, `_cy_jkcmp`, `_cy_jksort` and `_cy_jkdone`, the object reader's
  `_cy_jvstr`, `_cy_jvcolon`, `_cy_jvspan` and `_cy_jvval`, and the `Vec<struct>` loop's
  `_cy_vecs_at` / `_ok`; since 6.7.22 the inline arrays' `_cy_arr_*`; since 6.7.23 `_cy_enc_u64` /
  `_u64_a`, the arrays' `_cy_arr_eu64` / `_esflt` and their `_a` twins, the matrices' `_cy_mat_*`, the array
  form's `_cy_row_open` / `_at` / `_past`, and the inline enums' `_cy_tag_at` / `_ws`) are written ONCE per
  compilation, into the file of the first derive that needs each, and are always public, whatever
  that file and that struct declare — so every `private` file's derived codecs reach them (the enum
  helper since 6.6.4; the struct helpers since 6.7.19 — through 6.7.18 a second `private` file
  deriving a struct was refused with `'_cy_json_skipval' is private to its file`). A global declared
  after the first top-level statement is file-private like any other (it used to be unstamped on
  that path).
- **Where the `private` marker sits in the file does not matter, and a FORWARD reference is
  checked like any other (6.6.5).** The marker applies to the whole file it appears in —
  including definitions written *above* it, and including globals. And a reference that
  comes EARLIER in the concatenated stream than the definition it names is enforced exactly
  like one that comes after: `q.m()` / `Q_m(&q)` on an impl method, `a + b` through an
  operator `impl`, a `mod`-scoped fn, and a fn defined after the first top-level statement
  all report `'…' is private to its file`.
  ⚠ Before 6.6.5 every one of those was **reachable** from any file purely because the call
  was parsed first, and the same root produced the mirror-image defects: two files each with
  a private helper of the same name got false `is private to its file` and false
  `expects N arguments` errors, the two-file `_helper` example above was REFUSED when `b.cyr`
  was included first, and a forward call passing a `>8`-byte struct by value SIGSEGV'd.
  See `docs/development/issues/archived/2026-09-13-private-impl-method-forward-call-fail-open.md`.

Both names are reserved words — see the reserved-word note under *Functions*; you
cannot use `public`, `pub`, or `private` as identifiers.

## Preprocessor

```
# Conditional compilation (v5.6.1)
#ifdef CYRIUS_TARGET_LINUX
    var fd = file_open("/proc/self/exe", 0, 0);
#else
#ifdef CYRIUS_TARGET_WIN
    var fd = win_get_image_handle();
#else
    # macOS / other platforms fall here
#endif
#endif

#ifndef CYRIUS_BAREMETAL
    println("running on hosted platform");
#endif

#define LEVEL 2
#if LEVEL == 1
    var mode = 1;
#elif LEVEL == 2
    var mode = 2;
#else
    var mode = 0;
#endif
```

The full set: `#ifdef`, `#ifndef`, `#if`, `#else`, `#elif`, `#endif`. State is
tracked per nesting level — `#elif` after a taken `#ifdef` is correctly
suppressed, and nested blocks skip cleanly inside a parent's skip path.

`#if` and `#elif` take a CONDITION, `NAME OP NUMBER` (`==`, `!=`, `<`, `>`, `<=`,
`>=`), or a bare `NAME`, which reads the name's VALUE (0 when it is undefined). Neither
asks whether a name is DEFINED. The target builtins (`CYRIUS_ARCH_*`,
`CYRIUS_TARGET_*`, ...) are defined with the value 0, so `#elif CYRIUS_TARGET_WIN`
is never taken, on Windows or anywhere else. To test a second name for definition,
nest an `#ifdef` under `#else`, as the first block above does. A bare `#define NAME`, and a
bare `-D NAME` on the command line, has the value 0 too (it is 1 in C): use `#ifdef NAME`, or
give it a value with `#define NAME 1` / `-D 'NAME 1'`. A value is a decimal number; `#if` reads
the digits a value begins with, and 0 when there are none (`0x10` is 0).

**An operand that is not what the directive reads is a warning (6.7.22).** A name runs to the
next blank or the end of the line, so `#ifdef AA;` looks for a name spelled `AA;`, `#if LEVEL==2`
for one spelled `LEVEL==2`, and `#define AA=3` defines one spelled `AA=3`. Each compiled the wrong
arm silently. They still compile as before, and the compiler now says what it read:
``warning:<source>:3:8: #ifdef reads the name 'AA;': a name runs to the next blank, and this is no
identifier``. The same holds for a number `#if` does not read (`== 0x10`, `== OTHER`), for a second
test on the line (`&& B == 2`) and for arithmetic (`#if LEVEL % 2 == 1`, `+`, `-`, `*`, `/`, `^`), which
no directive reads: ``#if reads one test, and not this: '% 2 == 1'``. A note after the operand stays
silent (`# why`, `// why`, `- why`), and so does `#if 0`: it skips its block, as it looks.

A directive's keyword, name and value are separated by any run of spaces and TABS
(v6.6.20). Before that only a single space separated them, silently: `#ifdef X<TAB>`
looked up a name ending in a tab and took the other arm, `#ifdef<TAB>X` was a comment
(so its body compiled unconditionally), and `#define FOO  1` with two spaces defined
FOO as 0. An `#else` / `#elif` / `#endif` / `#endplat` with no open block, and a block
still open at the end of the input, are ERRORS naming the directive's file and line
(v6.6.20) — they used to be ignored, which is how the malformed openers above went
unnoticed. A block takes ONE `#else`, and it is the block's last arm: a second `#else`,
or an `#elif` below the `#else`, is an error at that directive — `#else after #else` /
`#elif after #else`, with its file, line and column (6.7.20). Through 6.7.19 both were
accepted silently and the arm after them never compiled.

**Preprocessor limits.** Each table below is fixed-size, and past its limit the
compile is refused with an error that names the limit (and the entry, where there
is one). Until 6.6.20 several of these were silent.
- **Nesting: 64 levels** of `#if` / `#ifdef` / `#ifndef` / `#ifplat` in the main
  source and within each included file (an included file starts its own count;
  `#ifplat` is evaluated there too since 6.6.20). The 65th is refused at its line.
  (Before 6.6.20 deeper nesting wrote through compiler state and could silently
  change the binary.)
- **Function-like macros (`#define NAME(a, b) …`): 16, in the main source only.**
  The 17th is refused by name, a second `#define` of the same function-like name
  is refused (expansion runs after every definition is read, so only one
  definition could ever apply), and a function-like `#define` in an included file
  is refused by name — it was never a macro there. (Before 6.6.20 all three were
  silently ignored.) An invocation must pass exactly as many arguments as the
  macro has parameters — `Z()` or `Z( )` for none — and a mismatch is refused,
  naming the macro. (Before 6.6.20 an extra argument was dropped and a missing one
  read a previous invocation's argument.) Arguments are split at every comma
  outside parentheses, one in `{ }`, `[ ]` or a closure's `|x, y|` included. A
  string or char literal is one piece (6.8.2): `M("a, b")`, `M(')')` and
  `M("(")` each pass one argument. Through 6.8.1 a `,`, `)` or `(` in a literal
  was the call's own, and each of the three was refused. An `include` line
  between a call's parentheses is refused, naming the macro (6.8.2): the
  file's text was lost, silently where the rest still parsed.
- **`#define` names: 16, including the target's builtins** (`CYRIUS_ARCH_*`,
  `CYRIUS_TARGET_*`, … — three on x86_64 Linux). A name counts once however often it
  is defined, and a redefinition's value applies to the `#if`s that follow it in
  the same file — there the latest definition wins. (Before 6.6.20 every repeat
  took a slot of its own — `include "lib/sandhi.cyr"` used 12 of the 16 — and the
  FIRST value was read forever.) Known gap: a file's `#if` / `#ifdef` is evaluated
  before the `#define`s of a file it includes are registered, so a conditional
  after an `include` sees neither a name nor a new value that the included file
  defines. The other direction holds too: every `#define` of a file is in force inside the files
  it includes, one written BELOW the `include` line included, because a file's own directives are
  all read before the files it includes are. With `#ifdef X` inside `inc.cyr`, `include "inc.cyr"`
  followed by `#define X` takes the X arm; the same lines in one single file take the `#else` arm.
- **A function-like macro's parameter list, and one invocation's arguments: 511
  bytes each**, counting the separators. Past either the compile is refused,
  naming the macro. (Before 6.6.20 a 516-byte argument silently expanded to
  nothing, and longer ones crashed the compiler.)

`#ifplat <plat>` (v5.4.19) is a tighter spelling for architecture dispatch,
the same as `#ifdef CYRIUS_ARCH_<PLAT>`. It closes with `#endplat` or `#endif`:

```
#ifplat aarch64
    asm { dmb ish }
#endif
```

Recognized plat tokens: `x86`, `aarch64` and, since 6.8.1, `riscv64`
(`CYRIUS_ARCH_RISCV64`, which a `--riscv64` build defines: see
[Targeting riscv64 Linux](#targeting-riscv64-linux)).
Any other token (`x86_64`, `linux`, `macos`, `windows`, ...) is not an error: it never
matches, so the block is skipped and an `#else` arm is taken. For an OS, use `#ifdef CYRIUS_TARGET_*`.
`#ifplat` works in the main source and in included files. (Before v6.6.20 it was not
evaluated in an included file, where both arms compiled.)

**End an architecture ladder.** An arm for `CYRIUS_ARCH_X86` beside one for
`CYRIUS_ARCH_AARCH64` gives every other architecture nothing, and the build succeeds: a lock
that locks nothing, a fn that answers whatever its result register held. Write
`#ifndef CYRIUS_ARCH_X86` where the arm means "not x86" (a fence, an aligned load), or end the
ladder with an `#else` that refuses by name:

```
fn cpu_relax(): i64 {
    #ifdef CYRIUS_ARCH_X86
    asm { 0xF3; 0x90; }                    # pause
    #else
    #ifdef CYRIUS_ARCH_AARCH64
    asm { 0x3F; 0x20; 0x03; 0xD5; }        # yield
    #else
    #ifndef CYRIUS_TARGET_CX               # cx bytecode defines neither architecture
    #assert 0 == 1, "cpu_relax has no arm for this architecture";
    #endif
    #endif
    #endif
    return 0;
}
```

The standard library does so (6.8.1): `atomic_*`, the thread starts, `thread_local_get` / `_set`
and `dl_setjmp` / `dl_longjmp` stop the build of a target they have no arm for.

`#bounds` (6.7.8) — a line of its own in the entry file's leading block (blank lines, `#` comments
and `include "…"` lines may precede it) — switches the
[bounds-checked mode](#the-bounds-checked-mode-678) on for the whole program, and the compiler then
predefines `CYRIUS_BOUNDS` for `#ifdef`. Anywhere else, and with an argument, it is refused by name.

## Attributes

Function-level attributes flag intent at declaration; the compiler
warns at call sites or compile time.

```
# v5.6.3 — discarding the return value at statement level is a bug
#must_use
fn checked_op(x): i64 { return x * 2; }

fn main() {
    checked_op(21);     # warning: result of #must_use fn discarded
    var r = checked_op(21);   # OK
}

# v5.6.3 — block marker for ABI-crossing / unchecked memory ops
@unsafe {
    store64(some_raw_ptr, 0);
    var x = load64(some_other_raw_ptr);
}
# Nested @unsafe blocks emit a stylistic warning but compile.
# 6.7.8 — under the bounds-checked mode a subscript inside @unsafe is not checked.

# v5.6.4 — fn-level deprecation; warns at every call site
#deprecated("use sha256_init() — sha1 is collision-broken")
fn sha1_init() { ... }
```

`#must_use` warns only when the result is dropped at expression-statement
level (`fn();`); assignment, `return fn();`, and arg-passing use sites are
unaffected. `#deprecated("reason")` requires a string argument and warns at
every call site (unlike `#must_use`'s discard-only); a bare `#deprecated` is
refused by name, and so is one inside an expression, at its own token:
`var s = g(n) #deprecated + 3;` is `expected ';', got #deprecated` even
where `g` returns a `: stack` pair, and so is one after a destructure's or a
tuple capture's call (`var a, b = g(n) #deprecated + 3;`, `a, b = ..`,
`var t: (i64, i64) = two(n) #deprecated + 3;`, and `expected ')'` inside a
wrap); an error the call earns on its own, such as a destructure naming more
values than its callee returns, is still reported first (6.7.19). ⚠ Through
6.7.18 `#deprecated` shared `?`'s token, so that line built as `g(n)? + 3`.
These attributes (and `#pure`/`#io`/`#alloc`) warn the same way on every
target and whether they sit before or after the first top-level statement —
before 6.6.9 only x86_64 honoured them ahead of it. A top-level `#assert` is
a declaration-phase directive, on one line or wrapped: structs, enums and
fns may follow it.

`#deprecated("…")` also marks a **top-level `var` or `const`** (6.7.20):

```
#deprecated("use TAAR_ERR_TIMEOUT; removed at taar 1.0.0")
var _TAAR_ERR_TIMEOUT = 0 - 11;
#deprecated("use NEW_LIMIT")
pub const OLD_LIMIT = 64;
```

Every use of the name warns `'OLD_LIMIT' is deprecated: use NEW_LIMIT` once, at the name, on
every target: a read, a write (`OLD = 3`, `OLD += 1`; `OLD = OLD + 1` warns twice, the target and
the read), `&OLD`, and a const context (an array size, an enum value, another const, `#assert`, a
parameter default), above the declaration as well as below it. The code is unchanged, and
`--strict` does not make the warning an error: a deprecated var, const or fn stays usable under
every flag. `pub` may stand before or after the attribute, one attribute before `var a, b = f();`
covers both names, and a declaration after the first top-level statement takes it as one before
it does. A statement, an `#assert`, a `mod` or a top-level block between the attribute and the
declaration passes, for a `const` as for a `var` (`#deprecated("…")` / `#assert …;` / `const K`
marks K). A parameter, local, field, method or struct literal label of the same name is not the
global and does not warn. Through 6.7.19 the attribute skipped the declaration and marked the next fn: the global's
readers heard nothing, and every call of that unrelated fn warned with the global's message.

An attribute belongs to the **fn definition it precedes**, with any statements in between:
`#must_use` / `y = g<i32>(1);` / `fn b()` marks `b`, not the `g$i32` instance the statement
mints (before 6.6.17 the instance took it — `b();` was silent and every `g<i32>` call warned
`#deprecated`). Every directive also works **inside an `impl` body**, on the method it precedes
(6.6.17; it was `expected '}', got unknown`), and the dot call `p.m(..)` gets the checks a
plain call gets — `#deprecated` at every call (a call parsed before the `impl` included),
`#must_use` when `p.m(..);` discards the result (the last method of a chain, `p.bump().m();`;
on a call's result too, `mk().m();`, `gp().me().m();` — silent through 6.7.19, 6.7.20),
`#pure`'s `#io` / `#alloc` check:

```
struct Acct { bal; }
impl Acct {
    #must_use
    fn take(self, n): i64 { self.bal = self.bal - n; return self.bal; }
    #deprecated("use take")
    fn withdraw(self, n): i64 { return Acct_take(self, n); }
}
```

`#pure`'s check holds wherever the callee is defined: an `#io` / `#alloc` fn BELOW its `#pure`
caller — a plain call, `return wr();`, a method of an `impl` further down — warns as one above
it does (6.7.14; through 6.7.13 only `#deprecated` was recorded ahead of its definition, so a
later callee was silent) — and through a generic instance: `h<i32>(1)` on an `#io fn h<T>` warns
`#pure fn calls #io fn 'h<i32>'`, as `h(1)` warns for `h` (6.7.15; the instance was silent).

**An attribute no fn takes is reported at its own token and dropped** (6.7.20, the user's D9). A fn
attribute — `#must_use`, `#pure`, `#io`, `#alloc`, `#naked`, `#inline`, `#regalloc`, and `#deprecated`
everywhere but before a top-level `var` / `const` (above) — that meets a declaration of another kind
first (a `var`, `const`, `struct`, `enum`, `union`, `trait`, `impl` or `use`), or the end of its
block, of an `impl` body or of the file, and ANY attribute written inside a fn body (a closure's, a
generic's, an `#inline` fn's), is a warning, and no fn takes it:

```
#must_use
var X = 1;      # warning:<file>:1:1: #must_use applies to a fn; it is followed by var 'X' (line 2), so it is dropped
fn f(): i64 { return 1; }   # f is not #must_use
```

Under `--strict` the same report is an error (`…, and --strict refuses an attribute no fn takes`) and
no binary is written. Statements still pass: `#must_use` / `x = 1;` / `fn f` marks `f`, and one
before a top-level `if` / `while` passes over its block (a `var` inside it included) to the fn after
it; one INSIDE a top-level block belongs to a fn that block defines, or is reported at the block's own
`var`, `const` (or another declaration, refused there) or `}`. One written before an `impl` marks no
method (6.7.20, the user's D11): `#naked` / `impl P { .. }` is `#naked applies to a fn; it is followed by
impl 'P' (line N), so it is dropped` (`impl 'Tr for P'` for a trait's impl) — write the attribute on the
method, inside the body, where it is that method's. Through 6.7.19 the attribute marked the next fn
defined anywhere below — an unrelated fn warned `#must_use result of 'f' is discarded` or `'f' is
deprecated: <the var's message>`, took `#inline` silently, or failed the build as `#naked` — and one
before an `impl` marked the impl's FIRST method alone.

### `#naked` — a body with no frame

`#naked` before a fn or a method takes away its prologue, its frame and its epilogue. The body is `asm` that returns by
itself, with `ret` or, in an interrupt handler, `iretq` (aarch64 `eret`, riscv64 `sret`). It has to: nothing ends it for
you, and the fn written after it may not be in the program (*Dead code*).

```
#naked
fn first(x): i64 { asm { 0x48; 0x89; 0xF8; 0xC3; } }            # x86_64: mov rax, rdi; ret
#naked
fn same<T>(x: T): i64 { asm { 0x48; 0x89; 0xF8; 0xC3; } }       # every instance: same<i8>(1), same<i32>(2)
```

The arguments are where the call put them, 6 at most. `[rsp+..]` and `0(sp)` are read before the body moves the stack
pointer:

| | x86_64 (Linux, macOS) | Windows | aarch64 | riscv64 |
|---|---|---|---|---|
| the arguments, in order | `rdi` `rsi` `rdx` `rcx` `r8` `r9` | `rcx` `rdx` `r8` `r9` `[rsp+0x28]` `[rsp+0x30]` | `x0` .. `x5` | `a0` .. `a5` |
| the vectors, counted apart | `xmm0` .. | none: a vector is its address, an argument like the others | `v0` .. | `fa0` .., one for each 8 bytes |
| the hidden pointer, if there is one | `rdi` | `rcx` | `x8` | `a0` |
| the arguments behind that pointer | `rsi` `rdx` `rcx` `r8` `r9` `[rsp+8]` | `rdx` `r8` `r9` `[rsp+0x28]` `[rsp+0x30]` `[rsp+0x38]` | `x0` .. `x5` | `a1` .. `a5` `0(sp)` |

A struct over 8 bytes is its address, a smaller one its value, a float its bits, each in an argument's place. A vector
of 32 bytes takes two `xmm` / `v` registers. A struct result over 16 bytes has a hidden pointer, the address the `asm`
writes it to; on Windows a vector result has one too.

The body may also use globals, a local `const`, `if` and `while`, calls, and a closure with names of its own. What needs a
frame is refused, on every target that has `#naked`, because the frame there is the caller's:

```
#naked
fn nk(x): i64 {
    var k = 7;                       # refused: var is not allowed in a #naked fn (it has no frame: the slot would be its caller's)
    g = x;                           # refused: a #naked fn cannot use its parameter 'x' by name (..)
    switch (g) { case 1: g = 2; }    # refused: this statement needs a stack slot, and a #naked fn has no frame (..)
    asm { 0xC3; }
}
```

- a `var` of any kind (a number, a struct, an array, a vector, `stack var`, the one of a `for (var ..)`);
- a parameter by its name: read, written, or its address (`&x`, `x.a`, `*x`, `x[1]`, in a closure too). The `asm` reads it
  where the call put it (the table above; `param_load` is taken there, and does not load a parameter);
- a statement that takes a slot of its own: `switch`, `match`, `for i in ..`, `fncallN`, `callptr`, `x?`, an operator on a
  `u128`, a vector verb (`f64v_add`), a call that takes a vector or returns a struct over 8 bytes (on Windows a vector
  too), an operator that gives such a struct, a struct of any size read or written through `*p`, a pointer passed to a `dyn`
  parameter, and a field read of any struct a call returns (`mk(1).a`);
- `return`, `defer`, `secret var`, a `dyn` type, a named call that reorders its arguments, and under the bounds-checked
  mode a checked subscript.

⚠ A call in the body overwrites the return address on aarch64 and riscv64 (`x30`, `ra`), and the `ret` of the `asm` then
never leaves the fn: save it in an `asm` block before the first call, and load it back before the `ret`.

Each is said once for a generic, at the template's line. Through 6.8.4 the first three compiled without a word, and the
caller computed a wrong value: 72 for 42 (aarch64, riscv64; on x86_64 only where the caller's value was not in a
register). cx takes no `#naked`: the fn is an ordinary one there, and may hold all of these.

On a generic it holds for every instance, whether the call is above the fn or below it (6.8.4). Through 6.8.3 only the
template's own body was `#naked`: an instance had a frame, and the `ret` in its `asm` left with it open (SIGSEGV on
x86_64, a wrong value on aarch64 and riscv64). A `#naked` fn that returned a struct through the hidden pointer, or took
a vector parameter, also stored it in a slot of its caller before the body ran.

### `#inline` — a call replaced by the fn's body

`#inline` before a fn asks for its body to be copied to each call inside a fn, so a small helper costs what its
statements cost written out:

```
#inline
fn hmax(x: f64, y: f64): f64 {       # NaN-ignoring, as Rust's f64::max
    if (x != x) { return y; }
    if (y != y) { return x; }
    if (x > y) { return x; }
    return y;
}
#inline
fn v3_add(out: *V3, a: *V3, b: *V3) { out.x = a.x + b.x; out.y = a.y + b.y; out.z = a.z + b.z; }
```

**What it takes (6.7.23; through 6.7.22 two parameters, no `*T`, and one straight line of 32 tokens):** up to 6 parameters,
`*T` ones included, and a body of up to 64 tokens with `if` / `elif` / `else`, `switch`, early `return`s and locals. A
method takes it too (`c.at(i)`), and a generic passes it to its instances. The copy means what the call means: the
arguments run once each, in order, before the body's work; a `return` leaves the body, not the caller; a local starts
afresh each time; and the body's names are its own, not the caller's.

**Struct parameters and struct results (6.8.0; they were refused, `struct/aggregate parameter` and `fn returns a struct
over 8 bytes`):** a struct, `Str` or tuple parameter is taken, and so is a struct result of any size. The copy copies
what the call copies: a struct parameter over 8 bytes is the body's own copy, made when its argument is reached (a later
argument that writes the struct is not seen, and the body's writes never reach the caller's), and a result is copied
into what receives the call — `var d: V3 = sub(a, b);`, `d = sub(a, b);`, an argument, a field `sub(a, b).x`, an
operator's operand, `return sub(a, b);` — from any `return` the fn may write (a local, a parameter, a `*S` and its
dereference, `&s`, a call or an operator giving the struct). On every target, PE included. In an `async fn` that
awaits (a coroutine body), a fn returning 9 to 16 bytes stays a call, and since 6.8.7 so does one whose own body takes
such a struct from a call (it was refused there, below *Async / Await*).

**Operators and methods (6.8.0; both were calls):** an operator whose fn asked is copied where the operator is written,
as its fn's call is — `var d: V3 = a - b;` with `#inline fn V3_sub(a: V3, b: V3): V3` replays V3_sub, its result left
where the call leaves it (any size, a word or a struct), the left operand evaluated before the right one, as the call
evaluates them. A generic operator fn's base and instance alike. A method returning a struct of any size is copied too
(`var n: V3 = a.neg();`, `a.neg().neg()`, `a.neg().x`). An operator fn, or a method returning a struct over 8
bytes, that did not ask stays a call.

No one can tell the copy of a struct parameter from its argument when the body only reads it (6.8.0), so then none is
made: each `a.x` reads the argument's field where it lives. That holds when the argument names a local, a global or a
field of either (`d`, `h.v`, `p.v` through a `*H`), no later argument can change it, and the body reads the parameter
only as `a.f` (or `a.f.g`, through struct, `*T` and `Str` fields), makes no call (a struct operator in it is its fn's
call: `var s = w + w;` with `w` a struct keeps the copy), and writes only its own locals and parameters (no store
builtin, no `*p = e`, no field of a pointer, a handle or a global). An argument that is not a
local struct of the frame is read in place only when the body reads it at most once a word, and one reached through
a pointer only when the body reads it first on every path, so a null pointer still faults where the copy read it.
A later argument holding a struct operator counts as one that may change it (the operator is its fn's call). The same
holds for an operator's operands — the right one when it is a name or a field chain, the left one when the right one
cannot change it — and for a method's by-value `self` when no argument can change the receiver. Values never change:
this only drops the copy.

**What it refuses is still called, and warned** with `#inline ignored: ` and the reason: `fn takes more than 6
parameters`, `body exceeds 64 tokens`, `body has a loop`, ``body has a postfix `?` ``, `body has a defer/secret block`,
`body has inline asm`, `body has an await`, `fn has parameter defaults`, `fn is variadic`, `locals take more than 512
bytes`, `an array of the body has static storage`, and an `async fn`'s own.

A few calls of a fn it takes stay calls, with no warning: one at top level, one of a fn inside its own body, one
written deeper than three copies inside each other, and, in a very large fn, those past 256 KB of copies. The address
of an `#inline` fn (`&hmax`) is an ordinary fn's. Small generic fns and fns with a vector parameter are copied without
being asked, within the limits of 6.7.22 (a struct parameter keeps a small generic a call); one whose array has static
storage is called since 6.7.23, for each copy had a buffer of its own.

`#assert EXPR, "message";` checks a compile-time fact and stops the build
with `#assert failed: message` when it does not hold. EXPR is any const expression
(6.7.2 — [Constants and `const fn`](#constants-and-const-fn-672)): literals, consts, enum
constants (`EB` / `E.EB`), `sizeof(T)`, `const fn` calls, arithmetic, one comparison,
`&&` / `||` — `#assert sizeof(Hdr) == E.N * 8;`. (From 6.6.10 to 6.7.1 an operand was ONE
atom and arithmetic was refused.) Only `,`, the message string, `;` or the end of the line
may follow the expression; anything else (a stray word) is refused with ``expected `,` or
`;` after the expression`` — before 6.6.10 it was skipped unchecked, so a false
`#assert E.EB * 2 == 9;` compiled clean. A name that is not a constant is reported once,
by name (`unknown name 'foo'`, `'p' is a variable`), and `sizeof` must be the whole word —
`sizeofzz(P)` is refused (`unknown fn 'sizeofzz'`), not read as `sizeof`. So must its TYPE (since 6.6.11, in `#assert` and in
expressions alike): `sizeof(i8zz)` is refused, not 1. Since 6.6.16 both read
the one type-name vocabulary ([Type names](#type-names-6616)): `sizeof(u8)`,
`sizeof(f64)`, `sizeof(bool)`, `sizeof(u128)` (in `#assert` too), an enum and a
vector type (`sizeof(i16v8)` is 16) all size, and a miss names the type —
`unknown type 'i8zz' in #assert sizeof` — with no second `#assert failed`. An
`#assert` with no message and no `;` ends at the end of its line —
before 6.6.11 it swallowed the whole NEXT line (`#assert 1 == 1` then
`return 42;` dropped the return). A refused `#assert` ends there too: the
statement on the next line is parsed and its own error reported (6.7.16;
through 6.7.15, with no `;`, that statement was skipped, its error unreported).
A `;`-less `#assert` after the first top-level statement is the same as one with
its `;` (6.8.0, the user's D4; so is a `;`-less `#pe_import(..)`): through 6.7.24 the
compiler's first pass ran it on into the fn below and never registered that fn, so a
call written above the fn passed a struct over 8 bytes by value into a callee reading a
pointer (SIGSEGV, rc 139, on Linux and macOS; an access violation, 0xC0000005, on
Windows; sometimes with nothing on stderr), read an `: f64` result as an integer,
missed a `_str` overload and built a call with too few arguments, and a call filling a
parameter default or naming an explicit generic instance did not build.
In a block, a `}` on the assert's line closes the block: `{ #assert 1 == 1, "m" }`
is refused once, *#assert: expected `;` or a line break before `}`* (through
6.7.15 the assert ate the `}` and the error was an invented *expected '}', got
end of file*); write `{ #assert 1 == 1, "m"; }`. A failing `#assert` no longer stops the
compile on the spot: every failing assert and any other error in the file is
reported, and no binary is written.

A `#deprecated` or `#assert` message prints on its diagnostic's own line, whatever it
holds: a byte below 0x20, 0x7F and `\` print escaped — `\n`, `\r`, `\t`, `\\`, `\xNN` —
and every other byte as it is, so UTF-8 text is unchanged. `#assert 1 == 2, "a\nb";`
prints `#assert failed: a\nb` on one line (6.7.20; through 6.7.19 the bytes were written
raw, so a line break in a message — `\n`, `\x0a`, `\u000a` or a raw one — began a line of
its own that read as a `warning:` or `error:` of the compiler, and a `\r` printed the
message over the real warning).

After the message the same rule holds as after the expression: only `;` or the end of
the line (6.7.17, the user's D28, 2026-10-22). Anything else on the line is one error at
its first token, and the rest of the line is skipped whole (a `{` through its `}`), so the
next line reports its own errors:

```text
error:<source>:2:30: #assert: expected `;` or the end of the line after the message
    impl S { #assert 1 == 1, "m" fn m(self): i64 { return 5; } }
                                 ^
```

After a `,` with no message it is *#assert: expected the message string, `;` or the end
of the line after `,`* (`#assert 1 == 1, junk`). A message that spans lines ends on its
last line. Through 6.7.16 the rest of the line was skipped unread up to its next `;`:
`#assert 1 == 1, "m" junk` compiled, a `}` after the message at module scope was taken,
and in an impl body the example above ate the method — the impl then ended at the
method's `}`, and every statement after it was silently never compiled. What the skipped
rest declares adds no error of its own (the refused-declaration rule): after
`#assert 1 == 1, "m" var z = 5;` a use of `z` — or of a `fn`, `struct` or enum member
declared there — stands down, the one error standing for it (6.7.17; it was *undefined
variable 'z'* at each use). A name the tail declares inside a fn body stands down in that
fn only.

```
enum Wire { HDR = 16; }
struct Hdr { magic; len; }
#assert sizeof(Hdr) == Wire.HDR, "Hdr must match the wire header";
```

## Project Structure

```
myproject/
  cyrius.cyml          manifest (package, build, deps)
  VERSION              version source of truth
  src/
    main.cyr           entry point
    lib.cyr            library entry (for libs)
    *.cyr              source modules
  tests/
    tcyr/              unit test suites — cyrius test scans here
      core.tcyr
      parse.tcyr
    scyr/              soak harnesses (v5.7.38) — cyrius soak runs after the built-in self-host loop
      alloc_pressure.scyr
    smcyr/             smoke harnesses (v5.7.38) — cyrius smoke (fail-fast quick-validation)
      compile_minimal.smcyr
  benches/             benchmarks — cyrius bench scans here
    bench_alloc.bcyr
  fuzz/                fuzz harnesses — cyrius fuzz scans here
    fuzz_parse.fcyr
  dist/                bundled distribution (cyrius distlib)
    myproject.cyr
  lib/                 resolved deps (created by cyrius deps)
  build/               compiled binaries (gitignored)
```

**Discovery roots** — a harness outside every root for its extension is silently ignored:
- `.tcyr` → `tests/` (`tests/tcyr/` is the convention)
- `.bcyr` → `benches/` or `tests/`
- `.fcyr` → `fuzz/` or `tests/`
- `.scyr` → `tests/scyr/` or `soak/`
- `.smcyr` → `tests/smcyr/` or `smoke/`

**Subfolders work (v6.5.7).** `cyrius test` / `bench` / `fuzz` walk their roots
**recursively**, and each also honours an explicit directory argument
(`cyrius bench benches/perf`). Before v6.5.7 the bench and fuzz walkers were flat, so
`benches/perf/core.bcyr` simply never ran *and the command reported success over it*; a
directory argument ran nothing, printed nothing and exited 0. A path that does not exist is
now refused rather than silently building a do-nothing program, and every `bench` / `fuzz` form
prints the `=== N passed, M failed ===` summary — their single-file form used not to, which made
it unscriptable. A bare `cyrius bench`, `cyrius fuzz` or `cyrius smoke` that finds nothing to run
exits 1 with `error: no benchmarks found (looked in benches/ and tests/, recursively)` (and the
fuzz / smoke equivalents), as a bare `cyrius test` does — ⚠ before 6.7.9 they printed "No … found"
and exited 0. `cyrius test <file>` prints the test's own output (its `N passed, M failed (T
total)` assert summary, not a `===` line) and its exit status is the test's: non-zero, with a
`FAIL:` line naming the file, when the test exits non-zero, dies of a signal, times out, or exits
0 with an assert summary that reports failures (or, when its source calls `assert_summary()`, with
none or one of 0 assertions). The `FAIL:` line says which: `(exit 3)`, `(killed by signal 11
SIGSEGV — …)`, `(timed out after …)`. The signal is read from the wait status, so a test that
EXITS with 232 or 139 says `(exit 232)` / `(exit 139)` (6.7.6 — any status over 128 used to be
called a signal: exit 232 was "killed by signal 104"); `cyrius test <file>`'s own exit status stays
the shell's `128 + signal` for a signal. The suite forms (bare, a directory, several operands) end
with an `N passed, M failed` tally of the files they ran.

**One test verb (6.7.6).** `cyrius test <file>` runs that file, `cyrius test <dir>` runs every
`.tcyr` under the directory (recursive — `cyrius test tests/tcyr/crossos`), several operands
may mix files and directories and each file runs once, and a bare `cyrius test` is unchanged.
A directory holding no `.tcyr` is a failure, by name. Until 6.7.6 `cyrius test <dir>` was
`error: not a file` and the directory walk was a second verb, `cyrius tests [dir]`; that
spelling was a deprecated alias from 6.7.6 and was removed at 6.7.12: `cyrius tests` is an
unknown command (rc 1) whose refusal names the replacement (`cyrius test <dir>`; a bare
`cyrius tests` was `cyrius test tests`).

## Manifest keys (`cyrius.cyml`)

Every key the docs, the `cyrius init` templates or the ecosystem use is declared once in the
CLI (`cbt/manifest.cyr`) with what reads it; `cyrius help manifest` prints that table and this
one mirrors it (`tests/gates/toolchain/manifest_key_inventory.sh` checks both against each
other and against what the ecosystem's manifests actually write). Status: **read** — something
reads it; **held** — recognised, deliberately not read yet, warned by name when present;
**dropped** — never read, warned by name when present; **info** — metadata for people and
package recipes, never changes a build. Synonyms are resolved in that one place: `[build] src`
is read only when `entry` is absent. (Before 6.6.17 `[build] test` and `[build] defines` were
declared by 41 and 3 manifests and read by nothing.)

**One precedence for every key: argument > environment > manifest > default.** An operand or
flag beats an environment variable, which beats the manifest, which beats the built-in default;
a key with no argument or environment channel (a `—` above) simply has no such rung. The whole
manifest is read (a manifest past 16 MiB is refused by name) and values are TOML: `"…"` with
escapes, `'…'` verbatim, `true`/`false`, arrays (multi-line, with comments); a CYML body after
a `---` line is prose, never configuration. Keys compare whole — `dev-stdlib` is not `stdlib`,
`test-only` is not `test` — and that holds in `[deps.NAME]` too, where `path` / `git` / `tag` /
`target` must be TOML strings (`tag = 'v1'` reads `v1`; a bare `tag = v1` is refused by name).
`target` is an architecture — `x86_64` (or `x86`), `aarch64` (or `arm64`), `riscv64` (6.8.2) — or a system —
`linux`, `windows`, `agnos`, `bare-metal` — or `cx` (6.8.2), and the dep resolves only for a build of it: the
selector's (`--riscv64`), else the host's own. A `--target=cx` build is for no architecture and no system, so it takes the
`cx` deps alone. Through 6.8.1 a riscv64 build took the `x86_64` deps, and a cx build those of its host.
`[deps] stdlib` is a leaf name or an array of leaf names; any other value (`5`, `[5]`, `true`, an
inline table) is refused by name by `cyrius deps`, its dry run, the auto resolve of `build` / `test`
and `cyrius lib sync`, before anything is written — no named dependency is vendored (6.7.20;
through 6.7.19 it read as no declaration — `lib sync` then synced the whole snapshot).

**A manifest that exists and cannot be read is refused by name, never read as "no manifest"
(6.7.20).** `cyrius.cyml` — or, when nothing stands at that name, the legacy `cyrius.toml` — that
the CLI cannot open or read stops every verb that reads a manifest with `error: cannot read
cyrius.cyml: <why>` and exit 1: permission denied (on the file, or on the project directory), a
directory by that name, a symlink to nothing or a symlink loop (`a symlink loop (errno 40)`, on
Windows too — Darwin's errno is 62), or a file past 16 MiB. The pin
redirect reads the manifest before any verb (it is how `[package] cyrius` picks the toolchain), so
in such a project every verb refuses — `--version` and `help` too — rather than run this CLI's own
toolchain. Only a name that does not exist at all (ENOENT, no symlink there) is "no manifest". A
dependency's manifest follows the same rule (named, and the resolve fails with no `cyrius.lock`
written; `deps --dry-run` and local mode too), and so does a `test.cyml` (below); `cyriusly use`
names it in the same words. Through 6.7.19
`chmod 000 cyrius.cyml` read as no manifest: `cyrius deps` said "no cyrius.cyml or cyrius.toml
found", `cyrius build` printed its usage, `cyrius test` compiled without the `[deps]` prepend,
`cyrius update` synced the whole snapshot (and, beside a `cyrius.toml`, replaced the unreadable
`cyrius.cyml` with it), and a dependency's own `[deps.X]` went unresolved in silence.

**A manifest that reads and cannot be parsed is refused by the pin redirect too (6.7.21).** A
value that never closes — an array, an inline table or a `"""` / `'''` string with no end, or a
quoted key that opens one — is named once (`error: cyrius.cyml:7: [x] k opens a value that never
closes (...)`) and every verb exits 1 before it runs, `--version`, `help` and a bare `cyrius`
included: the pin cannot be read, so no toolchain is chosen for it. The one exception is the text
coverage run, `cyrius coverage --programs <glob>` (or `--programs=<glob>`) with no `--exec`, which
still runs on such a manifest (6.7.10's decision: `[coverage] programs` keeps meaning text
coverage) and prints the line once beside its report. Through 6.7.20 `--version` / `version`,
`help` / `--help` / `-h`, `which`, `repl`, `clean` (it emptied `build/`), `install`, `fmt` /
`lint` / `vet` / `doc` / `deny` / `header` given a file, `init <name>` and a bare `cyrius` printed
the error and then ran with this CLI's own toolchain, exit 0 — the pin silently dropped
(`--version` printed its own version); the verbs that read the manifest themselves (`build`,
`test`, `deps`, …) already exited 1 at their own read, and now stop one step earlier, with the
same line once. `cyriusly use` and `cyriusly use <version>` refuse such a manifest the same way —
the CLI's line once, exit 1, nothing written — and so read the legacy `cyrius.toml` when nothing
stands at `cyrius.cyml`, as the CLI does (6.7.21's a24); through 6.7.20 `use` reported the pin
and `use <version>` rewrote it ("Pinned", exit 0) in a manifest that stayed unparsable. The
table and key that line names come from the manifest, so the CLI and cyriusly show any
non-printing byte in them as `\xNN` (6.7.21; printed raw, a `[x<ESC>[2J]` header cleared the
screen). Both cyriusly verbs also find `[package] cyrius` by the CLI's own rule (6.7.21): `use`
names the pin `cyrius` runs — a quoted `"cyrius"` key, an escaped pin, the legacy `cyrius.toml`'s
pin (`(pinned in cyrius.toml)`) — and never a `cyrius =` line inside a string, the CYML body or
another table, and `use <version>` rewrites exactly that key (a pin spread over several lines is
replaced whole). A project whose manifest is the legacy `cyrius.toml` is not rewritten: `cyrius
update` migrates it first.

**The environment is read whole, once (6.7.20).** Every variable the CLI honours is found wherever
it sits in the environment — through 6.7.19 a `CYRIUS_TEST_TIMEOUT`, `TMPDIR` or
`CYRIUS_NO_WARN_SHADOW_LIB` behind 32–64 KiB of other variables was silently ignored. Of
duplicate entries of a name the FIRST wins (as `cycc` and `getenv` read them), an empty value is
unset, and the on/off switches `CYRIUS_RESOLVED`, `CYRIUS_NO_WARN_SHADOW_LIB` and
`CYRIUS_REFRESH_RELEASED` are on only at exactly `1`.

`[build]` carries what used to be retyped on every CI line (6.6.17):

```toml
[build]
entry = "programs/smoke.cyr"
output = "build/sakshi-smoke"
defines = ["SAKSHI_SMOKE"]   # one `#define NAME` each; -D NAME / CYRIUS_DEFINES=A,B replace the list
                             # a value follows a space: "LEVEL 3", -D 'LEVEL 3'; a bare NAME is 0 in `#if`
dce = false                  # keep what nothing uses, as --no-dce and CYRIUS_DCE=0 do. True by default (6.8.6), for
                             # run / test / check and the others below too; --dce / CYRIUS_DCE=1 beat a false here
bounds = true                # the bounds-checked mode (6.7.8); --bounds / CYRIUS_BOUNDS=1, also for
                             # run / test / fuzz (CYRIUS_BOUNDS=0 turns it off); see The bounds-checked mode
fae = true                   # `cyrius build --agnos` writes a FAE file, agnos's own format, and not an ELF (6.8.6);
                             # nothing for another target; --fae / CYRIUS_FAE=1, --no-fae / CYRIUS_FAE=0
```

They configure every `cyrius build` in the project — a bare one AND `cyrius build <other source>
<out>` (sigil's fuzz loop builds each harness with `-D SIGIL_SMOKE` from its manifest); `-D` on
`run` stays a command-line choice, and the test scope has its own `[test] defines` (6.7.6, *Tests*
below). `CYRIUS_DCE` takes `1` or `0`; unset or
empty is no rung at all, and any other value (`CYRIUS_DCE=true`) is refused by name — cycc
itself reads every value but `1` as off, so it used to be a silent no.
`dce` is on unless something turns it off (6.8.6; until then it was off): a program carries only the functions, the
globals and the literals that it uses, and one note says what went (*Kernel Mode*'s *Dead code* has the details).
It is one key for every verb that compiles a program (6.8.6; through 6.8.5 `cyrius build` alone read it):
`run`, `test`, `bench`, `fuzz`, `check`, `smoke`, `soak`, `doctest`, `audit` and `coverage --exec` take the same value, so
the program that is tested is the one that is built. The compiler always gets it, as `CYRIUS_DCE=1` or `CYRIUS_DCE=0`.
`cyrius build --no-dce` turns it off over the variable and the key, as `--dce` turns it on; both together are refused.
`distlib`, `publish`, `package`, `lint` and `lsp` do not read the key: their compiler sees what the shell has. `self` and
`pulsar` build the toolchain itself, and take neither the key nor the variable.
`capacity` always compiles with it off: it measures the whole program, and keeps no image. Its note on dead code says how
many bytes of the meter are dead (`N unreachable fns (B bytes, counted above; ..)`).
`[build] test` (a file, a directory, or a list of either; since 6.7.6 the older spelling of
`[test] files`, which is what `cyrius init` writes) is what a bare `cyrius test` runs FIRST,
before every `.tcyr` under `tests/`; a file both
name runs once, and a declared path that does not exist is a named failure. Before 6.6.17
nothing read the key, so a declared `src/test.cyr` never ran — 41 manifests declared one.
`[build] test_standalone = true` (6.7.6) makes `cyrius test` — every form, and `cyrius audit`'s
test sweep — compile each test with only the includes the file itself writes: no `[deps] stdlib`
prepend. It is for a project whose tests are self-contained, the way cycc compiles a file fed to
it directly: there, a test that defines a fn some prepended stdlib module also defines (this
repo's tests that define `fn run()`, against `lib/process.cyr`'s `fn run(cmd, arg1, arg2)`) is a
duplicate-fn error under the prepend and compiles fine without it. Absent or `false` changes
nothing; `[embed]`, `[build] modules` and defines still apply. A
mistyped value (`dce = "yes"`) is refused by name. Every define, from `-D`, `CYRIUS_DEFINES`,
`[build] defines` and `[test] defines` alike, is one `#define` line, so it must be a name
(`[A-Za-z_][A-Za-z0-9_]*`), alone or followed by a space and a value, or a macro
(`-D 'SQ(x) ((x)*(x))'`): an empty one, one holding a control character (a newline would start a new
source line in the compiled unit) and one that is no name (`AA;`, `9X`, `-D AA,BB`) are refused by
name. Through 6.7.21 `-D` checked nothing and no source checked the name. `-D NAME=VALUE` (and
`-DNAME=VALUE`) is a **warning**: it defines a name spelled `NAME=VALUE`, not `NAME`, as it always
has, and the warning gives the spelling that sets a value. `[build] target` is **held**
(pass `--target` / `--aarch64` / `--riscv64` / `--win` / `--agnos`), `[build] features` is **dropped** (features
are `[features]` + `--features`), and a key the vocabulary does not know — a typo — is warned
by name instead of being silently inert; a declared synonym (`src`) is not unknown.
`[build] strict = true` (a bool), like `cyrius build --strict`, hands cycc `--strict`: one public
fn defined in **two files** is then an error naming both (*Visibility* below has the rule; by
default it is a warning and the last definition wins). It makes some other warnings errors too, each
named where the guide has it (a `case` with no body in front of another: *Switch*). The argument
beats the manifest (`strict = false` with `--strict` is strict); there is no environment channel.
(6.7.19, the user's D6. From 6.6.17 through 6.7.18 the key was **held** and warned when present: cycc's
`--strict` had done nothing since 6.3.2.)

**The toolchain pin.** cycc compares `[package] cyrius = "X.Y.Z"` in the working directory's
`cyrius.cyml` with its own version on every compile: a drifted pin warns (`warning: cyrius.cyml
pins 0.0.1 but cycc is 6.7.12 — toolchain drift …`; `CYRIUS_NO_WARN_PIN_DRIFT=1` silences it), and
`cyrius build --strict-pin` (`CYRIUS_STRICT_PIN=1`) makes it an error — rc 1, nothing written — so
a CI build fails on drift. Since 6.7.12 that holds for every host's compiler: through 6.7.11 the
check was Linux-only, so cycc.exe and both macOS compilers built a drifted pin with no message and
`--strict-pin` passed there.

`cyrius build --print-config [<source> [<output>]]` resolves the configuration and prints each
value with the rung it came from, then exits 0 — it builds nothing and resolves no deps:

```
$ cyrius build --print-config
cyrius build configuration (argument > environment > manifest > default)
  manifest: cyrius.cyml
  build.entry = "src/main.cyr"  (manifest: [build] src)
  build.output = "build/hisab"  (manifest: [build] output)
  build.dce = false  (environment: CYRIUS_DCE)
  build.strict = false  (default)
  build.defines = []  (default)
  ...
```

| Section | Key | Status | Synonyms | Environment | Argument | Read by |
|---|---|---|---|---|---|---|
| `[package]` | `name` | read | — | — | — | bundle name (cyrius distlib); the cyrius-source-repo check |
| `[package]` | `version` | read | — | — | — | CYRIUS_PKG_VERSION (`${file:PATH}` expands) |
| `[package]` | `cyrius` | read | — | — | — | the toolchain pin: re-exec into `versions/<v>`, its stdlib |
| `[package]` | `description` | info | — | — | — | people and package recipes |
| `[package]` | `license` | info | — | — | — | people and package recipes |
| `[package]` | `language` | info | — | — | — | people and package recipes |
| `[package]` | `repository` | info | — | — | — | people and package recipes |
| `[build]` | `entry` | read | `src` | — | `<source>` | cyrius build, cyrius package: the source |
| `[build]` | `output` | read | — | — | `<output>` | cyrius build, cyrius package: the output (a default) |
| `[build]` | `test` | read | — | — | `<path>...` | bare cyrius test: these (file / dir / list), then tests/ (read when [test] files is absent) |
| `[build]` | `test_standalone` | read | — | — | — | cyrius test: each test compiles standalone, its own includes only (no [deps] stdlib prepend; bool) |
| `[build]` | `modules` | read | — | — | — | every compile: these files prepended before the entry |
| `[build]` | `dce` | read | — | `CYRIUS_DCE` | `--dce/--no-dce` | every compile but those of capacity, distlib, lint, lsp, package, publish, pulsar and self: the functions, globals and literals nothing uses are left out (bool, true by default) |
| `[build]` | `bounds` | read | — | `CYRIUS_BOUNDS` | `--bounds` | build / run / test / fuzz: the bounds-checked mode (bool); an entry file's #bounds line is the lowest rung |
| `[build]` | `strict` | read | — | — | `--strict` | cyrius build: cycc --strict, one public fn defined in two files is an error, and some warnings are errors, such as a case with no body or a field declared twice (bool) |
| `[build]` | `defines` | read | — | `CYRIUS_DEFINES` | `-D` | cyrius build: one #define per name |
| `[build]` | `fae` | read | — | `CYRIUS_FAE` | `--fae/--no-fae` | cyrius build --agnos: the program is a FAE file, agnos's own format, and not an ELF (bool) |
| `[build]` | `target` | held | — | — | — | pass --target / --aarch64 / --riscv64 / --win / --agnos on the command line |
| `[build]` | `features` | dropped | — | — | — | features are [features] + --features |
| `[coverage]` | `programs` | read | — | — | `--programs` | cyrius coverage: RUN programs in the corpus (globs) |
| `[coverage]` | `exec` | read | — | — | `--exec` | cyrius coverage --exec: RUN programs built instrumented and run; the fns they enter are counted (globs) |
| `[sections]` | `base` | read | — | — | — | bare-metal builds: the image load base |
| `[embed]` | `*` | read | — | — | — | every compile: the file's bytes as NAME() / NAME_len(), prepended before the entry |
| `[test]` | `files` | read | — | — | `<path>...` | bare cyrius test: these (file / dir / list) first, then tests/ ([build] test is the older spelling) |
| `[test]` | `modules` | read | — | — | — | test / bench / fuzz compiles only: these files prepended before the entry |
| `[test]` | `defines` | read | — | `CYRIUS_DEFINES` | `-D` | test / bench / fuzz compiles only: one #define per name |
| `[test]` | `timeout` | read | — | `CYRIUS_TEST_TIMEOUT` | `--timeout` | test / bench / fuzz: seconds each may run (0 = no deadline; default 300) |
| `[test]` | `stdlib` | read | — | — | — | cyrius deps vendors them into lib/; prepended to test / bench / fuzz compiles only (never a build, never a dist sidecar) |
| `[test.embed]` | `*` | read | — | — | — | test / bench / fuzz compiles only: as [embed] (NAME() / NAME_len()) |
| `[deps]` | `stdlib` | read | — | — | — | cyrius deps: stdlib leaves vendored into lib/ and auto-prepended |
| `[deps.*]` | `git` | read | — | — | — | cyrius deps: the repository to clone |
| `[deps.*]` | `tag` | read | — | — | — | cyrius deps: the tag to check out |
| `[deps.*]` | `path` | read | — | `CYRIUS_LOCAL` | `--local` | cyrius deps: beside git/tag a dev override, read only in local mode; alone, the dep's source |
| `[deps.*]` | `modules` | read | — | — | — | cyrius deps: the files to vendor |
| `[deps.*]` | `modular` | read | — | — | — | cyrius deps: sub-modules from `dist/<name>/` |
| `[deps.*]` | `requires` | read | — | — | — | cyrius deps: stdlib leaves the dep needs in scope |
| `[deps.*]` | `optional` | read | — | — | `--features` | cyrius deps: resolve only when a feature names it |
| `[deps.*]` | `target` | read | — | — | `--target` | cyrius deps: resolve only for a matching target |
| `[deps.*]` | `scope` | read | — | — | — | "test": resolved by every resolve, prepended to test / bench / fuzz compiles only; a dependency's own are never walked |
| `[lib]` | `modules` | read | — | — | — | cyrius distlib: the base bundle |
| `[lib.*]` | `modules` | read | — | — | `<profile>` | `cyrius distlib <profile>` |
| `[lib]` | `embed` | read | — | — | — | cyrius distlib: the [embed] entries the base bundle carries |
| `[lib.*]` | `embed` | read | — | — | `<profile>` | `cyrius distlib <profile>`: the [embed] entries this bundle carries |
| `[features]` | `default` | read | — | — | `--no-default-features` | cyrius deps: features on by default |
| `[features]` | `*` | read | — | — | `--features` | cyrius deps: a feature and the optional deps it turns on |
| `[groups]` | `*` | read | — | — | — | cyrius deps: a named group of stdlib leaves |
| `[release]` | `bins` | read | — | — | — | release.yml, install.sh, cyrius pulsar |
| `[release]` | `cross_bins` | read | — | — | — | release.yml, install.sh, cyrius pulsar |
| `[release]` | `scripts` | read | — | — | — | release.yml, install.sh, scripts/release-scripts.sh |
| `[lsp]` | `skip` | read | — | — | — | cyrius-lsp: files it never compiles (paths from the project root) |

A `[features]` entry's members are optional-dep names and other features, expanded to the end; a
member that names its OWN feature is the dependency of that name, so `ranga = ["ranga", "mabda"]`
beside an optional `[deps.ranga]` turns on ranga and mabda (6.7.20 — through 6.7.19 the
self-member was read as a cycle and dropped, with no message). Any other cycle (`a = ["b"]`,
`b = ["a"]`) ends without adding anything. `--features ranga` naming an optional dep that has no
`[features]` entry turns it on (the implicit feature).

A `[groups]` entry's members are stdlib leaves and other groups, expanded to the end wherever a
group is named (`[deps] stdlib`, read alike by `cyrius deps`, `cyrius lib sync` and `cyrius
update`; a `[deps.NAME] requires`). A member that names its OWN group is
the stdlib leaf of that name when the stdlib holds one — a `<name>.cyr`, or a directory family
such as `unicode` — so `fmt = ["fmt", "string"]` with `stdlib = ["fmt"]` vendors fmt and string
(6.7.20 — through 6.7.19 the self-member was skipped as a cycle and fmt was never vendored). With
no leaf of that name (`std = ["std", "fmt"]`) it is a cycle and adds nothing (that group is fmt),
as does any other group cycle (`g1 = ["g2"]`, `g2 = ["g1"]`).

`[lsp] skip` (6.7.16) lists files `cyrius-lsp` never compiles for diagnostics, as paths from the
project root — a `.cyr` that is not cycc input, such as this repo's `bootstrap/cybs.cyr` (assembly
for the seed's `bootstrap/asm`), which the server otherwise checked and covered in false errors, or
one only another compiler builds, such as this repo's `src/main_aarch64_native.cyr` (built by the
aarch64 compiler, raw: an x86_64 check with the `[deps]` prepend reads its `SYS_*` numbers as
conflicts and publishes false warnings on the shared files it includes). The
server reads it as `cyrius build --print-config` prints it (`lsp.skip = [...]`), so the CLI's own
manifest reader is the only parser; see `docs/guides/editor-integration.md` for how the server picks
the unit each other file is checked through.

## Embedding data files: `[embed]`

`[embed]` (6.6.19) puts a file's bytes into the program, so a binary can answer from data baked
into it — presets, a font, a dictionary, a web page — with no generator script and no generated
`.cyr` to keep in sync:

```toml
[embed]
PRESET_LEAN = "presets/quality-lean.json"
FACE = "assets/face.ttf"
```

```cyrius
syscall(1, 1, PRESET_LEAN(), PRESET_LEAN_len());   # the bytes, then their count
```

Each entry `NAME = "path"` gives every compile two functions: `NAME()` returns a pointer to the
file's bytes and `NAME_len()` their count. The bytes are exact — binary is fine, NULs included —
and are followed by one NUL, so a text file can be used as a C string as long as it holds no NUL
of its own. The file is read when the build runs, so an edited data file is in the next build;
there is nothing to regenerate and nothing to go stale.

**How it works.** cbt generates, ahead of your entry file, one module per entry —
`fn NAME(): i64 { return "…"; }` and `fn NAME_len(): i64 { return N; }` — with the bytes escaped
(printable ASCII as itself except `"` and `\`, every other byte as `\xHH`), so each literal is one
pure-ASCII source line that no preprocessor rule can see into. The module is line-neutral: an
error on line 3 of your entry still reports `<source>:3`. It is a **function, not a `var`**: a
top-level `var X = "…";` is a store that runs when the top-level code does (after the program, in
an x86 `kernel;` build), while a function's literal is a static address from the first
instruction.

**The rules** — every refusal names `cyrius.cyml [embed] NAME` and the reason:

- `NAME` is an identifier (`[A-Za-z_][A-Za-z0-9_]*`, at most 64 characters) and not a reserved
  word (`match`, `syscall`, `sizeof`, `load8`, …): it becomes `fn NAME()`. `X` and `X_len` cannot
  both be declared, and a name may appear once. A `NAME` or `NAME_len` that is already declared —
  by `[build] entry` or `[build] modules`, by a `.cyr` under `src/` or `lib/`, or by any leaf of the
  pinned stdlib snapshot, whether the program includes it or not — is refused (`[embed] vec` is,
  because of `vec_len`): left to "the last definition wins", the stdlib would silently win in your
  build, and the embed would silently replace the stdlib function in every consumer of a bundle that
  carries it. A function, a variable and an enum member count, and so do a `const` and the name of a
  `struct`, `union` or `enum`: the accessor would replace neither, but the name would mean two things
  (a leaf's since 6.7.23, the user's decision D16, 2026-12-19). The names compared
  are the ones the compiler registers (6.7.22, the user's decision f4, 2026-12-18): below
  `mod net;`, `fn blob` is `net_blob`, so `blob` is free and `net_blob` is refused; a method is
  `S_m` (`S_Tr_m` too when it is trait `Tr`'s, a default body the same), and a `#derive` declares
  `S_x`, `S_set_x`, `S_to_json` and its other functions. The bare name a `use net.blob;` binds is
  compared too, so `blob` is refused beside it: a function of that name takes it from the alias.
  The one leaf not counted is the project's own fold — the snapshot leaf named for its `[package]
  name`, which declares `NAME` because this `[embed]` generated it (sankoch building sankoch, 6.7.6).
- The path is relative to the project and stays inside it: no leading `/`, no `\`, no `:` (a
  drive, or an NTFS stream such as `.git::$INDEX_ALLOCATION`), no `..`, no control character, no
  8.3 short-name component (`~` and a digit, as in `GIT~1`), no code point HFS+ ignores (U+200C–200F,
  U+202A–202E, U+206A–206F, U+FEFF), no `.git` component (in any case), and the file has a single
  hard link. **No symlink anywhere
  on the path** — `[embed]` is the one key that copies a file into a built artifact, and a link
  committed into an untrusted checkout could ship any file on the build machine inside a release
  binary. The file must exist and be a regular file; it is opened once and the bytes the build
  embeds are the bytes that were checked. The open itself refuses a link too, so a directory
  swapped for one after the check (a second writer racing the build) is not followed: on Linux
  and macOS it walks the path from a handle on the project root, never following a link; on
  Windows, which has no such walk, the opened file's final path must lie inside the project
  root's, so a junction or directory link leading outside is refused (6.7.12 — Windows and Apple
  Silicon followed one). `${file:}` reads through the same open.
- One path string per entry. A `{ dir, glob, prefix }` set, an array or an `[embed.X]` section is
  refused: list each file (an order that depends on a directory listing is a trap).
- **Size.** Every string literal lives in cycc's string pool, 2 MiB (2,097,152 bytes, NUL
  terminators included). One file may be at most 2,097,150 bytes and all embeds together at most
  2,097,151 (each plus its NUL); past that the build is refused with every entry's size listed.
  The pool is **shared with the program's own strings** — the stdlib's, the `[package] version`,
  your own — so real embeds should stay well under it. Anything larger (a 40 MB asset) is not an
  embed: read it at run time.

**What it costs.** A program that the CLI builds carries the embeds that it calls, and no other: an embed
nothing calls goes with the rest of the dead code (6.8.6, by default; with `CYRIUS_DCE=1` since 6.7.21).
With `dce = false` or `--no-dce`, and in what `cyrius package` or `cycc` alone compiles, every program and
every test binary of the project carries every embed. The 2 MiB of the string pool count all of them
either way.

**Bundles.** `cyrius distlib` carries only the embeds a bundle names: `[lib] embed = ["NAME"]`
for the base bundle, `[lib.PROFILE] embed` for a profile, nothing by default. A profile may be
embed-only (`[lib.face]` with `embed = ["FACE"]` and no modules is a bundle of the bytes). A
bundle module that calls an embed the bundle does not carry is refused by name — unless a profile
calls an embed its base bundle carries (6.8.0): `[lib] embed` puts it in `dist/<pkg>.cyr`, which a
consumer lists first, so the profile passes and one line, indented two spaces, names the carrier:
`dist/<pkg>-<P>.cyr calls D_len(), the accessor of [embed] D: the base bundle dist/<pkg>.cyr carries it
([lib] embed), as a consumer lists them`. Through 6.7.24 it was refused, advising `[lib.P] embed`;
listing it there as well puts the bytes in both bundles, and a consumer of both warns `duplicate fn
'D'`. A profile that does not compile alone is checked behind its base bundle, where the base's
accessors are defined (see *A profile on its base bundle* below).
`cyrius distlib --check` names a bundle STALE once its data file changes — so a committed bundle
gets the freshness check a generator script never had. `--modular` writes each carried embed as
its own `embed_<NAME>` sub-module.

`cyrius-lsp` checks a project file with `cyrius check --with-deps`, which prepends the `[embed]`
modules as every compile does, so its diagnostics know `NAME()`.

## Tests: `[test]`, `scope = "test"`, `test.cyml` (6.7.6)

Test-only configuration has its own section, and it reaches the **test scope** — the compiles of
`cyrius test`, `cyrius bench` and `cyrius fuzz` (and `cyrius audit`'s test / bench sweep) — and
nothing else: `cyrius build`, `run`, `distlib` and `package` never see it. A manifest without it
behaves exactly as before.

```toml
[test]
files   = ["src/test.cyr"]                 # what a bare `cyrius test` runs first, then tests/
stdlib  = ["assert", "bench"]              # stdlib leaves for the test scope only
modules = ["tests/support/fixtures.cyr"]   # prepended after [build] modules, test scope only
defines = ["TESTING"]                      # one `#define NAME` each, test scope only
timeout = 300                              # seconds per unit; 0 = no deadline

[test.embed]
GOLDEN = "tests/data/golden.bin"           # the [embed] rules, test scope only

[deps.mockpeer]
git     = "https://github.com/MacCracken/mockpeer"
tag     = "0.3.1"
modules = ["dist/mockpeer.cyr"]
scope   = "test"                           # resolved and pinned like any dep; test scope only
```

- **`files`** is what a bare `cyrius test` runs before every `.tcyr` under `tests/` (a file, a
  directory, or a list of either). `[build] test` is its older spelling and is read
  when `[test] files` is absent; with both, `[test] files` is read and `[build] test` is warned
  by name.
- **`stdlib`** leaves are vendored into `lib/` and locked by EVERY resolve, whichever verb ran it,
  so `lib/` and `cyrius.lock` are one function of the manifest — a build and a test never take
  turns rewriting the lock. Only the test scope prepends them (after the `[deps]` prepend). So a
  production binary no longer carries `assert` / `bench` (a hello world, measured at 6.7.6:
  111,456 B with them in `[deps] stdlib`, 98,280 B with them here), and a published `dist/<pkg>.deps` sidecar never
  names them (the sidecar is compile-verified from the bundle alone since 6.6.18; measured on the
  12 fold repos' bundles, their sidecars are byte-identical either way). `cyrius init` writes
  `assert` / `bench` here. A manifest whose only dependency is a test leaf still resolves.
- **`modules`** are prepended after `[build] modules`; one that cannot be read is named and the
  unit fails, not compiled.
- **`defines`**: `-D` beats `CYRIUS_DEFINES`, which beats `[test] defines` — each REPLACES the
  list, as on `cyrius build`. `cyrius fuzz` harnesses still get `[build] defines` too (since
  6.6.18), ahead of `[test] defines`; `[build] defines` do not reach `test` or `bench`.
- **`timeout`**: `--timeout N` > `CYRIUS_TEST_TIMEOUT` > `[test] timeout` > 300 s; `0` turns the
  deadline off. A unit past it is killed with its whole process tree and named.
- **`[test.embed]`** follows every `[embed]` rule (below). Its NAMEs must differ from
  `[embed]`'s (and from an enclosing level's `[test.embed]`), and a clash names the table that
  has the NAME: `cyrius.cyml [test.embed] PROD: is declared twice — cyrius.cyml [embed] declares
  it too (a test unit compiles both)`. The check against the stdlib and the project's sources
  runs after the dependency resolve, as `[embed]`'s does.
- **`scope = "test"`** on a `[deps.NAME]` is the one scope there is (any other value is refused
  by name). The dep is cloned, vendored and commit-pinned by every resolve, but resolved AFTER every
  production dependency — so a name both sides reach is the production one (a production dep's
  `leaf@v1` beats the root's test-scope `leaf@v2`, and the diamond notice names the v2 not used)
  — and its modules and their own dependencies are prepended to the test scope only. A
  dependency's own `scope = "test"` entries are its own test business: a consumer never walks
  them. `deps -v` and `deps --dry-run` mark the project's `[test scope]`; `--locked` covers them.
- `--no-deps` and `[build] test_standalone = true` drop the test scope's `stdlib` and
  `scope = "test"` prepends along with `[deps]`'s; `modules`, `defines` and the embeds still apply.

**`test.cyml` — a directory's own `[test]`.** A `test.cyml` beside a project's tests holds `[test]`
keys (`stdlib`, `modules`, `defines`, `timeout`) and `[test.embed]`, and applies to every
test-scope unit under its directory:

```toml
# tests/net/test.cyml
[test]
stdlib  = ["net"]
defines = ["NET_TESTS"]
timeout = 60

[test.embed]
CAPTURE = "capture.bin"        # tests/net/capture.bin — paths are relative to this directory
```

- Each level APPENDS to the lists above it — `cyrius.cyml`'s `[test]`, then `./test.cyml`,
  `tests/test.cyml`, `tests/net/test.cyml` — and an inner `timeout` REPLACES the outer one.
- It carries **no pin and no dependencies**: `[package]`, `[deps]`, `[build]` or any other table
  is refused by name, and so is `[test] files` (what a bare `cyrius test` runs is the project's).
  So there is nothing in it to drift from the project — the job per-test sub-manifests with their
  own pins (kept equal to the root's by a script) used to do. A `[test]` key nothing reads is
  warned by name.
- `cyrius deps` (every resolve) vendors the `stdlib` leaves of the `test.cyml` beside
  `cyrius.cyml`, of every one under `tests/`, `benches/` and `fuzz/`, and of those on the way to
  `[test] files`. A `test.cyml` elsewhere still applies when its unit runs; a leaf it names that
  the resolve did not vendor is named. A directory the resolve cannot list is warned by name, and so
  is a `test.cyml` it cannot read (6.7.20); a unit under an unreadable `test.cyml` fails by name
  (`error: cannot read tests/net/test.cyml: <why>`) instead of running without its `[test]`.
- However the unit is spelt, it is one directory and one chain: `tests/net/x.tcyr`,
  `./tests/./net/x.tcyr`, the absolute `<project>/tests/net/x.tcyr` and, on Windows,
  `tests\net\x.tcyr` all read `tests/net/test.cyml` and the levels above it, each once. An absolute
  path is matched to the working directory by identity (6.7.12), so under a symlinked working
  directory the logical `$PWD/tests/net/x.tcyr` and the physical spelling are the same unit.
- A unit outside the project (an absolute path elsewhere, a `..`; on Windows a drive-relative
  `C:x…` or a rooted `\…` path) gets `cyrius.cyml`'s `[test]` only. On Windows a drive-rooted
  `C:\proj\tests\net\x.tcyr` (or `c:/proj/…`) inside the working directory is the project's own
  unit (6.7.12; until then every drive-qualified path counted as outside).

**At run time** each unit gets `CYRIUS_TEST_FILE` (the unit) and `CYRIUS_TEST_DIR` (its
directory) in its environment — absolute, Windows included since 6.7.12 — so a test finds data
beside itself whatever the cwd. Compile-time fixtures are `[test] modules` and `[test.embed]`.

**The exit code is the contract.** `cyrius test` — a file, a directory, several operands, or bare
— exits non-zero on any failing test (an assertion, a signal, a timeout, an assert summary that
reports a failure, an output that could not be captured or echoed whole), any compile failure
(of a test, of a refused `[test]` value, of the dependency resolve), and when it finds no tests
at all; 0 exactly when every test it found passed or was a SKIP (6.7.21). A CI step is one line,
`cyrius test` or `cyrius test tests/net`, under `set -e`: no loop over files, no grep of the
summary. An operand that does not exist — any of them, `cyrius test a.tcyr missing.tcyr` too — is
refused by name BEFORE the dependency resolve (no clone, no `lib/`, no lock written), as for `run`,
`bench`, `fuzz` and `build`. `test`, `run`, `bench` and `fuzz` take `--no-deps`, `--no-lock`,
`--locked` and `--local` as `cyrius build` does; `test`, `bench` and `fuzz` take `--timeout N`.

## Build Tool & Dependencies

```sh
# cyrius.cyml declares deps — build auto-resolves them
cyrius build src/main.cyr build/myapp   # resolves deps + compiles
cyrius deps                              # manually resolve deps
cyrius deps -v                           # ...and list where each dependency came from (6.7.6)
cyrius deps --dry-run                    # each dependency and where it WOULD come from; writes nothing
cyrius deps --locked                     # CI: resolve the tags, compare with lib/ + cyrius.lock, write nothing
CYRIUS_LOCAL=1 cyrius build              # build each [deps.X] `path` override (sibling checkouts); lib/ + lock untouched
cyrius update                            # lib sync from the pin, re-fetch untagged deps, list newer tags, re-resolve (never edits cyrius.cyml)
cyrius update --full                     # ...with the whole pinned snapshot in lib/ (as lib sync --full)
cyrius build -v src/main.cyr build/myapp # verbose (shows compiler, binary size)
cyrius test tests/test.tcyr             # resolve deps + compile + run
cyrius test                              # [test] files first (6.6.17; [build] test is the older spelling), then every .tcyr under tests/, each once
cyrius test --timeout 60 --no-deps       # 6.7.6: a deadline per test; no [deps] / test-scope prepend
cyrius test a.tcyr b.tcyr -D FEATURE     # 1..N files; -D/-DNAME reaches test/run/bench/fuzz/check too (v6.6.5)
cyrius test tests/tcyr/crossos           # a directory: every .tcyr under it, recursive (6.7.6)
cyrius run src/main.cyr host 443         # compile + run; everything AFTER the source is the program's argv (v6.6.5)
cyrius run --riscv64 src/main.cyr        # for riscv64 (6.8.2) or --aarch64, under /usr/bin/qemu-<arch> (or qemu-<arch>-static); test, bench, fuzz, smoke, doctest too
cyrius run --target=cx src/main.cyr host 443   # compiled to cx bytecode and run in cxvm (6.8.2); test, bench, fuzz, smoke, doctest, check too
cyrius run prog.cyx host 443             # run cx bytecode in cxvm: its arguments and stdin are the program's (6.8.2)
cyrius lint|fmt|doc a.cyr b.cyr          # 1..N files, every one processed (v6.6.5)
cyrius bench [path|dir]                  # discover + run *.bcyr (recursive; v6.5.7)
cyrius fuzz [path|dir]                   # discover + run *.fcyr harnesses (recursive; v6.5.7)
cyrius fuzz --poison [path|dir]          # poisoning allocators + redzones; an overwrite exits 86 (6.6.18)
cyrius fuzz --poison=ab [path|dir]       # also run each harness at fill 0xA5 and 0x5A; outputs must match (6.6.18)
cyrius self                              # self-host check: compile THIS HOST's compiler fork twice, cmp (v6.6.6)
cyrius soak [N]                          # N-iter built-in self-host + tests/scyr/*.scyr (v5.7.38)
cyrius smoke                             # tests/smcyr/*.smcyr fail-fast (v5.7.38)
cyrius distlib [profile]                 # bundle src/ modules into dist/{name}.cyr
cyrius distlib --all                     # regenerate the base bundle AND every [lib.X] profile (v6.5.8)
cyrius distlib --check                   # verify bundles are current — compares BYTES, writes nothing (v6.5.8)
cyrius coverage [--full] [--min <pct>]   # reference coverage of src/ (--min 0..100 gates CI; -v or a failed --min names the misses, 6.6.8; `main` is not counted, 6.6.11)
cyrius coverage --programs 'programs/*_test.cyr' --per-entry   # RUN programs join the corpus (6.6.17); which entry references which fn
cyrius coverage --exec='programs/*_test.cyr' [--min <pct>]     # EXECUTION coverage (6.7.10): every .tcyr + these programs built instrumented and run; --min gates the executed %
cyrius capacity [--check] [src]          # report compiler capacity / CI gate; no arg = THIS HOST's fork (v6.6.6)
cyrius pulsar                            # x86-64 LINUX ONLY: rebuild cycc + cross bins + tools, then install
cyrius lsp                               # build + install cyrius-lsp into ~/.cyrius/bin/
```

> ⚠ **`self` and `soak` compile the fork that belongs to the host they run on** — not
> `src/main.cyr`. That file is the x86-64 **Linux** fork; it is valid cyrius everywhere, so on
> aarch64 or macOS it compiles into a host-native binary carrying the x86 backend, and the
> self-host verdict is then about a compiler nobody ships (measured at 6.6.6: `FAIL: cycc!=cycc`
> on pi for a compiler that self-hosts, `Killed: 9` on ecb). `_self_host_src()` (`cbt/build.cyr`)
> owns the host → fork mapping — `main.cyr` / `main_aarch64_native.cyr` / `main_riscv64.cyr` (6.8.2) /
> `main_aarch64_macho.cyr` / `main_x86_macho.cyr` / `main_win.cyr` — and a missing fork is
> refused by name rather than substituted. `soak` RUNS the compiler it builds, so a selector of another
> target (`cyrius soak --aarch64` on x86_64, `--target=cx` on every host) is refused by name before anything
> compiles (6.8.2; it failed every iteration, naming the self-host, or looped over this host's compiler). Pinned by
> `tests/gates/toolchain/self_host_src_per_target.sh`. See CHANGELOG [6.6.6] [6.8.2].
>
> ⚠ **`capacity` with no argument asks the same question** (v6.6.6). It used to default to
> the bare literal `src/main.cyr`, so inside a cyrius checkout on ARM or macOS it metered a
> compiler that host does not build and reported its table occupancy as the local one's —
> and `capacity --check`'s whole job is to warn before a cap bites. It now takes the host's
> fork first (`_capacity_default_src`, `cbt/build.cyr`) and falls back to `src/main.cyr` /
> `src/lib.cyr`, which is what a *non*-cyrius project — no per-target fork — has. Pinned by
> `tests/gates/toolchain/capacity_meters_host_fork.sh`.
>
> ⚠ **`capacity` reports on every host** (6.7.20). The meter it reads (`CYRIUS_STATS=1`: each
> table's use against the cap that refuses it, and code size against this target's code region)
> was printed by the x86-64 Linux and Windows compilers only, so on macOS, aarch64 Linux and cx
> `cyrius capacity` said `no stats output from compiler`; every compiler prints it now. The meter, and the warning
> a compile gives when a table nears its cap (`warning: string_data at 86%`), count what the program filled, with
> `CYRIUS_DCE=1` too (6.8.6; both read the tables after the dead code had gone, so no warning came). And the
> CLI runs the compiler by its path, so a toolchain home with a space in it
> (`/Users/Jane Doe/.cyrius`) no longer fails with "compile failed — no capacity numbers".
>
> ⚠ **`pulsar` is an x86-64-Linux-HOST verb and now says so** (v6.6.6). It rebuilds the
> *tracked* x86-64 Linux `build/cycc` from `src/main.cyr` and then the x86-hosted cross
> compilers from it, so every stage execs an x86-64 Linux ELF. On ecb / ach / pi it used to
> die on that exec with `error: cycc compile failed` — a message about the compiler for a
> problem that is about the verb; it now refuses by name, before printing any progress, and
> names the fork this host's compiler IS built from. Since 6.8.4 it also names the command that builds
> it, the installed compiler over that fork (it was `./build/cycc`, which does not start there), and
> `self` and `soak` refuse the same way in a cyrius checkout whose `build/cycc` is the tracked x86-64
> one: `"/home/you/.cyrius/bin/cycc" < src/main_riscv64.cyr > cycc.new` (the line for Apple Silicon signs
> the file too, for an unsigned program is killed there). With that file, executable, in the place of
> `build/cycc` (on Windows beside it, as `build/cycc.exe`), both check this machine's compiler. Pinned by
> `tests/gates/toolchain/pulsar_is_x86_linux_host_verb.sh`.
>
> ⚠ **The CLI's self-builds ignore the compile-mode switches** (6.7.11). `pulsar` (every stage,
> the tool builds and the install step) and the cx arc's on-demand `build/cycc_cx` / `build/cxvm`
> builds run without `CYRIUS_POISON`, `CYRIUS_BOUNDS`, `CYRIUS_COVERAGE` and
> `CYRIUS_COVERAGE_FILE`, as the self-build scripts do: an exported `CYRIUS_POISON=1` used to make
> `pulsar` rebuild — and install — a poison-mode `build/cycc`. Since 6.7.12 the self-host
> verifiers do too: both steps of `cyrius self` and of each `cyrius soak` iteration build the
> default compiler, so an exported `CYRIUS_POISON=1` no longer turns their verdict into one about
> two poison-mode compilers. Your own compiles still see them (`cyrius build --target=cx x.cyr`
> hands them to `cycc_cx` for `x.cyr`, and `soak`'s test suite and `.scyr` harnesses compile
> with them). Since 6.7.20 the list is six: `CYRIUS_DCE` and `CYRIUS_PIE` too (an exported one
> rebuilt and installed a compacted or position-independent `build/cycc`), here and in every
> self-build script. Pinned by `tests/gates/toolchain/cbt_self_builds_scrub_env.sh` and
> `tests/gates/frontend/bounds_mode_checked.sh` (row E4).
>
> ⚠ **The `cyrius` CLI ships DCE-compacted on every system** (x86_64 Linux since 6.7.20; aarch64 Linux,
> riscv64 Linux and arm64 macOS since 6.8.4; Intel macOS and Windows since 6.8.6). The release archives,
> `scripts/install.sh` (a source install and `--refresh-only`), `cyrius pulsar` and `cyriusly setup` build
> `cbt/cyrius.cyr` with `CYRIUS_DCE=1`, which drops the about 380 stdlib fns that the CLI never reaches: 64 KB of code on
> x86_64 (95 KB on Windows), 80 KB on aarch64, 136 KB on riscv64. Every other tool is built without it. Pinned by
> `tests/gates/toolchain/cli_ships_dce.sh`.

> ⚠ **`fmt`: a continuation line is canonical at 2, accepted at 4** (the 2026-08-18 contract).
> Inside an open `(`, a wrapped line's indent is 2 spaces per open paren level beyond the
> statement's. `cyrius fmt <file>` (and `cyrfmt <file>`, `--write`) always writes the canonical
> 2, so it rewrites an accepted 4 as 2; `cyrius fmt --check` passes 2 or 4 and rejects anything
> deeper, naming the first differing line. Since 6.7.12 `cyrius audit`'s fmt stage asks
> `cyrfmt --check` (D26), so it agrees with it: it used to compare the file with cyrfmt's
> canonical output and so flagged the 4-step file `--check` passed. Pinned by
> `tests/gates/toolchain/fmt_continuation_contract.sh` axis 5. Since 6.7.19 a line continuing
> [string literals joined by `+`](#string-literals-joined-by--6719) at paren depth 0 is canonical
> one step (+4) past its statement, and `--check`'s hint on such a line names that step; no other
> line ending in `+` changes form (`tests/gates/toolchain/cyrfmt_string_continuation.sh` axis 8).

> ⚠ **`coverage` does not count the entry point `main`** (v6.6.11). Coverage counts a public
> fn as covered only when a test NAMES it, and a program's depth-0 `main` is invoked by its own
> file's `syscall(60, main())` (or the epilogue's auto-call), never by a test — so it could never
> count, and a project with an entry point could not reach 100 % (ganita read 139/141 and bayan
> 501/503 with `main` the only misses). It is excluded by the same rule `cyrius header` uses
> (`_src_is_entry_fn`, `cbt/srcscan.cyr`); only the exact name — `mainx` and `domain` still
> count. A `src/` whose only public fn is `main` has nothing to measure and gets the
> "no public functions found … not a pass" error. Pinned by
> `tests/gates/toolchain/coverage_corpus_and_failopen.sh` axis 20.
>
> ⚠ **A fn below `mod net;` is `net_<fn>` to `coverage` and `cyrius header`** (6.7.22), the name the
> compiler registers, wherever on its line the `mod` stands. `coverage` counts `fn dial` there when a test writes `net_dial(..)`, or `dial`
> after `use net.dial;`, and lists a miss as `net_dial`; `cyrius header` declares `net_dial`. Through
> 6.7.21 both used the bare name: such a file read 0 % executed, and a C host that included the header
> did not link. Pinned by `coverage_exec_by_declaration.sh` M1 - M3 and
> `header_spellings_and_size.sh` H14. `cyrius api-surface` (`m::net_dial/1`, and `m::net_P_x/1` for what a
> `#derive` below the `mod` generates), `cyrius doc` and `cyrius_type_audit` name it so too; a method goes by
> its own name. Pinned by `declarations_read_by_every_tool.sh` W11. The LSP finds the definition of
> `net_dial`, and of `dial` after the `use` (`lsp_indexes_every_decl_spelling.sh` axis 6). Inside the file that says
> `mod net;` it takes a short name to the module's own function or global first, as the compiler does (6.7.23, axis 7).
>
> ⚠ **Every declaration of a file counts, wherever it stands** (6.7.22). `fn z(a) { .. } fn two(a) { .. }`
> is two fns to `coverage`, `cyrius header`, `cyrius api-surface`, `cyrius doc`, `cyrius_type_audit` and the
> LSP, as it is to the compiler; so are a fn after `object;`, a var or the `}` of a longer fn, one whose
> `pub` or `fn` is on a line of its own, and one in a top-level block. Through 6.7.21 each tool read the
> declaration a line opens with and said nothing of the rest. An `impl` method or a trait's fn is no fn
> of the file to the first three and the LSP. They read every arm of an `#ifdef` .. `#else` .. `#endif`, whichever
> the target compiles, each from where the conditional starts, so two arms may open a brace and share its
> `}`. Pinned by `declarations_read_by_every_tool.sh`.
>
> ⚠ **`coverage` takes RUN programs as a corpus** (6.6.17). A project that tests with
> self-checking programs (`programs/*_test.cyr`, no `tests/`) read ~0 %: the corpus was
> `tests/**/*.tcyr` only. `[coverage] programs = ["programs/*_test.cyr"]` in cyrius.cyml, or
> `--programs <glob>` (repeatable; it replaces the manifest list), adds each matched file to the
> corpus, counted exactly as a `.tcyr` is — whole identifiers in code, comments and strings
> blanked. `*` / `?` stay inside one path segment (`programs/*_test.cyr` does not reach
> `programs/sub/`); a glob that matches nothing, or a program that does not exist, is a named
> failure; a corpus program is a test, so it is never counted as measured surface. `--per-entry`
> lists, for every corpus entry, the public fns it references. ⚠ This is TEXT coverage — a
> reference count, the same measure `.tcyr` corpora get — not execution coverage, which is
> `--exec` (below). `[coverage] programs` stays text in both modes.
> Pinned by `tests/gates/toolchain/coverage_run_programs.sh`.
>
> ⚠ **`coverage --exec` measures what RUNS** (6.7.10). `cyrius coverage --exec[=<glob>]`
> (repeatable), or `[coverage] exec = ["programs/*_test.cyr"]` in cyrius.cyml (which alone turns
> the mode on; `--exec=<glob>` replaces its list), builds every `tests/**/*.tcyr` — exactly as
> `cyrius test` builds and grades it — and every program the globs name (as `cyrius run` builds
> it) with the [execution-coverage mode](#the-execution-coverage-mode-6710) on (`CYRIUS_COVERAGE=1`,
> a dump file of its own), runs each one, and counts a public fn as executed once a run's dump
> records entering it. The report
> keeps every reference figure as text mode prints it and adds `E/T executed` per file and
> `Functions executed: E/T (p%)`; `--min` gates the executed percentage, and `-v` (or a failed
> `--min`) lists the unexecuted fns (`#naked` ones say they are not instrumented). A fn counts for
> the DECLARATION that ran, its file and line (6.7.22), however the include spells the path, a symlink to
> it too (not on Windows: there a symlinked source counts under the path the include opened), and a fn
> entered in the project's own `dist/` bundle counts for the module that declares it, by the module's
> path in the `modules` list the bundle is made from (a bundle older than its list counts for nothing,
> and a warning names it). So a platform's
> file, or the `#ifdef` arm, this host did not compile stays unexecuted: when another declaration of
> its name ran, `-v` marks it `(a twin: another declaration of this name ran)` and the report adds
> `Platform twins not run on this host (x86_64 Linux): N`. ⚠ Through 6.7.21 the count was by NAME, as
> the reference count still is, and one run marked every fn of that name executed, in every file: a
> `--min` floor set on such a figure can need lowering, with no coverage lost. The entry file's own
> fns (`<source>`) never count. A run that fails — a
> nonzero exit, a signal, a timeout, or an exit 0 that left no coverage record (an `asm` exit,
> a runtime-variable exit number, an exec) — is named (`FAIL: <path> (exit N)`); every entry
> still runs, the report is still printed, and the run exits 1. A dump path over 255 bytes (a
> very long `TMPDIR`) is refused by name before anything is built. Pinned by
> `tests/gates/toolchain/coverage_exec_cli.sh` and `coverage_exec_by_declaration.sh`.
>
> ⚠ **`distlib` regenerates and `--check`s sidecars on an x86-64 Linux host only** (v6.6.11).
> The `.deps` sidecar is compile-verified against EVERY target — x86-64 Linux, Windows, macOS
> and agnos (6.6.18), aarch64 Linux and macOS, riscv64 Linux (6.8.2) — and records every leaf any of them needs, so it no
> longer depends on the host that ran it (it used to be the host's `#ifdef` arms only, and `--check` drifted between a Mac
> and Linux CI). Only an x86-64 Linux CLI has a compiler per target (`cycc` by environment, plus
> `cycc_aarch64` and `cycc_riscv64`; a missing one is a refusal that names it), so on any other host
> `distlib` refuses by name instead of publishing a host-shaped sidecar. agnos and riscv64 are checked, not required:
> a bundle that does not compile there for a reason other than an undefined name is one warning a bundle, and
> `distlib` goes on; on any other target it is a refusal. A verify that does not converge in 6 rounds is a refusal,
> not a "compile-verified" sidecar. `-v` prints each leaf a round adds and why.
>
> ⚠ **`cyrius test` / `tests` grade the assert summary, not the exit code alone** (v6.6.11).
> When a `.tcyr` calls `assert_summary(`, the LAST stdout line starting `N passed, M failed`
> must exist with N >= 1 and M == 0, on top of exit 0 — the rule every `.tcyr` reader applies.
> A test that dies before its summary with exit 0, runs its body twice (a defined `main` plus a
> top-level `main();` — the epilogue calls it again) or asserts nothing now FAILS, by name. The
> test's stdout is captured and echoed back. A test with a `main` returns `assert_summary()`
> from it and ends `syscall(60, main());`; one without ends `var r = assert_summary();`. A test
> whose source does not call `assert_summary(` needs no summary: it is graded on its exit code and
> on any `N passed, M failed` line it prints — `M > 0` fails it, `0 passed, 0 failed, K skipped` is
> a SKIP — and a summary line of another shape (a program's own `parity summary`) is not read.
> Since 6.7.21 the capture is a pipe on Linux and macOS (`--aarch64` under qemu and `--win` under
> wine included; the Windows CLI keeps cmd.exe's file redirect): it was a file in the temp
> directory, and a test writing into a full temp (a quota, a size limit) lost the rest of its
> output — `print` / `println` ignored a failed write then — exited 0 and was graded on what was left.
> A run whose output could not be captured, held or echoed whole (a write to the runner's stdout
> that fails, say) FAILS, by name: `FAIL: t.tcyr (its output could not be echoed whole: …)`.
>
> ⭐ **A row that cannot run on this host is `assert_skip("why")`, and a skip is a SKIP** (6.7.21).
> It prints `  not run: why` (6.7.16's "not run" rows, now counted) and is tallied apart: the summary
> reads `N passed, M failed, K skipped (T total)` when K > 0 — N counts REAL passes only — and is
> byte-for-byte the old `N passed, M failed (T total)` when K = 0. A test whose summary reads
> `0 passed, 0 failed, K skipped` (every row a skip) and exits 0 is graded **SKIP** by every `.tcyr`
> reader — `cyrius test` prints `  SKIP: t.tcyr (no real assertion on this host)`, exits 0 for it and
> counts it apart (a suite ends `P passed, F failed` and then `K skipped: …`), never as a pass and
> never as a failure; one real row beside the skips is a pass. A file that skips on EVERY host
> asserted nothing anywhere: the release gate's union (`scripts/release-gate.sh --union-verdict`)
> needs a real assertion for each `.tcyr` on at least one of x86_64 Linux, both Macs, Windows,
> aarch64 Linux and riscv64 Linux. Never write `assert_eq(1, 1, "not on this platform")` — that reads as one real
> pass on a host that ran nothing; write `assert_skip("not on this platform: …")`. Nor a
> "reached here" / "probe completed" marker (`assert(1, ..)`, `assert(1 == 1, ..)`): reaching a
> line is not a result — assert the value the line was guarding (a call's return, a flag the branch
> set), or drop the marker where real rows already cover the path; a crash before the summary is
> already a failure to every reader. The corpus holds none of these shapes (6.7.21), and
> `tests/gates/toolchain/tcyr_no_tautological_asserts.sh` keeps it at none: in every `.tcyr` (and
> the soak, smoke and fuzz harnesses and the test `cyrius init` writes) it refuses, by file and line,
> a counted assertion that passes whatever the code does — the literal 1 or `true` as assert's
> condition, a literal compared with the same literal (`1 == 1`, `assert_eq(0, 0, ..)`), two
> literals of one spelling class by a relation that holds (`assert(0 < 1, ..)`, `assert(1 != 0,
> ..)`, `assert('b' > 'a', ..)`, `assert(-1 < 0, ..)`, `assert_neq(0, 1, ..)`, `assert_gt(2, 1,
> ..)`), any value compared with itself (`assert_eq(v, v, ..)`, `assert_streq(s, s, ..)`), a
> literal to `assert_nonnull` — in any `#ifdef` arm. Two spelling classes or two spellings of one
> value (`assert_eq(0x10, 16, ..)`, `assert(0x20 > 15, ..)`, `assert(1_000 == 1000, ..)`: lexer
> tests), `assert(f == f, ..)` (the f64 NaN check), two string literals by pointer (`"a" == "a"`,
> an interning test) and a verdict fixed at FAIL (`assert(0, "unreachable")`, `assert(1 < 0, ..)`)
> stay legal.

**The argument rule (v6.6.5), for every verb.** Flags may appear in any position
(`cyrius lint f.cyr --strict` == `cyrius lint --strict f.cyr`); a `-`-prefixed token the verb
does not declare is an **error that names it**; operand counts are enforced — an extra
operand is processed or rejected, never silently dropped; and a global `-q`/`-v` never shifts
the operands. `cyrius <verb> --help` (or `-h`) prints exactly the flags the parser accepts, on
every verb — since 6.7.12 the raw-tail verbs `init`, `port` and `sign-efi` too, whose helpers
(`cyrius-init`, `cyrsign-efi`) print their usage on stdout and exit 0 (`cyrsign-efi` takes the
help only as its lone argument and still refuses every other `-` token). `sign-efi` runs the
`cyrsign-efi` installed beside the CLI — on Windows as a child whose exit code it returns
(6.7.16: cyrius.exe could not reach the `cyrsign-efi.exe` the tarball ships) — and a missing
helper is named with the path it looked for, rc 127. `run` is the
one stop-at-first-positional verb: a flag written after the source belongs to the program
(`cyrius run -- prog.cyr a` is the same as `cyrius run prog.cyr a`). A value flag given twice
is an error that names it (`--target=js --target=cx` used to mean cx, silently) — except the
two that accumulate: `-D NAME` and `--features`, where `--features a --features b` ==
`--features a,b`. The delegated tools (cyrlint, cyrfmt, cyrdoc, cyaudit, cyrsign, cyrsign-efi,
cyrld, ark, cyriusly, cyrius-init) follow the same rule, and `cyrlint --exit-with-count` no
longer switches `--strict`/`--strict-deferrals` off: the exit code is the larger of the count
and the strict verdict (2).
Before 6.6.5 each verb hand-rolled its own loop, and several spellings were silent *and*
mutating — `cyrius clean --dryrun` deleted `build/`, `cyrius fmt f --chekc` rewrote the file,
`cyrius build s --strict` wrote the binary to a file named `--strict`.

⚠ `distlib --check` compares **bytes**, not version strings — a sub-profile can carry a stale
encoder under a fresh version string, which is exactly how sankoch 2.7.6's gzip fix nearly
shipped with all nine sub-bundles still buggy. `--all` replaces the N+1 per-profile ritual.

Each bundle also emits a `dist/<lib>.deps` sidecar naming the stdlib leaves the fold needs in
scope. **Since 6.6.18 the compile-verify is the only authority for it** (P4 option 2): the sidecar
starts from the `lib/` includes the bundled modules keep, and the verify fixpoint adds exactly the
leaves the bundle needs to compile on every target. The producer's `[deps] stdlib` declaration, its
umbrella includes and its test-only leaves (`assert`, `bench` — since 6.7.6 declared in `[test]
stdlib`, out of the production prepend too) do not reach it — from v6.5.10 to
6.6.17 the whole declaration was merged in, which published every producer's test leaves to every
consumer and hid real gaps behind a declaration. `[deps] stdlib` still drives auto-prepend and
`cyrius deps` for the package's OWN builds. A family directory (`lib/unicode/`) is one leaf, named
by the family; a profile's sidecar is verified the same way as the base bundle's.
The leaf a round adds for an undefined name follows one rule whether every target or only some
left it undefined (since 6.7.11; the every-target path took the first declarer by file name
before): a declarer already in the unit is skipped (it demonstrably does not define the name
there); a fold bundle counts only when nothing else declares the name; then the one dispatcher
whose peer declares it (`syscalls` for `O_RDWR`, never a per-arch peer); else the one other
declarer. Two or more candidates is a refusal that names them all — `'X' is undefined on every
target, and more than one stdlib leaf could own it (a, b)` — and no sidecar is written: `include`
the right leaf from a bundled module. A leaf declares a fn the compiler makes of its source too
(6.7.22): a method `S_m` of `impl S`, a trait's default body, a `#derive`'s accessor or codec.
A construct whose calls the compiler makes itself — `f64_sin`, a slice subscript, a capturing closure,
an `async` fn, `await` — leaves no name undefined, and its leaf is found all the same (6.8.2; through
6.8.1 such a bundle was refused, or its sidecar lacked the leaf).
A leaf a NAMED DEP brings is that dep's, not the bundle's: one its sidecar lists, and (6.7.12) one
of those leaves brings by its own include — `tagged` lists `boxed` in for `tagged_new`, as
`cyrius deps` vendors it for the dep — so a bundle that calls nothing gets no sidecar (until 6.7.12
it published `boxed`). The bundle's OWN call into such a leaf is recorded, listed or not. So is
(6.7.13) a fold `cyrius deps` keeps in place of a named dep's thin profile (`note: [deps.sigil]
dist/sigil-mldsa.cyr not vendored — 'sigil' is a stdlib leaf here …`, a `modules` file or a
`modular` sub-module; since 6.7.22, when the stdlib itself ships that profile, as it does
`lib/bayan-pdf.cyr`, the note says so and that file is included in the module's place): the fold,
and what it includes, stand in for that dep's module, so they are its need — until 6.7.13 a named
dep with no sidecar of its own got them written into the bundle's (bote-core: `sigil ct`).

The bundle carries the same leaves, in the same order, as a compile-verified **requires block**
(`# Requires (compile-verified; the leaves of dist/<pkg>.deps):` and one `include
"lib/<leaf>.cyr"` per leaf), so `include "dist/<pkg>.cyr"` alone compiles. `--check` against an
older bundle says `the committed bundle predates cyrius 6.6.18's requires block — run cyrius
distlib --all`. A name the converged verify could attribute to no leaf, named dep or bundled module
is printed as a warning with the targets it fails on (a deliberate consumer hook shows up there).
A failure on agnos or riscv64 alone that names no symbol is a warning too.
**A profile on its base bundle** (6.8.0). A consumer lists `dist/<pkg>.cyr` before
`dist/<pkg>-<P>.cyr` (`[deps.X] modules`), so a `[lib.P]` module may use the base's types, constants
and fns. Such a profile does not compile alone — an unknown type or an undefined variable stops the
parse — and through 6.7.24 `distlib` failed it: `the generated bundle does not compile ... a REAL
defect in the bundle`, exit 1 (or, for a qualified `Err.E_BAD` of the base's enum, which stops the
compile without naming a symbol, the sidecar verify's `... and no symbol is missing — sidecar NOT
written`). Now a profile that compiles alone is checked exactly as before (its bundle, sidecar,
output and verdict unchanged — save a call of an `[embed]` accessor its base bundle carries, noted
rather than refused; see *Bundles*). One whose verify or self-check fails alone — a verify that
stops on a compile naming no symbol, or one that leaves names undefined with a bundle that does not
compile alone — is checked again behind the base bundle, the way a consumer compiles it: the verify
with `dist/<pkg>.cyr` and its sidecar's leaves in the unit, then the self-check with
`include "dist/<pkg>.cyr"` first. If that compiles it passes, its sidecar and requires block naming
only the leaves it adds beyond `dist/<pkg>.deps`, and one line, indented two spaces, says so:
`dist/<pkg>-<P>.cyr does not compile alone: checked behind the base bundle dist/<pkg>.cyr (written by
this run), as a consumer lists them — its sidecar names only the leaves it adds`. `--all` uses the
base bundle it wrote first, `--check` the committed one (`(committed)`), and `cyrius distlib <P>` the
one on disk (`(on disk)`), or builds it first (`(built by this run: it was not on disk)`).
Behind the base its warnings and refusals name only what its own code uses: a name only the base
bundle uses (a consumer hook of the base's, an `[embed]` accessor the base calls) is the base's, said
when the base is checked.
If it compiles neither way, the alone check stands — the same bundle, sidecar, words and exit 1.
A name only a `[build]` module defines still fails (6.6.19's E3): with `[build] modules` declared,
the base bundle is made of them and no profile is checked behind it.
**Both checks read the stdlib the manifest pins** (6.7.14): the sidecar verify and the bundle
self-check compile with `lib/` read first from a copy of `versions/<pin>/lib` in
`dist/.dlverify-<pid>/` (the compiler's lib/ overlay), minus the files the project's own `./lib`
holds — a leaf the project vendors still resolves from `./lib`, as in its own build — and with an
overlay the run already set (`--locked` with no vendored `lib/`) laid over it. Until 6.7.14 a leaf
`./lib` lacked resolved from the CLI's OWN version slot (`versions/<cycc's version>/lib`), so under
`CYRIUS_RESOLVED=1` (no re-exec into the pinned CLI) a bundle was verified against a stdlib it does
not pin, and with only the pinned slot installed the self-check failed `cannot open include file:
lib/vec.cyr`. A consumer whose build fails on a leaf it
never declared gets the remedy under the error — `hint: '<name>' is defined by stdlib leaf
'<leaf>' — add it to [deps] stdlib in cyrius.cyml`; see
[ecosystem-migration.md](../development/ecosystem-migration.md) § 6.6.18. The remedy follows where
the failing compile's stdlib came from (6.7.20): a test / bench / fuzz unit's hint says `add it to
[test] stdlib in cyrius.cyml (or to [deps] stdlib if the program calls it too)`, and a compile that
prepends no stdlib (`[build] test_standalone`, `--no-deps`) says `include it in the file`; a `cyrius check` without
`--with-deps`, which prepends none either, names that option (6.8.6); a leaf
the compile already prepends (its `[test]` leaves included) gets no hint.

```toml
# cyrius.cyml
[deps]
stdlib = ["string", "fmt", "alloc", "io", "vec", "str"]

[deps.agnostik]
path = "../agnostik"
modules = ["src/types.cyr", "src/error.cyr"]
# Resolved to: lib/agnostik_types.cyr, lib/agnostik_error.cyr
```

A module is vendored as `lib/<file>` when its file name starts with the dependency's name (`dist/mylib.cyr` of
`[deps.mylib]` is `lib/mylib.cyr`), and as `lib/<depname>_<file>` otherwise (`src/util.cyr` is `lib/mylib_util.cyr`).
Stdlib is unprefixed.
A `path` is relative to the manifest's directory; an absolute one is taken as given — `/…`, and on
Windows a drive-rooted `C:/…` / `C:\\…` or a rooted `\…` (6.7.13: cyrius.exe used to join a
drive-rooted path onto the manifest's directory and report the module missing).
Includes are auto-prepended by the build tool — source files only need project includes.

**Git first; local development is a switch (6.7.6).** The committed manifest means the TAGS. A
`[deps.X]` with `git` + `tag` resolves that tag — its commit pin checked — on every machine, a
developer's included, and `lib/` + `cyrius.lock` record that resolution. A `path` beside `git` /
`tag` is a **dev override**, read only in **local mode**:

```toml
[deps.sigil]
git  = "https://github.com/MacCracken/sigil"
tag  = "3.9.9"
path = "../sigil"          # dev override: read ONLY in local mode
modules = ["dist/sigil.cyr"]
```

```sh
export CYRIUS_LOCAL=1                   # every declared override (put it in your shell profile once)
CYRIUS_LOCAL=sigil,libro cyrius build   # only these names
cyrius build --local                    # the flag form (any resolving verb); --local=sigil,libro
cyrius build --no-local                 # the tags for this run, whatever CYRIUS_LOCAL says
```

Precedence: `--local[=…]` / `--no-local` > `CYRIUS_LOCAL` (`1`, `0`, or a comma list of names) >
off. The manifest can never switch it on, so no commit flips what CI builds.

- **No switch** — CI and a dev box alike — builds the tag. When a declared checkout exists but was
  not used, ONE line says so:
  `hint: 1 dep has a local checkout not in use (sigil); CYRIUS_LOCAL=1 builds it (this run built the tag)`.
  It is said only where the switch works — never under `--locked` or a release verb (`publish`,
  `package`, `distlib`, `update`), which resolve the tags whatever `CYRIUS_LOCAL` says.
- **Local mode**, per selected override whose `path` is a directory: the working tree is used, no
  clone, and one line names it:
  `local: sigil <- ../sigil @1a2b3c4, 118 commits past 3.9.9, dirty — CI builds 3.9.9`.
  The state is the checkout's own: git's discovery stops at the parent of the directory's
  physical path, so a `path` reached through a symlink into another repository's subdirectory
  says `(not a git checkout)`, as its physical spelling does (6.7.12).
  A selected `path` that is not a directory is named and the tag builds instead.
- **Local mode writes no tracked file.** The whole resolution goes to `build/local-deps/lib/` and
  `cyrius.lock` is not written, so `lib/` and the lock stay what the tag resolution wrote and
  switching modes churns nothing (keep `build/` in `.gitignore` — local mode warns when it is not).
  Every include string stays `lib/<file>`: the compiler reads `lib/` through the local resolve first
  (`CYRIUS_LIB_OVERLAY=build/local-deps/lib`, set by `cyrius` for its compiles — never set it by
  hand; an inherited value is removed), so a source's own `include "lib/sigil.cyr"` reads the
  override too. Local mode with no override actually in use resolves exactly as the default.
- **A path-only dep** (no `git`) has no tag to prefer: it resolves from its path in every mode, as
  before. `--locked` refuses it by name — a release cannot resolve a path.
- **A dependency's own manifest.** A dependency resolved from its tag has its own `path` entries
  IGNORED (its developers' override, never its published meaning), and a path-only, local-`git`
  (`git = "../x"`) or absolute entry is REFUSED by name: `error: mid's manifest names [deps.leaf]
  path = "../leaf" with no git / tag — a published dependency must name git + tag; refused`.
  Before 6.7.6 such an entry resolved on its author's box and failed in CI. A dependency that is
  itself a local checkout has its overrides followed for the SELECTED names (`CYRIUS_LOCAL=1`
  selects all; `local: leaf <- ../leaf (via mid) …`), so a sibling stack builds from working trees.
  A selected name no manifest declares a `path` for is warned (a typo must not read as "no override").
- `--locked`, `cyrius publish`, `package`, `distlib` and `update` resolve what a release ships: the
  switch is off there, `--local` is refused by name, and a set `CYRIUS_LOCAL` gets one `note:` line.
- Adoption rides the pin: a repo pinned below 6.7.6 keeps the old resolution (a present `path`
  wins) until it bumps `[package].cyrius`. The `# path =` lines kept commented out, the "never
  commit `path`" policies and the CI guards against a committed path are no longer needed.
- `cyrius build --print-config` shows the switch as `deps.local` and `deps.locked`.

**Where each dependency came from.** `cyrius deps -v` (and any resolving verb with `-v`) ends with
one line per dependency, and `cyrius deps --dry-run` prints the same without resolving — no clone,
no `lib/`, no lock; a transitive dep is listed as far as a local checkout or the cache shows it,
and the dry run fails where the real run fails:

```
dependency sources:
  sigil  tag 3.9.9 @1a2b3c4 (cache)
  libro  local ../libro @9f8e7d6, 3 commits past 2.1.0
  leaf   tag 1.0 @5e6f7a8 (fetched) via mid
```

A **diamond** — a dependency already resolved, wanted again at another tag — still resolves
closest-first, and now says so: `note: leaf 2.0 (wanted by p2) not used; 1.0 (p1) resolved first`.
Only an entry the run would resolve is "wanted": one gated out (`optional` with no active feature,
another `target`) is not named.
A key nothing reads in your own `[deps]` / `[deps.NAME]`, and a table nothing reads
(`[dev-dependencies]`, `[[bin]]`), is warned by name, as `[build]`'s unknown keys are.

**A `[deps.X]` with no `modules` (6.6.13).** A block that lists neither `modules` nor
`modular` means `modules = ["dist/X.cyr"]` when the tag (or `path`) ships that file — which
every `cyrius distlib` bundle does — so it is cloned, vendored as `lib/X.cyr` and
commit-pinned like any other, and the closest declaration wins. When the file is absent,
`cyrius deps` warns by name (`warning: [deps.X] declares no modules and tag '…' ships no
dist/X.cyr — nothing vendored; a transitive [deps.X] will resolve instead …`) and counts it
in the summary (`0 deps resolved, 1 vendored nothing`); the exit status stays 0. Write
`modules = []` for a dep that is **declared but not linked** (a binary, say): it is cloned
and pinned, nothing is vendored, and nothing is printed. Before 6.6.13 a modules-less block
was silently dropped and a transitive declaration of the same name resolved in its place. A
`[deps.NAME]` whose NAME contains `/` or `..` is refused — it would make the clone directory a
path outside the dep cache.

**A fold wins over a thin profile of the same package.** `[deps.sigil] modules = ["dist/sigil-mldsa.cyr"]`
pins a part of a package the stdlib ships whole. When a resolve also brings the leaf `sigil` in, from
`[deps] stdlib`, a dependency's `.deps` file, a `requires`, or another leaf's own `include`, the fold
`lib/sigil.cyr` is the package: the profile (a `dist/<name>-*.cyr`, a `src/` file, a `modular`
sub-module) is not vendored, and `note: [deps.sigil] dist/sigil-mldsa.cyr not vendored — 'sigil' is a
stdlib leaf here, and its fold lib/sigil.cyr is the package` says so. The order of the tables does not
matter (6.8.5): the modules are judged when every table is read, and the fold then takes the place of the
profile among the includes. Through 6.8.4 a profile whose table came before the one that brought the fold
stayed, both were compiled, and the build failed or warned `duplicate fn`. A `lib/` an older version left
with both loses the profile at the next resolve. The fold is in the compile on every target, also where the
leaf that brought it includes it under an `#if` this target does not take: it then stands ahead of that leaf,
with the leaves it needs. A leaf's piece for one target (`thread_win`) is not: `thread` includes it where it
belongs.

The test scope has the same rule, by the compile (6.8.5; through 6.8.4 such a test compiled both). A leaf of
`[test] stdlib`, of a `test.cyml`, or one a `scope = "test"` dependency brings is in some tests and not in
`cyrius build`. Those tests get the fold in the profile's place, every other compile keeps the profile, `lib/`
and `cyrius.lock` hold both, and `note: [deps.sigil] dist/sigil-mldsa.cyr is left out of the tests that compile
with the stdlib's lib/sigil.cyr …` says so. The tests then run on another copy of the package than the build:
name the leaf in `[deps] stdlib` to have the fold in both.

A table that pins the whole bundle (`dist/sigil.cyr`, vendored as `lib/sigil.cyr`) beside the leaf of that
name gets the stdlib's file too: one name, one file. With the leaf first `cyrius deps` warns `refusing to
overwrite stdlib leaf 'sigil'`; with the table first it says (6.8.5; nothing through 6.8.4) `note:
[deps.sigil] dist/sigil.cyr replaced — 'sigil' is a stdlib leaf here, and lib/sigil.cyr is the stdlib's
file, with other bytes`, or nothing when the bytes are the same. Either way it takes the place the table had, with the
leaves it needs ahead of it.

**`cyrius.lock` is a contract, not a cache (v6.6.4).** The resolver writes `cyrius.lock`:
one `commit	…` line per git dep (a repointed tag is refused against it), one
`<sha256>  lib/<file>` line per vendored file (sorted), and a `cyrius	<pin>` trailer naming
the stdlib pin. It is written whenever `lib/` gains a file the lock does not cover — since
6.6.9 that includes the **first** lock of a stdlib-only project and a stdlib leaf newly added
to `[deps] stdlib` (both used to be left out), so commit it — and since 6.7.13 whenever the lock
has a row for a file that is no longer in `lib/`, so `rm lib/<file> && cyrius deps` drops that row
(a stdlib-only resolve kept it, and `deps --verify` and `--locked` stayed red). `cyrius deps --verify`
checks every locked hash **and** that every `.cyr` under `lib/` has a line: an unlocked file fails by
name (`not in cyrius.lock — run cyrius deps --relock`), a locked file that is gone fails as
`missing from lib/` (6.7.13; it read `cannot hash: the hasher could not read it`), and an empty lock
is reported as empty, not missing. On every resolve — including the implicit one `cyrius build`
runs — a stdlib leaf whose bytes in `~/.cyrius/versions/<pin>/lib` disagree with the locked
hash **under an unchanged `[package].cyrius`** is refused by name, with both hashes, and
neither `lib/` nor the lock is written:

```
error: lib/math.cyr: cyrius.lock and the pinned stdlib snapshot DISAGREE under an unchanged pin 6.6.4
  cyrius.lock records  a765…
  snapshot now hashes  e3e1…
  source: /home/you/.cyrius/versions/6.6.4/lib/math.cyr
  refusing to vendor or re-lock this leaf. Either bump [package].cyrius, or run `cyrius deps --relock` …
```

Bumping the pin re-locks silently (that is a dependency-spec change); `cyrius deps --relock`
is the explicit accept when the snapshot legitimately moved (e.g. after
`scripts/verify-store.sh --restore`). Before 6.6.4 the resolver re-vendored and re-locked the
mutated file silently and `deps --verify` then passed on it. A lock written before 6.6.4 has
no trailer: it fails open for one resolve and comes back stamped. `cyrius deps --lock`
re-hashes `lib/` **keeping** the commit pins (it used to drop them). A resolve never drops a
`commit` line it did not re-verify (6.6.20, fail-closed — a repointed old tag stays refused), so
after a `[deps.NAME] tag` moves the lock keeps the old tag's line beside the new one; since 6.7.12
every resolve, and `--locked` (which still passes), names it: `note: cyrius.lock keeps
darshana@1.2.1's pin (the manifest declares darshana at 1.3.0), fail-closed; delete cyrius.lock to
re-pin`. A line a manifest the resolve read still declares (a diamond's transitive `x@v1`) is live,
and not named.

**A pin bump in a project that vendors the whole snapshot (6.7.12).** The lock records ONE pin
for every row, so a resolve at a moved `[package].cyrius` does **not** re-lock while `lib/` holds
stdlib files it did not vendor (outside the declared closure — a `cyrius lib sync --full` project's)
that the new pin's snapshot ships with other bytes: re-locking stamped the new pin over the old
pin's rows, `deps --verify` and `--locked` agreed, and the next `lib sync --full` refused as if the
snapshot had moved under an unchanged pin. `cyrius deps` — and `cyrius build`, every resolving
verb — exits 1 naming each file, leaves `cyrius.lock` **and `lib/`** unchanged (6.7.13, D41: the
refusal comes before anything is written, so `deps --verify` stays green; until then the closure's
own files were already re-vendored at the new pin), and gives the two ways on:

```
error: cyrius.lock not re-locked: [package].cyrius moved from 6.6.6 to 6.6.7, and lib/ holds 1 file this resolve did not vendor that the 6.6.7 snapshot ships with other bytes:
  lib/chrono.cyr
  cyrius.lock records ONE pin for every row; re-locking would stamp 6.6.7 over these rows. Either:
    cyrius lib sync --full     moves them to 6.6.7 and re-locks (a project that vendors the whole snapshot)
    rm <file> && cyrius deps   drops them from lib/ and the lock
```

So after a pin bump a full-vendored project runs `cyrius lib sync --full` first. `cyrius deps
--locked` (CI) at such a bump names the same files and gives the same two ways instead of its usual
"run `cyrius deps` and commit the result" (6.7.13; it sent CI to the `deps` that refuses):
`… nothing was written — [package].cyrius moved from 6.6.6 to 6.6.7, and lib/ holds 1 file the
resolve does not vendor that the 6.6.7 snapshot ships with other bytes, so `cyrius deps` will not
re-lock:`, the files, `Either, then commit the result:` and the two lines above. A file the new
snapshot does not ship, or ships with the same bytes, does not depend on the pin and is re-locked
as before; a project whose `lib/` is only its closure re-locks silently, as it always did. To know
the closure before it writes, a resolve at a moved pin (when some `lib/` file differs from the new
snapshot at all) runs once first into a private scratch, silently — one extra resolve at such a
bump, its named dependencies from the clone cache; whatever that pass printed, the real resolve
prints once.

The two other lock writers are held to the same rule (6.7.13, D42). The bare `cyrius deps --lock`
(and `cyrius publish`'s lock step) resolves nothing, so at a moved pin it refuses while `lib/` holds
any file the new snapshot ships with other bytes — the closure's own files included — and its first
way is the resolve that re-vendors them:

```
error: cyrius.lock not re-locked: [package].cyrius moved from 6.6.6 to 6.6.7, and lib/ holds 2 files that the 6.6.7 snapshot ships with other bytes (a bare re-lock vendors nothing):
  lib/chrono.cyr
  lib/string.cyr
  cyrius.lock records ONE pin for every row; re-locking would stamp 6.6.7 over these rows. Either:
    cyrius deps                re-vendors the declared closure at 6.6.7 and re-locks
    cyrius lib sync --full     moves them to 6.6.7 and re-locks (a project that vendors the whole snapshot)
  cyrius.lock is unchanged (it records 6.6.6).
```

A scoped `cyrius lib sync` (the declared `[deps] stdlib` subset; `cyrius update` refreshes `lib/`
the same way) refuses **before it copies anything** while `lib/` holds files outside that subset
which the new snapshot ships with other bytes: `error: lib sync: nothing was copied: … lib/ holds 1
file outside the declared [deps].stdlib subset that the 6.6.7 snapshot ships with other bytes:`, the
files, and `cyrius lib sync --full` as the way on (`--dry-run` refuses too). `--full` vendors them;
`--no-lock` re-locks nothing, stamps no pin, and is not refused. Until 6.7.13 both writers stamped
the new pin over the old pin's rows, as `deps` did before D19.

A resolve never deletes a file, so since 6.7.12 it **names** each `lib/` file it did not vendor —
a leaf dropped from `[deps] stdlib`, the module of a dep dropped from the manifest — which `lib/`
and the lock still hold (`note: 1 file in lib/ is outside the declared footprint …`, the file,
then `` `rm <file> && cyrius deps --lock` drops one from lib/ and cyrius.lock ``). Nothing is
written or deleted for it; a `lib/` that holds the whole pinned snapshot (`cyrius lib sync
--full`) is not told, and neither is `-q`.

A vendored file that cannot be written — a full disk, a flush that fails — is named, keeps its old
copy, and fails `cyrius deps`, `cyrius build` and `cyrius lib sync` with `cyrius.lock` unchanged
(6.7.22). Through 6.7.21 `deps` deleted a named dependency's old copy first, so none was left, and
`lib sync` — and `deps` for a stdlib leaf reached through another one — exited 0 and locked the
hash of the old file.

**A resolve keeps the lock row of every file outside its footprint (6.7.20).** When a resolve
writes `cyrius.lock` — `cyrius deps`, `cyrius build`, any resolving verb — it re-hashes only the
files it vendored; every other `lib/` file keeps the row the lock already had, as `cyrius lib sync`
keeps the rows of the files it did not write (6.6.17). So a hand edit to such a file — the module
of an optional dependency whose feature this build left off, a leaf dropped from `[deps] stdlib` —
stays an edit: `deps --verify` fails naming it (`FAIL: lib/bb.cyr (hash mismatch)`) and `--locked`
names it with its remedy, until you restore the file, accept it with `cyrius deps --relock`, or
drop it (`rm <file> && cyrius deps --lock`). Through 6.7.19 a resolve that owed a lock write
re-hashed all of `lib/`, so the edit became its row in the same run that printed "lib/ and
cyrius.lock keep it", and both checks passed. A file outside the footprint that the lock has no
row for is hashed, as before; `cyrius deps --relock` and the bare `cyrius deps --lock` re-hash
every file.

**`--locked`: the CI check (6.7.6).** `cyrius deps --locked` — and `cyrius build --locked`, every
resolving verb, or `CYRIUS_LOCKED=1` — resolves the TAGS into a private scratch, verifies every
commit pin against its clone, compares the would-be `lib/` and `cyrius.lock` with the committed
ones, **writes nothing**, and fails naming each difference:

```
  differs: lib/sigil.cyr: lib/ holds other bytes than the tags resolve (stale)
  differs: cyrius.lock has no commit pin for sigil tag 3.9.9 (the tag resolves to 1a2b3c4…)
error: --locked: 2 difference(s) between what the tags resolve and the committed lib/ + cyrius.lock (named above); nothing was written — run `cyrius deps` and commit the result
```

It also names a lock hash the tag disagrees with, a `lib/` file the lock does not cover, a lock
line for a file that exists nowhere, a file the tags resolve that `lib/` lacks, and a lock that
records another stdlib pin; with no `cyrius.lock` at all it refuses by name. A `lib/` file the tags
do not produce whose bytes differ from its row is an edit `cyrius deps` keeps (6.7.20), so its line
says so — `` differs: lib/bb.cyr: its bytes do not match cyrius.lock — the tags do not produce it, so
`cyrius deps` keeps its row: restore it, or `cyrius deps --relock` locks the edit `` — and when
every difference is one, the remedy is that, not "run `cyrius deps`"; when the rest are CRLF
checkouts (below), it is that once the checkout is fixed, the CRLF note following. A clean tree says
`--locked: lib/ and cyrius.lock are exactly what the tags resolve`.

**A CRLF checkout of `lib/` (6.7.12).** The lock records the exact bytes `cyrius deps` wrote (LF),
and git's `core.autocrlf` (Git for Windows' default) rewrites a committed `lib/` to CRLF on
checkout. Exact bytes stay the proof, so such a checkout still fails `deps --verify` and `--locked`
(rc 1) — normalising would let a CRLF-only rewrite of a locked file pass — but a file whose bytes,
read with every CRLF as LF, hash to the locked value is named for what it is:

```
  FAIL: lib/alpha.cyr (hash mismatch — CRLF checkout: add `lib/** -text` to .gitattributes)
0 verified, 2 failed
note: 2 files in lib/ differ only by CRLF line endings: git converted lib/ on checkout (core.autocrlf), and cyrius.lock holds the exact bytes. Commit `lib/** -text` in .gitattributes and check lib/ out again (before any `cyrius deps --lock` or `--relock`, which would lock the converted bytes)
```

`--locked` names the same files (`… — CRLF checkout: add …`), and when every difference is one its
remedy is the `.gitattributes` line, not "run `cyrius deps`" (through 6.7.19 that re-locked the
CRLF bytes and churned the lock between a Windows and a Linux checkout; since 6.7.20 it re-vendors
the files it resolves and keeps the other rows, so the converted files stay named). `cyrius init` writes that `.gitattributes`
(`lib/** -text`), and `cyrius port` creates it or appends the line to an existing one. Through
6.7.11 every such file was a bare `hash mismatch`.

**A project that does not commit `lib/`** (it is in `.gitignore`, so a fresh CI checkout has none —
the lock is the committed artifact there): with no vendored `lib/` (absent, or holding no `.cyr`)
`--locked` checks the resolve against `cyrius.lock` alone and says so in one line —
`note: --locked: no vendored lib/ here — the resolve is checked against cyrius.lock alone` — naming
every lock hash, lock line and pin that differs, and ending
`--locked: cyrius.lock is exactly what the tags resolve (no vendored lib/ to compare)`. A compiling
verb (`cyrius build --locked`, `test --locked`, …) then compiles that proven resolution from
`build/locked-deps/lib/` (read through the compiler's `lib/` overlay, as local mode reads
`build/local-deps/lib/`); `lib/` and the lock are still not written. When `lib/` IS there, every
difference with it is named as above. It replaces the hand-rolled CI
guards (`git diff --exit-code -- cyrius.lock`, `lock-check.sh`, `verify-lock.sh`) and the
`cyrius deps && cyrius deps --verify` sequence, whose first step rewrote the lock the second then
checked. `--locked` does not combine with `--local`, `--relock`, `--verify` or `--lock`.
Locked means nothing is written in ANY verb: under `CYRIUS_LOCKED=1` a verb whose job is a write —
`cyrius update`, `deps --lock`, `deps --relock`, `lib sync` — is refused by name
(`error: cyrius update writes lib/ and cyrius.lock, and CYRIUS_LOCKED=1 means nothing is written —
refused …`); `deps --verify` and `lib sync --dry-run`, which write nothing, still run.

**An include of a module `[deps] stdlib` does not list (6.7.20).** `include "lib/X.cyr"` resolves
CWD-first; when the project's `lib/` has no such file, the compiler reads the
toolchain's own copy from its store slot (`$CYRIUS_HOME/versions/<cycc's version>/lib/`; see *Where an
include is looked for*). That file is in neither `lib/` nor `cyrius.lock` — `deps --locked` and
`--verify` pass over it, and a
toolchain change changes it unseen — so for a project whose dependencies it resolves (in every mode,
`--locked` and local included) a compiling verb names it, where the compiler's diagnostics go:

```
hint: include "lib/sakshi.cyr" compiled the toolchain's copy — lib/ and cyrius.lock do not cover it; add "sakshi" to [deps] stdlib in cyrius.cyml
```

Once per file per run (a test compile says `[deps] stdlib (or [test] stdlib)`); not for a file such
a file includes (listing it vendors its includes too — `-v` shows their notes), and not under `-q`.
The build itself is unchanged. Underneath is a compiler switch, `CYRIUS_NOTE_STORE_INCLUDES=1`:
with it cycc writes `note: "lib/X.cyr" read from the toolchain store (<file>), included by
"<includer>"` (`"<source>"` for the entry) for each such file; the CLI sets it for its compiles,
and without it a raw `cycc` prints nothing new. The macOS and Windows compilers do the same since
6.8.5: through 6.8.4 they read no store slot, and such a build stopped with `cannot open include file`.
Through 6.7.19 the build on Linux said nothing.

**`cyrius update` (6.7.6).** `update` first refreshes `lib/` exactly as `cyrius lib sync` does
(6.7.12, D18): the declared `[deps] stdlib` set, its per-OS peers and the test scope's leaves, from
the snapshot of the manifest's `[package].cyrius` pin (the CLI's own version when the manifest pins
none) — `cyrius update --full` takes the whole snapshot — with lib sync's lock guard and re-lock,
and it writes that version into an existing `.cyrius-toolchain`. (Until 6.7.12 it copied every
file of `$CYRIUS_HOME/current`'s snapshot, whatever the manifest declared or pinned.) A manifest
the read refuses by name — a value that never closes, a `[test] stdlib` leaf that is not a leaf
name — stops `lib sync` and `update` there, rc 1, nothing copied (6.7.20; through 6.7.19 each
printed its error, synced as if nothing were declared — the whole snapshot — and exited 0). Then `update`
re-fetches each UNTAGGED dependency — it floats by design, and the cache froze it at its first
fetch — re-resolves the manifest (`lib/` + `cyrius.lock`), and lists each root dependency's newer
version tags, newest first: `sigil: 3.9.9 pinned; newer tags: 3.10.0, 3.9.10 (cyrius.cyml is not
edited)`. It never edits `cyrius.cyml`: moving a tag is a decision made in the file.

**The git-dep CACHE is verified too (v6.6.5, the dep-cache tamper-check hardening item).** A git dep is cloned once into
`$CYRIUS_HOME/deps/<name>/<tag>` (an untagged dep into `<name>/.untagged`, so it never shares
a clone with a `tag = "main"` dep — 6.6.17) and reused by every project on the machine, so on every
resolve the resolver checks that the checkout is still consistent with the tag it claims:
`.git` is a real directory, `HEAD == refs/tags/<tag>^{commit}`, `remote.origin.url` is the url
your manifest declares (compared with a trailing `/` and `.git` normalised away — `…/x` and
`…/x.git` are one repository), `git fsck` passes, and the working tree hashes back to HEAD's
tree with no extra files, both as git compares it and as RAW BYTES — a `.gitattributes` carried
by the tag would otherwise let a line-ending-only edit through. A raw difference is only
accepted if re-running the tag's blob through the same conversion reproduces your working tree
exactly, so a legitimately CRLF checkout (`core.autocrlf=true`) still resolves. It is computed in a private throwaway index, so nothing inside the shared cache
is written and the cache's own index, `assume-unchanged` bits and config get no vote — the
config keys that cannot be overridden on the command line (a `filter.*` driver, an `include.*`
that hides one, `core.autocrlf`, `core.worktree`, `extensions.worktreeConfig`) are refused
outright, as is a `.git/info/attributes`. Untagged git deps get the content half as well.

**Two resolves at once share the cache safely (6.8.0).** Every project on the machine resolves
into the one cache, so two `cyrius` commands in two trees — CI lanes in copies of one tree, two
checkouts on one box — may resolve the same dep at once. A clone is built in a private directory
beside its entry (`<name>/.<tag>.tmp-<n>`, locked while it runs) and renamed into place only when
whole: the resolve that loses the race drops its copy and verifies the winner's like any cached
entry, so `refusing tampered cache` means a complete checkout that is damaged, never one still
being cloned (through 6.7.24 the second resolve on a cold cache failed with `git clone failed` or
`its .git is missing`). A private directory a killed resolve left is removed by the next resolve
of that dep and is never read as an entry. `cyrius update`'s re-fetch of an untagged dep builds
the new clone beside the old one and swaps it in while no resolve is reading the entry: a resolve
already inside it finishes on the checkout it began with, and one that starts meanwhile waits for
the swap (through 6.7.24 the update removed the entry first and cloned in its place). An update
whose old entry cannot be moved aside (a mount on it, or a pre-warmed cache in an overlayfs lower
layer) fails by name — `cannot move the fresh clone of dep '<name>' into the cache: <path> (errno
N)` — vendors nothing and keeps the entry. On a filesystem without `flock` the clone is still
built aside and renamed in, without the locks, and a killed resolve's leftover `.<tag>.tmp-<n>`
is never removed (nothing there can tell it from a live clone): remove it by hand.

⚠ This is not a proof that the objects came from the remote: everything it reads lives inside
the cache, so someone who can write it can also make it self-consistent. The `cyrius.lock`
commit pin is what holds that line, and it is trust-on-first-use — pinned on the first resolve,
enforced on every later one. Keep `cyrius.lock` committed.

What changed for you: **metadata-only changes are now fine** — `touch`, `cp -a`, `rsync -a`,
or running git in the cache under `unshare -r` no longer produce "refusing tampered cache"
(through 6.6.4 a single `cp -a` of `~/.cyrius/deps` made every checkout fail). **Real changes
are refused in more shapes**: an edit whose mtime is restored, an edit hidden by
`assume-unchanged`/`skip-worktree`, a local commit in the cache, an untracked file the tag
does not carry (even one `.gitignore` hides), a cache with `.git` removed, a populated
submodule directory, a checkout of a different repository parked at that name and tag, and an
edit laundered by the cache's own git config. Hand-staging a cache directory is refused rather
than silently trusted unless you make it a faithful clone of the declared url at that tag —
for local development declare `path = "../sibling"` beside `git` / `tag` and switch local mode
on (`CYRIUS_LOCAL=1` or `--local`), which is the supported route (6.7.6, above).

The refusal names the cache and an **offline** recovery:

```
error: cached checkout for dep 'foo' tag '1.0.0' does not match its source — refusing tampered
cache: a tracked file's content, mode or type differs from the tag.
  cache: /home/you/.cyrius/deps/foo/1.0.0
  offline restore: rm -f …/.git/index && git --no-replace-objects -C … reset -q --hard
  refs/tags/1.0.0 && git -C … clean -qffdx
  or: rm -rf …   (re-clones from the remote on the next resolve).
```

Four reasons have no local repair and say so instead of pretending: an unreadable `.git`, a
damaged object store, hostile configuration inside `.git`, and a cache of the wrong repository
— for those the message says to remove the cache and re-resolve. A damaged-object-store refusal
also quotes git's own first line, so you can see what git actually objected to. A dep whose tag
commit only trips an fsck *policy* check (an author line with no email, a bad date) still
resolves: those are not integrity failures, and reading them as such would make a legitimate old
dependency unresolvable for ever. Cost is a full `git fsck` plus two tree hashes — about
50-200 ms per dep on a warm cache, measured on real ones (585 files: 48 ms; 274 files with a
larger object store: 195 ms).

**A temp dir the check cannot write is not a verdict (v6.6.9).** The verify writes its
captures into the CLI's private temp dir. When that dir is full, at quota or out of inodes, the
dep is still refused — nothing unchecked is vendored — but the message says so and tells you
not to delete the cache:

```
error: cached checkout for dep 'foo' tag '1.0.0' could NOT be verified — refusing to vendor it
unchecked: the check could not write its temp files, so the cache was NOT judged.
  temp dir: /tmp/cyrius-4242 (errno 122 — full, at quota, or out of inodes)
  cache: /home/you/.cyrius/deps/foo/1.0.0  (not judged; do NOT delete it)
  fix: free space under that temp dir, or set TMPDIR to an absolute path elsewhere, and re-run.
```

(Through 6.6.8 this read as "refusing tampered cache … rm -rf", for every dep at once.) The CLI's
temp base is an **absolute** `$TMPDIR` when one is set, else `/tmp` (`%TEMP%` on Windows); a
relative `TMPDIR` is ignored, and one that does not exist or cannot be written is an error
that names it (`TMPDIR=… does not exist or is not writable`). The hashes behind `cyrius.lock`
are computed by the CLI itself (6.7.12) — SHA-256, byte for byte what `sha256sum` prints — so no
external hasher runs, a full temp dir cannot touch the lock, and the lock is written on every host,
wine included (through 6.7.11 they came from `sha256sum`, `shasum -a 256` or `certutil`).

**A CLI stopped mid-compile leaves nothing in its temp dir (6.7.12).** SIGTERM, SIGINT (Ctrl-C)
or SIGHUP while a compile runs stops the compiler the CLI started (a distlib verify passes the
signal to its per-target children, which clean up their own), unlinks the compile's scratch —
the preprocessed `cpp_<pid>`, the `cc_err` capture, the child's `<out>.tmp.<pid>` (beside the
output for `cyrius build`), a check's own output — removes the then-empty temp dir and then dies
by that same signal, as a CLI with no handler does: a shell's `$?` reads 128+N (143, 130, 129),
and a parent's wait sees a signal death (`exec_capture_status`: `st[1]` = 1), so a Ctrl-C'd
`cyrius` stops a shell loop (6.7.13; 6.7.12 exited 128+N, which a parent read as an exit). A
file in that dir that is not compile scratch, such as a `cyrius test` binary, stays, and so does
the dir. `cyrius capacity` (its `cap_err` capture and the compiler it
forks) and the git queries of a local-mode resolve or `cyrius update` (their `wt_err` / `wt_out` /
`ls_remote` captures and the git they run) are
stopped and cleaned the same way (6.7.13; before, a kill left the capture and that child running),
and a distlib verify's (since 6.7.14 also the bundle self-check's) copy of the pinned stdlib in the
project, `dist/.dlverify-<pid>/` (with the round's `entry.cyr`), is removed too (6.7.13; before, a
kill left the ~114-file mirror there).
`cyrius deps`'s own git — the cached checkout's verify (rev-parse, fsck, read-tree, …, with its
`git_err`, `git_rev_out` and `dep_verify_*` captures and private index) and `git clone` — is sent
the signal and given 2 s to exit on it, so git runs its own cleanup: a killed clone leaves nothing
in the dep cache — git empties its private directory and the CLI removes it (6.8.0; 6.7.14's git
removed the partial entry it was cloning in place; before 6.7.14, a kill left the captures and git running,
and a clone went on to create the cache after the CLI had died). A git still running when the 2 s
are up — a wrapper first on `PATH` that ignores the signal; real git exits on it — is SIGKILLed
(6.7.15; 6.7.14 waited for as long as it ran, and a second Ctrl-C was held until then). The scratch resolve of `cyrius deps
--locked` (`<tmp>/locked-deps/`) and of the dry pass a resolve at a moved pin runs first
(`<tmp>/pin-move-deps/`) is removed too, a copy's half-written sibling temp included (6.7.14;
before, a kill left the whole scratch, so the temp dir stayed). The temp removed is the one the
copy created: a file another process put at a temp name the copy then skipped stays, with the
directory holding it (6.7.15; 6.7.14 recorded the name it predicted, and the kill unlinked that
file).
A signal that arrives while the CLI is starting one of these children is held until the child is
tracked, then handled (6.7.13; before, a signal in that window left the child running).
A signal that was IGNORED when the CLI started (`nohup`, a background job of a non-interactive
shell) stays ignored. Through 6.7.11 a kill left all three
names until `scripts/check.sh`'s reaper removed the dead pid's dir. SIGKILL cannot be caught, so
its leftovers are still the reaper's; on Windows, which has no POSIX signals, nothing is caught.

⚠ **Native Windows is out of scope for all of this**, as the git-dep flow always has been:
`sys_fork` does not exist there, so no git command can run. A pre-populated cache resolves with
a one-line warning that it was NOT verified, rather than failing with a reason that would be
untrue.

## Fuzzing with `--poison`

`cyrius fuzz --poison` builds every harness with `#define CYRIUS_POISON`, which turns the stdlib
allocators into poisoning ones (6.6.18, P6):

- **What is covered.** `alloc()` (the bump heap, its chunks and the `big` own-mapping path, on
  Linux, macOS and Windows), arenas, `fl_alloc`, and any `_a` API you hand `poison_allocator()` or
  `poison_allocator_over(inner)`. Each block gets a 32-byte LEADING and a trailing redzone filled
  with the poison byte (0xA5 by default; `poison_fill_set(b)` takes 1..255), sits on a live list,
  and is filled and quarantined when freed. agnos and cx `alloc()` are not instrumented (the seam
  still compiles there).
- **No address gets a second owner** (6.8.5), so a stale pointer is found where it is used, and not
  read as the new owner's value. A bump or arena block is never reused, across `alloc_reset()` too:
  the reset checks every block, and the heap goes on in fresh memory. (An arena of an `alloc_push`
  scope can have other blocks: below.) A freed `fl_alloc` block of up
  to 4096 bytes waits until 4,096 more were freed; a larger one never comes back. What the host does
  with the memory that was given back:

  | host | after `alloc_reset()`, and for a freed block past 4096 bytes |
  |---|---|
  | Linux, macOS | its pages are closed: any use of a stale pointer ends the harness with SIGSEGV (macOS: SIGBUS), and `cyrius fuzz` says so: `FAIL (killed by signal 11 SIGSEGV)` |
  | Windows, agnos | it is filled and kept: a stale read gives the fill, a stale write is `[after-free]` at the next sweep. Past 64 MB (agnos: 16 MB, eight mappings of 2 MB) for the heap, and as much for the large blocks, the oldest goes back, and a stale pointer older than that is not seen |
  | cx | the heap is rewound, as without the flag |

  So a harness may not rest on an address coming back, or read old memory after `alloc_reset()`. For
  a row about `fl_free` that must, `poison_queue_set(0)` (under `#ifdef CYRIUS_POISON`; it exists only
  there) lets a freed block be the next one at once and unmaps a large one, as before 6.8.5. If the
  address space is used up (a long run on riscv64, or a limit on it), closed addresses are given back,
  and one line on stderr says it, so no `alloc()` or `fl_alloc` that a plain build is given is refused
  for want of them. (Known for this are the last 64 mappings of the heap, the 4,096 blocks that wait,
  and the 64 largest ranges of older ones.) A mapping that another module makes itself, a thread's
  stack or one of `lib/mmap.cyr`, can be refused. Where no arena is left for a small `fl_alloc`, the
  blocks that wait may be issued again, and a line says that.
- **When a write is seen.** Every poisoned allocation checks the previous block's redzones; a full
  `poison_sweep()` runs each time the poisoned-allocation count reaches a power of two (from
  1,024 on); `assert_summary()` sweeps before it reports. You can call `poison_sweep()` yourself —
  it returns how many blocks are bad, plus one for each list that does not end (below).
  `alloc_reset()` looks at every block made since the last one, for nothing can later (6.8.5; it
  dropped them unread). A write to a freed `fl_alloc` block is reported, `[after-free]`, by a sweep
  while the block waits (6.8.5), and after that when it is handed out again (6.7.22) — `[header]`
  when it changed the word the free left its record in, the eight bytes below a plain block's
  pointer. No sweep visits a class list, so a write to a block that has waited and is never handed
  out again is not seen.
- **What happens.** The first overwrite prints one line on stderr —
  `poison: redzone overwrite — <alloc|arena|fl|seam> block <addr> (<req> bytes): <n> byte(s)
  changed [leading|trailing|after-free|header]` — and the harness exits **86**, a code reserved for
  poison. A harness that wants to keep going (to assert on `poison_violations()`, say) calls
  `poison_trap_set(0)`; one may also assert on the stderr line. Without the compile flag,
  `fl_poison_enable()` at run time poisons `fl_alloc` blocks and only counts.
- **A block linked twice.** A plain `fl_alloc` block freed twice (before poison mode was on) sits
  on its class list twice; `fl_alloc` refuses it the second time, while it is still live, with
  `poison: double free — fl block <addr> (<req> bytes)`, and takes the next block. A poisoned block
  freed twice is refused at the second `fl_free` with the same line (`(0 bytes)`: the first free
  filled its record of the request) and is never on its class list twice (6.7.19); so is a plain
  block freed twice once poison mode is on (6.7.22). A walk of a
  live list stops at the list's count, so a list that does not end — without the compile flag a
  poisoned block `alloc_reset()` re-issued with no `poison_forget_all()`, or an `inner` allocator reset directly
  under `poison_allocator_over` — is one line, `poison: <sweep|reset> stopped after N block(s):
  the <bump|fl|wrapper> list does not end`, counted and trapped like an overwrite (6.7.19; until
  then the sweep never returned, the automatic one included).
- **Reads.** An overread does not trap: the harness reads the fill and carries on.
  `--poison=ab` catches it by compiling and running every harness twice — fill 0xA5, then 0x5A
  (`#define CYRIUS_POISON_B`) — and passing only when both legs exit 0 with byte-identical stdout
  (`FAIL (A/B diverged at byte N)` otherwise). The A leg's output is echoed after the verdict, and
  a harness whose echo fails (a write to stdout that fails: a full disk, a closed pipe) FAILS by
  name, `FAIL: h.fcyr (its output could not be echoed whole: …)`, as a test does (6.7.21; until
  then it was counted a pass). It doubles the time, and a harness that prints
  timings or seeds from the clock diverges by itself. A harness may also compare a read against
  `poison_fill()`.
- **Arenas under poison** run their bookkeeping on the request, so `arena_used` /
  `arena_remaining` and every accept / refuse decision are the non-poison values, but an arena
  does not re-issue an address after `arena_reset` (one of an `alloc_push` scope: not before 4,096
  more frees, below) — do not assert pointer identity across a reset in a fuzz harness. Its header
  is 72 bytes, not 56: `alloc_used()` and, inside an `alloc_push` scope, `alloc_scope_used()` give
  the 16 back (6.7.19), but a scope's own allocator sees the 72-byte request — an arena scope's
  `arena_used` reads 16 more per `arena_new` made inside it.
- **An arena made or grown in an `alloc_push` scope** lives as long as in a plain build (6.8.5). The
  chunk that serves the request decides:
  - A chunk in the global heap, as from a scope over `default_alloc()`, `bump_allocator()`,
    `test_allocator()` or an arena of the heap: its blocks are the heap's, and die at `alloc_reset()`.
  - Any other, from `fl_allocator()` or a buffer or mapping of your own: each block is an `fl_alloc`
    block that the mode takes for itself, with both redzones. It outlives `alloc_reset()`, as the chunk
    does. The scope's allocator is asked for nothing more, so an arena fits a buffer as it does without
    the flag (but for the 16 bytes of its header). Until then these blocks were the global heap's too,
    and a program that was right in a plain build read another owner's memory after an `alloc_reset()`.

  An overwrite past such a block is reported by the next request, by a sweep, and by the arena's
  `arena_reset` and `arena_free`; `alloc_reset()` does not look at it, for it lives on. After its end
  the block waits as a freed `fl_alloc` block does: a stale read gives the fill (the table above says
  what a block past 3,920 bytes does); a stale write is reported as an `fl block`, at an address and a
  size that include the redzones; and the address may come back after 4,096 more frees. `fl_live_count()`
  and `fl_fail_after` do not count these blocks. An arena also ends with the memory its chunk stands in:
  the reset of an arena ends those made in a scope over it, and `fl_free` or `poison_free` of a buffer
  (or `free_via`, where one of the two serves it) ends those in the buffer. What does not hold:
  - An Allocator of your own that takes its memory back does not end the arenas in it for the mode: it
    cannot know. A stale pointer reads the old value until an `alloc()` in a scope is given the chunk's
    memory again. Every sweep still looks at the redzones, and never into your memory. The same holds for
    a mapping that you unmap yourself. There, call `arena_free` first, or the mode keeps the arena's
    blocks for good.
  - In a program that does not include `lib/freelist.cyr` such an arena serves the bytes of its chunk,
    as a plain build does: no redzones, no fill. One line on stderr says so, and the include brings
    them back. Nor does an arena end there with the memory its chunk stands in, the heap's included:
    after the reset of the outer arena, a stale pointer into the inner one reads the old value. All
    this, unsaid, on cx, which has no `fl_alloc`, and when the kernel has no memory left.
- **NOT covered:** a read that jumps a whole redzone into a live neighbour, a read past a logical
  bound inside one allocation, a copy from one block's redzone into another's (fill onto fill: no
  byte changes, so both `--poison=ab` legs agree — the shape a copy loop running one element past
  two exact blocks makes), stack and static memory, agnos and cx (an address may come back there,
  too). There are no guard pages.

The switch underneath is the environment variable `CYRIUS_POISON`, read by every compile (`cycc`
included, on every target) the way `CYRIUS_BOUNDS` and `CYRIUS_COVERAGE` are: `1` on; `0`, empty or
unset off; any other value refused by name (`CYRIUS_POISON must be 0 or 1 (or unset): <v>`), rc 1,
nothing written. On, the compiler predefines `CYRIUS_POISON` for `#ifdef`. `--poison` hands the
compiler `CYRIUS_POISON=1` ahead of whatever the shell exported, so it wins over an inherited `0`.
(Before 6.7.11 any set value — `0` and an empty one included — turned the mode on.)

**Routing your own allocator through it.** A hook-style seam points at `poison_alloc` (the
`fn(n): ptr` shape — `sd_alloc_set(&poison_alloc)` for sadish's); an `_a` API takes
`poison_allocator()` (`vec_new_a(poison_allocator())`); an existing Allocator is wrapped with
`poison_allocator_over(inner)`, which zeroes what it hands out and checks and forgets its blocks on
reset. The seam needs no compile flag; after `alloc_reset()` such code calls `poison_forget_all()` to
drop the live list. Inside an `alloc_push` scope, `poison_alloc` still draws from the global heap (its
blocks stay listed, and a scope's reset would re-issue them); to poison what a scope serves, push
`poison_allocator_over(<the scope's allocator>)` and reset through the wrapper (6.7.19). A wrapper
(or, under the flag, an arena) made inside a scope whose memory outlives `alloc_reset()` — a static
buffer — keeps working after it: `poison_forget_all()` also drops every wrapper's and arena's list
of the blocks it handed out from the global heap, which died there, so its next reset
leaves the bytes `alloc()` has since put there alone (6.7.19). `alloc_reset()` never fills a wrapper's
blocks: their memory is `inner`'s, and what a program keeps in it outlives the reset (6.8.5).
`poison_reset()` resets the violation counter only.

## Linter

```sh
cyrlint myfile.cyr                                  # lint a file
cyrius lint src/*.cyr                               # lint N files in ONE cyrlint run
cyrius lint --strict src/main.cyr                   # exit 2 when there are warnings
cyrius lint src/main.cyr --strict-deferrals         # exit 2 on an UNTRACKED deferral marker
cyrius lint --exit-with-count a.cyr b.cyr           # exit = TOTAL warnings over all files, clamped to 255
```

`--exit-with-count` means the same thing through `cyrius lint` and through `cyrlint`: the
warning count summed over every file, clamped to 255 (an exit code is 8 bits — 256 used to
exit **0**). An unreadable file always forces a non-zero exit, even when the count is 0.

A bare `cyrius lint` (no file) prints usage and exits 1 — it does not lint the stdlib. Flags
may appear **in any position**, an undeclared `-`-prefixed token is an error that names it, and
every file you pass is linted (⚠ before v6.6.5 it linted the FIRST one and reported that verdict
for the lot). See
`docs/development/issues/archived/2026-09-16-mabda-lint-wrapper-drops-strict-deferrals.md`.

**A file the compiler refuses is not linted (6.5.19).** Before its rules run, `cyrius lint` compiles the file alone —
no manifest, no stdlib, `--allow-undef --syntax-only` — and when the compiler refuses it, lint says *does not parse or
compile, so lint checks were NOT run*, forwards the compiler's errors and exits 1. A module of a project is linted
alone, so an error that only says another file of the unit is missing is not a refusal: a struct a sibling module
declares (*no struct type in scope for ..*, a field's *unknown type '..'*, and — 6.7.20 — a type argument's, `f<Sq>(p)`,
`var b: Bx<Sq>;`), a const or enum constant in a const context,
a stdlib include the manifest supplies (*.. requires include "lib/math.cyr"*; a capturing closure's, an async fn's
and `await`'s *.. needs include "lib/alloc.cyr"* / *"lib/async.cyr"*, 6.7.20; it was refused), and a trait a sibling
declares — an `impl` of it, a bound naming it, and a bounded generic's type argument whose `impl` a sibling holds
(6.7.20; each was refused). A real error beside one of them still refuses the file. The cost is the same for each: such
a name misspelled (or an include left out) in a one-file project lints clean, and `cyrius build` refuses it.

Rules: trailing whitespace, tabs, line length >120 chars, camelCase
fn names, unclosed braces, **global-init forward-ref** (v5.7.32 —
warns when a top-level `var X = expr;` reads a var declared LATER in
source order whose initializer runs at startup; cyrius runs those in
declaration order so the forward ref silently evaluates to 0 at runtime;
a constant or an address draws none, below).
`#skip-lint` on a line exempts it from all rules — for a line that is long
only because of a string literal, split the literal instead
([string literals joined by `+`](#string-literals-joined-by--6719), 6.7.19),
which keeps every other rule on. Brace tracking
skips strings and comments. Identifier scanning is also string-
literal-aware as of v5.7.36 — `var MSG = "FLAG_LATER not yet
defined"; var FLAG_LATER = g();` does NOT trigger the forward-ref
rule because `FLAG_LATER` is inside a `"..."` literal.

**The forward-ref rule warns only on a zero (6.8.1).** A later global whose initializer the compiler emits as data
holds its value from program start, and the address of a global is fixed at link time, so neither draws a warning:

```cyrius
struct P3 { x; y; z; }
struct W { p: *P3; n; }
var A = N + 1;           # no warning: N is data, A is 6
var P: *P3 = GB;         # no warning: an inline struct's name in a `*P3` slot is its address
var Q = W { n: 2, p: GB };   # no warning: a field, an argument or `&GB` the same
var Y = GB.y;            # warn: GB is filled at startup, Y is 0
var B = R;               # warn: B is 0
var N = 5;
var GB: P3 = P3 { g(), 2, 3 };
var R = g();
```

"Emitted as data" is the compiler's own judgement: cyrlint is built from the files the compiler folds a global's
initializer with. It reads the constants, enums and structs of the files the linted one includes, found from the current
directory and then beside the file; an initializer that names something it finds in neither is taken to run at startup.

**A test's lost summary (6.8.7).** `assert_summary()` returns the number of failures. `cyrlint` names a call of it in a
fn whose result reaches no `return`, no exit (`syscall(60, ..)`, `sys_exit(..)`, any name with `exit` in it), no
condition, no other call and no place that outlives the fn (a global, a field, an element), there or through the name
it is bound to: that test exits 0 whatever fails. `cyrius test` reads the summary's line as well and fails it; `cyrius
fuzz`, a script or a CI step that reads the exit code takes it for green. A print of the result does not count;
`assert_summary();` followed by an exit that is not given 0 does.

**Bare-array overruns and write lengths (6.7.11).** A bare `var a[N]` in a function is N
**bytes**, rounded up to 8 ([Arrays: byte vs slot sizing](#arrays-byte-vs-slot-sizing-v621)),
and the compiler refuses `a[i]` on it, so the overrun left to make is the explicit offset.
`cyrlint` records each local of a fn body, scoped to its block, and warns on a
`load8/16/32/64(&a + K)` or `store8/16/32/64(&a + K, ..)` — K an integer literal, or no `+ K` at
all — whose K plus the access width runs past those bytes: `var a[16]; store64(&a + 16, 3);`
draws ``store64(&a + 16) reaches bytes 16..23 of local `var a[16]`, which is 16 bytes …``. Since
6.7.12 N is read as the compiler reads it for the shapes a line scanner can see: an integer
literal, a `const NAME = <literal>;`, an enum constant with a literal value (bare or `E.X`), and
`+ - *` over those (`*` first) — `var a[BUF]`, `var b[Sz.SMALL]`, `var c[4 + 4]` — and the
warning names the spelling and its value (``of local `var a[BUF]` (N = 8)``). A top-level bare
`var g[N]` is N i64 slots (N * 8 bytes) and is checked in every fn whose own local or parameter
does not shadow the name (``of top-level `var g[2]`, which is 16 bytes``); before 6.7.12 only a
literal N in a function was checked. A typed local (`var a: i64[4]`), a scalar or a size it
cannot read (`sizeof`, a `const fn` call, parentheses, a name from another file, a const or
enum constant defined twice with two values) shadows the name and is not checked. An intended
offset is marked with `# lint: offset-ok` on the line of the call's name.
And a write of a string literal with a literal length — `syscall(SYS_WRITE, fd, "…", N)` (or
`syscall(1, …)`), `sys_write(fd, "…", N)`, `_aw_write(fd, "…", N)` — warns when N is not the
literal's byte length (`write length 5, but its literal is 6 bytes …`): a raw byte counts once,
so an em dash `—` is 3, and an escape counts what the lexer stores (`\n` 1, `\xHH` 1, `\u…` its
UTF-8 length). `#skip-lint` exempts a line from both rules; `# lint: offset-ok` does not
silence a write.

**Rules see across line breaks (v6.6.5).** A cyrius string may hold a raw newline, and the
brace counter carries "inside a string" from one line to the next (it used to reset, which
gave every `src/main*.cyr` a false `unclosed braces`). The forward-ref rule scans the whole
initializer up to its `;`, so a wrapped one is checked too:

```cyrius
var A = 1 +
    B;              # warn line 1: global var init refs 'B' declared at line 3
var B = g();        # A is 1 at runtime, not 1 + g()
```

The untracked-deferral rule (`--strict-deferrals`) reads a **comment paragraph** — consecutive
comment-only lines, plus a code line's trailing comment and the comment lines continuing it —
joined with one space, so a term wrapped by a formatter is still seen (`a later` / `bite`,
`for` / `now`, `follow-` / `up`). The terms: `NOT_IMPLEMENTED`, `SCAFFOLD`, `TODO`, `FIXME`,
`XXX` (exact case, and not after a letter or digit: `0x197XXX` and `\uXXXX` are placeholders,
not markers — 6.7.19; they were reported) and `deferred`, `follow-up`, `for now`, `not yet`,
`later bite`, `future bite`, `out of scope` (any case, any run of spaces). A **tracking pointer** —
`CHANGELOG`, `roadmap`, `docs/`, `issue`, `See `, or a version such as `v6.6` / `v0.8.0` —
counts only on a line the term itself touches; a pointer elsewhere in the paragraph does not
track it. A blank `#` line, a code line or a `#skip-lint` line ends the paragraph.

The same across-the-line reading covers the other statement shapes the compiler accepts:
a declaration header wrapped anywhere (`var` / `A = 1 + B;`, `var A:` / `i64 = …`,
`var A` / `: i64 = …`, `var A` / `= 1 + B;`, past comment lines), a `pub var` / `public var`
declaration, a second `var` after a `;` — on the same line, or after an initializer that
wrapped — and a declaration after a `}` (`fn h() { … } var A = 1 + B;`) are all checked by
the forward-ref rule, which compares declaration ORDER, so `var A = B; var B = g();` on one
line warns too; `sys_open (p, 0, 0)` and `syscall` followed by `(` on the next
line are calls to the sys_open/getdents notes; `pub fn`, `public fn` and `#inline fn` names get
the snake_case check (it used to see only a line-initial `fn `), and `cyrdoc --check` counts
them too (it also used to read only the first 64 KB of a file) — and, since 6.7.11, a
`const fn`, an `async fn` and a `#deprecated("…") fn`: cyrdoc and `cyrius_type_audit` read a
declaration with the same reader as `cyrius header`, `coverage` and the LSP
(`cbt/srcscan.cyr`), so an undocumented public `const fn` now fails `cyrdoc --check`.
`cyrius header`, `cyrius api-surface` and the LSP balance a generic type's `<` `>` in a
parameter (`p: Pair<i64, i64>` is one parameter; after the parameter's `=` a `<` is the
operator), and `cyrius header` writes a variadic tail as C's `...` and a fully variadic
`fn f(...)` as `f(void)`. Since 6.7.12 `cyrius_type_audit` counts a generic fn (`fn g<T>(a: T)`,
blanks around the `<..>` allowed as the compiler allows them; it required the `(` right after
the name, so a public generic fn was missing from its counts), and `cyrius api-surface` writes a
variadic fn as `name/MIN-` — `va/1-` for `fn va(n, ...)`, `zv/0-` for `fn zv(...)`: the `...`
tail is no parameter, and the open upper bound (6.7.7's `name/MIN-MAX` form for trailing
defaults) keeps it apart from a fixed fn of the same count (it read `va/2`, `zv/1`). Since 6.7.11 `cyrius header` also reads a fn's RETURN type (it printed
`cyr_val f(..)` for every fn): a scalar, a pointer, `Str` and a struct of 8 bytes or less stay
`cyr_val`; a struct of 9-16 bytes and a `dyn Tr` are `cyr_val2` (two int64 words, as cycc returns
them in rax:rdx / AAPCS64 x0:x1) under `#ifndef _WIN64` — Win64 C returns 16 bytes through a hidden
pointer, so there the fn gets a comment and no prototype; a two-value return `(T1, T2)` is
`cyr_val2` on x86_64 SysV only (`#if defined(__x86_64__) && !defined(_WIN64)`: cycc lands the
second value in x0:x2 on aarch64, where C reads x0:x1); a struct over 16 bytes is `cyr_valN` (N
words, the size rounded up: the callee writes whole words), returned by value through the hidden
result pointer cycc uses too (SysV rdi, AAPCS64 x8, Win64 rcx); and a return the tool cannot size
from the file itself — another file's struct, a generic instance, a struct holding one, a struct
declared twice or whose fields sit under `#ifdef`, three values (rax:rdx:r8) — is refused by name
on stderr with no prototype, and the verb exits 1. Since 6.7.12 so is a SIMD vector return (D24:
``'rv2' returns 'f64v2': a SIMD vector return, which no C11 return type carries``) — it printed
`cyr_val`, which C reads from rax / x0, and a C vector type is a compiler extension; make such a fn
private, or return its lanes another way, to generate a header for the rest of the file. Since
6.7.13 a SIMD vector PARAMETER is refused the same way (``'pv' takes 'v: f64v2': a SIMD vector
parameter, which no C11 type carries``): cycc receives it in a vector register (xmm / v), where the
printed `cyr_val v` had a C caller pass it in rdi / x0. A pointer to a vector (`v: *f64v2`) and a
`: Result` / `: Option` / `: Tagged` parameter (one word, the tag) stay `cyr_val`.
Since 6.7.14 a parameter list that wraps lines (`fn f(a, b,` / `  c): i64 {`) is read to its own
`)`: the header printed the first line's parameters alone (`tls_native_hkdf_expand_label`, nine
parameters over two lines, came out with four), rc 0, and a vector parameter on a continuation line
was not refused.
Since 6.7.12 a `: stack` enum's return is the pair it is (D23): `: Result`, `: Option`, `: Tagged`
(and a file's own `enum E: stack`) are `cyr_val2` with the tag in `w0` and the payload in `w1`, on
x86_64 SysV only — cycc returns the pair in rax:rdx there and on Win64 (where C passes a hidden
result pointer), and in x0:x2 on aarch64 (C reads x0:x1) — so `lib/process.cyr`'s `run`,
`run_capture`, `spawn` and `wait_pid` are `cyr_val2`. A fn whose signature says a word (no
annotation, or `: i64`) but whose body returns the pair — `return Ok(x);` (any payload
constructor of the stdlib's Result / Option / Either or of the file's own stack enum; a nullary
`None()` returns its tag alone), or `return f(..);` of a fn of the same file that returns it,
followed to a fixpoint — is refused by name (``'mk' returns a `: stack` enum's (tag, payload)
pair through 'Ok(..)', which its signature does not declare …``), rc 1: a source scanner cannot see
that pair from the signature. Since 6.7.13 the same holds for a `?` on such a call
(`var v = parse(x)?;` — its Err path returns the callee's pair, so the compiler makes the fn
pair-returning): refused as ``… pair through 'parse(..)?' …``, followed to the same fixpoint.
Declare such a fn `: Result`, `: Option` or `: Tagged`, or make it
private. A closure's own `return` or `?` is not the fn's (a block or an expression body); a pair
reached through another file's fn or a method is not seen — so cyrius's own lib declares its
wrappers: lib/result.cyr's `ok_via` / `err_via` (6.7.13) and lib/net.cyr's `sock_send_a` /
`sock_recv_a` (6.7.14, which return theirs) are `: Result`, `cyr_val2` in the header.
Sizes are cycc's `sizeof`, field by field: a bare `Vec` field is the file's own `struct Vec` when
one is declared above it, else the 8-byte handle (as `Vec<T>` always is); one whose `struct Vec` is
declared below it is refused by name, as cycc refuses it (6.7.13).
Whitespace at the end of a
line INSIDE a multi-line string, and blank lines inside one, are string data — neither the
trailing-whitespace rule nor the blank-line rule warns on them.

**The preprocessor reads it the same way (v6.6.6).** A line inside a multi-line string that
begins with `#ifdef` / `#ifndef` / `#if` / `#else` / `#elif` / `#endif` / `#ifplat` /
`#endplat` / `#define` / `#@file` / `#@srcline` / `#ref` is string DATA. Until 6.6.6 it was
EXECUTED: the directive line and any false branch vanished from the string data, silently and
with no diagnostic — `"ab` / `#ifdef NOPE` / `cd` / `#endif` / `ef"` compiled to the bytes
`ab\n\n\n\nef`. The four line-oriented passes now share one state machine (`PP_LEXST`) whose
string state crosses newlines, so a string literal means what it says wherever it starts. The
fourth is the `#host_only` scanner: an included file holding `var doc = "intro` / `#host_only` /
`end";` used to be recorded as a host-only module, so every `--target=…-bare-metal-elf` build
that pulled it was refused. A `#host_only` really at column 0 still annotates the file.

**And so does macro expansion (v6.6.6).** A `#define NAME(a) …` macro is expanded only where an
IDENTIFIER STARTS and only outside a string literal. Until 6.6.6 the macro pass — the FIFTH, and
the one the sentence above did not cover, because it is byte-oriented rather than line-oriented —
matched the name anywhere: `myID(5)` with `#define ID(a) (a)` in scope was rewritten to `my((5))`,
so a program with both `myID` and `my` defined silently CALLED THE WRONG ONE, and `"ID(5) literal"`
lost two bytes of its own data. Both are fixed; a name that merely ends an identifier, and a name
inside a string, are now left alone.

**A diagnostic past an expansion points into the source (6.7.17).** A macro call and a `#derive`'s generated fns
(written onto the line of the declaration's closing `}`) are expanded in-line, and an error later on that line reports
the column as the source has it, with the source line as its excerpt: `var x = ADD(1, 2) + zz;` is `2:21` under `zz`,
and `struct Q { y; } var w = zz;` after `#derive(accessors)` is `2:25`. A token the expansion itself produced is
reported at the call (or just past the declaration's `}`). Through 6.7.16 the column was the expanded line's — `2:39`
and `2:258` — and the excerpt showed the expansion.

**Nothing in a `#` comment is a macro call (6.8.2).** `# M(a, b) adds` above `#define M(a) a` is prose, whatever its
brackets do. Through 6.8.1 a call in a comment that closed on its line was expanded, and that line stopped the compile
(`takes 1 argument, given 2`); before 6.6.6 a `(` left open in a comment took the code below it, down to the next `)`,
with exit 0 and no message. A comment inside a call's arguments is a comment too, and so is one at the end of a body:

```
#define SET2(a, b) a; b   # two statements
var x = 0;
var y = 7;
SET2(x = 1   # first, x
, y = 2);
syscall(60, y);
```

exits with 2. Through 6.8.1 the comment's text went into the expansion: `y` kept its old value, silently. An ATTRIBUTE line
(`#inline fn f(): i64 { return N(5); }`) is not a comment, to the preprocessor any more than to the lexer (v6.6.20), so a
macro call there expands like anywhere else in code, one whose arguments wrap onto the next line included.

**What an expansion writes (6.8.2).** A parameter's name in the body is replaced where it is a whole word: with
`#define M(a) (xa + a + 0xa)` only the middle one is. Through 6.8.1 the end of a longer name, of a keyword and of a number
was replaced as well (`M(1)` read `x1` and `0x1`). A string or char literal in the body stays as it is written: with
`#define M(a) (a + 'a')`, `M(1)` is 98 (50 through 6.8.1: the `a` in the quotes became the 1). One in an argument keeps
its bytes, a newline or a CR in it included; through 6.8.1 each was a blank. A literal left open in a call is the lexer's
error, at the literal: `var s = M("abc);` is `unterminated string literal` at column 11. The result is not read for macros
again: a macro named in an argument or in another macro's body is an `undefined function`.

⚠ **A `#` is not always a comment.** `#naked`, `#inline`, `#pure`, `#io`, `#alloc`,
`#must_use`, `#regalloc`, `#deprecated`, `#assert` and `#pe_import` are attribute TOKENS, and
the lexer keeps reading the line after them — so `#naked fn isr() {` opens a real brace.
`cyrlint`, `cyrfmt` and `cyrdoc` read them as the lexer does (v6.6.5; before that
`#naked fn f() {` drew false `unmatched closing brace` warnings and `cyrius fmt` rewrote the fn
body flush left), and since v6.6.20 so does the preprocessor, from the lexer's own list. Before
that it read the rest of an attribute line as a comment, so a string literal there that ran onto
the next line (`#assert ok, "first` / `second"`) put it one quote out of step for the whole of
that next line: a real `#ifdef` there was skipped, a `#define` inside the string was executed,
and a forged `#@file` marker got past the guard that keeps `private` honest.

An attribute name ENDS at a word boundary: the next byte must be whitespace or end of input.
Anything else and the `#` opens an ordinary comment, so `#ioctl numbers`, `#allocator notes`,
`#assertion holds`, `#naked-eye check` and `#io(fd) reads a byte` are all comments and compile
to the same bytes as `# ioctl numbers` does. ⚠ Until v6.6.6 the lexer matched these names as
byte PREFIXES with no boundary, so those same lines did NOT compile — `#ioctl numbers` lexed as
`#io` + the identifier `ctl` and reported `expected '=', got identifier 'numbers'`, pointing at
the comment's second word. That was a lexer defect written up as if it were a language rule
("put a space after the `#`"); it is fixed, and the boundary is the rule.

**Preprocessor directive names end at a word boundary too (v6.6.6).** `#endif`, `#endplat`,
`#host_only`, `#derive(…)` and `#@srcline` are matched with the same rule, so `#endifoo note`
and `#host_onlyish note` are comments. Until 6.6.6 they were byte prefixes, and there the
failure was **silent rather than a diagnostic**: `#endifoo note` inside a skipped `#ifdef`
CLOSED the conditional, so the code that should have been skipped was compiled into the binary;
`#derive(Serialize)x note` armed the derive machinery and changed the emitted bytes (it is a comment; a `#derive(..)`
line with an unknown word is [an error](#derive-applies-to-a-struct-or-an-enum--nothing-else), 6.7.23);
`#host_onlyish note` in an included module refused every `--target=…-bare-metal-elf` build; and
`#@srclinex 10` shifted every diagnostic in the file by one line. `#else` carried the rule from
the start, which is why it was the only one that behaved.

**Three attribute names also end at `(`**: `#deprecated("…")` and `#pe_import(…)`, where the parenthesis
is part of the syntax, and `#assert(…)`, where it is NOT — the compiler rejects that form with
`#assert: expected constant expression`, and it stays a loud error on purpose rather than
becoming a silent comment, because a dropped compile-time assertion is worth more noise than a
rare prose comment opening `#assert(`. For the other seven, `#pure(ly) awesome` and friends are
comments. (v6.6.6's first cut took `(` as a boundary for all ten, which left `#io(fd) reads a
byte` failing with `unexpected '('` — the filed defect, one input class narrower.)

**What `cyrdoc` reads as a fn's doc (6.7.21).** The whole contiguous `#` comment block directly
above the fn. Attribute lines (`#inline`, `#must_use`, `#deprecated("…")`) and preprocessor
directive lines (`#ifdef X`, `#endif`, `#define`, `#bounds`, `#derive(…)`, …) between the block
and the fn are stepped over; the block stops at a blank line, at a code, attribute or directive
line, and at a banner — `#` plus at least one `=`, `-`, `#` or `*` and nothing else but blanks
(`# =====`, `# ---- ----`). A bare `#` (or `#` plus blanks) is a paragraph break inside the doc
(an empty line in the markdown, dropped at the block's ends); a titled divider such as
`# ---- Parsing ----` is doc text. Until 6.7.21 the markdown carried only the ONE line directly
above the fn, so a multi-line doc came out as its last line, and a directive line read as a doc
comment (`#endif` above a fn was its whole documentation). `cyrdoc --check` counts a fn documented
when a doc line sits directly above it, past attribute and directive lines — so a directive alone
documents nothing, and a banner right above the fn still counts (its markdown entry has no text).
Since 6.7.22 the block above a line is the doc of every fn that starts on it, a comment inside a body that
the same line closes (`} fn next(..) {`) is nobody's, and a signature that wraps is one line of markdown.

## Ref Directive

```
#ref "config.toml"
# Reads a TOML file and emits key/value pairs as global variables
# Processed by the preprocessor: the entry file's in PP_REF_PASS, an included file's in PP_IFDEF_PASS
```

A `#ref` works in an included file as in the entry file (6.7.17, the user's D100, 2026-10-22): its
keys become that file's top-level variables, and its file name resolves as the same file's
`include` names do (from the entry file's directory). Through 6.7.16 only the entry file's `#ref`
lines were expanded; in an included file the line was a comment, and a use of its keys was
*undefined variable*. A `#ref` inside a skipped `#ifdef` arm is not read.

The quoted filename is required, and it must follow `#ref ` immediately. A line that merely
*begins* `#ref ` and has no quote is an ordinary comment — `#ref counting is fine` is prose and
compiles to the same bytes as `# ref counting is fine`. ⚠ Until v6.6.6 it was not: the pass
consumed the five bytes `#ref ` the moment the line matched and only then looked for the quote,
so the comment reached the lexer as `counting is fine` and was parsed as code. It was invisible
unless the same file also held a real `#ref "x"` (only that triggers the pass's copy-back), and
then the comment's neighbour failed with an error naming a word from the middle of the comment.
`include ` had the same shape and now reports `include expects a quoted filename` instead of
passing mangled bytes on.

A `#ref` is a whole line, as an include is: after the file name only blanks, one `;` and a `#`
comment may follow. Anything else is refused at its first character (6.7.17, the user's D92,
2026-10-22):

```text
error:<source>:1:16: expected the end of the line after a #ref's file name
```

for `#ref "f.toml"; var y = 2; syscall(60, ka + y);` — through 6.7.16 the rest of the line was
dropped unread (with `ka = 5` in f.toml that program exited 5, not 7). Put each statement on its
own line. The declarations a `#ref` emits all sit on its own line, so the lines after it keep their
numbers in diagnostics (through 6.7.16 each key took a line, and every later line was numbered off
by the key count less one).

## Inline Assembly

```
# Raw bytes
asm { 0x90; }                    # nop

# Mnemonics (kernel instructions)
asm { cli; }                     # Clear interrupts
asm { sti; }                     # Set interrupts
asm { hlt; }                     # Halt CPU
asm { mov cr3, rax; }           # Load page table
asm { lgdt [rax]; }             # Load GDT
asm { lidt [rax]; }             # Load IDT
asm { iretq; }                  # Return from interrupt
asm { int 3; }                  # Software interrupt
asm { invlpg [rax]; }           # Flush TLB entry
asm { in al, dx; }              # Port input
asm { out dx, al; }             # Port output
asm { wrmsr; rdmsr; cpuid; }    # System instructions
```

`in` and `out` take the accumulator (`al`, `ax` or `eax`) and `dx`, and the accumulator's width is
the encoding: `in al, dx` EC, `in ax, dx` 66 ED, `in eax, dx` ED; `out dx, al` EE, `out dx, ax`
66 EF, `out dx, eax` EF. Any other operand (`in bl, dx`, an immediate port `in al, 0x60`) is
refused, naming it. aarch64 and riscv64 have no `in` / `out`, and cx no inline asm; each refuses `in` by name.
(6.7.14: `in` was `unexpected in`, because it lexes as the for-in keyword, and both instructions
ignored their operands, so `out dx, eax` assembled as `out dx, al`.)

`lgdt`, `lidt` and `invlpg` take one 64-bit register in brackets (`[rax]` to `[r15]`); `mov` moves
between a control register (`cr0`, `cr2`, `cr3`, `cr4`, `cr8`) and a 64-bit register, either way
round; `ltr` takes a 16-bit register (`ax` to `di`, `r8w` to `r15w`); `int` takes a vector from 0 to
255. Each encodes the operand it names: `lgdt [rbx]` is 0F 01 13, `lgdt [r12]` 41 0F 01 14 24,
`mov cr8, rax` 44 0F 22 C0, `mov rbx, cr3` 0F 20 DB, `ltr bx` 0F 00 DB. Any other operand is
refused, naming it: `mov cr9, rax` names `cr9`, `int 256` names `256`, `ltr eax` names `eax`.
(6.7.15: each encoded `rax` or `ax` whatever the source named, so `lgdt [rbx]` loaded the GDT from
`[rax]` and `mov cr8, rax` wrote CR0, and `int` kept the vector's low 8 bits, so `int 256` was
`int 0`.)

`param_load(reg, idx)` loads parameter `idx` (the first is 0) from its prologue slot into a 64-bit register named
whole, `rax` to `r15`: `param_load(rax, 0)` is 48 8B 45 F8. Any other operand is refused, naming it:
`param_load(raxx, 0)` names `raxx`, `param_load(r8d, 0)` names `r8d`. (6.7.16: the first letters
decided, so those loaded `rax` and a 64-bit `r8`.)
Whatever else has a slot does not count: the hidden pointer of a struct result, a vector parameter's other slots, a closure's
environment (6.8.1; the index was the slot's through 6.8.0). ⚠ Two uses are not refused and do not load a parameter: in a
`#naked` fn, which has no frame, read the argument where the call put it (the table under `#naked`, a body with no
frame); an index past the last parameter reads a local.

`idx` counts parameters, not frame slots: a struct over 8 bytes passed by value
is one (its address is loaded), and so is a vector (its first 8 bytes are). In a closure it counts the closure's
own. (Before 6.8.1 it counted slots, so the parameters of a function that returns a large struct or an
`f64v4`, those behind a vector parameter, and those of a closure that captures loaded a neighbour; a
coroutine's loaded whatever the stack held.)

A mnemonic is matched by its whole name, and one the assembler does not have is refused, naming
it: `asm { clix; }` is `unknown x86 asm mnemonic 'clix'`, and on aarch64 `asm { nopx; }` is
`unknown aarch64 asm mnemonic 'nopx'`. (Before 6.7.14 the first letters decided, so `clix`
assembled as `cli`, `inb al, dx` as `in al, dx` and `nopx` as `nop`.)

On aarch64 the mnemonics are `svc` (`svc #0`: a `#` starts a comment, so the immediate cannot be
written), `wfi`, `wfe`, `nop`, `ret`, `eret`, `param_load(reg, idx)` and the barriers `dmb`, `dsb`
and `isb`. A barrier takes its option after it: `dmb` and `dsb` take `sy`, `st`, `ld`, `ish`,
`ishst`, `ishld`, `nsh`, `nshst`, `nshld`, `osh`, `oshst` and `oshld`, and `isb` takes `sy`. A bare
barrier is the full-system one, `sy`. `param_load` takes `x0` to `x30` by its whole name, and any
other operand is refused, naming it (6.7.16: `param_load(x31, 0)` loaded `x3`, and
`param_load(x0abc, 0)` loaded `x0`).

On riscv64 (6.8.1) they are `nop`, `ret`, `ecall`, `ebreak`, `wfi`, `sret` (6.8.4: back from a trap, as aarch64's
`eret`), `fence.i`, `fence.tso`, `fence` and `param_load(reg, idx)`. `fence` takes what has to be done before it and
what may only be done after it, each some of the letters `iorw` in that order: `fence rw, w`. Alone it is the full one,
`fence iorw, iorw`. `param_load` takes an integer register by its ABI name (`a0` to `a7`, `t0` to
`t6`, `s0` to `s11`, `ra`, `sp`, `gp`, `tp`, `fp`), and writes no other register. A block's raw bytes may be a
compressed instruction's two, and may end on one: the program runs on past it.

```
#ifplat aarch64
asm { dmb ish; }                 # D5033BBF  inner-shareable data memory barrier
asm { dsb sy; }                  # D5033F9F  full-system data synchronization barrier
asm { isb; }                     # D5033FDF  the same as isb sy
asm { dmb; }                     # D5033FBF  the same as dmb sy
#endif
```

The next instruction is never read as an option, so `dmb`, `dsb` and `isb` on three lines are three
barriers. A word the barrier has no option for is refused, naming it: `dmb foo` names `foo`, and
`isb ish` names `ish`. `wfe` is D503205F. (6.7.15: a barrier took no option, so the `#ifplat` example's
`dmb ish` was `unknown aarch64 asm mnemonic 'ish'`; and the bare words were wrong: `dmb` and `isb`
encoded the reserved option `#0`, which runs as `sy`, `dsb` was SSBB, a speculative-store-bypass
barrier rather than a data synchronization barrier, and `wfe` was an MSR to a system register,
UNDEFINED at EL0.)

## Kernel Mode

```
kernel;                          # Emit a bare-metal ELF (multiboot1 on x86_64)
# Rest of the file is kernel code
# Entry point on x86_64: 32-bit boot shim → 64-bit Cyrius code
# Boot: qemu-system-x86_64 -kernel build/kernel -serial stdio
```

`kernel;`, `shared;` and `object;` belong to the build's **entry file**, above its first statement. In a file it
includes, or a `[build] modules` file, the line is refused by name, as a `#bounds` there is: it switches the whole
program's output, so a library must not be able to (6.7.22; until then a dependency holding one turned the program into
a kernel image, a shared object or a relocatable, and the build said `OK`):

```text
error:lib/dd.cyr:1:1: `shared;` must sit in the build's entry file - it switches the whole program's output
    shared;
    ^
```

A bare-metal `--target` makes a kernel image of any source, with a `kernel;` line or without one:
`--target=x86_64-bare-metal-elf`, `--target=aarch64-bare-metal-elf`, and riscv64's two below. `[sections] base` in
cyrius.cyml is where the image is loaded. The build says where it is entered, as the file it wrote says it:

```text
compile src/kernel.cyr -> build/kernel [x86_64] OK (664 bytes)
  kernel: entry 0x1000a8, load base 0x100000 (x86_64 ELF64 multiboot2)
```

Through 6.8.3 that line was worked out from cyrius.cyml alone, so it was wrong when the base came from the shell's
`CYRIUS_KERNEL_BASE`, when the compiler did not take the base (`"0X200000"`), and with `--pie`.

The base is a string, `0x` and hex digits: `base = "0x200000"`. The compiler itself reads it in `CYRIUS_KERNEL_BASE`. One it
cannot read is refused on x86_64, aarch64 and riscv64 alike, and no image is written (6.8.5): a decimal number, `0X`, any other
text, 0, a number of more than 64 bits. Through 6.8.4 x86_64 and aarch64 linked such a kernel at the default, and all three took
the low 64 bits of a longer number, without a word:

```text
error: CYRIUS_KERNEL_BASE=40300000 (`[sections] base`) is no load address for a kernel image: write a 64-bit hex number above 0, as 0x80200000
```

An x86_64 `kernel;` source built without a `--target` or `--pie` is an ELF32, whose addresses are 32 bits wide. An image
that does not end by 4 GiB is refused, and nothing is written (6.8.6). The end counts the zero globals and the 64 KB after
them. Through 6.8.5 such an image was loaded at the low 32 bits of the base, while its code read the globals at the whole
address:

```text
error: CYRIUS_KERNEL_BASE=0x140300000 is no load address for this ELF32 kernel image, which must end by 4 GiB: write a lower one, or set CYRIUS_ELF64_KERNEL=1 for an ELF64
```

`--target=x86_64-bare-metal-elf` writes an ELF64, which takes such a base. That build reads `[sections] base`; one without
a `--target` takes its base from `CYRIUS_KERNEL_BASE` alone.

With no base, or an empty one, the default holds: `0x100000` on x86_64, `0x40000000` on aarch64, `0x80200000` on riscv64.

An aarch64 kernel can be linked in the upper half: `base = "0xFFFF000043000000"`. The stack and each address its code holds,
of a global, a string or a fn, are there too (6.8.6). Through 6.8.5 their top 16 bits were 0, so with no lower half mapped
the kernel faulted at its first push. The loader maps the memory and turns the MMU on before it enters the image.

A call through a value (`fncall1`, `callptr`) works in a kernel in either half, with its heap in either half, on x86_64,
aarch64 and riscv64 (6.8.6). A capturing closure is told from a fn's address by its top bit, and in a kernel's ELF or flat
image that bit is flipped, not set: a value is a closure when its two top bits differ, as those of no address do. Through
6.8.5 an x86_64 or riscv64 kernel in the upper half faulted at a call through `&f`, and all three at a closure whose
environment was there.

An `object;` or `shared;` file keeps the set bit, and so does a PE with a `kernel;` line (a UEFI application). With code and
heap in the lower half the two marks are the same value; in the upper half neither its closures nor its calls through a
value work. An aarch64 address that is signed or has a tag in its top byte is not for a call through a value.

### A riscv64 kernel image (6.8.4)

```sh
cyrius build --target=riscv64-bare-metal-elf src/kernel.cyr build/kernel.elf    # for a loader that reads an ELF
cyrius build --target=riscv64-bare-metal-bin src/kernel.cyr build/kernel.bin    # the image alone: U-Boot's `booti`
qemu-system-riscv64 -M virt -nographic -kernel build/kernel.elf                 # QEMU takes either one
```

`cycc_riscv64` writes a kernel image for a `kernel;` source, and for any source under `CYRIUS_KERNEL=1`, which both targets
set. It runs in supervisor mode on a machine whose firmware is under it (OpenSBI, on QEMU's `virt` machine and on the
boards).

**What starts it.** The image begins with the 64-byte boot header that U-Boot's `booti` and Linux's own images have, and
the header's first word jumps over the rest. The ELF has that image as its one segment; `riscv64-bare-metal-bin`
(`CYRIUS_KERNEL_FLAT=1` for the compiler itself) writes the image alone, for a loader that reads no ELF. An x86_64 or
aarch64 kernel image has no such form: that knob leaves it the ELF it is. No address in the riscv64 image's code is
absolute, so the flat image runs wherever it is loaded, and `--pie` changes nothing. The load base
(`[sections] base`, `CYRIUS_KERNEL_BASE=0x..`) is only what the ELF tells its loader. It is `0x80200000` when nothing sets
it: there QEMU's firmware starts a program. Here the base starts a page too; one that is no multiple of 4096 is refused:

```text
error: CYRIUS_KERNEL_BASE=0x80200100 (`[sections] base`) is no load address for a riscv64 kernel image: write a multiple of 4096 above 0, as 0x80200000
```

**What the program finds.** Paging and interrupts are off (`satp`, `sstatus.SIE` and `sie` are 0). `sp` is the top of a
64 KiB stack behind the globals, with nothing that catches an overflow. Every zero global is 0, the float registers work,
and `tp` is 0. The trap vector is a loop that stops the core, so a trap before the program sets `stvec` ends the run. The
globals' initializers run first and then the top level, as on aarch64; `fn main` is not called in a kernel image, on any
target. The end of the top level stops the core: it waits with its interrupts off, for good.

**`syscall(..)` takes a trap**, as in an x86_64 or aarch64 kernel image: there is no Linux to answer it. It never calls the
firmware. The registers are the ones a Linux call has: the arguments in `a0` to `a5` and the number in `a7`. The instruction
is the 4-byte `ebreak`, so `scause` is 3. A trap handler of the program's own can serve it: it reads those registers,
writes the answer to `a0`, moves `sepc` on by 4 and returns with `sret`. Without a handler the core stops at the first call.
The number is translated as for Linux, so `syscall(1, ..)` and `syscall(SYS_WRITE, ..)` both arrive as 64. By name, each
call has the number an aarch64 image has in `x8` (`rename` and `SYS_RENAMEAT` are 38 there and here; a raw 264, riscv64's
own spelling of `SYS_RENAMEAT`, is 38 here and 264 there). A number nothing translates arrives as it is written; one of
x86_64's, as a literal, is warned of:

```text
warning:<source>:4:1: syscall 231 is x86_64's `exit_group`, which is not translated for riscv64: the trap has 231 as it is. Use SYS_EXIT_GROUP from lib/syscalls.cyr. (riscv64's own 231, `munlockall`, is written 1231.)
```

**An exit stops the core**, without a trap: `syscall(60, ..)`, 1093 and 1094, the numbers that end a riscv64 Linux program,
by a literal or in a variable. So does `sys_exit`. `panic`, and each abort of the stdlib that has a message, writes it
first, and that write is a system call: with no handler the core stops there, and the message is not seen.

**The firmware's own calls are `lib/sbi.cyr`'s**: a console, power off and restart, for a program that has no driver yet.

```
kernel;
include "lib/sbi.cyr"

sbi_puts("hello from the image\n");
if (sbi_boot_dtb() == 0) { sbi_puts("no device tree\n"); }
sbi_shutdown();
```

Text goes through the firmware's debug console extension, or through the old console call where the firmware lacks it.
A firmware may have neither. Then `sbi_puts` answers an error and the screen stays empty although the image runs.
`sbi_boot_hart()` and `sbi_boot_dtb()` are what the firmware passed at the start: the number of the core, and the address
of the device tree. `sbi_call(ext, fid, x0, x1, x2)` makes any other call. Outside a riscv64 kernel image, in a riscv64
Linux program too, these calls ask nobody and answer -2 (`sbi_has` and `sbi_boot_dtb` 0).

Some firmware cannot power its machine off. There `sbi_shutdown()` stops the core and does not come back, and the machine
stays on.

`programs/boot_sbi.cyr` is a whole program for QEMU and for a board. It takes a trap in a handler of its own and returns
from it with `sret`, says which core it runs on and which of the two calls carries its text, and powers the machine off.

⚠ **Nobody has run such an image on a board (6.8.4).** The gates boot that program on QEMU, the ELF and the flat file both.
U-Boot itself, in QEMU too, started the flat file with `booti <its address> - <the device tree's address>`; without the tree
it refuses. To try a board, begin with that program: it prints each line when that step is done, so the last line says how
far it came.

### Dead code

**The CLI takes dead code out by default (6.8.6).** A program that `cyrius build`, `run`, `test`, `bench`, `fuzz`
or `check` compiles carries only the functions, the globals and the literals that it uses (the row of `[build] dce` names
the verbs that keep the rest). One note says what went:

```text
note: 70533 bytes of dead code eliminated (444 unreachable fns; CYRIUS_DCE_VERBOSE=1 to list)
```

A program with no dead function gets no note. `dce = false` in `[build]`, `CYRIUS_DCE=0` or `cyrius build --no-dce` keeps
the dead code, and the note then counts it (`N unreachable fns (B bytes — set CYRIUS_DCE=1 to eliminate, ..)`). The
compiler itself, `cycc`, takes it out only with `CYRIUS_DCE=1`, which is what the CLI hands it. Through 6.8.5 the CLI did not,
unless it was asked to.

What a program computes is the same both ways, but for five kinds of program, and none of them gets a message:

- one that reads or writes memory it did not name: a walk from one global into the next (*Where globals land*);
- one with a jump written as raw bytes over a function (below);
- one with a `#naked` body that does not end. It runs on into the function written after it, and when nothing calls that
  one it is gone, so control lands in the next. End the body in its own `ret`, `iretq`, `eret` or `sret`, or with a jump
  inside its `asm` block;
- one that puts code on an aligned address by counting the code before it, as a vector table behind a function of `nop`s:
  what stood before it may be gone. Test the address at run time, or copy the code to an aligned buffer;
- one that shows an address. An address shows in an exit code too: a top level that ends with no exit call exits with the
  value it stored last, and after `var s = "text";` that is the low byte of the string's address.

`CYRIUS_DCE=1` removes the unreachable fns from an x86 kernel image (ELF32 multiboot1 and
`CYRIUS_ELF64_KERNEL=1`) as it does from a host executable (6.7.11; 6.6.20 through 6.7.10 only
NOP-filled them), and since 6.8.6 from an x86 `--pie` kernel. The image's `.data`, `.rodata` and `.bss`
follow the code, so they are laid out again behind the shorter code and every address in it is written
again; an array starts on a multiple of 16 there too. A dead fn the compiler keeps because it cannot size one of its
instructions (an AVX instruction or a data byte in an `asm` block; through 6.8.5 `cli`, `hlt`, `iretq` or `out dx, al`
too) keeps its body, and its calls into removed fns become `ud2`. So does a dead fn whose range holds a live one: a generic instance is emitted inline,
inside the fn that first needs it, and an inline replay can leave the outer instance dead while the
inner one is called (6.7.14; until then it was removed with the outer one, on every target).
`CYRIUS_WX=0` executables, whose data also follows the code, compact the same way, and so does an x86_64
Mach-O (Intel macOS), a Windows PE (a UEFI application too), a `shared;` object and x86_64 `--pie` output of
every kind since 6.8.6: until then `CYRIUS_DCE=1` filled their dead bodies with `nop`s, and the note said why. A Mach-O
ends on a page of 4,096 bytes and each section of a PE on 512, so their sizes change in those steps. There is no
dead-fn count past which compaction gives up (6.7.14; until then more than 4,096 dead-code runs
declined it, and the dead bytes stayed NOP-filled).

What reaches a fn, on x86, is a `call` / `jmp rel32` that starts an instruction (6.7.14). Until then
any `E8` / `E9` byte whose next four bytes pointed at a fn's start counted — an immediate or a
displacement that happened to hold one kept a dead fn alive, in the `N unreachable fns` note and
under `CYRIUS_DCE=1`, and adding an unrelated global could change which. Code the length decoder
cannot walk exactly keeps the old byte scan, so nothing called is ever counted dead: a fn holding a
raw `asm { 0x.. }` byte (and all top-level code once the top level has one), a fn holding a
switch's jump table, and code holding an instruction the decoder does not know (VEX, EVEX; through
6.8.5 `in`, `out`, `hlt`, `iretq` and x87 too).
The note and the elimination belong to a build that succeeds: a compile that reported an error writes
no image and prints neither (6.7.20; until then the note followed the error, and counted the fns whose
only caller the error had cut, as in `fn m( { return d(); }`). The refusal of a reachable call to an
undefined fn is such an error (6.7.21; the note printed above it). The note is said last, once the image
is written (6.8.6), so a build that is refused after its layout has none either: a kernel past its
address limit, a file that is too large, a write that failed, a syntax error in a body that nothing
compiles. The bytes the note counts are the ones `CYRIUS_DCE=1` takes, each counted once (6.8.1; until
then a dead `#naked` fn behind another dead fn was counted and then kept, and a dead generic instance was
counted again in the dead fn it was emitted in).

An `&f` reaches `f` from the fn whose body holds it, as a call does — a closure literal, a dyn's
vtable fill and an `async fn`'s Future (its `f$impl`) the same — and one outside every fn (top-level
code) is a root. The fn is the innermost one: a generic instance emitted inside a dead fn can still be
live. So a closure formed only in a dead fn is counted unreachable too (its `__clNNNNN` name in the
`CYRIUS_DCE_VERBOSE=1` list). This holds on x86, aarch64 and riscv64 (6.8.1), ELF, PE and Mach-O
(6.7.21; until then every `&f` was a root wherever it sat, so an `&f` in a fn nothing calls kept `f` and
everything `f` calls). A call to a fn nothing defines is judged by the same innermost fn: one in a live instance
nested in a dead fn is refused as reachable (6.7.21; the dead outer fn judged it, and the build
succeeded with the call left as a `ud2`).

A `shared;` object's exports — every fn with a body whose name does not start with `_` and that is
not private, the fns its `.dynsym` lists — are roots: a host reaches them by name, not through the
object's calls (6.7.21; until then the note counted every export unreachable, and `CYRIUS_DCE=1`
NOP-filled them: a host's call into one returned garbage).

On aarch64 and riscv64 `CYRIUS_DCE=1` removes the dead bodies too, since 6.8.4: from an executable, with `--pie` and
`CYRIUS_WX=0` as well, from a `kernel;` image, and from an arm64 Mach-O. Until then it filled them with `nop`s and the
code kept its size. The data moves up behind the code that stays. A dead fn that is kept, for a live one lies inside it,
has a word of zeros where it called a fn that went, which no core executes. An aarch64 executable's data begins
on a multiple of 64 KiB in the file, so that file gets smaller in steps of 64 KiB, or not at all: read the change from
`.text`. So no image keeps `nop`s for its dead code any more; `object;` and cx have no dead-code pass.
The `nop`s of the functions that stay go too on these two (6.8.7): a branch's spare word, the word in front of a near call,
a frame's second instruction. The note does not count them. A function with an `asm` block keeps every word, its own
`nop`s among them, and so does top-level code.

⚠ **The raw bytes of an `asm` block are never changed**, on any target. A jump written as raw bytes keeps its distance,
so it may go to a place in its own block, and not over code that `CYRIUS_DCE=1` can take out.

**A global goes with the last code that names it** (6.7.21). Under `CYRIUS_DCE=1` a global no
surviving code names — every read, write and `&` of it sits in a fn the pass removes, or there is none —
takes no place in the image: no memory, and no file bytes for one with a value (`var t: i64[512] =
{..}`), so `var ring: u8[4096];` written only by a dead fn costs nothing. ⚠ That includes a global which only something
outside the program reads: the request that a boot loader finds by its magic words, a version stamp for `strings`. A
default build leaves it out without a message (6.8.6). To keep it, name it once in top-level code
(`seen = load64(&req);`, with a `var seen = 0;`), or build with `dce = false`. A dead fn the pass keeps (one
it cannot size, or one holding a live generic instance) keeps the globals it names. Top-level code is
always live, and so is the global the exit-value load every program ends with names: the one the top
level's code stores into last — a declaration whose initializer runs as code, or a top-level assignment
— or, when nothing stores, the last global declared above the program's first top-level statement. A
global whose value the image holds (`var t: i64[2] = {1, 2};`, a zeroed `var z: i64[64];`, and
`var b = 3;` above that statement) stores nothing at run time, so the load names any global that is
stored into instead. The code does not move for it: the other globals and the strings move down, and
every address of them is patched again. With the flag unset nothing is dropped, and the
`large static data` advisory names what the flag would drop
(`hint: N bytes in M global(s) no reachable code uses — CYRIUS_DCE=1 drops them`); with it set the
advisory counts only the globals the image keeps, and the image's caps (2 GiB of memory, a PE's
`SizeOfImage`) only those. This holds on x86 and aarch64, ELF (`--pie`, `kernel;`, `shared;`,
`CYRIUS_WX=0` too), PE and Mach-O, and on riscv64 ELF (6.8.1: `--pie`, `CYRIUS_WX=0` and, since 6.8.4, `kernel;` too); `object;` and
cx have no dead-code pass. Until 6.7.21 every global
was laid out and written whatever used it, and the hint said "DCE NOPs code but keeps .bss".

**A literal goes with the last code that reads it** (6.7.21). Under `CYRIUS_DCE=1` the image keeps only
the string bytes some surviving code reads: a literal in a fn the pass removes, a `const` string only
removed fns read, and a global's string initializer — `var t = "…";`, its right-hand side one literal (a
`"a" + "b"` join is one) — whose global no surviving code names but that initializer are not in the
image; the global keeps its 8-byte slot. Equal literals are one copy in the image and stay one, and
pointer-equal: their bytes stay while any reader of any of them survives, under whatever name. A literal
holding a `\0` keeps all its bytes. Any other initializer (`var t = f("…");`) is code that runs, so its
literal stays, as does the literal of the global the exit-value load names (above). With the flag unset
nothing is dropped. The same targets as the globals above. Until 6.7.21 every literal was written
whatever read it: a 100,000-byte literal only a dead fn read stayed in the binary, and a program
including `lib/unicode/` carried its 300 KB of tables though it called none of it.

## Enums

```
enum Color { RED; GREEN; BLUE; }     # RED=0, GREEN=1, BLUE=2
enum Error { OK = 0; NOT_FOUND = 44; PERM = 13; }  # Explicit values

var c = BLUE;                        # c = 2
var c2 = Color.BLUE;                 # Namespaced access (v1.11.0+)

```

Members are separated by `;` or `,` (mixed in one declaration too), and a trailing one is allowed
(`enum E { A, B, }`). A missing separator is one error at the next member, a line break being no
separator (6.7.16, the user's decision D12, 2026-10-19): `enum E { A B }` and `enum E { A = 1 B = 5 }`
are `expected ';' or ',' between enum members`. ⚠ Through 6.7.15 both compiled, with the values the
separated form gives.

**An enum constant is a value, not a variable** (6.7.3). `RED = 4;`, `RED += 1;`, `&RED`,
`Color.RED = 4;` and `&Color.RED` are refused by name, as on a `const` — and so is a `for` step
that writes one. Every read of `RED` is its declared value, so before 6.7.3 such a write changed
nothing a read could see, and `&RED` handed out a dead copy. `&Ctor` of a payload variant is
refused the same way (it was never the constructor's address). A local `var RED`, a closure's
capture of one, or a later top-level `var RED` is its own variable and stays assignable. A
statement that only names one (`RED;`, `Color.RED + 1;`, a `for` step `RED`) assigns nothing: it is
the syntax error any name gets there, `expected '='` (6.7.14; it said "cannot assign to enum constant").

## Sum Types & Tagged Unions (v5.8.21+)

Variants with payload data — first-class sum types built on the existing enum infrastructure.

⭐ **As of v6.6.0 the stdlib types `Result`, `Option` and `Either` are the VALUE FORM** (`: stack`,
below) — they return a `(tag, payload)` register pair and **allocate nothing**. A plain `enum`
you declare yourself still boxes; the value form is opt-in per declaration.

```
# The stdlib shape (lib/result.cyr) — this is what Result IS now:
enum Result<T, E>: stack {
    Ok(v);
    Err(e);
}

var tag, val = Ok(42);   # ZERO allocation — tag in the first register, payload in the second
var et, ev  = Err(7);    # et == 1, ev == 7

# A plain `enum` (no `: stack`) still boxes:
enum Tri<T, U, V> {
    Triple(a, b, c),
    Pair(x, y),
    Single(s),
    Bare                # no parens → auto-incremented int (3 here)
}

var t = Triple(11, 22, 33);   # 32-byte alloc; tag at +0, [11, 22, 33] at +8/+16/+24
```

Boxing is still the right (and only) representation for a variant carrying **two or more**
fields: a register pair holds one tag and one value, so `Pair(a, b)` cannot be a value-form
variant and the compiler says so rather than dropping a field.

### The value form — `enum Name: stack` (v6.5.55, the stdlib default since v6.6.0)

A boxed payload variant **allocates**, from the global bump allocator, whose only reclaim is
`alloc_reset()` — and that invalidates every pointer the allocator has ever handed out, so a
long-running server cannot call it. Through v6.5.x a hundred `sock_send` calls grew the heap by
exactly 1600 bytes and never gave them back. **That is 0 bytes as of v6.6.0.**

```
enum Res: stack { Ok(v); Err(e); }

fn parse(x): i64 {
    if (x > 0) { return Ok(x * 2); }
    return Err(0 - x);
}

fn use_res(): i64 {
    var tag, val = parse(21);   # ZERO allocation
    if (tag == 0) { return val; }
    return 0 - val;
}
```

- **Zero allocation.** Constructing in a loop grows the allocator by nothing.
- **Zero or one field per payload variant.** The pair carries a tag and one value; `Pair(a, b)`
  in a `: stack` enum is a compile error rather than a silently dropped field. A **nullary**
  variant — `None()` — has no payload to carry, so it returns its tag alone and binds to a
  single variable. (v6.5.67; the rule read "exactly 1" before that, which refused
  `enum Option: stack { None(); Some(v); }` — the shape sum types are actually written in.)
- **Bare (payload-less) variants are unchanged** — still plain integer constants, still sharing
  the same discriminant numbering.
- **The destructuring bind works anywhere**, including at top level (v6.6.0). It was refused
  outside a function before that, which left a top-level Result bind with no legal spelling.
- **A single argument receives the TAG.** `is_ok(t)`, `is_err_result(t)`, `is_none(t)`,
  `is_tag(t, x)` keep their one-argument shape and can even take the call directly —
  `is_ok(f())` reads the tag straight out of the first return register.
- **`?` propagates the pair, with the payload intact** (v6.6.0). It works in expression position
  (`var v = f()?;`) and as a bare statement (`f()?;`). Propagating out of the enclosing function
  means *returning* a pair, so the Err path re-emits **both** halves — a version that restored
  only the tag would hand the caller a stale payload.
- **The payload is one word, so a struct VALUE is no payload — at every size** (6.7.21; the user's
  decision D6, 2026-12-14). `Ok(n)`, `Err(n)`, `Some(n)` or a program's own variant `V(n)` with `n`
  a struct value — a local, a by-value parameter, a captured copy, a global, a struct-typed field,
  `*p` of a `*T`, a struct-returning call, method or operator result, wrapped or not, in a fn, a
  generic's instance or at top level — is refused at the argument: *a struct value cannot be a
  variant's payload - 'n' is the struct 'Nuc', passed to 'Ok' - carry a pointer to a record that
  outlives the call, or pack its bytes into an integer*. Through 6.7.20 it compiled and carried
  one word — an 8-byte record's bytes (`Nuc { z: u32; a: u32 }` as `0x380000001a`), a 16 or 24-byte
  record's FIRST FIELD alone — and binding the payload back to a struct (`var n: Nuc = v;`,
  `var n: Nuc = f()?;`) declares a handle, which read that word as the record's address (a
  SIGSEGV, or another record's fields). Carry the record as a pointer to storage that outlives
  the call — a handle (`var h: Nuc = alloc(8); .. return Ok(h);`, read back with `var n: Nuc =
  v;` or `f()?`), a `*T`, a `Str` — or as its bytes in an integer (`Ok(load64(&n))` for 8 bytes,
  `Ok(z | (a << 32))`), or carry a field (`Ok(n.a)`). A BOXED variant's constructor (`enum B {
  V(x); }`, no `: stack`; each argument of `V2(x, y)`) is refused a struct value the same way, in
  the same words (6.7.21, a19, the agent default the user can turn): its heap record stored the same
  one word, and `var p: S16 = load64(b + 8);` read it as the address. The same carriers fill its
  slots (`V(h)`, `V2(load64(&n), &rec)`, `V(n.a)`). An ordinary fn's untyped parameter still takes
  the word (6.7.13's D5 (a)): `ok_via(0, n)` compiles as before.

```
struct S16 { a; b; }
enum B { V(x); }
fn mk(): i64 { var n: S16; n.a = 26; n.b = 56; return V(n); }
# error: a struct value cannot be a variant's payload - 'n' is the struct 'S16', passed to 'V' - carry a pointer to a record that outlives the call, or pack its bytes into an integer
fn mk2(): i64 { var h: S16 = alloc(16); h.a = 26; h.b = 56; return V(h); }   # a handle: the record outlives the call
```

#### Bind the pair as a pair — the refusals

A value-form Result is two values. Any context that keeps only one would silently discard the
payload, which for an `Err` is the error code, so each is a compile error naming the fix:
*"a `: stack` enum returns two values — bind both: `var tag, val = f();`"*.

```
var r = f();             # ✗ single-variable bind      (v6.5.67)
r = f();                 # ✗ assignment                (v6.6.0)
store64(&slot, f());     # ✗ storing into a slot       (v6.6.0)
h.n = f();               # ✗ a field, any field type   (6.7.7)
a[i] = f();              # ✗ an element                (6.7.7)
*p = f();                # ✗ through a pointer         (6.7.7)
x += f();                # ✗ any compound `OP=`        (6.7.7)
var p = P { f(), 3 };    # ✗ a struct-literal element  (6.7.11) — named, a global's, a nested leaf too
var t, v, w = f();       # ✗ three names (6.7.17): "binds 3 names, but 'f' returns 2 values" — a
                         #   variant holds one payload; `callptr(&f, ..)` / `fncallN(&f, ..)` too

var t, v = f();          # ✓ bind both halves
t, v = f();              # ✓ re-assign both halves     (6.7.7)
var v = f()?;            # ✓ `?` consumes the pair and yields one value
h.n = f()?;              # ✓ ... at any store: a field, an element, `*p`, `x += f()?`, `P { f()?, 3 }`
return f();              # ✓ forwarding the pair onward
is_ok(f());              # ✓ a single ARGUMENT receives the tag (above) — and so does an operand
```

A store is judged by the call it starts with, so `h.n = f() + 1;` and `P { f() + 1, 3 }` are refused
too; an argument (`g(f())`) and an operand anywhere else (`f() == 0`, `return f() + 1;`) read the tag,
by the single-argument rule above (the user's decision, 2026-10-13). Parentheses around the whole value
change nothing (6.7.14, the user's decision of 2026-10-16): `var v = (f() + 1);`, `h.n = ((f() * 2));`
and `P { (f() + 1), 3 }` are refused as their unwrapped spelling is — through 6.7.13 they kept the tag in
silence — while `x = (3 + f());` keeps the tag as `x = 3 + f();` does, `x = (f()? + 1);` propagates, and
`(f() + 1) * 2` is not a wrap around the whole value.

The requirement follows the value through `return`, so forwarding it out of a wrapper and
binding it one-wide there is caught too — and through `?`: a fn whose body propagates a pair with
`f(..)?` returns one, wherever it is defined (a closure's `?` in it, `|a| parse(a)?`, is the closure's
own) (6.7.14 — a fn whose ONLY pair route was a `?`, defined
below its caller, was read there as one value: `qb(x)?` crashed and `var v = qb(x);` kept the tag).

`f` is any call spelling: an explicit generic `g<T>(..)` and a method `p.m(..)` are refused,
destructured and propagated with `?` exactly like `f(..)` (v6.6.16 — before that, `?` on them
crashed and a single bind dropped the payload silently). The method's `impl` may sit above or below
the call (6.7.11 — with the `impl` below its caller, `p.m(..)?` crashed and `var v = p.m(..);`
kept the tag in silence), and so may the `trait` whose DEFAULT body the impl inherits (6.7.13 — an
inherited default below its caller crashed the same way). So is a method ending a chain on any receiver
the method arm takes (6.7.16): a field chain `w.p.m(..)` — through a `*P` field, at any depth, from a `*W`
parameter, `self`, a global or a closure's capture — a method's result `w.gp().m(..)`, a call's `mk().p.m(..)` /
`callptr(&gw, &w).p.m(..)`, a parenthesised head `(*pw).m(..)`, wrapped or not. Through 6.7.15 every check read a
single-name receiver only: `w.p.rs(3)?` crashed (the boxed `?`), `var v = w.p.rs(3);` kept the tag in silence, a
forwarder `return w.p.rs(3);` defined below its caller was one value there, and `return w.p.rs(3);` beside
`return Ok(..);` drew the dropped-tag warning below. So is a call through a fn pointer whose callee is written `&f`
— `callptr(&f, ..)`, `fncallN(&f, ..)`, `callptr((&f), ..)` (6.7.17, the user's decision D26 of 2026-10-22): through
6.7.16 `callptr(&f, 4)?` crashed, `var v = callptr(&f, 4);` kept the tag in silence, and a forwarder `return
callptr(&f, x);` was one value above its definition and drew the dropped-tag warning beside `return Ok(..);`. A
callee held in a variable (`callptr(fp, 4)`) is unknown: its result is one word.

**Parentheses around a whole pair call are transparent** (6.7.13, the user's decision of 2026-10-15),
as around a whole struct source: `var v = (f());`, `x = ((f()));`, `h.n = (f());`, `P { (f()), 3 }`
and every other store above are refused as their unwrapped spelling is, `(f())?` propagates like
`f()?`, `return (f());` forwards the pair as `return f();` does, and `g((f()))` receives the tag as
`g(f())` does. Before, the wrap hid the call from every check: `(f())?` crashed (it took the boxed
`?` lowering) and each wrapped store kept the tag in silence. `x = (3) + (f());` is an operand, as
`x = 3 + f();` is.

The single-variable bind is refused for a **global** too (6.7.6): `var r = f();` at top level —
before the first top-level statement or after it — kept the tag and dropped the payload, silently
(`Ok(42)` read as 0). Bind both with `var t, v = f();`, which works at top level.

**Every path of a pair-returning fn returns a variant.** In a fn that returns `Ok(x)` /
`Some(v)` on one path, a `return rv;`, `return 0;` or `return wrapper();` on another hands the
caller that value AS ITS TAG and a stale payload, so it is warned (*"returns a `: stack` pair on
another path but a SINGLE value here"*, v6.6.0). Any constructor of the enum is a whole value,
including a **nullary** one: `return None();` (or `return None;`) beside `return Some(v);` is
correct and silent (v6.6.9; it used to warn and suggest `Err`). An `impl` method and a trait default it inherits are
judged as a fn is (6.7.15), named as written (*"`Pt.qm` returns ..."*; a default inherited by several impls warns
once, named as its trait's member, *"`Dv.qd` returns ..."* — 6.7.16; it named the first impl that inherits it, `Pt.qd`;
an override keeps its impl's name): through 6.7.14 only a top-level fn or a closure was, so `impl Pt { fn qm(self) { if (..) { return Ok(self.x); }
return 5; } }` built silent and `var t, v = p.qm();` read 5 as the tag. A fn that returns a raw status on
one path still sees the warning even when its callers only sign-test that path, and it is still a
defect: vani's `vani_drain` / `vani_state` were kept that way through vani 1.2.7, and a two-value
bind read a device in state SETUP as `Err` (fixed in vani 1.2.8). Read the callers before acting
on it: they change with the return.

⚠ **A COLLECTION of Results is two parallel slots, not one.** `store64(&arr + i * 8, f())` was
the shape that silently half-stored, and it is how every array of Results was written. Store the
tag and the payload separately (or use a struct).

📎 `stack` is reused rather than a new keyword: it has meant "lives on the stack instead of
being hoisted" since v5.5.36's `stack var buf[N]`, which is the same idea one level up.

Generic params (`<T, E>`) are syntactically accepted but not yet semantically bound (mono-only erasure today); a use's list is held to them (6.7.16, the user's D88): `Result<i64, Pt>` reads its two, `Tri<..>` with four is *'Tri' takes 3 type arguments, 4 given*, and an enum declared without `<..>` given one is *'Color' takes no type arguments* ([Generic Functions](#generic-functions)). A bound on one of its parameters is looked up as a fn's or a struct's is: `enum E<T: Nope> { A }` is *unknown trait 'Nope' in the bound on type parameter 'T'* at `Nope`, a malformed bound (`T: 5`, `T: Show<i64>`) the fn's line — once, in source order; `CYRIUS_MONOMORPH=0` reads no bound, an enum's as a fn's (6.7.17, the user's D101; it compiled). Variant separators are `;` or `,` — mixed in same decl works — and one is required between variants ([Enums](#enums)). In mixed enums, bare names stay as int constants and paren'd names heap-allocate; convention is paren-consistent (`enum Option { None(); Some(v); }`) for sum types you'll match against.

Helper API:

- `lib/tagged.cyr` — `Option` / `Either` + the shared `tag(t)` /
  `is_tag(t, expected)` primitives.
- `lib/result.cyr` — `Result<T, E>` + Result-specific helpers. Carved
  out of `lib/tagged.cyr` at v5.8.28 so consumers that only want
  `Result` can include just the dedicated module; `lib/tagged.cyr`
  transitively includes it.

⛔ **v6.6.0 changed the ARITY of these helpers**, because rdx does not reach a parameter — no
function can receive a Result in one argument and read its payload:

| helper | v6.6.x | note |
|---|---|---|
| `is_ok` / `is_err_result` / `is_none` / `is_some` / `is_left` / `is_right` | `(t)` | arity unchanged — argument 1 receives the tag. ⚠ **NOT "unchanged"** — see the warning below |
| `is_tag` | `(t, expected)` | arity unchanged; body rewritten. Same warning |
| `tag` | **DELETED (v6.6.2)** | v6.6.0 kept the name and made it the identity; on a BOX that silently returned the pointer. Retired rather than redefined — boxed reads use `boxed_tag` |
| `result_unwrap` / `err_code_of` / `result_print` / `unwrap` | `(t, v)` | **was 1 argument** |
| `result_unwrap_or` / `unwrap_or` | `(t, v, fallback)` | **was 2 arguments** |
| `ok_via` / `err_via` | `(a, v)` | unchanged signature; allocates nothing now, and the allocator argument is ignored |
| `payload` | **DELETED** | stays deleted deliberately — see below |
| `tagged_new` | **RESTORED (v6.6.2)** | in `lib/boxed.cyr`; it builds the same 16-byte box it always did, so every call site is correct as written |

⛔ **THE `is_*` ROW SAYS "ARITY UNCHANGED", NOT "SAFE", AND THE DIFFERENCE COSTS REAL BUGS.**
Their bodies were rewritten from `load64(box)` to a direct register compare. On a value-form tag that is correct; on
a **raw box** every one of them answers wrongly, compiling clean and exiting 0:

```text
tag(box)           = 140399372926976   # the POINTER, not the tag (fn now deleted)
is_tag(box, MSome) = 0                 # the value IS MSome
is_some(box) = 0   is_none(box) = 0    # simultaneously not-Some and not-None
is_ok(box)   = 0                       # `if (is_ok(r))` takes the error branch, always
```

**An arity change is loud** — `'f' expects 2 arguments, got 1` is a hard error. A same-arity
redefinition is **silent**, and it is the one class no consumer build can catch. If you hold a box
built by `tagged_new`, read it with `boxed_tag` / `boxed_payload` / `boxed_is` and nothing else.

⛔ **`payload()` is not coming back, and that is a choice rather than an impossibility.** For the
value form it is forced: rdx never reaches a parameter. The v6.6.0 note generalised that to "no
1-argument replacement", which is **false for a box** — `load64(p + 8)` works and is exactly what
`boxed_payload` is. It stays deleted because consumers use that one spelling on *both* classes, so
restoring it would make stale `Result` reads compile and dereference a tag (0 or 1) as a pointer:
a named compile error traded for a SIGSEGV.

The example below is the value-form spelling; `tests/gates/toolchain/guide_examples_compile.sh`
compiles the fenced blocks in this file and fails on a stale-API error, so it cannot rot back.

```
include "lib/tagged.cyr"          # Option / Either (+ lib/boxed.cyr transitively)
# or:
include "lib/result.cyr"          # Result alone

# ⭐ BIND BOTH HALVES. A single-var bind of a pair is a hard error naming the fix.
var opt_t, opt_v = Some(42);
if (is_some(opt_t) == 1) {
    var v = unwrap(opt_t, opt_v);            # = 42
}
var v2 = unwrap_or(opt_t, opt_v, 0);         # 42 if Some, the fallback if None

var r_t, r_v = Ok(99);
if (is_ok(r_t) == 1) {
    var got = result_unwrap(r_t, r_v);       # = 99
}
```

For a hand-rolled tagged union with more than two variants — the shape `Result` cannot model, and
what `tagged_new` is actually for — use the boxed primitives, which survive a struct field, a vec
element and a one-argument boundary:

```
include "lib/boxed.cyr"

enum Kind { KText(); KBin(); KImage(); }

fn block_kind(b) { return boxed_tag(b); }    # a box fits in ONE argument; a pair does not

var b = tagged_new(KImage, 4242);            # or boxed_new — same constructor
var k = block_kind(b);                       # KImage
var p = boxed_payload(b);                    # 4242
```

`Option`, `Result`, `Either` are compiler-generated since v5.8.23;
helpers (`is_none` / `is_some` / `unwrap` / `unwrap_or` / `is_ok` /
`is_err_result` / `result_unwrap` / `err_code_of` / `is_left` /
`is_right`) wrap them.

### The inline form — `enum Name: union` (6.7.23)

A variant whose payload is a struct, or a value that must live in a field, an array or a file, has neither form above: a box
allocates and holds untyped words, and a pair is two registers. `: union` stores the tag and the payload side by side:

```
struct Lif { v: f64; tau: f64; }
struct Izh { v: f64; u: f64; a: f64; }

enum Neuron: union {
    Izhikevich(Izh) = 0;
    LeakyFire(Lif)  = 1;
    Silent();
}

var n: Neuron = LeakyFire(lif);      # no allocation: the tag 1 at +0, lif's 16 bytes at +8, 8 bytes of 0
n.tag;                               # 1
n = Silent();                        # the whole value again: tag 2, 24 bytes of 0
```

- **The layout is a contract**, C's `struct { int64_t tag; union { .. } u; }`: the tag is an i64 at +0, the payload is at +8,
  `sizeof(E)` is 8 + the largest payload, packed as a struct is. Every byte of a constructed value is defined: what the
  payload does not fill is 0.
- **A value of E is a struct value.** A local, a parameter, a return, a field (`e: E`), an array (`E[4]`, reached through a
  `*E`), a copy, `alloc(sizeof(E))` and methods (`impl E { .. }`) all work as a struct's do. A copy copies every byte; a
  `Str`, a `Vec` or a `*T` inside is a shared handle.
- **One payload type per variant** (the user's decision D19, 2026-12-19): any type a union's field takes - an integer, `f64`,
  `f32`, `bool`, `cstring`, `Str`, `Vec<T>`, an enum, `*T`, a struct or union declared above, a generic's instance, another
  inline enum. [`#derive(Serialize)`](#derive-serialize-on-an-inline-enum-6723) writes and reads it as JSON. A variant with
  several fields names a struct that holds them, and so does one that carries an array
  (`struct Key { b: u8[16]; }`). A variant that carries nothing is written `W()`.
- **`V(x)` and `W()` build a value**; they are ordinary fns. `V` alone is the tag, an integer: `e.tag == V` compares, and
  wherever a value of E belongs it is refused, with the call to write - `var e: E = W;`, `g = W;`, `f(W)`, `return W;`,
  `h.e = W;`, `e + W`, in a fn and at top level, and as a branch of an if-expression there.
- **`tag` is the one field, and it is read only.** Assign a whole value. A literal `E { .. }` and `?` on a value are refused.
- **At top level** a constructor initialises a global, `var g: E = V(5);` or `var g = V(5);`, and `g = V(6);` assigns one.
  Any other call that returns a struct is refused there, as ever, and so is a constructor's call as an argument or a field's
  value: such a result needs a fn's frame.
- **Refused in the declaration, each by name:** no variant with a payload (it is a plain enum), type parameters, E inside
  itself by value (carry a `*E`), two variants with one tag, and a tuple, slice, u128, dyn, vector or inline array payload.

Which form: `: stack` for a result that is returned and taken apart at once; a plain boxed `enum` for a recursive type;
`: union` for a value that is stored, copied or laid out for other code.

## `?` Propagation Operator (v5.8.29+)

Postfix `?` on a `Result`-shaped expression desugars at the call
site to: check the tag → if `Err`, return that same Result from the
enclosing fn → if `Ok`, yield the payload in rax. Highest precedence
(binds tighter than `*` / `/`), so `foo()? * bar` parses as
`(foo()?) * bar`, `3 * foo()?` as `3 * (foo()?)` (the right operand
of `* / % << >> >>> *| *?` too) and `-foo()?` as `-(foo()?)` (`~`
and `!` alike). Through 6.7.19 only a term's first factor took it:
`3 * foo()?` was *expected ';', got '?'* and `-foo()?` compiled as
`(-foo())?`, which crashed (6.7.20). `*p?` and `&x?` still read
`(*p)?` / `(&x)?` — the dereference / address-of takes its operand
first (pending the user's decision): `var v = *rp?;` loads the Result
pointer `rp` points at, then propagates it. It works in expression
position (`var v = f()?;`) and as a bare statement (`f()?;`).

⭐ **On the value form (v6.6.0) the Err path re-emits BOTH halves.**
Propagating a Result *out of* the enclosing function means returning
a pair, so the payload register is restored alongside the tag —
restoring only the tag would hand the caller a correct verdict with a
stale error code. On a boxed enum the Err path returns the pointer,
as it always did.

```
include "lib/alloc.cyr"
include "lib/result.cyr"

fn safe_div(a, b) {
    if (b == 0) { return Err(1); }
    return Ok(a / b);
}

fn chain(a, b, c) {
    var x = safe_div(a, b)?;     # Err short-circuits the chain
    var y = safe_div(x, c)?;
    return Ok(y);
}

alloc_init();
chain(100, 4, 5);                # Ok(5)
chain(100, 0, 5);                # Err(1) from first ?
```

`?` is also valid as a bare statement (`expr?;`) — the unwrapped
`Ok` value is dropped, but the `Err` early-return still fires
(v5.8.31 closed the parse-statement gap; v5.8.29 only handled the
`var x = expr?;` form).

The statement's operand is a CALL — the chain ENDS at it: `f(x)?;`,
`g<i64>(x)?;`, `s.m(x)?;`, `s.me().m(x)?;`, `(s).m(x)?;`. A chain
that ends at a field read is a field read, and a field read alone is
no statement (6.7.15, the user's D60): `s.me().a?;`, `p.me().t.b?;`,
`s.cp().a?;`, `mk().a?;`, `(s).a?;`, `(*p).a?;`, `(s).me().a?;` are
refused *expected ';', got '?'* at the `?`, and the call-free
`s.a?;` / `s.t.b?;` *expected '=', got '?'* (a statement beginning
`name.field` is a store). Through 6.7.19 `s.me().a?;` compiled, read
the field's word as a Result pointer and crashed (6.7.20, the user's
D12, 2026-12-13); `cyrius lint` (`--syntax-only`)
judges the shape the same way, a sibling file's struct included. The
EXPRESSION is unchanged: `var y = s.a?;` and `var y = s.me().a?;`
propagate the Result the field holds. A method ending a free call's
result chain is such a call too: `mk().chk(x)?;`, `mk().me().chk(x)?;`,
`gp().chk(x)?;`, `g<i64>(1).chk(x)?;`, `callptr(&gp).chk(x)?;`
propagate (6.7.20; through 6.7.19 *expected ';', got '?'*, while the
expression `var y = mk().chk(x)?;` propagated).

`?` outside any fn body is a parse-time error
(`?: '?' propagation operator only valid inside a fn body`). Inside a
fn that otherwise returns one value (`fn f(x): i64 { var v = g(x)?; … }`),
`?` makes its `Err` path return a `: stack` pair, so the compiler WARNS
with the every-path rule (*"returns a `: stack` pair on another path but
a SINGLE value here"*, see *Bind the pair as a pair*) — a warning, not an
error: declare the fn `: Result` and return a variant on every path.
`return g(x)?;` is such a single value too (6.7.17; through 6.7.16 it
was read as forwarding g's pair and said nothing, in a fn, an impl
method and a closure, for `(g(x))?` and `callptr(&g, x)?` alike).
In an `async fn` such a `?` is an error (6.8.4): a Future carries one
value (*Async / Await*, *Other limits*).

## No try / catch — design decision

Cyrius **does not and will not** have unwinding exceptions. There
is no `try` / `catch` / `throw` / `finally`, and none is planned.
`Result<T, E>` + postfix `?` is the only sanctioned propagate-or-
handle mechanism. A "panic"-shaped path — a checked-arithmetic overflow
(`+?` / `-?` / `*?`, exit code 57), `result_unwrap` of an `Err` (exit
code 1) — ends the process unconditionally: no unwinder, no handlers,
no stack walk.

The reasoning, so this question doesn't recur:

- **Bare-metal target hostility** — Cyrius compiles the AGNOS
  kernel (v6.2.x bare-metal target, gnoboot, kernel proper). You
  cannot unwind through an ISR frame; kernel code would have to
  ban `catch` anyway, leaving the language with a userland-only
  feature that can't be used where Cyrius's primary consumer lives.
- **ABI cleanliness** — every call site would become a potential
  unwind point, requiring `.eh_frame` / `.gcc_except_table` /
  SEH tables, landing pads, and a polymorphic exception-object
  protocol. That breaks the i64-everywhere tenet (ADR-002) and
  bloats the self-hosting compiler's emit surface.
- **The pattern already works** — `Result<T, E>` returns in
  registers, propagates via `?` in a single byte of source per
  call site, and pairs with per-module typed error enums (next
  section). Rust + Go-with-errors both converged here for systems
  work; the costs of unwinding don't pay back.
- **Cross-frame context, if pressure surfaces, is solved with
  richer error types**, not with unwinding — `Result<T, ErrorChain>`
  or `result_with_context()` helpers stay in the existing model.

If you find yourself wanting `try` / `catch`, the Cyrius answer
is: return a richer `Result`, propagate with `?`, and match the
`Err` variant where you'd have written `catch`.

## Typed errors in the stdlib (v5.8.30+)

Every Result-returning stdlib fn pairs with a per-module error
enum. Variant names are module-prefixed to coexist in the global
enum-variant namespace.

| Module | Enum | Variants |
|--------|------|----------|
| `lib/io.cyr` | `IoError` | `IoNotFound` `IoAccessDenied` `IoBadFd` `IoFailed` `IoOther` |
| `lib/bayan.cyr` (json) | `JsonError` | `JsonIoErr` `JsonParseErr` `JsonOther` |
| `lib/bayan.cyr` (toml) | `TomlError` | `TomlIoErr` `TomlParseErr` `TomlOther` |
| `lib/bayan.cyr` (cyml) | `CymlError` | `CymlIoErr` `CymlOther` |
| `lib/http.cyr` | `HttpError` | `HttpBadUrl` `HttpNetErr` `HttpNon2xx` `HttpOther` |
| `lib/dynlib.cyr` | `DynlibError` | `DynlibNotFound` `DynlibBadElf` `DynlibSymMissing` `DynlibOther` |
| `lib/pwd.cyr` | `PwdError` | `PwdNotFound` `PwdLoadFailed` `PwdBufTooSmall` `PwdOther` |
| `lib/grp.cyr` | `GrpError` | `GrpNotFound` `GrpLoadFailed` `GrpBufTooSmall` `GrpOther` |
| `lib/shadow.cyr` | `ShadowError` | `ShadowNotFound` `ShadowLoadFailed` `ShadowBufTooSmall` `ShadowOther` |
| `lib/pam.cyr` | `PamError` | `PamAuthFail` `PamHelperMissing` `PamPipeFailed` `PamForkFailed` `PamExecFailed` `PamOther` |

Result-returning fns use the `_r` suffix:

```
var t, fd = file_open_r("/etc/hostname", 0, 0);   # bind both: the tag, then the fd or the error
if (is_err_result(t) == 1) {
    if (fd == IoNotFound) { ... }
}

# With ? propagation:
fn read_line(path) {
    var fd  = file_open_r(path, 0, 0)?;
    var buf[256];
    var n   = file_read_r(fd, &buf, 256)?;
    file_close_r(fd);
    return Ok(n);
}
```

The legacy int-returning fns (`file_open` / `json_parse_file` /
etc.) remain callable for back-compat alongside the `_r` Result-returning
variants — they were not removed at the v6.0.0 closeout and have no current
removal date. Prefer the `_r` shape in new code.

## Switch

```
fn classify(n) {
    switch (n) {
        case 0: return 0;
        case 1: return 1;
        default: return 99;
    }
    return 0;
}
```

Note: a case value is any integer const expression — a literal, a `const`, an enum constant, `sizeof`, `offsetof`, a `const fn` call, arithmetic (6.7.2; before it, an integer literal only). No fallthrough — each case is independent.

**Several values, one body (6.8.6).** A case takes a list of values, each as above:

```
fn is_weekend(day): i64 {
    switch (day) {
        case 6, 7: return 1;
        default: return 0;
    }
    return 0;
}
```

Through 6.8.5 the list was refused (`expected ':', got ','`). A value that two cases name, or that a list names twice, runs
the first body that names it, on every target; nothing is said. (Through 6.8.5 it was the last one on x86-64 and Windows
when the `switch` had four dense values or more.)

⚠ **`case 6: case 7: return 1;` is not that list.** The first case has no body, and none falls through: a 6 does nothing.
C gives both values the one body. Since 6.8.6 it is a warning at the first of the cases that stand together, with the line to
write, and an error under `--strict` (`cycc --strict`, `cyrius build --strict`, `[build] strict = true`):

```
warning:src/main.cyr:4:9: 'case 6' has no body and does not fall through - write `case 6, 7:` for one body, or `case 6: { }` if it does nothing
```

In front of `default:` it says to remove the label. A case that does nothing on purpose is written `case 6: { }` (or
`case 6: break;`), and the last one before the `switch`'s `}` may be left empty: neither is warned.

### Leaving a case (v6.5.20)

A case body may be left by **any** of `return`, running off the end of the body, or
`break;` — all three are correct, in both dispatch regimes (`switch` compiles to an
if-chain under 4 values and to a jump table at 4 or more dense values; each value of a list counts).

```
fn pick(x) {
    var r = 0;
    switch (x) {
        case 0: { r = 10; }          # falls out of the body
        case 1: { r = 11; break; }   # break leaves the SWITCH
        case 2: { return 12; }       # return leaves the FUNCTION
        default: { r = 99; }
    }
    return r;
}
```

`break` inside a `switch` or `match` leaves **that construct**, exactly as in C — not
the enclosing loop. `continue` is unaffected: it belongs to the nearest enclosing loop
and treats an intervening switch/match as transparent.

```
while (i < 3) {
    switch (x) {
        case 1: { n = n + 1; break; }   # breaks the SWITCH; the while keeps running
        default: { n = n + 100; }
    }
    n = n + 10;
    i = i + 1;
}
```

> ⚠ **Before v6.5.20 none of this was true, and it failed silently.** Falling out of a
> case body in the table regime jumped into the middle of an instruction (SIGSEGV with a
> `default:` present, the WRONG ANSWER with no `default:` and no diagnostic at all), and
> `break` in a case either broke the enclosing loop or, with no loop to attach to, left
> an unpatched jump — also a SIGSEGV. Only `return` bodies were safe, which is why the
> corpus did not catch it. If you are reading code written against an older compiler,
> case bodies phrased entirely as `case N: { return …; }` are likely a workaround.
> `break` leaving the switch / match (C semantics) is settled language, confirmed by the
> maintainer at v6.5.20 (CHANGELOG [6.5.20]).

## Match (Pattern Match, v5.8.22+)

```
enum Status { PENDING; ACTIVE; DONE; }

fn label(s) {
    var r = 0;
    match s {
        PENDING => { r = 1; }
        ACTIVE  => { r = 2; }
        DONE    => { r = 3; }
    }
    return r;
}
```

A `match` arm body is left the same three ways a `switch` case is — `return`, running
off the end, or `break;` — and `break` leaves the `match`, not an enclosing loop
(v6.5.20; `match` shared the pre-v6.5.20 miscompile described under *Leaving a case*).

The compiler verifies coverage when at least one arm is a variant of an enum. Missing variants emit a warning; opt out with `_ =>`:

```
match s {
    PENDING => { ... }
    ACTIVE  => { ... }
}
# warning:<file>:<line>:<col>: non-exhaustive match over enum 'Status'
#   — covers 2 of 3 variants; add `_ =>` to opt out

match s {
    PENDING => { ... }
    _       => { ... }    # explicit catch-all — no warning
}
```

An arm counts for the variant it names, written `B`, `(B)` or `E.B` (6.7.23; through 6.7.22 only a bare `B` did, so a match
written with `E.B` arms was never checked, and one that mixed the two was reported incomplete with every variant there). An
expression that begins with a variant (`B + 1 =>`) and a local variable that hides one name none.

Duplicate arms (v5.8.25):

```
match s {
    PENDING => { ... }
    PENDING => { ... }   # warning: duplicate match arm 'PENDING'
}
```

The runtime `cmp/jcc-skip` cascade picks the FIRST matching arm — duplicate arms are dead at runtime (first wins). The check is metadata-only; codegen unchanged.

**An arm names its variant, it does not call it** (6.7.23, the user's decision D14, 2026-12-19). `Rect(w, h) =>` is refused
with the arm to write, and so is a boxed enum's `None() =>`:

```text
error:<source>:6:9: a match arm names a variant, and `Rect(w, h)` calls its constructor - write `Rect =>`; a box b has its tag at load64(b) and its payload from load64(b + 8)
            Rect(w, h) => { return w * h; }
            ^
```

Through 6.7.22 the arm was an expression: over a boxed enum it built a new box at each test and never matched, and over a
`: stack` one it matched on the tag and left `w` unset. `E.Rect(w, h) =>` and `(Rect(w, h)) =>` are the same arm. A
`: stack` enum's payload-less variant returns its tag alone, so `None() =>` there matches and stays valid, as `None =>` does.
A call of a plain fn is an arm's value as any expression is.

Match on a tagged value compares against the heap pointer (always unequal), not the tag. Extract the tag explicitly:

```
# Value form (Option is `: stack` since v6.6.0) — bind both halves, match on the tag:
var t, v = Some(42);
match t {
    Some => { ... v is the payload ... }
    None => { ... }
}

# A BOXED payload enum you declared yourself — tag at +0, fields from +8:
enum Shape { Circle(r); Rect(w, h); }
var sh = Rect(3, 4);
match load64(sh) {          # extract tag at +0
    Circle => { var r = load64(sh + 8); ... }
    Rect   => { var w = load64(sh + 8); var h = load64(sh + 16); ... }
}
```

⚠ `match load64(x)` is the **boxed** shape. Applying it to a value-form enum dereferences the
tag (0 or 1) as a pointer and faults — on the value form the tag is already a plain value, so
`match t` is the form.

Or use the helper API (`is_some` / `unwrap_or` / etc.) which encapsulates this.

### Over an inline enum — `V(x) =>` binds the payload (6.7.23)

A `match` over a value of an `enum E: union`, or over a `*E`, tests the tag, and an arm `V(x) =>` names the payload:

```
fn tick(n: *Neuron, input: f64): i64 {
    match n {
        Izhikevich(z) => { z.u = z.u + input; return izh_tick(z); }    # z: *Izh, a pointer into *n
        LeakyFire(l)  => { return lif_tick(l, input); }                # l: *Lif
        Silent()      => { return 0; }
    }
    return 0;
}

enum JointError: union { Fixed(f64); InvalidJoint(Str); Other(); }
fn describe(e: JointError): i64 {
    match e {
        Fixed(v)        => { v = v * 2.0; return f64_to(v); }          # v: f64, a copy
        InvalidJoint(m) => { return str_len(m); }                      # m: Str
        _               => { return 0; }
    }
    return 0;
}
```

- **A payload of one word is the value itself** (the user's decision D17, 2026-12-19): a number, a `bool`, a `cstring`, a
  `Str`, a `Vec`, an enum or a pointer. Assigning to `x` changes the copy. **A struct or union payload is a pointer into the
  subject**: `z.u = ..` updates it. x has the type a declaration would give it, and lives until the arm ends.
- **The subject** is a local, a parameter, `self`, a global, a closure's capture, a field, `*p`, a `*E`, `&e`, or (in a fn) the
  result of a call or a method, kept in the frame until the fn returns. An if-expression gives no struct over 8 bytes:
  bind a pointer first, `var p: *E = if (c) { &a } else { &b };`, and match `p`. The subject is read once: an arm that
  assigns it leaves its binding pointing at the new variant's bytes, as a pointer into any union would.
- **The arms** are E's variants, and each may be written `E.V(x)` or `(V(x))`. `V =>` and `W() =>` test the tag alone, and
  so does `V(_) =>`. Anything else is refused at the arm: another enum's variant, an integer, `V()`, `V(a, b)`, `W(x)`.
  A variant's name is looked up in E, whatever local or enum shares it.
- **Coverage** is judged as any match's, a missing variant a warning - and under `--strict` an error (the user's decision D18,
  2026-12-19), over the value or over its tag. A plain, boxed or `: stack` enum's match stays a warning there.

`match e.tag { V => { .. } }` compares the integer, and binds nothing.

## Function Pointers

```
fn add(a, b) { return a + b; }
var fp = &add;                       # Get function address
```

Call through a pointer with the `callptr` builtin (v6.0.70+) — a
compiler-emitted indirect call (`IR_CALL_INDIRECT`: x86 `call [rbp-disp]`,
aarch64 `blr`, riscv64 `jalr`), no library needed:

```
fn run() {                           # callptr needs a function frame
    var fp = &add;
    var result = callptr(fp, 20, 22);   # result = 42 — callptr(callee, args...)
}
```

`callptr(callee, arg1, …, argN)` evaluates the callee, then calls it with
the given args (any count); the result lands in the usual return register.
It works on every backend (x86_64, aarch64, riscv64, Windows PE, cx) and is the basis
for COM-vtable dispatch (`callptr(load64(load64(obj) + slot*8), obj, …)`).
The callee is spilled to a frame slot; at top level (since 6.6.16) the compiler gives the
call its own micro-frame, so `callptr` works there too.

A call through a pointer passes exactly the arguments written: parameter defaults and named
arguments belong to direct calls (6.7.7, see *Default and named arguments*). So
`callptr(&f, 1)` or `fncall1(&f, 1)` with fewer arguments than `f`'s parameters is refused by
name when `f` declares defaults, and so is a `name:` argument; any other count `f(..)` refuses is refused
in its words (6.8.0: `callptr(&iw, 3)` into two parameters, *'iw' expects 2 arguments, got 1*). A struct result comes back only
when the callee is written `&f` (6.7.11): a callee held in a variable returns one word (see
*Returning a struct by value*).

**Arguments (6.7.23, 6.8.0).** Where the callee is written `&f`, every argument is the one `f(..)` passes, checked and
converted as `f(..)` does, in its words (6.8.0; the user's decision D2, 2026-12-20: "every argument, as f(..)"): an f64
into an `f32` parameter rounds (`callptr(&f, 1.5)`), an `f32` into an `f64` widens, a `bool` parameter takes only a
bool, a `*S` / `**S` refuses a pointer to another struct or of another depth, a struct given to a `*S` parameter passes
its address, a struct over 8 bytes into an integer parameter is refused, so is an integer literal into a `cstring`, a
value-form vector goes in its register (an integer there is refused), and the argument count is `f`'s. A parameter that
takes a struct by value gives f its own copy, of any size and from any source — a variable, a field, `*p`, a call's
result, an inline enum's value — and refuses what `f(2, e)` refuses (another struct, an inline enum's bare tag); so does
a tuple, a `dyn` and a `Str` parameter, a string literal into a `Str` included (6.7.23). Through 6.7.22 a struct's
first word was passed and one over 8 bytes crashed; through 6.7.24 every argument but a by-value struct was pushed as a
word: `callptr(&f, 1.5)` passed the f64's bits to an `f32` (0 where `f(1.5)` gives 42), and `callptr(&walk, a)` into
`n: *N` read through a's first word (42 where `walk(a)` gives 7). A callee held in a variable is unknown: a struct is
passed as its first word, with a warning at the argument, and so is an inline `Str` (6.8.0; the user's D3: its first
word is its data pointer — pass `&s`). One that a closure captured is refused by its name there (6.8.5, *Closures*). To
pass a struct through one, have the callee take a pointer, and pass the address the warning names — `&a`, or
`&h + offsetof(H, e)` for a field:

```
struct Pt { x: i64; y: i64; }
fn norm(p: *Pt): i64 { return p.x * p.x + p.y * p.y; }
fn run(fp): i64 { var a: Pt = Pt { 3, 4 }; return callptr(fp, &a); }   # run(&norm) is 25; callptr(fp, a) warns
```

A known callee's `p: *Pt` parameter takes `a` as `norm(a)` does: `callptr(&norm, a)` passes `&a` (6.8.0).

**The address of a fn that nothing defines is 0 (6.8.4).** `--allow-undef` builds a program that calls a fn no file
defines. The call is a trap, and `&f` is 0 on x86_64, aarch64 and riscv64, `--pie` and `shared;` included, so
`if (p != 0) { callptr(p, 1); }` leaves it alone. Through 6.8.3 it was the address of the program's first instruction
minus 1 on x86_64 and aarch64: not 0, and no fn. An `object;` leaves the name to the linker, with the flag and without.
cx refuses the program.

A parameter that holds a fn pointer can say so (6.7.11): `fn ap(cb: *fn(i64): i64, x: i64)`, or a
bare `cb: *fn`. It is one word; `fncall1(cb, x)` / `callptr(cb, x)` call through it, and the
signature is not checked against the fn a caller passes (see *Type names*). So can a local, a global, a
struct or union field and a slice element since 6.7.17 (the user's D8): `var c: *fn(i64): i64 = &dbl;`,
`struct H { cb: *fn(i64): i64; k; }` — each one word, called through as the parameter is (`fncall1(c, 5)`,
`callptr(h.cb, 5)`). A fn's address `&f` and a closure literal are pointers to the typed-pointer check, as a
variable's `&x` is: into a `*fn( .. )` (or any `*T`) they say nothing (6.7.17; through 6.7.16 `var c: *fn(i64): i64 =
&dbl;`, `cb = &inc;` into a parameter and `= |x| x + 1` warned *assigning non-pointer to typed pointer*). `&f + 1` and
an untyped variable holding `&f` still warn.

The older `lib/fnptr.cyr` helper API (`fncall0`..`fncall8`) still works for
existing code:

```
include "lib/fnptr.cyr"
var result = fncall2(&add, 20, 22);  # result = 42
```

Since v6.5.17 a `fncallN(…)` call written **inside a function** compiles to the
same indirect-call sequence as `callptr` rather than to a call into
`lib/fnptr.cyr` — the include is still required (it is what makes the name
resolve), but the marshalling is the compiler's, which is the better one for
more than four arguments on Windows and more than six elsewhere. Since 6.6.16 a
top-level call is lowered the same way, in its own micro-frame.

The library body runs only when `fncallN` itself is called through a pointer —
`fncall2(&fncall1, &add1, 41)`, or `&fncall3` handed to code that calls it. On the
cx bytecode target each `fncallN` is `callptr(fp, …)` (there is no asm on cx). ⚠
**Before 6.7.6 `lib/fnptr.cyr` had no cx arm**, so an address-taken `&fncallN`
returned 0 there for every callee (`fncall2(&fncall1, &add1, 41)` gave 0, 42
everywhere else). Pinned by `tests/tcyr/codegen/cx_backend_parity.tcyr`.
⚠ **Before 6.7.6 the x86_64 SysV `fncall8` body (Linux, macOS, agnos) passed arguments 7
and 8 in C's order**, while a cyrius callee reads its LAST argument at `[rsp]`: an
address-taken `&fncall8` handed a cyrius callee 7 and 8 swapped (`12345687` for `1..8`;
a direct `fncall8(..)` was right, the compiler marshals it). It now passes them in
cyrius's order, as a direct call does; an 8-argument C function on x86_64 therefore needs a
shim, as one with 7+ arguments on aarch64 always has (`docs/ffi/fncall-abi.md`). Pinned by
`tests/tcyr/crossos/fncall_stack_args.tcyr`.

## Closures

A closure literal `|params| body` is an anonymous function; its value is a
function pointer, so you call it the same way — `callptr` or `fncallN`:

```
fn run() {                           # inside a function …
    var add = |a, b| a + b;          # body is an expression …
    var dbl = |x| { var y = x * 2; return y; };   # … or a { block }
    var ans = || 42;                 # zero-param thunk (`||`)
    var r = callptr(add, 40, 2);     # 42  (or fncall2(add, 40, 2))
}

var g_dbl = |x| { var y = x * 2; return y; };     # … or as a top-level `var`
```

The body may be a single expression or a `{ … }` block (with `return`).

A closure's parameters are untyped words (it is called through `fncallN` / `callptr`): a
type on one is refused at its `:`, once per parameter — `|m: i64| m + 1` is ``a closure's
parameters are untyped — drop `: T` ``, as `|a, b = 1|` is `a closure's parameters take no
defaults`. Through 6.7.13 a type there was `expected unknown, got ':'`, then the type parsed as
the body (`undefined variable 'i64'`), and a nested literal beside an enclosing `m` was
refused for a capture of it as well (6.7.14). Two parameters of one name (`|y, y|`, `|_, _|`) are
`parameter 'y' is declared twice` (6.8.4; see *Functions*).

A closure literal is also a legal top-level initializer, including the `{ block }`
form. Call it with `fncallN` or `callptr`, inside a function or at top level: since
6.6.16 an indirect call in top-level code brings its own small stack frame, so it
dispatches a capturing closure exactly as it does inside a function. ⚠ **Before 6.6.16
a top-level `fncallN` on a capturing closure that a function had built and returned
(or stored in a global, or passed through memory) crashed** (SIGSEGV; 0xC0000005 on
Windows; on the cx target every top-level `fncallN` returned 0), and a top-level
`callptr` did not compile. The usual workaround, calling it from inside a function,
is no longer needed. Pinned by `tests/tcyr/crossos/closure_escape_dispatch.tcyr` and
`tests/gates/codegen/toplevel_indirect_call.sh`. ⚠ **Before 6.6.6 a block-bodied closure in
a top-level `var` declared before the first top-level statement silently dropped the
rest of the program**: the declaration was skipped to its first `;`, which the
closure body contains, so both parser passes stopped inside the body and nothing
below it was compiled. Nothing warned, and the program exited with the closure's
address. Fixed in 6.6.6; pinned by `tests/tcyr/crossos/toplevel_block_closure.tcyr`.

Parameters and any locals declared inside the closure are its own; the
enclosing function's locals are untouched (so a closure declared after a local
doesn't clobber it). That holds for every name the body declares: a `var`, a local
`const`, a `for … in` variable (for the loop only) and each name of a destructure
`var a, b = f();`. Each may have the name of a const of the enclosing function (6.8.2: with
`const y = 7; var g = |y| y + 1;` in an inner block the parameter read 7, a `var y` in the closure
was "already declared in this scope", and the closure's own `const` stayed declared after it). A range's start bound and a collection are read before the loop
variable is bound, so `for i in i..5` and `for x in x` read (and capture) the enclosing
`i` / `x`; a range's end bound reads the loop variable. A `var` binds its name after its
initializer, and a destructure its names after its right-hand side, so `var a = a + n;`,
`var a: i64 = a + n;`, a classic `for (var a = a; ..)` header and `var a, b = f(a);` read (and
capture) the enclosing `a`; after the declaration `a` is the closure's own.
⚠ Before 6.7.11 a `for … in` variable, a local `const` and a destructure's second or
third name were taken for a read of the enclosing local of that name: the closure was
refused without lib/alloc.cyr, or carried a heap copy it never read. ⚠ Through 6.7.12 the
opposite held for a `var` and a destructure's first name: the initializer's read of the
enclosing name was dropped, so it read a GLOBAL of that name silently (`var a = a + 1;` gave
the global's value + 1) or was refused `undefined variable 'a'`; now it is a capture (which
needs lib/alloc.cyr, as any capture does). A nested closure literal's parameters are its own
too: in `|n| { var g = |m| m + 1; .. }` the `m` is `g`'s parameter, never a read of an
enclosing `m` (a nested body's other names are still captured through every level). ⚠ Through
6.7.12 the outer closure captured the enclosing `m` there: refused without lib/alloc.cyr, or a
heap copy it never read. Pinned by
`tests/gates/frontend/closure_declared_names_not_captured.sh`.

**Lexical capture by value (v6.3.8).** A closure body may reference a variable
from the enclosing scope (a *free variable*). Each such variable is captured
**by value** at the point the closure is constructed — copied into a small
heap environment object `[fn_ptr, cap0, cap1, …]`. The closure value is an
**opaque handle** to that object, and `callptr` / `fncallN` recognise it and
dispatch it (load the real code address from the object, pass the object itself
as a hidden trailing argument), so call sites look identical to the
non-capturing case:

```
fn run(): i64 {
    var base = 40;
    var f = |x| base + x;            # captures `base` by value
    return callptr(f, 2);            # 42
}
```

A non-capturing closure stays a bare function pointer (no allocation); only
closures that actually read an enclosing local build an environment object.

**The handle is opaque — do not do arithmetic on it, dereference it, or print
it as an address (v6.5.17).** It is the environment pointer with its top bit
set (flipped in a `kernel;` image that is an ELF or a flat image, see
[Kernel Mode](#kernel-mode)), which is how any call site can tell a closure from a plain function
pointer *at run time* rather than from the type of the variable it happens to be
sitting in. That is what makes a capturing closure keep working after it leaves
the `var` it was built in — passed to another function, returned, stored in a
global, or round-tripped through `store64`/`load64`:

```
fn apply(f): i64 { return callptr(f, 1); }   # or fncall1(f, 1)
fn make(n): i64 { var f = |x| n + x; return f; }

fn run(): i64 {
    var base = 41;
    var f = |x| base + x;
    return apply(f) + callptr(make(0), 0);   # 42 + 0
}
```

Before v6.5.17 every one of those escapes segfaulted: the "is this a closure"
decision was made at compile time from the declaring variable's type, and the
value outlived that fact.

Capture is **by value**: the closure sees the value the variable held at
construction. Mutating the original afterward does not change what the closure
returns, and the closure cannot write back to the enclosing variable. Two
closures built from the same literal have independent environments.
In the body a captured name is the enclosing variable wherever it stands, whatever global has the same name, and a generic
takes `T` from it as from the variable (6.8.5). ⚠ Through 6.8.4 an argument could be taken for the global: `|x| v3(s)` with
an enclosing `var s = alloc(24);` and a `var s = K3 { 9, 9, 9 };` at top level passed the global struct's address, with no
message; and `gx(b)` with `fn gx<T>(b: Bx<T>)` and a captured `b: Bx<i32>` was refused as of another struct type. A static
array (one over the frame's budget) that the body declares over a captured name is the array until its block closes (6.8.5;
through 6.8.4 `&s` there was the captured word, and a write through it ran past that). Pinned by
`tests/gates/frontend/closure_capture_hides_global.sh` and `tests/gates/frontend/closure_declared_names_not_captured.sh`.
A narrow scalar local (`i8` .. `i32`, `u8` .. `u32`) is captured as its value — sign-extended for a signed type,
zero-extended for an unsigned one — exactly as reading it in its own fn gives it, in a nested closure too. ⚠ Through
6.7.12 the copy took the local's whole 8-byte slot: a captured `i8` holding -3 read 253 (65533 / 4294967293 at 16 /
32 bits) on every target, and a positive one could read stale upper bytes (on aarch64 / cx: -249 for 7). A narrow
parameter is captured as its value too (6.7.16, D72; through 6.7.15 it held the caller's whole word, which the capture
copied: `y: u8` given `0x1FF` captured 511). The closure's copy is read at the variable's width, so a write at that width
through its address — `*(&n) = 300` (a byte: n reads 44), `*(&w) += 5`, `&n` into a `*i8` — is what the copy then
holds, as in the fn (6.7.19; through 6.7.18 `*(&n) = 300` stored 300 and a byte store through `&n` kept the old upper
bytes). Pinned by `tests/gates/frontend/closure_capture_narrow_scalar.sh`.
A captured `f64` / `f32` local or parameter is that float in the closure body, as the variable is in its own fn:
with `k: f64` captured, `k * x`, `x * k`, `k + x`, `k - x`, `k / x` are float operations, `k < x` a float comparison,
`var y = k;` declares an f64, `-k` a float negation, `var h: f32 = k;` rounds, and `*(&k)` is k (6.7.16's D70); a
nested closure's capture of it as well, and the same at f32. A closure's parameters are untyped words, so `k * x` with
`x` one of them warns *f64 arithmetic with a non-f64 right operand*, as `k * x` does in a fn with `x` untyped: bind
`var xf: f64 = x;` first. ⚠ Through 6.7.18 the capture read as an untyped word: `k * x` multiplied the two bit
patterns (3.0 × 0.25 gave 0x0, under *integer arithmetic with an f64 right operand*), `k < x` compared them as
integers, and at f32 every form was silent (`k + x` of 3.0 and 0.1 gave about 4.7 × 10^37). Pinned by
`tests/tcyr/crossos/closure_captured_float_operands.tcyr` and `tests/gates/diagnostics/f64_int_mix_warn.sh` (axis 21).

**A captured struct over 8 bytes, an inline `Str` or a slice, named where a word is wanted, is refused** (6.8.5; the user's
decision D4, 2026-12-25, and for the `Str` and the slice an agent default, a3): *'s' is the address of the closure's copy
here - write `&s` for the address, or a field: `s.x`*. In the fn that declared `s` the name is its first word there, in the
closure it was the address of the closure's copy: `100 - s` with `var s = K3 { 5, 6, 7 };` was 95 in the fn and 100 minus
an address in the closure, with no message. `&s` and `s.x` mean the same in both, before 6.8.5 too.

```
struct K3 { x; y; z; }
fn second(p): i64 { return load64(p + 8); }
fn run(): i64 {
    var s = K3 { 5, 6, 7 };
    var f = |x| second(&s) + s.x;    # 6 + 5; `second(s)` and `100 - s` are refused
    return fncall1(f, 0);
}
```

A word is wanted by an operator (`100 - s`, `5 == s`, `load64(8 + s)`), a condition, a parameter with no type (`rd(s)`,
`vec_push(v, s)`, a closure's) and a callee held in a variable (`callptr(fp, s)`). A `Str` and a slice also go into a
variable (`n = s;`, `var n: i64 = s;`, a slice's `var q = s;`), a global, a field, an array's element, `store64(&b, s)`, a
tuple's element, a variant's payload (`Ok(s)`) and a branch of an `if` value, and are refused there. Where the struct is
wanted nothing changes: a parameter of its type or a `*S`, `var q: S = s;`, `var p: *S = s;`, an inline `Str` where a
`Str` is, a slice into a slice, an operator fn's operand, a method, `match`. A captured array, a `u128` and a struct of 8
bytes or less are their word, as in the fn. A closure returns one word, and for such a struct `return s;` and `|x| s` give
the address of the closure's copy, which lives as long as the closure (in a fn with no return type `return s;` gives the
first word). In a generic fn a struct whose type names `T` is judged at the `T` of each call; one that has more than 8
bytes at every `T`, `Bx<T>` with a `T` and an i64 in it, is refused where the generic is written, called or not. Pinned by
`tests/gates/frontend/closure_captured_struct_word.sh` and `tests/tcyr/crossos/closure_captured_struct_word.tcyr`.

Because the environment is heap-allocated, a translation unit that constructs a
capturing closure must `include "lib/alloc.cyr"` and call `alloc_init()` before
the closure is built. (A non-capturing closure needs neither.)

**Where `alloc` has no memory for the environment the program stops** (6.8.5; the user's decision D5, 2026-12-25): it
writes `out of memory: a closure's environment` to stderr and exits with code 70, as an arena that is full does under
`ARENA_FULL_ABORT`. A Future an `async fn` makes stops it the same way (`out of memory: a Future's object`). ⚠ Through
6.8.4 the first store went through `alloc`'s 0: a crash with nothing said, and a kernel image wrote to address 0 and went
on. Neither value is ever 0, so there is nothing to test for in the program. A kernel image has no stderr and no exit: its
core halts there; a UEFI application returns 70 to the firmware. The compiler brings the message and the exit itself, and
only into a program that makes a capturing closure or a Future. Pinned by
`tests/gates/frontend/future_closure_no_memory_stops.sh` and `tests/tcyr/crossos/closure_no_memory_stops.tcyr`.

**Limitations.** A capturing closure takes at most **five** parameters on
Linux/macOS (x86_64, aarch64, riscv64) and **three** on Windows — the hidden
environment argument occupies the next argument register, and it is a compile
error to declare more. A capturing closure with eight arguments cannot be
called through `fncall8` (there is no `fncall9` for the environment to ride in);
use `callptr`, which has no arity ladder. `fncallN` and `callptr` dispatch
closures the same way at **top level** as inside a function (since 6.6.16; before
that a top-level `fncallN` on a capturing closure crashed).

**Nested closures capture through every enclosing level (6.6.17).** A closure written inside
another closure may read the inner closure's own locals, the outer closure's params and
locals, and the enclosing function's locals and params — at any depth. Each level captures by
value at its own construction: the outer closure captures what any closure nested in it reads,
and the inner closure copies that captured value out of the outer one's environment when it is
built.

```
fn adder(a): i64 {
    var f = |x| |y| a + x + y;       # curried: the inner closure reads `a` and `x`
    return callptr(callptr(f, 10), 2);   # a + 12
}
```

⚠ Before 6.6.17 this did not compile: the inner closure's reference to an enclosing
function's variable was refused `undefined variable`, and an outer capturing closure that merely
contained a nested closure lost its own captures after it (refused the same way). Pinned by
`tests/tcyr/crossos/closure_nested_capture.tcyr`.

A captured name is the variable it captures for `.field`, a field store and `.m()` too (6.7.16): on an
untyped capture each is refused as on the untyped local — *no struct type in scope for 'x'* in the field,
assignment or method wording, *SIMD vector has no named fields* for a captured vector, nothing more after
a refused annotation — and a bounded generic's captured receiver calls its bound's impl at a scalar `T`
(`fn g<T: Show>(v: T) { var f = || v.show(); .. }` at `T = i64`, and `self` captured in a trait default
instantiated for `i64`). Through 6.7.15 each was *undefined variable 'x'*, valid or not. A global of the
same name does not reach past the capture (6.7.16, the user's D96, 2026-10-20): `var x = 5; |k| x.a + k`
beside a struct global `var x = Q { 7, 8 };` is refused *no struct type in scope for 'x'*, as the same
line is outside the closure — through 6.7.15 it read the GLOBAL's `x.a` (and a field store or `x.m()` the
global), while `x` alone in the same closure was the capture.

## Constants and `const fn` (6.7.2)

```
const LIMIT = 7;                  # an integer
const PI = 3.14159;               # an f64
const GAIN: f32 = 0.99;           # an f32 (6.7.23): the one annotation a const takes
const NAME = "cyrius";            # a string
const BUF = LIMIT * 64;           # from other consts (in any order)

const fn fib(n) {                 # runs at compile time in a const context
    var a = 0;
    var b = 1;
    for (var i = 0; i < n; i = i + 1) { var t = a + b; a = b; b = t; }
    return a;
}
const F20 = fib(20);              # 6765, computed by the compiler
var table[fib(10)];               # an array size is a const context
enum Op { ADD = 1; MUL = fib(7); }
#assert fib(10) == 55, "fib";

fn f(v): i64 {
    const SCALE = 3;              # a local const: visible to the rest of its block
    switch (v) { case fib(5): return 1; default: return 0; }
    return v * SCALE + fib(3);    # fib(3) here is an ordinary RUNTIME call
}
```

- **A `const` has no storage.** Every use is its value — an integer folds like an enum
  constant, on either side of an operator (6.7.14: `2 * N`, `1 + N` and `2 + N * 3` were a
  run-time multiply / add where `N * 2` folded; the values never differed), an f64 is its float literal, a string is its literal (passed where a `Str` is
  expected it is wrapped like the literal). `N = ..`, `N += ..` and `&N` are refused by name
  (a `for` step included, 6.7.3), and so is a field of it, `N.x = ..` or `N.x`, in code and in a
  const context alike (6.7.14: it was blamed on a missing struct declaration), a method call
  on it, `N.m(..)` / `N.m<T>(..)` ("const 'N' has no methods", 6.7.15), and a subscript, `N[i]` /
  `N[i] = ..` ("cannot subscript const 'N' - a const has no storage", 6.7.16: a local const said
  "undefined variable", a const context "expected ';'"). A statement that
  only names it (`N;`, `N + 1;`, a `for` step `N`) assigns nothing: it is the syntax error any
  name gets there, `expected '='` (6.7.14; it said "cannot assign to const 'N'").
  Its type is its value's (`const H = 1.5;` is an f64), and it takes one annotation, **`: f32` (6.7.23, the user's
  decision, 2026-12-19)**: `const K: f32 = 0.99;` is an f32 wherever it is read, its literal rounded once from its
  digits, an f64 value rounded, an integer keeping its bits with the warning a `var` gives. So is a const computed from
  f32s, `const K2 = K * 2.0;`. Any other annotation is refused (`const N: i32 = 5;`, `const D: f64 = 0.5;`).
- **Top level and inside fns.** Top-level consts are found by one pre-scan, so they may be used
  above their declaration and in any order (a const defined in terms of itself is refused);
  `pub` / `private` apply as to any declaration, and one top-level name is a const or a global,
  never both, on either side of the first top-level statement, for each name of a destructure too, and whichever file
  has the const, a `private` one included (6.8.2: `const y = 7; q = 2; var y = 2;` compiled, and a `case y:` still
  matched 7). A const and an **enum constant** of one name are allowed, and the last definition wins
  (§ *Declaring a global twice*, 6.8.2).
- **A local const** is visible to the rest of its block like a `var`, and a closure reads it by name. A const and a
  variable of one name in one scope are refused, in either order: a `var`, a parameter and, since 6.8.2, a `stack var`,
  a destructure's names and a `var` above the const in a top-level block. In an inner block a `var`, a destructure's name
  or a loop variable hides the const, and so does any name a closure declares; a const context there says *'y' is a
  variable* (6.8.2: in a top-level block the inner `var` was ignored and `y` read the const, and a `case y:` in a
  closure, or under a block's `var y`, read the const the variable hides).
- **Const contexts** take any integer const expression — literals, consts, enum constants,
  `sizeof`, `const fn` calls, arithmetic: a const's value, an array size (top level and in a fn,
  bare or element-typed), `#assert` (any expression since 6.7.2, `&&` / `||` included), a
  `case` label, an enum value. Anything else — a variable, an ordinary fn's call — is refused
  by name. A `const fn` call there is a call like any other (6.7.11): another file's `private`
  const fn is refused at the call (`'pk' is private to its file`), and a `#deprecated` one warns
  once per call site — before 6.7.11 every const context ran both silently. That holds where the
  evaluator never runs the call too (6.7.14): `1 || pk()`, `0 && pk()` and an if-expression's
  untaken arm are refused (they built), as the run-time `var X = 1 || pk();` always was. ⚠ An enum value, a top-level array size and the array size of a struct's or a union's field are read in pass 1, in
  source order: a `const fn` they call must be declared above them (a top-level const need not be), and a name that is a
  const and, further down, an enum constant still reads as the const there: with `const ZQ = 7; enum D { DD = ZQ; } enum E {
  ZQ = 3; }`, `DD` is 7 and `ZQ` 3, and `struct S { a: i64[ZQ]; }` in `D`'s place has 7 elements. So does a const such a
  value reads (`const Y = ZQ;` named in `D` is 7).
- **A `const fn` runs at compile time only in a const context**; everywhere else it is an
  ordinary runtime call, so the disassembly shows the call you wrote (user decision,
  2026-10-07). Its body is the pure subset, **checked at the definition, called or not**:
  integer, f64 and (6.7.23) f32 arithmetic, comparisons, `&&` / `||`, shifts with the runtime's semantics
  (`>>` logical, `>>>` arithmetic), locals (`var x = ..;`, typed `i64` / `i32` / `i16` / `i8` /
  `f64` / `f32` (6.7.23), a narrow one narrowing as at run time), local consts, assignment and `OP=`, if / elif
  / else, while, `loop` and `do … while` (6.7.5), `for (..; ..; ..)`, `for i in a..b`, return,
  break, continue, calls of const fns (recursion included), the exact f64 builtins
  (`f64_add`..`f64_div`, `f64_from`,
  `f64_to`, `f64_eq` / `lt` / `gt` / `le` / `ge`, `f64_neg`, `f64_abs`, `f64_floor`,
  `f64_ceil`, `f64_trunc`). Not: memory (`load64`, arrays, `&x`, fields — `a.x` is refused
  naming the rule, 6.7.14, and a subscript `a[i]` too, 6.7.15), syscalls, globals, an ordinary
  fn's call or a method call (`a.m(..)`, refused naming the rule, 6.7.15; `a.m<T>(..)` too, 6.7.16), a transcendental
  builtin, a generic const fn.
- **The same answer as run time.** Typing is the runtime's: an operator takes its f64 form when
  its LEFT operand is f64 (its f32 form when it is f32, a literal beside an f32 being one, 6.7.23), and an integer
  right operand contributes its bits. Such a mix warns as the same line in a fn does (6.7.23: `const A = 1.5 * 2;` was 1.5e-323,
  the bits 3, in silence). f64 is computed
  by an integer-only IEEE-754 implementation (the bootstrap compiler has no float), bit-exact
  with x86-64, AArch64 and RISC-V — round to nearest even, subnormals, infinities, signed zeros. A NaN
  is refused (its bits differ between targets), as are division by zero, an f64 out of the
  i64 range in `f64_to`, more than 10,000,000 steps, and calls nested deeper than 2,000.

## Booleans: `bool`, `true`, `false`, `!` (6.7.3)

```
var ready: bool = false;          # true is 1, false is 0
var big: bool = n > 100;          # a comparison is a bool
var ok: bool = !failed && big;    # so are !, && and ||
fn even(n): bool { return n % 2 == 0; }
fn set(on: bool) { .. }

var count = 10 + ready;           # a bool READS as the integer 0 or 1
```

`bool` is an 8-byte word (ADR-002 keeps `i64` the core: `sizeof(bool) == 8`) holding 0 or 1.
`true` and `false` are reserved words.

**A write into a bool is checked** (the user's decision, 2026-10-07). A bool variable (local or
global), field, parameter, fn return, multi-value-return element or const takes only a
**boolean value**: `true` / `false`, a comparison (`==` `!=` `<` `>` `<=` `>=`, and the
`f64_eq` / `f64_lt` / `f64_gt` / `f64_le` / `f64_ge` builtins), `!x`, `&&` / `||`, another bool
(a bool variable, field, parameter, capture or const, a call to a `: bool` fn — directly or through
`fncallN(&f, ..)` / `callptr(&f, ..)` with the callee written `&f`, 6.7.15), or any of these
in parentheses. Everything else is refused by name — the literals `0` and `1` included:

```
var b: bool = 1;      # error: cannot initialize bool 'b' with a value that is not a bool
b = n;                # error: cannot assign a value that is not a bool to bool 'b'
b += 1;               # error: compound assignment to bool 'b' is refused - its result is not a bool (write `b = b && c`, `b = !b`)
p.on = 2;             # error: cannot store a value that is not a bool into bool field 'on'
set(1);               # error: cannot pass a value that is not a bool to bool parameter 'on' of 'set'
fn g(): bool { return 1; }   # error: cannot return a value that is not a bool from bool fn 'g'
```

Write `x != 0` to make a bool of an integer. Arithmetic over a bool is an integer, not a bool:
`ok + 0`, `-ok`, `~ok` and `(a < b) + 1` are refused into a bool. An untyped variable stays an
integer whatever initialised it (`var x = a < b;` then `var c: bool = x;` is refused) — inference
would change what existing programs do. Raw memory is not checked: `store64(p, 7)` and `*p = 7`
through a `*bool`, and `ret2`, write what they are given; a `*p` read is an integer. (`*(&b)` of a bool variable is
b itself, read and checked as b is — 6.7.16, D70.)

**A bool reads as the integer 0 or 1 everywhere** — `n + ok`, `ok * 4`, a bool passed to an
`i64` parameter — and a condition (`if`, `while`, `&&`) still takes any integer.

**`!e`** is 1 when `e`'s word is 0, else 0. It binds like unary minus — its operand is a factor,
so `!x + 1` is `(!x) + 1` — and an `f64` operand is tested by its raw bits, as `if (x)` tests it
(`!(-0.0)` is 0; since 6.7.20 a float operand warns, as a float condition does — write `x == 0.0`). ⚠ Until 6.7.3 the lexer silently DROPPED a lone `!`, so `!x` compiled as `x`
(the dropped-bang lexer bug).

**`fn g(): bool`**: a bare `return;` in it is refused (it returns 0); running off the end
returns `false`; a tail call `return h(..);` must call a bool fn. **Consts**: a const is a bool
when its value is (`const DEBUG = true;`, `const ON = !OFF;`, a `: bool` const fn's result), and
every const context takes it as 0 / 1 (`#assert`, case labels, enum values, array sizes). A
`bool[N]` initializer list takes boolean elements — `true`, `false`, bool consts and, since 6.7.4
(a list element is a const context), comparisons and `!`. **`#derive`**: Serialize writes
JSON `true` / `false`; both decoders store 1 for `true` and 0 for any other value;
`#derive(accessors)` gives a typed getter `: bool` and a setter `v: bool`.

The checks are skipped under `cyrius lint`'s `--syntax-only` (a sibling file's names are unknown
there) and are not switched off by `CYRIUS_TYPE_CHECK=0`. The refusals are pinned by
`tests/gates/frontend/bool_checked.sh`; the runtime half by `tests/tcyr/crossos/bool_values.tcyr`.

## The if-expression (6.7.4)

```
var v = if (n > 0) { 1 } elif (n < 0) { 0 - 1 } else { 0 };
var s = f(if (debug) { 2 } else { 1 }, x);
return if (ok) { a } else { b };
const MODE = if (DEBUG) { 3 } else { 1 };      # const contexts too
var lim: i64[if (BIG) { 4096 } else { 64 }];
```

An `if` that appears where an EXPRESSION is parsed is an if-expression: each branch holds **one
expression** in braces — no statements, no `;` — and **`else` is required** (without it there is no
value). Only the taken branch runs. At the **start of a statement** `if` is still the if statement,
and a closure's `{ block }` body is statements as before.

A branch that holds anything but its one expression is refused in a generic too, where the generic is written, called or
not (6.8.4, the user's D7 of 2026-12-25): a `;`, more after the expression, an assignment, a statement, or nothing.

```
fn m<X>(x: X): i64 { var v = if (x.a == 1) { x.b ; } else { 2 }; return v; }
# error: an if expression branch holds one expression, without ';' - an if statement runs statements
```

Through 6.8.3 this compiled until something called `m` with a struct.

**Every branch is the same kind** — an integer (pointers and bools included), an `f64`, an `f32`, or
one struct type of 8 bytes or less, whose type the result keeps (so `var z: S = if ..`, struct
arguments and operator overloads see it). Mixing kinds is refused by name (`if expression branches
differ in type: an integer here, an f64 before it`), and so is a struct value over 8 bytes, a vector,
a `u128` (a `u128` name, and since 6.7.6 a `u128` `+` / `-` result such as `{ b - 1 }`, which compiled
and lost its high word) or a `: stack` pair — branch on a pointer (`&x`) instead. A whole dereference
of a `*S` — `{ *p }`, `{ (*p) }`, `{ *gp() }`, `{ *(&t) }` — is a struct value of S like `{ t }` (6.7.13,
6.7.10 decision 6): of 8 bytes or less it joins `{ *q }`, `{ s }` or a call returning S, the
destination copying it, and over 8 bytes it is refused as `{ t }` is — branch on the pointer, `if (c)
{ p } else { q }` (the user's decision D1 (a), 2026-10-15). Through 6.7.12 it was an integer: `var v: S
= if (c) { *p } else { *q };` bound a handle to the word `*p` read (a crash at every size) and `{ *p }
else { s }` was refused as two kinds. A whole dereference of a `*V` — `{ *pv }`, `{ (*pv) }`, `{ *gpv() }`, `{ *&v }`,
`{ **ppv }` — is that vector (6.7.13's D34), so it is refused as `{ v }` is (since 6.7.14; through 6.7.13 it compiled
to lane 0's word, with no diagnostic). A `u128` comparison
(`{ b == c }`) is an integer, as everywhere. The result is a `bool` when every
branch is boolean (6.7.3): `var b: bool = if (c) { x > 0 } else { false };`. ⚠ An untyped variable
holding a float is an integer (ADR-002), so `if (c) { u } else { 2.5 }` with `var u = 1.5;` is a
mix — declare it `: f64`. A branch `fncallN(&f, ..)` or `callptr(&f, ..)`, the callee written `&f`, is `f(..)`, wherever it stands
(6.8.7; the user's decision D3, 2026-12-29): beside an integer a `mk` that returns a struct of 8 bytes is a mix, `if (c) {
fncall1(&mk, 6) } else { 5 }` (write `fncall1(&mk, 6).a`), and a struct over 8 bytes or a vector is refused. Through 6.8.6
the first gave the struct's word, 6, and two calls of a 16-byte struct crashed. A callee held in a variable is a word, for
nobody knows its type. So is a vector refused that a closure captured, or that a method returns, `{ s.vv(5) }`
(6.8.7; an address and a lane before). In a generic a branch of
a `T` has the kind `T` gives it: `if (n) { x } else { 1.5 }` with `x: T` is an f64's (6.8.5,
[Generic Functions](#generic-functions)). And an untyped `var t = if (c) { 1.5 } else { 2.5 };` stays untyped (as
`var t = 1.5;` does); write `var t: f64 = ..`.

It is a **factor**: `if (c) {a} else {b} + 1` is `(if ..) + 1`, and `-if ..` negates it. A call
inside a branch is never a tail call, so deep recursion written as `return if (n == 0) {acc} else
{loop(..)};` grows the stack where `if (n == 0) { return acc; } return loop(..);` does not.

**In const contexts** (a const's value, a local const, an array size, `#assert`, a `case` label, an
enum value, a `const fn` body, and — since 6.7.4 — every element of a global array initializer list)
the compile-time evaluator runs the taken branch and only walks the others, so `if (N > 0) { 100 / N }
else { 0 }` never divides by zero. There a string is its own kind: `const B = if (DEBUG) {"dbg"} else
{"rel"};` is a string const, and a string mixed with an integer is refused. At run time a string
literal is a pointer word, so `if (c) {"a"} else {0}` compiles. Every array-list element now goes
through that evaluator: comparisons, `&&` / `||`, `!`, const fn calls and f64 const arithmetic are
legal elements (a `bool[N]` list takes `{1 < 2, !false}`), and a non-constant one is refused in the
const context's words. A kernel build bakes a constant-condition if-expression global.

The refusals are pinned by `tests/gates/frontend/if_expr_checked.sh`; the runtime half by
`tests/tcyr/crossos/if_expr_values.tcyr`.

## Generic Functions

A function may be parameterized over a type with `<T>`:

```
fn id<T>(x: T): T { return x; }
fn add<T>(a: T, b: T): T { return a + b; }
fn run(): i64 {
    return add(id(20), id(22));   # 42
}
```

The type parameter `T` may appear in parameter types (`x: T`), the return type
(`: T`), and inside the body (`var y: T`, `sizeof(T)`, `slice<T>`). In the whole declaration it hides a
struct, union or enum of its name, so a program's own `struct T` changes no library's `fn id<T>` (6.7.23;
through 6.7.22 the signature read the struct, and a call crashed or was refused). A type parameter may shadow a builtin
type's name too (`fn g<i32>(x: i32)`, `<u8>`, `<f64>`, `<cstring>`, `<Result>`, a vector): inside the generic the name
means the parameter, signature included, and an `#inline` body replayed there keeps the builtin (6.8.0; through 6.7.24
the signature read the builtin: a struct bound to it crashed or was refused, and a wider scalar bound was cut to the
builtin's width — `fn g<u8>(x: u8)` at `g<i64>(300)` read 44, a `*u8` parameter stepped bytes). At a call,
the concrete type is **inferred** from the argument in the parameter `T` types —
the first such parameter, wherever it sits (`fn g<T>(n, p: T)` infers `T` from
`g(2, p)`'s `p`). A struct argument — a struct local or by-value struct
parameter, a struct global, a call returning a struct (a generic call at the instance
it reaches, 6.7.11: `g(id(p))`, `g(mk1(p))` bind `Pt` and `Box<Pt>`) — binds `T` to that struct
on every call path (an expression, `var r = g(p)`, `r = g(p);`, `b.v = g(p);`,
`return g(p);`, an argument, a struct receive), exactly as the explicit
`g<Pt>(p)` does (6.6.10; before that only an inlined body inferred a struct, and
every other path ran the i64 base). A struct-typed **field** and a **method** declared to return
a struct are whole struct values too, and bind `T` as a struct local or a free call does — on every
receiver head the method arm takes and every call path: `g(w.p)` (`p: P2`), a nested `g(w.v.p)`, one
through a pointer `g(pw.p)`, `g(mk().p)`, `g((*pw).p)`, `g(b.mp2())`, a chain's method `g(w.gp().m())`,
a generic method's `: U` at what its argument binds (`g(b.idv(q))`), a `Str` field (6.7.17, the user's
D2, 2026-10-22: through 6.7.16 each ran the i64 base — `sizeof(T)` 8 for a 16-byte `P2` — and a body
reading `v.b` was refused as having no i64 instance; a program passing such a value now calls the
struct's instance, and a 9+ byte one at the top level is refused "call it inside a fn" as `g(q)` of a
struct global is). A generic method's `: *Box<T>`, its `: *T` at a scalar and its `: Box<T>` at a float or a narrow
integer bind what they are at the call (6.8.6): with `fn m<T>(self, b: *Box<T>): *Box<T>`, `gx(o.m(&b))` binds what `gx(&b)`
does, and `rd(o.mp(&n))` with `n: i32` and `fn mp<T>(self, p: *T): *T` reads 4 bytes; through 6.8.5 the first ran the i64
base, the second read 8, and `gx(o.mk(1.5))` was refused. Given to a function that is
no generic, `o.m(&b)` is judged as `&b` is: with a `b: Box<P2>` it is refused for a `*Box<i64>` or a plain `*Box` (6.8.6; it
was taken through 6.8.5). Inside a generic, a struct carrier's `T` field (`b.v` with `b: Box<T>`, `v: T`) is a value of
`T` as a `T`-typed name is: `rdb(b.v)` forwards `T` (the generic is a stub, as `rdb(y)` with `var y: T = b.v;` makes
it) and `var r = idt(b.v);` types `r` by `T` (6.7.17, beside D2; until then each was refused at the definition, called
or not). A call through `&f` binds what the call by name does, through an `x: T`, a `p: *T`, a `pp: **T` and a struct that
carries `T`: `g(callptr(&mk))` and `g(fncall1(&mk2, 5))` are `g(mk())` and `g(mk2(5))` (6.8.7; through 6.8.6 each ran the
i64 base, or was refused where a struct carries `T`). Only a WHOLE argument binds `T`: `g(p.y)` of a field declared with no
type, `i64`, an unsigned type or `bool` (a scalar field declared `f64`, `f32`, `i8`, `i16` or `i32` binds that type — below),
`g(p.x + p.y)` and `g(p + 1)` infer `i64` (through a `p: *T`, a typed pointer plus or
minus `n` is still that pointer — below; and where the operator gives a struct over 8 bytes, `g(p + q)` is refused since
6.8.7, for its parameter is an integer: write `g<Pt>(p + q)`), and through an `x: T` parameter so does
every POINTER — a `pp: *Pt` parameter, a `var q: *Pt` local, `&p`, a `*Pt` global,
field, call or method (6.7.14; through 6.7.13 a `var q: *Pt` local bound `Pt` here, against
this rule). Parentheses around the WHOLE argument carry what they wrap — a scalar's type too:
`g((h))` with `h: f64` is the `f64` instance, as `g(h)` is — and through an
`x: T` a whole dereference of a `*Pt` is the struct value `Pt` — `g((p))`, `g(*q)`,
`g((*q))` and, through a `p: *T`, `gsz((q))` / `gsz((&G))` call the `Pt` instance as the
plain spelling does — and a closure's captured struct binds as the struct local it
captures: `|| g(p)`, and `|| gsz(p)` through a `p: *T` (which passes the address of the
capture's copy). The user's decision D12 (a), 2026-10-18: through 6.7.14 each ran the i64
base (`sizeof(T)` 8; `g((h))` on the double's bits) and the captured `gsz(p)` was refused as not a pointer. A wrap
carries what it wraps in a generic's own body too: `vb((x))` and `gx((b))` forward `T` as `vb(x)` / `gx(b)` do, and
`var r = idp((&x));` types `r` as `idp(&x)` does (6.7.17; until then each was refused at the definition). A tuple literal
(`g((p, 3))`) binds nothing. An **f64** argument — an `f64`
local or parameter, an `f64` global, a float literal, a call returning `f64` (a
generic one at its `f64` instance), and (6.7.16) a closure's captured `f64`, as the local it
captures: `|| gid(h) * 2.0` (the user's D3, 2026-10-19; through 6.7.15 the capture ran the i64
base on the double's bits), and (6.8.0, an agent default (a31)) a **field** declared `f64` — `g(v.x)` with
`struct V { x: f64; }`, on every chain spelling: `p.x` through a `*V`, `G.x` of a global, `w.v.x` nested, `(v.x)`,
`mk().x`, a carrier's `b.v` of a `Box<f64>`, a union's or tuple's `f64` — as `var t: f64 = v.x; g(t)` does, and a
**method** declared `: f64` (or a generic method's `: T` at its `f64` instance) as its free call `P_m(&o)` does
(through 6.7.24 each ran the i64 base: `ad(v.x, v.x)` with `x + x` added the doubles' bits, and a bound met
`impl .. for i64`) — binds `T = f64` and calls the `f64` instance,
exactly as `g<f64>(h)` does, and a `: T` return there is an `f64`: `gid(h) * 2.0`
is a float multiply and `var v = gid(h);` declares an `f64` (6.7.9; before it the
call ran the i64 base — `dbl(h)` with `x + x` added the double's bits — and its
result was an untyped word, so `gid(h) * 2.0` multiplied the bits as integers with
a warning; so did `gg<f64>(&q) * 2.0`, a `T` named only in the return). The same
WHOLE-argument rule holds — `g(h * 2.0)` infers `i64`. An **f32** argument binds `T = f32`
the same way (6.7.21, the user's decision D8, 2026-12-14) — an `f32` local, parameter or
global, a closure's captured `f32`, a call at an `f32` instance (`g(g(f))`), and through a
`p: *T` a `*f32` / `&f` — and calls the `f32` instance, exactly as `g<f32>(f)` does: its
`x: T` / `var r: T` are `f32` slots (an `f64` value written into one rounds once, as into
any `f32`; an integer constant warns), `x + x` is a single-precision add, `sizeof(T)` is 4,
`Box<f32>`'s `T` field is 4 packed bytes, and a `: T` return carries binary32 in the
register an `f64` return uses, typed `f32` at every call spelling — `var v = g(f);`, a
destructure's `(T, i64)` element, an untyped global, and an if-expression branch's kind (an
untyped `var` that receives the whole if-expression stays an integer, as with f64 branches).
An `f64` value the instance returns as its `T` rounds once too, in every spelling:
`return h;`, a tail-shaped `return fd(..);` into a `: f64` fn (never a tail call there), and a
`(.., T, ..)` element of `return (a, b);`, of `ret2(a, b)` or of a forwarded multi-value call
`return pairf(..);` whose callee returns an `f64` in that place. A float
literal stays `f64`; a field declared `f32` (and a `: f32` method) binds `f32` as an `f64` one binds `f64` (6.8.0,
a31; through 6.7.24 it inferred `i64`: `sizeof(T)` 8). Through
6.7.20 `g<f32>(f)` was refused (*unknown type 'f32' as a type argument*) and `g(f)` ran
the `i64` instance on the bits: **an existing `g(f)` with `f: f32` now runs the `f32`
instance** — float math where it was integer math on the bit pattern. Since 6.7.23 a fn
may be declared `: f32` itself (the user's D20), and returns it the same way.
There is no per-type specialization syntax (the agent default a7, 6.7.21): a body that
needs a different formula at each precision branches on `sizeof(T)`, which is a constant
in each instance, each arm typed by `T` —

```
fn scale<T>(x: T): T {
    var r: T = x;
    if (sizeof(T) == 4) { var k: T = 0.5; r = x * k; }     # the f32 formula
    else { var k2: T = 0.25; r = x * k2; }                 # the f64 formula
    return r;
}
```

A **generic method** binds its
type parameters from its arguments exactly as its free spelling does: a struct
argument (`p.pick(q)` calls `P_pick$Q`, as `P_pick(p, q)` does), an `f64` one
(`p.id(h)` calls the `f64` instance, 6.7.9), a struct carrier (`p.cm(b)` with
`b: Box<Pt>`), and a type parameter on `self` binds the receiver's struct
(`fn me<V>(self: V)`: `p.me()` calls `P_me$P`) — on every call path, a chain
`mk().pick(q)` and `var w = p.pick(q);` included (6.7.11; before it every binding
but `f64` called the i64 base — the dead stub when the body uses the parameter as a
struct, so `p.pick(q)` returned 0, and a carrier was refused as a different struct
type). It takes explicit type arguments as its free spelling does: `p.id<f64>(h)`
calls the `f64` instance, as `P_id<f64>(&p, h)` does, and `var a = p.id<f64>(h);`
declares an `f64` — on a chain (`w.v.id<f64>(h)`), a `*P` receiver, as a statement, a
struct receive or a struct `return`, and `p.pick<T>(t)` forwards `T` inside a generic
(6.7.14, the user's decision D7 (a), 2026-10-16; before it the `<` was read as
less-than: "unknown field 'id'" and "undefined variable 'f64'"). Wherever `x.m(..)` is
a call, so is `x.m<..>(..)` (6.7.15): a multi-value destructure or re-assignment
(`var a, b = p.mm<i64>(3);`), a tuple capture, a `: stack` pair's `?`, destructure and
forward, the refusals of a pair bound to one name and of a multi-value call stored as a
struct, a method declared to return a vector, a `*T` result forming a `dyn`, a top-level
zone — through 6.7.14 those read the explicit spelling as no call ("multi-value
destructure needs a call on the right-hand side"; `var v = p.rs<i64>(3)?;` crashed) — and through
6.7.15 a fn whose only pair route was `p.rg<i64>(5)?` was one value to a caller above it (its `?` was read
as a free call `rg<i64>(`), so `var v = fwd(w);` there kept the tag in silence; since 6.7.16 it is refused
"bind both". And (6.7.16) wherever `x.m(..)` is a call, so is a method ending a chain on any receiver the method
arm takes — `w.p.m(..)`, `w.p.m<..>(..)`, `w.gp().m(..)`, `mk().p.m(..)`, `(*pw).m(..)` — at
every one of those lookaheads, each refusal worded as the single name's with the receiver as
written (``bind it first: `var a, b = w.p.m2(..);` ``; it named `P_m2` with no hint). A method of an
operator's result is one too (6.7.23): `(a + b).m(d)?` propagates a pair, `var t, v = (a + b).m(d);` binds both and
one name is refused. And the order of the definitions decides none of it: a fn that forwards a pair through a generic
(`return gen<Q>(q, d);`), a copied name or a generic struct's field is a pair to the callers above it as to those
below, where through 6.7.22 their `?` crashed when another struct's method of the name returns one value. The
explicit spelling's shape is `.m<..>(` where `m` is a generic method of the receiver's struct and **no field** of
it: a field of that name still wins, so `p.n < k` (and `p.n < k >> (j)`) is a comparison. A bound is then met at `f64`: `gb(h)` with
`fn gb<T: Show>` calls `impl Show for f64`'s method, and is refused without one, as
`gb<f64>(h)` is — and it needs no `impl Show for i64` (6.7.11: without one, `gb(h)`,
`gb<f64>(h)` and `p.bm(h)` were refused naming `i64`, or ran the dead stub). Any other
argument infers `i64`, or the width a scalar-returning call declares (on every call path since 6.8.0, a31: through
6.7.24 a generic whose body was not inlined ran the i64 base for it — `sz2(fi())` with `fn fi(): i32` 8 where the
one-statement `szt(fi())` was 4 — and through a `p: *T` such a call binds `i64`) — and (6.8.0, a31) the width a
field declares `i8` / `i16` / `i32` (or a method declared with one) binds: `sizeof(T)` of `g(v.y)` with `y: i32` is 4
(8 through 6.7.24), and a `var r: T` there narrows as in `g<i32>(..)`. A bound is met at that width too: `gb(v.y)`
(or `gb(o.mi())`, `gb(fi())` with `: i32`) needs `impl Show for i32` and calls it — through 6.7.24 `gb(v.y)`,
`gb(o.mi())` and a `gb(fi())` whose body was not inlined ran `impl Show for i64` (which `gb<i64>(v.y)` keeps), while an
inlined `gb(fi())` already called i32's impl, or was refused without one ("no struct type in scope"). A local of a
narrow type still binds `i64` (6.3.9): `gb(t)` with `var t: i32` meets the bound at `i64`.

**Through a pointer parameter** (6.7.14). A `p: *T` parameter binds `T` to what its
argument POINTS AT: a `*S` local, parameter (an untyped impl `self` included), closure
capture or global, a field declared `*S` reached through a chain (`w.p`, `wp.p`,
`G.p`, and since 6.7.17 through a method or a call head: `o.gw().p`), a call returning `*S` (a generic one at the instance it reaches: `gsz(gpi(gp))`
with `fn gpi<T>(x: *T): *T`; since 6.7.17 a method `b.mpp()` too), and `&G` / `&l` of a struct, or of an array of structs,
whose first element it points at (6.8.7; an `i64` before) — as a struct value already
does (its address is passed, 6.6.20; since 6.7.17, D2, a struct field `gsz(w.s)` or method result `gsz(b.ms())` as well,
which were refused "a struct value is no address") and as a `*Box<T>` carrier does. With
`fn gsz<T>(x: *T): i64 { return sizeof(T); }`, `gsz(&gs)`, `gsz(gp)`, `gsz(w.p)` and
`gsz(mkp())` call `gsz$S` (24 for a 24-byte `S`), exactly as `gsz<S>(&gs)` does, and a
generic that uses `T` as a struct through the pointer (`return x.a;`) is called at the
struct instead of being refused as its stub — inferred or forwarded (`fn fw<T>(x: *T) {
return gsz(x); }`), and on a generic method (`o.pk(gp)`). The user's decision D8 (a),
2026-10-16: through 6.7.13 only a `*S` LOCAL bound `S` — through `x: *T` and `x: T`
alike — and every other spelling ran the i64 base (`sizeof(T)` 8, a `var y: T` one
word, a `: *T` result an untyped pointer). `&p` of a pointer is a `**` and binds
nothing here; any other argument infers as above. A pointer to a **scalar** binds that
scalar the same way (6.7.15, the user's decision D11 (a), 2026-10-18): a `*i32` — a local,
parameter, capture or global, a `: *i32` call, a field declared `*i32` — binds `i32`, a
`*i8` / `*i16` theirs, a `*f64` `f64`, and `&x` of a signed narrow or `f64` local or global
its own type, so `second(pa)` with `fn second<T>(p: *T): i64 { return *(p + 1); }` and
`pa: *i32` calls `second$i32` and reads `pa[1]`, and `gd(&h)` with `h: f64` calls the `f64`
instance (an `f64` result), exactly as `second<i32>(pa)` / `gd<f64>(&h)` do. Through 6.7.14
they ran the i64 base: `sizeof(T)` 8, `p + 1` stepping 8 bytes and `*p` reading 8. A `*f32`
binds `f32` (6.7.21, with D8 above). A pointee that is no type argument — `*u8` .. `*u64`,
`*bool` — and `*i64` bind `i64`; through `x: T` no pointer binds. A typed pointer plus or minus `n` is still
that pointer (6.7.15, the user's decision D23 A, 2026-10-18): through `p: *T`, `g(ps + 1)`,
`g(1 + ps)`, `g((ps) - 1)`, `g(w.p + 1)` bind what `ps` / `w.p` point at, and a `*i32`'s
`pa + 1` binds `i32` — through 6.7.14 each ran the i64 base (`p + 1` stepping 8 for a 24-byte
`S`). `&s + n` is a byte pointer (6.7.11's D15) and binds nothing, nor does a distance
`ps - qs` or a bitwise result (`ps + 1 & 3`). A whole dereference binds as the pointer it reads
(6.8.0, an agent default (a23)): with `pp: **S`, `g(*pp)` binds what `var q: *S = *pp; g(q)`
binds — `gsz(*pp)` is 24 for a 24-byte `S` (through 6.7.24 the i64 instance, 8), `*pp` of a
`**i32` binds `i32` — wrapped (`g((*pp))`, `g(*(pp))`), `g(**ppp)` of a `***S`, a `**S` field
(`g(*b.v)`), a `: **S` call, `*&p` and `*(pp + 1)`, on a free call, a method and a named
argument; and the same through `pp: **T` (`s2(*ppp)`) and into a `*Box<T>` / `Box<T>` carrier
(`gx(*ppb)` with `ppb: **Box<Pt>`, refused *a different struct type* through 6.7.24). In a
generic, `*pp` of its own `pp: **T` (or `*b.v` of a carrier's `v: **T` field) passed to a
`p: *U` or a carrier forwards `T`: a forwarder into a stub is a stub (refused at its
definition through 6.7.24), and `var r = gd(*pp);` types `r`. A VALUE is still no pointer here:
`g(*p)` with `p: *S` is refused *a struct value is no address*, `*ppp` of a `***S` (a `**S`)
binds nothing, and through `x: T` `*pp` binds nothing (`**pp` binds `S`).

**Through a pointer-to-pointer parameter** (6.7.14). A `T` that no `x: T` / `p: *T`
parameter and no generic struct carries is carried by the first parameter declared
`pp: **T` (or deeper, below): a `**S` argument binds `T` to `S`, the struct it points through to — a `**S`
local, parameter, closure capture or global, a field declared `**S` reached through a chain
(`w.pp`, `pw.pp`, `h.w.pp`, and since 6.7.17 through a method or a call head: `o.mw().pp`), a call
returning `**S` (a generic one at the instance it reaches; since 6.7.17 a method `o.mpp()` too, and
a generic method's `: **U` — through 6.7.16 a method result ran the i64 base, `sizeof(T)` 8, beside the
user's D2 of 2026-10-22), and `&p` / `&G` of a `*S` local, parameter or global. With
`fn st<T>(pp: **T): i64 { var a = *pp + 1; var b = *pp; return a - b; }` and a 24-byte
`P3`, `st(pps)` calls `st$P3` and steps 24, exactly as `st<P3>(pps)` does, and
`fn tg<T>(pp: **T): i64 { return take(**pp); }` hands `take(p: *P3)` the struct — on a free
call and a generic method alike, so a `: T` result is the struct (`var v = gd(pps);`). The
user's decision D40 (A), 2026-10-16: through 6.7.13 every such call ran the i64 base —
`*pp + 1` stepped 8 and `take(**pp)` passed the first field as the address (a fault). A
scalar pointee binds as through `p: *T` (6.7.15, D11 (a)): a `**i32` — the same sources, and
`&p` of a `*i32` — binds `i32` (`*pp + 1` steps 4), a `**f64` `f64`. Parentheses around the
whole argument are transparent and a `**S` plus or minus `n` is still that `**S` (6.7.15, the
user's decisions D22 A / D23 A, 2026-10-18): `tg((pps))`, `tg((&ps))`, `tg(pps + 0)`,
`tg(0 + pps)` hand `take` the struct, as `tg(pps)` does — through 6.7.14 they ran the i64 base
and faulted; `&ps + n` is a byte pointer and binds nothing. A `ppp: ***T` — and any deeper
`*..*T` — binds `T` the same way, one pointee down per star (6.7.15, the user's decision D24 A,
2026-10-18): `fn s3<T>(ppp: ***T)` called `s3(ppps)` with `ppps: ***P3` steps `**ppp + 1` 24
and `t3(ppps)` hands `take(***ppp)` the struct, exactly as `s3<P3>(ppps)` / `t3<P3>(ppps)` do,
from every source above and from `&pps` of a `**P3` (through 6.7.14 the i64 base: 8, and a
fault). A `*S` (one star) into `**T`, a `**S` into `***T`, a `**u8` bind nothing (`i64`), and a
direct or struct carrier wins over `**T`: `fn mix<T>(pp: **T, x: T)` binds from `x` (and since 6.7.16, the
user's D97, a `**P3` where a `*Bx<Q2>` carrier made the parameter `**Q2` is a pointer to another struct, refused).
A `pp: **Box<T>` parameter (T the generic's own) compiles since 6.7.15, its pointee read
as the body reads `Box<T>` — at the base `Box<i64>`, in an instance its own `Box<..>`, so `**pp`
is that struct: `nb<i64>(&p)` / `nb(&p)` with `p: *Box<i64>`, `nb<Pt>(&q)` with `q: *Box<Pt>`
(through 6.7.14 the definition was refused *unknown type 'T' as a type argument*). It
carries `T` as `p: *Box<T>` does (6.7.16): a call reads its whole argument through its pointers,
as a `pp: **T` reads its own — `&q` of a `*Box<Pt>`, a `**Box<Pt>` local, parameter, global,
field or `: **Box<Pt>` call, wrapped, and since 6.7.17 a `: **Box<Pt>` method or a field after one
(`nb(o.mbb())`, `nb(o.mw().bb)`, refused "a different struct type" before) — and the `Box<Pt>` there binds `Pt`, so `nb(&q)` calls
`nb$Pt` as `nb<Pt>(&q)` does; a `ppp: ***Box<T>` reads one pointee down per extra star, a
`Pair<i64, T>` its slot, a `Box<i32>` its scalar, on a free call and a generic method alike.
Through 6.7.15 `nb(&q)` ran the `i64` base and read `Box<Pt>.n` at `Box<i64>`'s offset. Anything
else (`&ps` of a `*Pt`, a `*Box<Pt>` into `**Box<T>`) binds nothing.
A generic passing its own `T` into a stub's `pp: **U` (`s2(pp)` with `pp: **T`, `s2(&p)` with `p: *T`, `s2(*ppp)`
with `ppp: ***T`, a `***U` from a `***T`, a method's) is a stub, as a forward into an `x: T` / `p: *T` makes it (6.8.0):
its scalar calls are refused naming it, its struct calls run — through 6.7.24 it was refused at its definition, called
or not (*generic 's2' has no i64 (or other scalar) instance*).

**Through a generic struct parameter** (6.7.8). A `T` that no `x: T` parameter
carries is inferred through a parameter whose generic struct names it as a whole
type argument — `fn gx<T>(b: Box<T>)`, `fn g2<T>(p: Pair<i64, T>)`: the argument's
instance binds `T` to its type argument in `T`'s slot, so `gx(b)` with
`b: Box<Pt>` calls `gx$Pt` and `b: Box<i32>` calls `gx$i32`, as `gx<Pt>(b)` /
`gx<i32>(b)` do (before 6.7.8 the call reached the `Box` base and was refused). The
WHOLE argument must be the instance: a local or by-value parameter, a struct
global, or a call returning it — or a pointer to one, which binds what it POINTS AT:
`&b`, a `bp: *Box<Pt>` name or a call returning one, a field declared
`bp: *Box<Pt>` reached through a chain (`h.bp`, `hp.bp`, `self.bp`, `G.h.bp`). An
inline `b: Box<Pt>` field and a method returning `Box<Pt>` or `*Box<Pt>` bind it too, on
every receiver head and call path a struct-typed field binds `x: T` (6.7.17, the user's D2,
2026-10-22): `gx(h.b)`, `gx(hw.h.b)`, `gx(pw.b)`, `gx(mkh().b)`, `gx(o.mh().b)`, `gx(o.mkb())`,
`gpx(o.mpb())` call `gx$Pt` / `gpx$Pt` — through 6.7.16 they reached the base, refused as a
different struct type. That
holds through a `*Box<T>` parameter, which also takes a `Box<Pt>` value (the call
passes its address), and through a by-value `b: Box<T>` — address-passed when the
instance is over 8 B, so `gx(&b)` / `gx(bp)` hand `gx$Pt` the same address, as
`gx<Pt>(&b)` does. Before
6.7.8 (6.7.9 for the by-value parameter) these pointer calls compiled, ran the `i64`
base and read `b.n` at `Box<i64>`'s offset — `b.v.y`, silently. Parentheses around the
WHOLE argument and a whole dereference of such a pointer bind `T` as the plain spelling
does (6.7.11): `gx((b))`, a wrapped call returning the instance, `gx(*bp)` and `gx((*bp))` call `gx$Pt`, and
`gw((w))` / `gw(*wp)` with `w: W1<i32>` call `gw$i32` — they reached the base, refused
as a different struct type (through 6.7.10 a carrier of 8 bytes or less compiled there and
read `W1<i32>` with `W1<i64>`'s layout). A tuple literal (`gx((b, 3))`) binds nothing. A plain `p: *T` binds by
the pointer rule above. A **generic** call's own result binds `T` as the instance that call
reaches (6.7.11): `gx(mk1(p))` with `fn mk1<T>(x: T): Box<T>` calls `gx$Pt`, as
`gx<Pt>(mk1(p))` does — inferred or explicit (`gx(mk1<Pt>(p))`), nested
(`gx(mk1(mk1(p)))`), and through a `: T` generic (`gx(id(b))`); before 6.7.11 the call
was typed by `mk1`'s base return, the generic `Box`, and refused as a different struct
type. An `x: T` parameter wins over a struct one; `T` nested deeper (`Box<Pair<T>>`)
is not inferred — write `gx<Pt>(..)`.

Type arguments may be **inferred** from the call (`add(1, 2)`) or written
**explicitly** (`add<i64>(x)`, `add<i32>(x)`). A nested argument's closes may run
together: in `g2<P<P<R>>, i16>` the `>>` closes both `P` lists, and `, i16` is `g2`'s
second argument (6.7.15; through 6.7.14 it was read as `P`'s, binding `B` to i64 with no
diagnostic, and `fn f(a: Box<Box<Pt>>, b: i64)` was refused naming `b`). Inside a generic body a type
parameter may be **forwarded** — `fn outer<T>(p: T) { return inner<T>(p); }` calls
`inner`'s instance for whatever `T` is bound to (v6.6.8; before that `T` read as
"no type" and the call silently hit the i64 base, returning 0 for a struct `T`). A
type argument is a struct, `i8`/`i16`/`i32`/`i64`, `f32`/`f64`, or a type parameter in
scope (`f32` since 6.7.21, D8); anything else (an
undeclared name, a variable, `u8`..`u64`, `bool`, `ptr`, an enum name) is a compile error naming it (v6.6.8; an enum's values are i64, so write `i64`) — with type arguments of its own too:
`g<Nonexist<u8>>(0)` is *unknown type 'Nonexist' as a type argument*, and a type parameter
written with arguments (`h<T<u8>>`) is *a type parameter takes no type arguments* (6.7.14;
both ran the i64 base). So is one written with arguments in any annotation — `fn g<U>(u: U<Nope>)`, `var l: U<i8>`,
`*U<i8>`, `[U<i8>]`, `sizeof(U<i8>)`, a `: U<i64>` or `: *U<i64>` return, a field `a: T<i64>`, a trait member's
signature — refused once at the name, *a type parameter takes no type arguments: 'U'*, with the list stepped, under
`CYRIUS_MONOMORPH=0` too (6.7.17, the user's D6; the list was ignored, and a return or a field was a parse error with
a cascade). Only a generic struct takes type arguments (and, by declaration, `Result` or an enum
that declares its own `<..>` — below): a non-generic struct or
a scalar written with them — `var c: Pt<i64>;`, `g<Pt<i32>>(0)`, `g<i64<u8>>(0)`,
`Box<Pt<nosuch>>`, `fn f(p: Pt<i64>)`, a `: Pt<i64>` return, `Vec<Pt<i64>>` — is refused
once, at the name: *'Pt' is not a generic struct: it takes no type arguments* (*'i64' takes
no type arguments*) (6.7.15, the user's D6; through 6.7.14 the list was skipped unread, so a
name inside it was never checked). Since 6.7.16 (the user's D7) these positions say so too: a
pointer field `p: *Pt<i64>`, a by-value field `f: Pt<i64>` / `g: i64<u8>` (a struct's or a
union's), a trait member's type, a multi-value element `(Pt<i64>, i64)`, a `*fn(Pt<i64>): i64`
type, a `**Pt<i64>` parameter, a slice element `[Pt<i64>]` / `[*Pt<i64>]` (a generic struct's own list is read there:
`[Box<i64>]` declares, 6.7.16's D89), a scalar return
`: i64<u8>`, and `*i32<u8>` as a local, a global, a return or a field — once, at the name, with
the list stepped (a scalar return, a by-value field and a slice element were parse errors; the
rest compiled with the list ignored). A tuple element is too — `(i64<u8>, i64)`, `(f64<i32>, ..)`, `(bool<u8>, ..)` in a
local, a global, a parameter or a field is *'i64' takes no type arguments* at the element's name (6.7.16, the user's
D93; it compiled with the list ignored). Each of these refusals holds under `CYRIUS_MONOMORPH=0` as well — every
position, a name inside a generic's own list (`Box<Pt<i64>>`) included, the same line at the same name (6.7.17, the
user's D102; the flag stepped every list unread, so they compiled there). An enum, `Result`, `Option`, `Tagged` and `cstring` take a list by what they
declare (6.7.16, the user's D88): one that declares no type parameters — an enum written without `<..>` (declared above
or below the use), `Option` and `Tagged` (lib/tagged.cyr declares `enum Option: stack`), `cstring`, a program's own
`enum Result` written without one — given a list (`var e: Color<i64>`, `fn f(p: Option<i64>)`, `s: cstring<i64>`) is
*'Color' takes no type arguments*, once, at the name, in every position above (where the bare name is refused already —
an enum return, a type argument — that one line stands alone); `Result` (lib/result.cyr's `enum Result<T, E>`, two
when no enum declares it) and an enum declaring its own `<..>` have the list READ as a type-argument list — `Result<Nope>`
is *unknown type 'Nope' as a type argument*, `Result<i64, Pt, Pt>` D5's *'Result' takes 2 type arguments, 3 given*, a
struct declared further down a name — and name the 8-byte handle whatever the list holds: `fn g(): Result<i64, Pt>`
compiles. Through 6.7.15 every such list was stepped unread (a name in it was never checked; a trait member's
`: Result<Nope>` against an impl's `: i64` compiled), and a fn's own `: Option<i64>` / `: Result<..>` return was *expected
'{', got '<'* with a cascade. Under `--syntax-only` each is silent, as D6's are. A list longer than its generic declares — `var b: Box<i64,
i64>;` with `struct Box<T>`, `g<i32, Pt>(5)` on `fn g<T>`, in any position — is refused once, at
the first extra argument: *'Box' takes 1 type argument, 2 given* (6.7.16, the user's D5; through
6.7.15 the extra argument was read and dropped). A fn or method that is not generic takes none: `nf<i64>(6)`,
`p.m<i64>(1)` (on any receiver or chain, a bounded `T`'s member that is not generic included) is refused once, at the
name — *'nf' is not a generic fn: it takes no type arguments*, *'Pt.m' is not a generic method: it takes no type
arguments* — and the call parses as `nf(6)` / `p.m(1)` (6.7.16; the `<` was read as less-than: *undefined variable
'nf'* or *unknown field 'm'*, then *undefined variable 'i64'*); an intrinsic or a builtin the same (`mulh64<i64>(2, 3)`,
`load64<i64>(p)`: *'mulh64' is not a generic fn: ...*). Only a list of type names is read so: `p.n < a, b >
(c)` stays two comparisons. An address takes no list either: `&nf<i64>` is that line, the address `&nf`'s; a generic
fn's instance has none to take — `&g<i32>` (a local's or a global's initializer, a `callptr` argument) is refused once
at the name, *cannot take the address of a generic instance: 'g' - wrap the call in a fn that is not generic and take its
address* (6.7.17; both were *undefined variable 'i32'* + *expected ';', got '>'*); `&g` is the base's address. On a receiver with no struct — an untyped variable or parameter, a const, a variable whose
annotation was refused, an undefined name, an enum's name — `x.m<i64>(1)` is refused as `x.m(1)` is, the list stepped
(6.7.16; a const said *has no fields*, and each went on to *undefined variable 'i64'*). A token that is no name at all
(`Box<1 + 2>`, `id<"s">(3)`, `id<*Pt>(p)`, `Box<>`) is refused once, at the token, by what
it is — *a type argument is a type name, got number 1* — and `u128` by its text (*u128
cannot be a type argument*); the rest of that argument is skipped, so the statement parses
on (6.7.14; before, the token's value was read as a name — *unknown type 'truct'* — and a
call's `+ 2>(3)` cascaded). An explicit call whose type argument is refused — any of the
above, a vector or `Option` (*generic type-args must be a scalar … or a struct*), a tuple, a
slice — reports that one error: no instance is minted and its arguments are not judged
(6.7.14; `g<f64v2>(b)` with `fn g<T>(p: *T)` also refused `b` against a minted `g$i`'s
`p: *i64`).

**Monomorphization.** Cyrius is i64-everywhere (ADR-002), so a generic
definition's base *is* its i64 instantiation: the body is emitted once with
`T → i64`, and i64-typed calls are ordinary direct calls to it. A non-i64 type
argument (`add<i32>`, `Box<Point>`) is **monomorphized on demand**: the
specialized instance `add$i32` / `Box$Point` is emitted **once** (deduped — a
second `add<i32>` call reuses it) and called normally. There is no runtime type
dispatch — `T` is resolved entirely at compile time. With monomorphization turned off
(`CYRIUS_MONOMORPH=0`) an explicit call — `g<i32>(3)`, `p.m<i32>(1)`, in any position — is refused by name at its
`<`: *explicit type arguments need monomorphization (CYRIUS_MONOMORPH=0 turns it off)*, once, and read as the base
call, so nothing cascades (6.7.17, the user's D7; it was *undefined function 'g'*, or *'Pt.m' is not a generic
method*). An instance is named by its
type argument — `i8` / `i16` / `i32` / `f32` / `f64` for a scalar (`f32` is `g$f32`, never the
`i32` instance), the struct's own name
for a struct — and a struct named exactly like a scalar (`struct f64`, which
`add<f64>` then binds) is marked `.f64`, so a scalar type argument never shares an
instance with a struct one (6.7.11: `add<f64>` was `add$i`, the instance of a `struct i`
too, and the second call ran the first's body). A two-parameter instance is
`g2$i32$P`, and a type argument that is itself a generic struct's instance is
bracketed: `g2<P<R>, i32>` is `g2$<P$R>$i32` and `g2<P, R<i32>>` is `g2$P$<R$i32>`
(6.7.14: both were `g2$P$R$i32`, so the second call ran the first's body and
`Two<P, R<i32>>` took `Two<P<R>, i32>`'s layout). A one-parameter name needs no
bracket (`Box$P$R`). These names are what a diagnostic and a coverage dump show. The base
and every instance parse the same body, but an error in it is reported once, at its token,
with its notes once (6.7.14; through 6.7.13 it was printed once per instance — `i += 1 2;` in a
generic called at three types printed its *expected ';'* three times — and a note after it with
each). A generic struct's fields are parsed again per instance the same way: `b: nosuch` in
`struct W<T>` used at three types is one error and one note. A warning is printed once per token
and message too (6.7.15; through 6.7.14 `var p: *i64 = q;` in a generic called at three types
printed *assigning non-pointer to typed pointer* three times, and a warning in an `#inline` fn's
body once more per call); a different warning at the same token — `x.m()` discarding `P.m`'s
`#must_use` result in one instance and `Q.m`'s in another — still prints each. So are the errors
the parser's own checks print beside the emitters (6.7.15): `h(1, 2)` to a one-parameter `h` in a
generic called at two types printed *'h' expects 1 argument, got 2* three times, a second
subscript `a[0][1]` twice, and an argument or a return of the wrong shape once per instance.

**A float mix on a value of `T` warns where the base is bound** (6.8.0, an agent default (a30)). The base — the `T` =
i64 instance — is parsed at the definition whether or not a call binds it, every `T`-typed value an i64 there. A mix
whose integer operand is typed by `T` — `return a + half(d) * 2.0;` in `fn blend<T>(a: T, b: T): T` with `fn half(x:
f64): f64`, `a * half(d)`, `half(d) - a`, `if (a < half(d))`, `s += half(d)` on a `var s: T`, `h += a` on an `f64` `h`,
and their f32 forms — warns (*integer arithmetic with an f64 right operand* and its kin) only where the base is bound:
`blend(3, 5)`, `blend<i64>(..)`, `&blend`, a method or an operator at i64, a global's initializer, or a generic whose
own base is bound so (`ou(3, 5)` with `ou<T>` calling `blend(x, y)`). A closure literal in the body is the base's too:
`|x| { var s: f64 = a + half(1.0); .. }` with a captured `a: T` warns only where the generic's base is bound, and a base
bound inside one is held on the generic. Called only at `f64`, or never, `blend` warns nothing, and each instance judges
its own operands as any fn does (at `f32`, `a + half(d)` warns *f32 arithmetic with a non-f32 right operand*: `half(d)`
is an f64 there). An operand typed without `T` warns at the definition, called or not, though its tokens name a
`T`-typed value: `k + half(d)` with `var k = 5`, `sizeof(T) * half(4.0)`, a field (`s.a + half(1.0)`, `s.a +=
half(1.0)`, `half(1.0) < s.a` — even beside a parameter `a: T`; from 6.8.5 the `n: i64` of a `b: Box<T>` too), a call
whose callee declares its return without `T` (`isf(a)` with `fn isf(x: f64): i64`, a method of one, `szt(a)` with
`fn szt<U>(x: U): i64`, an untyped return, `mkp(p)` with a `: *U` return, read as the pointer), a builtin's call
(`f64_to(a)`), a subscript's index (`arr[a] += half(1.0)`),
a `*T` (or `T[4]`) read as the pointer (`p + half(4.0)`), and an operator whose result is an integer at every `T` (`(a <
2)`, `a % 2`, `a << 1`, `(a & 1)`, `&a`, `!a`). Only an operand whose value is typed by `T` is held — `id(a)`, `gen2(p,
0)` with `fn gen2<U>(x: *U, k: i64): U`, `mkp(p)[0]`, `p[i]`, a generic method's `s.gm(a)`, and a dereference (`*p`,
`*mkp(p)`, `**pp` of a `pp: **T`: the element through a narrow pointer, an `f32` at `T` = `f32`, by the dereference rule
of [Pointers](#pointers)). Through 6.7.24 each such mix warned at the definition, called at f64 or never (the values
were right). An untyped name bound to one value of `T` is one too, whatever gives it: a method's result, a carrier's
field declared with `T`, a dereference, an `if` value, an operator whose first operand is one (`var e = o.mv(x);`
`var e = idv(x) + x;`, then `e + 1.5`; 6.8.5, it warned at the definition). Pinned by
`tests/gates/frontend/generic_base_float_mix_warn.sh`.

**A generic is not refused for an i64 that nothing calls it at** (6.8.5, the user's D1 of 2026-12-25). What a body means at
some other type alone is no error of the generic. It waits on the base, and is printed, once and at its place in the body,
when something uses the generic at an i64: the uses are those of the float mix above, a call from a fn nothing calls too.

```
fn g<T>(x: T, n: i64): T { return if (n) { x } else { 1.5 }; }   # an f64's
fn idv<U>(x: U): U { return x; }
fn a<T>(r: *T): i64 { return idv(*r).a; }                         # a struct's with a field `a`

g(2.5, 1);    # 2.5
g(2, 1);      # error, at the 1.5 above: if expression branches differ in type: an f64 here, an integer before it
```

What waits is a refusal of a value that comes from `T`:

- an `if` value with a branch of `T` beside an f64, an f32 or a small struct, and one whose struct is over 8 bytes at an
  i64 alone (`Two<T>` with two `T` fields is 8 at an i32);
- a field, a method or a store on the result of a generic call or method (`idv(*r).a`, `idp(r).a = 5;`, `o.mv(x).m()`),
  on a value in parentheses (`(*(h + 1)).a` with `h: *T`, `(**p).a` with `p: **T`), and on a `T` field of such a result
  (`idv(t).u.a` with `t: Two<T>`); and on an untyped name bound to such a value (`var v = o.mv(x); v.a`), or to an
  operator's result whose first operand is one, where some struct has that operator (`var v = x + y; v.a`);
- a `dyn` formed from a `*T` or a value of `T` (`show(h)`), and an operator's result passed to a struct parameter
  (`take(x * 2.0)`);
- the bare name of a struct of `T` that a closure captured (`|n| n + s` with `var s = Two<T> { x, x };`): a word at an i32,
  the closure's copy at an i64. A struct with more than 8 bytes at every `T` is refused where it is written (*Closures*);
- the width of a slice's elements, where one side's is that of `T` (`var u: [i32] = s;` with `s: [T]`; *Slices*);
- a struct that is the right one at some `T` alone (6.8.6; each was refused, also at that `T`). With `mk(): Box<P>`: passed by value
  (`take(b)` with `b: Box<T>` and `fn take(b: Box<P>)`), copied (`var c: Box<P> = b;`, `c = b;`), declared from a call
  (`var c: Box<T> = mk();`), stored in a field, an element of a literal, returned (`return b;` from a `: Box<P>`, `return x;` with
  `x: T` from a `: P`), `P2 { x, 1 }`, which is short of a field while `x` is one word, and `Box<T> { 7, 8, 5 }`, which has
  an element too many while a `T` is one;
- a `match` arm `V(n) =>` or `W() =>` of an [inline enum](#over-an-inline-enum--vx--binds-the-payload-6723) over a value of `T`
  (6.8.6): `match x { V(n) => { .. } _ => { } }` with `x: T`, over an untyped name bound to one (`var y = x; match y`), and over
  a `T` that a closure captured. Used at the enum it binds the payload; `g(5)` is *a match arm names a variant, and `V(n)`
  calls its constructor ..*. Through 6.8.5 the first ran no such arm at an i64, with no message, and the other two were
  refused where they are written, for the enum too.

What is wrong at every `T` is still refused where the generic is written, called or not: `if (n == 1) { x } elif (n == 2)
{ 1 } else { 1.5 }` (no `T` makes one kind of the last two), `plain(n).a` with `fn plain(n: i64): i64`, an undefined name
beside any of these. (An `if` value inside an operator or a call in another one's branch, `2.0 * (if ..)`, is said only when
something uses the generic.) Through 6.8.4 each of them was refused there, though every call was at the type that takes it. Pinned
by `tests/gates/frontend/generic_judged_where_used.sh`.

**An object gives away a generic only where it has an i64 instance** (6.8.5). An `object;` and a `shared;` build export a
generic by its plain name, and that is its i64 instance: C calls `idv(7)`. A generic that has none is not exported: one an
error waits on, as above, one that uses `T` as a struct, one whose bound i64 misses, and one that calls such a generic with
its `T`. A caller in another object gets the linker's *undefined reference*, and `dlsym` finds nothing. The object's symbol
table lists it as `g<T>`. Through 6.8.4 the last three were exported, and answered 0 or a value computed with it.

**A generic that uses `T` as a struct has no i64 instance.** When a `T`-typed
value — a parameter or a `var q: T` local, or a struct carrier's `T` field (`b.v.y`
with `b: Box<T>` / `b: *Box<T>` or a `var x: Box<T>` local, where `Box` declares
`v: T`; 6.7.11, before it such a definition failed to parse, called or not) — is
used as a struct (`p.y`), there is
no valid i64 form, so the base is a dead stub, and any use that would reach it is
a compile error naming the fn: a scalar call (`g(5)`, `g<i64>(5)`, `g<i32>(5)`,
in any position, tail included), `&g`, and a generic that FORWARDS its own `T` to
such a generic (`fn outer<T>(p: T) { return g(p); }` makes `outer(5)` an error
too, whichever order the two are defined in). Call it with a struct argument or a
struct type argument (6.6.10; before that each of these compiled and returned 0).
A use written after parentheses is the same use, the wrap transparent as everywhere (6.7.14's D24 (a); 6.8.0, an agent
default (a12)): `(h).z`, `((h)).z`, `(x).z` for a `var x: T`, `(*p).z` and `(p).z` for `p: *T`, `(b).v.z`, `(b.v).z`
and `((b).v).z` for `b: Box<T>` make the base the stub as `h.z` does, and run at a struct `T`; `(h).show()` and
`(b.v).show()` under `T: Show` are bounded calls, a scalar `T`'s too, and `(h).other()` is refused by the bound as
`h.other()` is; `rdb((b).v)` forwards `T` as `rdb(b.v)` does. Through 6.7.24 each was refused at the definition,
called or not (*no struct type in scope for 'h'*), and `gg(5)` met that error instead of the stub's refusal.
A dereference of a pointer to `T` is a value of `T` there too (6.8.0, an agent default (a19)): `rdb(*p)` with `p: *T`
forwards `T` as `rdb(y)` with `var y: T = *p;` does — so do `rdb((*p))`, `rdb(*(p))`, `rdb(**pp)` with `pp: **T`,
`rdb(*b.v)`, `rdb(*(b.v))` and `rdb(*pb.v)` for a carrier's `v: *T` field, `k.pick(*p)`, `gx(*p)` and `gx(mk1(*p))`
into a stub carrier, and `gx(*pb)` with `pb: *Box<T>` (the carrier's value) — and `var r = idt(*p);` types `r` by
`T`: such a forwarder is a stub, so `gg(&h)` with an `H` runs and `gg(&v)` with an `i64` is refused naming `gg`, its
note at the forward. Through 6.7.24 each was refused at the definition, called or not (*generic 'rdb' has no i64 (or
other scalar) instance*). `*h` of an `h: T`, `*pp` of a `pp: **T` (a `*T`: it forwards `T` into a pointer parameter
only, *Through a pointer parameter*), `*b.v` of a `v: T` field and `*h + 0` are no value of `T` and keep that refusal.
`offsetof(T, f)` with `T` the generic's type parameter names a field of T, so it makes the base a stub too
(6.7.21): `g<i64>()` is refused, its note *'g' takes `offsetof` of its type parameter 'T', which names a field of
it*, and `g<Bone>()` reads Bone's offset. So does a path that steps through a field typed by `T` inside a generic
struct's arguments — `offsetof(Box<T>, v.z)` with `Box` declaring `v: T`, `offsetof(Pair<i64, T>, b.z)`, and through
nested generics at any depth (`offsetof(Box<Box<T>>, v.v.z)`, `offsetof(Out<T>, w.v.z)` with `w: In<T>`): the note
is *'g' takes `offsetof` through a field typed by its type parameter 'T', which names a field of it*, pointing at
the `T` in the list. A path that never steps past such a field keeps its i64 instance — `offsetof(Box<T>, n)` is 8
there, and `offsetof(Pair<T, Q4>, b.z)`, which steps through Q4, is 16.
The carrier rule looks one field deep: a field typed `Box<T>` inside another carrier
(`o.inner.v.y` with `o: Out<T>`) is not followed — bind the value to a `T`-typed
local first (`var t: T = o.inner.v; return t.y;`), which makes the base the stub.
Only the name a chain starts with is read: a field of a field — `g.v.v = v` with `g: G1<Box<T>>`,
`q.a.k` beside a parameter `a: T` — is no use of the parameter its field shares a spelling with
(6.7.16; through 6.7.15 it was, so `mkn<i32>(33)` was refused *generic 'mkn' has no i64 (or other
scalar) instance*).
A generic method's scalar call is refused the same way, naming the method as the call
spells it: `p.pick(9)` and `p.pick(h)` (an `f64`) are refused *generic 'P.pick' has no
i64 ... instance*, as `P_pick(p, 9)` is naming `P_pick` (6.7.11; before it they compiled
and returned 0; through 6.7.14 the method spelling was named `P_pick` too, and so was a
bound's refusal of `p.bm(3)`, now *generic 'P.bm'*), and a generic that forwards a `T`-typed
name into such a method — `fn o<T>(p: P, t: T) { return p.pick(t); }`, or a
generic method's `self.pick(w)` — is a stub too: `o(p, 5)` is refused, `o(p, q)`
calls `o$Q`. The receiver may be a name, a field chain (`h.p.pick(t)`, `x.hp.p.pick(t)`
through a `*H` field) or a call's result (`mk().pick(t)`, `mkh().p.pick(t)`, a method
call's `h.gp().pick(t)`, a generic's plain `: P` return). A local typed by a generic call is
typed as the parser binds the call: `var r = gd2(&GPP); return r.pick(t);` with
`fn gd2<T>(pp: **T): T` and `GPP: *P`, and `var r = gd(gpi(&GP0));` with `fn gpi<T>(x: *T): *T`,
forward `t` into `P.pick` as `gd2<P>(&GPP)` does — every `**T` source (a `**P` local,
parameter, global or field, `&pl`, a `: **P` call, a generic `: **U` one, wrapped, `+ 0`, a
`***T`), a generic `: *U` call at any depth, and a `pp: **Box<T>` carrier (6.7.16; through
6.7.15 such a forwarder was refused naming `P.pick`, its i64 base reaching the stub method).
A `T` forwarded inside a struct carrier counts the same: a struct carrier's name (`gx(b)`
with `b: Box<T>`; 6.7.16: a `pp: **Box<T>` parameter or local into a stub's `**Box<U>`) or a generic call carrying `T` (`gx(mk1(x))`, `gx(mk1<T>(x))`, nested
`gx(wrap(b))`) passed to a stub `fn gx<T>(b: Box<T>)` — or to a stub generic method — makes the
forwarder a stub: `outer(p)` and `outer<Pt>(p)` call `outer$Pt`, `outer(5)` is refused naming
`outer` (6.7.14; through 6.7.13 the forwarder's definition was refused, called or not,
naming `gx`). So does the forwarder's `T`-typed value itself, whole in the carrier position
(`fn outer<T>(x: T) { return gx(x); }`, or a `p: *T` / `var y: T` name): `outer(b)` with
`b: Box<Pt>` calls outer's `Box<Pt>` instance, whose `gx(x)` binds gx's `T` to `Pt`, and `outer(5)` is refused
naming `outer` (6.7.15; through 6.7.14 the definition was refused naming `gx`).
Two more lines need `T` to be a struct (6.7.16, the user's D1 of 2026-10-19): `return &n;` with `n` typed by `T` in a fn
returning a struct (`&n` is that struct only when `T` is it), and a struct result over 8 bytes stored in a name typed
by `T` (`var y: T = mk();`, `y = mk();`, `p = mk();` into a `*T`, and — 6.7.16, D99 — `*p = mk();` through one) — at `T = i64` they returned a dead slot's address and
kept the struct's first word. A generic callee's result is the one its call makes at its binding (6.7.16): `var y: T =
mkg1(q);` with `q` a 16-byte `Q` stores a `G1<Q>`, as do `b.mkg(q)` and `b + q` (a generic operator fn binds as its
call does, D85 (a)), and a `: U` method or operator fn returning `q` stores the `Q` — each needs a struct, where they
were read as the base's `G1` (8 bytes) or as no struct. The refusal's note names the line that needs a struct (for a forwarder, the forward and
then that line): *note: <source>:4:42: 'h' returns \`&n\` as a struct, and n is typed by its type parameter*.
An untyped local holding a value of `T` takes `T`'s type in each instance (6.7.16, the user's D102 of 2026-10-20):
`fn g<T>(x: T): i64 { var y = x; return y.b; }` returns `q.b` from `g(q)`, as `var y: T = x;` does, and at a scalar `T`
its `y.b` makes the generic a stub as `x.b` does — so do `y.m()`, a field store, `y = mk();` (a struct result over 8
bytes stored in it), a forward of `y` into a stub and a closure reading `y.b` — while a bounded `T`'s `y.show()` calls
the bound's impl, a scalar's included. The value is the whole initializer: `x` itself, wrapped (`(x)`), another such
untyped local, a struct carrier `b: Box<T>` by value (the local is then a carrier, as `var c: Box<T>` is), or a generic
call whose `: U` / `: G<..U..>` return binds `U` to such a value (`id(x)`, `id<T>(x)`, `idp(&x)`, `mkbox(x)`) — through
a chain of such locals of any length and calls nested to any depth, as the instance types them. A `*T`
value (`var y = p;`), `*p`, `x.f` and `x + 1` leave the local untyped, as the instance does, and so does a name a
closure's own parameter (`|x| { var y = x; .. }`), a `for x in` loop or a destructure's name in an inner block (`{ var q, x = f(); .. }`)
rebinds, where it rebinds it: there `y.b` is refused at the definition. Through 6.7.15 each such
use was refused at the definition, called or not: *no struct type in scope for 'y'* (`y = mk();` with 6.7.15's D33
words).
The rebound name itself is the rebinding's own untyped word too (6.7.17, the user's D1 of 2026-10-22): in
`fn g<T: Show>(x: T)`, the `x` of a closure's `|x| { return x.show(); }`, of `for x in 0..2 { .. x.show() .. }` and of
`{ var q, x = two(); x.show(); }` is no `T` value, so each `x.show()` / `x.b` there — a field store, `x = mk();`,
`return &x;`, `x[0] = mk();`, a forward of `x` into a stub, a carrier's `|b| b.v.b` and `b.v.show()` alike — is what
a plain fn makes of it, at the definition (*no struct type in scope for 'x'; a method call needs its struct
declaration* for `x.show()`, *a '.field' access* for `x.b`), as `fn h(x: Pt)` refuses the same body. Through 6.7.16 they were read as `g`'s own `x: T`: a bounded `x.show()` called
the bound's impl on the closure's word (SIGSEGV at `T = Pt`; `g(7)` ran it through `impl Show for i64`), and `x.b` made
the generic a stub, compiled when never called. The rebinding reaches where the parser binds it: a range's end bound
reads the loop variable (`for x in 0..x.b`), its start bound and a collection the enclosing `x` (`for x in x.a..5`), and
a destructure's right-hand side the enclosing `x` (`{ var q, x = pr(x.b); .. }`; in `g`'s own scope the second `x` is a
*duplicate variable*, 6.8.2). `g`'s own `x` read after the closure, the
loop or the destructure's block closes — or captured by a closure that does not rebind it — is unchanged. A generic
whose `i64` base is not parsed — a bounded one with no `impl` of its bound for `i64`, or a stub — refuses its first
such use at the definition all the same, never called included, with the same words at the same place (its other
lines are judged in each instance), once for its statement. Written after parentheses it is the same use — `|x| (x).b`,
`((x)).b`, `(x).show()`, `(x).b;` — and `(*x).b` is refused in the parenthesised value's words, as an instance refuses
it (6.8.0; through 6.7.24 a never-called stub compiled them, and `|x| { x.b; .. }` there said a second *expected '='*
beside the refusal). A base no call ever instantiates — like a trait default no impl inherits, or every
impl overrides — is still read once for its syntax (6.7.17; every fn body is parsed, called or not): a syntax error in
it is refused at its token in a plain fn's words (`return 1 +;` is *unexpected ';'*), so is a statement its shape
alone refuses — `(s).a = 1;`, `(n) = 7;`, `(pn)[0] = 1;`, `(s).a;`, `break;` / `continue;` outside a loop or out of a
defer body, a destructure with no call (`var a, b = 5;`), a typed or defaulted closure parameter (`|a: i64|`,
`|a = 1|`), an if expression with no else or with a branch that is not one expression (6.8.4), `a[i][j]`, `a[i].x`,
`&a[i]`, `(e)[i]`, a float index (`a[1.5]`), `&s.f`,
and a subscript of a local the body declares (or a closure's parameter) that is no typed array, `*T` or slice — each
refused under `--syntax-only` too (6.8.0; through 6.7.24 they compiled there; a parameter's subscript is judged in each
instance, its type being `T`'s) — and so is a name undefined in
every instance, one that does not depend on `T` (`return zz;` is *undefined variable 'zz'*, as in a plain fn nothing
calls; not under `--syntax-only`, where a name is a sibling file's — the agent default D110, 2026-10-22). A global
declared after the first top-level statement, below the generic, is in scope there, as it is in an instance a call
below that declaration mints (a plain fn above it refuses the name). Through 6.7.16 such a body compiled unread, and through 6.8.0 nothing else in it
was judged.

**A body no call instantiates is judged as a plain fn's is, for what is wrong whatever `T` is** (6.8.1, the user's D4,
2026-12-22): a type error (`var l: P3 = GL; l += GL;` is *compound assignment to struct 'l' is refused*), a call's argument
count, an unknown field of a struct the body names, a `bool` given a number, a mismatched `return` — in a plain fn's words,
at a plain fn's place, once. Beside a value of `T` the rest of the statement is still judged: `x.show(two(1))`, `if (x.a >
two(1))`, `var y: T = two(1);`, `P3 { x.a, 1 }`, `n = if (n) { x.a } else { GL };`, `x.o[GL]` and `x.a = [1, 2];` each
report. A struct that carries `T` is judged as a struct: with `b: Box<T>`, `b.nope`, a wrong value for a field declared
without `T`, `if (b)`, `b = GL;` and `var i: i64 = b;` are refused, `b.v` is `T`'s. What an instance could satisfy is not
refused — any use of a `T` value itself (`x.a`, `x.m(..)`, `x + 1`, `*p` of a `p: *T`), passing one anywhere, a bound on
it: each instance judges those.

Four things of such a body wait for an instance though they may be wrong at every `T`. The value of a generic's call whose
type argument is read from a `T` value that is no plain name (`var c: P2 = mkb(x.a, 1);`: which `Box` it is, is not known;
its arguments are counted). An `if` value both of whose branches follow `T`. A rule about the value of a `const` that
follows `T` (`const Q = "a" + sizeof(T);`; the names in it are judged). And after a token the parse cannot take, the rest
of that statement: one of the errors a plain fn's would add may be missing.
The same goes for a generic method, and for a trait default no impl inherits (there `self` is what is not known). Such a
body needs its includes like any other: a closure with captures in it wants `lib/alloc.cyr`.

```
struct P3 { x; y; z; }
var GL: P3 = P3 { 7, 8, 9 };
fn two(a: i64, b: i64): i64 { return a + b; }
fn g<T>(x: T): i64 {
    x.show(two(1));
    var l: P3 = GL;
    l.nope = x.a;
    return x.b;              # nothing said: an instance may have it
}
# error: 'two' expects 2 arguments, got 1
# error: unknown field 'nope' on struct 'P3'
```

```
struct Pt { x; y; }
fn sum<T>(p: T): i64 { return p.x + p.y; }
fn run(): i64 {
    var p: Pt; p.x = 40; p.y = 2;
    return sum(p);               # 42 — T inferred as Pt
    # sum(5) / sum<i64>(5) / &sum — error: 'sum' has no i64 (or other scalar) instance
}
```

A signature may name a generic struct instance: `fn mk<T>(x: T): Box<T>` returns
`Box<Pt>` from its `Pt` instance, and a plain `fn f(r: Box<Pt>): Box<Pt>` takes and
returns the instance — `return mk(p);` and `return mk<Pt>(p);` included, in the
register-pair (9-16 byte) and retptr classes alike (6.6.10; before that such a
type was sized as the base `Box`, where `v: T` is an i64 — `r.v.x` failed to
parse). As for a `var`, an all-`i64` argument list names the base struct itself.
A generic's base — its i64 instance — reads its signature's list with `T` bound to i64, as its
body reads the same annotation: `fn mkn<T>(v: T): G1<Box<T>>` returns a `G1<Box<i64>>` from its base
(`mkn(33).v.v`) and a `G1<Box<Pt>>` from its `Pt` instance, a bare `: G1<T>` is still the base `G1`,
and a generic's `b: Box<Pt>`, `b: *Box<Pt>`, `g: G1<Box<T>>` or `: Box<i32>` names the instance in every
instance, its base included (6.7.16; through 6.7.15 the base read every such list as the base struct,
so `var g: G1<Box<T>>; .. return g;` was refused at the definition, *a fn returning the struct `G1`
takes a value of that struct .. got `g` (a `G1$Box`)*, and `b.v.y` did not parse).
A pointer to one is a return type too: `fn mkp<T>(x: T): *Box<T>` returns a `*Box<Pt>` from
its `Pt` instance (`mkp<Pt>(p).n`, `var q: *Box<Pt> = mkp(p);`, and a `*Box<T>` carrier
infers from the call: `gp(mkp(p))`) and a `*Box` from its base (6.7.14; through 6.7.13
the definition was refused, *unknown type 'T' as a type argument*, twice).
A signature's type arguments are read at the definition as a `var`'s are, whether or not the fn is
called: `fn gm(m: Mp<K, V>, b)` with `K` / `V` neither types nor the fn's own type parameters is
*unknown type 'K' as a type argument*, and so are `m: *Mp<K, V>`, `: Mp<K, V>` and `m: Box<Zork>`
(6.7.14; each compiled as the base struct, and `m: Box<Zork>` took a `Box<i64>`). So, since 6.7.15, are a
multi-value return element `fn mv(): (Box<Zork>, i64)`, a trait member's `fn a(self, b: Box<nosuch>): i64;` and a
fn-pointer parameter's `cb: *fn(Box<Zork>): i64` — each refused once, used or not (the user's D7 (a), 2026-10-18;
through 6.7.14 they compiled as the base `Box`). A generic's own `fn gm<K, V>(m: Mp<K, V>)`, a trait member's own
`fn g<U>(self, b: Box<U>): U;` and a struct declared below the fn are type arguments as before.
A `: T` return in an instance whose `T` is a struct returns that struct by value,
as a `: Pt` fn does (`fn id<T>(x: T): T` — `var q: Pt = id(p)`; 6.6.10, it used to
return the struct's address); `Str` keeps its heap-handle return.
A multi-value return's element typed by a type parameter is the instance's binding the same way:
`fn mm2<V>(x: V): (V, i64)` returns `(f64, i64)` at `V = f64`, so `var a, b = mm2<f64>(h);` binds `a` as an
`f64` — in every spelling: the inferred `mm2(h)`, a method's `p.mm<f64>(h)` / inferred `p.mm(h)`, a tuple capture
`var t: (f64, i64) = mm2<f64>(h);`, a multi-value assignment (6.7.16; through 6.7.15 every instance's `V` element
was an `i64` word: `a * 2.0` was integer arithmetic on the double's bits, and the `(f64, i64)` capture was refused).
The checks read the instance's values too: `var t: (i64, i64) = mm2<f64>(h);` is refused (it returns `(f64, i64)`),
as for a fn written `(f64, i64)`. A narrower integer (`V = i32`) stays an `i64` slot, as `(i32, i64)` does. An element
may be a pointer to a struct of `V`'s, `fn at<V>(p: *Box<V>): (*Box<V>, i64)`, an `i64` slot as every pointer element is
(6.8.1; it was refused *unknown type 'V' as a type argument*, where `: *Box<V>` alone compiled).

### Generic structs

A struct may be parameterized too:

```
struct Pair<T> { a: T; b: T; }
struct Box<T>  { value: T; }
fn run(): i64 {
    var p: Pair<i32>;            # instance with i32 fields
    p.a = 40; p.b = 2;
    return p.a + p.b;            # 42
}
```

A union takes no type parameters: `union U<T> { a; }` is refused at its `<` — *a union takes no type parameters* —
once, and a use's list (`var u: U<i64>`) says nothing more (6.7.17, the user's D5; it was pass 2's parse error *expected
'{', got '<'*).

The type argument may itself be a struct (`Box<Point>`) — the instance's field
is laid out at the concrete type's size, so a following field lands at the right
offset. Each distinct `Struct<type-args>` mints one deduped instance.

A **literal** of a generic struct names its type arguments the same way — `Box<Point> { p, 5 }`,
`Box<Point> { 1, 2, 5 }`, `Pair<i32> { 40, 2 }` — in a fn, in the leading declaration block and
after the first top-level statement (6.6.12; before it every one was
`undefined variable 'Box'`). It is the same instance an annotation names, so
`var b: Box<Point> = Box<i64> { 1, 2 };` is a compile error, and `Box { .. }` with no
arguments is the base (all-i64) struct. So is `Box<i64>` written out, as an annotation and as a
type argument alike: `gx<Box<i64>>(bx)` with `bx: Box<i64>` calls the instance `gx(bx)` calls
(6.7.15; the type argument minted a second `Box$i64`, and the call was refused as a different
struct type).

A **global** takes the instance too, wherever it is declared: `var G: W1<Pt> =
alloc(16);` ahead of the first top-level statement reads and writes `G.v.x` and passes
`G` where a `W1<Pt>` is expected (6.6.11; before it a global declared in that leading
block was typed as the base `W1`, where `v: T` is an i64 — `G.v.x` failed to parse and
`w1s(G)` read the wrong storage). A global declared after a statement already did.

**A field may name a generic struct instance (6.7.1)** — `struct H { a: i64; b: Box<i32>; c: i64; }`,
`p: Box<Pt>`, `q: Pair<i32, Pt>`, `nb: Box<Box<i32>>`, in a struct or a union — laid out at the
instance's size (packed: `Box<i32>` is 4 + 8 = 12 B, so `H` is 28). Inside a generic struct, `w: Box<T>`
follows the instance (`W<Pt>`'s field is a `Box<Pt>`) and is the base `Box` in the base `W`. A field
naming the struct being defined — `b: W<i32>` in `W<T>`, or `b: Box<A>` in `A` — is refused: the struct
would contain itself (hold it by pointer, `b: *A`). Before 6.7.1 such a field was `expected identifier,
got '<'`. `#derive` reads nested type arguments too (`xs: Vec<Box<i64>>`, `ps: Vec<Pair<i64, i64>>`;
before 6.7.1 they stopped its field walk, and every field after one had no derived code). ⚠ A
`#derive`d struct cannot hold a generic instance INLINE: the derive computes its layout before
types exist and refuses it at its layout check, as it refuses any inline struct that is not itself
derived.

**Type arguments nest (6.6.17)** wherever a type is written — `var x: Vec<Box<i64>>`,
`var b: Box<Vec<i64>>`, `var z: Box<Box<i32>>`, a parameter, a global, a `Vec<Box<i64>>`
field, `idv<Vec<i64>>(x)`, and a multi-value return element `(Box<i64>, i64)` — with the
lexer's `>>` closing two lists. `sizeof(T<..>)` is the size of the instance the same
annotation declares — what `var b: Box<i32>` occupies (4 for the `Box` above, 16 for
`Pair<i64>`); `sizeof(Vec<i64>)` is a handle's 8. Before 6.6.17 `Vec<Box<i64>>` ran to the end of the file
(`expected '=', got end of file`), `Box<Vec<i64>>` and a `Vec<Box<..>>` field were refused,
and `sizeof(Box<i64>)` and `(Box<i64>, i64)` were `expected ')', got '<'`.

**Status & limits.** Generic functions and structs are supported over
i64, `f64` (inferred from a whole f64 argument since 6.7.9), narrow scalars
(`i32`/`i16`/`i8`), and struct type arguments, inferred or explicit, with any body (a small straight-line body is inlined at its call sites;
anything else is an ordinary call). An inlined body's `return` is its own: inside a fn that returns a
struct by value it is never judged by that fn's struct (6.7.14; through 6.7.13 `fn gpg<T>(): *T { return
GPA; }` called in a fn returning a 9-16 or 24 byte struct was refused, naming the enclosing fn's struct;
an `#inline` fn the same). A generic takes at most two type parameters: a third (`fn g3<A, B, C>`,
`struct Three<A, B, C>`, bounded or not) is refused at the declaration, once, by name — *a third
type parameter 'C': a generic takes at most two type parameters* — and its uses say nothing more
(6.7.16, the user's D8; through 6.7.15 it was accepted and bound nothing: `g3(1, 2, s)` read
`sizeof(C)` as 8 for a 24-byte struct). So is a trait member's own third, `trait T { fn g<A, B, C>(self, c: C):
i64; }`, at the member — with or without a default body, whatever its impls declare (6.7.16, the user's D92; a
bodiless member's compiled, and so did an impl declaring `<A, B>` for it). Each entry of a
type-parameter list is a name (with its bound): one that is not — `struct P<5>`, `struct R<T, 5>`, `enum E<5>`,
`fn f<5>()`, a trait member's `fn g<5>(self)`, `<T<i64>>`, an empty entry `<,T>` / `<T,,U>` / `<T,>` — is refused at
that token, once per list, under `--syntax-only` too: *a type parameter is a name, got number 5* (6.7.17, the user's
D3; through 6.7.16 the token was stepped unread). A list closed by a `>>` that closes more than it is the header's
error at that closer — `fn f<T>>(x)` *expected '(', got '>>'*, `struct B<T>> {` / `enum E<T>> {` *expected '{', got
'>>'* (6.7.17; the extra level was dropped). A
struct type argument works in either slot of a two-parameter generic — explicit
(`g<Pt, i64>`, `g<i64, Pt>`) or inferred (`g(p, 2)`, `g(5, p)`, `g(p, q)` with two
structs) — on every call path, struct receives and assignments included (6.7.1;
from 6.6.10 to 6.7.0 it was a compile error, and before 6.6.10 the inferred form
ran the i64 base). Enum generic params (`<T, E>`) remain syntactically accepted
but type-erased.

### Trait bounds (6.7.1)

A type parameter may be **bounded** by one or more traits ([Traits and impl blocks](#traits-and-impl-blocks-670)):

```
trait Show { fn show(self): i64; fn twice(self): i64 { return self.show() * 2; } }
trait Eq   { fn eq(self, o: Pt): i64; }
impl Show for Pt  { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Show for i64 { fn show(self): i64 { return self + 1000; } }

fn describe<T: Show>(v: T): i64 { return v.show(); }
fn same<T: Show + Eq>(a: T, b: T): i64 { if (a.eq(b) == 1) { return a.show(); } return 0; }
struct Shown<T: Show> { v: T; n; }

describe(p);        # Pt's show
describe(5);        # the i64 base: impl Show for i64
describe<i32>(7);   # needs impl Show for i32
```

- **A bound is a contract.** On a bounded `T`-typed parameter or local (`v: T`, `p: *T`,
  `var q: T`), `v.m()` must be a method of one of the bound's traits — a method no bound declares,
  or one two bounds both declare, is a compile error at the generic's **definition**, whether or not
  it is ever called — each one reported, every generic's and every call's of a body (6.7.16; through 6.7.15 the
  first of a compile hid the rest) — and that is its one error: on a by-value receiver the refused call is no struct
  use, so a scalar call (`g(5)`) adds no *generic 'g' has no i64 (or other scalar) instance* (6.7.20; through 6.7.19
  it did, its note calling the method "a field"; a `*T` receiver's call is a struct use under any bound and keeps
  it). The call is that trait's method for `T`'s impl: when `T` has two traits giving it
  an `m` (`Pt_Size_size`, `Pt_Other_size`), `<T: Size>` calls `Size`'s. The explicit spelling (6.7.14) is the same
  call: `v.other<i64>(1)` is refused as `v.other(1)` is, and a bound's own generic member called with its list —
  `v.show<i32>(1)` with `trait Show { fn show<V>(self, k: V): i64; }` — calls `T`'s impl's `show` at `V = i32`, a
  scalar `T` too (6.7.16, the user's D4; through 6.7.15 the explicit spelling escaped the contract and called the
  instance's own method, and a scalar `T` refused it). A list is read so when every name in it is a type; `v.y < a,
  b > (c)` stays two comparisons. Fields are not part of a
  trait — `v.x` on a bounded `T` resolves per instance, as on an unbounded one. An **unbounded** `T`
  keeps per-instance resolution: `fn f<T>(v: T) { return v.show(); }` compiles and works for any `T`
  that has a `show`.
- **A struct carrier's `T` field calls the bound too**: with `b: Box<T>` (or `*Box<T>`, or a
  `var c: Box<T>`) whose `Box` declares `v: T`, `b.v.show()` under `T: Show` is the bound's call — not
  a struct use of `T` — so `gs(bi)` with `bi: Box<i64>` calls `impl Show for i64`'s method with the
  field's value, as `t.show()` on a `t: T` does, and `gs(b)` with a `Box<Pt>` calls Pt's (6.7.14;
  before it the base was the struct stub, and `gs(bi)` was refused "uses its type parameter as a
  struct"). The contract holds there as on a `T`-typed name: `b.v.other()` (or `b.v.other<i64>(1)`, 6.7.16) with a
  method no trait of the bound declares, or one two bounds both declare, is a compile error at the generic's definition,
  called or not (6.7.15, the user's D5; through 6.7.14 it compiled and called the instance's own
  method). A `*T` field (`p: *T`), and a field whose type parameter has no bound, keep resolving per
  instance.
- **`T: A + B`** requires every impl. A bound names a declared trait (an undeclared one is refused,
  *unknown trait 'Shw' in the bound on type parameter 'T'*, and that is its one error: a method call on that
  parameter no resolved trait of its bound declares is read as the unknown trait's, so it is neither *method 'show'
  is not in the bound* nor a struct use that makes the generic's scalar call, `&g` and `g<i64>(..)` *generic 'g' has
  no i64 (or other scalar) instance* — 6.7.20; through 6.7.19 both were added. An error of its own still prints: a
  `.field` of that parameter beside it is the stub's, a `*T` receiver's call is a struct use under any bound, and a
  grammar error in the calling statement is reported), takes no type arguments, and goes on a generic's one or two
  type parameters (a third is refused itself, 6.7.16); up to 8 per parameter.
- **Every instantiation is checked**, and is refused when its type has no impl — naming the trait
  and the `impl` it needs: an inferred or explicit type argument, the **i64 base** an i64 call
  reaches (`describe(5)` needs `impl Show for i64`; without one, `describe`'s base is not emitted and
  every path to it — a call, a tail call, `&describe`, a generic method's `p.bm(7)` (6.7.11: it
  returned 0) — is refused), and a generic struct's instance,
  its i64 base included (a bare `Shown`, a written `Shown<i64>`) — a `Vec<..>` element too, though no instance is
  minted for it: `var w: Vec<Box<Pt>> = 0;` (a local, a field, a parameter, a global, nested) is refused as `var b:
  Box<Pt>;` is when `Pt` has no impl (6.7.15, the user's D10; through 6.7.14 only the element's names were checked),
  and an element whose argument is itself an instance — `Vec<Box<Box<R>>>`, `Vec<SB<UB<R>>>` — as `var b: Box<Box<R>>;`
  is, its note naming `impl Show for Box<R>` (the instance as written, 6.7.17): no impl can name an instance, so a bound on one never holds (6.7.16, the
  user's D10; through 6.7.15 that element compiled).
  An instance is judged at its own type
  alone: `describe(h)` with `h: f64` needs `impl Show for f64` and nothing for `i64`, and a refused
  instance's one note names the type the call binds (6.7.11).
- **Any type satisfies a bound through its impl**, a scalar too: `impl Show for i64` defines
  `i64_show`, a bounded call on an i64 `T` calls it with the value, and a trait default instantiated
  for a scalar calls `self.show()` (6.7.1; before it, `self.m()` in a scalar impl was "no struct type
  in scope for 'self'").
- **A generic that instantiates a bounded struct with its own `T`** (`fn mk<T>(x: T): Shown<T>`, or
  `struct W<T> { s: Shown<T>; }`) is fine for every `T` that satisfies the struct's bound; its i64
  base is refused where it is used (`mk(5)`, a bare `W`) when i64 does not — not at its definition.
- **A generic that forwards its `T` to one whose i64 base is refused** — `fn o<T>(x: T) { return
  describe(x); }` with no `impl Show for i64`, through any number of forwards (`describe<T>(x)`, a
  generic method, a struct carrier) — has no i64 instance either, and only that: `o(h)` with
  `h: f64` calls `o`'s f64 instance, and `o(5)` / `&o` are refused *generic 'o' has no i64 instance:
  it forwards its type parameter to 'describe'* with a note naming the impl the chain's end needs
  (6.7.14; through 6.7.13 such a forwarder was a struct stub, refused at every scalar call, `f64`
  included, "uses its type parameter as a struct"; 6.7.14 judged a chain only 64 forwards deep, so a
  65th forwarder's base was refused at its definition — 6.7.15 judges each generic once, at any depth). A
  generic method, as the forward target or in the note, is named as the source spells it, `P.bk` (6.7.16; it
  printed the fn table's `P_bk`). The call that instantiates such a chain at another type parses each link's instance
  inside the call that reaches it, so the chain is bounded by the compiler's stack, not by the parser's 256 nesting
  levels (an instance's body counts its own): about 2,300 links compile with the x86_64 compiler (1,900 with the
  Windows one, 2,900 with the aarch64 and riscv64 ones; about 300 at 6.7.16), and a longer chain is refused
  *nesting too deep (N generic instances, each parsed inside the call that reaches it, used over 6 MB of the
  compiler's stack)*, a chain without a bound alike. Until 6.7.16 it was about 120 links (*over 256 levels*), and on
  x86 about 190 (*function exceeds 1023 jump targets*, which also refused one fn calling ~210 distinct generics: an
  instance's jump targets now stay its own).

Before 6.7.1 `<T: Show>` minted a SECOND type parameter named `Show`, so `describe(p)` with a struct
was refused as "a struct beside a second type argument", and no bound was checked. Dispatch is
static throughout: a bounded call is a direct call to the impl's method, as `p.show()` is.

## Async / Await

`async fn` and `await` are sugar over the cooperative epoll runtime
(`lib/async.cyr`). Calling an `async fn` builds a **Future** — a deferred
computation — rather than running the body immediately; `await` forces the
Future to its value.

```
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"

async fn add(a, b): i64 { return a + b; }

fn main(): i64 {
    alloc_init();
    var f = add(40, 2);        # builds a Future — the body has NOT run yet
    return await f;            # forces it → 40 + 2 = 42
}
```

`await` can also be applied directly to a call (`await add(40, 2)`), and Futures
can be scheduled on a runtime and forced cooperatively:

```
var rt = async_new();
async_spawn_future(rt, fetch(url));   # schedule a Future as a task
async_run(rt);                        # drives spawned Futures to completion
```

`async_new()` is 0 when no runtime can be made: no memory, or no fd left for its
epoll set (6.8.3). Test it before you schedule anything on it.

**Lowering.** An `async fn f(args)` compiles to a constructor that allocates a
heap Future and returns its pointer; the body is emitted as a hidden `f$impl`.
The Future reuses the same heap construction as a closure env. Requires
`include "lib/alloc.cyr"` (the Future is heap-allocated), `lib/fnptr.cyr` and
`lib/async.cyr` (for `future_force`); `alloc_init()` must run before the first
`async`-fn call. Where there is no memory for the Future the program stops with a
message and exit code 70 (6.8.5, as for a closure's environment, see *Closures*). The constructor and `lib/async.cyr` ship in lockstep: a program
built by one release needs that release's `lib/async.cyr`. No call names `f$impl`,
so `#inline` on an `async fn` cannot take effect: it is warned
`#inline ignored: async fn 'f' runs through its Future` (6.7.14; it was silent). A diagnostic about
the definition names it `f` as written — a duplicate's warning and errors (`duplicate fn 'f'`),
`#regalloc`'s skip (6.7.19; each said `'f$impl'`).

**Force-once.** An `async fn` whose body has no `await` builds a plain Future
`[ &f$impl, argc|256, args…, done, value ]`. `await fut` lowers to
`future_force(fut)`: the first force calls the impl with the bundled args (via
`fncallN`) and keeps the value; every later force returns that value and runs
nothing (6.6.10 — before, every `await` of the same Future re-ran the body). A
Future you build by hand, `[ fp, argc, args… ]` with no marker, is re-run on each
force.

**A float.** An `async fn` declared `: f64` or `: f32` gives a Future too, and `await` of it is a float:
`var d: f64 = await half(9);`, `1.0 + await half(9)`. A Future that is kept in an untyped `var` keeps that
type for its `await` (`var fu = half(9);` then `await fu + 1.0` adds floats); kept in an `i64`, a field or
a `vec`, its `await` is an untyped word, so bind it: `var d: f64 = await fu;`. Do not keep the Future of an
`f32` in a variable declared `: f64`, nor the reverse: the store converts it as it would the float, the address
is lost, and `await` crashes or gives 0.0; an untyped `var` or an `i64` keeps it. ⚠ Through 6.8.6 the call
itself was wrong on x86_64 (Linux, Windows and Intel macOS): `await` gave 0.0, and a kept Future crashed.

**Enabling it.** `async`/`await` are opt-in: set `CYRIUS_ASYNC=1` in the
compiler's environment (`CYRIUS_ASYNC=1 cyrius build …` passes it on). There is
no command-line flag. A default build rejects them with a clear error, so
default codegen, which has no async, stays byte-identical.

**Arity.** A plain `async fn` takes 0–8 parameters. One with 9 or more is refused
at its declaration, naming the fn (6.6.10; it used to compile and exit 70 at its
first force). A coroutine (below) takes any number.

**Coroutines.** An `async fn` that `await`s in its own body is a **coroutine**
(v6.5.69) — on x86_64 (Linux, macOS, Windows and agnos), and since 6.8.4 on aarch64
(Linux and macOS) and riscv64 with the same answers. The cx backend refuses it at
compile time by name ("`async fn` mid-body suspend is not supported here"), as aarch64
and riscv64 did through 6.8.3. It is a stackless
state machine: its locals live in a heap frame, each force resumes it at the
`await` where it last stopped and runs to the next `await` (answering 0) or to
its end. Once its body has returned — by `return`, or by falling off its end,
which completes it with 0 and runs its defers (6.6.10; it used to hang) —
forcing it again returns the same value and runs nothing, neither body nor
`defer` (v6.6.8). A `return f(x);` in its body is an ordinary call, never a tail
call.

**What `await e` yields inside a coroutine** (6.6.10; it used to be the suspend
index — `var s = await five();` three times returned 123 for 555). `e` is
evaluated, the coroutine suspends, and at the next force:

- if `e` is a call to an `async fn`, or a bare variable (a Future, as `await`'s
  operand is everywhere else), it is forced and `await` yields its value. While
  it is a coroutine Future that has not finished, the outer coroutine suspends
  again at the same point, so each force of the outer one drives the inner one a
  step until it completes;
- anything else — a call to an ordinary fn, such as the park idiom
  `await async_wait_fd(rt, fd)` — yields that value.

The test is on the operand's **shape**, and parentheses do not change it:
`await (inner(a))` forces like `await inner(a)`. A Future reached any other way
— a field (`await s.fut`), `vec_get` (`await vec_get(futs, i)`), an index — is
"anything else" and yields the Future's pointer; bind it to a variable first
(`var F = vec_get(futs, i); var v = await F;`).

`await` may sit anywhere in an expression: `total = total + await f`,
`add(1000, await g())`, `s += await g()`, `store64(p + 8, await g())`. Whatever
the expression had already evaluated before the `await` — a left operand,
earlier call arguments, an address — is kept in the coroutine frame across the
suspend (6.6.10; it used to be lost, so `b + await five()` gave 5 and the
`store64` form crashed).

**Under the reactor.** `async_spawn_future(rt, co(..))` + `async_run(rt)` (or
`task_join(rt, h)`) drives a coroutine to its value. A coroutine that PARKS
before it suspends (`await async_wait_fd(rt, fd)` / `async_wait_writable`)
sleeps until its fd is ready and resumes where it stopped, interleaved with the
others. `async_wait_fd_ms(rt, fd, ms)` / `async_wait_writable_ms` /
`async_wait_rw_ms` park with a deadline: the task is woken when the fd is ready
or `ms` milliseconds pass, and `async_timed_out(rt)` (1 at the deadline, else 0)
tells it which (6.7.21). The deadline costs no task and no allocation, so an idle
timer is the same park made again with the time left. Every socket park parks on
Windows too (6.7.21; until then the Windows `async_wait_*` returned 0 without
parking). A coroutine whose `await` did not park — an `await` of a Future, or of a
call that does not park — stays runnable and is resumed on the reactor's next
step; while one does, the reactor still polls (without blocking) for the fds,
timers and deadline sentinels other tasks are parked on, so neither side starves.
(Until 6.6.11 every backend finished such a coroutine with the 0 its suspend
returned, and this guide told you to force it yourself with `future_force`.)

**Relaying bytes: `async_relay_once(rt, rfd, wfd, buf, len)`.** One direction of a
relay: it reads ONCE from `rfd` (at most `len`; at most 1 GiB a request, and on
Windows at most 16 MiB — one send) and writes what it read to `wfd`. Every count it
answers is exactly what the source gave up — nothing read is dropped. A short write
resumes at the remainder. A would-block write (`-EAGAIN` on a non-blocking `wfd`,
Windows' `WSAEWOULDBLOCK`) stops the relay as `sendfile(2)` does when the source can be
moved back — a regular file (or a block device), whose position is put back by what was
read and not written: the answer is the bytes `wfd` took, or `-EAGAIN` (Windows
`-WSAEWOULDBLOCK`, -10035) when it took none, the file then where it was. Wait for `wfd`
(`fd_wait_ready(wfd, 1, ms)`, POLLOUT) and relay again. A source that cannot be moved back
— a pipe, a socket, a terminal, a character device — waits instead until `wfd` is
writable (`fd_wait_ready`: poll, or WSAPoll; a cx guest, whose cxvm has no poll on an fd,
sleeps 1 ms between tries) and writes everything it read; on agnos no write would-block —
the blocking write is the wait. It answers the count relayed, 0 at a clean EOF, or a
negative errno: the read's (a non-blocking `rfd` with nothing waiting answers `-EAGAIN`
at once, nothing consumed) or the write side's. After a partial write an error is the
errno ONLY: the bytes read were consumed and an unknown prefix of them reached `wfd`
(`sock_send_all`'s contract). A send timeout ends the relay with its errno on every
target: on a blocking `wfd` the expiry of `SO_SNDTIMEO` (`sock_set_send_timeout`) is
the answer — `-EAGAIN` on Linux and macOS (a blocking fd never would-block, so its
`-EAGAIN` is the timeout's), `-WSAETIMEDOUT` (-10060) on Windows, `-EAGAIN` (-11) on agnos
(6.7.21's a23: agnos's `sys_write` answered -1 there, a dead connection's answer). It is
not cooperative: a source that cannot be moved back, into a full non-blocking `wfd`,
blocks the thread and the runtime with it until the peer reads — bound it with a
blocking socket and a send timeout. (6.7.21's D3 — 6.7.20 waited at every would-block,
so a file relayed into a non-blocking socket whose peer never reads never returned;
through 6.7.19 it wrote once and answered the bytes WRITTEN, so whatever a short or
would-block write left was lost: a 32 MiB file relayed into a full non-blocking socket
answered 2,633,835 with the file read to its end.)

**Narrow locals and parameters.** A coroutine's `i8` .. `i32` / `u8` .. `u32` local or parameter lives
in its heap frame at its width, as it does on the stack (6.7.17, D27): `var y: i16 = 5;` before an `await`
reads 5 after it, a store wraps (`y += 1` of an `i16` 32767 is -32768), and `*(&y)` and a closure's capture
read its value. ⚠ Through 6.7.16 a narrow local in a coroutine was refused ("a sub-word local in an `async fn`
is not supported yet") and a narrow parameter held the caller's whole word. The same message also refused every
read or assignment of a typed-pointer local whose pointee is a word — `*i64` / `*u64` / `*f64` / `*bool` / an
enum's `*E`, and every pointer to a pointer (`**T`, `***T`) — in a coroutine (a `*i8` .. `*u32`, `*f32`, `*u128`
or struct pointer never took that path); since 6.7.17 (D27: the refusal goes) those compile too, and `p += 1` /
`q = q + 2` step by the pointee as they do in any fn.

**A struct, an array, a `u128` or a slice by its bare name.** Where a word is wanted (`100 - s`, `word(a)`, `var n: i64 = w;`)
the name is its first word, as in any fn: the first field, the first element, the low half, the pointer. (In a closure that
captured it the bare name of a struct over 8 bytes, an inline `Str` or a slice is refused there: [Closures](#closures).) A
word assigned by the name (a `*i64` to a struct) goes into that word too, and into that word alone. What a slice takes
writes both words of it (6.8.5), as in any fn: [Slices](#slices).
⚠ Through 6.8.3 a coroutine read and wrote the LAST word there, with no message: `100 - s` with
`var s = K3 { 5, 6, 7 };` gave 93, a slice declared with a pointer kept its pointer word unset, and `s = 0;` cleared the
length alone. A field, an element and `&s` were right.

**Vectors.** A vector verb in a coroutine works on pointers (`f64v_add(d, a, b, n)`, and every other
`f64v_*` / `f32v_*` / `iv_*` / `f64v256_*` / `f32v8_*`) and on the coroutine's own vector locals
(`f64v_add(&r, &a, &b, 2)`), before an `await` and after it, and a vector local can be passed to a fn. ⚠ Through
6.8.3, on x86_64, the pointer form crashed, `r` kept its old value, and everywhere but on Windows the callee was passed
whatever the stack held. Everywhere but on Windows a call's vector result (`var v: f64v2 = f64v2_make(..)`), and a vector
passed to a fn short enough to be compiled in place of its call, are still refused by name: "a vector from a call, or
one passed to a fn compiled in place, in an `async fn` is not supported yet" (through 6.8.3 it read "a SIMD local in an
`async fn`"). Fill the local lane by lane (`store64(&v + 8, x)`), or keep the vector in an
array and pass pointers.

**Other limits.** `async` generic fns are not yet supported, nor is a value-form vector
PARAMETER (`async fn f(v: f64v2)`) — an `async fn` captures each argument as one
8-byte value, so since v6.6.6 that is a compile error naming the parameter; pass
a pointer to the vector instead (before v6.6.6 it compiled and computed with the
wrong vector). Nor is a **struct over 8 bytes passed by value**
(`async fn f(p: P3)`): its body runs when the Future is forced, so the copy a
by-value parameter makes on entry would read the caller's struct LATE. Before
v6.6.16 the body read and wrote the caller's struct itself at force time —
`f(p)` with `p.x == 3`, then `p.x = 10`, then `await` gave 11 and left `p.x` 11.
Since v6.6.16 it is a compile error naming the parameter and the spelling to
use, `p: *P3`; a struct of 8 bytes or less and a `p: *P3` parameter still work.
A **by-value struct RETURN** over 8 bytes is likewise unsupported and, since
v6.6.6, a compile error naming the fn: a Future carries one i64, so a
>16 B return (hidden retptr) came back as garbage and a 9–16 B one (rax:rdx) lost
its high half — both silently, exit 0, before v6.6.6. A struct of 8 bytes or less
IS one i64 and works, as does `Str` (a heap handle); for anything wider, return a
pointer. A **struct of 9 to 16 bytes that a call gives back** (a fn's, a method's or an
operator's result, a `: union` enum's constructor) cannot be kept in a coroutine:
`var p: P2 = mk(k);`, `mk(k).y` and `take(mk(k))` are refused by name on every target that has
coroutines ("a 9 to 16 byte struct from a call in an `async fn` is not supported yet"); have the
fn return a pointer, or fill the struct field by field. One of 8 bytes or less or of more than 16
can be kept. A fn that takes such a struct in its own body and returns something else is called there
as anywhere, with `#inline` too (6.8.7; through 6.8.6 its `#inline` made the call an error). A
**value-form vector RETURN** (`async fn f(): f64v2`) is refused for the same reason and in the same
words — a vector travels in XMM/V, or by pointer on Win64, never in rax — so it too yielded 0 with no diagnostic before v6.6.6. Every
16-byte and 32-byte class is covered, `f64v2`/`f32v4`/`f64v4`/`i32v4` alike;
return a pointer to the vector. A **tuple** parameter (6.7.7: pass its elements as separate
parameters) and a tuple return (`return t;` from an `async fn`) are refused by name, and so is
any `dyn` type in an `async fn` (6.7.8). A **multi-value return** is refused for the same
reason (6.7.11): `async fn g(): (i64, i64)` at its declaration, and `return (a, b);`,
`return (a, b, c);` or `ret2(a, b)` in an `async fn` declared with no return type —
"`` `async fn g` returns 2 values, and a Future carries one i64 - return a pointer to a struct
holding them ``". Before 6.7.11 it compiled, `await g()` gave the first value, and the second
was gone: `rethi()` after the `await` read it only on the force that ran the body, and a
memoised (`await f` again) or reactor-driven force read whatever the last call left there.
`return h(..);` that forwards a multi-value call — `h` declared `: (T1, T2[, T3])`, an
undeclared fn whose every `return` is `(a, b)`, a method or a generic instance, parentheses
around the call transparent — is the same loss and is refused the same way, at the call (6.7.13,
the user's decision of 2026-10-15); `return callptr(fp, ..);` (its callee unknown) is not judged.
A callee written `&f` is known, so `return callptr(&f, ..);` and `return fncallN(&f, ..);` are f's own
call and are refused as it is (6.8.4; through 6.8.3 the Future kept the first value in silence).
A **`: stack` enum's value** is two words as well, its tag and its payload, and is refused in the
same words (6.8.4): `return Ok(x);`, `Err(x)`, `Some(x)` or a program's own variant with a payload,
and `return h(..);` of a fn, a method or a generic instance that returns one, declared `: Result` or
not. Through 6.8.3 the Future kept the tag, so `await` of a `return Err(7);` gave 1 and the 7 was gone
with no message. A variant without a payload (`return None();`) is one word and is returned as before.
Bind both halves and return what the caller needs, through a pointer when that is both:

```
struct Res { tag; val; }
async fn fetch(a, b) {
    var t, v = safe_div(a, b);
    var r: Res = alloc(sizeof(Res));
    r.tag = t;
    r.val = v;
    return r;                        # one word: the record's address
}
```

`var r: Res = await fetch(10, 0);` then reads `r.tag` and `r.val`. A `?` on such a call is refused too, because its
error path returns the call's two values: "`` `?` returns 2 values from `async fn g`, and a Future carries
one i64 - bind both: `var tag, val = f();` ``". Through 6.8.3 `var v = safe_div(10, 0)?;` left the
`async fn` with the tag, 1, which the caller took for the value. A `?` on a boxed value, whose error path
returns the box's address, works there, and so does one in a closure, which is a fn of its own.

## Global Initializers

**A compile's diagnostics print in source order (6.7.17).** The compiler reads a file in several walks — pass 1
registers the declarations, pass 2 compiles the fn bodies, and a deferred initializer (below) is parsed only when the
startup code is emitted, after both (in a `kernel;` build after the program) — but the errors and warnings of those
walks print sorted by the place each one points at, once the last of them ends: `var p = g(1 2);` above `const X;`
reports line 2, then line 3 (through 6.7.16 line 3 came first, pass 1's). A note or hint stays under the line it
belongs to; a line naming no place stays after everything printed before it. A compile that stops early — a cap, an
unmatched `}` — and, on Linux, a compiler fault print what was found first. `CYRIUS_DIAG_UNBUFFERED=1` prints each
diagnostic as it is found instead, in the walks' order (what to set when chasing a compiler fault on macOS or Windows).

Variables can be declared among function definitions:

```
fn get_value() { return global_var; }
var global_var = 42;             # Visible to functions above
var r = get_value();             # r = 42
```

**Deferred initializers — no count cap (6.6.9).** A top-level `var` is baked into
the image when its initializer folds to a **nonzero** integer constant (`var x = 42;`,
`var m = 1 << 4;`, `var n = -1;`), and so is every array initializer
`var b: T[N] = { … };` (6.6.16 — see *Array initializers* above; it was a run of byte
stores at startup). Every other top-level `var` — a call
(`var t = alloc(1024);`), an identifier or other non-constant expression, `= 0`, a
string literal, a top-level destructure
`var a, b = f();` — is a *deferred initializer*: its right-hand side runs once at
startup, in declaration order. (`= 0` is deferred only
because the static path reserves 0 for "no value"; since 6.7.14 it emits no startup code — see
below.) An uninitialized top-level `var x;` is an error — write `var x = 0;`. So is `var c: S;` of a struct or vector
type at top level (only a fn's frame holds one uninitialized): after the first top-level statement it is refused once,
*uninitialized struct locals only allowed inside a function*, and its uses add nothing (6.7.16; through 6.7.15 the
statement after it was skipped and each use of `c` added *undefined variable 'c'*). In the declaration zone it is
*uninitialized variable not allowed*, and its uses are typed as the inline struct it declares (6.7.19; through 6.7.18
each `&c` into a `*S` parameter, declaration or assignment added *a pointer of another depth*: `c` was typed a handle).

**An initializer that names an enum constant is a constant too (6.6.16).** `var x = A;`,
`var x = E.A;`, `var x = A + 1;`, `var x: u8 = A;` — any initializer that folds once enum
constants are known, the enum declared above or below — is baked into the image like
`var x = 42;`. The name resolves exactly as a read of it does: if a later global hides the
enum constant (`enum E { A = 3; } var x = A; var A = 9;`), `x` is 9. So is a struct literal
whose every field is a constant (`var p = Pt { A, 0x66 };`, nested struct fields included, a
float literal in a float field — in an `f32` field its binary32 bits since 6.7.10; through 6.7.9
the image held its binary64 bits, which a `kernel;` build, whose replay runs after the program,
read as 0.0); a field that is a call, a name, a string or a `Str` leaves
the whole literal to the startup store. An initializer that runs earlier — `var y = g();` above
`var x = A;`, `g` reading `x` — sees the value, as it already saw a literal.

**A constant initializer runs nothing at startup (6.7.14).** A scalar whose initializer folds to
an integer — a const or enum name, an expression of them, `= 0` — is its value **from program
start**, exactly as `var x = 42;` is: the startup code that stored it again is gone (on x86_64,
`var X = C;` was `mov eax, 5; movabs rcx, X; mov [rcx], rax`), and the expression is never
evaluated at run time, so `var R = INT_MIN % -1;` (folding to 0) and `var Q = (0 - E_MAX - 1) /
(0 - 1);` (through an enum constant) start as 0 and INT_MIN on every target — through 6.7.13 they
ran the division at startup and trapped on x86_64 and cx (SIGFPE, exit 136; on PE the divide
exception) while aarch64 ran (the user's decision D11 (b), 2026-10-16). One consequence, what a
literal already did: a call in an **earlier** initializer that writes the global (`var r = setg();`
above `var G = C;` or `var G = 0;`, `setg` storing 9) keeps its write — `G` is 9, where the startup
store reset it to `C` / 0. A *redeclared* name follows the same rule however its earlier
declaration is spelled (6.7.15, the user's decision D2 (a), 2026-10-18): a constant redeclaration
— a literal, `= 0`, a const or enum name — is the global's value from program start, and an
earlier constant declaration of it leaves no startup store. So `var a = D; var b = a; var a = C;`
gives `b == C`, `var G = 0; var b = G; var G = C;` gives `b == C`, `var a = E.A; var b = a;
var a = E.B;` gives `b == E.B`, and `var G = D; var r = setg(); var G = C;` ends at 9; an earlier
computed initializer still runs, its result discarded (`var a = f(); var b = a; var a = C;` gives
`b == C`). Through 6.7.14 an earlier `= 0` or const- / enum-named declaration (or a computed one,
before a named constant) kept its startup store, in order — `b` read `D`, 0, `E.A`, `f()`, and
the `setg` rows ended at `C` — while an earlier nonzero literal did not. A `bool` global keeps its
startup store (its value is judged there), and so does an initializer naming another file's
`private` const (refused there).

**So does a struct or tuple literal of constants (6.7.15).** `var p = P { 1, 2 };`, its named form
`P { b: 2, a: 1 }` and a tuple literal `var t = (1, 2);` — every element a constant, as above — were
baked into the image and stored again at startup, element by element (on x86_64 `mov eax, 1; push rax;
movabs rcx, p; pop rax; mov [rcx], rax` per field). The stores are gone, by the same rule: the global
holds the literal from program start, so a call in an earlier initializer that writes it keeps its
write (`var r = setp(); var p = P { 1, 2 };`, `setp` storing 9 into `p.a`, ends with `p.a == 9`;
through 6.7.14 the startup store reset it to 1). A *redeclared* literal of constants follows the
constant redeclaration rule above (6.7.16, the user's decision D14 (a), 2026-10-19): it is the
global's value from program start, and an earlier literal of the name leaves no startup store —
`var p = P { 1, 2 }; var b = p.a; var p = P { 3, 4 };` gives `b == 3`, and a call between the two
that writes `p.a = 9` keeps its write (`p` ends as `{ 9, 4 }`), in every spelling (a tuple, the named
form, a generic struct's literal, a wrap). An earlier *computed* initializer of the name still runs,
its result discarded (`var p = P { f(), 2 };` or `var q: Q = mk();` before the literal), and a later
computed literal (`P { f(), 4 }`) runs in declaration order. Through 6.7.15 a redeclared literal kept
its place: `b` read 1, and the call's write was overwritten by the later literal's stores. Every
diagnostic the literal's elements get is still given (an integer into a float field, a `bool` field).

**So does a float literal (6.7.14).** A float scalar whose initializer is a float literal,
optionally negated — `var G: f64 = 1.5;`, `var F: f32 = 2.5;`, an untyped `var K = -1.5;` — is
baked the same way: the image holds the literal's binary64 bits (an `f32` global: its binary32
bits, rounded to nearest, in the low 4 bytes — what the startup store wrote) and nothing runs at
startup, so the global is its value from program start, as above. Through 6.7.13 it was a startup
store: an x86 `kernel;` build's program read 0 and was warned, and an earlier initializer's read
saw 0. So is a **constant f64 expression** (6.7.15): an f64 const, a parenthesized literal and
f64 arithmetic of them — `var G: f64 = CF;` (`const CF = 1.5;`), `= (1.5)`, `= 1.5 + 1.0`,
`= -CF`, `= CF * 2.0`, an `f32` global's `= CF` (its binary32 rounding) — computed by the const
evaluator, IEEE 754 binary64 as the target computes it. Through 6.7.14 those stayed startup
stores: an x86 `kernel;` build's program read 0 (warned "use a constant", which an f64 const did
not satisfy), an earlier initializer's read saw 0, and a call in an earlier initializer that
wrote the global was reset by the store (its write is now kept, as over a literal). Still a
deferred initializer: a call, a result that is a NaN (its bits are the target's: `0.0 / 0.0`), and
an integer **left** operand (`1 + 1.5` is integer arithmetic on the float's bits, warned). An integer
or enum operand on the **right** of f64 arithmetic — `var M: f64 = 1.5 + 1;`, `= 1.5 * E.A`, `= 1.5 *
A`, `= 1.5 + C` with `C` an integer const — is baked too (6.7.16, the user's decision D15 (a),
2026-10-19), computed as the run-time arithmetic computes it: the integer is its raw bits (`1` is the
least subnormal, so `1.5 + 1` is 1.5, and `1.5 * 3` is 4.5 x 2^-1074, which rounds to the bits 4), and
"f64 arithmetic with a non-f64 right operand" is still warned, once. Through 6.7.15 it was a startup
store: an x86 `kernel;` build's program read 0 (and the initializer was named late), an earlier
initializer's read saw 0, and an earlier call's write was reset. A *redeclared* float global follows the
constant redeclaration rule above (6.7.16, the user's decision D13 (a), 2026-10-19): a float
constant redeclaration is the global's value from program start and an earlier float constant
declaration of it leaves no startup store — `var G: f64 = 1.5; var b = load64(&G); var G: f64 =
2.5;` gives `b` 2.5's bits, and `var G: f64 = 1.5;`, then `var r = setg();` (`setg` storing 0.5),
then `var G: f64 = 2.5;` ends at 0.5. Through 6.7.15 a float redeclaration kept declaration
order: `b` read 1.5, and the later literal's startup store reset `setg`'s write to 2.5. A computed
float redeclaration (`var G: f64 = fx();`) still runs in order.

**Kernel builds.** An x86 `kernel;` (or `CYRIUS_KERNEL=1`) build runs the deferred
initializers **after** the top-level program — its top-level asm (the multiboot shim) must run
first. A kernel whose program never returns never runs them, and the program reads what the
image holds: the value, for everything baked above; 0 for the rest. The compiler names each
declaration it leaves to that late replay, once:

```
# in a `kernel;` build:
fn hostname() { return "agnos"; }
var host = hostname();     # warning: in a kernel build the initializer of 'host' runs after
                           # the top-level program: the program does not see its value, ...
```

It is a warning, not an error, and it is only issued where it is true: not by a host build,
not by an aarch64 or riscv64 kernel build (they run the initializers before the program), and not by an
EFI application that defines `efi_main` (`CYRIUS_TARGET_EFI=1`: they run before `efi_main` is
called). The fix is a constant, an assignment in the program, or a function that returns the
value (a string literal inside a fn is an address baked into its code).

Until 6.6.8 deferred initializers were capped at **4096 per compilation unit**
(`too many initialized globals (max 4096)`). Since 6.6.9 there is no cap; the table grows. Enum members (`enum E { A = 0; B = 1; }`) are
const-folded at parse time and never were deferred. The limit that remains is the var
table itself — 1,048,576 globals, enum members and top-level arrays together.

Compile time is linear in the number of globals (6.6.9): 20,000 globals compile in a
fraction of a second, where they took about five seconds before.

**Declaring a global twice (6.6.6).** Before the first top-level statement — where
modules declare their globals — a name declared twice is **one global, and the last
definition wins**, exactly as a duplicate `fn` resolves:

```
var a = 5;
var b = a;        # b == 7: every read sees the last definition, even one written earlier
var a = 7;        # warning: duplicate symbol 'a' redefined with conflicting value (last definition wins)
```

- A redeclaration whose initializer is a compile-time **constant** (an integer
  literal or a foldable integer expression, zero included, or a const or enum name —
  6.7.15, see *Global Initializers* — or a float constant: a float literal or a constant
  f64 expression, 6.7.16 — or a struct or tuple literal of constants, 6.7.16) is the
  global's value **from program start**,
  and an earlier constant declaration of it leaves no startup store. An earlier
  *computed* initializer of the same name (`var a = f();`) still runs — its side
  effects happen — but its result is discarded.
- A **computed** redeclaration runs in declaration order like any deferred
  initializer: `var a = 5; var b = a; var a = f();` gives `b == 5` and `a == f()`.
- Two `= { .. }` lists for one array both apply, in order: the later list's
  elements overwrite the earlier one's, and the bytes it does not list keep the
  earlier values. A constant **scalar** redeclaration after an array list wins
  whole, as above.
- A list is a constant initializer, so the first rule covers it too (6.6.16): over
  an earlier `= 0` or computed initializer of the name it is the value from
  program start — `var a = f(); var a[1] = {0, 4};` runs `f()` and reads `0x400`
  — and over an earlier scalar **constant** it keeps the bytes it does not list
  (`var a = 0x0506; var a[1] = {9};` reads `0x0509`). The constant may be named
  (6.7.16): `const C = 0x0506; var a = C; var a[1] = {9};` reads `0x0509` too —
  through 6.7.15 a const or enum name's bytes were dropped (`0x0009`). The bytes kept
  are the slot's **last scalar** constant before the list, however each is spelled
  (`var a = 0x0506; var a = D; var a[1] = {9};` with `D = 0x0708` reads `0x0709`;
  through 6.7.15 the stale literal's `0x0509`); a computed initializer in between is no
  constant and is passed over, and a constant between two lists reaches the earlier
  one (`var a[1] = {7}; var a = C; var a[1] = {9};` reads `0x0509`, as with a literal).
  A **float** constant (a float literal or a constant f64 expression of an untyped
  global) is such a constant too (6.7.16, the user's decision D86 (a) of 2026-10-20):
  `var K = 1.5; var K[1] = {9};` reads `0x3FF8000000000009` — 1.5's bytes under the
  listed 9, as the integer spelling of those bits, `var K = 0x3FF8000000000000;`, does
  — and the float supersedes a constant before it, so `var a = 0x0506; var a = 1.5;
  var a[1] = {9};` and `var a = C; var a = 1.5; var a[1] = {9};` read 1.5's bytes
  too. Through 6.7.15 the float's bytes were dropped (`0x0009`; over a literal before
  the float, the literal's `0x0509` read through). A constant after the float is the
  seed as ever (`var a = 1.5; var a = C; var a[1] = {9};` reads `0x0509`). An
  annotated `var K: f64 = 1.5;` cannot be redeclared as a list (a type change, below).
- A redeclaration that changes the **type or size** (`var a = 5;` then
  `var a: i32 = 7;`, `var q[8];` then `var q[16];`) is an error naming the global —
  one of the two would read the other's storage in the wrong shape. Same rule as a
  duplicate `fn` that disagrees about arity. It is the one error: an initializer
  between the two declarations reads the first (6.7.15 — it was refused again for
  reading the refused one, `var X: bool = G;` "cannot initialize bool 'X'"), and the
  code after the refused declaration reads it, as before. `bool` is part of the type (6.7.14, the
  user's decision D9 (a) of 2026-10-16): `var g = 5;` then `var g: bool = true;` (or
  `= g`), and `var g: bool = true;` then `var g = 1;`, are refused the same way —
  through 6.7.13 the bool mark was the last declaration's, so `var g = 5; var g: bool
  = g;` built a bool holding 5. Two `bool` declarations of one global are fine.
- A global typed by its initialising call — an untyped `var g = mk1();` (a struct, 6.7.14), `= mkf(1.5);` (an
  f64, 6.7.16), `= str_from("x");` (a `Str`, 6.7.17) — takes its LAST declaration's type, as after the first
  statement: `var g = mk1(); var g = 5;` is an integer and `var g = 5; var g = mk1();` the struct (6.7.17; through
  6.7.16 the declaration zone read the first initialiser — `g + 1` dispatched `P1_add`, *undefined function*, and
  `var g = mkf(1.5); var g = 7;` made `g * 2` f64 arithmetic on 7).
- A same-value redeclaration is silent; that is the usual way two files, or an
  `#ifdef` arm, end up declaring one global. A later constant that **differs**
  from the earlier constant warns, whatever that constant was — `var a = 0;` then
  `var a = 5;` included (6.7.12, the user's decision of 2026-10-15: through 6.7.11 an
  earlier constant zero read as "no value" and the pair compiled silently, so two
  files' `var _shared = 0;` / `= 5;` became one cell unseen). The later constant is
  any initializer that folds — `= -5`, `= 2 + 1`, `= (7)`, `true` / `false` (1 / 0) —
  as the earlier one is (6.7.14: through 6.7.13 only an exact `= NUM ;` was compared,
  so `var a = 5; var a = 2 + 1;` was silent), and a const or enum name, on either side
  (6.7.15: `var a = 3; var a = C;`, `var a = C; var a = 3;`, `= E.B` and `var a = D;
  var a = C;` were silent), and a float constant, bit for bit (6.7.16: `var G: f64 = 1.5;
  var G: f64 = 2.5;` was silent; a same-bits pair is still silent). Each later constant is
  compared with the last constant declared before it. An earlier *computed* initializer has no value to compare, and
  stays silent.
- A `var` over an **enum constant** of the same name (only an integer literal is
  allowed there: a computed value, an array and a destructure's name are refused, *variable 'K' shadows an enum
  constant* — the last two compiled through 6.8.1) is the last definition too: `enum E { K = 5; } var b = K; var K = 7;`
  gives `b == 7`, and every later `K` is the var.
- An **enum constant** and a top-level **`const`** of one name are the same (6.8.2, the user's decision of
  2026-12-23): the last definition is the name's value for every read — an expression, a `case` label, an array
  size, a parameter default, `#assert`, another const — above the definitions or below them (an enum value, a
  top-level array size and the array size of a struct's or a union's field are the exception, § *Constants*). `enum E { ZQ = 3; } const ZQ = 7;` is 7, `const ZQ = 7; enum E { ZQ = 3; }` is 3, and `E.ZQ` is 3 in both. Another value warns once, at the later of
  the two names, whatever the const holds (a string, a float); the same value is silent. In a `private` file the
  later const is that file's own, so an earlier file's read of the bare name is refused (*'ZQ' is private to its
  file*), as with a `var`: write `E.ZQ`. Through 6.8.1 one name had two values, in either order: an expression read
  the enum constant and a const context the const.
- In a `private` file, a `public var x` and a later private `var x` are two globals
  (visibility is part of a global's identity), but a read between them still sees
  the later, constant definition — never 0.

After the first top-level statement a `var` is a statement, and redeclaring a name
there, outside every block, starts a **new** variable for the code after it (a fresh
buffer of the new size, for an array); code before it — including fns defined earlier —
keeps the earlier one. A top-level const's name is not free for it (§ *Constants*). In a
block the second declaration is refused (6.8.4, the section below).

⚠ Before 6.6.6 the redeclaration was given a second storage slot, and the first
declaration's value landed in the slot nothing read: `var a = 5; var b = a; var a = 5;`
set `b` to **0**, silently, and with `var a = 7` it was still 0 under the warning above.

### A top-level block scopes its `var`s (6.6.6)

A `var` declared inside a **top-level block** — the body of an `if` / `elif` / `else` /
`while` / `loop` / `do` / `for`, a `match` arm, a braced `case` body or a plain `{ }` written
outside every function — belongs to that block and is gone at its `}`, exactly like a `var` in
a function body:

```
var limit = 1;
var go = 0;
go = 1;

if (go == 1) {
    var limit = 2;      # a NEW variable, scoped to this block
    var t = 5;          # ...and so is this one
}                       # both end here

# syscall(60, t);       # error: undefined variable 't'
syscall(60, limit);     # 1 — the outer global was never touched
```

Assigning to an **outer** global from inside a block is unchanged; only *declarations*
are scoped. To use a value after the block, declare it above the block and assign inside:

```
var t = 0;
if (go == 1) { t = 5; }   # assignment, not a declaration
syscall(60, t);           # 5
```

Reading, writing or taking the address of a block-scoped name after its block is a
compile error that names the variable and says where to declare it instead:

```
error:<source>:5:13: undefined variable 't' (missing include or enum?)
    syscall(60, t);
                ^
note: 't' was declared inside a top-level block and goes out of scope at its '}'
      (since 6.6.6 a top-level block scopes its `var`s like a fn body does)
      declare it at top level, before the block, to use it after the block
```

The line and column are the name's own, and the caret sits under it (6.7.17, the user's D34; through 6.7.16 an
undefined name was reported at the token after it — here the `)` at 5:14, in `return zq + 1;` the `+`).

The note accompanies **every** form of the reference — a plain read, an assignment,
`&t`, an index `t[0]`, and a struct-field read or write (`t.a`, `t.a = 1`).

**Such a block declares a name once** (6.8.4, the user's decision of 2026-12-25), as a function body does. A second `var` of a
name the block has already is *duplicate variable*, reported at the name; so is a name of a destructure, and a `var` in a
`for` body over its header's. Assign to the first one (`y = 3;`), or rename the second:

```
var q = 1;
q = 2;
if (q == 2) {
    var y = 7;
    # var y = 3;          # error: duplicate variable
    { var y = 3; q = y; } # a block inside may use the name again
    q = q + y;            # 10
}
```

A **`switch`** and an **`@unsafe { }`** open no scope, in a function or outside one: what an unbraced `case` or an `@unsafe`
block declares belongs to the block around it. So two unbraced `case` bodies that declare one name, in a `switch` inside such
a block, are refused; a `case` body in braces has its own scope. Outside every block nothing changed: there a second `var`
starts a new variable, in a `switch` or an `@unsafe { }` too. Through 6.8.3 each of these compiled, and every later read was
the second variable's.

⚠ **This is a deliberate language change, made by the maintainer on 2026-09-19.** Before
6.6.6 a top-level block's `var` registered a *global*: the name stayed visible after the
block, and an inner declaration of an outer name **overwrote the outer global** (measured
2 where 1 is correct in the example above). One spelling had two scoping rules depending
on whether it sat inside a `fn`. The compile error above is the intended, loud outcome for
code that relied on the leak — a survey of ~12,600 `.cyr` sources across the ecosystem at
the time of the change found no file that did. Pinned by
`tests/tcyr/crossos/toplevel_block_var_scope.tcyr` and
`tests/gates/frontend/toplevel_block_var_scope.sh`.

### A top-level `for x in …` (6.6.8)

`for i in a..b { }` and `for x in v { }` work at top level. The loop variable is scoped to
the loop, like a block `var`; using it after the loop is an error with its own note:

```
note: 'i' is a `for ... in` loop variable and goes out of scope at the end of its loop
      to use a value after the loop, assign it to a variable declared before the loop
```

Before 6.6.8 every top-level for-in was broken — the loop variable was given a function
frame slot, and top-level code has no frame: it segfaulted on Linux (x86_64 and aarch64),
page-faulted on Windows, wrote into the loader's frame on arm64 macOS, and any read of the
variable was `undefined variable`.

⚠ **A closure made inside a top-level loop reads the loop variable's current value**, not
the value when the closure was made — the same rule as a closure over a top-level block
`var`. Inside a function the closure captures by value:

```
var f0 = 0;
for i in 0..3 { if (i == 0) { f0 = |x| x + i; } }
fncall1(f0, 10);   # 13 at top level (i is 3 by now); 10 for the same code in a fn
```

Pinned by `tests/tcyr/crossos/toplevel_for_in.tcyr` and `tests/gates/frontend/toplevel_for_in.sh`.

## String Standard Library

```
include "lib/string.cyr"

strlen(s)              # Length of null-terminated string
streq(a, b)            # Compare strings (1=equal, 0=not)
memeq(a, b, n)         # Compare n bytes
memcpy(dst, src, n)    # Copy n bytes (the ranges must not overlap)
memmove(dst, src, n)   # Copy n bytes, any overlap (6.7.19)
memset(dst, val, n)    # Fill n bytes
memchr(s, c, n)        # Find byte in buffer (-1 if not found)
strchr(s, c)           # Find byte in string (-1 if not found)
print_num(n)           # Print decimal to stdout
println(s)             # Print string + newline
```

`memcpy`, `memmove` and `memset` move 8-byte chunks (6.7.19), every chunk store 8-aligned, and run
anywhere — incl. an aarch64 image with the MMU off (a bare-metal image before it enables it) or a
Device mapping, where an unaligned access takes an alignment fault. On aarch64 no access is wider
than its own alignment: a copy whose src and dst differ mod 8 loads aligned words and merges each
chunk from two of them by shifts. x86 and cx, which never fault on alignment, load such a copy's
chunks unaligned (faster there).

`println(x)` routes by its argument: a `Str` to `println_str`, a NUMBER to `println_int`. A number
is a call declared to return `: i64`, or (6.7.6) a NAME declared an integer — a local, parameter,
closure capture or global annotated `i8`..`i64` / `u8`..`u64` — as the whole argument
(`var n: i64 = 42; println(n);` prints 42; until 6.7.6 it ran the cstring body over 42 and crashed).
An untyped name is passed as a cstring (it may hold one); write `println_int(x)` or annotate it.
Any base with a `: cstring` parameter 0, an `: i64` return and a `<base>_int` sibling routes the same way.
A sibling takes the call only when it is DEFINED: one that is merely named somewhere — undefined under
`--allow-undef`, or defined in another object of an `object;` build — never does, and the call reaches
the base it names (6.7.11; it reached the undefined sibling, which trapped under `--allow-undef`).

## Standard Libraries

```
include "lib/string.cyr"  # strlen, streq, memcpy, memmove, memset, memchr, strchr, print_num, println
include "lib/alloc.cyr"   # alloc_init, alloc, alloc_reset, alloc_used (bump allocator)
                          # + arenas (arena_new/_growable, arena_alloc, arena_reset, arena_free)
                          # + the allocator vtable (allocator_new, alloc_via/realloc_via/free_via/reset_via)
                          # + allocation scopes (alloc_push / alloc_pop: route alloc() to an Allocator, 6.7.19)
include "lib/str.cyr"     # Str type: str_from, str_len, str_eq, str_cat, str_sub, str_print
include "lib/vec.cyr"     # Dynamic array: vec_new, vec_push, vec_pop, vec_get, vec_set, vec_len
                          # + presizing: vec_with_capacity(_a), vec_reserve_a, vec_from_buf(_a) (6.7.21)
                          # + checked access: vec_try_get / vec_try_set / vec_try_select_nth; vec_free_a (6.7.21)
include "lib/heap.cyr"    # Binary heap / priority queue, min-first, Rust BinaryHeap's sift order
                          # (6.7.21): heap_new(cmp, ctx), heap_push / heap_pop / heap_peek /
                          # heap_replace_top; struct elements: heap_new_sized, heap_push_at, heap_pop_into
include "lib/sort.cyr"    # Stable sorts, one fixed bottom-up merge order (6.7.21): vec_sort_stable_by(v, cmp),
                          # sort_stable_words(ptr, n, tmp, cmp, ctx), sort_stable_sized (records), f64_sort_stable
include "lib/chrono_tz.cyr" # Local time (6.7.23; lib/chrono.cyr is UTC): tz_load() reads TZ or /etc/localtime (0 = UTC),
                          # tz_offset_at (offset, isdst, abbreviation), tz_date_at, tz_epoch_from_local
include "lib/io.cyr"      # File I/O: file_open, file_read, file_write, file_close, file_read_all
                          # + the portable x* wrapper set (see below)
include "lib/fmt.cyr"     # Formatting: fmt_int, fmt_hex, fmt_hex0x, fmt_bool, fmt_byte
include "lib/float_text.cyr" # A float's exact text, Rust's `{:.N}` and `{:.Ne}` (6.7.23): fmt_float_fixed(sb, x, 2),
                          # fmt_float_exp(sb, x, 3), and its shortest, `{:?}`, `{}` and serde_json's: fmt_float_debug(sb, x),
                          # _display, _serde; fmt_f32_* for a binary32; each with an _a and a _buf form
include "lib/args.cyr"    # CLI args: args_init, argc, argv
include "lib/fnptr.cyr"   # Function pointers: fncall0 .. fncall8
include "lib/thread.cyr"  # Threads (clone+mmap) incl. thread_create_detached / thread_is_done,
                          # mutex (three-state futex), MPMC channels (chan_send/recv + try_ variants; blocking where `CHAN_BLOCKING == 1`)
include "lib/async.cyr"   # Async primitives
include "lib/freelist.cyr"# Freelist allocator (free + reuse, O(1) alloc/free)
                          # + fl_allocator(): the freeing Allocator for any `_a` API (6.7.21)
                          # + fl_fail_after(n): refuse fl_alloc after n calls, for tests (6.7.21)
                          # + fork_safe(): sys_fork with every allocator lock held across it, so the
                          #   child of a threaded program can allocate (6.7.19; a bare sys_fork can
                          #   hand it a lock another thread held, and its first alloc spins for ever)
include "lib/math.cyr"    # Math functions: f64_atan and extended math ops
include "lib/protobuf.cyr"# proto3 wire codec: pb_write_*/pb_read_* (needs string.cyr + str.cyr)
include "lib/bayan.cyr"   # Data formats + big-int (bayan_*): json, toml, cyml, csv, base64, yaml, markdown, u128, u256
include "lib/bayan-pdf.cyr" # PDF (bayan_pdf_*), and only here since 6.7.22: lib/bayan.cyr no longer carries it. The
                          # two share no name: include either alone, or both in either order
```

### The portable `x*` wrapper set — never hand-roll `sys_*`

`lib/io.cyr` exports a length-carrying, per-target-bridged wrapper for each filesystem
primitive: `xopen`, `xunlink`, `xrmdir`, `xmkdir`, `xmkdir_p`, `xsymlink`, `xreadlink`,
`xlink`, `xfsync`, `xstat`, `xgetdents`, `xlseek`, `xflock`. Call these instead of the raw
`sys_*` — agnos's syscalls carry an **explicit byte length** and reorder flags, so a
Linux-shaped `sys_open(path, O_RDONLY, 0)` lands `O_RDONLY` in `namelen`: a silent ABI
miscompile, no trap, that breaks every file op off Linux. Windows reroutes through kernel32
(`DeleteFileW`, `MoveFileExW`, `RemoveDirectoryW` since v6.6.6, `FlushFileBuffers` for `xfsync`
since v6.6.7, `LockFileEx` / `UnlockFileEx` for `xflock` since 6.7.12, …) behind the same names.
`xreadlink` reads a symlink or a junction there since 6.8.7, as UTF-8 with `/` for `\`: until then it
was -1 for every path, so a program that took `xreadlink(p, b, n) > 0` for "p is a link" saw no link on
Windows, and removed what the links in a tree name. `lib/fs.cyr`'s `is_symlink` is the test for a link:
one whose text cannot be read is negative from `xreadlink` too.
`xflock` on Windows locks ONE sentinel byte at offset 2^63 − 1, never the file's data: Windows
byte locks are mandatory, so it excludes other lockers and leaves every handle's reads and writes
alone, as flock does; a refused `LOCK_NB` is -11 (-EAGAIN on PE; Darwin's is -35), where it used
to answer -1 for every lock. Every other failure answers its errno through the Win32 table the fd
reroutes use — a closed fd -9 (`ERROR_INVALID_HANDLE`), a code with no row -1 — and a negative fd
is -9 before any Win32 call, as on Linux (6.7.17's D37; each answered -1). A bad op — one that is
not `LOCK_SH`, `LOCK_EX` or `LOCK_UN`, with or without `LOCK_NB`, the op read whole — is -22 whatever
the fd and takes, drops or changes no lock, on Linux, macOS and Windows (6.7.17's D37 / D97 / D104): each
arm checks the op before the fd, and cxvm does for a cx guest on a Linux or a Darwin host (a Windows
host's cxvm routes no flock: -38 for every op; agnos's arm hands the op to its kernel). Through
6.7.16 Linux and macOS passed the op to the kernel. Linux's flock(2) answers an op carrying
`LOCK_MAND` (32) 0 with nothing locked, whatever the fd, and reads only the op's low 32 bits —
0x100000002 took the exclusive lock and 0x100000008 let it go, each answering 0 (D104). Darwin's
flock answers an fd that is no descriptor -9 whatever the op, and on an open fd reads an op naming
`LOCK_UN` as an unlock, else one naming `LOCK_EX` as the exclusive lock, else one naming `LOCK_SH`
as the shared one, whatever other bits it carries — 3 (`LOCK_SH | LOCK_EX`) took the exclusive lock
and answered 0, 9 (`LOCK_UN | LOCK_SH`) let the lock go — and an op naming none of the three -9
(D97). The Windows arm reads the code with `syscall(0xF04F)`, the last error as -errno through that
table. As under flock,
re-taking the mode a handle already holds is a no-op that never lets go of the lock (6.7.13 —
6.7.12 dropped and re-took it, and a handle waiting for the lock got in between); the held mode
is recorded as a lock on one more byte beside the sentinel (2^63 − 2 for `LOCK_EX`, 2^63 − 3 for
`LOCK_SH`), so it dies with the handle. Changing the mode (SH ↔ EX) drops the old lock first, as
flock's conversion does.
`cyrlint` flags a raw `sys_open` with literal flags for exactly this reason and points at the
wrappers.
`xgetdents(fd, buf, n)` answers as Linux's getdents64 does on every target that has one: the whole
records that fit in `n`, then -22 (-EINVAL) when the next does not — on macOS too since 6.7.16
(6.7.16's D77), where `n` under 64 is -22 and Darwin's `getdirentries64` is never handed a buffer
under 1048 bytes (macOS 13 spun forever in the kernel on one no record fits; macOS 27 answered 0, a
false end). A `/dev` (devfs) listing under 1048 bytes may end early with -22 there, never with an
entry repeated; list with 1048 bytes or more to be sure of every entry.

The set was **completed at v6.5.7** (`xmkdir`, `xmkdir_p`, `xsymlink`, `xreadlink`, `xlink`,
plus `sys_chdir` and `signal_default`, which had no counterpart to `signal_ignore` even
though `SIG_IGN` is inherited across `execve`). ⚠ That release is also the cautionary tale
for this whole family: `xrmdir` had been **broken on macOS-arm64 since the day it shipped**,
because the Mach-O branch mapped `unlinkat` to Darwin's `unlink` with an arg-shift that
dropped the dirfd and the flag — right for `unlink`, fatal for `rmdir`, which is the same
syscall distinguished only by `AT_REMOVEDIR`. Five of the seven defects found there were
half-fixes that stopped at the first symptom. If you add a wrapper, add a test for it under
`tests/tcyr/crossos/`, the directory that every cross-OS run covers. The release gate runs the
whole corpus on all five hosts (four of them since 6.7.14, riscv64 since 6.8.2), but
`CYRIUS_CROSS_OS_FULL=0` runs that directory alone. (The old `vr01_` filename prefix, retired at
v6.5.11, selects nothing.)

**The recorded exception — the agnos-only wrappers** (6.7.12; the user's decision, 2026-10-15). These
wrappers exist only in the agnos peer (`lib/syscalls_x86_64_agnos.cyr`): `sys_console_mode` (#110),
`sys_fd_kind` (#111) and `sys_sock_send_dl` (#109) (6.7.11), `sys_power_source` (#114) and
`sys_chan_winsz_set` / `sys_chan_winsz` / `sys_chan_winsz_px` (#97), `sys_open_mode` (#7),
`sys_epoll_set` (#20; its `EP_KEYS` target 6.8.1) and `sys_sock_connect_dl` (#47) (6.7.22), and
`sys_boot_kernel` (#116) (6.7.23).
No cross-OS host runs agnos, so a `tests/tcyr/crossos/` file could only compile them under
`CYRIUS_TARGET_AGNOS` and skip on all five hosts, a pass that covers nothing. They have no crossos file.
Their companion is `tests/gates/platform/agnos_peer_fake_kernel.sh` axes 10–12, 17, 18, 21–23, 25 and 26, which run
each wrapper against the fake kernel (`tests/fixtures/agnos_sctrace.cyr`) and check the syscall it hands the kernel and the
answer it returns. Their real-kernel legs **cannot run: no agnos host** — `sys_sock_send_dl`'s deadline,
a real machine's power word, a terminal's stored size and its SIGWINCH, a created file's mode, a byte off
the wire ending an epoll wait, a real connect's deadline, a kernel installed and tried at the next boot.
Those legs are named as not run; they are not counted as coverage.

## Allocators & Arenas

`lib/alloc.cyr` ships four layers: the process-wide bump allocator (`alloc`), independent
**arenas**, an **allocator vtable** so a library can take its memory source as a parameter, and
**allocation scopes** that route `alloc()` itself to an Allocator for a library that takes none.

**How the bump heap grows.** Every target bumps a first region, then chunks past it, and
`alloc_used()` counts every block wherever it lands. Linux maps 256 MB chunks (16 MB on a board
that refuses one) and agnos 2 MB ones, the bump pointer moving into each new chunk (a request larger
than the grain gets a chunk rounded up to it). macOS and Windows bump a fixed reserve first (256 MB /
16 MB) and, past it, spill chunks of a grain (256 MB / 16 MB): a request goes to the reserve while it
fits, else to the current spill chunk, else to a fresh one; a request larger than a grain gets a
mapping of its own and the current chunk stays (6.7.21 — until then every request past the reserve
took its own VirtualAlloc / mmap, 24 bytes too, and `alloc_used()` stopped at the reserve's size).
cx grows its one region, the guest break. `alloc_reset()` rewinds the first region and forgets the
chunks past it — never unmapped, never re-issued — and a later spill maps a fresh, zeroed one.

### `alloc_reset()` invalidates everything

```
alloc_reset();     # rewinds the global bump arena to its first chunk
```

⚠ **This invalidates every pointer the allocator has ever handed out**, including ones the
stdlib itself is holding. Any `Str`, `Vec`, `HashMap`, arena or struct built before the reset
is dangling afterwards — the span is zeroed *and re-issuable*, so a stale pointer reads zeros
until something else is allocated over it, then reads that. Reset only when nothing from the
previous epoch will be read again. (v6.5.7 fixed one instance of this biting the stdlib: the
memoized default allocator cached its vtable *inside the arena it describes*, so `alloc_reset`
invalidated the allocator itself. The vtable now lives in static storage — but consumer-held
pointers are still the caller's problem.) The environment block `getenv` and `env_block` read
survives a reset too (6.7.19): it is a private mapping, not heap — it was heap, so after a reset
every variable read as unset and, once the program had allocated again, as whatever `NAME=value`
the new owner wrote there. On cx and agnos, which have no mapping, it stays heap and is read again
after a reset. The values `getenv` returned before the reset are heap copies, and the reset's like the rest.
So does the argument blob `argc()` / `argv(n)` read (6.7.19). So do thread-local slots
(`lib/thread_local.cyr`, 6.7.19): the slot block `thread_local_init` installs on Linux and each
thread's Windows block are private mappings. They were heap, so after a reset a slot read whatever
the program allocated over it, and a store to the slot wrote into the program's memory. So does
each live thread's own memory (6.7.19): a `thread_create` worker's slot block, its handle on
Linux, its control block on macOS and the arm64-macOS thread registry. On the heap, a reset with
workers running handed them to the program: a worker's slots read the program's bytes, its exit
wrote into the program's memory, and a join after the reset could unmap a range the program's
bytes named. A handle taken before a reset can be joined after it. A program `regex_compile`
returned is the caller's heap and dies with the reset like any other allocation, with the
buffers its matches work in: `lib/regex.cyr` keeps nothing for the process (6.7.22). A library
`dynlib_open` loaded stays loaded, and its handle good (6.8.1): what `lib/dynlib.cyr` keeps is in
mappings of its own. So does the text of `/etc/passwd`, `/etc/group` and `/etc/shadow` that
`lib/pwd.cyr`, `lib/grp.cyr` and `lib/shadow.cyr` read once and keep (6.8.1; cx and agnos read the
file again after a reset): it was heap, so a lookup parsed whatever the program had stored there.

### Arenas and the exhaustion policy (v6.5.9)

```
var a = arena_new(65536);              # fixed-size
var b = arena_new_growable(65536);     # chains another chunk instead of failing
arena_set_on_full(a, ARENA_FULL_ABORT);

var p = arena_alloc(a, 128);
arena_reset(a);                        # rewind; the chunk chain is RETAINED
arena_free(a);
```

`arena_free` ends the arena: the handle refuses every later `arena_alloc`, and its chunks go to the
next arenas that need one of the same capacity, zeroed (6.7.22). So an arena per request, made and
freed, holds one chunk rather than one a request; only the 56-byte handle (96 bytes with an
`arena_allocator`) stays until `alloc_reset()`. Never keep a pointer into a freed arena: another
arena may own those bytes.

A negative capacity is refused: `arena_new` / `arena_new_growable` / `arena_allocator` return 0
(before 6.7.19 the chunk was shorter than its own header, and the arena's end was read from
the next block on the heap). `0` is a valid capacity.

| policy | behaviour |
|---|---|
| `ARENA_FULL_NULL` (0) | return 0 — **the default**, unchanged from every prior release |
| `ARENA_FULL_GROW` (1) | chain another chunk (`arena_new_growable` / `arena_allocator_growable`) |
| `ARENA_FULL_SPILL` (2) | serve overflow from the global allocator — spilled bytes are never reclaimed by reset |
| `ARENA_FULL_ABORT` (3) | die loudly at the allocation (its line on stderr, exit 70, on every target — until 6.8.0 agnos printed and returned 0) instead of faulting three layers away |

Why the policy matters: a returned 0 is **indistinguishable from a valid `Str`** — there is
no option type and no error channel through the `_a` families — so it flows on and the first
thing that touches it dereferences it. "Arena too small" was observable as a SIGSEGV several
layers away, with no indication which allocator ran out.

⚠ **GROW retains its chunks across `arena_reset`.** The bump allocator underneath has no
`free()`, so releasing them is not expressible — and it is not what an arena wants: reset
rewinds to the first chunk and re-uses the chain, so a request loop converges on its
high-water mark and then allocates nothing. Use `arena_capacity_total(a)` for the whole
chain (`arena_used` cannot show it once the arena has grown).

When the current chunk is full, a GROW arena moves to the **first chunk ahead with room** for
the request (a smaller one is skipped for this cycle only). Only when none has room does it
**append** a chunk at the end of the chain, sized the arena's chunk size (`initial`) doubled
until the request fits. So a request a little larger than the last re-uses the chunk the
last one made, and a rising need adds one chunk per power of two: what the chain keeps is
bounded by the largest request, never by how many requests ran. (Before 6.7.19 a new chunk
was sized to exactly its request and linked after the full one, so a client sending each
message slightly larger than the last added a chunk per message, for the life of the
process.) The cost is accounting only: an oversized request's chunk is rounded up to
`initial × 2^k`, so `arena_capacity_total` / `arena_remaining` can read up to about twice
the request.

### The allocator vtable

```
var al = arena_allocator(65536);       # or bump_allocator() / arena_allocator_growable(n)
var p = alloc_via(al, 128);
reset_via(al);
```

`alloc_via` / `realloc_via` / `free_via` / `reset_via` read the vtable inline (v6.5.10 — the
dispatch was previously five call frames deep, ~15 ns, and cyrius does not inline, so each was
real; it is now ~11 ns). `allocator_alloc_fn` / `allocator_state` and friends remain as public
accessors — the hot path simply stopped calling them.

`realloc_via` on the bump heap (`default_alloc()`, `bump_allocator()`) **grows the top block in
place** (6.7.19): when the block is the newest allocation (its end is the bump pointer) and the
current chunk has room (macOS / Windows: the reserve, or the spill chunk past it; cx: the guest
break, which moves), the same pointer comes back with its bytes kept, and every byte past
`old_size` reads 0, as a fresh block's would. Anything else still allocates a new block and copies
`min(old_size, new_size)` bytes, and the old block stays until `alloc_reset()` (the bump heap
cannot free): a block that is not the top, a shrink or same-size call, a growth past the chunk's
end, and any call inside an `alloc_push` scope (the block moves into the scope, as before). So a
buffer that doubles with nothing allocated in between costs its final size, not every size it
passed through — `file_read_whole*` grows a pipe's buffer this way on the bump heap (through any
other Allocator, `file_read_whole_a` allocates the larger buffer, copies, and hands the old one to
`free_via`, so a stub realloc is never called and a poison allocator quarantines what it outgrew).
`alloc_used()` counts only the growth. Under `CYRIUS_POISON` the grown block's trailing redzone
moves to its new end; a block whose redzone was already written is copied instead, so the report
keeps its evidence. No built-in `realloc_via` but `fl_allocator()`'s releases the block it moved
away from — the bump heap's stays until `alloc_reset()`, an arena's until its reset, a test
allocator's until its own — and `poison_allocator()` follows the same contract: the outgrown block
stays listed live, so a write through the old pointer is not a poison report. `fl_allocator()`
(`lib/freelist.cyr`, 6.7.21) is the freeing one: its `realloc_via` is `fl_alloc` + copy +
`fl_free` of the old block, so — as over any freeing Allocator of your own — never use the old
pointer after a moving realloc.

A `Vec` grows by the same rule (6.7.21): on the bump heap through `realloc_via` (a vec pushed
with nothing allocated in between keeps its final buffer only — it kept twice that), through any
other Allocator by `alloc_via` + copy + `free_via` of the outgrown buffer (skipped when
`alloc_via` hands back the buffer the vec already holds). So every buffer of a vec grown through a
freeing Allocator (`fl_allocator()`, `poison_allocator()`, your own) must come from that
Allocator, and a pointer to its old data (`vec_as_slice`'s snapshot included) dies at the growth.
A map's rehash does the same with the table it outgrows (6.7.21): once every live entry is in the
new table, `map_set_a` / `map_u64_set_a` hand the old one to `free_via` (a map grown to 5,000
entries through a freeing Allocator kept its 9 outgrown tables). So a map grown through a freeing
Allocator takes every table from it — build it with `map_new_a(a)` and grow it with the same `a` —
and a pointer into `map_entries` dies at a new-key insert.

A `str_builder` grows by the same rule, and records the Allocator it was made with (6.7.21): the
builder is one 96-byte block (the `{ buf, len, cap }` header, the 64-byte inline buffer at
`sb + 24`, the owner at `sb + 88`), and every grow — the plain appenders' included, which grew
through `default_alloc()` whatever made the builder — draws from the recorded Allocator, or from
the `a` an `_a` appender passes, which then becomes the owner. The buffer it outgrows goes back to
its owner (the inline buffer never), so 1 MB of `str_builder_putc` + build keeps about 2x its
result on the bump heap (it kept 3.1x). A builder made in a full fixed arena now ends with
`str_builder: alloc failed` at the grow its plain appender cannot get, where it spilled to the
global heap. Never free a builder's old buffer yourself after a grow (a double free through a
freeing Allocator), and never keep a pointer into it across one. Every appender has a form that
returns -1 with the builder unchanged where the plain one ends the process with that message:
`str_builder_add_a`, `_add_cstr_a`, `_add_int_a`, and since 6.7.21 `str_builder_putc_a`,
`_add_byte_a`, `_add_json_str_a` and `_add_json_cstr_a` (a JSON string's escaped length is counted
first and taken in one grow, so a refusal leaves no half-written string).

A constructor that takes two or more blocks through its Allocator — `vec_new_a`, `map_new_a` and
its Str / u64 forms, `str_cat_a`, `str_clone_a`, `str_from_int_a`, `str_builder_build_a`,
`str_split_a`, `tls_native_transcript_init_in`, `tls_native_keysched_new_in` — answers 0 when any
request is refused, and first gives back through `free_via` every block it was granted (6.7.21: it
kept them, and the caller, holding 0, had no pointer to free them by). On the bump heap and an
arena that free is a no-op.

### Allocation scopes: `alloc_push` / `alloc_pop` (6.7.19)

A library that returns a fresh block per call allocates with `alloc()`, not `alloc_via`. A scope
routes those calls to an Allocator of yours, so the library needs no allocator parameter:

```
var step = arena_allocator_growable(65536);
while (running) {
    reset_via(step);              # reclaims exactly what the last step's calls allocated
    alloc_push(step);             # every alloc() below is served by `step`
    simulate(world);              # unchanged library code, containers, str_* ...
    alloc_pop();                  # back to the scope underneath (the global heap at the bottom)
}
```

- `alloc_push(al)` returns 0, or -1 (nothing redirected) when `al` is 0, 16 scopes are already
  open, or **a thread has started**. The scope is one process-wide word, so once threads exist
  nothing routes: a scope open when the first thread starts stops routing, and every thread,
  main included, gets the global heap again (the user's decision, 6.7.19's D7). Single-threaded
  step loops are fully contained.
- `alloc_pop()` returns to the scope it covered; -1 when none is open. Pop only a push that
  returned 0.
- `alloc_scope_used()` is the bytes the innermost scope served through `alloc()` since its push
  (rounded up to 8, as `alloc_used()` counts); a nested scope's bytes are that scope's.
- The scope's own allocator reaches the global heap: an arena's next chunk, `bump_allocator()`,
  `test_allocator()` never recurse into the scope. A request the scope's allocator refuses is
  `alloc()`'s 0. `alloc_reset()` still means the global heap.
- A scope is also the failure injection for code that allocates through `alloc()` or grows a
  container on the default allocator (6.7.21): push a `test_allocator()` set with
  `test_allocator_fail_after(t, n)` and every request after the n-th is refused — a full `Vec`'s
  `vec_push_a(default_alloc(), v, x)` then returns -1 with the `Vec` unchanged. `fl_alloc` has its
  own hook, `fl_fail_after(n)`.

⚠ **Everything `alloc()` returns inside the scope belongs to the scope's allocator** and dies at
its reset:
- a `Vec`, `HashMap` or `str_builder` on the default allocator, made **before** the push and
  **grown inside** it, moves its buffer into the scope and dangles after the reset — grow
  long-lived containers outside the scope (growth through an explicit allocator,
  `vec_push_a(a, ..)`, draws from `a`);
- an arena made before the push that grows a chunk inside it keeps that chunk in the scope;
- library state created lazily on its first call (a table, a cache) is the scope's if that first
  call happens inside one. The folded sankoch, sandhi, niyama and yantra keep their own such state
  outside your scope (sankoch, sandhi and yantra since 6.8.1), so `crc32()` or an `https://` request
  through sandhi may first run inside a step. To allocate something that must outlive the scope from
  inside it, push `default_alloc()` (the global heap) around that allocation.

`alloc_used()` does not count what a scope served (`alloc_scope_used()` does); it counts the
scope allocator's own chunks. `poison_alloc`'s blocks always come from the global heap (they stay
on the poison live list); to fuzz a scope, push `poison_allocator_over(<your allocator>)`. An arena
made in a scope has its redzones without that (*Fuzzing with `--poison`*, 6.8.5).

## Protobuf (proto3 wire codec)

`lib/protobuf.cyr` is a minimal, hand-driven **proto3 wire-format** encoder/decoder
— no `.proto` compiler, no codegen. You build and parse messages field-by-field.
Pure Cyrius, no syscalls; encode appends to a `str_builder`, decode is `load8` +
pointer math over a raw buffer. It covers the wire subset OTLP / gRPC / proto3 use:

| Wire | Types | Write | Read |
|---|---|---|---|
| 0 VARINT | int32/64, uint32/64, sint (zigzag), bool, enum | `pb_write_int` / `pb_write_bool` / `pb_write_sint` | `pb_read_varint` (+ `pb_unzigzag`) |
| 1 I64 | fixed64, sfixed64, **double** | `pb_write_fixed64` / `pb_write_double` | `pb_read_fixed` / `pb_read_double` |
| 2 LEN | string, bytes, embedded message, packed | `pb_write_string` / `pb_write_bytes` / `pb_write_message` | `pb_read_bytes` |
| 5 I32 | fixed32, sfixed32, **float** | `pb_write_fixed32` / `pb_write_float` | `pb_read_fixed` / `pb_read_float` |

`pb_read_tag` splits a tag into (field number, wire type); `pb_skip` advances past
an unknown field for forward-compatible parsing. Nested messages are just a
length-delimited field whose bytes are another encoded message (`pb_write_message`).

**double / float** take and return a Cyrius `f64` directly — an f64 value *is* its
8-byte IEEE-754 bit pattern, so `pb_write_double` is fixed64 of those bits;
`pb_write_float` narrows to 32-bit via the `f32_from` builtin, and `pb_read_float`
widens back via `f32_to` (both native since 6.2.18 — no `math.cyr` include needed).

```
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/protobuf.cyr"

# Encode a message: field 1 = int 150, field 2 = "hi", field 3 = double 3.5
var sb = str_builder_new();
pb_write_int(sb, 1, 150);
pb_write_string(sb, 2, "hi");
pb_write_double(sb, 3, f64_div(f64_from(7), f64_from(2)));
var msg = str_builder_build(sb);          # str_data(msg), str_len(msg) = the wire bytes

# Decode: read field 1
var buf = str_data(msg); var len = str_len(msg);
var field = 0; var wire = 0;
var pos = pb_read_tag(buf, 0, len, &field, &wire);   # field=1, wire=0
var v = 0; pos = pb_read_varint(buf, pos, len, &v);  # v = 150
```

## AGNOS System Libraries

The AGNOS components (agnostik, agnosys, …) are **downstream sibling
repos**, not bundled in cyrius's `lib/`. Consume them as named deps in
`cyrius.cyml` — the build tool resolves each picked module to a flat,
namespaced file `lib/{depname}_{basename}.cyr` (a file whose name already starts with the
dependency's name keeps it; see *Build Tool & Dependencies* above;
there is no `lib/{depname}/` subdirectory form):

```
# cyrius.cyml
[deps.agnostik]
path = "../agnostik"
modules = ["src/error.cyr", "src/types.cyr", "src/security.cyr",
           "src/agent.cyr", "src/audit.cyr", "src/config.cyr"]

[deps.agnosys]
path = "../agnosys"
modules = ["src/syscall.cyr"]
```

Resolution produces, e.g., `lib/agnostik_error.cyr` (error codes,
`err_is_retriable`, `err_print`), `lib/agnostik_types.cyr` (agent/status
enums), `lib/agnostik_security.cyr` (Permission bitmask, Role,
SecurityContext), plus the agent/audit/config structs, and
`lib/agnosys_syscall.cyr` (syscall numbers + wrappers). The build tool
auto-prepends the resolved includes; source files only reference their own
project includes.

<!-- STALE: the former kybernet init-system block here (console / signals /
     reaper / privdrop / mount / cgroup / eventloop) referenced modules that
     no longer exist in ../kybernet/src (now only bench/main/test.cyr).
     Removed pending a human decision on whether kybernet still exposes an
     includable init-system surface to re-document. -->

## Inline Assembly

```cyrius
fn io_outb(port, val) {
    var p = port;
    var v = val;
    asm { 0xBA; 0xF8; 0x03; }    # raw bytes: mov dx, 0x3F8
    asm { out dx, al; }            # mnemonic
}
```

**Stack layout** (critical for inline asm):
```
fn foo(a, b) {         # a at [rbp-0x08], b at [rbp-0x10]
    var x = 1;         # x at [rbp-0x18]
    var y = 2;         # y at [rbp-0x20]
    asm { ... }        # rax/rcx may hold temp values
}
```

**Warning**: `asm` writing to `[rbp-0x08]` clobbers param `a`. If you need
asm access to specific memory, use globals or declare dummy locals to push
offsets past the params.

## Known Limitations

- A classic `for` step is ONE assignment — any assignment a statement takes, `=` or a compound
  operator (6.7.5) — ending at its `)` (6.7.8): not a call, not `i++`, not a comma list. Its
  destination resolves as the statement's does: `for (i = 0; i < 5; j = i + 1)` with `j` declared
  nowhere (or a fn's name) is `undefined variable 'j'`, and a closure's captured name is the
  capture refusal (`'j' is captured by value; ...`, 6.7.11) — before 6.7.9 it compiled and stored
  nothing, so the loop never advanced
- Exit codes truncated to 0-255 (Linux limitation)
- At most 1,048,576 globals, enum members and top-level arrays per compilation unit
  (the var table). The separate 4096 cap on deferred initializers is gone since 6.6.9
  — see **Global Initializers**
- Every builtin/intrinsic name plus the statement keywords is reserved and cannot be used
  as an identifier — `TOKNAME_BUILTIN` in `src/common/util.cyr` is the list (count it from
  there); see the reserved-word note under **Functions**. So, since 6.6.20, are the 11
  identifier-spelled intrinsics `sizeof`, `mulh64` and `fncall0`..`fncall8`, which that table
  does not hold.
- Closures (`|x| body`) support lexical capture by value (v6.3.8) — a body may
  reference enclosing locals, captured by value at construction, on every target (Windows PE
  since v6.4.26). A capturing closure is capped at five parameters (three on Windows) and its
  value is an opaque handle rather than an address. Capture by value is of an enclosing fn's
  locals: a closure written at top level captures nothing and reads top-level variables live
  (it sees a later assignment). See the **Closures** section.

## Gotchas

- **Dynamic loop bounds**: `for (i = 0; i < GLOBAL; ...)` re-evaluates each iteration
- **Operator overloading**: a struct operand over 8 bytes is passed by address (and copied on
  entry when the parameter is by value); one of 8 bytes or less is passed by value. An operand that is more than
  the struct's name is its own value: `q - rd(q)` passes what `rd` returns. ⚠ Through 6.8.4 it passed the address of
  `q`, the last name the operand reads, where the operator fn's second parameter is no struct, with no message
  (`tests/tcyr/crossos/struct_operator_operand_inner_name.tcyr`)
- **Enum constructors**: a BOXED payload variant (an `enum` without `: stack`) calls `alloc()` —
  init the heap first. The stdlib's `Ok` / `Err` / `Some` / `None` are `: stack` since v6.6.0 and
  allocate nothing

## Building

```sh
# Bootstrap from seed
sh bootstrap/bootstrap.sh

# Build a program
cyrius build src/main.cyr build/myapp

# Cross-compile for aarch64 or riscv64 Linux
cyrius build --aarch64 src/main.cyr build/myapp_arm
cyrius build --riscv64 src/main.cyr build/myapp_riscv

# Run tests
sh scripts/check.sh              # Full audit: self-host + heap + tests + lint
sh tests/gates/memory/heapmap.sh              # Heap map overlap detection

# Boot kernel
qemu-system-x86_64 -kernel build/kernel -serial stdio -display none
```

The seed, and everything that is built from it, is an x86_64 Linux program. On a machine that cannot start one,
`bootstrap/bootstrap.sh`, `cyriusly setup` and `scripts/install.sh --refresh-only` refuse in one line, build nothing and
name what works there: install a release (6.8.4; they ended in `Exec format error`, bootstrap.sh with an empty
`build/cybs` left). They start the seed to find out, so a machine with an x86_64 emulator builds as an x86_64 one does. The
installed compiler builds the checkout's own compiler for that machine:

```sh
~/.cyrius/bin/cycc < src/main_riscv64.cyr > cycc.new      # riscv64 Linux; which source is whose: see `self` and `soak` above
```

### Executable size and W^X

A Linux executable is W^X by default (v6.3.12): the code is one `R E` `PT_LOAD` and the data
another, `RW `, at a fresh 2 MB-aligned address; `CYRIUS_WX=0` opts out (one `RWE` segment). The
data segment's file offset is aligned to the target's `p_align`, and the bytes between the end of
the code and it are zeros outside both segments' file sizes. On x86_64 and riscv64 (`p_align` 4 KB)
that is under 4 KB: `syscall(60, 7);` builds to 4,520 B. On aarch64 `p_align` is 64 KB, so an aarch64 W^X
executable is at least ~64 KB (`syscall(60, 7);`: 65,960 B; 752 B with `CYRIUS_WX=0`) and its size
moves in 64 KB steps — a small code change that crosses a 64 KB boundary adds 64 KB to the file.
That is the price of exact W^X on 4, 16 and 64 KB-page arm64 kernels: the loader maps whole pages,
and only a 64 KB-aligned data offset keeps the code's last page and the data's first apart on all
three. It is kept (6.7.13's D45). To read how much code an aarch64 build gained, read the code
`LOAD`'s `FileSiz` (`readelf -l -W <bin> | grep LOAD`), not the file size.

The data segment's file part is the globals with a value and the strings; its `MemSiz` adds the
zero globals and a 4 KB tail (6.7.20: through 6.7.19 every global was in the file, so a
`var buf: u8[65536];` added 64 KiB to it — see *Where globals land* above). The section table names the three:
`.data`, `.rodata`, and `.bss` (NOBITS, past the file).

## Targeting Windows (PE) (v6.1.16+)

Cyrius compiles to Windows PE32+ (x86_64, win_amd64) from x86_64 Linux via the `--win`
cross-compilation flag (on Windows `--win` is the native target). `cyrius build --win` sets
`CYRIUS_TARGET_WIN=1` in the compiler's environment, routing platform-specific code paths
through Windows syscall reroutes (kernel32, ws2_32, shell32, dxgi and bcryptprimitives imports)
instead of POSIX syscalls; `#pe_import` adds an import from any DLL (below).

### Cross-Building for Windows

```sh
# Cross-compile a Windows PE32+ executable from x86_64 Linux
cyrius build --win src/main.cyr build/myapp.exe

# Or via the environment variable (useful in build scripts)
CYRIUS_TARGET_WIN=1 cycc < src/main.cyr > build/myapp.exe
```

The output is a valid PE32+ executable that runs on Windows x86_64; `--win` implies the
x86_64 instruction set. A CLI whose compiler has no PE emitter **refuses** `--win` by name, rc 1,
before anything compiles or is written: the aarch64 Linux CLI (6.7.13; through 6.7.12 it wrote an
aarch64 ELF named `.exe` and said OK at rc 0) and both macOS CLIs (6.7.14; through 6.7.13 they
wrote a Mach-O named `.exe` at rc 0 — neither Mach-O compiler read `CYRIUS_TARGET_WIN` then), and the
riscv64 Linux CLI (6.8.2):

```
error: --win is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build PE images on x86_64 Linux or Windows)
error: --win is not available from the macOS CLI: cycc emits Mach-O only (build PE images on x86_64 Linux or Windows)
```

ONE target selector per run: `--win`, `--agnos` (the agnos ring-3
userspace target), `--aarch64` (ARM64 cross-compile), `--riscv64` (riscv64 Linux, 6.8.2) and `--target=<v>` (`js`, `cx`, a bare-metal
triple) each select a different emit target, and since 6.7.12 two of them are refused by name
before anything resolves or compiles — `error: --win and --aarch64 select two emit targets; pass
one`, rc 1, no output — on every verb that takes the target block (`build`, `run`, `test`, …). The
consistent pairs are accepted and build exactly what the `--target` alone does:
`--aarch64 --target=aarch64-bare-metal-elf` (decision D20), and `--riscv64` with either riscv64
bare-metal target (6.8.4). Through 6.7.11 a combination silently kept one:
`--win --aarch64` built the aarch64 ELF, `--win --agnos` a PE matching neither, and
`--aarch64 --target=js` an aarch64 ELF named `.js` (its compiler read stdin, so on a terminal it
waited for ever).

`--win`, `--agnos` and a bare-metal target beat a format that the shell names (`CYRIUS_TARGET_AGNOS=1`,
`CYRIUS_MACHO=1`, `CYRIUS_TARGET_WIN=0`). On the Windows CLI that is so since 6.8.6: with `CYRIUS_TARGET_AGNOS=1` set
`cyrius.exe build --win` wrote an agnos ELF, rc 0, and `cyrius.exe capacity --win` measured one.

**The target you name is the one a verb compiles for and runs, or the verb says by name why not** (6.8.2). `package`
is the one exception:

| verb | with a target |
|---|---|
| `build` | makes its output, for every target |
| `check` | gives the verdict of the target's own compiler: `cycc_cx`'s for `--target=cx`, the TypeScript front end's for `--target=js` |
| `run`, `test`, `bench`, `fuzz`, `smoke`, `doctest`, `audit` | runs what it builds: `--aarch64` and `--riscv64` under qemu, `--win` through the system's wine entry, `--target=cx` in `cxvm`. Arguments, stdin, the exit code, the deadline and the report are the verb's own. cyrius has nothing that runs `--target=js`, `--agnos` or a bare-metal image, so there the verb is refused, with the `cyrius build` line that makes one |
| `capacity`, `distlib`, `publish`, `deps` | works for the target; `--target=js` compiles no cyrius and is refused |
| `soak`, `audit --internal` | is about this host: only a selector that names the host itself |
| `package` | takes `--aarch64`, `--riscv64`, `--win`, `--agnos` and a bare-metal `--target`, and builds for that target; it reads neither `--target=cx` nor `--target=js`, and builds for this host |
| every other verb | takes no target: `unknown option` |

```text
error: run: cyrius has nothing that runs what --target=js builds. To build it: cyrius build --target=js <file.ts> <out.js>
error: soak runs the compiler it builds, on this host, and --target=cx builds one for another target: run soak without it
error: run: prog.cyx is cx bytecode, and --aarch64 names another target: run it without that
error: fuzz: --poison has no redzones in a cx program (lib/poison.cyr): run fuzz without it, or for this host
```

Through 6.8.1 only `build` read `--target=cx` and `--target=js`: `cyrius run --target=cx a.cyr` ran a program of this
host, and `cyrius check --target=cx` gave `cycc`'s verdict. `run --agnos` and a bare-metal `run` started the image on
Linux, whose system calls have other numbers; `capacity` measured a compile for this host with `--win`, `--agnos` or a
bare-metal target too. `--target=cx` needs `cycc_cx` and `cxvm`: every release has both beside the CLI, a cyrius checkout
builds them on first use, and a missing one is named before anything is compiled.

A name that is no target stops the command and lists the ones there are; another word for one is told the option that is
meant (`--target=aarch64`, `--target=win`, `--target=CX`, `--cx`):

```text
error: cyrius build: unknown --target 'aarch64'
  for that target pass --aarch64
  the targets are --aarch64, --riscv64, --win, --agnos, --target=cx, --target=js, --target=x86_64-bare-metal-elf, --target=aarch64-bare-metal-elf, --target=riscv64-bare-metal-elf and --target=riscv64-bare-metal-bin
```

The compiler takes ONE output format from its own environment by the same rule. `CYRIUS_TARGET_WIN=1`
(and `CYRIUS_TARGET_EFI=1`: the two together are one UEFI PE), `CYRIUS_MACHO=1` and
`CYRIUS_TARGET_AGNOS=1` name three formats, and since 6.7.21 two of them named at once are refused
before the compile, by `cycc` and `cycc.exe` alike — rc 1, no output, one line naming them:

```
error: CYRIUS_TARGET_WIN=1 and CYRIUS_MACHO=1 select two emit targets; set one
error: CYRIUS_TARGET_EFI=1 and CYRIUS_TARGET_AGNOS=1 select two emit targets; set one
```

`CYRIUS_TARGET_WIN=0` names no format (on `cycc.exe` it selects the ELF), so it pairs with any of
them. Through 6.7.20 a pair built rc 0 from three precedences — the target predefine PE first, the
writer Mach-O first, each codegen flag on its own: `CYRIUS_TARGET_WIN=1 CYRIUS_MACHO=1` wrote a
Mach-O compiled from the stdlib's Windows arms with Win64 codegen (it faulted on macOS), and
`CYRIUS_TARGET_AGNOS=1` beside a PE or Mach-O format put the agnos codegen arms into that image.

The macOS compilers, run directly, have one format each — fixed: the x86_64 Mach-O on an Intel
Mac, the arm64 Mach-O on Apple Silicon — and each answers a foreign format knob as its cross twin
answers it. The x86_64 one is `CYRIUS_MACHO=1 cycc`, so since 6.7.21 (a42) it refuses what that
refuses, before the compile, rc 1, no output: a PE or agnos knob is the second format beside its
own, named as `the x86_64 Mach-O output` (never a `CYRIUS_MACHO=1` nobody set), and
`CYRIUS_MACHO_ARM=1` asks for an arm64 emitter the x86 backend does not have:

```text
error: the x86_64 Mach-O output and CYRIUS_TARGET_WIN=1 select two emit targets; set one
error: the x86_64 Mach-O output, CYRIUS_TARGET_EFI=1 and CYRIUS_TARGET_AGNOS=1 select three emit targets; set one
error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend; this is the x86_64 macOS cycc (x86_64 Mach-O only). Use cycc on an Apple Silicon Mac, or cycc_aarch64 on Linux.
```

Through 6.7.20 it read none of them and wrote its plain x86_64 Mach-O, rc 0, without a word. The
arm64 one is `CYRIUS_MACHO_ARM=1 cycc_aarch64`, so it refuses what an aarch64 compiler refuses (the
next paragraph), naming itself. On either Mac, `CYRIUS_TARGET_WIN=0` (and any `=0`) names no
format, and the knob that selects the compiler's own format (`CYRIUS_MACHO`, `CYRIUS_MACHO_ARM`)
changes nothing. The macOS CLIs never set these (they refuse `--win` and `--agnos` themselves), but
`cyrius build` hands its compiler the shell's environment: a foreign format knob exported there now
stops a build on either Mac with the line, rc 1 — unset it.

The aarch64 compilers — `cycc_aarch64` (the cross compiler on x86_64 Linux), the native aarch64
Linux `cycc` and the arm64 macOS `cycc` — have no emitter for a PE (`CYRIUS_TARGET_WIN=1`,
`CYRIUS_TARGET_EFI=1`), an x86_64 Mach-O (`CYRIUS_MACHO=1`) or an agnos image
(`CYRIUS_TARGET_AGNOS=1`), so since 6.7.21 (a43) each refuses those knobs before the compile, rc 1,
no output — the mirror of `cycc`'s `CYRIUS_MACHO_ARM=1` refusal. One line, naming the first knob set
in the order `cycc` names them (`CYRIUS_TARGET_EFI=1` over `CYRIUS_TARGET_WIN=1`, then
`CYRIUS_MACHO=1`, then `CYRIUS_TARGET_AGNOS=1`) and, on the native compilers, the compiler:

```text
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64.
error: CYRIUS_TARGET_EFI=1 requires the x86_64 backend; this is the native aarch64-Linux cycc (aarch64 ELF only). Use cycc on x86_64 Linux.
error: CYRIUS_MACHO=1 requires the x86_64 backend; this is the arm64 macOS cycc (arm64 Mach-O only). Use cycc on x86_64 Linux.
```

Through 6.7.20 each read none of them and wrote its plain aarch64 image (an ELF, or the arm64
Mach-O), rc 0, without a word. `CYRIUS_MACHO_ARM=1` stays `cycc_aarch64`'s own format; the native
aarch64 Linux compiler refuses it first, by name: it has no Mach-O emitter. That compiler is the
`cycc` of an aarch64 Linux install since 6.8.5. Through 6.8.4 the release held `cycc_aarch64`'s own
source built for ARM, which wrote the Mach-O: build one on x86_64 Linux or on a Mac. Any `=0` names no
format; `--version` and the TypeScript modes still answer. The aarch64 Linux CLI never sets these
(it refuses `--win` and `--agnos` itself), and `cyrius distlib` drops them from the environment of
its per-target compiles; a knob exported in the shell now stops a direct run, a `cyrius build` on
ARM, or a `cyrius build --aarch64` on x86_64 Linux (that CLI hands `cycc_aarch64` the shell's
environment, knobs included) with the line — unset it. Each refuses `CYRIUS_FAE=1` too, after those (6.8.6): it asks for
[agnos's own format](#fae-agnoss-own-program-format-686).

`cycc_riscv64` (6.8.1) writes riscv64 ELF, and refuses the same knobs before the compile, rc 1, no output, naming the
first one set, `CYRIUS_MACHO_ARM=1` before the others and `CYRIUS_FAE=1` (6.8.6) after them:

```text
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend; this compiler writes riscv64 ELF only. Use cycc.
error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend; this compiler writes riscv64 ELF only. Use cycc_aarch64.
```

`CYRIUS_KERNEL=1` gives a kernel image since 6.8.4 ([A riscv64 kernel image](#a-riscv64-kernel-image-684)); through 6.8.3
it was refused by name.

PIE names an ELF output, so it is refused beside a PE by the same rule (6.7.21's a39):
`CYRIUS_PIE=1` or `--pie` with `CYRIUS_TARGET_WIN=1` or `CYRIUS_TARGET_EFI=1` — or on `cycc.exe`
with no format named, its default PE — stops before the compile, rc 1, no output, one line naming
both (a `kernel;` source and `CYRIUS_KERNEL=1` are no exception):

```
error: CYRIUS_TARGET_WIN=1 and CYRIUS_PIE=1 select two emit targets (PIE names an ELF output; a PE has no position-independent mode); set one
error: the default PE output and --pie select two emit targets (PIE names an ELF output; a PE has no position-independent mode); set one
```

Through 6.7.20 `CYRIUS_TARGET_WIN=1 cycc` with PIE wrote, rc 0, a PE from the position-independent
codegen that faulted at load, writing into its own image (0xC0000005 on Windows). `cycc.exe` ignored
the knob there and wrote the plain PE. PIE beside `CYRIUS_MACHO=1` or `CYRIUS_TARGET_AGNOS=1`, and
`cycc.exe`'s ELF mode (`CYRIUS_TARGET_WIN=0`), still build.

The cx compiler (`cycc_cx`) writes cx bytecode alone — a `.cyx`, which `cxvm` runs — so since 6.7.21
(a44) it answers every output knob another compiler reads. The three that shape a kernel image only
leave the `.cyx` alone (below); the eight that name a format or mode it cannot write are refused,
before the compile, rc 1, no output, one line naming the first set in `cycc`'s order:
`CYRIUS_MACHO_ARM=1` (`cycc`'s line), the x86-only formats (`CYRIUS_TARGET_EFI=1` over
`CYRIUS_TARGET_WIN=1`, then `CYRIUS_MACHO=1`, then `CYRIUS_TARGET_AGNOS=1`: the aarch64 compilers'
line), PIE (`CYRIUS_PIE=1`, or `--pie`: PIE names an ELF output, as beside a PE), then
`CYRIUS_KERNEL=1` (the line a `kernel;` source gets), and `CYRIUS_FAE=1` last (6.8.6):

```text
error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx.
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx.
error: the cx bytecode output and CYRIUS_PIE=1 select two emit targets (PIE names an ELF output, and a .cyx is none); set one
error: `kernel;` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)
error: CYRIUS_FAE=1 writes agnos's own format: it needs CYRIUS_TARGET_AGNOS=1
```

Through 6.7.20 it read none of them and wrote its plain `.cyx`, rc 0, without a word. Any `=0` names
nothing; `CYRIUS_ELF64_KERNEL`, `CYRIUS_KERNEL_BASE` and `CYRIUS_KERNEL_FLAT` shape a kernel image only, which cx refuses,
so alone they leave the `.cyx` as `cycc` leaves its image; `--version` still answers
(`--syntax-only` does not escape the refusal, as on `cycc`). Every build of `cycc_cx` answers alike
— on Linux, as a PE (`CYRIUS_TARGET_WIN=1 cycc < src/main_cx.cyr`), on a Mac, for agnos: the knobs
are the running compiler's environment, never the `CYRIUS_TARGET_*` that chose how it was built.
`cyrius build --target=cx` hands it the shell's environment, so a knob exported there now stops the
build with the line — unset it — and, since 6.7.21, the flags it hands `cycc`: `--pie` (refused,
above), `--bounds` / `[build] bounds`, `--strict` / `[build] strict`, `--strict-pin`, and `dce` (on by default since
6.8.6; it does nothing on cx). Through 6.7.20 the cx compile passed none of them: each built the plain `.cyx`, rc 0.
It compiles the program `cyrius build` compiles for this host (6.8.2): includes beside the source file, `-D` and
`[build] defines`, `[build] modules`, `[embed]`, `CYRIUS_PKG_VERSION` and the `[deps]` includes. Through 6.8.1
`cycc_cx` got the bare file, so a `-D` was dropped and the rest was undefined. A project whose `[deps] stdlib` names a
module cx cannot compile (`tls`, `sigil` and `sandhi`, `ws_server` and `yantra`, which include them, and `ganita`, whose float functions cx does not
have) builds for cx with `--no-deps`, and its source includes what it uses.
Since 6.7.21 every compiler reads every output knob any of them reads (the census row of
`tests/gates/toolchain/fork_flag_parity.sh`), exempt only where its answer needs no read: its own
fixed format, a kernel-image knob where kernel images are refused or ELF64 always, or `CYRIUS_KERNEL_FLAT`, which takes
the ELF off a riscv64 kernel image: an x86_64 or aarch64 one has no such form and stays an ELF.

### Conditional Compilation

Use the `#ifdef CYRIUS_TARGET_WIN` preprocessor guard to write cross-platform
code. The compiler defines exactly one of `CYRIUS_TARGET_LINUX`, `CYRIUS_TARGET_WIN`,
`CYRIUS_TARGET_MACOS`, `CYRIUS_TARGET_AGNOS` or `CYRIUS_TARGET_CX` per build (a UEFI
image, `CYRIUS_TARGET_EFI=1`, is a PE build: it gets `CYRIUS_TARGET_WIN` plus
`CYRIUS_TARGET_EFI`). The target named is the one the image is for, whichever host compiles it:
the Windows-hosted compiler (`cycc.exe`, PE by default) run with `CYRIUS_TARGET_WIN=0` writes a
Linux ELF and defines `CYRIUS_TARGET_LINUX`, with `CYRIUS_MACHO=1` an x86_64 Mach-O with
`CYRIUS_TARGET_MACOS`, and with `CYRIUS_TARGET_AGNOS=1` an agnos ELF with `CYRIUS_TARGET_AGNOS` (a
format named alone picks it, as on `cycc`; two named at once are refused, above) — the image
`cycc` writes for that target, byte for byte (6.7.21; through 6.7.20 it defined `CYRIUS_TARGET_WIN`
in every mode, so its ELF took the stdlib's Windows arms, where `getenv` answered unset, and its
Mach-O faulted; it ignored `CYRIUS_TARGET_AGNOS` and wrote a Linux ELF).
⚠ Before v6.6.6 the cx driver predefined none of them, so every
per-target `#ifdef` arm in the stdlib matched nothing on cx (`include "lib/assert.cyr"` did
not compile for cx at all).

```cyrius
#ifdef CYRIUS_TARGET_WIN
    # Windows-only code: use lib/args_win.cyr, lib/process_win.cyr, etc.
    include "lib/process.cyr"  # dispatches to process_win.cyr internally
#else
    # POSIX code (Linux / macOS)
    include "lib/process.cyr"  # dispatches to posix process.cyr
#endif
```

The build tool auto-resolves Windows-specific variants from `lib/`:
- `lib/fs_win.cyr` — directory enumeration (replaces getdents64)
- `lib/args_win.cyr` — command-line parsing (GetCommandLineW + CommandLineToArgvW)
- `lib/process_win.cyr` — process creation (CreateProcessW)
- `lib/thread_win.cyr` — preemptive threading (CreateThread; the channel's lock is an SRWLOCK)
- `lib/sync_windows.cyr` — the mutex: the 3-state cell parked on kernelbase's WaitOnAddress (6.7.21)
- `lib/syscalls_windows.cyr` — kernel32 syscall numbers (0xF0xx reroutes)

Consumer code includes `lib/io.cyr`, `lib/args.cyr`, `lib/process.cyr`, and
`lib/thread.cyr` normally — the dispatcher (the parent module) selects the
platform variant at compile time, so sources stay target-agnostic.

### What Works on Windows PE (v6.1.16–v6.1.18)

**Process Control**
- `run(cmd, arg1, arg2)` — spawn a process and wait for exit → `Result(exit_code)`
- `run_capture(cmd, arg1, arg2, buf, buflen)` — capture stdout/stderr → `Result(bytes)`
- `spawn(cmd, arg1, arg2)` → `Result(handle)` — background process
- `wait_pid(handle)` → `Result(exit_code)` — join spawned process
- `exec_vec(args)`, `exec_capture(args, buf, buflen)`, `exec_env(args, env)` — vec-based forms
- `exec_capture_status(args, buf, buflen, st)` — capture plus the child's exit code in `st[0]` (6.6.7)
- `exec_feed(args, data, n, err_buf, err_cap, err_len_out, st)` — `data[0..n)` on the child's stdin, its stderr kept
  (6.7.22; every target but cx, where it is -1)
- `exec_vec_str(args)`, `exec_capture_str(args, buf, buflen)`, `exec_env_str(args, env)` — Str fat-pointer forms
- `path_which(name)` / `path_which_in(path_env, name)` — the program a bare name runs, looked up on `PATH` (6.7.20;
  every target): `<dir>\<name>.exe` in each absolute `;` entry, or `<name>` as given when it ends in `.exe`; never a
  `.bat` / `.cmd`. Hand that path to the exec verbs rather than a bare name, which CreateProcessW searches for in
  this program's directory and the current directory before PATH

All reroute to `CreateProcessW`, which takes ONE UTF-16LE command line that the child
splits again (a cyrius child with the real `CommandLineToArgvW`, `lib/args_win.cyr`). Each
argv element — of a vec verb, of `run` / `run_capture` / `spawn`'s `cmd, arg1, arg2`, and of
`async_spawn_process` / `async_run_process`'s argv — is written so that split gives it back
as ONE argument, byte for byte, as `execve` passes it on every other target (6.7.19's a12;
until then the elements were joined with spaces and quoted none, so `"a b"` reached the child
as two arguments and `""` as none). An element that is non-empty and holds no space, tab, LF,
VT or `"` goes as is; any other is quoted, each `"` escaped as `\"` and a run of backslashes
before a `"` or before the closing quote doubled. Argument 0 (the program) is quoted when it
is empty or holds whitespace and is never escaped: a `"` in it cannot be written (no Windows
file name holds one), so the verb refuses it by name and reports that nothing ran (-1,
`Err(1)`), as it does a line past Windows' 32,767 characters, its NUL included, and a line
the heap cannot hold (`error: out of memory for a Windows command line`). The line is
UTF-16 and an element is UTF-8: a well-formed UTF-8 sequence is written as its character (a
surrogate pair past U+FFFF), as the path reroutes write a path (6.6.11), so `café` reaches the
child as `café`; a byte that begins no well-formed sequence (a stray continuation byte, an
overlong or surrogate form) has no UTF-16 form and is written as its Latin-1 character, so the
child reads it as that character's UTF-8 (6.7.19 — every byte was zero-extended that way, so any
non-ASCII argument arrived re-encoded). A `cmd /s /c` line (`exec_cmd`) carries UTF-8 the same
way, and so does the environment block `exec_env`, `exec_env_str`, `async_spawn_process` and
`async_run_process` hand the child, name and value (6.7.19's a13 — it zero-extended every byte, so
`café 日` reached a cyrius child's `getenv` as 9 bytes): the child's `getenv` reads a well-formed
value back byte for byte.
⚠ `cmd.exe` does not split its line that way — `\"` is no escape to it — so an element
holding a `"` reaches `cmd.exe /c` escaped. Hand cmd a line with `exec_cmd(line)`, or pass
its words as elements none of which holds a `"`.

**Threading & Synchronization**
- `thread_create(fp, arg)` → thread handle (CreateThread)
- `thread_join(handle)` → 0 once the thread has ended; -1 for a null handle, and for one that cannot be
  waited on (closed already): the thread may still run, and the handle is left open (6.8.3)
- `thread_create_detached(fp, arg)` → fire-and-forget; no handle to join or leak (v6.5.8)
- `thread_is_done(handle)` → 1 once the worker has exited. ⚠ Valid only **before**
  `thread_join` — join consumes the handle, and on Windows `CloseHandle()`s it
- `gettid()` → current thread id (GetCurrentThreadId)
- `mutex_new()`, `mutex_lock(m)`, `mutex_trylock(m)`, `mutex_timedlock(m, deadline_ns)`,
  `mutex_unlock(m)` — the 8-byte 3-state cell of lib/sync.cyr, parked on kernelbase's
  WaitOnAddress (6.7.21; an SRWLOCK through 6.7.20, which could not wait with a deadline).
  `mutex_trylock` answers 1 when it took the lock and 0 when it is held; `mutex_timedlock`
  answers 1 when taken and 0 when `deadline_ns` (absolute, on `clock_now_ns`) passed first — the
  same contract on every target
- `chan_new(cap)`, `chan_send(ch, val)`, `chan_recv(ch)`, `chan_try_recv(ch)`,
  `chan_try_send(ch, val)`, `chan_close(ch)` — thread-safe FIFO ring
- `chan_free(ch)` — release a channel no thread is using any more: join its threads first
  (6.7.22, every target). `alloc_reset()` and `alloc_pop()` do not release one

Mutexes are preemptive-safe (block contending threads). Since 6.6.16 the channel
blocks exactly as on Linux (`CHAN_BLOCKING = 1`): `chan_recv` waits for a value and
`chan_send` waits for room, each waiter parked on an I/O completion port taken from a
small process-wide pool (no kernel handle is held per channel).

**Command-Line Arguments & Environment**
- `args_init()` — parse GetCommandLineW via the real CommandLineToArgvW; the blob's
  length, or -5 / -12 when the command line cannot be read (6.7.12)
- `argc()`, `argv(n)` — access parsed arguments (byte-identical to POSIX form)
- Environment variables (`getenv`) read the parent's block on entry

Full Unicode paths are supported; see *Limitations* below.

**File I/O**
- `file_open(path, flags, mode)` → fd
- `file_read(fd, buf, len)` → bytes read
- `file_write(fd, buf, len)` → bytes written
- `file_close(fd)` — handle must be closed
- `file_read_all(path, buf, buflen)` → bytes (wrapper)

Opening files routes to Windows' `CreateFileW`; reading/writing use the real
`ReadFile`/`WriteFile` (via 0xF001/0xF002 PE reroutes and the POSIX syscall
interface dispatching them). Paths are widened from UTF-8 to UTF-16LE at call time.

A failure answers a **negative errno**, as on Linux (6.7.14): when `CreateFileW`, `ReadFile`,
`WriteFile` or `SetFilePointerEx` fails, the reroute reads `GetLastError` and maps it through one
table — `ERROR_FILE_NOT_FOUND` / `ERROR_PATH_NOT_FOUND` -2 (so `file_open_r` says `IoNotFound`),
`ERROR_ACCESS_DENIED` / sharing and lock violations -13, `ERROR_INVALID_HANDLE` -9,
`ERROR_FILE_EXISTS` -17, `ERROR_INVALID_PARAMETER` / `ERROR_NEGATIVE_SEEK` -22, a closed pipe -32,
a full disk -28, a name too long -36, a move to another volume -18 (`ERROR_NOT_SAME_DEVICE`, 6.7.17),
a symlink loop on the path or a chain past 63 links -40 (`ERROR_CANT_RESOLVE_FILENAME`, 6.7.20: an
open, mkdir, unlink, rmdir or rename through one answered -1; Linux answers -40 past 40 links);
a code with no POSIX peer is -1. A read that reaches the
end is 0, and so is a read from a pipe whose writer closed (`ERROR_BROKEN_PIPE`), which is how a
piped stdin ends. Before 6.7.14 a failed read answered 0 — end of file — a failed write 0 bytes
written, a failed seek 0 (a seek to the start, while the file pointer did not move), and every
failed open -1. A close (`CloseHandle`) answers 0, or -errno through the same table (6.7.15);
before 6.7.15 it answered CloseHandle's BOOL — 1 closed, 0 failed — so a `sys_close(..) < 0` test
never fired and `file_close_r` was never `Err`.

| Call that fails | Linux | Windows before 6.7.14 | Windows 6.7.14+ |
|---|---|---|---|
| `file_read(-999, buf, 16)` | -9 | 0 (end of file) | -9 |
| `file_write(-999, "abcd", 4)` | -9 | 0 | -9 |
| `file_open("missing", O_RDONLY, 0)` | -2 | -1 | -2 |
| `xlseek(fd, -1, SEEK_SET)` | -22 | 0 | -22 |
| `sys_close(-999)` | -9 | 0 (a good close: 1) | 0 (a good close: 1); -9 since 6.7.15 (a good close: 0) |
| `sys_close(-1)`, `sys_close(-2)` | -9 | 0 | 0; -9 since 6.7.16 |
| `sys_close(h + 3)` (an fd never opened, beside the open `h`) | -9 | 0, and `h` is closed | 0, and `h` is closed; -9 since 6.7.16 |
| `sys_write` / `sys_read` / `xlseek` / `xfsync` / `sys_ftruncate` of `h + 1` … `h + 3` | -9 | acts on `h` | acts on `h`; -9 since 6.7.16 |
| `sys_mkdir(dir)` of an existing directory | -17 | -1 | -1; -17 since 6.7.16 |
| `sys_rmdir(dir)` of a non-empty directory | -39 (-66 macOS) | -1 | -1; -39 since 6.7.16 |
| `sys_unlink` / `sys_rmdir` of a missing path | -2 | -1 | -1; -2 since 6.7.16 |
| `sys_ftruncate` of a pipe, the null device (`NUL`) or a read-only fd | -22 (macOS: 0 for `/dev/null`) | -1 | -1; -22 since 6.7.16 |
| `sys_ftruncate(-999, n)` (not a descriptor) | -9 | -1 | -1; -9 since 6.7.16 |
| `sys_truncate("missing", n)` | -2 | -1 | -1; -2 since 6.7.16 |
| `file_rename("missing", "x")`, or into a missing directory | -2 | -1 | -1; -2 since 6.7.16 |
| `xsymlink(t, "missing_dir/l")` | -2 | -1 | -1; -2 since 6.7.16 |
| `xsymlink(t, l)` over an existing `l` | -17 | -1 | -1; -17 since 6.7.16 |
| a NULL path to `sys_open` / `sys_truncate` / `sys_mkdir` / `sys_unlink` / `sys_rmdir` / `sys_rename` / `xsymlink` / `xunlink` / `xrmdir` | -14 | -1 (`xsymlink`: a fault) | -1 (`xsymlink`: a fault); -14 since 6.7.20 |
| `xsymlink("", l)` (an empty target) | -2 (macOS: 0, the link is made) | -1 (wine: 0, the link is made) | -1 (wine: 0); -2 since 6.7.20 |
| an empty path to `sys_open` / `sys_truncate` / `sys_mkdir` / `sys_unlink` / `sys_rmdir` / `sys_rename` (either name) / `xunlink` / `xrmdir`, or as `xsymlink`'s link name | -2 | -1 | -1; -2 since 6.7.20 |
| `sys_rename("", NULL)`, `xsymlink("", NULL)` (the first name's error answers first, as Linux reads them) | -2 (macOS `xsymlink`: -14 — Darwin takes the empty target and reads the link name) | -1 (`xsymlink`: a fault) | -1 (`xsymlink`: a fault); -2 since 6.7.20 |
| `xsymlink(t, dir)` over an existing directory | -17 | -1 | -1; -13 since 6.7.16 (wine -17); -17 since 6.7.20 |
| `xfsync(fd)` of a closed fd | -9 | -1 | -1; -9 since 6.7.16 |
| `sys_unlink` / `xunlink` of a directory | -21 (-1 macOS: `EPERM`) | -1 | -1; -21 since 6.7.16 |
| `sys_unlink` / `xunlink` of a link to a directory (a junction too) | 0, and the directory is left alone | -1 | -1; -21 since 6.7.16; 0 since 6.8.7 |
| `sys_truncate(dir, n)` | -21 | -1 | -1; -21 since 6.7.16 |
| `file_open(dir, O_WRONLY, 0)` | -21 | -1 | -13; -21 since 6.7.16 |
| `file_rename` / `sys_rename` of a directory onto an existing file | -20 (the file kept) | 0, and the file is gone | 0, and the file is gone; -20 since 6.7.17 (the file kept) |
| `file_rename` / `sys_rename` of a file onto a directory | -21 | -1 | -1; -13 since 6.7.16; -21 since 6.7.17 |
| `file_rename` / `sys_rename` to another volume (the source kept) | -18 | -1 | -1; -18 since 6.7.17 |
| `file_open` / `xmkdir` / `xunlink` / `xrmdir` / `file_rename` through a symlink loop (`s -> s`, `s/x`) | -40 (-62 macOS) | -1 | -1; -40 since 6.7.20 |
| `xflock(fd, LOCK_EX)` of a closed fd, `xflock(-4, LOCK_EX)` | -9 | -1 | -1; -9 since 6.7.17 |
| `xflock(h + 1, 3)` (a bad op on an fd never opened, beside the open `h`) | -22 (macOS: -9; -22 since 6.7.17) | -1; -22 since 6.7.12 | -22; -9 since 6.7.16; -22 since 6.7.17 |
| `xflock(fd, 32)`, `xflock(-1, 32)` (`LOCK_MAND`); `xflock(fd, 0x100000002)` | -22 (0 before 6.7.17: ignored, or the low 32 bits locked) | -1; -22 since 6.7.12 | -22 |

A close of a NEGATIVE fd answers -9 without reaching `CloseHandle` (6.7.16): -1 and -2 are the
current-process and current-thread pseudo-handles, which `CloseHandle` "closes" with TRUE, so a
`sys_close(fd)` of a failed open's -1 read as a good close; `file_close_r(-1)` is `Err(IoBadFd)`.

An fd whose two low bits are set — `h + 1`, `h + 2`, `h + 3` beside an open `h` — answers -9 in a
close, read, write, seek, fsync / fdatasync and ftruncate, before any Win32 call (6.7.16), as Linux
answers an fd it never handed out. On Windows an fd above 2 IS the handle, and the NT kernel ignores
a handle value's two low bits, so until 6.7.16 such a value reached the Win32 call as the live `h`:
`sys_close(h + 3)` answered 0 and closed `h` (its own write and close then failed -9), a write to
`h + 1` landed in `h`'s file, a `sys_ftruncate(h + 2, n)` truncated it. Every handle cyrius hands
out as an fd above 2 — a file, a pipe, a socket, a console — is a multiple of 4, so no open
descriptor is refused; the negative values with a low bit set (-1 / -2 are the current-process /
-thread pseudo-handles) take the same -9. The socket and lock calls answer -9 for such an fd too
(Winsock resolves a `SOCKET` the same way — `sock_close(s + 3)` closed the socket `s`): every
`sock_*` verb, `sys_getsockname` / `sys_getpeername` / `sys_listen`, `fd_wait_ready`, `xflock`, the
native TLS transport and the async reactor's socket tasks; `win_handle_under` answers -1 for it,
its "cannot say" answer.

`mkdir`, `unlink` and `rmdir` (`sys_*` and `xmkdir` / `xunlink` / `xrmdir`: `CreateDirectoryW`,
`DeleteFileW`, `RemoveDirectoryW`), `sys_ftruncate` and `sys_truncate` answer a failure's errno
through the same table since 6.7.16 — an existing name -17 (`ERROR_ALREADY_EXISTS`), a non-empty
directory -39 (`ERROR_DIR_NOT_EMPTY`; macOS answers its own 66), a missing path -2, access denied
-13 — where each answered -1 for every failure. So do `file_rename` / `sys_rename` (`MoveFileExW`),
`xsymlink` / `sys_symlink` (`CreateSymbolicLinkW`) and `xfsync` / `sys_fsync` / `sys_fdatasync`
(`FlushFileBuffers`) since the same release (6.7.16's D94): a missing source or directory -2, an
existing link name -17 (an existing DIRECTORY too, since 6.7.20: real Windows refuses that link
`ERROR_ACCESS_DENIED`, so on its -13 the name is asked), a closed fd -9; a link refused by Windows
policy (no Developer Mode, not
elevated: `ERROR_PRIVILEGE_NOT_HELD`, which the table leaves -1) is still -1. A link's path errors
come before that policy check, so a non-elevated process reads the same -2 / -17 (`sys_symlink`
retries without `SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE` only when a Windows older than 10
1703 refuses the flag, -22). A DIRECTORY answers
-21 (`EISDIR`) to `sys_unlink` / `xunlink`, `sys_truncate` and an open for writing, as on Linux
(6.7.16's D95; macOS's unlink of a directory says `EPERM`, -1): `DeleteFileW` and `CreateFileW`
refuse one `ERROR_ACCESS_DENIED`, so on that -13 the name is asked (`GetFileAttributesW`), and a
refusal of anything else — a file another handle holds open without `FILE_SHARE_DELETE`, which
`DeleteFileW` refuses where Linux unlinks it — stays -13. A LINK to a directory is unlinked, as on
Linux (6.8.7; it was -21): to Windows it is a directory, so `RemoveDirectoryW` takes it away and
leaves what it names. A file a cyrius descriptor holds open
renames, is replaced and unlinks as on Linux since 6.7.21 (6.7.21's a12; each was -13): every open
passes `CreateFileW` a `dwShareMode` of 7 (`FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE`,
as Rust's std opens; it was 3), so a rename from the held file and its unlink answer 0 and the held
descriptor keeps reading the bytes it opened — real Windows removes the name at once (NTFS's POSIX
delete), wine keeps it until the last handle closes. Another process may now rename or delete a
file a cyrius program holds open, as on Linux. A rename onto a held file (`file_rename`,
`sys_rename`, `file_write_atomic`'s last step) is refused by `MoveFileExW` even then, so that -13
is retried once by handle with POSIX semantics (reroute 0xF051: `SetFileInformationByHandle`,
`FileRenameInfoEx`, `REPLACE_IF_EXISTS | POSIX_SEMANTICS`): Windows 10 1709+ on NTFS replaces the
name; a target held by a program that did not share delete, an older Windows, FAT / exFAT / SMB
and wine keep -13. A rename onto the other kind answers as Linux and macOS do since
6.7.17 (6.7.17's D35 / D36): a directory onto an existing file is -20 (`ENOTDIR`) and the file
keeps its bytes — `MoveFileExW`'s `MOVEFILE_REPLACE_EXISTING` let the directory replace it, and the
rename answered 0 — and a file onto a directory is -21 (`EISDIR`; it was -13). The target is asked
(`GetFileAttributesW`) just before a directory's move, so unlike Linux's refusal it is not atomic: a
file made at the target in that instant can still be replaced. A directory onto a directory stays
-13 (Windows cannot replace one; Linux answers 0 for an empty target, -39 for a full one), and so
does a file onto a file held open without share-delete (Linux replaces it). A rename to another volume
is -18 (`EXDEV`) and the source stays, as rename(2) answers (6.7.17's D96; it was -1): `MoveFileExW`
is not given `MOVEFILE_COPY_ALLOWED` and fails `ERROR_NOT_SAME_DEVICE`, which the table maps to -18 —
a caller that copies and deletes on -18 takes that branch on Windows too. `sys_ftruncate`
answers -22 for a descriptor it cannot truncate, as Linux does: a pipe or a console (the seek is
-29 there), a device such as `NUL` (`SetEndOfFile` fails it `ERROR_INVALID_FUNCTION`, which the table leaves -1; macOS truncates its
`/dev/null` as a no-op and answers 0), and one without write access — a read-only descriptor and,
on Windows only, an `O_APPEND` one (its handle has `FILE_APPEND_DATA` without `FILE_WRITE_DATA`;
Linux truncates it). `sys_truncate("NUL", n)` is -22 too, as `truncate` of `/dev/null` is on Linux
and macOS. A path Windows cannot store answers Darwin's errno, with no Win32 call made for it
(6.7.21's D4, the user, 2026-12-14; it answered -1, `EPERM`, until then): a name that is not valid
UTF-8 is -2 (`ENOENT`) to a lookup — `sys_open` without `O_CREAT`, `sys_access`, `sys_unlink` /
`xunlink`, `sys_rmdir` / `xrmdir`, `sys_truncate`, a rename's source — and -84 (`EILSEQ`) to a
create — `sys_mkdir`, an `O_CREAT` open, a rename's target, `xsymlink`'s link name and its target
(Linux makes such a name; Darwin refuses the creates with its own 92 and makes a link whose target
is invalid); a path whose full form passes 32,767 UTF-16 units is -36 (`ENAMETOOLONG`) to every
call — for a relative link target, its full form against the link's directory. A Windows host's
cxvm answers a cx guest the same values.

A close of fd 0 / 1 / 2 closes the std stream, as on Linux (6.7.16): `sys_close(2)` answers 0, the
std handle is closed and its slot cleared (`SetStdHandle(.., INVALID_HANDLE_VALUE)`), so a later
`file_write(2, ..)` answers -9 and a second `sys_close(2)` -9 — nothing written to fd 2 can land
in a file opened after the close. When another std slot holds the same handle (`run_capture` /
`exec_capture` start a child with ONE pipe as its stdout and stderr), the handle stays open for
that slot, as Linux keeps a file open while another descriptor refers to it: the child's
`sys_close(2)` leaves its stdout writing. Before 6.7.16 the fd went to `CloseHandle` as the handle
value 0 / 1 / 2: the close answered -9 (0 before 6.7.15) and the stream stayed open.
`sys_ftruncate(1, n)` of a redirected stdout truncates its file since the same release (it
answered -1).

A seek on fd 0 / 1 / 2 reaches the std stream, as `file_read` / `file_write` / `xfsync` on them
do (6.7.15 — the fd went to `SetFilePointerEx` as the handle value 0 / 1 / 2 and failed -9): with
stdin redirected from a file, `xlseek(0, 3, SEEK_SET)` is 3 and the next read starts there. A seek
on a PIPE or a console answers -29 (`ESPIPE`), as on Linux (6.7.16's D31; macOS answers it for a
pipe), so `xlseek(0, 0, SEEK_CUR) < 0` tells a piped stdin from a file on every target: the reroute
asks `GetFileType` first — `FILE_TYPE_PIPE` (a socket too), or `FILE_TYPE_CHAR` whose
`GetConsoleMode` succeeds — and never calls `SetFilePointerEx` for those. `NUL` is a character
device without a console mode and still seeks, as `/dev/null` does. Before 6.7.16 real Windows let
the seek succeed (it answered the asked offset and the stream did not move) and wine answered -1.

The POSIX flag word is decoded into CreateFileW's `dwDesiredAccess` /
`dwCreationDisposition` pair (v6.6.6 — before that only `O_CREAT` and `O_EXCL`
were read, so `O_TRUNC` silently did not truncate and `O_APPEND` silently
overwrote from offset 0):

| flags | Win32 |
|---|---|
| `O_RDONLY` / `O_WRONLY` / `O_RDWR` | `GENERIC_READ` / `GENERIC_WRITE` / both |
| `O_APPEND` | the write bit becomes `FILE_APPEND_DATA` — a real per-write append |
| `O_CREAT｜O_EXCL` | `CREATE_NEW` (fails if the file exists) |
| `O_CREAT｜O_TRUNC` | `CREATE_ALWAYS` |
| `O_TRUNC` alone | `TRUNCATE_EXISTING` |
| `O_CREAT` alone | `OPEN_ALWAYS` |
| neither | `OPEN_EXISTING` |

The two words are not independent: Win32 **refuses** `TRUNCATE_EXISTING` unless
`dwDesiredAccess` carries `GENERIC_WRITE` (`ERROR_INVALID_PARAMETER` — `FILE_WRITE_DATA`
and `FILE_APPEND_DATA` do *not* satisfy it), so the translation adds that bit whenever it
selects that disposition. Two residual divergences follow, both harmless in practice but
worth knowing: on Windows a handle from `O_RDONLY|O_TRUNC` can also be written (Linux
gives `EBADF`), and `O_TRUNC|O_APPEND` *without* `O_CREAT` writes at the file pointer
rather than at EOF (with `O_CREAT` the disposition is `CREATE_ALWAYS`, which needs no
extra access, so the real append survives).

`O_NOFOLLOW`, `O_DIRECTORY` and `O_CREAT|O_EXCL` have their POSIX meaning on Windows since
v6.6.9 — asserted by the same `tests/tcyr/crossos/open_flags_per_target.tcyr` rows on real
Windows, macOS and Linux (x86_64, aarch64 and riscv64):

| Flags | Linux | Windows (v6.6.9) |
|---|---|---|
| `O_CREAT\|O_EXCL` on a name that exists — even a **dangling** symlink | -17 | -17 (`file_open` was -1 before 6.7.14); the link's target is never created. A name that is a **directory**: -17 (`file_open` said -13 before 6.7.16 — `CreateFileW` says `ERROR_ACCESS_DENIED` there; `file_create_exclusive` -17 since 6.7.14) |
| write access, `O_CREAT` or `O_TRUNC` (no `O_NOFOLLOW` / `O_DIRECTORY`) on a directory | -21 | -21 (-13 before 6.7.16) |
| `O_NOFOLLOW` on a symlink or junction (to a file or a directory) | -40 (-62 macOS) | -40; the target is never opened or truncated |
| `O_NOFOLLOW` with write access, `O_CREAT` or `O_TRUNC`, on a directory | -21 | -21 |
| `O_NOFOLLOW` on any other reparse point (cloud placeholder, dedup) | — | opens the file normally (the reopen must be the same file) |
| `O_DIRECTORY` on a directory / a file | fd / -20 | handle / -20 |
| `O_DIRECTORY` with write access, `O_CREAT` or `O_TRUNC`, on a directory | -21 | -21 |
| `O_DIRECTORY\|O_NOFOLLOW` on a link to a directory | -20 | -20 (macOS too — the unfollowed link is not a directory) |

How: CreateFileW resolves a final reparse point for **every** disposition, so the attribute
word carries `FILE_FLAG_OPEN_REPARSE_POINT` for `O_NOFOLLOW` and for `CREATE_NEW` (which never
opens an existing object, so the flag only stops it following one), and
`FILE_FLAG_BACKUP_SEMANTICS` for `O_DIRECTORY`. `sys_open` then asks the **opened handle**
(`GetFileInformationByHandleEx`) what it is — no check-then-open window — and an
`O_NOFOLLOW|O_TRUNC` open is truncated only after that check. A junction or a link to a
directory is a directory object, which CreateFileW refuses before there is a handle to ask; a
failed `O_NOFOLLOW` open therefore asks the name why, with a read-only probe that never follows,
truncates or creates, and only the errno comes from it. The one reopen by name (a non-surrogate
reparse point, opened normally so its filter presents the file) is compared with the verified
handle by file id and refused if the name changed in between. The refusals live in `sys_open`,
which every stdlib open goes through; a raw `syscall(2, p, O_NOFOLLOW, 0)` still never follows
a link, but hands back the link's own handle instead of -40.

⚠ One divergence remains, fail-closed: a plain read-only `open()` of a directory (no `O_DIRECTORY`)
is -13 (-EACCES; -1 before 6.7.14) on Windows, where Linux returns a read fd.
`FILE_FLAG_BACKUP_SEMANTICS` is set **only** for `O_DIRECTORY` — set always, it would let `O_WRONLY`
open a directory. Under write access, `O_CREAT` or `O_TRUNC` a directory is -21 (`EISDIR`), as on
Linux, since 6.7.16 (6.7.16's D95): `CreateFileW` refuses it `ERROR_ACCESS_DENIED`, and on that -13
`sys_open` asks the name (`GetFileAttributesW`) — a directory is -21 (-17 under `O_CREAT|O_EXCL`),
anything else keeps -13. `file_exists`, a read-only open, asks a -13 once more with `O_DIRECTORY`, so
a directory exists on Windows as on Linux and macOS (6.7.21's a13; it answered 0 there, natively and
for a cx guest on a Windows host); a name the program may not open still reads as absent.

Before v6.6.9 all three flags were accepted and ignored: `O_CREAT|O_EXCL` over a dangling
symlink **created the symlink's target** (with or without `O_NOFOLLOW` — sigil's keyfile,
`file_create_exclusive`, the CLI's temp creates), `O_NOFOLLOW|O_TRUNC` on a link truncated the
file it named, and `O_DIRECTORY` refused a directory while opening a file. `is_symlink` was 0 for
everything, so `dir_walk` descended junctions. `xsymlink` (`CreateSymbolicLinkW`, needing
Developer Mode or an elevated process), `sys_ftruncate` and `sys_truncate` (`SetEndOfFile`) are
real on Windows since the same release.

**Durability** (v6.6.7)

`fsync` and `fdatasync` — `xfsync(fd)`, or a raw `syscall(74, fd)` / `syscall(75, fd)` — call
`FlushFileBuffers` on Windows; there is one flush for data and metadata, so both numbers do the
same thing. A number held in a `var` flushes too since v6.6.9 (before it, the runtime switch a
`var` number goes through did not carry 74/75 and returned -38 with no warning). A failure is its
negative errno through the Win32 table since 6.7.16 (a bad fd -9, a read-only one -13; -1 before).
`file_rename` passes
`MOVEFILE_WRITE_THROUGH`, so `file_write_atomic`'s write → flush → rename is durable as well as
atomic — except a rename onto a file another descriptor holds open: `MoveFileExW` refuses it, and
the by-handle retry that replaces the name (6.7.21's a12, above) has no write-through flag, so that
rename is atomic but not flushed when it returns.

`file_write_atomic` and `file_replace_atomic` read the flush's answer since 6.7.22: one that FAILED
(-EIO, -ENOSPC, a bad fd, any other error; agnos' -1) unlinks the temp, leaves the old file and is
the answer, where it was renamed over the good file and answered 0. One that is REFUSED, because the
filesystem has no flush, still writes: -EINVAL, -ENOTSUP / -EOPNOTSUPP, -ENOSYS, and on Windows
`ERROR_INVALID_FUNCTION` / `ERROR_NOT_SUPPORTED`, which `xfsync` itself answers -1.

Before v6.6.7 `xfsync` returned 0 on Windows **without flushing, for any fd** (even one that did not
exist), a raw 74/75 returned -38, and the rename was not write-through. Code that checked for
durability on Windows was told it had it.

> ⚠ One divergence from POSIX: Windows will not flush a handle opened **without write access**.
> `xfsync` of an `O_RDONLY` fd is 0 on Linux and macOS and **-13 on Windows** (`ERROR_ACCESS_DENIED`;
> -1 before 6.7.16). An `O_APPEND` handle
> (whose Windows access is `FILE_APPEND_DATA`, not `GENERIC_WRITE`) is expected to flush — the NT
> flush accepts either write right — and `tests/tcyr/crossos/fsync_flushes.tcyr` checks exactly
> that, and the `O_RDONLY` refusal, on real Windows at every release.

**Directory Enumeration** (v6.1.18+)
- `dir_list(path)` → `vec` of `Str` filenames
- `is_dir(path)` → 1 (directory) or 0 (not found / file)
- `dir_walk(path, results)` — recursive enumeration (appends file paths to the `results` vec). Each
  entry's type comes from the listing itself on every target (6.7.22; it was asked of the filesystem
  again, up to three calls an entry). A directory the walk cannot open, one under a parent that may be
  read but not searched included, is never listed as a file: `dir_walk_checked` names it

These reroute to `FindFirstFileW`, `FindNextFileW`, `FindClose` (0xF016–0xF018),
and `GetFileAttributesW` (0xF019) on Windows. Since 6.6.12 the path goes to the
reroute as UTF-8 and is widened the way `open`/`mkdir` widen theirs: invalid UTF-8
is refused, and a path of 248 units or more is made absolute and `\\?\`-prefixed,
so `is_dir`, `dir_list`, `is_symlink`, `sys_access` and `xmkdir_p` work on long
paths too. Results come back as UTF-8 Str. A listing that fails part-way is an
error, not a short directory: after `FindNextFileW` returns 0 the lister reads
`GetLastError` (0xF04B) and only `ERROR_NO_MORE_FILES` ends it. `dir_list_into`
(the caller-owned-buffer lister) has a Windows arm as well, with the same
-1/-2/-3/-4 contract.

**Environment**
- `getenv(name)` → pointer to a heap copy of the value, or 0 when `name` is not set (or the copy
  could not be allocated). A set and empty variable answers `""` (a pointer to a NUL) on every
  target, and a value is read whole whatever its length (6.7.19: on Windows the empty value
  answered 0, as an unset name does, and a value of 4,096 bytes or more was refused as unset). On
  Linux and macOS the environment is the `envp` the kernel placed on the process's initial stack
  (Linux since 6.7.21, through the anchor described under *Example: Cross-Platform Argument
  Parsing*: no `/proc`, no descriptor, so a chroot without `/proc` and a process with no free fd see
  their environment — before, every name read as unset there), every entry of it: macOS's reader
  stopped after 4,097 entries before 6.7.21, so in a larger environment every later variable read as
  unset. An `object;` program linked by cyrld reads it there too (its `_start` stores the anchor).
  Where no landing ran (a `shared;` / `object;` image loaded by a foreign host, and a `kernel;`
  image) Linux reads `/proc/self/environ`. The
  environment is read once and kept for the life of the process, off the heap: `alloc_reset()`
  does not disturb it (6.7.19; cx and agnos, which have no mapping, keep `env_block`'s block on their
  heap and read it again after a reset, and cx's `getenv` asks cxvm for each name, 6.7.20). Windows keeps no
  copy: each call asks the system for the one name, so a variable the process set since
  (`SetEnvironmentVariableW`) is seen.
- `env_block(lenp)` → 0, storing a length of 0 (6.7.16): Windows has no environment block in
  the stdlib, since `getenv` asks per name. On Linux, macOS and agnos (6.8.7; it answered 0 on
  agnos, where `getenv` found each name) it answers the whole environment `getenv` reads,
  NUL-terminated `NAME=value` entries, its length stored at `lenp` — what a program building a
  child's envp reads instead of `/proc/self/environ`, which macOS and agnos lack.
  `lib/process.cyr`'s `exec_cmd` (and so the compiled `cyriusly`) builds its child's environment
  from it since 6.7.16: it read `/proc/self/environ` itself, once and at most 65,535 bytes, so on
  macOS the child ran with an empty environment and on Linux every variable past the cut was lost.
- A **cx** guest sees the environment cxvm serves: cxvm's own, on every host (6.7.20's D16).
  `env_block` answers it as the host holds it — on a Windows host as UTF-8, without the `=C:`
  entries that record each drive's working directory — and `getenv` looks a name up as the host
  does, so on Windows `getenv("PATH")` finds `Path` (the block holds it as `Path=`). Until 6.7.20 a
  guest read `/proc/self/environ` through cxvm, so on a macOS or Windows host every variable read as
  unset, and a Windows host opened `\proc\self\environ` on the current drive, which any local user
  can create. cxvm now answers a guest path naming `/proc` -2 on every host but Linux — read as Linux
  reads it, and on a Windows host also as Windows resolves it, so `/PROC/…`, `\proc\…`,
  `/x/../proc/…`, `/proc./…`, `C:/proc/…` and `\\?\C:\proc\…` are refused there too
  (`docs/platform-status.md` has the rule). A `.cyx` built by the 6.7.20 `cycc_cx` needs a 6.7.20
  cxvm to see its environment: an older one has no such call, and `env_block` and `getenv` answer 0
  there. Its `path_which` keeps the guest's Linux `PATH` rules on every host (6.7.20's a6: the entry
  named `PATH` exactly, split on `:`, only `/`-absolute entries searched, a hit `stat` + `access(X_OK)`),
  so on a Windows host it answers 0: the guest is x86_64-Linux code, the host's `Path` holds `;`-separated
  drive paths (`C:\Windows;…`, no `/`-absolute entry — and the block spells it `Path`), and cxvm there
  serves the environment and `access` but no `stat` and no exec (`fork`, `execve` and `execveat` answer
  -38; the exec calls have no route on any host), so nothing a guest found could be run there either.
- A **cx** guest on a **Windows host** reaches no Linux system root (6.7.20's a11): cxvm answers a
  path under `/bin`, `/dev`, `/etc`, `/lib`, `/lib64`, `/proc`, `/run`, `/sbin`, `/sys`, `/tmp` or
  `/usr` -2 (`ENOENT`) there, read as Linux reads it and as Windows resolves it (`/ETC/…`, `\etc\…`,
  `/x/../etc/…`, `C:/etc/…`, `\\?\C:\etc\…` alike). Windows roots a `/` path on the current drive,
  where any local user can create `C:\etc` — until 6.7.20 a planted `C:\etc\passwd` was a guest's
  passwd on cass. So on a Windows host a guest's `pwd_getpwnam` / `grp_getgrnam` find no database; its
  `/dev/urandom` open is refused — its entropy is `getrandom`, which cxvm serves through ProcessPrng,
  and lib/net.cyr's DNS id, which opens `/dev/urandom` only when `getrandom` fails, then fails the
  lookup closed; and a file it would make under `/tmp` (lib/regression.cyr's capture file, with no
  absolute `TMPDIR`) fails closed: the verb names the file and runs nothing. A relative path reaches
  the host from any working directory (`C:\dev\proj` included), and so does a root's name deeper in a
  path; an absolute path into a drive-root directory bearing a root's name (`C:\dev\proj\x`,
  `\tmp\x`) is refused as the root itself is. A `symlink` whose **target** names a root, read the same
  two ways, answers -2 there too and makes nothing (6.7.20's a13): Windows resolves a stored target
  when the link is followed, so `symlink("/etc/passwd", "pw")` then `open("pw")` read a planted
  `C:\etc\passwd` — a link cannot reach what an open cannot. A relative target, or a rooted one
  outside the roots (`C:\work\x`, `/`), is stored as before. A Linux or macOS host's guest reaches
  the host's own roots, and its links to them are made.
- A **cx** guest's `access` answers x86_64 Linux's errno on every host (6.7.20's a14): a mode past
  `R_OK | W_OK | X_OK` is -22 before the path is read (a Mac's cxvm answered Darwin's 0 / -2, which
  ignores such a bit), and on a **Windows host** a missing file or directory is -2 and a refusal -13,
  through the PE errno table its `open` answers through (a guest read `EPERM` there until 6.7.20); a
  name that is not valid UTF-8 is -2 and one whose full form passes 32,767 units -36, as natively
  (6.7.21's D4). The native `sys_access` answers through the same table since 6.7.21 (6.7.21's a11;
  -1 for every failure before). The mode is
  existence on Windows, as natively: `W_OK` of a read-only file and `X_OK` of any file are 0 there
  (a POSIX host answers -13 for a file without the permission). A symlink is followed there, as Linux
  follows it — natively too since 6.7.21 (6.7.21's D5, the user, 2026-12-14: "Follow the link"; the
  native `sys_access` answered 0 for a dangling link, and cxvm, which serves a guest through it, has
  followed one since 6.7.20): a dangling link is -2, a loop -40, and a link to a file or a directory
  0. `GetFileAttributesW` reads the link itself, so a symlink or junction is opened following it and
  that open answers; a target it reached but would not open exists, and is 0 — a file another
  program holds without sharing (-13 under wine), and on real Windows, which does not follow a link
  to the other kind, a directory behind a FILE link (-13; 6.7.20's cxvm answered that) and a file
  behind a DIRECTORY link or junction (-20, `ERROR_DIRECTORY`; the 6.7.21 peer answered that until
  its review). An open THROUGH such a link stays refused on real Windows (-13), so `file_exists` of
  one is 0 there. `file_create_exclusive` still reads a dangling link as a name that exists (-17): it
  asks the link itself.

Windows has no `/proc/self/environ`; the lookup routes to `GetEnvironmentVariableW` (0xF050, since
6.7.19 — `GetEnvironmentVariableA`, 0xF015, before). The name is written as UTF-16 and the value
comes back as UTF-8: a well-formed UTF-8 value a cyrius parent set comes back byte for byte, a
character Windows holds as an unpaired surrogate comes back as its 3-byte form (as `argv` gives
one), and a byte a parent's value held that begins no well-formed UTF-8 sequence comes back as its
Latin-1 character's UTF-8 (0x97 as C2 97 — the block writes it as that character, 6.7.19's a13). The
A call answered in the ANSI code page, where a character with no form there was lost. The compiler
reads its own `CYRIUS_*` knobs the same way — `CYRIUS_STATS`, `CYRIUS_DCE`, `CYRIUS_SYMS` and the
rest all work against `cycc.exe` from v6.6.6 (before that `cycc.exe` saw none of them), and a path
in one (`CYRIUS_LIB_OVERLAY`, `CYRIUS_COVERAGE_FILE`) is the UTF-8 it names since 6.7.19. Since
6.7.21 every knob that shapes `cycc`'s image is read by `cycc.exe` as `cycc` reads it —
`CYRIUS_TARGET_AGNOS`, `CYRIUS_PIE` and `--pie`, `CYRIUS_KERNEL` / `CYRIUS_KERNEL_BASE`,
`CYRIUS_ELF64_KERNEL`, `CYRIUS_FRAMETRIM`, `CYRIUS_RELOADELIM`, `CYRIUS_REGALLOC_PICKER_CAP` /
`_AUTO_CAP` / `_DUMP`, and `CYRIUS_IR` with its passes and bisection knobs — so for the same source
and environment it writes `cycc`'s image byte for byte; with no output format named it writes PE,
and there `CYRIUS_KERNEL` means what it means to `CYRIUS_TARGET_WIN=1 cycc` and `CYRIUS_PIE` /
`--pie` is refused as `cycc` refuses it beside a PE (6.7.21's a39, § *Cross-Building for Windows*)
(through 6.7.20 it read none of them and wrote the plain image, rc 0, without a word). The count
knobs (`CYRIUS_REGALLOC_*_CAP`, `CYRIUS_DCE_CAP`, `CYRIUS_DSE_CAP`) read the value's leading digits
on `cycc`, `cycc.exe` and the x86_64 macOS compiler (`2x` is 2; no sign is read, so `-1` is 0 — unset
keeps the uncapped default; through 6.7.20 a byte above `9` — a letter or `:`, after the digits or in
their place — faulted `cycc`). Since 6.8.0 the aarch64 compilers (`cycc_aarch64`, the arm64 macOS
and the native ARM compiler) read `CYRIUS_REGALLOC_PICKER_CAP` and `CYRIUS_REGALLOC_DUMP` the same way,
for their float register class (float locals in v16-v31, and 16-byte vectors since 6.8.2): `=0` keeps every
local in its slot, `DUMP=1` prints an `fr:` line per local given a register. The CLI reads its home and `TEMP`, and sets the variables it hands the
compiler and a test (`CYRIUS_TEST_DIR`, …), through the same W calls.

> ⚠ Setting one from `cmd.exe`: write `set CYRIUS_STATS=1&& cycc.exe …` with **no
> space before the `&&`**. `set VAR=1 & prog` puts a trailing space *in the value*,
> and the compiler's knobs test for exactly `"1"`, so the variable silently fails
> to match and the run looks like an unfixed compiler.

**Accounts and the other Linux system files (6.7.20, CYRIUS-2026-0056)**
- `pwd_getpwnam` / `pwd_getpwuid`, `grp_getgrnam` / `grp_getgrgid` / `grp_getgrouplist` and
  `shadow_getspnam` answer -1 — `PwdLoadFailed` / `GrpLoadFailed` / `ShadowLoadFailed` from the
  `_r` forms — what a missing file answers on Linux. Windows has no `/etc/passwd`, `/etc/group` or
  `/etc/shadow` (accounts are SIDs), and a `/`-rooted path there is rooted on the CURRENT drive:
  until 6.7.20 the readers opened `C:\etc\passwd`, a directory any local user may create, so another
  user's plant was the program's user database (measured on cass: the filed repro's
  `pwd_getpwnam("root")` printed the plant's home, `/planted`). A PE build opens nothing now, under
  wine too (whose `Z:` shows the Linux host's own `/etc`, which the readers used to read).
- The stdlib holds that rule for every Linux system path a Windows program could reach, the folds
  included since 6.7.22: yukti answers a path in `/proc`, `/sys`, `/run` or `/dev` as a missing file
  and never starts `/usr/bin/udevadm` (a root the caller passes is still read), and mabda's DRM node
  opens answer -ENOENT (until then a planted `C:\proc\self\mountinfo` was `find_mount_point`'s answer
  and a planted `C:\dev\dri\renderD128` the GPU's render node; both measured on cass). The resolver
  never reads `/etc/hosts` or `/etc/resolv.conf` (6.6.11), the DNS id never falls back to
  `/dev/urandom` (6.6.11), the trust store never reads `/etc/ssl/…` (CYRIUS-2026-0020), `getenv`
  never reads `/proc/self/environ` (6.5.45), and neither does the CLI, whose home is never the POSIX default `/root`
  (CYRIUS-2026-0048) — nor, since 6.7.20, `cyriusly`'s: with no `CYRIUS_HOME`, `USERPROFILE` or
  `HOME` it refuses by name (`cyriusly: none of CYRIUS_HOME, USERPROFILE or HOME is set, …`, exit 1)
  where it read `C:\root\.cyrius` (measured on cass: a planted `current` was `cyriusly version`'s
  answer). Since 6.7.20 `dynlib_read_auxv` answers -1 there, the open-failed answer (Windows has no
  auxv; it read `C:\proc\self\auxv`, page size and the `AT_RANDOM` / `AT_SYSINFO_EHDR` pointers
  included, out of whatever another user put there), and `regression_pipe_to_bin_capture` /
  `regression_exec_in_dir3` with no capture file no longer open `/dev/null` for writing before their
  fork answers -38 (they answer -1, as before).
- The CLI's POSIX-shell verbs, `cyrius audit --internal` and `cyrius repl`, answer `error: tool not
  found: /bin/sh`, exit 1, on Windows without looking: they checked for `/bin/sh` — `C:\bin\sh` —
  and started whatever stood there, so a program another local user put at `C:\bin\sh` ran as you
  (measured on cass, 6.7.20).

### Syscall Routing Model

On Windows, syscalls do not map to a single kernel boundary. Instead, the compiler
dispatches to kernel32 (or shell32) *reroutes* — compiler-emitted sequences that
call imported DLL functions. Each reroute has a PE-internal syscall number
(0xF0xx) that the compiler recognizes:

```cyrius
include "lib/syscalls.cyr"    # imports the reroute constants

var h = syscall(3, handle);           # CloseHandle → syscall(3)
var ec = syscall(60, 0);              # ExitProcess → syscall(60)
var tid = syscall(61451);             # GetCurrentThreadId → 0xF00B
```

The dispatcher (`EPE_SYSCALL_DYNAMIC` in `src/backend/x86/emit.cyr`) interprets
the syscall arity (number of arguments) and compares against a routing table:

- **Arity 4** (read, write, open, seek): if syscall == 0 → read, == 1 → write, == 2 → open, == 8 → seek
- **Arity 3** (mkdir, getticks, nanosleep): if syscall == 83 → mkdir, == 228 → getticks, == 35 → nanosleep
- **Arity 2** (close, unlink, fsync, exit): if syscall == 3 → close, == 87 → unlink, == 74/75 → fsync/fdatasync (v6.6.9), == 60 → exit
- **Arity 5** (getdents64, unsupported): returns -38 (-ENOSYS) — directory listing uses the arity-3 `FindFirstFileW` etc. instead
- **Unknown arity**: returns -38

⚠ A number held in a `var` is known only at run time, so the compiler warns about it only for an
arity with **no** routable member. At an arity that has members, a number outside them returns
-38 with no compile-time diagnostic — which is why the runtime switch and the literal routes
must carry the same Linux numbers.

Each routable pair emits the kernel32 call inline. Unknown syscalls return -38
(ENOSYS), matching POSIX semantics, so a path that is genuinely dead on Windows can
compile without being routed.

> ⛔ **A POSIX fork path is NOT dead on Windows.** `fork`/`execve`/`waitpid`
> are **wrappers** (`lib/syscalls_windows.cyr`) that decline with -38, a value the caller
> must test, not a stop. So a POSIX fork/wait on PE does not
> fail; it **succeeds wrongly**: `pid` is `-38`, the parent takes the `pid != 0` branch,
> `sys_waitpid` also answers -38 without touching the buffer, and the caller then decodes
> an **uninitialised stack slot** as the child's exit status. Whenever that garbage reads
> as `WIFEXITED` with status 0, the code reports success for a child that never existed —
> measured on real cass, `cyrius self` printed its header and exited 0 without compiling
> anything. **A fork path on Windows needs an `#ifdef CYRIUS_TARGET_WIN` arm that spawns
> (`_win_compile_spawn`, `exec_cmd`, …) or refuses by name; "it is dead there" is not a
> property the stub gives you.** Pinned by
> `tests/gates/platform/cbt_fork_sites_have_pe_arm.sh`. See CHANGELOG [6.6.6]. The nine
> PE wrappers with no route — `sys_chdir`, `sys_fchownat`, `sys_fork`, `sys_execve`,
> `sys_waitpid`, `sys_kill`, `sys_pipe`, `sys_getppid`, `sys_socketpair` — answered -1
> (EPERM) through 6.7.19; they answer -38 since 6.7.20 (6.7.20's D17), as the peer's
> other declines do (`tests/tcyr/crossos/pe_unrouted_stubs_answer_enosys.tcyr`).

Every `sys_*` wrapper that `lib/syscalls.cyr` gives Linux and macOS is there on Windows (6.8.1; 46
were undefined, so a build that reached `sys_recvmsg`, `sys_fstat` or `sys_getuid` was refused).
`sys_clock_gettime` is real, and `sys_umask` answers 0, the mask of a system without mode bits
(6.8.7). Every other one of them answers -38 and writes nothing, never 0:
`sys_getuid()` is not 0, which is root. The `*at` family declines whole, `AT_FDCWD` included; the
calls by path (`sys_open`, `sys_mkdir`, `sys_unlink`) are real. `sys_readlink` alone stays undefined,
because `readlink("/proc/self/exe")` would compile and quietly find nothing. The helpers with no
`sys_` prefix (`is_err`, `sigset_new`, `epoll_event_new`, ...) and the constants those calls take
(`SIG_BLOCK`, `EPOLLIN`, ...) are not defined on Windows.
`tests/gates/platform/peer_wrapper_census.sh` compares the targets' lists.

### Win64 MS-x64 ABI Details

Cyrius PE code follows the Microsoft x86_64 ABI precisely:

- **Calling convention**: Arguments in RCX, RDX, R8, R9; excess on stack
- **Return values**: RAX (64-bit), RDX:RAX (128-bit pair via multi-return)
- **Shadow space**: 32 bytes (0x20) reserved by the caller above RSP
- **Stack alignment**: RSP must be 16-byte aligned **at the `call` instruction**, so the
  callee is entered with RSP ≡ 8 (mod 16) — the return address the CALL pushed is what
  makes the difference. This is the same rule SysV states the other way round ("rsp+8 is
  16-aligned at entry"); it is NOT `RSP % 16 == 0` at entry.
- **Registers**: RAX, RCX, RDX, R8, R9, R10, R11 are volatile; RBX, RBP, RSI, RDI, R12–R15 preserved

Since 6.6.5 the entry landing emits `sub rsp, 8`, which puts the PE base on the same
footing as every other target: with nothing pending on the expression stack, RSP is
16-aligned, and the call emitters pad for an odd number of pending values. Cyrius function
prologues, the kernel32 reroutes and `callptr` all maintain that invariant.

> ⚠ Before 6.6.5 the PE landing had no `sub rsp, 8`, so the whole PE base ran one parity off:
> every statement-level call entered its callee at RSP ≡ 0, and `f(0, open(path))` crashed
> inside kernelbase's own `movaps` in CreateFileW. See CHANGELOG [6.6.5].

**UEFI (`CYRIUS_TARGET_EFI=1`) shares that entry convention and adds one rule of its own.**
A UEFI Application's entry point IS an MS-x64 function and firmware reads `rax` as the
`EFI_STATUS`, so the image exits with a `ret` rather than a syscall — and `ret` pops `[rsp]`
itself, so it is correct only where RSP is exactly the RSP firmware entered with. Since
6.6.5 the landing parks that value (`lea r13, [rsp]`, immediately before the seed) and every
exit emits `mov rsp, r13; ret`, so `syscall(60, status)` terminates the image correctly from
any call depth — including from inside a fn, which is how `lib/alloc.cyr` and
`lib/bounds.cyr` abort. **If you hand-write an asm block in a UEFI image that returns to
firmware through its own `ret`, it must undo its own frame AND the 8-byte landing seed** —
see `programs/efi_probe.cyr`, whose deliberately asymmetric `sub rsp,0x20` / `add rsp,0x28`
is the worked example. **R13 is reserved from the register allocator in UEFI builds**
(`#regalloc` caps at rbx + r12 there); inline asm that clobbers R13 breaks the exit path.
The registers the firmware keeps values in (RBX, RBP, RDI, RSI, R12–R15, XMM6–XMM15) are given back to it on each of these
ways out, an asm block's own `ret` too (6.8.5): the landing puts them on the stack first, and the return address the image
finds is that of the code that restores them. ⚠ Through 6.8.4 R13, R14 and R15 came back changed from every image, and
after a `syscall(60, status)` inside a fn the others as well: under OVMF the firmware then faulted (#GP) on its own RBX.
Pinned by `tests/gates/platform/efi_exit_keeps_registers.sh`.
The Windows-hosted compiler (`cycc.exe`) writes the UEFI image `cycc` writes, byte for byte,
since 6.7.21; through 6.7.20 its landing did not save ImageHandle / SystemTable, a defined
`efi_main` was never called, and a `kernel;` image (PE, UEFI or ELF) ran its global initializers
before the program instead of after it.

**A UEFI image imports nothing, so no syscall reroute reaches it.** Firmware resolves no DLL —
the image has no import directory — so under `CYRIUS_TARGET_EFI=1` every syscall the PE backend
reroutes to a Win32 function is refused at the call, naming the function and its DLL (rc 1):
kernel32's (stdio, files, clocks, threads, `syscall(<a var>, …)`'s runtime switch), shell32's
`CommandLineToArgvW` (0xF010), dxgi's `CreateDXGIFactory1` (0xF012), bcryptprimitives'
`ProcessPrng` (0xF01A) and ws2_32's socket calls (0xF01E, 0xF022, …). It is said once per
compile — the first such call the compile meets, then a note that every one is refused (a program
that includes the stdlib reroutes from dozens of sites, most in fns it never calls) — and the
compile goes on, so the program's other errors are still reported:

```text
error:<source>:2:9: ProcessPrng (bcryptprimitives.dll): UEFI resolves no DLL imports; this call has no EFI route (CYRIUS_TARGET_EFI=1)
    var r = syscall(0xF01A, &b, 16);
            ^
  note: every syscall the PE backend reroutes to a DLL is refused in a UEFI image; this is the first this compile met
```

`syscall(60, status)` is not a reroute there (it returns to firmware); firmware services are reached
through the system table, as `programs/efi_probe.cyr` does. ⚠ Through 6.7.19 only a kernel32
reroute was refused (the compile stopped at the first one, naming no position); a shell32, dxgi,
bcryptprimitives or ws2_32 reroute built at rc 0 and called through an IAT slot the image does not
have (the user's decision D14, 2026-12-13; CHANGELOG [6.7.20]).

### macOS x86_64 (Mach-O) entry alignment

**Darwin does not hand a static Mach-O executable a 16-byte-aligned RSP, and the parity is
not even fixed per binary — it varies with the byte count of the argv/env string area.**
Measured on real Intel-Mac hardware at 6.6.5: the same executable, renamed, reports both
parities (`./_l` misaligned, `./_ltxx` aligned; `PADVAR=x` misaligned, `PADVAR=xxxxxxx`
aligned), and a 20-argv0-length × 16-env-pad sweep splits 160/160. This is a per-KERNEL
fact, not something to infer from the SysV ABI: Linux ELF *does* guarantee `RSP % 16 == 0`
at `_start`, Darwin does not.

Since 6.6.5 the Mach-O landing emits `and rsp, -16` immediately after the `mov r15, rsp`
argv park, so the base is 16-aligned whatever the kernel handed over (it rounds DOWN, and
is free when the entry was already aligned). **R15 stays reserved and still holds the
kernel's init RSP** — that is what `argc()` / `argv()` / `_read_env` read, and it is parked
*before* the alignment for exactly that reason. If you hand-write asm in a Mach-O image,
read argv through R15, not through RSP.

⚠ **Re-running a test under one name is not a verification on Darwin.** Any check of entry
alignment there has to sweep argv0 length and environment size; the recipe is in the header
of `tests/gates/codegen/call_site_stack_alignment.sh`.

### Importing from a DLL: `#pe_import`

`#pe_import("<dll>", "<name>")` puts `<name>` from `<dll>` in a PE image's import table: the
Windows loader loads the DLL and binds the import before the program's first line runs.

```cyrius
#pe_import("user32.dll", "CharUpperA")
#pe_import("ws2_32.dll", "htons")
```

- **Each DLL a program names gets its own import descriptor** (its own IAT / ILT run) — any DLL,
  not only the five the syscall reroutes use. The DLL is matched as Windows matches one: ASCII
  case is ignored, and a name with no `.` is that name + `.dll`. So `KERNEL32.DLL` and `kernel32`
  are kernel32.dll's descriptor, `WS2_32` is the ws2_32.dll one a socket reroute uses, and
  `USER32`, `user32.dll` and `User32.DLL` are one descriptor, named as first written.
  `foo.bar` and `foo.bar.dll` are two DLLs.
- **A name imported twice from one DLL is one entry** — two `#pe_import` lines, or a `#pe_import`
  of a name a reroute imports too (`WriteFile`, `GetCurrentProcessId`, …), which then share one
  slot, whichever comes first.
- **Refused at compile time, by name (rc 1):** one name from two DLLs — two `#pe_import` lines,
  or a `#pe_import` and a reroute's import (refused at the call); export names are
  case-sensitive, so `writefile` is another name — an empty DLL or import name, a NUL byte in
  either, a DLL past 59 beside the five (64 descriptors), and any `#pe_import` under
  `CYRIUS_TARGET_EFI=1` (UEFI resolves no DLL imports):

```text
error:<source>:2:28: #pe_import("kernel32.dll", "WriteFile"): already imported from user32.dll; a name is imported from one DLL
error:<source>:2:1: this call imports WriteFile from kernel32.dll, which #pe_import imports from user32.dll; a name is imported from one DLL
error:<source>:1:12: #pe_import("user32.dll", "MessageBoxA"): UEFI resolves no DLL imports (CYRIUS_TARGET_EFI=1)
```

- **Off a PE** (Linux, macOS, aarch64, agnos, cx) the line is read and ignored.
- **Its `;` is optional**, after the first top-level statement too (6.8.0): through 6.7.24 a
  `;`-less line there hid the fn below it from the compiler's first pass, as a `;`-less `#assert`
  did (see `#assert`).

An import gives the program no name to call: reach the function through the slot the loader bound
(walk this image's import directory from `GetModuleHandleA(NULL)`, `syscall(0xF013, 0)`) or through
`GetProcAddress` (`syscall(0xF014, hmod, name)`), and call it with `callptr` —
`tests/tcyr/crossos/pe_import_dll_honoured.tcyr` does both. ⚠ Through 6.7.19 the DLL argument was
ignored: every name went under kernel32.dll at rc 0, so a user32 import kept the program from
loading on Windows (exit 0xC0000139, STATUS_ENTRYPOINT_NOT_FOUND), and a name imported twice took
two slots (the user's decision D13, 2026-12-13; CHANGELOG [6.7.20]).

### Limitations

**Paths: UTF-8, widened at the kernel32 boundary (6.6.11)**

A path is UTF-8 in the cyrius API and is widened to UTF-16LE where it meets kernel32 —
`MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS)`, surrogate pairs included. Invalid UTF-8,
or a path with no room, is REFUSED — never guessed or cut: the call answers -2 for a lookup and -84
for a create of an invalid name, -36 past 32,767 units (6.7.21's D4; -1 until then) — and a path
whose full form is 248 units or more is passed as `\\?\<full>` (`\\?\UNC\…` for a share). That
holds for open / create / mkdir / unlink / rename / rmdir since 6.6.11, for the directory
calls (`is_dir`, `dir_list`, `is_symlink`, `sys_access`, `xmkdir_p`) since 6.6.12, and for
the link path of `xsymlink` since 6.7.12 (it was widened in the stdlib, capped at 519 units and
never prefixed, so a link path over 260 units failed -1). A link's TARGET is stored verbatim, so a
relative one is widened as written — never made absolute, `/` becoming `\` — and resolves against
the link's directory; an ABSOLUTE target (`X:\…`, `\\server\…`) whose full form is 248 units or
more takes the same `\\?\` prefix (6.7.12 — it failed -1 past MAX_PATH). ⚠ Before 6.6.11 a
path was copied one byte per UTF-16 unit and cut at 260 units: a non-ASCII name failed, and a long
relative `O_CREAT` open returned a handle for the name cut short.

**Sockets**

`lib/net.cyr` reaches Winsock (ws2_32) since 6.6.11: `tcp_socket` / `udp_socket`, bind,
connect, listen, accept, send / recv, shutdown, the socket options and the non-blocking forms
work as on Linux — the SOCKET is the fd, and a failure is `-WSAGetLastError`, with
WSAEWOULDBLOCK (and, for send / recv, WSAETIMEDOUT) reported as -EAGAIN. `sock_set_nodelay`
sets TCP_NODELAY there too (6.7.9). The raw `sys_*` socket wrappers keep the PE peer's -38
decline: go through `lib/net.cyr`'s verbs.

**COM and Advanced Windows APIs**

Direct COM object access (IDispatch, dual interfaces, type libraries) and DXGI
graphics are not in scope. Cyrius compiles to a portable x64 binary, not a Windows
.NET or UWP app. Advanced Windows features (WMI, registry, services, network
authentication) require hand-coded interop layers or external helper binaries.

The `callptr` builtin (v6.0.70+) enables COM vtable dispatch (`callptr(load64(load64(obj) + slot*8), obj, …)`),
and `callptr` itself is Win64-ABI–correct — it force-aligns with an rbx-anchored
`and rsp, -16` at the call site, which is why it was correct even while the PE base was
inverted (see the alignment note above) and remains correct now that the base is seeded.
So careful consumers can implement COM wrappers. See the `Function Pointers` section of
this guide.

### Example: Cross-Platform Argument Parsing

```cyrius
include "lib/string.cyr"
include "lib/args.cyr"

fn main() {
    args_init();

    var ac = argc();
    if (ac < 2) {
        println("usage: myprog <arg1> [arg2]");
        syscall(60, 1);
    }

    var arg1 = argv(1);
    var arg2 = 0;
    if (ac >= 3) { arg2 = argv(2); }

    println("arg1:");
    println(arg1);
    if (arg2 != 0) {
        println("arg2:");
        println(arg2);
    }

    return 0;
}
```

Compiling with `cyrius build --win main.cyr main.exe` on Linux produces a
Windows PE that calls `GetCommandLineW` and `CommandLineToArgvW`, parsing the
full Windows quoting rules (`\"`, backslash escaping, etc.) and converting back
to UTF-8 to match the POSIX API exactly. On Linux the same source reads the arguments from the
process's initial stack (below).

**Linux reads argv and envp from the initial stack (6.7.21).** The kernel lays out `[sp] = argc`,
`argv[0..argc)`, a NULL, `envp[]` and a NULL at exec. A Linux executable's landing — x86_64, aarch64
and (6.8.1) riscv64, the cross and the native compiler alike, static and `--pie` — stores that stack pointer
into the stdlib global `_args_sp0` (`lib/syscalls_linux_common.cyr`) as its first code, before
any global initializer runs, so a `var r = main();` initializer sees it too. `args_init()` copies
the arguments from there and `getenv` / `env_block` take the environment from there: no open, no
descriptor, no `/proc`. Before 6.7.21 both read only `/proc/self/cmdline` / `/proc/self/environ`,
so in a chroot or container without `/proc`, or with no free fd (an inherited `ulimit -n`), a
program saw `args_init()` -2 / -24, `argc()` 0 and every variable unset
(issues/archived/2026-10-31-cyrius-linux-argv-needs-proc.md). ⚠ **A compiler-to-stdlib contract on a
NAME:** the compiler finds the global `_args_sp0` by name (as it finds `main`) and emits the
store only when the program declares it, so a program without the stdlib emits nothing (the
compiler's own source declares it, for its flags and knobs — see *Platform & Build Support*). It
is stdlib-private: never declare a global of that name, and never write it (a test may zero it to
drive the fallback). An `object;` program linked into an executable by cyrld (`programs/cyrld.cyr`)
gets the same store from cyrld's `_start`: an `object;` unit names its anchor in its symbol table
(`_args_sp0`, an 8-byte LOCAL `STT_OBJECT` in `.data` or `.bss` — local because every module that
includes the stdlib has its own copy), and the stub stores the entry stack pointer into every
linked module's copy before the first `_cyrius_init` (6.7.21; before, it stored none, and a
cyrld-linked program needed `/proc` and a free descriptor for its command line). The anchor stays
0 where no landing ran — a `shared;` / `object;` image loaded by a foreign host (a C program's own
startup stores nothing), and a `kernel;` image — and there `args_init()` reads
`/proc/self/cmdline` and getenv `/proc/self/environ`, as before. macOS and
agnos read the same stack through a parked register (below); Windows asks `GetCommandLineW`.

**The auxiliary vector comes from the same stack (6.7.21).** The kernel lays the auxv — (tag,
value) pairs ending in AT_NULL — right above envp's NULL, and `lib/syscalls.cyr` reads it there
through the same anchor: `auxv_get(tag)` answers one value (AT_PAGESZ 6, AT_HWCAP 16, AT_SECURE
23, AT_HWCAP2 26, ...; 0 for a tag the vector lacks), and `dynlib_read_auxv(buf, max)` copies the
pairs (whole pairs up to and including AT_NULL, within `max` rounded down to 16 — the `/proc` read
used to fill `max`, a partial pair included). Before 6.7.21 both read only `/proc/self/auxv`, so in
a chroot without `/proc`, with no free fd, or in a non-dumpable process (whose `/proc/self/auxv` is
root-owned 0400) `dynlib_read_auxv` answered -1 and every tag 0. Where no landing ran the reader
takes `/proc/self/auxv` as before; macOS answers -1 / 0 (no such file), Windows -1 / 0 without
opening anything (CYRIUS-2026-0056), agnos 0 bytes, and a cx guest reads cxvm's own vector.
`lib/fdlopen.cyr`'s secure-exec test reads AT_SECURE from that copy — the kernel's own answer for a
setuid / setgid exec, file capabilities or an LSM transition, the value glibc's
`__libc_enable_secure` reads — beside its uid / gid checks: a non-dumpable process that is no
secure exec is no longer taken for one (it was, because its `/proc/self/auxv` read failed), and a
process with no readable auxv at all (no landing, `/proc` unreadable) still fails closed and takes
the trusted helper.

**A set-id start reopens a closed fd 0, 1 or 2 (Linux, 6.7.22).** When the kernel marks the start
secure (AT_SECURE: a setuid / setgid exec, file capabilities, an LSM transition), the same start-up
code runs `fcntl(F_GETFD)` on fds 0, 1 and 2 and opens `/dev/null` on each one that is closed, before
any global initializer: write-only for 0 and read-only for 1 and 2, as glibc does, so a stray read or
write still fails with -9 and only the number is taken. If that open fails the program exits 127
without running. Until 6.7.22 a set-id program run with `2>&-` got fd 2 from its first open, and its
diagnostics went into that file with its privileges. An ordinary start is unchanged: no syscall, and a
closed std fd stays closed, as under libc. It needs no stdlib, on x86_64, aarch64 and (6.8.1) riscv64,
static, `--pie` and (x86_64) cyrld-linked; a `shared;` or `object;` image in a foreign host, and a
`kernel;` image, carry none of it (the host process owns its fds). The check is Linux's: a set-id program
on macOS gets none from cyrius.

`args_init()` returns the bytes it read on Linux and Windows — each argument's length + 1, the
bytes `/proc/self/cmdline` holds — (0 on macOS and agnos, which read the entry stack in place),
and a **negative errno** when the command line cannot be read: -12 when a buffer cannot be
mapped, on Linux's `/proc` fallback the open's or the read's, -5 / -12 on Windows. Test `< 0`,
never `== 0` — 0 is macOS's success (6.7.12, D7). ARG_MAX follows `ulimit -s` (up to 6 MiB), and
a command line past 2 MiB is read whole on both Linux paths (the `/proc` one cut it at 2,097,152
bytes with no error before 6.7.12). The blob `argc()` / `argv(n)` read survives
`alloc_reset()` (6.7.19): on Linux and Windows it is a private mapping — it was heap, so after a
reset `argc()` counted the zeroed bytes and `argv(n)` read whatever the heap's next owner wrote.
A **cx** guest has the arguments cxvm was given (6.8.2): after `cxvm prog.cyx a b`, or `cyrius run
prog.cyx a b`, `argc()` is 3 and `argv(0)` is the path. cxvm puts them into the guest's memory before the
program starts, outside its heap, so `args_init()` has nothing to copy (0) and `alloc_reset()` leaves them.
A program that cxvm reads from its standard input (`cxvm < prog.cyx`) has none: `argc()` is 0. Through
6.8.1 that was the only way, so a guest had no arguments and its stdin was always at end of file; a
`.cyx` calling the three needs a 6.8.2 cxvm to see any, and a `.cyx` built by an older cycc_cx answers
`argc()` 0 as it did. `argv(n)` is 0 for every n that is negative or not below
`argc()`, on every target — `argv(argc())` included, so a `while (argv(i) != 0)` walk and an
`i < argc()` loop see the same arguments (6.7.19's a10: on Linux and Windows `argv(argc())`
answered a pointer one past the argument blob, an empty string, so the walk counted one argument
more there than on macOS, agnos and cx, and an empty blob's `argv(0)` answered the blob).

### Example: Directory Listing and File I/O

```cyrius
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"

fn main() {
    var entries = dir_list(str_from("tests/tcyr"));

    var i = 0;
    while (i < vec_len(entries)) {
        var name: Str = vec_get(entries, i);
        var is_directory = is_dir(name);

        if (is_directory == 1) {
            print_str("DIR:  ");
        } else {
            print_str("FILE: ");
        }
        println(str_data(name));

        i = i + 1;
    }

    return 0;
}

fn print_str(s) {
    syscall(1, 1, s, strlen(s));
}
```

On Windows PE, `dir_list("tests\\tcyr")` internally converts the path to
UTF-16LE, calls `FindFirstFileW` and `FindNextFileW`, and returns UTF-8 Str
entries. On Linux, it calls `getdents64`. The consumer code is identical.

On Linux and macOS the listers open the path with `O_DIRECTORY` (6.7.11), so a path that is not
a directory fails at the open: `dir_list_checked` returns -20 (`-ENOTDIR`) for a regular file or a
FIFO and -2 for a dangling link, `dir_list_into` returns -1, and `dir_list` an empty vec. Before
6.7.11 they opened with `O_RDONLY` alone, and a FIFO at the path blocked the call in `open(2)`
until a writer came — for good, in a server. A regular file read -20 on Linux and -22 on macOS.

## Targeting AGNOS (ring-3 userspace) (v6.0.48)

AGNOS is a ring-3 operating system kernel designed for secure, minimal userspace
execution. Cyrius cross-compiles to AGNOS from an x86_64 Linux host,
producing x86_64 ELF64 binaries that run as agnos ring-3 processes. Unlike hosted targets
(Linux, macOS, Windows), agnos uses a distinct syscall ABI, explicit-length path arguments
(no NUL-termination), and agnos-native open flags; the `#ifdef CYRIUS_TARGET_AGNOS`
preprocessor guard exposes port-specific code paths in `lib/`.

### Building for AGNOS

```sh
# Cross-compile to agnos (from an x86_64 Linux host)
cyrius build --agnos src/main.cyr build/myapp

# Equivalent: set the environment variable directly
CYRIUS_TARGET_AGNOS=1 cycc < ...
```

The Windows and macOS CLIs **refuse** `--agnos` and every bare-metal target
(`--target=x86_64-bare-metal-elf`, `--target=aarch64-bare-metal-elf`, and riscv64's `-elf` and
`-bin`) by name, rc 1, before anything compiles: their compilers emit PE or Mach-O only. The
aarch64 Linux CLI refuses `--agnos`, `--target=x86_64-bare-metal-elf` (6.7.12) and the two
riscv64 ones (6.8.4) the same way: its compiler emits aarch64 only (since 6.7.21's a43 it refuses `CYRIUS_TARGET_AGNOS=1` itself: *Cross-Building for Windows*)
— through 6.7.11 it wrote a plain aarch64 binary (or an aarch64 image under an x86_64 kernel line)
at rc 0 — while `--target=aarch64-bare-metal-elf` stays allowed
there. Build agnos and x86_64 kernel images on an x86_64 Linux host. On the aarch64 Linux CLI
`--target=aarch64-bare-metal-elf` and `--aarch64` run the host's own cycc, which emits aarch64 and
honours `CYRIUS_KERNEL` (6.7.13): `--aarch64` is a no-op there, and the bare-metal target writes the
aarch64 kernel image. Through 6.7.12 both looked for `cycc_aarch64` — the x86_64-hosted cross
compiler, which no aarch64 host can run — and failed with `compiler not found`.

The riscv64 Linux CLI refuses `--agnos`, `--win`, `--aarch64` and the x86_64 and aarch64 bare-metal targets the same
way (6.8.2): its compiler emits riscv64 only, and `--riscv64` is a no-op there. It builds both riscv64 kernel images
(6.8.4). `--riscv64` runs `cycc_riscv64`, a program for x86_64 Linux, so the Windows, macOS and aarch64 Linux CLIs
refuse it, and those two images with it.

```
error: --agnos is not available from the Windows CLI: cycc.exe emits PE only (build agnos / bare-metal images on Linux)
error: --agnos is not available from the macOS CLI: cycc emits Mach-O only (build agnos / bare-metal images on Linux)
error: --agnos is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build agnos / x86_64 bare-metal images on x86_64 Linux)
error: --target=riscv64-bare-metal-elf is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build riscv64 bare-metal images on x86_64 or riscv64 Linux)
error: --aarch64 is not available from the riscv64 Linux CLI: its cycc emits riscv64 only (build aarch64 programs on x86_64 or aarch64 Linux)
error: --riscv64 is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build riscv64 programs on x86_64 or riscv64 Linux)
```

⚠ Before 6.7.11 they accepted the flag, built the host format, printed `OK` and exited 0
(a bare-metal build also printed a `kernel: entry …` line for an ELF that was never written).

The macOS compilers run directly read `CYRIUS_KERNEL` and `CYRIUS_KERNEL_BASE` (the x86_64 one
`CYRIUS_ELF64_KERNEL` too) as their cross twins `CYRIUS_MACHO=1 cycc` and `CYRIUS_MACHO_ARM=1
cycc_aarch64` read them (6.7.21, a40), so `CYRIUS_KERNEL=1` gets the answer a `kernel;` source gets:
rc 1, no output, ``error: `kernel;` is not supported for x86_64 Mach-O output (no emitter for it on
this target: …)`` (`arm64 Mach-O` on Apple Silicon) — or, first, the kernel-mode refusal of a
`#host_only` include or of `CYRIUS_BOUNDS=1`, as on the twin. On an Intel Mac the line follows, as
on the twin, the warning an x86 kernel build prints for each initializer it runs after the program
(*Kernel builds*); a `kernel;` source's refusal there came without them through 6.7.20. Through
6.7.20 both ignored `CYRIUS_KERNEL` and wrote the plain userland Mach-O, rc 0. `CYRIUS_KERNEL_BASE`
and `CYRIUS_ELF64_KERNEL` act only in kernel mode: alone, they leave the Mach-O as it was.

The `--agnos` flag sets the `CYRIUS_TARGET_AGNOS` predefine, which gates the
compiler's emit codegen: the program-exit epilogue emits `syscall(0)` (agnos `exit`,
code in `rdi`), not Linux `syscall(60)`. The binary is a valid x86_64 ELF64 at entry
`≥ 0x200000` (agnos user-range floor).

**The cx compiler on agnos.** `CYRIUS_TARGET_AGNOS=1 cycc < src/main_cx.cyr` builds `cycc_cx` as an
agnos program — the knob is a prefix on that ONE command, for the host `cycc`; it is not an export.
The built `cycc_cx` reads its own environment, and since 6.7.21 (a44) refuses `CYRIUS_TARGET_AGNOS=1`
there as every cx build refuses a knob naming a format it cannot write (*Cross-Building for
Windows*): a shell that exported the knob for the build and then runs the agnos `cycc_cx` gets the
line, exit 1 — unset it. It reads `--version`, `--syntax-only`, `--strict` (6.7.19) and `--pie`
(6.7.21), and its environment (every `CYRIUS_*` knob; the first 256 entries, as `getenv` there), off
the init stack agnos builds at exec (agnos has no `/proc`); maps its 246 MiB arena and the
preprocessor's 24 MiB source buffer with agnos `mmap` (#27) — a buffer that cannot be mapped is
named (`error: cannot map the preprocessor's 24 MiB source buffer`, exit 1, on every target); opens
each include with agnos `open` (#7: the name and its length); and checks the working directory's
`cyrius.cyml` pin against its own version as every host's compiler does (6.7.12's D5: a warning, a
failure under `CYRIUS_STRICT_PIN=1`, silent under `CYRIUS_NO_WARN_PIN_DRIFT=1`). Before 6.7.16 it
opened `/proc/self/cmdline` with Linux `openat`'s argument shape, so `cycc_cx --version` compiled
stdin and `--syntax-only` was ignored; it read no environment, so every knob was dead (and a refusal
naming one — `async fn requires CYRIUS_ASYNC=1` — unactionable); it opened includes with the
`openat` shape too, so none was found; it mapped the preprocessor's buffer with Linux `mmap` (#9 —
agnos `mkdir`), so every compile died; and it had no pin-drift check, so a drifted pin built
silently whatever the two pin knobs said. It runs whole under the fake kernel of
`tests/gates/platform/agnos_peer_fake_kernel.sh` axis 14. See CHANGELOG [6.7.16].

### FAE, AGNOS's own program format (6.8.6)

`--fae` writes the program as **FAE** (Formatted AGNOS Executable) and not as an ELF: a one-page head with the
project's name, its version and a hash of each part, then the code, the data, and **DUST**, the debug information. The
agnos kernel checks the hashes before it runs the program, and DUST names the functions that led to a crash.

```sh
cyrius build --agnos --fae src/main.cyr build/myapp
```

An agnos program is an ELF unless you ask. FAE needs agnos 1.59.0 or later, and gdb and `readelf` read only the ELF.

`cyrius build` has one setting with three ways to give it, as for `dce`: `[build] fae = true`, over it `CYRIUS_FAE`
(`1` or `0`), over both `--fae` or `--no-fae`. The key says what `--agnos` writes, so a project that has it still
builds for Linux. The argument without `--agnos` is an error, and so is the variable in a build for another system:

```text
error: --fae needs --agnos: FAE is agnos's own format
error: CYRIUS_FAE=1 writes agnos's own format: it needs CYRIUS_TARGET_AGNOS=1
```

With `--win` or a bare-metal target the variable is dropped, as every format is that the shell names. Set it for the one
build and do not export it: `cyrius check`, `run` and `test` for this machine stop with the second error. `cyrius package`
reads no key, so the program in an agnos package is an ELF.

The name and the version are `[package]`'s; without a manifest both are empty. What a FAE file cannot hold is an error
by name, rc 1, and the output that stood there is left alone:

- a name over 31 bytes or a version over 15, a control byte in one, or one that is not UTF-8. None is ever cut;
- a program over 16 MB of file, or over 32 MB of data and zeros;
- `--pie`, `CYRIUS_WX=0`, and a source with `kernel;`, `shared;` or `object;`.

DUST adds about 40 bytes for each function, its name included, and is never loaded. `CYRIUS_DUST=0` leaves it out.
The same source gives the same file on every machine: it holds no time, no host's name and no path of the machine. The
format, and how to look up an address and walk a stack with DUST, is in [fae-format.md](../fae-format.md).

### AGNOS Syscall ABI

agnos defines an append-only syscall surface: **#0–#104 and #106–#116**
(`lib/syscalls_x86_64_agnos.cyr`; #105 was withdrawn and is never re-added). Beyond the
GPU-compute band #82–#91 it carries `gpu_shader_op` (#92), `gpu_modeset_op` (#93),
`gpu_recover_op` (#94), `uptime_us` (#95), **`fork` (#96, minted at v6.5.37 / agnos 1.56.55 —
its arm is in the ring-3 entry stub)**, the local-IPC **channel band** `chan_op` (#97, v6.5.8),
and on up to `sched_yield_to` (#108, agnos 1.57.9), then `sock_send_dl` (#109), `console_mode` (#110) and
`fd_kind` (#111) (agnos 1.57.13; peers since v6.7.11), `chdir` (#112), `getcwd` (#113),
`power_source` (#114) and `fsync` (#115) (agnos 1.57.18; peers since v6.7.22), and `boot_kernel`
(#116) (agnos 1.57.20; peer since v6.7.23). ⚠ A number
is minted only once its kernel arm exists — on agnos an unknown number falls *through* the
dispatch chain and the caller reads the fall-through value as data, so a
minted-but-unimplemented constant is strictly worse than an absent one. The register
convention is x86_64 SysV (rax=number, rdi/rsi/rdx/r10=args 1–4, rax returns
result ≥0 on success, -1 on error). Key differences from Linux:

```
# agnos syscall numbers — append-only, #0–#104 + #106–#116 (lib/syscalls_x86_64_agnos.cyr)
SYS_EXIT = 0       (not Linux 60)
SYS_WRITE = 1
SYS_READ = 5
SYS_OPEN = 7
SYS_SPAWN = 3      (legacy: spawn an in-memory ELF ≤ 16 KB; from disk use #43 spawn_path)
SYS_WAITPID = 4    (NON-blocking poll: a WAIT STATUS, -2 while the child lives, -1 not ours;
                    0x100|pid blocks (WAIT_BLOCK, 1.57.7) — decode with WIFEXITED/WEXITSTATUS/…)
SYS_MMAP = 27      (anonymous, 2 MB-granular, no hint support)
SYS_FORK = 96      (fork: the child's pid / 0 in the child / -1; NO execve — start a program with #43)
```

**Explicit lengths, no NUL assumption**: every path argument carries its length.
`sys_open(name, namelen, flags)` — length is required, not derived from NUL.

**The working directory** (agnos 1.57.18; peers since v6.7.22): `sys_chdir(path)` takes the
NUL-terminated path every target's does (the wrapper counts its length), answering 0, the kernel's -1
for a name that is no directory, or -14 for a NULL path. `sys_getcwd(buf, size)` answers the path's
length **without** its NUL, where Linux's getcwd(2) counts it, or -1 when it does not fit. On a kernel
before 1.57.18 both answer -38, as `sys_chdir` always did through 6.7.21; `sys_fchdir` still does.

**Waiting for readiness** (agnos 1.57.17 / 1.57.18; peers since v6.7.22):
`sys_epoll_wait(epfd, events, max, timeout)` takes Linux's four arguments and waits in the kernel
(through 6.7.21 the agnos wrapper took three and only polled; a kernel before 1.57.18 is still polled,
asleep in between). A watch is made with `sys_epoll_set(epfd, target, events)`: `target` is a signalfd,
timerfd or channel fd, a pipe end (agnos 1.58.0), `EP_TCP | id` for a TCP conn or listener — a kernel id,
not the tagged fd `tcp_socket` gives — or `EP_KEYS` for the keyboard (6.8.1; agnos 1.58.0); 0 events
deletes it. Three things differ from Linux: a record's `data` is the target, not a value of the caller's;
`sys_epoll_ctl`'s op 2 clears every watch; and a kernel before 1.57.20 never frees an instance's watch
list, so keep one instance per process and make a new one after `sys_fork`.
For one fd, `fd_wait_ready(fd, want_write, ms)` does all of that and takes the tagged fd: it works on
agnos since v6.7.22 on sockets, channel ends, signalfds and timerfds, and from kernel 1.58.0 on pipe
ends. It answers -9 for a file, the console and an older kernel's pipe (their reads block), and -38 on a
kernel before 1.57.18. `net_connect_nb` and `ws_recv_frame_timeout` wait through the same call, so both
keep their bound there.

The console's fd cannot be watched, because its line is put together by the read that asks for it. Watch
`EP_KEYS` instead: `EPOLLIN` says a scancode is waiting. A game then calls `sys_kbscan`; a program that
wants whole lines beside its other events calls the non-blocking read and gets -2 or -3 until the line is
complete:
```
sys_epoll_set(ep, EP_KEYS, EPOLLIN);            # -1 on a kernel before 1.58.0
var n = sys_epoll_wait(ep, &recs, 8, 0 - 1);    # a record's target (load64 at +4) is EP_KEYS for a key
var got = sys_read_nb(0, &line, 128);           # the line's length once Enter was pressed
```

**Installing a kernel** (agnos 1.57.20; peer since v6.7.23): `sys_boot_kernel(BKO_INSTALL, fd)` writes the
kernel in the open regular file `fd` to the boot partition the running kernel was started from, reads it
back, compares it, and answers 0 or the negative of a `BKE_*`. The next boot tries that kernel once, and it
becomes the default only if it comes up; otherwise the boot after it is the previous kernel again.
`sys_boot_kernel(BKO_STATE, 0)` answers a word of `BKS_*` bits: test a bit, never the whole word. It is
negative only on a kernel before 1.57.20, and with `BKS_CAPABLE` clear the loader does no trials, so an
install is `-BKE_LOADER`. The kernel confirms itself once the system has come up; there is no call for it.
```
var st = sys_boot_kernel(BKO_STATE, 0);
if (st >= 0 && (st & BKS_CAPABLE) != 0) {
    var r = sys_boot_kernel(BKO_INSTALL, fd);       # 0, or e.g. 0 - BKE_SPACE
}
```

**agnos-native open flags** (`AO_*`, NOT Linux `O_*`):
```
AO_RDONLY = 0x0
AO_WRONLY = 0x1
AO_RDWR = 0x2
AO_CREAT = 0x100
AO_TRUNC = 0x200
AO_APPEND = 0x400     (every write goes to the end of the file; agnos 1.58.0, ignored before it)
AO_DIRECTORY = 0x800
AO_NOFOLLOW = 0x1000  (refuse a final symlink)
AO_EXCL = 0x2000      (with AO_CREAT: refuse a name that exists)
AO_MODE = 0x4000      (bits 32..63 are a create's mode, 0..07777; agnos 1.57.18)
```

A create takes its mode through `sys_open_mode(name, namelen, flags, mode)` (6.7.22), or through
`file_open(path, O_CREAT | …, mode)`, which dropped it on agnos through 6.7.21: a file created at 0600
was 0644. agnos has no umask, so the mode is stored as given. ext2 and ZFS keep it; FAT and exFAT have
none to keep, and a kernel before 1.57.18 ignores it (0644).

An append takes `file_append_locked(path, buf, len)`, on every target: on agnos it opens `AO_APPEND` on a
kernel that has it, so the threads of one program lose none of each other's records (6.8.1), and seeks to
the end under the lock on an older one. A FAT or exFAT file does not seek on that older kernel and holds at
most 4096 bytes from one open: an append there writes back what the file has first, and one that would pass
the 4096 answers -27 and changes nothing. Such a file has no lock on that kernel either, so only one process
may append to it at a time: the others' records are lost and no call says so. A raw `AO_APPEND` open on a
kernel before 1.58.0 writes from the start of the file and answers the full count.

**4-argument convention** (for `rename`, `link`): argument 4 rides in r10 (not on
the stack), following the FASTCALL variant of the SysV ABI. The compiler handles
this automatically for `syscall(SYS_RENAME, a1, a2, a3, a4)`.

**Return values**: ≥ 0 = success, -1 = error. agnos does NOT return -errno; instead,
syscalls either fail with -1 or succeed. The `is_err(ret)` function checks this:
```
fn is_err(ret) { return ret < 0; }
```

### Ported Libraries

Cyrius provides agnos-specific peers for core libraries, selected via
`#ifdef CYRIUS_TARGET_AGNOS` in the dispatch files:

```
lib/syscalls.cyr          → lib/syscalls_x86_64_agnos.cyr
lib/alloc.cyr             → lib/alloc_agnos.cyr
lib/args.cyr              → lib/args_agnos.cyr
lib/process.cyr           → lib/process_agnos.cyr
lib/io.cyr (getenv)       → delegates to lib/args_agnos.cyr::_agnos_getenv
lib/io.cyr (env_block)    → copies the staged envp, through lib/args_agnos.cyr::_agnos_argv_base (6.8.7)
```

**`lib/syscalls_x86_64_agnos.cyr`**: the full agnos syscall surface (#0–#104 + #106–#116),
with wrappers (`sys_write`, `sys_read`, `sys_open`, `sys_spawn`, `sys_waitpid`,
`sys_mmap`, `sys_stat`, the socket/UDP/ICMP networking band, framebuffer/blit/keyboard,
the GPU-compute band `sys_gpu_dispatch`..`sys_gpu_blit_bb` (#82–#91), the
`sys_gpu_shader_op` / `sys_gpu_modeset_op` / `sys_gpu_recover_op` / `sys_uptime_us`
tail (#92–#95), and the `sys_chan_*` channel band over #97) and the
agnos `stat` / `getdents` record layouts. ⚠ The **agnos kernel dispatch**
(`agnos/kernel/core/syscall.cyr`) is the single canonical source for every number and
signature — `agnos-userland-abi.md` is a secondary reference, and where the two disagree
the kernel wins.

**`lib/alloc_agnos.cyr`**: bump allocator over agnos's `sys_mmap(27)` chunks
(2 MB-granular, kernel-picked base, no hints). Successive mmaps are discontiguous;
agnos reclaims all at process exit (no individual free). Mirrors the `alloc_*`
API: `alloc_init`, `alloc(size)`, `alloc_reset`, `alloc_used`.

**`lib/args_agnos.cyr`**: command-line argument + environment access via the
agnos ring-3 init stack (ABI §4.6). The kernel stages `[rsp]=argc`, argv pointers,
a NULL, envp, AT_NULL-only auxv. The cycc entry captures the init-rsp, so `argc()`,
`argv(n)`, and `getenv(name)` read the cached rsp.

**`lib/process_agnos.cyr`**: process spawn and wait (rewritten 6.6.8; agnos ≥ 1.57.6).
agnos has fork (#96) but no execve, so a program is started from disk by the parent:
`spawn_path` #43 with a real argv (`SPAWN_F_ARGV`, arguments may hold spaces) and a clean fd
table (`SPAWN_F_CLEANFD`), waited for with WAIT_BLOCK (1.57.7), and captured through a pipe
armed on the child's fd 1 by `exec_redirect` #62. The wrappers are `run`, `spawn`, `wait_pid`,
`exec_vec`, `exec_capture` / `exec_capture_status`, `exec_env`, `exec_cmd` and `exec_feed` (6.7.22; agnos ≥ 1.57.9).
argv[0] is an absolute path — there is no PATH search (but `exec_feed`'s) and no shell; `path_which(name)` (6.7.20) looks a bare name up on the
staged `PATH`, a regular file being a hit (agnos has no `access(2)`). `lib/regression.cyr`'s spawn and capture
verbs and `lib/async.cyr`'s `async_timeout` / `async_run_process` run real processes on agnos
too (6.6.10).

### Conditional Compilation Pattern

Guard agnos-specific or agnos-incompatible code with the preprocessor:

```
include "lib/syscalls.cyr"
include "lib/args.cyr"

fn main() {
    #ifdef CYRIUS_TARGET_AGNOS
        # agnos: explicit-length paths, AO_* flags
        var fd = sys_open("/tmp/file", 10, AO_CREAT | AO_WRONLY);
    #else
        # Linux/macOS: NUL-terminated, O_* flags
        var fd = sys_open("/tmp/file", 0, O_CREAT | O_WRONLY);
    #endif
    
    if (is_err(fd)) { return 1; }
    sys_write(fd, "hello\n", 6);
    sys_close(fd);
    return 0;
}
```

Portable patterns to support all targets: use the dispatch files (`lib/syscalls.cyr`,
`lib/alloc.cyr`, `lib/args.cyr`, `lib/process.cyr`), which handle the `#ifdef`
branching internally. Avoid platform-specific syscall numbers, flags, or struct layouts.

⛔ **A RAW SYSCALL NUMBER IS THE SINGLE MOST PORTABLE-LOOKING THING THAT IS NOT PORTABLE, and
ELF-aarch64 will not tell you.** The aarch64 backend rewrites the x86_64 numbers it knows
(`ESYSXLAT`; its rows are a table, `src/backend/common/syscall_rows.cyr`, in the order the chain
runs them) and passes everything else through to the `svc` verbatim — by design,
because a native aarch64 number must survive. So an unrecognised number is not an error, it is
a *different, valid syscall*. Measured under `qemu-aarch64 -strace` before v6.6.5: raw 77
(x86 `ftruncate`) ran **tee**, raw 46 (`sendmsg`) ran **ftruncate**, raw 44 (`sendto`) ran
fstatfs, raw 35 (`nanosleep`) ran `unlinkat(0, NULL, 0)`, raw 87 (`unlink`) ran
timerfd_gettime and raw 83 (`mkdir`) ran fdatasync. The build succeeded and printed nothing.

Since 6.6.18 a literal (compile-time-constant) syscall number is translated at compile time, by
simulating the `ESYSXLAT` chain in its own order — so every ordering rule below still applies, and
the site carries only the row bodies that would run; a number held in a variable calls one shared
stub that runs the chain at run time. Neither changes WHICH syscall a number reaches.
A generic `syscall()` with more than six arguments after the number is refused by name
(PE's Winsock reroutes, which take more, are unaffected).

The rules, in order:

1. **Spell the `SYS_*` name from `lib/syscalls.cyr`.** Each peer defines it as the right
   number for that target, and the wrapper (`sys_ftruncate`, `sys_sendmsg`, `sys_nanosleep`,
   `sys_statfs`, …)
   also carries the macOS/Windows/agnos arm where the call does not exist. This is the answer
   for the six x86 numbers cyrius deliberately does NOT route, because aarch64's native
   meaning for each is a call somebody uses: **24** (`sched_yield` on x86, **dup3** on
   aarch64), **53** (`socketpair` / fchmodat), **52** (`getpeername` / fchmod), **21**
   (`access` / epoll_ctl), **90** (`chmod` / capget) and **17** (`pread64` / getcwd).
2. **If you must write a number, write the x86_64 one.** That is the supported convention —
   cyrius's own `enum Sys` does it — and `ESYSXLAT` renumbers it. A number the chain routes is
   silent; a number it does not is reported by name (`raw syscall 294 is x86_64
   \`inotify_init1\`; on ELF-aarch64 that number is …`), *provided both Linux peers declare a
   `SYS_*` for it*. An UNNAMED number gets no diagnostic at all — that is the gap v6.6.5
   closed, and it is why rule 1 comes first.
   Since v6.6.12 the report is **not** made for a call inside a region compiled only for
   aarch64 — the taken side of `#ifdef CYRIUS_ARCH_AARCH64` / `#ifplat aarch64`, of
   `#ifndef CYRIUS_ARCH_X86`, or the `#else` of their opposites — because a number there is
   the native one by construction (`syscall(8, ..)` IS getxattr), whether spelled as a
   literal or through an `enum` constant. That silences a wrong "use SYS_LSEEK"; it does not
   make such a number safe — rule 3 still applies.
3. **Never write the aarch64-native number under an `#ifdef CYRIUS_ARCH_AARCH64`.** It looks
   like the careful thing to do and it is the fragile one: a compat row matches a NUMBER and
   cannot tell your native number from the x86 number it is chasing, so a routing row added
   later silently steals it. Since 6.7.12 a **raw literal** in such a region that a compat row
   renumbers is warned at compile time — `raw syscall 9 inside a native-aarch64 region is
   renumbered → 222 (mmap); write 1009 for native lgetxattr`, or `no 1000+N alias exists for
   native …` when the private band (below) has no row for it. The number is still translated
   (the user's decision, 2026-10-15: warn only — no program changes behaviour). The warning
   judges a number spelled as one token:
   - **an integer literal inside a region at the call — and the region carries through
     `include`** (since 6.7.14, the user's decision, 2026-10-16). A per-arch file `include`d
     from inside `#ifdef CYRIUS_ARCH_AARCH64` is under that guard, so its raw `syscall(9, …)`
     is warned, naming the included file — the rule the 6.6.12 x86-name report above already
     used. (Until 6.7.14 only a region opened in the call's own file counted, and such a file
     ran mmap silently.) The stdlib's shared syscall files sit inside `lib/syscalls.cyr`'s
     aarch64 region, so they spell their deliberate x86 numbers through `SYS_*` names (rule 2:
     `SYS_POLL` 7, `SYS_EPOLL_WAIT` 232), never raw — a program that includes the stdlib
     prints none of these warnings;
   - **an `enum` constant or a top-level `const`** (bare, or `Enum.NAME`) **DECLARED inside a
     region** (since 6.7.14): it is the author's native number, as much as a literal is —
     `syscall constant NR_UMOUNT2 = 39, declared inside a native-aarch64 region, is renumbered
     → 172 (getpid); write 1039 for native umount2`. A constant is judged where it is
     DECLARED, not where it is used. **In a file outside `lib/` the region carries through
     `include`** (since 6.7.15, the user's decision, 2026-10-18), as it does for a literal: an
     `enum ArchNr { NR_UMOUNT2 = 39; }` at the top of your own `src/arch_aarch64.cyr`, included
     from inside `#ifdef CYRIUS_ARCH_AARCH64`, is warned at each `syscall(NR_UMOUNT2, …)`. **In
     a file under `lib/`** (an include name starting `lib/` or with a `/lib/` component — the
     stdlib and a project's vendored deps) only a region opened in that file itself counts:
     the stdlib peers' `SYS_*` sit at their file's top level, renumber by design (`SYS_FSYNC
     = 74` → 82) and are included from inside `lib/syscalls.cyr`'s region, so a program that
     includes the stdlib stays silent;
   - **a fn-local `const` declared inside a region** (since 6.7.15), by the same rule —
     `const NR_UMOUNT2 = 39;` under the guard in a fn body is warned at each
     `syscall(NR_UMOUNT2, …)`, and one declared outside a region and used inside one is not. An
     `#inline` fn's local const is judged by its declaration in the inline body, never by the
     call site it is expanded at.

   ⚠ This applies to a **variable** syscall number too — the chain
   runs on the value in `x8` at run time, so `var n = 83; syscall(n, fd);` is rewritten
   exactly as a literal would be. ⚠ It also applies to a `SYS_*` you declare in your OWN
   `enum` — measured at v6.6.5, `lib/yukti.cyr` declares `SYS_STATFS = 43` under exactly this
   guard and the `43 → 202` socket row makes every call `accept()` (since 6.7.14 each
   `syscall(SYS_STATFS, …)` against such a declaration is warned, by the declared-constant
   rule above). ⭐ v6.6.6 gave that call
   the name it was missing: both Linux peers now declare `SYS_STATFS = 137` / `SYS_FSTATFS =
   138` (the x86 numbers, per rule 2) with `ESYSXLAT` rows `137→43` and `138→44`, plus
   `sys_statfs` / `sys_fstatfs` wrappers and Darwin routes `137→345` / `138→346`. A consumer
   that deletes its own declaration and calls the wrapper is correct on every target; one
   that keeps `SYS_STATFS = 43` under the aarch64 guard still runs `accept()`, and now gets
   a `duplicate symbol 'SYS_STATFS' redefined with conflicting value` warning saying so.
   ⭐ v6.6.8 did the same for eight more: `SYS_UNSHARE` 272, `SYS_CHROOT` 161,
   `SYS_PIVOT_ROOT` 155, `SYS_CAPGET` 125, `SYS_CAPSET` 126, `SYS_PROCESS_VM_READV` /
   `_WRITEV` 310 / 311 and `SYS_MKNODAT` 259, each with a `sys_*` wrapper (Darwin -78, PE and
   agnos -38) and a row to the aarch64 call. Before it, the native chroot (51) and pivot_root
   (41) were unreachable behind the socket compat rows, and the x86 numbers ran sethostname,
   getpgid, kcmp and the scheduler priority queries. The seccomp arch tag is
   `AUDIT_ARCH_NATIVE` in the Linux (and x86-macOS) peers.
   ⭐ 6.6.12 named the extended-attribute family, `fchown`, `statx` and `getrlimit`:
   `sys_{,l,f}setxattr`, `sys_{,l,f}getxattr`, `sys_{,l,f}listxattr`, `sys_{,l,f}removexattr`,
   `sys_fchown`, `sys_statx` and `sys_getrlimit`. Neither the native nor the x86 number was
   usable for most of them — native 5/6/7/9/10/11/12/16 and 55 are compat-row SOURCES (raw
   lgetxattr 9 ran mmap, fchown 55 getsockopt) and x86 198/199 are aarch64's own socket /
   socketpair — so the aarch64 peer spells them through the **private alias band**: a source
   number **≥ 1000** that no OS will ever mint, written `1000 + the native number`
   (`SYS_SETXATTR` 1005 … `SYS_FREMOVEXATTR` 1016, `SYS_FCHOWN` 1055, `SYS_STATX` 1291) and
   renumbered by rows at the very END of `ESYSXLAT`'s chain, below every compat row whose
   source their product would match (`tests/gates/platform/esysxlat_row_order.sh` checks the
   order, and that every alias the peer declares has its row). `getrlimit` needed no alias:
   its native 163 is neither a row source nor a row product. On macOS `sys_fchown` and
   `sys_getrlimit` are real (Darwin 123 / 194 — but `RLIMIT_NOFILE` is 8 there, not 7), and the
   xattr calls and `sys_statx` return -78: Darwin's xattr calls take two extra arguments and
   Darwin has no statx. PE and agnos decline all fifteen with -38.
   ⭐ 6.7.20 added `sys_fchdir(fd)` — enter the directory an fd holds, never re-resolving a path
   (`find -execdir`'s model) — through the same band: native fchdir 50 is the listen compat row's
   source (raw 50 ran listen, -ENOTSOCK) and x86 81 is native sync, so the aarch64 peer spells
   `SYS_FCHDIR` 1050 (row 1050 → 50, and → Darwin 13 on arm64-macOS); x86-Linux and x86-macOS
   issue 81 (→ Darwin 13). A raw 50 in a native-aarch64 region is still listen, and its warning
   now says `write 1050 for native fchdir`. `sys_dup(fd)` joined it in the shared Linux / macOS
   peer (it was agnos-only). PE declines both with -38; agnos declines `sys_fchdir` with -38.
   ⭐ 6.7.22 added `sys_symlinkat`, `sys_readlinkat`, `sys_getcwd` and `sys_fchmodat2` to the shared
   Linux / macOS peer, with the names x86_64 lacked (`SYS_SYMLINKAT` 266, `SYS_READLINKAT` 267) and
   `SYS_FCHMODAT2` (452 on every arch). Both Macs reach Darwin's symlinkat 474 / readlinkat 473;
   Darwin has no getcwd syscall, so `sys_getcwd` there asks the `.` descriptor (`F_GETPATH`) and keeps
   Linux's answer, the length with its NUL; `sys_fchmodat2` is -78. A raw 266 or 267 on
   ELF-aarch64 (clock_adjtime, syncfs there) now warns with the name to spell.
   ⭐ 6.8.6 added `sys_sigpending(set)` and `sys_sigtimedwait(set, info, timeout)`, with
   `SYS_RT_SIGPENDING` and `SYS_RT_SIGTIMEDWAIT` in both Linux peers. The second takes a pending
   signal that is blocked, so it is never delivered: the signal's number, or -11 when the time is
   over (`timeout` 0 waits for ever). Until then no spelling reached it on aarch64: raw 128 ran
   restart_syscall and the native 137 statfs. The aarch64 peer spells it 128 (row 128 → 137),
   so a raw 128 is right there too; a raw 127 (sched_rr_get_interval) warns with the name to
   spell. Both Macs answer -78, Windows, agnos and cx -38.
   ⭐ 6.8.7 added `sys_renameat2(olddirfd, oldpath, newdirfd, newpath, flags)` with `RENAME_NOREPLACE`,
   `RENAME_EXCHANGE` and `RENAME_WHITEOUT`: 316 on x86_64, the native 276 on aarch64 and riscv64, and
   Darwin's renameatx_np (488) on both Macs, through the private alias 1488: its flags are other numbers
   and the wrapper maps them. Linux's 316 and 276 are not routed there and warn, since Linux's 1 is a
   flag of Darwin's that replaces. Windows, agnos and cx answer -38. A raw 316 on ELF-aarch64 warns with
   the name to spell.
   `sys_umask(mask)` came with it and answers the old mask: 95 on x86_64, 1166 on aarch64 and riscv64
   (row 1166 → 166 on aarch64, where a raw 95 is waitid and a raw 166 is taken for x86_64's umount2),
   Darwin's 60 on both Macs, 0 on Windows and agnos, which have no mask.
   ⭐ A stdlib wrapper with no route declines in the HOST's numbering: -78 on both Macs
   (Darwin's ENOSYS; Darwin's 38 is ENOTSOCK), -38 on Linux, Windows, agnos and cx. Until 6.7.16
   `sys_prctl`, `sys_gettid` and `sys_sched_kicks` answered -38 on macOS (6.7.16's D76);
   `tests/gates/platform/macos_declines_answer_darwin_enosys.sh` is the census of every decline a
   macOS build reaches.
   In-tree all three shapes — a `SYS_*` declaration, any identifier assigned a literal that is
   then a syscall's first argument, and a bare `syscall(<literal>)` — are enforced by
   `tests/gates/platform/aarch64_syscall_shadow.sh` (axes 2 and 3), across `src/`, `lib/`,
   `cbt/`, `programs/`, `tests/`, `benches/` and `fuzz/`. cyrius's own compiler source was
   breaking this rule when the rule was written: `src/backend/common/runtime.cyr` issued
   `syscall(113, …)` for aarch64 `clock_gettime` until review round 2 of that same release.
4. **One routed call is not an exact synonym: `dup2`.** Raw x86 `33` is renumbered to
   aarch64 `dup3(oldfd, newfd, 0)` because aarch64-Linux dropped `dup2`. Every case agrees
   except the self-dup idiom: `dup2(fd, fd)` returns `fd`, while `dup3(fd, fd, 0)` returns
   `-EINVAL`. If your fd-shuffling loop leans on the self-dup, branch on `old == new` — or call
   the wrapper `sys_dup2`, which does: since 6.7.15 the aarch64 peer answers `sys_dup2(fd, fd)`
   as dup2 does, `fd` when it is open and -EBADF (-9) when it is not (it asks
   `fcntl(F_GETFD)`), where through 6.7.14 it issued the same dup3 and answered -22. The raw
   `33` still reaches dup3. It is still far better than the alternative — untranslated,
   aarch64 33 is `mknodat`, which would read your fds as `(path, mode)`. On **Windows**
   `sys_dup2` answers -ENOSYS (-38) for every call since 6.7.15: Win32 has no dup2 and the PE
   backend no route for it, so it fails closed like `sys_fcntl`; through 6.7.14 it answered
   `newfd` without redirecting anything, so a failed redirect read as a success.
5. **Routing the number is only half of portability — the STRUCT the call fills is the other
   half, and it differs in WIDTH as well as offset.** Read every field through the peer's own
   offset enum (`STAT_*`, `STATFS_*`), never a number you counted on x86. Two live examples:
   `st_mode` is at +24 on x86_64-Linux, +16 on aarch64-Linux and riscv64-Linux and +4 on Darwin arm64; and
   Darwin's `struct statfs` starts with a **32-bit** `f_bsize` immediately followed by
   `f_iosize`, where Linux's is a full 8 bytes — so `load64(&buf + STATFS_BSIZE)` on macOS
   returns `f_bsize | (f_iosize << 32)`, i.e. 4503599627374592 for a 4096-byte block on a
   1 MiB-iosize volume, which then multiplies straight into a capacity figure. That is why
   `statfs_bsize(buf)` exists: an accessor, not a convenience. When a peer publishes one, use
   it instead of a raw `load64`. The same holds for `statfs_frsize(buf)`, the fragment size `df`
   counts blocks in (6.7.20): Darwin has no `f_frsize`, so there it is the 32-bit `f_bsize`, and
   on Linux a 0 `f_frsize` falls back to `f_bsize`. The inode pair `df -i` prints is
   `STATFS_FILES` / `STATFS_FFREE` (u64 on every peer; 0 on agnos, whose record keeps none).
6. **On macOS an unrouted number FAILS — it never runs something else.** Both Mach-O backends
   renumber Linux syscalls to Darwin's (`EMACHO_SYSXLAT` on x86_64, `ESYSXLAT`'s Mach-O arm on
   arm64), and since 6.6.8 a number no row handles kills the process with **SIGSYS** on both
   Macs, or returns **-ENOSYS (-78)** if SIGSYS is ignored. Before 6.6.8 arm64-macOS left
   Darwin's syscall register holding its previous value, so an unrouted call silently re-ran
   the PREVIOUS syscall with the new arguments and returned a plausible answer. cycc reports
   every such number at compile time — `warning: syscall N not routed by the Mach-O …
   translation` — and in this repo `tests/gates/platform/darwin_syscall_literals_routed.sh`
   fails on one. Five numbers are rerouted at PARSE time rather than by a table row, and
   only at one arity: **228** (the clock; ns in the return register, the buffer argument
   unspecified — x86-macOS happens to fill a timeval, arm64-macOS never touches it; PE
   returns ms) and **35** (nanosleep, x86-macOS) need the number plus exactly 2 arguments,
   **1700** (pthread_create, arm64-macOS) the number plus 4, **1701** (libSystem
   `fork()`, arm64-macOS, v6.6.13 — the child runs the atfork handlers, so it can create
   threads) the number alone, and **1702** (pthread_detach, arm64-macOS, 6.7.22) the number
   plus 1. Any other arity is reported by name (`syscall 228 not routed at this arity`).
   Portable code calls `clock_now_ns()` / `sleep_ms()` / `thread_create()` / `sys_fork()`
   instead — or, for the clock alone, `sys_clock_monotonic_ns()`,
   which `lib/syscalls.cyr` has on every target since 6.7.22 and which `clock_now_ns` is.
   `sys_clock_gettime(clk, ts)` (Linux, macOS, cx; Windows since 6.8.1) keeps Linux's contract on both Macs: Linux's
   clock ids (Darwin's `CLOCK_MONOTONIC` is 6, and its 1 is no clock) and a filled timespec.
   ⭐ 6.7.12: `sys_sigprocmask(how, set, oldset)` is real on both Macs (it returned -78, so code
   that relied on that now gets 0). It changes the calling thread's mask, as on Linux: it is
   Darwin's `__pthread_sigmask` (329) through the private alias 1329 — not Darwin's
   sigprocmask (48), which is process-wide — a shim rather than a renumber: Darwin's set is 32
   bits, so it reads the low half of the 8-byte set and the shim writes 0 over `oldset`'s upper
   word. `how` is the peer's own `SIG_BLOCK` / `SIG_UNBLOCK` / `SIG_SETMASK` (1 / 2 / 3 on
   Darwin). The exec family (`run`, `exec_vec`, …) now empties a mask inherited from a launcher
   on macOS too.
   ⭐ 6.7.16: `sys_mknodat(AT_FDCWD, path, S_IFIFO | mode, 0)` makes a FIFO on both Macs (it
   returned -78), over Darwin's `mknod` (BSD 14, through the x86 number 133 both Mach-O backends
   route; XNU makes a FIFO without privilege). `mknod` takes no dirfd, so a relative path under
   another dirfd still declines with -78, as does any other node type (Linux makes a regular
   file through mknodat; Darwin refuses one unprivileged).
7. **Set O_NONBLOCK with `fd_set_nonblocking(fd)` / `fd_restore_flags(fd, saved)`, and every
   other fcntl with `sys_fcntl(fd, cmd, arg)` (v6.6.8) — never a raw `syscall(SYS_FCNTL, …)`
   and never `fl | 2048`.** 2048 is Linux's O_NONBLOCK and Darwin's O_EXCL, which F_SETFL
   ignores, so the fd silently stays blocking on macOS. The wrapper's bit is PRIVATE and
   per-target for a reason worth knowing: enum constants are global and the LAST definition
   wins retroactively, program-wide, so one included module that declares its own
   `O_NONBLOCK = 2048` (yukti <= 2.3.12 did) changes the public name for every user in a macOS
   build. PE and agnos have no fcntl; the three decline with -38 there. `lib/net.cyr`'s
   `sock_set_nonblocking` is the same call under a socket name. A socket that must deliver a
   whole buffer uses `sock_send_all(fd, buf, len)`, which completes or reports a short write
   (`len` or -errno) — a bare `sock_send` / `sys_write` can return fewer bytes under
   SO_SNDTIMEO or a signal, past 1 GiB a call, and on Windows past 16 MiB a call (6.7.20:
   Windows copies a send whole into kernel memory and refuses a large one `WSAENOBUFS`).
8. **On riscv64 Linux a number says which table it is from (6.8.1).** Under 1000 it is x86_64's, and
   the compiler translates it; `1000 + N` is riscv64's own N. No number means two things, so rule 3's
   trap does not exist there. Every `SYS_*` of the riscv64 peer is `1000 + the kernel's`, except
   three that keep x86_64's because the call was replaced by one with other arguments: `SYS_RENAMEAT`
   (renameat2), `SYS_POLL` (ppoll) and `SYS_EPOLL_WAIT` (epoll_pwait). An x86_64 number riscv64 has no
   row for (`syscall(13, ..)`, rt_sigaction) answers -38 and, written as a literal, is reported by
   name: spell it `SYS_*`, or `1134`.
   ⚠ **Where the KERNEL reads the number, take the 1000 off.** A seccomp filter compares
   `seccomp_data.nr`, the kernel's own number, so a filter on `SYS_IOCTL` matches nothing there and
   allows what it was to refuse:

   ```
   var nr = SYS_IOCTL;
   #ifdef CYRIUS_ARCH_RISCV64
   nr = SYS_IOCTL - 1000;
   #endif
   ```

   The peer's structs are the generic kernel's: `STAT_*` and `epoll_event` as on aarch64, the `O_*`
   flags as on x86_64 (aarch64's `O_DIRECTORY` is `O_DIRECT` here), and `struct sigaction` has no
   restorer, so its mask is the third word, at +16.

Same trap on the other side: `var SYS_FOO = <x86 number>` in your own source SHADOWS the
stdlib's arch-aware definition (last definition wins), so it is right on x86 and wrong
everywhere else. cycc warns on a conflicting `SYS_*` redefinition.

### Capabilities and Limitations

**Works on agnos**:
- Syscall wrappers (all of #0–#104 and #106–#116; #105 was withdrawn)
- Heap allocation (bump, 2 MB chunks)
- File I/O (read, write, open, close, stat, getdents/readdir)
- Process spawn, wait and capture from disk (`sys_spawn_argv` / #43, WAIT_BLOCK, #62 redirects),
  and `fork` (#96) — but no execve
- Arguments and environment variables
- **Passing an environment to a spawned child** — `sys_spawn_path_env(path, len, env, envlen)`
  (v6.5.9). The blob is packed `KEY=VALUE\0…`, ≤1024 B, ≤16 entries. ⛔ The kernel treats a
  garbage `a3`/`a4` as *fallback to the default env*, **never an error**, so a mis-shaped call
  degrades silently — which is why the named wrapper exists rather than a raw 4-arg `syscall()`.
- **Local-IPC channels** — the `sys_chan_*` band over #97 (`caps` / `mint` / `send` / `recv` /
  `close` / `endow`). A channel is minted as a **pair** and has no name, which deletes the
  unlink-before-bind race class AF_UNIX carries. ⛔ Negotiate on the CAPS mask, do not assume:
  one bit per *implemented* op, and a merely-reserved op reads 0. ⚠ `sys_chan_endow` returns an
  **fd, not 0** — the one op in the band that does; the parent passes it to the child as
  `AGNOS_CHAN=<fd>` in the `sys_spawn_path_env` blob. ⚠ The `sys_chan_` prefix is deliberate:
  bare `chan_send`/`chan_recv`/`chan_close` are already the in-process MPMC thread channel, and
  cyrius resolves duplicate fns last-definition-wins.
- Pipes, epoll, signalfd, timerfd (the event loop primitives). ⭐ v6.6.7: `sys_read` / `sys_write`
  (and every short raw `syscall`, which cycc now emits with a4 = 0) BLOCK on an empty / full pipe
  or channel on agnos 1.57.8+ — the kernel reads a4 = r10 as O_NONBLOCK, and it used to be left
  undefined; `sys_read_nb` / `sys_write_nb` are the non-blocking forms
- Blocking waits and a real wait status (v6.6.7, agnos 1.57.7): `sys_waitpid_block`, W* per ABI §4.9
- Threads (6.8.1, agnos 1.58.0): `lib/thread.cyr`, `lib/sync.cyr`, the blocking channel and
  `lib/thread_local.cyr` as on Linux. The same binary runs on an older kernel, where a thread's body
  runs inline and nothing blocks: ask `THREADS_CONCURRENT` / `CHAN_BLOCKING`, which hold the kernel's
  answer. The machine has 48 slots for processes and threads together, a stack is 512 KB
  (`THREAD_STACK_SIZE`), and `sys_exit` in any thread ends the process
- Socket reads bounded by a real clock: a timeout is -11 (EAGAIN), per-socket via
  `sock_set_recv_timeout`; a server bound to 127.0.0.1 listens on loopback only (CYRIUS-2026-0008 —
  it refuses to start on agnos < 1.57.7 rather than listen on the network)
- Signals (sigprocmask, kill, pause)
- Filesystem (mkdir, rmdir, unlink, rename, link on ext2)
- Networking (sockets, UDP, ICMP; #47–#61). Since 6.6.17 the BSD verbs link too: `sys_socket`
  (AF_INET + SOCK_STREAM only), `sys_bind`, `sys_listen`, `sys_connect` and `sys_accept4` are built
  on the same tagged-fd adapter as `lib/net.cyr` (#47 / #56 / #57); `sys_accept4` is
  non-blocking (-11 when nothing is pending) and every other shape declines -38
- Framebuffer, blit, keyboard (#38–#42), the GPU-compute band (`sys_gpu_dispatch`..`sys_gpu_blit_bb`, #82–#91) and the #92–#95 tail
- SIMD, function pointers, inline asm (same as Linux/macOS)

**Does NOT work on agnos** (either absent from the surface or stubbed):
- Process **arguments** to an in-memory `sys_spawn` (elf_addr, elf_size only). From disk,
  `sys_spawn_argv` (v6.6.7, agnos 1.57.6) passes a real argv — arguments may contain spaces —
  where the line-form `sys_spawn_path` splits on spaces
- `dup2`-style redirection in the CURRENT process (`sys_dup` is a stub returning `fd` unchanged).
  A CHILD's fds are redirected at spawn time instead (`sys_exec_redirect`, #62), which is how
  `run_capture` / `exec_capture` capture stdout since 6.6.8
- `getppid` (no getppid in the surface; returns 0)
- `getuid` (always 0 / root)
- `chmod` (no permission model; `sys_chmod` is a no-op stub returning 0)
- Dynamic linking (`dlopen`, auxv machinery), only static binaries
- Socket options: `sys_setsockopt` is a -38 decline stub (6.6.16), and `sock_set_nodelay`
  declines -38 (6.7.9: agnos has no TCP options); deadlines go through
  `sock_set_recv_timeout` / `sock_set_send_timeout`
- `sys_ppoll`, `sys_ioctl` and `sys_fstatat` link but decline -38 (6.7.9 — no agnos number is
  minted for them), so portable source that names them compiles without an `#ifdef`
- `fstat` by fd and `access(2)`: agnos has neither, so `sys_fstat` and `sys_access` link and
  decline -38 for every fd, path and mode (they answered -1 — EPERM — through 6.7.19; 6.7.20's
  a5). A caller testing `< 0` / `!= 0` reads "absent" either way; stat a PATH with `sys_stat` /
  `sys_lstat` (`tests/tcyr/crossos/agnos_unrouted_stubs_answer_enosys.tcyr`)
- The `cyrius` CLI: built for agnos (6.6.17) it answers `version` and `help` only — its verbs
  run cycc as a child process through fork / execve / waitpid. Compile with `cycc` directly

The agnos syscall surface is **append-only, currently #0–#104 + #106–#120 (#109–#111 since agnos 1.57.13, #112–#115 since 1.57.18, #116 since 1.57.20, #117–#120 since 1.58.0; #105 withdrawn)**. The
re-freeze rule (§5) names the agnos **kernel dispatch** — `agnos/kernel/core/syscall.cyr` —
as canonical: any number / signature / struct-layout change there must land in this guide and
`lib/syscalls_x86_64_agnos.cyr` in the same change. `agnos/docs/development/agnos-userland-abi.md`
is a *secondary* reference and where it disagrees with the kernel, the doc is the bug. Follow-up arcs are tracked in
`docs/development/issues/`; the spawn-argv gap's original filing
("2026-06-03-agnos-followup-after-boot.md") has since moved to `issues/archived/`.

## Targeting riscv64 Linux

`cyrius build --riscv64` compiles a program for 64-bit RISC-V Linux on x86_64 Linux (6.8.2). The x86_64 Linux release has
the compiler for it, `cycc_riscv64`. A riscv64 machine has a release of its own (6.8.4, below), and a program for a machine
without Linux is [a riscv64 kernel image](#a-riscv64-kernel-image-684).

```sh
cyrius build --riscv64 src/main.cyr build/myapp     # copy build/myapp to the riscv64 machine and run it there
cyrius run --riscv64 src/main.cyr one two           # build it and run it here, under qemu-riscv64
cyrius test --riscv64                               # every test of the project, the same way
```

`build` needs no emulator. The verbs that run a program (`run`, `test`, `bench`, `fuzz`, `smoke`, `doctest`, `audit`) start it
with `/usr/bin/qemu-riscv64`, or `qemu-riscv64-static` there, from the package `qemu-user`. Without one they fail and say so:

```text
error: --riscv64 runs the program under qemu-riscv64, and it is not installed (package qemu-user)
```

What every other verb does with a target is the table in *Cross-Building for Windows*, above. The Windows, macOS and aarch64
Linux CLIs have no compiler for riscv64 and refuse `--riscv64` by name.

This program prints `riscv64` and `1.750` under `cyrius run --riscv64`, and `another architecture` and `1.750` without the
option:

```
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"

fn mean(a: f64, b: f64): f64 { return (a + b) / 2.0; }

#ifplat riscv64
println("riscv64");
#else
println("another architecture");
#endif
fmt_float(mean(1.5, 2.0), 3);
println("");
syscall(60, 0);                  # x86_64's number for exit: the compiler translates it
```

A dependency that only a riscv64 build needs says so in its `[deps.NAME]` table: `target = "riscv64"`. A riscv64 build
takes that one, the ones for `linux` and the ones with no `target`, and none that names `x86_64` or `aarch64` (the values
of `target` are under *Manifest keys*).

**What the program needs.** Nothing but a 64-bit RISC-V Linux machine. The output is a static executable for RV64GC, the
instruction set all of them run, with the double-float ABI. It uses no vector and no compressed instruction, on a processor
that has them too: a vector operation is done lane by lane (*Portability*, under SIMD). `--pie` and `CYRIUS_WX=0` work as on
x86_64.

**What is different there.** The language and the standard library are the ones this guide describes, and float and vector
arithmetic gives x86_64's bits, a NaN's too. Where the guide says "on every target", it means the targets a release ships,
and riscv64 is one since 6.8.2. These are the exceptions:

| A program with | on riscv64 |
|---|---|
| `shared;` | refused: `` error: `shared;` is not supported for riscv64 ELF output `` |
| `object;` | refused, as on aarch64: `unexpected object` |
| `f64_exp`, `f64_exp2`, `f64_ln`, `f64_log2` or `f64_atan`, and no `include "lib/math.cyr"` | refused, naming the include, as on aarch64 |
| one of those five, with the include | the last bit can differ from x86_64's, which computes them on its x87 unit; riscv64 gives aarch64's bits. Both are within 1 ulp. `_f64_exp_polyfill` and its four kin give the same bits on every target ([Math Builtins](#math-builtins)) |
| `lib/dynlib.cyr`, `lib/fdlopen.cyr`, the libssl backend of `lib/tls.cyr` | decline at run time, as on aarch64: they are for x86_64 Linux. The native TLS of `lib/tls.cyr` works |

In code of your own, an architecture ladder needs a riscv64 arm (*End an architecture ladder*, above). A raw system-call
number is x86_64's, or 1000 more than riscv64's own (rule 8 of the rules above). And a division by zero does not stop the
program: `a / 0` is 0, as on aarch64.

**On a riscv64 machine** (6.8.4) the release installs as on any other Linux, and `cyrius` works with no option:

```sh
curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh
export PATH="$HOME/.cyrius/bin:$PATH"      # or start a new shell
cyrius init hello && cd hello
cyrius build src/main.cyr build/hello      # a riscv64 program
./build/hello
```

The archive, `cyrius-<version>-riscv64-linux.tar.gz`, has every program the aarch64 one has. The installer needs `curl` and one
of `sha256sum`, `shasum` and `gsha256sum`; a git dependency of a project needs `git`. The first release for riscv64 is 6.8.4,
and `install.sh` refuses an older one by name.

`--riscv64` changes nothing there. `--target=cx` and riscv64's own two bare-metal targets build there too; `--aarch64`, `--win`,
`--agnos` and the x86_64 and aarch64 bare-metal targets are refused by name, for the compiler writes riscv64 alone. In a
cyrius checkout of its own version the installed compiler rebuilds itself byte for byte. The command, and what a checkout
cannot do on that machine, are under [Building](#building).

In 6.8.1 the compiler was in no release, and it refused floats, vectors, `u128`, and a fn that returns a struct over 8 bytes
or a `dyn`. Through 6.8.3 no release ran on a riscv64 machine, and the compiler refused `kernel;`.

## Position-Independent Executables (PIE) (v6.1.6)

A position-independent executable (PIE) uses RIP-relative code and relocatable
base addresses, allowing the kernel to load it at a random address under ASLR
(Address Space Layout Randomization). Cyrius supports PIE on x86_64 (v6.1.6),
aarch64 (v6.1.8) and riscv64 (6.8.1), producing ET_DYN binaries with `p_vaddr=0` and
base-relative entry points. The full tcyr test corpus runs correctly as
ASLR-loaded PIE binaries on x86_64 and aarch64.

Enable PIE via the `--pie` flag or `CYRIUS_PIE=1` environment variable (`--pie` sets
`CYRIUS_PIE=1` in the compiler's environment; ⚠ before v6.6.5 the CLI refused the flag as
`unknown flag '--pie'` and only the environment variable worked):

```sh
cyrius build --pie src/main.cyr build/myapp       # x86_64; with --aarch64 or --riscv64, that target
# or
CYRIUS_PIE=1 cyrius build src/main.cyr build/myapp
```

PIE is a Linux ELF mode. The Windows CLI refuses `--pie` by name — `error: --pie is not available
from the Windows CLI: cycc.exe emits PE only, which has no --pie mode …`, rc 1, nothing written —
since 6.7.12; before, cycc.exe ignored it and wrote the same image as a plain build. (`cycc.exe`
run directly reads `--pie` and `CYRIUS_PIE=1` as `cycc` does since 6.7.21: with
`CYRIUS_TARGET_WIN=0` it writes `cycc`'s ET_DYN.) Beside a PE output — `CYRIUS_TARGET_WIN=1` or
`CYRIUS_TARGET_EFI=1` on `cycc`, or `cycc.exe`'s default — both compilers refuse it before the
compile since 6.7.21 (a39): rc 1, no output, `error: CYRIUS_TARGET_WIN=1 and CYRIUS_PIE=1 select two
emit targets (PIE names an ELF output; a PE has no position-independent mode); set one` (the PE it
wrote faulted at load; a PE is relocated through its `.reloc` section instead). On macOS
(6.7.13, decision D43) the arm64 CLI accepts `--pie` as already met: every arm64 Mach-O cycc writes
is position-independent (`MH_PIE` set, mach_header flags `0x00200084`), so the image is the plain
build's. The x86_64 macOS CLI refuses it by name, rc 1, nothing written — `error: --pie is not
available from the macOS x86_64 CLI: its cycc writes a fixed-address Mach-O (no MH_PIE mode)`.
Through 6.7.12 both Macs passed `CYRIUS_PIE=1` to a compiler that reads none and said OK at rc 0.
The x86_64 macOS compiler run directly reads `CYRIUS_PIE=1` and `--pie` as `CYRIUS_MACHO=1 cycc` does
since 6.7.21 — rip-relative code in the same fixed-address image (no `MH_PIE`) — and so the other
knobs that shape `cycc`'s code: `CYRIUS_FRAMETRIM`, `CYRIUS_RELOADELIM`, the `CYRIUS_REGALLOC_*`
knobs and `CYRIUS_IR` with its passes (through 6.7.20 it read none of them). The arm64 macOS
compiler run directly reads `CYRIUS_PIE=1` and `--pie` as `CYRIUS_MACHO_ARM=1 cycc_aarch64` does
since 6.7.21 — the image is the plain build's, already position-independent.

Non-PIE output is **byte-identical** across all corpus inputs — the feature
is fully opt-in and inert when disabled (v6.1.5 vs v6.1.6 differential = zero
drift across 338 corpus programs).

### Architecture & Code Generation

On **x86_64**, PIE uses `lea [rip+disp32]` for address calculations and rel32
call-site fixups. The machinery reuses ~80% of the proven shared-object codegen
path (`_IS_OBJ` in `src/backend/x86/emit.cyr`); only the ELF wrapper differs
(ET_DYN + p_vaddr=0 instead of ET_EXEC). The resulting `.text` has **zero
absolute `movabs`** instructions — all globals, strings, function pointers, and
function calls resolve via RIP-relative offsets that adjust correctly at each ASLR load.

On **aarch64** an address is an `adrp`+`add` pair, relative to the program counter.
A program has it without `--pie` too since 6.8.7, so its code is the same either way;
a `kernel;` image without `--pie` keeps the linked address, in three words
(`movz`/`movk`/`movk`). The machinery is inherited from the
byte-proven Mach-O PC-relative code (`FIXUP_ADRP_ADD` and `FIXUP_ADRP_LDR`),
but the base computation is generalized: where Mach-O hardcoded `0x100004000`,
ELF PIE uses `_entry_base(S)` (the load-bias-relative instruction VA), making
the page-aligned base cancel in the adrp page-diff. The result is load-bias
correct and ASLR-safe on every load.

On **riscv64** the code is the same with and without `--pie`: every address is an `auipc` pair, relative
to the program counter, so the two files differ in their headers alone.

### Capabilities & Patterns

PIE binaries safely handle:
- Global variable access and address-taken globals (`&var`)
- Function pointers, callbacks, and indirect dispatch (`fncallN`)
- Interface/trait method dispatch via vtables stored in globals
- Address-valued global initializers (`var gp = &foo;`)
- Static string literals and global arrays

Example:

```cyrius
var global_int = 42;
var global_ptr = 0;        # filled with &fn_target at run time

fn fn_target() { return 1; }

fn main() {
    global_ptr = &fn_target;
    var x = global_int;    # a global read: RIP-relative under an ASLR load
    var r = callptr(global_ptr);   # an indirect call at the randomized base
    return x + r - 1;      # 42 — correct under any ASLR offset
}
syscall(60, main());
```

### Relationship to `shared` & Object Mode

PIE reuses the `_IS_OBJ` codegen gate, which gates both shared-object emission
(`kmode==2`) and PIE (`_pie_mode`). The distinction is:
- **Shared-object mode** (`shared;`): emits an ET_DYN `.so` whose exported fns are in `.dynsym`, loaded with
  `dlopen` (an `object;` build is the one that emits a relocatable `.o` with external symbol refs, for `ld`,
  `ld.lld` or, for several cyrius modules, `cyrld`). In the `.o` a fn the source names is a GLOBAL symbol, a `private`
  one too unless another file of the unit has a fn of that name; what the compiler makes for the unit is LOCAL (6.8.5):
  a closure's fn, the stop of a closure or a Future that gets no memory, the helpers a derive writes once per unit. So
  modules that are linked together may each have closures, `async fn`s and derived codecs; a fn's name is defined in
  one of them. A generic that has no i64 instance is the weak symbol `g<T>`, which no caller can name (*Generic
  Functions*)
- **PIE mode** (`--pie`): emits standalone ET_DYN executables that fix up all relocations internally

For `.so` emission, v6.1.9 additionally migrates from SysV `.hash` to `.gnu.hash`
(the loader's O(1) Bloom-filter path), improving symbol resolution speed in
dlopen'd libraries.

### Kernel PIE (v6.1.7)

On x86_64 the `kernel; --pie` form produces an ET_DYN kernel with RIP-relative `.text`
and base-relative `e_entry` (`0xA8`), allowing a KASLR boot loader (AGNOS
gnoboot) to slide the kernel to a random address. The kernel-PIE ELF wrapper
is structurally validated (ET_DYN header, zero absolute `movabs`, RIP-relative
code); non-PIE kernels remain **byte-identical to v6.1.6**. Live boot at a slid
base awaits an AGNOS `--pie` harness (AGNOS is not yet pulling on it).
An aarch64 or riscv64 kernel image stays ET_EXEC under `--pie`. riscv64's is the
same file with and without it, for no address in its code is absolute
([A riscv64 kernel image](#a-riscv64-kernel-image-684)).

### Limitations & Non-Support

- PIE is userland-first (x86_64 v6.1.6, aarch64 v6.1.8, riscv64 6.8.1)
- Kernel PIE (x86_64) is structurally complete but awaits AGNOS boot harness integration
- Position-independent shared libraries (`.so` with `-fPIE`) are not a separate target: a
  `shared;` object's code is already position-independent (the same RIP-relative codegen)
- Non-PIE output is always available and carries no performance cost

## TypeScript / TSX → JavaScript (`cycc --emit-js`)

The `--emit-js` flag (v6.1.11+) emits browser-runnable JavaScript from TypeScript
and TSX source, stripping types and lowering JSX to hyperscript calls. Single-file
emission; no bundler. Run directly via `cycc --emit-js <file.tsx>` or surface
through the CLI: `cyrius build --target=js <in.tsx> <out.js>`.

```sh
# Direct invocation
cycc --emit-js app.tsx                  # JS → stdout

# Via the build CLI
cyrius build --target=js app.tsx app.js # every POSIX host; refused BY NAME on Windows (6.7.15)
cyrius check --target=js app.tsx        # the same front end's verdict, no file written (6.8.2)
```

### Type Stripping

The JavaScript is the source's own tokens in their order, less the ones that belong to types. Three things
have no JavaScript of their own and are written as TypeScript writes them: enums, parameter properties and
JSX, each in its section below. What is neither written nor a type refuses the file (*What Is Refused*):

```typescript
// Input TypeScript
interface Config { host: string; port: number; }
type Handler<T> = (x: T) => T;

function process(c: Config, f: Handler<number>): number {
    const x: number = c.port;
    const y = f(x as any);
    const z: string = y!.toString();
    return z.length;
}
```

```javascript
// Emitted JavaScript
function process(c, f) {
    const x = c.port;
    const y = f(x);
    const z = y.toString();
    return z.length;
}
```

Strips: interfaces, type aliases, parameter/return/binding type annotations, `as T` and
`satisfies T`, `x!` non-null assertions, type parameters and type arguments (`f<T>(x)`,
`new Map<K, V>`, `f<T>`), optional `?` markers, `implements`, the member modifiers `public`,
`private`, `protected`, `readonly` and `override`, overload signatures, abstract members, a
namespace that holds types alone, TypeScript's `this` parameter, `import type`, `export type`, and
everything `declare`d.

Where an assertion held its operand together, parentheses do: `a + b as number * c` means `(a + b) * c`, and is
written so.

Written as they stand: every statement and expression of JavaScript but those listed under *What Is
Refused*, among them generators, `async` and `for await`, labels, getters, setters, `static` and computed
members, `extends` of any expression, class fields, big integers, `import()`, `import.meta`, `new.target`,
optional chaining, the assignments `??=`, `||=`, `&&=`, and import attributes.

### Enums

An enum is written as the object TypeScript builds (since 6.8.4):

```typescript
// Input TypeScript
const base = 8;
enum Mode { Read = 1, Write, Both = Read | Write, Next = base, Name = "mode" }
```

```javascript
// Emitted JavaScript
const base = 8;
var Mode;
(function (Mode) {
  Mode[Mode["Read"] = 1] = "Read";
  Mode[Mode["Write"] = 2] = "Write";
  Mode[Mode["Both"] = Mode.Read | Mode.Write] = "Both";
  Mode[Mode["Next"] = base] = "Next";
  Mode["Name"] = "mode";
})(Mode || (Mode = {}));
```

- A member whose value is a number has a reverse entry (`Mode[1]` is `"Read"`), a string member has none. So the
  emitter has to know which of the two a value is. It reads literals, operators, members, and the variables and
  enums of the same file; a call or a property is a number, by TypeScript's own rule. A name that is imported, or
  that may be a local one, is refused.
- Enums of one name in one block are one enum. Inside a block the variable is a `let`.
- A `const enum` is the same object, written first in its block: its members may be used above it, as in
  TypeScript, which writes the values into the uses. Its values are constants of its own or of a `const enum` above it.

### Parameter Properties

A constructor's parameter with `public`, `private`, `protected`, `readonly` or `override` declares a field and sets it
(since 6.8.4):

```typescript
// Input TypeScript
class Account extends Base {
    total = 0;
    constructor(id: number, private owner: string, readonly rate = 2) { super(id); this.open(); }
}
```

```javascript
// Emitted JavaScript
class Account extends Base {
  owner;
  rate;
  total = 0;
  constructor(id, owner, rate = 2) {
    super(id);
    this.owner = owner;
    this.rate = rate;
    this.open();
  }
}
```

- The fields are JavaScript's own, as TypeScript writes them for ES2022 and later: `total = 0` runs before the
  constructor's body. So a field's value cannot read a parameter property (`total = this.rate`): TypeScript refuses
  that for ES2022, and the emitter refuses it. An arrow function that reads it later is written. A method that a
  field's value calls finds the property still `undefined`.
- In a class that extends another, the properties are set behind `super(...)`. The call has to be a statement of the
  constructor's own body, not one inside an `if`, a `try` or another expression.

### What Is Refused

Every token that is not a type's is written, or the file is refused: exit 1, nothing on stdout,
and one line that names the construct and where it stands. These have no JavaScript here:

| Construct | Refused as |
|---|---|
| `enum E { A = imported }` | `an enum member whose value is not known to be a number or a string is not supported` |
| `enum E { A = "a", B }` | `an enum member with no value after a string or a computed one is not supported` |
| `enum E { A = f(() => 1) }` | ``a function, `this`, `await` or `yield` in an enum member's value is not supported`` |
| `enum E { __proto__ }` | ``an enum member named `__proto__`, `NaN` or `Infinity` is not supported`` |
| `if (a) enum E { A }` | `an enum that stands in no block is not supported` |
| `const enum E { A = f() }` | ``a `const enum` member whose value is not a constant here is not supported`` |
| `case 1: const enum E { A }` | ``a `const enum` in a `case` is not supported`` |
| `if (a) { super(x); }` beside a `private x` | ``a parameter property where `super(...)` is not a statement of the constructor's own is not supported`` |
| `a = this.x;` beside a `private x` | `a field's value that reads a parameter property of its class is not supported` |
| `f(private x) {}` | `a parameter property outside a constructor is not supported` |
| `constructor(private x);` with no body | `a parameter property of a constructor with no body is not supported` |
| `constructor(private { a })`, `private ...a` | `a parameter property that is a pattern or a rest parameter is not supported` |
| `constructor(private constructor)` | ``a parameter property named `constructor` is not supported`` |
| `constructor(static x)` | `` `static`, `async`, `abstract` or `declare` on a parameter is not supported`` |
| `constructor(this: T)` | ``a `this` parameter in a constructor is not supported`` |
| `constructor() {}` twice in a class | `a second constructor is not supported` |
| `const a;`, `let { b };`, also in `for (…; …; …)` | ``a `const` or a pattern with no value is not supported`` |
| `for (const x = 1 of xs)` | ``a `for..of` or a `for..in` whose variable has a value is not supported`` |
| `let let = 1` | ``a `let` or a `const` named `let` is not supported`` |
| `constructor;`, `get constructor() {}` in a class | ``a field or an accessor named `constructor` is not supported`` |
| `static prototype = 1` | ``a static member named `prototype` is not supported`` |
| `if (a) let b;`, `while (a) class B {}`, `l: function* f() {}` | `a declaration that stands in no block is not supported` |
| `if (a) import "m";`, `{ export { a }; }` | ``an `import` or an `export` inside a block or another statement is not supported`` |
| `namespace N { export const a = 1; }` | `a namespace that holds values is not supported` |
| `declare const enum E { A }` | ``a `declare const enum` is not supported`` |
| `@dec class C {}` | `a decorator is not supported` |
| `#p`, in a class or after a `.` | `a private name is not supported` |
| `static { … }` | `a static block is not supported` |
| `` tag`text` `` | `a tagged template is not supported` |
| `f<T> / b / c` | `a division after type arguments is not supported` |
| `<p>&foo;</p>`, `&#x110000;` | ``the character reference `&foo;` is not supported`` |

```sh
$ printf '%s\n' 'let a;' '@dec class C {}' | cycc --emit-js
error: --emit-js: line 2: a decorator is not supported; nothing written
```

Anything else the front end does not read is refused by the token it stops at: `cannot parse ','
here`, `expected ';' before 'x'`. These are valid TypeScript, and not read yet:

- the comma operator (`a = 1, b = 2;`, also in `for (…; …; i++, j--)`), two variables in a `for`'s first
  clause, an empty place in an array literal (`[1, , 2]`), a default in an assignment's object pattern
  (`({ a = 1 } = o)`), `debugger`, `using`
- the assertion `<T>x` (write `x as T`), an index signature in a class, `accessor`
- `import x = …`, `export =`, `export as namespace`, `export type * from`, `import defer`, and strings as names in
  import and export lists
- a name with a letter outside a–z, A–Z, `_`, `$` and the digits, and a regular expression that begins a
  statement behind a `)` or a `}`
- type arguments on a JSX tag (`<List<T> />`)
- a constraint on an inferred type (`A extends (infer U extends string)[] ? U : never`)

A few of them, and `f<T> / b` alone, end in the lexer, which names the line and a number (`line 1: ts lex error, code
11`).

Also refused by the token, for no JavaScript engine would load them: a reserved word as a variable's name
(`function f(delete)`, and in a class `static`, `let` and the others strict code reserves), a value given to what holds
none (`f() = 1`, `f()++`), a rest parameter that is not the last, `-a ** b`, and an arrow function or a `yield` where an
operand has to stand (`a || () => {}`, `() => {} as T`; put it in parentheses). The emitter does not look for every
such error: `let a, a;` and `get a(b) {}` are written as they stand.

Before 6.8.4 the emitter left out what it had no text for and exited 0: `static foo() {}` came out
as `foo() {}`, a getter as a method, `class D extends B` with no base, an enum as nothing. Pinned by
`tests/gates/toolchain/emit_js_rows.sh`. See CHANGELOG [6.8.4].

### JSX Lowering

JSX syntax is lowered to hyperscript pragma calls. The pragma defaults to `h`
and is configurable via the `CYRIUS_JSX_PRAGMA` environment variable.

```typescript
// Input TSX
function NoteRow({ id, body }: Note): JSX.Element {
    return (
        <li className="note" data-id={id}>
            <span>{body}</span>
        </li>
    );
}
```

```javascript
// Emitted JavaScript (default pragma `h`)
function NoteRow({ id, body }) {
    return h("li", { className: "note", "data-id": id }, h("span", null, body));
}
```

Tag lowering follows TypeScript: a name that begins with a–z or holds a `-` is an element's, a string
(`<div />` → `"div"`, `<my-tag />` → `"my-tag"`), and so is `<svg:a />`; any other name is a value
(`<MyComp />` → `h(MyComp, null)`), and so are a member and `this`, whatever they begin with
(`<menu.Item />` → `h(menu.Item, null)`; a string before 6.8.4).

Attributes become object keys — valid JS identifiers bare, others quoted (`className` bare, `data-id`
quoted). `{expr}` values inlined, spreads
(`{...obj}`) passed through; an attribute's value may be an element (`icon=<b />`). `{expr}` children
inlined, `{...list}` spread. Self-closing handled.

A fragment is a call whose tag and props are null: `<>a<b/></>` is `h(null, null, "a", h("b", null))`. With the
built-in `h` that is a `DocumentFragment` (since 6.8.5): its children, and no element around them. Appended, it
moves its children into the parent and is empty then, so a second append adds nothing; and it has no `remove()`,
`replaceWith()` or `setAttribute()`. A page that wants to move or take out what it shows writes an element there.
Before 6.8.5 a fragment was an element named `<null>`, which stood between `ul` and `li`. See CHANGELOG [6.8.5].

Text follows JSX's own rule (since 6.8.4), so it shows what the source shows:

| Source | Child |
|---|---|
| `<p>Hi {name}</p>`, `<p>{a} {b}</p>` | `"Hi "`, `" "`: on one line every blank is text |
| a line break in the text | the blanks around it go, one space joins the lines, and a line of blanks alone goes |
| `&amp;`, `&copy;`, `&#65;`, `&#x1F600;` | the character: the names of HTML 4 and `&apos;`, and any number |
| `&foo;` | the file is refused: ``the character reference `&foo;` is not supported`` |

An attribute's string has the same character references. It has no escapes (`title="a\n"` holds a
backslash) and may hold a line break. A `&` that begins no reference is itself. Before 6.8.4 both ends of
every text were trimmed (`Hi {name}` read "HiAnn"), the lines of a text kept their indentation, and a
reference was written as its source, at exit 0. See CHANGELOG [6.8.4].

### Standalone Hyperscript Runtime

When JSX is present and using the default `h` pragma, the emitter prepends
a ~12-line standalone `h` function so the output runs in a browser with zero
dependencies. A custom `CYRIUS_JSX_PRAGMA` suppresses the prelude (consumer
brings the runtime):

```javascript
function h(t, p, ...c) {
  if (typeof t === "function") return t(Object.assign({}, p, { children: c }));
  const e = t === null ? document.createDocumentFragment() : document.createElement(t);
  for (const k in (p || {})) {
    const v = p[k];
    if (k === "className") e.className = v;
    else if (k.slice(0, 2) === "on" && typeof v === "function") e.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k in e) e[k] = v;
    else if (v != null && v !== false) e.setAttribute(k, v);
  }
  const add = (x) => { if (x == null || x === false || x === true) return; if (Array.isArray(x)) x.forEach(add); else e.append(x.nodeType ? x : String(x)); };
  c.forEach(add);
  return e;
}
```

Custom pragma (e.g., `React.createElement`):

```sh
CYRIUS_JSX_PRAGMA=React.createElement cycc --emit-js app.tsx
# Prelude is suppressed; consumer imports React
```

The pragma is used whole, up to 255 bytes (a longer value is ignored with a warning naming
the variable, as for every `CYRIUS_*` knob). Before 6.7.20 it was cut at 63 bytes, and the
JSX called the cut name. See CHANGELOG [6.7.20].

### ESM Import/Export Pass-Through

Named imports and exports pass through verbatim; type-only names are pruned:

```typescript
// Input
interface Note { id: number; }
export { Note, renderNote, printNote };
import type { Config } from "./config";
import { setup } from "./util";
```

```javascript
// Emitted (Note filtered, import type dropped)
export { renderNote, printNote };
import { setup } from "./util";
```

`export type` declarations and `import type` statements are dropped entirely
since they have no runtime meaning. Every interface and type alias the module declares is
pruned, however many there are — before 6.7.20 only the first 512 were recorded, so a 513th
named in `export { … }` reached the JS and the module failed to load. See CHANGELOG [6.7.20].
A specifier marked `type` is dropped alone: `import { type Config, setup }` gives
`import { setup }`, and a list of nothing else gives `import "./config";`. `{ type }`,
`{ type as q }` and `{ type as as }` name a value called `type`. Before 6.8.4 the `type` was
dropped and the name kept.
Import attributes (`with { type: "json" }`) stay, on an import and on a re-export (`export { a }
from "m" with { … }`, since 6.8.4).

A name the file knows only as a type — an interface, an alias, a namespace of types, or a name
imported with `type` — is dropped from `export { … }` and from `export default` too. An import that
is not marked `type` is kept, used or not, as under TypeScript's `verbatimModuleSyntax`: write
`import type { Config }` for a type, or the module asks the other one for a name it does not have.

### Names Spelled Like Keywords

A keyword is a legal property name, and TypeScript's contextual keywords (`from`, `type`, `get`,
`set`, `of`, `as`, `async`, `declare`, `namespace`, …) are ordinary identifiers. Both are written
as they stand:

```typescript
promise.finally(done);
const { from, type: kind, default: first } = Array.from(items)[0];
import { delete as remove } from "./store.js";
```

Such a word may also name a function, a class, a parameter, a type or an interface. Where a line
break follows it, it is the name and not the keyword (`type` + line break + `from = 1` is two
statements), as in TypeScript. A reserved word binds nothing: `import { delete }` with no `as` is
refused. Before 6.8.4 the emitter wrote nothing where the name was, at exit 0: `p.finally(1)` came
out as `p.(1)`. Pinned by `tests/gates/toolchain/emit_js_rows.sh`. See CHANGELOG [6.8.4].

### String / Template Literals

String literals (single/double/backtick), number literals, and regex are
re-emitted verbatim. Template literals preserve interpolations:

```typescript
const msg = `Hello, ${name}!`;
const pattern = /foo(bar|baz)/g;
```

```javascript
const msg = `Hello, ${name}!`;
const pattern = /foo(bar|baz)/g;
```

Template literal `${}` expressions are recursively emitted, preserving nesting.

### Indented Output

(v6.1.12+) Structural indentation (2 spaces per level) is applied to block
bodies (class, function, switch, control flow). Indentation is applied only
at structural newlines, never inside verbatim strings or template content,
so template literals carrying their own newlines are never re-indented:

```javascript
function outer() {
  const parts = [1, 2, 3];
  for (const x of parts) {
    console.log(x);
  }
  switch (mode) {
    case 1:
      return `multiline
template
unchanged`;
    default:
      return null;
  }
}
```

### Validation

The emitter keeps a walk-verification gate from v6.1.10: it exits non-zero
if any node is reached twice (indicating a corrupted AST) or a list entry
is out of range. Since 6.8.4 it also takes the source's tokens one by one as it writes them,
and refuses the file at the first one that is neither a type's nor written (see *What Is
Refused*). That check does not see what is written in another form than the source has: the text of
enums, parameter properties and JSX. It is held by fixtures, whose JavaScript is compared byte for byte
(`tests/gates/toolchain/emit_js_rows.sh`) and run (`emit_js_runs_under_node.sh`, which needs node).

### Size Limits

The JavaScript is built in the compiler's output buffer (1 GiB) and written whole. Output that
would pass the buffer is refused by name — `error: --emit-js: output exceeds 1073741824 bytes;
nothing written`, exit 1, nothing on stdout. Before 6.7.20 the emitter stopped storing at
2 MiB and exited 0, so a module of more than 2,097,152 bytes of JS came out cut.

The source `--emit-js` reads is at most 16,777,215 bytes: the emitter decodes each token's span
(a 24-bit offset and a 24-bit length), so a longer source is refused by name — `error:
--emit-js: the source is N bytes, over the 16777215 that 24-bit token spans address; nothing
written`, exit 1. Before 6.7.20 a span past 16 MiB wrapped: text came from the wrong offset and a
plain function read as `async`, at exit 0. `--lex-ts` and `--parse-ts` decode no span and keep
the 24 MiB source cap. See CHANGELOG [6.7.20].

A file has at most 262,143 tokens (`line N: ts lex error, code 2`), and 87,381 names, literals, operators and other
nodes, 131,072 places in lists and 8,192 items in the lists open at one time (`line N: a file with more syntax than the
front end's tables hold is not supported`). Before 6.8.4 the tokens past the first cap were left out, and a file whose
statement ended there was written without the rest, exit 0. What is nested has a bound too: about 8,000 elements of JSX
in one another (`line N: ts lex error, code 21`), and otherwise what 7 MB of stack hold, on x86_64 some 8,000 brackets
or 2,500 templates (`line N: syntax nested this deep is not supported`); it was a crash. Pinned by
`tests/gates/toolchain/emit_js_size_caps.sh`.

### Platform & Build Support

`cycc --lex-ts`, `--parse-ts` and `--emit-js` run the TypeScript front end on **every
compiler** — x86_64 and aarch64 Linux, both macOS compilers, Windows `cycc.exe`, the
`cycc_aarch64` / `cycc_win` cross compilers and `cycc_riscv64` (6.8.1) — with the same exit codes, diagnostics and JS
bytes as x86_64 Linux (6.7.15). Each reads stdin, or the file named after the flag
(`cycc --emit-js app.tsx`; on Windows a quoted path and a non-ASCII name work, the command
line split as `CommandLineToArgvW` splits it). `ts_test_runner` therefore works on every
POSIX install. The cx compiler (`cycc_cx`) has no TS front end.

The compilers that run on Linux (`cycc`, `cycc_aarch64`, the aarch64 native `cycc`, `cycc_riscv64`, the
Linux-hosted `cycc_win` and `cycc_cx`) read their flags and that path whole: a command line of up
to 2,097,151 bytes is read in full, and a longer one is refused by name (`error: the command line
is longer than 2097151 bytes`, exit 1), never scanned cut. Since 6.7.21 they copy it — and read
their `CYRIUS_*` knobs and their `CYRIUS_HOME` / `HOME` — off the process's initial stack through
the same `_args_sp0` anchor a program's landing stores (see *Example: Cross-Platform Argument
Parsing*), so a compiler in a chroot without `/proc`, or with no free descriptor, still sees them:
there it read none (`cycc --version` compiled stdin into an ELF, `CYRIUS_PIE=1` and the CLI's
`--win` were ignored, and no stdlib include resolved). Only the seed's first compiler, which cybs
builds without the landing store, reads `/proc/self/cmdline` and `/proc/self/environ`.
Before 6.7.16 they read its first 255 bytes, so a path that ended past them was cut and the
cut name opened (`error: cannot open '<prefix>'` for a file that exists), and a flag past them
(`--version`, `--syntax-only`, `--allow-undef`, `--pie`) was ignored. Pinned by
`tests/gates/toolchain/emit_js_per_host_fork.sh` axis 5. See CHANGELOG [6.7.16].
The macOS compilers, and `cycc_cx` built for agnos, read their flags off the entry stack instead
(neither system has a `/proc`; see *The cx compiler on agnos*).

`cyrius build --target=js` runs on every POSIX host — arm64 macOS included since 6.7.16, where
the CLI refused it (rc 1, "runs this host's cycc, not the compiler another target selector
chose") because its default compiler is `cycc_aarch64`, not `cycc`. On Windows it **refuses by name**:
`cycc.exe` has `--emit-js`, but the CLI has no Windows spawn that writes the compiler's output
to a file — run `cycc.exe --emit-js app.tsx > app.js` directly.

> ⛔ Before 6.7.15 every compiler but x86_64 Linux's IGNORED the three flags and compiled the
> TypeScript as cyrius: `--parse-ts` on `let x: number = 1;` failed with a cyrius parse error,
> on `var x = 42;` it wrote an ELF to stdout with exit 0, and `ts_test_runner` reported every
> file as failed. Before v6.6.6 the CLI then renamed that binary over the `.js` and printed
> `OK`; 6.6.6 refused `--target=js` by name off x86_64 Linux. Pinned by
> `tests/gates/platform/ts_flags_every_driver.sh` and
> `tests/gates/toolchain/emit_js_per_host_fork.sh`. See CHANGELOG [6.6.6], [6.7.15].

### Limitations

- Single-file emission; no module bundling or tree-shaking
- No JSX component props typing validation (TS type-checking is lost)
- The TS parser is self-hosted (in every compiler but `cycc_cx`, since 6.7.15)
- No source maps

## Example Programs

See `programs/` for example programs (beside the toolchain's own tools and target probes):
- **CLI tools**: cat, echo, head, wc, grep, hexdump, tail, tr, uniq, sort, basename, cols, count, toupper, rot13, rev, nl, seq, tee, yes, true, false
- **Algorithms**: fizzbuzz, primes, sieve, collatz, ackermann, gcd, brainfuck, life, xor
- **Data structures**: struct_list (linked list), alloctest (heap), strtype (fat strings)
- **Systems**: bitfield (PTE/GDT/IDT), asmtest (18 mnemonics), points (nested structs + typed ptrs)
- **Kernel**: kernel_hello (VGA), isr_stub (interrupt patterns), boot_serial and
  boot_sbi (the x86_64 and the riscv64 `kernel;` program `scripts/qemu-boot-gate.sh` really boots
  under QEMU)

The AGNOS kernel itself is **not** in this repo — it lives in the separate `agnos` repo and
is built with this toolchain.

## Architecture

```
bootstrap/asm (29KB seed)
  → cybs (~24 KB bootstrap compiler)
    → cycc (modular compiler + IR)
      → cycc_aarch64 (Linux + macOS Mach-O cross-compiler)
      → cycc_win    (Windows PE32+ cross-compiler)
      → cycc_cx     (cyrius-x bytecode; run by programs/cxvm.cyr)
      → cycc_riscv64 (riscv64 Linux cross-compiler; in the release since 6.8.2)
      → the AGNOS kernel (separate `agnos` repo)
```

Current cycc size, IR pipeline state, and cross-compiler stats live in
[`docs/development/state.md`](../development/state.md). Per-release narrative
is in [`docs/development/completed-phases.md`](../development/completed-phases.md).
