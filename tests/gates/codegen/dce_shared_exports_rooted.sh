#!/bin/sh
# dce_shared_exports_rooted.sh — 6.7.21. A `shared;` object's exports are dead-code ROOTS: CYRIUS_DCE=1 keeps
# every fn the object exports, and the `N unreachable fns` note does not count them.
#
# THE DEFECT. A host reaches an export through .dynsym (dlsym), never through the object's own call graph, and
# FIXUP's reachability pass rooted only the calls outside every fn and the address-taken fns. So every export
# read "unreachable": the note listed them (CYRIUS_DCE_VERBOSE=1: `dead: exported_one`), and CYRIUS_DCE=1
# NOP-filled them — a host that dlopen()ed the object and called exported_one(5) got garbage (a C host:
# 140177267147060) where the plain build returns 12. Now `_dce_so_roots` (x86/fixup.cyr) roots exactly what
# EMITELF_SHARED exports (`_fn_exported`: a fn with a body, its name not `_`-prefixed, not private). `shared;` is
# x86_64 ELF only (every other target refuses it by name), so the x86 FIXUP is the one that roots them.
#
# ROWS
#   E1  a cyrius host dlopen()s the object (lib/dynlib.cyr) and calls exported_one(5) + exported_two(): 42, with
#       CYRIUS_DCE=1 and without it (exported_one reaches the internal _helper, which stays live with it).
#   E2  the note, CYRIUS_DCE_VERBOSE=1, with the flag and without it: exactly 1 unreachable fn, `_unused` (an
#       internal fn nothing calls — the roots are the exports, not every fn); no export and no _helper listed.
#
# MUTATION PROOF (6.7.21): the parent's compiler (no `_dce_so_roots` call in _fx_dce) -> RED on E1 CYRIUS_DCE=1
# (the host gets 88) and E2 with the flag and without it (4 unreachable fns: _helper, _unused and both exports).
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=dce_shared_exports_rooted
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_COVERAGE CYRIUS_PIE CYRIUS_TARGET_WIN CYRIUS_MACHO
FAIL=0

cat > "$D/so.cyr" <<'EOF'
shared;
fn _helper(x): i64 { return x + 7; }
fn _unused(x): i64 { return x * 3; }
fn exported_one(x): i64 { return _helper(x); }
fn exported_two(): i64 { return 30; }
EOF
cat > "$D/host.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/mmap.cyr"
include "lib/dynlib.cyr"
include "lib/fnptr.cyr"
fn host_run(): i64 {
    alloc_init();
    if (dynlib_bootstrap_cpu_features() != 0) { return 210; }
    var h = dynlib_open("./x.so");
    if (h == 0) { return 211; }
    if (dynlib_init(h) != 0) { return 212; }
    var f1 = dynlib_sym(h, "exported_one");
    var f2 = dynlib_sym(h, "exported_two");
    if (f1 == 0 || f2 == 0) { return 213; }
    return fncall1(f1, 5) + fncall0(f2);
}
syscall(60, host_run());
EOF

hrc=0; (cd "$ROOT" && "$CC" < "$D/host.cyr" > "$D/host" 2> "$D/host.err") || hrc=$?
if [ "$hrc" -ne 0 ] || [ ! -s "$D/host" ]; then echo "FAIL: $G: the dlopen host did not build (rc $hrc)"; sed -n 1,3p "$D/host.err"; exit 1; fi
chmod +x "$D/host"

# row <label> <env assignment>: builds the object under it, runs E1 and E2.
row() {
    lab="$1"; shift
    src=0; env "$@" CYRIUS_DCE_VERBOSE=1 "$CC" < "$D/so.cyr" > "$D/x.so" 2> "$D/so.err" || src=$?
    if [ "$src" -ne 0 ] || [ ! -s "$D/x.so" ]; then echo "FAIL: $G [$lab]: the object did not build (rc $src)"; sed -n 1,3p "$D/so.err"; FAIL=1; return; fi
    x=0; (cd "$D" && timeout 30 ./host > /dev/null 2>&1) || x=$?
    if [ "$x" -ne 42 ]; then echo "FAIL: $G [E1 $lab]: the host's exported_one(5) + exported_two() = $x, want 42 (210-213 the loader)"; FAIL=1
    else echo "  ok [E1 $lab] the dlopen host calls both exports: 42"; fi
    n=$(sed -n 's/^note: \(.* bytes of dead code eliminated (\)*\([0-9][0-9]*\) unreachable fns.*/\2/p' "$D/so.err" | head -1)
    dl=$(sed -n 's/^  dead: //p' "$D/so.err" | tr '\n' ' ')
    if [ "${n:-0}" != 1 ] || [ "$dl" != "_unused " ]; then
        echo "FAIL: $G [E2 $lab]: the note counts ${n:-0} unreachable fns ($dl), want 1 (_unused)"; FAIL=1
    else echo "  ok [E2 $lab] the note lists only _unused dead"; fi
}
row "CYRIUS_DCE=1" CYRIUS_DCE=1
row "plain" CYRIUS_DCE=0

if [ "$FAIL" -ne 0 ]; then exit 1; fi
echo "PASS: $G"
exit 0
