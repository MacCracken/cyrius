#!/bin/sh
# peer_wrapper_census.sh — 6.8.1. A public fn that lib/syscalls.cyr gives one target it gives every
# target, or a row below says why not.
#
# ⛔ THE DEFECT (issues/archived/2026-12-22-windows-peer-lacks-sys-recvmsg.md). lib/syscalls.cyr hands
# each target another set of files. Linux, macOS and cx share lib/syscalls_linux_common.cyr; the Windows
# and agnos peers are standalone and include nothing, so a wrapper added to the shared file was
# undefined on both until a program met it: a Windows build that reached sys_recvmsg was refused, while
# its twin sys_sendmsg declined with -38. Nothing compared the lists (macos_peer_surface_parity.sh has
# the two Macs, agnos_process_peer_parity.sh one family, target_peer_return_types_agree.sh the types of
# the names two peers BOTH have). Measured by this census at 6.8.0: 58 public fns that Linux and macOS
# have were undefined on Windows, 47 of them `sys_*`.
#
# AXES
#   1  the reader: from lib/syscalls.cyr it follows every `include "lib/syscalls*"` under one target's
#      #ifdefs and lists the public fns (no leading `_`) with their parameter counts. A fixture tree
#      proves it takes the right arms and joins a header over two lines; every lib/syscalls*.cyr is read
#      for at least one target (a new peer file needs a row in TARGETS); a floor per target.
#   2  the census: a fn on any target is on all eight, or a row of ALLOW covers it. A row that no longer
#      excuses anything is RED too: it would excuse the next drift under that name.
#   3  one parameter count per name on Linux, macOS, cx and Windows. agnos is not compared: its kernel
#      takes a length beside a path (sys_open(name, namelen, flags)), and its peer keeps that shape.
#   4  the compiler agrees: a program that calls every fn Linux and Windows share, with Linux's
#      parameter counts, builds for Linux, macOS and Windows with no warning; so does the filed repro.
#
# What a wrapper ANSWERS where the target has no such call (-38 on Windows and agnos, -78 on macOS, never
# 0) is a run-time property: tests/tcyr/crossos/peer_wrappers_every_target.tcyr, on the real hosts.
#
# mutant: recvmsg_gone lib/syscalls_windows.cyr - "fn sys_recvmsg(fd, msghdr, flags): i64 { return 0 - 38; }\n" => "" -> "2: sys_recvmsg is not on windows"
# mutant: one_peer_only lib/syscalls_linux_common.cyr - "fn sys_recvmsg(fd, msghdr, flags): i64 {" => "fn sys_newthing(fd): i64 { return 0 - 38; }\nfn sys_recvmsg(fd, msghdr, flags): i64 {" -> "2: sys_newthing is not on windows"
# mutant: arity lib/syscalls_windows.cyr - "fn sys_accept4(fd, srcaddr, srcaddrlen, flags)" => "fn sys_accept4(fd, srcaddr, srcaddrlen)" -> "3: sys_accept4 takes"
# mutant: riscv64_gone lib/syscalls_riscv64_linux.cyr - "fn sys_inotify_init(): i64 { return syscall(SYS_INOTIFY_INIT1, 0); }\n" => "" -> "2: sys_inotify_init is not on linux-riscv64"
# mutant: stale_row lib/syscalls_windows.cyr - "fn sys_recvmsg(fd, msghdr, flags): i64 { return 0 - 38; }\n" => "fn sys_recvmsg(fd, msghdr, flags): i64 { return 0 - 38; }\nfn sys_readlink(path, buf, n): i64 { return 0 - 38; }\n" -> "2: the row for sys_readlink"
# CHANGELOG [6.8.1]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
NAME=peer_wrapper_census
CC=${CYCC:-"$ROOT/build/cycc"}
. "$ROOT/tests/gates/gate.inc"
[ -x "$CC" ] || { echo "SKIP: $NAME: no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM

# TARGETS: <target> <floor on its public fns> <the names the driver predefines, read by the peers>
cat > "$T/targets" <<'EOT'
linux-x86 150 CYRIUS_TARGET_LINUX CYRIUS_ARCH_X86
linux-arm 150 CYRIUS_TARGET_LINUX CYRIUS_ARCH_AARCH64
linux-riscv64 150 CYRIUS_TARGET_LINUX CYRIUS_ARCH_RISCV64
macos-x86 150 CYRIUS_TARGET_MACOS CYRIUS_ARCH_X86
macos-arm 150 CYRIUS_TARGET_MACOS CYRIUS_ARCH_AARCH64
cx 150 CYRIUS_TARGET_CX
windows 145 CYRIUS_TARGET_WIN CYRIUS_ARCH_X86
agnos 200 CYRIUS_TARGET_AGNOS CYRIUS_ARCH_X86
EOT

# ALLOW, the rows of axis 2:
# only <targets, comma-separated> | <names, or * for every name on no other target> | <reason>
# absent <target> | <names every other target has, agnos aside> | <reason>
cat > "$T/allow" <<'EOT'
only macos-x86,macos-arm | sys_bsdthread_create sys_bsdthread_register sys_bsdthread_terminate sys_kqueue sys_kevent sys_ulock_wait sys_ulock_wake | Darwin's own calls: what lib/thread_macos.cyr and lib/async_macos.cyr are made of
only windows | sys_qpc sys_qpc_ns sys_qpf sys_self_exe_w | Win32's own calls: the performance counter behind sys_clock_monotonic_ns, and the module path
only windows | sys_brk | a decline kept for source that calls it (6.6.20); no other peer names brk, and each allocator asks its own kernel
only windows,agnos | sys_mmap sys_munmap | the page calls their allocators are made of; portable code maps memory through lib/mmap.cyr
only agnos | * | agnos's own kernel calls, which no other kernel has
absent windows | sys_readlink | undefined on purpose (6.6.6): readlink("/proc/self/exe") would compile and quietly answer nothing, where the refusal names the bug; held by cyrius_init_builds_for_pe.sh
absent windows | is_err err_code sigset_new sigset_add sigset_has epoll_event_new epoll_event_set epoll_event_events epoll_event_data timerspec_new timerfd_drain | helpers with no sys_ prefix: a Windows program may have an is_err of its own, and a second one with another signature stops it compiling
absent agnos | sys_openat sys_mkdirat sys_unlinkat sys_linkat sys_renameat sys_fchmodat sys_utimensat sys_execveat sys_execve | its kernel resolves no path against a directory descriptor, and starts a program with sys_spawn
absent agnos | sys_setuid sys_setgid sys_setgroups sys_setresuid sys_setresgid sys_setsid sys_getppid | its kernel changes no credentials and has no sessions
absent agnos | sys_prctl sys_seccomp sys_landlock_create_ruleset sys_landlock_add_rule sys_landlock_restrict_self sys_pidfd_open | Linux's sandbox and process-descriptor calls
absent agnos | sys_inotify_init sys_inotify_add_watch sys_inotify_rm_watch sys_getdents64 sys_dup2 sys_umount2 sys_clock_gettime | no such kernel call; a directory is read with sys_getdents, the clock with sys_clock_monotonic_ns
absent agnos | epoll_event_new epoll_event_set epoll_event_events epoll_event_data timerspec_new timerfd_drain err_code | its epoll and timer calls take their values as arguments, with no such record to build or read
EOT

# surface <root> <predefined names>: "name/count" for each public fn that target's build sees, and to
# $T/read each file it read.
cat > "$T/surface.awk" <<'EOT'
function on(   i) { for (i = 1; i <= d; i++) if (!st[i]) return 0; return 1 }
function word(s) { sub(/^[ \t]*#[a-z]+[ \t]+/, "", s); sub(/[ \t].*/, "", s); return s }
function odd(f, s) { print "a directive this reader does not know, " f ": " s > "/dev/stderr" }
function readf(f,   line, more, inc, n, k, a) {
    if (f in done) return
    done[f] = 1; print f >> seen
    while ((getline line < (root "/" f)) > 0) {
        if (line ~ /^[ \t]*#ifdef[ \t]/)  { st[++d] = (word(line) in D); continue }
        if (line ~ /^[ \t]*#ifndef[ \t]/) { st[++d] = !(word(line) in D); continue }
        if (line ~ /^[ \t]*#endif/)       { d--; continue }
        if (line ~ /^[ \t]*#else/)        { st[d] = !st[d]; continue }
        if (line ~ /^[ \t]*#(if|el)/)     { odd(f, line); continue }
        if (!on()) continue
        if (line ~ /^[ \t]*include[ \t]+"lib\/syscalls/) {
            inc = line; sub(/^[^"]*"/, "", inc); sub(/".*/, "", inc); readf(inc); continue
        }
        if (line !~ /^((pub|public)[ \t]+)?fn[ \t]+[A-Za-z]/) continue
        while (line !~ /\)/ && (getline more < (root "/" f)) > 0) { sub(/#.*/, "", line); line = line more }
        sub(/^((pub|public)[ \t]+)?fn[ \t]+/, "", line)
        n = line; sub(/[ \t]*\(.*/, "", n)
        sub(/^[^(]*\(/, "", line); sub(/\).*/, "", line)
        k = 0; if (line ~ /[^ \t]/) k = split(line, a, ",")
        print n "/" k
    }
    close(root "/" f)
}
BEGIN {
    n = split(defs, w, " "); for (i = 1; i <= n; i++) D[w[i]] = 1
    readf("lib/syscalls.cyr")
    if (d != 0) print "unbalanced #ifdef: depth " d > "/dev/stderr"
}
EOT
surface() { awk -v root="$1" -v defs="$2" -v seen="$T/read" -f "$T/surface.awk" < /dev/null 2>> "$T/odd" | LC_ALL=C sort -u; }

echo "axis 1 — the reader:"
mkdir -p "$T/fx/lib"
cat > "$T/fx/lib/syscalls.cyr" <<'EOT'
#ifdef CYRIUS_TARGET_WIN
include "lib/syscalls_w.cyr"
#endif
#ifndef CYRIUS_TARGET_WIN
include "lib/syscalls_l.cyr"
#else
fn in_else(): i64 { return 0; }
#endif
include "lib/alloc.cyr"
pub fn everywhere(a): i64 { return a; }
EOT
printf 'fn sys_w(a, b): i64 { return 0; }\nfn _hidden(): i64 { return 0; }\n    fn method(): i64 { return 0; }\n' > "$T/fx/lib/syscalls_w.cyr"
printf 'fn sys_l(a, b,   # two lines\n         c): i64 { return 0; }\n#ifdef CYRIUS_ARCH_AARCH64\nfn arm_only(): i64 { return 0; }\n#endif\n' > "$T/fx/lib/syscalls_l.cyr"
printf 'fn alloc(n): i64 { return n; }\n' > "$T/fx/lib/alloc.cyr"
: > "$T/odd"
GOT=$(surface "$T/fx" "CYRIUS_TARGET_WIN CYRIUS_ARCH_X86" | tr '\n' ' ')
[ "$GOT" = "everywhere/1 in_else/0 sys_w/2 " ] && ok "1: a fixture read as Windows: $GOT" || bad "1: the fixture as Windows reads '$GOT'"
GOT=$(surface "$T/fx" "CYRIUS_TARGET_LINUX CYRIUS_ARCH_AARCH64" | tr '\n' ' ')
[ "$GOT" = "arm_only/0 everywhere/1 sys_l/3 " ] && ok "1: …and as arm Linux: $GOT" || bad "1: the fixture as arm Linux reads '$GOT'"
: > "$T/read"; : > "$T/all"
while read -r t floor defs; do
    surface "$ROOT" "$defs" > "$T/s.$t"
    n=$(wc -l < "$T/s.$t" | tr -d ' ')
    [ "$n" -ge "$floor" ] && ok "1: $t: $n public fns (floor $floor)" || bad "1: $t: only $n public fns read (floor $floor)"
    sed "s|^|$t |" "$T/s.$t" >> "$T/all"
done < "$T/targets"
[ -s "$T/odd" ] && bad "1: $(head -1 "$T/odd")"
for f in lib/syscalls*.cyr; do
    grep -qxF "$f" "$T/read" || bad "1: $f is read for no target: give its target a row in TARGETS"
done

echo "axis 2 — one list for every target:"
awk -v allow="$T/allow" '
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
# The targets of `s`, a comma-separated list, in the order of T.
function norm(s,   i, o, a, m, k) { m = split(s, a, ","); for (i = 1; i <= m; i++) k[a[i]] = 1
    for (i = 1; i <= nt; i++) if (T[i] in k) o = o (o == "" ? "" : ",") T[i]; return o }
FNR == NR { T[++nt] = $1; next }
{ n = $2; sub(/\/.*/, "", n); has[n, $1] = 1; names[n] = 1 }
END {
    while ((getline line < allow) > 0) {
        split(line, p, "|"); split(trim(p[1]), h, " "); m = split(trim(p[2]), a, " ")
        if (trim(p[3]) == "") print "2: the row for " a[1] " gives no reason"
        for (i = 1; i <= m; i++) {
            if (h[1] == "only") { if (a[i] == "*") rest[norm(h[2])] = 1; else only[a[i]] = norm(h[2]) }
            else absent[a[i], h[2]] = 1
        }
    }
    for (n in names) {
        on = ""; for (i = 1; i <= nt; i++) if ((n, T[i]) in has) on = on (on == "" ? "" : ",") T[i]
        if (n in only) { if (only[n] == on) used[n] = 1; continue }
        if (on in rest) continue
        for (i = 1; i <= nt; i++) if (!((n, T[i]) in has)) {
            if ((n, T[i]) in absent) { usedabs[n, T[i]] = 1; continue }
            print "2: " n " is not on " T[i] " (it is on " on "): write it there, a real one or a decline (-38), or give it a row in ALLOW"
        }
    }
    for (n in only) if (!(n in used)) print "2: the row for " n " (only " only[n] ") does not match the peers any more"
    for (k in absent) if (!(k in usedabs)) { split(k, q, SUBSEP); print "2: the row for " q[1] " (absent on " q[2] ") excuses nothing any more: remove it" }
}' "$T/targets" "$T/all" | LC_ALL=C sort > "$T/drift"
if [ -s "$T/drift" ]; then while IFS= read -r l; do bad "$l"; done < "$T/drift"
else ok "2: $(sed 's/.* //; s,/.*,,' "$T/all" | LC_ALL=C sort -u | wc -l | tr -d ' ') names, each on every target or excused by one of $(wc -l < "$T/allow" | tr -d ' ') rows"; fi

echo "axis 3 — one parameter count per name (agnos aside):"
grep -v '^agnos ' "$T/all" | awk '{ split($2, a, "/"); n = a[1]
    if (!(n in c)) { c[n] = a[2]; w[n] = $1 } else if (c[n] != a[2]) print "3: " n " takes " c[n] " parameters on " w[n] " and " a[2] " on " $1 }' > "$T/arity"
if [ -s "$T/arity" ]; then while IFS= read -r l; do bad "$l"; done < "$T/arity"; else ok "3: every count agrees"; fi

echo "axis 4 — the compiler agrees:"
sed 's,/.*,,' "$T/s.windows" | LC_ALL=C sort -u > "$T/wn"
{
    echo 'include "lib/syscalls.cyr"'
    echo 'fn every_call(): i64 {'
    awk -F/ -v wn="$T/wn" 'BEGIN { while ((getline n < wn) > 0) W[n] = 1 }
        $1 in W { a = ""; for (i = 0; i < $2; i++) a = a (i ? ", 0" : "0"); print "    " $1 "(" a ");" }' "$T/s.linux-x86"
    echo '    return 0;'
    echo '}'
    echo 'var r = 0;'
    echo 'if (sys_getpid() == 0) { r = every_call(); }'
    echo 'syscall(60, r);'
} > "$T/calls.cyr"
NC=$(grep -c '^    [a-z_0-9]*(.*);$' "$T/calls.cyr" || true)
[ "$NC" -ge 135 ] && ok "4: the program calls $NC wrappers (floor 135)" || bad "4: the program calls only $NC wrappers (floor 135)"
# The filed repro, verbatim.
cat > "$T/filed.cyr" <<'EOT'
include "lib/syscalls.cyr"
fn main(): i64 { return 0 - sys_recvmsg(3, 0, 0); }
var r = main();
syscall(60, r);
EOT
# built <label> <VAR=1 or X=> <source> <first bytes, hex>
built() {
    rc=0; env "$2" "$CC" < "$3" > "$T/out" 2> "$T/err" || rc=$?
    said=$(grep -m1 -E 'warning|error|undefined' "$T/err" || true)
    if [ "$rc" = 0 ] && [ -z "$said" ] && [ "$(head -c "$((${#4} / 2))" "$T/out" | od -An -tx1 | tr -d ' \n')" = "$4" ]; then ok "4: $1"
    else bad "4: $1: rc $rc, $said"; fi
}
for s in calls filed; do
    built "$s.cyr for Linux, no warning" X= "$T/$s.cyr" 7f454c46
    built "$s.cyr for macOS, no warning" CYRIUS_MACHO=1 "$T/$s.cyr" cffaedfe
    built "$s.cyr for Windows, no warning" CYRIUS_TARGET_WIN=1 "$T/$s.cyr" 4d5a
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $NAME: $GATE_FAILS failed, $GATE_ROWS passed"; exit 1; fi
echo "PASS: $NAME ($GATE_ROWS rows: every public wrapper of one syscall peer is on every target, or a row says why not)"
