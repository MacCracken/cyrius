#!/bin/sh
# reset_files_pass_poison.sh - 6.8.5. Every test and every fuzz harness that calls alloc_reset() passes in poison mode.
#
# WHY. Poison mode finds memory that is kept across alloc_reset() only in a program that resets (poison_never_reissues.sh),
# and no gate built one of the test files so: `cyrius fuzz --poison` runs fuzz/ alone, where two harnesses reset. The
# files are found by a search, so a new test that resets is run here from its first day.
#
# ROWS
#   floor   the search finds at least FLOOR test files and FLOOR_FUZZ harnesses. It reads code: no comment, no string,
#           and a file under tests/fixtures/ counts for each test that includes it
#   files   each, built with CYRIUS_POISON=1, exits 0. A test that fails here and passes without the flag keeps an
#           address across a reset, or says itself that one comes back: then it needs an arm for the mode
#           (`#ifdef CYRIUS_POISON`, and poison_queue_set(0) for a row about fl_free)
# mutant: fold_keeps_heap lib/patra.cyr _pt_keep "    return fl_alloc(n);" => "    return alloc(n);" -> "files: tests/tcyr/crossos/folds_outlive_alloc_reset.tcyr"
# mutant: module_keeps_heap lib/io.cyr _io_keep "    return _mmap_anon_upto(n, ALLOC_MAX);" => "    return _alloc_unscoped(n);" -> "files: fuzz/keep_across_reset.fcyr"
# mutant: search_finds_nothing tests/gates/memory/reset_files_pass_poison.sh _resets "alloc_reset()" => "alloc_resets()" -> "floor: "
# CHANGELOG [6.8.5]
set -u
G=reset_files_pass_poison
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
FLOOR=32          # 6.8.5: the 29 that reset at its open, poison_no_second_owner, sandhi_reset_with_a_thread, poison_arena_in_a_scope
FLOOR_FUZZ=3      # bayan_json, chrono_tz, keep_across_reset
SECS=${RESET_FILE_SECS:-120}
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true

# 0 when the file calls it: what is in a string or behind a '#' is not a call. (grep reads to the end: a `grep -q` stops
# at the first line, and under `pipefail` the sed it leaves behind makes the answer no.)
_resets() {
    sed 's/\\.//g; s/"[^"]*"//g; s/#.*$//' "$1" | grep '\(^\|[^A-Za-z0-9_]\)alloc_reset()' > /dev/null
}

find tests/fixtures -name '*.cyr' | sort > "$T/fix.all"
: > "$T/fix"
while read -r f; do if _resets "$f"; then echo "$f" >> "$T/fix"; fi; done < "$T/fix.all"
{ find tests/tcyr -name '*.tcyr'; find fuzz -name '*.fcyr'; } | sort > "$T/all"
: > "$T/files"
while read -r f; do
    if _resets "$f"; then echo "$f" >> "$T/files"; continue; fi
    while read -r x; do
        if grep -q "^include \"$x\"" "$f"; then echo "$f" >> "$T/files"; break; fi
    done < "$T/fix"
done < "$T/all"
NT=$(grep -c '^tests/' "$T/files" || true)
NF=$(grep -c '^fuzz/' "$T/files" || true)
if [ "$NT" -ge "$FLOOR" ] && [ "$NF" -ge "$FLOOR_FUZZ" ]; then ok "floor: $NT test files and $NF harnesses call alloc_reset()"
else bad "floor: the search finds $NT test files and $NF harnesses that call alloc_reset() (floors $FLOOR and $FLOOR_FUZZ)"; fi

# Each runs in a directory of its own: some write files where they stand.
r0=$GATE_FAILS
while read -r f; do
    d="$T/run"; rm -rf "$d"; mkdir -p "$d/tmp"
    ln -s "$ROOT/lib" "$d/lib"; ln -s "$ROOT/tests" "$d/tests"; ln -s "$ROOT/fuzz" "$d/fuzz"
    if ! CYRIUS_POISON=1 "$CC" < "$f" > "$d/p" 2> "$d/err" || [ ! -s "$d/p" ]; then
        bad "files: $f does not build with CYRIUS_POISON=1: $(grep -a -m1 '^error' "$d/err")"; continue
    fi
    chmod +x "$d/p"
    rc=0; ( cd "$d" && TMPDIR="$d/tmp" timeout "$SECS" ./p ) > "$d/out" 2>&1 < /dev/null || rc=$?
    [ "$rc" = 0 ] || bad "files: $f in poison mode: exit $rc: $(grep -a -m2 'FAIL\|^poison:' "$d/out" | tr '\n' '|' | cut -c1-300)"
done < "$T/files"
if [ "$GATE_FAILS" = "$r0" ]; then ok "files: all $((NT + NF)) pass in poison mode"; fi

if [ "$GATE_FAILS" = 0 ]; then echo "PASS: $G ($NT test files, $NF harnesses)"; exit 0; fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
