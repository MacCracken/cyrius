#!/bin/sh
# struct_named_cstring.sh — 6.8.5: a program's own `struct cstring` is its struct as a parameter's type too.
#
# The built-in name was read before the struct in a parameter's type, and there alone: `fn f(s: cstring)` took one word, so
# a struct of three passed its first and the callee read through it (139, compile rc 0). `Result`, `Option`, `Tagged` and the
# vectors lost to a program's struct in 6.7.14; `cstring` was left out. The library beside such a struct still means the
# string by `s: cstring` (parse/types/own_cstring.cyr): lib/string.cyr would not compile otherwise.
# The user's D1 of 2026-12-25. issues/archived/2026-12-25-a-programs-own-struct-cstring-crashes-as-a-parameter.md  CHANGELOG [6.8.5]
#
#   R  the report's program, as it was filed: 42
#   S  the table below, a program a row: with the type named `cstring` it is the program with the type named `cstrinx`, byte
#      for byte, or is refused in the same words; and it gives the row's exit code where this box runs it
#   L  every library file that names the type, in one program beside the struct: byte for byte the other name's
#   M  which files keep the built-in type: a tree with a `lib/` of its own
#   K  no such type declared: `s: cstring` is the string, with its checks
#   D  a field of the type in a struct that derives: the JSON and the Debug text of the other name's program
#   T  6.8.7: the program filed with a type-argument list in a literal (`W { w_two<i64, i64>(1, 2), "abc" }`), as it was filed: 19.
#      issues/archived/2026-12-29-a-receiver-a-branch-or-a-type-list-that-one-reader-does-not-know.md, D3
# What it computes on every target: tests/tcyr/crossos/struct_named_cstring.tcyr and struct_named_cstring_8b.tcyr.
#
# mutant: name_first src/frontend/parse/fn/sig.cyr _classify_param_type "if (_csn_nm != 0) { if (load8(S + 0xEC00000 + tnoff + 7) == 0) { return 0; } }" => "" -> "R report"
# mutant: first_token_unread src/frontend/parse/types/type.cyr _tpn_fold "    var i = 0;" => "    var i = 2;" -> "R report"
# mutant: struct_alone src/frontend/parse/types/type.cyr _tpn_fold "t == 40 || t == 101 || t == 60" => "t == 40" -> "S union"
# mutant: enum_left_out src/frontend/parse/types/type.cyr _tpn_fold " || t == 60) {" => ") {" -> "S enum"
# mutant: library_unnamed src/frontend/parse/fn/def.cyr _tl_pass1 "    _csn_fold(S); " => "    " -> "S strings"
# mutant: library_parameter_unread src/frontend/parse/fn/sig.cyr _classify_param_type "if (_csn_bi(S, tnoff) == 1) {" => "if (load8(S + 0xEC00000 + tnoff + 7) == 0) {" -> "M checks"
# mutant: library_result_unread src/frontend/parse/fn/sig.cyr _crt_name "if (_csn_bi(S, rt_noff) == 1) {" => "if (load8(S + 0xEC00000 + rt_noff + 7) == 0) {" -> "M positions"
# mutant: own_name_is_a_parameters src/frontend/parse/types/own_cstring.cyr _csn_bi "    if (e == 0x000101) { return 1; }" => "    if ((e & 0xFF) == 1) { return 1; }" -> "S type parameter"
# mutant: own_lib_directory src/frontend/lex/filemap.cyr _fm_libpath "    if (load8(p) == 46 && load8(p + 1) == 46) { return 1; }\n    return 0;" => "    return 1;" -> "M src/lib"
# mutant: other_tree_unread src/frontend/lex/filemap.cyr _fm_libpath "    if (load8(p) == 46 && load8(p + 1) == 46) { return 1; }" => "" -> "M ../lib"
# mutant: rooted_unread src/frontend/lex/filemap.cyr _fm_libpath "    if (load8(p) == 47 || load8(p + 1) == 58) { return 1; }" => "" -> "M /lib"
# mutant: dot_slash_unread src/frontend/lex/filemap.cyr _fm_libpath "    while (load8(p) == 46 && load8(p + 1) == 47) { p = p + 2; }" => "" -> "M ./lib"
# mutant: directory_misread src/frontend/lex/filemap.cyr _fm_libpath "    if (load8(p + d - 4) != 47) { return 0; }" => "" -> "M ../mylib"
# mutant: subdirectory_is_one src/frontend/lex/filemap.cyr _fm_libpath "{ d = i; }" => "{ if (d == 0) { d = i; } }" -> "M lib/sub"
# mutant: one_file_for_all src/frontend/parse/types/own_cstring.cyr _csn_means "if (_fm_file(S, GTLINE(S, k)) == f) {" => "if (f > 0) {" -> "M declared"
# mutant: field_unread src/frontend/parse/types/own_cstring.cyr _csn_typed "    if (_csn_dot(S, v, k + 1, w) == 1) { return 1; }" => "" -> "M field ["
# mutant: pointer_unread src/frontend/parse/types/own_cstring.cyr _csn_stars "    while (k > 0) { if (TOKTYP(S, k) != 8) { break; } k = k - 1; }" => "" -> "M pointer in parentheses"
# mutant: declaration_unread src/frontend/parse/types/own_cstring.cyr _csn_sign "    if (p == 40 || p == 101 || p == 60) { return 1; }" => "" -> "M declared, an enum of a union"
# mutant: literal_unread src/frontend/parse/types/own_cstring.cyr _csn_sign "    if (nx == 13) { if (p != 75) { return 1; } }" => "" -> "M literal ["
# mutant: subject_is_a_literal src/frontend/parse/types/own_cstring.cyr _csn_sign "if (p != 75) { return 1; }" => "return 1;" -> "M a subject of the name"
# mutant: names_in_lists src/frontend/parse/types/own_cstring.cyr _csn_sign "    if (nx == 49 || nx == 4 || nx == 10) { return 4; }" => "" -> "M named elsewhere"
# mutant: names_of_parameters src/frontend/parse/types/own_cstring.cyr _csn_sign "    if (_csn_fname(S, _csn_open(S, k)) > 0) { return 4; }" => "" -> "M a parameter called by the name"
# mutant: offsetof_unread src/frontend/parse/types/own_cstring.cyr _csn_sign "        if (_csn_of(S, j, 0x666F74657366666F) == 1) { return 1; }" => "" -> "M offsetof"
# mutant: type_argument_unread src/frontend/parse/types/own_cstring.cyr _csn_sign "{ return _csn_targ(S, k); }" => "{ return 0; }" -> "M type argument ["
# mutant: names_renamed src/frontend/parse/types/own_cstring.cyr _csn_str "if (st == 2) { return 1; }" => "if (st >= 2) { return 1; }" -> "M fn ["
# mutant: name_shows_the_string src/frontend/parse/types/own_cstring.cyr _csn_str "    if ((st & 2) == 0) { return 0; }" => "    if (st == 0) { return 0; }" -> "M a name alone"
# mutant: all_the_string src/frontend/parse/types/own_cstring.cyr _csn_str "    if ((st & 2) == 0) { return 0; }" => "    if (st == 0) { return 1; }" -> "M sizeof alone"
# mutant: beside_a_name_annotation src/frontend/parse/types/own_cstring.cyr _csn_str "    if (p == 49) { return 1; }" => "" -> "M a variable of the name"
# mutant: beside_a_name_list src/frontend/parse/types/own_cstring.cyr _csn_str "    if (TOKTYP(S, j - 1) == 49) { return 1; }" => "" -> "M a slice beside a name"
# mutant: beside_a_name_payload src/frontend/parse/types/own_cstring.cyr _csn_str "_csn_variant(S, j) > 0 || " => "" -> "M the types beside a name"
# mutant: beside_a_name_sizeof src/frontend/parse/types/own_cstring.cyr _csn_str " || _csn_of(S, j, 0x0000666F657A6973) == 1" => "" -> "M the types beside a name"
# mutant: arm_read src/frontend/parse/types/own_cstring.cyr _csn_typed "    if (TOKVAL(S, v) == _em_nm(S)) { return 0; }" => "" -> "M enum's payload ["
# mutant: constructor_read src/frontend/parse/types/own_cstring.cyr _csn_typed "    if (TOKVAL(S, v) == _eu_np - 1) { return 0; }" => "" -> "M payload no file makes"
# mutant: pointer_by_value src/frontend/parse/types/own_cstring.cyr _csn_typed "    if (TOKTYP(S, k - 1) == 8) { return 0; }" => "" -> "M pointer taken"
# mutant: variable_literal_unread src/frontend/parse/types/own_cstring.cyr _csn_typed "    return _csn_lit(S, k + 1);" => "    return 0;" -> "M a literal in a variable"
# mutant: field_is_a_parameter src/frontend/parse/types/own_cstring.cyr _csn_place "    if (TOKTYP(S, o) == 10) { return 1; }" => "    if (1 == 1) { return 1; }" -> "M field alone"
# mutant: past_the_fn src/frontend/parse/types/own_cstring.cyr _csn_dot "if (d < w) { return 0; } }\n        elif (t == 5)" => "if (d < 0) { return 0; } }\n        elif (t == 5)" -> "M a global of a parameter's name"
# mutant: past_the_member src/frontend/parse/types/own_cstring.cyr _csn_dot "        elif (t == 5) { if (d < w) { return 0; } }\n" => "" -> "M a global of a member's name"
# mutant: global_shadow_unread src/frontend/parse/types/own_cstring.cyr _csn_dot "        elif (t == 32) { if (_csn_has(S, k, nm) == 1) { k = _tok_skip_block(S, k, n); } }\n" => "" -> "M a global shadowed"
# mutant: shadow_initializer_unread src/frontend/parse/types/own_cstring.cyr _csn_dot "if (_csn_read(S, k) == 1) { return 1; } } }" => "} }" -> "M read by the shadow's initializer"
# mutant: field_name_is_the_variable src/frontend/parse/types/own_cstring.cyr _csn_read "    if (TOKTYP(S, i - 1) == 41) { return 0; }" => "" -> "M a field of a parameter's name"
# mutant: parentheses_unread src/frontend/parse/types/own_cstring.cyr _csn_read "    var d = _gw_read(S, i);" => "    var d = 0 - 1;\n    if (TOKTYP(S, i + 1) == 41) { d = i + 1; }" -> "M pointer in parentheses"
# mutant: shadow_unread src/frontend/parse/types/own_cstring.cyr _csn_other "        return _csn_block_end(S, k);" => "        return k;" -> "M shadowed in a block"
# mutant: loop_shadow_too_long src/frontend/parse/types/own_cstring.cyr _csn_other "        if (e > 0) { return e; }" => "" -> "M parameter, read below a loop's variable"
# mutant: arm_shadow_unread src/frontend/parse/types/own_cstring.cyr _csn_other "    if (_csn_arm(S, k) == 0) { return k; }" => "    return k;" -> "M shadowed in an arm"
# mutant: field_read_unread src/frontend/parse/types/own_cstring.cyr _csn_field "{ r = r | 1; }" => "{ }" -> "M field of a field"
# mutant: field_literal_unread src/frontend/parse/types/own_cstring.cyr _csn_field "                        r = r | _csn_lit(S, i + 1);\n" => "" -> "M a literal in a field"
# mutant: struct_literal_unread src/frontend/parse/types/own_cstring.cyr _csn_field "    return r | _csn_made(S, v, f);" => "    return r;" -> "M a literal in a literal"
# mutant: struct_literal_first_item src/frontend/parse/types/own_cstring.cyr _csn_made "                    while (k < n && _csn_items(S, i + 1, k) < x) { k = k + 1; }\n" => "" -> "M a literal in a literal"
# mutant: type_list_is_elements src/frontend/parse/types/own_cstring.cyr _csn_items "        elif (t == 2 && d == 1) { var o = _csn_targs(S, b); if (o > 0) { b = o - 1; } }" => "" -> "T a type list"
# mutant: comparisons_are_a_list src/frontend/parse/types/own_cstring.cyr _csn_targs "    var k = 1;\n" => "    if (n > 0) { return o; }\n    var k = 1;\n" -> "M a literal behind two comparisons"
# mutant: named_literal_unread src/frontend/parse/types/own_cstring.cyr _csn_field "{ r = r | 2; }" => "{ }" -> "M a literal in a named literal"
# mutant: struct_literal_miscounted src/frontend/parse/types/own_cstring.cyr _csn_nth "if (t != 49 && t != 8) { r = r + 1; }" => "r = r + 1;" -> "M a literal in a literal"
# mutant: field_of_another src/frontend/parse/types/own_cstring.cyr _csn_field "if (_csn_place(S, i) == 2) { return 0; }" => "" -> "M fields of one name"
# mutant: result_call_unread src/frontend/parse/types/own_cstring.cyr _csn_result "                if (_csn_called(S, i) == 1) { return 1; }\n" => "" -> "M result ["
# mutant: result_word_unread src/frontend/parse/types/own_cstring.cyr _csn_result "{ return 2; }" => "{ return 0; }" -> "M a literal returned"
# mutant: word_number_unread src/frontend/parse/types/own_cstring.cyr _csn_word "    if (t == 30 || t == 1 || t == 44) { return 1; }\n    if (t != 2" => "    if (t == 30 || t == 44) { return 1; }\n    if (t != 2" -> "M a number returned"
# mutant: word_load_unread src/frontend/parse/types/own_cstring.cyr _csn_word "    if (t == 30 || t == 1 || t == 44) { return 1; }\n    if (t != 2" => "    if (t == 30 || t == 1) { return 1; }\n    if (t != 2" -> "M a load returned"
# mutant: word_global_unread src/frontend/parse/types/own_cstring.cyr _csn_word "    if (d < 0) { d = _csn_global(S, TOKVAL(S, i)); }\n" => "" -> "M a global returned"
# mutant: word_parameter_unread src/frontend/parse/types/own_cstring.cyr _csn_word "return TOKTYP(S, d + 1) != 49;" => "return 0;" -> "M a parameter returned"
# mutant: word_variable_unread src/frontend/parse/types/own_cstring.cyr _csn_word "    if (TOKTYP(S, d + 1) != 4) { return 0; }\n" => "    return 0;\n" -> "M a variable returned"
# mutant: receiver_unread src/frontend/parse/types/own_cstring.cyr _csn_called "    while (TOKTYP(S, b - 1) == 41 && TOKTYP(S, b - 2) == 2) { b = b - 2; }" => "" -> "M method's result"
# mutant: call_arguments_unread src/frontend/parse/types/own_cstring.cyr _csn_called "    if (TOKTYP(S, o) == 19) { o = _tok_targs_close(S, o + 1) + 1; }" => "" -> "M generic's result"
# mutant: bound_call_unread src/frontend/parse/types/own_cstring.cyr _csn_called "    return _csn_dot(S, b - 2, c + 1, 0);" => "    return 0;" -> "M result in a variable"
# mutant: payload_read_unread src/frontend/parse/types/own_cstring.cyr _csn_payload "                if (_csn_arm(S, i + 2) == 1) { if (_csn_dot(S, i + 2, i + 6, 1) == 1) { return 1; } }\n" => "" -> "M payload ["
# mutant: payload_made_unread src/frontend/parse/types/own_cstring.cyr _csn_payload "                r = 2;\n" => "" -> "M a payload made"
# mutant: constructor_makes_it src/frontend/parse/types/own_cstring.cyr _csn_payload " && TOKTYP(S, i - 1) != 32" => "" -> "M payload no file makes"
# mutant: payload_above_unread src/frontend/parse/types/own_cstring.cyr _csn_payload "    if (v < _csn_at) { return 2; }\n" => "" -> "M payload above the type"
# mutant: derive_name_first src/frontend/lex/pp/accessor.cyr _pp_is_cstr "    if (_pp_csn_at < 0) { return 1; }" => "    return 1;" -> "D struct"
# mutant: derive_debug_name_first src/frontend/lex/pp/debug.cyr PP_DBG_KIND "if (_pp_is_cstr(t) == 1) {" => "if (w == 0x00676E6972747363) {" -> "D Debug"
# mutant: derive_below_is_above src/frontend/lex/pp/accessor.cyr _pp_is_cstr "    if (_pp_csn_en == 0) { if (_pp_csn_at > _pp_dline_at) { return 1; } }" => "" -> "D struct below"
# mutant: derive_enum_is_a_struct src/frontend/lex/pp/accessor.cyr _pp_csn_decl "    if (w == 4) { _pp_csn_en = 1 - _pp_csn_union(b, p + 7, n); }" => "" -> "D enum below"
# mutant: derive_enum_union_is_plain src/frontend/lex/pp/accessor.cyr _pp_csn_union "    return _drv_is(b, p, 5, \"union\");" => "    return 0;" -> "D enum of a union below"
# mutant: derive_reads_a_comment src/frontend/lex/pp/accessor.cyr _pp_csn_decl "    if (st != 0) { return 0; }" => "" -> "D comment"
# mutant: derive_reads_a_longer_name src/frontend/lex/pp/accessor.cyr _pp_csn_decl "    if (CCLASS(load8(b + p + 7)) >= 2) { return 0; }" => "" -> "D longer name"
# mutant: derive_library_unread src/frontend/lex/pp/accessor.cyr _pp_is_cstr "    if (_fm_libpath(_pp_curfile_ptr()) == 0) { return 0; }" => "    return 0;" -> "D library ["
# mutant: derive_library_never_its_own src/frontend/lex/pp/accessor.cyr _pp_is_cstr "    if (_pp_csn_here(_pp_dline_base, _pp_csn_at) == 1) { return 0; }" => "" -> "D library's own"
# mutant: derived_field_is_the_struct src/frontend/parse/types/own_cstring.cyr _csn_means "    var dv = _csn_derived(S, f);" => "    var dv = 0;" -> "D library, a struct of three"
# mutant: derive_any_file src/frontend/parse/types/own_cstring.cyr _csn_derived "if (_drv_is(b, 0, n, vec_get(_pp_csn_lib, i)) == 1) { return 1; }" => "return 1;" -> "D library, another file's"
# mutant: derive_library_any_file src/frontend/lex/pp/accessor.cyr _pp_csn_here "if (load8(b + p + 8 + i) != load8(f + i)) { return 0; }" => "" -> "D library, the type in a file"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=struct_named_cstring
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/drivers.inc"
ulimit -c 0 2> /dev/null || true
fail=0
pass=0
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }   # after gate.inc, whose own has another format
ok() { pass=$((pass + 1)); }

# A driver of each target, as a compiler this box runs; RUN the ones whose programs it runs too.
ALL=""
RUN=""
for f in $(drv_distinct target); do
    rc=0; drv_emit "$f" "$T" || rc=$?
    if [ "$rc" = 0 ]; then ALL="$ALL $f"
    elif [ "$rc" = 77 ]; then echo "  SKIP (named): $f: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); continue
    else bad "$f does not build: $DRV_WHY"; continue; fi
    if drv_runs "$f"; then RUN="$RUN $f"
    elif [ "$(drv "$f" runs)" != none ]; then echo "  SKIP (named): what $f writes: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
done

# comp <driver> <source> <out>: its rc in RC, what it wrote in <out>, what it said in <out>.err
comp() { RC=0; "$T/$1.emit" < "$2" > "$3" 2> "$3.err" || RC=$?; return 0; }
first() { grep '^error' "$1" | head -1 | cut -c1-170; }
# exits <row> <driver> <image> <code>: what the image gives, where this box runs it
exits() {
    case " $RUN " in *" $2 "*) ;; *) return 0 ;; esac
    rc=0; drv_run "$2" "$T" "$3" > /dev/null 2>&1 || rc=$?
    if [ "$rc" = "$4" ]; then ok; else bad "$1 [$2]: exit $rc, want $4"; fi
}
# alike <row> <driver> <source, its type named Qstring> <exit code, or `no`: refused>
alike() {
    sed 's/Qstring/cstring/g' "$3" > "$T/own.cyr"
    sed 's/Qstring/cstrinx/g' "$3" > "$T/other.cyr"
    comp "$2" "$T/other.cyr" "$T/other"; orc=$RC
    comp "$2" "$T/own.cyr" "$T/own"
    if [ "$4" = no ]; then
        sed 's/cstrinx/cstring/g' "$T/other.err" > "$T/want"
        if [ "$orc" -eq 0 ] || [ ! -s "$T/want" ]; then bad "$1 [$2]: the other name is not refused"
        elif [ "$RC" -ne 0 ] && [ ! -s "$T/own" ] && cmp -s "$T/own.err" "$T/want"; then ok
        else bad "$1 [$2]: rc $RC, want the other name's words: $(first "$T/own.err") / $(first "$T/want")"; fi
        return 0
    fi
    if [ "$orc" -ne 0 ] || [ ! -s "$T/other" ]; then bad "$1 [$2]: the other name does not build: $(first "$T/other.err")"; return 0; fi
    if [ "$RC" -ne 0 ]; then bad "$1 [$2]: does not build: $(first "$T/own.err")"; return 0; fi
    if cmp -s "$T/own" "$T/other"; then ok; else bad "$1 [$2]: not the bytes of the other name"; fi
    exits "$1" "$2" "$T/own" "$4"
}

# ── R ──
cat > "$T/r.cyr" <<'EOF'
struct cstring { a; b; c; }
fn f(s: cstring): i64 { return s.b; }
fn main(): i64 { var s = cstring { 1, 42, 3 }; return f(s); }
syscall(60, main());
EOF
for d in $ALL; do
    comp "$d" "$T/r.cyr" "$T/bin"
    if [ "$RC" -ne 0 ] || [ ! -s "$T/bin" ]; then bad "R report [$d]: rc $RC: $(first "$T/bin.err")"; continue; fi
    ok
    exits "R report" "$d" "$T/bin" 42
done

# ── S ── a row is `== <its name> = <exit code, or no>` and the program under it; W is the struct of three words
cat > "$T/table" <<'EOF'
== 24 bytes = 42
W
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return f(s); }
== 16 bytes = 42
struct Qstring { a; b; }
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 42 }; return f(s); }
== 8 bytes = 42
struct Qstring { a; }
impl Qstring { fn g(self) { return self.a; } fn h(self: Qstring) { return self.a; } fn z(self: *Qstring) { self.a = self.a + 1; return 0; } }
fn f(s: Qstring): i64 { return s.a; }
fn main(): i64 { var s = Qstring { 13 }; s.z(); return s.g() + s.h() + f(s); }
== 4 bytes = 42
struct Qstring { a: i16; b: i16; }
fn f(s: Qstring): i64 { return s.a + s.b; }
fn main(): i64 { var s = Qstring { 40, 2 }; return f(s); }
== methods = 42
W
impl Qstring { fn g(self) { return self.b; } fn h(self: Qstring) { return self.c; } fn k(self, o: Qstring) { return o.a + self.a; } }
struct P { a; }
impl P { fn m(self, o: Qstring) { return o.a + self.a; } }
fn main(): i64 { var s = Qstring { 1, 2, 30 }; var p = P { 7 }; return s.g() + s.h() + s.k(s) + p.m(s); }
== generics = 42
W
struct Bx<T> { v: T; n; }
fn idv<T>(x: T): T { return x; }
fn nb<T>(x: T, o: Qstring): i64 { return o.b; }
fn tb<T>(b: Bx<T>): T { return b.v; }
fn main(): i64 { var s = Qstring { 1, 21, 3 }; var t = idv<Qstring>(s); var u = idv(s); var b: Bx<Qstring>; b.v = s; b.n = 1; var w = tb<Qstring>(b); return nb<i64>(4, t) + u.b + w.a - 1; }
== generic struct = 42
struct Qstring<T> { a: T; b: T; c: T; }
fn f<T>(s: Qstring<T>): T { return s.b; }
fn g(s: Qstring<i64>): i64 { return s.c; }
fn main(): i64 { var s: Qstring<i64>; s.a = 1; s.b = 40; s.c = 2; return f(s) + g(s); }
== type parameter = 42
W
fn idv<Qstring>(x: Qstring): Qstring { var y: Qstring = x; return y; }
fn main(): i64 { var s = Qstring { 1, 37, 3 }; return idv(5) + s.b; }
== pointer = 42
W
fn f(p: *Qstring): i64 { p.a = 9; return p.b + (*p).c; }
fn g(p: *Qstring): i64 { return f(p); }
fn h(p: *Qstring): i64 { return (*(p + 1)).b; }
fn main(): i64 { var s = Qstring { 1, 20, 13 }; var a: i64[6]; a[4] = 20; return f(&s) + g(s) - 33 + s.a - h(&a) + 20; }
== declared below = 42
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return f(s); }
W
== called above = 42
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return f(s); }
fn f(s: Qstring): i64 { return s.b; }
W
== field and result = 42
W
struct Rec { q: Qstring; p: *Qstring; n; }
fn mk(b): Qstring { var t = Qstring { 1, b, 3 }; return t; }
fn f(s: Qstring): i64 { return s.b; }
fn w(x: Rec): i64 { return f(x.q) + x.n; }
fn main(): i64 { var s = mk(40); var x: Rec; x.q = s; x.p = &s; x.n = 2; return w(x) + f(x.q) + f(mk(1)) - x.p.b - 1; }
== copies = 42
W
fn wr(s: Qstring): i64 { s.b = 99; return s.b; }
fn bump(p: *Qstring): i64 { p.b = p.b + 10; return 0; }
fn r(s: Qstring, n): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 32, 3 }; wr(s); var k = r(s, bump(&s)); return s.b + k - 32; }
== tail and stack = 42
W
fn g(n, s: Qstring): i64 { if (n == 0) { return s.b; } return g(n - 1, s); }
fn far(a, b, c, d, e, g, h, i, s: Qstring, z: Qstring): i64 { return s.c + z.b + i; }
fn main(): i64 { var s = Qstring { 1, 16, 2 }; return g(4, s) + far(1, 2, 3, 4, 5, 6, 7, 8, s, s); }
== named and default = 42
W
fn f(n, s: Qstring, k = 5): i64 { return s.b + n + k; }
fn main(): i64 { var s = Qstring { 1, 30, 3 }; return f(s: s, n: 7); }
== operator = 42
struct Qstring { a; b; }
fn Qstring_add(x: Qstring, y: Qstring): Qstring { var r: Qstring; r.a = x.a + y.a; r.b = x.b + y.b; return r; }
fn main(): i64 { var s = Qstring { 1, 20 }; var t = Qstring { 2, 22 }; var u = s + t; return u.b; }
== inline = 42
W
#inline
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return f(s); }
== global = 42
W
var gs: Qstring = Qstring { 1, 42, 3 };
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { return f(gs); }
== union = 42
union Qstring { a; b: i32; c: i32[4]; }
fn f(s: Qstring): i64 { return s.b; }
fn h(p: *Qstring): i64 { return p.b; }
fn main(): i64 { var s: Qstring; s.a = 42; return f(s) + h(s) - 42; }
== enum = 42
enum Qstring { A; B; C = 40; }
fn f(e: Qstring): i64 { return e; }
fn main(): i64 { var x: Qstring = C; return f(x) + f(2); }
== enum of a union = 42
enum Qstring: union { V(i64); N(); }
fn f(e: Qstring): i64 { match (e) { V(x) => { return x; } N() => { return 1; } } return 2; }
fn main(): i64 { var e: Qstring = V(42); return f(e); }
== strings = 42
include "lib/syscalls.cyr"
include "lib/string.cyr"
W
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 30, 3 }; println("ab"); return f(s) + strlen("abc") + atoi("7") + strchr("abc", 99); }
== strings beside one word = 42
include "lib/syscalls.cyr"
include "lib/string.cyr"
struct Qstring { a; }
fn f(s: Qstring): i64 { return s.a; }
fn main(): i64 { var s = Qstring { 29 }; println("ab"); return f(s) + strlen("abc") + atoi("7") + strchr("abc", 99) + streq("a", "a"); }
== strings below the struct = 42
W
include "lib/syscalls.cyr"
include "lib/string.cyr"
fn main(): i64 { var s = Qstring { 1, 39, 3 }; return s.b + strlen("abc"); }
== strings beside an enum = 42
include "lib/syscalls.cyr"
include "lib/string.cyr"
enum Qstring { A; B; C = 39; }
fn f(e: Qstring): i64 { return e; }
fn main(): i64 { return f(C) + strlen("abc"); }
== a word is no struct = no
W
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { return f(5); }
== another struct = no
W
struct P { a; b; c; }
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { var p = P { 1, 2, 3 }; return f(p); }
== the struct is no string = no
include "lib/string.cyr"
W
fn main(): i64 { var s = Qstring { 1, 2, 3 }; return strlen(s); }
EOF
awk -v d="$T" '/^== /{ n++; l = $0; sub(/^== /, "", l); k = l; sub(/ = .*/, "", l); sub(/.* = /, "", k)
        f = d "/s" n ".cyr"; print l > (d "/s" n ".name"); print k > (d "/s" n ".want"); next }
    /^W$/{ print "struct Qstring { a; b; c; }" > f; next }
    { print > f }
    END { print n > (d "/rows") }' "$T/table"
N=$(cat "$T/rows")
[ "$N" -ge 28 ] || bad "S: $N rows, the table lost some"
i=1
while [ "$i" -le "$N" ]; do
    want=$(cat "$T/s$i.want")
    [ "$want" = no ] || echo 'syscall(60, main());' >> "$T/s$i.cyr"
    for d in $ALL; do alike "S $(cat "$T/s$i.name")" "$d" "$T/s$i.cyr" "$want"; done
    i=$((i + 1))
done

# ── L ──
FILES=$(grep -lE '^[^#]*:[[:space:]]*\*?cstring' lib/*.cyr)
NF=$(echo "$FILES" | wc -l)
[ "$NF" -ge 7 ] || bad "L: $NF library files name the type, want 7 or more"
{
    # What those files need, in an order they take: the includes of the test that reads most of the library.
    sed -n 's/^\(include "lib\/[^"]*"\).*/\1/p' tests/tcyr/frontend/preprocessor_past_cap.tcyr | awk '!s[$0]++'
    cat <<'EOF'
struct Qstring { a; b; c; }
fn f(s: Qstring): i64 { return s.b; }
fn main(): i64 { alloc_init(); var s = Qstring { 1, 42, 3 }; println("ab"); return f(s) + strlen("abc") - 3; }
syscall(60, main());
EOF
} > "$T/l.cyr"
for f in $FILES; do
    if grep -q "^include \"$f\"" "$T/l.cyr"; then ok; continue; fi
    case $f in
        lib/bayan-pdf.cyr | lib/json_why.cyr | lib/vani-pipewire.cyr) sed -i "s|^struct Qstring|include \"$f\"\n&|" "$T/l.cyr"; ok ;;
        lib/sbi.cyr)       # an `ecall` of RISC-V's: beside the struct alone
            printf 'include "lib/sbi.cyr"\nstruct Qstring { a; b; c; }\nfn f(s: Qstring): i64 { return s.b; }\nfn main(): i64 { var s = Qstring { 1, 42, 3 }; return f(s); }\nsyscall(60, main());\n' > "$T/sbi.cyr"
            for d in $ALL; do [ "$(drv "$d" backend)" != riscv64 ] || alike "L $f" "$d" "$T/sbi.cyr" 42; done ;;
        *) bad "L: $f names the type and is in no row" ;;
    esac
done
alike "L the library" main "$T/l.cyr" 42

# ── M ── a tree of its own: the program in the directory, what it includes beside it
export CYRIUS_ALLOW_PARENT_INCLUDES=1 CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1   # the rows of a library elsewhere
mkdir -p "$T/p/w/lib/sub" "$T/p/w/src/lib" "$T/p/lib" "$T/p/mylib"
# take <lib/x.cyr>: that file into the tree, and what it includes
take() {
    [ ! -f "$T/p/w/$1" ] || return 0
    [ -f "$1" ] || return 0          # another system's, named under a condition
    mkdir -p "$T/p/w/$(dirname "$1")"
    cp "$1" "$T/p/w/$1"
    for _t in $(sed -n 's/^[[:space:]]*include "\([^"]*\)".*/\1/p' "$1"); do take "$_t"; done
}
take lib/syscalls.cyr
take lib/string.cyr
take lib/slice.cyr
# tree <row> <where the file stands> <how the program names it> <exit code>: $T/mine is the file, $T/prog the program
# below its includes; a line of $T/prog that starts with `INCLUDE` is the include
tree() {
    for nm in cstring cstrinx; do
        sed "s/Qstring/$nm/g" "$T/mine" > "$T/p/w/$2"
        sed "s/Qstring/$nm/g; s|^INCLUDE\$|include \"$3\"|" "$T/prog" > "$T/m_$nm.cyr"
        for d in main $(drivers sample=yes); do
            RC=0; (cd "$T/p/w" && "$T/$d.emit" < "$T/m_$nm.cyr" > "$T/m_$nm.$d" 2> "$T/m_$nm.$d.err") || RC=$?
            echo "$RC" > "$T/m_$nm.$d.rc"
        done
    done
    rm -f "$T/p/w/$2"
    for d in main $(drivers sample=yes); do
        if [ "$(cat "$T/m_cstrinx.$d.rc")" != 0 ]; then bad "M $1 [$d]: the other name does not build: $(first "$T/m_cstrinx.$d.err")"
        elif [ "$(cat "$T/m_cstring.$d.rc")" != 0 ]; then bad "M $1 [$d]: does not build: $(first "$T/m_cstring.$d.err")"
        elif cmp -s "$T/m_cstring.$d" "$T/m_cstrinx.$d"; then ok; exits "M $1" "$d" "$T/m_cstring.$d" "$4"
        else bad "M $1 [$d]: not the bytes of the other name"; fi
    done
}
prog() { { printf 'include "lib/syscalls.cyr"\nstruct Qstring { a; b; c; }\nINCLUDE\n'; cat; } > "$T/prog"; }

# A file that means the string: `cstring` stays, `Qstring` is the program's type
WORD='fn ln(s: cstring): i64 { var i = 0; while (load8(s + i) != 0) { i = i + 1; } return i; }'
prog <<'EOF'
fn main(): i64 { var s = Qstring { 1, 39, 3 }; return s.b + ln("abc"); }
syscall(60, main());
EOF
echo "$WORD" > "$T/mine"
tree "lib" lib/mine.cyr lib/mine.cyr 42
tree "./lib" lib/mine.cyr ./lib/mine.cyr 42
tree "../lib" ../lib/mine.cyr ../lib/mine.cyr 42
tree "/lib" ../lib/mine.cyr "$T/p/lib/mine.cyr" 42
# ... and the places a type stands in
cat > "$T/mine" <<EOF
$WORD
struct Hd { a: cstring; b: *cstring; }
fn hd_size(): i64 { return sizeof(Hd) + sizeof(cstring); }
fn nm(): cstring { return "hi"; }
fn two(): (cstring, i64) { return ("hi", 3); }
fn lm(s: cstring, n: i64 = 1): i64 { var p: cstring = s; var q: *cstring = &p; return ln(load64(q)) + n; }
EOF
prog <<'EOF'
fn main(): i64 { var s = Qstring { 1, 39, 3 }; var a, b = two(); return hd_size() + load8(nm()) - 104 + load8(a) - 104 + b + lm("abc") + s.b - 28; }
syscall(60, main());
EOF
tree "positions" lib/mine.cyr lib/mine.cyr 42
# ... with the string's checks, which name the type as it is written
printf '%s\nfn bad(): i64 { return ln(5); }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
printf 'struct cstring { a; b; c; }\ninclude "lib/mine.cyr"\n' > "$T/m.cyr"
RC=0; (cd "$T/p/w" && "$T/main.emit" < "$T/m.cyr" > "$T/bin" 2> "$T/bin.err") || RC=$?
if [ "$RC" -ne 0 ] && grep -q "^error:lib/mine.cyr:2:.*passing integer literal 5 to 'ln' which expects a cstring" "$T/bin.err"; then ok
else bad "M checks: rc $RC, want the literal refused: $(first "$T/bin.err")"; fi

# A file that means the struct: it reads a field, writes a literal, has an impl, declares it
prog <<'EOF'
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return mf(s); }
syscall(60, main());
EOF
echo 'fn mf(s: Qstring): i64 { return s.b; }' > "$T/mine"
tree "field" lib/mine.cyr lib/mine.cyr 42
tree "src/lib" src/lib/mine.cyr src/lib/mine.cyr 42
tree "../mylib" ../mylib/mine.cyr ../mylib/mine.cyr 42
# ... only handed on, where nothing shows it: a program's own file, and a directory below lib/
echo 'fn mf(s: Qstring): i64 { return mg(s); }' > "$T/mine"
prog <<'EOF'
fn mg(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return mf(s); }
syscall(60, main());
EOF
tree "src/lib, handed on" src/lib/mine.cyr src/lib/mine.cyr 42
tree "../mylib, handed on" ../mylib/mine.cyr ../mylib/mine.cyr 42
tree "lib/sub, handed on" lib/sub/mine.cyr lib/sub/mine.cyr 42
echo 'fn mf(p: *Qstring): i64 { return p.b; }' > "$T/mine"
prog <<'EOF'
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return mf(&s); }
syscall(60, main());
EOF
tree "pointer" lib/mine.cyr lib/mine.cyr 42
printf 'fn mk(b): Qstring { var t = Qstring { 1, b, 3 }; return t; }\nfn mf(s: Qstring): i64 { return mg(s); }\n' > "$T/mine"
prog <<'EOF'
fn mg(s: Qstring): i64 { return s.b; }
fn main(): i64 { return mf(mk(42)); }
syscall(60, main());
EOF
tree "literal" lib/mine.cyr lib/mine.cyr 42
echo 'impl Qstring { fn mv(self): i64 { return mg(self); } }' > "$T/mine"
prog <<'EOF'
fn mg(p: *Qstring): i64 { return p.b; }
fn main(): i64 { var s = Qstring { 1, 42, 3 }; return s.mv(); }
syscall(60, main());
EOF
tree "impl" lib/mine.cyr lib/mine.cyr 42
printf 'fn mk(b): Qstring { var t: Qstring = mh(b); if (b > 1) { b = 1; } t.a = b; return t; }\n' > "$T/mine"
prog <<'EOF'
fn mh(b): Qstring { var t = Qstring { 1, b, 3 }; return t; }
fn main(): i64 { var s = mk(41); return s.a + s.b; }
syscall(60, main());
EOF
tree "local" lib/mine.cyr lib/mine.cyr 42
printf 'struct Qstring { a; b; c; }\nfn mf(s: Qstring): i64 { return mg(s); }\n' > "$T/mine"
cat > "$T/prog" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
INCLUDE
fn mg(s: Qstring): i64 { return s.b; }
fn main(): i64 { var s = Qstring { 1, 39, 3 }; return mf(s) + strlen("abc"); }
syscall(60, main());
EOF
tree "declared" lib/mine.cyr lib/mine.cyr 42
printf 'enum Qstring: union { V(i64); N(); }\nfn vv(s: Qstring): i64 { match (s) { V(x) => { return x; } N() => { return 1; } } return 0; }\n' > "$T/mine"
cat > "$T/prog" <<'EOF'
include "lib/syscalls.cyr"
INCLUDE
fn main(): i64 { var e: Qstring = V(42); return vv(e); }
syscall(60, main());
EOF
tree "declared, an enum of a union" lib/mine.cyr lib/mine.cyr 42
# ... beside a file that means the string: each its own
echo 'fn mf(s: Qstring): i64 { return s.b; }' > "$T/mine"
cat > "$T/prog" <<'EOF'
include "lib/syscalls.cyr"
struct Qstring { a; b; c; }
INCLUDE
include "lib/string.cyr"
fn main(): i64 { var s = Qstring { 1, 39, 3 }; return mf(s) + strlen("abc"); }
syscall(60, main());
EOF
tree "two files" lib/mine.cyr lib/mine.cyr 42

# What looks like a field of the string's name and is none: another fn's, a member's, the program's own variable
prog <<'EOF'
struct Ob { b; }
fn main(): i64 { var s = Qstring { 1, 36, 3 }; var o = Ob { 3 }; return s.b + ln("abc") + ot(o); }
syscall(60, main());
EOF
sed -i 's/^struct Ob.*//' "$T/prog"
printf '%s\nstruct Ob { b; }\nfn ot(s: Ob): i64 { return s.b; }\n' "$WORD" > "$T/mine"
tree "next fn" lib/mine.cyr lib/mine.cyr 42
printf 'struct Ob { b; }\ntrait Tk { fn take(self, s: cstring): i64; fn also(self, s: Ob): i64 { return s.b; } }\nfn ot(s: Ob): i64 { return s.b; }\n%s\n' "$WORD" > "$T/mine"
tree "member" lib/mine.cyr lib/mine.cyr 42
printf '%s\nvar s: cstring = "abc";\nfn gl(): i64 { return ln(s); }\n' "$WORD" > "$T/mine"
prog <<'EOF'
fn main(): i64 { var q = Qstring { 1, 39, 3 }; return q.b + gl(); }
fn other(): i64 { var s = Qstring { 1, 2, 3 }; return s.b; }
syscall(60, main());
EOF
tree "global" lib/mine.cyr lib/mine.cyr 42
# A name `cstring` that is no type's keeps its spelling, in a library file too
none() {   # <row> <exit code>: $T/p/w/lib/mine.cyr, and $T/prog without its struct
    for d in main $(drivers sample=yes); do
        RC=0; (cd "$T/p/w" && "$T/$d.emit" < "$T/prog" > "$T/bin" 2> "$T/bin.err") || RC=$?
        if [ "$RC" -ne 0 ]; then bad "M $1 [$d]: rc $RC: $(first "$T/bin.err")"; else ok; exits "M $1" "$d" "$T/bin" "$2"; fi
    done
}
rest() { { printf 'include "lib/syscalls.cyr"\ninclude "lib/mine.cyr"\nstruct cstring { a; b; c; }\n'; cat; } > "$T/prog"; }
printf '%s\nfn cstring(p): i64 { return load8(p); }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn main(): i64 { var s = "*"; return cstring(s); }
syscall(60, main());
EOF
none "fn" 42
printf '%s\nstruct Rn { n; cstring; }\nfn rn(p: *Rn, v): i64 { p.n = v; return 0; }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn main(): i64 { var r = Rn { 1, 2 }; r.cstring = 40; rn(&r, 2); return r.n + r.cstring; }
syscall(60, main());
EOF
none "field's name" 42
printf '%s\nfn nx(n, cstring: i64 = 2): i64 { return n * 2; }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn main(): i64 { return nx(1) + nx(20, cstring: 30); }
syscall(60, main());
EOF
none "parameter's name" 42
printf '%s\nfn ny(cstring, s: cstring): i64 { return ln(cstring) + ln(s) + 36; }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn main(): i64 { return ny(cstring: "abc", s: "abc"); }
syscall(60, main());
EOF
none "a parameter called by the name" 42
printf '%s\nfn zz(): i64 { return ln("abc") + take(cstring: 37) + ln(cstring("ab")); }\n' "$WORD" > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn take(cstring): i64 { return cstring; }
fn cstring(p): i64 { return p; }
fn main(): i64 { return zz(); }
syscall(60, main());
EOF
none "named elsewhere" 42
# An inline enum above the program's type, whose payload the parser reads as the string there
printf 'enum ZE: union { V(cstring); N(); }\nfn zz(): i64 { return sizeof(ZE); }\n' > "$T/p/w/lib/mine.cyr"
rest <<'EOF'
fn main(): i64 { return zz() + 26; }
syscall(60, main());
EOF
none "payload above the type" 42

# The table: <row> ~ <a library file, `|` between its lines>. zz() is 3 in one that means the string, where the type is written
# `cstring` (`lits`: beside no parameter that takes one by value), and 42 in one that means the struct, where it is `Qstring`
# beside such a parameter.
cat > "$T/words" <<'EOF'
enum's payload~enum ZE: union { V(cstring); N(); }|fn zz(): i64 { var e: ZE = V("abc"); match (e) { V(q) => { return ln(q); } N() => { return 1; } } return 0; }
enum's payload, made in a fn~enum ZE: union { V(cstring); N(); }|fn mk(p): ZE { return V(p); }|fn zz(): i64 { var e: ZE = mk("abc"); match (e) { V(q) => { return ln(q); } N() => { return 1; } } return 0; }
result, a string~fn mk(): cstring { return "abc"; }|fn zz(): i64 { return ln(mk()); }
a variable of the name~fn zz(): i64 { var cstring = "abc"; return ln(cstring); }
a typed variable of the name~fn zz(): i64 { var cstring: cstring = "abc"; return ln(cstring); }
a parameter of the name~fn zf(cstring: cstring): i64 { return ln(cstring); }|fn zz(): i64 { return zf("abc"); }
a parameter of the name before one~fn zf(cstring, s: cstring): i64 { return ln(cstring) + ln(s); }|fn zz(): i64 { return zf("a", "bc"); }
a field of the name~struct ZR { cstring; n; }|fn zz(): i64 { var r = ZR { "abc", 3 }; return ln(r.cstring); }
a fn of the name~fn cstring(s: cstring): cstring { return s; }|fn zz(): i64 { return ln(cstring("abc")); }
a subject of the name~enum ZC { RR; GG; }|fn zm(cstring): i64 { match cstring { RR => { return 1; } GG => { return 2; } } return 3; }|fn zz(): i64 { return ln("a") + zm(GG); }
a slice beside a name~include "lib/slice.cyr"|fn zz(): i64 { var cstring = "a"; var ar: i64[2]; store64(&ar, cstring); store64(&ar + 8, "abc"); var sl: [cstring] = 0; slice_set(&sl, &ar, 2); return ln(sl[1]); }
a global of a parameter's name~struct ZL { len: i64; }|var s: ZL = ZL { 1 };|fn zf(s: cstring): i64 { return ln(s); }|fn zz(): i64 { return zf("ab") + s.len; }
a global of a member's name~struct ZL { len: i64; }|var s: ZL = ZL { 1 };|trait Tk { fn take(self, s: cstring): i64; fn also(self): i64 { return s.len; } }|fn zz(): i64 { return ln("ab") + s.len; }
the types beside a name~enum ZE: union { V(cstring); N(); }|struct ZR { cstring; p: *cstring; }|fn two(): (cstring, i64) { return ("abc", 1); }|fn zz(): i64 { var e: ZE = V("abc"); var a, b = two(); match (e) { V(q) => { return ln(q) + ln(a) + sizeof(cstring) + sizeof(ZR) - 27; } N() => { return 1; } } return 0; }
shadowed in a block~struct ZL { len: i64; }|fn zf(s: cstring): i64 { { var s = ZL { 3 }; return s.len; } }|fn zz(): i64 { return zf("abcd"); }
shadowed in a loop~struct ZL { len: i64; }|fn zf(s: cstring): i64 { var r = 0; for (var s = ZL { 2 }; r < 3; r = r + 1) { r = s.len; } return r; }|fn zz(): i64 { return zf("abcd"); }
shadowed in an arm~struct ZL { len: i64; n: i64; }|enum ZE: union { A(ZL); B(); }|fn zf(s: cstring, e: *ZE): i64 { match (*e) { A(s) => { return s.len; } B() => { return 1; } } return 0; }|fn zz(): i64 { var q: ZL = ZL { 3, 4 }; var e: ZE = A(q); return zf("abcd", &e); }
a global shadowed~struct ZL { len: i64; }|var gz: cstring = "a";|fn zh(gz: *ZL): i64 { return gz.len; }|fn zz(): i64 { var q = ZL { 2 }; return ln(gz) + zh(&q); }
a field of a parameter's name~struct ZL { len: i64; }|struct ZR { s: ZL; }|fn zf(s: cstring, r: *ZR): i64 { return ln(s) + r.s.len; }|fn zz(): i64 { var r: ZR; r.s.len = 1; return zf("ab", &r); }
fields of one name~struct ZL { len: i64; }|struct ZA { s: ZL; }|struct ZB { s: cstring; }|fn zz(): i64 { var r: ZA; r.s.len = 1; return ln("ab") + r.s.len; }
a call's own field~struct ZL { len: i64; }|fn mkl(s: cstring): ZL { var r: ZL = ZL { ln(s) }; return r; }|fn zf(s: cstring): i64 { return mkl(s).len; }|fn zz(): i64 { return zf("abc"); }
EOF
cat > "$T/lits" <<'EOF'
a literal in a variable~fn zz(): i64 { var s: cstring = "abc"; return un(s) + sizeof(cstring) - 8; }
a literal in a field~struct ZR { s: cstring; n; }|fn zz(): i64 { var r: ZR; r.s = "abc"; return un(r.s) + sizeof(ZR) - 16; }
a literal in a literal~struct ZR { n: i64; v: Vec<i64>; p: *i64; s: cstring; }|fn zz(): i64 { var r = ZR { id(1), 0, 0, "abc" }; return un(r.s) + sizeof(ZR) - 32; }|fn id(a, b = 2) { return a; }
a literal behind a type list~struct ZR { n: i64; s: cstring; }|fn zt<A, B>(a: A, b: B): i64 { return a * 10 + b; }|fn zz(): i64 { var r = ZR { zt<i64, i64>(1, 2), "abc" }; return un(r.s) + sizeof(ZR) - 16; }
a literal behind a type list and a comma of its own~struct ZR { n: i64; m: i64; s: cstring; }|fn zz(): i64 { var r = ZR { 1 + zt<i64, i64>(1, 2), zt<i64, i64>(3, zt<i64, i64>(4, 5)), "abc" }; return un(r.s) + sizeof(ZR) - 24; }|fn zt<A, B>(a: A, b: B): i64 { return a * 10 + b; }
a literal behind a method's type list~struct ZR { n: i64; s: cstring; }|struct ZX { k; }|impl ZX { fn zt<A, B>(self, a: A, b: B): i64 { return a * 10 + b; } }|fn zz(): i64 { var x = ZX { 1 }; var r = ZR { x.zt<i64, i64>(1, 2), "abc" }; return un(r.s) + sizeof(ZR) - 16; }
a literal behind a type list, in a generic~struct ZR { n: i64; s: cstring; }|fn zt<A, B>(a: A, b: B): i64 { return a * 10 + b; }|fn zg<T>(x: T): i64 { var r = ZR { zt<T, i64>(x, 2), "abc" }; return un(r.s) + sizeof(ZR) - 16; }|fn zz(): i64 { return zg(5); }
a literal behind a type list, at top level~struct ZR { n: i64; s: cstring; }|fn zt<A, B>(a: A, b: B): i64 { return a * 10 + b; }|var zr = ZR { zt<i64, i64>(1, 2), "abc" };|fn zz(): i64 { return un(zr.s) + sizeof(ZR) - 16; }
a literal behind two comparisons~struct ZR { n; m; s: cstring; }|fn zz(): i64 { var a = 1; var b = 2; var c = 3; var r = ZR { a < b, c > (3), "abc" }; return un(r.s) + sizeof(ZR) - 24 + r.n - 1 + r.m; }
a literal in a named literal~struct ZR { n; s: cstring; }|fn zz(): i64 { var r = ZR { s: "abc", n: 0 }; return un(r.s) + sizeof(ZR) - 16; }
a literal returned~fn mk(): cstring { return "abc"; }|fn zz(): i64 { return un(mk()) + sizeof(cstring) - 8; }
a number returned~fn mk(p): cstring { if (p == 0) { return 0; } return id(p); }|fn id(p): cstring { return id2(p); }|fn id2(p) { return p; }|fn zz(): i64 { return un(mk("abc")); }
a load returned~fn mk(p): cstring { return load64(p); }|fn zz(): i64 { var w = "abc"; return un(mk(&w)); }
a variable returned~fn mk(p): cstring { var r = "abc"; if (p == 9) { r = p; } return r; }|fn zz(): i64 { return un(mk(1)); }
a parameter returned~fn mk(p): cstring { return p; }|fn zz(): i64 { return un(mk("abc")); }
a global returned~var zw = "abc";|fn mk(): cstring { return zw; }|fn zz(): i64 { return un(mk()); }
a payload made~enum ZE: union { V(cstring); N(); }|fn zz(): i64 { var e: ZE = V("abc"); match (e) { V(q) => { return un(q); } N() => { return 1; } } return 0; }
EOF
cat > "$T/structs" <<'EOF'
variable~fn zz(): i64 { var t: Qstring = mq(); var n = 1; return t.b; }
parameter, read below a loop's variable~fn zf(q: Qstring): i64 { var r = 0; for (var q = 1; q < 2; q = q + 1) { r = q; } return q.b; }|fn zz(): i64 { return zf(gq); }
field of a field~struct ZW { q: Qstring; n: i64; }|fn zz(): i64 { var w: ZW; w.q.b = 42; return w.q.b; }
result~fn mk(): Qstring { return mq(); }|fn zz(): i64 { return mk().b; }
result in a variable~fn mk(): Qstring { return mq(); }|fn zz(): i64 { var r = mk(); return r.b; }
method's result~struct ZX { k; }|impl ZX { fn mk(self): Qstring { return mq(); } }|fn zz(): i64 { var x = ZX { 1 }; var r = x.mk(); return r.b; }
generic's result~fn mk<T>(n: T): Qstring { return mq(); }|fn zz(): i64 { return mk<i64>(1).b; }
type argument~fn zz(): i64 { return idz<Qstring>(gq).b; }
type argument in a variable~fn zz(): i64 { var v = idz<Qstring>(gq); return v.b; }
payload~enum ZE: union { V(Qstring); N(); }|fn zz(): i64 { var e: ZE = V(gq); match (e) { V(q) => { return q.b; } N() => { return 1; } } return 0; }
pointer in parentheses~fn zz(): i64 { var p: *Qstring = &gq; return (*p).b; }
offsetof~fn zz(): i64 { return offsetof(Qstring, b) + 34; }
read by the shadow's initializer~fn zf(p: *Qstring): i64 { { var p = p.b; return p; } }|fn zz(): i64 { return zf(&gq); }
EOF
cat > "$T/plain" <<'EOF'
pointer taken~fn zf(p: *Qstring): i64 { return sizeof(Qstring) + 18; }|fn zz(): i64 { return zf(&gq); }
a name alone~fn zz(): i64 { var cstring = 18; return sizeof(Qstring) + cstring; }
sizeof alone~fn zz(): i64 { return sizeof(Qstring) + 18; }
field alone~struct ZW { q: Qstring; n: i64; }|fn zz(): i64 { return sizeof(ZW) + 10; }
result handed on~fn mk(): Qstring { return mq(); }|fn zz(): i64 { var r = mk(); return ld(&r); }
payload no file makes~enum ZE: union { V(Qstring); N(); }|fn zz(): i64 { return sizeof(ZE) + 10; }
EOF
nrow=0
rows() {   # <table> <a line above each file>
    while IFS='~' read -r row text; do
        nrow=$((nrow + 1))
        { echo "$2"; echo "$text" | tr '|' '\n'; } > "$T/mine"
        tree "$row" lib/mine.cyr lib/mine.cyr 42
    done < "$T/$1"
}
prog <<'EOF'
fn main(): i64 { var s = Qstring { 1, 39, 3 }; return s.b + zz(); }
syscall(60, main());
EOF
rows words "$WORD"
rows lits 'fn un(s): i64 { var i = 0; while (load8(s + i) != 0) { i = i + 1; } return i; }'
HELP='var gq = Qstring { 1, 42, 3 };
fn mq(): Qstring { var t = Qstring { 1, 42, 3 }; return t; }
fn idz<T>(x: T): T { return x; }
fn ld(p): i64 { return load64(p + 8); }'
prog <<EOF
$HELP
fn main(): i64 { return zz(); }
syscall(60, main());
EOF
rows structs 'fn zv(q: Qstring): i64 { return 1; }'
# A file that shows neither is what it was: the type is the program's
rows plain ''
# ... and what the program does with a library's payload and result shows it too
prog <<EOF
$HELP
fn main(): i64 { var e: ZP = P(gq); match (e) { P(q) => { return q.b - 1 + mk().a; } O() => { return 1; } } return 0; }
syscall(60, main());
EOF
printf 'enum ZP: union { P(Qstring); O(); }\nfn mk(): Qstring { return mq(); }\nfn zv(q: Qstring): i64 { return 1; }\n' > "$T/mine"
tree "read by the program" lib/mine.cyr lib/mine.cyr 42
[ "$nrow" -ge 57 ] || bad "M: $nrow rows of the tables were read (floor 57)"
# A literal in a list is the struct's: refused in the other name's words
printf 'fn zv(q: Qstring): i64 { return 1; }\nstruct ZW { n; q: Qstring; }\nfn zz(): i64 { var r = ZW { 4, Qstring { 1, 2, 3 } }; return r.n; }\n' > "$T/mine"
for nm in cstring cstrinx; do
    sed "s/Qstring/$nm/g" "$T/mine" > "$T/p/w/lib/mine.cyr"
    printf 'struct %s { a; b; c; }\ninclude "lib/mine.cyr"\nsyscall(60, zz());\n' "$nm" > "$T/m.cyr"
    RC=0; (cd "$T/p/w" && "$T/main.emit" < "$T/m.cyr" > "$T/bin" 2> "$T/bin.err") || RC=$?
    { echo "$RC"; grep '^error' "$T/bin.err" | sed "s/$nm/Qstring/g" || true; } > "$T/said.$nm"
done
if [ "$(head -1 "$T/said.cstring")" -ne 0 ] && cmp -s "$T/said.cstring" "$T/said.cstrinx"; then ok
else bad "M literal in a list: not the other name's words: $(sed -n 2p "$T/said.cstring" | cut -c1-140)"; fi

# ── T ── two files, the library's in a `lib/` of its own
cat > "$T/p/w/lib/wlib.cyr" <<'EOF'
struct W { n: i64; q: cstring; }
fn w_two<A, B>(a: A, b: B): i64 { return a * 10 + b; }
fn w_mk(): i64 { var w = W { w_two<i64, i64>(1, 2), "abc" }; return sizeof(W); }
EOF
cat > "$T/t.cyr" <<'EOF'
struct cstring { a: i64; b: i64; c: i64; }
include "lib/wlib.cyr"
fn m(): i64 { var c = cstring { 1, 2, 3 }; return w_mk() + c.c; }
syscall(60, m());
EOF
for d in $ALL; do
    RC=0; (cd "$T/p/w" && "$T/$d.emit" < "$T/t.cyr" > "$T/bin" 2> "$T/bin.err") || RC=$?
    if [ "$RC" -ne 0 ] || [ ! -s "$T/bin" ]; then bad "T a type list [$d]: rc $RC: $(first "$T/bin.err")"; continue; fi
    ok
    exits "T a type list" "$d" "$T/bin" 19
done
rm -f "$T/p/w/lib/wlib.cyr"

# ── K ──
cat > "$T/k.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
#ifdef NEVER_SET
struct cstring { a; b; c; }
#endif
fn ln(s: cstring): i64 { return strlen(s); }
fn main(): i64 { return ln("abc") + 39; }
syscall(60, main());
EOF
for d in $ALL; do
    comp "$d" "$T/k.cyr" "$T/bin"
    if [ "$RC" -ne 0 ]; then bad "K string [$d]: rc $RC: $(first "$T/bin.err")"; else ok; exits "K string" "$d" "$T/bin" 42; fi
done
sed 's/ln("abc") + 39/ln(5)/' "$T/k.cyr" > "$T/k2.cyr"
comp main "$T/k2.cyr" "$T/bin"
if [ "$RC" -ne 0 ] && grep -q "passing integer literal 5 to 'ln' which expects a cstring" "$T/bin.err"; then ok
else bad "K checks: rc $RC, want the literal refused: $(first "$T/bin.err")"; fi

# ── D ── in the tree of M: what a program prints, the type's name in it read as `Qstring`
DLIB="syscalls alloc string str vec fmt fnptr hashmap result io bayan float_text"
for f in $DLIB; do take "lib/$f.cyr"; done
says() {   # <row> <the text>: $T/prog is the program below its includes; $T/mine and $T/type, where there, two files of its tree
    for nm in cstrinx cstring; do
        rm -f "$T/p/w/lib/mine.cyr"
        [ ! -f "$T/mine" ] || sed "s/Qstring/$nm/g" "$T/mine" > "$T/p/w/lib/mine.cyr"
        [ ! -f "$T/type" ] || sed "s/Qstring/$nm/g" "$T/type" | tee "$T/p/w/lib/type.cyr" > "$T/p/w/src/type.cyr"
        { for f in $DLIB; do echo "include \"lib/$f.cyr\""; done
          sed "s/Qstring/$nm/g" "$T/prog"; echo 'syscall(60, main());'; } > "$T/m.cyr"
        for d in main $(drivers sample=yes); do
            RC=0; (cd "$T/p/w" && "$T/$d.emit" < "$T/m.cyr" > "$T/bin" 2> "$T/bin.err") || RC=$?
            if [ "$RC" -ne 0 ]; then bad "D $1 [$d, $nm]: rc $RC: $(first "$T/bin.err")"; continue; fi
            case " $RUN " in *" $d "*) ;; *) ok; continue ;; esac
            rc=0; drv_run "$d" "$T" "$T/bin" > "$T/out" 2> /dev/null || rc=$?
            sed "s/$nm/Qstring/g" "$T/out" > "$T/said"
            if [ "$rc" = 0 ] && [ "$(cat "$T/said")" = "$2" ]; then ok
            else bad "D $1 [$d, $nm]: exit $rc, '$(head -c 90 "$T/said")', want '$2'"; fi
        done
    done
    rm -f "$T/mine" "$T/type"
}
SAY='alloc_init(); var w: W; w.n = 7; var s = str_builder_new();'
PUT='println(str_builder_build(s)); return 0;'
BACK='var t = str_builder_build(s); println(t); var v = W_from_json_str(str_cstr(t)); var o = str_builder_new(); W_to_json(v, o); if (str_eq(str_builder_build(o), t) == 0) { return 2; } return 0;'
cat > "$T/prog" <<EOF
#derive(Serialize)
struct Qstring { a: i64; b: i64; }
#derive(Serialize)
struct W { q: Qstring; n: i64; }
fn main(): i64 { $SAY w.q.a = 1; w.q.b = 42; W_to_json(&w, s); $BACK }
EOF
says "struct" '{"q":{"a":1,"b":42},"n":7}'
cat > "$T/prog" <<EOF
#derive(Serialize)
struct Qstring { b: i64; }
#derive(Serialize)
struct W { n: i64; q: Qstring; }
fn main(): i64 { $SAY w.q.b = 42; W_to_json(&w, s); $BACK }
EOF
says "struct of one word" '{"n":7,"q":{"b":42}}'
cat > "$T/prog" <<EOF
struct Qstring { b: i64; }
fn Qstring_to_json(p, sb): i64 { str_builder_add_cstr(sb, "<"); str_builder_add_int(sb, load64(p)); str_builder_add_cstr(sb, ">"); return 0; }
#derive(Serialize, writer)
struct W { q: Qstring; n: i64; }
fn main(): i64 { $SAY w.q.b = 42; W_to_json(&w, s); $PUT }
EOF
says "a writer of its own" '{"q":<42>,"n":7}'
cat > "$T/prog" <<EOF
#derive(Serialize)
enum Qstring { Aa; Bb = 42; }
#derive(Serialize)
struct W { q: Qstring; n: i64; }
fn main(): i64 { $SAY w.q = Bb; W_to_json(&w, s); $BACK }
EOF
says "enum" '{"q":"Bb","n":7}'
cat > "$T/prog" <<EOF
#derive(Serialize)
struct W { q: Qstring; n: i64; }
#derive(Serialize)
enum Qstring { Aa; Bb = 42; }
fn main(): i64 { $SAY w.q = Bb; W_to_json(&w, s); $BACK }
EOF
says "enum below" '{"q":"Bb","n":7}'
cat > "$T/prog" <<EOF
#derive(Serialize)
struct Qstring { a: i64; b: i64; }
#derive(Serialize)
enum W: union { V(Qstring); N(); }
fn main(): i64 { alloc_init(); var e = Qstring { 1, 42 }; var w: W = V(e); var s = str_builder_new(); W_to_json(&w, s); $PUT }
EOF
says "payload" '{"V":{"a":1,"b":42}}'
cat > "$T/prog" <<EOF
#derive(Debug)
struct Qstring { a: i64; b: i64; }
#derive(Debug)
struct W { q: Qstring; v: Vec<Qstring>; n: i64; }
fn main(): i64 { $SAY w.q.a = 1; w.q.b = 42; w.v = vec_new(); vec_push(w.v, &w); W_debug(&w, s, 0); $PUT }
EOF
says "Debug" 'W { q: Qstring { a: 1, b: 42 }, v: [Qstring { a: 1, b: 42 }], n: 7 }'

# The string where the parser reads the string: the type declared below its use, and in no more than a comment, a longer name
SW='struct W { q: cstring; n: i64; }'
cat > "$T/prog" <<EOF
#derive(Serialize)
$SW
struct Qstring { b: i64; }
fn main(): i64 { $SAY w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "struct below" '{"q":"hi","n":7}'
cat > "$T/prog" <<EOF
#derive(Serialize)
$SW
enum Qstring : union { V(i64); }
fn main(): i64 { $SAY w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "enum of a union below" '{"q":"hi","n":7}'
cat > "$T/prog" <<EOF
# struct cstring { a; }
var text = "struct cstring { b; }";
#derive(Serialize)
$SW
fn main(): i64 { $SAY w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "comment" '{"q":"hi","n":7}'
cat > "$T/prog" <<EOF
struct cstrings { a; }
struct mystruct { cstring: i64; }
#derive(Serialize)
$SW
fn main(): i64 { $SAY w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "longer name" '{"q":"hi","n":7}'
# A library's derived struct keeps the string beside the program's type, and has the type it declares itself
printf '#derive(Serialize)\n%s\n' "$SW" > "$T/mine"
cat > "$T/prog" <<EOF
#derive(Serialize)
struct Qstring { b: i64; }
#derive(Serialize)
struct Z { q: Qstring; n: i64; }
include "lib/mine.cyr"
fn main(): i64 { $SAY var z: Z; z.q.b = 42; z.n = 8; w.q = "hi"; W_to_json(&w, s); Z_to_json(&z, s); $PUT }
EOF
says "library" '{"q":"hi","n":7}{"q":{"b":42},"n":8}'
printf '#derive(Serialize)\n%s\n' "$SW" > "$T/mine"
cat > "$T/prog" <<EOF
struct Qstring { b: i64; c: i64; d: i64; }
include "lib/mine.cyr"
fn main(): i64 { $SAY var q = Qstring { 1, 2, 3 }; w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "library, a struct of three" '{"q":"hi","n":7}'
printf '#derive(Serialize)\n%s\n' "$SW" > "$T/mine"
printf 'struct ZW { q: Qstring; n: i64; }\nfn zb(p: *ZW): i64 { p.n = 5; return offsetof(ZW, n); }\n' > "$T/type"
cat > "$T/prog" <<EOF
struct Qstring { b: i64; c: i64; d: i64; }
include "lib/mine.cyr"
include "lib/type.cyr"
fn main(): i64 { $SAY var z: ZW; w.q = "hi"; w.n = zb(&z); W_to_json(&w, s); $PUT }
EOF
says "library, another file's" '{"q":"hi","n":24}'
printf '#derive(Serialize)\n%s\n' "$SW" > "$T/mine"
printf '#derive(Serialize)\nstruct Qstring { b: i64; }\n' > "$T/type"
cat > "$T/prog" <<EOF
include "src/type.cyr"
include "lib/mine.cyr"
fn main(): i64 { $SAY w.q = "hi"; W_to_json(&w, s); $PUT }
EOF
says "library, the type in a file" '{"q":"hi","n":7}'
printf '#derive(Serialize)\nstruct Qstring { b: i64; }\n#derive(Serialize)\nstruct W { q: Qstring; n: i64; }\nfn setw(w: *W): i64 { w.q.b = 42; return 0; }\n' > "$T/mine"
cat > "$T/prog" <<EOF
include "lib/mine.cyr"
fn main(): i64 { $SAY setw(&w); W_to_json(&w, s); $PUT }
EOF
says "library's own" '{"q":{"b":42},"n":7}'

[ "$pass" -ge 700 ] || bad "only $pass checks ran, want 700 or more"
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail red, $pass green"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS part(s) named above could not run; $pass checks green"; exit 77; fi
echo "PASS: $G — a program's own struct cstring is its struct in every place, and a library's cstring the string ($pass checks)"
