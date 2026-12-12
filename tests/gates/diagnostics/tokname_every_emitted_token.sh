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
#           6.7.19 (polish F4) — WHERE A `?` COULD SIT, AND IN A LITERAL. D6 `var s = g(n) #deprecated + 3;` (g returns
#           `Ok(n)`; 6.7.18 built it as `g(n)? + 3`) was refused first "a `: stack` enum returns two values — bind
#           both" at the declaration: the lossy-pair refusals look for a `?` right after the value's call
#           (`_call_is_propagated`) and fired before the parse met the stray attribute. A `#deprecated` there now
#           spares the call (`_q_slot_tok`) and the parse names it: D6 the filed shape, D7 `s = ..`, D8 a field, D9 an
#           element, D10 `*p`, D11 `+=`, D12 an argument (`store64(&buf, g(n) #deprecated + 3)`), D13 a wrap, D14
#           `#deprecated("m")`, D15 the declaration zone. D16-D19: a struct / tuple literal's separator
#           (`_slit_sep`) called an attribute "expected ',' between struct literal elements" — an attribute opens no
#           element: "unexpected #deprecated" (D16 after a pair call, D17 positional and named, D18 a tuple) and
#           "unexpected #assert" (D19, the zone). D20-D22 (named before, kept): after a plain call, before a binary
#           operator, inside a call's arguments.
#           6.7.19 (polish review) — A DESTRUCTURE'S OR A CAPTURE'S CALL. Their whole-call lookaheads read a
#           `#deprecated` after the call as more value and refused first: "multi-value destructure needs a call on
#           the right-hand side" (D23 `var a, b = g(n) #deprecated + 3;`, D24 `a, b = ..`, D25 the declaration
#           zone, D26 after the first statement, D27-D28 a wrap — the attribute inside it, after an inner `)`, after
#           it — D29 `#deprecated("m")`, D30 a classic-for step, D31 a method, an explicit generic, `callptr`),
#           "cannot initialize tuple 't' with a value that is not a tuple" (D32: a declaration, the zone, `t = ..`,
#           a wrap), "struct-return fn: return must be a bare local identifier" (D33, a 24 B struct). The
#           attribute is where the terminator or the wrap's `)` belongs (`_dt_rhs_end`, `_dt_wrap_attr`,
#           `_tup_cap_end`): named at its own token.
#
# MEASURED (6.7.17): on the parent (no TOKNAME_ATTR) axis 1 is RED naming 107 109 110 122 125 126 127 133
# 163, axis 2 RED on the nine attribute rows.
#
# MEASURED (6.7.19): on the parent (`#deprecated` = 124) axis 2 RED on the `#deprecated` row ("got '?'") and axis 3
# RED D1-D4. MUTATION: TOKNAME_ATTR's `#deprecated` arm removed -> axis 1 RED naming 174, the axis 2 row and D1-D4
# RED ("unknown").
# MEASURED (6.7.19, polish F4): on the parent D6-D15 RED (the "bind both" refusal first), D16 too, D17-D19 RED
# ("expected ',' between struct / tuple literal elements"). MUTATIONS: `_q_slot_tok`'s 174 arm removed -> D6-D16 RED;
# `_slit_sep`'s attribute line removed -> D16-D19 RED.
# MEASURED (6.7.19, polish review): on the parent D23-D33 RED (each names the lookahead's refusal first, D32 every
# capture). MUTATIONS: `_dt_rhs_end`'s 174 arm removed -> D23-D27 D29-D31 D33 RED; `_dt_wrap_attr` answering 0 -> D27
# D28 D32 RED; `_tup_cap_end`'s 174 arm removed -> D32 RED.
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
RH='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/result.cyr"'
PH="$RH"'
struct P { a; b; }
var buf[16];
alloc_init();
fn g(n) { return Ok(n); }
fn k(n) { return n; }
fn f(a, b) { return a + b; }'
drow D6 "$RH"'
alloc_init();
fn g(n) { return Ok(n); }
fn h(n) {
    var s = g(n) #deprecated + 3;
    return Ok(s);
}
var t, v = h(4);
syscall(60, v);' "error:<source>:7:18: expected ';', got #deprecated"
drow D7 "$PH"'
fn h(n) { var s = 0; s = g(n) #deprecated + 3; return Ok(s); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:31: expected ';', got #deprecated"
drow D8 "$PH"'
fn h(n) { var p: P; p.a = g(n) #deprecated + 3; return Ok(p.a); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:32: expected ';', got #deprecated"
drow D9 "$PH"'
fn h(n) { var a: i64[4]; a[0] = g(n) #deprecated + 3; return Ok(a[0]); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:38: expected ';', got #deprecated"
drow D10 "$PH"'
fn h(n) { var p = &buf; *p = g(n) #deprecated + 3; return Ok(0); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:35: expected ';', got #deprecated"
drow D11 "$PH"'
fn h(n) { var s = 0; s += g(n) #deprecated + 3; return Ok(s); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:32: expected ';', got #deprecated"
drow D12 "$PH"'
fn h(n) { store64(&buf, g(n) #deprecated + 3); return Ok(0); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:30: expected ')', got #deprecated"
drow D13 "$PH"'
fn h(n) { var s = (g(n) #deprecated + 3); return Ok(s); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:25: expected ')', got #deprecated"
drow D14 "$PH"'
fn h(n) { var s = g(n) #deprecated("m") + 3; return Ok(s); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:24: expected ';', got #deprecated"
drow D15 "$RH"'
fn g(n) { return Ok(n); }
var q = g(1) #deprecated + 3;
syscall(60, 0);' "error:<source>:5:14: expected ';', got #deprecated"
drow D16 "$PH"'
fn h(n) { var p = P { g(n) #deprecated + 1, 2 }; return Ok(p.a); }
var t, v = h(4); syscall(60, v);' 'error:<source>:10:28: unexpected #deprecated'
drow D17 'struct P { a; b; }
fn h(): i64 { var p = P { 1 #deprecated 2 }; var q = P { a: 1 #deprecated b: 2 }; return p.a + q.b; }
syscall(60, h());' 'error:<source>:2:29: unexpected #deprecated
error:<source>:2:63: unexpected #deprecated'
drow D18 'fn h(): i64 { var t = (1, 2 #deprecated 3); return 0; }
syscall(60, h());' 'error:<source>:1:29: unexpected #deprecated'
drow D19 'struct P { a; b; }
var p = P { 1 #assert 2 };
syscall(60, p.a);' 'error:<source>:2:15: unexpected #assert'
drow D20 "$PH"'
fn h(n) { var s = k(n) #deprecated + 3; return s; }
syscall(60, h(4));' "error:<source>:10:24: expected ';', got #deprecated"
drow D21 "$PH"'
fn h(n) { var s = f(1 #deprecated + 2, 3); return s; }
syscall(60, h(4));' "error:<source>:10:23: expected ')', got #deprecated"
drow D22 "$PH"'
fn h(n) { var s = 1 #deprecated + 3; return s; }
syscall(60, h(4));' "error:<source>:10:21: expected ';', got #deprecated"
drow D23 "$PH"'
fn h(n) { var a, b = g(n) #deprecated + 3; return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:27: expected ';', got #deprecated"
drow D24 "$PH"'
fn h(n) { var a = 0; var b = 0; a, b = g(n) #deprecated + 3; return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:45: expected ';', got #deprecated"
drow D25 "$RH"'
fn g(n) { return Ok(n); }
var a, b = g(4) #deprecated + 3;
syscall(60, b);' "error:<source>:5:17: expected ';', got #deprecated"
drow D26 "$PH"'
var a, b = g(4) #deprecated + 3;
syscall(60, b);' "error:<source>:10:17: expected ';', got #deprecated"
drow D27 "$PH"'
fn h(n) { var a, b = (g(n) #deprecated + 3); return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:28: expected ')', got #deprecated"
drow D28 "$PH"'
fn h(n) { var a, b = ((g(n)) #deprecated + 3); return Ok(a + b); }
fn h2(n) { var a, b = (g(n)) #deprecated + 3; return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:30: expected ')', got #deprecated
error:<source>:11:30: expected ';', got #deprecated"
drow D29 "$PH"'
fn h(n) { var a, b = g(n) #deprecated("m"); return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:27: expected ';', got #deprecated"
drow D30 "$PH"'
fn h(n) { var a = 0; var b = 0; for (a = 0; a < 3; a, b = g(n) #deprecated + 1) { } return Ok(a + b); }
var t, v = h(4); syscall(60, v);' "error:<source>:10:64: expected ')', got #deprecated"
drow D31 "$RH"'
struct M { x; }
impl M { fn pm(self, n) { return Ok(n); } }
fn gg<T>(n: T) { return Ok(n); }
fn g(n) { return Ok(n); }
alloc_init();
fn h1(n) { var m: M; m.x = 1; var a, b = m.pm(n) #deprecated + 3; return Ok(a + b); }
fn h2(n) { var a, b = gg<i64>(n) #deprecated + 3; return Ok(a + b); }
fn h3(n) { var fp = &g; var a, b = callptr(fp, n) #deprecated + 3; return Ok(a + b); }
var t, v = h1(4); syscall(60, v);' "error:<source>:9:50: expected ';', got #deprecated
error:<source>:10:34: expected ';', got #deprecated
error:<source>:11:51: expected ';', got #deprecated"
drow D32 'fn two(n): (i64, i64) { return (n, n + 1); }
var z: (i64, i64) = two(4) #deprecated + 3;
fn h1(n): i64 { var t: (i64, i64) = two(n) #deprecated + 3; return t.0; }
fn h2(n): i64 { var t: (i64, i64) = (0, 0); t = two(n) #deprecated + 3; return t.0; }
fn h3(n): i64 { var t: (i64, i64) = (two(n)) #deprecated + 3; return t.0; }
syscall(60, h1(4));' "error:<source>:2:28: expected ';', got #deprecated
error:<source>:3:44: expected ';', got #deprecated
error:<source>:4:56: expected ';', got #deprecated
error:<source>:5:46: expected ';', got #deprecated"
drow D33 'struct P3 { a; b; c; }
fn mk3(n): P3 { var p: P3; p.a = n; p.b = 2; p.c = 3; return p; }
fn h(n): P3 { return mk3(n) #deprecated + 3; }
fn z(): i64 { var q: P3 = h(4); return q.a; }
syscall(60, z());' "error:<source>:3:29: expected ';', got #deprecated"
rows=$((rows + 1))
printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/result.cyr"\nalloc_init();\nfn sd(n, d) { if (d == 0) { return Err(99); } return Ok(n / d); }\nfn ch(a, b) { var x = sd(a, b)?; return Ok(x + 2); }\nvar t, v = ch(10, 2);\nsyscall(60, v);\n' > "$D/q.cyr"
rc=0; "$CC" < "$D/q.cyr" > "$D/q" 2> "$D/qe" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/q" ]; then bad "A3 D5: \`g()?\` refused: $(grep '^error' "$D/qe" | head -2 | tr '\n' '|')"
else chmod +x "$D/q"; xr=0; "$D/q" > /dev/null 2>&1 || xr=$?; [ "$xr" -eq 7 ] || bad "A3 D5: \`g()?\` ran to $xr, want 7"; fi
[ "$rows" -ge 70 ] || bad "only $rows rows ran"

if [ "$fail" -ne 0 ]; then echo "FAIL tokname_every_emitted_token: $fail of $rows row(s) red"; exit 1; fi
echo "PASS tokname_every_emitted_token: $rows rows — all $ne token numbers the lexer emits have a name, and the 25 operator / literal rows and the ten attribute rows name their token (never 'got unknown'), and \`#deprecated\` is never \`?\` and is named where a \`?\` could sit, in a literal and after a destructure's or a capture's call"
exit 0
