#!/bin/sh
# Gate: a Linux executable reads its AUXILIARY VECTOR from its initial stack — no /proc, no file
# descriptor — through the anchor its landing stores, and fdlopen's secure-exec test takes the
# kernel's AT_SECURE from there (6.7.21).
#
# THE BUG (the 6.7.21 argv lane's staged find, 2026-12-14-auxv-read-only-from-proc-self-auxv; the
# agent default a28). 6.7.21 made every Linux executable store its entry stack pointer into
# `_args_sp0`, so argv and envp come from the initial stack — but the kernel puts the auxv on the
# same stack, right after envp's NULL, and lib/dynlib.cyr's `dynlib_read_auxv` still opened
# /proc/self/auxv. In a chroot without /proc, with no free descriptor, or in a non-dumpable process
# (its /proc/self/auxv is root-owned 0400), it answered -1 and `dynlib_auxv_get` 0 for every tag
# (`auxv=-1 pagesz=0`); fdlopen's `_fdlopen_secure_exec` read that as "secure exec" (it fails
# closed on an unreadable auxv), so every such process was refused its $HOME helper (-9), and
# `_fdlopen_run_loader` could not load at all (-5).
# THE FIX. lib/syscalls.cyr `_auxv_copy` (behind `dynlib_read_auxv`) copies the stack's pairs —
# past argc, argv and its NULL, envp and its NULL, up to and including AT_NULL, whole pairs within
# the caller's buffer — when the anchor is set, and reads /proc/self/auxv only where no landing ran;
# the new public `auxv_get(tag)` reads one value the same way (sigil 3.14.7's AT_HWCAP2 probe takes
# it). `_fdlopen_secure_exec` keeps its uid / gid checks and reads AT_SECURE — the kernel's own
# answer for a setuid / setgid exec, file capabilities or an LSM transition, the one glibc's
# __libc_enable_secure reads — from that copy; it fails closed only when no auxv can be read at all.
# CHANGELOG [6.7.21]
#
# ROWS (Linux only; anything else is a named SKIP, exit 77)
#   V1  the FILED repro verbatim (lib/{syscalls,alloc,string,fmt,io,dynlib}.cyr and its main) prints
#       `auxv=<N> pagesz=<P>` — N the size of this process's /proc/self/auxv, P `getconf PAGESIZE`
#       (368 / 4096 on the box that filed it) — plainly and under `ulimit -n 3` (it printed
#       `auxv=-1 pagesz=0`). Control (anti-vacuous): the repro with the anchor zeroed first, the
#       /proc fallback, prints `auxv=-1 pagesz=0` under that limit.
#   V2  `unshare -r chroot` into a directory holding only the static binary (no /proc): the repro
#       prints the same line; the fallback control `auxv=-1 pagesz=0`. No user namespaces -> SKIP.
#   V3  every descriptor used up by the program itself (`ulimit -n 64` and its own opens): the same.
#   V4  the secure-exec test (`_fdlopen_secure_exec`):
#       V4a an ordinary run: not a secure exec (0), AT_SECURE 0;
#       V4b a non-dumpable process (prctl(PR_SET_DUMPABLE, 0)): /proc/self/auxv is refused, the auxv
#           is read whole, AT_SECURE 0 decides — not a secure exec (it was 1, failed closed). Not
#           run as root (root reads a non-dumpable /proc/self/auxv);
#       V4c a REAL setuid exec, in a user namespace (`unshare --map-auto --map-root-user`, the
#           probe chmod 4755 and exec'd as the namespace's uid 1 by setpriv): the kernel sets
#           AT_SECURE 1; the probe then calls setresuid(0, 0, 0), so uid == euid and gid == egid
#           and only AT_SECURE can answer — a secure exec (1), plainly and under `ulimit -n 3`
#           (no /proc read possible: the stack's AT_SECURE). Control: the same exec of a copy
#           without the setuid bit — AT_SECURE 0, not a secure exec. No subordinate ids, no setpriv
#           or a nosuid scratch mount -> a named SKIP;
#       V4d no auxv readable at all (the anchor zeroed — no landing — under `ulimit -n 3`): still a
#           secure exec (1), fail closed.
#   V5  fdlopen LOADS (x86_64 glibc; the helper built here from programs/dlopen-helper.c into a
#       throwaway HOME): fdlopen_init_full, then glibc's dlopen("libc.so.6") / dlsym("getpid")
#       answer this pid — plainly; non-dumpable (it was -9: taken for a secure exec, refused the
#       $HOME helper); in a /proc-less chroot of /usr and the helper (`unshare -rm`, bind mounts; it
#       was -9); under `ulimit -n 3` with stdin closed (one descriptor for the loader's own opens).
#       With all three held the loader cannot open the helper: -1, no longer -9. No cc, no
#       /lib64/ld-linux-x86-64.so.2 -> a named SKIP.
#   V6  aarch64 under qemu-aarch64 (a cross compiler built from src/main_aarch64.cyr here): every fd
#       used up by the probe (qemu needs descriptors of its own, so `ulimit -n 64` and the probe's
#       own opens), the repro's line equals the plain run's; the anchor-zeroed control -1 / 0.
#   V8  the vendored sigil (3.14.7): `_sigil_fsgsbase`, its FSGSBASE probe, takes the same reader
#       (`auxv_get`): plainly it answers AT_HWCAP2's bit 1 as /proc/self/auxv states it (read by the
#       probe itself), and the same under `ulimit -n 3` and in the /proc-less chroot (3.14.6 opened
#       /proc/self/auxv itself and answered 0 there on an x86 host with FSGSBASE).
#   V7  the other targets build the repro and keep their answers: cx under cxvm reads cxvm's own
#       /proc/self/auxv, as before (the plain x86 line); PE and both Mach-O targets build it
#       (tests/tcyr/crossos/auxv_stack.tcyr asserts -1 / 0 on cass, ecb and ach;
#       pe_no_drive_root_system_files.sh R5 / R6 that a PE build opens no \proc\self\auxv).
#
# MUTATION LEDGER (6.7.21, a scratch copy of lib/ and this gate, the gate re-run against it):
#   `_auxv_copy`'s stack arm removed (the /proc read only)   -> 9 rows RED: V1 ulimit -n 3, V2,
#                                                               V3, V4b, V4c ulimit -n 3 (no auxv
#                                                               read: its 1 is the fail-closed one),
#                                                               V5 non-dumpable, chroot and
#                                                               every-fd-held (-9), V6
#   `_fdlopen_secure_exec` without its AT_SECURE check       -> 2 rows RED: V4c plain and ulimit -n 3
#   `_fdlopen_secure_exec` failing open (no auxv -> 0)       -> 1 row RED: V4d
#   lib/sigil.cyr back to sigil 3.14.6 (its own /proc read)  -> 2 rows RED: V8 ulimit -n 3 and chroot
#                                                               (`fsgsbase=0`, this host has FSGSBASE)
#
# Nothing is written inside the tree: every probe and binary lives in a mktemp -d.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=linux_auxv_without_proc
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (the Linux landing and the stack auxv reader)"; exit 77; fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
# Every expected line is the kernel's own copy of the vector, read through /proc by the fallback.
[ -r /proc/self/auxv ] || { echo "SKIP: $G — /proc/self/auxv is not readable here, so no expected line can be read"; exit 77; }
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
# $1 compiler (may carry a runner prefix), $2 source, $3 output: "yes" or why not.
build() {
    rc=0
    $1 < "$2" > "$3" 2> "$3.err" || rc=$?
    chmod +x "$3" 2>/dev/null
    if [ "$rc" = 0 ] && [ -s "$3" ]; then echo yes; else echo "no (rc $rc: $(grep -v 'unreachable fns' "$3.err" | tr '\n' ' ' | cut -c1-200))"; fi
}
# Run a command from directory $1 under `ulimit -n $2` ("" = no limit); its stdout, or rc=N. The
# limit is set inside the capture, after its pipe and the 2>&1 exist (a shell under `ulimit -n 3`
# can make neither).
runin() {
    _dir=$1; _lim=$2; shift 2
    (
        cd "$_dir" || exit 1
        rc=0
        if [ -n "$_lim" ]; then out=$( (ulimit -n "$_lim" && exec "$@") 2>&1) || rc=$?
        else out=$("$@" 2>&1) || rc=$?; fi
        if [ "$rc" != 0 ]; then echo "rc=$rc $out"; else printf '%s' "$out"; fi
    )
}

# ---- the probes --------------------------------------------------------------------------------
# V1: the filed repro verbatim (its six includes and its main).
cat > "$D/repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/dynlib.cyr"
fn main(): i64 {
    var ab[4096];
    var n = dynlib_read_auxv(&ab, 4096);
    print("auxv=", 5); fmt_int(n);
    print(" pagesz=", 8); fmt_int(dynlib_auxv_get(&ab, n, 6));
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# The fallback control: the same with the anchor zeroed as main's first statement.
sed 's/^    var ab\[4096\];$/    _args_sp0 = 0;\n    var ab[4096];/' "$D/repro.cyr" > "$D/reprop.cyr"
check "V1c the control differs from the repro in exactly the zeroing line" 1 \
    "$(diff "$D/repro.cyr" "$D/reprop.cyr" | grep -c '^>' | tr -d ' ')"
# V3 / V6: every descriptor used up by the program itself, then the repro's line. `p` zeroes the
# anchor (the fallback control).
cat > "$D/nofd.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/args.cyr"
include "lib/dynlib.cyr"
fn main(): i64 {
    args_init();
    if (argc() > 1) { _args_sp0 = 0; }
    var k = 0;
    while (k < 100000) {
        if (sys_open("/dev/null", 0, 0) < 0) { k = 100000; }
        k = k + 1;
    }
    var ab[4096];
    var n = dynlib_read_auxv(&ab, 4096);
    print("auxv=", 5); fmt_int(n);
    print(" pagesz=", 8); fmt_int(dynlib_auxv_get(&ab, n, 6));
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# V4: the secure-exec answer. argv[1]: 0 plain, 1 non-dumpable, 2 setresuid(0, 0, 0) first (the
# setuid rows: uid == euid again, so only AT_SECURE answers), 3 the anchor zeroed (no landing).
# euid0 is the effective uid at entry (0 after a setuid exec, unless the mount is nosuid).
cat > "$D/sec.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/args.cyr"
include "lib/dynlib.cyr"
include "lib/fdlopen.cyr"
fn main(): i64 {
    args_init();
    var mode = 0;
    if (argc() > 1) { mode = load8(argv(1)) - 48; }
    var euid0 = sys_geteuid();
    if (mode == 1) { sys_prctl(4, 0, 0, 0, 0); }
    if (mode == 2) { sys_setresuid(0, 0, 0); }
    if (mode == 3) { _args_sp0 = 0; }
    var pfd = sys_open("/proc/self/auxv", 0, 0);
    if (pfd >= 0) { sys_close(pfd); }
    var ab[4096];
    var n = dynlib_read_auxv(&ab, 4096);
    var whole = 0;
    if (n > 0) { whole = 1; }
    print("euid0=", 6); fmt_int(euid0);
    print(" proc=", 6); fmt_int(pfd >= 0);
    print(" auxv=", 6); fmt_int(whole);
    print(" at_secure=", 11); fmt_int(dynlib_auxv_get(&ab, n, 23));
    print(" uid=", 5); fmt_int(sys_getuid());
    print(" euid=", 6); fmt_int(sys_geteuid());
    print(" secure=", 8); fmt_int(_fdlopen_secure_exec());
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# V5: fdlopen end to end. argv[1]: 0 plain, 1 non-dumpable.
cat > "$D/fdl.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/args.cyr"
include "lib/mmap.cyr"
include "lib/fnptr.cyr"
include "lib/dynlib.cyr"
include "lib/fdlopen.cyr"
fn main(): i64 {
    alloc_init();
    args_init();
    if (argc() > 1) { if (load8(argv(1)) == 49) { sys_prctl(4, 0, 0, 0, 0); } }
    var st = alloc(256);
    memset(st, 0, 256);
    var rc = fdlopen_init_full(st);
    print("fdlopen=", 8); fmt_int(rc);
    if (rc == 0) {
        var libc = fncall2(fdlopen_dlopen(st), "libc.so.6", 2);
        var fp = 0;
        if (libc != 0) { fp = fncall2(fdlopen_dlsym(st), libc, "getpid"); }
        var same = 0;
        if (fp != 0) { if (fncall0(fp) == sys_getpid()) { same = 1; } }
        print(" getpid=", 8);
        if (same == 1) { print("same", 4); } else { print("DIFFER", 6); }
    }
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# V8: the vendored sigil's FSGSBASE probe. No argument: AT_HWCAP2's bit 1 as /proc/self/auxv states
# it, read here with no stdlib reader, beside the probe's answer; any argument: the answer alone.
cat > "$D/sg.cyr" <<'EOF'
include "lib/sigil.cyr"
include "lib/args.cyr"
fn proc_bit(): i64 {
    var aux[1024];
    var fd = sys_open("/proc/self/auxv", 0, 0);
    if (fd < 0) { return 0 - 1; }
    var n = sys_read(fd, &aux, 1024);
    sys_close(fd);
    var bit = 0;
    var i = 0;
    while (i + 16 <= n) {
        if (load64(&aux + i) == 0) { i = n; }
        if (load64(&aux + i) == 26) { bit = (load64(&aux + i + 8) >> 1) & 1; }
        i = i + 16;
    }
    return bit;
}
fn main(): i64 {
    args_init();
    if (argc() == 1) { print("proc=", 5); fmt_int(proc_bit()); print(" ", 1); }
    print("fsgsbase=", 9); fmt_int(_sigil_fsgsbase());
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF

mkdir -p "$D/r"
check "the repro builds" yes "$(build "$CC" "$D/repro.cyr" "$D/r/p")"
check "the fallback control builds" yes "$(build "$CC" "$D/reprop.cyr" "$D/r/pp")"
check "the no-fd probe builds" yes "$(build "$CC" "$D/nofd.cyr" "$D/r/q")"
check "the secure-exec probe builds" yes "$(build "$CC" "$D/sec.cyr" "$D/r/s")"

# The expected line: the /proc fallback's answer in a plain run (the kernel's copy of the vector).
WANT=$(runin "$D/r" "" ./pp)
PG=$(getconf PAGESIZE 2>/dev/null)
check "V1c the /proc fallback reads this process's vector here, AT_PAGESZ = getconf PAGESIZE" "pagesz=$PG" \
    "$(printf '%s' "$WANT" | sed 's/^auxv=[0-9]* //')"
check "V1 the filed repro" "$WANT" "$(runin "$D/r" "" ./p)"
check "V1 the filed repro under ulimit -n 3 (it printed auxv=-1 pagesz=0)" "$WANT" "$(runin "$D/r" 3 ./p)"
check "V1c control: the /proc fallback under ulimit -n 3" "auxv=-1 pagesz=0" "$(runin "$D/r" 3 ./pp)"
check "V3 every descriptor used up by the program" "$WANT" "$(runin "$D/r" 64 ./q)"
check "V3c control: the /proc fallback with every descriptor used up" "auxv=-1 pagesz=0" "$(runin "$D/r" 64 ./q fallback)"

# V2: a chroot without /proc.
if unshare -r true > /dev/null 2>&1; then
    mkdir -p "$D/j"
    cp "$D/r/p" "$D/j/p"
    cp "$D/r/pp" "$D/j/pp"
    check "V2 the filed repro in a chroot without /proc" "$WANT" "$(unshare -r chroot "$D/j" /p 2>&1)"
    check "V2c control: the /proc fallback there" "auxv=-1 pagesz=0" "$(unshare -r chroot "$D/j" /pp 2>&1)"
else
    skip "V2 — user namespaces are unavailable here (unshare -r failed)"
fi

# V4: the secure-exec test.
check "V4a an ordinary run is no secure exec" "euid0=$(id -u) proc=1 auxv=1 at_secure=0 uid=$(id -u) euid=$(id -u) secure=0" \
    "$(runin "$D/r" "" ./s 0)"
if [ "$(id -u)" != 0 ]; then
    check "V4b non-dumpable: /proc refused, the stack's AT_SECURE 0 decides (it was secure=1)" \
        "euid0=$(id -u) proc=0 auxv=1 at_secure=0 uid=$(id -u) euid=$(id -u) secure=0" "$(runin "$D/r" "" ./s 1)"
else
    skip "V4b — root reads a non-dumpable /proc/self/auxv (run the gate as a user)"
fi
check "V4d no auxv readable at all (the anchor zeroed, ulimit -n 3): a secure exec, fail closed" \
    "euid0=$(id -u) proc=0 auxv=0 at_secure=0 uid=$(id -u) euid=$(id -u) secure=1" "$(runin "$D/r" 3 ./s 3)"
# V4c: a real setuid exec in a user namespace. The probe is exec'd through an fd opened before
# setpriv drops to uid 1, so the scratch path need not be searchable by uid 1. It is exec'd from a
# private tmpfs the namespace mounts over $D/m, never from the mktemp dir: a nosuid TMPDIR (/tmp is
# nosuid on many boxes) ignores the setuid bit, and the row was a SKIP there — which the release gate
# refuses (RG_SKIP_ALLOW is empty). A tmpfs mounted inside the namespace honours it. CHANGELOG [6.7.21]
v4c=no
if command -v setpriv > /dev/null 2>&1 && unshare --map-auto --map-root-user true > /dev/null 2>&1; then v4c=yes; fi
if [ "$v4c" = yes ]; then
    cp "$D/r/s" "$D/r/su" && chmod 4755 "$D/r/su"
    cp "$D/r/s" "$D/r/sn" && chmod 755 "$D/r/sn"
    mkdir -p "$D/m"
    # $1 the binary, $2 the mode, $3 a ulimit -n or "". The copy on the namespace's tmpfs keeps
    # $1's permission bits (the setuid one included).
    suid_run() {
        unshare --map-auto --map-root-user --mount sh -c '
            mount -t tmpfs -o mode=0755 cyrius-v4c "$4" || { echo "no tmpfs mount in the namespace"; exit 1; }
            cp "$1" "$4/p" && chmod "$(stat -c %a "$1")" "$4/p" || { echo "no copy onto the tmpfs"; exit 1; }
            exec 9< "$4/p"
            if [ -n "$3" ]; then
                exec setpriv --reuid=1 --regid=1 --clear-groups sh -c "ulimit -n $3 && exec /proc/self/fd/9 $2"
            fi
            exec setpriv --reuid=1 --regid=1 --clear-groups /proc/self/fd/9 "$2"' sh "$1" "$2" "$3" "$D/m" 2>&1
    }
    first=$(suid_run "$D/r/su" 0 "")
    case $first in
        euid0=0*)
            check "V4c a setuid exec (uid restored = euid): AT_SECURE alone decides, a secure exec" \
                "euid0=0 proc=1 auxv=1 at_secure=1 uid=0 euid=0 secure=1" "$(suid_run "$D/r/su" 2 "")"
            check "V4c the same under ulimit -n 3 (no /proc read: the stack's AT_SECURE)" \
                "euid0=0 proc=0 auxv=1 at_secure=1 uid=0 euid=0 secure=1" "$(suid_run "$D/r/su" 2 3)"
            check "V4c control: the same exec without the setuid bit is no secure exec" \
                "euid0=1 proc=1 auxv=1 at_secure=0 uid=1 euid=1 secure=0" "$(suid_run "$D/r/sn" 0 "")"
            ;;
        *) skip "V4c — the setuid bit took no effect on the namespace's tmpfs: $first" ;;
    esac
else
    skip "V4c — no setpriv, or no subordinate ids for \`unshare --map-auto --map-root-user\`"
fi

# V5: fdlopen loads.
ldso=/lib64/ld-linux-x86-64.so.2
if [ "$(uname -m)" != x86_64 ]; then
    skip "V5 — fdlopen is an x86_64 Linux facility"
elif ! command -v cc > /dev/null 2>&1; then
    skip "V5 — no cc to build the fdlopen helper"
elif [ ! -e "$ldso" ]; then
    skip "V5 — no $ldso (not a glibc x86_64 host)"
else
    mkdir -p "$D/h/.cyrius" "$D/f"
    rc=0; cc -O2 -fPIE -pie -o "$D/h/.cyrius/dlopen-helper" programs/dlopen-helper.c -ldl > "$D/cc.out" 2>&1 || rc=$?
    check "V5 the dlopen helper builds" 0 "$rc"
    check "V5 the fdlopen probe builds" yes "$(build "$CC" "$D/fdl.cyr" "$D/f/l")"
    check "V5 fdlopen loads libc and calls getpid" "fdlopen=0 getpid=same" "$(export HOME="$D/h"; runin "$D/f" "" ./l 0)"
    check "V5 ... non-dumpable (it was -9: taken for a secure exec)" "fdlopen=0 getpid=same" \
        "$(export HOME="$D/h"; runin "$D/f" "" ./l 1)"
    check "V5 ... under ulimit -n 3, stdin closed (one fd for the loader's own opens)" "fdlopen=0 getpid=same" \
        "$(cd "$D/f" && HOME="$D/h" sh -c 'exec <&-; ulimit -n 3 && exec ./l 0' 2>&1)"
    check "V5 ... every fd held: the loader cannot open its helper (-1; it was -9)" "fdlopen=-1" \
        "$(export HOME="$D/h"; runin "$D/f" 3 ./l 0)"
    if unshare -rm true > /dev/null 2>&1; then
        C="$D/c"
        mkdir -p "$C/usr" "$C/h" "$C/etc"
        cp "$D/f/l" "$C/l"
        [ -f /etc/ld.so.cache ] && cp /etc/ld.so.cache "$C/etc/"
        out=$(unshare -rm sh -c '
            C=$1; H=$2
            mount --bind /usr "$C/usr" || exit 1
            for d in lib lib64 lib32 libx32 bin sbin; do
                if [ -L "/$d" ]; then ln -s "$(readlink "/$d")" "$C/$d"
                elif [ -d "/$d" ]; then mkdir -p "$C/$d" && mount --bind "/$d" "$C/$d" || exit 1; fi
            done
            mount --bind "$H" "$C/h" || exit 1
            [ -e "$C/proc/self/auxv" ] && { echo "the chroot has a /proc"; exit 1; }
            HOME=/h exec chroot "$C" /l 0' sh "$C" "$D/h" 2>&1)
        check "V5 ... in a chroot without /proc (it was -9)" "fdlopen=0 getpid=same" "$out"
    else
        skip "V5 chroot — no mount namespace for an unprivileged user (unshare -rm failed)"
    fi
fi

# V8: the vendored sigil's probe takes the same reader.
check "the sigil probe builds" yes "$(build "$CC" "$D/sg.cyr" "$D/r/sg")"
SG=$(runin "$D/r" "" ./sg)
case $SG in "proc=0 fsgsbase=0"|"proc=1 fsgsbase=1") okg=yes ;; *) okg="no: $SG" ;; esac
check "V8 sigil's _sigil_fsgsbase is AT_HWCAP2's bit 1 as /proc/self/auxv states it" yes "$okg"
SGW="fsgsbase=${SG#proc=? fsgsbase=}"
check "V8 ... the same under ulimit -n 3 (3.14.6 answered 0)" "$SGW" "$(runin "$D/r" 3 ./sg q)"
if [ -d "$D/j" ]; then
    cp "$D/r/sg" "$D/j/sg"
    check "V8 ... and in the chroot without /proc" "$SGW" "$(unshare -r chroot "$D/j" /sg q 2>&1)"
else
    skip "V8 chroot — user namespaces are unavailable here (unshare -r failed)"
fi

# V6: aarch64 under qemu.
echo "aarch64 (qemu)"
if command -v qemu-aarch64 > /dev/null 2>&1; then
    rc=0; "$CC" < src/main_aarch64.cyr > "$D/cca" 2> "$D/cca.err" || rc=$?
    chmod +x "$D/cca"
    check "cycc_aarch64 cross-built from src" yes "$( [ "$rc" = 0 ] && [ -s "$D/cca" ] && echo yes || echo "no (rc $rc)")"
    mkdir -p "$D/a"
    check "the no-fd probe builds (aarch64)" yes "$(build "$D/cca" "$D/nofd.cyr" "$D/a/q")"
    AW=$(runin "$D/a" "" qemu-aarch64 ./q)
    case $AW in auxv=[1-9]*" pagesz=$PG") ok6=yes ;; *) ok6="no: $AW" ;; esac
    check "V6 aarch64: the probe reads the vector, AT_PAGESZ = $PG" yes "$ok6"
    check "V6 aarch64 with every fd used up: the same line" "$AW" "$(runin "$D/a" 64 qemu-aarch64 ./q)"
    check "V6c control: the /proc fallback there" "auxv=-1 pagesz=0" "$(runin "$D/a" 64 qemu-aarch64 ./q fallback)"
else
    skip "V6 — qemu-aarch64 not found (the x86 rows ran)"
fi

# V7: the other targets build it and keep their answers.
rc=0; "$CC" < src/main_cx.cyr > "$D/ccx" 2> "$D/ccx.err" || rc=$?
chmod +x "$D/ccx"
rc2=0; "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> "$D/cxvm.err" || rc2=$?
chmod +x "$D/cxvm"
check "cycc_cx and cxvm build from the tree" "0 0" "$rc $rc2"
check "the repro builds for cx" yes "$(build "$D/ccx" "$D/repro.cyr" "$D/r/p.cyx")"
check "V7 cx: the guest reads cxvm's own /proc/self/auxv, as before" "$WANT" "$("$D/cxvm" < "$D/r/p.cyx" 2>&1)"
check "V7 the repro builds for PE" yes "$(build "env CYRIUS_TARGET_WIN=1 $CC" "$D/repro.cyr" "$D/r/p.exe")"
check "V7 the repro builds for x86_64 macOS" yes "$(build "env CYRIUS_MACHO=1 $CC" "$D/repro.cyr" "$D/r/p.mx")"
if [ -x "$D/cca" ]; then
    check "V7 the repro builds for arm64 macOS" yes "$(build "env CYRIUS_MACHO_ARM=1 $D/cca" "$D/repro.cyr" "$D/r/p.ma")"
else
    skip "V7 arm64 macOS — no cycc_aarch64 (V6 builds it, and V6 needs qemu-aarch64)"
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails row(s))"; exit 1; fi
if [ "$skips" -ne 0 ]; then
    echo "SKIP: $G — some rows could not run (named above); every row that ran passed (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS: $G — the auxv comes from the initial stack on x86_64 and aarch64 Linux (no /proc, no fd: ulimit -n 3, a chroot, every fd used up); AT_SECURE decides a secure exec (a non-dumpable process is none, a real setuid exec is one, no readable auxv fails closed); fdlopen loads non-dumpable and in a /proc-less chroot (both were -9)"
exit 0
