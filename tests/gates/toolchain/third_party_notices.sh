#!/bin/sh
# Gate: the notice of each work that lib/ has code or a table from stands in the lib/ file, and goes out with every release (6.8.9).
#
# THE DEFECT. lib/math.cyr said itself that it is ported from fdlibm / FreeBSD's msun and from Arm's optimized-routines, and the notices
# that their licenses ask for were in no file of the repository or of a release. A project vendors one file of lib/ alone, so the text
# has to stand in that file; a compiled program has no comments, so it has to be in a file of the release too.
#
# WHAT IS READ. LICENSE-THIRD-PARTY: a section begins with a line `lib/<file>.cyr: ` and names one library file; a notice is a run of lines with
# four spaces in front, and any other line that is not blank ends it. Two texts are the same when their words are: the comment marks, the line
# breaks and the spacing are taken off both. What a notice says is compared with its source by hand, once, when it goes in.
#
# AXES (static)
#   1  each notice of a section stands in the library file that the section names, in comment lines without code between them, as often as the
#      sections of that file have it (Sun's text of 1993 belongs to ln / log2 and to sin / cos / atan, and stands in front of each)
#   2  each comment line of lib/ that begins with `Copyright` is in a section of that file: a fold that brings a notice needs its section
#   3  each code line of scripts/ and .github/workflows/ that names LICENSE names LICENSE-THIRD-PARTY too, and each builder of an archive
#      (release.yml's two steps and every scripts/build-*-tarball.sh) has such a line. Found by a search, so that a new script is read as well
#
# mutant: ln_without_its_notice lib/math.cyr - "# e_log.c, e_log2.c and k_log.h:\n#\n# Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.\n" => "# e_log.c, e_log2.c and k_log.h:\n" -> "axis 1: lib/math.cyr has it 1 of 2 times: Copyright (C) 1993"
# mutant: a_year_of_arm lib/math.cyr - "# Copyright (c) 2018-2026, Arm Limited." => "# Copyright (c) 2018, Arm Limited." -> "axis 1: lib/math.cyr has it 0 of 1 times: Copyright (c) 2018-2026"
# mutant: go_without_a_condition lib/math.cyr - "# this software without specific prior written permission.\n" => "" -> "axis 1: lib/math.cyr has it 0 of 1 times: Copyright 2009 The Go"
# mutant: code_in_the_notice lib/math.cyr - "# e_rem_pio2.c has one more line under it:\n#\n# Optimized by Bruce D. Evans.\n" => "# e_rem_pio2.c has one more line under it:\n#\n# Optimized by\nvar _F64_BDE = 0;\n# Bruce D. Evans.\n" -> "axis 1: lib/math.cyr has it 0 of 1 times: Optimized by"
# mutant: no_section_for_it LICENSE-THIRD-PARTY - "    Copyright 2009 The Go Authors.\n" => "" -> "axis 2: lib/math.cyr:"
# mutant: a_builder_forgets_it scripts/build-windows-tarball.sh - "cp VERSION LICENSE LICENSE-THIRD-PARTY" => "cp VERSION LICENSE" -> "axis 3: scripts/build-windows-tarball.sh:"
# mutant: a_builder_has_neither scripts/build-linux-riscv64-tarball.sh - "cp VERSION LICENSE LICENSE-THIRD-PARTY" => "cp VERSION" -> "axis 3: scripts/build-linux-riscv64-tarball.sh packs LICENSE-THIRD-PARTY 0 times"
# CHANGELOG [6.8.9]
set -eu
NAME=third_party_notices
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
export LC_ALL=C
cd "$ROOT"
TAB=$(printf '\t')
[ -s LICENSE-THIRD-PARTY ] || { echo "FAIL: $NAME: no LICENSE-THIRD-PARTY"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "${W:?}"' EXIT

# <lib file> TAB <the words of one notice>, a line each
awk '
    function out() { if (t != "") print sec "\t" t; t = "" }
    /^lib\/[A-Za-z0-9_-]+\.cyr: / { out(); sec = substr($1, 1, length($1) - 1); next }
    /^    / { $1 = $1; t = t (t == "" ? "" : " ") $0; next }
    /^[ \t]*$/ { next }
    { out() }
    END { out() }' LICENSE-THIRD-PARTY > "$W/notices"
n=$(grep -c . "$W/notices" || true)
nm=$(grep -c "^lib/math\.cyr$TAB" "$W/notices" || true)
{ [ "$n" -ge 7 ] && [ "$nm" -ge 7 ]; } || { echo "FAIL: $NAME: read $n notices, $nm of them for lib/math.cyr (floors 7 and 7): the reader is blind"; exit 1; }
if grep -q "^$TAB" "$W/notices"; then bad "a notice of LICENSE-THIRD-PARTY stands before its first section"; fi

# ── axis 1 ──
# The words of a file's comments on one line; a line of code is a `;`, so no text runs across it.
sort "$W/notices" | uniq -c | sed "s/^ *\([0-9]*\) /\1$TAB/" > "$W/want"
while IFS="$TAB" read -r want f text; do
    head=$(printf '%s' "$text" | cut -c1-90)
    [ -f "$f" ] || { bad "axis 1: LICENSE-THIRD-PARTY has a section for $f, which is not there"; continue; }
    w="$W/$(basename "$f").words"
    [ -f "$w" ] || sed -e '/^[[:space:]]*#/!s/.*/;/' -e 's/^[[:space:]]*#*//' "$f" | tr -s '[:space:]' ' ' > "$w"
    have=$( { grep -oF -e "$text" "$w" || true; } | wc -l | tr -d ' ')
    if [ "$have" -ge "$want" ]; then ok "axis 1: $f has it $have of $want times: $head"
    else bad "axis 1: $f has it $have of $want times: $head"; fi
done < "$W/want"

# ── axis 2 ──
find lib -type f -name '*.cyr' -exec grep -nE '^[[:space:]]*#+[[:space:]]*Copyright ' /dev/null {} + | sort > "$W/lines" || true
nl=0; lone=0
while IFS= read -r hit; do
    f=${hit%%:*}; rest=${hit#*:}; no=${rest%%:*}
    text=$(printf '%s' "${rest#*:}" | sed 's/^[[:space:]]*#*[[:space:]]*//; s/[[:space:]]*$//' | tr -s '[:space:]' ' ')
    nl=$((nl + 1))
    { grep "^$f$TAB" "$W/notices" || true; } | grep -qF -e "$text" \
        || { bad "axis 2: $f:$no is in no section of LICENSE-THIRD-PARTY for that file: $text"; lone=$((lone + 1)); }
done < "$W/lines"
if [ "$nl" -lt 7 ]; then bad "axis 2: found $nl copyright lines in lib/ (floor 7): the search is blind"
elif [ "$lone" = 0 ]; then ok "axis 2: each of the $nl copyright lines in the comments of lib/ is in a section for its file"; fi

# ── axis 3 ──
find scripts .github/workflows -type f | sort > "$W/files"
np=0; nf=0; miss=0
while IFS= read -r f; do
    nf=$((nf + 1))
    sed 's/^[[:space:]]*#.*$//' "$f" | { grep -anE '(^|[^A-Za-z0-9_-])LICENSE($|[^A-Za-z0-9_-])' || true; } > "$W/hits"
    here=$(grep -cE '(^|[^A-Za-z0-9_-])cp .*LICENSE-THIRD-PARTY' "$W/hits" || true)
    np=$((np + here))
    while IFS= read -r hit; do
        case "$hit" in *LICENSE-THIRD-PARTY*) ;; *) bad "axis 3: $f:${hit%%:*} names LICENSE without LICENSE-THIRD-PARTY: ${hit#*:}"; miss=1 ;; esac
    done < "$W/hits"
    case "$f" in
        scripts/build-*-tarball.sh) need=1 ;;
        .github/workflows/release.yml) need=2 ;;
        *) need=0 ;;
    esac
    [ "$here" -ge "$need" ] || { bad "axis 3: $f packs LICENSE-THIRD-PARTY $here times, of $need"; miss=1; }
done < "$W/files"
{ [ "$nf" -ge 20 ] && [ "$np" -ge 6 ]; } || { bad "axis 3: read $nf files with $np lines that pack LICENSE-THIRD-PARTY (floors 20 and 6)"; miss=1; }
[ "$miss" = 1 ] || ok "axis 3: the $np lines that pack LICENSE in $nf files of scripts/ and .github/workflows/ pack LICENSE-THIRD-PARTY too"

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $NAME ($GATE_FAILS rows)"; exit 1; fi
echo "PASS: $NAME ($n notices of LICENSE-THIRD-PARTY stand in lib/, and every archive has the file)"
