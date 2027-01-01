#!/bin/sh
# tests/gates/codegen/reloadelim.sh — v6.3.30 redundant-reload elimination gate (O2 category 5).
#
# A 64-bit reload of a local emitted immediately after storing that same local
# (rax still holds it) is skipped at emit time. Fail-safe via CP-adjacency; the
# EPATCH forward-join landings + the 4 loop-top back-edge captures clear the
# store-tracker so a reload reachable via a jump is never skipped. DEFAULT ON;
# CYRIUS_RELOADELIM=0 opts out.
#
# Asserts: (1) the default (reload-elim) cycc self-hosts a fixpoint byte-identically;
# (2) it is not larger than the CYRIUS_RELOADELIM=0 build, and a probe the compactor never runs on is STRICTLY
# SMALLER with the pass (proves it fires; since 6.7.20 cycc itself cannot show it — see the row);
# (3) the reload_elim.tcyr control-flow hazard suite passes (loops / forward-joins /
# continue must NOT skip a reachable reload); (4) a sample of tcyr produce IDENTICAL
# runtime exit codes reload-elim on vs off (behavior-preserving — no live value dropped).
#
# Every row measures the compiler built from src/ ($TMP/on), not build/cycc. A sample that is missing, or a compile
# that fails or emits nothing, FAILs by name: through 6.7.19 rows (3) and (4) skipped a missing file and ran an empty
# output (an empty file runs as an empty shell script and exits 0), so failed compiles read as a passing hazard suite
# and as identical exits — the defect frametrim.sh carried too. Mutations (2026-12-12): a missing sample and an
# unparsable sample -> the previous gate GREEN, this one RED by name. CHANGELOG [6.7.20]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: reloadelim: no compiler at $CC"; exit 1; }
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: reloadelim: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT
# 6.8.8: the plain build, which the pass is for. src/main.cyr asks for an optimized one (`#release`).
CYRIUS_RELEASE=0; export CYRIUS_RELEASE

# (1) default (reload-elim) cycc self-hosts byte-identical.
"$CC" < src/main.cyr > "$TMP/on" 2>/dev/null && [ -s "$TMP/on" ] || { echo "FAIL: build reload-elim cycc"; exit 1; }
chmod +x "$TMP/on"
"$TMP/on" < src/main.cyr > "$TMP/on2" 2>/dev/null || { echo "FAIL: reload-elim cycc self-host"; exit 1; }
cmp -s "$TMP/on" "$TMP/on2" || { echo "FAIL: reload-elim cycc not a self-host fixpoint"; exit 1; }

# (2) the pass fires. ⚠ 6.7.20 — NOT MEASURABLE ON cycc ANY MORE: a reload this pass skips is one LASE (`_fn_lase`)
# NOP-fills when the pass is off, and since 6.7.20 the compactor deletes LASE's fills in every fn it works on, so the
# two cycc builds are byte-identical (6.7.19: 2,996,608 B opted out, 2,967,936 B on). cycc must not GROW with the pass
# on; what only this pass removes is a reload in a fn the compactor never runs on — one holding a closure literal — so
# the probe below must lose instructions with it on (measured 66 against 81). GNU objdump counts them. Mutation: the
# pass off in src/ (`_RELOADELIM_OK = 0`) -> RED "probe has 81 instructions, opted-out 81". CHANGELOG [6.7.20]
CYRIUS_RELOADELIM=0 "$TMP/on" < src/main.cyr > "$TMP/off" 2>/dev/null || { echo "FAIL: build opted-out"; exit 1; }
S_ON=$(wc -c < "$TMP/on2"); S_OFF=$(wc -c < "$TMP/off")
if [ "$S_ON" -gt "$S_OFF" ]; then
    echo "FAIL: reload-elim cycc ($S_ON) is larger than opted-out ($S_OFF)"; exit 1
fi
command -v objdump >/dev/null 2>&1 || { echo "FAIL: reloadelim: objdump is not installed - the probe's instructions cannot be counted"; exit 1; }
printf 'fn h(x): i64 {\n    var cl = |y| y + 1;\n    var r = x + 2;\n    var s = r * 3;\n    return s;\n}\nsyscall(60, h(2) - 12);\n' > "$TMP/rp.cyr"
for m in 1 0; do
    CYRIUS_RELOADELIM=$m "$TMP/on" < "$TMP/rp.cyr" > "$TMP/rp$m" 2>/dev/null && [ -s "$TMP/rp$m" ] \
        || { echo "FAIL: reloadelim: the probe does not compile (RELOADELIM=$m)"; exit 1; }
    chmod +x "$TMP/rp$m"
    e=0; "$TMP/rp$m" || e=$?
    [ "$e" = 0 ] || { echo "FAIL: reloadelim: the probe exits $e (RELOADELIM=$m)"; exit 1; }
done
I_ON=$(objdump -d --no-show-raw-insn "$TMP/rp1" 2>/dev/null | grep -cE '^ +[0-9a-f]+:' || true)
I_OFF=$(objdump -d --no-show-raw-insn "$TMP/rp0" 2>/dev/null | grep -cE '^ +[0-9a-f]+:' || true)
[ "${I_OFF:-0}" -ge 20 ] || { echo "FAIL: reloadelim: objdump read ${I_OFF:-0} instructions from the probe"; exit 1; }
if [ "${I_ON:-0}" -ge "$I_OFF" ]; then
    echo "FAIL: reload-elim probe has $I_ON instructions, opted-out $I_OFF — pass not firing"; exit 1
fi

# (3) control-flow hazard suite passes AND is behavior-identical to opted-out.
RE=tests/tcyr/compiler/reload_elim.tcyr
[ -f "$RE" ] || { echo "FAIL: reloadelim: the hazard suite $RE is missing"; exit 1; }
"$TMP/on" < "$RE" > "$TMP/re_on" 2>/dev/null && [ -s "$TMP/re_on" ] \
    || { echo "FAIL: reloadelim: the hazard suite does not compile (reload-elim on)"; exit 1; }
chmod +x "$TMP/re_on"
"$TMP/re_on" >/dev/null 2>&1 || { echo "FAIL: reload_elim.tcyr hazard suite (reload-elim on)"; exit 1; }
CYRIUS_RELOADELIM=0 "$TMP/on" < "$RE" > "$TMP/re_off" 2>/dev/null && [ -s "$TMP/re_off" ] \
    || { echo "FAIL: reloadelim: the hazard suite does not compile (opted-out)"; exit 1; }
chmod +x "$TMP/re_off"
"$TMP/re_off" >/dev/null 2>&1 || { echo "FAIL: reload_elim.tcyr hazard suite (opted-out)"; exit 1; }

# (4) behavior-preserving: exit codes identical on vs off across a control-flow-heavy sample.
for t in tests/tcyr/compiler/reload_elim.tcyr tests/tcyr/lang/core.tcyr tests/tcyr/lang/closures.tcyr \
         tests/tcyr/math/bigint.tcyr tests/tcyr/memory/alloc_collections.tcyr tests/tcyr/stdlib/chrono.tcyr; do
    [ -f "$t" ] || { echo "FAIL: reloadelim: sample $t is missing"; exit 1; }
    "$TMP/on" < "$t" > "$TMP/pa" 2>/dev/null && [ -s "$TMP/pa" ] \
        || { echo "FAIL: reloadelim: $t does not compile (reload-elim on)"; exit 1; }
    CYRIUS_RELOADELIM=0 "$TMP/on" < "$t" > "$TMP/pb" 2>/dev/null && [ -s "$TMP/pb" ] \
        || { echo "FAIL: reloadelim: $t does not compile (opted-out)"; exit 1; }
    chmod +x "$TMP/pa" "$TMP/pb"
    ea=0; "$TMP/pa" >/dev/null 2>&1 || ea=$?
    eb=0; "$TMP/pb" >/dev/null 2>&1 || eb=$?
    if [ "$ea" != "$eb" ]; then
        echo "FAIL: $t exit differs reload-elim=$ea opted-out=$eb"; exit 1
    fi
done

echo "OK: reload-elim self-hosts, cycc $S_OFF -> $S_ON B, probe $I_OFF -> $I_ON instructions, behavior-preserving"
exit 0
