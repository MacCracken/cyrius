#!/bin/sh
# v6.4.8 (SIMD Phase 4 R1) — verify the f32v8 256-bit AVX2 emitter (EMIT_F32V8_LOOP)
# produces the EXACT VEX bytes. There is no in-tree VEX oracle (decode.cyr explicitly
# excludes AVX/VEX), and the value-checking simd_f32v8.tcyr only exercises the AVX2 path
# at runtime on an AVX2 host (else it takes the SSE fallback). This gate disassembles the
# emitted bytes REGARDLESS of the host CPU — catching a vvvv/opcode byte-order typo (the
# invisible wrong-register class the CLAUDE.md closeout warns about) even on non-AVX2 CI.
# All expected encodings were assembled + round-trip-verified with llvm-mc.
# 6.7.21 (test-suite pass B): an output objdump cannot read because it is not an ELF at all (a
# compiler that emitted nothing) is a FAIL; only a real ELF objdump cannot disassemble is a SKIP.
# The compiler is $CYCC (the tree's build/cycc by default). CHANGELOG [6.7.21]
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: simd_f32v8_disasm: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: no compiler at $CC"; exit 77; }
# the probe binary must be a non-empty ELF before objdump's verdict means anything
elf_or_fail() {
    [ "$(head -c 4 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] \
        || { echo "FAIL: simd_f32v8_disasm: the probe compiled (rc 0) to $(wc -c < "$1") bytes that are not an ELF"; exit 1; }
}
command -v objdump >/dev/null 2>&1 || { echo "SKIP: objdump not available"; exit 77; }
T=$(mktemp) && [ -f "$T" ] || { echo "FAIL: simd_f32v8_disasm: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
B=$(mktemp) && [ -f "$B" ] || { echo "FAIL: simd_f32v8_disasm: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
D=$(mktemp) && [ -f "$D" ] || { echo "FAIL: simd_f32v8_disasm: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$B" "$D"' EXIT

cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var a[32]; var b[32]; var c[32]; var r[32];
    f32v8_add(&r, &a, &b, 8);
    f32v8_sub(&r, &a, &b, 8);
    f32v8_mul(&r, &a, &b, 8);
    f32v8_fma(&r, &a, &b, &c, 8);
    var dsum = f32v8_dot(&a, &b, 8);
    return load32(&r) + dsum;
}
var ec = main();
syscall(60, ec);
EOF
"$CC" < "$T" > "$B" 2>/dev/null || { echo "FAIL: f32v8 disasm probe did not compile"; exit 1; }
elf_or_fail "$B"
objdump -d "$B" 2>/dev/null > "$D" || { echo "SKIP: objdump could not disassemble"; exit 77; }

# Each check requires the EXACT bytes AND the intended mnemonic on the same line —
# proving byte sequence X decodes to instruction Y (a vvvv typo would decode to a
# different %ymm register and this would miss it).
check() {
    grep -qiE "$1" "$D" || { echo "FAIL: missing $2  (expected bytes: $1)"; exit 1; }
}
check "c5 fc 10 04 b2 *[[:space:]]+vmovups.*ymm0" "vmovups ymm0,[rdx+rsi*4] load"
check "c5 fc 10 0c b2 *[[:space:]]+vmovups.*ymm1" "vmovups ymm1,[rdx+rsi*4] load"
check "c5 fc 58 c1 *[[:space:]]+vaddps.*ymm"      "vaddps ymm0,ymm0,ymm1"
check "c5 fc 5c c1 *[[:space:]]+vsubps.*ymm"      "vsubps ymm0,ymm0,ymm1"
check "c5 fc 59 c1 *[[:space:]]+vmulps.*ymm"      "vmulps ymm0,ymm0,ymm1"
check "c5 fc 11 04 b2 *[[:space:]]+vmovups.*ymm0" "vmovups [rdx+rsi*4],ymm0 store"
check "c5 f8 77 *[[:space:]]+vzeroupper"          "vzeroupper (AVX/SSE transition guard)"
# R2 (v6.4.9): the 3-byte VEX (C4) fma + the 8-lane dot reduce.
check "c4 e2 7d b8 d1 *[[:space:]]+vfmadd231ps.*ymm"  "vfmadd231ps ymm (FMA3, 3-byte VEX)"
check "c4 e3 7d 19 d1 01 *[[:space:]]+vextractf128"   "vextractf128 xmm1,ymm2,1 (3-byte VEX + imm8)"
check "c5 e8 58 d1 *[[:space:]]+vaddps.*xmm"          "vaddps xmm2,xmm2,xmm1 (L=0 128-bit fold)"

# A literal count of 8 (every call above) emits NO scalar tail (6.7.19): the lib wrappers keep
# their bytes and size.
if grep -qiE "48 83 e9 07 |f3 0f 10 04 b2|48 83 c6 01 " "$D"; then
    echo "FAIL: a literal count of 8 emitted the scalar tail (sub rcx,7 / movss / add rsi,1) — the multiple-of-8 skip is gone"; exit 1
fi

# 6.7.19 — a RUN-TIME count: the ymm loop runs while i + 8 <= n (rcx = n - 7) and a scalar loop
# finishes i < n after the vzeroupper (issues/archived/2026-11-06-f64v-builtins-no-scalar-tail.md: the
# loop ran while i < n, so n rounded up to 8). The fma tail stays FUSED (vfmadd231ss), so every
# lane of one call rounds once.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var a[64]; var b[64]; var c[64]; var r[64];
    var n = load64(&a);
    f32v8_add(&r, &a, &b, n);
    f32v8_fma(&r, &a, &b, &c, n);
    var dsum = f32v8_dot(&a, &b, n);
    return load32(&r) + dsum;
}
var ec = main();
syscall(60, ec);
EOF
"$CC" < "$T" > "$B" 2>/dev/null || { echo "FAIL: f32v8 run-time-count probe did not compile"; exit 1; }
elf_or_fail "$B"
objdump -d "$B" 2>/dev/null > "$D" || { echo "SKIP: objdump could not disassemble"; exit 77; }
check "48 83 e9 07 *[[:space:]]+sub.*0x7.*rcx"        "sub rcx,7 (the ymm loop stops while 8 lanes remain)"
check "48 83 c1 07 *[[:space:]]+add.*0x7.*rcx"        "add rcx,7 (n restored for the scalar tail)"
check "48 83 c6 01 *[[:space:]]+add.*0x1.*rsi"        "add rsi,1 (the scalar tail's step)"
check "f3 0f 10 04 b2 *[[:space:]]+movss.*xmm0"       "movss xmm0,[rdx+rsi*4] (tail load)"
check "f3 0f 10 14 b2 *[[:space:]]+movss.*xmm2"       "movss xmm2,[rdx+rsi*4] (fma tail accumulator)"
check "f3 0f 11 04 b2 *[[:space:]]+movss.*xmm0"       "movss [rdx+rsi*4],xmm0 (add tail store)"
check "f3 0f 11 14 b2 *[[:space:]]+movss.*xmm2"       "movss [rdx+rsi*4],xmm2 (fma tail store)"
check "f3 0f 58 c1 *[[:space:]]+addss"                "addss xmm0,xmm1 (add tail)"
check "c4 e2 79 b9 d1 *[[:space:]]+vfmadd231ss"       "vfmadd231ss xmm2,xmm0,xmm1 (fused fma tail, VEX.128)"
check "f3 0f 59 c1 *[[:space:]]+mulss"                "mulss xmm0,xmm1 (dot tail)"
check "f3 0f 58 d0 *[[:space:]]+addss"                "addss xmm2,xmm0 (dot tail into the reduced sum)"
NVZ=$(awk '/vzeroupper/ { v = 1; next } v && /48 83 c1 07/ { n++ } { v = 0 } END { print n + 0 }' "$D")
[ "$NVZ" -ge 2 ] || { echo "FAIL: only $NVZ scalar tails start right after a vzeroupper (want >= 2: add, fma)"; exit 1; }

echo "PASS: f32v8 256-bit AVX2 emits exact VEX bytes (vmovups/vaddps/vsubps/vmulps/vfmadd231ps/vextractf128 ymm + vzeroupper)"
echo "PASS: f32v8 exact n — a run-time count gets the scalar tail after the vzeroupper; a literal 8 gets none"
