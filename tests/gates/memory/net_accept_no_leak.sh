#!/bin/sh
# v6.4.61 regression: lib/net.cyr sock_accept must NOT allocate on the would-block
# (nothing-pending) path — the accept-per-poll bump-heap leak that OOMs long-running
# non-blocking accept-poll daemons (issue 2026-07-12-net-sock-accept-per-poll-alloc-
# leak). A non-blocking listener polled 100k times with nothing pending must grow the
# bump heap by 0 bytes after the first poll (which lazily builds the would-block
# Result singleton). Pre-fix this grew ~40 B/poll (client_addr+addrlen+Err box).
# 6.7.21 (test-suite pass B): only the probe's own setup exits (1 socket, 2 bind, 3 listen) are a
# SKIP. Any other exit was one too — so a compiler that emitted NOTHING (the empty probe ran as an
# empty shell script and exited 0) read as "socket unavailable". The probe must be a non-empty ELF,
# and an exit outside 1-5 / 42 is a FAIL. The compiler is $CYCC (the tree's build/cycc by default).
# CHANGELOG [6.7.21]
# 6.7.22 (test-suite pass D): the polls must BE would-block ones. Any refusal that allocates nothing
# passed (a sock_accept that answers EINVAL to everything). Exit 5 = the first poll was not
# Err(11). The mutants: 16 bytes on the path, and that EINVAL. CHANGELOG [6.7.22]
# mutant: boxed_again lib/net.cyr _net_eagain "return Err(_NET_EAGAIN);" => "alloc(16); return Err(_NET_EAGAIN);" -> "sock_accept LEAKS on the would-block path"
# mutant: never_polls lib/net.cyr sock_accept "var cfd = _net_os_accept(fd);" => "var cfd = 0 - 22;" -> "the first poll was not Err(11)"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: no compiler at $CC"; exit 77; }
T=$(mktemp --suffix=.cyr) && [ -f "$T" ] || { echo "FAIL: net_accept_no_leak: mktemp --suffix=.cyr failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
B=$(mktemp) && [ -f "$B" ] || { echo "FAIL: net_accept_no_leak: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
E=$(mktemp) && [ -f "$E" ] || { echo "FAIL: net_accept_no_leak: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$B" "$E"' EXIT

cat > "$T" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/fmt.cyr"
include "lib/result.cyr"
include "lib/net.cyr"
fn main(): i64 {
    alloc_init();
    var lfd = syscall(41, 2, 1, 0);        # socket(AF_INET, SOCK_STREAM, 0)
    if (lfd < 0) { return 1; }
    sock_reuse(lfd);
    var br_t, br = sock_bind(lfd, 0, 0);   # INADDR_ANY, ephemeral port
    if (is_ok(br_t) == 0) { return 2; }
    var lr_t, lr = sock_listen(lfd, 16);
    if (is_ok(lr_t) == 0) { return 3; }
    sock_set_nonblocking(lfd);
    var w_t, w = sock_accept(lfd);         # warm-up
    if (is_ok(w_t) == 1) { return 5; }     # the path under test is Err(EAGAIN)
    if (w != 11) { return 5; }
    var before = alloc_used();
    var i = 0;
    while (i < 100000) { var r_t, r = sock_accept(lfd); i = i + 1; }
    var grew = alloc_used() - before;
    sock_close(lfd);
    if (grew == 0) { return 42; }
    return 4;
}
var e = main();
syscall(60, e);
EOF

"$CC" < "$T" > "$B" 2>"$E" || { echo "FAIL: probe did not compile:"; cat "$E"; exit 1; }
[ "$(head -c 4 "$B" | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] \
    || { echo "FAIL: net_accept_no_leak: the probe compiled (rc 0) to $(wc -c < "$B") bytes that are not an ELF"; exit 1; }
chmod +x "$B"
rc=0; "$B" || rc=$?
if [ "$rc" -eq 42 ]; then
    echo "PASS: sock_accept would-block path is alloc-free (0 growth over 100k polls)"
    exit 0
elif [ "$rc" -eq 4 ]; then
    echo "FAIL: sock_accept LEAKS on the would-block path (bump heap grew over 100k polls)"; exit 1
elif [ "$rc" -eq 5 ]; then
    echo "FAIL: net_accept_no_leak: the first poll was not Err(11), would-block: the loop measured another path"; exit 1
elif [ "$rc" -ge 1 ] && [ "$rc" -le 3 ]; then
    echo "SKIP: probe setup returned $rc (socket/bind/listen unavailable in this env)"; exit 77
else
    echo "FAIL: net_accept_no_leak: the probe exited $rc (42 = no growth, 4 = a leak, 5 = not would-block, 1-3 = no socket)"; exit 1
fi
