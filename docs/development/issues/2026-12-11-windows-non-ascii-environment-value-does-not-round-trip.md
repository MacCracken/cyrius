# Windows: a non-ASCII environment value set by `exec_env` / `async_spawn_process` reaches a cyrius child's `getenv` changed — open

**Status:** 🟡 **OPEN** — reproduced on the 6.7.19 wsproc lane (branch l6719-wsproc, cut from 5710513b1; measured at
b22820681), 2026-12-11: x86_64 Linux, PE under wine (LANG unset and C.UTF-8) and on cass (Windows 11).
**Placement:** 6.7.19 — found by the 6.7.19 wsproc review; every find stays in this release, integration assigns its
unit — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 wsproc lane (met beside 6.7.19's a12 and the UTF-8 command-line bite
008f67899, which deliberately left the environment block alone) and confirmed by its review.
**Severity:** **Low: a silent wrong value.** A non-ASCII value that `exec_env` / `exec_env_str` /
`async_spawn_process` / `async_run_process` set for a child arrives changed on Windows; Linux and macOS pass the bytes.
Nothing faults.
**Affects:** PE executables (`cyrius build --win`, `CYRIUS_TARGET_WIN`), every release with these verbs. Two halves,
one class (UTF-8 bytes treated as one UTF-16 unit or one ANSI byte each):
- **the writer** — `lib/process_win.cyr` `_win_wenvblock_vec` (through `_w_append_bytes`) and `lib/async_win.cyr`
  `_asw_wenvblock` (through `_asw_wappend`) zero-extend each byte into one UTF-16 unit, so `é` (C3 A9) is written as
  the two characters `Ã©`;
- **the reader** — `lib/io.cyr` `getenv`'s `CYRIUS_TARGET_WIN` branch calls `syscall(0xF015, …)` =
  kernel32!GetEnvironmentVariableA (registered in `src/backend/pe/emit.cyr:764`; no W reroute exists), which answers
  the value in the ANSI code page, where a character with no ANSI form is lost (`日` = E6 97 A5; 0x97 maps to no
  character it can give back).

## Repro

At the root of a cyrius checkout, file `env.cyr`:

```cyrius
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/syscalls.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/args.cyr"
include "lib/process.cyr"
alloc_init();
args_init();
var v = getenv("WQ_V");
if (v != 0) {
    if (streq(v, "café 日") == 1) { sys_exit(1); }
    sys_exit(100 + strlen(v));
}
var e = vec_new();
vec_push(e, "WQ_V=café 日");
var a = vec_new();
vec_push(a, argv(0));
sys_exit(exec_env(a, e));
```

The program runs itself with `WQ_V` set and exits with what the child read: 1 when the value arrived byte for byte,
`100 + its length` otherwise.

| Build | Run | Exit |
|---|---|---|
| `cat env.cyr \| build/cycc > env` | `./env` (x86_64 Linux) | **1** (byte-identical) |
| `cat env.cyr \| build/cycc_win_cross > env.exe` | wine, LANG unset | **109** |
| same | wine, LANG=C.UTF-8 | **109** |
| same | cass (Windows 11, console code page 437) | **109** |

109 is a 9-byte value that is not the 10 bytes sent (`café 日`). A non-cyrius Windows child (which reads the block as
UTF-16) sees each byte as its Latin-1 character: `cafÃ© æ`, U+0097, `¥`.

## What a fix needs

1. The block writers (`_win_wenvblock_vec`, `_asw_wenvblock`) write a well-formed UTF-8 sequence as its UTF-16
   character, as 6.7.19's `_win_argv_wline` / `_w_append_cstr` now do for the command line (lib/syscalls_windows.cyr
   `_win_u8_len` / `_win_put_char`), sized by the character count rather than the byte count.
2. `getenv` reads the value as UTF-16 and converts it to UTF-8: a new PE reroute (kernel32!GetEnvironmentVariableW) in
   `src/backend/pe/emit.cyr`, so `src/` + seed-derive + the cross-OS gate; `getenv`'s return then changes on Windows
   for a non-ASCII value (from the ANSI bytes to the UTF-8 bytes) — a behaviour change the user decides.
3. A `tests/tcyr/crossos/` row: the repro above (plus a 4-byte character) through every env-taking verb.

Related, same function: `docs/development/issues/2026-12-09-pe-getenv-reads-an-empty-value-as-unset.md` (an empty value
read as unset, and the 4,096-byte cap). The W reroute's size query answers both, so one change can close the two.
