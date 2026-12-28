#!/bin/sh
# tests/gates/frontend/switch_labels.sh — 6.8.6
#
# WHAT A `switch`'S LABELS SAY (docs/development/issues/2026-12-28-stacked-case-labels-leave-the-first-one-empty-with-no-message.md;
# the user's D2 of 6.8.6, 2026-12-28).
#
# THE DEFECTS (6.8.5 and before). One value in two labels ran the first body with fewer than four labels and on every
# target without a jump table, and the last one on x86_64 and PE with four or more.
#
# ROWS (each program's exit status and every error and warning line it gets, on every target)
#   D  one value in two labels: the first body, in the compares and in the jump table (agent default a9)
#
# mutant: last_of_a_value src/frontend/parse/switch.cyr PARSE_SWITCH "if (load32(ta) == 0) {" => "if (1 == 1) {" -> "D1 (x86"
set -u
G=switch_labels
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
skips=0
mkdir -p "$T/cc"

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>; FLAG is the compiler's
FLAG=""
row() {
    printf '%b' "$5" > "$T/p.cyr"
    : > "$T/want"
    [ "$4" = - ] || printf '%s\n' "$4" | tr '|' '\n' > "$T/want"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" ${FLAG:+"$FLAG"} < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        grep -aE '^(error|warning):' "$T/err" > "$T/got" || true
        if ! cmp -s "$T/got" "$T/want"; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-240 "$T/got" | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "$T/p.$leg.exe"
    done
}
# sw <the labels and bodies>: a fn that answers for d, 9 past the switch
sw() { printf 'const K = 6;\\nfn f(d): i64 { var r = 0; switch (d) { %s } return 9; }\\n' "$1"; }

echo "D. one value in two labels: the first body"
row D1 "the jump table" 1 - "$(sw 'case 1: return 1; case 2: return 2; case 3: return 3; case 4: return 4; case 1: return 5; default: return 0;')syscall(60, f(1));\n"
row D2 "the compares" 1 - "$(sw 'case 6: return 1; case 6: return 2; default: return 0;')syscall(60, f(6));\n"
row D3 "the table's first and last entry, a value twice more, and what stands beside them" 152 - "$(sw 'case 4: return 1; case 9: return 5; case 5: return 2; case 9: return 6; case 4: return 7; case 7: return 3; case 9: return 8; default: return 0;')syscall(60, f(4) * 100 + f(9) * 10 + f(5) + f(6) + f(8));\n"
row D4 "a constant and its number, in the table" 23 - "$(sw 'case K: r = 2; break; case 7: r = 3; break; case 8: r = 4; break; case 5 + 1: r = 5; break; default: r = 6;' | sed 's/return 9/return r/')syscall(60, f(6) * 10 + f(7));\n"

if [ "$GATE_ROWS" -lt 24 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 24)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a value's first body is its body, on every target"
