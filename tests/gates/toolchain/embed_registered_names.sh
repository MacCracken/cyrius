#!/bin/sh
# tests/gates/toolchain/embed_registered_names.sh — 6.7.22
#
# AN [embed] NAME COLLIDES WITH THE NAME THE COMPILER REGISTERS (the user's decision f4, 2026-12-18). The check read the
# project's own files by the name each line spells. Below `mod net;` the compiler registers `fn blob` as `net_blob`, so the
# key `blob` was refused, which collides with nothing, and `net_blob` built: rc 0, a duplicate-fn warning, and the source's fn
# in place of the accessor. The fns the compiler makes of a declaration were not read at all.
#
#   A   below a `mod`: the filed program with each key (A1, A2, verbatim); NAME_len (A3, A4); a fn above the `mod` and one
#       below a second (A5 - A7); a variable and a const, which take it too (A8, A9, A27, A28; 6.7.23, the user's D10 and D11); after the first statement, which ends the
#       `mod` (A10, A11), all but a later `var` of the module's own global (A32 - A34; 6.7.23); in another file of src/, a [build] module, lib/ and a stdlib leaf (A12 - A17); a const and a type,
#       refused as before (A18, A19, A29 - A31); in a .tcyr's [test.embed] (A20, A21); the bare name a `use m.f;` binds, which the
#       accessor took the place of with no message (A22 - A25), and a stdlib leaf's (A26)
#   B   the names the compiler makes: a method's, with `self` and without (B1, B2), its NAME_len (B3); a trait's method by
#       both names (B4, B5); a default body's, the trait in the same file, another one and a stdlib leaf (B6 - B10); a
#       #derive's accessors and codec, below a `mod` too (B11 - B15); a stdlib leaf's (B16); the project's own fold's are
#       free (B17); names of those forms that nothing makes are free (B18 - B21)
#   C   a stdlib leaf's consts and types (6.7.23, the user's D16, 2026-12-19): the filed key (C1, verbatim), NAME_len (C2), a
#       struct, a union and an enum by name (C3 - C5), none of them included by the program; the same with the leaf in [deps],
#       which was refused already (C6 - C10); below a leaf's `mod` (C11 - C14); in a family directory (C15); the project's own
#       fold's are free (C16, C17); in [test.embed] (C18); a name of both kinds (C19) and an enum member (C20) say what is replaced
#   A built row runs, and its program reads the embed (5 bytes) and the fn beside it. A refusal is one error line that names
#   the key, the registered name and the file, and leaves no binary; a const's or a type's says the name would mean two
#   things, every other that one would replace the other.
#
# mutant: bare_name cbt/commands/distlib/snapshot.cyr _distlib_reg_index "var sym = _src_sym(w);" => "var sym = str_new(fb + w.at, w.n);" -> "A1 "
# mutant: alias_unread cbt/commands/distlib/snapshot.cyr _distlib_reg_index "if (_src_ids_add(made, fb + load64(u), load64(u + 8)) != 0) { return 0; }" => "" -> "A22 "
# mutant: later_var_bare cbt/srcscan.cyr _src_sym "if (m != 0) { return _src_mod_join(w, m, w.buf + w.at, w.n); }" => "" -> "A32 "
# mutant: later_var_any_mod cbt/srcscan.cyr _src_mod_owner " && memeq(w.buf + load64(o + 8), w.buf + load64(m + 8), n) == 1" => "" -> "A34 "
# mutant: types_unread cbt/commands/distlib/embed.cyr _embed_owner_file "_emb_traits, _emb_impls, o.types);" => "_emb_traits, _emb_impls, _src_ids_new(0));" -> "A18 "
# mutant: types_replaced cbt/commands/distlib/embed.cyr _embed_owner_file "_emb_traits, _emb_impls, o.types);" => "_emb_traits, _emb_impls, o.set);" -> "A18 "
# mutant: leaf_types_unread cbt/commands/distlib/embed.cyr _embed_collisions "var ltype = vec_get(_dl_snap_type, i);" => "var ltype = _src_ids_new(0);" -> "C1 "
# mutant: type_len_unread cbt/commands/distlib/embed.cyr _embed_owner_check "if (_src_ids_has(types, ln, nl + 4) == 1) {" => "if (0 == 1) {" -> "C2 "
# mutant: type_wording cbt/commands/distlib/embed.cyr _embed_owner_check "_embed_owner_refuse(e, nm, where, 1)" => "_embed_owner_refuse(e, nm, where, 0)" -> "C3 "
# mutant: own_fold_read cbt/commands/distlib/embed.cyr _embed_collisions "if (own != 0 && streq(lname, own) == 1) { continue; }" => "" -> "C16 "
# mutant: made_unread cbt/commands/distlib/snapshot.cyr _distlib_reg_has "return _src_ids_has(made, nm, n);" => "return 0;" -> "B1 "
# mutant: len_unread cbt/commands/distlib/embed.cyr _embed_owner_check "if (_distlib_reg_has(set, made, ln, nl + 4) == 1) {" => "if (0 == 1) {" -> "B3 "
# mutant: qualified_unread cbt/commands/distlib/snapshot.cyr _distlib_made_method "if (str_len(tr) > 0) {" => "if (0 == 1) {" -> "B5 "
# mutant: defaults_unread cbt/commands/distlib/embed.cyr _embed_collisions "    _distlib_reg_defaults(_emb_impls, _emb_traits);\n" => "" -> "B6 "
# mutant: leaf_trait_unread cbt/commands/distlib/embed.cyr _embed_collisions "if (root != 0) { _distlib_reg_defaults(_emb_impls, _dl_snap_trait); }" => "" -> "B10 "
# mutant: leaf_made_unread cbt/commands/distlib/embed.cyr _embed_collisions "var lmade = vec_get(_dl_snap_made, i);" => "var lmade = lset;" -> "B16 "
# mutant: trait_unmatched cbt/commands/distlib/snapshot.cyr _distlib_reg_defaults "if (str_eq(load64(t), load64(m)) == 0) { continue; }" => "" -> "B20 "
set -u
G=embed_registered_names
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
H="$T/home"; P="$T/p"
mkdir -p "$H/bin" "$H/lib"
if ! timeout 120 "$CC" < cbt/cyrius.cyr > "$H/bin/cyrius" 2> "$T/cli.err" || [ ! -s "$H/bin/cyrius" ]; then
    echo "FAIL: $G: cbt/cyrius.cyr did not build"; grep -a error "$T/cli.err" | head -3; exit 1
fi
cp "$CC" "$H/bin/cycc"; chmod +x "$H/bin/cyrius" "$H/bin/cycc"
# The stdlib: its leaves (`syscalls` is how `cyrius deps` knows the directory is one).
printf 'mod lf;\nfn do_it(): i64 { return 1; }\n' > "$H/lib/leafmod.cyr"
printf 'struct Lq { x; }\nimpl Lq { fn mk(): i64 { return 2; } }\n' > "$H/lib/leafmade.cyr"
printf 'mod lu;\nfn lal(): i64 { return 4; }\nuse lu.lal;\n' > "$H/lib/leafuse.cyr"
printf 'trait Lt { fn ld(self): i64 { return 3; } }\n' > "$H/lib/leaftrait.cyr"
printf 'const LEAFK = 5;\nconst LKN_len = 6;\nstruct LeafT { x; }\nunion LeafU { a; b; }\nenum LeafE { LEA = 4; }\n' > "$H/lib/leafk.cyr"
printf 'mod lm;\nconst MK = 5;\nstruct MT { x; }\n' > "$H/lib/leafmodk.cyr"
printf 'struct Lb { x; }\nfn Lb_len(): i64 { return 8; }\n' > "$H/lib/leafboth.cyr"
mkdir -p "$H/lib/leaffam"; printf 'fn fam1(): i64 { return 1; }\n' > "$H/lib/leaffam/a.cyr"; printf 'const FAMK = 5;\n' > "$H/lib/leaffam/b.cyr"
printf 'fn sysl(): i64 { return 0; }\n' > "$H/lib/syscalls.cyr"

fresh() { rm -rf "$P"; mkdir -p "$P/src" "$P/lib" "$P/mods" "$P/tests"; printf 'hello' > "$P/b.txt"; PKG=emb; BM=""; }
file() { printf '%b' "$2" > "$P/$1"; }      # <path> <source>
manifest() {   # <table> <key>; nothing built is left
    rm -rf "$P/build"
    printf '[package]\nname = "%s"\nversion = "0.1.0"\n[build]\nentry = "src/main.cyr"\noutput = "build/emb"\n%s[%s]\n%s = "b.txt"\n' "$PKG" "$BM" "$1" "$2" > "$P/cyrius.cyml"
}
cli() { rc=0; ( cd "$P" && env -u CYRIUS_DCE -u CYRIUS_DEFINES HOME="$H" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 timeout 60 "$H/bin/cyrius" "$@" ) > "$T/o" 2>&1 || rc=$?; }
said() { grep -aE 'error|warning' "$T/o" | head -3 | cut -c1-200 | tr '\n' '|'; }
# builds <row> <key> <exit> <what>: no diagnostic, and the program's exit status.
builds() {
    manifest embed "$2"; cli build
    if [ "$rc" -ne 0 ] || [ ! -x "$P/build/emb" ] || grep -qaE 'error|warning' "$T/o"; then bad "$1 [$2]: $4: rc $rc $(said)"; return; fi
    x=0; timeout 10 "$P/build/emb" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" -eq "$3" ]; then ok "$1 [$2]: $4"; else bad "$1 [$2]: $4: exit $x, want $3"; fi
}
# named <row> <table> <key> <registered name> <owner> <what>: the last command's one error, and why it says the name is taken.
REPLACED='() would silently replace it or be replaced by it (the last definition wins) — in this build'
TWICE='() the name would mean two things — in this build'
WHY=$REPLACED
named() {
    n=$(grep -acE 'error:|warning:' "$T/o" || true)
    if [ "$rc" -ne 0 ] && [ "$n" -eq 1 ] && grep -qaF "error: cyrius.cyml [$2] $3: $4 is already declared by $5" "$T/o" && grep -qaF "the generated $4$WHY" "$T/o" && [ ! -e "$P/build/emb" ]; then ok "$1 [$3]: $6"
    else bad "$1 [$3]: $6: rc $rc, $n line(s): $(grep -aE 'error|warning' "$T/o" | head -3 | tr '\n' '|')"; fi
}
refused() { manifest embed "$2"; cli build; named "$1" embed "$2" "$3" "$4" "$5"; }
# twice ...: the same of a const or a type, which the accessor replaces nothing of.
twice() { WHY=$TWICE; refused "$@"; WHY=$REPLACED; }

echo "A. below a mod, a fn's name carries the prefix"
fresh
file src/main.cyr 'mod net;\nfn blob(): i64 { return 7; }\nsyscall(60, net_blob());\n'
builds A1 blob 7 "the fn is net_blob: the key is free"
refused A2 net_blob net_blob src/main.cyr "its registered name is taken"
# in another file: inside the module's own, b_len() is the module's (6.7.23, the user's D9)
file src/two.cyr 'mod net;\nfn b_len(): i64 { return 7; }\n'; file src/main.cyr 'include "src/two.cyr"\nsyscall(60, net_b_len() * 10 + b_len());\n'
builds A3 b 75 "the key's NAME_len is free, and both answer"
refused A4 net_b net_b_len src/two.cyr "... and by its registered name taken"
rm -f "$P/src/two.cyr"
file src/main.cyr 'fn pre(): i64 { return 1; }\nmod net;\nfn blob(): i64 { return 2; }\nmod us;\nfn blob(): i64 { return 4; }\nsyscall(60, pre() + net_blob() + us_blob());\n'
refused A5 pre pre src/main.cyr "a fn above the mod has its own name"
refused A6 us_blob us_blob src/main.cyr "a second mod's prefix"
builds A7 net_pre 7 "a fn above the mod takes no prefix"
file src/main.cyr 'mod net;\nvar q = 3;\nfn f(): i64 { return q; }\nsyscall(60, net_f() + net_q_len());\n'
refused A8 net_q net_q src/main.cyr "a variable's registered name is taken"
file src/main.cyr 'mod net;\nvar q = 3;\nfn f(): i64 { return q; }\nsyscall(60, net_f() + q_len());\n'
builds A9 q 8 "... and its bare name is free"
file src/main.cyr 'mod net;\nconst KQ = 3;\nfn f(): i64 { return KQ; }\nsyscall(60, net_f() + KQ_len());\n'
twice A27 net_KQ net_KQ src/main.cyr "a const's registered name is taken"
builds A28 KQ 8 "... and its bare name is free"
file src/main.cyr 'mod net;\nvar q = 3;\nfn f(): i64 { return q; }\nsyscall(1, 1, "", 0);\nvar q = 5;\nsyscall(60, net_f() + q_len());\n'
builds A32 q 8 "a later var of the module's global is net_q again: the bare name is free"
file src/main.cyr 'mod tel;\nvar q = 3;\nmod net;\nvar z = 1;\nsyscall(1, 1, "", 0);\nvar q = 5;\nvar y = 2;\nsyscall(60, tel_q + q + y);\n'
refused A33 y y src/main.cyr "any other later var has its own name"
refused A34 q q src/main.cyr "... and one of another module's global"
file src/main.cyr 'mod net;\nfn a(): i64 { return 2; }\nsyscall(1, 1, "", 0);\nfn blob(): i64 { return 7; }\nsyscall(60, net_a() + blob());\n'
refused A10 blob blob src/main.cyr "below the first statement the mod is over"
file src/main.cyr 'mod net;\nfn a(): i64 { return 2; }\nsyscall(1, 1, "", 0);\nfn blob(): i64 { return 7; }\nsyscall(60, net_a() + blob() + net_blob_len());\n'
builds A11 net_blob 14 "... so the prefixed name is free"
fresh
MN='mod net;\nfn blob(): i64 { return 7; }\n'
file src/two.cyr "$MN"; file src/main.cyr 'include "src/two.cyr"\nsyscall(60, net_blob() * 10 + blob_len());\n'
refused A12 net_blob net_blob src/two.cyr "in another file of src/"
builds A13 blob 75 "... its bare name is free"
fresh
BM='modules = ["mods/m.cyr"]\n'; BM=$(printf "$BM"); BM="$BM
"
file mods/m.cyr "$MN"; file src/main.cyr 'syscall(60, net_blob());\n'
refused A14 net_blob net_blob mods/m.cyr "in a [build] module"
fresh
file lib/dep.cyr "$MN"; file src/main.cyr 'syscall(60, 0);\n'
refused A15 net_blob net_blob lib/dep.cyr "in lib/"
refused A16 lf_do_it lf_do_it "the stdlib leaf leafmod" "in a stdlib leaf"
file src/main.cyr 'syscall(60, do_it_len());\n'
builds A17 do_it 5 "... its bare name is free"
file src/main.cyr 'const KN = 4;\nstruct Tn { x; }\nconst KM_len = 4;\nunion Un { a; b; }\nenum En { EA = 1; }\nsyscall(60, KN);\n'
twice A18 KN KN src/main.cyr "a const, as before"
twice A19 Tn Tn src/main.cyr "a struct, as before"
twice A29 KM KM_len src/main.cyr "a const the key's NAME_len is, as before"
twice A30 Un Un src/main.cyr "a union, as before"
twice A31 En En src/main.cyr "an enum's name, as before"
file src/main.cyr 'syscall(60, 0);\n'; file src/two.cyr "$MN"
file tests/t.tcyr 'include "src/two.cyr"\nif (net_blob() * 10 + blob_len() == 75) { syscall(60, 0); }\nsyscall(60, 1);\n'
manifest test.embed net_blob; cli test tests/t.tcyr
named A20 test.embed net_blob net_blob src/two.cyr "[test.embed], by cyrius test"
manifest test.embed blob; cli test tests/t.tcyr
if [ "$rc" -eq 0 ] && ! grep -qaE 'error|warning' "$T/o"; then ok "A21 [blob]: ... its bare name is free"; else bad "A21 [blob]: ... its bare name is free: rc $rc $(said)"; fi

fresh
file src/main.cyr 'mod net;\nfn blob(): i64 { return 7; }\nuse net.blob;\nsyscall(60, blob() * 10 + net_len());\n'
refused A22 blob blob src/main.cyr "a use alias binds the bare name"
builds A25 net 75 "... and not its module's"
file src/main.cyr 'mod net;\nfn b_len(): i64 { return 7; }\nfn c(): i64 { return 2; }\nuse net.c; pub use net . b_len\nsyscall(60, b_len() + c());\n'
refused A23 b b_len src/main.cyr "... the key's NAME_len, the second on its line, with no ;"
refused A24 c c src/main.cyr "... the first on it"
file src/main.cyr 'syscall(60, 0);\n'
refused A26 lal lal "the stdlib leaf leafuse" "a stdlib leaf's use alias"

echo "B. the fns the compiler makes"
fresh
file src/main.cyr 'struct S { x; }\nimpl S { fn mk(): i64 { return 5; } fn m(self): i64 { return self.x; } fn z_len(): i64 { return 6; } }\nsyscall(60, S_mk());\n'
refused B1 S_mk S_mk src/main.cyr "a method with no self (it built, and replaced the accessor)"
refused B2 S_m S_m src/main.cyr "a method"
refused B3 S_z S_z_len src/main.cyr "a method the key's NAME_len is"
TR='trait Tr { fn m(self): i64; fn d(self): i64 { return 4; } }\n'
SI='struct S { x; }\nimpl Tr for S { fn m(self): i64 { return 5; } }\n'
file src/main.cyr "${TR}${SI}syscall(60, 0);\n"
refused B4 S_m S_m src/main.cyr "a trait's method"
refused B5 S_Tr_m S_Tr_m src/main.cyr "... by its qualified name"
refused B6 S_d S_d src/main.cyr "a default body"
refused B7 S_Tr_d S_Tr_d src/main.cyr "... by its qualified name"
file src/aaa.cyr "$SI"; file src/zzz.cyr "$TR"; file src/main.cyr 'include "src/zzz.cyr"\ninclude "src/aaa.cyr"\nsyscall(60, 0);\n'
refused B8 S_d S_d src/aaa.cyr "a default body, the trait in another file"
refused B9 S_Tr_d S_Tr_d src/aaa.cyr "... by its qualified name"
fresh
file src/main.cyr 'struct S { x; }\nimpl Lt for S { }\nsyscall(60, 0);\n'
refused B10 S_ld S_ld src/main.cyr "a default body, the trait in a stdlib leaf"
file src/main.cyr '#derive(accessors)\nstruct S { x; }\nmod net;\n#derive(accessors)\nstruct W { y; }\nvar w = W { 2 };\nsyscall(60, net_W_y(&w) * 10 + W_y_len());\n'
refused B11 S_x S_x src/main.cyr "a #derive(accessors) getter"
refused B12 S_set_x S_set_x src/main.cyr "... and setter"
refused B13 net_W_y net_W_y src/main.cyr "... below a mod"
builds B14 W_y 25 "... where the bare name is free"
file src/main.cyr '#derive(Serialize)\nenum E { EA = 1; }\nsyscall(60, 0);\n'
refused B15 E_to_json E_to_json src/main.cyr "a #derive(Serialize) codec"
SBV='fn str_builder_add_cstr(sb, s): i64 { return 0; }\nfn str_builder_add_cstr_a(a, sb, s): i64 { return 0; }\n'
file src/main.cyr "${SBV}"'#derive(Serialize, writer)\nenum E { EA = 1; }\nsyscall(60, E_from_json_str_len());\n'
refused B22 E_to_json E_to_json src/main.cyr "a #derive(Serialize, writer)'s writer"
builds B23 E_from_json_str 5 "... the reader it does not write is free"
file src/main.cyr '#derive(Serialize, validate = chk)\nstruct S { x; }\nfn chk(p): i64 { return 0; }\nsyscall(60, 0);\n'
refused B24 S_try_from_json_str S_try_from_json_str src/main.cyr "a checked type's third reader"
file src/main.cyr "${SBV}"'#derive(Serialize, writer)\nenum E: union { EA(i64); }\nfn str_builder_add_int(sb, n): i64 { return 0; }\nfn str_builder_add_int_a(a, sb, n): i64 { return 0; }\nsyscall(60, E_from_json_str_len());\n'
refused B25 E_to_json_a E_to_json_a src/main.cyr "an inline enum's codec"
refused B26 EA EA src/main.cyr "... and its constructor"
builds B27 E_from_json_str 5 "... the reader it does not write is free"
file src/main.cyr "${SBV}"'fn str_builder_add_int(sb, n): i64 { return 0; }\nfn str_builder_add_int_a(a, sb, n): i64 { return 0; }\nfn alloc(n) { return 0; }\nfn memset(a, b, n) { return 0; }\nfn memeq(a, b, n) { return 0; }\nfn str_cstr_from_buf(p, n) { return 0; }\n#derive(Serialize, strict)\nstruct S { x; }\nsyscall(60, S_from_json_len());\n'
refused B29 S_from_json_why S_from_json_why src/main.cyr "a strict type's second reader"
builds B30 S_from_json 5 "... the pairs form that it does not have is free"
file src/main.cyr '#derive(Debug)\nstruct S { x; }\nsyscall(60, 0);\n'
refused B28 S_debug S_debug src/main.cyr "a #derive(Debug) fn"
file src/main.cyr 'syscall(60, 0);\n'
refused B16 Lq_mk Lq_mk "the stdlib leaf leafmade" "a stdlib leaf's method"
PKG=leafmade
file src/main.cyr 'syscall(60, Lq_mk_len());\n'
builds B17 Lq_mk 5 "... free when the leaf is the project's own fold"
PKG=emb
file src/main.cyr "${TR}trait Un { fn u(self): i64 { return 1; } }\n${SI}var s = S { 1 };\nsyscall(60, s.m() * 10 + s.d());\n"
builds B18 S_no 54 "a name of a method's form that nothing makes"
builds B19 Tr_d 54 "a trait's own name makes no fn"
builds B20 S_u 54 "a trait the type does not implement"
builds B21 S_Un_u 54 "... by its qualified name"

echo "C. a stdlib leaf's consts and types, included by the program or not"
fresh
file src/main.cyr 'syscall(60, 0);\n'
LK="the stdlib leaf leafk ("
twice C1 LEAFK LEAFK "$LK" "a const (the filed key)"
twice C2 LKN LKN_len "$LK" "a const the key's NAME_len is"
twice C3 LeafT LeafT "$LK" "a struct"
twice C4 LeafU LeafU "$LK" "a union"
twice C5 LeafE LeafE "$LK" "an enum's name"
BM='[deps]
stdlib = ["leafk"]
'
twice C6 LEAFK LEAFK "$LK" "... the leaf in [deps]: a const"
twice C7 LKN LKN_len "$LK" "... a const the key's NAME_len is"
twice C8 LeafT LeafT "$LK" "... a struct"
twice C9 LeafU LeafU "$LK" "... a union"
twice C10 LeafE LeafE "$LK" "... an enum's name"
if [ -s "$P/lib/leafk.cyr" ]; then :; else bad "C6 - C10: [deps] did not copy the leaf into lib/: those rows tested C1 - C5 again"; fi
fresh
file src/main.cyr 'syscall(60, 0);\n'
twice C11 lm_MK lm_MK "the stdlib leaf leafmodk (" "below a leaf's mod a const has the prefix"
twice C13 MT MT "the stdlib leaf leafmodk (" "... and a type has none"
twice C15 FAMK FAMK "the stdlib leaf leaffam (" "a const of a family directory"
refused C19 Lb Lb_len "the stdlib leaf leafboth (" "a struct whose NAME_len is a fn: the fn is what is replaced"
refused C20 LEA LEA "$LK" "an enum member is a value: replaced, as before"
file src/main.cyr 'syscall(60, MK_len());\n'
builds C12 MK 5 "... its bare name is free"
file src/main.cyr 'syscall(60, lm_MT_len());\n'
builds C14 lm_MT 5 "... so the prefixed name is free"
PKG=leafk
file src/main.cyr 'syscall(60, LEAFK_len());\n'
builds C16 LEAFK 5 "the project's own fold's const is free"
file src/main.cyr 'syscall(60, LeafT_len());\n'
builds C17 LeafT 5 "... and its struct"
PKG=emb
file src/main.cyr 'syscall(60, 0);\n'; file tests/t.tcyr 'syscall(60, 0);\n'
manifest test.embed LEAFK; cli test tests/t.tcyr
WHY=$TWICE; named C18 test.embed LEAFK LEAFK "$LK" "[test.embed], by cyrius test"; WHY=$REPLACED

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
[ "$GATE_ROWS" -eq 84 ] || { echo "FAIL: $G: $GATE_ROWS rows ran, want 84"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: an [embed] NAME is compared with the names the compiler registers"
