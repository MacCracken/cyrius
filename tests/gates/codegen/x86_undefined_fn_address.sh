#!/bin/sh
# x86_undefined_fn_address.sh — 6.8.4. With --allow-undef the address of a fn that nothing defines is 0 in every image
# the x86_64 backend writes, as on aarch64 and riscv64 (dce_word_compaction.sh's row `undefined`).
#
# WHY. Such a fn has no start, its table entry is -1, and the address was the first instruction's minus 1: not 0, and no
# fn. A program that asks `if (p != 0)` before it calls took it for one and jumped there. An image that moves needs more
# than another number: its `lea` cannot say 0, and a PE's loader adds the move to every address with a relocation.
#
# Rows, each with CYRIUS_DCE=1 and without:
#   report    the filed program, as it was written, prints 0: ELF, --pie, CYRIUS_WX=0, CYRIUS_RELEASE=1, and PE under wine
#   held      so does each place that holds the address: a global's initialiser, a local, a struct's field, an argument, a
#             returned value, a closure, a condition, a sum, the right side of a difference and what is stored (6.8.7:
#             there the lea names rcx, x86/opnd.cyr); and a fn that is defined keeps its address
#   call      a call of such a fn is a trap (SIGILL)
#   read      the images this box does not run hold a load of 0: `shared;`, `kernel;` in its three forms, agnos, x86_64
#             Mach-O, and UEFI, where the load has no relocation and the one of a defined fn has
#   object    an `object;` leaves the name to the linker: cyrld gives it the address another object defines
#   unflagged without --allow-undef only a dead body can name one, and its bytes stay what they were
#
# mutant: address_of_none src/backend/x86/fixup.cyr _fx_fn_is_zero "if (L64(_fnt_offsets + idx * 8) < 0) { return 1; }" => "" -> "report: main CYRIUS_PIE=0 CYRIUS_DCE=0"
# mutant: one_mark_known src/backend/x86/fixup.cyr _fx_fn_is_zero "if (L64(_fnt_offsets + idx * 8) < 0) { return 1; }" => "if (L64(_fnt_offsets + idx * 8) == 0 - 1) { return 1; }" -> "held: main_win CYRIUS_PIE=0 CYRIUS_DCE=1"
# mutant: lea_kept src/backend/x86/fixup.cyr _fx_patch_fn "            store8(pl, 0xC7);\n            store8(pl + 1, 0xC0 | ((load8(pl + 1) >> 3) & 7));\n" => "" -> "report: main CYRIUS_PIE=1 CYRIUS_DCE=0"
# mutant: register_lost src/backend/x86/fixup.cyr _fx_patch_fn "store8(pl + 1, 0xC0 | ((load8(pl + 1) >> 3) & 7));" => "store8(pl + 1, 0xC0);" -> "held: main CYRIUS_PIE=1 CYRIUS_DCE=0"
# mutant: patched_twice src/backend/x86/fixup.cyr _fx_patch_fn "        if (load8(pl) == 0x8D) {" => "        if (load8(pl) != 0) {" -> "held: main CYRIUS_PIE=1 CYRIUS_DCE=1"
# mutant: shared_as_fixed src/backend/x86/fixup.cyr _fx_patch_fn "if (kmode != 2 && _pie_mode == 0) {" => "if (_pie_mode == 0) {" -> "read: shared;"
# mutant: zero_relocated src/backend/pe/emit.cyr _pe_reloc_layout "if (_fx_fn_is_zero(rl_raw & 0x00FFFFFFFFFFFFFF) == 1) { rl_ft = 2; }" => "" -> "read: UEFI"
# mutant: call_goes_on src/backend/x86/fixup.cyr _fx_patch_call "if (target < 0) {" => "if (target < 0 - 9) {" -> "call: CYRIUS_PIE=0"
# mutant: object_name_dropped src/backend/x86/fixup.cyr EMITELF_OBJ "        elif (ftype == 3) {" => "        elif (ftype == 3 && L64(_fnt_offsets + idx * 8) < 0) { }\n        elif (ftype == 3) {" -> "object: "
# mutant: unflagged_changed src/backend/x86/fixup.cyr _fx_fn_is_zero "if (_allow_undef == 0) { return 0; }" => "" -> "unflagged: "
# CHANGELOG [6.8.4]
#
# Exit 77 = no wine, named: the rows that run no PE are green then.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=x86_undefined_fn_address
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_ELF64_KERNEL CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_PIE CYRIUS_POISON \
    CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
CANT=""

cat > "$T/report.cyr" <<'EOS'
fn dead1(x): i64 { var y = x * 3; return y + nosuch(y); }
fn dead2(x): i64 { var y = x * 5; return y - dead1(y); }
fn pr(v): i64 { var b[24]; var i = 23; store8(&b + 23, 10); if (v == 0) { i = i - 1; store8(&b + i, 48); } while (v != 0) { i = i - 1; var d = v & 15; if (d > 9) { d = d + 39; } store8(&b + i, 48 + d); v = v >> 4; } syscall(1, 1, &b + i, 24 - i); return 0; }
var k = 0;
if (k == 1) { nosuch(3); }
var p = &nosuch;
pr(p);
syscall(60, 5);
EOS
# Bit n of what `held` prints is place n, wrong. The dead fn's own global and string move a PE's data with the flag, so
# its relocations are listed a second time, when the fn has been reported and its table entry is another number.
{ cat <<'EOS'
include "lib/fnptr.cyr"
struct Box { a: i64; f: i64; }
var never = 0;
fn first(): i64 { if (never == 1) { nosuch(1); both(1); } return 0; }
var g1 = &nosuch;
var g2 = &both;
var gdead: i64[512];
fn dead3(x): i64 { gdead[x] = x; return load8("only a dead fn reads this" + x); }
fn real(x): i64 { return x + 1; }
fn addr(): i64 { return &nosuch; }
fn is0(p): i64 { if (p == 0) { return 1; } return 0; }
fn held(): i64 {
    var bad = 0;
    if (g1 != 0) { bad = bad | 1; }
    if (g2 != 0) { bad = bad | 2; }
    if (addr() != 0) { bad = bad | 4; }
    var x = &nosuch;
    if (x != 0) { bad = bad | 8; }
    if (&nosuch) { bad = bad | 16; }
    var b = Box { 1, &nosuch };
    if (b.f != 0) { bad = bad | 32; }
    if (is0(&nosuch) != 1) { bad = bad | 64; }
    if (&nosuch + 5 != 5) { bad = bad | 128; }
    var c = |z| z + &nosuch;
    if (fncall1(c, 3) != 3) { bad = bad | 256; }
    if (&real == 0) { bad = bad | 512; }
    if (fncall1(&real, 4) != 5) { bad = bad | 1024; }
    if (x == 9) { both(1); }
    var n = never + 6;
    if (n - &nosuch != 6) { bad = bad | 2048; }
    if ((n ^ &both) != 6) { bad = bad | 4096; }
    if (n - &real == 6) { bad = bad | 8192; }
    var m: i64[2];
    m[never] = &nosuch;
    m[never + 1] = &real;
    if (m[0] != 0 || m[1] != &real) { bad = bad | 16384; }
    return bad;
}
EOS
sed -n 3p "$T/report.cyr"; echo 'first(); pr(held()); syscall(60, 5);'; } > "$T/held.cyr"
printf 'var k = 1;\nif (k == 1) { nosuch(3); }\nsyscall(60, 5);\n' > "$T/call.cyr"
# `addr` and `raddr` are what the rows that read an image look at.
READ='var never = 0; if (never == 1) { nosuch(1); }
fn real(): i64 { return 3; }
fn addr(): i64 { return &nosuch; }
fn raddr(): i64 { return &real; }
var g = 0; g = addr() + raddr();'
echo "$READ" > "$T/plain.cyr"
{ echo 'kernel;'; echo "$READ"; } > "$T/kernel.cyr"
printf 'shared;\nvar never = 0;\nfn first(): i64 { if (never == 1) { nosuch(1); } return 0; }\n%s\n' "$(echo "$READ" | sed -n '2,4p')" > "$T/shared.cyr"
printf 'fn real(): i64 { return 3; }\nfn addr(): i64 { nosuch(1); return &nosuch; }\nsyscall(60, real());\n' > "$T/dead.cyr"

u() { od -An -v -tu"$3" -j"$2" -N"$3" "$1" | tr -d ' '; }   # u <file> <offset> <size>
pe_at() {   # pe_at <PE> <rva>: its place in the file, by the section table
    h=$(u "$1" 60 4); n=$(u "$1" $((h + 6)) 2); s=$((h + 24 + $(u "$1" $((h + 20)) 2)))
    while [ "$n" -gt 0 ]; do
        v=$(u "$1" $((s + 12)) 4)
        if [ "$2" -ge "$v" ] && [ "$2" -lt $((v + $(u "$1" $((s + 16)) 4))) ]; then echo $(($2 - v + $(u "$1" $((s + 20)) 4))); return; fi
        n=$((n - 1)); s=$((s + 40))
    done
    echo 0
}
# load <image> <symbol map> <fn>: the fn's address load, `48b8` and its imm64 or `488d05` / `48c7c0` and four bytes; for
# a PE ` relocated` after it when the relocation table names the imm64
load() {
    va=$(sed -n "s/ $3\$//p" "$2"); [ -n "$va" ] || { echo "no $3 in the map"; return; }
    va=$((0x$va)); rva=0
    case $(u "$1" 0 2) in
        23117) h=$(u "$1" 60 4); rva=$((va - $(u "$1" $((h + 48)) 8))); at=$(pe_at "$1" $rva) ;;                      # MZ
        64207) at=$((va - 4294967296)) ;;                                                                              # Mach-O
        *) if [ "$(u "$1" 4 1)" = 2 ]; then at=$((va - $(u "$1" 80 8) + $(u "$1" 72 8))); else at=$((va - $(u "$1" 60 4) + $(u "$1" 56 4))); fi ;;
    esac
    # the first one in the body: <bytes before it> <the load>
    od -An -v -tx1 -w1 -j"$at" -N64 "$1" | awk '{ b = b $1 }
        END { for (i = 1; i < length(b); i += 2) { t = substr(b, i, 6)
            if (substr(t, 1, 4) == "48b8") { print (i - 1) / 2, substr(b, i, 20); exit }
            if (t == "488d05" || t == "48c7c0") { print (i - 1) / 2, substr(b, i, 14); exit } }
            print "- no load in " b }' > "$T/code"
    read -r before l < "$T/code"
    r=""
    if [ "$rva" != 0 ] && [ "$before" != - ]; then
        d=$((h + 176))
        r=$(od -An -v -tu2 -w2 -j"$(pe_at "$1" "$(u "$1" $d 4)")" -N"$(u "$1" $((d + 4)) 4)" "$1" | awk -v want=$((rva + before + 2)) '
            { w[NR - 1] = $1 }
            END { for (i = 0; i < NR; i += n) { n = (w[i + 2] + w[i + 3] * 65536) / 2; if (n < 4) exit
                for (k = 4; k < n; k++) if (int(w[i + k] / 4096) == 10 && w[i] + w[i + 1] * 65536 + w[i + k] % 4096 == want) print " relocated" } }')
    fi
    echo "$l$r"
}
# built <row> <compiler> <program> <flag or ''> [VAR=value ...]: $T/x and $T/syms
built() {
    b_r=$1; b_c=$2; b_p=$3; b_f=$4; shift 4; rc=0
    env "$@" CYRIUS_SYMS="$T/syms" "$b_c" $b_f < "$T/$b_p.cyr" > "$T/x" 2> "$T/e" || rc=$?
    [ "$rc" = 0 ] && [ -s "$T/x" ] || { bad "$b_r does not compile, rc $rc: $(grep -m1 '^error' "$T/e")"; return 1; }
}

ZERO=48b80000000000000000
PIEZ=48c7c000000000
for d in $(drivers backend=x86); do
    drv_emit "$d" "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    X="$T/$d.emit"; r0=$GATE_FAILS
    case $(drv "$d" target) in
        elf-x86_64) MODES="CYRIUS_PIE=0 CYRIUS_PIE=1 CYRIUS_WX=0 CYRIUS_RELEASE=1" ;;
        pe-x86_64) MODES="CYRIUS_PIE=0" ;;
        macho-x86_64) MODES="" ;;     # `read`, below
        *) bad "report: src/$d.cyr writes $(drv "$d" target), and this gate has no row for it"; continue ;;
    esac
    [ -n "$MODES" ] || continue
    drv_runs "$d" || { CANT="$CANT${CANT:+, }$DRV_WHY"; continue; }
    for m in $MODES; do for c in 0 1; do for p in report held; do
        r="$p: $d $m CYRIUS_DCE=$c"
        built "$r" "$X" $p --allow-undef $m CYRIUS_DCE=$c || continue
        rc=0; DRV_TIMEOUT=60 drv_run "$d" "$T" "$T/x" > "$T/o" 2> /dev/null < /dev/null || rc=$?
        o=$(tr -d '\r' < "$T/o" | head -c 80)
        [ "$rc" = 5 ] && [ "$o" = 0 ] || bad "$r exits $rc, want 5, and prints '$o', want 0"
    done; done; done
    [ "$GATE_FAILS" = "$r0" ] && ok "report, held: $d: the address is 0 in every place that holds it"
done

r0=$GATE_FAILS
for m in CYRIUS_PIE=0 CYRIUS_PIE=1; do for c in 0 1; do
    built "call: $m CYRIUS_DCE=$c" "$CC" call --allow-undef $m CYRIUS_DCE=$c || continue
    chmod +x "$T/x"; rc=0; ( timeout 20 "$T/x"; exit $? ) > /dev/null 2>&1 || rc=$?
    [ "$rc" = 132 ] || bad "call: $m CYRIUS_DCE=$c exits $rc, want 132 (SIGILL)"
done; done
[ "$GATE_FAILS" = "$r0" ] && ok "call: a call of a fn that nothing defines is a trap"

# reads <row> <program> <the load of 0> <what the other load begins with> [VAR=value ...]
reads() {
    r=$1; p=$2; z=$3; o=$4; shift 4; r0=$GATE_FAILS
    for c in 0 1; do
        built "read: $r CYRIUS_DCE=$c" "$CC" "$p" --allow-undef "$@" CYRIUS_DCE=$c || continue
        got=$(load "$T/x" "$T/syms" addr); [ "$got" = "$z" ] || bad "read: $r CYRIUS_DCE=$c: the load is '$got', want '$z'"
        got=$(load "$T/x" "$T/syms" raddr)
        case $got in "$z" | "$z "*) bad "read: $r CYRIUS_DCE=$c: a fn that is defined has the address 0" ;; $o) ;;
            *) bad "read: $r CYRIUS_DCE=$c: a defined fn's load is '$got', want $o" ;; esac
    done
    [ "$GATE_FAILS" = "$r0" ] && ok "read: $r: the load is $z"
}
reads "shared;" shared $PIEZ '488d05*'
reads "kernel;" kernel $ZERO '48b8*'
reads "kernel; --pie" kernel $PIEZ '488d05*' CYRIUS_PIE=1
reads "kernel; ELF64" kernel $ZERO '48b8*' CYRIUS_ELF64_KERNEL=1
reads "agnos" plain $ZERO '48b8*' CYRIUS_TARGET_AGNOS=1
reads "x86_64 Mach-O" plain $ZERO '48b8*' CYRIUS_MACHO=1
reads "PE" plain $ZERO '48b8* relocated' CYRIUS_TARGET_WIN=1
reads "UEFI" plain $ZERO '48b8* relocated' CYRIUS_TARGET_EFI=1

r0=$GATE_FAILS
printf 'object;\nfn far(): i64 { return &other; }\nfn call(x): i64 { return other(x); }\n' | sed '2{h;d};3{G}' > "$T/o1.cyr"
printf 'object;\nfn other(x): i64 { return x * 2; }\nvar r = 9;\nif (far() == &other) { r = call(3); }\nsyscall(60, r);\n' > "$T/o2.cyr"
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/e" && [ -s "$T/cyrld" ] && chmod +x "$T/cyrld" || { echo "FAIL: $G: cyrld does not build: $(grep -m1 '^error' "$T/e")"; exit 1; }
for f in "" --allow-undef; do
    built "object: '$f'" "$CC" o1 "$f" CYRIUS_DCE=0 || continue
    mv "$T/x" "$T/o1.o"
    built "object: '$f'" "$CC" o2 "$f" CYRIUS_DCE=0 || continue
    mv "$T/x" "$T/o2.o"; rc=0
    "$T/cyrld" -o "$T/linked" "$T/o2.o" "$T/o1.o" > "$T/e" 2>&1 && chmod +x "$T/linked" || { bad "object: '$f': cyrld: $(head -c 200 "$T/e")"; continue; }
    timeout 20 "$T/linked" > /dev/null 2>&1 || rc=$?
    [ "$rc" = 6 ] || bad "object: '$f': the linked program exits $rc, want 6 (9: the address is not the one of the fn that is called)"
done
[ "$GATE_FAILS" = "$r0" ] && ok "object: the linker names the fn, with the flag and without"

r0=$GATE_FAILS
for m in "CYRIUS_PIE=0 48b8" "CYRIUS_PIE=1 488d05"; do
    built "unflagged: ${m% *}" "$CC" dead "" "${m% *}" || continue
    got=$(load "$T/x" "$T/syms" addr)
    case $got in $ZERO | $PIEZ) bad "unflagged: ${m% *}: the dead body's load is '$got'" ;; "${m#* }"*) ;; *) bad "unflagged: ${m% *}: the dead body's load is '$got', want ${m#* }.." ;; esac
done
[ "$GATE_FAILS" = "$r0" ] && ok "unflagged: a dead body that names one is what it was"

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL $G: $GATE_FAILS wrong"; exit 1; fi
if [ -n "$CANT" ]; then echo "SKIP $G: $GATE_ROWS rows green; not run: $CANT"; exit 77; fi
echo "PASS $G: $GATE_ROWS rows: with --allow-undef the address of a fn that nothing defines is 0 in every x86_64 image"
exit 0
