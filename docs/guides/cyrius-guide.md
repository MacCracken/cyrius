# Cyrius Language Guide

> The complete reference for writing Cyrius programs and kernels.

## Contents

**The basics**

- [Quick Start](#quick-start)
- [Types](#types)
- [Number Literals](#number-literals)
- [Booleans](#booleans)
- [Variables](#variables)
- [Constants and `const fn`](#constants-and-const-fn)
- [Global Initializers](#global-initializers): what runs at the start, a name declared twice, top-level blocks
- [Known Limitations](#known-limitations)
- [Gotchas](#gotchas)

**Expressions and control flow**

- [Operators](#operators)
- [Math Builtins](#math-builtins)
- [SIMD Vectors](#simd-vectors)
- [Control Flow](#control-flow)
- [The if-expression](#the-if-expression)
- [Switch](#switch)
- [Switch Case Blocks](#switch-case-blocks)
- [Match](#match)
- [Defer](#defer)

**Functions**

- [Functions](#functions)
- [Multi-Return](#multi-return)
- [Tuples](#tuples)
- [Function Pointers](#function-pointers)
- [Closures](#closures)
- [Generic Functions](#generic-functions): generic structs and trait bounds too
- [Async / Await](#async--await)

**Data**

- [Memory](#memory)
- [Pointers](#pointers)
- [Structs](#structs)
- [Pointer-to-struct dot syntax](#pointer-to-struct-dot-syntax-v5817)
- [Strings](#strings)
- [Slices](#slices)
- [Enums](#enums)
- [Sum Types & Tagged Unions](#sum-types--tagged-unions): `Result`, `Option`, boxes, inline enums

**Errors**

- [`?` Propagation Operator](#-propagation-operator)
- [No try / catch: a design decision](#no-try--catch-a-design-decision)
- [Typed errors in the stdlib](#typed-errors-in-the-stdlib)

**Traits and derived code**

- [Traits and impl blocks](#traits-and-impl-blocks-670)
- [Trait objects: `dyn`](#trait-objects-dyn-678)
- [Derive Accessors](#derive-accessors)
- [Derive Debug](#derive-debug-6723)
- [Derive Serialize on a struct](#derive-serialize-on-a-struct)
- [Derive Serialize on an enum](#derive-serialize-on-an-enum-v6531)

**Files, projects and tools**

- [Includes](#includes)
- [Visibility: `private` / `public`](#visibility--private--public-v650-scoped-at-insertion-since-v6538)
- [Preprocessor](#preprocessor)
- [Attributes](#attributes)
- [Ref Directive](#ref-directive)
- [Project Structure](#project-structure)
- [Manifest keys](#manifest-keys-cyriuscyml)
- [Embedding data files](#embedding-data-files-embed)
- [Build Tool & Dependencies](#build-tool--dependencies)
- [Building](#building): a checkout, the size of an executable
- [Tests](#tests-test-scope--test-testcyml-676)
- [The bounds-checked mode](#the-bounds-checked-mode-678)
- [The execution-coverage mode](#the-execution-coverage-mode-6710)
- [Fuzzing with `--poison`](#fuzzing-with---poison)
- [Linter](#linter)

**The library**

- [String Standard Library](#string-standard-library)
- [Standard Libraries](#standard-libraries)
- [Allocators & Arenas](#allocators--arenas)
- [Protobuf](#protobuf-proto3-wire-codec)
- [AGNOS System Libraries](#agnos-system-libraries)

**The machine**

- [Syscalls](#syscalls)
- [Raw System Call Numbers](#raw-system-call-numbers)
- [How a Program Starts](#how-a-program-starts-arguments-environment-stack): arguments, environment, stack
- [Inline Assembly](#inline-assembly)
- [Where an `asm` Block Finds the Variables](#where-an-asm-block-finds-the-variables)
- [Kernel Mode](#kernel-mode)

**Targets**

- [Choosing a Target](#choosing-a-target)
- [Targeting Windows (PE)](#targeting-windows-pe): UEFI too
- [Targeting AGNOS](#targeting-agnos-ring-3-userspace)
- [Targeting riscv64 Linux](#targeting-riscv64-linux)
- [Position-Independent Executables (PIE)](#position-independent-executables-pie)
- [TypeScript / TSX → JavaScript](#typescript--tsx--javascript-cycc---emit-js)
- [Example Programs](#example-programs)
- [Architecture](#architecture)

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
  default that names a parameter or a type parameter of its own fn (`fn g(a, b = a * 2)`) is refused. A field that
  `offsetof(S, a)` names and the label of a named argument, `k(a: 3)`, are no parameter's name (6.8.8).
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
`fncallN`, for a bare `var b[N]`, and for a `*Str` (6.8.9; the first number was taken for the address of the header). An
array whose ELEMENT is that pointer type passes its element 0: `var ap: *i64[4]; tp(ap)`. An untyped parameter takes the
word. `&pa` of an array of `*Pt` is a `**Pt`. A generic's `*T` takes `T` from that element (6.8.9).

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
- into a `*Str` and a `Str` handle, every value whose declared type is `Str`: a call, through `&f` too, a method, a field, a
  name;
- into a `*S`, a handle of the struct `S`, and the name of an array of `*S`, which is its first element. (An if-expression
  whose branches are handles gives the struct: [The if-expression](#the-if-expression).)

A generic's body is asked at the types that it is called with: `s = x;` with `x: T` and `s` a `Str` says nothing until
something calls it at an `i64` (6.8.8).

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
- **A pointer to that struct is such a value**, in every spelling (6.8.9): with a field `t: T`, `MT { &t2, 1 }` copies t2, as
  `MT { p, 1 }` with `p: *T` does, and the address of another struct is refused. But a first leaf that is itself declared a
  `*Z` takes a `*Z`, and what points at no struct (`&buf`, `&n`, a `*i64`, an untyped word) goes into the first leaf. To
  keep a struct's address in a number, go through a name without a type: `var w = &t2; MT { w, 1 }`.
- ⚠ **`Item { &head, 5 }` copies `head`** where `l: Link` is the field that it fills, the first or a later one, and `struct Link { next: *Link; }`. Through 6.8.8
  it was the address for `next`. Both readings take the same elements, so the compiler warns: write `Item { head, 5 }` for
  the copy, or `var w = &head; Item { w, 5 }` for the address. With two such fields in Link, `Item { &head, &head, 5 }` is
  *an element too many: '&head' fills all of 'l' ..*.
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
| `alloc(..)`, `&x`, the name of an array of `*S8`, an untyped value, a call that returns a `*S8` or an untyped value, a call through a fn pointer in a variable | a handle |
| an integer | a handle to that address: `0` is the null handle, and `var a: Num = 1;` points at address 1 (write `Num { 1 }`) |
| another handle | a second handle to the same struct |
| the address of ANOTHER struct, a pointer to one, a handle of one, `&p` of a pointer or a handle | refused |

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
| a struct value: an inline variable, a by-value parameter, a struct-typed field, `*p` | a struct value, a handle, a `*P3` (a name, a field, a call, `p + 1`), `*p`, `&l`, the address of an array of the struct, the name of an array of `*P3` (its first element, 6.8.9), an if-expression of these pointers | the struct is copied |
| a handle, a `*P3` | a struct value | copied INTO the struct that the left side points at; it still points there |
| a handle, a `*P3` | a handle of a P3, a `*P3`, `&l`, `alloc(..)`, an untyped address, `0` | rebound: it points at the other |
| a `*P3` slot reached through a dereference or a field, `*ppq`, `w.pq` | a struct value | copied into the struct that the slot points at |
| a `*P3` DECLARED from an inline struct value, a literal's `*P3` element, `return s;` from a fn returning `*P3` | an inline struct value or a struct-typed field | takes its ADDRESS |

- **It is so in a fn, at top level and in a `for` step.** At top level a call, method or operator result over 8 bytes
  has no frame to land in and is refused.
- **Another struct's value, pointer or handle is refused by name**: *cannot copy '&z' into a variable of a different
  struct/vector type: 'q'*, *cannot copy 'mkq' into a struct field of a different struct type: 's'*. So is a pointer of
  another depth: `&p` of a pointer or a handle, a `**P3`. Through 6.8.7 a handle of another struct, `a = hz;`, was bound and
  read the other struct's fields as its own (6.8.8). A `Str` and a call that returns one are handles too. To lay a P3 over
  another struct's memory, go through an untyped name: `var w = hz; a = w;`.
- **A call that returns several values is no struct**: *a multi-value call 'mk' is not assigned to struct 'P2' - bind it
  first*.
- **What points at no struct is one word**, stored in the first field: the address of a scalar, a tuple, a vector or an
  array of numbers, a `*i64`, an untyped word.
- **An if-expression whose every branch points at the struct is that pointer** (6.8.8): `q = if (c) { &l } else { p };` copies
  the struct that is chosen. Through 6.8.7 the address went into the first field of `q`. With a branch that has no type (`0`,
  an untyped word) the whole is one word.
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
destination is wanted: an inline struct, an inline `Str`, a typed pointer (`**(&p)` is `*p`), an array of structs or of
pointers (its first element), and a scalar at its own width and type — a narrow integer, an `f64` / `f32`, a `bool` — a
closure's captured copy too. `*(&x) OP= v` is judged as `x OP= v` is. `*(&h)` of a handle is the word in its slot. `&x + n`
is a byte address, so `*(&x + 8)` is the word there.

With `var pa: *S[2]`, `*(&pa)` is a `*S`, as `*(&p)` is with `p: *S` (6.8.8): `(*(&pa)).b` is a field, `**(&pa)` the struct,
`*(&pa) + 1` one S further, and a `**T` parameter of a generic takes S from `&pa`. The second element is a word,
`load64(&pa + 8)`: `var h: S = load64(&pa + 8);` binds a handle to it.

The name `pa` is that first element too, so `*pa` is the struct that it points at, as `*p` is (6.8.8): `var o: S = *pa;`,
`(*pa).b`, `*pa = o;`, and `*pi` of a `*i32[2]` is an `i32`. `pa + n` is n bytes further, not n structs. Where a struct is
taken, `pa` is that pointer as well (6.8.9): `o = pa;`, `w.s = pa;`, `return pa;` and `take(pa)` copy the struct that it points
at, as with `p`. Through 6.8.8 the two assignments stored the address in the first field. `var h: S = pa;` declares a handle, a
second name of that struct. A local array is not zeroed, so store a pointer in it first; a global one starts with null
pointers.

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
| untyped | an `S`'s first word; an address | an `S` over 8 bytes as the operand of an operator (6.8.9) |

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
  does, and is made into one: `o + "abcd"` with a `s: Str` passes the `Str`, `o * t` and `o * (3, 4)` a tuple, `o - &s` forms
  the `dyn` (6.8.8). Two literals in a row are one, so `o + "ab" + "cd"` is `o + "abcd"`. A vector is no operand: call the fn
  by its name. A struct over 8 bytes is passed by address: a write through a `*T` first parameter reaches the field or the
  pointee. Its parameter needs a type (6.8.9): *an operator passes no struct over 8 bytes to a parameter without a type - 'p' is
  the struct 'P3', passed to parameter 'x' of 'P3_sub': declare it 'x: P3' or 'x: \*P3', and read its fields*. So it is
  for an inline `Str`. Through 6.8.8 it took the address of a name and the first word of a field or a call. ⚠ In a body written for
  the address, `load64(x + 8)` is another place once x is a `*P3`, which steps whole structs: write `x.y`.
  A parameter declared an integer, a float or a `cstring` refuses such a struct, on the left as on the right and
  in the call: *a struct value cannot be passed to an integer parameter - 'p' is the struct 'P3', passed to parameter 'x' of
  'P3_sub': declare it 'x: P3' or 'x: \*P3', and read its fields*. Through 6.8.8 the left one passed its address. An
  inline `Str` gives such a parameter the address of its bytes, as in the call. A `bool` parameter refuses a struct of any size.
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
| `var q: *Z = *(&pa);`, `vz(**(&pa))`, `vz(*pa)`, `var n: i64 = *pa;`, `pa` an array of `*P` (6.8.8) | `*(&p)`, `*p` with `p: *P` |
| `MT { &z, 1 }`, `MT { gpz(), 1 }`, `MT { pz + 0, 1 }`, the field a struct and z another one (6.8.9) | `MT { pz, 1 }` with `pz: *Z` |
| `h = hz;`, `var h: P = hz;`, `s = hz;`, a handle of another struct into one, a `Str`'s too (6.8.8) | `h = pz;` |
| `var x: P = &p;`, `o = &p;`, with `p` a `*P` or a handle | `var x: P = pp;` with `pp: **P` |
| `w.st = &g;`, `W { gp, 1 }`, `*ps = hz;`, `return &g;`, where a `Str` is wanted and the value points at another struct (6.8.8) | `s = &g;`, and `w.s = &g;` into another struct's field |
| `s = ("ab");`, `w.st = "ab";`, `W { KS, 1 }`, `return if (c) { s } else { "ab" };`, `(Str, i64)`'s `return ("ab", 1);`, `KS` a string const (6.8.8) | `var s: Str = "ab";` |
| `var s: Str = p;`, `s = w.c;`, `w.st = nmc();`, `return p;`, `s, n = f();`, the value declared `: cstring` (6.8.8); `tl(p)`, `o.m(p)`, `o + p` for a `Str` parameter, and `p + 1` in each of these places (6.8.9) | `var s: Str = "ab";` |
| `pst = u;`, `x.pst = u;`, `*pp = u;`, `var pst: *Str = u;`, a `*Str` and `u` a struct of 8 bytes or less (6.8.8), or `u + 1` that gives one (6.8.9) | `pz = u;` with `pz: *Z` |
| `var h: *Z = *p;`, `var h: *Z = mk1();`, `var pst: *Str = o;`, with `p` a `*P`, `o` a `P` and `mk1` returning a struct of 8 bytes (6.8.9) | `h = *p;`, `h = mk1();`, `pst = o;` |
| `var q: *S = if (c) { h } else { k };`, `tp(if (c) { h } else { k })`, two handles of a struct of 8 bytes or less (6.8.9) | the same with a wider struct |
| `tp(a)`, `tp(b)` with `p: *Str`, `a: i64[2]`, `var b[16]` (6.8.9) | `tq(a)` with `q: *P` |
| `a, h = f();`, `f` declared `: (i64, *Z)`, into a handle of a `P`; a `Str` among the values, into one (6.8.8) | `h = pz;` with `pz: *Z` |
| `o = callptr(&mks);`, `o = *s;`, `w.s = *s;`, `take(*s)`, and for a pointer to another struct `H { *s, 1 }`, `return *s;`; `mks` returns a `Str`, `s` is one or a `*Str`, `o` another struct (6.8.8) | `o = mks();`, `take(s)` |
| `p - q` with `fn P3_sub(x: i64, y: P3)` and a P3 of more than 8 bytes (6.8.9) | `P3_sub(p, q)` |
| `o + two()`, `o + callptr(&two)`, `o + *pz` (6.8.8) | `P_add(o, two())`, `P_add(o, *pz)` |
| `take(f)`, `take(w.f)`, `P_mul(o, f)`, `f` a float and the parameter a tuple (6.8.9) | `take(1.5)`, `o * f` |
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
| `\a`           | `0x07`         | alert (BEL)                          |
| `\b`           | `0x08`         | backspace                            |
| `\f`           | `0x0C`         | form feed                            |
| `\v`           | `0x0B`         | vertical tab                         |
| `\x##`         | one byte       | exactly 2 hex digits, e.g. `\x1b`    |
| `\u####`       | 1-3 UTF-8 b    | exactly 4 hex digits (BMP)           |
| `\u{...}`      | 1-4 UTF-8 b    | 1..6 hex digits, up to `\u{10FFFF}`  |
| `\` + newline  | `0x0A`         | KEEPS the newline (not a C splice)   |

That is the whole list. **Any other byte after a `\` is an error** (`unknown string escape`, pointing at the backslash),
and so are bad or missing hex digits, an unclosed `\u{`, a surrogate (`D800..DFFF`) and a codepoint over `U+10FFFF`. A
`\` at the end of a line keeps its line feed (`\` + CR LF keeps both bytes): the string is not joined to the next line.
UTF-8 bytes in the source are passed through: an escape is optional, not required.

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

Two or more string literals joined by `+` are **one** literal: the bytes of each piece in order, one NUL after the last,
interned once. `"ab" + "c"` is `"abc"`, the same pointer. This is how a long message fits the line:

```
var usage = "usage: klug [-w|--warn] [-e|--err] [-h|--help]\n" +
    "  (no flags)   dump the whole kernel log\n";
println("With no operand, reads stdin. With several, a total line is printed. " +
  "With no count option, lines, words and bytes are shown.");
var t = "a"
    + "b" + "c";      # the `+` may end a line or begin the next
```

- **Between the pieces** only spaces, tabs, line breaks and `#` comments may stand, around one plain `+`. Any number of
  pieces; empty ones are fine.
- **Each piece is complete before it joins**: an escape never crosses a boundary (`"\x4" + "1"` is an error).
- **What stops a join** is an include boundary, an attribute word (`#assert`, `#inline`, …) between the pieces and, for
  a literal opened on a line that carries an attribute, that line's end: `#assert 1 == 1, "a" + "b"` joins, but a piece
  on the next line does not. An `#ifdef` between pieces joins with the arm that the preprocessor kept.
- **A pair split so is refused** at its `+`:
  `string literals joined by '+' must be separated only by spaces, line breaks and comments (an include boundary, an attribute, or the end of an attribute line ends the join)`.
- **Not joins**: `"abc" + 1` is a pointer offset (`load8("abc" + 1)` is `b`), a char literal never joins (`"a" + 'b'` is
  the pointer plus 98), and `"a" "b"` is a parse error.
- **Formatting**: at paren depth 0 a line continuing a join is canonical one step (+4) past its statement; inside parens
  the usual continuation rule applies (2 per open paren, 4 accepted). `cyrius fmt` never joins or splits pieces.
- ⚠ **Compiler source cannot use it**: `src/` and the `lib/` files that the compiler includes are also compiled by cybs,
  the seed's bootstrap compiler, whose lexer has no join.

## Slices

```
include "lib/slice.cyr"

fn slices_demo(fd): i64 {     # a slice is a fn-local
    # Two equivalent type forms:
    var s: [u8] = 0;          # bracket form
    var t: slice<i64> = 0;    # ident form

    # Slice points at backing storage. Convention: ptr@0, len@8.
    var data[5];
    store8(&data, 65); store8(&data + 1, 66);  # ...
    slice_set(&s, &data, 5);

    # Bounds-checked indexing, at the element's width.
    # Out-of-range / negative idx → exit 134 + "slice bounds violation\n" to stderr.
    var b = s[0];           # = 65
    var c = s[1];           # = 66

    # Element stores (6.7.8) — checked the same way, in every build.
    s[1] = 90;              # one byte: data[1]
    s[1] += 2;              # every compound operator: 92
    for (var i = 0; i < 4; s[i] = 0) { i = i + 1; }   # the for step too

    # Dot-syntax field access. .ptr / .len only — other names error.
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

    # Slice-typed wrapper helpers — they take slice POINTERS.
    sys_read_slice(fd, &s);                 # read up to s.len bytes into s.ptr
    slice_copy_bytes(&q, &s);               # copies min(q.len, s.len) bytes into q
    var same = slice_eq_bytes(&q, &r);      # content equality: 1
    return 0;
}
```

**What a slice takes (6.8.5).** A slice is a view: two words, a pointer and a length, over elements that someone else
owns. It is good as long as they are.

| Source | Gives |
|---|---|
| a slice's name, `var r: [T] = s;`, `r = s` | both words: a second view of the same elements |
| the address of an array with an element type, `= &b` with `var b: U[N]` | `b`'s address, and N as the length |
| the constant `0` | an empty slice |
| anything else | refused: *'p' has no length - write slice_set(&u, p, n)* |

- The elements have to have one width, since a length counts them: an `[i64]` into a `[u8]` is *slice 's' has 8-byte
  elements and goes into a slice of 1-byte ones*. `[i8]` and `[u8]` take each other, and each reads as it is declared.
- A `Str` is the address of its header, not of its bytes, so it is refused with its own advice: *'st' is a Str, not a
  slice - write slice_set(&u, str_data(st), str_len(st))*. For a `Vec` use `vec_as_slice(&u, v)`.
- In a closure `s` is the slice that it captured, with the length it had then, and `&b` the closure's copy of the array.
- Where a word is wanted a slice's name is its pointer: `var q = s;`, `f(s)`, `s + 8`. In a closure that captured `s`,
  write `s.ptr`.

**Reads.** `s[i]` loads the element at `s.ptr + i * sizeof(T)` at T's width, after checking `i` against `s.len`. An
`[i8]` / `[i16]` / `[i32]` element is **sign-extended**, a `u8` / `u16` / `u32` one zero-extended; an `f64` / `f32` /
`bool` element is read as an untyped word, its bits. An index out of range prints `slice bounds violation` and exits
134, in every build (the [bounds-checked mode](#the-bounds-checked-mode-678) prints its own line, with the same exit).

**Stores.** `s[i] = v`, `s[i] OP= v` and a `for` step store at T's width, checked in the same way, and the value is
judged as a store into an element of `T` is: an f64 into an `f32` rounds, a `bool` takes only a boolean, a wider integer
warns. `OP=` on an `f64` / `f32` / `bool` element is refused, for the read gives an untyped word: write `s[i] = v`.

The index is evaluated first, then `s.ptr` and `s.len`, so an index that changes the slice is checked against what it
left; and a store's check comes before its value: `s[9] = f()` on a shorter slice stops, and `f` does not run.

**The element** is any type that a local takes: a scalar, a pointer (`[*T]`, `[**i64]`, `[*fn(i64): i64]`), `Vec<T>`, a
struct, a generic instance (`[Box<i64>]`), a generic's `T`. A tuple, a `dyn` and a slice are refused. `s[i]` on an
8-byte struct element reads its word, on a 16-byte one its address; an element of any other width is refused, and so is
a store into a struct or `u128` element: work at `slice_ptr(&s) + i * sizeof(T)`.

**Slices are fn-locals.** `[T]` / `slice<T>` declares a `var` in a function, a closure or a generic instance. Every
other position is refused by name: a parameter (pass `&s` and read `slice_ptr` / `slice_len`, or the pointer and the
length), a return type, a struct or union field, a pointer to a slice, a global in the declaration section, a type
argument, a tuple element.

- A top-level `var s: [T]` AFTER the first top-level statement is a 16-byte global, used through the helpers:
  `slice_set(&s, ..)`, `slice_ptr(&s)`, `slice_len(&s)`. It takes no subscript.
- A closure reads `s.len` and `s.ptr` of a slice that it captured, from its copy. A subscript and a store into a field
  are refused there: pass `slice_ptr(&s)` / `slice_len(&s)`, or declare the slice in the closure.

**`slice` is not reserved.** A program may declare its own `struct slice`; the name is then that struct everywhere, and
the built-in slice is `[T]`.

A `Str` and the first 16 bytes of a `vec` have a slice's layout, so they pass to `slice_ptr` / `slice_len` / `slice_eq`
as they are. See `lib/slice.cyr` for the full helper list.

## The bounds-checked mode (6.7.8)

Off by default, the **bounds-checked mode** checks every subscript at run time — `a[i]` on a typed array, `s[i]` on a
slice, `p[i]` on a typed pointer — and stops the program at the first index out of range, naming the file and the line
that the subscript is written on. It is switched on for a whole program; a program built without it carries not a byte
of it.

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

Without the mode the sixth store lands in the spare bytes of the array's 8-byte slot, nothing is reported, and the
program exits 0.

**Switching it on.** Four spellings, one precedence — highest first:

| Rung | Spelling | Off |
|---|---|---|
| argument | `--bounds` on `cyrius build` / `run` / `test` / `fuzz` (`run`: before the source) | — |
| environment | `CYRIUS_BOUNDS=1` — read by every compile, `cycc` included | `CYRIUS_BOUNDS=0` |
| manifest | `bounds = true` under `[build]` (build / run / test / fuzz) | `bounds = false` |
| source | a `#bounds` line in the entry file's leading block | — |

So `CYRIUS_BOUNDS=0` or `[build] bounds = false` turns a `#bounds` program's mode off. `CYRIUS_BOUNDS` unset or empty is
no rung; any value but `0` / `1` is refused by name (`CYRIUS_BOUNDS must be 0 or 1 (or unset): <v>`).
`cyrius build --print-config` shows the resolved `build.bounds` and the rung it came from. With the mode on, the
compiler predefines `CYRIUS_BOUNDS` for `#ifdef`, in every file; a plain `#define CYRIUS_BOUNDS` switches nothing.

`#bounds` is honoured only in the entry file's **leading block**: before it may stand blank lines, `#` comment lines and
`include "…"` lines.

```
# tool.cyr — checked in every build
include "lib/io.cyr"
#bounds

fn main(): i64 { ... }
```

Anywhere else — after code, inside an `#ifdef`, in an included file, in a `[build] modules` file — the line is refused
by name: it switches the whole program, so a library must not be able to. The mode is refused for a kernel or EFI image
(`kernel;`, a bare-metal `--target`, `CYRIUS_TARGET_EFI=1`: a violation would have no stderr and no exit) and for a
`shared;` / `object;` build (the checker would be defined in every object). Every hosted target carries it: Linux on
x86-64, aarch64 and riscv64, macOS (arm64, x86-64), Windows, agnos and cx.

**What is checked.**

| Subscript | Checked against |
|---|---|
| `a[i]` on `var a: T[N]` — local, global, static-storage local, capture, a generic `T[N]` instance | the declared `N`: `0 <= i < N` (a `u8[5]` is 5 elements, not its 8-byte slot) |
| `s.w[i]` on a field `w: T[N]` — of a struct value, through a `*S`, a chain, a capture | the declared `N`, as above |
| `s[i]` on a slice — read, `=`, `OP=`, the `for` step | its length: `0 <= i < s.len` |
| `p[i]` on a `*T` — a name, `h.p[i]`, `f()[i]`, `o.m()[i]` | a NEGATIVE index only — a pointer has no extent; `slice<T>` is the checked spelling |

A subscript is checked wherever it is written, once its index is evaluated and before it is used. **Not checked:**
`load*` / `store*` at an explicit address, `*p`, and `*(p - 1)`, the spelling for a deliberate step before a pointer.
`vec` and `lib/bounds.cyr` keep their own checks (exit 1). A redeclared global array (`var A: u8[5]; var A: u8[6];`, one
storage) is the FIRST declaration's array: its `N` and its element type.

**A violation** prints one line on stderr and exits **134**:

```text
bounds: index 5 out of [0, 5) at <source>:12
bounds: index -1 out of [0, ...) at src/ring.cyr:40      <- a *T: no length to print
```

The file is named as every compiler diagnostic names it: `<source>` for the entry file, an included file by its include
path. The line is the one that the subscript is WRITTEN on: an `#inline` fn's body, a generic instance and a `for` step
name their own line, not their caller's.

**Constant indexes — in every build.** An index made only of integer literals, `+ - *`, parentheses and names that
resolve to an integer `const` or an enum constant is judged at compile time, mode or not. In range, no run-time check is
emitted. Out of range, it is a warning in every build and an **error** under the mode:

```text
warning:<source>:4:6: index 5 is out of range [0, 5) for 'a' (an error under the bounds-checked mode)
```

(a `*T` or a slice: `index -1 is negative for 'p'`). `/`, `%`, shifts, calls and variables make the index a run-time
one.

**`@unsafe { }` turns the check off** for a subscript whose `[` lies inside the block (a constant out of range there is
a warning, not an error). The block is LEXICAL: an `#inline` fn that subscripts keeps its check when it is called inside
`@unsafe`. A `#naked` fn cannot make the checker's call, so a checked subscript in one is refused by name under the mode
(`the bounds check is a call, which a #naked fn cannot make - wrap the access in @unsafe { }`).

**Cost.** Each checked access is a call into the checker, six small fns that the compiler appends to the program when
the mode is on (the `__cyrius_bounds_*` names are the compiler's); an in-range constant index costs nothing. Those that
the program never reaches are taken out with its other dead code. Measure a hot loop under the mode before shipping it
on.

## The execution-coverage mode (6.7.10)

Off by default, the **execution-coverage mode** gives every fn body a hit counter and, when the program exits, appends
the fns it entered — and how many times — to a file. It answers what a reference count cannot: whether a fn that a test
names was ever run. `cyrius coverage --exec` ([Build Tool & Dependencies](#build-tool--dependencies)) builds and runs a
project's tests and programs this way and reports the executed figure; the mode itself is a compiler switch, so any
compile can use it. A program built without it carries not a byte of it.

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

**Switching it on.** Two environment variables, read by every compile — `cycc` itself, and so every `cyrius` verb that
compiles:

| Variable | Value | Effect |
|---|---|---|
| `CYRIUS_COVERAGE` | `1` | the mode on |
| | `0`, unset or empty | off |
| | anything else | refused by name: `CYRIUS_COVERAGE must be 0 or 1 (or unset): <v>` |
| `CYRIUS_COVERAGE_FILE` | a path | **required** with the mode: the file the program appends to when it exits |

There is no default file: with a predictable name, a program run in a shared directory would append to whatever a
planted symlink there names. A missing or empty `CYRIUS_COVERAGE_FILE` is refused by name
(`CYRIUS_COVERAGE=1 needs CYRIUS_COVERAGE_FILE=<path> …`), and so is one over 255 bytes
(`ignoring CYRIUS_COVERAGE_FILE: its value is longer than 255 bytes`, then the same refusal). The path is fixed into the
binary when it is compiled, and the program opens it when it exits, a relative path against its working directory at
that moment: give an absolute one. The file is created (mode 0644) when missing and opened for append, so each run adds
a block. The compiler never writes it.

There is no source spelling and no `--coverage` flag on `build` / `run` / `test`: `cyrius coverage --exec` sets both
variables for each entry that it builds. With the mode on, the compiler predefines `CYRIUS_COVERAGE` for `#ifdef`; a
plain `#define CYRIUS_COVERAGE` switches nothing. The mode is refused by name for a kernel or EFI image (no process exit
to dump at) and for a `shared;` / `object;` build (no exit of its own, and the counters would be defined in every
object). It combines with the [bounds-checked mode](#the-bounds-checked-mode-678). Every hosted target carries it: Linux
on x86-64, aarch64 and riscv64, macOS (arm64, x86-64), Windows, agnos and cx.

**The dump.** Each process that dumps appends one block of whole lines:

```text
# cyrius-coverage 1
<count> <file>:<line> <name>          <- a fn entered <count> times (count >= 1)
- <file>:<line> <name>                <- a #naked fn: not instrumented, ran or not
```

- A fn never entered has no line.
- `<file>` is named as every compiler diagnostic names it: `<source>` for the entry file, an included file by its
  include path.
- `<line>` is the line of the `fn` keyword. A closure's is its closing `|` (or its `||`);
  a fn a `#derive` writes has no `fn` of its own and is named at its struct's closing `}`.
- `<name>` is the name the compiler registers: `P_sum` for a method, `gen$i32` for `gen<i32>` (an `i64` instance is
  `gen` itself; a struct type argument is its name, `gen$Pt`, and one named exactly like a scalar is marked, `gen$.f64`
  for a `struct f64`), `f$impl` for an `async fn f`'s body, `__clNNNNN` for a closure (the number is an index, so it
  moves as fns are added).
- The counts are this process's. A dump that cannot open its file writes nothing and says nothing.

**What is counted.** Every fn body the program compiles: fns, methods, generic instances, the fns a `#derive` writes,
closures, and an `async fn`'s body — once per future, when it first runs, never per resume. An `#inline` fn's body is
copied into each caller, so each copy counts as an entry. A self tail call counts. Not counted: the async and
enum-variant constructors, the compiler's own `__cyrius_` fns, and `#naked` fns, which are listed with `-`. A fn's
counter is bumped after the frame, the parameters and the by-value struct copies, before its first statement.

**When it dumps.**

- when the program falls off the end of its top level, or the `main` it defines returns;
- when the program makes an exit syscall whose NUMBER is a compile-time constant — a literal, a `const` or an `enum`
  value: `sys_exit`, `sys_exit_group`, `panic`, the stdlib's aborts, a bounds violation's exit 134,
  `syscall(SYS_EXIT, main())`. The dump runs after the syscall's arguments are evaluated, so `syscall(60, f())` counts
  `f`.

The exit numbers are the target's own:

| Target | Exit numbers |
|---|---|
| x86-64 Linux, x86-64 macOS, cx | 60, 231 |
| aarch64 Linux, arm64 macOS | 60, 93, 94 — a raw 231 is `munlockall` on aarch64 Linux, not an exit |
| riscv64 Linux | 60, 1093, 1094 — a raw 231 is not translated there (it returns -38, with a warning) |
| Windows | 60 — a raw 231 is not rerouted there (it returns -38 and the program goes on); `sys_exit_group` issues 60 |
| agnos | 0 |

**What it cannot see.** These end a run without writing a block: an exit through `asm`, an exit syscall whose number is
a run-time value (`var n = 60; syscall(n, 0);`), an exit inside a `#naked` fn, a successful `execve`, a signal, a crash
and a kill. `cyrius coverage --exec` fails such a run by name: it `exited 0 but left no coverage record`.

**Threads and fork.** The counters belong to the process. `lib/thread.cyr` workers leave through raw `asm`, so the
process's own exit writes one block that holds every worker's entries. The increment is not atomic: two threads entering
one fn at once can lose a count, but an entered fn never reads 0. A thread that ends itself with `sys_exit` (on Linux,
the exit of that thread alone) writes a block of its own. A forked child starts with its parent's counts and appends its
own block when it exits, so the counts from before the fork appear in both. Only whether a fn was entered is stable from
run to run, and that is all that `cyrius coverage --exec` reads.

**Per target.** The dump opens its file through the routes every target already has: `O_WRONLY | O_CREAT | O_APPEND` on
Linux, Windows and cx, the Darwin flags (0x209) on macOS, and on agnos `AO_WRONLY | AO_CREAT | AO_APPEND` followed by a
seek to the end (a kernel before 1.58.0 ignores `AO_APPEND`). cx takes no `#naked`, so such a fn is an ordinary counted
one there. `cyrius coverage --exec` runs host binaries only.

**The compiler itself.** `cyrius coverage` measures what a project's programs enter, never the compiler. In the cyrius
checkout, `cyrius run programs/dev/cccov.cyr --jobs 4` builds the compiler in this mode, has it compile the `.tcyr`
corpus and itself, and lists the `src/` fns that no compile entered.

**Reserved names.** The dump is four fns the compiler appends to the program — `__cyrius_cov_cp`, `__cyrius_cov_num`,
`__cyrius_cov_w` and `__cyrius_cov_dump`; the `__cyrius_` prefix is the compiler's, as for the bounds checker. Under the
mode a program's own fn whose name starts `__cyrius_` gets no counter and no line, and one that reuses a `__cyrius_cov_`
name is replaced by the compiler's (the `duplicate fn` warning names it).

**Cost.** Each fn body gains its counter bump (31 bytes of code on x86-64) and the image 8 bytes of counter per fn plus
the fn map — the dump path and one `<file>:<line> <name>` line per fn. Built under the mode, `cycc` itself is about 38 %
larger and compiles itself about 20 % slower (measured at 6.8.7).

## Traits and impl blocks (6.7.0)

A **trait** declares a method set; an **impl** gives a type those methods. Dispatch is static — a method call is a
direct call to a mangled name, as [ADR-004](../adr/004-convention-based-dispatch.md) set out;
[ADR-007](../adr/007-traits.md) records the trait design.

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

- **Where they stand.** Traits and impls go in the declaration section, before the first top-level statement, like
  `struct` and `enum`. A trait may be declared above or below its impls, and an impl above or below its struct.
- **`impl X for T` is checked.** An undeclared trait, a method that `X` does not declare, a different parameter count, a
  different return type and a required method left out are errors that name the trait: *'P.c' returns i64, trait 'T'
  declares f64*. Return types are compared by the type that a name resolves to, and no annotation is an `i64`. Parameter
  types are not compared.
- **An impl header is `impl Type {` or `impl Trait for Type {`**, and the body holds only `fn` definitions, with the
  directives and `pub` / `public` before one. Anything else is one error at it (*an impl body holds only `fn`
  definitions - in impl 'A'*), and the rest is read on. A generic method takes its own list:
  `fn m<T: Show>(self, v: T)`.
- **A member's signature is parsed where the trait declares it**, with a `fn` definition's grammar and messages, whether
  or not an impl uses it: the parameters, their types, the bounds of its own type parameters, and the return type, which
  is held to a fn's return set (`fn a(self): u8;` is *type 'u8' cannot be a fn return type*). The body of a default that
  no impl inherits is read for its syntax only.
- **Parameter defaults.** A trait's methods take none, and neither does a method of `impl X for T`. An inherent `impl T`
  method may declare them (see [Default and named arguments](#default-and-named-arguments-677)).
- **Defaults** (a member with a body) are instantiated for every impl that does not define its own: each impl type gets
  its own copy, so `self.show()` inside one calls that type's `show`.
- **Names.** A method is `T_m`; every trait method is also `T_Trait_m`. If **two traits** give `T` an `m`, the plain
  `T_m` / `p.m()` is ambiguous and refused (the error names a qualified spelling): call `T_A_m(p)` or `T_B_m(p)`. Inside
  an impl or default of one of those traits, `self.m()` means that trait's own. An inherent `m` keeps the plain name:
  `p.m()` picks it, the trait's is `T_Trait_m`. A **diagnostic** names a method `T.m` and a generic call `g<i32>`. A
  method call's argument count is that of its parentheses, without `self`: `'Point.norm1' expects 0 arguments, got 1`
  for `p.norm1(5)`.
- **`self`.** Untyped, it is a `*T`: fields read and write through it (`self.x = 1` changes the receiver). Arithmetic on
  it is refused: write `self.field`, or declare `self: *T` when you do want element steps. `self: T`, typed by value, is
  a copy, as for any struct parameter.
- **`var q: T = p;` with `p: *T` copies `*p`** at every size; write `var q: *T = p;` to alias.
- **Methods on nested fields and chains**: `b.v.sum()`, `p.v.sum()` through a pointer, `mk(3).v.sum()` on a call result,
  `c.w.v.scale(2);` as a statement. The field's address is the method's `self`, so a write through it lands in the outer
  struct. A `: Str` field is a handle, so its method takes the field's VALUE, the header: `w.s.len()`, `mk().s.len()`,
  `w.s.print();`.
- **Trait objects** — run-time dispatch through a vtable that the compiler builds and checks — are `dyn Tr`, the next
  section. `lib/trait.cyr` stays as an unchecked library pattern.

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
| a **declared** scalar — a local, global or parameter annotated with an integer type, `f64`, `f32`, `bool`, an enum or `cstring`; `*(&x)` / `*&x` of a narrow integer, `f64`, `f32` or `bool` one | the annotation | the **value** |
| a literal: `5`, `-5`, `'A'` (`i64`), `2.5` (`f64`), `true` / `false` (`bool`) | as listed | the value |
| another dyn of the same trait (a name, a field, a call returning one) | — | a copy |

Parentheses around the whole source change nothing. A field is read through any head: `p.o`, `w.hp.o`,
`mk().o` (a call's struct result), `gp().o` (a `: *H` call), `w.m().o`, `(*pw).o`. At top level a head
whose struct result needs a frame (`mk().o`) is refused as that call is anywhere there. A call through
a fn pointer written `&f` — `fncall1(&mkd, &q)`, `callptr(&mkd, &q)` — is the call `mkd(&q)`; a callee
held in a variable is unknown, and its result is refused.

`T` must implement `Tr`: otherwise the forming is refused, naming the missing `impl Tr for T`. A dyn of
another trait is refused by name (*a dyn is copied only into a dyn of its own trait*). A scalar impl
(`impl Num for i64`) receives the value as `self`:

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
- a closure's captured name: bind it to a declared local of its type first. The refusal names it —
  `var n: f64 = k;` for a captured f64, `var n: P = k;` then `&n` for a captured struct;
- any other expression — `alloc(..)`, arithmetic, a string literal, an enum constant, `&a + i *
  sizeof(T)`, a call returning an `i64`: bind it to a declared variable first (`&a[i]` and `&h.f` are
  not expressions at all — refused by name);
- a value in a struct literal, `H { &q }`: form the dyn first (`var d: dyn Tr = &q;`) and write `H { d }`;
- at top level, forming into an assignment, a field or an argument — there is no frame to build the
  dyn in (a top-level `var G: dyn Tr = ..;` is fine, in the declaration section or after it).

**A dyn holds the address, not a copy.** `var o: dyn Shape = &q;` sees every later change to `q`, and
so does every copy of `o`. A dyn formed from `&local` and returned outlives the local exactly as
`return &local;` does — it dangles.

**The check, once per pair.** The first forming of a (trait, type) pair checks `impl Tr for T` against
the trait in full. A pair is reported once, and a pair never formed keeps only the checks of
*Traits and impl blocks*: the parameter count and the return type. The full check compares:

- each parameter after `self`, and the return, by its resolved type. An untyped parameter, or an
  omitted return, is `i64`; `*Box<i64>` and `*Box`, or `Box<Box<i64>>` and `Box<Box<i64> >`, are one type;
- generic-ness and `...`;
- the value class: a method returning a `: stack` pair (`return Ok(..);`) fills a slot only when the
  trait member declares that enum (`: Result`), so the call through the dyn returns what the trait declares;
- the `self` a dyn can feed. For a struct `T` that is an untyped `self`, `self: *T`, or a `self: T` over
  8 bytes (passed by address and copied on entry). **A `self: T` of 8 bytes or less is refused**, naming
  the method: it arrives in a register, and the data word is a pointer — declare `self` untyped or
  `self: *T`. A struct of narrow fields can be that small: `struct C4 { r: u8; g: u8; b: u8; a: u8; }` is
  4 bytes ([Field types](#field-types-v6610)). For a scalar `T`, `self` is untyped or `self: T`; `self: *T`
  is refused;
- `#naked`: such a method cannot fill a slot.

Every forming site also applies the `&f` rule to each method in the table: one private to another file is
refused, a `#deprecated` one warns.

**Defaults and names.** A member with a default body fills its slot with `T`'s own instance of it,
so `self.area()` inside `twice` is `T`'s `area`, a static call. When a name collides, the slot holds
`T_Tr_m`, never an inherent `T_m`.

**The call.** `o.m(args)` is an indirect call through `m`'s slot with the data word as `self`, from
every receiver a method call takes: a local, a parameter, a global, a capture, `h.o.m()`, `hp.o.m()`
through a pointer, `self.o.m()`, a chain, and a call's result (at top level that one has no frame, and is refused). The arguments and the
result follow the **trait member's** signature exactly as a direct call follows a fn's: by-value
structs, a dyn formed in place, `: Str` literals, `f64` / `f32` / `bool`, vectors, any number of
arguments, each converted or refused as the direct call's is, the refusal naming the trait's parameter; a
struct result of any size, a dyn, a `*T`, an `f64` (typed: `o.rf() + 1.0` is a float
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
- the wrong count (`'dyn Shape.area' expects 0 arguments, got 1` for `o.area(5)`: the arguments as
  written, without `self`).

**The two words are opaque.** A dyn is not a value and has no fields: a dyn used as a value (an
operator, `if (o)`, `print(o)`, an untyped argument, `var x = o;`), `&o`, `o.data` / `o.vtable`, a
multi-value destructure, `return (a, b)` in a fn returning a dyn, and a struct literal writing a dyn
field's words (`H { 1, 2, 3, 4 }`) are all refused. So is a dyn RESULT anywhere but a dyn: `x = mk();`
into an untyped, `i64` or `*T` variable (a `for` step too), `var y: i64 = mk();` (any annotation that is
no struct), a top-level `var G = mk();`, and `return mk();` from a fn that does not return that dyn. Copy
a dyn whole or call its methods. Raw memory stays raw: `load64(&w)` of a record holding a dyn, or
`rethi()` after a call returning one, reads the words as it reads any bytes — unchecked, as `load64`
always is.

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
is address-taken, as `&f` makes a fn: dead-code elimination keeps it when a live site forms the dyn.
Each trait member a dyn calls is a bodiless fn named `dyn Tr.m`, which an `object;` build lists as one
undefined symbol (GNU ld and cyrld link it). [ADR-007](../adr/007-traits.md) records the design.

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

The CALLEE's `: Str` annotation decides, so the wrap happens on every target and in every call
syntax: a direct call, a method `obj.m("lit")`, a tail call `return f("lit")`, a named argument, a
vector-returning receive (`var v: f64v2 = f("lit", k)`). `f(str_from("abcde"))` is always correct too. The literal
may stand in parentheses, `f(("abcde"))`, and a generic's `x: T` at `T = Str` takes it as `x: Str` does (6.8.8).

**Anywhere else a literal is refused as a `Str`** (6.8.8): it is the address of its bytes, and a `Str` is a `{ data; len; }`
header. `var s: Str = "abcd";`, `s = "abcd";`, `w.name = "abcd";`, `W { "abcd", 1 }`, `*ps = "abcd";`, `return "abcd";` from a
fn declared `: Str` and `if (c) { s } else { "abcd" }` say *a string literal is the address of its bytes, no 'Str' (a
{data, len} header): write str_from("..")*. So does the name of a string `const`. A `*Str` takes the address, as every
pointer does.

**So is a value that is declared `: cstring`** (6.8.8), for it is the same address: a variable, a parameter, a field, a fn's
result. `var s: Str = p;` with `p: cstring` says *'p' is a cstring, the address of its bytes, no 'Str' (a {data, len} header):
write str_from(p)*. An argument is refused in the same words (6.8.9): `slen(p)`, a method's, an operator's operand, through
`&slen`. It handed `slen` the address as the header, and the length was read out of the text. Only a literal is wrapped for
you, for its length is known: write `slen(str_from(p))`, which makes a new header on each call. `p + 1` is such an address
too, in every one of these places (6.8.9), while the distance `q - p` of two is a number. A name with no type is a word that
may hold either: `var a = p; var s: Str = a;` compiles.

### A `Str` passed to a `: cstring` parameter warns

A `: cstring` parameter reads a NUL-terminated `char*`. Handing it a `Str` (a `{data, len}` header)
WARNS — *passing Str-typed 's' to 'lookup' which expects a cstring (a Str is a {data, len} header, not a
char\*)* — and so does handing it a `Str`'s data pointer (`str_data(s)`, `s.data`): a `Str`'s bytes are
not NUL-terminated at its length (a slice borrows its parent's), so the callee reads past it. The hint
offers `str_cstr(s)` (a NUL-terminated copy) or annotating the parameter `: Str`, and names a `_str`
sibling (*call 'f_str', which takes a Str*) when one exists. An integer literal other than `0` (the NULL)
is an ERROR there: *passing integer literal 42 to 'f' which expects a cstring (a POINTER, not a number)*. With a sibling
`f_int` it goes to that one, 0 too. A float is refused for every `cstring` (6.8.9): *cannot pass an f64 to cstring parameter
's' of 'f' - a float is no text: fmt_float(x, 2) prints one, ..*.

A callee that takes the length beside the pointer never looks for a NUL, so a data pointer is right
there and does not warn (6.7.21): a parameter AFTER the `: cstring` one named `n`, `len` or
`<x>_len`, untyped or declared an integer, is its length — `memchr(s: cstring, c, n)`, so
`memchr(str_data(s), c, str_len(s))` is quiet. It is read from the callee's own declaration, defined
before the call or after it; a `Str` itself still warns there, and an integer literal is still the error.

### An inline `Str` passes its header (6.7.13)

A `Str` is a heap handle by name: a `Str` variable holds the ADDRESS of a 16-byte `{ data; len; }`
header (`str_new`, `str_from`). A `Str { p, n }` literal, or a `var t: Str;` with no initialiser, is an
INLINE header, in the frame or, at top level, in the data section. Wherever a `Str` VALUE is taken, its
bare name is that header's address, with no allocation:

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

That holds for a `Str` or a `*Str` parameter (a method's or a generic's too: `h.eq(t)`, `h.cat(t)`), for
`h = t` into a handle, and for a `*Str` variable, field or literal element (`var p: *Str = t;`, `w.p = gt`).

**A frame's inline `Str` cannot outlive the frame**, so these are refused by name: `return t;` from a fn
returning `Str` or `*Str` (*cannot return the inline Str 't' from a fn returning Str - its header lives in
this frame and would dangle (return a handle: str_new(data, len))*), and a store into a `Str` or `*Str`
global or field (a local struct's and a struct literal's too) or through a pointer (*cannot store the
inline Str 't' into a global* / *into a field* / *through a pointer*). Build a `Str` that outlives its fn
with `str_new(p, n)`. An inline `Str` global is static and is never refused, and a closure that captures
`t` holds a copy of the header in its environment. ⚠ The refusals are by NAME: a handle bound to the
frame's `t` (`var h: Str = t;`, `h = t`, `var p: *Str = t;`) dangles as `var p = &t; return p;` does, and
`return h;` compiles with no diagnostic.

**Only where a type says `Str`.** A position that takes no `Str` value — an untyped parameter or variable
(`fncall1(&f, t)`, `vec_push(v, t)`), a tuple element, an untyped if-expression branch, an untyped fn's
`return` — takes the header's first word, the data pointer.

### Assigning a `Str`: a copy or a second handle

What the destination is decides. An **inline** `Str` cannot be rebound, so it takes a copy of the 16-byte
header; a **handle** (a `Str` variable that is not inline, a `Str` field, a fn's `Str` result) and a
**`*Str`** place take the header's address. In the table `t` and `u` are inline, `a` is a handle, `p` is a
`*Str` and `pp` a `**Str`:

| Source | into an inline `t` (`t = ..`, `var t: Str = ..`) | into a handle or a `*Str` place |
|---|---|---|
| an inline `u` | a copy; ⚠ `var h: Str = u;` declares a handle | u's address (a frame's `u` only into a local) |
| a handle `a`, a call or method declared `: Str` | a copy; `var h: Str = a;` declares a handle | `a` |
| `p` or `*p`, of any `*Str`-typed expression (`**pp`, `*w.p`, `*gp()`) | a copy, in the declaration too | `p` |
| `&u` of an inline `u`, the address of an array of `Str` | a copy; `var h: Str = &u;` declares a handle | the address |
| `*pp` | a copy, in the declaration too | the `*Str` that `*pp` reads |
| `*a` of a handle | a copy, in the declaration too | `a` |
| an if-expression whose every branch is a source of the rows above (6.8.9) | a copy of the one it chooses | the address, when every branch is a handle, a `*Str` or `&u` |
| an untyped word | stored in `t.data`, `t.len` kept, with a warning | the word, with the same warning |

So after `t = a` a later `a.len = 2` leaves `t.len`, while after `h = *p` a later `h.len = 2` is seen
through `p`. The same holds at top level, in the declaration zone and after the first statement. Notes:

- **An if-expression of `Str`s copies the one it chooses**: `t = if (c) { a } else { b };` is `t = a;` or `t = b;` (6.8.9;
  it stored the handle's address, or u's data pointer, in `t.data` and kept `t.len`). With one branch that has no type,
  `if (c) { a } else { 0 }`, the whole is an untyped word. Into a handle give each branch a handle or an address, `&u`: an
  inline `u` in a branch is its data pointer there (see *Only where a type says `Str`*).
- **Through a pointer** the slot is a `*Str` place: `*q = *p` and `*q = p` with both `*Str` write `p` over q's
  first word, the header's data word. To copy a header into another, copy its fields:
  `q.data = p.data; q.len = p.len;`. The address of an inline `Str` copies, `*q = &u;`, as `t = &u;` does, and
  so does an if-expression with such a branch (6.8.8; it wrote the address over the data word).
- **An argument** follows the parameter: a `Str`, a `*Str` or a generic's `x: T` at `T = Str` is passed the
  address for `*p`, `**pp`, `*w.p` and `*a` (`str_len(*p)`, `h.eq(*p)`, `gg<Str>(*p)`), an untyped one the
  first word. So does the right operand of an operator that takes a `Str`, `o - *p` (6.8.8). Through a callee held in a variable, `fncall1(g, *p)` passes the first word and warns.
- **A nested struct literal's `Str` leaf** takes the handle: `O { a, 1, 2 }` with O's first field a
  `WS { s: Str; n; }` stores `a` in `o.v.s`. A frame's inline `t` is refused there, and so is a `Str` for a
  nested struct whose first leaf is no `Str`.
- **Another struct** is refused: a struct value into a handle, a pointer to one (`h = pq;` with `pq: *Q`) and a
  handle of one, into a `Str` variable, a `Str` field, a literal's element, through a `*Str` and from a fn that
  returns `Str` (6.8.8; a field took any pointer before). A `Str` dereference into another struct is refused too
  (*cannot copy '\*u' into a variable of a different struct/vector type: 'l'*), the assignment `l = *u` since 6.8.8.
- **At top level** `var H: Str = gt;`, with `gt` an inline `Str` global above or below it, is a handle to
  gt's header. The untyped `var H = gt;` takes gt's first word there, so `f(H)` would read the string's
  bytes as a header: write the annotation. (In a fn, `var h = gt;` is the handle.)
- **In the declaration zone** `var W: Str = *U;` is refused when U is an untyped global that the zone types
  `Str` only after that line, as `var U = V.clone();` of another untyped global: annotate it, `var U: Str = ..`.

### A `Str` is no number (6.8.9)

The value of a `Str` is the address of its header, so `x - s` and `s * 2` computed with an address, with no message, where the
length was meant. They are refused, in a fn, at top level and in a closure, for a name, a field, a call or a method that gives
a `Str`, `*p` of a `*Str` and an if-expression of these:

```cyrius
fn rest(s: Str, x: i64): i64 { return x - s.len; }   # `x - s` is refused
```

*'s' is the address of its Str's header here - write `s.len` or `s.data`, or `(s + 0)` for that address*.

- **Refused**: behind `* / % << >> >>>` and in front of them, `r -= s;`, `r *= s;`, `s *= 2;` and the other compound forms, `-s`,
  `~s`, and behind a `-` whose left side is a number, a value without a type, or a pointer that steps more than a byte.
- **What an address is good for stays**: `s + 8`, `s & 7`, a comparison, `!s`, an argument, and the distance `t - s` from another
  `Str`, a `cstring`, a `*u8`, `&x`, a struct's handle, an `impl Str`'s `self`, or a sum with one of these (`s + 8 - t`);
  `w.end -= s;` is such a distance where the field `end` is a `*u8`.
- **The distance from an address in a name without a type** is the one shape that was right: write `x - (s + 0)`.
- The operand of an operator fn is its argument: `o * s` with `fn O_mul(x: O, y: Str)` passes the `Str`, and `u * 3` with an
  inline `u` and a `fn Str_mul(x: Str, n: i64)` of your own calls that one. A handle and `*p` are addresses in front of a `*`.

### `*p` where a `*S` is expected is `p`

A struct value declared into a `*S`, passed to an `s: *S`, written as a literal's `*S` element or returned
from a fn declared `: *S` is its address: `var h: *P3 = l;` takes `&l`. `*p` of a `p: *P3` is the record p
points at, so in each of these places it is `p` itself, for a struct of any size: `var h: *P3 = *p;`,
`W { *p, 1 }`, `return *p;`, `ida(*p)`; `*q` of a P3 handle is `q`. `return l;` of a frame's struct is refused as would-dangle.

An ASSIGNMENT into a `*P3` — `h = *p`, `GX = *p`, `w.p = *p`, `*pp = *p` — copies the record into the
struct the destination points at, as `h = l` does; only a `*Str` rebinds.

`*p` of **another** struct is refused as an argument and, when it is over 8 bytes, as a literal's element and
at a `return` of a typed pointer: *cannot return '\*p', which is the struct 'P3', from 'rpo', which returns
'\*P2' - return it from a fn returning '\*P3', or bind a field*. `*p` of a `*Str` is a handle of a `Str`,
refused wherever another struct or a pointer to one is wanted (6.8.8); into a `*u8` or an untyped place it is the
header's first word, the data pointer. A declaration refuses it at every size, as the assignment `h = *p;` does (6.8.9):
`var h: *P2 = *p;` with `p: *P3` is *cannot initialise 'h: \*P2' from '\*p', which is the struct 'P3' - declare 'h: \*P3' or
bind a field*. It kept the record's first word as the address, and warned. A call or an operator that gives another
struct of 8 bytes or less is refused there too, `var h: *P2 = mk1();`, `var h: *P2 = t + 1;`. One that gives a P2 only warns, and its
first number is taken for the address: declare `var h: P2`. An untyped `var x = *p;` or an untyped
fn's `return *p;` is the first word. To return the first field write `p.x`; to hand the record on as a pointer to no struct
return `p`.

## Syscalls

```
syscall(1, 1, "hello", 5);          # write(fd=1, buf, len=5)
var n = syscall(0, 0, &buf, 256);   # read(fd=0, buf, len=256)
syscall(60, 0);                      # exit(0)
```

The numbers are x86_64 Linux's, and these three work on every target. `lib/syscalls.cyr` has the names
(`SYS_WRITE`) and the wrappers.

## Multi-Return

```
# return (a, b) hands back two values in two return registers; (a, b, c) three
fn divmod(a, b) { return (a / b, a % b); }
var q, r = divmod(10, 3);       # q = 3, r = 1 — a destructuring bind declares both names
q, r = divmod(20, 3);           # q = 6, r = 2 — re-assigns existing variables (6.7.7)

# With the types in the signature: 2 or 3 values
fn two_product(a, b): (f64, f64) { return (f64_mul(a, b), f64_add(a, b)); }
var prod, err = two_product(x, y);   # both bindings are typed f64
fn dd_pow10(k): (i64, i64, i64) { return (hi, lo, bexp); }
var hi, lo, bexp = dd_pow10(k);
```

⚠ Parentheses are REQUIRED on the return and FORBIDDEN on the bind: `return a, b;` is *expected ';', got ','*
and `var (q, r) = f();` is *expected identifier, got '('*.

Declare the types: then the compiler checks every `return` and a forward call's count, and types the bindings.
An undeclared `return (a, b);` works too, and its bindings are untyped.

To keep a multi-value result whole, capture it in a tuple — `var t: (i64, i64) = divmod(10, 3);`,
then `t.0` / `t.1` — see [Tuples](#tuples). A plain `var x = f();` keeps the first value.

**The bind declares its names**, each like a `var`: in a fn or a block, a name its own scope already has (a
variable, a parameter, an earlier bind's) is *duplicate variable*, a const's is *'r' is already declared in this
scope (a const)*, and one list may not name a variable twice. `_` is a name like any other. An inner block may
use the name again.

```
#   var r = 0; var q, r = divmod(10, 3);      → error: duplicate variable   (write `var q = 0; q, r = divmod(10, 3);`)
#   var t, a = f(); var t, b = g();           → error: duplicate variable   (`var t2, b = g();`, or `{ var t, b = g(); .. }`)
#   var _, _ = divmod(10, 3);                 → error: duplicate variable
```

At top level, outside every fn and block, a second declaration of a name is what a second `var` is there
(*Declaring a global twice*).

### What the right-hand side may be

One whole call: `f(..)`, `g<T>(..)`, a method `x.m(..)` or one that ends a chain (`w.p.m2()`, `mk().p.m2()`,
`(*pw).p.m2()`), or a call through a fn pointer, `fncallN(fp, ..)` / `callptr(fp, ..)`. Parentheses around the
whole call change nothing. Refused:

```
#   var q, r = 42;                    # not a call
#   var q, r = dm(17, 5) + (k / 9);   # the call is not the whole right-hand side
#   var x, y, z = f();                # the count is not f's
#   var a: i64, b: i64 = f();         # a name takes no annotation: f's declared return types it
#   var a, b, c, d = f();             # a call returns at most 3 values
```

The count is checked against what the callee returns:

- **declared** `: (T1, T2[, T3])` — that many, above the callee's definition too;
- **not declared, or declared one type** — two when every `return` is `(a, b)` or `ret2(a, b)` and the body is
  left only through them, three when every one is `(a, b, c)`, one when every one is a single value. A body
  that can end another way is not counted, and neither is a `ret2` inside an expression;
- **a struct**: one of 9 to 16 bytes is its two return registers, so `var a, b = mk(5);` binds its two words and
  a third name is refused. A larger one comes back through a hidden pointer and is refused (*cannot destructure
  'mk' - it returns struct 'Q', which is not in registers*), and one of 8 bytes is one value;
- **a vector** is refused;
- **`&f`** — `callptr(&two)`, `fncall2(&two, a, b)` — is f's own call, with its types and count. ⚠ Of a callee
  held in a variable (`callptr(fp, ..)`) nobody knows either: its bindings are untyped and their count is yours
  to get right.

### What a declared fn may return

```
#   return (a, b);                    # a literal of the declared count
#   return t;                         # a tuple of the declared values (see Tuples)
#   return g(x);                      # a call returning as many values, forwarded — `(g(x))`, an undeclared
#                                     # `g` whose returns are `(a, b)`, a method, or one whose callee is unknown
```

Anything else is refused — *'f' returns 2 values - return (a, b)* — because it would leave the caller's second
name unset: one value (`return 5;`, a struct local), a bare `return;`, another count, a one-value or a struct
callee, `ret2(a, b);` in a fn declared with three.

A body that reaches its closing `}` returns 0 for every value, on every target:
`fn f(x): (i64, i64) { if (x > 0) { return (1, 2); } }` gives `(0, 0)` for `f(0)`.

**Each element of `return (a, b[, c]);` is one word**, in every multi-value fn, declared or not. A struct value
over 8 bytes is refused there (*'mv' returns struct 'Pt' (16 bytes) as a multi-value element - return its
pointer, or its fields as elements*), and so is a vector (its pointer, or its lanes). A struct of 8 bytes or
less is one word and is returned whole; where the fn declares a `*S` or a `Str` it is refused as a wider one (6.8.8).
A handle's name is its pointer: with `var q: Pt = alloc(16);`, `return (q, 5);` hands back the address. Where the fn
declares a `Str` or a `*Str`, an inline `Str` global gives its header's address, `*u` of a `Str` u gives u, and a frame's
inline `Str` is refused, as in `return t;` (6.8.8; its data word went back before).

**A fn declared one type may still return several values**: `fn g2(): i64 { return (1, 2); }`. The declared type
then types every value (a `: f64` fn's are each an f64), and a `: bool` fn's first value is checked as its bool.
Write `: (T1, T2)` instead: it names each value's type and checks every return.

**`ret2(a, b);` and `rethi()`** are the older spelling. `ret2` returns two values, and `rethi()`, right after a
call bound to one name, reads the second:

```
fn divmod_old(a, b) { ret2(a / b, a % b); }
var q2 = divmod_old(10, 3);     # q2 = 3
var r2 = rethi();               # r2 = 1
```

### A multi-value call is not a struct value

Where a struct is expected, a call returning several values is refused by name at every struct size: a by-value
argument (`take(mk(3))`), a declaration (`var p: P = mk(3);`), a field (`h.p = mk(3);`), an assignment, a
`return` from a fn declared `: P`, and the same with a `Str`. Parentheses around it, and the call through `&mk`,
are refused alike: ``a multi-value call 'mk' is not a struct 'P' argument - bind it first: `var a, b = mk(..);` ``.
Bind the values and build the struct: `var a, b = mk(3); var p = P { a, b }; take(p);`. A `*P` or a `*Str` takes a
word, the call's first value, as `var x = mk(3);` does, with a warning.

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
`1`, so a struct's storage rules hold for it — it is stored inline, copied byte for byte, passed to a
parameter by address and copied on entry — except that where a struct's first word would stand in for it as
one value, a tuple is refused ([A tuple is not a number](#a-tuple-is-not-a-number)). Two tuple types are the
same type exactly when their element lists are equal: `(i64,i64)` and `(i64, i64)` copy into each other, and
a copy between any other pair is the struct copy's type error. Diagnostics name a tuple by its spelling,
`(i64, f64)`.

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
name: the narrow integers and `f32`, `u64`, `u128`, a pointer, a slice, a vector, a struct or union, a nested
tuple. Store a narrow value in an `i64` element. **An un-annotated literal is `(i64, …, i64)`**: an untyped
float is an integer bit pattern (ADR-002), so `var p = (1, 2.5);` is refused — declare the
tuple's type, `var p: (i64, f64) = (1, 2.5);`. In an annotated literal an integer into an `f64`
element keeps its bits and is warned, as in a struct literal.

**`t.N` is a selector only when the digit touches the `.`.** `t. 0` (a space) is a name, a `.` and the
number 0. A selector past the arity is an unknown field (`unknown field '2' on struct '(i64, i64)'`), and so
are `t.01` and `t.0x1`: the selector is the whole run of letters and digits. `p.0` on a named struct is an
unknown field too. A tuple has no methods: `t.m()`, `t.0()` and `impl (i64, i64)` are refused.

**Where a literal goes.** A `var` initializer, an assignment to a tuple variable (`t = (..);`),
a store into a tuple field (`h.p = (..);`), a tuple argument (`width((3, 10))`) and `return (a,
b);`. Parentheses around the whole literal are transparent (`((1, 2))`), but not at a `return`, which keeps its
exact spelling, and stands only in a fn declared `: (T1, T2[, T3])` or with no return type. Anywhere else — an
operand, an untyped or `callptr` argument, an if-expression branch, `(1, 2).0`, a struct literal's element — it
is refused by name. At top level only the declaration works: `G = (3, 4);` and `take((1, 2))` build the literal
in a frame temporary first, so they need a fn.

**A tuple parameter takes the tuple's address**, so an untyped word passed to one — `take(&t)`, a
variable `u = &t`, a call declared `: i64` that returns an address — is that address, as an
untyped value is a struct parameter's (a tuple has no `*T` spelling, so this is the way to pass one
by pointer). It is the caller's to make it one. What can never be an address is refused: an argument made only
of literals and operators (*cannot pass an integer to tuple parameter …*, *a bool*, *an f64*, after the
argument's value: `take(5)`, `take(1 == 1)`, `take(1.5)`), a float in every spelling, by a name, a field or a call (6.8.9), and a
call returning several values, `take(g2(3))`.

### Capture by type: `var t: T = f();`

A tuple-typed destination **captures every value of a multi-value call** — `var t: (i64, f64) =
f();` in a fn or at top level, and `t = f();` into an existing tuple. A plain `var x = f();` is
the call's **first** value.

```
fn divmod(a, b): (i64, i64) { return (a / b, a % b); }
fn halves(x): (i64, f64) { return (x, f64_div(f64_from(x), 2.0)); }
fn pair_of(x) { return (x, x + 1); }       # undeclared: the capture does not check the types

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

The right-hand side is what the destructure `var a, b = f();` takes, with the count checked as there
([What the right-hand side may be](#what-the-right-hand-side-may-be)). A callee declared `: (T1, T2[, T3])` is
also checked element by element: an `f64` element takes an `f64` value, a `bool` element a declared `bool`, an
`i64` element any other value. The values of a callee that does not declare them — an undeclared `return (a, b)`,
`ret2`, a `: stack` pair such as `Result` — are words: only a `bool` element is refused there, since an unknown
value is not a bool. Every value is read before any is stored, so `t = f(t.1, t.0);` reads the old `t`.

**`a, b = f();` re-assigns existing variables** (two or three plain variables: locals,
parameters, globals; a classic-`for` step too) by the destructure's rules, except that a
struct-returning callee is refused by name: a struct return is not multiple values. So a loop that polls
binds no fresh pair on every pass:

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
| `return (a, b);` from a fn declared `: P` (a named struct, any size) | ``a fn returning the struct `P` returns that struct — `(a, b)` is a tuple, another type`` |
| `ret2(a, b);` in a fn declared `: P` | ``a fn returning the struct `P` returns that struct — `ret2` writes two values`` |
| `var k: i64 = (1, 2);` | `a tuple literal cannot initialize 'k' - its declared type is not a tuple` |
| `G = (3, 4);` at top level | `a tuple literal assigned at top level has no frame to be built in …` |
| `var t: (i64, i64) = mk();` (`mk` returns `P`) | `cannot capture 'mk' into tuple (i64, i64) - it returns struct 'P', not a tuple` |
| `a, b = mk();` (`mk` returns `P`) | `cannot re-assign from 'mk' - it returns struct 'P', not multiple values` |
| `var a, b = mkv(41, 7);` / `a, b = mkv(41, 7);` (`mkv` returns a vector) | `cannot destructure 'mkv' - it returns a vector, not multiple values` / `cannot re-assign from 'mkv' - …` |
| `var t: (i64, i64) = f();` (`f` is `: (i64, f64)`) | `cannot capture 'f' into tuple (i64, i64) - it returns 2 values, (i64, f64)` |
| `var t: (i64, i64, i64) = dm(17, 5);` (`dm` undeclared, every `return` is `(a, b)`) | `cannot capture 'dm' into tuple (i64, i64, i64) - it returns 2 values` |
| `var t: (i64, i64) = one(1)`, `= f() + 1`, `= 5` | `cannot initialize tuple 't' with a value that is not a tuple` |
| `var t: (i64, i64) = u;` (`u` a struct value, or a tuple of another type) | `cannot copy 'u' into a variable of a different struct/vector type: 't'` |
| `take(f())` into a tuple parameter (`f` returns several values) | ``a multi-value call 'f' is not a tuple argument - bind it first: `var t: (i64, i64) = f(..);` …`` |
| `take(5)`, `take(1 == 1)`, `take(1.5)` into a tuple parameter, and (6.8.9) a name, a field or a call that is a float | `cannot pass an integer to tuple parameter 't' (i64, i64) of 'take' - it takes a tuple` (`a bool`, `an f64`, `an f32`) |
| `h.p = f();` | `a multi-value call 'f' is not stored into a tuple field - bind it first …` |
| `f().0` | ``cannot take a field of the result of 'f': it returns 2 values - bind them first …`` |
| `return t;` from a fn not declared `: (i64, i64)` | ``cannot return tuple 't' (i64, i64) - a tuple is returned by a fn declared with its values …`` |
| `h.x, b = f();`, `a[i], b`, `*p, q` | ``a multi-value assignment `a, b = f();` re-assigns plain variables - a field is not one`` (…) |
| `a, b = 5;`, `a, b = t;` | `multi-value destructure needs a call on the right-hand side` |
| `first(t)` (`first` is generic) | `a tuple cannot bind a type parameter: 'first' is generic …` |
| a tuple type in a generic fn, a tuple field in a generic struct | `a tuple type in a generic fn is refused …` / `a tuple field in a generic struct is refused …` |
| `const C = (1, 2);`, a tuple in a `const fn` | `a tuple in a const context …` |
| `*(i64, i64)`, `[(i64, i64)]`, `(i64, i64)[4]`, `sizeof((i64, i64))`, `Box<(i64, i64)>` | `a tuple type cannot be a pointer target` (… a slice / array element, a sizeof operand, a type argument) |
| `#derive(..)` on a struct with a tuple field, but `#derive(Debug)` alone | `#derive reads named field types; 't' is a tuple …` |

What `take(mk())` of a struct `P` says, and what a declared fn refuses to return, is in
[Multi-Return](#multi-return).

## Switch Case Blocks

```
# case bodies can be blocks with scoped variables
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
ran), and two unbraced cases that declare one name declare it twice — `duplicate variable` in a fn and in a top-level block.
Give each case its braces. A `match` arm always has its own.

## Derive Accessors

```
# Auto-generate getters/setters
#derive(accessors)
struct Config { host: Str; port; timeout; }
# Generates: Config_host(p), Config_set_host(p, v),
#            Config_port(p), Config_set_port(p, v), etc.
```

`#derive(accessors)` applies to a **struct** only. On an `enum` it is a compile error, by
name, alone or stacked under another derive: derive an enum's name codec with
[`#derive(Serialize)`](#derive-serialize-on-an-enum-v6531) instead. Stacked derives emit the same fns in
**any order**.

An accessor reads and writes at the field's own width, by the rules `p.field` has:

- an `i8` / `i16` / `i32` getter **sign-extends**: after `P_set_x(p, -1)` on an `i8` field, `P_x(p)` is `-1`;
- a `u8` / `u16` / `u32` getter **zero-extends**: after `P_set_a(p, -1)` on a `u8` field, `P_a(p)` is 255;
- an `f32` getter returns the field's binary32 bits, untyped, as an `f64` getter returns
  binary64 bits (see *f64 fields are typed* above);
- everything else (untyped, `i64`, `u64`, `Str`, `Vec<T>`, a nested `#derive`d struct) is an 8-byte slot.

**An array field's accessors take an index (6.7.22).** `w: i16[4]` in `struct P` gives `P_w(p, i)` and
`P_set_w(p, i, v)`, which read and write element `i` at the element's width by the rules above; a `bool`
element is typed. An array of structs has no accessor, and the derive
refuses it by name. The index is not checked, under the
[bounds-checked mode](#the-bounds-checked-mode-678) either, as no raw `load` / `store` is: `p.w[i]` on a `*P` is the
checked spelling.

**An accessor costs what the load or store it stands for costs (6.7.23).** Inside a fn, a getter or setter of one field
or of an array field's element is compiled in place, with no call, whatever the arguments are, so a hot loop gains
nothing from `const` offsets. The arguments run once each, in the order written. At top level an accessor is a call.

### What every `#derive` asks of the declaration

- **The layout must be the parser's.** A derive reads the body as the parser does — comments, blank lines, `a : T`
  spacing, a last field without its `;` and `,`-separated enum members are all fine — and the build FAILS if its field
  offsets disagree with the struct's real layout. That happens for a field typed with a struct that is not itself
  `#derive`d: derive the inner struct too.
- **One layout for one name.** The parser keeps the FIRST definition of a struct, so a second `#derive`d one whose field
  names, order or size differ is a compile error (`#derive: struct 'A' is defined again with different field names,
  order or size`). The same field names at the same offsets build, with warnings — an identical copy (one struct
  vendored by two libraries), or one whose field TYPES differ at the same width (`f64` in one, `i64` in the other).
- **An array's `N` is a written number** (`f32[12]`, `u8[0x40]`): the preprocessor computes the
  field offsets before any constant has a value, so a name or an expression there is refused (`#derive needs a written
  number as an array's size; 'w' states a name or an expression (in the declaration of P)`).
- **No conditional inside.** A preprocessor directive (`#ifdef`, `#ifndef`, `#if`, `#elif`, `#else`, `#endif`, `#ifplat`,
  `#endplat`, `#define`) in a `#derive`d declaration, or between the `#derive(...)` line
  and the declaration, is a compile error naming the directive: put the conditional around the whole `#derive` +
  declaration instead. A `#` comment in the body is fine.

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

`#derive(Serialize)` or `#derive(Deserialize)` on a struct — either one gives both directions, and
`#derive(Serialize, writer)` gives [the writer alone](#the-writer-alone-writer-6723) — generates:

| Fn | What it does |
|---|---|
| `T_to_json(p, sb)` | appends the struct at `p` to a `str_builder` as a JSON object |
| `T_to_json_a(a, p, sb)` | the same bytes, and it reports a refused allocation ([below](#a-writer-that-reports-a-refused-allocation)) |
| `T_from_json_str(text)` | the scanner: a newly `alloc`'d `T` filled from the JSON text |
| `T_from_json(pairs)` | the pairs form: the same from `bayan_json_parse(..)`'s result |

Both decoders give one answer for one text: 0 when they refuse the document, else a pointer to the struct.
Include `lib/bayan.cyr`.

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

### What a field may be

| The field | Written | Read |
|---|---|---|
| untyped, `i8`..`i64`, a pointer (the number it holds) | a number, sign-extended | a number's integer prefix (`1.5` and `1e3` read 1), stored at the field's width with no range check |
| `u8`..`u64` (`u64` since 6.7.23) | a number, never negative | the same; `300` into a `u8` is 44, and a `u64` is exact over its whole range |
| `f64` | bayan's f64 text ([or serde_json's](#serde_jsons-float-text-serde_floats-6723)) | a number |
| `f32` | widened to f64: 0.1f is `0.10000000149011612`, 1.5f `1.5` | parsed as f64 and rounded to the nearest f32, so every value written comes back bit for bit |
| `bool` | `true` / `false` | `true` / `false` |
| `Str` | a string; a 0 `Str` is `null` | `null` is 0; a string unescaped; any other value its text as written (`{"s":42}` gives `42`) |
| `cstring` | a string; a NULL pointer is `null` | as a `Str`, a fresh NUL-terminated copy |
| a `#derive`d enum | its variant's name | a string naming a variant, compared as written (`"\u0041"` is no `A`); anything else is 0 |
| a `#derive`d struct | an object | an object |
| `Vec<T>` of integers, `f64`, a `#derive`d enum or a `#derive`d struct | an array | an array; [below](#a-vec-and-an-array-field) |
| `T[N]` | an array of N | an array of exactly N; [below](#a-vec-and-an-array-field) |

- **Strings.** The writer escapes `"`, `\` and U+0000..U+001F, and leaves every other byte as is. The readers
  decode by RFC 8259 into fresh memory that never points into the document: `\uHHHH` as UTF-8, a surrogate pair as
  one code point, a lone surrogate as U+FFFD. A `Str`'s length counts a decoded U+0000; a C string ends there. A
  quoted `"null"` is the four-byte string.
- **A program's own `struct cstring`** (or an enum of the name) makes such a field that type's. In a library's file
  it stays the string, unless that file declares the type.
- **`Vec<Str>`** is not supported.
- **A field name declared twice** (a warning; an error under `--strict`, see [Structs](#structs)) has one key, the
  first field's.
- **Up to 256 fields** (a 257th is refused: `#derive struct field cap exceeded`), and at least one: a struct with none
  is refused by name. Names may have any length.

### What the decoders do with a document

**A key the document lacks leaves its field 0**, an enum's too, and a `Vec` field an empty vec. So does a
**value of another shape**: the decoder takes what the field's type can take and walks the rest whole, so an object where a
number belongs leaves 0 and its inner keys stay inside it. A quoted value is a string: `"3"` in an integer field,
`"1.5"` in an `f64` and `"true"` in a `bool` read 0, 0.0 and false. An unknown key's value is walked whole too.

⚠ **A nested struct** whose key is missing, or whose value is not an object, is left 0 whole, its `Vec` fields
included: those are 0 handles, which `vec_len` faults on, so test one first. (`T_to_json` writes a 0 `Vec` as `[]`.)

**Both return 0** — a refusal, never a struct with a field read as absent — for:

- a NULL text, 0 pairs, a text with no `{`, and an object the input ends inside, at any depth;
- an object holding a key twice, at the top, in a nested struct's object and in a `Vec<struct>` element alike. Keys are
  compared decoded (`"n"` and `"\u006e"` are one key), unknown ones too; a value's own keys are not the object's;
- a raw control byte (below 0x20) or bytes that are not UTF-8 in a key or a string; a key without its `:`; a `:` without
  a value; a bare value cut by `"` `:` `[` `]` or `{`; a value followed by `:`; a closer of the wrong kind; a byte where a
  key belongs that is no `"`, `,`, `}` or whitespace;
- **more than 128 levels of nesting**: the top-level object is level 1, and each object or array inside it one more,
  wherever it sits. (The pairs form's cap is bayan's `_JP_MAX_DEPTH`; the scanner's is fixed.)
- a refused allocation: the struct's own, a nested field's, a `Vec`'s, a string's copy.

What both still read: bytes before the object and after its `}`, a missing or doubled comma, a bare value that is no
JSON (`{"n":abc}`), or that only begins like one (`truex` is true in a `bool`, `1.5.5` is 1.5 in an `f64`, `12abc` is 12 in an
integer), an escape JSON does not define, and an unknown key's object, whose strings and closers are checked but not its members.
**To refuse all of this**, and a missing or a wrong value with it, a type takes [`strict`](#a-reader-that-refuses-what-does-not-fit-strict-689).

### A `Vec` and an array field

A **`Vec<T>`** field whose value is not an array decodes to an empty vec. An element of another kind is walked whole and
skipped: a string or an object among integers, a name that is no variant, a number or `null` among structs.

An **array field `w: T[N]`** (6.7.22) is a JSON array of exactly N elements, in order, as serde writes a `[T; N]`:
`struct Ledger { id; w: f32[3]; }` is `{"id":7,"w":[1.5,0.0,-2.0]}`. `T` is `i8`..`i64`, `u8`..`u64`, `f64`, `f32`,
`bool`, a derived struct or a derived [inline enum](#derive-serialize-on-an-inline-enum-6723); any other type is
refused by name. Both decoders refuse the document when the array holds
fewer or more than N elements, or when an element or a comma is missing (`[1,,3]`, `[1,2,]`). An element of another shape
reads 0 and still counts (`["x",2]` into an `i64[2]` gives 0 and 2). A missing key, or a value that is no array, leaves
every element 0. `N` is a written number ([Derive Accessors](#what-every-derive-asks-of-the-declaration)).

### Where a field's type is found

A nested struct's `#derive` stands above the struct that holds it, in the same file or in a file included above it. Below,
it is refused (`struct field type 'B' is declared after its use`). A derived **enum** is found anywhere in the unit, above
or below, in any file; one derived only in an `#ifdef`'d-out arm is not known.

**A field typed with a struct that no `#derive(Serialize)` / `#derive(Deserialize)` registered** (an accessors-only one
among them) is written through a `<type>_to_json(p, sb)` you define, skipped by the scanner, and read by the pairs form
through a `<type>_from_json` you define. A program that calls either codec without it is refused, naming the missing fn.

### A writer that reports a refused allocation

`T_to_json` ends the process when the builder cannot grow (`str_builder: alloc failed`, exit 1). `T_to_json_a(a, p, sb)`
(6.7.21) grows it through the Allocator `a`, returns -1 when any append was refused and 0 otherwise, and never exits. After a
-1 the builder holds an unfinished document: discard it. A field whose type's writer is your own goes through that
`<type>_to_json` in both writers: a negative answer counts as -1, and it can still end the process itself.

A fn of your own named `T_to_json_a` meets the derive's: with 3 parameters the later of the two definitions wins (the
duplicate-fn warning), with any other number the build stops. The same holds for an enum's `E_to_json_a`.

### The escaper and the unescaper

They are public in `lib/str.cyr`: `str_builder_add_json_str(sb, s)` (`null` for a 0 `s`),
`str_builder_add_json_cstr(sb, p)` (`null` for a NULL `p`), and `str_json_unescape(p, n)` (a fresh `Str`) and
`str_json_unescape_cstr(p, n)` (a fresh C string) over the `n` bytes between a JSON string's quotes.
`str_from_buf(p, n)` and `str_cstr_from_buf(p, n)` copy a value as written.

### A struct as a JSON array: `array` (6.7.23)

`#derive(Serialize, array)` writes a struct as the array of its fields in order,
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
There is no `T_from_json`, since `bayan_json_parse` has no pairs for an array. A struct without `array` refuses its
fields by position. The option is a struct's: on an enum the build stops.

### A check of your own: `validate` (6.7.23)

`#derive(Deserialize, validate = T_check)`, or the same option of `Serialize`, has the
readers call `fn T_check(p: *T): i64` on the struct they decoded. 0 accepts it; any other answer refuses the document, and
both readers return 0. A checked type has a third reader that gives the answer back, as serde's `try_from` does:
`T_try_from_json_str(text)` is `Ok(pointer)` or `Err(answer)`, a Result (`lib/result.cyr`, which `lib/bayan.cyr` includes).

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
[inline enum](#derive-serialize-on-an-inline-enum-6723) takes the option too; it is refused on a plain enum, beside `writer`,
and when given twice.

### A reader that refuses what does not fit: `strict` (6.8.9)

A plain reader fills in: a key that is not there, a text where a number belongs and a `null` all read 0, and a program cannot
tell that from a real 0 ([what the decoders do](#what-the-decoders-do-with-a-document)). For settings that is what one wants. For
a saved game or a message from another machine, `#derive(Deserialize, strict)`, or the same option of `Serialize`, has the
type's reader take a document only when it fits:

```cyrius
include "lib/json_why.cyr"      # only for the reason

#derive(Serialize)
#derive(Deserialize, strict)
struct Step { tick: u64; x: i64; }

fn load_step(text: cstring): *Step {
    var w: JsonWhy;
    var p: Step = Step_from_json_why(text, &w);     # Step_from_json_str(text) without the reason
    if (p == 0) {
        var sb = str_builder_new();
        json_why_text(&w, sb);
        str_println(str_builder_build(sb));
    }
    return p;
}
# {"x":3}                       Step.tick: missing, at byte 0
# {"tick":"seven","x":3}        Step.tick: another kind of value, at byte 8
# {"tick":-7,"x":3}             Step.tick: a value that its type cannot hold, at byte 8
# {"tick":7,"x":3} and more     Step: something behind the document, at byte 17
```

**What is read:** a JSON document (RFC 8259, nothing looser) that holds every field of the type, each once and each as a value
that its type can hold, with nothing but blanks around it. Names that the type does not have are passed over, whatever they
hold, as long as it is JSON and none of them stands there twice. Everything else is 0. That is what serde's derive does; the last
column has where the two differ.

| The field | Read | Refused | serde |
|---|---|---|---|
| any | | not in the document; there twice; its name written with an escape (`"\u0074ick"`) | takes the escape, and a name twice that the type does not have |
| integers, a pointer, an untyped field (as an `i64`) | a whole number in the type's range | `"7"`, `null`, `true`; `1.0`, `1e3` and `-0`, which are floats; `300` into a `u8`, `-7` into a `u64` | |
| `f64`, `f32` | any JSON number | `null`; one whose value would be infinite, `1e999`, or `1e39` into an `f32` | an `f32` of `1e39` is infinite |
| `bool` | `true`, `false` | `1`, `"true"`, `null` | |
| `Str`, `cstring` | a string; **`null`, as 0** | `7`; an escape that JSON does not define; half a surrogate pair; a U+0000 into a `cstring` | `null` into an `Option<String>` alone |
| a struct | an object that fits | `null`, an array, anything else | an array of its fields |
| `Vec<T>` | an array, an empty one too | `null`; one element that does not fit | |
| `T[N]`, a type with `array`, a `matrix` | an array of that length | another length; rows that differ; one element that does not fit | |
| a plain enum | a variant's name, as it is written | any other; `null`; a number | `{"Red":null}`, a name with an escape |
| an inline enum | as [below](#derive-serialize-on-an-inline-enum-6723) | a payload that does not fit | |

- **What holds a strict type, and what it holds.** A strict type holds strict types only, in a field, a `Vec`, an array, a matrix
  and a payload: the build stops and names the field and its type. (A plain enum needs no word: a strict type takes a variant's
  name or refuses.) A plain type may hold a strict one. Its own fields read as ever, and where the strict type's value stands it is
  read strictly: one that does not fit refuses the whole document.
- **A strict type reads what its own writer wrote,** but for four values that have no JSON form: an `f64` or an `f32` that is NaN or
  infinite, an enum's value or a tag that no variant has (each is written `null`), and a text that is no UTF-8. And it refuses two
  that the plain reader refuses too: a value of more than 128 levels, and a matrix whose block is 0 beside one that has a block and
  shares its counts.
- **There is no default for a field.** A program that reads older files too, which lack a newer field, keeps a plain type for them.
- **The fns:** `T_from_json_str(text)`, `T_from_json_why(text, w)`, and with `validate` `T_try_from_json_str(text)`, whose `Err` is the
  check's answer or -1. There is **no `T_from_json(pairs)`**: `bayan_json_parse`'s pairs have lost what stood around the object, so
  the call is an undefined function. A type of a library that takes the option loses it for the library's users.
- **The reason** is a `JsonWhy` of [`lib/json_why.cyr`](../stdlib-reference.md#json_whycyr-689): the reason (`JSON_WHY_MISSING`,
  `JSON_WHY_RANGE` ..), the byte, the field's name and its type's, and the answer of the type's own check. It is the first refusal,
  and in nested types the innermost field: `Inner.x` for `{"n":{"tick":1}}`, not the way to it. In an array the byte is the element's.
- ⚠ **A text ends at its first NUL**, as every C string does, for these readers and for the plain ones. What stands behind a NUL in a
  file or in a message is not seen, so a program that knows how many bytes it was given compares that with `strlen(text)`.
- Refused by name: `strict` beside `writer`, on a plain enum, given twice, and on `accessors` or `Debug`.

A strict reader does as much work as the plain one on a document of two numbers, and a third less on one of 4 KB: it walks a nested
object once, where the plain reader walks it once more for each level around it. Refusing costs about what reading does.

### serde_json's float text: `serde_floats` (6.7.23)

A derived writer prints an `f64` through `bayan_f64_to_json`, and an `f32` widened to an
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

### A matrix: `matrix` (6.7.23)

A struct that holds a matrix flat, as a pointer to its elements row by row and two counts, writes the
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

### The writer alone: `writer` (6.7.23)

`#derive(Serialize, writer)` generates `T_to_json` and `T_to_json_a` and no reader, so a
library can define its own under the natural names:

```cyrius
private
#derive(Serialize, writer)
public struct Reading { id: i64; value: f64; }

# a reader of its own, for a form of the document that no derive reads
public fn Reading_from_json_str(text): i64 { return parse_reading(text); }
```

It writes a plain `#derive(Serialize)`'s bytes, on a struct and on an enum (`E_to_json`, `E_to_json_a`), and stacks with
`#derive(accessors)`. A reader the program calls and does not define is an undefined function. Stacked with a plain
`#derive(Serialize)` it is still the writer alone, and `#derive(Deserialize)`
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

# ⚠ Bind BOTH halves: a Result is a register pair, and a single-var bind is a hard error.
var r_t, r_v = BlendMode_from_json_str("\"OVERLAY\"");
if (is_ok(r_t) == 1) { var v = result_unwrap(r_t, r_v); }   # v == OVERLAY
```

- **`E_to_json(v, sb)`** writes the quoted variant **name**. An unrecognised value writes
  `null` rather than a bogus name, so the surrounding document stays valid JSON.
- **`E_to_json_a(a, v, sb)`** (6.7.21) writes the same bytes, growing the builder through `a`, and
  returns -1 when that grow is refused (0 otherwise) where `E_to_json` ends the process.
- **`E_from_json_str(json)`** returns `Ok(value)` or `Err(-1)`, so it composes with `?`. It
  accepts a quoted JSON value (`"OVERLAY"`) or a bare name (`OVERLAY`), which lets the same fn
  read a config string as well as a value lifted out of a document. A NULL `json` is `Err(-1)`. What stands behind the
  name's closing quote is not looked at, and a quoted name without one (`"OVERLAY` and the text's end) is taken.

A derived struct's decoders read a field typed with the enum by name too, without that Result: what names no
variant is 0 ([above](#what-a-field-may-be)).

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
renumbering a variant cannot desynchronise the codec. Values need not be contiguous. A variant may have any name. Only an
enum that is itself called `v`, `sb`, `a` or `json` (names the codecs use), with a variant of its own name, is refused:
rename one.

⚠ **Why a name and not a number.** `{"fmt":"RGBA8"}` is self-describing; `{"fmt":3}` is
indistinguishable from any other integer field. A tagged object (`{"PixelFormat":"RGBA8"}`)
would only restate the type that the field key already names in a struct. This matches serde's
representation for unit-variant enums.

⚠ `Result` here differs from the **struct** deserializer, which returns a raw pointer. That is
deliberate: an enum parse can fail on an unrecognised name.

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
  check on the decoded E and adds `E_try_from_json_str`, `serde_floats` covers the payloads that are an `f64`, an `f32` or a
  `Vec<f64>`, and [`strict`](#a-reader-that-refuses-what-does-not-fit-strict-689) has the payload fit its type and nothing stand
  around the value. `array` and `matrix` are a struct's, and `#derive(accessors)` too.

A boxed or `: stack` enum with a payload has no codec: the build stops and names `enum E: union`.

### `#derive(...)` applies to a struct or an enum — nothing else

Any other declaration is a hard error:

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

`Serialize` takes seven options: [`writer`](#the-writer-alone-writer-6723),
[`array`](#a-struct-as-a-json-array-array-6723), [`names = ".."`](#derive-serialize-on-an-enum-v6531),
[`validate = T_check`](#a-check-of-your-own-validate-6723),
[`strict`](#a-reader-that-refuses-what-does-not-fit-strict-689),
[`serde_floats`](#serde_jsons-float-text-serde_floats-6723) and
[`matrix = block(rows, cols)`](#a-matrix-matrix-6723). `Deserialize` takes `validate` and `strict`, `Debug` takes `name = ".."`
([the type's name in its text](#derive-debug-6723)), and `accessors` takes none. Refused the same
way: an option a derive does not have (`#derive(Serialize, arry)`) or one given twice (`matrix` alone may repeat, once a
block), two derives in one line (`#derive(Serialize, accessors)`: write a line each), a line with no word or no `)`, and a
`#derive(..)` line inside a declaration that is itself derived. Blanks inside the parentheses are free, and text after the `)` and a blank is a
comment. What is a comment whole: `# derive(..)` with a space, `#derive` with no `(` right behind it, and a line whose `)`
is followed by anything but a blank (`#derive(Serialize)x note`).

## Defer

```
# Defer runs at function exit, LIFO order
# Only runs if the defer statement was reached
fn example() {
    var fd = open("file");
    defer { close(fd); }
    if (error) { return -1; }   # defer runs — fd closed
    defer { free(buf); }        # only runs if we get here
    return 0;                    # both defers run
}
```

Where a `defer` may appear, and what its body may do:

- **Only inside a function** — including a closure body or an `async fn`. At top level it is
  refused (`defer only allowed inside a function`), like `secret var` and `stack var`: there
  is no frame for its reached-flag and no epilogue to run the block.
- **A defer body cannot leave its function.** It runs FROM the function's return path, so
  `return` (any form, a tail call `return g(x);` included), `?` and `ret2` inside it are
  refused (`return inside a defer body …`), and so is a
  `break`/`continue` that would jump out of it into the loop the `defer` sits in (`break
  cannot leave a defer body`). A loop or switch OPENED inside the defer body is fine.
- **What a defer body declares ends at its `}`**, as in any other block, so two bodies may use one name, and a name of the
  function is itself again after the block.
- **A defer inside a closure belongs to the closure** — it runs when the closure returns, not
  when the enclosing function does (the same for `secret var`, whose zeroise is a defer).
- **A body that falls off its end** (no `return`) runs its defers too. That includes a coroutine
  `async fn`, which falls off to completion with the value 0.
- **In a coroutine `async fn`** (one that `await`s mid-body) a defer runs exactly once, when
  the body completes — not at each suspend. An `await` inside a defer body is refused there,
  because the suspend would abandon the walker mid-run.

What a defer guarantees on the way out:

- **It runs on EVERY return path**, a tail-shaped `return f(x);` included — `return Ok(fd);`
  and `return Err(e);` are exactly that shape.
- **So a function with a `defer` or a `secret var` anywhere in its body never tail-calls.**
  `return f(x);` is an ordinary call there. For a deep SELF-recursion that matters: each level
  keeps its frame, so write the recursion as a loop, or move the `defer` into a small wrapper
  that calls a defer-free recursive helper. (A defer inside a nested closure literal counts
  for the enclosing function too — the scan is lexical.)
- **The return value survives the defer body, whatever its shape**: an `Ok`/`Err` payload, a
  `(a, b)` / `(a, b, c)` tuple, `ret2`, a two-word struct, an `f64`, an `f64v2`/`f64v4`. A
  defer body is ordinary code and may call anything.
- **A function with a `defer`/`secret var` is never inlined** — not by `#inline` (which warns
  `#inline ignored: body has a defer/secret block`) and not by the implicit inlining of small
  generic and SIMD-parameter functions. Its defer runs at ITS return, once per call.
- **Nor is a function whose body holds a `?`** — `#inline` on one warns ``#inline ignored: body
  has a postfix `?` ``, and a small generic function stays a call.

## Wiping a key

What a function's frame held stays in memory after it returns, until another call writes over it. There are two ways to
take a key out:

```cyrius
fn tag(key, msg, n): i64 {
    secret var pad[64];              # 0 again on every way out of the function
    var k = load64(key);
    var t = mix(&pad, msg, n);
    t = t ^ (k * n);
    k = 0;                           # what k held is gone
    return t;
}
```

- **`secret var buf[N];` and `secret var t = (a, b);`** promise that the bytes of the array or the tuple are 0 when the
  function returns, on every way out. The compiler writes the wipe. It covers those bytes alone: a word that you load from
  them into a local is that local's to wipe.
- **`k = 0;`**, for a local, a parameter or a field of a struct local, promises that the value which k held is in no memory
  that this function, or one it called, left behind. The compiler keeps the store, and it keeps such a local out of the
  registers that the functions it calls would save (6.8.8, x86_64: before, a called function's frame could hold the word).

An [optimized build](#an-optimized-build) keeps both promises. There a function that wipes, or that has a `secret var`
or a local of 1 KB or more, also clears the registers that its caller does not read, when it returns; but a local that
is read behind its wipe is gone from memory alone.

An assignment counts as such a wipe when it stores a constant (`0`, `1`, `-1`, `0.0`, a `const`'s name, `k ^= k`,
`k = k - k`, `k &= 0`, `k *= 0`) and

- it is, on some way out of the function, the last thing done with k: before an early `return`, before a `break`, at the
  end of a loop's round; or
- k is assigned no other value behind it, even when k is read there: `k = 0; if (k != 0) { .. }`,
  `while (k != 0) { ..; k = 0; }`. A `var k` or a `var s: S` in a loop is a new one in each round.

Any other assignment, `k = z;` or `k = if (c) { 0 } else { 1 };`, counts when it is the last mention of k and no way on
reads it. An ordinary `i = 0;`, a counter that is set back and counts again, is no wipe and costs nothing. So give a key a local of its
own: one that is set to 0, read on every way on, and then assigned another value counts as a counter, in the next round of a
loop too. And give a flag in a hot loop one of its own: a local that held data before counts as wiped, and stays in memory.

What no assignment reaches:

- **A copy without a name.** In `(k ^ f(x)) & 255` the stack holds k while `f` runs. Call first: `var y = f(x);`, then
  `(k ^ y) & 255`.
- **A copy with another name**: `var j = k;`, and the parameter of a function that you pass k to. Each is wiped where it lives.
- **An argument on the stack.** A call with more than six arguments, on Windows more than four, hands some of them over there.
  Pass the key's address.
- **A scratch register** may hold the word until an instruction uses the register again.

## Math Builtins

```
var angle = f64_atan(x);         # Arctangent (f64)
var n = f64_to(x);               # f64 → i64, truncating toward zero
var m = f64_neg(x);              # sign-bit flip: f64_neg(+0) is -0, NaN keeps its payload
# See lib/math.cyr for additional math functions
```

`f64_to` gives the same integer on every target: a NaN converts to 0, a value at
or above 2^63 (including +inf) to `0x7FFFFFFFFFFFFFFF`, and one below -2^63 (including
-inf) to `0x8000000000000000`.

**The bits of a NaN are the target's.** x86_64, riscv64 and cx give the left operand, quieted, when it is a
NaN, else the right one, quieted, and `0xFFF8000000000000` (an f32's `0xFFC00000`) for a NaN made from
numbers, as `0.0 / 0.0` is; aarch64 makes `0x7FF8000000000000` of that.

### `exp`, `ln`, `log2`, `exp2`, `sin`, `cos`, `atan`

`f64_exp`, `f64_ln`, `f64_log2`, `f64_exp2`, `f64_sin`, `f64_cos` and `f64_atan` promise the same on x86_64,
aarch64, riscv64 and cx: a finite result within **1 ulp** of the correctly rounded value, for **every** finite
argument, and the IEEE-754 / C special values:

- `ln` / `log2` of ±0 is -inf, of **any** negative number NaN, of +inf +inf; `log2(2^k)` is exactly `k`;
- `exp` / `exp2` overflow to +inf and underflow through the subnormals to +0;
- `sin(±0)` is ±0 and a tiny `x` comes back unchanged; `sin` / `cos` of ±inf or NaN is NaN;
- `atan(±inf)` is ±π/2 and `atan(±1)` is exactly the double nearest ±π/4;
- NaN in gives NaN out (its sign and payload are not promised).

**Where the code is.** `f64_sin` and `f64_cos` call `lib/math.cyr`'s `_f64_sin_polyfill` / `_f64_cos_polyfill`
on every target, so they need `include "lib/math.cyr"` everywhere; without it the compile fails with a message
naming the include. The other five are x87 instructions on x86_64, and the `_f64_*_polyfill` fns on aarch64,
riscv64 and cx, which need the include there (cx refused all seven before 6.8.8).

**What is NOT promised is the same bits on every target** for those five: x87 and the polyfill are both within 1 ulp,
but can land on different sides of a rounding boundary. When a program needs identical output everywhere (a
golden file, a seeded simulation), call `_f64_exp_polyfill` / `_f64_ln_polyfill` / `_f64_log2_polyfill` /
`_f64_exp2_polyfill` / `_f64_atan_polyfill` directly: they use only f64 add/sub/mul/div and integer bit
operations, so they give the same bits on every target (`tests/tcyr/crossos/f64_log_exp_polyfill.tcyr`
pins them) — but not across cyrius versions. Despite the `_` prefix the polyfills are supported
entry points (`docs/stdlib-reference.md`, *math.cyr*). `sin` and `cos` already give the same bits everywhere.

**None is correctly rounded.** x87 misrounds about 5 % of normal `exp` results, the exp / exp2 polyfills about
0.1 %. A program that needs the correctly rounded value calls `lib/ganita.cyr`'s `_cr` tier
(`ganita_f64_exp_cr`, `ganita_f64_ln_cr`, `ganita_f64_log2_cr`, `ganita_f64_sin_cr`, …; there is no `exp2` one).

### Remainder, fused multiply-add, rounding

**The floating-point remainder is a `lib/math.cyr` fn, not `%` (6.7.21).** `f64_fmod(x, y)` is C's
`fmod` and Rust's f64 `%`: x − n·y with n = trunc(x / y) taken as an exact integer, so nothing rounds
— the result has x's sign and |r| < |y|. `f64_fmod(1.0, 0.1)` is 0.09999999999999995, where the inline
`1.0 - f64_trunc(1.0 / 0.1) * 0.1` is 0 (the quotient rounds to 10.0). x = ±inf or y = ±0 gives the
NaN `0xFFF8000000000000`, a NaN operand comes back quieted (x's if x is one, else y's), y = ±inf gives
x, and an exact multiple gives a zero with x's sign (`f64_fmod(-6.0, 3.0)` is -0). `f64_rem_euclid(x,
y)` is Rust's `rem_euclid`: `f64_fmod`, plus |y| when that is negative. That add rounds, so a tiny
negative x gives |y| itself (`f64_rem_euclid(-1e-20, 24.0)` is 24.0); compare with |y| when you need a
strict [0, |y|). `f32_fmod` / `f32_rem_euclid` are the binary32 forms (the invalid NaN is
`0xFFC00000`). All four give glibc's bits on every target. **`%` on two f64 operands is the integer
remainder of their bit patterns**, and is warned: with `a`, `b` f64 7.5 and 2.0, `a % b` is
`0x001E000000000000`, not 1.5.

**`f64_fma(a, b, c)` is a·b + c rounded once (6.7.23)** — C's `fma`, Rust's `mul_add`, in `lib/math.cyr`.
`a * b + c` rounds twice: with a = 1 + 2^-30, b = 1 − 2^-30 and c = −1 it is 0, where `f64_fma(a, b, c)` is −2^-60.
It takes and returns `f64`, is exact up to its one rounding for every input (a subnormal result, or a product past
`DBL_MAX` that c brings back, included), and gives the same bits on every target: `vfmadd231sd` on an x86_64 whose CPU
has FMA3 and whose OS saves the AVX state, `fmadd` on aarch64, `fmadd.d` on riscv64, integer code on any other
x86_64 and on cx. A NaN result is always `0xFFF8000000000000`, whatever NaN went in. It is an ordinary library fn: the
name is not reserved, and each call costs a fn call. There is no f32 form.

**`f64_round` rounds a half to EVEN**, the IEEE default, on every target: `f64_round(0.5)` is +0, `f64_round(2.5)` is
2.0, `f64_round(-2.5)` is -2.0. Rust's `round` and C's `round` round a half AWAY from zero: that is
`lib/math.cyr`'s `f64_round_ties_away` (0.5 → 1, -0.5 → -1, 2.5 → 3; 0.49999999999999994 → 0, where
`f64_floor(x + 0.5)` gives 1), and `f32_round_ties_away` at binary32 (6.7.21).

### Rust's f64 / f32 surface (6.7.21)

`lib/math.cyr` carries what a Rust port needs:

- `f64_is_nan` / `f64_is_finite` / `f64_is_infinite` / `f64_is_normal`, `f64_copysign`, `f64_round_ties_away`;
- `f64_total_cmp` (IEEE totalOrder, -1 / 0 / 1: -NaN < -inf < -0 < +0 < +inf < +NaN — a deterministic sort key);
- `f64_fract_trunc`, Rust's `fract`, x − trunc(x): `f64_fract_trunc(-2.75)` is -0.75, where `f64_fract` is
  floor-based, 0.25;
- Rust's saturating `as` from a float, `f64_to_{i8,i16,i32,i64,u8,u16,u32,u64}_sat`: a NaN → 0, truncated, clamped to
  the type's range (`f64_to_i32_sat(1e10)` is 2147483647, `f64_to_u16_sat(-3.5)` is 0). `f64_to` is the i64 one;
- `f64_sin_cos` (`var s, c = f64_sin_cos(x);` binds two `f64`s), `f64_from_u64` (`u as f64` — `f64_from` reads its
  word as a SIGNED i64, so `f64_from(2^63)` is -2^63) and `u64_add_sat` (the `+|` operator saturates SIGNED i64).

Each but the three of the last line has an `f32_` form on binary32 bits (`f32_min`, `f32_max` and `f32_clamp`
too). Rust's constants are typed globals, so they are float operands: `F64_MAX`, `F64_MIN_POSITIVE`,
`F64_EPSILON`, `F64_INFINITY`, `F64_NEG_INFINITY`, `F64_NAN` and the `F32_*` twins (`F64_EPSILON * 4.0` is
2^-50; the older `F64_PI`, `F64_E`, … are untyped bit words). Every one except `f64_sin_cos` answers
what x86_64 rustc answers, bit for bit, on every target (`tests/gates/stdlib/f64_rust_surface_oracle.sh` checks it
against rustc). The one place Rust leaves the bits open, `min` / `max` of two NaNs, returns the second operand.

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

### A float's text: `lib/float_text.cyr` (6.7.23)

**The exact text.** `fmt_float_fixed(sb, x, n)` appends Rust's `{:.N}` and
`fmt_float_exp(sb, x, n)` its `{:.Ne}` to a string builder: the float's exact value rounded once, half to even, at any
precision (`0.1` at 20 decimals is `0.10000000000000000555`, `2.5` at 0 is `2`). `fmt_f32_fixed` / `fmt_f32_exp` take a
binary32 pattern; each has an `_a` form that answers -1 when the builder cannot grow and a `_buf` form with a stated
bound.

**The SHORTEST text**, the fewest digits that read back to the same float (the closest to its value among
them): `fmt_float_debug(sb, x)` is Rust's `{:?}` (`1.0`, `0.0001`, `1e16`, `5e-324`), `fmt_float_display(sb, x)` its
`{}` (`1`, never an exponent), and `fmt_float_serde(sb, x)` what serde_json writes (`1.0`, `1e+16`, `null` for a NaN or
an infinity). `fmt_f32_debug` / `_display` / `_serde` print a binary32 with its own digits: 0.1f32 is `0.1`, not
`0.10000000149011612`. Where two shortest candidates are exactly as close, Rust takes the upper digit and serde_json the
even one, so `{:?}` of 2^-25 ends `...313e-8` and its JSON `...312e-8`. `fmt_float_digits_buf(x, buf, tie_even, &exp)`
gives the digits and their exponent for a layout of your own. The `_a` and `_buf` forms are as above.

**`lib/fmt.cyr`'s `fmt_float` / `fmt_float_buf`** are the short printer, with a layout of their own: at most 18
decimals are computed and zeros written past them, 0 decimals print `2.0`, a NaN keeps its sign (`-nan`), and from 1e20
the text is an exponent form (`1.0e+20`).

## SIMD Vectors

Cyrius exposes fixed-width SIMD vectors as first-class types for math /
tensor hot paths. Lanes are stored as **bit patterns**: pass
each lane as its pattern (a float literal or `f64_from(n)` for `f64` lanes,
`f32_from(1.0)` for `f32` lanes, plain integers for the integer vectors) and
read results back with `f64_to` / `f32_to`. The compiler emits packed
machine instructions directly; `lib/simd.cyr` provides typed wrappers over
the raw builtins.

### Vector types

| Type     | Width   | Lanes        | On x86_64 |
|----------|---------|--------------|-----------|
| `f64v2`  | 128-bit | 2 × `f64`    | XMM       |
| `f64v4`  | 256-bit | 4 × `f64`    | XMM pair  |
| `f32v4`  | 128-bit | 4 × `f32`    | XMM       |
| `f32v8`  | 256-bit | 8 × `f32`    | XMM pair; YMM in the `f32v8_*` builtins |
| `i8v16`  | 128-bit | 16 × `i8`    | XMM       |
| `i16v8`  | 128-bit | 8 × `i16`    | XMM       |
| `i32v4`  | 128-bit | 4 × `i32`    | XMM       |
| `i64v2`  | 128-bit | 2 × `i64`    | XMM       |

The unsigned types (`u8v16`, `u16v8`, `u32v4`, `u64v2`) have the same lanes; no vector
operation tells signed lanes from unsigned ones.

**A vector type's name is not reserved.** A program may declare its own struct or union named
like any vector type above — `struct f32v4 { a; b; c; }` — and then that name is the program's struct
everywhere: a local, a by-value parameter, a return type, a field, a pointer target, `sizeof`; the
`lib/simd.cyr` functions of that name see the struct too. Each name is decided alone: the vector names no
struct takes stay vectors.

### Vector globals

A vector-typed **global** (`var g: f64v2 = 0;`) owns its 16 / 32 bytes and is used
through its address — `&g` with the pointer forms (`f64v2_add(&g, &h)` routes to
`f64v2_add_ptr`). A value-form read or write of it (`g = f(..)`, `var v: f64v2 = g;`,
`g = v;`) or an initializer other than `0` is refused by name: a value-form vector is a local.

At top level there is no frame for a vector result, so a call that returns a vector is refused there, in a
declaration, an assignment or an argument (*'mkv' returns a vector by value, and a vector result needs storage
in a fn's frame - call it inside a fn*). Make the call in a fn: store its lanes through `&g`, or read them into
a scalar there.

### What a vector parameter takes

There are two kinds. A **`p: *f64v2`** parameter is a pointer, one integer word as `p: *Pt` is (a C caller, or one
through `fncallN`, passes an address), and `p + 1` steps one whole vector. A **value-form `x: f64v2`** parameter is
the vector itself: XMM registers on x86_64, V registers on aarch64, one float register for each 8 bytes on riscv64,
a copy-in through a pointer on Windows; `lib/simd.cyr`'s `f64v2_add(a, b)` has two.

| Argument | `p: *f64v2` | `x: f64v2` |
|---|---|---|
| a vector local or parameter `b`, a closure's captured one | its address (the captured copy's) | the vector |
| `&b`, a `*f64v2` pointer | the pointer | refused — but see below |
| a call declared `: f64v2`, however called (`mkv(..)`, `mkg<i64>(..)`, a method, `callptr(&mkv, ..)`) | the address of a temporary | the vector |
| `*pb` of a `*f64v2`, `**ppb`, `*&b` | `pb`, `&b` | the vector behind it |
| a vector global `g` | its address | refused: pass its address to a pointer form |
| a vector of another type, the same size too | refused | refused |
| a struct value, anything else | refused | refused |

Parentheses around the whole argument change nothing. `lib/simd.cyr`'s names take both kinds: `f64v2_add(&a, &b)`
goes to the pointer form `f64v2_add_ptr`.

The refusals name the argument: `cannot pass 'f' to a parameter of a different vector type in a call to 'rd'`;
`cannot pass 's' to a parameter that is a pointer to a vector type in a call to 'rd'` (a struct value; `&s` and a typed
`*Pt` pointer convert freely); `value-form SIMD arg type mismatch (callee expects f32v8)` and `value-form SIMD arg must be
a 16-byte vector`; ``a value-form vector argument to 'lanes' is a local of its type, a call declared to return it (..) or
a dereference of a pointer to its type (`*p`) - got `5` ``.

**A vector passed where no vector is wanted** is refused as well: into a pointer of another kind — `p: *Pt`, `p: *i64`,
`p: **T` — with `cannot pass 'b' to a parameter that is not a pointer to its vector type in a call to 'rp' - pass &b for
its address`, and into a by-value struct with `cannot pass 'b' to a by-value struct parameter in a call to 'bv' - a vector
is not a struct`. That holds for a call's result and for `*pb` too.

An `async fn` takes no value-form vector parameter: pass a pointer.

### Packed-op builtins

The raw builtins take **pointer arguments** (a destination and the operand
addresses) plus a lane count `n`; the integer ops also take a compile-time
lane byte-width literal `w` (1/2/4/8). They are called inside a fn:

```
# 128-bit f32
f32v_add(&dst, &a, &b, n);        # packed add       (also f32v_sub / f32v_mul)
f32v_fmadd(&dst, &a, &b, &c, n);  # a*b + c, two roundings
var s = f32v_dot(&a, &b, n);      # horizontal dot → f32 bit pattern

# Integer 128-bit
iv_add(&dst, &a, &b, n, w);       # packed add   (also iv_sub / iv_mul)
iv_and(&dst, &a, &b, n, w);       # bitwise and  (also iv_or / iv_xor) — 6.7.22
iv_shr(&dst, &a, k, n, w);        # each lane >> k, logical (also iv_shl, << k) — 6.7.22
iv_tbl8(&dst, &table, &idx, n);   # dst[i] = table[idx[i] & 15], a 16-byte table — 6.7.22
var acc = iv_dp8(&a, &b, n);      # u8·i8 → i32 widening dot (exact on every target)

# 256-bit f32 (AVX2 on x86)
f32v8_add(&dst, &a, &b, n);       # packed add (also f32v8_sub / f32v8_mul)
f32v8_fma(&dst, &a, &b, &c, n);   # a*b + c, rounded once on x86 and riscv64
var s8 = f32v8_dot(&a, &b, n);    # 8-lane dot → f32 bit pattern
```

`f64v_*` are the `f64` ones, with `f64v_div`, `f64v_scale`, `f64v_abs`, `f64v_sqrt` and `f64v_axpy(&y, &x, alpha, n)`
(y += alpha·x) besides; `f64v256_*` are the same on 256 bits, but for `axpy`.

`n` is **exact** on every target: the packed loop runs over the whole registers and a scalar tail over
the rest, so exactly `n` elements are read and written and a dot sums exactly
`n` products — `dst` needs room for `n` elements, no more. A literal `n` that
is a multiple of the lanes (`f32v_add(.., 8)`) emits no tail. `iv_mul` supports the `i16` / `i32` / `i64`
widths (`w` 2 / 4 / 8; there is no 8-bit vector multiply, so `w = 1` is refused).

**Bitwise ops, shifts and the byte lookup (6.7.22).** Each is a statement that writes exactly `n` elements, on every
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

**`iv_dp8`** widens each u8 × i8 product before it is summed; the sum is an i32 on every target, wrapping past ±2^31.

**What an x86 CPU must have.** Most are SSE2. `iv_tbl8` needs SSSE3 (`pshufb`); `iv_dp8`, and `iv_mul` at 32-bit lanes,
SSE4.1.

**The float values are not identical on every target.**
`f64v_fmadd` / `f64v_dot` / `f64v_axpy` round once on aarch64
and twice on x86, riscv64 and cx, while `f32v8_fma` rounds once on x86 and riscv64 and twice on
aarch64 and cx (for one scalar, `lib/math.cyr`'s `f64_fma` rounds once on every target); and a
float dot sums in its target's order (lane accumulators on x86, aarch64 and riscv64, one
running sum on cx), so its last bits can differ. riscv64 goes lane by lane and leaves x86_64's
bits, a NaN's included, where `dst` is one
of the sources or lies clear of them. (A `dst` that overlaps a source by part has no promised
answer on any target: how many lanes are read before the first store is the target's. The
`lib/simd.cyr` wrappers that ask for AVX2 or FMA take their other path on riscv64, as on an x86 without them.)

> The bare `f32v8_*` and `f64v256_*` builtins emit **unconditional AVX2** on x86 (they `#UD` on a
> pre-AVX2 CPU). Call them only when `simd_has_avx2()` is true, or use the
> `lib/simd.cyr` wrappers below, which run on any x86.

### `lib/simd.cyr` typed wrappers

Each op has a **value form** and a **pointer form** with the same base
name; the parser's overload dispatch routes `&IDENT` call sites to the
`_ptr` sibling automatically:

```
include "lib/simd.cyr"

# In a fn's body: a value-form vector is a local.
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

| Type | Build | Read a lane | Operations |
|---|---|---|---|
| `f64v2` | `_make`, `_splat` | `_lo`, `_hi` | `_add` `_sub` `_mul` `_div` `_fmadd` `_dot` `_scale` `_abs` `_sqrt` |
| `f64v4` | `_make`, `_splat` | `_lane0` .. `_lane3` | the same |
| `f32v4` | `_make`, `_splat` | `_lane0` .. `_lane3` | `_add` `_sub` `_mul` `_fmadd` `_dot` |
| `f32v8` | `_make`, `_splat` | `_lane0_ptr` .. `_lane7_ptr` | the pointer forms alone: `_add_ptr` `_sub_ptr` `_mul_ptr` `_fma_ptr` `_dot_ptr` |
| `i32v4` | `_make`, `_splat` | `_lane0` .. `_lane3` | `_add` `_sub` `_mul`, and the bitwise and shift ones |
| `i64v2` | `_make`, `_splat` | `load64(&v + 8 * i)` | as `i32v4` |
| `i16v8` | `_splat` | `load16(&v + 2 * i)` | as `i32v4` |
| `i8v16` | `_splat` | `load8(&v + i)` | `_add` `_sub`, the bitwise and shift ones, `_tbl` |
| `u8v16` `u16v8` `u32v4` `u64v2` | — | a `load` | the bitwise and shift ones; `u8v16_tbl` |

The bitwise and shift ones (6.7.22) are `_and`, `_or`, `_xor`, `_shr` and `_shl`; `_tbl(table, idx)` is the byte
lookup. A wrapper's shift count is a parameter, so it is a computed count: it wraps at
the lane width, and `i8v16_shr(v, 9)` shifts by 1. `_shr` is logical on the signed types too. ⚠ `f32v8_add`, `f32v8_fma`
and the other `f32v8` names without `_ptr` are the bare builtins above, with a destination and a lane count: the
`&IDENT` routing does not reach the wrapper from them.

### What a vector costs (6.7.23)

Three things compile to the instructions they name on x86, aarch64 and riscv64, inside a fn, whoever wrote the code: the
compiler looks at its shape, not at a library name.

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

cx computes the same values by ordinary loads, stores and loops.

A 16-byte vector local or parameter, or each half of a 32-byte one, is held in a register from its first write to its
last read (xmm6-xmm15 on x86, v16-v31 on aarch64) when every use of it is an operation, a copy into a
parameter or a return. It stays in the frame when its address is taken, a lane of it is read, it is copied word by word
(`var b: f32v4 = a;`), or a call comes between the two; on aarch64 also when it lies more than 256 bytes into the frame.

### Runtime capability gating (x86)

AVX2 and FMA are **not** the x86-64 baseline, so the 256-bit path is
guarded by a cached CPUID probe:

```
if (simd_has_avx2() == 1) { /* YMM path available */ }
if (simd_has_fma()  == 1) { /* vfmadd231ps available */ }
```

`simd_has_avx2()` is 1 when the CPU implements AVX2 **and** the OS saves the ymm state (without it every VEX
instruction faults); `simd_has_fma()` is 1 on the same OS check and the CPU's FMA3 bit, a *different* one. Both are 0
off x86, and under a kernel or a hypervisor that has not enabled the ymm state (`noxsave`, a masked XSAVE). FMA3 is an
older CPUID leaf's bit than AVX2: a machine that hides leaf 7 answers 0 and 1.

The fma / dot wrappers read these and fall back to 128-bit ops when a feature is absent, so consumer code stays
correct on any x86 CPU: `f32v8_fma_ptr` (the FMA bit), `f32v8_dot_ptr` (the AVX2 bit), and
`f64v4_fmadd` / `f64v4_dot` and their `_ptr` forms (the AVX2 bit). The add / sub / mul / div wrappers take the 128-bit
path always: at a fixed lane count a dispatch would cost more than the ymm kernel saves. Where
ymm pays — a batch loop over many lanes — call the `f64v256_*` /
`f32v8_*` builtins directly behind `simd_has_avx2()`.

### Portability

Every vector type, builtin and wrapper is available on every target, value-form parameters and results included:

- **x86_64** (Linux, macOS, Windows) — SSE and AVX2.
- **aarch64** — NEON. The 256-bit types are two 128-bit halves: there is no native 256-bit path. Rounding is in
  *Packed-op builtins*.
- **riscv64** — single lanes, with x86_64's bits: the RV64GC base has no vector instruction, and none is used where a
  processor has them.
- **cx** — a scalar loop over the lanes.

## Includes

```
include "lib/string.cyr"
# Textual inclusion — file contents replace the include line
```

An include is a whole line: after the file name only blanks, one `;` and a `#` comment may
follow (`include "x.cyr"`, `include "x.cyr";`, `include "x.cyr"  # note`). Anything else — a statement, a second
include — is refused at its first character:

```text
error:<source>:1:29: expected the end of the line after an include's file name
```

Includes are **include-once by spelling**: a second `include` of the same spelling is skipped, so a
file's top-level statements run once and its fns are defined once. The key is the spelling as
written (`"./a.cyr"` and `"a.cyr"` are two spellings). A program may take in any number of files
(256 until 6.8.9).

### Where an include is looked for

`include "<path>"` opens the first of these that is there:

1. `<path>` from the current directory (for a `lib/` path, first the copy that a local or a `--locked`
   resolve put under `build/`);
2. for a path that begins `lib/`, the installed library of the compiler's own version:
   `$CYRIUS_HOME/versions/<version>/lib/`, or `~/.cyrius/versions/<version>/lib/` when `CYRIUS_HOME` is
   unset or empty. This is how a program outside any project finds the standard library;
3. `<path>` beside the file you build (`#@incdir`, below).

With none of them, `error: cannot open include file: lib/string.cyr`. Rule 2 holds on Linux, macOS and
Windows (the last two since 6.8.5); on Windows the home directory is `%USERPROFILE%`, either slash will do, and a name
outside ASCII is read as it is.

- A `CYRIUS_HOME` that is set is the only place looked in. One that names the wrong directory, or whose
  library lacks the file, is an error: the library of `~/.cyrius` is not mixed in.
- A home longer than 1984 bytes is not used, and is not cut short to another directory.
- With neither variable set there is no installed library to look in. The compiler guesses no directory: on
  Windows a path such as `\root\.cyrius` is on the current drive, where another user may have made it.
- agnos has no such home, so its compilers have rules 1 and 3 only.

In a project the file rule 2 finds is one that neither `lib/` nor `cyrius.lock` covers, so the build names it:
see *An include of a module `[deps] stdlib` does not list*.

### File-relative resolution — `#@incdir`

cycc reads its source from **stdin**, so it never learns where that source lives, and an
`include` resolves against the current directory. For a file such as `src/sub/a.cyr` whose `include "b.cyr"` names a
file right next to it, `cyrius build` passes the entry file's directory in-band, as a marker written as the
**very first bytes** of the materialised source:

```
#@incdir src/sub
```

You do not write this yourself — the CLI emits it. What matters for using the language:

- Resolution is **current directory first**: the marker is asked last, so it can only turn an error into a
  success. It is a comment to a compiler that does not look for it.
- **It takes a relative directory without `..`**, and only at byte 0: a hostile `.cyr` can write one too, and must not
  reach a file outside the project with it. A rejected marker is unset, so the include fails as without it.
- ⚠ So `cyrius build /abs/dir/x.cyr`, or a source reached through `..`, gets no marker, and its includes are looked for
  from the current directory alone. Build with a path relative to it.

### Line numbers in the entry file and the modules

`cyrius build` prepends lines in front of your entry file: `#@incdir`, `#@pkgver`, one
`include` per `[deps].stdlib` module, one `#define` per `-D`, and the **entire text** of
every `[build].modules` file. Two more markers keep the diagnostics right, and you never write either:

- **`#@srcline`** is the last thing before your file: `<source>` is line 1 there, so a diagnostic matches your
  editor's line numbers however much stands above it. It is honoured once.
- **`#@module "<path>" <lines>`** stands before each `[build]` / `[test]` module's text, so **each module is its own
  file** (6.7.19): a diagnostic in it names the module and its own line, `private` in a module covers that module alone,
  and `--strict` refuses one public fn defined in two modules, or in a module and the entry, naming both. The marker is
  honoured only in the prelude that the CLI writes, so a module's text, the entry and an included file cannot re-point
  a file span with it.

Raw `cat file.cyr | cycc` gets neither marker.

### Kernel-mode module restriction — `#host_only`

A stdlib module that depends on a host OS marks itself with `#host_only` in column 0. A
bare-metal build — a bare-metal `--target` (which sets `CYRIUS_KERNEL=1`) or a
source `kernel;` declaration — that **includes** such a module fails with a message
naming it, instead of compiling and faulting at runtime inside the kernel:

```text
error: bare-metal build includes host-only module: lib/fs.cyr (marked #host_only; not available under CYRIUS_KERNEL)
```

Annotated: `lib/fs.cyr`, `lib/process.cyr`, `lib/net.cyr`.

- Only **your own** includes are checked. Modules `cyrius build` prepends from your
  manifest's `[deps].stdlib` are not your kernel's choice and do not fail the build.
- Unannotated modules are always allowed, and an annotated one compiles normally for every host target.
- Add `#host_only` to your own modules to get the same protection.

## Visibility — `private` / `public` (v6.5.0; scoped at insertion since v6.5.38)

By default every fn and global var is visible everywhere. A file opts IN to encapsulation by declaring
`private`:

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
  and to the WHOLE file, wherever in it the marker sits. Inside a fn body or a block it is *unexpected private*.
- There is **no per-item `private`**. `private fn h()` on one line is a hard error naming
  the file-level form — `private` alone on its own line, or `private;`, which
  closes the statement and lets an item follow on the same line.
- `public` marks one item. It is meaningful only inside a `private` file; in an
  ordinary file everything is public already, so it is a no-op you may write for
  documentation. `pub` is the same word.
- Referencing a private item from another file is a **hard error**, and one compile lists every violation:

```text
error:src/use.cyr:12:19: 'helper' is private to its file
        var x = helper();
                      ^
```

- **It covers fns, consts and global variables, arrays included, and every way of reaching them**: a call,
  `&helper`, a method `s.m()` or `S_m(&s)`, an operator's fn, a `const fn` in a const context, and a reference that
  stands EARLIER in the unit than the definition. A `public fn f<T>` is reachable at every instantiation.
- **Enum constants and type names carry no visibility**: they are always public.
- **`public` marks exactly one item, and only one that can carry visibility.** On a `struct`, `union`, `enum`, `impl` or
  `use` it is accepted as documentation and never carries over to the declaration after it. So `public impl Tr for T
  { … }` marks **no** method: put `public fn` on each method you export. One `public var a, b = f();` exposes **every**
  bound name.
- **A `#derive` follows its type**: a `public struct` / `public enum` gets public codecs and accessors, any other type in a
  private file private ones. The codecs' shared helpers (`_cy_*`) are written once per compilation and are always
  public, so every `private` file's derived codecs reach them.
- `public`/`private` control **visibility, not linkage**. A private fn is left out of a `shared;` object's exported
  symbols and of `cyrius api-surface`; an `object;` file's symbol table still lists it.
- **A source file cannot forge its own identity.** Visibility is decided from the preprocessor's `#@file` markers, and
  a line of source that spells one is rewritten to an inert comment, wherever source enters the preprocessor.
  `#@file` inside a **string literal** is data and is left alone. This is not a sandbox — whoever writes the line
  already controls the source being compiled — but `private` is meant to be checkable.

Both names are reserved words — see the reserved-word note under *Functions*; you
cannot use `public`, `pub`, or `private` as identifiers.

### One fn name in two files

**A private fn cannot be replaced by another file's same-named fn.** Two files
may each define a private `_helper`; each file's calls bind to its own, in whichever order they are included. A public
fn of the same name stays reachable from everywhere else:

```text
# a.cyr                          # b.cyr
private                          fn _helper(x) { return 7; }   # public
fn _helper(x) { return 1; }      fn b_entry() { return _helper(0); }  # -> 7
public fn a_entry() {
    return _helper(0);           # -> 1, always a.cyr's own
}
```

**Two definitions that are not private** are, by default, a `duplicate fn ... last definition wins` warning, and the last
one answers every call, the first file's own included. It is a hard error when the two disagree about arity or about
the rest of the call signature. **Under `--strict`**
(`cycc --strict`, `cyrius build --strict`, `[build] strict = true`; 6.7.19)
one public fn defined in two files is an **error** naming both, and nothing is written:

```text
error:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' is defined in src/a.cyr and src/b.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)
```

One file is one file however an include spells or resolves it: `a.cyr`, `./a.cyr` and a path that the entry's own
directory resolves to the same file. The main source is `<source>`, and each `[build]` / `[test]`
module is its own file. Two definitions **in one file** are only a warning, strict or not: that is a redefinition of one
symbol, not a collision between two files.

A call is typed and checked by the last definition, wherever it sits: with `fn gp(): *H` then
`fn gp(): i64`, `gp() + 1` adds 1. An earlier definition's body is still checked against its own declaration, and keeps
nothing alive: a fn only a losing body calls is dead code.

## Preprocessor

```
# Conditional compilation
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

The full set: `#ifdef`, `#ifndef`, `#if`, `#else`, `#elif`, `#endif`, and `#ifplat` / `#endplat` below. State is
tracked per nesting level, and nested blocks skip cleanly inside a parent's skipped arm.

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
for one spelled `LEVEL==2`, and `#define AA=3` defines one spelled `AA=3`. The compiler says what it read:
``warning:<source>:3:8: #ifdef reads the name 'AA;': a name runs to the next blank, and this is no
identifier``. The same holds for a number `#if` does not read (`== 0x10`, `== OTHER`), for a second
test on the line (`&& B == 2`) and for arithmetic (`#if LEVEL % 2 == 1`, `+`, `-`, `*`, `/`, `^`), which
no directive reads: ``#if reads one test, and not this: '% 2 == 1'``. A note after the operand stays
silent (`# why`, `// why`, `- why`), and so does `#if 0`: it skips its block, as it looks.

A directive's keyword, name and value are separated by any run of spaces and TABS. An `#else` / `#elif` / `#endif` /
`#endplat` with no open block, and a block still open at the end of the input, are errors naming the directive's file and
line. A block takes ONE `#else`, and it is the block's last arm: `#else after #else` and `#elif after #else` are errors.

**Preprocessor limits.** Each table below is fixed-size, and past its limit the
compile is refused with an error that names the limit (and the entry, where there
is one).

- **Nesting: 64 levels** of `#if` / `#ifdef` / `#ifndef` / `#ifplat` in the main
  source and within each included file (an included file starts its own count).
- **Function-like macros (`#define NAME(a, b) …`): 16, in the main source only.**
  The 17th, a second `#define` of the same function-like name, and a function-like `#define` in an included file
  are refused by name (expansion runs after every definition is read, so only one
  definition could ever apply). An invocation must pass exactly as many arguments as the
  macro has parameters — `Z()` or `Z( )` for none. Arguments are split at every comma
  outside parentheses, one in `{ }`, `[ ]` or a closure's `|x, y|` included. A
  string or char literal is one piece: `M("a, b")`, `M(')')` and
  `M("(")` each pass one argument. An `include` line between a call's parentheses is refused, naming the macro.
- **`#define` names: 16, including the target's builtins** (`CYRIUS_ARCH_*`,
  `CYRIUS_TARGET_*`, … — three on x86_64 Linux). A name counts once however often it
  is defined, and a redefinition's value applies to the `#if`s that follow it in
  the same file.
- **A function-like macro's parameter list, and one invocation's arguments: 511
  bytes each**, counting the separators.

⚠ **A file's own directives are all read before the files it includes are.** So a conditional after an `include` sees
neither a name nor a new value that the included file defines, and every `#define` of a file is in force inside the
files it includes, one written BELOW the `include` line included: with `#ifdef X` inside `inc.cyr`, `include "inc.cyr"`
followed by `#define X` takes the X arm, where the same lines in one single file take the `#else` arm.

`#ifplat <plat>` is a tighter spelling for architecture dispatch,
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
`#ifplat` works in the main source and in included files.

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

The standard library does so: `atomic_*`, the thread starts, `thread_local_get` / `_set`
and `dl_setjmp` / `dl_longjmp` stop the build of a target they have no arm for.

`#bounds` (6.7.8) — a line of its own in the entry file's leading block (blank lines, `#` comments
and `include "…"` lines may precede it) — switches the
[bounds-checked mode](#the-bounds-checked-mode-678) on for the whole program, and the compiler then
predefines `CYRIUS_BOUNDS` for `#ifdef`. Anywhere else, and with an argument, it is refused by name.

`#release` (6.8.8), a line of its own in the same place, asks for an [optimized build](#an-optimized-build). Nothing is
predefined for it. Anywhere else the line is refused by name. With a text behind it, `#release 1.4`, it is a comment.

### Macros: what is expanded

A `#define NAME(a) …` macro is expanded where an identifier starts, outside a string literal and outside a comment: a name
that merely ends an identifier (`myID(5)` with a macro `ID`) and a name inside a string are left alone.

- **In the body** a parameter's name is replaced where it is a whole word: with
  `#define M(a) (xa + a + 0xa)` only the middle one is. A string or char literal in the body stays as it is written: with
  `#define M(a) (a + 'a')`, `M(1)` is 98. One in an argument keeps its bytes, a newline in it included.
- **The result is not read for macros again**: a macro named in an argument or in another macro's body is an
  `undefined function`.
- **A comment is a comment**, inside a call's arguments and at the end of a body too:

  ```
  #define SET2(a, b) a; b   # two statements
  var x = 0;
  var y = 7;
  SET2(x = 1   # first, x
  , y = 2);
  syscall(60, y);           # exits with 2
  ```

  An ATTRIBUTE line (`#inline fn f(): i64 { return N(5); }`) is not a comment, so a macro call there expands.
- **A diagnostic past an expansion points into the source.** A macro call and a `#derive`'s generated fns are expanded
  in-line, and an error later on that line reports the column as the source has it, with the source line as its excerpt. A
  token the expansion itself produced is reported at the call, or just past the declaration's `}`.

### Where a directive's name ends

**A directive's and an attribute's name ends at a word boundary**: the next byte must be whitespace or the end of the
input. Anything else and the `#` opens an ordinary comment, so `#endifoo note`, `#ioctl numbers`, `#allocator notes` and
`#io(fd) reads a byte` are comments. Three attribute names also end at `(`: `#deprecated("…")`,
`#pe_import(…)` and `#assert(…)`, whose expression may stand in parentheses.

⚠ **A `#` is not always a comment.** `#naked`, `#inline`, `#pure`, `#io`, `#alloc`,
`#must_use`, `#regalloc`, `#deprecated`, `#assert` and `#pe_import` are attribute TOKENS, and
the lexer keeps reading the line after them — so `#naked fn isr() {` opens a real brace.

**A directive inside a string literal is data.** A line of a multi-line string that begins with `#ifdef`, `#define`,
`#ref`, `#host_only` or another directive is part of the string.

## Attributes

Function-level attributes flag intent at declaration; the compiler
warns at call sites or compile time.

```
# discarding the return value at statement level is a bug
#must_use
fn checked_op(x): i64 { return x * 2; }

fn main() {
    checked_op(21);     # warning: #must_use result of 'checked_op' is discarded
    var r = checked_op(21);   # OK
}

# block marker for ABI-crossing / unchecked memory ops
@unsafe {
    store64(some_raw_ptr, 0);
    var x = load64(some_other_raw_ptr);
}
# Nested @unsafe blocks emit a stylistic warning but compile.
# Under the bounds-checked mode a subscript inside @unsafe is not checked.

# fn-level deprecation; warns at every call site
#deprecated("use sha256_init() — sha1 is collision-broken")
fn sha1_init() { ... }
```

- **`#must_use`** warns only when the result is dropped at expression-statement
  level (`fn();`, or the last method of a chain, `p.bump().m();`); an assignment, `return fn();` and an argument are
  unaffected.
- **`#deprecated("reason")`** requires a string argument and warns at every call. A bare `#deprecated`, and one inside an
  expression, is refused at its own token.
- **`#pure`** warns when its fn calls an `#io` or an `#alloc` one, wherever the callee is defined: a plain call,
  `return wr();`, a method, a generic instance (`#pure fn calls #io fn 'h<i32>'`).

They work the same on every target, before and after the first top-level statement.

**An attribute belongs to the fn definition it precedes**, with any statements in between: `#must_use` / `x = 1;` /
`fn f` marks `f`. In an `impl` body it belongs to the method it precedes, and the dot call `p.m(..)` gets the checks
a plain call gets:

```
struct Acct { bal; }
impl Acct {
    #must_use
    fn take(self, n): i64 { self.bal = self.bal - n; return self.bal; }
    #deprecated("use take")
    fn withdraw(self, n): i64 { return Acct_take(self, n); }
}
```

### `#deprecated` on a variable or a constant (6.7.20)

`#deprecated("…")` also marks a **top-level `var` or `const`**:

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
`--strict` does not make the warning an error. `pub` may stand before or after the attribute, one attribute before
`var a, b = f();` covers both names, and statements and `#assert`s may stand between it and the declaration.
A parameter, local, field, method or struct literal label of the same name is not the
global and does not warn.

### An attribute no fn takes is dropped, with a warning (6.7.20)

A fn attribute that meets a declaration of another kind
first (a `var`, `const`, `struct`, `enum`, `union`, `trait`, `impl` or `use`), or the end of its
block, of an `impl` body or of the file, and ANY attribute written inside a fn body, is reported at its own token, and no
fn takes it. (`#deprecated` before a top-level `var` / `const` is taken, as above.)

```
#must_use
var X = 1;      # warning:<file>:1:1: #must_use applies to a fn; it is followed by var 'X' (line 2), so it is dropped
fn f(): i64 { return 1; }   # f is not #must_use
```

Under `--strict` the same report is an error (`…, and --strict refuses an attribute no fn takes`) and
no binary is written. An attribute before a top-level `if` / `while` passes over its block to the fn after
it. One written before an `impl` marks no method: write it on the method, inside the body.

### `#naked` — a body with no frame

`#naked` before a fn or a method takes away its prologue, its frame and its epilogue. The body is `asm` that returns by
itself, with `ret` or, in an interrupt handler, `iretq` (aarch64 `eret`, riscv64 `sret`). It has to: nothing ends it for
you, and the fn written after it may not be in the program (*Dead code*).

A handler of interrupts or traps gives every register back as it found it, those that a call may change too: the code it
stops may hold a value in any of them. (Since 6.8.8 an expression keeps operands in `x10` to `x15` on aarch64, and in `t3`
to `t6` and `a6` on riscv64.)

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

On a generic, `#naked` holds for every instance, and each refusal is said once, at the template's line.
cx takes no `#naked`: the fn is an ordinary one there, and may hold all of these.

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

**What it takes (6.7.23; structs, operators and struct-returning methods 6.8.0):** up to 6 parameters
(scalars, pointers, structs, tuples, vectors), a struct result of any size, and a body of up to 64 tokens with `if` / `elif` / `else`,
`switch`, early `return`s and locals. A method takes it too (`c.at(i)`), an operator's fn (`a - b` with
`#inline fn V3_sub(a: V3, b: V3): V3`), and a generic passes it to its instances.

**The copy means what the call means.** The
arguments run once each, in order, before the body's work; a `return` leaves the body, not the caller; a local starts
afresh each time; the body's names are its own; and a struct parameter is the body's own copy, made when its argument is
reached, so the body's writes never reach the caller's. When the body only reads such a parameter, and nothing can change
the argument meanwhile, the compiler reads the argument where it lives and makes no copy: no value changes by it.

**What it refuses is still called, and warned** with `#inline ignored: ` and the reason: `fn takes more than 6
parameters`, `body exceeds 64 tokens`, `body has a loop`, ``body has a postfix `?` ``, `body has a defer/secret block`,
`body has inline asm`, `body has an await`, `fn has parameter defaults`, `fn is variadic`, `locals take more than 512
bytes`, `an array of the body has static storage`, and an `async fn`'s own.

A few calls of a fn it takes stay calls, with no warning: one at top level, one of a fn inside its own body, one
written deeper than three copies inside each other, in a very large fn those past 256 KB of copies, and, in the body of
an `async fn` that awaits, one of a fn that returns a struct of 9 to 16 bytes or takes one from a call. The address
of an `#inline` fn (`&hmax`) is an ordinary fn's. Small generic fns and fns with a vector parameter are copied without
being asked, within tighter limits.

### `#assert` — a check at compile time

`#assert EXPR, "message";` checks a compile-time fact and stops the build
with `#assert failed: message` when it does not hold. The message is optional.

```
enum Wire { HDR = 16; }
struct Hdr { magic; len; }
#assert sizeof(Hdr) == Wire.HDR, "Hdr must match the wire header";
```

EXPR is any const expression ([Constants and `const fn`](#constants-and-const-fn-672)): literals, consts, enum
constants (`EB` / `E.EB`), `sizeof(T)` of any [type name](#type-names-6616), `const fn` calls, arithmetic, a comparison,
`&&` / `||`. A name that is not a constant is reported once, by name (`unknown name 'foo'`, `'p' is a variable`), and so is
an unknown type (`unknown type 'i8zz' in #assert sizeof`).

- **It ends at its `;`, or at the end of its line.** After the expression only `,` and the message, `;` or the line's end
  may follow, and after the message only `;` or the line's end. Anything else is one error at its first token, and the
  rest of that line is skipped, so the next line reports its own errors. In a one-line block write the `;`:
  `{ #assert 1 == 1, "m"; }`.
- **Every failing assert and any other error in the file is reported**, and no binary is written.
- A top-level `#assert` is a declaration: structs, enums and fns may follow it.

A `#deprecated` or `#assert` message prints on its diagnostic's own line, whatever it
holds: a byte below 0x20, 0x7F and `\` print escaped — `\n`, `\r`, `\t`, `\\`, `\xNN` —
and every other byte as it is, so UTF-8 text is unchanged.

## Project Structure

```text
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
    smcyr/             smoke harnesses — cyrius smoke (fail-fast quick-validation)
      compile_minimal.smcyr
    scyr/              soak harnesses — cyrius soak
      alloc_pressure.scyr
  benches/             benchmarks — cyrius bench scans here
    bench_alloc.bcyr
  fuzz/                fuzz harnesses — cyrius fuzz scans here
    fuzz_parse.fcyr
  dist/                bundled distribution (cyrius distlib)
    myproject.cyr
  lib/                 resolved deps (created by cyrius deps)
  build/               compiled binaries (gitignored)
```

**Discovery roots** — a harness outside every root for its extension is silently ignored; each root is walked
**recursively**:
- `.tcyr` → `tests/` (`tests/tcyr/` is the convention)
- `.bcyr` → `benches/` or `tests/`
- `.fcyr` → `fuzz/` or `tests/`
- `.scyr` → `tests/scyr/` or `soak/`
- `.smcyr` → `tests/smcyr/` or `smoke/`

`cyrius test` / `bench` / `fuzz` also take files and directories (`cyrius bench benches/perf`): `cyrius test <file>` runs
that file, `cyrius test <dir>` every `.tcyr` under the directory, and with several operands each file runs once. A path
that does not exist is refused, and a run that finds nothing exits 1. The suite forms, and every `bench` / `fuzz` / `smoke`
form, end with an `N passed, M failed` tally of the files they ran.

`cyrius soak [N]` runs the project's tests N times (100 when no number is given), each time as a bare `cyrius test` does,
`[test]` included, and then each `.scyr` harness once. It exits 1 when an iteration or a harness failed, or when there is
neither a test nor a harness. In a cyrius checkout an iteration is the self-host check of this host's compiler and then
`tests/tcyr`. Before 6.8.8 every project's `src/main.cyr` was taken for a compiler, and the verb failed.

**What `cyrius test <file>` says.** It prints the test's own output (its `N passed, M failed (T
total)` assert summary), and its exit status is the test's: non-zero, with a
`FAIL:` line naming the file, when the test exits non-zero, dies of a signal, times out, or exits
0 with an assert summary that reports failures (or, when its source calls `assert_summary()`, with
none or one of 0 assertions). The `FAIL:` line says which: `(exit 3)`, `(killed by signal 11
SIGSEGV — …)`, `(timed out after …)`. The exit status is the shell's `128 + signal` for a signal; a test that
EXITS with 232 or 139 says `(exit 232)` / `(exit 139)`.

## Manifest keys (`cyrius.cyml`)

Every key is declared once in the
CLI (`cbt/manifest.cyr`) with what reads it; `cyrius help manifest` prints that table and this
one mirrors it (`tests/gates/toolchain/manifest_key_inventory.sh` checks both against each
other and against what the ecosystem's manifests actually write). Status: **read** — something
reads it; **held** — recognised, deliberately not read yet, warned by name when present;
**dropped** — never read, warned by name when present; **info** — metadata for people and
package recipes, never changes a build. A key nothing knows — a typo — and a table nothing reads
(`[dev-dependencies]`) are warned by name.

**One precedence for every key: argument > environment > manifest > default.** A key with no argument or environment
channel (a `—` in the table) has no such rung. Values are TOML: `"…"` with
escapes, `'…'` verbatim, `true`/`false`, arrays (multi-line, with comments); a CYML body after
a `---` line is prose, never configuration. A mistyped value (`dce = "yes"`) is refused by name.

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
| `[build]` | `release` | read | — | `CYRIUS_RELEASE` | `--release/--no-release` | every compile but those of distlib, lint, lsp, package, publish, pulsar and self: an optimized build, for x86_64 Linux, Intel macOS and agnos; every other target builds as without it (bool); an entry file's #release line is the lowest rung |
| `[build]` | `bounds` | read | — | `CYRIUS_BOUNDS` | `--bounds` | build / run / test / fuzz: the bounds-checked mode (bool); an entry file's #bounds line is the lowest rung |
| `[build]` | `strict` | read | — | — | `--strict` | cyrius build: cycc --strict, one public fn defined in two files is an error, and some warnings are errors, such as a case with no body or a field declared twice (bool) |
| `[build]` | `defines` | read | — | `CYRIUS_DEFINES` | `-D` | cyrius build: one #define each (NAME, or NAME, a space and a number) |
| `[build]` | `fae` | read | — | `CYRIUS_FAE` | `--fae/--no-fae` | cyrius build --agnos: the program is a FAE file, agnos's own format, and not an ELF (bool) |
| `[build]` | `target` | held | — | — | — | pass --target / --aarch64 / --riscv64 / --win / --agnos on the command line |
| `[build]` | `features` | dropped | — | — | — | features are [features] + --features |
| `[coverage]` | `programs` | read | — | — | `--programs` | cyrius coverage: RUN programs in the corpus (globs) |
| `[coverage]` | `exec` | read | — | — | `--exec` | cyrius coverage --exec: RUN programs built instrumented and run; the fns they enter are counted (globs) |
| `[sections]` | `base` | read | — | — | — | bare-metal builds: the image load base |
| `[embed]` | `*` | read | — | — | — | every compile: the file's bytes as NAME() / NAME_len(), prepended before the entry |
| `[test]` | `files` | read | — | — | `<path>...` | bare cyrius test: these (file / dir / list) first, then tests/ ([build] test is the older spelling) |
| `[test]` | `modules` | read | — | — | — | test / bench / fuzz compiles only: these files prepended before the entry |
| `[test]` | `defines` | read | — | `CYRIUS_DEFINES` | `-D` | test / bench / fuzz compiles only: one #define each, as [build] defines |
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

### Notes on single keys

- **`[build]`** configures every `cyrius build` in the project — a bare one AND `cyrius build <other source> <out>`:

  ```toml
  [build]
  entry = "programs/smoke.cyr"
  output = "build/sakshi-smoke"
  defines = ["SAKSHI_SMOKE"]   # one `#define NAME` each; -D NAME / CYRIUS_DEFINES=A,B replace the list
                               # a value follows a space: "LEVEL 3", -D 'LEVEL 3'; a bare NAME is 0 in `#if`
  dce = false                  # keep what nothing uses, as --no-dce and CYRIUS_DCE=0 do. True by default
  release = true               # an optimized build; --release / CYRIUS_RELEASE=1; see An optimized build (6.8.8)
  bounds = true                # the bounds-checked mode; --bounds / CYRIUS_BOUNDS=1; see The bounds-checked mode
  fae = true                   # `cyrius build --agnos` writes a FAE file, agnos's own format, and not an ELF (6.8.6)
  ```

- **`dce`** is one key for every verb that compiles a program (6.8.6): `build`, `run`, `test`, `bench`, `fuzz`, `check`,
  `smoke`, `soak`, `doctest`, `audit` and `coverage --exec`, so the program that is tested is the one that is built. It
  is on unless something turns it off: a program carries only the functions, the
  globals and the literals that it uses, and one note says what went ([Dead code](#dead-code)). `--dce` / `--no-dce` beat
  `CYRIUS_DCE` (`1` or `0`; any other value is refused), which beats the key. `distlib`, `publish`, `package`, `lint` and
  `lsp` do not read the key: their compiler sees what the shell has. `self` and `pulsar` build the toolchain itself, and
  take neither. `capacity` always compiles with it off: it measures the whole program.
- **`release`** is read by the same verbs, and by `capacity` too, whose figures are then those of the code that a build
  writes. `--release` and `--no-release` are `cyrius build`'s alone. For the others there is the variable:
  `CYRIUS_RELEASE=1 cyrius bench`.
- **`defines`** — from `-D`, `CYRIUS_DEFINES` and `[test] defines` alike — are one `#define` line each, so each must be a
  name (`[A-Za-z_][A-Za-z0-9_]*`), alone or followed by a space and a value, or a macro (`-D 'SQ(x) ((x)*(x))'`). An empty
  one, one holding a control character and one that is no name (`AA;`, `9X`, `-D AA,BB`) are refused by name. ⚠ `-D
  NAME=VALUE` defines a name spelled `NAME=VALUE`, not `NAME`, and is warned with the spelling that sets a value. On `run`,
  `-D` is a command-line choice alone.
- **`strict = true`**, like `cyrius build --strict`, hands cycc `--strict`: one public
  fn defined in **two files** is then an error naming both ([One fn name in two files](#one-fn-name-in-two-files)), and
  some other warnings are errors, each named where the guide has it. The argument beats the manifest; there is no
  environment channel.
- **`test`** is the older spelling of `[test] files`: what a bare `cyrius test` runs FIRST,
  before every `.tcyr` under `tests/`. A file both name runs once, and a declared path that does not exist is a named
  failure.
- **`test_standalone = true`** makes `cyrius test` (every form, and `cyrius audit`'s
  test sweep) compile each test with only the includes the file itself writes: no `[deps] stdlib`
  prepend. It is for a project whose tests are self-contained: a test may then define a fn that some prepended module
  also defines. `[embed]`, `[build] modules` and defines still apply.
- **`src`** is read only when `entry` is absent.
- **`[deps] stdlib`** is a leaf name or an array of leaf names; any other value (`5`, `[5]`, `true`, an
  inline table) is refused by name before anything is written.
- **`[deps.NAME]`'s `path` / `git` / `tag` / `target`** must be TOML strings (`tag = 'v1'` reads `v1`; a bare `tag = v1` is
  refused by name).
- **`target`** is an architecture — `x86_64` (or `x86`), `aarch64` (or `arm64`), `riscv64` — or a system —
  `linux`, `windows`, `agnos`, `bare-metal` — or `cx`, and the dep resolves only for a build of it: the
  selector's (`--riscv64`), else the host's own. A `--target=cx` build is for no architecture and no system, so it takes
  the `cx` deps alone.
- **A `[features]` entry's members** are optional-dep names and other features, expanded to the end. A
  member that names its OWN feature is the dependency of that name, so `ranga = ["ranga", "mabda"]`
  beside an optional `[deps.ranga]` turns on ranga and mabda. Any other cycle ends without adding anything. `--features
  ranga` naming an optional dep that has no `[features]` entry turns it on (the implicit feature).
- **A `[groups]` entry's members** are stdlib leaves and other groups, expanded to the end wherever a
  group is named (`[deps] stdlib`, a `[deps.NAME] requires`). A member that names its OWN group is
  the stdlib leaf of that name when the stdlib holds one — a `<name>.cyr`, or a directory family
  such as `unicode` — so `fmt = ["fmt", "string"]` with `stdlib = ["fmt"]` vendors fmt and string. With
  no leaf of that name (`std = ["std", "fmt"]`) it adds nothing, as any other group cycle does.
- **`[lsp] skip`** lists files `cyrius-lsp` never compiles for diagnostics, as paths from the
  project root: a `.cyr` that is not cycc input, such as this repo's `bootstrap/cybs.cyr`, or
  one only another compiler builds, such as this repo's `src/main_aarch64_native.cyr`. `docs/guides/editor-integration.md`
  says how the server picks the unit each other file is checked through.

### The toolchain pin

`[package] cyrius = "X.Y.Z"` picks the toolchain: the CLI re-runs itself from `versions/<v>` before any verb. Without a
pin the compiler is the `cycc` in the folder of the `cyrius` that runs, called by a path or by its bare name (6.8.8; until
then a bare `cyrius` from `versions/<v>/bin` in PATH compiled with `~/.cyrius/bin/cycc`), and `[deps] stdlib` is copied from
`~/.cyrius/lib`, the active version's. cycc also compares the pin in the working directory's
`cyrius.cyml` with its own version on every compile: a drifted pin warns (`warning: cyrius.cyml
pins 0.0.1 but cycc is 6.8.7 — toolchain drift …`; `CYRIUS_NO_WARN_PIN_DRIFT=1` silences it), and
`cyrius build --strict-pin` (`CYRIUS_STRICT_PIN=1`) makes it an error — rc 1, nothing written — so
a CI build fails on drift.

### A manifest that cannot be read

A manifest that exists and cannot be read is refused by name, never read as "no manifest". `cyrius.cyml` — or, when
nothing stands at that name, the legacy `cyrius.toml` — stops every verb with one line and exit 1, `--version`, `help` and
a bare `cyrius` included: the pin cannot be read, so no toolchain is chosen for it.

- **It cannot be opened or read**: `error: cannot read cyrius.cyml: <why>` — permission denied (on the file, or on the
  project directory), a directory by that name, a symlink to nothing or a symlink loop, or a file past 16 MiB. Only a name
  that does not exist at all is "no manifest".
- **It cannot be parsed**: a value that never closes — an array, an inline table or a `"""` / `'''` string with no end — is
  named (`error: cyrius.cyml:7: [x] k opens a value that never closes (...)`). The one exception is the text
  coverage run, `cyrius coverage --programs <glob>` with no `--exec`, which runs on such a manifest and prints the line
  beside its report. Any non-printing byte in the table and key it names is shown as `\xNN`.

A dependency's manifest follows the same rule (the resolve fails with no `cyrius.lock`
written), and so do a `test.cyml` (below) and `cyriusly use`.

`cyriusly use` names the pin that `cyrius` runs, and `cyriusly use <version>` rewrites exactly that key. A project whose
manifest is the legacy `cyrius.toml` is not rewritten: `cyrius update` migrates it first.

### The environment

Every variable the CLI honours is found wherever it sits in the environment. Of
duplicate entries of a name the FIRST wins (as `cycc` and `getenv` read them), an empty value is
unset, and the on/off switches `CYRIUS_RESOLVED`, `CYRIUS_NO_WARN_SHADOW_LIB` and
`CYRIUS_REFRESH_RELEASED` are on only at exactly `1`.

### `--print-config`

`cyrius build --print-config [<source> [<output>]]` resolves the configuration and prints each
value with the rung it came from, then exits 0 — it builds nothing and resolves no deps:

```text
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

## Embedding data files: `[embed]`

`[embed]` puts a file's bytes into the program, so a binary can answer from data baked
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
of its own. The file is read when the build runs, so an edited data file is in the next build.
It is a **function, not a `var`**: a top-level `var X = "…";` is a store that runs when the top-level code does (after
the program, in an x86 `kernel;` build), while a function's literal is a static address from the first
instruction. An error in your entry still reports the entry's own line.

**The rules** — every refusal names `cyrius.cyml [embed] NAME` and the reason:

- `NAME` is an identifier (`[A-Za-z_][A-Za-z0-9_]*`, at most 64 characters) and not a reserved
  word (`match`, `syscall`, `sizeof`, `load8`, …): it becomes `fn NAME()`. `X` and `X_len` cannot
  both be declared, and a name may appear once.
- **A `NAME` or `NAME_len` that is already declared is refused** — a function, a variable, a constant, an enum member or
  a type, in `[build] entry` or `[build] modules`, in a `.cyr` under `src/` or `lib/`, or in any leaf of the
  pinned stdlib snapshot, whether the program includes it or not (`[embed] vec` is,
  because of `vec_len`). Left to "the last definition wins", one would silently replace the other. The names compared
  are the ones the compiler registers: below
  `mod net;`, `fn blob` is `net_blob`, so `blob` is free and `net_blob` is refused; a method is
  `S_m` (`S_Tr_m` too when it is trait `Tr`'s), and a `#derive` declares
  `S_x`, `S_set_x`, `S_to_json` and its other functions. The bare name a `use net.blob;` binds is
  compared too. The one leaf not counted is the project's own fold — the snapshot leaf named for its `[package]
  name`.
- The path is relative to the project and stays inside it: no leading `/`, no `\`, no `:`, no `..`, no control character, no
  8.3 short-name component (`~` and a digit, as in `GIT~1`), no code point HFS+ ignores (U+200C–200F,
  U+202A–202E, U+206A–206F, U+FEFF), no `.git` component (in any case), and the file has a single
  hard link. **No symlink anywhere on the path**: `[embed]` copies a file into a built artifact, and a link
  committed into an untrusted checkout could ship any file on the build machine inside a release
  binary. The file must be a regular file; it is opened once, without following a link, and the bytes the build
  embeds are the bytes that were checked.
- One path string per entry. A `{ dir, glob, prefix }` set, an array or an `[embed.X]` section is
  refused: list each file (an order that depends on a directory listing is a trap).
- **Size.** Every string literal lives in cycc's string pool, 8 MiB (8,388,608 bytes, NUL
  terminators included; 2 MiB until 6.8.9). One file may be at most 8,388,606 bytes and all embeds together at most
  8,388,607 (each plus its NUL); past that the build is refused with every entry's size listed.
  The pool is **shared with the program's own strings** — the stdlib's, the `[package] version`,
  your own — so real embeds should stay well under it. Anything larger (a 40 MB asset) is not an
  embed: read it at run time.

**What it costs.** A program that the CLI builds carries the embeds that it calls, and no other: an embed
nothing calls goes with the rest of the dead code. With `dce = false` or `--no-dce`, and in what `cyrius package` or
`cycc` alone compiles, every program and every test binary of the project carries every embed. The 8 MiB of the string
pool count all of them either way.

**Bundles.** `cyrius distlib` carries only the embeds a bundle names: `[lib] embed = ["NAME"]`
for the base bundle, `[lib.PROFILE] embed` for a profile, nothing by default. A profile may be
embed-only (`[lib.face]` with `embed = ["FACE"]` and no modules is a bundle of the bytes). A
bundle module that calls an embed the bundle does not carry is refused by name — unless it is a profile's, and the base
bundle carries the embed: a consumer lists the base first, so the profile passes, and one line names the carrier.
(Listed in the profile as well, the bytes are in both bundles, and a consumer of both warns `duplicate fn
'D'`.)
`cyrius distlib --check` names a bundle STALE once its data file changes. `--modular` writes each carried embed as
its own `embed_<NAME>` sub-module.

`cyrius-lsp` checks a project file with `cyrius check --with-deps`, which prepends the `[embed]`
modules as every compile does, so its diagnostics know `NAME()`.

## Tests: `[test]`, `scope = "test"`, `test.cyml` (6.7.6)

Test-only configuration has its own section, and it reaches the **test scope** — the compiles of
`cyrius test`, `cyrius bench` and `cyrius fuzz` (and `cyrius audit`'s test / bench sweep) — and
nothing else: `cyrius build`, `run`, `distlib` and `package` never see it.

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
  so `lib/` and `cyrius.lock` are one function of the manifest. Only the test scope prepends them (after the `[deps]`
  prepend), and a published `dist/<pkg>.deps` sidecar never names them. `cyrius init` writes `assert` / `bench` here.
- **`modules`** are prepended after `[build] modules`; one that cannot be read is named and the
  unit fails, not compiled.
- **`defines`**: `-D` beats `CYRIUS_DEFINES`, which beats `[test] defines` — each REPLACES the
  list, as on `cyrius build`. `cyrius fuzz` harnesses get `[build] defines` too, ahead of
  `[test] defines`; `[build] defines` do not reach `test` or `bench`.
- **`timeout`**: `--timeout N` > `CYRIUS_TEST_TIMEOUT` > `[test] timeout` > 300 s; `0` turns the
  deadline off. A unit past it is killed with its whole process tree and named.
- **`[test.embed]`** follows every [`[embed]`](#embedding-data-files-embed) rule. Its NAMEs must differ from
  `[embed]`'s (and from an enclosing level's `[test.embed]`): a clash names the table that has the NAME.
- **`scope = "test"`** on a `[deps.NAME]` is the one scope there is (any other value is refused
  by name). The dep is cloned, vendored and commit-pinned by every resolve, but resolved AFTER every
  production dependency, so a name both sides reach is the production one, and the diamond notice names the version not
  used. Its modules and their own dependencies are prepended to the test scope only. A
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
  is refused by name, and so is `[test] files` (what a bare `cyrius test` runs is the project's). A `[test]` key nothing
  reads is warned by name.
- `cyrius deps` (every resolve) vendors the `stdlib` leaves of the `test.cyml` beside
  `cyrius.cyml`, of every one under `tests/`, `benches/` and `fuzz/`, and of those on the way to
  `[test] files`. A `test.cyml` elsewhere still applies when its unit runs; a leaf it names that
  the resolve did not vendor is named. A directory the resolve cannot list, or a `test.cyml` it cannot read, is
  warned by name, and a unit under an unreadable `test.cyml` fails by name.
- However the unit is spelt, it is one directory and one chain: `tests/net/x.tcyr`,
  `./tests/./net/x.tcyr`, the absolute `<project>/tests/net/x.tcyr` and, on Windows,
  `tests\net\x.tcyr` all read `tests/net/test.cyml` and the levels above it, each once.
- A unit outside the project (an absolute path elsewhere, a `..`; on Windows a drive-relative
  `C:x…` or a rooted `\…` path) gets `cyrius.cyml`'s `[test]` only.

**At run time** each unit gets `CYRIUS_TEST_FILE` (the unit) and `CYRIUS_TEST_DIR` (its
directory) in its environment, both absolute, so a test finds data
beside itself whatever the cwd. Compile-time fixtures are `[test] modules` and `[test.embed]`.

**The exit code is the contract.** `cyrius test` — a file, a directory, several operands, or bare
— exits non-zero on any failing test (an assertion, a signal, a timeout, an assert summary that
reports a failure, an output that could not be captured or echoed whole), any compile failure
(of a test, of a refused `[test]` value, of the dependency resolve), and when it finds no tests
at all; 0 exactly when every test it found passed or was a [SKIP](#how-cyrius-test-grades-a-test). A CI step is one line,
`cyrius test` or `cyrius test tests/net`, under `set -e`: no loop over files, no grep of the
summary. An operand that does not exist — any of them, `cyrius test a.tcyr missing.tcyr` too — is
refused by name BEFORE the dependency resolve (no clone, no `lib/`, no lock written), as for `run`,
`bench`, `fuzz` and `build`. `test`, `run`, `bench` and `fuzz` take `--no-deps`, `--no-lock`,
`--locked` and `--local` as `cyrius build` does; `test`, `bench` and `fuzz` take `--timeout N`.

### How `cyrius test` grades a test

When a `.tcyr` calls `assert_summary(`, the LAST stdout line starting `N passed, M failed`
must exist with N >= 1 and M == 0, on top of exit 0. So a test that dies before its summary with exit 0, or asserts nothing,
FAILS, by name. A test with a `main` returns
`assert_summary()` from it and ends `syscall(60, main());`; one without ends `var r = assert_summary();`. ⚠ A defined `main` and a
top-level `main();` with no exit behind it run the body twice, for a program's end calls `main` itself. The second run's exit code
is the test's, and the last summary counts both runs, so a failed assertion of either run fails the test; a body that holds both
times passes, with twice the count. A test
whose source does not call `assert_summary(` needs no summary: it is graded on its exit code and
on any `N passed, M failed` line it prints. A summary line of another shape (a program's own `parity summary`) is not
read. The test's stdout is captured and echoed back, and a run whose output could not be captured or echoed whole FAILS.

**A row that cannot run on this host is `assert_skip("why")`** (6.7.21).
It prints `  not run: why` and is tallied apart: the summary
reads `N passed, M failed, K skipped (T total)` when K > 0, and N counts REAL passes only. A test whose summary reads
`0 passed, 0 failed, K skipped` and exits 0 is a **SKIP**: `cyrius test` prints
`  SKIP: t.tcyr (no real assertion on this host)`, exits 0 for it and
counts it apart, never as a pass and never as a failure. One real row beside the skips is a pass.

⚠ Never write `assert_eq(1, 1, "not on this platform")` — that reads as one real
pass on a host that ran nothing — nor a "reached here" marker (`assert(1, ..)`): assert the value the line was
guarding, or drop it where real rows already cover the path. A crash before the summary is
a failure already. (`tests/gates/toolchain/tcyr_no_tautological_asserts.sh` keeps this repository's own corpus free of
both.)

## Build Tool & Dependencies

```sh
# cyrius.cyml declares deps — build auto-resolves them
cyrius build src/main.cyr build/myapp   # resolves deps + compiles
cyrius build -v src/main.cyr build/myapp # verbose (shows compiler, binary size)
cyrius build --release src/main.cyr build/myapp   # an optimized build (6.8.8): see An optimized build
cyrius deps                              # manually resolve deps
cyrius deps -v                           # ...and list where each dependency came from
cyrius deps --dry-run                    # each dependency and where it WOULD come from; writes nothing
cyrius deps --locked                     # CI: resolve the tags, compare with lib/ + cyrius.lock, write nothing
CYRIUS_LOCAL=1 cyrius build              # build each [deps.X] `path` override (sibling checkouts); lib/ + lock untouched
cyrius update                            # lib sync from the pin, re-fetch untagged deps, list newer tags, re-resolve (never edits cyrius.cyml)
cyrius update --full                     # ...with the whole pinned snapshot in lib/ (as lib sync --full)

cyrius test tests/test.tcyr             # resolve deps + compile + run
cyrius test                              # [test] files first, then every .tcyr under tests/, each once
cyrius test --timeout 60 --no-deps       # a deadline per test; no [deps] / test-scope prepend
cyrius test a.tcyr b.tcyr -D FEATURE     # 1..N files; -D/-DNAME reaches test/run/bench/fuzz/check too
cyrius test tests/tcyr/crossos           # a directory: every .tcyr under it, recursive
cyrius run src/main.cyr host 443         # compile + run; everything AFTER the source is the program's argv
cyrius run --riscv64 src/main.cyr        # for riscv64 or --aarch64, under /usr/bin/qemu-<arch> (or qemu-<arch>-static); test, bench, fuzz, smoke, doctest too
cyrius run --target=cx src/main.cyr host 443   # compiled to cx bytecode and run in cxvm; test, bench, fuzz, smoke, doctest, check too
cyrius run prog.cyx host 443             # run cx bytecode in cxvm: its arguments and stdin are the program's
cyrius lint|fmt|doc a.cyr b.cyr          # 1..N files, every one processed
cyrius bench [path|dir]                  # discover + run *.bcyr (recursive)
cyrius fuzz [path|dir]                   # discover + run *.fcyr harnesses (recursive)
cyrius fuzz --poison [path|dir]          # poisoning allocators + redzones; an overwrite exits 86
cyrius fuzz --poison=ab [path|dir]       # also run each harness at fill 0xA5 and 0x5A; outputs must match
cyrius smoke                             # tests/smcyr/*.smcyr fail-fast

cyrius distlib [profile]                 # bundle src/ modules into dist/{name}.cyr
cyrius distlib --all                     # regenerate the base bundle AND every [lib.X] profile
cyrius distlib --check                   # verify bundles are current — compares BYTES, writes nothing
cyrius coverage [--full] [--min <pct>]   # reference coverage of src/ (--min 0..100 gates CI; -v or a failed --min names the misses)
cyrius coverage --programs 'programs/*_test.cyr' --per-entry   # RUN programs join the corpus; which entry references which fn
cyrius coverage --exec='programs/*_test.cyr' [--min <pct>]     # EXECUTION coverage: every .tcyr + these programs built instrumented and run
cyrius capacity [--check] [src]          # report compiler capacity / CI gate
cyrius self                              # self-host check: compile THIS HOST's compiler fork twice, cmp
cyrius soak [N]                          # the project's tests N times (in a cyrius checkout after a self-host), then the .scyr harnesses
cyrius pulsar                            # x86-64 LINUX ONLY: rebuild cycc + cross bins + tools, then install
cyrius lsp                               # build + install cyrius-lsp into ~/.cyrius/bin/
```

**The argument rule, for every verb.** Flags may appear in any position
(`cyrius lint f.cyr --strict` == `cyrius lint --strict f.cyr`); a `-`-prefixed token the verb
does not declare is an **error that names it**; operand counts are enforced — an extra
operand is processed or rejected, never silently dropped; and a global `-q`/`-v` never shifts
the operands. `cyrius <verb> --help` (or `-h`) prints exactly the flags the parser accepts, on
every verb. A value flag given twice
is an error that names it, except the two that accumulate: `-D NAME` and `--features`, where `--features a --features b` ==
`--features a,b`. `run` is the
one stop-at-first-positional verb: a flag written after the source belongs to the program
(`cyrius run -- prog.cyr a` is the same as `cyrius run prog.cyr a`). The delegated tools (cyrlint, cyrfmt, cyrdoc,
cyaudit, cyrsign, cyrsign-efi, cyrld, ark, cyriusly, cyrius-init) follow the same rule. A helper that is not installed is
named with the path it was looked for at, rc 127.

### Notes on single verbs

**`cyrius check <file>` compiles each file by itself and keeps no output.** With `--with-deps` the `[deps]` modules stand in front, and
a file with no `include` of its own is checked through the project's entry when that entry (`[build] entry`, then `src/main.cyr`)
includes it, so that the names of its other modules are known: *check via src/main.cyr (src/x.cyr is a module)*. A file that no entry
includes is compiled by itself, and it says so (6.8.8; until then each was `ok` whatever stood in it). One that is included only in
an arm that is off for this target, `#ifdef CYRIUS_TARGET_WIN` on Linux, is parsed by itself, as `cyrius lint` parses it: a syntax
error is an error, a name that it takes from elsewhere is none, and its last line is `parsed: src/win.cyr`, not `ok:` (6.8.9; 6.8.8
said *was not checked*, exit 1). `cyrius check --win --with-deps src/win.cyr` checks it whole. An arm that hangs on a name of the
program's own, `#ifdef MINE`, or on an `#if` value is not judged: the file goes through the entry and is parsed by itself too. A
file of `[build] modules` stands in front of the entry and goes through it. `--no-redirect` always takes the file itself.

**In a cyrius checkout `self` and `soak` compile the fork that belongs to the host they run on**, not
`src/main.cyr`: that file is the x86-64 **Linux** fork. The forks are `main.cyr` / `main_aarch64_native.cyr` /
`main_riscv64.cyr` / `main_aarch64_macho.cyr` / `main_x86_macho.cyr` / `main_win.cyr`, and a missing one is
refused by name rather than substituted. `soak` RUNS what it builds, there and in any project, so a selector of another
target (`cyrius soak --aarch64` on x86_64, `--target=cx` on every host) is refused.

**`capacity`** compiles the source it is given, or with no argument the host's compiler fork, or else `src/main.cyr` /
`src/lib.cyr`, and prints the compiler's own meter: each table's use against the cap that refuses it, and code size against
this target's code region. `--check` fails when one is at 85 % of its cap or over it. The meter, and the warning
a compile gives there too (`warning: string_data at 86% (7214202/8388608): a program that has more than that is refused`),
count what the program filled, dead code included. What a program may have of each thing:

| In the meter | At most | What it is |
|---|--:|---|
| `source` | 67,108,864 | bytes of source (64 MiB; 24 before 6.8.9): the program with every file taken in, and its entry file as it is read |
| `tokens` | 33,554,432 | names, numbers, signs and words of the language |
| `names`, `identifiers` | 262,144 and 8,388,608 | different names, and the bytes of all of them |
| `fn_table` | 131,072 | functions and methods, a generic's instances among them |
| `var_table` | 1,048,576 | globals, consts and enum members |
| `string_data` | 8,388,608 | bytes of string literals, each with the zero behind it; equal ones count once. The last byte stays free: 8,388,607 fit |
| `enums`, `structs` | 4,095 and 2,047 | enums; structs and unions, with each instance of a generic, tuple type, `dyn` type and `: stack` enum |
| `struct_fields` | 32,768 | fields of all structs together; one struct has at most 256 |
| `consts` | 65,536 | consts at top level |
| `traits`, `trait_methods` | 1,024 and 8,192 | |
| `impls`, `impl_methods` | 4,096 and 32,768 | |
| `bounded_calls` | 4,096 | calls of a bound's method in generic functions |
| `double_pointers` | 16,383 | different types behind a pointer to a pointer |
| `fixup_table` | 67,108,864 | calls and addresses in the machine code (cx: 1,048,576) |
| `code_size` | 67,108,864 | bytes of machine code (cx: 4,194,304) |

A line that holds nothing but a comment is left out of the program as its file is taken in, and so does not count as
source: 64 MiB hold more than 100 MiB of files that are commented as the standard library is. (Of the entry file the 64 MiB
are counted as it is read, comments and all.) Floating-point literals and the files that a program takes in have no limit of
their own. A program over one of these is refused, and the message names the limit. For the source it names the program's
size too:
*the program is 68697288 bytes of source with its includes, and the limit is 67108864*. A text that goes on past 512 MiB is
not read to its end: the program is *more than 536870912 bytes* then.

**`pulsar` is an x86-64-Linux-HOST verb.** It rebuilds the
*tracked* x86-64 Linux `build/cycc` from `src/main.cyr` and then the x86-hosted cross
compilers from it, so every stage execs an x86-64 Linux ELF. On another host it refuses by name, says which fork this
host's compiler is built from, and names the command that builds it with the installed compiler:
`"/home/you/.cyrius/bin/cycc" < src/main_riscv64.cyr > cycc.new` (the line for Apple Silicon signs
the file too, for an unsigned program is killed there). `self` and `soak` refuse the same way in a cyrius checkout whose
`build/cycc` is the tracked x86-64 one. With that file, executable, in the place of
`build/cycc` (on Windows beside it, as `build/cycc.exe`), both check this machine's compiler.

**The CLI's self-builds ignore the compile-mode switches.** `pulsar`, `self`, each `soak` iteration and the on-demand
`build/cycc_cx` / `build/cxvm` builds run without `CYRIUS_POISON`, `CYRIUS_BOUNDS`, `CYRIUS_COVERAGE`,
`CYRIUS_COVERAGE_FILE`, `CYRIUS_DCE`, `CYRIUS_PIE` and `CYRIUS_RELEASE`, so an exported one never ends up in a toolchain
binary. Your own compiles still see them. The `cyrius` CLI itself is built with `CYRIUS_DCE=1` on every system; the
other tools are not. `cycc` is an [optimized build](#an-optimized-build) of itself: `src/main.cyr` has a line
`#release`.

**`fmt`: a continuation line is canonical at 2, accepted at 4.**
Inside an open `(`, a wrapped line's indent is 2 spaces per open paren level beyond the
statement's. `cyrius fmt <file>` (and `cyrfmt <file>`, `--write`) always writes the canonical
2, so it rewrites an accepted 4 as 2; `cyrius fmt --check` passes 2 or 4 and rejects anything
deeper, naming the first differing line. A line continuing
[string literals joined by `+`](#string-literals-joined-by--6719) at paren depth 0 is canonical
one step (+4) past its statement.

**`sign-efi`** runs the `cyrsign-efi` installed beside the CLI.

**Every declaration of a file counts, wherever it stands.** `fn z(a) { .. } fn two(a) { .. }`
is two fns to `coverage`, `cyrius header`, `cyrius api-surface`, `cyrius doc`, `cyrius_type_audit` and the
LSP, as it is to the compiler; so are one whose
`pub` or `fn` is on a line of its own, and one in a top-level block. An `impl` method or a trait's fn is no fn
of the file to the first three and the LSP. They read every arm of an `#ifdef` .. `#else` .. `#endif`, whichever
the target compiles. A fn below `mod net;` is `net_<fn>` to all of them, the name the compiler registers: `coverage` counts
`fn dial` there when a test writes `net_dial(..)`, or `dial` after `use net.dial;`, and `cyrius header` declares `net_dial`.
The LSP finds the definition of `net_dial`, and of `dial` after the `use`.

### Coverage

**Reference coverage** is the default: a public fn of `src/` counts as covered when a corpus file NAMES it in code
(whole identifiers, comments and strings blanked). It is a text measure, a floor. The corpus is `tests/**/*.tcyr`, and the
programs that `[coverage] programs = ["programs/*_test.cyr"]` or
`--programs <glob>` (repeatable; it replaces the manifest list) adds, for a project that tests with
self-checking programs. `*` / `?` stay inside one path segment (`programs/*_test.cyr` does not reach
`programs/sub/`); a glob that matches nothing is a named
failure; a corpus program is never counted as measured surface. `--per-entry`
lists, for every corpus entry, the public fns it references. The entry point `main` is not counted: a test cannot name it.

**`coverage --exec` measures what RUNS.** `cyrius coverage --exec[=<glob>]`
(repeatable), or `[coverage] exec = ["programs/*_test.cyr"]` in cyrius.cyml (which alone turns
the mode on; `--exec=<glob>` replaces its list), builds every `tests/**/*.tcyr` — exactly as
`cyrius test` builds and grades it — and every program the globs name (as `cyrius run` builds
it) with the [execution-coverage mode](#the-execution-coverage-mode-6710) on, runs each one, and counts a public fn as
executed once a run entered it. The report
keeps every reference figure and adds `E/T executed` per file and
`Functions executed: E/T (p%)`; `--min` gates the executed percentage, and `-v` (or a failed
`--min`) lists the unexecuted fns (`#naked` ones say they are not instrumented).

- A fn counts for the DECLARATION that ran, its file and line, however the include spells the path. A symlinked source
  counts too, but on Windows under the path the include opened. A fn
  entered in the project's own `dist/` bundle counts for the module that declares it (a bundle older than its list counts
  for nothing, and a warning names it).
- A platform's file, or the `#ifdef` arm, that this host did not compile stays unexecuted: when another declaration of
  its name ran, `-v` marks it `(a twin: another declaration of this name ran)` and the report adds
  `Platform twins not run on this host (x86_64 Linux): N`.
- The entry file's own fns (`<source>`) never count.
- A run that fails — a nonzero exit, a signal, a timeout, or an exit 0 that left no coverage record (an `asm` exit,
  a runtime-variable exit number, an exec) — is named (`FAIL: <path> (exit N)`); every entry
  still runs, the report is still printed, and the run exits 1.

### Bundles: `cyrius distlib`

`cyrius distlib` writes the `[lib] modules` as one file, `dist/<pkg>.cyr`, and each `[lib.P]` profile as
`dist/<pkg>-<P>.cyr`. `--check` compares **bytes**, not version strings, and `--all` and `--check` cover the base and every
profile.

**The `.deps` sidecar.** Each bundle also emits `dist/<lib>.deps`, the stdlib leaves the fold needs in
scope. A compile decides it: the sidecar starts from the `lib/` includes the bundled modules keep, and the verify adds
exactly the leaves the bundle needs to compile on every target — x86-64 Linux, Windows, macOS
and agnos, aarch64 Linux and macOS, riscv64 Linux. The producer's `[deps] stdlib` and its test leaves do not reach it. The
bundle carries the same leaves, in the same order, as a **requires block** of includes, so `include "dist/<pkg>.cyr"` alone
compiles. `-v` prints each leaf a round adds and why.

- **Which leaf defines an undefined name**: a declarer already in the unit is skipped; a fold bundle counts only when
  nothing else declares the name; then the one dispatcher
  whose peer declares it (`syscalls` for `O_RDWR`, never a per-arch peer); else the one other
  declarer. Two or more candidates is a refusal that names them all: `include`
  the right leaf from a bundled module. A construct whose calls the compiler makes itself (`f64_sin`, a slice subscript, a
  capturing closure, `await`) brings its leaf too.
- **A leaf a NAMED DEP brings is that dep's**, not the bundle's: one its sidecar lists, one that such a leaf includes, and
  the fold that stands in for the dep's thin profile. The bundle's OWN call into such a leaf is recorded.
- **The package's own fold is no leaf of its bundles** (6.8.9). A package that is a folded stdlib has its last release in the
  snapshot, as `lib/<pkg>.cyr` and `lib/<pkg>-<P>.cyr`. A profile that leaves one of the package's names open is told that name;
  it took that fold for the name's leaf before, and ended in *duplicate fn* and *no symbol is missing*. List the module that
  defines the name in the profile's `modules`, or let a consumer include `dist/<pkg>.cyr` first.
- **A name that no leaf, named dep or bundled module defines** is a warning with the targets it fails on (a deliberate
  consumer hook shows up there). agnos and riscv64 are checked, not required:
  a bundle that does not compile there for another reason is one warning; on any other target it is a refusal. So is a
  verify that does not converge in 6 rounds.
- **Only an x86-64 Linux CLI has a compiler for every target**, so on any other host `distlib` refuses by name instead of
  publishing a host-shaped sidecar.
- **Both checks read the stdlib the manifest pins**, but for the files the project's own `./lib` holds.

**A profile on its base bundle (6.8.0).** A consumer lists `dist/<pkg>.cyr` before
`dist/<pkg>-<P>.cyr` (`[deps.X] modules`), so a `[lib.P]` module may use the base's types, constants
and fns. A profile that does not compile alone is checked again behind the base bundle, the way a consumer compiles it.
If that compiles it passes, its sidecar and requires block naming
only the leaves it adds beyond `dist/<pkg>.deps`, and one line says so:
`dist/<pkg>-<P>.cyr does not compile alone: checked behind the base bundle dist/<pkg>.cyr (written by
this run), as a consumer lists them — its sidecar names only the leaves it adds`. `--all` uses the
base bundle it wrote first, `--check` the committed one, and `cyrius distlib <P>` the
one on disk, or builds it first. A name only the base
uses is said when the base is checked. If it compiles neither way, it fails as it did alone (`the generated bundle does not
compile`). With `[build] modules` declared no profile is checked behind the base.

**A consumer whose build fails on a leaf it never declared** gets the remedy under the error — `hint: '<name>' is defined
by stdlib leaf '<leaf>' — add it to [deps] stdlib in cyrius.cyml`. For a test, bench or fuzz unit it names `[test]
stdlib` too, and for a compile that prepends no stdlib it says `include it in the file`. See
[ecosystem-migration.md](../development/ecosystem-migration.md) § 6.6.18.

### Declaring a dependency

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
A `path` is relative to the manifest's directory; an absolute one is taken as given (`/…`, and on
Windows `C:/…`, `C:\\…` or a rooted `\…`).
Includes are auto-prepended by the build tool — source files only need project includes.

**A `[deps.X]` with no `modules`** (and no `modular`) means `modules = ["dist/X.cyr"]` when the tag (or `path`) ships that
file, as every `cyrius distlib` bundle does. When it does not,
`cyrius deps` warns by name (`[deps.X] declares no modules and … ships no
dist/X.cyr — nothing vendored; a transitive [deps.X] will resolve instead`), and the exit status stays 0. Write
`modules = []` for a dep that is **declared but not linked** (a binary, say): it is cloned
and pinned, nothing is vendored, and nothing is printed. A
`[deps.NAME]` whose NAME contains `/` or `..` is refused — it would make the clone directory a
path outside the dep cache.

**A fold wins over a thin profile of the same package.** `[deps.sigil] modules = ["dist/sigil-mldsa.cyr"]`
pins a part of a package the stdlib ships whole. When a resolve also brings the leaf `sigil` in, from
`[deps] stdlib`, a dependency's `.deps` file, a `requires`, or another leaf's own `include`, the fold
`lib/sigil.cyr` is the package, in every compile and whatever the order of the tables: the profile (a `dist/<name>-*.cyr`, a
`src/` file, a `modular`
sub-module) is not vendored, and `note: [deps.sigil] dist/sigil-mldsa.cyr not vendored — 'sigil' is a
stdlib leaf here, and its fold lib/sigil.cyr is the package` says so.

- **In the test scope**: a leaf of `[test] stdlib`, of a `test.cyml`, or one a `scope = "test"` dependency brings is in some
  tests and not in `cyrius build`. Those tests get the fold in the profile's place, every other compile keeps the profile,
  `lib/` and `cyrius.lock` hold both, and `note: [deps.sigil] dist/sigil-mldsa.cyr is left out of the tests that compile
  with the stdlib's lib/sigil.cyr …` says so. The tests then run on another copy of the package than the build:
  name the leaf in `[deps] stdlib` to have the fold in both.
- **A table that pins the whole bundle** (`dist/sigil.cyr`, vendored as `lib/sigil.cyr`) beside the leaf of that
  name gets the stdlib's file: one name, one file. `cyrius deps` says so: `refusing to overwrite stdlib leaf 'sigil'`, or,
  when a later table brings the leaf, `note: [deps.sigil] dist/sigil.cyr replaced — …` (nothing when the bytes are the
  same).

A key nothing reads in your own `[deps]` / `[deps.NAME]` is warned by name, as `[build]`'s unknown keys are.

### Git first; local development is a switch (6.7.6)

The committed manifest means the TAGS. A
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
- **Local mode**, per selected override whose `path` is a directory: the working tree is used, no
  clone, and one line names it:
  `local: sigil <- ../sigil @1a2b3c4, 118 commits past 3.9.9, dirty — CI builds 3.9.9`.
  A selected `path` that is not a directory is named and the tag builds instead, and a selected name no manifest declares a
  `path` for is warned.
- **Local mode writes no tracked file.** The whole resolution goes to `build/local-deps/lib/` and
  `cyrius.lock` is not written, so switching modes churns nothing (keep `build/` in `.gitignore` — local mode warns when it
  is not). A source's own `include "lib/sigil.cyr"` reads the override too: `cyrius` sets `CYRIUS_LIB_OVERLAY` for its
  compiles (never set it by hand).
- **A path-only dep** (no `git`) has no tag to prefer: it resolves from its path in every mode. `--locked` refuses it by
  name — a release cannot resolve a path.
- **A dependency's own manifest.** A dependency resolved from its tag has its own `path` entries
  IGNORED (its developers' override, never its published meaning), and a path-only, local-`git`
  (`git = "../x"`) or absolute entry is REFUSED by name: a published dependency must name git + tag. A dependency that is
  itself a local checkout has its overrides followed for the SELECTED names (`local: leaf <- ../leaf (via mid) …`), so a
  sibling stack builds from working trees.
- `--locked`, `cyrius publish`, `package`, `distlib` and `update` resolve what a release ships: the
  switch is off there, `--local` is refused by name, and a set `CYRIUS_LOCAL` gets one `note:` line.

**Where each dependency came from.** `cyrius deps -v` (and any resolving verb with `-v`) ends with
one line per dependency, and `cyrius deps --dry-run` prints the same without resolving — no clone,
no `lib/`, no lock; a transitive dep is listed as far as a local checkout or the cache shows it,
and the dry run fails where the real run fails:

```text
dependency sources:
  sigil  tag 3.9.9 @1a2b3c4 (cache)
  libro  local ../libro @9f8e7d6, 3 commits past 2.1.0
  leaf   tag 1.0 @5e6f7a8 (fetched) via mid
```

A **diamond** — a dependency already resolved, wanted again at another tag — resolves
closest-first, and says so: `note: leaf 2.0 (wanted by p2) not used; 1.0 (p1) resolved first`.

### `cyrius.lock` is a contract, not a cache

Commit it. The resolver writes one `commit	…` line per git dep (a repointed tag is refused against it), one
`<sha256>  lib/<file>` line per vendored file (sorted), and a `cyrius	<pin>` trailer naming
the stdlib pin.

- **`cyrius deps --verify`** checks every locked hash **and** that every `.cyr` under `lib/` has a line. It fails by name: a
  hash mismatch, a file `not in cyrius.lock`, one `missing from lib/`.
- **A resolve re-hashes only the files it vendored.** Every other `lib/` file — the module of an optional dependency this
  build left off, a leaf dropped from `[deps] stdlib` — keeps its row, so a hand edit to it stays an edit that
  `--verify` and `--locked` name. The resolve deletes nothing, but names each such file: `` `rm <file> && cyrius deps
  --lock` drops one from lib/ and cyrius.lock ``.
- **`cyrius deps --relock`** accepts what is there: it re-hashes every file, and takes a stdlib snapshot that moved.
  **`cyrius deps --lock`** re-hashes `lib/` without resolving, and keeps the commit pins.
- **A `commit` line is never dropped by a resolve**, so a repointed old tag stays refused. After a `[deps.NAME] tag` moves,
  the lock keeps the old tag's line beside the new one, and each resolve names it: `note: cyrius.lock keeps
  darshana@1.2.1's pin (the manifest declares darshana at 1.3.0), fail-closed; delete cyrius.lock to
  re-pin`.
- **A vendored file that cannot be written** (a full disk) is named, keeps its old
  copy, and fails the verb with `cyrius.lock` unchanged.

On every resolve — the implicit one of `cyrius build` too — a stdlib leaf whose bytes in
`~/.cyrius/versions/<pin>/lib` disagree with the locked
hash **under an unchanged `[package].cyrius`** is refused by name, and
neither `lib/` nor the lock is written:

```text
error: lib/math.cyr: cyrius.lock and the pinned stdlib snapshot DISAGREE under an unchanged pin 6.6.4
  cyrius.lock records  a765…
  snapshot hashes      e3e1…
  source: /home/you/.cyrius/versions/6.6.4/lib/math.cyr
  refusing to vendor or re-lock this leaf. Either change the pin (…), or run `cyrius deps --relock` to accept the new content explicitly.
```

**A pin bump re-locks silently** when `lib/` holds only the declared closure. In a project that vendors the whole snapshot
it does not: the lock records ONE pin for every row, so while `lib/` holds stdlib files the resolve does not vendor and the
new pin's snapshot ships with other bytes, every resolving verb exits 1, writes nothing, and gives the two ways on:

```text
error: cyrius.lock not re-locked: [package].cyrius moved from 6.6.6 to 6.6.7, and lib/ holds 1 file this resolve did not vendor that the 6.6.7 snapshot ships with other bytes:
  lib/chrono.cyr
  cyrius.lock records ONE pin for every row; re-locking would stamp 6.6.7 over these rows. Either:
    cyrius lib sync --full     moves them to 6.6.7 and re-locks (a project that vendors the whole snapshot)
    rm <file> && cyrius deps   drops them from lib/ and the lock
```

So after a pin bump a full-vendored project runs `cyrius lib sync --full` first, and one whose `lib/` holds the declared closure
runs `cyrius deps` and nothing else. A scoped `cyrius lib sync` writes the modules that `[deps] stdlib` lists and not what they
include, so it refuses at a bump that changes one of those, and `cyrius update` with it. `cyrius deps
--locked` names the same files and ways, and the bare `cyrius deps --lock` refuses at such a bump too, each with a message of its own.

### `--locked`: the CI check (6.7.6)

`cyrius deps --locked` — and `cyrius build --locked`, every
resolving verb, or `CYRIUS_LOCKED=1` — resolves the TAGS into a private scratch, verifies every
commit pin against its clone, compares the would-be `lib/` and `cyrius.lock` with the committed
ones, **writes nothing**, and fails naming each difference:

```text
  differs: lib/sigil.cyr: lib/ holds other bytes than the tags resolve (stale)
  differs: cyrius.lock has no commit pin for sigil tag 3.9.9 (the tag resolves to 1a2b3c4…)
error: --locked: 2 difference(s) between what the tags resolve and the committed lib/ + cyrius.lock (named above); nothing was written — run `cyrius deps` and commit the result
```

It also names a lock hash the tag disagrees with, a `lib/` file the lock does not cover, a lock
line for a file that exists nowhere, a file the tags resolve that `lib/` lacks, a lock that
records another stdlib pin, and an edit to a file the tags do not produce; the remedy at the end fits what was found. With
no `cyrius.lock` at all it refuses. A clean tree says
`--locked: lib/ and cyrius.lock are exactly what the tags resolve`.

It does not combine with `--local`, `--relock`, `--verify` or `--lock`, and under `CYRIUS_LOCKED=1` a verb whose job is a
write — `cyrius update`, `deps --lock`, `deps --relock`, `lib sync` — is refused by name; `deps --verify` and `lib sync
--dry-run` still run.

**A project that does not commit `lib/`** (it is in `.gitignore`, so a fresh CI checkout has none):
`--locked` checks the resolve against `cyrius.lock` alone and says so —
`note: --locked: no vendored lib/ here — the resolve is checked against cyrius.lock alone`. A compiling
verb (`cyrius build --locked`, `test --locked`, …) then compiles that proven resolution from
`build/locked-deps/lib/`.

**A CRLF checkout of `lib/`.** The lock records the exact bytes `cyrius deps` wrote (LF),
and git's `core.autocrlf` (Git for Windows' default) rewrites a committed `lib/` to CRLF on
checkout. Such a checkout fails `deps --verify` and `--locked`, and each file is named for what it is:

```text
  FAIL: lib/alpha.cyr (hash mismatch — CRLF checkout: add `lib/** -text` to .gitattributes)
```

Commit that line and check `lib/` out again, before any `cyrius deps --lock` or `--relock`, which would lock the converted
bytes. `cyrius init` writes that `.gitattributes`, and `cyrius port` creates it or appends the line.

### An include of a module `[deps] stdlib` does not list

`include "lib/X.cyr"` resolves from the current directory first; when the project's `lib/` has no such file, the compiler
reads the toolchain's own copy ([Where an include is looked for](#where-an-include-is-looked-for)). That file is in neither
`lib/` nor `cyrius.lock` — `deps --locked` and `--verify` pass over it, and a
toolchain change changes it unseen — so in a project a compiling verb names it:

```text
hint: include "lib/sakshi.cyr" compiled the toolchain's copy — lib/ and cyrius.lock do not cover it; add "sakshi" to [deps] stdlib in cyrius.cyml
```

Once per file per run, and not for a file such a file includes (listing it vendors its includes too), nor under `-q`.
Underneath is a compiler switch, `CYRIUS_NOTE_STORE_INCLUDES=1`:
with it cycc writes `note: "lib/X.cyr" read from the toolchain store (<file>), included by
"<includer>"` for each such file.

### `cyrius update`

`update` first refreshes `lib/` exactly as `cyrius lib sync` does: the declared `[deps] stdlib` set and the test scope's
leaves (the whole snapshot when the manifest declares no `[deps] stdlib`, or with `--full`), from
the snapshot of the manifest's `[package].cyrius` pin, with lib sync's lock guard and re-lock. It writes that version into
an existing `.cyrius-toolchain`. Then it
re-fetches each UNTAGGED dependency (it floats by design), re-resolves the manifest (`lib/` + `cyrius.lock`), and lists each
root dependency's newer version tags, newest first: `sigil: 3.9.9 pinned; newer tags: 3.10.0, 3.9.10 (cyrius.cyml is not
edited)`. It never edits `cyrius.cyml`: moving a tag is a decision made in the file.

### The git-dep cache is verified

A git dep is cloned once into
`$CYRIUS_HOME/deps/<name>/<tag>` (an untagged dep into `<name>/.untagged`) and reused by every project on the machine, so on
every resolve the resolver checks that the checkout is still consistent with the tag it claims:
`.git` is a real directory, `HEAD == refs/tags/<tag>^{commit}`, `remote.origin.url` is the url
your manifest declares (a trailing `/` and `.git` aside), `git fsck` passes, and the working tree hashes back to HEAD's
tree with no extra files, as git compares it and as raw bytes. Nothing inside the shared cache is written, and its own
index, config and attributes get no vote. A metadata-only change (`touch`, `cp -a`) is fine; an edit, a local commit, an
untracked file, a missing `.git` or a checkout of another repository is refused, with an **offline** recovery:

```text
error: cached checkout for dep 'foo' tag '1.0.0' does not match its source — refusing tampered
cache: a tracked file's content, mode or type differs from the tag.
  cache: /home/you/.cyrius/deps/foo/1.0.0
  offline restore: rm -f …/.git/index && git --no-replace-objects -C … reset -q --hard
  refs/tags/1.0.0 && git -C … clean -qffdx
  or: rm -rf …   (re-clones from the remote on the next resolve).
```

- **No local repair** for an unreadable `.git`, a damaged object store (git's own first line is quoted) and a cache of the
  wrong repository: remove the cache and re-resolve. A config setting or an attributes file inside `.git` that decides what
  git compares is named, to be removed. A tag commit that only trips an fsck *policy* check (an author line with no email)
  still resolves.
- ⚠ **This is not a proof that the objects came from the remote**: someone who can write the cache can also make it
  self-consistent. The `cyrius.lock` commit pin is what holds that line, and it is trust-on-first-use. Keep `cyrius.lock`
  committed.
- **Do not stage a cache directory by hand.** For local development declare `path = "../sibling"` beside `git` / `tag` and
  switch local mode on.
- **Two resolves at once share the cache safely (6.8.0).** A clone is built in a private directory
  beside its entry (`<name>/.<tag>.tmp-<n>`) and renamed into place only when whole. On a filesystem without `flock` a killed
  resolve's leftover is never removed: remove it by hand.
- **Native Windows verifies nothing**: no git command can run there, so a git dep needs a pre-populated cache, which
  resolves with a one-line warning that it was NOT verified.

**A temp dir the check cannot write is not a verdict.** When it is full, at quota or out of inodes, the
dep is refused, but the message says that the cache was NOT judged and names the temp dir:

```text
error: cached checkout for dep 'foo' tag '1.0.0' could NOT be verified — refusing to vendor it
unchecked: the check could not write its temp files, so the cache was NOT judged.
  temp dir: /tmp/cyrius-4242 (errno 122 — full, at quota, or out of inodes)
  cache: /home/you/.cyrius/deps/foo/1.0.0  (not judged; do NOT delete it)
  fix: free space under that temp dir, or set TMPDIR to an absolute path elsewhere, and re-run.
```

The CLI's temp base is an **absolute** `$TMPDIR` when one is set, else `/tmp` (`%TEMP%` on Windows); a
relative `TMPDIR` is ignored, and one that does not exist or cannot be written is an error that names it.

### A CLI stopped mid-run leaves nothing behind

SIGTERM, SIGINT (Ctrl-C) or SIGHUP while a compile, a resolve or a distlib verify runs stops the children the CLI started,
removes its scratch — in the temp dir, the half-written output beside `<out>`, a mirror under `dist/.dlverify-<pid>/`, a
partial clone — and then dies by that same signal: a shell's `$?` reads 128+N (143, 130, 129), so a Ctrl-C'd
`cyrius` stops a shell loop. A `git` that ignores the signal is killed after 2 s. A signal that was IGNORED when the CLI
started (`nohup`, a background job of a non-interactive shell) stays ignored. SIGKILL cannot be caught, and on Windows,
which has no POSIX signals, nothing is.

## Fuzzing with `--poison`

`cyrius fuzz --poison` builds every harness with `#define CYRIUS_POISON`, which turns the stdlib
allocators into poisoning ones:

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
  there) lets a freed block be the next one at once and unmaps a large one. If the
  address space is used up (a long run on riscv64, or a limit on it), closed addresses are given back,
  and one line on stderr says it, so no `alloc()` or `fl_alloc` that a plain build is given is refused
  for want of them. A mapping that another module makes itself, a thread's
  stack or one of `lib/mmap.cyr`, can be refused. Where no arena is left for a small `fl_alloc`, the
  blocks that wait may be issued again, and a line says that.
- **When a write is seen.** Every poisoned allocation checks the previous block's redzones; a full
  `poison_sweep()` runs each time the poisoned-allocation count reaches a power of two (from
  1,024 on); `assert_summary()` sweeps before it reports, and `alloc_reset()` looks at every block made
  since the last one. You can call `poison_sweep()` yourself —
  it returns how many blocks are bad, plus one for each list that does not end (below).
  A write to a freed `fl_alloc` block is reported, `[after-free]`, by a sweep
  while the block waits, and after that when it is handed out again — `[header]`
  when it changed the word the free left its record in, the eight bytes below a plain block's
  pointer. No sweep visits a class list, so a write to a block that has waited and is never handed
  out again is not seen.
- **What happens.** The first overwrite prints one line on stderr —
  `poison: redzone overwrite — <alloc|arena|fl|seam> block <addr> (<req> bytes): <n> byte(s)
  changed [leading|trailing|after-free|header]` — and the harness exits **86**, a code reserved for
  poison. A harness that wants to keep going (to assert on `poison_violations()`, say) calls
  `poison_trap_set(0)`; one may also assert on the stderr line. Without the compile flag,
  `fl_poison_enable()` at run time poisons `fl_alloc` blocks and only counts.
- **A block freed twice** is refused at the second `fl_free` with
  `poison: double free — fl block <addr> (0 bytes)` (the first free filled its record of the request). One freed twice
  before `fl_poison_enable()` sits on its class list twice: `fl_alloc` refuses it the second time, while it is still live,
  with the same line, and takes the next block.
- **A list that does not end.** A walk of a live list stops at the list's count. A list that does not end — without the
  compile flag a poisoned block that `alloc_reset()` re-issued with no `poison_forget_all()`, or an `inner` allocator reset
  directly under `poison_allocator_over` — is one line, `poison: <sweep|reset> stopped after N block(s):
  the <bump|fl|wrapper> list does not end`, counted and trapped like an overwrite.
- **Reads.** An overread does not trap: the harness reads the fill and carries on.
  `--poison=ab` catches it by compiling and running every harness twice — fill 0xA5, then 0x5A
  (`#define CYRIUS_POISON_B`) — and passing only when both legs exit 0 with byte-identical stdout
  (`FAIL (A/B diverged at byte N)` otherwise). The A leg's output is echoed after the verdict, and
  a harness whose echo fails (a write to stdout that fails: a full disk, a closed pipe) FAILS by
  name. It doubles the time, and a harness that prints
  timings or seeds from the clock diverges by itself. A harness may also compare a read against
  `poison_fill()`.
- **Arenas under poison** run their bookkeeping on the request, so `arena_used` /
  `arena_remaining` and every accept / refuse decision are the non-poison values, but an arena
  does not re-issue an address after `arena_reset` (one of an `alloc_push` scope: not before 4,096
  more frees, below) — do not assert pointer identity across a reset in a fuzz harness. Its header
  is 72 bytes, not 56: `alloc_used()` and, inside an `alloc_push` scope, `alloc_scope_used()` give
  the 16 back, but a scope's own allocator sees the 72-byte request — an arena scope's
  `arena_used` reads 16 more per `arena_new` made inside it.
- **An arena made or grown in an `alloc_push` scope** lives as long as in a plain build (6.8.5). The
  chunk that serves the request decides:
  - A chunk in the global heap, as from a scope over `default_alloc()`, `bump_allocator()`,
    `test_allocator()` or an arena of the heap: its blocks are the heap's, and die at `alloc_reset()`.
  - Any other, from `fl_allocator()` or a buffer or mapping of your own: each block is an `fl_alloc`
    block that the mode takes for itself, with both redzones. It outlives `alloc_reset()`, as the chunk
    does. The scope's allocator is asked for nothing more, so an arena fits a buffer as it does without
    the flag (but for the 16 bytes of its header).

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

**Routing your own allocator through it.** A hook-style seam points at `poison_alloc` (the
`fn(n): ptr` shape — `sd_alloc_set(&poison_alloc)` for sadish's); an `_a` API takes
`poison_allocator()` (`vec_new_a(poison_allocator())`); an existing Allocator is wrapped with
`poison_allocator_over(inner)`, which zeroes what it hands out and checks and forgets its blocks on
reset. The seam needs no compile flag; after `alloc_reset()` such code calls `poison_forget_all()` to
drop the live list. Inside an `alloc_push` scope, `poison_alloc` still draws from the global heap (its
blocks stay listed, and a scope's reset would re-issue them); to poison what a scope serves, push
`poison_allocator_over(<the scope's allocator>)` and reset through the wrapper. A wrapper
(or, under the flag, an arena) made inside a scope whose memory outlives `alloc_reset()` — a static
buffer — keeps working after it: `poison_forget_all()` also drops every wrapper's and arena's list
of the blocks it handed out from the global heap, which died there. `alloc_reset()` never fills a wrapper's
blocks: their memory is `inner`'s, and what a program keeps in it outlives the reset.
`poison_reset()` resets the violation counter only.

## Linter

```sh
cyrlint myfile.cyr                                  # lint a file
cyrius lint src/*.cyr                               # lint N files in ONE cyrlint run
cyrius lint --strict src/main.cyr                   # exit 2 when there are warnings
cyrius lint src/main.cyr --strict-deferrals         # exit 2 on an UNTRACKED deferral marker
cyrius lint --exit-with-count a.cyr b.cyr           # exit = TOTAL warnings over all files, clamped to 255
```

`--exit-with-count` sums the warnings over every file, clamped to 255 (an exit code is 8 bits). With `--strict` beside it
the exit code is the larger of the count and the strict verdict. An unreadable file always forces a non-zero exit. A bare
`cyrius lint` (no file) prints its usage and exits 1.

**A file the compiler refuses is not linted.** Before its rules run, `cyrius lint` compiles the file alone —
no manifest, no stdlib, `--allow-undef --syntax-only` — and when the compiler refuses it, lint says *does not parse or
compile, so lint checks were NOT run*, forwards the compiler's errors and exits 1. A module of a project is linted
alone, so an error that only says another file of the unit is missing is not a refusal: a struct, a trait, a const or an
enum constant that a sibling module declares, or a stdlib include the manifest supplies. A real error beside one of them
still refuses the file. The cost: such a name misspelled (or an include left out) in a one-file project lints clean, and
`cyrius build` refuses it.

**The rules:** trailing whitespace, tabs, line length >120 chars, blank-line runs, camelCase
fn names, unclosed braces, a global's initializer that reads a later global, a bare array's overrun, a write's length, a
test's lost summary, and the deferral markers. Each is below where it needs a word.

`#skip-lint` on the line that a warning names exempts it from every rule (6.8.8: a fn's name, a global that reads a later
one and an unmatched `}` too; before, these three did not listen). For a line that is long
only because of a string literal, split the literal instead
([string literals joined by `+`](#string-literals-joined-by--6719)),
which keeps every other rule on. The rules read strings and comments as such: what stands inside a string literal, over
several lines too, is data.

### A global that reads a later one

Cyrius runs top-level initializers in declaration order, so a `var X = expr;` that reads a global declared LATER reads 0
when that one's initializer runs at startup. A later global whose initializer the compiler emits as data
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
An initializer is read up to its `;`, however it wraps, and the order is that of the declarations, not of the lines.

### A bare array's overrun, a write's length

A bare `var a[N]` in a function is N
**bytes**, rounded up to 8 ([Arrays: byte vs slot sizing](#arrays-byte-vs-slot-sizing-v621)),
and the compiler refuses `a[i]` on it, so the overrun left to make is the explicit offset.
`cyrlint` warns on a
`load8/16/32/64(&a + K)` or `store8/16/32/64(&a + K, ..)` — K an integer literal, or no `+ K` at
all — whose K plus the access width runs past those bytes: `var a[16]; store64(&a + 16, 3);`
draws ``store64(&a + 16) reaches bytes 16..23 of local `var a[16]`, which is 16 bytes …``. A top-level bare
`var g[N]` is N i64 slots (N * 8 bytes) and is checked in every fn that does not shadow the name. N is read as the compiler
reads it for an integer
literal, a `const NAME = <literal>;`, an enum constant with a literal value (bare or `E.X`), and
`+ - *` over those; a typed local (`var a: i64[4]`), or a size it
cannot read (`sizeof`, a `const fn` call, parentheses, a name from another file), is not checked. An intended
offset is marked with `# lint: offset-ok` on the line of the call's name.

A write of a string literal with a literal length — `syscall(SYS_WRITE, fd, "…", N)` (or
`syscall(1, …)`), `sys_write(fd, "…", N)`, `_aw_write(fd, "…", N)` — warns when N is not the
literal's byte length (`write length 5, but its literal is 6 bytes …`): a raw byte counts once,
so an em dash `—` is 3, and an escape counts what the lexer stores (`\n` 1, `\xHH` 1, `\u…` its
UTF-8 length). `# lint: offset-ok` does not silence a write.

### A test's lost summary (6.8.7)

`assert_summary()` returns the number of failures. `cyrlint` names a call of it in a
fn whose result reaches no `return`, no exit (`syscall(60, ..)`, `sys_exit(..)`, any name with `exit` in it), no
condition, no other call and no place that outlives the fn (a global, a field, an element), there or through the name
it is bound to: that test exits 0 whatever fails. `cyrius test` reads the summary's line as well and fails it; `cyrius
fuzz`, a script or a CI step that reads the exit code takes it for green. A print of the result does not count;
`assert_summary();` followed by an exit that is not given 0 does.

### Untracked deferrals

The rule reads a **comment paragraph** — consecutive
comment-only lines, plus a code line's trailing comment and the comment lines continuing it —
joined with one space, so a term wrapped by a formatter is still seen. The terms: `NOT_IMPLEMENTED`, `SCAFFOLD`, `TODO`,
`FIXME`, `XXX` (exact case, and not after a letter or digit: `0x197XXX` is a placeholder) and `deferred`, `follow-up`,
`for now`, `not yet`, `later bite`, `future bite`, `out of scope` (any case, any run of spaces). A **tracking pointer** —
`CHANGELOG`, `roadmap`, `docs/`, `issue`, `See `, or a version such as `v6.6` / `v0.8.0` —
counts only on a line the term itself touches. A blank `#` line, a code line or a `#skip-lint` line ends the paragraph.

### C prototypes: `cyrius header`

`cyrius header f.cyr` prints a C prototype for each public fn of the file, from its signature:

| The fn returns | The prototype |
|---|---|
| a scalar, a pointer, `Str`, a struct of 8 bytes or less | `cyr_val` (an `int64_t`) |
| a struct of 9-16 bytes, a `dyn Tr` | `cyr_val2`, two int64 words, under `#ifndef _WIN64`: Win64 C returns 16 bytes through a hidden pointer, so there the fn gets a comment and no prototype |
| two values `(T1, T2)`; `: Result`, `: Option`, `: Tagged` or a file's own `enum E: stack` (the tag in `w0`, the payload in `w1`) | `cyr_val2` on x86_64 SysV only: elsewhere cycc's registers are not where C reads |
| a struct over 16 bytes | `cyr_valN`, N words, through the hidden result pointer that C uses too |

A parameter is a `cyr_val`; a pointer to a vector (`v: *f64v2`) and a `: Result` / `: Option` / `: Tagged` one (one word, the
tag) as well. A variadic tail is C's `...`, and a fully variadic `fn f(...)` is `f(void)`.

**Refused by name**, with no prototype and exit 1: a return the tool cannot size from the file itself (another file's
struct, a generic instance, a struct declared twice or whose fields sit under `#ifdef`), three values, a SIMD vector as the
result or a parameter, and a fn whose signature says a word but whose body returns a `: stack` pair (`return Ok(x);`,
`return f(..);` or a `f(..)?` of such a fn of the file): declare it `: Result`, `: Option` or `: Tagged`, or make it
private. A pair that comes from another file's fn or a method is not seen.

`cyrius api-surface` writes a
variadic fn as `name/MIN-` (`va/1-` for `fn va(n, ...)`) and one with trailing defaults as `name/MIN-MAX`.

### What `cyrdoc` reads as a fn's doc

The whole contiguous `#` comment block directly
above the fn. Attribute lines (`#inline`, `#must_use`, `#deprecated("…")`) and preprocessor
directive lines (`#ifdef X`, `#endif`, `#define`, `#derive(…)`, …) between the block
and the fn are stepped over; the block stops at a blank line, at a code, attribute or directive
line, and at a banner — `#` plus at least one `=`, `-`, `#` or `*` and nothing else but blanks
(`# =====`, `# ---- ----`). A bare `#` is a paragraph break inside the doc; a titled divider such as
`# ---- Parsing ----` is doc text. `cyrdoc --check` counts a fn documented
when a doc line sits directly above it, past attribute and directive lines — so a directive alone
documents nothing, and a banner right above the fn still counts (its markdown entry has no text).
The block above a line is the doc of every fn that starts on it, a comment inside a body that
the same line closes (`} fn next(..) {`) is nobody's, and a signature that wraps is one line of markdown.

## Ref Directive

```
#ref "config.toml"
# Reads a TOML file and emits key/value pairs as global variables
```

A `#ref` works in an included file as in the entry file: its
keys become that file's top-level variables, and its file name resolves as the same file's
`include` names do. A `#ref` inside a skipped `#ifdef` arm is not read. The file may have any length (6.8.9; only its
first 16 KB were read before, and the rest was left out without a word).

The quoted filename is required, and it must follow `#ref ` immediately. A line that merely
*begins* `#ref ` and has no quote is an ordinary comment.

A `#ref` is a whole line, as an include is: after the file name only blanks, one `;` and a `#`
comment may follow. Anything else is refused at its first character:

```text
error:<source>:1:16: expected the end of the line after a #ref's file name
```

The declarations a `#ref` emits all sit on its own line, so the lines after it keep their
numbers in diagnostics.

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

A mnemonic is matched by its whole name, and one the assembler does not have is refused, naming
it: `asm { clix; }` is `unknown x86 asm mnemonic 'clix'`. So is an operand an instruction does not take.
cx has no inline asm.

**On x86_64:**

- `in` and `out` take the accumulator (`al`, `ax` or `eax`) and `dx`, and the accumulator's width is
  the encoding: `in al, dx` EC, `in ax, dx` 66 ED, `in eax, dx` ED; `out dx, al` EE, `out dx, ax`
  66 EF, `out dx, eax` EF. An immediate port is refused.
- `lgdt`, `lidt` and `invlpg` take one 64-bit register in brackets (`[rax]` to `[r15]`); `mov` moves
  between a control register (`cr0`, `cr2`, `cr3`, `cr4`, `cr8`) and a 64-bit register, either way
  round; `ltr` takes a 16-bit register (`ax` to `di`, `r8w` to `r15w`); `int` takes a vector from 0 to
  255. Each encodes the operand it names: `lgdt [rbx]` is 0F 01 13, `lgdt [r12]` 41 0F 01 14 24,
  `mov cr8, rax` 44 0F 22 C0, `mov rbx, cr3` 0F 20 DB, `ltr bx` 0F 00 DB.

**`param_load(reg, idx)`** loads parameter `idx` (the first is 0) from its prologue slot into a 64-bit register named
whole: `rax` to `r15` on x86_64 (`param_load(rax, 0)` is 48 8B 45 F8), `x0` to `x30` on aarch64, an ABI name on riscv64.
`idx` counts parameters, not frame slots: a struct over 8 bytes passed by value
is one (its address is loaded), and so is a vector (its first 8 bytes are). In a closure it counts the closure's
own. ⚠ Two uses are not refused and do not load a parameter: in a
`#naked` fn, which has no frame, read the argument where the call put it (the table under
[`#naked`](#naked--a-body-with-no-frame)); an index past the last parameter reads a local.

**On aarch64** the mnemonics are `svc` (`svc #0`: a `#` starts a comment, so the immediate cannot be
written), `wfi`, `wfe`, `nop`, `ret`, `eret`, `param_load(reg, idx)` and the barriers `dmb`, `dsb`
and `isb`. A barrier takes its option after it: `dmb` and `dsb` take `sy`, `st`, `ld`, `ish`,
`ishst`, `ishld`, `nsh`, `nshst`, `nshld`, `osh`, `oshst` and `oshld`, and `isb` takes `sy`. A bare
barrier is the full-system one, `sy`. The next instruction is never read as an option, so `dmb`, `dsb` and `isb` on three
lines are three barriers.

```
#ifplat aarch64
asm { dmb ish; }                 # D5033BBF  inner-shareable data memory barrier
asm { dsb sy; }                  # D5033F9F  full-system data synchronization barrier
asm { isb; }                     # D5033FDF  the same as isb sy
asm { dmb; }                     # D5033FBF  the same as dmb sy
#endif
```

**On riscv64** they are `nop`, `ret`, `ecall`, `ebreak`, `wfi`, `sret` (back from a trap, as aarch64's
`eret`), `fence.i`, `fence.tso`, `fence` and `param_load(reg, idx)`. `fence` takes what has to be done before it and
what may only be done after it, each some of the letters `iorw` in that order: `fence rw, w`. Alone it is the full one,
`fence iorw, iorw`. `param_load` takes an integer register by its ABI name (`a0` to `a7`, `t0` to
`t6`, `s0` to `s11`, `ra`, `sp`, `gp`, `tp`, `fp`), and writes no other register. A block's raw bytes may be a
compressed instruction's two, and may end on one: the program runs on past it.

**A block gives back the registers that a called function keeps.** On x86_64 these are `rbx`, `rbp`, `rsp` and `r12` to
`r15`: the compiler holds locals of the callers there, in an [optimized build](#an-optimized-build) most of all. `cpuid`
writes `rbx`: put `0x53;` (push) before it and `0x5B;` (pop) behind it.

⚠ **The raw bytes of an `asm` block are never changed**, on any target. A jump written as raw bytes keeps its distance,
so it may go to a place in its own block, and not over code that [dead-code elimination](#dead-code) can take out.

## Kernel Mode

```
kernel;                          # Emit a bare-metal ELF (multiboot1 on x86_64)
# Rest of the file is kernel code
# Entry point on x86_64: 32-bit boot shim → 64-bit Cyrius code
# Boot: qemu-system-x86_64 -kernel build/kernel -serial stdio
```

`kernel;`, `shared;` and `object;` belong to the build's **entry file**, above its first statement. In a file it
includes, or a `[build] modules` file, the line is refused by name: it switches the whole
program's output, so a library must not be able to:

```text
error:lib/dd.cyr:1:1: `shared;` must sit in the build's entry file - it switches the whole program's output
    shared;
    ^
```

A bare-metal `--target` makes a kernel image of any source, with a `kernel;` line or without one:
`--target=x86_64-bare-metal-elf`, `--target=aarch64-bare-metal-elf`, and riscv64's two below. The build says where the
image is entered, as the file it wrote says it:

```text
compile src/kernel.cyr -> build/kernel [x86_64] OK (664 bytes)
  kernel: entry 0x1000a8, load base 0x100000 (x86_64 ELF64 multiboot2)
```

### The load base

`[sections] base` in cyrius.cyml is where the image is loaded, for a build with a bare-metal `--target`: a string of `0x`
and hex digits, `base = "0x200000"`. A build without one takes its base from `CYRIUS_KERNEL_BASE` alone, which is how the
compiler itself reads it. With no base, or an empty one, the default holds: `0x100000` on x86_64, `0x40000000` on aarch64,
`0x80200000` on riscv64. One that cannot be read — a decimal number, `0X`, any other
text, 0, a number of more than 64 bits — is refused, and no image is written:

```text
error: CYRIUS_KERNEL_BASE=40300000 (`[sections] base`) is no load address for a kernel image: write a 64-bit hex number above 0, as 0x80200000
```

**An x86_64 `kernel;` source built without a `--target` or `--pie` is an ELF32**, whose addresses are 32 bits wide. An image
that does not end by 4 GiB is refused (the end counts the zero globals and the 64 KB after them):

```text
error: CYRIUS_KERNEL_BASE=0x140300000 is no load address for this ELF32 kernel image, which must end by 4 GiB: write a lower one, or set CYRIUS_ELF64_KERNEL=1 for an ELF64
```

`--target=x86_64-bare-metal-elf` writes an ELF64, which takes such a base.

**An aarch64 kernel can be linked in the upper half**: `base = "0xFFFF000043000000"`. The stack and each address its code
holds, of a global, a string or a fn, are there too (6.8.6). The loader maps the memory and turns the MMU on before it
enters the image.

A call through a value (`fncall1`, `callptr`) works in a kernel in either half, with its heap in either half, on x86_64,
aarch64 and riscv64 (6.8.6). It is told from a capturing closure by the value's top bit, which is why an `object;` or
`shared;` file, and a PE with a `kernel;` line (a UEFI application), must have code and heap in the lower half: in the upper
half neither their closures nor their calls through a value work. An aarch64 address that is signed or has a tag in its top
byte is not for a call through a value.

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
absolute, so the flat image runs wherever it is loaded, and `--pie` changes nothing. The load base is only what the ELF
tells its loader; at the default, `0x80200000`, QEMU's firmware starts a program. Here the base starts a page too: one that
is no multiple of 4096 is refused.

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

⚠ **Nobody has run such an image on a board.** The gates boot that program on QEMU, the ELF and the flat file both.
U-Boot itself, in QEMU too, started the flat file with `booti <its address> - <the device tree's address>`; without the tree
it refuses. To try a board, begin with that program: it prints each line when that step is done, so the last line says how
far it came.

### Dead code

**The CLI takes dead code out by default (6.8.6).** A program that `cyrius build`, `run`, `test`, `bench`, `fuzz`
or `check` compiles carries only the functions, the globals and the literals that it uses (the row of
[`[build] dce`](#manifest-keys-cyriuscyml) names the verbs that keep the rest). One note says what went:

```text
note: 70533 bytes of dead code eliminated (444 unreachable fns; CYRIUS_DCE_VERBOSE=1 to list)
```

A program with no dead function gets no note. `dce = false` in `[build]`, `CYRIUS_DCE=0` or `cyrius build --no-dce` keeps
the dead code, and the note then counts it (`N unreachable fns (B bytes — set CYRIUS_DCE=1 to eliminate, ..)`). The
compiler itself, `cycc`, takes it out only with `CYRIUS_DCE=1`, which is what the CLI hands it.

What a program computes is the same both ways, but for five kinds of program, and none of them gets a message:

- one that reads or writes memory it did not name: a walk from one global into the next (*Where globals land*);
- one with a jump written as raw bytes over a function;
- one with a `#naked` body that does not end. It runs on into the function written after it, and when nothing calls that
  one it is gone, so control lands in the next. End the body in its own `ret`, `iretq`, `eret` or `sret`, or with a jump
  inside its `asm` block;
- one that puts code on an aligned address by counting the code before it, as a vector table behind a function of `nop`s:
  what stood before it may be gone. Test the address at run time, or copy the code to an aligned buffer;
- one that shows an address. An address shows in an exit code too: a top level that ends with no exit call exits with the
  value it stored last, and after `var s = "text";` that is the low byte of the string's address.

**On which targets.** x86_64, aarch64 and riscv64, for every output: an executable, `--pie`, `CYRIUS_WX=0`, a `kernel;`
image, a `shared;` object, a Windows PE and a Mach-O. `object;` and cx have no dead-code pass. A file that is laid out in
pages gets smaller in steps: a Mach-O of 4,096 bytes, each section of a PE of 512, an aarch64 executable's data of 64 KiB,
so read the change from `.text`.

**What reaches a function:** a call from a live one, and an `&f` in a live one — a closure literal, a dyn's
vtable and an `async fn`'s Future (its `f$impl`) the same, so a closure formed only in a dead fn is dead too (its
`__clNNNNN` name is in the `CYRIUS_DCE_VERBOSE=1` list). Top-level code is always live. A `shared;` object's exports —
every fn with a body whose name does not start with `_` and that is not private — are roots: a host reaches them by name. A
call to a fn nothing defines is refused only from a live one.

**What is kept although nothing calls it:** a dead fn the compiler cannot size an instruction of (an AVX instruction or a
data byte in an `asm` block), and one whose range holds a live generic instance. Its calls into removed fns become a trap
(x86) or a word no core executes. On x86, code the length decoder cannot walk exactly — a fn holding a raw
`asm { 0x.. }` byte, all top-level code once the top level has one, a fn holding a switch's jump table, VEX and EVEX code —
is scanned byte by byte for what looks like a call, so nothing called is ever counted dead, and a dead fn may be kept.

**The note** counts the bytes that `CYRIUS_DCE=1` takes, each once, and is said last, once the image is written: a compile
that reported an error, or was refused after its layout, prints none.

**A global goes with the last code that names it.** Every read, write and `&` of it sits in a fn that goes, or there is
none: then it takes no memory and no file bytes, so `var ring: u8[4096];` written only by a dead fn costs nothing. ⚠ That
includes a global which only something
outside the program reads: the request that a boot loader finds by its magic words, a version stamp for `strings`. A
default build leaves it out without a message. To keep it, name it once in top-level code
(`seen = load64(&req);`, with a `var seen = 0;`), or build with `dce = false`. One global stays that nothing names: the one
the exit-value load of every program ends with, the last one the top level stores into, or, when nothing stores, the last
one declared above the first top-level statement.
With the flag unset the `large static data` advisory names what it would drop
(`hint: N bytes in M global(s) no reachable code uses — CYRIUS_DCE=1 drops them`), and with it set the
advisory and the image's caps (2 GiB of memory, a PE's `SizeOfImage`) count only the globals the image keeps.

**A literal goes with the last code that reads it**: a literal in a fn that goes, a `const` string only
such fns read, and a global's string initializer (`var t = "…";`, its right-hand side one literal) whose global no
surviving code names. The global keeps its 8-byte slot. Equal literals are one copy and stay pointer-equal: their bytes stay
while any reader of any of them survives. Any other initializer (`var t = f("…");`) is code that runs, so its
literal stays.

## Enums

```
enum Color { RED; GREEN; BLUE; }     # RED=0, GREEN=1, BLUE=2
enum Error { OK = 0; NOT_FOUND = 44; PERM = 13; }  # Explicit values

var c = BLUE;                        # c = 2
var c2 = Color.BLUE;                 # Namespaced access

```

Members are separated by `;` or `,` (mixed in one declaration too), and a trailing one is allowed
(`enum E { A, B, }`). A missing separator is one error at the next member, a line break being no
separator: `enum E { A B }` is `expected ';' or ',' between enum members`.

**An enum constant is a value, not a variable.** `RED = 4;`, `RED += 1;`, `&RED`,
`Color.RED = 4;` and `&Color.RED` are refused by name, as on a `const`, and so are a `for` step
that writes one and `&Ctor` of a payload variant. A local `var RED`, a closure's
capture of one, or a later top-level `var RED` is its own variable and stays assignable. A
statement that only names one (`RED;`, `Color.RED + 1;`) is the syntax error any name gets there, `expected '='`.

## Sum Types & Tagged Unions

A variant of an enum may carry data. Such an enum is a sum type, and it has three forms:

| Declared as | A value is | Allocates | Use it for |
|---|---|---|---|
| `enum E { .. }` | a box: a pointer to a record with the tag at +0 and the fields from +8 | yes | a recursive type, a variant with several fields |
| `enum E: stack { .. }` | two registers: the tag and the payload | no | a result that is returned and taken apart at once |
| `enum E: union { .. }` | the tag and the payload side by side, as a struct | no | a value that is stored, copied or laid out for other code |

`Result`, `Option` and `Either` of the standard library are `: stack` enums:

```
# lib/result.cyr declares this one:
enum Result<T, E>: stack {
    Ok(v);
    Err(e);
}

var tag, val = Ok(42);   # tag == 0, val == 42; nothing is allocated
var et, ev  = Err(7);    # et == 1, ev == 7

# A plain `enum` boxes:
enum Tri<T, U, V> {
    Triple(a, b, c),
    Pair(x, y),
    Single(s),
    Bare                # no parentheses: a plain integer, 3 here
}

var t = Triple(11, 22, 33);   # 32 bytes from alloc: the tag at +0, then 11, 22, 33 at +8, +16, +24
```

- A variant's name without parentheses is its tag, an integer. A variant declared without parentheses (`Bare`) is that
  integer and nothing else. In an enum that you match against, give every variant parentheses:
  `enum Opt { None(); Some(v); }`.
- Variants are separated by `;` or `,`, also mixed, and one of the two is required ([Enums](#enums)).
- Type parameters (`<T, E>`) are read and checked, and have no effect: a payload is a word. A use takes as many type
  arguments as the enum declares: `Tri<..>` with four is *'Tri' takes 3 type arguments, 4 given*
  ([Generic Functions](#generic-functions)). A bound names a declared trait: `enum E<T: Nope> { A }` is *unknown trait
  'Nope' in the bound on type parameter 'T'*.

### The value form: `enum Name: stack`

A boxed value comes from the bump heap, whose memory comes back only with `alloc_reset()`, and that takes every other
pointer with it. A program that runs for long cannot return a box for each call. The value form allocates nothing:

```
enum Res: stack { Ok(v); Err(e); }

fn parse(x): i64 {
    if (x > 0) { return Ok(x * 2); }
    return Err(0 - x);
}

fn use_res(): i64 {
    var tag, val = parse(21);   # nothing is allocated
    if (tag == 0) { return val; }
    return 0 - val;
}
```

- **A variant has one field or none.** `Pair(a, b)` in a `: stack` enum is an error. A variant with no field, `None()`,
  returns its tag alone and goes into one variable.
- **`var tag, val = f();` works everywhere**, at top level too.
- **An argument receives the tag.** So the helpers of one argument take the tag or the call itself: `is_ok(t)`,
  `is_ok(f())`, `is_none(f())`.
- **[`?`](#-propagation-operator) hands on both halves**, the payload included.
- **A struct value is no payload, of any size**, for a payload is one word. `Ok(n)` with `n` a struct value, whatever
  gives it (a variable, a field, `*p`, a call), is refused, and so is a boxed variant's argument. Pass a pointer to a
  record that lives longer than the call, the struct's bytes in an integer (`Ok(load64(&n))` for 8 bytes), or a field
  (`Ok(n.a)`):

```
struct S16 { a; b; }
enum B { V(x); }
fn mk(): i64 { var n: S16; n.a = 26; n.b = 56; return V(n); }
# error: a struct value cannot be a variant's payload - 'n' is the struct 'S16', passed to 'V' - carry a pointer to a record that outlives the call, or pack its bytes into an integer
fn mk2(): i64 { var h: S16 = alloc(16); h.a = 26; h.b = 56; return V(h); }   # h is a pointer to the record
```

⚠ An ordinary fn's parameter without a type takes a struct's first word, so `ok_via(0, n)` compiles.

#### Bind the pair as a pair

A value of a `: stack` enum is two values. Where only one would be kept, the payload would be lost, and for an `Err` that is
the error code. So each of these is an error: *a `: stack` enum returns two values — bind both: `var tag, val = f();`*.

```
var r = f();             # refused: one name, in a fn or at top level
r = f();                 # refused: an assignment
store64(&slot, f());     # refused: a store
h.n = f();               # refused: a field, an element `a[i]`, `*p`
x += f();                # refused: any compound assignment
var p = P { f(), 3 };    # refused: an element of a struct literal
var t, v, w = f();       # refused: three names

var t, v = f();          # both halves
t, v = f();              # both halves, assigned again
var v = f()?;            # `?` takes the pair apart and gives one value
h.n = f()?;              # ... at any store
return f();              # the pair is handed on
is_ok(f());              # an argument receives the tag
```

- A store is judged by the call that its value begins with: `h.n = f() + 1;` and `P { f() + 1, 3 }` are refused. A call
  that stands later is an operand and gives its tag, as an argument does: `x = 3 + f();`, `return f() + 1;`, `f() == 0`.
- Parentheses around the whole value change nothing: `var v = (f() + 1);` is refused, and `(f())?` propagates.
  `(f() + 1) * 2` has no parentheses around the whole of it, and gives the tag.
- A fn that returns such a call returns the pair, and so does one with a `?` on it. Where the fn stands in the file does not
  matter.
- `f` is any call whose callee the compiler knows: `g<T>(..)`, a method `p.m(..)` on any receiver (`w.p.m(..)`,
  `mk().p.m(..)`, `(*pw).m(..)`), a method that a trait's default gives, and `callptr(&f, ..)` / `fncallN(&f, ..)`. A
  callee held in a variable (`callptr(fp, 4)`) is unknown, and its result is one word: the tag.

**Return a variant on every path.** In a fn that returns `Ok(x)` or `Some(v)` on one path, `return 0;`, `return rv;` or
`return wrapper();` on another gives the caller that value as its tag, with a payload that nobody set. The compiler warns:
*`f` returns a `: stack` pair on another path but a SINGLE value here*. `return None();` beside `return Some(v);` is right.
When you repair one, read its callers too: they may test the old value.

⚠ An array of Results needs two words for each: store the tag and the payload separately, or use a struct.

#### The helpers

`lib/result.cyr` has `Result` and its helpers. `lib/tagged.cyr` has `Option` and `Either`, and includes `lib/result.cyr` and
`lib/boxed.cyr`.

| Helper | Arguments |
|---|---|
| `is_ok`, `is_err_result`, `is_none`, `is_some`, `is_left`, `is_right` | the tag (or the call) |
| `is_tag` | the tag, the expected tag |
| `result_unwrap`, `err_code_of`, `result_print`, `unwrap`, `option_print` | the tag, the payload |
| `result_unwrap_or`, `unwrap_or` | the tag, the payload, the value to use instead |
| `ok_via`, `err_via` | an allocator, which is not used, and the payload |

```
include "lib/tagged.cyr"          # or include "lib/result.cyr" for Result alone

var opt_t, opt_v = Some(42);
if (is_some(opt_t) == 1) {
    var v = unwrap(opt_t, opt_v);            # 42
}
var v2 = unwrap_or(opt_t, opt_v, 0);         # 42; the fallback when it is None

var r_t, r_v = Ok(99);
if (is_ok(r_t) == 1) {
    var got = result_unwrap(r_t, r_v);       # 99
}
```

⛔ **These helpers do not read a box.** A box is a pointer, so for one that holds `MSome` they all answer 0, and nothing
warns: `is_tag(box, MSome)`, `is_some(box)`, `is_none(box)` and `is_ok(box)`. Read a box with the helpers below.

### Boxes with a tag you choose: `lib/boxed.cyr`

A box fits where a pair does not: in one argument, a field, an element of a `Vec`.

```
include "lib/boxed.cyr"

enum Kind { KText(); KBin(); KImage(); }

fn block_kind(b) { return boxed_tag(b); }

var b = tagged_new(KImage, 4242);            # 16 bytes: the tag and one word. boxed_new is the same
var k = block_kind(b);                       # KImage
var p = boxed_payload(b);                    # 4242
```

`boxed_is(b, KImage)` is 1 when the tag is that one.

<a id="the-inline-form--enum-name-union-6723"></a>

### The inline form: `enum Name: union`

A variant whose payload is a struct, or a value that has to stand in a field, an array or a file, fits neither form above.
`: union` (6.7.23) keeps the tag and the payload side by side:

```
struct Lif { v: f64; tau: f64; }
struct Izh { v: f64; u: f64; a: f64; }

enum Neuron: union {
    Izhikevich(Izh) = 0;
    LeakyFire(Lif)  = 1;
    Silent();
}

var n: Neuron = LeakyFire(lif);      # in a fn, with a `lif: Lif`: the tag 1 at +0, lif's 16 bytes at +8, 8 bytes of 0
n.tag;                               # 1
n = Silent();                        # the whole value again: tag 2, 24 bytes of 0
```

- **The layout is a contract**, that of C's `struct { int64_t tag; union { .. } u; }`: the tag is an i64 at +0, the payload
  is at +8, and `sizeof(E)` is 8 + the largest payload, packed as a struct is. Every byte of a value is defined: what the
  payload does not fill is 0.
- **A value of E is a struct value.** A local, a parameter, a return, a field (`e: E`), an array (`E[4]`, reached through a
  `*E`), a copy, `alloc(sizeof(E))` and methods (`impl E { .. }`) all work as a struct's do. A copy copies every byte; a
  `Str`, a `Vec` or a `*T` inside is a shared handle.
- **A variant has one payload type**: an integer, `f64`, `f32`, `bool`, `cstring`, `Str`, `Vec<T>`, an enum, `*T`, a struct
  or union declared above, a generic's instance, or another inline enum. A variant with several fields names a struct that
  holds them, and so does one that carries an array (`struct Key { b: u8[16]; }`). A variant that carries nothing is written
  `W()`. [`#derive(Serialize)`](#derive-serialize-on-an-inline-enum-6723) writes and reads it as JSON.
- **`V(x)` and `W()` build a value**; they are ordinary fns. `V` alone is the tag, an integer: `e.tag == V` compares. Where a
  value of E belongs, `W` alone is refused, with the call to write: *'W' alone is a tag, not a value of 'E' - write
  `W()`*.
- **`tag` is the one field, and it is read only.** Assign a whole value. A literal `E { .. }` and `?` on a value are refused.
- **At top level** a constructor initialises a global, `var g: E = V(5);` or `var g = V(5);`, and `g = V(6);` assigns one. As
  an argument or a field's value it is refused there, as every call that returns a struct is: such a result needs a fn's
  frame.
- **Refused in the declaration, each by name:** no variant with a payload (it is a plain enum), type parameters, E inside
  itself by value (carry a `*E`), two variants with one tag, and a tuple, slice, u128, dyn, vector or inline array payload.

## `?` Propagation Operator

`expr?` takes a `Result` or an `Option` apart. An `Ok` or a `Some` goes on: the expression is its payload. An `Err` or a `None`
ends the enclosing fn, which returns that same `Err`, its payload included, or the `None`. An enum of your own works the same
way: the variant with tag 0 goes on, any other returns.

```
include "lib/alloc.cyr"
include "lib/result.cyr"

fn safe_div(a, b) {
    if (b == 0) { return Err(1); }
    return Ok(a / b);
}

fn chain(a, b, c) {
    var x = safe_div(a, b)?;     # an Err ends chain here
    var y = safe_div(x, c)?;
    return Ok(y);
}

alloc_init();
var t, v = chain(100, 4, 5);     # Ok(5)
t, v = chain(100, 0, 5);         # Err(1), from the first ?
```

An `Option` (since 6.8.8; before, `?` went by the tag alone, so a `None` went on and a `Some` was handed back):

```
include "lib/tagged.cyr"

fn half(n) { if (n % 2 == 0) { return Some(n / 2); } return None(); }
fn quarter(n) { return Some(half(half(n)?)?); }

var t, v = quarter(12);          # Some(3)
t, v = quarter(6);               # None(), from the second ?
```

- **It binds tighter than any other operator**: `foo()? * bar` is `(foo()?) * bar`, `3 * foo()?` is `3 * (foo()?)` and
  `-foo()?` is `-(foo()?)`. One exception: `*p?` is `(*p)?` and `&x?` is `(&x)?`.
- **On a boxed enum** the `Err` path returns the box, one value: in a fn that gives a pair elsewhere the caller reads its
  address as the tag, and the `?` draws the warning of [Bind the pair as a pair](#bind-the-pair-as-a-pair) (6.8.8). `*rp?`
  loads the box that `rp` points at.
- **How it knows an `Option`**: from the `return`s of the fn that the operand calls, however that fn is declared and wherever
  it stands, through a method, a generic, a `dyn`, and `callptr(&f, ..)`. An `Option` is the `: stack` enum of that name with a
  `Some(v)`; the variant that goes on is `Some`. One of your own whose `Some` has the tag 0 is any other enum here: tag 0 goes
  on, and it may stand for a `Result` and a `Result` for it.
- **Refused where it cannot know.** In a program that has a `: stack` enum, and `lib/result.cyr` is one, a call through a
  variable (`callptr(p, x)?`, a closure held in one) and a fn that only hands such a call on may give a pair or the address of a
  box (6.8.9; 6.8.8 refused it only beside an `Option` or an `Either`, and elsewhere it read the tag as an address and crashed). Call the
  fn as `&f`, or bind what it gives: `var t, v = callptr(p, x);` for a pair, `var b = callptr(p, x); var v = b?;` for a box. In a
  program with an `Option` or an `Either` it also refuses a fn that gives an `Option` on one path and another enum on another, one
  declared `: Option` that gives none, and one, a `dyn`'s method too, whose return type names another enum than its `return`s.
- **Not on an `Either`**, by name: neither `Left` nor `Right` is the case to go on with. Bind both.
- **Refused where it would hand an `Option`'s `None` out of a fn that gives another enum, or another enum's failing case out of
  a fn that gives an `Option`** (6.8.8): tag 0 is the `None` of the one and the `Ok` of the other, so the caller read a `None`
  as an `Ok`. What a fn gives, its `return`s say; where none does, its return type, or the first `?` in it. Bind both, and
  return a case of the enum that the fn gives: `var t, v = half(n); if (is_none(t)) { return Err(e); }`. A `Result` and an enum
  of your own may stand for each other: in both, tag 0 goes on.
- **On a fn that returns nothing but variants without a field**, as `fn none() { return None(); }` does, `?` tests the tag, which
  is all that such a fn gives; one that goes on goes on with 0 (6.8.8). `return None;`, `return Option.None;` and an
  if-expression of such variants are the same. `var t = none();` binds that tag.
- **`expr?;` is a statement**, and drops the payload. Its operand ends in a call: `f(x)?;`, `s.m(x)?;`, `mk().chk(x)?;`. One
  that ends in a field is refused, as a field read is no statement: `s.a?;` (*expected '=', got '?'*), `mk().a?;` (*expected
  ';', got '?'*). As a value it may be a field: `var y = s.a?;`.
- **Outside a fn it is an error**: `?: '?' propagation operator only valid inside a fn body`.
- **The enclosing fn returns the pair.** One that otherwise returns one value draws the warning of
  [Bind the pair as a pair](#bind-the-pair-as-a-pair), `return g(x)?;` included. Declare it `: Result` and return a variant
  on every path.
- **In an `async fn`** a `?` on a `: stack` value is an error: a Future carries one word
  ([Async / Await](#async--await), *Other limits*).

## No try / catch: a design decision

Cyrius has no exceptions that unwind, and will have none: no `try`, `catch`, `throw` or `finally`. `Result<T, E>` with `?` is
the way to hand an error on or to handle it. A path that cannot go on ends the process at once, with no handler and no walk
of the stack: a checked operator that overflows (`+?`, `-?`, `*?`, exit code 57), `result_unwrap` of an `Err` (exit code 1).

The reasons:

- **Kernels.** Cyrius compiles the AGNOS kernel. An interrupt's frame cannot be unwound, so kernel code would have to forbid
  `catch`, and the language would have a feature that its main user cannot use.
- **A clean ABI.** Every call would become a place to unwind from. That needs `.eh_frame`, `.gcc_except_table` or SEH tables,
  landing pads and a protocol for exception objects. It breaks the rule that every value is an i64
  ([ADR-002](../adr/002-everything-is-i64.md)) and makes the compiler larger.
- **What is there works.** A `Result` travels in registers, `?` hands it on with one character, and each module has an enum
  of its errors (next section).
- **More context comes from richer errors**, not from unwinding: `Result<T, ErrorChain>`, or a helper that adds context,
  stays in the model.

So where you want `try` / `catch`: return a richer `Result`, hand it on with `?`, and handle the `Err` where you would have
written `catch`.

## Typed errors in the stdlib

The fns of these modules that return a `Result` give a named error, a variant of the module's enum. Each name begins with the
module's, because all variants share one namespace.

| Module | Enum | Variants |
|--------|------|----------|
| `lib/io.cyr` | `IoError` | `IoNotFound` `IoAccessDenied` `IoBadFd` `IoFailed` `IoOther` |
| `lib/bayan.cyr` (json) | `JsonError` | `JsonIoErr` `JsonParseErr` `JsonOther` |
| `lib/bayan.cyr` (toml) | `TomlError` | `TomlIoErr` `TomlParseErr` `TomlOther` |
| `lib/bayan.cyr` (cyml) | `CymlError` | `CymlIoErr` `CymlOther` |
| `lib/bayan-pdf.cyr` | `PdfError` | `PdfIoErr` `PdfParseErr` `PdfFlateErr` `PdfXrefErr` `PdfEncryptErr` `PdfOther` |
| `lib/http.cyr` | `HttpError` | `HttpBadUrl` `HttpNetErr` `HttpNon2xx` `HttpOther` |
| `lib/dynlib.cyr` | `DynlibError` | `DynlibNotFound` `DynlibBadElf` `DynlibSymMissing` `DynlibOther` |
| `lib/pwd.cyr` | `PwdError` | `PwdNotFound` `PwdLoadFailed` `PwdBufTooSmall` `PwdOther` |
| `lib/grp.cyr` | `GrpError` | `GrpNotFound` `GrpLoadFailed` `GrpBufTooSmall` `GrpOther` |
| `lib/shadow.cyr` | `ShadowError` | `ShadowNotFound` `ShadowLoadFailed` `ShadowBufTooSmall` `ShadowOther` |
| `lib/pam.cyr` | `PamError` | `PamAuthFail` `PamHelperMissing` `PamPipeFailed` `PamForkFailed` `PamExecFailed` `PamOther` |

`lib/net.cyr` and `lib/process.cyr` give the system's error number in `Err` instead, as a positive number.

The fns end in `_r`:

```
var t, fd = file_open_r("/etc/hostname", 0, 0);   # the tag, then the fd or the error
if (is_err_result(t) == 1) {
    if (fd == IoNotFound) { println("no such file"); }
}

# With ?:
fn read_line(path) {
    var fd  = file_open_r(path, 0, 0)?;
    var buf[256];
    var n   = file_read_r(fd, &buf, 256)?;
    file_close_r(fd);
    return Ok(n);
}
```

The fns without the `_r` (`file_open`, `json_parse_file`, ..) return an integer and stay. Prefer the `_r` form in new code.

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

A case value is any integer const expression: a literal, a `const`, an enum constant, `sizeof`, `offsetof`, a call of a
`const fn`, arithmetic on these. No case falls through into the next.

**One body for several values** (6.8.6): a case takes a list.

```
fn is_weekend(day): i64 {
    switch (day) {
        case 6, 7: return 1;
        default: return 0;
    }
    return 0;
}
```

A value that two cases name, or that a list names twice, runs the first body that names it, and nothing is said.

⚠ **`case 6: case 7: return 1;` is not that list.** The first case has no body, and none falls through: a 6 does nothing,
where C gives both values the one body. It is a warning at the first of the two, with the line to write, and an error under
`--strict` (`cycc --strict`, `cyrius build --strict`, `[build] strict = true`):

```text
warning:src/main.cyr:4:9: 'case 6' has no body and does not fall through - write `case 6, 7:` for one body, or `case 6: { }` if it does nothing
```

In front of `default:` it says to remove the label. A case that does nothing on purpose is written `case 6: { }` or
`case 6: break;`, and the last one before the `switch`'s `}` may be left empty: neither is warned.

### Leaving a case

A case body ends at its end, at a `return`, or at a `break;`:

```
fn pick(x) {
    var r = 0;
    switch (x) {
        case 0: { r = 10; }          # the end of the body
        case 1: { r = 11; break; }   # break leaves the switch
        case 2: { return 12; }       # return leaves the fn
        default: { r = 99; }
    }
    return r;
}
```

`break` inside a `switch` or a `match` leaves that construct, as in C, and not the loop around it. `continue` belongs to the
nearest loop:

```
while (i < 3) {
    switch (x) {
        case 1: { n = n + 1; break; }   # leaves the switch; the while goes on
        default: { n = n + 100; }
    }
    n = n + 10;
    i = i + 1;
}
```

On x86-64 a `switch` with four or more values that lie close together is a jump table; every other one compares the values in
turn. Both do the same.

## Match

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

An arm's value is an expression, and `_` takes the rest. The first arm that fits runs. A body ends as a `switch` case's does:
at its end, at a `return`, or at a `break;`, which leaves the `match`.

**A missing variant is a warning** when at least one arm names a variant of an enum. `_ =>` turns it off:

```
match s {
    PENDING => { r = 1; }
    ACTIVE  => { r = 2; }
}
# warning:<file>:<line>: non-exhaustive match over enum 'Status' — covers 2 of 3 variants; add `_ =>` to opt out

match s {
    PENDING => { r = 1; }
    _       => { r = 2; }    # everything else: no warning
}
```

An arm counts for the variant that it names, written `B`, `(B)` or `E.B`. An expression that begins with a variant
(`B + 1 =>`), and a local variable of a variant's name, count for none. A second arm for one variant never runs, and is
*warning: duplicate match arm 'PENDING'*.

**An arm names its variant and does not call it.** `Rect(w, h) =>` is refused, with the arm to write, and so is a boxed
enum's `None() =>`:

```text
error:<source>:6:9: a match arm names a variant, and `Rect(w, h)` calls its constructor - write `Rect =>`; a box b has its tag at load64(b) and its payload from load64(b + 8)
            Rect(w, h) => { return w * h; }
            ^
```

`E.Rect(w, h) =>` and `(Rect(w, h)) =>` are the same arm. A `: stack` enum's variant with no field returns its tag alone, so
`None() =>` is right there, as `None =>` is. A call of an ordinary fn is an arm's value like any other.

**Match on the tag, not on the value** of a `: stack` or a boxed enum:

```
# A boxed enum: the tag is at +0, the fields are from +8.
enum Shape { Circle(r); Rect(w, h); }
fn area(sh): i64 {
    match load64(sh) {
        Circle => { var r = load64(sh + 8); return 3 * r * r; }
        Rect   => { var w = load64(sh + 8); var h = load64(sh + 16); return w * h; }
    }
    return 0;
}

# A `: stack` enum: bind both halves, match the tag.
var t, v = Some(42);
match t {
    Some => { println_int(v); }
    None => { println("none"); }
}
```

⚠ `match load64(x)` is for a box alone. The tag of a `: stack` enum is a plain integer, and `load64` of it reads address 0 or
1: a crash.

### Over an inline enum: `V(x) =>` binds the payload

A `match` over a value of an `enum E: union` (6.7.23), or over a `*E`, tests the tag, and an arm `V(x) =>` names the payload:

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

- **A payload of one word is the value itself**: a number, a `bool`, a `cstring`, a `Str`, a `Vec`, an enum or a pointer.
  Assigning to `x` changes the copy. **A struct or union payload is a pointer into the subject**: `z.u = ..` updates it. x
  has the type that a declaration would give it, and lives until the arm ends.
- **The subject** is a local, a parameter, `self`, a global, a closure's capture, a field, `*p`, a `*E`, `&e`, or (in a fn)
  the result of a call or a method, kept in the frame until the fn returns. An if-expression gives no struct over 8 bytes:
  bind a pointer first, `var p: *E = if (c) { &a } else { &b };`, and match `p`. The subject is read once: an arm that
  assigns it leaves its binding pointing at the new variant's bytes, as a pointer into any union would.
- **The arms** are E's variants, and each may be written `E.V(x)` or `(V(x))`. `V =>` and `W() =>` test the tag alone, and
  so does `V(_) =>`. Anything else is refused at the arm: another enum's variant, an integer, `V()`, `V(a, b)`, `W(x)`.
  A variant's name is looked up in E, whatever local or enum shares it.
- **A missing variant** is a warning as in any match, and an error under `--strict`, over the value or over its tag. A plain,
  boxed or `: stack` enum's match stays a warning there.

`match e.tag { V => { .. } }` compares the integer, and binds nothing.

## Function Pointers

`&f` is the address of a fn, and `callptr` calls through it:

```
fn add(a, b) { return a + b; }

fn run() {
    var fp = &add;
    return callptr(fp, 20, 22);   # 42: callptr(callee, args...)
}
```

`callptr(callee, arg1, .., argN)` works on every target, in a fn and at top level, takes any number of arguments, and needs
no library. It also calls a COM method: `callptr(load64(load64(obj) + slot * 8), obj, ..)`.

**Where the callee is written `&f`**, the compiler knows the fn, and the call is checked as `f(..)` is:

- Every argument is converted and refused as `f(..)` does it, in the same words: an f64 for an `f32` parameter is rounded, a
  `bool` parameter takes only a bool, a `*S` refuses a pointer to another struct, a struct for a `*S` parameter passes its
  address (`callptr(&norm, a)` is `norm(a)`), a struct by value gives f its own copy, a string literal becomes a `Str`.
- The count is f's: *'iw' expects 2 arguments, got 1*. Defaults and named arguments belong to direct calls, so
  `callptr(&f, 1)` with fewer arguments than parameters is refused where f has defaults, and so is a `name:` argument
  (*Default and named arguments*).
- The result is f's, a struct too: `var r: Pt = callptr(&mk);`.

**A callee held in a variable is unknown.** The arguments are passed as words, and the result is one word. A struct is passed
as its first word, with a warning, and so is an inline `Str`. To pass a struct through one, let the callee take a pointer,
and pass the address: `&a`, or `&h + offsetof(H, e)` for a field.

```
struct Pt { x: i64; y: i64; }
fn norm(p: *Pt): i64 { return p.x * p.x + p.y * p.y; }
fn run(fp): i64 { var a: Pt = Pt { 3, 4 }; return callptr(fp, &a); }   # run(&norm) is 25; callptr(fp, a) warns
```

**A type for a fn pointer** (6.7.11): `*fn(i64): i64`, or a bare `*fn`, on a parameter, a local, a global, a field or a
slice's element. It is one word, called as above. The signature is not checked against the fn that you store.

```
fn dbl(x: i64): i64 { return x * 2; }
fn ap(cb: *fn(i64): i64, x: i64): i64 { return callptr(cb, x); }
struct Hook { cb: *fn(i64): i64; k; }
```

`&f` and a closure literal go into it without a word. `&f + 1`, and an untyped variable that holds `&f`, warn *assigning
non-pointer to typed pointer*.

**The address of a fn that nothing defines is 0.** `--allow-undef` builds a program that calls a fn no file defines. The call
stops the program, and `&f` below that call is 0 on x86_64, aarch64 and riscv64, `--pie` and `shared;` included. So
`if (p != 0) { callptr(p, 1); }` leaves it alone. An `object;` leaves the name to the linker, with the option and without. cx
refuses the program.

**`fncall0` .. `fncall8`** of `lib/fnptr.cyr` are the older spelling, `fncall2(&add, 20, 22)`. The call compiles to what
`callptr` compiles to, but the include is still required. The library's own code runs only when `fncallN` itself is called
through a pointer, `fncall2(&fncall1, &add1, 41)`. For a C callee with seven or more arguments see
[fncall-abi.md](../ffi/fncall-abi.md).

## Closures

A closure literal `|params| body` is a fn without a name. Its value is called as a fn pointer is, with `callptr` or
`fncallN`:

```
fn run() {
    var add = |a, b| a + b;          # the body is an expression ..
    var dbl = |x| { var y = x * 2; return y; };   # .. or a { block } with a `return`
    var ans = || 42;                 # no parameters
    var r = callptr(add, 40, 2);     # 42
}

var g_dbl = |x| { var y = x * 2; return y; };     # at top level too
```

- **The parameters are untyped words.** A type is refused at its `:` (``a closure's parameters are untyped — drop `: T` ``),
  and so are a default (`a closure's parameters take no defaults`) and one name twice, `_` included
  (`parameter 'y' is declared twice`).
- **What the body declares is its own**: a parameter, a `var`, a local `const`, a loop variable, each name of
  `var a, b = f();`. It may have the name of a variable or a const of the enclosing fn. A name is bound after its
  initializer, so `var a = a + n;` reads the enclosing `a`, and so do `for (var a = a; ..)`, the start of `for i in i..5` and
  the collection of `for x in x`. The end of a range reads the loop variable.

### Capture by value

A closure's body may read a variable of the enclosing fn. The closure takes a copy of its value where the literal stands:

```
fn run(): i64 {
    var base = 40;
    var f = |x| base + x;            # takes base's value, 40
    base = 0;
    return callptr(f, 2);            # 42
}
```

- **A copy, not the variable.** A later change of the variable does not reach the closure, and the closure cannot write to
  it. Two closures from one literal have two copies.
- **It lives as long as you like.** Pass it on, return it, store it in a global or a `Vec`: every call site finds the copies.

```
fn apply(f): i64 { return callptr(f, 1); }
fn make(n): i64 { var f = |x| n + x; return f; }

fn run(): i64 {
    var base = 41;
    var f = |x| base + x;
    return apply(f) + callptr(make(0), 0);   # 42 + 0
}
```

- **The value is a handle.** A closure that captures nothing is a plain fn pointer and allocates nothing. One that captures
  is a pointer to a heap object `[fn, copy0, copy1, ..]` with its top bit changed, which is how a call tells the two apart
  ([Kernel Mode](#kernel-mode)). Do not do arithmetic on it, read through it, or print it as an address.
- **Closures nest.** An inner closure reads what the outer one has: its parameters, its locals, and what the outer one takes
  from the fn, at any depth.

```
fn adder(a): i64 {
    var f = |x| |y| a + x + y;
    return callptr(callptr(f, 10), 2);   # a + 12
}
```

- **A copy has the variable's type.** An `i8` .. `u32` keeps its width and sign, also when the body writes through its
  address. A captured `f64` or `f32` is a float: `k * x`, `k < x` and `-k` are float operations. A closure's parameter is an
  untyped word, so `k * x` with a parameter `x` warns *f64 arithmetic with a non-f64 right operand*: bind `var xf: f64 = x;`
  first. A field, a field store and a method work on a captured struct, and a bounded generic's captured value calls its
  bound's method.
- **The captured name hides a global of that name**, in the body and wherever it is passed.
- **At top level there is nothing to capture.** A closure written there reads the program's globals themselves, and sees a
  later change.

**A struct over 8 bytes, an inline `Str` and a slice need a `&` or a field** (6.8.5). In the fn that declares `s`, its bare
name where a word is wanted is its first word. In a closure it would be the address of the copy, so it is refused: *'s' is
the address of the closure's copy here - write `&s` for the address, or a field: `s.x`*. `&s` and `s.x` mean the same in
both.

A `Str` that a call made, `var s = str_from("ab");`, is an address in the fn too, so its name stays its word: `s == 0`, `s + 8`, an
argument. Where a number is wanted it is refused, in a closure as in a fn
([A `Str` is no number](#a-str-is-no-number-689)).

```
struct K3 { x; y; z; }
fn second(p): i64 { return load64(p + 8); }
fn run(): i64 {
    var s = K3 { 5, 6, 7 };
    var f = |x| second(&s) + s.x;    # 6 + 5; `second(s)` and `100 - s` are refused
    return fncall1(f, 0);
}
```

A word is wanted by an operator, a condition, a parameter with no type and a callee held in a variable; for a `Str` and a
slice also by an untyped or an integer variable, a global, a field, an element, a tuple's element, a variant's payload and a
branch of an if-expression. Where the struct is wanted nothing changes: a parameter of its type or a `*S`, `var q: S = s;`,
an operator fn, a method, `match`. A captured array, a `u128` and a struct of 8 bytes or less are their word, as in the fn. A
closure returns one word: for such a struct `return s;` gives the address of the copy, which lives as long as the closure. In
a generic fn a struct with a `T` in it is judged at the `T` of each call.

**Memory.** A program that makes a capturing closure includes `lib/alloc.cyr`; the first one starts the heap. Where `alloc`
has no memory the program stops: *out of memory: a closure's environment* on stderr, exit code 70 (6.8.5). A Future of an
`async fn` stops it the same way (*out of memory: a Future's object*). So there is nothing to test for. A kernel image has
no stderr and no exit: its core halts. A UEFI application returns 70 to the firmware.

**A capturing closure has at most five parameters, and three on Windows.** Its handle takes one register more. More is an
error at the literal.

<a id="constants-and-const-fn-672"></a>

## Constants and `const fn`

```
const LIMIT = 7;                  # an integer
const PI = 3.14159;               # an f64
const GAIN: f32 = 0.99;           # an f32 (6.7.23): the one annotation a const takes
const NAME = "cyrius";            # a string
const BUF = LIMIT * 64;           # from other consts, in any order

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
    return v * SCALE + fib(3);    # fib(3) here is an ordinary call at run time
}
```

- **A `const` has no storage.** Every use is its value: an integer folds as an enum constant does, an f64 is its float
  literal, a string is its literal (passed where a `Str` is expected, it is wrapped as the literal is). `N = ..`, `N += ..`,
  `&N`, `N.x`, `N.m(..)` and `N[i]` are refused by name.
- **Its type is its value's**: `const H = 1.5;` is an f64. `: f32` is the one annotation: `const K: f32 = 0.99;` is an f32
  wherever it is read, its literal rounded once from its digits, an f64 value rounded, an integer keeping its bits with the
  warning that a `var` gives. A const computed from f32s is one too, `const K2 = K * 2.0;`.
- **At top level** a const may be used above its declaration. One defined in terms of itself is refused. `private` and
  `public` apply as to any declaration. One name is a const or a global, never both, on either side of the first top-level
  statement, for each name of a destructure too, and in whichever file the const stands, a `private` one included. A const
  and an enum constant may share a name: the last definition wins (*Declaring a global twice*, below).
- **In a fn** a const is visible to the rest of its block, as a `var` is, and a closure reads it by name. A const and a
  variable of one name in one scope are refused, in either order. In an inner block a `var`, a destructure's name or a loop
  variable hides the const, and so does any name that a closure declares; a const context there says *'y' is a variable*.

**A const context** takes any integer const expression: literals, consts, enum constants, `sizeof`, `offsetof`, calls of
`const fn`s, arithmetic. The const contexts are a const's value, an array size, `#assert`, a `case` label, an enum value and
an element of a global array's list. Anything else there, a variable or an ordinary fn's call, is refused by name, also where
the evaluator would never reach it (`1 || ord(1)`). Another file's `private` const fn is refused at the call, and a
`#deprecated` one warns once for each call.

⚠ An enum value, a top-level array size and the array size of a struct's or a union's field are read in the order of the
source: a `const fn` that they call stands above them (a top-level const need not). A name that is a const, and further down
an enum constant, still reads as the const there: with `const ZQ = 7; enum D { DD = ZQ; } enum E { ZQ = 3; }`, `DD` is 7 and
`ZQ` is 3.

**A `const fn` runs at compile time only in a const context.** Everywhere else it is an ordinary call. Its body is checked at
the definition, called or not, and may hold:

- integer, f64 and f32 arithmetic, comparisons, `&&` / `||`, shifts (`>>` logical, `>>>` arithmetic, as at run time);
- locals (`var x = ..;`, typed `i64` / `i32` / `i16` / `i8` / `f64` / `f32`, a narrow one narrowing as at run time), local
  consts, assignment and `OP=`;
- `if` / `elif` / `else`, `while`, `loop`, `do … while`, `for (..; ..; ..)`, `for i in a..b`, `return`, `break`, `continue`;
- calls of const fns, recursion included, and the f64 builtins with an exact result: `f64_add` .. `f64_div`, `f64_from`,
  `f64_to`, `f64_eq` / `lt` / `gt` / `le` / `ge`, `f64_neg`, `f64_abs`, `f64_floor`, `f64_ceil`, `f64_trunc`.

Not: memory (`load64`, arrays, `&x`, a field, a subscript), a system call, a global, a call of an ordinary fn or a method,
any other float builtin, and type parameters.

**The answer is the one of run time.** An operator takes its f64 form when its left operand is f64, and an integer on the
right gives its bits, with the warning that the same line gets in a fn. f64 is computed bit for bit as every target computes
it. Refused, because the targets differ or because there is no answer: a NaN, a division by zero, an f64 outside the i64
range in `f64_to`, more than 10,000,000 steps, and calls nested deeper than 2,000.

## Booleans

```
var ready: bool = false;          # true is 1, false is 0
var big: bool = n > 100;          # a comparison is a bool
var ok: bool = !failed && big;    # so are !, && and ||
fn even(n): bool { return n % 2 == 0; }
fn set(on: bool) { .. }

var count = 10 + ready;           # a bool reads as the integer 0 or 1
```

`bool` is an 8-byte word that holds 0 or 1. `true` and `false` are reserved words.

**A write into a bool is checked.** A bool variable, field, parameter, fn return, element of a multi-value return or const
takes only a **boolean value**: `true` / `false`, a comparison (`==` `!=` `<` `>` `<=` `>=`, `f64_eq` / `f64_lt` / `f64_gt` /
`f64_le` / `f64_ge`), `!x`, `&&` / `||`, another bool (a variable, a field, a call of a `: bool` fn, also through
`callptr(&f, ..)`), or one of these in parentheses. The literals `0` and `1` are none:

```
var b: bool = 1;      # error: cannot initialize bool 'b' with a value that is not a bool
b = n;                # error: cannot assign a value that is not a bool to bool 'b'
b += 1;               # error: compound assignment to bool 'b' is refused - its result is not a bool (write `b = b && c`, `b = !b`)
p.on = 2;             # error: cannot store a value that is not a bool into bool field 'on'
set(1);               # error: cannot pass a value that is not a bool to bool parameter 'on' of 'set'
fn g(): bool { return 1; }   # error: cannot return a value that is not a bool from bool fn 'g'
```

- Write `x != 0` to make a bool of an integer. Arithmetic over a bool is an integer: `ok + 0`, `-ok`, `~ok` and
  `(a < b) + 1` are refused into a bool.
- A variable with no type stays an integer whatever it was given: after `var x = a < b;`, `var c: bool = x;` is refused.
- Raw memory is not checked: `store64(p, 7)`, and `*p = 7` through a `*bool`, write what they are given.
- A condition (`if`, `while`, `&&`) takes any integer.
- `CYRIUS_TYPE_CHECK=0` does not turn the check off.

**`!e`** is 1 when `e`'s word is 0, else 0. It binds as the unary minus does: `!x + 1` is `(!x) + 1`. A float is tested by
its bits, so `!(-0.0)` is 0, and the compiler warns: write `x == 0.0`.

**In a `fn g(): bool`** a bare `return;` is refused, running off the end returns `false`, and `return h(..);` must call a
bool fn. **A const** is a bool when its value is (`const DEBUG = true;`, `const ON = !OFF;`), and every const context takes
it as an integer, 0 or 1. The list of a `bool[N]` takes boolean elements. **`#derive(Serialize)`** writes JSON `true` /
`false` and reads `true` as 1 and any other value as 0; `#derive(accessors)` gives a getter `: bool` and a setter that takes
a `bool`.

## The if-expression

```
var v = if (n > 0) { 1 } elif (n < 0) { 0 - 1 } else { 0 };
var s = f(if (debug) { 2 } else { 1 }, x);
return if (ok) { a } else { b };
const MODE = if (DEBUG) { 3 } else { 1 };      # in const contexts too
var lim: i64[if (BIG) { 4096 } else { 64 }];
```

An `if` where a value is expected is an if-expression. Each branch holds **one expression** in braces, with no statement and
no `;`, and **`else` is required**. Only the branch that is taken runs. At the **start of a statement** `if` is the if
statement. A branch that holds anything else is refused, in a generic where it is written, called or not:

```
fn m<X>(x: X): i64 { var v = if (x.a == 1) { x.b ; } else { 2 }; return v; }
# error: an if expression branch holds one expression, without ';' - an if statement runs statements
```

**Every branch is of one kind**: an integer (pointers and bools included), an `f64`, an `f32`, or one struct type of 8 bytes
or less, which the result keeps. Two kinds are refused by name: *if expression branches differ in type: an f64 here, an
integer before it*. Also refused, whatever gives the value:

- a struct over 8 bytes, a vector, a `u128` and a slice: branch on a pointer, `if (c) { &a } else { &b }`;
- a `: stack` pair: bind it first.

Some cases that are easy to miss:

- A variable with no type that holds a float is an integer to the compiler, so `if (c) { u } else { 2.5 }` with
  `var u = 1.5;` is a mix. Declare it `: f64`. And `var t = if (c) { 1.5 } else { 2.5 };` has no type either, as
  `var t = 1.5;` has none.
- `callptr(&f, ..)` in a branch has f's type: beside an integer, a struct that it returns is a mix. Write
  `callptr(&mk, 6).a`. A callee held in a variable gives a word.
- **A branch that is a handle, or a struct of 8 bytes or less, gives the struct and no pointer to it.** So `q = if (c) { h }
  else { k };` with `q: *S` copies it into what `q` points at. Where a `*S` is made, in a declaration, an argument, an element of
  a literal and a `return`, it is refused (6.8.9; its first number was taken for the address, and the program crashed). Branch
  on pointers: `&x`, or `var p: *S = h;` for a handle `h`. As the right operand of an operator it is taken: `l + if (c) { h } else
  { k }` passes the address of a copy to a `*S`, as `l + mk()` does.
- The result is a `bool` when every branch is boolean: `var b: bool = if (c) { x > 0 } else { false };`.
- In a generic, a branch of type `T` has the kind that `T` gives it ([Generic Functions](#generic-functions)).

It is a **factor**: `if (c) {a} else {b} + 1` is `(if ..) + 1`, and `-if ..` negates it. A call inside a branch is never a
tail call: `return if (n == 0) {acc} else {loop(..)};` needs stack for each level, and
`if (n == 0) { return acc; } return loop(..);` does not.

**In a const context** the evaluator runs the branch that is taken and only checks the other, so
`if (N > 0) { 100 / N } else { 0 }` never divides by zero. A string is a kind of its own there:
`const B = if (DEBUG) {"dbg"} else {"rel"};` is a string const, and `if (c) {"a"} else {0}` is refused. At run time a string
literal is a pointer, so the same line compiles.

## Generic Functions

A fn may take a type as a parameter, `<T>`:

```
fn id<T>(x: T): T { return x; }
fn add<T>(a: T, b: T): T { return a + b; }
fn run(): i64 {
    return add(id(20), id(22));   # 42
}
```

`T` may stand in the parameters (`x: T`, `p: *T`, `b: Box<T>`), in the return type and in the body (`var y: T`, `sizeof(T)`,
`slice<T>`). In the whole declaration it hides a struct, an enum or a builtin type of its name. A generic takes at most two
type parameters. A method may be generic too, and is called as a method: `p.pick(q)`, `p.id<f64>(h)`.

A body that needs another formula for another type asks for its size, which is a constant in each instance:

```
fn scale<T>(x: T): T {
    var r: T = x;
    if (sizeof(T) == 4) { var k: T = 0.5; r = x * k; }     # the f32 formula
    else { var k2: T = 0.25; r = x * k2; }                 # the f64 formula
    return r;
}
```

### How a call finds `T`

A call may write the type, `add<i32>(3, 4)`, or leave it to the compiler, which reads it from an argument. Which one:

1. the first parameter declared `x: T` or `p: *T`, wherever it stands;
2. else a parameter whose struct names `T`: `b: Box<T>`, `b: *Box<T>`, `pp: **Box<T>`, `p: Pair<i64, T>`;
3. else the first one declared `pp: **T`, or with more stars.

A `T` nested deeper than that, `Box<Pair<i64, T>>`, is not read: write `gx<Pt>(..)`.

**Through `x: T`** the argument's own type is bound:

| Argument | `T` |
|---|---|
| a struct value: a variable, a field, `*q` of a `*Pt`, what a call or a method returns, a closure's copy | that struct |
| an `f64` or an `f32`: a variable, a field, what a call or a method returns; a float literal | `f64` or `f32` (a literal: `f64`) |
| a field declared `i8`, `i16` or `i32`, a call or a method that returns one | that type |
| a local, a parameter or a global declared `i8` .. `i32` | `i64` |
| a pointer of any kind: `&p`, a `*Pt`, a fn's address | `i64` |
| anything else: an unsigned type, `bool`, an enum, an untyped value, an expression (`p.x + p.y`, `h * 2.0`) | `i64` |

**Only a whole argument binds.** `g(h * 2.0)` with an f64 `h` binds `i64`, and `g(p + q)` whose operator gives a struct over
8 bytes is refused for it: write `g<Pt>(p + q)`. Parentheses around the whole argument change nothing, and `callptr(&f, ..)`
binds what `f(..)` does.

**Through `p: *T`** it is what the argument points at:

- a `*S`, whatever gives it, `&s` of a struct or of an array of structs, and a struct value itself, whose address is passed:
  `S`. A struct value written `*p` is no address and is refused;
- a `*i8` .. `*i32`, `*f64` or `*f32`, and `&x` of a variable of such a type: that type, so `p + 1` steps by it. A pointer to
  an unsigned type or a `bool` binds `i64`;
- a pointer plus or minus `n` is still that pointer. `&s + n` is a byte pointer and binds `i64`;
- `*pp` of a `**S`: `S`;
- the name of an array of pointers, which is its first element: with `var pa: *S[2]` and `p: *S`, `hs(pa)` binds `S` as `hs(p)`
  does, and the name of an array of `**S` or of `*Box<Pt>` what such a pointer binds (6.8.9; it bound `i64`).

**Through `pp: **T`** a `**S` or `&p` of a `*S` binds `S`, and `***T` reads one star more. A pointer with fewer stars than
the parameter binds `i64`.

**Through a generic struct** the argument's instance binds: a `Box<Pt>`, or a pointer to one, binds `Pt` through `b: Box<T>`
and through `b: *Box<T>`.

### Type arguments

A type argument is a struct, `i8` / `i16` / `i32` / `i64`, `f32` / `f64`, a `Vec<..>`, or a type parameter in scope. Anything
else is an error that names it: *unknown type 'Nope' as a type argument (a type argument is a struct, i8/i16/i32/i64,
f32/f64, or a type parameter in scope)*. For an enum write `i64`.

- **They nest**: `Vec<Box<i64>>`, `g2<P<P<R>>, i16>`, in every place where a type is written. `sizeof(Box<i32>)` is the size
  of that instance, and `sizeof(Vec<i64>)` is 8, a handle.
- **What takes a list takes the right one.** Too many is *'Box' takes 1 type argument, 2 given*. What is no generic takes
  none: *'Pt' is not a generic struct: it takes no type arguments*, *'nf' is not a generic fn: it takes no type arguments*.
  One too few leaves the second parameter an `i64`: `g<Pt>(&p)` of `fn g<U, V>(x: *U)` is `g<Pt, i64>(&p)` (6.8.8: where the
  generic names `V` as a type too, `D2<U, V>`).
  `Result` and an enum that declares type parameters read their list and stay the word that they are; `Option`, `cstring` and
  an enum without them take none.
- **A generic hands its `T` on**: `fn outer<T>(p: T) { return inner<T>(p); }` calls the instance of `inner` for each `T`.
- **An address has no list**: `&g<i32>` is refused, and `&g` is the i64 instance. Wrap the call in a fn that is not generic
  and take that one's address.
- `a.n < k` and `p.n < k >> (j)` stay comparisons where the struct has a field `n`.

Names in a signature are looked up at the definition, called or not: `fn gm(m: Mp<K, V>)` with `K` no type and no parameter
of `gm` is *unknown type 'K' as a type argument*.

### How a generic is compiled

The body is compiled once with `T` = i64, and that is the instance every i64 call uses. Another type gets its own instance
the first time it is needed, and every later call with that type uses it. `T` is resolved at compile time; nothing is
dispatched when the program runs. A diagnostic, a coverage dump and an object's symbol table show an instance as `add$i32`,
`Box$Pt`, `g2$i32$P`. An error or a warning in the body is printed once, however many instances there are.

A small body with no branch is compiled in place of its call.

`CYRIUS_MONOMORPH=0` turns the instances off, and then a call with written type arguments is refused by name.

**An `object;` and a `shared;` build** export a generic by its plain name, and that is its i64 instance: C calls `idv(7)`.
One that has none is not exported (next section). The object's symbol table lists it as the weak symbol `g<T>`.

### A generic without an i64 instance

A generic that uses `T` as a struct has no i64 instance:

```
struct Pt { x; y; }
fn sum<T>(p: T): i64 { return p.x + p.y; }
fn run(): i64 {
    var p: Pt; p.x = 40; p.y = 2;
    return sum(p);               # 42: T is Pt
    # sum(5), sum<i64>(5) and &sum are refused
}
```

Every use that would need one is an error that names the generic, *generic 'sum' has no i64 (or other scalar) instance*, with
a note at the line that needs a struct. That holds for a field, for `offsetof(T, f)`, for `return &n;` from a fn that returns
a struct, for a struct over 8 bytes stored in a `T`, and for a generic that hands its `T` on to such a one:
`fn outer<T>(p: T) { return sum(p); }` refuses `outer(5)` too. A `T` that lies two fields deep (`o.inner.v` with `o: Out<T>`)
is not handed on: bind it first, `var t: T = o.inner.v;`.

**An error that depends on `T` waits for a use.** What is wrong at an i64 alone is no error of the generic. It is printed,
once and at its place in the body, when something uses the generic at an i64:

```
fn g<T>(x: T, n: i64): T { return if (n) { x } else { 1.5 }; }   # right for an f64
fn idv<U>(x: U): U { return x; }
fn a<T>(r: *T): i64 { return idv(*r).a; }                        # right for a struct with a field `a`

g(2.5, 1);    # 2.5
g(2, 1);      # an error, at the 1.5 above: if expression branches differ in type: an f64 here, an integer before it
```

That goes for the kinds of an if-expression's branches, a field or a method of a value whose type comes from `T`, a `match`
arm `V(n) =>` over a value of `T`, a `dyn` made from one, a struct of `T` that is passed, copied, stored or returned as
another one, and a slice of `T`. The warning for a mix of an f64 and an integer waits in the same way:
`return a + half(d) * 2.0;` with `a: T` warns where `blend(3, 5)` is called, and says nothing where every call is at f64.

**What is wrong at every `T` is refused where the generic is written**, called or not: a syntax error, an undefined name, a
wrong number of arguments, an unknown field of a struct that the body names, a `break` outside a loop, a mismatched `return`.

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

The same holds for a generic method, and for a trait's default body that no impl inherits.

### Values of type `T` in the body

- Parentheses and a dereference keep the type: `(h).z`, `(*p).z`, `rd(*p)` with `p: *T`.
- **An untyped local that is given a value of `T` has `T`'s type in each instance**:
  `fn g<T>(x: T): i64 { var y = x; return y.b; }` works for a struct. The value is `x`, another such local, a `Box<T>`, or a
  generic's call that returns the `T`. `var y = p;` of a `*T`, `x.f` and `x + 1` leave it untyped.
- **A name that hides the parameter is a word**: the `x` of `|x| x.b`, or of `for x in 0..2 { x.b }`, is not the generic's
  `x`, and its field is refused at the definition.

### Generic types in a signature

`fn mk<T>(x: T): Box<T>` returns a `Box<Pt>` from its `Pt` instance, and a `: T` return gives a struct by value where `T` is
one. A plain fn may name an instance, `fn f(r: Box<Pt>): Box<Pt>`. A pointer to one (`: *Box<T>`) and an element of a
multi-value return (`: (T, i64)`) work the same way: `var a, b = mm2<f64>(h);` gives `a` as an f64. As in a `var`, a list of
nothing but `i64` names the base struct.

### Generic structs

```
struct Pair<T> { a: T; b: T; }
struct Box<T>  { value: T; }
fn run(): i64 {
    var p: Pair<i32>;            # its fields are i32
    p.a = 40; p.b = 2;
    return p.a + p.b;            # 42
}
```

- **The instance has the layout of its types**, packed: `Pair<i32>` is 8 bytes, and in a `Box<Point>` the next field stands
  behind the whole `Point`. `Box` alone, and `Box<i64>`, are the struct with every `T` an i64.
- **A literal names its type arguments**: `Box<Point> { p, 5 }`, `Pair<i32> { 40, 2 }`. So does a global:
  `var G: Box<Point> = alloc(16);`.
- **A field may be an instance**: `struct H { a: i64; b: Box<i32>; }`, and `w: Box<T>` inside a generic struct follows its
  `T`. A struct cannot hold itself this way either: hold a pointer, `b: *A`.
- A union takes no type parameters.
- ⚠ A struct with a `#derive(Serialize)` cannot hold an instance inline: no instance has a codec.

### Trait bounds

A type parameter may be bound to one or more traits ([Traits and impl blocks](#traits-and-impl-blocks-670)):

```
trait Show { fn show(self): i64; fn twice(self): i64 { return self.show() * 2; } }
trait Eq   { fn eq(self, o: Pt): i64; }
struct Pt { x; y; }
impl Show for Pt  { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Eq   for Pt  { fn eq(self, o: Pt): i64 { return self.x == o.x; } }
impl Show for i64 { fn show(self): i64 { return self + 1000; } }

fn describe<T: Show>(v: T): i64 { return v.show(); }
fn same<T: Show + Eq>(a: T, b: T): i64 { if (a.eq(b) == 1) { return a.show(); } return 0; }
struct Shown<T: Show> { v: T; n; }

# describe(p) with p: Pt    Pt's show
# describe(5)               needs `impl Show for i64`: 1005
# describe<i32>(7)          is refused: there is no `impl Show for i32`
```

- **A bound is a contract.** On a `v: T`, a `p: *T`, a `var q: T` and the `T` field of a `Box<T>`, `v.m()` must be a method
  of one of the bound's traits. A method that none of them declares, or that two of them declare, is an error at the
  generic's definition, called or not. Where `T` has the method from two traits, the bound's is called. Fields are no part of
  a trait: `v.x` is looked up in each instance. A type parameter with no bound looks a method up in each instance too.
- **`T: A + B`** needs every impl, up to 8 traits for each parameter. A bound names a declared trait and takes no type
  arguments.
- **Every use is checked** at its own type, and refused where the impl is missing, with the `impl` to write: a call,
  `&describe`, a generic struct's instance (`var s: Shown<Pt>;`), an element of a `Vec`. `describe(h)` with an f64 `h` needs
  `impl Show for f64`, and nothing for i64. A local declared `i32` binds `i64`, so `describe(i)` calls i64's.
- **A scalar has impls too**: `impl Show for i64` gives an i64 its `show`.
- **A generic that hands its `T` to a bounded one** has the instances that the other one has.
  `fn o<T>(x: T) { return describe(x); }` without an `impl Show for i64` refuses `o(5)`, and its note names the impl at the
  end of the chain.
- A bounded call is a direct call, as `p.show()` is.

**The length of a chain.** A call that goes through generics, each of which calls the next with its `T`, compiles for about
1,900 of them or more. A longer chain is refused: *nesting too deep (N generic instances, each parsed inside the call that
reaches it, used over 6 MB of the compiler's stack)*.

## Async / Await

A call of an `async fn` does not run its body. It gives a **Future**, and `await` runs the Future and gives its value. The
runtime is `lib/async.cyr`: cooperative, on one thread, waiting on file descriptors and timers.

```
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"

async fn add(a, b): i64 { return a + b; }

fn main(): i64 {
    var f = add(40, 2);        # a Future: the body has not run yet
    return await f;            # 42
}
```

**Turn it on**: the compiler takes `async` and `await` only with `CYRIUS_ASYNC=1` in its environment
(`CYRIUS_ASYNC=1 cyrius build ..`). There is no option for it. Without it they are refused by name.

`await` stands in an expression: `await add(40, 2)`, `total = total + await f`. It is no statement of its own: write
`var r = await f;`.

- **A Future runs once.** The first `await` runs the body and keeps the value; a later one gives the value again and runs
  nothing.
- **A Future is a heap object** `[ &f$impl, argc|256, args.., done, value ]`, so the program includes `lib/alloc.cyr`,
  `lib/fnptr.cyr` and `lib/async.cyr`. Where there is no memory for it the program stops, exit code 70
  ([Closures](#closures)). Compiler and `lib/async.cyr` belong together: use the ones of one release. One that you build by
  hand, `[ fp, argc, args.. ]`, runs at each `await`.
- **`: f64` and `: f32`**: `await half(9)` is a float, and so is the `await` of an untyped `var fu = half(9);`. Kept in an
  `i64`, a field or a `Vec`, its `await` is an untyped word: `var d: f64 = await fu;`. ⚠ Do not keep the Future of an `f32`
  in a variable declared `: f64`, nor the reverse: the store converts the pointer as if it were the float, and it is lost.
- **An `async fn` that awaits nothing** takes up to 8 parameters. A coroutine (below) takes any number.
- `#inline` on an `async fn` has no effect, and warns.

### Coroutines

An `async fn` that has an `await` in its own body is a coroutine: it stops at the `await`, and goes on there the next time it
is forced. It works on x86_64, aarch64 and riscv64, on every system. cx refuses it by name.

- Each force runs it to its next `await`, and answers 0, or to its end, and answers its value. After its end a force gives
  the value again and runs nothing, no `defer` either. A body that runs off its end gives 0.
- Its locals live in a heap object, so they keep their value across an `await`, and so does what an expression had already
  worked out: `b + await f`, `add(1000, await g())`, `store64(p + 8, await g())`.
- **What `await e` gives in a coroutine depends on how `e` is written.** A call of an `async fn` and a bare variable are a
  Future: it is forced until it is done, and `await` gives its value. Anything else, a call of an ordinary fn, a field,
  `vec_get(..)`, is worked out, the coroutine stops once, and `await` gives that value. So bind a Future that you keep
  elsewhere first: `var F = vec_get(futs, i); var v = await F;`. Parentheses change nothing.

### The runtime

```
var rt = async_new();                 # 0 when there is no memory, or no fd left for its epoll set
async_spawn_future(rt, fetch(url));   # a Future as a task
async_run(rt);                        # runs all tasks to their end
```

`task_join(rt, h)` runs until the task `h` is done, and gives its value.

A coroutine that waits for an fd, `await async_wait_fd(rt, fd)` or `async_wait_writable`, sleeps until the fd is ready, while
the others run. One whose `await` waits for no fd stays ready, and goes on at the next step. The forms with a deadline,
`async_wait_fd_ms(rt, fd, ms)`, `async_wait_writable_ms` and `async_wait_rw_ms`, wake when the fd is ready or `ms`
milliseconds have passed, and `async_timed_out(rt)` is 1 when it was the time (6.7.21). They cost no task and no memory, so
an idle timer is the same wait made again with the time that is left.

**`async_relay_once(rt, rfd, wfd, buf, len)`** is one direction of a relay: it reads once from `rfd`, at most `len`, and
writes what it read to `wfd`.

- It answers the count relayed, 0 at the end of the input, or a negative errno: that of the read (`-EAGAIN` when a
  non-blocking `rfd` has nothing) or of the write. Every count is exactly what the source gave up: nothing that was read is
  dropped.
- A non-blocking `wfd` that is full stops it when the source is a file. The file is moved back, and the answer is what `wfd`
  took, or `-EAGAIN` (Windows `-WSAEWOULDBLOCK`, -10035) when it took nothing. Wait for `wfd` with
  `fd_wait_ready(wfd, 1, ms)`, and relay again.
- A pipe, a socket or a terminal cannot be moved back. There it waits until `wfd` takes everything, and the whole thread
  waits with it: bound that with a blocking socket and a send timeout (`sock_set_send_timeout`), whose end is the answer
  (`-EAGAIN`, on Windows `-WSAETIMEDOUT`).
- After a partial write an error is the errno alone: an unknown part of what was read has reached `wfd`.
- One request reads at most 1 GiB, on Windows 16 MiB.

### Other limits

A Future carries one word, and takes each argument as one word. These are refused by name, with what to write instead:

- a generic `async fn`;
- a parameter that is a vector, a tuple, or a struct over 8 bytes by value: take a pointer, `p: *P3`; and a `dyn` anywhere in
  it;
- a return of a struct over 8 bytes, a vector, a tuple or several values, `return h(..);` of a fn that returns
  several included: return a pointer to a struct;
- a `: stack` value: `return Ok(x);`, `return h(..);` of a fn that returns one, and a `?` on one, whose error path would
  return it. (`return None();` is one word and works.) Bind both halves, and return a pointer when the caller needs both:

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

`var r: Res = await fetch(10, 0);` then reads `r.tag` and `r.val`. A callee held in a variable (`return callptr(fp, ..);`) is
not judged.

In a coroutine:

- **A struct of 9 to 16 bytes that a call gives back** cannot be kept: `var p: P2 = mk(k);`, `mk(k).y` and `take(mk(k))` are
  refused. Let the fn return a pointer, or fill the struct field by field. One of 8 bytes or less, or of more than 16, works,
  and so does a call of an ordinary fn that uses such a struct inside.
- **A vector that a call gives back**, and one passed to a fn short enough to be compiled in place, are refused, except on
  Windows. The vector verbs work: `f64v_add(&r, &a, &b, 2)` on the coroutine's own vectors, and with pointers. Fill a vector
  lane by lane (`store64(&v + 8, x)`), or keep it in an array and pass pointers.
- **The bare name of a struct, an array, a `u128` or a slice** where a word is wanted is its first word, as in any fn. (In a
  closure that captured it, it is refused: [Closures](#closures).)

## Global Initializers

Globals may stand among the fns, and every fn sees every global of the leading part of the file:

```
fn get_value() { return global_var; }
var global_var = 42;             # visible to the fn above it
var r = get_value();             # 42
```

A top-level `var` needs a value: write `var x = 0;`. So does one of a struct or vector type; only a fn's frame holds one that
is not set.

### A constant is there from the start; the rest runs in order

**A constant initializer is part of the program's image.** Nothing runs for it, and every read sees it, one in an earlier
initializer too. Constant are:

- an integer, a const, an enum constant, and any expression of them: `42`, `1 << 4`, `-1`, `0`, `A`, `E.A + 1`;
- a float literal, an f64 const and f64 arithmetic of them: `1.5`, `-CF`, `CF * 2.0` (an `f32` global gets it rounded);
- a struct or tuple literal, and a list `{ .. }` of an array, whose every element is constant: `P { 1, 2 }`, `(1, 2)`.

**Everything else is a deferred initializer**: a call, another global, a string literal, a float result that is a NaN,
`var a, b = f();`. It runs once when the program starts, in the order of the source, before the first statement. There is no
limit on their number.

```
const C = 5;
fn setg() { G = 9; return 0; }
var r = setg();        # runs at the start
var G = C;             # 9: G was 5 before setg ran, and nothing stores the 5 again
```

An enum constant that a later global hides is the global: after `enum E { A = 3; } var x = A; var A = 9;`, `x` is 9.

⚠ An integer beside a float is its bits. `var M: f64 = 1.5 + 1;` is 1.5, with the warning *f64 arithmetic with a non-f64
right operand*.

**In an x86 kernel** (`kernel;` or `CYRIUS_KERNEL=1`) the deferred initializers run **after** the top-level program, for its
assembly has to run first. A kernel whose program never returns never runs them. The compiler names each one:

```
# in a `kernel;` build:
fn hostname() { return "agnos"; }
var host = hostname();     # warning: in a kernel build the initializer of 'host' runs after the top-level program: the
                           # program does not see its value, and a kernel that never returns never runs it ...
```

Use a constant, assign it in the program, or write a fn that returns the value. An aarch64 or riscv64 kernel, and an EFI
application with an `efi_main`, run them first and are not warned.

**How many.** A compile holds 262,144 different names (*identifier dedup table full*), and 1,048,576 globals, enum members
and top-level arrays together.

### Declaring a global twice

Before the first top-level statement, where modules declare their globals, a name declared twice is **one global, and the
last definition wins**, as with a fn declared twice:

```
var a = 5;
var b = a;        # b == 7: every read sees the last definition
var a = 7;        # warning: duplicate symbol 'a' redefined with conflicting value (last definition wins)
```

- **A constant that comes last is the value from the start.** An earlier computed initializer still runs, and its result is
  dropped: `var a = f(); var b = a; var a = C;` gives `b == C`.
- **A computed one that comes last runs in its place**: `var a = 5; var b = a; var a = f();` gives `b == 5` and `a == f()`.
- **Lists of one array apply in order**: the later list's elements go over the earlier one's, and the bytes that it does not
  list keep what they had. A list over a scalar constant keeps that constant's other bytes: `var a = 0x0506; var a[1] = {9};`
  is 0x0509.
- **Another type or size is an error** that names the global: `var a = 5;` then `var a: i32 = 7;`, `var q[8];` then
  `var q[16];`, a number then a `bool`.
- **The same value again says nothing**, so two files may declare one global. A different constant warns, 0 and floats
  included. A computed value has nothing to compare, and is silent.
- **An untyped global with a call as its value** (`var g = mk1();`) has the type of its last declaration.
- **A `var` over an enum constant** of its name takes an integer constant alone, and wins for every read: after
  `enum E { K = 5; } var K = 7;` every `K` is 7, and `E.K` is 5.
- **An enum constant and a top-level `const`** of one name: the last definition is the value for every read, above it or
  below it. `E.ZQ` stays the enum's. Another value warns once. (An enum value, a top-level array size and a field's array
  size are read in the order of the source: [Constants](#constants-and-const-fn).)
- **In a `private` file** a `public var x` and a later `var x` are two globals, and the file itself reads the later one.

After the first top-level statement a `var` is a statement. A name declared again there, outside every block, starts a
**new** variable for the code below it; the code above, fns included, keeps the earlier one. A top-level const's name is not
free for it.

### A top-level block scopes its `var`s

A `var` inside a block at top level (the body of an `if`, a loop, a `match` arm, a braced `case` body, a plain `{ }`) belongs
to that block, as in a fn, and ends at its `}`:

```
var limit = 1;
var go = 0;
go = 1;

if (go == 1) {
    var limit = 2;      # another variable, of this block
    var t = 5;
}                       # both end here

syscall(60, limit);     # 1
```

To use a value after the block, declare it before the block and assign it inside. A later use of `t` is an error with a note:

```text
error:<source>:5:13: undefined variable 't' (missing include or enum?)
    syscall(60, t);
                ^
note: 't' was declared inside a top-level block and goes out of scope at its '}'
      (since 6.6.6 a top-level block scopes its `var`s like a fn body does)
      declare it at top level, before the block, to use it after the block
```

**Such a block declares a name once**, as a fn's body does. A second `var` of the name is *duplicate variable*, and so are a
name of a destructure and a `var` in a `for` body over its header's. A block inside may use the name again:

```
var q = 1;
q = 2;
if (q == 2) {
    var y = 7;
    { var y = 3; q = y; }
    q = q + y;            # 10
}
```

A `switch` and an `@unsafe { }` open no scope, in a fn or outside one: what a `case` without braces declares belongs to the
block around it, so two of them cannot declare one name. A `case` body in braces has its own scope.

### `for x in ..` at top level

`for i in a..b { }` and `for x in v { }` work at top level. The loop variable ends with the loop; for a value after it,
assign to a variable that you declared before.

⚠ **A closure made in a top-level loop reads the loop variable's current value**, for a closure at top level captures
nothing. In a fn it keeps the value of its turn:

```
var f0 = 0;
for i in 0..3 { if (i == 0) { f0 = |x| x + i; } }
fncall1(f0, 10);   # 13 at top level: i is 3 by now. In a fn it is 10
```

### The order of diagnostics

Errors and warnings are printed in the order of the source, a note under the line that it belongs to. The compiler reads a
file several times, so it holds them back until the last time. `CYRIUS_DIAG_UNBUFFERED=1` prints each one when it is found:
set it to see how far a compile came that crashes on macOS or Windows.

## String Standard Library

```
include "lib/string.cyr"

strlen(s)              # the length of a NUL-terminated string
streq(a, b)            # 1 when equal, else 0
memeq(a, b, n)         # the same for n bytes
memcpy(dst, src, n)    # copy n bytes (the ranges must not overlap)
memmove(dst, src, n)   # copy n bytes, any overlap (6.7.19)
memset(dst, val, n)    # fill n bytes
memchr(s, c, n)        # where the byte stands in a buffer, -1 when it does not
strchr(s, c)           # where the byte stands in a string, -1 when it does not
print_num(n)           # a decimal on stdout
println(s)             # a string and a newline
```

`memcpy`, `memmove` and `memset` run anywhere, in an aarch64 image with the MMU off or on Device memory too: on aarch64 no
access is wider than its own alignment.

**`println(x)` goes by its argument**: a `Str` to `println_str`, a number to `println_int`. A number is any value that the compiler
knows is an integer or a `bool` (6.8.8; until then only a name declared `i8` .. `u64` and a call declared `: i64`, and every other
spelling crashed):

```
include "lib/string.cyr"

struct Item { n: i64; name; }
const MAX = 5;

fn show(item: *Item, x: i64): i64 {
    for i in 0..2 { println(i); }   # a range's variable
    println(MAX);                   # a const, an enum's constant
    println(item.n);                # a field, a method or a call declared an integer; an i32 element
    println(x + 1);                 # a sum whose operands are all known; -x, a comparison, sizeof(Item)
    println(item.name);             # declared nothing: taken for a string
    return 0;
}
```

⚠ What declares nothing is taken for a string, for it may hold one: an untyped name, field or call, and a sum with one of them
(behind a call declared an integer, `f(x) + u`, it is a number). So is what an operator's function gives, `p - q` of two
structs and `(p + q).y`, whatever that function is declared (`var d: i64 = p - q; println(d);` prints it), a pointer, a tuple's
element (a tuple holds a string as an `i64`), a field declared `T` in a generic struct, `g<i64>(..)` of a fn declared `: T`, the variable of a range between two
addresses (`for p in s..s + 3`), and an element of 8 bytes: an `i64[N]` is how a program keeps a list of strings, for a
`cstring[N]` takes no subscript, so `println(names[i])` prints a string. Write `println_int(x)` for a number there. An `i32`, a
`u8` or a `bool` element is a number, and so is `x: T` in a generic at an `i8`, `i16` or `i32` (6.8.9; it crashed), while at an
`i64` it is taken for a string: `show(a)` with a local `var a: i32` runs at an `i64`, so write `show<i32>(a)`. A string in a field declared `i64` prints as a number: declare that field `cstring`.

A number written out prints too, `println(42)` and `println(0)` (6.8.9; the first was refused, the second crashed). A float is
refused, here and for every `cstring` parameter: `fmt_float(x, 2)` prints one. A fn of your own gets the same treatment when its
first parameter is a `cstring`, it returns `: i64`, and a fn of its name with `_int` behind it is defined: `f(0)` and `f(NUL)` with
`const NUL = 0;` both go to `f_int`. That fn has to take a number: beside `fn parse_int(s: cstring)`, which reads one out of a text,
`parse(0)` and `parse(k)` call `parse` (6.8.9; with an integer k the second called `parse_int`). To hand such an f no string, pass a
name that is declared one: `var s: cstring = 0; f(s);`.
⚠ Through 6.8.8 `f(0)` was that no string, so the compiler warns at a 0 when the body of f asks for it (`s == 0`, `!s`, `if (s)`):
write `f_int(0)` for the number. Where there is no `_int` fn, 0 is the null of a `cstring`, and any other whole number written out
is refused.

## Standard Libraries

The modules that most programs meet. [stdlib-modules.md](../stdlib-modules.md) lists them all, and
[stdlib-reference.md](../stdlib-reference.md) describes their fns.

| Module | What it has |
|---|---|
| `lib/string.cyr` | NUL-terminated strings and memory, above |
| `lib/alloc.cyr` | the bump heap (`alloc`, `alloc_reset`, `alloc_used`), arenas, the allocator vtable, allocation scopes |
| `lib/str.cyr` | the type `Str`: `str_from`, `str_len`, `str_eq`, `str_cat`, `str_sub`, `str_print`, and `str_builder` |
| `lib/vec.cyr` | a growing array: `vec_new`, `vec_push`, `vec_pop`, `vec_get`, `vec_set`, `vec_len`; `vec_with_capacity`, `vec_from_buf`; `vec_try_get` and `vec_try_set` check the index |
| `lib/heap.cyr` | a priority queue, smallest first: `heap_new(cmp, ctx)`, `heap_push`, `heap_pop`, `heap_peek`, `heap_replace_top`; `heap_new_sized` for structs |
| `lib/sort.cyr` | stable sorts: `vec_sort_stable_by(v, cmp)`, `sort_stable_words`, `sort_stable_sized`, `f64_sort_stable` |
| `lib/io.cyr` | files: `file_open`, `file_read`, `file_write`, `file_close`, `file_read_all`, and the portable `x*` set (below) |
| `lib/fmt.cyr` | numbers as text: `fmt_int`, `fmt_hex`, `fmt_hex0x`, `fmt_bool`, `fmt_byte` |
| `lib/float_text.cyr` | the exact text of a float: `fmt_float_fixed(sb, x, 2)`, `fmt_float_exp(sb, x, 3)`; the shortest: `fmt_float_debug`, `fmt_float_display`, `fmt_float_serde`; `fmt_f32_*` |
| `lib/json_why.cyr` | why a [`strict`](#a-reader-that-refuses-what-does-not-fit-strict-689) `#derive` reader refused a document: `JsonWhy`, the `JSON_WHY_*` reasons, `json_why_text(w, sb)` (6.8.9) |
| `lib/args.cyr` | the command line: `args_init`, `argc`, `argv` |
| `lib/chrono.cyr`, `lib/chrono_tz.cyr` | time in UTC; local time: `tz_load`, `tz_offset_at`, `tz_date_at`, `tz_epoch_from_local` |
| `lib/fnptr.cyr` | `fncall0` .. `fncall8` ([Function Pointers](#function-pointers)) |
| `lib/thread.cyr` | threads, mutexes, channels (they block where `CHAN_BLOCKING == 1`) |
| `lib/async.cyr` | the runtime of [Async / Await](#async--await) |
| `lib/freelist.cyr` | an allocator that frees: `fl_alloc`, `fl_free`, `fl_allocator()`. `fork_safe()` is a `sys_fork` after which the child of a program with threads may allocate |
| `lib/math.cyr` | what the float builtins need on some targets ([Math Builtins](#math-builtins)) |
| `lib/protobuf.cyr` | the proto3 wire format, below |
| `lib/bayan.cyr` | data formats and large integers: json, toml, cyml, csv, base64, yaml, markdown, u128, u256 |
| `lib/bayan-pdf.cyr` | PDF, `bayan_pdf_*` |

### The portable `x*` set: use it instead of `sys_*`

`lib/io.cyr` has a wrapper for each file system call that means the same on every target: `xopen`, `xunlink`, `xrmdir`,
`xmkdir`, `xmkdir_p`, `xsymlink`, `xreadlink`, `xlink`, `xfsync`, `xstat`, `xgetdents`, `xlseek`, `xflock`.

⚠ A raw `sys_*` call is not portable. agnos takes the length of each path and has other flags, so a call written for Linux,
`sys_open(path, O_RDONLY, 0)`, puts `O_RDONLY` where the length belongs: nothing stops it, and no file opens. `cyrlint` flags
a raw `sys_open` with literal flags.

- **`xreadlink` answers a negative number for what is no link and for a link that it cannot read.** To ask whether a path is
  a link, use `is_symlink` of `lib/fs.cyr`.
- **`xflock(fd, op)`** locks a whole file, as flock does: `LOCK_SH`, `LOCK_EX` or `LOCK_UN`, with or without `LOCK_NB`. Any
  other `op` is -22, whatever the fd, and changes no lock. Taking the mode that you hold again changes nothing and lets
  nobody in between; changing it lets the old lock go first. On Windows the lock is on one byte far behind the data, so other
  handles still read and write the file, and a lock that is held answers -11 to `LOCK_NB` (Linux -11, macOS -35).
- **`xgetdents(fd, buf, n)`** gives whole records, then -22 when the next one does not fit. On macOS an `n` under 64 is -22,
  and a `/dev` listing with less than 1048 bytes may end early with -22. Windows has no such call and answers -1: use
  `dir_list`.

## Allocators & Arenas

`lib/alloc.cyr` has four layers: the bump heap of the process (`alloc`), **arenas** of your own, an **allocator vtable** for
a library that takes its memory from its caller, and **allocation scopes**, which give a library's `alloc()` another source.

The bump heap starts with the first `alloc`; `alloc_init()` starts it earlier. It grows by chunks of the system's memory, and
`alloc_used()` counts every block. It cannot free one block: only `alloc_reset()` gives everything back.

### `alloc_reset()` invalidates everything

⚠ `alloc_reset()` rewinds the heap, and **every pointer that `alloc` ever gave out is dead**, those that the standard library
gave you included: a `Str`, a `Vec`, a map, an arena, a compiled regular expression, a value that `getenv` returned. The
memory is zeroed and given out again, so an old pointer reads zeros first and another owner's data later. Reset only when
nothing from before it will be read.

What the library keeps for itself lives elsewhere and survives: the environment, the command line, thread-local slots and the
memory of running threads, a library that `dynlib_open` loaded, the text of `/etc/passwd`. (cx and agnos read the environment
and `/etc/passwd` again.)

### Arenas

```
var a = arena_new(65536);              # a fixed size
var b = arena_new_growable(65536);     # takes another chunk when it is full
arena_set_on_full(a, ARENA_FULL_ABORT);

var p = arena_alloc(a, 128);
arena_reset(a);                        # empty again; it keeps its chunks
arena_free(a);
```

`arena_free` ends the arena. Its chunks go, zeroed, to the next arenas of the same capacity, so an arena for each request
costs one chunk in all, and 56 bytes for each handle (96 with an `arena_allocator`). Do not use a pointer into a freed arena.
A negative capacity gives 0, no arena; 0 is a valid one.

| When it is full | |
|---|---|
| `ARENA_FULL_NULL` (0) | `arena_alloc` returns 0. The default |
| `ARENA_FULL_GROW` (1) | another chunk (`arena_new_growable`, `arena_allocator_growable`) |
| `ARENA_FULL_SPILL` (2) | the bump heap serves the request, and a reset does not give it back |
| `ARENA_FULL_ABORT` (3) | the program stops at the allocation, with a line on stderr and exit code 70 |

⚠ A returned 0 looks like a valid `Str`: it goes on until something reads it, and the crash is far from the cause. Test for
it, or use another policy.

**A growing arena keeps its chunks across `arena_reset`**, so a loop comes to rest at the most it ever needed, and then takes
nothing. `arena_capacity_total(a)` is all of them together. A new chunk is the arena's first size, doubled until the request
fits, so the total can be up to about twice what the largest request asks for.

### The allocator vtable

```
var al = arena_allocator(65536);       # or bump_allocator(), arena_allocator_growable(n), fl_allocator()
var p = alloc_via(al, 128);
reset_via(al);
```

`alloc_via`, `realloc_via`, `free_via` and `reset_via` call whatever allocator they are given. The library's fns whose names
end in `_a` take one.

- **`realloc_via` on the bump heap** lets the newest block grow where it stands. Any other block is copied, and the old one
  stays until `alloc_reset()`. So a buffer that doubles with nothing allocated in between costs its last size alone.
- **After a `realloc_via` never use the old pointer.** Of the built-in allocators only `fl_allocator()` frees the block that
  it moved away from; one of your own may too.
- **A `Vec`, a map and a `str_builder` grow by the same rule** and hand the old buffer to `free_via`. So let one container
  take all its memory from one allocator: build it with `vec_new_a(a)` / `map_new_a(a)`, and grow it with the same `a`. A
  pointer to its data dies when it grows. A `str_builder` remembers its allocator. `vec_free_a(a, v)` and `map_free_a(a, m)`
  (6.8.9) give the last two blocks back, and the container is dead after it.
- **A constructor that is refused memory** (`vec_new_a`, `map_new_a`, `str_cat_a`, `str_builder_build_a`, ..) returns 0 and
  gives back what it had. An appender with `_a` (`str_builder_add_a`, `vec_push_a`, ..) returns -1 and changes nothing, where
  the plain one ends the program.

### Allocation scopes: `alloc_push` / `alloc_pop`

A library that calls `alloc()` takes no allocator. A scope gives those calls one (6.7.19):

```
var step = arena_allocator_growable(65536);
while (running) {
    reset_via(step);              # takes back exactly what the last step allocated
    alloc_push(step);             # every alloc() below is served by `step`
    simulate(world);              # library code, containers, str_* ...
    alloc_pop();                  # back to the scope below, at last the bump heap
}
```

- `alloc_push(al)` returns 0. It returns -1 and changes nothing when `al` is 0, when 16 scopes are open, or when **a thread
  has started**: the scope is one word of the process, so with threads nothing is redirected, and an open scope stops
  redirecting.
- `alloc_pop()` returns -1 when none is open. Pop only a push that returned 0.
- `alloc_scope_used()` is what the innermost scope has served. `alloc_used()` does not count it.
- A request that the scope's allocator refuses is `alloc()`'s 0. So a scope also tests how code takes a refusal: push a
  `test_allocator()` after `test_allocator_fail_after(t, n)`, and every request after the n-th is refused. `fl_fail_after(n)`
  does it for `fl_alloc`.

⚠ **What `alloc()` returns inside the scope belongs to the scope's allocator**, and dies at its reset:

- A `Vec`, a map or a `str_builder` made **before** the push that **grows inside** it moves its buffer into the scope. Grow
  what lives long outside, or through an allocator of its own (`vec_push_a(a, ..)`).
- An arena made before the push takes a new chunk from the scope.
- A table that a library builds at its first call is the scope's if that call is inside one. The folded sankoch, sandhi,
  niyama and yantra keep theirs outside. To keep something else, push `default_alloc()`, the bump heap, around that
  allocation.

To look for overruns in a scope, push `poison_allocator_over(<your allocator>)` (*Fuzzing with `--poison`*).

## Protobuf (proto3 wire codec)

`lib/protobuf.cyr` writes and reads the wire format of proto3, field by field. There is no `.proto` compiler. Writing appends
to a `str_builder`; reading walks over a buffer. It has what OTLP, gRPC and proto3 use:

| Wire | Types | Write | Read |
|---|---|---|---|
| 0 VARINT | int32/64, uint32/64, sint (zigzag), bool, enum | `pb_write_int` / `pb_write_bool` / `pb_write_sint` | `pb_read_varint` (+ `pb_unzigzag`) |
| 1 I64 | fixed64, sfixed64, **double** | `pb_write_fixed64` / `pb_write_double` | `pb_read_fixed` / `pb_read_double` |
| 2 LEN | string, bytes, embedded message, packed | `pb_write_string` / `pb_write_bytes` / `pb_write_message` | `pb_read_bytes` |
| 5 I32 | fixed32, sfixed32, **float** | `pb_write_fixed32` / `pb_write_float` | `pb_read_fixed` / `pb_read_float` |

`pb_read_tag` splits a tag into the field's number and its wire type, and `pb_skip` steps over a field that you do not know.
A message inside a message is a field whose bytes are another message (`pb_write_message`). A double and a float are an `f64`
in the program; `pb_write_float` rounds it to 32 bits.

```
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/protobuf.cyr"

# A message: field 1 = 150, field 2 = "hi", field 3 = 3.5
var sb = str_builder_new();
pb_write_int(sb, 1, 150);
pb_write_string(sb, 2, "hi");
pb_write_double(sb, 3, 3.5);
var msg = str_builder_build(sb);          # str_data(msg), str_len(msg): the bytes

# Read field 1
var buf = str_data(msg); var len = str_len(msg);
var field = 0; var wire = 0;
var pos = pb_read_tag(buf, 0, len, &field, &wire);   # field 1, wire 0
var v = 0; pos = pb_read_varint(buf, pos, len, &v);  # v is 150
```

## AGNOS System Libraries

The libraries of AGNOS (agnostik, agnosys, ..) are repositories of their own and not part of `lib/`. A project takes one as a
named dependency ([Build Tool & Dependencies](#build-tool--dependencies)):

```toml
# cyrius.cyml
[deps.agnosys]
path = "../agnosys"
modules = ["src/syscall.cyr"]
```

Each module becomes one file, `lib/agnosys_syscall.cyr`, and the build tool adds its include. A file whose name already
begins with the dependency's name keeps it.

## Where an `asm` Block Finds the Variables

The mnemonics are under [Inline Assembly](#inline-assembly). On x86_64 a fn's parameters and locals stand below `rbp`,
eight bytes each, in the order of their declaration. In an [optimized build](#an-optimized-build) too, for a fn with an
`asm` block keeps its plain code:

```
fn foo(a, b) {         # a at [rbp-0x08], b at [rbp-0x10]
    var x = 1;         # x at [rbp-0x18]
    var y = 2;         # y at [rbp-0x20]
    asm { nop; }       # rax, rcx and the other scratch registers hold whatever the code before left there
}
```

`param_load(rax, 1)` loads a parameter without counting bytes, here `b`. A write to `[rbp-0x08]` changes the parameter `a`.
For memory of its own a block uses a global, or a local that is declared for it.

## Known Limitations

- **The step of a classic `for` is one assignment**, `=` or a compound operator: no call, no `i++`, no list with commas.
- **An exit code is 0 to 255** on Linux and macOS: `syscall(60, 300)` ends with 44.
- **A compile holds 262,144 different names**, and 1,048,576 globals, enum members and top-level arrays together.
- **The names of the builtins and of the statement keywords are reserved**, and so are `sizeof`, `mulh64` and `fncall0` ..
  `fncall8`: see the note on reserved words under *Functions*.
- **A closure takes copies** of the enclosing fn's variables, and one that captures has at most five parameters, three on
  Windows ([Closures](#closures)).

## Gotchas

- **A loop's bound is read again at each turn**: `for (i = 0; i < GLOBAL; ..)` sees a change of `GLOBAL`.
- **An operator on structs passes a struct over 8 bytes by address**, copied on entry when the parameter is by value, and one
  of 8 bytes or less by value.
- **A constructor of a plain `enum` allocates**, one of a `: stack` or a `: union` enum does not
  ([Sum Types & Tagged Unions](#sum-types--tagged-unions)).

## Building

```sh
# A program
cyrius build src/main.cyr build/myapp

# For aarch64 or riscv64 Linux
cyrius build --aarch64 src/main.cyr build/myapp_arm
cyrius build --riscv64 src/main.cyr build/myapp_riscv

# Optimized, for x86_64 Linux, Intel macOS and AGNOS
cyrius build --release src/main.cyr build/myapp

# In a checkout of cyrius: the toolchain from the seed, and all its tests
sh bootstrap/bootstrap.sh
sh scripts/check.sh
```

Windows, AGNOS and riscv64 have sections of their own below. A kernel image is under [Kernel Mode](#kernel-mode).

**A checkout on another machine.** The seed, and everything that is built from it, is an x86_64 Linux program. On a machine
that cannot start one, `bootstrap/bootstrap.sh`, `cyriusly setup` and `scripts/install.sh --refresh-only` say so in one line,
build nothing, and name what works: install a release. They start the seed to find out, so a machine with an x86_64 emulator
is fine. The installed compiler builds the checkout's own compiler for that machine:

```sh
~/.cyrius/bin/cycc < src/main_riscv64.cyr > cycc.new      # on riscv64 Linux; which source is whose: see `self` and `soak` above
```

### An optimized build

`cyrius build --release` (6.8.8) lets the compiler read each function back from the code that it wrote and write it
again as a whole: values stay in registers over calls and loops, a loop tests once a round, and a function has the stack
frame that it needs, or none. Built so, eleven small programs take 0.79 of the cycles that they took with 6.8.7
(geometric mean; the best 0.57, none more than 0.99). The compiler is such a build: it is 27 % smaller than 6.8.7's and
does the same work in 22 % less time. Compiling takes about a tenth longer. The compilers that run on x86_64 Linux and
write for another system are such builds since 6.8.9: a cross build takes a third fewer instructions.

What a program prints, its exit code and its traps are those of the plain build. Four spellings, one precedence, highest
first:

| Rung | Spelling | Off |
|---|---|---|
| argument | `--release` on `cyrius build` | `--no-release` |
| environment | `CYRIUS_RELEASE=1`, read by every compile, `cycc` included | `CYRIUS_RELEASE=0` |
| manifest | `release = true` under `[build]`; `run`, `test`, `bench`, `fuzz` and `check` build so too, and so what is tested is what `build` writes | `release = false` |
| source | a line `#release` in the entry file's leading block, where `#bounds` may stand | |

Unset or empty is no rung, and any other value is refused by name: *CYRIUS_RELEASE must be 0 or 1 (or unset): yes*.
`cyrius build --print-config` shows `build.release` and the rung that it came from.

**Where it acts.** A program for x86_64 Linux, Intel macOS or AGNOS, with `--pie` too. Every other output takes the
switch and is the plain build, without a message: aarch64, riscv64, Windows, UEFI, cx, and what has `kernel;`, `object;`
or `shared;`. So one manifest serves all targets of a project.

**What keeps its plain code** in an optimized build:

- a function with an `asm` block, a `defer`, a `secret var`, a closure or an `await` in it, one that adds, subtracts or
  compares a `u128`, a `#naked` one, and a few very large ones;
- the statements at top level, for they are in no function. A program whose work is a loop at top level gains nothing:
  put the loop into a function and call it.

**What changes for who looks at the machine code:**

- *An `asm` block that changes `rbx` or `r12` to `r15` has to give them back*, as it always had to: a caller keeps
  values in them more often now, so a block that forgets shows.
- *A walk of the stack by `rbp`* (gdb without symbols, a crash handler) misses the caller of each function that has no
  frame. On AGNOS every function has one, for its crash reports walk so.
- *What the language does not define* may come out otherwise: the bytes of a local array that nobody has written, the
  address that a local has, the order of the locals in the frame, and how much stack a call takes. Most functions take
  less, some take more, so a recursion that only just fits a small thread's stack is worth a test.

[A wiped key](#wiping-a-key) is gone by the same rules in both builds.

### Switches for finding a compiler bug

A program that behaves in another way than its source says may be the compiler's fault. These variables of its environment
turn a part of it off. If one of them repairs the program, name it in the bug report:

| Variable | What it does |
|---|---|
| `CYRIUS_REGALLOC_PICKER_CAP=0` | every local stays in memory. A number N lets the first N fns have registers: halve it to find the fn. x86_64, and floats on aarch64 |
| `CYRIUS_REGALLOC_AUTO_CAP=0` | registers only in a fn with `#regalloc`; N as above. x86_64 |
| `CYRIUS_FRAMETRIM=0`, `CYRIUS_RELOADELIM=0` | one small optimisation each. x86_64 |
| `CYRIUS_RELEASE=0` | the plain build, whatever the manifest or the entry file says |
| `CYRIUS_FZ_CAP=N`, `CYRIUS_FZ_FROM=N` | in an optimized build, only the first N functions are written again (the last of them is named), or all but the first N: halve it to find the function. x86_64 |
| `CYRIUS_FZ_OFF=N` | in an optimized build, without a part of it; the parts are numbered at `_fz_knobs` in `src/backend/x86/fixup.cyr` |
| `CYRIUS_FZ=0`, `1`, `2`, `3` | the same pass, for tests, over `CYRIUS_RELEASE`: off; on; on, and says which functions kept their plain code and why; on, and prints the others as it reads them |
| `CYRIUS_REGALLOC_DUMP=1` | prints which local got a register |
| `CYRIUS_SYMS=<file>` | writes the address of each fn: [Crash localization](../development/crash-localization.md) |

### Executable size and W^X

A Linux executable has two segments: the code, which can be read and run, and the data, which can be read and written, at the
next address that is a multiple of 2 MB. `CYRIUS_WX=0` makes it one segment with all three rights.

The data starts in the file at a page of the target, and the bytes in front of it are zeros. On x86_64 and riscv64 a page is
4 KB: `syscall(60, 7);` builds to 4,520 bytes. **On aarch64 it is 64 KB**, so an executable has at least about 64 KB (65,960
for that program; 752 with `CYRIUS_WX=0`), and grows in steps of 64 KB. That keeps code and data apart on kernels with pages
of 4, 16 and 64 KB. To see how much code an aarch64 build gained, read the `FileSiz` of the first `LOAD`
(`readelf -l -W <bin> | grep LOAD`), not the size of the file.

The file holds the globals that have a value, and the strings. Globals that are zero take no room in it: they are in `.bss`,
beside `.data` and `.rodata` in the section table (*Where globals land*, above).

## How a Program Starts: Arguments, Environment, Stack

```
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

The same source works on every target.

- **`args_init()`** reads the command line, whole, whatever its length. It returns the number of bytes on Linux and Windows
  and 0 on macOS, agnos and cx, or a **negative errno** when it cannot be read. So test `< 0`, never `== 0`.
- **`argv(n)`** is 0 for every n that is negative or not below `argc()`, on every target. `while (argv(i) != 0)` and
  `i < argc()` see the same arguments. Both survive `alloc_reset()`.
- **`getenv(name)`** (in `lib/io.cyr`) is a copy of the value on the heap, or 0 when the name is not set. A name that is set
  to nothing gives `""`. The environment is read once, except on Windows, which is asked for each name and so sees a later
  change.
- **`env_block(&len)`** is the whole environment, `NAME=value` entries that each end in a NUL: what you hand to a child.
  Windows has none: it returns 0.
- A **cx** guest has the arguments after the program's name (`cxvm prog.cyx a b`), and none when cxvm reads the program from
  its standard input. Its environment is cxvm's own:
  [the cx guest contract](../platform-status.md#cyrius-x-guest-contract-cxvm).

**On Linux** the arguments, the environment and the auxiliary vector come from the stack that the kernel sets up. So they are
there in a chroot without `/proc`, and with no free file descriptor. The compiler's start-up code stores the stack pointer in
the global `_args_sp0` of `lib/syscalls_linux_common.cyr`, before any initializer runs. ⚠ That name belongs to the library:
do not declare or write it. A `shared;` or `object;` image that a foreign program loads, and a kernel image, have no such
start: they read `/proc/self/cmdline` and `/proc/self/environ`. An `object;` program that cyrld links has it.

**The auxiliary vector.** `auxv_get(tag)` gives one value (AT_PAGESZ 6, AT_HWCAP 16, AT_SECURE 23, ..), 0 for a tag that is
not there, and `dynlib_read_auxv(buf, max)` of `lib/dynlib.cyr` copies the pairs. macOS and Windows have none: 0, and -1.

**A set-id program on Linux** (a setuid or setgid file, or one with file capabilities) gets `/dev/null` on each of the fds 0,
1 and 2 that is closed when it starts, as glibc does it (6.7.22). Without that its first open would get fd 2, and its
diagnostics would go into that file with its rights. When `/dev/null` cannot be opened, it exits with 127. An ordinary start
does nothing of the kind, and macOS gets no such check.

**On an Intel Mac the stack is not aligned at the start.** macOS starts a program with a stack pointer that is a multiple of
16 for some lengths of name, arguments and environment, and not for others. The compiler's start-up code aligns it. In
assembly of your own read the arguments through R15, which holds the original value and is reserved for it, and not through
RSP. A test of the alignment has to try several lengths: one name proves nothing.

## Raw System Call Numbers

⛔ **A raw system call number looks portable and is not**, and the build may not tell you. Every target gives other meanings
to the same number. The compiler takes x86_64 Linux's numbers and translates the ones that it knows for the target. On
aarch64 Linux a number that it does not know goes through as it is, and is another, valid call there: x86_64's 294
(`inotify_init1`) runs `kexec_file_load`.

The rules, in order:

1. **Use the wrapper, or spell the `SYS_*` name** of `lib/syscalls.cyr`. Each target's file defines the name as the right
   number, and the wrapper (`sys_ftruncate`, `sys_sendmsg`, `sys_nanosleep`, ..) also has an answer where the call does not
   exist. For six of x86_64's numbers it is the only way, because aarch64 uses them for calls of its own: 24 (`sched_yield`),
   53 (`socketpair`), 52 (`getpeername`), 21 (`access`), 90 (`chmod`) and 17 (`pread64`).
2. **If you must write a number, write the x86_64 one.** On aarch64 one that is not translated is reported, *raw syscall 294
   is x86_64 `inotify_init1`; on ELF-aarch64 that number is `kexec_file_load`. Use SYS_INOTIFY_INIT1 ..*, if the library has
   a name for it. ⚠ A number with no name there is not reported.
3. **Never write aarch64's own number**, not under `#ifdef CYRIUS_ARCH_AARCH64` either. The translation sees a number, not
   where it came from: a native 9 becomes 222 (mmap). A number in a variable is translated in the same way. The compiler
   warns for a literal and for a constant that is declared in such a region: *raw syscall 9 inside a native-aarch64 region is
   renumbered → 222 (mmap); write 1009 for native lgetxattr*. **Numbers from 1000 are cyrius's own**,
   `1000 + the native number`, for the calls that have no other spelling.
4. **`dup2(fd, fd)` differs on aarch64.** The kernel there has only `dup3`, which refuses two equal fds with -22. `sys_dup2`
   answers as dup2 does on every Linux and macOS; a raw 33 does not. On Windows `sys_dup2` answers -38.
5. **The number is half of it: the struct that the call fills differs too**, in the width of its fields and in where they
   stand. Read a field through the target's own offsets (`STAT_*`, `STATFS_*`), and through an accessor where there is one:
   `statfs_bsize(buf)` and `statfs_frsize(buf)`, for macOS's block size is 32 bits wide.
6. **On macOS a number that is not translated fails**: the process ends with SIGSYS, or the call answers -78 where SIGSYS is
   ignored. The compiler warns: *syscall N not routed by the Mach-O .. translation*. Some numbers need their full list of
   arguments: 228 (the clock) two, 1700 (pthread_create) four. Portable code calls `clock_now_ns()`,
   `sys_clock_monotonic_ns()`, `sleep_ms()`, `thread_create()` and `sys_fork()`. The macOS wrappers keep Linux's contract
   where they can: `sys_clock_gettime` takes Linux's clock ids, and `sys_mknodat(AT_FDCWD, path, S_IFIFO | mode, 0)` makes a
   FIFO and nothing else.
7. **Make an fd non-blocking with `fd_set_nonblocking(fd)`** and undo it with `fd_restore_flags(fd, saved)`; for any other
   fcntl use `sys_fcntl(fd, cmd, arg)`. Linux's bit for it, 2048, is another flag on macOS: the call says yes, and the fd
   still blocks. Send a whole buffer with `sock_send_all(fd, buf, len)`: a plain send may take less.
8. **On riscv64 a number says which table it is from.** Under 1000 it is x86_64's, and is translated; `1000 + N` is riscv64's
   own N. One that has no translation answers -38, and a literal is reported with what to write. The `SYS_*` of the riscv64
   file are `1000 + the kernel's`, except `SYS_RENAMEAT`, `SYS_POLL` and `SYS_EPOLL_WAIT`, which keep x86_64's number, for
   the kernel has another call in their place. ⚠ **Where the kernel reads the number, take the 1000 off.** A seccomp filter
   compares the kernel's own number, so a filter on `SYS_IOCTL` would match nothing there, and allow what it was to refuse:

   ```
   var nr = SYS_IOCTL;
   #ifdef CYRIUS_ARCH_RISCV64
   nr = SYS_IOCTL - 1000;
   #endif
   ```

   The structs are the generic kernel's: `STAT_*` and `epoll_event` as on aarch64, the `O_*` flags as on x86_64 (aarch64's
   `O_DIRECTORY` is `O_DIRECT` here), and `struct sigaction` has no restorer, so its mask stands at +16.

⚠ **Do not define a `SYS_*` name yourself.** The last definition wins, so your number replaces the library's on every target,
also for the library's own calls. The compiler warns: *duplicate symbol 'SYS_READ' redefined with conflicting value*, with a
note on what it means.

A `syscall` takes at most six arguments after the number. A wrapper for a call that the system does not have answers *no such
call* in that system's own number: -78 on macOS, -38 everywhere else.

## Choosing a Target

A program is built for this machine unless you name another target: `cyrius build --riscv64 src/main.cyr build/myapp`.

**One target for a run.** `--win`, `--agnos`, `--aarch64`, `--riscv64` and `--target=<v>` (`js`, `cx` or a bare-metal triple)
name one each. Two of them are refused before anything is compiled:
`error: --win and --aarch64 select two emit targets; pass one`. Two pairs that agree are taken: `--aarch64` with
`--target=aarch64-bare-metal-elf`, and `--riscv64` with either riscv64 bare-metal target.

**A verb compiles for the target that you name, and runs there, or says why not.** `package` is the one exception:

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
error: soak runs what it builds, on this host, and --target=cx builds for another target: run soak without it
error: run: prog.cyx is cx bytecode, and --aarch64 names another target: run it without that
error: fuzz: --poison has no redzones in a cx program (lib/poison.cyr): run fuzz without it, or for this host
```

A name that is no target stops the command, lists the ones there are, and names the option that you probably meant:

```text
error: cyrius build: unknown --target 'aarch64'
  for that target pass --aarch64
  the targets are --aarch64, --riscv64, --win, --agnos, --target=cx, --target=js, --target=x86_64-bare-metal-elf, --target=aarch64-bare-metal-elf, --target=riscv64-bare-metal-elf and --target=riscv64-bare-metal-bin
```

**`--target=cx`** needs `cycc_cx` and `cxvm`. A release has both beside the CLI, and a cyrius checkout builds them on first
use. The bytecode is compiled from what `cyrius build` compiles for this host: the manifest's defines, modules, `[embed]` and
dependencies. cx cannot compile some modules of the library (`tls`, `sigil`, `sandhi`, `ws_server`, `yantra`): a
project whose `[deps] stdlib` names one builds for cx with `--no-deps`, and its source includes what it uses.

### Which compiler writes which format

A compiler takes one output format from its environment. A format that it cannot write, and two at once, are refused before
the compile: exit code 1, no output, one line that names the variable. `=0` names nothing, but for `CYRIUS_TARGET_WIN=0`,
which makes `cycc.exe` write an ELF.

| Compiler | Writes | With this in the environment |
|---|---|---|
| `cycc` on x86_64 Linux | an x86_64 Linux ELF | — |
| | a PE; a UEFI image | `CYRIUS_TARGET_WIN=1`; `CYRIUS_TARGET_EFI=1` |
| | an x86_64 Mach-O | `CYRIUS_MACHO=1` |
| | an agnos ELF; FAE | `CYRIUS_TARGET_AGNOS=1`; and `CYRIUS_FAE=1` too |
| `cycc.exe` | what `cycc` writes, byte for byte | the same, with a PE as the default |
| `cycc_aarch64` | an aarch64 Linux ELF; an arm64 Mach-O | —; `CYRIUS_MACHO_ARM=1` |
| `cycc` on aarch64 Linux, on riscv64 Linux, on a Mac; `cycc_riscv64`; `cycc_cx` | its own format alone | — |

```text
error: CYRIUS_TARGET_WIN=1 and CYRIUS_MACHO=1 select two emit targets; set one
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64.
error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend; this compiler writes riscv64 ELF only. Use cycc_aarch64.
error: CYRIUS_TARGET_WIN=1 and CYRIUS_PIE=1 select two emit targets (PIE names an ELF output; a PE has no position-independent mode); set one
```

⚠ `cyrius build` hands the compiler the shell's environment. A variable of these that is exported for one build stops the
next one: set it for the one command. `--win`, `--agnos` and a bare-metal target beat a format that the shell names.

### Conditional Compilation

The compiler defines one of `CYRIUS_TARGET_LINUX`, `CYRIUS_TARGET_WIN`, `CYRIUS_TARGET_MACOS`, `CYRIUS_TARGET_AGNOS` and
`CYRIUS_TARGET_CX`: the system that the image is for, whichever host compiles it. A UEFI image gets `CYRIUS_TARGET_WIN` and
`CYRIUS_TARGET_EFI`.

```cyrius
#ifdef CYRIUS_TARGET_WIN
    var sep = "\\";
#else
    var sep = "/";
#endif
```

You rarely need it: include `lib/io.cyr`, `lib/args.cyr`, `lib/process.cyr` and `lib/thread.cyr` as everywhere, and each
takes the Windows file it needs (`lib/process_win.cyr`, `lib/fs_win.cyr`, ..) by itself.

## Targeting Windows (PE)

```sh
cyrius build --win src/main.cyr build/myapp.exe
```

The output is a PE32+ program for Windows on x86_64. `--win` works on x86_64 Linux, and on Windows, where it is the default.
The other CLIs refuse it by name: their compilers write no PE. In a script the compiler itself takes the target from its
environment: `CYRIUS_TARGET_WIN=1 cycc < src/main.cyr > build/myapp.exe`.

### Processes

The verbs of `lib/process.cyr` work as on Linux: `run`, `run_capture`, `spawn`, `wait_pid`, `exec_vec`, `exec_capture`,
`exec_capture_status`, `exec_env`, `exec_feed`, `exec_cmd`, and the `_str` forms. What is different:

- **Each argument arrives as one argument, byte for byte.** Windows gives a program one command line, which the library
  writes so that the child splits it back the same way. A `"` in the program's own name is refused, and so is a line over
  32,767 characters.
- ⚠ **`cmd.exe` splits its line in another way**, and `\"` is no escape to it. Hand it a line with `exec_cmd(line)`, or
  arguments without a `"`.
- **Look a bare name up first**: `path_which(name)` finds `<dir>\<name>.exe` in the absolute entries of `PATH`, never a
  `.bat` or a `.cmd`. A bare name in an exec verb is searched for in the program's own directory and the current one before
  `PATH`.

⛔ **A fork path is not dead code on Windows.** `sys_fork`, `sys_execve` and `sys_waitpid` compile and answer -38. A program
that does not test for it takes `pid = -38` for a child, waits for nothing, and reads a status that nobody wrote, which may
look like success. Write an `#ifdef CYRIUS_TARGET_WIN` arm that uses the verbs above.

### Threads

`thread_create(fp, arg)`, `thread_join(h)`, `thread_create_detached(fp, arg)`, `gettid()`, the mutexes (`mutex_new`,
`mutex_lock`, `mutex_trylock`, `mutex_timedlock(m, deadline_ns)`, `mutex_unlock`) and the channels (`chan_new`, `chan_send`,
`chan_recv`, `chan_try_send`, `chan_try_recv`, `chan_close`, `chan_free`) have the same contract as on Linux.

- `thread_join` answers 0 once the thread has ended, and -1 for a handle that cannot be waited on: then the thread may still
  run.
- ⚠ Ask `thread_is_done(h)` before the join. The join closes the handle.
- `chan_free(ch)` releases a channel that no thread uses any more: join its threads first. `alloc_reset()` does not release
  one.

### Files

A path is UTF-8 with `/` or `\`, and is handed to Windows as UTF-16, also over 260 characters. One that Windows cannot store
answers -2 to a lookup and -84 to a create when it is not valid UTF-8, and -36 when it is over 32,767 units.

**A failure is a negative errno, as on Linux.** The library reads Windows' last error and maps it: not found -2, access
denied or a sharing violation -13, a bad handle -9, a name that exists -17, a bad parameter -22, a closed pipe -32, a full
disk -28, another volume -18, a directory that is not empty -39, a loop of links -40. A code with no counterpart is -1. The
end of a file, and a pipe whose writer closed, read 0.

| Call that fails | Linux | Windows |
|---|---|---|
| `file_read`, `file_write`, `sys_close`, `xfsync`, `sys_ftruncate`, `xflock` of an fd that is not open, or negative | -9 | -9 |
| the same with `h + 1` .. `h + 3` beside an open `h` | -9 | -9: a handle is a multiple of 4 |
| `file_open`, `sys_unlink`, `sys_rmdir`, `sys_truncate`, `file_rename` of a path that is missing | -2 | -2 |
| `xsymlink(t, l)` in a missing directory; an empty path or link target | -2 (macOS makes a link with an empty target) | -2 |
| a NULL path | -14 | -14 |
| `sys_mkdir` of a name that exists; `xsymlink(t, l)` over one | -17 | -17 |
| `xsymlink` where Windows' policy forbids it (no Developer Mode, not elevated) | — | -1 |
| `sys_rmdir` of a directory that is not empty | -39 (-66 macOS) | -39 |
| `sys_unlink` of a directory | -21 (-1 macOS) | -21 |
| `sys_unlink` of a link to a directory, a junction too | 0, and the directory stays | 0, and the directory stays |
| `sys_truncate` of a directory; an open of one for writing | -21 | -21 |
| `file_rename` of a directory onto a file; of a file onto a directory | -20; -21 | -20; -21 |
| `file_rename` to another volume | -18 | -18 |
| `file_rename` of a directory onto a directory | 0 when it is empty, else -39 | -13 |
| a path through a loop of links | -40 (-62 macOS) | -40 |
| `xlseek(fd, -1, SEEK_SET)` | -22 | -22 |
| `xlseek` of a pipe or a console | -29 | -29 |
| `sys_ftruncate` of a pipe, `NUL` or a read-only fd | -22 (macOS: 0 for `/dev/null`) | -22, and of an `O_APPEND` fd too |
| `xfsync` of an `O_RDONLY` fd | 0 | -13 |
| `file_open(dir, O_RDONLY, 0)` | an fd | -13: add `O_DIRECTORY` |
| `sys_access(path, mode)` | the permission | whether it exists, whatever the mode |

**An open's flags** mean what they mean on Linux: `O_CREAT`, `O_EXCL`, `O_TRUNC`, `O_APPEND`, `O_NOFOLLOW`, `O_DIRECTORY`.

- `O_CREAT|O_EXCL` on a name that exists is -17, a link that leads nowhere included, and its target is never made.
- `O_NOFOLLOW` on a link or a junction is -40 (macOS -62), and its target is neither opened nor cut. A raw `syscall(2, ..)`
  gives the link's own handle instead.
- `O_DIRECTORY` on a file is -20. A directory with write access, `O_CREAT` or `O_TRUNC` is -21.
- Two small differences: a handle from `O_RDONLY|O_TRUNC` may also be written, and `O_TRUNC|O_APPEND` without `O_CREAT`
  writes at the file's position and not at its end.

**An open file may be renamed, replaced and unlinked**, by another process too, as on Linux: the descriptor keeps the bytes
that it opened. A rename onto a file that is open needs Windows 10 1709 and NTFS; elsewhere, or when another program holds
the file without sharing it, it is -13.

**`xfsync(fd)`** flushes to the disk, and so does `file_write_atomic` before its rename. When the flush fails,
`file_write_atomic` and `file_replace_atomic` keep the old file and return the error; a file system that has no flush does
not stop them.

**The standard streams.** `sys_close(2)` closes the stream, and a later write to fd 2 is -9. A seek on fd 0, 1 or 2 reaches a
redirected file. `xlseek(0, 0, SEEK_CUR) < 0` tells a pipe from a file on every target.

**Directories.** `dir_list(path)`, `is_dir(path)` and `dir_walk(path, results)` of `lib/fs.cyr` work as on Linux. A listing
that fails in the middle is an error and not a short list: `dir_list_checked(path, entries)` returns it, and
`dir_walk_checked` names a directory that it could not open.

```cyrius
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "lib/fs.cyr"

fn main() {
    var dir = str_from("tests");
    var entries = dir_list(dir);
    for (var i = 0; i < vec_len(entries); i += 1) {
        var name: Str = vec_get(entries, i);
        var path: Str = path_join(dir, name);
        if (is_dir(path) == 1) { print("DIR:  ", 6); } else { print("FILE: ", 6); }
        println_str(name);
    }
    return 0;
}
```

### Sockets

`lib/net.cyr` works as on Linux, over Winsock: `tcp_socket`, `udp_socket`, bind, connect, listen, accept, send, receive, the
socket options and the non-blocking forms. A failure is `-WSAGetLastError`, and a call that would block is -11. The raw
`sys_*` socket calls answer -38: use the verbs of `lib/net.cyr`.

### Linux's system files

Windows has no `/etc/passwd`, `/proc` or `/dev`, and a path that begins with `/` starts at the current drive, where any local
user may make a `C:\etc`. So the library never opens such a path on Windows: `pwd_getpwnam`, `grp_getgrnam` and
`shadow_getspnam` answer as for a missing file (`PwdLoadFailed`, ..), and so do the queries of the folded libraries. The
CLI's verbs that need a POSIX shell, `cyrius audit --internal` and `cyrius repl`, say `error: tool not found: /bin/sh`. Keep
to the same rule in your own code.

### Importing from a DLL: `#pe_import`

`#pe_import("<dll>", "<name>")` puts a name into the program's import table. Windows loads the DLL before the first line
runs:

```cyrius
#pe_import("user32.dll", "CharUpperA")
#pe_import("ws2_32.dll", "htons")
```

- The DLL's name is read as Windows reads it: case does not matter, and one with no `.` gets `.dll`. A name imported twice
  from one DLL is one import.
- Refused by name: one name from two DLLs, one that the compiler itself imports from another DLL included; an empty name;
  more than 59 DLLs; and any `#pe_import` in a UEFI image, which imports nothing.
- On every other target the line does nothing. Its `;` is optional.

An import gives the program nothing to call by name. Reach the function through its slot in the import table, or with
`GetProcAddress` (`syscall(0xF014, hmod, name)`, after `syscall(0xF013, 0)` for the module), and call it with `callptr`.
`tests/tcyr/crossos/pe_import_dll_honoured.tcyr` shows both.

**COM.** `callptr(load64(load64(obj) + slot * 8), obj, ..)` calls a method through its table, with Windows' own calling
convention. There is no more support for COM than that: no type libraries, no `IDispatch`.

### System calls on Windows

Windows has no system calls to write by number. The compiler turns a `syscall` with one of Linux's numbers that it knows into
a call of a Windows function: 0 read, 1 write, 2 open, 3 close, 8 seek, 9 mmap, 11 munmap, 35 nanosleep, 60 exit, 74 and 75
flush, 83 mkdir, 87 unlink, 228 the clock (it returns milliseconds). Numbers from 0xF000 are the library's own, for the other
Windows functions that it uses. Every other number answers -38. A number in a variable is looked up at run time in the same
way; the compiler warns where no call with that many arguments exists.

Every `sys_*` wrapper that Linux and macOS have exists on Windows too, so a program that names one compiles. One that Windows
has no call for answers -38 and writes nothing, never 0. `sys_umask` answers 0. `sys_readlink` alone is not defined: use
`xreadlink`.

⚠ When you set a compiler variable in `cmd.exe`, write `set CYRIUS_STATS=1&& cycc.exe ..` with **no space before the `&&`**.
A space becomes part of the value, and the variable is not recognised.

### The Windows ABI and UEFI

A program follows the Microsoft x64 convention: arguments in RCX, RDX, R8, R9 and then on the stack, 32 bytes of shadow space
above them, a result in RAX (two in RDX:RAX), RBX, RBP, RSI, RDI and R12 to R15 kept. RSP is a multiple of 16 **at the
`call`**, so the callee starts with RSP + 8.

**A UEFI image** (`CYRIUS_TARGET_EFI=1`) follows it too, with rules of its own:

- `syscall(60, status)` returns to the firmware with that status, from any depth. The registers that the firmware keeps
  values in are given back to it, also when an assembly block returns by itself.
- **R13 belongs to the exit path**: assembly that changes it breaks the exit. A block that returns to the firmware with its
  own `ret` undoes its own frame and the 8 bytes of the start-up code; `programs/efi_probe.cyr` shows it.
- **It imports nothing**, so every call that Windows' DLLs would serve is refused at its place, the first one by name:

```text
error:<source>:2:9: ProcessPrng (bcryptprimitives.dll): UEFI resolves no DLL imports; this call has no EFI route (CYRIUS_TARGET_EFI=1)
    var r = syscall(0xF01A, &b, 16);
            ^
  note: every syscall the PE backend reroutes to a DLL is refused in a UEFI image; this is the first this compile met
```

Use the firmware's own services instead, through the system table that `efi_main` gets.

## Targeting AGNOS (ring-3 userspace)

AGNOS is an operating system written in Cyrius. `--agnos` builds a program for it on x86_64 Linux:

```sh
cyrius build --agnos src/main.cyr build/myapp
CYRIUS_TARGET_AGNOS=1 cycc < src/main.cyr > build/myapp     # the compiler alone
```

The output is an x86_64 ELF. Its system calls are not Linux's: other numbers, and a length beside each path. The CLIs on
Windows, macOS, aarch64 and riscv64 Linux refuse `--agnos` by name, because their compilers do not write it. They refuse the
bare-metal targets in the same way, but for `--target=aarch64-bare-metal-elf` on aarch64 Linux and riscv64's two on riscv64
Linux:

```text
error: --agnos is not available from the Windows CLI: cycc.exe emits PE only (build agnos / bare-metal images on Linux)
error: --agnos is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build agnos / x86_64 bare-metal images on x86_64 Linux)
```

<a id="fae-agnoss-own-program-format-686"></a>

### FAE, AGNOS's own program format

`--fae` writes the program as **FAE** (Formatted AGNOS Executable, 6.8.6) and not as an ELF: a one-page head with the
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

### Writing a portable program

Use the modules that work everywhere, `lib/io.cyr`, `lib/alloc.cyr`, `lib/args.cyr`, `lib/process.cyr`, `lib/thread.cyr` and
`lib/net.cyr`, and leave the rest to them. Where the difference shows, guard it:

```
include "lib/syscalls.cyr"

fn main() {
    #ifdef CYRIUS_TARGET_AGNOS
        var fd = sys_open("/tmp/file", 9, AO_CREAT | AO_WRONLY);     # the path's length, and agnos's flags
    #else
        var fd = sys_open("/tmp/file", O_CREAT | O_WRONLY, 420);     # the flags, and the mode (0644)
    #endif

    if (is_err(fd)) { return 1; }
    sys_write(fd, "hello\n", 6);
    sys_close(fd);
    return 0;
}
```

(`file_open` of `lib/io.cyr` is one line for both.)

### The system calls

agnos has the calls **#0 to #104 and #106 to #120**; #105 was withdrawn. `lib/syscalls_x86_64_agnos.cyr` has a name, a
wrapper and a comment for each, with the kernel release that brought it. The kernel's own `kernel/core/syscall.cyr` decides
where the two differ. Numbers are only added. An older kernel does not refuse a number that it does not know, so test for the
kernel where the wrapper's comment names one.

```text
SYS_EXIT = 0       (not Linux's 60)
SYS_WRITE = 1
SYS_SPAWN = 3      (an ELF in memory, at most 16 KB; from disk use #43, spawn_path)
SYS_WAITPID = 4    (does not wait: a wait status, -2 while the child lives, -1 when it is not yours)
SYS_READ = 5
SYS_OPEN = 7
SYS_MMAP = 27      (anonymous, in units of 2 MB)
SYS_FORK = 96      (there is no execve: start a program with #43)
```

Beside the kinds of call that Linux has there are some for the screen and the keyboard (#38 to #42), the GPU (#82 to #94),
sound (#64 to #69), disks as blocks (#75 to #80), channels (#97) and the state of the machine (`sys_power_source`,
`sys_console_mode`, `sys_fd_kind`).

- **The registers** are x86_64 Linux's: the number in rax, arguments in rdi, rsi, rdx, r10. A result of 0 or more is success.
  A failed call answers -1 and not an errno; a wrapper that has no call behind it answers -38. `is_err(ret)` tests for both.
- **A path carries its length**: `sys_open(name, namelen, flags)`. `sys_chdir(path)` counts for you, and
  `sys_getcwd(buf, size)` answers the length without the NUL, where Linux counts it.
- **The flags are its own**:

  ```text
  AO_RDONLY = 0x0      AO_CREAT = 0x100      AO_DIRECTORY = 0x800
  AO_WRONLY = 0x1      AO_TRUNC = 0x200      AO_NOFOLLOW = 0x1000   (refuse a final link)
  AO_RDWR = 0x2        AO_APPEND = 0x400     AO_EXCL = 0x2000       (with AO_CREAT: refuse a name that exists)
  AO_MODE = 0x4000     (bits 32 to 63 are the mode of a new file)
  ```

- **A new file's mode** goes through `sys_open_mode(name, namelen, flags, mode)` or `file_open(path, O_CREAT | .., mode)`.
  There is no umask. ext2 and ZFS keep the mode; FAT and exFAT have none.
- **To append**, use `file_append_locked(path, buf, len)`, as on every target. ⚠ `AO_APPEND` needs agnos 1.58.0: an older
  kernel writes from the start of the file and answers the full count. On such a kernel only one process may append to a file
  on FAT or exFAT, and at most up to 4096 bytes, then the call answers -27.

**Waiting.** `fd_wait_ready(fd, want_write, ms)` waits for one fd: a socket, a channel's end, a signalfd, a timerfd, and from
agnos 1.58.0 a pipe's end. It answers -9 for a file and the console, whose reads block, and -38 on a kernel before 1.57.18.
For several, make an epoll set: `sys_epoll_set(epfd, target, events)` adds a target and
`sys_epoll_wait(epfd, events, max, timeout)` waits. A target is an fd of the kinds above, `EP_TCP | id` for a TCP connection
(the kernel's id, not the fd that `tcp_socket` gives), or `EP_KEYS` for the keyboard (1.58.0). Three things differ from
Linux: a record holds the target and not a value of yours, `sys_epoll_ctl`'s operation 2 clears every watch, and a program
makes a new set after `sys_fork`. The console's fd cannot be watched, because its line is put together by the read that asks
for it. Watch the keys, and ask for the line without waiting:

```
sys_epoll_set(ep, EP_KEYS, EPOLLIN);            # -1 on a kernel before 1.58.0
var n = sys_epoll_wait(ep, &recs, 8, 0 - 1);    # a record's target is EP_KEYS when a key was pressed
var got = sys_read_nb(0, &line, 128);           # the line's length once Enter was pressed, -2 or -3 before
```

**Installing a kernel** (1.57.20): `sys_boot_kernel(BKO_INSTALL, fd)` writes the kernel in the open file `fd` to the boot
partition, reads it back, and answers 0 or the negative of a `BKE_*`. The next boot tries it once, and it becomes the default
only if it comes up. `sys_boot_kernel(BKO_STATE, 0)` answers `BKS_*` bits: test a bit and never the whole word. With
`BKS_CAPABLE` clear an install is `-BKE_LOADER`.

```
var st = sys_boot_kernel(BKO_STATE, 0);
if (st >= 0 && (st & BKS_CAPABLE) != 0) {
    var r = sys_boot_kernel(BKO_INSTALL, fd);       # 0, or e.g. 0 - BKE_SPACE
}
```

### What works, and what does not

- **Processes** are started from disk: `run`, `spawn`, `wait_pid`, `exec_vec`, `exec_capture`, `exec_env`, `exec_cmd` and
  `exec_feed` of `lib/process.cyr`. The program's name is an absolute path, for there is no search of `PATH` and no shell:
  `path_which(name)` looks a bare name up. There is a `sys_fork` and no execve. `sys_dup` answers its fd unchanged, so a
  program cannot redirect itself: a child is redirected when it is started (`sys_exec_redirect`).
- **A child's environment** goes through `sys_spawn_path_env(path, len, env, envlen)`: `KEY=VALUE\0..`, at most 1024 bytes
  and 16 entries. ⛔ The kernel takes one that is wrong for *use the default*, and says nothing.
- **Channels** (#97): `sys_chan_mint` makes a pair of ends, `sys_chan_send`, `sys_chan_recv` and `sys_chan_close` use one,
  and `sys_chan_endow(fd)` hands one to the next child; it answers the fd and not 0. Ask `sys_chan_caps` which operations the
  kernel has. They are not the thread channels `chan_send` and `chan_recv`.
- **Threads** (1.58.0) work as on Linux. On an older kernel a thread's body runs inside `thread_create`, and nothing blocks:
  `THREADS_CONCURRENT` and `CHAN_BLOCKING` say which it is. The machine has 48 places for processes and threads together, a
  stack is 512 KB (`THREAD_STACK_SIZE`), and `sys_exit` in any thread ends the process.
- **Sockets**: use `lib/net.cyr`. A server on 127.0.0.1 is reachable from the machine alone, and does not start on a kernel
  before 1.57.7. There are no TCP options: `sys_setsockopt` and `sock_set_nodelay` answer -38. The time limits work:
  `sock_set_recv_timeout`, `sock_set_send_timeout`. `sys_socket` takes TCP over IPv4 alone, and `sys_accept4` does not wait:
  -11 when nobody is there.
- **Names** (6.8.8): `net_resolve_ipv4` and `net_resolve_ipv4_ms` find a host by its name, and so does what calls them,
  `http_get` for one. They ask the nameserver that the kernel has from the DHCP lease, and the first IPv4 one in
  `/etc/resolv.conf` only when the kernel has none. With neither the answer is -1: 127.0.0.1 is not asked. Until 6.8.8 only
  an address, `localhost` and the names in `/etc/hosts` were found. There is no IPv6. `async_resolve` works too, but its
  loop does nothing else while the lookup waits, 4 seconds at most.
- **Datagrams of your own**: `udp_socket` is an error there and `sock_sendto` answers -38. Use `sys_udp_bind`,
  `sys_udp_send`, `sys_udp_recv`, which does not wait, and `sys_udp_unbind`; the machine has 8 places. ⚠ The kernel packs an
  address the other way round than `lib/net.cyr`: 10.0.2.3 is `0x0A000203` in its calls and `0x0302000A` in `sock_connect`.
- **Reads and writes** of an empty or a full pipe wait, as on Linux; `sys_read_nb` and `sys_write_nb` do not.
- **What agnos has no call for** answers -38: `sys_fstat`, `sys_access`, `sys_fchdir`, `sys_ftruncate`, `sys_fcntl`,
  `sys_ioctl`, `sys_ppoll`, the `*at` family. Ask a path with `sys_stat`. `sys_chmod` does nothing and answers 0,
  `sys_getuid` is 0, and `getppid()` of `lib/process.cyr` is 0.
- Programs are static: there is no `dlopen`.
- **The `cyrius` CLI** answers `version` and `help` there, for its other verbs start the compiler with an execve. Use `cycc`
  itself. It reads its options and its environment as everywhere.

## Targeting riscv64 Linux

`cyrius build --riscv64` compiles a program for 64-bit RISC-V Linux on x86_64 Linux. A riscv64 machine has a release of its
own (below), and a program for a machine without Linux is [a riscv64 kernel image](#a-riscv64-kernel-image-684).

```sh
cyrius build --riscv64 src/main.cyr build/myapp     # copy build/myapp to the riscv64 machine and run it there
cyrius run --riscv64 src/main.cyr one two           # build it and run it here, under qemu-riscv64
cyrius test --riscv64                               # every test of the project, the same way
```

`build` needs no emulator. The verbs that run a program (`run`, `test`, `bench`, `fuzz`, `smoke`, `doctest`, `audit`) start
it with `/usr/bin/qemu-riscv64`, or `qemu-riscv64-static` there, from the package `qemu-user`. Without one they fail and say
so:

```text
error: --riscv64 runs the program under qemu-riscv64, and it is not installed (package qemu-user)
```

What every other verb does with a target is the table in [Choosing a Target](#choosing-a-target). The Windows, macOS and
aarch64 Linux CLIs have no compiler for riscv64 and refuse `--riscv64` by name.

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
and riscv64 is one. These are the exceptions:

| A program with | on riscv64 |
|---|---|
| `shared;` | refused: `` error: `shared;` is not supported for riscv64 ELF output `` |
| `object;` | refused, as on aarch64: `unexpected object` |
| `f64_exp`, `f64_exp2`, `f64_ln`, `f64_log2` or `f64_atan`, and no `include "lib/math.cyr"` | refused, naming the include, as on aarch64 |
| one of those five, with the include | the last bit can differ from x86_64's, which computes them on its x87 unit; riscv64 gives aarch64's bits. Both are within 1 ulp. `_f64_exp_polyfill` and its four kin give the same bits on every target ([Math Builtins](#math-builtins)) |
| `lib/dynlib.cyr`, `lib/fdlopen.cyr`, the libssl backend of `lib/tls.cyr` | decline at run time, as on aarch64: they are for x86_64 Linux. The native TLS of `lib/tls.cyr` works |

In code of your own, an architecture ladder needs a riscv64 arm (*End an architecture ladder*, above). A raw system call
number is x86_64's, or 1000 more than riscv64's own ([rule 8](#raw-system-call-numbers)). And a division by zero does not
stop the program: `a / 0` is 0, as on aarch64.

**On a riscv64 machine** (6.8.4) the release installs as on any other Linux, and `cyrius` works with no option:

```sh
curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh
export PATH="$HOME/.cyrius/bin:$PATH"      # or start a new shell
cyrius init hello && cd hello
cyrius build src/main.cyr build/hello      # a riscv64 program
./build/hello
```

The installer needs `curl` and one of `sha256sum`, `shasum` and `gsha256sum`; a git dependency of a project needs `git`. The
first release for riscv64 is 6.8.4, and `install.sh` refuses an older one by name.

`--riscv64` changes nothing there. `--target=cx` and riscv64's own two bare-metal targets build there too; `--aarch64`,
`--win`, `--agnos` and the x86_64 and aarch64 bare-metal targets are refused by name, for the compiler writes riscv64 alone.
In a cyrius checkout of its own version the installed compiler rebuilds itself byte for byte. The command, and what a
checkout cannot do on that machine, are under [Building](#building).

## Position-Independent Executables (PIE)

The kernel may load a position-independent executable at a random address (ASLR). `--pie` makes one on x86_64, aarch64 and
riscv64 Linux:

```sh
cyrius build --pie src/main.cyr build/myapp       # with --aarch64 or --riscv64, that target
CYRIUS_PIE=1 cyrius build src/main.cyr build/myapp
```

The file is an ET_DYN whose addresses begin at 0. No address in its code is absolute, so globals, strings, fn pointers and
calls work wherever it is loaded: `lea [rip+disp32]` on x86_64, an `adrp` pair on aarch64, an `auipc` pair on riscv64. On
aarch64 and riscv64 the code is the same without `--pie`, and the two files differ in their headers alone.

```cyrius
var global_int = 42;
var global_ptr = 0;        # filled with &fn_target at run time

fn fn_target() { return 1; }

fn main() {
    global_ptr = &fn_target;
    var x = global_int;
    var r = callptr(global_ptr);
    return x + r - 1;      # 42 at any address
}
syscall(60, main());
```

- **Without `--pie`** a program has a fixed address. That costs nothing and gains nothing in speed.
- **On Windows** `--pie` is refused by name: a PE moves by its own table. **On macOS** every arm64 program is
  position-independent already, so `--pie` changes nothing there; the x86_64 CLI refuses it.
- **`shared;`** makes a library for `dlopen`, an ET_DYN too, whose fns are in its symbol table (found through `.gnu.hash`).
  Its code is position-independent without an option.
- **`object;`** makes a relocatable `.o` for `ld`, `ld.lld` or, for several cyrius modules, `cyrld`. A fn that the source
  names is a global symbol in it, a `private` one too unless another file of the unit has a fn of that name. What the
  compiler makes for the unit is local, so modules that are linked together may each have closures, `async fn`s and derived
  codecs. A generic that has no i64 instance is the weak symbol `g<T>` ([Generic Functions](#generic-functions)).
- **A kernel image**: on x86_64 `kernel;` with `--pie` gives an ET_DYN whose entry is 0xA8, for a boot loader that moves the
  kernel. On aarch64 and riscv64 it stays an ET_EXEC with its address.

## TypeScript / TSX → JavaScript (`cycc --emit-js`)

The compiler turns a TypeScript or TSX file into JavaScript that a browser runs: it takes the types out and turns JSX into
calls. It does one file at a time. It does not check types and does not bundle.

```sh
cyrius build --target=js app.tsx app.js
cyrius check --target=js app.tsx        # the same verdict, and no file
cycc --emit-js app.tsx                  # the compiler alone: the JavaScript on stdout
```

`cyrius build --target=js` works on Linux and macOS. On Windows it is refused; run `cycc.exe --emit-js app.tsx > app.js`.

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

An enum is written as the object TypeScript builds:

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

A constructor's parameter with `public`, `private`, `protected`, `readonly` or `override` declares a field and sets it:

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

Anything else the front end does not read is refused by the token it stops at: `cannot parse ',' here`,
`expected ';' before 'x'`. These are valid TypeScript, and not read yet:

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

A few of them, and `f<T> / b` alone, end in the lexer, which names the line and a number (`line 1: ts lex error, code 11`).

Also refused by the token, for no JavaScript engine would load them: a reserved word as a variable's name
(`function f(delete)`, and in a class `static`, `let` and the others strict code reserves), a value given to what holds
none (`f() = 1`, `f()++`), a rest parameter that is not the last, `-a ** b`, and an arrow function or a `yield` where an
operand has to stand (`a || () => {}`, `() => {} as T`; put it in parentheses). The emitter does not look for every
such error: `let a, a;` and `get a(b) {}` are written as they stand.

### JSX Lowering

A JSX element becomes a call of a function, `h` unless the environment variable `CYRIUS_JSX_PRAGMA` names another.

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
  return (h("li", { className: "note", "data-id": id }, h("span", null, body)));
}
```

Tag lowering follows TypeScript: a name that begins with a–z or holds a `-` is an element's, a string
(`<div />` → `"div"`, `<my-tag />` → `"my-tag"`), and so is `<svg:a />`; any other name is a value
(`<MyComp />` → `h(MyComp, null)`), and so are a member and `this`, whatever they begin with
(`<menu.Item />` → `h(menu.Item, null)`).

Attributes become the keys of an object, in quotes where the name is no identifier (`className`, `"data-id"`). A value
`{expr}` and a spread `{...obj}` are written as they stand, and a value may be an element (`icon=<b />`). A child `{expr}` is
an argument, and `{...list}` is spread.

A fragment is a call whose tag and props are null: `<>a<b/></>` is `h(null, null, "a", h("b", null))`. With the
built-in `h` that is a `DocumentFragment`: its children, and no element around them. Appended, it
moves its children into the parent and is empty then, so a second append adds nothing; and it has no `remove()`,
`replaceWith()` or `setAttribute()`. A page that wants to move or take out what it shows writes an element there.

Text follows JSX's own rule, so it shows what the source shows:

| Source | Child |
|---|---|
| `<p>Hi {name}</p>`, `<p>{a} {b}</p>` | `"Hi "`, `" "`: on one line every blank is text |
| a line break in the text | the blanks around it go, one space joins the lines, and a line of blanks alone goes |
| `&amp;`, `&copy;`, `&#65;`, `&#x1F600;` | the character: the names of HTML 4 and `&apos;`, and any number |
| `&foo;` | the file is refused: ``the character reference `&foo;` is not supported`` |

An attribute's string has the same character references. It has no escapes (`title="a\n"` holds a
backslash) and may hold a line break. A `&` that begins no reference is itself.

### Standalone Hyperscript Runtime

A file with JSX gets this `h` in front of its own code, so the output runs in a browser as it is:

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

With another function it is left out, and the module imports its own:

```sh
CYRIUS_JSX_PRAGMA=React.createElement cycc --emit-js app.tsx
```

The name may have up to 255 bytes. A longer one is ignored, with a warning.

### ESM Import/Export Pass-Through

Imports and exports are written as they stand, without the names of types:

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

`export type` and `import type` are dropped whole. A specifier marked `type` is dropped alone:
`import { type Config, setup }` gives `import { setup }`, and a list of nothing else gives `import "./config";`. `{ type }`,
`{ type as q }` and `{ type as as }` name a value called `type`. Import attributes (`with { type: "json" }`) stay, on an
import and on a re-export (`export { a } from "m" with { … }`).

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
refused.

### Literals and Layout

Strings, numbers and regular expressions are written as they stand. A template keeps its text, line breaks included, and what
stands in its `${}` is written as any expression is. Everything else is indented by two spaces for each level:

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

### How far to trust it

The emitter takes the source's tokens one by one as it writes, and refuses the file at the first one that is neither a type's
nor written. So nothing is left out in silence. What it writes in another form than the source has, enums, parameter
properties and JSX, that check does not see: tests compare that JavaScript byte for byte, and run it. There are no source
maps.

### Size Limits

Each is refused by name, exit code 1, nothing on stdout:

- the source: 16,777,215 bytes;
- its tokens: 262,143 (`ts lex error, code 2`); names, literals, operators and the like: 87,381
  (`a file with more syntax than the front end's tables hold is not supported`);
- nesting: about 8,000 elements of JSX in one another (`ts lex error, code 21`), some 8,000 brackets or 2,500 templates
  (`syntax nested this deep is not supported`);
- the JavaScript: 1 GiB.

### Which compilers have it

Every compiler but `cycc_cx`: on Linux, macOS and Windows, the cross compilers too, with the same output byte for byte.
`--emit-js` and its relatives `--lex-ts` (tokens alone) and `--parse-ts` (syntax alone) read stdin or the file that is named
after them.

## Example Programs

`programs/` has example programs beside the toolchain's own tools. Some of them:

- **Command line tools**: cat, echo, head, wc, grep, hexdump, tail, tr, uniq, sort, basename, cols, count, toupper, rot13,
  rev, nl, seq, tee, yes, true, false
- **Algorithms**: fizzbuzz, primes, sieve, collatz, ackermann, gcd, brainfuck, life, xor
- **Data structures**: struct_list (a linked list), alloctest (the heap), strtype (`Str`), points (nested structs and typed
  pointers)
- **Close to the machine**: bitfield (page table and descriptor entries), asmtest (assembly mnemonics), kernel_hello (VGA
  text), isr_stub (interrupt handlers), boot_serial and boot_sbi (kernels for x86_64 and riscv64 that
  `scripts/qemu-boot-gate.sh` boots under QEMU), efi_probe (a UEFI application)

The AGNOS kernel is in a repository of its own, `agnos`, and is built with this toolchain.

## Architecture

```text
bootstrap/asm            the seed, 29 KB
  → cybs                 the bootstrap compiler, about 24 KB
    → cycc               the compiler
      → cycc_aarch64     for aarch64 Linux and arm64 macOS
      → cycc_riscv64     for riscv64 Linux
      → cycc_win         the compiler as a Windows program
      → cycc_cx          for cx bytecode, which cxvm runs
```

`cycc` itself writes x86_64 programs for Linux, Windows, macOS, AGNOS and UEFI. The compiler from the inside is in
[architecture/cyrius.md](../architecture/cyrius.md), its size now in [state.md](../development/state.md), and what each
release brought in [completed-phases.md](../development/completed-phases.md).
