#!/bin/sh
# raw_syscall_native_exempt_and_kill_arity.sh — 6.6.12 (B05, item Q2). Two raw-syscall
# diagnostics that were wrong in opposite directions.
#
# AXIS 1 — a CORRECT native aarch64 number is not flagged. The ELF-aarch64 raw-literal warning
#   (v6.5.51; `_sysx_meant_here`, src/frontend/parse/expr/postfix.cyr) fired on `syscall(8, ..)` /
#   `syscall(291, ..)` INSIDE `#ifdef CYRIUS_ARCH_AARCH64`, where 8 IS getxattr and 291 IS
#   statx — "Use SYS_LSEEK" was the wrong advice. Naming the number through an enum constant
#   still warned (the constant folds to the same literal), so there was no way to say "native"
#   (kriya's k_statx / its getxattr site). The parser runs after the #ifdef is gone, so the
#   preprocessor now marks the regions (`#@a+` / `#@a-`, `_pp_a64_open`,
#   src/frontend/lex/pp/directive.cyr) and the warning skips a call inside one. Native = the defined side
#   of CYRIUS_ARCH_AARCH64 or the undefined side of CYRIUS_ARCH_X86, the frame rule
#   tests/gates/platform/raw_syscall_literals_routed.sh applies to lib/. Rows: `#ifdef`, the
#   enum spelling, `#ifndef CYRIUS_ARCH_X86`, the `#else` of `#ifdef CYRIUS_ARCH_X86`,
#   `#ifplat aarch64`, the `#else` of `#ifplat x86` and of `#ifndef CYRIUS_ARCH_AARCH64` (6.8.1: every platform is
#   a row of pp/macro.cyr's table, and each spelling asks it), a call whose next token lies past its `#endif` (the scan is anchored on
#   the call's own `)`), and a whole INCLUDED file under `#ifdef CYRIUS_ARCH_AARCH64` whose own
#   `#ifdef CYRIUS_ARCH_X86` block closes before the literal (its blocks are expanded by a later
#   preprocessor pass with a fresh depth counter; the markers nest).
# AXIS 2 — ANTI-VACUOUS: the same literals OUTSIDE such a region still warn, each on its own
#   line: after the block, in a neutral `#ifdef CYRIUS_TARGET_LINUX`, after an included file's
#   aarch64 block closes, after a FORGED `#@a+` line in the source (neutralised by
#   PP_NEUT_FMARK), and after a string literal whose text contains one.
#   ⚠ Rows 8 / 291 rely on programs/gen_syscall_xlat.cyr keeping the lseek(8) and
#   epoll_create1(291) `_SYSX_MEANT` rows, i.e. on the aarch64 peer NOT declaring getxattr /
#   statx natively (6.6.12 B09 spells them through the 1000+N alias band). If a later change
#   declares them natively, those rows go away and this axis goes RED — re-pick two numbers
#   from `_SYSX_MEANT`, do not delete the axis.
#   6.8.1, a platform with NO native side: the backend translates x86_64's numbers there (riscv64's rule), so a raw
#   literal warns on both sides of its symbol. The table had only two answers, and either one silenced true warnings:
#   1 on the platform's own side, 0 everywhere else, today's aarch64 builds included. The rows build the compiler from a
#   copy of src/ with one more platform planted in the table's word and symbol rows and none in `_pp_plat_native`;
#   riscv64's own row, which has none, is asked the same.
# AXIS 3 — a 3-arg kill WARNS again off Darwin. 6.6.10 skipped the arity warning for
#   `syscall(62, pid, sig, posix)` (Darwin's kill) with no target check, and this arity table
#   runs on the x86 ELF and Mach-O backends, so a wrong 3-arg kill compiled SILENTLY on
#   x86-Linux from 6.6.10 on (6.6.9 warned). The skip is `_TARGET_MACHO == 1` only now
#   (`_sc_arity_skip`). Rows: x86-Linux warns `syscall arity mismatch` (the Q2b regression
#   row); x86-macOS is silent for the 3-arg form and still warns for a 1-arg one. The PE row
#   is a CONTROL, not a Q2b row: PE never prints the arity warning — its unrouted-number
#   warning names the call, on 6.6.11 as now — so no Q2b mutation can turn it red.
#
# MUTATION LEDGER (6.6.12, measured; the src/ mutations run under the fixed $CC, see below):
#   CYCC = the installed 6.6.11 cycc                                        -> RED 1 (x86-Linux kill)
#   (the 6.6.11 cycc_aarch64 on the axis 1 probe flags all seven rows)
#   `_sysx_meant_here` without its PP_A64_NATIVE_AT check                   -> RED 8 (axis 1 + inc/mixed.cyr:3)
#   `_pp_a64_open` never writing `#@a+`                                     -> RED 7 (axis 1)
#   `_pp_a64_close` writing a bare LF for `#endif`                          -> RED 5 (axis 2: the region
#     never closes, so every literal after the first block is silent)
#   PP_NEUT_FMARK without the `PP_A64_MARK` neutralisation                  -> RED 1 (the forged row)
#   PP_A64_NATIVE_AT without the string-state check                         -> RED 1 (the string row)
#   `_sc_arity_skip`'s kill skip without `_TARGET_MACHO == 1` (rebuilt $CC) -> RED 1 (x86-Linux)
#   `_sc_arity_skip` without the kill skip at all (rebuilt $CC)             -> RED 1 (x86-macOS)
#   `_sysx_meant_here` scanning to the cursor, not the call's `)`            -> RED 1 (lines 38-40)
#   real tree                                                               -> GREEN
# 6.8.1, the platform table (programs/dev/mutate.cyr runs these): a word misspelled, x86's side turned, `#ifndef`'s
# mutant: word_wrong src/frontend/lex/pp/macro.cyr _pp_plat_word "return \"aarch64\";" => "return \"aarch46\";" -> "lines 17 and 47: a skipped arm"
# mutant: x86_side src/frontend/lex/pp/macro.cyr _pp_plat_native "if (k == 0) { return 0; }" => "" -> "line 9 (#ifndef CYRIUS_ARCH_X86): flagged"
# mutant: ifndef_side src/frontend/lex/pp/directive.cyr _pp_a64_open "if (kind == 1) { ni = 1 - ni; }" => "" -> "line 52 (the #else of #ifndef CYRIUS_ARCH_AARCH64): flagged"
# mutant: no_side_is_defined src/frontend/lex/pp/macro.cyr _pp_plat_native "return 0 - 1;" => "return 1;" -> "a platform with no native side: 0 of 3 warn on its own side"
# mutant: no_side_is_undefined src/frontend/lex/pp/macro.cyr _pp_plat_native "return 0 - 1;" => "return 0;" -> "a platform with no native side: 0 of 3 warn on the other side"
# mutant: riscv64_side src/frontend/lex/pp/macro.cyr _pp_plat_native "if (k == 0) { return 0; }" => "if (k == 0) { return 0; } if (k == 2) { return 1; }" -> "warn on riscv64's own side"
# ⚠ Axes 1-2 BUILD the aarch64 compiler from the WORKING-TREE src/ with $CC, so a source revert
# reddens them even under the installed compiler; axis 3 runs $CC itself.
#
# Exit 77 = could not run (no compiler, no scratch directory).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: raw_syscall_native_exempt_and_kill_arity — compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: raw_syscall_native_exempt_and_kill_arity — mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT
pass=0; fail=0
ok() { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

A64="$D/cycc_aarch64"
if ! "$CC" < src/main_aarch64.cyr > "$A64" 2> "$D/a64.err"; then
    echo "FAIL: raw_syscall_native_exempt_and_kill_arity — could not build the aarch64 compiler from src/main_aarch64.cyr"
    head -3 "$D/a64.err"; exit 1
fi
chmod +x "$A64"

mkdir -p "$D/inc"
# An included file under the outer aarch64 block: its own X86 block closes BEFORE the literal.
printf '#ifdef CYRIUS_ARCH_X86\nvar ib_x = 1;\n#endif\nfn ib(): i64 { return syscall(8, 0, 0, 0, 0); }\n' > "$D/inc/native_file.cyr"
# An included file (NOT under a block) with an aarch64 block of its own and a literal after it.
printf 'fn ia(): i64 {\n#ifdef CYRIUS_ARCH_AARCH64\n    return syscall(291, 0, 0, 0, 0, 0);\n#endif\n#ifdef CYRIUS_ARCH_X86\n    return 0;\n#endif\n}\nfn ia_out(): i64 { return syscall(8, 0, 0, 0); }\n' > "$D/inc/mixed.cyr"
# Line numbers are load-bearing: axis 1's rows are lines 4-18, axis 2's are named below.
cat > "$D/n.cyr" <<'EOF'
enum A64NUM { A64_GETXATTR = 8; }
fn native(): i64 {
#ifdef CYRIUS_ARCH_AARCH64
    var n1 = syscall(8, 0, 0, 0, 0);
    var n2 = syscall(291, 0, 0, 0, 0, 0);
    var n3 = syscall(A64_GETXATTR, 0, 0, 0, 0);
#endif
#ifndef CYRIUS_ARCH_X86
    var n4 = syscall(8, 0, 0, 0, 0);
#endif
#ifdef CYRIUS_ARCH_X86
    var nx = 0;
#else
    var n5 = syscall(291, 0, 0, 0, 0, 0);
#endif
#ifplat aarch64
    var n6 = syscall(8, 0, 0, 0, 0);
#endplat
    var o1 = syscall(8, 0, 0, 0);
#ifdef CYRIUS_TARGET_LINUX
    var o2 = syscall(291, 0);
#endif
    return 0;
}
#ifdef CYRIUS_ARCH_AARCH64
include "inc/native_file.cyr"
#endif
include "inc/mixed.cyr"
#@a+
fn forged(): i64 { return syscall(8, 0, 0, 0); }
#@a-
var s_marker = "x
#@a+
";
fn after_str(): i64 { return syscall(291, 0); }
fn edge(): i64 {
#ifdef CYRIUS_ARCH_AARCH64
    var e1 = syscall(291, 0, 0, 0, 0, 0)
#endif
    ;
    return 0;
}
fn others(): i64 {
#ifplat x86
    var m0 = 0;
#else
    var m1 = syscall(8, 0, 0, 0, 0);
#endplat
#ifndef CYRIUS_ARCH_AARCH64
    var m2 = 0;
#else
    var m3 = syscall(291, 0, 0, 0, 0, 0);
#endif
    return 0;
}
var r = others() + native() + ib() + ia() + ia_out() + forged() + after_str() + edge();
EOF
( cd "$D" && "$A64" < "$D/n.cyr" > "$D/n.bin" 2> "$D/n.err" ); nrc=$?
[ "$nrc" = 0 ] || { bad "the axis 1/2 probe compiles on aarch64 (rc $nrc: $(grep -v '^note' "$D/n.err" | head -1))"; }
# warned <file:line> <number> -> yes/no
warned() { grep -q "^warning:$1:[0-9]*: raw syscall $2 is x86_64" "$D/n.err" && echo yes || echo no; }

echo "axis 1 — a native aarch64 number inside an aarch64 region is not flagged:"
for row in "4 8 #ifdef CYRIUS_ARCH_AARCH64" "5 291 #ifdef CYRIUS_ARCH_AARCH64" "6 8 an enum constant under #ifdef" \
           "9 8 #ifndef CYRIUS_ARCH_X86" "14 291 the #else of #ifdef CYRIUS_ARCH_X86" "17 8 #ifplat aarch64" \
           "47 8 the #else of #ifplat x86" "52 291 the #else of #ifndef CYRIUS_ARCH_AARCH64"; do
    set -- $row; ln=$1; num=$2; shift 2
    if [ "$(warned "<source>:$ln" "$num")" = no ]; then ok "line $ln ($*): silent"; else bad "line $ln ($*): flagged"; fi
done
# ANTI-VACUOUS: a skipped arm is silent too, so lines 17 and 47 mean something only while each arm is compiled.
printf '#ifplat aarch64\nvar r = 1;\n#else\nvar r = = 2;\n#endplat\n#ifplat x86\nvar q = = 2;\n#else\nvar q = 1;\n#endplat\nsyscall(93, r + q);\n' > "$D/arm.cyr"
if "$A64" < "$D/arm.cyr" > "$D/arm.bin" 2> "$D/arm.err"; then ok "lines 17 and 47: \`#ifplat aarch64\` and the #else of \`#ifplat x86\` are the arms compiled"
else bad "lines 17 and 47: a skipped arm ($(grep '^error' "$D/arm.err" | head -1))"; fi
if [ "$(warned "<source>:3[89]" 291)" = no ] && [ "$(warned "<source>:40" 291)" = no ]; then ok "lines 38-40: a native call whose next token lies past its #endif: silent"
else bad "lines 38-40: the native call was judged at the token AFTER its #endif"; fi
if [ "$(warned "inc/native_file.cyr:4" 8)" = no ]; then ok "an included file under #ifdef CYRIUS_ARCH_AARCH64, after its own X86 block: silent"
else bad "an included file under #ifdef CYRIUS_ARCH_AARCH64: flagged (the markers do not nest across passes)"; fi

echo "axis 2 — ANTI-VACUOUS: the same literals outside a region still warn:"
[ "$(warned "<source>:19" 8)" = yes ] && ok "line 19: after the blocks" || bad "line 19 (after the blocks): not flagged"
[ "$(warned "<source>:21" 291)" = yes ] && ok "line 21: a neutral #ifdef CYRIUS_TARGET_LINUX" || bad "line 21 (#ifdef CYRIUS_TARGET_LINUX): not flagged"
[ "$(warned "inc/mixed.cyr:9" 8)" = yes ] && ok "an included file, after its own aarch64 block closes" || bad "inc/mixed.cyr:9: not flagged (the included block never closed)"
[ "$(warned "inc/mixed.cyr:3" 291)" = no ] && ok "…and inside that block: silent" || bad "inc/mixed.cyr:3 (inside its aarch64 block): flagged"
[ "$(warned "<source>:30" 8)" = yes ] && ok "line 30: a FORGED #@a+ in the source does not exempt" || bad "line 30: a forged #@a+ silenced the warning"
[ "$(warned "<source>:35" 291)" = yes ] && ok "line 35: #@a+ inside a string literal does not exempt" || bad "line 35: a string's text silenced the warning"

# A platform the table gives no native side: one row planted in a copy of src/, `_pp_plat_native` left alone.
mkdir "$D/plat" && cp -R src "$D/plat/src" && ln -s "$ROOT/lib" "$D/plat/lib"
awk '/^fn _pp_plat_(word|sym)\(k\)/ { on = 1; n = 0; v = /word/ ? "planted" : "CYRIUS_ARCH_PLANTED" }
     on && /^    if \(k == / { n++ }
     on && /^    return 0;/ { print "    if (k == " n ") { return \"" v "\"; }"; np++ }
     /^}/ { on = 0 }
     { print } END { exit np == 2 ? 0 : 1 }' src/frontend/lex/pp/macro.cyr > "$D/plat/src/frontend/lex/pp/macro.cyr" \
    || bad "a platform with no native side: the row was not planted (_pp_plat_word / _pp_plat_sym moved)"
( cd "$D/plat" && "$CC" < src/main_aarch64.cyr > "$D/a64p" 2> "$D/a64p.err" ) \
    || bad "a platform with no native side: the copy does not build ($(grep -m1 '^error' "$D/a64p.err"))"
chmod +x "$D/a64p"
cat > "$D/other.cyr" <<'EOF'
#ifdef CYRIUS_ARCH_PLANTED
var a = 0;
#else
var a = syscall(8, 0, 0, 0);
#endif
#ifplat planted
var b = 0;
#else
var b = syscall(8, 0, 0, 0);
#endplat
#ifndef CYRIUS_ARCH_PLANTED
var c = syscall(8, 0, 0, 0);
#endif
#ifdef CYRIUS_ARCH_AARCH64
#ifplat planted
var e = 0;
#else
var e = syscall(8, 0, 0, 0, 0);
#endplat
#endif
syscall(60, 0);
EOF
cat > "$D/own.cyr" <<'EOF'
#define CYRIUS_ARCH_PLANTED 1
#ifdef CYRIUS_ARCH_PLANTED
var a = syscall(8, 0, 0, 0);
#endif
#ifplat planted
var b = syscall(8, 0, 0, 0);
#endplat
#ifndef CYRIUS_ARCH_PLANTED
var c = 0;
#else
var d = syscall(8, 0, 0, 0);
#endif
syscall(60, 0);
EOF
sides() {   # sides <probe> <the lines that must warn> <which side> [compiler]
    rc=0; "${4:-$D/a64p}" < "$D/$1.cyr" > "$D/$1.bin" 2> "$D/$1.err" || rc=$?
    got=$(sed -n 's/^warning:<source>:\([0-9]*\):[0-9]*: raw syscall 8 is x86_64 .*/\1/p' "$D/$1.err" | tr '\n' ' ')
    n=0; for ln in $2; do case " $got" in *" $ln "*) n=$((n + 1)) ;; esac; done
    if [ "$rc" = 0 ] && [ "$got" = "$2 " ]; then ok "a platform with no native side: a raw literal warns on $3 (lines $2)"
    else bad "a platform with no native side: $n of 3 warn on $3 (rc $rc, lines: $got, want $2)"; fi
}
sides other "4 9 12" "the other side"   # line 18, inside a native aarch64 region, stays silent
sides own "3 6 11" "its own side"
# riscv64 (6.8.1) is such a row in the table as it is: the same two probes with its names, on this tree's compiler.
for p in other own; do sed 's/CYRIUS_ARCH_PLANTED/CYRIUS_ARCH_RISCV64/; s/#ifplat planted/#ifplat riscv64/' "$D/$p.cyr" > "$D/rv_$p.cyr"; done
sides rv_other "4 9 12" "the other side of riscv64" "$A64"
sides rv_own "3 6 11" "riscv64's own side" "$A64"

echo "axis 3 — a 3-arg kill warns off Darwin:"
printf 'fn k3(): i64 { return syscall(62, 0, 0, 5); }\nfn k1(): i64 { return syscall(62, 0); }\nvar r = k3() + k1();\n' > "$D/k.cyr"
"$CC" < "$D/k.cyr" > "$D/k.bin" 2> "$D/k.err"
grep -q '^warning:<source>:1:[0-9]*: syscall arity mismatch' "$D/k.err" && ok "x86-Linux: syscall(62, 0, 0, 5) warns arity mismatch" \
    || bad "x86-Linux: a 3-arg kill compiled silently"
grep -q '^warning:<source>:2:[0-9]*: syscall arity mismatch' "$D/k.err" && ok "x86-Linux: a 1-arg kill warns (control)" \
    || bad "x86-Linux: a 1-arg kill did not warn"
CYRIUS_TARGET_WIN=1 "$CC" < "$D/k.cyr" > "$D/kw.bin" 2> "$D/kw.err"
grep -q '^warning:<source>:1:[0-9]*: syscall 62 with 3 argument' "$D/kw.err" && ok "PE (control): syscall(62, 0, 0, 5) still warns unrouted" \
    || bad "PE (control): the unrouted-number warning no longer names a 3-arg kill"
CYRIUS_MACHO=1 "$CC" < "$D/k.cyr" > "$D/km.bin" 2> "$D/km.err"
if grep -q '^warning:<source>:1:' "$D/km.err"; then bad "x86-macOS: Darwin's 3-arg kill warned: $(grep '^warning:<source>:1:' "$D/km.err" | head -1)"
else ok "x86-macOS: Darwin's kill(pid, sig, posix) is silent"; fi
grep -q '^warning:<source>:2:[0-9]*: syscall arity mismatch' "$D/km.err" && ok "x86-macOS: a 1-arg kill still warns (control)" \
    || bad "x86-macOS: a 1-arg kill did not warn"

# AXIS 4 (6.6.18) — syscall() with more than 6 arguments after the number is REFUSED by name on
# every target whose generic path is ESCPOPS. Every backend pops the number + at most six
# arguments, so a 7th was left on the stack, an ARGUMENT was popped as the number (16 B leaked)
# — and on arm64 macOS a variable number at that arity kept its `bl .` stub placeholder: an
# infinite loop, rc 0. The PE parse-time reroutes that take more (WSARecv at argc 8) and PE's
# dynamic -38 path are not ESCPOPS and stay accepted.
printf 'var _fn = 20;\nvar _r = syscall(_fn, 1, 2, 3, 4, 5, 6, 7);\n' > "$D/a8v.cyr"
printf 'var _r = syscall(39, 1, 2, 3, 4, 5, 6, 7);\n' > "$D/a8l.cyr"
printf 'var _fn = 20;\nvar _r = syscall(_fn, 1, 2, 3, 4, 5, 6);\n' > "$D/a7.cyr"
printf 'var _b[64];\nvar _r = syscall(61481, 1, &_b, 1, &_b, &_b, 0, 0);\n' > "$D/pe8.cyr"
_refused() {  # $1 label, $2 source, then the compiler command
    l=$1; src=$2; shift 2
    rc=0; "$@" < "$src" > "$D/r.bin" 2> "$D/r.err" || rc=$?
    if [ "$rc" != 0 ] && grep -q '^error:<source>:[0-9]*:[0-9]*: syscall() takes at most 6 arguments after the number' "$D/r.err"; then
        ok "$l: an 8-value syscall() is refused by name"
    else bad "$l: an 8-value syscall() was not refused by name (rc $rc): $(head -1 "$D/r.err")"; fi
}
_refused "x86-Linux literal" "$D/a8l.cyr" "$CC"
_refused "x86-Linux variable" "$D/a8v.cyr" "$CC"
_refused "x86-macOS literal" "$D/a8l.cyr" env CYRIUS_MACHO=1 "$CC"
_refused "aarch64 variable" "$D/a8v.cyr" "$A64"
_refused "arm64-macOS variable (was an infinite loop)" "$D/a8v.cyr" env CYRIUS_MACHO_ARM=1 "$A64"
rc=0; "$CC" < "$D/a7.cyr" > "$D/a7.bin" 2> "$D/a7.err" || rc=$?
[ "$rc" = 0 ] && ok "x86-Linux (control): 6 arguments after the number compile" || bad "x86-Linux: a 6-argument syscall() was refused (rc $rc)"
rc=0; "$A64" < "$D/a7.cyr" > "$D/a7a.bin" 2> "$D/a7a.err" || rc=$?
[ "$rc" = 0 ] && ok "aarch64 (control): 6 arguments after the number compile" || bad "aarch64: a 6-argument syscall() was refused (rc $rc)"
rc=0; CYRIUS_TARGET_WIN=1 "$CC" < "$D/pe8.cyr" > "$D/pe8.exe" 2> "$D/pe8.err" || rc=$?
[ "$rc" = 0 ] && ok "PE (control): the WSARecv reroute at argc 8 still compiles" || bad "PE: the argc-8 WSARecv reroute was refused (rc $rc): $(head -1 "$D/pe8.err")"

echo "raw_syscall_native_exempt_and_kill_arity: $pass passed, $fail failed"
[ "$pass" -ge 32 ] || { echo "FAIL: raw_syscall_native_exempt_and_kill_arity — only $pass of the 32 rows passed"; exit 1; }
[ "$fail" = 0 ] || { echo "FAIL: raw_syscall_native_exempt_and_kill_arity"; exit 1; }
echo "PASS: raw_syscall_native_exempt_and_kill_arity"
exit 0
