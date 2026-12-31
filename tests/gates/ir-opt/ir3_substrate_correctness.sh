#!/bin/sh
# Gate: the CYRIUS_IR=3 optimizer substrate must agree with the default backend.
#
# Three independent defects closed at v6.5.34, one per pass. All three were invisible to
# `cyrius test`, because the corpus runs in DEFAULT mode where every one of them is correct
# — they only appear when the same source is compiled under CYRIUS_IR=3. That is the whole
# reason this gate exists: the tests were already in the tree and already passing.
#
# ── AXIS 1 — LASE ate a load whose WIDTH conversion was load-bearing.
# `ir_lase` (src/common/ir.cyr) eliminated an IR_LOAD_LOCAL following an IR_STORE_LOCAL of
# the same slot, on the reasoning "the value is still in rax from the store". True only at
# full width. A sub-i64 store narrows into memory (`mov [rbp+d], al`) and leaves the
# UNTRUNCATED value in rax; the matching load is a `movzx`/`movsx`/`movsxd` that performs the
# truncation or sign-extension giving the value its declared type. Eliminating it made
# `var x: i8 = 256` read back 256, and an i16 holding 0xFFFF read 65535 instead of -1.
# EFLLOAD_W/EFLSTORE_W had recorded the width in the node's flags field since v6.3.35;
# ir_lase simply never read it.
# ⚠ IR_NODE_FL is a load16 and _ir_pack_op masks 0xFFFF, so the v6.3.35 SIGNED widths
# (negative) read back as 65535/65534/65532 — the guard is `fl == 0`, never a width compare.
#
# ── AXIS 2 — ir_const_fold folded against a stale operand across its own NOPs.
# The pass rewrites folded nodes to IR_NOP, and the top-of-loop skip stepped over NOPs while
# PRESERVING the state machine's `st`. On the fixpoint driver's second iteration a LOAD_IMM
# from BEFORE a fold could therefore pair with the PUSH/LOAD_IMM AFTER it, the actual left
# operand being in rax and invisible. `3 + 1 - 5 + 2` folded to 5. Needs 4+ terms AND an
# intermediate that crosses zero: shorter or all-positive chains fold in ONE iteration and
# never take the second pass, which is why 3-term chains always looked fine.
# IR_NOP is also the landing pad ir_build_bbs splits blocks on, so folding across one was
# unsound a second, independent way — a jump can arrive there and the LOAD_IMM never ran.
#
# ── AXIS 3 — ESTOC recorded no IR node, so DCE killed the address it stores through.
# `ESTOC` (src/backend/x86/emit.cyr) emits `mov [rcx], rax` — the struct field store — with
# bytes byte-identical to ESTORE64, which records IR_STORE64. ESTOC recorded NOTHING, so
# liveness never saw that the store reads rcx; DCE classified the preceding `mov rcx, rax`
# as a pure RCX def nothing reads, killed it, and the store wrote through a garbage pointer.
# SIGSEGV for any struct with two or more field stores. Its sibling ELODC (`mov rax, [rcx]`)
# had recorded IR_RAX_CLOBBER all along — this was the store half, never brought along.
# ⚠ The test that caught it is named `field_name_shadows_global`, and the shadowing is
# IRRELEVANT: it reproduces with the field renamed and the global deleted. Do not go hunting
# a name-resolution interaction.
# mutant: addra_unrecorded src/backend/x86/emit.cyr EADDRA_IMM "    _IR_REC0(S, IR_RAW_EMIT);\n    EB(S, 0x48); EB(S, 0x05);" => "    EB(S, 0x48); EB(S, 0x05);" -> "hopm CYRIUS_IR=3"
# mutant: reads_mem_ignored src/common/ir.cyr _ir_reads_mem "    if (op == IR_LOAD64) { return 1; }" => "    if (op == IR_LOAD64) { return 0; }" -> "dsep CYRIUS_IR=3"
# mutant: seam_whole_run src/common/ir.cyr _wp_shift "if (o < l) { l = o; }" => "" -> "seam CYRIUS_IR=3"
# mutant: voided_fixup_patched src/backend/x86/fixup.cyr _fx_patch "        if (coff >= 0) {\n            if (ftype == 2) {" => "        if (coff >= 0 - 1) {\n            if (ftype == 2) {" -> "vfx CYRIUS_DCE=1"
# mutant: voided_fixup_relocated src/backend/pe/emit.cyr _pe_reloc_layout "        if (L64(_fixup_base + rl_fi * 16) < 0) { rl_ft = 2; }" => "        if (L64(_fixup_base + rl_fi * 16) < 0 - 1) { rl_ft = 2; }" -> "vfx PE CYRIUS_DCE=1: relocations below .text"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: ir3_substrate_correctness: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

# Compile $1 under the env in $2, run it, echo the exit code.
run() {
    env $2 "$CC" < "$1" > "$D/r.bin" 2>/dev/null || { echo "CERR"; return; }
    chmod +x "$D/r.bin" 2>/dev/null
    timeout 40 "$D/r.bin" >/dev/null 2>&1
    echo $?
}

# ── AXIS 1: sub-i64 width conversions survive LASE.
# Mutation: revert BOTH arms of the ir_lase guard — the IR_STORE_LOCAL arm back to a bare
# `last_store_idx = a1;` AND the IR_LOAD_LOCAL arm back to `if (a1 == last_store_idx)`.
# ⚠ Reverting only the LOAD arm SURVIVES this gate, and that is not a gap in the fixture:
# the STORE arm is the load-bearing half. Refusing to TRACK a narrow store means no later
# load can match it, which alone closes every case in the corpus. The LOAD-arm conjunct
# covers the converse shape (full-width store, narrow load of the same slot) which the
# current parser does not appear to generate — it is kept because the rule "only a
# full-width pair is redundant" is the correct one to state, not because a fixture forces
# it. Anyone re-mutating this must revert both arms or conclude the fix is untested.
cat > "$D/w_i8.cyr" <<'EOF'
fn t(): i64 { var x: i8 = 256; if (x == 0) { return 0; } return 1; }
var r = t();
syscall(60, r);
EOF
cat > "$D/w_i16.cyr" <<'EOF'
fn t(): i64 { var x: i16 = 65535; if (x == 0 - 1) { return 0; } return 1; }
var r = t();
syscall(60, r);
EOF
cat > "$D/w_wrap.cyr" <<'EOF'
fn t(): i64 { var x: i8 = 255; x = x + 1; if (x == 0) { return 0; } return 1; }
var r = t();
syscall(60, r);
EOF
echo "axis 1 — sub-i64 width conversion is not eliminable (0 = correct):"
for w in w_i8 w_i16 w_wrap; do
    check "$w default"    0 "$(run "$D/$w.cyr" CYRIUS_X=0)"
    check "$w CYRIUS_IR=3" 0 "$(run "$D/$w.cyr" CYRIUS_IR=3)"
done

# ── AXIS 2: constant chains with a negative intermediate.
# Mutation: restore the single `if (op == IR_NOP || op == IR_ELIMINATED)` skip in
# ir_const_fold (i.e. let IR_NOP carry `st`) → the 4-term cases go red, 3-term stay green.
# ⚠ A 3-term chain is NOT a discriminator; it folds in one iteration. Any replacement
# fixture must keep at least one 4-term chain crossing zero.
cat > "$D/fold4.cyr" <<'EOF'
fn a(): i64 { var v = 3 + 1 - 5 + 2; if (v == 1) { return 0; } return 1; }
fn b(): i64 { var v = 100 + 1 - 200 + 5; if (v == 0 - 94) { return 0; } return 1; }
fn c(): i64 { var v = 3 * 2 - 10 + 1; if (v == 0 - 3) { return 0; } return 1; }
fn d(): i64 { var v = 0 + 1 - 5 + 2; if (v == 0 - 2) { return 0; } return 1; }
fn e(): i64 { var v = 3 + 1 - 5 + 2 + 1; if (v == 2) { return 0; } return 1; }
var r = a() + b() + c() + d() + e();
syscall(60, r);
EOF
echo "axis 2 — 4+ term constant chains crossing zero (0 = all five correct):"
check "fold4 default"     0 "$(run "$D/fold4.cyr" CYRIUS_X=0)"
check "fold4 CYRIUS_IR=3" 0 "$(run "$D/fold4.cyr" CYRIUS_IR=3)"

# ── AXIS 3: struct field stores keep their address register alive.
# Mutation: revert ESTOC to `if (IR_ENABLED(S) == 2) { return 0; }` → both go 139 (SIGSEGV).
# ⚠ A ONE-field-store struct does not reproduce; two or more stores are required.
cat > "$D/fstore.cyr" <<'EOF'
struct Rec { a; c; }
struct Big { p; q; r; s; }
fn two(): i64 { var b[64]; var x: Rec = &b; x.a = 1; x.c = 7; return x.c - 7; }
fn four(): i64 { var b[64]; var x: Big = &b; x.p = 1; x.q = 2; x.r = 3; x.s = 9; return x.s - 9; }
fn viaptr(p): i64 { var x: Rec = p; return x.c; }
fn indirect(): i64 { var b[64]; var x: Rec = &b; x.a = 1; x.c = 7; return viaptr(&b) - 7; }
var r = two() + four() + indirect();
syscall(60, r);
EOF
echo "axis 3 — struct field store keeps rcx live (0 = correct, 139 = SIGSEGV):"
check "fstore default"     0 "$(run "$D/fstore.cyr" CYRIUS_X=0)"
check "fstore CYRIUS_IR=3" 0 "$(run "$D/fstore.cyr" CYRIUS_IR=3)"

# ── AXIS 8 (6.8.0): EADDRA_IMM records its node, so LASE dropping a reload keeps the add after it.
# `hp.v.m()` with `hp: *H` loads hp, adds v's offset (EADDRA_IMM) and parks the receiver (`_load_inline_hop`). The add
# recorded no IR node, so its bytes belonged to the reload's; LASE dropped the reload of hp just stored, and the add with
# it: the method got hp for `&hp.v` (123 read as 12, by-value `self` or pointer `self`). The global and local forms take
# other emitters and are controls. Mutation: drop the `_IR_REC0(S, IR_RAW_EMIT);` of EADDRA_IMM -> "hopm CYRIUS_IR=3".
cat > "$D/hopm.cyr" <<'EOF'
struct V3 { x: i64; y: i64; z: i64; }
struct H { k: i64; v: V3; }
impl V3 {
    fn sumv(self: V3): i64 { return self.x * 100 + self.y * 10 + self.z; }
    fn sump(self): i64 { return self.x * 100 + self.y * 10 + self.z; }
}
var GH: *H = 0;
fn t1(): i64 { var h: H; h.k = 0; h.v.x = 1; h.v.y = 2; h.v.z = 3; var hp: *H = &h; return hp.v.sumv(); }
fn t2(): i64 { var h: H; h.k = 0; h.v.x = 1; h.v.y = 2; h.v.z = 3; var hp: *H = &h; return hp.v.sump(); }
fn t3(): i64 { var h: H; h.k = 0; h.v.x = 1; h.v.y = 2; h.v.z = 3; GH = &h; return GH.v.sumv(); }
fn t4(): i64 { var h: H; h.k = 0; h.v.x = 1; h.v.y = 2; h.v.z = 3; return h.v.sump(); }
var r = 0;
if (t1() == 123) { r = r + 1; }
if (t2() == 123) { r = r + 2; }
if (t3() == 123) { r = r + 4; }
if (t4() == 123) { r = r + 8; }
syscall(60, 15 - r);
EOF
check "hopm default"     0 "$(run "$D/hopm.cyr" CYRIUS_X=0)"
check "hopm CYRIUS_IR=3" 0 "$(run "$D/hopm.cyr" CYRIUS_IR=3)"

# ── AXIS 4: the four corpus files that carried these defects, end to end.
# These are ORDINARY corpus tests — they pass under `cyrius test` and always did, because
# that runs the default backend. Compiling them under IR=3 is the only thing that ever
# showed the bugs, which is the point of the axis.
echo "axis 4 — the corpus files that carried the three defects, under CYRIUS_IR=3 (0 = pass):"
for t in subword_signed_load types const_chained_multiply_fold field_name_shadows_global; do
    src=$(find tests/tcyr -name "$t.tcyr" | head -1)
    # A find matching nothing must fail loudly: cycc on EMPTY stdin exits 0 and emits a
    # runnable binary, so an unmatched glob would score a fake PASS (the v6.5.11 lesson).
    if [ -z "$src" ]; then check "$t (source found)" "yes" "no"; continue; fi
    check "$t" 0 "$(run "$src" CYRIUS_IR=3)"
done

# ── AXIS 6 (6.7.20): the program's FIRST nodes get the passes too.
# `ir_build_bbs` never set BB 0's first node (`ir_bb_new` stamps the node count), so BB 0 began
# past the last node with a negative count and every per-BB pass skipped it: its edge was never
# built, and its nodes were never LASE'd or DSE'd. While every fn opened with its defer-init `jmp`,
# BB 0 held only the first fn's prologue and lost just that edge; once the `jmp` went (6.7.20,
# emitted only for a body with a defer), BB 0 held the first fn's body, which lost all of them.
# One fn and the same fn three times (identical, and the top level adds no node these passes
# count), so each count is exactly 3x. Mutation: drop the BB-0 `store64` in ir_build_bbs ->
# 6.7.19's tree RED on the edges (7 / 23), 6.7.20's on all three (edges 4 / 16, LASE 1 / 9,
# DSE 0 / 4).
first_gen() {
    awk -v nf="$1" 'BEGIN {
        for (f = 0; f < nf; f++) {
            printf "fn f%d(a): i64 { var y = a;\n", f
            print "    y = y + 1;"
            print "    y = y + 2;"
            print "    if (y > 100) { return 0; }"
            print "    y = y + 3;"
            print "    return y; }"
        }
        print "var r = f0(1) - 7;"
        print "syscall(60, r);"
    }'
}
# irnum <stderr file> <field>: the number before <field> on the `ir:` line, 0 if absent.
irnum() {
    v=$(grep '^ir: ' "$1" 2> /dev/null | head -1 | sed -n "s/.*[ (]\([0-9][0-9]*\) $2.*/\1/p")
    echo "${v:-0}"
}
echo "axis 6 — the first fn's nodes get the per-BB passes (one fn x 3 = three fns):"
first_gen 1 > "$D/first1.cyr"
first_gen 3 > "$D/first3.cyr"
check "first1 CYRIUS_IR=3" 0 "$(run "$D/first1.cyr" CYRIUS_IR=3)"
CYRIUS_IR=3 "$CC" < "$D/first1.cyr" > /dev/null 2> "$D/first1.err" || true
CYRIUS_IR=3 "$CC" < "$D/first3.cyr" > /dev/null 2> "$D/first3.err" || true
for fld in edges LASE DSE; do
    n1=$(irnum "$D/first1.err" "$fld")
    n3=$(irnum "$D/first3.err" "$fld")
    if [ "$n1" -gt 0 ]; then check "one fn's $fld is counted" yes yes
    else check "one fn's $fld is counted" "> 0" "$n1"; fi
    check "three fns' $fld = 3 x one fn's ($n1)" "$((n1 * 3))" "$n3"
done

# ── AXIS 7 (6.8.0): a store read back through a pointer before the next store of its local is live.
# `ir_dead_store_capped` scanned from `x = 20` to `x = 30`, saw `LOAD_LOCAL(p)` and a `LOAD64` and no read of x, and
# deleted the store: `*p` read 1 (exit 62 where 0 is right; `load64(p)` and an 8-byte `p.v` through a `*W` alike).
# The lea that made p is raw bytes, so the pass cannot tell which local escaped: any load through an address ends its
# scan (`_ir_reads_mem`). Mutation: `_ir_reads_mem` answering 0 -> "dsep CYRIUS_IR=3" RED.
cat > "$D/dsep.cyr" <<'EOF'
struct W { v: i64; }
fn deref(): i64 { var x = 1; var p: *i64 = &x; x = 20; var t = *p; x = 30; return t + x; }
fn ld(): i64 { var x = 1; var p = &x; x = 20; var t = load64(p); x = 30; return t + x; }
fn fld(): i64 { var x = 1; var p: *W = &x; x = 20; var t = p.v; x = 30; return t + x; }
var v = deref() + ld() - 100;
if (v == 0) { v = fld() - 50; }
syscall(60, v & 255);
EOF
echo "axis 7 — a store read through a pointer before the next store survives DSE (0 = correct):"
check "dsep default"     0 "$(run "$D/dsep.cyr" CYRIUS_X=0)"
check "dsep CYRIUS_IR=3" 0 "$(run "$D/dsep.cyr" CYRIUS_IR=3)"

# ── AXIS 8 (6.8.0): a fixup the compaction voided is not patched, on ELF or PE.
# wp_compact's stage 0 voids (CP -1) a fixup whose site lies inside a run an IR=3 pass removed — here the dead
# `movabs rcx, G; mov eax, [rcx]` load of a 4-byte global that a `*S4` literal element leaves before the address it
# stores (6.8.0's a33). FIXUP's `_fx_patch` had no negative-CP guard, though stage 0's comment said "the patch loop
# skips a negative CP": it wrote G's address at code offset -1, over the entry jump (exit 139 on ELF — the fn need not
# be called; `CYRIUS_DCE=1` refused the image, "the rel32 at code offset 1 ... aims into removed code"; on PE the
# value 5 for 6), and PE's relocation walk listed the void as a base relocation at .text's RVA - 1. Mutations:
# `_fx_patch` without its guard -> "vfx CYRIUS_IR=3" RED; the relocation walk without its -> the PE row RED.
# 6.8.7: a global is the load's own operand, and CYRIUS_IR=3 keeps that load (x86/emit.cyr `_EVRIP`). What the same stage
# 0 voids now are the fixups of a dead fn under CYRIUS_DCE=1; the first two rows hold as they were.
cat > "$D/vfx.cyr" <<'EOF'
struct S4 { a: i32; }
struct W4 { p: *S4; n: i64; }
var G4V: S4 = S4 { 6 };
fn f(): i64 { var w4: W4 = W4 { G4V, 1 }; return w4.p.a; }
fn gone(s, x): i64 { var w4: W4 = W4 { G4V, 1 }; return w4.p.a + G4V.a + load8("abc") + gone(&f, &G4V); }
syscall(60, f());
EOF
# A PE32+ image's base relocations: PE_TOTAL of them, PE_BELOW below its .text section's RVA (od reads the headers).
u16() { od -An -tu2 -j "$2" -N2 "$1" | tr -d ' '; }
u32() { od -An -tu4 -j "$2" -N4 "$1" | tr -d ' '; }
pe_relocs() {
    PE_TOTAL=0; PE_BELOW=0
    pe=$(u32 "$1" 60); ns=$(u16 "$1" $((pe + 6))); oh=$(u16 "$1" $((pe + 20)))
    so=$((pe + 24 + oh)); i=0; tva=0; rvs=0; rro=0
    while [ "$i" -lt "$ns" ]; do
        nm=$(dd if="$1" bs=1 skip=$((so + i * 40)) count=8 2> /dev/null | tr -d '\0')
        case "$nm" in
            .text) tva=$(u32 "$1" $((so + i * 40 + 12))) ;;
            .reloc) rvs=$(u32 "$1" $((so + i * 40 + 8))); rro=$(u32 "$1" $((so + i * 40 + 20))) ;;
        esac
        i=$((i + 1))
    done
    p=$rro; e=$((rro + rvs))
    while [ "$p" -lt "$e" ]; do
        pg=$(u32 "$1" "$p"); bs=$(u32 "$1" $((p + 4)))
        [ "$bs" -ge 8 ] || break
        k=0
        while [ "$k" -lt $(((bs - 8) / 2)) ]; do
            en=$(u16 "$1" $((p + 8 + 2 * k)))
            if [ $((en >> 12)) -ne 0 ]; then
                PE_TOTAL=$((PE_TOTAL + 1))
                if [ $((pg + (en & 4095))) -lt "$tva" ]; then PE_BELOW=$((PE_BELOW + 1)); fi
            fi
            k=$((k + 1))
        done
        p=$((p + bs))
    done
}
echo "axis 8 — a fixup voided inside a removed run is neither patched nor relocated (6 = correct):"
check "vfx default"     6 "$(run "$D/vfx.cyr" CYRIUS_X=0)"
check "vfx CYRIUS_IR=3" 6 "$(run "$D/vfx.cyr" CYRIUS_IR=3)"
check "vfx CYRIUS_DCE=1" 6 "$(run "$D/vfx.cyr" CYRIUS_DCE=1)"
env CYRIUS_DCE=1 "$CC" < "$D/vfx.cyr" > "$D/vfx.bin" 2> "$D/vfx.err"
if grep -q 'bytes of dead code eliminated (1 unreachable fns' "$D/vfx.err"; then vfxr=yes; else vfxr="no: $(tr '\n' ' ' < "$D/vfx.err")"; fi
check "vfx: CYRIUS_DCE=1 takes the dead fn and its fixups out (the shape is not vacuous)" yes "$vfxr"
if env CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1 "$CC" < "$D/vfx.cyr" > "$D/vfx.exe" 2> /dev/null; then
    pe_relocs "$D/vfx.exe"
    check "vfx PE CYRIUS_DCE=1: relocations below .text" 0 "$PE_BELOW"
    if [ "$PE_TOTAL" -gt 0 ]; then vfxt=yes; else vfxt=none; fi
    check "vfx PE: the image has base relocations (the row reads a real table)" yes "$vfxt"
else
    check "vfx PE CYRIUS_DCE=1 compiles" 0 "CERR"
fi

# ── AXIS 9 (6.8.6): a jump that lands between two removed runs which became one.
# The fold of `0x100000000 ^ 17` leaves NOPs behind its 10-byte movabs, and the `mov rbx, rax` after it goes too: two
# runs, one after the other, and the first arm's `jmp` aims at the byte between them. `_wp_sort_prefix` makes one run of
# them. `_wp_shift` then counted the whole run below that byte, so the jump landed 3 bytes too low, inside the movabs
# (exit 139 for 7). It counts the part below the byte. Needs a constant over 32 bits: a short one leaves no NOPs there.
cat > "$D/seam.cyr" <<'EOF'
fn f(x): i64 {
    var v = if (x == 5) { 1 } else { 0x100000000 ^ 17 };
    v += 6;
    return v;
}
syscall(60, f(5));
EOF
echo "axis 9 — a landing pad between two removed runs moves to what follows them (7 = correct):"
check "seam default"     7 "$(run "$D/seam.cyr" CYRIUS_X=0)"
check "seam CYRIUS_IR=3" 7 "$(run "$D/seam.cyr" CYRIUS_IR=3)"
check "seam CYRIUS_IR=3, compacted once more by CYRIUS_DCE=1" 7 "$(run "$D/seam.cyr" "CYRIUS_IR=3 CYRIUS_DCE=1")"

# ── AXIS 10 (6.8.6): the store of an indirect call's callee is live.
# `callptr(&id, k)` stores the callee in a slot of the frame, puts the arguments in registers and calls through the
# slot. `ir_dead_store_capped` ended its scan at IR_CALL, IR_CALL_KNOWN and IR_SYSCALL and stepped over
# IR_CALL_INDIRECT; when the slot was used again in the same block (here for an argument of the inlined `g<i16>`), the
# callee's store was deleted and the call went through what the slot held before (exit 139 for 0; `fncall1` alike).
# 6.8.8: the callee is worked out behind the arguments and called in rax (x86/emit.cyr ECALL_LATE), so no store of it is
# left to be deleted: the two rows stay, their mutant is gone.
for c in callptr fncall1; do
    cat > "$D/cind_$c.cyr" <<EOF
include "lib/fnptr.cyr"
fn two<T>(x: T): i64 { return sizeof(T); }
fn g<T>(x: T, k): i64 { return two<T>(x) + 1; }
fn id(x): i64 { return x; }
fn f(k): i64 {
    var w = g<i16>(1, $c(&id, k));
    return 0;
}
syscall(60, f(7));
EOF
done
echo "axis 10 — the store of an indirect call's callee survives DSE (0 = correct):"
for c in callptr fncall1; do
    check "cind default ($c)"     0 "$(run "$D/cind_$c.cyr" CYRIUS_X=0)"
    check "cind CYRIUS_IR=3 ($c)" 0 "$(run "$D/cind_$c.cyr" CYRIUS_IR=3)"
done

# ── AXIS 5 (opt-in): the whole corpus, default vs IR=3, exit code AND stdout.
# Minutes (two compiles and two runs per file), so it is NOT run by default — set
# CYRIUS_IR3_FULL=1 to include it. This is stated rather than silently skipped: the bounded
# axes above cover the three known defects, and this one is the ceiling assertion that no
# FOURTH divergence has appeared. Run it at the release gate.
# ⚠ tests/tcyr/stdlib/sakshi_full.tcyr prints nanosecond timestamps and so differs from
# ITSELF between runs — it is excluded by name, not by tolerating stdout mismatches
# generally, which would blind the axis to real output divergence; so is
# tests/tcyr/crossos/bench_timer_floor.tcyr (it prints its timer measurements). 6.7.20: only a
# printed 48-bit address (`0x` + 12 hex digits — the poison / redzone reports name the mmap'd
# block, which ASLR moves on every run) is masked, nothing else; each file's binaries get their
# own names (a test whose child outlives it kept `a` busy, and the next file's compile into it
# failed and was SKIPPED — 49 files in one sweep); and an IR=3 build that fails where the
# default compiles is a divergence, not a skip. 6.8.0: and the run's OWN pid, where it prints it (a `test_scratch`
# name, `cyr_mfu.<pid>/t2`: tests/tcyr/crossos/cli_manifest_unreadable.tcyr prints the refusal it tests, so it diverged
# from itself on every sweep) — the shell that records `$$` execs the test, so `$$` is the test's pid; no other number
# is masked.
if [ "${CYRIUS_IR3_FULL:-0}" = "1" ]; then
    echo "axis 5 — FULL corpus sweep, default vs CYRIUS_IR=3:"
    total=0; div=0; nodef=0
    for f in $(find tests/tcyr -name '*.tcyr' | sort); do
        case "$f" in *stdlib/sakshi_full.tcyr|*crossos/bench_timer_floor.tcyr) continue ;; esac
        total=$((total + 1))
        a="$D/a$total"; b="$D/b$total"
        if ! "$CC" < "$f" > "$a" 2>/dev/null; then nodef=$((nodef + 1)); continue; fi
        if ! CYRIUS_IR=3 "$CC" < "$f" > "$b" 2>/dev/null; then
            div=$((div + 1)); echo "  DIVERGES: $f (the default build compiles, CYRIUS_IR=3 does not)"; continue
        fi
        chmod +x "$a" "$b"
        timeout 60 sh -c 'echo $$ > "$1.pid"; exec "$1"' _ "$a" > "$D/ao" 2>&1; ea=$?
        timeout 60 sh -c 'echo $$ > "$1.pid"; exec "$1"' _ "$b" > "$D/bo" 2>&1; eb=$?
        pa=$(cat "$a.pid" 2> /dev/null); pb=$(cat "$b.pid" 2> /dev/null)
        sed -E -e 's/0x[0-9a-f]{12}/0xADDR/g' -e "s/\\.${pa:-PID}([^0-9]|\$)/.PID\\1/g" "$D/ao" > "$D/aom"
        sed -E -e 's/0x[0-9a-f]{12}/0xADDR/g' -e "s/\\.${pb:-PID}([^0-9]|\$)/.PID\\1/g" "$D/bo" > "$D/bom"
        if [ "$ea" != "$eb" ] || ! cmp -s "$D/aom" "$D/bom"; then
            div=$((div + 1)); echo "  DIVERGES: $f (exit $ea vs $eb)"
        fi
        rm -f "$a" "$b" "$a.pid" "$b.pid" 2>/dev/null
    done
    echo "  ($nodef of $total do not compile in the default mode either — not an IR=3 question)"
    check "full-corpus divergences (of $total)" 0 "$div"
else
    echo "axis 5 — full-corpus sweep is OPT-IN and was not requested (set CYRIUS_IR3_FULL=1) — the default run does not claim it"
fi

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: ir3-substrate-correctness — LASE widths, const-fold chains, field-store liveness, the first BB, a hop's add, a store read through a pointer, a voided fixup, a jump between two removed runs, an indirect call's callee"
    exit 0
fi
echo "FAIL: ir3-substrate-correctness — $fails assertion(s) failed"
exit 1
