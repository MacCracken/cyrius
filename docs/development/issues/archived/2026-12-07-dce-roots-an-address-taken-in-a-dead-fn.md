# `CYRIUS_DCE=1` keeps a fn whose address is taken only inside a dead fn — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane dce, wave 1; commit `027b2aeaa`, with `15283527c` and `5b8563d0d` met in its unit. An `&f` now reaches `f` from the innermost fn whose body holds it, as a call does. A closure literal, a dyn's vtable fill and an async fn's Future work the same way, and an address load outside every fn is a root. The filed repro now builds `noaddr` / `addr` / `closure` to 4,520 / 4,520 / 4,520 B, with `big_fn` dead in all three; 6.7.20 built `addr` to 12,712 B and kept `big_fn`. The `addr` note lists `big_fn` dead on aarch64 ELF, PE, x86 Mach-O and arm64 Mach-O. For the dyn case the issue flagged, a vtable method is now kept when a live site forms the dyn. The reachable-undefined verdict judges a call by the same innermost fn (`15283527c`), and a `shared;` object's exports, which a host enters through `.dynsym`, are roots (`5b8563d0d`). The consumer-side workaround (a closure in place of `&f`) is no longer needed. No decision was needed: it is a fix to what the source says. Rows: tests/gates/codegen/dce_address_taken_host.sh R1 (the filed repro), R2 (the note on four targets), R3 S1 – S7 (soundness on x86 W^X, CYRIUS_WX=0, aarch64 and PE), R4 (33,001 fns) and R5 (the verdict); the every-type-3-a-root and first-match-host mutations turn them RED. Also tests/gates/codegen/dce_shared_exports_rooted.sh E1 – E2. CHANGELOG [6.7.21] § Dead-code elimination, DC-1 – DC-3)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07, with
[`repros/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh`](../repros/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh).
**Placement:** 6.7.21 — the DCE and runtime repairs (dce lane, wave 1, unit X1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (size and performance lens).
**Severity:** Low — no wrong code; a size cost. In the repro, about 9.6 KB of code that no live path can reach stays
in the binary, which is 12,664 B instead of 4,472 B.
**Affects:** cyrius 6.7.18 (the repro), x86_64 and aarch64 ELF. Earlier releases not checked.

## Summary

DCE seeds every type-3 fixup target (`&f`) as a root, wherever the `&f` sits. So `&f` inside a fn that DCE removes
still keeps `f`, and everything `f` calls. A `&f` that never runs cannot create a pointer to `f`, so `f` is dead too.

A closure that calls `f` does not have the problem: DCE follows its call only from a live host.

## Reproduction

```sh
sh docs/development/issues/repros/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh
```

`big_fn` is about 9.6 KB of code. Only `dead_setter` refers to it, and nothing calls `dead_setter`.

**Actual** (cyrius 6.7.18, x86_64 Linux, `CYRIUS_DCE=1`):

```
noaddr     4472 B   big_fn dead: 1
addr      12664 B   big_fn dead: 0
closure    4472 B   big_fn dead: 1
```

In `addr`, `dead_setter` takes `&big_fn`. The note lists only `dead_setter` as dead (68 B). `big_fn` stays. On
`--aarch64` the verbose note is the same: `addr` lists only `dead_setter` dead.

**Expected:** `addr` builds to the same 4,472 B as `noaddr`, with `big_fn` dead.

## Root cause

`src/backend/x86/fixup.cyr:729-745` ("Type-3 address-of fixups are still roots") marks every type-3 target live
before the call-graph walk, with no host check. The comment at `fixup.cyr:606-613` gives the reason: "function pointers
can dispatch indirectly in ways the static fixup graph doesn't capture". `src/backend/aarch64/fixup.cyr:405-418` does
the same.

Type-2 fixups (calls) already take the host into account: a call inside a fn is an edge from that fn, and only a call
outside every fn is a root.

## Proposed fix

Classify type-3 fixups by host, as type-2 fixups are. An `&f` inside fn `H` is an edge `H -> f`. An `&f` outside every
fn (top-level code, a global's static initializer) stays a root. Indirect dispatch needs the pointer value, and the
value exists only once the `&f` has run.

Cases to check before changing the rule (speculation, not verified): a `dyn` vtable is filled where the dyn is formed
(`docs/guides/cyrius-guide.md:3909-3911` says a vtable method "is address-taken, as `&f` makes a fn, so dead-code
elimination keeps it"); a `#naked` ISR kept by `dce_reachable`; an `asm` block that names a fn. Each of these is either
in a live host or needs to stay a root.

## Consumer-side workaround

Publish the fn as a closure in place of `&f`. sakshi 2.6.1 does this for its chrome trace writer
(`sakshi_output_chrome_trace` in sakshi's `src/output.cyr`): `_sk_chrome_writer = |ts, level, name, name_len, kv|
_sk_chrome_write(ts, level, name, name_len, kv);`. A program that never opens a trace dropped about 4 KB: the sakshi
smoke went from 42,112 B to 38,016 B under `CYRIUS_DCE=1` (x86_64). The closure costs one extra call per use.
