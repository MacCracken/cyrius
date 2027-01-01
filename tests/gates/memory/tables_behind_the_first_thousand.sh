#!/bin/sh
# tests/gates/memory/tables_behind_the_first_thousand.sh — 6.8.9
#
# 2,047 STRUCTS, 32,768 FIELDS, 4,095 ENUMS, 65,536 CONSTS, 8 MiB OF STRINGS, AND FLOATS AND FILES WITHOUT A LIMIT. Each was
# an eighth to a half of that, and its number stood by hand in up to thirty places: a table in another file with an entry
# for each struct was 1,032 bytes, the question before it `> 1024`. A limit raised in one place alone is worse than a low
# one: the compiler writes past the others. So each limit has one name (util.cyr), and the judge is this:
#
#   S  a test with 1,960 structs in front that nobody uses is the same program, byte for byte: every struct of the test has a
#      number that the old tables had no place for
#   F  ... with 1,500 structs of 20 fields, E with 3,500 enums for 700 with the same members, C with 60,000 consts
#   L  the last of each compiles and the one behind it is refused by name
#   N  no limit stands by hand: the old numbers and the new ones are in no question and no table of the parser
#
# derive_tagged_variants is among the tests: it alone found `_eu_mk`, whose 1,032 bytes a trial of this had left. So are
# generic_judged_where_used and struct_pointer_stores, the two that ask which generic an instance is of.
# mutant: marks_by_hand src/frontend/parse/types/enum_union.cyr - "_eu_mk = alloc(_STRUCT_MAX + 1); _wzero(_eu_mk, _STRUCT_MAX + 1);" => "_eu_mk = alloc(1032); _wzero(_eu_mk, 1032);" -> "N"
# mutant: marks_not_read src/frontend/parse/types/struct_def.cyr _sd_refused "sid > _STRUCT_MAX" => "sid > 1024" -> "N"
# mutant: float_kind_lost src/common/util.cyr GFFK "if (ent >= _FIELD_MAX) { return 0; }" => "if (ent >= 8100 + 92) { return 0; }" -> "F"
# mutant: instance_lost src/frontend/parse/fn/generic.cyr _sinst_base "if (c > _STRUCT_MAX) { return 0; }" => "if (c > 1000 + 24) { return 0; }" -> "S"
# mutant: const_map_one_off src/frontend/parse/fn/const_eval.cyr _cst_find_raw "_nm_get(S, _cst_nm, name) - 1" => "_nm_get(S, _cst_nm, name) - 2" -> "C"
# mutant: enum_limit_back src/common/util.cyr - "var _ENUM_MAX = 4095;" => "var _ENUM_MAX = 1023;" -> "L enums"
# CHANGELOG [6.8.9]
set -u
G=tables_behind_the_first_thousand
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE CYRIUS_WX
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0
# the pads stand in a root of their own, beside the tree's lib and tests, for an include names a file below it
mkdir "$T/w" && cd "$T/w" || exit 1
for d in lib tests src programs; do ln -s "$ROOT/$d" "$d"; done

awk 'BEGIN { for (i = 0; i < 1960; i++) printf "struct Zs%d { a: i64; }\n", i }' > padS.cyr
awk 'BEGIN { for (i = 0; i < 1500; i++) { printf "struct Zf%d {", i; for (k = 0; k < 20; k++) printf " f%d: i64;", k; print " }" } }' > padF.cyr
awk 'BEGIN { for (i = 0; i < 3500; i++) printf "enum Ze%d { ZV%d = 3; }\n", i, i }' > padE.cyr
awk 'BEGIN { for (i = 0; i < 700; i++) { printf "enum Ze%d {", i; for (k = 0; k < 5; k++) printf " ZV%d = 3;", i * 5 + k; print " }" } }' > padE0.cyr
awk 'BEGIN { for (i = 0; i < 60000; i++) printf "const ZC%d = %d;\n", i, i }' > padC.cyr

# the tests that have structs, fields and enums of each kind; the two of the bounds mode print their own lines
find -L tests/tcyr -name '*.tcyr' -size -40k | sort > "$T/all"
{ xargs grep -lE '^struct .*<|#derive|: stack|^union |^trait |: f64;|: bool;|: u8;|: \*[A-Z]' < "$T/all" | grep -v bounds_mode | awk 'NR % 5 == 1'
  find -L tests/tcyr -name derive_tagged_variants.tcyr -o -name generic_judged_where_used.tcyr -o -name struct_pointer_stores.tcyr; } | sort -u > "$T/some"
awk 'NR % 2' "$T/some" > "$T/half"
# same <row> <list of tests> <pad in front of the one> <pad in front of the other>
same() {
    n=0; r=0; why=""
    while read -r f; do
        x=0; { [ -z "$3" ] || echo "include \"$3\""; cat "$f"; } > "$T/a.cyr"; "$CC" < "$T/a.cyr" > "$T/o" 2> /dev/null || x=$?
        y=0; { echo "include \"$4\""; cat "$f"; } > "$T/b.cyr"; "$CC" < "$T/b.cyr" > "$T/o2" 2> "$T/e2" || y=$?
        n=$((n + 1)); if [ "$x" = 0 ]; then r=$((r + 1)); fi
        if [ "$x" != "$y" ] || { [ "$x" = 0 ] && ! cmp -s "$T/o" "$T/o2"; }; then why="$why $f ($x, $y: $(grep -a -m1 '^error' "$T/e2" | cut -c1-90))"; fi
    done < "$2"
    if [ "$r" -ge 25 ] && [ -z "$why" ]; then ok "$1 $n tests"
    else bad "$1 of $n tests, $r of which compile (want 25), these are another program:$(echo "$why" | cut -c1-400)"; fi
}
same "S 1,960 structs in front:" "$T/some" "" padS.cyr
same "F 30,000 fields in front:" "$T/half" "" padF.cyr
same "E 3,500 enums in front for 700 with their members:" "$T/half" padE0.cyr padE.cyr
same "C 60,000 consts in front:" "$T/half" "" padC.cyr

# last <what> <n> <the refusal's words, or nothing when there is no limit> < generator of n lines on stdin's awk text
last() {
    awk -v n="$2" "BEGIN { $4 }" > "$T/a.cyr"; echo 'syscall(60, 42);' >> "$T/a.cyr"
    x=0; "$CC" < "$T/a.cyr" > "$T/o" 2> "$T/e" || x=$?; rc=-
    if [ "$x" = 0 ]; then chmod +x "$T/o"; rc=0; "$T/o" || rc=$?; fi
    y=1; if [ -n "$3" ]; then awk -v n=$(($2 + 1)) "BEGIN { $4 }" > "$T/b.cyr"; echo 'syscall(60, 42);' >> "$T/b.cyr"; y=0; "$CC" < "$T/b.cyr" > /dev/null 2> "$T/e2" || y=$?; else : > "$T/e2"; fi
    if [ "$x$rc$y" = 0421 ] && { [ -z "$3" ] || grep -a -q "^error.*$3" "$T/e2"; }; then ok "L $1: $2"
    else bad "L $1: $2 of them: rc $x, exit $rc: $(grep -a -m1 '^error' "$T/e" | cut -c1-120); one more: rc $y: $(grep -a -m1 '^error' "$T/e2" | cut -c1-120)"; fi
}
last structs 2047 'too many struct definitions (max 2047)' 'for (i = 0; i < n; i++) printf "struct S%d { a: i64; }\n", i'
last fields 32768 'struct field pool exhausted (32768 max)' 'for (i = 0; i < n; i++) { if (i % 64 == 0) printf "struct S%d {", i; printf " f%d: i64;", i; if (i % 64 == 63 || i == n - 1) print " }" }'
last enums 4095 'enum table full (4095)' 'for (i = 0; i < n; i++) printf "enum E%d { V%d_A; }\n", i, i'
last consts 65536 'too many top-level consts (max 65536)' 'for (i = 0; i < n; i++) printf "const C%d = %d;\n", i, i'
last strings 8388607 'string data overflow (8388608 bytes at most)' 'print "var x = 0;"; for (i = 0; n > 0; i++) { k = n < 4096 ? n : 4096; s = sprintf("%0" (k - 1) "d", i); printf "x = load8(\"%s\");\n", s; n -= k }'
last floats 200000 '' 'print "var a: f64 = 0.0;\nfn g(): i64 {"; for (i = 0; i < n; i++) print "a = 1.5;"; print "return 0; }"'

# N: the parser's own text
LIM='1024|1032|8192|2097152|2047|4095|32768|8388608'
BYHAND=$(cd "$ROOT" && grep -rnE "[( ](sid|inst|ent|sc|spos|so \+ n \+ 1|GSTC\(S\)|_cst_n|GENUMC\(S\)) (>|>=|<|<=) ($LIM|16384|65536)\)|[( ]c > (1024|2047)\)|(_eu_mk|_sd_ref|_dyn_hm|_fsx_next|_st_bnd|_st_bb|_sinst|_struct_tparams|_struct_defstart|_fld_[a-z]*|_cst_tab|_cst_em) = alloc\(($LIM|16384|65536)" src --include='*.cyr' | grep -vE '/(backend|ts)/' || true)
NAMED=$(cd "$ROOT" && grep -rhoE '_(STRUCT|FIELD|ENUM|CONST|STR)_MAX' src --include='*.cyr' | sort | uniq -c | awk '{ s = s " " $2 " " $1 } END { print s }')
if [ -z "$BYHAND" ] && [ "$(echo "$NAMED" | wc -w)" = 10 ]; then ok "N no limit by hand; named:$NAMED"
else bad "N a limit by hand: $(echo "$BYHAND" | head -3 | cut -c1-200 | tr '\n' ' ') named:$NAMED"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: a program is the same behind the first thousand of each thing"
