#!/bin/sh
# Gate: the linear-scan register allocator TIME-SHARES registers, safely.
#
# WHAT WAS WRONG (v5.6.20 → v6.5.34). A Poletto-Sarkar linear-scan picker has shipped and
# been default-on for every function since v5.6.21, and it computes real live intervals
# (`ra_first` / `ra_last`). It could never use them, for TWO independent reasons — and the
# roadmap's long-standing "the cross-BB defect is ONE line" framing named only the first:
#
#   1. Every interval's end was force-set to the function end, so the expire step never
#      fired. That line was NOT an oversight: v5.6.22 put it there because naive
#      time-sharing is UNSOUND across a backward edge — when the picker reuses a register
#      for a later interval, a JMP_BACK into a position inside an EARLIER interval re-reads
#      the register expecting the earlier value and finds the later one. Reverting that one
#      line ALONE reintroduces the miscompile: measured at v6.5.35, naive expire fails
#      **69 of the 282 corpus tests**, across 13 buckets (crypto 13, formats 11, text 10,
#      stdlib 8, derive 8 …). Anyone who reads "one line" and deletes it will ship that.
#
#   2. `picked` counted assignments over the whole FUNCTION's lifetime and was capped at
#      `_cur_fn_regalloc` (5). So once five locals had EVER received a register, every later
#      interval was blocked regardless of how many registers expire had just freed. Fixing
#      (1) alone therefore changed **not one byte** of any consumer program's output —
#      json_engine, math_pack_integration and sakshi_full all compiled byte-identical. The
#      knob's own comment already documented `-1 = uncapped`; the code did not implement it.
#
# THE FIX. `RA_SCAN_LOOPS` (src/backend/x86/decode.cyr) finds the backward edges in a
# function's emitted range; `_ra_loop_extend` (parse/fn/body_pass.cyr) extends an interval overlapping
# a loop body to that loop's branch, to a fixpoint for nesting; and the lifetime cap now
# applies only when the bisection knob asks for it. Simultaneity is enforced where it
# belongs — by `free_r == -1` falling through to the spill heuristic.
#
# ⚠ FAIL-SAFE: `RA_SCAN_LOOPS` returns -1 for an undecodable range or more edges than the
# cap, and -1 means "no information", NOT "no loops". The caller must then extend to the
# whole function, i.e. exactly the pre-v6.5.35 behaviour. A partial edge list would be worse
# than none — the picker would time-share across precisely the loop the scan failed to see.
#
# 6.8.0 — AXIS 5: THE FLOAT REGISTER CLASS EXTENDS ITS INTERVALS THE SAME WAY. Float locals time-share xmm6-xmm15
# (parse/fn/body_pass.cyr `_fr_pick`, with its own walk's backward branches): an f64 whose last textual reference is
# inside a loop body, read again at the body's top, must keep its register past that reference — a later float local
# in the body would otherwise take it, and the next iteration read that one's value (213 for 108).
# mutant: freg_xbb_no_loop_extension src/frontend/parse/fn/body_pass.cyr _fr_pick "if (_frs_bn > 0) { e = _ra_loop_extend" => "if (_frs_bn < 0) { e = _ra_loop_extend" -> "a float register lives across the loop"
#
# 6.8.0 — AXES 6 AND 7: A MATCH IS A MOVE ONLY WHERE AN INSTRUCTION STARTS. The picker's reference scan reads a byte at
# a time; `_ra_scan_aligned` (parse/fn/body_pass.cyr) proves each match is an instruction with the loop finder's walk,
# and bars every candidate of a fn the walk cannot read to its end. Axis 7: an instruction's last byte 0x48 joined to
# a 32-bit move (`add rax, 0x48; mov [rbp+d], eax`) reads as a 64-bit store, and its rewrite gave `add rax, 0x49; mov
# esp, eax` — a SIGSEGV through 6.7.24 — in a plain fn, in one holding an x87 instruction, in one holding an AVX
# instruction (run only where the CPU has AVX2; NOT RUN by name elsewhere) and in one the walk cannot read (65 switch
# tables, past `_dw_begin`'s 64: every candidate barred). Each the oracle (the picker off) and 43. Axis 6: the walk
# steps over x87 (the length decoder's since 6.8.6) and VEX (x86/decode.cyr `_rasl_xlen`), so a fn holding one
# keeps its locals in registers — x87 (f64_ln), and VEX in each length shape the backend emits: C5 with vzeroupper's
# missing ModR/M (f64v256_add), map 0F's imm8 (f64v256_abs's vpsrlq), C4 map 0F38 (f64v256_scale's vbroadcastsd), C4
# map 0F3A's imm8 (f64v256_dot's vextractf128); a wrong length desyncs the walk and bars them all (static: these are
# compiled, not run). Their mutants: tests/data/mutants/regalloc_literal_bytes.txt.
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: regalloc_cross_bb: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: regalloc_cross_bb: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

# Count `mov r64,[rbp+disp32]` / `mov [rbp+disp32],r64` — the frame accesses the picker
# rewrites into register moves. Fewer = more locals resident.
frame_movs() {
    od -An -v -tx1 "$1" 2>/dev/null | tr -s ' ' '\n' | { grep -v '^$' || true; } | awk '
        { b[NR]=$1 }
        END { n=0; for (i=1; i<=NR-2; i++)
                if (b[i]=="48" && (b[i+1]=="8b" || b[i+1]=="89") && b[i+2]=="85") n++
              print n }'
}

# A probe's exit code. 6.7.22: an empty output runs as an empty shell script and exits 0, the answer
# axes 1 and 3 want, and holds no frame access, so a refused default build passed both.
ran() {
    if [ -s "$1" ]; then r=0; "$1" >/dev/null 2>&1 || r=$?; echo "$r"; else echo "no program (the compile was refused)"; fi
}

# ── AXIS 1: time-sharing is LIVE, and the old behaviour is exactly reproducible.
# Twelve locals with disjoint live ranges against five callee-saved registers: impossible to
# hold simultaneously, trivial to time-share. `CYRIUS_REGALLOC_PICKER_CAP=5` restores the
# pre-v6.5.35 lifetime cap, which makes this a self-contained A/B needing no second binary.
cat > "$D/ts.cyr" <<'EOF'
fn t(): i64 {
    var acc = 0;
    var a1 = 1; var b1 = 2; acc = acc + a1 * b1 + a1 + b1;
    var a2 = 3; var b2 = 4; acc = acc + a2 * b2 + a2 + b2;
    var a3 = 5; var b3 = 6; acc = acc + a3 * b3 + a3 + b3;
    var a4 = 7; var b4 = 8; acc = acc + a4 * b4 + a4 + b4;
    var a5 = 9; var b5 = 10; acc = acc + a5 * b5 + a5 + b5;
    var a6 = 11; var b6 = 12; acc = acc + a6 * b6 + a6 + b6;
    return acc;
}
var r = t();
syscall(60, r - 400);
EOF
echo "axis 1 — disjoint intervals time-share a register file too small to hold them:"
"$CC" < "$D/ts.cyr" > "$D/ts_def" 2>/dev/null || true; chmod +x "$D/ts_def" 2>/dev/null
CYRIUS_REGALLOC_PICKER_CAP=5 "$CC" < "$D/ts.cyr" > "$D/ts_cap" 2>/dev/null || true; chmod +x "$D/ts_cap" 2>/dev/null
check "default build is CORRECT" 0 "$(ran "$D/ts_def")"
check "capped build is correct too" 0 "$(ran "$D/ts_cap")"
fm_def=$(frame_movs "$D/ts_def")
fm_cap=$(frame_movs "$D/ts_cap")
echo "    frame accesses: default=$fm_def  PICKER_CAP=5=$fm_cap"
# ANTI-VACUOUS: the capped build must actually have some, or "fewer" is meaningless.
if [ "$fm_cap" -gt 0 ]; then check "premise: the capped build spills to the frame" "yes" "yes"
else check "premise: the capped build spills to the frame" "yes" "no"; fi
if [ -s "$D/ts_def" ] && [ "$fm_def" -lt "$fm_cap" ]; then check "time-sharing reduces frame accesses" "yes" "yes"
else check "time-sharing reduces frame accesses" "yes" "no"; fi

# ── AXIS 2: the loop shapes naive expire miscompiles. These are ORDINARY corpus tests that
# passed throughout — under naive time-sharing they fail with wrong answers, not crashes,
# which is what makes the hazard worth a gate rather than a comment. One representative per
# affected bucket; the full mutation result is 69 of 282.
echo "axis 2 — loop-heavy corpus shapes stay correct (naive expire fails 69 of 282):"
for t in keccak sha1 fmt_i64_min thread_safety large_input chrono_datetime; do
    src=$(find tests/tcyr -name "$t.tcyr" | head -1)
    # An unmatched find must fail loudly: cycc on EMPTY stdin exits 0 and emits a runnable
    # binary, so a missing fixture would score a fake PASS (the v6.5.11 lesson).
    if [ -z "$src" ]; then check "$t (source found)" "yes" "no"; continue; fi
    "$CC" < "$src" > "$D/$t.bin" 2>/dev/null || { check "$t compiles" 0 1; continue; }
    chmod +x "$D/$t.bin"
    # 6.6.11: graded by the ONE tcyr rule, not the exit code alone — a miscompile that skips
    # or truncates the body (or prints `1 failed` and exits 0) must not read as correct. When
    # the source calls assert_summary(, the LAST `N passed, M failed` line must exist with
    # N >= 1 and M == 0, and the exit code must be 0. 6.7.21: a summary of `0 passed, 0 failed,
    # K skipped` (every row an assert_skip) is a SKIP — here, where each file is a row the gate
    # needs run, a failure named as such (N counts real passes only).
    ec=0; timeout 90 "$D/$t.bin" > "$D/$t.out" 2>&1 || ec=$?
    sl=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$D/$t.out" | tail -1)
    np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
    nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
    nk=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, [0-9][0-9]* failed, \([0-9][0-9]*\) skipped.*/\1/p')
    v="ok"
    if [ "$ec" != 0 ]; then v="exit $ec"
    elif [ "$np" = 0 ] && [ "$nf" = 0 ] && [ -n "$nk" ] && [ "$nk" -gt 0 ]; then v="SKIP (no real assertion on this host)"
    elif grep -q 'assert_summary(' "$src"; then
        if [ -z "$np" ] || [ -z "$nf" ]; then v="no assert summary"
        elif [ "$np" -lt 1 ]; then v="0 assertions"
        elif [ "$nf" -ne 0 ]; then v="$nf failed"
        fi
    fi
    check "$t" "ok" "$v"
done

# ── AXIS 3: a loop that reuses a register inside its body — the v5.6.22 shape, reduced.
# The outer accumulator must survive the inner loop even though the inner locals are hotter
# and come later in the interval order.
cat > "$D/loop.cyr" <<'EOF'
fn t(): i64 {
    var total = 0;
    var i = 0;
    while (i < 40) {
        var p = i * 2;
        var q = p + 1;
        var r = q * 3;
        var s = r - p;
        var u = s + q;
        var v = u * 2;
        total = total + v - u - s - r - q - p;
        i = i + 1;
    }
    return total;
}
var z = t();
syscall(60, z + 6360);
EOF
# ⚠ ORACLE-BASED, deliberately. An earlier draft asserted a hand-computed constant and went
# red on the author's arithmetic while both builds AGREED — which would have read as a
# miscompile in this exact gate. `CYRIUS_REGALLOC_PICKER_CAP=0` disables the picker entirely,
# so it is a reference implementation for the same source: compare the two AND pin the value,
# so a wrong constant can never masquerade as a codegen bug again.
echo "axis 3 — a value live across a loop body is not handed to a later interval:"
"$CC" < "$D/loop.cyr" > "$D/loop.bin" 2>/dev/null || true; chmod +x "$D/loop.bin" 2>/dev/null
rc_on=$(ran "$D/loop.bin")
CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/loop.cyr" > "$D/loop_off.bin" 2>/dev/null || true
chmod +x "$D/loop_off.bin" 2>/dev/null
rc_off=$(ran "$D/loop_off.bin")
check "regalloc ON agrees with regalloc OFF (the oracle)" "$rc_off" "$rc_on"
check "and the shared answer is the correct one" 0 "$rc_off"
# The fixture is only meaningful if the picker actually engaged on it.
fm_on=$(frame_movs "$D/loop.bin")
fm_off=$(frame_movs "$D/loop_off.bin")
echo "    frame accesses: regalloc ON=$fm_on  OFF=$fm_off"
if [ -s "$D/loop.bin" ] && [ "$fm_on" -lt "$fm_off" ]; then check "premise: the picker engaged on this loop" "yes" "yes"
else check "premise: the picker engaged on this loop" "yes" "no"; fi

# ── AXIS 5 (6.8.0): a float interval across a backward branch.
cat > "$D/floop.cyr" <<'FLOOP'
fn t(): i64 {
    var acc: f64 = 0.5;
    var g = 0;
    var i = 0;
    while (i < 30) {
        g = g + f64_to(acc);
        var a1: f64 = f64_from(i) * 0.5;
        acc = acc + a1;
        var b1: f64 = a1 * 3.0 + 1.0;
        var b2: f64 = b1 * 0.25 + a1;
        g = g + f64_to(b2);
        i = i + 1;
    }
    return g;
}
var z = t();
syscall(60, z & 255);
FLOOP
echo "axis 5 — a float register lives across the loop its local is read in:"
"$CC" < "$D/floop.cyr" > "$D/floop.bin" 2>/dev/null || true; chmod +x "$D/floop.bin" 2>/dev/null
CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/floop.cyr" > "$D/floop_off.bin" 2>/dev/null || true; chmod +x "$D/floop_off.bin" 2>/dev/null
check "a float register lives across the loop (regalloc ON agrees with OFF)" "$(ran "$D/floop_off.bin")" "$(ran "$D/floop.bin")"
check "and the shared answer is the correct one" 108 "$(ran "$D/floop_off.bin")"
nfr=$(CYRIUS_REGALLOC_DUMP=1 "$CC" < "$D/floop.cyr" 2>&1 > /dev/null | grep -c '^fr:')
if [ "$nfr" -ge 3 ]; then check "premise: the float class gave the three f64 locals registers" "yes" "yes"
else check "premise: the float class gave the three f64 locals registers" "yes" "no ($nfr)"; fi

# ── AXIS 6 (6.8.0): a fn holding an x87 instruction keeps its locals in registers.
cat > "$D/x87.cyr" <<'X87'
var LN: f64 = 0.0;
fn t(n: i64): i64 {
    var acc = 0;
    var i = 0;
    LN = f64_ln(f64_from(n));
    while (i < n) {
        acc = acc + i * 3;
        i = i + 1;
    }
    return acc;
}
syscall(60, t(10) & 255);
X87
echo "axis 6 — a fn holding an x87 instruction keeps its locals in registers:"
"$CC" < "$D/x87.cyr" > "$D/x87.bin" 2>/dev/null || true; chmod +x "$D/x87.bin" 2>/dev/null
CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/x87.cyr" > "$D/x87_off.bin" 2>/dev/null || true; chmod +x "$D/x87_off.bin" 2>/dev/null
check "the x87 fn (regalloc ON agrees with OFF)" "$(ran "$D/x87_off.bin")" "$(ran "$D/x87.bin")"
check "and the shared answer is the correct one" 135 "$(ran "$D/x87_off.bin")"
# ANTI-VACUOUS: f64_ln must still be the x87 `fldln2; fxch; fyl2x` here, or the row tests nothing.
if od -An -v -tx1 "$D/x87.bin" 2>/dev/null | tr -d ' \n' | grep -q 'd9edd9c9d9f1'; then
    check "premise: the fn holds an x87 instruction" "yes" "yes"
else check "premise: the fn holds an x87 instruction" "yes" "no"; fi
# Each probe below is the x87 one's fn with its f64_ln line swapped for an AVX kernel, so each must take as many frame
# accesses out as the twin with NO such line (`plain`): a walk that went out of step and came back would still read
# the fn to its end, but miss a real move and bar its local — fewer taken out. Derived, never quoted.
sed 's/^    LN = f64_ln(f64_from(n));$/    LN = 0.0;/' "$D/x87.cyr" > "$D/plain.cyr"
"$CC" < "$D/plain.cyr" > "$D/plain.bin" 2>/dev/null || true
CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/plain.cyr" > "$D/plain_off.bin" 2>/dev/null || true
k_twin=$(( $(frame_movs "$D/plain_off.bin") - $(frame_movs "$D/plain.bin") ))
if [ -s "$D/plain.bin" ] && [ "$k_twin" -gt 0 ]; then check "premise: the twin without an x87 / AVX line keeps its locals ($k_twin)" "yes" "yes"
else check "premise: the twin without an x87 / AVX line keeps its locals ($k_twin)" "yes" "no"; fi
kept_regs() {   # kept_regs <label> <on.bin> <off.bin>: as many frame accesses taken out as the twin's
    k_on=$(frame_movs "$2"); k_off=$(frame_movs "$3")
    echo "    frame accesses: regalloc ON=$k_on  OFF=$k_off  (the twin takes out $k_twin)"
    if [ -s "$2" ] && [ $((k_off - k_on)) -eq "$k_twin" ]; then check "$1" "yes" "yes"; else check "$1" "yes" "no"; fi
}
kept_regs "a fn holding an x87 instruction keeps its locals in registers" "$D/x87.bin" "$D/x87_off.bin"
# The probes include nothing (the kernels and f64_ln are builtins): `frame_movs` counts the whole binary, so a library
# fn's picks would hide whether THIS fn kept its registers.
vex_probe() {   # vex_probe <name> <the line holding the AVX kernel>: compiled ON and OFF, not run
    { echo 'var AV: f64[8];'
      echo 'var AW: f64[8];'
      echo 'var LN: f64 = 0.0;'
      echo 'fn t(n: i64): i64 {'
      echo '    var acc = 0;'
      echo '    var i = 0;'
      echo "    $2"
      echo '    while (i < n) {'
      echo '        acc = acc + i * 3;'
      echo '        i = i + 1;'
      echo '    }'
      echo '    return acc;'
      echo '}'
      echo 'syscall(60, t(10) & 255);'; } > "$D/$1.cyr"
    "$CC" < "$D/$1.cyr" > "$D/$1.bin" 2>/dev/null || true
    CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/$1.cyr" > "$D/$1_off.bin" 2>/dev/null || true
}
vex_probe vadd 'f64v256_add(&AW, &AV, &AV, 4);'
kept_regs "a fn holding f64v256_add (C5, vzeroupper) keeps its locals in registers" "$D/vadd.bin" "$D/vadd_off.bin"
vex_probe vabs 'f64v256_abs(&AW, &AV, 4);'
kept_regs "a fn holding f64v256_abs (map 0F imm8) keeps its locals in registers" "$D/vabs.bin" "$D/vabs_off.bin"
vex_probe vscale 'f64v256_scale(&AW, &AV, f64_from(3), 4);'
kept_regs "a fn holding f64v256_scale (C4, map 0F38) keeps its locals in registers" "$D/vscale.bin" "$D/vscale_off.bin"
vex_probe vdot 'LN = f64v256_dot(&AW, &AV, 4);'
kept_regs "a fn holding f64v256_dot (C4, map 0F3A imm8) keeps its locals in registers" "$D/vdot.bin" "$D/vdot_off.bin"

# ── AXIS 7 (6.8.0): an instruction's last byte joined to a 32-bit move is no move.
# x's false store is harm only in r12 (`add rax, 0x49; mov esp, eax`), so a has to hold rbx. Neither may end in a store
# that nobody reads with a call before it: that is a wipe, and keeps a local out of the registers (6.8.8, parse/fn/wipe.cyr).
straddle_probe() {   # straddle_probe <name> <a line put in the fn before x's first store> [read]: x is a u32, and is read last
    st=i32; rl=''
    [ "${3:-}" != read ] || { st=u32; rl='    store64(&GB + 72, p); var y = x; a = a + y - 77;'; }
    { echo 'var AV: f64[4];'
      echo 'var AW: f64[4];'
      echo 'var LN: f64 = 0.0;'
      echo 'var GB[16];'
      echo 'fn h(v: i64): i64 { return v + 1; }'
      echo 'fn g(p: i64): i64 {'
      echo '    var a = p * 3;'
      echo "    $2"
      echo "    var x: $st = p + 72;"
      echo '    a = a + p;'
      echo '    x = p + 72;'
      echo "$rl"
      echo '    a = a + h(p);'
      echo '    return a + h(a);'
      echo '}'
      echo 'syscall(60, g(5) & 255);'; } > "$D/$1.cyr"
    "$CC" < "$D/$1.cyr" > "$D/$1.bin" 2>/dev/null || true; chmod +x "$D/$1.bin" 2>/dev/null
    CYRIUS_REGALLOC_PICKER_CAP=0 "$CC" < "$D/$1.cyr" > "$D/$1_off.bin" 2>/dev/null || true
    chmod +x "$D/$1_off.bin" 2>/dev/null
}
echo "axis 7 — an instruction's last byte joined to a 32-bit move is not a 64-bit move:"
straddle_probe tail 'a = a + 0;'
check "an instruction's tail in a plain fn (regalloc ON agrees with OFF)" "$(ran "$D/tail_off.bin")" "$(ran "$D/tail.bin")"
check "and the shared answer is the correct one" 53 "$(ran "$D/tail_off.bin")"
straddle_probe tail87 'LN = f64_ln(f64_from(p));'
check "an instruction's tail in a fn holding an x87 instruction (regalloc ON agrees with OFF)" \
  "$(ran "$D/tail87_off.bin")" "$(ran "$D/tail87.bin")"
check "and the shared answer is the correct one" 53 "$(ran "$D/tail87_off.bin")"
if grep -qw avx2 /proc/cpuinfo 2>/dev/null; then
    straddle_probe tailavx 'f64v256_add(&AW, &AV, &AV, 4);'
    check "an instruction's tail in a fn holding an AVX instruction (regalloc ON agrees with OFF)" \
      "$(ran "$D/tailavx_off.bin")" "$(ran "$D/tailavx.bin")"
    check "and the shared answer is the correct one" 53 "$(ran "$D/tailavx_off.bin")"
else
    echo "  NOT RUN: an instruction's tail in a fn holding an AVX instruction — no AVX2 on this CPU"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
# A fn the walk cannot read: more switch jump tables than `_dw_begin` follows (64), so every candidate is barred. The wipe's
# rule alone bars each local there that ends in a store: x is read last, right behind a
# store at offset 72: `mov [rcx + 72], rax` + `mov eax, [x]`, 48 89 41 48 8B 85.
sw=''
j=0
while [ $j -lt 65 ]; do
    sw="$sw    switch (p) { case 0: { s = s + 1; } case 1: { s = s + 2; } case 2: { s = s + 3; } case 3: { s = s + 4; } }
"
    j=$((j + 1))
done
straddle_probe tailsw "var s = 0;
$sw    a = a + s;" read
check "an instruction's tail in a fn the walk cannot read (65 switch tables) (regalloc ON agrees with OFF)" \
  "$(ran "$D/tailsw_off.bin")" "$(ran "$D/tailsw.bin")"
check "and the shared answer is the correct one" 53 "$(ran "$D/tailsw_off.bin")"
# ANTI-VACUOUS: the fn really is one the walk gives up on — its candidates all barred, so no register given out.
if [ -s "$D/tailsw.bin" ] && [ "$(frame_movs "$D/tailsw.bin")" = "$(frame_movs "$D/tailsw_off.bin")" ]; then
    check "premise: the 65-switch fn's candidates are all barred (no frame access removed)" "yes" "yes"
else check "premise: the 65-switch fn's candidates are all barred (no frame access removed)" "yes" "no"; fi

# ── AXIS 4: the capstone. A compiler this pass rewrote must still reproduce itself
# byte-identically — the strongest statement available, on the largest program in the tree.
# 6.8.8: of its plain build, for src/main.cyr asks for an optimized one, which gives its locals registers by another pass: that
# one is compared with the compiler under test, and the plain one writes itself.
echo "axis 4 — cycc still self-hosts byte-identically:"
CYRIUS_RELEASE=0 "$CC" < src/main.cyr > "$D/plain" 2>/dev/null || true
same=no
if [ -s "$D/plain" ]; then
    chmod +x "$D/plain"
    CYRIUS_RELEASE=0 "$D/plain" < src/main.cyr > "$D/plain2" 2>/dev/null && cmp -s "$D/plain" "$D/plain2" && same=yes
fi
check "the plain compiler, whose locals this pass put in registers, writes itself" "yes" "$same"
"$CC" < src/main.cyr > "$D/gen" 2>/dev/null || true
if [ ! -s "$D/gen" ]; then
    check "self-host produced a compiler" "yes" "no"
else
    chmod +x "$D/gen"
    # 6.7.22: a $CYCC that is not src/'s fixpoint yet (one step from a changed source) is judged on its
    # second generation; build/cycc itself gets no such second chance, however $CYCC spells it
    # (./build/cycc, a symlink, a copy): the bytes are compared, not the path.
    same=no
    if cmp -s "$D/gen" "$CC"; then same=yes
    elif ! cmp -s "$CC" "$ROOT/build/cycc" && "$D/gen" < src/main.cyr > "$D/gen2" 2>/dev/null; then
        if cmp -s "$D/gen" "$D/gen2"; then same=yes; fi
    fi
    check "cycc(src) is the compiler under test, or its own fixpoint" "yes" "$same"
fi

echo ""
if [ "$fails" = "0" ]; then
    if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: regalloc-cross-bb — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
    echo "PASS: regalloc-cross-bb — intervals time-share, loops stay sound, cycc self-hosts"
    exit 0
fi
echo "FAIL: regalloc-cross-bb — $fails assertion(s) failed"
exit 1
