#!/bin/sh
# tests/gates/codegen/optimizer_shapes.sh — 6.8.8
#
# PROGRAMS THAT AN OPTIMIZER GOT WRONG ONCE GIVE THE RIGHT ANSWER IN EVERY BUILD: plain, CYRIUS_RELEASE=1, CYRIUS_DCE=1 and
# both. Each was a wrong value or a crash under the passes that CYRIUS_IR=3 turned on (6.5.2 to 6.8.7, gone since 6.8.8),
# with the corpus green without them. The passes are gone; the shapes are what any other one can get wrong as well.
#
#   width     a store narrower than 64 bits leaves the whole value in the register, and the load behind it is what cuts and
#             extends it: `var x: i8 = 256` is 0
#   chain     a chain of four constants or more whose value crosses 0 (`3 + 1 - 5 + 2`), and one that is worked out over a
#             store that nobody reads (`dead`)
#   guard     a constant worked out right before a jump: `return K;` that is not the end of its fn
#   fields    two field stores through one pointer: the second one's address is no dead value
#   hop       a method of a struct field reached through a pointer local that was just stored: it gets the field's address
#   alias     a store read back through a pointer before the next store to its local
#   seam      a jump that lands between two pieces of code that both went
#   callee    the store of an indirect call's callee, whose slot is used again in the same block
#   switch    a table switch right behind the comparison that guards its table
#   first     the program's first fn is treated as the second and third are
#   large     the filed program of 3.0 MB (400 fns of 500 statements), and one of 150,000 basic blocks: they compile, and in
#             time (300 s)
#   same      two builds of one source are the same bytes, plain and with CYRIUS_RELEASE=1
#   gone      an address of code that CYRIUS_DCE=1 took out is neither written (ELF, PE) nor listed among a PE's relocations
#   whole     asked for by OPTIMIZER_SHAPES_WHOLE=1: every .tcyr prints and exits the same with CYRIUS_RELEASE=1 as without
#
# mutant: voided_fixup_patched src/backend/x86/fixup.cyr _fx_patch "        if (coff >= 0) {\n            if (ftype == 2) {" => "        if (coff >= 0 - 1) {\n            if (ftype == 2) {" -> "gone: CYRIUS_DCE=1"
# mutant: voided_fixup_relocated src/backend/pe/emit.cyr _pe_reloc_layout "        if (L64(_fixup_base + rl_fi * 16) < 0) { rl_ft = 2; }" => "        if (L64(_fixup_base + rl_fi * 16) < 0 - 1) { rl_ft = 2; }" -> "gone: PE, relocations below .text"
# CHANGELOG [6.8.8]; each shape's own story: [6.5.2] [6.5.5] [6.5.34] [6.7.14] [6.7.15] [6.7.20] [6.8.0] [6.8.6]
set -u
G=optimizer_shapes
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_RELEASE CYRIUS_TARGET_WIN CYRIUS_MACHO CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# builds <row> <source> <exit code> <environment>...: compile it in each and run what comes out. An empty image runs as an
# empty shell script and exits 0, so it is judged before.
builds() {
    row=$1; src=$2; want=$3; shift 3
    for e in "$@"; do
        rc=0; env $e timeout 300 "$CC" < "$src" > "$T/bin" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/bin" ]; then bad "$row: $e: does not compile (rc $rc): $(grep -m1 '^error' "$T/err")"; continue; fi
        chmod +x "$T/bin"; got=0; timeout 60 "$T/bin" > /dev/null 2>&1 || got=$?
        if [ "$got" = "$want" ]; then ok "$row: $e"; else bad "$row: $e: exit $got, want $want"; fi
    done
}
all() { builds "$1" "$T/$1.cyr" "$2" CYRIUS_DCE=0 CYRIUS_RELEASE=1 CYRIUS_DCE=1 "CYRIUS_RELEASE=1 CYRIUS_DCE=1"; }

cat > "$T/width.cyr" <<'EOF'
fn a(): i64 { var x: i8 = 256; if (x == 0) { return 0; } return 1; }
fn b(): i64 { var x: i16 = 65535; if (x == 0 - 1) { return 0; } return 2; }
fn c(): i64 { var x: i8 = 255; x = x + 1; if (x == 0) { return 0; } return 4; }
syscall(60, a() + b() + c());
EOF
all width 0
cat > "$T/chain.cyr" <<'EOF'
fn a(): i64 { var v = 3 + 1 - 5 + 2; if (v == 1) { return 0; } return 1; }
fn b(): i64 { var v = 100 + 1 - 200 + 5; if (v == 0 - 94) { return 0; } return 1; }
fn c(): i64 { var v = 3 * 2 - 10 + 1; if (v == 0 - 3) { return 0; } return 1; }
fn d(): i64 { var v = 0 + 1 - 5 + 2; if (v == 0 - 2) { return 0; } return 1; }
fn e(): i64 { var v = 3 + 1 - 5 + 2 + 1; if (v == 2) { return 0; } return 1; }
fn dead(): i64 { var r = 0; r = r + 10; r = r + 100; return r; }
syscall(60, a() + b() + c() + d() + e() + dead() - 110);
EOF
all chain 0
cat > "$T/guard.cyr" <<'EOF'
fn f(n) { if (n > 0) { return 0x700000063 & 255; } return 42; }
var x = f(1);
syscall(60, x);
EOF
all guard 99
cat > "$T/fields.cyr" <<'EOF'
struct Rec { a; c; }
struct Big { p; q; r; s; }
fn two(): i64 { var b[64]; var x: Rec = &b; x.a = 1; x.c = 7; return x.c - 7; }
fn four(): i64 { var b[64]; var x: Big = &b; x.p = 1; x.q = 2; x.r = 3; x.s = 9; return x.s - 9; }
fn viaptr(p): i64 { var x: Rec = p; return x.c; }
fn indirect(): i64 { var b[64]; var x: Rec = &b; x.a = 1; x.c = 7; return viaptr(&b) - 7; }
var r = two() + four() + indirect();
syscall(60, r);
EOF
all fields 0
cat > "$T/hop.cyr" <<'EOF'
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
syscall(60, (t1() != 123) + (t2() != 123) * 2 + (t3() != 123) * 4 + (t4() != 123) * 8);
EOF
all hop 0
cat > "$T/alias.cyr" <<'EOF'
struct W { v: i64; }
fn deref(): i64 { var x = 1; var p: *i64 = &x; x = 20; var t = *p; x = 30; return t + x; }
fn ld(): i64 { var x = 1; var p = &x; x = 20; var t = load64(p); x = 30; return t + x; }
fn fld(): i64 { var x = 1; var p: *W = &x; x = 20; var t = p.v; x = 30; return t + x; }
syscall(60, (deref() != 50) + (ld() != 50) * 2 + (fld() != 50) * 4);
EOF
all alias 0
cat > "$T/seam.cyr" <<'EOF'
fn f(x): i64 {
    var v = if (x == 5) { 1 } else { 0x100000000 ^ 17 };
    v += 6;
    return v;
}
syscall(60, f(5));
EOF
all seam 7
cat > "$T/callee.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn two<T>(x: T): i64 { return sizeof(T); }
fn g<T>(x: T, k): i64 { return two<T>(x) + 1; }
fn id(x): i64 { return x; }
fn f(k): i64 { var w = g<i16>(1, callptr(&id, k)); return w - 3; }
fn h(k): i64 { var w = g<i16>(1, fncall1(&id, k)); return w - 3; }
syscall(60, f(7) + h(7));
EOF
all callee 0
cat > "$T/switch.cyr" <<'EOF'
var g_ammo = 3;
fn try_fire(w): i64 {
    switch (w) {
        case 1: { return 1; }
        case 6: { return 1; }
        case 2: {
            if (g_ammo <= 0) { return 0; }
            g_ammo -= 1;
            return 1;
        }
        case 3: { return 1; }
        case 4: { return 1; }
        case 5: { return 1; }
        case 7: { return 1; }
    }
    return 0;
}
var r = try_fire(2);
syscall(60, r);
EOF
all switch 1
awk 'BEGIN {
    for (f = 0; f < 3; f++) {
        printf "fn f%d(a): i64 { var y = a;\n", f
        print "    y = y + 1;"; print "    y = y + 2;"; print "    if (y > 100) { return 0; }"; print "    y = y + 3;"; print "    return y; }"
    }
    print "syscall(60, f0(1) * 100 + f1(1) * 10 + f2(1) - 777);" }' > "$T/first.cyr"
all first 0

REPRO=docs/development/issues/repros/2026-10-08-ir-heap-bands-fixed-offsets-and-caps.sh
if [ -f "$REPRO" ] && sh "$REPRO" > "$T/large.cyr" && [ "$(wc -c < "$T/large.cyr")" -ge 3000000 ]; then
    builds "large, statements" "$T/large.cyr" 203 CYRIUS_DCE=0 CYRIUS_RELEASE=1
else bad "large: the filed program's generator $REPRO is missing, or does not write its 3.0 MB"; fi
awk 'BEGIN {
    print "var x = 0;"
    for (f = 0; f < 150; f++) {
        printf "fn g%d(a) { var y = a;\n", f
        for (i = 0; i < 500; i++) print "    if (y) { y = 0; }"
        print "    return y; }"
    }
    print "x = g0(9) + 203;"; print "syscall(60, x & 255);" }' > "$T/blocks.cyr"
builds "large, blocks" "$T/blocks.cyr" 203 CYRIUS_DCE=0 CYRIUS_RELEASE=1

for f in tests/tcyr/codegen/switch_dispatch.tcyr tests/tcyr/stdlib/vec_sort.tcyr programs/cyrfmt.cyr; do
    for e in CYRIUS_DCE=0 CYRIUS_RELEASE=1; do
        env $e "$CC" < "$f" > "$T/o1" 2> /dev/null || true
        env $e "$CC" < "$f" > "$T/o2" 2> /dev/null || true
        if [ -s "$T/o1" ] && cmp -s "$T/o1" "$T/o2"; then ok "same: $e $f"; else bad "same: $e $f: two builds differ, or are empty"; fi
    done
done

# ── gone ─────────────────────────────────────────────────────────────────────────────────────────
# wp_compact voids (position -1) an address whose place it took out: here those of a dead fn, a global's, a string's and a
# fn's. Written all the same, it lay over the entry jump at -1 (exit 139); a PE's relocation list named .text's start - 1.
cat > "$T/gone.cyr" <<'EOF'
struct S4 { a: i32; }
struct W4 { p: *S4; n: i64; }
var G4V: S4 = S4 { 6 };
fn f(): i64 { var w4: W4 = W4 { G4V, 1 }; return w4.p.a; }
fn gone(s, x): i64 { var w4: W4 = W4 { G4V, 1 }; return w4.p.a + G4V.a + load8("abc") + gone(&f, &G4V); }
syscall(60, f());
EOF
builds gone "$T/gone.cyr" 6 CYRIUS_DCE=0 CYRIUS_RELEASE=1 CYRIUS_DCE=1 "CYRIUS_RELEASE=1 CYRIUS_DCE=1"
CYRIUS_DCE=1 "$CC" < "$T/gone.cyr" > "$T/bin" 2> "$T/err" || true
if grep -q 'bytes of dead code eliminated (1 unreachable fns' "$T/err"; then ok "gone: the dead fn went, its addresses with it"
else bad "gone: the dead fn stays, so the rows above prove nothing: $(tr '\n' ' ' < "$T/err")"; fi
# A PE32+ image's base relocations: PE_TOTAL of them, PE_BELOW below its .text section's address (od reads the headers).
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
if CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1 "$CC" < "$T/gone.cyr" > "$T/gone.exe" 2> "$T/err" && [ -s "$T/gone.exe" ]; then
    pe_relocs "$T/gone.exe"
    if [ "$PE_TOTAL" -gt 0 ] && [ "$PE_BELOW" = 0 ]; then ok "gone: PE, relocations below .text: 0 of $PE_TOTAL"
    else bad "gone: PE, relocations below .text: $PE_BELOW of $PE_TOTAL (want none, of some)"; fi
else bad "gone: does not compile for PE with CYRIUS_DCE=1: $(grep -m1 '^error' "$T/err")"; fi

# ── whole ────────────────────────────────────────────────────────────────────────────────────────
# Some minutes. A file that prints a clock's reading differs from itself: two are left out by name. A printed address
# (`0x` and 12 digits) and the run's own process id are masked, nothing else.
if [ "${OPTIMIZER_SHAPES_WHOLE:-0}" = 1 ]; then
    n=0; div=0
    find tests/tcyr -name '*.tcyr' | sort > "$T/list"
    while read -r f; do
        case "$f" in *stdlib/sakshi_full.tcyr | *crossos/bench_timer_floor.tcyr) continue ;; esac
        n=$((n + 1)); a="$T/a$n"; b="$T/b$n"
        "$CC" < "$f" > "$a" 2> /dev/null || { echo "  does not compile, plain: $f"; continue; }
        CYRIUS_RELEASE=1 "$CC" < "$f" > "$b" 2> /dev/null || { div=$((div + 1)); echo "  differs: $f does not compile with CYRIUS_RELEASE=1"; continue; }
        chmod +x "$a" "$b"
        for x in "$a" "$b"; do
            xr=0; timeout 60 sh -c 'echo $$ > "$1.pid"; exec "$1"' _ "$x" > "$x.out" 2>&1 < /dev/null || xr=$?
            sed -E -e 's/0x[0-9a-f]{12}/0xADDR/g' -e "s/\\.$(cat "$x.pid")([^0-9]|\$)/.PID\\1/g" "$x.out" > "$x.txt"; echo "exit $xr" >> "$x.txt"
        done
        cmp -s "$a.txt" "$b.txt" || { div=$((div + 1)); echo "  differs: $f"; }
        rm -f "$a" "$b" "$a".* "$b".*
    done < "$T/list"
    if [ "$div" = 0 ] && [ "$n" -ge 1000 ]; then ok "whole: $n files, none differs"; else bad "whole: $div of $n files differ (want none, of 1,000 or more)"; fi
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: what an optimizer got wrong once is right in every build"
