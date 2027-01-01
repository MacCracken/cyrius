#!/bin/sh
# wiped_local_leaves_no_word.sh — 6.8.8: `k = 0;` takes a key out of memory in the plain build, and an ordinary `i = 0;` costs nothing.
#
# WHY. x86_64's register picker put k into rbx or r12 to r15, and each fn that k's fn called and that took the same register saved it in
# its own frame first: a copy below, which `k = 0;` never reached. 2,981 of 16,909 generated fns that set every local of a key to 0 left a
# word of it in dead stack, with no message (docs/development/issues/archived/2026-12-30-setting-a-local-to-0-does-not-wipe-a-key-from-the-
# stack.md, the user's E7). A wiped local that a call would meet in its register stays in its frame slot now. What a wipe is, and what it
# costs: src/frontend/parse/fn/wipe.cyr. The real machines: tests/tcyr/crossos/dead_stack_holds_no_key.tcyr.
#
# ROWS. A key fn loads a word, works with it round a call of `sv`, which takes all five registers that a callee saves, wipes it and returns
# with no call behind the wipe (one would write over the frames that the row reads). Its caller painted the stack before and counts the
# word in the 24 KB below after.
#   C <leg>        the control: a key fn that wipes nothing leaves a word, so the count can see one
#   W <leg> <id>   ... and one that wipes leaves none: each spelling of a wipe and each place of it, on every target that runs here, and on
#                  x86_64 with CYRIUS_DCE=1 and as a PIE too. Legs in .r: the fns written again as nodes (CYRIUS_RELEASE=1,
#                  src/common/fn_nodes.cyr `_fz_wipe`), which keep the same promise by the same three kinds
#   O <id>[.r]     ordinary code keeps its registers: the picker, or the pass, says (`wz:`, CYRIUS_REGALLOC_DUMP=1) that it barred no local
#   B <id>[.r]     ... and that a wipe bars the wiped local alone
#   N[.r]          of the locals of the compiler's own source no more than 2.5 % are barred (2.06 % on 2026-12-31; the pass 2.09 %)
#
# mutant: constant_unnoted src/frontend/parse/fn/wipe.cyr _wz_note "    var k = _wz_konst(cp - 7);" => "    var k = 0;" -> "W x86 way_out"
# mutant: field_unnoted src/frontend/parse/decl/field.cyr _fld_st_slot "    _wz_note(S, s, 1);" => "    " -> "W x86 way_field"
# mutant: ways_unread src/frontend/parse/fn/wipe.cyr _wz_bar "r = _wz_ways(_codebuf_base, m, w >> 10, _wz_disp(li), _wz_tb, 1);" => "r = 0;" -> "W x86 gathered"
# mutant: read_behind src/frontend/parse/fn/wipe.cyr _wz_bar "                        if (r == 0) {\n" => "                        if (r == 5) {\n" -> "W x86 round_asked"
# mutant: next_round_is_another_value src/backend/x86/decode.cyr _wz_ways "if (_wz_among(p, tb + 8192) == 1) { return 0; }" => "return 0;" -> "W x86 round_asked"
# mutant: first_store_is_another_value src/frontend/parse/fn/wipe.cyr _wz_others " && (m >> 10) - 7 != f) {" => ") {" -> "W x86 round_struct"
# mutant: given_slot_keeps_its_local src/frontend/parse/fn/wipe.cyr _wz_others "{ if (s <= li) { new = 1; } }" => "{ }" -> "W x86 inlined_round"
# mutant: another_value_unnoted src/frontend/parse/fn/wipe.cyr _wz_note "(_loop_depth | (_wz_any & 1)) == 0" => "1 == 1" -> "O counter"
# mutant: ways_end_at_the_last src/frontend/parse/fn/wipe.cyr _wz_end "    l = _ra_loop_extend(be_t, be_s, be_n, l, l, hi) + 8;" => "    l = l + 8;" -> "O stepped"
# mutant: dead_store_unread src/frontend/parse/fn/wipe.cyr _wz_bar "if (own != 0 && load8(" => "if (own == 0 - 5 && load8(" -> "W x86 copied"
# mutant: xor_is_a_word src/backend/x86/emit.cyr _wz_konst "    if (o != 0x853348 && o != 0x852B48) { return 0; } " => "    return 0; " -> "W x86 way_xor"
# mutant: wide_constant_is_a_word src/backend/x86/emit.cyr _wz_konst "    if (n == 10) { return (load32(e - 10) & 0xFFFF) == 0xB848; }" => "    if (n == 10) { return 0; }" -> "W x86 way_big"
# mutant: masked_is_a_word src/backend/x86/emit.cyr _wz_konst "    if (n == 11) { return load32(e - 4) == 0x00E08348; }" => "    if (n == 11) { return 0; }" -> "W x86 way_and"
# mutant: times_is_a_word src/backend/x86/emit.cyr _wz_konst "    if (n == 9) { return load16(e - 2) == 0xC031; }" => "    if (n == 9) { return 0; }" -> "W x86 way_times"
# mutant: left_out_load src/backend/x86/emit.cyr EFLLOAD "                _ll_el = _efl_store_cp;\n" => "" -> "W x86 way_mixed"
# mutant: float_is_a_word src/backend/x86/float.cyr EMIT_FLOAT_LIT "    _fk_end = GCP(S);\n" => "" -> "W x86 way_float"
# mutant: mark_lost_in_a_rewrite src/backend/x86/opnd.cyr _rx_void "    if (el <= lo) { _ll_el = el; }" => "" -> "W x86 way_mixed"
# mutant: slots_given_back src/frontend/parse/fn/inline.cyr _inl_win_end "    _wz_back(S, lo);" => "    " -> "W x86 inlined_struct"
# mutant: way_out_unseen src/backend/x86/decode.cyr _wz_ways "            if (k == 1 && out == 1) { return 1; }\n" => "" -> "W x86 gathered"
# mutant: tail_call_goes_on src/backend/x86/decode.cyr _wz_ways "b == 0xC9 || b == 0x5D ||" => "b == 0xC9 ||" -> "W x86 way_tail"
# mutant: round_before_unread src/frontend/parse/fn/wipe.cyr _wz_put "{ f = t; go = 1; }" => "{ go = 0; }" -> "W x86 round"
# mutant: taken_out_counts src/frontend/parse/fn/wipe.cyr _wz_there "    if ((load32(b) & 0xFFFFFF) != 0x858948) { return 0; }" => "    return 1;" -> "W x86 twice"
# mutant: flags_are_keys src/frontend/parse/fn/wipe.cyr _wz_bar "{ store64(a, load64(a) - 1); }" => "{ a = 0; }" -> "O flag"
# mutant: table_unread src/backend/x86/decode.cyr _wz_table "    if (e < 0) { return 0 - 1; }" => "    return 0 - 1;" -> "O interpreter"
# mutant: first_case_alone src/backend/x86/decode.cyr _wz_table "            n = n + 1;\n" => "            n = n + 1;\n            return n;\n" -> "W x86 table_way"
# mutant: every_note_moves src/backend/common/runtime.cyr _wz_shift "        if ((m >> 10) <= p) { return 0; }\n" => "" -> "W x86 way_moved"
# mutant: call_behind_unseen src/frontend/parse/fn/wipe.cyr _wz_put "        l = _ra_loop_extend(be_t, be_s, be_n, f, l, hi);\n" => "" -> "W x86 after"
# mutant: calls_unasked src/frontend/parse/fn/wipe.cyr _wz_put "if (_wz_calls(_codebuf_base, f, l) == 0) { return 0; }" => "" -> "O no_call"
# mutant: table_is_a_call src/backend/x86/decode.cyr _wz_calls "                len = _wz_tblend(p + len) - p;" => "                len = 0;" -> "O no_call_table"
# mutant: moved_code_forgotten src/backend/common/runtime.cyr _fx_shift "    if (_wz_top > p) { _wz_shift(p, d); }" => "" -> "O moved"
# mutant: factor_unread src/backend/x86/decode.cyr _wz_ways " || load32(base + p + 4) == d32" => "" -> "O factor"
# mutant: every_constant_wipes src/backend/x86/decode.cyr _wz_ways "    return 1 - rd;" => "    return k | (1 - rd);" -> "O counter"
# mutant: node_ways_unread src/common/fn_nodes.cyr _fz_wipe "        if (_fz_ways(i, b, d, 0) == 0) {" => "        if (d >= 0) {" -> "W x86.r gathered"
# mutant: node_read_behind src/common/fn_nodes.cyr _fz_wipe "            if (_fz_ways(i, b, d, 1) == 0) { return 0; }" => "            return 0;" -> "W x86.r asked"
# mutant: node_first_store src/common/fn_nodes.cyr _fz_wipe "_fz_stat(_zn(f - 1))" => "f" -> "W x86.r round_struct"
# mutant: node_next_round src/common/fn_nodes.cyr _fz_wayin "{ return 1 + _wz_among(_fz_stat(p), _wz_tb + 8192); }" => "{ return 2; }" -> "W x86.r round_asked"
# mutant: node_last_store src/common/fn_nodes.cyr _fz_dst "_fz_wipe(i, p, b, d, 0, load64(q + V_TO) < 0)" => "_fz_wipe(i, p, b, d, 0, 0)" -> "W x86.r copied"
# mutant: node_store_lost src/common/fn_nodes.cyr _fz_behind "    store32(a, (load32(a) & 0xFFFFF) | (c << 20));\n" => "" -> "O counter.r"
# mutant: node_flags_are_keys src/common/fn_nodes.cyr _fz_held "    if (f == 0) { return 0; }" => "    if (f == 0) { return 1; }" -> "O flag.r"
# mutant: node_declared_is_a_wipe src/common/fn_nodes.cyr _fz_wnotes "(m & 3) == 3" => "(m & 1) == 1" -> "O declared.r"
# mutant: node_reads_unseen src/common/fn_nodes.cyr _fz_wayin "if (_fz_reads(p, d) == 1) { return 1; }" => "" -> "O factor.r"
# mutant: node_blocks_unread src/common/fn_nodes.cyr _fz_ways "        if (all == 0) { s = s | load64(q); }\n" => "" -> "O counter.r"
#
# Honours $CYCC, else build/cycc. Exit 0 or 1; 77 when a leg of a target cannot run here (named). CHANGELOG [6.8.8]
set -u

G=wiped_local_leaves_no_word
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_IR CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED \
    CYRIUS_REGALLOC_DUMP CYRIUS_REGALLOC_PICKER_CAP CYRIUS_REGALLOC_AUTO_CAP CYRIUS_RELEASE CYRIUS_FZ CYRIUS_FZ_OFF CYRIUS_FZ_CAP CYRIUS_FZ_FROM CYRIUS_FZ_ROOM
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"
skips=0

cat > "$T/head" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
var g = 0;
var key: i64[5] = { 0x5122334455667788, 0x6abbccddeeff0011, 0x7123456789abcdef, 0x4fedcba987654321 };
fn h0(x): i64 { g = g + (x & 7); return g; }
# takes all five registers that a callee saves
fn sv(n): i64 {
    var a = n & 3; var b = n & 5; var c = n & 9; var d = n & 17; var e = n & 33; var i = 0;
    while (i < 2) { a = a + h0(b) + i; b = b + h0(c) * a; c = c + h0(d) + b; d = d + h0(e) + c; e = e + h0(a) + d; i = i + 1; }
    return (a + b * c + d + e) & 255;
}
struct P { a; b; c; }
struct M { z; }
const ZC = 0;
enum EC { EZ = 0; }
fn two(x): (i64, i64) { return (x & 1, x & 2); }
#inline
fn inl(k, r): i64 { r = r + (k & 7) + sv(r); r = r + ((k >> 9) & 255); k = 0; return r; }
#inline
fn inr(k, r): i64 { r = r + (k & 7) + sv(r); r = r + ((k >> 9) & 255); k = 0; r = r + 1; if (k != 0) { r = 1; } return r; }
#inline
fn ino(x): i64 { var a = x * 3; var b = sv(a); a = a + b; b = b + a * 2; return a + b; }
#inline
fn flg(x): i64 { var f = 3; var r = x + f; f = 0; return r; }
P

# ── C and W: the key fns, all in one program ──
: > "$T/fns"; : > "$T/calls"; : > "$T/ids"
B='var k = load64(p); var r = (k & 255) + sv(3); r = r + ((k >> 8) & 255); '
E='var k = load64(p); var r = (k & 255) + sv(3); r = r + (k & 3); '
key() {   # <id> <what> <body> [<text before the fn>]
    printf '%s\nfn f_%s(p): i64 { %s }\n' "${4:-}" "$1" "$3" >> "$T/fns"
    printf '    row(&f_%s, "%s ", %d);\n' "$1" "$1" $((${#1} + 1)) >> "$T/calls"
    printf '%s|%s\n' "$1" "$2" >> "$T/ids"
}
key control "nothing is wiped" "$B return r;"
key plain "k = 0;" "$B k = 0; return r;"
key one "k = 1;" "$B k = 1; return r;"
key minus "k = -1;" "$B k = -1; return r;"
key named "a const's name" "$B k = ZC; return r;"
key enumed "an enum constant" "$B k = EZ; return r;"
key xor "k ^= k;" "$B k ^= k; return r;"
key and "k &= 0;" "$B k &= 0; return r;"
key copied "k = z;, a local copied over it" "var z = g; $B k = z; return r;"
key chosen "k = if (r > 3) { 0 } else { r };" "$B k = if (r > 3) { 0 } else { r }; return r;"
key several "k, j = two(0);" "var j = load64(p + 8); $B r = r + (j & 7); k, j = two(0); return r;"
key twice "k = 0; k = 0;" "$B k = 0; k = 0; return r;"
key asked "it is read again: if (k != 0)" "$B k = 0; r = r + 1; if (k != 0) { return 1; } return r;"
key turned "... of a key that had two values" "$B k = k ^ load64(p + 8); r = r + (k & 7); k = 0; r = r + 1; if (k != 0) { return 1; } return r;"
key handed "it is read again: j = k;" "var j = load64(p + 8); $B r = r + (j & 7); k = 0; r = r + 1; j = k; return r;"
key reload "another key behind it, wiped too" "$B k = 0; k = load64(p + 8); r = r + (k & 7); k = 0; return r;"
key way_out "on one way out, the key read on the other" "$E if (r > 5) { k = 0; return r; } return r + (k & 7);"
key way_xor "... k ^= k;" "$E if (r > 5) { k ^= k; return r; } return r + (k & 7);"
key way_big "... k = 0x1234567890;" "$E if (r > 5) { k = 0x1234567890; return r; } return r + (k & 7);"
key way_and "... k &= 0;" "$E if (r > 5) { k &= 0; return r; } return r + (k & 7);"
key way_times "... k = k * 0;" "$E if (r > 5) { k = k * 0; return r; } return r + (k & 7);"
key way_mixed "... k ^= k; right behind another store" "$E if (r > 5) { k = k + r; k ^= k; return r; } return r + (k & 7);"
key way_float "... k = 0.0;" "$E if (r > 5) { k = 0.0; return r; } return r + (k & 7);"
key way_tail "... with a tail call behind it" "$E if (r > 5) { k = 0; return h0(r); } k = sv(k & 1); return r + k;"
key way_field "... a field" "var s: P; s.a = load64(p); s.b = 2; s.c = 3; var r = (s.a & 255) + sv(3); r = r + s.b * s.c; if (r > 5) { s.a = 0; return r; } return r + (s.a & 7);"
key way_field_xor "... s.a ^= s.a;" "var s: P; s.a = load64(p); s.b = 2; s.c = 3; var r = (s.a & 255) + sv(3); r = r + s.b * s.c; if (r > 5) { s.a ^= s.a; return r; } return r + (s.a & 7);"
key way_used "... the local is used for something else on the other" "$E if (r > 5) { k = 0; return r; } k = sv(k & 1); return r + k;"
key arms "in each branch" "$E if (r > 5) { r = r + (k & 7); k = 0; } else { r = r + ((k >> 3) & 7); k = 0; } return r;"
key cases "in each case of a switch" "$E switch (r & 3) { case 0: k = 0; r = r + 1; case 1: k = 0; r = 5; case 2: r = 6; k = 0; default: k = 0; } return r;"
key before "before a switch with a table" "$E k = 0; switch (r & 7) { case 0: r = 1; case 1: r = 5; case 2: r = 6; case 3: r = 9; case 4: r = 4; case 5: r = 7; case 6: r = 2; case 7: r = 3; } return r;"
key table_way "read and used again in the first case of a table, left in another" "$E k = 0; switch (r & 7) { case 0: r = r + k; k = sv(r); r = r + k; case 1: return 1; case 2: return 2; case 3: return 3; case 4: return 4; case 5: return 5; case 6: return 6; case 7: return 7; } return r + k;"
key way_moved "on one way out, and code behind it that moves" "$E if (r > 5) { k = 0; store8(p + 32 + (r & 3), flg(r)); return r; } return r + (k & 7);"
key after "in the last round, the call behind the last use" "var k = load64(p); var r = 0; for (var i = 0; i < 3; i += 1) { r = r + (k & 7); if (i == 2) { k = 0; return r; } r = r + sv(r); } return r;"
key loop "at the end of each round" "var i = 0; var r = 0; while (i < 4) { var k = load64(p + i * 8); r = r + (k & 255) + sv(r); r = r ^ ((k >> 9) & 255); k = 0; i = i + 1; } return r;"
key gathered "... of a local that the next round reads" "var i = 0; var r = 0; var k = 0; while (i < 4) { k = k ^ load64(p + i * 8); r = r + (k & 255) + sv(r); r = r + (k & 3); k = 0; i = i + 1; } return r;"
key round "in the last round alone, the call before the key" "var i = 0; var r = 0; while (i < 3) { r = r + sv(r); var k = load64(p + i * 8); r = r + (k & 255); if (i == 2) { k = 0; } i = i + 1; } return r;"
key round_asked "at the end of each round, and read behind it" "var i = 0; var r = 0; while (i < 4) { var k = load64(p + i * 8); r = r + (k & 255) + sv(r); k = k ^ r; r = r + (k & 7); k = 0; r = r + k; i = i + 1; } return r;"
key round_struct "... of a struct that each round fills, or copies" "var i = 0; var r = 0; var q: *P = p; while (i < 4) { var s: P; s.a = load64(p + i * 8); s.b = i; s.c = 1; r = r + (s.a & 255) + sv(r); r = r + (s.a & 7); s.a = 0; r = r + s.a; var t: P = *q; r = r + (t.b & 255) + sv(r); r = r + (t.b & 7) + (t.a & 1); t.a = 0; t.b = 0; t.c = 0; r = r + t.b; i = i + 1; } return r;"
key until "a loop that ends when the key is 0" "var k = load64(p); var r = 0; while (k != 0) { r = r + (k & 255) + sv(r); r = r + (k & 7); k = 0; } return r;"
key break_read "before a return in a loop, and read by it" "var r = 0; var i = 0; var k = load64(p); while (i < 9) { r = r + (k & 255) + sv(r); r = r + (k & 7); i = i + 1; if (r > 9) { k = 0; return r + k; } } return r;"
key break "before a break" "var r = 0; var i = 0; var k = load64(p); while (i < 9) { r = r + (k & 255) + sv(r); r = r + (k & 7); if (r > 9) { k = 0; break; } i = i + 1; } return r + i;"
key step "in a for step" "var r = 0; var k = load64(p); for (var i = 0; i < 2; k = 0) { r = r + (k & 255) + sv(r) + (k & 7); i += 1; } return r;"
key param "a parameter" "return kp(load64(p), 3);" 'fn kp(k, n): i64 { var r = (k & 255) + sv(n); r = r + (k & 7); k = 0; return r; }'
key fields "two fields of a struct" "var s: P; s.a = load64(p); s.b = load64(p + 8); s.c = 3; var r = (s.a & 255) + sv(3); r = r + ((s.b >> 8) & 255) + (s.a & 7); s.a = 0; s.b = 0; return r;"
key inlined "in a replayed #inline body" "var k = load64(p); var r = inl(k, 4); r = r + (k & 7); k = 0; return r;"
key inlined_read "... whose wipe is read, in a loop, with other bodies in its slots" "var r = 0; for (var i = 0; i < 3; i += 1) { r = r + inr(load64(p + i * 8), r); r = r + ino(r); } var q = r * 3; return q + sv(q);"
key inlined_struct "... and a struct that begins with an assignment in them" "var r = 1; r = 2 + inr(load64(p), r); if (r > 900) { var w: P; w.a = r + 1; w.b = r + 2; w.c = r + 3; r = sv(w.a) + w.b * w.c; } return r;"
key inlined_round "... and such a struct in a loop" "var r = 1; for (var i = 0; i < 3; i += 1) { if (i > 5) { r = r + ino(r); } var w: P; w.c = load64(p); w.b = load64(p + 8); w.a = r; r = r + (w.c & 63) + sv(w.a); r = r + (w.c & 7) + (w.b & 7); w.c = 0; w.b = 0; r = r + w.c + w.b; } return r;"
key generic "in a generic's instance" "var x: i32 = 5; return kg<i32>(p, x);" "fn kg<T>(p, x: T): i64 { $B k = 0; return r + sizeof(T); }"
key method "in a method" "var m = M { 4 }; return m.kw(p);" "impl M { fn kw(self, p): i64 { $B k = 0; return r; } }"
key closure "in a closure" "var c = |q| { var k = load64(q); var r = (k & 255) + sv(3); r = r + (k & 7); k = 0; return r; }; return fncall1(c, p);"
key deferred "in a defer" "var k = load64(p); defer { k = 0; } var r = (k & 255) + sv(3); r = r + (k & 7); return r;"
key indirect "a call through a pointer" "var k = load64(p); var fp = &sv; var r = (k & 255) + fncall1(fp, 3); r = r + ((k >> 8) & 255); k = 0; return r;"
key many "eight at once" "var a = load64(p); var b = load64(p + 8); var c = load64(p + 16); var d = load64(p + 24); var e = a; var f = b; var q = c; var s = d; var r = 0; for (var i = 0; i < 3; i += 1) { r = r + (a & 255) + (b & 255) + (c & 255) + (d & 255) + sv(r); r = r + (e & 7) + (f & 7) + (q & 7) + (s & 7); } a = 0; b = 0; c = 0; d = 0; e = 0; f = 0; q = 0; s = 0; return r;"
cat > "$T/tail" <<'P'
fn paint(n): i64 { var w[8192]; var i = 0; while (i < 1024) { store64(&w + i * 8, 0); i = i + 1; } if (n > 0) { paint(n - 1); } return 0; }
fn num(v): i64 {
    var b[24]; var i = 23;
    store8(&b + 23, 10);
    if (v == 0) { i = i - 1; store8(&b + i, 48); }
    while (v > 0) { i = i - 1; store8(&b + i, 48 + v % 10); v = v / 10; }
    syscall(SYS_WRITE, 1, &b + i, 24 - i);
    return 0;
}
# the scan stands in the frame that made the call
fn row(fp, nm, n): i64 {
    var mark[8];
    paint(3); g = 0;
    fncall1(fp, &key);
    var i = 16; var c = 0;
    while (i < 24576) {
        var v = load64(&mark - i); var j = 0;
        while (j < 4) { if (v == load64(&key + j * 8)) { c = c + 1; } j = j + 1; }
        i = i + 8;
    }
    syscall(SYS_WRITE, 1, nm, n);
    return num(c);
}
fn main(): i64 {
P
{ cat "$T/head" "$T/fns" "$T/tail" "$T/calls"; printf '    return 0;\n}\nalloc_init();\nsyscall(SYS_EXIT, main());\n'; } > "$T/keys.cyr"

leg() {   # <driver> <the leg's name> [<variable>]...
    d=$1; nm=$2; shift 2
    rc=0
    env "$@" timeout 60 "$T/cc/$d.emit" < "$T/keys.cyr" > "$T/keys.$nm" 2> "$T/err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/keys.$nm" ]; then
        bad "W $nm: the program does not compile: rc $rc: $(grep -a -m1 error "$T/err" | cut -c1-200)"
        return
    fi
    if ! drv_runs "$d"; then ok "W $nm: the program compiles (it runs on a $(drv "$d" host) alone)"; return; fi
    x=0
    DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/keys.$nm" > "$T/out" 2> /dev/null < /dev/null || x=$?
    rm -f "$T/keys.$nm.exe"
    if [ "$x" != 0 ]; then bad "W $nm: the program ends with $x"; return; fi
    while IFS='|' read -r id what; do
        w=$(tr -d '\r' < "$T/out" | awk -v i="$id" '$1 == i { print $2 }')
        if [ "$id" = control ]; then
            if [ "${w:-0}" -gt 0 ]; then ok "C $nm: a key fn that wipes nothing leaves $w word(s)"
            else bad "C $nm: a key fn that wipes nothing leaves no word: the count sees none"; fi
        elif [ "$w" = 0 ]; then ok "W $nm $id: $what"
        else bad "W $nm $id: $what: ${w:-no answer} word(s) of the key in dead stack"; fi
    done < "$T/ids"
}
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    if [ "$(drv "$d" runs)" != none ]; then
        drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their program is compiled"; skips=$((skips + 1)); }
    fi
    leg "$d" "$(drv "$d" label)" CYRIUS_DCE=0
done
leg main x86-dce CYRIUS_DCE=1
leg main x86-pie CYRIUS_PIE=1
leg main x86.r CYRIUS_RELEASE=1
leg main x86-dce.r CYRIUS_RELEASE=1 CYRIUS_DCE=1
leg main x86-pie.r CYRIUS_RELEASE=1 CYRIUS_PIE=1

# ── O and B: what the picker bars ──
picks() {   # <row> <locals barred> <what> <body> [<text before the fn>]
    { cat "$T/head"; printf '%s\nfn f(p, n): i64 { %s }\nsyscall(SYS_EXIT, f(&key, 3) & 1);\n' "${5:-}" "$4"; } > "$T/o.cyr"
    rc=0
    CYRIUS_REGALLOC_DUMP=1 timeout 60 "$CC" < "$T/o.cyr" > "$T/o" 2> "$T/err" || rc=$?
    n=$(grep -ac '^wz: ' "$T/err" || :)
    if [ "$rc" != 0 ]; then bad "$1: $3: does not compile: $(grep -a -m1 error "$T/err" | cut -c1-200)"
    elif [ "$(grep -ac '^ra:   lidx=' "$T/err")" -lt 5 ]; then bad "$1: the picker names no locals: this row can see nothing"
    elif [ "$n" = "$2" ]; then ok "$1: $3: $n barred"
    else bad "$1: $3: $n barred, want $2"; fi
    # the same of the pass on whole fns: what is said behind the fn's name (by the picker, where the pass leaves the fn alone)
    CYRIUS_FZ=3 CYRIUS_REGALLOC_DUMP=1 timeout 60 "$CC" < "$T/o.cyr" 2> "$T/err" > /dev/null || :
    n=$(LC_ALL=C awk '/^fz: fn /{ f = $NF == "f"; if (f) s = 1 } /^wz: /{ n += f } END { print s ? n + 0 : "no such fn" }' "$T/err")
    if [ "$n" = "$2" ]; then ok "$1.r: $3: $n barred"
    else bad "$1.r: $3: $n barred, want $2"; fi
}
picks "O counter" 0 "a counter set back between two loops" \
    "var r = 0; var i = 0; while (i < n) { r = r + sv(i); i = i + 1; } i = 0; while (i < n) { r = r + sv(i) + i; i = i + 1; } return r;"
picks "O nested" 0 "... at the end of a round, and read at the top of the next" \
    "var r = 0; var i = 0; var j = 0; while (i < 9) { while (i < n) { r = r + sv(i); i = i + 1; } j = j + i; i = 0; if (j > 20) { i = 9; } } return r + i;"
picks "O declared" 0 "one that each round declares, with a way out before its loop" \
    "var r = 0; var j = n; j = 0; while (j < 9) { var i = 0; if (r > 900) { return r; } while (i < n) { r = r + sv(i); i = i + 1; } j = j + i; } return r;"
picks "O stepped" 0 "... whose step is not the last thing of a round" \
    "var r = 0; var i = 0; while (i < n) { r = r + sv(i); i = i + 1; r = r ^ 3; } i = 0; while (i < n) { r = r + sv(i); i = i + 1; r = r ^ 5; } return r;"
picks "O flag" 0 "a flag, which only ever held constants" \
    "var r = 0; var done = 0; var i = 0; while (i < n) { r = r + sv(i); if (r > 9) { done = 1; } i = i + 1; } if (done == 1) { r = r + 1; } done = 0; return r;"
picks "O interpreter" 0 "an accumulator that one case of a table sets to 0" \
    "var r = p & 7; var i = 0; while (i < n) { switch (sv(i) & 7) { case 0: { r = r + 1; } case 1: { r = r + n; } case 2: { r = r ^ i; } case 3: { r = r << 1; } case 4: { r = r & 255; } case 5: { r = r + 3; } case 6: { r = r - n; } default: { r = 0; } } i = i + 1; } return r;"
picks "O factor" 0 "a constant that a multiplication reads" \
    "var r = 0; var x = 0; var i = 0; while (i < n) { x = sv(i); r = r + x; x = 5; r = r + sv(r); r = r * x; i = i + 1; } return r;"
picks "O no_call" 0 "a wiped local that no call meets" \
    "var k = load64(p); var r = (k & 255) + ((k >> 8) & 255); r = r + (k & 7); k = 0; return r + sv(r);"
picks "O no_call_table" 0 "... with a table while it lives" \
    "var k = load64(p); var r = k & 255; switch (r & 7) { case 0: r = 1; case 1: r = 5; case 2: r = 6; case 3: r = 9; case 4: r = 4; case 5: r = 7; case 6: r = 2; case 7: r = 3; } r = r + (k & 7); k = 0; return r;"
picks "O moved" 0 "a flag of an #inline body that is an operand, whose code moves" \
    "var r = 0; var i = 0; while (i < n) { r = r + sv(r); store8(p + i, flg(i)); i = i + 1; } return r;"
picks "B alone" 1 "a wipe among six locals" \
    "var k = load64(p); var a = 1; var b = n; var c = sv(1); var i = 0; while (i < n) { a = a + sv(b) + (k & 7); b = b + a; c = c + b; i = i + 1; } k = 0; return a + b + c;"
picks "B field" 1 "a wiped field of a struct whose others are counters" \
    "var s: P; s.a = load64(p); s.b = 0; s.c = 1; while (s.b < n) { s.c = s.c + sv(s.b) + (s.a & 7); s.b = s.b + 1; } s.a = 0; return s.c + s.b;"

CYRIUS_RELEASE=0 CYRIUS_REGALLOC_DUMP=1 "$CC" < src/main.cyr 2> "$T/err" > /dev/null || :
n=$(grep -ac '^wz: ' "$T/err" || :); a=$(grep -ac '^ra:   lidx=' "$T/err" || :)
if [ "$a" -lt 8000 ]; then bad "N: the picker names $a locals of src/main.cyr: this row can see nothing"
elif [ "$((n * 40))" -gt "$a" ]; then bad "N: $n of $a locals of the compiler's own source are barred, more than 2.5 %"
else ok "N: $n of $a locals of the compiler's own source are barred"; fi
CYRIUS_RELEASE=1 CYRIUS_REGALLOC_DUMP=1 "$CC" < src/main.cyr 2> "$T/err" > /dev/null || :
n=$(grep -ac '^wz: ' "$T/err" || :)
if [ "$n" = 0 ]; then bad "N.r: the pass bars no local of src/main.cyr: this row can see nothing"
elif [ "$((n * 40))" -gt "$a" ]; then bad "N.r: the pass bars $n of $a locals of the compiler's own source, more than 2.5 %"
else ok "N.r: the pass bars $n of $a locals of the compiler's own source"; fi

echo
floor=568   # 53 wipes and the control on 10 legs that run here, 2 that compile, 12 of the picker's and 12 of the pass's, 2 of the compiler
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
echo "PASS: $G — $GATE_ROWS rows: a wiped local leaves no word of its key, and ordinary code keeps its registers"
