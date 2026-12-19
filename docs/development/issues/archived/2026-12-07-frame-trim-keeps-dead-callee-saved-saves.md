# Frame-trim drops a dead callee-saved restore but keeps its save — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane x86cg, wave 1; commits `359afb234`, `3540d1b14`, `beccbd51b`, `482c0fbf1`, `86b2846c3`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § x86 codegen — frame trim, no `jmp +0`, compare-and-branch fusion, immediate operands)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — reproduced on cyrius 6.7.18, 2026-12-07, with
[`repros/2026-12-07-frame-trim-keeps-dead-callee-saved-saves.sh`](../repros/2026-12-07-frame-trim-keeps-dead-callee-saved-saves.sh).
**Placement:** 6.7.20 — repair release 2 (x86cg lane, wave 1, unit G1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-07, sakshi 2.6.1's P(-1) audit (size and performance lens).
**Severity:** Low — no wrong code; size, and dead stores on every call. In cycc 6.7.18 itself: 19,156 dead saves,
76,624 B (2.6 % of the 2,929,832 B binary).
**Affects:** cyrius 6.7.18 (the repro), x86_64 (frame-trim is x86-only). Earlier releases not checked.

## Summary

Every regalloc fn's prologue saves all five callee-saved registers (rbx, r12-r15). Frame-trim (v6.3.29) is meant to
remove the save and the restore of each register the picker did not use. It removes the restores only. So a fn that
uses no callee-saved register still stores all five on every call, 20 bytes of code, and never reads them back.

## Reproduction

```sh
sh docs/development/issues/repros/2026-12-07-frame-trim-keeps-dead-callee-saved-saves.sh
```

**Actual** (cyrius 6.7.18, x86_64 Linux, default build):

```
-- default
one_local  saves: rbx r12 r13 r14 r15   restores: (none)
loop_sum   saves: rbx r12 r13 r14 r15   restores: r12 rbx
-- CYRIUS_FRAMETRIM=0
one_local  saves: rbx r12 r13 r14 r15   restores: r15 r14 r13 r12 rbx
loop_sum   saves: rbx r12 r13 r14 r15   restores: r15 r14 r13 r12 rbx
```

`one_local`'s code (`objdump -d -M intel`):

```
push   rbp
mov    rbp,rsp
sub    rsp,0x40
mov    QWORD PTR [rbp-0x8],rbx
mov    QWORD PTR [rbp-0x10],r12
mov    QWORD PTR [rbp-0x18],r13
mov    QWORD PTR [rbp-0x20],r14
mov    QWORD PTR [rbp-0x28],r15
mov    QWORD PTR [rbp-0x30],rdi
...    (body: no rbx / r12-r15)
leave
ret
```

**Expected:** `one_local` saves nothing; `loop_sum` saves rbx and r12 only.

The cycc figure counts, per fn, the saves with no restore of the same register:

```sh
objdump -d -M intel --no-show-raw-insn build/cycc | awk '
  function f(r) { for (r in s) if (!(r in l)) d++; delete s; delete l }
  /push +rbp$/ { f() }
  /mov +QWORD PTR \[rbp-0x(8|10|18|20|28)\],(rbx|r1[2-5])$/ { split($0, a, ","); s[a[2]] }
  /mov +(rbx|r1[2-5]),QWORD PTR \[rbp-0x(8|10|18|20|28)\]$/ { match($0, /(rbx|r1[2-5]),/); l[substr($0, RSTART, RLENGTH - 1)] }
  END { f(); print d " dead saves, " d * 4 " B" }'
# 19156 dead saves, 76624 B
```

## Root cause

`_ra_frame_trim` (`src/frontend/parse/fn/body_pass.cyr:213`) matches both the save (`89`) and the restore (`8B`)
bytes, but it scans from `fn_start` to the end of the fn. `fn_start` is taken at
`src/frontend/parse/fn/def.cyr:4574`, after `EREGALLOC_SAVE` has emitted the save block (`def.cyr:4557`). So the saves
lie before the scanned range and are never matched. The compactor walks the same range (`var _wp = fn_start;`,
`def.cyr:3523`), so it could not delete them either.

## Proposed fix

Not tried: record the code position before `EREGALLOC_SAVE` (`def.cyr:4557`) and start both the trim scan
(`def.cyr:3361`) and the NOP compactor's walk there. Frame size stays as it is, so local displacements do not move, as
v6.3.29 intended. Gate: `tests/gates/ir-opt/frametrim.sh` could also check that no trimmed register is still saved.

## Consumer-side workaround

None.
