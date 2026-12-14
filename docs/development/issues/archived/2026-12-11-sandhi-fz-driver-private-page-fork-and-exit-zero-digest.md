# sandhi's own `fuzz/fz_driver.cyr` still forks with a private `alloc(16)` page when MAP_SHARED is refused (cx: `digest 0`, a failing case named `case -1`), prints a digest for a run a case ended with exit 0, and does not compile for agnos — open (fold repo) — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane refold, wave 1; commits `605c5d7d8`, `3287cfd01`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The folded stdlibs refolded)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — verified 2026-12-11 against sandhi 1.14.8 (d5801b6), with cyrius probes on the 6.7.19 tidy
lane (branch l6719-tidy).
**Placement:** 6.7.20 — repair release 2 (refold lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 tidy review (cyrius's copy was fixed on the tidy lane; sandhi's was not).
**Severity:** **Low: silent wrong values** in sandhi's fuzz tooling: on cx every run prints `digest 0` (so a
`--poison=ab` differential cannot differ there) and a failing case is named `case -1`; on every target a case that
exits 0 ends the run as `<n> cases, digest 0`, exit 0 (a PASS with the rest of the cases never run).
**Affects:** `~/Repos/sandhi/fuzz/fz_driver.cyr` (sandhi's test tooling; never vendored into cyrius's `lib/` — a
refold copies `lib/sandhi.cyr` only). Fix in sandhi's source, then a sandhi PATCH release. cyrius's `fuzz/fz_driver.cyr`
is the fix to port: 116741056 (a record file both processes hold, else the cases run in-process; fork only when the
record reaches the parent), 5b0de6167 (`_fz_wait`'s agnos arm, the peer's W* helpers), 83307c726 (the record's
read-back checked: a short read names no case), b45bae70b (the record reads case n only after the last case; a child
that exits 0 short of it is a FAIL; the child's record writes checked) — and the gate
`tests/gates/toolchain/fuzz_driver_record_without_shared_page.sh` (14 rows) is the acceptance.

## The defects (sandhi 1.14.8, fuzz/fz_driver.cyr)

```
201    _fz_shared = cyr_mmap(0, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, 0 - 1, 0);
202    if (_fz_shared <= 0) { _fz_shared = alloc(16); }
...
205    var pid = sys_fork();
...
215        sys_waitpid(pid, &st, 0);
...
236    _fz_dig = load64(_fz_shared + 8);
```

1. A refused shared mapping falls back to a private page and still forks: the child's record is its own copy.
2. Status 0 is taken as "every case ran": `_fz_all` stores the digest only after the last case, so a case that exits 0
   leaves the pre-fork digest (0) to be printed.
3. The POSIX three-argument `sys_waitpid` on every target; agnos's takes the pid alone.

## Repro

From a cyrius checkout's root (6.7.19 tidy lane or later), with sandhi's driver copied to `<d>/fz_driver.cyr` and
`CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1`: each probe is the head

```
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/mmap.cyr"
include "lib/fnptr.cyr"
include "<d>/fz_driver.cyr"
```

followed by one case fn and `var _ec = fz_run("<name>", <n>, &_c); sys_exit(_ec);`:

- `dig`, 50 cases, `fz_mix(fz_below(1000) + k)`: native `dig: 50 cases, digest -2679072390663680549`; cx (`cat dig.cyr
  | build/cycc_cx > dig.cyx`, `build/cxvm < dig.cyx`) `dig: 50 cases, digest 0`.
- `probe`, 10 cases, case 5 `sys_exit(3)`: native `probe: FAIL case 5 seed 387317420 (exit 3); rerun it alone with
  FZ_CASE=5`; cx `probe: FAIL case -1 seed 1640572038 (exit 3); rerun it alone with FZ_CASE=-1`.
- `early`, 10 cases, case 4 `sys_exit(0)`: native and cx `early: 10 cases, digest 0`, rc 0.
- `CYRIUS_TARGET_AGNOS=1 build/cycc < dig.cyr`: `error:<d>/fz_driver.cyr:215: 'sys_waitpid' expects 1 argument, got 3`.

All measured 2026-12-11. cyrius's driver at b45bae70b gives native's digest and `FAIL case 5` on cx, `early: FAIL case
4 seed 2027848955 (exit 0 before the last case, or a write of its record failed); rerun it alone with FZ_CASE=4` (rc 1)
natively and on cx, and compiles for agnos.

**Row:** sandhi's driver passes cyrius's `fuzz_driver_record_without_shared_page.sh` rows (D1-D2, F1-F2, P1-P2, K1, R1,
E1, W1, A1) with its own harnesses.
