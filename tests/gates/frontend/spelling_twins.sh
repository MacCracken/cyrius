#!/bin/sh
# tests/gates/frontend/spelling_twins.sh — 6.8.7
#
# A VALUE IS TYPED THE SAME HOWEVER IT IS WRITTEN. A receiver, a list of type arguments or a call among the arguments is typed
# before it is parsed, by a reader that walks its tokens. Each reader knew some spellings; one it did not know was "a word", with
# no message, or refused (docs/development/issues/archived/2026-12-29-a-receiver-a-branch-or-a-type-list-that-one-reader-does-
# not-know.md, groups C and D).
#
# ROWS: each program as it was filed, its exit status, on every target this box runs what it writes
#   C1  an untyped `var` of a `: f64` method on `(l)`: an integer before, exit 0 with a warning
#   C1+ ... and not filed: at top level, a receiver that is a generic's or a known callee's pointer, `callptr(&f)` of an f64; an f64
#       field of a receiver in parentheses or of `callptr(&f)`, `var x = (l).h;`: an integer too
#   C2  a multi-value method with its list on `(*pp)` in a generic: refused before, *multi-value destructure needs a call ..*
#   C2+ ... and not filed: no call of the generic at all; a method behind a call's result
#   C3  a forwarder of a `: stack` pair below its caller, on `(*gpf())`: SIGSEGV before
#   C3+ ... and not filed: on a pointer plus or minus n that is no bare name, on `*pp` where pp is one, through `callptr(&f)`
#       ... on what a generic gives back by value, `idv(*(gp + 0)).rg(3)` (6.8.8): SIGSEGV but for `*name`
#   D1  a step on what a generic method returns, `width(o.m(pn) + 1)`: it ran at an i64 before (84), its list written or not
#   D4  a dereferenced call with a block closure among its arguments: refused before, *a field is read only from a struct value ..*
#   D4+ ... and not filed: `o.s = (*mk(..));`, which stored the address with no message, and an element of a literal
#   AD  `o = &o2;` of two structs of one type copies o2, as `o = o2;` and `o = p;` do (the user's D4): it stored the address in
#       o's first field. The filed program asks for that address, 1 before
#   AD+ ... what its acceptance asks for; a field; an array's address. Every size: crossos/struct_address_assign_copies.tcyr
#   ADs ... and of an inline `Str` (6.8.8): `t = &u;` put the address in t.data, with no message, where `t = p;` with `p: *Str` and `&names`
#       of an array of `Str` copy the header
#   ADp ... and `*p = &u;` through a `*Str` (6.8.8, the agent default b19), as `*p = &o2;` of a `*S`: it wrote u's address over the header's
#       data word and kept the length. A name, a parameter, a field, `**pp`, `*gp()`, `*(p + 1)`, a handle, an array of pointers, `&names`, an
#       if-expression with such a branch; `*q = p` with `p: *Str` stores p, as the user's D73 has it
#   IE  `o = if (c) { &o2 } else { &o3 };` copies too (6.8.8, the user's E1): 2 before, the address in o's first field
#   IE+ ... a field, `*q`, a global, a for step, with captured names, at top level, in a generic; a `*S` in any spelling as a branch, an if
#       inside an if; a handle rebinds, and `var x: S = if ..` declares the handle it did. Every size: the same crossos test
#   SH  `t = if (c) { a } else { b };` of two `Str`s copies the chosen header into an inline t, as `t = a;` does (6.8.9, the user's Q7): a's
#       address went into t.data with a warning, into a global and beside `&u` or a `*Str` with none
#   SH+ ... into a global, through `*(&t)` and a `*Str`, in a for step, captured, in a generic, at top level; each branch a call, a method, a
#       field, a `*Str`, `&u`, an inline `u`, `*p`, another if. `a` and `u` in one if, and two inline ones: u's data pointer went into t.data
#   IR  `return if (c) { &a } else { p };` from a fn of a struct of 8 bytes or less is the struct (6.8.8), as `return &a;`: its address before
#   LP+f ... but `l + q`, a struct VALUE l in front, is the operator fn's result and no pointer (6.8.9): an element `W { l + q, 9 }`, right
#       through 6.8.8, was refused, with q another struct's pointer too, and an if of two such sums of 8 bytes crashed; `w.s = **pp + q;` kept one
#       word of the sum, `w.s = l + qz;` was refused, `w.s = if (c) { l + q } else { .. };` and `return mk(x) + y;` crashed, all before
#       6.8.9 too. A generic has its T from the sum, `hs(l + q)`
#   LP+g ... and `N { 3, if (c) { h } else { k }, 4 }`, two handles of a struct of 8 bytes further down, right through 6.8.8, was refused
#   OS  `o - *u` with an operator fn that takes a `Str` is `S_sub(o, *u)` (6.8.8): it passed the data word as the header
#   OA  an operator's right operand is made into its fn's argument (6.8.8, the agent default b18): `o + "abcd"` with a `Str` parameter and
#       `o * t`, t a tuple, were refused where the call takes them, and `o - &s` into a `dyn Tr` passed the address for the dyn (SIGSEGV)
#   ME  an inline `Str`, and `*u`, among the values of a fn declared `(Str, i64)` is its header (6.8.8), as `return gt;`: the data word before
#   EL  `*(&az)` of an array of structs is its first element, as `*p` of `var p: *P = &az;` is: the declaration read the element's
#       first word as an address (SIGSEGV), `*(&az) = o;` stored one word
#   EL+ ... in the declaration zone, an array declared below its use or in another module by the same name, a module's by the name that
#       other files write, a method on it, a forwarder of a pair below its caller, a captured one in a method (the compiler crashed), in an
#       `#inline` body
#   AP  the address of an array of POINTERS, `*(&pa)` with `pa: *S[2]`, is its first element, a `*S` as `*(&p)` is with `p: *S` (6.8.8): the
#       four programs of docs/development/issues/archived/2026-12-30-the-address-of-an-array-of-pointers-has-no-type.md. `var o: S = **(&pa);`
#       took the first field for an address (SIGSEGV), `wpp(&pa)` ran at an i64 (82), `(*(&pa)).b` was refused, `var p: *S = *(&pa);` warned
#   AP+ ... each beside its twin with a `p: *S`: a global, captured, a module's; through it stored, stepped (`*(&pa) + 1` is the next S, the
#       agent default b1), to a number and an f64, an array of `**S`, in the declaration zone, a generic's own T
#   AN  the NAME of such an array is its first element, so `*pa` is what that points at, as `*p` is (6.8.8, the agent default b30): `var o: S =
#       *pa;` took S's first field for an address (SIGSEGV), `(*pa).b` and `*pa = s;` were refused, `*pi` of a `*i32[2]` read 8 bytes
#   AN+ ... each beside its twin with a `p: *S`, in the places of AP+; `pa + n` steps a byte as before
#   AF  ... and the forwarders of a pair below their callers on such receivers, the array a global: refused before
#   LP  a pointer to the struct is a nested struct field's element in every spelling, `MT { &t2, 1 }` as `MT { p, 1 }` (6.8.9, the user's Q7): with
#       one field in T its address was stored in it, in silence; with two, *missing struct field in initializer*
#   LP+ ... each spelling; further down the first fields, in a generic struct, in the declaration zone; a first leaf that is declared a `*P` takes
#       every pointer to one, its name too, which was refused
#   PN  the NAME of an array of pointers where a struct is taken, `o = pa;`, `w.s = pa;` (6.8.9), copies what its first element points at, as
#       a `p: *S` does: the element went into the first field, for the field with no message
#   PN+ ... each destination, `return pa;` among them (refused before); a struct of 8 bytes by value, whose address was read as the struct; what
#       the name meant before it still means: `var h: S = pa;` a second name of the struct, `pa + n` n bytes
#   GN  ... and a generic's T from it, `hs(pa)`: an i64 before, and `var o: S = hh(pa);` SIGSEGV
#   GN+ ... `rd(pi)` of a `*i32[2]` read 8 bytes, `tw(pf)` of a `*f64[2]` added the bits as integers; through a `**T`, a `*Bx<T>` (refused, with the
#       advice to pass `&pa`), a `Bx<T>`, in a method, a closure, a generic, and a forwarder of a pair below its caller
#   G   a generic's T by an argument that is a call through `&f`, `sz(callptr(&mk))`: an i64 before, whatever f returns, so the f64's
#       bits were added and a struct of 16 bytes was read as a number (and refused by D3's rule for `sz<i64>(t)`)
#   GA  ... by the address of an array of structs, `width(&az)`: an i64 before (`sizeof(T)` 8), and refused through a `p: *Bx<T>`
#   GP  ... by `callptr(&f)` through a `**T`, an i64 before, and through a `Bx<T>`, refused before
#   GF  ... and the forwarders of a pair below their callers on such calls: SIGSEGV for `gq(mk()).rg(3)`, mk declared `: *Bq<S>`; the
#       others were refused
#   FS  a method or a field on `*b.pp`, pp a `**T` of a generic struct, in a generic: refused where it is written, called or not, and
#       `(*q).m()` with `q: **T` is right
#   DT  the element types of `var a, b = callptr(&two);`, two declared `: (i64, f64)`: b was an integer, with a warning
#   N   the compile of sixteen generic calls inside each other takes no more than NMAX instructions, where `perf` counts them
#       here, and of twenty no more than five seconds of processor time, everywhere. Each type parameter is asked for by several
#       readers, and an argument that is such a call asks again: 3.9 G instructions for sixteen `o.q(o.q(..))` of a method with
#       two type parameters, and sixteen `q(q(..))` of such a fn were refused, *identifier buffer full*. 30 M now. N3 and N4: nor does the
#       compile of 500 functions, and of 2,000, that take the address of a global byte array, a handle's assignment among the uses. The
#       declaration was looked for through the whole program at each: 2,085 M instructions for the 500, and 561 M in 6.8.6, which looked
#       for it in a pointer's place alone
#
# Each spelling beside its plain one, at top level, in a fn, in a closure and in a generic, on real machines too:
# tests/tcyr/crossos/spelling_twins.tcyr. D3, two files: row T of struct_named_cstring.sh.
#
# mutant: receiver_in_parentheses_unread src/frontend/parse/decl/field.cyr _var_rhs_mch2 "    elif (TOKTYP(S, ti) == 10 || TOKTYP(S, ti) == 137) { k = _mch_hend(S, ti); }" => "" -> "C1 (x86"
# mutant: zone_wrap_unread src/frontend/parse/decl/handle.cyr _gzf_res "        return _gzf_chain(S, b, _ie_pe);" => "        return 0;" -> "C1+a (x86"
# mutant: zone_head_unread src/frontend/parse/decl/handle.cyr _gz_unary "    if (t != 10 && _tok_callee(S, b) == 0) { return 0; }" => "    if (t != 2) { return 0; }" -> "C1+b (x86"
# mutant: zone_pointer_head_unread src/frontend/parse/decl/handle.cyr _gz_chain "        if (t <= 0) { t = _hl_psid(S, b + 1, i - 1); k = 6; }\n" => "" -> "C1+c (x86"
# mutant: zone_generic_pointer_unread src/frontend/parse/decl/handle.cyr _gz_chain "            t = _hl_pchain(S, b, c + 1);" => "            t = _hl_fn_psid(FINDFN(S, TOKVAL(S, b)));" -> "C1+d (x86"
# mutant: zone_callee_chain_unread src/frontend/parse/decl/handle.cyr _gzf_res "        if (_mchain_at(S, _call_close(S, ko) + 1) == 1) { return _gzf_chain(S, b, e); }" => "" -> "C1+e (x86"
# mutant: zone_callptr_unnoted src/frontend/parse/decl/handle.cyr _gzf_reg " && _tok_callee(S, ti) == 0" => " && t != 2" -> "C1+f (x86"
# mutant: field_behind_parentheses_unread src/frontend/parse/decl/gvar.cyr _flt_chain "    if (TOKTYP(S, a) == 10 || TOKTYP(S, a) == 137) {" => "    if (0 == 1) {" -> "C1+g (x86"
# mutant: known_callee_binds_an_i64 src/frontend/parse/fn/generic.cyr _ic_arg "    if (_icall_open_at(S, a) >= 0) { return _ic_known(S, a, ptr); }\n" => "" -> "G (x86"
# mutant: arrays_address_binds_an_i64 src/frontend/parse/fn/generic.cyr _ic_arg "_ic_ael(S, a + 1)" => "0" -> "GA (x86"
# mutant: arrays_address_is_no_carrier src/frontend/parse/fn/generic.cyr _gsc_arg "_ic_ael(S, a + 1)" => "0" -> "GA (x86"
# mutant: known_callee_of_two_stars_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_pp_arg " || _icall_open_at(S, a) >= 0" => "" -> "GP (x86"
# mutant: known_callee_is_no_carrier src/frontend/parse/fn/generic.cyr _gsc_arg "    if (_icall_open_at(S, a) >= 0) {" => "    if (0 == 1) {" -> "GP (x86"
# mutant: carrier_from_a_known_callee_unread src/frontend/parse/pair_scan.cyr _tok_sc_arg "    elif (_icall_open_at(S, at) >= 0) {" => "    elif (0 == 1) {" -> "GF (x86"
# mutant: carrier_from_a_pointer_call_unread src/frontend/parse/pair_scan.cyr _tok_sc_call "_tsp_conc(S, _hl_fn_psid(fi), g, f)" => "0" -> "GF (x86"
# mutant: carrier_array_unread src/frontend/parse/pair_scan.cyr _tok_sc_name "        if ((f & (1 << 20)) != 0) { d = _tok_garr(S, a, i, at); }" => "        if ((f & (1 << 20)) != 0) { d = 0 - 1; }" -> "GF (x86"
# mutant: known_callee_is_unknown src/frontend/parse/decl/receive.cyr _dt_call_fn "    if (_icall_open_at(S, ti) >= 0) { return _hl_ic_fi(S, ti); }" => "" -> "DT (x86"
# mutant: known_callee_is_unknown_in_the_zone src/frontend/parse/decl/handle.cyr _gzf_elem "    } elif (_icall_open_at(S, a) >= 0) {" => "    } elif (0 == 1) {" -> "DT+z (x86"
# mutant: star_on_a_field_unread src/frontend/parse/fn/generic.cyr _gs_cfield "        if (TOKTYP(S, j) == 8) { k = k + 1; }\n" => "" -> "FS (x86"
# mutant: two_stars_end_the_wrap src/frontend/parse/fn/generic.cyr _gw_open " && TOKTYP(S, k - 1) != 8" => "" -> "FS+a (x86"
# mutant: type_list_hides_the_method src/frontend/parse/decl/receive.cyr _dt_chain_m "    var m = _tcb_group(S, i - 1);" => "    var m = _tok_open_back(S, i - 1) - 1;" -> "C2 (x86"
# mutant: closure_ends_the_operand src/frontend/parse/decl/handle.cyr _hl_dx_end "        elif (t == 5) { if (b <= 0) { return 0 - 1; } }" => "        elif (t == 5) { return 0 - 1; }" -> "D4 (x86"
# mutant: closure_ends_the_element src/frontend/parse/decl/struct_lit.cyr _slit_eend "        elif (t == 5) { if (b <= 0) { return 0 - 1; } }" => "        elif (t == 5) { return 0 - 1; }" -> "D4+b (x86"
# mutant: step_of_the_template src/frontend/parse/decl/handle.cyr _hl_cw "        return _mch_word(S, _meth_fn_at(S, t, TOKVAL(S, dot + 1), dot + 1), t, dot + 1, mo);" => "        return _fn_ret_ps(_meth_fn_at(S, t, TOKVAL(S, dot + 1), dot + 1));" -> "D1 (x86"
# mutant: step_behind_a_list_unread src/frontend/parse/decl/handle.cyr _hl_cw "    var mo = _mch_mopen(S, t, dot + 1);" => "    var mo = 0 - 1;\n    if (TOKTYP(S, dot + 2) == 10) { mo = dot + 2; }" -> "D1+a (x86"
# mutant: address_is_no_source src/frontend/parse/assign.cyr _hl_psrc_copy "_hl_psrc_asg(S, a, e)" => "_hl_psrc(S, a, e)" -> "AD+a (x86"
# mutant: address_steps_a_byte src/frontend/parse/assign.cyr _hl_psrc_copy "    if (_hl_psamp == 0) { if" => "    if (0 == 0) { if" -> "AD+a (x86"
# mutant: address_is_no_fields_source src/frontend/parse/decl/field.cyr _fsc_psrc "_hl_psrc_asg(S, a, pe)" => "_hl_psrc(S, a, pe)" -> "AD+b (x86"
# mutant: arrays_address_is_a_word src/frontend/parse/decl/handle.cyr _hl_psrc_asg "_pa_amp(S, a + 1, e)" => "_hl_amp_sid(S, TOKVAL(S, a + 1))" -> "AD+c (x86"
# mutant: str_address_is_a_word src/frontend/parse/decl/handle.cyr _hl_psrc_asg "_pa_amp(S, a + 1, e);" => "_hl_amp_es(S, a + 1);" -> "ADs (x86"
# mutant: str_through_a_pointer_is_a_word src/frontend/parse/deref_store.cyr _dst_struct "return _dst_stra(S, term, sid);" => "return 0;" -> "ADp (x86"
# mutant: str_if_through_a_pointer_is_a_word src/frontend/parse/deref_store.cyr _dst_amp_br "    if (TOKTYP(S, a) != 15) { return 0; }" => "    return 0;" -> "ADq (x86"
# mutant: str_if_asks_its_first_branch src/frontend/parse/deref_store.cyr _dst_amp_br "        if (_dst_amp_br(S, o + 1, c) == 1) { return 1; }" => "        return _dst_amp_br(S, o + 1, c);" -> "ADq (x86"
# mutant: str_pointer_through_a_pointer_copies src/frontend/parse/deref_store.cyr _dst_stra "    if (_dst_amp_br(S, a, e) == 0) { return 0; }" => "" -> "ADr (x86"
# mutant: if_of_addresses_is_a_word src/frontend/parse/decl/handle.cyr _hl_psrc_asg "    if (TOKTYP(S, a) == 15) { return _hl_psrc_ie(S, a, e); }\n" => "" -> "IE (x86"
# mutant: branches_step_alike src/frontend/parse/decl/handle.cyr _hl_psrc_ie "    _hl_psamp = 1;" => "    _hl_psamp = 0;" -> "IE+b (x86"
# mutant: if_of_strs_is_a_word src/frontend/parse/decl/handle.cyr _hl_psrc_ie "    if (s <= 0) { s = _hl_ie_str(S, a, e); }\n" => "" -> "SH (x86"
# mutant: str_handle_beside_an_address_is_a_word src/frontend/parse/decl/handle.cyr _hl_ie_str "if (_pa_sid(S, a, e) != ss || _pa_d != 1) {" => "if (ss > 0) {" -> "SH+a (x86"
# mutant: inline_str_in_a_branch_is_its_bytes src/frontend/parse/ctrl.cyr _ie_hval "    return _istr_ra(S, _istr_at(S, ti, e));" => "    return 0;" -> "SH+b (x86"
# mutant: dereferenced_str_in_a_branch_is_its_bytes src/frontend/parse/ctrl.cyr _ie_hval "    if (_istr_at(S, ti, e) == 0) { if (_istr_vdx(S, ti, e) == 1) { return 0; } }\n" => "" -> "SH+b (x86"
# mutant: str_in_an_inner_if_is_its_bytes src/frontend/parse/ctrl.cyr _ie_hval "{ _ie_hif = a; return PCMPE(S); }" => "{ return PCMPE(S); }" -> "SH+b (x86"
# mutant: if_through_a_str_pointer_is_its_bytes src/frontend/parse/deref_store.cyr _dst_stra "    _ie_hwant(S, a, e);" => "" -> "SH+c (x86"
# mutant: pointer_element_is_a_word src/frontend/parse/decl/struct_lit.cyr _spi_src "    rd = _spi_psrc(S, ft, fnm);\n" => "    rd = 0;\n" -> "LP (x86"
# mutant: pointer_globals_name_is_a_word src/frontend/parse/decl/struct_lit.cyr _spi_src "{ return _spi_psrc(S, ft, fnm); }" => "{ return 0; }" -> "LP+a (x86"
# mutant: sum_of_two_structs_is_a_pointer src/frontend/parse/decl/handle.cyr _hl_psid "            if (_hl_opstr(S, a, k) == 1) { return 0; }\n" => "" -> "LP+f (x86"
# mutant: sum_of_two_structs_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_parith "    if (s <= 0) { s = _ic_popr(S, a, e); }\n" => "" -> "LP+f (x86"
# mutant: an_if_of_handles_is_refused_further_down src/frontend/parse/decl/struct_lit.cyr _spi_psrc "    if (_pa_d == 1 && _spi_chain_has(S, ft, ps) == 1) { return 0; }" => "" -> "LP+g (x86"
# mutant: leafs_pointer_name_is_refused src/frontend/parse/decl/struct_lit.cyr _spi_src "return _spi_named(S, ft, GTI(S) - 1);" => "return 1;" -> "LP+c (x86"
# mutant: leafs_wrapped_name_is_refused src/frontend/parse/decl/struct_lit.cyr _spi_src "{ return _spi_named(S, ft, st); }" => "{ return 1; }" -> "LP+c (x86"
# mutant: str_leafs_pointer_name_is_refused src/frontend/parse/decl/struct_lit.cyr _spi_named "if (ps != _STR_SID(S) || d != 1 || _spi_first_str(S, ft) == 0) { return 1; }" => "return 1;" -> "LP+d (x86"
# mutant: returned_if_is_an_address src/frontend/parse/fn/ret_agg.cyr _ret_small_pw "{ return _hl_pval_ra(S, _cur_fn_ret_sid); }" => "{ return 0; }" -> "IR (x86"
# mutant: str_operand_is_its_first_word src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (str == 1) { _dro_want = 0 - 2 - (rb + _op_wrap(S, rb)); }" => "" -> "OS (x86"
# mutant: inline_str_operand_is_its_first_word src/frontend/parse/fn/call_agg.cyr _op_rhs "if (_istr_am == 1) { _istr_ra(S, ik); return 0 - 1; }" => "" -> "OS+a (x86"
# mutant: inline_str_among_values_is_a_word src/frontend/parse/types/ptr_ann.cyr _istr_eret "    _istr_ra(S, r);" => "" -> "ME (x86"
# mutant: dereferenced_str_among_values_is_a_word src/frontend/parse/types/ptr_ann.cyr _istr_erdx "    return _istr_vdx(S, ti, _arg_next(S, ti));" => "    return 0;" -> "ME+a (x86"
# mutant: arrays_element_is_a_word src/frontend/parse/decl/handle.cyr _hl_dpsid "_hl_amp_es(S, b + 1)" => "_hl_amp_sid(S, TOKVAL(S, b + 1))" -> "EL (x86"
# mutant: array_declared_below_has_no_type src/frontend/parse/decl/vector.cyr _arr_elem_toks "    return _arr_gelem_toks(S, n);" => "    return 0;" -> "EL+b (x86"
# mutant: arrays_of_two_modules_are_one src/frontend/parse/decl/vector.cyr _arr_gdecl "    while (d >= 0) {" => "    while (0 == 1) {" -> "EL+m (x86"
# mutant: array_goes_by_the_name_here src/frontend/parse/decl/vector.cyr _arr_gdecl "    var wn = _mod_wname(S, nm);" => "    var wn = nm;" -> "EL+n (x86"
# mutant: inline_body_is_the_callers src/frontend/parse/decl/vector.cyr _arr_elem_toks "        if (a0 < 0 || a0 > n) { a0 = 0; }" => "        if (a0 < 0) { a0 = 0; }" -> "EL+f (x86"
# 6.8.9: the next one left the question out, and the word before the table was in a page that is not there. The compiler's blocks stand
# elsewhere now and it is a 0, so that changed nothing: it reads far in front of the table.
# mutant: no_global_has_a_descriptor src/frontend/parse/decl/vector.cyr _arr_gelem_toks "    if (vi < 0) { return 0; }\n" => "    if (vi < 0) { vi = 0 - 268435456; }\n" -> "EL+e (x86"
# mutant: every_array_is_looked_for src/frontend/parse/decl/vector.cyr _arr_gelem_toks "    if (_arr_gdesc(S, vi) != 0x80) { return 0; }\n" => "" -> "N3"
# mutant: arrays_element_is_no_receiver src/frontend/parse/pair_scan.cyr _tok_ta_addr "    if (r <= 0) { return _tok_ta_garr(S, a, i, at); }" => "    if (r <= 0) { return 0; }" -> "EL+d (x86"
# mutant: binding_read_again src/frontend/parse/fn/generic.cyr _ibm_ask "    if (load64(r) == k && " => "    if (0 == 1 && load64(r) == k && " -> "N1"
# mutant: every_ask_is_the_outermost src/frontend/parse/fn/generic.cyr _ibm_ask "    if (_ibm_dp == 0) { _ibm_ep = _ibm_ep + 1; }" => "    _ibm_ep = _ibm_ep + 1;" -> "N2"
# mutant: token_pass_reads_again src/frontend/parse/pair_scan.cyr _tok_gen_tp_sid "    return _ibm_ask(S, fi, j + 1, w + 4, a, i);" => "    return _tok_gen_tp_rd(S, a, i, j, fi, w);" -> "N1"
# mutant: dereferenced_receiver_unread src/frontend/parse/decl/vector.cyr _tok_mch_whead "            if (t <= 0) { t = _gu_okc(_tok_ta_arg(S, a, ti, b + 1, 1)); }   # `(*gpf()).m(..)`, `(*o.p)`, `(*(&g))`\n" => "" -> "C3 (x86"
# mutant: operand_is_a_name src/frontend/parse/pair_scan.cyr _tok_ta_arith "    return _tok_ta_opnd(S, a, i, b, e);" => "    return 0;" -> "C3+a (x86"
# mutant: operand_chain_unread src/frontend/parse/pair_scan.cyr _tok_ta_opnd "        if (_acv_is == 1) { return _gu_okc(r); }\n" => "" -> "C3+a (x86"
# mutant: operand_ends_at_a_parenthesis src/frontend/parse/decl/vector.cyr _acv_walk "    if (ptr >= 3) { if (t == 6 || t == 7 || t == 113 || t == 116) { return 1; } }\n" => "" -> "C3+a2 (x86"
# mutant: value_leaf_is_a_pointer src/frontend/parse/decl/vector.cyr _acv_bind "if (ptr == 3) { r = _acv_pleaf(S); }" => "if (ptr == 3) { r = 0; }" -> "C3+a (x86"
# mutant: known_callee_unread src/frontend/parse/pair_scan.cyr _tok_ta_pcall "        if (_hl_icp == 1) { return t; }\n" => "" -> "C3+b (x86"
# mutant: known_callee_of_two_stars_unread src/frontend/parse/pair_scan.cyr _tpl_call "        return _gu_okc(_ic_pp_deep(S, _fn_ret_ps(kf), d));\n" => "        return 0;\n" -> "C3+c2 (x86"
# mutant: double_pointer_operand_is_a_name src/frontend/parse/pair_scan.cyr _tok_pp_arith "    return _tok_pp_opnd(S, a, i, b, e, d);" => "    return 0;" -> "C3+c (x86"
# mutant: address_of_a_pointer_unread src/frontend/parse/pair_scan.cyr _tok_pp_opnd "        return _tpl_name(S, a, i, b + 1, 1, d);" => "        return 0;" -> "C3+d (x86"
# mutant: literal_operand_is_an_address src/frontend/parse/fn/call_agg.cyr _op_rhs_arg "    if (_op_strl(S, fi, rb) == 1) { return 1; }\n" => "" -> "OA (x86"
# mutant: tuple_operand_is_no_address src/frontend/parse/fn/call_agg.cyr _op_td "    if (_tup_is(S, s) == 1) { return 1; }\n" => "" -> "OA+b (x86"
# mutant: tuple_literal_operand_is_refused src/frontend/parse/fn/call_agg.cyr _op_rhs_arg "    if (lp >= 0) {" => "    if (lp < 0 - 9) {" -> "OA+b (x86"
# mutant: dyn_operand_is_an_address src/frontend/parse/fn/call_agg.cyr _op_td "    return _dyn_is(S, s);" => "    return 0;" -> "OA+c (x86"
# mutant: dyn_operand_takes_the_rest src/frontend/parse/types/dyn.cyr _dyn_sarg_to "if (opd == 1) { _fac_q(S); } else { PCMPE(S); }" => "PCMPE(S);" -> "OA+d (x86"
# mutant: dereferenced_operand_is_a_strs_bytes src/frontend/parse/fn/call_agg.cyr _op_rhs " | _mv_pstr(S, fi, 1);" => ";" -> "OA+a (x86"
# mutant: pointer_arrays_element_is_a_word src/frontend/parse/expr/deref.cyr _amp_pw "    return _amp_aw(S, b + 1);" => "    return 0;" -> "AP (x86"
# mutant: pointer_arrays_element_has_no_struct src/frontend/parse/decl/handle.cyr _hl_amp_psid "    s = _pa_aamp(S, b + 1);" => "    s = 0;" -> "AP (x86"
# mutant: double_pointer_arrays_element_is_a_pointer src/frontend/parse/decl/handle.cyr _hl_amp_psid "    if (_pa_d != 2) { return 0; }\n" => "" -> "AP+m (x86"
# mutant: pointer_arrays_address_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_pp_addr "    if (aw != 0) { return _ic_pp_aw(S, i, aw, d); }\n" => "" -> "AP+b (x86"
# mutant: double_pointer_arrays_address_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_pp_aw "    if (d > 2) { return _ic_pp_deep(S, w, d - 1); }\n" => "" -> "AP+m (x86"
# mutant: double_pointer_array_binds_one_star_down src/frontend/parse/types/ptr_ann.cyr _ic_pp_aw "if (_pa_d == 2) { return _ic_pp_ok(S, s); }" => "return _ic_pp_ok(S, s);" -> "AP+m (x86"
# mutant: array_of_scalar_pointers_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_pp_aw "    return _ic_pscalar(w);" => "    return 0 - 8;" -> "AP+m (x86"
# mutant: pointer_array_is_no_receiver src/frontend/parse/pair_scan.cyr _tpl_name "    if (_arr_gelem_toks(S, at) == 1) { return _tpl_ann(S, _aet_s, amp, d); }\n" => "" -> "AF (x86"
# mutant: named_pointer_array_is_no_receiver src/frontend/parse/pair_scan.cyr _tok_ta_glob "if (t > 0 && _pa_d == 2) {" => "if (t < 0) {" -> "AF (x86"
# mutant: name_of_an_array_has_no_word src/frontend/parse/expr/deref.cyr _anm_pw "    return _amp_aw(S, b);" => "    return 0;" -> "AN (x86"
# mutant: name_of_an_array_has_no_struct src/frontend/parse/decl/handle.cyr _hl_osid "    if (_anm_pw(S, a, e) == 0) { return 0; }" => "    if (e > 0) { return 0; }" -> "AN (x86"
# mutant: name_of_a_double_pointer_array_is_a_pointer src/frontend/parse/decl/handle.cyr _hl_osid "    if (_pa_d != 2) { return 0; }\n" => "" -> "AN+m (x86"
# mutant: named_element_is_read_as_a_word src/frontend/parse/expr/deref.cyr _deref_read "    _anm_mark(S, d);\n" => "" -> "AN+m (x86"
# mutant: named_element_is_stored_as_a_word src/frontend/parse/deref_store.cyr _deref_store "    _anm_mark(S, d);\n" => "" -> "AN+m (x86"
# mutant: named_element_of_two_stars_is_a_word src/frontend/parse/decl/handle.cyr _hl_dref_psid "_ps_pin(_hl_opw(S, a, e))" => "_ps_pin(_hl_pw(S, a, e))" -> "AN+m (x86"
# mutant: named_vectors_element_is_a_lane src/frontend/parse/expr/deref.cyr _dop_vd "    if (vd == 0) { vd = _ps_vdesc(_anm_pw(S, a, e)); }" => "" -> "AN+v (x86"
# mutant: named_float_element_is_an_integer src/frontend/parse/decl/gvar.cyr _flt_ptee "_hl_opw(S, a, e)" => "_hl_pw(S, a, e)" -> "AN+m (x86"
# mutant: named_declaration_binds_a_word src/frontend/parse/decl/handle.cyr _sci_star "    if (_anm_pw(S, ti + 1, ti + 2) != 0) { return 0; }" => "" -> "AN (x86"
# mutant: named_array_of_str_passes_its_bytes src/frontend/parse/fn/call_args.cyr _sarg_istr_dx "_hl_osid(S, a + 1, pe)" => "_hl_psid(S, a + 1, pe)" -> "AN+m (x86"
# mutant: dereference_given_by_value_unread src/frontend/parse/pair_scan.cyr _tok_ta_deref "    return _tok_ta_arg(S, a, i, at, 1);" => "    return 0;" -> "C3+e (x86"
# mutant: handle_given_by_value_unread src/frontend/parse/pair_scan.cyr _tok_ta_deref "{ return _tok_ta_decl(S, a, i, TOKVAL(S, at)); }" => "{ var r = _tok_ta_decl(S, a, i, TOKVAL(S, at)); if (_ttd_ptr == 0) { return 0; } return r; }" -> "C3+e4 (x86"
# mutant: arrays_name_is_no_source src/frontend/parse/decl/handle.cyr _hl_psrc_asg "if (e == a + 1 && _anm_pw(S, a, e) != 0) {" => "if (e < a) {" -> "PN (x86"
# mutant: arrays_name_by_value_is_an_address src/frontend/parse/decl/handle.cyr _hl_parg "return _anm_pw(S, b, e) != 0;" => "return 0;" -> "PN+b (x86"
# mutant: returned_arrays_name_is_no_struct src/frontend/parse/fn/ret_agg.cyr _ret_ptr_src " && _anm_pw(S, a, pe) == 0" => "" -> "PN+a (x86"
# mutant: arrays_name_binds_an_i64 src/frontend/parse/fn/generic.cyr _ic_arg "if (aw != 0) { return _ic_pp_aw(S, a, aw, 2); }" => "" -> "GN (x86"
# mutant: arrays_name_is_no_carrier src/frontend/parse/fn/generic.cyr _gsc_arg "    if (_amp_aw(S, a) != 0) {" => "    if (a < 0) {" -> "GN+b (x86"
# mutant: double_pointer_arrays_name_binds_an_i64 src/frontend/parse/types/ptr_ann.cyr _ic_pp_arg "    var aw = _amp_aw(S, a);" => "    var aw = 0;" -> "GN+b (x86"
# mutant: carriers_element_is_no_pointer src/frontend/parse/decl/vector.cyr _arr_parg "    if (_arr_elem_toks(S, a) == 1) {" => "    if (a < 0) {" -> "GN+b (x86"
# mutant: global_carrier_array_unread src/frontend/parse/pair_scan.cyr _tok_sc_name "if (TOKTYP(S, d + 2) != 8 || TOKTYP(S, d + 3) == 8) { d = 0 - 1; }" => "d = 0 - 1;" -> "GN+b (x86"
set -u
G=spelling_twins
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

# row <id> <exit status> <what>, the program on stdin: it compiles with no error and no warning, and gives that status
row() {
    cat > "$T/p.cyr"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ] || grep -aqE '^(error|warning):' "$T/err"; then
            bad "$1 ($leg): $3: rc $rc: $(grep -aE '^(error|warning):' "$T/err" | head -1 | cut -c1-200)"
            continue
        fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $3: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$2" ]; then ok "$1 ($leg): $3: $2"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
        rm -f "$T/p.$leg.exe"
    done
}

# ── the filed programs, each with the rest of its class behind it ──
row C1 3 "var x = (l).f(5);" <<'P'
struct S { a: i64; b: i64; }
impl S { fn f(self, k: i64): f64 { return 1.5; } }
fn m(): i64 { var l = S { 1, 2 }; var x = (l).f(5); return f64_to(x * 2.0); }
syscall(60, m());
P
zone() {   # <id> <the initializer of x> <what m returns of x>: 3
    cat > "$T/zone" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; }
struct Q { v: i64; }
struct N { n: i64; h: f64; }
impl S { fn f(self, k: i64): f64 { return 1.5; } fn q(self, k: i64): Q { var r = Q { k - 2 }; return r; } }
var g: S = S { 1, 2 };
var gn: N = N { 1, 1.5 };
fn gnf(): *N { return &gn; }
var gp: *S = &g;
fn gpf(): *S { return &g; }
fn id<T>(p: *T): *T { return p; }
fn mf(): f64 { return 1.5; }
var x = $2;
fn m(): i64 { return $3; }
syscall(60, m());
P
    row "$1" 3 "at top level, var x = $2;" < "$T/zone"
}
zone C1+a "(g).f(5)" "f64_to(x * 2.0)"
zone C1+b "(g).q(5)" "x.v"
zone C1+c "(gp + 0).q(5)" "x.v"
zone C1+d "id(&g).f(5)" "f64_to(x * 2.0)"
zone C1+e "fncall0(&gpf).f(5)" "f64_to(x * 2.0)"
zone C1+f "callptr(&mf)" "f64_to(x * 2.0)"
zone C1+g "(gn).h" "f64_to(x * 2.0)"
zone C1+h "(*callptr(&gnf)).h" "f64_to(x * 2.0)"
row C1+i 33 "var x = (*np).h; var y = callptr(&gnf).h; in a fn" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct N { n: i64; h: f64; }
var gn: N = N { 1, 1.5 };
fn gnf(): *N { return &gn; }
fn m(): i64 { var np: *N = &gn; var x = (*np).h; var y = callptr(&gnf).h; return f64_to(x * 20.0) + f64_to(y * 2.0); }
syscall(60, m());
P
row C2 15 "var a, b = (*pp).m<i64>(5); in a generic" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn g<T>(pp: **T): i64 { var a, b = (*pp).m<i64>(5); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; var p: *S = &l; return g(&p); }
syscall(60, m());
P
row C2+a 15 "... in one that nothing calls" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn g<T>(pp: **T): i64 { var a, b = (*pp).m<i64>(5); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; var p: *S = &l; var a, b = (*(&p)).m<i64>(5); return a * 10 + b; }
syscall(60, m());
P
row C2+b 15 "var a, b = id<T>(p).m<U>(u); in a generic" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<A>(self, x: A): (i64, i64) { return (1, x); } }
fn id<T>(p: *T): *T { return p; }
fn g<T, U>(p: *T, u: U): i64 { var a, b = id<T>(p).m<U>(u); return a * 10 + b; }
fn m(): i64 { var l = S { 1, 2 }; return g(&l, 5); }
syscall(60, m());
P
row C3 4 "return (*gpf()).rg(3); below its caller" <<'P'
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O { fn rg<V>(self, x: V): i64 { return x; } }
var g: S = S { 1, 2 };
fn gpf(): *S { return &g; }
fn q() { var v = fw()?; return OK(v); }
fn fw() { return (*gpf()).rg(3); }
fn m(): i64 { var t, v = q(); return t * 100 + v; }
syscall(60, m());
P

# ── the rest of C3: one forwarder a line, each below q ──
fwd() {   # <id> <what> <the receiver>
    cat > "$T/fwd" <<P
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; p: *S; pp: **S; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O {
    fn rg<V>(self, x: V): i64 { return x; }
    fn mp(self): *S { return self.p; }
    fn mpp(self): **S { return self.pp; }
    fn fw(self) { return $3.rg(3); }
}
var g: S = S { 1, 2 };
var gp: *S = &g;
var o: O = O { 1, 0, 0 };
var gh: S = &g;
fn idv<T>(x: T): T { return x; }
fn gpf(): *S { return &g; }
fn gppf(): **S { return &gp; }
fn q() { var v = f()?; return OK(v); }
fn f() { return o.fw(); }
fn m(): i64 { o.p = &g; o.pp = &gp; var t, v = q(); return t * 100 + v; }
syscall(60, m());
P
    row "$1" 4 "$2" < "$T/fwd"
}
fwd C3+a "((0 + self.mp()) - 0)" "((0 + self.mp()) - 0)"
fwd C3+a2 "(self.p + 0)" "(self.p + 0)"
fwd C3+b "(callptr(&gpf) + 0)" "(callptr(&gpf) + 0)"
fwd C3+c "(*(self.mpp() + 0))" "(*(self.mpp() + 0))"
fwd C3+c2 "(*callptr(&gppf))" "(*callptr(&gppf))"
fwd C3+d "(*(&gp) + 0)" "(*(&gp) + 0)"
fwd C3+e "idv(*(gp + 0))" "idv(*(gp + 0))"
fwd C3+e2 "idv(*self.p)" "idv(*self.p)"
fwd C3+e3 "idv(*(*self.pp))" "idv(*(*self.pp))"
fwd C3+e4 "idv(*gh), a handle" "idv(*gh)"

row D1 44 "width(o.m(pn) + 1) * 10 + width(o.m(pn))" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<T>(self, p: *T): *T { return p; } }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn m(): i64 { var o = S { 1, 2 }; var n: i32 = 7; var pn: *i32 = &n; return width(o.m(pn) + 1) * 10 + width(o.m(pn)); }
syscall(60, m());
P
row D1+a 44 "... with its list written out" <<'P'
struct S { a: i64; b: i64; }
impl S { fn m<T>(self, p: *T): *T { return p; } }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn m(): i64 { var o = S { 1, 2 }; var n: i32 = 7; var pn: *i32 = &n; return width(o.m<i32>(pn) + 1) * 10 + width(o.m<i32>(pn)); }
syscall(60, m());
P
row G 53 "sz(callptr(&mk)), width(fncall0(&gp)), dbl(callptr(&mf)), sz(callptr(&mi)) and width(callptr(&gi))" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; }
var g: S = S { 1, 2 };
fn mk(): S { return g; }
fn gp(): *S { return &g; }
fn mf(): f64 { return 2.5; }
fn mi(): i32 { return -7; }
fn gi(): *i32 { return 0; }
fn sz<T>(x: T): i64 { return sizeof(T); }
fn dbl<T>(x: T): T { return x + x; }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn m(): i64 { return sz(callptr(&mk)) + width(fncall0(&gp)) + f64_to(dbl(callptr(&mf))) + sz(callptr(&mi)) * 2 + width(callptr(&gi)) * 2; }
syscall(60, m());
P
row GA 76 "width(&ga), g.m(&az), in a closure, wbx(&ab), and an array of a generic's own T" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct S { a: i64; b: i64; }
struct Bx<T> { v: T; k: i64; }
var g: S = S { 1, 2 };
fn width<T>(p: *T): i64 { return sizeof(T); }
fn wbx<T>(p: *Bx<T>): i64 { return sizeof(T); }
impl S { fn m<T>(self, p: *T): i64 { return sizeof(T); } }
fn h<T>(t: T): i64 { var a: T[2]; return width(&a); }
fn m(): i64 {
    var az: S[2];
    var ab: Bx<i32>[2];
    var f = |n| width(&az) + n;
    return width((&ga)) + g.m(&az) + fncall1(f, 0) + wbx(&ab) + h(g) + h(1);
}
var ga: S[2];
alloc_init();
syscall(60, m());
P
row GP 104 "wpp(callptr(&pp)), wbx((fncall0(&pb))), wbv(callptr(&bv)), a *(..), a **i32, a named argument, a method's" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; }
struct Bx<T> { v: T; k: i64; }
var g: S = S { 1, 2 };
var gp: *S = &g;
var gb: Bx<S> = Bx<S> { 1, 2, 3 };
fn pp(): **S { return &gp; }
fn pn(): **i32 { return 0; }
fn pb(): *Bx<S> { return &gb; }
fn bv(): Bx<S> { return gb; }
fn wpp<T>(p: **T): i64 { return sizeof(T); }
fn wbx<T>(p: *Bx<T>): i64 { return sizeof(T); }
fn wbv<T>(b: Bx<T>): i64 { return sizeof(T); }
impl S { fn m<T>(self, p: **T): i64 { return sizeof(T); } }
fn m(): i64 {
    var v = &pp;   # a callee in a variable: an i64
    return wpp(callptr(&pp)) + wbx((fncall0(&pb))) + wbv(callptr(&bv)) + wpp(callptr(&pn)) + wpp(p: callptr(&pp)) + g.m(callptr(&pp)) + wpp(callptr(v)) + wbx(callptr(&pb)) - 4;
}
syscall(60, m());
P
for x in 'GF|gq(callptr(&mk))' 'GF|gq(mk())' 'GF|gq(&gbs)' 'GF|gqq((fncall0(&mpp)))' 'GF|id(&gas)'; do
    cat > "$T/gf" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct Bq<T> { p: *T; k: i64; }
impl S { fn rg<V>(self, x: V): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
fn gq<T>(b: *Bq<T>): *T { return b.p; }
fn gqq<T>(p: **T): *T { return *p; }
fn id<T>(p: *T): *T { return p; }
var g: S = S { 1, 2 };
var gp: *S = &g;
var gb: Bq<S> = Bq<S> { &g, 1 };
fn mk(): *Bq<S> { return &gb; }
fn mpp(): **S { return &gp; }
fn q() { var v = f()?; return OK(v); }
fn f() { return ${x#*|}.rg(3); }
fn m(): i64 { *(&gbs) = gb; *(&gas) = g; var t, v = q(); return t * 100 + v; }
var gbs: Bq<S>[2];
var gas: S[2];
syscall(60, m());
P
    row "${x%%|*}" 4 "return ${x#*|}.rg(3); below its caller" < "$T/gf"
done
for x in 'FS|(*b.pp).mm()' 'FS+a|(**b.pp).b' 'FS+b|(*(b.pp)).mt<T>(*b.p) - 16'; do
    cat > "$T/fs" <<P
include "lib/syscalls.cyr"
struct S { a: i64; b: i64; }
struct Bp<T> { k: i64; pp: **T; p: *T; }
impl S { fn mm(self): i64 { return self.b; } fn mt<U>(self, x: U): i64 { return self.b + sizeof(U); } }
var g: S = S { 1, 7 };
var gp: *S = &g;
fn h<T>(b: *Bp<T>): i64 { return ${x#*|}; }
fn v<T>(b: Bp<T>): i64 { return ${x#*|}; }
fn m(): i64 { var b = Bp<S> { 0, &gp, gp }; return h(&b) + v<S>(b); }
syscall(60, m());
P
    row "${x%%|*}" 14 "${x#*|} in a generic, pp a field declared **T" < "$T/fs"
done
for x in 'DT|fn m(): i64 { var a, b = callptr(&two); var c, d = (fncall0(&two)); return (a + c) * 10 + f64_to(b * 2.0) + f64_to(d * 2.0) - 33; }' \
         'DT+z|fn m(): i64 { return a * 10 + f64_to(b * 2.0); }'; do
    cat > "$T/dt" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
$(case $x in DT+z*) echo 'var a, b = callptr(&two);' ;; esac)
fn two(): (i64, f64) { return (3, 1.5); }
${x#*|}
syscall(60, m());
P
    row "${x%%|*}" 33 "the element types of a destructured callptr(&two)$(case $x in DT+z*) echo ', in the declaration zone' ;; esac)" < "$T/dt"
done
row D4 6 "(*mkpq(ap(|d| { gn = 2; return 4; }, 1))).b" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct P { a: i64; b: i64; }
var gg: P = P { 5, 6 };
var gn = 0;
fn mkpq(k: i64): *P { return &gg; }
fn ap(c, k: i64): i64 { return fncall1(c, k); }
fn m(): i64 { return (*mkpq(ap(|d| { gn = 2; return 4; }, 1))).b; }
alloc_init();
syscall(60, m());
P
for x in 'D4+a|var o = W { 1, gg }; o.s.b = 1; o.s = (*mkpq(ap(|d| { gn = 2; return 4; }, 1))); return o.s.b;' \
         'D4+b|var o = W { 1, *mkpq(ap(|d| { gn = 2; return 4; }, 1)) }; return o.s.b;'; do
    cat > "$T/clo" <<P
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
struct P { a: i64; b: i64; }
struct W { n: i64; s: P; }
var gg: P = P { 5, 6 };
var gn = 0;
fn mkpq(k: i64): *P { return &gg; }
fn ap(c, k: i64): i64 { return fncall1(c, k); }
fn m(): i64 { ${x#*|} }
alloc_init();
syscall(60, m());
P
    row "${x%%|*}" 6 "${x#*|}" < "$T/clo"
done

# ── AD ── the address of a struct, assigned to a struct
row AD 0 "o = &o2; return o.a == &o2;" <<'P'
struct TT { a: i64; b: i64; }
fn m(): i64 {
    var o = TT { 1, 2 };
    var o2 = TT { 5, 6 };
    o = &o2;
    return o.a == &o2;
}
syscall(60, m());
P
adr() {   # <id> <the body>: 56
    printf 'struct TT { a: i64; b: i64; }\nstruct W { n: i64; s: TT; }\nfn m(): i64 { var o = TT { 1, 2 }; var o2 = TT { 5, 6 }; %s }\nsyscall(60, m());\n' "$2" > "$T/adr"
    row "$1" 56 "$2" < "$T/adr"
}
adr AD+a "o = &o2; o2.a = 9; return o.a * 10 + o.b;"
adr AD+b "var w: W; w.s = &o2; return w.s.a * 10 + w.s.b;"
adr AD+c "var az: TT[2]; store64(&az, 5); store64(&az + 8, 6); o = &az; return o.a * 10 + o.b;"
adr AD+d "var h: TT = &o; h = &o2; o2.a = 5; return h.a * 10 + h.b + (o.a - 1);"

row ADs 56 "t = &u; of two inline Strs: a local, a parameter's copy, a global at top level, a captured one, a branch" <<'P'
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
var gt: Str = Str { "abcdefgh", 8 };
var gu: Str = Str { "xy", 2 };
fn m(): i64 {
    var t = Str { "abcde", 5 }; var u = Str { "12", 2 };
    var r = (gt.len == 2) + (load8(gt.data) == 120);
    t = &u; u.len = 9;
    r += str_len(t) * 10 + load8(t.data) - 49;
    var f = |n| { var l = Str { "abc", 3 }; l = &t; return l.len; };
    r += fncall1(f, 1) * 10;
    for (var i = 0; i < 1; t = &gu) { i += 1; }
    r += (t.data == gu.data);
    t = if (r) { &u } else { &gu };
    return r + t.len + (t.data == u.data) * 4;
}
alloc_init();
gt = &gu;
syscall(60, m());
P

sth() {   # <id> <what>, the program below its head on stdin: 56
    { cat <<'H'; cat; } > "$T/sth"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct W { n: i64; ps: *Str; }
var gt: Str = Str { "g", 1 };
var gu: Str = Str { "gugugu", 6 };
var gv: Str = Str { "gvg", 3 };
var names: Str[2];
fn gpf(): *Str { return &gt; }
fn set(p: *Str): i64 { var u = Str { "abcde", 5 }; *p = &u; u.len = 9; return 0; }
H
    row "$1" 56 "$2" < "$T/sth"
}
sth ADp "*p = &u; through a *Str: a name, a parameter, a field, **pp, *gp(), *(p + 1), a handle, *pa, &names, a capture, a for step, at top level" <<'P'
fn is(t: *Str, u: *Str): i64 { return (t.len == u.len) && (t.data == u.data); }
fn m(): i64 {
    var t = Str { "q", 1 }; var p: *Str = &t; var r = 0;
    *p = &gu; r += is(&t, &gu);
    set(&t); r += (t.len == 5) && (load8(t.data) == 97);
    var w = W { 1, &t }; *w.ps = &gv; r += is(&t, &gv);
    var pp: **Str = &p; **pp = &gu; r += is(&t, &gu);
    *gpf() = &gv; r += is(&gt, &gv);
    var az: Str[2]; var pz: *Str = &az; *(pz + 1) = &gu; r += is(pz + 1, &gu);
    var h: Str = str_from("abcdefgh"); var h2: Str = h; *h = &gv; r += (h2.len == 3) && (h2 == h);
    var pa: *Str[2]; store64(&pa, &t); *pa = &gv; r += is(&t, &gv);
    store64(&names, gu.data); store64(&names + 8, 6); *p = &names; r += is(&t, &gu);
    var f = |k| { *p = &gv; return k; }; fncall1(f, 1); r += is(&t, &gv);
    for (var i = 0; i < 1; *p = &gu) { i += 1; }
    return r + is(&t, &gu);
}
alloc_init();
var gp: *Str = &gt;
*gp = &gu;
var g1 = (gt.len == 6) && (load8(gt.data + 1) == 117);
syscall(60, m() * 4 + g1 * 12);
P
sth ADq "... an if-expression with such a branch: two addresses, one and a *Str, an if inside an if, an elif, in parentheses" <<'P'
fn one(c): i64 {
    var t = Str { "q", 1 }; var q: *Str = &gv; var p: *Str = &t;
    *p = (if (c == 0) { (&gu) } elif (c == 1) { q } else { if (c == 2) { &gu } else { q } });
    return t.len * 10 + (t.data == gu.data) + (t.data == gv.data) * 2;
}
fn two(c): i64 { var t = Str { "q", 1 }; var p: *Str = &t; *p = if (c) { &gu } else { &gv }; return t.len; }
fn three(c): i64 { var t = Str { "q", 1 }; var q: *Str = &gv; var p: *Str = &t; *p = if (c) { q } else { &gu }; return t.len; }
fn m(): i64 { return (one(0) == 61) + (one(1) == 32) + (one(2) == 61) + (one(3) == 32) + (two(1) == 6) + (two(0) == 3) + (three(1) == 3) + (three(0) == 6); }
syscall(60, m() * 7);
P
sth ADr "... and a pointer's own word is stored as before: *p = q; and an if-expression of two *Strs (the user's D73)" <<'P'
fn m(): i64 {
    var t = Str { "q", 1 }; var q: *Str = &gv; var p: *Str = &t; var r = 0;
    *p = q; r += (t.len == 1) && (t.data == q);
    *p = if (r) { q } else { p }; r += (t.len == 1) && (t.data == q);
    *p = *q; return r + (t.len == 1) + (t.data == q);
}
syscall(60, m() * 14);
P

# ── IE ── an if-expression of such addresses, or of pointers, assigned to a struct
row IE 6 "o = if (o.a) { &o2 } else { &o3 };" <<'P'
struct S { a: i64; b: i64; }
fn m(): i64 { var o = S { 1, 2 }; var o2 = S { 5, 6 }; var o3 = S { 7, 8 }; o = if (o.a) { &o2 } else { &o3 }; return o.b; }
syscall(60, m());
P
iex() {   # <id> <what> <the program below the structs>: 56
    { cat <<'P'; printf '%s\n' "$3"; } > "$T/iex"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
struct S { a: i64; b: i64; }
struct W { n: i64; s: S; p: *S; }
struct Bx<T> { v: T; k: i64; }
var g: S = S { 1, 2 };
var g2: S = S { 5, 6 };
var g3: S = S { 7, 8 };
fn gp(k): *S { if (k) { return &g2; } return &g3; }
P
    row "$1" 56 "$2" < "$T/iex"
}
iex IE+a "o2 is another struct after it" 'fn m(): i64 { var o = g; var o2 = g2; o = if (o.a) { &o2 } else { &g3 }; o2.a = 9; return o.a * 10 + o.b; }
syscall(60, m());'
iex IE+b "a field, from a pointer and an address" 'fn m(): i64 { var w: W; w.n = 0; w.p = &g3; var p: *S = &g2; w.s = if (w.n) { &g3 } else { p }; return w.s.a * 10 + w.s.b + w.n + (w.p != &g3); }
syscall(60, m());'
iex IE+c "*q, an if inside an if, in parentheses" 'fn m(): i64 { var o = g; var q: *S = &o; *q = (if (o.a) { if (o.b == 9) { q } else { (&g2) } } else { q }); return o.a * 10 + o.b; }
syscall(60, m());'
iex IE+d "a global, in a for step" 'fn m(): i64 { for (var i = 0; i < 1; g = if (i) { &g2 } else { &g3 }) { i += 1; } return g.a * 10 + g.b; }
syscall(60, m());'
iex IE+e "every spelling of a pointer: a call, a field, *pp, p + n, an array of S, an elif" 'fn m(): i64 {
    var o = g; var w: W; w.p = &g3; var p: *S = &g2; var pp: **S = &p; var az: S[2]; var r = 0;
    o = if (o.a) { gp(1) } else { w.p }; r += o.b;
    o = if (o.a == 9) { &az } elif (o.a) { w.p } else { p }; r += o.b;
    o = if (r) { *pp } else { &g3 }; r += o.b;
    o = if (r) { p + 1 - 1 } else { callptr(&gp, 0) }; r += o.b;
    p = &az; p.a = 30; p.b = 9;
    o = if (r) { &az } else { p }; return r + o.a;
}
syscall(60, m());'
iex IE+f "a handle is rebound, and a declaration declares one" 'fn m(): i64 { var o = g; var o2 = g; var h: S = &o; h = if (o.a) { &o2 } else { &o }; var x: S = if (o.a) { &o2 } else { &o }; o2.a = 5; x.b = 6; return h.a * 10 + h.b + (o.a - 1); }
syscall(60, m());'
iex IE+g "in a closure, of captured names, and through a captured pointer" 'fn m(): i64 {
    var o2 = g2; var o = g; var p: *S = &g3; var q: *S = &o;
    var f = |n| { var l = S { 1, 2 }; l = if (n) { &o2 } else { p }; *q = if (n) { p } else { &o2 }; return l.a * 10 + l.b; };
    return fncall1(f, 1) + (o.a * 10 + o.b != 78);
}
alloc_init();
syscall(60, m());'
iex IE+h "at top level: a global, its field, *q" 'var w: W = W { 1, 2, 3, 0 };
var q: *S = &g3;
g.a = 1;
g = if (g.a) { &g2 } else { q };
w.s = if (g.a) { &g } else { q };
*q = if (w.n) { &g2 } else { q };
g2.a = 9;
syscall(60, g.a * 6 + w.s.b * 2 + g3.a + g3.b + 3);'
iex IE+i "in a generic, of its own instance, at 8 and 16 bytes of T" 'fn h<T>(x: T): i64 { var a = Bx<T> { x, 5 }; var o = Bx<T> { x, 1 }; var b = Bx<T> { x, 6 }; o = if (o.k == 1) { &a } else { &b }; a.k = 9; return o.k; }
fn m(): i64 { return h(1) * 10 + h(g) + 1; }
syscall(60, m());'
iex IE+j "a parameter, and *self" 'impl S { fn k(self, c): i64 { *self = if (c) { &g2 } else { self }; return self.b; } }
fn u(o: S, c): i64 { o = if (c) { &g2 } else { &g3 }; return o.a * 10; }
fn m(): i64 { var o = g; return u(o, 1) + o.k(1) + (o.a - 5); }
syscall(60, m());'

row IR 56 "a fn of a struct of 8 bytes: { &a } else { p }, an if inside one, a parameter's address, of 3 bytes" <<'P'
struct Q { a: i64; }
struct T3 { a: i8; b: i8; c: i8; }
var g: Q = Q { 5 };
fn f(c, p: *Q): Q { return if (c) { &g } else { p }; }
fn k(c, p: *Q): Q { return (if (c == 1) { &g } else { if (c) { p } else { &g } }); }
fn t(c, p: *T3): T3 { var l = T3 { 1, 2, 3 }; return if (c) { &l } else { p }; }
fn m(): i64 { var q = Q { 6 }; var x = f(1, &q); var y = f(0, &q); var z = k(2, &q); g.a = 1; q.a = 1; var w = T3 { 4, 5, 6 }; var u = t(0, &w); var v = t(1, &w);
    return x.a * 5 + y.a + z.a + u.a + u.b + u.c + v.b + v.c - 1; }
syscall(60, m());
P

# ── SH ── an if-expression of `Str`s, into an inline one (6.8.9, the user's Q7: it ends 6.7.15's D15)
she() {   # <id> <exit status> <what> <the program below the includes>
    { printf 'include "lib/%s.cyr"\n' syscalls alloc str fnptr; printf '%s\n' "$4"; } > "$T/she"
    row "$1" "$2" "$3" < "$T/she"
}
she SH 3 "t = if (c) { a } else { b }; of two handles: the filed program, 0 before with a warning" 'fn f(a: Str, b: Str, c): i64 { var t = Str { "", 0 }; t = if (c) { a } else { b }; return t.len; }
alloc_init(); syscall(60, f(str_from("abc"), str_from("de"), 1));'
she SH+a 42 "... into a global, through *(&t), in a for step; a call, a field, a method, &u, a *Str, an if inside an if, captured; a handle rebinds" 'struct W { s: Str; n: i64; }
impl W { fn nm(self): Str { return self.s; } }
var G: Str = Str { "", 0 };
fn mk(n): Str { if (n > 0) { return str_from("abcd"); } return str_from("x"); }
fn k<T>(x: T, y: T, c): i64 { var t = Str { "", 0 }; t = if (c) { x } else { y }; return t.len; }
fn f(c): i64 {
    var a = mk(1); var b: Str = mk(0); var u = Str { "abcd", 4 }; var p: *Str = a; var w = W { a, 1 }; var t = Str { "", 0 }; var r = 0;
    G = if (c) { a } else { b }; r += G.len;
    *(&t) = if (c) { mk(1) } else { b }; r += t.len; t.len = 0;
    t = if (c) { w.s } else { b }; r += t.len; t.len = 0;
    t = (if (c) { (w.nm()) } else { b }); r += t.len; t.len = 0;
    t = if (c) { &u } else { b }; r += t.len; t.len = 0;
    t = if (c) { p } else { b }; r += t.len; t.len = 0;
    t = if (c == 0) { b } else { if (c) { a } else { &u } }; r += t.len; t.len = 0;
    for (var i = 0; i < 1; t = if (c) { a } else { b }) { i += 1; }
    r += t.len;
    var g = |z| { var v = Str { "", 0 }; v = if (z) { a } else { b }; return v.len; };
    var h: Str = b; h = if (c) { a } else { b };
    a.len = 2;
    return r + fncall1(g, 1) + k(mk(1), b, c) + h.len + 2 * (t.len == 4);
}
alloc_init();
var z: Str = Str { "", 0 };
z = if (1) { mk(1) } else { mk(0) };
syscall(60, f(1) + z.len - 4);'
she SH+b 15 "... an inline u and *p in a branch, beside each other and beside a handle, in an inner if, a for step, a closure, at top level" 'var U: Str = Str { "abcde", 5 };
var G: Str = Str { "", 0 };
fn is(t: *Str, s: *Str): i64 { return t.data == s.data && t.len == s.len; }
fn f(c, a: Str): i64 {
    var u = Str { "abc", 3 }; var v = Str { "xy", 2 }; var p: *Str = a; var t = Str { "", 0 }; var r = 0;
    t = if (c) { u } else { v }; r += is(&t, &u);
    t = if (c == 0) { u } else { v }; r += is(&t, &v);
    t = if (c) { *p } else { v }; r += is(&t, a);
    t = if (c == 0) { a } elif (c) { (u) } else { &v }; r += is(&t, &u);
    t = (if (c) { (if (c == 2) { a } else { (u) }) } else { a }); r += is(&t, &u);
    t = if (c) { if (c == 2) { U } else { *(&v) } } else { *a }; r += is(&t, &v);
    G = if (c) { U } else { u }; r += is(&G, &U);
    *(&t) = if (c) { *a } else { u }; r += is(&t, a);
    for (var i = 0; i < 1; t = if (c) { u } else { v }) { i += 1; } r += is(&t, &u);
    t = if (str_len(if (c) { a } else { a }) == 4) { v } else { u }; r += is(&t, &v);
    var g = |z| { var w = Str { "", 0 }; w = if (z) { u } else { *(&v) }; return is(&w, if (z) { &u } else { &v }); };
    return r + fncall1(g, 1) + fncall1(g, 0);
}
alloc_init();
var z: Str = Str { "", 0 };
z = if (G.len == 0) { U } else { str_from("x") };
var r = is(&z, &U);
z = if (G.len) { U } else { *(&G) };
r += is(&z, &G);
U.len = 5;
syscall(60, r + f(1, str_from("abcd")) + (z.len == 0));'
she SH+c 33 "... through a *Str, when a branch is an address; the others are a handle, an inline v" 'fn f(c, a: Str, h: Str): i64 {
    var u = Str { "abc", 3 }; var v = Str { "xy", 2 }; var q: *Str = h; var r = 0;
    *q = if (c) { &u } else { v }; r += h.len + (h.data == u.data);
    *q = if (c == 0) { &u } else { v }; r += h.len * 10 + (h.data == v.data);
    *q = if (c) { a } else { &v };
    return r + h.len + (h.data == a.data) * 4;
}
alloc_init(); syscall(60, f(1, str_from("abcd"), str_from("")));'

# ── LP ── a pointer to the struct as the element of a nested struct field (6.8.9, the user's Q7)
she LP 1 "MT { &t2, 1 } copies t2, as MT { p, 1 }: the filed program, 11 before" 'struct T { a: i64; }
struct MT { t: T; n: i64; }
var t2: T = T { 7 };
fn f(): i64 { var m = MT { &t2, 1 }; return (m.t.a == &t2) * 10 + m.n; }
syscall(60, f());'
LPT='struct P { a: i64; b: i64; }
struct W { s: P; n: i64; }
struct N { k: i64; w: W; }
struct L { z: *P; n: i64; }
struct O { l: L; k: i64; }
struct Bx<T> { v: T; n: i64; }
struct H { p: *P; }
var g: P = P { 5, 6 };
var G: *P = &g;
var gh: H = H { &g };
fn gp(): *P { return &g; }
fn of(w: *W): i64 { return (w.s.a * 10 + w.s.b + w.n == 57); }
'
she LP+a 11 "every spelling: &g, (&g), a global, (a global), a call, callptr(&f), a field, p + 0, *pp, an if, captured" "$LPT"'fn m(c): i64 { var p: *P = &g; var pp: **P = &p;
    var w1 = W { &g, 1 }; var w2 = W { (&g), 1 }; var w3 = W { G, 1 }; var w4 = W { gp(), 1 }; var w5 = W { callptr(&gp), 1 }; var w6 = W { gh.p, 1 };
    var w7 = W { p + 0, 1 }; var w8 = W { *pp, 1 }; var w9 = W { (G), 1 }; var wa = W { if (c) { &g } else { p }, 1 };
    var f = |z| { var l = W { p, z }; var k = W { &g, z }; return of(&l) * of(&k); };
    return of(&w1) + of(&w2) + of(&w3) + of(&w4) + of(&w5) + of(&w6) + of(&w7) + of(&w8) + of(&w9) + of(&wa) + fncall1(f, 1); }
alloc_init();
syscall(60, m(1));'
she LP+b 73 "a struct further down the first fields, a generic one, a frame own copy; in the declaration zone and at top level" "$LPT"'var z = N { 3, &g, 4 };
fn m(): i64 { var l = P { 1, 2 }; var w = W { &l, 9 }; l.a = 7; var n = N { 3, &g, 4 }; var b = Bx<P> { &g, 8 };
    return w.s.a + n.w.s.b + n.w.n + b.v.a * 10 + b.n + z.k * z.w.s.a - z.w.n; }
var r = m();
var w = W { &g, 1 };
syscall(60, r + of(&w) - 8);'
she LP+c 54 "a first leaf that is a *P takes every pointer to one, its name too (refused before); what points at no struct is a word" "$LPT"'var buf[2];
struct T { a: i64; }
struct MT { t: T; n: i64; }
fn m(): i64 { var p: *P = &g; var h: P = &g; var i = 3;
    var a = O { &g, 1, 2 }; var b = O { p, 1, 2 }; var c = O { h, 1, 2 }; var d = O { gp(), 1, 2 }; var e = O { p + 0, 1, 2 }; var f = O { (p), 1, 2 }; var k = O { ((h)), 1, 2 };
    var x = MT { &buf, 1 }; var y = MT { &i, 2 };
    return a.l.z.b + b.l.z.b + c.l.z.b + d.l.z.b + e.l.z.b + f.l.z.b + k.l.z.b + a.l.n + e.k + (x.t.a == &buf) * 4 + (y.t.a == &i) * 5; }
syscall(60, m());'
she LP+e 74 "... the name of an array of *P, whose first element it is (PN), in a closure too" "$LPT"'fn m(): i64 { var pa: *P[2]; store64(&pa, &g); var w = W { pa, 1 }; var x = W { (pa), 2 }; var f = |z| { var l = W { pa, z }; return l.s.b; };
    return w.s.a * 10 + w.s.b + w.n + x.s.b + x.n + fncall1(f, 3) + (w.s.a == x.s.a) * 3; }
alloc_init();
syscall(60, m());'
she LP+d 16 "... and a first leaf that is a Str the name of a *Str, as &u and p + 0" 'struct WS { s: Str; n: i64; }
struct OS { v: WS; k: i64; }
var U: Str = Str { "abcd", 4 };
fn m(p: *Str): i64 { var a = OS { p, 1, 2 }; var b = OS { &U, 1, 2 }; var c = OS { (p), 1, 2 }; var d = OS { p + 0, 1, 2 }; return a.v.s.len + b.v.s.len + c.v.s.len + d.v.s.len; }
syscall(60, m(&U));'
she LP+f 190 "a struct value in front of a + makes a sum of two structs, whatever stands behind it: an element (refused, or SIGSEGV), a field, a branch, a return; a generic has its T from it" 'struct P { a: i64; b: i64; }
struct Q { a: i64; }
struct Z { u: i64; v: i64; }
struct W { s: P; n: i64; }
struct V { q: Q; n: i64; }
fn P_add(x: *P, y: *P): P { var r = P { x.a + y.a, x.b + y.b }; return r; }
fn Q_add(x: *Q, y: *Q): Q { var r = Q { x.a + y.a }; return r; }
fn P_mul(x: *P, k: i64): P { var r = P { x.a * k, x.b * k }; return r; }
fn mk(x: *P): P { return *x; }
fn sum(x: *P, y: *P): P { return mk(x) + y; }
fn hs<T>(x: *T): i64 { return sizeof(T); }
fn gv<T>(x: *T): T { return *x; }
struct O { a: i64; b: i64; }
struct N { o: O; n: i64; }
fn O_add(x: *O, y: *Z): O { var r = O { x.a + y.u, x.b + y.v }; return r; }
fn m(c: i64): i64 {
    var l = P { 1, 2 }; var g = P { 3, 4 }; var q: *P = &g; var pp: **P = &q; var z = Z { 1, 1 }; var qz: *Z = &z;
    var w = W { l + q, 5 }; var x = W { mk(&l) + q + q, 6 }; var y = W { (*q) * 2 + q, 7 }; var i = W { 0 + q, 8 };   # 4 6, 7 10, 9 12, 3 4
    var r = w.s.b + x.s.b + y.s.b + i.s.b + i.n;              # 40
    w.s = **pp + q; r += w.s.b;                                # 48
    var o = O { 2, 3 }; var n = N { o + qz, 9 }; r += n.o.b;   # 52: a pointer to another struct behind it
    n.o = n.o + qz; r += n.o.b;                                # 57
    var k = Q { 5 }; var h = Q { 9 }; var pk: *Q = &k;
    var v = V { k + pk, 1 }; r += v.q.a;                       # 67
    v.q = if (c) { k + pk } else { h + pk }; r += v.q.a;       # 77
    var u = V { if (c) { h + pk } else { k + pk }, 1 }; r += u.q.a;   # 91
    var f = |zz| { var e = W { l + q, zz }; return e.s.b + e.n; };
    r += fncall1(f, 29);                                       # 126
    l = sum(&l, q); r += l.b;                                  # 132: l is 4 6
    r += hs(l + q) + hs(mk(&l) + q + q) + gv(l + q).b + (l + q).b + hs(k + pk) - 10;   # 16 16 10 10 8: 182
    return r + hs(*pk + pk + if (c) { pk } else { &h }) + (hs(l + (l + q)) == 16) * 2 - 2;   # 190
}
syscall(60, m(1));'
she LP+g 66 "an if of two handles of 8 bytes is the struct (6.7.11), further down the first fields too, by its branches and by theirs" 'struct P { a: i64; }
struct W { s: P; n: i64; }
struct N { k: i64; w: W; }
struct M { n: N; k: i64; }
var g: P = P { 9 };
fn m(c: i64): i64 {
    var h: P = &g; var k: P = alloc(8); k.a = 4; var l = P { 20 };
    var x = N { 3, if (c) { h } else { k }, 4 }; var y = N { 3, if (c == 0) { h } else { *k }, 5 }; var z = M { 1, if (c) { if (c) { k } else { h } } else { l }, 6, 7 };
    return x.w.s.a + x.w.n + y.w.s.a * 2 + y.w.n + z.n.w.s.a + z.n.w.n * 5 + z.k - 1; }
alloc_init();
syscall(60, m(1));'

# ── OS ── a `Str` operand by its dereference
opstr() {   # <id> <what> <the body of m>: 56
    { cat <<'P'; printf 'fn m(): i64 { var o = S { 5, 1 }; var t = T { 5 }; var u = str_new("abcdefgh", 6); var ps: *Str = u; var i = Str { "abcdef", 6 }; %s }\nalloc_init();\nsyscall(60, m());\n' "$3"; } > "$T/ops"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct S { a: i64; b: i64; }
struct T { a: i64; }
struct W { n: i64; st: Str; }
fn S_sub(x: S, y: Str): S { var r = S { x.a * 10 + str_len(y), x.b }; return r; }
fn T_sub(x: T, y: Str): i64 { return x.a * 10 + y.len; }
fn mks(n): Str { return str_new("abcdefgh", n); }
P
    row "$1" 56 "$2" < "$T/ops"
}
opstr OS "o - *u of a handle, by the operator and by name" 'var r = o - *u; var s = S_sub(o, *u); return r.a + s.a - 56;'
opstr OS+a "*(&i) and *&i of an inline Str" 'var r = o - *(&i); return r.a + (t - *&i) - 56;'
opstr OS+b "a *Str, a field, a call, **pps, in parentheses, at 8 bytes" 'var pps: **Str = &ps; var w: W; w.n = 0; w.st = u; var r = o - *ps; r.a += t - (*w.st); r.a += t - *mks(6); r.a += t - (**pps); return r.a - 168;'
opstr OS+c "before another operator, whose left operand it is not" 'var r = o - *u - *ps; return (r.a - 6) / 10 + (t - *u) - (o.b - 1) - 56 + (t - *ps) * 0 + 0 + r.b * 0;'

# ── OA ── an operand that its fn takes as an argument is made into one: a string literal, a tuple, a dyn
opa() {   # <id> <what> <the program below its operator fns>: 56
    { cat <<'P'; printf '%s\nalloc_init();\nsyscall(60, m());\n' "$3"; } > "$T/opa"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct S { a: i64; b: i64; }
struct Q { a: i64; }
struct R { a: i64; b: i64; c: i64; }
struct W { t: (i64, i64); }
trait Tr { fn tr(self): i64; }
impl Tr for S { fn tr(self): i64 { return self.a + self.b; } }
impl Tr for i64 { fn tr(self): i64 { return self + 1; } }
fn S_add(o: S, s: Str): i64 { return o.a * 10 + str_len(s); }
fn S_mul(o: S, t: (i64, i64)): i64 { return o.a * 100 + t.0 * 10 + t.1; }
fn S_sub(o: S, d: dyn Tr): i64 { return o.a * 10 + d.tr(); }
#inline
fn Q_add(o: Q, s: Str): Q { var r = Q { o.a + str_len(s) }; return r; }
#inline
fn Q_mul(o: Q, t: (i64, i64)): Q { var r = Q { o.a * t.0 + t.1 }; return r; }
fn Q_sub(o: Q, s: *Str): i64 { return o.a * 10 + s.len; }
fn R_add(o: R, s: Str): R { var r = R { o.a + str_len(s), o.b + 1, o.c }; return r; }
fn R_mul(o: R, t: (i64, i64)): R { var r = R { o.a * t.0, o.b * t.1, o.c }; return r; }
fn R_sub(o: R, d: dyn Tr): R { var r = R { o.a - d.tr(), o.b, o.c }; return r; }
const KS = "abc";
var gt: (i64, i64) = (3, 4);
var gs: S = S { 1, 2 };
P
    row "$1" 56 "$2" < "$T/opa"
}
opa OA "o + \"abcd\", S_add(o, \"abcd\")" 'fn m(): i64 { var o = S { 1, 2 }; return (o + "abcd") + (S_add(o, "abcd") == 14) * 42; }'
opa OA+a "a const, in parentheses, joined, and a step; a *Str" 'fn m(): i64 { var o = S { 0, 2 }; var q = Q { 1 }; var p: *Str = str_from("xy"); return (o + KS) + (o + ("abcd")) + (o + ("ab" + "cd")) + (o + ("abcd" + 1)) + (q - "abcde") + (q - *p) + (o + "abcd" + 1) + 10; }'
opa OA+b "o * t by a local, a global, a parameter, a capture, in parentheses, a literal and a field" 'fn g(o: S, t: (i64, i64)): i64 { return o * t; }
fn m(): i64 {
    var o = S { 1, 2 }; var t = (3, 4); var w: W; w.t = t;
    var f = |k| { var z = S { 1, 2 }; return z * t + k; };
    var n = (o * t == 134) + (o * gt == 134) * 2 + (g(o, t) == 134) * 4 + (fncall1(f, 1) == 135) * 8 + (o * ((t)) == 134) * 16 + (o * (3, 4) == 134) * 32 + (o * w.t == 134) * 64 + (o * ((3, 4)) == 134) * 128;
    t.0 = 5;
    return (n == 255) * 50 + (o * t == 154) * 6;
}'
opa OA+c "o - &s, a scalar, a dyn and a field of one, into a dyn" 'fn m(): i64 {
    var o = S { 1, 2 }; var s = S { 3, 4 }; var k: i64 = 6; var d: dyn Tr = &s; var p: *S = &s;
    return (o - &s == 17) * 10 + (o - k == 17) * 10 + (o - d == 17) * 10 + (o - p == 17) * 10 + (o - k + (o - d) == 34) * 10 + (o - 6 == 17) * 6;
}'
opa OA+d "chains of a struct over 8 bytes (two literals in a row are one), at 8 bytes inlined, and through a pointer" 'fn m(): i64 {
    var r = R { 20, 1, 1 }; var t = (3, 4); var q = Q { 1 }; var p: *R = &r;
    var x = r - &gs - &gs; var y = r + "abcd" + "xyz" + KS; var z = r * t * (2, 2) + "a"; var w = *p * t + "ab"; q = (q * t + "ab") * (2, 1);
    return (x.a == 14) * 10 + (y.a == 30 && y.b == 3) * 10 + (z.a == 121 && z.b == 9) * 10 + (w.a == 62 && w.b == 5) * 10 + (q.a == 19) * 16;
}'
opa OA+e "at top level, in a closure and in a generic" 'var r1 = gs + "abcd";
var r2 = gs * gt;
fn g<T>(o: T): i64 { return o + "abcd"; }
fn m(): i64 { var f = |k| { return (gs + "ab") + k; }; return r1 + (r2 == 134) * 14 + g(gs) + fncall1(f, 2); }'

# ── ME ── a `Str` among the values that a fn returns
val() {   # <id> <what> <the program below the includes>: 56
    { cat <<'P'; printf '%s\n' "$3"; } > "$T/val"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
var gt: Str = Str { "abcdef", 6 };
P
    row "$1" 56 "$2" < "$T/val"
}
val ME "(gt, 1), into a Str and a *Str, and by ret2" 'fn a(): (Str, i64) { return (gt, 1); }
fn b(): (i64, *Str) { return (1, (gt)); }
fn d(): (Str, i64) { ret2(gt, 1); }
fn m(): i64 { var x: Str = 0; var i = 0; x, i = a(); var j, y = b(); var u, l = d(); x.len = 7; return (gt.len == 7) * 40 + str_len(x) + str_len(y) + i + j + str_len(u) * 0 + l - 1; }
alloc_init();
syscall(60, m());'
val ME+b "... from an #inline fn, and as one name of two" '#inline
fn a(): (Str, i64) { return (gt, 1); }
#inline
fn b(u: Str): (i64, Str) { return (1, *u); }
fn m(): i64 { var u = str_new("abcdefgh", 8); var x, i = a(); var j, y = b(u); return str_len(x) * 6 + str_len(y) + i + j + 10; }
alloc_init();
syscall(60, m());'
val ME+a "*u of a handle, *(&gt), and a handle itself" 'fn a(u: Str): (Str, i64) { return (*u, 1); }
fn b(p: *Str): (i64, Str) { return (1, (*p)); }
fn c(): (Str, i64) { return (*(&gt), 1); }
fn d(u: Str): (Str, i64) { return (u, 1); }
fn m(): i64 { var u = str_new("abcdefgh", 8); var x, i = a(u); var j, y = b(u); var z, k = c(); var w, l = d(u); return str_len(x) * 4 + str_len(y) + str_len(z) + str_len(w) + i + j + k + l - 2; }
alloc_init();
syscall(60, m());'
val ME+c "a generic's (T, i64) at T = Str: *x, and a global" 'fn r<T>(x: *T): (T, i64) { return (*x, 1); }
fn q<T>(x: *T): (i64, T) { return (1, gt); }
fn m(): i64 { var u: Str = str_new("abcdefgh", 8); var x, i = r<Str>(u); var j, y = q<Str>(u); var z, k = r(&gt); return str_len(x) * 5 + str_len(y) + str_len(z) + i + j + k + 1; }
alloc_init();
syscall(60, m());'

# ── EL ── the first element of an array of structs, `*(&az)`
el() {   # <id> <what> <the program below the structs>: 56
    { cat <<'P'; printf '%s\n' "$3"; } > "$T/el"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
enum R: stack { OK(v); ER(e); }
struct TT { a: i64; b: i64; }
struct W { n: i64; s: TT; }
impl TT { fn sum(self, k: i64): i64 { return self.a * 10 + self.b + k; } fn rg(self, k: i64): i64 { if (k == 0) { return ER(9); } return OK(self.sum(k)); } }
fn of(t: TT): i64 { return t.a * 10 + t.b; }
var g: TT = TT { 5, 6 };
P
    row "$1" 56 "$2" < "$T/el"
}
el EL "var x: TT = *(&az);" 'fn m(): i64 { var az: TT[2]; store64(&az, 5); store64(&az + 8, 6); var x: TT = *(&az); return x.a * 10 + x.b; }
syscall(60, m());'
el EL+a "*(&az) = o; and as an argument, a field, an assignment" 'fn m(): i64 { var az: TT[2]; *(&az) = g; var w: W; w.s = *(&az); var o = TT { 1, 2 }; o = *&az; return (of(*(&az)) + of(w.s) + of(o)) / 3; }
syscall(60, m());'
el EL+b "a global array declared below the function" 'fn m(): i64 { *(&gz) = g; var x: TT = (*(&gz)); return of(x); }
var gz: TT[2];
syscall(60, m());'
el EL+c "in the declaration zone, a method on it, a generic of its own T" 'var ga: TT[2];
var x: TT = *(&ga);
fn h<T>(p: *T, q: *T): i64 { var a: T[2]; *(&a) = *p; *q = *(&a); return sizeof(T); }
fn m(): i64 { *(&ga) = g; h(&g, &x); return (*(&ga)).sum(of(x)) - of(x) + (*(&x)).a - 5; }
syscall(60, m());'
for m in ma mb; do   # two modules with an array of one name, each used above its declaration
    n=16; [ $m = ma ] || n=24
    { printf 'mod %s;\nstruct S%s { a: i64; b: i64;%s }\n' $m $n "$([ $n = 16 ] || echo ' c: i64;')"
      printf 'pub fn f%s(): i64 { *(&tab) = g%s; var x: S%s = *(&tab); var p: *S%s = &tab; return x.a * 10 + p.b; }\n' $n $n $n $n
      printf 'var g%s: S%s = S%s { %s };\nvar tab: S%s[2];\n' $n $n $n "$([ $n = 16 ] && echo '1, 2' || echo '4, 4, 9')" $n; } > "$T/$m.cyr"
done
export CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
for o in "ma mb" "mb ma"; do
    { for m in $o; do printf 'include "%s/%s.cyr"\n' "$T" $m; done
      printf 'use ma.f16;\nuse mb.f24;\nsyscall(60, f16() + f24());\n'; } > "$T/mods"
    row EL+m 56 "an array of the same name in two modules, $o" < "$T/mods"
done
{ sed '$d' "$T/mods"; cat <<'P'; } > "$T/mods2"
fn wd<T>(p: *T): i64 { return sizeof(T); }
fn m(): i64 { f16(); f24(); var x: S16 = *(&ma_tab); var p: *S24 = &mb_tab; return x.a + x.b + p.b + wd(&ma_tab) + wd(&mb_tab) + 9; }
syscall(60, m());
P
row EL+n 56 "each of them by the name another file writes, &ma_tab" < "$T/mods2"
unset CYRIUS_ALLOW_ABSOLUTE_INCLUDES
el EL+d "a forwarder of a pair below its caller" 'var ga: TT[2];
fn q() { var v = f()?; return OK(v); }
fn f() { return (*(&ga)).rg(3); }
fn m(): i64 { *(&ga) = g; var t, v = q(); return t * 100 + v - 3; }
syscall(60, m());'
el EL+e "captured by a closure in a method, whose result is a pair" 'impl W { fn t(self: *W): i64 { var az: TT[2]; *(&az) = self.s; var f = |k| { return (*(&az)).rg(k); }; var t, v = fncall1(f, 1); return t * 100 + v - 1; } }
fn m(): i64 { var w: W; w.s = g; return w.t(); }
syscall(60, m());'
el EL+f "in an #inline body, read again in its caller, beside a global of the name" 'var az: i64[4];
#inline
fn il(p: *TT): i64 { var az: TT[2]; *(&az) = *p; var x: TT = *(&az); var o = TT { 1, 2 }; o = &az; return of(x) + o.b - 6; }
fn m(): i64 { return il(&g); }
syscall(60, m());'

# ── AP ── the first element of an array of pointers, `*(&pa)`
ap() {   # <id> <exit status> <what> <the program below g>
    { printf '%s\n' 'struct S { a: i64; b: i64; }' 'var g: S = S { 5, 6 };'; printf '%s\n' "$4"; } > "$T/ap"
    row "$1" "$2" "$3" < "$T/ap"
}
ap AP 56 "var o: S = **(&pa); the filed program A" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); store64(&pa + 8, &g); var o: S = **(&pa); return o.a * 10 + o.b; }
syscall(60, m());'
ap AP+b 162 "wpp(&pa) and wpp(&p); the filed program B" 'fn wpp<T>(p: **T): i64 { return sizeof(T); }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var p: *S = &g; return wpp(&pa) * 10 + wpp(&p) / 8; }
syscall(60, m());'
ap AP+c 6 "(*(&pa)).b; the filed program C" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); return (*(&pa)).b; }
syscall(60, m());'
ap AP+d 65 "var p: *S = *(&pa); the filed program D" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var p: *S = *(&pa); return p.b * 10 + (*p).a; }
syscall(60, m());'
TWA='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct S { a: i64; b: i64; }
struct W { n: i64; s: S; p: *S; }
impl S { fn sum(self): i64 { return self.a * 10 + self.b; } }
fn S_add(x: S, y: S): S { var r = S { x.a + y.a, x.b + y.b }; return r; }
var g: S = S { 5, 6 };
var h: S = S { 7, 8 };
fn of(t: S): i64 { return t.a * 10 + t.b; }
fn at(p: *S): i64 { return p.a * 10 + p.b; }
fn sz<T>(x: T): i64 { return sizeof(T); }
fn w1<T>(p: *T): i64 { return sizeof(T); }
fn w2<T>(p: **T): i64 { return sizeof(T); }
fn to<T>(p: **T): *T { return *p; }'
USE='var o: S = **(&X); var k = S { 1, 2 }; k = *(&X); var j = S { 1, 2 }; j = **&X; var w: W; w.s = **(&X); w.p = *(&X); var i = if (o.a) { *(&X) } else { &h };
    var u: S = *(*(&X) + 0); var v = **(&X) + h; var c = if (of(o) + of(k) + of(j) + of(w.s) + of(u) == 280 && i == &g && w.p == &g && of(v) == 134) { 1 } else { 0 };
    if ((*(&X)).sum() + (**(&X)).sum() + of(**(&X)) + of(*(&X)) + at(*(&X)) + at(to(&X)) == 336) { c += 2; }
    if (sz(**(&X)) + w1(*(&X)) + w2(&X) + (*(&X) + 1 - *(&X)) * 16 + load64(&X) - &g == 64) { c += 4; }'
both() {   # <id> <what> <the program below $TWA, @ the declaration of X (@T: of a *T), USE its uses, INIT its first store>: the same of a pointer and of an array: 77
    for x in ' = 0' '[2]'; do
        { printf '%s\n' "$TWA"; printf '%s\n' "$3" | awk -v u="$USE" -v x="$x" '{ gsub(/USE/, "\001"); gsub(/INIT/, "store64(\\&X, \\&g);"); gsub(/@T/, "var X: *T" x ";"); gsub(/@/, "var X: *S" x ";");
            while ((k = index($0, "\001")) > 0) { $0 = substr($0, 1, k - 1) u substr($0, k + 1) } print }'; } > "$T/both"
        row "$1" 77 "$2, var X: *S$x" < "$T/both"
    done
}
both AP+e "a local" 'fn m(): i64 { @ INIT USE return c * 11; }
syscall(60, m());'
both AP+f "a global, and one below the function" 'fn m(): i64 { INIT USE return c * 11; }
@
syscall(60, m());'
both AP+g "captured by a closure" 'fn m(): i64 { @ INIT var f = |z| { USE return c * z; }; return fncall1(f, 11); }
syscall(60, m());'
both AP+h "a module's" 'mod mm;
@
fn m(): i64 { INIT USE return c * 11; }
syscall(60, m());'
both AP+i "in a method and in a generic" 'impl W { fn t(self): i64 { @ INIT USE return c; } }
fn k<Q>(q: Q): i64 { @ INIT USE return c; }
fn m(): i64 { var w: W; return w.t() * 10 + k(1); }
syscall(60, m());'
both AP+j "stored through: **(&X) = h; *(&X) = &h; *(&X) += 1;" 'fn m(): i64 { @ INIT var o = S { 1, 2 }; **(&X) = o; if (of(g) != 12) { return 1; } **(&X) = h; if (of(g) != 78) { return 2; } *(&X) = &h; h.b = 7;
    if (at(*(&X)) != 77) { return 3; } *(&X) += 1; if (load64(&X) != &h + 16) { return 4; } *(&X) -= 1; return (*(&X)).a * 10 + h.b; }
syscall(60, m());'
both AP+k "in the declaration zone, and at top level" '@
var z0 = first();
var x: S = **(&X);
var p: *S = *(&X);
var y = (*(&X)).b;
var n = w2(&X);
fn first(): i64 { INIT return 1; }
x = *(&X);
syscall(60, of(x) + p.b + y + n - 7);'
both AP+l "a generic's own T" 'fn k<T>(q: *T): i64 { @T store64(&X, q); var o: T = **(&X); **(&X) = o; return w2(&X) + (*(&X) + 1 - *(&X)) + w1(*(&X)); }
var i: i32 = 7;
fn m(): i64 { return k(&g) + k(&i) + of(g) - 21; }
syscall(60, m());'
ap AP+m 84 "arrays of *i32, *u8, *f64 and **S" 'var i: i32 = 0 - 7;
var i2: i32 = 9;
var b: u8 = 200;
var f: f64 = 2.5;
var gp: *S = &g;
fn wpp<T>(p: **T): i64 { return sizeof(T); }
fn w3<T>(p: ***T): i64 { return sizeof(T); }
fn m(): i64 {
    var pi: *i32[2]; var pb: *u8[2]; var pf: *f64[2]; var pp: **S[2];
    store64(&pi, &i); store64(&pb, &b); store64(&pf, &f); store64(&pp, &gp);
    var r = **(&pi) + 7;
    var d = **(&pf);
    r += (**(&pb) == 200) + f64_to(d * 2.0) + wpp(&pi) + w3(&pp) + wpp(&pp);
    **(&pi) = 5; **(&pb) += 60; **(&pf) = 3.5;
    r += (i == 5) + (i2 == 9) + b + f64_to(f * 2.0) + (***(&pp)).b * 5 + (**(&pp)).b;
    *(&pi) += 1;
    return r + (load64(&pi) - &i == 4);
}
syscall(60, m());'
# ── AN ── the name of an array of pointers, `*pa`
ap AN 56 "var o: S = *pa;" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); store64(&pa + 8, &g); var o: S = *pa; return o.a * 10 + o.b; }
syscall(60, m());'
ap AN+b 6 "(*pa).b" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); return (*pa).b; }
syscall(60, m());'
USE='var o: S = *X; var k = S { 1, 2 }; k = *X; var j = S { 1, 2 }; j = *(X); var w: W; w.s = *X; var v = *X + h; var u = h + (*X); var c = 0;
    if (of(o) + of(k) + of(j) + of(w.s) == 224 && of(v) == 134 && of(u) == 134) { c = 1; }
    if ((*X).sum() + of(*X) + (*X).b + callptr(&of, *X) == 174) { c += 2; }
    if (sz(*X) + load64(&X) - &g == 16) { c += 4; }'
both AN+e "a local" 'fn m(): i64 { @ INIT USE return c * 11; }
syscall(60, m());'
both AN+f "a global, and one below the function" 'fn m(): i64 { INIT USE return c * 11; }
@
syscall(60, m());'
both AN+g "captured by a closure" 'fn m(): i64 { @ INIT var f = |z| { USE return c * z; }; return fncall1(f, 11); }
syscall(60, m());'
both AN+h "a module's" 'mod mm;
@
fn m(): i64 { INIT USE return c * 11; }
syscall(60, m());'
both AN+i "in a method, in a generic and in an #inline body" 'impl W { fn t(self): i64 { @ INIT USE return c; } }
fn k<Q>(q: Q): i64 { @ INIT USE return c; }
#inline
fn il(): i64 { @ INIT return (*X).b + of(*X); }
fn m(): i64 { var w: W; return w.t() * 10 + k(1) + il() - 62; }
syscall(60, m());'
both AN+j "stored through: *X = o; *X = h; *X = *(&o);" 'fn m(): i64 { @ INIT var o = S { 1, 2 }; *X = o; if (of(g) != 12) { return 1; } *X = h; if (of(g) != 78) { return 2; }
    *X = *(&o); g.b += 5; return (*X).a * 70 + (*X).b; }
syscall(60, m());'
both AN+k "in the declaration zone, and at top level" '@
var z0 = first();
var x: S = *X;
var y = (*X).b;
var n = (*X).sum();
fn first(): i64 { INIT return 1; }
x = *X;
var q: S = *X;
syscall(60, of(x) + y + n + of(q) - 97);'
both AN+l "a generic's own T" 'fn k<T>(q: *T): i64 { @T store64(&X, q); var o: T = *X; *X = o; return sz(*X) + sz(o); }
fn r<T>(q: *T): T { @T store64(&X, q); return *X; }
var i: i32 = 7;
fn m(): i64 { var t: S = r(&g); return k(&g) + of(t) + r(&i) + of(g) - 74; }
syscall(60, m());'
ap AN+m 92 "arrays of *i32, *u8, *f64, **S and *Str; pa + 8" 'include "lib/str.cyr"
var i: i32 = 0 - 7;
var i2: i32 = 9;
var b: u8 = 200;
var f: f64 = 2.5;
var gp: *S = &g;
var h: S = S { 7, 8 };
var st: Str = Str { "abc", 3 };
fn of(t: S): i64 { return t.a * 10 + t.b; }
fn m(): i64 {
    var pi: *i32[2]; var pb: *u8[2]; var pf: *f64[2]; var pp: **S[2]; var ps: *Str[2];
    store64(&pi, &i); store64(&pb, &b); store64(&pf, &f); store64(&pp, &gp); store64(&ps, &st);
    var r = (*pi == 0 - 7) - 1;
    var d = *pf;
    var o: S = **pp;
    var u: Str = *ps;
    r += (*pb == 200) + f64_to(d * 2.0) + of(o) + (*pp).b + str_len(*ps) + u.len;
    *pi = 5; *pb += 60; *pf = 3.5; *pp = &h;
    d = *pf;
    r += (i == 5) + (i2 == 9) + (b == 4) + f64_to(d * 2.0) + gp.b - 1;
    return r + (pi + 4 == &i + 4);
}
syscall(60, m());'
ap AN+v 23 "arrays of *f64v2" 'include "lib/simd.cyr"
fn lanes(v: f64v2): i64 { return f64_to(f64_add(f64_mul(f64v2_lo(v), 10.0), f64v2_hi(v))); }
fn rv(p: *f64v2): f64v2 { var pv: *f64v2[2]; store64(&pv, p); return *pv; }
fn m(): i64 { var w: f64v2 = f64v2_make(2.0, 3.0); var pv: *f64v2[2]; store64(&pv, &w); var v: f64v2 = *pv; var x = *pv; v = *pv; return (lanes(v) + lanes(*pv) + lanes(x) + lanes(rv(&w))) / 4; }
syscall(60, m());'
for x in 'AF|(*pa)' 'AF|(**ppa)' 'AF|idv(*pa)' 'AF|idp(*ppa)' 'AF|gpp(&pa)' 'AF|(*(&pa))' 'AF|(**(&pa) )' 'AF|(*(&pa) + 0)' 'AF|gvv(&pa)' 'AF|idp(*(&pa))' 'AF|idv(**(&pa))' 'AF|g3(&ppa)' 'AF|gpp(*(&ppa))'; do
    cat > "$T/af" <<P
enum R: stack { OK(v); ER(e); }
struct S { a: i64; b: i64; }
struct O { k: i64; }
impl S { fn rg(self, x: i64): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
impl O { fn rg(self, x: i64): i64 { return x; } }
fn gpp<T>(p: **T): *T { return *p; }
fn gvv<T>(p: **T): T { return **p; }
fn g3<T>(p: ***T): *T { return **p; }
fn idp<T>(p: *T): *T { return p; }
fn idv<T>(x: T): T { return x; }
var g: S = S { 1, 2 };
var gp: *S = &g;
fn q() { var v = f()?; return OK(v); }
fn f() { return ${x#*|}.rg(3); }
fn m(): i64 { store64(&pa, &g); store64(&ppa, &gp); var t, v = q(); return t * 100 + v; }
var pa: *S[2];
var ppa: **S[2];
syscall(60, m());
P
    row "${x%%|*}" 4 "return ${x#*|}.rg(3); below its caller" < "$T/af"
done

# ── PN ── the name of an array of pointers where its first element, a *S, is taken (6.8.9; the user's D109: the name IS that element)
ap PN 3 "w.s = pa; and o = pa; copy: 0 before, the second with a warning" 'struct W { s: S; n: i64; }
fn f(): i64 { var pa: *S[2]; store64(&pa, &g); var w = W { 1, 2, 3 }; w.s = pa; return w.s.a * 10 + w.s.b; }
fn h(): i64 { var pa: *S[2]; store64(&pa, &g); var o = S { 1, 2 }; o = pa; return o.a * 10 + o.b; }
syscall(60, (f() == 56) + (h() == 56) * 2);'
ap PN+a 80 "... a global, *q, *(&o), (pa), a for step, a by-value parameter, captured, returned, at top level, of Str; h = pa rebinds" 'include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
var G: S = S { 1, 2 };
var A: *S[2];
fn of(s: S): i64 { return (s.a * 10 + s.b == 56) * 10; }
fn r(): S { var pa: *S[2]; store64(&pa, &g); return pa; }
fn bv(o: S): i64 { var pa: *S[2]; store64(&pa, &g); o = pa; return of(o); }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var o = S { 1, 2 }; var q: *S = &o; var n = 0;
    G = pa; n += of(G);
    *q = (pa); n += of(o); o.a = 0;
    *(&o) = pa; n += of(o) - 10; o.a = 0;
    for (var i = 0; i < 1; o = pa) { i += 1; } n += of(o);
    var f = |z| { var l = S { 1, 2 }; l = pa; return of(l); };
    var t = Str { "", 0 }; var u = Str { "abcdefghij", 10 }; var ps: *Str[2]; store64(&ps, &u); t = ps;
    var h: S = &o; h = pa;
    return n + fncall1(f, 0) + bv(o) + of(r()) + t.len + (h == &g) * 10; }
store64(&A, &g);
var x: S = S { 1, 2 };
alloc_init();
x = A;
syscall(60, m() + of(x) - 10);'
row PN+b 25 "... a struct of 8 bytes by value, in a call, an operator and through &f: the address before" <<'P'
include "lib/fnptr.cyr"
struct S { a: i64; }
var g: S = S { 5 };
fn S_add(x: S, y: S): i64 { return x.a * 10 + y.a; }
fn t1(x: S): i64 { return x.a; }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var o = S { 1 }; return t1(pa) + (o + pa) + callptr(&t1, pa); }
syscall(60, m());
P
ap PN+c 91 "control: var h: S = pa; is a second name of the struct, as = &x; is; pa + 8 is 8 bytes further" 'fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var h: S = pa; h.a = 9; return g.a * 10 + (pa + 8 == &g + 8); }
syscall(60, m());'
# ── GN ── ... and a generic's T from it, as from a `p: *S` (6.8.9; D109 again)
ap GN 24 "hs(pa) is sizeof(S), as hs(p): 8 before; *i32[2]" 'fn hs<T>(x: *T): i64 { return sizeof(T); }
var i: i32 = 7;
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var p: *S = &g; var pi: *i32[2]; store64(&pi, &i); return (hs(pa) == hs(p)) * 4 + hs(pa) + hs(pi); }
syscall(60, m());'
ap GN+a 56 "var o: S = hh(pa); SIGSEGV before" 'fn hh<T>(x: *T): T { return *x; }
fn m(): i64 { var pa: *S[2]; store64(&pa, &g); var o: S = hh(pa); return o.a * 10 + o.b; }
syscall(60, m());'
ap GN+b 99 "... a **T, a Bx<T>, a *Bx<T>, a method's list, a captured one, a generic's own, and a forwarder below its caller" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
enum R: stack { OK(v); ER(e); }
struct Bx<T> { v: T; n: i64; }
struct O { k: i64; }
impl O { fn id<T>(self, p: *T): *T { return p; } }
impl S { fn rg(self, x: i64): i64 { if (x == 0) { return ER(9); } return OK(x + self.a); } }
var b: Bx<S> = Bx<S> { 5, 6, 8 };
var gp: *S = &g;
var GB: *Bx<S>[2];
fn hs<T>(x: *T): i64 { return sizeof(T); }
fn pp<T>(x: **T): i64 { return sizeof(T); }
fn bp<T>(x: *Bx<T>): i64 { return sizeof(T); }
fn bv<T>(x: Bx<T>): i64 { return sizeof(T); }
fn vb<T>(x: *Bx<T>): T { return x.v; }
fn k<Q>(q: *Q): i64 { var a: *Q[2]; store64(&a, q); return hs(a); }
fn q() { var v = f()?; return OK(v); }
fn f() { return vb(GB).rg(3); }
fn m(): i64 { var pa: *S[2]; var pb: *Bx<S>[2]; var pq: **S[2]; var o = O { 1 }; store64(&pa, &g); store64(&pb, &b); store64(&pq, &gp); store64(&GB, &b);
    var c = |z| hs(pa); var t, v = q();
    return pp(pq) + bp(pb) + bv(pb) + fncall1(c, 0) + k(&g) + o.id(pa).b + v + t * 100 + 5; }
alloc_init();
syscall(60, m());'

ap GN+c 75 "... the scalar it points at: an i32 is read at 4 bytes, an f64 and an f32 added as floats; x: T is the word, a number, as with p" 'include "lib/syscalls.cyr"
var i: i32 = 0 - 7;
var f: f64 = 1.5;
var h: f32 = 2.5;
fn rd<T>(x: *T): T { return *x; }
fn tw<T>(x: *T): T { var v: T = *x; return v + v; }
fn sz<T>(x: T): i64 { return sizeof(T); }
fn m(): i64 { var j: i32 = 9; var pi: *i32[2]; var pf: *f64[2]; var ph: *f32[2]; var pa: *S[2]; store64(&pi, &i); store64(&pf, &f); store64(&ph, &h); store64(&pa, &g);
    return rd(pi) * 10 + 70 + f64_to(tw(pf) * 10.0) + f64_to(f32_to(tw(ph)) * 7.0) + sz(pa) + 2; }
syscall(60, m());'
# ── N ── the compiler's own work: $CC alone, for the readers are the front end's. The enum is there for the pass over the tokens, which reads
# no call since 6.8.8 in a program without a `: stack` constructor.
NMAX=180000000   # 300 million until 6.8.8: the compiler is an optimized build since
nest() {   # <file> <how many> <one call, @ its argument> <the innermost argument> <the line, @ the calls>
    e=$4
    i=0
    while [ "$i" -lt "$2" ]; do e=$(printf '%s' "$3" | sed "s|@|$e|"); i=$((i + 1)); done
    cat > "$1" <<P
enum En: stack { Ye(v); No(e); }
struct S { a: i64; b: i64; }
struct Pr<T, U> { a: T; b: U; }
impl S { fn h<T>(self, p: *T): *T { return p; } fn q<T, U>(self, p: *Pr<T, U>): *Pr<T, U> { return p; } }
fn q<T, U>(p: *Pr<T, U>): *Pr<T, U> { return p; }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn both<T, U>(p: *Pr<T, U>): i64 { return sizeof(T) * 10 + sizeof(U); }
fn m(): i64 { var o = S { 1, 2 }; var p: *S = &o; var g: Pr<i32, i64>; g.a = 1; g.b = 7; var pg: *Pr<i32, i64> = &g; $(printf '%s' "$5" | sed "s|@|$e|") }
syscall(60, m());
P
}
counts=1
perf stat -x, -e instructions:u true > /dev/null 2> "$T/perf" || counts=0
grep -q '^[0-9][0-9]*,' "$T/perf" || counts=0
[ "$counts" = 1 ] || echo "  (N1: \`perf\` counts no instructions on this box; N2 measures the same compiles in seconds)"
work() {   # <what> <exit status> <one call> <the innermost argument> <the line>
    if [ "$counts" = 1 ]; then
        nest "$T/n.cyr" 16 "$3" "$4" "$5"
        rc=0
        perf stat -x, -e instructions:u -o "$T/perf" timeout 120 "$CC" < "$T/n.cyr" > "$T/n" 2> "$T/err" || rc=$?
        n=$(sed -n 's/^\([0-9][0-9]*\),.*instructions.*/\1/p' "$T/perf" | head -1)
        x=0
        if [ "$rc" = 0 ]; then chmod +x "$T/n"; timeout 60 "$T/n" || x=$?; fi
        if [ "$rc" = 0 ] && [ "$x" = "$2" ] && [ "${n:-$NMAX}" -lt "$NMAX" ]; then ok "N1: sixteen $1: ${n} instructions"
        else bad "N1: sixteen $1: rc $rc, exit $x (want $2), ${n:-no count of} instructions (at most $NMAX): $(grep -a '^error' "$T/err" | head -1 | cut -c1-120)"; fi
    fi
    nest "$T/n.cyr" 20 "$3" "$4" "$5"
    rc=0
    (ulimit -t 5; timeout 300 "$CC" < "$T/n.cyr" > "$T/n" 2> "$T/err") || rc=$?
    if [ "$rc" = 0 ]; then ok "N2: twenty $1: inside five seconds of processor time"
    else bad "N2: twenty $1: rc $rc, not compiled in five seconds of processor time: $(grep -a '^error' "$T/err" | head -1 | cut -c1-120)"; fi
}
work "o.q(o.q(..)), a method with two type parameters" 7 "o.q(@)" "pg" "var x: *Pr<i32, i64> = @; return x.b;"
work "q(q(..)), a fn with two" 7 "q(@)" "pg" "return q(@).b;"
work "o.q(o.q(..)), the argument of a generic" 48 "o.q(@)" "pg" "return both(@);"
work "o.h(o.h(p + 1) + 1), a step on each" 16 "o.h(@ + 1)" "p" "return width(@);"

uses() {   # <how many functions>
    cat <<'P'
struct S { a: i64; b: i64; }
fn width<T>(p: *T): i64 { return sizeof(T); }
fn tk(p: *S): i64 { return 1; }
var gb[4];
var gi: i32[4];
P
    i=0
    while [ "$i" -lt "$1" ]; do
        echo "fn f$i(): i64 { var h: S = &gb; h = &gb; return *(&gb) + *(&gi) + width(&gb) + tk(&gb) + h.a; }"
        i=$((i + 1))
    done
    echo 'syscall(60, f1());'
}
if [ "$counts" = 1 ]; then
    uses 500 > "$T/n.cyr"
    rc=0
    perf stat -x, -e instructions:u -o "$T/perf" timeout 120 "$CC" < "$T/n.cyr" > "$T/n" 2> "$T/err" || rc=$?
    n=$(sed -n 's/^\([0-9][0-9]*\),.*instructions.*/\1/p' "$T/perf" | head -1)
    x=0
    if [ "$rc" = 0 ]; then chmod +x "$T/n"; timeout 60 "$T/n" || x=$?; fi
    if [ "$rc" = 0 ] && [ "$x" = 9 ] && [ "${n:-$NMAX}" -lt "$NMAX" ]; then ok "N3: 500 functions that take a byte array's address: ${n} instructions"
    else bad "N3: 500 functions that take a byte array's address: rc $rc, exit $x (want 9), ${n:-no count of} instructions (at most $NMAX)"; fi
fi
uses 2000 > "$T/n.cyr"
rc=0
(ulimit -t 5; timeout 300 "$CC" < "$T/n.cyr" > "$T/n" 2> "$T/err") || rc=$?
if [ "$rc" = 0 ]; then ok "N4: 2,000 of them: inside five seconds of processor time"
else bad "N4: 2,000 of them: rc $rc, not compiled in five seconds of processor time"; fi

echo
floor=1137   # 161 programs on 7 targets, 5 compiles in seconds
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$GATE_ROWS" -lt "$floor" ]; then echo "FAIL: $G — $GATE_ROWS rows, fewer than $floor"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a value is typed the same however it is written"
