#!/bin/sh
# tests/gates/frontend/inline_enum_refused.sh — 6.7.23
#
# WHAT `enum E: union { V(T); W(); }` REFUSES, each by ONE error at its token, no warning, no binary, the next statement's
# own error still reported. The layout and the values are tests/tcyr/crossos/inline_enum_layout.tcyr and
# inline_enum_values.tcyr.
#
#   D   the declaration: no payload, a bare member, two types or named fields in one variant (the user's D19), type
#       parameters, the enum by value in itself (also through a generic), an inline array, a tuple, a slice, a u128, a
#       dyn (also one a struct holds), a vector, an unknown type, one declared below (a pointer's and a generic's too), two
#       variants of one tag or one name, an unclosed list, a missing separator, another word after the `:`
#   P   where it stands: after the first statement, in a fn, in a block; again with other variants, where a struct of its
#       name stands; a field, an array and a `Vec` of it above it, as a struct declared below its use is refused
#   L   a literal `E { .. }`: a local, named, a global in both zones, an argument, a return, nested, a holder's leaves
#   S   a store to `.tag`: plain, compound, through a `*E`, a chain, a for step, a closure, a method, a multi-assignment
#   T   the tag given for a value: `var e: E = W;`, assigned, passed, returned in each size class, stored
#   Q   `?` on a value, and `match e.tag`'s arm that calls a variant
#   K   runs: what stands beside each of those, exit 9
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: no_payload_taken src/frontend/parse/types/enum_union.cyr _eu_end "if (_eu_has == 0) {" => "if (0 == 1) {" -> "D1 "
# mutant: bare_member_taken src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "if (vnoff >= 0) { _eu_bare(S, vti, vnoff); }" => "" -> "D3 "
# mutant: second_type_dropped src/frontend/parse/types/enum_union.cyr _eu_shape "if (k > 0) {" => "if (0 == 1) {" -> "D4 "
# mutant: named_fields_misread src/frontend/parse/types/enum_union.cyr _eu_shape "if (n == 49) {" => "if (0 == 1) {" -> "D5 "
# mutant: type_parameters_taken src/frontend/parse/types/enum_union.cyr _eu_open "if (TOKTYP(S, eti + 1) == 19) { _eu_bad = 1; }" => "" -> "D7 "
# mutant: self_by_value src/frontend/parse/types/enum_union.cyr _eu_named "var self = STREQ(S, tn, own);" => "var self = 0;" -> "D9 "
# mutant: self_in_generic src/frontend/parse/types/enum_union.cyr _eu_named "self = _targs_name(S, a + 2, own);" => "" -> "D10 "
# mutant: array_by_value src/frontend/parse/types/enum_union.cyr _eu_shape "if (n == 28) {" => "if (0 == 1) {" -> "D11 "
# mutant: dyn_held_taken src/frontend/parse/types/enum_union.cyr _eu_named "if (_dyn_held(S, fs) == 1) {" => "if (0 == 1) {" -> "D17 "
# mutant: dyn_said_twice src/frontend/parse/types/dyn.cyr _dyn_pos_paren "if (_eu_find(o - 1) != 0) { return 0; }" => "" -> "D16 "
# mutant: generic_payload_said_twice src/frontend/parse/types/enum_union.cyr _eu_gen_prescan "if (_had_error == 1) { _eu_no(S, o - 1); }" => "" -> "D22 "
# mutant: one_tag_two_variants src/frontend/parse/types/enum_union.cyr _eu_tag "if (vec_get(_eu_seen, i + 1) == val) {" => "if (0 == 1) {" -> "D23 "
# mutant: one_name_two_variants src/frontend/parse/types/enum_union.cyr _eu_tag "if (STREQ(S, vec_get(_eu_seen, i), vnoff) == 1) {" => "if (0 == 1) {" -> "D25 "
# mutant: refused_call_undefined src/frontend/parse/types/enum_union.cyr _eu_reg "_dl_fn_quiet(S, vnoff, vti, 0);" => "" -> "D3 "
# mutant: late_constructors_left src/frontend/parse/fn/def.cyr _dl_skip_at "_eu_step(S);" => "" -> "P1 "
# mutant: inner_union_said src/frontend/parse/fn/def.cyr _dl_inner_at "if (_eu_hdr(S, i) == 1) { return 0; }" => "" -> "P2 "
# mutant: redeclared_silently src/frontend/parse/types/enum_union.cyr _eu_redef "if (_eu_same(S) == 0) {" => "if (0 == 1) {" -> "P4 "
# mutant: nullary_not_compared src/frontend/parse/types/enum_union.cyr _eu_same "if (STREQ(S, TOKVAL(S, L64(ra)), TOKVAL(S, L64(rb))) == 0) { return 0; }" => "" -> "P5 "
# mutant: word_field_above src/frontend/parse/types/enum_union.cyr _eu_kw "if (_eu_at(S, k) > 0) { return 40; }" => "" -> "P7 "
# mutant: literal_taken src/frontend/parse/types/enum_union.cyr _eu_lit "if (_eu_is(S, sid) == 0) { return 0; }" => "return 0;" -> "L1 "
# mutant: leaves_taken src/frontend/parse/decl/struct_lit.cyr _spi_nested "if (_eu_is(S, ft) == 1) {" => "if (0 == 1) {" -> "L8 "
# mutant: tag_stored src/frontend/parse/decl/field.cyr _fst_on "if (_eu_tag_store(S, _rlf_si, _rlf_fi) == 1) { return 0; }" => "" -> "S1 "
# mutant: tag_for_a_local src/frontend/parse/decl/var.cyr PARSE_VAR "_eu_tagv(S, scv_start, 0 - pscale);" => "" -> "T1 "
# mutant: tag_assigned src/frontend/parse/decl/gvar_init.cyr _tp_warn_asg "if (_eu_tagv(S, st, 0 - GLTYPE(S, li)) == 1) { return 0; }" => "" -> "T4 "
# mutant: tag_passed src/frontend/parse/deref_store.cyr _ssc_arg "if (_eu_tagv(S, t, GFPSID(S, fi, ord)) == 1) { return 1; }" => "" -> "T5 "
# mutant: tag_returned src/frontend/parse/fn/ret.cyr PARSE_RETURN "_eu_ret(S, st);" => "" -> "T8 "
# mutant: tag_in_a_field src/frontend/parse/decl/field.cyr _fst_on "_eu_tagv(S, fst_ti, ft);" => "" -> "T9 "
# mutant: tag_through_a_pointer src/frontend/parse/deref_store.cyr _dst_struct "_eu_tagv(S, GTI(S), sid);" => "" -> "T10 "
# mutant: hidden_constant_refused src/frontend/parse/types/enum_union.cyr _eu_const "if (FINDLOCAL(S, n) >= 0) { return 0 - 1; }" => "" -> "K4 "
# mutant: question_mark_on_a_call src/frontend/parse/expr/term.cyr _term_q "if (_eu_qmark(S) == 1) { STI(S, GTI(S) + 1); return 0; }" => "" -> "Q1 "
# mutant: question_mark_statement src/frontend/parse/stmt.cyr _stmt_qmark "if (_eu_qmark(S) == 1) { STI(S, GTI(S) + 1); return 0; }" => "" -> "Q2 "
# mutant: arm_calls_constructor src/frontend/parse/switch.cyr _mva_refused "if (_var_ctor_get(vi) < 8) { vi = 0 - 1; }" => "vi = 0 - 1;" -> "Q4 "
set -u
G=inline_enum_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/tests/gates/gate.inc"
LEGS="x86_64 aarch64 cx pe"
for p in "main_aarch64 cc_aarch64" "main_cx cc_cx"; do
    set -- $p
    if ! timeout 120 "$CC" < "src/$1.cyr" > "$T/$2" 2> /dev/null || [ ! -s "$T/$2" ]; then echo "FAIL: $G: src/$1.cyr did not build"; exit 1; fi
done
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cc_aarch64" "$T/cc_cx" "$T/cxvm"
SKIPS=0
QEMU=1
command -v qemu-aarch64 > /dev/null 2>&1 || { QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 not installed); their programs are compiled"; }

build() {   # <leg> <file>
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        *)       timeout 60 "$T/cc_$1" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
    esac
    got=$(grep -aE '^(error|warning)' "$2.err" || true)
}
# refused <row> <what> <every error and warning line, \n between> <source>: those lines alone and no binary, from each.
refused() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -eq 0 ]; then bad "$1 ($leg): $2: BUILT"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $2: refused, with a binary"
        elif [ "$got" != "$(cat "$T/$1.want")" ]; then bad "$1 ($leg): $2: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $2"; fi
    done
}
# runs <row> <what> <source>: no error and no warning from each compiler, and exit 9.
runs() {
    printf '%b' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ -n "$got" ]; then bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=9 ;;   # compiled only: tests/tcyr/ runs on real Windows
        esac
        if [ "$x" -eq 9 ]; then ok "$1 ($leg): $2"; else bad "$1 ($leg): $2: exit $x, want 9"; fi
    done
}
# e <line:col> <message>: one error line.
e() { printf '%s' "error:<source>:$1: $2"; }
# ref <row> <what> <its error> <source>: that error, then the next statement's, `syscall(60, 1 2);` on a line of its own.
ref() {
    n=$(printf '%b' "$4" | grep -c '')
    refused "$1" "$2" "$3\nerror:<source>:$((n + 1)):15: expected ')', got number 2" "$4\nsyscall(60, 1 2);\n"
}
U='enum E: union { V(i64); W(); }'
H='struct H { c: i64; e: E; d: i64; }'

echo "D. the declaration"
NOP="enum 'E' has no variant with a payload - declare it without \`: union\`"
ref D1 "no variant with a payload" "$(e 1:9 "$NOP")" 'enum E: union { A(); B(); }'
ref D2 "no variant" "$(e 1:9 "$NOP")" 'enum E: union { }'
ref D3 "a bare member, its uses silent" "$(e 1:25 "a variant of a \`: union\` enum that carries nothing is declared \`W()\`")" 'enum E: union { V(i64); W; }\nfn f(): i64 { var e: E = W(); return e.tag + W; }'
ref D4 "two types (D19)" "$(e 2:20 "variant 'V' takes one payload type - name a struct that holds them all")" 'struct A { x: i64; }\nenum E: union { V(A, i64); W(); }\nfn f(): i64 { var e: E = V(1, 2); return e.tag; }'
NF="variant 'V' takes one payload type, not named fields - name a struct that holds them"
ref D5 "a named field (D19)" "$(e 1:19 "$NF")" 'enum E: union { V(x: f64); W(i64); }'
ref D6 "... two" "$(e 1:19 "$NF")" 'enum E: union { V(a: f64, b: f64); W(i64); }'
TP="a \`: union\` enum takes no type parameters"
ref D7 "type parameters, and a use with arguments" "$(e 1:7 "$TP")" 'enum E<T>: union { V(T); W(); }\nfn f(e: E<i64>): i64 { var q: E<i64> = V(1); return 0; }'
ref D8 "... an unknown bound" "$(e 1:7 "$TP")" 'enum E<T: Nope>: union { V(i64); W(); }'
SV="variant 'V' cannot carry its own enum by value - carry a pointer to one, \`*E\`"
ref D9 "itself by value" "$(e 1:19 "$SV")" 'enum E: union { V(E); W(i64); }'
ref D10 "... in a generic" "$(e 2:19 "$SV")" 'struct Box<T> { v: T; }\nenum E: union { V(Box<E>); W(i64); }'
ref D11 "an inline array" "$(e 1:19 "variant 'V' cannot carry an inline array by itself - put it in a struct (\`struct K { b: u8[16]; }\`) and carry that")" 'enum E: union { V(u8[16]); W(i64); }\nfn f(): i64 { var e: E = V(1); return 0; }'
ref D12 "a tuple" "$(e 1:19 "variant 'V' cannot carry a tuple - name a struct that holds its elements")" 'enum E: union { V((i64, f64)); W(i64); }'
SL="variant 'V' cannot carry a slice (a slice is a fn's local) - carry a struct of its pointer and its length"
ref D13 "a slice" "$(e 1:19 "$SL")" 'enum E: union { V([i64]); W(i64); }'
ref D14 "... spelled out" "$(e 1:19 "$SL")" 'enum E: union { V(slice<i64>); W(i64); }'
ref D15 "a u128" "$(e 1:19 "variant 'V' cannot carry a u128 yet")" 'enum E: union { V(u128); W(i64); }'
DY="variant 'V' cannot carry a dyn - another variant's payload would write its words"
TR='trait Show { fn show(self): i64; }\n'
ref D16 "a dyn" "$(e 2:19 "$DY")" "${TR}enum E: union { V(dyn Show); W(i64); }"
ref D17 "a struct that holds one" "$(e 3:19 "$DY")" "${TR}struct D { o: dyn Show; }\nenum E: union { V(D); W(i64); }"
ref D18 "a vector" "$(e 1:19 "variant 'V' cannot carry a vector - carry a struct of its lanes")" 'enum E: union { V(f64v4); W(i64); }'
UK="unknown type 'Nope' for the payload of variant 'V'"
ref D19 "an unknown type" "$(e 1:19 "$UK")" 'enum E: union { V(Nope); W(i64); }\nfn f(): i64 { var e: E = V(1); return e.tag; }'
ref D20 "... a Vec's" "$(e 1:23 "$UK")" 'enum E: union { V(Vec<Nope>); W(i64); }'
ref D21 "a type declared below" "$(e 1:19 "payload type 'Late' is declared after its use; declare it above the enum of variant 'V'")" 'enum E: union { V(Late); W(i64); }\nstruct Late { a: i64; }\nfn f(x: Late): i64 { var e: E = V(x); return e.tag; }'
ref D22 "a generic's unknown argument" "$(e 2:23 "unknown type 'Nope' as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)")" 'struct Box<T> { v: T; }\nenum E: union { V(Box<Nope>); W(i64); }'
ref D23 "two variants of one tag" "$(e 1:29 "variants 'V' and 'W' have one tag, 1 - each variant of a \`: union\` enum needs its own")" 'enum E: union { V(i64) = 1; W(i32) = 1; X(); }'
ref D24 "... one counted" "$(e 1:41 "variants 'V' and 'X' have one tag, 2 - each variant of a \`: union\` enum needs its own")" 'enum E: union { V(i64) = 2; U(i32) = 1; X(); }'
ref D25 "two variants of one name" "$(e 1:25 "variant 'V' is declared twice in this enum")" 'enum E: union { V(i64); V(f64); }\nfn f(): i64 { var e: E = V(1); return e.tag; }'
ref D26 "a number for a type" "$(e 1:19 "expected identifier, got number 5")" 'enum E: union { V(5); W(i64); }'
ref D27 "an unclosed list" "$(e 1:22 "expected ')', got ';'")" 'enum E: union { V(i64; W(i64); }'
ref D28 "no separator" "$(e 1:24 "expected ';' or ',' between enum members")" 'enum E: union { V(i64) W(i64); }\nfn f(): i64 { var e: E = W(3); return e.tag; }'
ref D29 "an array after a pointer" "$(e 1:23 "expected ')', got '['")" 'enum E: union { V(*i64[4]); W(i64); }'
ref D30 "another word after the :" "$(e 1:9 "expected stack or union, got identifier 'foo'")" 'enum E: foo { V(i64); }'
ref D31 "a payload too large for a frame, once" "$(e 2:17 "a value of 'E' is 120008 bytes, too large for a fn's frame - let the variant carry a pointer to its payload, \`*T\`")" 'struct K { b: u8[120000]; }\nenum E: union { V(K); W(); }'
ref D32 "a variant that is an intrinsic" "$(e 1:17 "reserved intrinsic name 'mulh64' (cannot be used as an identifier: the compiler lowers every call to it; rename the fn/variable/param)")" 'enum E: union { mulh64(i64); W(); }'

echo "P. where it stands"
ref P1 "after the first statement" "$(e 3:1 "an \`enum\` declaration must come before the first top-level statement (line 2)")" "var k = 1;\nk = 2;\n$U\nfn f(): i64 { var e: E = V(1); return e.tag; }"
ref P2 "in a fn" "$(e 1:15 "an \`enum\` declaration belongs to the declaration section at top level, not inside a fn body")" "fn f(): i64 { $U var e: E = V(1); return e.tag; }"
ref P3 "in a block" "$(e 1:15 "an \`enum\` declaration belongs to the declaration section at top level, not inside a block")" "if (1 == 1) { $U var e: E = V(1); }"
AG="enum 'E' is declared again with other variants"
ref P4 "again, another payload" "$(e 2:6 "$AG")" "$U\nenum E: union { V(f64); W(); }\nfn f(): i64 { var e: E = V(1); return e.tag; }"
ref P5 "again, another name for one that carries nothing" "$(e 2:6 "$AG")" "$U\nenum E: union { V(i64); X(); }"
ref P6 "a struct of its name above" "$(e 2:6 "'E' is already declared as a struct or a union")" "struct E { a: i64; }\n$U"
AB="struct field type 'E' is declared after its use; declare it before 'H'"
ref P7 "a field of it above it" "$(e 1:23 "$AB")" "struct H { c: i64; e: E; }\n$U"
ref P8 "... a union's" "$(e 1:22 "$AB")" "union H { c: i64; e: E; }\n$U"
ref P9 "... a Vec's" "$(e 1:19 "$AB")" "struct H { v: Vec<E>; }\n$U"
ref P10 "an array of it above it" "$(e 1:8 "array element type 'E' is declared after the array; declare it above the array")" "var g: E[2];\n$U"

echo "L. a literal"
LT="'E' is an enum: build its value with a variant, \`V(..)\`, not with a literal"
ref L1 "a local" "$(e 2:26 "$LT")" "$U\nfn f(): i64 { var e: E = E { 0, 5 }; return e.tag; }"
ref L2 "named" "$(e 2:23 "$LT")" "$U\nfn f(): i64 { var e = E { tag: 0 }; return e.tag; }"
ref L3 "a global" "$(e 2:9 "$LT")" "$U\nvar g = E { 0, 5 };\nfn f(): i64 { return g.tag; }"
ref L4 "a late global" "$(e 4:12 "$LT")" "$U\nvar k = 0;\nk = 1;\nvar g: E = E { 0, 5 };"
ref L5 "an argument" "$(e 3:24 "$LT")" "$U\nfn t(e: E): i64 { return e.tag; }\nfn f(): i64 { return t(E { 0, 5 }); }"
ref L6 "a return" "$(e 2:20 "$LT")" "$U\nfn f(): E { return E { 0, 5 }; }"
ref L7 "nested" "$(e 3:30 "$LT")" "$U\n$H\nfn f(): i64 { var h = H { 1, E { 0, 5 }, 2 }; return h.d; }"
LV="field 'e' is set from a whole value of the enum 'E', \`V(..)\`"
ref L8 "a holder's leaves" "$(e 3:30 "$LV")" "$U\n$H\nfn f(): i64 { var h = H { 1, 0, 5, 2 }; return h.d; }"
ref L9 "... a global" "$(e 3:16 "$LV")" "$U\n$H\nvar h = H { 1, 0, 2 };"
ref L10 "... the first field, two deep" "$(e 4:27 "$LV")" "$U\nstruct F { e: E; d: i64; }\nstruct K { h: F; z: i64; }\nfn f(): i64 { var h = K { 0, 2, 3 }; return h.z; }"
ref L11 "... a tag" "$(e 3:30 "$LV")" "$U\n$H\nfn f(): i64 { var h = H { 1, W, 2 }; return 0; }"

echo "S. a store to .tag"
TG="\`tag\` is read only: assign 'E' a whole value, \`V(..)\`"
ref S1 "plain" "$(e 2:34 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); e.tag = 1; return e.tag; }"
ref S2 "compound" "$(e 2:34 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); e.tag += 1; return e.tag; }"
ref S3 "through a *E" "$(e 2:22 "$TG")" "$U\nfn f(p: *E): i64 { p.tag = 1; return p.tag; }"
ref S4 "a chain, each store" "$(e 3:40 "$TG")\n$(e 3:53 "$TG")\n$(e 3:66 "$TG")" "$U\nstruct H { c: i64; e: E; p: *E; }\nfn f(): i64 { var h: H; h.e = W(); h.e.tag = 1; h.p.tag = 2; h.e.tag -= 3; return 0; }"
ref S5 "a for step" "$(e 2:57 "$TG")" "$U\nfn f(): i64 { var e: E = V(1); for (var i = 0; i < 2; e.tag = 1) { i = i + 1; } return e.tag; }"
ref S6 "a closure" "$(e 3:48 "$TG")" "include \"lib/alloc.cyr\"\n$U\nfn f(): i64 { var e: E = V(1); var g = |x| { e.tag = x; return 0; }; return callptr(g, 1); }"
ref S7 "a method's self" "$(e 2:35 "$TG")" "$U\nimpl E { fn bad(self): i64 { self.tag = 1; return 0; } }"
ref S8 "a multi-value assignment" "$(e 3:45 "$TG")" "$U\nfn two(): (i64, i64) { return (1, 2); }\nfn f(): i64 { var e: E = V(1); var b = 0; e.tag, b = two(); return b; }"

echo "T. a tag given for a value"
TW="'W' alone is a tag, not a value of 'E' - write \`W()\`"
TV="'V' alone is a tag, not a value of 'E' - write \`V(..)\`"
ref T1 "a declaration" "$(e 2:26 "$TW")" "$U\nfn f(): i64 { var e: E = W; return e.tag; }"
ref T2 "... a payload variant in parentheses" "$(e 2:27 "$TV")" "$U\nfn f(): i64 { var e: E = (V); return e.tag; }"
ref T3 "... through the enum" "$(e 2:26 "$TW")" "$U\nfn f(): i64 { var e: E = E.W; return e.tag; }"
ref T4 "an assignment" "$(e 2:35 "$TV")" "$U\nfn f(): i64 { var e: E = W(); e = V; return e.tag; }"
ref T5 "an argument" "$(e 3:27 "$TW")" "$U\nfn t(a: i64, e: E): i64 { return e.tag; }\nfn f(): i64 { return t(1, W); }"
ref T6 "a return, 16 bytes" "$(e 2:20 "$TW")" "$U\nfn f(): E { return W; }"
ref T7 "... 32 bytes" "$(e 3:20 "$TW")" "struct B { a: i64; b: i64; c: i64; }\nenum E: union { V(B); W(); }\nfn f(): E { return W; }"
ref T8 "... 8 bytes" "$(e 3:20 "$TW")" "struct Z { }\nenum E: union { V(Z); W(); }\nfn f(): E { return W; }"
ref T9 "a field" "$(e 3:31 "$TW")" "$U\n$H\nfn f(): i64 { var h: H; h.e = W; return 0; }"
ref T10 "through a *E" "$(e 2:25 "$TW")" "$U\nfn f(p: *E): i64 { *p = W; return 0; }"
ref T11 "a for step" "$(e 2:58 "$TW")" "$U\nfn f(): i64 { var e: E = W(); for (var i = 0; i < 1; e = W) { i = 1; } return 0; }"

echo "Q. ? and an arm that calls"
QM="\`?\` propagates a Result or an Option, not the enum 'E' - \`match\` it"
ref Q1 "? on a call" "$(e 3:26 "$QM")" "$U\nfn g(): E { return V(2); }\nfn f(): i64 { var x = g()?; return x; }"
ref Q2 "... a statement" "$(e 3:18 "$QM")" "$U\nfn g(): E { return V(2); }\nfn f(): i64 { g()?; return 0; }"
ref Q3 "... a variable, a field" "$(e 3:59 "$QM")\n$(e 3:77 "$QM")" "$U\n$H\nfn f(): i64 { var e: E = W(); var h: H; h.e = e; var x = e? + 1; var y = h.e?; return x; }"
ref Q4 "an arm of a match on the tag" "$(e 2:46 "a match arm names a variant, and \`V(x)\` calls its constructor - write \`V =>\`")\n$(e 2:68 "a match arm names a variant, and \`W()\` calls its constructor - write \`W =>\`")" "$U\nfn f(): i64 { var e: E = V(1); match e.tag { V(x) => { return x; } W() => { return 3; } } return 0; }"

echo "K. what stays"
X='\nsyscall(60, f());\n'
runs K1 "the same enum twice" "$U\n$U\nfn f(): i64 { var e: E = V(9); return load64(&e + 8); }$X"
runs K2 "a tag compared, matched, kept in an integer" "$U\nfn f(): i64 { var e: E = W(); var n = W; var k: i64 = V; k = W; match e.tag { V => { return 1; } W => { if (e.tag == E.W) { return n + k + 7; } } } return 0; }$X"
runs K3 "a *E field above the enum" "struct H { c: i64; p: *E; }\n$U\nfn f(): i64 { var e: E = W(); var h: H; h.p = &e; return h.p.tag + 8; }$X"
runs K4 "a local that hides a variant, a value and an address" "$U\nfn g(W: E): i64 { var e: E = W; e = W; return e.tag + 8; }\nfn h(W): i64 { var e: E = W; return e.tag + 8; }\nfn f(): i64 { var x: E = W(); return g(x) + h(&x) - 9; }$X"
runs K5 "a plain enum's field above its enum" "struct H { c: i64; e: P; }\nenum P { A; B = 9; }\nfn f(): i64 { var h: H; h.e = B; return h.e; }$X"
runs K6 "explicit, negative and constant tags" "const C = 4;\nenum P { Z = 5; }\nenum E: union { V(i64) = -3; U(i8) = C + 1; W() = Z * 2 - 1; }\nfn f(): i64 { var e: E = V(1); if (e.tag != 0 - 3) { return 1; } var u: E = U(1); if (u.tag != 5) { return 2; } e = W(); return e.tag; }$X"
runs K7 "commas, a trailing one" "enum E: union { V(i64), W(), }\nfn f(): i64 { var e: E = W(); return e.tag + 8; }$X"
runs K8 "in a file with a mod and a private" "private\nmod us;\n$U\nfn f(): i64 { var e: E = V(9); return load64(&e + 8); }\nsyscall(60, us_f());\n"
runs K9 "a dyn after it, and an impl for it" "${TR}$U\nstruct P { a: i64; }\nimpl Show for P { fn show(self): i64 { return self.a; } }\nimpl Show for E { fn show(self): i64 { return self.tag; } }\nfn t(o: dyn Show): i64 { return o.show(); }\nfn f(): i64 { var p = P { 8 }; var e: E = W(); var a: dyn Show = &p; var b: dyn Show = &e; return t(a) + t(b); }$X"
runs K10 "named like a vector" "enum f64v2: union { V(i64); W(); }\nfn t(e: f64v2): i64 { return e.tag; }\nfn f(): i64 { var e: f64v2 = W(); return t(e) + 8; }$X"
runs K11 "in constants and a #pure fn" "$U\nconst S = sizeof(E) - 8 + W;\n#pure\nfn g(x: i64): i64 { var e: E = V(x); return e.tag; }\nfn f(): i64 { return S + g(1); }$X"
runs K12 "a payload of 40,000 bytes" "struct K { b: u8[40000]; }\nenum E: union { V(K); W(); }\nfn f(): i64 { var e: E = W(); return e.tag + 8 + load64(&e + 40000); }$X"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((352 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: each thing an inline enum refuses is one error at its token on four compilers, and what stands beside it runs"
