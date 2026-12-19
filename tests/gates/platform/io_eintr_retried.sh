#!/bin/sh
# io_eintr_retried.sh — 6.7.19 (issues/archived/2026-12-08-native-tls-io-and-nb-connect-fail-on-eintr.md):
# native TLS's blocking record I/O and net_connect_nb's wait survive a call a signal interrupted
# (-EINTR), on x86_64 natively and on aarch64 under qemu-aarch64. The cross-OS leg runs the same
# two files on pi, ecb and ach (Windows and agnos raise no EINTR; the files are inert there).
#
# ⛔ WHY. With no ctx deadline, _tn_io_read_full and the blocking loop of _tn_io_write_all
# (lib/tls_native_conn.cyr) failed the ctx with TLS_ERR_IO on -EINTR: Linux never restarts a socket
# call SO_RCVTIMEO / SO_SNDTIMEO bound, so a stop / continue (job control, a debugger) or a handler
# without SA_RESTART ended a TLS session for good. net_connect_sa_nb (lib/net.cyr) made ONE raw
# poll for the connect's completion, and poll(2) is never restarted after a handler: the connect
# read as _NET_CONN_NB_ERR while it was still on its way; that poll also took timeout_ms as a C
# int (2^32 + 300 waited 300 ms). The loops now make the interrupted call again, and the connect
# waits through _net_wait_ms (fd_wait_ready on a monotonic deadline; -EINTR waits again for what
# is left).
#
# ROWS (each file must exit 0 with "<N> passed, 0 failed" and N at least its floor):
#   tests/tcyr/crossos/tls_native_io_eintr.tcyr — a stop / continue and a SIGALRM handler (caught
#     without SA_RESTART, tests/fixtures/sig_interrupt.cyr) 200 ms into _tn_io_read_full and into
#     _tn_io_write_all with the send path full; each beside a raw-call witness that the platform
#     answered -EINTR. 19 rows.
#   tests/tcyr/crossos/net_connect_nb_eintr.tcyr — a connect left pending by a full loopback
#     accept queue: a SIGALRM 100 ms into a 500 ms wait ends in TIMEOUT (not ERR), into a 5 s wait
#     and a no-limit wait connects once the queue frees; 2^32 + 300 ms waits; 0 is one look;
#     _net_wait_ms itself under the signal (no limit for -1 and for 2^62, above 10^12); and (every
#     target) 2^32 + 100 ms against a closed port is the refusal — the Windows arm's WSAPoll cut it
#     to 100 ms (cass is that row's leg). 20 rows.
#
# MUTATION LEDGER (6.7.19; each applied to a scratch copy of the tree, the gate run there, RED):
#   M1 _tn_io_read_full without its `_tn_eintr(r) == 1 -> continue`   -> 4 TLS rows, x86 and a64
#   M2 _tn_io_write_all without its retry                              -> 4 TLS rows, x86 and a64
#   M3 _tn_eintr answering 0 on every target                           -> 8 TLS rows, x86 and a64
#   M4 _net_wait_ms returning -EINTR (`if (r < 0)`)                     -> 8 connect rows, x86 and a64
#   M5 net_connect_sa_nb back to its one raw poll(7) of timeout_ms      -> 6 connect rows x86, 5 a64
#      (aarch64's poll is ppoll with a timespec built from all 64 bits: no 2^32 cut there)
#   M6 _net_wait_ms without its `lim > _NET_WAIT_MS_MAX -> no limit` clamp -> the 2^62 row, x86 and
#      a64 (2^62 x 10^6 wraps the deadline to "now": 0 at the first wake) (the 6.7.19 net review)
#
# Exit 0 green, 1 a failed row, 77 the aarch64 leg skipped by name for want of qemu-aarch64 (it exited 0: 6.7.22).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: io_eintr_retried: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: io_eintr_retried: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC="${CYCC:-$R/build/cycc}"
[ -x "$CC" ] || { echo "FAIL io_eintr_retried: no compiler at $CC"; exit 1; }
fails=0; skips=0

# <compiler> <tcyr> <floor> <runner or ""> <leg>
_row() {
    name=$(basename "$2" .tcyr)
    if ! "$1" < "$2" > "$T/$name.$5" 2> "$T/$name.$5.err" || [ ! -s "$T/$name.$5" ]; then
        echo "  FAIL: $name ($5): did not build: $(grep -m1 error "$T/$name.$5.err")"
        fails=$((fails + 1))
        return
    fi
    chmod +x "$T/$name.$5"
    rc=0
    if [ -n "$4" ]; then timeout 120 "$4" "$T/$name.$5" > "$T/$name.$5.out" 2>&1 || rc=$?
    else timeout 120 "$T/$name.$5" > "$T/$name.$5.out" 2>&1 || rc=$?; fi
    line=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$T/$name.$5.out" | tail -1 || true)
    passed=${line%% passed*}
    if [ "$rc" = 0 ] && [ -n "$line" ] && [ "${line#* passed, 0 failed}" != "$line" ] && [ "$passed" -ge "$3" ]; then
        echo "  ok: $name ($5): $line"
    else
        echo "  FAIL: $name ($5): exit $rc, '${line:-no summary}' (floor $3)"
        grep 'FAIL' "$T/$name.$5.out" | head -8 | sed 's/^/      /' || true
        fails=$((fails + 1))
    fi
}

echo "x86_64 (native):"
_row "$CC" tests/tcyr/crossos/tls_native_io_eintr.tcyr 19 "" x86
_row "$CC" tests/tcyr/crossos/net_connect_nb_eintr.tcyr 20 "" x86

echo "aarch64 (qemu-aarch64):"
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$T/cc_a64" 2> "$T/cc_a64.err" && [ -s "$T/cc_a64" ]; then
        chmod +x "$T/cc_a64"
        _row "$T/cc_a64" tests/tcyr/crossos/tls_native_io_eintr.tcyr 19 qemu-aarch64 a64
        _row "$T/cc_a64" tests/tcyr/crossos/net_connect_nb_eintr.tcyr 20 qemu-aarch64 a64
    else
        echo "  FAIL: cannot cross-build src/main_aarch64.cyr: $(grep -m1 error "$T/cc_a64.err")"
        fails=$((fails + 1))
    fi
else
    echo "  SKIP io_eintr_retried aarch64: qemu-aarch64 not installed (the x86_64 leg ran)"; skips=$((skips + 1))
fi

if [ "$fails" -ne 0 ]; then
    echo "FAIL io_eintr_retried: $fails row(s)"
    exit 1
fi
if [ "$skips" -gt 0 ]; then echo "SKIP: io_eintr_retried — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS io_eintr_retried"
exit 0
