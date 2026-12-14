# sigil `sha_ni_available` reads CPUID leaf 7 without checking the maximum basic leaf — a capped leaf can make it run the SHA-NI self-test on a CPU without SHA-NI (SIGILL) — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane refold, wave 1; commits `a79f8c185`, `d9906424e`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The folded stdlibs refolded)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN**, met on the 6.7.19 simd lane (branch l6719-simd, cut from 9bbe2b32f), 2026-12-11, in the
CPUID grep for issues/archived/2026-11-19-simd-has-avx2-skips-the-os-check.md; confirmed by the lane's review. Present in
sigil's source at its latest tag (3.14.5, `src/sha_ni.cyr:117`) and in the vendored `lib/sigil.cyr:5893`.
**Placement:** 6.7.20 — repair release 2 (refold lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 simd lane (unit V2's "Blocked" line).
**Severity:** **Low: a crash (SIGILL) on an unusual configuration.** It needs a CPU without SHA-NI whose maximum basic
CPUID leaf is below 7 and whose highest basic leaf has EBX bit 29 set. No common part or qemu model does; not
reproduced.
**Affects:** x86_64 programs that call `sha_ni_available()` (sigil's SHA-256 dispatch). aarch64 / cx: the probe is
`#ifdef CYRIUS_ARCH_X86`.
**Why it is not fixed in the lane:** a fold. The fix lands at sigil's source, a sigil patch release, then a
byte-identical re-vendor of `lib/sigil.cyr` — never an in-place edit of the vendored file.

## Summary

`_sha_ni_cpuid_probe` runs `mov eax, 7; xor ecx, ecx; cpuid` and returns EBX; `sha_ni_available` trusts bit 29 (SHA).
The SDM's CPUID entry: a leaf above the maximum basic leaf (CPUID.0:EAX) returns the data of the HIGHEST basic leaf,
not zeros. Where CPUID.0:EAX < 7 (a BIOS "Limit CPUID Maxval", a VM capping `level`), bit 29 is a bit of another
leaf's EBX. If it reads 1 on a CPU without SHA-NI, `sha_ni_available` runs its `sha256rnds2` self-test, which raises
#UD.

It is the max-leaf half of 2026-11-19 (fixed in `lib/simd.cyr` at 6.7.19: `simd_has_avx2` now requires
CPUID.0:EAX >= 7). SHA-NI is a legacy-SSE encoding, so no OSXSAVE / XCR0 check is needed — only the leaf bound.

## Repro

Not reproducible under qemu-user (every model's leaf 1..6 EBX has bit 29 clear: qemu-user reports APIC ID 0 in leaf 1,
leaf 2 EBX = 0, leaf 4's way count would need >= 129). The defect is in the code:

```
# lib/sigil.cyr:5893 / sigil src/sha_ni.cyr:117
0xB8; 0x07; 0x00; 0x00; 0x00;  # mov eax, 7   (leaf 7)   -- no CPUID.0:EAX >= 7 check anywhere before it
0x31; 0xC9;                    # xor ecx, ecx
0x0F; 0xA2;                    # cpuid
```

On real hardware with the maximum leaf capped to 1, leaf 7 reads leaf 1, whose EBX bit 29 is bit 5 of the initial
APIC ID: a thread with APIC ID >= 32 on such a part reads "SHA present".

## Acceptance

sigil checks CPUID.0:EAX >= 7 before trusting leaf 7 (answers 0 otherwise), released as a sigil patch and
re-vendored byte-identical; a sigil row drives the rule over raw values (max leaf 6 with bit 29 set in the foreign
EBX → 0), the way `_simd_avx2_rule` is tested in tests/tcyr/crossos/simd_has_avx2_consistent.tcyr.

## Rides along in the same sigil patch — three comments still call the stdlib memset a byte loop

Met by the 6.7.19 memmove lane's review: since 6.7.19's memset moves 8-byte chunks (lib/string.cyr, the memmove lane's
c64c1a44b / 5abd7be7f), three present-tense sigil comments are false — `lib/sigil.cyr` (3.14.5) :5614 ("The stdlib
memset stores one byte per iteration, which made the HMAC context wipes ... cost ~10%"), :17781 ("the byte-loop memset
made a 160 KB burn cost ...") and :27414 ("a byte-loop memset over the ~94 KB sign workspace is 8x slower ..."). The
helpers' other reason (their stores are never dead code) still stands. Comment-only, at sigil's source (grep
`~/Repos/sigil/src` for "byte-loop memset" / "one byte per iteration"), in the same patch release.

Also stale since 6.7.19 (the iotls lane, lib/thread_local.cyr: a claim is a CAS; the thread-local blocks are private
mappings that survive `alloc_reset()`), comment-only, same patch: sigil `src/crypto_scratch.cyr:61-65` ("needs
thread_local_alloc itself to be an atomic fetch-add"), `:185-188`, and `poly1305_init`'s header warning.
