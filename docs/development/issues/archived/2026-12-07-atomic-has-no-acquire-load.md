# `lib/atomic.cyr` has no acquire load: `atomic_load` is a plain `ldr` on aarch64 — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane rt, wave 1; commits `f47e6cff8`, `9fa34939f`, `1948ae208`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § Runtime — regression pipes on Windows, the agnos arena, fdlopen warnings, acquire loads, f64_parse exponents)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07 (`--aarch64` build, disassembled).
**Placement:** 6.7.20 — repair release 2 (rt lane, wave 1, unit R3; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit.
**Severity:** Low. A missing primitive, not a wrong one: `lib/atomic.cyr:17-19` says `atomic_load` /
`atomic_store` are atomicity-only. The workaround is a full `dmb ish` through an out-of-line call
after every such read.
**Affects:** cyrius 6.7.18 `lib/atomic.cyr`, every aarch64 target (`atomic_load` has no per-arch arm).
x86_64 is not affected: under TSO a plain load already has acquire semantics.

## Summary

A reader that checks a published flag and then reads the data behind it needs the second load ordered
after the first. On aarch64 that is a load-acquire (`ldar`) on the flag, or a barrier between the
loads. `lib/atomic.cyr` offers `atomic_load` (a plain `ldr`), `atomic_store` (a plain `str`),
`atomic_cas` / `atomic_fetch_add` (`ldaxr` / `stlxr`) and `atomic_fence` (`dmb ish`). There is no
acquire load or release store, so every reader pays a full `dmb ish` or goes unordered.

In-tree code already pays the fence: `lib/tls_native_hs12.cyr:2358-2362` ("Acquire half") and the
`lib/freelist.cyr:143-153` release side both use `atomic_fence()` under `#ifdef CYRIUS_ARCH_AARCH64`.

## Reproduction

`repros/2026-12-07-atomic-has-no-acquire-load.sh` builds this probe with `--aarch64` and greps the
disassembly:

```
include "lib/atomic.cyr"
var payload = 0;
var flag = 0;
fn writer(): i64 { atomic_store(&payload, 42); atomic_fence(); atomic_store(&flag, 1); return 0; }
fn reader(): i64 {
    if (atomic_load(&flag) == 0) { return 0 - 1; }
    return atomic_load(&payload);
}
```

What `aarch64-linux-gnu-objdump -d` shows for each `lib/atomic.cyr` fn (cyrius 6.7.18; the binary is
stripped, and the fns sit in source order):

| fn | entry | memory instructions |
|----|-------|---------------------|
| `atomic_load` | `0x4000b4` | `4000d0: f9400000  ldr x0, [x0]` |
| `atomic_store` | `0x4000e4` | `400110: f9000020  str x0, [x1]` |
| `atomic_cas` | `0x40012c` | `ldaxr x4, [x0]` / `stlxr w5, x2, [x0]` / `clrex` |
| `atomic_fetch_add` | `0x40019c` | `ldaxr x3, [x0]` / `stlxr w5, x4, [x0]` |
| `atomic_fence` | `0x4001f0` | `400204: d5033bbf  dmb ish` |

`reader` calls `atomic_load` twice (`4002b0: bl 0x4000b4` for the flag, `4002fc: bl 0x4000b4` for the
payload) with no barrier between. The script ends `ldar / stlr present: 0`.

No stress run is offered. qemu-user on an x86_64 host does not show aarch64 weak ordering: CHANGELOG
[6.5.39] ("lazy-init publishes had no release fence on aarch64") saw 0 bad runs in 150 for a
known-broken mutant there. That entry fixed the release side of three publish sites and noted the
binary carried zero `ldar`; it did not add an acquire load. This was not run on aarch64 hardware. No
reordering was observed; the gap is the missing instruction.

`docs/development/issues/archived/2026-10-01-typed-array-globals-not-padded-aarch64-atomics-sigbus.md:25`
describes `atomic_load` / `atomic_store` as `ldar` / `stlr`. On 6.7.18 they are `ldr` / `str`.

## Root cause

`lib/atomic.cyr:64-66`: `atomic_load` is `return load64(ptr);` on every arch. `lib/atomic.cyr:69-72`:
`atomic_store` is `store64(ptr, val)`. The header (`:17-19`) documents both as atomicity-only.

## Proposed fix

Add two fns to `lib/atomic.cyr`:

- `atomic_load_acquire(ptr)`: aarch64 `ldar x0, [x0]` (`0xC8DFFC00`); x86_64 and cx the plain
  `load64`, as `atomic_load` is today.
- `atomic_store_release(ptr, val)`: aarch64 `stlr x1, [x0]` (`0xC89FFC01`); x86_64 and cx the plain
  `store64`.

Both encodings were checked with `aarch64-linux-gnu-objdump -b binary -m aarch64`. With them, the two
in-tree fenced halves above could drop their `dmb ish`.

The other option is to make `atomic_load` / `atomic_store` themselves `ldar` / `stlr` on aarch64. That
matches what the archived filing above assumed, but it changes the cost of every existing caller.

## Consumer-side workaround

The in-tree pattern: `atomic_load`, then `#ifdef CYRIUS_ARCH_AARCH64 atomic_fence(); #endif`.

sakshi has not taken it. `_sk_clock_install` (sakshi `src/clock.cyr:469`) stores the calibration
offset, calls `atomic_fence()`, then stores the scale. `_sk_ticks_to_ns` (`src/clock.cyr:635`) loads the
scale and then the offset. On aarch64 a reader on another core can see the new scale with the old
offset (0) at the instant the first calibration is published, so one timestamp can be off. sakshi
documents that window (`src/clock.cyr:460-468`) rather than put a `dmb ish` on every timestamp read,
and tells callers to run `sakshi_clock_init` before starting threads. An `ldar` on the scale would
close the window at the cost of a plain load.
