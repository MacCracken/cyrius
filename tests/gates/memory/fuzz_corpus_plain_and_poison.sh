#!/bin/sh
# Gate: EVERY fuzz/*.fcyr harness passes plain AND under `cyrius fuzz --poison`, in bounded time,
# before a tag (6.7.18; issues/archived/2026-10-22-network-parsers-unfuzzed-and-bounds-mode-blind-to-raw-loads.md,
# acceptance 4).
#
# ⛔ WHY. The harnesses ran in CI only (`./build/cyrius fuzz`) and, plain, in one check-driver gate
# (`_fuzz_harness_gate`, retired into this one): nothing ran them under the allocator poison mode,
# so a harness whose parser wrote one byte past a heap block (exit 86 under --poison) or read freed
# memory was first seen after a push — and the network parsers' harnesses (6.7.18) exist to be run
# under it. A gate that walks a corpus must also know the corpus is THERE: an emptied or moved
# fuzz/ reads as "0 failed".
#
# AXES
#   1  floor: fuzz/ holds at least FLOOR harnesses (recursive find — never a flat glob)
#   2  plain: `cyrius fuzz fuzz` exits 0 and reports "N passed, 0 failed" with N = axis 1's count,
#      so every harness ran (a harness the walk skipped is a count mismatch, not a pass)
#   3  --poison: the same — alloc(), arenas and fl blocks redzoned, an overwrite exit 86
#   4  bounded: each harness runs under `--timeout=` (FUZZ_HARNESS_SECS, default 120) and each run
#      under an outer deadline (FUZZ_RUN_SECS, default 900): a hung harness is a named FAIL,
#      never a stuck check.sh
#   5  anti-vacuous: a one-harness corpus whose harness faults (SIGSEGV) FAILs both runs, named
#   6  the --poison run earns its place: a harness that writes one byte past a heap block passes
#      plain (the retired gate's only run) and FAILs under --poison
#
# The A/B differential (`--poison=ab`, the over-read detector) is pinned per mechanism by
# poison_ab_differential.sh; every harness here passes it too (6.7.18), at twice the cost.
# 6.7.21 (test-suite pass B): the compiler under test failing to build what this gate stages (the CLI,
# cycc_aarch64) is a FAIL — it exited 77, so a broken compiler read as "could not run". CHANGELOG [6.7.21]
# 6.7.22: freelist, hashmap, str_coerce and vec draw their cases from fuzz/fz_driver.cyr's seeds (each was
# one fixed run, so its --poison run repeated it). Re-runnable, one lib mutant per harness they must
# catch (`cyrius run programs/dev/mutate.cyr tests/gates/memory/fuzz_corpus_plain_and_poison.sh`):
# mutant: hashmap lib/hashmap.cyr map_delete "store64(ep + 16, 2);" => "store64(ep + 16, 0);" -> "hashmap fuzz: FAIL case"
# mutant: vec lib/vec.cyr vec_remove "ri < len - 1" => "ri < len - 2" -> "vec fuzz: FAIL case"
# mutant: str_coerce lib/str.cyr str_cat_a "    if (newlen == 0) { return str_clone_a(alloc, x); }\n" => "" -> "str coerce fuzz: FAIL case"
# mutant: freelist lib/freelist.cyr _fl_class "if (size <= 256) { return 4; }" => "if (size <= 257) { return 4; }" -> "freelist fuzz: FAIL case"
# 6.8.3: the parsers of outside text (regex, UTF-8, JSON strings, floats)
# mutant: regex_reads_on lib/regex.cyr _re_run "if (pos < len) {" => "if (pos <= len) {" -> "regex fuzz: FAIL case"
# mutant: regex_group lib/regex.cyr _re_parse "_re_emit_save(st, 2 * g.cap + 1);" => "_re_emit_save(st, 2 * g.cap);" -> "regex fuzz: FAIL case"
# mutant: regex_lit_t lib/regex.cyr _re_lit "    if (e == 116) { return 9; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_lit_r lib/regex.cyr _re_lit "    if (e == 114) { return 13; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_lit_a lib/regex.cyr _re_lit "    if (e == 97)  { return 7; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_lit_f lib/regex.cyr _re_lit "    if (e == 102) { return 12; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_lit_v lib/regex.cyr _re_lit "    if (e == 118) { return 11; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_digit lib/regex.cyr _re_in_shorthand "if (c >= 48 && c <= 57) {" => "if (c >= 49 && c <= 57) {" -> "regex fuzz: FAIL case"
# mutant: regex_word lib/regex.cyr _re_in_shorthand "        if (c >= 65 && c <= 90) { return 1; }\n" => "" -> "regex fuzz: FAIL case"
# mutant: regex_space lib/regex.cyr _re_in_shorthand "if (c >= 9 && c <= 13) {" => "if (c == 10) {" -> "regex fuzz: FAIL case"
# mutant: regex_join lib/regex.cyr _re_class_end "(last & 0xFFFFFFFF) + 1)" => "(last & 0xFFFFFFFF) + 2)" -> "regex fuzz: FAIL case"
# mutant: regex_range lib/regex.cyr _re_in_ranges "elif (c > (r & 0xFFFFFFFF)) {" => "elif (c > (r & 0xFFFFFFFF) + 1) {" -> "regex fuzz: FAIL case"
# mutant: regex_count lib/regex.cyr _re_quantify_braces " || hi > 1000)" => ")" -> "regex fuzz: FAIL case"
# mutant: regex_splits lib/regex.cyr _re_quantify_braces "opt > _RE_MAX_SPLITS || " => "" -> "regex fuzz: FAIL case"
# mutant: regex_wrap lib/regex.cyr _re_number "if (v < 100000) { v = v * 10 + d; }" => "v = v * 10 + d;" -> "regex fuzz: FAIL case"
# mutant: unicode_step lib/unicode/_decode.cyr _uc_utf8_step "        if (left < 3) { return 0 - 2; }\n" => "" -> "unicode text fuzz: FAIL case"
# mutant: json_pair lib/str.cyr _str_json_unesc_into "i + 6 <= n && " => "" -> "json unescape fuzz: FAIL case"
# mutant: f64_point lib/math.cyr _f64_parse_n "if (i < n && load8(s + i) == 46) {" => "if (load8(s + i) == 46) {" -> "f64 parse fuzz: FAIL case"
# mutant: f64_dropped lib/math.cyr _f64_parse_n "                if (d != 0) { trunc = 1; }\n" => "" -> "f64 parse fuzz: FAIL case"
# mutant: f64_dropped_frac lib/math.cyr _f64_parse_n "                elif (d2 != 0) { trunc = 1; }\n" => "" -> "f64 parse fuzz: FAIL case"
# mutant: f64_above lib/math.cyr _f64_parse_n "if (_f64p_approx(W + 1, dexp, neg) == lo) { r = lo; }" => "r = lo;" -> "f64 parse fuzz: FAIL case"
# 6.8.5: the eight digits it takes at a time: never under a NUL alone, never past the span, never past 19 digits; and
# nothing behind a sign that ends the text
# mutant: f64_words_to_a_nul lib/math.cyr _f64_parse_n "if (n < 2147483647) {" => "if (1 == 1) {" -> "f64 parse fuzz: FAIL case"
# mutant: f64_words_past_the_span lib/math.cyr _f64_parse_n "while (ndig <= 11 && i + 8 <= n) {" => "while (ndig <= 11) {" -> "f64 parse fuzz: FAIL case"
# mutant: f64_words_past_19 lib/math.cyr _f64_parse_n "while (ndig <= 11 && i + 8 <= n) {" => "while (ndig <= 12 && i + 8 <= n) {" -> "f64 parse fuzz: FAIL case"
# mutant: f64_past_a_sign lib/math.cyr _f64_parse_n "            if (i < n) { c = load8(s + i); }\n        }\n    }\n    # NaN" => "            c = load8(s + i);\n        }\n    }\n    # NaN" -> "f64 parse fuzz: FAIL case"
# 6.8.9: a strict #derive reader: never past the text's end, no number that JSON does not have, and no word left unwritten
# mutant: strict_past_the_end src/frontend/lex/pp/strict.cyr PP_DST_H_TEXT "if (c < 32) { return 0 - 1; }" => "if (c < 32 && c > 0) { return 0 - 1; }" -> "derive strict fuzz: FAIL case"
# mutant: strict_leading_zero src/frontend/lex/pp/strict.cyr PP_DST_H_INT "if (k > 1) { if (z == 48) { return 0 - 1; } }" => "" -> "derive strict fuzz: FAIL case"
# mutant: strict_narrow_slot src/frontend/lex/pp/strict.cyr PP_DST_H_INT "if (w == 64 || u > 1) { store64(a, v); }" => "if (w == 64) { store64(a, v); }" -> "derive strict fuzz: FAIL case"
set -u
# 6.7.22: the plain leg is plain; the poison leg asks for --poison under `CYRIUS_POISON=1 sh scripts/check.sh` too
unset CYRIUS_POISON
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
NAME=fuzz_corpus_plain_and_poison
FLOOR=34   # 6.7.18: + the folds' parser harnesses (sigil_x509, bayan_json, sandhi_hpack / _headers / _dns); 6.7.19: + string_memmove; 6.7.22: the count; 6.7.23: + chrono_tz; 6.8.3: + 11, the parsers of outside text and bytes S1 names; 6.8.5: + keep_across_reset; 6.8.9: + derive_strict
HSECS=${FUZZ_HARNESS_SECS:-120}
RSECS=${FUZZ_RUN_SECS:-900}
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $NAME: no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
_ok() { echo "  ok: $1"; }
CLI=${CYRIUS_BIN:-}
if [ -z "$CLI" ]; then
    ( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$T/cyrius" 2>/dev/null ) && chmod +x "$T/cyrius" \
        || { echo "FAIL: $NAME: cbt/cyrius.cyr did not build — the compiler under test did not build it"; exit 1; }
    CLI="$T/cyrius"
fi
TO=""
command -v timeout > /dev/null 2>&1 && TO="timeout $RSECS"

# fz DIR OUT MODE... — `cyrius fuzz` in DIR (no deps resolve: nothing is written), bounded.
fz() {
    _d=$1; _o=$2; shift 2
    ( cd "$_d" && CYRIUS_RESOLVED=1 $TO "$CLI" fuzz --timeout="$HSECS" "$@" fuzz ) > "$_o" 2>&1
}

echo "axis 1 — the corpus is there:"
N=$(find "$ROOT/fuzz" -name '*.fcyr' | wc -l | tr -d ' ')
if [ "$N" -ge "$FLOOR" ]; then _ok "fuzz/ holds $N harnesses (floor $FLOOR)"
else _fail "fuzz/ holds $N harnesses (floor $FLOOR) — moved, renamed or deleted harnesses would read as '0 failed'"; fi

for mode in plain poison; do
    if [ "$mode" = plain ]; then flag=""; ax=2; else flag="--poison"; ax=3; fi
    echo "axis $ax — every harness, $mode:"
    rc=0; fz "$ROOT" "$T/$mode.out" $flag || rc=$?
    want="=== $N passed, 0 failed ==="
    if [ "$rc" = 124 ]; then _fail "the $mode run passed its ${RSECS}s deadline (axis 4) — a harness hangs"
    elif [ "$rc" = 0 ] && grep -qxF "$want" "$T/$mode.out"; then _ok "$mode: '$want'"
    else
        _fail "$mode: rc $rc, wanted '$want': $(grep -E 'FAIL|passed,' "$T/$mode.out" | tr '\n' ' ' | cut -c1-400)"
    fi
done

echo "axis 5 — a faulting harness fails both runs:"
mkdir -p "$T/bad/fuzz"
cat > "$T/bad/fuzz/faults.fcyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var p = 8;
    store64(p, 1);                     # a write to address 8: SIGSEGV
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
ln -s "$ROOT/lib" "$T/bad/lib"
for mode in plain poison; do
    if [ "$mode" = plain ]; then flag=""; else flag="--poison"; fi
    rc=0; fz "$T/bad" "$T/bad.$mode.out" $flag || rc=$?
    if [ "$rc" = 1 ] && grep -q 'faults.fcyr.*FAIL\|^FAIL' "$T/bad.$mode.out" && grep -qxF '=== 0 passed, 1 failed ===' "$T/bad.$mode.out"; then
        _ok "$mode: the faulting harness is a FAIL (rc 1, '0 passed, 1 failed')"
    else _fail "$mode: the faulting harness gave rc $rc: $(tr '\n' ' ' < "$T/bad.$mode.out" | cut -c1-300)"; fi
done

echo "axis 6 — a heap overwrite only --poison sees fails the --poison run:"
mkdir -p "$T/over/fuzz"
cat > "$T/over/fuzz/overwrite.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
fn main(): i64 {
    alloc_init();
    var p = alloc(16);
    store8(p + 16, 1);                 # one byte past the block: silent plain, exit 86 under --poison
    var q = alloc(16);                 # (the next allocation is where the redzone is checked)
    return q - q;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
ln -s "$ROOT/lib" "$T/over/lib"
rc=0; fz "$T/over" "$T/over.plain.out" || rc=$?
if [ "$rc" = 0 ] && grep -qxF '=== 1 passed, 0 failed ===' "$T/over.plain.out"; then _ok "plain: the overwrite passes unseen (why the plain run is not enough)"
else _fail "plain: the overwrite gave rc $rc (premise: a plain run does not see it): $(tr '\n' ' ' < "$T/over.plain.out" | cut -c1-300)"; fi
rc=0; fz "$T/over" "$T/over.poison.out" --poison || rc=$?
if [ "$rc" = 1 ] && grep -qxF '=== 0 passed, 1 failed ===' "$T/over.poison.out"; then _ok "--poison: the overwrite is a FAIL (exit 86 in the harness)"
else _fail "--poison: the overwrite gave rc $rc: $(tr '\n' ' ' < "$T/over.poison.out" | cut -c1-300)"; fi

if [ "$FAILS" = 0 ]; then echo "PASS: $NAME ($N harnesses, plain and --poison, each bounded at ${HSECS}s)"; exit 0; fi
echo "FAIL: $NAME ($FAILS)"
exit 1
