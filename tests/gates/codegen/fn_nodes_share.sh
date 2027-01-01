#!/bin/sh
# fn_nodes_share.sh — 6.8.8: how many fns are read as nodes (src/common/fn_nodes.cyr), and why the others are not.
#
# WHY. A fn that the reader does not know keeps the code it had, and nothing says so: the program is right, and slower. One
# new shape of an emitter is enough: 6.8.7's stores through r11 made the reader leave 212 fns of the compiler alone, and
# every test was green. CYRIUS_FZ=2 names each fn that is left alone, the place and the reason, and counts them at the end.
# This gate holds the counts. ⭐ When it is red after a change of an emitter, the reader has to learn the new shape
# (src/backend/x86/fn_read.cyr); the lines under the row say which fn has it, and where. A count that went down is made the
# new limit here.
#
# ROWS
#   C <target>  the compiler itself, for Linux, Intel macOS and agnos: every fn is read but those counted here, by reason.
#   L <target>  the standard library, all of it in one program: the share of the fns and of their bytes, in thousandths; and
#               no other reasons than the ones that are known, so that no integer code is left alone for its shape.
#   P <test>    the same of the shapes of some tests.
#   W <fn>      each reason that a small program can have, by its name: asm, #naked, a closure, defer, secret var, .. 
#   F <fn>      `(a && b) || c`: the value of `a && b` is tested where its two ways meet, by the flags that both left. And
#               what stands behind an `if` with a `return` in both arms makes no node, though a jump lands there. A call's
#               second result is kept for the place where the arms of a replayed body meet, and its third where one is asked for.
#   S <target>  a system call has the registers that were set for it, the number's among them, and no others.
#   A <fn>      each shape of an address, of a call's arguments and of a callee that x86-64's emitters write, as the nodes
#               have it: the operation, the value, the width, the index, its scale, the displacement, the arguments in order. Of a
#               slice's element the two compares and the call that comes back to nobody, how many ways end, and how many values
#               have a place that a call keeps: the index is no third result, and it does not live to the next call.
#   T           the report adds up, and it changes no byte (CYRIUS_RELEASE=1 has none); a program for Windows, a kernel, an object: no fn is read.
#
# mutant: a_reason_by_luck src/backend/x86/fixup.cyr _fz_unlike "    if (_cur_fn_has_defer != 0) { return 84; }\n" => "" -> "W w_"
# mutant: closures_are_read src/backend/x86/fixup.cyr _fz_unlike "    if (_cur_fn_has_closure != 0) { return 83; }\n" => "" -> "W w_closure"
# mutant: meeting_flags_forgotten src/backend/x86/fn_read.cyr _fz_land "    if ((load32(a) & FZ_NOFL) == 0) {" => "    if (load32(a) == 0) {" -> "F r_"
# mutant: setne_not_followed src/backend/x86/fn_read.cyr _fz_said "    if (d < 0) { return 0; }" => "    if (d != 0) { return 0; }" -> "C "
# mutant: flags_asked_too_late src/backend/x86/fn_read.cyr _fz_jmp "    _fz_to(t, _fz_said());\n    _fz_bend();\n" => "    _fz_bend();\n    _fz_to(t, _fz_said());\n" -> "F r_nested"
# mutant: a_register_too_many src/backend/x86/emit.cyr ESCPOPS "_fz_cnote(S, 2048 + n);" => "_fz_cnote(S, 2049 + n);" -> "S "
# mutant: macos_errors_unknown src/backend/x86/fn_read.cyr _fz_sysc "0xD8F7480373" => "0xD8F7480374" -> "C macos"
# mutant: a_vector_loops_way_out src/backend/x86/fn_read.cyr _fz_lift0 " _fz_lands(_fz_npos(i), _fz_npos(i) + 4 + _fz_i32(_fz_npos(i))); }" => " }" -> "L linux"
# mutant: a_vector_loops_counter src/backend/x86/fn_read.cyr _fz_bend "    if (_z(Z_VEC) != 0) {" => "    if (_z(Z_VEC) == 2) {" -> "L linux"
# mutant: second_result_not_kept src/backend/x86/fn_read.cyr _fz_bend2 "FZ_GDX) < 0) { return 0; }" => "FZ_GDX) != 0) { return 0; }" -> "F r_meet"
# mutant: number_at_run_time_is_a_call src/backend/x86/fn_read.cyr _fz_onereg "if (_fz_i32(q) == 0 - 5) { return _fz_bail(85); }" => "" -> "W m_number"
# mutant: a_dead_number_at_run_time src/backend/x86/fn_read.cyr _fz_lift "            elif (o == 0xE8 && _fz_i32(p + 1) == 0 - 5) { _fz_bail(85); }\n" => "" -> "W m_dead"
# mutant: a_shape_unlearned src/backend/x86/fn_read.cyr _fz_onem "    if (o == 0x69 || o == 0x6B) {" => "    if (o == 0x69) {" -> "L "
# mutant: callee_run_unknown src/backend/x86/fn_read.cyr _fz_run1 "0x4DD3430F4DE38949" => "0x4DD3430F4DE38948" -> "C linux"
# mutant: callee_run_spends_rcx src/backend/x86/fn_read.cyr _fz_run1 "_fz_copy(p, 22, 1, 5);" => "_fz_copy(p, 22, 1, 7);" -> "A a_callee"
# mutant: float_moves_unknown src/backend/x86/fn_read.cyr _fz_inskind "        if (o >= 0x10 && o < 0x18) { return 1; }\n" => "" -> "A a_f64"
# mutant: f32_as_f64 src/backend/x86/fn_read.cyr _fz_ins "|| o == 0xF3) { w = w | (o << 10);" => "|| o == 0xF3) { w = w | ((o & 0xFE) << 10);" -> "A a_f32"
# mutant: a_trap_that_comes_back src/backend/x86/fn_read.cyr _fz_note "elif (v == 0 - 6) { nk = 8192; }" => "" -> "A a_slice"
# mutant: an_index_is_a_result src/common/fn_nodes.cyr _fz_third "if (_fz_nval(i - 1) == 0 - 5) { return 0; }" => "" -> "A a_slice"
# mutant: an_index_not_kept src/backend/x86/fn_read.cyr _fz_jcc "    if (load64(_fzs + Z_REGS + 128) != 0) { _fz_keep(tcp); }\n" => "" -> "A a_slice"
# mutant: third_not_asked_again src/backend/x86/fixup.cyr _fz_run "        store64(_fzs + Z_GET8, 1);\n" => "        return 0;\n" -> "F w_takes_three"
# mutant: an_index_of_the_other_register src/backend/x86/fn_read.cyr _fz_ins "rex = o; w = w | ((o & 8) << 15);" => "w = w | ((o & 8) << 15);" -> "L linux"
# mutant: a_mask_that_is_wanted src/backend/x86/fn_read.cyr _fz_low "(load64(p + N_BV) & m) == m" => "(load64(p + N_BV) & m) != 0" -> "A a_low"
# mutant: x87_code_unknown src/backend/x86/fn_read.cyr _fz_x87 "    return n + 11;" => "    return 0;" -> "L linux"
# mutant: scale_forgotten src/backend/x86/fn_read.cyr _fz_gaddr "if (_z(Z_G_SC) > 0)" => "if (_z(Z_G_SC) > 3)" -> "A a_elem"
# mutant: displacement_without_sign src/backend/x86/fn_read.cyr _fz_modrm "dp = _fz_i8(q + n);" => "dp = load8(_codebuf_base + q + n);" -> "A a_byte"
# mutant: dead_arms_are_read src/backend/x86/fn_read.cyr _fz_land "    if (alive == 0 && (load32(a) | 0x8000) == 0x8000) { return 0; }\n" => "" -> "F r_dead"
# mutant: way_out_keeps_its_pushes src/backend/x86/fn_read.cyr _fz_jmp "        store64(_fzs + Z_SD, 0);\n" => "" -> "P crossos/question_operand_precedence"
# mutant: count_of_one_reason src/common/fn_nodes.cyr _fz_count "    store64(p + 8, load64(p + 8) + 1);" => "    store64(p + 8, 1);" -> "T "
# mutant: windows_is_read src/backend/x86/fixup.cyr _fz_here "if (_TARGET_PE == 1 || " => "if (" -> "T plain"
# CHANGELOG [6.8.8]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: fn_nodes_share: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: fn_nodes_share: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: fn_nodes_share: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fn_nodes_share: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
unset CYRIUS_FZ CYRIUS_FZ_OFF CYRIUS_FZ_CAP CYRIUS_FZ_FROM CYRIUS_FZ_ROOM CYRIUS_RELEASE CYRIUS_DCE CYRIUS_PIE CYRIUS_MACHO CYRIUS_TARGET_WIN
unset CYRIUS_TARGET_AGNOS CYRIUS_REGALLOC_AUTO_CAP

env_of() { case $1 in linux) echo A=0 ;; macos) echo CYRIUS_MACHO=1 ;; agnos) echo CYRIUS_TARGET_AGNOS=1 ;; esac; }
# report <name> <source> <env...>: $T/<name>.r is its report, $T/<name>.k `<reason> <fns>` of each: the number, or the code
report() {
  _n=$1; _s=$2; shift 2; _rc=0
  env "$@" CYRIUS_FZ=2 "$CC" < "$_s" > "$T/$_n.out" 2> "$T/$_n.e" || _rc=$?
  grep '^fz: ' "$T/$_n.e" > "$T/$_n.r" || true
  sed -n 's/^fz: \([0-9]*\) left alone, [0-9]* bytes: \(.*\)$/\1 \2/p' "$T/$_n.r" |
    sed 's/^\([0-9]*\) reason \([0-9]*\),.*/\2 \1/; s/^\([0-9]*\) code \(..\) \(..\) \(..\)$/\2.\3.\4 \1/' > "$T/$_n.k"
  # fns read, all fns, bytes read, all bytes
  sed -n 's/^fz: \([0-9]*\) of \([0-9]*\) fns read, \([0-9]*\) of \([0-9]*\) bytes$/\1 \2 \3 \4/p' "$T/$_n.r" > "$T/$_n.n"
  [ "$_rc" -eq 0 ] && [ -s "$T/$_n.n" ]
}
# who <name> <reason>: three of the fns left alone for it
who() {
  case $2 in *.*) _w="code $(echo "$2" | tr . ' ')" ;; *) _w="reason $2," ;; esac
  grep '^fz: left alone: ' "$T/$1.r" | grep -F "$_w" | sed -n 's/^fz: left alone: /          /; 1,3p'
}
# The reasons that a fn of a library or a test may have. 75: the carry of a u128. For macOS 71 and the code are what stands
# around some system calls. No float and no vector code is among them: all that the emitters write is read.
known() {
  case $1 in
    15|62|65|75|81|82|83|84|85) return 0 ;;
    71|78.0[89].*|48.f7.f1) [ "$2" = macos ] && return 0 ;;      # what fork, pipe and nanosleep have behind their system call
  esac
  return 1
}
only_known() {      # <name> <target>: the reasons that are not known, in $T/odd
  : > "$T/odd"
  while read -r _k _c; do known "$_k" "$2" || { echo "      $_c for $_k"; who "$1" "$_k"; } >> "$T/odd"; done < "$T/$1.k"
}

# ── C: the compiler ──────────────────────────────────────────────────────────────────────────
# compiler <target> <reason=limit...>: asm: the atomics and fncall0 - 8; 65: _fn_ra_pick, PARSE_SWITCH, PARSE_MATCH
compiler() {
  _t=$1; shift
  if ! report "c_$_t" src/main.cyr "$(env_of "$_t")"; then bad "C $_t: the compiler does not build: $(grep -v '^fz' "$T/c_$_t.e" | sed -n 1p)"; return; fi
  read -r r n rb nb < "$T/c_$_t.n"
  : > "$T/odd"
  while read -r k l; do
    lim=0; for a in "$@"; do [ "${a%=*}" = "$k" ] && lim=${a#*=}; done
    [ "$l" -le "$lim" ] || { echo "      $l for $k, the limit is $lim"; who "c_$_t" "$k"; } >> "$T/odd"
  done < "$T/c_$_t.k"
  if [ "$n" -lt 7500 ]; then bad "C $_t: only $n fns looked at"
  elif [ -s "$T/odd" ]; then bad "C $_t: $((n - r)) of $n fns left alone"; cat "$T/odd"
  else ok "C $_t: $r of $n fns read, $rb of $nb bytes"; fi
}
compiler linux 81=12 65=3
compiler macos 81=13 65=3 71=1
compiler agnos 81=13 65=3

# ── L: the library ───────────────────────────────────────────────────────────────────────────
# Every file of lib/ but those of one target, which another file includes where they belong.
ls lib/*.cyr | grep -vE '_(agnos|cx|macos|windows|win|linux|linux_common|android|aarch64|riscv64|x86|x86_64)\.cyr$' | sed 's/.*/include "&"/' > "$T/lib.cyr"
nl=$(wc -l < "$T/lib.cyr")
echo 'syscall(60, 0);' >> "$T/lib.cyr"
library() {      # <target> <fns, thousandths> <bytes, thousandths>
  if ! report "l_$1" "$T/lib.cyr" "$(env_of "$1")"; then bad "L $1: it does not build: $(grep -v '^fz' "$T/l_$1.e" | grep -m1 error)"; return; fi
  read -r r n rb nb < "$T/l_$1.n"
  f=$((r * 1000 / n)); b=$((rb * 1000 / nb))
  only_known "l_$1" "$1"
  if [ "$nl" -lt 85 ] || [ "$n" -lt 12000 ]; then bad "L $1: only $n fns of $nl files looked at"
  elif [ "$f" -lt "$2" ] || [ "$b" -lt "$3" ]; then bad "L $1: $f of 1000 fns and $b of 1000 bytes are read, the limits are $2 and $3"; sed -n 's/^\(fz: [0-9]* left alone,\)/      \1/p' "$T/l_$1.r"
  elif [ -s "$T/odd" ]; then bad "L $1: fns left alone for something new"; cat "$T/odd"
  else ok "L $1: $r of $n fns read ($f of 1000), $rb of $nb bytes ($b of 1000)"; fi
}
library linux 994 991
library macos 993 990
library agnos 995 991

# ── P: the shapes of tests ───────────────────────────────────────────────────────────────────
for t in crossos/operand_shapes crossos/argument_shapes crossos/generated_programs crossos/inline_struct_values \
         crossos/float_locals_in_registers crypto/tls_native_key_update text/regex crossos/store_shapes crossos/constant_operands \
         crossos/memory_operand_shapes crossos/question_operand_precedence; do
  if ! report p "tests/tcyr/$t.tcyr" A=0; then bad "P $t: it does not build"; continue; fi
  read -r r n rb nb < "$T/p.n"
  only_known p linux
  if [ "$n" -lt 100 ]; then bad "P $t: only $n fns looked at"
  elif [ -s "$T/odd" ]; then bad "P $t: fns left alone for something new"; cat "$T/odd"
  else ok "P $t: $r of $n fns read"; fi
done

# ── W, F, S: small fns ───────────────────────────────────────────────────────────────────────
cat > "$T/w.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/async.cyr"
struct Wide { a: i64; b: i64; c: i64; }
var g_x = 0;
fn w_asm(a): i64 { asm { 0x90; } return a; }
#naked
fn w_naked(a): i64 { g_x = 1; }
fn w_closure(a): i64 { var f = |x| x + a; return f; }
fn w_defer(a): i64 { defer { g_x = 2; } return a; }
fn w_secret(a): i64 { secret var k[16]; store64(&k, a); return a + load64(&k); }
fn w_struct(a): Wide { var w: Wide; w.a = a; w.b = 2; w.c = 3; return w; }
fn w_switch(a): i64 {
    var r = 0;
    switch (a) {
        case 0: { r = 3; } case 1: { r = 4; } case 2: { r = 9; } case 3: { r = 1; }
        case 4: { r = 7; } case 5: { r = 5; } case 6: { r = 2; } case 7: { r = 8; }
    }
    return r;
}
fn t_dead(a): i64 { if (a > 0) { return a; } else { return 0 - a; } switch (a) { case 0: { a = 1; } case 1: { a = 2; } case 2: { a = 3; } case 3: { a = 4; } case 4: { a = 5; } case 5: { a = 6; } } return a; }
fn w_three(a): i64 { return (a, a + 1, a + 2); }
fn w_takes_three(a): i64 { var x, y, z = w_three(a); return x + y + z; }
async fn w_await(a) { var x = await async_sleep_ms(1); return x + a; }
fn w_two(a): (i64, i64) { return (a, a + 1); }
#inline
fn in_two(a): (i64, i64) { if (a > 3) { return w_two(a); } return w_two(a + 9); }
#inline
fn in_three(a): i64 { if (a > 3) { return w_three(a); } return w_three(a + 9); }
fn r_meet(a, b, c): i64 { var x, y = in_two(a); return x + y + b + c; }
fn r_third(a, b, c, d, e): i64 { var x, y, z = in_three(a); return x + y + z + b + c + d + e; }
fn m_number(n, a): i64 { return syscall(n, a); }
fn m_dead(n, a): i64 { if (0x10 | 9) { return a; } return syscall(n, a); }
fn r_and(a, b): i64 { if ((a > 1 && b > 2) || a == 7) { return 5; } return 6; }
fn r_nested(a, b): i64 { if (a == 9 || ((a > 1 && (b > 2 || a == 7)) || b == 4)) { return 5; } return 6; }
fn r_loop(a, b): i64 { var n = 0; while ((a > n && b > n) || n == 2) { n = n + 1; } return n; }
fn r_words(a, b): i64 { if (((a && b) || a == 7) && b < 9) { return 5; } return 6; }
fn r_dead(a): i64 { if (a > 3) { return 701; } else { return 702; } return 703; }
fn s_one(a, b): i64 { var q = a % b; return syscall(39) + q; }
fn s_four(a, p, n): i64 { return syscall(1, a, p, n); }
fn s_seven(a): i64 { return syscall(9, a, 1, 2, 3, 4, 5); }
CYR
awk 'BEGIN { p = "a0"; q = "1"; for (i = 1; i < 125; i++) { p = p ", a" i; q = q ", " i }
  print "fn many(" p "): i64 { return a0 + a124; }\nfn w_many(): i64 { return many(" q "); }\nsyscall(60, 0);" }' >> "$T/w.cyr"
report w "$T/w.cyr" CYRIUS_ASYNC=1 || bad "W: the program does not build: $(grep -v '^fz' "$T/w.e" | sed -n 1p)"
why() { sed -n "s/^fz: left alone: $2 at [0-9]* of [0-9]* bytes: \(.*\)/\1/p" "$T/$1.r"; }
for w in "w_asm 81, inline asm" "w_naked 82, #naked" "w_closure 83, a closure in it" "w_defer 84, a \`defer\` or a \`secret var\`" \
         "w_secret 84, a \`defer\` or a \`secret var\`" \
         "w_many 15, more than 120 values pushed"; do
  g=$(why w "${w%% *}")
  if [ "$g" = "reason ${w#* }" ]; then ok "W ${w%% *}: $g"; else bad "W ${w%% *}: '$g', not 'reason ${w#* }'"; fi
done
g=$(sed -n 's/^fz: left alone: [^ ]*w_await[^ ]* at .* bytes: \(.*\)/\1/p' "$T/w.r")
if [ "$g" = "reason 62, a coroutine" ]; then ok "W w_await: $g"; else bad "W w_await: '$g', not a coroutine"; fi
report wm "$T/w.cyr" CYRIUS_ASYNC=1 CYRIUS_MACHO=1 || bad "W: the program does not build for macOS: $(grep -v '^fz' "$T/wm.e" | sed -n 1p)"
g="$(why wm m_number) / $(why w m_number)"
if [ "$g" = "reason 85, a system call of macOS whose number is worked out when it runs / " ]; then ok "W m_number: on macOS, $g"; else bad "W m_number: '$g'"; fi
# its stub is filled in when all fns are done, in code that nobody reaches too
g="$(why wm m_dead) / $(why w m_dead)"
if [ "$g" = "reason 85, a system call of macOS whose number is worked out when it runs / " ]; then ok "W m_dead: on macOS, $g"; else bad "W m_dead: '$g'"; fi
report wn "$T/w.cyr" CYRIUS_ASYNC=1 CYRIUS_REGALLOC_AUTO_CAP=0 || bad "W: the program does not build without the register picker"
g=$(why wn r_and)
if [ "$g" = "reason 60, no register picker" ]; then ok "W r_and without a picker: $g"; else bad "W r_and without a picker: '$g'"; fi

for f in r_and r_nested r_loop r_words r_meet r_third w_three w_takes_three w_struct w_switch t_dead; do
  g=$(why w $f)
  if [ -s "$T/w.n" ] && [ -z "$g" ]; then ok "F $f is read"; else bad "F $f: ${g:-no report}"; fi
done

g=$(CYRIUS_ASYNC=1 CYRIUS_FZ=3 "$CC" < "$T/w.cyr" 2>&1 > /dev/null | awk '/^fz: fn /{ f = $5; next } f == "r_dead" { while (match($0, /#70[0-9]/)) { printf "%s ", substr($0, RSTART, RLENGTH); $0 = substr($0, RSTART + RLENGTH) } }')
if [ "$g" = "#701 #702 " ]; then ok "F r_dead: $g"; else bad "F r_dead: nodes with '$g', not with #701 and #702 alone"; fi

for t in linux macos agnos; do
  env CYRIUS_ASYNC=1 "$(env_of $t)" CYRIUS_FZ=3 "$CC" < "$T/w.cyr" 2>&1 > /dev/null |
    awk '/^fz: fn /{ f = $5; next } f ~ /^s_/ && / op31 / { for (i = 1; i <= NF; i++) if ($i ~ /^x[0-9]+$/) printf "%s=%s ", f, $i }' > "$T/s"
  if [ "$(cat "$T/s")" = "s_one=x1 s_four=x4 s_seven=x7 " ]; then ok "S $t: $(cat "$T/s")"; else bad "S $t: $(cat "$T/s")"; fi
done

# ── A: the addresses and the arguments ───────────────────────────────────────────────────────
# v0, v1, .. are the parameters, in order; `ix v1 sc3 dp8` is + v1 * 8 + 8. op14 a load, 15 a store, 29 and 30 float or
# vector code with memory (`i` and its opcode when it is no plain move), 27 a value to an xmm register, 28 one from it, 26 an
# indirect call, 31 a system call; op22 float code between xmm registers, or the run that makes a callee's address.
cat > "$T/a.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/slice.cyr"
struct P { a: i64; b: i64; e: f64; g: f32; }
var g_f: f64;
fn o(x): i64 { return x; }
fn o2(a, b): i64 { return a - b; }
fn a_elem(p, i, v): i64 { store64(p + 8 + i * 8, v); return 0; }
fn a_index(p: *i32, i, v): i64 { p[i] = v; return 0; }
fn a_byte(p, i, v): i64 { store8(p + i - 1, v); return 0; }
fn a_half(p, v): i64 { store16(p - 200, v); return 0; }
fn a_const(p): i64 { store64(p, 0 - 1); store8(p + 3, 72); store16(p + 6, 258); store32(p + 200, 0 - 5); return 0; }
fn a_call(p, i, v): i64 { store64(p + o(i) * 8, v); return 0; }
fn a_right(p: *i64, i, x): i64 { return x - p[i + 2]; }
fn a_twice(p: *P, v): i64 { p.b += v; return 0; }
fn a_arg(x, p, i): i64 { return o2(x, load64(p + i * 8)); }
fn a_f64(p: *f64, i, x: f64): i64 { p[i + 1] = x * 2.0; return 0; }
fn a_f64s(p: *f64, i, x: f64): i64 { p[i] += x; return 0; }
fn a_f32(p: *P, x: f32): i64 { p.g = x * x; return 0; }
fn a_f32s(p: *f32, i, x: f32): i64 { p[i + 1] = p[i] * x; return 0; }
fn a_slice(p, i): i64 { var s: [i64] = 0; store64(&s, p); store64(&s + 8, 5); return s[i + 1] - o(s[i]) * s[i + 2]; }
fn a_f64m(p: *f64, i, x: f64): i64 { return f64_to(x * p[i] + f64_from(i)); }
fn a_f32m(p: *P, x: f32): i64 { if (x < p.g) { return 1; } return 0; }
fn a_vec(p: *i64, q: *i64): i64 { iv_add(p, q, q, 3, 4); return 0; }
fn a_low(p, x): i64 { store32(p, x & 0xFFFFFFFF); store32(p + 4, x & 0xFFFF); return x & 0xFFFFFFFF; }
fn a_callee(f, x, y): i64 { return callptr(f, x, y, 7); }
fn a_sys(fd, p, n): i64 { return syscall(1, fd, p, load64(p + n * 8)); }
fn a_sys6(a, p): i64 { return syscall(9, a, 1, load64(p), 3, a, load64(p + a * 8)); }
syscall(60, 0);
CYR
# (64 and the bits behind it: the nodes as they were read, before one of them does another one's work)
CYRIUS_FZ=3 CYRIUS_FZ_OFF=448 "$CC" < "$T/a.cyr" 2>&1 > /dev/null | awk '
  function out() { if (f == "a_slice") { m = 0; for (v in kept) m++; r = r "; " e " ends, " m " kept" }; if (f ~ /^a_/) print f " " r }
  /^fz: fn / { out(); f = $5; r = ""; e = 0; split("", kept); next }
  /^B[0-9]+ -> -1, -1 / { e++ }
  /^  [0-9]+ at / {
    if (match($0, / v[0-9]+@(3|1[2-5]|10[0-9][0-9]) =/)) kept[substr($0, RSTART, RLENGTH)] = 1
    sub(/^  [0-9]+ at [0-9]+ \([0-9 ]*\): /, ""); gsub(/@-?[0-9]+/, ""); sub(/ dp0/, "")
    if (f == "a_slice" && $1 ~ /^op(17|19|21)$/) { gsub(/ v[2-9][0-9]/, " t"); gsub(/(&|fp)[0-9]+/, "\\&"); r = r (r == "" ? "" : "; ") $0 }
    if (f != "a_slice" && $1 ~ /^op(14|15|22|26|27|28|29|30|31)$/) { gsub(/ v[2-9][0-9]/, " t"); r = r (r == "" ? "" : "; ") $0 }
  }
  END { out() }' > "$T/a" || true
while read -r f want; do
  g=$(sed -n "s/^$f //p" "$T/a")
  if [ "$g" = "$want" ]; then ok "A $f: $g"; else bad "A $f: '$g', not '$want'"; fi
done <<'ROWS'
a_elem op15 . = v0 v2 x8 ix v1 sc3 dp8
a_index op15 . = v0 v2 x4 ix v1 sc2
a_byte op15 . = v0 v2 x1 ix v1 sc0 dp-1
a_half op15 . = v0 v1 x2 dp-200
a_const op15 . = v0 #-1 x8; op15 . = v0 #72 x1 dp3; op15 . = v0 #258 x2 dp6; op15 . = v0 #-5 x4 dp200
a_call op15 . = v0 v2 x8 ix t sc3
a_right op14 t = v0 - x8 ix v1 sc3 dp16
a_twice op14 t = v0 - x8 dp8; op15 . = v0 t x8 dp8
a_arg op14 t = v1 - x8 ix v2 sc3
a_f64 op27 . = v2 - x0; op27 . = #4611686018427387904 - x1; op22 . = - - x0; op30 . = v0 - x0 ix v1 sc3 dp8
a_f64s op29 . = v0 - x0 ix v1 sc3; op27 . = v2 - x1; op22 . = - - x0; op30 . = v0 - x0 ix v1 sc3
a_f32 op27 . = v1 - x0; op27 . = v1 - x1; op22 . = - - x0; op30 . = v0 - x0 dp24 f32
a_f32s op29 . = v0 - x0 ix v1 sc2 f32; op27 . = v2 - x1; op22 . = - - x0; op30 . = v0 - x0 ix v1 sc2 dp4 f32
a_f64m op27 . = v2 - x0; op29 . = v0 - x0 ix v1 sc3 i89; op22 . = - - x0; op27 . = v1 - x0; op22 . = - - x0; op22 . = - - x0; op22 t = - - x3
a_f32m op27 . = v1 - x0; op29 . = v0 - x0 dp24 i46; op22 t = - - x3
a_vec op29 . = v3 - x0 ix t sc2 i16; op29 . = v4 - x1 ix t sc2 i16; op22 . = - - x0; op30 . = v2 - x0 ix t sc2 i17; op14 t = v3 - x4 ix t sc2; op14 t = v4 - x4 ix t sc2; op15 . = v2 t x4 ix t sc2
a_low op15 . = v0 v1 x4; op15 . = v0 t x4 dp4
a_slice op17 . = t #0 x140; op17 . = t t x140; op19 . = - & x0 of; op17 . = v1 #0 x140; op17 . = v1 t x140; op19 . = - & x0 of; op19 v6 = - & x1 of t; op17 . = t #0 x140; op17 . = t t x140; op19 . = - & x0 of; op21 . = t - x0 of; 4 ends, 2 kept
a_callee op22 t = v3 - x1; op26 t = - t x4 of v1 v2 #7 t
a_sys op14 t = v1 - x8 ix v2 sc3; op31 t = - - x4 of #1 v0 v1 t
a_sys6 op14 t = v1 - x8; op14 t = v1 - x8 ix v0 sc3; op31 t = - - x7 of #9 v0 #1 t #3 v0 t
ROWS

# ── T: the report itself ─────────────────────────────────────────────────────────────────────
for x in c_linux l_macos w; do
  read -r r n rb nb < "$T/$x.n" || { r=0; n=0; }
  each=$(grep -c '^fz: left alone: ' "$T/$x.r" || true)
  sum=$(awk '{ s += $2 } END { print s + 0 }' "$T/$x.k")
  if [ "$n" -gt 0 ] && [ "$each" -eq $((n - r)) ] && [ "$sum" -eq $((n - r)) ]; then ok "T $x: $each fns named, $sum counted, $n - $r"
  else bad "T $x: $each fns named and $sum counted, but $n - $r left alone"; fi
done
CYRIUS_RELEASE=1 "$CC" < src/main.cyr > "$T/plain" 2> "$T/plain.e" || true
if [ -s "$T/plain" ] && cmp -s "$T/plain" "$T/c_linux.out" && ! grep -q '^fz' "$T/plain.e"; then ok "T the compiler with the report is the one without it"; else bad "T the report changes the compiler"; fi
printf 'kernel;\nfn k(a): i64 { return a * 3; }\nvar x = k(4);\n' > "$T/kernel.cyr"
printf 'object;\nfn o(a, b): i64 { return a %% b; }\n' > "$T/object.cyr"
printf 'fn p(a, b): i64 { return a %% b; }\nsyscall(60, p(7, 7));\n' > "$T/plain.cyr"
for w in "kernel A=0" "object A=0" "plain CYRIUS_TARGET_WIN=1"; do
  g=$(env "${w#* }" CYRIUS_FZ=2 "$CC" < "$T/${w% *}.cyr" 2>&1 > /dev/null | grep '^fz' || true)
  if [ "$g" = "fz: no fn of this output is read" ]; then ok "T $w: $g"; else bad "T $w: '$g'"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: fn_nodes_share: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: fn_nodes_share: $GATE_ROWS rows; $(cut -d' ' -f1,2 "$T/c_linux.n" | sed 's/ / of /') fns of the compiler are read as nodes"
