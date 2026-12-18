#!/bin/sh
# exec_feed_contract.sh — 6.7.22. lib/process.cyr's exec_feed (bytes into a child's stdin while its
# stderr is read) keeps its contract on the two targets no host runs, and its .tcyr can fail.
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
#      with its pipes still open; a refused call leaves no arm behind.
#   B  tests/tcyr/crossos/exec_feed.tcyr natively, and on cxvm (which starts no process: -1, by name).
#      The four hosts run it in the cross-OS leg.
#   M  ANTI-VACUOUS, built in: B against a copy of lib/ with one edit must FAIL, and the edit must
#      change the file:
#        M1 the held read end is closed before the writes   M2 the pump never asks for the child's exit
#        M3 stdin is written out before stderr is read      M4 a bare name is not looked up
#        M5 (agnos, axis A) the pump writes with the blocking write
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
trap 'rm -rf "$D"' EXIT
fails=0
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
if [ "$CX" = yes ]; then
    rc=0; ( cd "$D" && timeout 60 ./cxvm < t.cyx > c.out 2>&1 ) || rc=$?
    check "B cxvm: runs nothing, and says so (exit, passed, failed)" "0 2 0" "$rc $(tally "$D/c.out")"
else bad "B cxvm: cycc_cx, cxvm or the row does not build: $(cat "$D"/ccx.err "$D"/cxvm.err "$D"/t.cyx.err 2>/dev/null | grep -m2 '^error' | tr '\n' ' ')"; fi

if [ "$fails" -ne 0 ]; then echo "FAIL $G: $fails check(s)"; exit 1; fi
echo "PASS $G"
exit 0
