#!/bin/sh
# async_relay_once_writes_all.sh — 6.7.20 (agent default a16): async_relay_once writes EVERY byte it
# read before it returns — a short write resumes at the remainder, a would-block write waits until
# the write side is writable and resumes — and answers the count relayed (= the count read).
#
# ⛔ WHY. Every arm (lib/async.cyr — x86_64 / aarch64 Linux and cx — async_macos.cyr, async_agnos.cyr,
# async_win.cyr) read once, wrote once and returned the bytes WRITTEN: what a short or would-block
# write left was consumed from the source and lost. A 32 MiB file relayed into a non-blocking
# loopback socket answered 2,633,835 with the file read to its end (x86_64 Linux). The wait is
# fd_wait_ready (poll / BSD poll / WSAPoll); cx has none — cxvm serves poll only as a sleep, so
# fd_wait_ready answers -ENOSYS there — and sleeps 1 ms between tries instead.
#
# ROWS (a 1 MiB file relayed, len 2 MiB, into the probe's own stdout: a pipe made NON-BLOCKING, whose
# reader waits 1 s before draining — 64 KiB of room, so the first write is short, the next would
# block; the probe prints `relayed <count> pos <file position>`)
#   G1  x86_64 Linux: `relayed 1048576 pos 1048576`, exit 0, and the reader received the file
#       byte-identical (before: `relayed 65536`, exit 1, 64 KiB received)
#   G2  cx (cxvm on this host): the same — the -ENOSYS wait sleeps and resumes (before: 65536; with
#       the cx sleep removed the relay answers -38 after the wait fails)
#   G3  aarch64 Linux under qemu-aarch64 (a named SKIP without it): the same
#   G4  Windows under wine (a named SKIP without it): tests/tcyr/crossos/async_relay_once_writes_
#       every_byte.tcyr built for PE, `<N> passed, 0 failed` with N at its floor (41; R2 skips by
#       name — no sys_pipe on Windows) — WSAEWOULDBLOCK waits on WSAPoll and resumes, and R6's
#       expired send timeout is -WSAETIMEDOUT
#   G5  agnos, against the scripted fake kernel (tests/fixtures/agnos_sctrace.cyr): a probe relays
#       fd 20 into itself, len 1000. Under `rgwshort` (read#5 on a file answers min(len, 700),
#       write#1 on fd 20 accepts min(count, 2)) the relay answers 700 (`sc 999 1 700`) and its
#       writes ask for 700, 698, ..., 2 — 350 writes, each at the remainder (its buffer address
#       advanced by what the writes before it took); under `rgwfail` (write#1 on fd 20 answers -1)
#       it answers -1 after that one write. agnos has no non-blocking fd: its blocking write is the
#       wait, and a short one resumes (before: `sc 999 1 2`, one write — the 698 bytes lost)
#   G6  x86_64 Linux: the same .tcyr natively under timeout(1), `<N> passed, 0 failed` with N at its
#       floor (50) — R6: a BLOCKING socket's -EAGAIN is SO_SNDTIMEO's expiry and the answer, never
#       a wait (the review fix of a16: Linux and macOS waited it out in poll for ever, so a relay a
#       program had bounded with sock_set_send_timeout hung)
# Every other host target runs the same .tcyr on its hardware (the cross-OS legs).
#
# MUTANTS (measured 2026-12-13, 6.7.20 w4lib lane, M2; wine 11.23; each in a scratch copy of the tree):
#   the four async arms from 79fa71edc        RED G1 G2 G3 (`relayed 65536`), G4 (25 / 9: R1 and R3
#                                             end -10035 on a full socket)
#   lib/async.cyr's -ENOSYS sleep removed      RED G2 only (`relayed -38`)
#   lib/async.cyr's EAGAIN wait removed (the   RED G1 G2 G3 (`relayed -11`)
#   EAGAIN returned)
#   lib/async_win.cyr's WSAEWOULDBLOCK wait    RED G4 (R1 / R3 end -10035)
#   removed (the error returned)
#   lib/async.cyr's blocking-fd F_GETFL check   RED G6 (R6 waits in poll: timeout(1) ends it, 124)
#   removed (the review fix, 2026-12-13)
#   lib/async_agnos.cyr from 79fa71edc (one     RED G5 (`sc 999 1 2`, one write of 700) — the review
#   write, the bytes written returned)         fix, 2026-12-13: no row ran the agnos arm before G5
# Exit 77 = could not run (no compiler at $CC, no timeout(1)); never a SKIP line with exit 0.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
G=async_relay_once_writes_all
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wp"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$T"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

pass=0; fail=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }

cat > "$T/probe.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/io.cyr"
include "lib/async.cyr"

alloc_init();
var M1 = 1048576;
var buf = alloc(M1 * 2);
var k = 0;
while (k < M1) { store64(buf + k, (k >> 3) * 0x9E3779B97F4A7C15 + 7); k = k + 8; }
var src = "_relay_src.bin";
var rc = 0;
if (file_write_all(src, buf, M1) != M1) { rc = 2; }
var sfd = file_open(src, 0, 0);
if (sfd < 0) { rc = 3; }
if (fd_set_nonblocking(1) < 0) { rc = 4; }
var w = 0;
var pos = 0;
if (rc == 0) {
    w = async_relay_once(0, sfd, 1, buf, M1 * 2);
    pos = sys_lseek(sfd, 0, 1);
    file_close(sfd);
}
sys_write(2, "relayed ", 8); fmt_int_fd(2, w); sys_write(2, " pos ", 5); fmt_int_fd(2, pos);
sys_write(2, "\n", 1);
if (rc == 0) {
    if (w != M1) { rc = 1; }
    if (pos != M1) { rc = 1; }
}
syscall(60, rc);
EOF

# Run the probe `$2` (with the runner words in $3..) in the scratch dir `$1`, its stdout a pipe whose
# reader waits 1 s; leave `got.bin`, `err` and `rc` there.
_run() {
    d=$1; shift
    ( cd "$d" && { timeout 60 "$@" 2> err; echo $? > rc; } | { sleep 1; cat > got.bin; } )
}

# A row: the answer line, the exit and the bytes the reader received.
_row() {
    name=$1; d=$2
    line=$(cat "$d/err" 2>/dev/null | tr -d '\r' | grep -m1 '^relayed' || true)
    rc=$(cat "$d/rc" 2>/dev/null || echo none)
    if [ "$line" = "relayed 1048576 pos 1048576" ] && [ "$rc" = 0 ] && cmp -s "$d/got.bin" "$d/_relay_src.bin"; then ok
    else bad "$name: '$line', exit $rc, received $(wc -c < "$d/got.bin" 2>/dev/null | tr -d ' ') B (want 'relayed 1048576 pos 1048576', exit 0, the file byte-identical)"; fi
}

# G1 — x86_64 Linux.
mkdir -p "$T/g1"
"$CC" < "$T/probe.cyr" > "$T/g1/p" 2> "$T/g1/build"; chmod +x "$T/g1/p"
if [ -s "$T/g1/p" ]; then _run "$T/g1" ./p; _row "G1 x86_64 Linux" "$T/g1"
else bad "G1: the probe does not build: $(grep -m2 error "$T/g1/build" | tr '\n' ' ')"; fi

# G2 — cx, the compiler and the VM built from this tree.
mkdir -p "$T/g2"
"$CC" < src/main_cx.cyr > "$T/cycc_cx" 2> "$T/eb"; chmod +x "$T/cycc_cx"
"$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/eb2"; chmod +x "$T/cxvm"
if [ ! -s "$T/cycc_cx" ] || [ ! -s "$T/cxvm" ]; then bad "G2: cannot build the cx compiler or cxvm from this tree"
else
    "$T/cycc_cx" < "$T/probe.cyr" > "$T/g2/p.cyx" 2> "$T/g2/build"
    if [ -s "$T/g2/p.cyx" ]; then
        ( cd "$T/g2" && { timeout 60 "$T/cxvm" < p.cyx 2> err; echo $? > rc; } | { sleep 1; cat > got.bin; } )
        _row "G2 cx (cxvm)" "$T/g2"
    else bad "G2: the probe does not build for cx: $(grep -m2 error "$T/g2/build" | tr '\n' ' ')"; fi
fi

# G3 — aarch64 Linux under qemu-aarch64.
if ! command -v qemu-aarch64 >/dev/null 2>&1; then
    echo "  SKIP: G3 (no qemu-aarch64 on PATH) — pi runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr"
else
    mkdir -p "$T/g3"
    "$CC" < src/main_aarch64.cyr > "$T/cycc_a64" 2> "$T/eb3"; chmod +x "$T/cycc_a64"
    if [ ! -s "$T/cycc_a64" ]; then bad "G3: cannot build the aarch64 compiler from this tree"
    else
        "$T/cycc_a64" < "$T/probe.cyr" > "$T/g3/p" 2> "$T/g3/build"; chmod +x "$T/g3/p"
        if [ -s "$T/g3/p" ]; then _run "$T/g3" qemu-aarch64 ./p; _row "G3 aarch64 (qemu-aarch64)" "$T/g3"
        else bad "G3: the probe does not build for aarch64: $(grep -m2 error "$T/g3/build" | tr '\n' ' ')"; fi
    fi
fi

# G4 — Windows under wine: the crossos .tcyr.
if ! command -v wine >/dev/null 2>&1; then
    echo "  SKIP: G4 (no wine on PATH) — cass runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr"
else
    mkdir -p "$T/g4" "$WP" "$T/whome"
    tc=async_relay_once_writes_every_byte
    CYRIUS_TARGET_WIN=1 "$CC" < "tests/tcyr/crossos/$tc.tcyr" > "$T/g4/$tc.exe" 2> "$T/g4/build" || true
    if [ ! -s "$T/g4/$tc.exe" ]; then bad "G4: the PE build of $tc.tcyr produced no binary: $(grep -m2 error "$T/g4/build" | tr '\n' ' ')"
    else
        rc=0
        ( cd "$T/g4" && WINEPREFIX="$WP" HOME="$T/whome" XDG_CACHE_HOME="$T/whome/.cache" WINEDEBUG=-all \
            timeout 240 wine "./$tc.exe" > out 2>&1 ) || rc=$?
        sl=$(tr -d '\r' < "$T/g4/out" | grep -E '^[0-9]+ passed, [0-9]+ failed' | tail -1) || sl=""
        np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
        nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
        if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge 41 ]; then ok
        else bad "G4 wine: exit $rc, '$sl' (want 41+ passed, 0 failed): $(tr -d '\r' < "$T/g4/out" | grep -m4 FAIL | tr '\n' ' ')"; fi
    fi
fi

# G5 — agnos, under the scripted fake kernel: every write resumes at the remainder.
mkdir -p "$T/g5"
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$T/g5/sct" 2> "$T/g5/sct.err"; chmod +x "$T/g5/sct"
cat > "$T/g5/p.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/io.cyr"
include "lib/async.cyr"
var buf[1024];
var fd = file_open("x", 0, 0);
var r = async_relay_once(0, fd, fd, &buf, 1000);
syscall(999, 1, r, 0, 0);
sys_exit(0);
EOF
CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/g5/p.cyr" > "$T/g5/p.bin" 2> "$T/g5/p.err"; chmod +x "$T/g5/p.bin"
if [ ! -s "$T/g5/sct" ]; then bad "G5: the fake-kernel tracer does not build: $(grep -m2 error "$T/g5/sct.err" | tr '\n' ' ')"
elif [ ! -s "$T/g5/p.bin" ]; then bad "G5: the probe does not build for agnos: $(grep -m2 error "$T/g5/p.err" | tr '\n' ' ')"
else
    "$T/g5/sct" "$T/g5/p.bin" rgwshort > "$T/g5/short.log" 2>&1 || true
    "$T/g5/sct" "$T/g5/p.bin" rgwfail > "$T/g5/fail.log" 2>&1 || true
    m=$(awk '$1 == "sc" && $2 == 999 && $3 == 1 { print $4; exit }' "$T/g5/short.log")
    ws=$(awk '$1 == "sc" && $2 == 1 && $3 == 20 { printf "%s%s", s, $5; s = " " } END { print "" }' "$T/g5/short.log")
    off=$(awk '$1 == "sc" && $2 == 1 && $3 == 20 { if (n == 0) b = $4; if ($4 - b != 700 - $5) bad++; n++ } END { print bad + 0 }' "$T/g5/short.log")
    want=$(i=700; s=""; while [ "$i" -ge 2 ]; do s="$s${s:+ }$i"; i=$((i - 2)); done; printf '%s' "$s")
    if [ "$m" = 700 ] && [ "$ws" = "$want" ] && [ "$off" = 0 ]; then ok
    else bad "G5 agnos rgwshort: answered '${m:-none}', $(printf '%s\n' "$ws" | wc -w | tr -d ' ') write(s) starting '$(printf '%s' "$ws" | cut -c1-24)', $off at the wrong address (want 700, 350 writes 700 698 ... 2, each at the remainder)"; fi
    mf=$(awk '$1 == "sc" && $2 == 999 && $3 == 1 { print $4; exit }' "$T/g5/fail.log")
    nf=$(awk '$1 == "sc" && $2 == 1 && $3 == 20 { c++ } END { print c + 0 }' "$T/g5/fail.log")
    if [ "$mf" = -1 ] && [ "$nf" = 1 ]; then ok
    else bad "G5 agnos rgwfail: answered '${mf:-none}' after $nf write(s) (want -1 after one)"; fi
fi

# G6 — x86_64 Linux: the crossos .tcyr natively (R6: an expired send timeout is the answer).
mkdir -p "$T/g6"
tc=async_relay_once_writes_every_byte
"$CC" < "tests/tcyr/crossos/$tc.tcyr" > "$T/g6/t" 2> "$T/g6/build"; chmod +x "$T/g6/t"
if [ ! -s "$T/g6/t" ]; then bad "G6: $tc.tcyr does not build: $(grep -m2 error "$T/g6/build" | tr '\n' ' ')"
else
    rc=0
    ( cd "$T/g6" && timeout 120 ./t > out 2>&1 ) || rc=$?
    sl=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$T/g6/out" | tail -1) || sl=""
    np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
    nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
    if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge 50 ]; then ok
    else bad "G6 x86_64 Linux: exit $rc (124: timeout(1) ended a relay that waited), '$sl' (want 50+ passed, 0 failed), last group: $(grep '^===' "$T/g6/out" | tail -1) $(grep -m4 FAIL "$T/g6/out" | tr '\n' ' ')"; fi
fi

[ $((pass + fail)) -ge 2 ] || bad "only $((pass + fail)) row(s) ran — the gate checked nothing"
echo "$G: $pass passed, $fail failed"
[ "$fail" = 0 ]
