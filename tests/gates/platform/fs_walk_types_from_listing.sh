#!/bin/sh
# fs_walk_types_from_listing.sh — 6.7.22 (the stdlib pass's P3). A tree walk takes each entry's type
# from the directory listing: it stats nothing and reads no link, and returns the same list.
#
# ⛔ WHY. The lister read getdents' d_type and dropped it, and the walker then asked the filesystem:
# dir_walk("tests") was 4,126 stats and 143 readlinks over 1,920 files in 144 directories, and 279
# bytes of heap per file. `cyrius test`, the check driver and the audit walk with it.
#
# AXES
#   A1  dir_walk("tests") returns as many paths as find(1) counts non-directories (floor 1,500).
#   A2  the same walk under `qemu-x86_64 -strace` makes 0 stat-family and 0 readlink calls, and at
#       least two getdents64 per directory (so the trace was read). No qemu-x86_64: a named SKIP.
#   A3  its heap is at most 200 bytes per path (135 measured; 279 before).
#   B   tests/tcyr/crossos/fs_walk_types.tcyr on cxvm (no runner executes a crossos file there):
#       every walk against the 6.7.21 rule, over links, a loop and a dangling link.
#   M   ANTI-VACUOUS, built in, each a copy of lib/ with one edit that must change lib/fs.cyr:
#         M1 the listing answers DT_UNKNOWN for every entry: the SAME list, byte for byte, and at
#            least one stat per path — the fallback works, and A2's count can see a stat
#         M2 an unknown link answers DT_DIR          -> the .tcyr is RED
#         M3 the walker descends links, not directories -> the .tcyr is RED
#       Measured 2026-12-18 (x86_64 Linux).
#
# Nothing is written inside the tree. Exit 77 = an axis could not run. CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=fs_walk_types_from_listing
[ -x "$CC" ] || { echo "SKIP: $G — $CC missing"; exit 77; }
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (the hosts run the .tcyr itself)"; exit 77; fi
T="$ROOT/tests/tcyr/crossos/fs_walk_types.tcyr"
[ -f "$T" ] || { echo "FAIL: $G — $T is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0; skips=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# The walk: every path on stdout, "<paths> <heap bytes>" on stderr.
cat > "$D/p.cyr" <<'EOF'
include "lib/fs.cyr"
fn go(): i64 {
    alloc_init();
    var r = vec_new();
    var b = alloc_used();
    dir_walk(str_from("tests"), r);
    var used = alloc_used() - b;
    for (var i = 0; i < vec_len(r); i = i + 1) { str_println(vec_get(r, i)); }
    fmt_int_fd(2, vec_len(r));
    syscall(SYS_WRITE, 2, " ", 1);
    fmt_int_fd(2, used);
    syscall(SYS_WRITE, 2, "\n", 1);
    return 0;
}
var rc = go();
syscall(SYS_EXIT, rc);
EOF
# Build $2 in directory $1 (whose lib/ it includes) with compiler $3 into $4.
build() { ( cd "$1" && "$3" < "$2" > "$4" 2> "$4.err" ) && [ -s "$4" ] && chmod +x "$4"; }
# "<stat-family + readlink calls> <getdents64 calls>" of binary $1's walk.
calls() {
    qemu-x86_64 -strace "$1" 2> "$D/tr" > /dev/null
    awk '/ (stat|lstat|fstatat|newfstatat|statx|readlink|readlinkat)\(/ { s++ } / getdents64\(/ { g++ }
         END { print s + 0, g + 0 }' "$D/tr"
}

nfind=$(find tests ! -type d | wc -l | tr -d ' ')
ndir=$(find tests -type d | wc -l | tr -d ' ')
paths=0
if build "$ROOT" "$D/p.cyr" "$CC" "$D/p" && "$D/p" > "$D/list" 2> "$D/tot"; then
    read -r paths heap < "$D/tot"
    if [ "$paths" = "$nfind" ] && [ "$paths" -ge 1500 ]; then ok "A1 dir_walk(tests): $paths paths, as find counts"
    else bad "A1 dir_walk(tests) returned $paths paths; find counts $nfind (floor 1500)"; fi
    if [ "$heap" -le $((paths * 200)) ]; then ok "A3 heap: $heap bytes, $((heap / (paths + 1))) per path (ceiling 200)"
    else bad "A3 heap: $heap bytes over $paths paths, above 200 per path"; fi
else bad "A1 the walk probe does not build or run: $(head -2 "$D/p.err" | tr '\n' ' ')"; fi

mkdir "$D/m1" && cp -R lib "$D/m1/lib"
sed '/^fn _fs_list(/,/^}/s/var dtype = load8(buf + pos + 18);/var dtype = 0;/' lib/fs.cyr > "$D/m1/lib/fs.cyr"
if cmp -s lib/fs.cyr "$D/m1/lib/fs.cyr"; then bad "M1: the edit changed nothing in lib/fs.cyr — the mutation has drifted"
elif build "$D/m1" "$D/p.cyr" "$CC" "$D/p1" && "$D/p1" > "$D/list1" 2> /dev/null; then
    if cmp -s "$D/list" "$D/list1"; then ok "M1 with no type recorded the walk returns the same list"
    else bad "M1: with no type recorded the walk returns another list"; fi
else bad "M1: the mutant does not build or run"; fi

if command -v qemu-x86_64 > /dev/null 2>&1; then
    set -- $(calls "$D/p")
    if [ "$1" = 0 ] && [ "$2" -ge $((ndir * 2)) ]; then ok "A2 the walk: 0 stat / readlink calls, $2 getdents64 over $ndir directories"
    else bad "A2 the walk made $1 stat / readlink call(s) (want 0) and $2 getdents64 (want >= $((ndir * 2)))"; fi
    if [ -s "$D/p1" ]; then
        set -- $(calls "$D/p1")
        if [ "$1" -ge "$paths" ]; then ok "M1 and the trace counts its $1 stat / readlink calls"
        else bad "M1: the trace counted $1 stat / readlink calls where every entry is asked — A2's count is blind"; fi
    fi
else echo "  SKIP: A2, M1's count — qemu-x86_64 not found"; skips=1; fi

tally() { awk '/ passed, [0-9]+ failed/ { r = $1 " " $3 } END { print (r == "" ? "none x" : r) }' "$1"; }
if "$CC" < src/main_cx.cyr > "$D/ccx" 2> "$D/ccx.err" && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> "$D/cxvm.err" \
   && chmod +x "$D/ccx" "$D/cxvm" && build "$ROOT" "$T" "$D/ccx" "$D/t.cyx"; then
    rc=0; ( cd "$D" && timeout 120 ./cxvm < t.cyx > c.out 2>&1 ) || rc=$?
    set -- $(tally "$D/c.out")
    if [ "$rc" = 0 ] && [ "$2" = 0 ] && [ "$1" -ge 40 ]; then ok "B cxvm: $1 passed, 0 failed"
    else bad "B cxvm: exit $rc, $* (want >= 40 passed, 0 failed): $(grep -m3 FAIL "$D/c.out" | tr '\n' ' ')"; fi
else bad "B cxvm: cycc_cx, cxvm or the row does not build: $(cat "$D"/*.err | grep -m2 '^error' | tr '\n' ' ')"; fi

mutant() {  # $1 name, $2 the sed edit of lib/fs.cyr
    rm -rf "$D/m" && mkdir "$D/m" && cp -R lib "$D/m/lib"
    sed "$2" lib/fs.cyr > "$D/m/lib/fs.cyr"
    if cmp -s lib/fs.cyr "$D/m/lib/fs.cyr"; then bad "$1: the edit changed nothing in lib/fs.cyr — the mutation has drifted"; return; fi
    if ! build "$D/m" "$T" "$CC" "$D/mt"; then bad "$1: the mutant does not build"; return; fi
    rm -rf "$D/w" && mkdir "$D/w"
    ( cd "$D/w" && timeout 60 ../mt > ../mt.out 2>&1 ) || true
    set -- "$1" $(tally "$D/mt.out")
    if [ "$3" != 0 ] && [ "$3" != x ]; then ok "$1 is RED ($3 failed)"
    else bad "$1: $2 passed, $3 failed — the row does not hold what it claims"; fi
}
mutant "M2 an unknown link answers DT_DIR" 's/{ type = DT_LNK; }/{ type = DT_DIR; }/'
mutant "M3 the walker descends links, not directories" 's/if (vec_get(types, wi) == DT_DIR) {/if (vec_get(types, wi) == DT_LNK) {/'

if [ "$fails" != 0 ]; then echo "FAIL: $G — $fails row(s)"; exit 1; fi
if [ "$skips" != 0 ]; then echo "SKIP: $G — the syscall count could not run; every other row passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G"
