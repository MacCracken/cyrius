#!/bin/sh
# print_helpers_one_write.sh — 6.7.22 (the stdlib pass's P3). A short line or field from the print
# helpers is ONE write on every target, with the bytes 6.7.21 printed.
#
# ⛔ WHY. println / println_int / str_println wrote the text and its newline separately, fmt_hex0x its
# "0x" separately, fmt_pad a write per space and a padded fmt_float two or three. Each is a syscall,
# and another process writing to the same output can land between two of them.
#
# AXES
#   A  static, over lib/: the writes in each helper's body, a raw `syscall(_OUT_WRITE, ` or an `_out_all(`, which is one
#      write as long as nothing cuts it short (6.8.3; through 6.8.2 each was a `syscall(1, `, its answer dropped) — the
#      wrappers (println, println_int, print_num, println_str, str_println, fmt_int) have none of their own, _print_dec,
#      _print_line, fmt_hex0x and fmt_pad have one, _print_long_line three (the text and the newline of a line over 255
#      bytes, and the newline alone of a negative length), fmt_float five (a field with no padding past 18 decimals, a
#      padded one folded into the buffer, and the head, zeros and exponent of a field over 256 bytes). It is the axis
#      that speaks for Windows and cx, whose runs cannot count writes.
#   B  tests/tcyr/crossos/print_one_write.tcyr here (a datagram per write: count and bytes), and on
#      cxvm (bytes; no runner executes a crossos file there). The four hosts run it in the cross-OS leg.
#   M  ANTI-VACUOUS, built in: the same file against a copy of lib/ with one edit must FAIL, and each
#      edit must change its file:
#        M1 _print_line always takes the two-write arm      M2 fmt_pad writes one space at a time
#        M3 fmt_float never folds its padding               M4 fmt_float's fold is one zero short
#      Measured 2026-12-18 (x86_64 Linux): every mutant RED; 6.7.21's lib/ is RED on A and B.
#
# What a helper answers when a write fails or is cut short: tests/tcyr/crossos/print_failure_reported.tcyr.
#
# Nothing is written inside the tree. Exit 77 = could not run (the SKIP protocol). CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # the mutants are built from a scratch dir
G=print_helpers_one_write
[ -x "$CC" ] || { echo "SKIP: $G — $CC missing"; exit 77; }
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (the hosts run the .tcyr itself)"; exit 77; fi
T="$ROOT/tests/tcyr/crossos/print_one_write.tcyr"
[ -f "$T" ] || { echo "FAIL: $G — $T is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# The direct write calls in fn $2 of file $1, or "absent".
nwr() {
    awk -v f="$2" '
        $0 ~ "^fn " f "\\(" { on = 1; seen = 1 }
        on { l = $0; sub(/#.*$/, "", l); n += gsub(/syscall\((_OUT_WRITE|1), |_out_all\(/, "", l) }
        on && (/^}/ || /^fn .*}$/) { on = 0 }       # its last line, or a fn of one line
        END { if (seen) print n + 0; else print "absent" }' "$1"
}
row() {  # $1 file, $2 fn, $3 expected
    got=$(nwr "$1" "$2")
    if [ "$got" = "$3" ]; then ok "A $2: $3 direct write(s)"; else bad "A $2 in $1: $got direct write(s), expected $3"; fi
}
row lib/string.cyr println 0
row lib/string.cyr println_int 0
row lib/string.cyr print_num 0
row lib/string.cyr _print_dec 1
row lib/string.cyr _print_line 1
row lib/string.cyr _print_long_line 3
row lib/str.cyr str_println 0
row lib/str.cyr println_str 0
row lib/fmt.cyr fmt_int 0
row lib/fmt.cyr fmt_int_fd 1
row lib/fmt.cyr fmt_hex0x 1
row lib/fmt.cyr fmt_pad 1
row lib/fmt.cyr fmt_float 5

# Build $T in directory $1 (whose lib/ it includes) with compiler $2 into $3.
build() {
    ( cd "$1" && "$2" < "$T" > "$3" 2> "$3.err" ) && [ -s "$3" ] && chmod +x "$3"
}
# "<passed> <failed>" of the run whose output is $1, or "none".
tally() {
    awk '/ passed, [0-9]+ failed/ { r = $1 " " $3 } END { print (r == "" ? "none" : r) }' "$1"
}

if build "$ROOT" "$CC" "$D/t"; then
    rc=0; ( cd "$D" && timeout 120 ./t > t.out 2>&1 ) || rc=$?
    set -- $(tally "$D/t.out")
    if [ "$rc" = 0 ] && [ "${2:-x}" = 0 ] && [ "$1" -ge 126 ]; then ok "B native: $1 passed, 0 failed"
    else bad "B native: exit $rc, $* (want >= 126 passed, 0 failed): $(grep -m3 FAIL "$D/t.out" | tr '\n' ' ')"; fi
else bad "B native: the row does not build: $(grep -m2 '^error' "$D/t.err" | tr '\n' ' ')"; fi

if "$CC" < src/main_cx.cyr > "$D/ccx" 2> "$D/ccx.err" && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> "$D/cxvm.err" \
   && chmod +x "$D/ccx" "$D/cxvm" && build "$ROOT" "$D/ccx" "$D/t.cyx"; then
    rc=0; ( cd "$D" && timeout 120 ./cxvm < t.cyx > c.out 2>&1 ) || rc=$?
    set -- $(tally "$D/c.out")
    if [ "$rc" = 0 ] && [ "${2:-x}" = 0 ] && [ "$1" -ge 82 ]; then ok "B cxvm: $1 passed, 0 failed (bytes)"
    else bad "B cxvm: exit $rc, $* (want >= 82 passed, 0 failed): $(grep -m3 FAIL "$D/c.out" | tr '\n' ' ')"; fi
else bad "B cxvm: cycc_cx, cxvm or the row does not build: $(cat "$D"/*.err | grep -m2 '^error' | tr '\n' ' ')"; fi

# $1 name, $2 file under lib/, $3 the sed edit
mutant() {
    rm -rf "$D/m" && mkdir "$D/m" && cp -r lib "$D/m/lib"
    sed "$3" "lib/$2" > "$D/m/lib/$2"
    if cmp -s "lib/$2" "$D/m/lib/$2"; then bad "$1: the edit changed nothing in lib/$2 — the mutation has drifted"; return; fi
    if ! build "$D/m" "$CC" "$D/mt"; then bad "$1: the mutant does not build"; return; fi
    ( cd "$D" && timeout 120 ./mt > mt.out 2>&1 ) || true
    set -- "$1" $(tally "$D/mt.out")
    if [ "${3:-0}" != 0 ] && [ "${3:-x}" != x ]; then ok "$1 is RED ($3 failed)"
    else bad "$1 passed ($*): the row does not hold what it claims"; fi
}
mutant "M1 _print_line always two writes" string.cyr 's/if ((n >> 8) != 0) {/if (n >= 0) {/'
mutant "M2 fmt_pad a space at a time" fmt.cyr 's/if (k > 64) { k = 64; }/if (k > 1) { k = 1; }/'
mutant "M3 fmt_float never folds" fmt.cyr 's/if (rest <= 256 - len) {/if (rest <= 0 - len) {/'
mutant "M4 fmt_float's fold a zero short" fmt.cyr 's/_out_all(1, &buf, len + rest);/_out_all(1, \&buf, len + rest - 1);/'

if [ "$fails" = 0 ]; then echo "PASS: $G"; exit 0; fi
echo "FAIL: $G — $fails row(s)"; exit 1
