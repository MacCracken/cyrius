#!/bin/sh
# riscv64_core.sh — 6.8.1
#
# WHAT THE RISCV64 BACKEND WRITES FOR A CONSTANT, AN ADDRESS, A LOAD, A STORE, AN OPERATION, A FRAME, A CALL AND A JUMP IS
# THE RIGHT INSTRUCTION, AND WHERE ONE DOES NOT REACH ANOTHER DOES, OR THE COMPILE STOPS.
#
# WHY. No RISC-V instruction holds more than twelve bits of an offset, and a branch reaches 4 KiB. A value cut to its
# field is a program that runs and reads the wrong slot, or jumps into the middle of another fn: only at a distance no
# small test has. So every edge is asked for here by itself.
#
# Rows:
#   words    tests/fixtures/riscv64_core/words.cyr calls the emitters one by one, at the edges of every field, and each
#            word is the one words.txt holds; the assembly beside it there is what llvm-mc makes those words of (compared
#            where llvm-mc is installed: the table is what the gate needs)
#   refused  a value past its field, a pair past its reach, a branch with no compare right before it: named, no image; and
#            two whole programs: a call of a fn with no body, and data out of an auipc's reach
#   image    file(1) names the output, a static executable and with --pie a position-independent one; `li tp, 0` stands
#            right before the landing's first instruction in both, and once: Linux starts a riscv64 program with the tp
#            of the process that called execve, and qemu with 0, so no run under it shows this (6.8.2;
#            tests/tcyr/crossos/thread_pointer_cold_main.tcyr does on the board). (6.8.4) A kernel image has one `li tp, 0`
#            too, in an entry of its own that turns the interrupts off (a loader may leave one enabled; no boot under
#            QEMU shows it), reads no argc, and holds no `ecall`: the firmware would take it. Neither its
#            system calls (by a literal, by a variable, an exit) nor its end write one. Its entry stores a0 and a1 in the
#            globals `_sbi_a0` and `_sbi_a1`, declared above the program's first statement or below it, and stores
#            nothing in a program without them. `asm { sret; }` is one word there, what a trap handler returns with
#   run      `syscall(60, 42)` exits 42 and a raw write prints; four programs (every width of a load and a store,
#            constants; frames up to 70,000 bytes, nought to twenty parameters; branches, loops, a deep tail call; jumps,
#            calls and conditions over more than 1 MiB) print what the same source prints on x86_64: as built, with --pie, and with
#            CYRIUS_WX=0. (6.8.4) lib/sbi.cyr's call to the firmware is not made in a Linux program, where the same
#            instruction with the number 93 is an exit
#
# `--write` writes words.txt anew from the emitters and llvm-mc: read the diff, the assembly is what is judged.
#
# mutant: branch_not_inverted src/backend/riscv64/jump.cyr EJCC "_rv_b(f3 ^ 1, a, b, 8)" => "_rv_b(f3, a, b, 8)" -> "words: je a0, a1"
# mutant: operands_not_swapped src/backend/riscv64/jump.cyr EJCC "if (cc == 0x8E || cc == 0x8F) { a = b; b = 10; }" => "" -> "words: jle a0, a1"
# mutant: hi_not_rounded src/backend/riscv64/jump.cyr _rv_pcrel_hi "(rel + 2048) >>> 12" => "rel >>> 12" -> "words: the harness"
# mutant: branch_reach src/backend/riscv64/emit.cyr - "var _RV_BRANCH_REACH = 4096;" => "var _RV_BRANCH_REACH = 8192;" -> "words: je a0, 0 lands +4096"
# mutant: jal_reach src/backend/riscv64/emit.cyr - "var _RV_JAL_REACH = 1048576;" => "var _RV_JAL_REACH = 2097152;" -> "words: a call fixed +0x100004"
# mutant: jal_bits src/backend/riscv64/emit.cyr _rv_j "((rel >> 12) & 0xFF) << 12" => "((rel >> 13) & 0xFF) << 12" -> "words: a call fixed +0x100000"
# mutant: far_frame_short src/backend/riscv64/emit.cyr EPATCHFRAME "(size + 4095) >> 12" => "size >> 12" -> "words: frame 4112"
# mutant: far_slot src/backend/riscv64/emit.cyr _rv_at "(off + 2048) & (0 - 4096)" => "off & (0 - 4096)" -> "words: the harness"
# mutant: odd_store_whole src/backend/riscv64/emit.cyr EVSTORE_W "width > 0 && width < 8" => "width > 0 && width < 7" -> "words: EVSTORE_W 7"
# mutant: arguments_overwritten src/backend/riscv64/emit.cyr ECALLPOPS "_rv_sd(S, 6, 2, 96 + i * 16);" => "_rv_sd(S, 6, 2, 80 + i * 16);" -> "words: ECALLPOPS 8"
# mutant: store_patched_as_load src/backend/riscv64/fixup.cyr _rv_patch_la "if ((w & 0x7F) == 0x23)" => "if ((w & 0x7F) == 0x24)" -> "words: EVSTORE +2047"
# mutant: immediate_cut src/backend/riscv64/emit.cyr _rv_i "_rv_field(imm, _rv_imm12(imm), \"an instruction's 12-bit immediate\");" => "" -> "refused: an immediate"
# mutant: compare_kept_over_a_label src/backend/riscv64/jump.cyr EPATCH "_rv_cmp_cp = 0 - 1;" => "" -> "refused: a label between a compare and its branch"
# mutant: far_condition_cut src/backend/riscv64/jump.cyr _rv_patch_cond "_rv_far_pair(_codebuf_base + off, 0, cp + 4 - off);" => "" -> "words: je a0, 0 lands +0x100004"
# mutant: far_condition_not_stepped_over src/backend/riscv64/jump.cyr _rv_patch_cond "EW(S, _rv_j(0, 16));" => "EW(S, _rv_j(0, 4));" -> "run: far"
# mutant: far_pair_dropped src/backend/riscv64/jump.cyr _rv_pcrel_far "    _had_error = 1;\n" => "" -> "refused: data out of reach"
# mutant: division_by_zero_minus_one src/backend/riscv64/emit.cyr _bow_div "    EW(S, 0x00059463);   # bnez a1, 8\n    EW(S, 0x00000513);   # li a0, 0\n" => "" -> "words: EDIVR"
# mutant: compare_fused_over_a_label src/backend/riscv64/jump.cyr EPATCH "_setcc_end = 0 - 1;" => "" -> "words: a comparison a jump lands behind"
# mutant: compare_fused_from_afar src/backend/riscv64/jump.cyr ESETCC_FUSE " || GCP(S) != _setcc_end" => "" -> "words: a comparison with more behind it"
# mutant: compare_fused_unread src/backend/riscv64/jump.cyr ESETCC_FUSE "{ if (load32(_codebuf_base + at + 4) != _rv_set2(op)) { return 0; } }" => "{ }" -> "words: a comparison written over"
# mutant: le_is_lt src/backend/riscv64/jump.cyr _rv_set2 "if (op == 21 || op == 22) { return 0x00154513; }" => "" -> "words: ESETCC <="
# mutant: defer_area_left src/backend/riscv64/emit.cyr EDEFER_RESTORE "    EW(S, 0x00013023);   # sd zero, 0(sp)\n" => "" -> "words: EDEFER_RESTORE"
# mutant: vector_area_left src/backend/riscv64/emit.cyr EDEFER_RESTORE "    EW(S, 0x02013C23);   # sd zero, 56(sp)\n" => "" -> "words: EDEFER_RESTORE"
# mutant: table_under_sp src/backend/riscv64/vector.cyr EMIT_IVEC_TBL8 "_rv_addi(S, 2, 2, 0 - 16);" => "_rv_addi(S, 2, 2, 0);" -> "words: EMIT_IVEC_TBL8"
# mutant: table_left src/backend/riscv64/vector.cyr EMIT_IVEC_TBL8 "    EW(S, 0x00013423);   # sd zero, 8(sp)\n" => "" -> "words: EMIT_IVEC_TBL8"
# mutant: four_sums_fold_in_order src/backend/riscv64/vector.cyr _rv_vdot "_rv_vfold4(S, k, 0, 2, 1, 3);" => "_rv_vfold4(S, k, 0, 1, 2, 3);" -> "words: EMIT_F64V4_DOT"
# mutant: singles_fold_as_doubles src/backend/riscv64/vector.cyr _rv_vdot "_rv_vfold4(S, k, 0, 1, 2, 3);" => "_rv_vfold4(S, k, 0, 2, 1, 3);" -> "words: EMIT_F32V_DOT"
# mutant: eight_sums_fold_mirrored src/backend/riscv64/vector.cyr _rv_vdot "_rv_vfold(S, k, i, i + 4);" => "_rv_vfold(S, k, i, 7 - i);" -> "words: EMIT_F32V8_DOT"
# mutant: kernel_environment_cut src/backend/riscv64/emit.cyr ECLNORM "EW(S, 0x4012D293);" => "EW(S, 0x0012D293);" -> "words: ECLNORM in a kernel"
# mutant: tail_call_links src/backend/riscv64/fixup.cyr _rv_patch_fn "_rv_pair(a, 0, target - coff)" => "_rv_pair(a, 1, target - coff)" -> "run: flow"
# mutant: undefined_not_said src/backend/riscv64/fixup.cyr FIXUP "    _dce_undef_check(S, &live, fcnt_pre, fnc);\n" => "" -> "refused: a call of an undefined fn"
# mutant: thread_pointer_left src/backend/riscv64/emit.cyr ESECURE_STD_FDS "    EW(S, 0x00000213);   # li tp, 0\n" => "" -> "image: the thread pointer"
# mutant: kernel_thread_pointer_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x00000213);   # li tp, 0\n" => "" -> "image: a kernel image:"
# mutant: kernel_interrupts_left src/backend/riscv64/emit.cyr EKERNEL_START "    EW(S, 0x10401073);   # csrw sie, zero\n" => "" -> "image: a kernel image:"
# mutant: kernel_end_calls_the_firmware src/backend/riscv64/emit.cyr EEXIT "    if (L64(S + 0x18FCA0) == 1) { return _rv_halt(S); }" => "" -> "image: a kernel image:"
# mutant: kernel_registers_not_stored src/backend/riscv64/fixup.cyr FIXUP "        _rv_k_park(S, _rv_k_regs, \"_sbi_a0\", 7);\n" => "" -> "image: a0 and a1 in a kernel image's globals (above)"
# mutant: kernel_registers_named_too_early src/backend/riscv64/emit.cyr EKERNEL_START "    _rv_k_regs = GCP(S);\n" => "    if (_find_gvar_by_name(S, \"_sbi_a0\", 7) >= 0) { _rv_k_regs = GCP(S); }\n" -> "image: a0 and a1 in a kernel image's globals (below)"
# mutant: sret_is_mret src/backend/riscv64/emit.cyr _asm_rv_word "return 0x10200073;" => "return 0x30200073;" -> "image: asm { sret; }"
# mutant: kernel_entry_reads_the_stack src/backend/riscv64/emit.cyr ESECURE_STD_FDS "    if (L64(S + 0x18FCA0) != 0) { return 0; }" => "" -> "image: a kernel image:"
# mutant: linux_asked_for_the_firmware lib/sbi.cyr _sbi_ask "    if (_sbi_a0[0] == 0 - 2) { return 0 - 2; }\n" => "" -> "run: sbi_call(93, ..)"
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (no qemu-riscv64, no file(1), no llvm-mc), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_core
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
F=tests/fixtures/riscv64_core
TABLE=$F/words.txt
MC="llvm-mc -triple=riscv64 -mattr=+m,+a,+f,+d"
SKIPS=
skip() { SKIPS="$SKIPS $1"; echo "  SKIP: $2"; }

# ── words ────────────────────────────────────────────────────────────────────────────────────
{ sed '/^include "src\/common\/heap_regions.cyr"/q' src/main_riscv64.cyr; cat $F/words.cyr; } > "$T/words.cyr"
rc=0; "$CC" < "$T/words.cyr" > "$T/words" 2> "$T/words.err" || rc=$?
[ "$rc" = 0 ] || { echo "FAIL: $G: words: the harness does not build: $(grep -m1 '^error' "$T/words.err" || true)"; exit 1; }
chmod +x "$T/words"
rc=0; timeout 60 "$T/words" < /dev/null > "$T/got" 2> "$T/got.err" || rc=$?
[ "$rc" = 0 ] || bad "words: the harness stops, exit $rc: $(head -1 "$T/got.err")"

if [ "${1:-}" = --write ]; then
    [ "$GATE_FAILS" = 0 ] || exit 1
    command -v llvm-mc > /dev/null 2>&1 || { echo "$G: --write needs llvm-mc"; exit 1; }
    # A word of zeros is no instruction; every other is disassembled, in order, and joined back to its row.
    awk -F' [|] ' '$2 != "-" { n = split($2, w, " "); for (i = 1; i <= n; i++) if (w[i] != "00000000")
        printf "0x%s 0x%s 0x%s 0x%s\n", substr(w[i], 7, 2), substr(w[i], 5, 2), substr(w[i], 3, 2), substr(w[i], 1, 2) }' "$T/got" > "$T/hex"
    $MC --disassemble < "$T/hex" > "$T/dis" 2> "$T/dis.err" && [ ! -s "$T/dis.err" ] || { cat "$T/dis.err"; exit 1; }
    grep -v '^[[:space:]]*\.' "$T/dis" | tr -s '\t ' '  ' | sed 's/^ //; s/ $//' > "$T/asm"
    [ "$(wc -l < "$T/asm")" = "$(wc -l < "$T/hex")" ] || { echo "$G: --write: a word was not disassembled"; exit 1; }
    {
        sed '/^[^#]/,$d' $TABLE
        awk -F' [|] ' -v f="$T/asm" '$2 == "-" { print $1 " | - | -"; next }
            { n = split($2, w, " "); s = ""
              for (i = 1; i <= n; i++) { l = ".word 0"; if (w[i] != "00000000") getline l < f; s = s (i > 1 ? "; " : "") l }
              print $1 " | " $2 " | " s }' "$T/got"
    } > "$T/table" && cp "$T/table" $TABLE
    echo "$G: $TABLE written, $(grep -c '^[^#]' $TABLE) rows"
    exit 0
fi

grep -v '^#' $TABLE > "$T/table" || true
NR_=$(wc -l < "$T/table" | tr -d ' ')
r0=$GATE_FAILS
awk -F' [|] ' 'NR == FNR { w[$1] = $2; a[$1] = $3; o[++n] = $1; next }
     { if (!($1 in w)) print $1 ": not a row of the table"
       else if (w[$1] != $2) print $1 ": " $2 ", want " w[$1] " (" a[$1] ")"
       if ($1 in s) print $1 ": two rows of one name"
       s[$1] = 1 }
     END { for (i = 1; i <= n; i++) if (!(o[i] in s)) print o[i] ": the harness has no such row" }' "$T/table" "$T/got" > "$T/diff"
while IFS= read -r l; do bad "words: $l"; done < "$T/diff"
[ "$NR_" -ge 434 ] || bad "words: only $NR_ rows in $TABLE (floor 434)"
[ "$GATE_FAILS" = "$r0" ] && ok "words: $NR_ rows, each the table's"
if command -v llvm-mc > /dev/null 2>&1; then
    { echo '.option norelax'; cut -d'|' -f3 "$T/table" | sed 's/^ //' | grep -vx -- '-' | tr ';' '\n' | sed 's/^ *//'; } > "$T/t.s"
    cut -d'|' -f2 "$T/table" | tr -s ' ' '\n' | grep -E '^[0-9A-F]{8}$' > "$T/t.want"
    rc=0; $MC -show-encoding "$T/t.s" > "$T/t.enc" 2> "$T/t.err" || rc=$?
    # `# encoding: [0x13,0x05,0x00,0x00]`, the low byte first; `.word 0` is data and has none.
    sed -n 's/.*encoding: \[0x\(..\),0x\(..\),0x\(..\),0x\(..\)\].*/\4\3\2\1/p; s/^[[:space:]]*\.word[[:space:]]*0$/00000000/p' "$T/t.enc" | tr 'a-f' 'A-F' > "$T/t.got"
    NW=$(wc -l < "$T/t.want" | tr -d ' ')
    if [ "$rc" = 0 ] && cmp -s "$T/t.want" "$T/t.got" && [ "$NW" -ge 2779 ]; then ok "words: the table's $NW are its assembly's, from llvm-mc"
    else bad "words: the table's words are not its assembly's: llvm-mc rc $rc, $(diff "$T/t.want" "$T/t.got" | sed -n 2p) $(head -1 "$T/t.err")"; fi
else
    skip llvm-mc "words: no llvm-mc, so the table's words were not assembled again"
fi

# ── refused ──────────────────────────────────────────────────────────────────────────────────
no() {   # no <letter> <exit> <row> <text>
    rc=0; printf '%s' "$1" | timeout 60 "$T/words" > "$T/no.out" 2> "$T/no.err" || rc=$?
    if [ "$rc" = "$2" ] && [ "$(grep -cF -- "$4" "$T/no.err" || true)" = 1 ]; then ok "refused: $3"
    else bad "refused: $3: exit $rc, want $2 and '$4': $(head -1 "$T/no.err")"; fi
}
no a 1 "an immediate" "2048 does not fit an instruction's 12-bit immediate"
no b 1 "a store's offset" "-2049 does not fit a store's 12-bit offset"
no c 1 "a branch past 4 KiB" "4096 does not fit a conditional branch"
no d 1 "a jal past 1 MiB" "-1048580 does not fit a jal"
no e 1 "a jump off the 4-byte grid" "6 does not fit a jal"
no f 3 "an address past the reach" "is 2147481600 bytes from its use; an auipc pair reaches 2147481599 forwards and 2147485696 back"
no g 3 "a call past the reach" "is -2147485700 bytes from its use; an auipc pair reaches 2147481599 forwards and 2147485696 back"
no h 1 "a branch with no compare" "a riscv64 conditional jump at code offset 0 with no compare right before it"
no i 1 "an instruction between a compare and its branch" "at code offset 4 with no compare right before it"
no j 1 "a label between a compare and its branch" "at code offset 8 with no compare right before it"
no k 1 "a condition with no branch" "riscv64 has no branch for the condition 135"
no l 1 "a frame past 2 GiB" "2147483664 does not fit the 2 GiB a frame may take"
no n 1 "a comparison that is none" "23 does not fit a comparison's operator, 17 to 22"
no o 1 "a float literal's reload with no room" "the float literal at code offset 0 has no room for its reload"
no q 3 "code between a vector's last lane and its return" "internal: code between a vector's last lane and its return"
no p 1 "a NaN's call nothing patched" "1 call(s) for a NaN reached FIXUP unpatched: this driver never called ENAN_STUBS"
rc=0; printf m | "$T/words" > /dev/null 2>&1 || rc=$?
[ "$rc" = 4 ] && ok "refused: a redefined fn's old entry with no room for the jump" || bad "refused: a redefined fn's old entry with no room: exit $rc, want 4"

rc=0; "$CC" < src/main_riscv64.cyr > "$T/rv" 2> "$T/rv.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/rv" ] || { echo "FAIL: $G: src/main_riscv64.cyr does not build: $(grep -m1 '^error' "$T/rv.err" || true)"; exit 1; }
chmod +x "$T/rv"
bulk() { awk '/#BULK/ { for (i = 0; i < 27000; i++) print "g = 0x123456789ABCDEF0;"; next } { print }' "$1"; }
said() {   # said <row> <compiler> <source> <text>: refused once by that text, exit 1, no image
    rc=0; "$2" < "$3" > "$T/s.out" 2> "$T/s.err" || rc=$?
    n=$(grep -c '^error' "$T/s.err" || true)
    if [ "$rc" = 1 ] && [ ! -s "$T/s.out" ] && [ "$n" -ge 1 ] && grep -qF -- "$4" "$T/s.err"; then ok "refused: $1"
    else bad "refused: $1: exit $rc, $(wc -c < "$T/s.out" | tr -d ' ') bytes, $n errors, want exit 1, no image and '$4': $(grep -m1 '^error' "$T/s.err" || true)"; fi
}
printf 'fn f(): i64 { return nosuch(1); }\nsyscall(60, f());\n' > "$T/u.cyr"
said "a call of an undefined fn" "$T/rv" "$T/u.cyr" "refusing to emit binary with 1 reachable undefined function(s)"
# 2 GiB of image is past every capacity, so the limit is moved in a copy: 512 KiB, and data 2 MiB from the code.
mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
sed 's/^    if (hi >= 0 - 524288 \&\& hi <= 524287) { return 0; }$/    if (hi >= 0 - 128 \&\& hi <= 127) { return 0; }/' src/backend/riscv64/jump.cyr > "$T/t/src/backend/riscv64/jump.cyr"
[ "$(diff src/backend/riscv64/jump.cyr "$T/t/src/backend/riscv64/jump.cyr" | grep -c '^>' || true)" = 1 ] || bad "refused: the limit in _rv_pcrel_far was not moved (its line changed)"
rc=0; ( cd "$T/t" && "$CC" < src/main_riscv64.cyr ) > "$T/near" 2> "$T/near.err" || rc=$?
[ "$rc" = 0 ] || bad "refused: the copy does not build: $(grep -m1 '^error' "$T/near.err" || true)"
chmod +x "$T/near"
printf 'var a = 1;\nsyscall(60, a);\n' > "$T/n.cyr"
said "data out of reach" "$T/near" "$T/n.cyr" "bytes from its use; an auipc pair reaches 2147481599 forwards and 2147485696 back"

# ── image, run ───────────────────────────────────────────────────────────────────────────────
printf 'syscall(60, 42);\n' > "$T/exit.cyr"
printf 'var msg = "hello, riscv64\\n";\nsyscall(1, 1, msg, 15);\nsyscall(60, 0);\n' > "$T/hello.cyr"
for p in memory frames flow; do cp "$F/$p.cyr" "$T/$p.cyr"; done
bulk "$F/far.cyr" > "$T/far.cyr"
make_() {   # make_ <program> <mode>: $T/<program>.<mode>
    rc=0
    case $2 in
        plain) "$T/rv" < "$T/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        pie) "$T/rv" --pie < "$T/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
        wx0) CYRIUS_WX=0 "$T/rv" < "$T/$1.cyr" > "$T/$1.$2" 2> "$T/m.err" || rc=$? ;;
    esac
    chmod +x "$T/$1.$2"
    [ "$rc" = 0 ] && [ -s "$T/$1.$2" ] && return 0
    bad "run: $1 ($2) does not compile, rc $rc: $(grep -m1 '^error' "$T/m.err" || true)"
    return 1
}
make_ exit plain || true
make_ exit pie || true
# The landing starts by reading argc, `ld t0, 0(sp)`. (`shared;` and `object;` are refused by name: an image a host loads
# into its own process would have to keep the host's tp.)
for m in plain pie; do
    od -An -v -tx4 -w4 "$T/exit.$m" | tr -d ' ' | awk '$1 == "00000213" { n++ } $1 == "00013283" && !at { at = NR; b = p } { p = $1 }
        END { print (at ? b : "no landing"), n + 0 }' > "$T/tp"
    [ "$(cat "$T/tp")" = "00000213 1" ] && ok "image: the thread pointer starts 0 ($m)" \
        || bad "image: the thread pointer ($m): before the landing's first instruction, and how many 'li tp, 0' in all: $(cat "$T/tp"), want 00000213 1"
done
printf 'kernel;\nvar n = 0;\nfn f(a): i64 { return syscall(a, 1, 2); }\nsyscall(1, 1, 2, 3);\nsyscall(7, 1, 2, 3);\nn = f(8);\nsyscall(60, n);\n' > "$T/kern.cyr"
make_ kern plain || true
od -An -v -tx4 -w4 "$T/kern.plain" | tr -d ' ' | awk '{ n[$1]++ } END { print n["00000213"] + 0, n["00013283"] + 0, n["00000073"] + 0, n["00100073"] + 0, n["10401073"] + 0 }' > "$T/kw"
[ "$(cat "$T/kw")" = "1 0 0 4 5" ] && ok "image: a kernel image: tp starts 0, no argc is read, four ebreaks and no ecall, the interrupts off" \
    || bad "image: a kernel image: how many 'li tp, 0', 'ld t0, 0(sp)', ecall, ebreak and 'csrw sie, zero': $(cat "$T/kw"), want 1 0 0 4 5 (ebreak: two literal numbers, a variable one, and the stub's own for poll; csrw: the entry's and the four loops', its own, the stub's, the exit's and the end's)"
# The entry's two stores stand behind the loop that clears .bss (its last word is `j -12`). Each is followed to its
# global: what the file has there is that global's own value, 11 or 22.
D='var _sbi_a0: i64[1] = {11};\nvar _sbi_a1: i64[1] = {22};\n'
printf "kernel;\n${D}var n = 3;\nn = n + 1;\n" > "$T/above.cyr"
printf "kernel;\nvar n = 3;\nn = n + 1;\n$D" > "$T/below.cyr"
printf 'kernel;\nvar n = 3;\nn = n + 1;\n' > "$T/without.cyr"
for p in above below without; do
    make_ $p plain || continue
    od -An -v -tx4 -w4 "$T/$p.plain" | tr -d ' ' | awk '
        function hex(h,   i, v) { v = 0; for (i = 1; i <= length(h); i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1; return v }
        function store(k,   s, lo) {   # the auipc t0 and the sd at words k and k + 1
            if (w[k] == "00000013" && w[k + 1] == "00000013") return "nothing"
            s = hex(w[k + 1]); lo = int(s / 33554432) * 32 + int(s / 128) % 32; if (lo > 2047) lo -= 4096
            if (w[k] !~ /297$/ || s % 128 != 35 || int(s / 4096) % 256 != 43) return w[k] " " w[k + 1]   # sd .., ..(t0)
            return "a" (int(s / 1048576) % 32 - 10) " at " hex(w[k + (hex(substr(w[k], 1, 5)) * 4096 + lo) / 4])
        }
        { w[NR] = $1 } $1 == "ff5ff06f" { at = NR + 1 }
        END { print at ? store(at) ", " store(at + 2) : "no entry" }' > "$T/pk"
    if [ $p = without ]; then want='nothing, nothing'; else want='a0 at 11, a1 at 22'; fi
    [ "$(cat "$T/pk")" = "$want" ] && ok "image: a0 and a1 in a kernel image's globals ($p): $want" \
        || bad "image: a0 and a1 in a kernel image's globals ($p): $(cat "$T/pk"), want $want"
done
printf 'kernel;\n#naked\nfn h(): i64 { asm { sret; } }\nvar a = &h;\n' > "$T/sret.cyr"
if make_ sret plain; then
    n=$(od -An -v -tx4 -w4 "$T/sret.plain" | grep -c '10200073' || true)
    [ "$n" = 1 ] && ok "image: asm { sret; } is 10200073, once" || bad "image: asm { sret; } is 10200073 $n times, want once"
fi
if command -v file > /dev/null 2>&1; then
    d=$(file -b "$T/exit.plain")
    case $d in "ELF 64-bit LSB executable, "*RISC-V*"double-float ABI"*"statically linked"*) ok "image: $d" ;; *) bad "image: file(1) says '$d'" ;; esac
    d=$(file -b "$T/exit.pie")
    case $d in "ELF 64-bit LSB pie executable, "*RISC-V*"double-float ABI"*) ok "image: --pie: $d" ;; *) bad "image: --pie: file(1) says '$d'" ;; esac
else
    skip file "image: no file(1), so the output was not named by it"
fi
if command -v qemu-riscv64 > /dev/null 2>&1; then
    rc=0; timeout 60 qemu-riscv64 "$T/exit.plain" > "$T/o" 2>&1 || rc=$?
    [ "$rc" = 42 ] && [ ! -s "$T/o" ] && ok "run: syscall(60, 42) exits 42" || bad "run: syscall(60, 42) exits $rc: $(head -c 80 "$T/o")"
    if make_ hello plain; then
        rc=0; timeout 60 qemu-riscv64 "$T/hello.plain" > "$T/o" 2>&1 || rc=$?
        [ "$rc $(cat "$T/o")" = "0 hello, riscv64" ] && ok "run: a raw write prints" || bad "run: a raw write: exit $rc, '$(head -c 80 "$T/o")'"
    fi
    printf 'include "lib/sbi.cyr"\nsyscall(60, 40 - sbi_call(93, 0, 7, 0, 0));\n' > "$T/sbi.cyr"
    if make_ sbi plain; then
        rc=0; timeout 60 qemu-riscv64 "$T/sbi.plain" > "$T/o" 2>&1 || rc=$?
        [ "$rc" = 42 ] && ok "run: sbi_call(93, ..) answers -2" || bad "run: sbi_call(93, ..): exit $rc, want 42 (7: Linux took it for an exit)"
    fi
    head -c 400000 /dev/zero > "$T/zeros"   # how deep flow's tail call goes: far past the 8 MiB of a stack
    while read -r p want bytes; do
        rc=0; "$CC" < "$T/$p.cyr" > "$T/$p.x86" 2> "$T/m.err" || rc=$?
        chmod +x "$T/$p.x86"
        rx=0; timeout 60 "$T/$p.x86" < "$T/zeros" > "$T/$p.want" 2>&1 || rx=$?
        n=$(wc -c < "$T/$p.want" | tr -d ' ')
        if [ "$rc $rx $n" != "0 $want $bytes" ]; then bad "run: $p on x86_64: compile $rc, exit $rx, $n bytes, want exit $want and $bytes bytes"; continue; fi
        for m in plain pie wx0; do
            make_ "$p" $m || continue
            rc=0; timeout 30 qemu-riscv64 "$T/$p.$m" < "$T/zeros" > "$T/$p.out" 2> "$T/q.err" || rc=$?
            if [ "$rc" = "$want" ] && cmp -s "$T/$p.want" "$T/$p.out"; then ok "run: $p ($m): exit $rc, the $bytes bytes x86_64 prints"
            else
                at=$(cmp "$T/$p.want" "$T/$p.out" 2>&1 | sed 's/.*differ: //; s/.*EOF/ends early:/' | head -1)
                bad "run: $p ($m): exit $rc, want $want; $(wc -c < "$T/$p.out" | tr -d ' ') bytes of $bytes, first difference: ${at:-none}"
            fi
        done
    done <<'LIST'
memory 0 672
frames 42 1216
flow 42 312
far 42 328
LIST
else
    skip qemu-riscv64 "run: no qemu-riscv64, so no program was run"
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not found:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: $NR_ emitted sequences as assembled, what does not reach refused by name, and six programs that run as on x86_64"
exit 0
