#!/bin/sh
# riscv64_dead_code.sh: 6.8.1
#
# WHAT RISCV64'S DEAD-CODE PASS CALLS DEAD IS WHAT AARCH64'S DOES, AND A PROGRAM IT FILLED STILL RUNS.
#
# WHY. The pass reads the calls back out of the finished code. A call it cannot read makes a live fn dead: CYRIUS_DCE=1
# then fills its body, and a call of an undefined fn from there is no longer refused. riscv64 writes a call in two
# shapes, a `jal` where it reaches and `auipc; jalr` where it does not, so the small programs of the gates that ask
# every target (tests/gates/codegen/dce_*.sh) show one of them only.
#
# Rows:
#   calls    fns reached by one call each, forwards and backwards, from inside a fn and from the top level, near and over
#            more than 1 MiB: only the three nothing calls are dead, and the program filled with CYRIUS_DCE=1 exits as on
#            x86_64
#   fill     with CYRIUS_DCE=1 every word of a dead body is a nop, with --pie and CYRIUS_WX=0 too; without the flag none is.
#            The note says that nothing is compacted here, and why
#   same     each .tcyr file of tests/fixtures/riscv64_integer/corpus.txt: the same dead fns as on aarch64, one by one, and
#            the same data segment once the globals and strings only they name are dropped. lib/ has its own arm for each
#            architecture, so the riscv64 compiler of this row is a copy that calls itself aarch64 to the program (not
#            asm_barrier_options, whose assembly only the architecture it names has)
#   run      the same files, from the compiler itself with CYRIUS_DCE=1, pass
#   itself   the compiler for riscv64, compiled by itself with CYRIUS_DCE=1, writes what the one on this box writes
#
# mutant: jal_unread src/backend/riscv64/fixup.cyr _backend_jump_at "return coff + _rv_j_rel(w);" => "return 0 - 1;" -> "calls: "
# mutant: pair_unread src/backend/riscv64/fixup.cyr _backend_jump_at "if ((w & 0x7F) != 0x17 || coff + 8 > end)" => "if (coff >= 0)" -> "calls: "
# mutant: jal_backwards src/backend/riscv64/fixup.cyr _rv_j_rel "return _rv_sext(hi | lo, 21);" => "return hi | lo;" -> "calls: "
# mutant: pair_backwards src/backend/riscv64/fixup.cyr _backend_jump_at "_rv_sext(w & 0xFFFFF000, 32)" => "(w & 0xFFFFF000)" -> "calls: "
# mutant: pair_low_half src/backend/riscv64/fixup.cyr _backend_jump_at "_rv_sext(j >> 20, 12)" => "(j >> 20)" -> "calls: "
# mutant: not_filled src/backend/common/dce_words.cyr _dce_word_sweep "while (fill == 1 && lo + 4 <= hi)" => "while (fill == 2 && lo + 4 <= hi)" -> "fill: "
# mutant: filled_unasked src/backend/common/dce_words.cyr _dce_word_sweep "while (fill == 1 && lo + 4 <= hi)" => "while (lo + 4 <= hi)" -> "fill: without the flag"
# mutant: patched_after_the_fill src/backend/riscv64/fixup.cyr _rv_patch_data "if (_dce_in_swept(coff) == 1) { continue; }" => "" -> "fill: "
# mutant: globals_kept src/backend/riscv64/fixup.cyr FIXUP "        _gv_drop = drops;\n" => "" -> "same: "
# mutant: strings_kept src/backend/riscv64/fixup.cyr FIXUP "        if (_had_error == 0) { _dce_str_compact(S); }\n" => "" -> "same: "
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (no qemu-riscv64), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_dead_code
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
drv_cc main_riscv64 "$T" && drv_cc main_aarch64 "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
RV="$T/main_riscv64"
QEMU=0; drv_runs main_riscv64 && QEMU=1
u() { od -An -v -tu"$3" -j"$2" -N"$3" "$1" | tr -d ' '; }   # u <file> <offset> <size>
dead() { sed -n 's/^  dead: //p' "$1"; }

# ── calls ────────────────────────────────────────────────────────────────────────────────────
# Each fn below but the three dead ones has one caller, and over `far_apart` no jal reaches. The four fns of each side
# lie at different distances, so some of the far pairs have a low half that is negative.
{
    cat <<'EOS'
var g: i64 = 0;
fn back1(x): i64 { return x + 1; }
fn back2(x): i64 { var a = x * 2; return a + 1; }
fn back3(x): i64 { var a = x * 3; var b = a + x; g = g + b; return b + 1; }
fn back4(x): i64 { var a = x * 5; var b = a - x; var c = b * a; g = g + c; g = g + 1; return c + 1; }
fn near_back(x): i64 { return x + 3; }
fn near(x): i64 { var a = near_back(x); a = a + near_on(x); return a; }
fn near_on(x): i64 { return x * 7; }
fn away(x): i64 { var a = on1(x); a = a + on2(a); a = a + on3(a); a = a + on4(a); return a; }
var gone: i64 = 5;
fn dead_top(x): i64 { var a = dead_under(x) + load8("gone too"); g = a + gone; return a + back1(x); }
fn dead_under(x): i64 { return x + 0x5EAD; }
var r = near(4);
r = r + away(3);
fn far_apart(): i64 {
EOS
    awk 'BEGIN { for (i = 0; i < 27000; i++) print "g = 0x123456789ABCDEF0;" }'
    cat <<'EOS'
    return g; }
fn on1(x): i64 { return x + 11; }
fn on2(x): i64 { var a = x + 13; return a - 2; }
fn on3(x): i64 { var a = x + 17; var b = a ^ x; g = g + b; return a - 2; }
fn on4(x): i64 { var a = x + 19; var b = a ^ x; var c = b | a; g = g + c; g = g + 2; return c; }
fn home(x): i64 { var a = back1(x); a = a + back2(a); a = a + back3(a); a = a + back4(a); return a; }
r = r + home(2);
r = r + top_on(r);
fn top_on(x): i64 { return (x & 15) + (g & 15); }
syscall(60, r & 127);
EOS
} > "$T/calls.cyr"
rc=0; "$CC" < "$T/calls.cyr" > "$T/calls.x86" 2> "$T/e" || rc=$?
chmod +x "$T/calls.x86"
WANT=0; "$T/calls.x86" || WANT=$?
[ "$rc" = 0 ] && [ "$WANT" -gt 0 ] && [ "$WANT" -lt 128 ] || bad "calls: on x86_64: compile $rc, exit $WANT"
for m in CYRIUS_WX=1 CYRIUS_PIE=1 CYRIUS_WX=0; do
    rc=0; env $m CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 CYRIUS_SYMS="$T/syms" "$RV" < "$T/calls.cyr" > "$T/calls" 2> "$T/e" || rc=$?
    d=$(dead "$T/e" | LC_ALL=C sort | tr '\n' ' ')
    if [ "$rc" != 0 ] || [ ! -s "$T/calls" ]; then bad "calls: ($m) does not compile, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    [ "$d" = "dead_top dead_under far_apart " ] && ok "calls: ($m) three fns are dead, and none that is called" \
        || bad "calls: ($m) dead: $d, want dead_top dead_under far_apart"
    if [ "$QEMU" = 1 ]; then
        chmod +x "$T/calls"; rc=0; timeout 60 qemu-riscv64 "$T/calls" > "$T/o" 2>&1 || rc=$?
        [ "$rc" = "$WANT" ] && ok "calls: ($m) filled, it exits $rc as on x86_64" || bad "calls: ($m) filled, it exits $rc, on x86_64 $WANT"
    fi

    # ── fill ─────────────────────────────────────────────────────────────────────────────────
    rc=0; env $m "$RV" < "$T/calls.cyr" > "$T/plain" 2> "$T/pe" || rc=$?
    # The two dead fns before the first top-level code, from the map: where they lie in the file, and how many words.
    lo=$(sed -n 's/ dead_top$//p' "$T/syms"); hi=$(sed -n 's/ dead_under$//p' "$T/syms")
    n=0; k=0; p=-1
    if [ -n "$lo" ] && [ -n "$hi" ]; then
        at=$((0x$lo - $(u "$T/calls" 80 8) + $(u "$T/calls" 72 8))); n=$(((0x$hi - 0x$lo) / 4))
        k=$(od -An -v -tx4 -w4 -j$at -N$((n * 4)) "$T/calls" | grep -c '^ 00000013$' || true)
        p=$(od -An -v -tx4 -w4 -j$at -N$((n * 4)) "$T/plain" | grep -c '^ 00000013$' || true)
    fi
    [ "$n" -ge 8 ] && [ "$k" = "$n" ] && ok "fill: ($m) the $n words of dead_top are nops" || bad "fill: ($m) $k of the $n words of dead_top are nops"
    # A call that its jal reaches is a nop and the jal, so a few are nops anyway.
    [ "$rc" = 0 ] && [ "$p" -ge 0 ] && [ "$p" -le 4 ] && ok "fill: ($m) without the flag it is code" || bad "fill: without the flag ($m) rc $rc, $p of the $n words of dead_top are nops"
done
q="note: 3 unreachable fns ([0-9]* bytes"; w="riscv64 ELF: riscv64 has no compaction repair model yet"
grep -q "^$q NOPed; compaction declined on $w)\$" "$T/e" && ok "fill: compaction is declined by name" || bad "fill: with the flag the note says: $(grep '^note' "$T/e" || true)"
grep -q "^$q — set CYRIUS_DCE=1 to NOP-fill them; no compaction on $w; CYRIUS_DCE_VERBOSE=1 to list)\$" "$T/pe" \
    && ok "fill: and the flag promises none" || bad "fill: without the flag the note says: $(grep '^note' "$T/pe" || true)"

# A compiler that lost a call would run its broken programs for a long time below.
[ "$GATE_FAILS" -eq 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green; same, run and itself were not asked"; exit 1; }

# ── same ─────────────────────────────────────────────────────────────────────────────────────
# The copy: CYRIUS_ARCH_AARCH64 is what it predefines, an `asm` block's x registers are read as a0, and an emitter that
# is not written stops nothing. Its images are only read.
mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
B=src/backend/riscv64
sed 's/PP_PREDEFINE(S, "CYRIUS_ARCH_RISCV64");/PP_PREDEFINE(S, "CYRIUS_ARCH_AARCH64");/' src/main_riscv64.cyr > "$T/t/src/main_riscv64.cyr"
sed 's/^    if (rd < 0) {$/    if (rd < 0) { rd = 10; }\n&/' $B/emit.cyr > "$T/t/$B/emit.cyr"
sed 's/^    if (_rv_unwritten_say(S, &live) == 1) { return 0; }$/    _rv_uw_need = 0;/' $B/fixup.cyr > "$T/t/$B/fixup.cyr"
for f in src/main_riscv64.cyr $B/emit.cyr $B/fixup.cyr; do
    [ "$(diff "$f" "$T/t/$f" | grep -c '^>' || true)" = 1 ] || bad "same: the copy is not made: its line in $f was not found once"
done
rc=0; ( cd "$T/t" && "$CC" < src/main_riscv64.cyr ) > "$T/as" 2> "$T/e" || rc=$?
[ "$rc" = 0 ] || bad "same: the copy does not build: $(grep -m1 '^error' "$T/e" || true)"
chmod +x "$T/as"
grep -v '^#' tests/fixtures/riscv64_integer/corpus.txt > "$T/list" || true
grep -vx crossos/asm_barrier_options.tcyr "$T/list" > "$T/list1" || true
n=0; nd=0; r0=$GATE_FAILS
while IFS= read -r f; do
    n=$((n + 1))
    for c in as main_aarch64; do
        rc=0; CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$T/$c" < "tests/tcyr/$f" > "$T/$c.o" 2> "$T/$c.e" || rc=$?
        [ "$rc" = 0 ] && [ -s "$T/$c.o" ] || bad "same: $f ($c) does not compile, rc $rc: $(grep -m1 '^error' "$T/$c.e" || true)"
        # the second segment's bytes in the file and in memory
        { dead "$T/$c.e"; echo "data $(u "$T/$c.o" 152 8) $(u "$T/$c.o" 160 8)"; } > "$T/$c.v"
    done
    cmp -s "$T/as.v" "$T/main_aarch64.v" || bad "same: $f: $(diff "$T/main_aarch64.v" "$T/as.v" | grep '^[<>]' | head -4 | tr '\n' ' ')(< aarch64, > riscv64)"
    nd=$((nd + $(wc -l < "$T/as.v") - 1))
done < "$T/list1"
[ "$n" -ge 130 ] && [ "$nd" -ge 20000 ] || bad "same: only $n files with $nd dead fns (floors 130 and 20000)"
[ "$GATE_FAILS" = "$r0" ] && ok "same: $n .tcyr files, $nd dead fns and the data left, as on aarch64"

# ── run, itself ──────────────────────────────────────────────────────────────────────────────
if [ "$QEMU" = 0 ]; then
    [ "$GATE_FAILS" -eq 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; }
    echo "SKIP: $G: $DRV_WHY, so no program was run; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77
fi
r0=$GATE_FAILS
while IFS= read -r f; do
    rc=0; CYRIUS_DCE=1 "$RV" < "tests/tcyr/$f" > "$T/c" 2> "$T/e" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/c" ]; then bad "run: $f does not compile, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    chmod +x "$T/c"
    rc=0; timeout 60 qemu-riscv64 "$T/c" < /dev/null > "$T/o" 2>&1 || rc=$?
    [ "$rc" = 0 ] || bad "run: $f exits $rc: $(grep -am1 FAIL "$T/o" || true)"
done < "$T/list"
n=$(wc -l < "$T/list" | tr -d ' ')
[ "$GATE_FAILS" = "$r0" ] && ok "run: the $n files pass with their dead bodies filled"
rc=0; "$RV" < src/main_riscv64.cyr > "$T/own" 2> "$T/e" || rc=$?
CYRIUS_DCE=1 "$RV" < src/main_riscv64.cyr > "$T/filled" 2> "$T/e" || rc=$?
chmod +x "$T/filled"
timeout 300 qemu-riscv64 "$T/filled" < src/main_riscv64.cyr > "$T/again" 2> "$T/e" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/own" ] && cmp -s "$T/own" "$T/again" && ok "itself: the filled compiler writes the same $(wc -c < "$T/own" | tr -d ' ') bytes" \
    || bad "itself: rc $rc, $(wc -c < "$T/again" | tr -d ' ') bytes, want the $(wc -c < "$T/own" | tr -d ' ') of the one on this box: $(grep -m1 '^error' "$T/e" || true)"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: near and far calls are read both ways, a dead body is filled, $n .tcyr files have aarch64's dead fns and data and run filled, and so does the compiler"
exit 0
