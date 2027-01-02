# Questions and answers

[About the language](#about-the-language) · [When something goes wrong](#when-something-goes-wrong) ·
[Limits](#limits) · [What surprises people](#what-surprises-people)

## About the language

### What is Cyrius?
A systems language that compiles itself and starts from a 29 KB program. No Rust, no LLVM and no Python take part. It
was made to write the kernel of the [AGNOS](https://github.com/MacCracken/agnos) operating system.

### What can I build with it?
Command-line tools, system utilities, network services (TLS comes with the library, without OpenSSL), kernels, UEFI
applications and programs for AGNOS. The compiler runs on, and rebuilds itself on, Linux (x86_64, aarch64, riscv64),
macOS (Apple silicon and Intel) and Windows (x86_64). It also writes a portable bytecode, `.cyx`, that `cxvm` runs, and
JavaScript from TypeScript. [Platform status](../platform-status.md) says what works where. `programs/` holds the
toolchain's own tools and small ones such as `cat`, `wc`, `grep`, `life`, `brainfuck` and `sieve`.

### Why is everything an i64?
It keeps the compiler small and stays close to the machine ([ADR-002](../adr/002-everything-is-i64.md)). A string is a
pointer, and a pointer is an integer. A struct is a stretch of memory that is read by offset. A `bool` is a word that
holds 0 or 1, a slice is a pointer and a length, and a `u128` or a tuple is two or more words. The exception is
arithmetic: there are floats (`f64`, `f32`) and vectors (`f64v2`, `f64v4`, `f32v4`, `f32v8`, `i8v16`, `i16v8`, `i32v4`,
`i64v2` and the unsigned ones), on every target. See `lib/math.cyr` and `lib/simd.cyr`.

### What do type annotations do?
`var x: i64 = 42` only says what an untyped `var` is already. Every other annotation changes what the code does, and the
compiler checks it:

- `f64` and `f32` make arithmetic floating-point. A write into an `f32` rounds to one.
- A write into a `bool` has to be a boolean value.
- A `*T` steps, and is indexed, by the size of `T`.
- A struct type gives access to the fields and copies by value. An argument has to be of its parameter's struct type.
- Generics (`fn foo<T>()`, `struct Box<T>`) are compiled once for each type they are used with. A bound (`<T: Show>`) is
  checked where the function is written and at every use, and `dyn Trait` is checked too.

Two mixes give a warning and not an error: a pointer that is given a number (`var p: *i64 = 7`), and integer arithmetic
with a float in it. The guide has a section on each of these.

### Is it fast?
The compiler compiles itself in about a quarter of a second on a desktop with an x86_64 processor, and the result is
identical, byte for byte, to the compiler that built it. [Benchmarks](../benchmarks.md) says where the measurements are.
⚠ Do not read much into one number: it moves from run to run, and with whatever else the machine does.

For a program of your own on an x86_64 processor, `cyrius build --release` (6.8.8) makes an
[optimized build](cyrius-guide.md#an-optimized-build). It optimizes functions, so put a hot loop into one: statements at
top level stay as they are.

The small programs in `programs/` are about 10 KB, with no libc. [Size comparisons](../size-comparisons.md) sets the
smallest program beside those of other languages.

## When something goes wrong

### Reading an error
An error in your source looks like this:

```
error:<source>:3:17: unexpected ';'
        var total = ;
                    ^
```

The file, the line and the column come first. `<source>` is the file that you build; an included file is named by its
path. Below is the line, with a caret under the column. A warning begins with `warning:`, and most have the line but not
the text of it. The compiler goes on after an error and reports the next ones, and it writes no program when there was
one. What it finds when the whole program has been read has no place in it: `warning: undefined function 'foo'`.

Frequent causes:

- **`unexpected ';'`**: an expression is missing, as in `var x = ;`.
- **`expected identifier, got reserved keyword 'default'`**: the name is taken. The message names it. See
  [Limits](#limits), 6.
- **`return outside a fn body`**: a `return` in the code outside every function. End the program with `syscall(60, v);`,
  or by reaching the end, or put the code into `fn main`.
- **``a `struct` declaration must come before the first top-level statement``**: declarations stand above the statements
  that are outside every function (a `var` does not count as one). The same holds for an `include` of a file that has a
  struct.
- **`'foo' is not a generic fn: it takes no type arguments`**: `foo<i64>(3)` with a `foo` that is written without `<T>`.

When you see `error: parser recovery aborted (desync — too many errors)`, the compiler has lost its place. Mend the first
error and compile again.

### "undefined function", and no program is written
Something that the program can reach calls a function that is nowhere. Often an `include` is missing, and when the library
has the function a `hint:` names the module.

### "duplicate variable"
Two declarations of one name in one block. It is a `var` after a `var`, or a name of `var a, b = f();` that the block or
the function's parameters already have, or that stands in its own list twice. The usual one is
`var t, a = f(); var t, b = g();`. Name the second tag `t2`, assign with `t, a = g();`, or put the second into a block of
its own.

Every body in braces is its own block: `if`, `while`, `for`, a `match` arm, the body of a `case` in braces, a plain
`{ }` and a function. The braces of a `switch` and of `@unsafe { }` are not, so two `case` bodies without braces that
declare one name are this error. A `var` in a block is not visible after it, and hides an outer one of the same name only
inside it.

Outside every function a second `var` with the same name is not this error: see the guide's *Global Initializers*.

### "parameter 'y' is declared twice in 'f'"
Two parameters of one function, method, closure or trait member have the same name. `_` counts as a name, so write `_a`
and `_b` for two that you do not use.

### "a `: stack` enum returns two values — bind both"
`Result`, `Option`, `Either` and every `enum Name: stack` come back as a tag and a value. `var r = f();` would lose the
value, so it is refused. Write `var tag, val = f();`, test the tag (`is_ok(tag)`) and use `val`.
`f()?` goes on with the value, and returns an `Err`, or an `Option`'s `None` (6.8.8), to the caller.

### "`?` cannot tell whether a call through a variable gives .."
An `Option` or a `Result`, says one message, a pair or the address of a box, says the other (6.8.9). What `callptr(p, x)` gives
is not known while the program is compiled. Call the function by its name or as `callptr(&f, x)?`, or bind both values,
`var t, v = callptr(p, x);`. For a box, name it first: `var r = callptr(p, x); var v = r?;`.

### "`?` would hand a `None` out of 'g', which gives another enum"
An `Option`'s `None` and a `Result`'s `Ok` have the same tag, so the caller would read the one as the other (6.8.8). Bind
both, and return a case of the enum that the function gives:
`var t, v = half(n); if (is_none(t)) { return Err(7); } return Ok(v);`.

### "a string literal is the address of its bytes, no 'Str'"
Text in quotes is the address of its bytes, and a `Str` is a header with an address and a length. As an argument for a
`: Str` parameter a literal is wrapped for you. Anywhere else write `str_from("..")` (6.8.8), or declare the variable
`: cstring` when you want the bytes. *'p' is a cstring, the address of its bytes, no 'Str'* says the same of a value that is
declared `: cstring`, as an argument too (6.8.9): write `str_from(p)`.

### "'s' is the address of its Str's header here"
A `Str` is no number, so `x - s` and `s * 2` are refused (6.8.9). You meant its length, `s.len`, or its bytes, `s.data`.

### "an operator passes no struct over 8 bytes to a parameter without a type"
`p + q` calls `P2_add(p, q)`, and that function has to say what it takes (6.8.9): write `fn P2_add(a: *P2, b: *P2)`, and read
`a.y` in it. With `a: *P2` an older `load64(a + 8)` reads another place.

### "cannot pass an f64 to cstring parameter 's' of 'println'"
A float is no text. `fmt_float(x, 2)` prints one.

### "CYRIUS_IR=3: these passes are gone"
The variable is set where the build runs: in a shell profile, a script or a CI job. Take it out (6.8.8). An optimized
build is asked for with `cyrius build --release`: [the guide](cyrius-guide.md#an-optimized-build).

### "CYRIUS_RELEASE must be 0 or 1 (or unset)", "#release must sit in the entry file's leading block"
Both names ask for an [optimized build](cyrius-guide.md#an-optimized-build) since 6.8.8. Give a variable of your own
another name, and write a comment that is the one word as `# release`.

### The compiler's tables
A program can have so much of each thing, its libraries included:

| What | At most |
|---|---|
| source, without the lines that hold only a comment | 64 MiB (6.8.9; 24 before) |
| functions | 131,072 |
| globals, enum members and arrays outside functions | 1,048,576 |
| structs, enums | 2,047 and 4,095 |
| text in string literals | 8 MiB |
| machine code | 64 MiB |

`cyrius capacity src/main.cyr` shows how full each table is, and a compile warns at 85 %: *warning: structs at 86% (1770/2047):
a program that has more than that is refused*. [The guide](cyrius-guide.md#build-tool--dependencies) has the whole list. For
bytecode (`--target=cx`) the code may take 4 MiB. A program that is too large has to be split into parts that are compiled
apart.

### The program exits with the wrong number
On Linux and macOS an exit code keeps 8 bits: 300 is seen as 44. Print a larger number, with `println_int(n)`.

### "Exec format error", or SIGILL
The program was built for another machine. `cyrius build --aarch64` and `--riscv64` build for those two, and
`cyrius run --riscv64 prog.cyr` builds and starts the program under `qemu-riscv64`.

### "vec: index out of bounds"
`vec_get` and `vec_set` stop the program at an index past the end. Test it against `vec_len(v)` first.

### `alloc()` returns 0
The size was zero, negative or over `ALLOC_MAX` (2 GiB), or the system refused the memory. A missing `alloc_init()` is
not the cause: the first `alloc()` sets the heap up.

### A string prints garbage
A string that you build yourself needs a 0 after its last byte: `store8(buf + len, 0)`.

## Limits

1. **The step of a `for` is one assignment**, with `=` or an operator (`i = i + 1`, `i += 2`, `p.n += 1`). It is not a
   call, not `i++` and not a list.
2. **An exit code keeps 8 bits** on Linux and macOS.
3. **The tables of the compiler** have [ceilings](#the-compilers-tables).
4. **`0 - 1.5` is not -1.5.** An operator goes by its left operand, so this is integer arithmetic on the bits of 1.5, and
   gives -3.0 with a warning. Write `-1.5`, or `-x` with `x` declared `f64`. ⚠ On an untyped variable or struct field
   that holds a float, `-x` is integer negation too. There write `f64_neg(x)`. The compiler warns about the variable, but
   not about the field.
5. **A closure that reads a local of its function** takes at most five parameters, three on Windows, and needs
   `include "lib/alloc.cyr"`.
6. **Many words are reserved**: the keywords (`default`, `match`, `in`, `trait`, `impl`, `dyn`, `do`, `true`, `false`,
   `const`, `secret`, `pub`, `shared`, …) and every builtin function (`syscall`, `load64`, `sizeof`, `fncall0` to
   `fncall8`, `f64_add` and the other `f64_*`, …). The message names the one you hit. `loop`, `kernel` and `offsetof` can
   still be used as names. See the note on reserved words under *Functions* in the guide.
7. **`f64_exp`, `f64_ln`, `f64_log2`, `f64_exp2` and `f64_atan` can differ in the last bit between targets.** x86_64 has
   the processor compute them, aarch64 and riscv64 a routine of the library. Each is within 1 ulp everywhere. For the
   same bits everywhere call the routine itself: `_f64_exp_polyfill`, `_f64_ln_polyfill`, `_f64_log2_polyfill`,
   `_f64_exp2_polyfill` or `_f64_atan_polyfill` (`lib/math.cyr`). They are there to be called, in spite of the `_`.
   Neither way always gives the nearest value: for `exp` the processor misses it in about 5 % of all cases, the routine
   in 0.1 %. `ganita_f64_exp_cr` and the other `_cr` functions of `lib/ganita.cyr` always do. `f64_sin` and `f64_cos` use
   the library's routine on every target.

## What surprises people

1. **The bound of a loop is read again at every step.** In `for (var i = 0; i < LIMIT; i = i + 1)` a body that changes
   `LIMIT` changes how often the loop runs. Take a copy first: `var limit = LIMIT;`.
2. **`var buf[8192]` is 8,192 bytes in a function, and 8,192 words outside every function.** Write a type to say which:
   `var buf: u8[8192]`, `var tab: i64[64]`.
3. **An operator on structs is a function call.** `a + b` calls `T_add(a, b)`. An operand of 8 bytes or less arrives by
   value and a larger one by address. Give the operator function types, `fn Point_add(a: *Point, b: *Point)` or
   `a: Point`, so that `a.x` works. Without a type a struct over 8 bytes is refused there (6.8.9).
4. **An ordinary enum whose variants carry a value allocates.** It needs `lib/alloc.cyr`. `Ok(42)` does not: `Result`,
   `Option`, `Either` and every `enum Name: stack` come back in two registers, and an `enum Name: union` is stored in
   place.
5. **`>>` fills with zeros.** The shift that keeps the sign is `>>>`.
6. **`println` prints a number for a value that the compiler knows is an integer**: a name, a field or a call that is
   declared one, a loop's variable, a `const`, `x + 1`, and a number written out. A function that is declared `: i64` can still return a pointer to
   text, and `println(getenv("HOME"))` prints its address. Say what it is: `var home: cstring = getenv("HOME");`, then
   `println(home)`. An element of an `i64[N]` is taken for a text, for that is how a list of strings is kept: write
   `println_int(a[i])` for a number. `println(1.5)` is refused: write `fmt_float(1.5, 2)`.
