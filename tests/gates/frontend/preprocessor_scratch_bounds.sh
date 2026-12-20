#!/bin/sh
# preprocessor_scratch_bounds.sh — v6.5.45 (the include-length ifdef bug, the define-body copy overflow bug)
#
# ⛔ TWO SOURCE-FED WRITE LOOPS WROTE PAST THEIR SCRATCH REGIONS, BOTH SILENTLY.
#
# the include-length ifdef bug — include/#ref filename capture. The heap map declared `0x190400 include_fname [4096]`
# and all three capture loops guarded at 4095 FROM THAT NUMBER. But two live things sit inside
# that declared span: PP_EXPAND's output-cursor return slot at S+0x190700 (768 B in) and the
# `#ifdef` FEATURE-FLAG TABLE at S+0x190800 (1024 B in). MEASURED at v6.5.45 with a pre-fix
# compiler: a 1210-character include path makes `#ifdef CYRIUS_ARCH_X86` select the WRONG BRANCH
# — the probe returns 7 where 42 is correct, exit 0, no diagnostic. A path LENGTH changed the
# generated code.
# ⚠ 768 IS THE BOUND, NOT 1024. The first cut of this fix used 1024, reasoning from the flag
# table alone and missing the cursor slot 256 bytes below it. That is why this gate derives the
# bound from the live writes rather than from any comment.
#
# the define-body copy overflow bug — `#define` body copy into the macro text pool at S+0x193000. The loop ran to
# end-of-line with no check on the length OR on the ACCUMULATING write position, so a long body
# — or enough ordinary ones in sequence — walked out of the pool into live compiler state.
#
# PROPERTY: every one of these loops is bounded, and bounded by the space that is ACTUALLY free.
#
# The mutants (programs/dev/mutate.cyr; CHANGELOG [6.7.22]): #ref's capture unguarded, the old 4095 bound, the #define body
# bounded on its own length, the map's size overstated, a #derive capture past its stride, the appender reporting and going on.
# mutant: ref_unguarded src/frontend/lex/pp/directive.cyr PP_REF_LINE "if (rfi >= 767) { PP_FNAME_TOO_LONG(rfn, rfi, \"#ref\"); }" => "" -> "2 filename capture loops but 1 guards"
# mutant: include_4095 src/frontend/lex/pp/pass.cyr _pp_include_line "if (fi >= 767)" => "if (fi >= 4095)" -> "the filename capture loops disagree on their bound"
# mutant: macro_len_only src/frontend/lex/pp/pass.cyr PP_PASS "if (_pp_macro_text_pos + mlen + 1 >= mcap)" => "if (mlen + 1 >= mcap)" -> "does not test the ACCUMULATING write position"
# mutant: map_4096 src/main.cyr - "include_fname [768] " => "include_fname [4096]" -> "the heap map does not declare include_fname as [768]"
# mutant: dput_unchecked src/frontend/lex/pp/derive.cyr PP_DPUT "if (_pp_dlen >= _pp_dtx_cap) {" => "if (_pp_dtx_cap == 0) {" -> "does not test its buffer's capacity"
# mutant: dput_short src/frontend/lex/pp/derive.cyr PP_DPUT "_pp_dtx_cap = nc;" => "_pp_dtx_cap = nc * 4;" -> "names of "
# mutant: dtake_cut src/frontend/lex/pp/derive.cyr PP_DTAKE "while (i < _pp_dlen) {" => "while (i < _pp_dlen && i < 31) {" -> "names of 32 bytes"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
MAIN="$ROOT/src/main.cyr"
fail() { echo "FAIL preprocessor_scratch_bounds: $1" >&2; exit 1; }
# 6.7.18: lex/pp.cyr is split by seam into lex/pp/ — the axes read its pieces, in lex.cyr's include order, as the one
# file they were (a floor of 8 pieces: a list that reads nothing cannot pass). CHANGELOG [6.7.18]
PPD=$(mktemp -d) && [ -d "$PPD" ] || { echo "FAIL preprocessor_scratch_bounds: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap 'rm -rf "$PPD"' EXIT
PPF=$(sed -n 's|^include "\(src/frontend/lex/pp/[a-z_]*\.cyr\)"$|\1|p' "$ROOT/src/frontend/lex/lex.cyr")
[ "$(printf '%s\n' "$PPF" | grep -c . || true)" -ge 8 ] || fail "lex.cyr includes fewer than 8 files of src/frontend/lex/pp/"
PP="$PPD/pp.cyr"
for f in $PPF; do cat "$ROOT/$f"; done > "$PP"

# ── axis 1: the include_fname bound equals the distance to the first LIVE writer above it ──
# Derived, never quoted: grep the real store/load addresses in that band and take the lowest.
BASE=$((0x190400))
# ⚠ COMMENTS ARE STRIPPED FIRST, and this gate's own first run is why. src/frontend/lex/pp/include.cyr
# carries a v6.4.81 note explaining that the heap map once documented a phantom scratch at
# 0x190500 "an address NO code has ever written" — and the unfiltered grep read that sentence as
# a live writer, computed a 256-byte span, and failed a correct bound. Reading a number out of
# prose is the same defect the note itself is about.
NEXT=$(sed 's/#.*//' "$PP" \
       | grep -oE '0x1904[0-9A-Fa-f]{2}|0x1905[0-9A-Fa-f]{2}|0x1906[0-9A-Fa-f]{2}|0x1907[0-9A-Fa-f]{2}' \
       | sort -u | while read a; do printf '%d\n' "$a"; done | sort -n | awk -v b="$BASE" '$1>b{print $1; exit}')
[ -n "$NEXT" ] || fail "found no live writer above include_fname in 0x190400..0x190800 — the gate is reading nothing (that band is where PP_EXPAND's cursor slot lives)"
USABLE=$((NEXT - BASE))
GUARDS=$(grep -oE '\(r?fi >= [0-9]+\) \{ PP_FNAME_TOO_LONG' "$PP" | grep -oE '[0-9]+' | sort -u)
[ "$(printf '%s\n' "$GUARDS" | grep -c .)" -eq 1 ] \
    || fail "the filename capture loops disagree on their bound ($(printf '%s' "$GUARDS" | tr '\n' ' ')) — one of them is the hole"
[ "$GUARDS" -lt "$USABLE" ] \
    || fail "filename capture is bounded at $GUARDS but only $USABLE bytes are free above 0x190400 (next live writer at $(printf '0x%X' $NEXT)) — a long path corrupts it silently"
NG=$(grep -cE '\(r?fi >= [0-9]+\) \{ PP_FNAME_TOO_LONG' "$PP")
# The capture loops are counted by their source-byte store, a different string from the guard: the include handler
# (one for both passes since 6.7.20 — `_pp_include_line`; two copies before) and #ref's. CHANGELOG [6.7.20]
NCAP=$(grep -cE 'store8\((fname \+ fi|rfn \+ rfi), [a-z]+c\)' "$PP")
[ "$NCAP" -ge 2 ] || fail "found $NCAP filename capture stores (want the include handler's and #ref's) — the census is reading nothing"
[ "$NG" -eq "$NCAP" ] || fail "$NCAP filename capture loops but $NG guards — the include filename-capture overflow bug bounded every one, and an unguarded one is the hole"

# ── axis 2: the macro body copy is bounded, and on the ACCUMULATING position ──────────
grep -q 'PP_MACRO_TEXT_FULL' "$PP" || fail "the #define body copy has no overflow guard (the define-body copy overflow bug)"
sed -n '/var mdst = S + 0x193000/,/^ *}/p' "$PP" | grep -q '_pp_macro_text_pos + mlen + 1 >= mcap' \
    || fail "the #define body guard does not test the ACCUMULATING write position — bounding this macro's length alone still overruns on the sixteenth #define"

# ── axis 3: the map declares what is really there ─────────────────────────────────────
# A map that overstates a region is what set the 4095 guard in the first place.
grep -qE '^#   0x190400  include_fname \[768\]' "$MAIN" \
    || fail "the heap map does not declare include_fname as [768] — an overstated size is exactly how the 4095 guard was chosen"
grep -q '0x190700  pp_expand_outpos' "$MAIN" \
    || fail "the heap map does not declare the PP_EXPAND cursor slot at 0x190700 — the next reader re-derives the 768 the hard way, or gets it wrong"

# ── axis 4 (v6.5.47, the derive name-capture overflow bug; 6.7.23): a source-fed NAME in the `#derive` construct — the
# declaration's, a field's, a field's type — is captured through ONE appender, PP_DPUT, whose buffer GROWS, and is kept as
# a copy of its own. Until 6.7.23 each was copied into a 32-byte slot and refused at its 32nd byte, so a legal name did not
# build; before 6.5.47 two of the three had no bound at all and 71 bytes silently renamed the NEIGHBOURING field. So: no
# store of source text into the tables, and a write that checks the buffer's capacity first. CHANGELOG [6.7.23]
sed -n '/^fn PP_DPUT(c)/,/^}/p' "$PP" | grep -q '_pp_dlen >= _pp_dtx_cap' \
    || fail "the #derive appender PP_DPUT does not test its buffer's capacity (the derive name-capture overflow bug)"
RAW=$(sed 's/#.*//' "$PP" | grep -E 'store8\((S \+ 0x1F[CE]000|PP_DF[NT]\(|_pp_dsn)' || true)
[ -z "$RAW" ] \
    || fail "a byte store into the #derive name / type tables bypasses the appender: $RAW"
NCP=$(sed 's/#.*//' "$PP" | grep -cE 'PP_DAPPEND_ID\((base|src_base), ')
[ "$NCP" -ge 4 ] || fail "found $NCP captures through PP_DAPPEND_ID (want the declaration's name, a field's, a type's and a type argument's) — the census is reading nothing"

# ── axis 5 (6.6.7; 6.7.23): the same, BEHAVIOURALLY. A struct, field, type and `Vec< .. >` name of 31, 32, 64 and 5,000
# bytes each builds and reads back through the generated fns: a name that ran into the next one gives an undefined
# accessor. CC defaults to the tree's build/cycc.
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || fail "no compiler at $CC for the behavioural axis"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL preprocessor_scratch_bounds: mktemp -d failed for the behavioural axis" >&2; exit 1; }
trap 'rm -rf "$T" "$PPD"' EXIT
nlong=0
for n in 31 32 64 5000; do
    Q=$(head -c $((n - 1)) /dev/zero | tr '\0' q)
    printf '#derive(accessors)\nstruct I%s { x%s; }\n#derive(accessors)\nstruct T%s { f%s: i16; g%s: I%s; h%s: Vec< I%s >; k; }\n' \
        "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" > "$T/n.cyr"
    printf 'fn m(): i64 { var b: i64[8]; var p = &b; T%s_set_k(p, 30); T%s_set_f%s(p, 5); I%s_set_x%s(p + 2, 4); T%s_set_h%s(p, 3); return T%s_k(p) + T%s_f%s(p) + I%s_x%s(p + 2) + T%s_h%s(p); }\nsyscall(60, m());\n' \
        "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" "$Q" >> "$T/n.cyr"
    "$CC" < "$T/n.cyr" > "$T/n.bin" 2> "$T/n.err" || fail "names of $n bytes: refused: $(grep -m1 '^error' "$T/n.err" | cut -c1-200)"
    chmod +x "$T/n.bin"; x=0; "$T/n.bin" || x=$?
    [ "$x" -eq 42 ] || fail "names of $n bytes: the accessors read back $x, want 42"
    nlong=$((nlong + 1))
done
[ "$nlong" -eq 4 ] || fail "$nlong of 4 name lengths ran"

echo "PASS preprocessor_scratch_bounds (filename capture bounded at $GUARDS of $USABLE free bytes across $NG loops; #define body bounded on the accumulating position; the #derive names captured through one growing appender, $nlong lengths up to 5,000 bytes read back; map declares both)"
