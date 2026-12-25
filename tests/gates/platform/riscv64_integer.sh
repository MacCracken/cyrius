#!/bin/sh
# riscv64_integer.sh: 6.8.1
#
# A PROGRAM OF INTEGERS, COMPILED FOR RISCV64, COMPUTES WHAT IT DOES ON X86_64, AND WHERE X86_64 TRAPS, WHAT IT DOES ON
# AARCH64.
#
# WHY. riscv64_core.sh reads each emitter's words; what shared code makes of them, one after another, only a program
# shows: a comparison taken for the branch behind a label, a division's remainder in a register the next value needs,
# an argument a call inside a call wrote over.
#
# Rows:
#   ci       the one-line programs .github/workflows/ci.yml runs on aarch64, read from there: each exits as it says
#   hello    `sys_write` and `sys_exit` through lib/syscalls.cyr
#   run      tests/fixtures/riscv64_integer/: arith.cyr (every operator over 196 pairs of edge values, as a value and as a
#            condition), calls.cyr (0 to 20 parameters, through an address, closures, several values, defer) and
#            control.cyr (loops, switches, a comparison with a label behind it, every width) print what the same source
#            prints on x86_64: as built, with --pie, and with CYRIUS_WX=0
#   divzero  a division by zero gives 0 and its remainder the dividend, the least i64 by -1 itself and 0, as on aarch64
# Floats, vectors, u128 and struct results are riscv64_values.sh's. The .tcyr corpus compiles in
# tests/gates/toolchain/tcyr_corpus_cross_compiles.sh and runs on the board (scripts/cross-os-selfhost.sh rv) and, on
# this box, by scripts/qemu-corpus.sh riscv64. CHANGELOG [6.8.2]
#
# mutant: division_by_zero_minus_one src/backend/riscv64/emit.cyr EIDIV "    EW(S, 0x00059463);   # bnez a1, 8\n    EW(S, 0x00000513);   # li a0, 0\n" => "" -> "divzero"
# mutant: remainder_of_the_quotient src/backend/riscv64/emit.cyr ECQO "EW(S, 0x00050613);   # mv a2, a0" => "EW(S, 0x00050693);   # mv a3, a0" -> "run: arith"
# mutant: shift_right_signed src/backend/riscv64/emit.cyr ESHRCL "EW(S, 0x00B55533);" => "EW(S, 0x40B55533);" -> "run: arith"
# mutant: high_product_signed src/backend/riscv64/emit.cyr EMULH "EW(S, 0x02A5B533);" => "EW(S, 0x02A59533);" -> "run: arith"
# mutant: compare_fused_over_a_label src/backend/riscv64/jump.cyr EPATCH "_setcc_end = 0 - 1;" => "" -> "run: control"
# mutant: closure_bit_kept src/backend/riscv64/emit.cyr ECLENV "    EW(S, 0x00155513);   # srli a0, a0, 1\n" => "" -> "run: calls"
# mutant: third_value_lost_to_defer src/backend/riscv64/emit.cyr EDEFER_RESTORE "EW(S, 0x01013603);   # ld a2, 16(sp)" => "" -> "run: calls"
# mutant: indirect_call_one_slot_off src/backend/riscv64/emit.cyr ECALLIND "_rv_ld(S, 6, b, _rv_so)" => "_rv_ld(S, 6, b, _rv_so - 8)" -> "run: calls"
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (no qemu-riscv64), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_integer
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
F=tests/fixtures/riscv64_integer
command -v qemu-riscv64 > /dev/null 2>&1 || { echo "SKIP: $G: no qemu-riscv64, so no program was run (exit 77: a SKIP, not a PASS)"; exit 77; }

rc=0; "$CC" < src/main_riscv64.cyr > "$T/rv" 2> "$T/rv.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/rv" ] || { echo "FAIL: $G: src/main_riscv64.cyr does not build: $(grep -m1 '^error' "$T/rv.err" || true)"; exit 1; }
chmod +x "$T/rv"

# ── ci ──
awk '/- name: aarch64 tests/ { s = 1 } s && /^ *"[a-z0-9_-]*:.*:[0-9]+"/ { print; n++ } s && n && /^ *do$|; do$/ { exit }' .github/workflows/ci.yml | sed 's/^ *"//; s/"[^"]*$//; s/\\"/"/g' > "$T/ones"
n=$(wc -l < "$T/ones" | tr -d ' ')
r0=$GATE_FAILS
while IFS= read -r l; do
    want=${l##*:}; s=${l%:*}; name=${s%%:*}
    printf '%s\n' "${s#*:}" > "$T/one.cyr"
    rc=0; "$T/rv" < "$T/one.cyr" > "$T/one" 2> "$T/one.err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/one" ]; then bad "ci: $name does not compile, rc $rc: $(grep -m1 '^error' "$T/one.err" || true)"; continue; fi
    chmod +x "$T/one"
    rc=0; timeout 60 qemu-riscv64 "$T/one" > /dev/null 2>&1 || rc=$?
    [ "$rc" = "$want" ] || bad "ci: $name exits $rc, want $want"
done < "$T/ones"
[ "$n" -ge 26 ] || bad "ci: read $n one-line programs from ci.yml (floor 26)"
[ "$GATE_FAILS" = "$r0" ] && ok "ci: $n one-line programs exit as ci.yml says"

# ── hello ──
printf 'include "lib/syscalls.cyr"\nvar m = "hello, riscv64\\n";\nsys_write(1, m, 15);\nsys_exit(7);\n' > "$T/hello.cyr"
rc=0; "$T/rv" < "$T/hello.cyr" > "$T/hello" 2> "$T/m.err" || rc=$?
if [ "$rc" != 0 ] || [ ! -s "$T/hello" ]; then bad "hello: does not compile, rc $rc: $(grep -m1 '^error' "$T/m.err" || true)"
else
    chmod +x "$T/hello"
    rc=0; timeout 60 qemu-riscv64 "$T/hello" > "$T/o" 2>&1 || rc=$?
    [ "$rc $(cat "$T/o")" = "7 hello, riscv64" ] && ok "hello: through lib/syscalls.cyr" || bad "hello: exit $rc, '$(head -c 80 "$T/o")'"
fi

# ── run ──
make_() {   # make_ <program> <mode>: $T/<program>.<mode>
    rc=0
    case $2 in
        plain) "$T/rv" < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        pie) "$T/rv" --pie < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        wx0) CYRIUS_WX=0 "$T/rv" < "$F/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
    esac
    chmod +x "$T/$1.$2"
    [ "$rc" = 0 ] && [ -s "$T/$1.$2" ] && return 0
    bad "$3: $1 ($2) does not compile, rc $rc: $(grep -m1 '^error' "$T/m.err" || true)"
    return 1
}
same() {   # same <row> <program>: each build prints $T/<program>.want and exits 42
    for m in plain pie wx0; do
        make_ "$2" $m "$1" || continue
        rc=0; timeout 60 qemu-riscv64 "$T/$2.$m" > "$T/$2.out" 2> "$T/q.err" || rc=$?
        if [ "$rc" = 42 ] && cmp -s "$T/$2.want" "$T/$2.out"; then ok "$1: $2 ($m): exit 42, $3"
        else
            at=$(cmp "$T/$2.want" "$T/$2.out" 2>&1 | sed 's/.*differ: //; s/.*EOF/ends early:/' | head -1)
            bad "$1: $2 ($m): exit $rc, want 42; $(wc -c < "$T/$2.out" | tr -d ' ') bytes of $(wc -c < "$T/$2.want" | tr -d ' '), first difference: ${at:-none}"
        fi
    done
}
while read -r p bytes; do
    rc=0; "$CC" < "$F/$p.cyr" > "$T/$p.x86" 2> "$T/m.err" || rc=$?
    chmod +x "$T/$p.x86"
    rx=0; timeout 60 "$T/$p.x86" > "$T/$p.want" 2>&1 || rx=$?
    n=$(wc -c < "$T/$p.want" | tr -d ' ')
    if [ "$rc $rx $n" != "0 42 $bytes" ]; then bad "run: $p on x86_64: compile $rc, exit $rx, $n bytes, want exit 42 and $bytes bytes"; continue; fi
    same run "$p" "the $bytes bytes x86_64 prints"
done <<'LIST'
arith 64832
calls 384
control 568
LIST

# ── divzero ──: the sixteen values, in the program's order, as `od` prints them
cat > "$T/dz.want" <<'LIST'
0
7
0
-7
0
0
0
-9223372036854775808
-9223372036854775808
0
0
9
-9223372036854775808
0
0
9
LIST
for m in plain pie; do
    make_ divzero $m divzero || continue
    rc=0; timeout 60 qemu-riscv64 "$T/divzero.$m" > "$T/dz" 2>&1 || rc=$?
    od -An -v -td8 -w8 "$T/dz" | tr -d ' ' > "$T/dz.got"
    if [ "$rc" = 42 ] && cmp -s "$T/dz.want" "$T/dz.got"; then ok "divzero ($m): sixteen answers"
    else bad "divzero ($m): exit $rc, want 42; $(diff "$T/dz.want" "$T/dz.got" | sed -n '2p;4p' | tr '\n' ' ')"; fi
done
if command -v qemu-aarch64 > /dev/null 2>&1; then
    rc=0; "$CC" < src/main_aarch64.cyr > "$T/a64" 2> /dev/null && chmod +x "$T/a64" && "$T/a64" < $F/divzero.cyr > "$T/dz.a64" 2> "$T/m.err" || rc=$?
    chmod +x "$T/dz.a64"
    [ "$rc" = 0 ] && { timeout 60 env -u QEMU_CPU qemu-aarch64 "$T/dz.a64" > "$T/dz" 2>&1 || rc=$?; }
    od -An -v -td8 -w8 "$T/dz" | tr -d ' ' > "$T/dz.got"
    if [ "$rc" = 42 ] && cmp -s "$T/dz.want" "$T/dz.got"; then ok "divzero: aarch64 gives the same sixteen"
    else bad "divzero: aarch64: exit $rc, want 42; $(diff "$T/dz.want" "$T/dz.got" | sed -n '2p;4p' | tr '\n' ' ')"; fi
else
    echo "  SKIP: divzero: no qemu-aarch64, so its answers were not compared"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: ci.yml's one-line programs, three programs of integers that print what x86_64 prints, and a division by zero as aarch64 answers it"
exit 0
