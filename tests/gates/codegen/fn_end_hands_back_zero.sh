#!/bin/sh
# fn_end_hands_back_zero.sh — 6.8.7 (D2, the user's decision of 2026-12-29): a fn that reaches its closing `}` without a
# `return` hands back 0, on every target; a fn whose end cannot be reached pays nothing for the rule.
#
# WHY. `fn f(a): i64 { if (a > 2) { g = 1; } }` gave what the accumulator held: `a` on x86_64 and riscv64, 0 on aarch64.
# No rule said so, and every change of the code before the `}` changed it. The rule was written for a bool fn (6.7.3)
# and a fn declared `: (T1, T2)` (6.7.13) only. Written into every fn it costs the compiler 45 KB, for the jump of the
# last `return` round it cannot be taken back (`_rp_retract`): so it is written where the end can be reached (`_fo_end`,
# src/frontend/parse/fn/ret.cyr), which in the compiler itself is in no fn at all.
#
# ROWS
#   T <label>   tests/tcyr/crossos/fn_end_hands_back_zero.tcyr, every kind of result and of end, by every compiler this
#               box can run the output of (a missing emulator is named). The five machines run it too.
#   M <mode>    the same on x86_64 with dead code out, CYRIUS_RELEASE=1, bounds, poison, coverage and PIE.
#   Z <shape>   the clearing of the result (`xor eax, eax`) counted in the x86_64 code of one fn: none more than in
#               a fn that returns its parameter where the end cannot be reached, a `#naked` fn's and one holding `asm`
#               included, and exactly one more where it can. Counted in the bytes: no objdump needed.
#   A <label>   an `async fn` (CYRIUS_ASYNC=1, so not in the table) with no `await` in it.
#   C           no fn of the compiler reaches its end: `cycc` built with the rule written loud (a word that is not 0) has
#               the size it has with 0, and compiles itself to the same bytes.
#
# mutant: written_after_a_return src/frontend/parse/fn/ret.cyr _fo_end "if (_ila_attrs(S, _fo_rti) == GTI(S)) { return 0; }" => "" -> "Z a last return"
# mutant: written_after_every_arm src/frontend/parse/fn/ret.cyr _fo_end "    if (_ar_exits(S, o, GTI(S)) == 1) { return 0; }\n" => "" -> "Z every arm returns"
# mutant: written_in_a_naked_fn src/frontend/parse/fn/ret.cyr _fo_end "    if (_cur_fn_naked == 1) { return 0; }\n" => "" -> "Z a #naked fn"
# mutant: written_after_asm src/frontend/parse/fn/ret.cyr _fo_def "    if (_fo_asm == 1) { if (_cur_fn_ret_scalar != MULTIRET_SID) { if (_bx_cur_is_bool(S) == 0) { return 0; } } }\n" => "" -> "Z an asm block"
# mutant: never_written src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "    _fo_def(S);\n" => "" -> "Z an if"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: fn_end_hands_back_zero: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: fn_end_hands_back_zero: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: fn_end_hands_back_zero: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fn_end_hands_back_zero: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT
unset CYRIUS_DCE CYRIUS_RELEASE CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_PIE CYRIUS_ASYNC 2>/dev/null || :
TAB=tests/tcyr/crossos/fn_end_hands_back_zero.tcyr
unrun=""

# table <row> <driver> <VAR=value or ->: the table compiled and run; its own FAIL lines follow a red row
table() {
    rm -f "$T/t" "$T/t.exe"
    p="$T/t"
    if [ "$(drv "$2" runs)" = wine ]; then p="$T/t.exe"; fi
    rc=0
    if [ "$3" = - ]; then "$T/$2" < "$TAB" > "$p" 2> "$T/t.err" || rc=$?
    else env "$3" "$T/$2" < "$TAB" > "$p" 2> "$T/t.err" || rc=$?; fi
    if [ $rc -ne 0 ] || [ ! -s "$p" ]; then bad "$1: does not compile"; sed -n 1,3p "$T/t.err"; return 0; fi
    chmod +x "$p"
    drv_run "$2" "$T" "$p" > "$T/t.out" 2> /dev/null || rc=$?
    if [ $rc -eq 0 ] && tr -d '\r' < "$T/t.out" | grep -qE '^1[0-9][0-9] passed, 0 failed'; then ok "$1"
    else bad "$1: exit $rc, $(tr -d '\r' < "$T/t.out" | grep -E '^[0-9]+ passed' || echo 'no summary')"; { grep -a 'FAIL' "$T/t.out" || :; } | sed -n 1,6p; fi
    return 0
}
for d in $(drivers runs!=none here=direct); do
    l=$(drv "$d" label)
    lrc=0; drv_leg "$d" "$T" || lrc=$?
    if [ $lrc -eq 77 ]; then unrun="$unrun $l ($DRV_WHY)"; echo "  not run: T $l: $DRV_WHY"; continue; fi
    if [ $lrc -ne 0 ]; then bad "T $l: $DRV_WHY"; continue; fi
    table "T $l" "$d" -
    case $l in x86|a64|rv64) ;; *) continue ;; esac
    cat > "$T/as.cyr" <<'E'
include "lib/alloc.cyr"
include "lib/async.cyr"
var g = 0;
fn loud(): (i64, i64, i64) { return (90, 91, 92); }
async fn f(x): i64 { if (x > 2) { return 7; } loud(); }
fn main(): i64 { alloc_init(); return await f(0) * 10 + await f(3); }
var r = main();
syscall(60, r);
E
    if CYRIUS_ASYNC=1 "$T/$d" < "$T/as.cyr" > "$T/as" 2> "$T/as.err" && [ -s "$T/as" ]; then
        chmod +x "$T/as"; rc=0; drv_run "$d" "$T" "$T/as" > /dev/null 2>&1 || rc=$?
        if [ $rc -eq 7 ]; then ok "A $l"; else bad "A $l: exit $rc, not 7"; fi
    else bad "A $l: does not compile"; sed -n 1,3p "$T/as.err"; fi
done
CYRIUS_COVERAGE_FILE="$T/cov"; export CYRIUS_COVERAGE_FILE   # read under CYRIUS_COVERAGE=1 alone
for m in CYRIUS_DCE=1 CYRIUS_RELEASE=1 CYRIUS_BOUNDS=1 CYRIUS_POISON=1 CYRIUS_COVERAGE=1 CYRIUS_PIE=1; do table "M $m" main "$m"; done

# clears <file with one fn s>: how many `xor eax, eax` its program has
clears() {
    { echo 'var g = 0;'; echo 'fn t(x) { return x; }'; cat "$1"; echo 'fn c(x) { return s(x) + 1; }'; echo 'var r = c(5); syscall(60, r);'; } > "$T/z.cyr"
    "$CC" < "$T/z.cyr" > "$T/z" 2> "$T/z.err" && [ -s "$T/z" ] || { echo "x"; return 0; }
    od -An -v -tx1 "$T/z" | tr '\n' ' ' | tr -s ' ' | { grep -o ' 31 c0' || :; } | wc -l | tr -d ' '
}
echo 'fn s(x) { return x; }' > "$T/s.cyr"
base=$(clears "$T/s.cyr")
case $base in ''|x|0) bad "Z the plain fn: does not compile, or its bytes were not read ('$base')"; base=x ;; esac
shape() {   # <row> <how many more> <the fn>
    printf '%s\n' "$3" > "$T/s.cyr"
    n=$(clears "$T/s.cyr")
    if [ "$n" = x ] || [ "$base" = x ]; then bad "Z $1: does not compile"; sed -n 1,2p "$T/z.err"
    elif [ $((n - base)) -eq "$2" ]; then ok "Z $1"
    else bad "Z $1: the result cleared $((n - base)) times, not $2"; fi
    return 0
}
shape "a last return" 0 'fn s(x) { if (x) { return 7; } g = x; return 8; }'
shape "a last return, then an #assert" 0 'fn s(x) { return x; #assert 1 == 1; }'
shape "every arm returns" 0 'fn s(x) { if (x > 1) { return 7; } elif (x) { return 8; } else { return 9; } }'
shape "a loop left by its return" 0 'fn s(x) { while (1) { x = x + 1; if (x > 9) { return x; } } }'
shape "ret2" 0 'fn s(x) { ret2(x, 7); }'
shape "a tail call" 0 'fn s(x) { return t(x); }'
shape "an asm block" 0 'fn s(x) { g = x; asm { 0x90; } }'
shape "a #naked fn" 0 '#naked fn s(x): bool { asm { 0x48; 0x89; 0xF8; 0xC3; } }'
shape "an #inline copy" 0 '#inline
fn s(x) { g = x; return x; }'
shape "an asm block in a bool fn" 1 'fn s(x): bool { g = x; asm { 0x90; } }'
shape "an asm block in a two-value fn" 1 'fn s(x): (i64, i64) { g = x; asm { 0x90; } }'
shape "an if" 1 'fn s(x) { if (x) { return 7; } }'
shape "a statement" 1 'fn s(x) { g = x; }'
shape "a call" 1 'fn s(x) { t(x); }'
shape "a while" 1 'fn s(x) { while (x > 9) { x = x - 1; } }'
shape "a break" 1 'fn s(x) { while (1) { if (x > 9) { return x; } break; } }'
shape "a switch" 1 'fn s(x) { switch (x) { case 1: return 7; } }'
shape "an else with no return" 1 'fn s(x) { if (x > 1) { return 7; } else { g = x; } }'
shape "an #inline fn and its copy" 2 '#inline
fn s(x) { if (x) { return 7; } }'

# C: the rule loud, in a copy of src/
mkdir -p "$T/c/build" && cp -r src lib "$T/c/" || { echo "FAIL: fn_end_hands_back_zero: no copy of src/"; exit 1; }
R="$T/c/src/frontend/parse/fn/ret.cyr"
awk '/^fn _fo_zero\(/ { z = 1 } /^}/ { z = 0 } z && /EMOVI\(S, 0\);/ { sub(/EMOVI\(S, 0\);/, "EMOVI(S, 0x5A);"); n++ } { print } END { exit n == 2 ? 0 : 1 }' \
    src/frontend/parse/fn/ret.cyr > "$R" || bad "C the loud copy: the two clearings of _fo_zero were not found"
( cd "$T/c" && "$CC" < src/main.cyr > one 2> one.err && chmod +x one && ./one < src/main.cyr > two 2> two.err && chmod +x two \
    && ./two < src/main.cyr > three 2> /dev/null ) || :
if cmp -s "$T/c/two" "$T/c/three" && [ -s "$T/c/two" ]; then ok "C the compiler rests on no fn's end"
else bad "C the compiler rests on a fn's end: built with the rule loud it does not reproduce itself"; sed -n 1,3p "$T/c/one.err"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: fn_end_hands_back_zero: $GATE_FAILS row(s) red"; exit 1; fi
if [ -n "$unrun" ]; then echo "SKIP: fn_end_hands_back_zero: $GATE_ROWS rows green, but this box cannot run:$unrun"; exit 77; fi
echo "PASS: fn_end_hands_back_zero: $GATE_ROWS rows: a fn off its end hands back 0 on every target$DRV_NOTYET_SAID"
exit 0
