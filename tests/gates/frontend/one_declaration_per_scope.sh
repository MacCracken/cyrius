#!/bin/sh
# Gate: a name is the innermost declaration's, whatever declares it: a const, a `var`, a destructure, a loop variable, a
# closure's parameter.
#
# THE DEFECTS. A closure's own names were compared with the consts of the fn around it as if in one scope: its
# parameter read the const, its own `var` was refused, its own const outlived it. No `var` in a top-level block hid a
# const of a block around it.
#
# ROWS (each program's exit status and every error and warning line it gets)
#   S  a const and the names of the scopes in and around its own: blocks, closures, top level
# Each runs on every target this box can run and is compiled for the two Macs. The values on real hardware:
# tests/tcyr/crossos/names_of_nested_scopes.tcyr.
#
# mutant: closure_reads_the_const src/frontend/parse/fn/const_eval.cyr _lc_hid "if (i < _lc_own) { return 1; }" => "" -> "S7 "
# mutant: hidden_at_the_closure src/frontend/parse/fn/const_eval.cyr _lc_enter "S64(e + 8, L64(e + 8) + (_lc_lvl << 40));" => "" -> "S11 "
# mutant: hidden_for_good src/frontend/parse/fn/const_eval.cyr _lc_leave "S64(e + 8, L64(e + 8) & 0xFFFFFFFF);" => "" -> "S12 "
# mutant: closure_const_stays src/frontend/parse/fn/const_eval.cyr _lc_leave "_lc_n = _lc_own;" => "" -> "S14 "
# mutant: closure_scope_shared src/frontend/parse/fn/const_eval.cyr _lc_base "if (_lc_own > _lc_floor) { return _lc_own; }" => "" -> "S8 "
# mutant: block_var_no_scope src/frontend/parse/fn/const_eval.cyr _lc_hid "return _gvs_in(S, name, d);" => "return 0;" -> "S1 "
# mutant: block_const_over_var src/frontend/parse/fn/const_eval.cyr _lc_dup_check "elif (_gvs_in(S, name, GSDEP(S)) == 1) { dup = 1; }" => "" -> "S4 "
# mutant: context_reads_the_block src/frontend/parse/fn/const_eval.cyr _var_here "return _gvs_in(S, noff, 1);" => "return 0;" -> "S18 "
# mutant: context_reads_the_capture src/frontend/parse/fn/const_eval.cyr _var_here "if (_cl_snap_find(S, noff) >= 0) { return 1; }" => "" -> "S19 "
# mutant: closure_ends_the_block src/frontend/parse/fn/const_eval.cyr _lc_enter "_gvs_lo = _gvs_lo + GSDEP(S) + 1;" => "" -> "S17 "
set -u
G=one_declaration_per_scope
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "${T:?}"' EXIT
mkdir -p "$T/cc" "$T/w"
cp -R "$ROOT/lib" "$T/w/lib" || { echo "FAIL: $G: no copy of lib/"; exit 1; }
cd "$T/w" || exit 1

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"
done

# line <a wanted line, short>: `L:C KIND` (`F:L:C KIND` in file F) names the message; `error:..` / `warning:..` is whole.
line() {
    case $1 in error:* | warning:*) printf '%s\n' "$1"; return 0 ;; esac
    at=${1% *}
    case $at in *:*:*) ;; *) at="<source>:$at" ;; esac
    k=${1##* }
    case $k in
        dup) m="duplicate variable" ;;
        const) m="'y' is already declared in this scope (a const)" ;;
        scope) m="'y' is already declared in this scope" ;;
        top) m="'y' is already declared as a top-level const" ;;
        enum) m="variable 'y' shadows an enum constant (rename the variable)" ;;
        variable) m="'y' is a variable - a const context takes only constants" ;;
        *) m="undefined variable '$k' (missing include or enum?)" ;;
    esac
    printf 'error:%s: %s\n' "$at" "$m"
}
# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>
row() {
    printf '%b' "$5" > p.cyr
    : > want
    if [ "$4" != - ]; then printf '%s\n' "$4" | tr '|' '\n' | while IFS= read -r l; do line "$l"; done > want; fi
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < p.cyr > "p.$leg" 2> err || rc=$?
        DRV_IMAGE=0   # 0 with a row that is to run: its target has not got an emitter the program needs yet
        if [ "$3" != no ]; then drv_wrote "$d" "$rc" "p.$leg" err "$1 ($leg): $2" || DRV_IMAGE=1; fi
        grep -aE '^(error|warning):' err > got || true
        if ! cmp -s got want; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-140 got | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        [ "$DRV_IMAGE" = 1 ] || continue
        if [ "$rc" != 0 ] || [ ! -s "p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/w/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "p.$leg.exe"
    done
}
P='fn pr(): (i64, i64) { return (1, 2); }\n'
P3='fn p3(): (i64, i64, i64) { return (1, 2, 3); }\n'
R='syscall(60, f());\n'
AL='include "lib/alloc.cyr"\n'
Q='var q = 1; q = 2;\n'
C='const y = 7;\n'
E='enum E { y = 7; }\n'

echo "S. a const and the scopes in and around it"
row S1 "a block's const, hidden by a var in a block inside" 27 - "${Q}if (q == 2) { const y = 7; { var y = 2; q = y; } q = q * 10 + y; }\nsyscall(60, q);\n"
row S2 "... by a destructure's name there" 27 - "${P}${Q}if (q == 2) { const y = 7; { var a, y = pr(); q = y; } q = q * 10 + y; }\nsyscall(60, q);\n"
row S3 "... by a loop variable" 37 - "${Q}var s = 0;\nif (q == 2) { const y = 7; for y in 0..3 { s = s + y; } q = s * 10 + y; }\nsyscall(60, q);\n"
row S4 "a const after a var in one block" no "2:32 scope" "${Q}if (q == 2) { var y = 7; const y = 3; q = y; }\nsyscall(60, q);\n"
row S5 "... after a destructure" no "3:38 scope" "${P}${Q}if (q == 2) { var a, y = pr(); const y = 3; q = y; }\nsyscall(60, q);\n"
row S6 "a const in a loop over its variable's name" 157 - "${Q}var s = 0;\nif (q == 2) { const y = 7; for y in 0..3 { const y = 5; s = s + y; } q = s * 10 + y; }\nsyscall(60, q);\n"
FC='fn f(): i64 { var q = 1; if (q == 1) { const y = 7; '
FE=' } return 0; }\n'
row S7 "a closure's parameter over a const of the block it stands in" 11 - "${FC}var g = |y| y + 1; return callptr(g, 10);${FE}$R"
row S8 "a closure's own var over the fn's const" 12 - "fn f(): i64 { const y = 7; var g = |x| { var y = 2; return x + y; }; return callptr(g, 10); }\n$R"
row S9 "... its own destructure" 12 - "${P}${FC}var g = |x| { var a, y = pr(); return x + y; }; return callptr(g, 10);${FE}$R"
row S10 "... its own const" 19 - "fn f(): i64 { const y = 7; var g = |x| { const y = 2; return x + y; }; return callptr(g, 10) + y; }\n$R"
row S11 "a closure where a var hides the const reads the var" 12 - "${AL}fn f(): i64 { const y = 7; var r = 0; if (r == 0) { var y = 2; var g = |x| x + y; r = callptr(g, 10); } return r; }\n$R"
row S12 "... and the const is read again after both" 197 - "${AL}fn f(): i64 { const y = 7; var r = 0; if (r == 0) { var y = 2; var g = |x| x + y; r = callptr(g, 10); } var h = |x| x + y; return r * 15 + callptr(h, 10); }\n$R"
row S13 "a closure reads the fn's const by name" 17 - "fn f(): i64 { const y = 7; var g = |x| x + y; return callptr(g, 10); }\n$R"
row S14 "a closure's const ends with it" no "1:82 y" "fn f(): i64 { var g = |x| { const y = 5; return x + y; }; return callptr(g, 1) + y; }\n$R"
row S15 "... and another may follow" 9 - "fn f(): i64 { var g = |x| { const y = 5; return x + y; }; const y = 3; return callptr(g, 1) + y; }\n$R"
row S16 "a block in a closure leaves the const of the block around it" 8 - "var y = 90;\n${FC}var g = |x| { if (x > 0) { return 1; } return 2; }; return y + callptr(g, 1);${FE}$R"
row S17 "... and the end of the top-level block it stands in" no "2:92 y" "${Q}if (q == 2) { var y = 2; var g = |x| { if (x > 0) { return 4; } return 5; }; } syscall(60, y);\n"
row S18 "a const context reads a block's var over a top-level const" no "3:44 variable" "${C}${Q}if (q == 2) { var y = 2; switch (7) { case y: { q = 1; } default: { q = 3; } } }\nsyscall(60, q);\n"
row S19 "... and a captured one" no "3:83 variable" "${AL}${C}fn f(): i64 { var r = 0; if (r == 0) { var y = 2; var g = |x| { switch (x) { case y: { return 1; } default: { return 2; } } return 3; }; r = callptr(g, 7); } return r; }\n$R"
row S20 "a closure in a closure" 12 - "${AL}fn f(): i64 { const y = 7; var g = |x| { if (x > 0) { var y = 2; var h = |z| z + y; return callptr(h, x); } return 0; }; return callptr(g, 10); }\n$R"
row S21 "a top-level block's const and a closure in it" 127 - "${AL}${Q}if (q == 2) { const y = 7; { var y = 2; var g = |x| x + y; q = callptr(g, 10); } q = q * 10 + y; }\nsyscall(60, q);\n"


if [ "$GATE_ROWS" -lt 140 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 140)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
echo "PASS: $G — $GATE_ROWS rows: a scope declares a name once, and a name is its innermost declaration's$DRV_NOTYET_SAID"
