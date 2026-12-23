#!/bin/sh
# Gate: a Linux executable started SET-ID with fd 0, 1 or 2 closed opens /dev/null on it before any
# program code runs, so the first file it opens never becomes its stderr (6.7.22).
#
# THE BUG (issues/archived/2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start.md, sakshi 2.6.1's
# P(-1) audit). Nothing before a cyrius program's top-level code looked at fds 0 - 2. An unprivileged user
# who ran a set-id program with `2>&-` got its diagnostics written into the first file it opened, with the
# program's privileges. glibc and musl close that for a set-id exec; a cyrius executable has no libc.
# THE FIX. The landing reads AT_SECURE from the auxv on the entry stack and, only when it is set, opens
# /dev/null on each closed std fd (write-only for 0, read-only for 1 and 2, as glibc does), or exits 127.
# x86_64: src/backend/x86/secure_start.cyr, one copy of the bytes for `_x86_landing` and for cyrld's `_start`;
# aarch64 and riscv64: ESECURE_STD_FDS, for the cross and the native driver. CHANGELOG [6.7.22], [6.8.1]
#
# ROWS (Linux only; anything else is a named SKIP, exit 77)
#   A   an ORDINARY start is as it was: the filed repro exits 3 with an empty file, and 2 with LOG LINE in
#       the file when started with 2>&-, as under libc; its start issues no syscall of its own (qemu -strace:
#       no fcntl, one open), on x86_64, aarch64 and cyrld-linked; and a program that never sets an exit value
#       still exits 0, what the kernel starts rax / x0 as (the check's walk must not leave an address there)
#   B   a REAL set-id exec of the filed repro, verbatim: started with fd 2, 1, 0 and all three closed the
#       open returns 3 and the file stays empty (2, 1, 0 and 0 before, LOG LINE in the first and the last);
#       with no fd to be had (ulimit -n 2, fd 2 closed) it exits 127 and writes nothing. Built by cycc, as
#       --pie, and as an `object;` module linked by cyrld
#   C   aarch64, under qemu: tests/tcyr/crossos/secure_start_std_fds.tcyr, which forges the secure start (a
#       set-id qemu is itself a glibc program: it reopens the fds before the guest runs). The native
#       driver writes the cross driver's bytes
#   R   riscv64, under qemu: the same file, the same way; a start that is not secure issues no syscall of its own
#       and exits 0 when no exit value is set
#   D   the code is in an executable only: not in an object;, shared; or kernel; output
#   M   re-run here, each from a scratch copy of the tree: the x86 landing's call deleted -> B's repro is
#       back to 2 and LOG LINE; cyrld's copy loop emptied -> the linked repro the same; the aarch64
#       driver's call deleted -> C's file fails its five secure rows; the riscv64 driver's -> R's file does,
#       and no executable holds the code
#
# HOW B IS SET-ID. First choice a private user namespace (the repro owned by its uid 0, mode 4755, on its
# own tmpfs, run as its uid 1); else the repro set-gid to one of this user's supplementary groups, in the
# mktemp dir, which needs no privilege but a scratch dir that is not nosuid. A probe that exits with
# AT_SECURE decides which one is real here; neither -> a named SKIP. Nothing is written inside the tree.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
. tests/gates/drivers.inc
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
G=secure_exec_reopens_std_fds
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (the Linux landing)"; exit 77; fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0
fails=0
skips=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
skip() { echo "  SKIP: $1"; skips=1; }
# $1 compiler, $2 source, $3 output: "yes" or why not.
build() {
    rc=0
    $1 < "$2" > "$3" 2> "$3.err" || rc=$?
    chmod +x "$3" 2>/dev/null
    if [ "$rc" = 0 ] && [ -s "$3" ]; then echo yes; else echo "no (rc $rc: $(grep -v 'unreachable fns' "$3.err" | tr '\n' ' ' | cut -c1-200))"; fi
}

N=2026-12-07-runtime-does-not-reopen-closed-std-fds-at-start
REPRO=
for f in "docs/development/issues/repros/$N.cyr" "docs/development/issues/archived/repros/$N.cyr"; do
    [ -f "$f" ] && REPRO=$f
done
[ -n "$REPRO" ] || { echo "FAIL: $G: the filed repro $N.cyr is gone"; exit 1; }

# Run $1 in this (writable) directory with the std fds named in $2 closed, under `ulimit -n $3` when it
# is not empty; print its exit status and what it left in ./fd2-out.txt.
cat > "$D/one.sh" <<'EOF'
rm -f fd2-out.txt
rc=0
(
    exec 1> /dev/null 2> /dev/null
    case $2 in *0*) exec 0<&- ;; esac
    case $2 in *1*) exec 1>&- ;; esac
    case $2 in *2*) exec 2>&- ;; esac
    if [ -n "$3" ]; then ulimit -n "$3"; fi    # last: a shell cannot redirect under it
    exec "$1"
) || rc=$?
echo "exit=$rc file=$(cat fd2-out.txt 2> /dev/null)"
EOF
mkdir -p "$D/o"
plain() { ( cd "$D/o" && sh "$D/one.sh" "$1" "$2" "${3:-}" ); }
# The two set-id routes: $1 program, $2 the fds to close, $3 a ulimit -n or "".
route_ns() {
    unshare --map-auto --map-root-user --mount sh -c '
        mount -t tmpfs -o mode=0777 cyrius-std-fds /mnt || exit 1
        cp "$1" /mnt/p && cp "$4" /mnt/one.sh && chmod 644 /mnt/one.sh && chmod 4755 /mnt/p || exit 1
        cd /mnt && exec setpriv --reuid=1 --regid=1 --clear-groups sh /mnt/one.sh /mnt/p "$2" "$3"' \
        sh "$1" "$2" "$3" "$D/one.sh" 2>&1
}
route_sgid() {
    cp "$1" "$D/o/p" && chgrp "$G2" "$D/o/p" && chmod 2755 "$D/o/p" || return 1
    ( cd "$D/o" && sh "$D/one.sh" "$D/o/p" "$2" "$3" ) 2>&1
    rm -f "$D/o/p"
}
cat > "$D/sec.cyr" <<'EOF'
include "lib/syscalls.cyr"
var s = auxv_get(23);
syscall(SYS_EXIT, s);
EOF
check "the AT_SECURE probe builds" yes "$(build "$CC" "$D/sec.cyr" "$D/sec")"
check "an ordinary start has AT_SECURE 0" "exit=0 file=" "$(plain "$D/sec" "")"
ROUTE=
G2=$(id -G | tr ' ' '\n' | grep -vx "$(id -g)" | head -1)
if [ -d /mnt ] && command -v setpriv > /dev/null 2>&1 && [ "$(route_ns "$D/sec" "" "" 2>&1)" = "exit=1 file=" ]; then
    ROUTE=route_ns; echo "  set-id route: a setuid file in a private user namespace (AT_SECURE 1)"
elif [ -n "$G2" ] && [ "$(route_sgid "$D/sec" "" "" 2>&1)" = "exit=1 file=" ]; then
    ROUTE=route_sgid; echo "  set-id route: set-gid to this user's supplementary group $G2 (AT_SECURE 1)"
fi

# ---- A: an ordinary start, and the builds --------------------------------------------------------
check "cycc builds the filed repro" yes "$(build "$CC" "$REPRO" "$D/r")"
check "... as --pie" yes "$(build "env CYRIUS_PIE=1 $CC" "$REPRO" "$D/rpie")"
{ echo 'object;'; cat "$REPRO"; } > "$D/ro.cyr"
check "cyrld builds" yes "$(build "$CC" programs/cyrld.cyr "$D/cyrld")"
check "the filed repro builds as an object;" yes "$(build "$CC" "$D/ro.cyr" "$D/ro.o")"
rc=0; "$D/cyrld" -o "$D/rld" "$D/ro.o" > "$D/ld.out" 2>&1 || rc=$?
check "cyrld links it" 0 "$rc"
for b in r rpie rld; do
    check "A $b: an ordinary start" "exit=3 file=" "$(plain "$D/$b" "")"
    check "A $b: an ordinary start with 2>&- keeps libc's behaviour" "exit=2 file=LOG LINE" "$(plain "$D/$b" 2)"
done
printf 'fn f(): i64 { return 3; }\n' > "$D/nx.cyr"
{ echo 'object;'; cat "$D/nx.cyr"; } > "$D/nxo.cyr"
check "A a program with no exit value builds (cycc, --pie, object;)" "yes yes yes" \
    "$(build "$CC" "$D/nx.cyr" "$D/nx") $(build "env CYRIUS_PIE=1 $CC" "$D/nx.cyr" "$D/nxpie") $(build "$CC" "$D/nxo.cyr" "$D/nxo.o")"
rc=0; "$D/cyrld" -o "$D/nxld" "$D/nxo.o" > "$D/ld.out" 2>&1 || rc=$?
check "A cyrld links it" 0 "$rc"
for b in nx nxpie nxld; do check "A $b: no exit value set exits 0" "exit=0 file=" "$(plain "$D/$b" "")"; done
# The syscalls of an ordinary start, names only, in order.
trace() { ( cd "$D/o" && "$1" -strace "$2" 2>&1 ) | sed -n 's/^[0-9]* \([a-z0-9_]*\)(.*/\1/p' | sed 's/^openat$/open/' | tr '\n' ' '; }
if command -v qemu-x86_64 > /dev/null 2>&1; then
    for b in r rld; do check "A $b: an ordinary start adds no syscall" "open write close exit " "$(trace qemu-x86_64 "$D/$b")"; done
else
    skip "A — qemu-x86_64 not found (the x86_64 syscall count)"
fi

# ---- B: a real set-id exec -----------------------------------------------------------------------
if [ -n "$ROUTE" ]; then
    for b in r rpie rld; do
        for c in 2 1 0 012; do
            check "B $b set-id, fd $c closed: the open returns 3, the file stays empty" "exit=3 file=" "$($ROUTE "$D/$b" $c "")"
        done
        check "B nx${b#r} set-id, fd 2 closed, no exit value set: 0" "exit=0 file=" "$($ROUTE "$D/nx${b#r}" 2 "")"
        check "B $b set-id, nothing closed" "exit=3 file=" "$($ROUTE "$D/$b" "" "")"
        check "B $b set-id, fd 2 closed and no fd to be had: 127, nothing ran" "exit=127 file=" "$($ROUTE "$D/$b" 2 2)"
    done
else
    skip "B — no set-id exec here: no user namespace with subordinate ids (or no setpriv, no /mnt), and no supplementary group on a scratch dir without nosuid (TMPDIR=${TMPDIR:-/tmp})"
fi

# ---- C: aarch64 ----------------------------------------------------------------------------------
T=tests/tcyr/crossos/secure_start_std_fds.tcyr
check "the aarch64 cross compiler builds" yes "$(build "$CC" src/main_aarch64.cyr "$D/cca")"
if command -v qemu-aarch64 > /dev/null 2>&1; then
    check "C the forged secure start builds for aarch64" yes "$(build "$D/cca" "$T" "$D/ta")"
    rc=0; timeout 120 qemu-aarch64 "$D/ta" > "$D/ta.out" 2>&1 || rc=$?
    check "C aarch64: every row of $T" "0 15 passed, 0 failed (15 total)" "$rc $(tail -1 "$D/ta.out")"
    check "C the filed repro builds for aarch64" yes "$(build "$D/cca" "$REPRO" "$D/ra")"
    check "C aarch64: an ordinary start adds no syscall" "open write close exit " "$(trace qemu-aarch64 "$D/ra")"
    check "C a program with no exit value builds for aarch64" yes "$(build "$D/cca" "$D/nx.cyr" "$D/nxa")"
    rc=0; qemu-aarch64 "$D/nxa" || rc=$?
    check "C aarch64: no exit value set exits 0" 0 "$rc"
    check "C the native aarch64 compiler builds" yes "$(build "$D/cca" src/main_aarch64_native.cyr "$D/ccn")"
    check "C and compiles the repro under qemu" yes "$(build "qemu-aarch64 $D/ccn" "$REPRO" "$D/rn")"
    rc=0; cmp -s "$D/ra" "$D/rn" || rc=$?
    check "C the native driver writes the cross driver's bytes" 0 "$rc"
else
    skip "C — qemu-aarch64 not found"
fi

# ---- R: riscv64 ----------------------------------------------------------------------------------
printf 'var x = 3;\nsyscall(60, x);\n' > "$D/rx3.cyr"
printf 'struct P { a; b; }\n' > "$D/rx0.cyr"
check "the riscv64 compiler builds" yes "$(build "$CC" src/main_riscv64.cyr "$D/ccr")"
check "R a program that exits 3, and one that sets no exit value, build for riscv64" "yes yes" \
    "$(build "$D/ccr" "$D/rx3.cyr" "$D/rx3") $(build "$D/ccr" "$D/rx0.cyr" "$D/rx0")"
rforged() {   # rforged <compiler> <out> <label> <want>: the forged secure start, or the reason there is none yet
    built=$(build "$1" "$T" "$2")
    if [ "$built" != yes ] && drv_notyet main_riscv64 "$2.err"; then drv_notyet_row "$3"; return; fi
    check "$3: it builds" yes "$built"
    rc=0; timeout 120 qemu-riscv64 "$2" > "$2.out" 2>&1 || rc=$?
    check "$3" "$4" "$rc $(tail -1 "$2.out")"
}
if command -v qemu-riscv64 > /dev/null 2>&1; then
    for v in 3 0; do rc=0; qemu-riscv64 "$D/rx$v" || rc=$?; check "R riscv64: an ordinary start exits $v" $v "$rc"; done
    check "R riscv64: an ordinary start adds no syscall" "exit " "$(trace qemu-riscv64 "$D/rx3")"
    rforged "$D/ccr" "$D/tr" "R riscv64: every row of $T" "0 15 passed, 0 failed (15 total)"
else
    skip "R — qemu-riscv64 not found"
fi

# ---- D: executables only -------------------------------------------------------------------------
# How many times the entry code's first instructions are in a file.
X86=488b0424488d44c4104883c008488378f800
A64=e90340f9ea4300914a0d098b
RV=8332010013030101939232003303530083320300
has() { od -An -v -tx1 "$2" | tr -d ' \n' | grep -o "$1" | wc -l | tr -d ' '; }
check "D an x86_64 executable holds it once" 1 "$(has $X86 "$D/r")"
check "D a cyrld-linked one once" 1 "$(has $X86 "$D/rld")"
check "D an object; module does not" 0 "$(has $X86 "$D/ro.o")"
check "D an aarch64 executable holds it once" 1 "$(build "$D/cca" "$REPRO" "$D/ra2" > /dev/null; has $A64 "$D/ra2")"
check "D a riscv64 executable holds it once" 1 "$(has $RV "$D/rx3")"
for m in shared kernel; do
    printf '%s;\nvar x = 1;\nfn f(): i64 { return x; }\n' $m > "$D/$m.cyr"
    check "D a $m; image builds" yes "$(build "$CC" "$D/$m.cyr" "$D/$m.x")"
    check "D ... without it" 0 "$(has $X86 "$D/$m.x")"
done
check "D a kernel; image builds for aarch64 (it has no shared; output)" yes "$(build "$D/cca" "$D/kernel.cyr" "$D/kernel.a")"
check "D ... without it" 0 "$(has $A64 "$D/kernel.a")"

# ---- M: the mutants ------------------------------------------------------------------------------
mkdir -p "$D/mt/programs" && cp -r src lib "$D/mt/" && cp programs/cyrld.cyr "$D/mt/programs/"
# $1 label, $2 file, $3 sed expression: applied to the copy, and it must change exactly one line.
mutate() {
    sed "$3" "$2" > "$D/mt/$2"
    check "M $1: one line changed" 1 "$(diff "$2" "$D/mt/$2" | grep -c '^<' | tr -d ' ')"
}
mutate "x86 landing" src/backend/x86/emit.cyr '/^        _x86_secure_start(S);/d'
mutate "cyrld" programs/cyrld.cyr 's/^    while (sw < swords) {$/    while (sw < 0) {/'
mutate "aarch64 driver" src/main_aarch64.cyr '/^ESECURE_STD_FDS(S);/d'
mutate "riscv64 driver" src/main_riscv64.cyr '/^ESECURE_STD_FDS(S);/d'
mbuild() { ( cd "$D/mt" && build "$CC" "$1" "$2" ); }
check "M the mutant compiler builds" yes "$(mbuild src/main.cyr "$D/mcc")"
check "M the mutant cyrld builds" yes "$(mbuild programs/cyrld.cyr "$D/mld")"
check "M the mutant compiler builds the repro" yes "$(build "$D/mcc" "$REPRO" "$D/mr")"
rc=0; "$D/mld" -o "$D/mrld" "$D/ro.o" > "$D/mld.out" 2>&1 || rc=$?
check "M the mutant cyrld links it" 0 "$rc"
if [ -n "$ROUTE" ]; then
    check "M x86 landing: the hole is back" "exit=2 file=LOG LINE" "$($ROUTE "$D/mr" 2 "")"
    check "M cyrld: the hole is back" "exit=2 file=LOG LINE" "$($ROUTE "$D/mrld" 2 "")"
fi
if command -v qemu-aarch64 > /dev/null 2>&1; then
    check "M the mutant aarch64 compiler builds" yes "$(mbuild src/main_aarch64.cyr "$D/mcca")"
    check "M it builds the forged secure start" yes "$(build "$D/mcca" "$T" "$D/mta")"
    rc=0; timeout 120 qemu-aarch64 "$D/mta" > "$D/mta.out" 2>&1 || rc=$?
    check "M aarch64 driver: the five secure rows fail" "5 10 passed, 5 failed (15 total)" "$rc $(tail -1 "$D/mta.out")"
fi
check "M the mutant riscv64 compiler builds, and a program with it" "yes yes" \
    "$(mbuild src/main_riscv64.cyr "$D/mccr") $(build "$D/mccr" "$D/rx3.cyr" "$D/mrx3")"
check "M riscv64 driver: the executable no longer holds the code" 0 "$(has $RV "$D/mrx3")"
if command -v qemu-riscv64 > /dev/null 2>&1; then
    rforged "$D/mccr" "$D/mtr" "M riscv64 driver: the five secure rows fail" "5 10 passed, 5 failed (15 total)"
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails row(s))"; exit 1; fi
if [ "$skips" -ne 0 ]; then
    echo "SKIP: $G — some rows could not run (named above); every row that ran passed (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS: $G — a set-id start's closed fd 0, 1 or 2 is /dev/null before the program runs (cycc, --pie, cyrld-linked; aarch64 and riscv64 under qemu), an ordinary start issues no syscall more, and each mutant reopens the hole$DRV_NOTYET_SAID"
exit 0
