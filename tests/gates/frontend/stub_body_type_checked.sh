#!/bin/sh
# stub_body_type_checked.sh — 6.8.1 (issues/archived/2026-12-21-a-generic-stub-s-body-is-never-checked.md; the user's D4,
# 2026-12-22: "an uncalled generic's body reports every type error a plain fn's would"). A generic with no scalar
# instance (6.7.16's D1 stub) that nothing instantiates, and a trait default no impl inherits, were read for their
# syntax alone, so a type error in one compiled (rc 0) until something called it at a type that built. Now the body is
# checked, once, at no type in particular (parse/fn/stub_copy.cyr, parse/fn/stub_check.cyr): what is wrong whatever
# `T` is, is refused; what an instance could satisfy is not.
#
# LEGS: the x86_64, PE and Mach-O compilers, and the aarch64 and cx compilers built from this tree. A `no` row wants
# exactly its `error` / `warning` lines, a refusal and no image; an `ok` row wants no such line, an image, and (x86_64)
# its exit code.
#   S1, S2   the two filed repros verbatim, at 6.7.24's positions (3:43, 3:41)
#   TW*      twins: the same statements in a plain fn and in a stub report the same errors at the same columns
#   TT*      twins of the same statement on a line of its own, `fn p(x: TT, ..)` against `fn g<T>(x: T, ..)`: the errors
#            it has beside a value of T are a plain fn's, byte for byte
#   D*       an error inside a statement that also has a value of T: an argument, a condition, an index, a literal's
#            element, a loop's header, a closure, a `var y: T`, a `return` of a `: T` fn, a tuple's element
#   C*       a carrier's fields (`b: Box<T>`): one declared without T is plain, through a nested carrier too
#   G*       a call of another generic: its count, and the arguments that are not T's (G4: a struct into its integer
#            parameter, 6.8.2's D4)
#   M*       a generic method; a trait default no impl inherits (its return, its bool, its names)
#   E*       an error is said once: per statement, over instances, beside the syntax read's and the parse's, in source
#            order; a malformed statement's whole parts; the fn and its types named as the source spells them;
#            E12 a callee whose parameter list is not closed (6.8.6: the compiler died)
#   B*       6.8.4 (the user's D7, 2026-12-25): the branch of an if value holds one expression whatever T is, so a `;`, more
#            past it, an assignment, a statement or nothing is refused where the generic is written, not at its first call
#            (B1 the filed program; B2 - B4 twins, by shape and by place; B5 - B8 what hid one; B9 the branches that stay;
#            B10 twins of one in an arm's value or a `case` label, whose braces were read as the arm's body;
#            B19 a generic struct's literal in parentheses, which crashed the check; B20 twins of a literal in an arm's
#            pattern, refused there whatever T is; B21 a literal in such an arm's closure or body, which is none)
#   V*       ANTI-VACUOUS: what an instance may satisfy is not refused — every construct on a T, a local whose shape
#            follows T, an overloaded callee, a pointer-form vector call, a comparison that looks like a type list, a
#            `: stack` pair, a rule about T itself
#   L*       nothing of the check is left: the image and the notes do not depend on the stub's body
# Measured: the commit before it (e88d88b2a's compiler) -> RED on every S / TW / D / C / G / M / E row on the x86_64, PE
# and Mach-O legs (the a64 / cx compilers build from this tree) but TW14, TW27, TW31 (syntax), E1 (its instances
# said it) and E5, controls as the V and L rows are; each mutant below reddens its row. E10 had one, `_gk_take(S, tc, 0)`
# told the end of the check's own tokens: since 6.8.4 no recovery runs past the file's end (a match arm's did: E11), so
# no program tells the two apart, and that bound is a second guard.
#
# mutant: M-GK1 src/frontend/parse/fn/stub_check.cyr _gk_run "            _gk_check(S, r);" => "            _gk_rs = vec_new();" -> "S1 "
# mutant: M-GK2 src/frontend/parse/fn/stub_check.cyr _gk_both "if (_gk_rec_at(b, k) >= 0 ||" => "if (1 == 1 ||" -> "V1 "
# mutant: M-GK31 src/frontend/parse/fn/stub_check.cyr _gk_both " || k < _gk_s0 || k >= _gk_e)" => ")" -> "G2 "
# mutant: M-GK3 src/frontend/parse/fn/stub_check.cyr _gk_dup "if (nq == 0) { if (vec_get(v, i + 1) < 0 - 1) { return 1; } }" => "if (vec_get(v, i + 1) < 0 - 1) { return 1; }" -> "E3 "
# mutant: M-GK4 src/frontend/parse/stmt.cyr PARSE_STMT "if (_gk_on == 1) { _gk_latch(S, before); }" => "" -> "E3 "
# mutant: M-GK5 src/frontend/parse/fn/stub_check.cyr _gk_tpat "    if (c == 87) { return _gk_tp0; }" => "" -> "E4 "
# mutant: M-GK6 src/frontend/parse/fn/stub_check.cyr _gk_has_it "    if (_gk_loud(vec_get(v, j + 2), vec_get(v, j + 3)) == 0) { return 1; }" => "    if (_unp_in(_gk_mal, _gk_stof(k)) == 0 && _gk_ran == 1) { if (_gk_loud(vec_get(v, j + 2), vec_get(v, j + 3)) == 0) { return 1; } }" -> "TT38 "
# mutant: M-GK7 src/frontend/parse/fn/stub_copy.cyr _gk_list "if (_gk_bad == 1) { _gk_hlist(S, d, v); }" => "" -> "E6 "
# mutant: M-GK8 src/frontend/parse/fn/stub_copy.cyr _gk_wlist "if (k == 3) { k = 0; _gk_cu = 1; }" => "" -> "C2 "
# mutant: M-GK9 src/frontend/parse/fn/stub_copy.cyr _gk_lit "if (_gk_lit_gen(S, d, v, i) == 0) { _gk_hlist(S, d, v); return 2; }" => "_gk_hlist(S, d, v);\n        return 2;" -> "C3 "
# mutant: M-GK10 src/frontend/parse/builtin.cyr _RSV_INTRINSIC_DECL "if (_gk_on == 0) { return 0; }" => "return 0;" -> "TW33 "
# mutant: M-GK11 src/frontend/parse/fn/ret.cyr _mret_fn "if (_inst_base_fi == _unp_fx) { return _cur_fn_ix; }" => "" -> "M2 "
# mutant: M-GK12 src/frontend/parse/fn/call_kind.cyr _call_arg_one "if (_gk_on == 1) { if (_gk_arg(S, st) == 1) { return 0; } }" => "" -> "V2 "
# mutant: M-GK13 src/frontend/parse/fn/inline.cyr _inl_can "if (_gk_on == 1) { return 0; }" => "" -> "V2 "
# mutant: M-GK14 src/frontend/parse/fn/traits.cyr _bnd_fail "if (_gk_on == 1) { if (_gk_witness(conc) == 1) { return 0 - 1; } }" => "" -> "V3 "
# mutant: M-GK15 src/frontend/parse/fn/generic.cyr _instantiate_generic_fn "if (_gk_on == 1) { defstart = _gk_sig(S, base_fi, defstart, mangled); }" => "if (_gk_on == 1) { return 0 - 4; }" -> "TT19 "
# mutant: M-GK40 src/frontend/parse/fn/stub_copy.cyr _gk_lit "== 0) {\n            _gk_hlist(S, d, v);" => "== 0 || 1 == 1) {\n            _gk_hlist(S, d, v);" -> "TT18 "
# mutant: M-GK41 src/frontend/parse/decl/struct_lit.cyr _spi_fields "if (_spi_pk == 0 && _gk_elt(S) != 0) { _gk_elt_take(S); }   # 6.8.1 (D4)\n        elif" => "if" -> "V13 "
# mutant: M-GK42b src/frontend/parse/fn/stub_check.cyr _gk_cargs "    while (k < 2) {" => "    while (k < 1) {" -> "V14b "
# mutant: M-GK42c src/frontend/parse/fn/stub_check.cyr _gk_cargs "            if (_sinst_base(a) > 0) { _gk_cargs(S, a, v); }\n" => "" -> "V14b "
# mutant: M-GK42 src/frontend/parse/fn/stub_check.cyr _gk_check "    if (_gk_cu == 1) { _gk_cand(S, fi, b); }" => "" -> "V14 "
# mutant: M-GK85 src/frontend/parse/fn/stub_check.cyr _gk_sig "    while (a < c0 && TOKTYP(S, a) != 13 && TOKTYP(S, a) != 12) { a = a + 1; }\n    if (a >= c0) { return 0 - 1; }   # its list has no `)` (refused where it stands): there is no head to copy\n    var n = a - ft;\n    if (_tok_room(S, c0 + n + 3) == 0) { return 0 - 1; }\n" => "    while (TOKTYP(S, a) != 13 && TOKTYP(S, a) != 12) { a = a + 1; }\n    var n = a - ft;\n" -> "E12 "
# mutant: M-GK43 src/frontend/parse/fn/stub_check.cyr _gk_sig "    if (w == 2) { return 0 - 1; }" => "" -> "TT19 "
# mutant: M-GK45 src/frontend/parse/fn/stub_copy.cyr _gk_wlist "if (lb != 0) {" => "if (1 == 0) {" -> "TT20 "
# mutant: M-GK44 src/frontend/parse/fn/stub_copy.cyr _gk_c0k "    if (_gk_uk == 1) { return _gk_c2(S, b, n0, k); }" => "" -> "V14 "
# mutant: M-GK16 src/frontend/parse/fn/call_args.cyr _cur_fn_src "if (_gk_on == 1) { if (STREQ(S, nm, _gk_mn) == 1) { return _gk_cfn; } }" => "" -> "E4 "
# mutant: M-GK17 src/frontend/parse/types/type.cyr _tn_grow "if (_tn_seen == 0 || n <= _tn_seen_n) { return 0; }" => "return 0;" -> "E7 "
# mutant: M-GK18 src/frontend/parse/fn/stub_check.cyr _gk_run "            _bnd_memo_n = _gk_bm;" => "" -> "E8 "
# mutant: M-GK19 src/frontend/parse/fn/stub_copy.cyr _gk_cfld "    if (a < 0) { return 2; }" => "    return 2;" -> "C1 "
# mutant: M-GK20 src/frontend/parse/fn/stub_copy.cyr _gk_zview "5 + (4 << 8)" => "5 + (5 << 8)" -> "V2 "
# mutant: M-GK21 src/frontend/parse/fn/stub_copy.cyr _gk_zview "return _gk_put(b, 14 + (5 << 8), 0, at);" => "return _gk_put(b, 14 + (13 << 8), 0, at);" -> "D4 "
# mutant: M-GK22 src/frontend/parse/fn/stub_copy.cyr _gk_ovl "if (vec_get(v, 2) == 0) { return 0; }" => "return 0;" -> "V2 "
# mutant: M-GK23 src/frontend/parse/fn/stub_copy.cyr _gk_targs "if (_bnd_tyname(S, 0 - 1, TOKVAL(S, i)) == 0) { return 0 - 1; }" => "" -> "V3 "
# mutant: M-GK24 src/frontend/parse/fn/stub_check.cyr _gk_seed "        _gk_dn = _unp_mark(_gk_dn, kw);" => "" -> "E9 "
# mutant: M-GK25 src/frontend/parse/fn/stub_check.cyr _gk_seed "if (TOKTYP(S, kw - 1) == 134) { _gk_dn = _unp_mark(_gk_dn, kw - 1); }" => "" -> "E9 "
# mutant: M-GK26 src/frontend/parse/fn/stub_copy.cyr _gk_dstr "{ _gk_many(S, b, x + 1); }" => "{ _gk_num(b, 0, x + 1); }" -> "V5 "
# mutant: M-GK27 src/frontend/parse/fn/stub_copy.cyr _gk_match "        en = _gk_menum(S, _gk_i + 1);" => "" -> "V6 "
# mutant: M-GK28 src/frontend/parse/fn/stub_copy.cyr _gk_arm "            elif (r == 2) { _gk_num(b, 0, i); }\n" => "" -> "V6 "
# mutant: M-GK30 src/frontend/parse/fn/stub_copy.cyr _gk_for "if (k == 2) { _gk_put(d, 2, _gk_nm(S, 0), i + 3); }" => "if (k == 2) { _gk_num(d, 0, i + 3); }" -> "V7 "
# mutant: M-GK32 src/frontend/parse/fn/stub_copy.cyr _gk_const "    var k = _gk_ck(S, x + 1, e);" => "    var k = _gk_uses(S, x + 1, e);" -> "TT10 "
# mutant: M-GK33 src/frontend/parse/fn/stub_copy.cyr _gk_const "{ _gk_cnames(S, x + 1, e); _gk_num(b, 1, x); }" => "{ _gk_num(b, 1, x); }" -> "TT11 "
# mutant: M-GK34 src/frontend/parse/fn/stub_copy.cyr _gk_asg "if (k == 2 && o == i + 1) {" => "if (1 == 0) {" -> "TT12 "
# mutant: M-GK35 src/frontend/parse/fn/stub_copy.cyr _gk_stmt1 "    if (t == 107) { return _gk_asrt(S, b); }" => "" -> "TT13 "
# mutant: M-GK36 src/frontend/parse/fn/stub_copy.cyr _gk_asrt "    _gk_num(b, 1, x - 1);" => "    _gk_toks(S, b, i + 1, x);" -> "V10 "
# mutant: M-GK37 src/frontend/parse/fn/stub_copy.cyr _gk_stmt0 "    if (af == 1) { _gk_after(S, d, st); }" => "" -> "TT15 "
# mutant: M-GK39 src/frontend/parse/fn/ret_agg.cyr _b3_skip_tok "if (TOKTYP(S, GTI(S) - 1) == 8) { return 0; }" => "" -> "V11 "
# mutant: M-GK46 src/frontend/parse/fn/stub_copy.cyr _gk_ifx "        if (k == 2) { any = 1; vec_push(v, s); }" => "        if (k == 2) { any = 1; vec_push(v, s); return 2; }" -> "TT21 "
# mutant: M-GK47 src/frontend/parse/fn/stub_copy.cyr _gk_ifx "if (ck == 2 && _gk_bt(d, cs) != 61) {" => "if (1 == 0) {" -> "V15 "
# mutant: M-GK48 src/frontend/parse/fn/stub_copy.cyr _gk_masg "else { _gk_many(S, b, e + 1); }" => "else { _gk_num(b, 0, e + 1); }" -> "TT22 "
# mutant: M-GK59 src/frontend/parse/fn/stub_copy.cyr _gk_ntgt "    if (t != 5) { _gk_put(b, t, TOKVAL(S, at), at); }" => "" -> "TT22 "
# mutant: M-GK49 src/frontend/parse/stmt.cyr _masg_ebool "    if (_gk_on == 1) { if (_gk_manyc(S) == 1) { return 1; } }" => "" -> "V15 "
# mutant: M-GK50 src/frontend/parse/fn/stub_copy.cyr _gk_steps "if (k == 2) { _gk_ix(S, d, v, i); }" => "if (k == 2) { _gk_hlist(S, d, v); }" -> "TT23 "
# mutant: M-GK51 src/frontend/parse/fn/stub_copy.cyr _gk_bcall "    _gk_list(S, d, v, 11);" => "    if (_gk_list(S, d, v, 11) == 1) { _gk_hlist(S, d, v); return 2; }" -> "TT24 "
# mutant: M-GK52 src/frontend/parse/fn/stub_copy.cyr _gk_fcall "if (vec_get(v, 2) != 0) {" => "if (1 == 1) {" -> "TT25 "
# mutant: M-GK53 src/frontend/parse/fn/stub_copy.cyr _gk_rhs "    if (w == 0) { return _gk_hoist_all(S, r); }" => "    return _gk_hoist_all(S, r);" -> "TT26 "
# mutant: M-GK54 src/frontend/parse/fn/stub_copy.cyr _gk_call "if (any == 1 && tc < 0 &&" => "if (any == 1 &&" -> "TT27 "
# mutant: M-GK55 src/frontend/parse/fn/stub_copy.cyr _gk_opd1 "    return _gk_ncall(S, b, i);" => "    return 2;" -> "TT28 "
# mutant: M-GK56 src/frontend/parse/fn/stub_copy.cyr _gk_mlhs "    return 1;" => "    return 0;" -> "TT28 "
# mutant: M-GK57 src/frontend/parse/fn/stub_copy.cyr _gk_helt "if (_gk_nc == 0 || e == s) {" => "if (1 == 1) {" -> "TT28 "
# mutant: M-GK58 src/frontend/parse/fn/stub_copy.cyr _gk_hoist "    if (_gk_bt(d, s) == 10) { if (_gk_htup(S, d, s, e) == 1) { return 0; } }" => "" -> "V15 "
# mutant: M-GK60 src/frontend/parse/fn/stub_copy.cyr _gk_targs "    if (o >= 0) { return o - 1; }" => "" -> "TT29 "
# mutant: M-GK61 src/frontend/parse/fn/call_args.cyr _src_span_nm "    if (_gk_on == 1) { if (_gk_span(S, a, e) == 1) { a = _gk_sa; e = _gk_se; } }" => "" -> "TT30 "
# mutant: M-GK62 src/frontend/parse/fn/stub_copy.cyr _gk_asg "if (kc == 2) { _gk_num(r, 1, o + 2); }" => "if (kc == 2) { _gk_num(r, 1, o); }" -> "TT31 "
# mutant: M-GK63 src/frontend/parse/fn/stub_copy.cyr _gk_asg "            elif (_gk_find(S, TOKVAL(S, i)) < 0 && FINDVAR(S, TOKVAL(S, i)) < 0) { _gk_num(b, 0, o + 1); }" => "" -> "TT32 "
# mutant: M-GK64 src/frontend/parse/fn/stub_copy.cyr _gk_vend "    if (_gk_tcopy(S, x + 1, z, a) == 1) { return x; }" => "" -> "TT33 "
# mutant: M-GK65 src/frontend/parse/fn/stub_copy.cyr _gk_vend "    if (_gk_istup(S, x + 1, z) == 1) { return x + 1; }" => "" -> "TT33 "
# mutant: M-GK66 src/frontend/parse/fn/stub_copy.cyr _gk_dcl0 "    _gk_put(b, 5, 0, e);" => "    _gk_put(b, 5, 0, t);" -> "TT33 "
# mutant: M-GK67 src/frontend/parse/fn/stub_check.cyr _gk_has_it "if (_gk_loud(vec_get(v, j + 2), vec_get(v, j + 3)) == 0) { return 1; }" => "return 1;" -> "TT34 "
# mutant: M-GK68 src/frontend/parse/fn/stub_copy.cyr _gk_asg "        if (k == 0 && _gk_bad == 0) { _gk_app(_gk_pre, b, b0, _gk_len(b)); _gk_put(_gk_pre, 5, 0, _gk_i); }" => "" -> "TT34 "
# mutant: M-GK69 src/frontend/parse/fn/stub_copy.cyr _gk_ret "        if (k != 2 && _gk_bad == 0) { _gk_hoist_all(S, d); }" => "" -> "TT34 "
# mutant: M-GK70 src/frontend/parse/fn/stub_copy.cyr _gk_var "        if (k != 2 && _gk_bad == 0) { _gk_hoist_all(S, d); }" => "" -> "TT34 "
# mutant: M-GK71 src/frontend/parse/fn/stub_copy.cyr _gk_hdr "        if (k != 2 && _gk_bad == 0) { _gk_hoist(S, b, n0, _gk_len(b)); }" => "" -> "TT34 "
# mutant: M-GK72 src/frontend/parse/fn/stub_copy.cyr _gk_copy "    _gk_uid = 1;" => "    _gk_uid = 0;" -> "TT34 "
# mutant: M-GK73 src/frontend/parse/fn/stub_copy.cyr _gk_stmt1 "    if (_gk_nost(t) == 1) { _gk_bad = 1; return 0; }" => "" -> "TT35 "
# mutant: M-GK74 src/frontend/parse/fn/stub_copy.cyr _gk_steps "                if (k != 2) { _gk_ixbad(S, b, n0, pl, i); }" => "" -> "TT36 "
# mutant: M-GK75 src/frontend/parse/fn/stub_copy.cyr _gk_ixbad "    if (_gk_len(b) != n0 + 1) { if (_gk_none(S, b, n0) == 1) { _gk_cut(_gk_pre, pl); } }" => "" -> "TT36 "
# mutant: M-GK76 src/frontend/parse/fn/stub_check.cyr _gk_wmang " || load8(p) == 60" => "" -> "V16 "
# mutant: M-GK77 src/frontend/parse/types/ptr_ann.cyr _pa_ie "    if (_gk_on == 1) { if (_gk_ifv(b) == 1) { return 0; } }" => "" -> "V17b "
# mutant: M-GK78 src/frontend/parse/fn/stub_copy.cyr _gk_htup "s = _gk_tl(S, d, s + 1);" => "s = s + 1;" -> "V17 "
# mutant: M-GK79 src/frontend/parse/fn/stub_copy.cyr _gk_wrap "        s = _gk_tl(S, d, s);" => "" -> "TT37 "
# mutant: M-GK80 src/frontend/parse/fn/stub_copy.cyr _gk_istup "if (c > a) { a = c; }" => "" -> "TT37 "
# mutant: M-GK81 src/frontend/parse/fn/stub_copy.cyr _gk_ifx "            if (_gk_isk(S, d, s) == 1) { k = 2; }" => "" -> "V18 "
# mutant: M-GK82 src/frontend/parse/fn/stub_copy.cyr _gk_isk "            if (t >= 17 && t <= 22) { return 0; }\n" => "" -> "V19 "
# mutant: M-B1 src/frontend/parse/ctrl.cyr _ie_shape "    _unp_syn = 1;\n" => "" -> "B1 "
# mutant: M-B2 src/frontend/parse/pair_check.cyr _unp_unlatch "    _panic = 0;\n" => "" -> "B5 "
# mutant: M-B3 src/frontend/parse/pair_check.cyr _unp_unlatch "if (_pair_sync_sd != _unp_said) { return 0; }" => "" -> "B6 "
# mutant: M-B4 src/frontend/parse/fn/stub_copy.cyr _gk_sync "if (_gk_t(S, he + 1) == 13) { i = he + 1; }" => "" -> "B4 "
# mutant: M-B5 src/frontend/parse/fn/const_eval.cyr _ce_shape "    _ie_shape(S);\n" => "" -> "B8 "
# mutant: M-B6 src/frontend/parse/fn/const_eval.cyr _ce_xarm "    if (t != 5) {" => "    if (1 == 1) {" -> "B7 "
# mutant: M-B7 src/frontend/parse/fn/const_eval.cyr _ce_xarm "if (_ie_has_assign(S, bt) == 1) {" => "if (0 == 1) {" -> "B7 "
# mutant: M-B8 src/frontend/parse/types/slice_type.cyr _ofs_sid "    if (_unp_on == 1 && sid != 0) { return 0 - 1; }\n" => "" -> "B8 "
# mutant: M-B9 src/common/util.cyr ERR_EXPECT "    _unp_unlatch(S);\n" => "" -> "B17 "
# mutant: M-B10 src/common/util.cyr ERR "    _unp_unlatch(S);\n" => "" -> "B18 "
# mutant: M-B11 src/frontend/parse/decl/receive.cyr _dt_arity_check " _pair_sync_sd = sd;" => "" -> "B18 "
# mutant: M-B12 src/frontend/parse/fn/stub_copy.cyr _gk_arm " || TOKTYP(S, e - 1) != 20 || TOKTYP(S, e - 2) != 4" => "" -> "B9 "
# mutant: M-B13 src/frontend/parse/fn/stub_copy.cyr _gk_colon "if (t == 13) { d = d + 1; }" => "if (t == 13) { return 0 - 1; }" -> "B10 "
# mutant: M-B14 src/frontend/parse/fn/stub_copy.cyr _gk_colon "if (d == 0 && p == 0) { return i; }" => "return i;" -> "B9 "
# mutant: M-B15 src/frontend/parse/fn/stub_copy.cyr _gk_arm "if (t == 5 && bd == 0) { _gk_bad = 1; return 0; }" => "if (t == 5) { _gk_bad = 1; return 0; }" -> "B10 "
# mutant: M-B16 src/frontend/parse/fn/stub_copy.cyr _gk_arm "{ _gk_bad = 0; _gk_put(b, 2, _gk_name1(S), i); }" => "{ _gk_bad = 1; return 0; }" -> "B10 "
# mutant: M-B17 src/frontend/parse/fn/stub_copy.cyr _gk_arm "_gk_put(b, 2, _gk_name1(S), i);" => "_gk_num(b, 0, i);" -> "B10 "
# mutant: M-B18 src/frontend/parse/fn/stub_copy.cyr _gk_colon "if (c < 0) { c = i; }" => "" -> "B10 "
# mutant: M-B19 src/frontend/parse/fn/const_eval.cyr _ce_eval_here "if (_ce_err == 1) { _ce_ti = _ce_past(S, GTI(S)); }" => "" -> "B12 "
# mutant: M-B20 src/frontend/parse/fn/stub_copy.cyr _gk_sw "                _gk_cplace(S, a, z);\n" => "" -> "B11 "
# mutant: M-B20a src/frontend/parse/fn/stub_copy.cyr _gk_sw "if (z <= a || z > _gk_i) { z = _gk_i; } elif (z < _gk_i && _gk_t(S, z) != 31) { z = _gk_i; }" => "z = _gk_i;" -> "B11 "
# mutant: M-B20b src/frontend/parse/fn/stub_copy.cyr _gk_sw "if (_gk_ck(S, a, z - 1) == 1) { _gk_cnames(S, a, z - 1); }" => "" -> "B10b "
# mutant: M-B21 src/frontend/parse/fn/stub_copy.cyr _gk_var "_gk_cplace(S, e + 1, x);" => "" -> "B12 "
# mutant: M-B22 src/frontend/parse/fn/stub_copy.cyr _gk_ck "elif (r == 0) { r = 2; }" => "else { return 2; }" -> "B11 "
# mutant: M-B23 src/frontend/parse/fn/stub_copy.cyr _gk_const "if (k == 1 && _ce_extent(S, x + 1) == e) {" => "if (k == 1) {" -> "B11 "
# mutant: M-B24 src/frontend/parse/decl/static_init.cyr _gai_local "    _unp_syn = 1;\n" => "" -> "B13 "
# mutant: M-B25 src/frontend/parse/types/dyn.cyr _dyn_ebeg "    _unp_syn_say();\n" => "" -> "B14 "
# mutant: M-B26 src/frontend/parse/decl/tuple_lit.cyr _tup_r9 "if (_lit_ann_open(S, ann, 0 - 1) == 0) { _unp_syn = 1; }" => "_unp_syn = 1;" -> "B15 "
# mutant: M-B27 src/frontend/parse/fn/stub_copy.cyr _gk_asg "_gk_app(_gk_pre, b, b0, _gk_len(b));" => "_gk_cat(_gk_pre, b);" -> "B16 "
# mutant: M-B28 src/frontend/parse/decl/gvar.cyr _decl_eq_err "or initial value\", 69);\n        return 0;\n" => "or initial value\", 69);\n" -> "V2 "
# mutant: M-B29 src/frontend/parse/fn/stub_copy.cyr _gk_tl "while (n > 0 && i < m) {" => "while (i < m) {" -> "TT39 "
# mutant: M-GK83 src/frontend/parse/fn/stub_copy.cyr _gk_tl "if (_gk_bt(d, i) == 19) { n = n + 1; } else" => "" -> "V17 "
# mutant: M-GK84 src/frontend/parse/fn/stub_copy.cyr _gk_tl "n - _targ_gt_n(_gk_bt(d, i))" => "n - (_gk_bt(d, i) == 20)" -> "V20 "
# mutant: M-B30 src/frontend/parse/fn/stub_copy.cyr _gk_match "if (_gk_litv(S, d) == 1) { k = 0; }" => "" -> "B19 "
# mutant: M-B31 src/frontend/parse/fn/stub_copy.cyr _gk_arm "            _gk_pat = 1;\n" => "" -> "B20 "
# mutant: M-B32 src/frontend/parse/fn/stub_copy.cyr _gk_hoist "    if (_gk_pat == 1 && _slit_at(S, at) == 1) {" => "    if (0 == 1) {" -> "B20 "
# mutant: M-B33 src/frontend/parse/fn/stub_copy.cyr _gk_lit "    if (_gk_pat == 1) {" => "    if (0 == 1) {" -> "B20 "
# mutant: M-B34 src/frontend/parse/fn/stub_copy.cyr _gk_steps "if (y == 1 && _gk_pat == 1) { _gk_hlist(S, d, v); }" => "" -> "B20 "
# mutant: M-B35 src/frontend/parse/fn/stub_copy.cyr _gk_arm "            _gk_pat = 0;\n" => "" -> "B21 "
# mutant: M-GK29 src/frontend/parse/builtin.cyr _enum_qual_bad "    if (_unp_names == 0) { return 0; }" => "    return 0;" -> "TT3 "
set -e
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$ROOT/$CC" ;; esac
if [ ! -x "$CC" ]; then
    printf "  SKIP: stub-body-type-checked — %s not built\n" "$CC"
    exit 77
fi
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: stub_body_type_checked: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fail=0
rows=0
LEGS="x86 pe macho"
if "$CC" < src/main_aarch64.cyr > "$T/cc_a64" 2> /dev/null && [ -s "$T/cc_a64" ]; then chmod +x "$T/cc_a64"; LEGS="$LEGS a64"
else echo "  FAIL: src/main_aarch64.cyr did not build"; fail=$((fail + 1)); fi
if "$CC" < src/main_cx.cyr > "$T/cc_cx" 2> /dev/null && [ -s "$T/cc_cx" ]; then chmod +x "$T/cc_cx"; LEGS="$LEGS cx"
else echo "  FAIL: src/main_cx.cyr did not build"; fail=$((fail + 1)); fi

cc() {   # <leg> <src> <out> [cc-arg]: rc in RC
    RC=0
    case "$1" in
        x86)   timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || RC=$? ;;
        pe)    CYRIUS_TARGET_WIN=1 timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || RC=$? ;;
        macho) CYRIUS_MACHO=1 timeout 60 "$CC" ${4:-} < "$2" > "$3" 2> "$3.err" || RC=$? ;;
        a64)   timeout 60 "$T/cc_a64" ${4:-} < "$2" > "$3" 2> "$3.err" || RC=$? ;;
        cx)    timeout 60 "$T/cc_cx" ${4:-} < "$2" > "$3" 2> "$3.err" || RC=$? ;;
    esac
}
no() {   # <id> <what> <source> <want-lines>
    printf '%s' "$3" > "$T/$1.cyr"
    printf '%s\n' "$4" > "$T/$1.want"
    for leg in $LEGS; do
        o="$T/$1_$leg"
        cc "$leg" "$T/$1.cyr" "$o"
        rows=$((rows + 1))
        grep -E '^(error|warning)' "$o.err" > "$o.got" || true
        if [ "$RC" -ne 1 ]; then echo "  FAIL: $1 $leg: $2: rc $RC"; fail=$((fail + 1))   # 139 with every line said is no refusal
        elif ! cmp -s "$o.got" "$T/$1.want"; then echo "  FAIL: $1 $leg: $2: got $(tr '\n' '|' < "$o.got")"; fail=$((fail + 1))
        elif [ -s "$o" ]; then echo "  FAIL: $1 $leg: $2: refused, but an image was written"; fail=$((fail + 1))
        else echo "  ok: $1 $leg: $2"; fi
    done
}
ok() {   # <id> <what> <source> <exit> [cc-arg]
    printf '%s' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        o="$T/$1_$leg"
        cc "$leg" "$T/$1.cyr" "$o" "${5:-}"
        rows=$((rows + 1))
        if [ "$RC" -ne 0 ] || grep -qE '^(error|warning)' "$o.err"; then
            echo "  FAIL: $1 $leg: $2: rc $RC: $(grep -E '^(error|warning)' "$o.err" | head -3 | tr '\n' '|')"; fail=$((fail + 1))
        elif [ -n "${5:-}" ]; then echo "  ok: $1 $leg: $2"
        elif [ ! -s "$o" ]; then echo "  FAIL: $1 $leg: $2: no image"; fail=$((fail + 1))
        elif [ "$leg" = x86 ]; then
            chmod +x "$o"; x=0; ( ulimit -c 0; timeout 30 "$o" ) > /dev/null 2>&1 || x=$?
            if [ "$x" = "$4" ]; then echo "  ok: $1 $leg: $2 (exit $x)"; else echo "  FAIL: $1 $leg: $2: exit $x, want $4"; fail=$((fail + 1)); fi
        else echo "  ok: $1 $leg: $2"; fi
    done
}
E='error:<source>:'
MN='fn main(): i64 { return 3; }
syscall(60, main());
'
P='struct P3 { x; y; z; }
var GL: P3 = P3 { 7, 8, 9 };
'
CA="is refused - a struct value is not an integer or a float (write \`a = a + b\`)"

echo "=== S: the filed repros ==="
no S1 "filed: l += GL in a stub returning *p" "${P}fn g<T>(p: *P3): T { var l: P3 = GL; l += GL; return *p; }
$MN" "${E}3:43: compound assignment to struct 'l' $CA"
no S2 "filed: the same in a stub by its return (a36)" "${P}fn g<T>(x: T): T { var l: P3 = GL; l += GL; return l; }
$MN" "${E}3:41: compound assignment to struct 'l' $CA"

echo "=== TW: a stub's error is a plain fn's, at its column ==="
# <id> <what> <statement>: `fn p(x: P3): i64 { <st> return x.x; }` and `fn g<T>(x: T): i64 { <st> return x.x; }`, each on
# line N of its own source; the columns differ by the header's length (2).
TH="${P}struct F { u: f64; w: bool; n; }
struct Mx { q; }
fn Mx_m(self: Mx, a: i64): i64 { return a; }
fn two(a: i64, b: i64): i64 { return a + b; }
fn tp(p: P3): i64 { return p.x; }
fn pr(): (i64, i64) { return (1, 2); }
const fn dfl(a: i64, b: i64 = 3): i64 { return a + b; }
fn mk(): P3 { return GL; }
"
TL=$(printf '%s' "$TH" | wc -l); TL=$((TL + 1))
tw() {
    printf '%sfn p(x: P3): i64 { %s return x.x; }\n%s' "$TH" "$2" "$MN" > "$T/$1p.cyr"
    printf '%sfn g<T>(x: T): i64 { %s return x.x; }\n%s' "$TH" "$2" "$MN" > "$T/$1g.cyr"
    for leg in $LEGS; do
        rows=$((rows + 1))
        cc "$leg" "$T/$1p.cyr" "$T/$1p_$leg"; r1=$RC
        cc "$leg" "$T/$1g.cyr" "$T/$1g_$leg"; r2=$RC
        grep -E '^(error|warning)' "$T/$1p_$leg.err" | awk -F: -v l="$TL" 'BEGIN { OFS = ":" } $3 == l && $4 ~ /^[0-9]+$/ { $4 = $4 + 2 } { print }' > "$T/$1.want" || true
        grep -E '^(error|warning)' "$T/$1g_$leg.err" > "$T/$1.got" || true
        if [ "$r1" -eq 0 ] || [ ! -s "$T/$1.want" ]; then echo "  FAIL: $1 $leg: the plain fn is not refused: $2"; fail=$((fail + 1))
        elif [ "$r2" -ne 1 ]; then echo "  FAIL: $1 $leg: rc $r2 for the stub (0: it compiled): $2"; fail=$((fail + 1))
        elif ! cmp -s "$T/$1.want" "$T/$1.got"; then echo "  FAIL: $1 $leg: $2: got $(tr '\n' '|' < "$T/$1.got"), a plain fn's $(tr '\n' '|' < "$T/$1.want")"; fail=$((fail + 1))
        elif [ -s "$T/$1g_$leg" ]; then echo "  FAIL: $1 $leg: refused, but an image was written"; fail=$((fail + 1))
        else echo "  ok: $1 $leg: $2"; fi
    done
}
tw TW1 'var l: P3 = GL; l += GL;'
tw TW2 'two(1);'
tw TW3 'var n = two(1, 2, 3); two();'
tw TW4 'tp(3);'
tw TW5 'var b: bool = 7;'
tw TW6 'var b: bool = true; b = two(1, 2);'
tw TW7 'var f: f64 = GL;'
tw TW8 'GL.nope = 1;'
tw TW9 'var n = GL.nope;'
tw TW10 'var a, b = two(1, 2);'
tw TW11 'var a, b, c = pr();'
tw TW12 'var a = 0; var b = 0; a, b = two(1, 2); a = two(1);'
tw TW13 'var m = Mx { 1 }; m.m();'
tw TW14 'var m = Mx { 1, 2 };'
tw TW15 'var q: i64[4]; q[GL] = 1;'
tw TW16 'var l: P3 = GL; var n = *l;'
tw TW17 'if (GL) { two(1); }'
tw TW18 'for (var i = 0; i < two(1); i = i + 1) { two(2); }'
tw TW19 'dfl(1, zz: 2); dfl();'
tw TW20 'var n: Nope = 1;'
tw TW21 'var c = |a| two(a);'
tw TW22 'var n = 1; n.f = 2;'
tw TW23 'switch (GL) { case 1: two(1); default: two(2); }'
tw TW24 'var n: i64 = GL; mk().nope = 1; var u = mk().nope;'
tw TW25 'while (1 == 1) { const K = 2; K = 3; break; }'
tw TW26 'two(1, two(1));'
tw TW27 'for (a = 0 a < 3; a = a + 1) { zz = 1; }'
tw TW28 'var k = sizeof(GL + 1);'
tw TW29 'var c: dyn Nope = GL; two = 4;'
tw TW30 'return GL;'
tw TW31 'mk() = 1; var u = 1 == ;'
tw TW32 'var s = P3 { 1, nope: 2, 3 };'
tw TW33 'var mulh64 = 1;'
tw TW34 'two(GL.nope, GL.nope2); break;'

echo "=== TT: beside a value of T too ==="
# <id> <statement>, in a fn whose x is a TT or a T, b a carrier of it, q a *P3: the statement is on line N of both. `@T` in
# it is that type (the stub's parameter is spelled `Tt`, as wide as TT).
TTH="${TH}struct Bx<U> { v: U; n; }
struct P2 { x; y; }
struct Nest { i: P3; j: P2; k; }
enum Sh: union { Ci(i64); Sq(P3); }
enum E: stack { K(v); N(v); }
enum Col { RED; GREEN = 5; }
struct TT { a; b; f: f64; w: bool; e: Sh; c: Col; o; ar: i64[4]; p: P3; }
impl TT { fn m(self): i64 { return self.a; } fn prr(self): (i64, i64) { return (1, 2); } }
fn Bx_g<U>(self: Bx<U>, k: i64): U { return self.v; }
fn idv<U>(x: U): U { return x; }
fn rr(n): i64 { if (n == 1) { return N(1); } return K(n); }
fn mkb<U>(x: U, n: i64): Bx<U> { var b: Bx<U>; b.v = x; b.n = n; return b; }
fn nz<U>(x: U, n: i64 = 1): i64 { return n; }
fn sh(s: Sh): i64 { return 1; }
fn rr2<A, B>(a: A, k: B) { return K(1); }
fn pk2<A, B>(a: A, k: B): A { return a; }
fn vec_len(v): i64 { return 0; }
fn vec_get(v, i): i64 { return 0; }
var GA: i64[4] = { 1, 2, 3, 4 };
const KK = 9;
"
tt() {
    printf '%sfn p(x: TT, b: Bx<TT>, q: *P3, n: i64): i64 {\n%s\nreturn x.a; }\n%s' "$TTH" "$2" "$MN" | sed 's/@T/TT/g' > "$T/$1p.cyr"
    printf '%sfn g<Tt>(x: Tt, b: Bx<Tt>, q: *P3, n: i64): i64 {\n%s\nreturn x.a; }\n%s' "$TTH" "$2" "$MN" | sed 's/@T/Tt/g' > "$T/$1g.cyr"
    for leg in $LEGS; do
        rows=$((rows + 1))
        cc "$leg" "$T/$1p.cyr" "$T/$1p_$leg"; r1=$RC
        cc "$leg" "$T/$1g.cyr" "$T/$1g_$leg"; r2=$RC
        # cx refuses an undefined callee of the image, where the plain fn's body is
        grep -E '^error' "$T/$1p_$leg.err" | grep -v 'undefined function(s) called' > "$T/$1.want" || true
        grep -E '^error' "$T/$1g_$leg.err" | sed 's/Tt/TT/g' > "$T/$1.got" || true
        if [ "$r1" -eq 0 ] || [ ! -s "$T/$1.want" ]; then echo "  FAIL: $1 $leg: the plain fn is not refused: $2"; fail=$((fail + 1))
        elif [ "$r2" -ne 1 ]; then echo "  FAIL: $1 $leg: rc $r2 for the stub (0: it compiled): $2"; fail=$((fail + 1))
        elif ! cmp -s "$T/$1.want" "$T/$1.got"; then echo "  FAIL: $1 $leg: $2: got $(tr '\n' '|' < "$T/$1.got"), a plain fn's $(tr '\n' '|' < "$T/$1.want")"; fail=$((fail + 1))
        elif [ -s "$T/$1g_$leg" ]; then echo "  FAIL: $1 $leg: refused, but an image was written"; fail=$((fail + 1))
        else echo "  ok: $1 $leg: $2"; fi
    done
}
tt TT1 'var c, d = x.prr(); var c = 1;'
tt TT2 'const M = 2; var M, z = x.prr(); var s: f64, t = x.prr();'
tt TT3 'match x.c { Col.ZZ => { n = 1; } _ => { n = GL; } } if (x.c == Col.ZZ) { n = 1; }'
tt TT4 'match x.e { Sh.Zz(c) => { n = 1; } _ => { n = two(1); } }'
tt TT5 'match x.e { Sh.Sq(c) => { c.nope = 1; } Ci(d) => { d = GL; } }'
tt TT6 'match (x.e) { Sq(c, d) => { n = c.x; } Zz(d) => { two(d); } Ci() => { n = 1; } }'
tt TT7 'match x.a { two(1) => { n = 1; } _ => { continue; } }'
tt TT8 'match n { x.a + two(1) => { two(1); } _ => { zz = 2; } }'
tt TT9 'for v in x.o { var v = 1; var v = 2; n = GL; } for v in x.o { v = GL; two(v); if (n) { continue; } }'
tt TT10 'const K = x.a; const M = n + x.a; const O = 1 / 0 + x.a;'
tt TT11 'const K = sizeof(@T) + zz; const M = sizeof(@T) + GL; const O = offsetof(@T, a) + offsetof(P3, nope);'
tt TT12 'const K = sizeof(@T); K = 5; const K = 2; const M = K + zz; const O = if (sizeof(@T) == 8) { 1 } else { GL };'
tt TT13 '#assert sizeof(P3) == 23, "no"
n = x.a + two(1);
#assert sizeof(P3) == 24
if (x.a) { two(1); }
two(2);
#assert x.a == 1
x.a = two(1);
if (x.a) { #assert 1 == 2 }
n = GL;'
tt TT14 '#assert sizeof(@T) == zz
x.a = two(1);
#assert sizeof(@T) > 0 && 1 == 1 + Col.ZZ, "m"
two(1);
#assert sizeof(P3) == 24 junk
x.a = two(1);'
tt TT15 'break; x.a = two(1); two(1, 2, 3);'
tt TT16 'if (n) { continue; if (x.a) { two(1); } two(1); } n = GL; if (x.a) { break; } two(1);'
tt TT17 'switch (x.a) { case 1: continue; two(1); case 2: x.a; two(1); }'
tt TT18 'var a: F = F { x.f, 5, x.a }; var c: F = F { u: x.f, w: 5, n: GL };
var d: Nest = Nest { GL, P2 { 1, 2 }, x.a };
var h: Nest = Nest { x.p, GL, 1 };
var i: Nest = Nest { k: x.a, zz: 1 };
var j: P3 = P3 { x.a, 1, 2, 3 }; var k: P3 = P3 { x.a, 1 }; var l: P2 = P3 { x.a, 1, 2 };
var m: Bx<i64> = Bx<i64> { x.a, GL }; var o = Bx<@T> { x, GL };
var r = Bx<@T> { x }; var s: P3 = P3 { b, 1, 2 };
var u: P3 = P3 { x.a, zz, two(1) }; tp(P3 { x.a, 1, 2 }); var v: P3 = P3 { x.a 1, 2 };'
tt TT19 'var a: Bx<@T> = GL; var c: Bx<@T> = mk();
var d: *Bx<@T> = GL; b = GL; b = mk();
tp(b); var e: P3 = b; var f: P3; f = b;
var h: Bx<@T> = 5; var i: f64 = b;
var k: bool = b; q.x = b; GL = b;
n += b; n = mkb(x, 1); var l: P3 = mkb(x, 1);
var m: P2 = b;
n = mkb(b, 1).nope; n = mkb(x.a, 1).nope;'
tt TT20 'nz(n: 1, zz: x); nz(x: x, x: x); nz(n: two(1), x: x);
nz(x: x, n: 1, 2); nz(x: b, n: 1, n: 2); n = nz(x: x, n: 1).zz; nz(n: x.a, x: 1, n: 1);'
tt TT21 'n = if (GL) { x.a } else { 1 }; var a = if (b) { x.a } else { 1 };
n = if (n) { x.a } else { GL }; var c = if (n) { x.a } else { GL.nope };
n = if (n) { GL } else { x.a }; two(if (n) { x.a } else { GL }, 1);
n = if (n) { x.a } elif (GL) { x.b } else { x.a };
var d: bool = if (n) { x.w } else { 5 };
n = if (n) { x.a } else { 1; };
n = if (n) { x.a } else { };'
tt TT22 'n, zz = x.prr(); GL, n = x.prr(); var y = x.a; y, y = x.prr(); y, zz = x.prr();
zz, n = x.prr(); n, KK = x.prr(); n, n = x.prr();
x.a, n = x.prr(); n, x.a = x.prr(); x.ar[1], n = pr();'
tt TT23 'n = x.ar[GL]; x.ar[GL] = 1;
n = x.ar[b]; x.ar[two(1)] = x.ar[GL.nope];
n = x.ar[two];'
tt TT24 'store64(n, x.a, GL); store64(x.a, GL); store64(b, x.a);
n = load64(x.a, 1); load64(x.a); n = load64(GL) + x.a;
syscall(1, x.a, GL); n = syscall(x.a, 1, 2, 3, 4, 5, 6, 7);
n = f64_lt(x.f, GL); var a: bool = load64(x.a); n = bitget(x.a, GL, 1);'
tt TT25 'fncall2(&two, x.a); fncall2(&two, x.a, GL);
callptr(&two, x.a); n = callptr(&two, x.a, GL); callptr(&tp, x.a, GL);
callptr(x.a, GL.nope);'
tt TT26 'x.a = P3 { 1, 2, 3 }; x.p = (P3 { 1, 2, 3 }); x.a += P3 { 1, 2, 3 };
x.a = rr(1); var y: @T = rr(1); b.v = rr(1);'
tt TT27 'nofn<i64>(x.a); n = nofn<@T>(x.a, 1);
two<i64>(x.a, 2); two<@T>(x.a, 2);
q.dup<i64>(x.a);'
tt TT28 'x.m()(2); n = x.m()(two(1));
if (x.m()(2)) { n = 1; } two(x.m()(2), 1); x.o(x.m()(2));
x.m() = 5; var y = x.a(1)(2)(3); return x.m()(2);'
tt TT29 'idv<Nope>(x); n = idv<Nope>(x.a);
mkb<Nope>(x, two(1)); zn<Nope>(x);'
tt TT30 'var l: i64[4]; l[x.a] = GL; l[x.a + 1] = GL;
l[two(x.a, 1)] += GL; l[n + x.a] = b;'
tt TT31 'var l: P3 = GL; l += x.a; l -= x.f; b += x;
var a: i64[3]; a = x.a; a += x.a; a = x;
var v: i64[3] = x.a; n = sizeof(@T) + GL.nope;'
tt TT32 'zz = x.a; zy = x; zx += x.a; zw = x.a + 1;
two = x.a; P3 = x.a; KN = x.a;'
tt TT33 'var a1 = 1; var a1 = x.a; var a1 = x; var a1: @T = x; var a1 = (x.a, 2);
var y: @T = x; var y: @T = (x); var y: i64 = x.a; var y: f64 = x.f; var y = (x);
var y: P3 = x.p; var y: Bx<@T> = b; var y: @T[2];'
tt TT34 'sh(Ci(GL)) + x.a;
two(1) + x.a;
two(1) - two(2, x.a, 3); n = GL.nope;
sh(Ci(GL)) x.a;
tp(GL.nope) + x.a;
n = two(1) + x.a 5;
var y = two(1) x.a;
if (two(1) x.a) { return two(1) x.a; }
return GL.nope + x.a x;'
tt TT35 '(two(1)) + x.a;
5 + two(1) + x.a;
!two(1) + x.a;
-two(1) + x.a;'
tt TT36 'zz[two(1) x.a] = 1;
n = zy[1 2] + x.a;
zx.a[two(1) x.a] = 1;
GL[1 2] = x.a;
n = b[1 2] + x.a;
n = two(1)[1 2] + x.a;'
tt TT37 'x.o = (rr2<P3, i64>(GL, n));
var y = 1; var y: @T = (pk2<@T, i64>(x, 1));'
tt TT38 'n = GL.nope x.a;
b.nope x.a;
return GL.nope x.a;'
# 6.8.5: a type-argument list that no `(` or `{` follows, in parentheses (V20)
tt TT39 'n = ((sizeof(Bx<@T>) + 1) * two(1)) - x.a;
n = ((two(sizeof(Bx<@T>), n) ^ idv<i64>(zz)) || n) - x.a;'

echo "=== D: an error beside a value of T ==="
DH="${P}struct Mx { q; }
fn two(a: i64, b: i64): i64 { return a + b; }
fn tp(p: P3): i64 { return p.x; }
"
W="'two' expects 2 arguments, got 1"
dn() { no "$1" "$2" "${DH}$3
$MN" "$4"; }
dn D1 "an argument, a store, a sum" 'fn g<T>(x: T, n: i64): i64 {
    x.m(two(1));
    x.a = two(1);
    n = x.a + two(1);
    n = x + two(1) * 3;
    return n;
}' "${E}7: $W
${E}8: $W
${E}9: $W
${E}10: $W"
dn D2 "a condition, a loop's header" 'fn g<T>(x: T, n: i64): i64 {
    if (x.a > two(1)) { n = 1; }
    while (x.a && two(1)) { n = 1; }
    for (var i: i64 = two(1); i < x.n; i += x.s) { n = 1; }
    for (var i: i64 = 0; i < x.n; i += two(1)) { n = 1; }
    for i in x.a..two(1) { n = 1; }
    return n;
}' "${E}7: $W
${E}8: $W
${E}9: $W
${E}10: $W
${E}11: $W"
dn D3 "an index, a literal's element, a branch" 'fn g<T>(x: T, n: i64): i64 {
    x.a[two(1)] = 1;
    var l: P3 = P3 { x.a, two(1), 3 };
    var u = if (n) { x } else { two(1) };
    var c = |a| x.b + two(a);
    switch (x.k) { case 1: n = two(1); default: n = 2; }
    return n;
}' "${E}7: $W
${E}8: $W
${E}9: $W
${E}10: $W
${E}11: $W"
dn D4 "a place typed by T" 'fn g<T>(x: *T, y: T): T {
    var a: T = two(1);
    *x = two(1);
    y = two(1);
    if (y.b) { return two(1); }
    return *x;
}' "${E}7: $W
${E}8: $W
${E}9: $W
${E}10: $W"
dn D5 "a tuple return with an element of T" 'fn g<T>(x: T): (T, i64) {
    if (x.a) { return (x, two(1)); }
    if (x.b) { return (x, GL); }
    return (x, 2, 3);
}' "${E}7: $W
${E}8:27: 'g' returns struct 'P3' (24 bytes) as a multi-value element - return its pointer, or its fields as elements
${E}9:12: 'g' returns 2 values - return (a, b)"
dn D6 "a plain struct beside it: its own field, a sum, a count" 'fn g<T>(x: T): i64 {
    var l: P3 = GL;
    l.x = x.a;
    l.nope = x.a;
    l += x;
    return tp(x) + tp(x, 1);
}' "${E}9:12: unknown field 'nope' on struct 'P3'
${E}10:10: compound assignment to struct 'l' is refused - a struct value is not an integer or a float (write \`a = a + b\`)
${E}11: 'tp' expects 1 argument, got 2"

echo "=== C: a struct carrier of T ==="
CH="${DH}struct Bx<U> { v: U; n; }
struct Pr<A, B> { a: A; b: B; c: i64; inn: Bx<A>; }
fn mkb<U>(x: U, n: i64): Bx<U> { var b: Bx<U>; b.v = x; b.n = n; return b; }
fn Bx_g<U>(self: Bx<U>, k: i64): U { return self.v; }
"
no C1 "its fields declared without T are plain, through a nested carrier too" "${CH}fn g<T>(b: Bx<T>, p: *Pr<T, i64>): i64 {
    b.v.f = 1;
    b.v = 5;
    b.n = GL;
    b.nope = 1;
    p.inn.v.f = 1;
    p.inn.n = GL;
    p.inn.nope = 1;
    var s: Bx<T> = b;
    s.nope = b.v;
    var c = b;
    c.nope = b.v;
    return 1;
}
$MN" "${E}13:11: cannot assign 'b.n: i64' from 'GL', which is the struct 'P3' - store it through a '*P3' or bind a field
${E}14:12: unknown field 'nope' on struct 'Bx<T>'
${E}16:15: cannot assign 'p.inn.n: i64' from 'GL', which is the struct 'P3' - store it through a '*P3' or bind a field
${E}17:16: unknown field 'nope' on struct 'Bx<T>'
${E}19:12: unknown field 'nope' on struct 'Bx<T>'
${E}21:12: unknown field 'nope' on struct 'Bx<T>'"
no C2 "it is a struct whatever T is" "${CH}fn g<T>(b: Bx<T>, x: T): i64 {
    if (b) { x.a = 1; }
    var i: i64 = b;
    b += 5;
    var c = b[0];
    var d = *b;
    two(b, 1);
    b.g(two(1));
    mkb(x, 1).nope = 1;
    return b;
}
$MN" "${E}11:9: a struct value cannot be used as an integer - 'b' is the struct 'Bx<T>'
${E}12:18: cannot initialise 'i: i64' from 'b', which is the struct 'Bx<T>' - declare 'i: Bx<T>' or bind a field
${E}13:10: compound assignment to struct 'b' is refused - a struct value is not an integer or a float (write \`a = a + b\`)
${E}14:14: cannot subscript 'b': it is not a typed array, a *T or a slice local - declare \`var a: T[N]\` or \`p: *T\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset
${E}15:13: cannot dereference 'b': it is an inline struct value (struct 'Bx<T>'), not a pointer - use 'b' itself, or '&b' for its address
${E}16:9: a struct value cannot be passed to an integer parameter - 'b' is the struct 'Bx<T>', passed to parameter 'a' of 'two'
${E}17: $W
${E}18:20: unknown field 'nope' on struct 'Bx<T>'
${E}19:12: a struct value cannot be returned as i64 - 'b' is the struct 'Bx<T>'"
no C3 "a literal's elements for the fields declared without T" "${CH}fn g<T>(x: T): i64 {
    var a = Bx<T> { x, GL };
    var b = Bx<T> { x, x.a };
    var c = Pr<T, i64> { x, x.a, GL, mkb(x, 1) };
    var d = Pr<i64, T> { GL, x, 1, mkb(1, 1) };
    return b.nope;
}
$MN" "${E}11:24: cannot assign 'n: i64' from 'GL', which is the struct 'P3' - store it through a '*P3' or bind a field
${E}13:34: cannot assign 'c: i64' from 'GL', which is the struct 'P3' - store it through a '*P3' or bind a field
${E}14:26: cannot assign 'a: i64' from 'GL', which is the struct 'P3' - store it through a '*P3' or bind a field
${E}15:18: unknown field 'nope' on struct 'Bx<T>'"

echo "=== G: a call of another generic ==="
GH="${CH}fn idv<U>(x: U): U { return x; }
"
no G1 "its count and its other arguments" "${GH}fn g<T>(x: T): i64 {
    x.a = 1;
    idv(x, 1);
    idv<T>(x, 1);
    mkb(x);
    mkb(x, two(1));
    idv(two(1));
    return 1;
}
$MN" "${E}13: 'idv<T>' expects 1 argument, got 2
${E}14: 'idv<T>' expects 1 argument, got 2
${E}15: 'mkb<T>' expects 2 arguments, got 1
${E}16: $W
${E}17: $W"

G2="${DH}fn bad<U>(x: U): i64 { var q: U = x; return two(q, 1); }
fn via<U>(x: U): i64 { return bad(x); }
"
GE="${E}6:49: a struct value cannot be passed to an integer parameter - 'q' is the struct 'P3', passed to parameter 'a' of 'two'"
no G2 "an instance it alone mints at a type of its own: the instance's error" "${G2}fn g<T>(p: *P3): T { bad(GL); return *p; }
$MN" "$GE"
no G3 "through a chain, from two stubs, beside a value of T: once" "${G2}fn g<T>(p: *P3): T { via(GL); return *p; }
fn h<T>(p: *P3): T { bad(GL); return *p; }
fn k<T>(x: T): i64 { x.a = bad(GL); bad(x); two(1); return bad(x.a); }
$MN" "$GE
${E}10: $W"
GS="a struct value cannot be passed to an integer parameter - 'GL' is the struct 'P3', passed to parameter 'n' of"
no G4 "a struct into its i64 parameter, as into a plain fn's (6.8.2's D4)" "${P}fn w<U>(u: U, n: i64): i64 { return n; }
fn g<T>(x: T): i64 {
    x.x = w(x, GL);
    w(1, GL);
    return w(1, x);
}
$MN" "${E}5:16: $GS 'w<T>'
${E}6:10: $GS 'w'"

echo "=== M: a generic method, an un-inherited trait default ==="
no M1 "a generic method nothing calls" "${DH}impl Mx {
    fn g<T>(self, x: T): i64 { self.nope = x.a; two(1); return self.q; }
}
$MN" "${E}7:42: unknown field 'nope' on struct 'Mx'
${E}7: $W"
no M2 "a trait default no impl inherits: its return, its bool, its counts" "${DH}trait Tr {
    fn a(self): i64;
    fn d(self, k: i64): P3 { self.k = k; return k; }
    fn e(self): bool { return 5; }
    fn f(self): i64 { return self.a() + two(1); }
    fn h(self): (i64, i64) { return 1; }
}
$MN" "${E}8:49: struct-return: identifier is not struct-typed
${E}9:31: cannot return a value that is not a bool from bool fn 'e'
${E}10: $W
${E}11:37: 'h' returns 2 values - return (a, b)"

echo "=== E: once, in order, in the names of the source ==="
no E1 "a stub called at two structs: its instances report, once" "${P}struct P2 { x; y; }
fn two(a: i64, b: i64): i64 { return a + b; }
fn g<T>(x: T): i64 { GL.nope = 1; return x.x; }
fn main(): i64 { var a = P2 { 1, 2 }; return g(a) + g(GL); }
syscall(60, main());
" "${E}5:30: unknown field 'nope' on struct 'P3'"
no E2 "beside syntax errors and another body, in source order" "${DH}fn g<T>(x: T): i64 {
    x.a = two(1);
    var q = ;
    GL.nope = x.a;
    return 1 +;
}
fn h<T>(x: T): i64 { x.a = two(2); return zz; }
$MN" "${E}7: $W
${E}8:13: unexpected ';'
${E}9:13: unknown field 'nope' on struct 'P3'
${E}10:15: unexpected ';'
${E}12: $W
${E}12:43: undefined variable 'zz' (missing include or enum?)"
no E3 "two errors in one statement; one that latches hides the rest, as in a plain fn" "${DH}fn g<T>(x: T): i64 {
    x.m(two(1), two(2));
    x.m(GL.nope, zz);
    x.a = 1 + two(1) + ;
    x.m(GL.nope, GL.nope2);
    return 1;
}
$MN" "${E}7: $W
${E}7: $W
${E}8:16: unknown field 'nope' on struct 'P3'
${E}8:18: undefined variable 'zz' (missing include or enum?)
${E}9: $W
${E}9:24: unexpected ';'
${E}10:16: unknown field 'nope' on struct 'P3'"
no E4 "the fn and its types are spelled as the source has them" "${GH}fn g<T>(x: T, b: Bx<T>): bool {
    var c: Bx<T> = b;
    c.nope = x.a;
    return 5;
}
impl Mx { fn h<T>(self, x: T): bool { x.a = 1; return 7; } }
$MN" "${E}13:12: unknown field 'nope' on struct 'Bx<T>'
${E}14:12: cannot return a value that is not a bool from bool fn 'g'
${E}16:55: cannot return a value that is not a bool from bool fn 'Mx.h'"
no E6 "a malformed statement: what is whole in it, and the token it breaks at" "${DH}fn g<T>(x: T): i64 {
    x.m(two(1), two(2)
    x.a = 1;
    if (x.a == two(1) { x.a = 2; }
    x.a = two(tp(), 1 + );
    return 1;
}
$MN" "${E}7: $W
${E}7: $W
${E}8:5: expected ')', got identifier 'x'
${E}9: $W
${E}9:23: expected ')', got '{'
${E}10: 'tp' expects 1 argument, got 0
${E}10:25: unexpected ')'"
no E7 "one error for a refused annotation, in the second refused body as in the first" "${DH}fn g<T>(x: T): i64 { x.a = 1; var n: Nope = 1; return 1; }
fn h<T>(x: T): i64 {
    x.a = 1;
    var s: Nope = Nope { 1 };
    var t: Nope = GL;
    var u: *Nope = GL;
    return 1;
}
$MN" "${E}6:38: unknown type 'Nope' for variable 'n'
${E}9:12: unknown type 'Nope' for variable 's'
${E}10:12: unknown type 'Nope' for variable 't'
${E}11:13: unknown type 'Nope' as the target of pointer 'u'"
no E8 "a bound refused while a body's syntax is read is still the next body's error, once" "${P}trait Show { fn show(self): i64; }
fn nm<U: Show>(x: U): i64 { return x.show(); }
fn g<T: Show>(x: T): i64 { x.a = 1; return nm(x); }
fn h<T>(x: T): i64 { x.a = 1; return nm(5); }
fn k<T>(x: T): i64 { x.a = 1; return nm(5); }
$MN" "${E}6:41: generic 'nm': its type argument does not implement trait 'Show'"
no E9 "a nested fn, refused where the body is stepped, once" "${DH}fn g<T>(x: T): i64 { fn i1() { return 3; } two(1); if (x.a) { async fn i2() { return 3; } } return x.a; }
$MN" "${E}6:22: fn 'i1' is defined inside fn 'g'; define it at top level
${E}6:63: fn 'i2' is defined inside fn 'g'; define it at top level
${E}6: $W"
ok E5 "--syntax-only judges no type" "${DH}fn g<T>(x: T): i64 { x.a = GL.nope; GL.nope = 1; var b: bool = 5; tp(3); return 1; }
$MN" 3 --syntax-only

no E10 "a body left open: the file's end, and nothing of the check's own tokens after it" "${DH}fn g<T>(x: T, n: i64): i64 {
    match x.a { 1 => { n = 2; }
    return x.a;
}
$MN" "${E}10:1: fn 'main' is defined inside fn 'g'; define it at top level
${E}11:21: expected '}', got end of file
${E}8:5: expected '}', got return"
no E11 "a match arm with no brace: that alone (it ran on to the file's end, and into the check's own tokens)" "${DH}fn g<T>(x: T, n: i64): i64 {
    match x.a { 1 => n = 2; }
    return x.a;
}
$MN" "${E}7:22: expected '{', got identifier 'n'"
# 6.8.6: the callee's head was copied up to its `{` or `;`, looked for past the last token when its `(` has no `)` (139)
cu() {   # <id> <what> <the list as typed> <its errors>
    no "$1" "a call of a generic whose parameter list is not closed: $2" "struct P { a: i64; b: i64; }
struct Bx<T> { v: T; n: i64; }
fn take<U>$3: i64 { return b.n; }
fn f<T>(x: T, b: Bx<P>): i64 { return take<T>(b); }
syscall(60, 0);
" "$4"
}
cu E12 "a ']' for the ')'" "(b: Bx<U>]" "${E}3:20: expected ')', got ']'"
cu E12b "a '.'" "(b: Bx<U>." "${E}3:20: expected ')', got '.'"
cu E12c "a ';'" "(b: Bx<U>;" "${E}3:20: expected ')', got ';'"
cu E12d "a second '('" "((: Bx<U>)" "${E}3:12: expected identifier, got '('
${E}3:36: undefined variable 'b'"

echo "=== B: an if value's branch holds one expression, whatever T is (6.8.4, the user's D7) ==="
BX="an if expression branch"
BS="$BX holds one expression, without ';' - an if statement runs statements"
BP="$BX holds one expression - this one goes on past it"
no B1 "filed (issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md, row 4)" 'fn m<X>(x: X): i64 { var v = if (x.a == 1) { x.b ; } else { 2 }; return 0; }
syscall(60, 0);
' "${E}1:50: $BS"
tt B2 'var a = if (n) { x.b ; } else { 2 };
var c = if (x.a == 1) { x.m() ; } else { 2 };
var d = if (x.a == 1) { 2 } else { (x.b) ; };
var e = if (n) { 1 } elif (x.a) { x.b + 1 ; } else { 2 };
var f = if (n) { x.b ; 5 } else { 2 };
var h = if (n) { x.b ; ; } else { 2 };
var i = if (n) { ; x.b } else { 2 };'
tt B3 'var a = if (n) { x.b 5 } else { 2 };
var c = if (n) { x.b, 5 } else { 2 };
var d = if (n) { x.b = 3 } else { 2 };
var e = if (n) { x.b += 1 } else { 2 };
var f = if (n) { return x.b; } else { 2 };
var h = if (n) { var k = x.b; } else { 2 };
var i = if (n) { { x.b } } else { 2 };
var j = if (x.a) { } else { x.b };
var k = if (x.a) { x.b };
var l = if (n) { x.b as i64 } else { 2 };'
tt B4 'n = if (n) { x.b ; } else { 2 };
two(if (n) { x.b ; } else { 2 }, 1);
n = 1 + if (n) { if (x.a) { x.b ; } else { 3 } } else { 2 };
if (if (n) { x.b ; } else { 2 }) { n = 1; }
while (if (n) { x.b ; } else { 2 }) { n = 1; }
for (var i = if (n) { x.b ; } else { 2 }; i < 2; i = i + 1) { n = i; }
for (var i = 1; i < if (n) { x.b 5 } else { 2 }; i = i + 1) { n = i; }
for (var i = 1; i < 2; i = if (n) { x.b ; } else { 2 }) { n = i; }
for i in 0..if (n) { x.b ; } else { 2 } { n = i; }
match if (n) { x.b ; } else { 2 } { 1 => { n = 1; } _ => { n = 2; } }
switch (n) { case 1: n = if (n) { x.b ; } else { 2 }; }
match n { 1 => { n = if (n) { x.b ; } else { 2 }; } _ => { n = 1; } }
defer { n = if (n) { x.b ; } else { 2 }; }
n = GA[if (n) { x.b ; } else { 2 }];
x.a = if (n) { x.b ; } else { 2 };
var s = P2 { if (n) { x.b ; } else { 2 }, 1 };
return if (n) { x.b ; } else { 2 };'
# `h[0]` of an `h: *T` is an instance's to judge: the read's refusal of it is not said, and hid what stands after it.
no B5 "after a refusal the body's reading keeps silent" 'fn f<T>(x: T, h: *T, n: i64): i64 {
    var a = if (n) { h[0] ; } else { 1 };
    var b = if (n) { h[0] 5 } else { 1 };
    var c = if (h[0]) { x.a ; } else { 1 };
    var d = if (n) { h[0] } else { x.a = 1 };
    var e = x.m(h[0], if (n) { return 1; } else { 1 });
    var g = if (h[0]) { } else { 1 };
    var i = if (n) { h[0] };
    var j = if (n) { h[0] } else 5;
    var k = if (h[0]) { 1 } elif n n) { 3 } else { 2 };
    var l = if (h[0] 5) { 1 } else { 2 };
    return x.a;
}
'"$MN" "${E}2:27: $BS
${E}3:27: $BP
${E}4:29: $BS
${E}5:36: $BX holds a value, not an assignment
${E}6:32: $BX takes one expression, not a statement - an if statement runs statements
${E}7:25: $BX needs a value
${E}8:28: an if expression needs an else - its value must come from every path
${E}9:34: expected '{', got number 5
${E}10:34: expected '(', got identifier 'n'
${E}11:22: expected ')', got number 5"
no B6 "a branch with an error of its own has that one" 'fn f<T>(x: T, n: i64): i64 { var a = if (n) { [x.a, 2] ; } else { 1 }; return x.a; }
'"$MN" "${E}1:47: unexpected '['"
no B7 "a const context's: a case label, a const, an array's size, an #assert" 'const KK = 2;
fn f<T>(x: T, n: i64): i64 {
    switch (n) { case if (sizeof(T) == 8) { 1 ; } else { 2 }: n = 1; }
    switch (n) { case if (KK == 1) { 1 } else { ; sizeof(T) }: n = 1; }
    switch (n) { case if (KK == 1) { sizeof(T) += 1 } else { 1 }: n = 1; }
    switch (n) { case if (KK == 1) { return 1; } else { sizeof(T) }: n = 1; }
    switch (n) { case if (sizeof(T) == 1) { } else { 1 }: n = 1; }
    switch (n) { case if (sizeof(T) == 1) { 1 }: n = 1; }
    return x.a;
}
fn g<T>(x: T): i64 { const C = if (KK == 1) { 1 } else { sizeof(T) ; }; return x.a; }
fn h<T>(x: T): i64 { var a: i64[if (KK == 1) { sizeof(T) ; } else { 1 }]; return x.a; }
fn k<T>(x: T): i64 {
    #assert if (KK == 1) { offsetof(T, a) x.a } else { 1 }, "m"
    return x.a;
}
'"$MN" "${E}3:47: $BS
${E}4:49: $BS
${E}5:38: $BX holds a value, not an assignment
${E}6:38: $BX takes one expression, not a statement - an if statement runs statements
${E}7:45: $BX needs a value
${E}8:48: an if expression needs an else - its value must come from every path
${E}11:68: $BS
${E}12:58: $BS
${E}14:43: expected '}', got identifier 'x'"
# B8's program has the struct table's whole number of structs, its Q and R among them, which the compiler gives
# (CYRIUS_STATS=1): with no room for the check's own, a body is read for its shapes alone (`# mutant:` M-B5, M-B8). 1,010
# written here left the check its room from 6.8.9 on, where the table holds 2,047 (1,024 before). CHANGELOG [6.8.9]
SMAX=$(printf 'syscall(60, 0);\n' | CYRIUS_STATS=1 timeout 60 "$CC" 2>&1 > /dev/null | sed -n 's|^ *structs: *[0-9]* / \([0-9][0-9]*\)$|\1|p') || true
[ "${SMAX:-0}" -ge 1000 ] || { echo "  FAIL: B8: the compiler does not say how many structs it holds: '$SMAX'"; fail=$((fail + 1)); SMAX=1000; }
no B8 "a trait default, a generic method, a bounded generic, a generic called at two types: once each; a full struct table" "$(awk -v n="$SMAX" 'BEGIN { for (i = 1; i < n - 1; i++) printf "struct S%d { a; } ", i }')
"'struct Q { k; }
struct R { a; b; }
trait Sh { fn show(self): i64; }
trait Dt { fn d(self): i64 { return if (self.a) { self.b ; } else { 2 }; } }
impl Q { fn m<T>(self, x: T): i64 { return if (self.k) { x.b ; } else { 2 }; } }
fn b<T: Sh>(x: T): i64 { return if (x.show()) { x.show() ; } else { 2 }; }
fn e<T>(x: T): i64 { return if (x.a) { } else { x.b }; }
fn k<T>(x: T): i64 { const C = if (1 == 1) { sizeof(T) ; } else { 1 }; #assert if (1 == 1) { offsetof(T, a) x.a } else { 1 }, "m"
    return x.a; }
fn c<T>(x: T): i64 { return if (x.a) { x.a ; } else { 2 }; }
fn t(): i64 { var q = S1 { 1 }; var r = R { 1, 2 }; return c(q) + c(r); }
'"$MN" "${E}11:44: $BS
${E}5:58: $BS
${E}6:62: $BS
${E}7:58: $BS
${E}8:40: $BX needs a value
${E}9:56: $BS
${E}9:109: expected '}', got identifier 'x'"
# a `match` arm's and a `case` label's own `if` value: its braces are not the body's
tt B10 'switch (x.a) { case if (1 == 1) { dfl(1, b: 2) } else { 2 }: n = GL; default: n = 1; }
match n { if (n) { x.a } else { 2 } => { n = GL; } _ => { n = GL; } }
match n { if (n) { x.b ; } else { 2 } => { n = GL; } x.a x.b => { n = GL; } _ => { n = GL; } }
switch (n) { case (1: n = GL; case 2: n = x.a; default: n = GL; }
var e: Sh = Ci(1);
match e { if (n) { x.a ; } else { 2 } => { n = GL; } Ci(k) => { n = GL; } _ => { n = 1; } }'
# 6.8.6: a label with no `:`, and an operator with no value behind it
tt B10a 'switch (n) { case 5 { n = 1; } case 6: n = 2; default { n = 3; } }
switch (n) { case offsetof(@T, a) { n = 1; } case 6: n = 2; case 7 }
switch (n) { case offsetof(@T, a) n = 1; case 6: n = 2; }
var c: bool = 5;'
tt B10b 'switch (n) { case offsetof(@T, a) * : n = 1; case 6: n = GL; }
switch (n) { case 1, offsetof(@T, b) + , 72: n = GL; }
var c: bool = 5;'
# a refused const expression is stepped whole, and a T's size, refused quietly, hides nothing else in it
tt B11 'var a = x.b;
const K = if (sizeof(@T) == 8) { offsetof(@T, a) } else { 2 };
var c: bool = 5;
const L = if (sizeof(@T) == 8) { offsetof(@T, a) } else { zz };
const M = offsetof(@T, a) + dfl(1, b: a);
#assert offsetof(@T, a) >= x.a, "m";
switch (n) { case offsetof(@T, a) + zz: n = 1; case 70: n = 2; }
switch (n) { case 1, offsetof(@T, a) + zz: n = 1; case 70: n = 2; }
switch (n) { case offsetof(@T, a) + zz, 70: n = x.b +; }
const P = offsetof(@T, a) + x.b;
const N = offsetof(@T, a) 5;
var d: bool = 5;'
tt B12 'var a: i64[if (sizeof(@T) == 8) { offsetof(@T, b) } else { 2 }];
var c: bool = 5;
const K = if (sizeof(@T) == 8) { zz } else { 2 };
var d: i64[8 + offsetof(@T, b) + n];
var e: bool = 5;'
# a fn-local array takes no list, whatever is in it
tt B13 'var a: i64[2] = { if (n) { x.a 5 } else { 2 }, 1 };
var c[2] = { if (n) { x.a ; } else { x.b } };
var d: i64[2] = x.a +;
var e: @T[2] = { x.a = 3 };
var f: i64[2] = { x.a };'
# a tuple literal under a type that is no tuple whatever T is; under a bare T it is each instance's
tt B14 'var g: *@T = (1, 2);
var h: [@T] = ((1, 2, 3));
var i: Vec<@T> = (x.a, 2);
var j: slice<@T> = (1, 2);
var k: i64 = (x.a, 2);
var l: *fn(@T): i64 = (1, 2);'
ok B15 "a tuple literal under a bare T" 'struct TT { a; b; }
fn f<T>(x: T): i64 { var y: T = (1, 2); return x.a; }
syscall(60, 9);
' 9
# a `for` header's init that breaks after a value of T: what was whole of it is checked, without the `for (` before it
tt B16 'for (n = x.a 5; n < 2; n = n + 1) { n = 3; }
var g: bool = 5;
for (n = x.a; n < 2; n = x.a 5) { n = 4; }
var h: bool = 5;'
# a syntax error after a refusal the read keeps silent, in every statement (the first as the review filed it)
no B17 "a syntax error after a value of T's element: said, wherever it is" 'fn two(a: i64, b: i64): i64 { return a + b; } fn g<T>(x: T, h: *T): i64 { var v = h[0] 5; return x.a; } fn k<T>(x: T): i64 { var a, b = two(x.a +, 1); return x.a; } syscall(60, 0);
' "${E}1:88: expected ';', got number 5
${E}1:146: unexpected ','"
no B18 "... in a store, a call, a subscript, a head, a return, after another error" 'fn two(a: i64, b: i64): i64 { return a + b; }
fn f<T>(x: T, h: *T, n: i64): i64 {
    n = h[0] + ;
    two(h[0] 1);
    var a, b = two(h[0] +, 1);
    n = h[0 ;
    h[0] = 1 2;
    if (h[0] { n = 1; }
    while (h[0]) n = 1;
    for (n = h[0] 5; n < 2; n = n + 1) { n = 3; }
    var y: T;
    n = h[0]; var z: T;
    return x.a + h[0] 5;
}
syscall(60, 0);
' "${E}3:16: unexpected ';'
${E}4:14: expected ')', got number 1
${E}5:26: unexpected ','
${E}6:13: expected ']', got ';'
${E}7:14: expected ';', got number 2
${E}8:14: expected ')', got '{'
${E}9:18: expected '{', got identifier 'n'
${E}10:19: expected ';', got number 5
${E}13:23: expected ';', got number 5"
# a literal in parentheses: the check looked for the `(` of a call after its type arguments, past the end of its copy (139)
tt B19 'match (Bx<@T> { x, 1 }) { 1 => { n = 1; } _ => { n = 2; } }
match ((Bx<@T> { v: x, n: 1 })) { 1 => { n = x.a; } _ => { n = 2; } }
var c, d = ((Bx<@T> { x, 1 }), 1);
var e: bool = 5;'
# a struct literal in an arm's pattern is refused where it stands and nothing in it is read, whatever T is: the check
# declared it in front of the match, so each of these compiled; the parsed copy keeps the refusals beside it
tt B20 'match n { Bx<@T> { x, 1 } => { n = 1; } Bx<@T> { v: x, n: zz } => { n = 1; } Bx<@T> { } => { n = 1; } _ => { n = GL; } }
match x.a { (Bx<@T> { x, 1 }) => { n = 1; } Bx<@T> { Bx<@T> { x, 1 }, 1 }.n => { n = 2; } _ => { n = 3; } }
match n { 1 + Bx<@T> { x, 1 } + P3 { x.a, 2, 3 } => { n = 1; } idv(Bx<@T> { two(1), x.b }) => { n = 1; } _ => { n = 2; } }
match n { GA[Bx<@T> { x, 1 }] => { n = 1; } if (n) { 3 + Bx<@T> { x, 1 } } else { x.a } => { n = 1; } _ => { n = 2; } }
match n { Bx<@T> { x, 1 } if (n) => { n = 1; } x.a && Bx<@T> { x, 1 } => { n = 1; } _ => { n = 2; } }
match n { Ci(Bx<@T> { x, 1 }) => { n = 1; } Sh.Ci(Bx<@T> { x, 1 }) => { n = 1; } K(P2 { x.a, 1 }) => { n = 1; } _ => { n = 2; } }
match n { 1 => { match n { Bx<@T> { x, 1 } => { n = GL; } _ => { n = 1; } } } _ => { n = 2; } }'
# ... CALL: 6 when nothing calls it, else the call that gives 6
B21='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct Bx<U> { v: U; n; }
fn f<T>(x: T, n: i64): i64 {
    match n { callptr(|k| { var p: T = Bx<i64> { 1, 2 }; return k + p.n; }, x.n) => { n = 1; } _ => { n = 2; } }
    match n { x.n => { var q: T = Bx<i64> { 4, 1 }; n = q.v; } _ => { var r: T = Bx<i64> { 6, 1 }; n = r.v; } }
    return n;
}
fn main(): i64 { var t: Bx<i64> = Bx<i64> { 9, 4 }; return CALL; }
syscall(60, main());
'
ok B21 "a literal in a closure of an arm's pattern, and in an arm's body" "$(printf '%s' "$B21" | sed 's/CALL/6/')" 6
ok B21c "... called" "$(printf '%s' "$B21" | sed 's/CALL/f(t, 0)/')" 6
ok B9 "the branches an instance may satisfy, called and not" 'struct TT { a; b; o; ar: i64[4]; }
const fn kf(m: i64, n: i64): i64 { return n; }
struct Bx<U> { v: U; n; }
impl TT { fn m(self, k: i64): i64 { return k; } fn gm<U>(self, k: U): i64 { return 5; } }
fn idv<U>(x: U): U { return x; }
fn f<T>(x: T, h: *T, b: Bx<T>, n: i64): i64 {
    var a = if (n) { x.gm<i64>(1) } else { h.a }; var c = if (h[0]) { h[1] } elif (h[n]) { h[2] } else { h[3] + 1 };
    var d = if (n) { x.m(if (n) { x.a } else { 3 }) } else { x.o(1).z }; var e = if (x.a) { b.v.a } else { idv<T>(x).a };
    var g = if (n) { x.a < x.b && n > (x.b) } else { !x.a }; var i = if (n) { x } else { *h }; var j = if (n) { x.gm<Bx<i64>>(b) } else { x.ar[x.a] };
    const K = if (sizeof(T) == 8) { offsetof(T, a) } else { sizeof(T) + 1 }; switch (n) { case if (sizeof(T) == 8) { 1 } else { 2 }: n = 1; }
    for (var k = if (n) { x.a } else { 2 }; k < if (n) { x.b } else { 2 }; k = if (n) { k + 1 } else { 9 }) { n = k; }
    match n { if (n) { x.a } else { 2 } => { n = 1; } 1 + if (x.a) { 1 } elif (n) { x.b } else { 3 } => { n = 2; } (if (n) { x.a } else { 2 }) => { n = 3; } x.m(if (n) { x.a } else { 3 }) => { n = 4; } _ => { n = 5; } }
    return x.a + (if (n) { |k| k + x.b } else { 2 });
}
fn u<T>(x: T, n: i64): i64 { switch (n) { case kf(1, n: 2): n = x.a; default: n = 1; }
    var a = x.b; const K = kf(m: offsetof(T, a), n: 1); var c: i64[8 + kf(m: sizeof(T), n: K)];
    switch (n) { case 90 + sizeof(T) * K: const M = 2; n = M + x.b; } return 3; }
trait Dn { fn dn(self, n: i64): i64 { match n { if (n) { self.a } else { 2 } => { return 1; } _ => { return 2; } } return 3; } }
fn w<T>(x: T, n: i64): i64 {
    var a = if (n) { x.gm<i64>(1) } else { 2 }; for (var k = if (n) { x.a } else { 2 }; k < 3; k = k + 1) { a = a + 1; }
    match n { if (x.a) { 7 } else { x.b } => { a = 0; } if (n) { x.a } else { 2 } => { a = a + 0; } _ => { a = 0; } }
    return a + if (x.a == 1) { x.b } else { 9 } + if (x.a == 2) { 9 } else { x.m(x.b) };
}
fn main(): i64 { var t: TT; t.a = 1; t.b = 20; return w(t, 1); }
syscall(60, main());
' 47

echo "=== V: what an instance may satisfy compiles ==="
VH='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fnptr.cyr"
include "lib/simd.cyr"
struct P3 { x; y; z; }
struct F { u: f64; w: bool; n; s: Str; }
struct Bx<U> { v: U; n; }
struct Pr<A, B> { a: A; b: B; c: i64; inn: Bx<A>; }
enum Sh: union { Ci(i64); Sq(P3); }
enum E: stack { K(v); N(v); }
trait Show { fn show(self): i64; fn pair(self): (i64, i64); }
var GL: P3 = P3 { 7, 8, 9 };
fn two(a: i64, b: i64): i64 { return a + b; }
fn pr(): (i64, i64) { return (1, 2); }
fn idv<U>(x: U): U { return x; }
fn mkb<U>(x: U, n: i64): Bx<U> { var b: Bx<U>; b.v = x; b.n = n; return b; }
fn Bx_g<U>(self: Bx<U>, k: i64): U { return self.v; }
fn wr<U>(p: *U, x: U): i64 { *p = x; return 0; }
fn tp(p: P3): i64 { return p.x; }
fn rr(n): i64 { if (n == 1) { return N(1); } return K(n); }
fn w(a, b): i64 { return 1; }
fn w_str(s): i64 { return 2; }
'
ok V1 "statements over a T" "${VH}fn g<T: Show>(x: T, p: *T, b: Bx<T>, q: *Bx<T>, n: i64, cb: *fn(T): i64): T {
    var y: T = x; y = x; y.fld = 5; y.fld += x.g;
    x.show(); var s = x.show() + x.f * 2; s = s + 1;
    *p = x; p[1] = x; var k = *p; k.a = p.a;
    b.v = x; b.n = 4; b.n += 3; b.v.k = 1; q.v = x; q.n = b.n;
    var bb: Bx<T> = b; bb = b; var bc = b; bc.v = x; bc.v.k = 1; bc = mkb(x, 3); var bd = mkb(x, 3); bd.v.k = 1; bd.n = 1;
    var be = Bx<T> { x, 1 }; be.v.k = 2; var bf: Bx<T> = Bx<T> { x, n }; b.g(1).k = 1; bf.g(two(1, 2));
    wr(p, x); wr<T>(p, x); idv(x).show(); tp(x); tp(x.a); two(x, x.b);
    if (x) { n = 1; } elif (x.a > 3 && n < 4) { n = 2; } else { n = 3; }
    while (x.a < n || !x.ok) { n -= 1; if (n < 0) { break; } continue; }
    for (var i: i64 = 0; i < x.n; i += x.step) { n += x.a[i]; }
    for v in x { n += v; } for v in x.a..x.b { n += v; }
    switch (x.k) { case 1: n = 1; default: n = 3; }
    match x { Ci(c) => { n = c; } _ => { n = 1; } }
    var l: P3 = P3 { x.a, 2, 3 }; var f: F = F { u: x.f, w: x.b, n: x, s: x.s };
    var c1 = |a| a + x.a; var c2 = |a| { var t = x; t.a = a; return t.a; }; n = c1(x) + cb(x) + callptr(c1, x);
    var e1 = if (x.a > 1) { x } else { *p }; var ar: T[4]; ar[0] = x; var ai: i64[4]; ai[x] = x.a;
    var fl: f64 = x.f + 1.5; fl += x.f; var bo: bool = x.a > 3; bo = !x.b; var st: Str = x.s;
    var a1, a2 = x.pair(); a1.x = 3; a1, a2 = pr(); for (n = 0; n < 1; a1, a2 = x.pair()) { n = 1; }
    n = sizeof(T) + offsetof(T, a) + load64(p + 8); GL = x; GL.x = x.a; if (x == y) { return y; }
    defer { x.show(); } secret var key[32]; store8(&key, x.a);
    return x;
}
trait Df { fn a1(self): i64; fn d1(self, k: i64): i64 { var t = self.k; self.k = t + k; return self.a1() + t; } }
$MN" 3
ok V2 "a local whose shape follows T; a T returned through a struct, a pair, a vector" "${VH}fn a1<T>(x: T): i64 { var h: T = x; var a: P3 = idv(h); var k: i64 = a; x.f = 1; return k >> 56; }
fn a2<T>(x: T, z): T { x.f = 1; if (z == 1) { return rr(3) + 1; } return 4; }
fn a6<T>(x: T): T { x.f = 1; return (rr(4)); }
fn a3<T>(x: T): T { var v: f64v2 = x.v; v = f64v2_add(&v, &v); v = f64v2_add(x.v, x.v); return v; }
fn a4<T>(x: *T): i64 { var a: T; var r: f64v2 = f64v2_add(&a, &a); return x.f; }
fn a5<T>(x: T): i64 { x.f = 1; var s: T = x; w(s); return w(x); }
$MN" 3
ok V3 "a comparison is no type list, a named argument is its parameter's, a bound may hold" "${VH}fn nm<U: Show>(x: U, n = 1): i64 { return n; }
fn a1<T: Show>(v: T, b: Bx<T>, a, c): i64 { nm(v.y); return two(v.y < a, c > (1)) + nm(n: 1, x: v) + nm(v); }
$MN" 3
ok V4 "a rule about T itself is no error of the body: a scalar's *T, a struct's arithmetic" "${VH}fn a1<T>(x: T, p: *T): i64 { var a: T[2]; var y = a[1]; x.f = 1; return *p + x * 2 + (x >> 1); }
fn a2<T>(p: *T, q: *T): i64 { p.f = 1; var i: i32 = *p; if (*p) { return p[1] - 1; } return p - q; }
$MN" 3

ok V5 "a destructure of a T's call names a variable of an outer block again" "${VH}fn a1<T: Show>(x: T): i64 { var q, r = x.pair(); var n = 0; { var q, s = x.pair(); n = q + s; } var _, v = x.pair(); { var _, w = x.pair(); n = n + w; } return q + r + v + n; }
fn a2<T: Show>(x: T): i64 { var q = 1; var n = 0; { var q, s = x.pair(); n = q + s; } var err = x.a; { var v, err = x.pair(); n = n + v + err; } { var x, e = x.pair(); n = n + e + x; } return q + err + n; }
$MN" 3

ok V6 "a variant, qualified or not, in a match over a T's value binds its payload; the arms' other forms" "${VH}fn a1<T>(x: T, e: Sh): i64 { match (x.e) { Sh.Ci(c) => { return c; } Sh.Sq(s) => { s.x = 1; return s.y + tp(*s); } } match e { Sh.Ci(c) => { return c + x.a; } _ => { } } return x.a; }
fn a2<T>(x: T): i64 { match x { Sq(c) => { c.x = 1; return c.y; } Ci => { return 1; } } match x.e { Sq(_) => { return 2; } _ => { } } return x.a; }
fn a3<T>(x: T, n): i64 { match x.a { 1 => { n = 2; } two(x.b, 1) => { n = 3; } x.b => { n = 4; } P3_x => { n = 5; } _ => { while (n) { break; } break; } } match x.e.tag { Ci => { n = 1; } Sq => { n = 2; } } return n; }
var P3_x = 5;
$MN" 3

ok V7 "a walk of a T's vec whose body declares its variable's name again" "${VH}fn a1<T>(x: T, n): i64 { for v in x.o { var v = 1; n = v; } for v in x.o { var v = v; n = v; if (n) { continue; } break; } return n; }
$MN" 3

RP=$(awk 'BEGIN { for (i = 0; i < 130; i++) print "match x.a { 1 => { x.b = 3; } 2 => { x.a = 2; } 3 => { x.c = 2; } _ => { x.b = 1; } }"; for (i = 0; i < 1100; i++) print "x.ar[n] = 1;" }')
ok V8 "a body with fewer jumps than x86's table holds, whatever its copy has" "struct TT { a; b; c; ar: i64[4]; }
fn g<T>(x: T, n: i64): i64 {
$RP
return x.a; }
$MN" 3
ok V9 "a const whose value follows T" "${VH}fn a1<T>(x: T, n: i64): i64 {
    const Q = sizeof(T); var a: i64[Q]; a[0] = Q; const R = Q * 2 + offsetof(T, a); n = R;
    const O = if (sizeof(T) == 8) { 1 } else { 2 }; const D = 100 / (sizeof(T) - 8); n = O + D;
    return n;
}
$MN" 3
ok V10 "an #assert without a ';', and one of a size that follows T" "${VH}fn a1<T>(x: T, n: i64): i64 {
#assert sizeof(T) == 3, \"m\"
    x.a = 1;
    #assert sizeof(P3) == 24
    if (x.a) { n = 1; }
    #assert 100 / (sizeof(T) - 8) > 1 \"m\"
    #assert offsetof(T, a) == 0; x.b = 2;
    return n;
}
$MN" 3
FL='fn g<T>(x: T, n: i64): i64 {
    var f: *fn(i64, i64): i64 = &two;
    if (n) { var h: *fn(i64, i64): i64 = f; n = callptr(h, 1, 2); }
    var c = |a| { var q: *fn(i64, i64): i64 = &two; return callptr(q, a, 2); };
    return x.x + n + callptr(f, 1, 1);
}
'
ok V11 "a local declared '*fn(..)' is no nested fn" "${DH}${FL}$MN" 3
ok V12 "... in a generic called at a struct alone" "${DH}${FL}syscall(60, g(GL, 1));
" 12
ok V13 "a literal whose elements are values of T, whole or a nested struct's leaves" "${VH}struct P2 { x; y; }
struct Nest { i: P3; j: P2; k; }
fn a1<T>(x: T, b: Bx<T>): i64 {
    var a: Nest = Nest { x.p, x.q, x.k }; var c: Nest = Nest { x.p, 4, 5, 1 }; var d: Nest = Nest { 1, 2, 3, x.a, 5, x.k };
    var f: Nest = Nest { x.a, x.b, x.c, x.q, x.k };
    var i: F = F { x.f, x.w, x.a, x.s }; var j: F = F { s: x.s, n: x.a, w: x.w, u: x.f }; var k: P3 = P3 { x.a, x.b, 5 };
    var l: Bx<P2> = Bx<P2> { x.a, x.b, 5 }; var m = Bx<T> { x, 5 }; var o = Pr<T, i64> { x, 1, 2, b }; var r = Bx<T> { n: 1, v: x };
    return a.k + c.k + d.k + f.k + i.n + j.n + k.z + l.n + m.n + o.c + r.n;
}
$MN" 3
ok V14 "a carrier beside a value of the same generic struct at a type of the program" "${VH}struct Hb { b: Bx<P3>; n; }
var GB: Bx<P3> = Bx<P3> { GL, 1 };
fn tb(b: Bx<P3>): i64 { return b.n; }
fn a1<T>(x: T, b: Bx<T>, n: i64): Bx<T> {
    x.x = 1; var a: Bx<T> = GB; a = GB; b = mkb(GL, 1); GB = b; tb(b); tb(mkb(x, 1)); tb(mkb(x.dup(), 1));
    var c: *Bx<T> = &GB; var d = mkb(x, 1); d = GB; tb(d); var e = mkb(x.p, 1); e.v.x = x.x; e = mkb(GL, x.x); tb(e);
    var f: Bx<Bx<T>> = mkb(GB, 1); f = mkb(b, 1); f.v = GB; f.v.v.x = 1; var h: Hb = Hb { b, 1 }; h.b = b; b = h.b;
    if (n) { return GB; }
    return b;
}
fn a2<T, U>(x: T, y: U, p: Pr<T, U>): i64 { x.x = 1; var a: Pr<P3, i64> = p; p = a; p.inn = GB; tb(p.inn); return a.c; }
$MN" 3
# 6.8.6: P4 is right for T and stands in no other place; for two parameters P2 and P3 are, at once.
ok V14b "... that is its second type argument, or one inside another" "${VH}struct P2 { x; y; } struct P4 { x; y; z; w; }
fn a1<T>(x: T, b: Pr<P2, P4>): i64 { var r: Pr<P2, T>; r = b; return x.a; }
fn a2<T, U>(x: T, y: U, b: Pr<Bx<P2>, P3>): i64 { var r: Pr<Bx<T>, U>; r = b; return x.a; }
$MN" 3
ok V15 "an if value beside T's, a tuple, a builtin's and a pointer's call, an index, a pair's targets" "${VH}fn a1<T>(x: T, p: *T, q: *P3, n: i64, cb: *fn(T): T): i64 {
    x.t = (1, 2); x.t = (two(1, 2), |a, c| a + c); x.a = pr(); var w: bool = true; w, n = x.pair(); var y = x; y, n = x.pair(); n, y = pr();
    n = if (n) { x.a } else { 2 }; tp(if (n) { x.o } else { 5 }); var l: *P3 = if (n) { x.o } else { q }; q = if (n) { 0 } else { x.o };
    w = if (n) { x.w } else { true }; var f: f64 = if (n) { x.f } else { 2.0 }; var r = if (n) { x.o } else { 0 }; r.x = 1; r = (if (x.a) { x.o } else { 1 }).z;
    x.ar[n] = 1; x.ar[|a| a] = x.ar[if (n) { 1 } else { x.a }]; x.v[n + 1] = 1.0;
    store64(p, x.a); store64(&x, 5); f64v_add(p, x.o, q, 2); f = f64_add(x.f, 1.0) + f64_from(x.a); w = f64_lt(x.f, 1.0); syscall(1, x.a, x.b, 4);
    n = callptr(&two, x.a, n) + fncall1(cb, x) + callptr(cb, x) + fncall1(&tp, x) + callptr(x.o, GL); callptr(cb, x).y = 1; var h = callptr(&pr);
    return x.o(1).z(3) + load64(p + n);
}
$MN" 3
ok V16 "calls of generics with two type parameters, one of them T: the callee's body is an instance's" 'struct P3 { x; y; z; }
struct Pr<A, B> { a: A; b: B; c; }
fn ay<A, B>(a: A, n: B): i64 { return a.y + n; }
fn by<A, B>(n: A, b: B): i64 { return b.y + n; }
fn ab<A, B>(p: *A, b: B): i64 { return p.z + b.y; }
fn mp<A, B>(a: A, b: B): Pr<A, B> { var r: Pr<A, B>; r.a = a; r.b = b; r.c = 1; return r; }
fn pa<A, B>(p: Pr<A, B>): i64 { return p.a.y + p.c; }
impl P3 { fn gm<A, B>(self, a: A, b: B): i64 { return a.y + b + self.x; } }
fn g<T>(x: T, p: *T, q: P3, n: i64): i64 {
    n = ay(x, 1) + ay(x, n) + ay<T, i64>(x, 2) + by(1, x) + by(n, x) + ab(p, x) + ab(p, q) + ab(&q, x) + ay(x.o, 1) + by(1, x.o);
    var r = mp(x, 1); var s: Pr<i64, T> = mp(1, x); r.a = x; s.b = x; n = r.b + s.a + r.c + pa(r) + pa(mp(x, 2)) + q.gm(x, 1) + q.gm<T, i64>(x, 1);
    return n;
}
fn main(): i64 { return 3; }
syscall(60, main());
' 3
ok V17 "an if value of a T's pointer and another's into a struct or pointer parameter; a call with two type arguments in parentheses" 'struct P3 { x; y; z; }
struct Bx<U> { v: U; n; }
var GL: P3 = P3 { 1, 2, 3 };
fn tp(p: P3): i64 { return p.x; }
fn tpp(p: *P3): i64 { return p.x; }
fn pick<A, B>(a: A, b: B): A { return a; }
fn g<T>(x: T, p: *T, q: *P3, b: Bx<i64>, n: i64): i64 {
    n = tp(if (n) { p } else { q }) + tp(if (n) { q } else { p }) + tpp(if (n) { x.o } else { q }) + tpp((if (n) { q } else { x.o }));
    n = tp(if (n) { if (n) { q } else { p } } else { q }) + tpp(if (n) { q } elif (n == 2) { q } else { p });
    x.f = (pick<P3, i64>(GL, 1)); x.f = (pick<P3, i64>(GL, 1), 2); x = (pick<P3, i64>(GL, 1)); *p = ((pick<P3, i64>(GL, 1)));
    var y: T = (pick<P3, i64>(GL, 1)); x.g = (n < 2, n > (3)); x.f = (pick<P3, Bx<i64>>(GL, b), 2); x.f = (pick<Bx<i64>, i64>(b, 1));
    return y.x;
}
fn h<T>(x: T): T { x.y = 1; return (pick<P3, i64>(GL, 1)); }
fn main(): i64 { return 3; }
syscall(60, main());
' 3

# 6.8.6: ... and the other branch is judged on its own, as a plain fn's is: a `*P2` is no P3 at any T. It passed, here and in
# a plain fn (the user's D1, agent default a7: tests/gates/frontend/struct_pointer_store_refused.sh T1).
no V17b "an if value of a T's pointer and another struct's: that branch" 'struct P3 { x; y; z; }
struct P2 { x; y; }
fn tp(p: P3): i64 { return p.x; }
fn tpp(p: *P3): i64 { return p.x; }
fn g<T>(x: T, p: *T, q: *P2, n: i64): i64 {
    n = tp(if (n) { p } else { q });
    n = tp(if (n) { q } else { p });
    n = tpp(if (n) { x.o } else { q }) + tpp((if (n) { q } else { x.o }));
    n = tp(if (n) { if (n) { q } else { p } } else { q });
    n = tpp(if (n) { p } elif (n == 2) { 0 } else { q });
    return x.a;
}
fn main(): i64 { return 3; }
syscall(60, main());
' "${E}6:32: cannot pass 'q' to a parameter of a different struct type in a call to 'tp'
${E}7:21: cannot pass 'q' to a parameter of a different struct type in a call to 'tp'
${E}8:35: cannot pass 'q' to a parameter of a different struct type in a call to 'tpp'
${E}9:30: cannot pass 'q' to a parameter of a different struct type in a call to 'tp'
${E}10:53: cannot pass 'q' to a parameter of a different struct type in a call to 'tpp'"

# 6.8.5: the branch that stands for one of T's is a constant there, and the whole `if` value was one (it was "cannot pass an
# integer to struct parameter").
ok V18 "an if value whose other branch is a constant, into a struct parameter" "${VH}fn g<T>(x: T, n: i64): i64 {
    return tp(if (n) { x.o } else { sizeof(T) }) + tp(if (n) { x.o } elif (n == 2) { (4 * 2) } else { 5 }) + tp(if (n) { sizeof(P3) - 1 } else { x.o });
}
$MN" 3

ok V19 "... a boolean one stays a boolean" "${VH}fn g<T>(x: T, n: i64): i64 { var w: bool = if (n) { x.w } else { 1 < 2 }; w = if (n) { x.w } else { true }; return n; }
$MN" 3

# 6.8.5: `_gk_tl` read past the end of these tokens (139), or up to the next call's `(` (V21: "expected ';', got ')'").
ok V20 "a type-argument list that no call follows, in parentheses beside a value of T" "${VH}fn a1<T>(x: T, n: i64): i64 { return ((sizeof(Bx<T>) + 1) * 2) - x.a; }
fn a2<T>(x: T, n: i64): i64 {
    x.f = (sizeof(Pr<T, i64>), 2); x.f = ((sizeof(Bx<Bx<T>>) + 1), two(1, 2)); n = ((n + sizeof(Pr<P3, Bx<T>>)) * 2) + x.a;
    n = ((sizeof(Pr<Bx<i64>, T>) + 1) * 2) + idv(x).a; x.f = (sizeof(Pr<Bx<T>, i64>), 2);
    return n;
}
$MN" 3
ok V21 "... before a call that has one" "${VH}fn a1<T>(x: T, p: *T, n: i64): i64 {
    n = ((two(sizeof(Bx<T>), n)) + (idv<i64>(n))) - x.a;
    n = ((two(sizeof(Bx<Bx<T>>), b: n) ^ idv<i64>(n)) || (*(p + 1)).a) - -x.a;
    return n;
}
$MN" 3

echo "=== L: nothing of the check is left ==="
# The two sources differ in the never-called bodies alone, which emit nothing: the images and the notes are equal.
LT="fn main(): i64 { var a = P3 { 1, 2, 0 }; return tp(a) + two(1, 1); }
syscall(60, main());
"
printf '%sfn g<T>(x: T, n: i64): i64 { x.f = 1; return n; }\ntrait Q { fn d(self): i64 { return 1; } }\n%s' "$VH" "$LT" > "$T/L1.cyr"
printf '%sfn g<T>(x: T, n: i64): i64 { x.f = 1; var s = 1.5; var c = |a| a + n; var b = mkb(x, n); var a: i64[40]; a[n] = two(n, 3); for i in 0..n { n = tp(GL) + a[i]; } return callptr(c, idv<i32>(n)); }\ntrait Q { fn d(self): i64 { var v = vec_new(); vec_push(v, idv<i8>(3)); return two(5, 6); } }\n%s' "$VH" "$LT" > "$T/L2.cyr"
for leg in $LEGS; do
    rows=$((rows + 1))
    cc "$leg" "$T/L1.cyr" "$T/L1_$leg"; r1=$RC
    cc "$leg" "$T/L2.cyr" "$T/L2_$leg"; r2=$RC
    if [ "$r1" != 0 ] || [ "$r2" != 0 ]; then echo "  FAIL: L $leg: rc $r1 / $r2: $(grep '^error' "$T/L2_$leg.err" | head -2 | tr '\n' '|')"; fail=$((fail + 1))
    elif ! cmp -s "$T/L1_$leg" "$T/L2_$leg"; then echo "  FAIL: L $leg: the image follows a never-called body"; fail=$((fail + 1))
    elif ! cmp -s "$T/L1_$leg.err" "$T/L2_$leg.err"; then echo "  FAIL: L $leg: the notes follow a never-called body"; fail=$((fail + 1))
    else echo "  ok: L $leg: the image and the notes are the same"; fi
done

# The corpus floor (CLAUDE.md: every gate carries one): a row or a leg lost reads RED.
if [ "$rows" -lt 765 ]; then echo "  FAIL: floor: $rows row-legs ran (floor 765)"; fail=$((fail + 1)); fi
if [ "$fail" != 0 ]; then
    echo "FAIL: stub-body-type-checked — $fail of $rows row-legs failed"
    exit 1
fi
echo "PASS: stub-body-type-checked — $rows row-legs"
exit 0
