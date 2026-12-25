#!/bin/sh
# tests/gates/toolchain/emit_js_rows.sh — 6.8.4
#
# `cycc --emit-js` writes a name spelled like a keyword, wherever TypeScript allows one.
#
# ⛔ WHAT IT DID BEFORE. A keyword token lost its text in the lexer, so a name spelled like one was written
# as nothing: `p.finally(1)` -> `p.(1)`, exit 0, nothing on stderr. Many places refused such a name instead
# (`import { delete as d }`, `async(1)`, `interface from {}`), and a `/` after one began a regular expression.
# docs/development/issues/archived/2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md
#
#   A  every tests/fixtures/ts_emit/*.ts with a .js beside it: rc 0, no stderr, the .js byte for byte
#   C  every word TS_KW_LOOKUP knows, in every place JavaScript takes any name (one file a place)
#   D  every contextual word (the list is this gate's own), in every place JavaScript takes an identifier,
#      and in the places of a type's name, which leave nothing in the output
#   F  the filed rows, word for word, one by one and as the one file the filing pipes
#   N  single shapes, each with its whole output: what decides whether such a word is a name (a line break,
#      `=>`, a second `as`, the file's first byte), and what was met beside them (a line break ends a type,
#      a pattern in `catch`, `for (x in o)`, `c ? (a) : x => x`)
#   T  members of a type that were refused: they leave nothing, and what follows them is written
#   R  a reserved word where a name has to be bound: refused, nothing written
# Every expected text is this gate's, never the compiler's.
#
# mutant: kw_span_cleared src/frontend/ts/lex.cyr TS_EMIT_IDENT_FINISH "    TS_ADDTOK(ts_base, tok, val);" => "    if (tok != TS_TOK_IDENT) { val = 0; }\n    TS_ADDTOK(ts_base, tok, val);" -> "C member"
# mutant: kw_member_divides src/frontend/ts/lex.cyr TS_ENDS_VALUE "if (prv == TS_TOK_DOT || prv == TS_TOK_Q_DOT) { return 1; }" => "" -> "C divided"
# mutant: word_not_contextual src/frontend/ts/lex.cyr TS_IS_CONTEXTUAL_KW "    if (t == TS_TOK_KW_KEYOF)       { return 1; }\n" => "" -> "D function"
# mutant: loop_of_divides src/frontend/ts/lex.cyr TS_ENDS_VALUE "if (TS_OF_IS_LOOP(ts_base, i) == 1) { return 0; }" => "" -> "N for-of-regex"
# mutant: line_break_unseen src/frontend/ts/lex.cyr TS_ADDTOK "{ lw = lw | TS_TOKF_NL; }" => "{ }" -> "N break-line"
# mutant: async_call_is_arrow src/frontend/ts/parse.cyr TS_PARSE_PRIMARY "if (TS_LOOKAHEAD_IS_ARROW_AT(ts_base, TS_PARSE_IDX(ts_base) + 1) == 1) {" => "if (ahead == TS_TOK_LPAREN) {" -> "N async-call"
# mutant: this_is_a_parameter src/frontend/ts/parse.cyr TS_PARSE_ARROW_PARAMS "if (pname_t != TS_TOK_KW_THIS || is_rest == 1 || TS_CST_TOP() != base) { TS_CST_PUSH(p); }" => "TS_CST_PUSH(p);" -> "N this-parameter"
# mutant: type_always_modifier src/frontend/ts/parse.cyr TS_SPEC_TYPE_IS_MODIFIER "if (a1 != TS_TOK_KW_AS) { return 1; }" => "return 1;" -> "N import-type-as"
# mutant: as_past_a_line src/frontend/ts/parse.cyr TS_PARSE_CALL_MEMBER "(t == TS_TOK_KW_AS && TS_PARSE_NL(ts_base, 0) == 0)" => "(t == TS_TOK_KW_AS)" -> "N as-line"
# mutant: abstract_names_a_type src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "if (t == TS_TOK_KW_ABSTRACT && TS_PARSE_PEEK_AHEAD(ts_base, 1) == TS_TOK_KW_NEW) {" => "if (t == 0) {" -> "N abstract-new"
# mutant: type_specifier_kept src/frontend/ts/parse.cyr TS_PARSE_IMPORT "                if (sp_type == 0) {" => "                if (sp_type < 2) {" -> "N import-type-T"
# mutant: name_at_offset_0 src/backend/js/emit.cyr _TS_JS "if (_span_len(span) == 0) { _TS_JS(ts_base, src, p0); } else { _ej_span(src, p0); }" => "if (_is_node_ref(p0) == 1) { _TS_JS(ts_base, src, p0); } else { _ej_span(src, p0); }" -> "N first-byte"
# mutant: readonly_never_a_name src/frontend/ts/parse.cyr TS_PARSE_SKIP_READONLY "    if (TS_IS_NAME_TOK(a) == 1 || a == TS_TOK_STRING || a == TS_TOK_INT || a == TS_TOK_LBRACKET) {" => "    if (a >= 0) {" -> "N type-members"
# mutant: predicate_past_a_line src/frontend/ts/parse.cyr TS_PARSE_TYPE "if (TS_PARSE_PEEK(ts_base) == TS_TOK_IDENT && TS_PARSE_NL(ts_base, 0) == 0) {" => "if (TS_PARSE_PEEK(ts_base) == TS_TOK_IDENT) {" -> "N call-after-type"
# mutant: index_past_a_line src/frontend/ts/parse.cyr TS_PARSE_TYPE_POSTFIX "while (TS_PARSE_PEEK(ts_base) == TS_TOK_LBRACKET && TS_PARSE_NL(ts_base, 0) == 0) {" => "while (TS_PARSE_PEEK(ts_base) == TS_TOK_LBRACKET) {" -> "N array-after-type"
# mutant: no_accessor_signature src/frontend/ts/parse.cyr TS_PARSE_TYPE_MEMBER "if (accessor == 1) { TS_PARSE_CONSUME(ts_base); }" => "accessor = 0;" -> "T accessors"
# mutant: comma_ends_the_body src/frontend/ts/parse.cyr TS_PARSE_TYPE_MEMBERS "if (TS_PARSE_MATCH(ts_base, TS_TOK_COMMA) == 0) { TS_PARSE_MATCH(ts_base, TS_TOK_SEMI); }" => "TS_PARSE_MATCH(ts_base, TS_TOK_SEMI);" -> "T commas"
# mutant: catch_name_only src/frontend/ts/parse.cyr TS_PARSE_TRY "if (pt == TS_TOK_LBRACE || pt == TS_TOK_LBRACKET) {" => "if (pt == 0) {" -> "N catch-pattern"
# mutant: loop_in_operates src/frontend/ts/parse.cyr TS_PARSE_BINARY "if (op == TS_TOK_KW_IN && TS_PARSE_IDX(ts_base) == _ts_for_in) { prec = 0; }" => "" -> "N for-in-name"
# mutant: colon_is_a_type src/frontend/ts/parse.cyr TS_LOOKAHEAD_IS_ARROW_AT "var owner = TS_PAREN_COLON_OWNER(ts_base, start);" => "var owner = 0;" -> "N conditional-arrow"
# mutant: arrow_past_a_line src/frontend/ts/parse.cyr TS_STMT_ENDS_BEFORE "    if (TS_TOK_HAS(ts_base, i, TS_TOKF_NL) == 0) { return 0; }\n" => "    if (i >= 0) { return 0; }\n" -> "N conditional-line"
# mutant: reserved_binds src/frontend/ts/parse.cyr TS_PARSE_IMPORT "if (local_name == 0 && TS_IS_BINDING_NAME_TOK(ti) == 0) {" => "if (local_name < 0) {" -> "R import"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
G=emit_js_rows
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
fail=0; pass=0
ok()  { pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# ── A — the fixtures, byte for byte ─────────────────────────────────────────────────────────
n=0
for f in tests/fixtures/ts_emit/*.ts; do
    b=$(basename "$f" .ts)
    [ -f "tests/fixtures/ts_emit/$b.js" ] || { bad "A $b: no expected .js beside it"; continue; }
    n=$((n + 1))
    rc=0; "$CC" --emit-js "$f" > "$T/a.js" 2> "$T/a.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/a.err" ] && cmp -s "tests/fixtures/ts_emit/$b.js" "$T/a.js"; then ok
    else bad "A $b: rc $rc, $(head -1 "$T/a.err")"; diff "tests/fixtures/ts_emit/$b.js" "$T/a.js" | head -6 | sed 's/^/      /'; fi
done
[ "$n" -ge 1 ] || bad "A: $n fixtures (floor 1)"

# ── C, D — a list of words in one place ─────────────────────────────────────────────────────
sed -n '/^fn TS_KW_LOOKUP(/,/^}/p' src/frontend/ts/lex.cyr | grep -o '_ts_memeq(name, "[a-z]*"' | cut -d'"' -f2 > "$T/words"
nw=$(wc -l < "$T/words" | tr -d ' ')
[ "$nw" -ge 63 ] || bad "C: $nw keywords read from TS_KW_LOOKUP (floor 63)"
printf '%s\n' abstract as asserts async constructor declare from get infer keyof namespace of override readonly satisfies \
    set type > "$T/ctx"
nc=$(wc -l < "$T/ctx" | tr -d ' ')
_place() {   # _place AXIS LIST LABEL 'source with @' 'expected with @' — an empty expected text: no output at all
    while IFS= read -r w; do printf '%b\n' "$4" | sed "s/@/$w/g"; done < "$T/$2" > "$T/c.ts"
    if [ -z "$5" ]; then : > "$T/c.want"
    else while IFS= read -r w; do printf '%b\n' "$5" | sed "s/@/$w/g"; done < "$T/$2" > "$T/c.want"; fi
    rc=0; "$CC" --emit-js "$T/c.ts" > "$T/c.js" 2> "$T/c.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/c.err" ] && cmp -s "$T/c.want" "$T/c.js"; then ok
    else bad "$1 $3: rc $rc, $(head -1 "$T/c.err"); $(diff "$T/c.want" "$T/c.js" | grep -c '^<') lines differ, first: $(diff "$T/c.want" "$T/c.js" | grep -m1 '^>')"; fi
}
_place C words member     'p.@(1);'                     'p.@(1);'
_place C words optional   'p?.@;'                       'p?.@;'
_place C words divided    'a = p.@ / 2 / b;'            'a = p.@ / 2 / b;'
_place C words compared   'a = p.@ < b;'                'a = p.@ < b;'
_place C words key        'o = { @: 1 };'               'o = { @: 1 };'
_place C words method-key 'o = { @(a) { } };'           'o = { @(a) {\n} };'
_place C words async-key  'o = { async @(a) { } };'     'o = { async @(a) {\n} };'
_place C words method     'class C { @(a) { } }'        'class C {\n  @(a) {\n  }\n}'
_place C words renamed    'var { @: q } = o;'           'var { @: q } = o;'
_place C words import     'import { @ as q } from "m";' 'import { @ as q } from "m";'
_place C words export     'export { q as @ };'          'export { q as @ };'
_place C words re-export  'export { @ } from "m";'      'export { @ } from "m";'
_place C words namespace  'export * as @ from "m";'     'export * as @ from "m";'
_place C words type-key   'interface I { @: 1; @?: 2; @(): 3 }\ntype T = { @: 1; @?: 2; @(): 3 };' ''

_place D ctx variable   'let @ = 8;\n@ = @ / 2 / b;\n@++;' 'let @ = 8;\n@ = @ / 2 / b;\n@++;'
_place D ctx called     '@(1);\nnew @();'               '@(1);\nnew @();'
_place D ctx member-of  '@.a[@] = @.b();'               '@.a[@] = @.b();'
_place D ctx shorthand  'o = { @, b: @ };'              'o = { @, b: @ };'
_place D ctx pattern    'var { @, b: [@] } = o, [@, ...@] = p;' 'var { @, b: [@] } = o, [@, ...@] = p;'
_place D ctx rest       'var { a, ...@ } = o;'          'var { a, ...@ } = o;'
_place D ctx function   'function @(@) {\n}'            'function @(@) {\n}'
_place D ctx arrow      'f = @ => @;'                   'f = (@) => @;'
_place D ctx async-one  'f = async @ => @;'             'f = async (@) => @;'
_place D ctx class      'class @ {\n}'                  'class @ {\n}'
_place D ctx caught     'try {\n} catch (@) {\n}'       'try {\n} catch(@) {\n}'
_place D ctx loop       'for (const @ of p) f(@);'      'for (const @ of p) f(@);'
_place D ctx imported   'import @ from "m";\nimport { a as @ } from "m";\nimport * as @ from "m";' \
                        'import @ from "m";\nimport { a as @ } from "m";\nimport * as @ from "m";'
_place D ctx exported   'export { @, a as @ };'         'export { @, a as @ };'
_place D ctx alias      'type @ = number;\ntype @<T> = T;\nexport type @ = 1;' ''
_place D ctx interface  'interface @ { a: 1 }\nexport interface @ { a: 1 }' ''
_place D ctx type-param 'function f<@>(a: 1) {\n}'      'function f(a) {\n}'
_place D ctx index-key  'interface I { [@: string]: 1 }\ntype T = { [@: string]: 1 };' ''
_place D ctx inferred   'type T<U> = U extends Array<infer @> ? 1 : 2;' ''
grep -vx -e asserts -e infer -e keyof -e readonly "$T/ctx" > "$T/ctxt"      # these four begin a type of their own
_place D ctxt type-ref  'let a: @, b: @.X<@>;'          'let a, b;'

# ── F — the filed rows ──────────────────────────────────────────────────────────────────────
_same() {   # _same LABEL FILE.ts FILE.want: what it writes is the wanted text, rc 0, no stderr
    rc=0; "$CC" --emit-js < "$2" > "$T/s.js" 2> "$T/s.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/s.err" ] && cmp -s "$3" "$T/s.js"; then ok
    else bad "$1: rc $rc, $(head -1 "$T/s.err"), wrote '$(tr '\n' ' ' < "$T/s.js")'"; fi
}
: > "$T/all.ts"; : > "$T/all.want"; nf=0
_filed() {   # _filed 'the filed source' 'what it has to come out as'
    nf=$((nf + 1))
    printf '%s\n' "$1" > "$T/f.ts"; printf '%b\n' "$2" > "$T/f.want"
    cat "$T/f.ts" >> "$T/all.ts"; cat "$T/f.want" >> "$T/all.want"
    _same "F $1" "$T/f.ts" "$T/f.want"
}
_filed 'p.finally(1);'                       'p.finally(1);'
_filed 'const a = Array.from(b);'            'const a = Array.from(b);'
_filed 'm.get("k");'                         'm.get("k");'
_filed 'o?.delete;'                          'o?.delete;'
_filed 'const o = { default: 1, x: 2 };'     'const o = { default: 1, x: 2 };'
_filed 'const s = { type };'                 'const s = { type };'
_filed 'const { from, type: t } = s;'        'const { from, type: t } = s;'
_filed 'import { from as f } from "./m.js";' 'import { from as f } from "./m.js";'
_filed 'export { x as default };'            'export { x as default };'
_filed 'class C { delete(k) { return k; } }' 'class C {\n  delete(k) {\n    return k;\n  }\n}'
_filed 'const type = 1; f(type);'            'const type = 1;\nf(type);'
_filed 'p.then(1);'                          'p.then(1);'
_same "F the filed command, whole" "$T/all.ts" "$T/all.want"

# ── N — `label | source | expected` ─────────────────────────────────────────────────────────
nn=0
while IFS='|' read -r l s w; do
    [ -n "$l" ] || continue
    nn=$((nn + 1))
    printf '%b' "$s" > "$T/n.ts"; printf '%b' "$w" > "$T/n.want"
    _same "N $l" "$T/n.ts" "$T/n.want"
done <<'ROWS'
break-line|for (;;) {\n  if (a) break\n  type = 1\n}|for (; ; ) {\n  if (a) break;\n  type = 1;\n}\n
continue-line|for (;;) {\n  if (a) continue\n  type = 1\n}|for (; ; ) {\n  if (a) continue;\n  type = 1;\n}\n
break-label|for (;;) break type;|for (; ; ) break type;\n
type-line|type\nfrom = 1|type;\nfrom = 1;\n
namespace-line|namespace\nfrom = 1|namespace;\nfrom = 1;\n
namespace-operand|namespace as any;\nnamespace of.type {\n  type T = 1\n}|namespace;\n
declare-line|declare\nfrom = 1|declare;\nfrom = 1;\n
declare-operand|declare instanceof C;|declare  instanceof  C;\n
for-of-regex|for (const m of /a,b/g[k](s)) f(m);|for (const m of /a,b/g[k](s)) f(m);\n
for-type-of|for (type of p) f(type);|for (type of p) f(type);\n
async-call|const x = async(1), y = async();|const x = async(1), y = async();\n
async-type-call|const x = async<number>(1);|const x = async(1);\n
async-arrow|f = async (a) => a;\ng = async () => 1;|f = async (a) => a;\ng = async () => 1;\n
async-type-arrow|f = async <T,>(a: T): Promise<T> => a;|f = async (a) => a;\n
async-default|f = async <T = string>(a: T) => a;|f = async (a) => a;\n
async-constraint|f = async <T extends { m(): void }>(a: T) => a;|f = async (a) => a;\n
async-line|async\nfrom = 1\nasync\nfunction f() {\n}|async;\nfrom = 1;\nasync;\nfunction f() {\n}\n
abstract-line|abstract\nclass A {\n}|abstract;\nclass A {\n}\n
as-line|a\nas = 1\nb\nsatisfies = 1|a;\nas = 1;\nb;\nsatisfies = 1;\n
call-after-type|let a: number\nf(1)|let a;\nf(1);\n
array-after-type|let a: B\n[1].map(f)|let a;\n[1].map(f);\n
catch-pattern|try {\n} catch ({ type, m: [a = 1] }: any) {\n}\ntry {\n} catch ([b, ...c]) {\n}|try {\n} catch({ type, m: [a = 1] }) {\n}\ntry {\n} catch([b, ...c]) {\n}\n
for-in-name|for (x in o) f(x);\nfor (o.in in o) f(o);\nfor (o["a" in o] in "b" in o) f(o);|for (x in o) f(x);\nfor (o.in in o) f(o);\nfor (o["a"  in  o] in "b"  in  o) f(o);\n
for-in-of|for (of in o) f(of);\nfor (p.of in o) f(p);\nfor (x of "a" in o ? p : q) f(x);\nfor (p.default of /a/.x) f(p);|for (of in o) f(of);\nfor (p.of in o) f(p);\nfor (x of "a"  in  o ? p : q) f(x);\nfor (p.default of /a/.x) f(p);\n
for-in-nested|for (o[(() => {\n  for (x in p) f(x);\n})()] in o) f(o);|for (o[(() => {\n  for (x in p) f(x);\n})()] in o) f(o);\n
for-in-operand|for (x = ("a" in o); "b" in o; "c" in o) for (y in o) f(x in y);|for (x = ("a"  in  o); "b"  in  o; "c"  in  o) for (y in o) f(x  in  y);\n
conditional-arrow|f = c ? (a) : x => x;\nf = c ? (a): T => a : x;\nf = c ? (a): T => a ? 1 : 2 : x => x;\nf = c ? async(1) : x => x;|f = c ? (a) : (x) => x;\nf = c ? (a) => a : x;\nf = c ? (a) => a ? 1 : 2 : (x) => x;\nf = c ? async(1) : (x) => x;\n
conditional-line|a = c ? (b) : d\nconst f = x => x\nlet n: number = 1|a = c ? (b) : d;\nconst f = (x) => x;\nlet n = 1;\n
case-arrow|switch (v) {\n  case (1):\n    f = x => x\n  case 2:\n}|switch (v) {\n  case (1):\n    f = (x) => x;\n  case 2:\n}\n
typed-arrow|o = { k: (a): T => a, m: c ? 1 : 2 };\nlet g: F = (a): T => a;\nh = { x: 1 }.case ? 1 : (a): T => a;|o = { k: (a) => a, m: c ? 1 : 2 };\nlet g = (a) => a;\nh = { x: 1 }.case ? 1 : (a) => a;\n
abstract-new|type F = abstract new (a: 1) => void;\nlet b: abstract;|let b;\n
undefined-arrow|f = undefined => 1;|f = (undefined) => 1;\n
first-byte|x => x;|(x) => x;\n
first-byte-word|type => type;|(type) => type;\n
strict-divided|var public = 8;\na = public / 2 / b;|var public = 8;\na = public / 2 / b;\n
this-parameter|function f(this: any, a) {\n}|function f(a) {\n}\n
this-alone|function f(this: any) {\n}|function f() {\n}\n
import-type-T|import { type T, a } from "m";|import { a } from "m";\n
import-type-name|import { type, a } from "m";|import { type, a } from "m";\n
import-type-as|import { type as q } from "m";|import { type as q } from "m";\n
import-type-as-as|import { type as as } from "m";|import { type as as } from "m";\n
import-type-as-as-q|import { type as as q, a } from "m";|import { a } from "m";\n
import-type-of-as|import { type as, a } from "m";|import { a } from "m";\n
import-type-type|import { type type as from, a } from "m";|import { a } from "m";\n
import-type-default|import type from "m";\nimport type, { a } from "m";|import type from "m";\nimport type, { a } from "m";\n
import-type-from|import type from from "m";\nimport type of from "m";|
export-type-T|export { type T, a };|export { a };\n
export-type-as|export { type as q, type as as, type };|export { type as q, type as as, type };\n
export-type-reserved|export { type default as T, a } from "m";|export { a } from "m";\n
type-members|interface I { readonly: 1; readonly readonly: 2; readonly [k: string]: 3; new: 4; new(): I }\ntype T = { readonly: 1; readonly readonly: 2; readonly [k: string]: 3; new: 4 };|
ROWS
[ "$nn" -ge 50 ] || bad "N: $nn rows (floor 50)"

# ── T — types: `label | a body, or a whole file when it holds no @`. A body goes into an interface and into an
#    object type; each has to leave `f(1);` alone.
nt=0
printf 'f(1);\n' > "$T/t.want"
while IFS='|' read -r l s; do
    [ -n "$l" ] || continue
    nt=$((nt + 1))
    case $s in
    @*) printf '%b' "interface M { ${s#@} }\nf(1)" > "$T/t.ts";  _same "T $l, an interface" "$T/t.ts" "$T/t.want"
        printf '%b' "type M = { ${s#@} };\nf(1)" > "$T/t.ts"; _same "T $l, an object type" "$T/t.ts" "$T/t.want" ;;
    *)  printf '%b' "$s" > "$T/t.ts"; _same "T $l" "$T/t.ts" "$T/t.want" ;;
    esac
done <<'ROWS'
accessors|@get x(): 1; set x(v: 2); get type(): 3; get "a"(): 4; get [k](): 5; set [k](v: 6)
call|@(a: 1): 2; <T>(a: T): T
construct|@new (a: 1): 2; new <T>(a: T): T
untyped|@x; y?; z
untyped-line|@x\n y\n m(a)
commas|@x: 1, y: 2, m(a: 1): 3,
line-breaks|@x: 1\n y: 2\n z(): 3\n w?: 4\n [k: string]: 5
computed|@[Symbol.iterator](): 1; [k]: 2; [k]?: 3; readonly [k]: 4
literal-names|@1: 2; 1.5: 3; "a b": 4; "c d"?(): 5; readonly "e": 6
nested|@a: { b: { c: 1 } }; d: [1, 2]; f: (a, b?) => new () => 1
mapped|type M = { -readonly [K in keyof T as `x${K}`]+?: T[K] };\ntype N = { [K in T] };\nf(1);
function-type|type F = (a, { b }: 1, [c]: 2, ...d: 3) => (this: 4, e?: 5,) => 6;\nf(1);
constructor-type|type F = new <T>(a: T) => T;\ntype G = abstract new () => 1;\nf(1);
ROWS
[ "$nt" -ge 13 ] || bad "T: $nt rows (floor 13)"

# ── R — a reserved word binds no name ───────────────────────────────────────────────────────
_refused() {
    printf '%s\n' "$2" > "$T/r.ts"
    rc=0; "$CC" --emit-js "$T/r.ts" > "$T/r.js" 2> "$T/r.err" || rc=$?
    if [ "$rc" = 1 ] && [ ! -s "$T/r.js" ] && [ -s "$T/r.err" ]; then ok
    else bad "R $1: rc $rc, $(wc -c < "$T/r.js") bytes out, stderr '$(head -1 "$T/r.err")' (want rc 1, none, a message)"; fi
}
_refused import   'import { delete } from "m";'
_refused renamed  'import { a as delete } from "m";'
_refused default  'import delete from "m";'
_refused export   'export { delete };'
_refused function 'function delete() { }'
_refused caught   'try { } catch (delete) { }'

if [ "$fail" -ne 0 ]; then echo "FAIL $G ($fail failed, $pass passed)"; exit 1; fi
echo "PASS $G: $pass rows — $n fixture(s) byte for byte; $nw keywords in 14 places, $nc contextual words in 20; $nf filed rows; $nn single shapes, $nt of the members of a type"
exit 0
