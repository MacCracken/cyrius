# `sys_recvmsg` is undefined in a Windows build; its twin `sys_sendmsg` is defined there — RESOLVED

> ✅ **RESOLVED in v6.8.1** (lane proc, commit `801b3f343`. `sys_recvmsg` and 45 more wrappers Linux and macOS have are defined on Windows; all but `sys_clock_gettime` answer -38 and write nothing, and `sys_readlink` alone stays undefined, on purpose. Rows: tests/gates/platform/peer_wrapper_census.sh, which compares the peers, and tests/tcyr/crossos/peer_wrappers_every_target.tcyr). CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — reproduced 2026-12-22 on the released 6.8.0.
**Placement:** 6.8.1 — proc lane, wave 1, unit P3 (placed at the 6.8.1 open, 2026-12-22) — never 7.x.
**Discovered:** 2026-12-22, by mabda 4.5.5 (the 6.8.0 fold wave; mabda's roadmap row M10).
**Severity:** Low — a warning, and exit 1 from a raw `cycc` compile; no wrong value.
**Affects:** `lib/syscalls_windows.cyr` – 6.8.0. CHANGELOG [6.6.18] gave it to samvada to carry; the wrapper is the
stdlib's own name.

## Summary

Every other target defines `sys_recvmsg`, and agnos declines it with -38. The Windows peer defines `sys_sendmsg` as
`{ return 0 - 38; }` and has no `sys_recvmsg`. `cyrius distlib` in mabda, whose optional dep samvada calls it, warns on
every run: `1 name(s) still undefined after the sidecar verify converged: sys_recvmsg (x86_64-windows)`.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
fn main(): i64 { return 0 - sys_recvmsg(3, 0, 0); }
var r = main();
syscall(60, r);
```

`CYRIUS_TARGET_WIN=1 cycc < a.cyr > a.exe`: exit 1, `warning: undefined function 'sys_recvmsg' (reachable call site)`.
With `sys_sendmsg` in its place: exit 0. The five other targets compile both.

## Proposed fix

`fn sys_recvmsg(fd, msghdr, flags): i64 { return 0 - 38; }` beside its twin, with a row in `tests/tcyr/crossos/`.
Census first: `sys_fstat`, `sys_accept4` and `sys_getuid` are also on agnos and absent from the Windows peer, so derive
the whole list and give each a wrapper or a stated reason in the one bite.
