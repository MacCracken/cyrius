#!/bin/sh
# tests/gates/frontend/derive_debug_refused.sh — 6.7.23: what `#derive(Debug)` does not take, each refused once, by name, and
# what it does not bring (issues/archived/2026-11-13-derive-debug-and-shortest-float-digits.md; D29, D30). What it writes:
# tests/tcyr/crossos/derive_debug.tcyr; rustc's own text: derive_debug_rustc_oracle.sh.
#
#   F  a float with no lib/float_text.cyr: refused where the type stands, the include in the message; built with the include, or
#      with the program's own printer of that name, an f32's and an f64's each for itself
#   N  a type with no Debug text: a struct or an enum that derives none, or another derive alone; a variant's payload; a
#      dyn; a tuple beside a derive that takes none
#   P  the parser's refusals, each alone, the program calling the Debug of the refused type and of one that holds it
#   O  `name`: no quoted text, an empty one, a backslash, given twice, on an enum; an option of another derive
#   L  what Debug alone brings: no JSON fn, no accessor, no bayan; a type with no float needs no lib/float_text.cyr
#   J  an enum that derives Debug alone is to a Serialize what one with no derive is: its JSON fns are the program's
#   U  a `T_debug` of the program's: the later of the two definitions wins, with a warning; another parameter count stops the build
#   G  beside accessors: a field whose getter is a fn another derive writes, or another field's setter
#   X  a type the walk cannot read and the parser takes (none: a compiler that has lost `*fn( .. )` again) stops the build
#   S  cyrius lint of one file (--syntax-only) takes a type and a printer that other files have
#
# mutant: float_unchecked src/frontend/lex/pp/debug.cyr PP_DBG_NEEDS "if ((k & 3072) != 0) {" => "if ((k & 3072) == 1) {" -> "F1"
# mutant: float_one_printer src/frontend/lex/pp/debug.cyr PP_DBG_FLT "if (b == 2048) {" => "if (b == 1) {" -> "F3"
# mutant: nested_unchecked src/frontend/lex/pp/debug.cyr PP_DBG_NEED "if ((n & 1) != 0) {" => "if ((n & 1) == 2) {" -> "N1"
# mutant: no_stub src/frontend/lex/pp/debug.cyr PP_DERIVE_DEBUG_BODY "if (_pp_dfull == 0) { return PP_DBG_STUB(S, out, op); }" => "if (_pp_dfull == 0) { return op; }" -> "P1"
# mutant: unstepped src/frontend/parse/fn/def.cyr _dl_dname "if (_dl_dname_dbg(p, q, dbg) == 1) { return 1; }" => "" -> "P5"
# mutant: below_unknown src/frontend/lex/pp/debug.cyr PP_DBG_HAS "return _pp_dfwd_of(tn, 8) != 0;" => "return 0;" -> "P6"
# mutant: name_on_enum src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (is_enum == 1) { if ((_pp_dopt & 64) != 0) {" => "if (is_enum == 2) { if ((_pp_dopt & 64) != 0) {" -> "O6"
# mutant: name_last_wins src/frontend/lex/pp/derive.cyr _pp_dopts_add "if ((_pp_dopt & 64) != 0) {" => "if (_pp_dopt < 0) {" -> "O5"
# mutant: fnptr_dyn_left src/frontend/lex/pp/derive.cyr PP_DFNPTR "{ p = PP_DTYPE(base, p, end); }" => "{ _pp_dlen = 0; }" -> "L3"
# mutant: fnptr_return_left src/frontend/lex/pp/derive.cyr PP_DFNPTR "if (load8(base + q) != 58) { return p; }" => "if (q < end) { return p; }" -> "L3"
# mutant: fnptr_stops src/frontend/lex/pp/derive.cyr PP_DPTR "{ return PP_DFNPTR(base, p, end); }" => "{ return p; }" -> "L4"
# mutant: stop_unsaid src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "{ _pp_dchk_pending = 3; }" => "{ _pp_dchk_pending = 0; }" -> "X1"
# mutant: stop_said_twice src/frontend/parse/types/struct_def.cyr _sd_end "if (_had_error == 1) { _sd_mark(sid); }" => "if (_had_error == 2) { _sd_mark(sid); }" -> "P3"
# mutant: own_below_unseen src/frontend/lex/pp/debug.cyr PP_DBG_HEAD "\"_debug(p, sb, alternate) {\\n\"" => "\"_debug(p, sb, alternate, _x) {\\n\"" -> "U1"
# mutant: clash_unseen src/frontend/lex/pp/accessor.cyr PP_DERIVE_ACCESSORS_BODY "{ PP_DACC_CLASH(S, field_count); }" => "{ op = op + 0; }" -> "G1"
# mutant: clash_same_count src/frontend/lex/pp/accessor.cyr PP_DACC_CLASH "if (a > 0) { if (a != g) {" => "if (a > 0) { if (a > 0) {" -> "G4"
# mutant: clash_setter src/frontend/lex/pp/accessor.cyr PP_DACC_CLASH "if (j >= 0) {" => "if (j > fc) {" -> "G3"
# mutant: debug_is_codec src/frontend/lex/pp/serialize.cyr PP_DERIVE_ENUM "        if (PP_DERIVE_CODEC(r) == 0) { return 0; }" => "" -> "J1"
# mutant: lint_refuses src/frontend/lex/pp/debug.cyr PP_DBG_NEEDS "_pp_dcarry + _syntax_only + _allow_undef == 0" => "_pp_dcarry + _allow_undef == 0" -> "S1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$PWD/$CC" ;; esac
G=derive_debug_refused
cd "$ROOT" || exit 2
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
rows=0
ok()  { rows=$((rows + 1)); echo "  ok   $1"; }
bad() { rows=$((rows + 1)); fails=$((fails + 1)); echo "  FAIL $1"; }
HDR='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"
include "lib/fnptr.cyr"'
N=6
comp() { # <source, printf %b>: rc in $rc, the diagnostics in $T/r.err
    { printf '%s\n' "$HDR"; printf '%b' "$1"; } > "$T/r.cyr"
    rc=0
    "$CC" ${2:-} < "$T/r.cyr" > "$T/r.bin" 2> "$T/r.err" || rc=$?
}
# <row> <what> <line below the header, 0 for a message with no place> <`col: text`, or the text> <source>: that error and no other
refused() {
    comp "$5"
    want="error: $4"
    [ "$3" -eq 0 ] || want="error:<source>:$((N + $3)):$4"
    got=$(grep -E '^(error|warning)' "$T/r.err")
    if [ "$rc" -eq 0 ]; then bad "$1: $2 BUILT (rc 0)"
    elif [ "$got" != "$want" ]; then bad "$1: $2 — said '$got', want '$want'"
    else ok "$1: $2"; fi
}
# <row> <what> <want on stdout> <source>: builds with no warning, exits 0
runs() {
    comp "$4"
    if [ "$rc" -ne 0 ] || [ ! -s "$T/r.bin" ]; then bad "$1: $2 — rc $rc: $(grep -m1 '^error' "$T/r.err")"; return; fi
    if grep -q '^warning' "$T/r.err"; then bad "$1: $2 — $(grep -m1 '^warning' "$T/r.err")"; return; fi
    chmod +x "$T/r.bin"; x=0; got=$("$T/r.bin" 2>&1) || x=$?
    if [ "$x" -eq 0 ] && [ "$got" = "$3" ]; then ok "$1: $2"; else bad "$1: $2 — exit $x, '$got', want '$3'"; fi
}
D='#derive(Debug)\n'
END='syscall(60, 0);\n'
# T's and H's Debug called
USE="${D}struct H { t: T; v: Vec<T>; }\nfn u(): i64 { var sb = str_builder_new(); return T_debug(0, sb, 0) + H_debug(0, sb, 1); }\nsyscall(60, u());\n"
SHOW='fn show(sb): i64 { str_println(str_builder_build(sb)); return 0; }\n'

echo "F — a float's printer"
FT="holds a float, whose text is lib/float_text.cyr's -- add: include \"lib/float_text.cyr\""
refused F1 "an f64" 1 "1: #derive(Debug): field 'x' of T $FT" "${D}struct T { n; x: f64; }\n$END"
refused F1 "... an f32" 1 "1: #derive(Debug): field 'x' of T $FT" "${D}struct T { x: f32; }\n$END"
refused F1 "... a Vec of Vecs" 1 "1: #derive(Debug): field 'x' of T $FT" "${D}struct T { x: Vec<Vec<f64>>; }\n$END"
refused F1 "... an array" 1 "1: #derive(Debug): field 'x' of T $FT" "${D}struct T { x: f32[4]; }\n$END"
refused F1 "... a tuple" 1 "1: #derive(Debug): field 'x' of T $FT" "${D}struct T { x: (bool, i64, f64); }\n$END"
refused F1 "... a variant" 1 "1: #derive(Debug): variant 'V' of T $FT" "${D}enum T: union { W(); V(f64); }\n$END"
runs F2 "with the include, below the type" 'T { x: 0.5 }' "${D}struct T { x: f64; }\ninclude \"lib/float_text.cyr\"\n${SHOW}fn m(): i64 { var t: T; t.x = 0.5; var sb = str_builder_new(); t.debug(sb, 0); return show(sb); }\nsyscall(60, m());\n"
OWN64='fn fmt_float_debug_a(a, sb, x): i64 { return str_builder_add_cstr_a(a, sb, "f"); }\n'
OWN32='fn fmt_f32_debug_a(a, sb, x): i64 { return str_builder_add_cstr_a(a, sb, "g"); }\n'
FM='fn m(): i64 { var t: T; memset(&t, 0, sizeof(T)); var sb = str_builder_new(); t.debug(sb, 0); return show(sb); }\nsyscall(60, m());\n'
runs F3 "the program's own printer of that name" 'T { x: f }' "$OWN64${D}struct T { x: f64; }\n${SHOW}$FM"
runs F3 "... an f32's is another" 'T { x: g }' "$OWN32${D}struct T { x: f32; }\n${SHOW}$FM"
runs F3 "... and both" 'T { x: f, y: g }' "$OWN64$OWN32${D}struct T { x: f64; y: f32; }\n${SHOW}$FM"
refused F3 "an f32 with an f64's printer alone" 2 "1: #derive(Debug): field 'x' of T $FT" "$OWN64${D}struct T { x: f32; }\n$END"
refused F3 "... and the other way round" 2 "1: #derive(Debug): field 'y' of T $FT" "$OWN32${D}struct T { x: f32; y: f64; }\n$END"

echo "N — a type with no Debug text"
NT="which has no Debug text -- it writes an integer, f64, f32, bool, Str, cstring, a pointer, a tuple, a Vec<T>, a T[N], and a struct or an enum with a #derive(Debug) of its own"
refused N1 "a plain struct" 2 "1: #derive(Debug): field 'q' of T holds Q, $NT" "struct Q { a; }\n${D}struct T { n; q: Q; }\n$END"
refused N1 "... in a Vec" 2 "1: #derive(Debug): field 'q' of T holds Q, $NT" "struct Q { a; }\n${D}struct T { q: Vec<Q>; }\n$END"
refused N1 "... in an array" 2 "1: #derive(Debug): field 'q' of T holds Q, $NT" "struct Q { a; }\n${D}struct T { q: Q[2]; }\n$END"
refused N1 "... a variant's" 2 "1: #derive(Debug): variant 'V' of T holds Q, $NT" "struct Q { a; }\n${D}enum T: union { V(Q); W(); }\n$END"
refused N2 "one that derives accessors" 3 "1: #derive(Debug): field 'q' of T holds Q, $NT" "#derive(accessors)\nstruct Q { a; }\n${D}struct T { q: Q; }\n$END"
refused N3 "a plain enum" 2 "1: #derive(Debug): field 'q' of T holds Q, $NT" "enum Q { QA; }\n${D}struct T { q: Q; }\n$END"
refused N4 "a generic's instance" 2 "1: #derive(Debug): field 'q' of T holds Q<i64>, $NT" "struct Q<A> { a: A; }\n${D}struct T { q: Q<i64>; }\n$END"
refused N5 "a bare Vec" 1 "1: #derive(Debug): field 'q' of T holds Vec, $NT" "${D}struct T { q: Vec; }\n$END"
refused N6 "a dyn" 0 "#derive reads named field types; 'q' is a dyn (in the declaration of T)" "${D}struct T { q: dyn Q; }\n$END"
refused N7 "a tuple beside Serialize" 0 "#derive reads named field types; 'q' is a tuple (in the declaration of T)" "${D}#derive(Serialize)\nstruct T { q: (i64, i64); }\n$END"
refused N7 "... beside accessors" 0 "#derive reads named field types; 'q' is a tuple (in the declaration of T)" "#derive(accessors)\n${D}struct T { q: (i64, i64); }\n$END"
refused N8 "a boxed enum with a payload" 0 "#derive: unexpected '(' (a variant with a payload; a derive takes one in an \`enum E: union\` alone) in the body of T" "${D}enum T { V(a); W; }\n$END"

echo "P — the parser's refusal, alone"
refused P1 "a tuple of an i32" 2 "21: a tuple element is i64, f64 or bool, not 'i32'" "${D}struct T { q: (i64, i32); b; }\n$USE"
refused P1 "... of one" 2 "15: a tuple type has 2 or more elements - write the one type without parentheses" "${D}struct T { q: (i64); b; }\n$USE"
refused P1 "... with a trailing comma" 2 "24: a trailing comma in a tuple type" "${D}struct T { q: (i64, i64,); b; }\n$USE"
refused P1 "... in an array" 2 "15: array field 'q' takes an integer, f64, f32, bool or struct element, not a tuple" "${D}struct T { q: (i64, i64)[2]; b; }\n$USE"
refused P2 "a tuple as a payload" 2 "19: variant 'V' cannot carry a tuple - name a struct that holds its elements" "${D}enum T: union { V((i64, i64)); W(); }\n$USE"
refused P3 "a value for a field" 2 "17: expected identifier, got '='" "${D}struct T { a; b = 4; }\n$USE"
refused P7 "an array of Vecs" 2 "15: array field 'q' takes an integer, f64, f32, bool or struct element, not 'Vec'" "${D}struct T { q: Vec<i64>[2]; b; }\n$USE"
refused P7 "a pointer to a dyn" 3 "16: a pointer to dyn Tr is refused - a dyn is a two-word value; point at a record that holds one (\`struct R { o: dyn ..; }\`, \`*R\`)" \
    "trait Tr { fn m(self): i64; }\n${D}struct T { q: *dyn Tr; b; }\n$USE"
refused P7 "fields parted by a comma" 2 "18: expected identifier, got ','" "${D}struct T { q: i64, b; }\n$USE"
refused P4 "a body never closed" 3 "1: expected identifier, got reserved keyword 'fn' (cannot be used as an identifier; rename the variable/field/fn)" "${D}enum T { A; B;\nfn u(): i64 { return 0; }\n"
refused P5 "a derived struct behind the first statement: its Debug is stepped" 4 "1: a \`struct\` declaration must come before the first top-level statement (line $((N + 2)))" \
    "var a = 1;\na = 2;\n${D}struct T { s: Str; u: u64; v: Vec<T>; w: i16[2]; }\nsyscall(60, a);\n"
refused P6 "a struct below its use" 2 "15: struct field type 'Q' is declared after its use; declare it before 'T'" "${D}struct T { q: Q; }\n${D}struct Q { a; }\n$END"

echo "O — the options"
NQ="name takes the type's name in quotes: name = \"DVec3\""
S='struct T { a; }\nsyscall(60, 0);\n'
refused O1 "name with no value" 1 "20: #derive(Debug): $NQ" "#derive(Debug, name)\n$S"
refused O1 "... no quotes" 1 "23: #derive(Debug): $NQ" "#derive(Debug, name = Z)\n$S"
refused O2 "an empty name" 1 "24: #derive(Debug, name): the name is empty" "#derive(Debug, name = \" \")\n$S"
refused O3 "a backslash" 1 "25: #derive(Debug, name): the name holds no backslash and no control byte" "#derive(Debug, name = \"a\\\\\\\\b\")\n$S"
refused O4 "given twice" 1 "28: #derive(Debug): option 'name' is given twice" "#derive(Debug, name = \"a\", name = \"b\")\n$S"
refused O5 "... on two lines" 2 "1: #derive(Debug): option 'name' is given twice, on this line and on one above it" "#derive(Debug, name = \"a\")\n#derive(Debug, name = \"b\")\n$S"
refused O6 "on an enum" 1 "1: #derive(Debug, name) applies to a struct; E is an enum, whose text is its variant's name" "#derive(Debug, name = \"a\")\nenum E { A; }\n$END"
refused O7 "a Serialize's option" 1 "16: #derive(Debug): unknown option 'array' (it takes name)" "#derive(Debug, array)\n$S"
refused O7 "Debug's, of Serialize" 1 "20: #derive(Serialize): unknown option 'name' (it takes writer, array, names, validate, strict, serde_floats and matrix)" "#derive(Serialize, name = \"a\")\n$S"
refused O8 "two derives in one line" 1 "16: #derive(Debug): one derive a line -- write #derive(Serialize) on a line of its own" "#derive(Debug, Serialize)\n$S"

echo "L — what Debug alone brings"
runs L1 "a type with no float: neither lib/float_text.cyr nor bayan" 'T { n: 1, s: "x", v: [2] }' \
    "${D}struct T { n: i8; s: Str; v: Vec<i64>; }\n${SHOW}fn m(): i64 { var t: T; t.n = 1; t.s = str_from(\"x\"); t.v = vec_new(); vec_push(t.v, 2); var sb = str_builder_new(); T_debug(&t, sb, 0); return show(sb); }\nsyscall(60, m());\n"
comp "${D}struct T { n: i8; s: Str; v: Vec<i64>; }\n${D}enum E: union { V(T); W(); }\n${D}enum K { A; }\n$END"
g=$(CYRIUS_DCE_VERBOSE=1 "$CC" < "$T/r.cyr" 2>&1 > /dev/null | sed -n 's/^  dead: \(.*\)$/\1/p' | grep -E '^(_?(T|E|K)_|_cy_)' | LC_ALL=C sort | paste -sd' ' -)
w='E_debug K_debug T_debug _E_debug_at _K_debug_at _T_debug_at _cy_dbg_at _cy_dbg_end _cy_dbg_esc _cy_dbg_i64 _cy_dbg_i8 _cy_dbg_nl _cy_dbg_ptr _cy_dbg_quote _cy_dbg_str _cy_dbg_top _cy_dbg_vec'
if [ "$g" = "$w" ]; then ok "L2: the fns written, and no other"; else bad "L2: the fns written are '$g', want '$w'"; fi

FZ='fn m(): i64 { var t: T; memset(&t, 0, sizeof(T)); var sb = str_builder_new(); T_debug(&t, sb, 0); return show(sb); }\nsyscall(60, m());\n'
runs L3 "a *fn( .. ) that returns a dyn: one field, and the next" 'T { a: 0, f: 0, z: 0 }' \
    "trait Tr { fn m(self): i64; }\n${D}struct T { a; f: *fn(i64, Vec<i64>): dyn Tr; z; }\n${SHOW}$FZ"
runs L4 "a *fn( .. ) that returns nothing, and the next" 'T { a: 0, f: 0, z: 0 }' "${D}struct T { a; f: *fn(i64); z; }\n${SHOW}$FZ"

echo "J — an enum that derives Debug alone, in a struct that derives Serialize"
runs J1 "its JSON fns are the program's" '{"k":"own"}T { k: KA }' \
    "include \"lib/result.cyr\"\ninclude \"lib/hashmap.cyr\"\ninclude \"lib/io.cyr\"\ninclude \"lib/bayan.cyr\"\n${D}enum K { KA = 2; KB; }\nfn K_to_json(p, sb): i64 { str_builder_add_cstr(sb, \"\\\\\"own\\\\\"\"); return 0; }\nfn K_from_json(p): i64 { return 0; }\n#derive(Serialize)\n${D}struct T { k: K; }\n${SHOW}fn m(): i64 { var t: T; t.k = KA; var sb = str_builder_new(); T_to_json(&t, sb); t.debug(sb, 0); return show(sb); }\nsyscall(60, m());\n"

echo "U — a T_debug of the program's"
OWN='fn T_debug(p, sb, alt): i64 { return str_builder_add_cstr(sb, "mine"); }\n'
# <row> <what> <want on stdout> <line of the second definition below the header> <source>: builds with that one warning
later() {
    comp "$5"
    want="warning:<source>:$((N + $4)):"
    got=$(grep -E '^(error|warning)' "$T/r.err")
    if [ "$rc" -ne 0 ]; then bad "$1: $2 — rc $rc: $got"; return; fi
    case $got in "$want"*": duplicate fn 'T_debug' (last definition wins; first defined in <source>)") ;; *) bad "$1: $2 — said '$got'"; return ;; esac
    chmod +x "$T/r.bin"; got=$("$T/r.bin" 2>&1) || true
    if [ "$got" = "$3" ]; then ok "$1: $2"; else bad "$1: $2 — '$got', want '$3'"; fi
}
later U1 "above the type: the derive's wins" 'T { x: 0 }' 3 "$OWN${D}struct T { x; }\n${SHOW}$FZ"
later U1 "below it: the program's" 'mine' 3 "${D}struct T { x; }\n$OWN${SHOW}$FZ"
for w in above below; do
    OWN2='fn T_debug(p, sb): i64 { return 0; }\n'
    if [ $w = above ]; then comp "$OWN2${D}struct T { x; }\n$END"; else comp "${D}struct T { x; }\n$OWN2$END"; fi
    if [ "$rc" -ne 0 ] && grep -q "^error:.*: duplicate fn 'T_debug' disagrees about arity" "$T/r.err"; then ok "U2: two parameters, $w it: the build stops"
    else bad "U2: two parameters, $w it — rc $rc, '$(grep -m1 '^error' "$T/r.err")'"; fi
done

echo "G — beside accessors"
A='#derive(accessors)\n'
JH='include "lib/result.cyr"\ninclude "lib/hashmap.cyr"\ninclude "lib/io.cyr"\ninclude "lib/bayan.cyr"\n'
made() { echo "1: #derive: field '$1' of T has the getter T_$1, which is #derive($2)'s fn -- rename the field or drop one derive"; }
refused G1 "a field called debug" 1 "$(made debug Debug)" "$A${D}struct T { n; debug: bool; }\n$END"
refused G1 "... the other way round, an array" 1 "$(made debug Debug)" "$D${A}struct T { debug: i64[2]; n; }\n$END"
runs G1 "... it is a field like any other under Debug alone" 'T { debug: 0, n: 0 }' "${D}struct T { debug; n; }\n${SHOW}$FZ"
refused G2 "to_json beside Serialize" 5 "$(made to_json Serialize)" "$JH$A#derive(Serialize)\nstruct T { to_json; }\n$END"
refused G2 "to_json_a beside Deserialize" 5 "$(made to_json_a Deserialize)" "$JH$A#derive(Deserialize)\nstruct T { to_json_a; }\n$END"
refused G3 "a set_x beside an x" 1 "1: #derive: field 'set_x' of T has the getter T_set_x, which is the setter of its field 'x' -- rename one of them" "${A}struct T { set_x; n; x; }\n$END"
runs G3 "... with no x" '' "${A}struct T { set_x; n; }\nfn m(): i64 { var t: T; T_set_set_x(&t, 5); return T_set_x(&t) - 5; }\nsyscall(60, m());\n"
# the getter and the fn take one parameter each: the last wins, with the warning, as before
comp "$JH$A#derive(Serialize)\nstruct T { from_json; n; }\n$END"
if [ "$rc" -eq 0 ] && grep -q "^warning:.*: duplicate fn 'T_from_json' (last definition wins" "$T/r.err"; then ok "G4: from_json beside Serialize builds, with the warning"
else bad "G4: from_json beside Serialize — rc $rc, '$(grep -m1 -E '^(error|warning)' "$T/r.err")'"; fi

echo "X — a type the walk does not read"
mkdir "$T/x" && cp -r "$ROOT/src" "$T/x/src" && ln -s "$ROOT/lib" "$T/x/lib"
sed -i 's/{ return PP_DFNPTR(base, p, end); }/{ return p; }/' "$T/x/src/frontend/lex/pp/derive.cyr"
if cmp -s "$ROOT/src/frontend/lex/pp/derive.cyr" "$T/x/src/frontend/lex/pp/derive.cyr"; then bad "X1: the edit changes nothing"
elif ! (cd "$T/x" && "$CC" < src/main.cyr > "$T/xcc" 2> /dev/null) || [ ! -s "$T/xcc" ]; then bad "X1: the edited compiler does not build"
else
    chmod +x "$T/xcc"; KEEP=$CC; CC="$T/xcc"
    UNREAD="#assert failed: #derive cannot read the declaration of T: a field's type is one it does not know, and the fields from there on have no code"
    refused X1 "under Debug" 2 "32: $UNREAD" "${D}struct T { a; f: *fn(i64); z; }\n$END"
    refused X1 "... Serialize" 6 "32: $UNREAD" "$JH#derive(Serialize)\nstruct T { a; f: *fn(i64); z; }\n$END"
    refused X1 "... accessors" 2 "32: $UNREAD" "${A}struct T { a; f: *fn(i64); z; }\n$END"
    refused X1 "... an inline enum" 2 "36: $UNREAD" "${D}enum T: union { W(); V(*fn(i64)); }\n$END"
    refused X1 "a type the parser refuses has its error alone" 2 "21: a tuple element is i64, f64 or bool, not 'i32'" "${D}struct T { q: (i64, i32); b; }\n$USE"
    CC=$KEEP
fi

echo "S — one file of a project"
comp "${D}struct T { q: Q; two: Q[2]; v: Vec<Q>; x: f64; }\n${D}enum E: union { V(Q); W(); }\n" --syntax-only
# the parser's "unknown type" lint passes over; the derive adds nothing
if ! grep -q 'derive' "$T/r.err"; then ok "S1: a type and a printer other files have"; else bad "S1: $(grep -m1 'derive' "$T/r.err")"; fi
comp "${D}struct T { q: u128; }\n" --syntax-only
if [ "$rc" -ne 0 ]; then ok "S2: a u128 is in no file"; else bad "S2: a u128 passes lint"; fi

if [ "$rows" -lt 70 ]; then bad "only $rows rows ran (floor 70)"; fi
echo "$G: $((rows - fails)) passed, $fails failed"
[ "$fails" -eq 0 ] || { echo "FAIL: $G"; exit 1; }
echo "PASS: $G"
