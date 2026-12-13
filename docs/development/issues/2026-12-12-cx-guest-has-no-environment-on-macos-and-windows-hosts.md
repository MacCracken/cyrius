# A cx guest has no environment on a macOS or Windows host: `env_block` / `getenv` / `path_which` answer 0 — OPEN

**Status:** 🟡 **OPEN** — measured 2026-12-12 on the 6.7.20 pathw lane (branch l6720-pathw, cut from 4bac72c96) with
the repro below: exit 7 on ecb's, ach's and cass's cxvm; exit 0 on the x86_64 Linux cxvm.
**Placement:** 6.7.20 — repair release 2 (rplat lane, wave 2, unit L1; filed at the wave-1 integration, 2026-12-13) — never 7.x.
**Decision (user, 2026-12-13, at the wave-1 integration):** D16 — A cx guest sees its host's environment on every host.
**Discovered:** the 6.7.20 pathw review (W1, path_which), while R35's file `tests/tcyr/crossos/path_which_rules.tcyr`
ran 37/39 on a cxvm built for ecb (its two live-PATH rows). Pre-existing: the lane neither caused it nor touches the
code involved.
**Severity:** Medium (P2) — a silent wrong value: `getenv` / `env_block` answer "unset" / empty for EVERY variable of
every cx guest on both Macs and on Windows, and `path_which` (which reads `PATH`) answers 0 there. No crash, no error.
**Affects:** `lib/io.cyr` (`_env_load`'s cx path), `programs/cxvm.cyr` (what it serves a guest), the cyrius-x guest
contract in `docs/platform-status.md`. Every cxvm host without `/proc` (arm64 macOS, x86_64 macOS, Windows).

## Summary

A cx guest is compiled for x86_64 Linux, so `lib/io.cyr`'s `_env_load` takes its `/proc` path on cx:
`file_open("/proc/self/environ", 0, 0)`, which cxvm serves through the HOST's `open`. On a Linux host that reads
cxvm's own environment, so a guest sees the environment cxvm was started with. Darwin has no `/proc`, so on ecb and
ach the open fails, `_env_len` is left -1 (unset — the 6.6.7 retry rule), and every `getenv` answers 0 and
`env_block` answers 0. On a Windows host the open goes to CreateFileW and fails the same way. The native macOS and
Windows arms of `_env_load` / `getenv` (the entry-stack envp, GetEnvironmentVariableW) are never compiled into a cx
guest, so nothing reaches the host's real environment. The 6.5.45 note above `_env_load` names exactly this class
("macOS HAS NO /proc ... getenv returned 0 for EVERY name") — fixed natively then, never for a cx guest on a
non-Linux host.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/process.cyr"
alloc_init();
var len = 0; var b = env_block(&len); var p = getenv("PATH"); var w = path_which("sh");
var r = 0; if (b == 0) { r = r + 1; } if (p == 0) { r = r + 2; } if (w == 0) { r = r + 4; }
syscall(SYS_EXIT, r);
```

```sh
# from a cyrius tree (6.7.20 pathw lane or later — path_which is 6.7.20's)
./build/cycc < src/main_cx.cyr > cycc_cx && chmod +x cycc_cx
./cycc_cx < envp.cyr > envp.cyx
./build/cycc < programs/cxvm.cyr > cxvm && chmod +x cxvm && ./cxvm < envp.cyx; echo $?     # 0 (x86_64 Linux)
# ecb:  CYRIUS_MACHO_ARM=1 ./build/cycc_aarch64 < programs/cxvm.cyr > cxvm; codesign -s - cxvm   -> exit 7
# ach:  CYRIUS_MACHO=1 ./build/cycc < programs/cxvm.cyr > cxvm                                   -> exit 7
# cass: ./build/cycc_win_cross < programs/cxvm.cyr > cxvm.exe (run under C:\cyrius-tests)        -> exit 7
```

Expected: 0 on every host (the guest sees the environment cxvm was started with, as on a Linux host). Actual: 7 on
ecb, ach and cass (no block, `PATH` unset, so `path_which("sh")` is 0; on cass `path_which` would find nothing
anyway — its cxvm has no `stat` route).

## Notes for the repair

- The repair shapes the guest contract: cxvm would serve its host environment to a guest on a host without `/proc` —
  for example a virtual `/proc/self/environ` fd that cxvm answers from its own environment (the host's `env_block` /
  GetEnvironmentVariableW), or a dedicated call. Whether a guest sees the host's environment at all is the contract
  question (6.7.19's a8 gave a cx guest NO arguments, `argc()` 0); today a Linux host gives it one and the others do
  not.
- Rows: `path_which_rules.tcyr`'s live-PATH rows on ecb's, ach's and cass's cxvm, and a getenv row in
  `tests/tcyr/crossos/` run by the cx crossos leg of `scripts/cross-os-selfhost.sh` on every host.
- To check in the same repair: on a Windows host the guest's open of `/proc/self/environ` reaches CreateFileW as a
  path rooted on the current drive (`\proc\self\environ`), the plantable shape `lib/io.cyr`'s `env_block` comment
  refuses natively. A wine probe with a planted `C:\proc\self\environ` read "unset" (the review), so whether a
  planted file is read is not verified on cass.
- Cost while it stands: each `getenv` on such a host retries the failed open (the cache stays unset).
