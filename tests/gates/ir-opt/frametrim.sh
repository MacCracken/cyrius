#!/bin/sh
# tests/gates/ir-opt/frametrim.sh — v6.3.29 callee-saved frame-trim gate.
#
# A #regalloc fn saves+restores ALL _cur_fn_regalloc callee-saved regs (rbx,r12-r15)
# but the linear-scan picker often uses fewer; the trim NOPs the dead save/restore
# pairs (harvested by the compactor). DEFAULT ON; CYRIUS_FRAMETRIM=0 opts out.
#
# Asserts: (1) the default (trimmed) cycc self-hosts a fixpoint byte-identically;
# (2) the trimmed cycc is STRICTLY SMALLER than the CYRIUS_FRAMETRIM=0 build (proves
# the pass fires); (3) a set of programs produce IDENTICAL runtime exit codes trimmed
# vs untrimmed (behavior-preserving — the ABI-critical property: no callee-saved reg
# is wrongly dropped).
#
# Every row measures the compiler built from src/ ($TMP/on), not build/cycc, so a source revert turns it RED even
# when build/cycc is stale. A sample file that is missing, or a compile that fails or emits nothing, FAILs by name:
# through 6.7.19 row (3) skipped a missing file and ran an empty output (an empty file runs as an empty shell script
# and exits 0), so two failed compiles read as identical. CHANGELOG [6.7.20]
set -u
cd "$(dirname "$0")/../../.." || exit 2
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: frametrim: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# (1) default (trimmed) cycc self-hosts byte-identical.
cat src/main.cyr | build/cycc > "$TMP/on"  2>/dev/null || { echo "FAIL: build trimmed cycc"; exit 1; }
chmod +x "$TMP/on"
cat src/main.cyr | "$TMP/on" > "$TMP/on2" 2>/dev/null || { echo "FAIL: trimmed cycc self-host"; exit 1; }
cmp -s "$TMP/on" "$TMP/on2" || { echo "FAIL: trimmed cycc not a self-host fixpoint"; exit 1; }

# (2) trimmed < untrimmed (CYRIUS_FRAMETRIM=0), both by the compiler built from src/.
CYRIUS_FRAMETRIM=0 "$TMP/on" < src/main.cyr > "$TMP/off" 2>/dev/null || { echo "FAIL: build untrimmed"; exit 1; }
S_ON=$(wc -c < "$TMP/on2"); S_OFF=$(wc -c < "$TMP/off")
if [ "$S_ON" -ge "$S_OFF" ]; then
    echo "FAIL: trimmed cycc ($S_ON) not smaller than untrimmed ($S_OFF) — pass not firing"; exit 1
fi

# (3) behavior-preserving: exit codes identical trimmed vs untrimmed across a sample.
for t in tests/tcyr/memory/alloc_collections.tcyr tests/tcyr/math/bigint.tcyr tests/tcyr/lang/closures.tcyr \
         tests/tcyr/lang/core.tcyr tests/tcyr/derive/derive_serialize_roundtrip.tcyr tests/tcyr/stdlib/chrono.tcyr; do
    [ -f "$t" ] || { echo "FAIL: frametrim: sample $t is missing"; exit 1; }
    "$TMP/on" < "$t" > "$TMP/pa" 2>/dev/null && [ -s "$TMP/pa" ] \
        || { echo "FAIL: frametrim: $t does not compile (trimmed)"; exit 1; }
    CYRIUS_FRAMETRIM=0 "$TMP/on" < "$t" > "$TMP/pb" 2>/dev/null && [ -s "$TMP/pb" ] \
        || { echo "FAIL: frametrim: $t does not compile (untrimmed)"; exit 1; }
    chmod +x "$TMP/pa" "$TMP/pb"
    ea=0; "$TMP/pa" >/dev/null 2>&1 || ea=$?
    eb=0; "$TMP/pb" >/dev/null 2>&1 || eb=$?
    if [ "$ea" != "$eb" ]; then
        echo "FAIL: $t exit differs trimmed=$ea untrimmed=$eb"; exit 1
    fi
done

echo "OK: frame-trim self-hosts, shrinks cycc ($S_OFF -> $S_ON B), behavior-preserving"
exit 0
