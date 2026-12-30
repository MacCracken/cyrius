#!/bin/sh
# riscv64_dead_code.sh: 6.8.1
#
# WHAT RISCV64'S DEAD-CODE PASS CALLS DEAD IS WHAT AARCH64'S DOES, AND A PROGRAM IT TOOK THAT OUT OF STILL RUNS.
#
# WHY. The pass reads the calls back out of the finished code. A call it cannot read makes a live fn dead: CYRIUS_DCE=1
# then takes its body out, and a call of an undefined fn from there is no longer refused. riscv64 writes a call in two
# shapes, a `jal` where it reaches and `auipc; jalr` where it does not, so the small programs of the gates that ask
# every target (tests/gates/codegen/dce_*.sh) show one of them only. What the taking out has to write again is
# tests/gates/codegen/dce_word_compaction.sh's; through 6.8.3 the bodies were filled with nops and stayed.
#
# Rows:
#   calls    fns reached by one call each, forwards and backwards, from inside a fn and from the top level, near and over
#            more than 1 MiB: only the three nothing calls are dead, and with CYRIUS_DCE=1 the program exits as on x86_64
#   gone     with CYRIUS_DCE=1 the code is shorter by the bytes the note names, and by the nops of the fns that stay
#            (6.8.7), which it does not name, and the map has none of the three, with
#            --pie and CYRIUS_WX=0 too; without the flag the note says that the flag eliminates them
#   fill     where nothing can be moved (a copy of the compiler whose list of raw bytes cannot grow) every word of a dead
#            body is a nop; without the flag none is
#   undef    with --allow-undef a call of a fn that has no body is a trap: a program that comes to one stops there, and one
#            that does not runs past it. The calls stand where the code of a folded float was taken back, and none of it
#            is left: the image is that of the program without it
#   same     each .tcyr file: the same dead fns as on aarch64, one by one, and the same data segment once the globals and
#            strings only they name are dropped. lib/ has its own arm for each architecture, so the riscv64 compiler of this
#            row is a copy that calls itself aarch64 to the program; four files write assembly of aarch64 alone
#   run      the files of tests/fixtures/riscv64_dead_code/corpus.txt, from the compiler itself with CYRIUS_DCE=1, pass
#   itself   the compiler for riscv64, compiled with CYRIUS_DCE=1, writes what the one on this box writes
#
# mutant: jal_unread src/backend/riscv64/fixup.cyr _backend_jump_at "return coff + _rv_j_rel(w);" => "return 0 - 1;" -> "calls: "
# mutant: pair_unread src/backend/riscv64/fixup.cyr _backend_jump_at "if ((w & 0x7F) != 0x17 || coff + 8 > end)" => "if (coff >= 0)" -> "calls: "
# mutant: jal_backwards src/backend/riscv64/fixup.cyr _rv_j_rel "return _rv_sext(hi | lo, 21);" => "return hi | lo;" -> "calls: "
# mutant: pair_backwards src/backend/riscv64/fixup.cyr _backend_jump_at "_rv_sext(w & 0xFFFFF000, 32)" => "(w & 0xFFFFF000)" -> "calls: "
# mutant: pair_low_half src/backend/riscv64/fixup.cyr _backend_jump_at "_rv_sext(j >> 20, 12)" => "(j >> 20)" -> "calls: "
# mutant: not_filled src/backend/common/dce_words.cyr _dce_word_sweep "if (fill == 1) {" => "if (fill == 9) {" -> "fill: "
# mutant: filled_unasked src/backend/common/dce_words.cyr _dce_word_sweep "if (fill == 1) {" => "if (fill == 1 || fill == 0) {" -> "fill: without the flag"
# mutant: patched_after_the_fill src/backend/riscv64/fixup.cyr _rv_patch_data "if (_dce_in_swept(coff) == 1) { continue; }" => "" -> "fill: "
# mutant: trap_runs_on src/backend/riscv64/fixup.cyr _rv_patch_fn "        store32(a, 0);\n        store32(a + 4, 0);\n" => "        store32(a, 0x13);\n        store32(a + 4, 0x13);\n" -> "undef: "
# mutant: float_left_behind src/backend/riscv64/float.cyr _rv_nan_asks "if (load32(_codebuf_base + at) != 0xC0001073) { return 0; }" => "if (load32(_codebuf_base + at) != 0xC0001073) { return 1; }" -> "undef: "
# mutant: globals_kept src/backend/riscv64/fixup.cyr FIXUP "        _gv_drop = drops;\n" => "" -> "same: "
# mutant: strings_kept src/backend/riscv64/fixup.cyr FIXUP "        if (_had_error == 0) { _dce_str_compact(S); }\n" => "" -> "same: "
# mutant: listed_file_gone tests/gates/platform/riscv64_dead_code.sh - "crypto/tls_native_freestanding.tcyr\nLIST" => "crypto/tls_native_freestanding.tcyr\ncrypto/gone.tcyr\nLIST" -> "same: crypto/gone.tcyr"
# CHANGELOG [6.8.1] [6.8.2] [6.8.4]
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
mkdir "$T/f" && cp -R src "$T/f/src" && ln -s "$ROOT/lib" "$T/f/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
sed 's/^var _dce_raw_ovf = 0;/var _dce_raw_ovf = 1;/' src/common/util.cyr > "$T/f/src/common/util.cyr"
[ "$(diff src/common/util.cyr "$T/f/src/common/util.cyr" | grep -c '^>' || true)" = 1 ] || bad "fill: the copy is not made: its line in src/common/util.cyr was not found once"
( cd "$T/f" && "$CC" < src/main_riscv64.cyr ) > "$T/fills" 2> "$T/e" || bad "fill: the copy does not build: $(grep -m1 '^error' "$T/e" || true)"
chmod +x "$T/fills"
QEMU=0; drv_runs main_riscv64 && QEMU=1
u() { od -An -v -tu"$3" -j"$2" -N"$3" "$1" | tr -d ' '; }   # u <file> <offset> <size>
dead() { sed -n 's/^  dead: //p' "$1"; }
nn() { od -An -v -tx4 -w4 "$1" | grep -c '^ 00000013$' || true; }   # the nops of an image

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
        [ "$rc" = "$WANT" ] && ok "calls: ($m) without them, it exits $rc as on x86_64" || bad "calls: ($m) without them, it exits $rc, on x86_64 $WANT"
    fi

    # ── gone ─────────────────────────────────────────────────────────────────────────────────
    rc=0; env $m "$RV" < "$T/calls.cyr" > "$T/plain" 2> "$T/pe" || rc=$?
    b=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated (.*$/\1/p' "$T/e")
    z=$(($(u "$T/plain" $(($(u "$T/plain" 40 8) + 96)) 8) - $(u "$T/calls" $(($(u "$T/calls" 40 8) + 96)) 8)))   # .text's
    n=$(grep -c ' dead_top$\| dead_under$\| far_apart$' "$T/syms" || true)
    x=$((($(nn "$T/plain") - $(nn "$T/calls")) * 4))
    [ "${b:-0}" -gt 1048576 ] && [ $((z - b)) -ge -4 ] && [ $((z - b)) -le $((x + 4)) ] && [ "$n" = 0 ] && [ -s "$T/syms" ] \
        && ok "gone: ($m) $b bytes of code, and the three from the map" || bad "gone: ($m) the code is $z bytes shorter, the note says ${b:-nothing}, and the map has $n of the three"

    # ── fill ─────────────────────────────────────────────────────────────────────────────────
    env $m CYRIUS_DCE=1 CYRIUS_SYMS="$T/syms" "$T/fills" < "$T/calls.cyr" > "$T/calls" 2> "$T/fe" || rc=$?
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
q="note: 3 unreachable fns ([0-9]* bytes"; w="riscv64 ELF: the list of raw \`asm\` bytes could not grow (alloc failed)"
grep -q "^$q NOPed; compaction declined on $w)\$" "$T/fe" && ok "fill: it is declined by name" || bad "fill: where nothing can be moved the note says: $(grep '^note' "$T/fe" || true)"
grep -q "^$q — set CYRIUS_DCE=1 to eliminate, CYRIUS_DCE_VERBOSE=1 to list)\$" "$T/pe" \
    && ok "gone: and the note without the flag promises it" || bad "gone: without the flag the note says: $(grep '^note' "$T/pe" || true)"

# ── undef ────────────────────────────────────────────────────────────────────────────────────
# `0.1 + 2 + ..` before the first statement is worked out into the file, and its code, written for the warning alone, is
# taken back: a check for a NaN every few words. Two dozen calls of a fn nobody defines, each behind a condition, come to
# stand there.
undef() {   # undef <the call it comes to> <what g is made of>
    awk -v stop="$1" -v g="$2" 'BEGIN {
        printf "var stop = %d;\nvar said = 0;\nvar g: f64 = %s;\n", stop, g
        for (k = 0; k < 24; k++) printf "if (stop == %d) { nope(); }\nsaid = said + %d;\n", k, k % 3 + 1
        print "if (g > 0.05 && g < 0.15) { said = said + 40; }\nsyscall(60, said);" }' > "$T/undef.cyr"
    rc=0; "$RV" --allow-undef < "$T/undef.cyr" > "$T/undef" 2> "$T/e" || rc=$?
    chmod +x "$T/undef"
}
FOLD=$(awk 'BEGIN { printf "0.1"; for (k = 2; k < 26; k++) printf " + %d", k }')
for m in CYRIUS_DCE=0 CYRIUS_DCE=1; do
    export "${m?}"
    undef 99 0.1; mv "$T/undef" "$T/undef.plain"
    undef 99 "$FOLD"
    n=$(grep -c "^warning: undefined function 'nope'" "$T/e" || true)
    [ "$rc" = 0 ] && [ -s "$T/undef" ] && [ "$n" = 1 ] && cmp -s "$T/undef" "$T/undef.plain" \
        && ok "undef: ($m) a folded float leaves nothing where the calls stand, and the fn is named once" \
        || bad "undef: ($m) rc $rc, $n warnings for nope, want 0 and 1, and the image of the program without the folded float: $(cmp "$T/undef" "$T/undef.plain" 2>&1 | head -1) $(grep -m1 '^error' "$T/e" || true)"
    [ "$QEMU" = 1 ] || continue
    got=
    for k in 99 0 7 23; do
        undef "$k" "$FOLD"
        # in a shell of its own, whose word about the signal goes to the file
        rc=0; sh -c 'timeout 60 qemu-riscv64 "$1"; exit $?' sh "$T/undef" > "$T/o" 2>&1 || rc=$?
        got="$got $rc"
    done
    [ "$got" = " 88 132 132 132" ] && ok "undef: ($m) a program runs past the calls it does not come to, and stops at the one it does" \
        || bad "undef: ($m) exits$got, want 88 with no call reached, then 132 (SIGILL) at the first, the eighth and the last"
done
unset CYRIUS_DCE

# A compiler that lost a call would run its broken programs for a long time below.
[ "$GATE_FAILS" -eq 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green; same, run and itself were not asked"; exit 1; }

# ── same ─────────────────────────────────────────────────────────────────────────────────────
# The copy: CYRIUS_ARCH_AARCH64 is what it predefines, and an `asm` block's x registers are read as a0. Its images are
# only read.
mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
B=src/backend/riscv64
sed 's/PP_PREDEFINE(S, "CYRIUS_ARCH_RISCV64");/PP_PREDEFINE(S, "CYRIUS_ARCH_AARCH64");/' src/main_riscv64.cyr > "$T/t/src/main_riscv64.cyr"
sed 's/^    if (rd < 0) {$/    if (rd < 0) { rd = 10; }\n&/' $B/emit.cyr > "$T/t/$B/emit.cyr"
for f in src/main_riscv64.cyr $B/emit.cyr; do
    [ "$(diff "$f" "$T/t/$f" | grep -c '^>' || true)" = 1 ] || bad "same: the copy is not made: its line in $f was not found once"
done
rc=0; ( cd "$T/t" && "$CC" < src/main_riscv64.cyr ) > "$T/as" 2> "$T/e" || rc=$?
[ "$rc" = 0 ] || bad "same: the copy does not build: $(grep -m1 '^error' "$T/e" || true)"
chmod +x "$T/as"
# They write aarch64's assembly themselves where CYRIUS_ARCH_AARCH64 is defined. One that compiles is taken off.
cat > "$T/asm" <<'LIST'
codegen/inline_asm_fences.tcyr
codegen/naked_fn_attribute.tcyr
crossos/asm_barrier_options.tcyr
crypto/tls_native_freestanding.tcyr
LIST
while IFS= read -r f; do
    [ -f "tests/tcyr/$f" ] || { bad "same: $f is listed for its aarch64 assembly, and there is no such file"; continue; }
    rc=0; "$T/as" < "tests/tcyr/$f" > "$T/o" 2> "$T/e" || rc=$?
    [ "$rc" = 1 ] && grep -q '^error:<source>:.*: unknown riscv64 asm mnemonic ' "$T/e" || bad "same: $f is listed for its aarch64 assembly, and the copy has no such error in it (rc $rc)"
done < "$T/asm"
( cd tests/tcyr && find . -name '*.tcyr' ) | sed 's|^\./||' | LC_ALL=C sort > "$T/corpus"
grep -vxF -f "$T/asm" "$T/corpus" > "$T/list" || true
SJ=4
same_job() {   # same_job <k>: every SJ-th file; what is red and the counts go to $T/same.<k>
    d="$T/same.$1"; n=0; nd=0
    awk -v j=$SJ -v k="$1" 'NR % j == k' "$T/list" > "$d/list"
    while IFS= read -r f; do
        n=$((n + 1))
        for c in as main_aarch64; do
            rc=0; CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$T/$c" < "tests/tcyr/$f" > "$d/o" 2> "$d/e" || rc=$?
            [ "$rc" = 0 ] && [ -s "$d/o" ] || echo "$f ($c) does not compile, rc $rc: $(grep -m1 '^error' "$d/e" || true)" >> "$d/red"
            # the second segment's bytes in the file and in memory
            { dead "$d/e"; echo "data $(u "$d/o" 152 8) $(u "$d/o" 160 8)"; } > "$d/$c.v" 2> /dev/null
        done
        cmp -s "$d/as.v" "$d/main_aarch64.v" || echo "$f: $(diff "$d/main_aarch64.v" "$d/as.v" | grep '^[<>]' | head -4 | tr '\n' ' ')(< aarch64, > riscv64)" >> "$d/red"
        nd=$((nd + $(wc -l < "$d/as.v") - 1))
    done < "$d/list"
    echo "$n $nd" > "$d/sum"
}
r0=$GATE_FAILS
k=0; while [ "$k" -lt "$SJ" ]; do mkdir "$T/same.$k"; same_job "$k" & k=$((k + 1)); done
wait
cat "$T"/same.*/red > "$T/red" 2> /dev/null || true
while IFS= read -r l; do bad "same: $l"; done < "$T/red"
n=0; nd=0
k=0; while [ "$k" -lt "$SJ" ]; do
    { read -r a b < "$T/same.$k/sum"; } 2> /dev/null || { a=0; b=0; bad "same: job $k did not finish"; }
    n=$((n + a)); nd=$((nd + b)); k=$((k + 1))
done
FLOOR=$(sed -n 1p tests/tcyr/CORPUS_FLOOR)
[ "$((n + $(grep -cxF -f "$T/asm" "$T/corpus")))" -ge "${FLOOR:-999999}" ] && [ "$nd" -ge 500000 ] || bad "same: only $n files with $nd dead fns (floors $FLOOR, the four counted in, and 500000)"
NSAME=$n
[ "$GATE_FAILS" = "$r0" ] && ok "same: $n .tcyr files, $nd dead fns and the data left, as on aarch64"

# ── run, itself ──────────────────────────────────────────────────────────────────────────────
if [ "$QEMU" = 0 ]; then
    [ "$GATE_FAILS" -eq 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; }
    echo "SKIP: $G: $DRV_WHY, so no program was run; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77
fi
r0=$GATE_FAILS
grep -v '^#' tests/fixtures/riscv64_dead_code/corpus.txt > "$T/list" || true
[ "$(wc -l < "$T/list")" -ge 170 ] || bad "run: only $(wc -l < "$T/list" | tr -d ' ') files (floor 170)"
while IFS= read -r f; do
    rc=0; CYRIUS_DCE=1 "$RV" < "tests/tcyr/$f" > "$T/c" 2> "$T/e" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/c" ]; then bad "run: $f does not compile, rc $rc: $(grep -m1 '^error' "$T/e" || true)"; continue; fi
    chmod +x "$T/c"
    rc=0; timeout 60 qemu-riscv64 "$T/c" < /dev/null > "$T/o" 2>&1 || rc=$?
    [ "$rc" = 0 ] || bad "run: $f exits $rc: $(grep -am1 FAIL "$T/o" || true)"
done < "$T/list"
n=$(wc -l < "$T/list" | tr -d ' ')
[ "$GATE_FAILS" = "$r0" ] && ok "run: the $n files pass without their dead bodies"
rc=0; "$RV" < src/main_riscv64.cyr > "$T/own" 2> "$T/e" || rc=$?
CYRIUS_DCE=1 "$RV" < src/main_riscv64.cyr > "$T/small" 2> "$T/e" || rc=$?
chmod +x "$T/small"
[ "$(wc -c < "$T/small")" -lt "$(wc -c < "$T/own")" ] || bad "itself: the compiler has $(wc -c < "$T/own" | tr -d ' ') bytes, and $(wc -c < "$T/small" | tr -d ' ') with CYRIUS_DCE=1"
timeout 300 qemu-riscv64 "$T/small" < src/main_riscv64.cyr > "$T/again" 2> "$T/e" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/own" ] && cmp -s "$T/own" "$T/again" && ok "itself: the compacted compiler writes the same $(wc -c < "$T/own" | tr -d ' ') bytes" \
    || bad "itself: rc $rc, $(wc -c < "$T/again" | tr -d ' ') bytes, want the $(wc -c < "$T/own" | tr -d ' ') of the one on this box: $(grep -m1 '^error' "$T/e" || true)"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: near and far calls are read both ways, a dead body goes, $NSAME .tcyr files have aarch64's dead fns and data, and $n of them and the compiler run without theirs"
exit 0
