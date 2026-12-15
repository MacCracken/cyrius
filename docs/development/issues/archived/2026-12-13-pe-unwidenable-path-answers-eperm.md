# A path the PE routes cannot widen answers -1 (EPERM) on Windows for every path call, natively and on a Windows host's cxvm — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane pe, wave 1; commits `4131b76e3`, `722e0d0e3`, `652ce59c4`, `be5395bc3`, `a368cfc4b`: the filed cx repro exits 0 on a Windows host's cxvm under wine and on cass. It exited 15 there: mkdir, access, unlink and open of `\xff\xfe` each answered -1. Linux's cxvm still exits 16, because Linux makes the name. D4 (the user, 2026-12-14: "Darwin's answers") is applied where the widen fails, so native PE programs and a Windows host's cxvm read the same value: a lookup of a name that is not valid UTF-8 answers -2, a create -84, and a path whose full form passes 32,767 UTF-16 units -36, for every path wrapper the issue names. The lane's named readings inside D4: a raw route on `""` answers -2; when both names are refused, a rename answers for its old name and a link for its target; and a relative link target past the limit, resolved against the link's directory, answers -36 without the call. With it, a11 (the agent's default): the native `sys_access` answers the errno, -2 for a missing name and -13 for a refused one, and cxvm's priming widen is gone. Rows: tests/tcyr/crossos/path_failure_errno.tcyr's 45-row group "a name Windows cannot store" (every target, native and cx) and its 23 native-Windows raw-route rows; tests/fixtures/cx_host_dispatch.cyr rows 20 and 24 (tests/gates/codegen/cx_host_dispatch.sh, MU22); the access rows of pe_open_failure_errno.tcyr and pe_path_utf8_long.tcyr; tests/gates/platform/pe_reroute_failure_errno.sh's floors, 139 natively and 165 under wine, and its three mutants. CHANGELOG [6.7.21] § PE — path errno by kind (D4), a held-open file renamed and unlinked, `sys_access` follows the link (D5))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-13 by the 6.7.20 w4cx lane (wine, cass) and its review (wine, cass;
re-measured by the w4cx fix step under wine).
**Placement:** 6.7.21 — repair release 3 (pe lane, wave 1, unit W1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Decision (user, 2026-12-14, at the 6.7.21 open):** D4 — Darwin's answers.
**Discovered:** the 6.7.20 w4cx lane's a14 sweep (every host-served call on Windows), recorded under its "Blocked".
**Severity:** Low — a silent wrong value: a guest (or a native PE program) branching on the errno reads EPERM
("not permitted") for a name Windows cannot represent, where Linux answers -2 for a lookup of a missing name,
-36 past PATH_MAX, and MAKES an invalid-UTF-8 name; Darwin answers lookups -2 and creates -84 (EILSEQ). A caller
testing `< 0` behaves the same.
**Needs:** the user's decision — which errno a Windows host answers for a name it cannot represent is a value
choice that changes what a program computes beyond 6.7.20's decided answers (a14 decided access's map for the
codes Windows reports; the PE routes make NO Win32 call for these paths and answer a bare -1).
**Affects:** the PE path routes in `src/backend/x86/emit.cyr` (the UTF-8 -> UTF-16 widen and the `\\?\` long
form, which refuse invalid UTF-8 and a full form past 32,767 units with -1 before any Win32 call), so every
`lib/syscalls_windows.cyr` / `lib/io.cyr` path wrapper on Windows — `sys_open` / `file_open`, `sys_mkdir` /
`xmkdir`, `sys_rmdir` / `xrmdir`, `sys_unlink` / `xunlink`, `sys_truncate`, `sys_rename` / `file_rename`,
`xsymlink` — and, through them, a Windows host's cxvm (`_cx_host_call`). cxvm's `access` arm answers the code
the widen reported (invalid UTF-8: ERROR_NO_UNICODE_TRANSLATION, no row, -1; a full form past 32,767 units: -2
on real Windows, which reports ERROR_INVALID_NAME, -1 under wine, which reports none).

## Reproduction

A cx guest (`./build/cycc_cx < p.cyr > p.cyx`), run on each host's cxvm from an empty directory:

```cyrius
var b[8];
store8(&b, 255);
store8(&b + 1, 254);
store8(&b + 2, 0);
var m = syscall(83, &b, 448);     # mkdir
var a = syscall(21, &b, 0);       # access
var u = syscall(87, &b);          # unlink
var o = syscall(2, &b, 0, 0);     # open
var r = syscall(84, &b);          # rmdir
var code = 0;
if (m == 0 - 1) { code = code | 1; }
if (a == 0 - 1) { code = code | 2; }
if (u == 0 - 1) { code = code | 4; }
if (o == 0 - 1) { code = code | 8; }
if (m == 0) { code = code | 16; }
syscall(60, code);
```

```sh
./build/cxvm < p.cyx; echo $?          # x86_64 Linux cxvm: 16 (mkdir MAKES the name; rmdir removes it)
wine cxvm.exe < p.cyx; echo $?         # PE cxvm (private WINEPREFIX, 6.7.20 w4cx tree): 15 — mkdir, access,
                                       # unlink and open of the name each -1
```

Measured by the lane: mkdir of that name — wine -1, x86 Linux 0, ecb -84 (EILSEQ); on cass access / unlink /
rmdir / truncate / rename of it each -1. A relative path whose full form passes 32,767 UTF-16 units: x86 Linux
-36 (ENAMETOOLONG) for open and access; Windows open -1 (no call made), access -2 on cass / -1 under wine
(tests/fixtures/cx_host_dispatch.cyr row 20 pins those values today). Natively on Windows the PE wrappers answer
the same -1 for both shapes.

## Notes for the repair

- Candidates (the user's choice): Linux's answers by shape (a lookup of an invalid name -2, a create -84 or
  -22, past the long form -36), Darwin's (-84 for every create, -2 for a lookup), or one errno for "Windows
  cannot represent this name" (-84 EILSEQ, -36 for the long form).
- The answer belongs where the widen fails (the routes' -1 before any Win32 call), so native PE programs and a
  Windows host's cxvm read the same value; cxvm's access arm already primes GetLastError for this case.
- Rows: path_failure_errno.tcyr (native and cx) and cx_host_dispatch row 20's long-path half.
