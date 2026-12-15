# Windows: a file another descriptor holds open cannot be renamed or unlinked, and `file_exists(dir)` is 0 — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane pe, wave 1; commits `7b4155641` (row 1), `906f31db4` (row 2), `a368cfc4b`, `c39a26ee1`: both rows were decided by agent defaults the user can turn; the issue carries no user decision. Row 1 is a12 (2026-12-14). Every PE open now passes share mode 7 (`FILE_SHARE_DELETE`). A rename from a held file and its unlink answer 0, and real Windows removes the name at once. A rename onto a held file (`file_rename`, `sys_rename`, `file_write_atomic`) is retried by handle with POSIX semantics through the new reroute 0xF051 (SetFileInformationByHandle, FileRenameInfoEx), and it answers 0 on Windows 10 1709+ NTFS; the held descriptor keeps reading its old bytes. A file held without share-delete keeps -13. Row 2 is a13 (2026-12-14): `file_exists` asks a -13 once more with `O_DIRECTORY`, so a directory is 1 natively and for a cx guest on a Windows host. On cass the filed probe now prints Linux's column for rows 1 – 6. Under wine, rows 1 and 2 stay -13 and an unlinked held name lingers until the close; these are wine's divergences, asserted as such. The repro script's `41 B8 03` byte patch finds no site, because every open already passes 7. `file_open(dir, O_RDONLY)` stays -13 on Windows, as documented. Rows: tests/tcyr/crossos/held_open_rename_unlink.tcyr (83 natively, 78 under wine, 84 on cass; native and cx on every host); path_failure_errno.tcyr's held-file rows, including the share-3 carve-out; tests/gates/platform/pe_rename_by_handle_reroute.sh (axis 7 floor 78, five RED mutants). CHANGELOG [6.7.21] § PE — path errno by kind (D4), a held-open file renamed and unlinked, `sys_access` follows the link (D5))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-09 (x86_64 Linux; PE under wine 11.23; aarch64 under
qemu-user). Real Windows (cass) was not run.
**Placement:** 6.7.21 — the Windows repairs (pe lane, wave 1, unit W2; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-08, by bhava's Rust → Cyrius port, probe P8 (bhava `scripts/probes/p8_targets.cyr`, rows
P8-06.09–.12, P8-08.04–.06 and P8-09.01–.02, pinned on wine 11.23 in `scripts/probes/p8_targets.expected-win`;
`docs/development/port-parity.md` §14.3).
**Severity:** Low. Both rows fail closed: the call answers -13 or 0, and nothing is renamed, removed or overwritten.
A program written against Linux's answers meets an error on Windows that it never meets on Linux.
**Affects:** PE executables (`cyrius build --win`), cyrius 5.5.1 (the CreateFileW reroute, `5bab0ee48`) to 6.7.18.
Linux answers as POSIX does on x86_64 and aarch64. macOS was not run.
**Kind:** decision (one per row).

## Summary

Two Windows answers differ from Linux's, and the documentation gives neither one's cause.

1. **A file another descriptor holds open.** A rename from it (`file_rename(held, other)`), a rename onto it
   (`file_rename(other, held)`, and `file_write_atomic(held, ..)`, whose last step is that rename) and its unlink
   (`xunlink(held)`) each answer -13 on Windows. Linux answers 0 for all four, and the open descriptor keeps reading the
   bytes it opened. The refusal comes from the stdlib's own open: `EOPEN_PE` passes CreateFileW a `dwShareMode` of 3
   (`FILE_SHARE_READ | FILE_SHARE_WRITE`), without `FILE_SHARE_DELETE`. While such a handle lives, Windows refuses any
   later open that asks for delete access, and MoveFileExW and DeleteFileW ask for it. With the share mode patched to 7,
   wine 11.23 renames from the open file and unlinks it (0), as Linux does. The rename onto it stays -13.

   The guide documents the unlink and the rename onto an open file as Windows' answers (`docs/guides/cyrius-guide.md`,
   the paragraph on `mkdir`, `unlink` and `rmdir`): "a file another handle holds open, which `DeleteFileW` refuses
   where Linux unlinks it — stays -13", and "so does a file onto a file another handle holds open (Linux replaces
   it)". It does not mention the rename from an open file. It does not say that the share mode the stdlib passes is
   what refuses them, so a reader cannot tell that a file another program opened with `FILE_SHARE_DELETE` can be
   renamed and unlinked.

2. **`file_exists` of a directory.** It answers 1 on Linux and 0 on Windows. `file_exists` (`lib/io.cyr`) opens the
   name read-only and closes it. On Windows a read-only open of a directory is -13, because CreateFileW opens a
   directory only with `FILE_FLAG_BACKUP_SEMANTICS` and only `O_DIRECTORY` asks for it (the comment on
   `_win_open_eacces`, 6.7.16). So a directory reads as absent. `docs/stdlib-reference.md` says only "Check if file
   exists". cbt relies on Linux's answer: its source guard in `cbt/build.cyr` pairs `is_dir` with `file_exists` because
   "file_exists is open-then-close and returns 1 for a directory".

## Reproduction

`repros/2026-12-09-pe-a-file-another-descriptor-holds-open-cannot-be-renamed-or-unlinked.sh` builds one probe for
x86_64 Linux and for PE and runs both in `build/<its name>/` under the current directory. It then copies the PE build,
rewrites the `3` of every `mov r8d, 3; xor r9, r9` (`41 B8 03 00 00 00 4D 31 C9`, six sites in this build, one per
inlined open) to 7, and runs that copy too. Output on cyrius 6.7.18 and wine 11.23, 2026-12-09:

| Probe line | Linux | PE | PE, share mode 7 |
|---|---|---|---|
| 1 `file_rename(c, b)`, b held open | 0 | -13 | -13 |
| 2 `file_write_atomic(b)`, b held open | 0 | -13 | -13 |
| 3 `file_rename(b, d)`, b held open | 0 | -13 | 0 |
| 4 `xunlink(b)`, b held open | 0 | -13 | 0 |
| then `file_exists(b)`, b still held open | 0 | 1 | 1 |
| 5 `file_exists(b)` after the close | 0 | 1 | 0 |
| 6 `file_exists(sh_dir)`, a directory | 1 | 0 | 0 |
| `file_open(sh_dir, O_RDONLY)` | 3 | -13 | -13 |

The aarch64 build under qemu-user prints the Linux column. On every target, each `the open descriptor reads:` line
prints 4: the held descriptor reads the 4 bytes it opened. With share mode 7, wine keeps the unlinked name, and an open
of it succeeds, until the last handle closes (line 4's `then file_exists(b)` is 1, line 5 is 0). Linux removes the name
at once.

## Root cause

- `EOPEN_PE` (`src/backend/x86/emit.cyr:4369`): `mov r8d, 3 (FILE_SHARE_READ|WRITE)` before the CreateFileW call. Every
  stdlib open reaches it: `sys_open`, `file_open`, `file_write_all`, and `file_write_atomic`'s temp file.
- `file_rename` and `sys_rename` call MoveFileExW (reroute 0xF034, `MOVEFILE_REPLACE_EXISTING |
  MOVEFILE_WRITE_THROUGH`), and `xunlink` and `sys_unlink` call DeleteFileW. Both need delete access to the name.
  CreateFileW's documentation of `FILE_SHARE_DELETE` says that without it, later opens that request delete access fail.
  The Win32 table maps `ERROR_SHARING_VIOLATION` and `ERROR_ACCESS_DENIED` alike to -13, so the answer does not say
  which one wine returned, and that was not read.
- A replace of an open target (lines 1 and 2) stays -13 under wine with share mode 7: there, MoveFileExW does not
  replace a name another handle holds open, even when that handle shares delete access.
- `file_exists` (`lib/io.cyr:1503`) is `file_open(path, 0, 0)`. On Windows, `sys_open` passes a read-only open's -13
  through `_win_open_eacces` unchanged (`lib/syscalls_windows.cyr:263`).

## Proposed fix

One decision per row.

**Row 1: a file another descriptor holds open.**
- Change: `EOPEN_PE` passes a `dwShareMode` of 7, adding `FILE_SHARE_DELETE`. Rust's std opens with the same mode by
  default (`OpenOptions::new` in `library/std/src/sys/fs/windows.rs`, rust-lang/rust tag 1.100.0). Under wine, a rename
  from an open file and its unlink then answer 0. Two things need a measurement on cass first:
  - What an open of an unlinked name answers before its last handle closes. Wine opens it (the table's line 4). Rust's
    std, in the same file, describes Win32 delete semantics: "marking a file for deletion will prevent anyone from
    opening a new handle to the file" (`win32_delete`). There, a create of the name before the last close would fail.
  - The replace (a rename onto an open target). Rust's `fs::rename` retries a MoveFileExW refused
    `ERROR_ACCESS_DENIED` through `SetFileInformationByHandle(FileRenameInfoEx)` with
    `FILE_RENAME_FLAG_REPLACE_IF_EXISTS | FILE_RENAME_FLAG_POSIX_SEMANTICS` (same file). `_win_rename` could do the same
    on -13. Neither wine nor cass was run with it.
- Or keep -13 (today), and say so in the guide: add the rename from an open file to the paragraph's -13 cases, and say
  that the refusal comes from the stdlib's share mode (3), so a file held open only by a handle with `FILE_SHARE_DELETE`
  can be renamed and unlinked.

**Row 2: `file_exists` of a directory.**
- Change: on Windows, when `file_exists`'s open answers -13 and `_win_is_dir(path)` is 1, answer 1, as Linux does.
  This is `_win_open_eacces`'s shape, and it keeps Linux's meaning of the other -13 answers (a name the program may not
  open reads as absent).
- Or keep 0 (today), and say in `docs/stdlib-reference.md` that a directory reads as absent on Windows.

## Consumer-side workaround

Close every descriptor of a file before renaming or unlinking it. bhava renames and unlinks no open file (its store,
planned for its M9, opens each database once), so it needs no stand-in; P8 pins the answers above on all three
targets. A caller that asks about a directory calls `is_dir` (`lib/fs.cyr`, `lib/fs_win.cyr`), alone or beside
`file_exists`, as cbt does.
