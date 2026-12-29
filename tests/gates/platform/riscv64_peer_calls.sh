#!/bin/sh
# riscv64_peer_calls.sh — 6.8.1. What lib/syscalls.cyr hands a riscv64 program says what the KERNEL says: every
# constant and struct offset is the board's own headers', and every wrapper makes the call its name promises, with its
# arguments in the kernel's order.
#
# ⛔ WHY NOT COMPARE IT WITH THE AARCH64 PEER, which it is modelled on: that is the mistake to catch. aarch64's
# O_DIRECTORY is 16384, and on riscv64 16384 is O_DIRECT; aarch64 has renameat and riscv64 has not. The facts are
# tests/data/syscalls/riscv64_abi.tbl (a C program built on the board) and riscv64.tbl (the kernel's own table).
#
# HOW IT RUNS WITH NO RISC-V BOX. The compiler under test builds itself with ONE word changed, the architecture's name it
# predefines, so its programs are x86_64's but read lib/ as riscv64's do. In a copy of the three files every
# `syscall(..)` becomes a call that writes its number and arguments down instead of making it.
#
# AXES
#   1  copy    every `syscall(` of the three files is one the copy could turn (a shape it cannot is a call no row sees)
#   2  consts  every constant of the two peer files has a row of riscv64_abi.tbl and that row's value; every row in
#              capitals is a constant (STAT_BUFSZ and STATFS_BUFSZ are one size for every target: at least the kernel's)
#   3  layouts what epoll_event_set, timerspec_new, signal_ignore and the CLI's _cbt_sig_on build, read back at the
#              kernel's offsets
#   4  calls   every public wrapper, called with p1, p2, ..: `sys_x(a, b)` is the kernel's x(a, b), or a row of WANT
#              says what it is instead
#   5  filters no seccomp filter compares a SYS_ name with seccomp_data.nr: the kernel sees its own number, and a
#              riscv64 name is 1000 more, so the filter would match nothing and allow what it was to refuse
#
# The numbers themselves are syscall_peer_kernel_agreement.sh's, and what a row does to a call's arguments
# riscv64_syscall_routes.sh's.
#
# mutant: arm_o_directory lib/syscalls_riscv64_linux.cyr - "O_DIRECTORY = 65536;" => "O_DIRECTORY = 16384;" -> "consts: O_DIRECTORY is 16384, the kernel says 65536"
# mutant: x86_stat_mode lib/syscalls_riscv64_linux.cyr - "STAT_MODE = 16;" => "STAT_MODE = 24;" -> "consts: STAT_MODE is 24, the kernel says 16"
# mutant: arm_audit_arch lib/syscalls_riscv64_linux.cyr - "AUDIT_ARCH_NATIVE = 0xC00000F3;" => "AUDIT_ARCH_NATIVE = 0xC00000B7;" -> "consts: AUDIT_ARCH_NATIVE is"
# mutant: const_without_fact lib/syscalls_riscv64_linux.cyr - "    SIGPWR = 30;\n" => "    SIGPWR = 30;\n    SIGSYS = 31;\n" -> "consts: SIGSYS has no row"
# mutant: x86_epoll_data lib/syscalls_riscv64_linux.cyr epoll_event_set "store64(ev + 8, data);" => "store64(ev + 4, data);" -> "layouts: epoll_event"
# mutant: small_epoll_event lib/syscalls_linux_common.cyr _lc_epoll_event_new "alloc(16)" => "alloc(12)" -> "layouts: epoll_event_new takes 12 bytes"
# mutant: cli_mask_past_the_struct cbt/sigclean.cyr _cbt_sig_on "store64(&act + 16, 0x4003);" => "store64(&act + 24, 0x4003);" -> "layouts: _cbt_sig_on's mask is 0, want 16387"
# mutant: signalfd_order lib/syscalls_linux_common.cyr sys_signalfd "fd, mask, 8, flags" => "fd, mask, flags, 8" -> "calls: sys_signalfd makes signalfd4 p1 p2 p3 8"
# mutant: rmdir_unlinks lib/syscalls_riscv64_linux.cyr sys_rmdir "AT_REMOVEDIR" => "0" -> "calls: sys_rmdir makes unlinkat -100 p1 0"
# mutant: dup2_same_fd lib/syscalls_linux_common.cyr _lc_dup2_by_dup3 "if (oldfd == newfd) {" => "if (0 == 1) {" -> "calls: sys_dup2.same makes dup3 p1 p1 0"
# mutant: hidden_call lib/syscalls_riscv64_linux.cyr sys_fsync "return syscall(SYS_FSYNC, fd);" => "return syscall(SYS_FSYNC, (fd));" -> "copy: lib/syscalls_riscv64_linux.cyr"
# mutant: x86_sigaction_number lib/syscalls.cyr signal_ignore "syscall(1134, signum" => "syscall(13, signum" -> "calls: signal_ignore makes no row for 13"
# mutant: wrong_like lib/syscalls_riscv64_linux.cyr sys_access "SYS_FACCESSAT" => "SYS_FCHMODAT" -> "calls: sys_access makes fchmodat"
# mutant: filter_takes_a_name tests/tcyr/crossos/tls_native_idle_write.tcyr - "(nr << 32)" => "(SYS_IOCTL << 32)" -> "filters: tests/tcyr/crossos/tls_native_idle_write.tcyr"
# CHANGELOG [6.8.1]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$(pwd)/$CC" ;; esac
cd "$ROOT" || exit 2
G=riscv64_peer_calls
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/syscall_rows.inc"
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
ABI=tests/data/syscalls/riscv64_abi.tbl
KR=tests/data/syscalls/riscv64.tbl
PR=lib/syscalls_riscv64_linux.cyr
PC=lib/syscalls_linux_common.cyr
n=$(grep -cE '^[A-Za-z][A-Za-z0-9_.]* -?[0-9]+ .' "$ABI" || true)
[ "$n" -ge 145 ] || { echo "FAIL: $G: $ABI has only $n rows (floor 145)"; exit 1; }
sysx_rows riscv64 > "$T/rows" || exit 1

# ── the compiler whose programs read lib/ as riscv64's ───────────────────────────────────────
sed 's/PP_PREDEFINE(S, "CYRIUS_ARCH_X86")/PP_PREDEFINE(S, "CYRIUS_ARCH_RISCV64")/' src/main.cyr > "$T/main.cyr"
n=$(grep -c 'PP_PREDEFINE(S, "CYRIUS_ARCH_RISCV64")' "$T/main.cyr" || true)
[ "$n" = 1 ] || { echo "FAIL: $G: src/main.cyr predefines CYRIUS_ARCH_X86 $n times (want 1)"; exit 1; }
"$CC" < "$T/main.cyr" > "$T/cc" 2> "$T/err" || { echo "FAIL: $G: the stand-in compiler does not build: $(grep -m1 '^error' "$T/err")"; exit 1; }
chmod +x "$T/cc"

# ── 1. the copy ──────────────────────────────────────────────────────────────────────────────
mkdir "$T/lib"
r0=$GATE_FAILS
# The CLI's one fn that fills a struct sigaction with a handler and a mask, alone.
sed -n '/^fn _cbt_sig_on(/,/^}/p' cbt/sigclean.cyr > "$T/sig_on"
grep -q '^}' "$T/sig_on" || bad "copy: cbt/sigclean.cyr has no _cbt_sig_on"
for f in lib/syscalls.cyr "$PR" "$PC" cbt/sigclean.cyr; do
    o="$T/$f"; i=$f
    [ "$f" = cbt/sigclean.cyr ] && { i="$T/sig_on"; o="$T/lib/sig_on.cyr"; }
    awk '
        {   c = ""; l = $0; i = index(l, "#")
            if (l ~ /^[ \t]*#/) { print; next }
            if (i) { c = substr(l, i); l = substr(l, 1, i - 1) }
            if (match(l, /(^|[^A-Za-z0-9_])syscall\([^()]*\)/)) {
                h = substr(l, 1, RSTART - 1); m = substr(l, RSTART, RLENGTH); t = substr(l, RSTART + RLENGTH)
                p = m; sub(/syscall\(.*/, "", p); sub(/^.*syscall\(/, "", m); sub(/\)$/, "", m)
                k = split(m, a, ","); for (j = k; j < 7; j++) m = m ", 0"
                l = h p "_rec(" k ", " m ")" t
            }
            if (l ~ /(^|[^A-Za-z0-9_])syscall[ \t]*\(/) print FNR ": " $0 > "/dev/stderr"
            print l c
        }' "$i" > "$o" 2> "$T/odd"
    [ -s "$T/odd" ] && bad "copy: $f:$(head -1 "$T/odd") (write the call on one line, its arguments without parentheses)"
done
n=$(cat "$T"/lib/*.cyr | grep -c '_rec(' || true)
[ "$n" -ge 140 ] || bad "copy: only $n calls turned (floor 140)"
[ "$GATE_FAILS" = "$r0" ] && ok "copy: $n calls of the three files and the CLI's _cbt_sig_on"

# Theirs is the one other file they include. Without it the compiler would take the INSTALLED lib/alloc.cyr.
cat > "$T/lib/alloc.cyr" <<'EOT'
var _al_size = 0;
var _al_ptr = 0;
var _al_buf[64];
fn alloc(n): i64 { _al_size = n; _al_ptr = &_al_buf; return _al_ptr; }
EOT
n=$(sed -n 's/^ *include "\([^"]*\)".*/\1/p' "$T"/lib/*.cyr | grep -vxE 'lib/(alloc|sig_on|syscalls[a-z0-9_]*)\.cyr' | sort -u | paste -sd' ' - || true)
[ -z "$n" ] || bad "copy: the peer includes $n too: give the copy one"

# ── the program ──────────────────────────────────────────────────────────────────────────────
# Constants: every name of an enum but SysNr, and every top-level var and const in capitals.
awk '
    /^enum SysNr/ { nr = 1 } /^enum / { e = 1; next } /^}/ { e = 0; nr = 0; next }
    { sub(/#.*/, "") }
    !nr && (e || /^(var|const) /) {
        while (match($0, /[A-Z][A-Z0-9_]*[ \t]*=[^=]/)) { w = substr($0, RSTART, RLENGTH); sub(/[ \t]*=.*/, "", w); print w; $0 = substr($0, RSTART + RLENGTH) }
    }' "$PR" "$PC" | LC_ALL=C sort -u > "$T/names"
# Wrappers: every public fn, with its parameter count.
sed -n 's/^fn \([a-z][A-Za-z0-9_]*\)(\([^)]*\)).*/\1 \2/p' "$PR" "$PC" | awk '{ n = $1; $1 = ""; print n, ($0 ~ /[a-z]/) ? split($0, a, ",") : 0 }' \
    | LC_ALL=C sort -u > "$T/fns"
# Not a call: what builds or reads a record, or a status.
cat > "$T/plain" <<'EOT'
epoll_event_data epoll_event_events epoll_event_new epoll_event_set err_code is_err sigset_add sigset_has sigset_new
statfs_bsize statfs_frsize timerspec_new
EOT
tr ' ' '\n' < "$T/plain" | grep . > "$T/plain1"
abi() { awk -v k="$1" '$1 == k { print $2 }' "$ABI"; }
{
    cat <<'EOT'
include "lib/alloc.cyr"
fn _say(s): i64 { var n = 0; while (load8(s + n) != 0) { n = n + 1; } syscall(1, 1, s, n); return 0; }
fn _num(v): i64 {
    if (v < 0) { _say("-"); v = 0 - v; }
    if (v >= 10) { _num(v / 10); }
    var c[8];
    store8(&c, 48 + v % 10);
    syscall(1, 1, &c, 1);
    return 0;
}
# A pointer is `&`: into the stack, or the last alloc().
fn _val(v): i64 {
    _say(" ");
    if (v > 0xFFFFFFFFFF || (v == _al_ptr && v != 0)) { _say("&"); return 0; }
    _num(v);
    return 0;
}
# What a sigaction call's struct holds, read while the call is made: it is on the caller's stack.
var _act_handler = 0;
var _act_flags = 0;
var _act_mask = 0;
fn _rec(k, n, a, b, c, d, e, f): i64 {
EOT
    cat <<EOT
    if (n == 1134 && b != 0) {
        _act_handler = load64(b + $(abi sigaction.sa_handler));
        _act_flags = load64(b + $(abi sigaction.sa_flags));
        _act_mask = load64(b + $(abi sigaction.sa_mask));
    }
EOT
    cat <<'EOT'
    _say(" ; @"); _num(n);
    if (k > 1) { _val(a); }
    if (k > 2) { _val(b); }
    if (k > 3) { _val(c); }
    if (k > 4) { _val(d); }
    if (k > 5) { _val(e); }
    if (k > 6) { _val(f); }
    return 0;
}
include "lib/syscalls.cyr"
include "lib/sig_on.cyr"
fn _c(name, v): i64 { _say("C "); _say(name); _say(" "); _num(v); _say("\n"); return 0; }
fn _f(name): i64 { _say("F "); _say(name); return 0; }
fn _constants(): i64 {
EOT
    awk '{ printf "    _c(\"%s\", %s);\n", $1, $1 }' "$T/names"
    printf '    return 0;\n}\nfn _wrappers(): i64 {\n'
    awk 'FNR == NR { no[$1] = 1; next } $1 in no { next }
        { a = ""; for (i = 1; i <= $2; i++) a = a (i > 1 ? ", " : "") 9000000 + i
          printf "    _f(\"%s\"); %s(%s); _say(\"\\n\");\n", $1, $1, a }' "$T/plain1" "$T/fns"
    cat <<'EOT'
    _f("sys_dup2.same"); sys_dup2(9000001, 9000001); _say("\n");
    _f("signal_ignore"); signal_ignore(9000001); _say("\n");
    _c("signal_ignore's handler", _act_handler);
    _c("signal_ignore's flags", _act_flags);
    _c("signal_ignore's mask", _act_mask);
    _f("signal_default"); signal_default(9000001); _say("\n");
    _c("signal_default's handler", _act_handler);
    _cbt_sig_on(9000001, 9000002);
    _say("\n");
    _c("_cbt_sig_on's handler", _act_handler);
    _c("_cbt_sig_on's flags", _act_flags);
    _c("_cbt_sig_on's mask", _act_mask);
    return 0;
}
fn _layouts(): i64 {
EOT
    cat <<EOT
    var ev = epoll_event_new(9000001, 9000002);
    _c("epoll_event_new's size", _al_size);
    _c("epoll_event.events", load32(ev + $(abi epoll_event.events)));
    _c("epoll_event.data", load64(ev + $(abi epoll_event.data)));
    _c("epoll_event_events", epoll_event_events(ev));
    _c("epoll_event_data", epoll_event_data(ev));
    var ts = timerspec_new(9000001, 9000002);
    _c("timerspec_new's size", _al_size);
    _c("itimerspec.it_interval", load64(ts + $(abi itimerspec.it_interval)));
    _c("itimerspec.it_value", load64(ts + $(abi itimerspec.it_value)));
    var ss = sigset_new();
    _c("sigset_new's size", _al_size);
    sigset_add(ss, 1); sigset_add(ss, 15);
    _c("a set of 1 and 15", load64(ss));
    return 0;
}
_constants();
_wrappers();
_layouts();
syscall(60, 0);
EOT
} > "$T/p.cyr"
rc=0; ( cd "$T" && ./cc < p.cyr > p 2> err ) || rc=$?
said=$(grep -m1 -E '^(error|warning)|undefined' "$T/err" || true)
[ "$rc" = 0 ] && [ -z "$said" ] || { echo "FAIL: $G: a program that calls the whole peer does not build (rc $rc): $said"; exit 1; }
chmod +x "$T/p"
rc=0; "$T/p" > "$T/out" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: $G: the program exits $rc"; exit 1; }

# ── 2. the constants ─────────────────────────────────────────────────────────────────────────
r0=$GATE_FAILS
awk 'FILENAME == ARGV[1] { if ($0 !~ /^#/ && $1 !~ /\./) k[$1] = $2; next }
    FILENAME == ARGV[2] { name[$1] = 1; next }
    $1 == "C" && $2 in name { v[$2] = $3 }
    END {
        for (n in name) {
            if (!(n in k)) print "consts: " n " has no row in the table of the kernel'"'"'s values"
            else if (n ~ /_BUFSZ$/) { if (v[n] < k[n]) print "consts: " n " is " v[n] ", the kernel writes " k[n] " bytes" }
            else if (v[n] "" != k[n] "") print "consts: " n " is " v[n] ", the kernel says " k[n]
        }
        for (n in k) if (!(n in name)) print "consts: the peer has no " n ", a row of the table"
    }' "$ABI" "$T/names" "$T/out" | LC_ALL=C sort > "$T/bad"
while IFS= read -r l; do bad "$l"; done < "$T/bad"
n=$(wc -l < "$T/names" | tr -d ' ')
[ "$n" -ge 135 ] || bad "consts: only $n constants read (floor 135)"
[ "$GATE_FAILS" = "$r0" ] && ok "consts: $n constants, each the board's own headers' value"

# ── 3. the layouts ───────────────────────────────────────────────────────────────────────────
r0=$GATE_FAILS
got() { awk -v k="C $1 " 'index($0, k) == 1 { print substr($0, length(k) + 1) }' "$T/out"; }
is() { v=$(got "$1"); [ "$v" = "$2" ] || bad "layouts: $1 is $v, want $2"; }
atleast() { v=$(got "$1's size"); [ "${v:-0}" -ge "$2" ] || bad "layouts: $1 takes $v bytes, the kernel reads $2"; }
is epoll_event.events 9000001; is epoll_event.data 9000002; is epoll_event_events 9000001; is epoll_event_data 9000002
is itimerspec.it_interval 9000001; is itimerspec.it_value 9000002; is "a set of 1 and 15" 16385
is "signal_ignore's handler" 1; is "signal_ignore's flags" 0; is "signal_ignore's mask" 0; is "signal_default's handler" 0
# HUP, INT and TERM blocked while a handler of the CLI runs
is "_cbt_sig_on's handler" 9000002; is "_cbt_sig_on's flags" 0; is "_cbt_sig_on's mask" 16387
atleast epoll_event_new "$(abi EPOLL_EVENT_SIZE)"; atleast timerspec_new "$(abi sizeof.itimerspec)"
atleast sigset_new "$(abi sizeof.sigset_t)"
[ "$GATE_FAILS" = "$r0" ] && ok "layouts: epoll_event, itimerspec, sigset and sigaction at the kernel's offsets"

# ── 4. the calls ─────────────────────────────────────────────────────────────────────────────
# `<wrapper> <call> <arguments>`, from each call's man page. `a>b` is an x86_64 number whose row turns the call a into b.
# Every other wrapper `sys_x` of n parameters is the kernel's x(p1 .. pn).
cat > "$T/want" <<'EOT'
sys_open openat -100 p1 p2 p3
sys_stat newfstatat -100 p1 p2 0
sys_lstat newfstatat -100 p1 p2 256
sys_fstatat newfstatat p1 p2 p3 p4
sys_dup2 dup3 p1 p2 0
sys_dup2.same fcntl p1 1 0
sys_mkdir mkdirat -100 p1 p2
sys_rmdir unlinkat -100 p1 512
sys_unlink unlinkat -100 p1 0
sys_symlink symlinkat p1 -100 p2
sys_link linkat -100 p1 -100 p2 0
sys_rename renameat>renameat2 -100 p1 -100 p2
sys_renameat renameat>renameat2 p1 p2 p3 p4
sys_readlink readlinkat -100 p1 p2 p3
sys_chmod fchmodat -100 p1 p2
sys_access faccessat -100 p1 p2
sys_fork clone 17 0 0 0 0
sys_pipe pipe2 p1 0
sys_pause ppoll 0 0 0 0 0
sys_epoll_create epoll_create1 524288
sys_epoll_wait epoll_wait>epoll_pwait p1 p2 p3 p4
sys_inotify_init inotify_init1 0
sys_waitpid wait4 p1 p2 p3 0
sys_reboot reboot 4276215469 672274793 p1 0
sys_sigprocmask rt_sigprocmask p1 p2 p3 8
sys_sigpending rt_sigpending p1 8
sys_sigtimedwait rt_sigtimedwait p1 p2 p3 8
sys_signalfd signalfd4 p1 p2 8 p3
signal_ignore rt_sigaction p1 & 0 8
signal_default rt_sigaction p1 & 0 8
fd_set_nonblocking fcntl p1 3 0 ; fcntl p1 4 2048
fd_restore_flags fcntl p1 4 p2
fd_wait_ready poll>ppoll & 1 p3
timerfd_drain read p1 & 8
EOT
awk 'FILENAME == ARGV[1] { if ($0 !~ /^#/) kr[$1] = $2; next }
    FILENAME == ARGV[2] { if (!($1 in to)) { to[$1] = $5; from[$1] = $4 } next }
    $1 == "F" {
        o = $2; first = 1
        for (i = 3; i <= NF; i++) {
            w = $i
            if (w == ";" && first) { first = 0; continue }
            if (w ~ /^@/) { w = substr(w, 2) + 0
                w = (w >= 1000) ? ((w - 1000 in kr) ? kr[w - 1000] : "no call " w) : (w in to) ? from[w] ">" to[w] : "no row for " w }
            else if (w ~ /^900000[1-9]$/) w = "p" substr(w, 7)
            o = o " " w
        }
        print o
    }' "$KR" "$T/rows" "$T/out" > "$T/made"
awk 'FILENAME == ARGV[1] { no[$1] = 1; next }
    FILENAME == ARGV[2] { n = $1; $1 = ""; sub(/^ /, ""); want[n] = $0; next }
    FILENAME == ARGV[3] {
        if ($1 in no) next
        fns[$1] = 1
        if ($1 in want) next
        w = $1; sub(/^sys_/, "", w); for (i = 1; i <= $2; i++) w = w " p" i
        want[$1] = w; next
    }
    { n = $1; $1 = ""; sub(/^ /, ""); seen[n] = 1
      if (!(n in want)) print "calls: " n " is no wrapper"
      else if ($0 != want[n]) print "calls: " n " makes " $0 ", want " want[n] }
    END { for (n in want) if (!(n in seen)) print "calls: " n " was not called: take its row out of WANT, or its fn is gone" }' \
    "$T/plain1" "$T/want" "$T/fns" "$T/made" | LC_ALL=C sort > "$T/bad"
r0=$GATE_FAILS
while IFS= read -r l; do bad "$l"; done < "$T/bad"
n=$(wc -l < "$T/made" | tr -d ' ')
[ "$n" -ge 130 ] || bad "calls: only $n wrappers called (floor 130)"
[ "$GATE_FAILS" = "$r0" ] && ok "calls: $n wrappers, $(wc -l < "$T/want" | tr -d ' ') of them not the call of their own name"

# ── 5. the filters ───────────────────────────────────────────────────────────────────────────
# A sock_filter's k is the upper half of its word, so a name becomes one as `SYS_X << 32`.
r0=$GATE_FAILS
find lib cbt programs tests benches fuzz -name '*.*cyr' | LC_ALL=C sort > "$T/files"
n=$(wc -l < "$T/files" | tr -d ' ')
[ "$n" -ge 1300 ] || bad "filters: only $n files read (floor 1300)"
xargs grep -nE '^[^#]*[^A-Za-z0-9_]SYS_[A-Z0-9_]+ *<< *32' < "$T/files" > "$T/bad" || true
while IFS= read -r l; do bad "filters: $l (take the name less 1000 under #ifdef CYRIUS_ARCH_RISCV64)"; done < "$T/bad"
[ "$GATE_FAILS" = "$r0" ] && ok "filters: none of $n files compares a SYS_ name with the kernel's number"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS failed, $GATE_ROWS passed"; exit 1; fi
echo "PASS: $G ($GATE_ROWS rows: the riscv64 peer's constants, layouts and calls are the kernel's)"
