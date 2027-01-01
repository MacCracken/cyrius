#!/bin/sh
# decode_len_coverage.sh — v6.5.68. cycc's x86 length decoder must be able to walk every
# function body cycc itself emits, landing exactly on each function's end.
#
# ⛔ WHY THIS EXISTS. `DECODE_LEN` (src/backend/x86/decode.cyr) is load-bearing on the
# DEFAULT path: `RA_SCAN_LOOPS` walks the emitted bytes with it to find backward edges, and
# those edges drive v6.5.35's loop-aware live-interval extension in the register allocator.
# NOTHING verified the decoder against the bytes cyrius actually emits, and two gaps had
# accumulated:
#
#   * `0x99` (CQO) had NO CASE AT ALL. `ECQO` (backend/x86/emit.cyr) emits `48 99`
#     before EVERY integer division, so `RA_SCAN_LOOPS` returned -1 — which the picker
#     documents as "no information, NOT no loops" — for every function containing `/` or
#     `%`. Register time-sharing was silently OFF there. 81 sites in cycc's own `.text`.
#   * The two-byte opcodes carrying an imm8 AFTER the ModR/M byte — `0F BA` (BT/BTS/BTR/BTC),
#     `0F 70`-`0F 73` (the PSRL/PSRA/PSLL groups), `0F C2`/`C4`/`C5`/`C6` — returned a length
#     ONE BYTE SHORT. 559 sites across a 39-binary corpus. `48 0F BA F0 3F` (`btr rax, 63`,
#     ECLENV's closure-tag strip) is five bytes and the decoder said four.
#
# ⭐ THE SECOND CLASS IS THE DANGEROUS ONE AND IT IS WHY THIS GATE MEASURES A WALK RATHER
# THAN A SIZE. An INCOMPLETE decoder returns 0 and every caller falls back conservatively —
# expensive but safe. A WRONG length desynchronises the walk, so the walker decodes an
# immediate as an opcode and can step straight over a real backward edge, which is precisely
# the v5.6.22 miscompile the loop extension exists to prevent. Measured: the mutant with the
# imm8 fix reverted is byte-for-byte the SAME SIZE as the correct compiler (1,213,864 B
# both) — a size or NOP-count assertion cannot see it. Only walking real emitted code can.
#
# ⚠ MUTATION-PROVEN TWO WAYS, and in both cases the mutant binary was first checked to
# DIFFER from the original (a mutation that silently does not apply proves nothing — the
# v6.5.54 stage-3c lesson):
#     CQO case removed        -> 1275 fns, 1247 clean, 28 undecodable
#     imm8 class reverted     -> 1275 fns, 1266 clean,  9 undecodable
#     correct                 -> 1275 fns, 1275 clean,  0 undecodable, 0 desynced
# 6.7.20: `6B` / `69` (imul r, r/m, imm8 / imm32), which the constant-operand fold emits for `x * K`
# (x86/emit.cyr `_kfold_mul`): without their cases axis 1 reads 166 of 5,486 fns undecodable.
# 6.8.6: `A8` / `A9` (test al, imm8 / eax, imm32), which a PE alone holds (axis 1b), and the 2-byte immediate that 0x66
# makes of an accumulator form's 4, but not under REX.W, and the 0F opcodes that
# have no operand bytes (axis 1c). CHANGELOG [6.8.6]
# mutant: test_al_long src/backend/x86/decode.cyr _dlt_init "store8(_dlt + 0xA8, 0x41);" => "store8(_dlt + 0xA8, 0x44);" -> "axis1b"
# mutant: imm16_long src/backend/x86/decode.cyr _DECODE_LEN_SLOW "        if (op_prefix == 1) { return p - off + 2; }\n        return p - off + 4;\n    }\n    if (op == 0x04" => "        return p - off + 4;\n    }\n    if (op == 0x04" -> "axis1c acc"
# mutant: rexw_unread src/backend/x86/decode.cyr _DECODE_LEN_SLOW "    if (rex_w != 0) { op_prefix = 0; }\n" => "" -> "axis1c rexw"
# mutant: rexw_kept src/backend/x86/decode.cyr _DECODE_LEN_SLOW "elif (b == 0x66) { op_prefix = 1; rex_w = 0; " => "elif (b == 0x66) { op_prefix = 1; " -> "axis1c rexw"
# mutant: bswap_operand src/backend/x86/decode.cyr _DECODE_LEN_SLOW "        if (op2 >= 0xC8 && op2 <= 0xCF) { return p - off; }\n" => "" -> "axis1c map0f"
# mutant: clts_operand src/backend/x86/decode.cyr _DECODE_LEN_SLOW "op2 == 0x06 || " => "" -> "axis1c map0f"
# mutant: mov_cr_operand src/backend/x86/decode.cyr _DECODE_LEN_SLOW "        if (op2 >= 0x20 && op2 <= 0x23) { return p - off + 1; }\n" => "" -> "axis1c map0f"
# 6.8.6: the rest of the one-byte map (axis 1c onebyte): cli, sti, hlt, iretq, in, out, pushfq .. were no instruction to it,
# so a dead kernel fn with one stayed in the image.
# mutant: cli_long src/backend/x86/decode.cyr _dlt_init "_dlt_rng(0xF8, 0xFD, 0x40);" => "_dlt_rng(0xF8, 0xFD, 0x41);" -> "axis1c onebyte"
# mutant: word_port_unknown src/backend/x86/decode.cyr _DECODE_LEN_SLOW "    if (op >= 0xEC && op <= 0xEF) { return p - off; }\n" => "" -> "axis1c onebyte"
# mutant: enter_short src/backend/x86/decode.cyr _DECODE_LEN_SLOW "if (op == 0xC8) { return p - off + 3; }" => "if (op == 0xC8) { return p - off + 2; }" -> "axis1c onebyte"
# mutant: segment_move_long src/backend/x86/decode.cyr _dlt_init "_dlt_rng(0x8C, 0x8E, 0x50);" => "store8(_dlt + 0x8D, 0x50); store8(_dlt + 0x8E, 0x51);" -> "axis1c onebyte"
# mutant: port_unread src/backend/x86/decode.cyr _dlt_init "_dlt_rng(0xE4, 0xE7, 0x41);" => "_dlt_rng(0xE4, 0xE7, 0x40);" -> "axis1c onebyte"
# mutant: extrq_short src/backend/x86/decode.cyr _DECODE_LEN_SLOW "        if (op2 == 0x78) { _imm8_after = _dl_sse4a_imm(buf, off, p - 2); }\n" => "" -> "axis1c map0f"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: decode_len_coverage: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: decode_len_coverage: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL decode_len_coverage: no compiler at $CC"; exit 1; }

# Builds stage1 FROM SOURCE: the decoder under test lives in the compiler being built, so a
# source revert must flip this gate RED rather than being masked by a stale build/cycc.
"$CC" < "$R/src/main.cyr" > "$T/stage1" 2>"$T/e1" || {
  echo "FAIL decode_len_coverage: stage1 build failed"; sed -n 1,3p "$T/e1"; exit 1; }
chmod +x "$T/stage1"

audit() {   # audit <source-file> <label> [environment]; sets FNS CLEAN UNDEC DESYNC
  env "${3:-CYRIUS_WX=1}" CYRIUS_DECODE_AUDIT=1 "$T/stage1" < "$1" > /dev/null 2>"$T/a.err" || {
    echo "FAIL decode_len_coverage $2: compile failed"; sed -n 1,3p "$T/a.err"; exit 1; }
  line=$(awk '/decode-audit:/ { print; exit }' "$T/a.err" || true)
  [ -n "$line" ] || { echo "FAIL decode_len_coverage $2: no decode-audit line — the audit did not run"; exit 1; }
  FNS=$(echo "$line" | sed 's/decode-audit: \([0-9]*\) fns.*/\1/')
  CLEAN=$(echo "$line" | sed 's/.*fns, \([0-9]*\) clean.*/\1/')
  UNDEC=$(echo "$line" | sed 's/.*clean, \([0-9]*\) undecodable.*/\1/')
  DESYNC=$(echo "$line" | sed 's/.*undecodable, \([0-9]*\) desynced.*/\1/')
}

# ── axis 1 — every function of the COMPILER ITSELF walks cleanly ─────────────────────────
# The plain build, whose code the emitters wrote, and the optimized one (6.8.8), which the dead-code pass walks too.
audit "$R/src/main.cyr" "axis1, CYRIUS_RELEASE=1" CYRIUS_RELEASE=1
[ "$UNDEC" -eq 0 ] && [ "$DESYNC" -eq 0 ] && [ "$FNS" -ge 1000 ] \
  || { echo "FAIL decode_len_coverage axis1: an optimized build: $FNS fns, $UNDEC undecodable, $DESYNC desynced"; exit 1; }
audit "$R/src/main.cyr" axis1 CYRIUS_RELEASE=0
[ "$UNDEC" -eq 0 ] || { echo "FAIL decode_len_coverage axis1: $UNDEC of $FNS fn bodies hit an undecodable byte."; echo "  DECODE_LEN has a gap. RA_SCAN_LOOPS returns -1 for those fns, so the register"; echo "  allocator falls back to whole-function intervals and v6.5.35 is silently off there."; exit 1; }
[ "$DESYNC" -eq 0 ] || { echo "FAIL decode_len_coverage axis1: $DESYNC of $FNS fn bodies OVERSHOT their end."; echo "  That is a WRONG length, not a missing one — the walk desynchronises and can step over"; echo "  a real backward edge. This is the miscompile class, not the lost-optimisation class."; exit 1; }

# ── axis 2 — ANTI-VACUOUS: the audit must be measuring a real program ────────────────────
# Without this, a build emitting three functions would score a perfect 3/3 and pass.
[ "$FNS" -ge 1000 ] || { echo "FAIL decode_len_coverage axis2: the audit saw only $FNS fns compiling cycc itself."; echo "  Expected >=1000. A near-empty audit passes axis 1 trivially and proves nothing."; exit 1; }
[ "$CLEAN" -eq "$FNS" ] || { echo "FAIL decode_len_coverage axis2: clean=$CLEAN != fns=$FNS (the three counts must partition)"; exit 1; }
SELF_FNS=$FNS

# ── axis 1b — 6.8.6: and every function of a PE ──────────────────────────────────────────
# What a Win64 image alone holds: each file call asks `test al, 3` (A8 ib) whether its number is no descriptor, and
# DECODE_LEN had no case for it. 27 of cyrfmt's 506 fns and 25 of the compiler's 7,390 could not be walked, so the
# picker saw no loops there and CYRIUS_DCE=1 left a dead one as it was.
for s in src/main_win.cyr programs/cyrfmt.cyr; do
  audit "$R/$s" axis1b CYRIUS_TARGET_WIN=1
  [ "$UNDEC" -eq 0 ] && [ "$DESYNC" -eq 0 ] && [ "$FNS" -ge 400 ] \
    || { echo "FAIL decode_len_coverage axis1b: $s as a PE: $FNS fns, $UNDEC undecodable, $DESYNC desynced"; exit 1; }
done

# ── axis 1c — 6.8.6: forms the compiler's own code does not hold, as raw bytes ───────────
# One fn a class. The immediates are 06, no instruction in 64-bit code: one byte out of step and the walk stops. A
# length that is 2 or 6 bytes too long lands inside the next instruction's immediate.
raw() {   # raw <name>: stdin is the asm block of the one fn whose walk must end where the fn does
  { echo "fn $1(): i64 { asm {"; cat; echo "} return 7; }"; echo "fn main(): i64 { return $1(); }"; echo "var e = main();"; echo "syscall(60, e);"; } > "$T/raw.cyr"
  audit "$T/raw.cyr" "axis1c $1"
  [ "$FNS" -eq 2 ] && [ "$CLEAN" -eq 2 ] || { echo "FAIL decode_len_coverage axis1c $1: $FNS fns, $UNDEC undecodable, $DESYNC desynced: one of its forms has the wrong length"; exit 1; }
}
# the accumulator forms
raw acc <<'EOF'
        0x66; 0x05; 0x06; 0x06;                                       # add ax, imm16
        0x48; 0xB8; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06;   # mov rax, imm64
        0xA8; 0x06;                                                   # test al, imm8
        0x66; 0xA9; 0x06; 0x06;                                       # test ax, imm16
        0xA9; 0x06; 0x06; 0x06; 0x06;                                 # test eax, imm32
EOF
# REX.W wins over 0x66: 4 bytes of immediate; and a REX in front of another prefix counts for nothing
raw rexw <<'EOF'
        0x66; 0x48; 0x05; 0x06; 0x06; 0x06; 0x06;                     # add rax, imm32
        0x66; 0x48; 0xA9; 0x06; 0x06; 0x06; 0x06;                     # test rax, imm32
        0x66; 0x48; 0x81; 0xC0; 0x06; 0x06; 0x06; 0x06;               # add rax, imm32 (group 1)
        0x66; 0x48; 0x69; 0xC0; 0x06; 0x06; 0x06; 0x06;               # imul rax, rax, imm32
        0x66; 0x48; 0xC7; 0xC0; 0x06; 0x06; 0x06; 0x06;               # mov rax, imm32
        0x66; 0x48; 0xF7; 0xC0; 0x06; 0x06; 0x06; 0x06;               # test rax, imm32 (group 3)
        0x66; 0x48; 0x68; 0x06; 0x06; 0x06; 0x06;                     # push imm32
        0x48; 0x66; 0x05; 0x06; 0x06;                                 # add ax, imm16
        0x48; 0xB8; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06;   # mov rax, imm64
        0x48; 0x66; 0xB8; 0x06; 0x06;                                 # mov ax, imm16
        0x48; 0xB8; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06;   # mov rax, imm64
EOF
# the 0F map: opcodes with no ModR/M, or with one that has no operand behind it. After each comes a movabs: read as a
# ModR/M and what follows it, its first bytes end the walk among the 06
M="0x48; 0xB8; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06; 0x06;"
raw map0f <<EOF
        0x48; 0x0F; 0xC8; $M                    # bswap rax
        0x0F; 0xC9; $M                          # bswap ecx
        0x49; 0x0F; 0xCF; $M                    # bswap r15
        0x0F; 0x06; $M                          # clts
        0x0F; 0xA0; $M                          # push fs
        0x0F; 0xA1; $M                          # pop fs
        0x0F; 0xA8; $M                          # push gs
        0x0F; 0xA9; $M                          # pop gs
        0x0F; 0x0E; $M                          # femms
        0x0F; 0x37; $M                          # getsec
        0x0F; 0x22; 0x1C; $M                    # mov cr3, rsp, its mod field 0
        0x0F; 0x20; 0x05; $M                    # mov rbp, cr0, the same
        0x0F; 0x23; 0x40; $M                    # mov dr0, rax, its mod field 1
        0x0F; 0x21; 0xF8; $M                    # mov rax, dr7
        0x0F; 0x0F; 0xC8; 0x06; $M              # a 3DNow! operation, its last byte
        0x66; 0x0F; 0x78; 0xC0; 0x06; 0x06; $M  # extrq xmm0, 6, 6
        0xF2; 0x0F; 0x78; 0xC1; 0x06; 0x06; $M  # insertq xmm0, xmm1, 6, 6
        0x0F; 0x78; 0xC0; $M                    # vmread rax, rax
EOF
# the one-byte map: what a kernel's asm holds, then the rest of it (VEX, EVEX and XOP are not read)
raw onebyte <<EOF
        0xFA; $M                                # cli
        0xFB; 0xF4; $M                          # sti, hlt
        0xF4; $M                                # hlt
        0xF5; 0xF8; 0xF9; $M                    # cmc, clc, stc
        0xEC; 0x66; 0xED; 0xED; $M              # in al / ax / eax, dx
        0xEE; 0x66; 0xEF; 0xEF; $M              # out dx, al / ax / eax
        0xE4; 0x06; $M                          # in al, 6
        0xE5; 0x06; $M                          # in eax, 6
        0xE6; 0x06; $M                          # out 6, al
        0xE7; 0x06; $M                          # out 6, eax
        0x9C; 0x9D; $M                          # pushfq, popfq
        0x48; 0xCF; 0xCF; $M                    # iretq, iretd
        0x48; 0xCB; 0xCB; $M                    # retfq, retf
        0xCA; 0x06; 0x06; $M                    # retf 0x606
        0xC2; 0x06; 0x06; $M                    # ret 0x606
        0xC8; 0x06; 0x06; 0x06; $M              # enter 0x606, 6
        0x6C; 0x6D; 0x6E; 0x6F; $M              # insb, insd, outsb, outsd
        0x48; 0x91; 0x92; 0x93; 0x94; 0x95; 0x96; 0x97; $M   # xchg rax, rcx .. xchg eax, edi
        0x8E; 0xD8; $M                          # mov ds, ax
        0x8E; 0x5D; 0x06; $M                    # mov ds, [rbp + 6]
        0x48; 0x8C; 0xD0; $M                    # mov rax, ss
        0x8C; 0x14; 0x24; $M                    # mov [rsp], ss
        0x41; 0x8F; 0xC0; $M                    # pop r8, by the long form
        0x9B; 0x9E; 0x9F; 0xD7; 0xF1; $M        # fwait, sahf, lahf, xlatb, int1
        0xD0; 0xE0; 0xD2; 0xE0; $M              # shl al, 1; shl al, cl
        0xD9; 0xE8; $M                          # fld1
        0xDD; 0x5D; 0x06; $M                    # fstp qword [rbp + 6]
        0xDF; 0x2C; 0x24; $M                    # fild qword [rsp]
        0xDB; 0xBD; 0x06; 0x06; 0x06; 0x06; $M  # fstp tword [rbp + 0x6060606]
EOF

# ── axis 3 — the opcode classes the fix added, which cycc's own source may not exercise ──
# Each line here emits an opcode DECODE_LEN did not previously handle: `%`/`/` -> 48 99 CQO;
# f64 tagging -> 48 0F BA (bts/btr rax,63); the SIMD shift groups -> 66 0F 73 (psrlq/psllq);
# a dense `switch` -> 63 MOVSXD in the table dispatch. A loop is present in each so the
# picker's RA_SCAN_LOOPS actually walks them.
cat > "$T/probe.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
fn divmod_loop(n) {
    var acc = 0; var i = 1;
    while (i <= n) { acc = acc + (n / i) + (n % i); i = i + 1; }
    return acc;
}
fn float_tag_loop(n) {
    var acc = f64_from(0); var i = 0;
    while (i < n) { acc = f64_add(acc, f64_mul(f64_from(i), f64_from(2))); i = i + 1; }
    return f64_to(acc);
}
fn switch_loop(n) {
    var acc = 0; var i = 0;
    while (i < n) {
        switch (i % 6) {
            case 0: acc = acc + 1;
            case 1: acc = acc + 2;
            case 2: acc = acc + 3;
            case 3: acc = acc + 4;
            case 4: acc = acc + 5;
            default: acc = acc + 6;
        }
        i = i + 1;
    }
    return acc;
}
fn main(): i64 {
    var a = divmod_loop(12);
    var b = float_tag_loop(10);
    var c = switch_loop(12);
    syscall(60, (a + b + c) & 0xFF);
    return 0;
}
var e = main();
EOF
audit "$T/probe.cyr" axis3
[ "$UNDEC" -eq 0 ] || { echo "FAIL decode_len_coverage axis3: $UNDEC fn bodies undecodable in the opcode-class probe"; exit 1; }
[ "$DESYNC" -eq 0 ] || { echo "FAIL decode_len_coverage axis3: $DESYNC fn bodies desynced in the opcode-class probe"; exit 1; }

# ── axis 4 — CORRECTNESS CONTROL: the probe must still compute the right answer ──────────
# Decoder coverage drives the register allocator, so a coverage change is a codegen change.
# A gate that only counted clean walks would stay green on a compiler that walks perfectly
# and allocates wrongly.
"$T/stage1" < "$T/probe.cyr" > "$T/probe" 2>/dev/null || { echo "FAIL decode_len_coverage axis4: probe did not compile"; exit 1; }
# Each probe's exit IS the answer: `got=0; … || got=$?`, or bash -eo pipefail ends the gate there
# (rc 184, no verdict). CHANGELOG [6.7.19]
chmod +x "$T/probe"; got=0; "$T/probe" || got=$?
"$CC" < "$T/probe.cyr" > "$T/probe_ref" 2>/dev/null || { echo "FAIL decode_len_coverage axis4: probe did not compile with $CC"; exit 1; }
chmod +x "$T/probe_ref"; want=0; "$T/probe_ref" || want=$?
# $CC may be the compiler stage1 reproduces, so the answer is also pinned by hand: divmod_loop(12) 52 +
# float_tag_loop(10) 90 + switch_loop(12) 42. CHANGELOG [6.7.22]
[ "$want" -eq 184 ] || { echo "FAIL decode_len_coverage axis4: $CC's own probe gives $want, want 184"; exit 1; }
[ "$got" -eq "$want" ] || { echo "FAIL decode_len_coverage axis4: the source-built compiler gives $got where $CC gives $want."; echo "  Decoder coverage feeds RA_SCAN_LOOPS, so this is a register-allocation divergence."; exit 1; }

# ── axis 5 — a switch jump table is DATA: every walk steps over it (6.7.20) ──────────────
# A dense `switch` puts its table of 4-byte `case body - table` deltas right after its `jmp rax`,
# inside the fn. The walks decoded the deltas as instructions, so whether a fn holding one walked at
# all depended on its case bodies' sizes: a delta of 0x27 is no instruction (the walk stops — and
# RA_SCAN_LOOPS answers -1, so the fn loses loop-aware time-sharing), 0x05 takes five bytes and carries
# the walk out of step into the case bodies. 24 probes, case 0 grown a statement at a time so the
# deltas sweep through those values; no include, so every fn is the probe's own. Each: the audit is
# 100 % clean, the binary dispatches through a table (`jmp *%rax`) — and computes what an if-chain
# does, default and CYRIUS_DCE=1 (the dead-code walks step over the tables too).
# Mutation (6.7.20): the walks without the table step (`_dw_table_at` answering 0) -> RED ("the switch
# probe k=0 has 1 undecodable and 0 desynced fn bodies"; which k first depends on the code's layout).
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL decode_len_coverage axis5: neither objdump nor llvm-objdump is installed"; exit 1; }
k=0
while [ "$k" -lt 24 ]; do
  awk -v k="$k" 'BEGIN {
    print "fn sw(n): i64 {"
    print "    var acc = 0; var i = 0;"
    print "    while (i < n) {"
    print "        switch (i % 5) {"
    printf "            case 0: acc = acc + 1;"; for (j = 0; j < k; j++) printf " acc = acc + %d;", j + 2; print ""
    print "            case 1: acc = acc + 3;"
    print "            case 2: acc = acc * 5;"
    print "            case 3: acc = acc - 7;"
    print "            default: acc = acc + 11;"
    print "        }"
    print "        i = i + 1;"
    print "    }"
    print "    return acc;"
    print "}"
    print "fn ref(n): i64 {"
    print "    var acc = 0; var i = 0;"
    print "    while (i < n) {"
    print "        var r = i % 5;"
    printf "        if (r == 0) { acc = acc + 1;"; for (j = 0; j < k; j++) printf " acc = acc + %d;", j + 2; print " }"
    print "        elif (r == 1) { acc = acc + 3; }"
    print "        elif (r == 2) { acc = acc * 5; }"
    print "        elif (r == 3) { acc = acc - 7; }"
    print "        else { acc = acc + 11; }"
    print "        i = i + 1;"
    print "    }"
    print "    return acc;"
    print "}"
    print "var ok = 0;"
    print "if (sw(23) == ref(23)) { ok = 1; }"
    print "syscall(60, 1 - ok);"
  }' > "$T/sw$k.cyr"
  audit "$T/sw$k.cyr" "axis5 (k=$k)"
  [ "$UNDEC" -eq 0 ] && [ "$DESYNC" -eq 0 ] || { echo "FAIL decode_len_coverage axis5: the switch probe k=$k has $UNDEC undecodable and $DESYNC desynced fn bodies — a walk decoded its jump table"; exit 1; }
  for D in 0 1; do
    CYRIUS_DCE=$D "$T/stage1" < "$T/sw$k.cyr" > "$T/sw$k.$D" 2> /dev/null && [ -s "$T/sw$k.$D" ] \
      || { echo "FAIL decode_len_coverage axis5: the switch probe k=$k (CYRIUS_DCE=$D) did not compile"; exit 1; }
    chmod +x "$T/sw$k.$D"; got=0; "$T/sw$k.$D" || got=$?
    [ "$got" -eq 0 ] || { echo "FAIL decode_len_coverage axis5: the switch probe k=$k (CYRIUS_DCE=$D) exits $got: the switch and the if-chain disagree"; exit 1; }
  done
  # Read from a file, not `objdump | grep -q`: grep's early exit is objdump's SIGPIPE, a failed pipeline
  # under `bash -eo pipefail` (gates_verdict_under_pipefail).
  "$OD" -d "$T/sw$k.0" > "$T/sw$k.dis" 2> /dev/null || true
  grep -q 'jmp *\*%rax\|jmp *rax' "$T/sw$k.dis" \
    || { echo "FAIL decode_len_coverage axis5: the switch probe k=$k dispatches through no table — the axis tests nothing"; exit 1; }
  k=$((k + 1))
done

# ── axis 6 — a SIB byte with base 101 under mod=00 has a disp32 and no base (6.7.20) ──────
# `[index*scale + disp32]` and `[disp32]` (SIB 25): `_MODRM_FOLLOW` counted the SIB byte and not the
# disp32 after it, so every such operand came back FOUR BYTES SHORT and the walk went out of step. One
# shape per opcode map the decoder reads a ModR/M in — the one-byte map with no immediate, with an imm8
# and with an imm32, 0F, 0F 38 and 0F 3A — in `asm` blocks whose disp32 bytes trip the short walk (0x27 is
# no instruction, 05 takes five bytes). `sib_run` executes (lea / multi-byte nop / prefetch touch no
# memory) and returns 8n + 44; `sib_mem` is never called and holds the forms that would.
# Mutation (6.7.20): `_MODRM_FOLLOW` without its SIB read -> RED ("2 undecodable and 0 desynced").
cat > "$T/sib.cyr" <<'EOF'
fn sib_run(n): i64 {
    var r = 0;
    asm {
        0x48; 0x8B; 0x4D; 0xF8;                              # mov rcx, [rbp-8]  (n)
        0x48; 0x8D; 0x04; 0xCD; 0x27; 0x00; 0x00; 0x00;      # lea rax, [rcx*8 + 0x27]
        0x48; 0x8D; 0x14; 0x25; 0x05; 0x00; 0x00; 0x00;      # lea rdx, [0x5]
        0x48; 0x01; 0xD0;                                    # add rax, rdx
        0x0F; 0x1F; 0x04; 0xCD; 0x27; 0x00; 0x00; 0x00;      # nop dword [rcx*8 + 0x27]
        0x0F; 0x18; 0x0C; 0x25; 0x05; 0x00; 0x00; 0x00;      # prefetcht0 [0x5]
        0x48; 0x89; 0x45; 0xF0;                              # mov [rbp-16], rax  (r)
    }
    return r;
}
fn sib_mem(n): i64 {
    var r = 0;
    asm {
        0xC7; 0x04; 0x25; 0x27; 0x00; 0x00; 0x00; 0x05; 0x00; 0x00; 0x00;   # mov dword [0x27], 5
        0x80; 0x3C; 0xCD; 0x05; 0x00; 0x00; 0x00; 0x27;                    # cmp byte [rcx*8 + 0x5], 0x27
        0x66; 0x0F; 0x38; 0x00; 0x04; 0xCD; 0x27; 0x00; 0x00; 0x00;        # pshufb xmm0, [rcx*8 + 0x27]
        0x66; 0x0F; 0x3A; 0x0B; 0x04; 0x25; 0x05; 0x00; 0x00; 0x00; 0x01;  # roundsd xmm0, [0x5], 1
    }
    return r;
}
syscall(60, sib_run(3));
EOF
audit "$T/sib.cyr" axis6
[ "$UNDEC" -eq 0 ] && [ "$DESYNC" -eq 0 ] || { echo "FAIL decode_len_coverage axis6: $UNDEC undecodable and $DESYNC desynced fn bodies in the SIB-without-base probe — a [index*scale + disp32] operand was read short"; exit 1; }
[ "$FNS" -ge 2 ] || { echo "FAIL decode_len_coverage axis6: the audit saw $FNS fns in the SIB probe (want both)"; exit 1; }
"$T/stage1" < "$T/sib.cyr" > "$T/sib" 2> /dev/null && [ -s "$T/sib" ] || { echo "FAIL decode_len_coverage axis6: the SIB probe did not compile"; exit 1; }
chmod +x "$T/sib"; got=0; "$T/sib" || got=$?
[ "$got" -eq 68 ] || { echo "FAIL decode_len_coverage axis6: the SIB probe exits $got, not 68 (8 * 3 + 0x27 + 5)"; exit 1; }

echo "PASS decode_len_coverage: $SELF_FNS-fn self-compile walks 100% clean (0 undecodable, 0 desynced) · CQO/imm8/MOVSXD classes covered · the probe computes 184, as the compiler that built it does · 24 switch-table probes walk clean and compute right · SIB-without-base operands walk clean"
exit 0
