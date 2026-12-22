#!/bin/sh
# win_send_chunk_bound.sh — 6.7.20 (agent default a10): every Winsock send the stdlib makes asks
# for at most 16 MiB (`_win_send_chunk`, lib/syscalls_windows.cyr), and the rows that prove it hold.
#
# ⛔ WHY. Windows takes a non-blocking or an overlapped send WHOLE: it copies the request into
# nonpaged pool, charged to the system commit, and answers its full length — or refuses it with
# WSAENOBUFS (10055) when the commit cannot cover it. 6.7.19 capped lib/net.cyr's send at 1 GiB and
# the TLS transport's at INT_MAX; on a busy cass the 1 GiB request was refused, so
# tests/tcyr/crossos/net_rw_over_int_max.tcyr's S1 read Err(10055) there and the release gate's
# cass leg went RED (measured: with a 1.5 GiB commit hog running, the 6.7.19 lib printed `25 passed,
# 1 failed`, S1; the 6.7.20 lib 26 / 26). A send that skips the bound is the defect class, so the
# census is static (CI has no wine) and the behaviour is run where wine is.
#
#   axis 1  STATIC: in every lib/*.cyr that is not a fold (docs/ecosystem.md's lib/ rows) and every
#           .cyr under cbt/ (recursively), each `syscall(0xF047, ..)` (ws2_32 send; 61511 spelled in decimal) passes
#           `_win_send_chunk(..)` as its length on the same line, and each fn that calls WSASend
#           (0xF02A / 61482) stores `_win_send_chunk(..)` (the WSABUF length) before it, and each
#           call of the relay's reader `_asw_relay_read(..)` passes `_win_send_chunk(..)` as its
#           length on the same line, so one relay is one send on a socket with room (before 6.7.20's
#           a16 the relay returned only the bytes written, and a read past one send's bound lost its
#           tail: the 6.7.20 review measured 32 MiB read, 16 MiB sent; since a16 it writes all it
#           read). 6.8.0: the three socket sends call `_win_send_nobufs(..)` (lib/syscalls_windows.cyr:
#           one bounded send, asked again for half while Windows refuses it WSAENOBUFS), whose own two
#           raw sends the rule above holds; a call of it is counted apart (N). Floors: 2 raw send
#           sites (_win_send_nobufs's), 3 calls of it (lib/net.cyr's _net_os_send, lib/async_win.cyr's
#           _asw_relay_write, lib/tls_native_conn.cyr's _tn_os_write), 1 WSASend fn (_async_send_task),
#           1 relay read (async_relay_once). A blinded raw-send pattern reads 0 raw sites: RED.
#   axis 1b STATIC (6.8.0): both retry loops stand — _win_send_nobufs reads 10055 and halves `n`,
#           _async_send_task reads 10055 and halves `sl`. Wine never answers WSAENOBUFS, so axis 2
#           cannot see them; on cass the old lib failed net_rw_over_int_max's S1 / S2 in 13 of 30 runs
#           near the commit limit, the fixed one 0 of 30.
#   axis 2  BEHAVIOUR under wine (a private WINEPREFIX; SKIPPED BY NAME without wine — NOT hardware;
#           the cass cross-OS leg runs the same .tcyr): net_send_chunk_bound.tcyr and
#           net_rw_over_int_max.tcyr built CYRIUS_TARGET_WIN=1, each `<N> passed, 0 failed` with
#           N at its floor (42 and 32: under wine W5 skips by name, its overlapped WSASend
#           completing only once the peer drains it; 42 since 6.7.21's D3 made W6 a loop to EOF; 32
#           since 6.8.0 gave A1 a peer that drains from a thread, 27 with A1 skipped) and exit 0.
#
# MUTANTS (measured 2026-12-13, 6.7.20 w3lib lane, K2; wine 11.20; each in a scratch copy):
#   the 6.7.19 lib (the fix's four files     axis 1 FAIL (4: net.cyr:_net_os_send, async_win.cyr:
#   back: net, async_win, tls_native_conn,   _asw_relay_write and _async_send_task, tls_native_conn
#   syscalls_windows)                        .cyr:_tn_os_write); axis 2 FAIL (net_send_chunk_bound
#                                            does not build: no _win_send_chunk; net_rw_over_int_max
#                                            26 / 1, S1's bound)
#   _win_send_chunk's bound at 1 GiB         axis 2 FAIL (net_send_chunk_bound 16 / 12: the C rows,
#                                            W1-W4 and W6 over 16 MiB, W3 the whole 64 MiB;
#                                            net_rw_over_int_max 26 / 1)
#   _net_os_send back to `_io_rw_chunk(len)` axis 1 FAIL (net.cyr:_net_os_send); axis 2 FAIL
#                                            (net_send_chunk_bound 23 / 5: W1-W3; net_rw 26 / 1)
#   either retry loop removed (6.8.0)        axis 1b FAIL (the fn named); axis 1 and 2 pass — wine
#                                            never answers WSAENOBUFS; on cass S1 / S2 go RED
#   _async_send_task's WSABUF.len back to    axis 1 FAIL (async_win.cyr:_async_send_task); axis 2
#   _asw_buf_len (1 GiB)                     passes — W5 / A1 skip under wine; on cass W5 is RED
#                                            (the 6.7.19 lib: 32 MiB taken whole)
#   async_relay_once's read back to `len`    axis 1 FAIL (async_win.cyr:async_relay_once); axis 2
#   (the 6.7.20 review's find)               FAIL (net_send_chunk_bound 36 / 2: W6's file position
#                                            16 MiB + 4 KiB, W7 "written 16 MiB, file position
#                                            32 MiB"); cass the same. Re-measured under 6.7.21's
#                                            D3 (wine 11.23): 41 / 1 — W7 relays 32 MiB in one
#                                            call; W6's first relay sends 16 MiB and its 4 KiB
#                                            would-block stops it, the file moved back
# Exit 77 = no compiler, or axis 2 without wine (6.7.22: it exited 0); axis 1 has run and passed then.
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: win_send_chunk_bound: no compiler at $CC"; exit 77; }

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: win_send_chunk_bound: mktemp -d failed"; exit 1; }
WP="$D/wp"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT INT TERM

pass=0; fail=0; skips=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }

# axis 1 — static. `|| true`: with no fold row, `-e` + pipefail would end the gate before the row
# that says so.
# The name is whatever stands between the backticks (6.7.22: the class was [a-z_0-9], which read past
# `lib/bayan-pdf.cyr` in silence and graded that fold as cyrius's own). CHANGELOG [6.7.22]
FOLDS=$(grep -o '^| `lib/[^`]*\.cyr`' "$ROOT/docs/ecosystem.md" | sed 's/^| `lib\///; s/`$//' | tr '\n' ' ' || true)
[ "$(echo $FOLDS | wc -w)" -ge 13 ] || bad "axis 1: $(echo $FOLDS | wc -w | tr -d ' ') fold rows read from docs/ecosystem.md (floor 13)"
for f in $FOLDS; do [ -f "$ROOT/lib/$f" ] || bad "axis 1: docs/ecosystem.md's fold table names lib/$f, which is not in lib/"; done
# cbt/ recursively (its commands/ and deps/ pieces): a one-level glob skips them in silence
# (cbt_readers_recursive.sh).
for f in "$ROOT"/lib/*.cyr $(find "$ROOT/cbt" -name '*.cyr' | LC_ALL=C sort); do
    [ -f "$f" ] || continue
    case "$f" in "$ROOT"/lib/*) case " $FOLDS " in *" $(basename "$f") "*) continue ;; esac ;; esac
    # A trailing `# ...` comment is cut first, so a comment that names the bound never counts.
    awk -v F="${f#"$ROOT"/}" '
        /^[ \t]*#/ { next }
        { c = $0; sub(/[ \t]+#.*$/, "", c) }
        /^fn [A-Za-z_0-9]+\(/ { fn = $2; sub(/\(.*/, "", fn); bw = 0 }
        c ~ /_win_send_chunk\(/ { bw = 1 }
        c ~ /syscall\((0xF047|61511),/ { print (c ~ /_win_send_chunk\(/ ? "S ok " : "S BAD ") F ":" fn ":" NR }
        c ~ /_win_send_nobufs\(/ && c !~ /^fn / { print "N ok " F ":" fn ":" NR }
        c ~ /syscall\((0xF02A|61482),/ { print (bw ? "W ok " : "W BAD ") F ":" fn ":" NR }
        c ~ /_asw_relay_read\(/ && c !~ /^fn / { print (c ~ /_win_send_chunk\(/ ? "R ok " : "R BAD ") F ":" fn ":" NR }
    ' "$f"
done > "$D/census"
s1=$(awk '$1 == "S" && $2 == "ok"' "$D/census" | wc -l | tr -d ' ')
w1=$(awk '$1 == "W" && $2 == "ok"' "$D/census" | wc -l | tr -d ' ')
r1=$(awk '$1 == "R" && $2 == "ok"' "$D/census" | wc -l | tr -d ' ')
n1=$(awk '$1 == "N" && $2 == "ok"' "$D/census" | wc -l | tr -d ' ')
b1=$(awk '$2 == "BAD" {print $3}' "$D/census" | tr '\n' ' ')
if [ -n "$b1" ]; then bad "axis 1: a Winsock send (or a relay read feeding one) asks for more than _win_send_chunk allows: $b1"
elif [ "$s1" -lt 2 ] || [ "$n1" -lt 3 ] || [ "$w1" -lt 1 ] || [ "$r1" -lt 1 ]; then bad "axis 1: $s1 bounded raw send site(s) (floor 2), $n1 call(s) of _win_send_nobufs (floor 3), $w1 bounded WSASend fn(s) (floor 1), $r1 bounded relay read(s) (floor 1) — the census reads nothing"
else ok; fi

# axis 1b — a send Windows refuses WSAENOBUFS (10055) is asked again for half, in both loops.
for spec in "lib/syscalls_windows.cyr _win_send_nobufs n" "lib/async_win.cyr _async_send_task sl"; do
    set -- $spec
    awk -v FN="$2" '/^fn / { on = (index($2, FN "(") == 1) } on' "$ROOT/$1" > "$D/retry_$2"
    if [ ! -s "$D/retry_$2" ]; then bad "axis 1b: $1 has no fn $2"
    elif grep -q '10055' "$D/retry_$2" && grep -qE "^ *$3 = $3 / 2;" "$D/retry_$2"; then ok
    else bad "axis 1b: $2 ($1) no longer asks a send Windows refuses WSAENOBUFS (10055) again for half ('$3 = $3 / 2;')"; fi
done

# axis 2 — behaviour under wine.
if ! command -v wine >/dev/null 2>&1; then
    echo "  SKIP: axis 2 (no wine on PATH) — the census above still holds; cass runs the .tcyr"; skips=$((skips + 1))
else
    mkdir -p "$WP" "$WHM" "$D/run"
    for row in "net_send_chunk_bound 42" "net_rw_over_int_max 32"; do
        t=${row% *}; floor=${row#* }
        ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "tests/tcyr/crossos/$t.tcyr" > "$D/run/$t.exe" 2> "$D/run/$t.err" ) || true
        if [ ! -s "$D/run/$t.exe" ]; then
            bad "axis 2: the PE build of $t.tcyr produced no binary: $(grep -m2 'error' "$D/run/$t.err" | tr '\n' ' ')"
            continue
        fi
        rc=0
        ( cd "$D/run" && ulimit -c 0; WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            timeout 240 wine "./$t.exe" > "$t.out" 2>&1 ) || rc=$?
        sl=$(tr -d '\r' < "$D/run/$t.out" | grep -E '^[0-9]+ passed, [0-9]+ failed' | tail -1) || sl=""
        np=$(printf '%s\n' "$sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
        nf=$(printf '%s\n' "$sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
        if [ "$rc" = 0 ] && [ -n "$np" ] && [ "$nf" = 0 ] && [ "$np" -ge "$floor" ]; then ok
        else bad "axis 2: $t.tcyr under wine: exit $rc, '$sl' (want $floor+ passed, 0 failed): $(tr -d '\r' < "$D/run/$t.out" | grep -m4 -E 'FAIL|answered' | tr '\n' ' ')"; fi
    done
fi

echo "win_send_chunk_bound: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
if [ "$skips" -gt 0 ]; then echo "SKIP: win_send_chunk_bound — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
