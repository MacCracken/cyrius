#!/bin/sh
# async_float_values.sh — 6.8.7: an `async fn` that is declared `: f64` or `: f32` gives its value, on every target
# and by every road that leads to a call of it.
#
# WHY. A call of such a fn gives a Future: an address, which the fn the compiler writes for it (the constructor)
# handed back in rax. Its table entry says `: f64`, so on x86_64 every caller read the result where a float comes back,
# in xmm0: `var d: f64 = await half(9);` was 0.0 on Linux, Windows and Intel macOS, a kept Future crashed, and aarch64
# and riscv64, which have one register for both, were right. The constructor leaves the address in both registers now,
# as every fn that is declared to give a float does (`_ret_box_f64`), so no caller has to know what it calls: a direct
# call, `fncallN(&f, ..)`, and a fn `: f64` that ends in a jump to it read the same place.
#
# ROWS
#   T <label>   tests/fixtures/async/async_float_values.cyr by every compiler this box can run the output of (a missing
#               emulator is named): 96 rows, 64 on cx, which has no coroutine frame.
#   M <mode>    the same on x86_64 with dead code out, CYRIUS_RELEASE=1, bounds, poison and PIE.
# The two Macs, the Windows box and the two boards ran it by hand (2026-12-29). In the corpus, which does not set
# CYRIUS_ASYNC, crossos/async_shared_verbs.tcyr takes a float out of a Future that is built by hand.
#
# mutant: address_in_rax_alone src/frontend/parse/fn/def.cyr _async_emit_constructor "    _ret_box_f64(S, GFRS(S, fi_f));\n" => "" -> "T x86"
# mutant: f32_in_rax_alone src/frontend/parse/state.cyr _ret_box_f64 "if (rs == 0 - 9 || rs == 0 - 10) {" => "if (rs == 0 - 9) {" -> "T x86"
# mutant: completion_keeps_no_value src/frontend/parse/state.cyr _coro_mark_done "EADDRA_IMM(S, _coro_res_off());" => "EADDRA_IMM(S, _coro_res_off() - 8);" -> "T x86"
# CHANGELOG [6.8.7]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: async_float_values: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: async_float_values: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: async_float_values: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: async_float_values: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT
unset CYRIUS_DCE CYRIUS_RELEASE CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_PIE 2>/dev/null || :
export CYRIUS_ASYNC=1
TAB=tests/fixtures/async/async_float_values.cyr
unrun=""

# table <row> <driver> <VAR=value or ->: the table compiled and run; its own FAIL lines follow a red row
table() {
    rm -f "$T/t" "$T/t.exe"
    p="$T/t"
    if [ "$(drv "$2" runs)" = wine ]; then p="$T/t.exe"; fi
    want=96
    if [ "$(drv "$2" backend)" = cx ]; then want=64; fi
    rc=0
    if [ "$3" = - ]; then "$T/$2" < "$TAB" > "$p" 2> "$T/t.err" || rc=$?
    else env "$3" "$T/$2" < "$TAB" > "$p" 2> "$T/t.err" || rc=$?; fi
    if [ $rc -ne 0 ] || [ ! -s "$p" ]; then
        bad "$1: does not compile"; { grep -m3 '^error' "$T/t.err" || :; }
        return 0
    fi
    chmod +x "$p"
    drv_run "$2" "$T" "$p" > "$T/t.out" 2> /dev/null || rc=$?
    if [ $rc -eq 0 ] && tr -d '\r' < "$T/t.out" | grep -q "^$want passed, 0 failed"; then ok "$1"
    else
        bad "$1: exit $rc, $(tr -d '\r' < "$T/t.out" | grep -E '^[0-9]+ passed' || echo 'no summary')"
        { grep -a 'FAIL' "$T/t.out" || :; } | sed -n 1,6p
    fi
    return 0
}
for d in $(drivers runs!=none here=direct); do
    l=$(drv "$d" label)
    lrc=0; drv_leg "$d" "$T" || lrc=$?
    if [ $lrc -eq 77 ]; then
        unrun="$unrun $l ($DRV_WHY)"; echo "  not run: T $l: $DRV_WHY"
        continue
    fi
    if [ $lrc -ne 0 ]; then bad "T $l: $DRV_WHY"; continue; fi
    table "T $l" "$d" -
done
for m in CYRIUS_DCE=1 CYRIUS_RELEASE=1 CYRIUS_BOUNDS=1 CYRIUS_POISON=1 CYRIUS_PIE=1; do table "M $m" main "$m"; done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: async_float_values: $GATE_FAILS row(s) red"; exit 1; fi
if [ -n "$unrun" ]; then echo "SKIP: async_float_values: $GATE_ROWS rows green, this box cannot run:$unrun"; exit 77; fi
echo "PASS: async_float_values: $GATE_ROWS rows: an async fn's f64 and f32 arrive, on every target$DRV_NOTYET_SAID"
exit 0
