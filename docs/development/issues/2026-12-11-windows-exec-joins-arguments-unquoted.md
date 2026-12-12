# Windows exec / spawn joins the arguments with spaces and quotes none: `exec_env([prog, "a b"])` reaches the child as 3 arguments, `exec_env([prog, ""])` as 1 — open, needs the user's decision

**Status:** 🟡 **OPEN** — verified on the 6.7.19 tidy lane (branch l6719-tidy, cut from 5732d8515), 2026-12-11.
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
