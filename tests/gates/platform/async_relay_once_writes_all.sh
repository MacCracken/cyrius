#!/bin/sh
# async_relay_once_writes_all.sh — async_relay_once loses no byte it read: every count it answers is
# exactly the source's advance. A would-block write side stops it when the source can be moved back
# — a regular file, put back by what was read and not written, the answer the bytes the write side
# took or -EAGAIN for none (6.7.21's D3, the user's, as sendfile does); a source that cannot be moved
# back (a pipe, a socket) waits until the write side is writable and writes all it read (6.7.20's
# agent default a16). A short write resumes at the remainder.
#
# ⛔ WHY. Through 6.7.19 every arm (lib/async.cyr — x86_64 / aarch64 Linux and cx — async_macos.cyr,
# async_agnos.cyr, async_win.cyr) read once, wrote once and returned the bytes WRITTEN: what a short
# or would-block write left was consumed from the source and lost — a 32 MiB file relayed into a
# non-blocking loopback socket answered 2,633,835 with the file read to its end (x86_64 Linux).
# 6.7.20's a16 waited at every would-block, so the same relay into a socket whose peer never reads
# never returned (the filed repro: 124 under timeout 20). The wait is fd_wait_ready (poll / BSD poll /
# WSAPoll); cx has none — cxvm serves poll only as a sleep, so fd_wait_ready answers -ENOSYS there —
# and sleeps 1 ms between tries instead.
#
# ROWS (G1 - G3: a 1 MiB file relayed, len 2 MiB a call, into the probe's own stdout — a pipe made
# NON-BLOCKING, whose reader drains nothing before the first call has answered. The probe prints the pipe's
# room (F_GETPIPE_SZ) and its first call as `relayed <count> pos <file position>`, then relays until EOF, waiting for stdout at each
# -EAGAIN (fd_wait_ready; on cx a 1 ms sleep when it answers -ENOSYS), and exits 0 only when every
# count was the file's advance, every -EAGAIN left the file where it was, and the counts total 1 MiB)
#   ⚠ The room is ASKED FOR and the reader waits for the `relayed` line (6.7.22). It was 65536 and a reader 1 s
#   late: Linux gives a new pipe 2 pages once the user's pipes pass fs.pipe-user-pages-soft, and a probe that starts
#   late meets a draining reader, so a loaded box read `relayed 8192` / `relayed 131072`. RELAY_ROOM=8192 gives the
#   probe such a pipe and RELAY_LATE=3 such a start: the gate passes with either.
#   G1  x86_64 Linux: `relayed 65536 pos 65536` (the pipe's room; the file moved back past it), exit
#       0, and the reader received the file byte-identical (6.7.19: `relayed 65536 pos 1048576`;
#       6.7.20: `relayed 1048576 pos 1048576` after waiting for the reader)
#   G2  cx (cxvm on this host): the same — the move-back rides cxvm's host lseek
#   G3  aarch64 Linux under qemu-aarch64 (a named SKIP without it): the same
#   G4  Windows under wine (a named SKIP without it): tests/tcyr/crossos/async_relay_once_writes_
#       every_byte.tcyr built for PE, `<N> passed, 0 failed` with N at its floor (65; R2 and R9 skip
#       by name — no sys_pipe, no /dev on Windows) — WSAEWOULDBLOCK stops a file source with its
#       pointer moved back (R7: -10035 relayed again, the position unchanged), R8's socket source
#       waits on WSAPoll, and R6's expired send timeout is -WSAETIMEDOUT
#   G5  agnos, against the scripted fake kernel (tests/fixtures/agnos_sctrace.cyr): a probe relays
#       fd 20 into itself, len 1000. Under `rgwshort` (read#5 on a file answers min(len, 700),
#       write#1 on fd 20 accepts min(count, 2)) the relay answers 700 (`sc 999 1 700`) and its
#       writes ask for 700, 698, ..., 2 — 350 writes, each at the remainder (its buffer address
#       advanced by what the writes before it took); under `rgwfail` (write#1 on fd 20 answers -1)
#       it answers -1 after that one write. agnos has no non-blocking fd: its blocking write is the
#       wait, no write would-block, and a short one resumes (6.7.19: `sc 999 1 2`, one write — the
#       698 bytes lost)
#   G6  x86_64 Linux: the same .tcyr natively under timeout(1), `<N> passed, 0 failed` with N at its
#       floor (88) — R6: a BLOCKING socket's -EAGAIN is SO_SNDTIMEO's expiry and the answer, never a
#       wait; R7: the filed repro returns and relays on to EOF; R8: a socket source waits (a16); R9:
#       a character device (/dev/zero) waits too — on ecb and ach fstat's type is what refuses it
#   G7  the filed repro (issues/archived/2026-12-13-async-relay-once-filed-repro-waits-for-ever-under-a16.md),
#       verbatim — a 32 MiB file into a non-blocking loopback socket whose peer never reads, len
#       64 MiB — natively and under qemu-aarch64 (a named SKIP without it), timeout 20: `written N
#       file pos N` with N > 0, `1 passed, 0 failed`, exit 0 (6.7.20: 124 — it waited in poll)
#   G8  a source that cannot be moved back keeps a16: the probe fills its own stdout (a non-blocking
#       pipe whose reader waits 1 s) until it would block, then relays a FIFO the gate feeds (not
#       stdin: cxvm reads its program there) into it, len 64 KiB; it prints `fill <F> relayed <N>`.
#       On x86_64, cx and qemu-aarch64 (a named SKIP without it): N > 0, exit 0, and the reader
#       received F + N bytes ending with the first N of the FIFO's source (with the wait gone the
#       relay answers -11 and the N bytes it read are lost)
#   G9  the move-back decision on cx: tests/tcyr/crossos/async_relay_moves_back_only_files.tcyr under
#       this host's cxvm, `<N> passed, 0 failed` with N at its floor (23) — a regular file is moved
#       back, /dev/zero and /dev/urandom are not, and (M4) a source whose SEEK_END lies before its
#       position is refused: a guest has no fstat, so the end decides — Darwin's character devices
#       answer 0 there (ecb's and ach's cxvm, which the cross-OS leg runs the file on: CO_CXP); a
#       Linux host gives the shape with a file truncated beneath the read
# Every other host target runs the same .tcyr on its hardware (the cross-OS legs).
#
# MUTANTS (6.7.21 async Y1, 2026-12-14, wine 11.23; each in a scratch copy of the tree):
#   the three async arms from 6.7.20 (a16: no stop)  RED G1 G2 G3 (`relayed 1048576 pos 1048576`), G4
#                                                     (wine 124: R7 relayed again waits), G6 (R7 waits:
#                                                     timeout(1) ends it, 124), G7 x86_64 + aarch64 (124)
#   lib/async.cyr's move-back dropped (a16 kept)      RED G1 G2 G3, G6 (124), G7 x86_64 + aarch64 (124)
#   lib/async.cyr's wait dropped: every would-block   RED G6 (R8 answers -11), G8 x86_64, cx, aarch64
#   stops, the source moved back or not               (`fill 65536 relayed -11`, exit 1)
#   lib/async.cyr's -EAGAIN for a stop that took      RED G1 G2 G3 (the loop reads a false EOF: total
#   nothing answered as 0                             65536, exit 1), G6 (13 failed: R7 0 where -EAGAIN)
#   lib/async.cyr's -ENOSYS sleep removed             RED G8 cx only (`relayed -38`): a cx file source
#                                                     now stops before any wait
#   lib/async.cyr's blocking-fd F_GETFL check removed RED G6 (R6: the timed-out read is moved back, so
#   (6.7.20's review fix)                             the file does not pass the counts; 79 / 1)
#   lib/async_win.cyr's move-back dropped             RED G4 (R3 meets no stop; R7 relayed again waits
#                                                     — wine 124)
#   lib/async_win.cyr's / async_macos.cyr's wait      R8 RED under wine, on cass and on ecb (`R8 relayed
#   dropped (the .tcyr run by hand there)             -10035` / `-35`): R8 reaches the a16 wait there
#   lib/async_agnos.cyr from 79fa71edc (one write,    RED G5 (`sc 999 1 2`, one write of 700) —
#   the bytes written returned)                       measured 2026-12-13 (6.7.20); the arm is unchanged
#   lib/async_macos.cyr's fstat type check removed    R9 RED on ecb and ach (the .tcyr by hand there:
#   (6.7.21 review: the seek decides alone)           `R9 relayed -35`, 85 / 3 — Darwin's seek back on
#                                                     /dev/zero "succeeded", the read's 32 KiB lost), and
#                                                     async_relay_moves_back_only_files M2 / M3 (13 / 4);
#                                                     lib/async.cyr's: green — Linux answers /dev/zero's
#                                                     lseek 0, so the seek refuses it there too
#   lib/async.cyr's end test removed (6.7.21 review:  RED G9 — M4 (21 / 2: the truncated file moved
#   a guest's seek decides alone)                     back to 0); on ecb's and ach's cxvm M2 / M3 RED
#                                                     too (`/dev/zero ... unread 1`, the tail lost)
# Exit 77 = something could not run (no compiler at $CC, no timeout(1), a leg without its qemu-aarch64 or wine);
# never a SKIP line with exit 0 (6.7.22: the legs' were).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
G=async_relay_once_writes_all
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wp"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

pass=0; fail=0; skips=0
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
#ifdef RELAY_SMALL
syscall(SYS_FCNTL, 1, 1031, 8192);          # F_SETPIPE_SZ: the pipe a user past the pipe limit gets
#endif
var room = syscall(SYS_FCNTL, 1, 1032, 0);  # F_GETPIPE_SZ; an error where the host has none
var w = 0;
var pos = 0;
var total = 0;
var calls = 0;
var stops = 0;
if (rc == 0) {
    var go = 1;
    while (go == 1) {
        var b = sys_lseek(sfd, 0, 1);
        var x = async_relay_once(0, sfd, 1, buf, M1 * 2);
        var a = sys_lseek(sfd, 0, 1);
        if (calls == 0) {                            # the reader starts on this line
            w = x;
            pos = a;
            sys_write(2, "room ", 5); fmt_int_fd(2, room);
            sys_write(2, "\nrelayed ", 9); fmt_int_fd(2, w); sys_write(2, " pos ", 5); fmt_int_fd(2, pos);
            sys_write(2, "\n", 1);
        }
        calls = calls + 1;
        if (x == 0 - 11) {
            stops = stops + 1;
            if (a != b) { rc = 5; go = 0; }              # a stop left the file moved
            var r = fd_wait_ready(1, 1, 0 - 1);
            if (r == 0 - 38) { syscall(SYS_POLL, 0, 0, 1); }   # cx: no fd wait, a 1 ms sleep
            if (r < 0) {
                if (r != 0 - 38 && r != 0 - 4) { rc = 8; go = 0; }
            }
        } else {
            if (x <= 0) { go = 0; }
            if (x > 0) {
                if (x != a - b) { rc = 6; go = 0; }      # a count that was not the file's advance
                total = total + x;
            }
            if (x < 0) { rc = 7; }
        }
    }
    file_close(sfd);
}
sys_write(2, "total ", 6); fmt_int_fd(2, total); sys_write(2, " calls ", 7); fmt_int_fd(2, calls);
sys_write(2, " stops ", 7); fmt_int_fd(2, stops); sys_write(2, "\n", 1);
if (rc == 0) {
    if (total != M1) { rc = 1; }
}
syscall(60, rc);
EOF

if [ -n "${RELAY_ROOM:-}" ]; then { echo '#define RELAY_SMALL'; cat "$T/probe.cyr"; } > "$T/probe2.cyr" && mv "$T/probe2.cyr" "$T/probe.cyr"; fi
# The reader of a probe's stdout, run in its directory: nothing is read before the first call has answered or the
# probe has ended. After 20 s it reads anyway, so a relay that waits for its reader still ends, and shows it.
_drain() {
    i=0
    while [ ! -s rc ] && ! grep -q '^relayed .*pos [0-9]' err 2> /dev/null && [ $i -lt 200 ]; do sleep 0.1; i=$((i + 1)); done
    cat > got.bin
}
# Run the probe `$2` (with the runner words in $3..) in the scratch dir `$1`, its stdout a pipe read by `_drain`;
# leave `got.bin`, `err` and `rc` there.
_run() {
    d=$1; shift
    ( cd "$d" && { sleep "${RELAY_LATE:-0}"; timeout 60 "$@" 2> err; echo $? > rc; } | _drain )
}

# A row: the first call's line, the exit and the bytes the reader received.
_row() {
    name=$1; d=$2
    line=$(cat "$d/err" 2>/dev/null | tr -d '\r' | grep -m1 '^relayed' || true)
    tl=$(cat "$d/err" 2>/dev/null | tr -d '\r' | grep -m1 '^total' || true)
    rc=$(cat "$d/rc" 2>/dev/null || echo none)
    # The pipe's room; where the host does not say (cxvm has no F_GETPIPE_SZ), what the first call took, when that is
    # whole pages and short of the file.
    room=$(cat "$d/err" 2>/dev/null | tr -d '\r' | sed -n 's/^room //p' | head -1)
    if [ "${room:-0}" -le 0 ] 2> /dev/null; then
        room=$(printf '%s' "$line" | sed -n 's/^relayed \([0-9][0-9]*\) .*/\1/p'); room=${room:-0}
        if [ "$room" -le 0 ] || [ "$room" -ge 1048576 ] || [ $((room % 4096)) -ne 0 ]; then room="<whole pages, short of the file>"; fi
    fi
    if [ "$line" = "relayed $room pos $room" ] && [ "$rc" = 0 ] && cmp -s "$d/got.bin" "$d/_relay_src.bin"; then ok
    else bad "$name: '$line' ($tl), exit $rc, received $(wc -c < "$d/got.bin" 2>/dev/null | tr -d ' ') B (want 'relayed $room pos $room', the pipe's room, exit 0, the file byte-identical)"; fi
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
        ( cd "$T/g2" && { sleep "${RELAY_LATE:-0}"; timeout 60 "$T/cxvm" < p.cyx 2> err; echo $? > rc; } | _drain )
        _row "G2 cx (cxvm)" "$T/g2"
    else bad "G2: the probe does not build for cx: $(grep -m2 error "$T/g2/build" | tr '\n' ' ')"; fi
fi

# G3 — aarch64 Linux under qemu-aarch64.
if ! command -v qemu-aarch64 >/dev/null 2>&1; then
    echo "  SKIP: G3 (no qemu-aarch64 on PATH) — pi runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr"; skips=$((skips + 1))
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
    echo "  SKIP: G4 (no wine on PATH) — cass runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr"; skips=$((skips + 1))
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
        if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge 65 ]; then ok
        else bad "G4 wine: exit $rc, '$sl' (want 65+ passed, 0 failed): $(tr -d '\r' < "$T/g4/out" | grep -m4 FAIL | tr '\n' ' ')"; fi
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
    if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge 88 ]; then ok
    else bad "G6 x86_64 Linux: exit $rc (124: timeout(1) ended a relay that waited), '$sl' (want 88+ passed, 0 failed), last group: $(grep '^===' "$T/g6/out" | tail -1) $(grep -m4 FAIL "$T/g6/out" | tr '\n' ' ')"; fi
fi

# G7 — the filed repro, verbatim, natively and under qemu-aarch64: it returns, written == file pos.
cat > "$T/repro.cyr" <<'EOF'
include "lib/assert.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/io.cyr"
include "lib/net.cyr"
include "lib/async.cyr"
include "lib/chrono.cyr"

var M32 = 33554432;
var M64 = 67108864;

fn _port(fd): i64 {
    var sa[16];
    var sl[8];
    store64(&sl, 16);
    if (sys_getsockname(fd, &sa, &sl) != 0) { return 0 - 1; }
    return ((load8(&sa + 2) & 0xFF) << 8) | (load8(&sa + 3) & 0xFF);
}

alloc_init();
var buf = alloc(M64);
var src = "_relay_probe.bin";
file_write_all(src, buf, M32);
var sfd = file_open(src, 0, 0);
var lt, lfd = tcp_socket();
sock_bind(lfd, INADDR_LOOPBACK(), 0);
sock_listen(lfd, 4);
var ct, cfd = tcp_socket();
sock_connect(cfd, INADDR_LOOPBACK(), _port(lfd));
var at, afd = sock_accept(lfd);
sock_set_nonblocking(cfd);
var rt = async_new();
var w = async_relay_once(rt, sfd, cfd, buf, M64);
var pos = sys_lseek(sfd, 0, 1);
sys_write(1, "written ", 8); fmt_int_fd(1, w); sys_write(1, " file pos ", 10); fmt_int_fd(1, pos);
sys_write(1, "\n", 1);
assert_eq(w, pos, "relay writes every byte it read from the source (none dropped)");
file_close(sfd);
xunlink(src);
var r = assert_summary();
EOF
# A G7 row: `$1` the name, `$2` the scratch dir holding `out` and `rc`.
_g7() {
    wl=$(grep -m1 '^written' "$2/out" 2>/dev/null || true)
    wn=$(printf '%s\n' "$wl" | sed -n 's/^written \([0-9][0-9]*\) file pos \([0-9][0-9]*\)$/\1 \2/p')
    rc=$(cat "$2/rc" 2>/dev/null || echo none)
    set -- "$1" $wn
    if [ "$rc" = 0 ] && [ $# = 3 ] && [ "$2" = "$3" ] && [ "$2" -gt 0 ] && grep -q '^1 passed, 0 failed' "$G7D/out"; then ok
    else bad "$1: exit $rc (124: it waited in poll), '$wl' (want 'written N file pos N', N > 0, exit 0)"; fi
}
mkdir -p "$T/g7"
"$CC" < "$T/repro.cyr" > "$T/g7/p" 2> "$T/g7/build"; chmod +x "$T/g7/p"
if [ ! -s "$T/g7/p" ]; then bad "G7: the filed repro does not build: $(grep -m2 error "$T/g7/build" | tr '\n' ' ')"
else
    ( cd "$T/g7" && { timeout 20 ./p > out 2>&1; echo $? > rc; } )
    G7D="$T/g7"; _g7 "G7 x86_64 Linux" "$T/g7"
fi
if ! command -v qemu-aarch64 >/dev/null 2>&1; then
    echo "  SKIP: G7 aarch64 (no qemu-aarch64 on PATH) — pi runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr's R7"; skips=$((skips + 1))
elif [ ! -s "$T/cycc_a64" ]; then bad "G7 aarch64: no aarch64 compiler from this tree"
else
    mkdir -p "$T/g7a"
    "$T/cycc_a64" < "$T/repro.cyr" > "$T/g7a/p" 2> "$T/g7a/build"; chmod +x "$T/g7a/p"
    if [ ! -s "$T/g7a/p" ]; then bad "G7 aarch64: the filed repro does not build: $(grep -m2 error "$T/g7a/build" | tr '\n' ' ')"
    else
        ( cd "$T/g7a" && { timeout 20 qemu-aarch64 ./p > out 2>&1; echo $? > rc; } )
        G7D="$T/g7a"; _g7 "G7 aarch64 (qemu-aarch64)" "$T/g7a"
    fi
fi

# G8 — a FIFO source into a full non-blocking pipe (stdout) keeps a16: it waits, then writes all
# it read. (A FIFO, not stdin: cxvm reads its program from stdin.)
cat > "$T/probe8.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/syscalls.cyr"
include "lib/io.cyr"
include "lib/async.cyr"

alloc_init();
var K64 = 65536;
var buf = alloc(K64 * 2);
memset(buf, 0x5A, K64);
var rc = 0;
var src = file_open("_src8.fifo", 0, 0);
if (src < 0) { rc = 3; }
if (fd_set_nonblocking(1) < 0) { rc = 4; }
var fill = 0;
var w = 0;
if (rc == 0) {
    var go = 1;
    while (go == 1) {
        var x = sys_write(1, buf, K64);
        if (x > 0) { fill = fill + x; } else { go = 0; }
    }
    w = async_relay_once(0, src, 1, buf + K64, K64);
}
sys_write(2, "fill ", 5); fmt_int_fd(2, fill); sys_write(2, " relayed ", 9); fmt_int_fd(2, w);
sys_write(2, "\n", 1);
if (rc == 0) {
    if (fill <= 0) { rc = 2; }
    if (w <= 0) { rc = 1; }
}
syscall(60, rc);
EOF
# Run `$2..` in the scratch dir `$1`, a writer feeding src8.bin into its FIFO `_src8.fifo`, its
# stdout a pipe whose reader waits 1 s; then the row `$name`.
_g8() {
    d=$1; shift
    rm -f "$d/_src8.fifo"
    if ! mkfifo "$d/_src8.fifo" 2>/dev/null; then bad "$name: mkfifo failed"; return 0; fi
    cat "$T/src8.bin" > "$d/_src8.fifo" 2>/dev/null &
    wp=$!
    ( cd "$d" && { timeout 60 "$@" 2> err; echo $? > rc; } | { sleep 1; cat > got.bin; } )
    kill "$wp" 2>/dev/null || true                   # the writer may have finished already
    wait "$wp" 2>/dev/null || true
    l=$(tr -d '\r' < "$d/err" 2>/dev/null | grep -m1 '^fill' || true)
    fv=$(printf '%s\n' "$l" | sed -n 's/^fill \([0-9][0-9]*\) relayed \(-*[0-9][0-9]*\)$/\1/p')
    nv=$(printf '%s\n' "$l" | sed -n 's/^fill \([0-9][0-9]*\) relayed \(-*[0-9][0-9]*\)$/\2/p')
    rc=$(cat "$d/rc" 2>/dev/null || echo none)
    gs=$(wc -c < "$d/got.bin" 2>/dev/null | tr -d ' ')
    same=no
    if [ -n "$nv" ] && [ "$nv" -gt 0 ] 2>/dev/null; then
        tail -c "$nv" "$d/got.bin" > "$d/t.bin"; head -c "$nv" "$T/src8.bin" > "$d/h.bin"
        cmp -s "$d/t.bin" "$d/h.bin" && same=yes
    fi
    if [ "$rc" = 0 ] && [ -n "$fv" ] && [ "$same" = yes ] && [ "$gs" = $((fv + nv)) ]; then ok
    else bad "$name: exit $rc, '$l', received ${gs:-0} B, the relayed tail in order: $same (want exit 0, N > 0, F + N bytes ending with the source's first N)"; fi
}
head -c 1048576 "$T/g1/_relay_src.bin" > "$T/src8.bin" 2>/dev/null || true
if [ ! -s "$T/src8.bin" ]; then bad "G8: no source file (G1's probe did not write one)"
else
    mkdir -p "$T/g8"
    "$CC" < "$T/probe8.cyr" > "$T/g8/p" 2> "$T/g8/build"; chmod +x "$T/g8/p"
    name="G8 x86_64 Linux"
    if [ -s "$T/g8/p" ]; then _g8 "$T/g8" ./p
    else bad "G8: the probe does not build: $(grep -m2 error "$T/g8/build" | tr '\n' ' ')"; fi
    if [ -s "$T/cycc_cx" ] && [ -s "$T/cxvm" ]; then
        mkdir -p "$T/g8c"
        "$T/cycc_cx" < "$T/probe8.cyr" > "$T/g8c/p.cyx" 2> "$T/g8c/build"
        name="G8 cx (cxvm)"
        if [ -s "$T/g8c/p.cyx" ]; then _g8 "$T/g8c" sh -c '"$1" < p.cyx' sh "$T/cxvm"
        else bad "G8: the probe does not build for cx: $(grep -m2 error "$T/g8c/build" | tr '\n' ' ')"; fi
    else bad "G8 cx: no cx compiler or cxvm from this tree"; fi
    if ! command -v qemu-aarch64 >/dev/null 2>&1; then
        echo "  SKIP: G8 aarch64 (no qemu-aarch64 on PATH) — pi runs tests/tcyr/crossos/async_relay_once_writes_every_byte.tcyr's R8"; skips=$((skips + 1))
    elif [ ! -s "$T/cycc_a64" ]; then bad "G8 aarch64: no aarch64 compiler from this tree"
    else
        mkdir -p "$T/g8a"
        "$T/cycc_a64" < "$T/probe8.cyr" > "$T/g8a/p" 2> "$T/g8a/build"; chmod +x "$T/g8a/p"
        name="G8 aarch64 (qemu-aarch64)"
        if [ -s "$T/g8a/p" ]; then _g8 "$T/g8a" qemu-aarch64 ./p
        else bad "G8: the probe does not build for aarch64: $(grep -m2 error "$T/g8a/build" | tr '\n' ' ')"; fi
    fi
fi

# G9 — the move-back decision on cx: a guest has no fstat, so a source whose SEEK_END lies before its
# position is refused (M4); a regular file is moved back, /dev/zero and /dev/urandom are not.
tc9=async_relay_moves_back_only_files
if [ -s "$T/cycc_cx" ] && [ -s "$T/cxvm" ]; then
    mkdir -p "$T/g9"
    "$T/cycc_cx" < "tests/tcyr/crossos/$tc9.tcyr" > "$T/g9/t.cyx" 2> "$T/g9/build"
    if [ -s "$T/g9/t.cyx" ]; then
        rc=0; ( cd "$T/g9" && timeout 60 "$T/cxvm" < t.cyx > out 2>&1 ) || rc=$?
        sl=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$T/g9/out" | tail -1) || sl=""
        np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
        nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
        if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge 23 ]; then ok
        else bad "G9 cx (cxvm): exit $rc, '$sl' (want 23+ passed, 0 failed): $(grep -m4 FAIL "$T/g9/out" | tr '\n' ' ')"; fi
    else bad "G9: $tc9.tcyr does not build for cx: $(grep -m2 error "$T/g9/build" | tr '\n' ' ')"; fi
else bad "G9 cx: no cx compiler or cxvm from this tree"; fi

[ $((pass + fail)) -ge 2 ] || bad "only $((pass + fail)) row(s) ran — the gate checked nothing"
echo "$G: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
