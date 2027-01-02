#!/bin/sh
# tests/gates/frontend/refused_in_every_spelling.sh — 6.8.7
#
# WHAT ONE SPELLING REFUSES, EVERY SPELLING REFUSES (the user's D3, 2026-12-29). A value that is no word in a place that takes a
# word is refused: a struct over 8 bytes as a branch of an if value, a vector in an integer. The refusals read the value by its
# tokens, and a spelling that one did not know went through, with no message: an address, a lane, the first word of a struct, or a
# crash. docs/development/issues/archived/2026-12-29-a-receiver-a-branch-or-a-type-list-that-one-reader-does-not-know.md.
#
# ROWS: each filed program as it was filed, and its twins at top level, in a closure and in a generic. What is wanted is every
# error and warning line of the compile, its place and its words: once at each wrong value. On every target
#   A1 A2 A3  a branch `fncallN(&f, ..)` is what f returns: over 8 bytes (SIGSEGV), a vector, beside another kind (SIGSEGV), beside
#             an integer (the struct's word, 6)
#   B         a captured vector as such a branch: x was the address of the closure's copy
#   C4        a method's vector on a receiver in parentheses, where a number is wanted: a lane, 9 for the filed program. And a vector
#             in parentheses stored where a struct or a pointer is, `h.s = (g.vv(5));`: a lane
#   D2        a vector stored through a destination that is a call with two type arguments: a lane, 9 for the filed program
#   E2        a struct as an operand in the body of an expression closure: its first word, 5 for the filed program
#   ID        a struct over 8 bytes for a parameter `: U` where the call makes U an integer: its first word, 7 for the filed program
#             (docs/development/issues/archived/2026-12-28-an-explicit-i64-type-argument-takes-a-structs-first-word.md)
#   AZ        the address of an array of structs where a pointer to another struct is wanted: Z's fields read as P's; the element
#             written as a generic's T or as `Bx<i64>` too
#             (docs/development/issues/archived/2026-12-28-the-address-of-an-array-of-structs-has-no-struct-type.md)
#   O         the address of another struct assigned to a struct (the user's D4: one of its own type is copied): the address went into
#             the first field; `o = pz;` with `pz: *Z` is refused
#   SP        a struct of 8 bytes from a call by its name, stored in a pointer to another struct: its word, an address of nothing.
#             `w.p = w.mq();` and `p = mkq();` are refused
#   OD        a pointer of another depth assigned to a struct, `o = &p;` of a pointer, `o = &h;` of a handle, `o = pp;`: its word went into
#             the first field. `var o: P = pp;` is refused
#   OB        ... and an if-expression with a branch that points at another struct (OBs, 6.8.8: at a `Str`, and the address of an array
#             of `Str`, into a field: its word went into the first field)
#   DA        a struct declared from the address of another, `var x: P = &z;`, of an array of another, of a pointer or a handle (a `**S`), or
#             from an if-expression with such a branch: a handle that read Z's fields as P's. `= pz` and `= pp` are refused
#   EL        `*(&az)`, the first element of an array of structs, where a number or another struct is wanted: its first word, and one word
#             of the other struct stored. `*(&l)` is refused
#   AP        the first element of an array of pointers, `*(&pa)` with `pa: *P[2]` (6.8.8), where another struct, a pointer to one or a
#             number is wanted: Z's fields read as P's, or a crash. `*(&p)` with `p: *P` is refused in each. And the array by its name, `*pa`
#   DC        the count and the types of `var a, b, c = callptr(&f);`: three names over two values, two over one or over a struct of more
#             than 16 bytes, and a tuple of other types, read registers that nothing had set. `= f()` is refused. And the count of
#             `return callptr(&f);`, as of `return f();` and `return fncall0(&f);`
#   HR        a handle bound to a pointer to another struct, or of another depth: `h = pz;`, `h = &z;`, `h = pp;`, whose fields it then read as
#             its own. `var h: P = pz;` and `h = z;` are refused. A `Str` handle too: `s = p;`
#   HH        a handle bound to a handle of another struct (6.8.8, the user's E2): `h = hz;`, `var h: S = ghz;` of a global, at top level; it
#             read Z's fields as S's. `var h: S = hz;` of a local, and `h = hz;` in a closure that captured hz, were refused. What gives a
#             `Str` is a handle of one
#   SF        a `Str` place that takes another struct (6.8.8): a field, an element of a literal, `*ps`, what a fn returns, one of its several
#             values, an inline `Str`. The address of any struct, a pointer to one, a handle of one, a pointer of another depth went in as
#             the header, data and length (8 for the filed program). A struct's field and a `Str` variable refuse them
#   LS        a string literal in a `Str` place (6.8.8): the address of its bytes went in as the header, so the length was read out of what
#             stands behind them (0 for the filed program), or into t.data of an inline `Str`. An argument is wrapped in `str_from`: in
#             parentheses, and for a generic's `x: T` at T = Str, it was not (K21)
#   PS        a struct of 8 bytes or less for a `*Str` (6.8.8): its word was the pointer, where a `*P` and a `*Str` parameter refuse it;
#             an operator's result (6.8.9, PSo) with no message
#   CS        a value declared `: cstring` in a `Str` place (6.8.8, the agent default b16): the same address, by a name, a field, a call, a
#             capture, a global, one of several values
#   DM        a handle, a `Str`'s too, bound by `a, h = f();` to a pointer to another struct (34 for the filed program), and a `Str` among
#             f's values bound to a pointer or a handle of another struct. `var h: *S` in its place, and `h = pz;`, are refused
#   SW        a `Str` that a call through `&f` or a dereference gives, in another struct's place: its word went into the first field (2 for
#             the filed program), or was the argument's address. `o = mks();` and `take(u)` are refused. And a dereferenced `*Str` where
#             a pointer to another struct is wanted (97, the string's first byte, for the filed program)
#   OP        an operator's right operand: a call of several values (SIGSEGV for the filed program), a dereference of another struct, and a
#             constant for a tuple (a name exempts it, as in the call: it may be an address). `S_add(o, two())` is refused
#   OL        ... and its left operand for a parameter declared an integer, a float, a `cstring` or a bool (6.8.9): `p - q` with `fn P3_sub(x: i64, y: P3)`
#             passed p's address, another number on each run. `P3_sub(p, q)` is refused, and p on the right side
#   MV        a call of several values through `&f` where one struct or one tuple is wanted: declared, assigned, a field, an argument,
#             returned. The first value was taken for the struct's address (a crash), or stored in it. `= f()` is refused in each
#   CP        ... as an argument (6.8.9), of a call, a method, an operator, through `&f` and a dyn: the callee read the length out of the text. And
#             `p + n`, `p - n`, `1 + p` in every `Str` place, as `"ab" + 1` is refused (K28: what stays)
#   DP        a pointer declared from a struct value (6.8.9): `var h: *P2 = *p;` with `p: *P` kept p's first word as its address and warned (3 for
#             the filed program), and so did a call, and an operator (DPo), that gives a struct of 8 bytes; `var h: *Str = o;` of a wider
#             struct said nothing in a fn (DPn). `h = *p;`, `w.h = *p;`, `W { *p }` and `take(*p)` are refused
#   AQ        an array's name for a `*Str` parameter (6.8.9): its first number was taken for the header's address (SIGSEGV). For a `*P`, an
#             operator's `*Str` and a generic's `*T` at Str it is refused
#   IV        an if value of a struct of 8 bytes or less where a pointer to it is made: a declaration, an argument, a literal's element, a
#             `return` (6.8.9). Its first number was the pointer: SIGSEGV, for two handles with no message. Of a wider struct each is refused
#   LZ        a pointer to another struct, or of another depth, as the element of a nested struct field, `MT { &z, 1 }` (6.8.9, the user's Q7), as
#             `MT { pz, 1 }` with the name of a `*Z`: with one field in T its address was stored in it, in silence
#   LF        ... and a literal with an element left over behind a pointer that filled a whole field: "expected '}', got number 5" named neither
#   LW        ... and the one shape that both readings fit, `Item { &head, 5 }` whose Link is one `next: *Link`: taken, with a warning
#   TF        a float for a tuple, by a name, a field, a call, a sum, in every kind of call (6.8.9, the user's Q9), as `take(1.5)` and `o * f`: its
#             bits were read as the tuple's address (SIGSEGV, compile rc 0). An integer's name still passes, for a tuple has no `*T` spelling
#   UO        an operator whose fn has a parameter without a type, for a struct over 8 bytes (6.8.9, the user's Q1): a name passed its address, a
#             field, a call or `*r` on the right its first word, and the call by name the first word of each
#   SN        a `Str` where a number is wanted, `x - s`, `s * 2`, `-s`, `r -= s` (6.8.9, the user's Q2): it computed with the address of the
#             header, with no message; in a closure `x - s` of a name was refused since 6.8.8 (b51)
#   K         what is taken as before, and what it gives
#
# mutant: branch_of_another_depth src/frontend/parse/decl/handle.cyr _hl_psrc_ie "    if (s > 0 && _pa_d != 1) { return 0; }\n" => "" -> "OBd (x86"
# mutant: returned_pointer_is_a_header src/frontend/parse/types/ptr_ann.cyr _ppd_mret "    if (_ppd_h == 1 && GIDEP(S) == 0)" => "    if (GIDEP(S) == 0)" -> "K21 (x86"
# mutant: value_at_t_is_a_word src/frontend/parse/types/ptr_ann.cyr _ppd_eann "    s = _tp_resolve(S, TOKVAL(S, ann));" => "    s = 0;" -> "DMu (x86"
# mutant: captured_vector_is_a_word src/frontend/parse/ctrl.cyr _ie_wide_name "        if (_cl_cap_vec(S, noff) != 0) { return 1; }" => "" -> "B (x86"
# mutant: receiver_moves_the_end src/frontend/parse/decl/vector.cyr _vop_call "+ 1 == pe) { r = a; }" => "+ 1 == _ie_pe) { r = a; }" -> "C4 (x86"
# mutant: parentheses_end_the_store src/frontend/parse/decl/vector.cyr _vsl_slot "    while (TOKTYP(S, b - 1) == 10 && TOKTYP(S, e + ti0 - b) == 11) { b = b - 1; }" => "" -> "C4s (x86"
# mutant: type_list_is_a_list_of_names src/frontend/parse/decl/vector.cyr _vsl_comma "        if (t == 2) { var o = _targs_copen(S, i); if (o > 0) { i = o - 1; } }" => "" -> "D2 (x86"
# mutant: closing_bar_is_an_operator src/frontend/parse/deref_store.cyr _sop_prec "    if (ti0 == _vop_clb) { return 0; }" => "" -> "E2 (x86"
# mutant: type_parameter_takes_the_word src/frontend/parse/deref_store.cyr _ssc_arg "        pk = u * 2;\n" => "" -> "ID (x86"
# mutant: wrong_at_an_i64_is_wrong_everywhere src/frontend/parse/deref_store.cyr _ssc_arg "    if (u == 1) { w = _gth_open(S); }\n" => "" -> "K6 (x86"
# mutant: array_of_structs_has_no_type src/frontend/parse/types/ptr_ann.cyr _pa_ael "    _pa_d = k + 1;" => "    if (k == 0) { return 0; }\n    _pa_d = k + 1;" -> "AZ (x86"
# mutant: element_of_t_has_no_type src/frontend/parse/types/ptr_ann.cyr _pa_ael "    var s = _tp_resolve(S, TOKVAL(S, i));" => "    var s = 0;" -> "AZT (x86"
# mutant: element_with_a_list_has_no_type src/frontend/parse/types/ptr_ann.cyr _pa_ael "if (TOKTYP(S, i + 1) != 19) { return 0; }" => "return 0;" -> "AZb (x86"
# mutant: another_structs_address_is_a_word src/frontend/parse/assign.cyr _hl_psrc_copy "    var bad = _hl_psrc_err(S, dt, 0 - ps, noff);" => "    var bad = 0;" -> "Oa (x86"
# mutant: small_struct_is_a_pointer src/frontend/parse/deref_store.cyr _psv_other "    if (STRUCTSZ(S, rs - 1) <= 8) { return 0; }" => "" -> "SP (x86"
# mutant: struct_through_a_pointer_is_a_word src/frontend/parse/ctrl.cyr _ie_struct_sid "if (_dx_plain(S, rs) == 1) { return rs; }" => "if (STRUCTSZ(S, rs - 1) <= 8) { return rs; }" -> "A1 (x86"
# mutant: vector_of_a_call_is_a_word src/frontend/parse/ctrl.cyr _ie_struct_sid "    if (_vop_call(S, bti, GTI(S)) >= 0) { return 0 - 1; }" => "" -> "C4b (x86"
# mutant: declared_from_an_address_is_a_handle src/frontend/parse/decl/handle.cyr _sci_ppsrc "    return _sdp_err(S, b, _gz_end(S, b), dnoff, 0 - pscale);" => "    var a = _ie_unparen(S, b, _gz_end(S, b));\n    if (TOKTYP(S, a) == 27) { return 0; }\n    return _sdp_err(S, b, _gz_end(S, b), dnoff, 0 - pscale);" -> "DA (x86"
# mutant: another_struct_at_an_i64_is_wrong_everywhere src/frontend/parse/decl/handle.cyr _sdp_err "        w = _ppd_hold(S, u, sid);\n" => "" -> "K10 (x86"
# mutant: deeper_pointer_is_a_word src/frontend/parse/assign.cyr _hl_psrc_copy "if (ps <= 0) { return _hl_psrc_bad(S, noff, a, e); }" => "if (ps <= 0) { return 0; }" -> "OD (x86"
# mutant: str_pointer_is_a_fields_word src/frontend/parse/decl/field.cyr _fsc_psrc "if (ps <= 0 || _dx_plain(S, ps) == 0) {" => "if (_dx_plain(S, ps) == 0) { return 0; }\n    if (ps <= 0) {" -> "OBs (x86"
# mutant: deeper_pointer_is_a_fields_word src/frontend/parse/decl/field.cyr _fsc_psrc "return _fsc_pbad(S, ft, fnoff, a, pe);" => "return 0;" -> "ODf (x86"
# mutant: forwarded_known_callee_is_unknown src/frontend/parse/fn/ret.cyr _ret_whole_call "    if (o >= 0) { fi = _dt_call_fn(S); }" => "    if (o >= 0) { if (PEEKT(S) != 137) { fi = _dt_call_fn(S); } }" -> "DCr (x86"
# mutant: handle_takes_any_pointer src/frontend/parse/assign.cyr _hl_psrc_bad "if (_agc_hdl() == 1) { if (_agc_ovr_is(noff) == 1 || _mv_dst_sid(S, noff) == 0) { return 0; } }" => "if (_agc_hdl() == 1) { return 0; }" -> "HR (x86"
# mutant: handle_takes_any_address src/frontend/parse/assign.cyr _hl_psrc_copy "        return _hl_psrc_bad(S, noff, a, e);" => "        return 0;" -> "HRa (x86"
# mutant: pointer_is_judged_twice src/frontend/parse/assign.cyr _hl_psrc_bad " || _mv_dst_sid(S, noff) == 0" => "" -> "HRq (x86"
# mutant: pointer_field_is_judged_twice src/frontend/parse/assign.cyr _hl_psrc_bad "_agc_ovr_is(noff) == 1 || " => "" -> "HRw (x86"
# mutant: str_handle_takes_any_pointer src/frontend/parse/assign_copy.cyr _pcmpe_struct_assign "        elif (hd < 0) { _istr_pbad(S, noff, st, 0 - hd); }" => "" -> "HRs (x86"
# mutant: handle_of_another_struct_rebinds src/frontend/parse/decl/handle.cyr _sdp_err "    if (u <= 0) { return 0; }" => "    if (u <= 0 || _ppd_h == 1) { return 0; }" -> "HH (x86"
# mutant: str_place_takes_any_pointer src/frontend/parse/decl/struct_copy.cyr _istr_vsid "    return _istr_vpt(S, st, e);" => "    return 0;" -> "SF (x86"
# mutant: nested_str_leaf_takes_any_pointer src/frontend/parse/decl/struct_lit.cyr _spi_expr "    if (_spi_first_str(S, ft) == 1) { _istr_vptr(S, st, GTI(S), GETFNAME(S, _spi_first_si, _spi_first_fi)); }" => "" -> "SFa (x86"
# mutant: inline_str_is_not_judged src/frontend/parse/assign.cyr _asg_dplain "    if (sid == _STR_SID(S)) { return 1; }" => "" -> "SFi (x86"
# mutant: declared_str_takes_a_literal src/frontend/parse/decl/handle.cyr _sdp_err "    if (sid == _STR_SID(S)) { if (_strw_err(S, b, e) == 1) { return 1; } }" => "" -> "LS (x86"
# mutant: str_place_takes_a_literal src/frontend/parse/decl/struct_copy.cyr _istr_vpt "    if (_strw_err(S, st, e) == 1) { return 0; }" => "" -> "LSf (x86"
# mutant: str_among_the_values_takes_a_literal src/frontend/parse/types/ptr_ann.cyr _ppd_mret "{ if (_strw_err(S, t, GTI(S)) == 1) { return 1; } }" => "{ }" -> "LSr (x86"
# mutant: method_is_named_by_the_table src/frontend/parse/fn/call_args.cyr _tup_arg_mrc "_fn_src_name(S, _mrc_fi, _mrc_fn), 0);" => "_mrc_fn, 0);" -> "OPw (x86"
# mutant: small_struct_is_a_strs_pointer src/frontend/parse/types/ptr_ann.cyr _ppd_say "        return _ppd_sval(S, kind, ti, e, ds, dn);" => "        return 0;" -> "PS (x86"
# mutant: small_struct_in_a_later_branch src/frontend/parse/types/ptr_ann.cyr _ppd_sval "            if (_ppd_sval(S, kind, o + 1, c, ds, dn) == 1) { return 1; }" => "            return _ppd_sval(S, kind, o + 1, c, ds, dn);" -> "PS (x86"
# mutant: small_struct_in_a_branch src/frontend/parse/types/ptr_ann.cyr _ppd_sval "            if (_ppd_sval(S, kind, o + 1, c, ds, dn) == 1) { return 1; }\n" => "" -> "PS (x86"
# mutant: returned_word_is_refused src/frontend/parse/types/ptr_ann.cyr _ppd_say "        if (kind != 1 && kind != 3) { return 0; }\n" => "" -> "K23 (x86"
# mutant: cstring_is_a_str src/frontend/parse/types/ptr_ann.cyr _csv_err "    if (a < 0) { return 0; }" => "    if (a >= 0 || a < 0) { return 0; }" -> "CS (x86"
# mutant: cstring_is_unmarked src/frontend/parse/types/dyn_call.cyr _dsc_name "    if (_dyn_nx == 0) { if (_csv_nm(S, TOKVAL(S, ann)) == 0) { return 0; } }" => "    if (_dyn_nx == 0) { return 0; }" -> "CS (x86"
# mutant: global_cstring_is_unmarked src/frontend/parse/types/dyn_call.cyr _gv_tn_set "        if (nm == 0) { return 0; }" => "        if (_dyn_nx == 0) { return 0; }" -> "CSt (x86"
# mutant: any_marked_name_is_a_cstring src/frontend/parse/types/ptr_ann.cyr _csv_nm "    if ((L64(S + 0xEC00000 + noff) & 0xFFFFFFFFFFFFFF) != 0x676E6972747363) { return 0; }\n" => "" -> "K22d (x86"
# mutant: own_cstring_is_the_builtin src/frontend/parse/types/ptr_ann.cyr _csv_nm "    if (_csn_nm != 0) { if (load8(S + 0xEC00000 + noff + 7) == 0) { return 0; } }\n" => "" -> "CSo (x86"
# mutant: captured_cstring_is_a_word src/frontend/parse/types/ptr_ann.cyr _csv_name "        if (_hl_capn(S, noff) == 1) { return _csv_cap(S, _cl_snap_find(S, noff)); }\n" => "" -> "CSl (x86"
# mutant: captured_name_unread src/frontend/parse/types/ptr_ann.cyr _csv_cap "    return _csv_nm(S, L64(b + esl * 8));" => "    return 0;" -> "CSd (x86"
# mutant: cstring_field_is_a_word src/frontend/parse/types/ptr_ann.cyr _csv_is "    return _csv_nm(S, TOKVAL(S, ti + 2));" => "    return 0;" -> "CSf (x86"
# mutant: cstring_call_is_a_word src/frontend/parse/types/ptr_ann.cyr _csv_is "        if (GFRS(S, f) == 0 - 19) { return 1; }\n" => "" -> "CSc (x86"
# mutant: tail_call_hands_a_cstring_on src/frontend/parse/decl/struct_copy.cyr _istr_tcd "    if (GFRS(S, cfi) == 0 - 19) { return 1; }" => "" -> "CSc (x86"
# mutant: address_of_a_cstring_dereferenced src/frontend/parse/types/ptr_ann.cyr _csv_is "        return _csv_name(S, TOKVAL(S, n));" => "        return 0;" -> "CSb (x86"
# mutant: cstring_among_the_values src/frontend/parse/types/ptr_ann.cyr _ppd_csay "{ return _csv_val(S, at, fi, k); }" => "{ return 0; }" -> "CSm (x86"
# mutant: str_argument_takes_a_branch src/frontend/parse/types/ptr_ann.cyr _pa_chk "        if (dw == 1 && sp == _STR_SID(S)) { if (_strl_err(S, a, e) == 1) { return 1; } }" => "" -> "LSp (x86"
# mutant: literal_and_a_step_is_a_str src/frontend/parse/types/ptr_ann.cyr _strl_at "{ i = _strl_cl(S, i + 2); }" => "{ }" -> "LSs (x86"
# mutant: named_literal_is_a_str src/frontend/parse/types/ptr_ann.cyr _strl_at "{ if (_cst_str_nm(S, a) == 0) { return 0 - 1; } }" => "{ return 0 - 1; }" -> "LSk (x86"
# mutant: literal_argument_in_parentheses src/frontend/parse/fn/call_named.cyr _strl_arg "    if (_strl_at(S, ti, e) >= 0) { return 1; }" => "" -> "K21 (x86"
# mutant: generic_str_parameter src/frontend/parse/fn/sig.cyr _param_class "return IS_STR_FIELD(S, ts);" => "return 0;" -> "K21 (x86"
# mutant: str_among_the_values_is_a_word src/frontend/parse/types/ptr_ann.cyr _ppd_eann "    _ppd_h = 1;\n    _ppd_d = 1;\n    return s;" => "    return 0;" -> "SFm (x86"
# mutant: small_struct_among_values_is_an_address src/frontend/parse/expr/stamp.cyr _mret_sval "if (_ppd_esid(S, k) <= 0) { return 0; }" => "return 0;" -> "SFx (x86"
# mutant: destructure_binds_any_handle src/frontend/parse/types/ptr_ann.cyr _ppd_masg "                ds = _hl_hdl(S, t, t + 1);" => "                ds = 0;" -> "DM (x86"
# mutant: handle_is_a_fields_word src/frontend/parse/decl/field.cyr _fsc_pbad "    if (u <= 0) { return 0; }" => "    if (u <= 0 || _ppd_h == 1) { return 0; }" -> "SWa (x86"
# mutant: dereferenced_str_is_no_handle src/frontend/parse/types/ptr_ann.cyr _ppd_bad "        if (sa <= 0) { sa = _ppd_dstr(S, b, be); }\n" => "" -> "SWu (x86"
# mutant: small_struct_returns_any_word src/frontend/parse/fn/ret_agg.cyr _ret_small_pw "    return _ret_sid_refuse(S, _pa_b, _istr_vpnm(S), 0 - 1, u, 4);" => "    return 0;" -> "SWr (x86"
# mutant: operand_is_no_argument src/frontend/parse/fn/call_agg.cyr _op_rhs "    _op_mv_arg(S, fi, rb);" => "" -> "OP (x86"
# mutant: tuple_operand_is_a_word src/frontend/parse/fn/call_args.cyr _op_mv_arg "    if (_tup_is(S, ps) == 1) { return _op_mv_tup(S, fi, ps, rb); }" => "    if (_tup_is(S, ps) == 1) { return 0; }" -> "OPt (x86"
# mutant: constant_operand_is_a_tuple src/frontend/parse/fn/call_args.cyr _op_mv_tup "    if (lk == 0) { return 0; }" => "    return 0;" -> "OPk (x86"
# mutant: method_of_two_is_a_word src/frontend/parse/fn/call_args.cyr _op_mv_tup "    if (_tup_arg_mrc(S, fi, 1, a, e) == 1) { return 1; }\n" => "" -> "OPw (x86"
# mutant: struct_operand_is_a_word_of_a_pointer src/frontend/parse/fn/call_agg.cyr _op_rhs "{ if (fi >= 0) { _op_rhs_kind(S, fi, rb); } }" => "{ }" -> "OPi (x86"
# mutant: struct_operand_behind_a_star_unsaid src/frontend/parse/fn/call_agg.cyr _op_rhs_kind "    else { _op_sval_err(S, fi, _src_span_nm(S, a, l + 1, TOKVAL(S, a))); }" => "" -> "OPj (x86"
# mutant: field_operand_unjudged src/frontend/parse/fn/call_agg.cyr _op_rhs_kind "{ _sarg_type_err(S, fi, 1, sid, TOKVAL(S, l)); }" => "{ }" -> "OPf (x86"
# mutant: number_operand_is_a_cstring src/frontend/parse/fn/call_agg.cyr _op_rhs_arg "    if (_pm_cstr(fi, 1) != 0) { _op_cstr(S, fi, rb); }\n" => "" -> "OPn (x86"
# mutant: array_operand_is_a_pointer src/frontend/parse/fn/call_agg.cyr _op_rhs_kind "    _arr_parg(S, fi, 1, rb);\n" => "" -> "OPy (x86"
# mutant: vector_operand_is_a_word src/frontend/parse/fn/call_agg.cyr _op_rhs_arg "{ _op_vec_err(S, fi); return 0; }" => "{ return 0; }" -> "OPv (x86"
# mutant: sum_is_a_call src/frontend/parse/fn/call_args.cyr _op_mv_tup "    if (o >= 0) { if (_call_close(S, o) + 1 == e) {" => "    if (o >= 0) { if (1) {" -> "K19 (x86"
# mutant: named_constant_is_no_address src/frontend/parse/fn/call_args.cyr _op_mv_tup "        while (a < e) { if (TOKTYP(S, a) == 2) { lk = 0; } a = a + 1; }" => "" -> "K19 (x86"
# mutant: dereferenced_operand_is_a_word src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (fi >= 0) { _sarg_dx(S, fi, 1, rb); }" => "" -> "OPd (x86"
# mutant: known_callee_is_no_call src/frontend/parse/fn/call_args.cyr _mv_open "    if (TOKTYP(S, ti) == 137) { return _icall_open_at(S, ti); }" => "" -> "MVd (x86"
# mutant: known_callee_is_the_wrapper src/frontend/parse/fn/call_args.cyr _mv_open_fi "    if (_icall_open_at(S, ti) >= 0) { return _hl_ic_fi(S, ti); }" => "" -> "MVq (x86"
# mutant: known_callee_has_no_name src/frontend/parse/fn/call_args.cyr _mv_nm "    return TOKVAL(S, f);" => "    return noff;" -> "MVr (x86"
# mutant: argument_through_f_is_a_word src/frontend/parse/fn/call_args.cyr _try_push_struct_addr_arg "    if (PEEKT(S) == 137) { if (_tup_arg_call(S, fi, argc) == 0) { _mv_arg_call(S, fi, argc); } }" => "" -> "MVp (x86"
# mutant: field_through_f_is_a_word src/frontend/parse/decl/field.cyr _fsc_src "PEEKT(S) == 137 || " => "" -> "MVf (x86"
# mutant: tuple_field_through_f src/frontend/parse/decl/field.cyr _tup_fsc_call "_dt_call_open_cp(S)" => "_dt_call_open(S)" -> "MVk (x86"
# mutant: literal_str_through_f src/frontend/parse/decl/struct_lit.cyr _spi_mvc "_dt_call_open_cp(S)" => "_dt_call_open(S)" -> "MVu (x86"
# mutant: counted_callee_in_a_pointer_is_refused src/frontend/parse/deref_store.cyr _psv_not "    if (_icall_open_at(S, a) >= 0) { fi = _hl_ic_fi(S, a); }" => "    if (_icall_open_at(S, a) >= 0) { return 0; }" -> "K13 (x86"
# mutant: array_of_pointers_is_no_pointer_to_a_struct src/frontend/parse/types/ptr_ann.cyr _ppd_bad "            sa = _pa_ael(S);" => "            sa = 0;" -> "APp (x86"
# mutant: array_of_pointers_is_said_twice src/frontend/parse/decl/vector.cyr _arr_parg_err "    _tn_once(S, a);" => "" -> "APv (x86"
# mutant: str_behind_a_minus_is_a_number src/frontend/parse/expr/pexpr.cyr _PEXPR_IMPL "                _strh_sub(S, _xbeg, mk);" => "" -> "SN (x86"
# mutant: str_behind_a_checked_minus_is_a_number src/frontend/parse/expr/pexpr.cyr _PEXPR_IMPL "{ _strh_sub(S, _xbeg, ok); }" => "{ }" -> "SNo (x86"
# mutant: str_in_a_term_is_a_number src/frontend/parse/expr/stamp.cyr PARSE_FACTOR "{ _strh_rchk(S, _ti0); }" => "{ }" -> "SN (x86"
# mutant: str_in_front_is_a_number src/frontend/parse/expr/pexpr.cyr _strh_rchk "    if (n == 2) {\n        if (un == 1)" => "    if (n == 2) { return 0;\n        if (un == 1)" -> "SN (x86"
# mutant: str_in_a_compound_is_a_number src/frontend/parse/expr/pexpr.cyr _strh_rchk "    } elif (t == 4) {" => "    } elif (t == 4) { return 0;" -> "SN (x86"
# mutant: inline_str_is_a_number src/frontend/parse/expr/pexpr.cyr _strh_at "    if (k == 1 || k == 2) { _strh_k = 2; }" => "    if (k == 1 || k == 2) { _strh_k = 0; }" -> "SN (x86"
# mutant: dereferenced_str_is_a_number src/frontend/parse/expr/pexpr.cyr _strh_at "        elif (_hl_dstar_e(S, a, e, 0) == _STR_SID(S)) { _strh_k = 2; }" => "" -> "SN (x86"
# mutant: str_in_front_of_a_compound_is_a_number src/frontend/parse/assign.cyr _asg_compound_op "{ _strh_cop(S, cop); }" => "{ }" -> "SN (x86"
# mutant: compound_distance_reads_one_name src/frontend/parse/expr/pexpr.cyr _strh_rchk "            t = _vsl_sbeg(S, ti0 - 2);" => "            t = ti0 - 3;" -> "SN (x86"
# mutant: compound_distance_is_refused src/frontend/parse/expr/pexpr.cyr _strh_rchk "            return _strh_dist(S, t, ti0 - 2, ti0);" => "            return _strh_say(S, 0);" -> "SNc (x86"
# mutant: compared_behind_a_compound_is_refused src/frontend/parse/expr/pexpr.cyr _strh_rchk "        if (TOKTYP(S, GTI(S)) != 5 && TOKTYP(S, GTI(S)) != 11) { return 0; }" => "        if (n != 0) { return 0; }" -> "SNe (x86"
# mutant: a_strs_own_operator_is_refused src/frontend/parse/expr/pexpr.cyr _strh_rchk "    if (n == 2) { if (_strh_opfn(S, ti0) == 1) { return 0; } }\n" => "" -> "SNf (x86"
# mutant: a_handle_has_an_operator src/frontend/parse/expr/pexpr.cyr _strh_opfn "    if (_strh_k != 2) { return 0; }\n    var ss = _STR_SID(S);\n    if (_op_lst(S, ti0) != ss) { return 0; }" => "    var ss = _STR_SID(S);" -> "SN (x86"
# mutant: inline_str_operand_is_an_address src/frontend/parse/deref_store.cyr _ssc_unty "        if (_ssc_ustr(S, t) == 0) { return 0; }" => "        return 0;" -> "UOs (x86"
# mutant: dereferenced_str_operand_is_its_bytes src/frontend/parse/deref_store.cyr _ssc_ustr "        t = _hl_dstar_e(S, a, e, 0);" => "        t = 0;" -> "UOs (x86"
# mutant: an_impl_strs_self_is_refused src/frontend/parse/deref_store.cyr _ssc_unty "        if (ord == 0 && GFMETH(S, fi) != 0) { return 0; }" => "" -> "UOw (x86"
# mutant: inline_str_for_a_number_is_its_address src/frontend/parse/fn/call_agg.cyr _op_rhs "{ if (_op_str_word(S, fi, 1, rb) == 1) { ev = 0 - 1; } }" => "{ }" -> "UOw (x86"
# mutant: generic_distance_is_refused src/frontend/parse/expr/pexpr.cyr _strh_dist "_strh_say(S, _gth_dep(S, b, k))" => "_strh_say(S, 0)" -> "SNk (x86"
# mutant: distance_of_two_strs_is_refused src/frontend/parse/expr/pexpr.cyr _strh_adr "    if (_strh_at(S, b, e) != 0) { return 1; }" => "" -> "SNk (x86"
# mutant: distance_from_a_handle_is_refused src/frontend/parse/expr/pexpr.cyr _strh_adr "            if (_hl_name_ty(S, TOKVAL(S, b)) != 0) { return 1; }\n" => "" -> "SNk (x86"
# mutant: distance_from_an_impls_self_is_refused src/frontend/parse/expr/pexpr.cyr _strh_adr "{ if (GFMETH(S, _cur_fn_ix) != 0) { return 1; } }" => "{ }" -> "SNc (x86"
# mutant: any_self_is_an_address src/frontend/parse/expr/pexpr.cyr _strh_adr "{ if (GFMETH(S, _cur_fn_ix) != 0) { return 1; } }" => "{ return 1; }" -> "SNs (x86"
# mutant: distance_from_a_sum_is_refused src/frontend/parse/expr/pexpr.cyr _strh_adr "        if (r == 1) { return 1; }\n        return _strh_adr(S, b, p);" => "        return 0;" -> "SNk (x86"
# mutant: pointers_step_is_a_byte src/frontend/parse/expr/pexpr.cyr _strh_adr "return _ps_step(w) <= 1;" => "return 1;" -> "SN (x86"
# mutant: distance_from_a_cstring_is_refused src/frontend/parse/expr/pexpr.cyr _strh_adr "    return _csv_at(S, b, e) >= 0;" => "    return 0;" -> "SNk (x86"
# mutant: untyped_right_operand_takes_a_struct src/frontend/parse/fn/call_agg.cyr _op_rhs "{ _ssc_unty(S, fi, 1, rb); }" => "{ }" -> "UO2 (x86"
# mutant: untyped_left_operand_takes_a_struct src/frontend/parse/expr/term.cyr _op_lhs_check "        if (r == 0) { r = _ssc_unty(S, fi, 0, beg); }" => "" -> "UO (x86"
# mutant: untyped_self_takes_no_struct src/frontend/parse/deref_store.cyr _ssc_unty "    if (_pps_uself(S, fi, ord) == 1) { return 0; }" => "" -> "UOk (x86"
# mutant: typed_operand_has_no_type src/frontend/parse/deref_store.cyr _ssc_unty "if (k < 0 || TOKTYP(S, k + 1) == 49) { return 0; }" => "if (k < 0) { return 0; }" -> "UOk (x86"
# mutant: top_level_result_is_said_twice src/frontend/parse/deref_store.cyr _ssc_unty "    if (ord == 0 && _dsr_isv == 0) { if (GINFN(S) != 1) { return 0; } }" => "" -> "UOt (x86"
# mutant: float_is_a_tuples_address src/frontend/parse/fn/call_args.cyr _sfs_arg "if (st != F64_TYID && st != F32_TYID) { return 0; }" => "return 0;" -> "TF (x86"
# mutant: f32_is_a_tuples_address src/frontend/parse/fn/call_args.cyr _sfs_arg "if (st != F64_TYID && st != F32_TYID) { return 0; }" => "if (st != F64_TYID) { return 0; }" -> "TFs (x86"
# mutant: another_structs_address_is_a_leaf src/frontend/parse/decl/struct_lit.cyr _spi_psrc "    _fsc_perr(S, nm, fnm, ps, ft, b);\n    PCMPE(S);\n    return 4;" => "    return 0;" -> "LZ (x86"
# mutant: element_left_over_is_any_error src/frontend/parse/decl/gvar.cyr _slit_rbrace "if (_slit_full(S) == 0) {" => "if (S != 0) {" -> "LF (x86"
# mutant: inner_literals_pointer_is_named src/frontend/parse/decl/gvar.cyr _slit_full "    if (_spi_open_at(S, _spi_wt - 1, 1) != o) { return 0; }" => "" -> "LFk (x86"
# mutant: whole_struct_left_over_is_a_pointer src/frontend/parse/decl/gvar.cyr _slit_full "{ if (_anm_pw(S, a, e) == 0) { return 0; } }" => "{ }" -> "LFk (x86"
# mutant: both_readings_say_nothing src/frontend/parse/decl/struct_lit.cyr _spi_psrc "        _spi_own(S, ft, fnm, ps, a, e);\n" => "" -> "LW (x86"
# mutant: a_longer_struct_warns src/frontend/parse/decl/struct_lit.cyr _spi_own "    if (STRUCTSZ(S, ps - 1) != 8) { return 0; }" => "" -> "LWk (x86"
# mutant: any_first_field_warns src/frontend/parse/decl/struct_lit.cyr _spi_own "    if (_ppd_fsid(S, _spi_first_si, _spi_first_fi) != ps || _ppd_d != 1) { return 0; }\n" => "" -> "LWk (x86"
# mutant: named_double_pointers_element_takes_any src/frontend/parse/types/ptr_ann.cyr _ppd_der "        dd = _pa_d - 2;" => "        dd = 0;" -> "APo (x86"
# mutant: cstring_argument_is_a_str src/frontend/parse/types/ptr_ann.cyr _pa_chk "        if (sp == _STR_SID(S)) { if (_csv_err(S, a, e) == 1) { return 1; } }" => "" -> "CP (x86"
# mutant: cstring_plus_n_is_a_word src/frontend/parse/types/ptr_ann.cyr _csv_is "    if (sp >= 0) { return _csv_sum(S, a, sp, e); }\n" => "" -> "CPp (x86"
# mutant: n_plus_a_cstring_is_a_word src/frontend/parse/types/ptr_ann.cyr _csv_sum "    return _csv_at(S, sp + 1, e) >= 0;" => "    return 0;" -> "CPr 1 + p (x86"
# mutant: distance_of_two_cstrings_is_one src/frontend/parse/types/ptr_ann.cyr _csv_sum "{ return _csv_at(S, sp + 1, e) < 0; }" => "{ return 1; }" -> "K28 (x86"
# mutant: an_operators_result_is_a_cstring src/frontend/parse/types/ptr_ann.cyr _csv_sum "    if (t != 6 && t != 7) { return 0; }\n" => "" -> "K28 (x86"
# mutant: declaration_keeps_the_first_word src/frontend/parse/types/ptr_ann.cyr _ppd_say "if (kind == 0) { return _ppd_sval(S, 0, ti, e, ds, dn); }" => "if (kind == 0) { return 0; }" -> "DP (x86"
# mutant: declared_wider_struct_is_a_word src/frontend/parse/types/ptr_ann.cyr _ppd_sval "            wide = 1;\n" => "" -> "DPn (x86"
# mutant: declared_wider_dereference_is_a_word src/frontend/parse/types/ptr_ann.cyr _ppd_sval "if (TOKTYP(S, b) == 8) { wide = 1; }" => "if (TOKTYP(S, b) == 8) { wide = 0; }" -> "DP (x86"
# mutant: a_calls_result_as_a_pointer src/frontend/parse/types/ptr_ann.cyr _ppd_sval "if (TOKTYP(S, pe - 1) != 11 || TOKTYP(S, b) == 8) { PRSTR(\"*\"); }" => "PRSTR(\"*\");" -> "DPt (x86"
# mutant: an_operators_result_is_a_pointer src/frontend/parse/types/ptr_ann.cyr _ppd_sval "    else { sa = _ppd_opv(S, b, p); }" => "" -> "DPo t + 1 (x86"
# mutant: an_operators_result_is_a_strs_pointer src/frontend/parse/types/ptr_ann.cyr _ppd_sval "    else { sa = _ppd_opv(S, b, p); }" => "    elif (kind == 0) { sa = _ppd_opv(S, b, p); }" -> "PSo (x86"
# mutant: an_if_of_operators_results_is_an_address src/frontend/parse/types/ptr_ann.cyr _ie_svals "{ if (_ppd_opv(S, a, p) != ds) { return 0; } }" => "{ return 0; }" -> "IVe (x86"
# mutant: an_operators_pointer_is_a_struct src/frontend/parse/types/ptr_ann.cyr _ppd_opv "    var r = GFRS(S, ofi);" => "    var r = ls;" -> "K32 (x86"
# mutant: arrays_name_is_a_strs_address src/frontend/parse/fn/call_args.cyr _sarg_byval_small "{ _arr_parg(S, fi, argc, st); }" => "{ }" -> "AQ (x86"
# mutant: byte_pointers_first_is_a_strs_address src/frontend/parse/fn/call_args.cyr _sarg_byval_small " || _pa_ael(S) == 0) {" => ") {" -> "AQ var a: *u8[2] (x86"
# mutant: struct_pointers_array_loses_its_words src/frontend/parse/fn/call_args.cyr _sarg_byval_small "if (_anm_pw(S, st, GTI(S)) == 0 || _pa_ael(S) == 0) {" => "if (1 == 1) {" -> "AQe (x86"
# mutant: left_operand_is_an_address src/frontend/parse/expr/term.cyr _op_lhs_word "    var r = _ssc_arg(S, fi, 0, beg);" => "    var r = 0;" -> "OL (x86"
# mutant: left_operand_is_any_bool src/frontend/parse/expr/term.cyr _op_lhs_word "if (_pbool_get(fi, 0) == 1) {" => "if (fi < 0) {" -> "OLb (x86"
# mutant: left_operand_hides_the_default src/frontend/parse/expr/term.cyr _op_lhs_word " || _pd_row(fi) != 0) {" => ") {" -> "OLp (x86"
# mutant: left_operand_has_no_way_out src/frontend/parse/expr/term.cyr _op_lhs_word "    _ssc_ol = 1;" => "" -> "OL (x86"
# mutant: an_if_of_handles_is_an_address src/frontend/parse/types/ptr_ann.cyr _ppd_say "{ if (_ie_sval(S, ti, e, ds) == 1) { return 1; } }" => "{ }" -> "IV (x86"
# mutant: an_if_of_structs_is_no_operand src/frontend/parse/types/ptr_ann.cyr _pa_chk "    elif (dw == 1 && a != _sop_rti) {" => "    elif (dw == 1) {" -> "K33 (x86"
# mutant: an_if_of_handles_is_an_argument src/frontend/parse/types/ptr_ann.cyr _pa_chk "if (_ie_sval(S, a, e, sp) == 1) { return 1; }" => "" -> "IVa (x86"
# mutant: an_if_of_inline_structs_is_an_address src/frontend/parse/types/ptr_ann.cyr _ie_svals "if (_hl_dinl(S, a, pe) != ds) { if (_hl_dstar_e(S, a, pe, 0) != ds) { return 0; } }" => "return 0;" -> "IVc (x86"
# mutant: an_if_that_is_copied_is_refused src/frontend/parse/types/ptr_ann.cyr _ppd_say "if (dd == 1 && mk == 1) {" => "if (dd == 1) {" -> "K31 (x86"
set -u
G=refused_in_every_spelling
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
mkdir -p "$T/cc"
skips=0

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <exit status, or no: refused> <what> <the lines wanted, `line:column: words`, `-` none>, the program on stdin. Errors, but for a
# line that says `warning:` in front
row() {
    cat > "$T/p.cyr"
    : > "$T/want"
    [ "$4" = - ] || printf '%s\n' "$4" | sed -e '/^warning:/!s/^/error:<source>:/' -e 's/^warning:/&<source>:/' > "$T/want"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        grep -aE '^(error|warning):' "$T/err" > "$T/got" || true
        if ! cmp -s "$T/got" "$T/want"; then
            bad "$1 ($leg): $3: rc $rc, not as wanted: $(diff "$T/want" "$T/got" | grep '^[<>]' | cut -c1-230 | head -3 | tr '\n' '|')"
            continue
        fi
        if [ "$2" = no ]; then
            if [ "$rc" = 0 ] || [ -s "$T/p.$leg" ]; then bad "$1 ($leg): $3: BUILT"; else ok "$1 ($leg): $3: refused"; fi
            continue
        fi
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ]; then bad "$1 ($leg): $3: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $3: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$2" ]; then ok "$1 ($leg): $3: $2"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
        rm -f "$T/p.$leg.exe"
    done
}
# with <id> <what> <the words wanted, or an exit status> <the program below $PRE, `@@` in front of each wrong value>: a row whose first
# lines are $PRE's. The words are wanted once at every `@@`
with() {
    { printf '%s\n' "$PRE"; printf '%s\n' "$4"; } > "$T/marked"
    sed 's/@@//g' "$T/marked" > "$T/with"
    case $3 in
        *[!0-9]*) ;;
        *) row "$1" "$3" "$2" - < "$T/with"; return 0 ;;
    esac
    at=$(awk '{ while ((k = index($0, "@@")) > 0) { print NR ":" k; $0 = substr($0, 1, k - 1) substr($0, k + 2) } }' "$T/marked")
    [ -n "$at" ] || { bad "$1: no @@ in the program"; return 0; }
    row "$1" no "$2" "$(for w in $at; do printf '%s: %s\n' "$w" "$3"; done)" < "$T/with"
}
# each <id> <what> <the words wanted at each `@@`, a line for each, in their order> <the program below $PRE>: many spellings in one program
each() {
    { printf '%s\n' "$PRE"; printf '%s\n' "$4"; } > "$T/marked"
    sed 's/@@//g' "$T/marked" > "$T/with"
    printf '%s\n' "$3" > "$T/words"
    row "$1" no "$2" "$(awk 'NR == FNR { w[NR] = $0; n = NR; next }
        { while ((k = index($0, "@@")) > 0) { print FNR ":" k ": " w[++i]; $0 = substr($0, 1, k - 1) substr($0, k + 2) } }
        END { if (i != n) { print "0:0: " i " places and " n " lines of words" } }' "$T/words" "$T/marked")" < "$T/with"
}
# said <id> <exit status> <what> <the words of a warning> <the program below $PRE>: as `with`, and it compiles and gives that status
said() {
    { printf '%s\n' "$PRE"; printf '%s\n' "$5"; } > "$T/marked"
    sed 's/@@//g' "$T/marked" > "$T/with"
    at=$(awk '{ while ((k = index($0, "@@")) > 0) { print NR ":" k; $0 = substr($0, 1, k - 1) substr($0, k + 2) } }' "$T/marked")
    [ -n "$at" ] || { bad "$1: no @@ in the program"; return 0; }
    row "$1" "$2" "$3" "$(for w in $at; do printf 'warning:%s: %s\n' "$w" "$4"; done)" < "$T/with"
}

BIG="an if expression branch cannot be a struct value over 8 bytes: struct 'T3' - branch on a pointer (\`&x\`, or a \`*T\` value)"
WIDE='an if expression branch cannot be a vector, u128 or slice value - branch on a pointer (&x)'
MIX='if expression branches differ in type:'

# ── A ── a branch that is a call through `&f`
row A1 no "{ fncall1(&mt, 6) } else { fncall1(&mt, 7) }, 16 bytes" "6:47: $BIG
6:72: $BIG" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct T3 { a: i64; b: i64; }
fn mt(k: i64): T3 { var r = T3 { k, 9 }; return r; }
fn m(): i64 { var c = 1; var b: T3 = if (c) { fncall1(&mt, 6) } else { fncall1(&mt, 7) }; return b.a; }
alloc_init();
syscall(60, m());
P
row A2 no "{ fncall1(&mf, 1) } else { fncall1(&mk, 2) }, an f64 and a struct" "7:71: $MIX struct 'Q' here, an f64 before it" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct Q { a: i64; }
fn mk(k: i64): Q { var r = Q { k }; return r; }
fn mf(k: i64): f64 { return 2.5; }
fn m(): i64 { var c = 1; var b: Q = if (c) { fncall1(&mf, 1) } else { fncall1(&mk, 2) }; return b.a; }
alloc_init();
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct Q { a: i64; }
struct T3 { a: i64; b: i64; }
fn mk(k: i64): Q { var r = Q { k }; return r; }
fn mt(k: i64): T3 { var r = T3 { k, 9 }; return r; }
fn mv(k: i64): i64v2 { var v: i64v2; store64(&v, k); return v; }
fn mi(k: i64): i64 { return k; }
var c = 1;'
with A3 "{ fncall1(&mk, 6) } else { 5 }" "$MIX an integer here, struct 'Q' before it" 'fn m(): i64 { var x = if (c) { fncall1(&mk, 6) } else { @@5 }; return x; }
syscall(60, m());'
with A3n "{ mk(6) } else { 5 }, the spelling by name" "$MIX an integer here, struct 'Q' before it" 'fn m(): i64 { var x = if (c) { mk(6) } else { @@5 }; return x; }
syscall(60, m());'
with A3c "{ callptr(&mk, 6) } else { 5 }" "$MIX an integer here, struct 'Q' before it" 'fn m(): i64 { var x = if (c) { callptr(&mk, 6) } else { @@5 }; return x; }
syscall(60, m());'
with A3b "{ 5 } else { fncall1(&mk, 6) }" "$MIX struct 'Q' here, an integer before it" 'fn m(): i64 { var x = if (c) { 5 } else { @@fncall1(&mk, 6) }; return x; }
syscall(60, m());'
with A1v "a vector: { fncall1(&mv, 6) } else { fncall1(&mv, 7) }" "$WIDE" 'fn m(): i64 { var b = if (c) { @@fncall1(&mv, 6) } else { @@fncall1(&mv, 7) }; return b; }
syscall(60, m());'
with A1i "{ fncall1(&mt, 6) } else { 5 }" "$BIG" 'fn m(): i64 { var x = if (c) { @@fncall1(&mt, 6) } else { 5 }; return x; }
syscall(60, m());'
with A3t "at top level" "$MIX an integer here, struct 'Q' before it" 'var x = if (c) { fncall1(&mk, 6) } else { @@5 };
syscall(60, x);'
with A3l "in a closure" "$MIX an integer here, struct 'Q' before it" 'fn m(): i64 { var f = |z| if (z) { fncall1(&mk, 6) } else { @@5 }; return fncall1(f, 1); }
syscall(60, m());'
with A3g "in a generic, used at an i64 and an i32" "$MIX an integer here, struct 'Q' before it" 'fn g<T>(t: T): i64 { return if (c) { fncall1(&mk, 6) } else { @@5 }; }
fn m(): i64 { var n: i32 = 1; return g(1) + g<i32>(n); }
syscall(60, m());'
with K1 "control: one struct on both sides, an integer beside an integer, and a callee held in a variable" 67 'fn m(): i64 { var p = &mi; var a: Q = if (c) { fncall1(&mk, 6) } else { mk(5) }; var x = if (c) { fncall1(&mi, 4) } else { 5 }; var y = if (c) { fncall1(p, 3) } else { 5 }; return a.a * 10 + x + y; }
syscall(60, m());'

# ── B ── a captured vector as a branch
row B no "{ v } else { v } in a closure, v captured" "7:36: $WIDE
7:47: $WIDE" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
fn m(): i64 {
    var v: i64v2;
    store64(&v, 6);
    var f = |n| { var x = if (n) { v } else { v }; return x == 6; };
    return fncall1(f, 1);
}
alloc_init();
syscall(60, m());
P
with Bn "in the fn itself" "$WIDE" 'fn m(): i64 { var v: f64v2; var x = if (c) { @@v } else { @@v }; return 0; }
syscall(60, m());'
with Bw "beside an integer, in parentheses, two closures deep" "$WIDE" 'fn m(): i64 { var v: f64v2; var f = |n| { var h = |k| if (k) { @@(v) } else { 5 }; return fncall1(h, n); }; return fncall1(f, 1); }
syscall(60, m());'
with Bg "in a generic" "$WIDE" 'fn g<T>(t: T): i64 { var v: i32v4; var f = |n| if (n) { @@v } else { 5 }; return fncall1(f, 1); }
fn m(): i64 { return g(1); }
syscall(60, m());'
with K2 "control: a parameter of the name, and what a pointer to the captured vector reads" 63 'fn m(): i64 { var v: i64v2; store64(&v, 6); var f = |v| if (v) { v } else { 5 }; var h = |n| { var x = if (n) { &v } else { 0 }; return load64(x); }; return fncall1(h, 1) * 10 + fncall1(f, 3); }
alloc_init();
syscall(60, m());'

# ── C4 ── a method that returns a vector, its receiver in parentheses
row C4 no "tk((s).vv(5))" "4:45: a vector value cannot be passed to an integer parameter - 'vv' returns a vector, passed to parameter 'n' of 'tk'" <<'P'
struct S { a: i64; b: i64; }
impl S { fn vv(self, k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; } }
fn tk(n: i64): i64 { return n; }
fn m(): i64 { var s = S { 1, 2 }; return tk((s).vv(5)); }
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct S { a: i64; b: i64; }
impl S { fn vv(self, k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; } }
var g: S = S { 1, 2 };
var gp: *S = &g;
fn tk(n: i64): i64 { return n; }
fn lane(v: i64v2): i64 { return load64(&v); }
var gn = 0;
struct H { n: i64; s: S; p: *S; }
var gh: H = H { 0, g, 0 };'
VARG="a vector value cannot be passed to an integer parameter - 'vv' returns a vector, passed to parameter 'n' of 'tk'"
VASG='vector return type does not match the assigned variable'
with C4n "tk(g.vv(5)), the plain spelling" "$VARG" 'fn m(): i64 { return tk(@@g.vv(5)); }
syscall(60, m());'
with C4p "tk((*gp).vv(5))" "$VARG" 'fn m(): i64 { return tk(@@(*gp).vv(5)); }
syscall(60, m());'
with C4f "a field: o.a = (g).vv(5);" "$VASG" 'fn m(): i64 { var o = S { 1, 2 }; o.a = @@(g).vv(5); return o.a; }
syscall(60, m());'
with C4t "at top level: gn = (g).vv(5);" "$VASG" 'gn = @@(g).vv(5);
syscall(60, gn);'
with C4l "in a closure: |z| tk((gp + 0).vv(z))" "$VARG" 'fn m(): i64 { var f = |z| tk(@@(gp + 0).vv(z)); return fncall1(f, 5); }
syscall(60, m());'
with C4g "in a generic, on its own *T" "$VARG" 'fn h<T>(p: *T): i64 { return tk(@@(*p).vv(5)); }
fn m(): i64 { return h(&g); }
syscall(60, m());'
with C4b "a branch: { g.vv(5) } else { (*gp).vv(5) }, which gave a lane by either spelling" "$WIDE" 'fn m(): i64 { var x = if (g.a) { @@g.vv(5) } else { @@(*gp).vv(5) }; return x; }
syscall(60, m());'
with C4bt "... at top level, beside an integer" "$WIDE" 'var x = if (g.a) { @@(g).vv(5) } else { 5 };
syscall(60, x);'
# ... stored in a struct, its value in parentheses: `h.s = g.vv(5);` was refused, `h.s = (g.vv(5));` put a lane into the first field
with C4s "a field that is a struct: h.s = (g.vv(5));" "$VASG" 'fn m(): i64 { var h = gh; h.s = (@@g.vv(5)); return h.s.a; }
syscall(60, m());'
with C4d "through a pointer: *p = (((g).vv(5)));" "$VASG" 'fn m(p: *S): i64 { *p = ((@@(g).vv(5))); return p.a; }
syscall(60, m(&g));'
with C4o "a pointer field, h.p = (g.vv(5));, and a for step" "$VASG" 'fn m(): i64 { var h = gh; for (var i = 0; i < 1; h.s = (@@g.vv(6))) { i += 1; h.p = (@@g.vv(5)); } return h.n; }
syscall(60, m());'
with C4u "at top level: gh.s = (g.vv(5));" "$VASG" 'gh.s = (@@g.vv(5));
syscall(60, gh.s.a);'
with C4m "in a closure and in a generic" "$VASG" 'fn k<T>(t: T): i64 { gh.s = (@@g.vv(5)); return gh.s.a; }
fn m(): i64 { var f = |z| { gh.s = (@@(gp + 0).vv(z)); return 1; }; return fncall1(f, 5) + k(1); }
syscall(60, m());'
with K3p "control: ... in parentheses, into a vector and through a pointer to one" 77 'fn m(): i64 { var v: i64v2 = (g.vv(5)); var pv: *i64v2 = &v; *pv = ((g.vv(7))); var u: i64v2; u = (mk3()); return lane(v) * 10 + lane(u); }
fn mk3(): i64v2 { return g.vv(7); }
syscall(60, m());'
with K3 "control: where a vector is wanted it goes, whatever the receiver" 55 'fn m(): i64 { var v: i64v2 = (g).vv(5); return lane((*gp).vv(5)) * 10 + lane(v); }
syscall(60, m());'

# ── D2 ── the comma of a type-argument list in a store's destination
row D2 no "idp2<S, i64>(&o, 1).a = mv(5);" "4:59: $VASG" <<'P'
struct S { a: i64; b: i64; }
fn mv(k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; }
fn idp2<T, U>(x: *T, y: U): *T { return x; }
fn m(): i64 { var o = S { 3, 4 }; idp2<S, i64>(&o, 1).a = mv(5); return o.a; }
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct S { a: i64; b: i64; }
fn mv(k: i64): i64v2 { var v: i64v2; store64(&v, k); store64(&v + 8, 9); return v; }
fn idp2<T, U>(x: *T, y: U): *T { return x; }
impl S { fn m2<T, U>(self, x: T, y: U): *S { return self; } }
fn two<T, U>(x: T, y: U): (T, U) { return (x, y); }
var g: S = S { 3, 4 };'
with D2n "idp2(&g, 1).a = mv(5);, its twin with no list" "$VASG" 'fn m(): i64 { idp2(&g, 1).a = @@mv(5); return g.a; }
syscall(60, m());'
with D2m "a method: g.m2<i64, i64>(1, 2).a = mv(5);" "$VASG" 'fn m(): i64 { g.m2<i64, i64>(1, 2).a = @@mv(5); return g.a; }
syscall(60, m());'
with D2c "idp2<S, i64>(&g, 1).a += mv(5);" "$VASG" 'fn m(): i64 { idp2<S, i64>(&g, 1).a += @@mv(5); return g.a; }
syscall(60, m());'
with D2t "at top level" "$VASG" 'idp2<S, i64>(&g, 1).a = @@mv(5);
syscall(60, g.a);'
with D2l "in a closure" "$VASG" 'fn m(): i64 { var f = |z| { idp2<S, i64>(&g, z).a = @@mv(5); return g.a; }; return fncall1(f, 1); }
syscall(60, m());'
with D2g "in a generic, the list naming its own T" "$VASG" 'fn h<T>(p: *S, t: T): i64 { idp2<S, T>(p, t).a = @@mv(5); return p.a; }
fn m(): i64 { return h(&g, 1); }
syscall(60, m());'
with K4 "control: a number stored so, and a list of names filled from such a call" 57 'fn m(): i64 { var a = 0; var b = 0; idp2<S, i64>(&g, 1).a = 5; a, b = two<i64, i64>(1, 6); return g.a * 10 + a * b + 1; }
syscall(60, m());'

# ── E2 ── the first operand of a closure's expression body, behind the `|` that closes its parameters
SMK="a struct value cannot be used as an integer - 'mk' returns the struct 'P'"
row E2 no "|z| mk() & 127" "6:27: $SMK" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
fn mk(): P { var t: P = P { 5, 6 }; return t; }
fn m(): i64 { var f = |z| mk() & 127; return fncall1(f, 1); }
alloc_init();
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
fn mk(): P { var t: P = P { 5, 6 }; return t; }
fn w(n: i64): i64 { return n; }
var g: P = P { 5, 6 };'
SG="a struct value cannot be used as an integer - 'g' is the struct 'P'"
with E2n "|z| { return mk() & 127; }, its twin" "$SMK" 'fn m(): i64 { var f = |z| { return @@mk() & 127; }; return fncall1(f, 1); }
syscall(60, m());'
with E2v "|a, z| g ^ z, a name" "$SG" 'fn m(): i64 { var f = |a, z| @@g ^ z; return fncall2(f, 1, 2); }
syscall(60, m());'
with E2t "at top level" "$SMK" 'var f = |z| @@mk() | z;
syscall(60, fncall1(f, 1));'
with E2g "in a generic" "$SMK" 'fn h<T>(t: T): i64 { var f = |z| @@mk() & 127; return fncall1(f, 1); }
fn m(): i64 { return h(1); }
syscall(60, m());'
with K5 "control: a field, and a struct behind an integer, its first word (docs/guides/cyrius-guide.md, An integer operator)" 11 'fn m(): i64 { var f = |z| mk().a & 7; var h = |z| z + g; return fncall1(f, 1) + fncall1(h, 1); }
alloc_init();
syscall(60, m());'

# ── ID ── a parameter `: U`, U an integer at this call
PID() { echo "a struct value cannot be passed to an integer parameter - '$1' is the struct 'TT', passed to parameter '$2' of '$3'"; }
row ID no "idv<i64>(t)" "3:52: $(PID t x idv)" <<'P'
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn m(): i64 { var t = TT { 7, 8 }; return idv<i64>(t); }
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn two<A, B>(n: A, x: B): B { return x; }
fn gi<U>(x: U): i64 { return sizeof(U); }
fn w(n: i64): i64 { return n; }
fn pick<U>(a: U, b: U): i64 { return sizeof(U); }
impl TT { fn m<U>(self, x: U): i64 { return sizeof(U); } }
var g: TT = TT { 7, 8 };'
with IDn "w(t), the spelling with no list" "$(PID t n w)" 'fn m(): i64 { var t = TT { 7, 8 }; return w(@@t); }
syscall(60, m());'
with ID2 "two<i64, i64>(1, t)" "$(PID t x two)" 'fn m(): i64 { var t = TT { 7, 8 }; return two<i64, i64>(1, @@t); }
syscall(60, m());'
with ID3 "a narrower integer: gi<i32>((g))" "$(PID g x 'gi<i32>')" 'fn m(): i64 { return gi<i32>((@@g)); }
syscall(60, m());'
with ID4 "a method: g.m<i64>(g)" "$(PID g x TT.m)" 'fn m(): i64 { return g.m<i64>(@@g); }
syscall(60, m());'
with ID5 "U an integer by the argument before it: pick(1, g)" "$(PID g b pick)" 'fn m(): i64 { return pick(1, @@g); }
syscall(60, m());'
with IDt "at top level" "$(PID g x idv)" 'var x = idv<i64>(@@g);
syscall(60, x);'
with IDl "in a closure, a captured struct" "$(PID t x gi)" 'fn m(): i64 { var t = TT { 7, 8 }; var f = |z| gi<i64>(@@t) + z; return fncall1(f, 1); }
alloc_init();
syscall(60, m());'
with IDg "in a generic that nothing calls" "$(PID g x idv)" 'fn h<T>(y: T): i64 { return idv<i64>(@@g); }
syscall(60, 3);'
with IDu "in a generic, its own T, used at an i64" "$(PID g x gi)" 'fn h<T>(y: T): i64 { return gi<T>(@@g); }
fn m(): i64 { return h(g) + h(1); }
syscall(60, m());'
with K6 "control: the generic at the struct alone, a word, and a struct where U is one" 57 'fn h<T>(y: T): i64 { return gi<T>(g); }
fn m(): i64 { var t = idv<TT>(g); return h(g) + idv<i64>(5) + pick(g, t) + idv(g).b + gi<i64>(t.a) + idv<i64>(-1) + 5; }
syscall(60, m());'

# ── AZ ── `&az` of an array of structs is a pointer to one
row AZ no "var p: *P = &az;, az a Z[2]" "7:17: cannot initialise 'p: *P' from '&az', a '*Z' - a pointer to a different struct type" <<'P'
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
fn m(): i64 {
    var az: Z[2];
    var z: *Z = &az;
    z.y = 1; z.x = 2; z.z = 7;
    var p: *P = &az;
    return p.a == 1;
}
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
struct H { p: *P; z: *Z; }
struct Bx<T> { v: T; k: i64; }
fn take(p: *P): i64 { return p.a; }
fn takez(p: *Z): i64 { p.z = 7; return p.z; }
var gaz: Z[2];
var gp: *P = 0;'
DT='- a pointer to a different struct type'
APASS() { echo "cannot pass '$1' to a parameter of a different struct type in a call to 'take'"; }
with AZa "take(&az)" "$(APASS az)" 'fn m(): i64 { var az: Z[2]; return take(@@&az); }
syscall(60, m());'
with AZn "take(&z), its twin" "$(APASS z)" 'fn m(): i64 { var z = Z { 1, 2, 7 }; return take(@@&z); }
syscall(60, m());'
with AZf "a field, h.p = &az;" "cannot assign 'h.p: *P' from '&az', a '*Z' $DT" 'fn m(): i64 { var az: Z[2]; var h: H; h.p = @@&az; return 0; }
syscall(60, m());'
with AZt "at top level, a global array: gp = &gaz;" "cannot assign 'gp: *P' from '&gaz', a '*Z' $DT" 'gp = @@&gaz;
syscall(60, 0);'
with AZl "in a closure, a captured array" "$(APASS az)" 'fn m(): i64 { var az: Z[2]; var f = |n| take(@@&az) + n; return fncall1(f, 1); }
alloc_init();
syscall(60, m());'
with AZg "in a generic" "$(APASS az)" 'fn g<T>(t: T): i64 { var az: Z[2]; return take(@@&az); }
fn m(): i64 { return g(1); }
syscall(60, m());'
# ... an array whose element is no plain name: a generic's T at a struct, an instance of a generic struct
with AZT "an array of T at a Z, in a generic" "cannot initialise 'p: *P' from '&a', a '*Z' $DT" 'fn g<T>(t: T): i64 { var a: T[2]; var p: *P = @@&a; return p.a; }
fn m(): i64 { var z = Z { 1, 2, 7 }; return g(z); }
syscall(60, m());'
with AZb "an array of Bx<i64>, taken by a *P" "$(APASS a)" 'fn m(): i64 { var a: Bx<i64>[2]; return take(@@&a); }
syscall(60, m());'
with AZB "an array of Bx<T>, in a generic: gp = &a;" "cannot assign 'gp: *P' from '&a', a '*Bx<i64>' $DT" 'fn g<T>(t: T): i64 { var a: Bx<T>[2]; gp = @@&a; return 1; }
fn m(): i64 { return g(1); }
syscall(60, m());'
with K7T "control: ... at a P, at an i64, and an instance where its own pointer is wanted" 54 'fn g<T>(t: T): i64 { var a: T[2]; store64(&a, 4); var p: *P = &a; return p.a; }
fn h<T>(t: T): i64 { var a: Bx<T>[2]; var p: *Bx<T> = &a; p.k = 5; return p.k; }
fn m(): i64 { var q = P { 1, 2 }; return (g(q) + g(1)) / 2 + h(1) * 10; }
syscall(60, m());'
with K7 "control: a *Z, an untyped name and a byte array given to a *P" 63 'fn m(): i64 { var az: Z[2]; var z: *Z = &az; var h: H; h.z = &az; var w = &az; var by[16]; store64(&by, 1); z.y = 1; z.x = 0; return takez(&az) * 8 + (z == h.z) + take(&by) * 2 + take(w) * 4; }
syscall(60, m());'

# ── O ── the address of another struct, assigned to a struct
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
struct W { n: i64; s: P; }
var g: P = P { 1, 2 };
var gz: Z = Z { 1, 2, 7 };'
OCP() { echo "cannot copy '$1' into a variable of a different struct/vector type: '$2'"; }
with Oa "o = &z;" "$(OCP '&z' o)" 'fn m(): i64 { var o = P { 1, 2 }; var z = Z { 1, 2, 7 }; o = @@&z; return o.a; }
syscall(60, m());'
with On "o = pz;, its twin" "$(OCP pz o)" 'fn m(): i64 { var o = P { 1, 2 }; var pz: *Z = &gz; o = @@pz; return o.a; }
syscall(60, m());'
with Of "a field, w.s = &z;" "cannot copy '&z' into a struct field of a different struct type: 's'" 'fn m(): i64 { var w: W; var z = Z { 1, 2, 7 }; w.s = @@&z; return w.s.a; }
syscall(60, m());'
with Op "*p = &z;" "$(OCP '&z' p)" 'fn m(p: *P): i64 { var z = Z { 1, 2, 7 }; *p = @@&z; return p.a; }
syscall(60, m(&g));'
with Oz "an array of another struct, o = &az;" "$(OCP '&az' o)" 'fn m(): i64 { var o = P { 1, 2 }; var az: Z[2]; o = @@&az; return o.a; }
syscall(60, m());'
with Ot "at top level" "$(OCP '&gz' g)" 'g = @@&gz;
syscall(60, g.a);'
with Ol "in a closure" "$(OCP '&gz' g)" 'fn m(): i64 { var f = |n| { g = @@&gz; return n; }; return fncall1(f, 1); }
syscall(60, m());'
with Og "in a generic" "$(OCP '&gz' g)" 'fn h<T>(t: T): i64 { g = @@&gz; return g.a; }
fn m(): i64 { return h(1); }
syscall(60, m());'

# ── OD, OB ── a pointer of another depth, and a branch that points at another struct, assigned to a struct
FCP() { echo "cannot copy '$1' into a struct field of a different struct type: 's'"; }
with OD "o = &p;, the address of a pointer" "$(OCP '&p' o)" 'fn m(): i64 { var o = P { 1, 2 }; var p: *P = &g; o = @@&p; return o.b; }
syscall(60, m());'
with ODh "o = &h;, of a handle" "$(OCP '&h' o)" 'fn m(): i64 { var o = P { 1, 2 }; var h: P = &g; o = @@&h; return o.b; }
syscall(60, m());'
with ODn "o = pp;, its twin" "$(OCP pp o)" 'fn m(): i64 { var o = P { 1, 2 }; var p: *P = &g; var pp: **P = &p; o = @@pp; return o.b; }
syscall(60, m());'
with ODf "a field, w.s = (&p);" "$(FCP '&p')" 'fn m(): i64 { var w: W; var p: *P = &g; w.s = (@@&p); return w.s.b; }
syscall(60, m());'
with ODq "*q = &p; and a for step" "$(OCP '&p' q)" 'fn m(q: *P): i64 { var p: *P = &g; *q = @@&p; return q.b; }
syscall(60, m(&g));'
with ODs "a for step" "$(OCP '&p' o)" 'fn m(): i64 { var o = P { 1, 2 }; var p: *P = &g; for (var i = 0; i < 1; o = @@&p) { i = i + 1; } return o.b; }
syscall(60, m());'
with ODt "at top level" "$(OCP '&gq' g)" 'var gq: *P = &g;
g = @@&gq;
syscall(60, g.b);'
with ODl "in a closure" "$(OCP '&p' g)" 'fn m(): i64 { var p: *P = &g; var f = |n| { g = @@&p; return n; }; return fncall1(f, 1); }
syscall(60, m());'
with ODu "in a generic that nothing calls, into a field" "$(FCP '&p')" 'fn h<T>(t: T): i64 { var w: W; var p: *P = &g; w.s = @@&p; return w.s.b; }
syscall(60, 3);'
with OB "o = if (c) { &gz } else { &gz };" "$(OCP '&gz' o)" 'fn m(): i64 { var o = P { 1, 2 }; o = if (o.a) { @@&gz } else { &gz }; return o.b; }
syscall(60, m());'
with OBp "a field, w.s = if (c) { &g } else { pz };" "$(FCP pz)" 'fn m(): i64 { var w: W; var pz: *Z = &gz; w.s = if (g.a) { &g } else { @@pz }; return w.s.b; }
syscall(60, m());'
with OBd "branches of another depth, a **P and &p of a *P" "$(OCP pp o)" 'fn m(): i64 { var o = P { 1, 2 }; var p: *P = &g; var pp: **P = &p; o = if (o.a) { @@pp } else { &p }; return o.b; }
syscall(60, m());'
with OBs "a field, a Str: w.s = &names; and { &u } else { ps }" "$(FCP '&names')" 'include "lib/string.cyr"
include "lib/str.cyr"
fn m(): i64 { var w: W; var names: Str[2]; w.s = @@&names; w.s = if (g.a) { @@&names } else { &names }; return w.s.b; }
syscall(60, m());'
with OBt "... an inline Str and a *Str" "$(FCP '&u')" 'include "lib/string.cyr"
include "lib/str.cyr"
fn m(): i64 { var w: W; var u = Str { "ab", 2 }; var ps: *Str = &u; w.s = @@&u; w.s = if (g.a) { @@&u } else { ps }; return w.s.b; }
syscall(60, m());'
with K11 "control: what points at no struct is stored as a *i64 is, a handle and a pointer rebind" 9 'fn m(): i64 {
    var o = P { 1, 2 }; var n = 7; var pn: *i64 = &n; var b[16]; var r = 0;
    o = pn; r += (o.a == pn);
    o = &n; r += (o.a == &n);
    o = &b; r += (o.a == &b) + (o.b == 2);
    var w: W; w.s = &n; r += (w.s.a == &n);
    var pw: *P = 0; var pq: *P = &g; pw = pq; r += (pw == &g);
    var h: P = 0; h = pq; r += h.b + (h.a == 1);
    return r;
}
syscall(60, m());'

# ── DA ── a struct declared from the address of another
with DA "var x: P = &z;" "$(OCP '&z' x)" 'fn m(): i64 { var z = Z { 1, 2, 7 }; var x: P @@= &z; return x.a; }
syscall(60, m());'
with DAn "var x: P = pz;, its twin" "$(OCP pz x)" 'fn m(): i64 { var pz: *Z = &gz; var x: P @@= pz; return x.a; }
syscall(60, m());'
with DAz "an array of another struct, in parentheses" "$(OCP '&az' x)" 'fn m(): i64 { var az: Z[2]; var x: P @@= (&az); return x.a; }
syscall(60, m());'
with DAd "the declaration zone, a global declared below" "$(OCP '&gy' x)" 'var x: P = @@&gy;
var gy: Z = Z { 1, 2, 7 };
syscall(60, x.a);'
with DAt "after the first statement" "$(OCP '&gz' x)" 'g.a = 1;
var x: P @@= &gz;
syscall(60, x.a);'
with DAl "in a closure, a captured struct" "$(OCP '&z' x)" 'fn m(): i64 { var z = Z { 1, 2, 7 }; var f = |n| { var x: P @@= &z; return x.b + n; }; return fncall1(f, 1); }
syscall(60, m());'
with DAg "in a generic, its own T at a Z" "$(OCP '&t' x)" 'fn h<T>(t: T): i64 { var x: P @@= &t; return x.b; }
fn m(): i64 { return h(gz); }
syscall(60, m());'
with DAp "a pointer of another depth: &p of a pointer" "$(OCP '&p' x)" 'fn m(): i64 { var p: *P = &g; var x: P @@= &p; return x.a; }
syscall(60, m());'
with DAh "... &h of a handle" "$(OCP '&h' x)" 'fn m(): i64 { var h: P = &g; var x: P @@= &h; return x.a; }
syscall(60, m());'
with DAb "a branch of an if-expression: { &g } else { &gz }" "$(OCP '&gz' x)" 'fn m(): i64 { var x: P @@= if (g.a) { &g } else { &gz }; return x.b; }
syscall(60, m());'
with DAc "... { pz } else { pz }" "$(OCP pz x)" 'fn m(): i64 { var pz: *Z = &gz; var x: P @@= if (g.a) { pz } else { pz }; return x.b; }
syscall(60, m());'
with K10 "control: a handle on its own struct, on memory of no type, on a branch, and an instance of its own in a generic" 74 'struct Bx<T> { v: T; k: i64; }
fn h<T>(t: T): i64 { var b: Bx<i32>; b.v = 1; b.k = 40; var x: Bx<T> = &b; return x.k; }
fn m(): i64 {
    var o = P { 1, 2 }; var x: P = &o; o.a = 10;
    var b[16]; store64(&b + 8, 5); var y: P = &b;
    var n = 7; var z: Q1 = &n;
    var c: P = if (g.a) { &o } else { &g };
    var one: i32 = 1;
    return h<i32>(one) + x.a + y.b + z.a + c.a + c.b;
}
struct Q1 { a: i64; }
syscall(60, m());'

# ── EL ── the first element of an array of structs
with EL "tk(*(&az))" "a struct value cannot be passed to an integer parameter - '*(&az)' is the struct 'P', passed to parameter 'n' of 'tk'" 'fn tk(n: i64): i64 { return n; }
fn m(): i64 { var az: P[2]; return tk(@@*(&az)); }
syscall(60, m());'
with ELn "tk(*(&g)), its twin" "a struct value cannot be passed to an integer parameter - '*(&g)' is the struct 'P', passed to parameter 'n' of 'tk'" 'fn tk(n: i64): i64 { return n; }
fn m(): i64 { return tk(@@*(&g)); }
syscall(60, m());'
with ELz "*(&az) = z;, another struct" "$(OCP z az)" 'fn m(): i64 { var az: P[2]; var z = Z { 1, 2, 7 }; *(&az) = @@z; return 0; }
syscall(60, m());'
with ELg "var x: Z = *(&gp);, a global array, at top level" "$(OCP '*(&gp)' x)" 'var gp: P[2];
g.a = 1;
var x: Z @@= *(&gp);
syscall(60, 0);'

# ── AP ── the first element of an array of pointers, `*(&pa)`, beside its twin with a pointer
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct Z { x: i64; y: i64; w: i64; }
struct W { z: Z; q: *Z; s: Str; }
var g: P = P { 1, 2 };
var gz: Z = Z { 7, 8, 9 };
fn tz(p: *Z): i64 { return p.w; }
fn vz(z: Z): i64 { return z.w; }
fn tk(n: i64): i64 { return n; }'
for x in ' = 0' '[2]'; do
    D="var X: *P$x;"
    with AP "var q: *Z = *(&X); $D" "cannot initialise 'q: *Z' from '*(&X)', a '*P' $DT" "fn m(): i64 { $D store64(&X, &g); var q: *Z = @@*(&X); return q.w; }
syscall(60, m());"
    with APa "w.q = *(&X); $D" "cannot assign 'w.q: *Z' from '*(&X)', a '*P' $DT" "$D
fn m(): i64 { store64(&X, &g); var w: W; w.q = @@*(&X); return w.q.w; }
syscall(60, m());"
    with APb "tz(*(&X)), in a closure and through &tz too; $D" "cannot pass '*(&X)' to a parameter of a different struct type in a call to 'tz'" "fn m(): i64 { $D store64(&X, &g); var f = |n| tz(@@*(&X)) + n; var c = callptr(&tz, @@*(&X)); return tz(@@*(&X)) + fncall1(f, 1) + c; }
syscall(60, m());"
    with APc "vz(**(&X)), in a generic; $D" "cannot pass '**(&X)' to a parameter of a different struct type in a call to 'vz'" "fn k<T>(t: T): i64 { $D store64(&X, &g); return vz(@@**(&X)); }
fn m(): i64 { return k(1); }
syscall(60, m());"
    with APd "var z: Z = **(&X); z = **(&X); at top level; $D" "$(OCP '**(&X)' z)" "$D
store64(&X, &g);
var z: Z @@= **(&X);
z = @@**(&X);
syscall(60, z.w);"
    with APe "z = *(&X); $D" "$(OCP '*(&X)' z)" "fn m(): i64 { $D store64(&X, &g); var z = gz; z = @@*(&X); return z.w; }
syscall(60, m());"
    with APf "tk(**(&X)); $D" "a struct value cannot be passed to an integer parameter - '**(&X)' is the struct 'P', passed to parameter 'n' of 'tk'" "fn m(): i64 { $D store64(&X, &g); return tk(@@**(&X)); }
syscall(60, m());"
    with APg "return **(&X); from a fn of an i64; $D" "a struct value cannot be returned as i64 - '**(&X)' is the struct 'P'" "fn m(): i64 { $D store64(&X, &g); return @@**(&X); }
syscall(60, m());"
    with APh "w.s = *(&X);, a Str; $D" "cannot copy '*(&X)' into a struct field of a different struct type: 's'" "fn m(): i64 { $D store64(&X, &g); var w: W; w.s = @@*(&X); return 1; }
syscall(60, m());"
    with APi "***(&X); $D" "cannot dereference '**(&X)': it is an inline struct value (struct 'P'), not a pointer - use '**(&X)' itself" "fn m(): i64 { $D store64(&X, &g); return @@***(&X); }
syscall(60, m());"
    with APj "vz(*X), in a closure and a generic too; $D" "cannot pass '*X' to a parameter of a different struct type in a call to 'vz'" "fn k<T>(t: T): i64 { $D store64(&X, &g); return vz(@@*X); }
fn m(): i64 { $D store64(&X, &g); var f = |n| vz(@@*X) + n; return k(1) + fncall1(f, 1) + callptr(&vz, @@*X); }
syscall(60, m());"
    with APk "var z: Z = *X; z = *X; at top level; $D" "$(OCP '*X' z)" "$D
store64(&X, &g);
var z: Z @@= *X;
z = @@*X;
syscall(60, z.w);"
    with APl "w.z = *X; $D" "cannot copy '*X' into a struct field of a different struct type: 'z'" "fn m(): i64 { $D store64(&X, &g); var w: W; w.z = @@*X; return 1; }
syscall(60, m());"
    with APm "return *X; from a fn of an i64; $D" "a struct value cannot be returned as i64 - '*X' is the struct 'P'" "fn m(): i64 { $D store64(&X, &g); return @@*X; }
syscall(60, m());"
    with APn "**X; $D" "cannot dereference '*X': it is an inline struct value (struct 'P'), not a pointer - use '*X' itself" "fn m(): i64 { $D store64(&X, &g); return @@**X; }
syscall(60, m());"
    with APp "var q: *Z = X;, in a fn, a closure, at top level; $D" "cannot initialise 'q: *Z' from 'X', a '*P' $DT" "$D
fn m(): i64 { $D var q: *Z = @@X; var f = |n| { var q: *Z = @@X; return n; }; return fncall1(f, 1); }
g.a = 1;
var q: *Z = @@X;
syscall(60, m());"
    with APq "q = X;, in parentheses, a for step; $D" "cannot assign 'q: *Z' from 'X', a '*P' $DT" "fn m(): i64 { $D var q: *Z = 0; q = @@X; q = (@@X); for (var i = 0; i < 1; q = @@X) { i += 1; } return q.w; }
syscall(60, m());"
    with APr "w.q = X; $D" "cannot assign 'w.q: *Z' from 'X', a '*P' $DT" "fn m(): i64 { $D var w: W; w.q = @@X; return 1; }
syscall(60, m());"
    with APs "return X; $D" "cannot return 'X', a '*P', from 'm', which returns '*Z' $DT" "$D
fn m(): *Z { return @@X; }
syscall(60, m().w);"
    with APt "vz(X), a struct by value; $D" "cannot pass 'X' to a parameter of a different struct type in a call to 'vz'" "fn m(): i64 { $D store64(&X, &g); return vz(@@X); }
syscall(60, m());"
    with APu "var q: **P = X; $D" "cannot initialise 'q: **P' from 'X', a '*P' - a pointer of another depth" "fn m(): i64 { $D var q: **P = @@X; return 1; }
syscall(60, m());"
    D2="var Y: **P$x;"
    with APo "*Y = &gz; $D2" "cannot assign '*Y: *P' from '&gz', a '*Z' $DT" "var gp: *P = &g;
fn m(): i64 { $D2 store64(&Y, &gp); *Y = @@&gz; return 1; }
syscall(60, m());"
    with K20 "control: its own struct's places, and a word where a word is wanted; $D" 73 "fn m(): i64 { $D store64(&X, &g); var q: *P = *(&X); var a = *(&X); var h: P = *(&X); var z: Z = a; *(&X) = 0; *(&X) = a; return (q == a) + (h.b == 2) * 2 + (z.x == 1) * 4 + (**(&X)).b * 33; }
syscall(60, m());"
    with K24 "control: X in the places of its own type, and in a word's; $D" 20 "$D
fn r(): *P { return X; }
fn m(): i64 { store64(&X, &g); var q: *P = X; var n = q.b; q = X; n += q.b; var h: P = X; n += h.b; h = X; n += h.b; n += r().b; var i: i64 = X; n += (i == q) * 10; return n; }
syscall(60, m());"
done
with APv "an array of pointers for a pointer to another struct: said once" "cannot pass array 'pa' to pointer parameter 'p' of 'tz' - an array's name is its first element; pass &pa for its address" 'fn m(): i64 { var pa: *P[2]; return tz(@@pa); }
syscall(60, m());'
with K9n "control: the names of such arrays stay words" 40 'fn m(): i64 { var a: i64[2]; var n = 9; a[0] = &n; var b[16]; store64(&b, &n); return *a + *b + load64(a) + *(a + 0) + (load64(b) == 9) * 4; }
syscall(60, m());'
with K9 "control: an array of integers, a byte array and a scalar of the name in a block stay words" 25 'fn m(): i64 { var a: i32[2]; a[0] = 4; var b[16]; store64(&b, 9); var az: P[2]; if (g.a) { var az = 5; return *(&a) + *(&b) + *(&az) + 7; } return load64(&az); }
syscall(60, m());'

# ── SP ── another struct of 8 bytes, from a call by name, in a pointer's place
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
struct Q { a: i64; }
struct W { q: Q; p: *P; pq: *Q; }
fn mkq(): Q { var q = Q { 5 }; return q; }
impl W { fn mq(self): Q { return self.q; } }
var g: P = P { 1, 2 };
var gq: Q = Q { 3 };
var gp: *P = &g;
var w: W = W { gq, &g, &gq };'
QCP() { echo "cannot copy '$1' into a variable of a different struct/vector type: '$2'"; }
with SP "a pointer field: w.p = mkq();" "$(QCP mkq p)" 'fn m(): i64 { w.p = @@mkq(); return 3; }
syscall(60, m());'
with SPn "w.p = w.mq();, its twin" "$(QCP W.mq p)" 'fn m(): i64 { w.p = w.mq()@@; return 3; }
syscall(60, m());'
with SPp "through a pointer to a pointer: *pp = (mkq());" "$(QCP mkq pp)" 'fn m(pp: **P): i64 { *pp = (@@mkq()); return 3; }
syscall(60, m(&gp));'
with SPt "at top level" "$(QCP mkq p)" 'w.p = @@mkq();
syscall(60, 3);'
with SPl "in a closure" "$(QCP mkq p)" 'fn m(): i64 { var f = |n| { w.p = @@mkq(); return n; }; return fncall1(f, 1); }
syscall(60, m());'
with SPg "in a generic" "$(QCP mkq p)" 'fn h<T>(t: T): i64 { w.p = @@mkq(); return 3; }
fn m(): i64 { return h(1); }
syscall(60, m());'
with K8 "control: one of its own struct is copied through the pointer, and the word is stored by name" 58 'fn m(): i64 { w.pq = mkq(); w.p = mkq().a; return gq.a * 10 + (w.p == 5) + 7; }
syscall(60, m());'

# ── DC ── a destructure and a tuple of what a call through `&f` returns
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct P { a: i64; b: i64; }
struct P3 { a: i64; b: i64; c: i64; }
fn two(): (i64, f64) { return (3, 1.5); }
fn und() { return (3, 4); }
fn one(): i64 { return 7; }
fn mk(): P { var p = P { 3, 4 }; return p; }
fn mk3(): P3 { var p = P3 { 3, 4, 5 }; return p; }'
DCN="multi-value destructure count does not match the fn's declared return arity"
DC1="multi-value destructure binds 2 names, but 'one' returns 1 value - bind it to one name: \`var x = f(..);\`"
DC2="multi-value destructure binds 3 names, but 'und' returns 2 values - bind 2 names: \`var a, b = f(..);\`"
DC3="cannot destructure 'mk3' - it returns struct 'P3', which is not in registers - bind it to one name: \`var x = mk3(..);\`"
with DC "var a, b, c = callptr(&two);" "$DCN" 'fn m(): i64 { var a, b, c = @@callptr(&two); return a; }
syscall(60, m());'
with DCn "var a, b, c = two();, its twin" "$DCN" 'fn m(): i64 { var a, b, c = @@two(); return a; }
syscall(60, m());'
with DCo "one value, in parentheses" "$DC1" 'fn m(): i64 { var a, b = (@@fncall0(&one)); return a; }
syscall(60, m());'
with DCu "an undeclared return" "$DC2" 'fn m(): i64 { var a, b, c = @@callptr(&und); return a; }
syscall(60, m());'
with DCs "a struct over 16 bytes" "$DC3" 'fn m(): i64 { var a, b = @@callptr(&mk3); return a; }
syscall(60, m());'
with DCa "assigned: a, b = callptr(&mk);" "cannot re-assign from 'mk' - it returns struct 'P', not multiple values" 'fn m(): i64 { var a = 0; var b = 0; a, b = @@callptr(&mk); return a; }
syscall(60, m());'
with DCz "in the declaration zone" "$DC1" 'var a, b = @@callptr(&one);
syscall(60, a);'
with DCt "a tuple of other types" "cannot capture 'two' into tuple (i64, i64) - it returns 2 values, (i64, f64)" 'fn m(): i64 { var t: (i64, i64) = @@callptr(&two); return t.0; }
syscall(60, m());'
with DCr "forwarded: return callptr(&one); from a fn of two" "'fw' returns 2 values - return (a, b)" 'fn fw(): (i64, i64) { return @@callptr(&one); }
fn m(): i64 { var a, b = fw(); return a; }
syscall(60, m());'
with DCq "return one();, its twin" "'fw' returns 2 values - return (a, b)" 'fn fw(): (i64, i64) { return @@one(); }
fn m(): i64 { var a, b = fw(); return a; }
syscall(60, m());'
with K12 "control: the right count, a struct of two words, the right tuple, and a callee in a variable" 48 'fn m(): i64 {
    var a, b = callptr(&und);
    var c, d = callptr(&mk);
    var t: (i64, f64) = callptr(&two);
    var p = &one;
    var e, f = callptr(p);
    return a * b + c * d + t.0 * 5 + f64_to(t.1 * 2.0) - 1 + e;
}
syscall(60, m());'

# ── MV ── a call of several values through `&f` where one struct or one tuple is wanted. Each program holds the twin by name too
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct Q { a: i64; }
struct W { n: i64; s: P; t: (i64, i64); p: *P; }
struct U { u: Str; n: i64; }
struct O { k: i64; i: U; }
fn two(): (i64, i64) { return (3, 4); }
fn und(k) { return (k, k + 1); }
fn thr(): (i64, i64, i64) { return (3, 4, 5); }
fn usep(x: P): i64 { return x.a * 10 + x.b; }
fn useq(x: Q): i64 { return x.a; }
fn uset(x: (i64, i64)): i64 { return x.0 * 10 + x.1; }
fn usen(n: i64): i64 { return n; }
fn genp<T>(n: T, x: P): i64 { return x.b; }
impl P { fn mp(self, x: P): i64 { return x.a; } fn mt(self, x: (i64, i64)): i64 { return x.0; } }
var g: P = P { 1, 2 };
var wm[64];
var w: W = &wm;'
MV() { echo "a multi-value call '$1' $2 - bind it first: \`var a, b = $1(..);\`"; }
MVT() { echo "a multi-value call 'two' is not $1 - bind it first: \`var t: (i64, i64) = two(..);\`, then $2 \`t\`"; }
with MVd "declared" "$(MV two "does not initialize struct 'P'")" 'fn m(): i64 { var x: P = @@two(); var y: P = @@callptr(&two); var z: P = (@@fncall0(&two)); return x.b + y.b + z.b; }
syscall(60, m());'
with MVda "declared: a struct of 8 bytes, a counted return, arguments" "$(MV und "does not initialize struct 'Q'")" 'fn m(): i64 { var x: Q = @@und(3); var y: Q = @@callptr(&und, 3); var z: Q = @@fncall1((&und), 3); return x.a + y.a + z.a; }
syscall(60, m());'
with MVdz "in the declaration zone, three values" "a multi-value call 'thr' does not initialize struct 'P' - bind it first: \`var a, b, c = thr(..);\`" 'var x: P = @@thr();
var y: P = @@callptr(&thr);
syscall(60, x.b + y.b);'
with MVa "assigned: a local, a global, through a pointer, in a for step" "$(MV two "is not assigned to struct 'P'")" 'fn m(): i64 {
    var o = P { 1, 2 }; var q: *P = &o; var pq: **P = &q;
    o = @@two(); o = @@callptr(&two); o = @@fncall0(&two); g = @@callptr(&two); *q = @@callptr(&two); *q = (@@fncall0(&two)); *(&o) = @@callptr(&two);
    w.p = @@two(); w.p = @@callptr(&two); *pq = @@fncall0(&two);
    for (var i = 0; i < 1; o = @@callptr(&two)) { i += 1; }
    return o.b;
}
syscall(60, m());'
with MVs "a Str" "$(MV two "is not assigned to struct 'Str'")" 'fn m(): i64 { var s = str_from("a"); s = @@two(); s = @@callptr(&two); s = (@@fncall0(&two)); return 7; }
syscall(60, m());'
with MVf "a field" "$(MV two "is not stored into a struct 'P' field")" 'fn m(h: *W): i64 { h.s = @@two(); h.s = @@callptr(&two); h.s = (@@fncall0(&two)); w.s = @@callptr(&two); return h.s.b; }
syscall(60, m(w));'
with MVu "the Str of a literal, and of a literal in a literal" "$(MV two "is not stored into a struct 'Str' field")" 'fn m(): i64 { var x = U { @@two(), 1 }; var y = U { @@callptr(&two), 1 }; var z = U { (@@fncall0(&two)), 1 }; var o = O { 1, @@two(), 2 }; var q = O { 1, @@callptr(&two), 2 };
    return x.n + y.n + z.n + o.k + q.k; }
syscall(60, m());'
with MVk "a tuple field" "$(MVT "stored into a tuple field" store)" 'fn m(h: *W): i64 { h.t = @@two(); h.t = @@callptr(&two); h.t = (@@fncall0(&two)); return h.t.1; }
syscall(60, m(w));'
with MVp "an argument" "$(MV two "is not a struct 'P' argument")" 'fn m(): i64 {
    var o = P { 1, 2 };
    return usep(@@two()) + usep(@@callptr(&two)) + usep((@@callptr(&two))) + usep(@@fncall0(&two)) + usep(x: @@callptr(&two)) + o.mp(@@callptr(&two))
        + genp(1, @@callptr(&two)) + genp<i64>(1, @@fncall0(&two)) + callptr(&usep, @@callptr(&two)) + fncall1(&usep, @@fncall0(&two));
}
syscall(60, m());'
with MVq "an argument of 8 bytes" "$(MV und "is not a struct 'Q' argument")" 'fn m(): i64 { return useq(@@und(3)) + useq(@@callptr(&und, 3)) + useq((@@fncall1(&und, 3))); }
syscall(60, m());'
with MVt "a tuple argument" "$(MVT "a tuple argument" pass)" 'fn m(): i64 {
    var o = P { 1, 2 };
    return uset(@@two()) + uset(@@callptr(&two)) + uset((@@callptr(&two))) + uset(@@fncall0(&two)) + uset(x: @@callptr(&two)) + o.mt(@@callptr(&two))
        + callptr(&uset, @@callptr(&two));
}
syscall(60, m());'
with MVr "returned" "$(MV two "is not returned as struct 'Q'")" 'fn a(): Q { return @@two(); }
fn b(): Q { return @@callptr(&two); }
fn c(): Q { return (@@fncall0(&two)); }
fn m(): i64 { return a().a + b().a + c().a; }
syscall(60, m());'
with MVx "at top level" "$(MV two "is not a struct 'P' argument")" 'var n = usep(@@two()) + usep(@@callptr(&two)) + usep(@@fncall0(&two));
syscall(60, n);'
with MVl "in a closure" "$(MV two "does not initialize struct 'P'")" 'fn m(): i64 { var f = |k| { var x: P = @@two(); var y: P = @@callptr(&two); return x.b + y.b + k; }; return fncall1(f, 1); }
syscall(60, m());'
with MVg "in a generic" "$(MV two "is not a struct 'P' argument")" 'fn h<T>(k: T): i64 { return usep(@@two()) + usep(@@callptr(&two)) + usep(@@fncall0(&two)); }
fn m(): i64 { return h(1); }
syscall(60, m());'
with MVm "in a method" "$(MV two "is not assigned to struct 'P'")" 'impl Q { fn mm(self): i64 { var o = P { 1, 2 }; o = @@two(); o = @@callptr(&two); return o.b; } }
fn m(): i64 { var q = Q { 1 }; return q.mm(); }
syscall(60, m());'
with K13 "control: two names, a tuple, a number, a pointer whose word is the first value, and a callee in a variable" 36 'fn fw(): (i64, i64) { return callptr(&two); }
fn m(): i64 {
    var a, b = callptr(&two);
    var t: (i64, i64) = fncall0(&two); t = callptr(&two);
    var c, d = fw();
    var x: *P = &g; w.p = callptr(&und, &g); w.p.b = 5; *(&x) = callptr(&und, &g);
    var p = &und; var h: P = callptr(p, &g);
    return a + b + t.0 + t.1 + c + d + usen(callptr(&two)) + uset(t) - 27 + h.b * (w.p == x);
}
syscall(60, m());'

# ── HR ── a handle bound to a pointer to another struct
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
struct Q { a: i64; }
struct W { n: i64; p: *P; }
var g: P = P { 1, 2 };
var gz: Z = Z { 1, 2, 7 };
var gq: Q = Q { 4 };
var gh: P = &g;
fn mkz(): *Z { return &gz; }
fn mkp(): *P { return &g; }'
QHR() { echo "cannot copy '$1' into a variable of a different struct/vector type: '$2'"; }
with HR "h = pz;" "$(QHR pz h)" 'fn m(pz: *Z, p: *P, c): i64 {
    var h: P @@= pz; h = @@pz; h = (@@pz); h = @@pz + 0; h = if (c) { p } else { @@pz };
    for (var i = 0; i < 1; h = @@pz) { i += 1; }
    return h.b;
}
syscall(60, m(&gz, &g, 1));'
with HRa "h = &z;" "$(QHR '&z' h)" 'fn m(): i64 { var z = Z { 1, 2, 7 }; var h: P @@= &z; h = @@&z; h = ((@@&z)); h = if (h.a) { @@&z } else { &g }; return h.b; }
syscall(60, m());'
with HRd "of another depth: h = pp;" "$(QHR pp h)" 'fn m(pp: **P): i64 { var h: P @@= pp; h = @@pp; return h.b; }
var gp: *P = &g;
syscall(60, m(&gp));'
with HRe "h = &p; and h = &h2;, their words" "$(QHR '&p' h)" 'fn m(): i64 { var p: *P = &g; var h: P @@= &p; h = @@&p; if (h.b) { var p: P = &g; h = @@&p; } return h.b; }
syscall(60, m());'
with HRc "a call: h = mkz(); of 8 bytes" "$(QHR 'mkz()' h)" 'fn m(): i64 { var h: Q @@= mkz(); h = @@mkz(); h = (@@mkz()); return h.a; }
syscall(60, m());'
with HRg "a global handle, in a fn and at top level" "$(QHR '&gz' gh)" 'fn m(): i64 { gh = @@&gz; return gh.b; }
gh = @@&gz;
syscall(60, m());'
with HRl "in a closure" "$(QHR '&gz' h)" 'fn m(): i64 { var f = |n| { var h: P = &g; h = @@&gz; return h.b + n; }; return fncall1(f, 1); }
syscall(60, m());'
with HRt "in a generic" "$(QHR '&gz' h)" 'fn k<T>(t: T): i64 { var h: P = &g; h = @@&gz; return h.b; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with HRm "in a method" "$(QHR pz h)" 'impl P { fn mm(self, pz: *Z): i64 { var h: P = &g; h = @@pz; return h.b; } }
syscall(60, g.mm(&gz));'
with HRq "a *P has its own words, once" "cannot assign 'p: *P' from '&gz', a '*Z' - a pointer to a different struct type" 'fn m(): i64 { var p: *P = &g; p = @@&gz; p = (@@&gz); return p.b; }
syscall(60, m());'
with HRw "and so has a pointer field" "cannot assign 'w.p: *P' from '&gz', a '*Z' - a pointer to a different struct type" 'fn m(): i64 { var w = W { 0, &g }; w.p = @@&gz; w.p = (@@&gz); w.p = if (w.n) { &g } else { @@&gz }; return w.p.b; }
syscall(60, m());'
with HRs "a Str handle: s = &g;" "$(QHR '&g' s)" 'fn m(): i64 {
    var s: Str @@= &g; s = @@&g; s = (@@&g); s = if (g.b) { @@&g } else { s };
    for (var i = 0; i < 1; s = @@&g) { i += 1; }
    return s == &g;
}
syscall(60, m());'
with HRsp "s = p;, a parameter and a closure; and of a *P that is captured, which was refused before" "$(QHR p s)" 'fn k(s: Str, p: *P): i64 { s = @@p; s = @@p + 0; return s == p; }
fn m(p: *P): i64 { var s: Str @@= p; s = @@p; var f = |n| { var s: Str = 0; s = @@p; return n; }; return fncall1(f, 1) + k(s, p); }
syscall(60, m(&g));'
with HRsg "a global Str, in a fn and at top level: a call" "$(QHR 'mkp()' gs)" 'var gs: Str = 0;
fn m(): i64 { gs = @@mkp(); return gs == &g; }
gs = @@mkp();
syscall(60, m());'
with HRsd "of another depth: s = &t; of a handle t" "$(QHR '&t' s)" 'fn m(t: Str): i64 { var s: Str @@= &t; s = @@&t; return s == t; }
syscall(60, m(0));'
row HH no "h = hz; the filed program" "3:90: $(QHR hz h)" <<'P'
struct S { a: i64; b: i64; }
struct Z { z: i64; y: i64; }
fn m(): i64 { var z = Z { 7, 8 }; var o = S { 1, 2 }; var hz: Z = &z; var h: S = &o; h = hz; return h.a; }
syscall(60, m());
P
with HHa "declared, assigned, in parentheses, in a for step; a handle of memory of no struct" "$(QHR hz h)" 'fn m(): i64 { var hz: Z = alloc(16); var h: P @@= hz; h = @@hz; h = ((@@hz)); for (var i = 0; i < 1; h = @@hz) { i += 1; } return h.b; }
syscall(60, m());'
with HHb "of a global handle, and into one" "$(QHR ghz gh)" 'var ghz: Z = &gz;
fn m(): i64 { gh = @@ghz; { var gh: P @@= ghz; gh = @@ghz; } return gh.b; }
syscall(60, m());'
with HHd "in the declaration zone" "$(QHR ghz h)" 'var ghz: Z = &gz;
var h: P = @@ghz;
syscall(60, h.b);'
with HHt "at top level" "$(QHR ghz h)" 'var ghz: Z = &gz;
g.a = 1;
var h: P @@= ghz;
h = @@ghz;
syscall(60, h.b);'
with HHl "in a closure, a captured handle" "$(QHR hz h)" 'fn m(): i64 { var hz: Z = &gz; var f = |n| { var h: P @@= hz; h = @@hz; return h.b + n; }; return fncall1(f, 1); }
syscall(60, m());'
with HHg "in a generic, called or not" "$(QHR hz h)" 'fn k<T>(t: T): i64 { var hz: Z = &gz; var h: P @@= hz; h = @@hz; return h.b; }
fn u<T>(t: T): i64 { var hz: Z = &gz; var h: P @@= hz; h = @@hz; return h.b; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with HHm "in a method, of 8 bytes, a parameter" "$(QHR hz h)" 'impl Q { fn mm(self, hz: *Z): i64 { return 0; } fn mh(self): i64 { var hz: Z = &gz; var h: Q @@= hz; h = @@hz; return h.a; } }
syscall(60, gq.mh());'
with HHs "into a Str handle" "$(QHR gh s)" 'fn m(s: Str): i64 { s = @@gh; var r = s == gh; { var s: Str @@= gh; s = (@@gh); } return r; }
syscall(60, m(0));'
with HHr "a Str: its handle, into a struct's too" "$(QHR s h)" 'fn m(s: Str): i64 { var h: P @@= s; h = @@s; { var h = P { 1, 2 }; h = @@s; var q: *P = &h; } return h == s; }
syscall(60, m(0));'
with HHq "... what gives one: a call, by its name" "$(QHR 'mks()' h)" 'fn mks(): Str { return str_from("abc"); }
fn m(): i64 { var h: P @@= mks(); h = @@mks(); h = (@@mks()); return h.b; }
syscall(60, m());'
with HHp "... a field" "$(QHR w.s h)" 'struct WS { n: i64; s: Str; }
fn m(w: *WS): i64 { var h: P @@= w.s; h = @@w.s; { var h = P { 1, 2 }; h = @@w.s; } return h.b; }
syscall(60, m(0));'
with K14 "control: what a handle is bound to: its own struct, memory of no struct, the word of another struct by an untyped name" 78 'fn m(): i64 {
    var o = P { 3, 5 }; var p: *P = &o; var pp: **P = &p; var buf[16]; store64(&buf + 8, 7); var by: *i64 = &buf; var hz: Z = &gz;
    var h: P = &g; var r = h.b;
    h = &o; r += h.b; h = p; r += h.b; h = *pp; r += h.b; h = mkp(); r += h.b; h = (p); r += h.b;
    h = &buf; r += h.b; h = by; r += h.b; var un = hz; var hu: P = un; r += hu.b; h = p + 0; r += h.b;
    gh = &o; r += gh.b; gh = &g; gh = o; r += g.b * 5 - (o.b == 5) - 1;
    return r;
}
syscall(60, m());'
with K15 "control: what a Str handle is bound to: a Str, by its handle, its address or a *Str; memory of no struct; another struct by an untyped name" 71 'fn m(): i64 {
    alloc_init();
    var t: Str = Str { "abcdefg", 7 }; var q: *Str = str_from("ab"); var qq: **Str = &q; var buf[16]; store64(&buf + 8, 4);
    var s = str_from("abc"); var r = str_len(s); var names: Str[2]; store64(&names + 8, 2);
    s = &t; r += str_len(s); s = t; r += str_len(s); s = q; r += str_len(s); s = *qq; r += str_len(s); s = &names; r += str_len(s);
    s = &buf; r += str_len(s); var by: *i64 = &buf; s = by; r += str_len(s); var h: P = &g; var un = h; var su: Str = un; r += str_len(su) * 20; s = 0;
    return r;
}
syscall(60, m());'

# ── SF ── a `Str` place, and a pointer to another struct or a handle of one
row SF no "w.st = &g; the filed program" "6:32: cannot copy '&g' into a struct field of a different struct type: 'st'" <<'P'
include "lib/syscalls.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct W { st: Str; n: i64; }
var g: P = P { 7, 8 };
fn m(): i64 { var w: W; w.st = &g; return str_len(w.st); }
alloc_init();
syscall(60, m());
P
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P { a: i64; b: i64; }
struct Z { y: i32; x: i32; z: i64; }
struct Q { a: i64; }
struct W { st: Str; n: i64; }
struct N { k: i64; w: W; z: i64; }
struct V { n: i64; s: P; q: Q; }
var g: P = P { 1, 2 };
var gz: Z = Z { 1, 2, 7 };
var gq: Q = Q { 4 };
var gp: *P = &g;
var gh: P = &g;
var gt: Str = Str { "abcd", 4 };
fn mkp(): *P { return &g; }
fn mks(): Str { return str_from("abc"); }
fn two(): (i64, i64) { return (3, 4); }
fn und(k) { return (k, k + 1); }'
SFE() { echo "cannot copy '$1' into a struct field of a different struct type: 'st'"; }
SFV() { echo "cannot copy '$1' into a variable of a different struct/vector type: '$2'"; }
SFR() { echo "a fn returning the struct \`Str\` takes a value of that struct, or a pointer to one — got \`$1\` (a \`$2\`)"; }
with SFa "a field, through a pointer, in a for step, a branch, an element of a literal, one of a literal in it" "$(SFE '&g')" 'fn m(w: *W, s: Str): i64 {
    var v: W; v.st = @@&g; w.st = @@&g; w.st = (@@&g); w.st = if (w.n) { s } else { @@&g };
    for (var i = 0; i < 1; v.st = @@&g) { i += 1; }
    var x = W { @@&g, 1 }; var y = W { st: (@@&g), n: 1 }; var z = N { 1, @@&g, 2, 3 };
    return x.n + y.n + z.k + v.n;
}
syscall(60, m(0, 0));'
with SFp "a pointer: a name, a call, one through &f, a step" "$(SFE 'mkp()')" 'fn m(w: *W): i64 { w.st = @@mkp(); w.st = (@@mkp()); var x = W { @@mkp(), 1 }; return x.n; }
syscall(60, m(0));'
with SFn "... its name, pointer arithmetic on it" "$(SFE p)" 'fn m(w: *W, p: *P): i64 { w.st = @@p; w.st = (@@p); var x = W { @@p, 1 }; return x.n; }
syscall(60, m(0, &g));'
with SFh "a handle of another struct" "$(SFE h)" 'fn m(w: *W): i64 { var h: P = &g; w.st = @@h; w.st = (@@h); var x = W { @@h, 1 }; return x.n; }
syscall(60, m(0));'
with SFd "a pointer of another depth: &s of a handle s" "$(SFE '&s')" 'fn m(w: *W, s: Str): i64 { w.st = @@&s; var x = W { @@&s, 1 }; return x.n; }
syscall(60, m(0, 0));'
with SFq "through a pointer to a Str: *ps = &g;" "$(SFV '&g' ps)" 'fn m(ps: *Str): i64 { *ps = @@&g; *ps = (@@&g); return 1; }
syscall(60, m(0));'
with SFi "an inline Str: a pointer of another depth" "$(SFV '&h' t)" 'fn m(h: Str): i64 { var t = Str { "ab", 2 }; t = @@&h; t = (@@&h); return t.len; }
syscall(60, m(0));'
with SFj "... and *pz of another struct" "$(SFV '*pz' t)" 'fn m(pz: *Z): i64 { var t = Str { "ab", 2 }; t = @@*pz; return t.len; }
syscall(60, m(&gz));'
with SFr "returned: return &g; from a fn declared : Str" "$(SFR '&g' '*P')" 'fn a(): Str { return @@&g; }
fn b(c): Str { return (@@&g); }
fn c(k): Str { return if (k) { gt } else { @@&g }; }
fn m(): i64 { return a() == b(1) + c(1); }
syscall(60, m());'
with SFs "... a handle, and a **P" "$(SFR gh '*P')" 'fn a(): Str { return @@gh; }
syscall(60, a() == 0);'
with SFm "one of the several values of a fn: (Str, i64)" "cannot return '&g', a '*P', as value 1 of 'f', a 'Str' - a pointer to a different struct type" 'fn f(): (Str, i64) { return (@@&g, 1); }
fn m(): i64 { var a, b = f(); return b; }
syscall(60, m());'
with SFw "... a frame's inline Str, whose header dies with it" "cannot return the inline Str 't' from a fn returning Str - its header lives in this frame and would dangle (return a handle: str_new(data, len))" 'fn f(): (Str, i64) { var t = Str { "ab", 2 }; return (@@t, 1); }
fn d(): (i64, *Str) { var t = Str { "ab", 2 }; return (1, @@t); }
fn m(): i64 { var a, b = f(); return b; }
syscall(60, m());'
with SFx "... a struct of 8 bytes, for a Str and for a pointer" "'f' returns struct 'Q' (8 bytes) as a multi-value element - return its pointer, or its fields as elements" 'fn f(): (Str, *Q) { var q = Q { 1 }; return (@@q, 0); }
fn m(): i64 { var a, b = f(); return b; }
syscall(60, m());'
with SFz "in the declaration zone" "$(SFE '&g')" 'var x = W { @@&g, 1 };
var y: N = N { 1, @@&g, 2, 3 };
syscall(60, x.n + y.k);'
with SFt "at top level" "$(SFE '&g')" 'var x = W { gt, 1 };
g.a = 1;
x.st = @@&g;
var y = W { @@&g, 1 };
syscall(60, x.n + y.n);'
with SFl "in a closure, a captured struct" "$(SFE '&o')" 'fn m(): i64 { var o = P { 1, 2 }; var f = |n| { var w: W; w.n = n; w.st = @@&o; return w.n; }; return fncall1(f, 1); }
alloc_init();
syscall(60, m());'
with SFg "in a generic, called or not" "$(SFE '&g')" 'fn k<T>(t: T): i64 { var w: W; w.n = 1; w.st = @@&g; return w.n; }
fn u<T>(t: T): i64 { var w: W; w.n = 1; w.st = @@&g; return w.n; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with SFu "... its own *T, used at a P alone" "$(SFE p)" 'fn k<T>(p: *T): i64 { var w: W; w.n = 1; w.st = @@p; return w.n; }
fn m(): i64 { return k(&g) + k(&gt); }
syscall(60, m());'
# ── LS ── a string literal where a `Str` is wanted
LSE() { echo "a string literal is the address of its bytes, no 'Str' (a {data, len} header): write str_from(${1:-\"..\"})"; }
row LS no "var s: Str = \"abcd\"; the filed program" "5:28: $(LSE)" <<'P'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
fn m(): i64 { var s: Str = "abcd"; return str_len(s); }
alloc_init();
syscall(60, m());
P
with LSa "assigned, in parentheses, joined, in a for step, a branch" "$(LSE)" 'fn m(s: Str): i64 {
    s = @@"ab"; s = (@@"ab"); s = @@"a" + "b"; for (var i = 0; i < 1; s = @@"ab") { i += 1; }
    s = if (g.a) { gt } else { @@"ab" }; var h: Str = if (g.a) { (@@"ab") } else { gt }; return str_len(h) + str_len(s);
}
syscall(60, m(0));'
with LSs "... and a step" "$(LSE)" 'fn m(s: Str, n): i64 { s = @@"abc" + 1; s = (@@"abc" + n); var h: Str = (@@"abc") - 1; return str_len(h); }
syscall(60, m(0, 1));'
with LSk "a string const, and one of the fn" "$(LSE KS)" 'const KS = "ab";
fn m(w: *W): i64 { var h: Str = @@KS; h = @@KS + 1; w.st = (@@KS); var x = W { @@KS, 1 }; return x.n; }
fn n(): Str { const KS = "cd"; return @@KS; }
syscall(60, m(0));'
with LSf "a field, through a pointer, an element of a literal, one of a literal in it, *ps" "$(LSE)" 'fn m(w: *W, ps: *Str): i64 {
    var v: W; v.st = @@"ab"; w.st = @@"ab"; w.st = (@@"ab"); w.st = if (w.n) { gt } else { @@"ab" }; *ps = @@"ab";
    var x = W { @@"ab", 1 }; var y = W { st: (@@"ab"), n: 1 }; var z = N { 1, @@"ab", 2, 3 }; return x.n + y.n + z.k + v.n;
}
syscall(60, m(0, 0));'
with LSi "an inline Str" "$(LSE)" 'fn m(): i64 { var t = Str { "ab", 2 }; t = @@"cd"; var u: Str; u = (@@"cd"); return t.len + u.len; }
syscall(60, m());'
with LSr "returned, one of several values too" "$(LSE)" 'fn a(): Str { return @@"ab"; }
fn b(c): Str { if (c) { return (@@"ab"); } return if (c) { gt } else { @@"ab" }; }
fn c(): (Str, i64) { return (@@"ab", 1); }
fn d(): (i64, Str) { return (1, (@@"ab")); }
fn m(): i64 { var s, n = c(); var k, t = d(); return a() == b(1) + n + k; }
syscall(60, m());'
with LSp "an argument: a branch" "$(LSE)" 'fn f(n, s: Str): i64 { return str_len(s) + n; }
fn m(): i64 { return f(1, if (g.a) { @@"ab" } else { gt }) + callptr(&f, 1, if (g.a) { gt } else { @@"ab" }); }
syscall(60, m());'
with LSz "in the declaration zone" "$(LSE)" 'var s: Str = @@"ab";
var x = W { @@"ab", 1 };
var y: N = N { 1, @@"ab", 2, 3 };
syscall(60, x.n + y.k + str_len(s));'
with LSt "at top level" "$(LSE)" 'var s: Str = gt;
g.a = 1;
s = @@"ab";
gt = @@"ab";
var h: Str = @@"ab";
var y = W { @@"ab", 1 };
syscall(60, y.n + str_len(h));'
with LSl "in a closure" "$(LSE)" 'fn m(): i64 { var f = |n| { var h: Str = @@"ab"; h = @@"ab"; var w: W; w.st = @@"ab"; return str_len(h) + n; }; return fncall1(f, 1); }
alloc_init();
syscall(60, m());'
with LSg "in a generic, called or not" "$(LSE)" 'struct G<T> { v: T; n: i64; }
fn k<T>(t: T): i64 { var h: Str = @@"ab"; return str_len(h); }
fn u<T>(t: T): i64 { var w: W; w.st = @@"ab"; return w.n; }
fn m(): i64 { var x = G<Str> { @@"ab", 1 }; x.v = @@"ab"; return k(1) + x.n; }
syscall(60, m());'
# ── PS ── a struct of 8 bytes or less where a `*Str` is wanted
PSE() { echo "cannot $1 from '$2', which is the struct 'Q' - a struct value is no pointer to a different struct type"; }
PSF='struct X { p: *Str; s: *P; n: i64; }
struct Y { q: Q; n: i64; }
fn mkq(): Q { var q = Q { 5 }; return q; }
impl Q { fn me(self): Q { return *self; } }'
with PS "assigned, in parentheses, in a for step, a branch, a parameter, a capture" "$(PSE "assign 'p: *Str'" u)" "$PSF"'
fn m(p: *Str): i64 { var u = Q { 5 }; p = @@u; p = (@@u); for (var i = 0; i < 1; p = @@u) { i += 1; } p = if (g.a) { @@u } else { u }; p = if (g.a) { p } else { @@u }; var f = |k| { var p: *Str = 0; p = @@u; return k; }; return p.len + fncall1(f, 1); }
alloc_init();
syscall(60, m(0));'
with PSa "declared by a name, in a fn, at top level" "$(PSE "initialise 'p: *Str'" gq)" "$PSF"'
fn m(): i64 { var p: *Str = @@gq; return p.len; }
g.a = 1;
var p: *Str = @@gq;
syscall(60, m());'
with PSz "... in the declaration zone" "$(PSE "initialise 'p: *Str'" gq)" "$PSF"'
var p: *Str = @@gq;
syscall(60, 0);'
with PSb "... by a field" "$(PSE "initialise 'p: *Str'" y.q)" "$PSF"'
fn m(y: *Y): i64 { var p: *Str = @@y.q; return p.len; }
syscall(60, 0);'
with PSf "into a field, through a pointer" "$(PSE "assign 'x.p: *Str'" u)" "$PSF"'
fn m(x: *X): i64 { var u = Q { 5 }; x.p = @@u; x.p = if (g.a) { @@u } else { u }; return x.n; }
syscall(60, 0);'
with PSo "an operator's result: assigned, in a branch, by a for step" "$(PSE "assign 'p: *Str'" 'u + 1')" "$PSF"'
fn Q_add(a: Q, n): Q { a.a += n; return a; }
fn m(p: *Str): i64 { var u = Q { 5 }; p = @@u + 1; p = (@@u + 1); p = if (g.a) { @@u + 1 } else { u }; for (var i = 0; i < 1; p = @@u + 1) { i += 1; } return p.len; }
syscall(60, 0);'
with PSq "... into a field" "$(PSE "assign 'x.p: *Str'" 'u + 1')" "$PSF"'
fn Q_add(a: Q, n): Q { a.a += n; return a; }
fn m(x: *X): i64 { var u = Q { 5 }; x.p = @@u + 1; return x.n; }
syscall(60, 0);'
for v in 'mkq()' 'u.me()' 'callptr(&mkq)' '*q' 'y.q'; do
    with PSc "$v" "$(PSE "assign 'p: *Str'" "$v")" "$PSF
fn m(p: *Str, q: *Q, y: *Y): i64 { var u = Q { 5 }; p = @@$v; return p.len; }
syscall(60, 0);"
done
with PSp "through a **Str" "$(PSE "assign '*pp: *Str'" u)" "$PSF"'
fn m(pp: **Str): i64 { var u = Q { 5 }; *pp = @@u; return (*pp).len; }
syscall(60, 0);'
with PSt "its twin, a *P: assigned" "cannot copy 'u' into a variable of a different struct/vector type: 'p'" "$PSF"'
fn m(): i64 { var u = Q { 5 }; var p: *P = 0; p = @@u; return p.a; }
syscall(60, 0);'
with K23 "control: what a *Str takes: a Str, its address, 0, an untyped name; and where a *P keeps the word of such a struct, a *Str does" 30 "$PSF"'
fn r(): *Str { return gq; }
fn rs(): *P { return gq; }
fn m(): i64 {
    var p: *Str = mks(); var n = p.len; p = &gt; n += p.len; p = gt; n += p.len; p = 0; n += (p == 0); var a = gt; p = a; n += p.len;
    var x = X { gq, gq, 1 }; var y = Q { 9 }; return n + (r() == 4) + (rs() == 4) + (x.p == 4) + (x.s == 4) + y.a + x.n;
}
alloc_init();
syscall(60, m());'

# ── CS ── a value declared `: cstring` where a `Str` is wanted (the agent default b16)
CSE() { echo "'$1' is a cstring, the address of its bytes, no 'Str' (a {data, len} header): write str_from($1)"; }
with CS "var s: Str = p; with p: cstring, a parameter; assigned, in parentheses, in a for step, a branch" "$(CSE p)" 'fn m(p: cstring, s: Str): i64 {
    var h: Str = @@p; s = @@p; s = (@@p); for (var i = 0; i < 1; s = @@p) { i += 1; }
    s = if (g.a) { gt } else { @@p }; var k: Str = if (g.a) { (@@p) } else { gt }; return str_len(h) + str_len(s) + str_len(k);
}
syscall(60, m(0, 0));'
with CSa "a local; a field, *ps, an inline Str, an element of a literal, *(&p)" "$(CSE p)" 'fn m(w: *W, ps: *Str): i64 {
    var p: cstring = "ab"; var v: W; v.st = @@p; w.st = (@@p); *ps = @@p; var x = W { @@p, 1 }; var y = W { st: @@p, n: 1 }; var z = N { 1, @@p, 2, 3 };
    var t = Str { "ab", 2 }; t = @@p; return x.n + y.n + z.k + v.n + t.len;
}
syscall(60, m(0, 0));'
with CSb "*(&p)" "$(CSE '*(&p)')" 'fn m(p: cstring): i64 { var h: Str = @@*(&p); h = @@*(&p); return str_len(h); }
syscall(60, m(0));'
CSD='struct C { n: i64; c: cstring; }
impl C { fn nm(self): cstring { return self.c; } }
fn nmc(): cstring { return "ab"; }
fn gcs<T>(x: T): cstring { return "ab"; }'
with CSf "a field, behind a pointer, a call, parentheses" "$(CSE 'o.c')" "$CSD"'
fn a(o: C): Str { return @@o.c; }
fn b(o: *C): i64 { var s: Str = @@o.c; s = @@o.c; var w: W; w.st = @@o.c; return w.n; }
syscall(60, 0);'
with CSg "... (*o).c" "$(CSE '(*o).c')" "$CSD"'
fn b(o: *C): i64 { var s: Str = @@(*o).c; return str_len(s); }
syscall(60, 0);'
with CSc "a call, returned too" "$(CSE 'nmc()')" "$CSD"'
fn a(): Str { return @@nmc(); }
fn b(c): Str { if (c) { return (@@nmc()); } return if (c) { gt } else { @@nmc() }; }
fn c(): (Str, i64) { return (@@nmc(), 1); }
fn m(): i64 { var s: Str = @@nmc(); s = @@nmc(); return str_len(s); }
syscall(60, m());'
with CSe "a method" "$(CSE 'o.nm()')" "$CSD"'
fn m(o: *C): i64 { var s: Str = @@o.nm(); s = @@o.nm(); return str_len(s); }
syscall(60, m(0));'
with CSh "a call through &f" "$(CSE 'callptr(&nmc)')" "$CSD"'
fn m(): i64 { var s: Str = @@callptr(&nmc); s = @@callptr(&nmc); return str_len(s); }
syscall(60, m());'
with CSi "a generic" "$(CSE 'gcs(1)')" "$CSD"'
fn m(): i64 { var s: Str = @@gcs(1); s = @@gcs(1); return str_len(s); }
syscall(60, m());'
with CSm "one of several values, destructured and handed on" "value 1 of 'twc' is a cstring, the address of its bytes, no 'Str' (a {data, len} header): bind it to a name of its own and write str_from(name)" 'fn twc(): (cstring, i64) { return ("ab", 1); }
fn on(): (Str, i64) { return @@twc(); }
fn m(s: Str): i64 { var n = 0; @@s, n = twc(); return str_len(s) + n; }
syscall(60, m(0));'
with CSz "a global, in the declaration zone" "$(CSE G)" 'var G: cstring = "ab";
var s: Str = @@G;
var x = W { @@G, 1 };
syscall(60, x.n + str_len(s));'
with CSt "... at top level, and one below the fn" "$(CSE G)" 'fn m(): i64 { var h: Str = @@G; return str_len(h); }
var G: cstring = "ab";
g.a = 1;
var s: Str = @@G;
s = @@G;
gt = @@G;
syscall(60, m() + str_len(s));'
with CSl "in a closure, captured and in a closure in it" "$(CSE p)" 'fn m(p: cstring): i64 { var f = |n| { var h: Str = @@p; var k = |z| { var q: Str = @@p; return str_len(q) + z; }; var w: W; w.st = @@p; return str_len(h) + fncall1(k, n); }; return fncall1(f, 1); }
alloc_init();
syscall(60, m("ab"));'
with CSd "in a program with a dyn: a parameter, a capture, a global" "$(CSE p)" 'trait Tr { fn t(self): i64; }
impl Tr for i64 { fn t(self): i64 { return self; } }
fn u(): i64 { var h: Str = @@p; return str_len(h); }
fn m(p: cstring, k: i64): i64 { var d: dyn Tr = k; var h: Str = @@p; var f = |n| { var q: Str = @@p; return str_len(q) + n; }; return d.t() + str_len(h) + fncall1(f, 1); }
var p: cstring = "ab";
alloc_init();
syscall(60, m("ab", 2) + u());'
with CSu "in a generic, called or not, and in an #inline body" "$(CSE p)" 'fn k<T>(t: T, p: cstring): i64 { var h: Str = @@p; return str_len(h); }
fn u<T>(t: T, p: cstring): i64 { var w: W; w.st = @@p; return w.n; }
#inline
fn il(p: cstring): i64 { var h: Str = @@p; return str_len(h); }
fn m(): i64 { return k(1, "ab") + il("ab"); }
syscall(60, m());'
with K22 "control: a Str of a cstring, an untyped name of one, a cstring where one is wanted, a *Str of it, what stands behind a call" 24 'struct C { n: i64; c: cstring; }
fn nmc(): cstring { return "ab"; }
fn st(p: cstring): Str { return str_from(p); }
fn m(p: cstring): i64 {
    var a = p; var h: Str = a; var s: Str = str_from(p); var c = C { 1, p }; var q: cstring = p; var r = nmc();
    s = str_from(c.c); q = c.c; var n = str_len(s) + strlen(q) + strlen(r) + (h == p);
    s = str_clone(str_from(nmc())); s = st(nmc()); { var p = str_from("abcd"); s = p; } n += str_len(s);
    var f = |p| { var t: Str = p; return str_len(t); };
    return n + fncall1(f, str_from("abcde")) + strlen(p);
}
alloc_init();
syscall(60, m("abcd"));'
# ... as an argument (6.8.9): its address went in as the header, so the length was read out of the text, where the store is refused and the
# literal is wrapped. And `p + n` in every place, as `"ab" + 1`
CSA='struct C { n: i64; c: cstring; }
impl C { fn nm(self): cstring { return self.c; } fn eq(self, n, s: Str): i64 { return str_len(s) + n; } }
trait Tk { fn tk(self, s: Str): i64; }
impl Tk for C { fn tk(self, s: Str): i64 { return str_len(s); } }
impl C { fn add(self, s: Str): i64 { return str_len(s); } }
fn C_sub(a: C, s: Str): i64 { return str_len(s); }
fn nmc(): cstring { return "ab"; }
fn tl(s: Str): i64 { return str_len(s); }
fn t2(n, s: Str): i64 { return str_len(s) + n; }
fn gn<T>(x: T, s: Str): i64 { return str_len(s); }
fn gi<T>(x: T): T { return x; }
#inline
fn il(s: Str): i64 { return str_len(s); }
var gc: C = C { 1, 0 };'
with CP "tl(p) with p: cstring; in parentheses, a later argument, a named one, a method, an operator, an #inline fn, a generic, callptr, a branch" "$(CSE p)" "$CSA"'
fn m(p: cstring, c: C): i64 {
    var n = tl(@@p) + tl((@@p)) + t2(1, @@p) + t2(n: 1, s: @@p) + c.eq(1, @@p) + (c - @@p) + il(@@p) + gn(1, @@p) + callptr(&tl, @@p) + fncall2(&t2, 1, @@p);
    return n + tl(if (g.a) { gt } else { @@p }) + str_len(gi<Str>(@@p));
}
syscall(60, m(0, gc));'
with CPt "a tail call" "$(CSE p)" "$CSA"'
fn m(p: cstring): i64 { return tl(@@p); }
syscall(60, m(0));'
with CPd "through a dyn" "$(CSE p)" "$CSA"'
fn m(p: cstring, c: C): i64 { var d: dyn Tk = &c; return d.tk(@@p); }
syscall(60, m(0, gc));'
with CPf "a field, a call" "$(CSE 'c.c')" "$CSA"'
fn m(c: C): i64 { return tl(@@c.c) + c.eq(0, @@c.c) + (c - @@c.c); }
syscall(60, m(gc));'
with CPc "a call" "$(CSE 'nmc()')" "$CSA"'
fn m(c: C): i64 { return tl(@@nmc()) + c.eq(0, @@nmc()) + (c - @@nmc()); }
syscall(60, m(gc));'
with CPm "a method" "$(CSE 'c.nm()')" "$CSA"'
fn m(c: C): i64 { return tl(@@c.nm()) + c.eq(0, @@c.nm()); }
syscall(60, m(gc));'
with CPl "captured, and in a generic that is called or not" "$(CSE p)" "$CSA"'
fn k<T>(t: T, p: cstring): i64 { return tl(@@p); }
fn u<T>(t: T, p: cstring): i64 { return tl(@@p); }
fn m(p: cstring): i64 { var f = |n| tl(@@p) + n; return fncall1(f, 1) + k(1, p); }
syscall(60, m(0));'
with CPz "a global, in the declaration zone, at top level" "$(CSE G)" "$CSA"'
var G: cstring = "ab";
var n = tl(@@G);
g.a = 1;
n = tl(@@G);
syscall(60, n + tl(@@G));'
with CPp "p + 1, as an argument and stored" "$(CSE 'p + 1')" "$CSA"'
fn r(p: cstring): Str { return @@p + 1; }
fn m(p: cstring): i64 { var s: Str = @@p + 1; s = @@p + 1; s = (@@p + 1); var w: W; w.st = @@p + 1; return tl(@@p + 1) + tl((@@p + 1)) + t2(1, @@p + 1); }
syscall(60, m(0));'
with CPq "... a field of one plus n" "$(CSE 'c.c + n')" "$CSA"'
fn m(c: C, n): i64 { var s: Str = @@c.c + n; s = @@c.c + n; return tl(@@c.c + n); }
syscall(60, m(gc, 0));'
with CPr "... and (p) + 1" "$(CSE '(p) + 1')" "$CSA"'
fn m(p: cstring): i64 { return tl(@@(p) + 1); }
syscall(60, m(0));'
for x in 'p - 1' 'p + n + 1' 'nmc() + 1' '1 + p' '*(&p) + 1'; do
    with "CPr $x" "tl($x)" "$(CSE "$x")" "$CSA
fn m(p: cstring, n): i64 { return tl(@@$x); }
syscall(60, m(0, 0));"
done
with K28 "control: a Str of a cstring, a literal, 0, an untyped name of one and the distance of two and p & 0 are taken; so is a cstring for a cstring, a *Str and a word" 67 "$CSA"'
fn cl(p: cstring): i64 { return strlen(p); }
fn ps(p: *Str): i64 { return p == 0; }
fn w(x): i64 { return x != 0; }
fn nz(s: Str): i64 { return s == 0; }
fn z(s: Str): i64 { return s == 2; }
fn C_mul(a: C, k: cstring): Str { return str_from(k); }
fn m(p: cstring): i64 {
    var a = p; var q = str_from(p); var c = C { 1, p }; var e: cstring = p + 2;
    var n = tl(str_from(p)) + tl("abc") + tl(str_from(p + 1)) + tl(str_from(nmc())) + cl(p) + cl(p + 2) + ps(p) + w(p) + nz(0) + z(e - p);   # 4 3 3 2 4 2 0 1 1 1
    { var p = q; n += tl(p); }
    return n + tl(c * p) * 10 + w(a) + nz(p & 0);
}
gt = str_from("abcd");
alloc_init();
syscall(60, m("abcd"));'
with CSo "... a struct of the program, named cstring, is another struct" "cannot copy 'c' into a variable of a different struct/vector type: 's'" 'struct cstring { d: i64; n: i64; }
struct C { n: i64; c: cstring; }
fn m(p: *C): i64 { var s: Str = p.c@@; s = p.c@@; return s.len; }
syscall(60, 0);'
with K22d "... an i64, a bool and an enum in a program with a dyn: words" 12 'trait Tr { fn t(self): i64; }
impl Tr for i64 { fn t(self): i64 { return self; } }
enum Colours { RED; }
fn m(k: i64): i64 { var d: dyn Tr = k; var b: i64 = str_from("abcde"); var c: Colours = b; var s: Str = c; return d.t() + str_len(s) + 5; }
alloc_init();
syscall(60, m(2));'
with K21 "control: an argument is the Str, in parentheses and at a T too; a *Str, returned too, an untyped name and memory take the address" 76 'const KS = "abcdef";
trait Tk { fn tk(self, s: Str): i64; }
impl Tk for P { fn tk(self, s: Str): i64 { return str_len(s); } }
fn f(n, s: Str): i64 { return str_len(s) + n; }
fn tl(n): i64 { if (n) { return f(0, ("abcde")); } return f(0, (KS)); }
fn gn<T>(x: T): T { return x; }
fn gp<T>(n, x: *T, y: T): i64 { return x.len + str_len(y); }
fn ps(): (*Str, i64) { return ("abc", 1); }
fn m(): i64 {
    var o = P { 1, 2 }; var d: dyn Tk = &o; var s: Str = str_from("abc"); var p: *Str = "abc"; var a = "abc";
    var n = f(1, ("ab")) + f(n: 1, s: (("ab"))) + f(1, ("abc" + 1)) + f(1, (KS)) + f(1, ("ab") + 1);
    n += o.tk(("abcd")) + d.tk(("abcd")) + callptr(&f, 1, ("ab")) + fncall2(&f, 1, ("ab"));
    n += tl(1) + tl(0) + str_len(gn<Str>("abcdefg")) + str_len(gn<Str>((KS))) + gp<Str>(1, "ab", ("abc"));
    s = str_from(("ab")); n += str_len(s) + strlen(a) + (p == a); s = str_from(KS); var q, one = ps(); n += strlen(q); return n + str_len(s);
}
alloc_init();
syscall(60, m());'
with K16 "control: what a Str place takes: a Str, its address, a *Str, memory of no struct, an untyped name, a generic at a Str" 60 'fn k<T>(p: *T): i64 { var w: W; w.st = p; return str_len(w.st); }
fn r(c, p: *Str): Str { if (c) { return p; } return &gt; }
fn f(s: Str): (Str, i64) { return (s, 5); }
fn m(): i64 {
    var s = mks(); var p: *Str = s; var w: W; w.n = 0; var pw: *W = &w; var b[16]; store64(&b + 8, 6); var by: *i64 = &b; var a = &g;
    w.st = s; var n = str_len(w.st); w.st = &gt; n += str_len(w.st); pw.st = p; n += str_len(w.st); w.st = &b; n += str_len(w.st);
    w.st = by; n += str_len(w.st); w.st = a; n += str_len(w.st); w.st = if (n) { s } else { &gt }; n += str_len(w.st);
    var x = W { &gt, 1 }; n += str_len(x.st); var y = N { 1, &gt, 2, 3 }; n += str_len(y.w.st); w.st = callptr(&mks); n += str_len(w.st);
    var c, d = f(s); return n + k(&gt) + k(p) + str_len(r(1, p)) + str_len(r(0, p)) + str_len(c) + d;
}
alloc_init();
syscall(60, m());'

# ── DM ── a handle bound by a destructure
row DM no "a, h = f(); the filed program" "5:66: cannot assign 'h: S' from value 2 of 'f', a '*Z' - a pointer to a different struct type" <<'P'
struct S { a: i64; b: i64; }
struct Z { z: i64; y: i64; }
var gz: Z = Z { 3, 4 };
fn f(): (i64, *Z) { return (1, &gz); }
fn m(): i64 { var a = 0; var o2 = S { 1, 2 }; var h: S = &o2; a, h = f(); return h.a * 10 + h.b; }
syscall(60, m());
P
DMF='fn f(): (i64, *Z) { return (1, &gz); }
fn e(): (i64, **P) { return (1, &gp); }
fn d(): (Str, i64) { return (mks(), 1); }
fn v(): (i64, *P) { return (1, &g); }'
DME() { echo "cannot assign '$1' from value 2 of 'f', a '*Z' - a pointer to a different struct type"; }
with DMa "a parameter's handle, in parentheses, through &f, in a for step" "$(DME 'h: P')" "$DMF"'
fn m(h: P): i64 { var a = 0; { var h: P = &g; a, @@h = f(); a, @@h = (f()); a, @@h = callptr(&f); for (var i = 0; i < 1; a, @@h = f()) { i += 1; } } return a; }
syscall(60, m(g));'
with DMn "a *P in its place, its twin" "$(DME 'h: *P')" "$DMF"'
fn m(): i64 { var a = 0; var h: *P = &g; a, @@h = f(); return a; }
syscall(60, m());'
with DMg "a global handle, in a fn and at top level" "$(DME 'gh: P')" "$DMF"'
var a = 0;
fn m(): i64 { a, @@gh = f(); return a; }
a, @@gh = f();
syscall(60, m());'
with DMs "a Str handle" "$(DME 's: Str')" "$DMF"'
fn m(): i64 { var a = 0; var s = mks(); a, @@s = f(); return a; }
syscall(60, m());'
with DMd "of another depth" "cannot assign 'h: P' from value 2 of 'e', a '**P' - a pointer of another depth" "$DMF"'
fn m(): i64 { var a = 0; var h: P = &g; a, @@h = e(); return a; }
syscall(60, m());'
with DMh "a Str among the values" "cannot assign 'h: P' from value 1 of 'd', a handle of 'Str' - a pointer to a different struct type" "$DMF"'
fn m(): i64 { var a = 0; var h: P = &g; @@h, a = d(); return a; }
syscall(60, m());'
with DMu "... a generic's (T, i64) at T = Str" "cannot assign 'h: P' from value 1 of 'd1<Str>', a handle of 'Str' - a pointer to a different struct type" "$DMF"'
fn d1<T>(x: T): (T, i64) { return (x, 1); }
fn m(): i64 { var a = 0; var h: P = &g; @@h, a = d1<Str>(mks()); return a; }
syscall(60, m());'
with DMp "... into a *P" "cannot assign 'p: *P' from value 1 of 'd', a handle of 'Str' - a pointer to a different struct type" "$DMF"'
fn m(): i64 { var a = 0; var p: *P = &g; @@p, a = d(); return a; }
syscall(60, m());'
with DMr "... forwarded from a fn that returns a *P" "cannot return value 1 of 'd', a handle of 'Str', as value 1 of 'c', a '*P' - a pointer to a different struct type" "$DMF"'
fn c(): (*P, i64) { return @@d(); }
fn m(): i64 { var a, b = c(); return b; }
syscall(60, m());'
with DMl "in a closure" "$(DME 'h: P')" "$DMF"'
fn m(): i64 { var c = |n| { var a = 0; var h: P = &g; a, @@h = f(); return a + n; }; return fncall1(c, 1); }
syscall(60, m());'
with DMt "in a generic, called or not" "$(DME 'h: P')" "$DMF"'
fn k<T>(t: T): i64 { var a = 0; var h: P = &g; a, @@h = f(); return a; }
fn u<T>(t: T): i64 { var a = 0; var h: P = &g; a, @@h = f(); return a; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with K17 "control: a pointer to the handle's own struct, a Str into its handle and a *Str, a word, an undeclared fn's values" 36 "$DMF"'
fn u(k) { return (k, &g); }
fn w(): (i64, i64) { return (1, &g); }
fn m(): i64 {
    var a = 0; var h: P = 0; var r = 0; var s = mks(); var ps: *Str = s;
    a, h = v(); r += h.b; a, h = u(1); r += h.b; a, h = w(); r += h.b; s, a = d(); r += str_len(s); ps, a = d(); r += str_len(ps);
    a, gh = v(); return r + gh.b * 10 + a * 4;
}
alloc_init();
syscall(60, m());'

# ── SW ── a `Str` in another struct's place, from a call through `&f` or a dereference
row SW no "o = callptr(&mks); the filed program" "6:42: cannot copy 'callptr(&mks)' into a variable of a different struct/vector type: 'o'" <<'P'
include "lib/syscalls.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P { a: i64; b: i64; }
fn mks(): Str { return str_from("abc"); }
fn m(): i64 { var o: P = P { 1, 2 }; o = callptr(&mks); return o.b; }
alloc_init();
syscall(60, m());
P
SWF() { echo "cannot copy '$1' into a struct field of a different struct type: 's'"; }
with SWa "a field, in parentheses, by fncallN" "$(SWF 'fncall0(&mks)')" 'fn m(v: *V): i64 { v.s = @@fncall0(&mks); v.s = (@@fncall0(&mks)); var w: V; w.s = @@fncall0(&mks); return w.n; }
syscall(60, m(0));'
with SWq "through a pointer" "$(SFV 'callptr(&mks)' q)" 'fn m(q: *P): i64 { *q = @@callptr(&mks); *q = (@@callptr(&mks)); return q.b; }
syscall(60, m(&g));'
with SWn "the handle itself: o = s; into a struct" "$(SFV s o)" 'fn m(s: Str): i64 { var o = P { 1, 2 }; o = @@s; o = (@@s); return o.b; }
syscall(60, m(0));'
with SWd "a dereference, of a handle and of a *Str" "$(SFV '*u' o)" 'fn m(u: Str): i64 { var o = P { 1, 2 }; var h: P = &g; o = @@*u; { var u: *Str = mks(); o = @@*u; } return o.b; }
syscall(60, m(0));'
with SWe "... into a field" "$(SWF '*u')" 'fn m(u: *Str): i64 { var v: V; v.s = @@*u; return v.s.b; }
syscall(60, m(0));'
with SWp "... as an argument over 8 bytes" "cannot pass '*u' to a parameter of a different struct type in a call to 'take'" 'fn take(p: P): i64 { return p.b; }
fn m(u: *Str): i64 { var n = take(@@*u); n = take((@@*u)); return n; }
syscall(60, m(0));'
SWT() { echo "'*u', a handle of 'Str'${1:-} - a pointer to a different struct type"; }
HPU='struct HP { p: *P; n: i64; }'
with SWu "... where a pointer to another struct is wanted: an element of a literal" "cannot assign 'p: *P' from $(SWT)" "$HPU"'
fn m(u: *Str): i64 { var x = HP { @@*u, 1 }; var y: HP = HP { n: 1, p: (@@*u) }; return x.n + y.n; }
syscall(60, m(0));'
with SWv "... a field, a *P" "cannot assign 'x.p: *P' from $(SWT)" "$HPU"'
fn m(u: *Str, v: Str): i64 { var x: HP; x.p = @@*u; { var u: Str = v; x.p = (@@*u); } x.p = if (x.n) { @@*u } else { &g }; return x.n; }
syscall(60, m(0, 0));'
with SWw "... declared" "cannot initialise 'q: *P' from $(SWT)" 'fn m(u: *Str): i64 { var q: *P = @@*u; { var q: *P = (@@*u); } return q.b; }
syscall(60, m(0));'
with SWx "... returned from a fn declared : *P" "cannot return $(SWT ", from 'a', which returns '*P'")" 'fn a(c, u: *Str): *P { if (c) { return @@*u; } return if (c) { &g } else { (@@*u) }; }
syscall(60, a(1, 0).b);'
with SWy "... one of several values" "cannot return $(SWT ", as value 2 of 'a', a '*P'")" 'fn a(u: *Str): (i64, *P) { return (1, @@*u); }
fn m(): i64 { var n, q = a(0); return n + (q == 0); }
syscall(60, m());'
with SWz "... an argument, by value and a *P, of a branch" "cannot pass '*u' to a parameter of a different struct type in a call to 'take'" 'fn take(n, p: P, q: *P): i64 { return p.b + q.b + n; }
fn m(u: *Str): i64 { var n = take(1, if (u) { @@*u } else { &g }, &g); n = take(1, g, if (u) { &g } else { @@*u }); return n + take(2, g, @@*u); }
syscall(60, m(0));'
with SWr "returned from a fn of a struct of 8 bytes" "a fn returning the struct \`Q\` takes a value of that struct, or a pointer to one — got \`callptr(&mks)\` (a \`*Str\`)" 'fn a(): Q { return @@callptr(&mks); }
fn b(): Q { return (@@callptr(&mks)); }
fn m(): i64 { return a().a + b().a; }
syscall(60, m());'
with SWs "... a branch that points at another struct" "a fn returning the struct \`Q\` takes a value of that struct, or a pointer to one — got \`&gz\` (a \`*Z\`)" 'fn a(c): Q { return if (c) { &gq } else { @@&gz }; }
fn m(): i64 { return a(1).a; }
syscall(60, m());'
with SWt "at top level" "$(SFV 'callptr(&mks)' g)" 'g.a = 1;
g = @@callptr(&mks);
syscall(60, g.b);'
with SWl "in a closure" "$(SFV 'callptr(&mks)' g)" 'fn m(): i64 { var f = |n| { g = @@callptr(&mks); return n; }; return fncall1(f, 1); }
syscall(60, m());'
with SWg "in a generic, called or not" "$(SFV 'callptr(&mks)' g)" 'fn k<T>(t: T): i64 { g = @@callptr(&mks); return g.b; }
fn u<T>(t: T): i64 { g = @@callptr(&mks); return g.b; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with K18 "control: a callee held in a variable is a word, a field of the Str is one, and a struct of 8 bytes from its pointers" 98 'fn a(c, p: *Q): Q { return if (c) { p } else { &gq }; }
fn m(): i64 { var p = &two; var v: V; v.s.b = 9; v.s = callptr(p); var s = mks(); var l = Q { s.len }; v.q = l; var q = Q { 1 }; return v.s.b * 10 + v.q.a + a(1, &q).a + a(0, &q).a; }
alloc_init();
syscall(60, m());'

# ── OP ── the right operand of a struct's operator is its fn's argument
row OP no "o + two(); the filed program" "4:50: a multi-value call 'two' is not a struct 'S' argument - bind it first: \`var a, b = two(..);\`" <<'P'
struct S { a: i64; b: i64; }
fn S_add(x: S, y: S): S { var r = S { x.a + y.a, x.b + y.b }; return r; }
fn two(): (i64, i64) { return (3, 4); }
fn m(): i64 { var o = S { 1, 2 }; var r: S = o + two(); return r.a * 10 + r.b; }
syscall(60, m());
P
OPF='fn P_add(x: P, y: P): P { var r = P { x.a + y.a, x.b + y.b }; return r; }
fn P_sub(x: P, y: Str): i64 { return x.a; }
fn P_mul(x: P, y: (i64, i64)): i64 { return y.1; }
fn Q_add(x: Q, y: Q): Q { var r = Q { x.a + y.a }; return r; }
fn Q_sub(x: Q, y: Str): i64 { return x.a; }
fn Q_mul(x: Q, y: (i64, i64)): i64 { return y.1; }
impl P { fn tw(self): (i64, i64) { return (3, 4); } }'
OPE() { echo "a multi-value call '$1' is not a $2 argument - bind it first: \`var a, b = $1(..);\`"; }
OPD() { echo "cannot pass '$1' to a parameter of a different struct type in a call to '$2'"; }
with OPa "through &f, in parentheses, as P_add(o, two())" "$(OPE two "struct 'P'")" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var r = P_add(o, @@two()); r = o + @@callptr(&two); r = o + (@@fncall0(&two)); r = o + o + @@two(); return r.a; }
syscall(60, m());'
with OPc "a fn that declares no type" "$(OPE und "struct 'P'")" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var r = o + @@und(3); r = o + @@callptr(&und, 3); return r.a; }
syscall(60, m());'
with OPm "a method" "a multi-value call 'tw' is not a struct 'P' argument - bind it first: \`var a, b = o.tw(..);\`" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var r = o + @@o.tw(); return r.a; }
syscall(60, m());'
with OPq "a struct of 8 bytes, by its operator" "$(OPE two "struct 'Q'")" "$OPF"'
fn m(): i64 { var o = Q { 1 }; var r = Q_add(o, @@two()); r = o + @@two(); r = o + @@callptr(&two); return r.a; }
syscall(60, m());'
with OPs "a Str operand" "$(OPE two "struct 'Str'")" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var q = Q { 1 }; return (o - @@two()) + (q - @@callptr(&two)); }
syscall(60, m());'
with OPt "a tuple operand" "a multi-value call 'two' is not a tuple argument - bind it first: \`var t: (i64, i64) = two(..);\`, then pass \`t\`" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var q = Q { 1 }; return P_mul(o, @@two()) + o * @@two() + q * @@callptr(&two); }
syscall(60, m());'
with OPw "... a method, in parentheses too" "a multi-value call 'P.tw' is not a tuple argument - bind it first: \`var t: (i64, i64) = ...;\`, then pass \`t\`" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; return P_mul(o, @@o.tw()) + o * @@g.tw() + o * (@@g.tw()); }
syscall(60, m());'
with OPk "a constant for a tuple" "cannot pass an integer to tuple parameter 'y' (i64, i64) of 'P_mul' - it takes a tuple" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; return P_mul(o, @@5) + o * @@5 + o * @@(0 - 5); }
syscall(60, m());'
with OPd "a dereference of another struct" "$(OPD '*pz' Q_add)" "$OPF"'
fn m(pz: *Z): i64 { var q = Q { 1 }; var r = Q_add(q, @@*pz); r = q + @@*pz; return r.a; }
syscall(60, m(&gz));'
with OPu "... of a Str, over 8 bytes" "$(OPD '*u' P_add)" "$OPF"'
fn m(u: Str): i64 { var o = P { 1, 2 }; var r = P_add(o, @@*u); r = o + @@*u; return r.a; }
syscall(60, m(0));'
with OPi "a struct value for a pointer of another kind, by its name" "cannot pass 's' to a parameter that is not a pointer to its struct type in a call to 'Z_sub' - pass &s for its address" 'fn Z_sub(x: Z, y: *i64): i64 { return load64(y); }
fn m(z: Z): i64 { var s = P { 1, 2 }; return Z_sub(z, @@s) + (z - @@s) + (z - (@@s)); }
syscall(60, m(gz));'
with OPj "... by a field, a dereference, a call" "cannot pass '*p' to a parameter that is not a pointer to its struct type in a call to 'Z_sub' - a struct value is no address" 'fn Z_sub(x: Z, y: *i64): i64 { return load64(y); }
fn m(z: Z, p: *P): i64 { return Z_sub(z, @@*p) + (z - @@*p); }
syscall(60, m(gz, &g));'
with OPf "a field of another struct, for a Str and for a struct of 8 bytes" "$(OPD z Q_add)" "$OPF"'
struct X { z: Z; }
fn m(x: *X): i64 { var q = Q { 1 }; var r = q + @@x.z; r = q + (@@x.z); return r.a; }
syscall(60, m(0));'
with OPn "a number for a cstring" "passing integer literal 7 to 'Z_mul' which expects a cstring (a POINTER, not a number)" 'fn Z_mul(x: Z, y: cstring): i64 { return strlen(y); }
fn m(z: Z): i64 { return Z_mul(z, @@7) + z * @@7; }
syscall(60, m(gz));'
with OPy "an array by its name, for a pointer" "cannot pass array 'a' to pointer parameter 'y' of 'Z_sub' - an array's name is its first element; pass &a for its address" 'fn Z_sub(x: Z, y: *Z): i64 { return load64(y); }
fn m(z: Z): i64 { var a: i64[2]; a[0] = 1; return Z_sub(z, @@a) + (z - @@a); }
syscall(60, m(gz));'
with OPv "a vector: the dispatch passes two words" "an operator passes no vector, and 'Z_sub' takes one - call it by its name" 'include "lib/simd.cyr"
fn Z_sub(x: Z, y: f64v2): i64 { return f64_to(f64v2_hi(y)); }
fn m(z: Z): i64 { var v: f64v2 = f64v2_make(1.0, 2.0); return Z_sub(z, v) + (z - @@7); }
syscall(60, m(gz));'
with OPx "a dyn: what its fn refuses to form one from" "no \`impl Tr for f64\` - a dyn Tr is formed only from a type that implements Tr" 'trait Tr { fn t(self): i64; }
impl Tr for i64 { fn t(self): i64 { return self; } }
fn Z_sub(x: Z, y: dyn Tr): i64 { return y.t(); }
fn m(z: Z): i64 { return Z_sub(z, @@2.5) + (z - @@2.5); }
syscall(60, m(gz));'
with OPo "a tuple of another type, by its name" "cannot pass 't' to a parameter of a different struct type in a call to 'P_mul'" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var t = (3, 4, 5); var n = P_mul(o, @@t); return n + o * @@t; }
syscall(60, m());'
with OPz "at top level" "$(OPE two "struct 'Q'")" "$OPF"'
var r = gq + @@two();
gq.a = 1;
r = gq + @@callptr(&two);
syscall(60, r.a);'
with OPl "in a closure" "$(OPE two "struct 'P'")" "$OPF"'
fn m(): i64 { var o = P { 1, 2 }; var f = |n| { var r = o + @@two(); return r.a + n; }; return fncall1(f, 1); }
syscall(60, m());'
with OPg "in a generic, called or not" "$(OPE two "struct 'P'")" "$OPF"'
fn k<T>(t: T): i64 { var r = g + @@two(); return r.a; }
fn u<T>(t: T): i64 { var r = g + @@two(); return r.a; }
fn m(): i64 { return k(1); }
syscall(60, m());'
with K19 "control: a struct, its pointer and its dereference, a call of one value, a tuple's address, a const's name for one" 48 "$OPF"'
const AT = 0x1000;
fn mk(): P { var r = P { 3, 4 }; return r; }
fn m(): i64 { var o = P { 1, 2 }; var p: *P = &g; var q = Q { 5 }; var pq: *Q = &q; var t = (3, 4); var r = o + mk() + *p + p + &g; var s = q + *pq + pq + &q; if (r.a < 0) { return P_mul(o, AT) + o * AT + o * (AT + 8) + o * (two() + &t); } return r.a * 2 + r.b + s.a + o * &t + (q - mks()) - 10 + two() * 1; }
alloc_init();
syscall(60, m());'

# ── DP ── a declaration of a pointer refuses the struct value that its assignment does (6.8.9): `var h: *P2 = *p;` kept p's first word and warned
DPE() { echo "cannot initialise 'h: *$2' from '$1', which is the struct '$3' - declare 'h: ${4:-*}$3' or bind a field"; }
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P { a: i64; b: i64; c: i64; }
struct P2 { x: i64; y: i64; }
struct T { a: i64; }
struct HP { p: *P; s: P; }
var g: P = P { 5, 1, 2 };
var gt: T = T { 1 };
var GP: *P = &g;
fn gpp(): *P { return &g; }
fn mk1(): T { var t = T { 1 }; return t; }'
TOP='fn T_add(a: T, n): T { a.a += n; return a; }
fn T_sub(a: T, n): T { a.a -= n; return a; }'
with DP "var h: *P2 = *p; the filed program: exit 3 before, with a warning" "$(DPE '*p' P2 P)" 'fn f(p: *P): i64 { var h: *P2 = @@*p; return (h == 5) * 3; }
syscall(60, f(&g));'
for x in '*hh' '*pa' '**pp' '*gpp()' '*(p + 0)' '*w.p'; do
    with "DP $x" "var h: *P2 = $x;" "$(DPE "$x" P2 P)" "fn m(p: *P): i64 { var hh: P = &g; var pa: *P[2]; store64(&pa, p); var pp: **P = &p; var w = HP { p, 1, 2, 3 }; var h: *P2 = @@$x; return h == 0; }
syscall(60, m(&g));"
    with "DPs $x" "var h: *Str = $x;" "$(DPE "$x" Str P)" "fn m(p: *P): i64 { var hh: P = &g; var pa: *P[2]; store64(&pa, p); var pp: **P = &p; var w = HP { p, 1, 2, 3 }; var h: *Str = @@$x; return h == 0; }
syscall(60, m(&g));"
done
with DPn "a wider struct by its name into a *Str: with no message in a fn" "$(DPE o Str P)" 'fn m(): i64 { var o = P { 1, 2, 3 }; var h: *Str = @@o; return h == 0; }
syscall(60, m());'
with DPp "in parentheses" "$(DPE '*p' P2 P)" 'fn m(p: *P): i64 { var h: *P2 = (@@*p); return h == 0; }
syscall(60, m(&g));'
with DPt "a struct of 8 bytes: a call that gives one" "$(DPE 'mk1()' P2 T ' ' | sed 's/h:  /h: /')" 'fn m(): i64 { var h: *P2 = @@mk1(); return h == 0; }
syscall(60, m());'
with DPu "... *p of one" "$(DPE '*p' P T)" 'fn m(p: *T): i64 { var h: *P = @@*p; return h == 0; }
syscall(60, m(&gt));'
with DPb "... each branch of an if" "$(DPE '*p' P T)" 'fn m(p: *T, c): i64 { var h: *P = if (c) { @@*p } else { *p }; return h == 0; }
syscall(60, m(&gt, 1));'
with DPz "in the declaration zone" "$(DPE '*GP' P2 P)" 'var h: *P2 = @@*GP;
syscall(60, h == 0);'
with DPq "at top level" "$(DPE '*GP' P2 P)" 'g.a = 1;
var h: *P2 = @@*GP;
syscall(60, h == 0);'
with DPl "in a closure" "$(DPE '*p' P2 P)" 'fn m(p: *P): i64 { var f = |n| { var h: *P2 = @@*p; return (h == 0) + n; }; return fncall1(f, 1); }
syscall(60, m(&g));'
with DPg "in a generic, where it is called at another struct" "$(DPE '*q' P2 P)" 'fn k<T>(q: *T): i64 { var h: *P2 = @@*q; return h == 0; }
var g2: P2 = P2 { 1, 2 };
fn m(p: *P): i64 { return k(&g2) + k(p); }
syscall(60, m(&g));'
for x in 't + 1' 'mk1() - 1' 't + 1 - 1' '*q + 1' '(t) + 1'; do
    with "DPo $x" "an operator's result of 8 bytes, $x" "$(DPE "$x" P2 T ' ' | sed 's/h:  /h: /')" "$TOP
fn m(q: *T): i64 { var t = T { 1 }; var h: *P2 = @@$x; return h == 0; }
syscall(60, m(&gt));"
done
with DPh "... a branch, in parentheses, in the zone, at top level, in a closure; of a struct over 8 bytes on the left" "$(DPE 'gt + 1' P2 T ' ' | sed 's/h:  /h: /')" "$TOP"'
var h: *P2 = @@gt + 1;
fn m(c): i64 { var h: *P2 = if (c) { @@gt + 1 } else { gt }; return h == 0; }
fn k(): i64 { var h: *P2 = (@@gt + 1); var f = |n| { var h: *P2 = @@gt + 1; return (h == 0) + n; }; return (h == 0) + fncall1(f, 1); }
g.a = 1;
{ var h: *P2 = @@gt + 1; g.a = (h == 0); }
syscall(60, m(1) + k());'
with DPr "... into a *Str" "$(DPE 't + 1' Str T ' ' | sed 's/h:  /h: /')" "$TOP"'
fn m(): i64 { var t = T { 1 }; var h: *Str = @@t + 1; return h == 0; }
syscall(60, m());'
with K32 "control: an operator that gives a pointer or a number, a pointer plus n, and a field of a result" 12 'fn T_add(a: T, n): *P { return &g; }
fn T_sub(a: T, b: T): i64 { return a.a - b.a; }
fn P_add(a: P, n): T { var t = T { n }; return t; }
fn m(p: *P): i64 { var t = T { 1 }; var h: *P = t + 1; var i: *P = if (p.b) { t + 1 } else { p }; var k: *P = p + 0; var u: T = g + 7; var n = (g + 7).a - (t - t); return (h == p) + (i == p) + (k == p) * 3 + u.a * (n == 7); }
syscall(60, m(&g));'
with K27 "control: ... at its own struct; and what the messages say to write" 24 'fn k<T>(q: *T): i64 { var h: *P2 = *q; return h.y; }
var g2: P2 = P2 { 1, 2 };
fn m(p: *P): i64 { var h: *P = *p; var t: T = mk1(); var o = P { 1, 2, 3 }; var i: *P = o; return k(&g2) * 10 + t.a + h.a - i.b; }
syscall(60, m(&g));'
with K26 "control: a pointer to its own struct from *p and from a struct, an untyped name for its first word" 6 'fn m(p: *P): i64 { var o = P { 9, 9, 9 }; var h: *P = *p; var k: *P = *(&p); var i: *P = o; var w = p; var q = *p; return (h == p) + (k == p) + (i == &o) * 2 + (q == 5) * 2; }
syscall(60, m(&g));'

# ── AQ ── an array's name for a `*Str` (6.8.9): its first number was taken for the address. For a `*P` and for an operator's it is refused
AQE() { echo "cannot pass array '$1' to pointer parameter 'p' of '$2' - an array's name is its first element; pass &$1 for its address"; }
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
struct C { n: i64; }
var gc: C = C { 1 };
var u: Str = Str { "abc", 3 };
var ga: i64[2];
impl C { fn m(self, p: *Str): i64 { return p.len; } }
fn C_sub(x: C, p: *Str): i64 { return p.len; }
fn tp(p: *Str): i64 { return p.len; }
fn t2(n, p: *Str): i64 { return p.len + n; }'
with AQ "tp(a) with a: i64[2]: SIGSEGV before; in parentheses, callptr, captured" "$(AQE a tp)" 'fn m(): i64 { var a: i64[2]; var f = |n| tp(@@a) + n; return tp(@@a) + tp((@@a)) + callptr(&tp, @@a) + fncall1(f, 1); }
syscall(60, m());'
for x in 'var a[16]' 'var a: u8[16]' 'var a: f64[2]' 'var a: *u8[2]' 'var a: cstring[2]' 'var a: Str[2]' 'var a: C[2]'; do
    with "AQ $x" "... of $x" "$(AQE a tp)" "fn m(): i64 { $x; return tp(@@a); }
syscall(60, m());"
done
with AQa "a later argument, a named one" "$(AQE a t2)" 'fn m(): i64 { var a: i64[2]; return t2(1, @@a) + t2(n: 1, p: @@a); }
syscall(60, m());'
with AQb "a method" "$(AQE a C.m)" 'fn m(): i64 { var a: i64[2]; return gc.m(@@a); }
syscall(60, m());'
with AQc "a global, at top level; the operator beside it" "$(AQE ga tp)" 'var n = tp(@@ga);
gc.n = 2;
syscall(60, tp(@@ga) + n);'
with AQd "control: the operator, refused before too" "$(AQE a C_sub)" 'fn m(): i64 { var a: i64[2]; return gc - @@a; }
syscall(60, m());'
with AQe "an array of pointers to another struct: the words it had" "cannot pass 'a' to a parameter of a different struct type in a call to 'tp'" 'fn m(): i64 { var a: *C[2]; return tp(@@a); }
syscall(60, m());'
with K29 "control: an array of *Str by its name, an element, the address of a Str, a Str, 0 and a number in a word" 19 'fn nz(p: *Str): i64 { return p == 0; }
fn m(): i64 { var a: *Str[2]; store64(&a, &u); var b: i64[2]; b[0] = &u; var t: Str = str_from("abcd"); var w = &u; return tp(a) + tp(&u) + tp(t) + tp(*a) + tp(b[0]) + tp(w) * nz(0); }
alloc_init();
syscall(60, m());'

# ── OL ── an operator's LEFT operand for a parameter of one word (6.8.9): its address went in, another number on each run
OLT="passed to parameter 'x' of 'P3_sub': declare it 'x: P3' or 'x: *P3', and read its fields"
OLE() { echo "a struct value cannot be passed to an integer parameter - '$1' is the struct 'P3', $OLT"; }
PRE='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct P3 { a: i64; b: i64; c: i64; }
struct Q { a: i64; }
struct W { s: P3; n: i64; }
fn P3_sub(x: i64, y: P3): i64 { return x + y.a; }
fn P3_add(x: f64, y: P3): P3 { return y; }
fn P3_mul(x: bool, y: P3): i64 { return y.a; }
fn P3_div(x: cstring, y: P3): i64 { return y.a; }
fn Q_sub(x: i64, y: Q): i64 { return x * 10 + y.a; }
fn Q_mul(x: bool, y: Q): i64 { return y.a; }
var g: P3 = P3 { 1, 2, 3 };
fn mk(): P3 { var r = P3 { 1, 2, 3 }; return r; }'
with OL "p - q with fn P3_sub(x: i64, y: P3), as P3_sub(p, q) is refused" "$(OLE p)" 'fn m(p: P3): i64 { var q = P3 { 4, 5, 6 }; return @@p - q; }
syscall(60, m(g));'
for x in 'w.s' '*r' '*h'; do
    with "OL $x" "$x - g" "$(OLE "$x")" "fn m(r: *P3): i64 { var w = W { 1, 2, 3, 4 }; var h: P3 = &g; return @@$x - g; }
syscall(60, m(&g));"
done
with OLm "a call; its result" "a struct value cannot be passed to an integer parameter - 'mk' returns the struct 'P3', $OLT" 'fn m(): i64 { return @@mk() - g; }
syscall(60, m());'
with OLg "at top level, in parentheses" "$(OLE g)" 'g.a = 2;
syscall(60, (@@g) - g);'
with OLc "captured" "$(OLE q)" 'fn m(q: P3): i64 { var f = |n| (@@q - g) + n; return fncall1(f, 1); }
syscall(60, m(g));'
with OLt "in a generic, called or not" "$(OLE q)" 'fn k<T>(t: T, q: P3): i64 { return @@q - g; }
fn u<T>(t: T, q: P3): i64 { return @@q - g; }
syscall(60, k(1, g));'
with OLf "a float parameter, of a fn that gives a struct" "a struct value cannot be passed to an f64 parameter - 'p' is the struct 'P3', passed to parameter 'x' of 'P3_add': declare it 'x: P3' or 'x: *P3', and read its fields" 'fn m(p: P3): i64 { var q: P3 = @@p + g; return q.a; }
syscall(60, m(g));'
with OLs "a cstring parameter" "a struct value cannot be passed to an integer parameter - 'p' is the struct 'P3', passed to parameter 'x' of 'P3_div': declare it 'x: P3' or 'x: *P3', and read its fields" 'fn m(p: P3): i64 { return @@p / g; }
syscall(60, m(g));'
with OLb "a bool parameter: a struct of any size, the call beside it" "cannot pass a value that is not a bool to bool parameter 'x' of 'P3_mul'" 'fn m(p: P3): i64 { return P3_mul(@@p, g) + @@p * g; }
syscall(60, m(g));'
with OLd "... of 8 bytes" "cannot pass a value that is not a bool to bool parameter 'x' of 'Q_mul'" 'fn m(q: Q): i64 { return Q_mul(@@q, q) + @@q * q; }
var gq: Q = Q { 1 };
syscall(60, m(gq));'
row OLp no "an operator fn with a default keeps its own error" "4:26: operator fn 'P3_sub' declares a parameter default: an operator passes exactly its two operands" <<'P'
include "lib/syscalls.cyr"
struct P3 { a: i64; b: i64; c: i64; }
var g: P3 = P3 { 1, 2, 3 };
fn P3_sub(x: i64, y: i64 = 3): i64 { return x; }
fn m(p: P3): i64 { return p - 2; }
syscall(60, m(g));
P
with K30 "control: a struct of 8 bytes is its word; a handle on the left is its address" 15 'fn m(q: Q): i64 { var h: P3 = &g; return (q - q) + (h + 8 == &g + 8) * 4; }
var gq: Q = Q { 1 };
syscall(60, m(gq));'

# ── IV ── an if value of a struct of 8 bytes where a pointer to it is made (6.8.9): its first number was the address (SIGSEGV), for handles
# with no message. Of a wider one each is refused
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; }
struct W { p: *S; n: i64; }
var g: S = S { 5 };
var g2: S = S { 6 };
fn tp(p: *S): i64 { return p.a; }
fn t2(n, p: *S): i64 { return p.a + n; }
fn S_sub(a: S, p: *S): i64 { return p.a; }
impl S { fn mp(self, p: *S): i64 { return p.a; } }
fn mk(): S { var t = S { 8 }; return t; }'
IVE="an if expression branch cannot be a struct value where a '*S' is wanted: struct 'S' - branch on a pointer (\`&x\`, or a \`*T\` value: \`var p: *S = h;\` of a handle h)"
with IV "two handles: declared, the filed program; in parentheses, an elif, an if in an if" "$IVE" 'fn m(c): i64 { var h: S = &g; var k: S = &g2; var q: *S = if (c) { @@h } else { k };
    var r: *S = (if (c) { (@@h) } else { (k) }); var s: *S = if (c) { @@h } elif (c == 2) { h } else { k }; var t: *S = if (c) { if (c) { @@h } else { k } } else { h }; return q.a + r.a + s.a + t.a; }
syscall(60, m(1));'
with IVa "an argument: of a fn, a later one, a method, an operator's fn by its name, through &f" "$IVE" 'fn m(c): i64 { var h: S = &g; var k: S = &g2; var l = S { 1 };
    return tp(if (c) { @@h } else { k }) + t2(1, if (c) { @@h } else { k }) + l.mp(if (c) { @@h } else { k }) + S_sub(l, if (c) { @@h } else { k }) + callptr(&tp, if (c) { @@h } else { k }); }
syscall(60, m(1));'
with IVb "an element of a literal, and returned" "$IVE" 'fn r(c): *S { var h: S = &g; var k: S = &g2; return if (c) { @@h } else { k }; }
fn m(c): i64 { var h: S = &g; var k: S = &g2; var w = W { if (c) { @@h } else { k }, 1 }; return w.p.a; }
syscall(60, m(1) + (r(1) == 0));'
with IVc "inline structs, calls and dereferences: a warning before where declared, nothing as an argument" "$IVE" 'fn m(c, p: *S): i64 { var h = S { 5 }; var k = S { 6 }; var q: *S = if (c) { @@h } else { k }; var r: *S = if (c) { @@mk() } else { *p };
    return q.a + r.a + tp(if (c) { @@h } else { k }) + tp(if (c) { @@*p } else { mk() }); }
syscall(60, m(1, &g));'
with IVe "an operator's result: declared, an argument, beside a handle" "$IVE" 'fn S_add(a: S, n): S { a.a += n; return a; }
fn m(c): i64 { var h: S = &g; var t = S { 1 }; var q: *S = if (c) { @@t + 1 } else { t }; var r: *S = if (c) { @@h } else { (t + 1) + 1 }; return q.a + r.a + tp(if (c) { @@t + 1 } else { h }); }
syscall(60, m(1));'
with IVd "in the declaration zone, at top level, captured and in a generic at the struct" "$IVE" 'var h: S = &g;
var c = 1;
var z: *S = if (c) { @@h } else { h };
fn k<T>(x: T, y: T, c): i64 { var q: *T = if (c) { @@x } else { y }; return 1; }
fn m(k: S): i64 { var f = |n| { var q: *S = if (n) { @@h } else { k }; return q.a; }; return fncall1(f, 1); }
g.a = 5;
var q: *S = if (c) { @@h } else { h };
syscall(60, m(g) + k<S>(g, g2, 1) + q.a + z.a);'
with K31 "control: an if of handles is the struct: copied by an assignment, by value, compared; of pointers, the pointer; a handle alone" 41 'fn tv(s: S): i64 { return s.a; }
fn m(c): i64 { var h: S = &g; var k: S = &g2; var t = S { 1 }; var q: *S = &t; var w = W { &t, 1 };
    q = if (c) { h } else { k }; var n = t.a + (q == &t); w.p = if (c) { k } else { h }; n += t.a + (w.p == &t); q = h; n += (q == &g) + tv(if (c) { h } else { k });
    var x = if (c) { h } else { k }; var p: *S = h; var r: *S = if (c) { p } else { &g2 }; var y: *S = k; return n + x + r.a + y.a + tp(h) + (tp(if (c) { p } else { y }) == 5); }
syscall(60, m(1));'

with K33 "control: as the right operand of an operator, whose fn gets the address of a copy: handles, inline ones, calls, *p, in parentheses, an if in an if, inline, captured" 99 'struct T { a: i32; }
fn S_add(x: *S, y: *S): S { var r = S { x.a * 2 + y.a }; y.a = 99; return r; }
#inline
fn S_mul(x: *S, y: *S): i64 { return x.a + y.a; }
fn T_sub(x: *T, y: *T): i64 { return x.a + y.a; }
fn m(c, p: *S): i64 { var h: S = &g; var k: S = &g2; var l = S { 1 }; var i = S { 3 }; var t = T { 4 }; var u = T { 0 - 1 };
    var r = (l + if (c) { h } else { k }).a + (l - if (c) { i } else { l }) + (l - (if (c) { mk() } else { *p })) + (l - if (c == 0) { mk() } else { *p });
    r += l * if (c) { h } else { k }; r += t - if (c) { u } else { t }; r += (l + if (c) { if (c) { i } else { h } } else { k } + i).a;
    var f = |z| l - if (z) { h } else { k };
    return r + callptr(f, 1) * 2 + callptr(f, 0) * 3 + (g.a == 5) + (i.a == 99) + (g2.a == 6) + 22; }
syscall(60, m(1, &g2));'

# ── LZ ── a pointer to another struct, or of another depth, as the element of a nested struct field (6.8.9), as the name of a `*Z`
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P { a: i64; b: i64; }
struct Z { c: i64; d: i64; }
struct T { a: i64; }
struct MT { s: T; n: i64; }
struct W { s: P; n: i64; }
var gz: Z = Z { 1, 2 };
var g: P = P { 1, 2 };
var azz: Z[2];
var GZ: *Z = &gz;
fn mkz(): *Z { return &gz; }
fn mks(): Str { return str_from("abc"); }'
LZE() { echo "cannot copy '$1' into a struct field of a different struct type: 's'"; }
p=""; w=""; n=0
for x in '&gz' GZ 'mkz()' 'callptr(&mkz)' 'pz + 0' '&azz' pa '*ppz' '&p' pp 'mks()'; do
    n=$((n + 1))
    p="${p}fn m$n(pz: *Z, p: *P): i64 { var pa: *Z[2]; store64(&pa, pz); var ppz: **Z = &pz; var pp: **P = &p; var m = W { @@$x, 1 }; var k = MT { @@$x, 1 }; return m.n + k.n; }
"
    w="$w$(LZE "$x")
$(LZE "$x")
"
done
each LZ "W { x, 1 } and MT { x, 1 }, x the address, a global, a call, callptr(&f), pz + 0, an array's address, an array of *Z, *ppz, &p, pp, a Str" "${w%?}" "${p}syscall(60, m1(&gz, &g));"
with LZi "a branch of an if, in parentheses" "$(LZE '&gz')" 'fn m(c): i64 { var m = W { if (c) { &g } else { @@&gz }, 1 }; var k = W { (@@&gz), 1 }; return m.n + k.n; }
syscall(60, m(1));'
with LZz "in the declaration zone, at top level, in a closure and in a generic" "$(LZE '&gz')" 'var x = W { @@&gz, 1 };
fn k<T>(t: T): i64 { var w = W { @@&gz, 1 }; return w.n; }
fn m(): i64 { var f = |n| { var w = MT { @@&gz, n }; return w.n; }; return fncall1(f, 1) + k(1); }
g.a = 1;
var y = MT { @@&gz, 1 };
syscall(60, x.n + y.n + m());'
with LZk "control: through a name with no type the address, of any struct; what points at no struct" 15 'var buf[2];
fn m(): i64 { var w = &gz; var v = &g; var i = 3; var a = MT { w, 1 }; var b = MT { v, 1 }; var c = MT { &buf, 1 }; var d = MT { &i, 1 };
    return (a.s.a == &gz) + (b.s.a == &g) * 2 + (c.s.a == &buf) * 4 + (d.s.a == &i) * 8; }
syscall(60, m());'

# ── LF ── an element left over behind a pointer that filled a whole field
PRE='include "lib/syscalls.cyr"
struct L1 { next: *L1; }
struct L2 { next: *L2; prev: *L2; }
struct P { a: i64; b: i64; }
struct T { a: i64; }
struct I1 { l: L1; n: i64; }
struct I2 { l: L2; n: i64; }
struct W { s: P; n: i64; }
struct O { p: *P; w: W; }
struct MT { t: T; n: i64; }
struct N { i: I1; k: i64; }
struct CL { f: i64; n: i64; }
var h1: L1 = L1 { 0 };
var h2: L2 = L2 { 0, 0 };
var g: P = P { 7, 8 };
fn gp(): *L1 { return &h1; }'
LFE() { echo "an element too many: '$1' fills all of '$2', for the struct that it points at is copied - for the address in its first field write \`var w = $1;\` and \`w\`"; }
with LF "Item { &head, &head, 5 }, two addresses through 6.8.8" "$(LFE '&h2' l)" 'fn m(): i64 { var i = I2 { &h2, &h2, @@5 }; return i.n; }
syscall(60, m());'
with LFn "... by the name of a *S, of untyped fields, in an if" "$(LFE p s)" 'fn m(p: *P, c): i64 { if (c) { var i = W { p, 1, @@2 }; return i.n; } return 0; }
syscall(60, m(&g, 1));'
with LFz "... in the declaration zone and at top level" "$(LFE '&h2' l)" 'var x = I2 { &h2, &h2, @@5 };
h1.next = 0;
var y = I2 { &h2, &h2, @@5 };
syscall(60, x.n + y.n);'
with LFk "control: an element left over behind a struct, its dereference, a pointer field, a closure with such a literal" "expected '}', got number 9" 'fn m(p: *P): i64 { var a = W { g, 1, @@9 }; var b = W { *p, 1, @@9 }; var c = O { &g, 1, 2, 3, @@9 }; var d = CL { |z| { var w = W { &g, z }; return w.n; }, 1, @@9 }; return a.n + b.n; }
syscall(60, m(&g));'

# ── LW ── the one shape that both readings fit
said LW 21 "Item { &head, 5 } copies head, whose one field is a *Link: it was the address of head there" "'&h1' copies the 'L1' into 'l' (6.8.9): it was the address in the field 'next' before - write \`h1\` for the copy, or for the address \`var w = &h1;\` and \`w\`" 'var z = I1 { @@&h1, 5 };
fn m(): i64 { var i = I1 { @@&h1, 5 }; var j = I1 { (@@&h1), 5 }; return i.n + j.n + (i.l.next == 0) * 4 + (j.l.next == 0) * 2; }
syscall(60, m() + z.n);'
said LWc 7 "... by a call" "'gp()' copies the 'L1' into 'l' (6.8.9): it was the address in the field 'next' before - write \`*gp()\` for the copy, or for the address \`var w = gp();\` and \`w\`" 'fn m(): i64 { var i = I1 { @@gp(), 5 }; return i.n + (i.l.next == 0) * 2; }
syscall(60, m());'
said LWd 9 "... a struct further down the first fields" "'&h1' copies the 'L1' into 'i' (6.8.9): it was the address in the field 'next' before - write \`h1\` for the copy, or for the address \`var w = &h1;\` and \`w\`" 'fn m(): i64 { var i = N { @@&h1, 5, 2 }; return i.i.n + i.k + (i.i.l.next == 0) * 2; }
syscall(60, m());'
with LWk "control: the ways that it names say nothing, nor does a struct of two fields, one whose field is no pointer to itself, or the name of a *S" 127 'fn m(p: *L1): i64 {
    var a = I1 { h1, 5 }; var w = &h1; var b = I1 { w, 5 }; var c = I1 { *gp(), 5 }; var d = I1 { *(p + 0), 5 }; var e = I1 { p, 5 }; var f = I2 { &h2, 5 };
    var t = T { 3 }; var i = MT { &t, 1 };
    return (a.l.next == 0) + (b.l.next == &h1) * 2 + (c.l.next == 0) * 4 + (d.l.next == 0) * 8 + (e.l.next == 0) * 16 + (f.l.next == 0) * 32 + (i.t.a == 3) * 64;
}
syscall(60, m(&h1));'

# ── TF ── a float for a tuple
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; f: f64; }
fn S_mul(x: S, y: (i64, i64)): i64 { return y.1; }
impl S { fn m(self, y: (i64, i64)): i64 { return y.1; } }
fn tt(y: (i64, i64)): i64 { return y.1; }
fn gf(): f64 { return 1.5; }
var G: f64 = 2.5;
const C = 2.5;'
TFE() { echo "cannot pass an $1 to tuple parameter 'y' (i64, i64) of '$2' - it takes a tuple"; }
with TF "a name, (f), a field, a call, a global, a const, a sum, -f, an if, through callptr(&f)" "$(TFE f64 tt)" 'fn m(f: f64, n: i64): i64 { var o = S { 1, 2, 2.5 }; var r = 0;
    r += tt(@@f); r += tt((@@f)); r += tt(@@o.f); r += tt(@@gf()); r += tt(@@G); r += tt(@@C); r += tt(@@f + 1.0); r += tt(@@-f);
    r += tt(@@if (n) { f } else { 2.0 }); r += callptr(&tt, @@f); return r; }
syscall(60, m(1.5, 1));'
with TFo "S_mul(o, f), the filed call, and the operator" "$(TFE f64 S_mul)" 'fn m(f: f64): i64 { var o = S { 1, 2, 2.5 }; return S_mul(o, @@f) + o * @@f; }
syscall(60, m(1.5));'
with TFm "a method" "$(TFE f64 S.m)" 'fn m(f: f64): i64 { var o = S { 1, 2, 2.5 }; return o.m(@@f) + o.m(@@o.f); }
syscall(60, m(1.5));'
with TFs "an f32" "$(TFE f32 tt)" 'fn m(h: f32): i64 { return tt(@@h); }
syscall(60, m(f32_from(1.5)));'
with TFg "captured in a closure, a generic's T, at top level" "$(TFE f64 tt)" 'fn k<T>(x: T): i64 { return tt(@@x); }
fn m(f: f64): i64 { var g = |z| { return tt(@@f); }; return fncall1(g, 1) + k(f); }
var r = tt(@@G);
syscall(60, m(1.5) + r);'
with TFk "control: a tuple, its address, an integer that holds one, an untyped name" 20 'fn m(): i64 { var t: (i64, i64) = (4, 5); var n: i64 = &t; var u = &t; return tt(t) + tt(&t) + tt(n) + tt(u); }
syscall(60, m());'

# ── UO ── an operator whose fn has a parameter without a type, for a struct over 8 bytes
UOE() { echo "an operator passes no struct over 8 bytes to a parameter without a type - '$1' $2 the struct '$3', passed to parameter '$4' of '$5': declare it '$4: $3' or '$4: *$3', and read its fields"; }
row UO no "p - q with fn P3_sub(x, y: P3), the filed program" "4:35: $(UOE p is P3 x P3_sub)" <<'P'
struct P3 { a: i64; b: i64; c: i64; }
fn P3_sub(x, y: P3): i64 { return x; }
var g: P3 = P3 { 5, 1, 2 };
fn f(p: P3, q: P3): i64 { return (p - q == 5) + (P3_sub(p, q) == 5) * 2; }
syscall(60, f(g, g));
P
row UO2 no "p + q with fn S_add(x: S, y), the other filed program" "4:37: $(UOE q is S y S_add)" <<'P'
struct S { a: i64; b: i64; c: i64; }
fn S_add(x: S, y): i64 { return y == 7; }
var g: S = S { 7, 1, 2 };
fn f(p: S, q: S): i64 { return (p + q) + S_add(p, q) * 2; }
syscall(60, f(g, g));
P
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct P2 { a: i64; b: i64; }
struct P1 { a: i64; }
struct W { n: i64; s: P2; }
struct Bx<T> { v: T; n: i64; }
var g: P2 = P2 { 5, 1 };
var w: W = W { 1, 5, 1 };
fn mk(): P2 { return g; }
fn P2_add(x: P2, y): i64 { return x.a + y; }
fn P2_sub(x, y: i64): i64 { return y; }
fn P2_mul(x, y: i64): P2 { var r = P2 { y, 1 }; return r; }
fn P1_add(x, y): i64 { return x * 10 + y; }
impl P2 { fn div(self, y): i64 { return self.b + y; } me(self): P2 { var r = P2 { self.a, 1 }; return r; } }'
PRE=$(printf '%s' "$PRE" | sed 's/ me(self)/ fn me(self)/')
p=""; w=""; n=0
for x in 'q is' 'w.s is' '*r is' 'mk() returns' 'q.me() returns' 'callptr(&mk) returns'; do
    n=$((n + 1)); e=${x% *}; v=${x##* }; k=$e
    case $e in 'mk()'|'callptr(&mk)') k=mk ;; 'q.me()') k=P2.me ;; esac
    p="${p}fn m$n(q: P2, r: *P2): i64 { var s = g + @@$e; s += g / (@@$e); return s; }
fn l$n(q: P2, r: *P2): i64 { return @@$e - 1; }
"
    w="$w$(UOE "$k" "$v" P2 y P2_add)
$(UOE "$k" "$v" P2 y P2.div)
$(UOE "$k" "$v" P2 x P2_sub)
"
done
each UO+a "g + x, g / (x) of a method, x - 1, x a name, a field, *r, a call, a method, callptr(&f)" "${w%?}" "${p}syscall(60, m1(g, &g));"
with UOm "on the left of a fn that gives a struct, in a chain" "$(UOE q is P2 x P2_mul)" 'fn m(q: P2): i64 { var r = @@q * 1 * 2; return r.a; }
syscall(60, m(g));'
with UOc "captured in a closure" "$(UOE q is P2 y P2_add)" 'fn m(q: P2): i64 { var f = |z| { return g + @@q; }; return fncall1(f, 1); }
syscall(60, m(g));'
with UOg "in a generic, used at the struct" "$(UOE x is P2 y P2_add)" 'fn k<T>(x: T): i64 { return g + @@x; }
fn m(): i64 { return k(g); }
syscall(60, m());'
with UOi "a generic struct and an #inline fn" "$(UOE b is Bx y Bx_add)" '#inline
fn Bx_add<T>(x: Bx<T>, y): i64 { return x.n; }
fn m(): i64 { var b = Bx<i64> { 1, 2 }; return b + @@b; }
syscall(60, m());'
{ printf '%s\n' "$PRE"; cat <<'P'; } > "$T/with"
g.a = 1;
var x = g + g;
var y = g - 1;
var z = mk() - 1;
syscall(60, x + y + z);
P
row UOt no "at top level, and a result on the left there is refused as it was, once" "17:13: $(UOE g is P2 y P2_add)
18:9: $(UOE g is P2 x P2_sub)
19:16: the left operand of 'P2_sub' is passed by address (a struct over 8 bytes), and a struct value that is not a variable needs a fn's frame to hold it — name it in a variable, or compute it inside a fn" < "$T/with"
PREO=$PRE
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P2 { a: i64; b: i64; }
var g: P2 = P2 { 5, 1 };
var U: Str = Str { "abcd", 4 };'
each UOs "an inline Str is such a struct, by its name, in parentheses, as *q, captured, at top level, on the left of its own fn" "$(UOE u is Str y P2_add)
$(UOE u is Str y P2_add)
$(UOE '*q' is Str y P2_add)
$(UOE U is Str y P2_add)
$(UOE u is Str y P2_add)
$(UOE u is Str x Str_mul)
$(UOE U is Str y P2_add)" 'fn P2_add(x: P2, y): i64 { return y; }
fn Str_mul(x, n: i64): i64 { return x; }
fn m(): i64 { var u = Str { "ab", 2 }; var q: *Str = &U; var r = g + @@u; r = g + (@@u); r = g + @@*q; r = g + @@U; var f = |z| { return g + @@u; }; r = @@u * 2; return r; }
var r = g + @@U;
syscall(60, r + m());'
with UOw "control: a handle of a Str, a self without a type, and the word of an inline one for a number, as the call passes it (its address before)" 127 'fn P2_add(x: P2, y): i64 { return y; }
fn P2_sub(x: P2, y: i64): i64 { return y; }
fn P2_mul(x: P2, y: *u8): i64 { return load8(y); }
fn P2_div(x: P2, y: Str): i64 { return y.len; }
impl Str { fn mul(self, n: i64): i64 { return load64(self + 8) * n; } }
fn m(h: Str): i64 { var u = Str { "abc", 3 };
    return (g + h == h) + (u * 3 == 9) * 2 + (g - u == u.data) * 4 + (g - U == P2_sub(g, U)) * 8 + (g * u == 97) * 16 + (g / u == 3) * 32 + (g / h + g / U == 8) * 64; }
syscall(60, m(&U));'
PRE=$PREO
with UOk "control: a struct of 8 bytes is its word, an untyped self is a *P2, an address and a number for a parameter without a type, a P2 and a *P2" 205 'fn P2_mod(x: P2, y: *P2): i64 { return x.a * 10 + y.b; }
fn W_add(x: W, y: P2): i64 { return x.s.a * 10 + y.b; }
fn W_sub(x: *W, y: *P2): i64 { return x.s.a * 10 + y.b; }
fn m(p: *P2): i64 { var a = P1 { 3 }; var b = P1 { 4 }; var h: P2 = &g; return (a + b) + g / 3 + (g + 2) + (g + p == 5 + &g) + (g + &g == 5 + &g) * 2 + (g + h == 5 + &g) * 4 + (w + g) + (w - g) + (w + *p); }
syscall(60, m(&g));'

# ── SN ── a `Str` where a number is wanted
PRE='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct W { n: i64; s: Str; p: *O; e: *u8; }
impl W { fn nm(self): Str { return self.s; } }
struct O { a: i64; b: i64; c: i64; }
fn O_mul(x: O, y: Str): i64 { return y.len; }
fn O_sub(x: O, y: Str): i64 { return y.len; }
var U: Str = Str { "abcd", 4 };
fn mks(): Str { return &U; }
fn num(): i64 { return 7; }
fn dist<T>(x: T, s: Str): i64 { return x - s; }
var GS: Str = &U;'
SNE() { echo "'$1' is the address of its Str's $2 here - write \`$3.len\` or \`$3.data\`, or \`($1 + 0)\` for that address"; }
p=""; w=""
sn() { p="$p    $1
"; w="$w$(SNE "$2" "$3" "$4")
"; }
for x in 'x - @@s' '100 - @@s' 'x * @@s' '@@s * 2' '@@s / 2' '@@s % 8' '@@s >> 4' '@@s << 1' '@@s >>> 1' '1 << @@s' '-@@s' '~@@s' 'x - (@@s)' '(@@s) * 2' 'x + @@s * 2' 'num() - @@s' \
    '(x) - @@s' 'x + 8 - @@s' 'a[0] - @@s' 'w.n - @@s' 's - s - @@s' 'x -% @@s' 'p - @@s' 'p + 1 - @@s' 'x - (if (c) { @@s } else { mks() })'; do sn "r = $x;" s header s; done
for x in '-' '*' '/' '%' '<<' '>>' '>>>'; do sn "r $x= @@s;" s header s; done
for x in '*' '/' '%' '<<' '>>' '>>>'; do sn "@@s $x= 2;" s header s; done
sn '@@w.s *= 2;' w.s header w.s; sn '@@GS *= 2;' GS header GS; sn '@@*p *= 2;' '*p' bytes p; sn 'for (var i = 0; i < 1; @@s *= 2) { i += 1; }' s header s; sn 'switch (c) { case 1: @@s *= 2; }' s header s
sn 'w.p -= @@s;' s header s; sn '*n8 -= @@s;' s header s
sn 'w.n -= @@s;' s header s; sn 'r = x - @@w.s;' w.s header w.s; sn 'r = x - @@w.nm();' 'w.nm()' header 'w.nm()'; sn 'r = 100 - @@mks();' 'mks()' header 'mks()'; sn 'r = @@mks() * 2;' 'mks()' header 'mks()'
sn 'r = 100 - @@callptr(&mks);' 'callptr(&mks)' header 'callptr(&mks)'; sn 'r = x - @@s.clone();' 's.clone()' header 's.clone()'; sn 'r = x - @@GS;' GS header GS
sn 'r = x - @@u;' u bytes u; sn 'r = x - @@U;' U bytes U; sn 'r = @@U % 2;' U bytes U; sn 'r = 2 * @@U;' U bytes U
sn 'r = x - @@*p;' '*p' bytes p; sn 'r = @@*p * 2;' '*p' bytes p; sn 'r = x - @@**pp;' '**pp' bytes '(*pp)'; sn 'r = x - @@*wp.p;' '*wp.p' bytes wp.p
each SN "every operator, every spelling of a Str" "${w%?}" "fn Str_mul(x: Str, n: i64): i64 { return n; }
struct WP { p: *Str; }
fn m(s: Str, x, c): i64 {
    var r = 0; var w = W { 1, s, 0, 0 }; var u = Str { \"abc\", 3 }; var p: *Str = s; var pp: **Str = &p; var a: i64[2]; var wp = WP { p }; var n: *u8 = 0; var n8: *i64 = &r;
$p    return r; }
syscall(60, m(GS, 1, 1));"
with SNt "in the declaration zone, at top level, in a generic, in a closure" "$(SNE GS header GS)" 'var z = 100 - @@GS;
fn k<T>(x: T): i64 { return 100 - @@GS; }
U.len = 4;
var a = 100 - @@GS;
var b = @@GS * 2;
fn m(): i64 { var f = |y| { var r = y - @@GS; return r + @@GS * 2; }; return callptr(f, 1) + k(1); }
syscall(60, a + b + m() + z);'
with SNd "a generic that gives the distance, used at a number; and x -= s" "$(SNE s header s)" 'fn d2<T>(x: T, s: Str): i64 { return x - @@s; }
fn d3<T>(x: T, s: Str): i64 { x -= @@s; return x; }
fn m(): i64 { return d2(1, GS) + d2(GS, GS) + d3(1, GS) + d3(GS, GS); }
syscall(60, m());'
with SNg "a generic that doubles its T, used at a Str" "$(SNE x header x)" 'fn d4<T>(x: T): i64 { x *= 2; return x; }
fn d5<T>(x: T): i64 { @@x *= 2; return 1; }
syscall(60, d4(2) + d5(GS));'
with SNo "the operators that check and saturate" "$(SNE s header s)" 'include "lib/overflow.cyr"
fn m(s: Str, x): i64 { var r = x -| @@s; r = x -? @@s; return r; }
syscall(60, m(GS, 1));'
with SNk "control: what an address is good for, the distance of two addresses, an operator fn's Str, the fields, and the way out" 34 'fn m(s: Str, t: Str, x, c): i64 { var r = 0;
    var w = W { 1, s, 0, 0 }; var buf: u8[8]; var b: *u8 = &buf; var o = O { 1, 2, 3 }; var cs: cstring = "ab"; var h: O = &o;
    r = (load64(s + 8) == 4) + (8 + s == s + 8) + ((s & 7) == 0) + (s == s) + (s != t) + (s > 0) + ((s | 0) == s) + (!s == 0);
    r += (t - s == (t + 0) - (s + 0)) + (w.s - s == 0) + (s - w.s == 0) + (mks() - s == 0) + (mks() + 8 - mks() == 8) + (s + 8 - s == 8) + ((s + 8) - s == 8) + (w.nm() - s == 0);
    r += (b - s != 1) + (&r - s != 0) + (cs - s != 0) + (h - s != 0) + ("ab" - s != 0) + ((if (c) { s } else { t }) - s == 0);
    r += (x - (s + 0) != 0) + (x - s.len == 96) + (-s.len == 0 - 4) + (s.len * 2 == 8);
    r += (o * s == 4) + (o - s == 4) + (o * s * 2 == 8) + (o - s - 1 == 3) + (O_mul(o, s) - 4 == 0);
    var d: Str = t; d -= s; r += (d == (t + 0) - (s + 0)) + (dist(t, s) != 0) + (dist(s, s) == 0);
    return r; }
fn go(): i64 { return m(GS, str_from("xyz"), 100, 1); }
alloc_init();
syscall(60, go());'
with SNs "a self that is no method's, and a number behind a method's" "$(SNE t header t)" 'fn of(self, t: Str): i64 { return self - @@t; }
impl Str { fn of2(self, t: Str): i64 { return 100 - @@t; } }
syscall(60, of(1, GS) + GS.of2(GS));'
with SNc "control: the distance into a place that is an address by its type, a name, a field and *p, in a generic, and from an impl Str's self" 31 'fn d3<T>(x: T, s: Str): i64 { x -= s; return x; }
impl Str { fn of(self, t: Str): i64 { return self - t; } fn og<T>(self, t: Str, x: T): i64 { return (self) + 8 - t; } }
fn m(s: Str): i64 { var w = W { 1, s, 0, s + 8 }; var d: *u8 = s + 8; var p: **u8 = &d; var t: Str = s; w.e -= s; w.s -= s; *p -= s; t -= s;
    var v: Str = s; v += 8; v -= 8; v &= 0 - 1; v |= 0; v ^= 0;
    return (w.e == 8) + (w.s == 0) * 2 + (d == 8) * 4 + (t == 0 && d3(s, s) == 0) * 8 + (v == s && s.of(s) == 0 && s.og(s, 1) == 8) * 16; }
syscall(60, m(GS));'
with SNe "control: a compound form whose value only starts with the Str: what it takes is a comparison, or && and ||" 63 'struct C { n: i64; }
fn m(s: Str, t: Str): i64 { var u = Str { "ab", 2 }; var r = 10; var c: C; c.n = 10; var q = 10; var w = 10; var p = 10; var i = 0;
    r -= s == s; c.n -= u != 0; q *= s != t; w <<= (s) == s; p -= s && t; var f = |z| { var g = 9; g -= s == s; return g; };
    for (i = 0; i < 1; i -= s != t) { i = 2; }
    return (r == 9) + (c.n == 9) * 2 + (q == 10) * 4 + (w == 20) * 8 + (p == 9) * 16 + (callptr(f, 1) == 8 && i == 1) * 32; }
alloc_init();
syscall(60, m(GS, str_from("xyz")));'
with SNf "control: an inline Str in front of its own Str_mul and Str_div, that fn's argument as any struct is" 95 'fn Str_mul(x: Str, n: i64): i64 { return x.len * n; }
fn Str_div(x: *Str, y: Str): i64 { return x.len * 10 + y.len; }
var z = U * 2;
fn m(s: Str): i64 { var u = Str { "ab", 2 }; var f = |x| u * x; return U * 3 + (u) * 2 + u *% 2 + 9 - u * 3 + U / u + callptr(f, 3) + u * s.len; }
var a = 0;
alloc_init();
a = U * 2;
syscall(60, m(GS) + z + a);'

echo
floor=3283   # 469 programs on 7 targets
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: what one spelling refuses, every spelling refuses"
