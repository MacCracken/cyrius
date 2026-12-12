#!/bin/sh
# tokname_every_emitted_token.sh — 6.7.14: every token number the lexer emits has a NAME, so a
# diagnostic whose cursor sits on it says what it is. TOKNAME (src/common/util.cyr) fell through to
# "unknown" for 24 operator / literal tokens (`<=` `>=` `&` `%` `|` `^` `~` `<<` `>>` `&&` `||`, the
# wrapping / saturating / checked operators, `...`, `?`, `@unsafe` and a float literal):
# `var x <= 1;` said "expected '=', got unknown". TOKNAME_OP names them (a separate fn: cybs's
# per-fn string-literal ceiling; not TOKNAME_BUILTIN, whose table IS the reserved set).
#
#   axis 1  the derivation (issues/archived/2026-10-08-tokname-operator-tokens-unnamed.md): every number in an
#           `ADDTOK(S, N` of a .cyr under src/frontend/{lex,parse}/ (recursive since 6.7.18: parse/fn/, parse/decl/)
#           or a `return N` of LEXKW_EXT, minus 0 (LEXKW_EXT's
#           "not a keyword"), has an arm in TOKNAME, TOKNAME_OP or TOKNAME_BUILTIN. A floor on the
#           emitted set keeps a regex that matches nothing from passing. 6.7.17: and every `return N * 16` of
#           LEXATTRWORD (src/frontend/lex/attr.cyr) — the `#` attributes, emitted as `ADDTOK(S, atk >> 4, 0)`, which
#           the `ADDTOK(S, N` regex never saw — has one in TOKNAME_ATTR (6.7.19: `#deprecated` too, its own 174).
#   axis 2  the filed loop: `var x <OP> 1;` reports "expected '=', got '<OP>'" for each of the 25
#           (`1.5` reads "got float literal"); no row says "got unknown". 6.7.17: the nine attributes the same way
#           (`var x #assert 1;` -> "got #assert"; a zone `var g = 1` before `#assert ..` said "got unknown").
#           6.7.19: and `#deprecated`, the tenth.
#   axis 3  6.7.19 — `#deprecated` IS NOT `?`. LEX emitted `?`'s token (124) for it, so a misplaced one was named
#           "'?'" and read as the `?` operator: D1 `1 + #deprecated(..)` said "unexpected '?'", D2 `return 1
#           #deprecated(..)` "expected ';', got '('" (`1?` taken), D3 a zone `var g = 1` before `#deprecated(..)` fn
#           "'?' propagation operator only valid inside a fn body" at its `(`, D4 a type position "got '?'". Each
#           names `#deprecated` at its own column now; D5 `f()?` is still the operator (compiles and runs).
#
# MEASURED (6.7.17): on the parent (no TOKNAME_ATTR) axis 1 is RED naming 107 109 110 122 125 126 127 133
# 163, axis 2 RED on the nine attribute rows.
#
# MEASURED (6.7.19): on the parent (`#deprecated` = 124) axis 2 RED on the `#deprecated` row ("got '?'") and axis 3
# RED D1-D4. MUTATION: TOKNAME_ATTR's `#deprecated` arm removed -> axis 1 RED naming 174, the axis 2 row and D1-D4
# RED ("unknown").
# MUTATION (measured, 6.7.14): TOKNAME_OP removed (the fn and TOKNAME's call) -> axis 1 RED naming
# the 24 numbers, axis 2 RED on 24 of 25 rows (all but `>>>`, named since 6.7.5).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: tokname_every_emitted_token: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: tokname_every_emitted_token: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: tokname_every_emitted_token: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fail=0; rows=0
bad() { echo "  FAIL: tokname_every_emitted_token $1"; fail=$((fail + 1)); }

# axis 1 — the derivation.
{ grep -rohE --include='*.cyr' "ADDTOK\(S, *[0-9]+" src/frontend/lex src/frontend/parse | grep -oE "[0-9]+$"
  awk '/^fn LEXKW_EXT/,/^}/' src/frontend/lex/lex.cyr | grep -oE "return [0-9]+" | grep -oE "[0-9]+"
  awk '/^fn LEXATTRWORD/,/^}/' src/frontend/lex/attr.cyr | grep -oE "return [0-9]+ \* 16" | grep -oE "[0-9]+ " | tr -d ' '; } \
  | grep -vx 0 | sort -u > "$D/em"
awk '/^fn TOKNAME_BUILTIN/,/^}/; /^fn TOKNAME_OP/,/^}/; /^fn TOKNAME_ATTR/,/^}/; /^fn TOKNAME\(/,/^}/' src/common/util.cyr \
  | grep -oE "typ == [0-9]+" | grep -oE "[0-9]+" | sort -u > "$D/nm"
ne=$(wc -l < "$D/em" | tr -d ' ')
rows=$((rows + 1))
[ "$ne" -ge 120 ] || bad "A1: the emitted-token derivation found only $ne numbers (floor 120): the regex no longer matches the lexer"
unnamed=$(comm -23 "$D/em" "$D/nm" | sort -n | tr '\n' ' ')
rows=$((rows + 1))
[ -z "$unnamed" ] || bad "A1: emitted token number(s) with no TOKNAME arm: $unnamed"

# axis 2 — the filed loop, verbatim shapes.
row() {
  rows=$((rows + 1))
  printf 'fn main() {\n    var x %s 1;\n    return 0;\n}\nvar r = main();\n' "$1" > "$D/op.cyr"
  rc=0; "$CC" < "$D/op.cyr" > "$D/o" 2> "$D/e" || rc=$?
  [ "$rc" -ne 0 ] || { bad "A2 '$1': rc 0, expected a refusal"; return; }
  l=$(grep -m1 '^error' "$D/e" || true)
  case "$l" in
    *"expected '=', got $2") ;;
    *) bad "A2 '$1': expected \"got $2\" — got: $l"; return ;;
  esac
  if grep -q "got unknown" "$D/e"; then bad "A2 '$1': still says 'got unknown'"; fi
}
for op in '<=' '>=' '%' '&' '|' '^' '<<' '>>' '&&' '||' '~' '?' '+%' '+|' '+?' '-%' '-|' '-?' \
          '*%' '*|' '*?' '...' '@unsafe' '>>>'; do
  row "$op" "'$op'"
done
row '1.5' 'float literal'
for at in '#assert' '#regalloc' '#pe_import' '#must_use' '#pure' '#io' '#alloc' '#naked' '#inline' '#deprecated'; do
  row "$at" "$at"
done

# axis 3 — `#deprecated` is not `?` (6.7.19). drow <id> <source> <the error lines, exactly>
drow() {
  rows=$((rows + 1))
  printf '%s\n' "$2" > "$D/$1.cyr"
  printf '%s\n' "$3" > "$D/$1.want"
  rc=0; "$CC" < "$D/$1.cyr" > "$D/o" 2> "$D/e" || rc=$?
  grep '^error' "$D/e" > "$D/$1.got" || true
  [ "$rc" -ne 0 ] || { bad "A3 $1: rc 0, expected a refusal"; return; }
  cmp -s "$D/$1.got" "$D/$1.want" || bad "A3 $1: got: $(tr '\n' '|' < "$D/$1.got")"
}
drow D1 'fn f(): i64 { var a = 1 + #deprecated("m"); return a; }
syscall(60, f());' 'error:<source>:1:27: unexpected #deprecated'
drow D2 'fn f(): i64 { return 1 #deprecated("m"); }
syscall(60, f());' "error:<source>:1:24: expected ';', got #deprecated"
drow D3 'var g = 1
#deprecated("m")
fn f(): i64 { return 2; }
syscall(60, f());' "error:<source>:2:1: expected ';', got #deprecated"
drow D4 'var x: #deprecated("m") = 1;
syscall(60, 3);' "error:<source>:1:8: expected a type for variable 'x', got #deprecated"
rows=$((rows + 1))
printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/result.cyr"\nalloc_init();\nfn sd(n, d) { if (d == 0) { return Err(99); } return Ok(n / d); }\nfn ch(a, b) { var x = sd(a, b)?; return Ok(x + 2); }\nvar t, v = ch(10, 2);\nsyscall(60, v);\n' > "$D/q.cyr"
rc=0; "$CC" < "$D/q.cyr" > "$D/q" 2> "$D/qe" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/q" ]; then bad "A3 D5: \`g()?\` refused: $(grep '^error' "$D/qe" | head -2 | tr '\n' '|')"
else chmod +x "$D/q"; xr=0; "$D/q" > /dev/null 2>&1 || xr=$?; [ "$xr" -eq 7 ] || bad "A3 D5: \`g()?\` ran to $xr, want 7"; fi
[ "$rows" -ge 42 ] || bad "only $rows rows ran"

if [ "$fail" -ne 0 ]; then echo "FAIL tokname_every_emitted_token: $fail of $rows row(s) red"; exit 1; fi
echo "PASS tokname_every_emitted_token: $rows rows — all $ne token numbers the lexer emits have a name, and the 25 operator / literal rows and the ten attribute rows name their token (never 'got unknown'), and \`#deprecated\` is never \`?\`"
exit 0
