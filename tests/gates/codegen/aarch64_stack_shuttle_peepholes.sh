#!/bin/sh
# tests/gates/codegen/aarch64_stack_shuttle_peepholes.sh — 6.7.20 (D4, A64-PEEP)
#
# The aarch64 backend emits the shared stack-machine shapes word for word: `a OP b` is `str x0,
# [sp, #-16]!` (a pushed), b into x0, `mov x1, x0`, `ldr x0, [sp], #16` (a back), OP. 6.7.20 folds:
#   (a) a ONE-WORD right operand — `movz x0, #imm16`, `ldur x0, [x29, #simm9]` — is emitted with x1
#       as its target and the push / mov / pop go (16 B -> 4 B): x0 never left a, x1 is b, so every
#       operator after it, commutative or not, reads the same registers. 6.8.7: any straight code that makes
#       its value from the frame, a global or a constant (src/backend/common/operand_words.cyr; riscv64 too,
#       tests/gates/codegen/operands_off_the_stack.sh).
#       A constant that the operator can hold itself is not loaded at all: `sub x0, x0, #K`.
#   (b) a comparison used as a condition — `cmp x0, x1; cset x0, c; cmp x0, #0; b.eq` — branches on the
#       comparison's own flags: `cmp; cset; b.<!c>`; since 6.8.7 `cmp; b.<!c>`, the cset gone (no caller reads x0
#       after the branch).
#   (c) the last argument of a 2..6-argument call, pushed and popped back to back (`str x0, [sp,
#       #-16]!; ldr xN, [sp], #16`), is `mov xN, x0`. 6.8.8: every argument from the last one back whose code is
#       straight is made in its own register, so a call whose arguments all are has no push, no pop and no move.
#
# riscv64's rows are that gate's.
#
#   A1  static, derived here from the encodings: `a - K` for K in $KS is `ldur x0, [x29, #-8]; sub x0, x0, #K` up
#       to 4095 and `movz x1, #K; sub x0, x0, x1` past it, `b - a` of two parameters is `ldur x1, [x29, #-8]; sub`, and a two-word operand (65537)
#       is made in x1 by both its words, never by one
#   A2  census over the probe, every operator in $OPS against a literal and against a parameter: no
#       push / one-word operand / `mov x1, x0` / pop is left in front of an operator, nor the 5.6.11
#       `ldr x1, [sp], #16` combine in front of a commutative op. (A 2-argument call whose last
#       argument is one word keeps that shape in front of its `bl` — (c)'s `mov x1, x0` — and is not
#       counted: folding it too is a follow-on, not this gate's.)
#   A3  run, qemu-aarch64: the probe exits 42 (each row's value computed by the shell, 100 + its
#       number when one is wrong) and tests/tcyr/crossos/binop_one_word_operand.tcyr prints
#       `N passed, 0 failed` with N derived from its source (hardware: the .tcyr runs on pi and ecb)
#   A4  the frontend's result stamps: the operator after a fold ends at the code pointer the operand's
#       stamp holds, so `x + ok` read as `ok`'s boolean — `var b: bool = x + ok;` compiled. Five
#       shapes are refused on aarch64 exactly as the x86 compiler (the reference) refuses them.
#   A5  `_cg_stamps_void` (src/backend/common/runtime.cyr; x86's float operands call it too) names
#       every frontend global that is assigned `= GCP(S)` — a stamp added later and missed there is the
#       A4 bug again — and both backends call it. Not a stamp:
#       `_coro_entry_cp` (a jump target at a coroutine's entry, never compared to GCP).
#   B1  static: `if (a OP b)` for each comparison operator is `cmp x0, x1; b.<!c>`, the branch's condition derived
#       here from the encodings (JE branches on !c)
#   B2  census over the probe: no `cmp x0, x1; cset; cmp x0, #0; b.eq / b.ne` is left — but exactly ONE
#       kept test: the join of `if (if (c) { a < b } else { a > b })`, a label whose other path
#       arrives with its own flags (EPATCH clears `_setcc_end`)
#   B3  run, qemu-aarch64: the probe exits 42 (the join rows included) and tests/tcyr/crossos/
#       branch_on_comparison.tcyr prints `N passed, 0 failed`
#   C1  static: the call `wK(1, .., K)` of a K-argument fn (K = 2..6) is `movz x0, #1; .. movz x(K-1), #K`, derived
#       here; no push / `ldr xN` pair (N > 0) is left in the probe
#   C2  run, qemu-aarch64: the probe exits 42 and tests/tcyr/crossos/call_last_argument_register.tcyr
#       prints `N passed, 0 failed`
#
# MUTATIONS (6.7.20, each in a scratch copy of src/, cycc_aarch64 built from it by build/cycc):
#   M1 EPOPR's fold call removed                           -> A1 RED (no `movz x1`), A2 RED
#   M2 the fold's `_cg_stamps_void` removed                  -> A4 RED (all five shapes compile)
#   M3 the `_bxr_cp` line of `_cg_stamps_void` removed       -> A5 RED, A4 RED
#   M4 the fold emits the word unchanged (Rd x0, not x1)     -> A1 RED, A3 RED
#   M5 a condition tests its boolean again                 -> B1 RED, B2 RED (30 tests left)
#   M6 EPATCH no longer clears the comparison's position    -> B2 RED (0 tests kept), B3 RED (the join)
#   M7 JE branches on c, not !c                             -> B1 RED, B3 RED
#   M10 (6.7.23) x86 `_fx_opnds` without its `_cg_stamps_void` call -> A5 RED
# M1, M2, M4, M5 and M6 of the folds as they are since 6.8.7:
# mutant: boolean_tested src/backend/aarch64/emit.cyr ESETCC_FUSE "if (_setcc_end < 8 || GCP(S) != _setcc_end) { return 0; }" => "return 0;" -> "B1"
# mutant: join_forgotten src/backend/aarch64/jump.cyr EPATCH "    _setcc_end = 0 - 1;\n" => "" -> "B2"
# mutant: operand_not_folded src/backend/aarch64/emit.cyr EPOPR "        if (_ow_pop(S) == 1) { return 0; }\n" => "" -> "A2"
# mutant: stamps_kept src/backend/common/operand_words.cyr _ow_done "    _cg_stamps_void(lo, hi);\n" => "" -> "A4"
# mutant: register_kept src/backend/common/operand_words.cyr _ow_pop "    _ow_ren(p, c - 4, _BOW_R0, _BOW_R1);\n" => "" -> "A1"
# mutant: last_word_alone src/backend/common/operand_words.cyr _ow_pop "    _ow_ren(p, c - 4, _BOW_R0, _BOW_R1);" => "    _ow_ren(c - 8, c - 4, _BOW_R0, _BOW_R1);" -> "A1"
# mutant: arguments_swapped src/backend/common/operand_words.cyr _ow_args "        _ow_ren(q, h, _BOW_R0, _BOW_R0 + j);" => "        _ow_ren(q, h, _BOW_R0, _BOW_R0 + n - j);" -> "C1"
set -euf   # -f: the operator list holds `*`

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=aarch64_stack_shuttle_peepholes
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
ulimit -c 0 2>/dev/null || true
cd "$ROOT"
fail=0
bad() { echo "  FAIL: $1"; fail=1; }
TC=tests/tcyr/crossos/binop_one_word_operand.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC missing"; exit 1; }

rc=0; "$CC" < src/main_aarch64.cyr > "$T/cca" 2> "$T/cca.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/cca" ] || { echo "FAIL: $G: cross-building cycc_aarch64 from src failed (rc $rc): $(head -3 "$T/cca.err")"; exit 1; }
chmod +x "$T/cca"

_words() { od -An -v -tx4 "$1" | tr -s ' ' '\n' | grep -v '^$' || true; }
hx() { printf '%08x' "$1"; }
# has_seq FILE "w1 w2 ..." — the words occur consecutively
has_seq() { tr '\n' ' ' < "$1" | grep -q " $2 "; }

QBIN=""
for _q in qemu-aarch64 qemu-aarch64-static; do
    if command -v "$_q" >/dev/null 2>&1; then QBIN=$_q; break; fi
done

# ---- A1 / A2 / A3: the generated probe ----
KS="0 1 7 255 4095 65535"
NK=6
[ "$(printf '%s\n' $KS | grep -c .)" = "$NK" ] || { echo "FAIL: $G: the K list lost rows"; exit 1; }
OPS='- / % << >> < > <= >= == != + * & | ^'
NOPS=16
[ "$(printf '%s\n' $OPS | grep -c .)" = "$NOPS" ] || { echo "FAIL: $G: the operator list lost rows"; exit 1; }
A=100000
B=7
NROW=0
row() {   # row CALL EXPECTED
    NROW=$((NROW + 1))
    echo "    if ($1 != $2) { return $((100 + NROW)); }" >> "$T/main"
}
: > "$T/fns"; : > "$T/main"
for k in $KS; do echo "fn s$k(a): i64 { return a - $k; }" >> "$T/fns"; row "s$k($A)" "$((A - k))"; done
echo 'fn s65537(a): i64 { return a - 65537; }' >> "$T/fns"; row "s65537($A)" "$((A - 65537))"
echo 'fn lsub(a, b): i64 { return b - a; }' >> "$T/fns"; row "lsub($B, $A)" "$((A - B))"
i=0
for op in $OPS; do
    i=$((i + 1))
    echo "fn ok$i(a): i64 { return a $op $B; }" >> "$T/fns"
    echo "fn ol$i(a, b): i64 { return a $op b; }" >> "$T/fns"
    v=$(( A $op B ))
    row "ok$i($A)" "$v"; row "ol$i($A, $B)" "$v"
done
echo "fn sar(a): i64 { return a >>> $B; }" >> "$T/fns"; row "sar(0 - $A)" "0 - $(( 0 - ((0 - A) >> B) ))"   # sh's >> is arithmetic
[ "$NROW" -lt 140 ] || { echo "FAIL: $G: $NROW rows overflow the exit-code space"; exit 1; }
{
    cat "$T/fns"
    echo 'fn main(): i64 {'
    cat "$T/main"
    echo '    return 42;'
    echo '}'
    echo 'var r = main();'
    echo 'syscall(60, r);'
} > "$T/p.cyr"
rc=0; "$T/cca" < "$T/p.cyr" > "$T/p" 2> "$T/p.err" || rc=$?
NA1=0; NLEFT=-1; NFOLD=0
if [ "$rc" = 0 ] && [ -s "$T/p" ]; then
    chmod +x "$T/p"
    _words "$T/p" > "$T/pw"
    SUB=cb010000
    for k in $KS; do
        if [ "$k" -le 4095 ]; then sq="$(hx $(( 0xF84003A0 | ((-8 & 0x1FF) << 12) ))) $(hx $(( 0xD1000000 | (k << 10) )))"; else sq="$(hx $(( 0xD2800001 | (k << 5) ))) $SUB"; fi
        if has_seq "$T/pw" "$sq"; then NA1=$((NA1 + 1)); else bad "A1: no \`$sq\` for \`a - $k\`"; fi
    done
    # b - a: a is parameter 0 at x29 - 8 -> ldur x1, [x29, #-8]
    if has_seq "$T/pw" "$(hx $(( 0xF84003A1 | ((-8 & 0x1FF) << 12) ))) $SUB"; then NA1=$((NA1 + 1)); else bad "A1: no \`ldur x1, [x29, #-8]; sub\` for \`b - a\`"; fi
    # 65537 is movz + movk, and no immediate: both make x1
    if has_seq "$T/pw" "d2800021 f2a00021 $SUB"; then NA1=$((NA1 + 1)); else bad "A1: no \`movz x1, #1; movk x1, #1, lsl #16; sub\` for \`a - 65537\` (a two-word operand)"; fi
    set -- $(awk '
        { w[NR] = strtonum("0x" $1) }
        function one(x) { return and(x, 0xFFE0001F) == 0xD2800000 || and(x, 0xFFE00FFF) == 0xF84003A0 }
        function onex1(x) { return and(x, 0xFFE0001F) == 0xD2800001 || and(x, 0xFFE00FFF) == 0xF84003A1 }
        function comm(x) { return x == 0x8B010000 || x == 0x9B017C00 || x == 0x8A010000 || x == 0xAA010000 || x == 0xCA010000 }
        END {
            left = 0; fold = 0
            for (i = 1; i <= NR; i++) {
                if (w[i] == 0xF81F0FE0 && one(w[i + 1])) {
                    if (w[i + 2] == 0xAA0003E1 && w[i + 3] == 0xF84107E0 && and(w[i + 4], 0xFC000000) != 0x94000000) left++
                    if (w[i + 2] == 0xF84107E1 && comm(w[i + 3])) left++
                }
                if (onex1(w[i])) fold++
            }
            print left, fold
        }' "$T/pw")
    NLEFT=$1; NFOLD=$2
else
    bad "A1: the probe did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/p.err" | head -2)"
fi
[ "$NA1" = $((NK + 2)) ] || fail=1
[ "$NLEFT" = 0 ] || bad "A2: $NLEFT push / one-word operand / pop shuttles left in the probe"
NWANT=$((2 + NOPS + 3))
[ "$NFOLD" -ge "$NWANT" ] || bad "A2: $NFOLD one-word operands in x1, want at least $NWANT (65535, b - a, $NOPS operators on a parameter, * / % on a literal)"

NA3=0
NT=$(grep -c 'assert_eq(' "$TC")
rc=0; "$T/cca" < "$TC" > "$T/t" 2> "$T/t.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/t" ] || bad "A3: $TC did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/t.err" | head -2)"
if [ -n "$QBIN" ]; then
    if [ -x "$T/p" ]; then
        rc=0; timeout 60 "$QBIN" "$T/p" > /dev/null 2>&1 || rc=$?
        if [ "$rc" = 42 ]; then NA3=$((NA3 + 1)); else bad "A3: the probe exited $rc under $QBIN (want 42; 100 + N: row N computed a wrong value)"; fi
    fi
    if [ -s "$T/t" ]; then
        chmod +x "$T/t"
        rc=0; timeout 60 "$QBIN" "$T/t" > "$T/t.out" 2>&1 || rc=$?
        if [ "$rc" = 0 ] && grep -qx "$NT passed, 0 failed ($NT total)" "$T/t.out"; then NA3=$((NA3 + 1)); else bad "A3: $TC under $QBIN: exit $rc, want '$NT passed, 0 failed': $(grep -m3 'FAIL' "$T/t.out" | tr '\n' ' ')$(tail -1 "$T/t.out")"; fi
    fi
fi

# ---- B1 / B2 / B3: a comparison as a condition ----
TB=tests/tcyr/crossos/branch_on_comparison.tcyr
[ -f "$TB" ] || { echo "FAIL: $G: $TB missing"; exit 1; }
# op token, !c, the condition its branch past the body takes
CMPS='== 1 != 0 < 10 > 13 <= 12 >= 11'
NCMP=6
: > "$T/bf"; : > "$T/bm"
NBR=0
brow() { NBR=$((NBR + 1)); echo "    if ($1 != $2) { return $((100 + NBR)); }" >> "$T/bm"; }
set -- $CMPS
i=0
while [ $# -ge 2 ]; do
    i=$((i + 1))
    echo "fn b$i(a, b): i64 { if (a $1 b) { return 1; } return 2; }" >> "$T/bf"
    for pr in "0 - 5, 3" "3, 0 - 5" "3, 3"; do
        a=$(echo "$pr" | sed 's/,.*//'); b=$(echo "$pr" | sed 's/.*, //')
        if [ $(( $a $1 $b )) = 1 ]; then brow "b$i($pr)" 1; else brow "b$i($pr)" 2; fi
    done
    shift 2
done
[ "$i" = "$NCMP" ] || { echo "FAIL: $G: the comparison list lost rows"; exit 1; }
echo 'fn bj(c, a, b): i64 { if (if (c == 1) { a < b } else { a > b }) { return 1; } return 2; }' >> "$T/bf"
brow "bj(1, 1, 2)" 1; brow "bj(1, 2, 1)" 2; brow "bj(0, 2, 1)" 1; brow "bj(0, 1, 2)" 2
{
    cat "$T/bf"
    echo 'fn main(): i64 {'
    cat "$T/bm"
    echo '    return 42;'
    echo '}'
    echo 'var r = main();'
    echo 'syscall(60, r);'
} > "$T/b.cyr"
rc=0; "$T/cca" < "$T/b.cyr" > "$T/b" 2> "$T/b.err" || rc=$?
NB1=0; NB2=-1
if [ "$rc" = 0 ] && [ -s "$T/b" ]; then
    chmod +x "$T/b"
    _words "$T/b" > "$T/bw"
    set -- $CMPS
    while [ $# -ge 2 ]; do
        if awk -v nc="$2" '{ w[NR] = strtonum("0x" $1) }
            END { for (i = 1; i + 1 <= NR; i++) if (w[i] == 0xEB01001F && and(w[i + 1], 0xFF00001F) == 0x54000000 + nc) exit 0; exit 1 }' "$T/bw"
        then NB1=$((NB1 + 1)); else bad "B1: no \`cmp x0, x1; b.<cond $2>\` for \`if (a $1 b)\`"; fi
        shift 2
    done
    NB2=$(awk '{ w[NR] = strtonum("0x" $1) }
        END { n = 0; for (i = 1; i + 3 <= NR; i++) if (w[i] == 0xEB01001F && and(w[i + 1], 0xFFFF0FFF) == 0x9A9F07E0 && w[i + 2] == 0xF100001F && and(w[i + 3], 0xFF00001E) == 0x54000000) n++; print n }' "$T/bw")
else
    bad "B1: the comparison probe did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/b.err" | head -2)"
fi
[ "$NB1" = "$NCMP" ] || fail=1
[ "$NB2" = 1 ] || bad "B2: $NB2 comparison tests left in the probe, want exactly 1 (the if-expression join)"
NB3=0
NTB=$(grep -c 'assert_eq(' "$TB")
rc=0; "$T/cca" < "$TB" > "$T/tb" 2> "$T/tb.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/tb" ] || bad "B3: $TB did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/tb.err" | head -2)"
if [ -n "$QBIN" ]; then
    if [ -x "$T/b" ]; then
        rc=0; timeout 60 "$QBIN" "$T/b" > /dev/null 2>&1 || rc=$?
        if [ "$rc" = 42 ]; then NB3=$((NB3 + 1)); else bad "B3: the comparison probe exited $rc under $QBIN (want 42; 100 + N: row N branched wrong)"; fi
    fi
    if [ -s "$T/tb" ]; then
        chmod +x "$T/tb"
        rc=0; timeout 60 "$QBIN" "$T/tb" > "$T/tb.out" 2>&1 || rc=$?
        if [ "$rc" = 0 ] && grep -qx "$NTB passed, 0 failed ($NTB total)" "$T/tb.out"; then NB3=$((NB3 + 1)); else bad "B3: $TB under $QBIN: exit $rc, want '$NTB passed, 0 failed': $(grep -m3 'FAIL' "$T/tb.out" | tr '\n' ' ')$(tail -1 "$T/tb.out")"; fi
    fi
fi

# ---- C1 / C2: the arguments ----
TL=tests/tcyr/crossos/call_last_argument_register.tcyr
[ -f "$TL" ] || { echo "FAIL: $G: $TL missing"; exit 1; }
: > "$T/cf"; : > "$T/cm"
k=2
while [ "$k" -le 6 ]; do
    ps=$(seq -f 'p%.0f' -s ', ' 1 "$k"); as=$(seq -s ', ' 1 "$k")
    body="p1"; j=2
    while [ "$j" -le "$k" ]; do body="($body) * 10 + p$j"; j=$((j + 1)); done
    echo "fn w$k($ps): i64 { return $body; }" >> "$T/cf"
    echo "    if (w$k($as) != $(seq -s '' 1 "$k")) { return $((100 + k)); }" >> "$T/cm"
    k=$((k + 1))
done
{
    cat "$T/cf"
    echo 'fn main(): i64 {'
    cat "$T/cm"
    echo '    return 42;'
    echo '}'
    echo 'var r = main();'
    echo 'syscall(60, r);'
} > "$T/c.cyr"
rc=0; "$T/cca" < "$T/c.cyr" > "$T/c" 2> "$T/c.err" || rc=$?
NC1=0; NCP=-1
if [ "$rc" = 0 ] && [ -s "$T/c" ]; then
    chmod +x "$T/c"
    _words "$T/c" > "$T/cw"
    k=2
    while [ "$k" -le 6 ]; do
        sq=$(j=1; while [ "$j" -le "$k" ]; do printf '%s ' "$(hx $(( 0xD2800000 | (j << 5) | (j - 1) )))"; j=$((j + 1)); done)
        if has_seq "$T/cw" "${sq% }"; then NC1=$((NC1 + 1)); else bad "C1: no \`movz x0, #1; .. movz x$((k - 1)), #$k\` at the $k-argument call"; fi
        k=$((k + 1))
    done
    NCP=$(awk '{ w[NR] = strtonum("0x" $1) }
        END { n = 0; for (i = 1; i < NR; i++) if (w[i] == 0xF81F0FE0 && and(w[i + 1], 0xFFFFFFE0) == 0xF84107E0 && w[i + 1] != 0xF84107E0) n++; print n }' "$T/cw")
else
    bad "C1: the call probe did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/c.err" | head -2)"
fi
[ "$NC1" = 5 ] || fail=1
[ "$NCP" = 0 ] || bad "C1: $NCP push / \`ldr xN, [sp], #16\` pairs left in the call probe"
NC2=0
NTL=$(grep -c 'assert_eq(' "$TL")
rc=0; "$T/cca" < "$TL" > "$T/tl" 2> "$T/tl.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/tl" ] || bad "C2: $TL did not compile for aarch64 (rc $rc): $(grep -v '^note' "$T/tl.err" | head -2)"
if [ -n "$QBIN" ]; then
    if [ -x "$T/c" ]; then
        rc=0; timeout 60 "$QBIN" "$T/c" > /dev/null 2>&1 || rc=$?
        if [ "$rc" = 42 ]; then NC2=$((NC2 + 1)); else bad "C2: the call probe exited $rc under $QBIN (want 42; 100 + K: the K-argument call read a wrong parameter)"; fi
    fi
    if [ -s "$T/tl" ]; then
        chmod +x "$T/tl"
        rc=0; timeout 60 "$QBIN" "$T/tl" > "$T/tl.out" 2>&1 || rc=$?
        if [ "$rc" = 0 ] && grep -qx "$NTL passed, 0 failed ($NTL total)" "$T/tl.out"; then NC2=$((NC2 + 1)); else bad "C2: $TL under $QBIN: exit $rc, want '$NTL passed, 0 failed': $(grep -m3 'FAIL' "$T/tl.out" | tr '\n' ' ')$(tail -1 "$T/tl.out")"; fi
    fi
fi

# ---- A4: the stamps ----
NA4=0
for e in "x + ok" "x * true" "x - ok" "x ^ ok" "x | false"; do
    printf 'fn f(x): i64 {\n    var ok: bool = true;\n    var b: bool = %s;\n    return b;\n}\nvar r = f(3);\nsyscall(60, r);\n' "$e" > "$T/s.cyr"
    xrc=0; "$CC" < "$T/s.cyr" > "$T/sx" 2> "$T/sx.err" || xrc=$?
    arc=0; "$T/cca" < "$T/s.cyr" > "$T/sa" 2> "$T/sa.err" || arc=$?
    xm=$(grep -m1 '^error' "$T/sx.err" || true)
    am=$(grep -m1 '^error' "$T/sa.err" || true)
    if [ "$xrc" != 1 ] || [ -z "$xm" ]; then bad "A4: the x86 reference compiled \`var b: bool = $e;\` (rc $xrc) - the row tests nothing"; continue; fi
    if [ "$arc" = "$xrc" ] && [ "$am" = "$xm" ]; then NA4=$((NA4 + 1)); else bad "A4: aarch64 \`var b: bool = $e;\` rc $arc '$am', x86 rc $xrc '$xm'"; fi
done
[ "$NA4" = 5 ] || fail=1

# ---- A5: the stamp list is whole ----
SV=src/backend/common/runtime.cyr
grep -q '^fn _cg_stamps_void(lo, hi)' "$SV" || { echo "FAIL: $G: _cg_stamps_void not found in $SV"; exit 1; }
for b in aarch64/emit.cyr common/operand_words.cyr x86/float.cyr; do
    grep -qE '^ +_cg_stamps_void\(' "src/backend/$b" || bad "A5: src/backend/$b takes code back and never calls _cg_stamps_void"
done
# a global's assignment, never a `var` (a local capture of the position)
grep -rhE '_[A-Za-z0-9_]+ = GCP\(S\)' src/frontend | sed -E 's/var _[A-Za-z0-9_]+ = GCP\(S\)//g' \
    | grep -oE '(^|[ {;])_[A-Za-z0-9_]+ = GCP\(S\)' | sed -E 's/^[ {;]//; s/ = GCP\(S\)//' | sort -u > "$T/stamps"
NST=$(grep -c . "$T/stamps" || true)
[ "$NST" -ge 14 ] || bad "A5: only $NST frontend globals assigned from GCP(S) found (14 at 6.7.20) - the reader is blind"
NA5=0; NA5W=0
while read -r s; do
    [ "$s" = _coro_entry_cp ] && continue
    NA5W=$((NA5W + 1))
    if grep -q "if ($s >= lo) { if ($s <= hi) {" "$SV"; then NA5=$((NA5 + 1)); else bad "A5: frontend stamp $s is not voided by _cg_stamps_void"; fi
done < "$T/stamps"

echo "  A1: $NA1 of $((NK + 2)) derived word sequences (one-word literals, a local, a two-word literal)"
echo "  A2: $NLEFT one-word shuttles left, $NFOLD one-word operands in x1 ($NROW probe rows)"
if [ -n "$QBIN" ]; then echo "  A3: $NA3 of 2 runs under $QBIN"; [ "$NA3" = 2 ] || fail=1
else echo "  A3: NOT RUN (no qemu-aarch64 / qemu-aarch64-static) - pi and ecb run $TC"; fi
echo "  A4: $NA4 of 5 bool shapes refused on aarch64 as on x86"
echo "  A5: $NA5 of $NA5W frontend stamps voided by the fold"
[ "$NA5" = "$NA5W" ] || fail=1
echo "  B1: $NB1 of $NCMP comparisons branch on their own flags"
echo "  B2: $NB2 comparison test kept (the if-expression join)"
if [ -n "$QBIN" ]; then echo "  B3: $NB3 of 2 runs under $QBIN"; [ "$NB3" = 2 ] || fail=1
else echo "  B3: NOT RUN (no qemu-aarch64) - pi and ecb run $TB"; fi
echo "  C1: $NC1 of 5 calls with each argument in its register, $NCP push / pop pairs left"
if [ -n "$QBIN" ]; then echo "  C2: $NC2 of 2 runs under $QBIN"; [ "$NC2" = 2 ] || fail=1
else echo "  C2: NOT RUN (no qemu-aarch64) - pi and ecb run $TL"; fi
if [ "$fail" != 0 ]; then echo "FAIL $G"; exit 1; fi
if [ -z "$QBIN" ]; then
    echo "SKIP: $G - qemu-aarch64 absent: the run axes (A3, B3, C2) did not run (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS $G: one-word right operands fold into x1 (every frontend stamp inside the fold voided); comparisons branch on their own flags; a call's last argument is a register move"
exit 0
