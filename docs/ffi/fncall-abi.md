# `fncallN` — calling convention reference

How a cyrius call passes its arguments and its result, on every target, and when a function pointer can be called
directly although the function is C's. When it cannot, the call goes through a small C function, a shim:
[struct-packing.md](struct-packing.md).

A function pointer is called with the builtin `callptr(fp, ..)`, with any number of arguments, or with `fncall0` to
`fncall8` of `lib/fnptr.cyr`, whose name says the number. Both compile to the same code at the place of the call. The
bodies in `lib/fnptr.cyr` run only when `&fncallN` is itself called through a pointer. What this page says of `fncallN`
holds for `callptr` too.

## The convention

| Target | Arguments in registers | The others, on the stack | Result | The call goes through |
|---|---|---|---|---|
| x86_64 Linux, macOS, agnos | 1 to 6: `rdi` `rsi` `rdx` `rcx` `r8` `r9` | 8 bytes each, the **last** at `[rsp]` | `rax` | `rax`; a stack slot past 6 arguments |
| Windows, UEFI | 1 to 4: `rcx` `rdx` `r8` `r9` | 8 bytes each in order, argument 5 at `[rsp+32]`, above the 32 bytes of shadow space that every call has | `rax` | `rax`; `r11` past 4 arguments |
| aarch64 Linux, macOS | 1 to 6: `x0` to `x5` | 16 bytes each, the **last** at `[sp]` | `x0` | `x6` |
| riscv64 | 1 to 6: `a0` to `a5` | 16 bytes each, the **last** at `[sp]` | `a0` | `t1` |
| cx bytecode | 1 to 232: `r3` to `r234` | 8 bytes each in order, argument 233 at `[sp]` | `r0` | `r251` |

- **The order on the stack is cyrius's own**, but for Windows: argument 7 of N is at `[rsp + 8*(N-7)]` on x86_64 and at
  `[sp + 16*(N-7)]` on aarch64 and riscv64. C has argument 7 at `[rsp]` on x86_64. With seven arguments the two agree,
  with eight they do not. cybs, the bootstrap compiler, passes them as cycc does.
- **A stack argument takes 16 bytes on aarch64 and riscv64**, because the stack pointer has to stay a multiple of 16
  there.
- **An indirect call with fewer than six arguments (four on Windows) passes one word more**, behind them: the callee's
  own address, or the environment of a closure that captured. A callee that does not know of it ignores it, a C function
  too. So a call through a variable that is short of an argument gives the callee that word.
- `lib/fnptr.cyr` has the same convention written in `asm` for x86_64 and aarch64 (through `rax` and `x9`). For cx and
  riscv64 each body is `return callptr(fp, ..);`.

The emitters are `ECALLPOPS` (the caller), `ESTOREPARM` (the callee) and `ECALLIND` in `src/backend/*/emit.cyr`, and on
Windows `ECALLPTR_PE`.

### What a register holds around a call

For code in an `asm { }` block or a `#naked` function
([guide](../guides/cyrius-guide.md#naked--a-body-with-no-frame)), and for C code that calls a cyrius function.

- **At the entry of a function only the argument registers mean something.** On x86_64 `rax` does not hold the last
  argument (since 6.8.7: the last arguments are made in the registers they are passed in). Name the parameter. A direct
  call of a `#naked` function is the exception and still has it there; a call through a pointer has not.
- **After an operator, a load or a store no scratch register holds what you would expect** (6.8.7): `rcx` is not an
  operator's right side and not the address of a global, and `rax` does not hold a float that was just stored. Since
  6.8.8 `rcx` is not the address that a store wrote to either, `rax` holds no constant that was stored, and `rdx` not the
  high half of a product: call `mulh64(x, y)`.
- **A function keeps the registers that the platform's C convention tells it to keep**: on x86_64 `rbx`, `rbp` and `r12`
  to `r15`, on Windows also `rdi`, `rsi` and `xmm6` to `xmm15`, on aarch64 and riscv64 the frame pointer; it does not
  write the others. C code can therefore call a cyrius function by its address.
- **It counts on the same from what it calls.** In an [optimized build](../guides/cyrius-guide.md#an-optimized-build)
  (6.8.8; x86_64 Linux, Intel macOS, agnos) values stay in `rbx` and `r12` to `r15` over calls far more often. A C
  function or an `asm` block that changes one of them and does not give it back was always wrong, and shows there.
- **It may have no frame.** In an optimized build a function that keeps nothing in memory does not begin with
  `push rbp; mov rbp, rsp`, so C code that walks the stack by `rbp` misses the function that called it. On agnos every
  function has a frame.
- **Some registers have an owner for the whole program**: `r15` on Intel macOS and agnos, `r13` to `r15` in a UEFI
  application, `x28` on an Apple-silicon Mac, `tp` on riscv64. An `asm` block leaves them alone.

### The stack pointer is a multiple of 16 at every call

This holds on every target, wherever the call stands: a frame is rounded up to 16 bytes, and x86_64, which keeps the
pending values of an expression on the stack, adds 8 bytes to a call that has an odd number of them. A C function needs
it, for its compiler stores vectors with instructions that fault on another address.

The entry of the program makes it so, for a function that is entered 8 bytes off runs its whole body so:

| Target | The stack pointer at the entry | What the program does first |
|---|---|---|
| x86_64 Linux, aarch64, riscv64 | a multiple of 16 | nothing |
| agnos | a multiple of 16: its loader does it | nothing |
| Windows, UEFI | 8 off: the return address is on the stack | `sub rsp, 8` |
| Intel macOS | either: it depends on the lengths of the arguments and the environment | `and rsp, -16` |

⚠ On Intel macOS a program that is run under one name shows one of the two cases. To test an entry there, run it under
names and environments of several lengths, as `tests/gates/codegen/call_site_stack_alignment.sh` says in its head.

A UEFI application that returns to the firmware with a `ret` in an `asm` block has to take back the 8 bytes as well: the
[guide](../guides/cyrius-guide.md#the-windows-abi-and-uefi) has the rule, and `programs/efi_probe.cyr` is the example.

## When a C function can be called directly

When all of these hold:

1. **No more arguments than the two conventions agree on**: 7 on x86_64 Linux and macOS, 6 on aarch64 and riscv64, any
   number on Windows and UEFI. C takes arguments 7 and 8 from `x6` and `x7`, or `a6` and `a7`.
2. **Every argument is an integer or a pointer.** No struct by value.
3. **No `float` and no `double`**, as an argument or as the result. C has them in `xmm0`, `v0` or `fa0` on; an indirect
   call through a variable fills and reads the integer registers alone.
4. **It is not variadic.** On x86_64 C wants the number of vector registers in `al`, and nothing sets it. On an
   Apple-silicon Mac C reads the variable arguments from the stack.
5. **On x86_64 Linux, `%fs` is what glibc expects**: [below](#c-code-of-glibc-needs-glibcs-fs).

```cyrius
fn add3(a, b, c) { return a + b + c; }
var r = fncall3(&add3, 1, 2, 3);           # a cyrius function: 6
```

```cyrius
# C: int64_t some_c_api(int64_t, int64_t);
var r = fncall2(c_fp, 42, 99);             # right on every target
```

The same limits hold in the other direction, when C calls a cyrius function whose address it was given.

⚠ **A C result narrower than 64 bits leaves the rest of the register undefined.** An `int` of -5 is 4294967291 on x86_64
and aarch64, so `fncall1(fp, x) < 0` is false. Take it into a variable of its width, `var r: i32 = fncall1(fp, x);`, or
mask an unsigned one.

C and cyrius meet in one program on x86_64 Linux (`object;`, `shared;`, `lib/dynlib.cyr`), on Windows (`#pe_import`, a
COM object) and under UEFI (the firmware's tables). `object;` and `shared;` are refused on macOS, aarch64 and riscv64.

## What a cyrius callee gets

**Written `&f`** (`fncall1(&f, x)`, `callptr(&f, x)`), the callee is known. Every argument is passed, converted and
checked as in `f(x)`, and the result has f's type: a struct, a tuple, a vector and a float are what they are in a direct
call. Only default values and `name:` arguments belong to direct calls. A call without an argument that has a default is
refused (`a call through a fn pointer passes every argument: 'f' takes 2 (defaults fill only direct calls)`), and so is
`b: 3`.

**Held in a variable** (`var fp = &f; fncall1(fp, x)`), the callee is unknown. Every argument is one word in an integer
place and is not checked against f. Neither is their number: `fncallN` holds it to its N alone. What the word has to be
depends on f's parameter:

| f's parameter | Pass |
|---|---|
| an integer, a pointer, a `bool` | the value |
| `f64`, `f32` | the value: its bits travel in the integer register. A literal such as `1.5` is an `f64`, which an `f32` parameter reads wrongly |
| a struct of 8 bytes or less | the struct: its bytes are the word. The compiler warns, for it cannot know the parameter |
| a larger struct, a tuple | its address, `&p`. f copies it when it starts, so f's writes stay its own; but an argument behind it that changes the struct does so before the copy |
| a `Str` | the handle, as `str_from(..)` gives it; of an inline one, `Str { p, n }`, the address |
| a vector (`f64v2`, `f32v4`, ..) | cannot be passed, and is refused. Give f a `*f64v2` parameter and pass `&v` |

What comes back is one word, `rax` / `x0` / `a0` / `r0`:

| f returns | Through a variable |
|---|---|
| an integer, a pointer, an `f64` | `var r = fncall1(fp, x);`, `var d: f64 = fncall1(fp, x);` |
| several values, `return (a, b);` | `var a, b = fncall1(fp, x);` |
| a struct of 8 bytes or less | its bytes: `var w = fncall1(fp, x);`, and the fields are at `&w` |
| a struct of 9 to 16 bytes | its two words: `var a, b = fncall1(fp, x);` |
| a larger struct | not possible: no room is passed for it, and the call crashes. Give f a pointer to write to, `fn mk(a, out: *P)` |
| a `*P` | `var h: P = fncall1(fp, x);`, a handle on what it points to |
| a vector | refused by name. Give f a pointer to write to |

⚠ A variable that is declared with the struct's type takes the word for an address, as in the row for `*P`. With an f
that returns the struct itself, of any size, the first read of a field crashes.

The registers behind this, for `asm`:

| | x86_64 | Windows | aarch64 | riscv64 | cx |
|---|---|---|---|---|---|
| two and three values | `rax` `rdx` `r8` | the same | `x0` `x2` `x3` | `a0` `a2` `a3` | `r0` `r4` `r5` |
| a struct of 9 to 16 bytes | `rax` `rdx` | the same | `x0` `x1` | `a0` `a1` | `r0` `r4` |
| the hidden pointer to a larger struct | the first argument | the first argument | `x8` | the first argument | the first argument |
| an `f64` result | `xmm0`, and its bits in `rax` | the same | `x0` | `a0` | `r0` |
| vector arguments, counted apart | `xmm0` on | none: a vector goes by address | `v0` on | `fa0` to `fa7`, then `ft0` to `ft7`, 8 bytes in each | `r235` on |

This is not C's convention for structs. C passes one of 9 to 16 bytes in two registers and a larger one in stack memory
on x86_64 Linux, and has other rules on each of the other targets.

More on struct results: [guide](../guides/cyrius-guide.md#returning-a-struct-by-value-v666).

## When a C shim is needed

| The C function | Why |
|---|---|
| takes or returns a struct by value | C splits a struct over registers or puts it on the stack, by rules that `fncallN` does not follow |
| takes or returns a `float` or `double` | they travel in float registers |
| is variadic (`printf`, `wgpuLog*`) | see 4 above |
| has more than 7 arguments on x86_64 Linux or macOS, more than 6 on aarch64 or riscv64 | the order on the stack, and C's two more registers |

The shim takes the address of a flat struct that holds the arguments, and calls the real function from C:
[struct-packing.md](struct-packing.md). It is also worth writing where a call would take a chain of nested pointers, for
C then owns the layout.

**To tell from a C signature:** `const XDescriptor*` is a pointer and is safe. `XDescriptor` without the `*`, `float`,
`double`, a struct of doubles such as `WGPUColor`, and a `...` at the end need a shim. Of the functions that mabda takes
from wgpu-native, most have scalars and pointers alone and are called directly; those with a descriptor or a callback
struct by value have a shim.

## Why six registers on aarch64 and riscv64

C has eight. Six keeps the caller and the callee the same on x86_64, aarch64 and riscv64, so a function with seven
arguments behaves alike on all three. The price is a shim for a C function with seven or eight. Taking C's eight would
break every compiled caller and callee.

## C code of glibc needs glibc's `%fs`

For x86_64 Linux. A C function that was compiled with `-fstack-protector` and has a buffer among its locals begins by
reading `%fs:0x28`, the stack canary. When `%fs` is not a glibc thread block it faults there, whatever the number of its
arguments. ⚠ Such a crash is easily taken for an error in how the arguments are passed: the calls of wgpu-native with
six arguments were long packed into structs for it.

Two ways to have the right `%fs`:

1. **A C launcher (the better one).** C's `main` starts with all of libc in place, prepares the function pointers and
   calls into cyrius. mabda's `deps/wgpu_main.c` is one.
2. **Without C:** `dynlib_bootstrap_cpu_features()`, `dynlib_bootstrap_tls()` and `dynlib_bootstrap_stack_end(0)` of
   `lib/dynlib.cyr`, before the first call into the library. `tests/tcyr/platform/dynlib_init.tcyr` does it.

**In a process that glibc started, cyrius's thread-local slots must not take `%fs`.** `thread_local_init()` installs a
block of its own there, over glibc's thread block and its canary, and every C function with a canary then fails. sigil
and patra use such slots. Call **`thread_local_use_foreign_tls()`** (`lib/thread_local.cyr`) once at the start, on the
thread that uses them. `%fs` is then left alone, and the slots are in an array that belongs to that thread: another
thread that asks for a slot ends the program with a message and exit code 70 (6.7.18). It is not found out by itself,
because a cyrius worker thread has an `%fs` that is not 0 either.

## Tests

- `tests/tcyr/stdlib/fncall_ceiling.tcyr`: `fncall0` to `fncall8`.
- `tests/tcyr/crossos/fncall_stack_args.tcyr`, `callptr_many_args.tcyr`: the order on the stack, on every host.
- `tests/tcyr/crossos/fncall_struct_result.tcyr`, `indirect_struct_args.tcyr`, `simd_indirect_receive.tcyr`: structs and
  vectors through `&f`.
- `tests/gates/codegen/call_site_stack_alignment.sh` and `tests/tcyr/crossos/call_site_stack_alignment.tcyr`: the stack
  pointer at a call in every place of an expression. `tests/tcyr/codegen/sysv_odd_stack_args.tcyr` holds the values
  of 7 to 11 arguments, not the alignment.
- `tests/gates/platform/ffi_stack_protected_extern_c.sh`: C functions with a canary, called with 4 to 7 arguments, and
  `thread_local_use_foreign_tls()`.
- `tests/gates/toolchain/cybs_call_arity_named.sh`: the same order in cybs.

The case that made the shim a rule is mabda's `docs/archive/issues/2026-04-19-fncall6-wgpu-crash-resolution.md`. Its
cause was `%fs`, not the number of arguments.
