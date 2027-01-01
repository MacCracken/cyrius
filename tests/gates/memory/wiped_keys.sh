#!/bin/sh
# wiped_keys.sh — 6.8.8: a fn that sets a key to 0 leaves no word of it behind, with whole fns written again too.
#
# WHY. `k = 0;` as the last use of a key is a store that nobody reads. The pass that writes a whole fn again (CYRIUS_RELEASE=1,
# src/common/fn_nodes.cyr) drops such stores, keeps values in registers that callees save in frames of their own, gives
# values new places in the frame, and has frames of another shape than the ones a burn was written for. Its first form
# left a key word behind in five ways, and every test of the corpus was green: only programs that scan the dead stack see
# it. programs/dev/wiped_keys.cyr writes them. What the pass does about it: `_fz_wipe`, `_fz_wcross` (fn_nodes.cyr),
# `_fe_pad8`, `_fe_hole`, `_fe_clear` (src/backend/x86/fn_write.cyr).
#
# ROWS (each program is built twice, plain and with CYRIUS_RELEASE=1, and both give the same answers)
#   T          the tool builds
#   shapes     39 wipes and burns written by hand; `left` clears nothing, and the scan has to see it
#   returns    460 fns that wipe, hold 2 KB, or both, and hand back every kind of result
#   seeds      240 generated programs, 2,880 fns; the default build leaves no word there either
#   new        40 more, their first seed is the clock's
#   burns      a fn that is there to clear dead stack clears the words above its array too, where another fn's saved
#              registers may have been: with an array, a struct, two arrays, one behind a generic, and memset, which are
#              written again (a word there that the fn's own prologue pushes to is cleared too), and with a `secret var`,
#              which is left alone (`_fz_tail`)
#
# mutant: padding_is_pushed src/backend/x86/fn_write.cyr _fe_pad8 "return _o4(0x08EC8348);" => "return _o1(0x50);" -> "shapes"
# mutant: hole_not_cleared src/backend/x86/fn_write.cyr _fe_hole "    if (a < 0) { return 0; }" => "    if (a < 99999) { return 0; }" -> "burns"
# mutant: burn_left_alone src/backend/x86/fn_write.cyr _fz_tail "    if (set == 0 || " => "    if (set != 0 || " -> "burns b_secret"
# mutant: burn_leaves_registers src/backend/x86/fn_write.cyr _fz_tail "    _fe_zregs(set, 0);\n" => "" -> "shapes"
# mutant: burn_loses_a_result src/backend/x86/fn_write.cyr _fz_burnt "        elif (v == 0 - 1) { set = 0xEC2; }\n        elif (v == 0 - 2) { if (_fz_third(i) == 1) { set = 0xEC2; } }\n" => "" -> "burns results"
# mutant: only_large_burns src/common/fn_nodes.cyr _fz_big "if (w > 127) {" => "if (w > 255) {" -> "burns b_struct"
# mutant: registers_kept_at_the_return src/backend/x86/fn_write.cyr _fe_clear "    return _fe_zregs(set, 0);" => "    return 0;" -> "shapes"
# mutant: registers_kept_at_a_tail_call src/backend/x86/fn_write.cyr _fe_node "        if (_fz_clears() == 1) { _fe_zxmm(); _fe_zregs(0xFC6, x); }\n" => "" -> "shapes"
# mutant: registers_kept_at_the_last_call src/backend/x86/fn_write.cyr _fe_call "    if (_fz_clears() == 1) { _fe_zregs(0x104, load64(p + N_X)); }" => "" -> "shapes"
# mutant: results_cleared_too src/backend/x86/fn_write.cyr _fe_clear "    if (_fz_handson(k, v) == 1) { set = 0xEC2; }\n" => "" -> "returns"
# mutant: wipe_dropped src/common/fn_nodes.cyr _fz_dst "if (_fz_wipe(i, p, b, d, 0, load64(q + V_TO) < 0) == 0) {" => "if (d >= 0) {" -> "shapes"
# mutant: wipe_at_a_loop_s_top src/common/fn_nodes.cyr _fz_held "    if (f <= load64(_zb(b) + B_END)) { return 1; }\n" => "" -> "shapes"
# mutant: registers_kept_by_a_wipe src/common/fn_nodes.cyr _fz_wipe "(3 - read * 2)" => "1" -> "shapes"
# mutant: new_places_kept src/backend/x86/fn_write.cyr _fe_homes "if (_z(Z_BARE) != 0 || _z(Z_WK) == 0) { return 0; }" => "return 0;" -> "shapes"
# mutant: wiped_local_saved_by_callees src/common/fn_nodes.cyr _fz_wcross "        return _fz_clob(_fzs + Z_CLL, _z(Z_NCL), s, e);" => "        return 0;" -> "shapes"
# mutant: temporary_saved_by_callees src/common/fn_nodes.cyr _fz_wcross "    if (_z(Z_NCL) > 0) { return 1; }\n" => "" -> "shapes"
# CHANGELOG [6.8.8]
set -u
ulimit -c 0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: wiped_keys: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: wiped_keys: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: wiped_keys: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: wiped_keys: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
if "$CC" < programs/dev/wiped_keys.cyr > "$T/tool" 2> "$T/tool.e" && [ -s "$T/tool" ]; then chmod +x "$T/tool"; ok "T programs/dev/wiped_keys.cyr builds"
else bad "T programs/dev/wiped_keys.cyr does not build: $(grep -m1 '^error' "$T/tool.e")"; echo "FAIL: wiped_keys: 1 row red"; exit 1; fi

# left <row> <fns there have to be> <the tool's arguments>
left() {
  _r=$1; _f=$2; shift 2
  _rc=0
  CYRIUS_REPO="$ROOT" "$T/tool" --cc "$CC" --out "$T/w" --jobs 4 "$@" > "$T/o" 2>&1 || _rc=$?
  _l=$(tail -n 1 "$T/o")
  _n=$(echo "$_l" | sed -n 's/^RAN .*: fns \([0-9]*\) stack 0 registers 0 wrong 0; .*/\1/p')
  case $_r:$_l in seeds:*"default: stack 0 "*|new:*"default: stack 0 "*|shapes:*|returns:*) ;; *) _n= ;; esac
  if [ "$_rc" -eq 0 ] && [ "${_n:-0}" -ge "$_f" ] && [ -n "$_n" ]; then ok "$_r: $_l"
  else bad "$_r: exit $_rc, $_l"; sed '$d' "$T/o" | sed -n 's/^/      /; 1,5p'; fi
}
left shapes 39 --shapes
left returns 0 --returns
left seeds 2880 1 240
s=$(($(date +%s) * 1000))
left new 480 "$s" $((s + 39))

# ── burns ────────────────────────────────────────────────────────────────────────────────────
# Each is written again (no line names it as left alone), and its prologue writes 0 to the five words under rbp, where
# another fn's saved registers may have been: `48 C7 45 d8 00000000` for -8 to -40.
cat > "$T/b.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/string.cyr"
struct Big { w: i64[200]; }
fn same<T>(x: T): T { var u = x; return u; }
fn b_array(): i64 { var w[4096]; var i = 0; while (i < 512) { store64(&w + i * 8, 0); i = i + 1; } return 0; }
fn b_struct(): i64 { var b: Big; var i = 0; while (i < 200) { b.w[i] = 0; i = i + 1; } return 0; }
fn b_two(): i64 { var a[1024]; var b[1024]; var i = 0; while (i < 128) { store64(&a + i * 8, 0); store64(&b + i * 8, 0); i = i + 1; } return 0; }
fn b_generic(): i64 { var w[4096]; var i = same<i64>(0); while (i < 512) { store64(&w + i * 8, 0); i = i + 1; } return 0; }
fn b_memset(): i64 { var w[4096]; memset(&w, 0, 4096); return load8(&w); }
fn b_secret(): i64 { secret var w[768]; return 0; }
fn b_three(x): i64 { var w[1024]; memset(&w, 0, 1024); return (x + load8(&w), x + 20, x + 300); }
fn two_of(x): (i64, i64) { return (x + 4, x + 5); }
fn b_handed(x): (i64, i64) { secret var w[64]; store64(&w, x); return two_of(x); }
fn b_made(x): (i64, i64) { secret var w[64]; store64(&w, x); return (x + 4, x + 5); }
fn b_thirds(x): i64 { secret var w[64]; store64(&w, x); return (x + 4, x + 5, x + 6); }
fn main(): i64 {
    same<i64>(1);
    var a, b, c = b_three(1);
    var d, e = b_handed(6);
    var h, i = b_made(2);
    var j, k, l = b_thirds(1);
    if (a * 1000000 + b * 10000 + c * 100 + d * 10 + e != 1240211 || h * 10 + i != 67 || j * 100 + k * 10 + l != 567) { return 9; }
    return b_array() + b_struct() + b_two() + b_generic() + b_memset() + b_secret();
}
syscall(60, main());
CYR
rc=0; CYRIUS_FZ=2 CYRIUS_SYMS="$T/b.syms" "$CC" < "$T/b.cyr" > "$T/b" 2> "$T/b.e" || rc=$?
od -An -v -tx1 "$T/b" | tr -d ' \n' > "$T/b.hex"
chmod +x "$T/b" 2> /dev/null; r=0; "$T/b" || r=$?
if [ "$rc" -eq 0 ] && [ "$r" -eq 0 ]; then ok "burns results: three, two, and two of a call's come through"; else bad "burns results: compile exit $rc, the program's $r"; fi
for f in b_array b_struct b_two b_generic b_memset b_secret b_three; do
  alone=""; case $f in b_secret) alone=yes ;; esac
  a=$(awk -v f="$f" '$2 == f { print $1 }' "$T/b.syms" 2> /dev/null)
  why=$(sed -n "s/^fz: left alone: $f at .* bytes: //p" "$T/b.e")
  # the image is mapped at 0x400000, code first
  h=$(cut -c$((0x${a:-400000} * 2 - 0x400000 * 2 + 1))-$((0x${a:-400000} * 2 - 0x400000 * 2 + 260)) "$T/b.hex")
  if [ -n "$alone" ]; then      # up to its end
    e=$(awk -v a="$a" 'NR > 1 && on { print $1; exit } $1 == a { on = 1 }' "$T/b.syms"); h=$(cut -c$((0x${e:-400100} * 2 - 0x400000 * 2 - 200))-$((0x${e:-400100} * 2 - 0x400000 * 2)) "$T/b.hex")
  fi
  z=0
  for d in f8 f0 e8 e0 d8; do case $h in *"48c745${d}00000000"*) z=$((z + 1)) ;; esac; done
  p=${h#554889e5}; [ "$p" != "$h" ] && for d in 53 4154 4155 4156 4157; do case $p in "$d"*) z=$((z + 1)); p=${p#"$d"} ;; esac; done
  if [ "$rc" -eq 0 ] && [ -n "$a" ] && [ -n "$alone" ] && [ -n "$why" ] && [ "$z" -eq 5 ]; then ok "burns $f: left alone for $why, five words above its array cleared"
  elif [ "$rc" -eq 0 ] && [ -n "$a" ] && [ -z "$alone$why" ] && [ "$z" -eq 5 ]; then ok "burns $f: written again, five words above its array cleared"
  else bad "burns $f: compile exit $rc, ${why:-written again}, $z of 5 words above its array cleared"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: wiped_keys: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: wiped_keys: $GATE_ROWS rows, no word of a key is left behind"
