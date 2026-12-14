# A native PE `sys_access` answers 0 (exists) for a dangling symlink, where Linux and macOS answer -2 — OPEN

**Status:** 🟡 **OPEN** — measured 2026-12-13 by the 6.7.20 w4cx lane's fix step (wine and cass), recorded under its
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
