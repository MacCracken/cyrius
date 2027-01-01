#!/bin/sh
# fn_nodes.sh — 6.8.8: a fn read as nodes (src/common/fn_nodes.cyr) in a build with CYRIUS_RELEASE=1, and what is left alone.
#
# WHY. At a fn's end the x86-64 compiler can read the fn's own code back into nodes over virtual registers, and write it
# again from them (what that does to a program: fn_written.sh). A fn that it leaves alone, for any reason and at any
# point of the way, keeps the code that it had, its jumps and its fixups: the program is the default build's then, byte
# for byte. And an output that the pass does not write has no other byte either.
#
# ROWS
#   L   the pass's state is one region of the arena, laid out by hand in three enums: no two words are one, no small table
#       reaches the next, no large one does, and the last ends where the heap map says that the region does.
#   R   it does read: CYRIUS_FZ=3 names every fn and prints its nodes. Small fns, with the operations that they are made
#       of; and most of a test with a library. A quotient that is written over its dividend is one division, with no
#       remainder made behind it because the block ends.
#   C   a node keeps the code position it was read from (what a line table needs): the bytes there are the division's, the
#       product's, the call's. A remainder and the high word of a product are made where they are read first, and have the
#       position of the instruction that worked them out.
#   K   CYRIUS_FZ=0 is off; CYRIUS_FZ_CAP=N names the N-th fn, and CYRIUS_FZ_FROM=N leaves the first N out.
#   S <program> <mode>   the same bytes and messages with CYRIUS_RELEASE=1 and no room for new code (CYRIUS_FZ_ROOM=1) as with 0,
#       so that every fn is read, gets its registers and is left alone: the compiler itself and seven tests, as a plain
#       build, with CYRIUS_DCE=1, CYRIUS_PIE=1 and for Intel macOS. For Windows, a kernel and an object, with all the room.
#       (CYRIUS_FZ_OFF=16 leaves out the one thing that a fn which is left alone gets: a burn clears a few words more at its
#       end, `_fz_tail`, which wiped_keys.sh holds.)
#
# mutant: two_words_are_one src/common/fn_nodes.cyr - "Z_WI = 0x150;" => "Z_WI = 0x148;" -> "L words"
# mutant: table_into_the_next src/common/fn_nodes.cyr - "Z_VREGS = 0x603000;" => "Z_VREGS = 0x503000;" -> "L tables"
# mutant: switch_not_read src/backend/x86/fixup.cyr _fz_knobs "    store64(_fzs + Z_ON, 1);" => "    store64(_fzs + Z_ON, 0);" -> "R f"
# mutant: position_not_kept src/common/fn_nodes.cyr _fz_nd "store64(p + N_CP, load64(z + Z_P));" => "store64(p + N_CP, load64(z + Z_LO));" -> "C "
# mutant: remainder_where_read src/backend/x86/fn_read.cyr _pd_get "    store64(_fzs + Z_P, _z(Z_PD_P));\n" => "" -> "C "
# mutant: remainder_at_a_block_s_end src/backend/x86/fn_read.cyr _fz_bendr "    var k = load64(_fzs + Z_REGS + r * 16);" => "    var k = _sk(r);" -> "R f_quot"
# mutant: room_not_asked src/backend/x86/fn_write.cyr _fe_room "    return 0;" => "    return 1;" -> "S src/main.cyr"
# mutant: old_passes_left_out src/frontend/parse/fn/def.cyr - "    if (_gk_on == 0 && nodes == 0) {" => "    if (_gk_on == 0 && _z(Z_ON) == 0) {" -> "S "
# mutant: a_kernel_is_written src/backend/x86/fixup.cyr _fz_here "L64(S + 0x18FCA0) != 0" => "L64(S + 0x18FCA0) > 9" -> "S a kernel"
# CHANGELOG [6.8.8]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: fn_nodes: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: fn_nodes: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: fn_nodes: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fn_nodes: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
unset CYRIUS_FZ CYRIUS_FZ_OFF CYRIUS_FZ_CAP CYRIUS_FZ_FROM CYRIUS_FZ_ROOM CYRIUS_RELEASE CYRIUS_DCE CYRIUS_PIE CYRIUS_MACHO CYRIUS_TARGET_WIN

# ── L: the layout ────────────────────────────────────────────────────────────────────────────
# Each table with the bytes that its code can touch: the caps are in the code that fills it.
cat > "$T/need" <<'NEED'
Z_REGS 256
Z_MEMWAS 256
Z_MEMNOW 256
Z_IHEAD 128
Z_ICUR 128
Z_IEND 128
Z_NOW 40
Z_PUSHED 1920
Z_WIPES 2048
Z_ORDER 4208
Z_WHYS 1536
Z_XHEAD 80
Z_NODES 6291456
Z_VREGS 4194304
Z_BLOCKS 1048576
Z_ARGS 1572864
Z_LIVE 2621440
Z_LANDS 1048576
Z_DEPTHS 1048576
Z_NOTES 1048576
Z_CLL 524288
Z_CLA 524288
Z_CLC 524288
Z_CLD 524288
Z_IVALS 1572864
Z_JUMPS 3145728
Z_OUT 4194304
NEED
region=$(sed -n 's/^#   0x2080000 fn_nodes  *\[\([0-9]*\)\].*/\1/p' src/main.cyr)
sed -n '/^enum FzState {/,/^}/p; /^enum FzSmall {/,/^}/p; /^enum FzTable {/,/^}/p' src/common/fn_nodes.cyr | sed 's/#.*//' |
  tr ';{' '\n\n' | sed -n 's/^ *\(Z_[A-Z0-9_]*\) = 0x\([0-9A-Fa-f]*\) *$/\1 \2/p' | while read -r n h; do echo "$n $((0x$h))"; done > "$T/at"
awk 'NR == FNR { need[$1] = $2; next } !($1 in need) { print }' "$T/need" "$T/at" > "$T/words"
sort -k2n "$T/words" | awk '$2 % 8 { print $1 " is no word" } NR > 1 && $2 == p { print $1 " is " q } { p = $2; q = $1 } $2 > 1016 { print $1 " is past 0x400" }
  END { if (NR < 60) print "only " NR " words read" }' > "$T/l1"
if [ -s "$T/l1" ]; then bad "L words: $(tr '\n' ',' < "$T/l1")"; else ok "L words: $(wc -l < "$T/words") of them, each its own"; fi
awk 'NR == FNR { need[$1] = $2; next } $1 in need { print $1, $2, need[$1]; seen++ } END { print "seen", seen }' "$T/need" "$T/at" > "$T/tabs"
{ grep -v '^seen' "$T/tabs"; echo "END ${region:-0} 0"; } | sort -k2n | awk -v seen="$(sed -n 's/^seen //p' "$T/tabs")" -v need="$(wc -l < "$T/need")" '
  NR == 1 && $2 < 1024 { print $1 " is among the words" }
  NR > 1 && $2 < end { print $1 " starts at " $2 ", " q " ends at " end }
  { end = $2 + $3; q = $1 } END { if (q != "END") print q " ends past the region"; if (seen != need) print seen " of " need " tables found" }' > "$T/l2"
if [ -s "$T/l2" ]; then bad "L tables: $(tr '\n' ',' < "$T/l2")"; else ok "L tables: $(wc -l < "$T/need") in $region bytes"; fi

# ── R, C, K: it reads ────────────────────────────────────────────────────────────────────────
cat > "$T/f.cyr" <<'CYR'
fn f_sum(p, n): i64 {
    var s = 0;
    var i = 0;
    while (i < n) { s = s + load64(p + i * 8); i = i + 1; }
    return s;
}
fn f_rem(a, b): i64 {
    var q = a / b;
    var k = q * 3;
    return k + a % b;
}
fn f_call(a): i64 { return f_rem(a, 7) + f_sum(&a, 1); }
fn f_ten(a): i64 { return a / 10 + syscall(39); }
fn f_quot(a, b): i64 { var x = f_ten(a); x = x / b; if (x == 0) { return 1; } return x; }
syscall(60, f_call(40) + f_ten(1));
CYR
# (64 and the bits behind it: the nodes as they were read, before one of them does another one's work)
CYRIUS_FZ=3 CYRIUS_FZ_OFF=448 "$CC" < "$T/f.cyr" > "$T/f.on" 2> "$T/f.err" || bad "R f: CYRIUS_FZ=3 does not compile"
# nodes <fn>: its nodes
nodes() { awk -v f="$1" '/^fz: fn /{ on = ($5 == f); next } on' "$T/f.err"; }
for w in "f_sum 14" "f_sum 17" "f_sum 21" "f_rem 12" "f_rem 13" "f_call 19" "f_call 21"; do
  if nodes "${w% *}" | grep -q ": op${w#* } "; then ok "R ${w% *} has an operation ${w#* }"; else bad "R f: ${w% *} has no node of operation ${w#* }"; fi
done
g=$(nodes f_quot | sed -n 's/^.*: op\(1[23]\) .*/\1/p' | tr '\n' ' ')
if [ "$g" = "12 " ]; then ok "R f_quot divides once"; else bad "R f_quot divides once: operations '$g', not 12 alone"; fi
t=tests/tcyr/crossos/operand_shapes.tcyr
CYRIUS_FZ=3 "$CC" < "$t" 2>&1 > /dev/null | awk '/^fz: fn /{ n++ } /^fz: left alone/{ l++ } END { print n + 0, l + 0 }' > "$T/share"
read -r n l < "$T/share"
if [ "$n" -gt 100 ] && [ $((l * 10)) -lt "$n" ]; then ok "R $t: $((n - l)) of $n fns read"; else bad "R $t: $l of $n fns left alone"; fi
CYRIUS_FZ=3 "$CC" < "$t" 2>&1 > /dev/null | cat - "$T/f.err" | sed -n 's/^  [0-9]* at \([0-9]*\) (\([0-9]*\) \([0-9]*\)): op\([0-9]*\) .*/\4 \1 \2 \3/p' > "$T/nodes"
for w in "12 a division" "13 a remainder" "33 the high word of a product" "19 a call" "31 a system call"; do
  awk -v op="${w%% *}" '$1 != op { next } { n++; x = $3; if (x >= 64 && x < 80) x = $4 }
    op == 19 && x != 232 { bad++ } op == 31 && x != 15 { bad++ } op != 19 && op != 31 && x != 247 { bad++ }
    END { print n + 0, bad + 0 }' "$T/nodes" > "$T/c"
  read -r n l < "$T/c"
  if [ "$n" -gt 0 ] && [ "$l" -eq 0 ]; then ok "C ${w#* }: $n at their own code"; else bad "C ${w#* }: $l of $n nodes are not where the code does it"; fi
done
l=$(awk '$2 != 0' "$T/nodes" | wc -l); n=$(wc -l < "$T/nodes")
if [ "$n" -gt 2000 ] && [ $((l * 4)) -gt $((n * 3)) ]; then ok "C $l of $n nodes are past their fn's start"; else bad "C only $l of $n nodes are past their fn's start"; fi
k=$(CYRIUS_FZ=0 "$CC" < "$T/f.cyr" 2>&1 > /dev/null | grep -c '^fz' || true)
k="$k $(CYRIUS_RELEASE=1 CYRIUS_FZ_CAP=2 "$CC" < "$T/f.cyr" 2>&1 > /dev/null | grep '^fz' || true)"
k="$k $(CYRIUS_FZ=3 CYRIUS_FZ_FROM=3 "$CC" < "$T/f.cyr" 2>&1 > /dev/null | grep '^fz: fn' || true)"
if [ "$k" = "0 fz: fn 2 is f_rem fz: fn 4 is f_ten
fz: fn 5 is f_quot" ]; then ok "K the switches"; else bad "K the switches say: $k"; fi

# ── S: the same program ──────────────────────────────────────────────────────────────────────
printf 'kernel;\nfn k(a): i64 { return a * 3; }\nvar x = k(4);\n' > "$T/kernel.cyr"
printf 'object;\nfn o(a, b): i64 { return a %% b; }\n' > "$T/object.cyr"
same() {      # <label> <source> <env> <more env for the second build...>
  _l=$1; _s=$2; _m=$3; shift 3
  env "$_m" CYRIUS_RELEASE=0 "$CC" < "$_s" > "$T/a" 2> "$T/ae"; _ra=$?      # (0: src/main.cyr asks for the pass itself)
  env "$_m" CYRIUS_RELEASE=1 "$@" "$CC" < "$_s" > "$T/b" 2> "$T/be"; _rb=$?
  if [ "$_ra" -ne 0 ] || [ ! -s "$T/a" ]; then bad "S $_l: the plain build gives rc $_ra"
  elif [ "$_rb" -ne 0 ]; then bad "S $_l: rc $_rb with CYRIUS_RELEASE=1: $(sed -n 1p "$T/be")"
  elif ! cmp -s "$T/a" "$T/b"; then bad "S $_l: another program with CYRIUS_RELEASE=1 ($(wc -c < "$T/a") and $(wc -c < "$T/b") bytes)"
  elif ! cmp -s "$T/ae" "$T/be"; then bad "S $_l: other messages with CYRIUS_RELEASE=1: $(sed -n 1p "$T/be")"
  else ok "S $_l"; fi
}
for m in A=0 CYRIUS_DCE=1 CYRIUS_PIE=1; do same "src/main.cyr $m" src/main.cyr $m CYRIUS_FZ_ROOM=1 CYRIUS_FZ_OFF=16; done
for t in crossos/operand_shapes crossos/argument_shapes crossos/generated_programs crossos/inline_struct_values crossos/float_locals_in_registers crypto/tls_native_key_update text/regex; do
  for m in A=0 CYRIUS_DCE=1 CYRIUS_PIE=1 CYRIUS_MACHO=1; do same "$t $m" "tests/tcyr/$t.tcyr" $m CYRIUS_FZ_ROOM=1 CYRIUS_FZ_OFF=16; done
  same "$t CYRIUS_TARGET_WIN=1" "tests/tcyr/$t.tcyr" CYRIUS_TARGET_WIN=1 B=0
done
same "a kernel" "$T/kernel.cyr" A=0 B=0
same "an object" "$T/object.cyr" A=0 B=0

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: fn_nodes: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: fn_nodes: $GATE_ROWS rows, fns are read as nodes, and one that is left alone is as it was"
