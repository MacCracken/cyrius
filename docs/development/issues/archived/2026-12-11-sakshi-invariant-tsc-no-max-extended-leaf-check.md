# sakshi `_sk_cpuid_invariant_tsc` reads CPUID 0x80000007 without checking the maximum extended leaf — under a capped `xlevel` it answers from another leaf — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane refold, wave 1; commits `632fcc94e`, `4a19b65bb`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The folded stdlibs refolded)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN**, met on the 6.7.19 simd lane (branch l6719-simd, cut from 9bbe2b32f), 2026-12-11, in the
CPUID grep for issues/archived/2026-11-19-simd-has-avx2-skips-the-os-check.md; confirmed by the lane's review and reproduced
below. Present in sakshi's source at its latest tag (2.7.0, `src/clock.cyr:106`) and in the vendored
`lib/sakshi.cyr:249`.
**Placement:** 6.7.20 — repair release 2 (refold lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 simd lane (unit V2's "Blocked" line).
**Severity:** **Low: a silent wrong value.** Where CPUID.80000000h:EAX < 0x80000007 the answer is a bit of another
leaf, so sakshi's clock init either trusts a TSC that is not invariant (timestamps drift with frequency changes) or
panics "invariant TSC absent" on a part that has one.
**Affects:** x86_64 programs that initialise sakshi's clock (`lib/sakshi.cyr:492`'s check); aarch64 / cx do not run
the probe.
**Why it is not fixed in the lane:** a fold. The fix lands at sakshi's source, a sakshi patch release, then a
byte-identical re-vendor of `lib/sakshi.cyr`.

## Summary

`_sk_cpuid_invariant_tsc` runs `mov eax, 0x80000007; cpuid; shr rdx, 8; and rdx, 1` and never reads
CPUID.80000000h:EAX. A leaf above the maximum returns another leaf's data (on Intel, the highest BASIC leaf's), so
under a VM `xlevel` cap EDX bit 8 is a foreign bit. With the maximum basic leaf at 1 it is leaf 1's EDX bit 8 (CX8),
which every x86-64 CPU sets — so the answer is 1 whatever the TSC is.

Same root-cause class as 2026-11-19 (a CPUID leaf above the maximum returns another leaf's data), fixed for
`lib/simd.cyr` at 6.7.19.

## Repro

From the repo root (any 6.7.x tree), x86_64 Linux with qemu-x86_64:

```cyrius
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/sakshi.cyr"
fn go(): i64 { println_int(_sk_cpuid_invariant_tsc()); return 0; }
var r = go();
syscall(SYS_EXIT, r);
```

```sh
cat repro.cyr | ./build/cycc > /tmp/sk && chmod +x /tmp/sk
qemu-x86_64 -cpu max,vendor=GenuineIntel /tmp/sk                                   # 0 — TCG has no invariant TSC
qemu-x86_64 -cpu max,vendor=GenuineIntel,level=1,xlevel=0x80000001 /tmp/sk         # 1 — leaf 1's CX8 bit
qemu-x86_64 -cpu Haswell,level=1,xlevel=0x80000004 /tmp/sk                         # 1
```

Measured 2026-12-11 on the lane tree: 0, 1, 1 (natively 1 on an invariant-TSC host). The same CPU answers 0 or 1
depending only on the extended-leaf cap.

## Acceptance

sakshi reads CPUID.80000000h:EAX first and answers 0 when it is below 0x80000007 (then its clock init takes the
same path as a part without an invariant TSC), released as a sakshi patch and re-vendored byte-identical; the repro's
two capped runs print 0.
