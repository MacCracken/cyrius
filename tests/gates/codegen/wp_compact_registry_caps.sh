#!/bin/sh
# tests/gates/codegen/wp_compact_registry_caps.sh — 6.6.20
#
# THE REGISTRIES OF THE WHOLE-PROGRAM COMPACTION GROW (src/common/util.cyr): CYRIUS_DCE=1 takes the dead code out of a
# program of any size, and what stays runs.
#
# WHY. wp_compact moves code, so it has to know every place in the code that names another: each rel32 / disp32 (WPJS), each
# switch's jump table (WPSW), and the runs it takes out (WPNR). They were tables of 49,152, 4,096 and 4,096 records. One
# source past the first declined the WHOLE pass, and the compiler's own build filled 88 % of it. Each grows since 6.6.20 and
# 6.7.14: it moves to alloc'd storage and doubles. So every loop over one has to go through its base: wp_compact, and the
# per-fn pass that takes NOPs out while the fn is parsed (parse/fn/def.cyr), which shifts the records of that fn. That one
# runs only for a fn that leaves NOPs, so every fn here has a loop over a local in a register; the last fns' records lie in
# the storage that the registry grew into.
#
#   sources   50,100 calls, past 49,152, and a dead fn: compacted, and the program still computes 180 (100 fns of 501 calls)
#   tables    4,098 switch tables, past 4,096: the same, and it exits 22, with every case of the last live one among it, for a
#             table that is written again at a stale place goes over the code behind it. The last fn of all is dead and has a
#             table: it goes too, which takes that table's own record (a table read as code has no known length)
# each with CYRIUS_DCE=1 alone and with CYRIUS_RELEASE=1. The third registry's growth is dce_eliminates.sh's axis 6.
#
# mutant: sources_capped src/common/util.cyr _wpjs_add_raw "        if (_wpjs_grow(S) == 0) { _wpjs_ovf = 1; return 0; }" => "        if (_wpjs_base == 0) { _wpjs_grow(S); } else { _wpjs_ovf = 1; return 0; }" -> "sources: CYRIUS_DCE=1"
# mutant: sources_at_the_old_place src/frontend/parse/fn/def.cyr - "                        S64(_wpjs_base + _wpi * 8, _wpc - _nop_shift_at(S, _nrn, _wpc));" => "                        S64(S + 0x60000 + _wpi * 8, _wpc - _nop_shift_at(S, _nrn, _wpc));" -> "sources: CYRIUS_DCE=1"
# mutant: tables_capped src/common/util.cyr _wpsw_add "        if (_wpsw_grow(S) == 0) { _wpsw_ovf = 1; return 0; }" => "        if (_wpsw_base == 0) { _wpsw_grow(S); } else { _wpsw_ovf = 1; return 0; }" -> "tables: CYRIUS_DCE=1"
# mutant: tables_at_the_old_place src/frontend/parse/fn/def.cyr - "                        S64(_wpsw_base + _wsi * 16, _wsc - _nop_shift_at(S, _nrn, _wsc));" => "                        S64(S + 0xF0000 + _wsi * 16, _wsc - _nop_shift_at(S, _nrn, _wsc));" -> "tables: CYRIUS_DCE=1"
# CHANGELOG [6.6.20], [6.7.14], [6.8.8]
set -u
G=wp_compact_registry_caps
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_RELEASE CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

DEAD='fn dead_a(x): i64 { var y = x * 3; y = y + 7; return y * y; }
fn dead_b(x): i64 { var y = x * 5; y = y - 9; return y + x; }'
{ echo "$DEAD"; awk 'BEGIN {
    print "fn inc(x): i64 { return x + 1; }"
    for (f = 0; f < 100; f++) {
        printf "fn g%d(r): i64 {\n", f
        print "    var a = r; var i = 0;"
        print "    while (i < 2) { a = a + i; i = i + 1; }"
        print "    a = a - 1;"
        for (k = 0; k < 501; k++) { print "    r = inc(r);" }
        print "    return r + a - a;"
        print "}"
    }
    print "var r = 0;"
    for (f = 0; f < 100; f++) { printf "r = g%d(r);\n", f }
    print "syscall(60, r & 255);" }'; } > "$T/sources.cyr"
# four dense cases or more are a jump table (parse/switch.cyr)
{ echo "$DEAD"; awk 'BEGIN {
    for (f = 0; f <= 4097; f++) {
        printf "fn s%d(x): i64 {\n", f
        print "    var a = x; var i = 0;"
        print "    while (i < 2) { a = a + i; i = i + 1; }"
        print "    switch (x) {"
        print "        case 0: { return a - 1 + 2; }"
        print "        case 1: { return a + 1; }"
        print "        case 2: { return a + 1; }"
        print "        case 3: { return a + 1; }"
        print "    }"
        print "    return 0;"
        print "}"
    }
    print "var on = 0;"; print "if (on == 1) {"
    for (f = 0; f < 4097; f++) { printf "    s%d(1);\n", f }
    print "}"
    print "var t = s0(0) + s1024(0) + s2048(0) + s3072(0) + s4096(0) + s4096(1) + s4096(2) + s4096(3);"
    print "syscall(60, t);" }'; } > "$T/tables.cyr"
[ "$(grep -c 'inc(r)' "$T/sources.cyr")" -gt 49152 ] && [ "$(grep -c '^    switch' "$T/tables.cyr")" -gt 4096 ] || bad "the programs are not past the old tables"

# <program> <exit> <the bytes that have to go at least, plain and with CYRIUS_RELEASE=1, whose fns have no frame>
while read -r p want plain release; do
    for e in CYRIUS_DCE=1 "CYRIUS_RELEASE=1 CYRIUS_DCE=1"; do
        least=$plain; [ "$e" = CYRIUS_DCE=1 ] || least=$release
        rc=0; env $e "$CC" < "$T/$p.cyr" > "$T/bin" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/bin" ]; then bad "$p: $e: does not compile (rc $rc): $(grep -m1 '^error' "$T/err")"; continue; fi
        n=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated.*/\1/p' "$T/err")
        if grep -q 'compaction declined' "$T/err" || [ -z "$n" ]; then bad "$p: $e: not compacted: $(grep '^note' "$T/err" | head -n 1)"; continue; fi
        if [ "$n" -lt "$least" ]; then bad "$p: $e: only $n bytes went (want $least or more): a dead fn stayed"; continue; fi
        chmod +x "$T/bin"; got=0; "$T/bin" || got=$?
        if [ "$got" = "$want" ]; then ok "$p: $e: $n bytes went, exit $got"; else bad "$p: $e: $n bytes went and the program exits $got, want $want: a place past the old table was not repaired"; fi
    done
done <<EOF
sources 180 100 25
tables 22 300 100
EOF

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: the registries grow past 49,152 sources and 4,096 switch tables, and every record is repaired"
