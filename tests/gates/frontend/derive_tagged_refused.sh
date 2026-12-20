#!/bin/sh
# derive_tagged_refused.sh — 6.7.23: what `#derive(Serialize)` does not take of an enum with payloads, each refused once and by
# name (issues/archived/2026-11-11-derive-json-no-vector-array-or-tagged-variant-shapes.md, ask 2; stage 2 of
# proposals/archived/2026-12-02-data-carrying-enum-variants.md). What it takes: tests/tcyr/crossos/derive_tagged_variants.tcyr.
#
# ⛔ WHY. The codecs read and write a payload at +8 of an inline value. A boxed enum's value is an address and a `: stack`
# one's two registers, so a codec written for either would write `null` or another allocation's bytes; a payload whose type
# has no codec would be read as zeros, at a size the preprocessor does not know. And a variant the PARSER refuses has one
# error to read: its codecs' undefined functions and its holder's layout check stood behind it.
#
#   B  a boxed and a `: stack` enum with a payload: the message names `enum E: union`
#   T  a payload type with no JSON codec: a plain struct (also one whose size changes nothing), an accessors-only one, a
#      plain enum no derive reads, a generic's instance, a type nobody declares; a `Vec<Str>`; a struct's field typed with an
#      instance, and a `Vec` of one or of `Vec`s in either
#   P  the parser's refusals, each alone, the program calling every codec and a derived struct holding the enum; a struct's too
#   D  the enum declared below its use: in a field and in a `Vec`, as a struct is
#   O  the options and derives that are a struct's; a payload that derives the writer alone; the reader `writer` leaves out
#   K  a variant and its enum both called as the codecs' own variables are
#
# mutant: boxed_taken src/frontend/lex/pp/derive.cyr PP_DPAYLOAD "    if (_pp_decl_un == 0) {" => "    if (_pp_decl_un == 2) {" -> "B1"
# mutant: payload_unread src/frontend/lex/pp/tagged.cyr PP_DTAG_CHECK "{ PP_DTAG_BAD(S, i); }" => "{ return 0; }" -> "T1"
# mutant: stub_dropped src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "return PP_DTAG_STUB(S, out, op, wo);" => "return op;" -> "P1"
# mutant: instance_unnamed src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    PP_DGEN_CHECK(S, field_count);" => "" -> "T9"
# mutant: struct_unstubbed src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    if (_pp_dfull == 0) { return PP_DTAG_STUB(S, out, op, wo); }" => "    if (_pp_decl_un == 1) { if (_pp_dfull == 0) { return PP_DTAG_STUB(S, out, op, wo); } }" -> "P11"
# mutant: word_unread src/frontend/lex/pp/derive.cyr PP_DERIVE_HEADER "{ _pp_decl_un = 0 - 1; }" => "{ _pp_decl_un = 0; }" -> "P9"
# mutant: below_is_enum src/frontend/lex/pp/serialize.cyr PP_DERIVE_ENUM "    return load64(r + 16) == 0;" => "    return 1;" -> "D1"
# mutant: below_has_pairs src/frontend/lex/pp/serialize.cyr PP_DERIVE_OPEN "    if (r > 0) { if (load64(r + 16) == 1) { return 0; } }" => "" -> "D1"
# mutant: variant_is_field src/frontend/lex/pp/serialize.cyr PP_DRDR_BAD "if (_pp_decl_un == 1) {" => "if (_pp_decl_un == 2) {" -> "O5"
# mutant: both_names src/frontend/lex/pp/derive.cyr PP_DVCONST "if (_pp_dlocal(_pp_dsn) == 1) {" => "if (_pp_dlocal(_pp_dsn) == 2) {" -> "K1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=derive_tagged_refused
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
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
include "lib/result.cyr"
include "lib/fnptr.cyr"
include "lib/bayan.cyr"'
N=$(printf '%s\n' "$HDR" | wc -l)
# every codec called, and a struct that holds the enum
USE='#derive(Serialize)\nstruct H { a: i32; e: E; v: Vec<E>; }\nfn u(): i64 {\n    var sb = str_builder_new();\n    E_to_json(0, sb); E_to_json_a(0, 0, sb); H_to_json(0, sb);\n    return E_from_json_str("x") + H_from_json_str("x") + H_from_json(0);\n}\nsyscall(60, u());\n'
# <row> <what> <line below the header, 0 for a message with no place> <`col: text`, or the text> <source, printf %b>: the first
# diagnostic is that one, and it is the only one
refused() {
    { printf '%s\n' "$HDR"; printf '%b' "$5"; } > "$T/r.cyr"
    rc=0
    "$CC" < "$T/r.cyr" > "$T/r.bin" 2> "$T/r.err" || rc=$?
    want="error: $4"
    [ "$3" -eq 0 ] || want="error:<source>:$((N + $3)):$4"
    got=$(grep -E '^(error|warning)' "$T/r.err")
    if [ "$rc" -eq 0 ]; then bad "$1: $2 BUILT (rc 0)"
    elif [ "$got" != "$want" ]; then bad "$1: $2 — said '$got', want '$want'"
    else ok "$1: $2"; fi
}

echo "B — a payload that is not stored inline"
BAD="#derive: unexpected '(' (a variant with a payload; a derive takes one in an \`enum E: union\` alone) in the body of E"
refused B1 "a boxed enum" 0 "$BAD" '#derive(Serialize)\nenum E { V(a); W; }\nsyscall(60, 0);\n'
refused B2 "... its payload-less variant" 0 "$BAD" '#derive(Deserialize)\nenum E { A; W(); }\nsyscall(60, 0);\n'
refused B3 "a : stack enum" 0 "$BAD" '#derive(Serialize)\nenum E: stack { V(a); W(); }\nsyscall(60, 0);\n'

echo "T — a payload type with no codec"
nocodec() {   # <row> <what> <derive's line> <type> <source>
    refused "$1" "$2" "$3" "1: #derive: variant 'V' of E carries $4, which has no JSON codec -- a payload is an integer, f64, f32, bool, Str, cstring, a pointer, a Vec, or a struct or an enum with a #derive(Serialize) of its own above this one" "$5"
}
nocodec T1 "a plain struct" 2 Q 'struct Q { x; y; }\n#derive(Serialize)\nenum E: union { V(Q); W(); }\nsyscall(60, 0);\n'
nocodec T2 "... beside a larger payload" 2 Q 'struct Q { x; }\n#derive(Serialize)\nenum E: union { V(Q); X(f64); }\nsyscall(60, 0);\n'
nocodec T3 "an accessors-only struct" 3 Q '#derive(accessors)\nstruct Q { x; }\n#derive(Serialize)\nenum E: union { V(Q); }\nsyscall(60, 0);\n'
nocodec T4 "a plain enum no derive reads" 2 Q 'enum Q { x; y; }\n#derive(Serialize)\nenum E: union { V(Q); }\nsyscall(60, 0);\n'
nocodec T5 "an instance of a generic struct" 2 'Q<i64>' 'struct Q<T> { v: T; }\n#derive(Serialize)\nenum E: union { V(Q<i64>); }\nsyscall(60, 0);\n'
nocodec T6 "a type nobody declares" 1 Nope '#derive(Serialize)\nenum E: union { V(Nope); }\nsyscall(60, 0);\n'
nocodec T7 "a u128" 1 u128 '#derive(Serialize)\nenum E: union { V(u128); }\nsyscall(60, 0);\n'
refused T8 "a Vec<Str>" 0 '#derive Vec<Str> field is not supported (use Vec<int>/Vec<f64>/Vec<#derive-struct>)' \
    '#derive(Serialize)\nenum E: union { V(Vec<Str>); }\nsyscall(60, 0);\n'
WI='which has no JSON codec -- a Vec is one of integers, of f64 or of a type with a #derive(Serialize) of its own, and no instance of a generic struct has one'
for t in 'Q<i64>' 'Vec<Q<i64>>' 'Vec<Vec<i64>>' 'Vec<Vec<f64>>'; do
    refused T9 "a struct's field, $t" 2 "1: #derive: field 'f' of S holds $t, $WI" "struct Q<T> { v: T; }\n#derive(Serialize)\nstruct S { a; f: $t; z; }\nsyscall(60, 0);\n"
done
refused T10 "a payload that is a Vec of one" 2 "1: #derive: variant 'V' of E holds Vec<Q<i64>>, $WI" 'struct Q<T> { v: T; }\n#derive(Serialize)\nenum E: union { W(); V(Vec<Q<i64>>); }\nsyscall(60, 0);\n'

echo "P — the parser's refusal, alone"
D='#derive(Serialize)\n'
refused P1 "named fields" 2 "24: variant 'V' takes one payload type, not named fields - name a struct that holds them" "${D}enum E: union { X(); V(a: f64, b: f64); }\n$USE"
refused P2 "two types" 2 "27: variant 'V' takes one payload type - name a struct that holds them all" "${D}enum E: union { X(); V(f64, f64); }\n$USE"
refused P3 "an inline array" 2 "19: variant 'V' cannot carry an inline array by itself - put it in a struct (\`struct K { b: u8[16]; }\`) and carry that" \
    "${D}enum E: union { V(i64[4]); W(); }\n$USE"
refused P4 "a tuple" 2 "19: variant 'V' cannot carry a tuple - name a struct that holds its elements" "${D}enum E: union { V((i64, i64)); W(); }\n$USE"
refused P5 "a dyn" 3 "19: variant 'V' cannot carry a dyn - another variant's payload would write its words" \
    "trait Tr { fn a(self): i64; }\n${D}enum E: union { V(dyn Tr); W(); }\n$USE"
refused P6 "a member with no ( )" 2 "25: a variant of a \`: union\` enum that carries nothing is declared \`W()\`" "${D}enum E: union { V(f64); W; }\n$USE"
refused P7 "no payload at all" 2 "9: enum 'E' has no variant with a payload - declare it without \`: union\`" "${D}enum E: union { V(); W(); }\n$USE"
refused P8 "the enum in itself" 2 "19: variant 'V' cannot carry its own enum by value - carry a pointer to one, \`*E\`" "${D}enum E: union { V(E); W(); }\nsyscall(60, 0);\n"
refused P9 "a word that is neither stack nor union" 2 "9: expected stack or union, got identifier 'onion'" "${D}enum E: onion { V(f64); W(); }\nfn u(): i64 { var sb = str_builder_new(); E_to_json(0, sb); var t, v = E_from_json_str(\"x\"); return v; }\nsyscall(60, u());\n"
refused P10 "named fields, the type checked by a fn of the program's" 2 "19: variant 'V' takes one payload type, not named fields - name a struct that holds them" \
    "#derive(Serialize, validate = f)\nenum E: union { V(a: f64); }\nfn f(p): i64 { return 0; }\nfn u(): i64 { var t, v = E_try_from_json_str(\"x\"); return v; }\nsyscall(60, u());\n"

# a struct's codecs, the program calling each: they were written for the fields before the refused one
SU='fn u(): i64 { var sb = str_builder_new(); S_to_json(0, sb); S_to_json_a(0, 0, sb); return S_from_json_str("x") + S_from_json(0); }\nsyscall(60, u());\n'
refused P11 "a struct's Vec of pointers" 2 "22: expected identifier, got '*'" "${D}struct S { a; f: Vec<*i64>; z; }\n$SU"
refused P11 "... a Vec never closed" 2 "25: expected '>', got ';'" "${D}struct S { a; f: Vec<i64; z; }\n$SU"
refused P11 "... a value for a field" 2 "14: expected identifier, got '='" "${D}struct S { a = 3; z; }\n$SU"

echo "D — declared below its use"
refused D1 "in a field" 2 "15: struct field type 'E' is declared after its use; declare it before 'S'" \
    "${D}struct S { e: E; k; }\n${D}enum E: union { V(f64); }\nfn u(): i64 { return S_from_json(0) + S_from_json_str(0); }\nsyscall(60, u());\n"
refused D2 "in a Vec" 2 "19: struct field type 'E' is declared after its use; declare it before 'S'" \
    "${D}struct S { e: Vec<E>; k; }\n${D}enum E: union { V(f64); }\nfn u(): i64 { return S_from_json(0) + S_from_json_str(0); }\nsyscall(60, u());\n"

echo "O — the options"
U='enum E: union { V(f64); W(); }\nsyscall(60, 0);\n'
refused O1 "array" 1 "1: #derive(Serialize, array) applies to a struct; E is an enum" "#derive(Serialize, array)\n$U"
refused O2 "matrix" 1 "1: #derive(Serialize, matrix) applies to a struct; E is an enum" "#derive(Serialize, matrix = a(b, c))\n$U"
ACC="#derive(accessors) applies to a struct; E is an enum (its members are constants, not fields -- derive Serialize / Deserialize for an enum)"
refused O3 "accessors, stacked" 0 "$ACC" "#derive(Serialize)\n#derive(accessors)\n$U"
refused O4 "one name short" 1 "29: #derive(Serialize, names): 1 name for 2 variants of E -- one each, in order" "#derive(Serialize, names = \"a\")\n$U"
refused O5 "a payload that derives the writer alone" 3 "1: #derive: variant 'V' of E has no reader: Q derives the writer alone -- derive both directions for Q, or the writer alone for E" \
    '#derive(Serialize, writer)\nstruct Q { x; }\n#derive(Serialize)\nenum E: union { V(Q); }\nsyscall(60, 0);\n'
refused O6 "a holder that reads one that derives the writer alone" 3 "1: #derive: field 'e' of S has no reader: E derives the writer alone -- derive both directions for E, or the writer alone for S" \
    '#derive(Serialize, writer)\nenum E: union { V(f64); }\n#derive(Serialize)\nstruct S { e: E; }\nsyscall(60, 0);\n'
refused O7 "validate beside writer" 1 "1: #derive: writer and validate contradict each other on E -- the first asks for no reader, the second checks what one decoded" \
    "#derive(Serialize, writer, validate = f)\n$U"

echo "K — names the codecs use themselves"
refused K1 "an inline enum and its variant" 1 "1: #derive: the enum 'sb' and its variant '_t' both have a name the derived codecs use themselves -- rename one of them" \
    '#derive(Serialize)\nenum sb: union { _t(f64); }\nsyscall(60, 0);\n'

if [ "$rows" -lt 39 ]; then bad "only $rows rows ran (floor 39)"; fi
echo "$G: $((rows - fails)) passed, $fails failed"
[ "$fails" -eq 0 ] || { echo "FAIL: $G"; exit 1; }
echo "PASS: $G"
exit 0
