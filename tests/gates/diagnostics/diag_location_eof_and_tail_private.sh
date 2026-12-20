#!/bin/sh
# diag_location_eof_and_tail_private.sh — 6.6.17. Two diagnostics that did not name the place
# they describe, unlike every other one (`<file>:line:col`):
#
#   P  the `private` error for a TAIL call. `return pv(x);` on line 3, with `pv` private to an
#      included file, was reported at 4:1 — the `}` below it — because `_vis_check` read the
#      cursor, which a tail call has already moved past `);`. 6.6.16's C9 fixed the same
#      mislocation for `#deprecated`; `private` now takes the same call-site token.
#   E  `expected '}', got end of file`. The EOF token carried the lexer's line at the end of the
#      buffer, one past the last file-map span, so `fn outer() { var x = 1;` (one line) said
#      `error:3:24:` with no `<source>:`, and an unterminated fn in an included file said
#      `error:6:1:` with a `#@file` marker as its excerpt. It now sits just past the last byte
#      of real source (trailing whitespace and `#@` marker lines skipped).
#
# Each row asserts the exact `<file>:line:col` head; row F (anti-vacuous) requires every
# `error:` line any row printed to carry a file name. Run through x86 and the tree's aarch64
# cross compiler (the frontend is shared; this pins that it stays shared).
# RED on the slot-open compiler (4a37046b, x86): P1, P3, E1, E2, E3, E4 and F; P2 is the control.
#   E5 / E6 (6.7.14, issues/archived/2026-10-08-diagnostic-cascades-and-locationless-eof-errors.md) — a missing
#      `}` with two / three blocks open: the inner block's error stepped past the EOF token, and every
#      outer block's "expected '}', got end of file" read the slot after it — `error:0:1:`, no file, no
#      excerpt (`_err_head_at` / `_err_excerpt` clamp to the EOF token now). Each of the 2 / 3 errors is
#      at the EOF token's own place, with its excerpt. RED on 87ef0dd9: E5, E6 and F.
#   P1-P3 excerpt (6.7.21, met in the fe lane's F1) — the `private` error printed its head alone, no source line
#      and caret, where every other error carries them (v6.4.60's format; 6.7.17's "as every error has"): a call
#      (stamped and deferred, `_vis_check` / `_vis_report_late`) and a global's read (`_vis_check_var`) now print
#      the excerpt. Each P row wants its line's text and a caret. RED on the lane's 2b541fca9: P1-P3 (no excerpt).
#   P7 (6.8.0) — the late sweep's report (`_vis_report_late`), which the P1-P3 note above names and no row reached: a
#      refused program whose missing `;` makes pass 1 step over the private fn. GREEN on 6.7.24 (a regression row); its
#      mutants are the late path's own head and excerpt.
#   P4-P6 (6.7.21, met with P1-P3) — a private GLOBAL's refusal named the cursor, which the resolution had moved past
#      the name: `return pg + 1;` at the `+` (3:15), `var q: P = gs;` at the `=`, `gs.b` at the `.`. It names the
#      global's own token now (`_gref_ti`, the `#deprecated` warning's `_gdep_near`). RED on the lane's 73aa67da6:
#      P4-P6 (the x86 legs; the aarch64 cross is built from the tree).
#
# The mutants (6.7.22): each location read from the cursor again, each excerpt dropped, a forward call let through,
# the EOF token back at the buffer's end or on a marker line, and the clamp gone.
# mutant: tail_at_cursor src/frontend/parse/fn/call.cyr _vis_check "_err_head_at(S, ti);" => "_err_head(S);" -> "P1 cycc"
# mutant: forward_open src/frontend/parse/fn/call.cyr _vis_check "if (GFFI(S, fi) == 0) {" => "if (L64(_fnt_offsets + fi * 8) < 0) { return 0; } if (GFFI(S, fi) == 0) {" -> "P3 cycc: rc 0"
# mutant: call_no_excerpt src/frontend/parse/fn/call.cyr _vis_check "_err_excerpt_at(S, ti);" => "" -> "P2 cycc: the excerpt does not show"
# mutant: late_at_cursor src/frontend/parse/fn/call.cyr _vis_report_late "_err_head_at(S, ti);" => "_err_head(S);" -> "P7 cycc"
# mutant: late_no_excerpt src/frontend/parse/fn/call.cyr _vis_report_late "_err_excerpt_at(S, ti);" => "" -> "P7 cycc: the excerpt does not show"
# mutant: global_at_cursor src/frontend/parse/types/lookup.cyr _vis_check_var "var ti = _gref_ti(S, noff);" => "var ti = GTI(S);" -> "P4 cycc"
# mutant: global_no_excerpt src/frontend/parse/types/lookup.cyr _vis_check_var "_err_excerpt_at(S, ti);" => "" -> "P6 cycc: the excerpt does not show"
# mutant: eof_line_past_end src/frontend/lex/string.cyr _lex_eof_tok "SCLINE(S, sv - nl);" => "" -> "E1 cycc"
# mutant: eof_on_a_marker src/frontend/lex/string.cyr _lex_eof_last "q = ls - 1;" => "return q;" -> "E3 cycc"
# mutant: eof_not_clamped src/common/util.cyr _err_ti "if (ti >= n) { return n - 1; }" => "" -> "E6 cycc"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: diag_location_eof_and_tail_private: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: diag_location_eof_and_tail_private: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: diag_location_eof_and_tail_private: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
"$CC" < src/main_aarch64.cyr > "$D/xa64" 2>/dev/null && chmod +x "$D/xa64" \
  || { echo "FAIL: diag_location_eof_and_tail_private: could not build src/main_aarch64.cyr"; exit 1; }
cd "$D" || exit 1
fail=0; rows=0
bad() { echo "  FAIL: diag_location_eof_and_tail_private $1"; fail=$((fail + 1)); }

printf 'private\nfn pv(x): i64 { return x + 1; }\n' > pv.cyr
# P1 tail + P2 non-tail, callee stamped before the caller
printf 'include "pv.cyr"\nfn f(x): i64 {\n    return pv(x);\n}\nfn g(x): i64 {\n    var r = pv(x);\n    return r;\n}\nvar a = f(1) + g(1);\n' > p1.cyr
# P3 a forward call: the caller is parsed before the private file is included. Pass 1 stamps the callee, so the call
# is judged where it stands; the sweep that re-judges one at the end of the parse (`_vis_report_late`) is not reached by it.
printf 'fn f(x): i64 {\n    return pv(x);\n}\ninclude "pv.cyr"\nvar a = f(1);\n' > p3.cyr
# P7 (6.8.0) the sweep's own report: a forward call to a private fn pass 1 never stamped. The one shape measured to get
# there is a refused program — a statement missing its `;` just above the fn, which pass 1's tail walk steps over (a
# `;`-less `#assert` or `#pe_import` did the same to a VALID program until 6.8.0, D4). Its head and excerpt are the call's.
printf 'private\nvar a = 1;\na = 2\nfn pl(x): i64 { return x + 1; }\n' > pl.cyr
printf 'fn f(x): i64 {\n    return pl(x);\n}\ninclude "pl.cyr"\nvar b = f(1);\n' > p7.cyr
# P4-P6 a private GLOBAL's reads: an operand, a whole-struct copy, a field's base
printf 'private\npublic struct P { a; b; }\nvar pg = 5;\nvar gs = P { 1, 2 };\n' > pg.cyr
printf 'include "pg.cyr"\nfn f(): i64 {\n    return pg + 1;\n}\nfn g(): i64 {\n    var q: P = gs;\n    return q.a;\n}\nfn h(): i64 {\n    return gs.b;\n}\nvar a = f() + g() + h();\n' > p4.cyr
printf 'fn outer() { var x = 1;\n' > e1.cyr
printf 'fn outer() { var x = 1;' > e2.cyr
printf 'fn pq(): i64 { return 1; }\nfn outer() { var x = 1;\n' > inc.cyr
printf 'include "inc.cyr"\n' > e3.cyr
printf 'include "inc.cyr"\nvar z = 1;\n' > e4.cyr
printf 'fn main() {\n    var x = 0;\n    if (x == 0) {\n        x = 1;\n' > e5.cyr
printf 'fn main() {\n    var x = 0;\n    if (x == 0) {\n        while (x < 1) {\n        x = 1;\n' > e6.cyr

# row <label> <compiler> <file> <expected error head, after `error:`> [<excerpt text>]
row() {
  rows=$((rows + 1))
  rc=0; "$2" < "$3" > o 2> e || rc=$?
  cat e >> all.err
  [ "$rc" -ne 0 ] || { bad "$1: rc 0, expected a refusal"; return; }
  grep -qF "error:$4" e || { bad "$1: no 'error:$4' — got: $(grep -m1 '^error' e)"; return; }
  if [ -n "${5:-}" ]; then
    grep -qF -- "$5" e || { bad "$1: the excerpt does not show '$5'"; return; }
    grep -Eq '^ +\^$' e || bad "$1: no caret line under the excerpt"
  fi
}
# every <label> <compiler> <file> <n> <head> <excerpt>: exactly n errors, each `error:<head>` with its excerpt
every() {
  rows=$((rows + 1))
  rc=0; "$2" < "$3" > o 2> e || rc=$?
  cat e >> all.err
  [ "$rc" -ne 0 ] || { bad "$1: rc 0, expected a refusal"; return; }
  ne=$(grep -c '^error' e || true)
  nh=$(grep -cF "error:$5" e || true)
  nx=$(grep -cF -- "$6" e || true)
  [ "$ne" -eq "$4" ] && [ "$nh" -eq "$4" ] && [ "$nx" -eq "$4" ] \
    || bad "$1: $ne error(s), $nh at 'error:$5', $nx excerpt(s) — want $4 each: $(grep '^error' e | tr '\n' ' ')"
}
for cc in "$CC" "$D/xa64"; do
  l=$(basename "$cc")
  row "P1 $l" "$cc" p1.cyr "<source>:3:15: 'pv' is private to its file" "    return pv(x);"
  row "P2 $l" "$cc" p1.cyr "<source>:6:16: 'pv' is private to its file" "    var r = pv(x);"
  row "P3 $l" "$cc" p3.cyr "<source>:2:15: 'pv' is private to its file" "    return pv(x);"
  row "P7 $l" "$cc" p7.cyr "<source>:2:15: 'pl' is private to its file" "    return pl(x);"
  row "P4 $l" "$cc" p4.cyr "<source>:3:12: 'pg' is private to its file" "    return pg + 1;"
  row "P5 $l" "$cc" p4.cyr "<source>:6:16: 'gs' is private to its file" "    var q: P = gs;"
  row "P6 $l" "$cc" p4.cyr "<source>:10:12: 'gs' is private to its file" "    return gs.b;"
  row "E1 $l" "$cc" e1.cyr "<source>:1:24: expected '}', got end of file" "fn outer() { var x = 1;"
  row "E2 $l" "$cc" e2.cyr "<source>:1:24: expected '}', got end of file" "fn outer() { var x = 1;"
  row "E3 $l" "$cc" e3.cyr "inc.cyr:2:24: expected '}', got end of file" "fn outer() { var x = 1;"
  row "E4 $l" "$cc" e4.cyr "<source>:2:11: expected '}', got end of file" "var z = 1;"
  every "E5 $l" "$cc" e5.cyr 2 "<source>:4:15: expected '}', got end of file" "        x = 1;"
  every "E6 $l" "$cc" e6.cyr 3 "<source>:5:15: expected '}', got end of file" "        x = 1;"
done
# F — anti-vacuous: no error line anywhere above lacks its file
if grep -E '^error:[0-9]' all.err > /dev/null; then bad "F: an error line has no file name: $(grep -m1 -E '^error:[0-9]' all.err)"; fi
grep -q '#@file' all.err && bad "F: a preprocessor marker was shown as a source excerpt"
[ "$rows" -ge 26 ] || bad "only $rows rows ran"

if [ "$fail" -ne 0 ]; then echo "FAIL diag_location_eof_and_tail_private: $fail of $rows row(s) red"; exit 1; fi
echo "PASS diag_location_eof_and_tail_private: $rows rows — a tail call's private error names its own line (backward and forward) and every private error shows its source line and caret, a private global's at its own name (6.7.21), and end of file is reported at <file>:line:col just past the last source byte (with or without a final newline, inside an include; every block a missing \`}\` leaves open, 6.7.14), x86 + aarch64 cross"
exit 0
