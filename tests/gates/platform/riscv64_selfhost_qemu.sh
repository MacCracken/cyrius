#!/bin/sh
# riscv64_selfhost_qemu.sh: 6.8.1
#
# THE COMPILER, RUNNING ON RISCV64, WRITES THE BYTES IT WRITES ON X86_64: ITSELF, AND FOR EVERY OTHER TARGET.
#
# WHY. The compiler is the largest program the riscv64 backend has, and the one whose every mistake shows: a wrong
# instruction in it either stops it or changes a byte of what it writes. The other compilers do what this one does not
# (they read back words with the top bit set, and hold other constants): a backend whose `load32` extends the sign still
# reproduces itself here, and writes every x86_64 program wrong. So each is asked too. This is the qemu half;
# scripts/cross-os-selfhost.sh does it on the board.
#
# Rows. r0 is src/main_riscv64.cyr compiled for riscv64 by the cross compiler this tree's source builds on this box.
#   stages    r1 = r0 over that source, r2 = r1 over it: r0 == r1 == r2, and a riscv64 executable. Once on qemu's own CPU,
#             and once with r1 written on the RVA22 profile and r2 on a CPU with RV64GC and nothing more, the baseline
#             the output is written for
#   hosted    every other compiler that runs on this box (x86_64's, aarch64's, Windows' and cx's), compiled for riscv64,
#             writes for two real sources what its x86_64 build writes, and says what that says
#   compacted the compiler built with CYRIUS_DCE=1 writes itself with CYRIUS_DCE=1, and r0 without it (on RVA22)
#   fault     a compiler that faults on riscv64 prints the errors it held and dies of the signal
#
# QEMU 11 raises SIGBUS for a misaligned load on a CPU without Zicclsm. Linux promises every program such loads, slow on
# some cores (its Documentation/arch/riscv/uabi.rst), so the RV64GC CPU has Zicclsm where qemu knows the name.
#
# mutant: remainder_is_the_dividend src/backend/riscv64/emit.cyr _bow_mod "EW(S, 0x02B56533);" => "EW(S, 0x00050513);" -> "hosted: main: "
# mutant: seventh_argument src/backend/riscv64/emit.cyr ECALLPOPS "96 + i * 16" => "80 + i * 16" -> "stages: "
# mutant: zbb_instruction src/backend/riscv64/emit.cyr _bow_mod "    EW(S, 0x02B56533);" => "    EW(S, 0x02B56533);\n    EW(S, 0x40057633);" -> "stages: r2, by r1 on RV64GC alone"
# mutant: word_signed src/backend/riscv64/emit.cyr ELOAD32 "_rv_from(S, 6, 10)" => "_rv_from(S, 2, 10)" -> "hosted: main: "
# mutant: constant_no_own_source_has src/backend/riscv64/emit.cyr _rv_li "if (lo != 0) { _rv_addi(S, rd, rd, lo); }" => "if (lo != 0 && sh != 24) { _rv_addi(S, rd, rd, lo); }" -> "hosted: main_aarch64: "
# mutant: far_call_unread src/backend/riscv64/fixup.cyr _backend_jump_at "if ((w & 0x7F) != 0x17 || coff + 8 > end)" => "if (coff >= 0)" -> "compacted: "
# mutant: fault_unheard src/common/util.cyr _eb_arm "    syscall(1134, 11, &act, 0, 8); # rt_sigaction\n" => "" -> "fault: "
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (no qemu-riscv64, or none of its CPUs is RV64GC alone), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_selfhost_qemu
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
command -v qemu-riscv64 > /dev/null 2>&1 || { echo "SKIP: $G: no qemu-riscv64, so no compiler was run (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
RVSRC=src/main_riscv64.cyr
size() { wc -c < "$1" | tr -d ' '; }
why() { grep -am1 '^error' "$1" || head -c 120 "$1"; }

# built <compiler> <source> <out>: compiled here, or the gate ends: nothing below means anything without it.
built() {
    rc=0; "$1" < "$2" > "$3" 2> "$3.err" || rc=$?
    [ "$rc" = 0 ] && [ -s "$3" ] && chmod +x "$3" && return 0
    echo "FAIL: $G: ${4:-}$2 does not build with $(basename "$1"), rc $rc: $(why "$3.err")"; exit 1
}
built "$CC" $RVSRC "$T/rv"
built "$T/rv" $RVSRC "$T/r0"
export CYRIUS_DCE=1
built "$T/rv" $RVSRC "$T/compacted" "compacted: "
unset CYRIUS_DCE
h=$(od -An -v -tx1 -N20 "$T/r0" | tr -d ' \n')
case $h in 7f454c460201*0200f300) ok "stages: r0 is a riscv64 executable, $(size "$T/r0") bytes" ;; *) bad "stages: r0 is no riscv64 executable: it starts $h" ;; esac

# The CPU with RV64GC alone: it makes a misaligned load, and has no `andn` (Zbb), or a run on it would show nothing more.
printf 'var b[4];\nvar p = &b;\nstore64(p + 1, 42);\nsyscall(60, load64(p + 1));\n' > "$T/mis.cyr"
printf 'fn andn(x): i64 { asm { 0x33; 0x76; 0xB5; 0x40; } return x; }\nsyscall(60, andn(5));\n' > "$T/zbb.cyr"
built "$T/rv" "$T/mis.cyr" "$T/mis"
built "$T/rv" "$T/zbb.cyr" "$T/zbb"
on() { rc=0; timeout 60 qemu-riscv64 -cpu "$1" "$2" > /dev/null 2>&1 || rc=$?; echo "$rc"; }   # on <cpu> <program>: its exit code
GC=
for c in rv64i,m=true,a=true,f=true,d=true,c=true,zicclsm=true rv64i,m=true,a=true,f=true,d=true,c=true; do
    if [ "$(on $c "$T/mis")" = 42 ] && [ "$(on $c "$T/zbb")" = 132 ]; then GC=$c; break; fi
done 2> /dev/null

# ── the legs: three at once, each telling its rows into a file of its own ─────────────────────
say() { echo "$1 $2" >> "$LEG"; }
# runs <row> <want> <in> <qemu's words and the compiler>: over <in>, exit 0 and the bytes of <want>, which are $OUT then
runs() {
    row=$1; want=$2; in=$3; shift 3
    rc=0; { timeout 120 qemu-riscv64 "$@" < "$in" > "$OUT" 2> "$OUT.err" || rc=$?; } 2> /dev/null
    if [ "$rc" = 0 ] && [ -s "$OUT" ] && cmp -s "$want" "$OUT"; then chmod +x "$OUT"; say ok "$row"; return 0; fi
    at=$(cmp "$want" "$OUT" 2>&1 | sed 's/.*differ: //; s/.*EOF.*/one ends early/' | head -1 || true)
    say bad "$row: exit $rc, $(size "$OUT") bytes, want 0 and the $(size "$want") of $(basename "$want"): ${at:-the same bytes}; $(why "$OUT.err")"
    return 1
}
hosted() {   # hosted <driver> <source>...: its riscv64 build beside its x86_64 one
    d=$1; shift
    for m in "$CC x86" "$T/rv rv"; do
        rc=0; "${m% *}" < "src/$d.cyr" > "$T/$d.${m##* }" 2> "$T/$d.e" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/$d.${m##* }" ]; then say bad "hosted: $d does not build for ${m##* }, rc $rc: $(why "$T/$d.e")"; return 0; fi
    done
    chmod +x "$T/$d.x86" "$T/$d.rv"
    for s in "$@"; do
        rc=0; "$T/$d.x86" < "$s" > "$T/$d.want" 2> "$T/$d.said" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/$d.want" ]; then say bad "hosted: $d on x86_64 does not compile $s, rc $rc: $(why "$T/$d.said")"; continue; fi
        OUT="$T/$d.got"
        runs "hosted: $d: $s, $(size "$T/$d.want") bytes" "$T/$d.want" "$s" "$T/$d.rv" || continue
        cmp -s "$T/$d.said" "$OUT.err" || say bad "hosted: $d: $s: it says '$(why "$OUT.err")', on x86_64 '$(why "$T/$d.said")'"
    done
}
fault() {   # a copy that loads from address 8 where the nesting limit is refused; an error of line 1 is held by then
    mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { say bad "fault: cannot copy src/"; return 0; }
    sed 's/^        _ew(": nesting too deep (over 256 levels/        var at8 = load64(8);\n&/' src/common/util.cyr > "$T/t/src/common/util.cyr"
    n=$(diff src/common/util.cyr "$T/t/src/common/util.cyr" | grep -c '^>' || true)
    [ "$n" = 1 ] || { say bad "fault: the copy is not made: the nesting limit's line was found $n times in util.cyr"; return 0; }
    rc=0; ( cd "$T/t" && "$T/rv" < $RVSRC ) > "$T/faulty" 2> "$T/faulty.err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/faulty" ]; then say bad "fault: the copy does not build, rc $rc: $(why "$T/faulty.err")"; return 0; fi
    chmod +x "$T/faulty"
    awk 'BEGIN { for (i = 0; i < 300; i++) { a = a "("; b = b ")" } print "const X;\nfn f(): i64 { return " a "1" b "; }\nsyscall(60, f());" }' > "$T/deep.cyr"
    rc=0; { timeout 60 qemu-riscv64 "$T/faulty" < "$T/deep.cyr" > "$T/o" 2> "$T/e" || rc=$?; } 2> /dev/null
    if [ "$rc" = 139 ] && [ ! -s "$T/o" ] && grep -q "^error:<source>:1:8: expected '=', got ';'" "$T/e"; then say ok "fault: the held error is printed, exit 139"
    else say bad "fault: exit $rc, $(size "$T/o") bytes, want 139, no image and the error of line 1: $(why "$T/e")"; fi
}
leg1() {
    OUT="$T/r1"; runs "stages: r1, by r0" "$T/r0" $RVSRC "$T/r0" || return 0
    OUT="$T/r2"; runs "stages: r2, by r1" "$T/r0" $RVSRC "$T/r1" || true
    OUT="$T/f1"; runs "compacted: writes itself" "$T/compacted" $RVSRC -E CYRIUS_DCE=1 "$T/compacted" || true
}
leg2() {
    OUT="$T/r1b"; runs "stages: r1, by r0 on rva22s64" "$T/r0" $RVSRC -cpu rva22s64 "$T/r0" || return 0
    if [ -n "$GC" ]; then OUT="$T/r2b"; runs "stages: r2, by r1 on RV64GC alone" "$T/r0" $RVSRC -cpu "$GC" "$T/r1b" || true; fi
    OUT="$T/f2"; runs "compacted: writes r0 on rva22s64" "$T/r0" $RVSRC -cpu rva22s64 "$T/compacted" || true
    fault
}
leg3() {
    for d in $HOSTED; do
        case $(drv "$d" target) in
            pe-* | cyx) hosted "$d" programs/cyrfmt.cyr programs/cyrlint.cyr ;;   # a compiler is past cx's 4 MiB of code
            *) hosted "$d" programs/cyrfmt.cyr "src/$d.cyr" ;;
        esac
    done
}
HOSTED=$(drivers here=direct target!=elf-riscv64)
NH=$(echo "$HOSTED" | grep -c . || true)
PIDS=
for l in 1 2 3; do
    : > "$T/leg$l.rows"
    ( LEG="$T/leg$l.rows"; leg$l; echo end >> "$LEG" ) &
    PIDS="$PIDS $!"
done
for p in $PIDS; do wait "$p" || true; done
for l in 1 2 3; do
    while read -r v t; do
        case $v in ok) ok "$t" ;; bad) bad "$t" ;; end) ;; esac
    done < "$T/leg$l.rows"
    [ "$(tail -1 "$T/leg$l.rows")" = end ] || bad "leg $l stopped before its last row"
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
want=$((8 + 2 * NH)); [ -n "$GC" ] || want=$((want - 1))
[ "$NH" -ge 4 ] || { echo "FAIL: $G: $NH compilers beside riscv64's run on this box, want 4 or more"; exit 1; }
[ "$GATE_ROWS" = $want ] || { echo "FAIL: $G: $GATE_ROWS rows, want $want"; exit 1; }
if [ -z "$GC" ]; then echo "SKIP: $G: this qemu-riscv64 has no CPU with RV64GC alone, so the compiler was not run on one; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: the compiler reproduces itself on riscv64, compacted too, writes every other target's bytes there, and prints what it holds when it faults"
exit 0
