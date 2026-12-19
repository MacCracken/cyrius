#!/bin/sh
# Gate: the raised source-size ceiling holds end to end, and the paired caps stay equal
# (v6.5.40).
#
# THE DEFECT. `preprocess_out` was a fixed 8 MB arena slot and exceeding it was a HARD build
# failure with no flag, no env var and no manifest key. A project that hit it had exactly one
# move: make its source smaller — which in practice meant hand-vendoring a subset of its
# dependencies rather than declaring them. thoth was at ~96 % of the cap before adding
# anything, and a dozen sibling repos measure 8-12 MB.
#
# ⭐ RAISING IT EXPOSED FOUR MORE CAPS, EACH OF WHICH BECAME THE NEXT WALL. This is the whole
# reason the release is dedicated to the cascade rather than to the filed bug alone:
#   8 MB preprocess_out  ->  1,048,576 tokens (hit at ~12 MB of realistic source)
#                        ->  512 KB identifier pool (thoth alone needs ~798 KB)
#                        ->  32,768 functions (hit at ~12 MB)
#                        ->  65,536 identifier-dedup entries (hit at ~23 MB)
# Fixing only the filed one would have moved the usable ceiling from 8 MB to about 10-11 MB —
# a ~30 % gain reported as a 3x one. Axis 1 is an END-TO-END compile precisely so it measures
# the ceiling a consumer actually experiences, not any single constant.
#
# ⚠ AXIS 2 IS A CORRECTNESS INVARIANT, NOT TIDINESS. `PP_REF_PASS` copies its expanded output
# from `preprocess_out` back into `_SRCB`. If the preprocess cap ever exceeds `_SRC_CAP`, that
# copy runs off the end of the input buffer — and since input_buf now sits at the arena top,
# off the end of the arena. The two caps must stay equal.
#
# 6.7.22 (test-suite pass D) — axis 2 read the LARGEST of the pass's output caps, so one of the three lowered alone
# was not seen: every one must equal _SRC_CAP. Axis 1's source was 9 MB, under the other four walls named above: with the
# identifier pool back at 512 KB the gate passed. It is 70,000 fns in 17 MB now, past all five, and the compiler's own
# counts (CYRIUS_STATS) say so. awk writes it (it was python3, and a box without it ended the gate with no verdict).
# The mutants: each half of the pair moved alone, one site of the three, and each of the three lexer walls back.
# CHANGELOG [6.7.22]
# mutant: source_cap_lowered src/common/util.cyr - "var _SRC_CAP = 25165824;" => "var _SRC_CAP = 16777216;" -> "axis 2: _SRC_CAP (16777216)"
# mutant: ref_cap_raised src/frontend/lex/pp/pass.cyr PP_REF_PASS "if (op > 25165824) {" => "if (op > 33554432) {" -> "axis 2: _SRC_CAP (25165824) != preprocess_out cap (33554432)"
# mutant: ref_cap_lowered src/frontend/lex/pp/pass.cyr PP_REF_PASS "if (op > 25165824) {" => "if (op > 8388608) {" -> "axis 2: _SRC_CAP (25165824) != preprocess_out cap (8388608)"
# mutant: pool_wall_back src/frontend/lex/lex.cyr LEXID "if (npos >= 8388336) {" => "if (npos >= 524016) {" -> "identifier buffer full"
# mutant: token_wall_back src/frontend/lex/lex.cyr ADDTOK "if (tc >= 4194304) {" => "if (tc >= 1048576) {" -> "token limit exceeded"
# mutant: dedup_wall_back src/frontend/lex/lex.cyr - "if (ec >= 262144) {" => "if (ec >= 65536) {" -> "identifier dedup table full"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: preprocess_arena_caps: no compiler at $CC"; exit 1; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: preprocess_arena_caps: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: preprocess_arena_caps: $1"; exit 1; }

# ── axis 2 first (cheap, and it constrains axis 1's meaning) ───────────────────────
SRC_CAP=$(grep -E '^var _SRC_CAP = [0-9]+;' "$ROOT/src/common/util.cyr" | grep -oE '[0-9]+' | head -1)
# ⚠ `if (op > 0)` is an unrelated emptiness test in the same file: the caps are the numbers of 7 digits
# or more.
# 6.7.18: lex/pp.cyr is split by seam into lex/pp/ — read as the one file it was (the sites are in include.cyr and
# pass.cyr; an empty folder reads no cap and fails below). CHANGELOG [6.7.18]
PP_CAPS=$(cat "$ROOT"/src/frontend/lex/pp/*.cyr | sed 's/#.*$//' | grep -oE 'if \(op > [0-9]{7,}\) \{' | grep -oE '[0-9]+' || true)
NCAP=$(printf '%s\n' "$PP_CAPS" | grep -c . || true)
[ -n "$SRC_CAP" ] || fail "axis 2: could not read _SRC_CAP from src/common/util.cyr"
[ "$NCAP" -ge 3 ] || fail "axis 2: read $NCAP preprocess_out caps from src/frontend/lex/pp/ (floor 3: PP_PASS, PP_IFDEF_PASS, PP_REF_PASS)"
PP_CAP=$SRC_CAP
for c in $PP_CAPS; do [ "$c" = "$SRC_CAP" ] || PP_CAP=$c; done
[ "$SRC_CAP" = "$PP_CAP" ] \
    || fail "axis 2: _SRC_CAP ($SRC_CAP) != preprocess_out cap ($PP_CAP) — PP_REF_PASS copies expanded output from preprocess_out back into _SRCB, so a larger preprocess cap overruns the input buffer and, since it now sits at the arena top, the arena"

# ── axis 3: the cap is actually ABOVE the old ceiling ──────────────────────────────
# Guards against someone "fixing" a future overflow by lowering the cap back down.
[ "$PP_CAP" -gt 8388608 ] || fail "axis 3: the preprocess cap is $PP_CAP, back at or below the old 8 MB ceiling this release exists to raise"

# ── axis 1: END-TO-END — a source past the old ceiling compiles AND runs correctly ──
# 70,000 fns of unique name and a small reused vocabulary inside, as in real source: 17 MB, past every old wall at
# once (2.8 M tokens, 978 KB of names, 70,000 fns and dedup entries). It must also RUN and return the right answer: a
# ceiling raise that compiles garbage is worse than the hard error it replaced.
awk 'BEGIN {
    print "include \"lib/syscalls.cyr\""
    for (i = 0; i < 70000; i++) {
        printf "# helper %d — a comment line of house-style length, as in real source: why the fn below is shaped so\n", i
        printf "fn _cap_fn_%d(alpha, beta): i64 {\n    var acc = alpha + beta;\n    var scaled = acc * 3;\n    var out = scaled - alpha;\n    return out;\n}\n\n", i
    }
    print "fn main(): i64 { return _cap_fn_0(1, 2) - 5; }\nvar ec = main();\nsyscall(60, ec);"
}' > "$WORK/big.cyr"
BYTES=$(wc -c < "$WORK/big.cyr")
[ "$BYTES" -gt 8388608 ] || fail "axis 1 anti-vacuous: the probe is only $BYTES bytes, not past the old 8 MB ceiling — it would pass without testing anything"

set +e
( cd "$ROOT" && CYRIUS_STATS=1 "$CC" < "$WORK/big.cyr" > "$WORK/big.bin" ) 2> "$WORK/big.err"; RC=$?
set -e
[ "$RC" -eq 0 ] || fail "axis 1: a ${BYTES}-byte source (past the old 8 MB ceiling) did not compile: $(grep -m1 '^error' "$WORK/big.err" || head -1 "$WORK/big.err")"
NFN=$(sed -n 's/^  fn_table: *\([0-9]*\) .*/\1/p' "$WORK/big.err"); NID=$(sed -n 's/^  identifiers: *\([0-9]*\) .*/\1/p' "$WORK/big.err")
[ "${NFN:-0}" -gt 65536 ] && [ "${NID:-0}" -gt 524288 ] \
    || fail "axis 1 anti-vacuous: the probe holds ${NFN:-?} fns and ${NID:-?} bytes of names — not past the old 32,768 / 65,536 and 524,288 walls"
chmod +x "$WORK/big.bin"
set +e
( cd "$ROOT" && "$WORK/big.bin" ); AR=$?
set -e
[ "$AR" -eq 3 ] || fail "axis 1: the ${BYTES}-byte source compiled but produced the WRONG ANSWER (exit $AR, expected 3) — a raised ceiling that miscompiles is worse than the hard error it replaced"

echo "PASS: preprocess_arena_caps (caps paired at $PP_CAP; a $BYTES-byte source of $NFN fns and $NID bytes of names compiles and runs correctly, past all five old walls)"
