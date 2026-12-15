#!/bin/sh
# Gate: the plain vec / map setters keep their capacity-cap exit, by name (6.7.21's a6), and a builder's
# plain append ends where its recorded Allocator refuses the grow (6.7.21's a3).
#
# WHY. One element past VEC_CAP_MAX, vec_push_a ended the process ("vec: capacity overflow")
# although it returned -1 when its Allocator refused the growth, and bayan's JSON parser pushes
# every array element through it — so a peer's document could end the reader (pramana, bodh;
# issues/archived/2026-11-11-vec-keeps-outgrown-buffer-and-aborts.md). The map's identical cap
# (MAP_CAP_MAX) ended the process the same way from map_set_a / map_u64_set_a. 6.7.21's agent
# default a6: the allocator-taking forms return -1 with the container unchanged (rows in
# tests/tcyr/stdlib/vec_capacity_refused.tcyr), and the plain vec_push / map_set / map_u64_set
# KEEP their exit. The plain forms now learn the refusal from the _a form's -1, so each must
# tell the cap from a refused allocation itself — this gate pins that each still names the right
# one, which a .tcyr cannot observe (the process ends). CHANGELOG [6.7.21]
#
# ROWS (x86_64 Linux; the abort paths are target-independent source)
#   1. vec_push one past VEC_CAP_MAX (lowered to 64): exit 1, stderr "vec: capacity overflow",
#      nothing after the push runs.
#   2. vec_push whose growth an alloc_push(test_allocator()) scope refuses: exit 1, stderr
#      "vec: alloc failed".
#   3. map_set past MAP_CAP_MAX (lowered to 16; the 13th key needs a 32-slot table): exit 1,
#      "map: capacity overflow".
#   4. map_set whose doubling the scope refuses: exit 1, "map: alloc failed".
#   5. map_u64_set past MAP_CAP_MAX: exit 1, "map_u64: capacity overflow".
#   6. map_u64_set whose doubling the scope refuses RETURNS -1 (exit 0, "rc=-1") — the plain u64
#      setter never ended the process on a refused allocation, and still does not.
#   7. str_builder_add_cstr on a builder made in a full fixed arena: exit 1, "str_builder: alloc
#      failed" — the plain appenders grow through the builder's recorded Allocator (6.7.21's a3);
#      they grew through default_alloc() and the builder spilled to the global heap.
#   8 - 11. str_builder_putc / _add_byte / _add_json_str / _add_json_cstr, the same builder: exit 1,
#      "str_builder: alloc failed" — since 6.7.21 each is a wrapper over its `_a` form (-1 on a
#      refused grow) and must still end the process there, never append past the buffer.
#
# MUTATION LEDGER (6.7.21, scratch lib/ copies)
#   * vec_push's VEC_CAP_MAX branch removed          -> row 1 FAIL ("vec: alloc failed")
#   * map_set's _map_cap_refused branch removed      -> row 3 FAIL ("map: alloc failed")
#   * map_u64_set's capacity exit removed            -> row 5 FAIL (exit 0, "rc=-1")
#   * _map_cap_refused answering 1 always            -> rows 4 and 6 FAIL
#   The 6.7.20 lib/ passes rows 1 - 6: the plain forms' exits are unchanged by design.
#   * the 6.7.20 lib/str.cyr (every grow on default_alloc()) -> rows 7 - 11 FAIL (exit 0, " returned": it spilled)
#   * str_builder_putc's wrapper ignoring putc_a's -1 -> row 8 FAIL (exit 0, " returned")
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: capacity_cap_exits: build/cycc missing"; exit 1; }
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) : ;;
    *) echo "SKIP: capacity_cap_exits: x86_64 Linux only"; exit 77 ;;
esac
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: capacity_cap_exits: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "FAIL: capacity_cap_exits: $*"; FAIL=1; }

# row <n> <want_rc> <want_stdout> <want_stderr>: compile $W/p<n>.cyr, run it, compare.
row() {
    n=$1
    if ! "$CC" < "$W/p$n.cyr" > "$W/p$n" 2> "$W/p$n.cerr"; then
        fail "row $n: the probe did not compile: $(grep -v '^note' "$W/p$n.cerr" | head -2)"
        return
    fi
    [ -s "$W/p$n" ] || { fail "row $n: the compiler wrote no binary"; return; }
    chmod +x "$W/p$n"
    rc=0
    timeout 20 "$W/p$n" > "$W/p$n.out" 2> "$W/p$n.err" || rc=$?
    got_out=$(cat "$W/p$n.out")
    got_err=$(cat "$W/p$n.err")
    if [ "$rc" != "$2" ] || [ "$got_out" != "$3" ] || [ "$got_err" != "$4" ]; then
        fail "row $n: want exit $2, stdout '$3', stderr '$4'; got exit $rc, stdout '$got_out', stderr '$got_err'"
    fi
}

cat > "$W/p1.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/vec.cyr"
alloc_init();
VEC_CAP_MAX = 64;
var v = vec_new();
var i = 0;
while (i < 64) { vec_push(v, i); i = i + 1; }
syscall(1, 1, "full", 4);
vec_push(v, 64);
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 1 1 "full" "vec: capacity overflow"

cat > "$W/p2.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/vec.cyr"
alloc_init();
var v = vec_new();
var i = 0;
while (i < 16) { vec_push(v, i); i = i + 1; }
var t = test_allocator();
test_allocator_fail_after(t, 0);
alloc_push(t);
syscall(1, 1, "full", 4);
vec_push(v, 16);
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 2 1 "full" "vec: alloc failed"

cat > "$W/p3.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/hashmap.cyr"
alloc_init();
MAP_CAP_MAX = 16;
var c = map_new();
var keys = "k0\0k1\0k2\0k3\0k4\0k5\0k6\0k7\0k8\0k9\0kA\0kB\0kC\0";
var i = 0;
while (i < 12) { map_set(c, keys + i * 3, i); i = i + 1; }
syscall(1, 1, "twelve", 6);
map_set(c, keys + 36, 12);
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 3 1 "twelve" "map: capacity overflow"

cat > "$W/p4.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/hashmap.cyr"
alloc_init();
var c = map_new();
var keys = "k0\0k1\0k2\0k3\0k4\0k5\0k6\0k7\0k8\0k9\0kA\0kB\0kC\0";
var i = 0;
while (i < 12) { map_set(c, keys + i * 3, i); i = i + 1; }
var t = test_allocator();
test_allocator_fail_after(t, 0);
alloc_push(t);
syscall(1, 1, "twelve", 6);
map_set(c, keys + 36, 12);
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 4 1 "twelve" "map: alloc failed"

cat > "$W/p5.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/hashmap.cyr"
alloc_init();
MAP_CAP_MAX = 16;
var m = map_u64_new();
var i = 1;
while (i <= 12) { map_u64_set(m, i * 1000, i); i = i + 1; }
syscall(1, 1, "twelve", 6);
map_u64_set(m, 13000, 13);
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 5 1 "twelve" "map_u64: capacity overflow"

cat > "$W/p6.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/hashmap.cyr"
alloc_init();
var m = map_u64_new();
var i = 1;
while (i <= 12) { map_u64_set(m, i * 1000, i); i = i + 1; }
var t = test_allocator();
test_allocator_fail_after(t, 0);
alloc_push(t);
var rc = map_u64_set(m, 13000, 13);
alloc_pop();
if (rc == 0 - 1) { syscall(1, 1, "rc=-1", 5); }
syscall(60, 0);
CYR
row 6 0 "rc=-1" ""

cat > "$W/p7.cyr" <<'CYR'
include "lib/alloc.cyr"
include "lib/str.cyr"
alloc_init();
var ar = arena_allocator(128);
var sb = str_builder_new_a(ar);
str_builder_add_cstr(sb, "0123456789012345678901234567890123456789012345678901234567890123");
syscall(1, 1, "inline", 6);
str_builder_add_cstr(sb, "!");
syscall(1, 1, " returned", 9);
syscall(60, 0);
CYR
row 7 1 "inline" "str_builder: alloc failed"

# rows 8 - 11: the four plain appenders that became wrappers over their `_a` forms in 6.7.21.
n=8
for call in 'str_builder_putc(sb, 33)' 'str_builder_add_byte(sb, 33)' \
  'str_builder_add_json_str(sb, str_from("!"))' 'str_builder_add_json_cstr(sb, "!")'; do
    sed "s/str_builder_add_cstr(sb, \"!\");/$call;/" "$W/p7.cyr" > "$W/p$n.cyr"
    grep -q "$call" "$W/p$n.cyr" || fail "row $n: the probe does not call $call"
    row $n 1 "inline" "str_builder: alloc failed"
    n=$((n + 1))
done

[ "$FAIL" -eq 0 ] || exit 1
echo "PASS: capacity_cap_exits (11 rows: vec_push, map_set and map_u64_set name the cap past VEC_CAP_MAX / MAP_CAP_MAX and the refused allocation otherwise; map_u64_set still returns -1 on a refused allocation; a full fixed-arena builder's plain appenders (add_cstr, putc, add_byte, add_json_str, add_json_cstr) end with 'str_builder: alloc failed')"
exit 0
