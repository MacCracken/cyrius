#!/bin/sh
# Gate: a crash-safe replace whose flush FAILS keeps the old file and says so; one whose flush is
# REFUSED, because the filesystem has none, still writes (6.7.22's a12, the user, 2026-12-18).
#
# THE BUG. lib/io.cyr `file_write_atomic` (under file_replace_atomic, _io_replace_atomic_in, cyrfmt
# --write, cyrsign, cyrius-init, ...) and cbt/core.cyr `_aw_commit` (cyrius.lock, the vendored
# lib/<dep>.cyr, distlib's bundle) called `xfsync(fd);` and dropped its answer. A flush that failed
# EIO, whose bytes may not be on the disk, was renamed over the good file, and the call answered 0.
#
# THE FIX. Both ask `_io_flush` (lib/io.cyr): 0 flushed, 1 refused (-EINVAL, -ENOTSUP, -ENOSYS), a
# negative errno failed. A failure closes and unlinks the temp, keeps the file, and is the answer.
#
# WHERE THE ANSWERS COME FROM. tests/fixtures/fsync_fault.cyr runs the real program under ptrace and
# replaces the answer of its fsync: SCRIPTED, as no disk fails its flush on demand. Its log is
# the order of the program's flushes, renames and unlinks. Flushes the KERNEL answers with each errno
# (seccomp), and descriptors each host really refuses to flush, are the rows of
# tests/tcyr/crossos/atomic_write_flush_answer.tcyr, which the release gate runs on every host.
#
# AXES (x86_64 Linux; every tool is built from this tree; a throwaway HOME / CYRIUS_HOME)
#   1  file_write_atomic: flushed, failed (EIO), refused (EINVAL), interrupted once, interrupted for
#      ever. Each row reads the answer, the file's bytes, the temp left beside it and the log
#   2  cyrfmt --write (_io_replace_atomic_in): failed, refused
#   3  cyrius deps --lock (_aw_open_replace -> _aw_commit): failed, refused
#   4  cyrius distlib (_aw_open -> _aw_commit): failed, refused
#   5  STATIC: no flush in lib/, cbt/ or programs/ is a bare statement, its answer dropped. The one
#      exception is sigil's two shreds (an unlink follows, not a rename), and they are COUNTED: a third
#      bare flush in that file is RED. Self-tested
#   6  cyrius deps, the vendored copy of a named dep's module and of a modular sub-module: failed,
#      refused. The old copy was DELETED before the new one was written, so a failure left none
#   7  cyrius lib sync over an edited file whose lock row is the snapshot's: failed, refused. It dropped
#      the copy's answer, said "copied 1", exited 0 and locked the edited file's hash
#   8  cyrius deps, a stdlib leaf another one includes and a directory family's member: failed. Both
#      answers were dropped, so deps exited 0 and locked the stale file
#   9  the messages: a sub-module that could not be WRITTEN was reported "not found in dist/", and an
#      empty module failed with no line of its own
#
# Re-runnable: cyrius run programs/dev/mutate.cyr tests/gates/toolchain/flush_failure_keeps_file.sh
# mutant: lib_drops lib/io.cyr file_write_atomic "if (fr < 0) {" => "if (fr < 0 - 9999) {" -> "axis 1: the flush fails EIO"
# mutant: lib_bare lib/io.cyr file_write_atomic "var fr = _io_flush(fd);" => "var fr = 0;\n    xfsync(fd);" -> "axis 5: a flush whose answer is dropped"
# mutant: cli_drops cbt/core.cyr _aw_commit "if (_io_flush(fd) < 0) {" => "if (_io_flush(fd) < 0 - 9999) {" -> "axis 3: deps --lock, the flush fails EIO"
# mutant: refusal_fails lib/io.cyr _io_flush "if (_io_flush_refused(r) == 1) { return 1; }" => "" -> "axis 1: the flush is refused EINVAL"
# mutant: enosys_fails lib/io.cyr _io_flush_refused "r == 0 - 95 || r == 0 - 38" => "r == 0 - 95" -> "axis 4: distlib, the flush is refused ENOSYS"
# mutant: no_retry lib/io.cyr _io_flush "tries < 64" => "tries < 1" -> "axis 1: the flush is interrupted once"
# mutant: temp_left lib/io.cyr file_write_atomic "if (fr < 0) { file_close(fd); xunlink(tmp); return fr; }" => "if (fr < 0) { file_close(fd); return fr; }" -> "axis 1: the flush fails EIO"
# mutant: sigil_bare lib/sigil.cyr agnosys_shred_unlink "xfsync(fd);" => "xfsync(fd);\n    xfsync(fd);" -> "axis 5: lib/sigil.cyr's only bare flushes"
# mutant: dep_unlinks cbt/deps/named.cyr _process_named_deps "var cr2 = _dep_copy_file(src, wdst);" => "sys_unlink(wdst);\n                    var cr2 = _dep_copy_file(src, wdst);" -> "axis 6: deps, a named dep, the flush fails EIO"
# mutant: mod_unlinks cbt/deps/submodule.cyr _dep_pull_submodule "var cr = _dep_copy_file(src, wdst);" => "sys_unlink(wdst);\n    var cr = _dep_copy_file(src, wdst);" -> "axis 6: deps, a modular sub-module, the flush fails EIO"
# mutant: sync_drops cbt/commands/lib_sync.cyr cmd_lib_sync "if (werr > 0) {" => "if (werr > 9999) {" -> "axis 7: lib sync, the flush fails EIO"
# mutant: inc_drops cbt/deps/stdlib.cyr _dep_copy_stdlib_recursive "    return ibad;" => "    return 0;" -> "axis 8: deps, a leaf another leaf includes, the flush fails EIO"
# mutant: fam_drops cbt/deps/stdlib.cyr _dep_copy_stdlib_recursive "return ebad;" => "return 0;" -> "axis 8: deps, a family's member, the flush fails EIO"
# mutant: mod_blames cbt/deps/submodule.cyr _dep_pull_submodule "if (file_exists(src) == 1)" => "if (file_exists(src) == 7)" -> "axis 9: a sub-module whose copy failed"
# mutant: empty_mute cbt/deps/vendor.cyr _dep_copy_file "the file is empty" => "" -> "axis 9: an empty module is named"
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
. "$ROOT/tests/gates/gate.inc"
NAME=flush_failure_keeps_file
[ -x "$CC" ] || { echo "SKIP: $NAME: no compiler at $CC"; exit 77; }
[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || { echo "SKIP: $NAME: the fault fixture is x86_64 Linux"; exit 77; }
cd "$ROOT" || exit 2
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT

mkdir -p "$D/bin" "$D/home/.cyrius"
cat > "$D/w.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/args.cyr"
include "lib/io.cyr"
alloc_init();
args_init();
var r = file_write_atomic(argv(1), "new!", 4);
syscall(60, 0 - r);
CYR
build() {   # build <source> <name>
    "$CC" < "$1" > "$D/bin/$2" 2> "$D/build.err" && [ -s "$D/bin/$2" ] && chmod +x "$D/bin/$2" && return 0
    echo "FAIL: $NAME: $1 does not build:"; grep -m3 '^error' "$D/build.err" | sed 's/^/      /'; exit 1
}
build tests/fixtures/fsync_fault.cyr fault
build "$D/w.cyr" w
build programs/cyrfmt.cyr cyrfmt
build cbt/cyrius.cyr cyrius
build src/main_aarch64.cyr cycc_aarch64     # distlib's verify compiles for both
cp "$CC" "$D/bin/cycc" && chmod +x "$D/bin/cycc" && ln -s "$ROOT/lib" "$D/home/.cyrius/lib" \
    || { echo "FAIL: $NAME: cannot stage the toolchain"; exit 1; }

# fault <errno> <count> <program> [arg ...]: run it, rc in $rc, its output in $D/out, its log in $D/log
fault() {
    _e=$1; _c=$2; shift 2
    rc=0
    HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" "$D/bin/fault" "$_e" "$_c" "$D/log" "$@" > "$D/out" 2>&1 || rc=$?
}
log() { tr '\n' ',' < "$D/log"; }
# temps <dir>: how many temps of a replace are left in it
temps() { find "$1" -name '*.cyrtmp.*' | wc -l | tr -d ' '; }
row() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: expected [$2], got [$3]"; sed 's/^/      /' "$D/out" | head -3; fi; }

# ── axis 1: the library's writer ──
mkdir -p "$D/a1"
w() {       # w <errno> <count>: replace a file that holds "old" -> "<rc> <bytes> <temps> <log>"
    printf old > "$D/a1/good"
    fault "$1" "$2" "$D/bin/w" "$D/a1/good"
    W="$rc $(cat "$D/a1/good") $(temps "$D/a1") $(log)"
}
w 0 0;  row "axis 1: the flush answers 0: the new bytes, renamed after it" "0 new! 0 fsync 0,rename," "$W"
w 5 0;  row "axis 1: the flush fails EIO: -5, the old bytes, the temp unlinked and nothing renamed" "5 old 0 fsync 5,unlink," "$W"
w 22 0; row "axis 1: the flush is refused EINVAL: 0, the new bytes" "0 new! 0 fsync 22,rename," "$W"
w 4 1;  row "axis 1: the flush is interrupted once: asked again, 0, the new bytes" "0 new! 0 fsync 4,fsync 0,rename," "$W"
w 4 0
row "axis 1: the flush is interrupted for ever: 64 tries, then -4 and the old bytes" "4 old 0 64 unlink" \
    "$rc $(cat "$D/a1/good") $(temps "$D/a1") $(grep -c '^fsync 4$' "$D/log") $(grep -v '^fsync' "$D/log" | tr '\n' ' ' | sed 's/ $//')"

# ── axis 2: cyrfmt --write, the user's source ──
mkdir -p "$D/a2"
printf 'fn g(): i64 {\n        return 1;\n}\n' > "$D/src.orig"
"$D/bin/cyrfmt" "$D/src.orig" > "$D/src.want" 2> /dev/null || true
cmp -s "$D/src.orig" "$D/src.want" && bad "axis 2: the fixture is already formatted, so --write would not write"
fmtrow() {  # fmtrow <errno>: "<0 | fail> <old | new | neither> <temps> <renames>"
    cp "$D/src.orig" "$D/a2/x.cyr"
    ( cd "$D/a2" && fault "$1" 0 "$D/bin/cyrfmt" --write x.cyr; echo "$rc" > "$D/rc" )
    rc=$(cat "$D/rc"); F=0; [ "$rc" = 0 ] || F=fail
    B=neither; cmp -s "$D/a2/x.cyr" "$D/src.orig" && B=old; cmp -s "$D/a2/x.cyr" "$D/src.want" && B=new
    F="$F $B $(temps "$D/a2") $(grep -c rename "$D/log" || true)"
}
fmtrow 5;  row "axis 2: cyrfmt --write, the flush fails EIO: an error, the source as it was" "fail old 0 0" "$F"
fmtrow 95; row "axis 2: cyrfmt --write, the flush is refused ENOTSUP: the formatted source" "0 new 0 1" "$F"

# ── axis 3: cyrius deps --lock, cyrius.lock ──
mkdir -p "$D/a3/lib"
printf '[package]\nname = "lockp"\nversion = "0.1.0"\n' > "$D/a3/cyrius.cyml"
echo "fn m1(): i64 { return 1; }" > "$D/a3/lib/m1.cyr"
lock() { ( cd "$D/a3" && fault "$1" 0 "$D/bin/cyrius" deps --lock; echo "$rc" > "$D/rc" ); rc=$(cat "$D/rc"); F=0; [ "$rc" = 0 ] || F=fail; }
nlock() { grep -c '  lib/m[0-9]*\.cyr$' "$D/a3/cyrius.lock" 2> /dev/null || true; }
lock 0;  row "axis 3: deps --lock, the flush answers 0: one file locked" "0 1 0" "$F $(nlock) $(temps "$D/a3")"
cp "$D/a3/cyrius.lock" "$D/lock.orig" 2> /dev/null || true
echo "fn m2(): i64 { return 2; }" > "$D/a3/lib/m2.cyr"
lock 5
same=changed; cmp -s "$D/a3/cyrius.lock" "$D/lock.orig" && same=same
row "axis 3: deps --lock, the flush fails EIO: an error that names the lock, which is as it was" "fail same 0 1" \
    "$F $same $(temps "$D/a3") $(grep -c 'write failed: cyrius.lock (left as it was)' "$D/out")"
lock 22; row "axis 3: deps --lock, the flush is refused EINVAL: both files locked" "0 2 0" "$F $(nlock) $(temps "$D/a3")"

# ── axis 4: cyrius distlib, the committed bundle ──
mkdir -p "$D/a4/src"
printf '[package]\nname = "dlp"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/a.cyr"]\n' > "$D/a4/cyrius.cyml"
echo "fn dlp_f1(): i64 { return 1; }" > "$D/a4/src/a.cyr"
dl() { ( cd "$D/a4" && fault "$1" 0 "$D/bin/cyrius" distlib; echo "$rc" > "$D/rc" ); rc=$(cat "$D/rc"); F=0; [ "$rc" = 0 ] || F=fail; }
nfn() { grep -c '^fn dlp_f[0-9]*()' "$D/a4/dist/dlp.cyr" 2> /dev/null || true; }
dl 0;  row "axis 4: distlib, the flush answers 0: one fn bundled" "0 1 0" "$F $(nfn) $(temps "$D/a4")"
cp "$D/a4/dist/dlp.cyr" "$D/dl.orig" 2> /dev/null || true
echo "fn dlp_f2(): i64 { return 2; }" >> "$D/a4/src/a.cyr"
dl 5
same=changed; cmp -s "$D/a4/dist/dlp.cyr" "$D/dl.orig" && same=same
row "axis 4: distlib, the flush fails EIO: an error that says the write failed, the bundle as it was" "fail same 0 1" \
    "$F $same $(temps "$D/a4") $(grep -c 'write failed' "$D/out")"
dl 38; row "axis 4: distlib, the flush is refused ENOSYS: both fns bundled" "0 2 0" "$F $(nfn) $(temps "$D/a4")"

# ── axis 6: cyrius deps, a dependency's vendored copy ──
# A project whose lib/ and lock hold version 1 of each file; the dependency has moved to version 2.
# Only the FIRST flush is replaced, the copy's: a lock written after it would be written for real.
ver() {     # ver <n>: every source file at version <n>
    mkdir -p "$D/d1/dist" "$D/d2/dist/mod"
    echo "fn foo(): i64 { return $1; }" > "$D/d1/dist/foo.cyr"
    echo "fn m_core(): i64 { return $1; }" > "$D/d2/dist/mod/core.cyr"
}
ver 1; : > "$D/d2/dist/mod/core.deps"
printf '[package]\nname = "foo"\nversion = "0.1.0"\n' > "$D/d1/cyrius.cyml"
printf '[package]\nname = "mod"\nversion = "0.1.0"\n' > "$D/d2/cyrius.cyml"
proj() { mkdir -p "$D/$1"; printf '[package]\nname = "p"\nversion = "0.1.0"\n\n%s\n' "$2" > "$D/$1/cyrius.cyml"; }
proj p1 '[deps.foo]
path = "../d1"
modules = ["dist/foo.cyr"]'
proj p2 '[deps.mod]
path = "../d2"
modular = ["core"]'
# v <dir> <file> <errno> <verb ...>: run the verb -> "<0 | fail> <the file's version | none> <temps> <lock same | changed>"
v() {
    _d="$D/$1"; _f=$2; _n=$3; shift 3
    cp "$_d/cyrius.lock" "$D/lock.was" 2> /dev/null || : > "$D/lock.was"
    ( cd "$_d" && fault "$_n" 1 "$D/bin/cyrius" "$@"; echo "$rc" > "$D/rc" )
    rc=$(cat "$D/rc"); F=0; [ "$rc" = 0 ] || F=fail
    _b=$(sed -n 's/^fn [a-z_]*(): i64 { return \([0-9]*\); }$/\1/p' "$_d/$_f" 2> /dev/null); [ -n "$_b" ] || _b=none
    _l=changed; cmp -s "$_d/cyrius.lock" "$D/lock.was" && _l=same
    V="$F $_b $(temps "$_d") $_l"
}
v p1 lib/foo.cyr 0 deps;      row "axis 6: deps, a named dep, the flush answers 0: vendored and locked" "0 1 0 changed" "$V"
v p2 lib/mod_core.cyr 0 deps; row "axis 6: deps, a modular sub-module, the flush answers 0: vendored and locked" "0 1 0 changed" "$V"
ver 2
v p1 lib/foo.cyr 5 deps;      row "axis 6: deps, a named dep, the flush fails EIO: an error, the old copy and lock" "fail 1 0 same" "$V"
v p1 lib/foo.cyr 22 deps;     row "axis 6: deps, a named dep, the flush is refused EINVAL: the new copy" "0 2 0 changed" "$V"
v p2 lib/mod_core.cyr 5 deps; row "axis 6: deps, a modular sub-module, the flush fails EIO: an error, the old copy and lock" "fail 1 0 same" "$V"

# ── axis 7: cyrius lib sync ── (a snapshot of its own: 1 in the lock and the snapshot, 9 the edit in lib/)
V0=$(cat VERSION)
SNAP="$D/home/.cyrius/versions/$V0/lib"
mkdir -p "$SNAP/fam"
echo "fn sc(): i64 { return 1; }" > "$SNAP/syscalls.cyr"
echo "fn inner(): i64 { return 1; }" > "$SNAP/inner.cyr"
edited() { sed 's/return 1;/return 9;/' "$SNAP/$2" > "$D/$1/lib/$2"; }
proj p3 '[deps]
stdlib = ["inner"]'
v p3 lib/inner.cyr 0 lib sync; v p3 lib/inner.cyr 0 deps --lock
row "axis 7: lib sync, then deps --lock, the flushes answer 0: synced and locked" "0 1 0 changed" "$V"
edited p3 inner.cyr
v p3 lib/inner.cyr 5 lib sync
row "axis 7: lib sync, the flush fails EIO: an error that counts it, no success line, the old file and lock" "fail 9 0 same 1 0" \
    "$V $(grep -c 'lib sync: 1 of 1 file(s) could not be written' "$D/out") $(grep -c 'copied' "$D/out")"
v p3 lib/inner.cyr 22 lib sync; row "axis 7: lib sync, the flush is refused EINVAL: the snapshot's file, its row as it was" "0 1 0 same" "$V"

# ── axis 8: cyrius deps, the stdlib leaves reached through another one ──
printf 'include "lib/inner.cyr"\nfn outer(): i64 { return 1; }\n' > "$SNAP/outer.cyr"
echo "fn fam_a(): i64 { return 1; }" > "$SNAP/fam/a.cyr"
proj p4 "[package]"; printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["outer"]\n' "$V0" > "$D/p4/cyrius.cyml"
proj p5 "[package]"; printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["fam"]\n' "$V0" > "$D/p5/cyrius.cyml"
v p4 lib/inner.cyr 0 deps; W=$V; v p5 lib/fam/a.cyr 0 deps
row "axis 8: deps, both leaves, the flushes answer 0: vendored and locked" "0 1 0 changed, 0 1 0 changed" "$W, $V"
edited p4 inner.cyr; edited p5 fam/a.cyr
v p4 lib/inner.cyr 5 deps;  row "axis 8: deps, a leaf another leaf includes, the flush fails EIO: an error, the old file and lock" "fail 9 0 same" "$V"
v p5 lib/fam/a.cyr 5 deps;  row "axis 8: deps, a family's member, the flush fails EIO: an error, the old file and lock" "fail 9 0 same" "$V"

# ── axis 9: what a failed copy says ──
says() { grep -c "$1" "$D/out" || true; }
ver 3
v p2 lib/mod_core.cyr 5 deps
row "axis 9: a sub-module whose copy failed is not reported missing" "fail 1 0" "$F $(says 'mod:core could not be vendored') $(says 'not found in dist')"
rm -f "$D/d2/dist/mod/core.cyr"
v p2 lib/mod_core.cyr 0 deps
row "axis 9: a sub-module that is missing still is, the old copy kept" "fail 1 1" "$F $(says 'mod:core not found in dist') $_b"
: > "$D/d1/dist/foo.cyr"
v p1 lib/foo.cyr 0 deps
row "axis 9: an empty module is named, the old copy kept" "fail 1 2" "$F $(says 'the file is empty: .*dist/foo.cyr') $_b"

# ── axis 5: no flush is a bare statement ──
cat > "$D/bare.awk" <<'AWK'
{
    line = $0
    sub(/#.*/, "", line)
    while (match(line, /(^|[;{}])[ \t]*(xfsync|_io_flush|sys_fsync|sys_fdatasync|syscall\((SYS_FSYNC|SYS_FDATASYNC|74|75),)[^;]*;/)) {
        print FILE ":" FNR
        line = substr(line, RSTART + RLENGTH - 1)
    }
}
AWK
bare() { awk -v FILE="$2" -f "$D/bare.awk" "$1"; }
printf '    xfsync(fd);\n    if (x == 1) { sys_fsync(fd); }\n    syscall(74, fd);\n' > "$D/fx1"
printf '    var r = xfsync(fd);\n    # xfsync(fd);\n    return sys_fsync(fd);\n    if (xfsync(fd) < 0) { return 1; }\nfn sys_fdatasync(fd): i64 { return syscall(75, fd); }\n' > "$D/fx2"
row "axis 5: self-test: three dropped answers seen, no read one" "3 0" "$(bare "$D/fx1" x | wc -l | tr -d ' ') $(bare "$D/fx2" x | wc -l | tr -d ' ')"
find lib cbt programs -name '*.cyr' | LC_ALL=C sort > "$D/files"
nf=$(wc -l < "$D/files" | tr -d ' ')
: > "$D/bares"
while read -r f; do
    [ "$f" = lib/sigil.cyr ] && continue      # counted below
    bare "$f" "$f" >> "$D/bares"
done < "$D/files"
if [ "$nf" -lt 250 ]; then bad "axis 5: read $nf files (floor 250)"
elif [ -s "$D/bares" ]; then bad "axis 5: a flush whose answer is dropped (ask _io_flush): $(tr '\n' ' ' < "$D/bares")"
else ok "axis 5: no flush in $nf files of lib/, cbt/ and programs/ drops its answer"; fi
# best effort, then the file is unlinked. Counted, not located: a re-vendor moves the lines
row "axis 5: lib/sigil.cyr's only bare flushes are its two shreds, agnosys_shred_unlink and _tpm_shred_fd_unlink" 2 \
    "$(bare lib/sigil.cyr lib/sigil.cyr | wc -l | tr -d ' ')"

WANT=30
if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $NAME: $GATE_FAILS row(s) red"; exit 1; fi
if [ "$GATE_ROWS" -ne "$WANT" ]; then echo "FAIL: $NAME: $GATE_ROWS rows ran, $WANT expected"; exit 1; fi
echo "PASS: $NAME: $GATE_ROWS rows: a failed flush keeps the old file, a refused one writes the new one"
