# `k = 0;` does not take a key out of memory: a callee has saved the register it was in — RESOLVED

**Status:** ✅ **RESOLVED in 6.8.8** (the user's E7; commits 97001fac0, e394b3a95, 898e50f81): the program exits 0 on x86_64, aarch64, riscv64
and cx, and as a Windows program under wine; it is 1 with 6.8.7. A local that is wiped while a call would meet it in its register stays in its frame slot
(src/frontend/parse/fn/wipe.cyr). Gate codegen/wiped_local_leaves_no_word.sh, crossos/dead_stack_holds_no_key.tcyr. The guide: *Wiping a key*. CHANGELOG
[6.8.8] E7.
Was: 🟡 **OPEN** — run with 6.7.15, 6.8.6 and 6.8.7, 2026-12-30: each leaves the word.
**Placement:** 6.8.8 (the user, 2026-12-30: "Put it in 6.8.8"), beside the optimizer pass, whose wipe rules repair the same thing for `--release` builds.
**Discovered:** 2026-12-30, by the work on sigil 3.16.4
**Severity:** Medium for code that handles keys: a wipe that the source asks for is not whole, and nothing is said. A weakness, no vulnerability by the
ledger's rule: nobody outside the program reads its dead stack.
**Affects:** x86_64 (run on Linux). aarch64 and riscv64 leave no word in this program: they keep no local in a register

## Reproduction

[`plain-wipe.cyr`](../repros/2026-12-30-plain-wipe/plain-wipe.cyr) loads a word into a local `k`, calls a function in a loop, sets `k = 0;`, returns, and then counts the word in 4 KB of
dead stack. It exits **1**; want 0.

With `secret var k[8];` and `store64(&k, ..)` in its place it exits 0.

## Root cause

The register picker puts `k` into rbx or r12 to r15. Each function that `f` calls and that takes the same register saves it in its own frame first. That copy is
below `f`'s frame, and `k = 0;` clears the register alone. Of 16,909 generated functions that set every local of a key to 0, 2,981 (18 %) leave a word this way.

A function with a `secret var` is left alone by the picker, so its key is never in such a register.

## Who is concerned

Code that wipes a key by assignment and calls something while it holds it. sigil's twelve tests that scan the dead stack find no word: its entry points clear the
stack behind them or keep keys in arrays.

## Proposed fix

A local that is wiped gets no callee-saved register when its function makes calls. About 20 lines in the picker. The plain build has no liveness to see a wipe with, so
the parser would have to mark `x = <constant>` as the last store of a local. What it costs in speed was not measured.

Until then the guide should say it where it speaks of `secret var`: only a `secret var` promises that the key is gone.

## Acceptance

The program exits 0 on every target, in the default build and with `CYRIUS_DCE=1`. The generator that found it (`wz_gen.py` in the release notes of 6.8.8) leaves no
word behind a wiped local in 3,000 programs. The eight loops of `benches/loops.cyr` run no more instructions than before.
