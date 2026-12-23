#!/bin/sh
# Gate: the data-segment vaddr EMITELF_USER writes is the one FIXUP patched against.
#
# THE DEFECT (v6.6.3). `_wx_data_vaddr` derives the RW segment's vaddr by rounding the END
# OF CODE up to a 2 MB boundary, and FIXUP and EMITELF_USER each computed it independently
# and were expected to agree. `CYRIUS_DCE=1` breaks that: FIXUP computes dbase, bakes every
# absolute gvar/string address into the code, and only THEN does the DCE pass COMPACT and
# shrink `cp`. EMITELF_USER re-derived from the smaller `cp` and emitted a PT_LOAD at a
# vaddr the code had never been patched for.
#
# Measured on sankhya 3.0.1's `tests/sankhya.bcyr` at 6.6.2:
#
#     no DCE : LOAD vaddr=0x800000 RW   2,660,464 bytes   rc=0, full benchmark table
#     DCE    : LOAD vaddr=0x600000 RW     686,192 bytes   rc=139, ZERO output
#
# ...while the code still executed `movabsq $0x8000b0, %rcx; movq %rax, (%rcx)` — a store
# into unmapped space during GLOBAL INITIALISATION, so it died before main. The same repo's
# MAIN binary was fine with DCE because its code size happened to round into the same 2 MB
# bucket either way, which is why the filing read as "specific to the benchmark translation
# unit" rather than as a codegen defect.
#
# ⛔ WHY THIS GATE IS STRUCTURAL, and the reason must survive an "upgrade" attempt.
# The behavioural test needs a binary whose code crosses a 2 MB bucket when DCE compacts it.
# No in-tree fixture reaches that:
#   * cycc's own source: 1,251,864 -> 1,215,000 bytes. Both land at 0x600000 — no crossing,
#     so a gate built on it passes against the BROKEN compiler.
#   * synthetic dead code sized past 2 MB: until 6.7.14 DCE listed the fns as dead but did NOT
#     compact — measured at 400 fns it compacts (220,701 bytes eliminated); at 4,200 and at
#     22,000 it NOPs and stops. ⚠ CORRECTED 6.6.18: this read "`DECODE_WALK_OK` fails on the
#     generated bodies". It does not: the repair registry held 4,096 dead-code runs and a
#     saturated registry declined the whole pass.
# Rows 1-4 pin the mechanism structurally, which beats a behavioural-looking check that cannot
# fail — the same call `deps_family_expansion_ordered.sh` documents for its own case.
# 6.7.14 — ROW 10 IS THE BEHAVIOURAL ONE. The run registry grows (util.cyr _wpnr_grow), so 10,500
# dead fns (9,000 until 6.7.20) of over 200 B each (over 2 MB of code, data at 0x800000) compact to a
# few hundred bytes of code whose re-derived data base would be 0x600000: the binary must keep its
# data at 0x800000 and run. issues/archived/2026-10-15-kybernet-dce-compaction-cap-agnos-init.md
#
# Mutation-proven: deleting either `_wx_dbase_frozen` guard reddens this gate, and restores
# the sankhya segfault.
# ⛔ 6.8.1 — rows 1-4 named the x86 and aarch64 files by hand, so a third backend that re-derives its data base would
# have gone unread. They read every src/backend/*/fixup.cyr that lays its data out by `_wx_data_vaddr` (two at least,
# and one that does not is named), and a planted third backend without the freeze must be reported.
# mutant: two_backends_by_hand tests/gates/codegen/dce_data_vaddr_frozen.sh frozen "for F in \"$1\"/src/backend/*/fixup.cyr; do" => "for F in \"$1/src/backend/x86/fixup.cyr\" \"$1/src/backend/aarch64/fixup.cyr\"; do" -> "a planted third backend that never records its data base"
# mutant: x86_records_nothing src/backend/x86/fixup.cyr - "_wx_dbase_frozen = dbase;   #" => "#" -> "src/backend/x86/fixup.cyr: FIXUP does not record dbase"
# mutant: a64_rederives src/backend/aarch64/fixup.cyr - "if (_wx_dbase_frozen != 0) { dbase = _wx_dbase_frozen; }" => "" -> "src/backend/aarch64/fixup.cyr: EMITELF_USER re-derives dbase"
#
# See docs/development/issues/archived/sankhya-dce-bench-segfault.md
#
# 6.6.20 — THE FREEZE IS A W^X-ONLY FIX (rows 6-7). Two layouts have no gap to freeze into: a
# `kernel;` image (ELF32 multiboot and CYRIUS_ELF64_KERNEL=1) and CYRIUS_WX=0 (one RWX PT_LOAD)
# put .bss/.rodata DIRECTLY after the code, from the post-compaction cp. Under CYRIUS_DCE=1 both
# compacted, so the data moved down under every address FIXUP had already patched in. The
# fix declines compaction for both (runtime.cyr _dce_compact_why) and names it in the
# unreachable-fns note. What THIS gate's probes measure on the 6.6.19 compiler:
#   Row 6 RUNS the WX=0 binary. Its probe (60 dead fns, 7,596 B eliminated) exits rc 0 and
#   writes 8 NUL bytes instead of "data-ok" (rc 42): .bss moved to 0x400150 while the code
#   still uses the pre-compaction 0x401ef8 (G) and 0x401f10 (the string), which now fall in
#   the zero-filled tail of the segment. Other shapes fault instead: the 6.6.20 audit's own
#   60-dead-fn probe (9,930 B eliminated) died rc 139. Either way, each flag alone exits 42.
#   Row 7 cannot run a kernel, so it DECODES one: the .bss and .rodata vaddrs readelf reports
#   must each occur as an imm64 inside .text. Its probe moves .bss 0x1003e0 -> 0x1000f8 on
#   ELF32 and 0x100428 -> 0x100140 on ELF64, while the code still addresses 0x1003e0 /
#   0x100428 — past the image, so a kernel scribbles memory instead of faulting.
#   Both rows also pinned the decline note, and row 6's anti-vacuous half proves the probe really
#   compacts under W^X.
#
# 6.7.11 — THE DECLINE IS GONE: BOTH LAYOUTS COMPACT AND MOVE THE DATA WITH THE CODE (rows 6-9).
# agnos needs the shrink (issues/archived/2026-10-10-agnos-kernel-dce-compaction-moves-data.md). wp_compact
# now ends the code at cp' = align8(cp - deleted), plus 8 when the move would be 8 mod 16, and
# subtracts the move from every data imm64 FIXUP patched (_wp_data_follows, ir.cyr), so every
# array FIXUP padded to 16 keeps its alignment. Rows 6 and 7 are INVERTED: the probe must compact
# (`dead code eliminated`, a smaller image) AND keep running / keep its .bss and .rodata vaddrs
# as imm64s in .text. Row 8 is the filed k.cyr (`var A[32]`), whose plain move is 8 mod 16: the
# pad must be there, zero, and A's address 16-aligned. Row 9 builds a kernel at two load bases:
# no byte of .bss or .rodata may differ, i.e. no data word holds a data address the move would
# have to repair (the fix shifts code -> data sites only).
# Mutations (6.7.11, each a scratch copy of the tree, its compiler built by build/cycc; re-run
# 6.7.12 through this gate, which stops at its first RED row, and with `fail` made non-exiting to
# list every RED row): the data shift dropped from _wp_data_fix -> the gate stops at row 6 (the
# WX=0 binary exits 0 with no output); every RED row: 6, 7 (all four .bss / .rodata vaddrs absent
# from .text, ELF32 and ELF64) and 8 (A not addressed, both kernels). The +8 pad dropped from
# _wp_data_end -> the gate stops at row 8 (code ends at 184, want 192); every RED row: 8 only (the
# code end and A at 8 mod 16, both kernels). The 6.6.20 declines restored in _dce_compact_why ->
# the gate stops at row 6 (no elimination); every RED row: 6, 7, 8 and 9 (nothing compacts).
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
fail() { echo "FAIL: dce_data_vaddr_frozen: $1"; exit 1; }

WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: dce_data_vaddr_frozen: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$WORK"' EXIT

# 1-4. frozen <root>: every backend's FIXUP under <root> that lays its data out by _wx_data_vaddr. One line for each
# thing wrong, `note: ..` for a backend without such a layout, and the number read on the last line.
frozen() {
    N=0
    for F in "$1"/src/backend/*/fixup.cyr; do
        R=${F#"$1"/}
        sed 's/#.*//' "$F" > "$WORK/code"
        grep -q '_wx_data_vaddr(' "$WORK/code" || { echo "note: $R does not lay its data out by _wx_data_vaddr"; continue; }
        N=$((N + 1))
        # 1. the frozen slot exists
        grep -q '^var _wx_dbase_frozen = 0;' "$F" || { echo "$R: no '_wx_dbase_frozen' global — the freeze was removed"; continue; }
        # 2. FIXUP records the dbase it patched against; 3. EMITELF_USER prefers the recorded value over a re-derive
        REC=$(awk '/_wx_dbase_frozen = dbase;/ { print NR; exit }' "$WORK/code")
        USE=$(awk '/if \(_wx_dbase_frozen != 0\) \{ dbase = _wx_dbase_frozen; \}/ { print NR; exit }' "$WORK/code")
        [ -n "$REC" ] || { echo "$R: FIXUP does not record dbase into _wx_dbase_frozen"; continue; }
        [ -n "$USE" ] || { echo "$R: EMITELF_USER re-derives dbase instead of using the frozen one"; continue; }
        # 4. ANTI-VACUOUS: the recorded assignment must come BEFORE the emitter's override, otherwise the greps could
        #    be satisfied by misordered text.
        [ "$REC" -lt "$USE" ] || echo "$R: dbase is consumed at line $USE before it is recorded at line $REC"
    done
    echo "$N"
}
frozen "$ROOT" > "$WORK/fz"
NB=$(tail -1 "$WORK/fz")
sed -n 's/^note: /  note: /p' "$WORK/fz"
E=$(sed '$d' "$WORK/fz" | grep -v '^note: ' | head -1 || true)
[ -z "$E" ] || fail "$E"
[ "$NB" -ge 2 ] || fail "only $NB src/backend/*/fixup.cyr with a _wx_data_vaddr layout (floor 2): rows 1-4 read nothing"
mkdir -p "$WORK/pl/src"; cp -R "$ROOT/src/backend" "$WORK/pl/src/"; mkdir "$WORK/pl/src/backend/zz64"
sed '/_wx_dbase_frozen = dbase;/d' "$ROOT/src/backend/x86/fixup.cyr" > "$WORK/pl/src/backend/zz64/fixup.cyr"
frozen "$WORK/pl" > "$WORK/fz"   # a file, not a pipe into grep -q: under pipefail its SIGPIPE would be the verdict
grep -q '^src/backend/zz64/fixup.cyr: FIXUP does not record dbase' "$WORK/fz" \
    || fail "a planted third backend that never records its data base (src/backend/zz64/fixup.cyr) is not reported"

# 5. a DCE build still runs — cheap smoke, and it does catch a gross break even though it
#    cannot catch the bucket-crossing case above.
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || fail "no compiler at $CC"
cd "$ROOT"
printf 'include "lib/syscalls.cyr"\nvar gz = 0;\nfn unused_a(): i64 { return 1; }\nfn unused_b(): i64 { return 2; }\nfn main(): i64 { store64(&gz, 7); return load64(&gz) - 7; }\n' > "$WORK/t.cyr"
CYRIUS_DCE=1 "$CC" < "$WORK/t.cyr" > "$WORK/t.bin" 2>/dev/null || fail "DCE build failed"
chmod +x "$WORK/t.bin"
"$WORK/t.bin" || fail "a DCE-built binary did not exit 0"

# and the RW vaddr must match the non-DCE build of the same source
"$CC" < "$WORK/t.cyr" > "$WORK/n.bin" 2>/dev/null || fail "non-DCE build failed"
VD=$(readelf -lW "$WORK/t.bin" 2>/dev/null | awk '/LOAD/ && /RW/ {print $3}')
VN=$(readelf -lW "$WORK/n.bin" 2>/dev/null | awk '/LOAD/ && /RW/ {print $3}')
[ -n "$VD" ] || fail "could not read the DCE build's RW segment vaddr"
[ "$VD" = "$VN" ] || fail "RW vaddr moved under DCE: $VN -> $VD"

# 6. CYRIUS_WX=0: one RWX segment, data right after the code. Since 6.7.11 compaction runs there
#    and the data moves down with the code — the binary must shrink AND run. 60 dead fns, two
#    globals and a string, so the data has somewhere to go.
awk 'BEGIN { for (i = 0; i < 60; i++) printf "fn dead%d(x): i64 { var a = x * %d; var b = a + 7; var c = b * b; return c - a + %d; }\n", i, i + 3, i * 1000 + 7;
             print "var G = 40;"; print "var H = 2;";
             print "fn main(): i64 { syscall(1, 1, \"data-ok\\n\", 8); G = G + H; return G; }";
             print "var rc = main();"; print "syscall(60, rc);" }' > "$WORK/w.cyr"
CYRIUS_DCE=1 "$CC" < "$WORK/w.cyr" > "$WORK/w_wx.bin" 2> "$WORK/w_wx.err" || fail "row 6: W^X DCE build failed"
grep -q 'dead code eliminated' "$WORK/w_wx.err" \
    || fail "row 6: the probe no longer compacts under W^X, so its WX=0 half proves nothing: $(cat "$WORK/w_wx.err")"
CYRIUS_DCE=0 CYRIUS_WX=0 "$CC" < "$WORK/w.cyr" > "$WORK/w0n.bin" 2> /dev/null || fail "row 6: CYRIUS_WX=0 build failed"
CYRIUS_DCE=1 CYRIUS_WX=0 "$CC" < "$WORK/w.cyr" > "$WORK/w0.bin" 2> "$WORK/w0.err" || fail "row 6: CYRIUS_WX=0 DCE build failed"
grep -q 'dead code eliminated' "$WORK/w0.err" \
    || fail "row 6: CYRIUS_WX=0 does not compact under CYRIUS_DCE=1: $(cat "$WORK/w0.err")"
if grep -q 'compaction declined' "$WORK/w0.err"; then fail "row 6: CYRIUS_WX=0 still declines compaction: $(cat "$WORK/w0.err")"; fi
W0N=$(wc -c < "$WORK/w0n.bin"); W0D=$(wc -c < "$WORK/w0.bin")
[ "$W0D" -lt "$W0N" ] || fail "row 6: the CYRIUS_WX=0 DCE binary is $W0D B, not smaller than the plain build's $W0N B"
chmod +x "$WORK/w0.bin"
WRC=0
"$WORK/w0.bin" > "$WORK/w0.out" || WRC=$?
WOUT=$(tr -d '\000' < "$WORK/w0.out")
[ "$WRC" = 42 ] && [ "$WOUT" = "data-ok" ] \
    || fail "row 6: a CYRIUS_DCE=1 CYRIUS_WX=0 binary exits $WRC with output '$WOUT' (want 42, 'data-ok') — compaction moved the data and the patched addresses did not follow"

# 7. `kernel;` (ELF32 multiboot, and CYRIUS_ELF64_KERNEL=1): data right after the code, no way to
#    run it here — so decode it. Every section vaddr the image claims for its data must be an
#    imm64 the code actually uses, with and without compaction, and DCE=1 must compact.
sect() {  # sect <bin> <name> -> "addr off size" (hex, no 0x)
    readelf -SW "$1" 2>/dev/null | awk -v n="$2" '{ for (i = 1; i <= NF; i++) if ($i == n) { print $(i + 2), $(i + 3), $(i + 4); exit } }'
}
# code_end <bin> <text file offset> <text size>: the .text offset just past its LAST `mov eax, 60; syscall`
# (`b8 3c 00 00 00 0f 05`, the top level's exit — the probes' code ends there), -1 when there is none
code_end() {
    od -An -tx1 -v -j "$2" -N "$3" "$1" | tr -s ' \n' '\n\n' | awk 'NF { b[n++] = $1 }
        END { e = -1; for (i = 0; i + 6 < n; i++) if (b[i] == "b8" && b[i+1] == "3c" && b[i+2] == "00" && b[i+3] == "00" \
            && b[i+4] == "00" && b[i+5] == "0f" && b[i+6] == "05") e = i + 7; print e }'
}
imm_in_text() {  # imm_in_text <bin> <hex vaddr> — the 8-byte little-endian imm64 occurs in .text
    set -- "$1" "$2" $(sect "$1" .text)
    [ -n "${5:-}" ] || return 1
    want=$(printf '%016x' $((0x$2)) | sed 's/../& /g' | awk '{ for (i = NF; i >= 1; i--) printf " %s", $i; printf " " }')
    od -An -tx1 -v -j $((0x$4)) -N $((0x$5)) "$1" | tr '\n' ' ' | tr -s ' ' | grep -qF "$want"
}
{ echo 'kernel;'
  awk 'BEGIN { for (i = 0; i < 6; i++) printf "fn dead%d(x): i64 { var a = x * %d; var b = a + 7; var c = b * b; return c - a + %d; }\n", i, i + 3, i * 1000 + 7 }'
  printf 'var G = 40;\nfn main(): i64 { var s = "kdata"; G = G + load8(s); return G; }\nmain();\n'
} > "$WORK/k.cyr"
for KE in KERNEL32=1 CYRIUS_ELF64_KERNEL=1; do
    for D in 0 1; do
        env "$KE" CYRIUS_DCE=$D "$CC" < "$WORK/k.cyr" > "$WORK/k$D.bin" 2> "$WORK/k$D.err" || fail "row 7 ($KE DCE=$D): kernel build failed: $(tail -1 "$WORK/k$D.err")"
        # 6.7.20: G has a value, so it is in .data; .bss holds the zero globals (memory only) and is empty here —
        # an empty section's address is nobody's, so it is checked only when it holds something.
        for SN in .data .rodata .bss; do
            set -- $(sect "$WORK/k$D.bin" "$SN")
            SA=${1:-}
            [ -n "$SA" ] || fail "row 7 ($KE DCE=$D): no $SN section in the kernel image"
            if [ "$SN" = .bss ] && [ "$((0x${3:-0}))" = 0 ]; then continue; fi
            imm_in_text "$WORK/k$D.bin" "$SA" \
                || fail "row 7 ($KE DCE=$D): $SN is at 0x$SA but no code addresses it — the data moved after the addresses were patched in"
        done
    done
    grep -q 'dead code eliminated' "$WORK/k1.err" \
        || fail "row 7 ($KE): CYRIUS_DCE=1 does not compact a kernel image: $(cat "$WORK/k1.err")"
    if grep -q 'compaction declined' "$WORK/k1.err"; then fail "row 7 ($KE): the kernel still declines compaction: $(cat "$WORK/k1.err")"; fi
    K0=$(wc -c < "$WORK/k0.bin"); K1=$(wc -c < "$WORK/k1.bin")
    [ "$K1" -lt "$K0" ] || fail "row 7 ($KE): the DCE kernel is $K1 B, not smaller than the plain one's $K0 B"
    B0=$(sect "$WORK/k0.bin" .data | cut -d' ' -f1); B1=$(sect "$WORK/k1.bin" .data | cut -d' ' -f1)
    [ $((0x$B1)) -lt $((0x$B0)) ] || fail "row 7 ($KE): .data did not move down with the code (0x$B0 -> 0x$B1)"
done

# 8. The filed k.cyr: `var A[32]` sits after G, padded to 16 against the OLD data base, and the
#    plain move (cp - align8(cp - deleted)) is 8 mod 16 — so the new code end must carry 8 more
#    bytes, zero, and A's address must still be 16-aligned and still be what the code uses.
#    ⚠ 6.7.20 — WHICH PROBE MOVES 8 MOD 16 DEPENDS ON CODE SIZE. Frame-trim deleting the dead
#    callee-saved saves (20 B per dead fn here) made the filed six-fn probe's move 672 B, 0 mod 16,
#    and the row's anti-vacuous test went RED with nothing wrong. The row now walks 6..11 dead fns:
#    every probe it builds is checked (the pad present exactly when the move is 8 mod 16), the
#    filed six-fn shape always, and it stops once a probe exercised the pad on both kernels — none
#    in the range doing so is the RED anti-vacuous verdict. Mutation (6.7.20): the +8 pad dropped
#    from _wp_data_end -> RED "row 8 (KERNEL32=1, 7 fns): the compacted code ends at 160, want 168".
#    ⚠ 6.7.20 — AND THE MOVE IS FROM THE CODE'S OWN END, NOT .text's. wp_compact rounds the code's pre-pad
#    end moved down (`_wp_code_end`, 6.7.20's 6243de247), while .text's size is that end rounded up to 8
#    by FIXUP. The row modelled the move from .text's size, which agrees only when the code ends on 8: the
#    constant-operand fold left the 8-fn probe's code ending at 883 in an 888-byte .text, the compactor
#    rightly ended the moved code at 152 and the row wanted 168. The end is now read off the plain image
#    (the last `mov eax, 60; syscall`, where these probes end), and the pad past it must be zero in the
#    plain image as in the moved one: FIXUP's pad held the bytes of code taken back past the end (the
#    6-fn probe's `6d`, then 7 more), and the move carried them below the moved code. Mutations: the
#    move taken from .text's size again -> RED on that probe ("ends at 152, want 168"); FIXUP's pad not
#    written -> RED ("the plain image's 1-byte pad past its code is not zero"). CHANGELOG [6.7.20]
R8_PAD=0
NF=6
while [ "$NF" -le 11 ] && [ "$R8_PAD" -lt 2 ]; do
  R8_PAD=0
  { echo 'kernel;'
    awk -v nf="$NF" 'BEGIN { for (i = 0; i < nf; i++) printf "fn dead%d(x): i64 { var a = x * %d; var b = a + 7; var c = b * b; return c - a + %d; }\n", i, i + 3, i * 1000 + 7 }'
    printf 'var G = 40;\nvar A[32];\nfn main(): i64 { var s = "kdata"; G = G + load8(s); store64(&A, G); return G; }\nmain();\n'
  } > "$WORK/ka.cyr"
  for KE in KERNEL32=1 CYRIUS_ELF64_KERNEL=1; do
    MB=0; [ "$KE" = KERNEL32=1 ] && MB=12   # the ELF32 .text section starts with the 12-byte multiboot1 header
    env "$KE" CYRIUS_DCE=0 "$CC" < "$WORK/ka.cyr" > "$WORK/ka0.bin" 2> /dev/null || fail "row 8 ($KE, $NF fns): kernel build failed"
    env "$KE" CYRIUS_DCE=1 "$CC" < "$WORK/ka.cyr" > "$WORK/ka1.bin" 2> "$WORK/ka1.err" || fail "row 8 ($KE, $NF fns): DCE kernel build failed"
    N=$(grep 'bytes of dead code eliminated' "$WORK/ka1.err" | grep -o '[0-9][0-9]*' | head -1 || true)
    [ -n "$N" ] || fail "row 8 ($KE, $NF fns): no elimination: $(cat "$WORK/ka1.err")"
    set -- $(sect "$WORK/ka0.bin" .text); CP0=$((0x$3 - MB))
    E0=$(code_end "$WORK/ka0.bin" $((0x$2)) $((0x$3)))
    [ "$E0" -gt "$MB" ] || fail "row 8 ($KE, $NF fns): no \`mov eax, 60; syscall\` in the plain image's .text — its code end is unknown"
    E0=$((E0 - MB))
    [ "$E0" -le "$CP0" ] && [ "$E0" -gt $((CP0 - 8)) ] || fail "row 8 ($KE, $NF fns): the code ends at $E0, not in .text's last 8 bytes (size $CP0)"
    PAD0=$(od -An -tx1 -v -j $((0x$2 + MB + E0)) -N $((CP0 - E0)) "$WORK/ka0.bin" | tr -d ' \n' | tr -d 0)
    [ -z "$PAD0" ] || fail "row 8 ($KE, $NF fns): the plain image's $((CP0 - E0))-byte pad past its code is not zero ($PAD0)"
    set -- $(sect "$WORK/ka1.bin" .text); CP1=$((0x$3 - MB)); CODE1=$((0x$2 + MB))
    WP=$((E0 - N)); AL=$(( (WP + 7) / 8 * 8 ))
    PADW=0
    if [ $(( (CP0 - AL) % 16 )) = 8 ]; then PADW=8; R8_PAD=$((R8_PAD + 1)); fi
    [ "$CP1" = $((AL + PADW)) ] || fail "row 8 ($KE, $NF fns): the compacted code ends at $CP1, want $((AL + PADW)) (align8($E0 - $N) + a $PADW-byte pad)"
    PAD=$(od -An -tx1 -v -j $((CODE1 + WP)) -N $((CP1 - WP)) "$WORK/ka1.bin" | tr -d ' \n' | tr -d 0)
    [ -z "$PAD" ] || fail "row 8 ($KE, $NF fns): the $((CP1 - WP)) bytes between the moved code and its new end are not zero"
    set -- $(sect "$WORK/ka0.bin" .bss); A0=$((0x$1 + 0x$3 - 256))   # A is the last 256 bytes of .bss
    set -- $(sect "$WORK/ka1.bin" .bss); A1=$((0x$1 + 0x$3 - 256))
    [ $((A0 % 16)) = 0 ] || fail "row 8 ($KE, $NF fns): A is at $A0 without compaction, not 16-aligned — the probe is wrong"
    [ $((A1 % 16)) = 0 ] || fail "row 8 ($KE, $NF fns): A moved to $(printf 0x%x $A1), 8 mod 16 — the data move is not a multiple of 16"
    [ $((A0 - A1)) = $((CP0 - CP1)) ] || fail "row 8 ($KE, $NF fns): A moved $((A0 - A1)) B while the code end moved $((CP0 - CP1)) B"
    imm_in_text "$WORK/ka1.bin" "$(printf %x $A1)" || fail "row 8 ($KE, $NF fns): A is at $(printf 0x%x $A1) but no code addresses it"
  done
  NF=$((NF + 1))
done
# anti-vacuous: some probe's plain move must be 8 mod 16 on both kernels, or this row does not exercise the pad
[ "$R8_PAD" = 2 ] || fail "row 8: no probe of 6..11 dead fns has a plain move of 8 mod 16 on both kernels — the row no longer exercises the pad"

# 9. Load base 0x100000 vs 0x200000, compacted: .text moves its imm64s, and NO byte of .data
#    (static initializers; .bss until 6.7.20, when the zero globals left the file) or .rodata may
#    differ — a data word holding a data address would, and the move above re-points code -> data
#    sites only. The probe carries every static-init shape.
{ echo 'kernel;'
  awk 'BEGIN { for (i = 0; i < 6; i++) printf "fn dead%d(x): i64 { var a = x * %d; var b = a + 7; var c = b * b; return c - a + %d; }\n", i, i + 3, i * 1000 + 7 }'
  printf 'var G = 7;\nvar S = "hello";\nvar P = &G;\nvar Q: i64[2] = {1, 2};\nvar R = Q[1];\nfn main(): i64 { return G + load8(S) + load64(P) + R + Q[1]; }\nmain();\n'
} > "$WORK/kb.cyr"
for B in 0x100000 0x200000; do
    CYRIUS_KERNEL_BASE=$B CYRIUS_DCE=1 "$CC" < "$WORK/kb.cyr" > "$WORK/kb$B.bin" 2> "$WORK/kb$B.err" || fail "row 9: kernel build at $B failed: $(tail -1 "$WORK/kb$B.err")"
    grep -q 'dead code eliminated' "$WORK/kb$B.err" || fail "row 9: the kernel at $B does not compact: $(cat "$WORK/kb$B.err")"
done
cmp -s "$WORK/kb0x100000.bin" "$WORK/kb0x200000.bin" && fail "row 9: the two load bases built identical images — CYRIUS_KERNEL_BASE is not reaching the probe"
for SN in .data .rodata; do
    set -- $(sect "$WORK/kb0x100000.bin" "$SN"); O1=$2; Z1=$3
    set -- $(sect "$WORK/kb0x200000.bin" "$SN"); O2=$2; Z2=$3
    [ "$Z1" = "$Z2" ] || fail "row 9: $SN is $Z1 B at one base and $Z2 B at the other"
    H1=$(od -An -tx1 -v -j $((0x$O1)) -N $((0x$Z1)) "$WORK/kb0x100000.bin" | tr -d ' \n')
    H2=$(od -An -tx1 -v -j $((0x$O2)) -N $((0x$Z2)) "$WORK/kb0x200000.bin" | tr -d ' \n')
    [ "$H1" = "$H2" ] || fail "row 9: $SN differs between load bases 0x100000 and 0x200000 — a data word holds an address, which the compaction does not move"
done

# 10. 6.7.14 — the bucket crossing itself, run. 10,500 dead fns put the code past 0x600000, so the
#     plain build's data lands at 0x800000; compacted, the code is a few hundred bytes and a
#     re-derived data base would be 0x600000 while the code addresses 0x8000xx. The frozen base
#     keeps the RW segment at 0x800000 and the program runs. (6.7.20: 9,000 until the constant-operand
#     fold shrank each dead fn and left their plain code under 2 MB — the row's own anti-vacuous
#     check named it.)
awk 'BEGIN { for (i = 0; i < 10500; i++) printf "fn dead%d(x): i64 { var a = x * %d; var b = a + 7; var c = b * b; var d = c - a; var e = d * 3 + b; var f = e - c + a; var g = f * f - e; var h = g + d - c; return h - a + %d; }\n", i, i + 3, i * 1000 + 7;
             print "var G = 40;"; print "var H = 2;";
             print "fn main(): i64 { syscall(1, 1, \"data-ok\\n\", 8); G = G + H; return G; }";
             print "var rc = main();"; print "syscall(60, rc);" }' > "$WORK/x.cyr"
"$CC" < "$WORK/x.cyr" > "$WORK/x0.bin" 2> /dev/null || fail "row 10: the plain build failed"
CYRIUS_DCE=1 "$CC" < "$WORK/x.cyr" > "$WORK/x1.bin" 2> "$WORK/x1.err" || fail "row 10: the DCE build failed"
if grep -q 'compaction declined' "$WORK/x1.err"; then fail "row 10: 10,500 dead fns decline compaction: $(cat "$WORK/x1.err")"; fi
grep -q 'dead code eliminated' "$WORK/x1.err" || fail "row 10: 10,500 dead fns do not compact: $(cat "$WORK/x1.err")"
X0=$(readelf -lW "$WORK/x0.bin" 2>/dev/null | awk '/LOAD/ && /RW/ {print $3}')
X1=$(readelf -lW "$WORK/x1.bin" 2>/dev/null | awk '/LOAD/ && /RW/ {print $3}')
XC=$(readelf -lW "$WORK/x1.bin" 2>/dev/null | awk '/LOAD/ && /R E/ {print $5}')
[ "$X0" = 0x0000000000800000 ] || fail "row 10: the plain build's data is at $X0, not 0x800000 — the probe no longer crosses a 2 MB bucket"
[ $((XC)) -lt 1048576 ] || fail "row 10: the compacted code is $XC B — it no longer falls below the bucket"
[ "$X1" = "$X0" ] || fail "row 10: the compacted build's data moved $X0 -> $X1"
chmod +x "$WORK/x1.bin"
XRC=0
"$WORK/x1.bin" > "$WORK/x1.out" || XRC=$?
[ "$XRC" = 42 ] && [ "$(cat "$WORK/x1.out")" = "data-ok" ] \
    || fail "row 10: the compacted 10,500-dead-fn binary exits $XRC with output '$(cat "$WORK/x1.out")' (want 42, 'data-ok')"

echo "PASS: dce_data_vaddr_frozen ($NB backends record+consume in order; DCE build runs, RW vaddr $VD stable; CYRIUS_WX=0 and kernel; compact and move their data with the code: 16-aligned, padded, no data -> data address; 10,500 dead fns compact across a 2 MB bucket and run)"
