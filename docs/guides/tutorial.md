# Getting started with Cyrius

## Install

On Linux and macOS:

```sh
curl -sSf https://raw.githubusercontent.com/MacCracken/cyrius/main/scripts/install.sh | sh
```

Then open a new terminal. For Windows, see the [README](../../README.md#install).

You can also build it from source, on x86_64 Linux (the seed is a program for it):

```sh
git clone https://github.com/MacCracken/cyrius.git
cd cyrius
sh bootstrap/bootstrap.sh                    # the 29 KB seed assembles build/cybs, which rebuilds build/asm
sh scripts/seed-derive-cycc.sh               # seed → cybs → cycc, and the result has to equal build/cycc
cat src/main.cyr | build/cycc > /tmp/cycc    # or compile the compiler with the one in the repository
```

## Hello world

On Linux:

```sh
echo 'syscall(1, 1, "Hello, world!\n", 14); syscall(60, 0);' | cycc > hello
chmod +x hello
./hello
```

There is no runtime and no linker. The compiler, `cycc`, reads source from its standard input and writes a program for
the machine it runs on to its standard output. `syscall(1, …)` is Linux's `write` and `syscall(60, …)` its `exit`; the
compiler turns both into the right call on macOS and Windows.

## Your first program

Create `hello.cyr`:

```
fn main() {
    syscall(1, 1, "Hello from Cyrius!\n", 19);
    return 0;
}
var r = main();
syscall(60, r);
```

Compile and run:

```sh
cyrius build hello.cyr hello && ./hello      # or, in one step: cyrius run hello.cyr
```

`cyrius build` runs `cycc` for you. It fetches a project's dependencies, finds an `include` beside the source file, signs
the program where macOS wants that, and builds for another machine when you ask (from x86_64 Linux: `--aarch64`,
`--riscv64`, `--win`). Use it for everything past a one-liner. It also prints a `note:` that says how much library code
your program did not need and does not carry.

## Variables and expressions

The core type is the 64-bit integer, `i64` ([why](../adr/002-everything-is-i64.md)). Most code is just integers:

```
var x = 42;
var y = x + 8;
var z = x * y / 2;
var remainder = 100 % 7;     # 2
```

For arithmetic there are floats, `f64` and `f32` (`lib/math.cyr`), and vectors of floats and integers such as `f64v2` and
`i32v4` (`lib/simd.cyr`), on every target. Everything else is built from 64-bit words: a `bool` is a word that holds 0
or 1. A few declarations you will meet early:

```
const LIMIT = 7;                  # a compile-time constant: no storage
var ready: bool = false;          # true / false; a write into a bool is checked
var ratio: f64 = 1.5;             # a declared f64: its arithmetic is floating-point
var scaled = f64_to(ratio * 4.0); # 6
```

The [language guide](cyrius-guide.md) has the rest, in its sections *Constants and `const fn`*, *Booleans*, *Tuples*,
*Slices* and *Pointers*.

## Functions

```
fn add(a, b) {
    return a + b;
}

fn factorial(n) {
    if (n <= 1) { return 1; }
    return n * factorial(n - 1);
}

var result = add(20, 22);     # 42
var f5 = factorial(5);        # 120
```

A trailing parameter may have a default, and a call may name its arguments:

```
fn tag(a, b = 2, c = 3) { return a * 100 + b * 10 + c; }

var t1 = tag(1);              # 123 — b and c take their defaults
var t2 = tag(1, c: 9);        # 129 — b from its default, c by name
```

## Control flow

```
# If / elif / else
if (x == 1) { println("one"); }
elif (x == 2) { println("two"); }
else { println("other"); }

# While
var i = 0;
while (i < 10) {
    i = i + 1;
}

# For
for (var i = 0; i < 10; i = i + 1) {
    println("iteration");
}

# Break
while (1 == 1) {
    if (done == 1) { break; }
}

# loop / do … while
var n = 0;
loop { n = n + 1; if (n == 3) { break; } }
do { n = n - 1; } while (n > 0);

# if as an expression: one expression per branch, else required
var sign = if (x > 0) { 1 } elif (x < 0) { 0 - 1 } else { 0 };
```

## Strings

A string literal is a pointer to its bytes, with a 0 after the last one.

```
include "lib/string.cyr"

syscall(1, 1, "hello\n", 6);     # write to stdout
var len = strlen("hello");        # 5
println("message");               # prints + newline
```

For strings that a program makes as it runs, use `Str`:

```
include "lib/str.cyr"
var s = str_from("hello");
var t = str_from(" world");
var combined = str_cat(s, t);     # "hello world"
str_println(combined);
```

## Structs

```
struct Point { x; y; }

var p = Point { 10, 20 };
var sum = p.x + p.y;              # 30
p.x = 42;                         # field assignment
```

Methods live in `impl` blocks, and a `trait` names methods that a type must have.

**Declarations come first.** A `struct`, `enum`, `trait` or `impl`, and an `include` of a file that holds one, has to stand
above the first statement that is outside every function (a `var` does not count as one). The compiler refuses a later
one and names the line.

```
struct Point { x; y; }

impl Point {                      # methods: an untyped `self` is the receiver
    fn norm1(self): i64 { return self.x + self.y; }
}

trait Show { fn show(self): i64; }    # what a type must have
impl Show for Point {
    fn show(self): i64 { return self.x * 10 + self.y; }
}

var p = Point { 4, 2 };
var n = p.norm1();                # 6  — a direct call: Point_norm1(&p)
var s = p.show();                 # 42
```

The guide's *Traits and impl blocks* has default methods and trait bounds, and *Trait objects: `dyn`* has calls where the
type is known only at run time.

## Enums

```
enum Color { RED; GREEN; BLUE; }
var c = BLUE;                      # c = 2

enum Error { OK = 0; NOT_FOUND = 44; PERM = 13; }
```

## Errors

There are no exceptions. A function that can fail returns a `Result` (`lib/result.cyr`): `Ok(v)` or `Err(e)`. It comes back
in two registers, a tag and a value, and allocates nothing.

```
include "lib/result.cyr"

fn divide(a, b) {
    if (b == 0) { return Err(1); }
    return Ok(a / b);
}

var tag, value = divide(42, 2);   # take both: `var r = divide(42, 2);` is refused
if (is_ok(tag)) {
    # value is 21
}
```

A `?` after a call hands an `Err`, or an `Option`'s `None`, on to the caller of the function it stands in, and otherwise
gives the value:

```
include "lib/result.cyr"

fn safe_div(a, b) {
    if (b == 0) { return Err(1); }
    return Ok(a / b);
}

fn chain(a, b, c) {
    var x = safe_div(a, b)?;       # an Err returns here
    var y = safe_div(x, c)?;
    return Ok(y);
}

var t1, ok    = chain(100, 4, 5);  # Ok(5):  is_ok(t1) == 1, ok == 5
var t2, miss1 = chain(100, 0, 5);  # Err(1) from the first ?
var t3, miss2 = chain(100, 4, 0);  # Err(1) from the second ?
```

In the library a function whose name ends in `_r` returns a `Result`. The one without it returns a negative number on
failure (`file_open` gives -2 for a file that is not there).

```
include "lib/io.cyr"            # IoError + file_open_r etc.

fn read_config(path) {
    var fd = file_open_r(path, 0, 0)?;     # Err(IoNotFound) / etc.
    var buf[8192];                         # 8192 bytes
    var n  = file_read_r(fd, &buf, 8192)?;
    file_close_r(fd);
    return Ok(n);
}
```

Each module has an enum of its own errors: `IoError` in `lib/io.cyr`, `HttpError` in `lib/http.cyr`, `JsonError` in
`lib/bayan.cyr`, and more. The guide's *Typed errors in the stdlib* lists them.

## Using libraries

`include` puts the text of a file in its place. A file is taken once, however often it is named.

```
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"

fn main() {
    var v = vec_new();              # the first allocation sets up the heap
    vec_push(v, 42);
    vec_push(v, 99);
    print_num(vec_get(v, 0));       # 42
    return 0;
}
```

When the code outside every function has run to its end, the program calls `fn main()`, if there is one, and exits with
what it returns. So this example needs no call. A program that calls `main()` itself has to end with an exit
(`syscall(60, r)`, as the first program does), or `main` runs a second time.

## Create a project

```sh
cyrius init myproject
cd myproject
cyrius build              # src/main.cyr -> build/myproject, as cyrius.cyml says
./build/myproject
cyrius test               # every test that the manifest names and that tests/ holds
```

The project has a manifest (`cyrius.cyml`), `src/main.cyr`, a copy of the library in `lib/`, a first test, benchmark and
fuzz file under `tests/`, documents, and workflows for GitHub. The modules in the manifest's `[deps] stdlib` list are
included for you, so `src/main.cyr` needs no `include` lines for them. `cyrius build` fetches the dependencies before it
compiles; `cyrius deps` does only that.

## Testing

```
include "lib/assert.cyr"

fn main() {
    assert(1 + 1 == 2, "math works");
    assert_eq(strlen("abc"), 3, "strlen");
    return assert_summary();        # the number of failures
}
var exit_code = main();
if (exit_code > 0) { exit_code = 1; }   # an exit status is 8 bits: 256 failures would read as 0
syscall(60, exit_code);
```

Save it as `tests/math.tcyr` and run it with `cyrius test` (every `.tcyr`
under `tests/`) or `cyrius test tests/math.tcyr`.

## Next steps

- [Language guide](cyrius-guide.md): the reference
- [Questions and answers](faq.md): what error messages mean, limits, and what surprises people
- [Library modules](../stdlib-modules.md), and [how to call them](../stdlib-reference.md)
- [Programs](../../programs/): the toolchain's own tools, and small ones such as `cat`, `wc` and `life`
- [Editor setup](editor-integration.md)
