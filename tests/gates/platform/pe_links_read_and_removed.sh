#!/bin/sh
# pe_links_read_and_removed.sh — 6.8.7. A link on Windows: xreadlink says what it names.
#
# ⛔ WHY. Through 6.8.6 lib/io.cyr's xreadlink was -1 on Windows for every path, a link too, so a program whose test for a
# link is `xreadlink(p, b, n) > 0` saw none, and its recursive removal took the files behind each junction and directory
# symlink. A test of yukti's did that under wine on 2026-12-29.
#
# THE ROWS are the tests' own, built for Windows with the compiler under test and run under wine, each in an empty
# directory of its own, where a test makes and removes all it touches:
#   tests/tcyr/crossos/xreadlink_reads_links.tcyr     what a symlink and a junction name; -22 / -2 / -14 for no link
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
ran xreadlink_reads_links 32

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) failed"; exit 1; fi
echo "PASS: $G: $GATE_ROWS test(s) hold on the Windows build, under wine"
