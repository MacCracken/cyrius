# `CYRIUS_DCE=1` refuses a good program: a removed fn's switch table is read as lying in the live fn before it — RESOLVED

> ✅ **RESOLVED in v6.8.1** (the integration). `wp_compact` (src/common/ir.cyr) drops a record whose bytes were removed, in the
> switch-table registry and in the jump-source one above it, which was re-based the same way; `_fx_dce_compact`
> (src/backend/x86/fixup.cyr) gives the audit's walk the new count. Rows: tests/gates/codegen/dce_eliminates.sh axis 11 (the
> filed program verbatim, a live switch behind the dead one, two dead ones around a live one), 2 mutants. abaco's own programs
> were not built here. CHANGELOG [6.8.1]

**Status:** ✅ **RESOLVED in v6.8.1** (see the banner). Was: 🟡 **OPEN** — the cause is found and a repair was tried on a copy of
6.7.24; nothing is changed here.
**Placement:** 6.8.1 — taken by the release's integration on the day it was filed.
**Discovered:** 2026-12-23, by abaco's move to 6.7.24.
**Severity:** Medium. It fails closed: no wrong image is written. But a program that has the shape cannot be built with
`CYRIUS_DCE=1` at all, and whether it has depends on the layout of its dead code.
**Affects:** cycc 6.7.20 to 6.7.24 and 6.8.0, x86_64 ELF. aarch64 declines the compaction and is not affected.

## Summary

```
error: dead-code elimination corrupted 1 live function body/bodies; refusing to emit
```

No body is corrupted. The audit after the compaction walks each live fn and steps over the switch tables recorded inside it
(6.7.20). The record of a table that went away with its dead fn is still in the registry, at an address inside a live fn. The walk
passes that address without landing on it and answers "out of step".

In abaco it is the four fuzz programs and one of three bench programs; the smoke program and the other two benches build. The fn
reported there is 92 bytes long, and all of them decode.

## Reproduction

[`repros/2026-12-23-dce-refuses-a-live-fn-after-a-dead-jump-table.sh`](../repros/2026-12-23-dce-refuses-a-live-fn-after-a-dead-jump-table.sh),
27 lines of Cyrius with no include. 6.7.18 and 6.7.19 build it; 6.7.20, 6.7.21, 6.7.22, 6.7.23 and 6.7.24 refuse it.

## Root cause

`src/common/ir.cyr`, the end of `wp_compact`, re-bases the switch-table registry:

```
S64(_wpsw_base + rs * 16, sc - _wp_shift(S, sc));
```

For an `sc` strictly inside a removed run, `_wp_shift` takes off the whole run, so the record moves to `run start − (run end − sc)`:
back into whatever stands before the dead fn. The comment on `_wp_inside`, just above, says that such a position "has no image after
compaction" and has to be voided. This loop does not ask it.

Through 6.7.19 nothing read the registry after the compaction. From 6.7.20 `DECODE_WALK_OK` does, by way of `_dw_begin`, and so does
`_fx_audit_live`.

## Proposed fix

Drop the records that lie inside a removed run, and give the walk the new count:

```
    var rs = 0;
    var rk = 0;
    while (rs < _wpsw_n) {
        var sc = L64(_wpsw_base + rs * 16);
        if (_wp_inside(S, sc) == 0) {
            S64(_wpsw_base + rk * 16 + 8, L64(_wpsw_base + rs * 16 + 8));
            S64(_wpsw_base + rk * 16, sc - _wp_shift(S, sc));
            rk = rk + 1;
        }
        rs = rs + 1;
    }
    _wpsw_n = rk;
    _dw_tn = rk;
```

Tried on a copy: the repro builds and exits 0, and abaco's program builds and prints what it prints without DCE. Not run: the
self-host, the corpus, check.sh, any other target. `_dw_tn` is the x86 decoder's, so where `ir.cyr` is compiled without it the last
line belongs in `_fx_dce_compact`. The `_wpjs` loop above re-bases jump sites in the same way and was not looked at.

## Consumer-side workaround

abaco builds the programs that have the shape with `CYRIUS_DCE=0`.
