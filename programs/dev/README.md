# programs/dev — developer helpers

Programs for working on cyrius itself. None ships: the archives name the files they copy, and none is of this folder. Run each from
the checkout's root with `cyrius run programs/dev/<name>.cyr` (the includes resolve from there); in this checkout `cyrius run` builds
it with `./build/cycc`. The header of each file says what it reads and writes, with every option.

- The checkout is `CYRIUS_REPO`, else the one around the current directory: the nearest directory up with a `src/main.cyr` whose
  `cyrius.cyml` has `[package] name = "cyrius"`.
- Scratch files go below `CYRIUS_SCRATCH` (default `${XDG_CACHE_HOME:-$HOME/.cache}/c6`).
- [`tests/gates/toolchain/dev_helpers_match_golden.sh`](../../tests/gates/toolchain/dev_helpers_match_golden.sh) holds the output of
  most of them. [`helper_common.cyr`](helper_common.cyr) is what they share, and no program of its own; [`two_builds.cyr`](two_builds.cyr) is what `edges.cyr` and `wiped_keys.cyr` do.

| Helper | Usage |
|---|---|
| `regen_issue_index.cyr` | `cyrius run programs/dev/regen_issue_index.cyr` — writes `docs/development/issues/README.md` § *Open queue* again, from each issue's `**Placement:**` |
| `doc_links.cyr` | `cyrius run programs/dev/doc_links.cyr [--all]` — every relative link and `#anchor` of the tracked `*.md` files that leads nowhere; `--all` reads the archives too |
| `xb.cyr` | `cyrius run programs/dev/xb.cyr <file.cyr\|file.tcyr>` — builds and runs one program on x86_64, aarch64 (qemu-aarch64), riscv64 (qemu-riscv64), cx (cxvm) and PE (wine); prints the five exit codes. `XB_REBUILD=1` builds the cross compilers again first |
| `probe.cyr` | `cyrius run programs/dev/probe.cyr split <dir> <file>` — splits a file of `== name` blocks into `<dir>/<name>.cyr` |
| `probe.cyr` | `[OLD_CC=<compiler>] cyrius run programs/dev/probe.cyr run <dir>` — compiles and runs every `<dir>/*.cyr`; with `OLD_CC`, before and after side by side |
| `ab.cyr` | `cyrius run programs/dev/ab.cyr <old_ref> <new_ref> [--runs N]` — how long the committed compilers of two refs take for each other's source and their own, in turns |
| `envprobe.cyr` | `cyrius run programs/dev/envprobe.cyr` — a development machine's inventory (sysctls, limits, locale, binfmt, network); compare the outputs of two machines |
| `keepboth.cyr` | `cyrius run programs/dev/keepboth.cyr [--sep] <file>` — resolves every conflict block of a merge by keeping both sides; exits 1 when there was none |
| `mutate.cyr` | `cyrius run programs/dev/mutate.cyr [--jobs N] <list.txt \| gate.sh>...` — plants each declared mutant alone in a scratch copy of the tree and requires that its named row goes red; `--list` prints what a source declares |
| `oracle.cyr` | `cyrius run programs/dev/oracle.cyr [--prof norm\|loop\|trap\|div\|wide\|coro\|fall] [--modes L] <first seed> <last seed>` — programs made from seeds, each with a model that says what it prints ([`oracle_gen.cyr`](oracle_gen.cyr), and [`oracle_wide.cyr`](oracle_wide.cyr) for the last three profiles), compiled in each mode and compared. `--reduce <seed>` shrinks a failing one to a few lines; `--test L` writes programs as the test that every machine runs ([`generated_programs.tcyr`](../../tests/tcyr/crossos/generated_programs.tcyr)) |
| `edges.cyr` | `cyrius run programs/dev/edges.cyr [--modes L] <first seed> <last seed>` — programs about what crosses the edge of a fn or of a replayed `#inline` body (several results, structs, floats beside words, tail calls, closures, generics, `#naked` callees, where the stack stands), each built as the default build and with whole fns written again; both have to print the same |
| `wiped_keys.cyr` | `cyrius run programs/dev/wiped_keys.cyr [--env N=V] <first seed> <last seed>`, or `--shapes`, `--returns` — programs that set a key to 0 or burn the stack behind it, built plain and with `CYRIUS_RELEASE=1`: which fn leaves a word of the key on the dead stack or in a register, and whether both builds answer the same |
| `cccov.cyr` | `cyrius run programs/dev/cccov.cyr [--jobs N] [--corpus DIR]` — which functions of `src/` the compiler never enters while it compiles the `.tcyr` corpus and itself (not a list of dead code), and the figure for each directory |
| `stdlib_inventory.cyr` | `cyrius run programs/dev/stdlib_inventory.cyr [--write \| --gaps \| --kept] [--cov FILE]...` — the figures of every `lib/` module that is no fold (size, callers, tests, coverage, architecture ladders), by the families of [`stdlib-review.md`](../../docs/development/stdlib-review.md). `--write` writes that page's tables, `--gaps` names the ladders that a third architecture falls through, `--kept` the places where heap memory goes into a top-level variable (`alloc_reset()` gives it to the program) |
| `fixpoint.cyr` | `cyrius run programs/dev/fixpoint.cyr --install <scratch-dir>` — builds `build/cycc` again from the source, at a fixpoint: c1 = build/cycc(src), c2 = c1(src), c3 = c2(src), c2 == c3 required, and `build/cycc` replaced by a rename. `--fixpoint <scratch-dir>` does the same and installs nothing |

**Mutants.** One is declared in a list under [`tests/data/mutants/`](../../tests/data/mutants/) or on a `# mutant:` line of a gate's
header; `mutate.cyr`'s own header has the syntax and the verdicts. `tests/gates/toolchain/lib_mutants_killed.sh` runs the lists, and
step 3c of `scripts/release-gate.sh` every gate's own (alone: `sh scripts/release-gate.sh --gate-mutants`).

**`fixpoint.cyr` does not judge by its own code.** `./build/cycc` compiles it, which is the compiler that it checks and replaces, so
every comparison in it is a run of `cmp -s` and every digest one of `sha256sum`. To build it without `build/cycc`:

```sh
~/.cyrius/bin/cycc < programs/dev/fixpoint.cyr > <scratch>/fixpoint && chmod +x <scratch>/fixpoint
<scratch>/fixpoint --install <scratch-dir>
```
