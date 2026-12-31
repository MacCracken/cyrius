#!/bin/sh
# const_rhs_fold.sh — 6.7.20: an operator's constant right operand reaches rcx without a trip round the stack, and
# an add / sub / and / or / xor / cmp takes it as its own immediate (x86: ELF, PE, Mach-O x86).
#
# WHY. A binary operator evaluates its left side, pushes it, evaluates the right into rax, then `mov rcx, rax;
# pop rax; OP rax, rcx`. With a literal on the right that is `push rax; mov eax, K; mov rcx, rax; pop rax` — 13
# bytes (10 with `xor eax, eax`) that only put K in rcx: 27,464 sites in cycc before it (and 12,077 that the
# commutative combine had made `push; mov eax, K; pop rcx`). EPOPR now takes the four back for `mov ecx, K` /
# `xor ecx, ecx` when they are the last emit as EPUSHR / EMOVI / EMOVCA wrote them, with no landing since the
# push (x86/emit.cyr `_kfold_pop`); rax, rcx, the stack and the flags are as they were. And when that `mov ecx,
# K` is still the last emit, the op takes K as its immediate (`_kfold_take`): `OP rax, imm8` (K < 128) / `imm32`
# (K < 2^31) for add / sub / and / or / xor / cmp, `test rax, rax` for `cmp rax, 0`, `shl / shr / sar rax, imm8`,
# `imul rax, rax, imm` — only a division keeps `mov ecx, K` (there is no divide-by-immediate).
#
# ROWS. All built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one). The shapes
# are counted on the instructions' bytes.
#   (1) the crossos row (const_rhs_fold, every operator against 0 / 1 / 127 / 128 / 255 / 2^31 - 1 and the shapes
#       round it) and the compiler's own build hold no `push; mov eax, K | xor eax, eax; mov rcx, rax; pop rax`
#       and no `mov ecx, K | xor ecx, ecx` followed by `add / sub / and / or / xor / cmp rax, rcx`, `shl / shr /
#       sar rax, cl` or `imul rcx` (`imul rax, rcx` since 6.8.8); the row holds at least 200 `OP rax, imm` / `test rax, rax` (the fold ran).
#   (2) the crossos row, default, CYRIUS_DCE=1 and CYRIUS_IR=3: every assertion passes.
#   (3) CYRIUS_IR=1 is analysis only: its build of src/ is the default build's bytes (the four IR nodes become one
#       IR_LOAD_IMM_X1 with the bytes).
#   (4) CYRIUS_IR=3's constant fold still folds a constant left operand over the new shape (`movabs rax, a; OP rax,
#       b`): `0x123456789 * 3` (`imul rax, rax, 3`) and `0x123456789 & 3`, neither of them the parser's nor (6.8.8) the
#       emitters', whose constants have 32 bits, fold and compute. And it never
#       folds an op whose flags a jcc reads (`if (70000 - 69992)`: the condition skips its `test rax, rax` after
#       an add / sub / and / or / xor, and a folded `mov eax, imm` writes no flags): the immediate form (sub /
#       and), the shuttle forms (constants past imm32: `push; movabs; mov rcx, rax; pop rax` and the commutative
#       `push; movabs; pop rcx`), an `&&` link, an `||` alternative and a `while` condition all branch right;
#       `70000 * 3` (imul writes no ZF the condition trusts: it tests) still folds.
#   (5) a field or slot offset is one byte up to 127 and four from 128, in `add rcx, imm` (EADDIMM_X1) and, since 6.8.8, in
#       the store's own address: the row holds no `48 81 c1` with an immediate under 128, some `48 83 c1`, and its field at
#       byte 128 is stored through `[rcx + 0x80]` with four bytes (`48 89 81 80 00 00 00`; a byte 0x80 would be -128).
#   (7) 6.8.8: two constants of 32 bits are one (x86/opnd.cyr `_kk`): `0 - 5`, `70000 * 3`, `-10 / 3`, `-10 % 3`, `~7`, a shift,
#       names; the fns hold one move to rax each and no operator. A constant right side below 0 is the operator's own, as
#       a byte: `x == -1`, `x & ~7`, `x + -5`. `x * C` by a name of a power of two is a shift, `x / 1`, `x * 1` nothing. A division of constants
#       by 0 is no constant: it stops the program.
#   (6) a struct literal's slots are zeroed from one base stepped 8 a word (`mov [rcx], rax; add rcx, 8; mov
#       [rcx], rax`), not a `lea` and an offset per word: the row holds that chain.
# Mutations (6.7.20), each in a scratch copy: `_kfold_pop` answering 0 -> (1) RED (the row and the compiler hold
# their shuttles); `_kfold_op` answering 0 -> (1) RED (both hold `mov ecx, K; OP rax, rcx`); no fold under
# CYRIUS_IR -> (3) RED; ir_const_fold without the immediate-form arm -> (4) RED (0 folds); ir_const_fold without its
# `_ir_flags_read_next` guard -> (4) RED (the branch shapes return 0); EADDIMM_X1 without its
# imm8 form -> (5) RED; `_sl_zero_slots` re-taking the base per word -> (6) RED. The landing guards (EPATCH / `_cg_landing_reset` clearing the record, the jump-target count) have no
# row: the record requires the push, the load and the `mov rcx, rax` to be adjacent, which no construct lands
# between — they are there for the one that someday does. CHANGELOG [6.7.20]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: const_rhs_fold: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: const_rhs_fold: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: const_rhs_fold: neither objdump nor llvm-objdump is installed - the shapes cannot be counted"; exit 1; }
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: const_rhs_fold: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: const_rhs_fold: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
build() {
    n=$1; s=$2; shift 2
    if env "$@" "$T/cc" < "$s" > "$T/$n" 2> "$T/$n.err" && [ -s "$T/$n" ]; then chmod +x "$T/$n"; return 0; fi
    bad "$n: does not compile: $(grep -m1 '^error' "$T/$n.err")"
    return 1
}
runrc() { rc=0; (cd "$T" && timeout 60 "./$1" > "$T/$1.out" 2>&1) || rc=$?; echo "$rc"; }
# shapes <binary>: "<push / mov eax, K / mov rcx, rax / pop rax> <mov ecx, K then OP rax, rcx> <OP rax, imm>"
shapes() {
    "$OD" -d "$1" 2> /dev/null | awk '
    /^ *[0-9a-f]+:/ {
        sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
        for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
        ins[n++] = s
    }
    END {
        sh = 0; mo = 0; oi = 0;
        for (i = 0; i < n; i++) {
            if (i + 3 < n && ins[i] == "50" && (ins[i+1] ~ /^b8 / || ins[i+1] == "31 c0") && ins[i+2] == "48 89 c1" && ins[i+3] == "58") sh++;
            if (i + 1 < n && (ins[i] ~ /^b9 / || ins[i] == "31 c9") && (ins[i+1] ~ /^48 (01|29|21|09|31|39) c8$/ \
                || ins[i+1] ~ /^48 d3 (e0|e8|f8)$/ || ins[i+1] == "48 f7 e9" || ins[i+1] == "48 0f af c1")) mo++;
            if (ins[i] ~ /^48 83 (c0|c8|e0|e8|f0|f8) / || ins[i] ~ /^48 (05|0d|25|2d|35|3d) / || ins[i] == "48 85 c0") oi++;
        }
        print sh, mo, oi
    }'
}
row=const_rhs_fold
src=tests/tcyr/crossos/$row.tcyr
[ -f "$src" ] || { echo "FAIL: const_rhs_fold: $src is missing"; exit 1; }

# ── row 1: no shuttle left, in the row and in the compiler ──────────────────────────────────────
if build "$row" "$src"; then
    set -- $(shapes "$T/$row")
    if [ "$1" = 0 ] && [ "$2" = 0 ] && [ "$3" -ge 200 ]; then ok "(1) $row: no constant shuttle, no mov ecx, K; OP rax, rcx, $3 OP rax, imm"
    else bad "(1) $row: $1 constant shuttles, $2 mov ecx, K; OP rax, rcx (want 0 0), $3 OP rax, imm (want >= 200)"; fi
fi
if "$T/cc" < src/main.cyr > "$T/cc2" 2> /dev/null && [ -s "$T/cc2" ]; then
    set -- $(shapes "$T/cc2")
    if [ "$1" = 0 ] && [ "$2" = 0 ]; then ok "(1) the compiler: no constant shuttle, no mov ecx, K; OP rax, rcx ($3 OP rax, imm)"
    else bad "(1) the compiler holds $1 constant shuttles and $2 mov ecx, K; OP rax, rcx (want 0 0)"; fi
else
    bad "(1) the src/-built compiler does not build src/"
fi

# ── row 2: the crossos row, default, CYRIUS_DCE=1 and CYRIUS_IR=3 ───────────────────────────────
for mode in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_IR=3; do
    n=$row$(echo "$mode" | tr -d '_=')
    if build "$n" "$src" "$mode"; then
        rc=$(runrc "$n")
        if [ "$rc" = 0 ] && tail -1 "$T/$n.out" | grep -q " passed, 0 failed"; then ok "(2) $row $mode: $(tail -1 "$T/$n.out")"
        else bad "(2) $row $mode: exit $rc, got: $(tail -1 "$T/$n.out")"; fi
    fi
done

# ── row 3: CYRIUS_IR=1 emits the default build's bytes ─────────────────────────────────────────
if [ -s "$T/cc2" ]; then
    if CYRIUS_IR=1 "$T/cc" < src/main.cyr > "$T/cci" 2> /dev/null && cmp -s "$T/cci" "$T/cc2"; then ok "(3) CYRIUS_IR=1 builds the default build's bytes"
    else bad "(3) the CYRIUS_IR=1 build of src/ differs from the default build"; fi
fi

# ── row 4: CYRIUS_IR=3's constant fold over the new shapes ─────────────────────────────────────
cat > "$T/fold.cyr" <<'PROBE'
fn neg1(): i64 { return 0 - 1; }
fn mul3(): i64 { return 0x123456789 * 3; }
fn and3(): i64 { return 0x123456789 & 3; }
fn g1(x): i64 { var z = x - x; if (70000 - 69992) { return 1 + z; } return 0; }
fn g2(x): i64 { var z = x - x; if (70000 & 24) { return 1 + z; } return 0; }
fn g3(x): i64 { var z = x - x; if (70000 * 3) { return 1 + z; } return 0; }
fn g4(x): i64 { var z = x - x; if (0x300000000 - 0x100000000) { return 1 + z; } return 0; }
fn g5(x): i64 { var z = x - x; if (0x300000000 & 0x100000000) { return 1 + z; } return 0; }
fn g6(x): i64 { var z = x - x; if (x == 5 && 70000 - 69992) { return 1 + z; } return 0; }
fn g7(x): i64 { var z = x - x; if (70000 - 69992 || x == 9) { return 1 + z; } return 0; }
fn g8(x): i64 { var z = x - x; var n = 0; while (70000 - 69992) { n = n + 1; if (n == 3) { return 1 + z; } } return 0; }
var ok = 0;
if (neg1() == 0 - 1) { ok = ok + 1; }
if (mul3() == 0x369D0369B) { ok = ok + 2; }
if (and3() == 1) { ok = ok + 4; }
var br = g1(5) + g2(5) * 2 + g3(5) * 4 + g4(5) * 8 + g5(5) * 16 + g6(5) * 32 + g7(5) * 64 + g8(5) * 128;
if (ok != 7) { syscall(60, 248 + ok); }
syscall(60, 255 - br);
PROBE
if build fold "$T/fold.cyr" CYRIUS_IR=3; then
    rc=$(runrc fold)
    nf=$(sed -n 's/^ir: .* \([0-9][0-9]*\) folds.*/\1/p' "$T/fold.err" | head -1)
    if [ "$rc" = 0 ] && [ "${nf:-0}" -ge 2 ]; then ok "(4) CYRIUS_IR=3 folds the two ($nf folds), all three compute, and the eight branches on a constant go right"
    else bad "(4) CYRIUS_IR=3: exit $rc (want 0; else the branch bits that went wrong, 1 g1 .. 128 g8, or 248 + the values that computed), ${nf:-0} folds (want >= 2)"; fi
fi

# ── row 5: EADDIMM_X1's imm8 form ──────────────────────────────────────────────────────────────
if [ -s "$T/$row" ]; then
    set -- $("$OD" -d "$T/$row" 2> /dev/null | awk '
        /^ *[0-9a-f]+:/ {
            sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
            for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
            if (s ~ /^48 81 c1 [0-7][0-9a-f] 00 00 00$/) small++;
            if (s ~ /^48 83 c1 /) short++;
            if (s ~ /^48 (81 c1|89 8[0-7]|c7 8[0-7]) 80 00 00 00/) at128++;
            if (s ~ /^48 (89 4[0-7]|c7 4[0-7]) 80/) small++;
        }
        END { print small + 0, short + 0, at128 + 0 }')
    if [ "$1" = 0 ] && [ "$2" -ge 1 ] && [ "$3" -ge 1 ]; then ok "(5) $row: no add rcx, imm32 under 128, $2 add rcx, imm8, the byte-128 field at four bytes"
    else bad "(5) $row: $1 add rcx, imm32 under 128 or offsets 0x80 in a byte (want 0), $2 add rcx, imm8 (want >= 1), $3 offsets 0x80 in four bytes (want >= 1)"; fi
    set -- $("$OD" -d "$T/$row" 2> /dev/null | awk '
        /^ *[0-9a-f]+:/ {
            sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
            for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
            ins[n++] = s
        }
        END { c = 0; for (i = 0; i + 2 < n; i++) if (ins[i] == "48 89 01" && ins[i+1] == "48 83 c1 08" && ins[i+2] == "48 89 01") c++; print c }')
    if [ "$1" -ge 19 ]; then ok "(6) $row: struct-literal slots zeroed along one stepped base ($1 store / add 8 / store)"
    else bad "(6) $row: $1 store / add rcx, 8 / store (want >= 19: the 20-word literal's zeroing)"; fi
fi

# ── row 7: two constants are one, and a negative one is an operand ─────────────────────────────
cat > "$T/two.cyr" <<'PROBE'
const A = 70000;
const C64 = 64;
enum E { X = 8; }
fn t1(): i64 { return 0 - 5; }
fn t2(): i64 { return 70000 * 3 - A / 7 + (-10 / 3) * (-10 % 3); }
fn t3(): i64 { return ~7 ^ (A << 10) >> 3 | (0 - 9) >>> 1; }
fn t4(): i64 { return (0x7FFFFFFF * 0x7FFFFFFF) & 0x7FFFFFFF; }
fn n1(x): i64 { if (x == -1) { return 1; } return 2; }
fn n2(x): i64 { return x & ~7; }
fn n3(x): i64 { return x + -5; }
fn n4(x): i64 { return x * -3; }
fn m1(x): i64 { return x * C64; }
fn m2(x): i64 { return x / 1; }
fn m3(x): i64 { return x * 1; }
fn m4(x): i64 { return x * E.X; }
fn last(): i64 { return 0; }
fn o(v): i64 { return v; }
var ok = 0;
if (t1() == o(0) - o(5)) { ok += 1; }
if (t2() == o(210000) - o(10000) + (o(0) - o(3)) * (o(0) - o(1))) { ok += 2; }
if (t3() == ((o(0) - o(8)) ^ (o(70000) << o(10)) >> o(3) | (o(0) - o(9)) >>> o(1))) { ok += 4; }
if (t4() == 1) { ok += 8; }
if (n1(o(0) - 1) == 1 && n1(o(0xFFFFFFFF)) == 2 && n2(o(0) - 1) == o(0) - 8 && n3(o(3)) == o(0) - o(2)) { ok += 16; }
if (n4(o(7)) == o(0) - o(21) && m1(o(3)) == 192 && m2(o(9)) == 9 && m3(o(9)) == 9 && m4(o(0) - o(2)) == o(0) - o(16)) { ok += 32; }
if ((o(9) % 1) + o(9) * 0 == 0) { ok += 64; }
syscall(60, 127 - ok);
PROBE
if build two "$T/two.cyr" CYRIUS_SYMS="$T/two.syms"; then
    rc=$(runrc two)
    if [ "$rc" = 0 ]; then ok "(7) the values"; else bad "(7) the values: exit $rc, the sum of those that are wrong: 1 t1, 2 t2, 4 t3, 8 t4, 16 n1 n2 n3, 32 n4 m1 to m4, 64"; fi
    "$OD" -d "$T/two" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$T/two.dis"
    for f in t1:0 t2:0 t3:0 t4:0 n1:0 n2:0 n3:0 n4:0 m1:1 m2:0 m3:0 m4:1; do
        w=${f#*:}; f=${f%:*}
        set -- $(awk -v f="$f" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$T/two.syms") 0 0
        awk -v lo="$1" -v hi="$2" 'function pad(h) { while (length(h) < 16) h = "0" h; return h }
            { a = $1; sub(/:$/, "", a); a = pad(a) } a >= pad(lo) && a < pad(hi) { sub(/^ *[0-9a-f]+:[ \t]*/, ""); print }' "$T/two.dis" > "$T/b"
        n=$(wc -l < "$T/b"); c=$(grep -cE '^(b8|48 b8|48 c7 c0) ' "$T/b" || true)
        s=$(grep -cE '^48 (0f af|f7|99|c1) ' "$T/b" || true); m=$(grep -cE '^48 (6[9b]|2[9bd]|0[1359bd]|3[13]|8[13] [cef]) ' "$T/b" || true)
        case $f in
            t*) if [ "$n" -gt 4 ] && [ "$c" = 1 ] && [ "$s$m" = 00 ]; then ok "(7) $f: one constant"
                else bad "(7) $f: $c constants, $((s + m)) operators in $n instructions (want 1 0)"; fi ;;
            *) x=$(grep -cE '^(b9|48 b9|48 c7 c1) ' "$T/b" || true)
                if [ "$n" -gt 4 ] && [ "$x" = 0 ] && [ "$s" = "$w" ]; then ok "(7) $f"
                else bad "(7) $f: $x constants in rcx (want 0), $s shifts, divisions and multiplies by a register (want $w)"; fi ;;
        esac
    done
fi
# a division by 0 stops the program, a constant one too: it is never worked out
for x in '5 / 0' '5 % 0' '(0 - 70000) / (3 - 3)' 'Z % Z'; do
    printf 'const Z = 0;\nfn f(): i64 { return %s; }\nsyscall(60, f() & 1);\n' "$x" > "$T/dz.cyr"
    if build dz "$T/dz.cyr"; then rc=$(runrc dz 2> /dev/null); if [ "$rc" = 136 ]; then ok "(7) $x stops"; else bad "(7) $x: exit $rc, want 136 (SIGFPE)"; fi; fi
done

if [ "$fails" = 0 ]; then echo "PASS: const_rhs_fold — a constant right operand reaches rcx without a push / pop, and is the op's immediate"; exit 0; fi
echo "FAIL: const_rhs_fold — $fails check(s) failed"
exit 1
