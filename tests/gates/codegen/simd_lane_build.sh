#!/bin/sh
# simd_lane_build.sh — 6.7.23. A body that declares a vector, stores each of its lanes once in order and returns it is
# built in registers on x86, whoever wrote it (issues/archived/2026-11-11-struct-values-and-f64v4-lanes-cost-in-pair-loops.md).
#
# WHY. Every `_make` and `_splat` of lib/simd.cyr is that body. Each lane took the vector's address, pushed it and stored
# through it, and the narrow stores were read back as 16 bytes, which a processor cannot forward: measured on the f64v4
# pair loop, 292 instructions and about 200 cycles a pair where the same loop on f64 locals took 202 and about 60.
#
# THE FIXTURES USE NO LIBRARY CONSTRUCTOR. The rule is the SHAPE, never a name, so every body here has a name of its own.
#
#   axis 1  a called builder of four f64 lanes is its parameters loaded into two registers: no address, no push, and no
#           16-byte read of what 8-byte stores wrote
#   axis 2  one value in every lane is a broadcast from rax (movd + shufps, movq + unpcklpd), worked out once
#   axis 3  inlined in a loop, four splats, four products and three sums are no call and at most 110 instructions
#   axis 4  the values: tests/tcyr/crossos/simd_lane_build_and_read.tcyr by default, under CYRIUS_IR=3 and under
#           CYRIUS_DCE=1; and CYRIUS_IR=1, which only records, emits the default build's bytes
#
# The values hold on every target and are the crossos row's; the instructions are x86's, so axes 1-3 read x86 code only.
# mutant: shape_unseen src/frontend/parse/expr/lanes.cyr _lb_open "if (_lb_scan(S, i, nm, by) == 0) { return 0; }" => "return 0;" -> "axis1"
# mutant: splat_by_lanes src/frontend/parse/expr/lanes.cyr _lb_close "if (_lb_sp == 1 && _lb_z == 0) { EVSPLAT(S, _lb_w, _lb_n); }" => "if (_lb_sp == 9) { return 0; }" -> "axis2"
# mutant: any_offset src/frontend/parse/expr/lanes.cyr _lb_addr "if (TOKTYP(S, i) != 31 || k != o) { return 0; }" => "if (TOKTYP(S, i) != 31) { return 0; }" -> "axis4"
# mutant: own_name_allowed src/frontend/parse/expr/lanes.cyr _lb_end "if (t == 2) { if (STREQ(S, TOKVAL(S, i), nm) == 1) { return 0; } }" => "" -> "axis4"
# mutant: nested_continues src/frontend/parse/expr/lanes.cyr _lb_stmt "_lb_nx = 0 - 1;" => "" -> "axis4"
# mutant: slot_read_late src/frontend/parse/expr/lanes.cyr _lb_stmt "if (_lb_at == 1) { if (_lb_sp == 0) { p = _lb_param(S, b); } }" => "if (_lb_sp == 0) { p = _lb_param(S, b); }" -> "axis4"
# mutant: zero_misplaced src/frontend/parse/expr/lanes.cyr _lb_stmt "_lb_z = _lb_z | (1 << k);" => "_lb_z = _lb_z | 1;" -> "axis4"
# mutant: callers_name_hidden src/frontend/parse/fn/inline.cyr _ila_read "SLNAME(S, hv, 0 - 1); }" => "}" -> "axis4"
# mutant: build_seen_inside src/frontend/parse/state.cyr _fnst_save "_lb_li = 0 - 1;" => "" -> "axis4"
# mutant: high_half_missing src/backend/x86/float.cyr EVSPLAT "if (w * n == 32) { _VK_OP(S, 0, 0x28, 0xC8); }" => "" -> "axis4"
# mutant: f32_lanes_crossed src/backend/x86/float.cyr _vlane_half "_VK_OP(S, 0, 0x14, 0xE5);" => "_VK_OP(S, 0, 0x14, 0xEC);" -> "axis4"
# CHANGELOG [6.7.23]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: simd_lane_build: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: simd_lane_build: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL simd_lane_build: no compiler at $CC"; exit 1; }
command -v objdump >/dev/null 2>&1 || { echo "FAIL simd_lane_build: objdump required"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "FAIL simd_lane_build: python3 required"; exit 1; }
FAIL=0

cat > "$T/shape.cyr" <<'EOF'
include "lib/syscalls.cyr"
var G: i64[8];
fn posts(a, b, c, d): f64v4 {
    var t: f64v4;
    store64(&t, a);
    store64(&t + 8, b);
    store64(&t + 16, c);
    store64(&t + 24, d);
    return t;
}
fn wash(x): f32v4 {
    var t: f32v4;
    store32(&t, x);
    store32(&t + 4, x);
    store32(&t + 8, x);
    store32(&t + 12, x);
    return t;
}
fn flood(x): f64v4 {
    var t: f64v4;
    store64(&t, x);
    store64(&t + 8, x);
    store64(&t + 16, x);
    store64(&t + 24, x);
    return t;
}
#inline
fn tint(x): f32v4 {
    var t: f32v4;
    store32(&t, x);
    store32(&t + 4, x);
    store32(&t + 8, x);
    store32(&t + 12, x);
    return t;
}
fn column(n): i64 {
    var a: f32v4 = wash(0x3F800000);
    var b: f32v4 = wash(0x40000000);
    var i = 0;
    while (i < n) {
        var p = &G;
        var s0: f32v4 = tint(load32(p));
        var s1: f32v4 = tint(load32(p + 4));
        var s2: f32v4 = tint(load32(p + 8));
        var s3: f32v4 = tint(load32(p + 12));
        var r: f32v4;
        f32v_mul(&s0, &a, &s0, 4);
        f32v_mul(&s1, &b, &s1, 4);
        f32v_mul(&s2, &a, &s2, 4);
        f32v_mul(&s3, &b, &s3, 4);
        f32v_add(&r, &s0, &s1, 4);
        f32v_add(&r, &r, &s2, 4);
        f32v_add(&r, &r, &s3, 4);
        store64(&G + 32, load64(&r));
        store64(&G + 40, load64(&r + 8));
        i = i + 1;
    }
    return load32(&G + 44);
}
fn main(): i64 {
    G[0] = 0x400000003F800000;
    G[1] = 0x4080000040400000;
    var q: f64v4 = posts(1, 2, 3, 4);
    var w: f64v4 = flood(5);
    var bad = 0;
    if (load64(&q) != 1 || load64(&q + 8) != 2 || load64(&q + 16) != 3 || load64(&q + 24) != 4) { bad = bad | 1; }
    if (load64(&w) != 5 || load64(&w + 24) != 5) { bad = bad | 2; }
    # 1 * 1 + 2 * 2 + 1 * 3 + 2 * 4 = 16.0f
    if (column(3) != 0x41800000) { bad = bad | 4; }
    syscall(60, bad, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
CYRIUS_DCE=1 "$CC" < "$T/shape.cyr" > "$T/shape" 2> "$T/shape.err"; RC=$?
if [ "$RC" -ne 0 ] || [ ! -s "$T/shape" ]; then
  echo "FAIL simd_lane_build axis1: the fixture does not compile (exit $RC)"; grep -v '^note:' "$T/shape.err" | head -4; exit 1
fi
chmod +x "$T/shape"; "$T/shape"; RC=$?
[ "$RC" -eq 0 ] || { echo "FAIL simd_lane_build axis1: the fixture's values are wrong (exit $RC)"; FAIL=1; }

python3 - "$T/shape" <<'PYEOF' || FAIL=1
import re, subprocess, sys
d = subprocess.run(['objdump', '-d', '--no-show-raw-insn', sys.argv[1]], capture_output=True, text=True).stdout
ins = [(int(m.group(1), 16), re.sub(r'\s+', ' ', m.group(2)).strip()) for m in re.finditer(r'^\s*([0-9a-f]+):\t(.*)$', d, re.M)]
at = {a: i for i, (a, _) in enumerate(ins)}
starts = [i for i in range(len(ins) - 1) if ins[i][1] == 'push %rbp' and ins[i + 1][1] == 'mov %rsp,%rbp'] + [len(ins)]
def whole(a, b):
    body = [t for _, t in ins[a:b]]
    k = max((i for i, t in enumerate(body) if t.startswith('ret')), default=-1)
    return body[:k + 1]
fns = [whole(a, b) for a, b in zip(starts, starts[1:])]
bad = 0
def red(axis, why):
    global bad
    bad = 1
    print('FAIL simd_lane_build %s: %s' % (axis, why))
def size(t): return 16 if 'movupd' in t else 8
def narrow_then_wide(b):   # a 16-byte load of bytes an 8- or 4-byte store wrote
    wrote = set()
    for t in b:
        m = re.match(r'^movl? ?%[a-z0-9]+,(-0x[0-9a-f]+)\(%rbp\)$', t)
        if m: wrote.add(int(m.group(1), 16)); continue
        m = re.match(r'^movupd (-0x[0-9a-f]+)\(%rbp\),%xmm', t)
        if m and any(int(m.group(1), 16) <= w < int(m.group(1), 16) + 16 for w in wrote): return t
    return None

# axis 1: the fn that loads two high halves from its frame
b1 = [b for b in fns if sum(t.startswith('movhpd') for t in b) == 2]
if len(b1) != 1: red('axis1', '%d fns load two high halves, want the one builder of four lanes' % len(b1))
else:
    b = b1[0]
    if any(t.startswith('lea ') or t == 'push %rax' for t in b): red('axis1', 'a lane is stored through an address')
    if narrow_then_wide(b): red('axis1', 'narrow stores read back as 16 bytes: ' + narrow_then_wide(b))
    if len(b) > 14: red('axis1', '%d instructions, at most 14' % len(b))
# axis 2: a fn that broadcasts, and stores no lane
for name, op in (('f32v4', 'shufps $0x0,%xmm0,%xmm0'), ('f64v4', 'unpcklpd %xmm0,%xmm0')):
    hit = [b for b in fns if op in b and not any(t.startswith('j') for t in b)]
    if not hit: red('axis2', 'no %s splat is a broadcast (%s)' % (name, op)); continue
    b = min(hit, key=len)
    if len(b) > 10: red('axis2', 'the %s splat is %d instructions, at most 10' % (name, len(b)))
    if any(t.startswith('lea ') for t in b): red('axis2', 'the %s splat takes an address' % name)
# axis 3: the column loop
loops = []
for i, (a, t) in enumerate(ins):
    m = re.match(r'^jmp 0x([0-9a-f]+)', t)
    j = at.get(int(m.group(1), 16)) if m else None
    if j is not None and j < i and i - j < 400:
        b = [x for _, x in ins[j:i + 1]]
        if sum('mulps' in x for x in b) >= 4 and sum('addps' in x for x in b) >= 3: loops.append(b)
if not loops: red('axis3', 'no loop holds four products and three sums')
else:
    b = min(loops, key=len)
    if any(t.startswith('call') for t in b): red('axis3', 'a splat is called')
    if sum('shufps' in t for t in b) != 4: red('axis3', '%d broadcasts, want 4' % sum('shufps' in t for t in b))
    if narrow_then_wide(b): red('axis3', 'narrow stores read back as 16 bytes: ' + narrow_then_wide(b))
    if len(b) > 110: red('axis3', '%d instructions, at most 110' % len(b))
if bad: sys.exit(1)
print('  axis1-3 ok: a builder of %d instructions, broadcasts from rax, a column of %d' % (len(b1[0]), len(b)))
PYEOF

F=tests/tcyr/crossos/simd_lane_build_and_read.tcyr
run() { # run <label> <env assignment or ->
  if [ "$2" = - ]; then "$CC" < "$F" > "$T/$1" 2> "$T/$1.err"; else env "$2" "$CC" < "$F" > "$T/$1" 2> "$T/$1.err"; fi
  r=$?
  if [ "$r" -ne 0 ] || [ ! -s "$T/$1" ]; then
    echo "FAIL simd_lane_build axis4: $F does not compile, $1 (exit $r)"; grep -v '^note:' "$T/$1.err" | head -3; FAIL=1; return 0
  fi
  chmod +x "$T/$1"; "$T/$1" > "$T/$1.out" 2>&1; r=$?
  if [ "$r" -ne 0 ] || ! grep -q ' passed, 0 failed' "$T/$1.out"; then
    echo "FAIL simd_lane_build axis4: $F is red, $1 (exit $r)"; grep 'FAIL' "$T/$1.out" | head -3; FAIL=1
  fi
  return 0
}
run default -
run ir3 CYRIUS_IR=3
run dce CYRIUS_DCE=1
run ir1 CYRIUS_IR=1
cmp -s "$T/default" "$T/ir1" || { echo "FAIL simd_lane_build axis4: CYRIUS_IR=1 does not emit the default build's bytes"; FAIL=1; }

[ "$FAIL" -eq 0 ] || exit 1
echo "  axis4 ok: the values by default, under CYRIUS_IR=3 and CYRIUS_DCE=1; CYRIUS_IR=1 the same bytes"
echo "PASS simd_lane_build: a vector built lane by lane is built in registers, by its shape"
exit 0
