# Crash Localization with CYRIUS_SYMS

The compiler can write a file with the address of every function of a program. With
systemd-coredump and a subtraction, it turns a SIGSEGV into `function + offset`, with no
debugger installed. Every backend writes it but cx (x86_64 ELF since v4.3.1; aarch64 ELF,
Mach-O and PE since v6.3.23; riscv64 ELF since 6.8.1). No backend writes line information
([roadmap_6.md](roadmap_6.md) § *Line-level debug information*).

## Usage

```sh
# The compiler reads the variable, so it goes on the compiler's side of a pipe.
# `cyrius build` passes it through.
CYRIUS_SYMS=/tmp/myproj-syms.txt cyrius build

# One function a line, `address name`:
#   00000000004000b5 boom
#   00000000004000e6 main
```

Without the variable nothing is written, and the program is the same bytes either way.

**The addresses** are those of the image. A Linux ELF loads at `0x400000`, a PE at its ImageBase
and an x86_64 Mach-O at `0x100000000`, so they are the absolute addresses of a stack trace. With
`--pie` the image base is 0: match the `+ 0x…` offset of a frame instead. macOS loads an arm64
program at another place at each run: subtract its load address and add `0x100000000`.

**The lines are in no fixed order.** An instance of a generic function (`g$P`) is listed after the
others and stands inside the function that first used it. Sort the file before you search it, as the
script below does.

**What is not in it:**

- *A removed function.* `cyrius build` leaves out what nothing uses (the default since 6.8.6,
  on every native target; `cycc` alone does it with `CYRIUS_DCE=1`), and the file is written after
  that: every function that is left is at its final address. A dead function that the compiler keeps
  stays listed: on x86_64 one with an instruction that it cannot measure, and on every target one
  that holds a live generic instance.
- *Top-level code.* It stands behind the last function, so an address in it reads as that function
  plus an offset past its end.

A build with `--no-dce` has other addresses. Take the file and the program from one build.

## Mapping a crash to a function

```sh
# 1. Run the failing binary; systemd-coredump keeps the core
./build/myproj

# 2. The stack trace (no gdb needed)
coredumpctl info | grep "Stack trace" -A 10
#   #0  0x00000000004000da n/a (/tmp/myproj + 0xda)
#   #1  0x00000000004000fb n/a (/tmp/myproj + 0xfb)

# 3. Each frame against the symbol file
python3 -c '
import sys
syms = sorted((int(l.split()[0],16), l.split()[1]) for l in open(sys.argv[1]))
for addr in [int(a,16) for a in sys.argv[2:]]:
    prev = None
    for off, name in syms:
        if off > addr: break
        prev = (off, name)
    print(f"0x{addr:x} -> {prev[1]} + 0x{addr-prev[0]:x}")
' /tmp/myproj-syms.txt 0x4000da 0x4000fb
# 0x4000da -> boom + 0x25
# 0x4000fb -> main + 0x15
```

## Reading the offset

`boom + 0x25` is the instruction 37 bytes into `boom`. Disassemble the program there
(`llvm-objdump -d --start-address=0x4000b5 build/myproj`) to find the statement. Every frame but the
first is a return address, the instruction after the call.

A tail call leaves no frame: the function gives its own up and jumps (on x86_64
`mov rsp, rbp; pop rbp; jmp target`), so the next frame up is its caller.

**In an optimized build** (`cyrius build --release`, x86_64) a function that keeps its values in registers
has no `push rbp; mov rbp, rsp`. A walk by `rbp` does not find the function that called it: of `a`, which calls
`b`, which calls `c`, and c without a frame, the trace shows `c` and `a`. The address where the program
stopped is right, and so is every frame that is shown. For a whole trace build once more with
`--no-release`. On AGNOS every function has a frame.

## When you need more

- **Registers at the crash**: `coredumpctl gdb <pid>`, then `info registers` (needs `gdb`).
- **Memory**: in the same session, `x/64gx <address>`.
- **What the program did before**: `strace` prints each system call with its arguments.

Open bugs are in [`docs/development/issues/`](issues/).
