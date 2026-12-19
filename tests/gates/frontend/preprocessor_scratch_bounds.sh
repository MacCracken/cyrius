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
# mutant: derive_63 src/frontend/lex/pp/derive.cyr PP_DPUT "if (_pp_dlen >= 31) {" => "if (_pp_dlen >= 63) {" -> "the #derive name captures disagree on their bound"
# mutant: dput_goes_on src/frontend/lex/pp/derive.cyr PP_DPUT "_die(1);" => "" -> "field name: compiled (rc 0)"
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

# ── axis 4 (v6.5.47, the derive name-capture overflow bug): every source-fed NAME capture in the `#derive` construct is
# bounded, and they all agree. Three sit in one function — struct name, field name, type name —
# and only the TYPE one had a guard. Nothing compared them, so the asymmetry survived inside a
# single construct. ⚠ The ceiling is 31, not the 64 the `sname` scratch declares, because both
# names are copied at a 32-BYTE STRIDE (`_pp_derive_names + dsi * 32`, `S+0x1FC000 + fc * 32`) —
# the smaller limit governs, and reading only the scratch declaration is how 64 looked safe.
# ⚠ The overflow is SILENT (71 bytes into a 32-byte stride renames the NEIGHBOURING field), so a
# behavioural probe exits 0 pre-fix. This has to be a static check.
# ⚠ 6.6.7 — the field-name and type-name captures are no longer two inline loops (`fni`, `tni`):
# the body walk (PP_DERIVE_FIELDS) appends BOTH through one bounded helper, PP_DPUT, whose guard
# is on `_pp_dlen`. So the captures are now the struct name (`sni`) and that one helper, and the
# property becomes: both guards agree, and the field / type slots are written from source ONLY
# through the helper. CHANGELOG [6.6.7]
DERIVE_GUARDS=$(grep -oE '\((sni|_pp_dlen) >= [0-9]+\)' "$PP" | grep -oE '[0-9]+' | sort -u)
NG4=$(printf '%s\n' "$DERIVE_GUARDS" | grep -c .)
[ "$NG4" -eq 1 ] \
    || fail "the #derive name captures disagree on their bound ($(printf '%s' "$DERIVE_GUARDS" | tr '\n' ' ')) — a disagreement means one of them is the hole"
for v in sni _pp_dlen; do
    grep -qE "\($v >= [0-9]+\)" "$PP" \
        || fail "the #derive capture bounded by \`$v\` has no guard — it writes source text into a fixed-stride slot with no limit (the derive name-capture overflow bug)"
done
[ "$DERIVE_GUARDS" -lt 32 ] \
    || fail "the #derive name guards are $DERIVE_GUARDS, but the names are copied at a 32-byte stride — the bound must leave room for the NUL"
# The field-name and type-name slots are filled by the bounded appender, and by nothing else
# from source: every other store into them writes a literal terminator.
grep -q 'PP_DAPPEND_ID(base, p, end, S + 0x1FC000 + fc \* 32' "$PP" \
    || fail "the #derive field-name capture no longer goes through PP_DAPPEND_ID / PP_DPUT — find its bound (the derive name-capture overflow bug)"
grep -q 'PP_DTYPE(base, p + 1, end, S + 0x1FE000 + fc \* 32)' "$PP" \
    || fail "the #derive type-name capture no longer goes through PP_DTYPE / PP_DPUT — find its bound (the derive name-capture overflow bug)"
RAW=$(sed 's/#.*//' "$PP" | grep -E 'store8\(S \+ 0x1F[CE]000 \+' | grep -vE ', 0\);' || true)
[ -z "$RAW" ] \
    || fail "a store into the #derive field/type slots bypasses the bounded appender: $RAW"

# ── axis 5 (6.6.7): the same bounds, BEHAVIOURALLY. Axis 4 reads the source, so a capture
# that stops calling the bounded helper (or a helper that stops checking) can still read green
# there; here a 40-byte struct name, field name and type name must each be REFUSED by name, and
# a 31-byte one must still compile. The body walk skips trivia inside `Vec< ... >`, so the
# spaced type is its own row. CC defaults to the tree's build/cycc.
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || fail "no compiler at $CC for the behavioural axis"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL preprocessor_scratch_bounds: mktemp -d failed for the behavioural axis" >&2; exit 1; }
trap 'rm -rf "$T" "$PPD"' EXIT
L40=aaaaaaaaaabbbbbbbbbbccccccccccdddddddddd
L31=aaaaaaaaaabbbbbbbbbbcccccccccc1
refused() {   # <label> <expected message fragment> <source>
    printf '%s\nvar r = 0;\n' "$3" > "$T/p.cyr"
    if "$CC" < "$T/p.cyr" > "$T/p.bin" 2> "$T/p.err"; then
        fail "$1: compiled (rc 0) — the 40-byte capture was not refused"
    fi
    grep -q "$2" "$T/p.err" || fail "$1: refused, but not by the capture bound: $(head -1 "$T/p.err")"
}
refused "struct name" "struct name too long" "#derive(accessors)
struct S$L40 { a; }"
refused "field name" "field name too long" "#derive(accessors)
struct P { f$L40; }"
refused "type name" "type name too long" "#derive(accessors)
struct P { a: T$L40; }"
refused "spaced Vec type name" "type name too long" "#derive(accessors)
struct P { a: Vec< T$L40 >; }"
printf '#derive(accessors)\nstruct P { %s: i64; }\nvar r = 0;\n' "$L31" > "$T/ok.cyr"
"$CC" < "$T/ok.cyr" > "$T/ok.bin" 2> "$T/ok.err" || fail "a 31-byte field name was refused — the bound is off by one: $(head -1 "$T/ok.err")"

echo "PASS preprocessor_scratch_bounds (filename capture bounded at $GUARDS of $USABLE free bytes across $NG loops; #define body bounded on the accumulating position; the #derive struct-name capture and the field/type appender bounded at $DERIVE_GUARDS, and refused at 40 bytes in all four shapes; map declares both)"
