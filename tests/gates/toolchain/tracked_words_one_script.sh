#!/bin/sh
# tracked_words_one_script.sh — 6.7.21. No word in a tracked source or doc mixes Latin letters
# with Cyrillic ones (the ASCII letters; U+0400-U+052F, Cyrillic and the Cyrillic Supplement).
#
# WHY. Ten comments across src/, cbt/, lib/ and programs/ spelled "macOS" with U+041E CYRILLIC
# CAPITAL LETTER O ("mac<U+041E>S"): it reads the same and greps as nothing, so `grep macOS` missed
# every one, and lib/syscalls.cyr's "Tracked as the mac<U+041E>S tool-surface follow-up" pointed at a
# name no search could find (issues/archived/2026-08-07-macos-arm64-inherits-linux-signal-and-errno-
# constants.md: "fix the character when this area is next touched"; met again in
# src/main_x86_macho.cyr by 6.7.21's knobs3 lane, and fixed in all ten). A Cyrillic letter beside a
# Latin one in one word is that homoglyph; Cyrillic text on its own (lib/bayan.cyr's `Привет`, the
# unicode .tcyr rows) is not touched.
#
# Scope: the INDEX's text files (.cyr .tcyr .fcyr .bcyr .sh .cyml .md .toml .yml .yaml .json .js),
# minus the history this project does not rewrite (CHANGELOG.md, archive/, the archived issues and
# the filed repros) and tests/data/ (third-party test vectors). The scan is bytes under LC_ALL=C
# (U+0400-U+052F is a 0xD0-0xD4 lead byte and one continuation byte in UTF-8), so it needs no
# `grep -P`. The integration widened the class from 0xD0-0xD3 (Cyrillic only) to take in the
# Cyrillic Supplement's lead byte 0xD4 (U+0500-U+052F: `ԁ`, `ԛ`, `ԝ` read as d, q, w), so the header's
# "Cyrillic letters" is what the scan checks. The three-byte Cyrillic Extended blocks are not scanned.
# Controls, each run: a planted "mac<U+041E>S" and a planted "<U+0501>arwin" are caught and
# `Привет macOS` passes — a scan that matches nothing (or everything) does not read as a verdict.
# Floor: 2000 files scanned.
#
# MUTATION LEDGER (6.7.21, a scratch copy of the tree):
#   one "mac<U+041E>S" put back in src/main_x86_macho.cyr  -> RED, naming that line
#   the pattern's Cyrillic class emptied                  -> RED "the planted homoglyph was not caught"
#   the lead byte 0xD4 dropped from the class              -> RED "the planted Supplement homoglyph was
#                                                             not caught"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
command -v git >/dev/null 2>&1 || { echo "FAIL tracked_words_one_script: git not available"; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "FAIL tracked_words_one_script: not a git repo"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: tracked_words_one_script: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

CY=$(printf '[\320\321\322\323\324][\200-\277]')
PAT="[A-Za-z]$CY|$CY[A-Za-z]"
scan() {   # $1 = a file listing paths -> the hits (path:line:text) on stdout; rc 2 when grep could not read
    _rc=0
    while IFS= read -r p; do
        [ -f "$p" ] || continue
        _g=0; LC_ALL=C grep -nE "$PAT" "$p" > "$T/one" 2>/dev/null || _g=$?
        [ "$_g" -le 1 ] || { _rc=2; continue; }
        [ -s "$T/one" ] && sed "s|^|$p:|" "$T/one"
    done < "$1"
    return $_rc
}

# Controls.
printf '# the macOS build\n# Привет macOS\n' > "$T/clean.cyr"
printf '# the mac\320\236S build\n' > "$T/planted.cyr"
printf '# the \324\201arwin build\n' > "$T/planted2.cyr"
printf '%s\n' "$T/clean.cyr" > "$T/c1"; printf '%s\n' "$T/planted.cyr" > "$T/c2"; printf '%s\n' "$T/planted2.cyr" > "$T/c3"
cr=0; scan "$T/c1" > "$T/ch1" || cr=$?
pr=0; scan "$T/c2" > "$T/ch2" || pr=$?
sr2=0; scan "$T/c3" > "$T/ch3" || sr2=$?
[ "$cr" = 0 ] && [ ! -s "$T/ch1" ] || { echo "FAIL tracked_words_one_script: the control 'Привет macOS' was flagged (rc $cr) — the pattern matches whole Cyrillic words"; exit 1; }
[ "$pr" = 0 ] && [ -s "$T/ch2" ] || { echo "FAIL tracked_words_one_script: the planted homoglyph was not caught (rc $pr) — the scan is blind"; exit 1; }
[ "$sr2" = 0 ] && [ -s "$T/ch3" ] || { echo "FAIL tracked_words_one_script: the planted Supplement homoglyph was not caught (rc $sr2) — the class misses U+0500-U+052F"; exit 1; }

git ls-files > "$T/all" 2>/dev/null
grep -E '\.(cyr|tcyr|fcyr|bcyr|sh|cyml|md|toml|yml|yaml|json|js)$' "$T/all" \
    | grep -vE '^(CHANGELOG\.md$|archive/|docs/development/issues/archived/|docs/development/issues/repros/|tests/data/)' > "$T/paths" || true
N=$(wc -l < "$T/paths" | tr -d ' ')
[ "$N" -ge 2000 ] || { echo "FAIL tracked_words_one_script: only $N tracked text files listed (floor 2000) — the reader went blind"; exit 1; }
sr=0; scan "$T/paths" > "$T/hits" || sr=$?
[ "$sr" = 0 ] || { echo "FAIL tracked_words_one_script: grep could not read every file (rc $sr) — the scan did not run whole"; exit 1; }
if [ -s "$T/hits" ]; then
    echo "FAIL tracked_words_one_script: a word mixes Latin and Cyrillic letters (a homoglyph — it reads right and greps as nothing):"
    sed 's/^/  /' "$T/hits"
    exit 1
fi
echo "PASS tracked_words_one_script: $N tracked text files, no word mixing Latin and Cyrillic letters (controls: a planted Cyrillic and a planted Cyrillic Supplement homoglyph caught, Cyrillic text passed)"
exit 0
