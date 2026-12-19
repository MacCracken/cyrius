#!/bin/sh
# simd_param_inline_reach.sh — v6.5.58. The SIMD-param inline gate must SEE a wide parameter
# whatever its width, not only the two-128-bit-param case.
#
# THE DEFECT. `_fn_has_simd_param(S, pc)` (`src/common/util.cyr`) scanned local slots
# `[0, pc)`. A parameter wider than 8 bytes occupies `slots` consecutive locals — (slots-1)
# ANONYMOUS FILLERS carrying the name sentinel -1, and THEN its named slot, which is the one
# holding the SLTYPE. So parameter k's type sits at an index that grows with every wide param
# before it, and the fixed `[0, pc)` window contained it only when `slots-1 < pc` — i.e. only
# for TWO 128-bit params. A SINGLE 128-bit param (named slot 1, window {0}) and EVERY 256-bit
# param (4 slots) were invisible, so those wrappers were never admitted to the inline-replay
# path and still emitted a `call` per chain link.
#
# ⭐ SAME OFF-BY-SLOT BUG v6.5.52 FIXED IN `SFINL`, left unfixed in the predicate that decides
# whether to look at all. Fixing a slot-index consumer without fixing the guard in front of it
# leaves the feature dark for exactly the inputs the guard mis-scans.
#
# ⚠ AXIS 2 IS THE CONTROL and it is what stops this gate being satisfied by "inline everything".
# A wrapper with i64 params must keep its call: general inlining is default-OFF for a measured
# reason (+25.6 % on cycc at v1.11.3), and `_fn_has_simd_param` exists precisely to admit the
# SIMD wrappers WITHOUT enabling it.
#
# ⚠ Axis 1 counts the calls the FIXTURE'S OWN CODE adds: `callq` in the fixture minus `callq` in
# a control that has the same includes and a main with no wrapper calls (6.6.9). It used to count
# the whole binary against a constant (31: 35 before the fix, 30 after), and that constant moved
# with every include's contents — measured at the 6.6.9 open, before any 6.6.9 change, the
# fixture had 16 calls with the fix and 22 WITHOUT it, so the bound of 31 could no longer see the
# defect at all; then 6.6.9's lib/syscalls.cyr -> alloc.cyr include put the fixed compiler at 71
# and the gate went red for a reason unrelated to inlining. The delta is 2 with the fix and 8
# without, on both of those libs (the "without" compiler rebuilt from this tree with the
# pre-v6.5.58 `[0, pc)` window restored), so the bound sits between them. CHANGELOG [6.6.9]
#
# Mutants (programs/dev/mutate.cyr): the pre-v6.5.58 `[0, pc)` window, the predicate answering yes for an i64
# parameter, and a 256-bit return replayed under the caller's return class (its upper pair stale).
# mutant: slot_window src/common/util.cyr _fn_has_simd_param "while (seen < pc) {" => "while (i < pc) {" -> "axis1: the fixture adds"
# mutant: admits_any src/common/util.cyr _fn_has_simd_param "if (_is_simd_any(S, GLTYPE(S, i)) == 1) { return 1; }" => "return 1;" -> "axis2 (control): the fixture adds only"
# mutant: return_class src/frontend/parse/fn/call.cyr PARSE_FNCALL "if (_is_simd_any(S, _cfrs) == 1) { _cur_fn_ret_scalar = _cfrs; }" => "" -> "axis1b: the inlined wrappers gave 3, expected 15"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: simd_param_inline_reach: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: simd_param_inline_reach: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL simd_param_inline_reach: no compiler at $CC"; exit 1; }
command -v llvm-objdump >/dev/null 2>&1 || { echo "FAIL simd_param_inline_reach: llvm-objdump missing"; exit 1; }

# axis 1 — a ONE-param 128-bit wrapper and a ONE-param 256-bit wrapper must both inline.
cat > "$T/a1.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn one128(v: f32v4): f32v4 { var r: f32v4; f32v_add(&r, &v, &v, 4); return r; }
fn one256(v: f64v4): f64v4 { var r: f64v4; f64v_add(&r, &v, &v, 4); return r; }
fn main(): i64 {
    var x: f32v4 = f32v4_splat(0x3F800000);
    var y: f64v4 = f64v4_splat(0x3FF0000000000000);
    var a: f32v4 = one128(x);
    var b: f32v4 = one128(a);
    var c: f64v4 = one256(y);
    var d: f64v4 = one256(c);
    # ⚠ Compare IN-PROGRAM and exit with a sentinel. Returning the raw lane bits does not work:
    # 0x40800000 & 0xFF is 0, so a correct answer would be indistinguishable from a zeroed one.
    var ok = 0;
    if (f32v4_lane0(b) == 0x40800000) { ok = ok + 1; }
    if (f32v4_lane3(b) == 0x40800000) { ok = ok + 2; }
    if (f64v4_lane0(d) == 0x4010000000000000) { ok = ok + 4; }
    if (f64v4_lane3(d) == 0x4010000000000000) { ok = ok + 8; }
    syscall(60, ok, 0, 0, 0, 0);
    return 0;
}
EOF
"$CC" < "$T/a1.cyr" > "$T/a1" 2>/dev/null || { echo "FAIL simd_param_inline_reach: axis1 fixture did not compile"; exit 1; }
cat > "$T/a0.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn main(): i64 {
    syscall(60, 0, 0, 0, 0, 0);
    return 0;
}
EOF
"$CC" < "$T/a0.cyr" > "$T/a0" 2>/dev/null || { echo "FAIL simd_param_inline_reach: axis1 control did not compile"; exit 1; }
N1=$(llvm-objdump -d "$T/a1" 2>/dev/null | grep -c callq || true)
N0=$(llvm-objdump -d "$T/a0" 2>/dev/null | grep -c callq || true)
[ "$N0" -ge 1 ] || { echo "FAIL simd_param_inline_reach axis1: the control has $N0 callq — llvm-objdump read nothing"; exit 1; }
N=$((N1 - N0))
if [ "$N" -gt 4 ]; then
  echo "FAIL simd_param_inline_reach axis1: the fixture adds $N callq over its control (bound 4; 2 with the fix, 8 without)."
  echo "  A 1-param 128-bit or 256-bit SIMD wrapper is not reaching the inline-replay path."
  exit 1
fi

# axis 1b — and the inlined result must be CORRECT, not merely smaller.
# The probe's exit IS the answer: `G=0; … || G=$?`, or bash -eo pipefail ends the gate there (rc 3,
# no verdict). CHANGELOG [6.7.19]
# 6.7.22: the 256-bit wrapper's lanes 0 and 3 too (bits 4 and 8): only the 128-bit result was read, so an inlined
# 256-bit return whose upper pair is stale (v6.5.59's defect) read "result correct". CHANGELOG [6.7.22]
chmod +x "$T/a1"; G=0; "$T/a1" || G=$?
[ "$G" -eq 15 ] || { echo "FAIL simd_param_inline_reach axis1b: the inlined wrappers gave $G, expected 15 (1.0 doubled twice = 4.0: 1 + 2 the f32v4's lanes 0 and 3, 4 + 8 the f64v4's)"; exit 1; }

# axis 2 — CONTROL: an i64-param wrapper must NOT be inlined. General inlining stays off. Its two calls are counted
# over a control with the same include, as axis 1's are: until 6.7.22 the row asked the whole binary for 2 callq, and
# lib/syscalls.cyr's own calls answered for an inlined `plain`. CHANGELOG [6.7.22]
cat > "$T/a2.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn plain(v): i64 { return v + v; }
fn main(): i64 {
    var a = plain(3);
    var b = plain(a);
    syscall(60, b, 0, 0, 0, 0);
    return 0;
}
EOF
"$CC" < "$T/a2.cyr" > "$T/a2" 2>/dev/null || { echo "FAIL simd_param_inline_reach: axis2 fixture did not compile"; exit 1; }
sed 's/plain([3a])/3/' "$T/a2.cyr" > "$T/a3.cyr"
"$CC" < "$T/a3.cyr" > "$T/a3" 2>/dev/null || { echo "FAIL simd_param_inline_reach: axis2 control did not compile"; exit 1; }
C2=$(llvm-objdump -d "$T/a2" 2>/dev/null | grep -c callq || true)
C3=$(llvm-objdump -d "$T/a3" 2>/dev/null | grep -c callq || true)
[ "$C3" -ge 1 ] || { echo "FAIL simd_param_inline_reach axis2: the control has $C3 callq — llvm-objdump read nothing"; exit 1; }
C=$((C2 - C3))
[ "$C" -ge 2 ] || { echo "FAIL simd_param_inline_reach axis2 (control): the fixture adds only $C callq for its 2 calls — an i64-param fn was inlined, so general inlining leaked on"; exit 1; }
chmod +x "$T/a2"; G2=0; "$T/a2" || G2=$?
[ "$G2" -eq 12 ] || { echo "FAIL simd_param_inline_reach axis2: control returned $G2, expected 12"; exit 1; }

echo "PASS simd_param_inline_reach: 1-param 128-bit and 256-bit wrappers inline ($N callq over the control, bound 4), result correct, i64 control still calls"
exit 0
