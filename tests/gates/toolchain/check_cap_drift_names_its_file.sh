#!/bin/sh
# Gate: the check driver's cap-drift row names the file that lost an inline cap, and its PASS line states
# the caps' sizes (6.7.20).
#
# THE DEFECT. `_verify_inline` (programs/checks/heap_audit.cyr) printed "missing from lex.cyr" for every
# inline cap, and the input_buf row reads src/main.cyr: a lost `_SRC_CAP - bl` bound was reported in a file
# that never held it. Its PASS line still said "input_buf (1MB) + tok_names (512KB)", sizes from before
# v6.5.39 / v6.5.40 (24 MB and 8 MB). Each call now passes the file its buffer holds.
#
# ROWS — the driver built from this tree, its `--cap-drift-row` mode run over a staged root holding copies
# of src/main.cyr, src/common/util.cyr and src/frontend/lex/lex.cyr:
#   tree  the real files                                  -> PASS, "preprocess_out (64 MiB) + tok_names (8MB)"
#   util  util.cyr's `_SRC_CAP` another number (6.8.9; main.cyr's read bound before, which is gone) -> FAIL, naming
#         src/common/util.cyr
#   lex   lex.cyr's `spos >= 2097152` caps moved by one    -> FAIL, naming src/frontend/lex/lex.cyr
# MUTATION (measured, a scratch copy of the tree): `_verify_inline` back to its fixed "missing from
# lex.cyr" -> RED on rows util (main then) and lex; the PASS line back to "(1MB) ... (512KB)" -> RED on row tree.
#
# Exit 77 (named) when there is no compiler. CHANGELOG [6.7.20]
set -u

NAME=check_cap_drift_names_its_file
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
# The rows respell a cap the row reads; each spelling must be in the tree, or the row proves nothing.
grep -q '^var _SRC_CAP = 67108864;' "$ROOT/src/common/util.cyr" \
    || { echo "FAIL: $NAME — src/common/util.cyr no longer spells \`var _SRC_CAP = 67108864;\` (row util edits it)"; exit 1; }
[ "$(grep -c 'if (spos >= 2097152)' "$ROOT/src/frontend/lex/lex.cyr" || true)" -ge 1 ] \
    || { echo "FAIL: $NAME — src/frontend/lex/lex.cyr no longer spells \`if (spos >= 2097152)\` (row lex edits it)"; exit 1; }

# stage <dir>: a root holding copies of the three files the row reads
stage() { mkdir -p "$1/src/frontend/lex" "$1/src/common" && cp "$ROOT/src/main.cyr" "$1/src/" && cp "$ROOT/src/common/util.cyr" "$1/src/common/" && cp "$ROOT/src/frontend/lex/lex.cyr" "$1/src/frontend/lex/"; }
# row <dir> -> rc; output in <dir>.out (ANSI stripped)
row() { rc=0; ( cd "$1" && timeout 120 "$T/drv" --cap-drift-row ) > "$1.raw" 2>&1 || rc=$?; strip_ansi < "$1.raw" > "$1.out"; echo "$rc"; }

echo "row tree: the real files (copied — the row never runs in the tree)"
stage "$T/tree"
check "the row passes" 0 "$(row "$T/tree")"
check "  and states the caps' sizes" yes \
    "$(grep -q 'cap-drift — preprocess_out (64 MiB) + tok_names (8MB) + str_data (2MB) all in sync' "$T/tree.out" && echo yes || echo no)"

echo "row util: src/common/util.cyr's \`_SRC_CAP\` another number"
stage "$T/util"
sed 's/^var _SRC_CAP = 67108864;/var _SRC_CAP = 67108865;/' "$ROOT/src/common/util.cyr" > "$T/util/src/common/util.cyr"
check "the row fails" 1 "$(row "$T/util")"
check "  naming src/common/util.cyr" yes \
    "$(grep -q 'preprocess_out inline cap (var _SRC_CAP = 67108864;) missing from src/common/util.cyr$' "$T/util.out" && echo yes || echo no)"

echo "row lex: src/frontend/lex/lex.cyr's \`spos >= 2097152\` caps moved by one"
stage "$T/lex"
sed 's/if (spos >= 2097152)/if (spos >= 2097153)/g' "$ROOT/src/frontend/lex/lex.cyr" > "$T/lex/src/frontend/lex/lex.cyr"
check "the row fails" 1 "$(row "$T/lex")"
check "  naming src/frontend/lex/lex.cyr" yes \
    "$(grep -q 'str_data inline cap (>= 2097152) missing from src/frontend/lex/lex.cyr$' "$T/lex.out" && echo yes || echo no)"

if [ "$fails" -gt 0 ]; then
    echo "FAIL: $NAME: $fails problem(s)"
    for r in tree util lex; do [ -f "$T/$r.out" ] && { echo "  -- $r"; sed 's/^/     /' "$T/$r.out" | head -8; }; done
    exit 1
fi
echo "PASS: $NAME (the cap-drift row names the file a lost inline cap was read from, and the caps' sizes)"
exit 0
