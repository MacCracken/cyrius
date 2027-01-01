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
# AXIS 2: THE LIMIT STANDS ONCE, as util.cyr's `_SRC_CAP`, which is asked when all is unfolded (`_ppo_home`). Through 6.8.8 it
# stood eleven times by hand in the preprocessor, and no one asked in PP_MACRO_PASS. source_limits.sh has the limit's own rows.
#
# 6.7.22 (test-suite pass D): axis 1's source was 9 MB, under the other four walls named above: with the identifier pool back
# at 512 KB the gate passed. It is 70,000 fns in 17 MB now, past all five, and the compiler's own counts (CYRIUS_STATS) say
# so. awk writes it (it was python3, and a box without it ended the gate with no verdict).
# The mutants: the limit back at 8 MB, a limit by hand in a pass, and each of the four walls behind the filed one back.
# CHANGELOG [6.8.9], [6.7.22]
# mutant: source_cap_lowered src/common/util.cyr - "var _SRC_CAP = 67108864;" => "var _SRC_CAP = 8388608;" -> "axis 3"
# mutant: a_limit_by_hand src/frontend/lex/pp/pass.cyr PP_PASS "    _srcb_drop(S);     # 6.8.9\n" => "    _srcb_drop(S);\n    if (op > 25165824) { _die(1); }\n" -> "axis 2"
# mutant: pool_wall_back src/frontend/lex/lex.cyr LEXID "if (npos >= 8388336) {" => "if (npos >= 524016) {" -> "identifier buffer full"
# mutant: token_wall_back src/common/util.cyr - "var _TOK_MAX = 33554432;" => "var _TOK_MAX = 1048576;" -> "token limit exceeded"
# mutant: dedup_wall_back src/frontend/lex/lex.cyr - "if (ec >= _NAME_MAX) {" => "if (ec >= 65536) {" -> "identifier dedup table full"
# mutant: function_wall_back src/frontend/parse/fn/table.cyr _fnt_grow "if (nc > 131072) {" => "if (nc > 32768) {" -> "axis 1"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: preprocess_arena_caps: no compiler at $CC"; exit 1; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: preprocess_arena_caps: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: preprocess_arena_caps: $1"; exit 1; }

# ── axis 2 and 3 first (cheap) ─────────────────────────────────────────────────────
SRC_CAP=$(sed -n 's/^var _SRC_CAP = \([0-9]*\);.*/\1/p' "$ROOT/src/common/util.cyr")
[ -n "$SRC_CAP" ] || fail "axis 2: could not read _SRC_CAP from src/common/util.cyr"
NPP=$(cat "$ROOT"/src/frontend/lex/pp/*.cyr | wc -l)
[ "$NPP" -gt 4000 ] || fail "axis 2: read only $NPP lines of src/frontend/lex/pp/"
BYHAND=$(grep -nE '^[^#"]*([a-z]+( \+ [0-9]+)? >=? [0-9]{7,}|[^0-9x][0-9]{7,} - |syscall\([^)]*[0-9]{7,})' "$ROOT"/src/frontend/lex/pp/*.cyr "$ROOT/src/frontend/parse/cov.cyr" || true)
[ -z "$BYHAND" ] || fail "axis 2: a limit by hand in the preprocessor, beside _SRC_CAP: $(echo "$BYHAND" | head -2 | sed "s|$ROOT/||" | tr '\n' ' ')"
[ "$SRC_CAP" -ge 67108864 ] || fail "axis 3: the source's limit is $SRC_CAP, back below 64 MiB"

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

echo "PASS: preprocess_arena_caps (one limit, $SRC_CAP; a $BYTES-byte source of $NFN fns and $NID bytes of names compiles and runs correctly, past all five old walls)"
