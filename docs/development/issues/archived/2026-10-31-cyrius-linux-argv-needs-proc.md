# On Linux a program's arguments come only from `/proc/self/cmdline`: no `/proc` or no free fd means `argc() == 0` — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane argv, wave 1; commits `2ec258a4a`, `c97897481`, `b9e535326`, `6bfe108e5` and the review fixes `6773c134f`, `09737ada7`, `caf19174f`, `7c7ad7d82`, `bd7d5e1f6`, `89c3eff35`. A Linux executable's landing (x86_64 and aarch64, cross and native, static and `--pie`) now stores its entry stack pointer into the stdlib anchor `_args_sp0` before any initializer runs, and `args_init` / getenv / `env_block` read argv and envp from there: no `/proc`, no fd. The filed repro, run as `./argv one two three`, prints `args_init=21 argc=4` under `ulimit -n 3`, as without the limit (it printed `args_init=-24 argc=0`). In an unprivileged chroot without `/proc` it prints `args_init=20 argc=4` (it printed `-2` / `0`), and getenv answers there. No decision was needed: this is the triage's fix plan, for an issue picked under a1 (2026-12-14). `/proc` stays the fallback only where no landing runs: a `shared;` / `object;` image loaded by a foreign host, and a `kernel;` image. The lane also fixed what it met in the same readers: macOS getenv past 4,097 variables, the CLI's own environment reader, and the compilers' flags, knobs and home, which now come off the initial stack too (only the seed's gen1 still reads `/proc`). Wave 2 extended it. Lane link (a27, `5be4da953`) gives a cyrld-linked `object;` executable the same anchor: A5c flipped to `args_init=23 argc=4` under `ulimit -n 3`. Lane auxv (a28, `9e4b9d3b3`) reads the auxiliary vector from the same stack. Neither lane writes a banner for this issue. Pinned by tests/gates/platform/linux_argv_without_proc.sh (A1 – A10, 79 rows at the lane's head, 111 with lane link's A5c – A5f), the P rows of args_init_long_cmdline.sh, manifest_read_whole_file.sh axis 6, gen1's rows in include_fallback_cyrius_home.sh, compiler_reads_whole_environment.sh and emit_js_per_host_fork.sh axis 5, and tests/tcyr/crossos/args_stack_anchor.tcyr / getenv_many_variables.tcyr. CHANGELOG [6.7.21] § Linux argv and envp from the initial stack, no /proc (lane argv, wave 1))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — verified 2026-11-01 against live code at a1cf8c026: `lib/args.cyr` `args_init` still opens only `/proc/self/cmdline` (line 168).
**Placement:** 6.7.21 — the DCE and runtime repairs (argv lane, wave 1, unit R1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-10-31 during owl's P(−1) audit (1.5.3, INFO-010; owl's half is FINDING-038).
**Severity:** Low. A hard failure, but one a program can now detect (`args_init` has returned a negative
errno since 6.7.12), so a careful consumer can refuse to run instead of misbehaving.
**Affects:** cyrius 6.7.18 (verified) Linux targets, x86_64 and aarch64; `lib/args.cyr` `args_init`.

## Summary

`args_init()` reads argv from `/proc/self/cmdline`. When that open fails, every program loses its whole
command line, though the kernel always places argv on the process's initial stack. That happens in a
chroot or minimal container without `/proc`, or when the process has no free descriptor (inherited
`ulimit -n`, fd exhaustion). macOS and agnos already read the initial stack: cycc parks the entry `rsp` in a
callee-saved register (`r15` on x86 macOS and agnos, `x28` on arm64 macOS) and `args` reads through it. The
Linux path in `lib/args.cyr` uses no such anchor and reads only `/proc`. Whether cycc's Linux entry can park
`rsp` the same way is cyrius's call; the stdlib side would then mirror the agnos reader.

Before owl 1.5.3, owl ignored `args_init`'s result and, with an unreadable command line, silently behaved as
if run with no arguments: it read stdin instead, and blocked forever when stdin was a socket.

## Reproduction

```sh
# a scratch project with the usual stdlib list
cyrius build repros/2026-10-31-cyrius-argv-without-proc.cyr build/argv
./build/argv one two three                          # args_init=118 argc=4
sh -c 'ulimit -n 3; ./build/argv one two three'     # args_init=-24 argc=0   (EMFILE)
```

## Proposed fix

Park the entry `rsp` on Linux the way macOS and agnos do, read `argc` / `argv` from the initial stack, and
keep `/proc/self/cmdline` only as a fallback. That removes the `/proc` dependency (and one open) for every
cyrius program. `getenv`'s `_env_load` could then read `envp` from the same anchor, as its macOS branch
already does.

## Consumer-side workaround

Check `args_init()`'s result. owl 1.5.3 prints `owl: cannot read the command line` and exits 2.
