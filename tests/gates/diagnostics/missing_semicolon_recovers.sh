#!/bin/sh
# tests/gates/diagnostics/missing_semicolon_recovers.sh — 6.7.17
#
# A STATEMENT MISSING ITS `;` IS ONE ERROR, AND WHAT FOLLOWS IS PARSED: the next fn is not "inside" the last, the next
# statement's own error is reported, and the declaration zone's entry ends where its `;` is missing.
#
# THE DEFECT (measured 6.7.16, x86_64; the frontend, every target). After "expected ';'" the parser consumed the token
# in the `;`'s place: a fn's closing `}` (`return 1 }` — the next fn "defined inside" it, "expected '}', got end of
# file"), or the next statement's keyword (`var a = 1` then `var b = zz;` — `b`'s statement parsed from its second
# token, `zz` never reported). A statement that stepped a stray `{` left its `}` to be taken as the block's end
# ("unexpected ';'", "return outside a fn body"). In the declaration zone pass 1 / pass 2 stepped a `;`-less
# `var g = 1` to the next `;` at depth 0, swallowing the declarations after it and their errors.
# (issues/archived/2026-10-21-statement-missing-semicolon-loses-what-follows.md)
#
# THE FIX. Every statement-terminator site — the 46 literal `;` sites in six frontend files and the 25 `term` sites
# the assignments share with the classic-for step — steps only a token that is not a recovery point (`_expect_step`,
# src/common/util.cyr: a `}`, EOF, a `;` or a statement keyword stays for the block loop / the statement resync).
# `_stmt_resync` (src/frontend/parse/pair_check.cyr) first steps through the `}` of each `{` the statement opened and left
# unclosed (`_resync_close`) — unless the statement ended at its own `;`. A zone `var` entry and a const end at a
# declaration keyword beginning a later line (`_gv_entry_cut`, src/frontend/parse/decl/gvar.cyr). The classic-for header
# (`_for_semis` / `_for_empty`), a dyn source's extent (`_dyn_ext`), a destructure's call check (`_dt_rhs_end`), a
# whole call's end (`_call_ends_at`) and an `asm { }` body (`_asm_bad`) read a missing `;` / `}` as that, once.
# The `undefined variable` rows pin the name's own column (6.7.17, the user's D34; re-derived from the compiler — they
# pinned the `;` after the name before it).
#
#   S2  the filing's s2 verbatim (`var a = 1` then `var b = zz;`): the `;`, then `zz`
#   V   a `var` statement's `;` (PARSE_VAR): V1-V4 before an if / while / for / return, V5 before a closure, V6
#       before the fn's `}` (the next fn not "inside" it)
#   P   a statement's `;` (src/frontend/parse/stmt.cyr): P1 an assignment before the fn's `}`, P2 / P3 break / continue
#       before the loop's `}`, P4 a method call and P5 an explicit generic call before a `return`
#   S1  the filing's s1 verbatim (`return 1 }`): one error, the next fn not "inside" it
#   R   a `return`'s `;` (src/frontend/parse/fn/ret.cyr): R1 `return 1 }` in a nested block, R2 `return a` before a `var`,
#       R3 a call's return before the fn's `}`
#   F   a C-style `for` header missing one of its two `;`: F1 the condition's, F2 the init's, F3 an assignment
#       init's, F4 both, F5 a header ending at the condition, F6 a compound step — the one `;` error, then the body's;
#       F7-F11 an empty clause (`for (;;)`, `for (; c;)`, an empty condition / step / init — the guide's refusal) is
#       one error, named, at the clause (`_for_empty`)
#   D   a `dyn` initializer's `;`: D1 before a `return` (its source ran on to the next `;`: "cannot form dyn Show
#       from this expression"), D2 before the fn's `}`; D3 / D4 a dyn assignment `o = &p` before the `}` / a `return`;
#       D5 the control: an `if` / `match` expression AS the source is its own refusal, once (the keyword stop at the
#       source's first token added "expected ';', got if" and parsed the expression as statements, to "expected '}',
#       got end of file" — the review, RED on l6717-integ 3011c4b59)
#   E   a subscript store's `;` (`a[0] = 1`): E1 before the fn's `}`, E2 before a `return`
#   T   an assignment's terminator (the `term` sites the statement and the classic-for step share): T1 `*q = 5`
#       before the fn's `}`, T2 a struct copy `*q = o` before a `return`, T3 / T4 a field store before the `}` / a
#       `return`, T5 a call's field `gp().n = 5` before the `}`
#   M   a destructure's call missing its `;`: M1 `x, y = two(3)` before the `}`, M2 `var a, b = two(3)` before a
#       `return` — "expected ';'", not "needs a call on the right-hand side"; M3 the control `two(3) + 1` keeps it
#       6.7.19 (polish): a tuple capture's — M4 `var t: (i64, i64) = two(3)` before a `return`, M5 `t = two(3)` before
#       the `}`, M6 the zone's before a `var` — was "cannot initialize / assign a value that is not a tuple" first; a
#       wrapped call's — M7 `var a, b = (two(3))`, M8 a capture's, M9 `x, y = (two(3))` — was that, or "needs a call
#       on the right-hand side" in the `;`'s place (`_tup_cap_end`, `_dt_wrap_k` reading `_dt_rhs_end`)
#   G   a whole call missing its `;` still types what it initialises / returns: G1 `var r = mk()` then
#       `return r.pick(1);` ("no struct type in scope for 'r'" after the `;`), G2 the same through a generic call
#       (met by a `;`-deletion sweep of tests/tcyr/crossos/generic_method_struct_arg.tcyr), G3 `return mk() }` in a
#       struct-returning fn ("return must be a bare local identifier, or a call ..")
#   S3  the filing's s3 verbatim (`var g = 1` then two fns in the declaration zone): the `;`, `zz1` and `zz2` IN SOURCE
#       ORDER — the replay's `;` printed after pass 2's fn bodies until 6.7.17 (ZR1) held the parse's diagnostics and
#       printed them sorted (util.cyr `_eb_end`); S3 and Z1-Z7 compared the lines as a set until then
#   Z   the zone: `var g = 1` before a struct (Z1), a `var h = zz;` (Z2: h its own entry), a const (Z3), an #assert
#       (Z4), a closure entry before a fn (Z5), an enum and impl (Z6), a destructure (Z7); ZA valid multi-line
#       entries (a closure body, a `*fn` type, continued initializers) compile and run unchanged
#   ZB  6.7.19: a fn attribute inside a zone initializer ends the entry only when a declaration follows it
#       (`_gv_attr_heads`, src/frontend/parse/decl/gvar.cyr): ZB1 `var s = 1 +` / `#inline` / `2;` is one error and
#       the fn after it is parsed (it was cut at `#inline` and `2;` read as the first statement: "unexpected number
#       2"), ZB2 the strcat review's string-pieces repro, ZB3 a const, ZB4 a run of attributes, ZB7 a
#       `#deprecated(..)`; ZB5 / ZB6 the controls — an attribute, or a run of them, heading a fn still ends a
#       `;`-less entry
#   C   a const missing its `;`: C1 a top-level `const C = 1` before two fns, C2 a refused `N = 2` (N a const)
#       before a `var` — the declaration after it is parsed, its error reported
#   A   an `asm { }` body missing its `}`: A1 before the next `asm`, A2 before a `return`, A3 at the end of file —
#       "expected '}'" once, and what follows parsed
#   B   brace accounting: B1 `a = 2 { 3 };` then a later fn's error, B2 the same inside an `if` block; B3 a stray `{`
#       with no `}` of its own (`a = g(1, {` then a `return`): the fn's `}` is not taken as its close (it was, and
#       the next fn was "defined inside" this one — the review, RED on l6717-integ 3011c4b59); B4 the control, a
#       stray block over three lines ending `};` is still the statement's
#   K   the S22 control (struct_literal_type_refused.sh): `var P = 3; P { 5 };` keeps its one line, and a later
#       statement's error after it is reported; K3 an unclosed literal ending at its `;` (CT4) — the `}` after it is
#       the fn's
#
#   U   6.8.2: a zone entry's own `{` with no `}` before its `;` - a struct literal's (U1), one above its struct (U2: the
#       missing `}` itself was not reported), named (U3), generic (U4), in parentheses (U5: "a struct literal is an
#       initializer", then the end of the file), with a closure among its elements (U6), an array's list (U7: its last
#       element "must be constants" besides; U8 after the first statement); U9 no `;` either, a declaration below; the
#       struct below was "not inside a block" and later errors were lost. U10 a wrapped one in a fn and U13 one in a
#       block of a fn (the struct below the fn was "not inside a fn body"); U14 after the first statement; U11 a `)` too many
#       after a wrapped literal; U12 the control, valid initializers over several lines
#       ... and every walk leaves a literal with no `}` in one place (`_br_left`, src/frontend/parse/pair_scan.cyr): U15 - U20 a
#       const, a method, a trait and an impl below one; U23 U24 one in a literal and in an assignment, refused there besides
#       U21 U22 one in a closure initializer (every later error was lost), U25 in a const; U35 the next declaration on its line
#       U26 - U28, U34, U38 - U47 what a walk of one body or of the program took from below it: a generic no i64 instance
#       compiles, a pair fn, a `mod` file, a late impl's method, a generic's variables, a closure's fn, an `await`
#       U29 the named form in a fn, U30 two in a row, U36 U37 in parentheses and at the file's end; U48 a return below it; U33
#       the resync's control
#       U31 U32 U49 U50 a list with a declaration below it, and that one's own error
#       U52 - U54, U56, U57 an if-expression's branch with no `}` ends the same way; U55 U58 the controls
#       U59 - U62 an open `{` in a generic nothing calls is refused, though the reading of its body says nothing of it (U59
#       U61 since 6.8.4 in a plain fn's words)
#   I   6.8.2: the resync stops at an `impl`, a `trait` and a `union`: it ran on to the `for` of `impl T for R {` and read a
#       loop; I4 I5 the controls; I7 I8 the same past a loop's header and after a line with no `;` (6.8.4: Q ends the others)
#       C3 C4 (6.8.2): a const's open `(` ran on past every error below
#   N   6.8.2: an open `(` leaves the statement's `;` and an if's `{`: in another `(` (N1, N2)
#       N3 - N6 a tuple's (N4: the compiler never ended); N7 U51 a `,` below is no tuple's
#   Q   6.8.4: a statement refused inside itself ends at its own `;` (`_ended_at_semi`, src/frontend/parse/pair_check.cyr): the
#       resync ran on through the next statement, whose error was lost (Q2 Q3 Q5), or into a block, whose `}` ended the fn
#       (Q1 Q4); Q6 Q7 the controls, a `;` typed for a `,` or an operand; Q8 a `;` before a `match`'s `{` (`_blk_skip_body`)
#   H   6.8.4: a `match` arm with no `{` (H1 H2 H5), no `=>` (H3 H4) or no body (H6) is refused once and the next arm is read
#       (`_arm_open`, src/frontend/parse/switch.cyr): the arms below were its statements, the rest of the fn its arms
#       H7 - H11 an arm whose `=>` is misspelt has its `{` all the same (`_arm_brace`): `_ -> {`, `1: {`, `2 => => {`, a word of
#       another language (`default: {`, `else {`, `case 1: {`), a guard (`_ if (q) -> {`); H12 a one-statement arm refused
#       inside itself, a number's arm after it (`_ended_at_semi`)
#       H13 - H17 a match, or its last arm, with no `}` ends where a statement stands (`_arm_none`): each statement below was an
#       arm with an error; H18 the control, arms with values in a program with a `{` left open elsewhere
#   J   6.8.4: a head with no body before its block's `}` leaves that brace (`_blk_body`, src/frontend/parse/ctrl.cyr): the
#       file ran out of them ("expected '}', got end of file")
#   W   6.8.4: a refused const expression is stepped whole, an `if` value's braces with it (`_ce_past`,
#       src/frontend/parse/fn/const_eval.cyr): a local const (W1), an array's size (W2), an `#assert` (W3), a stack array's (W4);
#       W5 the control, one that ends nowhere its context does. The branch's `}` ended the fn. W6 W7 an array's list: a `;` in
#       the braces of an `if` value ends no list (`_gai_skip`, src/frontend/parse/decl/static_init.cyr)
#   X   6.8.4: a head refused mid-way ends where it is written to: an if value's (X1: *unexpected else*, and nothing below was
#       read), a `for`'s condition and step (X2: the block after it ended the fn); X3 a `match` or a `switch` written as a value
#       is stepped whole (`_pf_blk_past`, src/frontend/parse/expr/factor.cyr), X4 the control, one that is the next statement;
#       X5 a `for` header with a `(` left open ends at its body's `{` (it ran to the end of the file), X6 or at a `;`
#   L   6.8.4: an array declaration with no `]`, size or brackets keeps the next statement's error
#       L3 a subscript with no `]` too (src/frontend/parse/expr/subscript.cyr)
#   O   6.8.4: a statement with no `=` and an open `(` ends (`_stmt_rest_skip`, src/frontend/parse/assign.cyr): it ran to the
#       end of the file, every fn below it with it; O3 the control
#
# On the parent (f6f0aaf44) RED: S2 V1-V6 (the keyword or `}` stepped: `zz` lost, "return outside a fn body", "fn 'g'
# is defined inside fn 'f'"); K green. On bc51aa5c6 (before `_resync_close`) RED: B1 B2 (the stray `{`'s `}` closed the
# fn: "unexpected ';'" / "unexpected number 4", "return outside a fn body"). `_resync_close` without its own-`;`
# exemption -> RED K3 ("expected '}', got end of file"). On 99355d191 (before parse.cyr's sites) RED: P1-P5.
# On 11bbb4141 (before parse/fn/ret.cyr's sites) RED: S1 R1-R3. On b91579399 (before `_for_semis`) RED: F1-F6 (the
# init's resync ran into the condition, the step replayed from the token after the missing `;`, the step skip ran
# to a later `)`: "expected '=', got '+'", "unexpected end of input", "undefined variable 'fn'"). On 0b606cc77 (before
# parse/types.cyr's sites and `_dyn_ext`'s keyword stop) RED: D1 D2.
# On c3dea492b (before parse/expr.cyr's sites) RED: E1 E2. On 958534651 (before parse.cyr's `term` sites) RED: T1 T2.
# On 063eeadf7 (before parse/decl/'s `term` sites) RED: T3-T5. On ed2f66ae0 (before `_dyn_asg`'s) RED: D3 D4.
# On 36c6cb47f (before `_dt_rhs_end`) RED: M1 M2 ("multi-value destructure needs a call on the right-hand side").
# On 58f54b8f1 (6.7.19 polish, before the capture and the wrap read `_dt_rhs_end`) RED: M4-M9 on every leg.
# MUTATIONS: `_tup_cap_end` taking `term` / `#deprecated` alone -> M4-M6 RED; `_dt_wrap_k` without its `_dt_rhs_end`
# arm -> M7-M9 RED (each on every leg).
# On 82bef3a5b (before `_gv_entry_cut`) RED: S3 Z1 Z2 Z4-Z7 (the entry ran to the next depth-0 `;`: the fns, the
# struct, `var h` swallowed, their errors never reported); Z3 ZA green. On 1094715eb (before `_cst_skip_decl`'s cut)
# RED: C1 C2. On bd7abcdb4 (before `_for_empty`) RED: F7-F11 ("unexpected ';'" twice, "expected '=', got '{'").
# On 0896f7c7b (before `_asm_bad`) RED: A1-A3 ("unexpected asm" / "unexpected return", then "parser recovery aborted
# (desync — too many errors)"). On f83155934 (before `_call_ends_at`'s missing-`;` arm) RED: G1-G3.
# On e3d59ddc1 (before ZR1 held the parse's diagnostics) RED: S3 Z1-Z7 on every leg (the replay's line last).
# On 5eb78a987 (6.7.17's cut at any attribute, `_gv_attr_heads` answering 1) RED: ZB1-ZB4 ZB7 on every leg (the
# second error at the stray tail); ZB5 ZB6 green.
#
# mutant: own_brace_runs_on src/frontend/parse/decl/gvar.cyr _skip_gvar_decl "                bd = vec_len(br);\n" => "" -> "U2 "
# mutant: walk_stays_in src/frontend/parse/fn/def.cyr _dl_inner_fill "        if (br != 0) { _dl_left(stk, _br_left(S, i, br)); }\n" => "" -> "U1 "
# mutant: body_runs_on src/frontend/parse/pair_scan.cyr _tok_skip_block "if (_lx_br > 0) { return _tok_skip_open(S, k, n); }" => "" -> "U13 "
# mutant: late_runs_on src/frontend/parse/fn/def.cyr _prescan_skip_stmt "                dep = vec_len(br);\n" => "" -> "U14 "
# mutant: walk_no_keyword src/frontend/parse/pair_scan.cyr _br_end "return _gv_cut_tok(S, k);" => "return 0;" -> "U9 "
# mutant: element_said_too src/frontend/parse/decl/static_init.cyr _gai_val "if (_gai_open(S, e, et) == 1) { _gai_ok = 2; return 0; }" => "" -> "U7 "
# mutant: wrap_blames_literal src/frontend/parse/expr/undef.cyr _slit_stray "if (_slit_unclosed(S, ti, e) == 0) {" => "if (1 == 1) {" -> "U5 "
# mutant: stray_runs_on src/frontend/parse/expr/undef.cyr _slit_semi "if (d == 1) { if (t == 5) { return o; }" => "if (d == 99) { if (t == 5) { return o; }" -> "U5 "
# mutant: paren_blames_literal src/frontend/parse/expr/undef.cyr _slit_open_wrap "if (j == k) { return 0; }" => "if (j >= k) { return 0; }" -> "U11 "
# mutant: walk_no_statement src/frontend/parse/pair_scan.cyr _br_end " || t == 33 " => "" -> "U48 "
# mutant: const_walk src/frontend/parse/fn/const_eval.cyr _cst_prepass "            d = d - e;\n" => "" -> "U15 "
# mutant: trait_walk src/frontend/parse/fn/traits.cyr _tr_prepass "d = d - _br_left(S, p, br);" => "_br_left(S, p, br);" -> "U20 "
# mutant: brace_end src/frontend/parse/fn/traits.cyr _tr_brace_end "_tok_skip_block(S, p, GTCNT(S)) + 1" => "_slit_close(S, p) + 1" -> "U19 "
# mutant: impl_scan src/frontend/parse/fn/traits.cyr _tr_scan_impl "p = _tr_brace_end(S, p);" => "p = _slit_close(S, p) + 1;" -> "U18 "
# mutant: impl_skip src/frontend/parse/fn/def.cyr _prescan_skip_impl "_tr_brace_end(S, GTI(S))" => "_slit_close(S, GTI(S)) + 1" -> "U17 "
# mutant: literal_in_literal src/frontend/parse/pair_scan.cyr _br_lit "if (p == 13 || p == 49) { if (il != 0) { return 1; } }" => "" -> "U23 "
# mutant: literal_of_var_only src/frontend/parse/pair_scan.cyr _br_lit "if (p == 4 || p == 10 || p == 31 || p == 33) { return 1; }" => "if (p == 4) { if (TOKTYP(S, h - 3) == 3) { return 1; } }" -> "U24 "
# mutant: const_runs_on src/frontend/parse/fn/const_eval.cyr _cst_skip_decl "                d = vec_len(br);\n" => "" -> "U25 "
# mutant: same_line_runs_on src/frontend/parse/decl/gvar.cyr _skip_gvar_decl "if (bd == 0) { if (t != 5) { return 0; } }" => "" -> "U35 "
# mutant: stub_runs_on src/frontend/parse/fn/def.cyr _fn_b3_stub "if (GTI(S) == _b3_n - 1) { break; }" => "" -> "U26 "
# mutant: pair_scan_stays_in src/frontend/parse/pair_scan.cyr _pair_prescan "d = d - _br_left(S, i, br);" => "" -> "U27 "
# mutant: mod_skip_runs_on src/frontend/parse/fn/def.cyr _dl_skip_at "if (k == 13) {   # 6.8.2" => "if (k == 0 - 1) {   # 6.8.2" -> "U28 "
# mutant: late_impl_names src/frontend/parse/fn/def.cyr _dl_quiet "d = d - _br_left(S, i, br);" => "" -> "U34 "
# mutant: generic_pointers src/frontend/parse/fn/generic.cyr _gtd_ptr "_blk_n(S, o)" => "GTCNT(S)" -> "U38 "
# mutant: generic_pointer_pairs src/frontend/parse/fn/generic.cyr _gtd_pp "_blk_n(S, o)" => "GTCNT(S)" -> "U39 "
# mutant: generic_vars src/frontend/parse/fn/generic.cyr _gtd_walk "_blk_n(S, i - 1)" => "GTCNT(S)" -> "U40 "
# mutant: generic_scan src/frontend/parse/fn/def.cyr _gs_scan_w "_blk_n(S, i - 1)" => "GTCNT(S)" -> "U41 "
# mutant: generic_bounds src/frontend/parse/fn/traits.cyr _bbs_struct "_blk_n(S, i)" => "GTCNT(S)" -> "U42 "
# mutant: bounded_sites src/frontend/parse/fn/traits.cyr _bnd_sites "_blk_n(S, i)" => "GTCNT(S)" -> "U43 "
# mutant: generic_rebinds src/frontend/parse/fn/def.cyr _rbn_scan "_blk_n(S, o)" => "GTCNT(S)" -> "U44 "
# mutant: fn_of_token src/frontend/parse/types/tuple.cyr - "_tok_skip_block(S, _tef_s, n)" => "_slit_close(S, _tef_s)" -> "U45 "
# mutant: closure_owner src/frontend/parse/pair_check.cyr _warn_mixed_pair_returns "if (_br_left(S, i, br) > 0) { d = vec_len(br); }" => "" -> "U46 "
# mutant: await_ahead src/frontend/parse/fn/impl.cyr _body_toks "_blk_n(S, i - 1)" => "GTCNT(S)" -> "U47 "
# mutant: branch_unknown src/frontend/parse/pair_scan.cyr _br_lit "if (p == 11 || p == 23) { return _br_ifx(S, k - 1, br); }" => "" -> "U52 "
# mutant: branch_of_else src/frontend/parse/pair_scan.cyr _br_ifx "return _br_lit(S, c, br);" => "return 0;" -> "U53 "
# mutant: branch_of_operand src/frontend/parse/pair_scan.cyr _br_ifx "if (_gtd_lvl(q) >= 0) { return 2; }" => "" -> "U56 "
# mutant: branch_in_branch src/frontend/parse/pair_scan.cyr _br_ifx "if (vec_get(br, vec_len(br) - 1) != 0) { return 2; }" => "" -> "U56 "
# mutant: branch_of_any_if src/frontend/parse/pair_scan.cyr _br_ifx "if (q != 13 && q != 49) { return 0; }" => "if (q != 13 && q != 49) { return 2; }" -> "U58 "
# mutant: branch_first_token src/frontend/parse/pair_scan.cyr _br_iend "if (TOKTYP(S, k - 1) == 13) { return 0; }" => "" -> "U55 "
# mutant: branch_closed_after_semi src/frontend/parse/pair_scan.cyr _br_iend "if (t == 5) { if (TOKTYP(S, k + 1) == 14) { return 0; } }" => "" -> "U55 "
# mutant: branch_skip_runs_on src/frontend/parse/ctrl.cyr _ie_skip_block "if (d == 0) { if (_ie_open(S, GTI(S), t) == 1) { return 0; } }" => "" -> "U52 "
# mutant: branch_assign_below src/frontend/parse/ctrl.cyr _ie_has_assign "if (d == 0) { if (_ie_open(S, ti, t) == 1) { return 0; } }" => "" -> "U53 "
# mutant: branch_steps_semi src/frontend/parse/ctrl.cyr _ie_skip_branch "if (PEEKT(S) == 14 || PEEKT(S) == 12) { STI(S, GTI(S) + 1); }" => "STI(S, GTI(S) + 1);" -> "U57 "
# mutant: open_brace_unsaid src/frontend/parse/fn/def.cyr _unp_run "    _br_unsaid(S);\n" => "" -> "U62 "
# mutant: named_steps_semi src/frontend/parse/decl/struct_lit.cyr _STRUCT_INIT_BODY "if (_br_end(S, GTI(S), PEEKT(S)) == 1) { break; }" => "" -> "U29 "
# mutant: close_runs_on src/frontend/parse/decl/gvar.cyr _slit_rbrace "if (_br_end(S, GTI(S), t) == 1) { break; }" => "" -> "U30 "
# mutant: resync_to_brace src/frontend/parse/pair_check.cyr _resync_close "if (br != 0) { d = d - _br_left(S, i, br); }" => "" -> "U33 "
# mutant: wrap_to_semi src/frontend/parse/expr/undef.cyr _slit_semi "if (_br_end(S, o, t) == 1) { return o; }" => "" -> "U36 "
# mutant: last_token src/frontend/parse/expr/undef.cyr _slit_semi "while (o <= c) {" => "while (o < c) {" -> "U37 "
# mutant: list_runs_on src/frontend/parse/decl/static_init.cyr _gai_open "return _br_end(S, k, t);" => "return 0;" -> "U31 "
# mutant: list_latched src/frontend/parse/decl/static_init.cyr _gai_walk "if (_panic == 0) { _pair_sync_ti = GTI(S) - 1; }" => "" -> "U49 "
# mutant: list_latched_at_keyword src/frontend/parse/pair_check.cyr _ended_in_sync "if (_lx_br > 0) { return _br_end(S, GTI(S), PEEKT(S)); }" => "" -> "U50 "
# mutant: comma_below src/frontend/parse/expr/wide.cyr _tup_lit_stray "if (u >= 0) { if (_tup_uc == 0) { return 0; } }" => "" -> "U51 "
# mutant: tuple_brace_open src/frontend/parse/expr/wide.cyr _tup_unclosed "if (br != 0) { b = b - _br_left(S, k, br); }" => "" -> "U51 "
# mutant: list_replayed src/frontend/parse/decl/static_init.cyr _gai_eval "if (_gai_open(S, ti, t) == 1) { return 1; }" => "if (_gai_open(S, ti, t) == 1) { return 0; }" -> "U31 "
# mutant: resync_at_for src/common/util.cyr _sync_kw_at "if (t == 77 || t == 167 || t == 101) {" => "if (t == 77) {" -> "I8 "
# mutant: resync_at_any_union src/common/util.cyr _sync_kw_at "if (GTLINE(S, k) > GTLINE(S, k - 1)) { return 1; }" => "return 1;" -> "I5 "
# mutant: resync_after_semi src/common/util.cyr _sync_kw_at "if (TOKTYP(S, k - 1) == 5) { return 1; }" => "" -> "I7 "
# mutant: const_paren_deep src/frontend/parse/fn/const_eval.cyr _cst_skip_decl "if (t == 13) { d = d + 1; }" => "if (t == 13 || t == 10) { d = d + 1; }" -> "C3 "
# mutant: paren_takes_semi src/frontend/parse/expr/wide.cyr _paren_step "if (PEEKT(S) != 11) {" => "if (PEEKT(S) == 0 - 1) {" -> "N1 "
# mutant: paren_takes_brace src/frontend/parse/expr/wide.cyr _paren_step " || PEEKT(S) == 13" => "" -> "N2 "
# mutant: tuple_runs_on src/frontend/parse/expr/wide.cyr _tup_lit_stray "if (u >= 0) {\n        STI(S, u);" => "if (u < 0 - 1) {\n        STI(S, u);" -> "N3 "
# mutant: tuple_type_first src/frontend/parse/types/ptr.cyr _tup_open_init "    if (_tup_unclosed(S, eq + 1) < 0) { return 0; }\n" => "    if (eq > 0) { return 0; }\n" -> "N5 "
# mutant: own_semi_runs_on src/frontend/parse/pair_check.cyr _stmt_resync "if (_ended_at_semi(S, before) == 1) { _panic = 0; return 0; }" => "" -> "Q1 "
# mutant: semi_of_an_argument src/frontend/parse/pair_check.cyr _ended_at_semi "if (_closes_after(S, e + 1) == 1) { return 0; }" => "" -> "Q6 "
# mutant: semi_of_an_operand src/frontend/parse/pair_check.cyr _ended_at_semi "if (_stmt_begins(TOKTYP(S, e + 1)) == 0) { if (_arm_arrow(S, e + 1) == e + 1) { return 0; } }" => "" -> "Q7 "
# mutant: header_braces_left src/frontend/parse/ctrl.cyr _blk_skip_body "if (TOKTYP(S, GTI(S) + 1) != 13) { STI(S, GTI(S) + 1); return 0; }" => "STI(S, GTI(S) + 1); return 0;" -> "Q8 "
# mutant: arm_steps_a_token src/frontend/parse/switch.cyr _arm_open "return _blk_open(S, p0, b);" => "if (b < 0) { ERR_EXPECT(S, 13); }\n    STI(S, GTI(S) + 1);\n    return 1;" -> "H1 "
# mutant: arm_latch_kept src/frontend/parse/switch.cyr _arm_brace "elif (TOKTYP(S, k) == 13) { return k; }" => "" -> "H3 "
# mutant: arm_brace_unsought src/frontend/parse/switch.cyr _arm_brace "if (t == 13 || _sync_kw_at(S, k, t) == 1) { return k; }" => "if (_sync_kw_at(S, k, t) == 1) { return k; }" -> "H7 "
# mutant: arm_keyword_unsought src/frontend/parse/switch.cyr _arm_brace "if (t == 13 || _sync_kw_at(S, k, t) == 1) { return k; }" => "if (t == 13) { return k; }" -> "H8 "
# mutant: arm_brace_past_a_semi src/frontend/parse/switch.cyr _arm_brace "if (t == 5 || t == 12 || t == 14) { return 0 - 1; }" => "" -> "H8 "
# mutant: arm_of_a_word src/frontend/parse/switch.cyr _arm_stmt_tok "if (t == 23 || t == 50 || t == 58 || t == 59 || t == 76) { return 0; }" => "" -> "H10 "
# mutant: arm_of_a_guard src/frontend/parse/switch.cyr _arm_brace "if (TOKTYP(S, k) == 15) {" => "if (k < 0) {" -> "H11 "
# mutant: arm_after_a_number src/frontend/parse/pair_check.cyr _ended_at_semi "if (_arm_arrow(S, e + 1) == e + 1) { return 0; }" => "return 0;" -> "H12 "
# mutant: match_runs_on src/frontend/parse/switch.cyr PARSE_MATCH "elif (_arm_none(S, GTI(S)) == 1) { _arm_no_close(S); mgo = 0; }" => "" -> "H13 "
# mutant: match_end_latched src/frontend/parse/switch.cyr _arm_no_close "if (pb == 0) { _panic = 0; }" => "" -> "H16 "
# mutant: match_ends_at_an_if src/frontend/parse/switch.cyr _arm_none "if (t == 15) { f = 1; } elif" => "if" -> "H18 "
# mutant: match_if_unread src/frontend/parse/switch.cyr _arm_none "if (t == 15) { f = 1; }" => "if (t == 15) { return 0; }" -> "H15 "
# mutant: match_assignment src/frontend/parse/switch.cyr _arm_none "            return 1;\n" => "            return 0;\n" -> "H16 "
# mutant: match_arrow src/frontend/parse/switch.cyr _arm_none "if (TOKTYP(S, k + 1) == 20) { return 0; }" => "" -> "H18 "
# mutant: match_call src/frontend/parse/switch.cyr _arm_none "if (t == 5) { return 1; }" => "if (t == 5) { return 0; }" -> "H16 "
# mutant: match_block src/frontend/parse/switch.cyr _arm_none "if (t == 13 || t == 48 || t == 106 || t == 123) { return 1; }" => "" -> "H17 "
# mutant: match_own_braces src/frontend/parse/switch.cyr _arm_none "if (_lx_br <= 0) { return 0; }" => "" -> "H19 "
# mutant: arm_arrow_unsought src/frontend/parse/switch.cyr _arm_open "STI(S, _arm_arrow(S, GTI(S)));" => "" -> "H4 "
# mutant: body_takes_the_brace src/frontend/parse/ctrl.cyr _blk_body "if (PEEKT(S) == 14) { return 0; }" => "" -> "J1 "
# mutant: do_said_twice src/frontend/parse/ctrl.cyr PARSE_DO "elif (GTI(S) != bt) {" => "else {" -> "J3 "
# mutant: const_left_open src/frontend/parse/fn/const_eval.cyr _ce_eval_here "if (_ce_err == 1) { _ce_ti = _ce_past(S, GTI(S)); }" => "" -> "W1 "
# mutant: const_past_its_end src/frontend/parse/fn/const_eval.cyr _ce_past "if (t == 5 || t == 29 || t == 31 || t == 14 || t == 49) { return x; }" => "return x;" -> "W5 "
# mutant: stack_size_left_open src/frontend/parse/stmt.cyr _stmt_stack_var "if (TOKTYP(S, _ce_extent(S, nt)) == 29) { STI(S, _ce_extent(S, nt)); }" => "" -> "W4 "
# mutant: list_ends_in_a_branch src/frontend/parse/decl/static_init.cyr _gai_skip "if (t == 13) { b = b + 1; }" => "" -> "W6 "
# mutant: list_past_its_semi src/frontend/parse/decl/static_init.cyr _gai_skip "if (_lx_br <= 0) {" => "if (d >= 0) {" -> "W7 "
# mutant: if_value_head_left src/frontend/parse/ctrl.cyr _ie_arm "if (_hdr_skip_ok(S, he) == 1) { ERR_EXPECT(S, 11); STI(S, he - 1); }" => "" -> "X1 "
# mutant: for_condition_left src/frontend/parse/ctrl.cyr PARSE_FOR "if (fs2 > GTI(S)) { ERR_EXPECT(S, 5); STI(S, fs2); }" => "" -> "X2 "
# mutant: for_step_latched src/frontend/parse/ctrl.cyr PARSE_FOR "if (p0 == 0 && bb == 1) { _panic = 0; }" => "" -> "X2 "
# mutant: for_paren_runs_on src/frontend/parse/ctrl.cyr PARSE_FOR "(tok == 13 || tok == 14 || tok == 5)" => "(tok == 14 || tok == 5)" -> "X5 "
# mutant: for_semi_runs_on src/frontend/parse/ctrl.cyr PARSE_FOR "(tok == 13 || tok == 14 || tok == 5)" => "(tok == 13 || tok == 14)" -> "X6 "
# mutant: for_stops_at_a_value src/frontend/parse/ctrl.cyr PARSE_FOR " && TOKTYP(S, he) != 13) { skg = 0; }" => ") { skg = 0; }" -> "X7 "
# mutant: match_value_left src/frontend/parse/expr/factor.cyr - "    if (typ == 75 || typ == 57) { _pf_blk_past(S); }\n" => "" -> "X3 "
# mutant: match_statement_stepped src/frontend/parse/expr/factor.cyr _pf_blk_past "if (GTLINE(S, k) > GTLINE(S, k - 1)) { return 0; }" => "" -> "X4 "
# mutant: bracket_steps_semi src/frontend/parse/decl/array.cyr PARSE_ARRAY "_expect_step(S, 29);" => "if (PEEKT(S) != 29) { ERR_EXPECT(S, 29); } STI(S, GTI(S) + 1);" -> "L1 "
# mutant: stack_size_steps_semi src/frontend/parse/stmt.cyr _stmt_stack_var "if (_expect_step(S, 1) == 0) {" => "if (PEEKT(S) != 1) { ERR_EXPECT(S, 1); }\n    STI(S, GTI(S) + 1);\n    if (nt < 0) {" -> "L2 "
# mutant: subscript_steps_semi src/frontend/parse/expr/subscript.cyr - "    _sub_index(S);        # rax = the index\n    _expect_step(S, 29);" => "    _sub_index(S);\n    if (PEEKT(S) != 29) { ERR_EXPECT(S, 29); }\n    STI(S, GTI(S) + 1);" -> "L3 "
# mutant: rest_in_a_paren src/frontend/parse/assign.cyr _stmt_rest_skip "if (p <= 0 || _closes_after(S, GTI(S) + 1) == 0) {" => "if (p <= 0) {" -> "O2 "
# mutant: rest_past_a_keyword src/frontend/parse/assign.cyr _stmt_rest_skip "if (t == 15 || t == 32) { kw = 0; }" => "kw = 0;" -> "O1 "
# mutant: rest_stops_in_a_pair src/frontend/parse/assign.cyr _stmt_rest_skip "if (p <= 0 || _closes_after(S, GTI(S) + 1) == 0) {" => "if (p >= 0) {" -> "O3 "
# mutant: tuple_no_keyword src/frontend/parse/expr/wide.cyr _tup_unclosed "_br_end(S, k, t) == 1" => "t == 5" -> "N6 "
#
# Legs: x86_64, aarch64 and cx (their compilers built from this tree's src) and PE (CYRIUS_TARGET_WIN=1) — the
# frontend is shared; a refusal needs no run.
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=missing_semicolon_recovers
[ -x "$CC" ] || { echo "SKIP: $G: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: $G: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT

pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fail=$((fail + 1)); }

A64=""; CXCC=""
if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then
    chmod +x "$D/cc_a64"; A64="$D/cc_a64"
else bad "aarch64: src/main_aarch64.cyr did not build"; fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ]; then
    chmod +x "$D/cc_cx"; CXCC="$D/cc_cx"
else bad "cx: src/main_cx.cyr did not build"; fi
LEGS="x86 pe"
[ -n "$A64" ] && LEGS="$LEGS a64"
[ -n "$CXCC" ] && LEGS="$LEGS cx"

# comp <leg> <src> <out>: compile; rc in CRC
comp() {
    CRC=0
    case "$1" in
        x86) timeout 60 "$CC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        a64) timeout 60 "$A64" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
        cx)  timeout 60 "$CXCC" < "$2" > "$3" 2> "$3.err" || CRC=$? ;;
    esac
}
# row <id> <what> <source> <want-lines>: refused on every leg (rc != 0, no binary), its `error` lines exactly
# <want-lines>, in order; rowa the same with its `warning` lines
PAT='^error'
rowa() { PAT='^(error|warning)'; row "$@"; PAT='^error'; }
row() {
    printf '%s' "$3" > "$D/$1.cyr"
    printf '%s\n' "$4" > "$D/$1.want"
    for leg in $LEGS; do
        o="$D/$1_$leg"
        comp "$leg" "$D/$1.cyr" "$o"
        grep -E "$PAT" "$o.err" > "$o.got" || true
        if [ "$CRC" -eq 0 ]; then bad "$1 $leg: $2: rc 0 — want the refusal"
        elif ! cmp -s "$o.got" "$D/$1.want"; then
            bad "$1 $leg: $2: got $(wc -l < "$o.got") lines: $(tr '\n' '|' < "$o.got")"
        elif [ -s "$o" ]; then bad "$1 $leg: $2: refused, but a binary was written"
        else ok "$1 $leg: $2"; fi
    done
}

# accept <id> <what> <source> <exit>: compiles on every leg; the x86_64 binary exits <exit>
accept() {
    printf '%s' "$3" > "$D/$1.cyr"
    for leg in $LEGS; do
        o="$D/$1_$leg"
        comp "$leg" "$D/$1.cyr" "$o"
        if [ "$CRC" -ne 0 ]; then bad "$1 $leg: $2: refused: $(grep -E '^error' "$o.err" | head -2 | tr '\n' '|')"
        elif [ "$leg" = x86 ]; then
            chmod +x "$o"; rr=0; timeout 10 "$o" > /dev/null 2>&1 || rr=$?
            if [ "$rr" -eq "$4" ]; then ok "$1 $leg: $2 (exit $rr)"; else bad "$1 $leg: $2: exit $rr, want $4"; fi
        else ok "$1 $leg: $2"; fi
    done
}

UZ="undefined variable 'zz' (missing include or enum?)"

# ---- V: a `var` statement's `;` (PARSE_VAR and the declaration sites, src/frontend/parse/decl/var.cyr)
row S2 "the filing's s2 verbatim: var a = 1 then var b = zz;" 'fn main(): i64 {
var a = 1
var b = zz;
return a; }
syscall(60, main());
' "error:<source>:3:1: expected ';', got var
error:<source>:3:9: $UZ"

VH='fn f(): i64 {
    var a = 1
'
VT='    return a;
}
syscall(60, f());
'
row V1 "var a = 1 then an if" "${VH}    if (a == 1) { a = zz; }
${VT}" "error:<source>:3:5: expected ';', got if
error:<source>:3:23: $UZ"
row V2 "var a = 1 then a while" "${VH}    while (a == 1) { a = zz; }
${VT}" "error:<source>:3:5: expected ';', got while
error:<source>:3:26: $UZ"
row V3 "var a = 1 then a for" "${VH}    for (var i = 0; i < 3; i = i + 1) { a = zz; }
${VT}" "error:<source>:3:5: expected ';', got for
error:<source>:3:45: $UZ"
row V4 "var a = 1 then a return" "${VH}    return zz;
}
syscall(60, f());
" "error:<source>:3:5: expected ';', got return
error:<source>:3:12: $UZ"
row V5 "var a = 1 then a closure" "${VH}    var g = |x| { return x + zz; };
${VT}" "error:<source>:3:5: expected ';', got var
error:<source>:3:30: $UZ"
row V6 "var a = 1 before the fn's }" 'fn f(): i64 { var a = 1 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:1:25: expected ';', got '}'
error:<source>:2:22: $UZ"

# ---- P: a statement's `;` (_PARSE_STMT_IMPL and its arms, src/frontend/parse/stmt.cyr)
row P1 "an assignment before the fn's }" 'fn f(): i64 { var x = 0; x = 5 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:1:32: expected ';', got '}'
error:<source>:2:22: $UZ"
row P2 "break before the loop's }" 'fn f(): i64 {
    var i = 0;
    while (i < 3) { i = i + 1; break }
    return zz;
}
syscall(60, f());
' "error:<source>:3:38: expected ';', got '}'
error:<source>:4:12: $UZ"
row P3 "continue before the loop's }" 'fn f(): i64 {
    var i = 0;
    while (i < 3) { i = i + 1; continue }
    return zz;
}
syscall(60, f());
' "error:<source>:3:41: expected ';', got '}'
error:<source>:4:12: $UZ"
row P4 "a method-call statement before a return" 'struct P { a; }
impl P { fn m(self): i64 { return self.a; } }
fn f(): i64 {
    var p = P { 1 };
    p.m()
    return zz;
}
syscall(60, f());
' "error:<source>:6:5: expected ';', got return
error:<source>:6:12: $UZ"
row P5 "an explicit generic call statement before a return" 'fn id<T>(x: T): T { return x; }
fn f(): i64 {
    id<i64>(1)
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"

# ---- R: a `return`'s `;` (PARSE_RETURN's arms, src/frontend/parse/fn/ret.cyr)
row S1 "the filing's s1 verbatim: return 1 } — one error" 'fn h(): i64 { return 1 }
fn main(): i64 { return 2; }
syscall(60, main());
' "error:<source>:1:24: expected ';', got '}'"
row R1 "return 1 } in a nested block" 'fn f(): i64 {
    var a = 1;
    if (a == 1) { return 1 }
    return zz;
}
syscall(60, f());
' "error:<source>:3:28: expected ';', got '}'
error:<source>:4:12: $UZ"
row R2 "return a before a var" 'fn f(): i64 {
    var a = 1;
    return a
    var b = zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got var
error:<source>:4:13: $UZ"
row R3 "return h(1) } (a call's return)" 'fn h(a): i64 { return a; }
fn f(): i64 { return h(1) }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:2:27: expected ';', got '}'
error:<source>:3:22: $UZ"

# ---- F: a C-style `for` header missing one of its two `;` (PARSE_FOR, src/frontend/parse/ctrl.cyr)
FH='fn f(): i64 {
    var a = 0;
    var b = 0;
'
FT='    return b;
}
syscall(60, f());
'
row F1 "the condition's ; missing: for (var i = 0; i < 3 i = i + 1)" "${FH}    for (var i = 0; i < 3 i = i + 1) { b = zz; }
${FT}" "error:<source>:4:27: expected ';', got identifier 'i'
error:<source>:4:44: $UZ"
row F2 "the init's ; missing: for (var i = 0 i < 3; i = i + 1)" "${FH}    for (var i = 0 i < 3; i = i + 1) { b = zz; }
${FT}" "error:<source>:4:20: expected ';', got identifier 'i'
error:<source>:4:44: $UZ"
row F3 "an assignment init's ; missing: for (a = 0 a < 3; a = a + 1)" "${FH}    for (a = 0 a < 3; a = a + 1) { b = zz; }
${FT}" "error:<source>:4:16: expected ';', got identifier 'a'
error:<source>:4:40: $UZ"
row F4 "both missing: for (var i = 0 i < 3)" "${FH}    for (var i = 0 i < 3) { b = zz; }
${FT}" "error:<source>:4:20: expected ';', got identifier 'i'
error:<source>:4:33: $UZ"
row F5 "the step missing with its ;: for (var i = 0; i < 3)" "${FH}    for (var i = 0; i < 3) { b = zz; }
${FT}" "error:<source>:4:26: expected ';', got ')'
error:<source>:4:34: $UZ"
row F6 "a compound step after the missing ;: for (var i = 0; i < 3 i += 1)" "${FH}    for (var i = 0; i < 3 i += 1) { b = zz; }
${FT}" "error:<source>:4:27: expected ';', got identifier 'i'
error:<source>:4:41: $UZ"

FE="a \`for\` clause is empty - all three are required (\`loop { }\` loops without them)"
row F7 "for (;;): the guide's refusal, once" "${FH}    for (;;) { b = zz; break; }
${FT}" "error:<source>:4:10: $FE
error:<source>:4:20: $UZ"
row F8 "for (; c;)" "${FH}    for (; b < 3;) { b = zz; }
${FT}" "error:<source>:4:10: $FE
error:<source>:4:26: $UZ"
row F9 "an empty condition" "${FH}    for (var i = 0; ; i = i + 1) { b = zz; }
${FT}" "error:<source>:4:21: $FE
error:<source>:4:40: $UZ"
row F10 "an empty step" "${FH}    for (var i = 0; i < 3; ) { b = zz; }
${FT}" "error:<source>:4:28: $FE
error:<source>:4:36: $UZ"
row F11 "an empty init" "${FH}    for (; b < 3; b = b + 1) { b = zz; }
${FT}" "error:<source>:4:10: $FE
error:<source>:4:36: $UZ"

# ---- D: a `dyn` initializer's `;` (src/frontend/parse/types/dyn.cyr)
DH='trait Show { fn show(self): i64; }
struct P { a; b; }
impl Show for P { fn show(self): i64 { return self.a; } }
'
row D1 "var o: dyn Show = &p then a return" "${DH}fn f(): i64 {
    var p = P { 1, 2 };
    var o: dyn Show = &p
    return zz;
}
syscall(60, f());
" "error:<source>:7:5: expected ';', got return
error:<source>:7:12: $UZ"
row D2 "var o: dyn Show = &p before the fn's }" "${DH}fn f(): i64 {
    var p = P { 1, 2 };
    var o: dyn Show = &p }
fn g(): i64 { return zz; }
syscall(60, f() + g());
" "error:<source>:6:26: expected ';', got '}'
error:<source>:7:22: $UZ"

row D3 "a dyn assignment o = &p before the fn's }" "${DH}fn f(): i64 {
    var p = P { 1, 2 };
    var o: dyn Show = &p;
    o = &p }
fn g(): i64 { return zz; }
syscall(60, f() + g());
" "error:<source>:7:12: expected ';', got '}'
error:<source>:8:22: $UZ"
row D4 "a dyn assignment o = &p then a return" "${DH}fn f(): i64 {
    var p = P { 1, 2 };
    var o: dyn Show = &p;
    o = &p
    return zz;
}
syscall(60, f());
" "error:<source>:8:5: expected ';', got return
error:<source>:8:12: $UZ"
DF="cannot form dyn Show from this expression - a dyn is formed from a \`*T\` the compiler knows (\`&p\`, a \`*T\` name, a pointer-mode handle, a \`*T\` field or call), a declared scalar or a literal: bind it to a declared variable first"
row D5 "an if / match expression as a dyn source (control: its own refusal, no keyword stop)" "${DH}fn f(): i64 {
    var p = P { 1, 2 };
    var c = 1;
    var o: dyn Show = if (c == 1) { &p } else { &p };
    o = match c { 1 => &p, _ => &p };
    return zz;
}
syscall(60, f());
" "error:<source>:7:23: $DF
error:<source>:8:9: $DF
error:<source>:9:12: $UZ"

# ---- E: a subscript store's `;` (src/frontend/parse/expr/subscript.cyr)
row E1 "a[0] = 1 before the fn's }" 'fn f(): i64 {
    var a: i64[4];
    a[0] = 1 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:3:14: expected ';', got '}'
error:<source>:4:22: $UZ"
row E2 "a[0] = 1 then a return" 'fn f(): i64 {
    var a: i64[4];
    a[0] = 1
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"

# ---- T: an assignment's terminator (the `term` sites: `*p = v`, a struct copy, `a, b = f()`, a field store)
row T1 "*q = 5 before the fn's }" 'fn f(): i64 {
    var x = 0;
    var q: *i64 = &x;
    *q = 5 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:4:12: expected ';', got '}'
error:<source>:5:22: $UZ"
row T2 "a struct copy *q = o then a return" 'struct P { n; m; }
fn f(): i64 {
    var p = P { 1, 2 };
    var o = P { 3, 4 };
    var q: *P = &p;
    *q = o
    return zz;
}
syscall(60, f());
' "error:<source>:7:5: expected ';', got return
error:<source>:7:12: $UZ"

row T3 "a field store p.n = 5 before the fn's }" 'struct P { n; m; }
fn f(): i64 {
    var p = P { 1, 2 };
    p.n = 5 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:4:13: expected ';', got '}'
error:<source>:5:22: $UZ"
row T4 "a field store p.n = 5 then a return" 'struct P { n; m; }
fn f(): i64 {
    var p = P { 1, 2 };
    p.n = 5
    return zz;
}
syscall(60, f());
' "error:<source>:5:5: expected ';', got return
error:<source>:5:12: $UZ"
row T5 "a call's field gp().n = 5 before the fn's }" 'struct P { n; m; }
var gq = P { 1, 2 };
fn gp(): *P { return &gq; }
fn f(): i64 { gp().n = 5 }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:4:26: expected ';', got '}'
error:<source>:5:22: $UZ"

# ---- M: a destructure's call missing its `;` is "expected ';'", not "needs a call on the right-hand side"
row M1 "x, y = two(3) before the fn's }" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var x = 0;
    var y = 0;
    x, y = two(3) }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:5:19: expected ';', got '}'
error:<source>:6:22: $UZ"
row M2 "var a, b = two(3) then a return" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var a, b = two(3)
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"
row M3 "control: x, y = two(3) + 1; keeps its refusal" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var x = 0;
    var y = 0;
    x, y = two(3) + 1;
    return zz;
}
syscall(60, f());
' "error:<source>:5:12: multi-value destructure needs a call on the right-hand side
error:<source>:6:12: $UZ"

row M4 "a tuple capture var t: (i64, i64) = two(3) then a return" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var t: (i64, i64) = two(3)
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"
row M5 "a capture t = two(3) before the fn's }" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var t: (i64, i64) = (0, 0);
    t = two(3) }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:4:16: expected ';', got '}'
error:<source>:5:22: $UZ"
row M6 "the zone's capture var z: (i64, i64) = two(4) then a var" 'fn two(a) { return (a, 4); }
var z: (i64, i64) = two(4)
var y = zz;
syscall(60, z.0 + y);
' "error:<source>:3:1: expected ';', got var
error:<source>:3:9: $UZ"
row M7 "a wrapped destructure var a, b = (two(3)) then a return" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var a, b = (two(3))
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"
row M8 "a wrapped capture var t: (i64, i64) = (two(3)) then a return" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var t: (i64, i64) = (two(3))
    return zz;
}
syscall(60, f());
' "error:<source>:4:5: expected ';', got return
error:<source>:4:12: $UZ"
row M9 "a wrapped x, y = (two(3)) before the fn's }" 'fn two(a) { return (a, 4); }
fn f(): i64 {
    var x = 0;
    var y = 0;
    x, y = (two(3)) }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:5:21: expected ';', got '}'
error:<source>:6:22: $UZ"

# ---- G: a whole call missing its `;` still types what it initialises / returns (`_call_ends_at`)
row G1 "var r = mk() (a struct) then return r.pick(1);" 'struct P { a; b; c; }
impl P { fn pick(self, w): i64 { return self.a + w; } }
fn mk(): P { var t: P = P { 3, 4, 5 }; return t; }
fn o3(): i64 { var r = mk()
 return r.pick(1); }
syscall(60, o3());
' "error:<source>:5:2: expected ';', got return"
row G2 "a generic call var r = gd2(pp) then return r.pick(1);" 'struct P { v; }
impl P { fn pick(self, w): i64 { return self.v + w; } }
fn gd2<T>(pp: **T): T { var t: T = **pp; return t; }
var GP = P { 3 };
var GPP = &GP;
fn o3(pp: **P): i64 { var r = gd2(pp)
 return r.pick(1); }
syscall(60, o3(&GPP));
' "error:<source>:7:2: expected ';', got return"
row G3 "return mk() } in a struct-returning fn" 'struct P { a; b; c; }
fn mk(): P { var t: P = P { 3, 4, 5 }; return t; }
fn o3(): P { return mk() }
fn g(): i64 { return zz; }
syscall(60, g());
' "error:<source>:3:26: expected ';', got '}'
error:<source>:4:22: $UZ"

# ---- Z: the declaration zone — a `var` entry missing its `;` ends at the declaration after it (`_gv_entry_cut`,
# src/frontend/parse/decl/gvar.cyr), so pass 1 / pass 2 register and parse what follows
row S3 "the filing's s3 verbatim: var g = 1 then two fns" 'var g = 1
fn f1(): i64 { return zz1; }
fn f2(): i64 { return zz2; }
syscall(60, g);
' "error:<source>:2:1: expected ';', got fn
error:<source>:2:23: undefined variable 'zz1' (missing include or enum?)
error:<source>:3:23: undefined variable 'zz2' (missing include or enum?)"
row Z1 "var g = 1 before a struct" 'var g = 1
struct Q { a; }
fn f1(): i64 { return zz1; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got struct
error:<source>:3:23: undefined variable 'zz1' (missing include or enum?)"
row Z2 "var g = 1 before var h = zz;" 'var g = 1
var h = zz;
fn f1(): i64 { return zz1; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got var
error:<source>:2:9: $UZ
error:<source>:3:23: undefined variable 'zz1' (missing include or enum?)"
row Z3 "var g = 1 before a const (green on the parent: the const's own ; ended the skip)" 'var g = 1
const C = 5;
fn f1(): i64 { return zz1 + C; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got const
error:<source>:3:23: undefined variable 'zz1' (missing include or enum?)"
row Z4 "var g = 1 before an #assert" 'var g = 1
#assert 2 == 3, "boom"
fn f1(): i64 { return zz1; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got #assert
error:<source>:2:17: #assert failed: boom
error:<source>:3:23: undefined variable 'zz1' (missing include or enum?)"
row Z5 "a closure var g = |x| { .. } before a fn" 'var g = |x| { return x; }
fn f1(): i64 { return zz1; }
syscall(60, f1());
' "error:<source>:2:1: expected ';', got fn
error:<source>:2:23: undefined variable 'zz1' (missing include or enum?)"
row Z6 "var g = 1 before an enum and its impl" 'var g = 1
enum E { A, B }
impl E { fn m(self): i64 { return zz1; } }
syscall(60, g);
' "error:<source>:2:1: expected ';', got enum
error:<source>:3:35: undefined variable 'zz1' (missing include or enum?)"
row Z7 "a destructure var a, b = two(3) before a fn" 'fn two(a) { return (a, 4); }
var a, b = two(3)
fn g(): i64 { return zz; }
syscall(60, g());
' "error:<source>:3:1: expected ';', got fn
error:<source>:3:22: $UZ"
accept ZA "valid: a multi-line closure, a *fn global, initializers continued on the next line" 'var f = |x| {
    var y = x + 1;
    return y;
};
var p: *fn(i64): i64 = 0;
var k =
    3;
var q = k
    + 1;
fn main(): i64 { return callptr(f, k) + q; }
syscall(60, main());
' 8

# ---- ZB: a fn attribute inside a zone initializer (6.7.19): the entry ends at it only when a declaration follows
row ZB1 "var s = 1 + then a stray #inline line: one error, the fn after it parsed" 'var s = 1 +
#inline
2;
fn f1(): i64 { return zz1; }
syscall(60, f1());
' "error:<source>:2:1: unexpected #inline
error:<source>:4:23: undefined variable 'zz1' (missing include or enum?)"
row ZB2 "string pieces split by a stray #inline (the strcat review's repro)" 'var s = "a" +
#inline
"b";
syscall(60, 3);
' "error:<source>:2:1: unexpected #inline"
row ZB3 "a const's string pieces split by a stray #must_use" 'const C = "a" +
#must_use
"b";
syscall(60, 3);
' "error:<source>:2:1: not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic"
row ZB4 "a run of stray attributes, then var t = zz;" 'var s = 1 +
#inline #must_use
2;
var t = zz;
syscall(60, 3);
' "error:<source>:2:1: unexpected #inline
error:<source>:4:9: $UZ"
row ZB7 "a stray #deprecated(..) line" 'var s = 1 +
#deprecated("x")
2;
var t = zz;
syscall(60, 3);
' "error:<source>:2:1: unexpected #deprecated
error:<source>:4:9: $UZ"
row ZB5 "control: var g = 1 before #inline fn — the attribute heads a fn, the entry ends at it" 'var g = 1
#inline
fn f1(): i64 { return zz1; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got #inline
error:<source>:3:23: undefined variable 'zz1' (missing include or enum?)"
row ZB6 "control: a run of attributes heading a fn ends it too" 'var g = 1
#must_use
#pure
fn f1(): i64 { return zz1; }
syscall(60, g + f1());
' "error:<source>:2:1: expected ';', got #must_use
error:<source>:4:23: undefined variable 'zz1' (missing include or enum?)"

# ---- C: a const missing its `;` (`_cst_skip_decl` ends at the declaration after it too)
row C1 "a top-level const C = 1 before two fns" 'const C = 1
fn f1(): i64 { return zz1; }
fn f2(): i64 { return zz2; }
syscall(60, f1() + C);
' "error:<source>:2:1: expected ';' after a const's value
error:<source>:2:23: undefined variable 'zz1' (missing include or enum?)
error:<source>:3:23: undefined variable 'zz2' (missing include or enum?)"
row C2 "a refused const assignment N = 2 before a var" 'fn f(): i64 {
    var x = 0;
    const N = 1;
    N = 2
    var y = zz;
    return x;
}
syscall(60, f());
' "error:<source>:4:7: cannot assign to const 'N' - a const has no storage (declare it \`var\` to change it)
error:<source>:5:13: $UZ"

# ---- A: an `asm { }` body missing its `}` (`_asm_bad`, src/frontend/parse/stmt.cyr)
row A1 "asm { 0x90; then the next asm block" 'fn f(): i64 {
    asm { 0x90;
    asm { 0x90; }
    return zz;
}
syscall(60, f());
' "error:<source>:3:5: expected '}', got asm
error:<source>:4:12: $UZ"
row A2 "asm { 0x90 then a return" 'fn f(): i64 {
    asm { 0x90
    return zz;
}
syscall(60, f());
' "error:<source>:3:5: expected '}', got return
error:<source>:3:12: $UZ"
row A3 "asm { 0x90; at the end of file" 'fn f(): i64 {
    asm { 0x90;
' "error:<source>:2:16: expected '}', got end of file"

# ---- B: brace accounting (`_resync_close`)
row B1 "a = 2 { 3 }; then a later fn's error" 'fn f(): i64 { var a = 1; a = 2 { 3 }; return a; }
fn g(): i64 { return zz; }
syscall(60, f() + g());
' "error:<source>:1:32: expected ';', got '{'
error:<source>:2:22: $UZ"

row B2 "the same in an if block, two statements inside the braces" 'fn f(): i64 {
    var a = 1;
    if (a == 1) { a = 2 { 3; 4 } }
    return zz;
}
syscall(60, f());
' "error:<source>:3:25: expected ';', got '{'
error:<source>:4:12: $UZ"
row B3 "a stray { with no } of its own, then a return and the fn's }" 'fn g(a, b): i64 { return a; }
fn f(): i64 {
    var a = 1;
    a = g(1, {
    return zz;
}
fn h(): i64 { return zz; }
syscall(60, f() + h());
' "error:<source>:4:14: unexpected '{'
error:<source>:5:12: $UZ
error:<source>:7:22: $UZ"
row B4 "control: a stray block over three lines, ending };" 'fn f(): i64 {
    var a = 1;
    a = 2 {
        3
    };
    return zz;
}
syscall(60, f());
' "error:<source>:3:11: expected ';', got '{'
error:<source>:6:12: $UZ"

# ---- K: the S22 control
row K1 "S22 verbatim: var P = 3; P { 5 };" 'struct P { a; }
fn run(): i64 { var P = 3; P { 5 }; return 0; }
syscall(60, run());
' "error:<source>:2:30: expected '=', got '{'"

row K2 "S22, then a later error" 'struct P { a; }
fn run(): i64 { var P = 3; P { 5 }; return zz; }
syscall(60, run());
' "error:<source>:2:30: expected '=', got '{'
error:<source>:2:44: $UZ"

row K3 "control: an unclosed literal var p = P { 1, 2; (CT4) — the } after is the fn's" 'struct P { a; b; }
fn run(): i64 { var p = P { 1, 2; return p.b; }
fn g(): i64 { return zz; }
syscall(60, run() + g());
' "error:<source>:2:33: expected '}', got ';'
error:<source>:3:22: $UZ"

# ---- U: a zone entry's own `{` with no `}` before its `;` (`_br_left`, src/frontend/parse/pair_scan.cyr)
UF='struct P { a; b; c; }
'
UT='struct Q { a; }
fn g(): i64 { return zz; }
enum E { A; }
var q: Q = Q { 1 };
syscall(60, g() + q.a + A);
'
row U1 "a struct literal" "${UF}var p = P { 1, 2, 3 ;
${UT}" "error:<source>:2:21: expected '}', got ';'
error:<source>:4:22: $UZ"
row U2 "a struct literal above its struct" "var p = P { 1, 2, 3 ;
${UF}${UT}" "error:<source>:1:21: expected '}', got ';'
error:<source>:4:22: $UZ"
row U3 "the named form" "${UF}var p: P = P { a: 1, b: 2, c: 3 ;
${UT}" "error:<source>:2:33: expected identifier, got ';'
error:<source>:4:22: $UZ"
row U4 "a generic's" "struct Bx<T> { v: T; n; }
var p = Bx<i64> { 1, 2 ;
${UT}" "error:<source>:2:24: expected '}', got ';'
error:<source>:4:22: $UZ"
row U5 "in parentheses" "${UF}var p = ((P { 1, 2, 3 ;
${UT}" "error:<source>:2:23: expected '}', got ';'
error:<source>:4:22: $UZ"
row U6 "a closure among the elements" "${UF}var p = P { 1, |x| { return x; }, 3 ;
${UT}" "error:<source>:2:37: expected '}', got ';'
error:<source>:4:22: $UZ"
row U7 "an array's list" "var p: i64[3] = { 1, 2, 3 ;
${UT}" "error:<source>:1:27: expected '}', got ';'
error:<source>:3:22: $UZ"
row U8 "an array's list after the first statement" "var k = 1;
k = 2;
var p: i64[3] = { 1, 2, 3 ;
fn g(): i64 { return zz; }
syscall(60, g());
" "error:<source>:3:27: expected '}', got ';'
error:<source>:4:22: $UZ"
row U9 "no ; either, a struct below" "${UF}var p = P { 1, 2, 3
${UT}" "error:<source>:3:1: expected ',' between struct literal elements
error:<source>:4:22: $UZ"
row U10 "a wrapped one in a fn" "${UF}fn f(): i64 { var p = (P { 1, 2, 3 ;
    var u = zz; return 0; }
${UT}" "error:<source>:2:36: expected '}', got ';'
error:<source>:3:13: $UZ
error:<source>:5:22: $UZ"
row U13 "one in a fn, a struct below the fn" "${UF}fn f(): i64 { if (1 == 1) { var p = P { 1, 2, 3 ; return p.a; } var h = |x| { return x; }; return 0; }
${UT}" "error:<source>:2:49: expected '}', got ';'
error:<source>:4:22: $UZ"
row U14 "one after the first statement, a fn above that names the struct below" "${UF}fn f(b: *Q): i64 { return b.a; }
var k = 1;
k = 2;
var p = P { 1, 2, 3 ;
struct Q { a; }
fn g(): i64 { return zz; }
syscall(60, g());
" "error:<source>:5:21: expected '}', got ';'
error:<source>:6:1: a \`struct\` declaration must come before the first top-level statement (line 4)
error:<source>:7:22: $UZ"
row U11 "a ) too many after a wrapped literal" "${UF}var p = (P { 1, 2, 3 }));
${UT}" "error:<source>:2:24: expected ';', got ')'
error:<source>:4:22: $UZ"
accept U12 "control: valid initializers over several lines" 'struct P {
    a;
    b;
    c;
}
var p = P {
    1,
    |x| {
        var t = x;
        return t + 1;
    },
    3,
};
var l: i64[3] = {
    4,
    if (1 == 1) { 5 } else { 6 },
    6
};
var h = |x| {
    var u = x;
    return u * 2;
};
struct Q { a; }
var q = (Q {
    7
});
fn g(): i64 { return p.a + p.c + l[1] + q.a; }
syscall(60, g());
' 16

# what stands below one, or beside it: no error but its own
UY="undefined variable 'yy' (missing include or enum?)"
UB='var p = P { 1, 2, 3 ; return 0; }'
UR='struct R { a; }
'
UE='syscall(60, 0);
'
UG='fn g(): i64 { return zz; }
syscall(60, g());
'
UC='const K = 5;
const J = K + 1;
fn g(): i64 { var a: i64[K]; return a[0] + J + zz; }
syscall(60, g());
'
UQ='struct Q { a; }
const K = 4;
fn g(q: *Q): i64 { return q.a + K + zz; }
syscall(60, 0);
'
UH='fn half(x: f64): f64 { return x; }
'
UT4='trait T4 { fn n(self): i64; }
impl T4 for R { fn n(self): i64 { return 1; } }
fn h<X: T4>(x: X): i64 { return x.n(); }
fn g(d: dyn T4): i64 { return d.n() + zz; }
'
UL='var k = 1;
k = 2;
'
rowa U15 "a const below it" "$UF"'var p = P { 1, 2, 3 ;
'"$UC" "error:<source>:2:21: expected '}', got ';'
error:<source>:5:48: $UZ"
rowa U16 "a const below a fn with one" "$UF"'fn f(): i64 { '"$UB"'
'"$UC" "error:<source>:2:35: expected '}', got ';'
error:<source>:5:48: $UZ"
row U17 "one in a method: the next method, a struct, an enum and a union below" "$UF""$UR"'impl R { fn m(self): i64 { '"$UB"'
fn m2(self): i64 { return 2; } }
struct Q { a; }
enum E { A; }
union V { a: i64; b: i64; }
fn g(q: *Q, v: *V): i64 { var r = R { 1 }; return q.a + v.b + A + r.m2() + zz; }
syscall(60, 0);
' "error:<source>:3:48: expected '}', got ';'
error:<source>:8:76: $UZ"
row U18 "one in an impl of a trait: its second method, a fn and a struct below" "$UF""$UR"'trait T { fn m(self): i64; fn m2(self): i64; }
impl T for R { fn m(self): i64 { '"$UB"'
fn m2(self): i64 { return 2; } }
fn h(): i64 { return zz; }
struct Q { a; }
fn g(q: *Q): i64 { return q.a + h(); }
syscall(60, 0);
' "error:<source>:4:54: expected '}', got ';'
error:<source>:6:22: $UZ"
row U19 "one in a trait's default body: a trait below, its bound and its dyn" "$UF""$UR"'trait T { fn m(self): i64 { '"$UB"' }
'"$UT4""$UE" "error:<source>:7:39: $UZ
error:<source>:3:49: expected '}', got ';'"
row U20 "a trait below it, its bound and its dyn" "$UF""$UR"'var p = P { 1, 2, 3 ;
'"$UT4""$UE" "error:<source>:3:21: expected '}', got ';'
error:<source>:7:39: $UZ"
row U21 "one in a closure initializer" "$UF"'var c = |x| { '"$UB"';
'"$UQ" "error:<source>:2:35: expected '}', got ';'
error:<source>:5:37: $UZ"
row U22 "the same over several lines" "$UF"'var c = |x| {
    var p = P { 1, 2, 3 ;
    return p.a;
};
'"$UQ" "error:<source>:3:25: expected '}', got ';'
error:<source>:8:37: $UZ"
row U23 "a literal in a literal, neither closed" "$UF"'struct S { p: P; n; }
fn f(): i64 { var s = S { P { 1, 2, 3 ; return 0; }
'"$UQ" "error:<source>:3:27: a struct literal is an initializer: declare \`var t: P = P { .. };\` and assign or pass t
error:<source>:3:39: unexpected ';'
error:<source>:6:37: $UZ"
row U24 "a literal assigned, refused where it stands" "$UF"'fn f(): i64 { var p = P { 1, 2, 3 }; p = P { 4, 5, 6 ; return p.a; }
'"$UQ" "error:<source>:2:42: a struct literal is an initializer: declare \`var t: P = P { .. };\` and assign or pass t
error:<source>:5:37: $UZ"
row U25 "a const's" 'const C = P { 1, 2, 3 ;
'"$UF""$UQ" "error:<source>:1:11: unknown name 'P' in a const context
error:<source>:5:37: $UZ"
row U26 "one in a generic no i64 instance compiles: the fns below are not in it" "$UF""$UR"'trait T { fn n(self): i64; }
impl T for R { fn n(self): i64 { return 1; } }
fn f<X: T>(x: X): i64 { '"$UB"'
fn h<X: T>(x: X): i64 { return x.n(); }
fn g(): i64 { var r = R { 1 }; return h(r) + zz; }
syscall(60, g());
' "error:<source>:7:46: $UZ
error:<source>:5:45: expected '}', got ';'"
rowa U27 "a pair fn below, called above its definition" 'include "lib/result.cyr"
'"$UF"'fn f(): i64 { '"$UB"'
fn qa(x) { var v = qb(x)?; return v; }
fn qb(x) { var v = mk(x)?; return Ok(v); }
fn mk(n) { if (n == 0) { return Err(1); } return Ok(n); }
var z = qa(5);
syscall(60, z + zz);
' "error:<source>:3:35: expected '}', got ';'
warning:<source>:4:28: \`qa\` returns a \`: stack\` pair on another path but a SINGLE value here — the tag is dropped, so the caller reads this value as its TAG. Return a variant of the same enum on this path: \`Err(x)\` for a Result, \`None()\` for an Option.
error:<source>:7:7: a \`: stack\` enum returns two values — bind both: \`var tag, val = f();\`
error:<source>:8:17: $UZ"
row U28 "a file below with a \`mod\` and a const of the same name" "$UF"'fn f(): i64 { '"$UB"'
include "tests/fixtures/mod_names/them.cyr"
const K = 2;
fn helper(): i64 { return zz; }
syscall(60, helper() + them_go() + K);
' "error:<source>:2:35: expected '}', got ';'
error:<source>:5:27: $UZ"
row U29 "the named form in a fn" "$UF"'fn f(): i64 { var p = P { a: 1, b: 2, c: 3 ;
    return yy; }
'"$UQ" "error:<source>:2:44: expected identifier, got ';'
error:<source>:3:12: $UY
error:<source>:6:37: $UZ"
row U30 "two in a row, the first with no \`;\` either" "$UF"'fn f(): i64 {
    var p = P { 1, 2, 3
    var q = P { 4, 5, 6 ;
    return yy;
}
'"$UQ" "error:<source>:4:5: expected ',' between struct literal elements
error:<source>:4:25: expected '}', got ';'
error:<source>:5:12: $UY
error:<source>:9:37: $UZ"
row U31 "an array's list with no \`;\`, a var below" 'var a: i64[3] = { 1, 2
var b = yy;
'"$UQ" "error:<source>:2:1: expected '}', got var
error:<source>:2:9: $UY
error:<source>:5:37: $UZ"
row U32 "the same after the first statement, a comma last" "$UL"'var a: i64[3] = { 1, 2,
var b = yy;
'"$UG" "error:<source>:4:1: expected '}', got var
error:<source>:4:9: $UY
error:<source>:5:22: $UZ"
row U33 "one in a closure in a fn, the next statement on its own line" "$UF"'fn f(): i64 { var c = |x| {
    var p = P { 1, 2, 3
    var q = x;
    return yy; };
    return xx; }
'"$UG" "error:<source>:4:5: expected ',' between struct literal elements
error:<source>:5:12: $UY
error:<source>:6:12: undefined variable 'xx' (missing include or enum?)
error:<source>:7:22: $UZ"
row U34 "one in a method of an impl after the first statement: its next method is known" "$UF""$UR""$UL"'impl R { fn n(self): i64 { '"$UB"'
fn n2(self): i64 { return 1; } }
fn g(): i64 { var r = R { 1 }; return r.n2() + zz; }
syscall(60, g());
' "error:<source>:5:1: an \`impl\` declaration must come before the first top-level statement (line 4)
error:<source>:7:48: $UZ"
row U35 "the next declaration on its line" "$UF"'var p = P { 1, 2, 3 var b = yy;
'"$UG" "error:<source>:2:21: expected ',' between struct literal elements
error:<source>:2:29: $UY
error:<source>:3:22: $UZ"
row U36 "the same in parentheses" "$UF"'var p = (P { 1, 2, 3 var b = yy;
'"$UG" "error:<source>:2:22: expected '}', got var
error:<source>:2:30: $UY
error:<source>:3:22: $UZ"
row U37 "a literal in a literal at the end of the file" "$UF"'struct S { p: P; n; }
var s = S { P { 1, 2, 3 ;
' "error:<source>:3:13: a struct literal is an initializer: declare \`var t: P = P { .. };\` and assign or pass t
error:<source>:3:25: unexpected ';'"
row U48 "no \`;\` either, a return below in a fn" "$UF"'fn f(): i64 { var p = P { 1, 2, 3
    return yy; }
'"$UQ" "error:<source>:3:5: expected ',' between struct literal elements
error:<source>:3:12: $UY
error:<source>:6:37: $UZ"
row U49 "a list, a struct with an error of its own below" 'var a: i64[3] = { 1, 2 ;
struct Q { a: Nope; }
'"$UG" "error:<source>:1:24: expected '}', got ';'
error:<source>:2:15: unknown type 'Nope' for struct field 'a'
error:<source>:3:22: $UZ"
row U50 "the same with no \`;\`" 'var a: i64[3] = { 1, 2
struct Q { a: Nope; }
'"$UG" "error:<source>:2:1: expected '}', got struct
error:<source>:2:15: unknown type 'Nope' for struct field 'a'
error:<source>:3:22: $UZ"
row U51 "two \`(\`s, a comma in a statement below" "$UF"'fn two() { return (1, 2); }
var x = 0;
var y = 0;
fn f(): i64 { var p = ((P { 1, 2, 3 ; return yy; }
x, y = two();
'"$UG" "error:<source>:5:37: expected '}', got ';'
error:<source>:5:46: $UY
error:<source>:7:22: $UZ"
row U52 "an if-expression's branch in a fn" 'fn f(): i64 { var x = if (1 == 1) { 3 ; return yy; }
'"$UQ" "error:<source>:1:39: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:1:48: $UY
error:<source>:4:37: $UZ"
row U53 "a zone global's \`else\`, a const below" 'var x = if (1 == 1) { 3 } elif (2 == 1) { 5 } else { 4 ;
'"$UQ" "error:<source>:1:56: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:4:37: $UZ"
row U54 "a const's branch" 'const C = if (1 == 1) { 3 ;
'"$UQ" "error:<source>:1:27: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:4:37: $UZ"
row U55 "control: refused branches that have their \`}\`, beside a literal with none" "$UF"'fn f(): i64 { var x = if (1 == 1) { return 1; } else { 2 }; var y = if (1 == 1) { 3; } else { 4 }; var p = P { 1, 2, 3 ; return yy; }
'"$UQ" "error:<source>:2:37: an if expression branch takes one expression, not a statement - an if statement runs statements
error:<source>:2:84: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:2:120: expected '}', got ';'
error:<source>:2:129: $UY
error:<source>:5:37: $UZ"
row U56 "an operand, a branch in a branch, a var below" 'fn f(): i64 { var x = 1 + if (1 == 1) { if (2 == 2) { 1
    var y = yy; return 0; }
'"$UQ" "error:<source>:2:5: an if expression branch holds one expression - this one goes on past it
error:<source>:2:13: $UY
error:<source>:5:37: $UZ"
row U57 "an assignment in one, a var below" 'fn f(): i64 { var x = 0; x = if (1 == 1) { x = 3
    var y = yy;
    return 0; }
'"$UQ" "error:<source>:1:44: an if expression branch holds a value, not an assignment
error:<source>:2:13: $UY
error:<source>:6:37: $UZ"
row U58 "an if statement beside an unclosed literal keeps its statements" "$UF"'var k = 1;
if (k == 1) { k = 2; k = 3; } elif (k == 2) { k = 4; k = 5; } else { k = 6; k = 7; }
fn f(x): i64 { switch (x) { case 1: if (x == 1) { x = 8; x = 9; } } var p = P { 1, 2, 3 ; return yy; }
'"$UG" "error:<source>:4:89: expected '}', got ';'
error:<source>:4:98: $UY
error:<source>:5:22: $UZ"
row U59 "a branch in a generic nothing calls, its value the type parameter's" "$UF"'fn f<T>(x: T): i64 { var v = if (x.a == 1) { x.b ; return 0; }
'"$UE" "error:<source>:2:50: an if expression branch holds one expression, without ';' - an if statement runs statements"
row U60 "a block with no \`}\` there" "$UF"'fn f<T>(x: T): i64 { var v = x.a; if (v == 1) { return 1; }
'"$UE" "error:<source>:3:16: expected '}', got end of file"
row U61 "a literal there, its element of a parameter's \`*T\`" "$UF"'fn f<T>(x: T, h: *T): i64 { var v = P { h[0] ; return x.a; }
'"$UE" "error:<source>:2:46: unexpected ';'"
row U62 "a literal returned there, which its reading says nothing of" "$UF"'fn f<T>(x: T): P { return P { x.a, 2 ; }
'"$UE" "error:<source>:2:38: expected '}', got ';'"
rowa U38 "a generic's pointer parameter, a variable of its name below" "$UF""$UH"'fn f<T>(q: *T, w): i64 { var s: f64 = q + half(1.0); '"$UB"'
fn h(): i64 { var q: i64 = 3; return q; }
'"$UG" "warning:<source>:3:52: integer arithmetic with an f64 right operand
error:<source>:3:74: expected '}', got ';'
error:<source>:5:22: $UZ"
rowa U39 "a generic's \`**i64\`, a \`**T\` of its name below" "$UF""$UH"'fn f<T>(x: T, pp: **i64): i64 { var s: f64 = **pp + half(1.0); '"$UB"'
fn h<T>(pp: **T): i64 { return 0; }
'"$UG" "warning:<source>:3:62: integer arithmetic with an f64 right operand
error:<source>:3:84: expected '}', got ';'
error:<source>:5:22: $UZ"
rowa U40 "a generic's variable, one of its name typed by T below" "$UF""$UH"'fn f<T>(x: T): i64 { var y = 5; var s: f64 = y + half(1.0); '"$UB"'
fn h<T>(x: T): i64 { var y: T = x; return 0; }
'"$UG" "warning:<source>:3:59: integer arithmetic with an f64 right operand
error:<source>:3:81: expected '}', got ';'
error:<source>:5:22: $UZ"
row U41 "a generic called with a number, a field read of its parameter's name below" "$UF"'fn f<T>(x: T): i64 { '"$UB"'
fn h(x: P): i64 { return x.a; }
fn g(): i64 { return f(1) + zz; }
syscall(60, g());
' "error:<source>:2:42: expected '}', got ';'
error:<source>:4:29: $UZ"
row U42 "a generic, a bounded struct in a generic below" "$UF""$UR"'trait T { fn n(self): i64; }
struct BB<X: T> { v: X; n; }
fn f<X>(x: X): i64 { '"$UB"'
fn h<X>(x: X): i64 { var b: BB<X>; return 0; }
fn g(): i64 { return f(1) + zz; }
syscall(60, g());
' "error:<source>:5:42: expected '}', got ';'
error:<source>:7:29: $UZ"
row U43 "a bounded generic, an unbounded one below" "$UF"'trait T { fn n(self): i64; }
fn f<X: T>(x: X): i64 { '"$UB"'
fn h<X>(x: X): i64 { return x.n(); }
'"$UG" "error:<source>:5:22: $UZ
error:<source>:3:45: expected '}', got ';'"
row U44 "a generic that returns a global's field, a closure below with the global's name" "$UF"'struct O { s: P; n; }
var go = 0;
var GP: *O = &go;
fn f<T>(x: T): T { if (1 == 1) { return GP.s; } '"$UB"'
fn h(o): i64 { var c = |GP| { return GP; }; return 0; }
fn g(): i64 { return f(1) + zz; }
syscall(60, g());
' "error:<source>:7:24: generic 'f' has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument
error:<source>:7:29: $UZ
error:<source>:5:69: expected '}', got ';'"
row U45 "a generic, a tuple of its T's name at top level below" "$UF"'fn f<T>(x: T): i64 { '"$UB"'
var tt: (T, i64) = (1, 2);
'"$UG" "error:<source>:2:42: expected '}', got ';'
error:<source>:3:10: unknown type 'T' as a tuple element
error:<source>:4:22: $UZ"
rowa U46 "a closure's mixed returns below: the fn it is in" 'include "lib/result.cyr"
'"$UF"'fn f(): i64 { '"$UB"'
fn h(n) { var k = |x| { if (x == 0) { return Err(1); } return 5; }; return 5; }
'"$UG" "error:<source>:3:35: expected '}', got ';'
warning:<source>:4:56: a closure in \`h\` returns a \`: stack\` pair on another path but a SINGLE value here — the tag is dropped, so the caller reads this value as its TAG. Return a variant of the same enum on this path: \`Err(x)\` for a Result, \`None()\` for an Option.
error:<source>:5:22: $UZ"
if [ -n "$CXCC" ]; then   # every other backend suspends one, so a false refusal of f is cx's to show
    L0=$LEGS; LEGS=cx; CYRIUS_ASYNC=1; export CYRIUS_ASYNC
    row U47 "an async fn, one that awaits below" 'include "lib/alloc.cyr"
include "lib/async.cyr"
'"$UF"'async fn f(): i64 { '"$UB"'
async fn h(): i64 { return 1; }
async fn g(): i64 { var v = await h(); return v + zz; }
syscall(60, 0);
' "error:<source>:4:41: expected '}', got ';'
error:<source>:6:21: \`async fn\` mid-body suspend is not supported here (the cx backend has no coroutine frame yet)
error:<source>:6:51: $UZ"
    LEGS=$L0; unset CYRIUS_ASYNC
fi

# ---- I: the resync at a declaration (`_sync_kw_at`, src/common/util.cyr)
row I1 "an impl after a late statement's error" 'struct R { a; }
trait T { fn n(self): i64; }
'"$UL"'var p = 1 + ;
impl T for R { fn n(self): i64 { return 1; } }
'"$UG" "error:<source>:5:13: unexpected ';'
error:<source>:6:1: an \`impl\` declaration must come before the first top-level statement (line 4)
error:<source>:7:22: $UZ"
row I2 "a trait" "$UL"'var p = 1 + ;
trait T { fn n(self): i64; }
'"$UG" "error:<source>:3:13: unexpected ';'
error:<source>:4:1: a \`trait\` declaration must come before the first top-level statement (line 2)
error:<source>:5:22: $UZ"
row I3 "a union" "$UL"'var p = 1 + ;
union V { a: i64; }
'"$UG" "error:<source>:3:13: unexpected ';'
error:<source>:4:1: a \`union\` declaration must come before the first top-level statement (line 2)
error:<source>:5:22: $UZ"
row I5 "control: a union where the statement's \`;\` belongs is one error" 'fn f(): i64 { var a = 5 union; return yy; }
'"$UG" "error:<source>:1:25: expected ';', got union
error:<source>:1:39: $UY
error:<source>:2:22: $UZ"
row I6 "an impl on the line of the error" 'struct R { a; }
trait T { fn n(self): i64; }
'"$UL"'var p = 1 + ; impl T for R { fn n(self): i64 { return 1; } }
'"$UG" "error:<source>:5:13: unexpected ';'
error:<source>:5:15: an \`impl\` declaration must come before the first top-level statement (line 4)
error:<source>:6:22: $UZ"
row I7 "an impl after a \`do\` loop's open \`(\`, on its line" 'struct R { a; }
trait T { fn n(self): i64; }
'"$UL"'do { k = 0; } while (k > 0 ; impl T for R { fn n(self): i64 { return 1; } }
'"$UG" "error:<source>:5:28: expected ')', got ';'
error:<source>:5:30: an \`impl\` declaration must come before the first top-level statement (line 4)
error:<source>:6:22: $UZ"
row I8 "a trait after a statement with no \`;\`" "$UL"'var p = 1 2
trait T { fn n(self): i64; }
'"$UG" "error:<source>:3:11: expected ';', got number 2
error:<source>:4:1: a \`trait\` declaration must come before the first top-level statement (line 2)
error:<source>:5:22: $UZ"
row I4 "control: an error in a \`: union\` enum's list, and one in an impl's header" 'enum E: union { A(i64; B; }
struct R { a; }
impl R 5 { fn n(self): i64 { return 1; } }
'"$UG" "error:<source>:1:22: expected ')', got ';'
error:<source>:3:8: expected '{' (an inherent \`impl Type {\`) or 'for' (\`impl Trait for Type {\`)
error:<source>:4:22: $UZ"

# ---- C: a const's open `(` (`_cst_skip_decl`)
row C3 "an open \`(\`" 'const C = (1 ;
const K = 2;
var b = yy;
'"$UG" "error:<source>:1:14: expected ')', got ';'
error:<source>:3:9: $UY
error:<source>:4:22: $UZ"
row C4 "an open \`(\` and no \`;\`" 'const C = (1 + 2
const K = 2;
var b = yy;
'"$UG" "error:<source>:2:1: expected ')', got const
error:<source>:3:9: $UY
error:<source>:4:22: $UZ"

# ---- N: an open `(` (`_paren_step`, `_tup_unclosed`, src/frontend/parse/expr/wide.cyr)
row N1 "two open, the next statement an if" 'fn f(): i64 {
    var p = ((1 + 2;
    if (p == 3) { return yy; }
    return xx;
}
'"$UG" "error:<source>:2:20: expected ')', got ';'
error:<source>:3:26: $UY
error:<source>:4:12: undefined variable 'xx' (missing include or enum?)
error:<source>:6:22: $UZ"
row N2 "an if's condition" 'fn f(): i64 {
    if ((1 == 1 { return yy; }
    return xx;
}
'"$UG" "error:<source>:2:17: expected ')', got '{'
error:<source>:2:26: $UY
error:<source>:3:12: undefined variable 'xx' (missing include or enum?)
error:<source>:5:22: $UZ"
row N3 "a tuple's, a var with no type" 'fn f(): i64 {
    var t = (1, 2;
    return yy;
}
'"$UG" "error:<source>:2:18: expected ')', got ';'
error:<source>:3:12: $UY
error:<source>:5:22: $UZ"
row N4 "a tuple's, assigned (the compiler never ended)" 'fn f(): i64 {
    var t: (i64, i64) = (1, 2);
    t = (1, 2;
    return yy;
}
'"$UG" "error:<source>:3:14: expected ')', got ';'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row N5 "a tuple global's, a destructure below" 'var t: (i64, i64) = (1, 2;
fn two() { return (1, 2); }
fn f(): i64 { var a, b = two(); return a + b + yy; }
'"$UG" "error:<source>:1:26: expected ')', got ';'
error:<source>:3:48: $UY
error:<source>:4:22: $UZ"
row N6 "a tuple global's with no \`;\` either" 'var t: (i64, i64) = (1, 2
fn f(): i64 { return yy; }
'"$UG" "error:<source>:2:1: expected ')', got fn
error:<source>:2:22: $UY
error:<source>:3:22: $UZ"
row N7 "an open \`(\` over no tuple, a destructure below" 'fn two() { return (1, 2); }
fn f(): i64 {
    var p = (1 + 2;
    var a, b = two();
    return yy;
}
'"$UG" "error:<source>:3:19: expected ')', got ';'
error:<source>:5:12: $UY
error:<source>:7:22: $UZ"

# ---- Q H J L O: 6.8.4, each with two more statements' own errors (`yy`, `zz`) below the one it is about
UGF='fn g(): i64 { return zz; }
syscall(60, f() + g());
'
row Q1 "no value, then a block" 'fn f(): i64 {
    var q = 2;
    var y = ; { q = yy; }
    return q;
}
'"$UGF" "error:<source>:3:13: unexpected ';'
error:<source>:3:21: $UY
error:<source>:6:22: $UZ"
row Q2 "no value, then a statement" 'fn f(): i64 {
    var q = 2;
    q = ;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:9: unexpected ';'
error:<source>:4:9: $UY
error:<source>:7:22: $UZ"
row Q3 "a call with no \`)\`, then a statement" 'fn f(): i64 {
    var q = 2;
    q = h(q ;
    q = yy;
    return q;
}
fn h(a): i64 { return a; }
'"$UGF" "error:<source>:3:13: expected ')', got ';'
error:<source>:4:9: $UY
error:<source>:8:22: $UZ"
row Q4 "a const, a builtin store and a deref store" 'fn f(): i64 {
    var q = 2;
    const c = ; { q = yy; }
    store64(&q, ; { q = yy; }
    var p = &q;
    *p = ; { q = yy; }
    return q;
}
'"$UGF" "error:<source>:3:15: not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic
error:<source>:3:23: $UY
error:<source>:4:17: unexpected ';'
error:<source>:4:25: $UY
error:<source>:6:10: unexpected ';'
error:<source>:6:18: $UY
error:<source>:9:22: $UZ"
row Q5 "a literal with no \`}\`, then a statement" 'struct P { a; b; }
fn f(): i64 {
    var q = 2;
    var p = P { 1, 2;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:4:21: expected '}', got ';'
error:<source>:5:9: $UY
error:<source>:8:22: $UZ"
row Q6 "control: a \`;\` for a \`,\` among arguments is one error" 'fn h(a, b): i64 { return a + b; }
fn f(): i64 {
    var q = 2;
    h(q; q);
    q = yy;
    return q;
}
'"$UGF" "error:<source>:4:8: expected ')', got ';'
error:<source>:5:9: $UY
error:<source>:8:22: $UZ"
row Q7 "control: a \`;\` for an operand is one error" 'fn f(): i64 {
    var q = 2;
    q = ; + 2;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:9: unexpected ';'
error:<source>:4:9: $UY
error:<source>:7:22: $UZ"
row Q8 "a \`;\` in a header before the \`{\`" 'fn f(): i64 {
    var q = 2;
    match (q; { 1 => { q = 3; } }
    return yy;
}
'"$UGF" "error:<source>:3:13: expected ')', got ';'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row H1 "an arm with no brace, the next arm and what follows" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 => q = 5; _ => { q = yy; } }
    return yy;
}
'"$UGF" "error:<source>:3:22: expected '{', got identifier 'q'
error:<source>:3:40: $UY
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row H2 "the default with none" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 => { q = 5; } _ => return yy; }
    return q;
}
'"$UGF" "error:<source>:3:38: expected '{', got return
error:<source>:3:45: $UY
error:<source>:6:22: $UZ"
row H3 "no \`=>\`, and half of one" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 { q = 1 +; } 3 = { q = yy; } _ { q = yy; } }
    return q;
}
'"$UGF" "error:<source>:3:19: expected '=', got '{'
error:<source>:3:28: unexpected ';'
error:<source>:3:36: expected '>', got '{'
error:<source>:3:42: $UY
error:<source>:3:50: expected '=', got '{'
error:<source>:3:56: $UY
error:<source>:6:22: $UZ"
row H4 "a token before the \`=>\`" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 3 => { q = yy; } 4 5 => q = yy; _ => { q = yy; } }
    return q;
}
'"$UGF" "error:<source>:3:19: expected '=', got number 3
error:<source>:3:30: $UY
error:<source>:3:38: expected '=', got number 5
error:<source>:3:47: $UY
error:<source>:3:62: $UY
error:<source>:6:22: $UZ"
row H5 "a payload's arm with no brace" 'enum E: union { V(i64); W(i64); }
fn f(): i64 {
    var q = 2;
    var e: E = V(3);
    match e { V(x) => q = x; W(y) => { q = y + yy; } }
    return q;
}
'"$UGF" "error:<source>:5:23: expected '{', got identifier 'q'
error:<source>:5:48: $UY
error:<source>:8:22: $UZ"
row H6 "an arm with no body at all" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 => }
    return yy;
}
'"$UGF" "error:<source>:3:22: expected '{', got '}'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
UGY='    var y = q;
    return y;
}
'"$UGF"
row H7 "\`->\` for the \`=>\`: the arm has its braces" 'fn f(): i64 {
    var q = 2;
    match (q) { 1 => { q = 5; } _ -> { q = yy; } }
'"$UGY" "error:<source>:3:35: expected '=', got '-'
error:<source>:3:44: $UY
error:<source>:7:22: $UZ"
row H8 "\`:\` for it, before a \`{\` and before a statement" 'fn f(): i64 {
    var q = 2;
    match (q) { 1: { q = yy; } 2: q = 3; 3 => { q = yy; } _ : { q = yy; } }
    match (q) { 1: if (q) { q = 3; } else { q = yy; } 2: q = 3; }
'"$UGY" "error:<source>:3:18: expected '=', got ':'
error:<source>:3:26: $UY
error:<source>:3:33: expected '=', got ':'
error:<source>:3:53: $UY
error:<source>:3:61: expected '=', got ':'
error:<source>:3:69: $UY
error:<source>:4:18: expected '=', got ':'
error:<source>:4:49: $UY
error:<source>:4:56: expected '=', got ':'
error:<source>:8:22: $UZ"
row H9 "\`=> =>\`, \`>=\`, a \`,\`" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 => => { q = yy; } 3 , { q = yy; } _ >= { q = yy; } }
'"$UGY" "error:<source>:3:22: expected '{', got '='
error:<source>:3:31: $UY
error:<source>:3:39: expected '=', got ','
error:<source>:3:47: $UY
error:<source>:3:55: expected '=', got '>='
error:<source>:3:64: $UY
error:<source>:7:22: $UZ"
row H10 "\`case 1: {\`, \`else {\`, \`default: {\`" 'fn f(): i64 {
    var q = 2;
    match (q) { case 1: { q = yy; } else { q = yy; } default: { q = yy; } }
'"$UGY" "error:<source>:3:17: unexpected case
error:<source>:3:31: $UY
error:<source>:3:37: unexpected else
error:<source>:3:48: $UY
error:<source>:3:54: unexpected default
error:<source>:3:69: $UY
error:<source>:7:22: $UZ"
row H11 "a guard: \`_ if (q) -> {\`, \`_ if (q) {\`" 'fn f(): i64 {
    var q = 2;
    match (q) { _ if (q) -> { q = yy; } _ if (q) { q = yy; } }
'"$UGY" "error:<source>:3:19: expected '=', got if
error:<source>:3:35: $UY
error:<source>:3:43: expected '=', got if
error:<source>:3:56: $UY
error:<source>:7:22: $UZ"
row H12 "a one-statement arm refused inside itself, then \`3 =>\`" 'fn f(): i64 {
    var q = 2;
    match (q) { 2 => q = ; 3 => { q = yy; } }
'"$UGY" "error:<source>:3:22: expected '{', got identifier 'q'
error:<source>:3:26: unexpected ';'
error:<source>:3:39: $UY
error:<source>:7:22: $UZ"
row H13 "a match with no \`}\`, the statements after it" 'fn f(): i64 {
    var q = 2;
    match (q) { 1 => { q = 5; } _ => { q = 1; }
    var y = q;
    var b = yy;
    while (y > 100) { y = y - 1; }
    if (y == 2) { y = 3; }
    return y;
}
'"$UGF" "error:<source>:4:5: expected '}', got var
error:<source>:5:13: $UY
error:<source>:10:22: $UZ"
row H14 "... its last arm with none" 'fn f(): i64 {
    var q = 2;
    match (q) { 1 => { q = 5; } _ => { q = 1; }
    for (var i = 0; i < 2; i = i + 1) { q = yy; }
    return q;
}
'"$UGF" "error:<source>:4:5: expected '}', got for
error:<source>:4:45: $UY
error:<source>:7:22: $UZ"
row H15 "... an if statement first, with an else, and the fn's last" 'fn f(): i64 {
    var q = 2;
    match (q) { 1 => { q = 5; }
    if (q == 2) { q = 3; } else { q = 4; }
    q = yy;
    return q;
}
fn h(q: i64): i64 {
    match (q) { 1 => { q = 5; }
    if (q == 2) { return 3; }
}
'"$UGF" "error:<source>:4:5: expected '}', got if
error:<source>:5:9: $UY
error:<source>:10:5: expected '}', got if
error:<source>:12:22: $UZ"
row H16 "... an assignment, and a call" 'fn f(): i64 { var q = 2;
    match (q) { 1 => { q = 5; }
    q = if (q) { 1 } else { 2 };
    q = yy;
    return q;
}
fn h(q: i64): i64 {
    match (q) { 1 => { q = 5; }
    f();
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:5: expected '}', got identifier 'q'
error:<source>:4:9: $UY
error:<source>:9:5: expected '}', got identifier 'f'
error:<source>:10:9: $UY
error:<source>:13:22: $UZ"
row H17 "... a block, a defer" 'fn f(): i64 { var q = 2;
    match (q) { 1 => { q = 5; }
    { q = 3; }
    q = yy;
    return q;
}
fn h(q: i64): i64 {
    match (q) { 1 => { q = 5; }
    defer { q = 3; }
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:5: expected '}', got '{'
error:<source>:4:9: $UY
error:<source>:9:5: expected '}', got defer
error:<source>:10:9: $UY
error:<source>:13:22: $UZ"
row H18 "control: arms with values, a \`{\` open elsewhere" 'fn f(): i64 { var q = 2;
    match (q) { if (q) { 1 } else { 2 } => { q = 5; } f() => { q = yy; } 3 : { q = 6; } _ => { q = 1; } }
    return q;
}
fn g(): i64 { if (1 == 1) { return zz; }
' "error:<source>:2:68: $UY
error:<source>:2:76: expected '=', got ':'
error:<source>:5:36: $UZ
error:<source>:5:41: expected '}', got end of file"
row H19 "control: a statement in a match with its \`}\`" 'fn f(): i64 { var q = 2;
    match (q) { 1 => { q = 5; } var y = 2; _ => { q = yy; } }
    return q;
}
'"$UGF" "error:<source>:2:33: unexpected var
error:<source>:2:55: $UY
error:<source>:5:22: $UZ"
row J1 "an if with no body before the \`}\`" 'fn f(): i64 {
    var q = 2;
    { if (q) }
    return yy;
}
'"$UGF" "error:<source>:3:14: expected '{', got '}'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row J2 "... an else, a while, the two for loops" 'fn f(): i64 {
    var q = 2;
    { if (q) { } else }
    { while (q) }
    { for (var i = 0; i < 2; i = i + 1) }
    { for i in 0..2 }
    return yy;
}
'"$UGF" "error:<source>:3:23: expected '{', got '}'
error:<source>:4:17: expected '{', got '}'
error:<source>:5:41: expected '{', got '}'
error:<source>:6:21: expected '{', got '}'
error:<source>:7:12: $UY
error:<source>:9:22: $UZ"
row J3 "... a do: once" 'fn f(): i64 {
    var q = 2;
    { do }
    return yy;
}
'"$UGF" "error:<source>:3:10: expected '{', got '}'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row J4 "... the last statement of a fn" 'fn f(): i64 { var q = 2; if (q) }
'"$UGF" "error:<source>:1:33: expected '{', got '}'
error:<source>:2:22: $UZ"
row W1 "a const with an if value, refused in a branch and in the condition" 'fn f(): i64 {
    var q = 2;
    const K = if (1 == 1) { q } else { 2 };
    q = yy;
    const M = 1 + if (q == 1) { 1 } elif (1) { 3 } else { 2 };
    q = yy;
    const N = if (1 == 1) { 1 ; } else { 2 };
    return yy;
}
'"$UGF" "error:<source>:3:29: 'q' is a variable - a const context takes only constants
error:<source>:4:9: $UY
error:<source>:5:23: 'q' is a variable - a const context takes only constants
error:<source>:6:9: $UY
error:<source>:7:31: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:8:12: $UY
error:<source>:10:22: $UZ"
row W2 "an array's size" 'fn f(): i64 {
    var q = 2;
    var a: i64[if (1 == 1) { q } else { 2 }];
    q = yy;
    var b[8 * if (1 == 1) { } else { 2 }];
    return yy;
}
'"$UGF" "error:<source>:3:30: 'q' is a variable - a const context takes only constants
error:<source>:4:9: $UY
error:<source>:5:29: an if expression branch needs a value
error:<source>:6:12: $UY
error:<source>:8:22: $UZ"
row W3 "an #assert" 'fn f(): i64 {
    var q = 2;
    #assert if (1 == 1) { return 1; } else { 2 }, "m";
    q = yy;
    #assert if (1 == 1) { 1 ; } else { 2 };
    return yy;
}
'"$UGF" "error:<source>:3:27: an if expression branch takes one expression, not a statement - an if statement runs statements
error:<source>:4:9: $UY
error:<source>:5:29: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:6:12: $UY
error:<source>:8:22: $UZ"
row W4 "a stack array's: a number alone" 'fn f(): i64 {
    var q = 2;
    stack var a[if (1 == 1) { 8 } else { 2 }];
    return yy;
}
'"$UGF" "error:<source>:3:17: expected number, got if
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row W5 "control: one that runs into the next statement, and an array's in an open \`(\`" 'fn f(): i64 {
    var q = 2;
    const K = q +
    if (q) { q = yy; }
    var a: i64[(q ];
    if (q) { q = yy; }
    return q;
}
'"$UGF" "error:<source>:3:15: 'q' is a variable - a const context takes only constants
error:<source>:4:18: $UY
error:<source>:5:17: 'q' is a variable - a const context takes only constants
error:<source>:6:18: $UY
error:<source>:9:22: $UZ"
row W6 "a \`;\` in an if value of an array's list, and of a fn-local one" 'var GA: i64[2] = { if (1 == 1) { 1 ; } else { 2 }, 1 };
var GB: i64[2] = { yy, 1 };
fn f(): i64 {
    var a: i64[2] = { if (1 == 1) { 1 ; } else { 2 }, 1 };
    return zz;
}
syscall(60, f());
' "error:<source>:1:36: an if expression branch holds one expression, without ';' - an if statement runs statements
error:<source>:2:20: unknown name 'yy' in a const context
error:<source>:4:19: an array initializer is allowed only at module scope: a fn-local array takes no list; assign its elements
error:<source>:5:12: $UZ"
row W7 "control: a list and a branch in it with no \`}\`" 'fn f(): i64 {
    var a: i64[2] = { if (1 == 1) { 1 ;
    return yy;
}
'"$UGF" "error:<source>:2:19: an array initializer is allowed only at module scope: a fn-local array takes no list; assign its elements
error:<source>:2:39: expected '}', got ';'
error:<source>:3:12: $UY
error:<source>:5:22: $UZ"
row X1 "an if value's head with more in it, or less" 'fn f(): i64 {
    var q = 2;
    var k = if (q 5) { 1 } else { 2 };
    q = yy;
    k = 1 + if (q) { 1 } elif (q 5) { 3 } else { 2 };
    q = yy;
    return if (q +) { 1 } else { 2 };
}
'"$UGF" "error:<source>:3:19: expected ')', got number 5
error:<source>:4:9: $UY
error:<source>:5:34: expected ')', got number 5
error:<source>:6:9: $UY
error:<source>:7:19: unexpected ')'
error:<source>:9:22: $UZ"
row X2 "a for's condition, and its step" 'fn f(): i64 {
    var q = 2;
    for (q = 1; q < 2 5; q = q + 1) { q = yy; }
    { q = yy; }
    for (q = 1; q < 2; q = q +) { q = yy; }
    { q = yy; }
    return q;
}
'"$UGF" "error:<source>:3:23: expected ';', got number 5
error:<source>:3:43: $UY
error:<source>:4:11: $UY
error:<source>:5:31: unexpected ')'
error:<source>:5:39: $UY
error:<source>:6:11: $UY
error:<source>:9:22: $UZ"
row X3 "a match and a switch as a value" 'fn f(): i64 {
    var q = 2;
    var v = match (q) { 1 => { 2 } _ => { 3 } };
    q = yy;
    if (1 + switch (q) { case 1: 2; default: 3; }) { q = yy; }
    return match q { 1 => 2, _ => 3 };
}
'"$UGF" "error:<source>:3:13: unexpected match
error:<source>:4:9: $UY
error:<source>:5:13: unexpected switch
error:<source>:5:58: $UY
error:<source>:6:12: unexpected match
error:<source>:8:22: $UZ"
row X4 "control: a value missing before a match statement" 'fn f(): i64 {
    var q = 2;
    q = 1 +
    match (q) { 1 => { q = yy; } _ => { q = 3; } }
    return q;
}
'"$UGF" "error:<source>:4:5: unexpected match
error:<source>:4:28: $UY
error:<source>:7:22: $UZ"
row X5 "a for's header with a \`(\` left open" 'fn f(q: i64): i64 {
    for (q = 1; q < 2; q = f(q) { q = yy; }
    { q = yy; }
    for (var i = 0; i < 3; i = i + 1 { q = yy; }
    return q;
}
fn g(): i64 { return zz; }
syscall(60, f(1) + g());
' "error:<source>:2:33: expected ')', got '{'
error:<source>:2:39: $UY
error:<source>:3:11: $UY
error:<source>:4:38: expected ')', got '{'
error:<source>:4:44: $UY
error:<source>:7:22: $UZ"
row X6 "... and no brace" 'fn f(q: i64): i64 {
    for (q = 1; q < 2; q = q + 1 q = 3;
    q = yy;
    return q;
}
fn g(): i64 { return zz; }
syscall(60, f(1) + g());
' "error:<source>:2:34: expected ')', got identifier 'q'
error:<source>:3:9: $UY
error:<source>:6:22: $UZ"
accept X7 "control: an if value in a condition and a step" 'fn f(q: i64): i64 {
    for (q = 1; q < if (q) { 5 } else { 2 }; q = (q + 1) * if (q > 100) { 3 } else { 1 }) { q = q + 0; }
    return q;
}
syscall(60, f(1));
' 5
row L1 "an array with no \`]\`, then a statement" 'fn f(): i64 {
    var q = 2;
    var b[3 ;
    q = yy;
    var c: i64[3 ; { q = yy; }
    return q;
}
'"$UGF" "error:<source>:3:13: expected ']', got ';'
error:<source>:4:9: $UY
error:<source>:5:18: expected ']', got ';'
error:<source>:5:26: $UY
error:<source>:8:22: $UZ"
row L2 "a stack array with no \`]\`, no size, no brackets" 'fn f(): i64 {
    var q = 2;
    stack var b[8 ;
    q = yy;
    stack var c[ ;
    q = yy;
    stack var d;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:19: expected ']', got ';'
error:<source>:4:9: $UY
error:<source>:5:18: expected number, got ';'
error:<source>:6:9: $UY
error:<source>:7:16: expected '[', got ';'
error:<source>:8:9: $UY
error:<source>:11:22: $UZ"
row L3 "a subscript with no \`]\`: read, stored, in a call" 'fn f(q: i64, h: *i64): i64 {
    q = h[0 ;
    q = yy;
    h[0 = 5;
    q = yy;
    q = h[h[0 + 1];
    { q = yy; }
    return q;
}
fn g(): i64 { return zz; }
syscall(60, f(1, 0) + g());
' "error:<source>:2:13: expected ']', got ';'
error:<source>:3:9: $UY
error:<source>:4:9: expected ']', got '='
error:<source>:5:9: $UY
error:<source>:6:19: expected ']', got ';'
error:<source>:7:11: $UY
error:<source>:10:22: $UZ"
row O1 "no \`=\` and an open \`(\`" 'fn f(): i64 {
    var q = 2;
    q is ((
    return yy;
}
'"$UGF" "error:<source>:3:7: expected '=', got identifier 'is'
error:<source>:4:12: $UY
error:<source>:6:22: $UZ"
row O2 "... then a statement with no keyword" 'fn f(): i64 {
    var q = 2;
    q is (q ;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:7: expected '=', got identifier 'is'
error:<source>:4:9: $UY
error:<source>:7:22: $UZ"
row O3 "control: a \`;\` in parentheses closed after it" 'fn f(): i64 {
    var q = 2;
    q is (q; q) + 3;
    q = yy;
    return q;
}
'"$UGF" "error:<source>:3:7: expected '=', got identifier 'is'
error:<source>:4:9: $UY
error:<source>:7:22: $UZ"

# The corpus floor: 208 rows on four legs and one on aarch64 (CLAUDE.md: every gate carries one). A row or a leg lost reads RED.
[ $((pass + fail)) -ge 833 ] || bad "floor: $((pass + fail)) row-legs ran (floor 833) - rows or legs were lost"
echo "$G: $pass passed, $fail failed (legs: $LEGS)"
[ "$fail" -eq 0 ] || exit 1
exit 0
