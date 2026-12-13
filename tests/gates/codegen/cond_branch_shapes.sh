#!/bin/sh
# cond_branch_shapes.sh — 6.7.20: an `&&` / `||` link tests its left operand with one `test` and compares its right
# one once (x86).
#
# WHY. A link tested its left operand with `push rax; xor eax, eax; mov rcx, rax; pop rax; cmp rax, rcx` — the
# `cmp rax, 0` that ECONDCMP had replaced with `test rax, rax` in v5.6.8 — and normalized its right operand with an
# ECMPR right before ESETCC(18), which compares itself: `cmp rax, rcx; cmp rax, rcx` (1,980 of each in the 6.7.19
# line's cycc). Both now go through `_cond_op` (parse/ctrl.cyr), ECONDCMP's own test, and the duplicate cmp is gone.
#
# ROWS. All built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one). The shapes
# are counted on the instructions' bytes, so either objdump's syntax reads the same.
#   (1) the compiler's own build, and an integer-condition probe: no link shuttle (`50 / 31 c0 / 48 89 c1 / 58 /
#       48 39 c8 / je|jne`) and no `cmp rax, rcx` twice in a row; the probe exits 0.
#   (2) the crossos row (cond_branch_shapes), default, CYRIUS_DCE=1 and CYRIUS_IR=3: every assertion passes.
# Rows (2026-12-13): the 6.7.20 tree -> PASS. Mutation, in a scratch copy: the two link sites and the right-side
# ECMPR restored (pexpr.cyr) -> (1) RED (cycc: 480 je + 1,500 jne link shuttles, 1,980 double cmps).
# CHANGELOG [6.7.20]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: cond_branch_shapes: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cond_branch_shapes: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: cond_branch_shapes: neither objdump nor llvm-objdump is installed - the shapes cannot be counted"; exit 1; }
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: cond_branch_shapes: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: cond_branch_shapes: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
# build <name> <source> [env...]: compile with the src/-built compiler; 0 when it produced a non-empty binary
build() {
    n=$1; s=$2; shift 2
    if env "$@" "$T/cc" < "$s" > "$T/$n" 2> "$T/$n.err" && [ -s "$T/$n" ]; then chmod +x "$T/$n"; return 0; fi
    bad "$n: does not compile: $(grep -m1 '^error' "$T/$n.err")"
    return 1
}
# runrc <name>: the binary's exit code
runrc() { rc=0; (cd "$T" && timeout 60 "./$1" > "$T/$1.out" 2>&1) || rc=$?; echo "$rc"; }
# shapes <binary>: "<link shuttles> <double cmps>", counted on each instruction's bytes
shapes() {
    "$OD" -d "$1" 2> /dev/null | awk '
    /^ *[0-9a-f]+:/ {
        sub(/^ *[0-9a-f]+:[ \t]*/, ""); k = split($0, t, /[ \t]+/); s = "";
        for (j = 1; j <= k; j++) { if (t[j] ~ /^[0-9a-f][0-9a-f]$/) { s = s (s == "" ? "" : " ") t[j] } else { break } }
        ins[n++] = s
    }
    END {
        link = 0; dup = 0;
        for (i = 0; i + 1 < n; i++) {
            if (ins[i] == "48 39 c8" && ins[i+1] == "48 39 c8") dup++;
            if (i + 5 < n && ins[i] == "50" && ins[i+1] == "31 c0" && ins[i+2] == "48 89 c1" && ins[i+3] == "58" \
                && ins[i+4] == "48 39 c8" && ins[i+5] ~ /^0f 8[45] /) link++;
        }
        print link, dup
    }'
}

# ── row 1: the compiler's own build and an integer-condition probe ──────────────────────────────
cat > "$T/probe.cyr" <<'EOF'
var calls = 0;
fn bump(v): i64 { calls = calls + 1; return v; }
fn and2(a, b, c, d): i64 { if (a < b && c > d) { return 1; } return 0; }
fn or2(a, b, c, d): i64 { if (a < b || c > d) { return 1; } return 0; }
fn prec(a, b, c): i64 { if (a == 1 || b == 1 && c == 1) { return 1; } return 0; }
fn arith(n, m): i64 { if (n - 1 && m) { return 1; } return 0; }
fn sc(a): i64 { calls = 0; if (a > 0 && bump(1) == 1) { return calls; } return 10 + calls; }
var v = and2(1, 2, 5, 4) * 1000 + or2(2, 1, 4, 5) * 100 + prec(0, 1, 1) * 10 + arith(2, 1);
var w = (1 < 2 && 3 > 4) + (1 > 2 || 3 < 4) * 2;
syscall(60, v - 1011 + w - 2 + sc(0) - 10 + sc(1) - 1);
EOF
if build probe "$T/probe.cyr"; then
    rc=$(runrc probe); set -- $(shapes "$T/probe")
    if [ "$rc" = 0 ] && [ "$1" = 0 ] && [ "$2" = 0 ]; then ok "(1) the probe: exit 0, no link shuttle, no double cmp"
    else bad "(1) the probe: exit $rc (want 0), $1 link shuttles, $2 double cmps (want 0 0)"; fi
fi
if "$T/cc" < src/main.cyr > "$T/cc2" 2> "$T/cc2.err" && [ -s "$T/cc2" ]; then
    set -- $(shapes "$T/cc2")
    if [ "$1" = 0 ] && [ "$2" = 0 ]; then ok "(1) the compiler: no link shuttle, no double cmp"
    else bad "(1) the compiler holds $1 link shuttles and $2 double cmps (want 0 0)"; fi
else
    bad "(1) the src/-built compiler does not build src/: $(grep -m1 '^error' "$T/cc2.err")"
fi

# ── row 2: the crossos row, default, CYRIUS_DCE=1 and CYRIUS_IR=3 ───────────────────────────────
row=cond_branch_shapes
src=tests/tcyr/crossos/$row.tcyr
if [ -f "$src" ]; then
    want=$(grep -cE '^[[:space:]]*assert_eq\(' "$src")
    for mode in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_IR=3; do
        n=$row$(echo "$mode" | tr -d '_=')
        if build "$n" "$src" "$mode"; then
            rc=$(runrc "$n")
            if [ "$rc" = 0 ] && tail -1 "$T/$n.out" | grep -q "^$want passed, 0 failed"; then ok "(2) $row $mode: $want passed"
            else bad "(2) $row $mode: exit $rc, want '$want passed, 0 failed', got: $(tail -1 "$T/$n.out")"; fi
        fi
    done
else
    bad "(2) $src is missing"
fi

if [ "$fails" = 0 ]; then echo "PASS: cond_branch_shapes — && / || links test once and compare once"; exit 0; fi
echo "FAIL: cond_branch_shapes — $fails check(s) failed"
exit 1
