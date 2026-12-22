# sigil's SHA-NI block writes Win64-nonvolatile xmm6, xmm7, rdi and rsi without saving them — open (fold defect) — RESOLVED

> ✅ **RESOLVED in v6.8.0** (sigil 3.14.10 (`c8a1901`, pin 6.7.24), refolded byte-identical by lane sigil, wave 2: SG-2, commit `262f0effb`, with the review fixes `51250257e` and `4bf36147d`. On PE every asm block in `lib/sigil.cyr` now hands a C or Windows caller back the Win64-nonvolatile registers it writes: the filed block, `_sha_ni_compress_one`, and the PCLMULQDQ GHASH multiply keep xmm6 / xmm7 (all 128 bits) and rdi / rsi, and the sweep the filing asked for found the AES-NI block encrypts and `_nmul64` writing rdi / rsi and the three CPUID probes rdi, fixed alike (`_nmul64` uses r8 / r9 there); sigil has no SHA-1 NI path. The System V build is byte-identical. The same root cause in cyrius's own `lib/`, `atomic_cas` / `atomic_fetch_add` and `_simd_cpuid_probe` / `_simd_xcr0_probe` writing rdi, is fixed too (SG-2r, beyond a15's text). The coordinator's agent default a15 (2026-12-20), not the user's decision; the PE float class still refuses an interval that holds a call (R2's rule), and letting one hold a call (the filing's "After the fix") stays the user's call. Rows: `tests/tcyr/crossos/lib_asm_keeps_win64_nonvolatile.tcyr`, a `_nv_set` / `_nv_get` harness standing in for the C caller: with 3.14.9's `lib/sigil.cyr` 11 rows red on cass (Celeron J4125, SHA-NI) and under wine, `sha256` and the SHA-NI path 0x1803 (xmm6, xmm7, rsi, rdi), and with the old `lib/atomic.cyr` / `lib/cpuid.cyr` the four W8 rows red (rdi); now 45 / 0 on both, and its value rows green on ecb, ach, pi, x86_64 and qemu-aarch64. In sigil: `tests/tcyr/win64_nonvolatile.tcyr`. CHANGELOG [6.8.0])

**Status:** ✅ **RESOLVED in v6.8.0** (see the banner). Was: 🟡 **OPEN** — found by the 6.8.0 freg review (lane freg, unit R2), 2026-12-20.
**Placement:** 6.8.0 — found by the 6.8.0 freg review; every find stays in this release, resolved by sigil 3.14.10 and lane sigil, unit S1 (agent default a15) — never 7.x.
**Discovered:** 2026-12-20, while turning the float register class on for PE (6.8.0 R2, commit f34562e76).
**Severity:** Medium — a Win64 ABI violation toward a C or Windows caller on a SHA-NI CPU (a silent wrong value in the caller's
xmm6 / xmm7 / rdi / rsi). Invisible to cyrius callers: no cyrius code keeps a value in rdi / rsi across a call, and since 6.8.0
R2 the float class keeps no float local in xmm6+ across a call on any target, BECAUSE of this block.
**Fold:** sigil 3.14.9 (`lib/sigil.cyr`, refold v6.7.23 @ `0088b1f`). Fixed at sigil's source, released, re-vendored
byte-identical — never in place in `lib/sigil.cyr`.

## The defect

`lib/sigil.cyr` `_sha_ni_compress_one` (~9054-9160; the SHA-256 SHA-NI path, taken where the CPU has SHA-NI — cass's
Goldmont Plus Celeron J4125 does) is one `asm` block with no Win64 arm:

```
param_load(rdi, 0);                      # ctx
param_load(rsi, 1);                      # buf
...
0x66; 0x0F; 0x6F; 0xF9;                  # movdqa xmm7, xmm1     save pre-palignr
0x66; 0x0F; 0x6F; 0xF0;                  # movdqa xmm6, xmm0      MSGTMP3
0x0F; 0x38; 0xCC; 0xF3;                  # sha256msg1 xmm6, xmm3
```

Its header says "All XMM registers are caller-saved in System V x86-64 — clobber is safe". On Win64 xmm6-xmm15, rdi and
rsi are NONVOLATILE: the callee must hand them back. The block writes xmm6, xmm7, rdi and rsi and restores none of them,
so a C or Windows caller of a cyrius fn that reaches `sha256` on a SHA-NI CPU gets them back changed. cyrius's own PE
emitters do save what they use of these (x86/emit.cyr `_pe_path_frame`: "rsi and rdi are saved because ... Win64 makes
both NONVOLATILE", CHANGELOG [6.6.20]; the float class's xmm6-xmm15 saves since 6.8.0 R2).

## Repro (cass, Windows, SHA-NI)

A C host (or a Windows callback) that holds a value in xmm6 across a call into a cyrius PE fn computing `sha256` over
one block: the value comes back as sigil's MSGTMP3. The same with rdi / rsi holding the C caller's pointers. Measured on
cass during R2 from the cyrius side: a cyrius f64 local kept in xmm6 across a call into this path would change — which is
why R2 keeps an interval holding a call refused on PE (`tests/tcyr/crossos/float_registers_win64_nonvolatile.tcyr`,
row `across`, and the mutant `freg_call_not_refused` of tests/gates/codegen/float_temporaries_in_xmm.sh).

## Fix (at sigil's source)

In `_sha_ni_compress_one`, under `CYRIUS_TARGET_WIN`, save xmm6 and xmm7 (all 128 bits: `movdqu [rsp-..], xmm6` or a
stack area) and rdi / rsi before the block's first write and restore them before it returns; or use only xmm0-xmm5 and
volatile GPRs there. A sigil patch release, its dist regenerated, `lib/sigil.cyr` re-vendored byte-identical, and a
crossos row on cass: a caller's xmm6 / xmm7 / rdi / rsi survive a `sha256` on a SHA-NI CPU (the `_xs_set` / `_xs_get`
asm pair of crossos/float_registers_win64_nonvolatile.tcyr reads them). Not checked: whether sigil's other asm blocks
(AES-NI, PCLMUL / GHASH, the SHA-1 NI path) write xmm6-xmm15 / rdi / rsi the same way — the same sweep covers them.

## After the fix

With every asm block cyrius ships keeping Win64's nonvolatile registers, the float class could let a PE interval hold a
call (R1's planned `cs == 1`); that is the user's decision (it narrows what inline asm may write on Windows), not part of
this fix.
