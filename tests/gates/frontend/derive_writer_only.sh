#!/bin/sh
# derive_writer_only.sh — 6.7.23: `#derive(Serialize, writer)` writes `T_to_json` and `T_to_json_a` and no reader
# (issues/archived/2026-12-11-derive-serialize-writer-only.md; the user's D28, 2026-12-19).
#
# ⛔ WHY. A `#derive(Serialize)` on a `public struct` of a `private` library exports `T_from_json_str` and `T_from_json`,
# which zero-fill a document's missing or ill-typed fields. A library that wants refusing readers could not give them the
# natural names: its own `T_from_json_str` was a second definition, with a warning on every build.
#
#   W  what is emitted: a struct's and an enum's two writers, and none of the decoders' helpers; nothing else
#   L  a library: its public writers are called from another file, its readers are its own, no warning; with none of its
#      own, a call is an undefined function
#   O  the once-only helper families: writer-only above a full derive and below it, each builds and round-trips
#   H  a struct that derives a reader and holds a writer-only type is refused by name: a field, a Vec, an S[N], an enum,
#      a Vec of it, an enum derived below; the writer alone for both builds
#   C  contradictions and repeats: with `#derive(Deserialize)` in either order, on that line itself, `writer` twice
#   T  `validate = T_check` (D25) adds `T_try_from_json_str`, public with its type, and nothing else does
#   D  a refused derived declaration (in a fn body) steps the writers' helpers: one error, as a plain derive's
# tests/tcyr/crossos/derive_options.tcyr compares the written bytes with a full derive's, on every host.
#
# mutant: readers_emitted src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    if (wo == 1) { return op; }" => "" -> "W1"
# mutant: enum_readers src/frontend/lex/pp/derive.cyr PP_DERIVE_ENUM_BODY "    if (_pp_dwriter() == 1) { return op; }" => "" -> "W2"
# mutant: enum_helper src/frontend/lex/pp/derive.cyr PP_DERIVE_ENUM_BODY "if (_pp_enum_helper_done + _pp_dwriter() == 0) {" => "if (_pp_enum_helper_done == 0) {" -> "W2"
# mutant: vec_family_shared src/frontend/lex/pp/serialize.cyr PP_DVENC_SHARED "    _pp_dkind_done = _pp_dkind_done | 262144;" => "    _pp_dkind_done = _pp_dkind_done | 262144; _pp_vecfill_done = 1;" -> "O1"
# mutant: array_family_shared src/frontend/lex/pp/serialize.cyr PP_DARR_ENCS "    _pp_dkind_done = _pp_dkind_done | (b * 32);" => "    _pp_dkind_done = _pp_dkind_done | (b * 33);" -> "O1"
# mutant: encoders_twice src/frontend/lex/pp/serialize.cyr PP_DARR_ENCS "    if ((_pp_dkind_done & (b * 32)) != 0) { return op; }" => "" -> "O1"
# mutant: holds_unchecked src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    if (wo == 0) { PP_DRDR_CHECK(S, field_count); }" => "" -> "H1"
# mutant: below_unknown src/frontend/lex/pp/serialize.cyr PP_DERIVE_WONLY "return load64(r + 8) & 1;" => "return 0;" -> "H6"
# mutant: stack_unread src/frontend/lex/pp/derive.cyr _pp_dspan "            _pp_dspan_opt(base, p, bl);" => "" -> "H7"
# mutant: both_accepted src/frontend/lex/pp/derive.cyr PP_PARSE_STRUCT_DEF "if ((kinds & 2) != 0) { _pp_dwriter_both(S); }" => "" -> "C1"
# mutant: twice_accepted src/frontend/lex/derive_line.cyr _drv_opts "        if (o != 32) { if ((load64(d + 8) & o) != 0) { var r5 = _drv_bad(d, 5, q, t - q); return r5; } }" => "" -> "C3"
# mutant: stacked_option_lost src/frontend/lex/pp/derive.cyr PP_DERIVE_FLAG "    if (k > 0) { _pp_dopts_add(S, base, q, bl); }" => "" -> "W3"
# mutant: encoders_unstepped src/frontend/parse/fn/def.cyr _dl_dname_arr "return _dl_dname_enc(p, fam);" => "return 0;" -> "D1"
# mutant: row_unstepped src/frontend/parse/fn/def.cyr _dl_dname_arr "(fam & 33554432) != 0" => "(fam & 33554432) == 1" -> "D4"
# mutant: pairs_stepped src/frontend/parse/fn/def.cyr _dl_dname "if (PP_DERIVE_PAIRS(_dl_dv_r) == 1) {" => "if (_dl_dv_r > 0) {" -> "D5"
# mutant: try_unstepped src/frontend/parse/fn/def.cyr _dl_dname "if (PP_DERIVE_CHECKED(_dl_dv_r) == 1) {" => "if (PP_DERIVE_CHECKED(_dl_dv_r) == 2) {" -> "D6"
# mutant: try_everywhere src/frontend/lex/pp/serialize.cyr PP_DVALID_TRY "    if ((_pp_dopt & 8) == 0) { return op; }" => "    if (_pp_dvalid == 0) { return op; }" -> "T1"
# mutant: u64_unstepped src/frontend/parse/fn/def.cyr _dl_dname_enc "(fam & 8388608) != 0" => "(fam & 8388608) == 1" -> "D3"
# mutant: u64_array_unstepped src/frontend/parse/fn/def.cyr _dl_dname_enc "(fam & 536870912) != 0" => "(fam & 536870912) == 1" -> "D3"
# mutant: serde_array_unstepped src/frontend/parse/fn/def.cyr _dl_dname_enc "(fam & 2147483648) != 0" => "(fam & 2147483648) == 1" -> "D7"
# mutant: matrix_unstepped src/frontend/parse/fn/def.cyr _dl_dname_enc "return _dl_dname_mat(p, fam);" => "return 0;" -> "D8"
# mutant: matrix_reader_emitted src/frontend/lex/pp/matrix.cyr PP_DMAT_SHARED "if (wo == 0) {" => "if (wo != 2) {" -> "W6"
# mutant: reader_stepped src/frontend/parse/fn/def.cyr _dl_dname "if (PP_DERIVE_CODEC(_dl_dv_r) == 1) {   # 2" => "if (PP_DERIVE_CODEC(_dl_dv_r) != 0) {   # 2" -> "D2"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: derive_writer_only: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: derive_writer_only: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
ln -s "$ROOT/lib" "$T/lib"
fails=0
rows=0
ok()  { rows=$((rows + 1)); echo "  ok   $1"; }
bad() { rows=$((rows + 1)); fails=$((fails + 1)); echo "  FAIL $1"; }
HDR='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/hashmap.cyr"
include "lib/result.cyr"
include "lib/fnptr.cyr"
include "lib/io.cyr"
include "lib/bayan.cyr"'
NH=11                                   # its lines: a message's line is NH + the source's own
src() { printf '%s\n%b' "$HDR" "$2" > "$T/$1.cyr"; }
build() {   # <name>: rc in $rc
    rc=0
    ( cd "$T" && CYRIUS_DCE_VERBOSE=1 "$CC" < "$1.cyr" > "$1.bin" 2> "$1.err" ) || rc=$?
}
first() { grep -E '^(error|warning)' "$T/$1.err" | head -1; }
END='syscall(60, 0);\n'
# every fn the derive emitted: nothing is called, so each is reported dead
emitted() { sed -n 's/^  dead: \(_cy_[A-Za-z0-9_]*\|_\{0,1\}dw[A-Z][A-Za-z0-9_]*\)$/\1/p' "$T/$1.err" | LC_ALL=C sort | paste -sd' ' -; }
lists() { # <row> <what> <want> <source>
    src e "$4$END"; build e; g=$(emitted e)
    if [ "$rc" -ne 0 ]; then bad "$1: $2 — rc $rc: $(first e)"
    elif [ "$g" = "$3" ]; then ok "$1: $2"
    else bad "$1: $2 — emitted '$g', want '$3'"; fi
}
runs() { # <row> <what> <stdout> <exit> <source>: and no warning
    src r "$5"; build r
    if [ "$rc" -ne 0 ]; then bad "$1: $2 — rc $rc: $(first r)"; return; fi
    if grep -q '^warning' "$T/r.err"; then bad "$1: $2 — $(first r)"; return; fi
    chmod +x "$T/r.bin"; x=0; g=$("$T/r.bin" 2>&1) || x=$?
    if [ "$g" = "$3" ] && [ "$x" -eq "$4" ]; then ok "$1: $2"; else bad "$1: $2 — '$g' exit $x, want '$3' exit $4"; fi
}
refused() { # <row> <what> <first error> <source>
    src x "$4$END"; build x; g=$(first x)
    if [ "$rc" -eq 0 ]; then bad "$1: $2 BUILT (rc 0)"
    elif [ "$g" != "$3" ]; then bad "$1: $2 — said '$g', want '$3'"
    elif [ "$(grep -c '^error' "$T/x.err")" -ne 1 ]; then bad "$1: $2 — more than one error"
    else ok "$1: $2"; fi
}

echo "W — what is emitted"
K='a; b: i8; f: f64; h: bool; s: Str; z: cstring;'
lists W1 "a struct's two writers alone, of every scalar kind" "dwT_to_json dwT_to_json_a" "#derive(Serialize, writer)\nstruct dwT { $K }\n"
lists W2 "an enum's" "dwE_to_json dwE_to_json_a" '#derive(Serialize, writer)\nenum dwE { dA; dB; }\n'
lists W3 "below #derive(accessors)" "dwT_q dwT_set_q dwT_to_json dwT_to_json_a" '#derive(accessors)\n#derive(Serialize, writer)\nstruct dwT { q; }\n'
lists W3 "above it" "dwT_q dwT_set_q dwT_to_json dwT_to_json_a" '#derive(Serialize, writer)\n#derive(accessors)\nstruct dwT { q; }\n'
lists W3 "merged with a plain line" "dwT_to_json dwT_to_json_a" '#derive(Serialize)\n#derive(Serialize, writer)\nstruct dwT { q; }\n'
lists W4 "Vecs and arrays: the writers' helpers with them" \
    "_cy_arr_eflt _cy_arr_eflt_a _cy_arr_eint _cy_arr_eint_a _cy_venc_more _cy_venc_more_a dwT_to_json dwT_to_json_a" \
    '#derive(Serialize, writer)\nstruct dwT { v: Vec<i64>; w: Vec<f64>; r: i32[2]; t: f32[2]; }\n'
lists W6 "u64s: their own writers, none of a signed array's" \
    "_cy_arr_eu64 _cy_arr_eu64_a _cy_enc_u64 _cy_enc_u64_a _cy_venc_more _cy_venc_more_a dwT_to_json dwT_to_json_a" \
    '#derive(Serialize, writer)\nstruct dwT { a: u64; v: Vec<u64>; r: u64[2]; }\n'
lists W5 "anti-vacuous: a plain derive has its readers" \
    "_cy_enum_name_eq _dwE_from_json_val dwE_from_json_str dwE_to_json dwE_to_json_a" \
    '#derive(Serialize)\nenum dwE { dA; dB; }\n'

lists W6 "a matrix's: its writers and its rows', no reader's walk" \
    "_cy_arr_eflt _cy_arr_eflt_a _cy_mat_eflt _cy_mat_eflt_a dwM_to_json dwM_to_json_a" \
    '#derive(Serialize, writer, matrix = m(r, c))\nstruct dwM { m; r; c; }\n'

echo "T — the reader that answers the check's code"
SCAN=$(for h in json_key json_skipval jvcolon jvspan jvstr jvval; do printf '_cy_%s ' $h; done)
JK=$(for h in jdec_int jkadd jkcmp jkcp jkdone jkhex jkinit jksort jkstrict jku8; do printf '_cy_%s ' $h; done)
lists T1 "a checked type's, and not its neighbour's" \
    "${JK}${SCAN}_dwT_from_json_ks _dwU_from_json_ks dwT_from_json dwT_from_json_str dwT_to_json dwT_to_json_a dwT_try_from_json_str dwU_from_json dwU_from_json_str dwU_to_json dwU_to_json_a" \
    'fn chk(p): i64 { return 0; }\n#derive(Deserialize, validate = chk)\nstruct dwT { a; }\n#derive(Deserialize)\nstruct dwU { a; }\n'
echo "L — a library's own readers"
mkdir -p "$T/src"
printf 'private\n#derive(Serialize, writer)\npublic struct dwL { a: i64; s: Str; }\npublic fn dwL_from_json_str(t): i64 { if (t == 0) { return 0; } return 77; }\n' > "$T/src/l.cyr"
USE='fn m(): i64 { alloc_init(); var p: dwL; p.a = 4; p.s = str_from("x"); var sb = str_builder_new(); dwL_to_json(&p, sb); str_println(str_builder_build(sb)); return dwL_from_json_str("{}"); }\nsyscall(60, m());\n'
printf 'private\n#derive(Serialize, validate = chk)\npublic struct dwC { a; }\nfn chk(p: *dwC): i64 { return p.a; }\n' > "$T/src/c.cyr"
runs T2 "a private file's public struct: the reader is public, its check is the file's own" "" 41 \
    'include "src/c.cyr"\nfn m(): i64 { alloc_init(); var g, v = dwC_try_from_json_str("{\\"a\\":41}"); if (is_ok(g) == 1) { return 0; } return v; }\nsyscall(60, m());\n'
runs L1 "a private file's public struct: its writer is public, its reader the library's, no warning" '{"a":4,"s":"x"}' 77 "include \"src/l.cyr\"\n$USE"
refused L2 "a reader the library does not define is undefined" "warning: undefined function 'dwL_from_json'" \
    'include "src/l.cyr"\nfn m(): i64 { return dwL_from_json(0); }\nvar x = m();\n'

echo "O — the once-only helpers, either derive first"
F='a; v: Vec<i64>; w: Vec<f64>; r: i32[2]; t: f32[2]; b: bool[2];'
DOC='{\\"a\\":1,\\"v\\":[2,3],\\"w\\":[0.5],\\"r\\":[4,5],\\"t\\":[1.5,2.0],\\"b\\":[true,false],\\"n\\":{\\"k\\":6},\\"u\\":[{\\"k\\":7}],\\"q\\":[{\\"k\\":8}]}'
WR="#derive(Serialize, writer)\nstruct dwK { k; }\n#derive(Serialize, writer)\nstruct dwW { $F n: dwK; u: Vec<dwK>; q: dwK[1]; }\n"
FU="#derive(Serialize)\nstruct dwM { k; }\n#derive(Serialize)\nstruct dwF { $F n: dwM; u: Vec<dwM>; q: dwM[1]; }\n"
GO="fn m(): i64 { alloc_init(); var p = dwF_from_json_str(\"$DOC\"); var q = dwF_from_json(bayan_json_parse(str_from(\"$DOC\"))); if (p == 0 || q == 0) { return 1; } var sb = str_builder_new(); dwF_to_json(p, sb); str_println(str_builder_build(sb)); sb = str_builder_new(); dwW_to_json(q, sb); str_println(str_builder_build(sb)); return 0; }\nsyscall(60, m());\n"
OUT=$(printf '%b' "$DOC" | sed 's/\\"/"/g')
runs O1 "the writer-only derive above a full one" "$OUT
$OUT" 0 "$WR$FU$GO"
runs O2 "below it" "$OUT
$OUT" 0 "$FU$WR$GO"

echo "H — a reader cannot hold a writer-only type"
IN='#derive(Serialize, writer)\nstruct dwS { x; }\n#derive(Serialize, writer)\nenum dwE { dA; dB; }\n'
at() { echo "error:<source>:$((NH + $1)):1: #derive"; }
no() { echo "$(at 5): field '$1' of dwT has no reader: $2 derives the writer alone -- derive both directions for $2, or the writer alone for dwT"; }
refused H1 "a field" "$(no s dwS)" "${IN}#derive(Serialize)\nstruct dwT { a; s: dwS; }\n"
refused H2 "a Vec of it" "$(no s dwS)" "${IN}#derive(Deserialize)\nstruct dwT { a; s: Vec<dwS>; }\n"
refused H3 "an array of it" "$(no s dwS)" "${IN}#derive(Serialize)\nstruct dwT { a; s: dwS[2]; }\n"
refused H4 "an enum's field" "$(no e dwE)" "${IN}#derive(Serialize)\nstruct dwT { a; e: dwE; }\n"
refused H5 "a Vec of the enum" "$(no e dwE)" "${IN}#derive(Serialize)\nstruct dwT { a; e: Vec<dwE>; }\n"
BL="$(at 1): field 'e' of dwT has no reader: dwB derives the writer alone -- derive both directions for dwB, or the writer alone for dwT"
refused H6 "an enum derived below the struct" "$BL" '#derive(Serialize)\nstruct dwT { a; e: dwB; }\n#derive(Serialize, writer)\nenum dwB { dA; dB; }\n'
refused H7 "... its option on the second of its lines" "$BL" '#derive(Serialize)\nstruct dwT { a; e: dwB; }\n#derive(Serialize)\n#derive(Serialize, writer)\nenum dwB { dA; dB; }\n'
runs H8 "the writer alone for both builds" '{"s":{"x":1},"v":[],"e":"dB"}' 0 \
    "${IN}#derive(Serialize, writer)\nstruct dwT { s: dwS; v: Vec<dwS>; e: dwE; }\nfn m(): i64 { alloc_init(); var t: dwT; memset(&t, 0, sizeof(dwT)); t.s.x = 1; t.e = dB; var sb = str_builder_new(); dwT_to_json(&t, sb); str_println(str_builder_build(sb)); return 0; }\nsyscall(60, m());\n"

echo "C — contradictions and repeats"
BOTH="$(at 1)(Serialize, writer) and #derive(Deserialize) contradict each other on dwT -- the first asks for no reader, the second for one"
refused C1 "with #derive(Deserialize) below it" "$BOTH" '#derive(Serialize, writer)\n#derive(Deserialize)\nstruct dwT { a; }\n'
refused C1 "... and above it, on an enum" "$BOTH" '#derive(Deserialize)\n#derive(Serialize, writer)\nenum dwT { dA; }\n'
refused C2 "as an option of Deserialize" "error:<source>:$((NH + 1)):22: #derive(Deserialize): unknown option 'writer' (it takes validate and strict)" '#derive(Deserialize, writer)\nstruct dwT { a; }\n'
refused C3 "written twice" "error:<source>:$((NH + 1)):28: #derive(Serialize): option 'writer' is given twice" '#derive(Serialize, writer, writer)\nstruct dwT { a; }\n'
refused C4 "another option beside it" "error:<source>:$((NH + 1)):28: #derive(Serialize): unknown option 'reader' (it takes writer, array, names, validate, strict, serde_floats and matrix)" '#derive(Serialize, writer, reader)\nstruct dwT { a; }\n'

echo "D — a refused derived declaration"
NB="a \`struct\` declaration belongs to the declaration section at top level, not inside a fn body"
refused D1 "in a fn body: one error, its generated fns stepped" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize, writer)\nstruct dwT { $F }\nreturn 7;\n}\n"
refused D3 "... a full derive's with every u64 kind" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize)\nstruct dwT { a: u64; v: Vec<u64>; r: u64[2]; }\nreturn 7;\n}\n"
refused D4 "... an array-form one's" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize, array)\nstruct dwT { $F }\nreturn 7;\n}\n"
refused D6 "... one with a check" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize, validate = chk)\nstruct dwT { a; }\nreturn 7;\n}\nfn chk(p): i64 { return 0; }\n"
refused D7 "... one with serde_floats' arrays" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize, serde_floats)\nstruct dwT { a: f64[2]; b: f32[2]; v: Vec<f64>; }\nreturn 7;\n}\n"
refused D8 "... one with a matrix of every kind" "error:<source>:$((NH + 5)):1: $NB" \
    "#derive(Serialize)\nstruct dwP { x; }\nfn f(): i64 {\n#derive(Serialize, matrix = i(r, c), matrix = u(r, c), matrix = g(r, c), matrix = b(r, c), matrix = s(r, c))\nstruct dwT { r; c; i: *i8; u: *u64; g: *f32; b: *bool; s: *dwP; }\nreturn 7;\n}\n"
refused D8 "... and serde_floats" "error:<source>:$((NH + 3)):1: $NB" \
    "fn f(): i64 {\n#derive(Serialize, serde_floats, matrix = g(r, c))\nstruct dwT { r; c; g; }\nreturn 7;\n}\n"
src d5 "fn f(): i64 {\n#derive(Serialize, array)\nstruct dwT { a; } fn dwT_from_json(t) { return 1; }\nreturn 7;\n}\n$END"; build d5
if [ "$rc" -ne 0 ] && grep -q "fn 'dwT_from_json' is defined inside fn 'f'" "$T/d5.err"; then ok "D5: an array-form struct derives no pairs form: one on its line is the user's"
else bad "D5: the user's pairs form on the line was stepped: $(grep '^error' "$T/d5.err" | paste -sd'|' -)"; fi
src d2 "fn f(): i64 {\n#derive(Serialize, writer)\nstruct dwT { a; } fn dwT_from_json_str(t) { return 1; }\nreturn 7;\n}\n$END"; build d2
if [ "$rc" -ne 0 ] && grep -q "fn 'dwT_from_json_str' is defined inside fn 'f'" "$T/d2.err"; then ok "D2: a reader on its line is the user's, and is reported as any fn there"
else bad "D2: the user's reader on the line was stepped: $(grep '^error' "$T/d2.err" | paste -sd'|' -)"; fi

if [ "$rows" -lt 37 ]; then echo "FAIL: derive_writer_only — only $rows rows ran (floor 37)"; exit 1; fi
if [ "$fails" -ne 0 ]; then echo "FAIL: derive_writer_only — $fails of $rows rows red"; exit 1; fi
echo "PASS: derive_writer_only — $rows rows: #derive(Serialize, writer) emits the two writers alone, builds beside full derives in either order, and is refused by name where a reader is needed"
