# The native `cycc` does not run on agnos: it asks `brk` for its arena, and two small changes make it build the agnos kernel there — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rt, wave 1; commits `5a15ff0c1`, `0f872b35a`, `4d341295b`, `dbbf1ef65`, `6fcdf5d21`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Runtime — regression pipes on Windows, the agnos arena, fdlopen warnings, acquire loads, f64_parse exponents)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — filed from agnosticos (2026-12-10) at the operator's request. The fix below was proven on a scratch
copy of 6.7.18; nothing in this repo was changed.
**Placement:** 6.7.20 — repair release 2 (rt lane, wave 1, unit R2; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-10, while checking what AGNOS needs to build its own kernel.
**Severity:** Medium — a hard failure with a workaround (build on another host). It blocks self-hosting on agnos and nothing else.
**Affects:** cycc 6.7.18, `src/main.cyr` built with `CYRIUS_TARGET_AGNOS=1`. `cycc_cx` is not affected.

## Summary

`src/main.cyr` compiles for agnos, but the result stops at once:

```
error: cannot map the 246 MiB compiler arena (brk refused it; check ulimit -v / ulimit -d)
```

agnos has no `brk`: its syscall 12 is `sync()`. This is known and deliberate. The comment at `src/main.cyr:667-671` says the driver
"is no agnos compiler (cycc_cx is)", and axis C7 of `tests/gates/platform/agnos_peer_fake_kernel.sh` asserts the refusal. The ask
is to change that decision, because `cycc_cx` emits bytecode and the agnos kernel needs the x86_64 compiler.

`main_cx.cyr` already does both things that are missing, so this is a copy of its two agnos blocks.

## Reproduction

On Linux, in this repo:

```sh
cyrius build --agnos --no-deps src/main.cyr /tmp/cycc-agnos
```

Put the result at `/bin/cycc` on an agnos disk, boot agnos 1.57.19, and type `cycc --version`. It prints the error above and exits 1.

## Root cause

1. **The arena.** `src/main.cyr:888-905` has two arms, macOS (`mmap`) and everything else (`brk`). agnos falls into the second.
   `main_cx.cyr:181-191` has an agnos arm: `syscall(27, 0xF600000)`.
2. **The flags.** `_cmdline_read()` answers 0 on agnos, which has no `/proc`, so `--version`, `--allow-undef` and `--syntax-only` would
   be ignored once the arena worked. `_ARGV_FLAGS_MACHO()` (`src/common/util.cyr`) already reads them from the agnos init stack, and
   `main_cx.cyr` calls it.

The rest was already right: the `SYS_*` values, the include opens in `lex.cyr`, and the environment reader in `env.cyr`.

## Proposed fix

This is the patch that was tested. After the `_cmdline_read()` block:

```
#ifdef CYRIUS_TARGET_AGNOS
var _agflags = _ARGV_FLAGS_MACHO();
if ((_agflags & 1) == 1) { _write_out_all(_VERSION_STR_CYCC, _VERSION_LEN_CYCC); syscall(SYS_EXIT, 0); }
if ((_agflags & 4) == 4) { _allow_undef = 1; }
if ((_agflags & 8) == 8) { _syntax_only = 1; }
#endif
```

And in the heap block, in place of the single `#else` before `var S = syscall(SYS_BRK, 0);`:

```
#endif
#ifdef CYRIUS_TARGET_AGNOS
var S = syscall(27, 0xF600000);
if (S < 0x100000) {
    syscall(1, 2, "error: cannot map the 246 MiB compiler arena (agnos mmap refused it)\n", 69);
    syscall(0, 1);
}
#endif
#ifdef CYRIUS_TARGET_LINUX
var S = syscall(SYS_BRK, 0);
```

With it:

- The comment at `src/main.cyr:667-671` is no longer true.
- Axis C7 asserts the opposite of the new behaviour. It can become what axis C0-C6 are for `cycc_cx`: the agnos `cycc` compiles a
  program under the fake kernel, and its output equals the Linux `cycc`'s.

## What was measured

agnos 1.57.19 from the published release, booted from the agnosticos disk image in QEMU (KVM, 4 GB, one CPU). A 60 KB runner set the
working directory (`chdir`#112), opened the source, output and error files, passed them as fds 0, 1 and 2 (`exec_redirect`#62), and
ran `/bin/cycc` with `execwait`#37.

| Compiled on agnos by the patched `cycc` | Time there | Compared with the same compile on Linux |
|---|---|---|
| a two-line program | 0.7 s | identical, 4,472 bytes; it runs on Linux with the right exit code |
| **the whole agnos 1.57.19 kernel** (1.7 MB of generated source plus its includes, `CYRIUS_ELF64_KERNEL=1`) | 3.9 s | **identical, 2,733,632 bytes, and identical to the published `agnos-x86_64`** (md5 `2afd202b…`) |

- The compiler's own note (`208 unreachable fns`) was the same on both, so the include and environment paths were exercised.
- The patch leaves the Linux build of `cycc` byte-identical.
- `cycc --version` answers `cycc 6.7.18` on agnos.

**Not tested:** the bootstrap from `cybs` with the patched file, the other drivers' gates, `--allow-undef` and `--syntax-only` on agnos, a run on
real hardware, and the `cyrius` build command on agnos (the runner stood in for it).

## Consumer-side workaround

Build on Linux, as today.
