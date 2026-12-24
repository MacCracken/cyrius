#!/bin/sh
# float_locals_in_v_registers.sh — 6.8.0 (B9): aarch64 keeps float locals in v16-v31
# (docs/development/issues/archived/2026-12-19-inlined-struct-returns-and-float-locals-in-registers.md, part 2 on aarch64).
#
# WHY. The float register class (parse/fn/body_pass.cyr `_fr_pick`) was x86's; aarch64 kept every f64 / f32 local in
# its frame slot, so each float statement went `fmov x0, d0; stur x0, [x29, #-o]` and each operand `ldur d1, [x29,
# #-o]`. AAPCS64 keeps nothing of v16-v31 across a call, so the class takes those sixteen (an interval holding a call
# refused, as on x86 System V), alone (aarch64 has no general class: `_fr_pick_alone`). The rewrite is word for word
# (no NOP compactor on aarch64): a move is still one instruction, so the instruction counts do not move; the frame
# traffic does. A plain swap of every move was 2.6% slower on a Raspberry Pi 4 on the scalar f32 column product (a
# general register's value moved into a v register goes through the A72's load pipe), so three shapes drop their move
# (aarch64/emit.cyr, above EFREG_NREG): S1, a store of a value made in a d register takes it from there; L, a load of
# a general register stored into a local loads the local's register; O, an operation reads the register in place. It
# landed only after measuring (6.8.0's B9: faster on a Raspberry Pi 4 and an Apple M5 Pro): the f64-locals pair loop
# 401 -> 233 ms and 289 -> 136 ms, the struct-value loop 464 -> 256 and 346 -> 162, the f32 column product 60.8 -> 57.7
# and 64.0 -> 60.2 (medians of 25 interleaved runs).
#
# ROWS. aarch64 code from src/main_aarch64.cyr, read by llvm-objdump (FAIL by name without it).
#   (1) the issue's f64-locals pair loop: its innermost loop loads no float operand from the frame (`ldur d`), stores
#       none there, moves none from v16-v31 into a temporary (each operation reads its register in place: the
#       temporary is proven dead on every path after it, `_a64fr_ddead`), and holds at most 10 frame references (j and
#       pj, i64; 33 before), at its 80 instructions.
#   (2) the struct-value loop (operator and len2 `#inline`, a2): the same, 14 frame references at most (41 before);
#       its inner loop at most 1.25x the f64-locals loop's (the issue's line, judged here as on x86).
#   (3) the shapes: S1 (`fmov d16+, d0`), L (`ldr d16+` / `ldr s16+`), O (an operation reading v16-v31).
#   (4) the refusals: a local waiting across a call keeps its slot (`rc`), as does one whose address is taken (`ad`), and
#       every float local of a fn with inline asm (`asmf`); a store where a branch lands keeps `fmov dR, x0` (`lnd`).
#   (5) the values: tests/tcyr/crossos/float_locals_in_registers.tcyr whole under qemu-aarch64 (pi and ecb run it on
#       the hardware) and the two loops' digest; the row builds for Mach-O arm64 too.
#   (6) the knobs: every aarch64 fork (cross, Mach-O, native) calls `_ra_knobs()` before PREPROCESS, so
#       CYRIUS_REGALLOC_PICKER_CAP=0 builds the shape probe naming no v16-v31, its value unchanged (132), and
#       CYRIUS_REGALLOC_DUMP=1 prints an `fr:` line per register given. No aarch64 fork read either (6.8.0's review):
#       PICKER_CAP=0 wrote the default's bytes, DUMP=1 printed nothing.
#   (7) O's proof: a compare's left operand in d0 is walked for deadness like any operand (`fcmp` writes no d
#       register), and a tail call's unresolved `b` leaves the fn: an operand read on a path to either keeps its move.
#   (8) the f32v4 column product costs at most half the scalar one (6.8.2; x86's row is (13d) of
#       float_temporaries_in_xmm.sh). An instruction counts 4 times for each loop round it, every loop of both taking 4
#       turns, and a call counts its fn's instructions (the digest both end in is left out). A column calls nothing: its
#       splats are inlined.
#       docs/development/issues/archived/2026-12-21-aarch64-f32v4-value-forms-run-a-kernel-loop.md
#   (9) 6.8.2: 16-byte vectors in the class, x86's (13b) and (13c) of float_temporaries_in_xmm.sh. Each `_r` fn of $ROW's
#       `vec_row` and `vreg_row` names v16-v31 and moves fewer vectors through the frame than its twin `_m` (the same
#       code, its vectors' addresses taken). A vector no move reads is stored nowhere (`vunread`), one copied word by word
#       names no class register (`vcopy`), one whose upper word is read alone keeps its store (`vhi`).
#  (10) the moves that go. A fn whose vectors all fit moves none through the frame, a batch kernel's `fmla` or lanes put
#       in one at a time between them (the kernel's own operands do go there). `vprod_r` reads its registers in place (O)
#       and makes its results there (V). `vchain_r` writes one vector three times a turn and moves nothing into v16-v31
#       but its two parameters. The knobs: PICKER_CAP=0 names no v16-v31 in the whole of $ROW, DUMP=1 prints a vector's.
#
# MUTATION PROOF (programs/dev/mutate.cyr): the landing ignored (S1 across an if-expression's join, 4, 5); a call not
# recorded (a local kept in v16+ across one, 4); an address taken not counted (4); the class off (1); a branch's target
# not walked for an operand's deadness (it then proves less, 1); the knobs unread by the cross or native fork (6); a
# compare's left operand not walked, a tail call's placeholder `b` followed (7); the struct operator's right operand
# copied in the replay, not read in place (2: the 1.25x line, 109 / 80). Vectors (6.8.2): the class off for them, or a
# whole move not counted as a reference, so none may have a register (9); the upper word's own reference ignored (5); a
# product's operation bits read as a register's number, so no interval may hold one (9); the v0 or the v1 a `ret` reads
# taken for dead, a branch that lands between two words ignored by V or by O, a register written before the word between
# has read it, a result made in vR though v0 is read after, a store taken for a write of the register it stores (5); V
# off, the overwritten store kept (10).
# mutant: landing_ignored src/backend/aarch64/emit.cyr _a64fr_tidy "if (q > lo) { if (_a64fr_landed(q) == 0) {" => "if (q > lo) { if (1 == 1) {" -> "(4) lnd"
# mutant: call_unrecorded src/backend/aarch64/emit.cyr _a64fr_word "    if ((w & 0xFC000000) == 0x94000000) { vec_push(_frs_calls, p); return 0; }" => "    if ((w & 0xFC000000) == 0x94000000) { return 0; }" -> "(4) rc"
# mutant: address_uncounted src/backend/aarch64/emit.cyr _a64fr_imm "            return _a64fr_ref(0 - imm, 1, nslot);" => "            return 0;" -> "(4) ad"
# mutant: class_off src/backend/aarch64/emit.cyr EFREG_NREG "fn EFREG_NREG(S): i64 { return 16; }" => "fn EFREG_NREG(S): i64 { return 0; }" -> "(1) f64"
# mutant: branch_unwalked src/backend/aarch64/emit.cyr _a64fr_dd "                vec_push(_a64fr_stk, tg);\n" => "                return 0;\n" -> "(1) f64"
# mutant: op_rhs_copied_a64 src/frontend/parse/fn/inline.cyr _ilsp_chain_end "    if (TOKTYP(S, rb) != 2) { return 0 - 1; }" => "    return 0 - 1;" -> "(2) opinl / f64"
# mutant: knobs_unread src/main_aarch64.cyr - "_ra_knobs();\nPREPROCESS(S);" => "PREPROCESS(S);" -> "(6) PICKER_CAP=0"
# mutant: fcmp_left_unwalked src/backend/aarch64/emit.cyr _a64fr_opnd "if (_a64fr_rdkeep(w) == 1 || (w & 31) != x) {" => "if ((w & 31) != x) {" -> "(7) fcc"
# mutant: tail_b_followed src/backend/aarch64/emit.cyr _a64fr_dd "        if (tg == q) { return 0; }\n" => "" -> "(7) ftc"
# mutant: knobs_unread_native src/main_aarch64_native.cyr - "_ra_knobs();\nPREPROCESS(S);" => "PREPROCESS(S);" -> "(6) src/main_aarch64_native.cyr"
# mutant: vec_direct_off src/backend/aarch64/emit.cyr - "var _BACKEND_VEC_IN_PLACE = 1;" => "var _BACKEND_VEC_IN_PLACE = 0;" -> "(8) the f32v4 column product"
# mutant: splat_called lib/simd.cyr - "#ifdef CYRIUS_ARCH_AARCH64\n#inline\n#endif\nfn f32v4_splat(" => "fn f32v4_splat(" -> "(8) vprod_r"
# mutant: vec_class_off src/backend/aarch64/emit.cyr EFREG_VEC "fn EFREG_VEC(S): i64 { return 1; }" => "fn EFREG_VEC(S): i64 { return 0; }" -> "(9) vprod_r"
# mutant: vec_move_uncounted src/backend/aarch64/emit.cyr _a64fr_qref "    _frs_set(3, li, _frs_get(3, li) + 1);\n" => "" -> "(9) vprod_r"
# mutant: filler_ignored src/frontend/parse/fn/body_pass.cyr _fr_vec_ok "if (_frs_get(3, li - 1) == 0) {" => "if (1 == 1) {" -> "(5) aarch64"
# mutant: op_bits_a_register src/backend/aarch64/emit.cyr _a64fr_hi16 "    if ((w & 0x9F200400) == 0x0E200400) { return _a64fr_ge16(rd, rn, rm, 0); }" => "" -> "(9) vprod_r"
# mutant: lanes_a_register src/backend/aarch64/emit.cyr _a64fr_hi16 "    if ((w & 0x9FE08400) == 0x0E000400) { return _a64fr_ge16(rd, rn, 0, 0); }" => "" -> "(10) vlanes_r"
# mutant: ret_v0_dead src/backend/aarch64/emit.cyr _a64fr_dd "if (x < _a64fr_rv) { return 0; } return 1;" => "return 1;" -> "(5) aarch64"
# mutant: ret_v1_dead src/backend/aarch64/emit.cyr EFREG_PATCH "_a64fr_rv = 2;" => "_a64fr_rv = 1;" -> "(5) aarch64"
# mutant: vec_landing_ignored src/backend/aarch64/emit.cyr _a64fr_vst "if (o <= lo || _a64fr_landed(o) == 1) {" => "if (o <= lo) {" -> "(5) aarch64"
# mutant: opnd_landing_ignored src/backend/aarch64/emit.cyr _a64fr_opnd "if (o >= hi || _a64fr_landed(o) == 1) {" => "if (o >= hi) {" -> "(5) aarch64"
# mutant: register_taken_early src/backend/aarch64/emit.cyr _a64fr_vst "if (_a64fr_fuse(w, x) != 0 || _a64fr_fuse(w, r) != 0) {" => "if (_a64fr_fuse(w, x) != 0) {" -> "(5) aarch64"
# mutant: v0_read_after src/backend/aarch64/emit.cyr _a64fr_vst "            if (_a64fr_ddead(q + 4, x, hi) == 0) { return 0; }\n" => "" -> "(5) aarch64"
# mutant: store_a_write src/backend/aarch64/emit.cyr _a64fr_rdkeep " || (w & 0x0A000000) == 0x08000000) {" => ") {" -> "(5) aarch64"
# mutant: result_moved src/backend/aarch64/emit.cyr _a64fr_vmade "if (k == 1 || k == 2) { return 1; }" => "" -> "(10) vprod_r"
# mutant: overwritten_store_kept src/backend/aarch64/emit.cyr _a64fr_vtidy "    if (_a64fr_ddead(q + 4, d, hi) == 1) { _a64fr_nop(q); }\n" => "" -> "(10) vchain_r"
# CHANGELOG [6.8.0] [6.8.2]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
cd "$R" || { echo "FAIL: float_locals_in_v_registers: cannot cd to $R"; exit 1; }
G=float_locals_in_v_registers
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$R/tests/gates/gate.inc"
ROOT=$R
. "$ROOT/tests/gates/drivers.inc"
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null
command -v llvm-objdump > /dev/null 2>&1 || { echo "FAIL: $G: llvm-objdump is not installed - aarch64 code cannot be read"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: $G: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
"$T/cc" < src/main_aarch64.cyr > "$T/cca" 2> "$T/cca.err" && [ -s "$T/cca" ] \
    || { echo "FAIL: $G: the aarch64 cross compiler does not build"; sed -n 1,3p "$T/cca.err"; exit 1; }
chmod +x "$T/cca"
ROW=tests/tcyr/crossos/float_locals_in_registers.tcyr
[ -f "$ROW" ] || { echo "FAIL: $G: $ROW is missing"; exit 1; }
N=$(grep -cE '^[[:space:]]*(assert(_[a-z]+)?|eq)\(' "$ROW")
[ "$N" -ge 101 ] || { echo "FAIL: $G: only $N rows in $ROW (floor 101) - rows were lost"; exit 1; }

# fn <name> of <syms>: "<lo> <hi>" (the next symbol's address), or nothing
span() { awk -v f="$1" 'on { print a, $1; exit } $2 == f { a = $1; on = 1 }' "$2"; }
# fn <name>'s instructions in binary <bin> (syms <syms>): `<address>: <mnemonic> <operands>`, one a line
fdis() {
    set -- "$1" "$2" "$3" $(span "$1" "$3")
    [ $# = 5 ] || return 0
    llvm-objdump -d --no-show-raw-insn --start-address=0x$4 --stop-address=0x$5 "$2" 2> /dev/null | grep -E '^ *[0-9a-f]+:'
}

# ── rows 1, 2: the pair loops ───────────────────────────────────────────────────────────────────
loop() {   # loop <name> <declarations> <inner-loop body> (struct_value_loop_cost.sh's loop)
    cat > "$T/$1.cyr" <<EOF
struct V3 { x: f64; y: f64; z: f64; }
struct P { pos: V3; m: f64; }
var buf[4096];
$2
fn fill(n: i64): i64 {
    var i = 0;
    while (i < n) {
        var p: *P = &buf + i * 32;
        var t: f64 = f64_from(i);
        p.pos.x = t * 0.013; p.pos.y = t * 0.007 - 0.1; p.pos.z = 0.3 - t * 0.011; p.m = 1.0 + t * 0.001;
        i = i + 1;
    }
    return 0;
}
fn kern(n: i64, h2: f64): f64 {
    var rho: f64 = 0.0;
    var i = 0;
    while (i < n) {
        var pi: *P = &buf + i * 32;
        var xi: f64 = pi.pos.x; var yi: f64 = pi.pos.y; var zi: f64 = pi.pos.z;
        var j = 0;
        while (j < n) {
            var pj: *P = &buf + j * 32;
            $3
            if (r2 < h2) { var q: f64 = h2 - r2; rho = rho + pj.m * (q * q * q); }
            j = j + 1;
        }
        i = i + 1;
    }
    return rho;
}
fn main(): i64 {
    fill(60);
    var k = 0;
    var d = 0;
    while (k < 4) { var r: f64 = kern(60, 9.0); d = (d * 31) ^ r; k = k + 1; }
    var b[24];
    var s = 0;
    while (s < 16) { var q = (d >> (s * 4)) & 15; store8(&b + s, 48 + q + (q > 9) * 39); s = s + 1; }
    store8(&b + 16, 10);
    syscall(1, 1, &b, 17);
    return 0;
}
syscall(60, main());
EOF
}
loop f64 '' 'var dx: f64 = xi - pj.pos.x; var dy: f64 = yi - pj.pos.y; var dz: f64 = zi - pj.pos.z; var r2: f64 = dx * dx + dy * dy + dz * dz;'
loop opinl '#inline
fn V3_sub(a: V3, b: V3): V3 { var r: V3; r.x = a.x - b.x; r.y = a.y - b.y; r.z = a.z - b.z; return r; }
#inline
fn len2(a: V3): f64 { return a.x * a.x + a.y * a.y + a.z * a.z; }' 'var d: V3 = pi.pos - pj.pos; var r2: f64 = len2(d);'
while read -r l ninsn nref rw; do
    if CYRIUS_SYMS="$T/$l.syms" "$T/cca" < "$T/$l.cyr" > "$T/$l" 2> "$T/$l.err" && [ -s "$T/$l" ]; then
        chmod +x "$T/$l"
        fdis kern "$T/$l" "$T/$l.syms" > "$T/$l.dis"
        # the innermost loop of kern: from the highest backward `b`'s target to that `b`
        set -- $(awk '{ a = $1; sub(/:$/, "", a); if ($2 == "b") { t = $3; sub(/^0x/, "", t); while (length(t) < length(a)) t = "0" t
                         if (t < a && t > top) { top = t; bj = a } } A[NR] = a; L[NR] = $0 }
                   END { c = 0; f = 0; d = 0; s = 0; m = 0
                         for (i = 1; i <= NR; i++) if (A[i] >= top && A[i] <= bj) { c++
                             if (L[i] ~ /\[x29, #-/) f++
                             if (L[i] ~ /ldur[ \t]+d[0-9]+, \[x29/) d++
                             if (L[i] ~ /stur[ \t]+d[0-9]+, \[x29/ || L[i] ~ /fmov[ \t]+x0, d0/) s++
                             if (L[i] ~ /fmov[ \t]+d[0-9], d(1[6-9]|2[0-9]|3[01])$/ || L[i] ~ /fmov[ \t]+d1[0-5], d(1[6-9]|2[0-9]|3[01])$/) m++ }
                         print c, f, d, s, m }' "$T/$l.dis")
        [ $# = 5 ] && eval "NI_$l=$1"
        if [ $# = 5 ] && [ "$1" -gt 0 ] && [ "$1" -le "$ninsn" ]; then ok "($rw) $l: $1 instructions in the inner loop (at most $ninsn: word for word)"
        else bad "($rw) $l: '$*' (want an inner loop of 1..$ninsn instructions)"; fi
        if [ $# = 5 ] && [ "$3" = 0 ] && [ "$4" = 0 ]; then ok "($rw) $l: no float operand loaded from the frame, none stored there"
        else bad "($rw) $l: $3 float operands loaded from the frame (ldur d), $4 float values stored through x0 (want 0, 0)"; fi
        if [ $# = 5 ] && [ "$2" -le "$nref" ]; then ok "($rw) $l: $2 frame references in the inner loop (at most $nref)"
        else bad "($rw) $l: $2 frame references in the inner loop (want at most $nref)"; fi
        if [ $# = 5 ] && [ "$5" = 0 ]; then ok "($rw) $l: every operand read in place (no move from v16-v31 into a temporary)"
        else bad "($rw) $l: $5 moves from v16-v31 into a temporary in the inner loop (want 0: O reads the register in place)"; fi
    else
        bad "($rw) the $l loop does not compile for aarch64: $(grep -m1 '^error' "$T/$l.err")"
    fi
done <<'WANT'
f64 80 10 1
opinl 98 14 2
WANT
# The issue's line, judged on aarch64 as struct_value_loop_cost.sh (3) judges it on x86: the struct-value loop's inner
# loop at most 1.25x the f64-locals loop's (98 / 80 = 1.225). Its two ceilings above do not imply it: f64 at 78 with
# opinl at 98 reads 1.256, every ceiling green (6.8.0's review).
NI_f64=${NI_f64:-0}; NI_opinl=${NI_opinl:-0}
if [ "$NI_f64" -gt 0 ] && [ "$NI_opinl" -gt 0 ] && [ $((NI_opinl * 100)) -le $((NI_f64 * 125)) ]; then
    rr=$((NI_opinl * 1000 / NI_f64)); rr="$((rr / 1000)).$(printf '%03d' $((rr % 1000)))x"
    ok "(2) opinl / f64: $NI_opinl / $NI_f64 instructions a pair ($rr; the issue's line: at most 1.25x)"
else bad "(2) opinl / f64: $NI_opinl / $NI_f64 instructions a pair (the issue's line: the struct-value loop at most 1.25x the f64-locals loop)"; fi

# ── rows 3, 4: the shapes and the refusals ──────────────────────────────────────────────────────
# qemu-aarch64 runs the probes' values (rows 4-7); without it each says NOT RUN by name.
Q=""
for q in qemu-aarch64 qemu-aarch64-static; do command -v "$q" > /dev/null 2>&1 && { Q=$q; break; }; done
cat > "$T/shape.cyr" <<'PROBE'
var LB: i64[4];
fn ident(v: f64): f64 { var a: f64 = v * 4.0; var b: f64 = a * 0.25; return b; }
fn s1(a: f64, b: f64): f64 { var x: f64 = a * b; var y: f64 = x + a; return y * x; }
fn ld(p): f64 { var a: f64 = load64(p); var b: f64 = load64(p + 8); return a * b + a; }
fn ld32(p): f32 { var a: f32 = load32(p); var b: f32 = load32(p + 4); var c: f32 = a * b + a; return c; }
fn rc(a: f64): f64 { var x: f64 = a * 2.0; var y: f64 = ident(x); return x * 3.0 + y; }
fn ad(a: f64): f64 { var x: f64 = a * 2.0; var p = &x; var y: f64 = x + a; if (load64(p) == 0) { return 0.0; } return y * x; }
fn asmf(a: f64): f64 {
    var x: f64 = a * 2.0;
    var y: f64 = x + a;
    asm {
        0x1F; 0x20; 0x03; 0xD5;   # nop
    }
    return x * y;
}
fn lnd(c, p: f64, q: f64): f64 {
    var y: f64 = p * q;
    var x: f64 = if (c > 0) { p } else { y + q };
    var z: f64 = x * y;
    return z + x;
}
fn main(): i64 {
    LB[0] = 4609434218613702656;
    LB[1] = 4611686018427387904;
    store32(&LB + 16, f32_from(1.5));
    store32(&LB + 20, f32_from(2.0));
    var t: f64 = s1(1.5, 2.0) + ld(&LB) + rc(1.25) + ad(0.5) + asmf(1.0) + lnd(1, 1.5, 2.0) + lnd(0, 1.5, 2.0);
    var u: f32 = ld32(&LB + 16);
    return f64_to((t + f32_to(u)) * 2.0);
}
syscall(60, main());
PROBE
# s1 13.5, ld 4.5, rc 10, ad 1.5, asmf 6, lnd 6 and 20, ld32 4.5: 66 * 2 = 132
if CYRIUS_SYMS="$T/shape.syms" "$T/cca" < "$T/shape.cyr" > "$T/shape" 2> "$T/shape.err" && [ -s "$T/shape" ]; then
    has() { fdis "$1" "$T/shape" "$T/shape.syms" | grep -qE "$2"; }
    if has s1 'fmov[ 	]+d(1[6-9]|2[0-9]|3[01]), d0$'; then ok "(3) S1: s1 stores a value made in d0 from d0"
    else bad "(3) S1: s1 has no fmov d16+, d0"; fi
    if has ld 'ldr[ 	]+d(1[6-9]|2[0-9]|3[01]), \[' && has ld32 'ldr[ 	]+s(1[6-9]|2[0-9]|3[01]), \['; then
        ok "(3) L: ld and ld32 load their locals' registers (ldr d16+ / ldr s16+)"
    else bad "(3) L: ld or ld32 loads through x0 (want ldr d16+ and ldr s16+)"; fi
    if has s1 'f(mul|add)[ 	]+d[0-9]+, d(1[6-9]|2[0-9]|3[01]), d(1[6-9]|2[0-9]|3[01])$'; then ok "(3) O: s1 operates on v16+ in place"
    else bad "(3) O: s1 has no operation reading two of v16-v31"; fi
    if has rc 'stur[ 	]+x0, \[x29, #-0x10\]' && has rc 'ldur[ 	]+(x|d)0, \[x29, #-0x10\]'; then ok "(4) rc: x waits across a call in its slot"
    else bad "(4) rc: x is not in its slot across the call to ident"; fi
    if has ad 'sub[ 	]+x0, x29, #0x10' && has ad 'stur[ 	]+x0, \[x29, #-0x10\]'; then ok "(4) ad: x's address is taken, it stays in its slot"
    else bad "(4) ad: x's address is taken and its store is no longer to its slot"; fi
    if ! has asmf 'd(1[6-9]|2[0-9]|3[01])'; then ok "(4) asmf: a fn with inline asm keeps its float locals in the frame"
    else bad "(4) asmf: a fn with inline asm names v16+"; fi
    if has lnd 'b[ 	]+0x' && has lnd 'fmov[ 	]+d(1[6-9]|2[0-9]|3[01]), x0$'; then ok "(4) lnd: the store an if-expression's arms meet at moves x0"
    else bad "(4) lnd: the store at the arms' join takes a d register (one arm's value is in x0 alone)"; fi
    if [ -n "$Q" ]; then
        chmod +x "$T/shape"
        rc=0; (cd "$T" && timeout 30 "$Q" "$T/shape") || rc=$?
        if [ "$rc" = 132 ]; then ok "(4) the probe exits 132"; else bad "(4) the probe exits $rc, want 132"; fi
    else
        echo "  (4) NOT RUN: the probe's value (no qemu-aarch64 here; pi and ecb run the probe's twin rows)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
else
    bad "(3) the probe does not compile for aarch64: $(grep -m1 '^error' "$T/shape.err")"
fi

# ── row 5: the values ───────────────────────────────────────────────────────────────────────────
if CYRIUS_MACHO_ARM=1 "$T/cca" < "$ROW" > "$T/rowm" 2> "$T/rowm.err" && [ -s "$T/rowm" ]; then ok "(5) $ROW builds for Mach-O arm64"
else bad "(5) $ROW does not build for Mach-O arm64: $(grep -m1 '^error' "$T/rowm.err")"; fi
if [ -z "$Q" ]; then
    echo "  (5) NOT RUN: no qemu-aarch64 here (pi and ecb run $ROW)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    if "$T/cca" < "$ROW" > "$T/row" 2> "$T/row.err" && [ -s "$T/row" ]; then
        chmod +x "$T/row"
        rc=0; out=$(cd "$T" && timeout 120 "$Q" "$T/row" 2>&1) || rc=$?
        last=$(printf '%s\n' "$out" | tail -1)
        if [ "$rc" = 0 ] && printf '%s' "$last" | grep -q " passed, 0 failed"; then ok "(5) aarch64 $(basename "$ROW"): $last"
        else bad "(5) aarch64 $(basename "$ROW"): exit $rc, $last"; printf '%s\n' "$out" | grep 'FAIL' | head -3; fi
    else
        bad "(5) $ROW does not compile for aarch64: $(grep -m1 '^error' "$T/row.err")"
    fi
    DIG=""
    for l in f64 opinl; do
        rc=0; out=$(cd "$T" && timeout 60 "$Q" "$T/$l" 2> /dev/null) || rc=$?
        [ -z "$DIG" ] && DIG=$out
        if [ "$rc" = 0 ] && [ "$out" = "8778a3eb9627f7e3" ]; then ok "(5) aarch64 $l loop: digest $out"
        else bad "(5) aarch64 $l loop: exit $rc, digest '$out' (want 8778a3eb9627f7e3, x86's)"; fi
    done
fi

# ── row 6: the knobs ────────────────────────────────────────────────────────────────────────────
# CYRIUS_REGALLOC_PICKER_CAP=0 (the bisection knob: every local in its slot) and CYRIUS_REGALLOC_DUMP=1 reach the
# aarch64 class as they reach x86's: every aarch64 fork calls `_ra_knobs()` (src/backend/common/runtime.cyr) before
# PREPROCESS. None did: the class could be neither turned off nor dumped (`PICKER_CAP=0` wrote the default's bytes).
for d in $(drivers backend=aarch64); do
    f="src/$d.cyr"
    lk=$(sed 's/#.*//' "$f" | grep -nE '^_ra_knobs\(\);' | head -1 | cut -d: -f1) || true
    lp=$(sed 's/#.*//' "$f" | grep -nE '^PREPROCESS\(S\);' | head -1 | cut -d: -f1) || true
    if [ -n "$lk" ] && [ -n "$lp" ] && [ "$lk" -lt "$lp" ]; then ok "(6) $f reads the register classes' knobs before PREPROCESS"
    else bad "(6) $f does not call _ra_knobs() before PREPROCESS (line '$lk', PREPROCESS '$lp')"; fi
done
V16='(^|[^a-z0-9])[dsvq](1[6-9]|2[0-9]|3[01])([^0-9]|$)'
if CYRIUS_REGALLOC_PICKER_CAP=0 "$T/cca" < "$T/shape.cyr" > "$T/shape0" 2> "$T/shape0.err" && [ -s "$T/shape0" ]; then
    n0=$(llvm-objdump -d --no-show-raw-insn "$T/shape0" 2> /dev/null | grep -E '^ *[0-9a-f]+:' | grep -cE "$V16") || true
    n1=$(llvm-objdump -d --no-show-raw-insn "$T/shape" 2> /dev/null | grep -E '^ *[0-9a-f]+:' | grep -cE "$V16") || true
    if [ "$n0" = 0 ] && [ "$n1" -gt 0 ]; then ok "(6) PICKER_CAP=0: the shape probe names no v16-v31 (the default names them $n1 times)"
    else bad "(6) PICKER_CAP=0: the shape probe names v16-v31 $n0 times (want 0; the default $n1, want > 0)"; fi
    if [ -n "$Q" ]; then
        chmod +x "$T/shape0"
        rc=0; (cd "$T" && timeout 30 "$Q" "$T/shape0") || rc=$?
        if [ "$rc" = 132 ]; then ok "(6) PICKER_CAP=0: the probe exits 132"; else bad "(6) PICKER_CAP=0: the probe exits $rc, want 132"; fi
    else
        echo "  (6) NOT RUN: the PICKER_CAP=0 probe's value (no qemu-aarch64 here; pi and ecb run the class's rows)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
else
    bad "(6) the shape probe does not compile for aarch64 under PICKER_CAP=0: $(grep -m1 '^error' "$T/shape0.err")"
fi
CYRIUS_REGALLOC_DUMP=1 "$T/cca" < "$T/shape.cyr" > /dev/null 2> "$T/dump.err" || true
nd=$(grep -cE '^fr: +lidx=[0-9]+ v=(1[6-9]|2[0-9]|3[01]) ' "$T/dump.err") || true
if [ "$nd" -gt 0 ]; then ok "(6) DUMP=1: $nd fr: lines, each naming its v register"
else bad "(6) DUMP=1: no 'fr: lidx=N v=16..31' line (stderr: $(grep -m1 'fr:' "$T/dump.err"))"; fi
# ── row 7: the O shape's proof that dX is dead after its operation ─────────────────────────────
# The operand's move is dropped only when dX is dead on every path after the operation (`_a64fr_ddead`). A compare
# writes no d register: its bits 4:0 are opc (0 for `fcmp`), not Rd, so a left operand in d0 must be walked too
# (`fcc`: a call follows the compare, so d0 is read for all the walk knows, and `fmov d0, dR` stays). A tail call's
# `b` is a placeholder until the link (ETAILJMP, fixup type 4): a branch to itself, which is leaving the fn, never a
# word walked already (`ftc`: `fmov d1, dR` stays). Where nothing follows but `ret`, both operands are read in place
# (`fcd`). Values: no emitter reads d0 after a compare, and no cyrius callee reads a d register its caller did not
# set, so these are the proof's rows, not a value's (6.8.0's review).
cat > "$T/dd.cyr" <<'PROBE'
fn g(n): i64 { return n + 1; }
fn fcc(a: f64, b: f64): i64 {
    var x: f64 = a * b;
    var y: f64 = a + b;
    if (x < y) { return g(3) + 1; }
    return 0;
}
fn fcd(a: f64, b: f64): i64 {
    var x: f64 = a * b;
    var y: f64 = a + b;
    if (x < y) { return 1; }
    return 0;
}
fn ftc(a: f64, b: f64, n): i64 {
    var x: f64 = a * b;
    var z: f64 = a + b;
    var y: f64 = z * x;
    if (f64_to(y) > 100) { return 7; }
    return g(n);
}
fn main(): i64 { return fcc(1.5, 2.0) + fcd(1.5, 2.0) * 10 + ftc(1.5, 2.0, 5) * 20; }
syscall(60, main());
PROBE
# fcc 5, fcd 1, ftc 6: 5 + 10 + 120 = 135
VR='d(1[6-9]|2[0-9]|3[01])'
if CYRIUS_SYMS="$T/dd.syms" "$T/cca" < "$T/dd.cyr" > "$T/dd" 2> "$T/dd.err" && [ -s "$T/dd" ]; then
    hasd() { fdis "$1" "$T/dd" "$T/dd.syms" | grep -qE "$2"; }
    if hasd fcc "fmov[ 	]+d0, $VR\$" && hasd fcc 'fcmp[ 	]+d0, '; then ok "(7) fcc: a compare's left operand in d0 is walked (a call follows): its move stays"
    else bad "(7) fcc: no 'fmov d0, dR' feeding 'fcmp d0, ..' (the compare read dR in place: its d0 walk was skipped)"; fi
    if hasd ftc "fmov[ 	]+d1, $VR\$" && hasd ftc "fmul[ 	]+d0, $VR, d1\$"; then ok "(7) ftc: a tail call leaves the fn (its b reads d1): the operand's move stays"
    else bad "(7) ftc: no 'fmov d1, dR' feeding 'fmul d0, dR, d1' (a tail call's placeholder b read as a word walked already)"; fi
    if fdis fcd "$T/dd" "$T/dd.syms" | grep -qE "fcmp[ 	]+$VR, $VR\$"; then ok "(7) fcd: a compare with only ret after reads both registers in place"
    else bad "(7) fcd: no 'fcmp dR, dR' (the compare's operands are dead after it: O applies)"; fi
    if [ -n "$Q" ]; then
        chmod +x "$T/dd"
        rc=0; (cd "$T" && timeout 30 "$Q" "$T/dd") || rc=$?
        if [ "$rc" = 135 ]; then ok "(7) the probe exits 135"; else bad "(7) the probe exits $rc, want 135"; fi
    else
        echo "  (7) NOT RUN: the probe's value (no qemu-aarch64 here; pi and ecb run tests/tcyr/crossos/float_locals_in_registers.tcyr)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
else
    bad "(7) the probe does not compile for aarch64: $(grep -m1 '^error' "$T/dd.err")"
fi
# ── row 8: the f32v4 column product against the scalar one ───────────────────────────────────────
# cost <fn>: the instructions one call of it runs, vdig's left out, and the calls in it to any other fn but vcol (`$T/v`)
cost() {
    awk -v f="$1" '
        function pad(h) { while (length(h) < 16) h = "0" h; return h }
        function run(g, s, e, i, j, w, c) {
            if (!(g in at)) { miss = 1; return 0 }
            s = ix[sa[at[g]]]; e = at[g]
            while (e < n && sa[e] == sa[at[g]]) e++
            e = ix[sa[e]] - 1
            for (i = s; i <= e; i++) {
                w = 1
                for (j = s; j <= e; j++) if (M[j] != "bl" && TG[j] >= A[s] && TG[j] <= A[j] && TG[j] <= A[i] && A[i] <= A[j]) w *= 4
                c += w
                if (TG[i] != "" && (TG[i] < A[s] || TG[i] > A[e]) && nm[TG[i]] != "vdig") {   # bl, or a tail call
                    if (g == f && nm[TG[i]] != "vcol") calls++
                    c += w * run(nm[TG[i]])
                }
            }
            return c
        }
        FNR == NR { n++; sa[n] = pad($1); if (!($2 in at)) at[$2] = n; if (!(sa[n] in nm)) nm[sa[n]] = $2; next }
        { a = $1; sub(/:$/, "", a); m++; A[m] = pad(a); ix[A[m]] = m; M[m] = $2; TG[m] = ""
          if ($2 ~ /^(b|bl|b\..*|cbn?z|tbn?z)$/) for (i = 3; i <= NF; i++) if ($i ~ /^0x[0-9a-f]+$/) TG[m] = pad(substr($i, 3)) }
        END { r = run(f); if (miss) r = 0; print r, calls + 0 }' "$T/v.syms" "$T/v.dis"
}
if CYRIUS_SYMS="$T/v.syms" "$T/cca" < "$ROW" > "$T/v" 2> "$T/v.err" && [ -s "$T/v" ]; then
    llvm-objdump -d --no-show-raw-insn "$T/v" 2> /dev/null | grep -E '^ *[0-9a-f]+:' > "$T/v.dis" || true
    set -- $(cost vprod_r) $(cost sprod_v)
    if [ "$1" -gt 0 ] && [ "$3" -gt 0 ]; then
        rr=$(($3 * 100 / $1)); rr="$((rr / 100)).$(printf '%02d' $((rr % 100)))x"
        if [ "$3" -ge $((2 * $1)) ]; then ok "(8) the f32v4 column product: $1 instructions, the scalar one $3 ($rr cheaper; the issue's line: at least 2x)"
        else bad "(8) the f32v4 column product: $1 instructions against the scalar one's $3 ($rr; the issue's line: at least 2x cheaper)"; fi
        if [ "$2" = 0 ]; then ok "(8) vprod_r: a column calls no fn, its splats are inlined"
        else bad "(8) vprod_r: $2 calls in the product beside vcol's and the digest's (want 0: a splat is inlined)"; fi
    else bad "(8) cannot count the products (vprod_r '$1', sprod_v '$3')"; fi
else
    bad "(8) $ROW does not compile for aarch64: $(grep -m1 '^error' "$T/v.err")"
fi
# ── rows 9, 10: 16-byte vectors in the class (6.8.2) ───────────────────────────────────────────────
# vn <fn> <pattern>: how many of its instructions in `$T/v` match
vn() { fdis "$1" "$T/v" "$T/v.syms" | grep -cE "$2" || true; }
VV='[vq](1[6-9]|2[0-9]|3[01])([^0-9]|$)'                 # a class register, as a vector
VF='(ld|st)u?r[ 	]+q[0-9]+, \[x(29|9)[],]'              # a vector's move at a frame slot (x9: a far one's address)
if [ -s "$T/v" ]; then
    for f in vprod vacc vpar vcall vbr vint vnan vmany vwide vmix vret vret4 vjoin vtake vchain vkern vlanes vhalf vstore; do
        x=$(vn "${f}_r" "$VV"); mr=$(vn "${f}_r" "$VF"); mm=$(vn "${f}_m" "$VF")
        if [ "$x" -gt 0 ] && [ "$mr" -lt "$mm" ]; then ok "(9) ${f}_r: $x instructions name v16-v31; $mr frame moves of a vector, its twin $mm"
        else bad "(9) ${f}_r: $x instructions name v16-v31 (want > 0); $mr frame moves of a vector (want fewer than its twin's $mm)"; fi
    done
    st=$(vn vunread 'stu?r[ 	]+q[0-9]+, '); n=$(vn vunread .)
    if [ "$st" = 0 ] && [ "$n" -gt 0 ]; then ok "(9) vunread: a vector no move reads is stored nowhere"
    else bad "(9) vunread: $st vector stores in $n instructions (want 0: no move reads them)"; fi
    x=$(vn vcopy "$VV"); n=$(vn vcopy "$VF")
    if [ "$x" = 0 ] && [ "$n" -gt 0 ]; then ok "(9) vcopy: a word-by-word copy keeps its vectors in memory"
    else bad "(9) vcopy: $x instructions name v16-v31 (want 0: its words are moved one at a time), $n frame moves of a vector (want > 0)"; fi
    st=$(vn vhi 'stu?r[ 	]+q[0-9]+, \[x29')
    if [ "$st" -ge 1 ]; then ok "(9) vhi: a vector whose upper word is read alone keeps its store"
    else bad "(9) vhi: no vector store to the frame (want >= 1: its upper word is read there)"; fi
    for f in vpar vbr vmix vret vret4 vjoin vchain vlanes; do
        n=$(vn "${f}_r" "$VF"); x=$(vn "${f}_r" "$VV")
        if [ "$n" = 0 ] && [ "$x" -gt 0 ]; then ok "(10) ${f}_r: no vector goes through the frame"
        else bad "(10) ${f}_r: $n frame moves of a vector (want 0), $x instructions name v16-v31 (want > 0)"; fi
    done
    o=$(vn vprod_r 'f(mul|add)[ 	]+v[0-9]+\.4s, (v[0-9]+\.4s, )?v(1[6-9]|2[0-9]|3[01])\.4s')
    v=$(vn vprod_r '(f(mul|add)|dup)[ 	]+v(1[6-9]|2[0-9]|3[01])\.4s')
    if [ "$o" -ge 5 ] && [ "$v" -ge 6 ]; then ok "(10) vprod_r: $o operations read a register in place, $v words make their result in one"
    else bad "(10) vprod_r: $o operations read a register in place (want >= 5), $v words make their result in one (want >= 6)"; fi
    n=$(vn vchain_r 'mov[ 	]+v(1[6-9]|2[0-9]|3[01])\.16b')
    if [ "$n" = 2 ]; then ok "(10) vchain_r: its two parameters are moved into v16-v31, and nothing else"
    else bad "(10) vchain_r: $n moves into v16-v31 (want 2, its parameters: a store the next one writes over is not made)"; fi
    if CYRIUS_REGALLOC_PICKER_CAP=0 CYRIUS_SYMS="$T/v0.syms" "$T/cca" < "$ROW" > "$T/v0" 2> "$T/v0.err" && [ -s "$T/v0" ]; then
        n=$(llvm-objdump -d --no-show-raw-insn "$T/v0" 2> /dev/null | grep -E '^ *[0-9a-f]+:' | grep -cE "$V16") || true
        if [ "$n" = 0 ]; then ok "(10) PICKER_CAP=0: $(basename "$ROW") names no v16-v31"
        else bad "(10) PICKER_CAP=0: $(basename "$ROW") names v16-v31 $n times (want 0)"; fi
    else bad "(10) $ROW does not compile for aarch64 under PICKER_CAP=0: $(grep -m1 '^error' "$T/v0.err")"; fi
    { echo 'include "lib/simd.cyr"'; sed -n '/^fn vpar_r(/,/^}/p' "$ROW"; echo 'syscall(60, 0);'; } > "$T/vd.cyr"
    CYRIUS_REGALLOC_DUMP=1 "$T/cca" < "$T/vd.cyr" > /dev/null 2> "$T/vd.err" || true
    nd=$(grep -cE '^fr: +lidx=[0-9]+ v=(1[6-9]|2[0-9]|3[01]) ' "$T/vd.err") || true
    if [ "$nd" -ge 4 ]; then ok "(10) DUMP=1: $nd fr: lines for vpar_r and the wrappers, each naming its v register"
    else bad "(10) DUMP=1: $nd 'fr: lidx=N v=16..31' lines (want >= 4: vpar_r's parameters and its vectors)"; fi
fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS check(s) failed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — aarch64 keeps float locals in v16-v31 ($GATE_ROWS rows)"
