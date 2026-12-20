#!/bin/sh
# Gate: what a `mod NAME;` covers, read from inside its file and from outside (6.7.23, the user's D9, D10, D11, 2026-12-19).
#
# THE DEFECT (docs/development/issues/archived/2026-11-11-mod-scope-runs-past-the-included-file.md, ushma). Below `mod us;` a fn was
# `us_f` even to its own file: a short call was an undefined function, or ran another file's plain `f` with no message. A
# global and a const took no prefix: two libraries' `var cnt` were one variable, two `const K` a refused build.
#
# ROWS (each program's exit status, or its refusal's line)
#   F  a short call runs the file's own fn: alone, a plain fn of the name above and below the include, recursive, above the
#      definition, `&name` (over another file's global too), a closure, an impl method, a generic, a nested include, after
#      the first statement; `p.g()` finds the file's own `P_g`; a parameter and a local shadow; a fn, a method, a trait
#      default, a closure that forwards a pair through a name of its file, called from a file above
#   G  a global: two libraries' are two, the full name outside, the short one gone outside, read above the `mod` line, a
#      zone initialiser, a superseded one, an array, a struct, a destructure, a later `var` of the name, a fn's static
#   K  a const the same: two libraries' and the program's; an array size, a case label, a default read in their own file
#   E  an enum member keeps its plain name (agent default a14): one file's enum and global of a name are warned about or
#      refused as with no `mod`, the last one wins; another file's enum is no conflict
#   U  `use us.NAME;` binds a global and a const, read and written; a plain one of the name comes first
#   P  of two files' private `const fn f`, a const context takes the one of the file it is written in (met here)
#   I  the image is the one the program has with no `mod`: a #derive's accessor is inlined (met here), a fn's static
#   M  a message names what the programmer wrote: private, deprecated, undefined, arity, duplicates
# The same shapes on every target: tests/tcyr/crossos/mod_covers_its_names.tcyr.
#
# mutant: pair_body_at_cursor src/frontend/parse/pair_scan.cyr _pair_body_walk "_mod_rti = k;" => "" -> "F an impl method forwards a pair"
# mutant: pair_body_once src/frontend/parse/pair_scan.cyr _pair_body_walk "    while (k < n) {\n        _mod_rti = k;" => "    _mod_rti = k;\n    while (k < n) {" -> "F a body's included statement"
# mutant: mixed_body_at_cursor src/frontend/parse/pair_check.cyr _warn_mixed_walk "_mod_rti = k;" => "" -> "F a trait default forwards a pair"
# mutant: closure_body_at_cursor src/frontend/parse/pair_check.cyr _warn_closure_walk "_mod_rti = j;" => "" -> "F a closure forwards a pair"
# mutant: own_fn_last src/frontend/parse/fn/table.cyr FINDFN "if (_mod_on == 1) { if (noff < _mod_lx) { noff = _mod_fname(S, noff); } }" => "" -> "F a plain fn above"
# mutant: own_value_last src/frontend/parse/fn/def.cyr _mod_vres "if (w == 1) { r = _mod_own(S, _mod_vm, noff, ti); }" => "" -> "K two libraries and the program"
# mutant: no_other_module src/frontend/parse/fn/def.cyr _mod_vres "if (w == 1) { r = _mod_other(S, _mod_vm, noff, ti); }" => "" -> "G read above the mod line"
# mutant: use_binds_fns_only src/frontend/parse/fn/def.cyr _mod_vres "if (_findvar_raw(S, r) >= 0) { return r; }" => "" -> "U a global"
# mutant: amp_global_first src/frontend/parse/fn/def.cyr _mod_fn_first "    return 1;" => "    return 0;" -> "F its address, over another file"
# mutant: global_unprefixed src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "var rn = _mod_dname(S, noff);" => "var rn = noff;" -> "G two libraries"
# mutant: const_unprefixed src/frontend/parse/fn/const_eval.cyr _cst_record "name = _mod_dname_at(S, name, p + 1);" => "" -> "K two libraries and the program"
# mutant: const_read_at_cursor src/frontend/parse/fn/const_eval.cyr _cst_find_at "_mod_rti = ti;" => "" -> "K a const of a const"
# mutant: supersede_by_spelling src/frontend/parse/decl/gvar.cyr _gv_supersede "if (_mod_on == 1) {" => "if (0 == 1) {" -> "G a superseded initialiser"
# mutant: late_var_unprefixed src/frontend/parse/decl/var.cyr PARSE_VAR "S64(_varn_base + vcnt * 8, _mod_dname(S, noff));" => "S64(_varn_base + vcnt * 8, noff);" -> "G a later var"
# mutant: const_fn_at_cursor src/frontend/parse/fn/table.cyr _findfn_scoped "_mod_ref_ti(S)" => "GTI(S)" -> "P two files' private const fns"
# mutant: use_takes_definition src/frontend/parse/fn/table.cyr FINDFN "if (_ffn_def == 1) { uc = 0; }" => "" -> "U a plain fn of the name"
# mutant: enum_pair_unsaid src/frontend/parse/fn/def.cyr _mod_enum_chk "if (has == 0) { CHK_ENUM_SHADOW(S, noff); } else { CHKDUPVAL(S, noff, lit); }" => "" -> "E a global over an enum of its file"
# mutant: pair_scan_at_cursor src/frontend/parse/fn/def.cyr _findfn_at "_mod_rti = ti;" => "" -> "P two files' private const fns"
# mutant: enum_chk_repeats src/frontend/parse/fn/def.cyr _mod_enum_chk "if (_findvar_raw(S, rn) >= 0) { return 0; }" => "" -> "E two globals over an enum"
# mutant: accessor_by_registered src/frontend/parse/fn/def.cyr _fn_attrs "_pp_inl_has(S + 0xEC00000 + _mod_def_wname(S, noff))" => "_pp_inl_has(S + 0xEC00000 + noff)" -> "I a derived accessor"
# mutant: dup_by_registered src/frontend/parse/fn/def.cyr _fn_dup_prname "noff = _mod_def_wname(S, noff);" => "" -> "M a duplicate fn is named as written"
# mutant: method_stripped src/frontend/parse/fn/def.cyr _mod_def_wname " || _impl_tnoff != 0" => "" -> "M a duplicate method goes by its type"
# mutant: regalloc_by_registered src/frontend/parse/fn/def.cyr _fn_attrs "_fn_def_prname(S, _mod_def_wname(S, noff));" => "_fn_def_prname(S, noff);" -> "M a skipped"
# mutant: dup_files_short src/frontend/parse/fn/def.cyr _fn_dup_prname "if (_fm_same_fid(S, fid, FM_FILEID(S, GTLINE(S, ti)) + 1) == 1) {" => "if (1 == 1) {" -> "M two files' one fn"
# mutant: static_unprefixed src/frontend/parse/decl/array.cyr PARSE_ARRAY "S64(_varn_base + vcnt * 8, _mod_dname(S, noff));" => "S64(_varn_base + vcnt * 8, noff);" -> "I a static array"
# mutant: late_fn_loses src/frontend/parse/fn/def.cyr _fn_def_slot "if (_mod_on == 1) { if (noff < _mod_lx) { _mod_ent_plain(S, _mod_fm, noff); } }" => "" -> "F a later fn of the name"
# mutant: enum_after_loses src/frontend/parse/fn/def.cyr _mod_enum_prior "if (gi >= 0) { _mod_ent_plain(S, _mod_vm, noff); }" => "" -> "E an enum over a global of its file"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: mod_covers_its_names: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: mod_covers_its_names: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mod_covers_its_names: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$ROOT/tests/gates/gate.inc"

compile() { printf "$1" > "$T/m.cyr"; rc=0; ( cd "$T" && "$CC" < m.cyr > m.bin 2> m.err ) || rc=$?; }
said() { grep -E 'undefined|error|warning' "$T/m.err" | head -2 | tr '\n' '|'; }
# runs <row> <want exit> <printf-fmt of the entry>: compiles with no message at all
runs() {
    compile "$3"
    if [ "$rc" != 0 ] || [ ! -s "$T/m.bin" ]; then bad "$1: does not compile (rc $rc): $(said)"; return; fi
    if [ -s "$T/m.err" ] && grep -qE 'error|warning' "$T/m.err"; then bad "$1: $(said)"; return; fi
    chmod +x "$T/m.bin"; got=0; timeout 10 "$T/m.bin" || got=$?
    if [ "$got" = "$2" ]; then ok "$1"; else bad "$1: exit $got, want $2"; fi
}
# says <row> <want rc> <want exit or -> <text of its first message> <printf-fmt> [messages, default 1]
says() {
    compile "$5"; n=$(grep -cE '^(error|warning):' "$T/m.err"); got=-; wn=${6:-1}
    if [ "$rc" = 0 ]; then chmod +x "$T/m.bin"; got=0; timeout 10 "$T/m.bin" || got=$?; fi
    if [ "$rc" = "$2" ] && [ "$got" = "$3" ] && [ "$n" = "$wn" ] && grep -E '^(error|warning):' "$T/m.err" | head -1 | grep -qF "$4"; then ok "$1"
    else bad "$1: rc $rc exit $got, $n message(s), want rc $2 exit $3, $wn, the first: $4: $(said)"; fi
}

f() { printf "$2" > "$T/$1"; }
f fns.cyr 'mod us;\nfn go(): i64 { return helper(); }\nfn helper(): i64 { return 7; }\nfn rec(n): i64 { if (n == 0) { return 3; } return rec(n - 1); }\nfn addr(): i64 { var p = &helper; return callptr(p); }\nfn clo(): i64 { var g = |x| helper() + x; return callptr(g, 1); }\nstruct Q { a; }\nimpl Q { fn m(self): i64 { return helper() + self.a; } }\nfn meth(): i64 { var q = Q { 2 }; return q.m(); }\nfn id<T>(x: T): T { return x; }\nfn gen(): i64 { return id(5) + id<i32>(4); }\n'
f plain.cyr 'fn helper(): i64 { return 1; }\n'
f nest.cyr 'mod us;\nfn helper(): i64 { return 7; }\ninclude "plain.cyr"\nfn go(): i64 { return helper(); }\n'
f cnt.cyr 'mod us;\nvar cnt = 1;\nfn bump(): i64 { cnt = cnt + 1; return cnt; }\nfn sh(cnt): i64 { return cnt; }\nfn loc(): i64 { var cnt = 8; return cnt; }\n'
f them.cyr 'mod them;\nvar cnt = 1;\nfn get(): i64 { return cnt; }\n'
f ku.cyr 'mod us;\nconst K = 7;\nconst K2 = K * 2;\nvar a: i64[K];\nfn k(): i64 { return K; }\nfn k2(): i64 { return K2; }\nfn lab(x): i64 { switch (x) { case K: return 1; default: return 2; } return 3; }\nfn dfl(x = K): i64 { return x; }\n#assert K == 7\nfn siz(): i64 { a[K - 1] = 7; return a[6]; }\n'
f kt.cyr 'mod them;\nconst K = 9;\nfn k(): i64 { return K; }\n'

runs "F a short call" 7 'include "fns.cyr"\nsyscall(60, us_go());\n'
runs "F a plain fn above" 71 'fn helper(): i64 { return 1; }\ninclude "fns.cyr"\nsyscall(60, us_go() * 10 + helper());\n'
runs "F a plain fn below" 71 'include "fns.cyr"\nfn helper(): i64 { return 1; }\nsyscall(60, us_go() * 10 + helper());\n'
runs "F a recursive one" 3 'include "plain.cyr"\ninclude "fns.cyr"\nsyscall(60, us_rec(4));\n'
runs "F its address" 7 'include "plain.cyr"\ninclude "fns.cyr"\nsyscall(60, us_addr());\n'
runs "F its address, over another file's global" 7 'var helper = 4;\ninclude "fns.cyr"\nsyscall(60, us_addr());\n'
runs "F in a closure" 8 'include "plain.cyr"\ninclude "fns.cyr"\nsyscall(60, us_clo());\n'
runs "F in an impl method" 9 'include "plain.cyr"\ninclude "fns.cyr"\nsyscall(60, us_meth());\n'
runs "F a generic" 9 'fn id(x): i64 { return 100; }\ninclude "fns.cyr"\nsyscall(60, us_gen());\n'
runs "F below a nested include" 7 'include "nest.cyr"\nsyscall(60, us_go());\n'
runs "F after the first statement" 7 'mod app;\nfn helper(): i64 { return 7; }\ninclude "plain.cyr"\nsyscall(1, 1, "", 0);\nsyscall(60, helper());\n'
runs "F a later fn of the name, below the first statement" 21 'mod app;\nfn x(): i64 { return 1; }\nsyscall(1, 1, "", 0);\nfn x(): i64 { return 2; }\nsyscall(60, x() * 10 + app_x());\n'
runs "F p.g() finds the file's own P_g" 6 'mod app;\nstruct P { x; }\nfn P_g(p: P): i64 { return p.x; }\nfn t(): i64 { var p = P { 6 }; return p.g(); }\nsyscall(60, app_t());\n'
f pair.cyr 'struct Z { a; }\nfn z2(): (i64, i64) { return (1, 2); }\nfn z1(): i64 { var a, b = z2(); return a; }\n'
runs "F a pair forwarded by a fn declared below" 43 'include "pair.cyr"\nfn deep(n) { return (9, 9); }\nmod app;\nfn two(n): (i64, i64) { return (4, n); }\nfn t(): i64 { var a, b = fwd(3); return a * 10 + b; }\nfn fwd(n): (i64, i64) { return deep(n); }\nfn deep(n): (i64, i64) { return two(n); }\nsyscall(60, app_t());\n'
# The pair scans read a body's names in its own file (review, 2026-12-19): each caller stands ABOVE the include, and its `?`
# took the pair for a box (rc 139), or a plain result was refused "bind both", with a false mixed-return warning beside it.
f res.cyr 'enum Res: stack { Yes(v); No(e); }\nstruct Q { a; }\nstruct W { a; }\n'
H='fn half(n, d) { if (d == 0) { return No(9); } return Yes(n / d); }\n'
f pm.cyr "mod us;\n${H}impl Q { fn c(self, d) { return callptr(&half, self.a, d); } }\n"
f pd.cyr "mod us;\n${H}trait Dv { fn c(self, d) { return callptr(&half, 8, d); } }\nimpl Dv for Q { }\n"
f pg.cyr "mod us;\n${H}var gs = Q { 8 };\nimpl Q { fn h(self, d) { return half(self.a, d); } fn c(self, d) { return gs.h(d); } }\nimpl W { fn h(self, d): i64 { return d; } }\n"
f pr.cyr 'mod us;\nfn half(n, d): i64 { return n / d; }\nimpl Q { fn c(self, d): i64 { return callptr(&half, self.a, d); } }\n'
f pi.cyr 'return gs.h(d);\n'
f pb.cyr 'mod us;\nvar gs = W { 8 };\nfn w(d) {\ninclude "pi.cyr"\n}\n'
f pc.cyr "mod us;\n${H}fn c(n, d) { var g = |x| { if (x > 9) { return Yes(0); } return callptr(&half, x, 2); }; return callptr(g, n); }\n"
TP='include "res.cyr"\nfn t(d) { var q = Q { 8 }; var v = q.c(d)?; return Yes(v + 1); }\n'
TE='var t1, v1 = t(2);\nsyscall(60, t1 * 100 + v1);\n'
runs "F an impl method forwards a pair through callptr" 5 "${TP}include \"pm.cyr\"\n$TE"
runs "F ... over a plain fn of the program" 5 "fn half(n, d): i64 { return 77; }\n${TP}include \"pm.cyr\"\n$TE"
runs "F a trait default forwards a pair through callptr" 5 "${TP}include \"pd.cyr\"\n$TE"
runs "F a method of the module's global forwards a pair" 5 "${TP}include \"pg.cyr\"\n$TE"
runs "F a plain result over the program's pair fn" 5 "include \"res.cyr\"\n${H}fn t(d): i64 { var q = Q { 8 }; var v = q.c(d); return v + 1; }\ninclude \"pr.cyr\"\nsyscall(60, t(2));\n"
runs "F a body's included statement reads the program's global" 5 "include \"res.cyr\"\n${H}impl Q { fn h(self, d) { return half(self.a, d); } }\nimpl W { fn h(self, d): i64 { return d; } }\nvar gs = Q { 8 };\nfn t(d) { var v = us_w(d)?; return Yes(v + 1); }\ninclude \"pb.cyr\"\n$TE"
runs "F a closure forwards a pair through callptr" 4 'include "res.cyr"\ninclude "pc.cyr"\nvar t1, v1 = us_c(8, 2);\nsyscall(60, t1 * 100 + v1);\n'
runs "F a pointer sibling" 2 'mod us;\nfn w(x): i64 { return 1; }\nfn w_ptr(p): i64 { return 2; }\nfn g(): i64 { var k = 0; return w(&k); }\nsyscall(60, us_g());\n'
says "F the short name is the file's alone" 1 - "undefined function 'go'" 'include "fns.cyr"\nsyscall(60, go());\n' 2   # and that no binary is written

runs "G two libraries" 31 'include "cnt.cyr"\ninclude "them.cyr"\nus_bump();\nus_bump();\nsyscall(60, us_cnt * 10 + them_get());\n'
runs "G two libraries and the program" 119 'include "cnt.cyr"\ninclude "them.cyr"\nvar cnt = 9;\nsyscall(60, us_cnt * 100 + them_cnt * 10 + cnt);\n'
says "G the short name is gone outside" 1 - "undefined variable 'cnt'" 'include "cnt.cyr"\nsyscall(60, cnt);\n'
runs "G a parameter and a local shadow it" 48 'include "cnt.cyr"\nsyscall(60, us_sh(40) + us_loc());\n'
runs "G read above the mod line" 6 'fn above(): i64 { return cnt; }\nmod app;\nvar cnt = 6;\nsyscall(60, above());\n'
runs "G read by a second mod of the file" 6 'mod a;\nvar cnt = 6;\nmod b;\nfn g(): i64 { return cnt; }\nsyscall(60, b_g());\n'
runs "G a zone initialiser reads it" 14 'var cnt = 50;\nmod app;\nvar cnt = 7;\nvar twice = dbl(cnt);\nfn dbl(x): i64 { return x * 2; }\nsyscall(60, twice);\n'
f s1.cyr 'mod us;\nvar v = f();\nvar v = 5;\nfn f(): i64 { return 8; }\nfn g(): i64 { return v; }\n'
f s2.cyr 'mod them;\nvar v = f();\nfn f(): i64 { return 6; }\nfn g(): i64 { return v; }\n'
runs "G a superseded initialiser" 56 'include "s2.cyr"\ninclude "s1.cyr"\nsyscall(60, us_g() * 10 + them_g());\n'
runs "G an array, a struct and a destructure" 33 'var t = 90;\nmod app;\nstruct P { x; y; }\nvar t: i64[3] = { 1, 2, 3 };\nvar s = P { 10, 20 };\nvar a, b = two();\nfn two(): (i64, i64) { return (4, 5); }\nfn g(): i64 { return t[0] + t[1] + s.x + s.y - a + b - 1; }\nsyscall(60, app_g());\n'
runs "G a top-level for over a name of the module" 3 'mod app;\nvar i = 50;\nvar n = 0;\nsyscall(1, 1, "", 0);\nfor i in 0..3 { n = n + i; }\nsyscall(60, n);\n'
runs "G a later var of the name" 22 'mod app;\nvar x = 1;\nsyscall(1, 1, "", 0);\nvar x = 2;\nfn r(): i64 { return x; }\nsyscall(60, x * 10 + r());\n'
runs "G a later array and struct of the name" 15 'mod app;\nstruct P { x; y; }\nvar t = 1;\nvar s = 1;\nsyscall(1, 1, "", 0);\nvar t: i64[2] = { 4, 5 };\nvar s = P { 2, 4 };\nsyscall(60, t[0] + t[1] + s.x + s.y);\n'

runs "K two libraries and the program" 81 'include "ku.cyr"\ninclude "kt.cyr"\nconst K = 2;\nsyscall(60, us_k() * 10 + them_k() + K);\n'
runs "K by the full name" 79 'include "ku.cyr"\ninclude "kt.cyr"\nsyscall(60, us_K * 10 + them_K);\n'
runs "K a const of a const" 14 'const K = 50;\ninclude "ku.cyr"\nsyscall(60, us_k2());\n'
runs "K an array size, a case label and a default" 24 'const K = 2;\ninclude "ku.cyr"\nsyscall(60, us_lab(7) * 10 + us_dfl() + us_siz());\n'
says "K the short name is gone outside" 1 - "undefined variable 'K'" 'include "ku.cyr"\nsyscall(60, K);\n'
says "K twice in one file" 1 - "const 'K' is declared twice" 'mod us;\nconst K = 1;\nconst K = 2;\nsyscall(60, 0);\n'
says "K and a global of one file" 1 - "'K' is already declared as a top-level const" 'mod us;\nconst K = 1;\nvar K = 2;\nsyscall(60, 0);\n' 2   # ... and the conflicting value, as with no mod

f en.cyr 'enum E { A = 3; }\n'
f ua.cyr 'mod us;\nvar A = "s";\nfn g(): i64 { return load8(A); }\n'
runs "E a member keeps its name" 33 'mod us;\nenum E { A = 3; }\nfn g(): i64 { return A * 10 + E.A; }\nsyscall(60, us_g());\n'
says "E two globals over an enum of its file" 0 77 "duplicate symbol 'A' redefined with conflicting value" 'mod us;\nenum E { A = 5; }\nvar A = 5;\nvar A = 7;\nfn g(): i64 { return A; }\nsyscall(60, g() * 10 + A);\n'
runs "E another file's enum is no conflict" 18 'include "en.cyr"\ninclude "ua.cyr"\nsyscall(60, us_g() - 100 + A);\n'
says "E a global over an enum of its file" 0 9 "duplicate symbol 'A' redefined with conflicting value" 'mod us;\nenum E { A = 3; }\nvar A = 9;\nsyscall(60, A);\n'
says "E an enum over a global of its file" 0 3 "duplicate symbol 'A' redefined with conflicting value" 'mod us;\nvar A = 9;\nenum E { A = 3; }\nsyscall(60, A);\n'
says "E a computed global over an enum of its file" 1 - "variable 'A' shadows an enum constant" 'mod us;\nenum E { A = 3; }\nvar A = "s";\nsyscall(60, 0);\n'

f lone.cyr 'mod us;\nfn helper(): i64 { return 7; }\n'
runs "U a global" 45 'include "cnt.cyr"\nuse us.cnt;\ncnt = 4;\nsyscall(60, us_cnt * 10 + cnt + 1);\n'
runs "U a const" 7 'include "ku.cyr"\nuse us.K;\nsyscall(60, K);\n'
runs "U a plain one of the name comes first" 2 'include "ku.cyr"\nuse us.K;\nconst K = 2;\nsyscall(60, K);\n'

runs "U a plain fn of the name does not replace the module's" 71 'include "lone.cyr"\nuse us.helper;\nfn helper(): i64 { return 1; }\nsyscall(60, us_helper() * 10 + helper());\n'

f pa.cyr 'private\nconst fn f(): i64 { return 3; }\npub const PA = f();\n'
f pb.cyr 'private\nconst fn f(): i64 { return 5; }\npub const PB = f();\n'
runs "P two files' private const fns of one name" 35 'include "pa.cyr"\ninclude "pb.cyr"\nsyscall(60, PA * 10 + PB);\n'

f pv.cyr 'private\nmod us;\nvar pg = 1;\nfn pf(): i64 { return pg; }\npub fn ok(): i64 { return pf(); }\n'
f dp.cyr 'mod us;\n#deprecated("new")\nvar old = 4;\nfn r(): i64 { return old; }\n'
runs "M a private file reads its own" 1 'include "pv.cyr"\nsyscall(60, us_ok());\n'
says "M private names the global as written" 1 - "'us_pg' is private to its file" 'include "pv.cyr"\nsyscall(60, us_pg);\n'
says "M deprecated names the global as written" 0 4 "'old' is deprecated" 'include "dp.cyr"\nsyscall(60, us_r());\n'
says "M an arity error names the call as written" 1 - "'f' expects 2 arguments, got 1" 'mod app;\nfn f(a, b): i64 { return a; }\nsyscall(60, f(1));\n'
says "M a duplicate global is named as written" 0 2 "duplicate symbol 'a' redefined" 'mod app;\nvar a = 1;\nvar a = 2;\nsyscall(60, a);\n'

says "M a duplicate fn is named as written" 0 2 "duplicate fn 'f' (last definition wins" 'mod app;\nfn f(): i64 { return 1; }\nfn f(): i64 { return 2; }\nsyscall(60, f());\n'
says "M two definitions of two arities are" 1 - "duplicate fn 'f' (last definition wins" 'mod app;\nfn f(): i64 { return 1; }\nfn f(x): i64 { return 2; }\nsyscall(60, 0);\n' 2
if grep -qF "duplicate fn 'f' disagrees about arity" "$T/m.err"; then ok "M ... in the error too"; else bad "M ... in the error too: $(said)"; fi
says "M two definitions of two return types are" 1 - "duplicate fn 'f' (last definition wins" 'mod app;\nstruct P { x; y; z; }\nfn f(): i64 { return 1; }\nfn f(): P { var p = P { 1, 2, 3 }; return p; }\nsyscall(60, 0);\n' 2
if grep -qF "duplicate fn 'f' disagrees about its return type" "$T/m.err"; then ok "M ... in that error too"; else bad "M ... in that error too: $(said)"; fi
says "M a duplicate method goes by its type" 0 2 "duplicate fn 'P_g' (last definition wins" 'mod app;\nstruct P { x; }\nimpl P { fn g(self): i64 { return 1; } fn g(self): i64 { return 2; } }\nvar p = P { 1 };\nsyscall(60, p.g());\n'
if [ "$(uname -m)" = x86_64 ]; then says "M a skipped #regalloc names the fn as written" 0 4 "'f': #regalloc skipped" 'mod app;\n#regalloc\nfn f(x): i64 { asm { nop; } return x; }\nsyscall(60, f(4));\n'; else ok "M a skipped #regalloc: x86_64's alone"; fi
f d1.cyr 'mod us;\nfn f(): i64 { return 1; }\n'
f d2.cyr 'mod us;\nfn f(): i64 { return 2; }\n'
says "M two files' one fn goes by the name they share" 0 2 "duplicate fn 'us_f' (last definition wins; first defined in d1.cyr)" 'include "d1.cyr"\ninclude "d2.cyr"\nsyscall(60, us_f());\n'

# alike <row> <printf-fmt of what follows the first line>: below `mod app;` the program is the image it is with none, so
# nothing that is looked up by a name is lost there
alike() {
    compile "# app\n$2"; r1=$rc; mv "$T/m.bin" "$T/plain.bin"
    compile "mod app;\n$2"
    if [ "$r1" = 0 ] && [ "$rc" = 0 ] && [ -s "$T/plain.bin" ] && cmp -s "$T/plain.bin" "$T/m.bin"; then ok "$1"; else bad "$1: rc $r1 / $rc, the images differ: $(said)"; fi
}
alike "I a derived accessor is inlined below a mod" '#derive(accessors)\nstruct Q { x: i64; y: i64; }\nvar q = Q { 3, 4 };\nfn g(p: *Q): i64 { Q_set_x(p, 5); return Q_x(p) + Q_y(p); }\nsyscall(60, g(&q));\n'
alike "I a static array of a fn" 'var buf = 3;\nfn g(i): i64 { var buf: i64[20000]; buf[i] = 6; return buf[i]; }\nsyscall(60, g(2) + buf);\n'

# 6.7.23: the derives' shared helpers are written once, into the first deriving file: here one below a `mod`
f dm.cyr 'mod dm;\n#derive(Serialize)\nstruct N { y: i8; }\n#derive(Serialize)\nstruct Q { x; n: N; }\nfn rd(): i64 { return load64(Q_from_json_str("{\\"x\\":4,\\"n\\":{\\"y\\":1}}")); }\n'
LIBS='include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/vec.cyr"\ninclude "lib/result.cyr"\ninclude "lib/bayan.cyr"\n'
runs "I a derive below a mod, then one in another file" 47 "${LIBS}"'include "dm.cyr"\n#derive(Serialize)\nstruct R { z; }\nsyscall(60, dm_rd() * 10 + load64(R_from_json_str("{\\"z\\":7}")));\n'
f dd.cyr 'mod dd;\n#derive(Debug)\nstruct N { y: i8; }\n#derive(Debug)\nstruct Q { n: N; v: Vec<N>; }\nfn ln(): i64 { var q: Q; q.n.y = 1; q.v = 0; var sb = str_builder_new(); q.debug(sb, 0); return str_len(str_builder_build(sb)); }\n'
# "Q { n: N { y: 1 }, v: [] }" is 26 bytes, "R { z: 7 }" 10
runs "I ... the Debug derive's" 36 "${LIBS}"'include "dd.cyr"\n#derive(Debug)\nstruct R { z; }\nfn m(): i64 { var r: R; r.z = 7; var sb = str_builder_new(); r.debug(sb, 0); return dd_ln() + str_len(str_builder_build(sb)); }\nsyscall(60, m());\n'

[ "$GATE_ROWS" -ge 70 ] || [ "$GATE_FAILS" -gt 0 ] || bad "only $GATE_ROWS rows ran, want 70"
if [ "$GATE_FAILS" = 0 ]; then echo "PASS: mod_covers_its_names — $GATE_ROWS rows: a file reads its own fns, globals and constants short, every other file by the module's name"; exit 0; fi
echo "FAIL: mod_covers_its_names — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows failed"
exit 1
