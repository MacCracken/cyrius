#!/bin/sh
# tests/gates/codegen/frametrim.sh — v6.3.29 callee-saved frame-trim gate.
#
# A regalloc fn saves and restores ALL _cur_fn_regalloc callee-saved regs (rbx, r12-r15), but the linear-scan picker
# often uses fewer; the trim deletes the dead saves and restores (recorded as NOP runs, harvested by the compactor).
# DEFAULT ON; CYRIUS_FRAMETRIM=0 opts out. Through 6.7.19 it deleted the restores only: the save block lies before the
# range it searched, so every fn stored all five registers on each call
# (issues/archived/2026-12-07-frame-trim-keeps-dead-callee-saved-saves.md). CHANGELOG [6.7.20]
#
# Asserts: (1) the default (trimmed) cycc self-hosts a fixpoint byte-identically;
# (2) the trimmed cycc is STRICTLY SMALLER than the CYRIUS_FRAMETRIM=0 build AND holds fewer callee-saved SAVES (the
# saves are what the 6.7.19 trim missed, so a size check alone read GREEN on it);
# (3) a set of programs produce IDENTICAL runtime exit codes trimmed vs untrimmed (behavior-preserving — the
# ABI-critical property: no callee-saved reg is wrongly dropped);
# (4) the issue's probe: `one_local` (no hot local) saves and restores nothing, `loop_sum` saves and restores exactly
# rbx and r12, and it exits 0; and the trimmed cycc holds no save without a restore of the same register in its fn
# (the issue's census: 19,693 such saves in the 6.7.19 cycc, 0 now). GNU objdump reads rows (2) and (4): the gate
# FAILs by name without it.
#
# Every row measures the compiler built from src/ ($TMP/on), not build/cycc, so a source revert turns it RED even
# when build/cycc is stale. A sample file that is missing, or a compile that fails or emits nothing, FAILs by name:
# through 6.7.19 row (3) skipped a missing file and ran an empty output (an empty file runs as an empty shell script
# and exits 0), so two failed compiles read as identical. CHANGELOG [6.7.20]
#
# Rows (2026-12-12): the 6.7.20 tree -> GREEN under sh and bash -eo pipefail ("saves 27225 -> 7517, none dead"); the
# saves half of the fix reverted (src/ and build/cycc at the previous fixpoint) -> RED at (2) "keeps 27225 callee-saved
# saves, the untrimmed 27225", and with (2)'s save test disabled -> RED at (4) "one_local reads 'saves: rbx r12 r13 r14
# r15 restores: (none)'"; the 6.7.19 gate on that tree -> GREEN.
#
# Mutants (programs/dev/mutate.cyr): the pass off, the saves left in place (the 6.7.19 trim), and a save of a register
# the fn does use deleted.
# mutant: off src/common/util.cyr - "var _FRAMETRIM_OK = 1;" => "var _FRAMETRIM_OK = 0;" -> "pass not firing"
# mutant: saves_kept src/frontend/parse/fn/body_pass.cyr _ra_frame_trim "if (ns == 1) {" => "if (ns == 2) {" -> "callee-saved saves, the untrimmed"
# mutant: live_save src/frontend/parse/fn/body_pass.cyr _ra_frame_trim "save_cp + _ra_used_n * 4);" => "save_cp + (_ra_used_n - 1) * 4);" -> "trimmed cycc self-host"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
# 6.8.8: the plain build, whose fns the pass over the bytes trims. src/main.cyr asks for an optimized one (`#release`), which
# writes each fn with the frame that it needs.
CYRIUS_RELEASE=0; export CYRIUS_RELEASE
[ -x "$CC" ] || { echo "FAIL: frametrim: no compiler at $CC"; exit 1; }
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: frametrim: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

# (1) default (trimmed) cycc self-hosts byte-identical.
"$CC" < src/main.cyr > "$TMP/on" 2>/dev/null && [ -s "$TMP/on" ] || { echo "FAIL: build trimmed cycc"; exit 1; }
chmod +x "$TMP/on"
"$TMP/on" < src/main.cyr > "$TMP/on2" 2>/dev/null || { echo "FAIL: trimmed cycc self-host"; exit 1; }
cmp -s "$TMP/on" "$TMP/on2" || { echo "FAIL: trimmed cycc not a self-host fixpoint"; exit 1; }

# (2) trimmed < untrimmed (CYRIUS_FRAMETRIM=0), both by the compiler built from src/: in bytes and in saves.
CYRIUS_FRAMETRIM=0 "$TMP/on" < src/main.cyr > "$TMP/off" 2>/dev/null || { echo "FAIL: build untrimmed"; exit 1; }
S_ON=$(wc -c < "$TMP/on2"); S_OFF=$(wc -c < "$TMP/off")
if [ "$S_ON" -ge "$S_OFF" ]; then
    echo "FAIL: trimmed cycc ($S_ON) not smaller than untrimmed ($S_OFF) — pass not firing"; exit 1
fi
command -v objdump >/dev/null 2>&1 || { echo "FAIL: frametrim: objdump is not installed - the saves cannot be read"; exit 1; }
dis() { objdump -d -M intel --no-show-raw-insn "$1" 2>/dev/null; }
SAVE_RE='mov +QWORD PTR \[rbp-0x(8|10|18|20|28)\],(rbx|r1[2-5])$'
V_ON=$(dis "$TMP/on2" | grep -cE "$SAVE_RE" || true)
V_OFF=$(dis "$TMP/off" | grep -cE "$SAVE_RE" || true)
if [ "${V_OFF:-0}" -lt 1000 ]; then
    echo "FAIL: frametrim: the untrimmed cycc reads as ${V_OFF:-0} saves (~27,000): objdump could not read it"
    exit 1
fi
if [ "${V_ON:-0}" -ge "$V_OFF" ]; then
    echo "FAIL: frametrim: the trimmed cycc keeps $V_ON callee-saved saves, the untrimmed $V_OFF"
    exit 1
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

# (4) the issue's probe, then the census: no save without a restore of its register in the same fn (a fn starts at
# `push rbp`).
cat > "$TMP/ft.cyr" <<'PROBE'
fn one_local(x): i64 {
    var a = x + 1;
    return a * 3;
}
fn loop_sum(n): i64 {
    var s = 0;
    var i = 0;
    while (i < n) { s = s + i; i = i + 1; }
    return s;
}
fn main(): i64 { return one_local(4) - 15 + loop_sum(10) - 45; }
var exit_code = main(); syscall(60, exit_code);
PROBE
"$TMP/on" < "$TMP/ft.cyr" > "$TMP/ft" 2>/dev/null && [ -s "$TMP/ft" ] \
    || { echo "FAIL: frametrim: the probe does not compile"; exit 1; }
chmod +x "$TMP/ft"
ef=0; "$TMP/ft" || ef=$?
[ "$ef" = 0 ] || { echo "FAIL: frametrim: the probe exits $ef (expected 0)"; exit 1; }
dis "$TMP/ft" | awk '
    /push +rbp$/ { if (n) print line; n++; sv = ""; rs = ""; line = ""; next }
    /mov +QWORD PTR \[rbp-0x(8|10|18|20|28)\],(rbx|r1[2-5])$/ { split($0, a, ","); sv = sv " " a[2] }
    /mov +(rbx|r1[2-5]),QWORD PTR \[rbp-0x(8|10|18|20|28)\]$/ {
        match($0, /(rbx|r1[2-5]),/); rs = rs " " substr($0, RSTART, RLENGTH - 1) }
    { if (n) line = sprintf("saves:%s restores:%s", (sv == "" ? " (none)" : sv), (rs == "" ? " (none)" : rs)) }
    END { if (n) print line }' > "$TMP/ft.rep"
L1=$(sed -n 1p "$TMP/ft.rep"); L2=$(sed -n 2p "$TMP/ft.rep")
[ "$L1" = "saves: (none) restores: (none)" ] \
    || { echo "FAIL: frametrim: one_local reads '$L1' (expected no save and no restore)"; exit 1; }
[ "$L2" = "saves: rbx r12 restores: r12 rbx" ] \
    || { echo "FAIL: frametrim: loop_sum reads '$L2' (expected saves rbx r12, restores r12 rbx)"; exit 1; }
DEAD=$(dis "$TMP/on2" | awk '
    function f(r) { for (r in s) if (!(r in l)) d++; delete s; delete l }
    /push +rbp$/ { f() }
    /mov +QWORD PTR \[rbp-0x(8|10|18|20|28)\],(rbx|r1[2-5])$/ { split($0, a, ","); s[a[2]] }
    /mov +(rbx|r1[2-5]),QWORD PTR \[rbp-0x(8|10|18|20|28)\]$/ {
        match($0, /(rbx|r1[2-5]),/); l[substr($0, RSTART, RLENGTH - 1)] }
    END { f(); print d + 0 }')
[ "$DEAD" = 0 ] \
    || { echo "FAIL: frametrim: the trimmed cycc holds $DEAD saves with no restore of the register in their fn"; exit 1; }

echo "OK: frame-trim self-hosts, shrinks cycc ($S_OFF -> $S_ON B, saves $V_OFF -> $V_ON, none dead), behavior-preserving"
exit 0
