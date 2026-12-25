#!/bin/sh
# tests/gates/platform/pe_mmap_reads_file.sh — 6.8.3
#
# ON WINDOWS mmap_file_ro AND mmap_file_rw GIVE THE FILE'S BYTES, AND sys_read_slice'S COUNT IS NOT CUT TO 32 BITS.
#
# WHY. The PE backend routes syscall 9 to VirtualAlloc, which takes no file. Through 6.8.2 lib/mmap.cyr's cyr_mmap
# dropped the fd there, so the two answered an address where every byte was 0, for a bad fd too
# (issues/archived/2026-12-23-mmap-file-answers-zeros-on-windows.md). They read the file into memory of its own now, and
# cyr_mmap refuses a file with -38. ReadFile takes a 32-bit count, so lib/slice.cyr's sys_read_slice answered 0, the
# file's end, for a slice of 4 GiB. The rows are those of tests/tcyr/crossos/mmap_files.tcyr and slice_helpers_all.tcyr,
# which the cross-OS leg runs on real Windows (cass); no test run on Linux compiles those arms, so this gate does, and
# runs them under wine (NOT hardware).
#
# Rows, for each of the two .tcyr:
#   build  the PE build compiles and warns at nothing
#   run    every row of the .tcyr holds under wine; each that does not is a FAIL line of its own here
#
# MUTATION (programs/dev/mutate.cyr runs these): the read dropped; the fd's position not put back; a failed read
# taken for the file's end; cyr_mmap's refusal gone; both fns without their Windows arm (cyr_mmap's -38 is then
# their 0); a slice's count handed on whole, and with its low 32 bits alone looked at.
# mutant: read_dropped lib/mmap.cyr _mmap_file_read "n = syscall(0, fd, p + got, want);" => "n = 0;" -> "V its first byte is `c`"
# mutant: position_kept lib/mmap.cyr _mmap_file_read "    if (syscall(8, fd, at, 0) != at) { n = 0 - 1; }\n" => "" -> "P mmap_file_ro leaves the fd at 3"
# mutant: read_from_where_it_stands lib/mmap.cyr _mmap_file_read "var n = syscall(8, fd, 0, 0);" => "var n = 0;" -> "B every byte of mmap_file_ro's is the file's"
# mutant: failed_read_is_the_end lib/mmap.cyr _mmap_file_read "if (n == 0) { break; }" => "if (n <= 0) { n = 0; break; }" -> "R mmap_file_ro of an fd open for writing alone"
# mutant: file_not_refused lib/mmap.cyr cyr_mmap "    if ((flags & MAP_ANONYMOUS) == 0) { return 0 - 38; }\n" => "" -> "M a file is -38 on Windows"
# mutant: windows_arm_gone_ro lib/mmap.cyr mmap_file_ro "return _mmap_file_read(fd, length);" => "var a = cyr_mmap(0, length, PROT_READ, MAP_PRIVATE, fd, 0);\n    if (a < 0) { return 0; }\n    return a;" -> "V mmap_file_ro maps it"
# mutant: windows_arm_gone_rw lib/mmap.cyr mmap_file_rw "return _mmap_file_read(fd, length);" => "var a = cyr_mmap(0, length, PROT_READ, MAP_PRIVATE, fd, 0);\n    if (a < 0) { return 0; }\n    return a;" -> "B mmap_file_rw maps it"
# mutant: slice_count_cut lib/slice.cyr sys_read_slice "    if (n > 0xFFFFFFFF) { n = 0x40000000; }     # ReadFile's count is 32 bits\n" => "" -> "R a length of 2^32 is not the file's end (0 on Windows before)"
# mutant: slice_count_equal_alone lib/slice.cyr sys_read_slice "n > 0xFFFFFFFF" => "n == 0x100000000" -> "R a length of 2^32 + 4 does not read 4 (it did on Windows)"
# Exit 77: no wine. CHANGELOG [6.8.3]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=pe_mmap_reads_file
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$D/wp"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
mkdir "$D/run"

# _build <name>: the PE build of tests/tcyr/crossos/<name>.tcyr
_build() {
    rc=0
    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "tests/tcyr/crossos/$1.tcyr" ) > "$D/run/$1.exe" 2> "$D/err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$D/run/$1.exe" ]; then
        bad "build: the PE build of $1.tcyr exits $rc: $(grep -m1 '^error' "$D/err" || true)"
    elif grep -q '^warning' "$D/err"; then
        bad "build: the PE build of $1.tcyr warns: $(grep -m1 '^warning' "$D/err")"
    else
        ok "build: the PE build of $1.tcyr, with no warning"
    fi
}
# _run <name> <floor>: that build under wine, with at least <floor> clean rows
_run() {
    rc=0
    ( cd "$D/run" && ulimit -c 0; WINEPREFIX="$WP" HOME="$D/home" XDG_CACHE_HOME="$D/home/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' \
        timeout 240 wine "$1.exe" < /dev/null > "$D/out" 2> "$D/out.err" ) || rc=$?
    cat "$D/out" "$D/out.err" | tr -d '\r' > "$D/all"
    { grep '^  FAIL: ' "$D/all" || true; } | sed 's/^  FAIL: //' > "$D/red"
    while IFS= read -r l; do bad "run: $l"; done < "$D/red"
    n=$(sed -n 's/^\([0-9][0-9]*\) passed, 0 failed (.*/\1/p' "$D/all" | tail -1)
    if [ "$rc" = 0 ] && [ "${n:-0}" -ge "$2" ]; then
        ok "run: $n rows of $1.tcyr hold under wine"
    elif [ ! -s "$D/red" ]; then
        bad "run: the PE build of $1.tcyr exits $rc under wine with ${n:-no} clean rows, floor $2: $(tail -1 "$D/all")"
    fi
}
_build mmap_files
_build slice_helpers_all
[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G"; exit 1; }

command -v wine > /dev/null 2>&1 || { echo "SKIP: $G: no wine on PATH: the PE builds were not run"; exit 77; }
_run mmap_files 40
_run slice_helpers_all 66

if [ "$GATE_FAILS" = 0 ]; then echo "PASS: $G ($GATE_ROWS rows)"; exit 0; fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
