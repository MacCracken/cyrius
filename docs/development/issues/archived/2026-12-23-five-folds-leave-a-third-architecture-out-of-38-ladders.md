# Five folded stdlibs leave a third architecture out of 38 ladders: sakshi does not compile there, and sigil, bayan and sankoch lose their acquire fences without a word — RESOLVED

> ✅ **RESOLVED in v6.8.2** (lane fold, sakshi 2.7.3, sigil 3.16.1, bayan 1.11.9, sankoch 2.10.5, vani 1.3.4, and commit `e9bfef25d`. The repro prints no ladder and 1 on all eight fence lines; `lib/tls.cyr`, `lib/sigil.cyr` and `lib/vani.cyr` build for riscv64; the other targets' images are the same bytes. Rows: tests/gates/platform/arch_ladders_fail_closed.sh, 16 mutants, and tests/tcyr/crossos/fold_publish_once_fences.tcyr). CHANGELOG [6.8.2]

**Status:** ✅ **RESOLVED in v6.8.2** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-23 on lane rvlib of 6.8.1 (now in 6.8.1), with the folds as 6.8.1 vendors them:
sakshi 2.7.2, sigil 3.16.0, bayan 1.11.8, sankoch 2.10.3, vani 1.3.3.
**Placement:** 6.8.2 — the five folds, each fixed at its source, released and refolded; it lets the full corpus onto the riscv64 board (placed 2026-12-23) — never 7.x.
**Discovered:** 2026-12-23, by the review of 6.8.1's lane rvlib. Its unit F1 closed the same ladders in cyrius's own `lib/`
(63 of 77) and does not edit a vendored fold.
**Severity:** Medium. It stops sakshi, sigil, vani and `lib/tls.cyr` from building for riscv64, and there it leaves a
possible silent race in bayan, sigil and sankoch. No released target is affected: x86_64 needs no such fence and aarch64
has them.
**Why filed, not fixed in the lane:** the source is in five fold repos, and each fix is a fold release and a refold.

## What happens

An `#ifdef CYRIUS_ARCH_X86` arm beside an `#ifdef CYRIUS_ARCH_AARCH64` one gives every other architecture nothing.

| Fold | Ladders | On an architecture no ladder names |
|---|--:|---|
| sakshi | 10 | does not compile: its two number enums have no arm (`_SK_SYS_WRITE`, `_SK_SYS_CLOSE` are undefined) |
| sigil | 11 | stops at sakshi, which it includes; past that, three acquire fences are gone |
| sankoch | 13 | compiles, rc 0; the fence of `_sankoch_arena_quiet` is gone; the CRC-32 and Adler-32 probes fall back to tables |
| bayan | 3 | compiles, rc 0; the fence of `_d_once_acquired` is gone; the two 128-bit divisions take the bit loop |
| vani | 1 | stops at sakshi; its own ladder is a guard for x86's clock |

No answer of the other ladders was found wrong: with x86_64's arms given to sakshi alone, 80 of the 81 `.tcyr` that
include sigil, bayan or sankoch by name pass for that architecture. The one that fails reads the architecture's own name.

**The five fences.** Each stands under `#ifdef CYRIUS_ARCH_AARCH64` on the fast path of a publish-once table: read the
flag, fence, read the table. bayan `_d_once_acquired` (lib/bayan.cyr:4913); sigil `_sigil_once_acquired`
(lib/sigil.cyr:8074), `sha512_global_init` (:12824) and `ed25519_init` (:16876); sankoch `_sankoch_arena_quiet`
(lib/sankoch.cyr:30427). RISC-V may perform the table's loads before the flag's, so a second thread could see the flag
set and read an unfinished table: a wrong hash, a refused good signature, a wrong float parse. The missing fences are
measured (below); the race is from reading the code and was not reproduced. An emulator does not reorder loads, and the
Orange Pi RV2's in-order core showed no load-side reordering in 6 million rounds of the lane's litmus tests.

## Reproduction

`sh docs/development/issues/repros/2026-12-23-five-folds-leave-a-third-architecture-out-of-38-ladders.sh <a scratch dir to create>`
from a cyrius checkout at 6.8.1 or later. It counts the ladders with the census of
`programs/dev/stdlib_inventory.cyr`, builds the folds with a compiler that emits x86-64 under an architecture name no
ladder knows, and counts the calls of `atomic_fence` on four of the five fast paths:

```
      3 lib/bayan.cyr
     10 lib/sakshi.cyr
     13 lib/sankoch.cyr
     11 lib/sigil.cyr
      1 lib/vani.cyr
sakshi: rc 1 error:lib/sakshi.cyr:1291:13: undefined variable '_SK_SYS_WRITE' (missing include or enum?)
sigil: rc 1 error:lib/sakshi.cyr:1291:13: undefined variable '_SK_SYS_WRITE' (missing include or enum?)
vani: rc 1 error:lib/sakshi.cyr:1291:13: undefined variable '_SK_SYS_WRITE' (missing include or enum?)
tls: rc 1 error:lib/fdlopen.cyr:309:21: #assert failed: dl_setjmp has no arm for this architecture
bayan: rc 0
sankoch: rc 0
fences, a third architecture (rc 0):
  bayan  _d_once_acquired      0
  sigil  _sigil_once_acquired  0
  sigil  sha512_global_init    0
  sigil  ed25519_init          0
fences, aarch64 (rc 0):
  bayan  _d_once_acquired      1
  sigil  _sigil_once_acquired  1
  sigil  sha512_global_init    1
  sigil  ed25519_init          1
```

`lib/tls.cyr` stops first at a refusal that riscv64 has an arm for. Told that it is riscv64, and with lane rvsys's
syscall peer, the same build stops at the two sakshi names.

## Acceptance

- The census over the five vendored folds (step 1 of the repro) prints no ladder.
- Each of the five fences stands under `#ifndef CYRIUS_ARCH_X86`, and the repro counts 1 for each on both architectures.
- sakshi's two enums and its `_sk_open`, tick and clock ladders have riscv64's arm (`1000 + N` is riscv64's own syscall
  number, 6.8.1's a1) and an `#else` that refuses by name.
- `lib/tls.cyr`, `lib/sigil.cyr` and `lib/vani.cyr` build for riscv64.
- Each fix is in the fold's own repo, released and refolded, and the x86_64, aarch64, Windows and macOS builds of the
  corpus do not change by a byte.
