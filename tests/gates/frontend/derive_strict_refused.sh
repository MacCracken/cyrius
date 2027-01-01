#!/bin/sh
# check: serial — row C1 compares two times; the parallel check.sh runs it alone, after its pool (6.8.9)
# derive_strict_refused.sh — 6.8.9: what `#derive(.., strict)` does not take, each refused once and by name; the filed program
# with the option; and what a refusal costs. What the readers read and refuse: tests/tcyr/crossos/derive_strict.tcyr.
#
# ⛔ WHY. A strict reader refuses a document that does not fit its type. A type in it whose own reader is not strict would be a
# hole in that: its fields would read as 0 again. The user's rule (2027-01-01) is that a strict type holds strict types only,
# and that the build says so, with the field and the type.
#
#   R  the filed repro VERBATIM but for the option at its derive, on either derive's line: five documents refused, one read
#   H  a type held whose reader is not strict: a plain derive's, one with no derive, one derived below, the writer's alone; as a
#      field, a Vec, an array, a matrix, a payload; and what may be held: a plain enum, a strict one, itself; a plain holder
#   T  a type no derive reads at all: no advice to derive it
#   O  beside `writer`; on a plain enum, after each word; given twice; with a value; an option of the other derives; on both lines
#   P  `T_from_json(pairs)` is not written, and a call of it is refused by name; a field of the name has its getter
#   S  the codecs of a body that the parser refuses, and of a refused redeclaration: the one error is the parser's
#   L  two linked modules that each derive a strict type: the helpers are no global names; lint reads a file alone
#   C  one missing field among 32,000 unknown names: no more than five times what the same document takes to read. The names of
#      the fields were walked once a field: 3.7 s where a reading takes 30 ms
#
# mutant: not_checked src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    if (st == 1) { PP_DST_CHECK(S, field_count); }" => "" -> "H1"
# mutant: vec_unasked src/frontend/lex/pp/strict.cyr PP_DST_CHECK "t = _pp_dvel; need = 1; } }" => "t = _pp_dvel; } }" -> "H2"
# mutant: array_unasked src/frontend/lex/pp/strict.cyr PP_DST_CHECK "need = PP_DARR_FAM(S, i) == 131072;" => "need = 0;" -> "H3"
# mutant: variant_is_field src/frontend/lex/pp/strict.cyr PP_DST_BAD "if (_pp_decl_un == 1) {" => "if (_pp_decl_un == 2) {" -> "H5"
# mutant: holder_walk_unwritten src/frontend/lex/pp/serialize.cyr PP_DKIND_SHARED "if (PP_DERIVE_OPEN(PP_DFT(S, i)) == 91)" => "if (PP_DERIVE_OPEN(PP_DFT(S, i)) == 92)" -> "H11"
# mutant: bare_vec_passes src/frontend/lex/pp/strict.cyr PP_DST_CHECK "need = PP_CSEQ(t, \"u128\") == 0;" => "need = PP_DST_BUILTIN(t) == 0;" -> "T1"
# mutant: builtin_cured src/frontend/lex/pp/strict.cyr PP_DST_BAD "if (PP_DST_BUILTIN(tn) == 1) {" => "if (PP_DST_BUILTIN(tn) == 2) {" -> "T1"
# mutant: writer_beside src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if (_pp_dwriter() == 1) { _pp_dwriter_none(S, \"strict\"," => "if (_pp_dwriter() == 2) { _pp_dwriter_none(S, \"strict\"," -> "O1"
# mutant: plain_enum_taken src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "        if (is_enum > _pp_decl_un) {\n            var w" => "        if (is_enum == 2) {\n            var w" -> "O2"
# mutant: pairs_written src/frontend/lex/pp/accessor.cyr PP_DACC_MADE "if (_pp_darray() + _pp_dstrict() == 0) {" => "if (_pp_darray() == 0) {" -> "P2"
# mutant: stub_forgets src/frontend/lex/pp/tagged.cyr PP_DTAG_STUB "    if (_pp_dstrict() == 1) {" => "    if (_pp_dstrict() == 2) {" -> "S1"
# mutant: helpers_unknown src/frontend/parse/fn/def.cyr _dl_dname_mat "    return _dl_dname_strict(p, fam >> 18);" => "    return 0;" -> "S2"
# mutant: entry_unknown src/frontend/parse/fn/def.cyr _dl_dname "if (PP_CSEQ(p + j, \"from_json_why\") == 1) { return 1; }" => "" -> "S2"
# mutant: unseen_refused src/frontend/lex/pp/strict.cyr PP_DST_CHECK "PP_DERIVE_STRICT(t) + _pp_dunseen(t) == 0" => "PP_DERIVE_STRICT(t) == 0" -> "L2"
# mutant: walk_a_field src/frontend/lex/pp/strict.cyr PP_DST_H_DONE "if (i >= 0) { store8(" => "c = 0; while (c < 200) { _cy_json_key(load64(t), load64(t + 8), nm); c = c + 1; }\\nif (i >= 0) { store8(" -> "C1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=derive_strict_refused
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
# <source, printf %b>: behind the header into $T/r.cyr, compiled; rc in $rc, the diagnostics in $got
build() {
    { printf '%s\n' "$HDR"; printf '%b' "$1"; } > "$T/r.cyr"
    rc=0
    "$CC" < "$T/r.cyr" > "$T/r.bin" 2> "$T/r.err" || rc=$?
    got=$(grep -E '^(error|warning)' "$T/r.err" || :)
}
# <row> <what> <line below the header> <`col: text`> <source>: the first diagnostic is that one, and the only one
refused() {
    build "$5"
    if [ "$rc" -eq 0 ]; then bad "$1: $2 BUILT (rc 0)"
    elif [ "$got" != "error:<source>:$((N + $3)):$4" ]; then bad "$1: $2 — said '$got', want 'error:<source>:$((N + $3)):$4'"
    else ok "$1: $2"; fi
}
# <row> <what> <source>: builds with no word, and exits 7
runs() {
    build "$3"
    if [ "$rc" -ne 0 ] || [ -n "$got" ]; then bad "$1: $2 — rc $rc: $got"; return 0; fi
    chmod +x "$T/r.bin"; x=0; "$T/r.bin" > /dev/null 2>&1 || x=$?
    if [ "$x" -eq 7 ]; then ok "$1: $2"; else bad "$1: $2 — exit $x, want 7"; fi
}
D='#derive(Serialize)\n'
X='#derive(Serialize, strict)\n'
E0='syscall(60, 0);\n'

echo "R — the filed repro"
RP="$ROOT/docs/development/issues/repros/2027-01-01-generated-json-readers-have-no-strict-form.cyr"
[ -f "$RP" ] || RP="$ROOT/docs/development/issues/archived/repros/2027-01-01-generated-json-readers-have-no-strict-form.cyr"
[ -f "$RP" ] || { echo "FAIL: $G: the filed repro is missing (issues/repros/ and archived/repros/)"; exit 1; }
WANT='right: tick 7, x 3
no tick: refused
tick is a text: refused
tick is null: refused
tick, a u64, is -7: refused
something behind it: refused'
for o in 'Serialize, strict)' 'Serialize)\n#derive(Deserialize, strict)'; do
    { printf 'include "lib/syscalls.cyr"\n'; sed "s/^#derive(Serialize)\$/#derive($o/" "$RP"; } > "$T/p.cyr"
    rc=0; "$CC" < "$T/p.cyr" > "$T/p" 2> "$T/p.err" || rc=$?
    if [ "$rc" -ne 0 ]; then bad "R1: #derive($o — $(grep -m1 '^error' "$T/p.err")"; continue; fi
    chmod +x "$T/p"; x=0; g=$("$T/p" 2>&1) || x=$?
    if [ "$x" -eq 0 ] && [ "$g" = "$WANT" ]; then ok "R1: #derive($o"; else bad "R1: #derive($o — exit $x: $g"; fi
done

echo "H — a type that is held"
no() { refused "$1" "$2" "$3" "1: #derive(.., strict): $4, which has no strict reader -- give Q a #derive(.., strict) of its own, above this one" "$5$E0"; }
no H1 "a plain derive's, a field" 3 "field 's' of T holds Q" "${D}struct Q { x; }\n${X}struct T { a; s: Q; }\n"
no H1 "... derived twice, plain both times" 4 "field 's' of T holds Q" "${D}#derive(Deserialize)\nstruct Q { x; }\n${X}struct T { a; s: Q; }\n"
no H2 "... a Vec of it" 3 "field 'v' of T holds Q" "${D}struct Q { x; }\n${X}struct T { a; v: Vec<Q>; }\n"
no H3 "... an array of it" 3 "field 'w' of T holds Q" "${D}struct Q { x; }\n${X}struct T { a; w: Q[2]; }\n"
no H4 "... a matrix of it" 3 "field 'm' of T holds Q" "${D}struct Q { x; }\n#derive(Serialize, strict, matrix = m(r, c))\nstruct T { m: *Q; r; c; }\n"
no H5 "... a payload" 3 "variant 'V' of T holds Q" "${D}struct Q { x; }\n${X}enum T: union { V(Q); W(); }\n"
no H5 "... a payload that is a Vec of it" 3 "variant 'V' of T holds Q" "${D}struct Q { x; }\n${X}enum T: union { V(Vec<Q>); W(); }\n"
no H6 "a plain inline enum" 3 "field 's' of T holds Q" "${D}enum Q: union { V(i64); W(); }\n${X}struct T { a; s: Q; }\n"
no H7 "a struct with no derive, which the plain scanner passes over in silence" 2 "field 's' of T holds Q" "struct Q { x; }\n${X}struct T { a; s: Q; }\n"
no H7 "... with accessors alone" 3 "field 's' of T holds Q" "#derive(accessors)\nstruct Q { x; }\n${X}struct T { a; s: Q; }\n"
no H7 "... a plain enum with none" 2 "field 's' of T holds Q" "enum Q { A; B; }\n${X}struct T { a; s: Q; }\n"
no H8 "a strict one that is derived below" 1 "field 's' of T holds Q" "${X}struct T { a; s: Q; }\n${X}struct Q { x; }\n"
refused H9 "one that derives the writer alone" 3 "1: #derive: field 's' of T has no reader: Q derives the writer alone -- derive both directions for Q, or the writer alone for T" \
    "#derive(Serialize, writer)\nstruct Q { x; }\n${X}struct T { a; s: Q; }\n$E0"
runs H10 "what may be held: strict ones, a plain enum above and below, itself, a strict one in a plain type" \
    "${X}struct Q { x; }\n${X}enum U: union { V(Q); W(); }\n${D}enum A { A1; A2; }\n${X}struct T { s: Q; v: Vec<U>; w: Q[2]; e: A; f: Vec<B>; k: Vec<T>; }\n${D}enum B { B1; B2; }\n${D}struct P { s: Q; u: U; }\nalloc_init();\nsyscall(60, load64(Q_from_json_str(\"{\\\\\"x\\\\\":7}\")));\n"

# The pairs form of a plain holder finds the array by a helper of the inline arrays, which a strict type does not write: with no
# array field in the program it was an undefined function.
runs H11 "a strict one in the array form, held by a plain type in a program with no other array" \
    "#derive(Serialize, array, strict)\nstruct Q { x; y; }\n${D}struct P { s: Q; }\nalloc_init();\nvar d = \"{\\\\\"s\\\\\":[3,4]}\";\nvar p = P_from_json(bayan_json_parse(str_from(d)));\nsyscall(60, load64(p) + load64(P_from_json_str(d) + 8));\n"

echo "T — a type no derive reads"
none() { refused "$1" "$2" 2 "1: #derive(.., strict): field 'v' of T holds $3, which no derive reads -- a Vec is one of integers, of f64 or of a type with a #derive of its own" \
    "\n${X}struct T { a; v: $3; }\n$E0"; }
none T1 "a Vec<f32>" 'Vec<f32>'
none T1 "a Vec<bool>" 'Vec<bool>'
none T1 "a Vec<cstring>" 'Vec<cstring>'
none T1 "a Vec with no element type" Vec
build "${X}struct T { a; v: u128; }\n$E0"
g=$(printf '%s\n' "$got" | grep '^error' || :)
if [ "$rc" -ne 0 ] && [ "$g" = "error:<source>:$((N + 2)):18: \`u128\` is not supported as a field type yet" ]; then ok "T2: a u128 field is the parser's to refuse, as a plain type's"
else bad "T2: a u128 field — rc $rc: $got"; fi

echo "O — the option's place"
CON="contradict each other on T -- the first asks for no reader, the second says what one refuses"
refused O1 "beside writer" 1 "1: #derive: writer and strict $CON" "#derive(Serialize, writer, strict)\nstruct T { a; }\n$E0"
refused O1 "... on two lines" 1 "1: #derive: writer and strict $CON" "${X}#derive(Serialize, writer)\nstruct T { a; }\n$E0"
PE="applies to a struct or an \`enum E: union\`; T is a plain enum"
refused O2 "on a plain enum" 1 "1: #derive(Serialize, strict) $PE" "${X}enum T { A; B; }\n$E0"
refused O2 "... Deserialize's" 1 "1: #derive(Deserialize, strict) $PE" "#derive(Deserialize, strict)\nenum T { A; B; }\n$E0"
refused O3 "given twice" 1 "28: #derive(Serialize): option 'strict' is given twice" "#derive(Serialize, strict, strict)\nstruct T { a; }\n$E0"
refused O4 "with a value" 1 "27: #derive(Serialize): expected ',' or ')' before '='" "#derive(Serialize, strict = 1)\nstruct T { a; }\n$E0"
refused O5 "an option of accessors" 1 "20: #derive(accessors): unknown option 'strict' (it takes none)" "#derive(accessors, strict)\nstruct T { a; }\n$E0"
refused O5 "... of Debug" 1 "16: #derive(Debug): unknown option 'strict' (it takes name)" "#derive(Debug, strict)\nstruct T { a; }\n$E0"
runs O6 "on both lines, and a plain line of each word beside it" \
    "${X}#derive(Deserialize, strict)\n${D}#derive(Deserialize)\n#derive(accessors)\nstruct T { a; }\nalloc_init();\nif (T_from_json_str(\"{}\") == 0) { syscall(60, T_a(T_from_json_str(\"{\\\\\"a\\\\\":7}\"))); }\n$E0"

echo "P — the pairs form"
build "${X}struct T { a; }\nfn f(): i64 { return T_from_json(0); }\nsyscall(60, f());\n"
if [ "$rc" -ne 0 ] && printf '%s\n' "$got" | grep -q "undefined function 'T_from_json'"; then ok "P1: T_from_json is not written, and the call says so"
else bad "P1: a call of T_from_json — rc $rc: $got"; fi
runs P2 "a field of that name has its getter, an array's too, of two parameters" \
    "${X}#derive(accessors)\nstruct T { from_json: i64[2]; }\nalloc_init();\nvar t = T_from_json_str(\"{\\\\\"from_json\\\\\":[1,7]}\");\nsyscall(60, T_from_json(t, 1));\n"
refused P3 "a field from_json_why, whose getter would be the reader's name" 1 "1: #derive: field 'from_json_why' of T has the getter T_from_json_why, which is #derive(Serialize)'s fn -- rename the field or drop one derive" \
    "${X}#derive(accessors)\nstruct T { from_json_why; }\n$E0"

echo "S — a declaration that the parser refuses"
SU='fn u(): i64 { var w: i64[5]; var sb = str_builder_new(); T_to_json(0, sb); T_to_json_a(0, 0, sb); return T_from_json_str("x") + T_from_json_why("x", &w) + P_from_json_str("x") + P_from_json(0); }\nsyscall(60, u());\n'
refused S1 "a struct's body, every codec called and a plain type holding it" 2 "22: expected identifier, got '*'" "${X}struct T { a; f: Vec<*i64>; z; }\n${D}struct P { t: T; }\n$SU"
refused S1 "... an inline enum's" 2 "24: variant 'V' takes one payload type, not named fields - name a struct that holds them" \
    "${X}enum T: union { X(); V(a: f64, b: f64); }\n${D}struct P { t: T; }\n$SU"
build "fn f(): i64 {\n${D}enum en { A1; A2; }\n${X}struct q { x; }\n#derive(Serialize, strict, validate = f, matrix = m(r, c), matrix = n(r, c))\nstruct Q { i: i8; f: f32; s: Str; cs: cstring; b: bool; v: Vec<i64>; vq: Vec<q>; w: i8[2]; wq: q[2]; n1: q; e: en; m: *f64; n: *q; r; c; } fn h(): i64 { return 1; }\n${X}enum U: union { K1(q); K2(); } fn k(): i64 { return 1; }\nreturn 7;\n}\nsyscall(60, f());\n"
g=$(printf '%s\n' "$got" | grep -v "declaration .* a fn body" | sed 's/^error:<source>:[0-9]*:[0-9]*: //' | paste -sd'|' -)
if [ "$g" = "fn 'h' is defined inside fn 'f'; define it at top level|fn 'k' is defined inside fn 'f'; define it at top level" ]; then
    ok "S2: the fns of a type refused in a fn's body are stepped, the user's own behind them are not"
else bad "S2: a strict type in a fn's body — '$g'"; fi

echo "L — modules, and lint"
if "$CC" < programs/cyrld.cyr > "$T/ld" 2> "$T/ld.err" && [ -s "$T/ld" ]; then
    chmod +x "$T/ld"
    TY='{ i: i8; f: f32; c: cstring; b: bool; v: Vec<i64>; w: i8[2]; n: N; vn: Vec<N>; wn: N[1]; m: *f64; q: *N; r; k; }'
    for m in a b; do
        printf 'object;\n' > "$T/$m.cyr"
        [ "$m" = a ] && printf '%s\n' "$HDR" >> "$T/$m.cyr"
        printf '%b' "${X}struct N$m { x; }\n${X}enum U$m: union { ${m}V(N$m); ${m}W(); }\n#derive(Serialize, strict, matrix = m(r, k), matrix = q(r, k))\nstruct T$m $(printf '%s' "$TY" | sed "s/N/N$m/g")\n" >> "$T/$m.cyr"
        printf 'fn %s_go(): i64 { return load64(N%s_from_json_str("{\\"x\\":3}")); }\n' "$m" "$m" >> "$T/$m.cyr"
    done
    printf 'alloc_init();\nsyscall(60, a_go() + b_go() + 1);\n' >> "$T/b.cyr"
    w=""
    for m in a b; do "$CC" < "$T/$m.cyr" > "$T/$m.o" 2> "$T/$m.err" || w="$w $m: $(grep -m1 '^error' "$T/$m.err")"; done
    "$T/ld" -o "$T/l" "$T/b.o" "$T/a.o" > "$T/l.err" 2>&1 || w="$w ld: $(head -1 "$T/l.err")"
    x=0; [ -s "$T/l" ] && { chmod +x "$T/l"; "$T/l" > /dev/null 2>&1 || x=$?; }
    if [ -z "$w" ] && [ "$x" -eq 7 ]; then ok "L1: two modules with a strict type each link, and run"; else bad "L1: two modules with a strict type each — exit $x$w"; fi
else bad "L1: programs/cyrld.cyr does not build: $(grep -m1 '^error' "$T/ld.err")"; fi
printf '%b' "${X}struct T { a; s: Elsewhere; v: Vec<Elsewhere>; }\n" > "$T/r.cyr"
rc=0; "$CC" --syntax-only < "$T/r.cyr" > /dev/null 2> "$T/r.err" || rc=$?
g=$(grep '^error' "$T/r.err" | sed 's/^error:<source>:[0-9]*:[0-9]*: //' | paste -sd'|' -)
if [ "$g" = "unknown type 'Elsewhere' for struct field 's'|unknown type 'Elsewhere' for struct field 'v'" ]; then ok "L2: lint is told of a type that another file has by the parser alone, whose word it passes over"
else bad "L2: --syntax-only — rc $rc: '$g'"; fi

echo "C — the cost of a refusal"
{
    printf '%s\n' "$HDR" 'include "lib/chrono.cyr"'
    printf '#derive(Serialize, strict)\nstruct Big {\n'
    i=0; while [ "$i" -lt 250 ]; do printf '    f%d;\n' "$i"; i=$((i + 1)); done
    cat <<'EOS'
}
# 32,000 unknown names, and the 250 fields but for the last `m` of them
fn doc(m): i64 {
    var sb = str_builder_new();
    str_builder_add_cstr(sb, "{");
    for (var i = 0; i < 32000; i += 1) { str_builder_add_cstr(sb, "\"u"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "\":0,"); }
    str_builder_add_cstr(sb, "\"end\":0");
    for (var i = 0; i < 250 - m; i += 1) { str_builder_add_cstr(sb, ",\"f"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "\":1"); }
    str_builder_add_cstr(sb, "}");
    return str_data(str_builder_build(sb));
}
# the shortest of five
fn cost(d, want): i64 {
    var best = 1 << 62;
    for (var i = 0; i < 5; i += 1) {
        var t = clock_now_ns();
        if ((Big_from_json_str(d) != 0) != want) { return 0 - 1; }
        t = clock_now_ns() - t;
        if (t < best) { best = t; }
    }
    return best;
}
alloc_init();
var full = cost(doc(0), 1);
var miss = cost(doc(1), 0);
if (full < 0 || miss < 0) { syscall(60, 99); }
var times = miss * 10 / full;
if (times > 98) { times = 98; }
syscall(60, times);
EOS
} > "$T/r.cyr"
rc=0; "$CC" < "$T/r.cyr" > "$T/r.bin" 2> "$T/r.err" || rc=$?
if [ "$rc" -ne 0 ]; then bad "C1: the program does not build: $(grep -m1 '^error' "$T/r.err")"
else
    chmod +x "$T/r.bin"; x=0; "$T/r.bin" || x=$?
    if [ "$x" -eq 99 ]; then bad "C1: a document is read or refused that should not be"
    elif [ "$x" -gt 50 ] || [ "$x" -eq 0 ]; then bad "C1: a refusal takes $x tenths of what the reading does, want at most 50"
    else ok "C1: one field of 250 missing among 32,000 names: $x tenths of what the reading takes"; fi
fi

if [ "$rows" -lt 40 ]; then echo "FAIL: $G — only $rows rows ran (floor 40)"; exit 1; fi
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails of $rows rows red"; exit 1; fi
echo "PASS: $G — $rows rows: a strict type holds strict types only, the filed documents are refused, and a refusal costs about what a reading does"
