#!/bin/sh
# cx_guest_syscall_refusal.sh — 6.7.14 (D55, the user 2026-10-16: "cxvm answers -38";
# issues/archived/2026-10-15-cx-untranslated-pointer-wrappers-can-reach-cxvm-image.md). cxvm's syscall opcode
# (0x70) translates read / write / open, serves getrandom / clock_gettime through the host's stdlib,
# serves a short list of SCALAR-ONLY calls through the host's own wrappers (programs/cxvm.cyr
# `_cx_host_sys`; until 6.7.15 they went to the host as the guest's raw number — that renumbering
# defect is tests/gates/codegen/cx_host_dispatch.sh's), and answers every other number -ENOSYS (-38)
# without reaching the host.
#
# THE DEFECT. Every other number went to the host kernel with the guest's raw register values. Until
# 6.7.12 a guest address was below 1 MiB, which a static Linux cxvm never maps, so a pointer-taking
# call failed with -EFAULT; the 8 MiB guest (6.7.12, D12) overlaps cxvm's own link addresses on a
# Linux host (text 0x400000, data 0x600000). The filed repro `cyr_munmap(4194304, 65536)` unmapped
# cxvm's code (exit 139), and `syscall(5, 1, 6291712)` — fstat into guest 0x600100 — SUCCEEDED,
# writing a 144-byte struct stat over cxvm's globals (exit 100), while the same call at guest
# 0x700000 answered -14 (exit 86).
#
# ROWS (the cx leg runs in $T; a `cxvm:` fault line fails any cx row):
#   R1  the filed munmap repro verbatim: cx prints "after munmap" and exits 38 (it was 139)
#   R2  `var r = syscall(5, 1, 6291712); syscall(60, 100 + r);` on cx: 62 (it was 100)
#   R3  the same fstat at guest 0x700000: 62 (it was 86)
#   R4  every untranslated pointer-taking call answers exactly -38 on cx, through the stdlib wrapper
#       where there is one (a bitmask; 0 = all): cyr_munmap, cyr_mprotect, sys_lstat, sys_statfs (the
#       yukti crossos file's cx statfs arm is this answer), sys_nanosleep, sys_chmod, a raw mmap(9), a raw
#       uname(63), poll(7) with a pollfd (6.7.16: poll is served as poll(NULL, 0, ms) only; wait4 stood
#       here until it was served), futex(202), fcntl(fd, F_GETLK, buf) — fcntl passes only its
#       scalar commands — and execve(59) / execveat(322) (6.7.20's a6: cxvm serves no exec on any host,
#       so a program a guest's path_which finds is never run by cxvm; bits 2048 / 4096)
#   R5  the scalar-only controls give the HOST's answer on both legs (a bitmask; 0 = all):
#       getpid() > 0, getppid() > 0, close(-1) == -9, kill(getpid(), 0) == 0, dup(-1) == -9,
#       fsync(-1) == -9, fcntl(1, F_GETFL) >= 0, flock(-1, LOCK_SH) == -9 (the uid getters: the
#       uid_identity rows of cx_auto_call_main.sh)
#   R6  the translated / served calls still work on both legs: open + write + lseek + read back a
#       file in the cwd, close, getrandom(16) == 16, clock_gettime(REALTIME) == 0 with tv_sec > 0
#   R7  (6.7.15; issues/archived/2026-10-16-cx-crossos-mkdir-symlink-rows-fail-and-no-gate-runs-them.md) the path
#       calls are served on both legs: mkdir, stat (S_IFDIR / S_IFREG, st_size, st_mtime at the x86
#       offsets), symlink, readlink, rename, unlink (raw and the stdlib's sys_unlink), rmdir
#   R7u (6.8.7) sys_umask is served on both legs, by the file it shapes: a file created 0666 under a mask of 0077 is
#       0600, the call answers the mask before it, and the old one goes back
#   R8  (6.7.15) on cx a path or buffer outside the guest answers -EFAULT without reaching the host:
#       mkdir at the null page, stat's / readlink's buffer past the segment, rename's second path
#   R9  (6.7.16; issues/archived/2026-10-18-cx-audit-walk-fifo-getdents-mknodat-refused.md) the directory, FIFO
#       and child calls are served on both legs (a bitmask; 0 = all): sleep_ms(60) sleeps (lib/chrono.cyr's
#       cx arm, poll(NULL, 0, ms) — a no-op on cx until 6.7.16), sys_mknodat makes a FIFO in a fresh
#       directory, getdents64 lists it with DT_FIFO beside "." and "..", sys_waitpid reaps a child that
#       exited 7 (status 0x700), and wait4 with a struct rusage reaps one killed by SIGUSR1 (signal 10)
#   R10 (6.7.16) on cx their buffers and paths outside the guest answer -EFAULT without reaching the
#       host: wait4's status and its rusage past the segment, getdents64's buffer past it, mknodat's
#       path at the null page
#   (R4 named stat and mkdir among the -38 calls until 6.7.15; lstat and chmod stand there now; its
#   bit 256 was wait4(61) until 6.7.16)
# Anti-vacuous: R1-R3 are the filed values (each was something else before); R5 runs natively as its
# oracle and fails if the dispatch refused a listed call; R4 bit 1024 fails if the fcntl command
# check passed a lock command to the host (-9 from the bad fd, not -38).
#
# MUTATION LEDGER (6.7.14, re-measured on the 6.7.15 dispatch; the real tree green 8/8):
#   MU1 `_cx_host_linux`'s closing -38 back to the guest's number (`return syscall(sn, a, b, c)`, the
#       6.7.13 pass-through) -> RED 4: R1 cx (exit 139, no "after munmap"), R2 (100), R3 (86), R4
#       (139 twice: its first call unmaps cxvm's own text, as the filed repro does)
#   MU2 `_cx_host_posix` answering -38 for every number (as on Windows) -> RED 1: R5 cx (exit 154:
#       getppid, kill, dup, flock answered -38)
#   MU3 `_cx_host_fcntl` passing every command (its closing -38 -> `sys_fcntl(fd, cmd, arg)`) -> RED 1:
#       R4 cx (bit 1024: F_GETLK on a bad fd answered -9 from the host)
# MUTATION LEDGER (6.7.15, the path calls; the real tree green 11/11):
#   MP1 the cxvm before the path calls (every path call -38) -> RED 2: R7 cx (exit 255), R8 (exit 15:
#       -38 where -14 is due)
#   MP2 lib/syscalls_x86_64_linux.cyr's 6.7.12 cx arm in sys_unlink restored -> RED 1: R7 cx (exit 64)
# MUTATION LEDGER (6.7.16, the directory, FIFO and child calls; the real tree green 14/14):
#   MW1 the cxvm before them (86dafdc49's programs/cxvm.cyr, as CXVM) -> RED 2: R9 cx (exit 31: no
#       sleep, mknodat / getdents64 / both wait4 -38), R10 (exit 15: -38 where -14 is due)
#   MW2 cxvm's poll (7) arm dropped (as CXVM) -> RED 1: R9 cx (exit 1, sleep_ms(60) returned at once)
#   MW3 lib/chrono.cyr's sleep_ms without its cx arm (a no-op, the 6.7.15 body; a scratch copy of
#       the tree) -> RED 1: R9 cx (exit 1)
#   (wait4's status map is the identity on a Linux host; the ecb / ach legs' fixture row 15 holds it)
# MUTATION LEDGER (6.7.20, a6 — R4's execve bit; the real tree green 14/14):
#   ME1 `_cx_host_linux` passing execve (59) to the host (`syscall(SYS_EXECVE, a, b, c)`) -> RED 1: R4 cx
#       (high bits 8: the guest's pointers reached the host, -14); ME2 the same for execveat (322) -> RED 1:
#       R4 cx (high bits 16)
#
# 6.8.7, R7u. Re-runnable (`cyrius run programs/dev/mutate.cyr tests/gates/codegen/cx_guest_syscall_refusal.sh`):
# mutant: cx_umask_not_served programs/cxvm.cyr _cx_host_call "if (sn == 95) { return sys_umask(a); }" => "" -> "R7u sys_umask"
# mutant: cx_umask_only_answers programs/cxvm.cyr _cx_host_call "if (sn == 95) { return sys_umask(a); }" => "if (sn == 95) { return a; }" -> "R7u sys_umask"
#
# COMPILERS. CC=${CYCC:-build/cycc} builds the native legs and — unless CYCC_CX is set — the cx
# compiler from THIS tree's src/main_cx.cyr, and cxvm from programs/cxvm.cyr (CXVM overrides it).
# Exit 77 = could not run (no compiler at $CC, no timeout(1)); never a SKIP line with exit 0.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
G=cx_guest_syscall_refusal
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

if [ -n "$CYCC_CX" ]; then
    [ -x "$CYCC_CX" ] || { echo "FAIL: $G — CYCC_CX=$CYCC_CX is not executable"; exit 1; }
    CX=$CYCC_CX
else
    CX=$T/cycc_cx
    "$CC" < src/main_cx.cyr > "$CX" 2> "$T/eb"; chmod +x "$CX"
    [ -s "$CX" ] || { echo "FAIL: $G — cannot build the cx compiler from src/main_cx.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi
if [ -n "$CXVM" ]; then
    [ -x "$CXVM" ] || { echo "FAIL: $G — CXVM=$CXVM is not executable"; exit 1; }
    VM=$CXVM
else
    VM=$T/cxvm
    "$CC" < programs/cxvm.cyr > "$VM" 2> "$T/eb"; chmod +x "$VM"
    [ -s "$VM" ] || { echo "FAIL: $G — cannot build cxvm from programs/cxvm.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# build_run LEG SRC OUT — compile SRC for LEG (native / cx) and run it in $T; RC = its exit (or
# "nobuild"), its stdout + stderr in OUT.
build_run() {
    RC=0
    if [ "$1" = native ]; then
        "$CC" < "$2" > "$T/n.bin" 2> "$T/n.err" || RC=nobuild
        [ -s "$T/n.bin" ] || RC=nobuild
        [ "$RC" = nobuild ] && { cp "$T/n.err" "$3"; return; }
        chmod +x "$T/n.bin"; (cd "$T" && timeout 60 ./n.bin > "$3" 2>&1) || RC=$?
    else
        "$CX" < "$2" > "$T/c.cyx" 2> "$T/c.err" || RC=nobuild
        [ -s "$T/c.cyx" ] || RC=nobuild
        [ "$RC" = nobuild ] && { cp "$T/c.err" "$3"; return; }
        (cd "$T" && timeout 60 "$VM" < c.cyx > "$3" 2>&1) || RC=$?
    fi
}

# cxrow NAME WANT MARKER WHAT — the cx leg of $T/NAME.cyr exits WANT, prints MARKER (when set) and no
# `cxvm:` fault line.
cxrow() {
    build_run cx "$T/$1.cyr" "$T/$1.c.out"
    if [ "$RC" = nobuild ]; then bad "$4 (cx): does not build: $(grep -m1 '^error' "$T/$1.c.out")"; return; fi
    if [ "$RC" != "$2" ]; then bad "$4 (cx): exit $RC, want $2 $(grep -m1 '^cxvm:' "$T/$1.c.out")"; return; fi
    if grep -q '^cxvm:' "$T/$1.c.out"; then bad "$4 (cx): exit $RC, but cxvm faulted: $(grep -m1 '^cxvm:' "$T/$1.c.out")"; return; fi
    if [ -n "$3" ] && ! grep -qx "$3" "$T/$1.c.out"; then bad "$4 (cx): exit $RC, but '$3' was not printed"; return; fi
    ok "$4 (cx): exit $RC"
}
# bothrow NAME WANT WHAT — native (the oracle) and cx each exit WANT.
bothrow() {
    build_run native "$T/$1.cyr" "$T/$1.n.out"
    if [ "$RC" = "$2" ]; then ok "$3 (native): exit $RC"; else bad "$3 (native): exit $RC, want $2"; fi
    cxrow "$1" "$2" "" "$3"
}

# R1 the filed repro, verbatim (the issue's Reproduction).
printf 'include "lib/syscalls.cyr"\ninclude "lib/mmap.cyr"\nvar r = cyr_munmap(4194304, 65536);\nsyscall(1, 1, "after munmap\\n", 13);\nsyscall(60, 0 - r);\n' > "$T/r1.cyr"
cxrow r1 38 "after munmap" "R1 the filed repro: cyr_munmap(0x400000, 65536) answers -38 and cxvm lives (it was 139)"
# R2 / R3 the filed fstat line, inside cxvm's data segment and past it.
printf 'var r = syscall(5, 1, 6291712); syscall(60, 100 + r);\n' > "$T/r2.cyr"
cxrow r2 62 "" "R2 fstat(1, guest 0x600100) answers -38 (it was 0: a struct stat over cxvm's globals)"
printf 'var r = syscall(5, 1, 7340032); syscall(60, 100 + r);\n' > "$T/r3.cyr"
cxrow r3 62 "" "R3 fstat(1, guest 0x700000) answers -38 (it was -14)"

# R4 every pointer-taking call answers exactly -38 on cx.
cat > "$T/r4.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/mmap.cyr"
var buf[4096];
var ts[16];
store64(&ts, 0);
store64(&ts + 8, 1000);
var bad = 0;
if (cyr_munmap(4194304, 65536) != 0 - 38) { bad = bad | 1; }
if (cyr_mprotect(4194304, 4096, 1) != 0 - 38) { bad = bad | 2; }
if (sys_lstat(".", &buf) != 0 - 38) { bad = bad | 4; }
if (sys_statfs(".", &buf) != 0 - 38) { bad = bad | 8; }
if (sys_nanosleep(&ts, 0) != 0 - 38) { bad = bad | 16; }
if (sys_chmod("_cx_r4_never", 448) != 0 - 38) { bad = bad | 32; }
if (syscall(9, 0, 4096, 3, 34, 0 - 1) != 0 - 38) { bad = bad | 64; }
if (syscall(63, &buf) != 0 - 38) { bad = bad | 128; }
if (syscall(7, &buf, 1, 0) != 0 - 38) { bad = bad | 256; }
if (syscall(202, &buf, 0, 1) != 0 - 38) { bad = bad | 512; }
if (syscall(72, 0 - 1, 5, &buf) != 0 - 38) { bad = bad | 1024; }
if (syscall(59, "/bin/true", &buf, 0) != 0 - 38) { bad = bad | 2048; }
if (syscall(322, 0 - 100, "/bin/true", &buf, 0, 0) != 0 - 38) { bad = bad | 4096; }
EOF
# 13 bits do not fit one exit code: one run exits the low byte, a second the high bits.
cp "$T/r4.cyr" "$T/r4h.cyr"
echo 'syscall(60, bad & 255);' >> "$T/r4.cyr"
echo 'syscall(60, bad >> 8);' >> "$T/r4h.cyr"
build_run cx "$T/r4.cyr" "$T/r4.c.out"; lo=$RC
build_run cx "$T/r4h.cyr" "$T/r4h.c.out"; hi=$RC
if [ "$lo" = 0 ] && [ "$hi" = 0 ] && ! grep -q '^cxvm:' "$T/r4.c.out" "$T/r4h.c.out"; then
    ok "R4 (cx): munmap, mprotect, lstat, statfs, nanosleep, chmod, mmap, uname, poll with a pollfd, futex, fcntl(F_GETLK), execve and execveat each answer -38"
else bad "R4 (cx): low bits $lo, high bits $hi (1 munmap, 2 mprotect, 4 lstat, 8 statfs, 16 nanosleep, 32 chmod, 64 mmap, 128 uname; high: 1 poll with a pollfd, 2 futex, 4 fcntl F_GETLK, 8 execve, 16 execveat) $(grep -m1 '^cxvm:' "$T/r4.c.out" "$T/r4h.c.out")"; fi

# R5 the scalar-only controls: the host's answer on both legs.
cat > "$T/r5.cyr" <<'EOF'
var bad = 0;
var me = syscall(39);
if (me <= 0) { bad = bad | 1; }
if (syscall(110) <= 0) { bad = bad | 2; }
if (syscall(3, 0 - 1) != 0 - 9) { bad = bad | 4; }
if (syscall(62, me, 0) != 0) { bad = bad | 8; }
if (syscall(32, 0 - 1) != 0 - 9) { bad = bad | 16; }
if (syscall(74, 0 - 1) != 0 - 9) { bad = bad | 32; }
if (syscall(72, 1, 3, 0) < 0) { bad = bad | 64; }
if (syscall(73, 0 - 1, 1) != 0 - 9) { bad = bad | 128; }
syscall(60, bad);
EOF
bothrow r5 0 "R5 getpid, getppid, close(-1), kill(pid, 0), dup(-1), fsync(-1), fcntl(F_GETFL), flock(-1) give the host's answer"

# R6 the translated and served calls still work.
cat > "$T/r6.cyr" <<'EOF'
var bad = 0;
var fd = syscall(2, "_cx_r6.bin", 66, 384);
if (fd < 0) { bad = bad | 1; }
if (syscall(1, fd, "cx-r6-data", 10) != 10) { bad = bad | 2; }
if (syscall(8, fd, 0, 0) != 0) { bad = bad | 4; }
var rb[16];
if (syscall(0, fd, &rb, 10) != 10) { bad = bad | 8; }
if (load8(&rb + 9) != 97) { bad = bad | 8; }
if (syscall(3, fd) != 0) { bad = bad | 16; }
var g[16];
if (syscall(318, &g, 16, 0) != 16) { bad = bad | 32; }
var ts[16];
if (syscall(228, 0, &ts) != 0) { bad = bad | 64; }
if (load64(&ts) <= 0) { bad = bad | 64; }
syscall(60, bad);
EOF
rm -f "$T/_cx_r6.bin"; bothrow r6 0 "R6 open / write / lseek / read / close, getrandom and clock_gettime work"

# R7 the path calls are served (6.7.15): mkdir, stat (a directory, then a 7-byte file: S_IFDIR /
# S_IFREG, st_size, st_mtime in the guest's x86-Linux struct), symlink, readlink, rename, unlink —
# raw, and through the stdlib's sys_unlink, whose cx arm answered -38 from 6.7.12 — and rmdir.
cat > "$T/r7.cyr" <<'EOF'
include "lib/syscalls.cyr"
var bad = 0;
syscall(87, "_cx_r7_l");
syscall(87, "_cx_r7_f");
syscall(87, "_cx_r7_g");
syscall(84, "_cx_r7_d");
if (syscall(83, "_cx_r7_d", 448) != 0) { bad = bad | 1; }
var st[144];
if (syscall(4, "_cx_r7_d", &st) != 0) { bad = bad | 2; }
if ((load32(&st + 24) & 61440) != 16384) { bad = bad | 2; }
var fd = syscall(2, "_cx_r7_f", 577, 420);
syscall(1, fd, "cx-r7-x", 7);
syscall(3, fd);
if (syscall(4, "_cx_r7_f", &st) != 0) { bad = bad | 4; }
if ((load32(&st + 24) & 61440) != 32768) { bad = bad | 4; }
if (load64(&st + 48) != 7 || load64(&st + 88) <= 0) { bad = bad | 4; }
if (syscall(88, "_cx_r7_f", "_cx_r7_l") != 0) { bad = bad | 8; }
var lb[32];
if (syscall(89, "_cx_r7_l", &lb, 32) != 8) { bad = bad | 16; }
if (load8(&lb + 7) != 102) { bad = bad | 16; }
if (syscall(82, "_cx_r7_f", "_cx_r7_g") != 0) { bad = bad | 32; }
if (syscall(87, "_cx_r7_l") != 0 || sys_unlink("_cx_r7_g") != 0) { bad = bad | 64; }
if (syscall(84, "_cx_r7_d") != 0) { bad = bad | 128; }
syscall(60, bad);
EOF
bothrow r7 0 "R7 mkdir, stat (mode, size, mtime at the x86-Linux offsets), symlink, readlink, rename, unlink, rmdir work"

# R7u the mask is the runner's, whose files the guest's are (6.8.7): a bitmask, 0 = all.
cat > "$T/r7u.cyr" <<'EOF'
include "lib/syscalls.cyr"
var bad = 0;
var st[144];
sys_unlink("_cx_r7_u");
var was = sys_umask(63);
var fd = sys_open("_cx_r7_u", 193, 438);
if (fd < 0) { bad = bad | 1; }
sys_close(fd);
if (syscall(4, "_cx_r7_u", &st) != 0) { bad = bad | 2; }
if ((load32(&st + 24) & 511) != 384) { bad = bad | 4; }
if (sys_umask(was) != 63) { bad = bad | 8; }
if (sys_umask(was) != was) { bad = bad | 16; }
if (sys_unlink("_cx_r7_u") != 0) { bad = bad | 32; }
syscall(60, bad);
EOF
bothrow r7u 0 "R7u sys_umask answers the old mask and shapes the mode of a new file"

# R8 a path call's path or buffer that leaves the guest segment answers -EFAULT without reaching
# the host (a bitmask; 0 = all): mkdir at the null page, stat's 144-byte buffer and readlink's
# buffer past the segment's end, rename's second path at the null page.
cat > "$T/r8.cyr" <<'EOF'
var bad = 0;
if (syscall(83, 4, 448) != 0 - 14) { bad = bad | 1; }
if (syscall(4, ".", 8388600) != 0 - 14) { bad = bad | 2; }
if (syscall(89, ".", 8388600, 64) != 0 - 14) { bad = bad | 4; }
if (syscall(82, "_cx_r8_never", 4) != 0 - 14) { bad = bad | 8; }
syscall(60, bad);
EOF
cxrow r8 0 "" "R8 mkdir / stat / readlink / rename with a path or buffer outside the guest answer -14"

# R9 the directory, FIFO and child calls are served (6.7.16): a bitmask, 0 = all.
cat > "$T/r9.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/chrono.cyr"
var bad = 0;
var t0 = clock_now_ns();
sleep_ms(60);
if (clock_now_ns() - t0 < 50000000) { bad = bad | 1; }
syscall(87, "_cx_r9_d/p");
syscall(84, "_cx_r9_d");
if (syscall(83, "_cx_r9_d", 448) != 0) { bad = bad | 2; }
if (sys_mknodat(AT_FDCWD, "_cx_r9_d/p", 4096 | 384, 0) != 0) { bad = bad | 2; }
var fd = syscall(2, "_cx_r9_d", 65536, 0);
var b[512];
var n = syscall(217, fd, &b, 512);
syscall(3, fd);
var seen = 0;
var pos = 0;
while (pos < n) {
    var nm = &b + pos + 19;
    if (load8(nm) == 112 && load8(nm + 1) == 0 && load8(&b + pos + 18) == 1) { seen = seen | 1; }
    if (load8(nm) == 46 && load8(nm + 1) == 0) { seen = seen | 2; }
    if (load8(nm) == 46 && load8(nm + 1) == 46 && load8(nm + 2) == 0) { seen = seen | 4; }
    pos = pos + load16(&b + pos + 16);
}
if (n <= 0 || seen != 7) { bad = bad | 4; }
var st[8];
store64(&st, 0);
var pid = sys_fork();
if (pid == 0) { sys_exit(7); }
if (sys_waitpid(pid, &st, 0) != pid || load32(&st) != 0x700) { bad = bad | 8; }
pid = sys_fork();
if (pid == 0) { sys_kill(sys_getpid(), 10); sys_exit(0); }
var ru[144];
if (syscall(61, pid, &st, 0, &ru) != pid || (load32(&st) & 127) != 10) { bad = bad | 16; }
syscall(87, "_cx_r9_d/p");
syscall(84, "_cx_r9_d");
syscall(60, bad);
EOF
bothrow r9 0 "R9 sleep_ms sleeps, mknodat makes a FIFO, getdents64 lists it, wait4 / sys_waitpid reap with the child's status"

# R10 their buffers and paths outside the guest answer -EFAULT on cx (6.7.16): a bitmask, 0 = all.
cat > "$T/r10.cyr" <<'EOF'
var bad = 0;
if (syscall(61, 0 - 1, 8388606, 1, 0) != 0 - 14) { bad = bad | 1; }
if (syscall(61, 0 - 1, 0, 1, 8388600) != 0 - 14) { bad = bad | 2; }
if (syscall(217, 0, 8388600, 64) != 0 - 14) { bad = bad | 4; }
if (syscall(259, 0 - 100, 4, 4480, 0) != 0 - 14) { bad = bad | 8; }
syscall(60, bad);
EOF
cxrow r10 0 "" "R10 wait4's status / rusage, getdents64's buffer and mknodat's path outside the guest answer -14"

WANT=16
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: $G — $pass rows ran, want $WANT (a row stopped running)"; exit 1; fi
echo "PASS: $G — $pass/$WANT rows: cxvm answers a guest syscall it neither translates nor lists as scalar-only -38 without reaching the host (the filed munmap repro lives and exits 38, fstat into cxvm's data segment 62, every pointer-taking wrapper -38), the scalar-only calls and the translated ones keep the host's answer, umask is the runner's own (R7u), and getdents64 / mknodat / wait4 / poll(NULL, 0, ms) are served with their buffers checked (R9-R10)"
exit 0
