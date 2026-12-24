#!/bin/sh
# tests/gates/memory/heap_kept_in_globals.sh — 6.8.3
#
# NO MODULE OF THE STANDARD LIBRARY KEEPS HEAP MEMORY IN A TOP-LEVEL VARIABLE WITHOUT A REVIEWED REASON.
#
# WHY. alloc_reset() gives the whole heap to the program again, and the reset of an alloc_push scope gives the scope's.
# A heap address a module keeps in a variable is, from then on, an address inside the program's own data. That was the
# cause of one defect after another, each found by its symptom: a user lookup that answered from the program's
# lines (6.8.1, pwd / grp / shadow), a kill of the wrong processes (6.8.1), regex, dynlib, the TLS caches, the
# environment; and until 6.8.3 display(int_as_display(n)) called an address the program had stored (lib/trait.cyr).
# What a module keeps lives in static storage (fl_allocator's words), in a mapping of its own (_io_keep, mmap_anon), or is
# made again. The few variables that do hold heap memory are listed below, each with the reason a reset does no harm.
#
# HOW. programs/dev/stdlib_inventory.cyr --kept reads every module but the folds, all targets' arms, and prints each
# place where the answer of an allocator, or of a fn that returns one, goes into a top-level variable.
#
# Rows:
#   kept       every place it prints is of a reviewed (file, variable). A new one is red: keep the memory somewhere a
#              reset does not touch, or review it here
#   stale      every reviewed row has a place. One that has none is red: delete it
#   reader     the reader followed at least 200 fns that answer heap memory (one that reads nothing prints no place)
#
# WHAT IT DOES NOT SEE. An address kept inside a block or a struct the variable points at (a list in a table). One that
# goes through a call it does not follow: a fn that keeps its own parameter (lib/io.cyr's _io_contain_refuse does so with
# _io_contain_link and _io_contain_root, beside the three below), a fn pointer, a fold's fn, a fn that returns two values
# (`var a, b = f();`: neither). One assigned in the header of a `for (..)`. One rounded by a `/` and a `*`, or by two
# shifts (by a mask it does). And it does not check a reason: that is the reader's.
#
# MUTATION (programs/dev/mutate.cyr runs these): each of trait.cyr's vtables back on the heap, by a flag and by a store;
# a reviewed row deleted; a reviewed place gone from its module; the reader blind to a returned local.
# mutant: int_vtable_back lib/trait.cyr int_as_display "    store64(&_int_display_vt, &_int_print);\n    store64(&_int_display_vt + 8, &_int_to_string);\n" => "    if (_int_display_vt[0] == 0) { _int_display_vt[0] = display_vtable(&_int_print, &_int_to_string); }\n" -> "kept: lib/trait.cyr"
# mutant: str_vtable_back lib/trait.cyr str_as_display "    store64(&_str_display_vt, &_str_print);\n    store64(&_str_display_vt + 8, &_str_to_string);\n" => "    store64(&_str_display_vt, display_vtable(&_str_print, &_str_to_string));\n" -> "kept: lib/trait.cyr"
# mutant: reviewed_row_deleted tests/gates/memory/heap_kept_in_globals.sh _reviewed "lib/audit_walk.cyr AW_DOC_ERROR_FILES as the first\n" => "" -> "kept: lib/audit_walk.cyr"
# mutant: reviewed_place_gone lib/chrono.cyr _chrono_init_mdays "_chrono_mdays = t;" => "_chrono_mdays = 1;" -> "stale: lib/chrono.cyr _chrono_mdays"
# mutant: returned_local_unseen programs/dev/stdlib_inventory.cyr _sk_follow "                _sk_put(o.heap, m.to, m.n);\n                more = 1;\n" => "" -> "stale: lib/audit_walk.cyr AW_FMT_FAIL_FILES"
# CHANGELOG [6.8.3]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=heap_kept_in_globals
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# `<file> <variable> <why a reset does no harm>`
_reviewed() {
    cat <<'EOF'
lib/audit_walk.cyr AW_FMT_FAIL_FILES each walk makes it anew before it reads it, and its caller prints it when the walk returns
lib/audit_walk.cyr AW_FMT_ERROR_FILES as the first
lib/audit_walk.cyr AW_LINT_ERROR_FILES as the first
lib/audit_walk.cyr AW_DOC_ERROR_FILES as the first
lib/chrono.cyr _chrono_mdays only compared with 0: nothing has read the table since 6.7.21
lib/io.cyr _io_contain_target the text of one refusal, set to 0 by the next contained write and printed when the refused one returns
lib/io.cyr _io_contain_req as _io_contain_target
lib/io.cyr _io_contain_dir as _io_contain_target
EOF
}
_reviewed > "$T/rows"

"$CC" < programs/dev/stdlib_inventory.cyr > "$T/inv" 2> "$T/err" || true
[ -s "$T/inv" ] || { echo "FAIL: $G: programs/dev/stdlib_inventory.cyr does not build: $(grep -m1 '^error' "$T/err" || true)"; exit 1; }
chmod +x "$T/inv"
rc=0; "$T/inv" --kept --repo "$ROOT" > "$T/out" 2> "$T/err" || rc=$?
[ "$rc" = 0 ] || bad "reader: stdlib_inventory --kept exits $rc: $(head -1 "$T/err")"

# ── reader ───────────────────────────────────────────────────────────────────────────────────
NF=$(sed -n 's/^stdlib_inventory: \([0-9]*\) fns answer heap memory, .*/\1/p' "$T/out")
if [ "${NF:-0}" -ge 200 ]; then ok "reader: $NF fns that answer heap memory were followed"
else bad "reader: it followed ${NF:-no} fns that answer heap memory, floor 200"; fi

# ── kept ─────────────────────────────────────────────────────────────────────────────────────
# a place is `<file>:<line> <fn>: <variable>`
{ grep '^lib/' "$T/out" || true; } > "$T/places"
r0=$GATE_FAILS
while read -r at fn var; do
    f=${at%%:*}
    [ -n "$(awk -v f="$f" -v v="$var" '$1 == f && $2 == v' "$T/rows")" ] \
        || bad "kept: $at $fn puts heap memory in $var: after alloc_reset() it is the program's data. Keep it in static storage or in a mapping (_io_keep), or review it in $G.sh"
done < "$T/places"
[ "$GATE_FAILS" = "$r0" ] && ok "kept: $(wc -l < "$T/places" | tr -d ' ') places, each of a reviewed variable"

# ── stale ────────────────────────────────────────────────────────────────────────────────────
r0=$GATE_FAILS
while read -r f var why; do
    [ -n "$why" ] || bad "stale: the row for $f $var gives no reason"
    [ -n "$(awk -v f="$f:" -v v="$var" 'index($1, f) == 1 && $3 == v' "$T/places")" ] \
        || bad "stale: $f $var: no heap memory goes there any more: delete the row"
done < "$T/rows"
[ "$GATE_FAILS" = "$r0" ] && ok "stale: each of the $(wc -l < "$T/rows" | tr -d ' ') reviewed variables has a place"

if [ "$GATE_FAILS" = 0 ]; then echo "PASS: $G ($GATE_ROWS rows)"; exit 0; fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
