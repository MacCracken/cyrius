#!/bin/sh
# tests/gates/frontend/lexer_errors_name_file_line.sh — 6.6.10
#
# The LEXER refuses every byte that begins no token, and every lexer error names
# `<file>:<line>:<col>` — the same head the parser's diagnostics carry.
#
# AXIS 1 — ⛔ the dropped-at-sign lexer bug. The `@` arm (v5.6.3) skipped any `@` that did not spell `@unsafe`,
# and the silent broken-input bug's stray-byte sweep (v6.1.35) never touched it: `return @@@;` compiled and
# returned 0, `5 @- 3` was 2, `@y` was y, `a @* 2` was a*2, and `cyrius lint` passed all
# of it. Every shape below must now exit 1 with `unexpected character (0x40)`.
# AXIS 2 — ANTI-VACUOUS: `@unsafe` is still a block, and still runs.
# AXIS 3 — the location. Lexer errors printed `error:<N>:` with N the raw EXPANDED line
# (marker lines and included bodies counted) and no file and no column: `$` on line 1 of
# a one-line file said `error:2:`. A defect inside an INCLUDED file must name that file.
#
# MUTATION PROOF (6.6.10):
#   * restore `p = p + 1;` in lex.cyr's `@` arm in place of `_lex_stray(S, p, c);`
#     -> axis 1 RED (every `@` shape compiles, rc 0); axes 2-3 green.
#   * make `_lex_err_head` print `PRNUM(GCLINE(S))` instead of FM_LOOKUP + column
#     -> axes 1, 3 and 4 RED on every row.
#   * in lex/pp/macro.cyr PP_DEFINE, pass `ERR_MSG(S, ...)` back instead of `_pp_err_at`
#     -> axis 5 RED (`error:0:1:` is back).
#   * (6.6.11) drop the `if (sc == 10) SCLINE(...)` in LEX's string loop -> axis 6 RED
#     (ml_undef/ml_dollar/ml_inc1/ml_private); drop the `ec == 10` arm's SCLINE -> ml_bslf RED;
#     drop the `SCLINE(S, sline)` before the string's ADDTOK -> ml_strtok RED; restore the
#     escape fallthrough `store8(.., ec)` -> str_bad_esc/str_bad_esc2/ml_esc RED.
#   * (6.6.12) restore `if (p >= bl) { sgo = 0; }` at the head of LEX's string loop
#     -> str_unterm* RED; drop `SCLINE(S, sline)` from `_lex_unterm_str` -> str_unterm_ml
#     RED (names line 4); drop `&& p + 1 < bl` from the escape arm -> str_unterm_bs RED.
#     Make `_lex_str_lf` skip its `_lex_fmark_line` test -> str_unterm_inc* RED (the
#     literal runs on into the resume marker and the error names the main file); make
#     `_lex_fmark_line` match only the `#@file "` prefix -> the fmark_str rows RED.
#   * (6.7.20) drop LEXDEC's `_lex_exp_chk` calls -> axis 7 RED (14 rows: the old warning +
#     "got identifier 'e'"); drop only the `dot` = 1 call -> exp_cdot RED; drop only the call
#     after the fraction loop -> exp_frac / exp_fneg RED.
# mutant: char_newline_line src/frontend/lex/lex.cyr LEX "if (c0 == 10) { SCLINE(S, GCLINE(S) + 1); }" => "" -> "ml_char: names"
# AXIS 7 — an exponent literal (`1e-14`, `1.5e3`, `2E+3`, `1.e5`) is one lexer error naming the form.
# AXIS 4 — the char/string-literal error sites, each by file:line:col (6.6.11: plus the
#   unknown string escape, and the accepted `\<LF>` / `\<CR><LF>` escapes).
# AXIS 6 — a newline inside a string literal advances the line (6.6.11).
# AXIS 5 — the preprocessor's flag-table cap printed `error:0:1:` (ERR_MSG reads the token
# cursor, and no token exists yet); it names the #define's file:line:col now.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: lexer_errors_name_file_line — $CC not built"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: lexer_errors_name_file_line: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}
# refused <name> <printf-fmt> <want-rc> <want-stderr-substring>  (compiled from $T, stdin)
refused() {
    printf '%b' "$2" > "$T/$1.cyr"
    rc=0
    ( cd "$T" && "$CC" < "$T/$1.cyr" > "$T/$1.out" 2> "$T/$1.err" ) || rc=$?
    check "$1: exits 1" 1 "$rc"
    check "$1: names '$3'" yes "$(grep -qF -- "$3" "$T/$1.err" && echo yes || echo no)"
    check "$1: emits no binary" 0 "$(wc -c < "$T/$1.out" | tr -d ' ')"
}

echo "axis 1 — ⛔ the dropped-at-sign lexer bug: a stray '@' is refused, not dropped:"
refused at_triple  'fn f(): i64 { return @@@; }\nvar r = f();\nsyscall(60, r);\n'   'error:<source>:1:22: unexpected character (0x40)'
refused at_single  'fn f(): i64 { return @; }\nvar r = f();\n'                        'error:<source>:1:22: unexpected character (0x40)'
refused at_minus   'var y = 5 @- 3;\nsyscall(60, y);\n'                               'error:<source>:1:11: unexpected character (0x40)'
refused at_prefix  'var y = 7;\nvar z = @y;\nsyscall(60, z);\n'                       'error:<source>:2:9: unexpected character (0x40)'
refused at_times   'var a = 3;\nvar b = a @* 2;\nsyscall(60, b);\n'                   'error:<source>:2:11: unexpected character (0x40)'
refused at_unsafe2 'fn f(): i64 { @@unsafe { return 1; } }\nvar r = f();\n'            'error:<source>:1:15: unexpected character (0x40)'
refused at_eof     'var a = @'                                                        'error:<source>:1:9: unexpected character (0x40)'

echo "axis 2 — ANTI-VACUOUS: @unsafe is still accepted, and runs:"
printf 'fn f(): i64 { @unsafe { return 3; } }\nsyscall(60, f());\n' > "$T/ok.cyr"
rc=0; "$CC" < "$T/ok.cyr" > "$T/ok" 2> "$T/ok.err" || rc=$?
check "@unsafe compiles" 0 "$rc"
chmod +x "$T/ok"
rc=0; "$T/ok" || rc=$?
check "@unsafe block runs (exit 3)" 3 "$rc"

echo "axis 3 — every lexer error names <file>:<line>:<col>:"
refused dollar     'var a = 1;\nvar b = $;\n'                                         'error:<source>:2:9: unexpected character (0x24)'
refused nonascii   'var a = 1;\nvar c = 1 \303\251;\n'                                'error:<source>:2:11: non-ASCII byte (0xc3) -- only ASCII allowed in source (UTF-8 ok in strings)'
mkdir -p "$T/inc"
printf 'fn h(): i64 {\n    return 1 @ 2;\n}\n' > "$T/inc/bad_inc.cyr"
refused in_include 'var a = 1;\ninclude "inc/bad_inc.cyr"\nvar r = h();\n'           'error:inc/bad_inc.cyr:2:14: unexpected character (0x40)'

echo "axis 4 — every char/string-literal error (16 sites) names <file>:<line>:<col>:"
# char literals point at the opening quote (col 9), string escapes at their backslash
# (col 10: `var t = "` is 9 bytes). Line 2 of 2 — 6.6.9 said `error:3:` for all of them.
L='var a = 1;\n'
refused ch_unterm     "${L}var c = '"                       "error:<source>:2:9: unterminated char literal"
refused ch_unterm_esc "${L}var c = '\\\\"                   "error:<source>:2:9: unterminated char escape"
refused ch_bad_esc    "${L}var c = '\\\\q';\n"              "error:<source>:2:9: unknown char escape"
refused ch_unterm2    "${L}var c = 'a"                      "error:<source>:2:9: unterminated char literal"
refused ch_multi      "${L}var c = 'ab';\n"                 "error:<source>:2:9: multi-byte char literal not supported"
refused x_short       "${L}var t = \"\\\\x1"                "error:<source>:2:10: \\x escape needs two hex digits"
refused x_bad1        "${L}var t = \"\\\\xZ1\";\n"          "error:<source>:2:10: \\x escape: bad hex digit"
refused x_bad2        "${L}var t = \"\\\\x1Z\";\n"          "error:<source>:2:10: \\x escape: bad hex digit"
refused ub_open       "${L}var t = \"\\\\u{12"              "error:<source>:2:10: \\u{...} escape: missing closing brace"
refused ub_bad        "${L}var t = \"\\\\u{1Z}\";\n"        "error:<source>:2:10: \\u{...} escape: bad hex digit"
refused ub_long       "${L}var t = \"\\\\u{1234567}\";\n"   "error:<source>:2:10: \\u{...} escape: > 6 hex digits"
refused ub_empty      "${L}var t = \"\\\\u{}\";\n"          "error:<source>:2:10: \\u{...} escape: no hex digits"
refused u4_short      "${L}var t = \"\\\\u12"               "error:<source>:2:10: \\u escape needs four hex digits"
refused u4_bad        "${L}var t = \"\\\\u12Z4\";\n"        "error:<source>:2:10: \\u escape: bad hex digit"
refused u_big         "${L}var t = \"\\\\u{110000}\";\n"    "error:<source>:2:10: \\u escape: codepoint > U+10FFFF"
refused u_surr        "${L}var t = \"\\\\uD800\";\n"        "error:<source>:2:10: \\u escape: surrogate codepoint not allowed"
# 6.6.11 — any other byte after `\` was stored verbatim with the backslash dropped (`"ab\q"`
# compiled to "abq"). Only the escapes in the guide's table are accepted.
refused str_bad_esc   "${L}var t = \"ab\\\\q\";\n"          "error:<source>:2:12: unknown string escape"
refused str_bad_esc2  "${L}var t = \"\\\\{\";\n"            "error:<source>:2:10: unknown string escape"
# 6.6.12 — a string literal still open at EOF ended SILENTLY, and the parser then said
# `expected ';', got end of file` (or `unexpected string`) at the CURRENT line: a literal
# opened on line 2 and running to EOF on line 4 was reported at 4. It is refused at the
# opening quote, on the line the literal started; a `\` as the very last byte escapes
# nothing (it used to read past the end of the source).
refused str_unterm    "${L}var t = \"abc"                  "error:<source>:2:9: unterminated string literal"
refused str_unterm_ml "${L}var t = \"ab\ncd\nef"           "error:<source>:2:9: unterminated string literal"
refused str_unterm_bs "${L}var t = \"abc\\\\"            "error:<source>:2:9: unterminated string literal"
refused str_unterm_bare "${L}\"abc"                         "error:<source>:2:1: unterminated string literal"
# ...and one left open at the end of an INCLUDED file, the usual shape in a `cyrius build`
# project. It ran on into the preprocessor's `#@file "<parent>" N` resume marker, closed
# on the marker's own quote, and the error then named the MAIN file -- with no file at
# all, or at a VALID literal after the include. It names the included file, at the
# opening quote, whether the body ends in a LF, in `\<LF>`, or in no newline at all.
printf 'var q = 2;\nvar s = "abc\n\n' > "$T/inc/unterm_inc.cyr"
printf 'var q = 2;\nvar s = "abc\\\n' > "$T/inc/unterm_bs.cyr"
printf 'var q = 2;\nvar s = "abc' > "$T/inc/unterm_nolf.cyr"
refused str_unterm_inc    'include "inc/unterm_inc.cyr"\nvar m = "hello";\nsyscall(60, 0);\n' "error:inc/unterm_inc.cyr:2:9: unterminated string literal"
refused str_unterm_inc2   'include "inc/unterm_inc.cyr"\nvar z = 1;\nvar w = 3;\n'            "error:inc/unterm_inc.cyr:2:9: unterminated string literal"
refused str_unterm_inc_bs 'include "inc/unterm_bs.cyr"\nvar m = "x";\n'                     "error:inc/unterm_bs.cyr:2:9: unterminated string literal"
refused str_unterm_inc_nl 'include "inc/unterm_nolf.cyr"\nvar m = "x";\n'                   "error:inc/unterm_nolf.cyr:2:9: unterminated string literal"
# ANTI-VACUOUS: a VALID multi-line string whose second line is `#@file ` and its closing
# quote is not a marker line, and still compiles (35 = '#').
printf 'var s = "ab\n#@file ";\nsyscall(60, load8(s + 3));\n' > "$T/fmark_str.cyr"
rc=0; "$CC" < "$T/fmark_str.cyr" > "$T/fmark_str" 2> "$T/fmark_str.err" || rc=$?
check "a string closed right after '#@file ' compiles" 0 "$rc"
chmod +x "$T/fmark_str"; rc=0; "$T/fmark_str" || rc=$?
check "...and keeps its bytes (load8 = '#' = 35)" 35 "$rc"
# ANTI-VACUOUS: `\<LF>` is an escape that KEEPS its LF (the v6.5.18 contract pinned by
# tests/gates/toolchain/cyrfmt_string_continuation.sh), and `\<CR><LF>` keeps both bytes.
printf 'var s = "ab\\\ncd";\nsyscall(60, load8(s + 2) + load8(s + 3));\n' > "$T/bslf.cyr"
rc=0; "$CC" < "$T/bslf.cyr" > "$T/bslf" 2> "$T/bslf.err" || rc=$?
check "\\<LF> in a string compiles" 0 "$rc"
chmod +x "$T/bslf"; rc=0; "$T/bslf" || rc=$?
check "\\<LF> keeps its LF (10 + 'c' = 109)" 109 "$rc"
printf 'var s = "ab\\\r\ncd";\nsyscall(60, load8(s + 2) + load8(s + 3));\n' > "$T/bscrlf.cyr"
rc=0; "$CC" < "$T/bscrlf.cyr" > "$T/bscrlf" 2> "$T/bscrlf.err" || rc=$?
check "\\<CR><LF> in a string compiles" 0 "$rc"
chmod +x "$T/bscrlf"; rc=0; "$T/bscrlf" || rc=$?
check "\\<CR><LF> keeps CR LF (13 + 10 = 23)" 23 "$rc"

echo "axis 6 — a newline INSIDE a string literal is a line (6.6.11):"
# The string loop stored a raw LF (and `\<LF>`) without bumping the line counter, so every
# later token was lexed one line HIGH per newline: diagnostics named the wrong line, then
# the wrong FILE (line 1 of the next include landed on its own marker line and printed a
# bare `error:4:12:`), and FM_FILEID — which reads the line — attributed a call to the
# wrong file, so a `private` fn was callable from outside it. src/frontend/parse/expr/callee.cyr
# carried such a literal, which put every diagnostic in backend/x86/fixup.cyr one line high.
refused ml_undef   'var s = "a\nb\nc";\nvar t = 1;\nvar u = zzz_undefined;\n'       "error:<source>:5:9: undefined variable 'zzz_undefined'"
refused ml_dollar  'var s = "a\nb";\nvar b = $;\n'                                    'error:<source>:3:9: unexpected character (0x24)'
refused ml_bslf    'var s = "a\\\nb";\nvar u = zzz;\n'                              "error:<source>:3:9: undefined variable 'zzz'"
refused ml_esc     'var s = "a\nb\\q";\n'                                          'error:<source>:2:2: unknown string escape'
# 6.8.2: a char literal's byte may be a newline too, and it was not counted: every later line was one LOW
refused ml_char    "var c = '\\n';\nvar u = zzz;\n"                                     "error:<source>:3:9: undefined variable 'zzz'"
refused ml_chartok "var s = 1 '\\n';\n"                                                 "error:<source>:1:11: expected ';', got number"
# the string token itself keeps its OPENING line, matching the column the head prints
refused ml_strtok  'var s = 1 "a\nb";\n'                                             "error:<source>:1:11: expected ';', got string"
printf 'var q = zzq;\n' > "$T/inc/ml_one.cyr"
refused ml_inc1    'var s = "a\nb";\ninclude "inc/ml_one.cyr"\n'                      "error:inc/ml_one.cyr:1:9: undefined variable 'zzq'"
printf 'private\nvar ms = "1\n2\n3\n4\n5";\nfn sec(): i64 { return 7; }\n' > "$T/inc/ml_priv.cyr"
printf 'var got = sec();\n' > "$T/inc/ml_user.cyr"
refused ml_private 'include "inc/ml_priv.cyr"\ninclude "inc/ml_user.cyr"\nsyscall(60, got);\n' "error:inc/ml_user.cyr:1:15: 'sec' is private to its file"

echo "axis 7 — an exponent literal is refused BY NAME, once, with no warning (6.7.20):"
# The guide has no exponent form. Through 6.7.19 `1e-14` lexed as `1` then IDENT `e`: the parser
# warned "an integer stored into an f64/f32 slot keeps its integer bits (write a float literal)"
# and then said "expected ';', got identifier 'e'" (`1.5e3`: "got identifier 'e3'"), and neither
# named the form. The lexer now stops at the literal's first byte with one error.
EXPM='exponent notation is not supported in literals - write the value positionally (1e-14 is 0.00000000000001)'
# exp_refused <name> <printf-fmt> <line:col>  — the error, and NOTHING else on stderr
exp_refused() {
    refused "$1" "$2" "error:<source>:$3: $EXPM"
    check "$1: the one diagnostic, no warning" 1 "$(grep -c -E '^(error|warning|note)' "$T/$1.err")"
}
# the reporter's case (issues/archived/2026-11-16-exponent-literal-diagnostic-never-says-exponent.md), an f64 slot
exp_refused exp_reporter 'fn main(): i64 {\n    var tol: f64 = 1e-14;\n    var big: f64 = 1.5e3;\n    return 0;\n}\n\nvar r = main();\n' 2:20
exp_refused exp_frac   "${L}var x: f64 = 1.5e3;\n"    2:14
exp_refused exp_upper  "${L}var x: f64 = 2E+3;\n"     2:14
exp_refused exp_int    "${L}var n = 1e5;\n"           2:9
exp_refused exp_fneg   "${L}var x: f64 = 2.25E-3;\n"  2:14
exp_refused exp_cdot   "${L}var x: f64 = 1.e5;\n"     2:14
exp_refused exp_sep    "${L}var n = 1_000e3;\n"       2:9
exp_refused exp_sep2   "${L}var n = 1e_5;\n"          2:9
exp_refused exp_zero   "${L}var n = 0e0;\n"           2:9
exp_refused exp_eof    "${L}var n = 1e5"              2:9
exp_refused exp_arg    "${L}syscall(60, 3e2);\n"      2:13
printf 'var q = 2;\nvar w: f64 = 4e-2;\n' > "$T/inc/exp_inc.cyr"
refused exp_in_include 'var a = 1;\ninclude "inc/exp_inc.cyr"\n' "error:inc/exp_inc.cyr:2:14: $EXPM"
# ANTI-VACUOUS: every neighbour of the form still compiles, and keeps its value — a hex `e`
# digit, a float, a tuple selector, fields and locals NAMED e / e5 / E3, a range bound named e5,
# and `1e` / `2e+` (an `e` with no digit is no exponent: the parser's own error, as before).
cat > "$T/exp_ok.cyr" <<'EOF'
struct P { e; e5; }
fn f(): i64 {
    var t: (i64, i64) = (3, 4);
    var p: P = P { 5, 6 };
    var e5 = 2;
    var E3 = 1;
    var h = 0x1e5;
    var x: f64 = 1.5;
    var s = 0;
    for i in 0..e5 { s = s + 1; }
    var y: f64 = x + x;
    if (f64_to(y) != 3) { return 99; }
    return h - 485 + t.1 * 10 + p.e + p.e5 + s + E3;
}
syscall(60, f());
EOF
rc=0; ( cd "$T" && "$CC" < "$T/exp_ok.cyr" > "$T/exp_ok" 2> "$T/exp_ok.err" ) || rc=$?
check "0x1e5 / 1.5 / t.1 / p.e / p.e5 / 0..e5 compile" 0 "$rc"
chmod +x "$T/exp_ok"; rc=0; "$T/exp_ok" || rc=$?
check "...and keep their values (0 + 40 + 5 + 6 + 2 + 1 = 54)" 54 "$rc"
refused exp_bare_e  "${L}var n = 1e;\n"   "error:<source>:2:10: expected ';', got identifier 'e'"
refused exp_bare_e2 "${L}var n = 2e+;\n"  "error:<source>:2:10: expected ';', got identifier 'e'"

echo "axis 5 — the preprocessor flag-table cap names the #define, not \`error:0:1:\`:"
# 16 slots shared with the builtin predefines, so 20 user #defines overflow on every
# target. The first refused one is whichever lands on slot 16; the row checks the SHAPE
# (a real file and a line inside the defines) and that 0:1 is gone.
: > "$T/ppcap.cyr"
i=0; while [ "$i" -lt 20 ]; do echo "#define PPLOC_D$i" >> "$T/ppcap.cyr"; i=$((i + 1)); done
echo 'var r = 0;' >> "$T/ppcap.cyr"
rc=0; "$CC" < "$T/ppcap.cyr" > /dev/null 2> "$T/ppcap.err" || rc=$?
check "20 #defines: refused" 1 "$rc"
check "no locationless error:0:1:" 0 "$(grep -c '^error:0:1:' "$T/ppcap.err" || true)"
check "names <source>:<line>:9 inside the defines" yes \
    "$(grep -qE '^error:<source>:(1[0-9]|20):9: too many preprocessor #define/flag entries' "$T/ppcap.err" && echo yes || echo no)"
# ERR_MSG also set the panic latch, so the FIRST real parse error after a refused #define
# was swallowed (6.6.9: only the cap errors printed). The pp report leaves the latch alone.
cp "$T/ppcap.cyr" "$T/ppcap2.cyr"
echo 'var x = 2 3;' >> "$T/ppcap2.cyr"
"$CC" < "$T/ppcap2.cyr" > /dev/null 2> "$T/ppcap2.err" || true
check "a parse error after the refused #defines is still reported" 1 \
    "$(grep -c "^error:<source>:22:11: expected ';', got number 3" "$T/ppcap2.err" || true)"
cp "$T/ppcap.cyr" "$T/inc/ppcap_inc.cyr"
printf 'var a = 1;\ninclude "inc/ppcap_inc.cyr"\n' > "$T/ppcap_main.cyr"
rc=0; ( cd "$T" && "$CC" < "$T/ppcap_main.cyr" > /dev/null 2> "$T/ppcap_inc.err" ) || rc=$?
check "20 #defines in an INCLUDED file: refused" 1 "$rc"
check "…named by the included file's own line" yes \
    "$(grep -qE '^error:inc/ppcap_inc.cyr:(1[0-9]|20):9: too many preprocessor' "$T/ppcap_inc.err" && echo yes || echo no)"

echo ""
if [ "$fails" = 0 ]; then
    echo "PASS: lexer_errors_name_file_line — stray bytes refused (the dropped-at-sign lexer bug), lexer errors name file:line:col"
    exit 0
fi
echo "FAIL: lexer_errors_name_file_line — $fails assertion(s) failed"
exit 1
