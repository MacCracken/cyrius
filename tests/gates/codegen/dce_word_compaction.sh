#!/bin/sh
# dce_word_compaction.sh — 6.8.4. CYRIUS_DCE=1 takes the dead bodies out of an aarch64 and a riscv64 image, and what
# stays goes where it went.
#
# WHY. x86_64's elimination repairs the jumps its emitters recorded. aarch64 and riscv64 record none, so through 6.8.3 a
# dead body was filled with nops there and the image kept its size. Now the pass reads each word that stays, asks where
# it goes and writes it again (src/backend/common/dce_words.cyr). A word it reads wrong, or does not see, is a program
# that jumps into the middle of another fn, so each kind of place that holds a distance or an address has a row.
#
# Rows, on aarch64 and on riscv64 (@ stands for the two):
#   forms     tests/fixtures/dce_word_compaction/forms*.cyr: each form of a jump, call and branch written for a new
#             distance is the word llvm-mc makes, at the edges of its field, and is read as it was written; what makes
#             an address in another form is not taken for one that goes nowhere; the pass refuses a word of live code
#             that goes into a dead body or out of the code; an asm block's raw bytes are listed, and code taken back
#             takes its own along
#   sites     tests/fixtures/dce_word_compaction/sites.cyr, one place of each kind, writes with CYRIUS_DCE=1 what it
#             writes on x86_64, with W^X, --pie and CYRIUS_WX=0; the code is shorter by the bytes the note names, and
#             beside them by no more than the nops that are gone; and
#             without the flag it is the program it was, dead bodies and all
#   nops      a fn that stays loses its nops (6.8.7): the frame's second instruction, a riscv64 branch's second word, the
#             word in front of its near call. One that a loop comes back to stays, all of a fn with an asm block do, a nop
#             that the block itself has among them, and so do those of the code outside every fn
#   raw       data words in an asm block that read as a jump, a call, a branch or an address are what they were
#   kept      a dead fn that stays, for a live one lies inside it, has a trap where it called a fn that went, and 0
#             where it took its address
#   undefined a fn that nothing defines (--allow-undef) has the address 0, with CYRIUS_DCE=1 and without, --pie and an
#             arm64 Mach-O included
#   check     the pass reads its own work: a compiler that writes a branch wrong, which no table knows, writes no image,
#             and neither does one that leaves the fns' starts where they were
#   declines  where the list of raw bytes cannot grow nothing moves: the dead bodies are nops, and the note says why
#   macho     an arm64 Mach-O, with dead fns enough for its data to move by a page: the same shorter code; each call
#             goes to a fn's start or a shared stub, each load of an import to __got (no Mac here: the image is read,
#             not run)
#   itself    the aarch64 compiler, compacted, compiles itself to the bytes the one on this box writes (riscv64's is
#             tests/gates/platform/riscv64_dead_code.sh's row of that name)
#   corpus    the files of tests/fixtures/riscv64_dead_code/corpus.txt pass compacted on aarch64 (riscv64's: that gate)
# A kernel image boots compacted in tests/gates/platform/aarch64_kernel_fn_address.sh and riscv64_kernel_boots.sh; the
# symbol map is dx01_syms_parity.sh's.
#
# mutant: a64_call_unread src/backend/aarch64/fixup.cyr _backend_rel_at "if ((w & 0xFC000000) == 0x94000000) { return _backend_jump_at(at, end); }" => "if ((w & 0xFC000000) == 0x94000000) { return 0 - 1; }" -> "sites: aarch64"
# mutant: a64_branch_unread src/backend/aarch64/fixup.cyr _backend_rel_at "return _a64fr_target(w, at);" => "if ((w & 0xFC000000) != 0x14000000) { return 0 - 1; }\n    return _a64fr_target(w, at);" -> "sites: aarch64"
# mutant: a64_jump_unread src/backend/aarch64/fixup.cyr _backend_rel_at "return _a64fr_target(w, at);" => "if ((w & 0xFC000000) == 0x14000000) { return 0 - 1; }\n    return _a64fr_target(w, at);" -> "sites: aarch64"
# mutant: a64_test_field src/backend/aarch64/fixup.cyr _backend_rel_set "((d & 0x3FFF) << 5)" => "((d & 0x7FFFF) << 5)" -> "forms: aarch64"
# mutant: a64_address_unsaid src/backend/aarch64/fixup.cyr _backend_rel_at "{ return 0 - 2; }" => "{ return 0 - 1; }" -> "forms: aarch64"
# mutant: a64_gone_address src/backend/aarch64/fixup.cyr _backend_fn_addr "    store32(_codebuf_base + coff, 0xD2800000 | (w & 31));           # movz xN, #0\n" => "" -> "kept: aarch64"
# mutant: a64_gone_address_kernel src/backend/aarch64/fixup.cyr _backend_fn_addr "    if (_a64_pcrel(S) == 0) { return FIXUP_MOV(S, coff, 0); }\n" => "" -> "undefined: a kernel"
# mutant: a64_undefined_address src/backend/aarch64/fixup.cyr FIXUP "_backend_fn_addr(S, coff, idx, entry);" => "_a64_addr_patch(S, coff, entry, entry + L64(_fnt_offsets + idx * 8));" -> "undefined: aarch64 (CYRIUS_PIE=0) CYRIUS_DCE=0"
# mutant: a64_undefined_pie src/backend/aarch64/fixup.cyr _backend_fn_addr "if (off >= 0) { return _a64_addr_patch(" => "if (off >= 0 - 1) { return _a64_addr_patch(" -> "undefined: aarch64 (CYRIUS_PIE=1)"
# mutant: a64_fn_address src/backend/aarch64/fixup.cyr _backend_fn_addr "entry + off); }" => "entry); }" -> "sites: aarch64"
# mutant: a64_data_left src/backend/aarch64/fixup.cyr _a64_data "        acp = _a64_acp(S, entry);\n" => "" -> "sites: aarch64 (CYRIUS_WX=0)"
# mutant: a64_raw_unlisted src/backend/aarch64/emit.cyr EB "    _dcw_raw_add(cp);" => "" -> "raw: aarch64"
# mutant: rv_branch_unread src/backend/riscv64/fixup.cyr _backend_rel_at "if ((w & 0x7F) == 0x63) {" => "if ((w & 0x7F) == 0x63) { return 0 - 1; }\n    if ((w & 0x7F) == 0x63) {" -> "forms: riscv64"
# mutant: rv_pair_unread src/backend/riscv64/fixup.cyr _backend_rel_at "var t = _backend_jump_at(at, end);" => "var t = 0 - 1;" -> "sites: riscv64"
# mutant: rv_data_left src/backend/riscv64/fixup.cyr FIXUP "            data = dbase - entry;\n" => "" -> "sites: riscv64"
# mutant: rv_raw_unlisted src/backend/riscv64/emit.cyr EB "    _dcw_raw_add(cp);" => "" -> "raw: riscv64"
# mutant: rv_trap_half src/backend/riscv64/fixup.cyr _backend_rel_trap "    store32(_codebuf_base + at, 0);\n" => "" -> "kept: riscv64"
# mutant: addresses_left src/backend/common/dce_words.cyr _dce_word_compact "    _dcw_addrs(S);\n" => "" -> "sites: "
# mutant: moved_unwritten src/backend/common/dce_words.cyr _dce_word_compact "    _dcw_write(S);\n" => "" -> "sites: "
# mutant: words_unread_again src/backend/common/dce_words.cyr _dcw_check "if (_backend_rel_at(at - _dcw_shift(at), end) != want) { bad = bad + 1; }" => "" -> "check: "
# mutant: table_not_asked src/backend/common/dce_words.cyr _dcw_check "if (_backend_rel_at(coff, end) != to) { bad = bad + 1; }" => "" -> "check: "
# mutant: live_into_dead src/backend/common/dce_words.cyr _dcw_placed "if ((load8(live + (h >> 3)) & (1 << (h & 7))) != 0) { return 0; }" => "" -> "forms: "
# mutant: first_body_refused src/backend/common/dce_words.cyr _dcw_placed "if (h < 0) { return _dce_in_loser(at); }" => "if (h < 0) { return 0; }" -> "sites: "
# mutant: redirect_left_behind src/backend/common/dce_words.cyr _dcw_read " && _dcw_redirect(at) == 0" => "" -> "sites: "
# mutant: rewind_unseen src/backend/common/dce_words.cyr _dcw_raw_add "        if (s < cp) { S64(a, (s << 32) | (cp + 1)); return 0; }\n" => "" -> "forms: "
# mutant: declined_unsaid src/backend/common/runtime.cyr _dce_compact_why "if (_dce_raw_ovf == 1) { return \"the list" => "if (_dce_raw_ovf == 9) { return \"the list" -> "declines: "
# mutant: nops_stay src/backend/common/dce_words.cyr _dce_word_compact "    _dcw_nops(S, live, fnc, tab, nop);\n" => "" -> "nops: "
# mutant: landing_not_kept src/backend/common/dce_words.cyr _dcw_nops "    while (i < _dcw_n) { _bm_set(tab, (L64(_dcw_rec + i * 8) & 0xFFFFFFFF) >> 2); i = i + 1; }\n" => "" -> "forms: "
# mutant: first_nop_goes src/backend/common/dce_words.cyr _dcw_nops "        if (fo >= 0) { _bm_set(tab, fo >> 2); }\n" => "" -> "forms: "
# mutant: first_word_of_an_address_goes src/backend/common/dce_words.cyr _dcw_held "_bm_set(tab, coff >> 2); " => "" -> "forms: "
# mutant: second_word_of_an_address_goes src/backend/common/dce_words.cyr _dcw_held " _bm_set(tab, (coff >> 2) + 1);" => "" -> "forms: "
# mutant: asm_block_not_asked src/backend/common/dce_words.cyr _dcw_nops_fn "    if (_dcw_raw_in(at, end) == 1) { return 0; }\n" => "" -> "nops: "
# mutant: a64_written_nop_unlisted src/backend/aarch64/emit.cyr _asm_a64_put "    while (cp < GCP(S)) { _dcw_raw_add(cp); cp = cp + 1; }\n" => "" -> "nops: aarch64"
# mutant: near_call_dropped src/backend/common/dce_words.cyr _dcw_tables "if (_dcw_gone(coff) == 1)" => "if (_dcw_gone(coff) != 0)" -> "forms: "
# mutant: dead_inside_a_live_one src/backend/common/dce_words.cyr _dcw_nops_fn "if (load32(_dcw_sh + at) == 0) { store32(_dcw_sh + at, 2); }" => "store32(_dcw_sh + at, 2);" -> "forms: "
# mutant: nops_in_the_note src/backend/common/dce_words.cyr _dce_word_note "if (_dcw_out > 0) { out = nbytes; }" => "out = _dcw_out;" -> "nops: "
# mutant: got_left src/backend/aarch64/fixup.cyr _a64_data "elif (ftype == 5) { _a64_got_patch(coff, idx, entry, m_got); }" => "elif (ftype == 5) { }" -> "macho: "
# CHANGELOG [6.8.4]
#
# Exit 77 = no qemu-user for one of the two, named: the rows that run nothing are green then.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=dce_word_compaction
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX CYRIUS_MACHO_ARM CYRIUS_SYMS
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
F=tests/fixtures/dce_word_compaction
CANT=""
u() { od -An -v -tu"$3" -j"$2" -N"$3" "$1" | tr -d ' '; }   # u <file> <offset> <size>
text() { u "$1" $(($(u "$1" 40 8) + 96)) 8; }                # the size of an ELF's .text, its first section
gone() { sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated (.*$/\1/p' "$1"; }
nn() { od -An -v -tx4 -w4 "$1" | grep -c "^ $NOP\$" || true; }   # the nops of an image
# shorter <row> <plain size> <compacted size> <stderr> <plain image> <compacted image>: by the bytes the note names, and by
# no more than the nops that are gone; each end is padded to 8
shorter() {
    b=$(gone "$4"); b=${b:-0}; d=$(($2 - $3 - b)); x=$((($(nn "$5") - $(nn "$6")) * 4))
    [ "$b" -gt 0 ] && [ "$d" -ge -4 ] && [ "$d" -le $((x + 4)) ] && return 0
    bad "$1: the code is $2 bytes without the flag and $3 with it, the note says that $b went, and $x bytes of nops did"; return 1
}

"$CC" < $F/sites.cyr > "$T/sites.x86" 2> "$T/e" || { echo "FAIL: $G: sites.cyr does not compile for x86_64: $(grep -m1 '^error' "$T/e")"; exit 1; }
chmod +x "$T/sites.x86"; WRC=0; "$T/sites.x86" > "$T/want" 2>&1 || WRC=$?
grep -q ' end$' "$T/want" || { echo "FAIL: $G: sites.cyr on x86_64 writes '$(cat "$T/want")', exit $WRC"; exit 1; }

cat > "$T/kept.cyr" <<'EOS'
include "lib/fnptr.cyr"
fn inner<T>(x: T): i64 { var y: T = x; var z = y * 2; return z + 1; }
fn outer<T>(x: T): i64 { return inner<T>(x) + 100; }
fn gone(x): i64 { var y = x * 7; return y + 3; }
fn kept(x): i64 { var a = gone(x) + outer<i8>(x); var p = &gone; return a + fncall1(p, x); }
fn live(x): i64 { return inner<i8>(x); }
syscall(60, live(20));
EOS
cat > "$T/nops.cyr" <<'EOS'
var g = 6;
fn plain(a, b): i64 { var r = 0; while (a < b) { if (a % 3 == 0) { r = r + less(); } else { r = r + 1; } a = a + 1; } return r; }
fn land(): i64 { while (less() > 0) { g = g - 1; } return g; }
fn block(a): i64 { var r = a; if (a > 2) { r = r + less(); } asm { nop; nop; nop; } return r; }
fn dead(x): i64 { var y = x * 3; return y + less(); }
fn less(): i64 { g = g - 1; return g; }
fn last(): i64 { asm { nop; nop; } return 0; }
last();
var x = plain(0, 6);
if (x != 0) { x = x + land(); }
if (x != 0) { g = 9; x = x + block(4); }
syscall(60, x & 127);
EOS
"$CC" < "$T/nops.cyr" > "$T/nops.x86" 2> "$T/e" || { echo "FAIL: $G: nops.cyr does not compile for x86_64: $(grep -m1 '^error' "$T/e")"; exit 1; }
chmod +x "$T/nops.x86"; NRC=0; "$T/nops.x86" || NRC=$?
cat > "$T/undefined.cyr" <<'EOS'
fn dead1(x): i64 { var y = x * 3; return y + nosuch(y); }
fn dead2(x): i64 { var y = x * 5; return y - dead1(y); }
fn pr(v): i64 {
    var b[24]; var i = 23; store8(&b + 23, 10);
    if (v == 0) { i = i - 1; store8(&b + i, 48); }
    while (v != 0) { i = i - 1; var d = v & 15; if (d > 9) { d = d + 39; } store8(&b + i, 48 + d); v = v >> 4; }
    syscall(1, 1, &b + i, 24 - i);
    return 0;
}
var k = 0;
if (k == 1) { nosuch(3); }
var p = &nosuch;
pr(p);
syscall(60, 5);
EOS
# Data in a naked fn, between dead fns: a mark, then words that look as if they went over one of them.
raw() {   # raw <the words, as 0x........ each>
    n=0
    for k in 1 2 3 4 5 6; do echo "fn before$k(x): i64 { var y = x * $k; return y * y + x; }"; done
    echo "fn half(x): i64 { return x >> 1; }"
    echo "#naked"
    echo "fn data(): i64 { asm {"
    for x in 0x5AA5C33C "$@"; do echo "$x" | sed 's/0x\(..\)\(..\)\(..\)\(..\)/    0x\4; 0x\3; 0x\2; 0x\1;/'; done
    echo "} }"
    for k in 1 2 3 4 5 6 7 8 9; do echo "fn after$k(x): i64 { var y = x * $k; return y * y - x; }"; done
    echo "var p = &data; var bad = 0; var i = 0;"
    echo "while (load32(p) != 0x5AA5C33C && i < 4) { p = p + 4; i = i + 1; }"
    for x in 0x5AA5C33C "$@"; do echo "if (load32(p + $((n * 4))) != $x) { bad = bad + 1; }"; n=$((n + 1)); done
    echo "syscall(60, half(84) + bad);"
}
raw 0x14000040 0x94000050 0x17FFFFC0 0x54000801 0xB4000800 0x36000800 0x10000800 0x90000001 0x58000800 > "$T/raw.aarch64.cyr"
raw 0x1000006F 0x10000063 0x100000EF 0x00000317 0x100302E7 0xF05FF06F 0x00000297 0x1002B503 > "$T/raw.riscv64.cyr"
# The compilers of `check` and `declines`: src/ with one line of it other.
other() {   # other <row> <arch> <file> <sed expression>: $T/<row>.<arch>
    d="$T/$1.$2.t"; mkdir "$d" && cp -R src "$d/src" && ln -s "$ROOT/lib" "$d/lib" || { bad "$1: cannot copy src/"; return 1; }
    sed "$4" "$3" > "$d/$3"
    [ "$(diff "$3" "$d/$3" | grep -c '^>' || true)" = 1 ] || { bad "$1: the line it changes in $3 was not found once"; return 1; }
    ( cd "$d" && "$CC" < "src/main_$2.cyr" ) > "$T/$1.$2" 2> "$T/e" || { bad "$1: the $2 copy does not build: $(grep -m1 '^error' "$T/e")"; return 1; }
    chmod +x "$T/$1.$2"; rm -rf "$d"
}

for d0 in $(drivers host=linux-x86_64 backend!=x86 backend!=cx); do
    a=$(drv "$d0" backend)
    [ -f "$F/forms_$a.cyr" ] || { bad "forms: $a: no $F/forms_$a.cyr: a backend whose code is words has its rows here"; continue; }
    drv_cc "$d0" "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    X="$T/$d0"; Q=$(drv "$d0" runs)
    RUNS=1; drv_runs "$d0" || { RUNS=0; CANT="$CANT${CANT:+, }$DRV_WHY"; }
    if [ "$a" = aarch64 ]; then NOP=d503201f; WRONG='s/| ((d \& 0x7FFFF) << 5));/| (((d + 1) \& 0x7FFFF) << 5));/'
    else NOP=00000013; WRONG='s/(w >> 20) \& 31, rel)); }/(w >> 20) \& 31, rel + 4)); }/'; fi

    # ── forms ──
    { sed '/^include "src\/common\/heap_regions.cyr"/q' "src/main_$a.cyr"; cat $F/forms.cyr "$F/forms_$a.cyr"; } > "$T/forms.cyr"
    rc=0; "$CC" < "$T/forms.cyr" > "$T/forms" 2> "$T/e" || rc=$?
    chmod +x "$T/forms"
    if [ "$rc" != 0 ]; then bad "forms: $a: the harness does not build: $(grep -m1 '^error' "$T/e")"
    else
        timeout 60 "$T/forms" < /dev/null > "$T/o" 2> "$T/e" || rc=$?
        n=$(sed -n 's/^rows \([0-9]*\) wrong 0$/\1/p' "$T/e")
        r=$(grep -c '^error: internal: dead-code elimination: the word at code offset .* which is no code that stays' "$T/e" || true)
        [ "$rc" = 0 ] && [ "${n:-0}" -ge 40 ] && [ "$r" = 3 ] && ok "forms: $a: $n rows" \
            || bad "forms: $a: exit $rc, $r refusals of 3, $(grep '^rows' "$T/e" || true): $(grep -m3 'wrong: ' "$T/o" | tr '\n' ' ')"
    fi

    # ── sites ──
    for m in CYRIUS_WX=1 CYRIUS_PIE=1 CYRIUS_WX=0; do
        r0=$GATE_FAILS
        for d in 0 1; do
            rc=0; env $m CYRIUS_DCE=$d "$X" < $F/sites.cyr > "$T/s$d" 2> "$T/e$d" || rc=$?
            [ "$rc" = 0 ] && [ -s "$T/s$d" ] || { bad "sites: $a ($m) CYRIUS_DCE=$d does not compile, rc $rc: $(grep -m1 '^error' "$T/e$d")"; continue 2; }
            [ "$RUNS" = 1 ] || continue
            chmod +x "$T/s$d"; rc=0; timeout 60 "$Q" "$T/s$d" > "$T/o" 2>&1 < /dev/null || rc=$?
            [ "$rc" = "$WRC" ] && cmp -s "$T/o" "$T/want" || bad "sites: $a ($m) CYRIUS_DCE=$d exits $rc, want $WRC, and writes: $(tr '\n' ' ' < "$T/o" | cut -c1-200)"
        done
        shorter "sites: $a ($m)" "$(text "$T/s0")" "$(text "$T/s1")" "$T/e1" "$T/s0" "$T/s1"
        grep -q '^note: 21 unreachable fns ([0-9]* bytes — set CYRIUS_DCE=1 to eliminate, ' "$T/e0" || bad "sites: $a ($m) without the flag the note says: $(grep '^note' "$T/e0")"
        [ "$GATE_FAILS" = "$r0" ] && ok "sites: $a ($m) $(gone "$T/e1") bytes of code went, and it writes what x86_64's does"
    done

    # ── raw, kept ──
    for p in "raw.$a 42" "kept 41"; do
        want=${p#* }; p=${p% *}; r=${p%%.*}; r0=$GATE_FAILS
        for d in 0 1; do
            rc=0; CYRIUS_DCE=$d CYRIUS_SYMS="$T/syms$d" "$X" < "$T/$p.cyr" > "$T/s$d" 2> "$T/e$d" || rc=$?
            [ "$rc" = 0 ] && [ -s "$T/s$d" ] || { bad "$r: $a CYRIUS_DCE=$d does not compile, rc $rc: $(grep -m1 '^error' "$T/e$d")"; continue 2; }
            [ "$RUNS" = 1 ] || continue
            chmod +x "$T/s$d"; rc=0; timeout 60 "$Q" "$T/s$d" > "$T/o" 2>&1 < /dev/null || rc=$?
            [ "$rc" = "$want" ] || bad "$r: $a CYRIUS_DCE=$d exits $rc, want $want"
        done
        shorter "$r: $a" "$(text "$T/s0")" "$(text "$T/s1")" "$T/e1" "$T/s0" "$T/s1"
        [ "$r" = raw ] && [ "$GATE_FAILS" = "$r0" ] && ok "raw: $a: the data words are what they were"
    done
    # `kept` up to `live`, plain and compacted: the words that differ, but for the nops and how far a jump or a branch goes.
    for d in 0 1; do
        lo=$(sed -n 's/ kept$//p' "$T/syms$d"); hi=$(sed -n 's/ live$//p' "$T/syms$d"); va=$(u "$T/s$d" 80 8)
        : > "$T/w$d"; [ -z "$lo" ] || od -An -v -tx4 -w4 -j$((0x$lo - va)) -N$((0x$hi - 0x$lo)) "$T/s$d" | tr -d ' ' | grep -v "^$NOP\$" > "$T/w$d"
        if [ "$a" = aarch64 ]; then sed 's/^1[4-7]......$/b/; s/^9[4-7]......$/bl/; s/^54.....\(.\)$/b.\1/; s/^b[67]..../tb/' "$T/w$d" > "$T/k$d"
        else sed 's/^......[6e]f$/jal/; s/^......[6e]3$/branch/' "$T/w$d" > "$T/k$d"; fi
    done
    got=$({ diff "$T/k0" "$T/k1" || true; } | sed -n 's/^> //p' | tr '\n' ' ')
    if [ "$a" = aarch64 ]; then want="00000000 d2800000 "; else want="00000000 00000513 "; fi
    [ "$(wc -l < "$T/w0")" -ge 40 ] && [ "$(wc -l < "$T/w0")" = "$(($(wc -l < "$T/w1") + 1))" ] && [ "$got" = "$want" ] \
        && ok "kept: $a: a trap for the call of a fn that went, 0 for its address, and no other word" \
        || bad "kept: $a: $(wc -l < "$T/w0") and $(wc -l < "$T/w1") words, and those that differ are now '$got', want '$want'"

    # ── nops ── the count of each fn's, from the map, without the flag and with it
    r0=$GATE_FAILS; b=; p=
    for d in 0 1; do
        rc=0; CYRIUS_DCE=$d CYRIUS_SYMS="$T/syms$d" "$X" < "$T/nops.cyr" > "$T/s$d" 2> "$T/e$d" || rc=$?
        [ "$rc" = 0 ] && [ -s "$T/s$d" ] || { bad "nops: $a CYRIUS_DCE=$d does not compile, rc $rc: $(grep -m1 '^error' "$T/e$d")"; break; }
        va=$(u "$T/s$d" 80 8); end=$(printf '%x' $((va + 176 + $(text "$T/s$d"))))
        { sed 's/ .* / /' "$T/syms$d"; echo "$end end"; } | LC_ALL=C sort | while read -r at n; do
            [ -z "${p:-}" ] || echo "$p $(od -An -v -tx4 -w4 -j$((0x$q - va)) -N$((0x$at - 0x$q)) "$T/s$d" | grep -c "^ $NOP\$" || true)"
            p=$n; q=$at
        done > "$T/n$d"
        b="$b $(sed -n 's/^note: \([0-9]*\) bytes of dead code .*/\1/p; s/^note: 1 unreachable fns (\([0-9]*\) bytes .*/\1/p' "$T/e$d" | tail -1)"
        [ "$RUNS" = 1 ] || continue
        chmod +x "$T/s$d"; rc=0; timeout 60 "$Q" "$T/s$d" > /dev/null 2>&1 < /dev/null || rc=$?
        [ "$rc" = "$NRC" ] || bad "nops: $a CYRIUS_DCE=$d exits $rc, want x86_64's $NRC"
    done
    c() { sed -n "s/^$2 //p" "$T/n$1"; }   # c <flag> <fn>
    if [ "$a" = aarch64 ]; then w0=1; wl=0; else w0=4; wl=1; fi
    [ "$(c 0 plain)" -ge "$w0" ] && [ "$(c 1 plain)" = 0 ] || bad "nops: $a: a fn that stays has $(c 1 plain) nops of $(c 0 plain), want none of $w0 or more"
    [ "$(c 1 land)" = "$wl" ] || bad "nops: $a: a loop that comes back to a near call has $(c 1 land) nops of $(c 0 land), want $wl"
    [ "$(c 0 block)" -ge 4 ] && [ "$(c 0 block)" = "$(c 1 block)" ] || bad "nops: $a: a fn with an asm block has $(c 1 block) nops of $(c 0 block), want them all"
    d=$(($(c 0 last) - $(c 1 last)))   # `last` has two, and the code outside every fn follows it, with the pad
    [ "$(c 0 last)" -ge 2 ] && [ "$d" -ge -1 ] && [ "$d" -le 1 ] || bad "nops: $a: behind the last fn are $(c 1 last) nops of $(c 0 last), want the same"
    # shellcheck disable=SC2086 # two numbers
    set -- $b; [ "${1:-0}" -gt 0 ] && [ "$1" = "${2:-}" ] || bad "nops: $a: the note says '$b' bytes without the flag and with it, want one number: the dead fn's"
    [ "$GATE_FAILS" = "$r0" ] && ok "nops: $a: $(c 0 plain) nops of a fn went, and those that are asked for stayed"

    # ── undefined ──
    r0=$GATE_FAILS
    for m in CYRIUS_PIE=0 CYRIUS_PIE=1; do for d in 0 1; do
        r="undefined: $a ($m) CYRIUS_DCE=$d"; rc=0
        env $m CYRIUS_DCE=$d "$X" --allow-undef < "$T/undefined.cyr" > "$T/s$d" 2> "$T/e$d" || rc=$?
        [ "$rc" = 0 ] && [ -s "$T/s$d" ] || { bad "$r does not compile, rc $rc: $(grep -m1 '^error' "$T/e$d")"; continue; }
        [ "$d" = 0 ] || [ -n "$(gone "$T/e1")" ] || bad "$r: no code went, so the row proves nothing"
        [ "$RUNS" = 1 ] || continue
        chmod +x "$T/s$d"; rc=0; timeout 60 "$Q" "$T/s$d" > "$T/o" 2>&1 < /dev/null || rc=$?
        [ "$rc" = 5 ] && [ "$(cat "$T/o")" = 0 ] || bad "$r exits $rc, want 5, and the address is '$(head -c 80 "$T/o")', want 0"
    done; done
    if [ "$a" = aarch64 ]; then for d in 0 1; do   # a kernel is read: the three words of the one address 0
        CYRIUS_KERNEL=1 CYRIUS_DCE=$d "$X" --allow-undef < "$T/undefined.cyr" > "$T/s$d" 2> "$T/e$d" || true
        n=$(od -An -v -tx4 -w4 "$T/s$d" | awk 'q ~ /^ d280000[01]/ && p ~ /^ f2a0000[01]/ && $1 ~ /^f2c0000[01]/ { n++ } { q = p; p = $0 } END { print n + 0 }')
        [ "$n" = 1 ] || bad "undefined: a kernel CYRIUS_DCE=$d: $n loads of the address 0, want 1: $(grep -m1 '^error' "$T/e$d")"
        # the Mach-O is read: `movz xN, #0; nop` for the pair that is the address
        CYRIUS_MACHO_ARM=1 CYRIUS_DCE=$d "$X" --allow-undef < "$T/undefined.cyr" > "$T/s$d" 2> "$T/e$d" || true
        n=$(od -An -v -tx4 -w4 "$T/s$d" | awk 'p ~ /^ d28000[01]/ && $1 == "d503201f" { n++ } { p = $0 } END { print n + 0 }')
        [ "$n" = 1 ] || bad "undefined: arm64 Mach-O CYRIUS_DCE=$d: $n loads of the address 0, want 1: $(grep -m1 '^error' "$T/e$d")"
    done; fi
    [ "$GATE_FAILS" = "$r0" ] && ok "undefined: $a: the address of a fn that nothing defines is 0, with the flag and without"

    # ── check, declines ──
    for w in "src/backend/$a/fixup.cyr|$WRONG|writes a branch wrong" \
             "src/backend/common/dce_words.cyr|s/S64(_fnt_offsets + fi \* 8, fo - _dcw_shift(fo));/S64(_fnt_offsets + fi * 8, fo);/|leaves the fns' starts where they were"; do
        r=${w#*|}
        other check "$a" "${w%%|*}" "${r%|*}" || continue
        rc=0; CYRIUS_DCE=1 "$T/check.$a" < $F/sites.cyr > "$T/o" 2> "$T/e" || rc=$?
        n=$(sed -n 's/^error: internal: dead-code elimination: \([0-9]*\) jump(s) and call(s) of the moved code do not go where they went; refusing to emit$/\1/p' "$T/e")
        [ "$rc" = 1 ] && [ ! -s "$T/o" ] && [ "${n:-0}" -gt 0 ] && ok "check: $a: a compiler that ${w##*|} writes no image ($n wrong)" \
            || bad "check: $a: a compiler that ${w##*|}: rc $rc, $(wc -c < "$T/o" | tr -d ' ') bytes: $(grep -m1 '^error' "$T/e")"
    done
    if other declines "$a" src/common/util.cyr 's/^var _dce_raw_ovf = 0;/var _dce_raw_ovf = 1;/'; then
        "$X" < $F/sites.cyr > "$T/s0" 2> "$T/e0"
        rc=0; CYRIUS_DCE=1 "$T/declines.$a" < $F/sites.cyr > "$T/s1" 2> "$T/e1" || rc=$?
        k=$(od -An -v -tx4 -w4 -j176 -N"$(text "$T/s1")" "$T/s1" | grep -c "^ $NOP\$" || true)
        b=$(sed -n "s/^note: 21 unreachable fns (\([0-9]*\) bytes NOPed; compaction declined on $a ELF: the list of raw \`asm\` bytes could not grow (alloc failed))\$/\1/p" "$T/e1")
        [ "$rc" = 0 ] && [ -n "$b" ] && [ "$(text "$T/s0")" = "$(text "$T/s1")" ] && [ $((k * 4)) -ge "$b" ] \
            && ok "declines: $a: $b bytes of dead code are nops, and the note says why they are still there" \
            || bad "declines: $a: rc $rc, .text $(text "$T/s0") and $(text "$T/s1"), $k nops; the note: $(grep '^note' "$T/e1" | tr '\n' ' ')"
        [ "$RUNS" = 1 ] && { chmod +x "$T/s1"; rc=0; timeout 60 "$Q" "$T/s1" > "$T/o" 2>&1 < /dev/null || rc=$?
            [ "$rc" = "$WRC" ] && cmp -s "$T/o" "$T/want" || bad "declines: $a exits $rc, want $WRC"; }
    fi
done

# ── macho ────────────────────────────────────────────────────────────────────────────────────
{ awk 'BEGIN { for (i = 0; i < 500; i++) printf "fn page%d(x): i64 { var y = x * %d; return y * y + x; }\n", i, i + 2 }'; cat $F/sites.cyr; } > "$T/macho.cyr"
for d in 0 1; do
    CYRIUS_MACHO_ARM=1 CYRIUS_DCE=$d CYRIUS_SYMS="$T/syms$d" "$T/main_aarch64" < "$T/macho.cyr" > "$T/m$d" 2> "$T/e$d" || bad "macho: CYRIUS_DCE=$d does not compile: $(grep -m1 '^error' "$T/e$d")"
    # <__text address> <size> <file offset> <__got address> <size>, from the section headers of the load commands
    od -An -v -tu4 -w4 -N4096 "$T/m$d" | awk '{ w[NR - 1] = $1 }
        END { for (i = 8; i < 1000; i++) {
            if (w[i] == 1702125407 && w[i + 1] == 29816) t = w[i + 8] + w[i + 9] * 4294967296 " " w[i + 10] " " w[i + 12]
            if (w[i] == 1869045599 && w[i + 1] == 116) g = w[i + 8] + w[i + 9] * 4294967296 " " w[i + 10] }
            print t, g }' > "$T/sec$d"
done
read -r _ z0 _ g0 _ < "$T/sec0"; read -r a1 z1 o1 ga gz < "$T/sec1"
r0=$GATE_FAILS
[ "${g0:-0}" -gt "${ga:-0}" ] && [ "${ga:-0}" -gt 0 ] || bad "macho: __got is at ${g0:-0} without the flag and at ${ga:-0} with it, and it was to move"
NOP=d503201f
shorter macho "${z0:-0}" "${z1:-0}" "$T/e1" "$T/m0" "$T/m1"
od -An -v -tu4 -w4 -j"${o1:-0}" -N"${z1:-0}" "$T/m1" | awk -v base="${a1:-0}" -v map="$T/syms1" -v ga="${ga:-0}" -v gz="${gz:-0}" '
    function hex(h,   i, v) { v = 0; for (i = 1; i <= length(h); i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1; return v }
    BEGIN { while ((getline line < map) > 0) { split(line, f, " "); v = hex(f[1]); at[v] = f[2]; if (v > top) top = v } }
    function to(i,   r) { r = w[i] % 67108864; if (r >= 33554432) r -= 67108864; return i + r }
    { w[NR - 1] = $1 }
    END {
        for (i = 0; i < NR; i++) {
            pc = base + i * 4
            if (int(w[i] / 67108864) == 37) {                                    # bl
                t = to(i); n++
                if (int(w[t] / 67108864) == 5) t = to(t)                         # a redefined fn starts with a b
                t = base + t * 4
                if (!(t in at)) { if (t > top && t < base + NR * 4) stub++; else { printf "the call at %x goes to %x. ", pc, t; bad++ } }
            }
            if (int(w[i] / 16777216) % 128 % 32 == 16 && w[i] >= 2147483648) {   # adrp
                lo = int(w[i] / 536870912) % 4; hi = int(w[i] / 32) % 524288; r = hi * 4 + lo; if (r >= 1048576) r -= 2097152
                p = (int(pc / 4096) + r) * 4096
                if (w[i] % 32 == 16 && int(w[i + 1] / 4194304) == 997) {         # adrp x16; ldr x16, [x16, #n]
                    g++; p += int(w[i + 1] / 1024) % 4096 * 8
                    if (p < ga || p >= ga + gz) { printf "the import at %x is read from %x. ", pc, p; bad++ }
                }
            }
        }
        printf "%d %d %d %d\n", n, stub, g, bad
    }' > "$T/o"
read -r n s g b <<EOR
$(tail -1 "$T/o" | awk '{ print $(NF - 3), $(NF - 2), $(NF - 1), $NF }')
EOR
[ "${n:-0}" -ge 10 ] && [ "${s:-9}" -le 2 ] && [ "${g:-0}" -ge 2 ] && [ "$b" = 0 ] || bad "macho: $n calls, $s of them to shared stubs, $g imports, $b wrong: $(cut -c1-200 "$T/o")"
[ "$GATE_FAILS" = "$r0" ] && ok "macho: $(gone "$T/e1") bytes of code went; $n calls and $g loads of an import go where they should"

# ── itself, corpus ───────────────────────────────────────────────────────────────────────────
if drv_runs main_aarch64; then
    N=src/main_aarch64_native.cyr; X="$T/main_aarch64"; rc=0
    "$X" < $N > "$T/own" 2> "$T/e" || rc=$?
    CYRIUS_DCE=1 "$X" < $N > "$T/small" 2> "$T/e1" || rc=$?
    chmod +x "$T/small"
    [ "$GATE_FAILS" -ne 0 ] || { timeout 300 qemu-aarch64 "$T/small" < $N > "$T/again" 2> "$T/e" || rc=$?; }
    r0=$GATE_FAILS
    shorter itself "$(text "$T/own")" "$(text "$T/small")" "$T/e1" "$T/own" "$T/small"
    if [ "$GATE_FAILS" -ne 0 ]; then echo "  (itself and corpus were not run: a row above is red)"
    else
        [ "$rc" = 0 ] && [ -s "$T/own" ] && cmp -s "$T/own" "$T/again" && ok "itself: the compacted aarch64 compiler writes the same $(wc -c < "$T/own" | tr -d ' ') bytes" \
            || bad "itself: rc $rc, $(wc -c < "$T/again" | tr -d ' ') bytes, want the $(wc -c < "$T/own" | tr -d ' ') of the one on this box: $(grep -m1 '^error' "$T/e" || true)"
        grep -v '^#' tests/fixtures/riscv64_dead_code/corpus.txt > "$T/list" || true
        job() {   # job <k>: every third file; what is red goes to $T/red.<k>
            awk -v k="$1" 'NR % 3 == k' "$T/list" | while IFS= read -r f; do
                rc=0; CYRIUS_DCE=1 "$X" < "tests/tcyr/$f" > "$T/c.$1" 2> "$T/ce.$1" || rc=$?
                if [ "$rc" != 0 ] || [ ! -s "$T/c.$1" ]; then echo "$f does not compile, rc $rc: $(grep -m1 '^error' "$T/ce.$1" || true)"; continue; fi
                chmod +x "$T/c.$1"; rc=0; timeout 60 qemu-aarch64 "$T/c.$1" < /dev/null > "$T/co.$1" 2>&1 || rc=$?
                [ "$rc" = 0 ] || echo "$f exits $rc: $(grep -am1 FAIL "$T/co.$1" || true)"
            done > "$T/red.$1"
            echo done > "$T/done.$1"
        }
        job 0 & job 1 & job 2 & wait
        cat "$T"/red.? > "$T/red"
        while IFS= read -r l; do bad "corpus: $l"; done < "$T/red"
        n=$(wc -l < "$T/list" | tr -d ' ')
        [ "$n" -ge 170 ] && [ "$(cat "$T"/done.? | wc -l | tr -d ' ')" = 3 ] || bad "corpus: only $n files (floor 170), or a job that did not end"
        [ "$GATE_FAILS" = "$r0" ] && ok "corpus: the $n files pass compacted on aarch64"
    fi
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$CANT" ]; then echo "SKIP: $G: $CANT, so those programs were not run; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: with CYRIUS_DCE=1 the dead bodies leave an aarch64, a riscv64 and an arm64 Mach-O image, and what stays goes where it went"
exit 0
