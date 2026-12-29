#!/bin/sh
# dce_every_layout_compacts.sh — CYRIUS_DCE=1 takes the dead code OUT of every image a compiler here writes, and what
# is left is the program as if the dead code had never been in it.
#
# WHY. 6.5.72 took dead code out of x86_64 images and left a PE's sections, import addresses and relocations where the
# longer code had put them: every import resolved to 0 and the first call faulted, 0xC0000005, before main. An Intel
# Mach-O broke for its data. 6.6.1 - 6.8.5 declined both, with --pie and `shared;`, and filled the dead bodies with
# nops. Since 6.8.6 the image is laid out once more after the code has moved, and every address is written again from
# the fixup table (x86/fixup.cyr _fx_relay). A table that is forgotten is a program that dies in the loader, so the
# rows compare whole images.
#
# Rows, for each x86_64 layout (W^X, CYRIUS_WX=0, --pie, --pie with CYRIUS_WX=0, Mach-O, Mach-O --pie, PE, PE with a
# #pe_import, UEFI, `shared;`, `kernel;` as ELF32, as ELF64, with --pie and as PE, an agnos ELF with and without --pie):
#   twin      tests/fixtures/dce_twin/twin.cyr with dead code in front, between and behind, compiled with the flag, is
#             byte for byte the program without the dead code; the note says "eliminated" and no "declined"
#   syms      CYRIUS_SYMS names the same fns at the same addresses in the two
#   hint      without the flag the note offers to eliminate
#   runs      the twin's output and exit code, with the flag and without (the four ELF layouts here, a PE under wine, and
#             `shared;`, whose initializer runs the whole twin when a host opens it; a kernel is
#             dce_kernel_compaction_boots.sh's, a Mach-O dce_x86_macho_compaction.sh's)
#   kept      a dead fn that stays, for the length decoder does not know one of its instructions, has a trap where it
#             called a fn that went and 0 where it took its address, on ELF, --pie and PE
#   nothing   a dead fn that stays alone: "0 bytes eliminated", no decline, and no word of a fill
#   ir3       `shared;` with CYRIUS_IR=3, whose NOPs lie in live fns and stay there: with nothing dead the flag changes no byte
# and once: cliff (4,097 dead fns go like 4,096), words (aarch64 ELF, its --pie and WX=0, arm64 Mach-O, riscv64 ELF),
#   tool (cyrfmt.exe: under 70,000 bytes, and it formats as the ELF one), itself (cycc.exe without its dead code
#   compiles itself, to itself, under wine).
#
# mutant: layout_left src/backend/x86/fixup.cyr _fx_relay "_pe_layout(S); _pe_reloc_layout(S);" => "_pe_reloc_layout(S);" -> "twin: PE"
# mutant: addresses_left src/backend/x86/fixup.cyr _fx_relay "if (_had_error == 0) { _fx_patch(S, entry, dbase, pfx, kmode); }" => "" -> "twin: PE"
# mutant: data_left src/backend/x86/fixup.cyr _fx_relay "if (_wx_active(S) == 0) { dbase = entry + GCP(S); }" => "" -> "twin: x86_64 Mach-O"
# mutant: init_left src/common/ir.cyr wp_compact "if (L64(S + 0x18FCA0) == 2) { var io" => "if (L64(S + 0x18FCA0) == 99) { var io" -> "twin: shared;"
# mutant: seam_runs_kept src/common/ir.cyr wp_compact "> 1) { _wpnr_n = 0; return 0; }" => "> 1) { return 0; }" -> "ir3: shared;"
# mutant: gone_named src/backend/x86/fixup.cyr _fx_fn_is_zero "if (_dce_is_gone(idx) == 1) { return 1; }" => "" -> "kept: PE"
# mutant: gone_called src/backend/x86/fixup.cyr _fx_patch "_fx_patch_call(coff, _dce_fn_at(idx));" => "_fx_patch_call(coff, L64(_fnt_offsets + idx * 8));" -> "kept: PE"
# mutant: gone_uncounted src/backend/common/runtime.cyr _dce_dead_count "if (_dce_had_body(fi) == 1) {" => "if (L64(_fnt_offsets + fi * 8) >= 0) {" -> "cliff: 4096"
# mutant: map_left src/backend/x86/fixup.cyr _fx_dce_after "    _emit_sym_dump(S, sym_base, rmb);\n" => "" -> "syms: PE"
# mutant: pe_declines src/backend/common/runtime.cyr _dce_compact_why "    return _wp_registry_why();" => "    if (_emit_fmt(S) == 3) { return \"it waits\"; }\n    return _wp_registry_why();" -> "twin: PE"
# CHANGELOG [6.8.6]
#
# Exit 77 = no wine: the PE's `runs`, `tool` and `itself` are named; every other row is green then.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=dce_every_layout_compacts
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_ELF64_KERNEL CYRIUS_IR CYRIUS_MACHO CYRIUS_MACHO_ARM \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wp"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
export WINEPREFIX="$WP" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
size() { wc -c < "$1" | tr -d ' '; }
gone() { sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated.*$/\1/p' "$1"; }
WINE=1; drv_runs main_win || { WINE=0; echo "  SKIP: runs, tool and itself of a PE: $DRV_WHY"; }

# source <out> <dead: 1 | 0> <shape>: the twin as this layout wants it
source_of() {
    {
        case $3 in shared) echo 'shared;' ;; kernel) echo 'kernel;' ;; esac
        [ "$2" = 0 ] || echo '#define DEAD'
        case $3 in kernel | quiet) echo '#define QUIET' ;; esac
        cat tests/fixtures/dce_twin/twin.cyr
        [ "$3" != import ] || echo '#pe_import("user32.dll", "MessageBeep")'
        case $3 in kernel) echo 'main();' ;; *) echo 'var e = main();' ;; esac
        case $3 in kernel | quiet) ;; *) echo 'syscall(60, e);' ;; esac
    } > "$1"
}
# layout <name> <shape> <environment>...
layout() {
    n=$1; k=$2; shift 2
    source_of "$T/w.cyr" 1 "$k"; source_of "$T/p.cyr" 0 "$k"
    # the DLL names a #pe_import leaves in the string pool go with the flag alone, so both have it there
    pf=0; [ "$k" != import ] || pf=1
    for x in "w 1 w" "p $pf p" "o 0 w"; do
        # shellcheck disable=SC2086 # three words
        set -- $x "$@"; o=$1; d=$2; s=$3; shift 3
        rc=0; env "$@" CYRIUS_DCE="$d" CYRIUS_SYMS="$T/$o.syms" "$CC" < "$T/$s.cyr" > "$T/$o" 2> "$T/$o.err" || rc=$?
        [ "$rc" = 0 ] && [ -s "$T/$o" ] || { bad "twin: $n: the $o image does not build (rc $rc): $(grep -m1 '^error' "$T/$o.err")"; return; }
    done
    g=$(gone "$T/w.err")
    if [ -z "$g" ] || grep -q declined "$T/w.err"; then bad "twin: $n: no dead code went: $(grep '^note' "$T/w.err" | head -1)"
    elif ! cmp -s "$T/w" "$T/p"; then bad "twin: $n: with its $g bytes of dead code taken out the image is not the one without them: $(cmp "$T/w" "$T/p" 2>&1 | head -1), $(size "$T/w") and $(size "$T/p") bytes"
    else ok "twin: $n: $g bytes went, $(size "$T/o") -> $(size "$T/w"), and it is the image without them"; fi
    if [ -s "$T/w.syms" ] && cmp -s "$T/w.syms" "$T/p.syms"; then ok "syms: $n"; else bad "syms: $n: CYRIUS_SYMS names other fns or addresses: $(diff "$T/w.syms" "$T/p.syms" | head -3 | tr '\n' ' ')"; fi
    if grep -q '^note: 4 unreachable fns ([0-9]* bytes — set CYRIUS_DCE=1 to eliminate, CYRIUS_DCE_VERBOSE=1 to list)$' "$T/o.err"; then ok "hint: $n"
    else bad "hint: $n: $(grep '^note' "$T/o.err" | head -1)"; fi
}
# the program that opens a `shared;` image: 90 and up is its own failure, 80 an initializer that came back
cat > "$T/host.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/mmap.cyr"
include "lib/dynlib.cyr"
include "lib/args.cyr"
fn opens(): i64 {
    alloc_init();
    args_init();
    if (dynlib_bootstrap_cpu_features() != 0) { return 90; }
    var h = dynlib_open(argv(1));
    if (h == 0) { return 91; }
    if (dynlib_init(h) != 0) { return 92; }
    return 80;
}
syscall(60, opens());
EOF
HOST=1; "$CC" < "$T/host.cyr" > "$T/host" 2> "$T/host.err" && [ -s "$T/host" ] && chmod +x "$T/host" || { HOST=0; bad "runs: shared;: the program that opens it does not build: $(grep -m1 '^error' "$T/host.err")"; }
# runs <name> <driver | opened>: the images layout() left
runs() {
    for x in w o; do
        rc=0
        if [ "$2" = opened ]; then "$T/host" "$T/$x" > "$T/$x.out" 2> /dev/null || rc=$?
        else drv_run "$2" "$T" "$T/$x" > "$T/$x.out" 2> /dev/null || rc=$?; fi
        if [ "$rc" = 70 ] && [ "$(tr -d '\r' < "$T/$x.out")" = "live text" ]; then ok "runs: $1 ($x)"
        else bad "runs: $1 ($x: $([ $x = w ] && echo with || echo without) the flag): exit $rc, '$(head -c 80 "$T/$x.out" | tr -d '\0')'"; fi
    done
}
layout "x86_64 ELF" plain CYRIUS_WX=1; runs "x86_64 ELF" main
layout "x86_64 ELF, CYRIUS_WX=0" plain CYRIUS_WX=0; runs "x86_64 ELF, CYRIUS_WX=0" main
layout "x86_64 ELF, --pie" plain CYRIUS_PIE=1; runs "x86_64 ELF, --pie" main
layout "x86_64 ELF, --pie, CYRIUS_WX=0" plain CYRIUS_PIE=1 CYRIUS_WX=0; runs "x86_64 ELF, --pie, CYRIUS_WX=0" main
layout "x86_64 Mach-O" plain CYRIUS_MACHO=1
layout "x86_64 Mach-O, --pie" plain CYRIUS_MACHO=1 CYRIUS_PIE=1
layout "shared;" shared CYRIUS_WX=1; [ $HOST = 0 ] || runs "shared;" opened
layout "kernel; ELF32" kernel CYRIUS_WX=1
layout "kernel; ELF64" kernel CYRIUS_ELF64_KERNEL=1
layout "kernel; --pie" kernel CYRIUS_PIE=1
layout "kernel; PE" kernel CYRIUS_TARGET_WIN=1
layout "UEFI" quiet CYRIUS_TARGET_EFI=1
layout "agnos ELF" plain CYRIUS_TARGET_AGNOS=1
layout "agnos ELF, --pie" plain CYRIUS_TARGET_AGNOS=1 CYRIUS_PIE=1
layout "PE with a #pe_import" import CYRIUS_TARGET_WIN=1; [ $WINE = 0 ] || runs "PE with a #pe_import" main_win
layout "PE" plain CYRIUS_TARGET_WIN=1; [ $WINE = 0 ] || runs "PE" main_win

# ── kept, nothing ────────────────────────────────────────────────────────────────────────────────
cat > "$T/kept.cyr" <<'EOF'
fn before(x): i64 { return x + 11; }
fn gone(x): i64 { return x + 7; }
fn keeper(x): i64 { asm { 0x06; } var a = &gone; return a + gone(x) + after(1); }
fn after(x): i64 { return x - 9; }
fn main(): i64 { return 7; }
var e = main();
syscall(60, e);
EOF
printf 'fn dead(): i64 {\n    asm { 0x06; }\n    return 0;\n}\nfn main(): i64 { return 7; }\nvar e = main();\nsyscall(60, e);\n' > "$T/nothing.cyr"
bytes() { od -An -v -tx1 "$1" | tr -d ' \n' | sed "s/$2/\n&/g" | grep -c "^$2" || true; }   # bytes <file> <hex>: how often
for t in "x86_64 ELF|CYRIUS_WX=1|48b80000000000000000" "x86_64 ELF, --pie|CYRIUS_PIE=1|48c7c000000000" "PE|CYRIUS_TARGET_WIN=1|48b80000000000000000"; do
    n=${t%%|*}; r=${t#*|}; e=${r%%|*}; z=${r#*|}
    rc=0; env "$e" CYRIUS_DCE=1 "$CC" < "$T/kept.cyr" > "$T/k" 2> "$T/k.err" || rc=$?
    a=$(bytes "$T/k" "$z"); u=$(bytes "$T/k" 0f0b0f0b90)
    if [ "$rc" = 0 ] && [ -n "$(gone "$T/k.err")" ] && [ "$a" = 1 ] && [ "$u" = 2 ]; then ok "kept: $n: two traps and one 0"
    else bad "kept: $n (rc $rc, $(gone "$T/k.err") bytes went): $u traps for 2 calls of fns that went, $a times 0 for 1 address"; fi
    rc=0; env "$e" CYRIUS_DCE=1 "$CC" < "$T/nothing.cyr" > "$T/k" 2> "$T/k.err" || rc=$?
    if [ "$rc" = 0 ] && grep -q '^note: 1 unreachable fns (0 bytes eliminated; CYRIUS_DCE_VERBOSE=1 to list)$' "$T/k.err" && [ "$(grep -c '^note' "$T/k.err")" = 1 ]; then ok "nothing: $n"
    else bad "nothing: $n (rc $rc): $(grep '^note' "$T/k.err")"; fi
done

# ── ir3 ──────────────────────────────────────────────────────────────────────────────────────────
# `t = 9;` is a dead store, so its place holds NOPs: the `else` arm ends there, and the first arm jumps to its first byte.
# Without an `else` it is the jcc that does.
for x in jmp jcc; do
    a='{ i = x + 1; } else { i = x * 5; }'; [ $x = jmp ] || a='{ i = x + 1; }'
    printf 'shared;\nfn f(x): i64 {\n    var t = 0;\n    var i = 0;\n    if (x > 3) %s\n    t = 9;\n    t = i * 4;\n    return t;\n}\n' "$a" > "$T/i.cyr"
    "$CC" < "$T/i.cyr" > "$T/i0" 2> /dev/null || true; CYRIUS_IR=3 "$CC" < "$T/i.cyr" > "$T/i1" 2> /dev/null || true
    rc=0; CYRIUS_IR=3 CYRIUS_DCE=1 "$CC" < "$T/i.cyr" > "$T/i2" 2> "$T/i.err" || rc=$?
    if [ "$rc" = 0 ] && [ -s "$T/i2" ] && ! cmp -s "$T/i0" "$T/i1" && cmp -s "$T/i1" "$T/i2"; then ok "ir3: shared;, a $x to a NOP of a live fn"
    else bad "ir3: shared;, a $x to a NOP of a live fn: rc $rc, $(size "$T/i1") bytes without the flag, $(size "$T/i2") with it: $(grep -v '^ir:' "$T/i.err" | head -1)"; fi
done

# ── cliff ────────────────────────────────────────────────────────────────────────────────────────
for k in 4096 4097; do
    awk -v n="$k" 'BEGIN { for (i = 0; i < n; i++) printf "fn d%d(): i64 { return %d; }\n", i, i; print "fn main(): i64 { return 7; }"; print "var e = main();" }' > "$T/c.cyr"
    rc=0; CYRIUS_DCE=1 "$CC" < "$T/c.cyr" > "$T/c" 2> "$T/c.err" || rc=$?
    if [ "$rc" = 0 ] && [ -n "$(gone "$T/c.err")" ] && grep -q "[( ]$k unreachable fns" "$T/c.err" && [ "$(size "$T/c")" -lt 8192 ]; then ok "cliff: $k dead fns, $(size "$T/c") bytes"
    else bad "cliff: $k dead fns: rc $rc, $(size "$T/c") bytes, $(grep '^note' "$T/c.err" | head -1)"; fi
done

# ── words: the backends with a pass of their own (their gate is dce_word_compaction.sh) ──────────
printf 'fn dead_a(x): i64 { return x + 1; }\nfn dead_b(x): i64 { return x * 2; }\nfn main(): i64 { return 7; }\nvar e = main();\n' > "$T/s.cyr"
words() {   # words <name> <driver> <environment>
    drv_cc "$2" "$T" || { bad "words: $1: $DRV_WHY"; return; }
    for d in 0 1; do env "$3" CYRIUS_DCE=$d CYRIUS_SYMS="$T/s$d.syms" "$T/$2" < "$T/s.cyr" > "$T/s$d" 2> "$T/s$d.err" || { bad "words: $1 does not build"; return; }; done
    m0=$(sed -n 's/ main$//p' "$T/s0.syms"); m1=$(sed -n 's/ main$//p' "$T/s1.syms")
    if [ -n "$(gone "$T/s1.err")" ] && [ -n "$m1" ] && [ $((0x$m1)) -lt $((0x$m0)) ] && grep -q 'set CYRIUS_DCE=1 to eliminate,' "$T/s0.err"; then ok "words: $1"
    else bad "words: $1: main at '$m0' and at '$m1': $(grep '^note' "$T/s1.err" | head -1)"; fi
}
words "aarch64 ELF" main_aarch64 CYRIUS_WX=1
words "aarch64 ELF, --pie" main_aarch64 CYRIUS_PIE=1
words "aarch64 ELF, CYRIUS_WX=0" main_aarch64 CYRIUS_WX=0
words "arm64 Mach-O" main_aarch64 CYRIUS_MACHO_ARM=1
words "riscv64 ELF" main_riscv64 CYRIUS_WX=1

# ── tool, itself ─────────────────────────────────────────────────────────────────────────────────
if [ $WINE = 1 ]; then
    CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1 "$CC" < programs/cyrfmt.cyr > "$T/fmt.exe" 2> /dev/null; "$CC" < programs/cyrfmt.cyr > "$T/fmt" 2> /dev/null; chmod +x "$T/fmt"
    "$T/fmt" src/common/ir.cyr > "$T/f.elf" 2> /dev/null; rc=0; drv_run main_win "$T" "$T/fmt.exe" src/common/ir.cyr > "$T/f.pe" 2> /dev/null || rc=$?
    if [ "$rc" = 0 ] && [ -s "$T/f.pe" ] && cmp -s "$T/f.pe" "$T/f.elf" && [ "$(size "$T/fmt.exe")" -lt 70000 ]; then ok "tool: cyrfmt.exe, $(size "$T/fmt.exe") bytes, formats as the ELF one"
    else bad "tool: cyrfmt.exe, $(size "$T/fmt.exe") bytes (want under 70,000), exit $rc, wrote $(size "$T/f.pe") bytes and the ELF one $(size "$T/f.elf")"; fi
    rc=0; CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1 "$CC" < src/main_win.cyr > "$T/cc.exe" 2> "$T/cc.err" || rc=$?
    CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$T/cc0.exe" 2> /dev/null
    CYRIUS_DCE=1 drv_run main_win "$T" "$T/cc.exe" < src/main_win.cyr > "$T/cc2" 2> /dev/null || rc=$?
    if [ "$rc" = 0 ] && [ -s "$T/cc2" ] && cmp -s "$T/cc2" "$T/cc.exe" && [ "$(size "$T/cc.exe")" -lt "$(size "$T/cc0.exe")" ]; then ok "itself: cycc.exe, $(size "$T/cc0.exe") -> $(size "$T/cc.exe") bytes, writes itself"
    else bad "itself: cycc.exe, $(size "$T/cc0.exe") -> $(size "$T/cc.exe") bytes, exit $rc, wrote $(size "$T/cc2") bytes: $(grep '^note' "$T/cc.err" | head -1)"; fi
fi

[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; }
if [ $WINE = 0 ]; then echo "SKIP: $G: $GATE_ROWS rows green; no wine for the PE's runs, tool and itself"; exit 77; fi
echo "PASS: $G ($GATE_ROWS rows)"
