#!/bin/sh
# pp_operand_not_a_name_warns.sh — 6.7.22 (issues/archived/2026-12-07-cli-define-name-equals-value-is-silent.md, its 2026-12-09 section).
#
# A DIRECTIVE'S OPERAND THAT IS NOT WHAT THE DIRECTIVE READS IS A WARNING, AND COMPILES AS IT DID. A name runs to the next
# blank, so `#ifdef AA;` looked up `AA;`, `#if LEVEL==2` the name `LEVEL==2` and `#define AA=3` defined `AA=3`; `== 0x10` read 0;
# `&& B == 2` and `% 2 == 1` were not read. Through 6.7.21 each took the wrong arm, rc 0, empty stderr.
#
# ROWS: W every directive, main source and included file: the warning exactly, at its file:line:col, and the exit the old
# compiler gave (the number in the row, read off 6.7.21) · Q what must stay silent · C through `cyrius build`: a [build]
# module's line is named by the module, and a -D the CLI has judged is not warned a second time · F the forks.
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/frontend/pp_operand_not_a_name_warns.sh`):
# mutant: opener_unchecked src/frontend/lex/pp/pass.cyr _pp_cond_open "_pp_operand(S, base, dip, at, k);" => "" -> "W main ifdef_semi"
# mutant: elif_unchecked src/frontend/lex/pp/pass.cyr _pp_cond_else "_pp_operand(S, base, dip, dip + 6, 5);" => "" -> "W main elif_tight"
# mutant: define_unchecked src/frontend/lex/pp/pass.cyr PP_PASS "_pp_operand(S, S + _SRCB, dip, dip + 8, 8);" => "" -> "W main define_semi"
# mutant: define_inc_unchecked src/frontend/lex/pp/macro.cyr PP_DEFINE_INCLUDED "_pp_operand(S, src_base, dip, dip + 8, 8);" => "" -> "W included define_semi"
# mutant: number_unchecked src/frontend/lex/pp/macro.cyr _pp_operand_num "if (ok == 1) {" => "if (ok < 2) {" -> "W main if_hex"
# mutant: rest_unchecked src/frontend/lex/pp/macro.cyr _pp_testop "if (c == 38) { return 1; }" => "" -> "W main if_and"
# mutant: arith_unchecked src/frontend/lex/pp/macro.cyr _pp_testop "if (c == 37) { return 1; }" => "" -> "W main if_mod"
# mutant: minus_unchecked src/frontend/lex/pp/macro.cyr _pp_testop "if (c == 45) { return _pp_arith(base, PP_SEP(base, at + 1)); }" => "" -> "W main if_sub"
# mutant: minus_always src/frontend/lex/pp/macro.cyr _pp_testop "if (c == 45) { return _pp_arith(base, PP_SEP(base, at + 1)); }" => "if (c == 45) { return 1; }" -> "Q main minus_note"
# mutant: name_term_unread src/frontend/lex/pp/macro.cyr _pp_arith "if (_pp_iscmp(base, at) == 1) { return 1; }" => "" -> "W main if_sub_name"
# mutant: macro_refused src/frontend/lex/pp/macro.cyr _pp_operand_name "if (k == 8) { if (load8(p + i) == 40) { return 1; } }" => "" -> "Q main define_macro"
# mutant: if_zero_warned src/frontend/lex/pp/macro.cyr _pp_operand_name "if (n == 1) { if (load8(p) == 48) { if (k == 3) { return 1; } if (k == 5) { return 1; } } }" => "" -> "Q main if_zero"
# mutant: cli_warned_twice src/frontend/lex/pp/macro.cyr _pp_cbt_line "if (pos >= _bnd_entry_start(base, GBL(S))) { return 0; }" => "if (pos >= 0) { return 0; }" -> "C2"
# mutant: riscv64_no_plat src/frontend/lex/pp/macro.cyr _pp_plat_word "if (k == 2) { return \"riscv64\"; }" => "" -> "F rv64 platform"
# mutant: riscv64_everywhere src/frontend/lex/pp/macro.cyr _pp_plat_sym "return \"CYRIUS_ARCH_RISCV64\"" => "return \"CYRIUS_TARGET_LINUX\"" -> "Q main ifplat_other"
# mutant: riscv64_not_defined src/main_riscv64.cyr - "PP_PREDEFINE(S, \"CYRIUS_ARCH_RISCV64\");" => "" -> "F rv64 platform"
# mutant: module_silent src/frontend/lex/pp/macro.cyr _pp_cbt_line "if (_pms_mod >= 0) { return 0; }" => "" -> "C1"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: pp_operand_not_a_name_warns: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pp_operand_not_a_name_warns: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
unset CYRIUS_DEFINES CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON CYRIUS_DCE 2>/dev/null || true
mkdir -p "$D/w"

# build <compiler>: $D/w/m.cyr; sets rc, got (its exit, `-` with no binary) and diag (stderr but the notes)
build() {
    rc=0; got=-
    ( cd "$D/w" && "$1" < m.cyr > m.bin 2> m.err ) || rc=$?
    if [ "$rc" -eq 0 ] && [ -s "$D/w/m.bin" ]; then chmod +x "$D/w/m.bin"; got=0; "$D/w/m.bin" > /dev/null 2>&1 || got=$?; fi
    diag=$(grep -v '^note' "$D/w/m.err" || true)
}
# row <W|Q> <name> <source> <exit> [<line:col: message>]: the source as the entry, then as a file the entry includes
row() {
    printf "$3" > "$D/w/m.cyr"
    want=${5:+"warning:<source>:$5"}
    build "$CC"
    if [ "$rc/$got" = "0/$4" ] && [ "$diag" = "$want" ]; then ok "$1 main $2"
    else bad "$1 main $2: rc $rc exit $got (want 0 / $4), stderr [$diag], want [$want]"; fi
    [ "${6:-}" = main-only ] && return 0
    printf "$3" > "$D/w/inc.cyr"
    printf 'include "inc.cyr"\n' > "$D/w/m.cyr"
    want=${5:+"warning:inc.cyr:$5"}
    build "$CC"
    if [ "$rc/$got" = "0/$4" ] && [ "$diag" = "$want" ]; then ok "$1 included $2"
    else bad "$1 included $2: rc $rc exit $got (want 0 / $4), stderr [$diag], want [$want]"; fi
}
E='syscall(60, 3);\n#endif\nsyscall(60, 4);\n'
P='syscall(60, 3);\n#endplat\nsyscall(60, 4);\n'
NM=': a name runs to the next blank, and this is no identifier'
DG=': it compares with decimal digits only'

row W define_semi  '#define AA;\nsyscall(60, 4);\n' 4 "1:9: #define reads the name 'AA;'$NM"
row W define_eq    '#define AA=3\nsyscall(60, 4);\n' 4 "1:9: #define reads the name 'AA=3'$NM"
row W define_ctrl  '#define A\001B\nsyscall(60, 4);\n' 4 "1:9: #define reads the name 'A\\x01B'$NM"
row W define_bare  '#define \nsyscall(60, 4);\n' 4 '1:9: #define has no name'
row W ifdef_semi   "#define AA\n#ifdef AA;\n$E" 4 "2:8: #ifdef reads the name 'AA;'$NM"
row W ifdef_hash   "#define AA\n#ifdef AA#x\n$E" 4 "2:8: #ifdef reads the name 'AA#x'$NM"
row W ifdef_bare   "#ifdef \n$E" 4 '1:8: #ifdef has no name'
row W ifndef_semi  "#define AA\n#ifndef AA;\n$E" 3 "2:9: #ifndef reads the name 'AA;'$NM"
row W ifplat_semi  "#ifplat x86;\n$P" 4 "1:9: #ifplat reads the name 'x86;'$NM"
row W if_tight     "#define L 2\n#if L==2\n$E" 4 "2:5: #if reads the name 'L==2'$NM"
row W if_one       "#if 1\n$E" 4 "1:5: #if reads the name '1'$NM"
row W if_defined   "#define L 2\n#if defined(L)\n$E" 4 "2:5: #if reads the name 'defined(L)'$NM"
row W elif_tight   '#define L 2\n#if L == 1\nsyscall(60, 3);\n#elif L==2\nsyscall(60, 5);\n#endif\nsyscall(60, 4);\n' 4 "4:7: #elif reads the name 'L==2'$NM"
row W if_hex       "#define L 16\n#if L == 0x10\n$E" 4 "2:10: #if reads '0x10' as the number 0$DG"
row W if_name      "#define L 2\n#define M 2\n#if L == M\n$E" 4 "3:10: #if reads 'M' as the number 0$DG"
row W if_semi      "#define L 2\n#if L == 2;\n$E" 3 "2:10: #if reads '2;' as the number 2$DG"
row W if_nonum     "#define L 2\n#if L == \n$E" 4 '2:10: #if has no number to compare with, and reads 0'
row W if_single    "#define L 2\n#if L = 3\n$E" 3 "2:7: #if reads one test, and not this: '= 3'"
row W if_and       "#define L 2\n#if L == 2 && B == 2\n$E" 3 "2:12: #if reads one test, and not this: '&& B == 2'"
row W ifdef_or     "#define B\n#ifdef A || B\n$E" 4 "2:10: #ifdef reads one test, and not this: '|| B'"
row W if_mod       "#define L 2\n#if L %% 2 == 1\n$E" 3 "2:7: #if reads one test, and not this: '% 2 == 1'"
row W if_mul       "#define L 2\n#if L * 2 == 9\n$E" 3 "2:7: #if reads one test, and not this: '* 2 == 9'"
row W if_add       "#define L 2\n#if L + 1 == 9\n$E" 3 "2:7: #if reads one test, and not this: '+ 1 == 9'"
row W if_xor       "#define L 2\n#if L ^ 2 == 9\n$E" 3 "2:7: #if reads one test, and not this: '^ 2 == 9'"
row W if_sub       "#define L 2\n#if L - 2\n$E" 3 "2:7: #if reads one test, and not this: '- 2'"
row W if_div       "#define L 2\n#if L /2 == 9\n$E" 3 "2:7: #if reads one test, and not this: '/2 == 9'"
row W if_sub_name  "#define L 2\n#define M 1\n#if L - M == 9\n$E" 3 "3:7: #if reads one test, and not this: '- M == 9'"
row W if_sub_chain "#define L 2\n#if L - M %% 2 < 1\n$E" 3 "2:7: #if reads one test, and not this: '- M % 2 < 1'"
row W if_num_sub   "#define L 2\n#if L == 2 - 1\n$E" 3 "2:12: #if reads one test, and not this: '- 1'"

row Q define_macro '#define SQ(x) ((x)*(x))\nsyscall(60, SQ(2));\n' 4 '' main-only
row Q define_text  '#define AA some text\n#ifdef AA\nsyscall(60, 3);\n#endif\nsyscall(60, 4);\n' 3
row Q indented     '    #define AA\t1\n    #ifdef\tAA\t# a note\nsyscall(60, 3);\n#endif\nsyscall(60, 4);\n' 3
row Q crlf         '#define AA 1\r\n#ifdef AA\r\n#if AA == 1\r\nsyscall(60, 3);\r\n#endif\r\n#endif\r\nsyscall(60, 4);\r\n' 3
row Q if_zero      "#if 0\n$E" 4
row Q if_half      "#define L 2\n#if L ==2\n$E" 3
row Q if_comment   "#define L 2\n#if L == 2# a note\n$E" 3
row Q slash_note   "#define L 2\n#if L // a note\n$E" 3
row Q minus_note   "#define L 2\n#if L - a note\n$E" 3
row Q dash_note    "#define L 2\n#if L -- note\n$E" 3
row Q number_note  "#define L 2\n#if L == 2 // note\n$E" 3
row Q bits_note    "#define L 2\n#ifdef L - 64-bit only\n$E" 3
row Q angle_note   "#define L 2\n#ifdef L - see <name>\n$E" 3
row Q ifplat_other "#ifplat riscv64\n$P" 4
row Q ifplat_none  "#ifplat loongarch64\n$P" 4
row Q skipped      '#ifdef NOPE\n#ifdef AA;\n#endif\n#define B;\n#if 1\n#endif\n#endif\nsyscall(60, 4);\n' 4
row Q elif_unread  '#define L 1\n#if L == 1\nsyscall(60, 3);\n#elif L==2\n#endif\nsyscall(60, 4);\n' 3

# C: through `cyrius build`
mkdir -p "$D/home/bin" "$D/p/src"
if "$CC" < cbt/cyrius.cyr > "$D/home/bin/cyrius" 2> "$D/cbt.err" && [ -s "$D/home/bin/cyrius" ]; then
    chmod +x "$D/home/bin/cyrius"; ln -s "$CC" "$D/home/bin/cycc"
    printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "p"\nmodules = ["src/mod.cyr"]\n' > "$D/p/cyrius.cyml"
    printf 'var _m = 0;\n#define MM;\n' > "$D/p/src/mod.cyr"
    printf '#ifdef AA=3\nsyscall(60, 3);\n#endif\nsyscall(60, 4);\n' > "$D/p/src/main.cyr"
    rc=0; ( cd "$D/p" && CYRIUS_HOME="$D/home" CYRIUS_RESOLVED=1 "$D/home/bin/cyrius" build -D AA=3 ) > "$D/c.out" 2>&1 || rc=$?
    got=0; "$D/p/p" || got=$?
    if [ "$rc/$got" = 0/3 ] && grep -qF "warning:src/mod.cyr:2:9: #define reads the name 'MM;'" "$D/c.out"; then ok "C1 a [build] module's line is named by the module"
    else bad "C1 a [build] module's line is named by the module: rc $rc exit $got, $(grep -F 'MM;' "$D/c.out" | head -1)"; fi
    n=$(grep -cE "^warn: -D: 'AA=3'" "$D/c.out" || true); k=$(grep -c 'warning:<source>:.*#define' "$D/c.out" || true)
    if [ "$n/$k" = 1/0 ] && grep -qF "warning:<source>:1:8: #ifdef reads the name 'AA=3'" "$D/c.out"; then ok "C2 -D AA=3 is warned once, by the CLI; the entry's own line keeps its number"
    else bad "C2 -D AA=3 is warned once, by the CLI: $n CLI warnings, $k from the compiler; $(grep -F 'AA=3' "$D/c.out" | tr '\n' '|')"; fi
else
    bad "C cbt/cyrius.cyr does not build: $(head -1 "$D/cbt.err")"
fi

# F: the forks share the preprocessor
printf '#define AA\n#ifdef AA;\nsyscall(60, 3);\n#endif\nsyscall(60, 4);\n' > "$D/w/m.cyr"
mkdir "$D/cc"
for d in $(drivers here=direct driver!=main); do
    nm=$(drv "$d" label)
    drv_cc "$d" "$D/cc" || { bad "F $nm: $DRV_WHY"; continue; }
    rc=0; ( cd "$D/w" && "$D/cc/$d" < m.cyr > f.bin 2> f.err ) || rc=$?
    diag=$(grep '^warning:' "$D/w/f.err" || true)
    if [ "$rc" -eq 0 ] && [ -s "$D/w/f.bin" ] && [ "$diag" = "warning:<source>:2:8: #ifdef reads the name 'AA;'$NM" ]; then ok "F $nm warns and compiles"
    else bad "F $nm warns and compiles: rc $rc [$diag]"; fi
done

# and each defines its own architecture's symbol, no other: `#ifplat <plat>` is taken there and nowhere else (cx, a
# bytecode, defines none). The region names an undeclared name, so what was taken is what the compile refuses.
for p in x86 aarch64 riscv64; do
    s=CYRIUS_ARCH_$(echo "$p" | tr a-z A-Z)
    printf '#ifplat %s\nvar p_%s = plat_%s;\n#endplat\n#ifdef %s\nvar s_%s = sym_%s;\n#endif\n' "$p" "$p" "$p" "$s" "$p" "$p"
done > "$D/w/plat.cyr"
for d in $(drivers here=direct); do
    nm=$(drv "$d" label); be=$(drv "$d" backend)
    drv_cc "$d" "$D/cc" || { bad "F $nm: $DRV_WHY"; continue; }
    want="plat_$be sym_$be "; say="$be alone"
    if [ "$be" = cx ]; then want=""; say="none of the three"; fi
    ( cd "$D/w" && "$D/cc/$d" < plat.cyr > f.bin 2> f.err ) || true   # judged by what it names
    took=$(sed -n "s/^error:.*undefined variable '\([a-z0-9_]*\)'.*/\1/p" "$D/w/f.err" | tr '\n' ' ')
    if [ "$took" = "$want" ]; then ok "F $nm takes #ifplat, and its symbol's #ifdef: $say"
    else bad "F $nm platform: took [$took], want [$want]"; fi
done

[ "$GATE_ROWS" -ge 102 ] || [ "$GATE_FAILS" -gt 0 ] || bad "floor: only $GATE_ROWS rows ran (want 102)"
if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: pp_operand_not_a_name_warns: $GATE_FAILS row(s) failed, $GATE_ROWS passed"; exit 1; fi
echo "PASS: pp_operand_not_a_name_warns: $GATE_ROWS rows (an operand that is no name, a number #if does not read, a second test on the line: warned at its place, compiled as before)"
