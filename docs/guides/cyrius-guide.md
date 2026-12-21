# Cyrius Language Guide

> The complete reference for writing Cyrius programs and kernels.

## Quick Start

```sh
cyrius build hello.cyr build/hello           # Compile (resolves deps from cyrius.cyml)
./build/hello; echo $?                       # Run → 42
```

## Types

The core type is the 64-bit integer (`i64`) — no separate pointer type at
the value level (see ADR-002). Type annotations are optional, and an `i64`
one changes no code — it only marks the name a declared scalar, which forming a
[`dyn`](#trait-objects-dyn-678) from it needs:

```
var x = 42;
var y: i64 = 42;      # Same thing — an i64 annotation is documentation
```

Other annotations do carry meaning: a narrow integer variable (`i8`..`i32`, `u8`..`u32`) is stored
at its width and read sign-extended (`iN`) or zero-extended (`uN`) — a global declared after the first
top-level statement too (6.7.16; a signed one there read zero-extended, `var G: i16 = 0 - 2;` 65534)
(a struct field's widths are in [Field types](#field-types-v6610)), an `f64` / `f32`
makes arithmetic on it float, a `*T` steps `sizeof(T)` and takes `p[i]`,
a `bool` checks every write into it, and a struct type is checked on copies and arguments — see
[Type names](#type-names-6616) and the sections each one points to.

`i64` is the core tenet, not the only type. A deliberate, narrow exception
exists for math hot paths: scalar `f64` floats and the SIMD vector types
(`f64v2` / `f64v4`, `f32v4` / `f32v8`, and the integer vectors), backed by
SSE2 / AVX2 / NEON builtins (`lib/math.cyr`, `lib/simd.cyr`). These are
reinterpreted bit patterns — float ops use explicit `f64_from` / `f64_to`
(and `f32_from` / `f32_to` for 32-bit lanes) conversions, not a full float
type system. See [SIMD Vectors](#simd-vectors) for the full type set,
packed-op builtins, and runtime capability gating.

## Number Literals

Integer literals may be written in three bases. Underscore separators
(`_`) are allowed in any base and are ignored:

```
var dec = 1_000_000;   # decimal
var hex = 0x1ED;        # hexadecimal (0x prefix)        → 493
var oct = 0o755;        # octal (0o prefix, base-8)       → 493
var perms = 0o644;      # common Unix file-mode form      → 420
```

Octal uses digits `0`–`7`; a `8` or `9` ends the literal. (There is no
`0b` binary literal form.) A decimal literal with a fractional part
(`3.14`) is lexed as an `f64` float, and its value is the **correctly rounded** binary64 of
the digits as written (round-half-even, any number of digits, subnormals, +inf past
~1.8e308) — the compiler converts it exactly and emits the bits as one immediate. There is
no exponent form (`1e-9`): spell small constants out (`0.000000001`). A decimal literal that
runs on into one — `1e-14`, `1.5e3`, `2E+3`, `1.e5` — is one error at the literal, `exponent
notation is not supported in literals - write the value positionally (1e-14 is
0.00000000000001)` (through 6.7.19 it was an integer-into-f64 warning and `expected ';', got
identifier 'e'`). A hex `e` digit (`0x1e5`) and a name after a dot (`p.e5`) are untouched.
Until 6.6.10 a literal with more than 18 fraction digits or a digit string ≥ 2^63 was silent
garbage (often negative), and 16–18 digit literals were 1 ulp off on some values.

An integer literal must fit in 64 bits: anything ≥ 2^64 — decimal, hex or octal — is a
compile error (`integer literal does not fit in 64 bits`; until 6.6.10 it wrapped silently).
2^63 … 2^64 − 1 is accepted and reads as the negative i64 with those bits
(`0xFFFFFFFFFFFFFFFF` is -1).

Unary minus flips the **sign bit** of a float the compiler can see is a float: a float
literal, a value typed `f64` / `f32`, or the result of a float-returning builtin — directly
or in parentheses (`-f64_sqrt(v)`, `-(f64_exp(v))`, `-f32_from(v)`, …). So `-1.5` is -1.5,
`-0.0` is negative zero and `-x` negates an `f64` exactly (6.6.8; before it, `-1.0`
evaluated to -4.0 and `-0.0` to +0, silently; the parenthesised builtin form was integer
negation until 6.6.10). A struct or union field declared `f64` / `f32` counts as typed too
(6.6.10 — see [Field types](#field-types-v6610)), and since 6.6.11 so does a `var` with no
annotation that is a pure **copy** of a declared float: `var t = p.y;` (an `f64` field, or a
chain `o.i.x`), `var u = y;` (an `f64` / `f32` local or parameter) and `var g = G;` (a typed
global) type `t`, `u` and `g` the same way, so `t + t` is a float add and `-t` a float
negation. Before 6.6.11 the copy stayed `i64` and `t + t` added the bit patterns. **Since 6.7.23 a copy of a float
ELEMENT is typed too** (the user's decision, 2026-12-18): `var x = a[i];` is an `f64` (or an `f32`) when the element is
one, over an array, a `*T` name, a `*T` field and an array field, in a fn and at top level — through 6.7.22 `x` was an
integer, so `x * 2.0` was integer arithmetic on the element's bits. The same copy may be written `*p` (it is `p[0]`),
end a chain through a call (`f()[i]`, `s.m().y`) or stand in parentheses. Only such a copy counts — a name, a field, an
element or `*p`, no operator — the same rule as `var x = f();` with `fn f(): f64`
(v6.5.21), which types `x` from the declared return, as it does (6.7.9) a whole method call
ending the initialiser: `var a = p.area();`, `w.v.area()`, `p.me().area()`, `mk(1).area()`
with `fn area(self): f64`. A leading `: f64` call types the binding only while the whole
initialiser is still an f64 (6.7.13): `var x = f() * 2.0;` is an f64, `var c = f() < 1.0;` and
`var c = f() > 0.1 && k == 1;` are the integer 0 / 1 a comparison is (through 6.7.12 `c` was typed
f64, so `-c` flipped its sign bit and `0 - c` warned). The leading call may be in parentheses (6.7.14):
`var x = (f()) * 2.0;` is an f64 and `var c = (f()) < 1.0;` an integer, as without them (`x` was an untyped
word holding the product's bits). An untyped GLOBAL takes the same type at top level — after the first statement, and
in the declaration zone above it, whose initialiser is read from its tokens at the end of pass 1 so that every fn body
and later global sees it (6.7.16, the user's decision D98, 2026-10-20: `var Y = mkf(1.5);` was an untyped word at top
level, so `Y * 2.0` warned and computed on the bits) — and a zone destructure binds its `f64` elements as a fn's
does: `var ZA, ZB = mm3(1.5);` with `fn mm3(x: f64): (f64, i64)`, a generic's `(V, i64)` at V = f64, a method's.
It does NOT cover an **untyped**
variable, an untyped field holding float bits, or an untyped expression (`-(a + b)` over
untyped vars, `var z = 0.0;`, `var t = p.y * 2.0;`) — those are `i64` as far as the compiler
knows, and `-v` is integer negation of the bits. Negate them with `f64_neg(v)`, or declare
the variable `: f64`. Since 6.6.10 an untyped variable initialised from a float (`var c = 1.5;`,
`var z = 0.0;`, `var x = f64_sqrt(u);`, or a copy of such a variable) WARNS when negated:
`unary minus on an untyped variable holding a float is integer negation (declare it f64)`
(`.. (declare it f32)` for one that holds an `f32`, 6.7.23).
`-c` of 1.5 is -3.0, `-z` of 0.0 is +0 and `-n` of -2.5 is 1.75. A closure's capture of such a variable warns
too (`var c = 1.5;` then `|z| -c`, in a nested closure as well; through 6.7.18 it was silent). Since 6.6.11 every plain
assignment re-judges it: `var g = 0; g = 1.5; -g` warns and `var h = 1.5; h = 7; -h` does not
(a compound assignment such as `h += 1` leaves the judgement as it was). The judgement is not
flow-sensitive: it is whatever the last assignment the compiler READ said — source order
inside a fn, and for a global, source order across fns — not what happens to run last.

**Float builtin results in arithmetic (6.6.10).** The result of a float-returning builtin
(`f64_sqrt`, `f64_add`, `f64_sin`, `f64_exp`, `f32_from`, … — every `f64_*` / `f32_*` that
returns a float) is a float operand of `+ - * /`, on either side, directly, in parentheses
or after unary minus: `f64_sqrt(u) * 2.0`, `f64_sin(z) - f64_cos(z)`, `2.0 * f64_sqrt(u)`,
`f64_mul(u, v) / v` and `-f64_sqrt(u) * 2.0` are all float arithmetic now, whatever the
builtin's arguments were typed. Until 6.6.10 they were INTEGER operations over the bit
patterns — `f64_sqrt(u) * f64_sqrt(u)` was 0 and `f64_sin(0) - f64_cos(0)` -4.0 — and the
answer depended on the ORDER of the arguments (`f64_add(p, u)` took the last argument's
type). The result is still not a typed *value*: it keeps the type its LAST argument left only
when that is the builtin's own float type. So, as a comparison's left operand (a comparison is
typed by its left operand), a float builtin's result is an IEEE compare only when its last
argument is a float of the builtin's result type — a typed one or a float literal:
`f64_floor(w) < e` with `w: f64`, `f64_neg(a) < f64_neg(b)` with `a, b: f64`,
`f64_neg(1.0) < f64_neg(2.0)` — and always for `f64_from` and `f32_to`. Otherwise it compares
the bit patterns as integers: with untyped `z`, `a` and `b`, `f64_neg(z) == z` is 0 for z = 0.0
and `f64_neg(a) < f64_neg(b)` is wrong for negative values, and `f32_from(c) < x` (`x: f32`) is
always an integer compare (`f32_from(0.5) < x` is 1 for x = -1.0). Bind the result to a `: f64`
or `: f32` local first (`var n: f64 = f64_neg(z);`), or compare with `f64_lt` / `f64_gt` /
`f64_eq` / `f64_le` / `f64_ge`. (Through 6.7.19 this note said every such compare was an integer
one, which a typed argument's is not; tests/tcyr/crossos/f64_builtin_result_typing.tcyr pins both
halves.) Likewise `var x = f64_sqrt(u);` declares an untyped `x` (declare it `: f64` to make
later arithmetic on it float). Code that wants the integer ulp distance of two results goes
through an untyped variable first: `var a = f64_atan(x); d = a - b;`.

An integer CONSTANT stored into an `f64` / `f32` slot keeps its integer bits — `var t: f64 =
1;`, `t = 1;`, `p.x = 1;` (an `f64` field) and `P { 1, 2 }` store `0x1`, a subnormal — and
since 6.6.10 each WARNS: `an integer stored into an f64/f32 slot keeps its integer bits`. An
ARGUMENT for an `f64` / `f32` parameter is such a slot too (6.7.11): `f(3)`, `p.m(3)`, `return
f(3);`, a call to a fn defined below, an `#inline` fn and an operator fn's right operand (`p + 3`
into `fn P_add(a: P, b: f64)`) warn the same way, and still pass `0x3` (through 6.7.10 silently).
And so is a float builtin's argument (6.7.23): `f64_sqrt(4)` takes the root of 4's bits, 2^-536, and warns the same way
(not `f64_from(7)`, whose parameter is an integer, nor `f32_to`, which takes a binary32 pattern).
So does a returned value (6.7.23): `return 1;` from a `: f64` or `: f32` fn, and such an element of `return (a, b);` or
`ret2(a, b)` in a `(f64, i64)` fn, hand back the integer's bits, silently through 6.7.22.
Write `1.0`, or `f64_from(n)` for a runtime integer. `0` is exempt (its bits are 0.0), and
so is a hex bit pattern at or above 2^52 (`0x3FF0000000000000` is 1.0 on purpose), one with the sign bit set included
(`0xFFF8000000000000`, a negative NaN, warned through 6.7.22); a runtime
untyped value (`var x: f64 = load64(p);`) is the legal boxed-float idiom and is not judged.
An `f32` slot reads only the low 32 bits, so it judges binary32's own patterns (6.7.21): an
infinity or NaN pattern (`0x7F800000`, `0x7FC00000`, `0xFF800000` — no float literal spells
one; `lib/math.cyr`'s `F32_NAN` is written so) is exempt, and every other nonzero integer
constant warns, one at or above 2^52 included — `var x: f32 = 0x3FF0000000000000;` stores bits
that read 0.0, and through 6.7.20 it was silent there, in every slot above and in an `f32[N]`
list element. A finite f32 pattern in hex (`0x3F800000`) still warns: write `1.0`.

**An f64 value initializing an `f32` rounds to f32 (6.7.6).** `var x: f32 = 1.5;` — a local, a
global (before or after the first top-level statement) or a `for` init — stores 1.5 rounded to the
nearest `f32`, ties to even: what `f32_from(1.5)` gives, and what an `f32[N]` list element takes.
The value is an f64 when the compiler sees one: a float literal, f64 const arithmetic, an `f64`
variable, field or `: f64` fn, or a float builtin's result. An `f32` value is stored as it is, an
integer constant keeps its bits (with the warning above) and an untyped word (`load32(p)`) is the
boxed idiom, not converted. Until 6.7.6 the initializer stored the f64 bits, so `x` read as 0.0,
silently. **Every other write into an `f32` rounds the same way (6.7.6)**: an assignment `x = 1.5`
(a local or a global, a statement or a classic-`for` step), a field store `p.x = 1.5` (through a
`*T` too), a struct-literal field `P { 1.5 }` and an argument to an `f32` parameter (`f(1.5)`, a
method, a fn defined below the call, and the right operand of an operator overload: `r + 1.5` with
`fn R_add(self, b: f32)`). Each stored the f64 bits as well.

**A decimal literal stored into an `f32` is the `f32` nearest that decimal (6.7.23, the user's decision, 2026-12-19)**,
rounded once, in every slot above, in an `f32[N]` list, a `return` and a parameter default: `var x: f32 =
1.0000000596046448;` is `0x3F800001`. Through 6.7.22 the literal was first rounded to an f64, which here lies exactly
halfway between two f32s, and the second rounding went to the even one, `0x3F800000`. Only such a literal changes; `0.1`
and `0.99` keep their bits. It may be negated, in parentheses, the name of an f64 `const` that is one literal, or a
branch of an if-expression. Arithmetic is an f64 (`0.1 * 0.1`), rounded once from its result, and `f32_from(v)` rounds
the f64 it is given, whatever digits that came from.

**An `f32` value stored into an `f64` is widened exactly (6.7.23, the user's decision, 2026-12-19)**, at every place
the other direction rounds: `var e: f64 = x;` with `x: f32`, `e = x`, a field, an element, `*p = x` through a `*f64`, a
struct or tuple literal, an argument (a method's, an operator's right operand, a default beside it), `return x;` and
`return (x, 7);` from a fn that returns an `f64` there. A float builtin's binary64 argument is one as well: `f64_sqrt(x)`
is the root of x. Nothing is lost, so nothing warns. Through 6.7.22 each stored x's 32 bits in the low word: 0.5 became
about 5.2e-315, in silence. `var n: i64 = x;` and an untyped word still take the bits. `f32_to` rounds a typed `f64`
into its `f32` parameter, so a value kept in an `f64` variable reads back unchanged. An operator does not widen:
`d + x` with `d: f64` mixes the two and warns — write `d + f32_to(x)`.

**`f32` is a return type everywhere `f64` is (6.7.23, the user's decision, 2026-12-19):** `fn half(x: f32): f32` — a fn,
a method, a trait member, an element of `: (f32, i64)`, a `const fn`. The call is an `f32`: `half(x) * x` is
single-precision arithmetic and `var r = half(x);` declares an f32, at top level too. `return 1.5;` and `return d;` of an
`f64` round, and a `: f64` fn's `return half(x);` widens. The value travels in an f64's return register (`xmm0` on the x86
family, `x0` on aarch64, which is not the C ABI's `s0`). Through 6.7.22 `: f32` was refused, and `: (f32, i64)` handed its
first value back as an untyped word, so `a * a` on it was integer arithmetic. `a, b = f();` takes an `f32` variable as a
target, as it takes an `f64` one.

**A float literal beside an `f32` is an `f32` (6.7.23, the user's decision, 2026-12-19).** With `x: f32`, `x * 2.0`,
`2.0 * x`, `x < 0.5` and `0.5 < x` are f32 operations on the literal rounded to the nearest `f32`, on either side of
`+ - * /` and of a comparison, and so is `x *= 2.0` (`+= -= *= /=` on a variable, a field, an element or through a
`*f32`, and a `for` step). The literal may be negated, in parentheses or the name of an `f64` `const`: `x - -0.5`,
`(2.0) * x`, `x * K`. Through 6.7.22 each read the literal's low 32 bits, so `x * 2.0` was 0 under a warning and
`x < 0.5` compared `x` with 0.0 in silence. Only ONE literal is converted: arithmetic on literals alone is an `f64`, so
`x * (0.5 + 0.25)` still mixes the two and warns — name it (`const C = 0.5 + 0.25;`, then `x * C`). An `f64` variable
beside an `f32` is not converted either (the next paragraph): write `x * f32_from(d)`.

⚠ Binary operators are typed by their LEFT operand. `0 - 1.5` is an INTEGER subtraction
of 1.5's bit pattern (it is -3.0), and `2 * x` with `x: f64` multiplies x's bits. Write
the left operand as a float — `0.0 - x`, `2.0 * x`, or just `-x`. Both directions warn:
an f64 left with a non-f64 right (`f64 arithmetic with a non-f64 right operand`) and,
since 6.6.8, an integer left with an f64 right (`integer arithmetic with an f64 right
operand`). An **f32** left takes the LOW 32 BITS of its right operand, so an `f64` variable
or an integer there is reinterpreted, not converted — with `x: f32` and `d: f64` holding 2.0, `x * d` is 0.
Since 6.6.11 it warns too (`f32 arithmetic with a non-f32 right operand`);
write `x * f32_from(d)`. Since 6.7.23 every other mix with an `f32` warns as well, naming the two types: an f32 on the
right of an integer (`0 - x`, `n * x`, `n += x`: `integer arithmetic with an f32 right operand`) or of an `f64` (`d + x`:
`f64 arithmetic with an f32 right operand`), and a comparison either way round (`x < 1`, `n < x`: `comparison mixes f32
and integer operands`; `x < d`, `d < x`: `comparison mixes f64 and f32 operands`, where `d < x` said "integer"). `x < 0`
is exact and silent. `%` and `%=` have no float form: with a float operand they give the integer remainder of the bits
(`7.5 % 2.0` is not 1.5) and since 6.7.23 they warn, naming `f64_fmod` / `f32_fmod` (`lib/math.cyr`). They are warnings, not errors (ADR-002: the untyped `i64`-boxed
float idiom stays legal); `CYRIUS_TYPE_CHECK=0` silences them. One integer + f64 mix warns once,
however far its result is carried (6.7.11): `x = x + (x + 1.5)`, `2 * (x + 1.5)` and `x += x + 1.5`
warned twice, `x - (x * (x + 1.5))` three times — the mix's result keeps the f64 type, so each
enclosing integer operator saw an f64 right operand again. Two mixes still warn twice, and `x + 1.5
+ 2` still warns kind 1 for the `+ 2`.
A comparison, an `&&` / `||` link and `& | ^ % << >> >>>` give an INTEGER whatever their right
operand (6.7.13; `& | ^ % << >> >>>` the user's decision D12, 2026-10-15): with `n` an integer and `x:
f64`, `(n < x) * 3` is 3 (the comparison still warns `comparison mixes f64 and integer operands`),
and `(n & x) * 3` multiplies integers. Through 6.7.12 the result kept the f64 type of its right operand,
so the next operator took the f64 arm (`(n < x) * 3` was 0, with a kind-1 warning naming the wrong mix).
So do the saturating / checked `+| +? -| -? *| *?` (6.7.16, the user's decision D104, 2026-10-20): `(n +| x) * 3`
multiplies integers and `(n +| x) < 3` compares them, with no warning. Through 6.7.15 their result kept an f64 right
operand's type, so `* 3` took the f64 arm (*f64 arithmetic with a non-f64 right operand*). An operand's own mix still
warns (`n +| x * 3`: the `x * 3`). Only `+ - * /` keep an f64 right operand's type (they have f64 forms).

**A truth test of a float tests its bits.** A bare condition (`if (x)`, `elif`, `while`, `do .. while`, a `for`
condition, an if-expression's condition), an operand of `&&` / `||` and `!x` test the value's 64-bit word for zero,
not the number: `-0.0` (`0x8000000000000000`) is true and `!(-0.0)` is 0, where `x != 0.0` says both zeros are zero
(an `f32`'s whole 8-byte slot is tested, not its binary32). Since 6.7.20 each warns when the value tested is a float —
a typed `f64` / `f32` (a variable, parameter, field, global or `: f64` call), an expression of one (`if (a * b)`,
`while (a - b)`, `n > 0 && -x`, `d * e || n`) or a float builtin's result: `a truth test of a float tests its bits
(-0.0 is true) - compare with 0.0`. The value is unchanged; write `x != 0.0` (`x == 0.0` for `!x`). A comparison's
result is an integer, so `x != 0.0` and `a * b == f32_from(0.0)` are silent, as are integer, `bool` and `u128`
tests; `CYRIUS_TYPE_CHECK=0` silences it with the other float warnings.

**Compound assignment on a float (6.6.11).** `x += y`, `-=`, `*=` and `/=` on an `f64` /
`f32` variable are float operations — for a local, a **global**, a top-level statement and a
`for` step alike — and the right operand is checked exactly as in `x = x + y` (`t += 1` on
an `f64` warns: 1's bits are a subnormal, write `t += 1.0`). Until 6.6.11 only a local got
the float arithmetic: `G += 1.0` on an `f64` global added the two bit patterns as integers,
and `for (var x: f64 = 0.0; x < 1.0; x += 0.25)` ran twice instead of four times, silently.
`%=`, `&=`, `|=`, `^=`, `<<=`, `>>=` and `>>>=` are integer operations on any variable. On an
INTEGER place, `x += 1.5` (and `-=`, `*=`, `/=`, on a variable, a field, an element or `*p`) warns
`integer arithmetic with an f64 right operand`, as `x = x + 1.5` does (6.7.7). A
`for` step accepts all eleven compound operators (it used to accept five; `>>>=` since 6.7.5).
Since 6.7.5 the same float rules hold on an `f64` / `f32` **field** (`p.x *= 2.0`) — see
[Compound assignment](#compound-assignment-every-lvalue-675).

## Variables

```
var x = 10;            # Global or local (context-dependent)
var buf[256];          # Bare array — see byte-vs-slot note below
var slots: i64[256];   # Element-typed array — 256 i64 SLOTS (2048 bytes), anywhere
slots[3] = 7;          # Subscript: an element-typed array, a *T or a slice (see Subscripts)
x = x + 1;             # Reassignment
```

### Type names (6.6.16)

Every place that names a type — a `var` annotation (local or global), `*T`, `[T]` /
`slice<T>`, a parameter, a return type, a multi-value return element, a struct field, an
array element, `sizeof(T)` and `#assert sizeof(T)` — reads it from one vocabulary, and
matches the **whole** name:

| Name | `sizeof` | Notes |
|------|----------|-------|
| `i8` `i16` `i32` `i64` | 1 / 2 / 4 / 8 | |
| `u8` `u16` `u32` `u64` | 1 / 2 / 4 / 8 | |
| `u128` | 16 | |
| `f32` / `f64` | 4 / 8 | |
| `bool`, `cstring`, `Result`, `Option`, `Tagged`, an enum | 8 | an enum may be declared on either side |
| `Vec` / `Vec<T>` | 8 | a `vec_new()` handle, as a struct field has always taken it; `T` is read (6.7.11, below) |
| a vector type (`f64v2` … `u64v2`, `f64v4`, `f32v8`) | 16 / 32 | |
| a struct or union (`Pt`) | its size | a struct **named** like a scalar (`u8pair`) is the struct |
| a type parameter in scope (`T`) | its argument's size | the `i64` base: 8 |
| a tuple `(i64, f64)` (6.7.7) | — | 8 bytes per element; only a `var`, a parameter, a struct field and a multi-value return take it (`sizeof((..))` is refused) — see [Tuples](#tuples) |
| `dyn Tr` (6.7.8) | — | two opaque words (16 bytes), wherever a struct type goes after a `:`; `sizeof(dyn Tr)` is refused — see [Trait objects](#trait-objects-dyn-678) |
| a pointer `*T`, `**T`, `*fn( .. )`, a bare `*fn` | 8 | `sizeof(*i64)`, `sizeof(**Pt)`, `sizeof(*Box<i64>)`, `sizeof(*fn(i64): i64)` — in an expression, a const context and `#assert` — whatever T is; T is read as its position reads it (`sizeof(*Nope)` is *unknown type 'Nope' in sizeof*). 6.7.17, the user's D94; through 6.7.16 *expected identifier, got '*'* |

`var a: T[N]` reserves exactly `N * sizeof(T)`. Inside a generic fn's instance a type
parameter IS its argument: in `g<f64>`, `var y: T` and a parameter `x: T` are `f64`s (their `+`
is a float add; the parameter still arrives in an integer register, as a non-generic `x: f64`
does), a `: T` return is an `f64` return, typed `f64` at every call (6.7.9), and `var a: T[N]`
holds `f64`s; in `g<f32>` (6.7.21) they are `f32`s — single-precision arithmetic, `var a: T[N]` holds
4-byte `f32`s, and a `: T` return carries binary32 typed `f32` at every call, as a fn declared
`: f32` returns (6.7.23); in `g<i8>`, `var y: T` sign-extends like any `i8`. (Before
6.6.16 `T = f64` made a 9-byte untyped word and `T = i8` / `i16` / `i32` loaded
zero-extended; before 6.6.17 an instance INLINED at a call inside a fn — a one-statement
body such as `return sizeof(T);` or a generic forwarding its `T` — still ran as the `i64` base,
and a parameter `x: T` at `f64` was an untyped word, as was any inlined `x: f64`.)

A name that is not a type is a compile error that names it — `unknown type 'Nope' for
variable 'a'`, `... for parameter 'x'`, `... as a fn return type`, `... in sizeof` — and a
name that only *starts* like one gets a hint (`'i8x' is not 'i8' - a type name must match
whole`). A type with no place at a site is refused once, its `<..>` with it
(`fn f(): Vec<i64>` is one error). The variable or parameter whose annotation was refused adds no error of its own (6.7.15): its
`.field` reads, field stores and `.m()` calls are the annotation's one error (`var x: Foo = 5; return x.a;`, `fn f(q:
*Foo) { return q.a; }` — through 6.7.14 each use was also *no struct type in scope for 'x'*). Only that variable: a
same-named one declared in a nested or a sibling block is another variable, and its own errors are reported (6.7.16;
through 6.7.15 the inner `x` of `var x: Foo = 5; if (1) { var x = 7; return x.a; }` said nothing). The same for an
untyped variable whose initializer was refused when that initializer is what would type it (6.7.17) — a name, a call,
a field, a method call or a subscript, inside any parentheses, and a copy of such a variable: `var y = QQ; return
y.a;` is QQ's one error, as is the declaration zone's `var y = mkw().p;` ("needs storage in a fn's frame") at `y.a`,
in a fn body compiled before the zone's initializers too (through 6.7.16 each use added *no struct type in scope for
'y'*). An operator's value is an integer — `var y = QQ + 1; return y.a;` reports `y.a` too — and so is one whole call
of a non-generic fn whose declared return types the variable, whatever its arguments (`var y = foo(QQ);`). A top-level `var P:
*Foo` global's uses too (6.7.16; through 6.7.15 they added an error naming a struct it never had, or read the program's
first struct), and a `*T` global whose `T` is no struct — `var x: *i64 = &g;` — takes no `.field`, as a local does: *no
struct type in scope for 'x'* (it compiled and read through the first struct). Nor does a scalar global (6.7.16, the
user's D68, 2026-10-20): `var g: i32 = 5;` then `g.d`, `g.d = 9;` or `g.m()` — any `i8`..`u64`, `f64` or `f32` global —
is the local's one error, *no struct type in scope for 'g'; a '.field' access needs its struct declaration*. Through
6.7.15 an `i8`..`u32` global's `.field` compiled and went through whichever struct was declared at the number of its
byte width (`g.d` on an `i32` read the 4th struct's `d`), and an `f64` / `f32` global's crashed the compiler. Before 6.6.16 most sites matched a prefix
(`var a: i8x = 300` was an `i8` and read 44, `var p: u8pair;` was a `u8`)
and read any other name as a silent `i64`; `sizeof(f64)`, `sizeof(u8)` and `sizeof(bool)`
did not compile. A parameter still takes `Str`, `cstring`, `Result`, `Option` and `Tagged`
by name, without their `include`. A program's own `struct Result` / `Option` / `Tagged` is a plain
struct, passed by value as any other (6.7.14: as a parameter it was read as the stdlib's one-word
handle, so the caller pushed its first field and the callee faulted), and so is a struct named like a vector
type (6.7.14, D41 — see [SIMD Vectors](#simd-vectors)); `Str` stays a handle by name. A return type is a struct, `i8`..`i64`, `f64`, `f32` (6.7.23), `bool`
(6.7.3), a vector type, `Result`, `Option`, `Tagged`, `cstring`, a pointer `*T` (6.6.17), a
multi-value `(T1, T2)` / `(T1, T2, T3)` (see [Multi-Return](#multi-return)), `dyn Tr` (6.7.8) or
a generic fn's first or second type parameter — `fn f(): u8`, `: u64` and an enum are
refused by name (`type 'u8' cannot be a fn return type`; return an `i64`), with a note that lists
this whole set (6.7.11; it used to leave out `bool`, the multi-value form, `dyn` and `T`).
`cyrius lint` (`--syntax-only`) resolves no type names, so it never reports these. A fn-pointer type is a
parameter type, not a return type: `fn h(): *fn(i64): i64`, `: **fn( .. )`, a bare `: *fn` and a multi-value
element `(*fn(i64): i64, i64)` — a trait member's too, since 6.7.17 (the user's D9, 2026-10-22; through 6.7.16 the
member compiled) — are *a fn-pointer type `*fn( .. )` cannot be a fn return type*, once, at the
type's first `*`, with the note — under `cyrius lint` too — and the body is read on (6.7.16; through 6.7.15 it was
*expected identifier, got reserved keyword 'fn' (.. rename the variable/field/fn)*, and a bare `*fn` read the
body as more of the type: *fn 'main' is defined inside fn 'h'*, *expected '}'*).
It is also the type of a local, a global (either zone), a struct or union field and a slice element (6.7.17, the
user's D8, 2026-10-22): `var c: *fn(i64): i64 = &f;`, `var G: *fn = 0;`, `struct H { cb: *fn(i64): i64; k; }`
(16 bytes) and `var s: [*fn(i64): i64]` each declare the one 8-byte word a parameter's does — a bare `*fn` and
`**fn( .. )` too — and its names are read as a parameter's are, each refusal once with the declaration's words
(*unknown type 'Nope' for variable 'c'*, *... for struct field 'cb'*, *expected ')', got identifier 'i64'*).
Through 6.7.16 each was *expected identifier, got reserved keyword 'fn'* followed by *undefined variable 'i64'* and
*assigning non-pointer to typed pointer* (a global's also *expected '=', got '('*).

**A `Vec<T>` annotation reads its `T` (6.7.11)** as a struct field `items: Vec<T>` always has — a
local, a global (either zone), a parameter, `*Vec<T>` (a variable, a parameter, a field, a return),
`**Vec<T>`, a `*fn(Vec<T>)` parameter and `sizeof(Vec<T>)` — and, since 6.7.14, every other position: a
field's nested `items: Vec<Vec<T>>`, a trait member's signature, a multi-value element `(Vec<T>, i64)`, a
generic struct's or an explicit call's type argument (`Box<Vec<T>>`, `idv<Vec<T>>(c)`). `T` is a struct or
union, an integer or float, `bool`, `cstring`, `Result` / `Option` / `Tagged`, an enum, `Vec` (a nested
`Vec<..>` is read the same way) or a type parameter in scope; a generic struct element's own `<..>` is read as
that struct's annotation reads it, minting nothing (`Vec<Box<nosuch>>` is *unknown type 'nosuch' as a type
argument*, `Vec<Box<(i64, i64)>>` *a tuple type cannot be a type argument*; 6.7.14), and held to the struct's bounds
(6.7.15; see *Trait bounds*), any other element's is
not read. Everything else is refused by name, once: a tuple (`a tuple type cannot be a Vec
element`), an unknown name (`unknown type 'Nope' as the Vec element of 'v'`), a vector type, a slice,
`u128`, a token that is no type (`expected a Vec element type for 'v', got number 1`; a pointer element
`Vec<*Pt>` too, as the field form refuses it) or a second argument (`Vec<i64, i64>`). The handle is unchanged: `Vec<T>` declares the 8-byte word it always did.
Through 6.7.10 these positions skipped the `<..>` unread, so `var v: Vec<(i64, i64)>`,
`Vec<nosuchtype>` and `Vec<1 + 2>` compiled (the user's decision (a), 2026-10-13); through 6.7.13 the
other positions and an element's own `<..>` did (the user's D4 (a) and D5 (a), 2026-10-16).

**A parameter's type is read whole (6.7.11)**, by the grammar a trait member's signature uses (6.7.8):
any number of `*`, then `u128`, a tuple, `*fn( .. )` with an optional `: T`, a bare
`*fn`, or a name with its `<..>` — `fn f(p: **i64)`, `fn g(p: ***Pt)`, `fn ap(cb: *fn(i64): i64, x)`. A trait
member takes the bare `*fn` / `**fn` too since 6.7.16 (the user's D91; through 6.7.15 `trait T { fn e(self, cb:
*fn): i64; }` was *expected '(', got ')'*, though the impl's own method compiled).
A bare `u128` (no `*`) is refused by name as a parameter since 6.7.14 (see [`u128`
arithmetic](#operators)); `*u128` and a `*fn( .. )`'s own `u128` are read as before.
`**T` is a pointer whose step is a pointer's 8, as a `**T` local's is, and `*p` of it is a `*T` (6.7.13, see
[Pointers](#pointers)); `*fn( .. )` is one word, its
names are checked, and a call does not check the fn it is given against them. Anything else is refused
by name, once, with no cascade — `fn f(a: 5)` is `expected a type for parameter 'a', got number 5`,
and so are an operator, `;`, a string, a keyword, a missing type (`a:`), a lone `*` and `fn( .. )`
with no `*` (a grammar refusal: `cyrius lint` reports it). ⚠ Before 6.7.11 both of the compiler's
passes read ONE token after at most one `*`: `fn f(p: **i64)` was `expected ')', got identifier
'i64'`, `cb: *fn(i64): i64` was `expected ')', got '('`, and `fn f(a: 5)` / `(a: +)` / `(a: "s")`
compiled with the token skipped.

**A `var`'s annotation is a type too (6.7.14).** A local, a declaration-zone global or a global after
the first statement whose annotation is no type at all — a number, an operator, a string, a `,` — is
refused by name at that token, once, as a parameter's is: `var b: 1 = 0;` is `expected a type for
variable 'b', got number 1`, `var c: + = 2;` `... got '+'`, `var G: "s" = 4;` `... got string` (the
user's decision D15 (a), 2026-10-16). The declaration reads on, so nothing cascades, and `cyrius lint`
reports it. ⚠ Through 6.7.13 the token was dropped and the variable compiled as a plain `i64`. A `:`
with no type at all — the `=` or `;` right after it — is the same error at that token (6.7.15):
`var b: = 0;` is `expected a type for variable 'b', got '='` and reads `= 0` as its initializer;
`var G: ;` is `... got ';'`, and only that. ⚠ Through 6.7.14 the `=` was read as the type, so the
error was `expected '=', got number 0` at the initializer, and in the declaration zone `var c: ;
var d = 2;` compiled with `c` = 2. A `*` with no type after it is the same error (6.7.17): `var p: *+ = x;` is
`expected a type for variable 'p', got '+'`, as a parameter's `p: *+` is (it was *expected identifier, got '+'*; a
field's `k: *+` keeps that, as `k: +` does). And a declaration whose `*T` annotation is refused — `var p: *Nope = x;`,
`*fn(Nope)`, `*+` — reports that one error, not also *assigning non-pointer to typed pointer* about its value (6.7.17;
6.7.11 did so for `*( .. )` only).

### Arrays: byte vs slot sizing (v6.2.1)

`var a: T[N]` declares a fixed array of **N elements of type T** — the
unambiguous, recommended form. The reserved size is `N * sizeof(T)`
(rounded up to 8), identical in function scope and at top level:

| Spelling          | Reserved bytes      | Use for                       |
|-------------------|---------------------|-------------------------------|
| `var a: i64[N]`   | `N * 8`             | **slot arrays** (the `store64(&a + i*8, …)` idiom) |
| `var a: i32[N]`   | `N * 4`             | packed 32-bit data            |
| `var a: u8[N]`    | `N`                 | byte buffers (explicit)       |
| `var a: u128[N]`  | `N * 16`            | 128-bit lanes                 |
| `var a: f64[N]`   | `N * 8`             | doubles (`f64_*` bit patterns) |
| `var a: f32[N]`   | `N * 4`             | **packed** singles — stride 4 (`store32(&a + i*4, …)`), the layout `f32v4` lanes and interop buffers use |
| `var a: Pt[N]`    | `N * sizeof(Pt)`    | a struct, union or generic instance (`Box<Pt>[N]`) |
| `var a: *T[N]`    | `N * 8`             | pointers (whatever `T` is)    |
| `var a: f64v2[N]` | `N * 16` / `N * 32` | any vector type: 16 for the 128-bit ones (`i8v16` … `u64v2`, `f64v2`, `f32v4`), 32 for `f64v4` / `f32v8` |
| `var a: bool[N]`  | `N * 8`             | `bool`, `cstring` and an enum name are 8 bytes each |

Every element type sizes `N * sizeof(T)` in a function, in the leading
declaration block and after the first top-level statement alike (since
6.6.13 — before it, every element that is not an integer was sized like a
bare `var a[N]`: a local `var a: f64[4]` or `var a: Pt[2]` held **8 bytes**,
a top-level `Pt[2]` 16 of its 32, and a write inside the declared bounds ran
over the next variable, silently). A struct element's stride is
`sizeof(T)`, which is **unpadded**: `struct G { d: f64; c: i8; }` is 9 bytes,
so `G[3]` is 27 (rounded up to 32) and its elements are not 8-aligned. An
`f32` array element is 4 bytes, and so is an `f32` struct FIELD since 6.7.10
(it took 8 before — see [Field types](#field-types-v6610)); an `f32` scalar
variable still occupies an 8-byte slot.

An element type that names nothing is refused by name — `unknown array
element type 'Nope'` — and so is a struct or union used as the element of a
top-level array declared **above** it (`array element type 'P3' is declared
after the array`; it was silently 8 bytes per element). An enum may be
declared on either side (its values are i64). The element is the type
the WHOLE name spells: `struct u8pair { a; b; }` is a 16-byte struct, so
`u8pair[2]` is 32 bytes and refuses `a[i]` (before 6.6.13 its name's `u8`
prefix made it a 1-byte element), and `i8x`, which names nothing, is
refused rather than read as an `i8`. Inside a generic fn,
`var a: T[N]` is sized by the type argument (`T = P3` gives `N * 24`; the
`i64` base gives `N * 8`). `N * sizeof(T)` over 2 GiB is refused
(`array too large`) rather than wrapped to a small size.

The **bare** `var a[N]` keeps its historical, scope-dependent meaning and
is best reserved for byte buffers:

- **in a function:** `N` **bytes** (rounded up to 8) — `var iv[12]` is a
  12-byte buffer.
- **at top level:** `N` **i64 slots** (`N * 8` bytes) — `var table[16]` is
  128 bytes.

> **Footgun (fixed by the explicit form):** writing a *function-local*
> `var a[4]` with the slot idiom `store64(&a + i*8, …)` runs off its 8-byte
> backing — the array only holds 1 slot, not 4. Declare slot arrays as
> `var a: i64[4]` (32 bytes) instead. See CHANGELOG [6.2.1]. Since 6.7.11 `cyrius lint` warns
> on the constant-offset form — `store64(&a + 8, …)` on a local `var a[4]` — see
> [Linter](#linter).

`N` is any integer **const expression** (6.7.2 — [Constants and `const fn`](#constants-and-const-fn-672)):
a literal, a `const`, an enum constant bare or qualified, `sizeof(T)`, `offsetof(T, f)` (6.7.21), a `const fn` call,
arithmetic — `const BUF = 16;` or `enum Sz { BUF = 16; }` then `var b[BUF]`, `var b[Sz.BUF * 2]`
or `var a: i64[f(4)]`, in a function or at top level. (Until 6.7.2: a literal or an enum
constant only, the qualified form since 6.6.10.) A plain `var` is not a constant and is
refused as a size, as is a negative value. The qualifier must be the constant's OWN enum (since
6.6.11, here and in every expression): `Foo.BUF` with no enum `Foo` is refused
with `'Foo' is not an enum`, and `Other.BUF` with `'BUF' is not a variant of
'Other'` — before 6.6.11 the qualifier was ignored. A name declared nowhere after an
enum is the same `'NOPE' is not a variant of 'Color'`, in an expression, a const
context, a case label, an assignment, `&` and a statement alike (6.7.16; it blamed
the enum: "undefined variable 'Color'", "unknown name 'Color' in a const context"). When two enums share a
variant name, `A.X` and `B.X` each read their own enum's value (the bare `X`
keeps "last definition wins", with its warning).

### Array initializers: `var a: T[N] = { .. }` (6.6.16)

At module scope an array takes a list of constants — **N elements of T**,
written into the program image:

```
enum Op { ADD = 1; SUB = 2; }
var table: u16[4] = {0xFFFF, Op.SUB, 1 << 8, -1};  # 0xFFFF, 2, 256, 0xFFFF
var scale: f64[2] = {1.5, -0.25};
var wide: u128[1] = {0xFF};                        # the low 8 bytes; the high 8 are 0
var utf16[1] = {0x67, 0x00, 0x6E, 0x00};           # the bare form: a BYTE list
```

- An element is any **constant expression** — since 6.7.4 each one is a const context
  run by the compile-time evaluator, as an array size or a `const` is: literals, enum
  constants (`A` or `E.A`, the enum declared on either side), consts, `sizeof`, `offsetof`, const
  fn calls, arithmetic, comparisons, `&&` / `||`, `!` and the if-expression (`1 << 4`,
  `E.A * 2`, `-5`, `if (K == 2) { 5 } else { 7 }`). An `f64` / `f32` element takes an
  f64 value (a literal or f64 const arithmetic); an `f32` element is the value rounded
  to the nearest `f32`, ties to even, a literal from its digits (6.7.23). An integer in a float
  element keeps its bits, with the warning `var g: f64 = 2;` gives; an f64 value in an
  integer element is refused. A `bool[N]` element must be a bool (`true`, a comparison,
  `!x`, a bool const).
- A value must fit its element: an `N`-byte integer element takes
  `-2^(8N-1) .. 2^(8N)-1`, so `0xFF` in an `i8` and `-1` in a `u8` are the same
  bits, while `256` in an `i8` is refused (`array initializer value 256 does not
  fit a 1-byte element (-128 .. 255)`). `i64`, `u64`, `bool`, an enum and `*T`
  take any 64-bit value. The bare `var b[N] = { .. }` stays a list of **bytes**
  in `[0, 255]`, at most `N * 8` of them, and now takes enum constants and
  constant expressions too.
- Elements past the list are 0. More elements than `N` is refused, naming `N`.
- A struct, union, vector, slice, `cstring`, `Str` (a struct), `Result`,
  `Option`, `Tagged` or `Vec` element type is refused by name — store the
  elements explicitly. A call to an ordinary fn, a variable or a string is not a
  constant and is refused, in the const context's words.
- The values are **in the image**: no code stores them at startup, so they hold
  from the first instruction — in a `kernel;` build too, and on cx (in the
  `.cyx`'s var data). An initializer that runs earlier, even one that reads the
  array before its declaration, sees the list.
- The same declaration after the first top-level statement means the same
  thing. Inside a top-level block (`while`, `if` / `elif` / `else`, `for` and
  its init clause, a `switch` case or `default` arm, `match`, `@unsafe`, a bare
  `{ }`) a list is refused: it would hold its values once, where a scalar's
  initializer runs each time the block does — assign the elements in the block.
  A function-local array takes no list.

⚠ Before 6.6.16 the list was a byte list whatever `T` was:
`var t: i64[3] = {1, 2, 42};` read `t[0] == 0x2A0201` and `t[1] == t[2] == 0`, on
every target. A value over 255, `-3`, `1.5` and an enum constant were refused,
`Pt[2]` / `bool[2]` / `i8v16[2]` lists compiled silently into bytes, and the
bytes were stored at startup — after the program, in a `kernel;` build, so a
kernel that never returns read 0.

### Subscripts: `a[i]` (6.6.12), `p[i]` (6.7.8)

An element-typed array `var a: T[N]` and a typed pointer `*T` take a subscript — read,
assignment and every compound operator — in a function, at top level, in a `for` step and
inside a closure, for `T` an integer (`i8`..`i64`, `u8`..`u64`), `f64`, `f32` or `bool`:

```
var t: i16[8];
t[i] = 0 - 5;          # stores 2 bytes
t[i] += 1;             # all eleven compound operators (+= -= *= /= %= &= |= ^= <<= >>= >>>=)
var v = t[i];          # -4: an i8/i16/i32 element is sign-extended, u8/u16/u32 zero-extended
if (t[0]) { ... }      # tests the element

fn sum(p: *u8, n): i64 {           # a pointer subscripts too (6.7.8)
    var s = 0;
    for (var i = 0; i < n; i += 1) { s = s + p[i]; }
    return s;
}
var d: f64[4];
d[1] = 2.5;
var r: f64 = d[1] * 2.0;           # an f64 element is an f64 value: a float multiply
```

`a[i]` is exactly the element at `&a + i * sizeof(T)`, and `p[i]` the one at
`p + i * sizeof(T)` — the pointer's VALUE is the base — loaded and stored at T's width: the
same bytes as `load16(&t + i * 2)` / `store16(p + i * 2, v)`, which stay valid (and are what
`var a: i64[N]` code wrote before 6.6.12: `store64(&a + i * 8, v)`). A store truncates to the
element as `store8/16/32` do. There is **no bounds check** — unless the program is built in the
[**bounds-checked mode**](#the-bounds-checked-mode-678) (6.7.8: `#bounds`, `--bounds`), where `a[i]`
is checked against the array's N and `p[i]` for a negative index only (`slice<T>` is the checked
spelling of a pointer with a length). Inside a capturing closure an
array's subscript reads and writes the closure's captured COPY, as `&a` there does, and its
name read as a word is the copy's first word — a typed array's element 0, as in its frame
(6.7.17; through 6.7.16 it was the copy's ADDRESS: `take(a)` 8 on x86_64, 248 on cx, where 4
was right); a captured pointer's subscript reaches the memory it points at.

The element is a value of its declared type, as a variable of `T` would be (6.7.8): an `f64`
is an f64 (`p[1] * 2.0`, `p[1] < 3.0` are float operations); an `f32` is its 4 bytes, in
single precision (`p[0] += q` with `q: f32` stays an f32); a `bool` is a boolean value
(`if (p[i])`, `var b: bool = p[i]`). A store is checked as a store into a field of `T` is: an
`f64` value into an `f32` element rounds to f32, a value that is not a boolean into a `bool`
element is refused (and `OP=` on one, as `b += 1` is), an integer constant into a float
element warns (its integer bits are kept), and a narrow integer element warns when the value
is wider.

The pointer is a name declared `*T`: a `var p: *T` local, a `p: *T` parameter, a `*T` global,
a closure's capture of one, or a generic instance's `p: *T` at its `T` — or a field or a call
DECLARED one (6.7.8): `h.p[i]` for a field `p: *T` (of a local, a global, a `*H`, `a.b.p[i]`,
`self.p[i]`, a call's struct result `mk(4).p[i]`), and `f()[i]`, `g<i32>()[i]`, `o.m()[i]` for a
callee declared `: *T` — through a fn pointer too when the callee is written `&f` (6.7.15, the user's
decision D31, 2026-10-18: `fncall0(&bp)[1]`, `callptr(&bp)[1]`). The base is evaluated first — the field read, the call made once — and
then the index; `f()[i] = v`, `h.p[i] += 1` and both in a `for` step store through the pointer.
A field declared as an array takes one as well, `s.w[i]` (6.7.22, [Array fields](#array-fields-name-tn-6722)).
A pointer laundered through an untyped name (`var q = p;`) is a plain word and takes no
subscript. Through a narrow `*T` (`*u8`..`*u32`, `*i8`..`*i32`, `*f32`) `*p` is `p[0]` (6.7.8,
[Pointers](#pointers)).

Refused, by name (`cannot subscript 'a': ...`):

- a **bare** `var a[N]` (and `stack var a[N]`) — it states no element width
  (bytes in a function, slots at top level), so a subscript would be a guess;
  declare `var a: u8[N]` or `var a: i64[N]`, or keep `load*`/`store*` at an
  explicit byte offset;
- an array or pointer whose element is a **struct, pointer, enum, string or vector**
  (`Pt[N]`, `*Pt`, `*T[N]`, `**T`, `Color[N]`, `cstring[N]`, `*Str`, `i8v16[N]`) — keep
  `load*`/`store*` at `&a + i * sizeof(T)`, or step the pointer (`p + i`), whose step is
  `sizeof(T)`. Before 6.6.13 a vector-element array in the leading declaration block was read
  as the scalar its name starts with (`i8v16` as `i8`), so `g[i]` compiled there;
- an **untyped name or a scalar** — it is not a typed array, a `*T` or a slice local;
- a `u128` element, which does not fit one register (use `load64`/`store64`
  on its two halves) — and `*pu` through a `*u128` is refused alike (6.7.15, *Pointers*);
- a **field that is no `*T` and no array** (`cannot subscript field 'n': it is not a *T field or a T[N] field`)
  and a **call
  whose callee is not declared `: *T`** (`cannot subscript the result of 'f': ...`) — a builtin
  (`load64(..)`), and `callptr` / `fncallN` whose callee is not written `&f` (`fncall0(fp)[1]`)
  included; a parenthesised expression or a literal
  (`(p + 1)[i]`): name the pointer first, `var q: *T = p + 1; q[i]`;
- `a[i][j]` and `a[i].x` — a subscript's result is an element, not an array or a struct — and `&a[i]`:
  write `&a + i * sizeof(T)` (or `p + i`).

**The index is an integer** (6.7.22, the user's decision f2, 2026-12-18). One the compiler knows to be an `f64` or an
`f32` — a float literal, a name, field or element declared one, a call that returns one, arithmetic on them — is one
error at the index, on every base (an array, a `*T`, a slice, a `*T` or array field, a call's result) and in every
position (a read, a store, `OP=`, a `for` step, inside another subscript). Through 6.7.21 the float's bits were the
index, so `a[1.5]` read or wrote far outside the array, with no message:

```text
error:<source>:1:52: a subscript's index is an integer, and this one is an f64 - convert it, `f64_to(x)`
    fn main(): i64 { var a: i64[3]; a[1] = 7; return a[1.5]; }
                                                       ^
```

A comparison, `&`, `%` or a shift of floats gives an integer and is an index like any other. An untyped variable that
holds a float (`var x = 1.5; a[x]`) has no type to judge: its bits are the index, as before.

⚠ Before 6.7.8 a pointer (`var p: *i64`) and an `f64` / `f32` / `bool` element array were
refused here; `p[i]` was spelled `load16(p + i * 2)` and an `f32[N]` element
`load32(&a + i * 4)`. `h.p[i]` and `f()[i]` were syntax errors (`expected ';', got '['`):
`load32(h.p + i * 4)`.

A `slice<T>` local keeps its own bounds-checked `s[i]` — a signed element sign-extended, as here
(6.7.8) — and since 6.7.8 stores into one too — `s[i] = v`, `s[i] OP= v`, the `for` step
([Slices](#slices)).

## Functions

```
fn add(a, b) {
    return a + b;
}
var r = add(20, 22);   # r = 42
```

- Up to 6 register params, 7+ passed on stack (4 / 5+ on Windows). A fn takes any number of
  parameters on every target; on the cx bytecode target the first 232 integer arguments ride
  registers and the rest the guest stack. ⚠ **Before 6.7.6 a cx call of more than 248 arguments
  was wrong**: cx held every argument in a register, so from 249 arguments the callee read wrong
  values and from 252 cxvm trapped "guest stack overflow" — and a value-form vector argument
  (`f64v2`, `f64v4`, `f32v4`, `i32v4`) beside 14 or more integer arguments overwrote the 14th
  one there, because cx's vector registers were integer argument registers from that point.
- **A narrow parameter holds its type's value** (6.7.16, the user's decision D72, 2026-10-20): `y: u8` /
  `i8` / `u16` / `i16` / `u32` / `i32` — and a generic's `x: T` at `T = i8` / `i16` / `i32` — is narrowed in
  the fn, like a narrow local: its reads take its width, sign- or zero-extended, and its stores (`y = v`, `y
  += 1`, `*(&y) = v`) write its width. With `fn wid(y: u8)`, `wid(0x1FF)` reads 255; `y: i32` given
  `0x1FFFFFFFF` is -1; `y += 1` of an `i16` 32767 is -32768 — through a fn pointer (`fncall1(&wid, 0x1FF)` is
  255), a stack-passed parameter, an `#inline` replay and a closure's capture alike. The argument passes whole
  (the ABI is unchanged) and the callee narrows it. ⚠ Through 6.7.15 it held the caller's whole word (511 in a
  `u8`) and did not wrap. A suspending `async fn`'s (a coroutine's) is narrowed too (6.7.17, the user's decision
  D27, 2026-10-22): `async fn st1(y: u8)` given `0x1FF` reads 255 after its `await`, and an `i16` `y += 1` of
  32767 is -32768. ⚠ Through 6.7.16 a coroutine's narrow parameter held the caller's whole word (511, 32768).
- Forward calls work (functions can call functions defined later). The call reads the callee's whole
  signature wherever the structs it names are declared (6.7.15): a struct parameter (by value or `*S`)
  or a struct return (`: S`, `: *S`, `: Box<S>`) whose struct is declared BELOW the fn — directly, or
  through include order (a library whose fns name `Str` included before `lib/str.cyr`) — is the
  struct a call written after the definition sees, and the argument is type-checked against it (a
  struct of another type is refused by name, as with the struct declared above). ⚠ Through 6.7.14 a
  call parsed above such a fn read a signature with no struct: a 16 / 24 B argument was pushed as its
  first word (SIGSEGV), `h(t)` into `x: *S` was refused (`pass &t for its address`), a `: S` return
  faulted (an untyped `var t = mk();` was `no struct type in scope`), and a struct named like a
  vector was taken for the vector.
- Relaxed ordering: functions can appear after top-level statements — a `fn` of any kind, `async fn`
  included (6.7.14; it was `expected identifier, got reserved keyword 'fn'`) — and so can `const` and
  `var`. A `struct`, `enum`, `union`, `trait`, `impl`, `mod`, `use` or `pub` / `public` declaration
  cannot: they belong to the declaration section, before the first top-level statement. One after it
  is one error naming the rule and the statement's line (6.7.14, the user's decisions D13 (a) and D14
  (a), 2026-10-16):

  ```text
  error:<source>:4:1: an `impl` declaration must come before the first top-level statement (line 3)
  ```

  An `include` of a file that declares one is reported at the include's own line (`an include of a
  file that declares a `struct` (lib/str.cyr:24) must come before ...`). Through 6.7.13 each was
  `unexpected struct` (`union`: `expected ';', got union`) followed by up to three invented errors, and
  the include's failed inside the included file. The same holds one level down: a `struct`, `enum`,
  `union`, `trait` or `impl` inside a fn body or a block is one error at its keyword (6.7.15), and so
  is a `mod`, `use` or `pub` / `public` (6.7.16; through 6.7.15 `unexpected mod` / `unexpected
  pub'/'public`, and a `pub fn` a second error as a nested fn). The body parses on after it — a `pub
  var x = 1;` / `pub const` there still declares its name, so a use of it adds nothing:

  ```text
  error:<source>:1:15: a `struct` declaration belongs to the declaration section at top level, not inside a fn body
  ```

  (`... not inside a block` in a top-level block). Through 6.7.14 it was `unexpected struct` and up to
  four invented errors — the last of them often "return outside a fn body", the fn's own `}` taken by the
  recovery. It is refused wherever it sits, whether or not its body is ever compiled (6.7.17, the user's
  decision D33): in a trait default no impl inherits (or every impl overrides), in a bounded generic fn
  or method that is never instantiated (`fn gg<T: Show>(x: T): i64 { struct Q { y; } return 1; }`), in
  the body of a refused nested fn, a refused `impl`'s method or a refused `trait`'s default. Through
  6.7.16 a declaration in a never-compiled default or generic compiled, and one in a refused fn's, impl's
  or trait's body went unsaid beside that refusal — each said only once a use of its name stood down.
  Those bodies are not parsed, so their declarations are said at the end of the parse, after its other
  errors. Either way, a use of what the refused declaration names adds no error of its own (6.7.15):
  `Q { 5 }`, `E.B`, a member `B`, a `: Q` / `*Q` annotation and that variable's `.y` / `.m()`, a payload
  member's constructor `Ok2(5)` — the declaration's one error stands for them (through
  6.7.14 each was "undefined variable 'Q'", "unknown type 'Q' for parameter 'q'", "no struct type in
  scope for 'q'", ...). So do (6.7.16) `E.B` / `B` in a const context (a `case` label, a const, an array
  size), a refused trait as a bound (`fn g<T: Tr>`), `var q: Q;` with no initializer (any refused
  annotation with no initializer: the no-initializer rule is not said after it), a by-name `s: *Str`
  parameter of a refused `include "lib/str.cyr"`, and a use parsed BEFORE the late declaration (an
  earlier fn's `q: *Q`, a top-level const swept at the end of pass 1) — the names are known from pass 1.
  The same for a use parsed before a declaration refused in a fn body or a block (6.7.16): an earlier
  fn's `q: *Q` or `E.B`, a bound `T: Tr`, `dyn Tr`, `impl Tr for P` — their names are known before any
  use is read.
  A name declared nowhere is still reported. A use inside the declaration zone itself (a zone global's
  array size or enum value naming a late enum) is evaluated before the first statement is known; its
  report is held until the late declarations are (6.7.16) and dropped for one of them. ⚠ So a zone array
  size naming an enum declared LATER IN THE ZONE (valid, but declared after its use) still says "unknown
  name 'E' in a const context", now after the other pass-1 reports above the first statement.
- **`mod NAME;` prefixes what its own file declares** (functions since 6.7.22, the user's D3, 2026-12-18; global
  variables and constants since 6.7.23, the user's D10 and D11, 2026-12-19). Below the line `fn f`, `var v` and `const K`
  are `NAME_f`, `NAME_v` and `NAME_K` to every other file, up to the file's next `mod`. No other file is touched: not the
  one that includes it, not the ones it includes (the rule `private` follows). So a library can namespace what it defines:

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

  **Inside its file a name is written short** (6.7.23, the user's D9, 2026-12-19), and it means, in this order: the one
  the module declares; a plain one, of any file; what a `use` binds; one that another `mod` of the same file declares (so
  code above the `mod` line reads the names below it). A parameter or a local hides any of them, as it hides a plain
  global. `&helper`, a recursive call, a closure and an `impl` method follow the same order. Through 6.7.22 a short call
  was an undefined function, or ran another file's plain `helper` with no message, and a global or a constant took no
  prefix: two libraries that each said `var cnt = 1;` shared one variable.

  A type and an enum member keep the name they are written with (`E.A` is the exact spelling of a member), and an `impl`
  method goes by its type. A declaration below the first top-level statement is not prefixed, but for a `var` of a global
  the module declares above it: that is `us_cnt` again, a redeclaration, as it is one with no `mod`. A `cyrius distlib`
  bundle is one file: a `mod` in one of its modules holds for the modules bundled after it, so give each module its own
  line.

  **A `mod` with no name is refused** (6.7.22, the user's decision f3, 2026-12-18): `mod;` does not end a module. Nothing
  does but the file's next `mod NAME;` or its end, so put the names that take no prefix above the line, or in another
  file. Through 6.7.21 it compiled and did nothing, and the functions below it were still `us_..`:

  ```text
  error:<source>:3:1: `mod` needs a name: `mod NAME;` prefixes the functions, globals and constants of its file, to the file's end or to its next `mod NAME;`
  ```
- **`use mod.NAME;` is one line** (6.7.17, the user's D30, 2026-10-22). It binds the bare `NAME` to the
  function, global or constant `mod_NAME` (`use m.f;`: `f()` calls `m_f`; a global and a constant since
  6.7.23). A plain `NAME` of the program comes first. The `;` is optional:
  without it the `use` ends at its line, as an `#assert` does. Any other shape of the line is one error,
  at its first wrong token (at the `use` when its line ends before the name):

  ```text
  error:<source>:1:5: expected `use module.name;`
      use 5;
          ^
  ```

  When the name is whole and only what follows it is wrong (`use m.f g;`), the name is still bound, so
  its calls add nothing to that one error. Through 6.7.16 `use 5;`, `use m.;` and `use m;` compiled and
  bound nothing, `use m.f g;` bound `f` and dropped the `g`, and `use m.f` with no `;` silently dropped
  the line after it — that line was never compiled.
- **A fn is defined at top level** (or inside a top-level block). A named `fn` / `async fn` inside
  a fn body, a closure, an `impl` method or a generic body is a compile error naming both
  (`fn 'inner' is defined inside fn 'outer'`) — before 6.6.16 it compiled and crashed (SIGILL /
  SIGSEGV). A local function is a closure: `var sq = |x| x * x;`.
- **A fn has a body.** A signature ended by `;` (`fn h(): i64;`, a trait member's shape — at the top level or in an
  `impl`) is one error, *expected '{', got ';'*, and what follows is read as the next declaration (6.7.16; through
  6.7.15 the `;` was taken for the `{` and everything after it was read as the body: *fn 'main' is defined inside fn
  'h'*, *expected '}', got end of file*, and a forward call to a fn after it lost that fn's signature).
- **An unmatched `}` at module scope is refused** (6.7.9): `error: unmatched '}' at module scope`,
  with a hint that an extra `}` inside a fn closes it early and leaves the fn's own closing brace
  over. Before 6.7.9 the brace silently ended the unit: everything after it was dropped, the build
  said OK, and in a multi-file build the lost definitions surfaced as "undefined" errors in other
  files.
- All functions return a value (`return 0;` if nothing to return) — one value, or two or three
  from a fn declared `: (T1, T2)` / `: (T1, T2, T3)` (see [Multi-Return](#multi-return) and
  [Tuples](#tuples))
- **`return` belongs to a fn body** (6.7.11). A `return` at top level, or in a top-level block (an
  `if`, a loop, a `switch` case), is refused: `return outside a fn body`, reported once, and the
  compile goes on to the next statement. A top-level `break`, `continue`, `defer` and `?` are
  refused the same way: the top level has no frame and no epilogue to return to. A program exits
  with `syscall(60, v);`, by running off the end of its top level, or by returning from a `fn
  main` (the auto-call). A closure body and an `#inline` fn are fn bodies, so a `return` in one
  is fine anywhere. ⚠ Before 6.7.11 a top-level `return` compiled with no diagnostic and did not
  return: x86_64 and PE ran on past it (`return 6; syscall(60, 9);` exited 9), and aarch64 and cx
  hung at it. `ret2(a, b)` returns as `return (a, b);` does, so it is refused the same way outside a
  fn body: `ret2 outside a fn body` (6.7.13, the user's decision of 2026-10-15; it compiled and did not
  return on any target).
- **Calling with the wrong number of arguments is a hard error** (v6.5.1; there is no
  overloading by arity, so a count mismatch is never intentional). The count must lie between
  the fn's required parameters and all of them: a fn that declares parameter defaults
  (`fn f(a, b = 2, c = 3)`, **6.7.7**) takes 1 to 3 arguments and a direct call fills the rest
  from the defaults (`'f' expects 1 to 3 arguments, got 4`; see *Default and named arguments*
  below); any other fn takes exactly its count.
  Since **6.6.5** that applies to the `obj.m(...)` method form as well — it used to build and bind
  the surplus parameter to whatever was in the register. ⚠ One consequence: an `impl` method
  written with **no `self` parameter** can no longer be called through the dot form, because
  the dot form supplies a receiver the method never declared. Call it by its mangled name
  (`Type_method(args)`), which is how the constructor idiom `fn new(a, b)` inside an `impl` is
  written anyway. Since **6.7.7** a **forward call is checked too** — a call to a fn defined
  further down, in a later include or inside a later top-level block, on every call path (a
  plain call, a method, `return f(..)`, an operator): pass 1 records every definition's
  parameter count before any call is compiled. Before 6.7.7 such a call built with a surplus
  argument dropped or a missing one unbound.
- **`x.m()` passes `self` exactly as `T_m(x)` would.** An untyped `self` in an `impl` is a `*T`
  (since **6.7.0**): `self.x` reads and writes the receiver's fields, `T_m(x)` / `T_m(&x)` / `x.m()`
  agree, and arithmetic on it (`self + 8`, `self[i]`, `self += n`) is refused — read fields with
  `self.field`, or declare `self: *T` to step whole elements (see *Traits and impl blocks*). That holds
  whichever comes first, the `impl` or its `struct` (6.7.16; with the impl written above the struct,
  `self.x` was *no struct type in scope for 'self'*, `T_m(x)` passed x's value and faulted, and
  `self + 8` compiled — the user's D6). A typed `self: T` follows the parameter rule: a struct is a **value**
  at every width — one of 8 bytes or less arrives in a register, a wider one by address and is
  copied on entry (v6.6.16) — so `fn Odd_sum(self: Odd)` and `fn P3_bump(self: P3)` see a copy,
  and writing `self.a` inside them does not change `x`. Before v6.6.11 the dot form pushed `&x`
  for a small typed `self` too and the method read its fields out of the address; before v6.6.16
  a typed `self` over 8 bytes was the receiver itself, so `x.bump()` changed `x`. A method that
  must change its receiver takes an untyped `self` or `self: *T`.

**Reserved words are a CLASS, not a short list.** `TOKNAME_BUILTIN` in
`src/common/util.cyr` is the single source of truth for the builtin/intrinsic names — count them
from the table (`sed -n '/fn TOKNAME_BUILTIN/,/^}/p' src/common/util.cyr | grep -c 'return "'`)
rather than from any doc, since the table grows — plus the statement keywords. `IS_KEYWORD_TOK`
*derives* from that table for the BUILTIN half — ⚠ but it enumerates the statement keywords
SEPARATELY, so those two CAN drift; the table, not this paragraph, is the authority. It covers `syscall`, the `load8/16/32/64` + `store8/16/32/64` family, every
`f64_*` / `f64v_*` / `f32_*` / `f32v_*` / `f32v8_*` / `iv_*` intrinsic, and `union`,
`defer`, `secret`, `async`, `await`, `u128`, `bitget`/`bitset`/`bitclr`, `ret2`/`rethi`,
`pub`, `public`, `private`, `shared`, `match`, `in`, `default`, `stack`. Using any of them
as an identifier is an error, and since v6.4.77 the message **names** the one you hit:

```
var f64_add = 1;
# error:<source>:1:5: expected identifier, got reserved keyword 'f64_add'
#   (cannot be used as an identifier; rename the variable/field/fn)
```

Read the table rather than memorising a subset: the names above are examples, not the list.

**`do` is reserved; `loop` is not (6.7.5).** `do` (the `do … while` statement) is a full
statement keyword: `fn do()`, `var do` and a field named `do` are refused by name. `loop` is
**contextual**, the way `kernel` is (a keyword only as the top-level `kernel;`): it is the
loop statement only when `loop {` starts a statement, and an ordinary identifier everywhere
else, so the `var loop` flags that existing code is full of keep compiling. It is in neither
table, and `cyrius.cyml`'s `[embed]` accepts it as a NAME.

**`dyn` is reserved (6.7.8).** It spells the checked trait-object type (`o: dyn Show`), so
`fn dyn`, `var dyn`, a field or a method named `dyn` are refused by name, and `[embed]` refuses it
as a NAME. ⚠ It was an ordinary identifier before 6.7.8: rename one.

Eleven more names are reserved although that table does not hold them: the
**identifier-spelled intrinsics** `sizeof`, `mulh64` and `fncall0` … `fncall8`. They lex as
ordinary identifiers and the compiler lowers every call to them BY NAME (`_is_ident_intrinsic`
in `src/frontend/parse/builtin.cyr`, `_IS_FNCALL_NAME` in `src/frontend/parse/expr/callee.cyr`), so since
6.6.20 declaring one — a fn, a parameter, a closure parameter, a `var` of any kind (local,
global, destructured, `stack`, `secret`), a `for` binding, a `use mod.NAME;` alias (which binds
the bare name), or a payload enum variant (whose constructor is a bare fn) — is refused at the
name:

```
fn mulh64(a, b): i64 { return a + b; }
# error:<source>:1:4: reserved intrinsic name 'mulh64'
#   (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)
```

Before 6.6.20 such a declaration was accepted and never honoured: a user `fn mulh64` compiled
but every `mulh64(..)` was still the intrinsic, a user `fn fncall1(a, b)` compiled and
`fncall1(5, 6)` called THROUGH `5`, and a `var sizeof` made every later read a parse error.
The one legitimate declarer is `lib/fnptr.cyr`, whose `fncall0`..`fncall8` definitions are what
make the indirect-call lowering available — an INCLUDED file named `fnptr.cyr` may declare
those. The main source has no file name, so `lib/fnptr.cyr` itself cannot be compiled as the
entry (`cat lib/fnptr.cyr | cycc`, `cyrius build lib/fnptr.cyr`, or the LSP's `cyrius check` on
that open file report its nine definitions); it is a library — include it. A mangled definition
is accepted, so an impl method `x.sizeof()` or a `mod` fn of that name compiles (call it
`m_sizeof()`); re-exposing it under the bare name with `use m.sizeof;` is the refused alias.
A PAYLOAD enum variant spelled with one of the eleven (`mulh64(a, b);`, `fncall1(a);`,
`sizeof();`, heap or `: stack`) is refused: its constructor is registered as a fn under the BARE
variant name and there is no qualified constructor (`E.mulh64(4, 8)` does not parse), so it
declared the intrinsic's name — before 6.6.20 `mulh64(..)` ran the intrinsic instead of
constructing, and `fncall1(5, 6)` faulted. A UNIT variant (`mulh64 = 77;`) declares no fn and
is accepted, but must be read qualified (`E.mulh64`): the bare name parses as the intrinsic, so
`#derive(Serialize)` on that enum fails too.

**`offsetof` is contextual, not reserved (6.7.21, the user's D7).** It is the builtin
[`offsetof(T, f)`](#field-offsets-offsetoft-f-6721) only where its first argument is a type name followed by `,`
(or by a `<..>` list) and that name is no value in scope — no local, capture, const, global or fn of that name — so
a program's own `fn offsetof(a, b)`, a `var offsetof`, a field or a method of that name keep compiling, and
`offsetof(x, 4)` with `x` a variable calls the program's fn.

`sizeof(..)` and `mulh64(..)` are VALUES, not calls: a statement made of one (`mulh64(a, b);`,
`sizeof(T);`, `sizeof(T) + 1;`; since 6.7.21 `offsetof(T, f);`) is refused once, at the name — *the value of 'mulh64(..)' is
discarded - a statement is an assignment or a call* — with or without `--allow-undef`, as `x + 1;`
and `(s).a;` are (6.7.16, the user's D11, 2026-10-19). Before 6.7.16 such a statement compiled as
a call to an undefined fn of that name: refused for *undefined function 'mulh64'*, and
`--allow-undef` wrote a binary that died with SIGILL at the line. `fncall0`..`fncall8(..);` call a
fn, so each stays a statement. Neither result has fields: `mulh64(a, b).n = 5;` and `sizeof(T).n;`
are one error at the `.`, *expected ';', got '.'*, as `var x = mulh64(a, b).n;` is. Before 6.7.16
the statement also printed *undefined function 'mulh64'* twice and *refusing to emit binary*
(`sizeof(T).n` first *undefined variable 'T'*), and under `--syntax-only` only those.
Neither takes a type-argument list, nor does a builtin (`load64`, `store64`, `syscall`, `callptr`,
`f64_sqrt`, ...): `mulh64<i64>(2, 3)`, `sizeof<i64>(H)`, `load64<i64>(p)` are refused once, at the
name, with a fn's words — *'mulh64' is not a generic fn: it takes no type arguments* — and the
call parses on, so its arguments' errors and the next statement's are reported; the statement
`mulh64<i64>(2, 3);` is that one error. Before 6.7.16 each was *expected '(', got '<'* with the
list read as comparisons (*undefined variable 'i64'*), the statement *undefined function 'mulh64'*.

A **value builtin** is a value too, and a statement made of one is refused the same way (6.7.17, the user's D32,
2026-10-22): `load8(p);` is *the value of 'load8(..)' is discarded - a statement is an assignment or a call*, once at
the name, no binary — use the value (`var v = load8(p);`). The value builtins are the loads (`load8` .. `load64`), the
scalar float ops (`f64_add` .. `f64_div`, `f64_from`, `f64_to`, `f64_eq` / `f64_lt` / `f64_gt` / `f64_le` / `f64_ge`,
`f64_neg`, `f64_abs`, `f64_sqrt`, `f64_floor` / `f64_ceil` / `f64_round` / `f64_trunc`, `f64_sin` .. `f64_exp2`,
`f64_atan`), `f32_from` / `f32_to`, `bitget` / `bitset` / `bitclr` (each RETURNS the changed word; nothing is stored),
`rethi`, and the dot products `f64v_dot`, `f32v_dot`, `f32v8_dot`, `f64v256_dot`, `iv_dp8` (`IS_VALUE_BUILTIN` in
`src/common/util.cyr`). A builtin with an effect stays a statement: the stores (`store8(p, v);` ..), every vector op
that writes its `dst` (`f64v_add(dst, a, b, n);`, `f32v8_fma(..)`, `iv_add(..)`, `iv_shr(..)`, `f64v256_scale(..)`, ..),
`syscall(..)`, `callptr(..)` and `ret2(a, b);`. As for `mulh64`, a `.` after the call (`load16(p).n = 5;`) is
*expected ';', got '.'* and a type-argument list is the one error at the name. A value builtin or an intrinsic named
with no `(` (`load16;`, `mulh64;`, `sizeof = 1;`, `load16.x = 1;`) is *expected '(', got ..* alone, the statement
skipped to its `;` and the next one parsed. Before 6.7.17 `load8(p);` and the f64,
bit and dot builtins compiled with the value dropped, while `load16(p);`, `load32(p);`, `load64(p);`, `f32_from(x);`
and `f32_to(x);` were *unexpected load16*.

### Default and named arguments (6.7.7)

A trailing parameter may declare a **default**, and a direct call may **name** its arguments
(user decision, 2026-10-08):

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

- **A default is a compile-time constant**: whatever a top-level `const X = …;` takes — a
  literal, a `const`, an enum constant, `sizeof(T)`, `offsetof(T, f)`, a `const fn` call, arithmetic on them
  (see *Constants and `const fn`*) — except a block or an if-expression (declare a const and
  name it). Defaults are **trailing**: every parameter after the first default has one.
- **It is evaluated once, at its definition**: at the end of pass 1, in the top-level scope of
  the file that defines the fn, whether or not anything calls it. A caller's locals never reach
  it (a local `const K` in the caller does not change `b = K`); a const or an enum declared
  further down is fine; a `private` const or `const fn` of the defining file resolves even when
  the call is in another file. A default that names a parameter or type parameter of its own fn
  (`fn g(a, b = a * 2)`) is refused, even when a global of that name exists.
- **The parameter's type decides what its default may be:**

  | Parameter | Its default may be |
  |---|---|
  | untyped | an integer, a bool, or a string (its literal's address, as a positional `"…"` passes) |
  | `i8` … `i64`, `u8` … `u64`, an enum type | an integer in the type's range, or a bool |
  | `bool` | a bool |
  | `f64`, `f32` | a float; an integer only as `0` or an IEEE bit pattern (write `1.0`, not `1`) — for an `f64` one at or above 2^52, for an `f32` a binary32 infinity or NaN pattern (`0x7FC00000`, `0xFF800000`; 6.7.21), each slot's own rule (§ *Number Literals*). A float rounds into an `f32`, as every f32 write does |
  | `cstring` | a string, or `0` |
  | `*T` | an integer (`p: *u8 = 0`) |
  | `Str`, a struct, a vector, `u128`, `Result` / `Option` / a tagged enum, a tuple, a type parameter, `self` | nothing: these take no default |

  A float default on an untyped parameter is refused: untyped, a float is only its bits
  (ADR-002), so declare the parameter `: f64` or `: f32`. A `Str` takes none because its
  literal is wrapped (a heap allocation) at every call, which is not a constant. A bare `u128`
  is not a parameter type yet (6.7.14): `fn f(b: u128 = 3)` reports that one refusal, at the
  `u128` token, and nothing about its default (6.7.15).
- **A short call fills from the right.** A direct call passes anywhere from the required
  parameters to all of them (`'tag' expects 1 to 3 arguments, got 4`). The missing trailing ones
  are pushed after the written arguments, in parameter order, each exactly as its literal would
  be, so the callee cannot tell a filled argument from a written one. Pass 1 records every
  definition's defaults before any call is compiled, so a call to a fn defined further down, in
  a later include or inside a later top-level block fills like any other. A generic fn's
  instances fill from their base's defaults; an `async fn` fills at its constructor.

**Named arguments**

- **`f(1, c: 3)`**: after the positional arguments, `name: value` pairs in any order, each
  parameter at most once. A parameter given neither way takes its default; a required one left
  out is refused (`missing argument for parameter 'b' of 'g' (it has no default)`), and so is a
  positional argument after a named one.
- **Evaluated as written, placed in parameter order.** In `w(c: h(), a: k())`, `h()` runs before
  `k()`, and `w` still receives `a` first. A call whose names follow parameter order costs
  nothing extra; an out-of-order call evaluates each argument into a hidden temporary (a frame
  slot in a fn, a hidden global at top level) and then passes them in parameter order.
- **A named argument meets its parameter's rules** exactly as a positional one does: the
  `: cstring` literal check, the bool check, a `: Str` literal's wrap, a struct passed by value,
  an `f32`'s rounding, a vector in its parameter's register. A generic infers `T` through a
  name: `gid(n: 2, x: p)` instantiates the same `gid` as `gid(p, 2)`.
- **Names go to a direct call of a declared fn**: `f(..)`, `o.m(..)` and `T_m(..)`, a
  struct-returning call, a generic, a fn defined later, an `async fn`, and the `const fn` calls
  of a const context. In the dot form `self` is the receiver and cannot be named; in
  `T_m(self: &p, k: 1)` it is an ordinary parameter.
- **Refused, by name:** a name through `fncallN` / `callptr` (they pass by position); a name to
  a builtin (`syscall(n: 60, 3)` keeps its two errors and adds a note saying so); to a variadic
  fn; to a fn defined twice; to a variant constructor (`Ok(v: 1)`: no declared parameter list);
  to a fn with a `_str` / `_int` / `_ptr` overload sibling (a named call is never routed: call the
  one you mean); and a reordered call inside a `#naked` fn, which has no frame for the
  temporaries.

**With the rest of the language**

- **Arity** is checked as min..max (the bullet above). Overloading by arity stays out: a count
  mismatch is never intentional.
- **A call through a fn pointer passes every argument.** `fncallN` and `callptr` pass exactly
  what they are given, so `fncall1(&f, 1)` or `callptr(&f, 1)` to `fn f(a, b = 1, c = 2)` is
  refused ("a call through a fn pointer passes every argument: 'f' takes 3 (defaults fill only
  direct calls)"). Through a pointer held in a variable the compiler cannot see the callee,
  as for any fn: pass all of its parameters.
- **Tail calls.** A `return f(..)` that fills a default or names an argument is an ordinary call,
  not a `jmp` (as in a fn with a `defer`). A `return f(..)` that passes every argument by
  position keeps its `jmp`, so write deep recursion that way — unless a by-value struct argument
  is copied because a later argument may write memory (*A by-value argument is its value where it
  is written*, below; since 6.7.17 a call to a fn the compiler reads as writing nothing does not
  count).
- **`#inline`.** A fn with defaults is never inlined: `#inline` on one warns `#inline ignored:
  fn has parameter defaults`. A named call to an inlinable fn is an ordinary call, because the
  inlined body binds by position.
- **Const contexts** call a `const fn` with fills and names as run time does: `const N =
  cf(1);`, `const M = cf(1, c: 9);`, `#assert`, an array size, an enum value, a `case` label, a
  local const. A default defined in terms of itself (`const fn cf(a, b = cf(1))`) is refused.
  The arity is the run time's too (6.7.11): a parameter typed `p: Pair<i64, i64>` is ONE
  parameter, so `pick(0, 7)` calls `const fn pick(p: Pair<i64, i64>, b)` and `pick(0, 1, 7)` is
  refused (`a const fn called with the wrong number of arguments`). Before 6.7.11 a const
  context split the type at its comma: the two-argument call was refused and the three-argument
  one bound a phantom parameter named `i64` (user decision (a), 2026-10-13).
- **Methods and traits.** An inherent `impl T` method may declare defaults (`p.m()`,
  `p.m(k: 5)`, `T_m(&p)`). A trait's methods may not, in a required signature or a default
  body, and neither may a method of `impl Trait for T`: the trait's signature is the contract.
  ⚠ **Before 6.7.7 a default in a trait's required signature** (`fn sh(self, n = 1): i64;`)
  **compiled and was ignored**; it is now refused (user decision, 2026-10-09). An operator fn
  (`V2_add`) declares no default: an operator passes exactly its two operands — reported once, at
  the default, when an operator reaches the fn (6.7.11: it was once per use, at the use, and again
  after an `impl Trait for T` method's own refusal). A direct call `V2_add(a, b)` fills it as usual.
- **`cyrius lint`** (`--syntax-only`) accepts a file that calls a sibling module's fn by name, or
  whose default names a sibling's const. The grammar refusals (a positional argument after a
  named one, a name through `fncallN`) still fire there. A call in the chain of a receiver whose
  struct a sibling declares — `a.h.k(1)`, `a.m<i64>(1)`, `a.h.m<i64>(1)` — parses there too, its
  arguments checked (6.7.16; it was *expected ';', got '('* / *got '>'*), and so does a local of a sibling's struct
  type, `var a: Foo;` / `var b: Box<i64>;` (6.7.16; it was *uninitialized variable not allowed*, which lint does not
  count as context — `var p: *Foo;` still owes its value).
- **For stdlib authors:** the compiler itself calls some library fns with a FIXED argument
  count: `alloc`, `vec_len`, `vec_get`, `str_from`, `future_force`, `future_pending`, the
  `_slice_idx_get_N` family and `_slice_idx_addr` (6.7.8, the slice store), the `_chk_*` /
  `_sat_*` overflow helpers, the `_f64_*_polyfill`
  family and `f64v2_make` / `f64v4_make`. None of them may take a default, because such a
  call would never fill it. Row S-R5 of `tests/gates/frontend/default_named_args_checked.sh`
  derives that list from `src/` and fails on a definition that declares one.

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

The same holds for a default on `self`, defaults in a variadic fn, defaults on a fn defined
twice, and a default that is not one expression (`b = 1 2`).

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
# Cyrius does not accept `for (;;)` / `for (; c;)` (omitted clauses).
# The step is an assignment (`i = i + 1`, `i += 1`, `p.n += 1`, `*p = v`, `gp().n += 1`);
# a call (`c.inc()`, `f()`) is refused, with a note — make the call in the body.
# For an unbounded loop use `loop { … }`, and `while` for a custom-stepped
# one; the idiomatic counted forms are the `for` above and `for x in …`.
for (var i = 0; i < 10; i = i + 1) { ... }

# For-in — a half-open range, or every element of a vec (lib/vec.cyr).
# Works inside a fn AND at top level (since 6.6.8 — before it, a top-level
# for-in crashed or failed to compile). The loop variable belongs to the loop.
for i in 0..10 { ... }          # i = 0, 1, ..., 9
for x in v { ... }              # x = vec_get(v, 0), vec_get(v, 1), ...
# A fixed array or a slice is neither: count its elements, `for i in 0..3 { ... a[i] ... }` (below).

# Break / Continue
# `break` leaves the NEAREST ENCLOSING while, loop, do, for, switch or match (v6.5.20 —
#   C semantics; before that a `break` inside a switch/match was a MISCOMPILE, see
#   "Switch" below). It takes no value (`break 5;` is a syntax error).
# `continue` always belongs to the nearest enclosing LOOP. A switch or match in
#   between is transparent to it — `continue` inside a case skips to the loop's next
#   iteration, it does not fall out of the switch. In a `do … while` it goes to the
#   CONDITION (as in C), never straight back to the top.
# Both must have something to leave IN THE SAME FUNCTION (v6.6.7): a `break` with no
#   enclosing loop/switch/match, or a `continue` with no enclosing loop, is a compile
#   error ("break outside a loop or switch" / "continue outside a loop") — including one
#   inside a closure body whose only loop is the ENCLOSING fn's. Before v6.6.7 both
#   compiled clean: `break` became a wild jump and `continue` jumped to the loop top of
#   whichever fn last had a loop.
loop {
    if (done == 1) { break; }
    if (skip == 1) { continue; }
}
```

**`for x in a` over a fixed array is refused by name** (6.7.22, the user's decision f1, 2026-12-18). A collection is a vec,
and a fixed array (`var a: T[N]`, `var b[N]`, `stack var b[N]`; a local, a global or a capture, of any element type) is
not one: through 6.7.21 its first bytes were read as a vec's header, so the loop compiled with no message and crashed.
It is one error, at the collection, for `a`, `&a` and either in parentheses, and it gives the loop to write:

```text
error:<source>:4:14: `for .. in` walks a range or a vec, and 'a' is a fixed array - write `for i in 0..3 { .. a[i] .. }`
        for x in a { n += x; }
                 ^
```

An array of structs, pointers or any other element no subscript loads is reached at `&a + i * sizeof(T)` in the same loop,
and the message says so. An array field keeps its own message (`for x in s.w`: *array field 'w' used as a value*). A bare
buffer of one word (`var v[8]` in a fn, `var v[1]` at top level) is a variable that may hold a vec's address, and
`for x in v` walks that vec, as before. A `*T` is an address like any untyped one: `for x in p` walks the vec it points at.

**Any other value that can be no vec is refused the same way** (6.7.23, the user's decisions D12 and D13, 2026-12-19): one
error at the collection, saying what it is. Through 6.7.22 each was read as a vec's address and crashed, and a `Str`, which
begins as a vec does, ran `s.len` times over eight bytes each:

```text
error:<source>:9:14: `for .. in` walks a range or a vec, and 's' is a slice - write `for i in 0..s.len { .. s[i] .. }`
error:<source>:12:14: `for .. in` walks a range or a vec, and 't' is an i32 - write `for i in 0..t { .. }` to count to it
error:<source>:15:14: `for .. in` walks a range or a vec, and 'q' is the struct 'Q'
```

- **Refused:** a slice; a struct or union of more than one word, or of one that holds no address (an `f64`, a `Str`, two
  `i32`s); an inline enum (`enum E: union`) of any size, and its `tag`; a `Str`, a float, a `bool`, a `u128`, a vector, an
  integer narrower than 64 bits; an integer constant (`10`, `N`, `E.A`, `sizeof(T)`) and a string literal. It is the
  value's type that counts, so a variable, a parameter, a field, an element, `*p`, a call and a method are all judged.
- **Walked:** an untyped, `i64`, `u64`, `cstring`, `Vec` or `*T` value, a struct handle, and a one-word struct that may hold
  a vec's address.
- **A slice's address:** `for x in &s` walks a slice whose elements are 8 bytes. Over any other width each step would read
  8 bytes, so it is refused with the slice's message. An element no subscript loads whole, a slice captured by a closure
  and a top-level one get `slice_ptr(&s) + i * sizeof(T)` in the loop the message gives.

An error in a header — the condition of an `if` / `elif` / `while` / `for`, a `for .. in` range or collection, a
`switch` or `match` subject — is that header's: the block is parsed as usual and each of its statements reports its
own error (6.7.16; through 6.7.15 the block's SECOND statement was skipped with its error, so `if (qq[0] == 1) { y = 1;
y = zz8; }` reported `qq` alone). A body is always braced: `if (c) y = 1;`, `else y = 2;`, `for (..) y = i;` or
`do y = 1; while (c);` is refused once, *expected '{', got identifier 'y'*, and the code after it is parsed as
written (6.7.16; through 6.7.15 the parser took the `y` for the `{`, the enclosing body's `}` closed the block, and an
invented *expected '}', got end of file* followed — as it did after a header left mid-way, `if (y b) { .. }`). A
`defer`, `@unsafe` or `asm` with no `{` (`defer y = 4;`, `asm ) ..`) is refused once the same way and its one
statement is skipped (6.7.20; through 6.7.19 the rest of the fn was read as its body).

### `loop` and `do … while` (6.7.5)

`loop { … }` is `while (1) { … }` written plainly: no condition is emitted or tested at its
top (a `while (1)` tests its constant every pass), so `break` and `return` are its only
exits. `do { … } while (c);` runs its body once, then tests `c` after every pass; the
trailing `;` is required. Both are statements — neither produces a value, and `break`
takes none.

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

- **`continue` in a `do` goes to the condition.** `do { i += 1; if (i < 5) { continue; } }
  while (i < 3);` stops at 3 — the `continue` re-tests `i < 3`; jumping back to the top
  instead would have run on to 5.
- **The `do` body is its own scope**, like every braced body (6.6.17): the condition cannot
  see a `var` declared inside it. `do { var t = next(); } while (t != 0);` is refused with
  `undefined variable 't'` — declare `t` before the `do`.
- **`do` is a reserved word** (it was never an identifier in cyrius or its ecosystem).
  **`loop` is contextual**, like `kernel`: it is the loop statement only as `loop {` at the
  start of a statement, and an ordinary identifier everywhere else — `var loop = 1;`,
  `while (loop == 1) { … loop = 0; }`, a fn, a field or a struct named `loop` all compile as
  they always did. (An identifier at the start of a statement is never followed by `{`, so
  the two never meet.)
- **Anywhere a `while` goes**: inside fns, closures and generic instances, and at top level
  (entry code, as a top-level `while` is). A `switch` / `match` inside one is left by its own
  `break`. A tail call (`return f(..);`) inside one keeps its `jmp` unless the loop takes a
  frame address — a `do`'s condition included, since it is decided after the whole statement.
- **In a `const fn`** both are part of the pure subset (see *Constants and `const fn`*), run by
  the compile-time evaluator under the same 10,000,000-step budget, so an endless `loop` in a
  const context is refused by name rather than hanging the compiler.
- An if-expression branch holds one expression, so a `loop` or `do` there is refused by name
  ("takes one expression, not a statement"), as a `while` is.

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

Right shift comes in two forms (v6.4.46): `>>` is a **logical** shift
(zero-fill) and `>>>` is an **arithmetic**, sign-preserving shift. Note
this is the **reverse** of JS/Java, where `>>` is arithmetic and `>>>` is
the zero-fill logical shift.

A shift takes its count **modulo 64** on every target, for all three operators,
written out or computed (a const and a folded literal too): `3 << 64` is 3,
`5 >> 65` is 2, `1 << -1` sets bit 63. A narrow variable is shifted as the i64
it loads as. The integer vectors' `iv_shl` / `iv_shr` wrap at the LANE width
instead (see *Packed-op builtins*).

`~x` is the bitwise complement (all 64 bits flipped) on every target. ⚠ **Before
6.7.6, on the cx bytecode target `~x` was `x`** — the emitter XORed with a register
nothing ever set — so `var x = 6; return ~x + 10;` gave 16 there (3 everywhere else),
and `bitset` / `bitclr`, which complement their mask, kept the bits they were asked to
clear. Pinned by `tests/tcyr/codegen/cx_backend_parity.tcyr`, run natively and on
cxvm by `tests/gates/codegen/cx_backend_parity.sh`.

**`u128` arithmetic (6.7.6).** `+` and `-` on a `u128` carry and borrow across all 128 bits, in
both spellings — `b = b + x` and `b += x`, `b = b - x` and `b -= x` — with a `u128` or an integer
on either side, chains and parentheses included; unary `-b` is `0 - b`. An integer operand is its
64-bit pattern **zero-extended**, the rule a `u128` initializer and a `u128[N]` list element follow:
`b + (0 - 1)` adds 2^64 - 1 — write `b - 1`. A `u128` declaration and a plain assignment take the
whole value (`var a: u128 = c;` and `a = c;` copy all 16 bytes, `var a: u128 = 5;` and `a = 5;` leave
a high word of 0). Every **other**
operator with a `u128` operand — `* / % << >> >>> & | ^ ~`, `*% *| *? +| +? -| -?` and their `OP=`
— is refused by name until it is implemented (`` `*` on u128 'b' is refused - it is not implemented
for u128 yet ``); `lib/bayan.cyr`'s `bayan_u128_*` helpers cover them. A **comparison** — `==`,
`!=`, `<`, `<=`, `>`, `>=` — with a `u128` on either side compares all 128 bits, **unsigned**, against
a `u128` or a zero-extended integer, wherever a comparison is written (a condition, an `&&` / `||`
operand, a value, an if-expression condition): `b < c` is true for `b` 2^64 - 1 and `c` 2^64. A
**truth test** is a comparison with zero, so it reads all 128 bits too: a bare condition (`if (b)`,
`elif`, `while`, `do .. while`, a `for` condition, an if-expression condition), an `&&` / `||`
operand, and `!b` (`b == 0`) — `if (b)` is true for `b` 2^64, whose low word is 0. A `match b` /
`switch (b)` on a `u128` subject compares it on all 128 bits with each arm or case value, an integer
zero-extended (`case -1:` is 2^64 - 1) and a `u128` arm as it is; the subject is read once, before
any arm is tested. A `match n` on an INTEGER subject compares a `u128` arm on all 128 bits too,
the subject zero-extended, as `n == b` does: `match 0 { b => .. }` does not take the arm for `b`
2^64. A `u128` read where an integer is expected — an argument, `var n = b`,
`return b` — is its low word, as it always was. A `u128` captured by a closure is its value, as the
local is (6.7.14; the capture read was the ADDRESS of its env copy, so `c == 5` and `c + 0` were
wrong). A `u128` is not yet a parameter, return or field type: `fn f(v: u128)`, `fn f(): u128` and
`struct S { w: u128; }` are each one error by name (6.7.14, the user's decision D10 (a), 2026-10-16; a trait
member's `fn n(self): u128;` too since 6.7.15, the user's D3),
`` `u128` is not supported as a parameter type yet - pass `*u128` `` (`... as a fn return type yet`,
`... as a field type yet`); pass `*u128` (or the two halves as i64s). Through 6.7.13 a `u128`
parameter compiled as an 8-byte slot holding the low word that compared as a SIGNED 64-bit integer
(`v > 0xFFFFFFFFFFFFFFFF` was true for 0) and whose `&v + 8` was the next frame slot; a return or
field type was `expected identifier, got reserved keyword 'u128'`.
Before 6.7.6 neither spelling carried (both worked on the low word and left the high word alone),
the other operators did the same silently, a comparison read the low words as SIGNED integers, a
truth test and a `match` / `switch` subject (and a `u128` arm of an integer `match`) read the low
word, a plain `b = c` / `b = 5` stored the
low word and kept the old high word, and a `u128` local initializer stored its value into BOTH
halves.

Wrapping ops (`+%` etc.) document intent at the call site that a wrap is
expected — bytes are identical to the bare operator. On a struct, `+% -% *%` call its operator fn as
`+ - *` do (`var r: H = h +% h;` is `H_add`; 6.8.0, a17 — through 6.7.24 a struct over 8 bytes was
refused there as an integer). Saturating and
checked variants compile to calls into `lib/overflow.cyr` helpers
(`_sat_add_i64`, `_chk_add_i64`, etc.). Checked-panic uses `syscall(60, 57)`;
exit code 57 is reserved to distinguish overflow panics from POSIX signal
exits and assert-summary returns.

### Compound assignment: every lvalue (6.7.5)

`x OP= e` takes eleven operators — `+= -= *= /= %= &= |= ^= <<= >>= >>>=` (`>>>=`, the
arithmetic shift, since 6.7.5) — on **every lvalue**: a variable, a subscript `a[i]`, a field at
any depth (`p.x`, `o.i.b`, `a.next.v` through a `*T` field, `h.name.len` through a `Str`, a
slice's `s.len`), through a `*T` local, parameter or global, `self: *T`, a field or element of a
closure capture, and `*p`. A closure captures by value, so `|d| { h.n += d; }` and `a[1] += d`
change the closure's own copy (it persists from call to call; the enclosing fn's `h` is untouched)
and `p.n += d` through a captured `*T` reaches the pointee. A captured NAME is not an lvalue in
the closure: `x += d`, like `x = x + d`, a `for` init or step and `a, x = f()`, is refused naming the
capture — ``'x' is captured by value; a captured name is not assignable in a closure — copy it into a
local (`var x_l = x;`)`` (6.7.11; it said `undefined variable 'x'`, though `x` is readable in the same
body; through 6.7.12 the fix-it's local was always `y`, so a capture named `y` read `var y = y;`). `x = v` is reported at `x`, before `v` is parsed (6.7.11: a whole tuple `v` was refused a
second time). The refusal holds when a GLOBAL has the name too: in the closure the name is the
capture, which a read finds first. Through 6.7.13 every write shape above compiled when a global
`x` existed and stored into the GLOBAL, while a read of `x` in the same body saw the capture (6.7.14). It works in a statement, at
top level, in a classic-`for` step (`for (h.n = 0; h.n < 5;
h.n += 1)` — a field or `*p` step takes `=` too, and a struct-valued field step copies the whole
struct) and, on a local, in a `const fn`. Before 6.7.5 a field, `*p`, `>>>=` and a field or `*p`
`for` step were all syntax errors (`expected '=', got '+'`).

It operates at the place's width and kind, exactly as reading it does: an `i8` / `i16` / `i32`
field or element is loaded sign-extended and stored at its own width (so it wraps there),
`+= -= *= /=` on an `f64` / `f32` place are float operations with the same warnings as
`x = x + e`, `p += n` on a `*T` place steps `sizeof(T)`, and `*p OP= v` works on the element
through a narrow `*T` and on a word otherwise, as `*p` reads (6.7.8; see [Pointers](#pointers)).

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

⚠ **The address is taken first.** A compound assignment computes the lvalue's address ONCE,
BEFORE it evaluates the right-hand side — as `a[i] OP= v` always has — while a plain assignment
`x.f = e` evaluates `e` first and then stores. The two differ only when the right-hand side moves
the lvalue:

```
struct H { n; m; }
var A = H { 10, 0 };
var B = H { 20, 0 };
var GP: *H = &A;
fn repoint(): i64 { GP = &B; return 1; }
GP.n += repoint();             # A.n becomes 11: GP named A when the address was taken
```

From the same start, `GP.n = GP.n + repoint();` reads `A.n` (10), moves `GP`, and writes 11 into
`B.n`.

Refused by name: a compound assignment to a **struct value** — a struct variable (`a += b`, a
local of any size, a by-value parameter or a global) or a struct-typed field (`r.tl += 1`) — which
used to operate on the struct's first word and never call an overloaded `P_add` (13 where
`a = a + b` gives 33): write `a = a + b`. So is the same variable through its address, `*(&a) += b` (6.7.14). Likewise a `bool` (variable or field: its result is not a
bool — write `b = b && c`), a const or an enum constant, and a field of a call's result
(`mk(3).n += 1`: the result is a temporary; a `: *T` call's `gp().n += 1` is a pointer's, 6.7.13). A handle keeps its pointer arithmetic: `p += 1` on a
`*T` steps `sizeof(T)`, and a pointer-mode struct variable or a `Str` is an address.

Since 6.7.6 the same refusal covers the other values that are not one integer or float, each of
which operated on its first word: a **SIMD vector** (`v += w` on an `i64v2` / `f64v2` … local or
parameter added to lane 0 only — use the packed-op builtins), a **typed array** (`var a: i64[4];
a += 8` added to `a[0]`, an `f64[N]` added bit patterns — write `a[i] += b`) and a **slice**
(`s += 1` moved `.ptr` — write `s.ptr += 1` / `s.len -= 1`) — and, also since 6.7.6, a **bare
array** (`var b[N]` — local, global or in static storage — and `stack var b[N]`: `b += 8` added to
its first word; it has no element type, so write the word, `store64(&b, load64(&b) + 8)`). On a
`u128`, `b += x` and `b -= x` are `b = b + x` / `b = b - x`, carrying across all 128 bits; every
other `OP=` on a `u128` is refused (see [`u128` arithmetic](#operators)), and its right-hand side
is not parsed (6.7.11: a `: stack` pair there was refused a second time).

A plain assignment to a whole **typed array** is refused by name too (6.7.6): `var a: i64[4];
a = 8;` (or `a = b`) stored into `a[0]`, silently — assign an element, `a[i] = v`. A bare array's
`b = v` still writes its first word.

An array's name passed to a POINTER parameter is refused by name (6.7.17, the user's decision
D109, 2026-10-22): read as a word the name is its first element, so `fn tp(p: *i64)`, `var a:
i64[4]; a[0] = 5; tp(a)` passed 5 as the address (a fault on every target: 139 on Linux, cxvm's guest
fault, an access violation on Windows). Into any parameter
declared a pointer — a fn's, a method's, a generic's `*T`, a known `&f` through `callptr` /
`fncallN`, a fn pointer declared `*fn( .. )` — from a local, a global, a closure's capture or a
bare `var b[N]`, it is *cannot pass array 'a' to pointer parameter 'p' of 'tp' - an array's name
is its first element; pass &a for its address* — unless the element IS the parameter's pointer
type (the user, 2026-10-22, narrowing D109): `var ap: *i64[4]; tp(ap)` passes element 0, a `*i64`,
as it did through 6.7.16 (and `*Pt[2]` into `*Pt`, a generic's `*T` from any pointer element). An
array of pointers of another type (`*Pt[4]` into `*i64`) or of more stars (`**i64[2]`) is refused.
An untyped parameter still takes the first element (`take(a)`). `&pa` of an array of `*Pt` is a
`**Pt`: into a `*Pt` parameter it is refused as `&hp` of a `*Pt` is — a pointer of another depth.

## Memory

```
var buf[16];
store8(&buf, 65);              # Write byte
var c = load8(&buf);           # Read byte → 65

store16(&buf, 0x1234);         # 16-bit
store32(&buf, 0x12345678);     # 32-bit
store64(&buf, 0x123456789ABC); # 64-bit

var v = load16(&buf);          # Corresponding reads
var v = load32(&buf);
var v = load64(&buf);
```

A load is a value: `load64(&buf);` alone is refused, *the value of 'load64(..)' is discarded* (6.7.17; see the
value builtins under [Functions](#functions), after the reserved intrinsics).

### Where globals land: natural alignment (6.6.13)

A global occupies exactly its own size — `var a: u8[363]` has 363 usable bytes, a
`var x: u8` one — and **every global starts at its natural alignment**:

| Global, by its size                                    | Starts at a multiple of |
|--------------------------------------------------------|-------------------------|
| 1 byte (`u8` / `i8` scalar, or a 1-byte struct)        | 1                       |
| 2 bytes (`u16` / `i16` scalar, or a 2-byte struct)     | 2                       |
| 4 bytes (`u32` / `i32` scalar, or a 4-byte struct)     | 4                       |
| anything else — i64, pointers, f64, `u128`, every array, every other struct | 8 |

So `var a: u8[363]; var lock = 0;` puts `lock` at `&a + 368`, not `&a + 363`, and
`atomic_cas(&lock, 0, 1)` is safe on aarch64. Before 6.6.13 globals were packed at their exact
size: the global after a `u8[363]`, a narrow scalar, an `i32[3]` or a 12-byte struct was
misaligned, and the first atomic on it (`ldaxr`/`stlxr`) died with SIGBUS on a Raspberry Pi 4
and on Apple Silicon (x86 tolerated it). Adjacent narrow globals stay **packed**
(`var a: u8 = 0; var b: u8 = 0;` puts `b` at `&a + 1`), on purpose: an atomic needs only natural
alignment, and a store wider than its global still lands on the neighbour, where a test can
see it, instead of vanishing into padding. Do not reach a global by adding an offset to the
address of the one declared before it; the gap between them is the compiler's.

**A zero global costs memory, not file bytes** (6.7.20). The globals are laid out in two runs, each
in declaration order: first the ones the image holds a value for (`var n = 5;`, `var x: f64 = 2.5;`,
`var t[4] = {1, 2};`, `var p = P { 1, 2 };`), then the strings, then every other global — `var
buf: u8[65536];`, `var n = 0;`, `var g = f();` (zero until its initializer runs) — past the end of
the file. The loader zero-fills them (ELF `p_memsz` > `p_filesz`, Mach-O `vmsize` > `filesize`, PE
`VirtualSize` > `SizeOfRawData`; an `object;` unit's are a NOBITS `.bss`; a `.cyx`'s header carries
their size and cxvm reserves them past the file — format version 2, 6.7.20's a7), so a 64 KiB zero
buffer no longer adds 64 KiB to the executable, and a zero global larger than the 1 GiB output cap
builds. The memory is bounded instead: an image whose code and globals reach 2 GiB is refused
(`globals too large (N/2147483647 bytes of memory)`, naming the three largest globals) — x86 `--pie`
and `shared;` code reaches its globals through a 32-bit displacement. A PE or EFI image is refused
over a `SizeOfImage` of `0x77000000` bytes (1,996,488,704): Windows 11 will not start a larger one
("Access is denied"). A `.cyx` is refused when its code and globals pass cxvm's 8 MiB guest memory
(`globals too large (N/8388608 bytes of memory)`), which cxvm refuses at load too; until 6.7.20 such a
`.cyx` was written — every global in it — and refused only by cxvm. A `.cyx` built by the 6.7.20
`cycc_cx` needs a 6.7.20 cxvm (an older one refuses it: `error: unsupported .cyx format version`);
the 6.7.20 cxvm still runs an older `.cyx`.
Adjacency, packing and the gap above hold within each run, on every target: `var a: u8 = 0; var b: u8
= 0;` puts `b` at `&a + 1`, but `var a: u8 = 1; var b: u8 = 0;` does not put `b` next to `a` (until
6.7.20 it did on cx, whose `.cyx` held every global in declaration order). The order globals are
*initialised* in is unchanged. Under `CYRIUS_DCE=1` a global no surviving code names takes no place at
all (6.7.21; *Kernel Mode*'s dead-code paragraphs), so the globals around it close up: `b`, read only
as `load8(&a + 1)`, is gone, and that load reads whatever comes next.

## Pointers

```
var x = 42;
var p = &x;            # Address of x
var v = *p;            # Dereference → 42
*p = 99;               # Write through pointer
*p += 1;               # 100: a word load, add and store (6.7.5)

# Typed pointers (auto-scale arithmetic)
var buf[64];
store64(&buf, 10);
store64(&buf + 8, 20);
var p: *i64 = &buf;
var a = *p;            # 10
var b = *(p + 1);      # 20 (adds 8 bytes, not 1)

# A narrow pointee is read and written at its width (6.7.8)
var e: i32[2];
e[1] = 7;
var q: *i32 = &e;
*q = 0 - 5;            # stores 4 bytes: e[1] stays 7
*(q + 1) += 3;         # e[1] = 10
var c = *q;            # -5: an i32 element is sign-extended
```

A `*T` variable is an 8-byte address whatever `T` is. **Through a narrow `*T` — `*u8` / `*i8`,
`*u16` / `*i16`, `*u32` / `*i32`, `*f32` — `*p` is the ELEMENT** (6.7.8), exactly as `p[0]` is
([Subscripts](#subscripts-ai-6612-pi-678)): a read loads T's bytes, an iN sign-extended, a uN
zero-extended, an `f32` its 4 bytes typed f32 (`*p + x` with `x: f32` is an f32 add, `-*p`
flips its sign bit); `*p = v` stores T's bytes (an `f64` into a `*f32` rounds to f32, an integer constant
into one warns, a wider integer into a narrow one warns "narrowing"); `*p OP= v` (6.7.5) loads,
combines and stores at that width, so it wraps there (an `f32` combines in single precision). The
pointer is narrow wherever the compiler knows it is one: a name declared `*T` (a local, a parameter,
a global, a closure capture, a generic instance's at its `T`), a field declared `*T` (`*h.p`,
`*self.p`, `*mk(4).p`), a call declared `: *T` (`*f()`, `*g<i16>(k)`, `*o.m()`, and since 6.7.15 — the user's
decision D31, 2026-10-18 — `*fncall0(&f)` / `*callptr(&f)` with the callee written `&f`), `p + n`, `p - n`,
`n + p`, parenthesised, an if-expression whose branches all are, or the dereference of a pointer to
one (`*pp` of a `pp: **T`, below). **Every other operand is a WORD
address, read and written 8 bytes as before**: an untyped name (`var w = p;` is the spelling for a
word through a typed pointer), a `*i64` / `*u64` / `*f64` / `*bool` (`*p` through a `*f64` is the
untyped word as an operand, `*p * 2.0` — `p[0]` is the typed spelling — but `var x = *p;` makes `x` an `f64`, 6.7.23),
and a value that is no longer that pointer: a
bitwise or comparison result (`*(m & p)`), a negation, a call result's untyped field (`*mk(p).n`).
**Through a `*u128`, `*pu` is refused by name** (6.7.15, the user's decision D20, 2026-10-18), as `pu[0]` is — a
`u128` element does not fit one register: read or stored (`var x: u128 = *pu;`, `*pu == a`, an if-expression branch,
`*pu = b`, `*pu += 1`), through any operand the compiler knows is a `*u128` (the list above, `**pp` of a `**u128`
too) it is *cannot dereference 'pu': a u128 element does not fit one register - use load64/store64 on its two
halves*. Through 6.7.14 it read and wrote the low 8 bytes, silently (the high word dropped, or left as it was). An
untyped pointer (`var p = &b;`) is a word address as above, and `*pp` of a `**u128` is the `*u128`.
**`*pp` of a `pp: **T` is a `*T`** (6.7.13, the user's decision D9 (a), 2026-10-15) — through a `**T`
local, parameter, global, closure capture, field, `: **T` call, generic instance or `pp + n`: `*pp + n`
steps `n` elements of `T` and `*pp += n` steps them too, `*pp - *qq` is an element count (refused, as for
any two pointers, when the element sizes differ), `var q: *T = *pp;` / `q = *pp;` are silent, and `**pp`
through a narrow `T` (`**u8`, `**i32`, `**f32`) is the element, read and written at its width. A
`***T`'s `*ppp` is a `**T` (it steps a pointer's 8) and `**ppp` a `*T`. A generic's `pp: **T` called
with no `<..>` takes `T` from a `**S` argument (6.7.14, D40 — *Generic Functions*), and a `ppp: ***T` from a `***S`
(6.7.15, D24). Through 6.7.12 `*pp` was the
untyped word: `*pp + 1` stepped one BYTE, `**pp` read and wrote 8 bytes whatever `T`, and the
declaration warned *assigning non-pointer to typed pointer*. A program may name at most 16383 distinct
pointees of a pointer to a pointer (*too many pointer-to-pointer pointee types (max 16383)*; 126 in 6.7.13). **`**pps` of a `pps: **S` is the
struct S as an argument (6.7.13):** `take(**pps)` into `p: *S` (or a by-value `S` over 8 B) passes `*pps`, as
`take(*ps)` passes `ps` — a `**S` local, parameter, field, global or capture, inside parentheses or written `*(*pps)`
— and a `**Q` of another struct is refused by name (*cannot pass '\*\*ppq' to a parameter of a different struct type*). ⚠
Through 6.7.12 (and 6.7.13 before this) the word `**pps` read — S's first field — was passed as the address: 139 on
x86_64 and aarch64, a cx guest fault, exit 5 on Windows. **Since 6.7.14 `**pp` is the struct value `*p` is at every
use** (6.7.10's decision 6): `var t: S = **pp;` copies, a by-value argument passes the struct (a 1..7-byte one read
byte-exact), `**pp + a` dispatches `S_add`, `return **pp;`, an if-expression branch of 8 bytes or less (over 8 it
is refused, as `{ *p }` is), `l = **pp` — through a `**S` local, parameter, field, global, capture, `: **S` call,
`**(pp + n)` or `***ppp` of a `***S`; and `*pp` reads as the `*S` 6.7.13's D9 (a) made it as a returned value, an
operator's operand and a by-value argument (`return *pp;` from a `: S` fn returns the struct it points at,
`l = *pp + 0` copies it, `bs(*pp)` passes it). **Since 6.7.15 `*pp` is that `*S` as the whole source of a copy
too**, copied through as `l = p` is: `l = *pp`, `G = *pp` (in a fn and at top level), `*q = *pp`, `**qq = *pp`, a for
step, and in a fn `var t: S = *pp;` / `(*pp)` copy the struct `*pp` points at — **and since 6.7.16 a top-level `var G:
S = *GPP;` too** (`(*GPP)`, `*gpp()`, `*W.pp`; in the declaration zone and after the first statement, at every size: the
user's D17 (a), 2026-10-19 — through 6.7.15 G was a handle on the struct, and a `**Q`'s `*GQQ` into an `S` global
compiled; it is refused by name now, and so is a `**S` global declared below G, as `*P` is — at 8 bytes or less when a
declaration below stores it at run time, 6.7.16); into a `*S` or a handle
`q = *pp` stays the rebind `q = p` is; a `**Q`'s `*qq` into an `S` is refused by name (*cannot copy '\*qq' into a
variable of a different struct/vector type*). **Since 6.7.16 a struct-typed FIELD destination copies too:** `o.s =
*pp`, `G.s = *pp`, `w.s = *pp` through a `*W`, `o.s = (*pp)`, a for step and a top-level `G.s = *GPP` copy the struct
`*pp` points at, as `o.s = p` does; a `**Q`'s `*qq` into an `S` field is refused by name (*cannot copy '\*qq' into a
struct field of a different struct type: 's'*), and a `*S` field (`o.ps = *pp`) takes the pointer. ⚠ Through 6.7.14
the first four stored the pointer word into the first field (the rest stale), the field destination through 6.7.15,
and the declaration bound `t` to the struct as a handle. `**pp = u` copies the struct and `**pp OP= v` is refused, as
through a `*S` (*A store through a `*S` copies the struct*). ⚠ Through 6.7.13 `var t: S = **pp;` bound a handle to S's
first field (139 on x86_64 and aarch64, cx 0, Windows 5), a 3-byte `**ppc` read 8 bytes, `**pp = u` stored one word
and `**pp += 10` added to S's first field.
Through a pointer to a STRUCT (`p: *S`) `*p` is the struct value (6.7.10) and `*p = v` copies the struct
(6.7.11 — see *A store through a `*S` copies the struct*).
`n + p` on a `*u8` / `*i8` is that pointer, as `p + n` is (6.7.9): `*(1 + p)` is the element,
`var q: *u8 = 1 + p;` is silent and `(1 + p) - q` is a pointer difference, refused when `q` points
at another size (before 6.7.9 a one-byte `n + p` was no typed pointer: that declaration warned and
the difference was a byte count). A pointer to a one-byte STRUCT (`pb: *B1`) is such a pointer too
(6.7.11, the user's decision of 2026-10-13): `m + pb` and `0 + pb` are that pointer, `var r: *B1 = 1 +
pb;` is silent and `(1 + pb) - q32` is refused as `(pb + 1) - q32` is (through 6.7.10 the
difference was a byte count and the declaration warned). So is `&x`, a byte address, on either side
of `+` (6.7.11, the user's decision of 2026-10-13): `n + &x` is the pointer `&x + n` is, so
`var r: *u32 = 4 + &B;` is silent and `(4 + &B) - q32` is refused (through 6.7.10 the first warned
and the second was a byte difference). `load8` / `store16` / … stay valid for an
explicit width. **`&x` takes the address of a NAME** — a local, a parameter, a global, a closure
capture or a fn — never of a field or an element: `&x.f` (6.7.13, the user's decision D3 (b),
2026-10-15) and `&a[i]` are refused by name. An element is `&a + i * sizeof(T)` (or `p + i`); a field is its
base's address plus [`offsetof(T, f)`](#field-offsets-offsetoft-f-6721), and since 6.7.21 (with the user's D7)
the refusal says which base x is: a struct value *write `&o + offsetof(Bone, rot.y)`*; a `*T` *'p' is a
'\*Bone': `p + n` steps n records and `&p` is the pointer's own address; add `offsetof(Bone, rot.y)` to an untyped
copy (`var a = p; a + offsetof(Bone, rot.y)`)*; a handle (its slot holds the address) *write `h +
offsetof(Bone, rot.y)`*; anything else both readings. Through 6.7.20 it said *write `&x + offset` or reach it
through a `*T`*, right for a value only: read for a `p: *Bone`, `p + 40` steps 40 records and `&p + 40` is 40
bytes past p's own slot (since 6.7.21 `&p + 40` warns, and `p + 40` does when it is stored into a `*U` of another
record — below; handed to `store32` it stays silent). A field is also reached through a pointer (`var p: *S =
&x; p.f`). Through 6.7.12 `&x.f` failed to parse at its `.` (`expected ')', got '.'`). ⚠ Before
6.7.8 every `*p` loaded 8 bytes and every `*p = v` / `*p OP= v` stored 8, whatever `T`: `*q = 5`
through a `*i32` zeroed the next element, `*p = 1.5` through a `*f32` stored 1.5's f64 bits as a
word, `*s` on a `*u8` string read eight characters. `T` must name a type
([Type names](#type-names-6616)). **`p + n`, `p - n`, `p += n` and `p -= n` step
`sizeof(T)` elements, wherever `p` is declared** — a local, a parameter, a global, a
closure capture, a struct field or a fn result: `*u8` / `*i8` step 1, `*i16` 2, `*i32` /
`*u32` / `*f32` 4, `*i64` 8, `*Pt` `sizeof(Pt)`, a pointer to a pointer 8. A `*T` value
is a pointer, not a `T`: `p + 1` on a `p: *f32` parameter is address arithmetic (not a
float add), and on a `p: *Pt` parameter it is not `Pt`'s `+` overload — `p.x` still reads
through it. To step in bytes, use an untyped address (`&buf + i * 4`, or `var q = p;`).
Two spellings that step records or a slot where bytes were meant warn (6.7.21, the issue's warnings with the user's
D7; text only, nothing compiles differently): a `*T` with T a struct plus or minus an integer, stored into a `*U` of
another struct or of another element size — `var q: *Q4 = p + 36;` with `p: *Bone` is 36 Bones on (*'\*Bone' + n
steps n whole records (52 bytes each), stored into a '\*Q4' - for a field's address add `offsetof(Bone, f)` to an
untyped copy (`var a = p; a + offsetof(Bone, f)`)*, the copy named after the `*T` operand) — at every site the
non-pointer warning below covers (a declaration, a declaration-zone global, an assignment to a local, parameter or
global, a `for` step); and `&p + n` / `&p - n` / `n + &p` with `p` a typed pointer or a struct handle, which is n
bytes from p's own slot (*'&p' is the address of the pointer 'p' itself, not of the 'Bone' it points at - ...*).
Neither warns on a `: *Q4` fn's `return u + 36;` of an untyped `u`, `&o + 40` of a struct value, a same-struct `p +
1`, `p - q`, a step of a scalar pointer (`p + 4` of a `*i32` or a `*i64`, stored into a `*Q4` or a `*u8`), or a
literal 0 step (`p + 0`, `&p + 0`: no offset, as the non-pointer warning exempts a literal 0); an untyped copy's
`u + 36` stored into a `*Q4` gets the non-pointer warning below instead, as designed.
`n + p` steps like `p + n`. A narrow scalar — a `u8` / `i8` / … / `i32` local, global or parameter —
is an integer, never a pointer: `w - q` is `n - p`, `w + q` steps `q`'s `sizeof(T)`, and
`var r: *u32 = w;` warns. (Through 6.7.10 a narrow LOCAL was a one-byte pointer to these rules:
`w - q32` was refused as a pointer difference, `var r: *u32 = w;` was silent, and with `q: *i32`
`w + q` added `w` unscaled — `q` + 1 for `w = 1`.) `q - p` of two pointers with the same element size is the number
of elements between them (`(q - p) / sizeof(T)`, a plain integer); two pointers with
different element sizes (`*i64 - *u8`, `*Pt - &buf`) are a compile error — there is no
honest unit — so subtract plain addresses for a byte count. A call's result is a pointer
only when the fn declares `: *T`; `f(p) + 1` adds 1 whatever `p` is — and through a fn pointer only
when the callee is written `&f` (6.7.14: `fncall0(&gp) + 1` steps one `T`, as `gp() + 1`). So is every other value
computed FROM a pointer a plain integer: a comparison, `&&` / `||`, `* / % << >> >>>`, `& | ^`,
the saturating / checked `+| +? -| -?` (integer operators: `q +| 1` adds one byte, and the sum is
no pointer), unary `-` / `~`, `p?`, `await f`, an operator fn's result (unless the operator fn declares `: *T`:
then, as its free call `V_add(v, p)` does, it steps by `T`) and a field that is no `*T` — `(x == p) + 1`,
`(k * p) + 1`, `(m & p) + 1`, `(-p) + 1` and `mk(p).n + 1` add 1, and such a value assigned to a
`*T` warns "assigning non-pointer to typed pointer". (Before 6.7.9 the pointer's step leaked
through them: with `p: *i32`, `(x == p) + 100` was 401; before 6.7.11 through `await f` too, in a
coroutine or not: with `f: *i32`, `(await f) + 1` added 4, and `+| +? -| -?` handed their sum the
left operand's step: with `q: *i32`, `(q +| 1) + 1` was `q` + 5 bytes, now + 2 — the user's decision
of 2026-10-13.) (Before 6.6.17,
`q - p` scaled `q`'s partner and read garbage, `n + p` stepped 1, and a call's result kept
its last argument's step.)
That warning fires at every `*T` site (6.7.13, the user's decision D18 (a), 2026-10-15): a declaration in a fn,
after the first top-level statement and in the declaration zone, and an assignment to a `*T` local, parameter or
global — a classic-for step's too (6.7.16: `for (..; ..; p = 7)` into a `*T` said nothing through 6.7.15; a compound
step `p += 1` is never warned, as the statement is not). Through 6.7.12 a declaration-zone `*T` global (`var p: *i64 = x;` before the first statement) and an
assignment to a `*T` local or `p: *T` parameter of a scalar `T` (`p = x;`, `p = 3;`) were silent. The literal `0`
alone is a null pointer and never warns: `var p: *T = 0;`, `p = 0;`, `G = 0;` (through 6.7.12 the declaration in a
fn and the assignment to a `*Struct` local or a `*T` global warned on it) — under parentheses that wrap it whole
too, `(0)`, `((0))` (6.7.16; through 6.7.15 each warned), while `(0) + 1` is judged as any value is. A string literal alone is its literal's
address and never warns either, into any `*T` (6.7.14 for a byte pointer — `var s: *u8 = "abc";`, `t = "xyz";`, a `*i8`,
a parameter, a global, in the declaration zone, each warned through 6.7.13; 6.7.15 for every other `*T`, the user's
decision D59, 2026-10-18 — `var s: *i64 = "abcdefgh";`, `*f64`, `*i32`, a one-byte struct's `*B` warned through
6.7.14). So is the literal plus or minus one integer operand (an integer or char literal, or a single name), and the
literal under parentheses that wrap it whole (6.7.15): `"abc" + 1`, `"abc" - n`, `("xyz")`, `(("x"))`, `("abc") + 1`
— through 6.7.14 each warned. Any other expression with a string in it (`"abc" + x * 2`) is judged as any value
is. A call declared `: Str` (a fn, or a method on a name) into a `*Str` is the header's address, the whole value
up to the `;`, and never warns (6.7.16): `var p: *Str = str_from("ab");`, `GP = h.clone();` into a `*Str` global, a
zone `var G: *Str = str_from("x");` — through 6.7.15 each warned, where `q = str_from("ab");` into a `*Str` local did
not. So is every other value whose declared type is `Str`: a `: Str` field (`h.name`, nested `w.h.name`), a `Str`-typed
name (`var a: *Str = GS;`), a field or a method of a call's result (`mkh().name`, `mkh().nm()`), and each of them under
parentheses that wrap the value whole (`(h.name)`, `((str_from("x")))`) — `var f: *Str = h.name;`, `GZ = h.name;` and the
zone's `var G: *Str = GW.h.name;` warned through 6.7.15 (the local's `l = h.name;` did not), and a wrapped value warned
into the local and into a handle too (6.7.16).
A `Str` handle's name is quiet too (6.7.16): `var p: *Str = GA;`, `GQ = (GA);` with `GA` a `Str` handle global — in a
fn, after the first statement, in the declaration zone — and a closure's captured handle warned through 6.7.15, where a
handle local did not.
A field of any other type (`h.n`) and a value its parentheses do not wrap
whole (`(h.name) + 0`) are judged as any value is. Any other struct's call keeps the warning (a struct of 8 B or less is returned as its word) — into a `*T` local
or a `p: *T` parameter as well (6.7.16: `p = str_from(..);` into a `*P` local, a `*i64` or a `p: *P` parameter, `h =
mkq();` into a `*Str`, `h = mkh().n;` and `h = str_from(..) + 0;` were silent there through 6.7.15, while the declaration
and the global warned); a struct call into a handle (`var a: P3 = ..`, no `*`) is a rebind at any type and never warns.
A value refused by name — `p = &a[1];` (*&a[i] is not supported*), a struct result over 8 bytes (D14) — is
not warned about as well.
⚠ Before 6.6.17 the step depended on where `p` was declared: a local `*i8` / `*i16` /
`*i32` stepped 1 and every other local `*T` 8 (`*u8` too), a parameter or a captured
`*T` 1, a global 8 in the leading declaration block and 1 / 2 / 4 / 8 by `T` after the
first statement, and `p += n` 1 everywhere. No source in the ecosystem declared a `*T`,
so the rule changed without a transition error.
⛔ Before 6.6.16 a **local** `var p: *i8` / `*i16` / `*i32` was stored in 1 / 2 / 4
bytes, truncating the address: `p == &buf` was false and `load8(p + 1)` crashed.

**`&p` of a pointer is the slot that holds it** — a `*T` local, global or parameter, an untyped
impl `self` — so `load64(&p)` is `p` and `store64(&p, o)` re-points `p` (6.7.9). ⚠ From 6.6.6 to
6.7.8 a `*T` PARAMETER whose `T` is a struct over 8 bytes was the exception: its `&p` was `p`
itself, the pointee, so `load64(&p)` read the struct's first field and `store64(&p, o)` wrote `o`
into the caller's struct. (A by-value struct parameter is its own copy, so its `&q` is the copy's
address — see [Returning a struct by value](#returning-a-struct-by-value-v666).)

`*T` is also a struct or union **field** type and a fn **return** type (and a multi-value
return element) — `struct PH { name: *Str; }`, `fn first(q: *Q): *Pt`. Either is an 8-byte
pointer whose value steps `sizeof(T)` like any other, so it binds to a `*T` local without a
warning. A field may point at the struct being declared or at one declared below it
(`struct Node { val; next: *Node; }`, two structs pointing at each other); it steps the
complete struct's size. A pointer to a generic instance (`*Box<i32>`) steps the instance's
size, `sizeof(Box<i32>)`. Before 6.6.17 both positions were the parse error
`expected identifier, got '*'`. Such a field's type arguments are checked AT THE FIELD, once,
whether or not the field is used, as a `b: Box<Zork>` field's are: `p: *Box<Zork>` is "unknown type
'Zork' as a type argument" and `p: *Box<1>` "a type argument is a type name, got number 1" — a
struct declared further down is a name there, so `*Box<B>` / `*Box<A>` still point
two structs at each other (6.7.15, the user's decision D8 (a), 2026-10-18; through 6.7.14 the list was
read only at a use, so an unused field compiled). A `**G<..>` field (two stars or more) mints its instance after
the struct's closing `}`, under the struct's own type arguments: `qq: **Box<Pt>`, `p: **Box<A>` inside `A`,
`struct HG<T> { qq: **Box<T>; }` and `struct LL<T> { next: **LL<T>; }` compile, and `*h.qq + 1` steps the
instance's size. (Through 6.7.15 such a field minted the instance in the middle of the struct's own fields: one it
named first lost its fields — *unknown field 'v' on struct 'Box$Pt'* — and a generic struct's own-T field was
*unknown type 'T' as a type argument*.) A field of two stars or more points at a struct declared below it as the
one-star field does (6.7.16, the user's D103, 2026-10-20): `struct A { k; p: **B; } struct B { x; }`, `p: **Box<B>`,
`***B`, and two structs pointing at each other through `**B` / `**A` compile, `*a.p + 1` steps `sizeof(B)` and
`var q: *B = *a.p;` / `**a.p` read through it; a by-value `B` field below is still refused. (Through 6.7.15 the field
was refused at its struct, *type 'B' is declared after its use* / *unknown type 'B' as a type argument*.)

A `*Struct` variable — a local, a global or a parameter — takes **dot syntax**: `p.val`,
`p.val = 3`, `p.next.val`, `p.m(..)` read and write through the pointer, and `p = q` rebinds
the pointer (it never copies the struct). So does the result of a fn declared `: *Struct`
(`first(h).next.val`, `first(h).m(..)`), and since 6.7.11 that of a METHOD declared `: *Struct`
(`h.get().b`, `h.get().m(..)`, through a `dyn` too). Before 6.6.17 only a parameter did; a `*Node`
local or global was "no struct type in scope", and such a call's result "does not return a struct"
(a method's until 6.7.11). In a generic instance a `var t: *T` local is a `*S` wherever T is bound to
the struct `S`, as the `p: *T` parameter is: `t.y`, `t.y = 4` and `t.m()` reach the pointee (6.7.15;
it was "no struct type in scope for 't'"). At a scalar T it stays a plain pointer stepping `sizeof(T)`.
A struct VALUE assigned to a `*Struct` local or parameter copies INTO the pointee (`p = l`,
`p = mk(..)`), and `l = p` copies the pointee into the struct value `l`, at every size (6.7.10 —
see [Where a struct lives](#where-a-struct-lives-v665)).

A field chain goes **through** a pointer field to a struct the way `p.val` does: `a.next.val`, `a.next.next.val = 3`, `a.next.twice()`, from a local, a global, a
parameter, a closure capture, a call result (`mk().first.next.val`) or a longer chain, in a fn
and at top level. (Before 6.6.17 it was `expected ';', got '.'`.) A generic struct's `p: *T` field
does too wherever its instance binds T to a struct: `b.p.y`, `b.p.y = 3` and `b.p.m()` with
`b: Pb<Pt>` (`struct Pb<T> { p: *T; n; }`), and `b.p.y` inside `fn g<T>(b: Pb<T>)` at `g<Pt>` (6.7.15;
the chain stopped at `b.p`: `expected ';', got '.'`). A `.name` past a field that is no struct — `w.n.b` with `n` an
i64, an `f64`, a narrow integer or a `bool` — is refused once, at the name, *field 'n' is not a struct: it has no field
'b'*, a read, a store and a compound store alike (6.7.16; a read was *expected ';', got '.'*, a store added *undefined
variable 'b'*); past a field whose type its own declaration refused (`p: Later`, `Later` declared below), that
declaration's error is the one.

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

var p = Point { 10, 20 };           # Positional — fields in declaration order
var q = Point { x: 10, y: 20 };     # Named — any order, every field required
var sum = p.x + p.y;    # 30
p.x = 42;               # Field assignment
p.x += 8;               # 50: every compound operator, at the field's width (6.7.5)

# Nested structs
struct Rect { tl: Point; br: Point; }
var r = Rect { 0, 0, 10, 5 };
var w = r.br.x - r.tl.x;   # 10
var a = Point { 1, 2 };
var r2 = Rect { a, 10, 5 };  # a nested field also takes a whole struct value (v6.6.12)
```

A struct's (and a union's) fields are separated by `;`; the last one may omit it (`struct Point { x; y }`).
A missing `;` between two fields is one error at the second, a line break being no separator (6.7.16, the
user's decision D69, 2026-10-20): `struct P { a b }`, `struct Q { x: i64 y: i64 }` and one field per line
with no `;` are `expected ';' between struct fields` (`... union fields`), once per declaration. ⚠ Through
6.7.15 each compiled, every field at the offset the separated form gives. A `,` is no field separator
(*expected identifier, got ','*).

A field name is declared once per struct or union. A second declaration of a name is reported as a
fn defined twice is (6.7.20, the user's decision D6, 2026-12-12): a **warning** naming the field and
both positions, and under `--strict` (`cycc --strict`, `cyrius build --strict`, `[build] strict =
true`) an **error** at the second declaration:

```text
warning:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12) — a name reaches the FIRST field
error:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12): under --strict a field name is declared once (rename one)
```

The layout is unchanged — `struct D { x; x; }` is 16 bytes, each field keeps its bytes — and the
name reaches the **first** field: `d.x`, `#derive(accessors)`' `D_x` / `D_set_x`, and
`#derive(Serialize)`'s key, writer and both decoders (6.7.20's a1). A later field of the name is
reached by its offset or a positional literal only (`D { 5, 7 }`): a named literal cannot name it
(`D { x: 5 }` is *missing struct field in initializer*, `D { x: 5, x: 7 }` *struct field
initialized twice*). A generic struct is reported once, at its definition. ⚠ Through 6.7.19 it
compiled silently under every flag; `d.x` was already the first field, but the pairs-form decoder
filled both fields from the one key, the writer wrote the key once per field, and the accessors
were defined once per field, the last — the second field — winning.

Both forms initialise a global anywhere at top level and a local in a fn. Before 6.7.14 the **named**
form was refused in the declaration section (top level, before the first top-level statement):
`undefined variable 'x'`. The named form takes no nested struct field (*named init not supported for nested struct
fields — use positional*), but a `Str` field is one handle slot, not a nested struct: `V { s: a, n: 1 }` compiles as
`V { a, 1 }` does, with the same `Str` field checks (6.7.17, the user's decision D21, 2026-10-22; through 6.7.16 it
was refused as a nested field).

The elements are separated by commas; a trailing comma is allowed (`Point { 10, 20, }`). A missing
comma is one error at the second element, in either form and every position (6.7.15, the user's
decision D1 (a), 2026-10-18): `var q = Point { 10 20 };` and `var q = Point { y: 20 x: 10 };` are
`expected ',' between struct literal elements`. ⚠ Through 6.7.14 both compiled, the values landing
where the commas would have put them. An attribute word there opens no element:
`Point { 10 #deprecated 20 }` is `unexpected #deprecated` (6.7.19; it was called a missing comma). A
tuple literal's missing comma is the same one error, named for the tuple: `var t = (1, 2 3);` is
`expected ',' between tuple literal elements` (6.7.16; 6.7.15 said "struct literal"). A positional
literal sets every leaf: one short of a field (`Point { 10 }`, `Rect { 0, 0 }`) is
`missing struct field in initializer` at its `}`, as the named form short of one is (6.7.16; through
6.7.15 `unexpected '}'`). A field of no size (an empty struct `e: E`, `e: E[3]`, `e: i64[0]`) has no leaf,
so it takes no element, first, last or between two others: `struct S { k; e: E; }` is `S { 5 }`. Only a
value of its own struct is its element (`S { 5, e0 }`) (6.7.22).
The named form leaves it out too (6.7.22, the user's decision f5, 2026-12-18): `S { k: 5 }` is the whole literal, where
through 6.7.21 it was *missing struct field in initializer*, with no way to name `e`. A field with bytes left out is still
that error.

**A struct literal is an initializer.** It is the whole initializer of a declaration (`var p = P { .. };`,
`var p: P = P { .. };`), and nothing else: as an assignment's right side (`G = P { 5 };`, a local, at top
level), an argument (`f(P { 5, 6 })`), an operand, a nested literal's element (`W { P { 2 } }`), a
`return` value or a statement it is one error by name — a generic `Box<i64> { .. }` alike (6.7.14, the
user's decision D12 (a), 2026-10-16), and as a generic's argument too: `g(P { 2, 4 })` is the literal's error, not the
refusal of the `i64` call it would make (6.7.17; through 6.7.16 a bounded `g` asked for `impl Show for i64`, a stub
said it "has no i64 (or other scalar) instance"):

```text
error:<source>:3:21: a struct literal is an initializer: declare `var t: P = P { .. };` and assign or pass t
```

Declare the local and assign, pass or return it (`var t: P = P { 5 }; G = t;`). Parentheses around
the whole initializer are transparent: `var q: P = (P { 5, 6 });` is the literal initializer, in a fn
and at top level. Through 6.7.13 every one of these, the wrapped initializer too, was `undefined
variable 'P'` followed by two to five invented errors. A wrap left unclosed (`var q: P = (P { 5, 6 };`)
is the one error `expected ')', got ';'` (6.7.15; 6.7.14 reported the initializer rule at `P` first).
A literal whose name is nothing — no struct, variable or fn (`var x = Q { 1 };`, a missing include) — is the one
error `undefined variable 'Q' (missing include or enum?)` at its name, the literal stepped and `x.a` adding none;
through 6.7.15 the `{` added "expected ';', got '{'", and in a fn up to three more (6.7.16).

A tuple (`(i64, f64)`, 6.7.7) is an anonymous struct of 8-byte slots named `0`, `1`, …: what this
section says about a struct value holds for it. See [Tuples](#tuples).

A positional literal fills the **leaves** of the struct in declaration order, descending into
every nested struct field (at any depth), and writes each leaf at its own offset and width. For
a nested struct field it also takes a whole struct **value** of that field's type — a local, a
parameter, a global, a struct-typed field (`b.v`), a call, method or operator returning it, or
(since 6.7.17) a dereference `*pq` of a `*T` (`*pp` of a `**T` too, wrapped or not) — copied byte for byte. Through
6.7.16 a dereference was a word carried into the field's first leaf: `Box { *pp, 5 }` with a 16-byte field was
"missing struct field in initializer", and another struct's word filled the leaf silently (refused by name now, as a
name of that struct is). A value whose type is the FIRST field of the nested struct fills that
inner struct (`struct Outer { t; b: Box; }` with `struct Box { v: Point; n; }`:
`Outer { 1, a, 4 }`), and a struct of any other type is a compile error naming both. At top
level a call returning a 9-16 byte struct has no frame to land in and is refused by name (call
it inside a fn).

⚠ Before v6.6.12 a nested field was flattened at **8 bytes per inner field**, whatever the inner
fields' widths, and never descended further: `struct HO { o: Odd; t: i8; u: i32; }` with
`struct Odd { a: i8; b: i16; }` (8 bytes) had its literal write 13 bytes past the object — over
the next global, or the calling fn's frame — and a struct nested two levels deep took the wrong
number of values. Both were silent, on every target.

A field takes every compound operator (6.7.5): `p.x += 1`, `r.br.x *= 2`, `n.next.val -= 1`, an
`f64` field's `p.x *= 2.0` as a float operation — see
[Compound assignment](#compound-assignment-every-lvalue-675). A `bool` field (`b.ok += 1`) and a
struct-typed field (`r.tl += 1`: a struct value is not an integer) are refused by name, as a bool
or struct variable is.

### Field chains and call results (v6.6.12)

A field chain reaches any depth, for reading and writing, through a local, a global, a by-value
parameter or a `*T` parameter alike: `n.v.v.x = 3;`, `var r = h.w.v.v.y;`. A `.field` also
applies to a **call** that returns a struct, in any expression position and as a bare
statement, and chains on from there:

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

Inside a fn the result lands in a frame temporary and the field is read from it, exactly as for
a named struct: the same widths, sign-extension and `f64` typing. A method applies to the result
itself (`mk(3).total()` calls `Box_total`, as a value or as the statement `mk(3).total();`) and,
since 6.7.0, to a nested field of it (`mk(3).v.sum()` calls `Pt_sum` with the field's address, as
`b.v.sum()` does — see *Traits and impl blocks*). At top level there is no frame:
`var G = mk(3).n;` is refused by name — call it inside a fn — and so is `mk(3).n = 5;` there (a method's
`b.mk(4).n = 5;`, `mk(3).p[0] = 5;`), once (until 6.7.14 each was also reported a second time; a method's
`b.mk(4).p[0] = 5;`, and the values `var x = mk(3).p[0];` / `var x = b.mk(4).p[0];`, until 6.7.15). A field of a call to a fn that
does not return a struct is refused too, and so is an assignment to a result's field
(`mk(3).n = 5;`, `mk(3).n += 1;`, and a method's, `b.mk(4).n = 5;` — which was
`expected ';', got '='` until 6.7.5): the result is a temporary. A field of a call to a fn defined nowhere
(`undefd().n += 1;`, `var x = undefd().n;`, the `for` step `undefd().n += 1`) is *undefined function 'undefd'*,
once, at the name — an error, which `--allow-undef` does not downgrade (6.7.15; it was `expected ';', got '.'`, the
step `expected '=', got '('`, and the fn was named only by the end-of-compile refusal). The same holds after a plain
call to it (`undefd(); undefd().n += 1;` — 6.7.16; it was *cannot take a field of the result of 'undefd': it does not
return a struct*); the plain call keeps its own end-of-compile refusal. An explicit-generic call of a name defined
nowhere — `nofn<i64>(1)`, with or without a `.f` / `.m(..)` / `[i]` after it, as a statement too — is *undefined
function 'nofn'* the same way, once, at the name (6.7.16; its type arguments were read as comparisons: *undefined
variable 'i64'*, *expected ';', got '>'* — as a statement *expected '=', got '<'* first), when every name between the
`<` and `>` is a type here — or is nothing here at all (`nofn<Nope>(1)`, 6.7.20: comparisons do not chain, so
`nofn < Nope > (1)` is no expression; through 6.7.19 it was those three lines). A `,` between such names reads as type
arguments only at the statement's own level (`return nofn<A, B>(1, 2);`) — in any statement block: an `if` / loop /
`else` / `do` / `defer` / `@unsafe` / bare / match-arm / case-label / `for .. in` / closure body (6.7.20; outside an
`if`'s, a loop's and a fn's own it was *expected '=', got '<'*); inside a bracket, `take2(a < B, C > (d))`, or a struct
literal's braces, `P2 { a < B, C > (d) }`, it stays two comparisons. Under `--syntax-only` it is accepted, its arguments and its `.m(..)` chain parsed (6.7.20; a
grammar error in them passed, and `f<Sq>(p)` with `f` and `Sq` both a sibling module's was *expected ';', got '>'*).
Under `cyrius lint`'s
`--syntax-only`, where that fn is a sibling module's, `gp().n = 5;` and the step `gp().n += 1` are accepted, their value
still parsed (6.7.15; they were *the result is a temporary*, which only a callee this file defines as returning a
struct by value earns) — and so are they when `gp` is defined here as `fn gp(): *Foo` with `Foo` a sibling module's
struct (6.7.16); a `: Foo` result by value, a `: **Foo` and a `: *i64` keep the refusal, and so does an enum variant's
constructor called in a fn above its enum (`Some(5).n = 1;` — defined here, not a sibling's: 6.7.16, it was accepted
there and refused with the enum above). The cx compiler accepts them
too since 6.7.16: `cycc_cx --syntax-only` refused every call to a fn the file does not define (*undefined function(s)
called (cx backend)*). Under the flag it writes no `.cyx`, and, having no reachability data, it also accepts a
reachable such call, which the native compilers refuse there. Without the flag it still refuses the call, naming
each fn once. A call declared `: *Struct` returns
no temporary but a pointer, so a field of its result IS an lvalue (6.7.13, the user's decision D8 (a),
2026-10-15): `gp().n = 5;`, `gp().m += 5;` (the address computed once), `gp().h.n = 5;`, `gpg<H>().n =
5;` and a method's `o.gp().n = 5;` store through the returned pointer, as `var p: *H = gp(); p.n = 5;`
does — through 6.7.12 they were refused as a temporary. Each is a classic-`for` step too (`for (..; ..;
gp().n += 1)`, `o.gp().m = i`; 6.7.14 — it was `expected '=', got '('`), and as a step a by-value result is
the same one refusal. An untyped `var p = gp();` is still an untyped word (`p.n` needs `var p: *H = gp();`).

⚠ Before v6.6.12 a chain stopped after two levels — `n.v.v.x` was the syntax error
`expected ';', got '.'` — and a `.field` after a call was `expected ')', got '.'` in every
position; `var s = mk(3).n + 1;` also typed `s` as `Box` and looked for an undefined `Box_add`.
All of these were loud: nothing compiled wrong.

A **method's** result takes `.field` and `.method(..)` the same way, chained to any depth, as a
value or as a bare statement (since 6.6.17): `var u: Str = s.clone().cat(t);`,
`p.bump().bump().sum()`, `p.big().c`. Each link's result is held like a call's (a frame
temporary), so the receiver is untouched. A method declared `: *Struct` is a pointer, as a free
call's `*Struct` result is: `h.get().b`, `h.get().q.b`, `h.get().m(..)` read and call through it, in
a fn and at top level (6.7.11; it was refused, "it does not return a struct"), and `h.get().b = 5;`
stores through it as `get2(&h).b = 5;` does (6.7.13; both were refused as a temporary). At top level a chain on a struct-returning method is refused by
name, as a call result's field is, and a chain on a method that returns neither a struct nor a
`*Struct` is `cannot take a field of the result of 'T_m': it does not return a struct`. Before 6.6.17
the `.` after a method call was `expected ';', got '.'` in every position.

### Field types (v6.6.10)

A field is untyped (`x;`, 8 bytes, i64) or annotated `x: T`, where `T` is one of:

| `T` | Bytes | Notes |
|-----|-------|-------|
| `i8` / `i16` / `i32` | 1 / 2 / 4 | Narrow and **signed**: `p.x` sign-extends. |
| `i64` | 8 | The same as no annotation. |
| `u8` / `u16` / `u32` | 1 / 2 / 4 | Narrow and **unsigned** (6.7.10): `p.x` zero-extends, and a write or an `OP=` stores only the field's bytes, so it wraps there (`c.r = 250; c.r += 10;` gives 4). |
| `u64` | 8 | |
| `f64` | 8 | **Typed** — `p.x + p.y`, `p.x * 2.0`, `-p.x` and `p.x < p.y` are float operations. |
| `f32` | 4 | Typed (single-precision arithmetic): its binary32 bits (6.7.10). |
| `bool`, `cstring`, `Result`, `Option`, `Tagged`, an enum | 8 | An enum may be declared before or after the struct. `bool` since 6.6.16 (it was refused). |
| a struct or union | its size | Stored **inline**. It must be declared ABOVE the struct that uses it. |
| `Vec` / `Vec<T>` | 8 | A handle. A bare `Vec` is the file's own `struct Vec` / `union Vec` when one is declared above the field; declared below it, the field is refused by name (6.7.13, below). |
| `*T` (any type name `T`) | 8 | A pointer: `p.f + n` steps `sizeof(T)` (see [Pointers](#pointers)). Since 6.6.17. |
| a tuple `(T1, T2, ..)` | 8 × elements | Stored **inline**, an anonymous struct of 8-byte slots: `h.p.0`, `h.p = (1, 2);`. Since 6.7.7 — see [Tuples](#tuples). |
| an array `T[N]` | N × `sizeof(T)` | Stored **inline**: `w: f32[12];`, its elements `s.w[i]`. Since 6.7.22 — see [Array fields](#array-fields-name-tn-6722). |
| `dyn Tr` | 16 | Two opaque words, stored inline; formed or copied whole (`h.o = &p;`) and called through (`h.o.m()`). A struct local holding one is declared with its value. Not in a generic struct, a union or a `#derive`d struct. Since 6.7.8 — see [Trait objects](#trait-objects-dyn-678). |
| a type parameter of the struct being declared (`struct Box<T> { v: T; }`) | per instance | |

⚠ **The field widths are layout (and ABI), and they are packed** — every field sits right after
the one before it, with no padding, the rule `i8` / `i16` / `i32` fields have always followed
(`struct { a: i8; b: i64; }` is 9 bytes). Since 6.7.10 `u8` / `u16` / `u32` and `f32` follow it
too; through 6.7.9 each took 8 bytes (an `f32` in the low half), so a struct that declares one
changed size and field offsets:

```cyrius
struct C4 { r: u8; g: u8; b: u8; a: u8; }    # 4 bytes (32 through 6.7.9)
struct UB { a: u8; b: i64; }                 # 9 bytes, b at offset 1 (16, b at 8)
struct F2 { x: f32; y: f32; }                # 8 bytes (16)
union  UU { a: u8; b: u32; c: f32; }         # 4 bytes (8)
```

Everything that keys on a struct's size follows the new one: `sizeof`, a `*C4` steps 4, `C4[2]`
is 8 bytes, and the by-value class (a struct of 8 bytes or less is passed and returned in one
register, one of 9-16 in two) with what keys on it — `dyn`'s `self: T` refusal now meets a
struct that shrinks to 8 bytes or less (see [Trait objects](#trait-objects-dyn-678)), and the
refusals that key on a size over 8 bytes stop applying to it: an if-expression branch, an
`async fn`'s by-value parameter, a top-level call result (`var G: C4 = mk4(9);`). Code that
reached such a struct by hand — `load64(p + 8)` for the second field, a literal size,
`load64(&s + 8)` at a narrow field's offset (it now reads the next fields too), a file or wire format
written with `sizeof` — must be re-checked; the fields, `sizeof` and the `#derive(accessors)`
functions follow the layout. **Packed means unaligned:** a `u32` / `f32` after a `u8` sits at
offset 1. A plain field read or write is fine on every target, but an atomic or a futex word
needs its natural alignment — declare it first, or pad explicitly (`_pad: u8; _pad2: u16;`).

A struct or union **defined twice** with another layout warns, `struct 'X' redefined with a
different layout — the FIRST definition is the one used`, and the first definition is the one
every access uses (6.6.9). Another layout is another kind, field count, field name or field type:
another narrow kind of the same width (`i8` vs `u8`, `i32` vs `f32`, 6.7.10) and, since 6.7.20,
another 8-byte type — `f64`, `bool` or a `*T` where the other definition has an untyped field, or
a `*T` with another pointee (`*u8` vs `*i64`, `*A` vs `*B`, `*Box<i32>` vs `*Box<i64>`). Through
6.7.19 those 8-byte changes were silent, and code written against the second definition computed
with the first one's type (an `f64` add of an untyped field's bits). `u64` and `i64` — as fields,
or as the pointee of a `*u64` / `*i64` — compile alike and do not warn; an identical redefinition is
silent.

Anything else is a **compile error that names the type**. Before v6.6.10 an unknown name was
silently an 8-byte i64, and three cases were silent miscompiles:

* `a: Nonexist` compiled (a typo, or a missing `include`).
* A struct used as a field type **above** its own declaration got a different layout than the
  same text below it: `struct A { b: B; x; }` written before `struct B { p; q; }` made A 16
  bytes instead of 24, and `a.b` read 8 bytes of a 16-byte value. It now reports
  `struct field type 'B' is declared after its use; declare it before 'A'`. Since 6.7.13 a bare
  `Vec` field follows the same rule: with the file's own `struct Vec` (or `union Vec`) declared
  below the field it is refused with the same words, where it was silently lib's 8-byte handle (the
  same declaration above the field made it the struct: two layouts for one text). Declared above,
  it is that struct; with no `Vec` of the file's own, the handle.
* `v: i16v8` (a vector type) registered as a 2-byte `i16` field. A vector cannot be a field
  type.

A struct cannot contain itself (`struct Node { next: Node; }` crashed the compiler before
v6.6.10); a link to another node is a pointer field, `next: *Node` (6.6.17 — see
[Pointers](#pointers)), or an untyped `i64` one.

**f64 fields are typed; `#derive(accessors)` getters are not.** For
`struct P { x: f64; y: f64; }`, `p.x + p.y` is a float add. Before v6.6.10 every operator on
such a field was an INTEGER operation on the bit pattern (`p.x + p.y` read as NaN for 1.5 + 2.0,
`p.x * p.y` as 0) with no warning, and correct code like `2.0 * p.x` drew a false
`f64 arithmetic with a non-f64 right operand` warning. A generated getter is `load64(...)` and
stays **untyped** on purpose, so `P_x(&p) + P_y(&p)` is still an integer add: code in the
ecosystem compares getter results bit-for-bit (`==` on the bit pattern), and a typed getter
would turn those into float compares with different NaN and ±0 answers. When you want float
arithmetic on a getter's result, hold it in an `f64` variable (`var x: f64 = P_x(&p);`) or use
the field directly. Since 6.6.11 a plain copy of the field is typed as well: `var t = p.y;`
makes `t` an `f64`, where it used to be an untyped `i64` holding the bits.

### Array fields: `name: T[N]` (6.7.22)

A struct or union field can be a fixed array, stored inside the struct and subscripted like a local one (the user's
decision D1, 2026-12-18; proposals/archived/2026-12-02-inline-fixed-array-struct-fields.md):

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
  above (`pts: Pt[4]`, a generic instance `Box<i32>[4]`: [below](#array-fields-of-structs-s-sn-6722)). Any other is
  refused by name (`array field 'w' takes an integer, f64, f32, bool or struct element, not 'Str'`): a pointer, `Str`,
  `cstring`, an enum, a vector, `u128`, a tuple, a `dyn`, `Vec`. An array field in a generic struct is refused too.
- **`N`** is an integer const expression, as the size of `var a: T[N]` is (a literal, a `const`, an enum constant,
  `sizeof`, arithmetic). `N * sizeof(T)` stays under 2 GiB, and so does the whole struct. `N` may be 0: the field takes
  no byte. One dimension only: `m: f32[4][4]` is refused, declare `m: f32[16]`.
- **Storage** is N × `sizeof(T)` bytes, packed like every field: an `f32[4]` after a `u8` starts at offset 1, and the
  next field follows the last element. `sizeof(S)`, `offsetof(S, f)`, a `*S`'s step and the by-value class all count
  it. In a union it is one member (`union U { b: u8[8]; f: f64; }`).
- **`s.w[i]`** is read, assigned and compound-assigned as a local `T[N]`'s element is ([Subscripts](#subscripts-ai-6612-pi-678)):
  through a struct variable, a `*S`, `self`, a chain (`a.b.w[i]`, `n.next.w[i]`), a closure's capture and a call's
  result (`mk().w[i]` is read; assigning into that temporary is refused, `gp().w[i] = v` through a `: *S` call stores).
  An f64 stored into an `f32` element rounds; its arithmetic takes an f32 operand, as any f32's does: a float literal is
  one (`l.mult[i] *= 0.5`, 6.7.23), an f64 variable is warned (write `f32_from(d)`).
  Under the [bounds-checked mode](#the-bounds-checked-mode-678) it is checked against the exact N, through a pointer
  as well.
- **The whole field** `s.w` is not a value (`array field 'w' used as a value - ...`). One thing is done with it: it is
  assigned from another field of the identical `T[N]`, which copies every byte. No function takes or returns a `T[N]`;
  pass `&s + offsetof(S, w)` and N. Nor is its address taken: `&s.w` is refused as every `&x.f` is, with the spelling
  to use (`var q: *f32 = &s + offsetof(Ledger, mult);`).
- **A positional literal** lists the elements where the field stands, as a nested struct's fields are listed:
  `struct Ring { head; slot: i64[3]; }`, `Ring { 0, 7, 8, 9 }`. One value short is `missing struct field in
  initializer`. The named form (`Ring { head: 0, ... }`) takes no array field, as it takes no nested struct. A global's
  literal of constants is in the program image.
- **A `#derive`** takes an array field whose `N` is a written number: [its accessors](#derive-accessors) take an index,
  and [its JSON codecs](#derive-serialize-on-a-struct) write and read a JSON array of exactly N elements.

### Array fields of structs: `s: S[N]` (6.7.22)

An array field's element may be a struct or a union. Its N records are stored in the struct at stride `sizeof(S)`,
copied with it, counted by `sizeof`, and copied whole between two fields of the same `S[N]`, by the rules above:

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

- **`s.pts[i]` is refused by name**, as `a[i]` on a local `Pt[N]` is: a subscript loads an integer, `f64`, `f32` or
  `bool`. So is `s.pts[i].x`. An element is reached through a `*Pt`, as above, and its index is not checked there: the
  [bounds-checked mode](#the-bounds-checked-mode-678) checks a subscript.
- **In a positional literal** an element takes what a nested struct field takes: its fields' values in order, or one
  whole value of its type (a variable, a field, a call).
- **`#derive(Serialize)` / `#derive(Deserialize)`** write and read it as a JSON array of exactly N objects, through the
  codecs of `Pt`, which is `#derive`d above ([Derive Serialize](#derive-serialize-on-a-struct)).
  **`#derive(accessors)`** refuses it by name: an accessor reads `s.pts[i]`, which has no value.

### Field offsets: `offsetof(T, f)` (6.7.21)

`offsetof(T, f)` is the byte offset of field `f` in struct (or union) `T` — a compile-time integer, as `sizeof(T)`
is, and taken wherever sizeof is: an expression in a fn or at top level, a `const`, an enum value, an array size, a
`case` label, `#assert` (the user's D7, 2026-12-14; issues/2026-12-02-field-offset-advice-is-wrong-for-a-typed-
pointer.md). `f` is a path through inline struct fields, and the offset is the packed layout every field access
uses:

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

A handle (a struct variable whose slot holds the address, `var h: Bone = p;`) adds the offset to itself, `h +
offsetof(Bone, parent)`. A path steps only through inline fields: a `*T`, `Str` or `Vec` field is a pointer whose
target is not inside the struct, and a hop through one is refused (*offsetof: field 'next' of 'Node' is a pointer -
a path steps only through inline struct fields, ...*), as is a hop through a scalar, an unknown field (*unknown field
'nope' on struct 'Bone'*) and a `T` that is no struct or union (*offsetof: 'i64' is not a struct or union - ...*;
an unknown name is *unknown type 'Nope' in offsetof*). `T` is read as sizeof reads it: a generic instance
(`offsetof(Box<Q4>, n)`), and in a generic fn its type parameter at each instance — such a body names a field of
`T`, so it has no i64 instance ([Generic Functions](#generic-functions)), and so does one whose path steps through a
field typed by `T` (`offsetof(Box<T>, v.z)`, `Box` declaring `v: T`). A union's members are all at its own
offset. `offsetof` is contextual, not a reserved word (see the reserved names under [Functions](#functions)).
`&x.f` itself stays refused (6.7.13's D3 (b)); its message names the spelling for x's kind (see
[Pointers](#pointers)).

### Where a struct lives (v6.6.5)

A struct declared inside a fn — `var p = Point { 1, 2 };`, `var p: Point;`, `var p: Point = q;`
— is a **per-call frame object**. It is fresh on every call, private to the calling thread, and
its name is visible only inside its own scope. Take its address with `&p`. Pass it to a
`q: Point` parameter and the callee gets its own copy (v6.6.16); pass `&p` to a `q: *Point`
parameter and the callee works on `p` itself.

A struct declared at TOP LEVEL is a single shared object in the data section, and a local
declared as `var p: Point = <expression>` where the expression yields an ADDRESS (a heap
pointer, or a fn returning one) is a **pointer** to that object — `p.x` reads through it rather
than out of the frame. The compiler records which of the two a variable is at its declaration;
before v6.6.5 it guessed from the shape of the neighbouring stack slot and got it wrong for any
pointer-mode struct declared after a closed `{ ... }` block.

⚠ **The handle line: one rule at every size, for locals and globals (6.7.10).** A struct
variable declared from a struct VALUE of its type holds its own bytes (it is *inline*); declared
from anything else it is a *handle*, whose slot holds the address of the struct it reads and
writes. A struct value is a literal; another inline struct of the type — a local, a by-value
parameter, a global, a closure's captured copy of one, parenthesised or not; a struct-typed field
(`b.v`); a `*T` name, or a dereference of a `*T` in any spelling — `*p`, `(*p)`, `*(p + 1)`,
`*h.p`, `*gp()`, `*w.mp()` with `p`, `h.p`, `gp()`, `w.mp()` typed `*T` (copied through the
pointer), and since 6.7.13 `*(&x)` / `*&x` of an inline `x`; since 6.7.15 in a fn, and since 6.7.16 (D17 (a)) at top
level too, `*pp` / `(*pp)` of a `**T` (the `*T` it reads, copied through as a `*T` name is — it was a handle); and a call, method, operator or if-expression that returns the struct (a generic or a
parenthesised call too, and since 6.7.11 a call through `fncallN(&f, ..)` / `callptr(&f, ..)` whose
callee `f` returns it). Everything else is a handle: `alloc(..)`, `&x`, an untyped value (a
dereference of one, `*x`, included), a call returning a `*T` or an untyped value (a call through a
fn pointer held in a variable included: see *Returning a struct by value*), an integer —
`var q: S8 = 0;` is a NULL handle, and `var a: Num = 1;` a handle to address 1, so `a + b` is
pointer arithmetic with no `Num_add` dispatch (declare it from a struct value, `Num { 1 }` or
`mkn(1)`, for the operator) — and another handle, a captured one included, which **binds**: the
new name is a second handle to the same object. A struct value of ANOTHER
type is refused by name, a dereference of a `*U` included — `*pu`, `(*pu)`, `*gu()`, `*w.pu`
(`cannot copy '*w.pu' into a variable of a different struct/vector type: 'q'`: since 6.7.16 a dereference is named
as the source spells it, from its `*`; through 6.7.15 by its operand's last name, `'pu'`).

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

Through 6.7.9 the line held only over 8 bytes: a struct local or global of 8 bytes or less was
inline whatever its initialiser, so `var q: S8 = h;` (or `= alloc(8)`, `= &s`, `= gp()` with
`fn gp(): *S8`, `= 1`) held the ADDRESS as `q.v`, and `q.v = 5` never reached the object —
silently (`demo` read the address back as `q.v`). And over 8 bytes `var q: P3 = *p;` was a
handle holding the word `*p` read, so its first field write crashed. **A handle used as a value
is the struct it points at**, at every size: passed to a by-value struct parameter, returned from
a fn declared `: S8`, an operator's right operand, an if-expression branch, and either side of a
copy (below), in a fn and at top level. A closure captures the handle and reads through it. As
an operator's LEFT operand a handle is pointer arithmetic (no dispatch), and `&q` is its slot.

An operator whose LEFT operand is a struct-typed FIELD or a DEREFERENCE dispatches (6.7.10): `var q:
S8 = w.s + a;` calls `S8_add` and copies its result, as `l + a` with a struct variable `l` does
(see *Parentheses, struct operands and `Str` fields*). Through 6.7.9 the first words were added,
and in 6.7.10 before the fix `q` was a handle holding that sum.

**Operators on structs group as they do on numbers (6.7.23):** `*` and `/` before `+` and `-`, and a chain left to
right. `a / b / c` is `(a / b) / c`, `a / b * c` is `(a / b) * c`, `a + b * c` is `a + (b * c)`. Each result picks the next
operator: a struct dispatches on its own struct's operator fn, and a scalar goes on as that scalar, so `q * q * 2.0`
with `fn mul(self, o: R): f64` is the dot product times 2.0. Through 6.7.22 the right operand of `*` and `/` took the
rest of the chain: `a / b / c` was `a / (b / c)`, silently, and `q * q * 2.0` crashed. Parentheses give any other
grouping. A number on the right groups the same way: with `fn W_mul(l: W, k: i64): W`, `v * n / 4` is `(v * n) / 4` and
needs a `W_div`; through 6.7.22 it was `v * (n / 4)`.

**A struct an operator returns is no integer (6.7.23).** `%`, `<<`, `>>`, `>>>`, `*|` and `*?` have no struct form, so
`v * n % 4` is refused where `v * n` is a struct of any size: *a struct value cannot be used as an integer - 'W_mul'
returns the struct 'W', the left operand of '%' - operators on structs group left to right, as on numbers: parenthesise
the right operand to compute it first*. Write `v * (n % 4)`, which is what it meant through 6.7.22. Over 8 bytes a
struct result is refused before `&`, `|`, `^`, a comparison, `&&`, `||` and the saturating and checked forms too (`a + b
& 3`, `a + b == c`), and so is a struct inside the right operand (`a + b % 4`), as `(a + b) & 3` and `s % 4` are; each
went on with the first word alone, or crashed. A number an operator returns goes on as that number: `q * q % 4` with an
integer dot product.

**A global declared from a `*T` GLOBAL's name copies (6.7.16).** `var G: S8 = P;` / `var G: P3 = (P);` with `P`
a `*S8` / `*P3` global copies the struct `P` points at, at every size, in the declaration zone and after the first
statement, as the same line in a fn does (the user's D18 (a), 2026-10-19): `G` is its own copy, and a write to either
side leaves the other. Through 6.7.15 it kept its 6.7.9 layout — inline, holding the POINTER WORD, at 8 bytes or less
(`G.v` read the address); a handle bound to `P`'s object over 8. A `P` declared below `G` is refused by name, as `*P`
is (*cannot copy-init 'G' from a global declared below it*) — at every size since 6.7.16: 8 bytes or less `G` copied
through `P` before `P`'s own initializer had stored it (SIGSEGV at startup; see *the source must be declared above
the copy*, below). Alias the object with `var G: *S8 = P;`. `S` may be `Str`: `var V: Str = GP;` copies the header GP points at (6.7.16; through 6.7.15 V was a handle on it).
A `*U` global of ANOTHER struct is refused by name, as a `*U` local, `*GU` and `t = GU` are (6.7.16, the user's
decision D87 (a) of 2026-10-20): `var t: P = GU;` — in a fn, in the declaration zone and after the first statement, at
every size, wrapped `(GU)` too, a `Str` declared from a `*U` and a `*Str` into a `P` alike — is *cannot copy 'GU' into
a variable of a different struct/vector type: 't'*. Through 6.7.15 it compiled: in a fn (and at top level over 8
bytes) `t` was a handle reading U's object as a P, and at top level at 8 bytes or less `t.v` held GU's address.
`var t: U = GU;` copies and `var t: *U = GU;` aliases. So is every other `*U` source the assignment refuses — a call or
method declared `: *U`, a `*U` field, pointer arithmetic on one, wrapped, a generic instance's (`var t: P = gu(&q);`,
`= h.pu`, `= h.mu()`, `= pu + 0`, `= gg<U>(&q)`), in a fn, the zone and after the first statement, at every size —
named as spelled: *cannot copy 'gu(&q)' into a variable of a different struct/vector type: 't'* (pointer arithmetic by
its pointer operand). A `*U` source into a `U` keeps its handle bind, into a `*U` it aliases.
A pointer of another DEPTH is refused the same way (6.7.17, the user's decision D12 of 2026-10-22): `var g: P3 = pp;`
with `pp: **P3` — a local, a parameter, a global, a capture, a `**P3` field, a `: **P3` call, `pp + n`, `*ppp` of a
`***P3`, wrapped, through a generic's `T`, a `**Str` into a `Str` — in a fn, in the declaration zone and after the
first statement, at every size, is *cannot copy 'pp' into a variable of a different struct/vector type: 'g'*. Through
6.7.16 it copied `sizeof(P3)` bytes through pp's `*P3` slot (`g.x` was the struct's address, the rest read past the
slot). Write `var g: P3 = *pp;` (a copy of the struct, 6.7.16's D17 (a)) or `= ps`; `var g: *P3 = *pp;` aliases.

⚠ **An assignment between a pointer and a struct copies the struct (v6.6.16).** Call a variable
whose slot holds a struct's ADDRESS a *handle*: a pointer-mode local (`var a: P3 = alloc(24);`),
a pointer-mode global (`var G: P3 = 0;` then `G = alloc(24);`), or a `*P3` local or parameter.
For a struct of any size (6.7.10; through 6.7.9 only over 8 bytes):

* `q = a` — a struct VALUE (an inline local or global, a by-value parameter) assigned from a
  handle — copies the struct `a` points at into `q`.
* `a = q` — a handle assigned a struct value (a variable, a by-value parameter, a field `b.v`, a
  call `mk(..)`, a method `q.dbl()`, an operator `l + r`) — copies INTO the struct `a` points at,
  as `*a = q` does in C. `a` still points where it did.
* `a = b` between two handles is a pointer **rebind**, at any pair of struct types, as it always
  was. So is a handle assigned something that is not a struct value: an untyped pointer
  (`a = alloc(24)`, `a = p`) or a call returning `Str`. Between two `*P3` parameters `a = b`
  rebinds too; before v6.6.16 it copied `*b` into `*a`.
* `*ppq = r` / `w.pq = r` — a struct value stored into a `*Q` SLOT reached through a dereference (`ppq` a `**Q`, a
  global's too) or a field (`pq: *Q`) — copies into the Q the slot points at, as `pq = r` does; the slot is not
  rebound (6.7.17; the user's decision D14, 2026-10-22). Every struct-value source copies (a variable, a call, a
  method, an operator, `fncall0(&f)`, `*pr`, in parentheses), in a fn, a `for` step or at top level; a value of another
  struct is refused by name (another struct's whole call with D99's words); `&r`, a `*Q`, a handle, `alloc(..)` still
  rebind the slot. Through 6.7.16 the slot was pointed at the value's own storage and the old pointee never changed.
* `var p: *P3 = s;` — a `*P3` DECLARED from an inline `P3` value (a local, a by-value parameter, a captured copy,
  an inline global, in parentheses or not; in a fn, in the declaration zone or after the first statement) takes
  s's ADDRESS, as passing s to a `p: *P3` parameter does (6.7.17; the user's decision D17, 2026-10-22: a
  declaration has no pointee to copy into yet). Through 6.7.16 p held s's first field as an address and the first
  `p.x` faulted (and a top-level one warned *assigning non-pointer to typed pointer*). A value of another struct
  type is refused by name there, as `p = u` and `f(u)` are.

A struct value of a different type assigned into a handle is refused
(`cannot copy 'r' into a variable of a different struct/vector type: 'a'`), as into an inline
struct. Before v6.6.16 each of these stored ONE word: `q = a` put `a`'s address in `q.x` and left
`q.y` stale, `a = q` put `q.x`'s value in `a`'s slot so the next `a.x` crashed, and `a = q` from a
by-value parameter made `a` point at the CALLER's struct, so `a.x = 9` changed it. `Str`, `Result`,
`Option` and `Tagged` (heap handles by name; the last three only while no struct of the program takes the
name, 6.7.14) are unchanged (an inline `Str` assigned into a `Str` handle
binds it to its header: see *An inline `Str` passes its header*) — but a struct VALUE of another type assigned into
a `Str` handle (a local, a parameter, a global) is refused by name as into a `P` handle (6.7.17, the
user's decision D18, 2026-10-22): `h = mkq();` with `fn mkq(): Q1` is *cannot copy 'mkq' into a variable of a
different struct/vector type: 'h'* — a method, operator or if-expression result, a struct name, field or dereference
alike — where through 6.7.16 h took the struct's first word as the header's address (a crash at the next
`str_len(h)`); a handle, a `*T` and a `: Str` call keep their rebind, and a `*Str` name, a typed pointer, keeps the
*assigning non-pointer to typed pointer* warning. So at every other `Str` slot: a `Str` field
(`w.s = mkq();`, a for step's, top level) and a literal's `Str` element (`W { mkq(), 1 }`) are *cannot copy 'mkq' into a
struct field of a different struct type: 's'*, a store through a `*Str` (`*ps = q;`, `**pp = q;`) is *cannot copy 'q'
into a variable of a different struct/vector type: 'ps'*, and `return mkq();` from a fn returning `Str` (a tail call
too) is *a fn returning the struct `Str` takes a value of that struct, or a pointer to one — got `mkq` (a `Q1`)*. Through 6.7.9 a struct of 8 bytes or
less was outside the rule: no struct variable of that size was a handle (the handle line above),
and a `*T` of one was no struct operand, so `l = p` and `G = p` with `p: *S8` stored the POINTER
into the first field, and `q = r` through a `q: *S8` parameter rebound `q` (the caller's struct
never changed) — each silently; a copy between two different struct types through such a `*T`
(`l = pu`) compiled and stored a word, and is refused now, as over 8 bytes. A `*T` GLOBAL, a call
or method declared `: *T` and a `*T` field were no copy operands at ANY size until 6.7.10: `l =
GP`, `G = GP`, `l = gp()` and `l = w.p` stored the pointer word into the first field, over 8 bytes
too. They copy the struct into a struct value now, as a `*T` local does (a `*U` of another struct
refused by name); into a handle or a `*T` they rebind (`q = GP` through `q: *S` repoints `q`). So
does pointer arithmetic on a `*T` (`l = p + 1`, `l = (p + 1)`, `l = 1 + GP`, `G = q - 1`: the struct
the result points at), which stored the pointer word too; `q = q + 1` through a `*T` still steps it.
A GENERIC call declared `: *T` is such a source too (6.7.11), with T bound by its type arguments or
inferred from its arguments: `l = gp<S>()`, `var q: S = *gp<S>()`, `take(*gp<S>())`, `a - *gp<S>()` and
`gp<S>().v` read the `S` it points at, as `fn gp(): *S` does; a `*U` instance is refused by name (naming
the call). Through 6.7.10 the instance recorded T's step but not its struct: the pointer word was stored,
the dereferences faulted, and `gp<S>().v` was refused. `var h: S = gp<S>();` (or an inferred `gp(s)`) in a fn
is a handle to that `S`, as from `fn gp(): *S` — and so is a generic call returning an untyped value; through
6.7.13 a generic callee dropped the annotation, `h` was an untyped word and `h.v` was refused *no struct type
in scope for 'h'* (6.7.14). So is a generic returning its own `: T` whose `T` binds no struct at the call
(6.7.15, the user's decision D13 (a), 2026-10-18): with `fn gid<T>(x: T): T`, `var a: P3 = gid(alloc(24));`
is a handle to the record `a.z` reads and writes, as `var b: P3 = wid(alloc(24));` with `fn wid(x): i64` is,
and `gid(5)` (or `gid<i32>(5)`, `gid(h)` with `h: f64`, `gid(w.v)` — i64 by the whole-argument rule) holds
that word: `a.z` reads address 5 + 16 at run time, as `wid(5)`'s does. Through 6.7.14 the annotation was
dropped — `a` was an untyped word and `a.z` was refused *no struct type in scope for 'a'*. `gid(p)` with
`p: P3` still receives the struct (a copy), and `gid(q)` with `q: Pt` is refused at the declaration.
A `*T` GLOBAL is a copy destination too (6.7.11, the user's decision of 2026-10-13): `GP = l` copies the
struct value `l` — a variable, a by-value parameter, a call, a field `w.s`, `*p`, a method, an operator
result — into the struct `GP` points at, as `q = l` does through a `*T` local or parameter, in a fn, at top
level and in a for step; `GP` still points where it did. `GP = q` from another `*T` (a local, a global, a
`: *T` call, a field) or a handle, and `GP = &x` / `GP = alloc(..)` / `GP = 0`, rebind it; a struct of
another type is refused by name; at top level a call, method or operator result over 8 bytes has no frame
to land in and is refused, as into a struct global. Through 6.7.10 `GP = l` stored `l`'s first word into
`GP` itself — a wild pointer, silently.
Into a struct-typed FIELD these sources copy too (6.7.11): `o.s = GP`, `o.s = gp()`, `o.s = w.p`,
`o.s = GP + 0`, `o.s = (gp())`, through a `*O` (`po.s = GP`), at top level and in a for step; a `*U` of
another struct is refused by name (`cannot copy 'GU' into a struct field of a different struct type`).
Through 6.7.10 the field kept the pointer word, silently.
An ASSIGNMENT from a dereference copies the struct, as the declaration `var l2: S = *p;` does (6.7.11):
`l = *p`, `G = *p`, `o.s = *p` (through a `*O` too), and `q = *p` into the pointee of a `*S` or a handle
(as `q = l`), in any spelling — `(*p)`, `*(p + 1)`, `*gp()`, `*w.p` — at top level and in a for step; a
`*U` of another struct is refused by name. Through 6.7.10 it stored the first word (`q = *p` rebound `q`
to it), with a false "assigning non-pointer to typed pointer" warning.

⚠ **The declaration and the assignment differ on purpose.** `var q: P3 = a;` takes its storage
class from its source: from a pointer-mode local or global it declares `q` as a second pointer to
the same struct, so a write through either is seen by both (the v6.6.5 alias). From a parameter it
copies, a `p: *P3` parameter included: `var q: P3 = p;` is the by-value parameter copy of v6.6.11,
so a later `p.x = 9` does not reach `q`. `q = a;` cannot change what `q` already is: an inline
`q` receives a copy, a handle `q` is rebound. For a private copy of a handle's struct, declare
first and assign: `var q: P3; q = a;`. One shape changed meaning: code that used
the one-word store to carry a handle through an inline struct variable (`var w: P3; w = a;` then
`f(w)` where an untyped `f(v)` reads `load64(v + 8)`) now passes `w`'s first field. Pass `a`, or
`&w`.

### Returning a struct by value (v6.6.6)

A fn declared `: Point` returns the struct itself — a struct over 16 bytes through a hidden
pointer the caller supplies, one of 9-16 bytes in two registers. Inside a fn the call may be
written anywhere, and the result gets frame storage wherever it is. That holds for all three
kinds of call: a plain fn call, a method call (`b.mk(1)` for an `impl` method declared `: P3`)
and an overloaded operator (`a + b` when `P3_add` is declared `: P3`):

```cyrius
struct P3 { x; y; z; }
fn mk(a): P3 { var p: P3; p.x = a; p.y = a + 1; p.z = a + 2; return p; }
fn take(q: P3): i64 { return q.z; }
fn fwd(a): P3 { return mk(a); }       # forwards the whole struct
fn P3_add(a, b): P3 { var p: P3; p.x = load64(a) + load64(b); p.y = 0; p.z = load64(a + 16) + load64(b + 16); return p; }

fn f(): i64 {
    var p: P3 = mk(1);                # every field
    p = mk(5);                        # assignment copies every field (p may appear in the args)
    var z = take(mk(7));              # a `q: P3` param receives the result's address — 9
    var x = mk(9);                    # inferred as a P3
    var s: P3 = p + x;                # an operator returning a P3 — s.z is 18
    return z + p.z + mk(3);           # as a plain value, a struct is its FIRST word (3), as a local's is
}
```

An untyped `var x = mk(9);` takes the struct's type from the call, and so does `var x = (mk(9));`
or `((mk(9)))`: parentheses around the whole call are transparent (6.7.11; before, `x` held the
struct's first word, `x.z` was refused and `take(x)` passed that word as the struct's address —
a crash), at every size since 6.7.13: `var x = (mk1());` with `mk1` returning an 8-byte struct is
that struct (`x.a` was refused, *no struct type in scope*), and `var x = (f());` with `f` returning
`: f64` is an f64, as `var x = f();` is. In a fn, `var s = (mks());` with `mks` returning `Str` is a `Str`, as
`var s = mks();` is (6.7.14; it was an untyped word: `println(s)` printed the header's bytes and `s.len()`
was refused), and since 6.7.17 so is a wrapped method or chain ending in one — `var k = (h.clone());` a `Str`, `var a
= (p.area());` an f64 — as unwrapped (through 6.7.16 an untyped word: `k.len` refused, `a + 1.0` integer arithmetic). A GLOBAL declared so binds the struct too (6.7.14; the user's decisions D29 (a) and D30 (a),
2026-10-16): at top level — in the declaration zone or after the first statement, wrapped or not — `var x =
mk1(30);` with `mk1` returning a struct of 8 bytes or less declares `x` that struct (`x.a` was *no struct type in
scope for 'x'*; `x + 1` now dispatches `P1_add`, refused when there is none; a generic call's instance too — in the
declaration zone since 6.7.15, `var x = mkg1(33);` with `fn mkg1<T>(v: T): G1<T>` is `G1`, `mkg1<i32>(33)` is
`G1<i32>`, and since 6.7.16 whatever carries the type argument binds it there as the call does: `mkg1(30 + 3)` and
`mkg1(-3)` are `G1`, `mkg1(1.5)` is `G1<f64>`, a struct carrier `mkc(BX)` with `BX: Box<i32>` is `G1<i32>`, and a
bounded `struct G1<T: Show>` gives its instance, its bound judged once, at the call — each was *no struct type in
scope for 'x'* at `x.v` in the zone and bound after the first statement; a generic call carrying it is the instance that
call makes, `mkg1(mkg1(P))` is `G1<G1<Pt>>` and `id(mkg1(P))` is `G1<Pt>`, where the zone refused them as *the
declaration zone misread whether the initializer of 'x' is a struct value*), and one of 9-16 bytes is refused as
`var x: P2 = mk2(30);` is (*'mk2' returns a struct by value, and a struct result needs storage in a fn's frame*;
through 6.7.13 `x` held the first word, silently); over 16 bytes the call's own refusal is the one error — either
refusal is the one error at an `&x` of it too (6.7.19; through 6.7.18 `x` was typed a handle, so each `&x` into a `*S`
parameter, declaration or assignment added *a pointer of another depth*, annotated or not, and so for the method,
operator and `&f` results below). So does a
whole method, operator or known `&f` result (6.7.15; the user's decisions D34 (a) and D35 (a), 2026-10-18): `var G =
B1.mk1();`, `= B1 + B1;`, `= fncall0(&mk1);` or `= callptr(&mk1);` of 8 bytes or less is that struct (`G.a` was *no
struct type in scope for 'G'*; in the declaration zone since 6.7.16 a generic method's result too, the instance its call
reaches: `var y = b.mkg(P);` with `fn mkg<T>(self, v: T): G1<T>` is `G1<Pt>`, `b.mkg<i32>(33)` is `G1<i32>`, the
annotated `var G: G1<Pt> = b.mkg(P);` holds that instance (it was refused *the declaration zone misread whether the
initializer of 'G' is a struct value*), a generic method returning its own `: T` is the struct T binds at the call
(`var y = b.idm(P);` with `fn idm<T>(self, v: T): T` is `Pt`, as the free `id(P)` is; it bound nothing, and `var y: Pt
= b.idm(P);` was refused as such a misread), and a generic operator fn's result is the instance its operands bind, as
its dispatch calls it — `var y = b + P;` with `fn P1_add<T>(l: P1, r: T): G1<T>` is `G1<Pt>`, `b + 3` the base `G1`
(6.7.16's D85 (a); see *A generic operator fn*)), one of 9-16 bytes is refused as `var
G: P2 = B2.mk();` is, naming the method as written (*'P2.mk' returns a struct by value, and a struct result needs
storage in a fn's frame*; through 6.7.14 `G` held the first word, silently), and over 16 bytes the call's own
refusal is the one error. So does a whole if-expression whose branches are a struct of 8 bytes or less (6.7.16; the
user's decision D16 (a), 2026-10-19): `var G = if (c) { B1 } else { B1 };` is that struct (`G.a` was *no struct type in
scope for 'G'*; `G + G` dispatches `P1_add`), its first branch's struct as in a fn (a later branch of another type is
refused once) — a generic call's or method's branch the instance its call makes, `if (c) { mkg1(P) } else { mkg1(P) }`
is `G1<Pt>`, as is a branch naming a `G1<Pt>` global (in the declaration zone they bound nothing); a 16-byte struct
branch is refused naming the struct (*an if expression branch cannot be a struct value
over 8 bytes: struct 'P2'*; through 6.7.15 a 16-byte struct global there was refused as *a vector, u128 or slice value*)
and `G` stays untyped, as in a fn. A whole call returning `Str` types the global `Str` too (6.7.17, the user's decision
D22, 2026-10-22): `var bb = str_from("xyz");` — a method `h.clone()`, a generic's `Str` instance (`gg<Str>(h)`, the
inferred `gg(h)`), wrapped — is a `Str` handle global holding the header's address (its value unchanged), in the
declaration zone and after the first statement, so `bb.len` reads 3 as in a fn (through 6.7.16 *no struct type in scope
for 'bb'*). A name keeps the word at top level (`var H = gt;`, below), and so do a field read and an if-expression of
handles. A global initialised by a `Str` call goes to the `Str` overload, wrapped or not — since 6.7.17 it is a `Str`;
from 6.7.15 the dispatcher routed the then-untyped global by the one call that initialised it: `var s = (mks());` /
`((mks()))` sends
`println(s)` to `println_str` as `var s = mks();` does (6.7.15; it took the cstring base and printed the header's
bytes), and since 6.7.16 a method call is such a call — `var s = BB.mks();` with `fn mks(self): Str`, `(BB.mks())`, a
chain ending in one (`W.b.mks()`), a `*B` receiver or `.m<..>(..)`, in the declaration zone or after the first
statement, the method declared anywhere (through 6.7.15 `println(s)` printed the header's bytes). In a fn, a method declared `: Str` types an untyped declaration as a free `: Str` call does, since 6.7.16 —
`var k = h.clone();`, alone or ending a chain (`var k = w.s.clone();`, `var k = h.clone().clone();`, `var k =
mks().clone();`): `k` was an untyped word, `k.len()` was refused *no struct type in scope for 'k'* and `println(k)` /
`show(k)` took the untyped overload where `show_str` takes a `Str`; `k + 1` is unchanged (the handle's word plus 1).
An annotation that names no struct is never replaced by the callee's struct:
`var x: i64 = mk(9);` — or `: u8`, `: f64`, `: bool`, any scalar or handle type — from a fn
returning a struct over 8 bytes is a compile error since 6.7.11, at the call:

```
error: cannot initialise 'x: i64' from 'mk', which returns the struct 'P3' - declare 'x: P3' or bind a field
```

Before 6.7.11 the declaration silently became a `P3` behind its annotation (`x.y` compiled, and a
`u8` held a value over 255). Declare the struct (`var x: P3 = mk(9);`) or bind the field you want
(`var x: i64 = mk(9).z;`). A struct of 8 bytes or less and a `Str` are one word, which a scalar
keeps; inside a generic fn, `var x: T = mk(9);` is the struct at `T = P3`, and such a generic has no scalar instance:
`g(5)`, `g(u)` and `g<i32>(5)` are refused at the call, *generic 'g' has no i64 (or other scalar) instance*, its note
naming the line (6.7.16, the user's D1 of 2026-10-19 — the same for `x = mk(9);` into a `x: T` and `p = mk(9);` into a
`p: *T` / `**T`, from a call, a method, an operator or a known `&f`; through 6.7.15 the base, which is the `T = i64`
instance, was not judged and kept the struct's first word, and `g<i32>(5)` was refused in the declaration's words).
A store THROUGH the pointer is one of them too (6.7.16, the user's D99 of 2026-10-20): `*p = mk(9);` with `p: *T`,
`**pp = mk(9);` with `pp: **T`, `*(p + 0)`, `*w.p` through a `w: Wt<T>` carrier's `*T` field — the generic has no scalar
instance, its note *'g' stores a struct result over 8 bytes through 'p', a pointer to its type parameter*; at `T = P3`
the store copies (through 6.7.15 every instance compiled and a scalar one kept the struct's first word). Each of these
lines reads its result as the parse does — an operator chain `a + c + a`, a receiver in parentheses `(a + c).mk()`, a
generic call's or method's result as a receiver, a local from a generic call (`var g = mkg1(q); .. g.v.mk()`) — 6.7.16:
those compiled at `T = i64` and kept the first word.
The same holds through a fn pointer whose callee is written `&f` (6.7.12; the user's decision D28,
2026-10-15): `var x: i64 = fncall1(&mk, 9);` and `var x: i64 = callptr(&mk, 9);` carry `mk`'s struct
result, so they are refused with the same words, naming `mk` (through 6.7.11 they read its first
field); so is the callee in parentheses, `fncall1((&mk), 9)` (6.7.13). A callee held in a variable is unknown: its result stays a word. A global declaration is judged
the same (6.7.13): `var G: i64 = mk2(5);` at top level — in the declaration zone or after the first
statement — with `mk2` returning a 9-16 byte struct is refused with the same words, directly or
through `&mk2` (through 6.7.12 it stored the first field). Over 16 bytes a top-level call is refused
anyway (a struct result needs a fn's frame). A method or an overloaded operator result is judged the
same (6.7.13; the user's decision D13, 2026-10-15): `var x: i64 = b.mk();` and `var y: u8 = a + c;`
— or `: f64`, `: bool`, `: cstring`, inside parentheses, in a fn or at top level — with the method or
the operator fn returning a struct over 8 bytes are refused with the same words, naming that fn (a
method by its compiler name, `Q_mk`). Through 6.7.12 they kept the struct's first word, narrowed
(`y` held 77 of 333), and a `: bool` was refused as *not a bool*.
An ASSIGNMENT is judged the same (6.7.14; the user's decision D27, 2026-10-16): `x = mk(9);`, `x = b.mk();`,
`x = a + c;`, `x = fncall1(&mk, 9);` — in a classic `for` init or step too, in parentheses, in a fn or at top
level — into a local (a classic `for` header's `var x: u8` too, in the loop's body), a parameter or a global
declared `: i64`, `: u8`, `: f64`, `: cstring`, any annotation that names no struct, from a struct over 8 bytes, is
refused with the declaration's words:

```
error: cannot assign 'x: i64' from 'mk', which returns the struct 'P3' - declare 'x: P3' or bind a field
```

Through 6.7.13 it stored the struct's first word, narrowed, silently. A struct of 8 bytes or less and a
`Str` keep their word, as in the declaration; a `: bool` keeps its own refusal (*not a bool*); bind a field
(`x = mk(9).z;`) or declare the struct. An UNTYPED destination is refused too (6.7.15; the user's decision D33,
2026-10-18) — `var x = 0;`, an untyped parameter or global, a destructure's name, a `for (var x = 0; ..)` or
`for x in ..` name, a closure's parameter — with the same words minus the annotation:

```
error: cannot assign 'x' from 'mk', which returns the struct 'P3' - declare 'x: P3' or bind a field
```

Through 6.7.14 it kept the struct's first word, silently. A variable declared from the struct (`var x = mk(9);`)
is that struct, so `x = mk(9);` copies; 8 bytes or less and a `Str` keep their word here too.
A pointer annotation names no struct value either (6.7.13; the user's decision D14, 2026-10-15):
inside a fn, `var x: *P2 = mkp();` — or `*i64`, `*u8`, any `*T` — with `mkp` returning a struct over
8 bytes is refused, directly, in parentheses, through a generic, a known `&f`, a method or an
operator:

```
error: cannot initialise 'x: *P2' from 'mkp', which returns the struct 'P2' - declare 'x: P2' and take `&x`
```

Through 6.7.12 it compiled with only *assigning non-pointer to typed pointer* and stored the struct's
first word as the pointer (`x.b` faulted; a `*i64` held 333). A struct of 8 bytes or less still
stores its one word, with that warning, as a scalar keeps it; `x = mkp();` into a `*P2` local copies
through it, unchanged. Into any other `*T` an ASSIGNMENT is refused with the same words (6.7.15; the user's
decision D32, 2026-10-18): `p = mkp();` into a `*i64` / `*u8` / `**P2` local, parameter or global — the free
call, a method, an operator, a known `&f`, a `for` step, in parentheses, in a fn or at top level — is *cannot
assign 'p: \*i64' from 'mkp', which returns the struct 'P2' - declare 'p: P2' and take `&p`* (through 6.7.14 it
stored the struct's first word as the pointer, and `*p` faulted). A store THROUGH a pointer to a scalar is refused
the same way (6.7.16; the user's decision D99, 2026-10-20): `*p = mkp();` with `p: *i64` — a `*u8` / `*f64` / `*bool`,
a local, parameter, global, capture, field or `: *i64` call, `*(p + n)`, `**pp` of a `**i64`, and `*pp` of a `**i64`
or a `**Q` of another struct (a pointer slot, D32's own) — from a call, a method, an operator, a known `&f`, in
parentheses, in a `for` step, is *cannot assign '\*p: i64' from 'mkp', which returns the struct 'P2' - store it
through a '\*P2' or bind a field* (through 6.7.15 it stored the struct's first word, silently); so is the subscript
store `p[i] = mkp();` through the same pointers (`w.pi[0] = ..`, `gi()[0] = ..`, a `*i64` global, at top level too:
*cannot assign 'p[0]: i64' …*), and a generic's `p[0] = mkp();` with `p: *T` has no scalar instance (D1); `*(&x) = mkp();` is `x =
mkp();`, judged as that assignment; 8 bytes or less and a `Str` keep their word, a field of the result (`*p =
mkp().a`) stores it, and through a `*P2` of the result's own struct the store copies (6.7.11). Through an UNTYPED
pointer too (6.7.17; the user's decision D13, 2026-10-22): `*p = mkp();` with `var p = &x;` — `alloc(..)`, `*(p + 8)`,
an untyped parameter, global or capture, at top level, in a `for` step, every result above — is *cannot assign '\*p'
from 'mkp', which returns the struct 'P2' - store it through a '\*P2' or bind a field* (D99's words without the type;
through 6.7.16 it stored the struct's first word, silently). And into a scalar or pointer FIELD or an array ELEMENT
(6.7.17; the user's decision D16, 2026-10-22): `w.n = mkp();`, `GW.n = mkp();`, `pw.n` through a `*W`, a chain
`v.w.n`, a captured struct's field, a `u8` / `i32` / `f64` / `*i64` / `*Pt` field, `buf[i] = mkp();` of a local or
global `i64[N]` / `u8[N]`, a slice's `.len`, a struct literal's element (`W { mkp(), 0 }`, `W { n: mkp(), .. }`, a
global's) — in a fn, a `for` step or at top level — is *cannot assign 'w.n: i64' from 'mkp', which returns the struct
'P2' - store it through a '\*P2' or bind a field* (the literal's element named by its field, `'n: i64'`); through
6.7.16 each stored the first word. In a generic, a field or literal element typed by `T` (`b.v = mkp();` with `b:
Box<T>`, `Box<T> { mkp(), 1 }`) has no scalar instance (D1's rule) and copies at a struct `T`. A struct-typed field
takes the copy (or its own refusal), a `bool` field its own, and a field of the result (`w.n = mkp().a`), 8 bytes or
less and a `Str` keep their word. A COMPOUND assignment is judged as its `=` form is (6.7.17; the user's decision D15,
2026-10-22): `y += mk3();`, `*p += mk3();`, `w.n -= mk3();`, `b[0] |= mk3();`, `p += mk3();` into a `*i64`, a slice's
`.len`, in a `for` step or at top level, are refused with that destination's words (*cannot assign 'y: i64' from 'mk3',
which returns the struct 'P2' - declare 'y: P2' or bind a field*; through 6.7.16 they combined the struct's first
word, silently). In a generic, the same store into a destination typed by `T` (`y += mk3();` with `y: T`, `*p +=
..` and `p[0] += ..` with `p: *T`, `b.v += ..` with `b: *Box<T>`) has no scalar instance, as its `=` form (D1's
rule): `g(5)` is refused naming the line. A struct VALUE that is no call is judged as the call is in each of these
slots (6.7.17; the user's decision D106, 2026-10-22): an inline local, a by-value parameter, a captured copy, an
inline global, a dereference (`*pq`, `**ppq`, `*(&q)`) or a struct-typed field (`w.q`) over 8 bytes, stored into a
scalar or pointer name (`y = q;`, `p = q;` with `p: *i64`), declared into one (`var z: i64 = q;`, `var p: *i64 = q;`,
in a fn, the declaration zone and after the first statement), a field, an element, `*p`, a compound right side or a
literal's element, is refused in that slot's words with *which is the struct 'Q'*: *cannot assign 'y' from 'q', which
is the struct 'Q' - declare 'y: Q' or bind a field*; in a generic, into a destination typed by `T`, it has no scalar
instance (D1's rule). Through 6.7.16 each kept the struct's first word, silently. A struct of 8 bytes or less, a `Str`,
a handle (its word is the address), a `*T`, a field of the value (`y = q.a`) and a struct destination (a copy) keep
their meaning. The field written after parentheses is the same value in every one of these slots and D111's below
(6.8.0; the user's decision D1, 2026-12-20: refused as `h.e` is, 6.7.14's D24 (a) making the wrap transparent):
`y = (h).e;`, `w(2, (h).e)`, `if ((h).e)`, `return (h).e;` — after any head, `(*ph).e`, `(mk()).e`, `(o).h.e`,
`(h.me()).e`, `(a + b).e`, `(*(&h)).e` — are refused in `h.e`'s words naming the value as written (*cannot assign 'y'
from '(h).e', which is the struct 'E' - declare 'y: E' or bind a field*), and `Ok((h).o)` at every size, as `Ok(h.o)`;
through 6.7.24 each kept the field's first word, silently. `(h).w`, `(h).e.t`, an 8-byte field and a struct
destination keep their meaning.
So is a struct value or a struct CALL over 8 bytes in the word slots no other rule reads (6.7.17; D111,
an agent default for the user's review, the struct twin of D24 / D101): an argument to a parameter declared an
integer or a float (`take(q)`, `take(mkp())` — *a struct value cannot be passed to an integer parameter - 'q' is the
struct 'Q', passed to parameter 'x' of 'take'*; a call *'mkp' returns the struct 'Q'*), a builtin's argument
(`syscall(60, q)`, *… passed to 'syscall'*), a `return` from a fn declared a scalar (*a struct value cannot be returned
as i64 - …*), the left operand of an operator that does not dispatch (`q == r`, `q % 2`; `+% -% *%` dispatch as
`+ - *` do, 6.8.0's a17), a condition, an index, a range bound or a `match` subject (*a struct value cannot be used as
an integer - …*); through 6.7.16 each passed the first word. A whole OVERLOADED-OPERATOR result over 8 bytes is
judged there as a method's is (6.8.0; a11, an agent default): `if (h + h)`, `while`, `elif`, `switch`, an
if-expression's or a `for` condition, `b[h * h]`, a range bound,
`match h - h`, a builtin's argument (`store64(p, h + h)`) and `return h + h;` / `return (h + h);` from a scalar fn are
refused naming the operator's fn (*a struct value cannot be used as an integer - 'H_add' returns the struct 'H'*), as
`if (h.me())` already was; through 6.7.24 each used the result's first word (`if ((h + h))` and `take(h + h)` were
refused). A result of 8 bytes or less, a `: *T` operator fn's pointer and a struct destination (`var r: H = h + h;`)
keep their meaning. Unchanged by their own rules: an UNTYPED parameter (not a variant's payload, 6.7.21's D6 and a19)
and the argument of a callee held in a variable take the word (a known `&f`'s argument is `f(..)`'s: its by-value struct
parameter since 6.7.23, every parameter since 6.8.0)
(§ *A struct value into a pointer of another kind*), a fn with no declared return hands back both words (`var a, b =
f();`), and an operand after an integer one or under a unary `-` / `~` / `!` is word arithmetic (§ *An integer
operator's result is an integer*) whatever operator follows it (6.8.0; a18, an agent default: `if (1 + q == 22)`,
`x * q % 2`, `-q == 1` and `x + h * h == 1` read the word `y = 1 + q;` reads; through 6.7.24 each was refused as the
next operator's left operand). A generic's instance is judged the same (6.7.21): a name typed by a type parameter
the instance binds to a struct over 8 bytes (`x: T`, `var y: T = x;` at T = Q) is that struct in every slot above
(D106's and D111's alike), and a generic declared to return anything but one of its type parameters (`fn gr<T>(x: T):
i64`) refuses `return x;` and `return mkp();` as any fn does; through 6.7.20 each used the first word. At T = i64 or
a struct of 8 bytes or less, a field of x, a `*T` and a `: T` return keep their meaning.
A global declaration is judged the same (6.7.14; the user's decision D28,
2026-10-16): `var X: *P2 = mkp();` at top level — in the declaration zone or after the first statement,
every path above — is refused with the same words, once and with no warning. Through 6.7.13 it compiled
after the first statement under the warning and faulted at `X.b`; in the declaration zone the call was
refused in a scalar's words (*or bind a field*) and a method or operator result compiled. Over 16 bytes a
top-level call keeps its one refusal (a struct result needs a fn's frame).

⚠ **A fn returning a 9-16 byte struct (two registers) can `return` only what those two registers
can carry**: a local of that struct, a call to a fn returning the same struct, a method or
overloaded operator returning it, or (6.7.11) a pointer to that struct (below). Anything else — a call returning a *different* struct, an
integer, a field, a bare `return;` — is a compile error since v6.6.6 naming what it got. A value with
an error of its own — `return zz;` with `zz` undefined, `return &(q);`, `return 5 + ;` — reports that
error alone, as at 8 bytes (6.7.16; the refusal came first, then the value's error). Before
v6.6.6 every one of those compiled clean and handed back the first register plus a second that
was never written. Since 6.7.11 that includes a call that only STARTS the value: `return mk2(1) ==
p;` (any operator that does not dispatch — a comparison, `& | ^ % << >>`, `&& ||`) is refused *… got
`mk2`*, where it returned the comparison in the first register and mk2's stale second word;
`return mk2(1);`, `return (mk2(1));` and a dispatching `return mk2(1) + p;` are unchanged. (The >16-byte form has error'd on an uncarryable shape since v5.5.36.)
A fn declared `: dyn Tr` (a 16-byte struct) also returns a dyn FIELD or a dyn GLOBAL of its trait — `return p.o;`,
`return G;` — as a copy, as its forming table lists them (6.7.21; see [Trait objects](#trait-objects-dyn-678)); a plain
9-16 byte struct's field stays refused.
The method may end a chain on any receiver, in both classes (6.7.16): `return w.p.q16();`, `return (*pw).p.q16();`,
`return mk().p.q16();`, `return callptr(&gw, pw).p.q16();` return the struct as `return p.q16();` does — through 6.7.15
they were refused (*… two registers … got `w`*, *return must be a bare local identifier ...*).

⚠ **A tuple literal is not the struct (6.7.11).** `return (a, b);` or `return (a, b, c);` in a fn
declared `: P` is a compile error at every size — a tuple is an anonymous struct, another type
([Tuples](#tuples)), as `var t = (a, b); return t;` already was:

```
error: a fn returning the struct `P3` returns that struct — `(a, b)` is a tuple, another type
```

Through 6.7.10 it took the multi-value path: over 16 bytes the caller's result was never written
(it read 0, 0, 0), at 8 bytes or less the second value was dropped, and at 9-16 bytes it gave the
two words only because that class's registers are the multi-value ones. Build the struct and return
it: `var p: P3 = P3 { a, b, 0 }; return p;`. A fn declared `: (T1, T2)`, or with no return type,
returns `(a, b)` as before. A literal with an error of its own — `return (zz, 1);` — reports that error
alone, here and in a vector fn (6.7.16; the refusal came first), and one of four or more values the
refusal alone (it added "multi-value return needs 2 or 3 types").

The builtin `ret2(a, b)` is the same two values, so it is refused there the same way, in every class and
`return ret2(..);` too (6.7.13, the user's decision of 2026-10-15): ``a fn returning the struct `P3`
returns that struct — `ret2` writes two values`` — printed once its arguments parse: `ret2(zz, 1);` reports
`zz` alone (6.7.16; the refusal came first, here, in a vector or 3-value fn and outside a fn). It compiled through 6.7.12 with the same three
outcomes (0, 0, 0 over 16 bytes; the second value dropped at 8 bytes or less; the two words by
coincidence at 9-16 bytes). A `ret2` in a closure, or in an `#inline` fn replayed there, is that fn's
own and still compiles — and an `#inline` fn's `return ret2(..);` replayed in a 9-16 byte struct fn,
refused ("got `this expression`") through 6.7.12, compiles now too; a fn returning a `dyn` keeps its
own refusal.

⚠ **A fn returning a struct of 8 bytes or less returns a value of that struct (6.7.11).** The struct
travels in one register, and its `return` is checked as the two wider classes check theirs: a value
of ANOTHER struct — a local, a by-value parameter, a global, `(u)`, a call (`return mk();` too), a
field, a method or operator result, a dereference `*pu` of a `*U` — a `*U` local or parameter, and a
handle of another struct (a local or a global) are each a compile error naming it:

```
error: a fn returning the struct `S8` takes a value of that struct, or a pointer to one — got `u` (a `U8`)
```

Through 6.7.10 each compiled and handed back the other struct's word (a `*U`: its address) as the
`S8`, silently. A pointer to the fn's own struct returns the struct it points at (below). An untyped
value (`var x = 3; return x;`) is still the struct's one word.

⚠ **`return E;` with `E` a pointer to the struct returns the struct it points at, at every size
(6.7.11).** In a fn declared `: S`, `E` a `*S` — a local or a parameter, a global, a call or method
declared `: *S` (a generic one too), a `*S` field, pointer arithmetic on one, inside parentheses or not
— or a dereference `*E` of one returns a copy of the struct `E` points at, as `l = GP` copies it (struct
copies are size-independent):

```cyrius
struct S8 { v; }
var GS = S8 { 9 };
var GP: *S8 = &GS;
fn gp(): *S8 { return GP; }
fn f(): S8 { return GP; }        # GS's struct: f().v is 9
fn g(): S8 { return gp(); }      # the same (not taken as a tail call)
```

Before 6.7.11 a fn of 8 bytes or less returned the POINTER as the struct's word, silently (`f().v` was
`&GS`; only a `p: *S8` parameter copied, since 6.6.17), and over 8 bytes every form but a `*S` local or
parameter was a compile error (*… got `GP`*, *identifier is not a local*). A `*U` of another struct is
refused by name at every size (*… takes a value of that struct, or a pointer to one — got `GU` (a
`*U`)*).

⚠ **`return &s;` is `return s;` (6.7.13).** `&s` of an inline struct of the fn's struct — a local, a
by-value parameter, a value global, inside parentheses or not — returns the struct `&s` points at, at
every size, as `bs(&s)` passes it into a by-value parameter. Through 6.7.12 a fn of 8 bytes or less
returned the ADDRESS as the struct's word (for a local, a dead frame's), and over 8 bytes it was a
compile error in other words (*… two registers … got `this expression`*, *return must be a bare local
identifier …*). `&u` of another struct is refused by name at every size (*… got `&u` (a `*U`)*), and
`return &w.s;` — the address of a field — with the one message `&x.f` gets anywhere (*the address of a field
is not taken - …*, its advice naming w's kind since 6.7.21), at every size. A handle's or a `*T`'s `&h` is its slot — the address of the word that holds the pointer — not a struct,
so `return &q;` with `q` a handle, a `*T` (a local, a parameter, a global) or an untyped `self` is refused by name at
every size (*… — `&q` is the address of q's slot, not a struct — return q*; write `return q;`, which returns the
struct it points at) — since 6.7.14, the user's D19 (a) of 2026-10-16. When q holds ANOTHER struct (a `*U`, a handle
of U, a `*Str`), `return q;` is refused too, so the message names what q is instead of advising it (*… not a struct,
and pu is a `*U8`*; 6.7.15, the user's D58 of 2026-10-18 — 6.7.14 said *— return pu*). Through 6.7.13 a fn of 8 bytes or less
returned the slot's address as the struct's word (the caller read a dead frame's address as its field), and over 8
bytes it was refused in other words (*… two registers … got `this expression`*, *return must be a bare local
identifier …*). The same holds for `&n` of a name holding NO struct — an integer, a `*i64` or vector pointer, a `**S`,
an array, a vector, an `f64`, a `Str` handle; a local, a parameter or a global: `&n` is n's slot, refused by name at
every size (*… — `&n` is the address of n's slot, not a struct*; a `Str` handle adds *, and t is a `Str`*) — since
6.7.15, the user's D18 of 2026-10-18; through 6.7.14 the 8-byte form returned the slot's address as the struct's word
(a different byte each run) and over 8 bytes the classes' refusals named nothing. `&t` of an inline `Str` or a tuple is
the address of that value, refused as `&u` of another struct is (*… got `&t` (a `*Str`)*). In a generic fn,
`var n: T = x; return &n;` is the struct at `<S>`, and since 6.7.16 (the user's D1, 2026-10-19) such a generic has no
scalar instance: `h(3)`, `h<i32>(4)` and `&h` are refused at the call, *generic 'h' has no i64 (or other scalar)
instance*, its note naming the `&n` (so is a generic forwarding its `T` to h, and `n` may be a `p: *T`, a `var n: T` or
an untyped `var n = x;` from one); a fn returning its own `: T`, and a closure's own `return &n`, are no such generic.
Through 6.7.15 the base, which is also the `T = i64` instance, was not judged, and `h(3)` returned a dead slot's
address as the struct (`h<i32>(4)` was the slot's refusal). A name typed with no type parameter — `var n = 5;`,
`var n: i64`, `k: i32`, an untyped parameter, an untyped `var` reading nothing of `T` (`sizeof(T)` is an i64 at every
`T`), a `**S` — holds no struct at any `T`, so `fn h<T>(x: T): S8 { var n = 5; return &n; }` is refused at the `&n`
with the words above, called or not, as in a non-generic fn (6.7.16, the user's D2 of 2026-10-19; through 6.7.15 such a
generic compiled when it was never called, or called only with an integer).

⚠ **Through a fn pointer (6.7.11), the callee written `&f`.** `fncall1(&mk, 5)` and `callptr(&mk, 5)`
know their callee, and carry its struct result as `mk(5)` does — the hidden pointer over 16 bytes,
the register pair at 9-16 — so the result goes wherever `mk(5)` goes: `var p: P3 = fncall1(&mk, 5);`
(`var x = callptr(&mk, 5);` infers `P3`), `p = callptr(&mk, 5);`, `take(fncall1(&mk, 7))`, `b.v =
fncall1(&mk, 1)`, `return callptr(&mk, a);` from a fn returning `P3`, and its struct is checked
against the destination's as `mk(5)`'s is. At top level a result over 8 bytes is refused by name, as
`mk(5)`'s is (there is no frame to put it in). Before 6.7.11 a call through a pointer carried no
struct result at all: over 16 bytes the callee wrote the struct through its FIRST ARGUMENT (a
SIGSEGV on every target), 9-16 bytes lost the second register, and from 6.7.10 an 8-byte result
was a handle holding the struct's value. **A callee held in a variable** (`var fp = &mk;
callptr(fp, 5)`) is unknown at the call: its result is one word, and `var p: P3 = callptr(fp, 5);`
binds it as a handle (the handle line above). That is right for a callee returning a pointer (`fn
gp(a): *P3`, whose `p` reads and writes the object) and is NOT supported for a callee returning a
struct by value, which faults. Through a variable, receive a 9-16 byte struct's two words (`var a,
b = fncall1(fp, 5);`), or, at any size, give the target an out-pointer and have it store the fields
(`fn mko(a, out: *P3)`, then `var p: P3 = P3 { 0, 0, 0 }; var ig = callptr(fp, 5, &p);`).
The callee may sit inside parentheses that wrap the whole callee — `callptr((&mk), 5)`,
`fncall1(((&mk)), 5)` — and is the same known callee, at every destination above (6.7.13; through
6.7.12 a parenthesised `&f` was unknown, so the struct result convention was lost: a SIGSEGV, or
`return callptr((&mk), a);` refused). `callptr((fp), 5)` is still a callee held in a variable.
The known callee's result also takes `.field` and `.method(..)`, chained, as `mk(5).b` does (6.7.13, the
user's decision D16 (a), 2026-10-15): `fncall1(&mk, 5).b`, `callptr(&mk, 1).dbl().c`, `fncall1((&mk), 5).b`,
`fncall1(&gp, 5).b` through a `*P3` callee, and the statement `fncall1(&mk, 5).total();`. At top level a struct
result's field is refused by name, as `mk(5).b`'s is, and a callee held in a variable followed by `.name` is refused
by name (*its callee is a value, not `&f`, so the result is a word*). Through 6.7.12 the `.` was `expected ';',
got '.'`. A struct-typed field of the result over 8 bytes in a one-word slot is refused as `mk(5).e`'s is (D106 /
D111 above), whichever spelling: through 6.7.24 `y = callptr(&mk, 5).e;` passed the field's first word while
`fncall1(&mk, 5).e` was refused (6.8.0).
A statement storing into a field of the result — `fncall1(&gp, 5).b = 40;`, `+= 40` — stores through a
`*T` callee's result and is refused by name for a by-value one (*cannot assign to a field of a call result: the
result is a temporary*), whichever spelling: through 6.7.13 the `callptr(&gp, 5).b = 40;` statement was `expected
';', got '='` (6.7.14), and through 6.7.21 the classic-for step `callptr(&gp, 5).b += 1` was `expected '=', got '('`.
A known callee declared `: *T` (or `: **T`) is that pointer wherever a source is typed before it is parsed, as the
direct call is (6.7.16): with `gp: *P2`, `var t: P2 = *fncall0(&gp);`, `l = callptr(&gp);`, `o.s = fncall0(&gp);`,
`m = *fncall0(&gp);`, `take(*fncall0(&gp))`, `return *callptr(&gp);` from a `: P2` fn, the wraps `(fncall0(&gp)).b`
/ `(*callptr(&gp)).b`, `**fncall0(&gpp)` of a `: **P2` callee and a chain `*fncall0(&gpw).p` copy or read the struct
`gp()` points at. Through 6.7.15 the declaration bound a handle to the struct's first field (a SIGSEGV), the
assignments stored the pointer word into the first field, the argument passed the first word as the struct's address
(a SIGSEGV), and the `return` and the wraps were refused. A by-value callee's struct is typed the same way:
`t = fncall0(&mks);` (`mks: Str`) into an inline `Str` copies the header (its length stayed stale). The `f` of `&f`
resolves as the `&` operator resolves it — a local, closure capture or global named `f` is that variable, so
`fncall0(&f)` is then a callee held in a variable.
A known callee returning a `: stack` pair is the direct call's pair (6.7.17, the user's decision D26 of 2026-10-22):
`callptr(&f, 4)?` and `fncall1(&f, 4)?` propagate, as an expression and as the statement `fncall1(&f, 4)?;`, `var t,
v = callptr(&f, 4);` binds both, `return callptr(&f, x);` forwards the pair (its fn is a pair wherever it is defined,
as a `?` through `&f` makes it), and `var v = callptr(&f, 4);` and every one-wide store are refused *bind both*, as
`f(4)` is (the value form's refusals, below). Through 6.7.16 no pair check read the `&f`: the `?` took the boxed
lowering and dereferenced the tag (a SIGSEGV; a fault on cx, an access violation on Windows) and the one-wide bind
kept the tag in silence. Through a callee held in a variable the result stays one word.

⚠ **A fn returning a vector can `return` only what the vector return ABI carries**: a local of
that vector type, or a call to a fn *declared* to return the same one — by name, or (6.7.13) the
whole `callptr(&f, ..)` / `fncallN(&f, ..)` with the callee written `&f` (on Windows it writes into
a temporary that is copied into the fn's own result pointer), or (6.7.14, the user's decision D39, 2026-10-16: A) a
method call `s.mv(..)` declared to return it (on Windows through a temporary passed as its hidden result pointer, then
copied; a method of another vector is refused by this rule's words, *… got `s`*, as every method was through 6.7.13) —
or (6.7.14, the user's decision D35, 2026-10-16: A)
a dereference `*p` of a pointer to it (`(*p)`, `**pp`, `*gp(p)`, `*h.pv`, `*&w` too): its 16 / 32 bytes are copied
through the pointer into the return; a `*q` of another vector, or of no vector (`*pi` of a `*i64`), is refused by
this rule's words (*… got `this expression`*), as `return *p;` itself was through 6.7.13. Anything else — an
integer, a scalar local, `load64(&v)`, a bare `return;`, `x + y` (there is no vector `+`), a
multi-value `return (a, b);`, a `callptr(fp, ..)` through a fn pointer held in a variable, a **global** of the
right vector type, or a call returning a scalar or a different-width vector — is a compile error
since v6.6.6 naming what it got. A value with an error of its own — `return zz;` with `zz` undefined,
`return &(q);`, `return 5 + ;` — reports that error alone (6.7.16; the refusal came first, then the value's
error), as the 9-16 byte struct class does. ⚠ Through 6.7.12 `return callptr(&mkv, a, b);` was refused too
(*… got `this expression`*), though its callee is known. Before v6.6.6 every one of those compiled clean and handed back
a half-written register pair; `return x + y;` returned `y` unchanged and `return G;` for a
global read a stale register rather than `G`. The two that are worth spelling out because they
look reasonable:

* `return (a, b);` is the **ret2 int-register** convention (rax:rdx), which is the ABI of a
  9-16 byte *struct*, not of a vector. It stays legal for the scalar multi-value `var a, b =
  f();` form; a fn returning a named struct refuses it too since 6.7.11 (a tuple is another
  type — [Returning a struct by value](#returning-a-struct-by-value-v666)). To build a vector,
  store the lanes into a local and return the local. The builtin `ret2(a, b);` is the same pair, so
  it is refused in a vector fn too, by the same text (*… got `ret2`*; 6.7.14, the user's decision of
  2026-10-16): through 6.7.13 it compiled and the caller's vector held whatever the vector registers
  did (0; 41 on cx). A `ret2` in a closure, or in an `#inline` fn replayed there, is that fn's own — and
  so is an `#inline` fn's `return` (6.7.16: through 6.7.15 a replayed `return x + 1;` met this rule at the
  callee's line, so a vector fn storing `one(40)` into its own local was refused).
* `return callptr(fp, ..);` has no declared callee type to check, so the compiler cannot know
  the target returns this vector; it happened to work on x86_64 and aarch64 and returned the
  wrong lane on Windows.

⚠ **A value-form vector LOCAL takes a vector, or nothing (6.7.11).** `var v: f64v2 = <src>;` and
`v = <src>;` take their 16 / 32 bytes only from a source that IS that vector: a local of the type,
or a call declared to return it — by name (`mkv(41, 7)`), inside parentheses (`(mkv(41, 7))`),
through `fncallN(&mkv, ..)` / `callptr(&mkv, ..)` with the callee written `&f` (in parentheses too,
`callptr((&mkv), ..)`, 6.7.13), or (6.7.13) a
method call `s.mv(..)` on a single name, `impl S { fn mv(self, ..): f64v2 }` (on Windows each call
then passes the local's address as its hidden result pointer, as `mkv(..)` does — a method's before
`self`) — and (6.7.15) on a field chain, `w.s.mv(..)`, `pw.s.mv(..)`, `h.w.s.mv(..)`, `n.ps.mv(..)`
through a `*S` field, at every destination below a single name's method meets (through 6.7.14 the
untyped `var v = w.s.mv();` held one word, stack garbage per target, and the other destinations were
refused *… got `w`*) — and (6.7.16) on every other receiver the method arm takes: a parenthesised head,
`(*ps).mv()`, `(*pw).s.mv()`, `(s).mv()`, `(gw(&w)).s.mv()`, a call's result, `gw(&w).s.mv()`, `mks(1).mv()`,
`callptr(&gw, &w).s.mv()`, and a method's result mid-chain, `o.gp(&w).s.mv()` (through 6.7.15 the untyped declaration
held one word of stack garbage, an integer destination stored a word — `var x: i64 = (*ps).mv();` — and the annotated
declaration was refused *… got `(...)`*). An unannotated `var v = callptr(&mkv, ..);` / `fncall2(&mkv, ..)` is an `f64v2` local
(6.7.13), as `var v = mkv(..);` is — and (6.7.14, the user's decision D37, 2026-10-16: A) so is `var v = s.mv(..);`
(through 6.7.13 one word: x86_64 / aarch64 1, cx 155, Windows 195 where 161 is right). A method — and (6.7.14)
`callptr(&f, ..)` / `fncallN(&f, ..)`, wrapped too — declared to return another vector is refused as a by-name call is
(`vector return type does not match the declared type` / `.. the assigned variable`; through 6.7.13 the fncallN /
callptr form got the generic refusal below, *… got `callptr`*), and (6.7.15) so is a by-name call or a method of
another vector inside parentheses, `var v: f64v2 = (mk4(41));` / `w = (s.mv());` (through 6.7.14 the generic refusal,
*… got `(...)`*); so is (6.7.14, the user's decision D38, 2026-10-16: A)
a method's vector into a scalar, struct or pointer local, `var x: i64 = s.mv();` / `x = s.mv();`, as `var x: i64 =
mkv(..);` is (through 6.7.13 they stored a word: 0 on x86_64 / aarch64, 41 on cx / Windows) — and (6.7.15) any call
declared to return a vector assigned to a global that is no vector, `G = mkv(41, 7);`, `G = s.mv();`, `G =
fncall2(&mkv, 41, 7);`, and `fncallN(&f, ..)` / `callptr(&f, ..)` into a scalar local or declaration, `x =
fncall2(&mkv, ..);` / `var y: i64 = callptr(&mkv, ..);` (through 6.7.14 each stored a word: 0 on x86_64 / aarch64, 41
on cx / Windows; a vector global keeps its own refusal, below) — and (6.7.15) a by-name
call into a declaration annotated with a type of no integer width, `var x: f64 = mkv(41, 7);` (`f32`, `bool`,
`cstring`, an enum, `Vec`, `Result`, `Option`), as the method is: through 6.7.14 it compiled, `x` silently a two-slot
vector local.
Parentheses around the whole call are transparent at these destinations too (6.7.15, the user's decision D28,
2026-10-18: A): an untyped `var v = (mkv(41, 7));`, `var v = (s.mv());` or `var v = (callptr(&mkv, ..));` is the
`f64v2` local, and `var x: i64 = (mkv(41, 7));` / `x = (s.mv());` are refused (through 6.7.14 each held one word: 0
or 1 on x86_64 / aarch64, 154 / 155 on cx, 195 on Windows, and the integer destinations the result's word); and a
method — or `callptr(&f, ..)` — that STARTS an integer initialiser, `var x: i64 = s.mv() + 1;`, is refused as `mkv(41,
7) + 1` has been since 6.7.11 (6.7.15, D29: A; through 6.7.14 the result's word plus 1) — and so is one that starts
an ASSIGNMENT's right-hand side, `x = s.mv() + 1;` / `x = callptr(&mkv, 41, 7) + 1;` (6.7.16, the user's decision D25,
2026-10-19: A), and the parentheses change nothing for a call that starts an integer source either: `var x: i64 =
(mkv(41, 7)) + 1;`, `x = (mkv(41, 7)) + 1;`, `var x: i64 = (s.mv()) + 1;`, `var x: i64 = (mkv(41, 7) + 1);` and —
behind any number of leading parentheses, closing anywhere — `var x: i64 = (mkv(41, 7) + 1) * 2;` are refused with the
unwrapped spelling's words (6.7.16, D26: A; through 6.7.15 each stored the result's word plus 1: 1 on x86_64 / aarch64,
42 on cx / Windows). There is no vector `+`, so an operator after a vector call is refused at a vector
destination and at an untyped declaration too (6.7.16, the user's decision D24, 2026-10-19: A): `var w = mkv(41, 7) +
1;`, `var w: f64v2 = mkv(41, 7) + 1;`, `w = mkv(41, 7) + 1;`, `var w = s.mv() + 1;`, `var w = (s.mv()) + 1;` are refused
by name (*… got `mkv`* / *… got `s`* / *… got `(...)`*; `var w = (mkv(41, 7) + 1) * 2;` too), and at top level `var w
= mkv(41, 7) + 1;` is refused as the whole call is (through 6.7.15 the `+ 1` was dropped on x86_64 / aarch64, added to one lane on cx, a parse error on
Windows, and the method bound one word) — bind the vector first and read its lanes. Every other source is refused by
name (`a value-form vector local is initialised only
from a local of its type, a call declared to return it (..) or a dereference of a pointer to its
type (`*p`) - got `5``): a callee held in a variable (`callptr(fp, 41, 7)`, `fncall2(fp, 41, 7)`; an
unannotated `var v = callptr(fp, ..)` is one word), a word (`5`, `load64(&w)`, `&w`, a scalar local
or call), a call returning a struct (`var v: f64v2 = mq(41);` *… got `mq`* — 6.7.20: unwrapped and by name too,
which through 6.7.19 a struct of 9 bytes or more turned into *fn return struct-id differs from declared var type*),
the dereference of an untyped word (`*x`). Through a fn pointer held in a variable — the
one source whose refusal adds `; through a fn pointer held in a variable, give the target an
out-pointer` — give the target an out-pointer and have it store the lanes — `var v: f64v2 =
mkv(0, 0); var ig = callptr(fp, &v, 41, 7);` — which carries every lane on every target. A call to a
fn that does not exist (`var v: f64v2 = f64v2_splat(1.0);` without `include "lib/simd.cyr"`) is no
refused source: the undefined-function diagnostic names it (`undefined function 'f64v2_splat'`, then
`refusing to emit binary ..`), as at any other destination — inside parentheses too, and (6.7.14) as a
vector fn's `return` value and a value-form vector argument (`lanes(f64v2_splat(1.0))`). ⚠ Through
6.7.12 a method call was refused (*… got `s`*), and the unannotated `var v = callptr(&mkv, ..)` was one
word: `lanes(v)` was refused on x86_64 / aarch64 / cx and faulted on Windows; 6.7.11 and 6.7.12 printed
the out-pointer advice for every source and reported a call to a missing fn as a refused source (*…
got `f64v2_splat`*) ahead of the undefined-function lines — and 6.7.13 still did for the wrapped source
(*… got `(...)`*) and the `return`, and refused the argument with no undefined-function line at all.

**A dereference of a `*V` is the vector (6.7.13; the user's decision D34, 2026-10-15: A).** `var v: f64v2 =
*p;` and `v = *p;` with `p: *f64v2` copy the 16 / 32 bytes through the pointer, as `var q: T = *p;` copies a
struct — `p` a local, a parameter, a capture, a field, a global, a `: *V` call, `p + n`, inside parentheses
(`(*p)`), `**pp` of a `**f64v2`, and `*&w` of a vector `w`; `v` is a copy (writing either side leaves the other). A `*q` of another
vector type is refused as a local of that type is — `cannot copy 'q' into a variable of a different
struct/vector type: 'v'`, the same-size ones too (`*i32v4` into `f64v2`). ⚠ Refused since 6.7.11 (*… got
`*p`*); through 6.7.10 it stored one word, the high lanes stale (x86_64 210, aarch64 74, cx 98, Windows 146 where
161 is right). An unannotated `var v = *p;` (6.7.14, the user's decision D36, 2026-10-16: A) is a `V` local copied
through `p`, as `var v = mkv(..);` is the vector — `(*p)`, `**pp`, `*gp(p)` too — so `v` meets the vector rules
(`lanes(v)` passes it, `&v + 8` is its second lane); a `*pi` of no vector binds one word as ever. ⚠ Through 6.7.13 the
unannotated declaration bound one word, lane 0, silently (x86_64 114, aarch64 26, cx 98, Windows 146 where 161 is
right), and `return *p;` was refused.

**A store through a `*V` copies the vector (6.7.17; the user's decision D23, 2026-10-22: A),** as `w = u` does and
as a store through a `*S` copies the struct: `*pv = u;`, `*pv = mkv(4, 7);` (a by-name call, an explicit instance, a
method, `callptr(&f, ..)` / `fncallN(&f, ..)`, wrapped), `*pv = *q;` and `*(&w) = ..` (which is `w = ..`) write all 16 /
32 bytes, with `pv` any pointer to the vector — a local, a parameter, a field, `**ppv`, `*gp(pv)`, `pv + n` — in a fn,
a closure or at top level (a vector call there is refused: no frame). The source rules are `w = <src>`'s: another
vector is *cannot copy 'u4' into a variable of a different struct/vector type: 'pv'*, a word *a value-form vector
local is assigned only from .. - got `5`*, and `*pv OP= v` is refused as `w OP= v` is (*compound assignment to the
vector 'pv' points at is refused - a vector value is not an integer or a float ..*). ⚠ Through 6.7.16 the store wrote
one word: from a local its lane 0 (`*pv = u;` 42 on every target where 47 is right), from a call whatever word its
result register held (x86_64 / aarch64 2, cx / Windows 42), and `*pv += 1` added to lane 0.

**An explicit instance is a call by name (6.7.13).** With `fn mkg<T>(a: T, b: T): f64v2`,
`mkg<i64>(41, 7)` and `mkg<i32>(41, 7)` are calls declared to return `f64v2`, exactly as
`mkg(41, 7)` is: `var v: f64v2 = mkg<i64>(41, 7);`, `v = mkg<i64>(41, 7);`, an untyped `var v =
mkg<i64>(41, 7);` (an `f64v2` local), `(mkg<i64>(41, 7))`, `return mkg<i64>(a, b);` from a `:
f64v2` fn and `rd(mkg<i64>(42, 7))` into a `p: *f64v2` parameter all carry the vector. Into a
local of another type it is refused as any by-name call is (`vector return type does not match
the declared type` / `.. the assigned variable`), a scalar local (`var x: i64 = ..`, `x = ..`)
included. ⚠ Through 6.7.12 every receive tested `name(`: the assignment and the return were
refused, and the declaration silently dropped its annotation — `v` was one word, so
`load64(&v) * 10 + load64(&v + 8)` read 0 on x86_64 and aarch64, 154 on cx and 195 on Windows,
where 161 is right — and `var v: f64v4 = mkg<i64>(..)`, `var x: i64 = mkg<i64>(..)` and `x =
mkg<i64>(..)` compiled. A
vector annotation is now never dropped: `var v: f64v2 = idg<i64>(5)`, a generic returning a
scalar, meets the refusal above.

A vector-returning call that nothing receives — a statement `mkv(41, 7);` or `callptr(&mkv, 41,
7);`, a statement `s.mv(..);`, an operator fn declared to
return a vector, at top level too — runs, and its vector is discarded, on every target (6.7.12;
since 6.7.13 an unannotated `var x = callptr(&mkv, ..)` receives it, above). ⚠ Through 6.7.11 on Windows such a call passed no hidden
result pointer, so the callee wrote the vector through its first argument: a page fault, or
`s.mv(..)` overwriting `s`.

**A whole vector call is no scalar fn's return value and no word argument** (6.7.16, the user's decision D101,
2026-10-20), as it is no integer declaration's: `return mkv(41, 7);` from a fn declared `: i64` (or `: f64`, `: *T`, a
struct of 8 bytes or less, `cstring`, or no annotation), `return s.mv();`, `return mkv(41, 7) + 1;` (a call that starts
the value), a closure's value (`|k| mkv(k, 7)`, `|k| { return mkv(k, 7); }`), an argument to a parameter that takes a
word — untyped (`take(mkv(41, 7))`), an integer of any width, `cstring`, `f64` / `f32` — and an argument to a builtin
or an indirect call (`syscall(60, mkv(..))`, `store64(&x, mkv(..))`, `fncall1(f, mkv(..))`, `callptr(&g, mkv(..))`) are
refused by name, at the call, in every spelling the receives read (by name, an explicit instance, a method on any head,
`&f` through fncallN / callptr, inside parentheses): *a vector value cannot be returned as i64 - 'mkv' returns a
vector*, *a vector value cannot be passed to an integer parameter - 'mkv' returns a vector, passed to parameter 'n' of
'takei'* (*an f64 parameter* for an `f64` one), *… passed to 'syscall'*. A vector fn's own `return`, a value-form or
`*V` parameter and a parameter its callee ignores that is declared the vector (`fn takev(x: f64v2)`) are unchanged;
a bool parameter or return and a struct or pointer parameter keep their own refusals. An enum variant's constructor is
such an untyped parameter, `: stack` or boxed (6.7.21): `Ok(w)`, `Some(mkv())`, `Bv(w)` are refused *… passed to
'Ok'* — through 6.7.20 they passed one word, the check standing down for a callee with no source definition. ⚠ Through
6.7.15 each handed over one word — x86_64 / aarch64 rax's leftover (0), cx / Windows lane 0 (41), `return mkv(41, 7) + 1;` 1 / 42 —
and `return mkv(41, 7);` faulted on Windows (exit 5: the tail call passed `mkv` no hidden result pointer); 6.7.12
listed the untyped argument among the discarded results.

**A vector call is no operand anywhere, and no word slot's whole value** (6.7.16, the user's decision D100, 2026-10-20:
A) — wherever it sits, not only where it IS or STARTS an integer declaration's or assignment's source (6.7.11, D24-D26
above): a later operand (`var x: i64 = 1 + mkv(41, 7);`, `x = 1 + mkv(..)`, an untyped `var w = 1 + mkv(..)`, a
top-level `var X = 1 + mkv(..)`, `return 1 + mkv(..)`), the right side of a compound assignment (`x += mkv(..)`, `s.a +=
..`, `*p += ..`), a unary operator's operand (`-mkv(..)`, `!`, `~`, `*`), an operand inside an argument or a condition
(`take(mkv(41, 7) + 1)`, `if (mkv(..) == 1)`, `1 && mkv(..)`), a closure's (`|k| k + mkv(k, 7)`), and a whole call stored
into a field, an element or through a pointer to no vector (`s.a = mkv(..)`, `a[0] = ..`, a call result's `gp().b = ..`
/ `gi()[0] = ..`, `*p = ..` with `p: *i64` or an untyped `p`, `*(&x) = ..`), used as a condition (`if`, `elif`, `while`, `switch`, a `for` condition, `match`), an
index (`a[mkv(..)]`), a range bound (`0..mkv(..)`), a struct literal's field (`Pt { mkv(..), 1 }`) or a tuple literal's
element (`var t = (mkv(..), 3);`, `t = (3, mkv(..));`, `tk((mkv(..), 3))`, a multi-value `return (mkv(..), 3);`) is
refused at the call, once, in the words of what receives it: *vector return type does not match the declared type* (a
declaration, an argument, a condition, an index, a bound, a field or element of a literal, a multi-value `return`), *…
the assigned variable* (an assignment or a store, a tuple literal assigned), and a `return`'s D101's. Bind the vector first and read its lanes (`var w = mkv(41, 7); x += load64(&w);`). ⚠ Through
6.7.15 each compiled and used one word — x86_64 / aarch64 rax's leftover (`1 + mkv(41, 7)` gave 1, `x += mkv(..)` 0),
cx / Windows lane 0 (42, 41) — and `rd(mkv(41, 7) + 1)` into a `*f64v2` and `*mkv(41, 7)` crashed (139; cx a wrong
word; Windows exit 5). An operand in a multi-value `return`'s element (`return (mkv(41, 7) + 1, 3);`, `return (3,
-s.mv());`) is that element's, *… does not match the declared type*, in a declared and an undeclared multi-value fn alike
(6.7.17): through 6.7.16 it compiled in a declared one (x86_64 / aarch64 4, cx / Windows 45) and an undeclared one said
D101's *… cannot be returned as i64*.

**A vector value that is no call follows the call** (6.7.17, the user's decision D24, 2026-10-22: refuse them): a
vector local, a by-value vector parameter, a closure's captured vector and a dereference of a pointer to a vector
(`*pv`, `**ppv`, `*(&w)`) are refused in every word slot above, at the value, naming it as written — an argument to a
parameter that takes a word (`take(w)`: *a vector value cannot be passed to an integer parameter - 'w' is a vector,
passed to parameter 't' of 'take'*; *… passed to 'syscall'*), a `return` from a fn that returns no vector (`return w;`,
`return 1 + w;`, a closure's value: *a vector value cannot be returned as i64 - 'w' is a vector*), a declaration
annotated no vector, struct or bool (`var x: i64 = w;`, `: f64`, `: *T`, `: u128`, at top level `var X: i64 = *GP;`),
an operand, a condition, an index, a range bound, a literal's field (*vector type does not match the declared type -
'w' is a vector*), an assignment or a store to anything that is no vector (`x = w;`, `x += w`, `p.a = w`, `*pi = w`:
*vector type does not match the assigned variable - 'w' is a vector*). A tuple literal's element keeps its own words
(*a tuple element is i64, f64 or bool, not a vector* — `((w), 3)` and `(*pv, 3)` too, which compiled), a multi-value
`return`'s D25's, a bool's, a struct's and a pointer of another kind's their own, a vector global its own. Read a lane
through the vector's address (`load64(&w)`, `load64(&w + 8)`). ⚠ Through 6.7.16 each compiled and read lane 0, the same
on every target (`take(w)`, `return w;`, `var x: i64 = w;` and `if (w)` 4, `1 + w` 5 with `w` = (4, 7); `*w` crashed).
An ARRAY of vectors is refused in the same slots (6.7.17, the user's decision D103, 2026-10-22): a typed array's name
read as a word is its element 0, so `var wa: f64v2[2]; take(wa)` passed element 0's lane 0 — `take(wa)`, `return wa;`,
`var x: i64 = wa;`, `if (wa)`, `1 + wa`, `x = wa`, `syscall(60, wa)`, a tuple or multi-value element, a local or a
global, in a fn or at top level — and each is *… - 'wa' is an array of vectors* now. Pass its address (`rd(&wa)`,
`&wa + 16` is element 1) or read a lane (`load64(&wa)`). So is an UNTYPED declaration from one (the user's decision
D108, 2026-10-22): `var x = wa;` in a fn, a closure, and `var X = GA;` at top level bound that lane 0 and are *'wa' is
an array of vectors - an untyped declaration binds one word, its element 0's lane 0; take its address: `var p:
*f64v2 = &wa;`* (an array is no vector for D95 to copy; an `i64` array's `var x = a;` is its element 0, unchanged).

**An untyped declaration from a vector value copies it in a fn (6.7.17, the user's decision D95, 2026-10-22).** `var x
= w;` with `w` a vector local, a by-value vector parameter or a closure's captured vector — `(w)` too — declares a
local of w's vector type copied from w, as `var x: f64v2 = w;` does, as the untyped `var v = *p;` does (D36, above)
and as a struct's `var q = s;` does: `lanes(x)` passes it, `&x + 8` is its second lane, writing either one leaves the
other, and x meets every vector rule (`take(x)` is refused, above). At top level the same declaration — `var X =
*GP;`, `(*GP)`, `**GPP`, `*gp(GP)`, `*(&GW)` — is refused as `var w = mkv(41, 7);` is there, in the declaration zone
and after the first statement: *'\*GP' is a vector, and a vector value needs storage in a fn's frame - copy it inside
a fn*. ⚠ Through 6.7.16 both bound one word, lane 0, on every target: `fn r(): i64 { var w: f64v2 = mkv(4, 7); var x =
w; return rd(&x); }` gave 44 where the copy reads 47, `lanes(x)` was refused (*value-form SIMD arg must be a 16-byte
vector*), a captured vector's word was garbage, and `var X = *GP;` was 4.

⚠ **A struct-typed FIELD is a copy destination too (v6.6.10).** With `struct Box { v: P3; n; }`,
`b.v = p` copies the whole struct into the field. So does a call, method or operator that
returns a `P3` (`b.v = mk(1)`, `b.v = a.mk(1)`, `b.v = a + c`), a by-value `P3` parameter, a
pointer-mode `P3` local (the struct it points at, not the pointer), a global, and another `P3`
field (`b.v = o.b.v`) — and since 6.7.11 a `*P3` global, a call or method declared `: *P3`, a `*P3`
field and pointer arithmetic on one (`b.v = GP`, `b.v = gp()`, `b.v = w.p`, `b.v = GP + 1`: the
struct it points at; through 6.7.10 the field kept the pointer word). ⚠ Through 6.7.18 a free or generic call with a
struct-typed field among its arguments, at any depth (`b.v = half(o.v)`, `b.v = add(w, o.v)`, `b.v = half(half(o.v))`),
stored that field ARGUMENT instead of the call's result, at every size and on every target, silently (6.7.19). A struct of a different type is a compile error naming it, at every
size — a method or operator result of 8 bytes or less included (v6.6.11). Before v6.6.10
every one of these stored ONE word: `b.v.y` kept its old value, and from a parameter the stored
word was the parameter's address. A source that is not a struct (an integer, an untyped
pointer) still stores one word, capped at the field's size. An odd-sized struct field (3, 5, 6
or 7 bytes, such as `struct Odd { a: i8; b: i16; }`) gets exactly that many bytes from any
source, so the fields after it are never touched. Before v6.6.10 a method, an operator, a
top-level call or an integer stored 8 bytes into such a field, silently overwriting its
neighbours. A ZERO-SIZE struct field (`struct E { }`, `struct O { s: E; n; }`) takes no byte from any
source (6.7.13): `o.s = GP`, `o.s = gp()`, `o.s = (GP)` (a `*E`), `o.s = mk()` and `o.s = 5` leave `o.n`
as it was. Through 6.7.12 each of those stored an 8-byte word over the field's neighbour.

⚠ **A copy moves one struct into a variable of that SAME struct type.** `p = q` and
`var p: P3 = q` between two DIFFERENT struct types are a compile error since v6.6.6
(`cannot copy 'q' into a variable of a different struct/vector type: 'p'`), and so is a copy
between two different vector types (`f64v4 = f64v2`). Before v6.6.6 both compiled clean and
fell through to a plain 8-byte store: the assignment copied one word of three and left the rest
of `p` stale, and the declaration stored `q`'s *address* into a struct-typed slot, so `p.x` read
back a stack address. The struct-*literal* form (`var p: P3 = Q3{..}`) has been an error since
v6.6.5. A source that is **not** a struct or vector still binds as a pointer, unchanged.

The other direction is a copy too (v6.6.11): a struct **variable** taken from a struct-typed
FIELD — `q = b.v`, `var p: P3 = b.v`, into a local, a global or a by-value parameter — copies the
whole struct, byte-exact, and `p` is its own copy. Before v6.6.11 the assignment copied one word
and the declaration stored that word into a slot typed `P3`, so the next `p.x` SIGSEGV'd. A
struct-valued **call** assigned to a struct variable must return that struct, at every size and
through every call form: `p = mkq()` with `mkq` returning a different struct is refused
(`cannot copy 'mkq' into a variable of a different struct/vector type: 'p'`) as
`var p: P3 = mkq()` already was, and so are `z = y.same()`, `var z: Odd = y + y` and a generic
call whose inferred instance differs (`s = mk(r.v)` into a `Box<Pt>`: a FIELD argument infers
`T = i64`, so the call reaches `Box<i64>` — copy the field into a `Pt` variable first,
`var p: Pt = r.v; s = mk(p);`). The same holds for a struct-typed **global**, at top level and in
the leading declaration block: `var G: Odd = mkod2();` is refused wherever it appears. Before
v6.6.11 each of those stored one word, silently.

Two more field / global sources became copies in v6.6.12. **A struct-typed FIELD passed as a
by-value struct argument** (`take(r.v)` into a `: P3` parameter over 8 bytes), from any base (a
local, a global, a by-value parameter, a pointer-mode local), and through a generic instance
(`mk<P3>(r.v)`). The callee gets a COPY of the field, so writing through the parameter does not
reach `r.v`, at top level as in a fn — since v6.6.16 that copy is the callee's own, made on entry
as for every by-value struct argument (see below). From v6.6.12 to v6.6.15 a fn copied the field
into a frame temporary and top level, with no frame, passed the field itself, which the callee
then wrote. A field of a different struct type is refused (`cannot pass 'q' to a parameter of a
different struct type in a call to 'take'`). Before v6.6.12 the field's first word was passed as the struct's
address, and the callee SIGSEGV'd. **A top-level copy-init** — `var B: P3 = A;` from an inline
global, or `var G: P3 = BX.v;` from a global's field, in the leading declaration block or after
the first statement — gives `B` its own STRUCTSZ bytes and copies them. Before v6.6.12 `B` got one
8-byte slot holding `A`'s first word, and `B.x` SIGSEGV'd. A field reached through a POINTER is
such a source too (6.7.11): `var G: P3 = P.v;` with `P` a `*Box` global, `= (P.v)`, `= gp().v` with
`fn gp(): *Box`, `= VV.p.v` through a `p: *Box` field — through 6.7.10 `G` held the field's first
word and `G.x` SIGSEGV'd (a guest fault on cx), while the same line in a fn copied. So is a field read through any
other head (6.7.21): `= (*P).v`, `= P.mp().v` (a method returning `*Box`), `= (gp()).v`, `= fncall0(&gp).v`,
`= gp().mp().v`, `= (G).v` — through 6.7.20 each held the first word and SIGSEGV'd, in both zones; a head whose struct
result needs a frame (`= P.me().v`, `me` returning a `Box`) keeps its call's one refusal. And at top level a by-value
argument `take(gp().v)` passes the field, as in a fn (6.7.21; it passed the first word, SIGSEGV). A pointer-mode source
(`var p: P3 = mk();`, or a global initialised that way) still binds a second pointer to the same
struct, exactly as in a fn. The source must be declared ABOVE the copy: `var B: P3 = A;` before
`var A = P3 { .. };` is refused (`cannot copy-init 'B' from a global declared below it`), since
globals are initialised in declaration order and `A` has not been initialised when `B` copies it;
so is a call's field whose fn is declared below the copy in the leading block (`cannot copy-init 'G'
from a field of a call to a fn declared below it`), and (6.7.21) a field through any other head naming something
declared below it, named as written (`cannot copy-init 'G' from a field whose source names a fn, method or global
declared below it (declare it first): 'P.mp().v'`). **At 8 bytes or less too (6.7.16):** a source —
a whole global, a field chain's global, a `*T` global's name, any dereference — that a declaration
BELOW the copy stores at run time is refused with the same words (`var A: P8 = *GP8;` above `var GP8:
*P8 = &GS8;` read address 0 and faulted at startup; `var A: P8 = GS;` above `var GS = P8 { f() };` read
0). One the image holds from program start — a literal of constants (`var GS = P8 { 6 };`), a
constant — is no ordering problem there and is read, as any constant declared below is (6.7.15's D2
(a), 6.7.16's D14 (a)); over 8 bytes it is refused all the same (G's layout is decided before the
source is seen).

⚠ **A struct ARGUMENT is checked against its parameter (v6.7.3).** An argument whose static struct
type differs from the parameter's is refused by name, as the same copy into a variable is
(`var q: Q = p;`): `bq(p)` with `p: Pt` and `fn bq(b: Q)` reports `cannot pass 'p' to a parameter of
a different struct type in a call to 'bq'`. It covers every argument that HAS a struct type — a
named local (inline, pointer-mode `var p: Pt = alloc(16)`, or `u: *Pt`), a global, a closure
capture, a field, a call or method / operator result (named by the fn as the source spells it: `'mkp'`,
`'Pt.dup'` — 6.7.14; through 6.7.13 a method result was named by its fn name, `'Pt_dup'`) —
into a by-value parameter of any size, a `p: *T` parameter or a `s: Str` handle, through a call, a
method's arguments, a tail call and an operator's two operands (parameters 0 and 1 of `Q_add`), and
a method's `self` (`impl Pt { fn m(self: Q) }` with `p.m()`). A generic INSTANCE is its own struct:
a `Box<Pt>` passed where `b: Box` is declared is refused, and the reverse. (`gx(b)` for
`fn gx<T>(b: Box<T>)` was refused here from 6.7.3 to 6.7.7: `T` was not inferred through `Box<T>`,
so the call reached the `Box` base. Since 6.7.8 it infers `T = Pt` and calls `gx$Pt` — see
[Generic Functions](#generic-functions).) Parentheses around the WHOLE argument change nothing: `bs1((t))`,
`bs1(((t)))`, `bs1((mk(7)))` and `bs1((w.t))` are refused as `bs1(t)` is, at every size (6.7.11 — through
6.7.10 a by-value struct of 8 bytes or less took the wrapped spelling unchecked and read the other
struct's word; `(t.w)` and `(x) + 1` are values, as without the parentheses). A tuple literal's element
is read the same way: `((p), 1)` is refused as `(p, 1)` is, and since 6.7.13 so is a whole dereference of a `*P`
— `(*pp, 1)`, `((*pp), 1)`, `(*gp(), 1)`, `(*w.pp, 1)`, `(*(&p), 1)` — a struct value (the user's decision D2 (a),
2026-10-15; through 6.7.12 it stored P's first word); `(pp, 1)` and `(pp.a, 1)` are i64s. An argument with NO
struct type stays accepted: `&p` (an address, as
`var q: *Q = &p;` is — into a `*S` parameter since 6.7.16, and into a by-value struct since 6.7.17, a pointer to
another struct: below), an
untyped variable (`var u = &p; bq(u)`), a string, a call returning an
integer or a pointer, and a fn pointer (`fncall1(&bq, &p)`); a number into a struct of 8 bytes or less, whose word it is. Before v6.7.3 only a FIELD into an
address-passed parameter was checked: every other mismatch compiled clean and the callee read the
argument with its own layout — `bq(p)` read past the 16-byte `Pt` (0), `bs(mk1(p))` returned `b.v.y`
where `b.n` was 8, and `q + mkp()` or `sl(p)` for `sl(s: Str)` SIGSEGV'd.

⚠ **A float or a constant into a by-value struct over 8 bytes is refused (6.7.23).** Such a parameter takes the
struct's address, and a number is none: `take(2.0)`, `take(d)` with `d: f64` or `f32`, `take(5)`, `take(K)` of a
number's or a bool's `const` or an enum constant, `take(0)`, `take(true)`, `take(K > 1.0)`, operators on them and an
`if` expression whose every branch is one, through a call, a method, a named, tail or generic call and an operator's
right operand (`q * 2.0`), into an inline enum and a variant's payload too: *cannot pass an f64 to struct
parameter 'o' of 'take' - it takes the struct 'R'*. Through 6.7.22 each compiled and crashed when the call ran. `&q`, a
`*R`, a handle, an untyped variable and a string are addresses and pass.

⚠ **A pointer to ANOTHER struct into a `*S` / `**S` parameter is refused too (6.7.16; the user's decision D97,
2026-10-20).** The pointee is compared as the value is above: `nc1(&y)` with `y: Box<Pt>` and `fn nc1(p: *Box<i64>)`
reports `cannot pass 'y' to a parameter of a different struct type in a call to 'nc1'` (a `Box<Pt>` is not a
`Box<i64>`), and so do `nc4(&q)` with `q: Qd` into `p: *Pt`, `nc4(pq)` with `pq: *Qd`, and `nc2(&q)` with `q:
*Box<Pt>` into `pp: **Box<i64>` — an `&x` of a struct variable (named `x`) or of a typed pointer (one star more), a
`*Qd` local, parameter, global, capture, field, `: *Qd` call, method or generic call, `pq + n`, `*ppq` of a `**Qd`,
an if-expression whose every branch is one, `self` — through a call, a tail call, a method's arguments, a method
called by its fn name (`Pt_m(&q)`: an untyped `self` is a `*Pt`), a named argument and an operator's right operand,
at every depth (`**S`, `***S`) and for a generic instance either way (`gb<i64>(&y)` with `p: *Box<T>`). A pointer
to the declared struct, an untyped pointer (`var u = &p;`, `alloc(..)`) and `0` pass.
Through 6.7.15 every such pointer was passed unchecked and the callee read the other struct at its own offsets
(`nc1(&y)` returned `y.v.y`, 2, for `y.n`, 9). Since 6.7.17 (the user's decision D10, 2026-10-22) the same holds
into a BY-VALUE struct parameter — of any size, a tuple or a `Str` handle: `bq(u)` with `u: *Pt` and `bq(&p)` into
`fn bq(b: Q)` report `cannot pass 'u' to a parameter of a different struct type in a call to 'bq'`; a pointer to Q
itself (`bq(&q)`, a `*Q`) is still copied through (6.7.10's B7-1b). From 6.7.3 through 6.7.16 a typed pointer
converted freely there (the user's decision of 2026-10-08) and the callee read Pt's bytes as a Q (the filed repro:
68).

⚠ **A pointer of another DEPTH into a struct parameter is refused (6.7.17; the user's decision D11, 2026-10-22).**
A by-value struct takes a pointer of one star to its struct, a `*S` parameter one star, a `**S` two: `nc4(&pq)` or
`nc4(pp)` (a `**Pt`) into `p: *Pt` reports `cannot pass '&pq', a '**Pt', to a '*Pt' parameter in a call to 'nc4' - a
pointer of another depth`, and so do `nc2(pz)` (a `*Box<i64>`) into `pp: **Box<i64>`, `bv(&pq)` into a by-value
`Pt` (`to a 'Pt' parameter`) and `&h` of a handle (`var h: Pt = alloc(16);` — its `&` is the slot holding the
address, a `**Pt`; a `Str` handle's `&s` a `**Str`) — the argument named as the source spells it, both types
written out, at every source and path the pointee check above reads. A pointer of the parameter's depth passes, as do
`*pp` (a `*Pt`) and `**pp` (the struct value, whose address a `*Pt` takes), an untyped pointer and `0`. Through
6.7.16 a pointer of another depth passed: `nc4(&pq)` read pq's slot as the Pt (`p.x` was p's address) and `nc2(pz)`
read the Box as a pointer (139 on x86_64 and aarch64, a cx guest fault, exit 5 on Windows). A DECLARATION of a
pointer to a struct is judged the same (6.7.17; the user's decision D107, 2026-10-22): `var u: *Pt = &h;` with h a
handle, `var u: *Pt = pp;` with `pp: **Pt`, `var pp: **Pt = u;` with `u: *Pt` — a field, a call, `*ppp`, wrapped, a
capture, in a fn, the declaration zone and after the first statement — reports `cannot initialise 'u: *Pt' from '&h',
a '**Pt' - a pointer of another depth`; through 6.7.16 `u` held the handle's slot and `u.x` read its word as the Pt.
A pointer of the annotation's depth still converts (to any struct, `var q: *Q = &p;`), and `*pp`, an untyped
pointer, `0` and an inline struct (its address, D17) pass. The ASSIGNMENT is judged the same: `u = &h;`, `v = pp;`,
`pp = u;` into a local, parameter or global declared a pointer to a struct at another depth (in a fn, a `for` step or
at top level) reports `cannot assign 'u: *Pt' from '&h', a '**Pt' - a pointer of another depth`; a store THROUGH the
name (`*pp = u`, `**pp = p`) keeps its own rules.

⚠ **A struct value into a pointer of another kind is refused by name (6.7.13; the user's decision D5
(a), 2026-10-15).** `ri(s)` with `fn ri(p: *i64)` — or `*u8`, `*f64`, `**T`, any `*T` whose `T` is
no struct — and `s` an inline struct (a local, a by-value parameter, a value global, a closure's
captured copy, inside parentheses or not) reports `cannot pass 's' to a parameter that is not a
pointer to its struct type in a call to 'ri' - pass &s for its address`, as a vector local is refused
there (6.7.12) and a struct of another type into a `*Q` is (6.7.3). Write `ri(&s)` for the address.
Into a `**T` or a `*fn(..)` the message names no address (6.7.23): `&s` is none for that parameter either.
Through 6.7.12 it compiled and passed s's first field as the address (a fault on every target, or a
read through whatever that field held). A handle (`var h: Pt = alloc(16);`), a `*Pt` and a `Str`
hold the address in their word and pass it as before; a `*Pt` parameter still takes `&s` itself
(6.6.20), and an untyped parameter the word. Since 6.7.14 so is every other struct VALUE there, as
its vector twin is at every source (D31): a struct-typed field `ri(w.s)`, a by-value struct call
`ri(mk())`, a method or operator result `ri(o.dup())` / `ri(a + b)`, a dereference `ri(*pp)` /
`ri(**pp)` of a `*Pt` / `**Pt` — wrapped or not — reports `cannot pass 's' to a parameter that is
not a pointer to its struct type in a call to 'ri' - a struct value is no address` (naming the
field, the callee, the method as `Pt.dup`, or `*pp`), once. Through 6.7.13 each pushed the value's
first word as the address (139 on x86_64 and aarch64, a cx guest fault, exit 5 on Windows). An
address is no struct value: `ri(&w + 0)`, a `*Pt` field `ri(w.p)`, a `: *Pt` call or method, and
`ri(*ppi)` of a `**i64` pass as before. An untyped parameter keeps taking the word except an enum
variant's constructor — a `: stack` one (`Ok`, `Err`, `Some`, a program's own) or a boxed one (`enum B
{ V(x); }`, every argument of `V2(x, y)`) — which refuses a struct value at every size (6.7.21, D6 and
a19: § *The value form*).

**A pointer into a BY-VALUE struct parameter passes the struct it points at, at every size
(6.7.10).** `bs1(&s)`, `bs1(sp)` with `sp: *S1`, `bs1(gp())` with `fn gp(): *S1`, `bs1(h.p)` with a
`*S1` field, `bs1(sp + i)`, and an operator's right operand (`o + sp`, `o + &s`) give `fn bs1(b:
S1)` a copy of the struct — a `*T` local, parameter, global or capture, in a fn and at top level;
the callee's writes never reach the pointee. A `*U` of another struct is refused by name since 6.7.17
(D10, above; it converted through 6.7.16 and was read with the parameter's layout). Since 6.7.11 so do an if-expression whose every branch is a
pointer, whatever their steps (`t7(if (c == 1) { py } else { &s })`, `py` beside a `*B4`), and an
integer on the LEFT of a struct pointer (`t1(m + pb)`, `t1(n + pb)` with `n: i32`, `bs1(n + sp)`) —
through 6.7.10 those passed the address as the struct; an if-expression of a pointer and a value is
still the value's word. Since 6.7.14 so does `n + &x` with a narrow `n` (`bs1(n + &X)`, `n: i32`), the
pointer `&x + n` is (6.7.11's rule above) — through 6.7.13 it passed the address as the struct; `n + 5`
is still the value. Over 8 bytes this is what the address-passed parameter
always did; through 6.7.9 a struct of 8 bytes or less got the POINTER as its one word, and the
callee read the address as its fields, silently. An UNTYPED value is still the struct's word: an
untyped local holding an address (`var u = &s; bs1(u)`), an integer, an `i8` / `i16` / `i32` value.
The word a struct of 8 bytes or less travels in holds nothing but the struct (6.7.13): its bytes past
`sizeof(S)` are 0 — from a pointer into a by-value parameter, a by-value `self` from a `*S` receiver, a
handle (or a captured one) passed by value and `return q` of a `q: *S` parameter, as from a dereference
since 6.7.11. Through 6.7.12 the word of a 3, 5, 6 or 7-byte struct (and `return q`'s at 1, 2 and 4
bytes) carried whatever the frame held there, so `load8(&s + 3)` in the callee read a stale byte.

⚠ **A by-value struct PARAMETER is a COPY, at every width (v6.6.16).** A `q: P3` parameter over
8 bytes still TRAVELS by address — the caller passes its struct's address, so the calling
convention is unchanged — but the callee copies the struct into its own frame on entry, before
the body runs, and from there `q` is an ordinary local struct. Writing `q.z = 5` inside the callee
changes the copy and never the caller's struct, whatever the argument was: a named local, a
global, a pointer-mode local's heap object, a parameter passed on (`mid(q)` calling `bump(q)`),
a typed `self: P3` receiver (`p.bump()` and `P3_bump(p)` agree), a generic instance
(`bumpg<T>(p: T)` with `T = P3`), a call through a fn pointer (`fncall1(&bump, &p)`) or a field
(`take(b.v)`), in a fn or at top level. Before v6.6.16 the parameter WAS the caller's struct, so
every one of those writes reached the caller, and this guide said so here; only a field argument
inside a fn was copied. A callee that must change the caller's struct says so in its signature:
`fn bump(p: *P3)`, called `bump(&p)` — or a method with an untyped `self` or `self: *T`. Because
the copy is made on entry, an argument that is not a struct (`take(0)` for a `q: P3`) now faults
there even when the body never reads `q`. And `q` reads like any struct variable: a bare `q` where
an untyped value is expected (`raw(q)` into an untyped parameter, `load64(q)`, `return q;` from an
`i64` fn) is its first field, as for an inline local and for a struct of 8 bytes or less — before
v6.6.16 it was the caller's address. An untyped `var k = q;` is a copy of the struct (6.7.12, see
*An untyped binding*). Write `&q` for the address (of the copy). A struct of 8 bytes or less was
already a value: it travels in a register. An `async fn` refuses such a parameter (see *Other
limits* under async).

**A by-value argument is its value where it is written (6.7.7).** That struct (and a Win64 value-form
vector) travels by address and is copied in the callee's prologue — after every argument of the call
was evaluated — so when a LATER argument may write memory, the argument is copied where it stands
first: `rd(b, bump(&b))` passes `b` as it was before `bump` ran. A later argument may write when it
stores, assigns, applies `+ - * /` to a struct value (that struct's operator fn runs: a struct
variable, a field, and since 6.7.17 one reached through a typed pointer — `*p + 1`, `p.v + 1`,
`o.p.v + 1`), or calls a fn that may write; it is also read as writing when it holds an
if-expression, a block or struct literal, a `?`, or a builtin other than the loads (`load8` ..
`load64`) and `f64_add` .. `f64_neg` (`f64_add`, `f64_sub`, `f64_mul`, `f64_div`, `f64_from`,
`f64_to`, `f64_eq`, `f64_lt`, `f64_gt`, `f64_neg` — since 6.7.17 those take no copy, as a helper
wrapping them takes none). In a tail call that copy lives in the frame the `jmp`
would free, so `return f(b, .., bump(&b))` is an ordinary call (the 6.7.7 ruling, the user,
2026-10-09: "accept the TCO loss"). ⚠ Through 6.7.16 EVERY call among the later arguments counted
as a write, so `return f(G, n - 1, g(acc))` with `fn g(x) { return x + 1; }` lost its `jmp` and a
3,000,000-deep recursion overflowed the stack. Since 6.7.17 a call counts only when its callee may
write memory — a direct call, a generic one (`g<i64>(..)` or inferred) and a method on a struct or
typed-pointer receiver are judged by the callee's body. The compiler reads that body
conservatively: a callee counts as writing nothing only when it is declared to return nothing or
one scalar (`i64`, `u8`, `f64`, `bool`, ...), declares no parameter default, assigns only its own
scalar variables and parameters, stores nothing (no field, element, `*p` or global store, no store
builtin, `syscall` or `asm`), makes no indirect call and no closure, applies `+ - * /` to no
operand that may be a struct (an if-expression's value may be one), and calls only fns that write
nothing, directly or generically. That is necessary, not sufficient: anything else the body holds
counts as a write — among them a method call, a recursive or mutually recursive helper, a `match`,
`?`, `for .. in`, `defer`, a struct literal, a local `const` / `stack` / `secret`, a `*T` local or
parameter that is assigned or is an operator's left operand, a builtin other than the loads and
`f64_add` .. `f64_neg`, and a call that names an argument — as does an `async` / `#naked` callee,
one defined twice, a `private` name split across files, a base with `_str` / `_int` / `_ptr`
overload siblings, and a chain of helpers summarised more than 4096 deep. A call whose callee
writes nothing keeps the tail call's `jmp`. To keep it past any other helper, bind the argument
first: `var a2 = w(acc); return f(G, n - 1, a2);`.

From v6.6.6 to v6.6.15 every path that copied or returned such a parameter went through that
address: `q = r`, `q = mk(..)`, `q = b.mk(..)`, `q = a + b`, `q = G`, `r = q`, `G = q`, `q = w` (a
copy, not an alias) and `return q;` all moved the whole struct (with the copy on entry they are
the plain local-struct paths, and they still do). Before v6.6.6 they moved the POINTER
instead — `q = r` overwrote it and the next `q.z` SIGSEGV'd, `r = q` put the pointer in `r`'s
first field, and `return q;` returned the address as the value, silently. The declaration
`var y: P3 = q;` joined the list at v6.6.11 — before, it bound `y` as a second pointer to the
CALLER's struct, so `y.a = 9` changed the caller and `return y;` returned garbage. `Str` (and `Result` /
`Option` / `Tagged`) are unaffected: they are heap handles passed by value, so `a = b` between
two of them is still a rebind.

Two more shapes joined that list later in v6.6.6. Such a parameter now **dispatches an
overloaded operator** (`q + w`, in either operand position, for a scalar- or struct-returning
operator fn) — before, only an *inline* local dispatched, so `q + w` silently ADDED THE TWO
POINTERS and `var c: P3 = q + w` SIGSEGV'd. And **`&q` is the struct, not the slot**:
`load64(&q + 16)` now reads the same word `q.z` reads, where before it read the frame word
holding the pointer and returned 0. Both were silent, exit 0.

⚠ This is a rule about PARAMETERS, not about pointer-mode locals in general. A struct local
whose slot holds a heap handle (`var p: P3 = alloc(24);`) is unchanged and deliberately so:
`p + r` there is POINTER ARITHMETIC and does not dispatch, and `&p` is the slot — at every size
since 6.7.10 (the handle line: `var a: Num = 1; a + b` too). Only a
`p: *T` parameter denotes the caller's struct (`p.z` reads it) — and its `&p` is its slot too, as
for any pointer (6.7.9; see [Pointers](#pointers)).

⚠ At TOP LEVEL there is no frame to hold the result, so a struct-valued call there
(`mk(1);`, `var g: P3 = mk(1);`, `g = mk(1);`, `take(mk(1))` — and the method and operator
forms alike) is a compile error naming the fn — call it inside a fn. That includes a global
declared ahead of the first top-level statement, generic calls (`var G: W1<Pt> = mkw(p);`)
and non-generic ones (`var G: Pt = mkp(2);`) alike: before v6.6.11 that leading block was
never checked, so both compiled and `G.x` SIGSEGV'd, and after a statement the generic form
was checked against its 8-byte base and built too. The method and operator forms in that
leading block (`var G2: Q = Q0.mk();`, a generic method, `(Q0.mk())`, `Q0 + Q1`) are refused
since 6.7.9: before it they built and `G2.a` SIGSEGV'd. An untyped `var g = pair_fn(..)` of a
9-16 B struct still yields its first word.
Before v6.6.6 a struct result had storage only in the two declaration forms inside a fn —
`var p: T = f(..)` and the inferred `var p = f(..)` — and only for a plain fn call. Every other
form, at top level or not, compiled clean and crashed (a >16 B result was written through the
first argument — for a method, through `self`; for an operator, through its left operand) or
silently lost the second half of a 9-16 B one.

⚠ **An array local over the per-fn frame budget (about 120 KB) keeps STATIC storage** — one
buffer shared by every call and every thread — and the compiler says so:

```
warning:<source>:12:15: array local over the per-fn frame budget gets STATIC storage: one
buffer shared by all calls and all threads; use alloc() for per-call storage
        var bigbuf[200000];
                  ^
```

The position names the DECLARATION.

Its NAME is still scoped to its fn, so it cannot collide with a global elsewhere in the
program. Use `alloc()` when you need per-call or per-thread storage for a buffer that large.
The same applies to every array local when `CYRIUS_STACK_ARRAYS=0` is set.

⚠ **A struct-typed LOCAL used with a binary operator needs the matching `T_op` fn**, exactly as
a struct-typed GLOBAL always has. Before v6.6.5 the local form silently did an integer add on
the struct's first word instead of dispatching, so the same expression meant two different
things depending on where the operand lived:

```cyrius
struct H { v; }
fn H_add(a, b) { return a + b; }        # required — `h + 3` below dispatches here

fn f() { var h: H; h.v = 5; return h + 3; }
```

Without `H_add`, that now fails the build with *refusing to emit binary with 1 reachable
undefined function(s)*. The same holds for a struct **captured by a closure** — `var a = N { 1 };
var c = |x| a + x;` dispatches `N_add` from v6.6.5, where before it silently added the struct's
first word. Related: `var p: T = U { ... }` with `T != U` was silently accepted (`p` took U's
layout under T's name) and is a hard error from v6.6.5.

⚠ **An operator fn takes exactly two parameters**, and since v6.6.6 the compiler says so
(`'V2_add' expects 3 arguments, got 2`). Before v6.6.6 operator dispatch was the one call
position with no arity check, so `fn V2_add(a, b, c)` built clean and bound `c` to whatever was
in the third argument register — `a + b` returned a number computed partly from garbage. A
struct-returning operator is still two parameters: the hidden return pointer is not one of them.

⚠ **A generic operator fn binds its type parameters as its call does** (6.7.16; the user's decision D85 (a),
2026-10-20). The left operand is argument 0 and the right operand argument 1, read exactly as the free call
`P1_add(b, p)` reads them, so the operator calls the instance that call calls:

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

The same in the declaration zone and after the first statement. A struct carrier (`r: Box<T>`), a `p: *T` (`b +
&p`), an f64 (`b + 1.5` is a `G1<f64>`), a type parameter on the left operand (`fn P1_add<T>(l: T, r: Pt)`) and a
`: T` return bind as in the call; a right operand the call would bind nothing from (a field `b + w.s`, a method result
`b + p.dup()`) binds nothing here. A scalar binding of a generic whose body uses T as a struct, or of one whose bound i64 fails, is refused
naming the operator fn (*generic 'P1_add' has no i64 (or other scalar) instance*), as the call is, and a 9-16 byte or
larger instance result at top level needs a fn's frame, as the call's does. Through 6.7.15 the dispatch called the i64
base: `y.v` held `p`'s address, silently, and `y.v.a` was refused.

### Parentheses, struct operands and `Str` fields (6.7.6)

**Parentheses around a whole struct source are transparent**, at every depth and for every source
shape — a name, a field, a call, a method or an operator result — into every struct destination:
an argument (`rd3((a))`), a struct-typed field (`o.i = (z.k)`), a struct variable (`w = (j)`), a
declaration in a fn or at top level (`var q: P3 = (z.k);`, `var G: P3 = (A);`), a for step, and
(6.7.11) a nested-struct literal element (`H { 7, (mkq(4, 9)), 8 }`). A whole struct literal
initializer, too (6.7.14): `var q: P = (P { 5, 6 });` is `var q: P = P { 5, 6 };`.
Parentheses that are only PART of the source keep their meaning (`sz((a) + (b))` adds first).
Before 6.7.6 every one of these took the struct's FIRST WORD: an address-passed argument and a
declaration SIGSEGV'd, and a field or variable kept one word of the copy, silently. Until 6.7.11
a free call in parentheses as a literal element was a scalar for the nested struct's first leaf:
*unexpected '}'* at 16 and 24 bytes and at 8 bytes with two leaves, and a one-leaf struct took the
call's word even from another struct (refused by name now, as the unwrapped call is).
Until 6.7.13 a 9-16 byte METHOD or OPERATOR result in parentheses as a nested literal element
(`H { 7, (q.dup()), 8 }`, `(q + r)`) and a wrapped struct-typed field (`H { 7, (h.q), 8 }`) were
*unexpected '}'* too; they are the element the unwrapped source is now, refused by name where it is
(another struct, no frame at top level). Until 6.7.14 so was a struct NAME in parentheses as the element
(`H { 7, (q0), 8 }`, `((q0))`, a global `(G)`, in a fn or at top level): it is the element `q0` is, and
another struct's name is refused by name, as unwrapped. So is a dyn-returning call in parentheses as a `dyn` field's
element (`H { 7, (pass(o)), 8 }`, 6.7.13, the user's decision D17 (a), 2026-10-15; it was refused: *a struct
literal does not form a dyn*); at top level the element is refused once, by name (no frame). The untyped
`var x = (pass(o));` stays refused: a dyn result goes only into a dyn.
A `.field` or `.m(..)` written AFTER the parentheses sees through them too (6.7.14; the user's decision D24,
2026-10-16):
`(s).a`, `((s)).a`, `(p).a` and `(*p).a` for a `*S`, `(s).m()`, `(mk1()).a`, `(mk3(5)).b`, `(b.mk()).b`,
`(x + y).b` with a struct operator, `(h.q).b` for a struct-typed field and `(gp()).a` for a `: *S` call read
the field or call the method exactly as without them, chains included, and `(s).m();` is a statement — each
was *expected ';', got '.'* (a statement *unexpected '('*). The inside may itself begin in parentheses:
`((s).me()).a` is `(s.me()).a`, and so are `((p).me()).a`, `((*p).me()).a`, `((mk()).me()).a`, `((s).nx).a` for a
`*S` field and `(((s).me()).me()).a` (6.7.20; through 6.7.19 a `*S` after a head in parentheses was refused *the
value in these parentheses is not a struct*, while `((s).cp()).a`, a struct value, read). So does a `Str` HANDLE
(6.8.0): a `: Str` method's result or a `Str` field in parentheses — `(u.clone()).len`, `(w.s).len`, `(pw.s).len`,
`(o.w.s).len`, `(w.s.clone()).len`, `(w.s).eq(u)`, `((*u).clone()).len`, `((w).s).len` — reads as without them, as `(u).len`
and `(str_from(..)).len` already did; through 6.7.24 each was refused *the value in these parentheses is not a
struct*. A postfix `?` on that
statement propagates as `s.m(x)?;` does: `(s).m(x)?;`, `(*p).m(x)?;` (6.7.20; it was *expected ';', got '?'*)
— when the chain ENDS at the method call; a field read followed by `?` (`(s).a?;`, `(mk()).a?;`, `(s).me().a?;`)
stays *expected ';', got '?'*, as the unwrapped `s.me().a?;` is (6.7.20, the user's D12; see *`?` Propagation
Operator*). Parentheses around a value that is no struct
(`(x + 1).a`) are refused by name, a store through them (`(s).a = v;`, `(s).a += v;`) is refused by name
(write `s.a = v`; by `cyrius lint`'s `--syntax-only` too since 6.7.16 — it passed them), and at top level a struct result is refused once (no frame), as without them.
A field READ alone through parentheses is not a statement, as `s.a;` is not (6.7.15, the user's D60, 2026-10-18):
`(s).a;`, `(p).a;`, `(*p).a;`, `(w).p.a;` are refused once (*the field read 'a' is discarded - a statement is an
assignment or a call*) — 6.7.14 compiled them and threw the value away. A call anywhere keeps the statement, as
without the parentheses: `(mk1()).a;` as `mk1().a;`, `(s).m();`, `(s).me().a;`, `(x + y).b;` with a struct operator.
A whole assignment DESTINATION in parentheses is not a statement either (6.7.15, the user's D19, 2026-10-18):
`(*p) += 1;`, `(*p) = 1;`, `(n) = 7;`, `((n)) = 7;`, `(s.a) = 3;`, `(*(&s)) -= 1;` are refused once, by name,
quoting the statement without its parentheses (*an assignment's destination is not parenthesised - write
`*p += 1`*) — they were *unexpected '('*. Parentheses around a value that is no place (`(n + 1) = 7;`) and a tuple
literal keep *unexpected '('*. A SUBSCRIPT store through a parenthesised base — `(pn)[0] = 1;`, `(*(&pn))[1] = 2;`,
`(pn)[0] += 1;` — is refused once, at the `(`, in the words the read `(pn)[0]` gets (6.7.16, the user's D22,
2026-10-19: `a subscript's base is a name, a *T field or a call returning *T - name the pointer first (var q: *T =
..; q[i])`); it was *unexpected '('*. Dropping the parentheses is no fix there: `*pn[0]` is `*(pn[0])`. A classic-for
step takes the same words, once (6.7.16): `for (..; ..; (n) = 7)`, `(*pn) += 1`, `(pn)[0] = 2` and `(s).a = 3` were
*expected '=', got* the token after the `(`; a parenthesised value (`(n + 1) = 7`) or a call (`(s).m()`) as a step
keeps *expected '='*.
The same holds for a struct fn's **return value** (6.7.6): `return (j);`, `return (mk3(v));`,
`return ((j));` and `return (a + b);` are `return j;`, `return mk3(v);` and `return a + b;`, in
both return classes (a retptr struct over 16 bytes, a 9-16 byte struct in two registers) — they
were refused (*return must be a bare local identifier ...*, *... got `(...)`*) — and so is
`return (a) + b;`, a parenthesised left operand. A refused shape inside the parentheses is
refused as it is without them.

**A struct result over 8 bytes is a valid RIGHT operand** of an operator whose parameter takes it
by address (a `*T` parameter, or a by-value struct over 8 bytes): `s - mk3(4)`, `s - s.dbl()`,
`p + p.dup()` for a 16-byte `p` — the result lands in a frame temporary whose address is passed.
At top level there is no frame, so `G + G.dup()` and `G + mk2(3)` are refused by name (*... is
passed by address (a struct over 8 bytes) ...*; *(a `*` parameter)* when the operator fn takes a
`*T`), as a `*T` operand of 8 bytes or less already was. Before 6.7.6 the operand's first word was passed as
the struct's address: SIGSEGV.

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

**A struct result is a LEFT operand too, and dispatches from its own type** (6.7.6): the result
of a call, a method or an operator that returns a struct by value — `mk3(4) - s`, `p.dup() + p`,
`a + b + c` with a struct-returning `+`, `(mk3(4)) - s`, `mk3(4) * s` — calls `T_op` for the struct
it returns, exactly as a struct variable in that place does: an operand of 8 bytes or less is
passed by value (or, to a `*T` parameter, through a temporary), a larger one by its temporary's
address. A missing `T_op` is refused by name (*refusing to emit binary with 1 reachable undefined
function(s)*, naming `T_op`) — `mkw(3) + 4` for an 8-byte `W` with no `W_add` too — and so is an
operator fn whose first parameter is another struct. At top level, a left operand that needs a
frame (an address-passed one) is refused by name, as the right operand is. Before 6.7.6 only a
NAME typed the left operand: a call's result was an untyped word, so `p.dup() + p` added the two
first words (2 where 6 is right), `a + b + c` added an address to a first word and crashed, and
`mk3(4) - s + 10` dispatched `P3_add` — from the struct type `s` left behind. A `Str` result is a
heap handle and never dispatches (`gs() + 8` is pointer arithmetic). The same expression works as
an argument (`sz(mk3(1) + a)`), a declaration's initialiser (`var r = mk3(4) - s;`, `var q: P3 =
mk3(1) + a;`) and a struct fn's return value (`return mk3(1) + a;`) — those two were `expected
';', got '-'` before 6.7.6, the receive having taken the call alone.

**A struct-typed field or a `*T` dereference is a LEFT operand too** (6.7.10, the user's decision):
`w.s + a`, `p.s + a` through a `*W`, `mk(1).s + a`, `self.s * a`, `o.w.s - a`, `(w.s) + a`, `*p + a`,
`(*p) + a`, `*gp() + a` and `*w.ps / a` call `S_add` (`S_sub`, `S_mul`, `S_div`) for the field's
struct, or the struct the `*S` points at, exactly as a struct variable in that place does, at every
size: into a `*S` parameter or over 8 bytes the field's own address (or the pointer) is passed — a
write through it reaches the field — else its value. The result is a struct value: it is copied by
a declaration or an assignment, passed, returned (`return w.s + a;` from a struct fn) and chained
(`w.s + a + a`). A missing `S_op` is refused by name as for a variable (`w.s + 1` with no `S_add`),
as is an operator fn whose first parameter is another struct, and, at top level, a 9-16 byte result
(`var G: H = GW.s + A;`). Through 6.7.9 only a variable or a struct result typed the left operand:
`h.p - s` subtracted the first words (250 where `P2_sub` gives 139), silently, at every size. A
`*T` field itself is a pointer (`w.p + 1` steps it), a `Str` field a handle, and `-w.s + a`
negates a word first (no dispatch) — as `-s + a` does since 6.7.11 (see below). A whole field of 3, 5,
6 or 7 bytes used as a value — this operand, an argument (`take(w.s)`), `return w.s`, a right operand, an
untyped `var u = w.s`, a top-level `var G: S3 = GW.s` — reads exactly the field's bytes, its word's padding
0, and a zero-size one reads none (6.7.13), as a dereference of a `*S` of 1 to 7 bytes does since 6.7.11
(see below). Through 6.7.12 it was loaded as an 8-byte word: up to 5 bytes past the object landed in the
padding, and an object ending exactly at the end of a mapping faulted.

**An integer operator's result is an integer** (6.7.11): with an integer left operand, `n - s` on a
struct `s` is arithmetic on the struct's first word (its word, at 8 bytes or less), and the result is an
integer whatever the operator — `+ - * / % << >> >>>`, `& | ^`, a comparison, `&&` / `||`, `+| +? -| -?
*| *?` and `~s` — so `n - s + 10` is `(n - s) + 10`. Through 6.7.10 the result kept the right operand's
struct type, and the next `+ - * /` dispatched on it: `n - s + 10` called `S_add(&s, 10)` and discarded
`n - s` (a crash when `S_add` read its right operand as a struct), `(n < s) + 1` and `(~s) + 1` likewise,
and with no `S_add` each was refused as an undefined function. (`!s` was always an integer.)

**Unary minus on a struct is integer negation of its word** (6.7.11, the user's decision of
2026-10-13): `-s` negates the struct's first word (its word, at 8 bytes or less) and the result has
no struct type, exactly as `-w.s` on a struct-typed field — so `-s + t` is an integer add at every
size, never `S_add`, and as a right operand `t + -s` passes the negated word, as `t + -w.s` does.
Through 6.7.10 the negation kept `s`'s struct type and slot: `-s + t` over 8 bytes called `S_add(&s,
&t)` with the minus dropped (`s + t`'s value), at 8 bytes `S_add` with the negated word as the
struct, and `t + -s` over 8 bytes passed `s` itself. Nothing is refused. `-` on an f64 / f32 is a
float negation, and on a `u128` the 128-bit `0 - x`, as before.

**A whole dereference is a struct value as an argument and a right operand too** (6.7.10, decision 6):
`take(*p)`, `take((*p))`, `take(*gp())`, `take(*w.ps)`, `take(*(p + 1))` and `a - *p`, `a + (*p)` pass
the struct `p` points at exactly as a struct variable in that place does — to a by-value parameter over
8 bytes (or an operator's) the pointer, which the callee copies, so its writes stay in its copy; to a
`*S` parameter of any size the pointee itself, so a write reaches it. A dereference-led operator result
is an argument like any other (`take(*p + a)`; at top level a 9-16 byte one is refused by name, as
`take(GW.s + a)` is). A `*U` of another struct is refused by name (*cannot pass '*pu' to a parameter of a
different struct type*) at every size and into a `Str` parameter — since 6.7.11 a by-value parameter of 8
bytes or less too (`take8(*pu)`, `take8((*pu))`, `take8(*w.pu)`, `take8(*self)` in another struct's impl:
through 6.7.10 it compiled and passed U's bytes); the pointer `take8(pu)` still converts. The dereference is
named as the source spells it, from its `*` — `'*gu(pu)'`, `'*w.pu'`, and so in every refusal of a struct value
dereference: a pointer of another kind (`'*gps(&s)'`), a return (`` `*gu(pu)` ``), a copy (`'*h.pu'`) — since
6.7.16; through 6.7.15 by its operand's last name (`'pu'`, `'*s'`, `` `*pu` ``). A `*U` source that is no
dereference is named the same way (6.7.16): `l = gq(&q)` and `o.s = gq(&q)` refuse `'gq(&q)'`, `l = h.pq` `'h.pq'`,
`return gq(&q);` `` `gq(&q)` `` — through 6.7.15 the chain's last name, for a call its argument (`'q'`, `'pq'`); in
pointer arithmetic the pointer operand (`l = gq(&q) + 1` is `'gq(&q)'`). An untyped `*x`
is still the word it reads. Through 6.7.9 the word the
dereference read was passed as the struct's address — a crash on every target. Under 8 bytes a
dereference reads exactly the struct's bytes wherever it is a value — a global declared from it (in
the declaration zone or after it), a by-value argument, `return *p`, an operator's operand — and its
word's padding is 0 (6.7.11): through 6.7.10 it loaded the whole word at `p`, so the bytes after the
object filled the padding (`load8(&G + 3)` of a 3-byte `G` read the next byte) and an object ending
a mapping faulted. A dereference of a ZERO-SIZE struct reads no byte (6.7.13): as a value its word is 0,
into a `*S` parameter it passes the pointer, and `*p + l` dispatches `S_add` as at every other size;
through 6.7.12 it loaded the 8 bytes at `p` (a fault when the object ended a mapping).

**A dereference of an address-of is the struct it names** (6.7.13): `*(&x)` / `*&x`, with `x` an inline
struct — a local, a by-value parameter (`&q` of an address-passed one is the caller's struct, 6.6.6), a
value global, a closure's captured copy of one — is the struct value `x` is, wherever a dereference of a
`*S` is one: `take(*(&x))`, `bp(*(&x))` into a `*S` parameter (the struct itself), `var d: S = *(&x);`,
`l = *(&x)`, `o.s = *(&x)`, `q = *(&x)` through a `*S`, `*(&x) = v` (copies `v` into `x`), `return
*(&x)`, `*(&x) + a` (dispatched) and `a - *(&x)`, in a fn and at top level; another struct's is refused by
name, as `x` itself is. Through 6.7.12 it was an untyped word load: over 8 bytes `take(*(&x))` passed x's
first field as the struct's address and `var d: S = *(&x);` was a handle holding it (a crash on every
target), the assignments stored one word, `return *(&x)` was refused, and another struct's compiled. A
handle's or a `*T`'s `&h` is its slot (the handle line), so `*(&h)` of a handle is still the untyped word the
slot holds. **`*(&p)` of a typed pointer is `p`, its type kept** (6.7.15, the user's decision D21, 2026-10-18:
A): with `p: *f64v2`, `**(&p)` is the vector `*p` is (`lanes(**(&p))`, `return **(&p);`, `var v = **(&p);`);
with `ps: *S`, `(*(&ps)).y` reads the field and `**(&ps)` is the struct; through a `pb: *u8`, `**(&pb)` reads
and writes one byte, as `*pb` does; and `*(&p) + 1` steps as `p + 1` does — a local, a parameter, a closure's
capture or a global, inside any parentheses. ⚠ Through 6.7.14 it was the untyped word: `**(&p)` was refused at
every vector destination and an unannotated `var v = **(&p);` bound one word and a stack word (x86_64 178,
aarch64 42, cx 98, Windows 146 where 161 is right), `(*(&ps)).y` was refused, and through a `*u8` `**(&pb)` read
and wrote a whole word. `&x + n` is still a byte pointer, so `*(&x + 8)` (and `*(&p + 0)`) is the word at that
address. `*(&x) OP= v` is
refused as `x OP= v` is (*compound assignment to struct 'x' is refused*; write `x = x + b`) — since 6.7.14,
the user's D17 (a) of 2026-10-16; through 6.7.13 it operated on x's first word (6.7.5), so `*(&s) += 10`
turned s.x 3 into 13. `*(&h) OP= v` of a handle and `*(&n) OP= v` of an `i64` scalar keep the word op. `*(&p) OP= n`
of a typed pointer is `p OP= n`: `*(&pi) += 1` of a `pi: *i32` steps 4 bytes, as `pi += 1` does (6.7.16; through
6.7.15 it stepped one byte, where `*(&pi) + 1` stepped the element). **`*(&x)` of a narrow integer `x` is `x`, at its
width** (6.7.16, the user's decision D21, 2026-10-19): with x an `i8`..`i32` / `u8`..`u32` local, parameter or global,
`*(&x)` reads x's bytes as `x` reads them (sign- or zero-extended) and `*(&x) = v` / `*(&x) OP= v` write x's width,
as `x = v` / `x OP= v` do — `var y = *(&GQ);` of a packed `i32` global is GQ, `*(&GQ) = 7` leaves the
next global alone, `*(&a)` of an `i32` -1 is -1. ⚠ Through 6.7.15 it was the untyped word: the read took the next
global's bytes (5 + (9 << 32) where 5 is right) and an `i32` -1's zero high half (4294967295), and the store wrote 8
bytes, zeroing the next global. A parameter is x too since 6.7.16 (D72: a narrow parameter is narrowed in the fn; it
kept the caller's word). A closure's capture of one is x too (6.7.19): `*(&n) = 300` of a captured `i8` stores its byte
and n reads 44, as in the fn, and the capture is read at its width, so a store through `&n` into a `*i8` is seen; through
6.7.18 `*(&n)` was the env word (`*(&n) = 300` stored 300 into an `i8`) and the capture read the whole word (a byte
stored through `&m` into a captured `i8` 5 read 249). **And of an `f64` / `f32` /
`bool` variable** (6.7.16, the user's decision D70, 2026-10-20) `*(&f)` is f, with f's type: `var g: f64 = *(&f) + 1.0;`
is 2.5, `*(&f) = 2.5` and `*(&f) += 1.0` store and add as floats (an `f32` at its 4 bytes; an f64 into an `f32` rounds
and an integer constant warns, as `f = v` does), and `*(&b)` of a bool is a boolean value — a `b: bool` argument, a
bool declaration, an if-expression's bool branch take it, and as a dyn source it takes bool's impl as `b` does (a narrow
integer's `*(&h)` its type's) — while `*(&b) = 5` and `*(&b) += 1` are refused naming b, as `b = 5` and `b += 1` are;
a local, a parameter or a global, in a fn, a for step and at top level. ⚠ Through 6.7.15 it
was the untyped word: `*(&f) + 1.0` added the two bit patterns as integers (warned *integer arithmetic with an f64
right operand*), and `*(&b)` was an integer, refused into a bool and as a dyn source. `*(&k)` of a closure's captured
`f64` / `f32` k is k too, since 6.7.19 (*Closures*: a captured float is that float): `*(&k) + 1.0` is a float add on the
closure's copy, `*(&k) += 1.0` adds as a float; through 6.7.18 it was the env word, as the capture's own read was. So is
`*(&b)` of a captured `bool` b (6.7.19): a boolean — a bool argument and a bool declaration take it — and `*(&b) = 5` /
`*(&b) += 1` are refused naming b, as in the fn; through 6.7.18 it was the env word, an integer (refused into a bool, and
the stores built clean). Any other capture (an `i64`, an untyped one) keeps its env word, which is its value.
**`*(&t)` of an inline `Str` is `t`** (6.7.16, the user's
decision D71, 2026-10-20): wherever a `Str` value is taken, `*(&t)` / `*&t` is t's header's address, as `t` is (see
*An inline `Str` passes its header*) — `var h: Str = *(&t);` (and the untyped `var h = *(&t);`) is a second handle on t's header,
`f(*(&t))`, `fp(*(&t))` into a `*Str`, `gg<Str>(*(&t))`, the inferred `gg(*&t)` (which binds `T = Str`) and
`h.eq(*(&t))` pass it, `u = *(&t)` into an inline `Str` copies it, `k = *(&t)` rebinds a handle, `p = *(&t)` / `var p:
*Str = *&t;` take it — a global's and a closure's captured copy too, in a fn and at top level; and `*(&t) = v` is `t =
v` (a copy), `*(&t) OP= v` is refused as `t OP= v` is — and with t a closure's captured copy `*(&t) = v` copies v's
header into the closure's copy (since 6.7.17, the user's decision D20, 2026-10-22; through 6.7.16 v's first word went into
the copy's data word), as a captured struct's `*(&s) = v` does: the enclosing fn's t is untouched. Its `*(&t) OP= v` is refused as a local t's is (6.7.17; it
stepped the copy's data word). A frame's t keeps every refusal t has, named at t: `return
*(&t);` from a fn returning `Str`, `G = *(&t);`, `w.s = *(&t);`, `*ps = *(&t);`, `W { *&t, 1 }`. ⚠ Through 6.7.15 it
was t's data word (`str_len(h)` 0), the assignments warned *assigning non-pointer to typed pointer*, the refused stores
compiled, and `*(&t) = gt` wrote gt's first word into t.data. A position that takes no `Str` value (`fncall1(&f,
*(&t))`, an untyped parameter) keeps the word, as `t` does.

**A store through a `*S` copies the struct** (6.7.11, the user's decision of 2026-10-13): `*p = v` with
`p` typed `*S` — a local or parameter (`*self` in an impl method too), a global (`*GP = v`), `*(p + n)`,
`*gp()`, `*w.p`, `**pp` through a `**S` (6.7.14) — copies exactly `sizeof(S)` bytes (none for a zero-size struct) from any `S` value
`G = v` takes: a local, a by-value parameter, a global, a field `w.s`, a call, a method or operator
result, a handle or a `*S` (`*p = q` copies the struct `q` points at; `q` is not rebound), `*q` — in a
fn, at top level and in a for step, so `*p = l`, `p = l` and `G = l` (with `p = &G`) agree. A struct of another type is refused by name
(*cannot copy 'u' into a variable of a different struct/vector type: 'p'*), and `*p OP= v` as `l += a`
is (*compound assignment to the struct 'p' points at is refused*; write `*p = *p + b` — through a `**S` the operand
is named as written since 6.7.15, *the struct '\*pp' points at*, write `**pp = **pp + b`; it named 'pp'). Any other value
— an untyped one, an integer — is stored as the struct's word at `sizeof(S)` bytes, at most 8, never
past the object (`*p = 0` clears a 3-byte struct's 3 bytes, a 16-byte struct's first 8). At top level a
call, method or operator result over 8 bytes has no frame to land in and is refused, as into a struct
global. Through 6.7.10 the store was the 8-byte word whatever the struct: a zero-size struct took 8
bytes over the next global, one of 3 to 7 bytes overran the object, one over 8 bytes kept only its first
8 (a 16-byte one's second field stale), `*p = q` stored the pointer, and `*p += a` added to the first word.
A call returning several values is no `S` value: `*p = mk();` is refused as `G = mk();` is (*a multi-value
call 'mk' is not assigned to struct 'P2' - bind it first*; 6.7.13, the user's decision of 2026-10-15) —
through 6.7.12 it stored the call's first value as the struct's word. A `*i64` still takes that word.

**An untyped binding of a struct-returning operator takes its struct type at every size** (6.7.10,
the user's decision): `var c = a + b;` with `fn S_add(..): T` declares `c` an inline `T` — `c.f` reads
and writes it, `c + c` dispatches again, `take(c)` passes it — whatever the left operand is (a
variable, a field, a dereference, a call, wrapped, chained); the operator's return type wins over a
leading call's (`var c = mk(4) * b;` is `S_mul`'s type), as it did over 8 bytes, where the result's
temporary becomes `c`. Through 6.7.9 a result of 8 bytes or less was an untyped word: `c.f` was *no
struct type in scope for 'c'* and `c + c` added integers — and 6.7.10's packed fields moved `struct
C4 { r: u8; g: u8; b: u8; a: u8; }` from 32 bytes to 4, so `var c = A + B; c.g = 1;` stopped
compiling until this. An operator returning an integer leaves the binding untyped, and an untyped
global keeps the result's word at every size. So does a comparison, and so does either one after a
LEADING CALL (6.7.11): a call's struct types the binding only when the call is the whole initialiser —
through 6.7.10 `var r = mk3(4) - s;` with an integer `P3_sub` took `mk3`'s `P3`, so `r.x` dereferenced
the integer, and `var r = mk2(1) == p; return r;` returned a 16-byte struct from an 8-byte slot; both
are refused now (*no struct type in scope for 'r'*, *... got `r`*).

The same rule holds for **every whole struct result** (6.7.11, the user's decision of 2026-10-13): a
method chain of 8 bytes or less (`var c = a.d().d();`), an if-expression whose branches are a struct of 8
bytes or less (`var c = if (k == 1) { mk(7) } else { mk(9) };`) and a 9-16 byte operator or method result
in parentheses (`var c = (a + b);`, `var e = (a.m());`) each declare `c` the struct, as the annotated
form does and as a single method and the same chain over 8 bytes always did. Through 6.7.10 each was an
untyped word: `c.v` was *no struct type in scope for 'c'*, `c + 1` added to the word (now it dispatches
`S_add`, or is refused if there is none), and `take(c)` passed the parenthesised 9-16 byte result's
first word as its address. A method chain ending in an integer method stays untyped; a scalar
annotation (`var c: i64 = (a + b);`) keeps the first word; an untyped global keeps the word (a whole free call
excepted since 6.7.14, a method, operator or known `&f` result since 6.7.15, and an if-expression since 6.7.16, above).

**So does an untyped name of a struct value** (6.7.12, the user's decision of 2026-10-15): `var q = p;`
(or `var q = (p);`) in a fn, with `p` an inline struct local, a by-value struct parameter (`self: T`
included) or a closure's captured copy of one, declares `q` a copy of `p`'s struct, as `var q: P = p;`
does — `q.y` reads and writes the copy (`p` is untouched), in a fn and inside a closure that captures `q`,
`take(q)` passes it, and `q + p` dispatches `P_add`. Through 6.7.11 `q` was `p`'s first word: `q.y` was *no
struct type in scope for 'q'* (*undefined variable 'q'* in a closure), `take(q)` passed the word as the
struct's address, and `q + 1` added to it (now it dispatches `P_add`, or is refused if there is none). A
bare `q` where a value is expected is still the first word (`return q;` from an `i64` fn). Since 6.7.13
(the user's decision D6 (b), 2026-10-15) an inline struct GLOBAL named in a fn is such a source too:
`var q = G;` (or `var q = (G);`) with `var G: P = P { 3, 4 };` is a copy of `G`, as `var q: P = G;` is —
`q.y = 9` leaves `G` untouched, `take(q)` passes it, `q + G` dispatches `P_add` (through 6.7.12 `q` was
`G`'s first word: `q.y` *no struct type in scope for 'q'*, `take(q)` a fault, `q + 1` an integer add).
Unchanged: a `*T` source stays a plain word (an untyped impl `self` is one), and so does a HANDLE — a
local, a handle global (`var GH: P = 0;` then `GH = alloc(16);`), a local that shadows the global — whose
word is the struct's address: `var q = h;` is that address, `q + n` byte arithmetic on it; an untyped
global keeps the word (`var H = G;` at top level); a tuple stays refused (*tuple 't' used as a value*).

**A `: Str` field is a `Str` handle as a source.** `h.name` into a `Str` parameter, variable or
field, or an untyped one, is the handle as ever (a pointer-mode struct variable rebinds to it,
the 6.6.16 handle rule). Into a struct VALUE of another type it is refused by name, as a `Str`
variable is: `bq(h.name)` for `fn bq(b: Q)` reports `cannot pass 'name' to a parameter of a
different struct type in a call to 'bq'`, and `var q: Q = h.name;`, `q = h.name`, `o.q = h.name`
and `q + h.name` are refused alike. Before 6.7.6 they compiled and read `Q`'s fields out of the
Str's 16-byte header and past it.

The result of a name intrinsic — `mulh64(..)`, `fncall0`..`fncall8(..)`, `callptr(..)` — is an
untyped word whatever its last argument was: `fncall1(&f, n) + 1` with `n` a struct adds 1. Before
6.7.6 it kept the last argument's struct type and dispatched that struct's `_add`. When the callee
is written `&f` — a KNOWN callee — the result is typed as the direct call `f(..)`'s: a struct by
value makes it that struct (6.7.11; see *Returning a struct by value*), and (6.7.14; the user's
decisions D25 and D26, 2026-10-16) a `: f64` makes it an f64 whatever the arguments
(`var a = fncall0(&f); a + 1.5` and `fncall1(&dbl, 3) * 2.0` are f64 operations, and `var a =
fncall0(&f);` binds an f64), a `: *T` makes it a `*T`: `fncall0(&gp) + 1` steps one `T`, as
`gp() + 1` does, and `var w: *P2 = fncall0(&gp);` does not warn — and (6.7.15; the user's decision
D31, 2026-10-18) its element is the value's own: with `bp: *u8`, `*fncall0(&bp)` and `*callptr(&bp)`
read one byte and `fncall0(&bp)[1]` subscripts, as `*bp()` and `bp()[1]` do (through 6.7.14 the
dereference read the whole word and the subscript was refused). Through 6.7.13 both were an untyped
word (the f64 only when the last argument was an f64, 6.7.6's rule): `a + 1.5` added integers and
`fncall0(&gp) + 1` moved one byte. A `: bool` makes it a boolean value (6.7.15; the user's decision
D30, 2026-10-18): `var b: bool = fncall0(&isb);`, `b = callptr(&isb);`, `return fncall0(&isb);` from
a bool fn and a bool parameter take it, as they take `isb()` — through 6.7.14 each was refused "not a
bool". Through a variable or a closure the callee is unknown and the
result is an untyped word: write `f64_add(fncall1(fp, d), 1.0)` or bind it to a `var r: f64`.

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

    # Slice-typed wrapper helpers (v5.8.18) — additive, take slice POINTERS.
    sys_read_slice(fd, &s);                 # read up to s.len bytes into s.ptr
    slice_copy_bytes(&dst, &src);           # memcpy with min-length cap
    slice_eq_bytes(&a, &b);                 # content equality
    return 0;
}
```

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
be defined in every object). Every hosted target carries it: x86-64 and aarch64 Linux, macOS
(arm64, x86-64), Windows, agnos and cx.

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
index costs nothing. Fns the program never reaches are counted by the `N unreachable fns` note and
dropped by `CYRIUS_DCE=1`. Measure a hot loop under the mode before shipping it on.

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
target carries it: x86-64 and aarch64 Linux, macOS (arm64, x86-64), Windows, agnos and cx.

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
on agnos `AO_WRONLY | AO_CREAT | AO_APPEND` followed by a seek to the end (its kernel does not honour
`AO_APPEND` yet). cx takes no `#naked`, so such a fn is an ordinary counted one there.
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
  name that names nothing, or a stray token before the `;` is an error — in a required member and in
  a default every impl overrides alike (a default an impl inherits is parsed as that impl's method; the body of one
  no impl inherits is read for its syntax, 6.7.17 — see *Generic Functions*).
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
arguments; a struct result of any size, a dyn, a `*T`, an `f64` (typed: `o.rf() + 1.0` is a float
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
`call [rbp+disp32]` on x86 (PE included), `blr` on aarch64. Each trait member a dyn calls is a bodiless fn named `dyn Tr.m`, which an `object;` build
lists as one undefined symbol (GNU ld links it). [ADR-007](../adr/007-traits.md) records the
design.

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
handle). Into a `*Str` or a handle, `q = *pp` (and `var q: *Str = *pp;`) stays the rebind `q = p` is. A `Str` HANDLE is rebound by every assignment, so `h = *p` with `p: *Str` (h a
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
untyped parameter; 6.7.13's D18 (c)), and a store THROUGH a handle (`*u = t`, `*u = gt`, `*u = *p`) still stores its
one word into u's first field.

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
struct's address (a crash) or as one field. Bind the values and build the struct: `var a, b = mk(3);
var p = P { a, b }; take(p);`. A callee declared `: P` returns a `P` and is accepted everywhere a `P` is (its
`return (x, y);` is refused since 6.7.11: a tuple is not the struct). A `*P` (a `*Str` too) takes a word — the call's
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
    default: { result = 0; }
}
```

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

`f64_exp`, `f64_ln`, `f64_log2` and `f64_exp2` (6.6.8) promise the same things on every
target: a finite result within **1 ulp** of the correctly rounded value, and the IEEE-754 /
C special values — `ln`/`log2` of ±0 is -inf, of **any** negative number is NaN, of +inf is
+inf; `exp`/`exp2` overflow to +inf and underflow through the subnormals to +0; NaN in gives
NaN out (its sign and payload are not promised). `log2(2^k)` is exactly `k`. On aarch64 they
call `lib/math.cyr`'s `_f64_*_polyfill` fns (ln / log2 fdlibm and msun ports; exp / exp2 Arm's
table-driven design, glibc's since 2.28 — 6.7.21), so include `lib/math.cyr` there.

Neither path is **correctly rounded**. Measured against MPFR, x87 misrounds about 5 % of normal
`exp` results (0.03 % of `exp2`'s), and the exp / exp2 polyfills about 0.1 % of normal results
and 0.002 % of subnormal ones. A program that needs the correctly rounded value calls
`lib/ganita.cyr`'s `_cr` tier (`ganita_f64_exp_cr`, `ganita_f64_ln_cr`, `ganita_f64_log2_cr`, …;
there is no `exp2` one). (Before 6.7.21 the exp / exp2 polyfills were fdlibm's `e_exp.c`, which
rounded a subnormal result twice — `exp(-708.625718966676)` one subnormal ulp low — and
misrounded about 10 % of normal results, `exp(1.0)` included.)

What is NOT promised is the same **bits** on every target. x86 runs x87 instructions and
aarch64 runs the polyfill; both are within 1 ulp, but they can land on different sides of a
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
is x87 `fpatan` on x86 and `_f64_atan_polyfill` on aarch64: both within 1 ulp, not always the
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
has FMA3 and whose OS saves the AVX state, `fmadd` on aarch64, integer code on any other x86_64 and on cx. A NaN result
is always `0xFFF8000000000000`, whatever NaN went in. It is an ordinary library fn: the name is not reserved, and each
call costs a fn call. There is no f32 form.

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
(SysV), two V registers (aarch64), four cx slots, a 32-byte copy-in through a pointer on Win64. It
takes an f32v8 local; any other vector — an f64v4 too, the same size — is refused by name,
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
and twice on x86 and cx, while `f32v8_fma` rounds once on x86 and twice on
aarch64 and cx (for one scalar, `lib/math.cyr`'s `f64_fma` rounds once on every target); and a
float dot sums in its target's order (lane accumulators on x86 and aarch64, one
running sum on cx), so its last bits can differ.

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

**What a value-form vector costs on x86 (6.7.23).** Three things compile to the instructions they name, inside a fn,
whoever wrote the code: the compiler looks at its shape, not at a library name.

- *An operation on locals.* `f64v_add(&r, &a, &b, 4)`, with `r`, `a` and `b` vector locals of exactly the lanes written
  (2 or 4 for `f64v_*`, 4 or 8 for `f32v_*`; add, sub, mul, and div for `f64v_*`), is one packed operation for each 16
  bytes: no address and no loop. The destination may be an operand too.
- *A lane read.* `load64(&v + 8)`, or a `load8` / `load16` / `load32`, of a vector local at a written offset inside it is
  one load. A lane reader that is inlined (`f64v4_lane1(v)`) makes no copy of `v`.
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
  Win64, where a call that returns a vector is never inlined, and not `f32v8_make` / `f32v8_splat`).

Every other target computes the same values by the ordinary loads, stores and loops. Through 6.7.22 x86 did too, for
four `f64` lanes and for every constructor: a loop over particle pairs on `f64v4` ran 292 instructions a pair, and 159 now.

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

The former `simd_f32v4` / `simd_ints` / `simd_f32v8` ARM `XFAIL`s were all
removed at v6.4.30; the `tests/tcyr/crossos/simd_f32v4_neon.tcyr` /
`simd_ints_neon.tcyr` / `simd_cx.tcyr` cross-OS fixtures run the real emitters on
pi (aarch64) and are verified on real hardware. Every vector type is available on every backend.
The one caveat: aarch64 has no *native 256-bit* path — its `f32v8` emitters
delegate to the 4-lane NEON emitters (since 6.5.49; they were return-0 stubs
before), and `lib/simd.cyr` routes `f32v8` through native `f32v4` NEON, so the
verb works on aarch64; only a native 256-bit path (as opposed to 2×128-bit)
stays x86-AVX2-only. The scalar `f64` /
`f64v2` / `f64v4` ops (backed by SSE2 / NEON / cx scalar loops) are likewise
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
bare-metal build — `--target=<arch>-bare-metal-elf` (which sets `CYRIUS_KERNEL=1`) or a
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
  two files. Every call reaches the last definition (6.6.20), and under `CYRIUS_DCE=1` an earlier one keeps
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
  outside parentheses; known gap: that includes a comma inside a string literal.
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

Recognized plat tokens: `x86` and `aarch64`. Any other token (`x86_64`, `riscv64`,
`linux`, `macos`, `windows`, ...) is not an error: it never matches, so the block is
skipped and an `#else` arm is taken. For an OS, use `#ifdef CYRIUS_TARGET_*`.
`#ifplat` works in the main source and in included files. (Before v6.6.20 it was not
evaluated in an included file, where both arms compiled.)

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
awaits (a coroutine body), a fn returning 9 to 16 bytes stays a call.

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
dce = true                   # dead-code elimination; --dce / CYRIUS_DCE=1 (CYRIUS_DCE=0 turns it off)
bounds = true                # the bounds-checked mode (6.7.8); --bounds / CYRIUS_BOUNDS=1, also for
                             # run / test / fuzz (CYRIUS_BOUNDS=0 turns it off); see The bounds-checked mode
```

They configure every `cyrius build` in the project — a bare one AND `cyrius build <other source>
<out>` (sigil's fuzz loop builds each harness with `-D SIGIL_SMOKE` from its manifest); `-D` on
`run` stays a command-line choice, and the test scope has its own `[test] defines` (6.7.6, *Tests*
below). `CYRIUS_DCE` takes `1` or `0`; unset or
empty is no rung at all, and any other value (`CYRIUS_DCE=true`) is refused by name — cycc
itself reads every value but `1` as off, so it used to be a silent no.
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
(pass `--target` / `--aarch64` / `--win` / `--agnos`), `[build] features` is **dropped** (features
are `[features]` + `--features`), and a key the vocabulary does not know — a typo — is warned
by name instead of being silently inert; a declared synonym (`src`) is not unknown.
`[build] strict = true` (a bool), like `cyrius build --strict`, hands cycc `--strict`: one public
fn defined in **two files** is then an error naming both (*Visibility* below has the rule; by
default it is a warning and the last definition wins). The argument beats the manifest
(`strict = false` with `--strict` is strict); there is no environment channel. (6.7.19, the
user's D6. From 6.6.17 through 6.7.18 the key was **held** and warned when present: cycc's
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
  build.dce = true  (environment: CYRIUS_DCE)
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
| `[build]` | `dce` | read | — | `CYRIUS_DCE` | `--dce` | cyrius build: dead-code elimination (bool) |
| `[build]` | `bounds` | read | — | `CYRIUS_BOUNDS` | `--bounds` | build / run / test / fuzz: the bounds-checked mode (bool); an entry file's #bounds line is the lowest rung |
| `[build]` | `strict` | read | — | — | `--strict` | cyrius build: cycc --strict, one public fn defined in two files is an error (bool) |
| `[build]` | `defines` | read | — | `CYRIUS_DEFINES` | `-D` | cyrius build: one #define per name |
| `[build]` | `target` | held | — | — | — | pass --target / --aarch64 / --win / --agnos on the command line |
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

**What it costs.** The whole string pool is copied into the binary, so **every compile carries
every embed** — each test binary of the project, each program, even one that never calls
`NAME()`, and even under dead-code elimination (DCE removes the function, not its bytes).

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
cyrius run prog.cyx                      # run cx bytecode via cxvm — arguments are REFUSED (cx has no guest argv yet)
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
> owns the host → fork mapping — `main.cyr` / `main_aarch64_native.cyr` /
> `main_aarch64_macho.cyr` / `main_x86_macho.cyr` / `main_win.cyr` — and a missing fork is
> refused by name rather than substituted. Pinned by
> `tests/gates/toolchain/self_host_src_per_target.sh`. See CHANGELOG [6.6.6].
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
> `cyrius capacity` said `no stats output from compiler`; every compiler prints it now. And the
> CLI runs the compiler by its path, so a toolchain home with a space in it
> (`/Users/Jane Doe/.cyrius`) no longer fails with "compile failed — no capacity numbers".
>
> ⚠ **`pulsar` is an x86-64-Linux-HOST verb and now says so** (v6.6.6). It rebuilds the
> *tracked* x86-64 Linux `build/cycc` from `src/main.cyr` and then the x86-hosted cross
> compilers from it, so every stage execs an x86-64 Linux ELF. On ecb / ach / pi it used to
> die on that exec with `error: cycc compile failed` — a message about the compiler for a
> problem that is about the verb; it now refuses by name, before printing any progress, and
> names the fork this host's compiler IS built from. Pinned by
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
> ⚠ **The x86_64 Linux CLI ships DCE-compacted** (6.7.20). `scripts/install.sh` (a source install
> and `--refresh-only`), the release tarball, `cyrius pulsar` and `cyriusly setup` build
> `cbt/cyrius.cyr` with `CYRIUS_DCE=1`, which drops the ~320 stdlib fns the CLI never reaches
> (~53 KB, -8.9 % at 6.7.20). Compaction exists for x86_64 ELF only, so the macOS, Windows and
> aarch64 CLIs build as before; every other tool is unchanged. Pinned by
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
> and agnos (6.6.18), aarch64 Linux and macOS — and records every leaf any of them needs, so it no
> longer depends on the host that ran it (it used to be the host's `#ifdef` arms only, and `--check` drifted between a Mac
> and Linux CI). Only an x86-64 Linux CLI has a compiler per target (`cycc` by environment, plus
> `cycc_aarch64`), so on macOS, Windows and aarch64 `distlib` refuses by name instead of
> publishing a host-shaped sidecar. A verify that does not converge in 6 rounds is a refusal,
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
> output — `print` / `println` ignore a failed write — exited 0 and was graded on what was left.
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
> needs a real assertion for each `.tcyr` on at least one of x86_64 Linux, both Macs, Windows and
> aarch64 Linux. Never write `assert_eq(1, 1, "not on this platform")` — that reads as one real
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
A non-symbol failure on agnos alone is a warning too.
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
prepends no stdlib (`[build] test_standalone`, `--no-deps`) says `include it in the file`; a leaf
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

Named deps are namespaced: `lib/{depname}_{basename}`. Stdlib is unprefixed.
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
CWD-first; when the project's `lib/` has no such file, the Linux-hosted compilers read the
toolchain's own copy from their store slot (`$CYRIUS_HOME/versions/<cycc's version>/lib/`). That
file is in neither `lib/` nor `cyrius.lock` — `deps --locked` and `--verify` pass over it, and a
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
and without it a raw `cycc` prints nothing new. The PE and Mach-O compilers have no store fallback
(the include does not open there). Through 6.7.19 the build said nothing.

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
  and is filled and quarantined when freed. A bump or arena block is never reused; an `fl_alloc`
  block goes back on its class list and is handed out again. agnos and cx `alloc()` are not
  instrumented (the seam still compiles there).
- **When a write is seen.** Every poisoned allocation checks the previous block's redzones; a full
  `poison_sweep()` runs each time the poisoned-allocation count reaches a power of two (from
  1,024 on); `assert_summary()` sweeps before it reports. You can call `poison_sweep()` yourself —
  it returns how many blocks are bad, plus one for each list that does not end (below). A write to
  a freed `fl_alloc` block is reported, `[after-free]`, when the block is handed out again (6.7.22;
  before that it was refilled unchecked) — `[header]` when it changed the word the free left its
  record in, the eight bytes below a plain block's pointer. No sweep visits a class list, so a write to a block that
  is never handed out again is not seen; one past 4096 bytes is unmapped at its free and faults.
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
  live list stops at the list's count, so a list that does not end — a poisoned block
  `alloc_reset()` re-issued without `poison_forget_all()`, or an `inner` allocator reset directly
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
  never re-issues an address after `arena_reset` — do not assert pointer identity across a reset
  in a fuzz harness. Its header is 72 bytes, not 56: `alloc_used()` and, inside an `alloc_push`
  scope, `alloc_scope_used()` give the 16 back (6.7.19), but a scope's own allocator sees the
  72-byte request — an arena scope's `arena_used` reads 16 more per `arena_new` made inside it.
- **NOT covered:** a read that jumps a whole redzone into a live neighbour, a read past a logical
  bound inside one allocation, a copy from one block's redzone into another's (fill onto fill: no
  byte changes, so both `--poison=ab` legs agree — the shape a copy loop running one element past
  two exact blocks makes), stack and static memory, agnos and cx. There are no guard pages.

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
of the blocks it handed out, which came from the global heap and died there, so its next reset
leaves the bytes `alloc()` has since put there alone (6.7.19).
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
warns when a top-level `var X = expr;` references a var declared
LATER in source order; cyrius initializes globals in declaration
order so the forward ref silently evaluates to 0 at runtime).
`#skip-lint` on a line exempts it from all rules — for a line that is long
only because of a string literal, split the literal instead
([string literals joined by `+`](#string-literals-joined-by--6719), 6.7.19),
which keeps every other rule on. Brace tracking
skips strings and comments. Identifier scanning is also string-
literal-aware as of v5.7.36 — `var MSG = "FLAG_LATER not yet
defined"; var FLAG_LATER = 1;` does NOT trigger the forward-ref
rule because `FLAG_LATER` is inside a `"..."` literal.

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

⛔ **And an invocation opened in a `#` comment used to delete your code.** A `#define` body
stops at the newline, but that covers only what an expansion *writes*. What it *reads* ran to the
matching `)` wherever that was, so with `#define M(a) 0` in scope the comment

```
# TODO: fix M(
var r = 42;
var t = 1;
syscall(60, r + t);
```

expanded `M(` against the `)` of the `syscall` and swallowed everything between them — the program
body was gone, and it exited 0 with nothing on stderr. Since v6.6.6 an invocation that *starts*
inside a comment must also *close* on that line; if it does not, it is not an invocation and the
bytes stay comment. A single-line `# see M(1)` is still expanded, and still changes nothing. An
ATTRIBUTE line (`#inline fn f(): i64 { return N(5); }`) is not a comment, to the preprocessor
any more than to the lexer (v6.6.20), so a macro call there expands like anywhere else in code —
including one whose arguments wrap onto the next line, which from v6.6.6 to v6.6.19 failed with
`undefined function` because the preprocessor read the line as a comment.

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
refused, naming it. aarch64 has no `in` / `out`, and cx no inline asm; both refuse `in` by name.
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

`param_load(reg, idx)` loads parameter `idx` from its prologue slot into a 64-bit register named
whole, `rax` to `r15`: `param_load(rax, 0)` is 48 8B 45 F8. Any other operand is refused, naming it:
`param_load(raxx, 0)` names `raxx`, `param_load(r8d, 0)` names `r8d`. (6.7.16: the first letters
decided, so those loaded `rax` and a 64-bit `r8`.)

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
kernel;                          # Emit bare-metal ELF (multiboot1)
# Rest of the file is kernel code
# Entry point: 32-bit boot shim → 64-bit Cyrius code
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

`CYRIUS_DCE=1` removes the unreachable fns from an x86 kernel image (ELF32 multiboot1 and
`CYRIUS_ELF64_KERNEL=1`) as it does from a host executable (6.7.11; 6.6.20 through 6.7.10 only
NOP-filled them); a `--pie` kernel still declines (its data is reached through rip-relative
displacements) and NOP-fills. The image's `.data`, `.rodata` and `.bss` follow the code, so they move
down with it, and every data address in the code moves with them; the move is a multiple of 16, so an
array keeps its 16-byte alignment. A dead fn the compiler keeps because it cannot size one of its
instructions (an `out dx, al` in an `asm` block) keeps its body, and its calls into removed fns
become `ud2`. So does a dead fn whose range holds a live one: a generic instance is emitted inline,
inside the fn that first needs it, and an inline replay can leave the outer instance dead while the
inner one is called (6.7.14; until then it was removed with the outer one, on every target).
`CYRIUS_WX=0` executables, whose data also follows the code, compact the same way. There is no
dead-fn count past which compaction gives up (6.7.14; until then more than 4,096 dead-code runs
declined it, and the dead bytes stayed NOP-filled).

What reaches a fn, on x86, is a `call` / `jmp rel32` that starts an instruction (6.7.14). Until then
any `E8` / `E9` byte whose next four bytes pointed at a fn's start counted — an immediate or a
displacement that happened to hold one kept a dead fn alive, in the `N unreachable fns` note and
under `CYRIUS_DCE=1`, and adding an unrelated global could change which. Code the length decoder
cannot walk exactly keeps the old byte scan, so nothing called is ever counted dead: a fn holding a
raw `asm { 0x.. }` byte (and all top-level code once the top level has one), a fn holding a
switch's jump table, and code holding an instruction the decoder does not know (VEX, `in` / `out`).
The note and the elimination belong to a build that succeeds: a compile that reported an error writes
no image and prints neither (6.7.20; until then the note followed the error, and counted the fns whose
only caller the error had cut, as in `fn m( { return d(); }`). The refusal of a reachable call to an
undefined fn is such an error (6.7.21; the note printed above it).

An `&f` reaches `f` from the fn whose body holds it, as a call does — a closure literal, a dyn's
vtable fill and an `async fn`'s Future (its `f$impl`) the same — and one outside every fn (top-level
code) is a root. The fn is the innermost one: a generic instance emitted inside a dead fn can still be
live. So a closure formed only in a dead fn is counted unreachable too (its `__clNNNNN` name in the
`CYRIUS_DCE_VERBOSE=1` list). This holds on x86 and aarch64, ELF, PE and Mach-O (6.7.21; until then
every `&f` was a root wherever it sat, so an `&f` in a fn nothing calls kept `f` and everything `f`
calls). A call to a fn nothing defines is judged by the same innermost fn: one in a live instance
nested in a dead fn is refused as reachable (6.7.21; the dead outer fn judged it, and the build
succeeded with the call left as a `ud2`).

A `shared;` object's exports — every fn with a body whose name does not start with `_` and that is
not private, the fns its `.dynsym` lists — are roots: a host reaches them by name, not through the
object's calls (6.7.21; until then the note counted every export unreachable, and `CYRIUS_DCE=1`
NOP-filled them: a host's call into one returned garbage).

**A global goes with the last code that names it** (6.7.21). Under `CYRIUS_DCE=1` a global no
surviving code names — every read, write and `&` of it sits in a fn the pass removes, or there is none —
takes no place in the image: no memory, and no file bytes for one with a value (`var t: i64[512] =
{..}`), so `var ring: u8[4096];` written only by a dead fn costs nothing. A dead fn the pass keeps (one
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
`CYRIUS_WX=0` too), PE and Mach-O; `object;` and cx have no dead-code pass. Until 6.7.21 every global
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

## No try / catch — design decision

Cyrius **does not and will not** have unwinding exceptions. There
is no `try` / `catch` / `throw` / `finally`, and none is planned.
`Result<T, E>` + postfix `?` is the only sanctioned propagate-or-
handle mechanism; checked-arithmetic overflow (`+?` / `-?` / `*?`)
is the only "panic"-shaped path and it `syscall(60, 57)`s out
unconditionally — no unwinder, no handlers, no stack walk.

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

### Leaving a case (v6.5.20)

A case body may be left by **any** of `return`, running off the end of the body, or
`break;` — all three are correct, in both dispatch regimes (`switch` compiles to an
if-chain under 4 cases and to a jump table at 4 or more dense cases).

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
aarch64 `blr`), no library needed:

```
fn run() {                           # callptr needs a function frame
    var fp = &add;
    var result = callptr(fp, 20, 22);   # result = 42 — callptr(callee, args...)
}
```

`callptr(callee, arg1, …, argN)` evaluates the callee, then calls it with
the given args (any count); the result lands in the usual return register.
It works on every backend (x86_64, aarch64, Windows PE) and is the basis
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
word is its data pointer — pass `&s`). To pass a struct through one, have the callee take a pointer, and pass the
address the warning names — `&a`, or `&h + offsetof(H, e)` for a field:

```
struct Pt { x: i64; y: i64; }
fn norm(p: *Pt): i64 { return p.x * p.x + p.y * p.y; }
fn run(fp): i64 { var a: Pt = Pt { 3, 4 }; return callptr(fp, &a); }   # run(&norm) is 25; callptr(fp, a) warns
```

A known callee's `p: *Pt` parameter takes `a` as `norm(a)` does: `callptr(&norm, a)` passes `&a` (6.8.0).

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
refused for a capture of it as well (6.7.14).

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
`var a, b = f();`. A range's start bound and a collection are read before the loop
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
set, which is how any call site can tell a closure from a plain function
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

Because the environment is heap-allocated, a translation unit that constructs a
capturing closure must `include "lib/alloc.cyr"` and call `alloc_init()` before
the closure is built. (A non-capturing closure needs neither.)

**Limitations.** A capturing closure takes at most **five** parameters on
Linux/macOS (x86_64 and aarch64) and **three** on Windows — the hidden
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
  never both. A local const is visible to the rest of its block like a `var`; a var and a const
  of one name in one scope are refused, and a closure reads a local const by name.
- **Const contexts** take any integer const expression — literals, consts, enum constants,
  `sizeof`, `const fn` calls, arithmetic: a const's value, an array size (top level and in a fn,
  bare or element-typed), `#assert` (any expression since 6.7.2, `&&` / `||` included), a
  `case` label, an enum value. Anything else — a variable, an ordinary fn's call — is refused
  by name. A `const fn` call there is a call like any other (6.7.11): another file's `private`
  const fn is refused at the call (`'pk' is private to its file`), and a `#deprecated` one warns
  once per call site — before 6.7.11 every const context ran both silently. That holds where the
  evaluator never runs the call too (6.7.14): `1 || pk()`, `0 && pk()` and an if-expression's
  untaken arm are refused (they built), as the run-time `var X = 1 || pk();` always was. ⚠ An enum value and a top-level array size are read in pass 1, in source order: a
  `const fn` they call must be declared above them (a top-level const need not be).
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
  with x86-64 and AArch64 — round to nearest even, subnormals, infinities, signed zeros. A NaN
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
mix — declare it `: f64`. And an untyped `var t = if (c) { 1.5 } else { 2.5 };` stays untyped (as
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
through 6.7.22 the signature read the struct, and a call crashed or was refused). At a call,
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
struct global is). Inside a generic, a struct carrier's `T` field (`b.v` with `b: Box<T>`, `v: T`) is a value of
`T` as a `T`-typed name is: `rdb(b.v)` forwards `T` (the generic is a stub, as `rdb(y)` with `var y: T = b.v;` makes
it) and `var r = idt(b.v);` types `r` by `T` (6.7.17, beside D2; until then each was refused at the definition, called
or not). Only a WHOLE argument binds `T`: `g(p.y)`, a scalar field (an `f64` one too),
`g(p.x + p.y)` and `g(p + 1)` infer `i64` (through a `p: *T`, a typed pointer plus or
minus `n` is still that pointer — below), and through an `x: T` parameter so does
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
base on the double's bits) — binds `T = f64` and calls the `f64` instance,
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
literal stays `f64`, and a scalar `f32` field infers `i64` as an `f64` one does. Through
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
argument infers `i64`, or the width a scalar-returning call declares.

**Through a pointer parameter** (6.7.14). A `p: *T` parameter binds `T` to what its
argument POINTS AT: a `*S` local, parameter (an untyped impl `self` included), closure
capture or global, a field declared `*S` reached through a chain (`w.p`, `wp.p`,
`G.p`, and since 6.7.17 through a method or a call head: `o.gw().p`), a call returning `*S` (a generic one at the instance it reaches: `gsz(gpi(gp))`
with `fn gpi<T>(x: *T): *T`; since 6.7.17 a method `b.mpp()` too), and `&G` / `&l` of a struct — as a struct value already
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
`ps - qs` or a bitwise result (`ps + 1 & 3`).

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
closure's own parameter (`|x| { var y = x; .. }`), a `for x in` loop or a destructure's later name (`var q, x = f();`)
rebinds, where it rebinds it: there `y.b` is refused at the definition. Through 6.7.15 each such
use was refused at the definition, called or not: *no struct type in scope for 'y'* (`y = mk();` with 6.7.15's D33
words).
The rebound name itself is the rebinding's own untyped word too (6.7.17, the user's D1 of 2026-10-22): in
`fn g<T: Show>(x: T)`, the `x` of a closure's `|x| { return x.show(); }`, of `for x in 0..2 { .. x.show() .. }` and of
`var q, x = two(); x.show()` is no `T` value, so each `x.show()` / `x.b` there — a field store, `x = mk();`,
`return &x;`, `x[0] = mk();`, a forward of `x` into a stub, a carrier's `|b| b.v.b` and `b.v.show()` alike — is what
a plain fn makes of it, at the definition (*no struct type in scope for 'x'; a method call needs its struct
declaration* for `x.show()`, *a '.field' access* for `x.b`), as `fn h(x: Pt)` refuses the same body. Through 6.7.16 they were read as `g`'s own `x: T`: a bounded `x.show()` called
the bound's impl on the closure's word (SIGSEGV at `T = Pt`; `g(7)` ran it through `impl Show for i64`), and `x.b` made
the generic a stub, compiled when never called. The rebinding reaches where the parser binds it: a range's end bound
reads the loop variable (`for x in 0..x.b`), its start bound and a collection the enclosing `x` (`for x in x.a..5`), and
a destructure's right-hand side the enclosing `x` (`var q, x = pr(x.b);`). `g`'s own `x` read after the closure, the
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
`|a = 1|`), an if expression with no else, `a[i][j]`, `a[i].x`, `&a[i]`, `(e)[i]`, a float index (`a[1.5]`), `&s.f`,
and a subscript of a local the body declares (or a closure's parameter) that is no typed array, `*T` or slice — each
refused under `--syntax-only` too (6.8.0; through 6.7.24 they compiled there; a parameter's subscript is judged in each
instance, its type being `T`'s) — and so is a name undefined in
every instance, one that does not depend on `T` (`return zz;` is *undefined variable 'zz'*, as in a plain fn nothing
calls; not under `--syntax-only`, where a name is a sibling file's — the agent default D110, 2026-10-22). A global
declared after the first top-level statement, below the generic, is in scope there, as it is in an instance a call
below that declaration mints (a plain fn above it refuses the name); nothing else in it is judged. Through 6.7.16 such a body compiled unread.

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
as for a fn written `(f64, i64)`. A narrower integer (`V = i32`) stays an `i64` slot, as `(i32, i64)` does.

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
  levels (an instance's body counts its own): about 300 links compile (a few fewer with the Windows compiler), and a
  longer chain is refused *nesting too deep (N generic instances, each parsed inside the call that reaches it, used
  over 6 MB of the compiler's stack)*, a chain without a bound alike. Until 6.7.16 it was about 120 links (*over 256
  levels*), and on x86 about 190 (*function exceeds 1023 jump targets*, which also refused one fn calling ~210
  distinct generics: an instance's jump targets now stay its own).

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

**Lowering.** An `async fn f(args)` compiles to a constructor that allocates a
heap Future and returns its pointer; the body is emitted as a hidden `f$impl`.
The Future reuses the same heap construction as a closure env. Requires
`include "lib/alloc.cyr"` (the Future is heap-allocated), `lib/fnptr.cyr` and
`lib/async.cyr` (for `future_force`); `alloc_init()` must run before the first
`async`-fn call. The constructor and `lib/async.cyr` ship in lockstep: a program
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

**Enabling it.** `async`/`await` are opt-in: set `CYRIUS_ASYNC=1` in the
compiler's environment (`CYRIUS_ASYNC=1 cyrius build …` passes it on). There is
no command-line flag. A default build rejects them with a clear error, so
default codegen, which has no async, stays byte-identical.

**Arity.** A plain `async fn` takes 0–8 parameters. One with 9 or more is refused
at its declaration, naming the fn (6.6.10; it used to compile and exit 70 at its
first force). A coroutine (below) takes any number.

**Coroutines.** An `async fn` that `await`s in its own body is a **coroutine**
(v6.5.69) — on x86_64 Linux, x86_64 macOS and Windows (PE) only; the aarch64 and
cx backends refuse it at compile time, naming the backend. It is a stackless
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
pointer. A **value-form vector RETURN** (`async fn f(): f64v2`) is refused for the
same reason and in the same words — a vector travels in XMM/V, or by pointer on
Win64, never in rax — so it too yielded 0 with no diagnostic before v6.6.6. Every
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
not by an aarch64 kernel build (it runs the initializers before the program), and not by an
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
  allowed there) is the last definition too: `enum E { K = 5; } var b = K; var K = 7;`
  gives `b == 7`, and every later `K` is the var.
- In a `private` file, a `public var x` and a later private `var x` are two globals
  (visibility is part of a global's identity), but a read between them still sees
  the later, constant definition — never 0.

After the first top-level statement a `var` is a statement, and redeclaring a name
there starts a **new** variable for the code after it (a fresh buffer of the new
size, for an array); code before it — including fns defined earlier — keeps the
earlier one.

⚠ Before 6.6.6 the redeclaration was given a second storage slot, and the first
declaration's value landed in the slot nothing read: `var a = 5; var b = a; var a = 5;`
set `b` to **0**, silently, and with `var a = 7` it was still 0 under the warning above.

### A top-level block scopes its `var`s (6.6.6)

A `var` declared inside a **top-level block** — the body of an `if` / `elif` / `else` /
`while` / `for` / `switch` written outside every function — belongs to that block and is
gone at its `}`, exactly like a `var` in a function body:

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
`tests/tcyr/crossos/`, or it is never run off-host — the release gate's cross-OS leg selects
that DIRECTORY (the old `vr01_` filename prefix was retired at v6.5.11; a file named that way
anywhere else is not run on the other hosts).

**The recorded exception — the agnos-only wrappers** (6.7.12; the user's decision, 2026-10-15). These
wrappers exist only in the agnos peer (`lib/syscalls_x86_64_agnos.cyr`): `sys_console_mode` (#110),
`sys_fd_kind` (#111) and `sys_sock_send_dl` (#109) (6.7.11), `sys_power_source` (#114) and
`sys_chan_winsz_set` / `sys_chan_winsz` / `sys_chan_winsz_px` (#97), `sys_open_mode` (#7),
`sys_epoll_set` (#20) and `sys_sock_connect_dl` (#47) (6.7.22), and `sys_boot_kernel` (#116) (6.7.23).
No cross-OS host runs agnos, so a `tests/tcyr/crossos/` file could only compile them under
`CYRIUS_TARGET_AGNOS` and skip on all four hosts, a pass that covers nothing. They have no crossos file.
Their companion is `tests/gates/platform/agnos_peer_fake_kernel.sh` axes 10–12, 17, 18, 21–23 and 25, which run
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
the new owner wrote there. On cx, which has no mapping, it stays heap and is read again after a
reset. The values `getenv` returned before the reset are heap copies, and the reset's like the rest.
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
buffers its matches work in: `lib/regex.cyr` keeps nothing for the process (6.7.22).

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
  call happens inside one. To allocate something that must outlive the scope from inside it, push
  `default_alloc()` (the global heap) around that allocation.

`alloc_used()` does not count what a scope served (`alloc_scope_used()` does); it counts the
scope allocator's own chunks. `poison_alloc`'s blocks always come from the global heap (they stay
on the poison live list); to fuzz a scope, push `poison_allocator_over(<your allocator>)`.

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
namespaced file `lib/{depname}_{basename}.cyr` (see *Build Tool & Dependencies* above;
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
  entry when the parameter is by value); one of 8 bytes or less is passed by value
- **Enum constructors**: a BOXED payload variant (an `enum` without `: stack`) calls `alloc()` —
  init the heap first. The stdlib's `Ok` / `Err` / `Some` / `None` are `: stack` since v6.6.0 and
  allocate nothing

## Building

```sh
# Bootstrap from seed
sh bootstrap/bootstrap.sh

# Build a program
cyrius build src/main.cyr build/myapp

# Cross-compile for aarch64
cyrius build --aarch64 src/main.cyr build/myapp_arm

# Run tests
sh scripts/check.sh              # Full audit: self-host + heap + tests + lint
sh tests/gates/memory/heapmap.sh              # Heap map overlap detection

# Boot kernel
qemu-system-x86_64 -kernel build/kernel -serial stdio -display none
```

### Executable size and W^X

A Linux executable is W^X by default (v6.3.12): the code is one `R E` `PT_LOAD` and the data
another, `RW `, at a fresh 2 MB-aligned address; `CYRIUS_WX=0` opts out (one `RWE` segment). The
data segment's file offset is aligned to the target's `p_align`, and the bytes between the end of
the code and it are zeros outside both segments' file sizes. On x86_64 (`p_align` 4 KB) that is
under 4 KB: `syscall(60, 7);` builds to 4,520 B. On aarch64 `p_align` is 64 KB, so an aarch64 W^X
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
wrote a Mach-O named `.exe` at rc 0 — neither Mach-O compiler read `CYRIUS_TARGET_WIN` then):

```
error: --win is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build PE images on x86_64 Linux or Windows)
error: --win is not available from the macOS CLI: cycc emits Mach-O only (build PE images on x86_64 Linux or Windows)
```

ONE target selector per run: `--win`, `--agnos` (the agnos ring-3
userspace target), `--aarch64` (ARM64 cross-compile) and `--target=<v>` (`js`, `cx`, a bare-metal
triple) each select a different emit target, and since 6.7.12 two of them are refused by name
before anything resolves or compiles — `error: --win and --aarch64 select two emit targets; pass
one`, rc 1, no output — on every verb that takes the target block (`build`, `run`, `test`, …). The
one consistent pair, `--aarch64 --target=aarch64-bare-metal-elf`, is accepted and builds exactly
what the `--target` alone does (decision D20). Through 6.7.11 a combination silently kept one:
`--win --aarch64` built the aarch64 ELF, `--win --agnos` a PE matching neither, and
`--aarch64 --target=js` an aarch64 ELF named `.js` (its compiler read stdin, so on a terminal it
waited for ever).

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
Mach-O), rc 0, without a word. `CYRIUS_MACHO_ARM=1` stays `cycc_aarch64`'s own format (the native
aarch64 Linux compiler refuses it first, by name: it has no Mach-O emitter); any `=0` names no
format; `--version` and the TypeScript modes still answer. The aarch64 Linux CLI never sets these
(it refuses `--win` and `--agnos` itself), and `cyrius distlib` drops them from the environment of
its per-target compiles; a knob exported in the shell now stops a direct run, a `cyrius build` on
ARM, or a `cyrius build --aarch64` on x86_64 Linux (that CLI hands `cycc_aarch64` the shell's
environment, knobs included) with the line — unset it.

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
(a44) it answers every output knob another compiler reads. The two that shape a kernel image only
leave the `.cyx` alone (below); the seven that name a format or mode it cannot write are refused,
before the compile, rc 1, no output, one line naming the first set in `cycc`'s order:
`CYRIUS_MACHO_ARM=1` (`cycc`'s line), the x86-only formats (`CYRIUS_TARGET_EFI=1` over
`CYRIUS_TARGET_WIN=1`, then `CYRIUS_MACHO=1`, then `CYRIUS_TARGET_AGNOS=1`: the aarch64 compilers'
line), PIE (`CYRIUS_PIE=1`, or `--pie`: PIE names an ELF output, as beside a PE), then
`CYRIUS_KERNEL=1` (the line a `kernel;` source gets):

```text
error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx.
error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx.
error: the cx bytecode output and CYRIUS_PIE=1 select two emit targets (PIE names an ELF output, and a .cyx is none); set one
error: `kernel;` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)
```

Through 6.7.20 it read none of them and wrote its plain `.cyx`, rc 0, without a word. Any `=0` names
nothing; `CYRIUS_ELF64_KERNEL` and `CYRIUS_KERNEL_BASE` shape a kernel image only, which cx refuses,
so alone they leave the `.cyx` as `cycc` leaves its image; `--version` still answers
(`--syntax-only` does not escape the refusal, as on `cycc`). Every build of `cycc_cx` answers alike
— on Linux, as a PE (`CYRIUS_TARGET_WIN=1 cycc < src/main_cx.cyr`), on a Mac, for agnos: the knobs
are the running compiler's environment, never the `CYRIUS_TARGET_*` that chose how it was built.
`cyrius build --target=cx` hands it the shell's environment, so a knob exported there now stops the
build with the line — unset it — and, since 6.7.21, the flags it hands `cycc`: `--pie` (refused,
above), `--bounds` / `[build] bounds`, `--strict` / `[build] strict`, `--strict-pin`, `--dce` (no-op
on cx). Through 6.7.20 the cx compile passed none of them: each built the plain `.cyx`, rc 0.
Since 6.7.21 every compiler reads every output knob any of them reads (the census row of
`tests/gates/toolchain/fork_flag_parity.sh`), exempt only where its answer needs no read: its own
fixed format, or a kernel-image knob where kernel images are refused or ELF64 always.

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
- `thread_join(handle)` → exit code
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
`DeleteFileW` refuses where Linux unlinks it — stays -13. A file a cyrius descriptor holds open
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
Windows, Linux, macOS and aarch64:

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
  does not disturb it (6.7.19; cx, which has no mapping, keeps `env_block`'s block on its heap and
  reads it again after a reset, and its `getenv` asks cxvm for each name, 6.7.20). Windows keeps no
  copy: each call asks the system for the one name, so a variable the process set since
  (`SetEnvironmentVariableW`) is seen.
- `env_block(lenp)` → 0, storing a length of 0 (6.7.16): Windows has no environment block in
  the stdlib, since `getenv` asks per name. On Linux and macOS it answers the whole environment
  `getenv` reads, NUL-terminated `NAME=value` entries, its length stored at `lenp` — what a
  program building a child's envp reads instead of `/proc/self/environ`, which macOS lacks.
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
their place — faulted `cycc`). The CLI reads its home and `TEMP`, and sets the variables it hands the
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
`argv[0..argc)`, a NULL, `envp[]` and a NULL at exec. A Linux executable's landing — x86_64 and
aarch64, the cross and the native compiler alike, static and `--pie` — stores that stack pointer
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
closed std fd stays closed, as under libc. It needs no stdlib, on x86_64 and aarch64, static, `--pie`
and cyrld-linked; a `shared;` or `object;` image in a foreign host, and a `kernel;` image, carry none of
it (the host process owns its fds). The check is Linux's: a set-id program on macOS gets none from cyrius.

`args_init()` returns the bytes it read on Linux and Windows — each argument's length + 1, the
bytes `/proc/self/cmdline` holds — (0 on macOS and agnos, which read the entry stack in place),
and a **negative errno** when the command line cannot be read: -12 when a buffer cannot be
mapped, on Linux's `/proc` fallback the open's or the read's, -5 / -12 on Windows. Test `< 0`,
never `== 0` — 0 is macOS's success (6.7.12, D7). ARG_MAX follows `ulimit -s` (up to 6 MiB), and
a command line past 2 MiB is read whole on both Linux paths (the `/proc` one cut it at 2,097,152
bytes with no error before 6.7.12). The blob `argc()` / `argv(n)` read survives
`alloc_reset()` (6.7.19): on Linux and Windows it is a private mapping — it was heap, so after a
reset `argc()` counted the zeroed bytes and `argv(n)` read whatever the heap's next owner wrote.
A **cx** guest has no arguments (cxvm passes none; `cyrius run prog.cyx` refuses them):
`args_init()` answers 0, `argc()` is 0 and `argv(n)` is 0 for every n (6.7.19). Before 6.7.19
`lib/args.cyr` had no cx arm, and cycc_cx refused any program calling the three ("undefined
function(s) called (cx backend)"). `argv(n)` is 0 for every n that is negative or not below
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

The Windows and macOS CLIs **refuse** `--agnos` and both bare-metal targets
(`--target=x86_64-bare-metal-elf`, `--target=aarch64-bare-metal-elf`) by name, rc 1, before
anything compiles: their compilers emit PE or Mach-O only. The aarch64 Linux CLI refuses
`--agnos` and `--target=x86_64-bare-metal-elf` the same way (6.7.12): its compiler emits aarch64
only (since 6.7.21's a43 it refuses `CYRIUS_TARGET_AGNOS=1` itself: *Cross-Building for Windows*)
— through 6.7.11 it wrote a plain aarch64 binary (or an aarch64 image under an x86_64 kernel line)
at rc 0 — while `--target=aarch64-bare-metal-elf` stays allowed
there. Build agnos and x86_64 kernel images on an x86_64 Linux host. On the aarch64 Linux CLI
`--target=aarch64-bare-metal-elf` and `--aarch64` run the host's own cycc, which emits aarch64 and
honours `CYRIUS_KERNEL` (6.7.13): `--aarch64` is a no-op there, and the bare-metal target writes the
aarch64 kernel image. Through 6.7.12 both looked for `cycc_aarch64` — the x86_64-hosted cross
compiler, which no aarch64 host can run — and failed with `compiler not found`.

```
error: --agnos is not available from the Windows CLI: cycc.exe emits PE only (build agnos / bare-metal images on Linux)
error: --agnos is not available from the macOS CLI: cycc emits Mach-O only (build agnos / bare-metal images on Linux)
error: --agnos is not available from the aarch64 Linux CLI: its cycc emits aarch64 only (build agnos / x86_64 bare-metal images on x86_64 Linux)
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
timerfd or channel fd, or `EP_TCP | id` for a TCP conn or listener — a kernel id, not the tagged fd
`tcp_socket` gives — and 0 events deletes it. Three things differ from Linux: a record's `data` is the
target, not a value of the caller's; `sys_epoll_ctl`'s op 2 clears every watch; and the kernel never
frees an instance's watch list, so keep one instance per process and make a new one after `sys_fork`.
For one fd, `fd_wait_ready(fd, want_write, ms)` does all of that and takes the tagged fd: it works on
agnos since v6.7.22 on sockets, channel ends, signalfds and timerfds, answers -9 for a pipe, a file or
the console (their reads block), and -38 on a kernel before 1.57.18. `net_connect_nb` and
`ws_recv_frame_timeout` wait through the same call, so both keep their bound there.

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
AO_APPEND = 0x400
AO_DIRECTORY = 0x800
AO_NOFOLLOW = 0x1000  (refuse a final symlink)
AO_EXCL = 0x2000      (with AO_CREAT: refuse a name that exists)
AO_MODE = 0x4000      (bits 32..63 are a create's mode, 0..07777; agnos 1.57.18)
```

A create takes its mode through `sys_open_mode(name, namelen, flags, mode)` (6.7.22), or through
`file_open(path, O_CREAT | …, mode)`, which dropped it on agnos through 6.7.21: a file created at 0600
was 0644. agnos has no umask, so the mode is stored as given. ext2 and ZFS keep it; FAT and exFAT have
none to keep, and a kernel before 1.57.18 ignores it (0644).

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
(`ESYSXLAT`, a hand-written chain — derive its row count from the source, never quote it) and passes everything else through to the `svc` verbatim — by design,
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
   `st_mode` is at +24 on x86_64-Linux, +16 on aarch64-Linux and +4 on Darwin arm64; and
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
   `sys_clock_gettime(clk, ts)` (Linux, macOS, cx) keeps Linux's contract on both Macs: Linux's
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
- Thread-local storage (not modeled in agnos ring-3)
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

The agnos syscall surface is **append-only, currently #0–#104 + #106–#116 (#109–#111 since agnos 1.57.13, #112–#115 since 1.57.18, #116 since 1.57.20; #105 withdrawn)**. The
re-freeze rule (§5) names the agnos **kernel dispatch** — `agnos/kernel/core/syscall.cyr` —
as canonical: any number / signature / struct-layout change there must land in this guide and
`lib/syscalls_x86_64_agnos.cyr` in the same change. `agnos/docs/development/agnos-userland-abi.md`
is a *secondary* reference and where it disagrees with the kernel, the doc is the bug. Follow-up arcs are tracked in
`docs/development/issues/`; the spawn-argv gap's original filing
("2026-06-03-agnos-followup-after-boot.md") has since moved to `issues/archived/`.

## Position-Independent Executables (PIE) (v6.1.6)

A position-independent executable (PIE) uses RIP-relative code and relocatable
base addresses, allowing the kernel to load it at a random address under ASLR
(Address Space Layout Randomization). Cyrius supports PIE on both x86_64 (v6.1.6)
and aarch64 (v6.1.8), producing ET_DYN binaries with `p_vaddr=0` and
base-relative entry points. The full tcyr test corpus runs correctly as
ASLR-loaded PIE binaries on both architectures.

Enable PIE via the `--pie` flag or `CYRIUS_PIE=1` environment variable (`--pie` sets
`CYRIUS_PIE=1` in the compiler's environment; ⚠ before v6.6.5 the CLI refused the flag as
`unknown flag '--pie'` and only the environment variable worked):

```sh
cyrius build --pie src/main.cyr build/myapp       # x86_64 or aarch64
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

On **aarch64**, PIE emits `adrp`+`add` pairs (2 instructions) instead of the
3-instruction `movz`/`movk` absolute chain. The machinery is inherited from the
byte-proven Mach-O PC-relative code (`FIXUP_ADRP_ADD` and `FIXUP_ADRP_LDR`),
but the base computation is generalized: where Mach-O hardcoded `0x100004000`,
ELF PIE uses `_entry_base(S)` (the load-bias-relative instruction VA), making
the page-aligned base cancel in the adrp page-diff. The result is load-bias
correct and ASLR-safe on every load.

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
  `dlopen` (an `object;` build is the one that emits a relocatable `.o` with external symbol refs, for `ld` or
  `ld.lld`)
- **PIE mode** (`--pie`): emits standalone ET_DYN executables that fix up all relocations internally

For `.so` emission, v6.1.9 additionally migrates from SysV `.hash` to `.gnu.hash`
(the loader's O(1) Bloom-filter path), improving symbol resolution speed in
dlopen'd libraries.

### Kernel PIE (v6.1.7)

The `kernel; --pie` form produces an ET_DYN kernel with RIP-relative `.text`
and base-relative `e_entry` (`0xA8`), allowing a KASLR boot loader (AGNOS
gnoboot) to slide the kernel to a random address. The kernel-PIE ELF wrapper
is structurally validated (ET_DYN header, zero absolute `movabs`, RIP-relative
code); non-PIE kernels remain **byte-identical to v6.1.6**. Live boot at a slid
base awaits an AGNOS `--pie` harness (AGNOS is not yet pulling on it).

### Limitations & Non-Support

- PIE is userland-first (x86_64 v6.1.6, aarch64 v6.1.8)
- Kernel-PIE is structurally complete but awaits AGNOS boot harness integration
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
```

### Type Stripping

The emitter walks the parsed AST and removes all TypeScript syntax:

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

Strips: interfaces, type aliases, parameter/return/binding type annotations, `as T`
type casts, `x!` non-null assertions, generic type arguments (`<T, U>`), and optional
`?` markers.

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

Tag lowering: uppercase names become component identifiers (`<MyComp />`
→ `MyComp(...)`); lowercase names become quoted HTML strings (`<div />` →
`"div"`). Attributes become object keys — valid JS identifiers bare, others
quoted (`className` bare, `data-id` quoted). `{expr}` values inlined, spreads
(`{...obj}`) passed through. `{expr}` children inlined; whitespace-only JSX
text dropped. Self-closing handled.

### Standalone Hyperscript Runtime

When JSX is present and using the default `h` pragma, the emitter prepends
a ~12-line standalone `h` function so the output runs in a browser with zero
dependencies. A custom `CYRIUS_JSX_PRAGMA` suppresses the prelude (consumer
brings the runtime):

```javascript
function h(t, p, ...c) {
  if (typeof t === "function") return t(Object.assign({}, p, { children: c }));
  const e = document.createElement(t);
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
is out of range. The output is tested to round-trip through `node --check`
(syntax validation) and a re-parse via `--parse-ts` (semantic consistency).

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
the 24 MiB source cap. Pinned by `tests/gates/toolchain/emit_js_size_caps.sh`. See CHANGELOG
[6.7.20].

### Platform & Build Support

`cycc --lex-ts`, `--parse-ts` and `--emit-js` run the TypeScript front end on **every
compiler** — x86_64 and aarch64 Linux, both macOS compilers, Windows `cycc.exe`, and the
`cycc_aarch64` / `cycc_win` cross compilers — with the same exit codes, diagnostics and JS
bytes as x86_64 Linux (6.7.15). Each reads stdin, or the file named after the flag
(`cycc --emit-js app.tsx`; on Windows a quoted path and a non-ASCII name work, the command
line split as `CommandLineToArgvW` splits it). `ts_test_runner` therefore works on every
POSIX install. The cx compiler (`cycc_cx`) has no TS front end.

The compilers that run on Linux (`cycc`, `cycc_aarch64`, the aarch64 native `cycc`, the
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
- **Kernel**: kernel_hello (VGA), isr_stub (interrupt patterns), boot_serial (the `kernel;`
  program `scripts/qemu-boot-gate.sh` really boots under QEMU)

The AGNOS kernel itself is **not** in this repo — it lives in the separate `agnos` repo and
is built with this toolchain.

## Architecture

```
bootstrap/asm (29KB seed)
  → cybs (~21 KB bootstrap compiler)
    → cycc (modular compiler + IR)
      → cycc_aarch64 (Linux + macOS Mach-O cross-compiler)
      → cycc_win    (Windows PE32+ cross-compiler)
      → cycc_cx     (cyrius-x bytecode; run by programs/cxvm.cyr)
      → the AGNOS kernel (separate `agnos` repo)
```

Current cycc size, IR pipeline state, and cross-compiler stats live in
[`docs/development/state.md`](../development/state.md). Per-release narrative
is in [`docs/development/completed-phases.md`](../development/completed-phases.md).
