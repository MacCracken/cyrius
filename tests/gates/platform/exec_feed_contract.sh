#!/bin/sh
# exec_feed_contract.sh — 6.7.22. lib/process.cyr's exec_feed (bytes into a child's stdin while its
# stderr is read) keeps its contract on the two targets no host runs, its .tcyr can fail, and what the
# child wrote just before it exited is kept on every target.
#
# ⛔ WHY. The verb exists for four traps (issues/2026-11-14-process-has-no-spawn-that-feeds-stdin.md):
# a deadlock against a child that fills its stderr first, the SIGPIPE of a child that does not read,
# a stderr a background process holds open, and the PATH lookup. Each is a hang or a dead caller, not
# a wrong value, so a test that stopped exercising one would stay green.
#
# AXES
#   A  agnos, on the exact syscalls (tests/fixtures/agnos_sctrace.cyr, the stateful rg* modes: pipes
#      are fds 3/4 stdin, 5/6 stdout, 7/8 stderr; nothing executes): three pipes armed on the child's
#      fds 0 / 1 / 2, the child's ends closed before the first read, every pipe read and write
#      O_NONBLOCK, stdout drained (never a closed read end) and stderr kept; one interleaved pump
#      (mode rgin accepts stdin only once its output has been read); the child's exit ends the call
#      with its pipes still open; stderr that arrives with the exit is kept (mode rglate); a refused
#      call leaves no arm behind.
#   B  tests/tcyr/crossos/exec_feed.tcyr natively, and on cxvm (which starts no process: -1, by name).
#      The four hosts run it in the cross-OS leg.
#   C  THE LAST READ, on x86_64 Linux and under wine (no wine: a named SKIP, exit 77). A child may
#      write its error and exit between the pump's last read and the moment its exit is seen; the call
#      reads that before it returns. The window is microseconds wide (2 losses in 9,000 runs without the
#      read), so B cannot see it. Here lib/ is a copy whose pump never reads stderr itself: the POSIX
#      poll loop's read is cut out, and the Windows reader thread waits until it is told to stop. What
#      is kept is then the last read's alone, with no timing in it: 4 bytes and exit 5.
#   M  ANTI-VACUOUS, built in: B against a copy of lib/ with one edit must FAIL, and the edit must
#      change the file:
#        M1 the held read end is closed before the writes   M2 the pump never asks for the child's exit
#        M3 stdin is written out before stderr is read      M4 a bare name is not looked up
#        M5 (agnos, axis A) the pump writes with the blocking write
#      and the last read removed keeps 0 bytes: M6 (POSIX, axis C), M7 (agnos, axis A), M8 (Windows,
#      axis C).
#      Measured 2026-12-18 (x86_64 Linux): every mutant RED; 6.7.21's lib/ does not compile B.
#
# Nothing is written inside the tree. Exit 77 = could not run (the SKIP protocol). CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=exec_feed_contract
[ -x "$CC" ] || { echo "SKIP: $G — $CC missing"; exit 77; }
if [ "$(uname -s)-$(uname -m)" != Linux-x86_64 ]; then echo "SKIP: $G — x86_64 Linux only (the hosts run the .tcyr itself)"; exit 77; fi
T="$ROOT/tests/tcyr/crossos/exec_feed.tcyr"
[ -f "$T" ] || { echo "FAIL: $G — $T is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and HOME under $D; the teardown stops THIS prefix's wineserver and removes its
# server dir, which `wineserver -k` leaves behind (pe_getenv_wide_reroute.sh's).
WP="$D/wp"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k > /dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w > /dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT
fails=0; skips=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 — expected [$2], got [$3]"; fi; }

# ── A: agnos ──
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$D/sct" 2> "$D/sct.err" && chmod +x "$D/sct" || {
    echo "FAIL: $G — the fake-kernel tracer did not build: $(head -2 "$D/sct.err")"; exit 1; }
# probe <dir whose lib/ to use> <name> <body>: argv in static memory (the fake kernel has no heap).
probe() {
    cat > "$D/$2.cyr" <<EOF2
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"
include "lib/process.cyr"
var vah[3];
var vad[20];
var inp[16384];
var err[8];
var el = 9;
var st[2];
fn sa(i, p): i64 { store64(&vad + i * 8, p); return 0; }
fn av(n): i64 { store64(&vah, &vad); store64(&vah + 8, n); store64(&vah + 16, 20); return &vah; }
$3
sys_exit(0);
EOF2
    ( cd "$1" && CYRIUS_TARGET_AGNOS=1 "$CC" < "$D/$2.cyr" > "$D/$2.bin" 2> "$D/$2.err" ) && [ -s "$D/$2.bin" ] \
        && chmod +x "$D/$2.bin" || { bad "probe $2 did not build: $(grep -m2 '^error' "$D/$2.err")"; : > "$D/$2.bin"; }
}
trace() { timeout 60 "$D/sct" "$D/$1.bin" "$2" > "$D/$1.$2.log" 2>&1 || true; }
L() { echo "$D/$1.$2.log"; }
mark() { awk -v t="$3" '$1 == "sc" && $2 == 999 && $3 == t { print $4, $5, $6; exit }' "$(L "$1" "$2")"; }
nsc() { awk -v n="$3" '$1 == "sc" && $2 == n { c++ } END { print c + 0 }' "$(L "$1" "$2")"; }
insum() { awk '$1 == "in" { s += $2 } END { print s + 0 }' "$(L "$1" "$2")"; }
nonblock() { awk '$1 == "sc" && ($2 == 5 || $2 == 1) && $3 >= 3 && $3 <= 8 { print $6 }' "$(L "$1" "$2")" | sort -u | tr '\n' ' ' | sed 's/ $//'; }

BODY='sa(0, "/bin/child"); sa(1, "one two"); sa(2, "");
var n = exec_feed(av(3), &inp, 5000, &err, 64, &el, &st);
syscall(999, 1, n, el, load8(&err));
syscall(999, 2, load64(&st), load64(&st + 8), 0);'
echo "A — agnos:"
probe "$ROOT" feed "$BODY"
trace feed rg
check "5000 bytes fed, 5 bytes of STDERR kept ('G', fd 7 — never stdout's 'E')" "5000 5 71" "$(mark feed rg 1)"
check "the exit code, and no signal bit" "7 0 0" "$(mark feed rg 2)"
check "fds 0, 1 and 2 armed onto the three pipes (#62: set, then REDIR_ADD twice)" "0:3 257:6 258:8" \
    "$(awk '$1 == "sc" && $2 == 62 { printf "%s%s:%s", s, $3, $4; s = " " }' "$(L feed rg)")"
check "every argument arrives, a space and an empty one included" "/bin/child|one two||" \
    "$(awk '$1 == "blob" { sub(/^blob /, ""); print; exit }' "$(L feed rg)")"
check "the child's three ends are closed before the first read" "3 6 8" \
    "$(awk '$1 == "sc" && $2 == 5 { exit } $1 == "sc" && $2 == 6 && ($3 == 3 || $3 == 6 || $3 == 8) { printf "%s%s", s, $3; s = " " }' "$(L feed rg)")"
check "every pipe read and write is O_NONBLOCK (a4 = 1)" "1" "$(nonblock feed rg)"
check "both outputs are read to their end" "yes" \
    "$(awk '$1 == "sc" && $2 == 5 { c[$3]++ } END { print (c[5] >= 2 && c[7] >= 2 ? "yes" : "no") }' "$(L feed rg)")"
check "one spawn, no fork#96, nothing allocated (mmap#27)" "1 0 0" "$(nsc feed rg 43) $(nsc feed rg 96) $(nsc feed rg 27)"
trace feed rgsig
check "a death by SIGKILL: 128 + 9 and the signal bit" "137 1 0" "$(mark feed rgsig 2)"
trace feed rgin
check "a child that reads on only once its output is drained: no deadlock, every byte accepted" "5000 5000" \
    "$(mark feed rgin 1 | cut -d' ' -f1) $(insum feed rgin)"
trace feed rglate
check "stderr written just before the exit: read after #4 has answered, and kept" "5000 5 71 | 7 0 0" "$(mark feed rglate 1) | $(mark feed rglate 2)"
probe "$ROOT" long 'sa(0, "/bin/child");
var n = exec_feed(av(1), &inp, 120000, &err, 64, &el, &st);
syscall(999, 1, n < 120000, n > 0, load64(&st));'
trace long rgin
check "a child that exits with its stdin unread and its stderr held open: the exit ends the call" "1 1 7" "$(mark long rgin 1)"
probe "$ROOT" none 'sa(0, "/bin/child");
var i = 1;
while (i < 17) { sa(i, "a"); i = i + 1; }
sys_exec_redirect(1, 9);
syscall(999, 1, exec_feed(av(17), &inp, 5, &err, 64, &el, &st), load64(&st), el);
sys_exec_redirect(1, 9);
syscall(999, 2, exec_feed(av(1), &inp, 0 - 2, &err, 64, &el, &st), load64(&st), el);
sys_exec_redirect(1, 9);
syscall(999, 3, exec_feed(av(0), &inp, 5, &err, 64, &el, &st), load64(&st), el);'
trace none rg
check "17 arguments, a negative length, an empty argv: -1, status -1, no stderr" "-1 -1 0 | -1 -1 0 | -1 -1 0" \
    "$(mark none rg 1) | $(mark none rg 2) | $(mark none rg 3)"
check "...each through one refusal #43 (a1 = 0), so the caller's #62 arm reaches no later child" "3 0" \
    "$(awk '$1 == "sc" && $2 == 43 { if ($3 == 0) r++; else s++ } END { print r + 0, s + 0 }' "$(L none rg)")"

# ── B and M ──
# build <dir whose lib/ to use> <compiler> <out>
build() { ( cd "$1" && "$2" < "$T" > "$3" 2> "$3.err" ) && [ -s "$3" ] && chmod +x "$3"; }
tally() { awk '/ passed, [0-9]+ failed/ { r = $1 " " $3 } END { print (r == "" ? "none none" : r) }' "$1"; }
# run <name> <seconds>: $D/<name> in a directory of its own, its exit code in <name>.rc
run() { mkdir "$D/$1.d"; rc=0; ( cd "$D/$1.d" && timeout "$2" "../$1" > "../$1.out" 2>&1 ) || rc=$?; echo "$rc" > "$D/$1.rc"; }
# mutant <name> <file under lib/> <sed edit>: built here, run below beside the others
mutant() {
    mkdir "$D/$1.m" && cp -r lib "$D/$1.m/lib"
    sed "$3" "lib/$2" > "$D/$1.m/lib/$2"
    if cmp -s "lib/$2" "$D/$1.m/lib/$2"; then bad "$1: the edit changed nothing in lib/$2 — the mutation has drifted"; return 1; fi
}

# last <name> <file under lib/> <edit that stops the pump reading> [<edit that removes the last read>]:
# $D/<name>.m holds the copy; each edit must change the file.
last() {
    mutant "$1" "$2" "$3" || return 1
    [ -n "${4:-}" ] || return 0
    sed "$4" "$D/$1.m/lib/$2" > "$D/$1.2"
    if cmp -s "$D/$1.2" "$D/$1.m/lib/$2"; then bad "$1: the edit changed nothing in lib/$2 — the mutation has drifted"; return 1; fi
    mv "$D/$1.2" "$D/$1.m/lib/$2"
}
# "<stderr bytes kept> <st[0]>" of a run whose child writes 4 bytes to stderr and exits 5. It runs ITSELF.
cat > "$D/last.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/vec.cyr"
include "lib/args.cyr"
include "lib/process.cyr"
fn go(): i64 {
    alloc_init();
    args_init();
    if (argc() > 1) { sys_write(2, "late", 4); sys_exit(5); }
    var a = vec_new();
    vec_push(a, argv(0));
    vec_push(a, "child");
    var err[64];
    var st[16];
    var el = 0;
    exec_feed(a, "x", 1, &err, 64, &el, &st);
    print_num(el);
    syscall(1, 1, " ", 1);
    println_int(load64(&st));
    return 0;
}
sys_exit(go());
EOF
WSEEN=no
if command -v wine > /dev/null 2>&1; then
    WSEEN=yes
    mkdir "$WP" "$D/whome" "$D/w"
fi
# wrun <name>: $D/w/<name>.exe under wine, its output in <name>.out
wrun() {
    ( cd "$D/w" && WINEPREFIX="$WP" HOME="$D/whome" XDG_CACHE_HOME="$D/whome/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 240 wine "./$1.exe" > "$1.out" 2> /dev/null ) || true
}
# lbuild <name> <1 for a Windows build, else 0> <out>: the probe against $D/<name>.m/lib
lbuild() {
    ( cd "$D/$1.m" && { if [ "$2" = 1 ]; then export CYRIUS_TARGET_WIN=1; fi; "$CC" < "$D/last.cyr" > "$3" 2> "$3.err"; } ) \
        && [ -s "$3" ] && chmod +x "$3" || { bad "C $1: the probe does not build: $(grep -m2 '^error' "$3.err" | tr '\n' ' ')"; return 1; }
}

echo "B, M — the .tcyr, and four libs it must refuse:"
MUT=""
add() { if mutant "$1" "$2" "$3"; then if build "$D/$1.m" "$CC" "$D/$1"; then MUT="$MUT $1"; else bad "$1: the mutant does not build: $(grep -m1 '^error' "$D/$1.err")"; fi; fi; }
add M1 process.cyr 's/^    if (pid < 0) { _proc_feed_close(&fs, 0, 0); return 0 - 1; }$/&\n    sys_close(load64(\&fs + 8));/'
add M2 process.cyr '/^fn _proc_feed_pump(/,/^}/s/^        if (w == pid) {.*$//'
add M3 process.cyr '/^fn _proc_feed_pump(/,/^}/s/if (load16(&pfd + 14) != 0) {/if (load64(fs) < 0 \&\& load16(\&pfd + 14) != 0) {/'
add M4 process.cyr '/^fn _proc_prog(/,/^}/s/return path_which(a0);/return a0;/'
# The row (about 6 s) and the mutants run at once: each mostly sleeps, in a directory of its own. M3
# deadlocks, so a mutant gets 20 s to fail in.
P=""
if build "$ROOT" "$CC" "$D/t"; then run t 120 & P="$!"; else bad "B native: the row does not build: $(grep -m2 '^error' "$D/t.err" | tr '\n' ' ')"; echo 1 > "$D/t.rc"; : > "$D/t.out"; fi
for m in $MUT; do run "$m" 20 & P="$P $!"; done
# C: the last read, with M6 and M8 (run below beside the others; a wine prefix takes seconds to make)
NOREAD='/^fn _proc_feed_pump(/,/^}/s/^ *if (load16(&pfd + 14) != 0) {.*$//'
WAITS='/^fn _win_feed_reader(/,/^}/s/^    var drop\[4096\];$/&\n    while (load64(a + 32) == 0) { syscall(0xF00F, 1); }/'
if last C process.cyr "$NOREAD" && lbuild C 0 "$D/C"; then { timeout 60 "$D/C" > "$D/C.out" 2>&1 || true; } & P="$P $!"; fi
if last M6 process.cyr "$NOREAD" '/^fn _proc_feed_close(/,/^}/s/^    while (load64(fs + 32) < cap.*$//' && lbuild M6 0 "$D/M6"; then
    { timeout 60 "$D/M6" > "$D/M6.out" 2>&1 || true; } & P="$P $!"
fi
if [ "$WSEEN" = yes ]; then
    if last W process_win.cyr "$WAITS" && lbuild W 1 "$D/w/W.exe" \
       && last M8 process_win.cyr "$WAITS" '/^fn _win_feed_rest(/,/^}/s/^    var go = 1;$/    var go = 0;/' && lbuild M8 1 "$D/w/M8.exe"; then
        { wrun W; wrun M8; } & P="$P $!"
    fi
fi
CX=no
if "$CC" < src/main_cx.cyr > "$D/ccx" 2> "$D/ccx.err" && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> "$D/cxvm.err" \
   && chmod +x "$D/ccx" "$D/cxvm" && build "$ROOT" "$D/ccx" "$D/t.cyx"; then CX=yes; fi
for p in $P; do wait "$p"; done
set -- $(tally "$D/t.out")
if [ "$(cat "$D/t.rc")" = 0 ] && [ "$2" = 0 ] && [ "$1" -ge 49 ]; then ok "B native: $1 passed, 0 failed"
else bad "B native: exit $(cat "$D/t.rc"), $* (want >= 49 passed, 0 failed): $(grep -m3 FAIL "$D/t.out" | tr '\n' ' ')"; fi
for m in $MUT; do
    if [ "$(cat "$D/$m.rc")" != 0 ]; then ok "$m is RED (exit $(cat "$D/$m.rc"), $(tally "$D/$m.out"))"
    else bad "$m: the mutant is GREEN — the row cannot see it"; fi
done
if mutant M5 process_agnos.cyr '/^fn _agp_feed_in(/,/^}/s/sys_write_nb(/sys_write(/'; then
    probe "$D/M5.m" feed5 "$BODY"
    trace feed5 rg
    if [ "$(nonblock feed5 rg)" != 1 ]; then ok "M5 is RED (a4 = $(nonblock feed5 rg))"; else bad "M5: the mutant is GREEN"; fi
fi
if mutant M7 process_agnos.cyr '/^fn _agp_feed_pump(/,/^}/s/^    while (load64(fs + 32) < cap.*$//'; then
    probe "$D/M7.m" feed7 "$BODY"
    trace feed7 rglate
    if [ "$(mark feed7 rglate 1)" = "5000 0 0" ]; then ok "M7 is RED (0 stderr bytes kept)"; else bad "M7: expected [5000 0 0], got [$(mark feed7 rglate 1)]"; fi
fi
if [ "$CX" = yes ]; then
    rc=0; ( cd "$D" && timeout 60 ./cxvm < t.cyx > c.out 2>&1 ) || rc=$?
    check "B cxvm: runs nothing, and says so (exit, passed, failed)" "0 2 0" "$rc $(tally "$D/c.out")"
else bad "B cxvm: cycc_cx, cxvm or the row does not build: $(cat "$D"/ccx.err "$D"/cxvm.err "$D"/t.cyx.err 2>/dev/null | grep -m2 '^error' | tr '\n' ' ')"; fi
echo "C — what the child wrote just before it exited (bytes kept, exit code):"
said() { tr -d '\r' < "$1" 2> /dev/null | tr '\n' ' ' | sed 's/ $//'; }
check "x86_64 Linux: read after its exit was seen" "4 5" "$(said "$D/C.out")"
check "M6 without that read is RED" "0 5" "$(said "$D/M6.out")"
if [ "$WSEEN" = yes ]; then
    check "Windows (wine): read after its thread was stopped" "4 5" "$(said "$D/w/W.out")"
    check "M8 without that read is RED" "0 5" "$(said "$D/w/M8.out")"
else echo "  SKIP: C Windows, M8 — wine not found (no host runs a copy of lib/ with an edit)"; skips=1; fi

if [ "$fails" -ne 0 ]; then echo "FAIL $G: $fails check(s)"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G — the Windows leg of C could not run; every other row passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS $G"
exit 0
