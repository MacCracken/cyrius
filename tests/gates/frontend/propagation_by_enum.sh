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
#
# On real machines too: tests/tcyr/crossos/option_propagation.tcyr.
#
# mutant: constructor_marked_late src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "                    if (is_stack_enum == 1) { _enum_ctor_class(S, rfi, ctor_arity); }\n" => "" -> "B (x86"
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

echo
floor=14   # 2 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: \`?\` asks what the called fn returns"
