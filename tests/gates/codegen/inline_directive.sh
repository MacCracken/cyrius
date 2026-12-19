#!/bin/sh
# inline_directive.sh — v6.5.63. `#inline` must actually inline, must say so when it cannot,
# and must not change results.
#
# WHY THIS GATE EXISTS. `#inline` had no handler anywhere in `src/` until v6.5.63: it lexed as
# a comment and did nothing, silently, while consumers wrote it. svara carries four markers in
# `src/formant.cyr` and its own `src/lod.cyr` records that adding one "moved `tract
# process_sample` by +0.7% -- noise" — a measurement of an optimisation that was not there.
# The failure mode of this feature is therefore NOT a crash; it is a directive that quietly
# reverts to doing nothing. A results-only test cannot see that (results are correct either
# way), so the gate has to assert the CODEGEN and the DIAGNOSTIC.
#
# ⭐ Axis 2 is what keeps the feature honest: a `#inline` that cannot be honoured must WARN.
# Without it, re-introducing "silently does nothing" is invisible again — the exact defect
# this directive was added to end, wearing a token.
#
# Correctness on every target lives in tests/tcyr/crossos/inline_directive.tcyr; the `callq`
# counts here are host-specific, which is why they are in a shell gate and not a .tcyr.
#
# Mutants (programs/dev/mutate.cyr), one per claim: the directive dropped from the admission test, its refusals
# unsaid, a `?` body replayed, a warning on a fn that was inlined, a replay whose result is lost.
# mutant: ignored src/frontend/parse/fn/def.cyr _fn_inline_decide "_INLINE_OK == 1 || _fn_inline_req == 1 ||" => "_INLINE_OK == 1 ||" -> "axis1: #inline removed no call sites"
# mutant: unsaid src/frontend/parse/fn/def.cyr _fn_inline_decide "if (_fn_inline_req == 1) {" => "if (_fn_inline_req == 2) {" -> "axis2: a 3-param #inline was silently ignored"
# mutant: question_replayed src/frontend/parse/fn/def.cyr _fn_inline_decide "if (st == 124) {" => "if (st == 0 - 124) {" -> "axis2: a #inline whose body holds a ? was replayed"
# mutant: warns_always src/frontend/parse/fn/def.cyr _fn_inline_decide "if (can_inline == 0) {\n                if (_inl_why == 1) {" => "if (can_inline < 2) {\n                if (_inl_why < 2) {" -> "axis2: an HONOURABLE #inline warned"
# mutant: result_lost src/frontend/parse/fn/inline.cyr _inl_body "_ret_box_f64(S, cfrs);" => "if (_is_simd_any(S, cfrs) == 0) { EMOVI(S, 0); }" -> "axis4: #inline CHANGED THE RESULT"
# mutant: asm_replayed src/frontend/parse/fn/def.cyr _fn_inline_decide "if (st == 48) {" => "if (st == 0 - 48) {" -> "axis2: a #inline whose body holds inline asm was replayed"
# mutant: literal_unchecked src/frontend/parse/fn/inline.cyr _inl_arg_ra "_check_int_lit_cstring_arg(S, fi, k, noff);" => "" -> "axis6: a literal, #inline"
# mutant: str_unchecked src/frontend/parse/fn/inline.cyr _inl_arg_ra "_check_str_cstring_arg(S, fi, k, noff);" => "" -> "axis6: a Str, #inline"
# mutant: caller_pure src/frontend/parse/fn/inline.cyr _inl_ctx "_cur_fn_is_pure = 0;" => "" -> "axis5: a #pure caller is not judged by its own calls alone"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: inline_directive: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: inline_directive: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL inline_directive: no compiler at $CC"; exit 1; }

# One fixture, generated twice: MARK becomes `#inline` or nothing. Identical otherwise, so the
# only variable is the directive.
cat > "$T/fix.tmpl" <<'EOF'
include "lib/syscalls.cyr"
var ST = 0;
MARK
fn A_f0(s) { return load64(s + 0); }
MARK
fn A_f1(s) { return load64(s + 8); }
MARK
fn A_f2(s) { return load64(s + 16); }
MARK
fn A_f3(s) { return load64(s + 24); }
MARK
fn A_f4(s) { return load64(s + 32); }
MARK
fn A_f5(s) { return load64(s + 40); }
MARK
fn A_f6(s) { return load64(s + 48); }
MARK
fn A_f7(s) { return load64(s + 56); }
fn main(): i64 {
    var b[64];
    var i = 0;
    while (i < 8) { store64(&b + i * 8, i + 1); i = i + 1; }
    ST = &b;
    var acc = 0;
    var k = 0;
    while (k < 1000000) {
        acc = acc + A_f0(ST) + A_f1(ST) + A_f2(ST) + A_f3(ST) + A_f4(ST) + A_f5(ST) + A_f6(ST) + A_f7(ST);
        k = k + 1;
    }
    syscall(60, acc % 251, 0, 0, 0, 0);
    return 0;
}
var e = main();
EOF
sed 's/^MARK$/#inline/' "$T/fix.tmpl" > "$T/yes.cyr"
sed 's/^MARK$//'        "$T/fix.tmpl" > "$T/no.cyr"
for n in yes no; do
  "$CC" < "$T/$n.cyr" > "$T/$n" 2>/dev/null || { echo "FAIL inline_directive: $n fixture did not compile"; exit 1; }
  chmod +x "$T/$n"
done

# ── axis 1 — the directive must remove call sites ───────────────────────────────────────────
CY=$(objdump -d "$T/yes" 2>/dev/null | grep -c 'call' || true)
CN=$(objdump -d "$T/no"  2>/dev/null | grep -c 'call' || true)
[ "$CN" -gt 0 ] || { echo "FAIL inline_directive axis1: could not count calls (objdump missing?)"; exit 1; }
if [ "$CY" -ge "$CN" ]; then
  echo "FAIL inline_directive axis1: #inline removed no call sites (with=${CY} without=${CN})."
  echo "  The directive has reverted to doing nothing — the exact defect it was added to end."
  exit 1
fi

# ── axis 2 — an UNHONOURABLE #inline must WARN, and an honourable one must NOT ──────────────
# Anti-vacuous pair: warning on everything, or on nothing, both fail here.
# `|| true`: grep -c prints 0 AND exits 1 on no match, and under `bash -e` the honourable fixture's
# `W_OK=$(mkw ..)` (0 warnings, the expected answer) ended the gate at rc 1 with no message.
mkw() { printf '%s\n' "$2" > "$T/w.cyr"; "$CC" < "$T/w.cyr" > /dev/null 2>"$T/w.err"; grep -c "#inline ignored" "$T/w.err" || true; }
W_ARITY=$(mkw arity 'include "lib/syscalls.cyr"
#inline
fn f3(a, b, c) { return a + b + c; }
fn main(): i64 { syscall(60, f3(1,2,3), 0,0,0,0); return 0; }
var e = main();')
W_CTL=$(mkw ctl 'include "lib/syscalls.cyr"
#inline
fn fc(a) { if (a > 1) { return 1; } return 0; }
fn main(): i64 { syscall(60, fc(5), 0,0,0,0); return 0; }
var e = main();')
# 6.6.20: a `*T` parameter keeps a fn off the replay (it lost its pointer step there), so the
# directive cannot be honoured and must say so — before 6.6.20 it was honoured, and miscompiled.
W_PTR=$(mkw ptr 'include "lib/syscalls.cyr"
var B[64];
#inline
fn fp(p: *i32) { return p + 1; }
fn main(): i64 { syscall(60, fp(&B) - &B, 0,0,0,0); return 0; }
var e = main();')
# 6.7.20: a `?` is control flow too — an early return, and a replay's return lands at the replay's end, where no
# frame drops the operand the expression had pushed (`3 + bx(x)?` handed the caller's next pop the 3). Before
# 6.7.20 the directive was honoured here, silently, and miscompiled (crossos/question_operand_precedence.tcyr I).
W_Q=$(mkw q 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
enum Bv { BOk(v); BErr(e); }
fn bx(x) { if (x == 0) { return BErr(7); } return BOk(x); }
#inline
fn fq(x) { return BOk(3 + bx(x)?); }
fn main(): i64 { alloc_init(); syscall(60, load64(fq(0)), 0,0,0,0); return 0; }
var e = main();')
W_OK=$(mkw ok 'include "lib/syscalls.cyr"
#inline
fn f2(a, b) { return a + b; }
fn main(): i64 { syscall(60, f2(20,22), 0,0,0,0); return 0; }
var e = main();')
[ "$W_ARITY" -ge 1 ] || { echo "FAIL inline_directive axis2: a 3-param #inline was silently ignored (no warning)"; exit 1; }
[ "$W_CTL" -ge 1 ]   || { echo "FAIL inline_directive axis2: a control-flow-bodied #inline was silently ignored (no warning)"; exit 1; }
[ "$W_PTR" -ge 1 ]   || { echo "FAIL inline_directive axis2: a #inline with a *T parameter was silently ignored (no warning)"; exit 1; }
[ "$W_Q" -ge 1 ]     || { echo "FAIL inline_directive axis2: a #inline whose body holds a ? was replayed (no warning) — its Err leaves the pushed operand"; exit 1; }
[ "$W_OK" -eq 0 ]    || { echo "FAIL inline_directive axis2: an HONOURABLE #inline warned — the warning is firing indiscriminately"; exit 1; }

# ── axis 5 — a replayed body is judged as its own fn's (6.7.23) ─────────────────────────────
# 6.7.23: inline asm reads its own fn's frame (`[rbp - 8]`, the first parameter); replayed it read the caller's, and the
# fn returned 0 for 5, silently. x86 bytes, so it is a gate row. `#inline` and the same shape as a small generic, which
# is replayed unasked.
W_ASM=$(mkw asm 'include "lib/syscalls.cyr"
#inline
fn rd(x) { asm { 0x48; 0x8B; 0x45; 0xF8; } }
fn gd<T>(x: T) { asm { 0x48; 0x8B; 0x45; 0xF8; } }
fn main(): i64 { var z = 9; var r = rd(5) * 10 + gd(6); syscall(60, r + 0 * z, 0,0,0,0); return 0; }
var e = main();')
"$CC" < "$T/w.cyr" > "$T/w" 2>/dev/null; chmod +x "$T/w"; R_ASM=0; "$T/w" || R_ASM=$?
[ "$W_ASM" -ge 1 ]   || { echo "FAIL inline_directive axis2: a #inline whose body holds inline asm was replayed (no warning)"; exit 1; }
[ "$R_ASM" -eq 56 ]  || { echo "FAIL inline_directive axis2: fns with an inline asm body gave $R_ASM, expected 56 — the asm read the caller's frame"; exit 1; }
# A `#pure` fn calling an `#inline` fn that calls an `#io` one was warned at the callee's line, about a call it does not
# make; the fn in between is not `#pure` and out of line says nothing. The call it does make to an `#io` fn still is.
# Values on every target: tests/tcyr/crossos/inline_body_context.tcyr.
cat > "$T/pure.cyr" <<'EOF'
include "lib/syscalls.cyr"
#io
fn io2(x) { return x + 1; }
#inline
fn mid(x) { return io2(x); }
#pure
fn p1(x): i64 { var r = mid(x); return r; }
#pure
fn p2(x): i64 { var r = io2(x); return r; }
fn main(): i64 { syscall(60, p1(4) + p2(4), 0, 0, 0, 0); return 0; }
var e = main();
EOF
"$CC" < "$T/pure.cyr" > "$T/pure" 2> "$T/pure.err" || { echo "FAIL inline_directive axis5: the #pure probe did not compile"; exit 1; }
[ "$(grep -c "#pure fn calls" "$T/pure.err" || true)" -eq 1 ] && grep -q ":9:29: #pure fn calls #io fn 'io2'" "$T/pure.err" || {
  echo "FAIL inline_directive axis5: a #pure caller is not judged by its own calls alone:"; grep "warning" "$T/pure.err"; exit 1; }

# ── axis 6 — a replayed call's arguments meet the call's own checks (6.7.23) ────────────────
# An integer literal into a `: cstring` parameter is refused and a Str into one warned, where the call was written out;
# with `#inline` on the callee, or a small generic, neither was said and the number was read as an address.
argchk() { # <label> <callee's definition> <argument> <expected line>
  printf 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/str.cyr"\n%s\nfn main(): i64 { alloc_init(); var q: Str = str_from("a"); return fc(%s); }\nvar e = main();\nsyscall(60, e);\n' "$2" "$3" > "$T/c.cyr"
  "$CC" < "$T/c.cyr" > /dev/null 2> "$T/c.err" || true
  [ "$(grep -cF "$4" "$T/c.err" || true)" -eq 1 ] || { echo "FAIL inline_directive axis6: $1: expected once: $4"; grep -E "error|warning" "$T/c.err"; exit 1; }
}
INL=$(printf '#inline\nfn fc(s: cstring): i64 { return load8(s); }')
CPY=$(printf '#inline\nfn fc(s: cstring): i64 { return load8(s) + load8(s); }')
GEN='fn fc<T>(s: cstring, x: T): i64 { return load8(s); }'
argchk "a literal, #inline" "$INL" 65 "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a literal, copied" "$CPY" 65 "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a literal, a small generic" "$GEN" "65, 1" "passing integer literal 65 to 'fc' which expects a cstring"
argchk "a Str, #inline" "$INL" q "passing Str-typed 'q' to 'fc' which expects a cstring"
argchk "a Str, a small generic" "$GEN" "q, 1" "passing Str-typed 'q' to 'fc' which expects a cstring"

# ── axis 4 — CONTROL: results must be identical with and without, and right ─────────────────
# 1,000,000 x (1 + .. + 8) = 36,000,000, mod 251 = 74. Until 6.7.22 the fixture exited `acc & 0xFF`, which is 0 for
# that sum: an inlined load reading zero, or an empty fixture, gave the same 0. It ran after the
# timing axis, which read a wrong load's slow run as "bought nothing". CHANGELOG [6.7.22]
RY=0; "$T/yes" || RY=$?
RN=0; "$T/no"  || RN=$?
[ "$RN" -eq $((36000000 % 251)) ] || { echo "FAIL inline_directive axis4: the fixture WITHOUT the directive exits ${RN}, expected $((36000000 % 251))"; exit 1; }
[ "$RY" -eq "$RN" ] || { echo "FAIL inline_directive axis4: #inline CHANGED THE RESULT (with=${RY} without=${RN})"; exit 1; }

# ── axis 3 — it must be worth something. Ratio, measured back-to-back. ──────────────────────
best() { b=999999; r=0; while [ $r -lt 5 ]; do s=$(date +%s%N); "$1"; e=$(date +%s%N); m=$(( (e - s) / 1000000 )); [ $m -lt $b ] && b=$m; r=$((r + 1)); done; echo $b; }
TY=$(best "$T/yes"); TN=$(best "$T/no")
if [ "$TN" -ge 4 ]; then
  P=$(( TY * 100 / TN ))
  # Measured at v6.5.63: 20.84 ms -> 6.04 ms = 29 %. Bound 70 % leaves wide headroom while
  # still failing if the directive degrades to a no-op (which would read ~100 %).
  if [ "$P" -ge 70 ]; then
    echo "FAIL inline_directive axis3: #inline bought nothing — ${TY}ms vs ${TN}ms (${P}%, bound 70%)."
    exit 1
  fi
else
  P="skipped(too-fast)"
fi

echo "PASS inline_directive: calls ${CN}->${CY} · warns on unhonourable, silent on honourable · ${TY}ms vs ${TN}ms (${P}%) · results identical (${RY})"
exit 0
