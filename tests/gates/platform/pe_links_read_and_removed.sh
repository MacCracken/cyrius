#!/bin/sh
# pe_links_read_and_removed.sh — 6.8.7. A link on Windows: xreadlink says what it names, and unlink takes it away.
#
# ⛔ WHY. Through 6.8.6 lib/io.cyr's xreadlink was -1 on Windows for every path, a link too, so a program whose test for a
# link is `xreadlink(p, b, n) > 0` saw none, and its recursive removal took the files behind each junction and directory
# symlink. A test of yukti's did that under wine on 2026-12-29. And xunlink / sys_unlink of a link to a directory was -21,
# so a remover that did see one could not take it away.
#
# THE ROWS are the tests' own, built for Windows with the compiler under test and run under wine, each in an empty
# directory of its own, where a test makes and removes all it touches:
#   tests/tcyr/crossos/xreadlink_reads_links.tcyr     what a symlink and a junction name; -22 / -2 / -14 for no link
#   tests/tcyr/crossos/tree_removal_keeps_link_targets.tcyr
#                                                     a tree with links in it is removed, what they name is not
#   host links                                        a link to a directory that Linux made (`ln -s`), as wine shows it
# Each red assertion of a test is a FAIL line here. A test must also reach its floor of rows and may not name one as not
# run: wine refuses no symlink. The release gate runs the same files on real Windows (cass), where a link is NTFS's.
#
# Without wine: exit 77, a SKIP.
#
# mutant: no_link_seen lib/io.cyr xreadlink "return _win_readlink(path, buf, bufsize);" => "return 0 - 1;" -> "L5 xreadlink sees a link"
# mutant: junction_unknown lib/syscalls_windows.cyr _win_readlink "elif (tag != 0xA0000003) { return 0 - 5; }" => "else { return 0 - 5; }" -> "L5 xreadlink sees a link"
# mutant: symlink_flags_read_as_text lib/syscalls_windows.cyr _win_readlink "base = 20;" => "base = 16;" -> "L1 a symlink to a directory"
# mutant: plain_file_is_a_link lib/syscalls_windows.cyr _win_readlink "syscall(SYS_CLOSE, h); return 0 - 22; }" => "syscall(SYS_CLOSE, h); return 1; }" -> "L4 a file is -22"
# mutant: buffer_overrun lib/syscalls_windows.cyr _win_wtext "            if (o >= cap) { return o; }\n" => "" -> "L2 a buffer of 3 takes 3 bytes"
# mutant: pair_as_two lib/syscalls_windows.cyr _win_wtext "if (_win_wpair(w, j, n) == 1) {" => "if (_win_wpair(w, j, n) == 2) {" -> "L3 ...and says them byte for byte"
# mutant: backslashes_kept lib/syscalls_windows.cyr _win_wtext "if (cp == 92) { cp = 47; }" => "" -> "L5 the text is a full path"
# mutant: share_loses_a_slash lib/syscalls_windows.cyr _win_wtext "j = 6; store8(w + 12, 92);" => "j = 7;" -> "L6 a share is //host/share"
# mutant: print_name_believed lib/syscalls_windows.cyr _win_readlink "var off = load16(&rb + 8);\n    var n = load16(&rb + 10);" => "var off = load16(&rb + 12);\n    var n = load16(&rb + 14);" -> "L7 the text is where it goes"
# mutant: goes_into_a_link lib/io.cyr xreadlink "return _win_readlink(path, buf, bufsize);" => "return 0 - 1;" -> "R1 ...and what its links name is whole"
# mutant: linux_link_unseen lib/syscalls_windows.cyr _win_readlink "if (_win_name_is_link(path) == 0) {" => "if (0 == 0) {" -> "host links: expected"
# mutant: link_to_a_directory_refused lib/syscalls_windows.cyr _win_unlink_eacces "if (_win_is_surrogate(at) == 1) { return syscall(0xF03B, path); }" => "" -> "U1 xunlink of a junction"
# mutant: any_directory_unlinked lib/syscalls_windows.cyr _win_unlink_eacces "if (_win_is_surrogate(at) == 1) {" => "if (_win_is_surrogate(at) >= 0) {" -> "U2 xunlink of it is refused"
# mutant: listing_asked_for_the_unlink lib/syscalls_windows.cyr _win_unlink_eacces "if (_win_is_surrogate(at) == 1) {" => "if (_win_name_is_link(path) == 1) {" -> "host links: what one names is gone"
# CHANGELOG [6.8.7]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$(pwd)/$CC" ;; esac
cd "$ROOT" || exit 2
G=pe_links_read_and_removed
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
drv_runs main_win || { echo "SKIP: $G: $DRV_WHY (the release gate runs these tests on cass)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT INT TERM
export WINEPREFIX="$T/wp"
ulimit -c 0 2> /dev/null || true

# ran <test> <floor>: build tests/tcyr/crossos/<test>.tcyr for Windows and run it in a directory of its own
ran() {
    if ! CYRIUS_TARGET_WIN=1 "$CC" < "tests/tcyr/crossos/$1.tcyr" > "$T/$1.exe" 2> "$T/$1.err" || [ ! -s "$T/$1.exe" ]; then
        bad "$1: it does not build for Windows: $(grep -m1 '^error' "$T/$1.err" || true)"
        return
    fi
    mkdir "$T/$1.d" || exit 1
    rc=0
    ( cd "$T/$1.d" && drv_run main_win "$T" "$T/$1.exe" ) > "$T/$1.raw" 2>&1 < /dev/null || rc=$?
    tr -d '\r' < "$T/$1.raw" > "$T/$1.out"
    red=$(sed -n 's/^  FAIL: //p' "$T/$1.out")
    if [ -n "$red" ]; then
        printf '%s\n' "$red" > "$T/$1.red"
        while IFS= read -r row; do bad "$1: $row"; done < "$T/$1.red"
    fi
    if grep -aq 'not run:' "$T/$1.out"; then bad "$1: $(grep -a -m1 'not run:' "$T/$1.out")"; fi
    n=$(sed -n 's/^\([0-9][0-9]*\) passed, 0 failed (.*/\1/p' "$T/$1.out")
    if [ "$rc" = 0 ] && [ "${n:-0}" -ge "$2" ]; then ok "$1: $n rows hold under wine"
    elif [ -z "$red" ]; then bad "$1: exit $rc, ${n:-no} rows passed (floor $2): $(tail -1 "$T/$1.out")"; fi
    if [ -n "$(ls -A "$T/$1.d")" ] && [ -z "$red" ]; then bad "$1: it left something behind: $(ls -A "$T/$1.d" | tr '\n' ' ')"; fi
}
ran xreadlink_reads_links 36
ran tree_removal_keeps_link_targets 41

# A link that Linux made, to a directory. wine lists it as a link, and the handle is the directory's: xreadlink answers the
# link's own path, enough for a test that asks if it is one, and unlink leaves it (-21), because wine's RemoveDirectoryW
# would take the directory behind it when that is empty. (One to a FILE is no link to any Windows call under wine.)
cat > "$T/h.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"
alloc_init();
var b[600];
var n = xreadlink("link", &b, 599);
fmt_int(n > 0);
sys_write(1, " ", 1);
if (n > 0) { if (n >= 5) { sys_write(1, &b + n - 5, 5); } }
sys_write(1, " ", 1);
fmt_int(xreadlink("kept", &b, 599));
sys_write(1, " ", 1);
fmt_int(xunlink("link"));
sys_write(1, " ", 1);
fmt_int(xunlink("elink"));
sys_write(1, " ", 1);
fmt_int(xunlink("kept"));
sys_write(1, "\n", 1);
sys_exit(0);
EOF
mkdir "$T/h.d" "$T/h.d/kept" "$T/h.d/empty" && echo k > "$T/h.d/kept/keep" || exit 1
ln -s kept "$T/h.d/link" && ln -s empty "$T/h.d/elink" || exit 1
if CYRIUS_TARGET_WIN=1 "$CC" < "$T/h.cyr" > "$T/h.exe" 2> "$T/h.err" && [ -s "$T/h.exe" ]; then
    got=$( cd "$T/h.d" && drv_run main_win "$T" "$T/h.exe" 2> /dev/null < /dev/null | tr -d '\r' ) || true
    want="1 /link -22 -21 -21 -21"
    if [ "$got" = "$want" ]; then ok "host links: xreadlink sees that it is one, and unlink leaves it"
    else bad "host links: expected [$want], got [$got]"; fi
    if [ -f "$T/h.d/kept/keep" ] && [ -d "$T/h.d/empty" ]; then ok "host links: what they name is there, an empty directory too"
    else bad "host links: what one names is gone: $(ls -R "$T/h.d" | tr '\n' ' ')"; fi
else
    bad "host links: the probe does not build for Windows: $(grep -m1 '^error' "$T/h.err" || true)"
fi

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) failed"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows hold on the Windows build, under wine"
