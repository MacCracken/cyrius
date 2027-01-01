#!/bin/sh
# derive_options_refused.sh — 6.7.23: a `#derive(..)` line the compiler does not know stops the build and names the word
# (D15, the user's decision, 2026-12-19), and one reader answers for the compiler and for every tool that reads a derive.
#
# ⛔ WHY. The preprocessor compared three whole lines byte by byte (`#derive(Serialize)`, `(Deserialize)`,
# `(accessors)`) and read every other one as a comment: `#derive(Sreialize)` derived nothing, rc 0, and the missing codec
# came up at the first call to it, as an undefined function, or never. cbt/srcscan.cyr and cyrius_api_surface.cyr held
# copies of that compare. All of them now ask src/frontend/lex/derive_line.cyr DERIVE_LINE.
#
#   U  an unknown word: in the entry, in an included file, stacked below a known derive, above a fn, on the last line,
#      inside a derived declaration's body — refused at its own file, line and column, naming the word
#   N  `names = ".."` (D24): a wrong count, a name given twice, an empty one, one JSON would escape, no quoted list, on a
#      struct, on two lines; above an enum whose body is a syntax error, the parser's error alone (it crashed)
#   V  `validate = T_check` (D25): no name, text that is no fn's name, given twice, on an enum, beside `writer`
#   F  `serde_floats` (D27): on an enum, as an option of Deserialize, with a value
#   M  `matrix = cov(rows, cols)` (D26): not that shape; a name that is no field; a block that holds none; a count that is
#      no integer field; a field with two parts; on an enum, as an option of Deserialize
#   O  an option no derive has, after each word; two derives in one line; a `,` with nothing behind it
#   P  a line that is not `#derive(<word>[, <option>]*)`: no word, two words with no `,`, no `)`
#   I  a KNOWN derive inside a derived declaration: in the entry file and in an included one (6.7.22 dropped the
#      included one silently), and between `struct` and the name
#   C  what stays a comment, byte for byte its `# ` twin: a space after the `#`, text glued to the `)`, `#derive` with
#      no `(` behind it, a line in a string, in an arm no conditional takes
#   K  what is read: blanks inside the parentheses, text behind the `)` after a blank, CRLF
#   T  the tools read the same lines: api-surface, cyrdoc and cbt/srcscan.cyr's walk (distlib, [embed])
#
# mutant: unknown_is_comment src/frontend/lex/derive_line.cyr DERIVE_MATRIX "if (k == 0) { return _drv_bad(d, 1, q, t - q); }" => "if (k == 0) { return 0; }" -> "U1"
# mutant: option_dropped src/frontend/lex/derive_line.cyr _drv_opts "            var r2 = _drv_bad(d, 2, q, t - q);" => "            var r2 = 1;" -> "O1"
# mutant: array_on_enum src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (is_enum == 1) { if (_pp_darray() == 1) {" => "if (is_enum == 2) { if (_pp_darray() == 1) {" -> "O4"
# mutant: names_uncounted src/frontend/lex/pp/derive.cyr PP_DNAMES "    if (k == mcount) { return 0; }" => "    return 0;" -> "N1"
# mutant: names_repeat src/frontend/lex/pp/derive.cyr PP_DNAME_SET "i * 8), nm) == 1) {" => "i * 8), nm) == 2) {" -> "N2"
# mutant: names_on_struct src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (is_enum == 0) { if ((_pp_dopt & 4) != 0) {" => "if (is_enum == 2) { if ((_pp_dopt & 4) != 0) {" -> "N6"
# mutant: names_last_wins src/frontend/lex/pp/derive.cyr _pp_dopts_add "if ((_pp_dopt & 4) != 0) {" => "if (_pp_dopt < 0) {" -> "N7"
# mutant: names_unfilled src/frontend/lex/pp/derive.cyr PP_DNAMES "{ _pp_dopt = _pp_dopt - 4; return 0; }" => "{ return 0; }" -> "N9"
# mutant: validate_unnamed src/frontend/lex/derive_line.cyr _drv_fname "    if (_drv_name(b, q, t) == 0) { return _drv_vbad(b, q, e, d, 7); }" => "" -> "V2"
# mutant: validate_on_two_lines src/frontend/lex/pp/derive.cyr _pp_dopts_add "if ((_pp_dopt & 8) != 0) {" => "if (_pp_dopt < 0) {" -> "V4"
# mutant: validate_on_enum src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (is_enum > _pp_decl_un) {\n            _pp_dopt_kind(" => "if (is_enum == 2) {\n            _pp_dopt_kind(" -> "V5"
# mutant: validate_no_reader src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "        if (_pp_dwriter() == 1) { _pp_dwriter_none(S, \"validate\", \"checks what one decoded\"); }" => "" -> "V6"
# mutant: serde_on_enum src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (_pp_dserde() == 1) {" => "if (_pp_dserde() == 2) {" -> "F1"
# mutant: matrix_on_enum src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (is_enum == 1) { if (_pp_dmats_n > 0) {" => "if (is_enum == 2) { if (_pp_dmats_n > 0) {" -> "M9"
# mutant: matrix_shape src/frontend/lex/derive_line.cyr _drv_mark "if (load8(b + q) != c) { return _drv_vbad(b, q, e, d, 8); }" => "" -> "M2"
# mutant: matrix_block_twice src/frontend/lex/pp/matrix.cyr PP_DMATS "if (load64(_pp_dmat_of + i * 8) != 0) {" => "if (mi < 0) {" -> "M6"
# mutant: matrix_count_is_block src/frontend/lex/pp/matrix.cyr PP_DMAT_COUNT "if (load64(_pp_dmat_of + fi * 8) > 0) {" => "if (fi < 0) {" -> "M7"
# mutant: matrix_count_any src/frontend/lex/pp/matrix.cyr PP_DMAT_COUNT "if (ok == 0) {" => "if (ok == 2) {" -> "M5"
# mutant: matrix_count_pointer src/frontend/lex/pp/matrix.cyr PP_DMAT_COUNT "ok = load64(_pp_dptee + fi * 8) == 0;" => "ok = 1;" -> "M5"
# mutant: matrix_block_any src/frontend/lex/pp/matrix.cyr PP_DMAT_ELEM "if (PP_DFIELD_INT(S, fi) == 64) {" => "if (fi >= 0) {" -> "M4"
# mutant: matrix_elem_any src/frontend/lex/pp/matrix.cyr PP_DMAT_MARK "if (PP_DARR_FAM(S, i) + _pp_dunseen(PP_DFT(S, i)) == 0) {" => "if (PP_DARR_FAM(S, i) == 1) {" -> "M4"
# mutant: no_separator src/frontend/lex/derive_line.cyr _drv_opts "if (load8(b + q) != 44) { var r3 = _drv_bad(d, 3, q, _drv_tok(b, q, e) - q); return r3; }" => "if (load8(b + q) != 44) { return 1; }" -> "P3"
# mutant: open_is_comment src/frontend/lex/derive_line.cyr DERIVE_MATRIX "if (load8(b + e) != 41) { return _drv_bad(d, 4, p, _drv_trim(b, p, e) - p); }" => "if (load8(b + e) != 41) { return 0; }" -> "P4"
# mutant: open_at_eof src/frontend/lex/derive_line.cyr DERIVE_MATRIX "if (e >= n) { return _drv_bad(d, 4, p, _drv_trim(b, p, e) - p); }" => "if (e >= n) { return 0; }" -> "P5"
# mutant: no_boundary src/frontend/lex/derive_line.cyr DERIVE_MATRIX "    if (LEXATTRBOUND(b, e + 1, n, 0) == 0) { return 0; }" => "" -> "C2"
# mutant: no_blanks src/frontend/lex/derive_line.cyr DERIVE_MATRIX "var q = _drv_ws(b, p + 8, e);" => "var q = p + 8;" -> "K1"
# mutant: stacked_dropped src/frontend/lex/pp/derive.cyr PP_DERIVE_FLAG "if (k < 0) { _pp_dline_bad(S, base); }" => "if (k < 0) { return 0; }" -> "U3"
# mutant: inner_dropped src/frontend/lex/pp/derive.cyr PP_DDIRCHK "    _pp_dinner(_pp_dS, base, p, end);" => "" -> "I2"
# mutant: value_dropped src/frontend/lex/pp/derive.cyr PP_DVGRP "if (_pp_dS != 0) { _pp_dinner(_pp_dS, base, p, end); }" => "" -> "I4"
# mutant: head_unwatched src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "    _pp_dS = S;" => "" -> "I3"
# mutant: api_lists_refused programs/cyrius_api_surface.cyr _scan_file "if (dr == 2) { d_bad = 1; if (d_first == 0) { d_first = 16; } }" => "" -> "T2"
# mutant: doc_takes_comment programs/cyrdoc.cyr _doc_dir_at "\"derive\", 0)" => "\"derive\", 1)" -> "T4"
# mutant: walk_notes_refused cbt/srcscan.cyr _src_derive_note "if (DERIVE_LINE(t.buf, p, t.len, &d) != 1) { return 0; }" => "if (DERIVE_LINE(t.buf, p, t.len, &d) == 0) { return 0; }" -> "T6"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: derive_options_refused: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: derive_options_refused: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
ln -s "$ROOT/lib" "$T/lib"
fails=0
rows=0
ok()  { rows=$((rows + 1)); echo "  ok   $1"; }
bad() { rows=$((rows + 1)); fails=$((fails + 1)); echo "  FAIL $1"; }
build() {   # <name>: compiles $T/<name>.cyr from $T; rc in $rc
    rc=0
    ( cd "$T" && "$CC" < "$1.cyr" > "$1.bin" 2> "$1.err" ) || rc=$?
}
first() { grep -v '^note' "$T/$1.err" | head -1; }
# <row> <what> <the whole first line of stderr> <source, printf %b>
refused() {
    printf '%b' "$4" > "$T/r.cyr"
    build r
    got=$(first r)
    if [ "$rc" -eq 0 ]; then bad "$1: $2 BUILT (rc 0)"
    elif [ "$got" != "$3" ]; then bad "$1: $2 — said '$got', want '$3'"
    elif [ "$(grep -c '^error' "$T/r.err")" -ne 1 ]; then bad "$1: $2 — $(grep -c '^error' "$T/r.err") errors, want one"
    else ok "$1: $2"; fi
}
# <row> <what> <exit code> <source>
runs() {
    printf '%b' "$4" > "$T/k.cyr"
    build k
    if [ "$rc" -ne 0 ]; then bad "$1: $2 — rc $rc: $(first k)"; return; fi
    chmod +x "$T/k.bin"; x=0; "$T/k.bin" > /dev/null 2>&1 || x=$?
    if [ "$x" -eq "$3" ]; then ok "$1: $2 (exit $x)"; else bad "$1: $2 — exit $x, want $3"; fi
}
KNOWN='the derives are Serialize, Deserialize, accessors and Debug'
S='struct P { a; b; }\nsyscall(60, 7);\n'
USE='fn m(): i64 { var p: P; P_set_a(&p, 40); P_set_b(&p, 2); return P_a(&p) + P_b(&p); }\nsyscall(60, m());\n'

echo "U — an unknown word"
refused U1 "a misspelt word above a struct" \
    "error:<source>:2:9: #derive: unknown word 'Sreialize' -- $KNOWN" "var z = 1;\n#derive(Sreialize)\n$S"
mkdir -p "$T/inc"
printf 'var n = 1;\n#derive(Serialize, names = "a")\nenum F { FA; FB; }\n' > "$T/inc/n.cyr"
printf 'var i = 1;\n\n  #derive(Srialize)\nstruct Q { z; }\n' > "$T/inc/u.cyr"
refused U2 "one in an included file, at that file's line" \
    "error:inc/u.cyr:3:11: #derive: unknown word 'Srialize' -- $KNOWN" 'include "inc/u.cyr"\nsyscall(60, 7);\n'
refused U3 "one stacked below a known derive" \
    "error:<source>:3:9: #derive: unknown word 'accesors' -- $KNOWN" "#derive(accessors)\n# a comment\n#derive(accesors)\n$S"
refused U4 "one above a fn" \
    "error:<source>:1:9: #derive: unknown word 'Foo' -- $KNOWN" '#derive(Foo)\nfn f() { return 1; }\nsyscall(60, 7);\n'
refused U5 "one on the last line, with no newline" \
    "error:<source>:2:9: #derive: unknown word 'serialize' -- $KNOWN" 'syscall(60, 7);\n#derive(serialize)'
refused U6 "one in a derived struct's body" \
    "error:<source>:4:11: #derive: unknown word 'Foo' -- $KNOWN" '#derive(accessors)\nstruct P {\n    a;\n  #derive(Foo)\n    b; }\nsyscall(60, 7);\n'
refused U7 "a path, named whole" \
    "error:<source>:1:9: #derive: unknown word 'serde::Serialize' -- $KNOWN" "#derive(serde::Serialize)\n$S"

echo "O — an option no derive has"
for w in Serialize Deserialize accessors Debug; do
    col=$((10 + ${#w} + 1))
    case $w in Serialize) takes="writer, array, names, validate, strict, serde_floats and matrix" ;; Deserialize) takes="validate and strict" ;; Debug) takes=name ;; *) takes=none ;; esac
    refused O1 "an option of $w" \
        "error:<source>:1:$col: #derive($w): unknown option 'arry' (it takes $takes)" "#derive($w, arry)\n$S"
done
refused O4 "array on an enum" "error:<source>:2:1: #derive(Serialize, array) applies to a struct; E is an enum" \
    "var z = 1;\n#derive(Serialize, array)\nenum E { A; B; }\nsyscall(60, 7);\n"
refused O5 "... stacked on the line below" "error:<source>:1:1: #derive(Serialize, array) applies to a struct; E is an enum" \
    "#derive(Serialize)\n#derive(Serialize, array)\nenum E { A; B; }\nsyscall(60, 7);\n"
refused O6 "array given a value" "error:<source>:1:26: #derive(Serialize): expected ',' or ')' before '='" "#derive(Serialize, array = 3)\n$S"
refused O7 "array given twice" "error:<source>:1:27: #derive(Serialize): option 'array' is given twice" "#derive(Serialize, array, array)\n$S"
E3='enum E { EA; EB; EC; }\nsyscall(60, 7);\n'
nm() { refused "$1" "$2" "error:<source>:$3: #derive(Serialize, names): $4" "#derive(Serialize, names = $5)\n$E3"; }
nm N1 "a name short" 1:29 "2 names for 3 variants of E -- one each, in order" '"a, b"'
nm N1 "one name" 1:29 "1 name for 3 variants of E -- one each, in order" '"a"'
nm N1 "a name over" 1:29 "4 names for 3 variants of E -- one each, in order" '"a, b, c, d"'
nm N1 "a trailing comma" 1:29 "4 names for 3 variants of E -- one each, in order" '"a, b, c,"'
nm N1 "none" 1:29 "0 names for 3 variants of E -- one each, in order" '""'
nm N2 "a name given twice" 1:35 "the name is given twice: a" '"a, b, a"'
nm N3 "an empty name" 1:31 "a name is empty" '"a,,c"'
nm N4 "a backslash" 1:33 "a name holds no backslash and no control byte" '"a, b\\\\tx, c"'
NQ="#derive(Serialize): names takes the variants' names in quotes: names = \"Solid, Liquid\""
refused N5 "no list" "error:<source>:1:25: $NQ" "#derive(Serialize, names)\n$E3"
refused N5 "no quotes" "error:<source>:1:28: $NQ" "#derive(Serialize, names = Solid)\n$E3"
refused N5 "no =" "error:<source>:1:26: $NQ" "#derive(Serialize, names \"a\")\n$E3"
refused N6 "on a struct" "error:<source>:1:1: #derive(Serialize, names) applies to an enum; P is a struct" "#derive(Serialize, names = \"a\")\n$S"
refused N7 "on two lines" "error:<source>:2:1: #derive(Serialize): option 'names' is given twice, on this line and on one above it" \
    "#derive(Serialize, names = \"a, b, c\")\n#derive(Serialize, names = \"a, b, c\")\n$E3"
refused N8 "in an included file, at its line" "error:inc/n.cyr:2:29: #derive(Serialize, names): 1 name for 2 variants of F -- one each, in order" \
    "include \"inc/n.cyr\"\nsyscall(60, 7);\n"
# the parser's own error, at its place: no count of the names, and (6.7.23's first cut) no crash
nb() { refused N9 "a body the parser refuses: $1" "error:<source>:$2" "#derive(Serialize, names = \"A, B\")\nenum E { $1 }\nvar r = 0;\n"; }
nb "X; Y = 1 2;" "2:19: expected identifier, got number 2"
nb "X; 5; Y;" "2:13: expected identifier, got number 5"
nb "X; ; ] Y" "2:13: expected identifier, got ';'"
CE="not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic"
nb "X; Y = ;" "2:17: $CE"
nb "X; Y = 1 + ;" "2:21: $CE"
VQ="validate takes the name of the fn that checks a decoded struct: validate = T_check"
refused V1 "validate with no name" "error:<source>:1:30: #derive(Deserialize): $VQ" "#derive(Deserialize, validate)\n$S"
refused V1 "... with nothing behind the =" "error:<source>:1:30: #derive(Serialize): $VQ" "#derive(Serialize, validate =)\n$S"
refused V2 "a string" "error:<source>:1:33: #derive(Deserialize): $VQ" "#derive(Deserialize, validate = \"P_check\")\n$S"
refused V2 "a number" "error:<source>:1:33: #derive(Deserialize): $VQ" "#derive(Deserialize, validate = 3)\n$S"
refused V2 "a module's path (a call writes net_check)" "error:<source>:1:33: #derive(Deserialize): $VQ" "#derive(Deserialize, validate = net.check)\n$S"
refused V3 "a call" "error:<source>:1:40: #derive(Deserialize): expected ',' or ')' before '('" "#derive(Deserialize, validate = P_check(p))\n$S"
refused V4 "on two lines" "error:<source>:2:1: #derive(Serialize): option 'validate' is given twice, on this line and on one above it" \
    "#derive(Deserialize, validate = f)\n#derive(Serialize, validate = f)\n$S"
refused V5 "on an enum" "error:<source>:1:1: #derive(Deserialize, validate) applies to a struct or an \`enum E: union\`; E is a plain enum" "#derive(Deserialize, validate = f)\n$E3"
refused V5 "... Serialize's" "error:<source>:1:1: #derive(Serialize, validate) applies to a struct or an \`enum E: union\`; E is a plain enum" "#derive(Serialize, validate = f)\n$E3"
refused V6 "beside writer" "error:<source>:1:1: #derive: writer and validate contradict each other on P -- the first asks for no reader, the second checks what one decoded" \
    "#derive(Serialize, validate = f)\n#derive(Serialize, writer)\n$S"
refused F1 "serde_floats on an enum" "error:<source>:1:1: #derive(Serialize, serde_floats) applies to a struct or an \`enum E: union\`; E is a plain enum" "#derive(Serialize, serde_floats)\n$E3"
refused F2 "as an option of Deserialize" "error:<source>:1:22: #derive(Deserialize): unknown option 'serde_floats' (it takes validate and strict)" "#derive(Deserialize, serde_floats)\n$S"
refused F3 "with a value" "error:<source>:1:33: #derive(Serialize): expected ',' or ')' before '='" "#derive(Serialize, serde_floats = 1)\n$S"
MQ="matrix takes a block's field and its two counts': matrix = cov(rows, cols)"
MS="struct Mx { cov; rows; cols; s: Str; n: i8; f: f64; a: i64[2]; p: *i64; d: *Str; w: **f64; g: *Vec<f64>; c: *fn(i64): *f64; b: *fn; }\nsyscall(60, 7);\n"
refused M1 "matrix with no value" "error:<source>:1:26: #derive(Serialize): $MQ" "#derive(Serialize, matrix)\n$MS"
refused M1 "... a block alone" "error:<source>:1:32: #derive(Serialize): $MQ" "#derive(Serialize, matrix = cov)\n$MS"
refused M2 "one count" "error:<source>:1:37: #derive(Serialize): $MQ" "#derive(Serialize, matrix = cov(rows))\n$MS"
refused M2 "... three" "error:<source>:1:43: #derive(Serialize): $MQ" "#derive(Serialize, matrix = cov(rows, cols, n))\n$MS"
refused M2 "... a number" "error:<source>:1:39: #derive(Serialize): $MQ" "#derive(Serialize, matrix = cov(rows, 3))\n$MS"
refused M3 "a block that is no field" "error:<source>:1:29: #derive(Serialize, matrix): 'cv' of Mx is no field of it" "#derive(Serialize, matrix = cv(rows, cols))\n$MS"
refused M3 "... a count, on a second line" "error:<source>:2:39: #derive(Serialize, matrix): 'col' of Mx is no field of it" \
    "#derive(Serialize, writer)\n#derive(Serialize, matrix = cov(rows, col))\n$MS"
for w in s n f a d w g c b; do
    refused M4 "a block that holds none ($w)" "error:<source>:1:29: #derive(Serialize, matrix): '$w' of Mx holds no block -- it is a *T, T one of i8..i64, u8..u64, f64, f32, bool or a struct #derive'd above, or an untyped field (of f64)" \
        "#derive(Serialize, matrix = $w(rows, cols))\n$MS"
done
for w in s f a p d c b; do
    refused M5 "a count that holds none ($w)" "error:<source>:1:33: #derive(Serialize, matrix): '$w' of Mx is no integer field, and holds no count" \
        "#derive(Serialize, matrix = cov($w, cols))\n$MS"
done
refused M6 "a block of two matrices" "error:<source>:1:55: #derive(Serialize, matrix): 'cov' of Mx is a matrix's block already" \
    "#derive(Serialize, matrix = cov(rows, cols), matrix = cov(cols, rows))\n$MS"
refused M7 "a block for a count" "error:<source>:1:33: #derive(Serialize, matrix): 'cov' of Mx is a matrix's block, and no count" \
    "#derive(Serialize, matrix = cov(cov, cols))\n$MS"
refused M7 "... another matrix's" "error:<source>:1:39: #derive(Serialize, matrix): 'p' of Mx is a matrix's block, and no count" \
    "#derive(Serialize, matrix = cov(rows, p), matrix = p(rows, cols))\n$MS"
refused M8 "as an option of Deserialize" "error:<source>:1:22: #derive(Deserialize): unknown option 'matrix' (it takes validate and strict)" "#derive(Deserialize, matrix = cov(rows, cols))\n$MS"
refused M9 "on an enum" "error:<source>:1:1: #derive(Serialize, matrix) applies to a struct; E is an enum" "#derive(Serialize, matrix = a(b, c))\n$E3"
refused O2 "two derives in one line" \
    "error:<source>:1:20: #derive(Serialize): one derive a line -- write #derive(accessors) on a line of its own" \
    "#derive(Serialize, accessors)\n$S"
refused O3 "a ',' with nothing behind it" \
    "error:<source>:1:19: #derive(Serialize): no option after the ','" "#derive(Serialize,)\n$S"

echo "P — a line of another shape"
refused P1 "no word" "error:<source>:1:9: #derive: no word in the parentheses -- $KNOWN" "#derive()\n$S"
refused P2 "a word and its option with no ','" \
    "error:<source>:1:19: #derive(Serialize): expected ',' or ')' before 'writer'" "#derive(Serialize writer)\n$S"
refused P3 "a bracket behind the word" \
    "error:<source>:1:18: #derive(accessors): expected ',' or ')' before '('" "#derive(accessors(x))\n$S"
refused P4 "no ')' on the line" \
    "error:<source>:1:1: #derive: no ')' closes it on its line: '#derive(Serialize'" "#derive(Serialize  \n$S"
refused P5 "no ')' before the end of the file" \
    "error:<source>:2:1: #derive: no ')' closes it on its line: '#derive(Serialize'" 'syscall(60, 7);\n#derive(Serialize'

echo "I — a known derive inside a derived declaration"
IN='-- a derive stands above the declaration it applies to'
refused I1 "in the entry file's" \
    "error:<source>:4:5: #derive(Serialize) inside the declaration of P $IN" '#derive(accessors)\nstruct P {\n    a;\n    #derive(Serialize)\n    b; }\nsyscall(60, 7);\n'
printf '#derive(accessors)\nstruct Q {\n#derive(accessors)\n    y; }\n' > "$T/inc/b.cyr"
refused I2 "in an included file's" \
    "error:inc/b.cyr:3:1: #derive(accessors) inside the declaration of Q $IN" 'include "inc/b.cyr"\nsyscall(60, 7);\n'
printf '#derive(accessors)\nstruct \n#derive(accessors)\nQ { y; }\n' > "$T/inc/h.cyr"
refused I3 "between 'struct' and the name" \
    "error:inc/h.cyr:3:1: #derive(accessors) inside the declaration of the type below it $IN" 'include "inc/h.cyr"\nsyscall(60, 7);\n'
printf '#derive(Serialize)\nenum E { A = (1 +\n#derive(accessors)\n  1); B = 5; }\n' > "$T/inc/v.cyr"
refused I4 "inside an enum member's value" \
    "error:inc/v.cyr:3:1: #derive(accessors) inside the declaration of E $IN" 'include "inc/v.cyr"\nsyscall(60, 7);\n'

echo "C — what stays a comment"
# <row> <what> <line> <its twin with a space>: both compile, to the same bytes
twin() {
    printf "%b\n$S" "$4" > "$T/w.cyr"; build w; wrc=$rc
    printf "%b\n$S" "$3" > "$T/c.cyr"; build c
    if [ "$wrc" -ne 0 ]; then bad "$1: $2 — the twin does not compile: $(first w)"
    elif [ "$rc" -ne 0 ]; then bad "$1: $2 — rc $rc: $(first c)"
    elif [ ! -s "$T/w.bin" ]; then bad "$1: $2 — the twin compiled to nothing"
    elif cmp -s "$T/w.bin" "$T/c.bin"; then ok "$1: $2"
    else bad "$1: $2 — its bytes are not the comment's"; fi
}
runs C1 "a space after the '#'" 7 "# derive(Sreialize)\n$S"
twin C2 "text glued to the ')' of a known derive" '#derive(Serialize)x note' '# derive(Serialize)x note'
twin C2 "text glued to the ')' of an unknown one" '#derive(Foo)x note' '# derive(Foo)x note'
twin C2 "text glued to the ')' of one with an option" '#derive(Serialize, arry), in prose' '# derive(Serialize, arry), in prose'
twin C3 "the bare word in prose" '#derive lines are read here' '# derive lines are read here'
twin C3 "a blank before the '('" '#derive (Serialize)' '# derive (Serialize)'
runs C4 "a line inside a string" 7 'var s = "x\n#derive(Foo)\ny";\nsyscall(60, 7);\n'
runs C5 "an arm the conditional does not take" 7 '#ifdef NOPE\n#derive(Foo)\n#endif\nsyscall(60, 7);\n'

echo "K — what is read"
runs K1 "blanks inside the parentheses" 42 "#derive( accessors\t)\nstruct P { a; b; }\n$USE"
runs K2 "text behind the ')' after a blank" 42 "#derive(accessors) the pair's\nstruct P { a; b; }\n$USE"
runs K3 "CRLF lines" 42 "#derive(accessors)\r\nstruct P { a; b; }\r\n$USE"

echo "T — the tools"
tool() { # <name> <source>: compiled from this tree into $T/<name>
    if ! "$CC" < "$2" > "$T/$1" 2> "$T/$1.err" || [ "$(wc -c < "$T/$1")" -lt 20000 ]; then
        bad "T0: $2 does not build: $(first "$1")"; return 1
    fi
    chmod +x "$T/$1"
}
if tool api programs/cyrius_api_surface.cyr; then
    mkdir -p "$T/proj/src" "$T/proj/lib"
    snap() { printf '%b' "$1" > "$T/proj/src/m.cyr"; ( cd "$T/proj" && ../api --update --scope=project --snapshot=../m.snap ) > /dev/null 2>&1; paste -sd' ' - < "$T/m.snap"; }
    g=$(snap '#derive(accessors)\nstruct P { a; }\nfn k() { return 1; }\n')
    if [ "$g" = "m::P_a/1 m::P_set_a/2 m::k/0" ]; then ok "T1: api-surface lists a known derive's fns"; else bad "T1: api-surface lists '$g'"; fi
    for l in '#derive(accessors)\n#derive(accesors)' '#derive(Foo)\n#derive(accessors)' '#derive(accessors, arry)'; do
        g=$(snap "$l\nstruct P { a; }\n#derive(accessors)\nstruct Q { z; }\nfn k() { return 1; }\n")
        if [ "$g" = "m::Q_set_z/2 m::Q_z/1 m::k/0" ]; then ok "T2: api-surface lists nothing of a declaration whose derive is refused ($l), and the next one's"
        else bad "T2: api-surface with '$l' lists '$g'"; fi
    done
fi
if tool doc programs/cyrdoc.cyr; then
    entry() { printf '%b' "$1" > "$T/d.cyr"; "$T/doc" "$T/d.cyr" 2> /dev/null | awk 'found && NF { print; exit } /f\(/ { found = 1 }'; }
    g=$(entry '# the doc\n#derive(accessors, arry)\npub fn f(): i64 { return 1; }\n')
    if [ "$g" = "the doc" ]; then ok "T3: cyrdoc steps over a #derive(..) line, a refused one too"; else bad "T3: cyrdoc's doc is '$g'"; fi
    g=$(entry '#derive(Serialize)x note\npub fn f(): i64 { return 1; }\n')
    if [ "$g" = "derive(Serialize)x note" ]; then ok "T4: cyrdoc reads a comment as one"; else bad "T4: cyrdoc's doc is '$g'"; fi
fi
cat > "$T/walk.src" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "cbt/srcscan.cyr"
fn run(): i64 {
    alloc_init();
    var b[4096];
    var n = 0;
    var r = 1;
    while (r > 0) { r = syscall(0, 0, &b + n, 4095 - n); if (r > 0) { n = n + r; } }   # a pipe may hand it over in parts
    store8(&b + n, 0);
    _src_blank_noncode(&b, n);
    var w: *SrcWalk = _src_walk(&b, n);
    while (_src_next(w) == 1) { if (w.kind == SRC_DECL_STRUCT) { print_num(_src_derives(w)); println(""); } }
    return 0;
}
syscall(60, run());
EOF
if tool walk "$T/walk.src"; then
    g=$(printf '#derive(accessors)\n#derive(Serialize) x\nstruct A { a; }\n #derive( Deserialize )\npub struct B { b; }\n' | "$T/walk" | paste -sd' ' -)
    if [ "$g" = "5 2" ]; then ok "T5: the walk notes the derives above each struct"; else bad "T5: the walk says '$g', want '5 2'"; fi
    g=$(printf '#derive(Serialize, writer)\n#derive(accessors)\nstruct A { a; }\n#derive(Serialize)\nstruct B { b; }\n' | "$T/walk" | paste -sd' ' -)
    if [ "$g" = "261 1" ]; then ok "T5: and their options"; else bad "T5: the walk says '$g', want '261 1'"; fi
    g=$(printf '#derive(Foo)\nstruct A { a; }\n#derive(accessors)x note\nstruct B { b; }\n#derive(accessors, arry)\nstruct C { c; }\n' | "$T/walk" | paste -sd' ' -)
    if [ "$g" = "0 0 0" ]; then ok "T6: and no refused line, no comment"; else bad "T6: the walk says '$g', want '0 0 0'"; fi
fi

if [ "$rows" -lt 106 ]; then echo "FAIL: derive_options_refused — only $rows rows ran (floor 106)"; exit 1; fi
if [ "$fails" -ne 0 ]; then echo "FAIL: derive_options_refused — $fails of $rows rows red"; exit 1; fi
echo "PASS: derive_options_refused — $rows rows: a #derive(..) line the compiler does not know stops the build and names the word; the tools read the same lines"
