# Contributing to Cyrius

The steps are for x86_64 Linux: the seed is a program for it. [Development tools](docs/development/dev-tools-linux.md)
lists the packages that the gates use, and the [source layout](docs/architecture/cyrius.md#source-layout) says where things
are.

## Making a change

1. **Make one change**, to the compiler or to a library.
2. **Build the compiler**: `cat src/main.cyr | build/cycc > /tmp/cycc && chmod +x /tmp/cycc`
3. **See that it reproduces itself**: `cat src/main.cyr | /tmp/cycc > /tmp/cycc2 && cmp /tmp/cycc /tmp/cycc2`. A change to
   the machine code that the compiler writes makes these two differ. Then compile once more with `/tmp/cycc2`, and that
   pair has to be equal.
4. **See that the seed still reaches it**, after any change under `src/` or `bootstrap/`. Copy the compiler that
   reproduced itself to `build/cycc`, for the script compares with that one: `sh scripts/seed-derive-cycc.sh`
5. **Run every gate and test**: `sh scripts/check.sh`

A fix comes with a test that fails without it.

## Rules

- One change at a time. Test after each one, not when the feature is "done".
- The compiler reproduces itself byte for byte, and the chain from the seed holds. Always.
- No external dependencies. The whole toolchain comes from one 29 KB program.
- When a change breaks something, take it back, make one change and test again.
- When you are stuck, stop and ask. Do not put the work off, split it or leave out the hard half: a bug is fixed whole.
- When the compiler cannot compile valid Cyrius, fix the compiler, not the program.
- A bug, a miscompile included, is a public issue. A vulnerability is not: [SECURITY.md](SECURITY.md) says which is which.

## Style

- `snake_case` for functions, with a leading `_` on one that is private to its file or module. In the compiler, the
  functions that write machine code and the ones that read or set its state have short names in capitals (`EMOVI`, `GCP`).
- Constants in capitals.
- A comment starts with `#` and says why, not what.
- No abstraction before it is needed: three similar lines are better than a helper that came too early.
- `cyrius fmt <file>` lays the code out. The gates check it.

## License

Every contribution is licensed under GPL-3.0-only.
