#!/bin/sh
# 6.7.21 (a12) — a file another descriptor holds open renames, is replaced and unlinks on Windows as on
# Linux. EOPEN_PE opens every file with dwShareMode 7 (FILE_SHARE_DELETE added), and a rename onto a
# held file, which MoveFileExW refuses even then, is retried by handle with POSIX semantics: reroute
# 0xF051, SetFileInformationByHandle(FileRenameInfoEx, REPLACE_IF_EXISTS | POSIX_SEMANTICS).
#
# ⛔ WHY: with dwShareMode 3 Windows refused every later open asking for delete access while a cyrius
# descriptor held the file, and MoveFileExW and DeleteFileW ask for it: file_rename from or onto a
# held file, file_write_atomic onto one and xunlink of one each answered -13 where Linux answers 0
# (issues/archived/2026-12-09-pe-a-file-another-descriptor-holds-open-cannot-be-renamed-or-unlinked.md, found
# by bhava's port). Wine cannot show the replace (it refuses FileRenameInfoEx ERROR_ACCESS_DENIED in
# every form): real Windows can — the cass cross-OS leg runs tests/tcyr/crossos/
# held_open_rename_unlink.tcyr, whose replace rows are red there without the retry.
#
# THE AXES
#   axis 1  `syscall(0xF051, a, b)` (argc 3) builds with CYRIUS_TARGET_WIN=1 and is not reported as
#           unrouted; with one argument it IS reported — the route is literal-and-arity.
#   axis 2  the routed-number note names `0xF051 (kernel32: SetFileInformationByHandle, a rename by
#           handle)` and ENDS with it — the newest entry pins the note's hand-counted byte length
#           (0xF050's gate, pe_getenv_wide_reroute.sh, did until 6.7.21).
#   axis 3  the axis-1 build IMPORTS SetFileInformationByHandle, CreateFileW and CloseHandle (objdump
#           -p; skipped by name without an objdump that reads PE).
#   axis 4  every inlined open shares delete: a PE build of file_open / file_write_all /
#           file_write_atomic carries EOPEN_PE's `mov r8d, 7; xor r9, r9` (41 B8 07 00 00 00 4D 31 C9)
#           at least three times and its former `mov r8d, 3` form (41 B8 03 …) nowhere.
#   axis 5  STATIC: lib/syscalls_windows.cyr's `_win_rename` asks 0xF051 (61521) after MoveFileExW
#           (61492) — the retry wine cannot tell from its absence.
#   axis 6  BEHAVIOUR under wine: the reroute itself — a rename to a new name 0 and the name reads its
#           bytes back (FileNameLength counts no NUL), onto an existing file 0, into a 300+ byte
#           directory 0 (the `\\?\` full form), a missing source -2, a source that is not valid UTF-8
#           -2 and such a target -84 (6.7.21's D4), into a missing directory -2.
#   axis 7  BEHAVIOUR under wine: held_open_rename_unlink.tcyr's PE build reports 0 failed, at least
#           78 rows, its 6.7.21 count there (wine's divergences are rows of their own; natively 83, on
#           cass 84).
# Any axis that could not run makes the gate a SKIP (77), never a PASS.
#
# MUTATION LEDGER — every mutant BUILT AND RUN 2026-12-14 (x86_64 Linux + wine 11.23, each in a copy
# of the tree; the compiler rows with the mutant as $CYCC):
#   the 0xF051 row removed from _pe_route_lit                    axes 1, 3, 6 FAIL
#   the note's byte count left at 1775                           axis 2 FAIL (the note is cut after 0xF050)
#   EOPEN_PE's dwShareMode back to 3                             axes 4 and 7 FAIL (21 rows)
#   `_win_rename`'s 0xF051 retry removed                         axis 5 FAIL (and cass's replace rows)
#   `_erenameh_info`'s Flags without REPLACE_IF_EXISTS (2)       axis 6 FAIL (exits 4: onto an existing file)
# ⚠ `_erenameh_info`'s FileNameLength counting the NUL stays GREEN, here and on cass: kernelbase converts
# the NUL-terminated name (RtlDosPathNameToNtPathName_U) and reads no length — measured, not a gap.
# CHANGELOG [6.7.21]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=pe_rename_by_handle_reroute
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $G: build/cycc missing"; exit 77; }
TC="$ROOT/tests/tcyr/crossos/held_open_rename_unlink.tcyr"
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
SW="$ROOT/lib/syscalls_windows.cyr"
[ -f "$SW" ] || { echo "FAIL: $G: $SW is missing"; exit 1; }

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix, and wine's own HOME / XDG_CACHE_HOME, under $D — never the user's
# ~/.wine or ~/.cache. The EXIT teardown stops THIS prefix's wineserver and removes its server dir
# (/tmp/.wine-<uid>/server-<dev>-<ino>), which `wineserver -k` leaves behind. CHANGELOG [6.6.17]
WP="$D/wp"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT INT TERM

pass=0; fail=0; skips=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf '  SKIP: %s\n' "$1"; skips=$((skips + 1)); }

# wine, in a UTF-8 locale (wine decodes file names through it), in $1.
wrun() {
    _d=$1; shift
    ( cd "$_d" && ulimit -c 0; LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$@" )
}

build() {  # $1 = file stem, $2 = the syscall's argument list
    printf 'fn main(): i64 {\n    var j = syscall(%s);\n    return j & 0;\n}\nvar r = main();\nsyscall(60, r);\n' "$2" > "$D/$1.cyr"
    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$1.cyr" > "$D/$1.exe" 2> "$D/$1.err"
}

# imports <exe> <out>: 0 when objdump read its import directory into <out>.
imports() { objdump -p "$1" > "$2" 2>/dev/null && grep -q 'DLL Name' "$2"; }

# axis 1: routed at argc 3, reported at argc 2.
rc=0; build g "0xF051, 0, 0" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/g.exe" ]; then bad "axis 1: syscall(0xF051, a, b) did not build for PE (rc $rc)"
elif grep -q "syscall 61521 with" "$D/g.err"; then bad "axis 1: syscall(0xF051, a, b) is reported as not routed"
else ok; fi
build s "0xF051, 0"
if grep -q "syscall 61521 with 1 argument" "$D/s.err"; then ok
else bad "axis 1: syscall(0xF051, a) (one argument short) was not reported"; fi

# axis 2: the note names 0xF051 and ends with it.
if grep -q '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/s.err"; then
    note=$(grep '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/s.err" || true)
    case "$note" in
        *'+ 0xF051 (kernel32: SetFileInformationByHandle, a rename by handle).') ok ;;
        *'0xF051 (kernel32: SetFileInformationByHandle'*) bad "axis 2: the note names 0xF051 but does not END with it — its byte count is wrong" ;;
        *) bad "axis 2: the routed-number note does not name 0xF051 (kernel32: SetFileInformationByHandle, a rename by handle) — or it is cut short: ...$(printf '%s' "$note" | tail -c 60)" ;;
    esac
else
    bad "axis 2: the unrouted probe printed no routed-number note"
fi

# axis 3: the probe's imports.
if [ -s "$D/g.exe" ] && imports "$D/g.exe" "$D/imp_g.txt"; then
    for n in SetFileInformationByHandle CreateFileW CloseHandle; do
        if grep -qE "[[:space:]]$n\$" "$D/imp_g.txt"; then ok
        else bad "axis 3: the syscall(0xF051) build does not import kernel32!$n"; fi
    done
elif [ -s "$D/g.exe" ]; then
    skip "axis 3 (no objdump that reads PE)"
else
    bad "axis 3: no axis-1 build to read"
fi

# axis 4: every inlined open shares delete.
cat > "$D/o.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var fd = file_open("o_a", O_RDONLY, 0);
file_write_all("o_b", "x", 1);
file_write_atomic("o_c", "y", 1);
syscall(SYS_EXIT, fd & 0);
EOF
if ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$D/o.cyr" > "$D/o.exe" 2> "$D/o.err" ) && [ -s "$D/o.exe" ]; then
    n7=$( { LC_ALL=C grep -obUaP '\x41\xB8\x07\x00\x00\x00\x4D\x31\xC9' "$D/o.exe" || true; } | wc -l)
    n3=$( { LC_ALL=C grep -obUaP '\x41\xB8\x03\x00\x00\x00\x4D\x31\xC9' "$D/o.exe" || true; } | wc -l)
    if [ "$n7" -lt 3 ]; then bad "axis 4: $n7 open site(s) pass dwShareMode 7 (floor 3)"
    elif [ "$n3" -ne 0 ]; then bad "axis 4: $n3 open site(s) still pass dwShareMode 3 (no FILE_SHARE_DELETE)"
    else ok; fi
else
    bad "axis 4: the open probe did not build for PE: $( { grep -m2 '^error' "$D/o.err" || true; } | tr '\n' ' ')"
fi

# axis 5: `_win_rename` retries through 0xF051 after MoveFileExW.
body=$(awk '/^fn _win_rename\(/ { on = 1 } on { print } on && /^}/ { exit }' "$SW" || true)
mv_line=$(printf '%s\n' "$body" | { grep -n 'syscall(61492,' || true; } | head -1 | cut -d: -f1)
rh_line=$(printf '%s\n' "$body" | { grep -n 'syscall(61521,' || true; } | head -1 | cut -d: -f1)
if [ -z "$body" ]; then bad "axis 5: no fn _win_rename in lib/syscalls_windows.cyr"
elif [ -z "$mv_line" ]; then bad "axis 5: _win_rename no longer calls MoveFileExW (61492)"
elif [ -z "$rh_line" ]; then bad "axis 5: _win_rename does not retry through 0xF051 (61521): a file onto a held file stays -13 on real Windows"
elif [ "$rh_line" -le "$mv_line" ]; then bad "axis 5: _win_rename asks 0xF051 before MoveFileExW"
else ok; fi

# axis 6 and 7 run under wine.
if ! command -v wine > /dev/null 2>&1; then
    skip "axes 6 and 7 (no wine)"
else
    mkdir -p "$D/w6" "$D/w7" "$WHM"
    cat > "$D/r.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
fn rd(p): i64 {
    var b[16];
    var fd = file_open(p, O_RDONLY, 0);
    if (fd < 0) { return fd; }
    var n = file_read(fd, &b, 16);
    file_close(fd);
    return n;
}
fn main(): i64 {
    file_write_all("r_a", "aaaa", 4);
    if (syscall(0xF051, "r_a", "r_b") != 0) { return 1; }
    if (rd("r_b") != 4) { return 2; }
    if (rd("r_a") != 0 - 2) { return 3; }
    file_write_all("r_c", "cccccccc", 8);
    if (syscall(0xF051, "r_c", "r_b") != 0) { return 4; }
    if (rd("r_b") != 8) { return 5; }
    if (syscall(0xF051, "r_missing", "r_x") != 0 - 2) { return 6; }
    if (syscall(0xF051, "r_\xff\xfe", "r_x") != 0 - 2) { return 7; }
    if (syscall(0xF051, "r_b", "r_\xff\xfe") != 0 - 84) { return 8; }
    if (syscall(0xF051, "r_b", "r_nodir/x") != 0 - 2) { return 9; }
    var seg = "r_long_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789_0123456789";
    xmkdir(seg, 493);
    var l2 = alloc(400);
    memcpy(l2, seg, strlen(seg));
    store8(l2 + strlen(seg), 47);
    memcpy(l2 + strlen(seg) + 1, seg, strlen(seg) + 1);
    xmkdir(l2, 493);
    var t = alloc(400);
    memcpy(t, l2, strlen(l2));
    memcpy(t + strlen(l2), "/r_t", 5);
    if (strlen(t) < 300) { return 10; }
    if (syscall(0xF051, "r_b", t) != 0) { return 11; }
    if (rd(t) != 8) { return 12; }
    xunlink(t);
    xrmdir(l2);
    xrmdir(seg);
    return 0;
}
var e = main();
syscall(SYS_EXIT, e);
EOF
    if ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$D/r.cyr" > "$D/w6/r.exe" 2> "$D/r.err" ) && [ -s "$D/w6/r.exe" ]; then
        rc=0; wrun "$D/w6" ./r.exe > "$D/r.out" 2>&1 || rc=$?
        if [ "$rc" -eq 0 ]; then ok
        else bad "axis 6: the 0xF051 probe exits $rc under wine (its row number: 1-3 a new name, 4-5 an existing target, 6 a missing source, 7-8 invalid UTF-8, 9 a missing directory, 10-12 the 300+ byte target)"; fi
    else
        bad "axis 6: the 0xF051 probe did not build for PE: $( { grep -m2 '^error' "$D/r.err" || true; } | tr '\n' ' ')"
    fi
    if ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$TC" > "$D/w7/t.exe" 2> "$D/t.err" ) && [ -s "$D/w7/t.exe" ]; then
        rc=0; wrun "$D/w7" ./t.exe > "$D/t.out" 2>&1 || rc=$?
        line=$( { grep -E '^[0-9]+ passed, [0-9]+ failed' "$D/t.out" || true; } | tail -1)
        np=$(printf '%s' "$line" | awk '{print $1}')
        nf=$(printf '%s' "$line" | awk '{print $3}')
        if [ -z "$line" ]; then bad "axis 7: held_open_rename_unlink.tcyr printed no summary under wine (rc $rc): $(tail -3 "$D/t.out" | tr '\n' ' ')"
        elif [ "$nf" != "0" ] || [ "$rc" -ne 0 ]; then
            bad "axis 7: held_open_rename_unlink.tcyr under wine: $line (rc $rc): $( { grep 'FAIL' "$D/t.out" || true; } | head -3 | tr '\n' ' ')"
        elif [ "$np" -lt 78 ]; then bad "axis 7 (anti-vacuous): held_open_rename_unlink.tcyr ran $np rows under wine (floor 78)"
        else ok; fi
    else
        bad "axis 7: held_open_rename_unlink.tcyr did not build for PE: $( { grep -m2 '^error' "$D/t.err" || true; } | tr '\n' ' ')"
    fi
fi

if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail failed, $pass passed"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G — $pass passed, $skips axis(es) could not run (named above)"; exit 77; fi
echo "PASS: $G — 0xF051 routed at its arity, named last, imported; every open shares delete; _win_rename retries through it; the reroute's answers and held_open_rename_unlink.tcyr under wine"
exit 0
