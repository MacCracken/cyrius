#!/bin/sh
# agnos_null_path_efault.sh — 6.7.20. On agnos a NULL path to a lib/io.cyr path wrapper answers -14 (EFAULT), as
# it does on every other target, instead of faulting.
#
# THE BUG (met by 6.7.20's w4cx review, wave 4): the agnos arms of file_open, xunlink, xrmdir, xmkdir, xsymlink,
# xreadlink, xlink, file_rename and xstat pass the kernel a (name, length) pair and took the length with
# strlen(path) first. lib/string.cyr's strlen(0) skips its byte loop ((0 + 0) & 7 == 0) and reads load64(0): a
# page fault in the caller's process, where x86_64 / aarch64 Linux, macOS and Windows answer -14. Each arm now
# answers -14 for a NULL name before strlen (the first name first, as Linux reads two), and _io_name_exists
# answers "exists nowhere". CHANGELOG [6.7.20]
# 6.7.22: sys_chdir counts its path's length for agnos's chdir#112 and is the peer's own wrapper, not one of
# lib/io.cyr's: N13, its guard in lib/syscalls_x86_64_agnos.cyr. CHANGELOG [6.7.22]
#
# HOW: each call is its own agnos ELF, run directly on the x86_64 Linux host — it works because a guarded call
# issues no syscall and the program ends with the HOST's exit(2) (agnos_negative_fd_not_socket.sh's method).
# Anything but an x86_64 Linux host is a named SKIP (exit 77).
#   N1-N13  each wrapper with a NULL name exits 14 (the guarded answer, negated).
#   M1      ANTI-VACUOUS, built in: the same programs against a copy of lib/ with every NULL guard of the form
#           `if (<name> == 0) { return 0 - 14; }` removed must NOT exit 14 (measured: SIGSEGV, rc 139; a mutant that does not build is a failure, never a pass) — the
#           rows see the guards, not some other path to 14.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 2
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC="$R/$CC" ;; esac   # run from a scratch dir
G=agnos_null_path_efault
if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
    echo "SKIP: $G — the agnos probes run directly on an x86_64 Linux host only"; exit 77
fi
[ -x "$CC" ] || { echo "FAIL $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
rows=0

# $1 = the directory holding lib/, $2 = the call. Prints the exit code, or "build failed".
probe() {
    printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\ninclude "lib/io.cyr"\nvar b[64];\nvar r = %s;\n#ifdef CYRIUS_TARGET_AGNOS\nvar HOST_SYS_EXIT = 60;   # the Linux host exit(2)\n#endif\nsyscall(HOST_SYS_EXIT, 0 - r);\n' "$2" > "$T/p.cyr"
    rc=0
    (cd "$1" && CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/p.cyr" > "$T/p.bin" 2> "$T/p.err") || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/p.bin" ]; then echo "build failed (rc $rc)"; return; fi
    chmod +x "$T/p.bin"
    rc=0
    "$T/p.bin" > /dev/null 2>&1 || rc=$?
    echo "$rc"
}

CALLS='file_open(0, 0, 0)
xunlink(0)
xrmdir(0)
xmkdir(0, 493)
xsymlink(0, "l")
xsymlink("t", 0)
xreadlink(0, &b, 8)
xlink(0, "n")
xlink("o", 0)
file_rename(0, "n")
file_rename("o", 0)
xstat(0, &b)
sys_chdir(0)'

echo "N — each wrapper with a NULL name, on the tree's lib/:"
n=0
printf '%s\n' "$CALLS" > "$T/calls"
while IFS= read -r c; do
    n=$((n + 1)); rows=$((rows + 1))
    got=$(probe "$R" "$c")
    if [ "$got" = 14 ]; then echo "  ok: N$n $c exits 14"
    else echo "  FAIL: N$n $c — expected exit 14, got [$got]"; fails=$((fails + 1)); fi
done < "$T/calls"

echo "M1 — the same calls with the NULL guards of lib/io.cyr and the peer removed must not exit 14:"
mkdir -p "$T/mut"
cp -R "$R/lib" "$T/mut/lib"
unguarded=
for f in lib/io.cyr lib/syscalls_x86_64_agnos.cyr; do
    grep -Ev '^[[:space:]]*if \((path|target|linkpath|oldpath|newpath) == 0\) \{ return 0 - 14; \}' "$R/$f" > "$T/mut/$f"
    if cmp -s "$R/$f" "$T/mut/$f"; then unguarded="$unguarded $f"; fi
done
if [ -n "$unguarded" ]; then
    echo "  FAIL: M1 — the mutant removed no guard in$unguarded (the pattern no longer matches the fix)"; fails=$((fails + 1))
else
    m=0; still=0
    while IFS= read -r c; do
        m=$((m + 1))
        got=$(probe "$T/mut" "$c")
        case "$got" in
            14) echo "  FAIL: M1 $c still exits 14 without its guard"; still=$((still + 1)) ;;
            "build failed"*) echo "  FAIL: M1 $c — the mutant did not build ($got)"; still=$((still + 1)) ;;
        esac
    done < "$T/calls"
    if [ "$still" = 0 ]; then echo "  ok: M1 none of the $m calls exits 14 without the guards"; else fails=$((fails + still)); fi
fi
rows=$((rows + 1))

if [ "$rows" -lt 14 ]; then echo "FAIL: $G: only $rows rows ran (floor 14)"; exit 1; fi
if [ "$fails" -ne 0 ]; then echo "FAIL $G: $fails failure(s)"; exit 1; fi
echo "PASS: $G ($rows rows)"
