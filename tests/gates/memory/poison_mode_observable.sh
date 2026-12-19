#!/bin/sh
# v6.5.29 — `cyrius fuzz --poison` must make an out-of-bounds READ and a use-after-free
# OBSERVABLE, and must change NOTHING when it is off.
#
# ⛔ THE FILED GAP (sit v1.4.0). sit's `.git` packfile delta interpreter bounds-checked its
# destination but not its source, so a crafted delta copied 127 bytes of adjacent heap into
# the reconstructed object — including a live heap pointer, an ASLR-defeating disclosure. The
# module had 10 MILLION rounds/run of fuzzing over it and passed, for three minor versions.
# It was found by reading the code.
#
# The reason no harness could see it: the read landed in MAPPED memory. `alloc` is a bump
# allocator with no redzones, so a 127-byte overread off a small allocation is an ordinary
# load with no fault to catch. Generalised: an out-of-bounds WRITE is caught only if it
# reaches an unmapped page, and an out-of-bounds READ essentially never is. Every
# `fuzz: no crashes` line in every consumer's CI carries that asterisk.
#
# ⚠ WHY THIS IS A GATE AND NOT ONLY A .tcyr. The .tcyr
# (tests/tcyr/memory/fl_redzone_quarantine.tcyr) proves the ALLOCATOR behaves. This proves the
# TOOLCHAIN delivers it: that the compile-time predefine reaches a harness the CLI compiles,
# which is the part that was missing — consumers' existing harnesses do not call
# `fl_poison_enable()` themselves, and a mode nobody switches on is not a mode.
#
# 6.7.22 (test-suite pass D) — axes 1 to 9 ran the installed CLI, or build/cyrius, with the tree's build/cycc: they
# never saw `$CYCC`, nor an edit to cbt/. The mutants, beside those axes 11 and 12 build themselves: the CLI not
# injecting the mode, injecting it into every run, and a summary that does not sweep. CHANGELOG [6.7.22]
# mutant: mode_not_injected cbt/build.cyr - "if (_poison_mode == 1) { vec_push(inj, \"CYRIUS_POISON=1\"); }" => "" -> "axis 2: --poison did not reach the harness"
# mutant: mode_always_injected cbt/build.cyr - "if (_poison_mode == 1) { vec_push(inj, \"CYRIUS_POISON=1\"); }" => "vec_push(inj, \"CYRIUS_POISON=1\");" -> "axis 1: poison is ON without --poison"
# mutant: summary_does_not_sweep lib/assert.cyr - "var pz = poison_sweep();" => "var pz = 0;" -> "axis 9: assert_summary()"
set -eu
# 6.7.22: every row says itself whether the mode is on under `CYRIUS_POISON=1 sh scripts/check.sh` too
unset CYRIUS_POISON
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: poison_mode_observable: no compiler at $CC"; exit 1; }
cd "$ROOT"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: poison_mode_observable: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$D"' EXIT
fail=0
# The CLI is this tree's, built by the compiler under test, and takes the cycc beside itself; the harnesses run from a
# project outside the tree, where ./build/cycc does not win. It was the installed CLI with the tree's build/cycc.
"$CC" < cbt/cyrius.cyr > "$D/cyrius" 2> "$D/cli.err" && [ -s "$D/cyrius" ] \
    || { echo "FAIL: poison_mode_observable: $CC did not build cbt/cyrius.cyr"; exit 1; }
chmod +x "$D/cyrius"; cp "$CC" "$D/cycc"; CLI="$D/cyrius"
mkdir -p "$D/p"; ln -s "$ROOT/lib" "$D/p/lib"

# A harness that reports the MODE through its exit code: 0 = poison on, 9 = off.
cat > "$D/mode.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/freelist.cyr"
alloc_init();
if (fl_poison_active() == 1) { syscall(60, 0); }
syscall(60, 9);
EOF

# A harness that OVERREADS past a request, exactly the sit shape: it exits 0 only if the
# bytes it read back are the poison pattern rather than live heap.
cat > "$D/overread.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/freelist.cyr"
alloc_init();
var p = fl_alloc(32);
var i = 0;
while (i < 32) { store8(p + i, 0x11); i = i + 1; }
# Read 8 bytes PAST the request — the disclosure shape. Under poison this is the pattern.
var leaked = 0;
i = 32;
while (i < 40) { if (load8(p + i) != fl_poison_byte()) { leaked = 1; } i = i + 1; }
syscall(60, leaked);
EOF

# A harness that OVERWRITES an fl block by one byte. 6.6.18: under --poison the overwrite is
# FATAL at fl_free (report line + exit 86), so this harness must FAIL there; it only exits 0
# itself when the counter saw the overwrite and nothing trapped.
cat > "$D/overwrite.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/freelist.cyr"
alloc_init();
fl_poison_reset();
var p = fl_alloc(64);
var i = 0;
while (i < 65) { store8(p + i, 0x37); i = i + 1; }
fl_free(p);
if (fl_poison_violations() == 1) { syscall(60, 0); }
syscall(60, 7);
EOF

# 6.6.18 — an overwrite past an alloc() block. Before 6.6.18 alloc() had no redzone at all,
# so this harness passed under --poison: the overwrite landed in the next block's bytes.
cat > "$D/alloc_overwrite.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
alloc_init();
var p = alloc(16);
store8(p + 16, 1);
var q = alloc(16);
syscall(60, 0);
EOF

# 6.6.18 — assert_summary() sweeps under the flag: a corrupted block that nothing else ever
# looks at (no later allocation, no free) still fails the run. The harness opts out of the
# trap so the summary is what sees it.
cat > "$D/summary_sweep.fcyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/assert.cyr"
include "lib/poison.cyr"
alloc_init();
poison_trap_set(0);
var p = alloc(16);
store8(p + 16, 1);
syscall(60, assert_summary());
EOF

run() { ( cd "$D/p" && CYRIUS_RESOLVED=1 "$CLI" fuzz "$@" ) > "$D/out.txt" 2>&1 || true; }
verdict() { grep -cE "^  .*(PASS)$|PASS$" "$D/out.txt" >/dev/null 2>&1 && grep -q "1 passed, 0 failed" "$D/out.txt" && echo pass || echo fail; }

# --- axis 1: the mode is OFF by default ---
run "$D/mode.fcyr"
if [ "$(verdict)" = "fail" ]; then echo "  ok axis 1: poison is OFF for a plain \`cyrius fuzz\` run"
else echo "  FAIL axis 1: poison is ON without --poison — the mode is not opt-in"; fail=1; fi

# --- axis 2: --poison turns it on, all the way through to the compiled harness ---
run "$D/mode.fcyr" --poison
if [ "$(verdict)" = "pass" ]; then echo "  ok axis 2: --poison reaches the harness the CLI compiled"
else echo "  FAIL axis 2: --poison did not reach the harness — the predefine is not being injected"; fail=1; fi

# --- axis 3 (THE FILED DEFECT): an overread returns poison, not live heap ---
run "$D/overread.fcyr" --poison
if [ "$(verdict)" = "pass" ]; then echo "  ok axis 3: a read past the request yields the poison pattern"
else echo "  FAIL axis 3: an out-of-bounds READ still returned non-poison bytes — the disclosure stays invisible"; fail=1; fi

# --- axis 4 (ANTI-VACUOUS for axis 3): the SAME overread is invisible without the mode ---
# Without this, a build with poison permanently on would satisfy axes 2 and 3 while destroying
# the property that makes the mode acceptable — that it costs nothing in a normal run.
run "$D/overread.fcyr"
if [ "$(verdict)" = "fail" ]; then echo "  ok axis 4: the same overread is NOT flagged without --poison (mode is genuinely opt-in)"
else echo "  FAIL axis 4 (anti-vacuous): the overread was flagged with poison OFF — poison is always on"; fail=1; fi

# --- axis 5: an out-of-bounds WRITE fails the harness under --poison (6.6.18: was "counted") ---
# The counted behaviour checked nothing for anyone: 0 of 194 ecosystem harnesses read
# fl_poison_violations(). Under the compile flag the detection now reports and exits 86.
run "$D/overwrite.fcyr" --poison
if [ "$(verdict)" = "fail" ] && grep -q "poison: redzone overwrite" "$D/out.txt"; then echo "  ok axis 5: a one-byte fl overflow FAILS the harness under --poison, with the report line"
else echo "  FAIL axis 5: a one-byte fl overflow did not fail the harness with a 'poison: redzone overwrite' line — the redzone is not armed, not checked, or not fatal"; fail=1; fi

# --- axis 7: an overwrite past an alloc() block fails under --poison (6.6.18) ---
run "$D/alloc_overwrite.fcyr" --poison
if [ "$(verdict)" = "fail" ] && grep -q "poison: redzone overwrite" "$D/out.txt"; then echo "  ok axis 7: a one-byte overflow of an alloc() block FAILS under --poison, at the next allocation"
else echo "  FAIL axis 7: an alloc() overflow was not seen under --poison — alloc() is not redzoned, or the previous-block check is missing"; fail=1; fi

# --- axis 8 (ANTI-VACUOUS for axis 7): the same harness PASSES without --poison ---
run "$D/alloc_overwrite.fcyr"
if [ "$(verdict)" = "pass" ]; then echo "  ok axis 8: the same alloc() overflow is invisible without --poison (the mode is opt-in)"
else echo "  FAIL axis 8 (anti-vacuous): the alloc() harness failed with poison OFF — poison is always on, or the harness is broken"; fail=1; fi

# --- axis 9: assert_summary() sweeps under --poison; the same harness passes without it ---
run "$D/summary_sweep.fcyr" --poison
r9a=$(verdict)
run "$D/summary_sweep.fcyr"
r9b=$(verdict)
if [ "$r9a" = "fail" ] && [ "$r9b" = "pass" ]; then echo "  ok axis 9: assert_summary() fails a run whose only overwrite nothing else looked at (and only under --poison)"
else echo "  FAIL axis 9: assert_summary() under --poison=$r9a (want fail), without=$r9b (want pass) — the summary does not sweep"; fail=1; fi

# --- axis 10 (6.7.22): a write after fl_free is seen when the block is handed out again ---
# The filed repro, built as `cyrius fuzz --poison` builds a harness. Verbatim it counts (exit 0 =
# seen); with its poison_trap_set(0) line removed the default trap ends it at the refill, exit 86.
Q=2026-12-09-fl-alloc-refills-a-quarantined-block-without-checking-it.cyr
QR=$(find "$ROOT/docs/development/issues" -name "$Q" | head -1)
[ -n "$QR" ] || { echo "  FAIL axis 10: the filed repro $Q is not under docs/development/issues"; fail=1; QR=/dev/null; }
# qrun <source> <dir holding lib/>: compile under CYRIUS_POISON and run; sets QRC, output in $D/q.out.
qrun() {
    { echo '#define CYRIUS_POISON'; cat "$1"; } > "$D/q.cyr"
    QRC=0; (cd "$2" && "$CC" < "$D/q.cyr" > "$D/q.bin" 2> "$D/q.err") || QRC=$?
    if [ "$QRC" != 0 ] || [ ! -s "$D/q.bin" ]; then QRC="compile-failed"; : > "$D/q.out"; return 0; fi
    chmod +x "$D/q.bin"
    (ulimit -c 0; "$D/q.bin" > "$D/q.out" 2>&1) || QRC=$?
}
grep -v 'poison_trap_set(0)' "$QR" > "$D/trap.cyr" || true
qrun "$QR" "$ROOT"; a=$QRC
qrun "$D/trap.cyr" "$ROOT"; b=$QRC
if [ "$a" = 0 ] && [ "$b" = 86 ] && grep -q "8 byte(s) changed \[after-free\]" "$D/q.out"; then
    echo "  ok axis 10: the filed write after fl_free is reported at the refill; with the default trap it exits 86"
else echo "  FAIL axis 10: the filed repro exited $a (want 0), and $b (want 86) with the default trap — a write after fl_free is not seen"; fail=1; fi

# --- axis 11 (6.7.22): its mutants, each built from a copy of lib/, turn the row file RED ---
#   the check at the pop removed; the CURRENT fill compared instead of the recorded one; the mark not
#   read by fl_free (it is then a large block's total); read after the page-alignment test (a double
#   free is then named a smashed [header]); read after _poison_fl_owns (a fill of 0x33 is then
#   followed as a list link); the pop checking only a word past 8 (one zeroed or negative is then
#   silent); the mark's check byte not compared (a changed byte of it is then silent). The names are
#   checked too: the file smashes $HDRS headers, so its run prints exactly that many [header] lines.
ROWS="$ROOT/tests/tcyr/crossos/fl_quarantine_write_seen.tcyr"
HDRS=35
headers() { grep -c '\[header\]' "$D/q.out" || true; }
qrun "$ROWS" "$ROOT"
[ "$QRC" = 0 ] && [ "$(headers)" = "$HDRS" ] || { echo "  FAIL axis 11: $ROWS exited $QRC with $(headers) [header] line(s) on the shipped lib (want 0 and $HDRS)"; fail=1; }
qmut() {
    rm -rf "$D/m"; mkdir -p "$D/m/lib"; cp "$ROOT"/lib/*.cyr "$D/m/lib/"
    awk "$2" "$ROOT/lib/freelist.cyr" > "$D/m/lib/freelist.cyr"
    if cmp -s "$ROOT/lib/freelist.cyr" "$D/m/lib/freelist.cyr"; then
        echo "  FAIL axis 11: mutant '$1' changed nothing — it no longer matches lib/freelist.cyr"; fail=1; return 0
    fi
    qrun "$ROWS" "$D/m"
    case "$QRC $(headers)" in
        "0 $HDRS"|compile-failed*) echo "  FAIL axis 11: mutant '$1' is not RED (exit $QRC)"; fail=1;;
        *) echo "  ok axis 11: mutant '$1' is RED (exit $QRC, $(headers) [header] line(s))";;
    esac
}
qmut "no check at the pop" '/if \(w != cls\) \{ _fl_quar_check/ { print "        store64(head + 8, cls);"; next } { print }'
qmut "the pop checks only a word past 8" '{ sub(/if \(w != cls\) \{ _fl_quar_check/, "if (w > 8) { _fl_quar_check"); print }'
qmut "the check byte not compared" '{ sub(/== _fl_quar_sum\(w\)\)/, "== ((w >> 32) \\& 0xFF))"); print }'
qmut "the current fill" '/var fill = \(w >> 40\) & 0xFF;/ { print "    var fill = poison_fill();"; next } { print }'
qmut "the mark not read by fl_free" '/_fl_freed_twice\(cls, ptr/ { next } { print }'
qmut "the mark read after the alignment test" '/_fl_freed_twice\(cls, ptr/ { held = $0; next } { print } /^        if \(\(cls >> 48\) == _FL_ST_KEPT\)/ { k = 1 } k && /^        }/ { print held; k = 0 }'
qmut "the mark read after the ownership test" '/_fl_freed_twice\(load64\(blk \+ 8\), ptr, 0\)/ { next } { print }'

# --- axis 12 (6.7.22): a plain block at the start of its chunk, the byte below its pointer smashed ---
# fl_free took it for a poisoned block and read 64 bytes below the pointer. The probe's is the first
# mapping of a fresh process, so nothing is mapped there: a SIGSEGV instead of the report. The row
# file holds the same shape, with another chunk below it. Mutant: the alignment test removed.
cat > "$D/first.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
poison_trap_set(0);
fl_poison_disable();
var p = fl_alloc(4096);
if (((p - 16) & 4095) != 0) { syscall(60, 99); }
store8(p - 1, 7);
if (fl_free(p) != 0) { syscall(60, 98); }
syscall(60, fl_poison_violations());
EOF
qrun "$D/first.cyr" "$ROOT"; a=$QRC; h=$(headers)
awk '/if \(\(ptr & 15\) != 8\)/ { sub(/\(ptr & 15\) != 8/, "ptr == 0") } { print }' "$ROOT/lib/freelist.cyr" > "$D/m/lib/freelist.cyr"
cmp -s "$ROOT/lib/freelist.cyr" "$D/m/lib/freelist.cyr" && { echo "  FAIL axis 12: the mutant changed nothing — it no longer matches lib/freelist.cyr"; fail=1; }
qrun "$D/first.cyr" "$D/m"; b=$QRC
if [ "$a" = 1 ] && [ "$h" = 1 ] && [ "$b" = 139 ]; then echo "  ok axis 12: a smashed byte below the first block of a chunk is one [header] report (its mutant: exit 139)"
else echo "  FAIL axis 12: the smashed first block exited $a with $h [header] line(s) (want 1 and 1), its mutant $b (want 139)"; fail=1; fi

# --- axis 6: the flag is positional-independent and not eaten as the path argument ---
run --poison "$D/mode.fcyr"
if grep -q "1 passed, 0 failed" "$D/out.txt"; then echo "  ok axis 6: --poison before the path works too"
else echo "  FAIL axis 6: --poison before the path broke the run (flag consumed as the path)"; fail=1; fi

[ "$fail" -eq 0 ] || { echo "FAIL: poison-mode-observable"; exit 1; }
echo "PASS: poison-mode-observable — overreads and overflows are observable under --poison, invisible without it"
