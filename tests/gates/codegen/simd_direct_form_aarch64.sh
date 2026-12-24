#!/bin/sh
# simd_direct_form_aarch64.sh — 6.8.2: a value form on vector locals is one NEON operation on aarch64, as it is one packed
# operation on x86 (simd_direct_form.sh): docs/development/issues/archived/2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md.
#
# WHY. `f32v4_mul(a, b)`, one `mulps` on x86, was the batch kernel on aarch64: three addresses stored in the frame, a loop
# of one turn loading both operands through them, the result stored through the third and loaded back. A fn that is one
# such product was 43 instructions, and the f32v4 column product cost more than the scalar one. Five things hold it at
# the operation it names: the direct form (`_vq_direct`), a parameter's dead copy taken out of the code (EPROV_HARVEST),
# the store of a result nothing reads from memory taken out with it (`_a64_dead_stores`), no load of a vector v0 still
# holds (`_vr_has`), and a parameter's copy that leaves v0 alone (EVEC_ARG), all in src/backend/aarch64/emit.cyr.
#
# ROWS. aarch64 code from src/main_aarch64.cyr, read by llvm-objdump (FAIL by name without it).
#   (1) the issue's vm.cyr: one `fmul v0.4s, v0.4s, v1.4s`, no branch back, no address of a local, 14 instructions at most,
#       and one store of the result, into `c`.
#   (2) 32 bytes: four loads, two `fadd .2d`, two stores, in that order (every load before the first store, for the
#       destination may be an operand), written out; the same loads and operations, and no store, through the value form.
#   (3) each operation of each lane width, over 16 and 32 bytes: its instruction, the first operand first.
#   (4) a vector just stored is not loaded: as the first operand, as the second (then the operands keep their order), as
#       both, and by `return`.
#   (5) lanes read through inlined readers: one load each, no copy of the vector, no address.
#   (6) controls: a 16-lane batch and `&global` operands keep the kernel's loop.
#   (7) a frame past 256 bytes: the copies go there too (each access counts by the bytes it moves).
#   (8) the values: tests/tcyr/crossos/simd_inline_param_provenance.tcyr under qemu-aarch64, plain, under CYRIUS_BOUNDS=1 and
#       under CYRIUS_REGALLOC_PICKER_CAP=0 (pi and ecb run it on the hardware), and the probe's own.
#   (9) Mach-O arm64: vm is the same words.
#   (10) an accumulator's turn, `a = f64v2_mul(a, h);` twice: 7 vector instructions, for the second statement finds `a` in
#       v0, as its first operand or as its second (which stays the second); 32 bytes; and past 256 bytes, 4,095 and 64 KiB.
#   (11) a result nothing reads from memory has no store: one operation's inside another's argument, a body's two, one
#       vector stored twice; where the code after it branches the store is a NOP.
#   (12) controls, the store stays: a lane stored over it, a lane or an address read, a vector of the caller's own
#       written in an argument.
#   (13) the reader of the code misses no use of x29, one no emitter makes today either: compilers built here whose
#       address of a local comes from a copy of x29, one stored and loaded back, added by a madd or moved through a v
#       register, and whose lane load has x29 as its index, keep every copy and store before it (`_a64_names_w`).
#
# mutant: kernel_again src/backend/aarch64/emit.cyr - "var _BACKEND_VEC_IN_PLACE = 1;" => "var _BACKEND_VEC_IN_PLACE = 0;" -> "(1) vm"
# mutant: store_between_loads src/backend/aarch64/emit.cyr _vq_direct "    _vq_op(S, op, dbl, 0, a, b);\n" => "    _vq_op(S, op, dbl, 0, a, b);\n    if (n == 2) { _vq_mv(S, 0, 0, 1, _F64V_DISP(dst_li)); _vq_mv(S, 1, b, 2, _F64V_DISP(b_li)); }\n" -> "(2)"
# mutant: sub_for_add src/backend/aarch64/emit.cyr _vq_op "var w = 0x4E20D400;" => "var w = 0x4EA0D400;" -> "(3)"
# mutant: operands_swapped src/backend/aarch64/emit.cyr _vq_direct "_vq_op(S, op, dbl, 0, a, b);" => "_vq_op(S, op, dbl, 0, b, a);" -> "(3)"
# mutant: held_reloaded src/backend/aarch64/emit.cyr _vr_has "if (li != _vr_li || n > _vr_n) { return 0; }" => "return 0;" -> "(4)"
# mutant: far_counts_32 src/backend/aarch64/emit.cyr _a64_addr_names "_a64_over(at + ((w >> 10) & 0xFFF) * z, z, disp, nb)" => "_a64_over(at, 32, disp, nb)" -> "(7)"
# mutant: write_unseen src/backend/aarch64/emit.cyr EFLSTORE "    _prov_kill(idx);\n" => "" -> "(8)"
# mutant: harvest_twice src/backend/aarch64/emit.cyr EPROV_HARVEST "    _prov_reset();\n" => "" -> "(8)"
# mutant: landing_keeps_v0 src/common/util.cyr _kfold_reset " _vr_cp = 0 - 1;" => "" -> "(8)"
# mutant: address_unread src/backend/aarch64/emit.cyr _a64_names_w "if ((w & 0x7FC00000) == 0x51000000) { return _a64_addr_names(q, e, w & 31, 0 - ((w >> 10) & 0xFFF), disp, nb); }\n        return 1;" => "return 0;" -> "(8)"
# mutant: far_address_unread src/backend/aarch64/emit.cyr _a64_names_w "if (k < 0) { return 1; }" => "return 0;" -> "(8)"
# mutant: held_read_unseen src/backend/aarch64/emit.cyr EFLLOAD_F64V2_PAIR "    _prov_read(idx);   # first" => "    # first" -> "(8)"
# mutant: held_read_unseen_32 src/backend/aarch64/emit.cyr EFLLOAD_F64V4_PAIR "    _prov_read(idx);   # first, as above\n" => "" -> "(8)"
# mutant: first_read_unseen src/backend/aarch64/emit.cyr _vq_direct "    _prov_read(a_li);\n" => "" -> "(8)"
# mutant: second_read_unseen src/backend/aarch64/emit.cyr _vq_direct "    _prov_read(b_li);\n" => "" -> "(8)"
# mutant: lane_width src/backend/aarch64/emit.cyr EVLANE_LD "if (w == 2) { sz = 1; }" => "if (w == 2) { sz = 2; }" -> "(8)"
# mutant: copy_through_v0 src/backend/aarch64/emit.cyr EVEC_ARG "if (_vr_live(S) == 0) { return 0; }" => "return 0;" -> "(10) acc:"
# mutant: far_copy_unknown src/backend/aarch64/emit.cyr _vr_keeps "    if ((w & 0xFFC003FF) == 0xD10003A9 || w == 0xCB0903A9) { return 1; }" => "" -> "(10) acc_far:"
# mutant: farther_copy_unknown src/backend/aarch64/emit.cyr _vr_keeps "    if ((w & 0xDF80001F) == 0xD2800009) { return 1; }" => "" -> "(10) acc_64k:"
# mutant: slot_written_unseen src/backend/aarch64/emit.cyr _vr_live "    if (_a64_names(_vr_cp, c, c, c, _F64V_DISP(_vr_li), 16 * _vr_n) == 1) { return 0; }\n" => "" -> "(8)"
# mutant: dead_result_kept src/backend/aarch64/emit.cyr _a64_dead_stores "if (_vr_w <= win_s) { return 0; }" => "return 0;" -> "(11) chain:"
# mutant: far_result_kept src/backend/aarch64/emit.cyr _a64_vst "    if (p + 4 >= e) { return q; }" => "    return q;" -> "(10) acc_far:"
# mutant: own_store_a_read src/backend/aarch64/emit.cyr _a64_unread "if (t == q || _vst_d != disp || _vst_nb != nb) {" => "if (1 == 1) {" -> "(11)"
# mutant: callers_vector_lost src/backend/aarch64/emit.cyr _a64_dead_store "_vst_nb - 1, 0) < lo" => "_vst_nb - 1, 0) < 0" -> "(12) argw:"
# mutant: half_asked src/backend/aarch64/emit.cyr _a64_unread "_a64_names_w(q, e, disp, nb)" => "_a64_names_w(q, e, disp, 16)" -> "(12) lane:"
# mutant: move_over_landing src/backend/aarch64/emit.cyr _a64_movable "    if (_fx_lbl >= q) { return 0; }\n" => "" -> "(8)"
# mutant: move_a_call src/backend/aarch64/emit.cyr _a64_movable "if (w != 0xD503201F) { return 0; }" => "" -> "(8)"
# mutant: base_copied_unseen src/backend/aarch64/emit.cyr _a64_names_w "if ((w & 31) != 31) { return 1; }" => "" -> "(13) copied:"
# mutant: base_stored_unseen src/backend/aarch64/emit.cyr _a64_fp_goes "        if ((w & 31) == 29) { return 1; }\n        return 0;" => "        return 0;" -> "(13) stored:"
# mutant: base_added_unseen src/backend/aarch64/emit.cyr _a64_fp_goes "if (((w >> 10) & 31) == 29) { return 1; } }\n    if ((w & 0x5F20FC00)" => "}\n    if ((w & 0x5F20FC00)" -> "(13) added:"
# mutant: base_in_v_unseen src/backend/aarch64/emit.cyr _a64_fp_goes "if ((w & 31) == 29 || ((w >> 5) & 31) == 29) { return 1; }" => "" -> "(13) in_v:"
# mutant: base_index_unseen src/backend/aarch64/emit.cyr _a64_fp_goes "if (((w >> 16) & 31) == 29) { return 1; }" => "" -> "(13) index:"
# CHANGELOG [6.8.2]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
cd "$R" || { echo "FAIL: simd_direct_form_aarch64: cannot cd to $R"; exit 1; }
G=simd_direct_form_aarch64
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_REGALLOC_PICKER_CAP CYRIUS_MACHO_ARM
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$R/tests/gates/gate.inc"
ulimit -c 0 2> /dev/null
command -v llvm-objdump > /dev/null 2>&1 || { echo "FAIL: $G: llvm-objdump is not installed - aarch64 code cannot be read"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
"$CC" < src/main_aarch64.cyr > "$T/cca" 2> "$T/cca.err" && [ -s "$T/cca" ] \
    || { echo "FAIL: $G: the aarch64 cross compiler does not build"; sed -n 1,3p "$T/cca.err"; exit 1; }
chmod +x "$T/cca"
ROW=tests/tcyr/crossos/simd_inline_param_provenance.tcyr
N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$ROW") || true
[ "$N" -ge 86 ] || { echo "FAIL: $G: only $N rows in $ROW (floor 86) - rows were lost"; exit 1; }

# comp <name>: $T/<name>.cyr for aarch64, with its symbols. The float register class is off: the rows are about the frame.
comp() { CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_SYMS="$T/$1.syms" "$T/cca" < "$T/$1.cyr" > "$T/$1" 2> "$T/$1.err" && [ -s "$T/$1" ]; }
# fdis <fn> <binary>: its instructions, `<address>: <word> <mnemonic> <operands>`, one a line, spaces single
fdis() {
    set -- "$1" "$2" $(awk -v f="$1" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2.syms")
    [ $# = 4 ] || return 0
    llvm-objdump -d --start-address=0x$3 --stop-address=0x$4 "$2" 2> /dev/null | grep -E '^ *[0-9a-f]+:' | tr -s ' \t' ' ' | sed 's/^ //'
}
# count <fn> <binary> <pattern over "mnemonic operands">
count() { fdis "$1" "$2" | cut -d' ' -f3- | grep -cE "$3" || true; }
# backs <fn> <binary>: its branches back
backs() {
    fdis "$1" "$2" | awk '$3 ~ /^(b|b\..*|cbn?z|tbn?z)$/ { a = $1; sub(/:$/, "", a); t = ""
        for (i = 4; i <= NF; i++) if ($i ~ /^0x[0-9a-f]+$/) t = substr($i, 3)
        while (length(t) < length(a)) t = "0" t; if (t < a) n++ } END { print n + 0 }'
}
# shape <fn> <binary>: its vector moves and operations as letters, L a load from the frame, S a store there, O an operation
shape() {
    fdis "$1" "$2" | cut -d' ' -f3- | awk '/^ldu?r q/ { s = s "L" } /^stu?r q/ { s = s "S" } /^f(add|sub|mul|div) v/ { s = s "O" } END { print s }'
}

# ── row 1: the issue's program ──────────────────────────────────────────────────────────────────
cat > "$T/vm.cyr" <<'PROBE'
include "lib/simd.cyr"
fn vm(a: f32v4, b: f32v4): f32v4 { var c: f32v4 = f32v4_mul(a, b); return c; }
fn after(): i64 { return 0; }
fn main(): i64 { var x: f32v4 = f32v4_splat(0x3F800000); var y: f32v4 = vm(x, x); return load32(&y) & 255; }
syscall(60, main());
PROBE
if comp vm; then
    n=$(fdis vm "$T/vm" | wc -l | tr -d ' ')
    m=$(count vm "$T/vm" '^fmul v0\.4s, v0\.4s, v1\.4s$')
    b=$(backs vm "$T/vm")
    a=$(count vm "$T/vm" '^sub x[0-9]+, x29')
    s=$(shape vm "$T/vm")
    if [ "$n" -gt 0 ] && [ "$n" -le 14 ] && [ "$m" = 1 ] && [ "$b" = 0 ] && [ "$a" = 0 ]; then ok "(1) vm: one fmul v0.4s in $n instructions, no loop, no address"
    else bad "(1) vm: $n instructions (want 1..14), $m fmul v0.4s (1), $b branches back (0), $a addresses of a local (0)"; fi
    if [ "$s" = SSLLOS ]; then ok "(1) vm: the result is stored once"
    else bad "(1) vm: vector moves and operations '$s' (want SSLLOS: the arguments' stores, two loads, the operation, one store)"; fi
else
    bad "(1) vm.cyr does not compile for aarch64: $(grep -m1 '^error' "$T/vm.err")"
fi

# ── rows 2 - 7: one fn a shape ──────────────────────────────────────────────────────────────────
cat > "$T/p.cyr" <<'PROBE'
include "lib/simd.cyr"
var GA: i64[16];
var GB: i64[16];
var GD: i64[16];
fn wide(a: f64v4, b: f64v4): f64v4 { return f64v4_add(a, b); }
fn wide_w(a: f64v4, b: f64v4): f64v4 { var r: f64v4; f64v_add(&r, &a, &b, 4); return r; }
fn d_add(a: f64v2, b: f64v2): f64v2 { return f64v2_add(a, b); }
fn d_sub(a: f64v2, b: f64v2): f64v2 { return f64v2_sub(a, b); }
fn d_mul(a: f64v2, b: f64v2): f64v2 { return f64v2_mul(a, b); }
fn d_div(a: f64v2, b: f64v2): f64v2 { return f64v2_div(a, b); }
fn s_add(a: f32v4, b: f32v4): f32v4 { return f32v4_add(a, b); }
fn s_sub(a: f32v4, b: f32v4): f32v4 { return f32v4_sub(a, b); }
fn s_mul(a: f32v4, b: f32v4): f32v4 { return f32v4_mul(a, b); }
fn q_div(a: f64v4, b: f64v4): f64v4 { return f64v4_div(a, b); }
fn o_sub(a: f32v8, b: f32v8): f32v8 { var r: f32v8; f32v_sub(&r, &a, &b, 8); return r; }
fn held_a(a: f64v2, b: f64v2): f64v2 { var t: f64v2; var r: f64v2; f64v_mul(&t, &a, &b, 2); f64v_sub(&r, &t, &b, 2); return r; }
fn held_b(a: f64v2, b: f64v2): f64v2 { var t: f64v2; var r: f64v2; f64v_mul(&t, &a, &b, 2); f64v_sub(&r, &b, &t, 2); return r; }
fn held_2(a: f64v4): f64v4 { var t: f64v4; var r: f64v4; f64v_mul(&t, &a, &a, 4); f64v_add(&r, &t, &t, 4); return r; }
fn lanes(a: f64v4): i64 { return f64v4_lane0(a) ^ f64v4_lane1(a) ^ f64v4_lane3(a); }
fn batch(): i64 { f32v_add(&GD, &GA, &GB, 16); return 0; }
fn globals(): i64 { f64v_add(&GD, &GA, &GB, 2); return 0; }
fn far(n, a: f64v2, b: f64v2): f64v2 {
    var pad: i64[40];
    store64(&pad + n * 8, 7);
    var t: f64v2 = f64v2_add(a, b);
    var u: f64v2 = f64v2_mul(b, t);
    var w: f64v2 = f64v2_sub(u, t);
    return w;
}
fn main(): i64 {
    var k = 0;
    while (k < 16) { store32(&GA + k * 4, 0x3F800000); store32(&GB + k * 4, 0x40000000); k = k + 1; }
    batch();
    var bad = 0;
    k = 0;
    while (k < 16) { if (load32(&GD + k * 4) != 0x40400000) { bad = 1; } k = k + 1; }
    var one: i64 = f64_from(1);
    var two: i64 = f64_from(2);
    var three: i64 = f64_from(3);
    var four: i64 = f64_from(4);
    store64(&GA, one); store64(&GA + 8, two); store64(&GB, one); store64(&GB + 8, two);
    globals();
    if (load64(&GD) != two) { bad = bad | 2; }
    var a: f64v4 = f64v4_make(one, two, one, two);
    var r: f64v2 = far(1, f64v2_make(one, two), f64v2_make(two, two));   # b * (a + b) - (a + b): 3, 4
    if (load64(&r) != three) { bad = bad | 4; }
    if (load64(&r + 8) != four) { bad = bad | 8; }
    if (lanes(a) != one ^ two ^ two) { bad = bad | 16; }
    return bad;
}
syscall(60, main());
PROBE
if comp p; then
    while read -r f sh; do
        s=$(shape $f "$T/p"); b=$(backs $f "$T/p")
        if [ "$s" = "$sh" ] && [ "$b" = 0 ]; then ok "(2) $f: four loads, two operations, every load before a store, no loop ($s)"
        else bad "(2) $f: vector moves and operations '$s' (want $sh: the arguments' stores, then every load before a store), $b branches back"; fi
    done <<'WANT'
wide SSSSLLLLOO
wide_w SSSSLLLLOOSS
WANT
    while read -r f op l n; do
        c=$(count $f "$T/p" "^$op v0\\.$l, v0\\.$l, v$n\\.$l\$")
        t=$(count $f "$T/p" '^f(add|sub|mul|div) v'); b=$(backs $f "$T/p")
        if [ "$c" = 1 ] && [ "$t" = "$n" ] && [ "$b" = 0 ]; then ok "(3) $f: $op v0.$l, v0.$l, v$n.$l"
        else bad "(3) $f: $c of $op v0.$l, v0.$l, v$n.$l (want 1), $t vector operations (want $n), $b branches back (0)"; fi
    done <<'WANT'
d_add fadd 2d 1
d_sub fsub 2d 1
d_mul fmul 2d 1
d_div fdiv 2d 1
s_add fadd 4s 1
s_sub fsub 4s 1
s_mul fmul 4s 1
wide fadd 2d 2
q_div fdiv 2d 2
o_sub fsub 4s 2
WANT
    s=$(shape held_a "$T/p"); c=$(count held_a "$T/p" '^fsub v0\.2d, v0\.2d, v1\.2d$')
    if [ "$s" = SSLLOSLOS ] && [ "$c" = 1 ]; then ok "(4) held_a: the first operand is read in v0, the result returned from it"
    else bad "(4) held_a: '$s' (want SSLLOSLOS), $c of fsub v0, v0, v1 (1)"; fi
    s=$(shape held_b "$T/p"); c=$(count held_b "$T/p" '^fsub v0\.2d, v1\.2d, v0\.2d$')
    if [ "$s" = SSLLOSLOS ] && [ "$c" = 1 ]; then ok "(4) held_b: the second operand is read in v0, and stays the second"
    else bad "(4) held_b: '$s' (want SSLLOSLOS), $c of fsub v0, v1, v0 (1)"; fi
    s=$(shape held_2 "$T/p")
    if [ "$s" = SSLLOOSSOOSS ]; then ok "(4) held_2: 32 bytes held, both operands: no load"
    else bad "(4) held_2: '$s' (want SSLLOOSSOOSS)"; fi
    s=$(shape lanes "$T/p"); a=$(count lanes "$T/p" '^sub x[0-9]+, x29'); l=$(count lanes "$T/p" '^ldur x[0-9]+, \[x29')
    if [ "$s" = SS ] && [ "$a" = 0 ] && [ "$l" = 3 ]; then ok "(5) lanes: three loads of a word, no copy and no address"
    else bad "(5) lanes: vector moves '$s' (want SS, the argument's), $a addresses (0), $l loads of a word (3)"; fi
    for f in batch globals; do
        b=$(backs $f "$T/p")
        if [ "$b" = 1 ]; then ok "(6) $f: the kernel's loop"
        else bad "(6) $f: $b branches back (want 1: no operand is a vector local, or the count is a batch's)"; fi
    done
    # far: the arguments stored; two loads and the store of t; one load, t in v0, and the store of u; one, and w's
    s=$(shape far "$T/p"); nl=$(printf '%s' "$s" | tr -cd L | wc -c | tr -d ' '); ns=$(printf '%s' "$s" | tr -cd S | wc -c | tr -d ' ')
    if [ "$nl" = 4 ] && [ "$ns" = 5 ]; then ok "(7) far: no copy of a parameter past 256 bytes, no store of a result but its own (4 loads, 5 stores)"
    else bad "(7) far: '$s', $nl vector loads (want 4) and $ns stores (want 5): a parameter's dead copy or a dead result stays"; fi
else
    bad "(2) the probe does not compile for aarch64: $(grep -m1 '^error' "$T/p.err")"
fi

# ── rows 10 - 12: what one statement leaves in v0 for the next, and the results nothing reads ───
cat > "$T/q.cyr" <<'PROBE'
include "lib/simd.cyr"
fn acc(n, a: f64v2, h: f64v2): f64v2 { var i = 0; while (i < n) { a = f64v2_mul(a, h); a = f64v2_mul(a, h); i = i + 1; } return a; }
fn acc_2nd(n, a: f64v2, h: f64v2): f64v2 { var i = 0; while (i < n) { a = f64v2_sub(h, a); a = f64v2_sub(h, a); i = i + 1; } return a; }
fn acc_32(n, a: f64v4, h: f64v4): f64v4 { var i = 0; while (i < n) { a = f64v4_mul(a, h); a = f64v4_sub(h, a); i = i + 1; } return a; }
fn acc_far(n, x: f64v2, h: f64v2): f64v2 {
    var pad: i64[60]; store64(&pad + n * 8, 1);
    var a: f64v2 = f64v2_add(x, h); var i = 0;
    while (i < n) { a = f64v2_mul(a, h); a = f64v2_sub(x, a); a = f64v2_sub(h, a); i = i + 1; }
    return a;
}
fn acc_4095(n, x: f64v2, h: f64v2): f64v2 {
    var pad: i64[600]; store64(&pad + n * 8, 1);
    var a: f64v2 = f64v2_add(x, h); var i = 0;
    while (i < n) { a = f64v2_mul(a, h); a = f64v2_sub(x, a); a = f64v2_sub(h, a); i = i + 1; }
    return a;
}
fn acc_64k(n, x: f64v4, h: f64v4): f64v4 {
    var pad[70000]; store64(&pad + n * 8, 1);
    var a: f64v4 = f64v4_add(x, h); var i = 0;
    while (i < n) { a = f64v4_mul(a, h); a = f64v4_sub(h, a); i = i + 1; }
    return a;
}
fn chain(a: f32v4, b: f32v4, c: f32v4): f32v4 { return f32v4_add(f32v4_mul(a, b), c); }
#inline
fn two_b(a: f64v2): f64v2 { var t: f64v2; var r: f64v2; f64v_mul(&t, &a, &a, 2); f64v_add(&r, &t, &a, 2); return r; }
fn two(a: f64v2): f64v2 { return two_b(a); }
#inline
fn twice_b(a: f64v2, b: f64v2): f64v2 { var t: f64v2; f64v_sub(&t, &a, &b, 2); f64v_mul(&t, &t, &b, 2); return t; }
fn twice(a: f64v2, b: f64v2): f64v2 { return twice_b(a, b); }
#inline
fn branch_b(a: f64v2, c): i64 { var r: f64v2; f64v_add(&r, &a, &a, 2); if (c == 1) { return 5; } return 6; }
fn branch(a: f64v2, c): i64 { return branch_b(a, c); }
#inline
fn put_b(a: f64v2): f64v2 { var r: f64v2; f64v_add(&r, &a, &a, 2); store64(&r, 5); return r; }
fn put(a: f64v2): f64v2 { return put_b(a); }
#inline
fn lane_b(a: f64v4): i64 { var r: f64v4; f64v_add(&r, &a, &a, 4); return load64(&r + 24); }
fn lane(a: f64v4): i64 { return lane_b(a); }
#inline
fn addr_b(a: f64v4, k): i64 { var r: f64v4; f64v_add(&r, &a, &a, 4); return load64(&r + k); }
fn addr(a: f64v4, k): i64 { return addr_b(a, k); }
fn k1(a: f64v2, k): i64 { return load64(&a) + k; }
fn argw(x: f64v2): f64v2 { var z: f64v2; var k = k1(x, f64v_add(&z, &x, &x, 2) * 0 + 1); return z; }
fn after(): i64 { return 0; }
fn main(): i64 {
    var i1: i64 = f64_from(1); var i2: i64 = f64_from(2); var i3: i64 = f64_from(3); var i4: i64 = f64_from(4);
    var a: f64v2 = f64v2_make(i3, i1);
    var h: f64v2 = f64v2_make(i2, i1);
    var q: f64v4 = f64v4_make(i3, i1, i2, i4);
    var g: f64v4 = f64v4_make(i2, i1, i1, i1);
    var bad = 0;
    var r: f64v2 = acc(2, a, h);                       # 3 * 2^4
    if (load64(&r) != f64_from(48) || load64(&r + 8) != i1) { bad = bad | 1; }
    r = acc_2nd(1, a, h);                              # h - (h - a) = a
    if (load64(&r) != i3 || load64(&r + 8) != i1) { bad = bad | 1; }
    r = acc_far(1, a, h);                              # h - (x - (x + h) * h): 2 - (3 - 10), 1 - (1 - 2)
    if (load64(&r) != f64_from(9) || load64(&r + 8) != i2) { bad = bad | 2; }
    r = acc_4095(1, a, h);
    if (load64(&r) != f64_from(9) || load64(&r + 8) != i2) { bad = bad | 4; }
    var w: f64v4 = acc_32(1, q, g);                    # g - q * g: 2 - 6, 1 - 1, 1 - 2, 1 - 4
    if (load64(&w) != f64_from(0 - 4) || load64(&w + 24) != f64_from(0 - 3)) { bad = bad | 8; }
    w = acc_64k(1, q, g);                              # g - (q + g) * g: 2 - 10, .., 1 - 5
    if (load64(&w) != f64_from(0 - 8) || load64(&w + 24) != f64_from(0 - 4)) { bad = bad | 8; }
    r = two(a);                                        # 9 + 3
    if (load64(&r) != f64_from(12) || load64(&r + 8) != i2) { bad = bad | 16; }
    r = twice(a, h);                                   # (3 - 2) * 2, 0
    if (load64(&r) != i2 || load64(&r + 8) != 0) { bad = bad | 16; }
    if (branch(a, 1) * 10 + branch(a, 0) != 56) { bad = bad | 32; }
    r = put(a);
    if (load64(&r) != 5 || load64(&r + 8) != i2) { bad = bad | 64; }
    if (lane(q) != f64_from(8) || addr(q, 16) != i4) { bad = bad | 64; }
    r = argw(a);
    if (load64(&r) != f64_from(6) || load64(&r + 8) != i2) { bad = bad | 64; }
    return bad;
}
syscall(60, main());
PROBE
if comp q; then
    while read -r w f sh what; do
        s=$(shape $f "$T/q"); b=$(backs $f "$T/q"); n=0
        case $f in acc*) n=1 ;; esac
        if [ "$s" = "$sh" ] && [ "$b" = $n ]; then ok "($w) $f: $what ($s)"
        else bad "($w) $f: vector moves and operations '$s' (want $sh: $what), $b branches back ($n)"; fi
    done <<'WANT'
10 acc SSLLOSLOSL 7 vector instructions a turn, the second statement loads h alone
10 acc_2nd SSLLOSLOSL the same with the accumulator as the second operand
10 acc_32 SSSSLLLLOOSSLLOOSSLL 32 bytes, two loads for the second statement
10 acc_far SSLLOSLLOSLOSLOSL past 256 bytes
10 acc_4095 SSLLOSLLOSLOSLOSL past 4,095 bytes
10 acc_64k SSSSLLLLOOSSLLLLOOSSLLOOSSLL past 64 KiB
11 chain SSSLLOLO a product inside a sum: no store, one load for the sum
11 two SLOLO a body's own two results
11 twice SSLLOLO one vector stored twice
12 put SLOSL a lane stored over it, then the whole returned
12 lane SSLLOOSS a lane of its second half read
12 addr SSLLOOSS read through its address
12 argw SLSLOSL a vector of the caller's own, written in an argument
WANT
    c=$(count acc_2nd "$T/q" '^fsub v0\.2d, v1\.2d, v0\.2d$')
    if [ "$c" = 1 ]; then ok "(10) acc_2nd: the operand in v0 stays the second"
    else bad "(10) acc_2nd: $c of fsub v0.2d, v1.2d, v0.2d (want 1)"; fi
    s=$(shape branch "$T/q")
    c=$(fdis branch "$T/q" | cut -d' ' -f3- | awk '/^fadd v/ { on = 1; next } on { print; exit }')
    if [ "$s" = SLO ] && [ "$c" = nop ]; then ok "(11) branch: the store where the code after it branches is a NOP"
    else bad "(11) branch: '$s' (want SLO), '$c' after the operation (want nop)"; fi
else
    bad "(10) the probe does not compile for aarch64: $(grep -m1 '^error' "$T/q.err")"
fi

# ── row 8: the values ───────────────────────────────────────────────────────────────────────────
Q=""
for q in qemu-aarch64 qemu-aarch64-static; do command -v "$q" > /dev/null 2>&1 && { Q=$q; break; }; done
if [ -z "$Q" ]; then
    echo "  (8) NOT RUN: no qemu-aarch64 here (pi and ecb run $ROW)"
else
    if [ -s "$T/p" ]; then
        chmod +x "$T/p"
        rc=0; (cd "$T" && timeout 30 "$Q" "$T/p") || rc=$?
        if [ "$rc" = 0 ]; then ok "(8) the probe's values"; else bad "(8) the probe exits $rc, want 0 (1 batch, 2 globals, 4 / 8 far, 16 lanes)"; fi
    fi
    if [ -s "$T/q" ]; then
        chmod +x "$T/q"
        rc=0; (cd "$T" && timeout 30 "$Q" "$T/q") || rc=$?
        if [ "$rc" = 0 ]; then ok "(8) the values of rows 10 - 12"
        else bad "(8) rows 10 - 12: the probe exits $rc, want 0 (1 acc, 2 far, 4 past 4,095, 8 32 bytes, 16 two / twice, 32 branch, 64 the controls)"; fi
    fi
    for e in CYRIUS_BOUNDS=0 CYRIUS_BOUNDS=1 CYRIUS_REGALLOC_PICKER_CAP=0; do
        if env "$e" "$T/cca" < "$ROW" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
            chmod +x "$T/row"
            rc=0; out=$(cd "$T" && timeout 120 "$Q" "$T/row" 2>&1) || rc=$?
            last=$(printf '%s\n' "$out" | tail -1)
            if [ "$rc" = 0 ] && printf '%s' "$last" | grep -q " passed, 0 failed"; then ok "(8) $e $(basename "$ROW"): $last"
            else bad "(8) $e $(basename "$ROW"): exit $rc, $last"; printf '%s\n' "$out" | grep 'FAIL' | head -3; fi
        else
            bad "(8) $ROW does not compile for aarch64 under $e: $(grep -m1 '^error' "$T/row.err")"
        fi
    done
fi

# ── row 13: x29's value taken where the reader of the code does not follow it ───────────────────
# later <way> <fn of row 12> <old> <new>: a compiler whose emitter writes <new> where src/backend/aarch64/emit.cyr has <old>
mkdir -p "$T/w" && cp -r src lib "$T/w/"
later() {
    n=$(grep -cF "$3" src/backend/aarch64/emit.cyr) || true
    if [ "$n" != 1 ]; then bad "(13) $1: '$3' is in src/backend/aarch64/emit.cyr $n times (want 1): the row's emitter cannot be written"; return 0; fi
    OLD=$3 NEW=$4 awk '{ i = index($0, ENVIRON["OLD"]); if (i) $0 = substr($0, 1, i - 1) ENVIRON["NEW"] substr($0, i + length(ENVIRON["OLD"])); print }' \
        src/backend/aarch64/emit.cyr > "$T/w/src/backend/aarch64/emit.cyr"
    rm -f "$T/ccb" "$T/b"
    if (cd "$T/w" && "$CC" < src/main_aarch64.cyr) > "$T/ccb" 2> "$T/b.err" && [ -s "$T/ccb" ] && chmod +x "$T/ccb" \
        && CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_SYMS="$T/b.syms" "$T/ccb" < "$T/q.cyr" > "$T/b" 2> "$T/b.err" && [ -s "$T/b" ]; then
        s=$(shape "$2" "$T/b")
        if [ "$s" = SSLLSSLLOOSS ]; then ok "(13) $1: $2 keeps its parameter's copy and its result's store"
        else bad "(13) $1: $2's vector moves and operations '$s' (want SSLLSSLLOOSS: the copy and the store stay)"; fi
    else
        bad "(13) $1: that compiler does not build, or the probe with it: $(grep -m1 '^error' "$T/b.err")"; return 0
    fi
    [ -n "$Q" ] || { echo "  (13) NOT RUN: $1's values (no qemu-aarch64 here)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); return 0; }
    if "$T/ccb" < "$ROW" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
        chmod +x "$T/row"
        rc=0; out=$(cd "$T" && timeout 120 "$Q" "$T/row" 2>&1) || rc=$?
        last=$(printf '%s\n' "$out" | tail -1)
        if [ "$rc" = 0 ] && printf '%s' "$last" | grep -q " passed, 0 failed"; then ok "(13) $1: $(basename "$ROW"): $last"
        else bad "(13) $1: $(basename "$ROW"): exit $rc, $last"; printf '%s\n' "$out" | grep 'FAIL' | head -3; fi
    else
        bad "(13) $1: $ROW does not compile with it: $(grep -m1 '^error' "$T/row.err")"
    fi
}
A='EW(S, 0xD10003A0 | ((disp_abs & 0xFFF) << 10));'            # ELOAD_LOCAL_ADDR: sub x0, x29, #k
B='EW(S, 0xD1000000 | ((disp_abs & 0xFFF) << 10));'            # sub x0, x0, #k
later copied addr "$A" "EW(S, 0x910003A0); $B"                 # add x0, x29, #0
later stored addr "$A" "EW(S, 0xF81F0FFD); EW(S, 0xF84107E0); $B"   # str x29, [sp, #-16]!; ldr x0, [sp], #16
later added addr "$A" "EW(S, 0x9B1F77E0); $B"                  # madd x0, xzr, xzr, x29
later in_v addr "$A" "EW(S, 0x9E6703A7); EW(S, 0x9E6600E0); $B"     # fmov d7, x29; fmov x0, d7
later index lane 'EW(S, 0x384003A0 | (sz << 30) | ((disp & 0x1FF) << 12));' \
    'EW(S, 0x92800009 | ((0 - disp - 1) << 5)); EW(S, 0x387D6920 | (sz << 30));'   # EVLANE_LD: movn x9, #k; ldr x0, [x9, x29]

# ── row 9: Mach-O arm64 ─────────────────────────────────────────────────────────────────────────
cp "$T/vm.cyr" "$T/vmm.cyr"
if CYRIUS_MACHO_ARM=1 CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_SYMS="$T/vmm.syms" "$T/cca" < "$T/vmm.cyr" > "$T/vmm" 2> "$T/vmm.err" && [ -s "$T/vmm" ]; then
    we=$(fdis vm "$T/vm" | cut -d' ' -f2 | tr '\n' ' '); wm=$(fdis vm "$T/vmm" | cut -d' ' -f2 | tr '\n' ' ')
    if [ -n "$we" ] && [ "$we" = "$wm" ]; then ok "(9) Mach-O arm64: vm is the Linux build's words"
    else bad "(9) Mach-O arm64: vm is '$wm', the Linux build's '$we'"; fi
else
    bad "(9) vm.cyr does not build for Mach-O arm64: $(grep -m1 '^error' "$T/vmm.err")"
fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS check(s) failed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a value form is one NEON operation ($GATE_ROWS rows)"
