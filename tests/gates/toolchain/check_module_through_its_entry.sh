#!/bin/sh
# tests/gates/toolchain/check_module_through_its_entry.sh — 6.8.8
#
# `cyrius check --with-deps <file>` SAYS ok ONLY FOR A FILE THAT IT COMPILED. A file with no `include` of its own is checked through the
# project's entry, so that the names it takes from other modules resolve. Through 6.8.7 that was src/main.cyr whatever src/main.cyr
# includes: `ok: src/bad.cyr` for a file with a syntax error that nothing takes in. The entry's includes are read now (`_ck_reach`,
# cbt/commands/check.cyr): the file is checked through the entry that includes it, by itself when none does, and named as not checked when
# the include stands in an arm that is off for this target.
#
# ROWS: exit code, the line that says what was compiled, and what the compiler said.
#   1  a module of a module goes through src/main.cyr: a name of another module resolves, and an error in it is said
#   2  a file that no entry includes is compiled by itself: its syntax error is an error (the filed case), and a sound one is ok
#   3  under an `#ifdef` of this system: through the entry; of another system: not checked, exit 1; `--no-redirect` checks it
#   4  under a condition of the program's own: through the entry, and the line says that an `#if` is there
#   5  the word `include ` in a comment is no include, and a file over 4 KB is read whole
#   6  the manifest's [build] entry is asked before src/main.cyr; a file of either goes through the one that includes it
#   7  an include found from the entry's own folder; the file spelled `./src/x.cyr`; two files that include each other end
#   8  a module of lib/ that no include reaches is checked without the [deps] modules, which would define it a second time
#   9  for another target no `CYRIUS_TARGET_*` is judged
#
# mutant: any_file_is_the_entrys cbt/commands/check.cyr _ck_reach "    var best = CK_NO;" => "    var best = CK_SURE;" -> "2: "
# mutant: off_arm_is_taken cbt/commands/check.cyr _ck_defined "    if (n > 14 && memeq(buf + p, \"CYRIUS_TARGET_\", 14) == 1) { return CK_OFF; }\n" => "" -> "3: "
# mutant: else_is_the_same_arm cbt/commands/check.cyr _ck_else "    return CK_SURE + CK_OFF - a;" => "    return a;" -> "3: "
# mutant: end_closes_nothing cbt/commands/check.cyr _ck_incs "                if (c == SRC_COND_END) { vec_pop(arms); }\n" => "" -> "3: "
# mutant: a_condition_is_not_said cbt/commands/check.cyr _ck_unit "if (best == CK_PERHAPS)" => "if (best == CK_OFF)" -> "4: "
# mutant: one_entry_alone cbt/commands/check.cyr _ck_unit "        if (r != CK_NO) {" => "        if (r != CK_NO && i == 0) {" -> "6: "
# mutant: entrys_folder_unread cbt/commands/check.cyr _ck_push "    if (file_exists(f) == 0) { f = make_path(dir, f); }\n" => "" -> "7: "
# mutant: lib_is_defined_twice cbt/commands/check.cyr _ck_unit "{ _skip_deps = 1; }" => "{ _skip_deps = 0; }" -> "8: "
# mutant: another_target_is_this_one cbt/commands/check.cyr _ck_defined "    if (_win_target + _agnos_target + _cx_target + _baremetal_target != 0) { return CK_PERHAPS; }\n" => "" -> "9: "
set -u
G=check_module_through_its_entry
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
case "$(uname -s)" in Linux) ;; *) echo "SKIP: $G: the rows name the conditions of a Linux host"; exit 77 ;; esac
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
fails=0
rows=0
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" || { echo "FAIL: $G: cbt/cyrius.cyr does not build"; tail -3 "$W/build.err"; exit 1; }
chmod +x "$W/cyrius"
mkdir -p "$W/home/bin" && cp "$CC" "$W/home/bin/cycc" || { echo "FAIL: $G: could not stage the compiler"; exit 1; }

P="$W/p"
mkdir -p "$P/src/in" "$P/lib"
f() { printf '%b' "$2" > "$P/$1"; }
f cyrius.cyml '[package]\nname = "p"\nversion = "0.1.0"\n'
f src/main.cyr 'include "src/mod.cyr"\ninclude "in/near.cyr"\n#ifdef CYRIUS_TARGET_WIN\ninclude "src/win.cyr"\n#else\ninclude "src/unix.cyr"\n#endif\n#ifdef MINE\ninclude "src/mine.cyr"\n#endif\n  #ifndef CYRIUS_TARGET_LINUX\ninclude "src/notlin.cyr"\n  #endif\ninclude "src/after.cyr"\nsyscall(60, part());\n'
f src/round.cyr 'include "src/mod.cyr"\nfn round(): i64 { return 0; }\n'
f src/mod.cyr 'include "src/deep.cyr"\ninclude "src/round.cyr"\nfn part(): i64 { return deep(); }\n'
f src/deep.cyr 'fn deep(): i64 { return after(); }\n'
for m in unix win mine notlin after; do f "src/$m.cyr" "fn $m(): i64 { return deep() - deep(); }\n"; done
f src/after.cyr 'fn after(): i64 { return 0; }\n'
f src/in/near.cyr 'fn near(): i64 { return deep(); }\n'
f src/bad.cyr 'fn bad(): i64 { return ( ; }\n'
f src/good.cyr '# this file does not include anything\nfn good(): i64 { return 1; }\n'
{ i=0; while [ $i -lt 90 ]; do echo "# a comment that stands before the code of the file, line $i"; i=$((i + 1)); done; printf 'fn long(): i64 { return ( ; }\n'; } > "$P/src/long.cyr"
f lib/own.cyr 'const OWN = 1;\nfn own(): i64 { return OWN; }\n'

ck() { RC=0; ( cd "$P" && HOME="$W/h" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 60 "$W/cyrius" check --with-deps "$@" ) > "$W/out" 2>&1 < /dev/null || RC=$?; }
# said: the exit code, then the lines that say what was compiled and the verdict, joined by `|`
said() { echo "$RC|$(grep -aE '^(check |ok: |error: )' "$W/out" | tr '\n' '|')"; }
n() { grep -ac "$1" "$W/out" || true; }
row() {
    if [ "$3" = "$4" ]; then rows=$((rows + 1)); echo "  ok $1: $2"
    else fails=$((fails + 1)); echo "  FAIL: $1: $2"; echo "      got  $4"; echo "      want $3"; fi
}
VIA="check via src/main.cyr"
SELF="by itself (src/main.cyr does not include it)"

ck src/deep.cyr; a=$(said)
cp "$P/src/deep.cyr" "$W/deep"; f src/deep.cyr 'fn deep(): i64 { return after( ; }\n'
ck src/deep.cyr; b="$RC $(n '^error:src/deep.cyr:1:')"
cp "$W/deep" "$P/src/deep.cyr"
row 1 "a module goes through the entry" "0|$VIA (src/deep.cyr is a module)|ok: src/deep.cyr| 1 1" "$a $b"

ck src/bad.cyr; a="$(said) $(n '^error:<source>:1:')"
ck src/good.cyr
row 2 "a file that nothing includes is compiled by itself" "1|check src/bad.cyr $SELF|error: src/bad.cyr (compiler exit 1)| 1 0|check src/good.cyr $SELF|ok: src/good.cyr|" "$a $(said)"

ck src/unix.cyr; a=$(said)
ck src/after.cyr; a="$a $(said)"
ck src/win.cyr; a="$a $(said)"
ck src/notlin.cyr; a="$a $RC $(n 'was not checked')"
ck --no-redirect src/win.cyr
NOT="was not checked: src/main.cyr includes it only under an \`#if\` that is off for this target (--no-redirect checks it by itself)"
row 3 "the arms of this system and of another" "0|$VIA (src/unix.cyr is a module)|ok: src/unix.cyr| 0|$VIA (src/after.cyr is a module)|ok: src/after.cyr| 1|error: src/win.cyr $NOT| 1 1 0|ok: src/win.cyr|" "$a $(said)" 

ck src/mine.cyr
row 4 "a condition of the program's own is said" "0|$VIA (src/mine.cyr is a module, included under an \`#if\`)|ok: src/mine.cyr|" "$(said)"

f src/deep.cyr '# it does not include after.cyr\nfn deep(): i64 { return after(); }\n'
ck src/deep.cyr; a=$(said)
cp "$W/deep" "$P/src/deep.cyr"
ck src/long.cyr
row 5 "a comment is no include, and the whole file is read" "0|$VIA (src/deep.cyr is a module)|ok: src/deep.cyr| 1|check src/long.cyr $SELF|error: src/long.cyr (compiler exit 1)|" "$a $(said)"

f cyrius.cyml '[package]\nname = "p"\nversion = "0.1.0"\n\n[build]\nentry = "src/tool.cyr"\noutput = "p"\n'
f src/tool.cyr 'include "src/tmod.cyr"\nsyscall(60, tmod());\n'
f src/tmod.cyr 'fn tmod(): i64 { return 0; }\n'
ck src/tmod.cyr; a=$(said)
ck src/deep.cyr; a="$a $(said)"
ck src/tool.cyr src/bad.cyr
row 6 "the manifest's entry, then src/main.cyr" "0|check via src/tool.cyr (src/tmod.cyr is a module)|ok: src/tmod.cyr| 0|$VIA (src/deep.cyr is a module)|ok: src/deep.cyr| 1|ok: src/tool.cyr|check src/bad.cyr by itself (src/tool.cyr does not include it)|error: src/bad.cyr (compiler exit 1)|" "$a $(said)"
f cyrius.cyml '[package]\nname = "p"\nversion = "0.1.0"\n'

ck src/in/near.cyr; a=$(said)
ck ./src/deep.cyr
row 7 "from the entry's folder, and ./src/x.cyr" "0|$VIA (src/in/near.cyr is a module)|ok: src/in/near.cyr| 0|$VIA (./src/deep.cyr is a module)|ok: ./src/deep.cyr|" "$a $(said)"

f cyrius.cyml '[package]\nname = "p"\nversion = "0.1.0"\n\n[deps]\nstdlib = ["own"]\n'
mkdir -p "$W/home/lib" && cp "$P/lib/own.cyr" "$W/home/lib/own.cyr" && echo "var SYS = 1;" > "$W/home/lib/syscalls.cyr"
ck lib/own.cyr
row 8 "a module of lib/ is not defined twice" "0|check lib/own.cyr $SELF|ok: lib/own.cyr| 0" "$(said) $(n 'declared twice\|duplicate')"
ck src/good.cyr; a=$RC
f cyrius.cyml '[package]\nname = "p"\nversion = "0.1.0"\n'

ck --win src/win.cyr
row 9 "for another target the condition is only said" "0 0|$VIA (src/win.cyr is a module, included under an \`#if\`)|ok: src/win.cyr|" "$a $(said)"

echo
if [ "$fails" != 0 ]; then echo "FAIL: $G — $fails of $((rows + fails)) rows"; exit 1; fi
if [ "$rows" -lt 9 ]; then echo "FAIL: $G — $rows rows, fewer than 9"; exit 1; fi
echo "PASS: $G — $rows rows: check --with-deps says ok for what it compiled"
