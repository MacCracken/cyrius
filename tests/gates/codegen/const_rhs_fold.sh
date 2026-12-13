#!/bin/sh
# const_rhs_fold.sh — 6.7.20: an operator's constant right operand reaches rcx without a trip round the stack
# (x86: ELF, PE, Mach-O x86).
#
# WHY. A binary operator evaluates its left side, pushes it, evaluates the right into rax, then `mov rcx, rax;
# pop rax; OP rax, rcx`. With a literal on the right that is `push rax; mov eax, K; mov rcx, rax; pop rax` — 13
# bytes (10 with `xor eax, eax`) that only put K in rcx: 27,464 sites in cycc before it (and 12,077 that the
# commutative combine had made `push; mov eax, K; pop rcx`). EPOPR now takes the four back for `mov ecx, K` /
# `xor ecx, ecx` when they are the last emit as EPUSHR / EMOVI / EMOVCA wrote them, with no landing since the
# push (x86/emit.cyr `_kfold_pop`); rax, rcx, the stack and the flags are as they were.
#
# ROWS. All built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one). The shapes
# are counted on the instructions' bytes.
#   (1) the crossos row (const_rhs_fold, every operator against 0 / 1 / 127 / 128 / 255 / 2^31 - 1 and the shapes
#       round it) and the compiler's own build hold no `push; mov eax, K | xor eax, eax; mov rcx, rax; pop rax`;
#       the row holds at least 200 `mov ecx, K` / `xor ecx, ecx` (the fold ran).
#   (2) the crossos row, default, CYRIUS_DCE=1 and CYRIUS_IR=3: every assertion passes.
#   (3) CYRIUS_IR=1 is analysis only: its build of src/ is the default build's bytes (the four IR nodes become one
#       IR_LOAD_IMM_X1 with the bytes).
#   (4) CYRIUS_IR=3's constant fold still folds a constant left operand over the new shape (`mov eax, a; mov ecx,
#       b; OP`): `0 - 1`, `70000 * 3` and `70000 & 3` (none of them the parser's) fold, and compute.
# Mutations (6.7.20), each in a scratch copy: `_kfold_pop` answering 0 -> (1) RED (the row and the compiler hold
# their shuttles); no fold under CYRIUS_IR -> (3) RED; ir_const_fold without the IR_LOAD_IMM_X1 arm -> (4) RED (0
# folds). The landing guards (EPATCH / `_cg_landing_reset` clearing the record, the jump-target count) have no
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
# shapes <binary>: "<push / mov eax, K / mov rcx, rax / pop rax> <mov ecx, K / xor ecx, ecx>"
shapes() {
    "$OD" -d "$1" 2> /dev/null | awk '
    /^ *[0-9a-f]+:/ {
        sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
        for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
        ins[n++] = s
    }
    END {
        sh = 0; mc = 0;
        for (i = 0; i < n; i++) {
            if (i + 3 < n && ins[i] == "50" && (ins[i+1] ~ /^b8 / || ins[i+1] == "31 c0") && ins[i+2] == "48 89 c1" && ins[i+3] == "58") sh++;
            if (ins[i] ~ /^b9 / || ins[i] == "31 c9") mc++;
        }
        print sh, mc
    }'
}
row=const_rhs_fold
src=tests/tcyr/crossos/$row.tcyr
[ -f "$src" ] || { echo "FAIL: const_rhs_fold: $src is missing"; exit 1; }

# ── row 1: no shuttle left, in the row and in the compiler ──────────────────────────────────────
if build "$row" "$src"; then
    set -- $(shapes "$T/$row")
    if [ "$1" = 0 ] && [ "$2" -ge 200 ]; then ok "(1) $row: no constant shuttle, $2 mov ecx, K"
    else bad "(1) $row: $1 constant shuttles (want 0), $2 mov ecx, K (want >= 200)"; fi
fi
if "$T/cc" < src/main.cyr > "$T/cc2" 2> /dev/null && [ -s "$T/cc2" ]; then
    set -- $(shapes "$T/cc2")
    if [ "$1" = 0 ]; then ok "(1) the compiler: no constant shuttle ($2 mov ecx, K)"
    else bad "(1) the compiler holds $1 constant shuttles (want 0)"; fi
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
fn mul3(): i64 { return 70000 * 3; }
fn and3(): i64 { return 70000 & 3; }
var ok = 0;
if (neg1() == 0 - 1) { ok = ok + 1; }
if (mul3() == 210000) { ok = ok + 10; }
if (and3() == 0) { ok = ok + 100; }
syscall(60, 111 - ok);
PROBE
if build fold "$T/fold.cyr" CYRIUS_IR=3; then
    rc=$(runrc fold)
    nf=$(sed -n 's/^ir: .* \([0-9][0-9]*\) folds.*/\1/p' "$T/fold.err" | head -1)
    if [ "$rc" = 0 ] && [ "${nf:-0}" -ge 3 ]; then ok "(4) CYRIUS_IR=3 folds the three ($nf folds) and they compute"
    else bad "(4) CYRIUS_IR=3: exit $rc (want 0), ${nf:-0} folds (want >= 3)"; fi
fi

if [ "$fails" = 0 ]; then echo "PASS: const_rhs_fold — a constant right operand reaches rcx without a push / pop"; exit 0; fi
echo "FAIL: const_rhs_fold — $fails check(s) failed"
exit 1
