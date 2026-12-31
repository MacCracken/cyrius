#!/bin/sh
# tests/gates/frontend/propagation_by_enum.sh — 6.8.8
#
# `expr?` ASKS WHAT THE CALLED FN RETURNS. A `: stack` enum's value is two registers, the tag and the payload, and `?` has to know
# that before the call is parsed: it reads the fn's own `return`s, wherever the fn stands. What it did not see it took for the address
# of a box, and read through the tag (SIGSEGV, compile rc 0). docs/development/issues/archived/2026-12-30-propagation-of-a-fn-that-
# returns-only-empty-variants-crashes.md.
#
# ROWS: each program, its exit status, on every target this box runs what it writes
#   B   the enum declared below the functions that use it: `f(..)?` SIGSEGV, `var v = f(..);` kept the tag in silence
#   C   a chain of forwarders, each above what it forwards: SIGSEGV from the eighth link on. Each below it too, and methods between them
#
# On real machines too: tests/tcyr/crossos/option_propagation.tcyr.
#
# mutant: constructor_marked_late src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "                    if (is_stack_enum == 1) { _enum_ctor_class(S, rfi, ctor_arity); }\n" => "" -> "B (x86"
# mutant: six_rounds src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        back = back + 2;\n        if (back >= 12) { go = 0; }" -> "C (x86"
# mutant: units_in_one_direction src/frontend/parse/pair_scan.cyr _pair_prescan "        back = 1 - back;" => "        go = 0;" -> "C (x86"
set -u
G=propagation_by_enum
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"
skips=0

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <exit status> <what>, the program on stdin: it compiles with no error and no warning, and gives that status
row() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ] || grep -aqE '^(error|warning):' "$T/err"; then
            bad "$1 ($leg): $3: rc $rc: $(grep -aE '^(error|warning):' "$T/err" | head -1 | cut -c1-200)"
            continue
        fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $3: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$2" ]; then ok "$1 ($leg): $3: $2"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
        rm -f "$T/p.$leg.exe"
    done
}

# refused <id> <what> <the error line wanted, `line:column: words`>, the program on stdin: that error alone, nothing written
refused() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        got=$(grep -aE '^(error|warning):' "$T/err" | sed 's/^error:<source>://')
        if [ "$rc" != 0 ] && [ ! -s "$T/p.$leg" ] && [ "$got" = "$3" ]; then ok "$1 ($leg): $2: refused"
        else bad "$1 ($leg): $2: rc $rc, $(printf '%s' "$got" | head -2 | cut -c1-230 | tr '\n' '|') want $3"; fi
    done
}
BOTH='a `: stack` enum returns two values — bind both: `var tag, val = f();`'

# ── B ── the enum below its use
row B 205 "v = half(n)?; with the enum below" <<'P'
fn t(n): i64 { var v = half(n)?; return Go(v + 200); }
fn half(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }
fn m(): i64 { var a, b = t(10); var c, d = t(7); return a * 100 + b + (c - 1) * 100 + d - 9; }
enum E: stack { Go(v); No(e); }
syscall(60, m());
P
refused B+a "var v = half(4);, the enum below" "2:21: $BOTH" <<'P'
fn half(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }
fn m(): i64 { var v = half(4); return v; }
enum E: stack { Go(v); No(e); }
syscall(60, m());
P

# ── C ── a long chain of forwarders
chain() {   # <where the caller stands> <1: each forwarder above what it forwards, 0: below> <1: every fourth one a method>: 205
    awk -v below="$1" -v up="$2" -v me="$3" 'BEGIN {
        print "enum E: stack { Go(v); No(e); }\nstruct S { a: i64; }\nvar s: S = S { 1 };"
        t = "fn t(n): i64 { var v = f0(n)?; return Go(v + 200); }"
        if (!below) print t
        for (i = 0; i <= 40; i++) {
            k = up ? i : 40 - i
            if (k == 40) print "fn f40(n) { if (n % 2 == 0) { return Go(n / 2); } return No(9); }"
            else if (me && k % 4 == 3) print "impl S { fn g" k "(self, n) { return f" k + 1 "(n); } }\nfn f" k "(n) { return s.g" k "(n); }"
            else print "fn f" k "(n) { return f" k + 1 "(n); }"
        }
        if (below) print t
        print "fn m(): i64 { var a, b = t(10); var c, d = t(7); return a * 100 + b + (c - 1) * 100 + d - 9; }\nsyscall(60, m());"
    }' > "$T/chain"
}
chain 0 1 0; row C 205 "forty links, each above the next" < "$T/chain"
chain 1 0 0; row C+a 205 "forty links, each below the next" < "$T/chain"
chain 0 1 1; row C+b 205 "... above, every fourth through a method" < "$T/chain"
chain 0 0 1; row C+c 205 "... below, every fourth through a method, the caller above them all" < "$T/chain"

echo
floor=42   # 6 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: \`?\` asks what the called fn returns"
