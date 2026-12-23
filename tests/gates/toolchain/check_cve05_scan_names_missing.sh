#!/bin/sh
# Gate: the check driver's CVE-05 scan (no magic-256 NPOS_GUARD in a source-identifier copy site) reads
# every source of the parser and every compiler driver, and a directory or a file it cannot read FAILS BY NAME (6.7.18).
#
# THE DEFECT. `_cve05_guard_gate` (programs/checks/heap_audit.cyr) walked a hand-kept list of compiler
# sources and SKIPPED a path that did not exist, in silence. A file split or renamed under it (the 6.7.18
# frontend layout moved every one of its parse files, and split two of them) left a path that scanned
# nothing, and the row still read PASS. 6.7.18 made a missing path a failure naming it, and the PASS line
# count the files actually scanned. ⛔ 6.8.1: a file nobody had added to the list was still unread, in
# silence: src/main_x86_macho.cyr and 15 of the parser's 69 files. The scan lists the tree now. And a file it could
# not open still counted as scanned and clean ("not there" and "not read" were one answer): it fails by name.
#
# ROWS — the driver built from this tree, its `--cve05-row` mode run over a staged root holding copies
# of src/frontend/ and src/main*.cyr:
#   tree     the real files                                    -> PASS, counting every one of them
#   unread   src/frontend/parse/ moved away; no src/main*.cyr  -> FAIL, naming the directory
#   no read  parse/stmt.cyr and src/main_win.cyr at mode 000, a guard in each -> FAIL, naming both as unread
#            (a SKIP by name for root, who can read them)
#   planted  `NPOS_GUARD(S, 256)` appended to parse/types/type.cyr, to parse/stmt.cyr and
#            src/main_x86_macho.cyr (both unread through 6.8.0), and in a new src/main_zz.cyr
#                                                              -> FAIL, naming it
# RED before 6.8.1: the counts, the second `unread` row, and the last three planted ones.
# mutant: unlisted_dir_silent programs/checks/heap_audit.cyr _cve05_guard_gate "while (i < vec_len(unread)) {" => "while (i < 0) {" -> "  naming src/frontend/parse as unlisted"
# mutant: no_driver_silent programs/checks/heap_audit.cyr _cve05_guard_gate "if (vec_len(drivers) == 0) {" => "if (vec_len(drivers) < 0) {" -> "the row fails without a src/main*.cyr"
# mutant: one_driver programs/checks/heap_audit.cyr _cve05_guard_gate "str_from(\"main\")) == 1" => "str_from(\"main.\")) == 1" -> "naming src/main_x86_macho.cyr"
# mutant: unread_file_silent programs/checks/heap_audit.cyr _cve05_scan "if (buf == 0) { fail = fail + _cve05_red(\": the scan cannot read \", path); }" => "if (buf == 0) { _cve05_n = _cve05_n + 1; }" -> "  naming src/frontend/parse/stmt.cyr as unread"
#
# Exit 77 (named) when there is no compiler, or when the user is root and every row that ran is green. CHANGELOG [6.7.18] [6.8.1]
set -u

NAME=check_cve05_scan_names_missing
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $NAME — cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $NAME — no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}
strip_ansi() { sed 's/\x1b\[[0-9;]*m//g'; }

( cd "$ROOT" && "$CC" < programs/checks/main.cyr > "$T/drv" 2> "$T/drv.err" ) \
    || { echo "FAIL: $NAME — the check driver does not compile"; sed 's/^/    /' "$T/drv.err"; exit 1; }
chmod +x "$T/drv"
for f in src/frontend/parse/types/type.cyr src/frontend/parse/stmt.cyr src/main_x86_macho.cyr; do
    [ -f "$f" ] || { echo "FAIL: $NAME — a planted row edits $f, and it is gone"; exit 1; }
done

# stage <dir>: a root holding copies of src/frontend/ and the compiler forks
stage() { mkdir -p "$1/src" && cp -R "$ROOT/src/frontend" "$1/src/" && cp "$ROOT"/src/main*.cyr "$1/src/"; }
# row <dir> -> rc; output in <dir>.out (ANSI stripped)
row() { rc=0; ( cd "$1" && timeout 120 "$T/drv" --cve05-row ) > "$1.raw" 2>&1 || rc=$?; strip_ansi < "$1.raw" > "$1.out"; echo "$rc"; }

echo "row tree: the real files (copied — the row never runs in the tree)"
stage "$T/tree"
check "the row passes" 0 "$(row "$T/tree")"
want=$(find "$T/tree/src/frontend/parse" "$T/tree/src" -maxdepth 9 -name '*.cyr' \( -path '*/frontend/parse/*' -o -name 'main*.cyr' \) | sort -u | wc -l | tr -d ' ')
check "  and counts every file it scanned ($want)" "$want" "$(sed -n 's/.*mangle-path source file (\([0-9]*\) files scanned).*/\1/p' "$T/tree.out")"

echo "row unread: src/frontend/parse moved away; then no src/main*.cyr"
stage "$T/miss"
mv "$T/miss/src/frontend/parse" "$T/miss/src/frontend/parser"
check "the row fails" 1 "$(row "$T/miss")"
check "  naming src/frontend/parse as unlisted" yes \
    "$(grep -q 'the scan cannot list .*src/frontend/parse$' "$T/miss.out" && echo yes || echo no)"
stage "$T/nodrv"
rm -f "$T/nodrv"/src/main*.cyr
check "the row fails without a src/main*.cyr" 1 "$(row "$T/nodrv")"
check "  naming src" yes "$(grep -q 'the scan finds no main\*\.cyr in .*/src$' "$T/nodrv.out" && echo yes || echo no)"

SKIPS=0
if [ "$(id -u)" = 0 ]; then echo "  SKIP: row no read: the user is root, whom mode 000 does not stop"; SKIPS=1; else
    echo "row no read: src/frontend/parse/stmt.cyr and src/main_win.cyr at mode 000, NPOS_GUARD(S, 256) in each"
    stage "$T/shut"
    for f in src/frontend/parse/stmt.cyr src/main_win.cyr; do
        printf '\n# NPOS_GUARD(S, 256)\n' >> "$T/shut/$f"; chmod 000 "$T/shut/$f"
    done
    check "the row fails" 1 "$(row "$T/shut")"
    for f in src/frontend/parse/stmt.cyr src/main_win.cyr; do
        check "  naming $f as unread" yes "$(grep -q "the scan cannot read .*/$f\$" "$T/shut.out" && echo yes || echo no)"
    done
fi

for f in src/frontend/parse/types/type.cyr src/frontend/parse/stmt.cyr src/main_x86_macho.cyr src/main_zz.cyr; do
    echo "row planted: NPOS_GUARD(S, 256) appended to $f"
    rm -rf "$T/plant"; stage "$T/plant"
    printf '\n# NPOS_GUARD(S, 256)\n' >> "$T/plant/$f"
    check "the row fails" 1 "$(row "$T/plant")"
    check "  naming $f" yes "$(grep -q "NPOS_GUARD reappeared in .*/$f\$" "$T/plant.out" && echo yes || echo no)"
done

if [ "$fails" -gt 0 ]; then
    echo "FAIL: $NAME: $fails problem(s)"
    for r in tree miss nodrv shut plant; do [ -f "$T/$r.out" ] && { echo "  -- $r"; sed 's/^/     /' "$T/$r.out" | head -8; }; done
    exit 1
fi
if [ "$SKIPS" != 0 ]; then echo "SKIP: $NAME: a row could not run here (named above); the others are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME (the CVE-05 scan reads every source of the parser and every driver; a directory or a file it cannot read and a planted guard each fail by name)"
exit 0
