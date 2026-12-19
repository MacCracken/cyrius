#!/bin/sh
# thread_stack_no_huge_page.sh — 6.7.22 (issues/archived/2026-12-19-agnosai-a-threads-stack-lands-on-a-huge-page.md).
# A thread's stack is mapped MAP_STACK, so Linux never backs it with a huge page.
#
# THE DEFECT. lib/thread.cyr's mmap_stack mapped 2 MiB and a page or two with MAP_PRIVATE | MAP_ANONYMOUS. Linux 6.7
# and later line such a mapping up with a huge page, and where /sys/kernel/mm/transparent_hugepage/enabled is
# `always` the thread's first push faulted in a whole one, which the kernel zeroed (about 50 us a thread).
# Whether the mapping could be lined up hung on what else was mapped, so a program paid it or not by accident.
#
# HOW IT IS SEEN, without a clock: a MAP_STACK mapping carries `nh` (VM_NOHUGEPAGE) in /proc/self/smaps. The
# probe prints the address of a thread's local and then its own smaps, from inside that thread.
#   N1  thread_create's stack is `nh`
#   N2  thread_create_detached's stack is `nh`
#   N3  control: an anonymous mapping of the same size without the flag is not (so N1 / N2 can be red)
#
# Exit 77, named: a kernel before 6.7 (the flag does nothing there) or built without huge pages (it shows no
# `nh`), no /proc/self/smaps, no compiler.
#
# mutant: no_map_stack lib/thread.cyr mmap_stack "MAP_PRIVATE | MAP_ANONYMOUS | MAP_STACK" => "MAP_PRIVATE | MAP_ANONYMOUS" -> "N1 thread_create"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=thread_stack_no_huge_page
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
[ "$(uname -s)" = Linux ] && [ -r /proc/self/smaps ] || { echo "SKIP: $G: no /proc/self/smaps to read"; exit 77; }
kv=$(uname -r); kmaj=${kv%%.*}; kr=${kv#*.}; kmin=${kr%%[!0-9]*}
if [ "$kmaj" -lt 6 ] || { [ "$kmaj" -eq 6 ] && [ "${kmin:-0}" -lt 7 ]; }; then
    echo "SKIP: $G: Linux $kv ignores MAP_STACK (it means no huge page since 6.7)"; exit 77
fi
[ -d /sys/kernel/mm/transparent_hugepage ] || { echo "SKIP: $G: this kernel has no huge pages to refuse"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT

cat > "$D/p.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/chrono.cyr"
include "lib/thread.cyr"

var _done = 0;

fn dump(): i64 {
    var buf[4096];
    var fd = sys_open("/proc/self/smaps", 0, 0);
    if (fd < 0) { return 0; }
    var n = sys_read(fd, &buf, 4096);
    while (n > 0) { sys_write(1, &buf, n); n = sys_read(fd, &buf, 4096); }
    sys_close(fd);
    return 0;
}
fn worker(name): i64 {
    var here = 0;
    sys_write(1, "AT ", 3); sys_write(1, name, strlen(name)); sys_write(1, " ", 1);
    fmt_int(&here); sys_write(1, "\n", 1);
    dump();
    atomic_store(&_done, 1);
    return 0;
}
fn main(): i64 {
    alloc_init();
    var t = thread_create(&worker, "N1");
    if (t == 0) { return 3; }
    thread_join(t);
    atomic_store(&_done, 0);
    if (thread_create_detached(&worker, "N2") <= 0) { return 4; }
    while (atomic_load(&_done) == 0) { sleep_ms(1); }
    # the control: thread_create's mapping, flag for flag, without MAP_STACK
    var m = syscall(SYS_MMAP, 0, THREAD_STACK_SIZE + THREAD_TLS_SIZE + THREAD_GUARD_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, 0 - 1, 0);
    if (m < 0) { return 5; }
    sys_write(1, "AT N3 ", 6); fmt_int(m + 4096); sys_write(1, "\n", 1);
    dump();
    return 0;
}
var r = main();
sys_exit(r);
EOF
rc=0
"$CC" < "$D/p.cyr" > "$D/p" 2> "$D/e" || rc=$?
[ "$rc" = 0 ] && [ -s "$D/p" ] || { echo "FAIL: $G: the probe does not compile (rc $rc): $(grep -m1 '^error' "$D/e")"; exit 1; }
chmod +x "$D/p"
TO=""; command -v timeout > /dev/null 2>&1 && TO="timeout 60"
rc=0
$TO "$D/p" > "$D/out" < /dev/null || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: $G: the probe exited $rc (3 / 4: no thread, 5: no mapping)"; exit 1; }

# After each `AT <row> <address>` comes a whole smaps: the mapping that holds the address, and its VmFlags.
# Hexadecimal bounds are compared as zero-padded text (awk's numbers are doubles).
awk '
    function hex(d,   h, q, r) {   # a decimal address, as 16 hex digits (exact below 2^53)
        h = ""
        while (d > 0) { q = int(d / 16); r = d - q * 16; h = substr("0123456789abcdef", r + 1, 1) h; d = q }
        return pad(h)
    }
    function pad(h) { while (length(h) < 16) h = "0" h; return h }
    $1 == "AT" { row = $2; at = hex($3); inside = 0; next }
    $1 ~ /^[0-9a-f]+-[0-9a-f]+$/ { split($1, b, "-"); inside = (row != "" && at >= pad(b[1]) && at < pad(b[2])); next }
    inside && $1 == "VmFlags:" { f = " no"; for (i = 2; i <= NF; i++) if ($i == "nh") f = " yes"; print row f; inside = 0; row = "" }
' "$D/out" > "$D/flags"

pass=0; fail=0
row() {  # row <id> <want yes|no> <text>
    _g=$(sed -n "s/^$1 //p" "$D/flags")
    if [ "$_g" = "$2" ]; then echo "  ok: $1 $3"; pass=$((pass + 1))
    else echo "  FAIL: $1 $3: want nh=$2 in its VmFlags, got '${_g:-no such mapping}'"; fail=$((fail + 1)); fi
}
row N1 yes "thread_create's stack is never a huge page"
row N2 yes "thread_create_detached's stack is never a huge page"
row N3 no "control: the same mapping without MAP_STACK may be one"
[ "$((pass + fail))" = 3 ] || { echo "FAIL: $G: $((pass + fail)) rows ran, want 3"; exit 1; }
[ "$fail" = 0 ] || { echo "FAIL: $G: $fail of 3 rows red"; exit 1; }
echo "PASS: $G: 3/3 rows"
