#!/bin/sh
# cx_host_dispatch.sh — 6.7.15 (issues/archived/2026-10-17-cxvm-forwards-guest-x86-numbers-through-host-renumbering.md).
# A cx guest's syscall carries the guest's x86-LINUX number; cxvm serves the calls it lists through the
# HOST's own stdlib wrappers (programs/cxvm.cyr `_cx_host_sys`), so each runs the call the guest names on
# every host — on Windows through the PE routes, -38 where the PE peer has only a stub — and a failure
# answers x86_64 Linux's errno on every host (6.7.16: a Darwin host's is mapped back, `_cx_errno_linux`),
# kill's signal reaches the host as the host's number (6.7.16, `_cx_sig_host`), and F_GETFL answers
# x86_64 Linux's word, O_LARGEFILE included (6.7.16's D29, `_cx_largefile`).
#
# THE DEFECT. Until 6.7.15 cxvm issued the listed calls as `syscall(sn, …)`, a RUNTIME number, and each
# host's compiler renumbers a runtime number through a chain built for that host's own stdlib numbers.
# On aarch64 Linux a guest lseek (8) ran getxattr (-14), kill (62) ran lseek (-9), sched_yield (24) and
# getppid (110) answered -22, exit_group(77) exited 0, and fork (57) ran close, so the parent took the
# child branch (tests/tcyr/crossos/audit_walk_fifo.tcyr exited 10 mid-file); on arm64 macOS kill ran
# lseek and getppid / dup / lseek / getuid / sched_yield / exit_group died of SIGSYS; on both Macs
# open's Linux flag bits read as other Darwin flags. The filed table (x86 cxvm / aarch64 cxvm under
# qemu, before): getppid ppid / 222, kill 0 / 209, dup 209 / 222, lseek 209 / 214, sched_yield 0 / 222,
# exit_group(77) 77 / 0, fork child pid / 0.
#
# THE FIXTURE is tests/fixtures/cx_host_dispatch.cyr, the same source scripts/cross-os-selfhost.sh
# builds once and runs on pi, ecb, ach and cass: raw x86-Linux syscalls, one bit per row, a
# `cxh lin=<mask> pe=<mask>` line, exit 77 when every row has the x86_64-Linux answer, 78 when every
# row has the Windows one (the exit is exit_group's own row). Rows: getpid > 0; getppid > 0;
# close(-1) -9 (Windows too since 6.7.16's D78; it answered 0, CloseHandle of the current-process
# pseudo-handle); kill(getpid(), 0) 0; dup(-1) -9; lseek(-1, 0, 0) -9; sched_yield 0; fork — the parent
# sees the child's pid and the child (which sees 0) writes its getpid() to a file the parent reads
# back; open's flags (O_CREAT|O_TRUNC, O_CREAT|O_EXCL -17, O_APPEND, O_TRUNC, O_DIRECTORY on a file
# -20); fcntl F_GETFL / F_SETFL in Linux bits both ways (O_APPEND 0x400, O_NONBLOCK 0x800, never
# 0x20000, and O_LARGEFILE 0x8000 on the opened file — 6.7.16's D29), F_GETFD, F_DUPFD_CLOEXEC
# (FD_CLOEXEC set on the copy); the path calls (6.7.15,
# issues/archived/2026-10-16-cx-crossos-mkdir-symlink-rows-fail-and-no-gate-runs-them.md) — mkdir, stat of a
# directory and of a 7-byte file (S_IFDIR / S_IFREG, st_size, st_mtime at the x86-Linux offsets cxvm
# fills from the host's own struct stat), symlink, readlink, rename, unlink, rmdir, and truncate to 3
# bytes (6.7.16: -38 on every host until then, while ftruncate was served) (Windows: stat and
# readlink -38, the rest served); dup2's self-dup (6.7.15,
# issues/archived/2026-10-18-aarch64-sys-dup2-same-fd-answers-einval.md) — dup2(1, 1) 1, dup2 of an fd the
# fixture just closed -9 (Windows: both -38, the PE peer's dup2 is a stub); a failure's errno (6.7.16,
# issues/archived/2026-10-18-cxvm-darwin-errnos-reach-the-guest-unmapped.md) — open(link, O_RDONLY|O_NOFOLLOW)
# -40 and rmdir of a non-empty directory -39 (a Mac's cxvm answered Darwin's -62 / -66), and an
# unassigned number (999) -38, cxvm's own refusal, which the map must leave 38 (Darwin's 38 is
# ENOTSOCK) (Windows the same since 6.7.16's D79 — its rmdir answered -1 for every failure);
# kill(getpid(), 99) -22 (6.7.16, issues/archived/2026-10-18-cxvm-macos-kill-signal-numbers-unmapped.md: a
# signal no host has; Windows -38). The signal map itself (SIGUSR1 10 is Darwin's 30, 10 there is
# SIGBUS) is held by the ecb / ach legs of scripts/cross-os-selfhost.sh, which run the filed repro
# (kill(getpid(), 10)) to its SIGUSR1 death, status 158 there. Row 15 (6.7.16,
# issues/archived/2026-10-18-cx-audit-walk-fifo-getdents-mknodat-refused.md): poll(NULL, 0, 60) sleeps; mknodat
# makes a FIFO stat calls one; getdents64 reads a directory whole with a 4096- and a 96-byte buffer
# (every name once, d_type DT_FIFO for the FIFO — a Darwin host converts its records and, for the
# small buffer, reads the directory again) and a 16-byte one is -22; wait4 reaps the fork row's child,
# then -ECHILD; a child that stops itself, is continued and is killed by SIGUSR1 gives 0x137f, 0xffff
# (WCONTINUED) and 10 (a Darwin host reports 0x117f, 0x137f, 30) (Windows: the sleep, the rest -38).
# Row 16 (6.7.16, issues/archived/2026-10-18-cx-crossos-rows-on-a-windows-host-miss-tmp-and-eacces.md):
# O_CREAT | O_EXCL over an existing directory -17 on every host, Windows included (cass's CreateFileW
# says ERROR_ACCESS_DENIED, which cxvm answered as -13 until 6.7.16; wine says ERROR_FILE_EXISTS).
# Row 17 (6.7.16, the platform review of issues/archived/2026-10-18-cx-audit-walk-fifo-getdents-mknodat-refused.md):
# getdents64 lists /dev — a Mac's devfs has no extended readdir, so a small re-read returns fewer
# records than were delivered — with a 200-byte buffer, the 4096-byte listing's names in its order,
# and with a 96-byte one, which ends (0, or -22 on a Mac: ecb 592 of 635) within 2 x the names in
# calls, its names a prefix of that listing (Windows: no /dev, -2; or getdents64 -38).
# Rows 18 and 19 (6.7.20): a NULL path -14 and an empty symlink target -2 on every host (MU16, MU17).
# Row 20 (6.7.20's a14): access's errno (axes 7 / 8 below). Row 21 (6.7.20, met by a14's sweep):
# truncate's negative length -22 before the path is read, as Linux's do_sys_truncate checks it — for
# a null path, one outside the guest's memory, a missing name and /etc/passwd alike (every host's
# cxvm answered -14 for the path outside its memory, and a Windows host's -14 / -2 for the null path
# and the refused root). Row 22 (6.7.20, met by a14's sweep): an empty path -2 on every host, as Linux's
# getname answers it — open (and O_CREAT), mkdir, rmdir, unlink, truncate, access, rename (either name),
# stat, readlink, symlink's link name and mknodat — and truncate("", -1) still -22 (a Windows host's PE
# routes cannot widen "", so each answered -1 there, stat / readlink / mknodat -38). Row 23 (6.7.20, the
# w4cx review): access follows a symlink on every host, as Linux's does — a dangling link -2, a link to
# a file and a link to a directory 0 (a Windows host's cxvm asked GetFileAttributesW, which reads a
# final reparse point itself: the dangling link answered 0 under wine and on cass), and a file link
# whose target became a directory after it was made 0 on every host since 6.7.21 (real Windows does
# not follow a file link to a directory: its open is -13 on cass, and a target the follow reached
# exists — 6.7.20's cxvm answered -13 there; wine follows it, 0), as is its mirror, a directory link
# whose target became a file (real Windows refuses that follow ERROR_DIRECTORY, -20, which the 6.7.21
# peer answered until its review; wine follows it). Since 6.7.21 (D5) cxvm serves access
# through the host's sys_access on every host: the Windows peer's follows the link natively
# (`_win_access_link`, cxvm's `_cx_win_access_link` moved into lib/syscalls_windows.cyr). Row 24
# (6.7.21's D4, the user, 2026-12-14: "Darwin's answers"): a name that is not valid UTF-8 — access, open, unlink, rmdir,
# truncate and rename's source -2 on every host; mkdir, an O_CREAT open, rename's target and a link
# named it make the name on Linux (removed again) and answer -84 (EILSEQ) on a Darwin host (its 92,
# mapped) and on Windows; a link TO it is made on Linux and Darwin and refused -84 on Windows (a Windows
# host's PE routes refused the name before any Win32 call and answered -1 for every call: the filed
# repro's 15 on wine and cass).
#
# AXES
#   (axes 1, 2, 3 and 5 also leave their run directory empty — 6.7.21, MU23)
#   1  the fixture built NATIVELY (x86_64 Linux, the oracle): exit 77, `cxh lin=0`
#   2  the fixture on the x86_64 cxvm built from this tree: exit 77, `cxh lin=0`
#   3  the fixture on an aarch64 cxvm built from this tree, under qemu-aarch64: exit 77 (named SKIP
#      without qemu — qemu is an emulator; pi runs the same .cyx in the cross-OS leg)
#   4  audit_walk_fifo.tcyr on that aarch64 cxvm reaches its summary line (it exited 10 mid-file) and,
#      since 6.7.16, reads `8 passed, 0 failed` (2 passed, 6 failed: getdents64 / mknodat / wait4 -38)
#   5  the fixture on a PE cxvm under wine: exit 78, `pe=0` (named SKIP without wine; cass runs it)
#   6  cxvm builds for every host target with no syscall diagnostic: the two Mach-O targets name no
#      unrouted number (each would SIGSYS there), and the PE build no longer warns that a runtime-
#      numbered syscall has no Windows route (the shape the pass-through had)
#   7  access answers x86_64 Linux's errno (6.7.20's a14, the w3cx review's staged find): on the x86_64
#      cxvm (unchanged) the staged repro, verbatim (`access("no_such_file_w3cx", 0)`), prints
#      `access -2`, and a file in a directory the host refuses (mode 000) `access -13`, as its open
#   8  the same two on the PE cxvm under wine: `access -2` (`access -1` until 6.7.20 — the PE peer's
#      sys_access answers -1 for every failure, its native contract, and cxvm passed it on) and
#      `access -13` (wine's GetFileAttributesW fails ERROR_ACCESS_DENIED there; -1 until 6.7.20) (named
#      SKIP without wine). The refused-directory half of 7 and 8 is a named SKIP when the gate runs as
#      root, whom mode 000 refuses nothing. Row 20 of the fixture (bit 524288) holds the rest on every
#      host: a mode past R_OK | W_OK | X_OK is -22 before the path is read (a Mac's cxvm answered 0 /
#      -2 and a Windows host's 0 / -1 / -14 / -2, and every host's -14 for a path outside the guest's
#      memory), X_OK of a 0644 file -13 on a POSIX host and 0 on Windows (access is existence there, as
#      the native arm decides), and a relative path of 32,766 bytes -36 on every host: past PATH_MAX on
#      a POSIX one, and on Windows past what the PE routes take, which answer -36 for its open and its
#      access without a call (6.7.21's D4; the open answered -1 and the access the code Windows reported
#      — real Windows' ERROR_INVALID_NAME, none under wine — until then)
#
# MUTATION LEDGER (6.7.15, measured):
#   MU1 the 6.7.14 cxvm (git show 2eeb53c46:programs/cxvm.cyr) -> RED 4: axis 3 (exit 3,
#       `lin=490`: getppid, kill, lseek, sched_yield, fork, open), axis 4 (exit 10, no summary),
#       axis 5 (exit 3), axis 6 (the PE runtime-number warning)
#   MU2 `_cx_open_flags` returning the guest's bits on every host -> RED 1: axis 3 (`lin=256`, the
#       O_DIRECTORY sub-row: 0x10000 is arm64's O_DIRECT, the open succeeds)
#   MU3 `_cx_host_fcntl`'s F_GETFL without `_cx_flags_back` -> RED 1: axis 3 (`lin=512`: arm64
#       Linux reports its O_LARGEFILE 0x20000, which reads as x86's O_NOFOLLOW unmapped; Darwin's
#       O_APPEND / O_NONBLOCK bits are held by the ecb / ach legs)
#   MU4 `_cx_host_stat` without its st_mode store -> RED 1: axis 3 (`lin=1024`: the aarch64 host's
#       struct is refilled at the x86 offsets, the x86 host's is the guest's own — Darwin's layouts
#       are held by the ecb / ach legs)
#   MU5 (issues/archived/2026-10-18-aarch64-sys-dup2-same-fd-answers-einval.md) the aarch64 peer's sys_dup2
#       without its self-dup arm (dup3 for every pair, the pre-6.7.15 body) -> RED 1: axis 3 (exit 12,
#       `lin=2048`: dup2(1, 1) and the closed fd both -22, dup3's EINVAL)
# MU6 (6.7.16, the Darwin errno map) `_cx_errno_linux` answering r as it is — the 6.7.15 cxvm — ->
#       no local axis sees it (the map is the identity on a Linux or Windows host): on ecb and ach
#       the fixture exits 13, `lin=4096` (-62 / -66), measured; the cross-OS legs require 77
# MU7 `_cx_host_enosys` answering -38 on macOS (cxvm's own refusal spelled Linux's way, then mapped
#       as Darwin's ENOTSOCK) -> on ach exit 13, `lin=4096` (syscall(999) -88; every unserved number
#       and fcntl's lock commands read -88), measured; local axes unchanged, as MU6
# MU8 (6.7.16, the signal map) `_cx_host_kill` passing the guest's number as it is -> no local axis
#       sees it (the identity on a Linux host): on ecb and ach the cross-OS legs' kill repro dies of
#       Darwin's SIGBUS ("Bus error: 10", status 138, want 158), measured
# MU9 (6.7.16's D29) `_cx_largefile` answering 0 (F_GETFL without O_LARGEFILE off x86_64 Linux, the
#       6.7.15 word) -> RED 1: axis 3 (exit 10, `lin=512`: qemu reports arm64's 0x20000), measured;
#       on pi, ecb and ach the same exit 10 (the cross-OS legs require 77), measured
# MU10 (6.7.16, the audit-walk calls) the cxvm before them (86dafdc49's programs/cxvm.cyr in a scratch
#       copy of the tree, so every axis builds it) -> RED 4: axes 2 / 3 (exit 15, `lin=16384`), axis
#       4 (`2 passed, 6 failed`), axis 5 (exit 2, `pe=16384`: poll(NULL, 0, 60) was not served)
# MU11 `_cx_wstatus_linux` answering the host's word as it is -> no local axis sees it (the identity
#       on a Linux host): on ecb and ach the fixture exits 15, `lin=16384` (0x117f, Darwin's SIGSTOP),
#       measured
# MU12 `_cx_darwin_getdents` without its put-back (the records past the guest's buffer dropped) ->
#       on ecb and ach exit 15, `lin=16384` (the 96-byte listing misses names), measured
# MU13 (6.7.16) `_cx_host_open` without its Windows -13 -> -17 rule -> no local axis sees it (wine's
#       CreateFileW says ERROR_FILE_EXISTS): on cass the fixture exits 2, `pe=32768`, measured
# MU15 (6.7.16, p16) cxvm without its truncate (76) arm -> RED 3: axes 2 / 3 exit 11 (`lin=1024`:
#       truncate -38), axis 5 exits 2 (`pe=1024`), measured
# MU14 (6.7.16, the platform review) `_cx_darwin_getdents` handing the guest every record it converted
#       whatever the re-read returned (26e8eeaff's programs/cxvm.cyr) -> no local axis sees it (the
#       converter is Darwin's): on ecb the fixture exits 17, `lin=65536` (/dev with 200 bytes read 953
#       names, 318 of them repeats, for 635), measured
# MU16 (6.7.20, the null-path row 131072) programs/cxvm.cyr and lib/syscalls_windows.cyr at 9b270d30a
#       -> RED axis 5 (exit 5, no `cxh` line: symlink(NULL, …) killed the PE cxvm with a page fault
#       in sys_symlink; cass's exited 0xC0000005); cxvm's `_cx_syspath` null check alone reverted ->
#       RED axis 5 (exit 2, `pe=131072`: access -1, readlink / stat -38); the lib's alone -> green
#       here (cxvm answers it), RED in pe_reroute_failure_errno.sh axis 4 (path_failure_errno's
#       null rows, -1 and the fault), measured
# MU17 (6.7.20, the empty-target row 262144) programs/cxvm.cyr and lib/syscalls_windows.cyr at ef05c8b5a
#       -> RED axis 5 (exit 2, `pe=262144`: wine made the link; cass's answered -1); on ecb and ach the
#       fixture exits 19, `lin=262144` (Darwin made the link), measured; the lib's check alone reverted
#       -> green here (cxvm answers it off Linux), RED in pe_reroute_failure_errno.sh axis 4
#       (path_failure_errno's empty-target row: wine 0)
# MU18 (6.7.20's a14, the access row 524288 and axes 7 / 8) programs/cxvm.cyr at fc2de706d -> RED 4: axes
#       2 / 3 exit 20, `lin=524288` (access(5, 8): cxvm's -14 for a path outside the guest's memory
#       before Linux's -22 for the mode), axis 5 exit 2, `pe=524288`, axis 8 (wine `access -1` for the
#       repro); cxvm's mode check alone reverted -> RED 3: axes 2 / 3 / 5 (row 20); `_cx_host_access`'s
#       Windows arm as sys_access -> RED 2: axes 5 and 8 (`access -1`); that arm answering -2 for every
#       failure (a private ENOENT, not the table) -> RED 1: axis 8 (`access other open -13`: the refused
#       directory read -2); that arm without its priming widen -> RED 1: axis 5 (exit 2, `pe=524288`: the
#       32,766-byte path's access read the -17 of the mkdir before it; cass's is green either way, its
#       GetFullPathNameW reporting ERROR_INVALID_NAME), measured. On
#       ecb and ach the 6.7.20 base exits 20 (Darwin's 0 / -2 for a bad mode) and on cass 2, `pe=524288`
#       (the repro's -1), measured
#
# MU19 (6.7.20, row 21) cxvm without its truncate-length check -> RED 3: axes 2 / 3 exit 21, `lin=1048576`
#       (truncate(5, -1) -14), axis 5 exit 2, `pe=1048576` (also the null path's -14 and /etc/passwd's -2),
#       measured
# MU20 (6.7.20, row 22) cxvm's empty-path check alone reverted -> RED 1: axis 5 (exit 2, `pe=2097152`:
#       access -1, stat / readlink / mknodat -38 — the lib answers the rest), measured; the lib's checks
#       alone reverted (lib/syscalls_windows.cyr, lib/io.cyr) -> green here (cxvm answers it), RED in
#       pe_reroute_failure_errno.sh axis 4 (path_failure_errno's empty group: 12 of 13 rows -1 under
#       wine), measured
# MU21 (6.7.20, row 23) programs/cxvm.cyr at 2665297d5 (no reparse-point branch) -> RED 1: axis 5
#       (exit 2, `pe=4194304`: the dangling link's access 0), measured, and on cass the same; the
#       follow-open as a plain O_RDONLY open (no O_DIRECTORY, so no BACKUP_SEMANTICS) -> RED 1: axis 5
#       (exit 2, `pe=4194304`: the directory link -13), measured, and on cass the same
# MU22 (6.7.21's D4, rows 20 and 24) src/, lib/ and programs/cxvm.cyr at dfa5614ea (the widen's refusal
#       answering -1) with this fixture -> RED 1: axis 5 (exit 2, `pe=8912896`: row 20's 32,766-byte
#       open -1 and access -1 under wine, row 24's every call -1), measured; cass's cxvm.exe from this
#       tree exits 78, `pe=0`, measured. (6.7.20's priming widen in `_cx_host_access`, MU18's last
#       mutation, is gone: the refusal sets its own code.)
# MU23 (6.7.21, the run-directory check) the fixture without its two removals -> RED 4: axes 1 / 2 / 3
#       (`left cxh_child cxh_f`), axis 5 (`left cxh_f`: no fork on Windows), measured
# MU24 (6.7.21's D5, row 23: cxvm's access is the host's sys_access, which follows a link on Windows
#       natively) lib/syscalls_windows.cyr's sys_access without its reparse-point branch -> RED 1: axis 5
#       (exit 2, `pe=4194304`: the dangling link's access 0), measured; `_win_access_link` without its
#       -13 -> 0 (a target the follow reached exists) -> no local axis sees it (wine follows a file link
#       to a directory): on cass exit 2, `pe=4194304` (the file link whose target became a directory
#       -13), measured, as the 6.7.20 cxvm (its `_cx_win_access_link`) reads on cass with this fixture
# MU25 (the review of 6.7.21's D5, row 23's directory link whose target became a file) `_win_access_link`
#       without its -20 -> 0 for a DIRECTORY link (lib/syscalls_windows.cyr at 652ce59c4) -> no local
#       axis sees it (wine follows a directory link to a file): on cass exit 2, `pe=4194304` (that
#       link's access -20), measured; this tree's cxvm.exe exits 78, `pe=0`, there
#
# COMPILERS. CC=${CYCC:-build/cycc}; the cx compiler, cxvm (x86 and aarch64), the aarch64 cross
# compiler and the PE cross compiler are built from THIS tree (CYCC_CX / CXVM override the first two).
# Exit 77 = could not run (no compiler at $CC, no timeout(1)); never a SKIP line with exit 0.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
G=cx_host_dispatch
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and wine's own HOME under $T — never the user's ~/.wine. The EXIT teardown
# stops THIS prefix's wineserver and removes its server dir (the pe_last_error_reroute.sh shape).
WP="$T/wp"
WHM="$T/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true
FX=tests/fixtures/cx_host_dispatch.cyr
[ -f "$FX" ] || { echo "FAIL: $G — $FX is missing"; exit 1; }

pass=0
fail=0
skip=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# _build OUT SRC [ENV=VAL] — compile SRC with $CC into OUT; 0 when OUT is non-empty.
_build() {
    _o=$1; _s=$2; shift 2
    _r=0; env "$@" "$CC" < "$_s" > "$_o" 2> "$_o.err" || _r=$?
    chmod +x "$_o" 2>/dev/null || true
    [ "$_r" = 0 ] && [ -s "$_o" ]
}

if [ -n "$CYCC_CX" ]; then CX=$CYCC_CX; else
    CX=$T/cycc_cx
    _build "$CX" src/main_cx.cyr || { echo "FAIL: $G — cannot build the cx compiler from src/main_cx.cyr"; sed -n 1,3p "$CX.err"; exit 1; }
fi
if [ -n "$CXVM" ]; then VM=$CXVM; else
    VM=$T/cxvm
    _build "$VM" programs/cxvm.cyr || { echo "FAIL: $G — cannot build cxvm from programs/cxvm.cyr"; sed -n 1,3p "$VM.err"; exit 1; }
fi
"$CX" < "$FX" > "$T/cxh.cyx" 2> "$T/cxh.err" || true
[ -s "$T/cxh.cyx" ] || { echo "FAIL: $G — the fixture does not build for cx: $(grep -m1 '^error' "$T/cxh.err")"; exit 1; }

# _runrow AXIS WANT OUTFILE RC WHAT DIR — the run exited WANT and printed `cxh lin=0` (77) / `pe=0` (78),
# and left its run directory DIR empty (6.7.21: the open row's cxh_f and the fork row's cxh_child were
# left behind on every host).
_runrow() {
    _line=$(grep -m1 '^cxh ' "$3" | tr -d '\r' || true)
    _mark="lin=0 "
    [ "$2" = 78 ] && _mark="pe=0"
    _left=$(ls -A "$6" 2>/dev/null | paste -sd' ' -)
    if [ "$4" != "$2" ]; then bad "axis $1: $5 exited $4, want $2 ('$_line'; $(grep -m1 '^cxvm:' "$3" || true))"; return; fi
    if [ -n "$_left" ]; then bad "axis $1: $5 left $_left in its run directory"; return; fi
    case "$_line " in *"$_mark"*) ok "axis $1: $5 exits $2 ('$_line')" ;; *) bad "axis $1: $5 exited $2 but printed '$_line'" ;; esac
}

# axis 1 — the native oracle.
mkdir -p "$T/a1"
if _build "$T/nat" "$FX"; then
    rc=0; (cd "$T/a1" && timeout 60 "$T/nat" > "$T/a1.out" 2>&1) || rc=$?
    _runrow 1 77 "$T/a1.out" "$rc" "the fixture built natively (x86_64 Linux, the oracle)" "$T/a1"
else bad "axis 1: the fixture does not build natively: $(grep -m1 '^error' "$T/nat.err")"; fi

# axis 2 — the x86_64 cxvm.
mkdir -p "$T/a2"
rc=0; (cd "$T/a2" && timeout 60 "$VM" < "$T/cxh.cyx" > "$T/a2.out" 2>&1) || rc=$?
_runrow 2 77 "$T/a2.out" "$rc" "the fixture on the x86_64 cxvm" "$T/a2"

# axes 3 / 4 — an aarch64 cxvm under qemu (the aarch64 cross compiler also serves axis 6).
A64=0
if _build "$T/cycc_a64" src/main_aarch64.cyr; then
    A64=1
    "$T/cycc_a64" < programs/cxvm.cyr > "$T/cxvm_a64" 2> "$T/cxvm_a64.err" || true
    chmod +x "$T/cxvm_a64"
fi
if ! command -v qemu-aarch64 > /dev/null 2>&1; then
    echo "  SKIP: axes 3 / 4 — qemu-aarch64 not installed (pi runs the fixture in scripts/cross-os-selfhost.sh)"
    skip=$((skip + 2))
elif [ "$A64" != 1 ]; then bad "axes 3 / 4: cannot build the aarch64 cross compiler from src/main_aarch64.cyr"
elif [ ! -s "$T/cxvm_a64" ]; then bad "axes 3 / 4: the aarch64 cross compiler does not build cxvm: $(sed -n 1p "$T/cxvm_a64.err")"
else
    mkdir -p "$T/a3"
    rc=0; (cd "$T/a3" && timeout 120 qemu-aarch64 "$T/cxvm_a64" < "$T/cxh.cyx" > "$T/a3.out" 2>&1) || rc=$?
    _runrow 3 77 "$T/a3.out" "$rc" "the fixture on the aarch64 cxvm (qemu)" "$T/a3"
    "$CX" < tests/tcyr/crossos/audit_walk_fifo.tcyr > "$T/aw.cyx" 2> "$T/aw.err" || true
    if [ -s "$T/aw.cyx" ]; then
        mkdir -p "$T/a4"
        rc=0; (cd "$T/a4" && timeout 120 qemu-aarch64 "$T/cxvm_a64" < "$T/aw.cyx" > "$T/a4.out" 2>&1) || rc=$?
        a4s=$(grep -m1 '^[0-9]* passed, [0-9]* failed' "$T/a4.out" || true)
        a4n=${a4s%% passed*}
        if [ -z "$a4s" ]; then bad "axis 4: audit_walk_fifo.tcyr on the aarch64 cxvm stopped without a summary (exit $rc; the parent took fork's child branch before 6.7.15)"
        elif [ "$rc" = 0 ] && [ "$a4n" -ge 8 ] && case "$a4s" in *" passed, 0 failed"*) true ;; *) false ;; esac; then
            ok "axis 4: audit_walk_fifo.tcyr on the aarch64 cxvm reaches its summary, every row green ($a4s)"
        else bad "axis 4: audit_walk_fifo.tcyr on the aarch64 cxvm: exit $rc, '$a4s' (want 8+ passed, 0 failed; getdents64 / mknodat / wait4 answered -38 before 6.7.16)"; fi
    else bad "axis 4: audit_walk_fifo.tcyr does not build for cx: $(grep -m1 '^error' "$T/aw.err")"; fi
fi

# _wine DIR IN OUT — the PE cxvm ($T/cxvm.exe) under the private prefix, from DIR, stdin IN, stdout OUT;
# its exit status.
_wine() {
    ( cd "$1" && LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' \
        timeout 180 wine "$T/cxvm.exe" < "$2" > "$3" 2> /dev/null )
}

# axis 5 — a PE cxvm under wine.
WINE=0
if _build "$T/cycc_win" src/main_win.cyr; then
    "$T/cycc_win" < programs/cxvm.cyr > "$T/cxvm.exe" 2> "$T/cxvm_pe.err" || true
    if [ ! -s "$T/cxvm.exe" ]; then bad "axis 5: the PE cross compiler does not build cxvm: $(sed -n 1p "$T/cxvm_pe.err")"
    elif command -v wine > /dev/null 2>&1; then
        WINE=1
        mkdir -p "$T/a5" "$WHM"
        rc=0; _wine "$T/a5" "$T/cxh.cyx" "$T/a5.out" || rc=$?
        _runrow 5 78 "$T/a5.out" "$rc" "the fixture on the PE cxvm (wine)" "$T/a5"
    else
        echo "  SKIP: axis 5 — wine not installed (cass runs the fixture in scripts/cross-os-selfhost.sh)"
        skip=$((skip + 1))
    fi
else bad "axes 5 / 6: cannot build the PE cross compiler from src/main_win.cyr"; fi

# axis 6 — cxvm builds for every host target with no syscall diagnostic.
a6=""
if [ "$A64" = 1 ]; then
    CYRIUS_MACHO_ARM=1 "$T/cycc_a64" < programs/cxvm.cyr > "$T/cxvm_ma" 2> "$T/cxvm_ma.err" || true
    [ -s "$T/cxvm_ma" ] || a6="$a6 [arm64 Mach-O does not build]"
    grep -q 'not routed' "$T/cxvm_ma.err" && a6="$a6 [arm64 Mach-O: $(grep -m1 'not routed' "$T/cxvm_ma.err")]"
else a6="$a6 [no aarch64 cross compiler for the arm64 Mach-O build]"; fi
CYRIUS_MACHO=1 "$CC" < programs/cxvm.cyr > "$T/cxvm_mx" 2> "$T/cxvm_mx.err" || true
[ -s "$T/cxvm_mx" ] || a6="$a6 [x86_64 Mach-O does not build]"
grep -q 'not routed' "$T/cxvm_mx.err" && a6="$a6 [x86_64 Mach-O: $(grep -m1 'not routed' "$T/cxvm_mx.err")]"
if [ -s "$T/cxvm.exe" ]; then
    grep -q 'non-literal number' "$T/cxvm_pe.err" && a6="$a6 [PE: $(grep -m1 'non-literal number' "$T/cxvm_pe.err" | cut -c1-110)]"
else a6="$a6 [PE does not build]"; fi
if [ -z "$a6" ]; then ok "axis 6: cxvm builds for arm64 Mach-O, x86_64 Mach-O and PE with no unrouted or runtime-numbered syscall"
else bad "axis 6:$a6"; fi

# axes 7 / 8 — access answers x86_64 Linux's errno (6.7.20's a14): the staged repro, verbatim, and a file in
# a directory the host refuses, on the x86_64 cxvm and on the PE cxvm under wine.
cat > "$T/acc.cyr" <<'ACC'
var r = syscall(21, "no_such_file_w3cx", 0);
if (r == 0 - 2) { syscall(1, 1, "access -2\n", 10); }
elif (r == 0 - 1) { syscall(1, 1, "access -1\n", 10); }
else { syscall(1, 1, "access other\n", 13); }
syscall(60, 0);
ACC
cat > "$T/deny.cyr" <<'DENY'
# access and open of a file in a directory the host refuses: -13 each, as Linux answers.
var a = syscall(21, "cxh_deny/f", 0);
var o = syscall(2, "cxh_deny/f", 0, 0);
if (a == 0 - 13) { syscall(1, 1, "access -13\n", 11); }
elif (a == 0 - 1) { syscall(1, 1, "access -1\n", 10); }
else { syscall(1, 1, "access other\n", 13); }
if (o == 0 - 13) { syscall(1, 1, "open -13\n", 9); } else { syscall(1, 1, "open other\n", 11); }
syscall(60, 0);
DENY
"$CX" < "$T/acc.cyr" > "$T/acc.cyx" 2> "$T/acc.err" || true
"$CX" < "$T/deny.cyr" > "$T/deny.cyx" 2> "$T/deny.err" || true
ASROOT=0
[ "$(id -u)" = 0 ] && ASROOT=1
# _x86 DIR IN OUT — the x86_64 cxvm from DIR, stdin IN, stdout OUT; its exit status.
_x86() { ( cd "$1" && timeout 60 "$VM" < "$2" > "$3" 2> /dev/null ); }
# _accrow AXIS WHAT RUNNER — the repro prints `access -2` and exits 0; the deny probe, from a directory
# holding cxh_deny/f with cxh_deny at mode 000, prints `access -13` and `open -13` (named SKIP as root).
_accrow() {
    _ax=$1; _what=$2; _run=$3; _d="$T/a$_ax"
    mkdir -p "$_d/cxh_deny" && : > "$_d/cxh_deny/f"
    _rc=0; $_run "$_d" "$T/acc.cyx" "$T/a$_ax.acc" || _rc=$?
    _ra=$(tr -d '\r' < "$T/a$_ax.acc")
    if [ "$_rc" != 0 ] || [ "$_ra" != "access -2" ]; then
        bad "axis $_ax: the staged repro on $_what printed '$_ra' (exit $_rc), want 'access -2' (until 6.7.20 a Windows host's cxvm answered -1)"
        return
    fi
    if [ "$ASROOT" = 1 ]; then
        echo "  SKIP: axis $_ax's refused-directory half — the gate runs as root, whom a mode-000 directory refuses nothing"
        ok "axis $_ax: the staged repro on $_what prints 'access -2'"
        return
    fi
    chmod 000 "$_d/cxh_deny"
    _rc=0; $_run "$_d" "$T/deny.cyx" "$T/a$_ax.deny" || _rc=$?
    chmod 755 "$_d/cxh_deny"
    _rd=$(tr -d '\r' < "$T/a$_ax.deny" | tr '\n' ' ')
    if [ "$_rc" != 0 ] || [ "$_rd" != "access -13 open -13 " ]; then
        bad "axis $_ax: a file in a refused directory on $_what printed '$_rd' (exit $_rc), want 'access -13 open -13'"
        return
    fi
    ok "axis $_ax: the staged repro on $_what prints 'access -2', and a file in a refused directory 'access -13', as its open"
}
if [ -s "$T/acc.cyx" ] && [ -s "$T/deny.cyx" ]; then
    _accrow 7 "the x86_64 cxvm" _x86
    if [ "$WINE" = 1 ]; then _accrow 8 "the PE cxvm (wine)" _wine
    else
        echo "  SKIP: axis 8 — no PE cxvm under wine (cass runs the fixture's access row in scripts/cross-os-selfhost.sh)"
        skip=$((skip + 1))
    fi
else bad "axes 7 / 8: the repro or the refused-directory probe does not build for cx: $(cat "$T/acc.err" "$T/deny.err" | grep -m1 '^error')"; fi

WANT=$((8 - skip))
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: $G — $pass rows ran, want $WANT (a row stopped running)"; exit 1; fi
echo "PASS: $G — $pass/$WANT axes ($skip named SKIP): a cx guest's getpid / getppid / close / kill / dup / lseek / sched_yield / fork / exit_group, open's flags, fcntl's status flags, the path calls (mkdir / stat / symlink / readlink / rename / unlink / rmdir), dup2's self-dup, a failure's errno, kill's signal, F_GETFL's O_LARGEFILE, getdents64 / mknodat / wait4 / poll(NULL, 0, ms) and access's errno (a symlink followed) give the fixture's x86_64-Linux answers on the x86 and aarch64 cxvm (its Windows answers on the PE one) — cxvm serves them through the host's own wrappers, running the call the guest names, not the guest's number"
exit 0
