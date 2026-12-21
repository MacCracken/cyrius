#!/bin/sh
# simd_direct_form.sh — v6.5.64. A fixed-lane vector binary op on three `&local` operands must
# emit the DIRECT form (two loads, the packed op, one store) with its result reload ELIDED —
# while a genuine BATCH call must still get the pointer+loop kernel and still be correct.
#
# WHY. Every value-form wrapper in lib/simd.cyr expands to `f32v_add(&r, &a, &b, 4)` /
# `f64v_add(&r, &a, &b, 2)`: a constant lane count and three known frame displacements. The batch
# emitters are memory kernels that pull three POINTERS out of stash slots and loop, so that shape
# cost 28 real instructions and ~15 memory ops for ONE packed op.
#
# ⛔ REMOVING THOSE INSTRUCTIONS IS WORTH ZERO ON ITS OWN — measured before this was built. The
# critical path is 16-byte STORE-TO-LOAD FORWARDS and the pointer machinery is not on it: a
# hand-written replica removing exactly that scaffolding ran 33.99 ms against 33.96 ms. What pays
# is that the direct form leaves the result store and the `return r` reload ADJACENT, so the
# v6.5.53 SLASE peephole collapses them. Hence axis 2 asserts the ELIDED RELOAD: a direct form
# that did not enable SLASE would look correct and buy nothing.
#
# ⚠ AN ABSOLUTE COUNT OF LOOP KERNELS IS THE WRONG TEST, and the first cut of this gate used one.
# Other reachable lib/simd.cyr wrappers legitimately keep their loops — 18 remain even under
# CYRIUS_DCE=1 — so the value-form call site is only a DELTA of 3. The unambiguous signal is the
# direct form's ADJACENT SIGNATURE, which the loop kernel can never produce (it addresses
# (%rdx,%rsi,4), never %rbp).
#
# ⭐ AXIS 3 IS THE ANTI-VACUOUS CONTROL AND IT IS THE IMPORTANT ONE. The fast path is chosen by
# TOKEN LOOKAHEAD and swallows 11 tokens unevaluated. If its preconditions ever loosened — a
# non-constant lane count, an operand that is not a 128-bit vector local — it would emit a
# 16-byte op over the wrong extent. A real batch MUST keep its loop and MUST stay correct over
# all n elements.
#
# AXES 9 AND 10 (6.7.23, issues/archived/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md). Four f64 or eight f32
# lanes on 256-bit locals took three addresses, stored them, and ran the loop twice; a lane read took the vector's
# address, and through an inlined reader a 32-byte copy of the vector for one word of it. Axis 9 counts what one
# fn's operations and lane reads compile to; axis 10 holds the values where the destination is an operand and where
# something writes the vector between its being passed and its being read. CHANGELOG [6.7.23]
# mutant: four_lanes_loop src/frontend/parse/expr/intrin.cyr _try_vec_direct "if (n != lanes && n != lanes * 2) { return 0; }" => "if (n != lanes) { return 0; }" -> "axis9: quad"
# mutant: pair_reload_kept src/frontend/parse/fn/def.cyr _slase_past "left = left - 1;" => "return p - 8;" -> "axis9: chain"
# mutant: lane_by_address src/frontend/parse/expr/lanes.cyr _lane_ld "if (w == 0) { return 0; }" => "return 0;" -> "axis9: lanes"
# mutant: lane_of_the_copy src/frontend/parse/expr/lanes.cyr _lane_ld "if (_prov_calm(S, GTI(S)) == 1) { li = src; }" => "" -> "axis9: lanes"
# mutant: halves_crossed src/backend/x86/float.cyr EMIT_VEC_DIRECT2 "_vmov_bp(S, 0x10, 3, db + 16);" => "_vmov_bp(S, 0x10, 3, db);" -> "axis10"
# mutant: write_unseen src/frontend/parse/expr/intrin.cyr _prov_dst_ok "if (li == _prov_s0 || li == _prov_s1) { return 0; }" => "" -> "axis10"
# mutant: later_argument_unseen src/frontend/parse/fn/inline.cyr _inl_prov_arg "if (_ila_arg(S, b, GTI(S)) != 2) { _prov_reset(); }" => "" -> "axis10"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: simd_direct_form: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: simd_direct_form: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL simd_direct_form: no compiler at $CC"; exit 1; }
command -v objdump >/dev/null 2>&1 || { echo "FAIL simd_direct_form: objdump required"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "FAIL simd_direct_form: python3 required"; exit 1; }

build() { "$CC" < "$T/$1.cyr" > "$T/$1" 2>/dev/null || { echo "FAIL simd_direct_form: $1 fixture did not compile"; exit 1; }; chmod +x "$T/$1"; }
# 6.8.0 (the perf issue's B8): the float register class keeps a vector local whose every reference is a whole 16-byte
# move in one of xmm6-xmm15 and drops a result no move reads, so the moves axes 1, 2, 6 and 7 read are register
# moves, or gone, in a default build. Those axes are about the direct form's MEMORY shape (the op chosen, its reload
# elided, no copy read back), so they read a build with the class off (CYRIUS_REGALLOC_PICKER_CAP=0, which keeps every
# local in memory); the class's own form is float_temporaries_in_xmm.sh's (13). CHANGELOG [6.8.0]
buildm() { CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$T/$1.cyr" > "$T/$1" 2>/dev/null || { echo "FAIL simd_direct_form: $1 fixture did not compile"; exit 1; }; chmod +x "$T/$1"; }

# ── axes 1 + 2 — the direct form is emitted AND its reload is elided ─────────────────────────
cat > "$T/direct.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn main(): i64 {
    var a: f32v4 = f32v4_make(0x3F800000, 0x40000000, 0x40400000, 0x40800000);
    var b: f32v4 = f32v4_make(0x3F800000, 0x3F800000, 0x3F800000, 0x3F800000);
    var t: f32v4 = f32v4_add(a, b);
    syscall(60, f32v4_lane3(&t) & 0xFF, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
buildm direct
python3 - "$T/direct" <<'PYEOF' || exit 1
import subprocess, sys, re
d = subprocess.run(['objdump','-d','--no-show-raw-insn',sys.argv[1]],capture_output=True,text=True).stdout
ins = [l.split('\t')[-1].strip() for l in d.splitlines() if re.match(r'^\s+[0-9a-f]+:', l)]
LD0 = re.compile(r'^movupd\s+-0x[0-9a-f]+\(%rbp\),%xmm0$')
LD1 = re.compile(r'^movupd\s+-0x[0-9a-f]+\(%rbp\),%xmm1$')
OP  = re.compile(r'^(addps|addpd)\s+%xmm1,%xmm0$')
ST  = re.compile(r'^movupd\s+%xmm0,-0x[0-9a-f]+\(%rbp\)$')
# Elided = the store is not followed by its own reload (`movupd -d(%rbp),%xmm0`, the same d). Through 6.7.19 that
# showed as the SLASE fill (`nop` x 8) after the store; since 6.7.20 the compactor deletes the fill, so the next
# instruction is whatever followed the reload (`_nopf_flush`, parse/fn/body_pass.cyr). Mutation (6.7.20): the SIMD
# LASE loop off in `_fn_lase` -> RED axis2 "NONE had the result reload elided". CHANGELOG [6.7.20]
found = elided = 0
for i in range(len(ins) - 4):
    if LD0.match(ins[i]) and LD1.match(ins[i+1]) and OP.match(ins[i+2]) and ST.match(ins[i+3]):
        found += 1
        d = re.search(r'(-0x[0-9a-f]+)\(%rbp\)', ins[i+3]).group(1)
        if ins[i+4].startswith('nop') or not re.match(r'^movupd\s+' + d + r'\(%rbp\),%xmm', ins[i+4]):
            elided += 1
if found == 0:
    print('FAIL simd_direct_form axis1: no direct-form sequence emitted.')
    print('  Expected adjacent: movupd -d(%rbp),%xmm0 / movupd -d(%rbp),%xmm1 / addps %xmm1,%xmm0 / movupd %xmm0,-d(%rbp)')
    print('  The constant-lane &local call still went through the pointer+loop kernel.')
    sys.exit(1)
if elided == 0:
    print('FAIL simd_direct_form axis2: %d direct-form sequence(s), but NONE had the result reload elided.' % found)
    print('  SLASE did not collapse the store/reload pair, so the direct form removed instructions')
    print('  without removing the store-to-load forward that is what actually costs time.')
    sys.exit(1)
print('  axis1+2 ok: %d direct-form sequence(s), %d with the reload elided' % (found, elided))
PYEOF

# ── axis 3 — CONTROL: a genuine 16-lane BATCH keeps its loop and stays correct ───────────────
cat > "$T/batch.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
var A[128]; var B[128]; var D[128];
fn main(): i64 {
    var i = 0;
    while (i < 16) { store32(&A + i * 4, 0x3F800000); store32(&B + i * 4, 0x3F800000); i = i + 1; }
    f32v_add(&D, &A, &B, 16);
    var bad = 0;
    var k = 0;
    while (k < 16) { if (load32(&D + k * 4) != 0x40000000) { bad = bad + 1; } k = k + 1; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
build batch
BSIB=$(objdump -d --no-show-raw-insn "$T/batch" 2>/dev/null | grep -cE 'movups .*\(%rdx,%rsi,4\)')
if [ "$BSIB" -eq 0 ]; then
  echo "FAIL simd_direct_form axis3: a 16-lane BATCH call lost its loop kernel."
  echo "  The direct form writes exactly 16 bytes; taking it for a real batch corrupts elements 4..15."
  exit 1
fi
"$T/batch"; BRC=$?
[ "$BRC" -eq 0 ] || { echo "FAIL simd_direct_form axis3: 16-lane batch computed ${BRC} wrong element(s)"; exit 1; }

# ── axis 4 — CONTROL: &GLOBAL operands must not take the direct form, and must not clobber ───
cat > "$T/globalop.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
var A[64]; var B[64]; var D[64];
fn main(): i64 {
    var guard = 0x5A5A5A5A;
    var i = 0;
    while (i < 4) { store32(&A + i * 4, 0x3F800000); store32(&B + i * 4, 0x3F800000); i = i + 1; }
    f32v_add(&D, &A, &B, 4);
    var bad = 0;
    if (load32(&D) != 0x40000000) { bad = bad + 1; }
    if (guard != 0x5A5A5A5A) { bad = bad + 2; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
build globalop
"$T/globalop"; SRC=$?
[ "$SRC" -eq 0 ] || { echo "FAIL simd_direct_form axis4: &global operands mis-handled (code ${SRC}; +2 = guard clobbered)"; exit 1; }

# ── axis 5 — correctness of both widths, EVERY lane, add/mul/div ─────────────────────────────
cat > "$T/lanes.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn main(): i64 {
    var bad = 0;
    var a: f32v4 = f32v4_make(0x3F800000, 0x40000000, 0x40400000, 0x40800000);
    var b: f32v4 = f32v4_make(0x3F800000, 0x3F800000, 0x3F800000, 0x3F800000);
    var s: f32v4 = f32v4_add(a, b);
    if (f32v4_lane0(&s) != 0x40000000) { bad = bad + 1; }
    if (f32v4_lane1(&s) != 0x40400000) { bad = bad + 1; }
    if (f32v4_lane2(&s) != 0x40800000) { bad = bad + 1; }
    if (f32v4_lane3(&s) != 0x40A00000) { bad = bad + 1; }
    var p: f64v2 = f64v2_make(0x4024000000000000, 0x4034000000000000);
    var q: f64v2 = f64v2_make(0x4000000000000000, 0x4000000000000000);
    var r: f64v2 = f64v2_mul(p, q);
    if (load64(&r + 0) != 0x4034000000000000) { bad = bad + 1; }
    if (load64(&r + 8) != 0x4044000000000000) { bad = bad + 1; }
    var d: f64v2 = f64v2_div(p, q);
    if (load64(&d + 0) != 0x4014000000000000) { bad = bad + 1; }
    if (load64(&d + 8) != 0x4024000000000000) { bad = bad + 1; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
build lanes
"$T/lanes"; LRC=$?
[ "$LRC" -eq 0 ] || { echo "FAIL simd_direct_form axis5: ${LRC} lane(s) wrong across f32v4/f64v2 add/mul/div"; exit 1; }

# ── axis 6 — THE INLINE-PARAM COPY MUST NOT BE READ BACK (v6.5.65) ──────────────────────────
# The inline replay copies each value-form argument into a fresh callee param slot:
#     movupd -e(%rbp),%xmm0      <- read the caller's local
#     movupd %xmm0,-d(%rbp)      <- write the param slot   (the COPY)
#     ...
#     movupd -d(%rbp),%xmmN      <- read it back            (a 16-byte store-to-load FORWARD)
# That read-back is what v6.5.65 removes, by having the emitter read -e directly. Forwards are
# the critical path — measured `.64`: removing 22 instructions per link WITHOUT removing a
# forward bought exactly 1.00x — so a value test cannot see this and it must be asserted on the
# emitted code or it regresses silently.
#
# ⚠ THE FIRST CUT OF THIS AXIS FLAGGED ANY load-after-store WITHIN 4 INSTRUCTIONS AND WAS WRONG:
# it also caught the legitimate producer->consumer dependency from `f32v4_make` building the
# operands, so it fired on the FIXED compiler too. What is redundant is specifically reading back
# a slot whose only content is a COPY of another slot — that is the pattern matched below.
python3 - "$T/direct" <<'PYEOF' || exit 1
import subprocess, sys, re
d = subprocess.run(['objdump','-d','--no-show-raw-insn',sys.argv[1]],capture_output=True,text=True).stdout
ins = [l.split('\t')[-1].strip() for l in d.splitlines() if re.match(r'^\s+[0-9a-f]+:', l)]
LDX = re.compile(r'^movupd\s+(-0x[0-9a-f]+)\(%rbp\),%xmm0$')
STX = re.compile(r'^movupd\s+%xmm0,(-0x[0-9a-f]+)\(%rbp\)$')
ANYLD = re.compile(r'^movupd\s+(-0x[0-9a-f]+)\(%rbp\),%xmm[01]$')
copies = {}          # param slot -> source slot, for slots written by a verbatim copy
readback = 0
for i in range(len(ins)):
    m = STX.match(ins[i])
    if m and i > 0:
        src = LDX.match(ins[i-1])
        copies[m.group(1)] = src.group(1) if src else None
        continue
    r = ANYLD.match(ins[i])
    if r and r.group(1) in copies and copies[r.group(1)] is not None:
        readback += 1
if readback:
    print('FAIL simd_direct_form axis6: %d read-back(s) of an inline-param COPY.' % readback)
    print('  The emitter is loading the copied param slot instead of the caller local it was')
    print('  copied from. That is a 16-byte store-to-load forward and is what actually costs time.')
    sys.exit(1)
print('  axis6 ok: no inline-param copy is read back')
PYEOF

# ── axis 7 — RESIDENCY: a chained value must stay in a register across links (v6.5.66) ──────
# With the dead inline-param copies harvested, a link's result store and the next link's read of
# it become adjacent (modulo NOPs) and SLASE collapses the reload — the value lives in xmm0 across
# the chain. Before v6.5.66 each link reloaded its operand. Assert the reloads are gone.
cat > "$T/chain.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn main(): i64 {
    var a: f32v4 = f32v4_make(0x3F800000, 0x3F800000, 0x3F800000, 0x3F800000);
    var b: f32v4 = f32v4_make(0x00000000, 0x00000000, 0x00000000, 0x00000000);
    var t1: f32v4 = f32v4_add(a, b);
    var t2: f32v4 = f32v4_add(t1, b);
    var t3: f32v4 = f32v4_add(t2, b);
    syscall(60, f32v4_lane0(&t3) & 0xFF, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
# ⚠ BUILT WITH CYRIUS_DCE=1, AND THAT IS LOAD-BEARING. Since v6.5.66 the OUT-OF-LINE wrapper
# bodies also use the direct form (their params are homed to the frame, so `&v` resolves to a
# frame slot) — they are byte-for-byte indistinguishable from a chain link, and they legitimately
# reload, because a real call's operands arrive in registers and are homed. main inlines the
# wrappers, so those copies are unreachable; DCE removes them and leaves only the chain. Two
# earlier cuts of this axis measured the wrapper bodies instead and reported false failures.
"$CC" < "$T/chain.cyr" > "$T/chain" 2>/dev/null || { echo "FAIL simd_direct_form: chain fixture did not compile"; exit 1; }
CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_DCE=1 "$CC" < "$T/chain.cyr" > "$T/chain_dce" 2>/dev/null || { echo "FAIL simd_direct_form: chain fixture did not compile under DCE"; exit 1; }
chmod +x "$T/chain" "$T/chain_dce"
"$T/chain"; CRC=$?
"$T/chain_dce"; CDRC=$?
[ "$CRC" -eq "$CDRC" ] || { echo "FAIL simd_direct_form axis7: DCE changed the chain's result (${CRC} vs ${CDRC})"; exit 1; }
python3 - "$T/chain_dce" <<'PYEOF' || exit 1
import subprocess, sys, re
d = subprocess.run(['objdump','-d','--no-show-raw-insn',sys.argv[1]],capture_output=True,text=True).stdout
ins = [l.split('\t')[-1].strip() for l in d.splitlines() if re.match(r'^\s+[0-9a-f]+:', l)]
# ⚠ ANCHOR ON THE DIRECT-FORM STORE. The binary also contains OUT-OF-LINE copies of the wrappers
# (emitted, unreachable), whose addps is fed by the pointer+loop kernel. An earlier cut of this
# axis scanned every addps and read those instead — the same mistake axis 1's first cut made.
# Only the direct form is followed by an rbp-relative movupd store.
OPST = [i for i in range(len(ins)-1)
        if re.match(r'^addps\s+%xmm1,%xmm0$', ins[i])
        and re.match(r'^movupd\s+%xmm0,-0x[0-9a-f]+\(%rbp\)$', ins[i+1])]
if len(OPST) < 3:
    print('FAIL simd_direct_form axis7: expected >=3 direct-form ops in the 3-link chain, found %d' % len(OPST))
    sys.exit(1)
LD0 = re.compile(r'^movupd\s+-0x[0-9a-f]+\(%rbp\),%xmm0$')
reloads = sum(1 for i in OPST[1:] if any(k >= 0 and LD0.match(ins[k]) for k in (i-2, i-1)))
if reloads:
    print('FAIL simd_direct_form axis7: %d chained link(s) RELOAD their accumulator into xmm0.' % reloads)
    print('  The value is not staying in a register across links — either a dead inline-param copy')
    print('  is still clobbering xmm0 between the store and the next read, or SLASE stopped firing.')
    sys.exit(1)
print('  axis7 ok: chained value stays in xmm0 across links (0 accumulator reloads of %d links)' % len(OPST))
PYEOF

# ── axis 8 — ANTI-VACUOUS: a LIVE inline-param copy must SURVIVE ─────────────────────────────
# ⛔ THIS IS THE FAILURE MODE THAT ACTUALLY HAPPENED, TWICE. The harvest deletes a copy it
# believes nothing reads. The first cut enumerated reader emitters and missed
# ELOAD_F64V2_TO_XMM/ELOAD_F64V4_TO_XMM (a vector local passed to a REAL call) — six SIMD tests
# read an unwritten slot. The second cut read the store's displacement back at a fixed byte
# offset, correct for a 128-bit copy and WRONG for a 256-bit one (two loads + two stores), so it
# searched for the wrong slot and again deleted a live copy. Both were silent wrong values.
# A wrong ANSWER is the only reliable detector here, so assert values through both shapes.
cat > "$T/live.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
# non-flat => a REAL call; its 256-bit param copy must survive
fn scale4(v: f64v4, s): f64v4 {
    var r: f64v4;
    if (s == 0) { f64v_scale(&r, &v, f64_from(1), 4); }
    else { f64v_scale(&r, &v, s, 4); }
    return r;
}
# flat 256-bit param => inlines; the copy is read by the scale kernel via &v
fn scale4_flat(v: f64v4, s): f64v4 {
    var r: f64v4;
    f64v_scale(&r, &v, s, 4);
    return r;
}
fn main(): i64 {
    var bad = 0;
    var a: f64v4 = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    var p: f64v4 = scale4(a, f64_from(3));
    if (f64_to(load64(&p + 0)) != 3) { bad = bad + 1; }
    if (f64_to(load64(&p + 24)) != 12) { bad = bad + 1; }
    var q: f64v4 = scale4_flat(a, f64_from(3));
    if (f64_to(load64(&q + 0)) != 3) { bad = bad + 4; }
    if (f64_to(load64(&q + 24)) != 12) { bad = bad + 4; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
build live
"$T/live"; VRC=$?
[ "$VRC" -eq 0 ] || { echo "FAIL simd_direct_form axis8: a LIVE inline-param copy was harvested (code ${VRC}; 1/2 = real call, 4/8 = flat inline)"; exit 1; }

# ── axis 9 — A 256-BIT OPERATION AND A LANE READ ARE THE INSTRUCTIONS THEY NAME (6.7.23) ─────
# Each fn is called with the addresses of its operands, so its own frame and loads are the same few instructions in
# each; the counts are of the whole fn. No `jmp`, no index register, no address of a vector.
cat > "$T/wide.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
var G: i64[16];
fn quad(a: f64v4, b: f64v4): f64v4 { var r: f64v4; f64v_add(&r, &a, &b, 4); return r; }
fn oct(a: f32v8, b: f32v8): f32v8 { var r: f32v8; f32v_mul(&r, &a, &b, 8); return r; }
fn chain(n): i64 {
    var a: f64v4 = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    var i = 0;
    while (i < n) { a = f64v4_mul(f64v4_add(a, a), a); i = i + 1; }
    store64(&G, f64v4_lane3(a));
    return 0;
}
fn lanes(n): i64 {
    var a: f64v4 = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    var t = 0;
    while (n > 0) { t = t ^ f64v4_lane0(a) ^ f64v4_lane1(a) ^ f64v4_lane3(a); n = n - 1; }
    return t;
}
fn main(): i64 {
    chain(0);
    var x: f64v4 = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    var f: i64 = &quad;
    var g: i64 = &oct;
    syscall(60, (f == g) + (lanes(2) != 0), 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
# Read from a CYRIUS_DCE=1 build, as axis 7's is: the library's own out-of-line kernels hold the same operations.
CYRIUS_DCE=1 "$CC" < "$T/wide.cyr" > "$T/wide" 2>/dev/null || { echo "FAIL simd_direct_form: wide fixture did not compile under DCE"; exit 1; }
chmod +x "$T/wide"
"$T/wide"; WRC=$?
[ "$WRC" -eq 0 ] || { echo "FAIL simd_direct_form axis9: the fixture exits ${WRC}, not 0"; exit 1; }
python3 - "$T/wide" <<'PYEOF' || exit 1
import re, subprocess, sys
d = subprocess.run(['objdump', '-d', '--no-show-raw-insn', sys.argv[1]], capture_output=True, text=True).stdout
ins = [(int(m.group(1), 16), re.sub(r'\s+', ' ', m.group(2)).strip()) for m in re.finditer(r'^\s*([0-9a-f]+):\t(.*)$', d, re.M)]
at = {a: i for i, (a, _) in enumerate(ins)}
fns = []
for i in range(len(ins) - 1):
    if ins[i][1] == 'push %rbp' and ins[i + 1][1] == 'mov %rsp,%rbp':
        fns.append(i)
fns.append(len(ins))
bodies = [[t for _, t in ins[a:b]] for a, b in zip(fns, fns[1:])]
bad = 0
def red(name, why):
    global bad
    bad = 1
    print('FAIL simd_direct_form axis9: %s: %s' % (name, why))
def whole(b):   # up to the fn's last ret
    k = max((i for i, t in enumerate(b) if t.startswith('ret')), default=-1)
    return b[:k + 1]
PTR = re.compile(r'\(%rdx,%rsi')
for name, op in (('quad', 'addpd'), ('oct', 'mulps')):
    hits = [whole(b) for b in bodies if sum(op in t for t in b) == 2 and not any(PTR.search(t) for t in b) and not any(t.startswith('j') for t in b)]
    if not hits: red(name, 'no fn does it with two %s and no loop' % op); continue
    n = min(len(b) for b in hits)
    if n > 18: red(name, '%d instructions, at most 18' % n)
def loops(need):
    out = []
    for i, (a, t) in enumerate(ins):
        m = re.match(r'^jmp 0x([0-9a-f]+)', t)
        j = at.get(int(m.group(1), 16)) if m else None
        if j is not None and j < i and i - j < 200:
            b = [x for _, x in ins[j:i + 1]]
            if all(any(w in x for x in b) for w in need): out.append(b)
    return out
def first(b, w): return next(i for i, t in enumerate(b) if w in t)
# the fixture's loop adds and then multiplies; the library's fmadd and dot kernels multiply first
c = [b for b in loops(['addpd', 'mulpd']) if first(b, 'addpd') < first(b, 'mulpd')]
if not c: red('chain', 'no loop holds addpd and mulpd')
else:
    b = min(c, key=len)
    if any(PTR.search(t) for t in b): red('chain', 'an operation goes through pointers')
    sb = None
    for t in b:
        m = re.match(r'^movupd %xmm([01]),(-0x[0-9a-f]+)\(%rbp\)$', t)
        if m: sb = sb or {}; sb[m.group(1)] = m.group(2); continue
        m = re.match(r'^movupd (-0x[0-9a-f]+)\(%rbp\),%xmm([01])$', t)
        if m and sb and sb.get(m.group(2)) == m.group(1): red('chain', 'a half just stored is loaded back: ' + t); break
        if not t.startswith('movupd'): sb = None
x = [b for b in loops(['xor']) if sum(t.startswith('xor %rcx,%rax') for t in b) >= 3]
if not x: red('lanes', 'no loop reads lanes')
else:
    b = min(x, key=len)
    if any(t.startswith('lea') and '(%rbp)' in t for t in b): red('lanes', "a lane is read through the vector's address")
    if any('movupd' in t for t in b): red('lanes', 'the vector is copied to read one word of it')
if bad: sys.exit(1)
print('  axis9 ok: 256-bit operations with no loop, no reload of a half, lanes read with no address and no copy')
PYEOF

# ── axis 10 — AND THE VALUES, WHERE THE SHORTER CODE COULD MISS ONE (6.7.23) ─────────────────
cat > "$T/alias.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn bits(n): i64 { return f64_from(n); }
fn is4(p, a, b, c, d): i64 {
    if (load64(p) != bits(a) || load64(p + 8) != bits(b)) { return 0; }
    if (load64(p + 16) != bits(c) || load64(p + 24) != bits(d)) { return 0; }
    return 1;
}
fn bump(p): i64 { store64(p, bits(100)); store64(p + 8, bits(200)); return 0; }
fn twice(a: f64v4, b: f64v4): f64v4 { f64v_add(&a, &a, &b, 4); f64v_add(&a, &a, &b, 4); return a; }
fn dbl(a: f64v4, z): f64v4 { var r: f64v4; f64v_add(&r, &a, &a, 4); return r; }
fn second(a: f64v4, z): i64 { return load64(&a + 8); }
fn main(): i64 {
    var bad = 0;
    var a: f64v4 = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    var b: f64v4 = f64v4_make(f64_from(10), f64_from(20), f64_from(30), f64_from(40));
    var r: f64v4 = twice(a, b);
    if (is4(&r, 21, 42, 63, 84) == 0) { bad = bad | 1; }
    f64v_add(&a, &a, &b, 4);
    if (is4(&a, 11, 22, 33, 44) == 0) { bad = bad | 2; }
    f64v_sub(&b, &a, &b, 4);
    if (is4(&b, 1, 2, 3, 4) == 0) { bad = bad | 4; }
    r = dbl(b, bump(&b));
    if (is4(&r, 2, 4, 6, 8) == 0) { bad = bad | 8; }
    b = f64v4_make(f64_from(1), f64_from(2), f64_from(3), f64_from(4));
    if (second(b, bump(&b)) != bits(2)) { bad = bad | 16; }
    # halves of two vectors that share sixteen bytes: a store of one is a change to the other
    var m: f64v4 = f64v4_make(f64_from(5), f64_from(6), f64_from(7), f64_from(8));
    f64v_add(&m, &m, &m, 2);
    r = f64v4_add(m, m);
    if (is4(&r, 20, 24, 14, 16) == 0) { bad = bad | 32; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
build alias
"$T/alias"; ARC=$?
[ "$ARC" -eq 0 ] || { echo "FAIL simd_direct_form axis10: wrong lanes (code ${ARC}; 1 a parameter written twice, 2/4 the destination an operand, 8/16 a later argument writes the vector, 32 half of it written)"; exit 1; }
echo "  axis10 ok: aliased destinations and vectors written after they were passed"

echo "PASS simd_direct_form: direct form + reload elided + no operand forward + residency across links + live copies kept · 256-bit operations and lane reads direct · 16-lane batch keeps its loop and is correct · &global safe · all lanes correct both widths"
exit 0
