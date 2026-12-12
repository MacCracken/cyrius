# Windows exec / spawn joins the arguments with spaces and quotes none: `exec_env([prog, "a b"])` reaches the child as 3 arguments, `exec_env([prog, ""])` as 1 — open, needs the user's decision — RESOLVED

> ✅ **RESOLVED in v6.7.19** (lane wsproc, commits `ad1bd7108` and `008f67899`, review fixes `627ac97ba`, `f2ab7af8b` and `b22820681`; a12, the agent default taken at integration, 2026-12-11. This was not a user decision, though the filing asked for one; the CHANGELOG head lists a12 among the defaults the user can turn). The filed repro now exits 22 under wine, as on Linux; it exited 31: `"a b"` arrived as 2 arguments and `""` as none. Every Windows argv verb now builds its command line through one shared builder, lib/syscalls_windows.cyr's `_win_argv_wline`: the exec_* vec verbs and their `_str` forms, `run` / `run_capture` / `spawn`, and `async_spawn_process` / `async_run_process`. It writes each element by the CommandLineToArgvW rules. An element that is non-empty with no space, tab, LF, VT or `"` goes as is. Any other is quoted, with each `"` escaped and a backslash run before a quote or before the closing quote doubled. Element 0 is quoted when it holds whitespace and is never escaped. Refused by name, with nothing run (-1 / `Err(1)`): a program path holding `"`, a line past 32,767 characters, and (`b22820681`) a line the heap cannot hold. A refused or unallocated line no longer reaches CreateProcessW, which faulted on it. As the filing warned, an already-quoted element now arrives with its quotes. deadline_ends_grandchild.tcyr's Windows arms, which handed cmd.exe a `"`-holding element, were rewritten. The `cmd /s /c` shell-line verbs keep their quoting. Met beside it (`008f67899`): every Windows command line (argv verbs, `cmd /s /c` lines, cbt's `cyrius run` arguments) now writes well-formed UTF-8 as its characters, where each byte was widened alone (`café` arrived as `cafÃ©`). cbt's own copy of the quoting rules is the shared builder now. The filing's row is tests/tcyr/crossos/exec_argv_element_one_argument.tcyr. Its 29 shapes include the filing's `"a b"`, `""`, a quote and trailing backslashes, plus UTF-8 elements. It checks the exact line, argument 0 (with a plant at the unquoted prefix), a 32,767-character line, the refusals on every verb and the out-of-memory naming: 135 / 135 under wine and on cass, and 79 / 79 on x86_64, pi, ecb and ach. The space-join mutant fails 63 under wine and 62 on cass. Not shipped by this lane; both shipped by wave 2d's wenv lane: the Windows fence the agree lane put on argv_past_last_argument.tcyr's P3 row (an empty last argument, which V2 / V3 here already pin reaching a Windows child) came off (V2-4, under a10 and a12), and a non-ASCII environment value round-trips (V2-2, a13). CHANGELOG [6.7.19])

**Status:** ✅ **RESOLVED in v6.7.19** (see the banner). Was: 🟡 **OPEN** — verified on the 6.7.19 tidy lane (branch l6719-tidy, cut from 5732d8515), 2026-12-11.
**Placement:** 6.7.19 — found by the 6.7.19 tidy review; every find stays in this release, integration assigns its
unit — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 tidy lane (met while writing argv rows beside 6.7.19's a8).
**Severity:** **Medium: a silent wrong value.** An argument holding a space arrives split, and an empty argument
vanishes, so the child computes on different arguments than on Linux / macOS.
**Affects:** `lib/process_win.cyr` `_win_wcmdline_vec` / `_win_wcmdline3` (documented "space-joined"), and through them
every Windows `exec_vec` / `exec_capture` / `exec_env` / `*_str` / spawn caller.
**Decision needed (the user's):** quoting each argument by CommandLineToArgvW's rules changes what a caller's
already-quoted argument reaches the child as (`"\"a b\""` would arrive with its quotes).

## Repro

At a cyrius checkout's root, `p.cyr`:

```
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
if (getenv("WQ_CHILD") != 0) { sys_exit(argc()); }
var e = vec_new();
vec_push(e, "WQ_CHILD=1");
var a = vec_new();
vec_push(a, argv(0));
vec_push(a, "a b");
var r1 = exec_env(a, e);
var b = vec_new();
vec_push(b, argv(0));
vec_push(b, "");
var r2 = exec_env(b, e);
sys_exit(r1 * 10 + r2);
```

- Linux: `cat p.cyr | build/cycc > p && chmod +x p && ./p` exits **22** (the child sees argc 2 both times).
- PE: `cat p.cyr | CYRIUS_TARGET_WIN=1 build/cycc_win_cross > p.exe`, then `wine ./p.exe` (a private WINEPREFIX)
  exits **31**: argc 3 for `"a b"`, argc 1 for `""`. Measured 2026-12-11 on the tidy lane.

**Row:** a `tests/tcyr/crossos/` row whose child reports its argc and each argument back — `"a b"`, `""`, an argument
with a quote and one with trailing backslashes arrive as given (the decided shape) — on wine and cass.
