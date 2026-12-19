# `_keccak_f1600` computes its rho-pi walk with two divides per step — open (performance) — RESOLVED

> ✅ **RESOLVED in v6.7.22** (lane algo, wave 1; AO-2, commit `9c1c7edb6`. `_keccak_f1600` writes its 24 rho-pi steps out with their constants: the filed block, each lane and rotation checked against the definition. SHAKE-256 over 4 KB takes 156.6 µs where it took 291.7 (1.86x) and SHAKE-128 124.2 where it took 221.3 (1.78x); x86_64, interleaved, min of 7, load 7 on 16 cores. Digests are identical and it stays constant-time. `_keccak_f1600(state)` and `_keccak_absorb`'s parameters are unchanged, so sigil, which calls both by name, needs no change. The filing's optional second step, building the round constants once for another 3 %, is not taken: it would need a race-free first use, so they stay on the stack. No user decision was needed. Rows: `tests/tcyr/crypto/keccak.tcyr` chains a digest over every message length 0 – 400 at both rates (one wrong rotation fails 7 of its 9), and `benches/bench_keccak.bcyr` holds each row to its digest and exits 1 on a wrong one. CHANGELOG [6.7.22])

**Status:** ✅ **RESOLVED in v6.7.22** (see the banner). Was: 🟡 **OPEN** — a patch is below; measured 1.65x faster.
**Placement:** 6.7.22 — the stdlib pass P4 (picked at the open, 2026-12-18; wave 1, lane algo, unit U1) — never 7.x.
**Discovered:** 2026-12-10, by sigil 3.14.1's audit (finding MLDSA-8).
**Severity:** Low. Performance only.
**Affects:** cyrius ≤ 6.7.18 (`lib/keccak.cyr`), so SHAKE-128 / SHAKE-256 and everything on them: most of sigil's ML-DSA-65
time is this function.

## Summary

The rho-pi step walks the 24-lane cycle by computing each lane and each rotation as it goes:
`newY = (2 * cx + 3 * cy) % 5` and `offset_t = ((t + 1) * (t + 2) / 2) % 64`, 24 times a round, 24 rounds a permutation. The
values are the same every time. The round constants are stored into a 192-byte local on every call as well.

Measured with cyrius 6.7.18 on the development host (x86_64, best of 60 runs of 200 permutations):

| `_keccak_f1600` | per permutation |
|---|---|
| 6.7.18 | 8.14 µs |
| rho-pi written out | 4.92 µs (−40%) |
| and the round constants built once | 4.77 µs (−41%) |

## Proposed fix

Write the 24 steps out with their constants, in place of the `while (t < 24)` loop and its `cx` / `cy`:

```
        # ── RHO + PI ── the 24-step cycle walk written out: lane and rotation are constants.
        var cur = load64(state + 8);
        var tmp = 0;
        tmp = load64(state + 80); store64(state + 80, (cur << 1) | (cur >> 63)); cur = tmp;
        tmp = load64(state + 56); store64(state + 56, (cur << 3) | (cur >> 61)); cur = tmp;
        tmp = load64(state + 88); store64(state + 88, (cur << 6) | (cur >> 58)); cur = tmp;
        tmp = load64(state + 136); store64(state + 136, (cur << 10) | (cur >> 54)); cur = tmp;
        tmp = load64(state + 144); store64(state + 144, (cur << 15) | (cur >> 49)); cur = tmp;
        tmp = load64(state + 24); store64(state + 24, (cur << 21) | (cur >> 43)); cur = tmp;
        tmp = load64(state + 40); store64(state + 40, (cur << 28) | (cur >> 36)); cur = tmp;
        tmp = load64(state + 128); store64(state + 128, (cur << 36) | (cur >> 28)); cur = tmp;
        tmp = load64(state + 64); store64(state + 64, (cur << 45) | (cur >> 19)); cur = tmp;
        tmp = load64(state + 168); store64(state + 168, (cur << 55) | (cur >> 9)); cur = tmp;
        tmp = load64(state + 192); store64(state + 192, (cur << 2) | (cur >> 62)); cur = tmp;
        tmp = load64(state + 32); store64(state + 32, (cur << 14) | (cur >> 50)); cur = tmp;
        tmp = load64(state + 120); store64(state + 120, (cur << 27) | (cur >> 37)); cur = tmp;
        tmp = load64(state + 184); store64(state + 184, (cur << 41) | (cur >> 23)); cur = tmp;
        tmp = load64(state + 152); store64(state + 152, (cur << 56) | (cur >> 8)); cur = tmp;
        tmp = load64(state + 104); store64(state + 104, (cur << 8) | (cur >> 56)); cur = tmp;
        tmp = load64(state + 96); store64(state + 96, (cur << 25) | (cur >> 39)); cur = tmp;
        tmp = load64(state + 16); store64(state + 16, (cur << 43) | (cur >> 21)); cur = tmp;
        tmp = load64(state + 160); store64(state + 160, (cur << 62) | (cur >> 2)); cur = tmp;
        tmp = load64(state + 112); store64(state + 112, (cur << 18) | (cur >> 46)); cur = tmp;
        tmp = load64(state + 176); store64(state + 176, (cur << 39) | (cur >> 25)); cur = tmp;
        tmp = load64(state + 72); store64(state + 72, (cur << 61) | (cur >> 3)); cur = tmp;
        tmp = load64(state + 48); store64(state + 48, (cur << 20) | (cur >> 44)); cur = tmp;
        tmp = load64(state + 8); store64(state + 8, (cur << 44) | (cur >> 20)); cur = tmp;
```

`tests/tcyr/crypto/keccak.tcyr` passes with it (7 of 7). It stays constant-time: no lane or rotation depends on the state.
Building the round constants once is worth another 3%, and then needs a race-free first use.

## Consumer-side workaround

None; sigil does not carry its own Keccak.
