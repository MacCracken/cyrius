#!/bin/sh
# Gate: the notice of each work that lib/ has code or a table from stands in the lib/ file, and goes out with every release (6.8.9).
#
# THE DEFECT. lib/math.cyr said itself that it is ported from fdlibm / FreeBSD's msun and from Arm's optimized-routines, and the notices
# that their licenses ask for were in no file of the repository or of a release. A project vendors one file of lib/ alone, so the text
# has to stand in that file; a compiled program has no comments, so it has to be in a file of the release too.
#
# WHAT IS READ. LICENSE-THIRD-PARTY: a section begins with a line `lib/<file>.cyr: ` over a line of dashes and names one library file, or several
# with a `*`; a notice is a run of lines with four spaces in front, and any other line that is not blank ends it. Two texts are the same when their
# words are: the comment marks, the line breaks and the spacing are taken off both. What a notice says is compared with its source by hand, once,
# when it goes in.
#
# THE MARK. `Not in the file yet.` on a line of its own: the section is for a folded library, whose own repository has not released the comment. The
# file is not asked for the notice then. As soon as one of its copyright lines is in the file the mark has to go, and the file is held to the whole text.
#
# AXES (static)
#   1  each notice of a section stands in the library file that the section names, in comment lines without code between them, as often as the
#      sections of that file have it (Sun's text of 1993 belongs to ln / log2 and to sin / cos / atan, and stands in front of each); a mark is on a
#      folded file only, and is true; each section has a heading that names a file, and a notice with a copyright line
#   2  each copyright line in the comments of lib/ is in a section of that file: a fold that brings a notice needs its section
#   3  each code line of scripts/ and .github/workflows/ that names LICENSE names LICENSE-THIRD-PARTY too, and each builder of an archive
#      (release.yml's two steps and every scripts/build-*-tarball.sh) has such a line. Found by a search, so that a new script is read as well
#
# mutant: ln_without_its_notice lib/math.cyr - "# e_log.c, e_log2.c and k_log.h:\n#\n# Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.\n" => "# e_log.c, e_log2.c and k_log.h:\n" -> "axis 1: lib/math.cyr has it 1 of 2 times: Copyright (C) 1993"
# mutant: a_year_of_arm lib/math.cyr - "# Copyright (c) 2018-2026, Arm Limited." => "# Copyright (c) 2018, Arm Limited." -> "axis 1: lib/math.cyr has it 0 of 1 times: Copyright (c) 2018-2026"
# mutant: go_without_a_condition lib/math.cyr - "# this software without specific prior written permission.\n" => "" -> "axis 1: lib/math.cyr has it 0 of 1 times: Copyright 2009 The Go"
# mutant: code_in_the_notice lib/math.cyr - "# e_rem_pio2.c has one more line under it:\n#\n# Optimized by Bruce D. Evans.\n" => "# e_rem_pio2.c has one more line under it:\n#\n# Optimized by\nvar _F64_BDE = 0;\n# Bruce D. Evans.\n" -> "axis 1: lib/math.cyr has it 0 of 1 times: Optimized by"
# mutant: one_table_without_it lib/unicode/_cased_data.cyr - "# Copyright © 1991-2027 Unicode, Inc.\n" => "" -> "axis 1: lib/unicode/_cased_data.cyr has it 0 of 1 times"
# mutant: a_mark_on_our_own_file LICENSE-THIRD-PARTY - "Functions: _f64p_exact and the _f64p_dec_* functions.\n" => "Not in the file yet.\n" -> "axis 1: lib/math.cyr is no folded library"
# mutant: a_heading_without_a_file LICENSE-THIRD-PARTY - "lib/mabda.cyr: mabda_bc7_encode, mabda_bc7_decode\n" => "lib/mabda.cyr, mabda_bc7_encode, mabda_bc7_decode\n" -> "axis 1: a heading of LICENSE-THIRD-PARTY names no library file"
# mutant: a_section_without_a_notice LICENSE-THIRD-PARTY - "    Copyright (c) Microsoft Corporation.\n" => "" -> "axis 1: no notice with a copyright line in the section"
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

# What a copyright line has, here and in lib/: `Copyright (c)`, `Copyright(c)`, `Copyright 2009`, `Copyright ©`, `are copyright (C)`
CR='opyright ?([(0-9]|©)'
# <N, or M with the mark> TAB <lib file> TAB <the words of one notice>, a line each; E TAB <what is wrong with a section>
awk -v cr="$CR" '
    function out() { if (t != "") text[++n] = t; t = "" }
    function end(i) {
        out()
        if (head == "" && n) print "E\ta notice of LICENSE-THIRD-PARTY stands before its first section"
        for (i = 1; i <= n; i++) if (sec != "") print (mark ? "M" : "N") "\t" sec "\t" text[i]
        if (head != "" && !seen) print "E\tno notice with a copyright line in the section: " head
        n = 0; mark = 0; seen = 0
    }
    /^----+$/ {
        end(); head = prev; sec = ""; prev = ""
        if (head ~ /^lib\/[A-Za-z0-9_\/*-]+\.cyr: ./) { split(head, w, ": "); sec = w[1] }
        else print "E\ta heading of LICENSE-THIRD-PARTY names no library file: " head
        next
    }
    prev ~ /^lib\/[^ ]*\.cyr: / { print "E\ta heading of LICENSE-THIRD-PARTY has no line of dashes under it: " prev }
    { prev = $0 }
    head != "" && /^Not in the file yet\.$/ { mark = 1 }
    /^    / { if ($0 ~ cr) seen = 1; $1 = $1; t = t (t == "" ? "" : " ") $0; next }
    /^[ \t]*$/ { next }
    { out() }
    END { end() }' LICENSE-THIRD-PARTY > "$W/all"
grep "^E$TAB" "$W/all" > "$W/wrong" || true
while IFS="$TAB" read -r kind text; do bad "axis 1: $text"; done < "$W/wrong"
n=$(grep -c "^[NM]$TAB" "$W/all" || true)
nm=$(grep -c "^[NM]${TAB}lib/math\.cyr$TAB" "$W/all" || true)
{ [ "$n" -ge 17 ] && [ "$nm" -ge 7 ]; } || { echo "FAIL: $NAME: read $n notices, $nm of them for lib/math.cyr (floors 17 and 7): the reader is blind"; exit 1; }
# a `*` in a file's name: one row for each file
grep "^[NM]$TAB" "$W/all" | while IFS="$TAB" read -r kind f text; do
    for g in $f; do printf '%s\t%s\t%s\n' "$kind" "$g" "$text"; done
done > "$W/notices"

# ── axis 1 ──
# The words of a file's comments on one line; a line of code is a `;`, so no text runs across it.
words() {
    w="$W/$(echo "$1" | tr / _).words"
    [ -f "$w" ] || sed -e '/^[[:space:]]*#/!s/.*/;/' -e 's/^[[:space:]]*#*//' "$1" | tr -s '[:space:]' ' ' > "$w"
}
sort "$W/notices" | uniq -c | sed "s/^ *\([0-9]*\) /\1$TAB/" > "$W/want"
late=0
while IFS="$TAB" read -r want kind f text; do
    head=$(printf '%s' "$text" | cut -c1-90)
    [ -f "$f" ] || { bad "axis 1: LICENSE-THIRD-PARTY has a section for $f, which is not there"; continue; }
    words "$f"
    if [ "$kind" = M ]; then
        late=$((late + 1))
        sed -n 1,8p "$f" | grep -q '^# Generated by: cyrius distlib$' || bad "axis 1: $f is no folded library, and its section says that it has not got the notice yet: $head"
        continue
    fi
    have=$( { grep -oF -e "$text" "$w" || true; } | wc -l | tr -d ' ')
    if [ "$have" -ge "$want" ]; then ok "axis 1: $f has it $have of $want times: $head"
    else bad "axis 1: $f has it $have of $want times: $head"; fi
done < "$W/want"

# ── axis 2, and the marks that are old ──
find lib -type f -name '*.cyr' -exec grep -nE "^[[:space:]]*#.*$CR" /dev/null {} + | sort > "$W/lines" || true
nl=0; lone=0; old=0
while IFS= read -r hit; do
    f=${hit%%:*}; rest=${hit#*:}; no=${rest%%:*}
    text=$(printf '%s' "${rest#*:}" | sed 's/^[[:space:]]*#*[[:space:]]*//; s/[[:space:]]*$//' | tr -s '[:space:]' ' ')
    nl=$((nl + 1))
    { grep "^[NM]$TAB$f$TAB" "$W/notices" || true; } | grep -F -e "$text" > "$W/for_it" || true
    if [ ! -s "$W/for_it" ]; then
        bad "axis 2: $f:$no is in no section of LICENSE-THIRD-PARTY for that file: $text"; lone=$((lone + 1))
    elif ! grep -q "^N" "$W/for_it"; then
        bad "axis 1: $f has a copyright line ($no), and its section says 'Not in the file yet.', which has to go: $text"; old=1
    fi
done < "$W/lines"
[ "$old" = 1 ] || ok "axis 1: $late notices wait for the next release of their library, and their sections say so"
if [ "$nl" -lt 12 ]; then bad "axis 2: found $nl copyright lines in lib/ (floor 12): the search is blind"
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
echo "PASS: $NAME ($((n - late)) notices of LICENSE-THIRD-PARTY stand in lib/, $late wait for a library's next release, and every archive has the file)"
