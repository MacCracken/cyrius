# A native PE `sys_access` answers 0 (exists) for a dangling symlink, where Linux and macOS answer -2 — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane pe, wave 1; commits `4ae200e89`, `400f880ec`, `a368cfc4b`: the filed repro exits 2 under wine and on cass, as on Linux and macOS; it exited 0. D5 (the user, 2026-12-14: "Follow the link") is applied: a native Windows `sys_access` asks a reparse point through `_win_access_link`, 6.7.20's cxvm helper moved into lib/syscalls_windows.cyr. A dangling link, or a link into a missing directory, answers -2, and a loop -40. A target the follow-open reached but would not open still exists, so it answers 0: an ACL or sharing refusal, and on real Windows a link of the other kind (-13 / -20). That keeps every live link at 0, as before. `_io_name_exists` asks the name itself, so `file_create_exclusive` over a dangling link is still -17 and its target is never made. A Windows host's cxvm serves a guest's access through the same `sys_access`. Rows: tests/tcyr/crossos/pe_open_failure_errno.tcyr's D5 group (40 natively, 42 under wine; native and cx on every host), which replaces the row that pinned 0; tests/fixtures/cx_host_dispatch.cyr row 23, graded 0 on every host (MU24, MU25); tests/gates/platform/pe_reroute_failure_errno.sh's T2 floors and its D5 mutants. CHANGELOG [6.7.21] § PE — path errno by kind (D4), a held-open file renamed and unlinked, `sys_access` follows the link (D5))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-13 by the 6.7.20 w4cx lane's fix step (wine and cass), recorded under its
"not fixed"; `tests/tcyr/crossos/pe_open_failure_errno.tcyr` pins today's 0 on Windows.
**Placement:** 6.7.21 — repair release 3 (pe lane, wave 1, unit W3; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Decision (user, 2026-12-14, at the 6.7.21 open):** D5 — Follow the link.
**Discovered:** the 6.7.20 w4cx lane (unit Y2, a14's sweep of the Windows path calls).
**Severity:** Low — a silent wrong value: a program asking whether a name exists is told yes for a link whose target is
gone, on Windows only.
**Needs:** the user's decision — following the link natively changes what a native Windows program computes; 6.7.20's
a14 deliberately left the native `sys_access` contract alone (existence only, -1 for every failure) and changed only
what a Windows host's cxvm answers a guest.
**Affects:** `lib/syscalls_windows.cyr` `sys_access` (GetFileAttributesW reads the link itself, not its target);
`lib/io.cyr` `_io_name_exists` relies on exactly that (a dangling link must count as existing there — the create-
exclusive path).

## Summary

On Windows `sys_access(path, F_OK)` asks GetFileAttributesW, which does not follow a final reparse point: a symlink
whose target does not exist still has attributes, so the call answers 0. Linux and macOS `access(2)` follow the link and
answer -2 (ENOENT). A cross-target program that probes a path with `sys_access` before opening it sees "exists" on
Windows and then fails the open.

## Reproduction

```cyrius
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
xunlink("dl");
xsymlink("none_w4cx", "dl");          # a link to a name that does not exist
var r = sys_access("dl", 0);
xunlink("dl");
syscall(SYS_EXIT, 0 - r);             # want 2 (ENOENT, as Linux / macOS); Windows exits 0
```

```sh
# x86_64 Linux: exit 2.  PE (build/cycc_win_cross, or CYRIUS_TARGET_WIN=1): under wine exit 0; on cass (symlink
# privilege — the ssh user is Administrator — from C:\cyrius-tests) exit 0.
```

## Notes for the repair

- Two shapes: follow the link (open the target with FILE_FLAG_BACKUP_SEMANTICS, or GetFinalPathNameByHandleW) so the
  native answer matches Linux; or keep the existence-only contract and document it in the guide's Windows notes.
- `_io_name_exists` must keep "a dangling link exists" (it guards create-exclusive): give it its own probe if
  `sys_access` changes.
- Rows: the repro on wine and cass; pe_open_failure_errno.tcyr's pinned row moves with the decision.
