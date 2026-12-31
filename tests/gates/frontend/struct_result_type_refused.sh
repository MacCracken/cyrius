#!/bin/sh
# Gate: a struct RESULT is type-checked against its struct destination (6.6.11).
#
# THE DEFECTS (measured at 6.6.10, x86_64 Linux — every refusal row below compiled rc 0):
#
#   L4  A struct result of 8 B or less from a METHOD or an OVERLOADED OPERATOR was never compared
#       with its destination: `h.o = y.same()`, `h.o = y + y`, `var z: Odd = y.same()`,
#       `var z: Odd = y + y`, `h.p = y.mq()`, `var z: P8 = y.mq()` stored an Od2 / Q8 into an
#       Odd / P8 silently, and `z = y.same()` drew only "assigning non-pointer to typed pointer".
#       Root cause: `_sc_post` (src/frontend/parse/fn/call_agg.cyr) returned before recording a result of
#       class 0, so no destination had a sid to compare (and the scalar operator dispatch never
#       called it). Fixed by recording it with `_sc_tmp = -3` (`_sc_post_small`). An exact-
#       register (1/2/4/8 B) struct FIELD skipped every check, the free call `h.p = mkq8()` too:
#       `_fsc_src` (src/frontend/parse/decl/field.cyr) returned 0 before its call and expression arms.
#   L5  A struct destination ASSIGNED from a FREE call returning a DIFFERENT struct stored one
#       word: `p = mkq()` (24 B), `p = mkr()` (16 B), `z = mkod2()` (3 B), generic `s = mk(r.n)`
#       (the scalar field infers T = i64, so the call reaches Box<i64>, not Box<Pt>). The
#       declarations `var z: Odd = mkod2()` and `var s: Box<Pt> = mk(r.n)` were not refused by
#       name either — only the retptr / rax:rdx receives compared the sid. Root cause:
#       `_try_struct_call_assign` (src/frontend/parse/assign.cyr) exited at `cls == 0`, `n <= 1` and
#       the sid test with `return 0` = the scalar store.
#       At TOP LEVEL the same mismatch compiled clean at 9-16 B too (`var GZ: Pt = mkr()`,
#       `= GQ.mr()`: no frame, so no receive compared the sid; the binary SIGSEGV'd reading GZ.x),
#       and the LEADING declaration block — replayed by EMIT_GVAR_INITS, not PARSE_VAR — checked
#       nothing at any size. Fixed in `_scv_call_check` (9-16 B at top level),
#       `_sc_global_mismatch` (-3 and -1) and `_gvi_ann` / `_gvi_expr` (the leading block).
#       (6.6.11's rows read `mk(r.v)`, the inline Pt field, which inferred i64 then; since 6.7.17 a struct-typed field
#       binds its struct — the user's D2, 2026-10-22 — so `mk(r.v)` reaches Box<Pt> and is accepted: AGa / DGa, its
#       value 7. The tree before D2 (3e8756f2a) -> RED AGa DGa, refused "a different struct type".)
#   L1  (refusal half) `var p: Pt = h.q` / `p = h.q` from a field of a DIFFERENT struct type
#       SIGSEGV'd / copied a word; now a named refusal like every other struct copy.
#
# Refusal rows are checked on the MESSAGE (and that no binary was written), so a row cannot pass
# on an unrelated syntax error. Acceptance rows (same types) are checked against the literal exit
# code AND a CONTROL program that builds the same value field by field (every row, K1-K11: the
# control declares the same struct, assigns each field, and returns the same expression), so an
# acceptance cannot pass by the result path alone.
#
# MUTATION LEDGER (6.6.11, each mutant rebuilt from the fixed tree with the one change):
#   base 6.6.10 build/cycc                                -> RED, 28 of 30 refusal rows + K1
#                                                            (D16 / D24 were already refused)
#   `_sc_post_small` returns before recording              -> RED F3m F3o F8m A3m A8m D3m D3o D8m G3m L3m
#   `_pcmpe_struct_assign`'s type test removed             -> RED A3m A8m A16m
#   `_sca_mismatch` returns 0                              -> RED A3c A16 A24 AG
#   `_scv_call_check` returns 0                            -> RED D3c D8c G16c L3c L16c
#   `_scv_call_check` skips > 8 B at top level too         -> RED G16c L16c
#   `_sc_global_mismatch` checks only -3 (not 9-16 B, -1)  -> RED G16m L16m
#   `_gvi_expr` = a bare PCMPE (no leading-block check)    -> RED L3c L3m L16c L16m
#   `_gvi_ann` never reports the struct annotation         -> RED L3c L3m L16c L16m
#   `_fsc_src` keeps its exact-register `return 0`         -> RED F8m F8c
#   `_fla_arm` never arms                                  -> RED FLd FLa FL8 FL3 (and acceptance K1)
#   `_gen_decl_check` returns 0                            -> RED DG
#   real tree                                              -> GREEN
#
# Z (6.7.9) — THE SAME STRUCT, NO FRAME, IN THE DECLARATION ZONE. A whole METHOD or OPERATOR result
# of 9-16 B (rax:rdx) into a global of the SAME struct before the first top-level statement —
# `var G2: Q = Q0.mk();`, a generic method, `(Q0.mk())`, `Q0 + Q1` — compiled clean (rc 0, no
# diagnostic) on 6.7.0-6.7.8 and SIGSEGV'd at the first `G2.a`: the replay (`_gvi_expr`) ran only
# the type half of PARSE_VAR's top-level check and stored rax, the struct's first WORD, as the
# address of the inline G2. The free call and the same line after a statement were refused by
# name; now the zone is too (`_sc_global_pair`, src/frontend/parse/fn/call_agg.cyr — the struct half of
# `_sc_global_receive`, shared; 6.7.8's dyn-only `_gvi_dyn_mcall` is subsumed and removed). Each
# refusal is exactly ONE error line: a line refused INSIDE its initialiser (an operand, an argument)
# is not refused again for its result (`_scv_err`, set by `_scv_disarm`). Filed: docs/development/issues/
# 2026-10-10-zone-global-from-method-struct-call-crashes.md (Z1 is its repro verbatim).
#   6.7.8 build/cycc / the 6.7.9 tree before the bite      -> RED Z1 Z3 Z4 Z5 (BUILT), Z11 Z12 Z13 (2 error lines)
#   `_gvi_expr` back on `_sc_global_mismatch` alone        -> RED Z1 Z3 Z4 Z5 (and dyn_checked C9b)
#   `_sc_global_pair` without its `_sc_whole` -1 test      -> RED Z1 Z3 Z4 Z5 Z8 (and dyn_checked C9a C9b)
#   `_sc_global_pair` without its `_scv_err` test (the      -> RED Z9 Z10 Z11 Z12 Z13 (2 error lines; and
#     result refused after a refusal inside the initialiser)     struct_value_codegen L15)
#   the test in `_gvi_expr` only (the zone; bite 19's first    -> RED Z11 Z12 Z13 (2 error lines: the
#     commit)                                                     post-statement line, as on 6.7.8)
#   real tree                                              -> GREEN
#
# PU / PK / RP16 (6.7.11) — `return E;` IN A FN RETURNING THE STRUCT S, E A `*X` OR A DEREFERENCE OF ONE (the
# user's decision 2026-10-13, (a): the struct E points at, at every size; issues/2026-10-13-small-struct-return-of-
# pointer-global-or-call-decision.md). A `*U` of ANOTHER struct — a global, a `: *U` call (the tail-call shape),
# a `*U` field, `*GU`, a `*U` local — is refused by name at 3 / 8 / 16 / 24 B, each the ONE error:
#   a fn returning the struct `S16` takes a value of that struct, or a pointer to one — got `GU16` (a `*U16`)
# Through 6.7.10 the 3 / 8 B rows compiled (the pointer's word, or U's bytes, as the S) and the 16 / 24 B rows were
# refused in other words ("... got `GU16`", "identifier is not a local", "return must be a bare local ..."). PK8 /
# PK16 / PK24 are the same shapes of the fn's own struct: its struct, a copy (the full matrix, every leg:
# tests/tcyr/crossos/struct_ptrmode_return_copy.tcyr, small_struct_handle_line.sh R13). RP16 pins that a generic's
# inline-REPLAYED `return GPT;` is never copied (it is the callee's return; see the row) — and, since 6.7.14, never
# judged by the caller's class either.
# Mutations (each a one-change copy of the fixed src built by the fixed compiler; measured 2026-10-14):
#   the tree before it (the 8 B refusal commit)        -> RED 19: PU3a-c PU8a-c (compiled: the pointer's word),
#                                                         PU16* PU24* (the old messages), PK8 PK16 PK24
#   `_ret_ptr_src` answering -1                        -> RED 12: PU16* PU24* PK16 PK24
#   `_ret_small_ptr` taking a bare local only (as before) -> RED 7: PU3a-c PU8a-c PK8
#   `_tc_small_sret_divert` without its `: *X` line    -> RED 2: PU3b PU8b (`return gu8();` kept its `jmp`)
#   `_ret_ptr_src` without its dereference arm         -> RED 3: PU16d PU24d PK24
#   `_ret_ptr_src` without its GIDEP test               -> RED 1: RP16 (compiled; the binary SIGSEGVs, rc 139)
#     (6.7.14, re-measured 2026-10-16: GREEN — the replay now runs with no struct class (`_inl_replay_body`), so
#     the copy arm is never reached from a replayed `return`; the GIDEP test is a second guard)
#   (6.7.14) `_inl_replay_body` without its mask        -> RED 1: RP16 (refused by the caller's 9-16 B class, as
#                                                         through 6.7.13)
#   real tree                                          -> GREEN (64 refusals, 17 acceptances; 6.7.14: 63 / 18, RP16 accepted)
#
# 6.7.16 (the user's D1, 2026-10-19; TG0-TG12, TG0n, TA1-TA6d, TGX on aarch64 / cx / PE): a struct result over 8 B stored
# in a name typed by T makes the generic a stub (`_gs_var_sres`, `_gs_asg_sres`, src/frontend/parse/fn/generic.cyr).
# (a scratch copy of the tree with the one change, its 2-stage cycc, this gate run from it with CYCC=:)
#   MTG1 the tree before (1135ae069)                    -> RED 19: TG0 TG0n TG1 TG2 TG4-TG12 (compiled, no diagnostic), TG3 (D24's
#                                                         words), TGX on aarch64 / cx / PE
#   MTG2 `_gs_var_sres` answering 0                     -> RED 15: TG0 TG0n TG1-TG3 TG6-TG12 (every `var y: T = ..` row), TGX x3
#   MTG3 `_gs_asg_sres` answering 0                     -> RED 4: TG4 TG4b TG5 TG5b (the assignments)
#   MTG4 `_gs_sres` without its operator / `&f` / method arms -> RED 3: TG6 (the method), TG8 (`fncall0(&mkp)`), TG9 (the operator)
#   MTG5 no rescan at pass 1's end                      -> RED 1: TG10 (mkl declared below gl: pass 1 knew no return)
#   MTG6 `_gs_sres_big` without the size test (`_rcv_big` -> sid > 0) -> RED 2: TA2 TA3 (an 8-byte struct, a `Str`: refused as stubs)
#   MTG7 `_gs_asg_sres` without its `*` test (the review fix) -> RED 3: TA6 TA6b TA6c (`*p = mkp();` made the generic a stub)
#     (historical: since 6.7.16's D99 the store through `p` IS a stub line, `_gs_dsr_stmt` — MDP4 below)
# 6.7.16 — D1 AT A GENERIC CALLEE (TG13-TG22, TA7-TA10, TGX TG13 / TG17 on aarch64 / cx / PE): its result is read at the
# binding its call, method or operator makes (`_gs_gcall`, `_gs_mret`, `_gs_opg` — the operator's since D85 (a) calls
# that instance). (Each mutant: a scratch copy of the tree with the one change, its cycc built from it, this gate run
# from the copy; 2026-10-21.)
#   MTG8 the tree before (6bc8e2206)                    -> RED 16: TG13-TG22 (compiled, no diagnostic), TGX TG13 / TG17
#                                                         on aarch64 / cx / PE
#   MTG9 `_gs_gcall` answering `_tok_init_sid`'s        -> RED 8: TG13 TG14 TG19 TG20 TG22, TGX TG13 x3
#   MTG10 `_gs_mret` answering `_gs_ret_sid`'s          -> RED 2: TG15 TG16
#   MTG11 `_gs_opg` answering the base's GFRS           -> RED 6: TG17 TG18 TG21, TGX TG17 x3
#   MTG12 `_gs_mtp` without `_cam_open` (parameter k read at position k) -> RED 2: TG15 TG16
# 6.7.16 (D99, the user's decision, 2026-10-20; issues/archived/2026-10-20-dereference-store-of-struct-result-keeps-first-word.md) —
# A STRUCT RESULT OVER 8 B STORED THROUGH A POINTER TO A SCALAR is refused, "cannot assign '*p: i64' from 'mkp', which
# returns the struct 'Q' - store it through a '*Q' or bind a field" (`_dsr_sres`, src/frontend/parse/deref_store.cyr), and in a
# generic a store through a name reading T is a stub line (`_gs_dsr_stmt`): DP0 the filed repro verbatim (its one error,
# at 6:44), DP1-DP21 (DP18b), DPK1-DPK4; TA6 / TA6n / TA6b / TA6c re-pinned (they compiled: the review's R1 had taken the
# line out of D1's), TA11 a carrier's `*T` field, TA12 `*(p + 0)`, TA13 the base parse judges no T-typed store (a chain
# the scan reads no struct from); DPX DP0 / TA6 / DP9 / DP13 on aarch64 / cx / PE. (Each mutant: a scratch copy of the
# tree with the one change, its cycc built from it, this gate run from the copy; 2026-10-21.)
#   MDP1 the tree before (94a79ff72)                    -> RED 42: TA6 TA6n TA6b TA6c TA11 TA12, DP0-DP21 (24 rows,
#                                                         compiled), DPX x12
#   MDP2 `_dsr_sres` answering 0                        -> RED 33: DP0-DP21, DPX DP0 / DP9 / DP13 x3
#   MDP3 `_dsr_tdep` answering 0 (no T skip in a base)  -> RED 1: TA13 (refused at the generic's definition). 6.8.6:
#                                                         the base's refusal is held, not dropped (TGD, TGDK3)
#   MDP4 `_gs_dsr_stmt` answering 0                     -> RED 9: TA6 TA6n TA6b TA6c TA11 TA12, DPX TA6 x3
#   MDP5 `_gs_dsr_dep` reading no annotation's T        -> RED 1: TA11 (the carrier `w: Wt<T>`)
#   MDP6 `_dsr_amp` answering 0                         -> RED 2: DP20 DP20b
#   MDP7 `_dsr_call` answering -1 (records only)        -> RED 25: every free-call row (DP0-DP12 DP17-DP21), DPX x6
# 6.7.16 (the s16 review) — D99'S SUBSCRIPT STORE `p[i] = mkp();` (`_dsr_esub`, `_esub_assign`) and its stub line
# (`_gs_sub_sres`): DS1-DS11, DSK1-DSK3, TA15 / TA15n / TA15b / TA15c, DSX DS1 / DS3 / TA15 on aarch64 / cx / PE.
# (2026-10-21, measured as above:)
#   MDS7 the tree before (75e50e3cf)                    -> RED 23: DS1-DS11 TA15 TA15n TA15b, DSX x3 x3
#   MDS8 `_dsr_esub` answering 0                        -> RED 17: DS1-DS11, DSX DS1 / DS3 x3
#   MDS9 `_gs_sub_sres` answering 0                     -> RED 6: TA15 TA15n TA15b, DSX TA15 x3
# 6.7.16 (met beside D99) — THE STUB SCAN READS EVERY STRUCT RESULT THE PARSE TYPES: an operator chain `a + c + a`
# (`_gs_top_op`: the operator applied last, its left side's struct `_gs_sres`), a receiver in parentheses `(a + c).mk()`
# (`_gs_recv_wrap`), a generic call or method as a receiver (`_gs_rcall_g`, `_gs_mret`), a local from a generic call
# (`_gs_recv_gvar`) — each generic compiled at i64 and kept the first word. TG23-TG25c, TA14 / TA14b. (2026-10-21, as above:)
#   MDS1 the tree before (b86a3cb01)                    -> RED 8: TG23 TG23b TG23c TG24 TG24b TG25 TG25b TG25c
#   MDS2 `_gs_top_op` taking one operator only          -> RED 3: TG23 TG23b TG23c
#   MDS3 `_gs_recv_wrap` answering 0                    -> RED 2: TG24 TG24b
#   MDS4 `_gs_rcall_g` answering 0                      -> RED 2: TG25b TG25c
#   MDS5 `_gs_recv_gvar` answering 0                    -> RED 1: TG25c
#   MDS6 `_gs_recv_call` without its generic method arm -> RED 1: TG25
#   (MDP3 re-measured: GREEN — TA13's `gdo` is a stub now, its base not parsed; `_dsr_tdep` is the base parse's guard
#   for a T-typed store the scan would read no struct from, and no row reaches it)
# 6.7.17 (D13, the user's decision, 2026-10-22; issues/archived/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-a-word.md
# row B1) — THE SAME STORE THROUGH AN UNTYPED POINTER is refused in D99's words without the type, "cannot assign '*p'
# from 'mkp', which returns the struct 'Q' - store it through a '*Q' or bind a field" (`_dsr_untyped`, parse/deref_store.cyr): UP0
# the filed repro verbatim (exit 77 through 6.7.16: Q's first word), UP1-UP13 (`alloc`, `*(p + 8)`, an untyped global,
# top level, a method, an operator, wrapped, `fncall0(&mkp)`, 24 B, a for step, an untyped parameter, a capture, a
# generic), UPK1-UPK5 (a field of the result, 8 B, a `Str`, `*(&q)`, a word); UPX UP0 / UP5 on aarch64 / cx / PE.
# (A scratch copy of the tree with the one change, its cycc built from it, this gate run from the copy; 2026-10-22:)
#   MUP1 `_dsr_untyped` answering 0 (the tree before)   -> RED 20: UP0-UP13 (compiled), UPX x6
# 6.7.17 (D16, the user's decision, 2026-10-22; the same issue, row B4) — INTO A SCALAR OR POINTER FIELD AND AN ARRAY'S
# ELEMENT: "cannot assign 'w.n: i64' from 'mkp', which returns the struct 'Q' - store it through a '*Q' or bind a field"
# (`_dsr_fld` from `_fst_on`, `_dsr_earr` from `_dsr_esub`, `_dsr_lit` from EMIT_STRUCT_FIELD_W, `_dsr_slf` from
# `_slice_fld_store`; the stub scan's `_gs_fst_sres` / `_gs_lit_sres` for a T-typed field or generic literal): FE0-FE0c
# the filed repros verbatim (77; the globals' two lines, 154), FE1-FE17c, FE18-FE19 generics, FEK1-FEK7; FEX FE1 / FE15b
# / FE17 / FE18 on aarch64 / cx / PE. FEK5 was refused at the generic's definition before ("field 'v' is not a struct":
# the base parsed `b.v.b` of an untyped `Box<T>` literal); the literal's stub line leaves it to the instance. (2026-10-22:)
#   MFE1 the tree before (D13's commit)                 -> RED 43: FE0-FE19 (each compiled), FEK5, FEX x12
#   MFE2 `_dsr_fld` answering 0                         -> RED 21: FE0 FE0c FE1-FE14 FE19, FEX FE1 x3
#   MFE3 `_dsr_earr` answering 0                        -> RED 9: FE0b FE0c (its second line) FE15-FE15c, FEX FE15b x3
#   MFE4 `_dsr_lit` answering 0                         -> RED 6: FE17-FE17c, FEX FE17 x3
#   MFE5 `_dsr_slf` answering 0                         -> RED 1: FE16
#   MFE6 `_gs_fst_sres` answering 0                     -> RED 5: FE18 FE18b (compiled: the base kept the word), FEX FE18 x3
#   MFE7 `_gs_lit_sres` answering 0                     -> RED 2: FE18c (compiled), FEK5 (refused at the definition)
# 6.7.17 (D15, the user's decision, 2026-10-22; the same issue, row B3) — A COMPOUND ASSIGNMENT `OP=` WITH A STRUCT RESULT
# OVER 8 B ON ITS RIGHT is refused with its `=` form's words (`_cop_sres` from `_asg_compound_op`, every OP= site; the
# field, slice and element sites name their destination through `_cop_dst`): CO0 the filed repro verbatim (116 through
# 6.7.16; its two lines), CO1-CO19, CO8w no float warning beside the refusal, COK1-COK3; COX CO5 / CO7 on aarch64 / cx /
# PE. (2026-10-22, as above:)
#   MCO1 `_cop_sres` answering 0 (the tree before)      -> RED 28: CO0 (both lines) CO1-CO19 CO8w (compiled), COX x6
#   MCO2 `_fld_compound` without its `_cop_dst = 1`     -> RED 8: CO7 CO8 CO8w CO9 CO19, COX CO7 x3
#   MCO3 `_esub_assign` without its `_cop_dst`          -> RED 2: CO10 CO11 (an array's element; `p[0]` judged by its word)
#   MCO4 `_slice_fld_store` without its `_cop_dst = 2`  -> RED 1: CO14
#   MCO5 the float arm warning beside a refusal         -> RED 1: CO8w
#   (the review, 2026-10-22: CO20-CO24 the same stores through a generic's T at a scalar instance, a stub as their `=`
#   forms are; COK4 / COK5; COX CO21 on aarch64 / cx / PE)
#   (each a scratch copy of src / lib / tests / programs — the AS0 rows read docs/, so they are red in every copy)
#   MCO6 the tree before it (the integration head)      -> RED 9: CO20-CO24 (compiled, the first word added: 78), CO24b
#                                                          (the i32 instance's own "cannot assign 'y: T'"), COX CO21 x3
#   MCO7 `_gs_cop_de` answering eq (no compound pair)   -> RED 6: CO21-CO23, COX CO21 x3
#   MCO8 `_gs_cop_asg` answering 0                      -> RED 3: CO20 CO24 CO24b
# 6.7.17 (D106, the user's decision, 2026-10-22: "refuse it as the struct call is there", the struct twin of D24) — A
# STRUCT VALUE THAT IS NO CALL INTO A WORD SLOT is refused where the struct call is, in the call's words with "which is
# the struct 'Q'": an inline local, a by-value parameter, a captured copy, an inline global, `*pq` / `**ppq` / `*(&q)`, a
# struct-typed field (`_ssv_at`, parse/deref_store.cyr) — over 8 B, not a `Str` / tuple / dyn — into a name (`_asa_sval`, from
# `_pcmpe_struct_assign`), a declaration annotated a scalar or a pointer to no struct (`_svin_val`; the zone's
# `_svin_zval`), and every `_dsr_rec` reader (`_dsr_val`: a field, an element, `*p` typed or untyped, a compound, a
# literal's element, a slice field); through a generic's T the stub scan reads it (`_gs_sval_big`). SV0 the review's
# blocked repro verbatim, SV1-SV22, SVK1-SVK5, SVX SV0 / SV4 on aarch64 / cx / PE. (Scratch copies of src / lib / tests
# / programs / docs, each compiler built from its copy, 2026-10-22:)
#   M-SV1 the tree before it (the integration head)     -> RED 29: SV0-SV22 (compiled: the first word), SVX x6
#   M-SV2 `_dsr_val` answering 0                        -> RED 9: SV4-SV9, SVX SV4 x3
#   M-SV3 `_asa_sval` answering 0                       -> RED 13: SV0 SV1 SV2 SV10-SV14 SV18 SV19, SVX SV0 x3
#   M-SV4 `_svin_val` answering 0                       -> RED 7: SV0 SV3 SV15 SV17, SVX SV0 x3
#   M-SV5 `_svin_zval` answering 0                      -> RED 1: SV16
#   M-SV6 `_gs_sval_big` answering 0                    -> RED 3: SV20-SV22
# 6.7.17 (D111, AGENT DEFAULT: the struct twin of D24 / D101 where no written rule decides the slot) — A STRUCT VALUE
# OR CALL OVER 8 B into a parameter declared an integer or a float (`_ssc_arg`), a builtin's argument, the left operand
# of an operator that does not dispatch, a condition, an index, a range bound, a `match` subject (`_sop_rchk` from
# PARSE_FACTOR, `_sop_ctx`), a `return` from a fn declared a scalar (`_ssc_ret`): SW0 the item's repro verbatim, SW1-
# SW19, SWK1-SWK4 (an untyped parameter and fncall keep the word — guide § "A struct over 8 bytes is not a word"; an operand after an integer one and a
# unary `-` / `!` — 6.7.11; a fn with no declared return forwards its pair), SWX SW0 / SW6 / SW9 on aarch64 / cx / PE.
#   M-SW1 the tree before it (D107's assignment twin)   -> RED 29: SW0-SW19 (compiled: the first word), SWX x9
#   M-SW2 `_sop_rchk` answering 0                       -> RED 13: SW4 SW5 SW9-SW16, SWX SW9 x3
#   M-SW3 `_ssc_arg` answering 0                        -> RED 10: SW0-SW3 SW17-SW19, SWX SW0 x3
#   M-SW4 `_ssc_ret` answering 0                        -> RED 6: SW6-SW8, SWX SW6 x3
# SWG (6.7.21): the same slots in a generic's instance, x: T bound to a struct over 8 B (its block, after SWK4).
#
# SWT (6.8.6): the same behind a call whose type argument is a type parameter or a generic struct (its block, after SWGK3).
# mutant: M-FE17d src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "_dsr_lit(S, t0, lsi, lfi);" => "_dsr_lit(S, t0, lsi, _sfw_fi);" -> "FE17d "
# mutant: M-SWT1 src/frontend/parse/fn/call_kind.cyr _gen_ret_bound "        c = _gu_okc(c);" => "        c = 0;" -> "SWT1 the filed repro"
# mutant: M-SWT2 src/frontend/parse/fn/call_kind.cyr _gen_ret_bound "        if (w == 1) { c = _gct_c1; }\n" => "" -> "SWT2 "
# mutant: M-SWT3 src/frontend/parse/deref_store.cyr _ssc_tok "    if (_ssc_badl(S, a, pe) == 1) { return 0; }\n" => "" -> "SWTL1 "
# mutant: M-SWT4 src/frontend/parse/deref_store.cyr _ssc_badl "_targ_gt_n(n) > 0" => "_targ_gt_n(n) > 9" -> "SWTL4 "
# mutant: M-SWT5 src/frontend/parse/deref_store.cyr _ssc_overl "    if (_ta_list_n(S, k + 1) <= _tp_np(GFTP(S, fi))) { return 0; }" => "    return 0;" -> "SWTL2 "
# mutant: M-SWT6 src/frontend/parse/deref_store.cyr _ssc_overl "        if (_ta_over(S, k) == 1) { return 1; }\n" => "" -> "SWTL5 "
# mutant: M-SWT7 src/frontend/parse/deref_store.cyr _ssc_overl "fi = _meth_fn_at(S, rt, TOKVAL(S, k), k);" => "fi = 0 - 1;" -> "SWTL6 "
# mutant: M-SWT8 src/frontend/parse/deref_store.cyr _ssc_tmeth "    if (TOKTYP(S, d + 1) != 2) { return 0 - 1; }" => "    if (TOKTYP(S, o - 1) != 2) { return 0 - 1; }" -> "SWT9 "
# mutant: M-FE20 src/frontend/parse/deref_store.cyr _dsr_ftn "    if (IS_VEC_FIELD(S, ft) == 1) { PRSTR(\"Vec\"); return 0; }" => "" -> "FE20 "
# mutant: M-SWTC1 src/frontend/parse/assign.cyr _asg_compound_op "    _cop_fd = fd;" => "" -> "SWTC1 "
# mutant: M-SWTC2 src/frontend/parse/decl/vector.cyr _vcall_vt "    var rs = _vcv_at(S, a);\n    _vcv_a = a;" => "    _vcv_a = a;\n    var rs = _vcv_at(S, a);" -> "SWTC2 "
# mutant: M-SWTC2n src/frontend/parse/decl/vector.cyr _vcv_at "    var f = _vcall_fi(S, a);\n    _vcv_nt = a;" => "    _vcv_nt = a;\n    var f = _vcall_fi(S, a);" -> "SWTC2 "
# mutant: M-SWTF1 src/frontend/parse/decl/handle.cyr _gs_fst_sres "    if (_gs_fst_fixed(S, fi, i, de) == 1) { return 0; }\n" => "" -> "SWTF1 "
# mutant: M-SWTF2 src/frontend/parse/decl/handle.cyr _gs_lit_els "            if (fx == 0) {\n" => "            if (1 == 1) {\n" -> "SWTF2 "
# mutant: M-SWTF3 src/frontend/parse/decl/handle.cyr _gs_lit_els "(S, TOKVAL(S, _gtf_a)) > 0) { x = 0 - 2; }" => "(S, TOKVAL(S, _gtf_a)) > 0) { }" -> "SWTF6 "
# mutant: M-SWTF4 src/frontend/parse/decl/handle.cyr _gtf_pcar "    return 1;" => "    return 0;" -> "SWTF1 "
# mutant: M-SWTF5 src/frontend/parse/decl/handle.cyr _gs_lit_fixed "    if (TOKTYP(S, _gtf_a + 1) == 19) { return 1; }\n" => "" -> "SWTF2 "
# mutant: M-SWTF6 src/frontend/parse/decl/handle.cyr _gs_lit_els "{ fld = TOKVAL(S, k); k = k + 2; x = 0 - 2; }" => "{ k = k + 2; x = 0 - 2; }" -> "SWTF5 "
# mutant: M-SWTG1 src/frontend/parse/decl/handle.cyr _gs_lit_els "            if (fx == 1 && fld >= 0) { fx = _gs_lit_leaf(S, _gs_vsid(S, fi, k, _gs_expr_end(S, k))); }\n" => "" -> "SWTG2 "
# mutant: M-SWTG2 src/frontend/parse/decl/handle.cyr _gs_lit_sres "_targ_gt_n(TOKTYP(S, i - 1))" => "(TOKTYP(S, i - 1) == 20) + (TOKTYP(S, i - 1) == 39) * 2" -> "SWTG2b "
# mutant: M-SWTG3 src/frontend/parse/decl/handle.cyr _gs_lit_els "        var fx = 1;\n" => "        var fx = 0;\n" -> "SWTG3 "
# mutant: M-SWTG4 src/frontend/parse/decl/handle.cyr _gs_lit_leaf "        if (_gtf_is(S, _gtf_a, _gtf_e, vs) == 1) { return 1 + (n > 1); }\n" => "" -> "SWTF2 "
# mutant: M-SWTG5 src/frontend/parse/deref_store.cyr _dsr_lit "    if (h == 0) { h = _slit_over_t(S); }" => "" -> "SWTG4 "
# mutant: M-SWTG6 src/frontend/parse/decl/struct_lit.cyr _spi_nested "{ w = _gth_open(S); }" => "{ }" -> "SWTG4b "
# mutant: M-SWTG7 src/frontend/parse/decl/struct_lit.cyr _spi_nested "_slit_fld_t(S, fnm) + _gth_dep(S, est, GTI(S)) > 0" => "1 == 1" -> "SWTG9b "
# mutant: M-SWTG8 src/frontend/parse/decl/gvar.cyr _slit_rbrace "if (_slit_more(S) == 0) { ERR_EXPECT(S, 14); }" => "ERR_EXPECT(S, 14);" -> "SWTG5 "
# mutant: M-SWTG9 src/frontend/parse/decl/gvar.cyr _slit_more "    if (_unp_on == 1) {" => "    if (_unp_on == 7) {" -> "SWTG6 "
# mutant: M-SWTG10 src/frontend/parse/decl/gvar.cyr _slit_more "    if (_slit_free(S, e) == 0) { return 0; }\n" => "" -> "SWTG8 "
# mutant: M-SWTS1 src/frontend/parse/pair_scan.cyr _tok_gen_tp_sid "        if (kt == 19) { if (_gs_p1end == 1) { return _tok_type_sid(S, k); } }\n" => "" -> "SWTS1 "
# mutant: M-SWTS2 src/frontend/parse/fn/generic.cyr _gs_gopen "                return e + 1;" => "                return 0 - 1;" -> "SWTS2 "
# mutant: M-SWTS4 src/frontend/parse/decl/handle.cyr _gs_dx_chain "_gs_gopen(S, fi, b) == o" => "_gcall_open(S, b) == o" -> "SWTS4 "
# mutant: M-SWTS5 src/frontend/parse/pair_scan.cyr _tok_decl_sid "            r = _tok_type_sid(S, at);" => "            r = FINDSTRUCT(S, TOKVAL(S, at));" -> "SWTS9 "
# mutant: M-SWTS6 src/frontend/parse/fn/def.cyr _gs_rcall_g "        if (w < 0) { w = _gs_gret_w(S, cfi, 1); }" => "" -> "SWTS6 "
# mutant: M-SWTS7 src/frontend/parse/decl/handle.cyr _gu_inst "    if (TOKTYP(S, n) == 8) { n = n + 1; }" => "" -> "SWTS7 "
# mutant: M-SWTS8 src/frontend/parse/fn/generic.cyr _gs_recv_call "if (ms <= 0) { if (w >= 0) {" => "if (ms <= 0) { if (w >= 9) {" -> "SWTS8 "
# mutant: M-SWTS9 src/frontend/parse/pair_scan.cyr _tok_type_sid "    elif (_gs_sfi >= 0) {" => "    elif (_gs_sfi >= 9999999) {" -> "SWTS10 "
#
# TGD (6.8.6): a struct stored through a destination that calls a generic fn (its block, after SWTK6).
# (`_dsr_tdep` outside a base: `_gth_open` opens no window there, so the error is said at once; M21 of
# inline_enum_refused.sh and its mutant hold it)
# mutant: M-TGD2 src/frontend/parse/deref_store.cyr _dsr_errh "    var g = 0;\n" => "    var g = 0;\n    if (h == 1) { return 0; }\n" -> "TGD11 "
# mutant: M-TGD3 src/frontend/parse/deref_store.cyr _dsr_errh "    if (h == 1) { g = _gth_open(S); }\n" => "" -> "TGDK3 "
# mutant: M-TGD4 src/frontend/parse/deref_store.cyr _dsr_lit "    var h = _dsr_lit_tp(S, si);" => "    var h = _dsr_lit_tp(S, si);\n    if (h == 1) { return 0; }" -> "TGD13 "
# mutant: M-TGD5 src/frontend/parse/deref_store.cyr _dsr_earr "    var h = _dsr_tdep(S, s, lb, s);" => "    var h = _dsr_tdep(S, s, lb, s);\n    if (h == 1) { return 0; }" -> "TGD14 "
#
# SWH (6.8.2): a struct over 8 B into a generic's integer or float parameter (its block, after SWGK3).
# mutant: M-SWH1 src/frontend/parse/deref_store.cyr _ssc_arg "    if (pk < 2) { return 0; }" => "    if (GFTP(S, fi) != 0) { return 0; }\n    if (pk < 2) { return 0; }" -> "SWH0 the filed repro"
# mutant: M-SWH2 src/frontend/parse/deref_store.cyr _ssc_arg "    if (pk < 2) { return 0; }" => "    if (pk < 2) { if (GFTP(S, fi) == 0) { return 0; } }" -> "SWHK6 "
# mutant: M-SWHF src/frontend/parse/expr/stamp.cyr _bx_pscan "return _pbool_set(fi, pc, _bx_tkind(S, PEEKV(S)));" => "if (_bx_tkind(S, PEEKV(S)) == 2) { return 0; } return _pbool_set(fi, pc, _bx_tkind(S, PEEKV(S)));" -> "SWHF1 a plain fn"
# mutant: M-SWHO1 src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (_err_n + _tsc_n == er) { _ssc_arg(S, fi, 1, rb); }\n" => "" -> "SWHO1 an operator"
# mutant: M-SWHO2 src/frontend/parse/fn/call_agg.cyr _op_rhs "if (_err_n + _tsc_n == er) { _ssc_arg(S, fi, 1, rb); }" => "_ssc_arg(S, fi, 1, rb);" -> "SWHO11 "
#
# SWW (6.8.4): a struct over 8 B into a parameter of another type of one word (its block, after SWHKO1).
# mutant: M-SWW1 src/frontend/parse/expr/stamp.cyr _bx_wkind "    if (_tpn_kw(S, tnoff) == 60) { return 5; }\n" => "" -> "SWW C"
# mutant: M-SWW2 src/frontend/parse/expr/stamp.cyr _bx_wkind "c >= 0 - 19" => "c >= 0 - 18" -> "SWW cstring"
# mutant: M-SWW3 src/frontend/parse/expr/stamp.cyr _bx_wkind "c <= 0 - 16" => "c <= 0 - 19" -> "SWW Result"
# mutant: M-SWW4 src/frontend/parse/expr/stamp.cyr _bx_tkind "    if (_tn_iw(c) > 0) { return 2; }\n    return 5;" => "    if (_tn_iw(c) > 0) { return 2; }\n    return 0;" -> "SWW Vec"
# mutant: M-SWW5 src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "if (_ptc >= 2) { if (_ptc <= 5) { pt_bool = _bx_ptype(S, tnoff); } }" => "" -> "SWW cstring"
# mutant: M-SWW6 src/frontend/parse/deref_store.cyr _ssc_arg "    if (pk < 2) { return 0; }" => "    if (pk < 2 || pk > 4) { return 0; }" -> "SWW C"
# mutant: M-SWW7 src/frontend/parse/fn/inline.cyr _ila_atom "pk == 0 || pk == 2 || pk == 5" => "pk == 0 || pk == 2" -> "SWWI1 "
# mutant: M-SWW8 src/frontend/parse/fn/inline.cyr _ila_zero "if (pk != 0) { if (pk != 5) { return 0; } }" => "if (pk != 0) { return 0; }" -> "SWWI2 "
#
# SWP (6.8.0): a struct call result over 8 B from a fn returning a pointer (its block, after SW20).
# mutant: M-SWP1 src/frontend/parse/deref_store.cyr _ssc_rscal "    if (TOKTYP(S, c + 1) == 8) { _ssc_rp = 1; }" => "    if (TOKTYP(S, c + 1) == 8) { return 0; }" -> "SWP1 return mkp(); from a fn returning"
# mutant: M-SWP2 src/frontend/parse/deref_store.cyr _ssc_rpv "    return _dsr_isv;" => "    return 0;" -> "SWPK1 kept"
# mutant: M-SWP3 src/frontend/parse/deref_store.cyr _ssc_rtp "    if (_ssc_rp == 1) { return 0; }" => "    if (_ssc_rp == 1) { return 1; }" -> "SWP10 a generic"
# mutant: M-SWP5 src/frontend/parse/deref_store.cyr _ssc_rty "    if (_ssc_rp == 1) { if (_inst_name != 0) { return _psv_rtn(S, _cur_fn_ix); } }" => "" -> "SWP8 a generic instance"
# mutant: M-SWP6 src/frontend/parse/deref_store.cyr _sop_xret "    if (_dsr_rec(S, beg) == 0) { return 0; }" => "    if (_dsr_rec(S, beg) == 0) { return 0; }\n    if (_ssc_rp == 1) { return 0; }" -> "SWP6 return a + b;"
# mutant: M-SWM1 src/frontend/parse/deref_store.cyr _ssc_tok "    if (mf >= 0) {\n        _dsr_afi = mf;" => "    if (mf >= 9999999) {\n        _dsr_afi = mf;" -> "SWM1 return q.dup();"
# mutant: M-SWM2 src/frontend/parse/deref_store.cyr _ssc_tmeth "    var rt = _hl_pchain(S, a, d);" => "    var rt = _hl_name_ty(S, TOKVAL(S, a));" -> "SWM3 return v.w.dup();"
# mutant: M-SWS1 src/frontend/parse/fn/def.cyr _gs_scan_w "                if (_gs_ret_sres(S, fi, i) == 1) { return 1; }" => "                if (0 == 1) { return 1; }" -> "SWS1 gs(5)"
# mutant: M-SWS2 src/frontend/parse/fn/generic.cyr _gs_sres_big "    return _gs_dx_big(S, fi, j);" => "    return 0;" -> "SWS2 gs(p, 5)"
# mutant: M-SWS3 src/frontend/parse/decl/handle.cyr _gs_ret_sres "    if (_tok_in_cl(S, _gs_open, i) == 1) { return 0; }" => "" -> "SWSK1 kept"
# mutant: M-SWS4 src/frontend/parse/decl/handle.cyr _gs_fret_tp "    while (TOKTYP(S, k) == 8) { k = k + 1; }" => "" -> "SWS4 gs<i64>(p)"
# mutant: M-SWS5 src/frontend/parse/decl/handle.cyr _gs_dx_name "    if (_gs_sval_hdl(S, fi, d, nm) == 0) { return 0; }" => "    return 0;" -> "SWS7 gs(5): a handle"
# mutant: M-SWS6 src/frontend/parse/fn/generic.cyr _gs_note "    if (_gsw_k == 8) {" => "    if (_gsw_k == 88) {" -> "SWS1n"
# mutant: M-SWS7 src/frontend/parse/decl/handle.cyr _gs_dx_chain "    if (n == 1) { return _fld_ptr_sid(S, bs - 1, fx); }" => "    if (n == 1) { return 0; }" -> "SWS8 gs<i64>(n)"
# mutant: M-SWS8 src/frontend/parse/decl/handle.cyr _gs_dx_cfn "    if (n == 1) { return _hl_fn_psid(cf); }" => "    if (n == 1) { return 0; }" -> "SWS9 gs<i64>()"
# mutant: M-SWS9 src/frontend/parse/decl/handle.cyr _gs_dx_chain "        return _gs_dx_cfn(S, mf, 0 - 1, n);" => "        return 0;" -> "SWS10 gs<i64>(n)"
# mutant: M-SWS10 src/frontend/parse/decl/handle.cyr _gs_dx_sid "    if (k > a) { return _gs_dx_arith(S, fi, a, k, pe, n); }" => "    if (k > a) { return 0; }" -> "SWS11 gs<i64>(p)"
# mutant: M-SWS11 src/frontend/parse/decl/handle.cyr _gs_dx_name "    if (d < 0) { return _gs_dx_gsid(S, TOKVAL(S, nm), n); }" => "    if (d < 0) { return 0; }" -> "SWS14 gs(5)"
# mutant: M-SWS12 src/frontend/parse/decl/handle.cyr _gs_dx_gsid "    if (n != 1) { return _gs_pp_n(S, _gv_ptr_word(S, gvi), n); }" => "    if (n != 1) { return 0; }" -> "SWS15 gs(5)"
# mutant: M-SWS13 src/frontend/parse/decl/handle.cyr _gs_dx_gsid "    return _hl_hst_sid(S, GVTYPE(S, gvi));" => "    return 0;" -> "SWS16 gs(5)"
# mutant: M-SWS14 src/frontend/parse/decl/handle.cyr _gs_dx_gsid "    if (_rbn_has(S, _gs_open, noff) == 1) { return 0; }" => "" -> "SWSK4 kept"
# mutant: M-SWS15 src/frontend/parse/decl/handle.cyr _gs_dx_sid "        a = _ie_unparen(S, a + 1, pe);" => "        a = a + 1;" -> "SWS17 gs(pp, 5)"
# mutant: M-SWS16 src/frontend/parse/decl/handle.cyr _gs_dx_chain "            if (kf >= 0) { return _gs_dx_cfn(S, FINDFN(S, TOKVAL(S, kf)), 0 - 1, n); }" => "" -> "SWS18 gs(5)"
# mutant: M-SWS17 src/frontend/parse/decl/handle.cyr _gs_dx_cfn "    if (GFTP(S, cf) != 0) { return _gs_gret_sid(S, cf, n); }" => "    if (GFTP(S, cf) != 0) { return 0; }" -> "SWS20 gs(5)"
# mutant: M-SWS18 src/frontend/parse/decl/handle.cyr _gs_gret_sid "    return FINDSTRUCT(S, TOKVAL(S, k));" => "    if (TOKTYP(S, k + 1) == 19) { return 0; }\n    return FINDSTRUCT(S, TOKVAL(S, k));" -> "SWS26 gs(5)"
# mutant: M-SWS22 src/frontend/parse/decl/handle.cyr _gs_dx_name "    var sid = _tok_type_sid(S, k);" => "    if (TOKTYP(S, k + 1) == 19) { return 0; }\n    var sid = _tok_type_sid(S, k);" -> "SWS25 gs(&b, 5)"
# mutant: M-SWS19 src/frontend/parse/decl/handle.cyr _gs_dx_cfn "    return _gs_pp_n(S, _fn_ret_ps(cf), n);" => "    return 0;" -> "SWS21 gs(5)"
# mutant: M-SWS20 src/frontend/parse/decl/handle.cyr _gs_dx_chain "    return _gs_pp_n(S, _fld_ps_get(S, bs - 1, fx), n);" => "    return 0;" -> "SWS22 gs(n, 5)"
# mutant: M-SWD1 src/frontend/parse/fn/generic.cyr _gs_var_sres "    while (TOKTYP(S, k) == 8) { k = k + 1; }" => "" -> "SWD1 gd<i64>(&q)"
# mutant: M-SWD2 src/frontend/parse/decl/handle.cyr _gs_tval_big "    if (ty == 1) { return _gs_sres_big(S, fi, j); }" => "    return _gs_sres_big(S, fi, j);" -> "SWDK2 kept"
# mutant: M-SWD3 src/frontend/parse/decl/handle.cyr _gs_tval_big "    return _gs_dx_big(S, fi, j);" => "    return 0;" -> "SWD1 gd<i64>(&q)"
# mutant: M-SWD4 src/frontend/parse/decl/handle.cyr _gs_sval_hop "        if (g > 0) { return g; }" => "" -> "SWD6 gd(5)"
# mutant: M-SWD5 src/frontend/parse/decl/handle.cyr _gs_sval_glob "    if (_rbn_has(S, _gs_open, noff) == 1) { return 0; }" => "" -> "SWSK4 kept"
# mutant: M-SWD6 src/frontend/parse/decl/handle.cyr _gs_sval_glob "    if (GVPM(S, gvi) != 2) { return 0; }" => "" -> "SWSK4 kept"
# SWN / SWA / SWAO / SWB / SWV (6.8.0, the dstub lane, 2026-12-21; AGENT DEFAULT a36 and what it met): their blocks, before SW21.
# mutant: M-SWN1 src/frontend/parse/deref_store.cyr _ssc_err "        _sn_pr(S, _dsr_sid);" => "        PRSTR(S + 0xEC00000 + L64(S + 0x1A6018 + (_dsr_sid - 1) * 8));" -> "SWN4 return b;"
# mutant: M-SWN2 src/frontend/parse/deref_store.cyr _ssc_cnm "    if (o > 0) { if (_call_close(S, o) == pe - 1) { return TOKVAL(S, a); } }" => "" -> "SWN1 return mk1(c);"
# mutant: M-SWN3 src/frontend/parse/deref_store.cyr _ssc_cnm "    if (f > 0) { return TOKVAL(S, f); }" => "" -> "SWN3 return fncall1(&mk1, c);"
# M-SWS21 (6.8.0: `_gs_dx_arith` without its global arm -> SWS24) went with the arm (a36): each operand of the
# arithmetic is read by `_gs_dx_sid`, whose global is M-SWS11's.
# mutant: M-SWA1 src/frontend/parse/decl/handle.cyr _gs_dx_sid "    a = _ie_unparen(S, a, pe);\n    pe = _ie_pe;\n    while" => "    while" -> "SWAE return (*(p));"
# mutant: M-SWA2 src/frontend/parse/decl/handle.cyr _gs_dx_sid "    if (TOKTYP(S, a) == 27) { return _gs_dx_amp(S, fi, a, pe, n); }" => "" -> "SWA1 return *(&GL);"
# mutant: M-SWA3 src/frontend/parse/decl/handle.cyr _gs_dx_amp "    if (n > 1) { return _gs_dx_name(S, fi, a + 1, n - 1); }" => "    if (n > 1) { return 0; }" -> "SWAE return **(&p);"
# mutant: M-SWA4 src/frontend/parse/decl/handle.cyr _gs_dx_arith "    if (l > 0) { return l; }\n    return r;" => "    return l;" -> "SWAE return *(1 + p);"
# mutant: M-SWA5 src/frontend/parse/decl/handle.cyr _gs_dx_arith "    if (_gs_dxh != 0) { l = 0; }" => "" -> "SWAK2 kept"
# mutant: M-SWA6 src/frontend/parse/decl/handle.cyr _gs_dx_arith "    if (_gs_dxh != 0) { r = 0; }" => "" -> "SWAK2 kept"
# mutant: M-SWA7 src/frontend/parse/decl/handle.cyr _gs_dx_name "        return _gs_iself(S, fi, _gs_open, nm);" => "        return 0;" -> "SWAM a method's return *self;"
# mutant: M-SWA8 src/frontend/parse/decl/handle.cyr _gs_dx_cfn "        if (w >= 0) { return _gu_okc(_tok_gen_tp_sid(S, _gs_open, b, b, cf, w)); }" => "" -> "SWAE return *idp(p);"
# mutant: M-SWA9 src/frontend/parse/decl/handle.cyr _gs_dx_sid "        if (_gs_top_op(S, a, pe) != 0) { break; }" => "        if (_gs_top_op(S, a, pe) != 0) { return 0; }" -> "SWAE return *(*pp + 1);"
# mutant: M-SWA10 src/frontend/parse/decl/handle.cyr _gs_sval_hop "    _gsv_nm = a;\n    _gsv_ps = 0;" => "    return 0;" -> "SWA3 var l: P3 = GL; return l;"
# mutant: M-SWA11 src/frontend/parse/decl/handle.cyr _gs_sval_hop "    if (sid > 0) { _gsv_ps = 1; }" => "" -> "SWAI var l: P3 = p;"
# mutant: M-SWA12 src/frontend/parse/decl/handle.cyr _gs_sval_init "    var r = _gs_vsid(S, fi, a, e);" => "    var r = 0;" -> "SWA4 var l: P3 = o.s; return l;"
# mutant: M-SWA13 src/frontend/parse/decl/handle.cyr _gs_sval_init "    if (sid == 0) { return _gs_sres(S, fi, _gs_open, a, e); }" => "    if (sid == 0) { return 0; }" -> "SWAU var l = GL.dup();"
# mutant: M-SWA14 src/frontend/parse/decl/handle.cyr _gs_sval_init "        r = _gs_dx_sid(S, fi, a, e, 1);" => "" -> "SWAI var l: P3 = *pp;"
# mutant: M-SWA15 src/frontend/parse/decl/handle.cyr _gs_sval_sid "    if (d >= 0) { _gsv_put(d, r); }" => "" -> "SWAC 40 untyped links"
# mutant: M-SWA16 src/frontend/parse/decl/handle.cyr _gs_sval_hop "    if (_rbn_has(S, _gs_open, noff) == 1) { if (_gs_rebound(S, d, nm, noff) == 1) { _gsv_ud = nm; return 0; } }" => "" -> "SWAK1 kept"
# mutant: M-SWA17 src/frontend/parse/decl/handle.cyr _gs_sval_ann "    if (_gs_ann_arr(S, at, _asa_end(S, at)) == 1) { return 0; }" => "" -> "SWAK1 kept"
# mutant: M-SWA18 src/frontend/parse/fn/generic.cyr _gs_recv_sid "    if (sid == 0) { return _gs_sval_sid(S, fi, r); }" => "    if (sid == 0) { return 0; }" -> "SWAB an untyped copy's field"
# mutant: M-SWA19 src/frontend/parse/fn/generic.cyr _gs_recv_sid "    return _gs_recv_inst(S, fi, a, r, sid);" => "    return sid;" -> "SWAB a generic struct's literal"
# mutant: M-SWA20 src/frontend/parse/fn/generic.cyr _gs_sres_big "    if (_gs_p1end == 0) { return 0; }" => "" -> "SWAK1 kept"
# mutant: M-SWA21 src/frontend/parse/fn/generic.cyr _gs_top_op "t == 2 || t == 1 || t == 137" => "t == 2 || t == 1" -> "SWAT return callptr(&mk);"
# mutant: M-SWA22 src/frontend/parse/fn/generic.cyr _gs_top_op "            if (prev == 0) { if (t != 8) { return 0 - 1; } }" => "            if (prev == 0) { return 0 - 1; }" -> "SWAT return *p + *p;"
# mutant: M-SWA23 src/frontend/parse/fn/generic.cyr _gs_opd_sid "    return _gs_dx_sid(S, fi, lo, op, 0);" => "    return 0;" -> "SWAT return **pp + GL;"
# mutant: M-SWAO1 src/frontend/parse/pair_scan.cyr _tok_name_decl "if (own == 1 && TOKTYP(S, i - 1) == 3) { _tnd_own = 1; }" => "if (own == 2) { _tnd_own = 1; }" -> "SWAO var l: P3 = GL; if (c) { var l: P3 = l;"
# SWAX / SWAQ / SWAR (6.8.0, the dstub review, 2026-12-21): their blocks, after SWV.
# mutant: M-SWAX1 src/frontend/parse/fn/generic.cyr _gs_expr_end "            if (t == 19) { j = _gs_targs_end(S, j); }\n" => "" -> "SWAX1 var l: P3 = pick<P3, i64>(GL, 1); return l;"
# mutant: M-SWAQ1 src/frontend/parse/fn/generic.cyr _gs_grp_close "        if (t == 5) { if (b <= 0) { return n; } }" => "        if (t == 5) { return n; }" -> "SWAQ1 var l: P3 = mk1(fncall0(|| { return 1; })); return l;"
# mutant: M-SWAQ2 src/frontend/parse/fn/generic.cyr _gs_recv_call "    var o = _gs_open_back(S, r);" => "    var o = _tok_open_back(S, r);" -> "SWAQ var l: P3 = mk1(fncall0(|| { return 1; })).dup(); return l;"
# mutant: M-SWAQ3 src/frontend/parse/fn/generic.cyr _gs_mcall_sid "    var o = _gs_open_back(S, r);" => "    var o = _tok_open_back(S, r);" -> "SWAQ var l: P3 = GL.ap(|a| { if (a) { return 1; } return 2; }); return l;"
# mutant: M-SWAQ4 src/frontend/parse/fn/generic.cyr _gs_cl_body "    if (p == 35 || p == 54) { return 1; }\n    return 0;" => "    return 1;" -> "SWAQK2 kept"
# mutant: M-SWAQ5 src/frontend/parse/fn/generic.cyr _gs_open_back "        elif (t == 5) { if (b == 0) { return 0 - 1; } }" => "        elif (t == 5) { return 0 - 1; }" -> "SWAQ return mk1(fncall0(|| { var z = 1; return z; })).dup();"
# mutant: M-SWAR1 src/frontend/parse/decl/handle.cyr _gs_sval_sid "    if (_gsv_ud == nm) { return r; }\n" => "" -> "SWAR2 a closure's l first"
# mutant: M-SWAR2 src/frontend/parse/decl/handle.cyr _gs_sval_hop "(_gs_rebound(S, d, nm, noff) == 1) { _gsv_ud = nm; return 0; }" => "(_gs_rebound(S, d, nm, noff) == 1) { return 0; }" -> "SWAR1 a for-in l first"
# (SWAR3's own arm in `_gs_sval_hop` is met no more: since 6.8.1 the walk never answers with the declaration being
# written, a closure's statements in its initialiser included — own_initialiser_reads_outer.sh M-GN9.)
# mutant: M-SWB1 src/frontend/parse/fn/generic.cyr _gs_opd_sid "    if (ps > 0) { if (_dx_plain(S, ps) == 1) { return 0; } }" => "" -> "SWBK1 a pointer"
# mutant: M-SWB2 src/frontend/parse/decl/handle.cyr _gs_sfld_sid "    if (_gs_top_op(S, a, pe) != 0) { return 0; }" => "" -> "SWBK2 a field"
# mutant: M-SWV1 src/frontend/parse/decl/handle.cyr _hl_pchain "if (t > 0) { p = 1; } else { t = _gen_call_vsid(S, b, o, fi); }" => "p = 1;" -> "SWV return gmk(1); [plain i64]"
# mutant: M-SWV2 src/frontend/parse/decl/handle.cyr _gen_call_vsid "        t = _gen_ret_bound(S, fi, b, o);" => "        t = 0;" -> "SWV return idv(GL); [plain i64]"
# mutant: M-SWV3 src/frontend/parse/decl/handle.cyr _gen_call_vsid "    return _gu_okc(_gu_inst_g(S, fi, t, _gct_c0, _gct_c1));" => "    return t;" -> "SWV return gbox(GL).v; [plain i64]"
# mutant: M-SWV4 src/frontend/parse/decl/handle.cyr _hl_psteps "                t = _mch_mres(S, rs, i + 1, mo);" => "                t = 0;" -> "SWV return o.gv(GL); [plain i64]"
# mutant: M-SWV5 src/frontend/parse/decl/handle.cyr _hl_psteps "                if (_gen_ret_ann(S, mf) > 0) { p = 1; }" => "" -> "SWVA1 *o.gm(p)"
# mutant: M-SWV6 src/frontend/parse/decl/handle.cyr _gz_mxopen "        r = _hl_pchain(S, os, d);" => "        r = 0;" -> "SWV return *o.gm<P3>(p); [plain i64]"
# mutant: M-SWV7 src/frontend/parse/decl/handle.cyr _gs_dx_chain "        if (w >= 0) { return _gu_okc(_gs_mtp(S, _gs_open, o, mf, w, xs)); }" => "" -> "SWV return *o.gm(p); [: *T]"
# mutant: M-SWV8 src/frontend/parse/fn/generic.cyr _gs_call_nm "    if (d == 0) { return 0 - 1; }" => "    return 0 - 1;" -> "SWV return gbox<P3>(GL).v; [: T]"
# mutant: M-SWV9 src/frontend/parse/fn/def.cyr _gs_mtp "    if (TOKTYP(S, o - 1) != 2) {" => "    if (0 == 1) {" -> "SWV return *o.gz<P3>(); [: T]"
# mutant: M-SP2 src/frontend/parse/deref_store.cyr _ssv_at "    } elif (t == 10) {\n        sid = _ssv_pfld(S, a, pe);\n    }" => "    }" -> "SP0 the filed repro"
# mutant: M-SP3 src/frontend/parse/deref_store.cyr _ssv_pty "        t = _ssv_ety(S, a + 1, c);" => "        t = 0;" -> "SPH y = (h + h).e"
# mutant: M-SP4 src/frontend/parse/deref_store.cyr _ssv_pfld "    if (_hl_cp != 0) { return 0; }" => "" -> "SPK11"
# mutant: M-SP5 src/frontend/parse/deref_store.cyr _ssv_lty "if (k == 2) { return _hl_amp_sid(S, TOKVAL(S, b)); }" => "if (k == 2) { t = _hl_pchain(S, b, e); }" -> "SPN3"
# mutant: M-SPC src/frontend/parse/deref_store.cyr _ssv_at "        sid = _ssv_fld(S, a, pe);   # 6.8.0" => "        sid = 0;   # 6.8.0" -> "SPC1 "
# mutant: M-SO2 src/frontend/parse/deref_store.cyr _sop_lchk "    if (_tal_binop(typ) == 0) { return _sop_xchk(S, beg); }" => "    if (_tal_binop(typ) == 0) { return 0; }" -> "SO0 the find's repro verbatim: if"
# mutant: M-SO3 src/frontend/parse/deref_store.cyr _sop_xchk "    if (k == 0) { return _sop_xret(S, beg, e); }" => "    if (k == 0) { return 0; }" -> "SO0b the find's repro verbatim"
# mutant: M-SO4 src/frontend/parse/deref_store.cyr _sop_xret "    while (k + 1 < beg) {" => "    while (k > 0) {" -> "SO13 return (h + h);"
# mutant: M-SO5 src/frontend/parse/deref_store.cyr _sop_xchk "    if (k == 2) { return _ssc_err(S, 2, _sop_bo, 0); }\n" => "" -> "SO15 syscall(39, h + h)"
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT
mkdir "$D/drv"

MF="into a struct field of a different struct type"
MA="into a variable of a different struct/vector type"
MD="fn return struct-id differs from declared var type"
MT="returns a struct by value, and a struct result needs storage in a fn's frame"
pass=0; fail=0; nrefuse=0; naccept=0

refuse() {  # $1 label  $2 expected message  $3 source  [$4 "one" = exactly one error line, or a count]
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    nerr=$(grep -c '^error' "$D/r.err" 2>/dev/null || true)
    want=${4:-}
    [ "$want" = "one" ] && want=1
    if grep -q "$2" "$D/r.err" 2>/dev/null; then
        if [ -s "$D/r.bin" ]; then
            printf '  FAIL: %-34s reported but still emitted a binary\n' "$1"; fail=$((fail+1))
        elif [ -n "$want" ] && [ "$nerr" != "$want" ]; then
            printf '  FAIL: %-34s %s error lines, want exactly %s\n' "$1" "$nerr" "$want"; fail=$((fail+1))
        else
            printf '  ok(refused): %-28s\n' "$1"; pass=$((pass+1))
        fi
    else
        printf '  FAIL: %-34s not refused (rc=%s, first line: %s)\n' \
            "$1" "$rc" "$(grep -v '^note' "$D/r.err" 2>/dev/null | head -1 || echo '(no output)')"
        fail=$((fail+1))
    fi
}

# The error lines EXACTLY (`line:col: message`, each line's `error:<source>:` stripped, joined by `|`), and no
# binary: a row that pins which uses are reported and which stand down. 6.7.16
refuse_at() {  # $1 label  $2 the expected error lines  $3 source
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    got=$(grep '^error' "$D/r.err" 2>/dev/null | sed 's/^error:<source>://' | tr '\n' '|' | sed 's/|$//' || true)
    if [ -s "$D/r.bin" ]; then
        printf '  FAIL: %-34s still emitted a binary (rc=%s)\n' "$1" "$rc"; fail=$((fail+1))
    elif [ "$got" != "$2" ]; then
        printf '  FAIL: %-34s error lines\n    got:  %s\n    want: %s\n' "$1" "$got" "$2"; fail=$((fail+1))
    else
        printf '  ok(refused): %-28s\n' "$1"; pass=$((pass+1))
    fi
}

_run() {  # $1 source-file -> echoes the exit code, or X when nothing was emitted
    cat "$1" | "$CC" > "$D/a.bin" 2>"$D/a.err" || true
    if [ -s "$D/a.bin" ]; then
        chmod +x "$D/a.bin"
        r=0
        ( ulimit -c 0; timeout 60 "$D/a.bin" ) >/dev/null 2>&1 || r=$?
        echo "$r"
    else
        echo "X"
    fi
}

accept() {  # $1 label  $2 source  $3 expected exit  $4 field-by-field control source
    naccept=$((naccept+1))
    printf '%s' "$2" > "$D/a1.cyr"
    got=$(_run "$D/a1.cyr")
    printf '%s' "$4" > "$D/a2.cyr"
    ctl=$(_run "$D/a2.cyr")
    if [ "$ctl" != "$3" ]; then
        printf '  FAIL: %-34s CONTROL gave %s, want %s — the expectation is wrong\n' "$1" "$ctl" "$3"
        fail=$((fail+1)); return
    fi
    if [ "$got" = "$3" ]; then
        printf '  ok(accepted): %-27s exit=%s (control %s)\n' "$1" "$got" "$ctl"; pass=$((pass+1))
    else
        printf '  FAIL: %-34s exit=%s, want %s (control %s)\n' "$1" "$got" "$3" "$ctl"
        fail=$((fail+1))
    fi
}

# Odd / Od2 are different 3 B structs; P8 / Q8 different 8 B ones; Pt 16 B (rax:rdx), Q 24 B
# (retptr), R2 a second 16 B struct. `same` / `mq` are methods, `Od2_add` an operator.
T='struct Odd { a: i8; b: i16; }
struct Od2 { c: i16; d: i8; }
struct P8 { x: i32; y: i32; }
struct Q8 { z: i64; }
struct Pt { x; y; }
struct R2 { a; b; }
struct Q { a; b; c; }
struct H { o: Odd; t: i8; u: i32; }
struct HP { p: P8; k; }
struct HQ { q: Q; n; }
impl Od2 { fn same(self): Od2 { var r: Od2; r.c = 1; r.d = 2; return r; } }
impl Q8 { fn mq(self): Q8 { var r: Q8; r.z = 5; return r; } }
impl Odd { fn dup(self): Odd { var r: Odd; r.a = 3; r.b = 4; return r; } }
impl P8 { fn dup(self): P8 { var r: P8; r.x = 6; r.y = 7; return r; } }
impl Q { fn mr(self): R2 { var r: R2; r.a = 1; r.b = 2; return r; } }
fn Od2_add(p: Od2, q: Od2): Od2 { var r: Od2; r.c = 1; r.d = 2; return r; }
fn Odd_add(p: Odd, q: Odd): Odd { var r: Odd; r.a = p.a + q.a; r.b = p.b + q.b; return r; }
fn mkod2(): Od2 { var r: Od2; r.c = 1; r.d = 2; return r; }
fn mkodd(): Odd { var r: Odd; r.a = 5; r.b = 6; return r; }
fn mkq8(): Q8 { var r: Q8; r.z = 5; return r; }
fn mkp8(): P8 { var r: P8; r.x = 8; r.y = 9; return r; }
fn mkq(): Q { var q: Q; q.a = 1; q.b = 2; q.c = 3; return q; }
fn mkr(): R2 { var q: R2; q.a = 1; q.b = 2; return q; }
'
G='struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct RB { v: Pt; n; }
fn mk<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 5; return b; }
'
E='
var r = main(); syscall(60, r);
'

echo "refusals — a struct result stored into a struct destination of another type:"
refuse "F3m h.o = y.same()  (3 B method)" "$MF" "$T"'fn main(): i64 { var y: Od2; var h: H; h.o = y.same(); return 0; }'"$E"
refuse "F3o h.o = y + y  (3 B operator)" "$MF" "$T"'fn main(): i64 { var y: Od2; var h: H; h.o = y + y; return 0; }'"$E"
refuse "F8m h.p = y.mq()  (8 B method)" "$MF" "$T"'fn main(): i64 { var y: Q8; var h: HP; h.p = y.mq(); return 0; }'"$E"
refuse "F8c h.p = mkq8()  (8 B free call)" "$MF" "$T"'fn main(): i64 { var h: HP; h.p = mkq8(); return 0; }'"$E"
refuse "A3m z = y.same()  (3 B method)" "$MA" "$T"'fn main(): i64 { var y: Od2; var z: Odd; z = y.same(); return 0; }'"$E"
refuse "A8m z = y.mq()  (8 B method)" "$MA" "$T"'fn main(): i64 { var y: Q8; var z: P8; z = y.mq(); return 0; }'"$E"
refuse "A3c z = mkod2()  (3 B free call)" "$MA" "$T"'fn main(): i64 { var z: Odd; z = mkod2(); return 0; }'"$E"
refuse "A16m p = y.mr()  (16 B method)" "$MA" "$T"'fn main(): i64 { var y: Q; var p: Pt; p.x = 9; p.y = 9; p = y.mr(); return p.x; }'"$E"
refuse "A16 p = mkr()  (16 B rax:rdx)" "$MA" "$T"'fn main(): i64 { var p: Pt; p.x = 9; p.y = 9; p = mkr(); return p.x; }'"$E"
refuse "A24 p = mkq()  (24 B retptr)" "$MA" "$T"'fn main(): i64 { var p: Pt; p.x = 9; p.y = 9; p = mkq(); return p.x; }'"$E"
refuse "AG  s = mk(r.n)  (generic)" "$MA" "$G"'fn main(): i64 { var r: RB; r.v.x = 2; r.v.y = 7; r.n = 1; var s: Box<Pt>; s.n = 0; s = mk(r.n); return s.n; }'"$E"
refuse "D3m var z: Odd = y.same()" "$MD" "$T"'fn main(): i64 { var y: Od2; var z: Odd = y.same(); return 0; }'"$E"
refuse "D3o var z: Odd = y + y" "$MD" "$T"'fn main(): i64 { var y: Od2; var z: Odd = y + y; return 0; }'"$E"
refuse "D8m var z: P8 = y.mq()" "$MD" "$T"'fn main(): i64 { var y: Q8; var z: P8 = y.mq(); return 0; }'"$E"
refuse "D3c var z: Odd = mkod2()" "$MD" "$T"'fn main(): i64 { var z: Odd = mkod2(); return 0; }'"$E"
refuse "D8c var z: P8 = mkq8()" "$MD" "$T"'fn main(): i64 { var z: P8 = mkq8(); return 0; }'"$E"
refuse "D16 var p: Pt = mkr()" "$MD" "$T"'fn main(): i64 { var p: Pt = mkr(); return p.x; }'"$E"
refuse "D24 var p: Pt = mkq()" "$MD" "$T"'fn main(): i64 { var p: Pt = mkq(); return p.x; }'"$E"
refuse "DG  var s: Box<Pt> = mk(r.n)" "$MD" "$G"'fn main(): i64 { var r: RB; r.v.x = 2; r.v.y = 7; r.n = 1; var s: Box<Pt> = mk(r.n); return s.n; }'"$E"
# 6.7.17 (D2): the inline Pt field binds Pt, so mk(r.v) reaches Box<Pt> — the same struct, accepted.
accept "AGa s = mk(r.v)  (D2, 6.7.17)" "$G"'fn main(): i64 { var r: RB; r.v.x = 2; r.v.y = 7; r.n = 1; var s: Box<Pt>; s.n = 0; s = mk(r.v); return s.v.y * 10 + s.n; }'"$E" 75 "$G"'fn main(): i64 { var s: Box<Pt>; s.v.x = 2; s.v.y = 7; s.n = 5; return s.v.y * 10 + s.n; }'"$E"
accept "DGa var s: Box<Pt> = mk(r.v)  (D2)" "$G"'fn main(): i64 { var r: RB; r.v.x = 2; r.v.y = 7; r.n = 1; var s: Box<Pt> = mk(r.v); return s.v.y * 10 + s.n; }'"$E" 75 "$G"'fn main(): i64 { var s: Box<Pt>; s.v.x = 2; s.v.y = 7; s.n = 5; return s.v.y * 10 + s.n; }'"$E"
# G3m — a top-level declaration AFTER the first top-level statement (PARSE_VAR's global arm,
# `_sc_global_receive`); the leading declaration block is replayed by EMIT_GVAR_INITS instead.
refuse "G3m var GZ: Odd = GY.same()  (top)" "$MD" "$T"'var GY = Od2 { 1, 2 };
GY.c = 3;
var GZ: Odd = GY.same();
syscall(60, 0);
'
# The same three results into a TOP-LEVEL struct-typed global, both after the first top-level
# statement (PARSE_VAR: `_scv_call_check`, `_sc_global_receive`) and in the LEADING declaration
# block (replayed by EMIT_GVAR_INITS through `_gvi_expr`). A 9-16 B result has no frame there:
# before this row it compiled clean and SIGSEGV'd reading GZ.x.
refuse "G16c var GZ: Pt = mkr()  (top)" "$MD" "$T"'var GQ = Q { 1, 2, 3 };
GQ.a = 4;
var GZ: Pt = mkr();
syscall(60, GZ.x);
'
refuse "G16m var GZ: Pt = GQ.mr()  (top)" "$MD" "$T"'var GQ = Q { 1, 2, 3 };
GQ.a = 4;
var GZ: Pt = GQ.mr();
syscall(60, GZ.x);
'
refuse "L3c var GZ: Odd = mkod2()  (lead)" "$MD" "$T"'var GZ: Odd = mkod2();
syscall(60, 0);
'
refuse "L3m var GZ: Odd = GY.same()  (lead)" "$MD" "$T"'var GY = Od2 { 1, 2 };
var GZ: Odd = GY.same();
syscall(60, 0);
'
refuse "L16c var GZ: Pt = mkr()  (lead)" "$MD" "$T"'var GZ: Pt = mkr();
syscall(60, GZ.x);
'
refuse "L16m var GZ: Pt = GQ.mr()  (lead)" "$MD" "$T"'var GQ = Q { 1, 2, 3 };
var GZ: Pt = GQ.mr();
syscall(60, GZ.x);
'
refuse "FLd var p: Pt = h.q  (field src)" "$MA" "$T"'fn main(): i64 { var h: HQ; h.n = 1; var p: Pt = h.q; return p.x; }'"$E"
refuse "FLa p = h.q  (field src)" "$MA" "$T"'fn main(): i64 { var h: HQ; h.n = 1; var p: Pt; p.x = 0; p.y = 0; p = h.q; return p.x; }'"$E"
refuse "FL8 z = h.p  (8 B field src)" "$MA" "$T"'struct HQ8 { p: Q8; }
fn main(): i64 { var h: HQ8; var z: P8; z = h.p; return 0; }'"$E"
refuse "FL3 var z: Od2 = h.o  (3 B field)" "$MA" "$T"'fn main(): i64 { var h: H; var z: Od2 = h.o; return 0; }'"$E"

# Z (6.7.9) — the SAME struct into a declaration-zone global: no frame for a 9-16 B result, refused
# by name exactly once, as the free call and the post-statement line are (see the header).
ZQ='include "lib/syscalls.cyr"
struct Q { a; b; }
struct E { a; }
struct Q3 { a; b; c; }
impl Q {
    fn mk(self): Q { var q = Q { self.a + 1, self.b + 2 }; return q; }
    fn gmk<T>(self, x: T): Q { var q = Q { self.a + x, self.b + 2 }; return q; }
    fn big(self): Q3 { var r = Q3 { 1, 2, 3 }; return r; }
}
impl E { fn mk(self): E { var e = E { self.a + 3 }; return e; } }
fn Q_add(x: Q, y: Q): Q { var r = Q { x.a + y.a, x.b + y.b }; return r; }
fn mkf(): Q { var q = Q { 5, 7 }; return q; }
var Q0: Q = Q { 4, 5 };
var Q1: Q = Q { 1, 2 };
var E0: E = E { 4 };
'
echo "the declaration zone — a 9-16 B struct result of the SAME struct has no frame (6.7.9):"
refuse "Z1 the filed repro  (zone method)" "'Q\.mk' $MT" 'include "lib/syscalls.cyr"
struct Q { a; b; }
impl Q { fn mk(self): Q { var q = Q { self.a + 1, self.b + 2 }; return q; } }
var Q0: Q = Q { 4, 5 };
var G2: Q = Q0.mk();                     # compiles; the binary SIGSEGVs (rc 139); want exit 57
syscall(60, G2.a * 10 + G2.b);
' one
refuse "Z2 = Q0.mk().mk()  (zone chain)" "'Q\.mk' $MT" "$ZQ"'var G2: Q = Q0.mk().mk();
syscall(60, G2.a * 10 + G2.b);
' one
refuse "Z3 = Q0.gmk(1)  (zone generic method)" "'Q\.gmk' $MT" "$ZQ"'var G2: Q = Q0.gmk(1);
syscall(60, G2.a * 10 + G2.b);
' one
refuse "Z4 = (Q0.mk())  (zone, wrapped)" "'Q\.mk' $MT" "$ZQ"'var G2: Q = (Q0.mk());
syscall(60, G2.a * 10 + G2.b);
' one
refuse "Z5 = Q0 + Q1  (zone operator)" "'Q_add' $MT" "$ZQ"'var G2: Q = Q0 + Q1;
syscall(60, G2.a * 10 + G2.b);
' one
refuse "Z6 = mkf()  (zone free call, as ever)" "'mkf' $MT" "$ZQ"'var G3: Q = mkf();
syscall(60, G3.a * 10 + G3.b);
' one
refuse "Z7 = Q0.big()  (zone 24 B, as ever)" "'Q\.big' $MT" "$ZQ"'var G4: Q3 = Q0.big();
syscall(60, G4.c);
' one
refuse "Z8 = Q0.mk()  (after a statement)" "'Q\.mk' $MT" "$ZQ"'syscall(1, 1, "", 0);
var G2: Q = Q0.mk();
syscall(60, G2.a * 10 + G2.b);
' one
# A line refused INSIDE its initialiser is that refusal alone: the result is not refused again.
refuse "Z9 = Q0 + Q0.mk()  (zone, right operand)" "the right operand of 'Q_add' is passed by address" "$ZQ"'var G2: Q = Q0 + Q0.mk();
syscall(60, G2.a);
' one
refuse "Z10 = Q0.gmk(nope)  (zone, bad argument)" "undefined variable 'nope'" "$ZQ"'var G2: Q = Q0.gmk(nope);
syscall(60, G2.a);
' one
# ... and after a statement, through the same `_sc_global_pair` (6.7.9: before it, two error lines).
refuse "Z11 = Q0 + Q0.mk()  (after, right operand)" "the right operand of 'Q_add' is passed by address" "$ZQ"'syscall(1, 1, "", 0);
var G2: Q = Q0 + Q0.mk();
syscall(60, G2.a);
' one
refuse "Z12 = Q0.mk() + Q1  (after, left operand)" "the left operand of 'Q_add' is passed by address" "$ZQ"'syscall(1, 1, "", 0);
var G2: Q = Q0.mk() + Q1;
syscall(60, G2.a);
' one
refuse "Z13 = Q0.gmk(nope)  (after, bad argument)" "undefined variable 'nope'" "$ZQ"'syscall(1, 1, "", 0);
var G2: Q = Q0.gmk(nope);
syscall(60, G2.a);
' one

# 6.7.16 (issues/archived/2026-10-19-pointer-struct-source-refusal-names-call-argument.md): the PU*b / PU*c rows name the `*U`
# value as written — `gu8()`, `w.pu` (they named `gu8`, `pu`, the chain's last name); PU*a / PU*e keep the name.
echo "6.7.11 — a *U of another struct returned from a struct fn is refused by name, at every size:"
MU="takes a value of that struct, or a pointer to one — got"
refuse "PU3a 3 B: return GU3;" "$MU \`GU3\` (a \`\\*U3\`)" "$(printf 'struct S3 { a: i8; b: i8; c: i8; }\nstruct U3 { x: i8; y: i8; z: i8; }\nstruct W3 { pu: *U3; }\nvar GU3: *U3 = 0;\nfn gu3(): *U3 { return GU3; }\nfn f(): S3 { return GU3; }\nfn main(): i64 { var r: S3 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU3b 3 B: return gu3();" "$MU \`gu3()\` (a \`\\*U3\`)" "$(printf 'struct S3 { a: i8; b: i8; c: i8; }\nstruct U3 { x: i8; y: i8; z: i8; }\nstruct W3 { pu: *U3; }\nvar GU3: *U3 = 0;\nfn gu3(): *U3 { return GU3; }\nfn f(): S3 { return gu3(); }\nfn main(): i64 { var r: S3 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU3c 3 B: var w: W3; return w.pu;" "$MU \`w.pu\` (a \`\\*U3\`)" "$(printf 'struct S3 { a: i8; b: i8; c: i8; }\nstruct U3 { x: i8; y: i8; z: i8; }\nstruct W3 { pu: *U3; }\nvar GU3: *U3 = 0;\nfn gu3(): *U3 { return GU3; }\nfn f(): S3 { var w: W3; return w.pu; }\nfn main(): i64 { var r: S3 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU3d 3 B: return *GU3;" "$MU \`\\*GU3\` (a \`U3\`)" "$(printf 'struct S3 { a: i8; b: i8; c: i8; }\nstruct U3 { x: i8; y: i8; z: i8; }\nstruct W3 { pu: *U3; }\nvar GU3: *U3 = 0;\nfn gu3(): *U3 { return GU3; }\nfn f(): S3 { return *GU3; }\nfn main(): i64 { var r: S3 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU3e 3 B: var pu: *U3 = GU3; return (pu);" "$MU \`pu\` (a \`\\*U3\`)" "$(printf 'struct S3 { a: i8; b: i8; c: i8; }\nstruct U3 { x: i8; y: i8; z: i8; }\nstruct W3 { pu: *U3; }\nvar GU3: *U3 = 0;\nfn gu3(): *U3 { return GU3; }\nfn f(): S3 { var pu: *U3 = GU3; return (pu); }\nfn main(): i64 { var r: S3 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU8a 8 B: return GU8;" "$MU \`GU8\` (a \`\\*U8\`)" "$(printf 'struct S8 { v; }\nstruct U8 { u; }\nstruct W8 { pu: *U8; }\nvar GU8: *U8 = 0;\nfn gu8(): *U8 { return GU8; }\nfn f(): S8 { return GU8; }\nfn main(): i64 { var r: S8 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU8b 8 B: return gu8();" "$MU \`gu8()\` (a \`\\*U8\`)" "$(printf 'struct S8 { v; }\nstruct U8 { u; }\nstruct W8 { pu: *U8; }\nvar GU8: *U8 = 0;\nfn gu8(): *U8 { return GU8; }\nfn f(): S8 { return gu8(); }\nfn main(): i64 { var r: S8 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU8c 8 B: var w: W8; return w.pu;" "$MU \`w.pu\` (a \`\\*U8\`)" "$(printf 'struct S8 { v; }\nstruct U8 { u; }\nstruct W8 { pu: *U8; }\nvar GU8: *U8 = 0;\nfn gu8(): *U8 { return GU8; }\nfn f(): S8 { var w: W8; return w.pu; }\nfn main(): i64 { var r: S8 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU8d 8 B: return *GU8;" "$MU \`\\*GU8\` (a \`U8\`)" "$(printf 'struct S8 { v; }\nstruct U8 { u; }\nstruct W8 { pu: *U8; }\nvar GU8: *U8 = 0;\nfn gu8(): *U8 { return GU8; }\nfn f(): S8 { return *GU8; }\nfn main(): i64 { var r: S8 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU8e 8 B: var pu: *U8 = GU8; return (pu);" "$MU \`pu\` (a \`\\*U8\`)" "$(printf 'struct S8 { v; }\nstruct U8 { u; }\nstruct W8 { pu: *U8; }\nvar GU8: *U8 = 0;\nfn gu8(): *U8 { return GU8; }\nfn f(): S8 { var pu: *U8 = GU8; return (pu); }\nfn main(): i64 { var r: S8 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU16a 16 B: return GU16;" "$MU \`GU16\` (a \`\\*U16\`)" "$(printf 'struct S16 { v; w; }\nstruct U16 { u; t; }\nstruct W16 { pu: *U16; }\nvar GU16: *U16 = 0;\nfn gu16(): *U16 { return GU16; }\nfn f(): S16 { return GU16; }\nfn main(): i64 { var r: S16 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU16b 16 B: return gu16();" "$MU \`gu16()\` (a \`\\*U16\`)" "$(printf 'struct S16 { v; w; }\nstruct U16 { u; t; }\nstruct W16 { pu: *U16; }\nvar GU16: *U16 = 0;\nfn gu16(): *U16 { return GU16; }\nfn f(): S16 { return gu16(); }\nfn main(): i64 { var r: S16 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU16c 16 B: var w: W16; return w.pu;" "$MU \`w.pu\` (a \`\\*U16\`)" "$(printf 'struct S16 { v; w; }\nstruct U16 { u; t; }\nstruct W16 { pu: *U16; }\nvar GU16: *U16 = 0;\nfn gu16(): *U16 { return GU16; }\nfn f(): S16 { var w: W16; return w.pu; }\nfn main(): i64 { var r: S16 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU16d 16 B: return *GU16;" "$MU \`\\*GU16\` (a \`U16\`)" "$(printf 'struct S16 { v; w; }\nstruct U16 { u; t; }\nstruct W16 { pu: *U16; }\nvar GU16: *U16 = 0;\nfn gu16(): *U16 { return GU16; }\nfn f(): S16 { return *GU16; }\nfn main(): i64 { var r: S16 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU16e 16 B: var pu: *U16 = GU16; return (pu);" "$MU \`pu\` (a \`\\*U16\`)" "$(printf 'struct S16 { v; w; }\nstruct U16 { u; t; }\nstruct W16 { pu: *U16; }\nvar GU16: *U16 = 0;\nfn gu16(): *U16 { return GU16; }\nfn f(): S16 { var pu: *U16 = GU16; return (pu); }\nfn main(): i64 { var r: S16 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU24a 24 B: return GU24;" "$MU \`GU24\` (a \`\\*U24\`)" "$(printf 'struct S24 { v; w; x; }\nstruct U24 { u; t; s; }\nstruct W24 { pu: *U24; }\nvar GU24: *U24 = 0;\nfn gu24(): *U24 { return GU24; }\nfn f(): S24 { return GU24; }\nfn main(): i64 { var r: S24 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU24b 24 B: return gu24();" "$MU \`gu24()\` (a \`\\*U24\`)" "$(printf 'struct S24 { v; w; x; }\nstruct U24 { u; t; s; }\nstruct W24 { pu: *U24; }\nvar GU24: *U24 = 0;\nfn gu24(): *U24 { return GU24; }\nfn f(): S24 { return gu24(); }\nfn main(): i64 { var r: S24 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU24c 24 B: var w: W24; return w.pu;" "$MU \`w.pu\` (a \`\\*U24\`)" "$(printf 'struct S24 { v; w; x; }\nstruct U24 { u; t; s; }\nstruct W24 { pu: *U24; }\nvar GU24: *U24 = 0;\nfn gu24(): *U24 { return GU24; }\nfn f(): S24 { var w: W24; return w.pu; }\nfn main(): i64 { var r: S24 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU24d 24 B: return *GU24;" "$MU \`\\*GU24\` (a \`U24\`)" "$(printf 'struct S24 { v; w; x; }\nstruct U24 { u; t; s; }\nstruct W24 { pu: *U24; }\nvar GU24: *U24 = 0;\nfn gu24(): *U24 { return GU24; }\nfn f(): S24 { return *GU24; }\nfn main(): i64 { var r: S24 = f(); return 0; }\nsyscall(60, main());\n')" one
refuse "PU24e 24 B: var pu: *U24 = GU24; return (pu);" "$MU \`pu\` (a \`\\*U24\`)" "$(printf 'struct S24 { v; w; x; }\nstruct U24 { u; t; s; }\nstruct W24 { pu: *U24; }\nvar GU24: *U24 = 0;\nfn gu24(): *U24 { return GU24; }\nfn f(): S24 { var pu: *U24 = GU24; return (pu); }\nfn main(): i64 { var r: S24 = f(); return 0; }\nsyscall(60, main());\n')" one


# A generic's straight-line body is REPLAYED inline at its call, and the replayed `return` is the CALLEE's: the
# 6.7.11 `*S` copy never runs there (copied, it was a struct where the call's pointer belongs — SIGSEGV, rc 139),
# and since 6.7.14 the caller's 9-16 B class does not judge it either (through 6.7.13 it was refused, "... two
# registers ... got `GPT`"): the row compiles, and `return p;` copies the struct p points at — 55.
# issues/archived/2026-10-14-generic-instance-return-takes-enclosing-fns-struct-return-class.md
accept "RP16 a generic's replayed return GPT; in a : S16 fn" 'struct S16 { v; w; }
var G16 = S16 { 4, 5 };
var GPT: *S16 = 0;
fn gq<T>(): *S16 { return GPT; }
fn f(): S16 { GPT = &G16; var p: *S16 = gq<i64>(); p.v = p.v + 1; return p; }
fn main(): i64 { var r: S16 = f(); return r.v * 10 + r.w; }
syscall(60, main());
' 55 'struct S16 { v; w; }
fn f(): S16 { var r: S16; r.v = 5; r.w = 5; return r; }
fn main(): i64 { var r: S16 = f(); return r.v * 10 + r.w; }
syscall(60, main());
'

# ... and the struct the `*S` points at, from a global / call / field / dereference (6.7.11; the VALUES at every
# size, every leg, are tests/tcyr/crossos/struct_ptrmode_return_copy.tcyr).
accept "PK8 return GP8; (a *S8 global): its struct" 'struct S8 { v; }
var G8 = S8 { 0 };
var GP8: *S8 = 0;
fn f(): S8 { return GP8; }
fn main(): i64 { G8.v = 9; GP8 = &G8; var r: S8 = f(); G8.v = 0; return r.v; }
syscall(60, main());
' 9 'struct S8 { v; }
fn main(): i64 { var r: S8; r.v = 9; return r.v; }
syscall(60, main());
'
accept "PK16 return gp16(); (a : *S16 call): its struct" 'struct S16 { v; w; }
var G16 = S16 { 0, 0 };
fn gp16(): *S16 { return &G16; }
fn f(): S16 { return gp16(); }
fn main(): i64 { G16.v = 4; G16.w = 5; var r: S16 = f(); G16.v = 0; return r.v * 10 + r.w; }
syscall(60, main());
' 45 'struct S16 { v; w; }
fn main(): i64 { var r: S16; r.v = 4; r.w = 5; return r.v * 10 + r.w; }
syscall(60, main());
'
accept "PK24 return *w.p; (a dereference of a *S24 field)" 'struct S24 { v; w; x; }
struct W { p: *S24; }
var G24 = S24 { 0, 0, 0 };
fn f(w: W): S24 { return *w.p; }
fn main(): i64 { G24.v = 1; G24.w = 2; G24.x = 3; var w: W; w.p = &G24; var r: S24 = f(w); G24.x = 0; return r.v * 100 + r.w * 10 + r.x; }
syscall(60, main());
' 123 'struct S24 { v; w; x; }
fn main(): i64 { var r: S24; r.v = 1; r.w = 2; r.x = 3; return r.v * 100 + r.w * 10 + r.x; }
syscall(60, main());
'

# U (6.7.14, issues/archived/2026-10-16-unknown-annotation-type-cascades-into-d24-refusal.md) — an UNKNOWN annotation type
# over a struct result is refused ONCE, "unknown type 'Foo'": D24's "cannot initialise 'x: Foo' from 'Q_mk', which
# returns the struct 'Q'" followed it on the same line (the free call since 6.7.11, the `&f` call, a method and an
# operator since 6.7.13, `*Foo` / `**Foo` under D14), and the zone's top-level line too. D24 does not judge an
# annotation refused at its name (`_rcv_ann_refd`, parse/decl/receive.cyr); the declaration parses on as a plain i64.
#   the tree before (the `_rcv_ann_refd` test removed)  -> RED 11: U0-U10 (2 error lines each); U11 U12 green
echo "6.7.14 — an unknown annotation type over a struct result is refused once (no D24 cascade):"
MU="unknown type 'Foo'"
UQ='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
impl Q { fn mk(self): Q { var q: Q; q.a = 333; q.b = 4; return q; } }
fn mkq(): Q { var q: Q; q.a = 333; q.b = 4; return q; }
fn Q_add(a: Q, c: Q): Q { var q: Q; q.a = a.a + c.a; q.b = 7; return q; }
struct P3 { a; b; c; }
fn mk3(a): P3 { var r: P3 = P3 { a, a + 1, a + 2 }; return r; }
'
refuse "U0 var x: Foo = b.mk()  (the filed repro)" "$MU" 'include "lib/syscalls.cyr"
struct Q { a; b; }
impl Q { fn mk(self): Q { var q: Q; q.a = 333; q.b = 4; return q; } }
fn main(): i64 {
    var b = Q { 1, 2 };
    var x: Foo = b.mk();
    return 0;
}
syscall(60, main());
' one
refuse "U1 var x: Foo = mkq()  (free call)" "$MU" "$UQ"'fn main(): i64 { var x: Foo = mkq(); return 0; }'"$E" one
refuse "U2 var x: Foo = mk3(5)  (24 B)" "$MU" "$UQ"'fn main(): i64 { var x: Foo = mk3(5); return 0; }'"$E" one
refuse "U3 var x: Str = a + c  (operator)" "unknown type 'Str'" "$UQ"'fn main(): i64 { var a = Q { 1, 2 }; var c = Q { 3, 4 }; var x: Str = a + c; return 0; }'"$E" one
refuse "U4 var x: Foo = fncall0(&mkq)" "$MU" "$UQ"'fn main(): i64 { var x: Foo = fncall0(&mkq); return 0; }'"$E" one
refuse "U5 var x: *Foo = mkq()" "$MU" "$UQ"'fn main(): i64 { var x: *Foo = mkq(); return 0; }'"$E" one
refuse "U6 var x: *Foo = b.mk()" "$MU" "$UQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: *Foo = b.mk(); return 0; }'"$E" one
refuse "U7 var x: **Foo = mkq()" "$MU" "$UQ"'fn main(): i64 { var x: **Foo = mkq(); return 0; }'"$E" one
refuse "U8 var x: Foo = (mkq())" "$MU" "$UQ"'fn main(): i64 { var x: Foo = (mkq()); var y = x + 1; return x; }'"$E" one
refuse "U9 var x: Foo = mkq()  (top, zone)" "$MU" "$UQ"'var x: Foo = mkq();
syscall(60, 0);
' one
refuse "U10 var x: Foo = b.mk()  (top, zone)" "$MU" "$UQ"'var b = Q { 1, 2 };
var x: Foo = b.mk();
syscall(60, 0);
' one
refuse "U11 var x: Foo = 5  (control)" "$MU" "$UQ"'fn main(): i64 { var x: Foo = 5; return 0; }'"$E" one
refuse "U12 var x: i64 = b.mk()  (D24 kept)" "cannot initialise 'x: i64' from 'Q\.mk'" "$UQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: i64 = b.mk(); return 0; }'"$E" one

# U13-U28 (6.7.15, issues/archived/2026-10-17-refused-annotation-type-cascades-at-field-uses.md) — a USE of a variable or parameter
# whose annotation was refused says nothing more: each `.field` read, field store and `.m()` on it printed "no struct type
# in scope for 'x'; a '.field' access needs its struct declaration" after the "unknown type 'Foo'" line (the declaration
# parses on as a plain i64). `_tn_refuse_var` (parse/types/type.cyr) marks it with the late-declaration refusal's stand-down
# (`_ann_refd_mark` / `_ann_refd_said`, parse/fn/def.cyr), per (fn, name) — a local / parameter in its fn, a global at top
# level and in every fn body. The controls: an untyped `y.a`, another fn's untyped `x`, a global named like a refused
# parameter of a fn — each still "no struct type in scope". A top-level `var P: *Foo` global took a garbage struct type
# through 6.7.15 (`P.a` added "unknown field 'a' on struct '<some name>'"); 6.7.16 stands it down too
# (issues/archived/2026-10-18-global-pointer-to-unknown-type-reads-first-struct.md; rows: type_name_refused.sh axis 7).
#   the tree before (`_tn_refuse_var` = `_tn_refuse`, no mark)  -> RED 12: U13-U24 (2-4 error lines each); U25-U28 green
echo "6.7.15 — a use of a variable whose annotation was refused is not a second error:"
MS="no struct type in scope for"
refuse "U13 var x: Foo = 5; return x.a;  (the filed repro)" "$MU" 'include "lib/syscalls.cyr"
struct Q { a; b; }
impl Q { fn mk(self): Q { var q: Q; q.a = 333; q.b = 4; return q; } }
fn mkq(): Q { var q: Q; q.a = 333; q.b = 4; return q; }
fn main(): i64 {
    var x: Foo = 5;
    return x.a;
}
syscall(60, main());
' one
refuse "U14 var x: Foo = b.mk(); x.a = 1;  (store)" "$MU" "$UQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: Foo = b.mk(); x.a = 1; return 0; }'"$E" one
refuse "U15 fn f(q: *Foo) { return q.a; }  (param)" "unknown type 'Foo' for parameter 'q'" "$UQ"'fn f(q: *Foo): i64 { return q.a; }
fn main(): i64 { return 0; }'"$E" one
refuse "U16 var x: Foo = 5; return x.m();" "$MU" "$UQ"'fn main(): i64 { var x: Foo = 5; return x.m(); }'"$E" one
refuse "U17 var X: Foo = 5; X.a  (top, zone)" "$MU" "$UQ"'var X: Foo = 5;
syscall(60, X.a);
' one
refuse "U18 var X: Foo = 5; X.a  (after a stmt)" "$MU" "$UQ"'var a = 1;
a = 2;
var X: Foo = 5;
X.a = 3;
syscall(60, X.a);
' one
refuse "U19 fn reads a refused zone global X.a" "$MU" "$UQ"'var X: Foo = 5;
fn g(): i64 { X.b = 1; return X.a + X.m(); }
syscall(60, g());
' one
refuse "U20 var p: *Foo = 0; return p.a;" "unknown type 'Foo' as the target of pointer 'p'" "$UQ"'fn main(): i64 { var p: *Foo = 0; return p.a; }'"$E" one
refuse "U21 fn f(q: Foo) { return q.a; }  (by value)" "unknown type 'Foo' for parameter 'q'" "$UQ"'fn f(q: Foo): i64 { return q.a; }
fn main(): i64 { return 0; }'"$E" one
refuse "U22 a generic's two instances" "$MU" "$UQ"'fn g<T>(v: T): i64 { var y: Foo = 5; return y.a; }
fn main(): i64 { return g(1) + g(2); }'"$E" one
refuse "U23 in a closure body" "$MU" "$UQ"'fn main(): i64 { var f = |k| { var x: Foo = 5; return x.a + k; }; return fncall1(f, 0); }'"$E" one
refuse "U24 each use: x.a = 3; x.b += 1; x.a + x.m()" "$MU" "$UQ"'fn main(): i64 { var x: Foo = 5; x.a = 3; x.b += 1; return x.a + x.m(); }'"$E" one
refuse "U25 control: var y = 5; return y.a;" "$MS 'y'" "$UQ"'fn main(): i64 { var y = 5; return y.a; }'"$E" one
refuse "U26 control: another fn's untyped x" "$MS 'x'" "$UQ"'fn f(): i64 { var x: Foo = 5; return 0; }
fn g(): i64 { var x = 5; return x.a; }
fn main(): i64 { return f() + g(); }'"$E" 2
refuse "U27 control: a global named like a refused param" "$MS 'q'" "$UQ"'fn f(q: *Foo): i64 { return 0; }
var q = 5;
syscall(60, q.a);
' 2
refuse "U28 control: a local named like a refused global" "$MS 'X'" "$UQ"'var X: Foo = 5;
fn g(): i64 { var X = 5; return X.a; }
syscall(60, g());
' 2

# SH1-SH12 (6.7.16, issues/archived/2026-10-18-refused-annotation-stand-down-silences-a-shadowing-block-variable.md) — THE STAND-DOWN
# IS THE VARIABLE'S, NOT ITS NAME'S. U13-U28's record was (fn, name), so a same-named variable in a nested or sibling
# block had its own genuine "no struct type in scope" silenced: SH1 (the filed repro, verbatim) printed only 4:12. The
# record now holds the refused declaration's slot, bound when it registers (`_ann_refd_bind`, parse/fn/def.cyr: a
# local, a parameter, a slice, a global after the fold), and a use stands down only on that slot. Each row: the exact
# error lines — the refused variable's own uses (SH2's outer `x.a`) still say nothing, the shadow's are reported.
#   the tree before (`_ann_refd_said` matching (scope, name) only)   -> RED 10: SH1 SH3-SH11 (the shadow's line missing)
#   the binding never made (`_ann_refd_bind` returning 0)           -> RED 10: as above (every record stays pending)
#   `_param_record` not binding                                      -> RED 1: SH4
#   `_gv_last_marks` not binding                                     -> RED 2: SH5 SH6
#   real tree                                                        -> GREEN
echo "6.7.16 — the refused-annotation stand-down is the refused variable's, not every same-named one's:"
SN="no struct type in scope for"
SA="; a '.field' access needs its struct declaration (missing include?)"
refuse_at "SH1 the filed repro (block shadow)" "4:12: unknown type 'Foo' for variable 'x'|5:35: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 {
    var x: Foo = 5;
    if (1) { var x = 7; return x.a; }
    return 0;
}
syscall(60, main());
'
refuse_at "SH2 the refused x's own x.a: silent" "4:12: unknown type 'Foo' for variable 'x'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 {
    var x: Foo = 5;
    if (1) { var y = x.a; x.b = 2; }
    return x.a + x.m();
}
syscall(60, main());
'
refuse_at "SH3 a sibling block's refused x" "4:21: unknown type 'Foo' for variable 'x'|5:35: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 {
    if (1) { var x: Foo = 5; var y = x.a; }
    if (1) { var x = 7; return x.a; }
    return 0;
}
syscall(60, main());
'
refuse_at "SH4 a refused parameter, shadowed" "3:9: unknown type 'Foo' for parameter 'x'|4:35: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn f(x: Foo): i64 {
    if (1) { var x = 7; return x.a; }
    return x.a;
}
syscall(60, f(1));
'
refuse_at "SH5 top level after a stmt, block" "5:8: unknown type 'Foo' for variable 'x'|6:36: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
var y = 1;
y = 2;
var x: Foo = 5;
if (1) { var x = 7; syscall(60, x.a); }
syscall(60, x.a);
'
refuse_at "SH6 a zone global, top-level block" "3:8: unknown type 'Foo' for variable 'X'|6:28: $SN 'X'$SA" 'include "lib/syscalls.cyr"
struct P { a; }
var X: Foo = 5;
var y = 1;
y = 2;
if (1) { var X = 7; y = X.a; }
syscall(60, X.a + y);
'
refuse_at "SH7 a refused late struct's annotation" "4:1: a \`struct\` declaration must come before the first top-level statement (line 3)|7:35: $SN 'q'$SA" 'include "lib/syscalls.cyr"
var a = 1;
a = 2;
struct Q { y; }
fn f(): i64 {
    var q: Q = 0;
    if (1) { var q = 7; return q.y; }
    return q.y;
}
syscall(60, f());
'
refuse_at "SH8 a refused struct's literal" "4:1: a \`struct\` declaration must come before the first top-level statement (line 3)|7:35: $SN 'q'$SA" 'include "lib/syscalls.cyr"
var a = 1;
a = 2;
struct Q { y; }
fn f(): i64 {
    var q = Q { 5 };
    if (1) { var q = 7; return q.y; }
    return q.y;
}
syscall(60, f());
'
refuse_at "SH9 the shadow's store and method" "4:12: unknown type 'Foo' for variable 'x'|5:29: $SN 'x'; a '.field' assignment needs its struct declaration (missing include?)|7:35: $SN 'x'; a method call needs its struct declaration (missing include?)" 'include "lib/syscalls.cyr"
struct P { a; }
fn f(): i64 {
    var x: Foo = 5;
    if (1) { var x = 7; x.a = 3; }
    x.a = 4;
    if (1) { var x = 8; return x.m(); }
    return x.m();
}
syscall(60, f());
'
refuse_at "SH10 a generic's two instances" "4:12: unknown type 'Foo' for variable 'x'|5:35: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct P { a; }
fn g<T>(v: T): i64 {
    var x: Foo = 5;
    if (1) { var x = 7; return x.a; }
    return x.a;
}
syscall(60, g(1) + g<i32>(2));
'
refuse_at "SH11 in a closure body" "4:39: unknown type 'Foo' for variable 'x'|4:78: $SN 'x'$SA" 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct P { a; }
fn main(): i64 { var f = |k| { var x: Foo = 5; if (1) { var x = 7; return x.a; } return x.a + k; }; return fncall1(f, 0); }
syscall(60, main());
'
refuse_at "SH12 a redeclared zone global (folded)" "4:8: unknown type 'Foo' for variable 'X'" 'include "lib/syscalls.cyr"
struct P { a; }
var X = 1;
var X: Foo = 5;
syscall(60, X.a);
'

# UC (6.7.16, issues/archived/2026-10-18-untyped-closure-capture-field-use-says-undefined-variable.md) — `.field`, a field store and
# `.m()` ON AN UNTYPED CLOSURE CAPTURE take the `sid == 0` arms an untyped local takes. PARSE_FIELD_LOAD's and
# PARSE_FIELD_STORE's capture rung (`_CL_CAP_FIELD_IDX`) answered for a struct capture only, so an untyped one fell to
# the globals and "undefined variable 'x'" — at the right column, naming the wrong fault; after a refused annotation it
# was a second error (the stand-down looked up no capture). Now the rung (`_cl_cap_fld_any`, parse/decl/field.cyr) hands any
# capture on as its capture-band index with sid 0: "no struct type in scope for 'x'" in the field / store / method
# wording, a captured vector's "SIMD vector has no named fields", and the refused-annotation stand-down, which resolves
# the capture to its declaring fn's slot through any nesting (`_cl_cap_origin`, parse/expr/closure.cyr: the closure context
# keeps its host fn, `_cl_host_fn`, and the enclosing context, `_cl_ctx_up`). The same arm calls a bounded scalar T's
# member on a captured receiver (`|| v.show()` at T = i64 was "undefined variable 'v'": tests/tcyr/crossos/
# trait_bounds.tcyr K1-K9). `--syntax-only` stays silent (UC12).
# UCG (6.7.16, the user's D96, 2026-10-20; issues/2026-10-20-closure-untyped-capture-named-like-struct-global-reads-
# global-field.md) — A CAPTURE NAMED LIKE A STRUCT GLOBAL shadows the global for `.field`, a field store and `.m()`, as
# the local does outside the closure. The rung answered -1 when a global of the name existed (a `FINDVAR >= 0` test),
# so `var x = 5; |k| x.a + k` beside `var x = Q { 7, 8 };` exited 7 — the GLOBAL's field — while `x` alone in the same
# closure read the capture (5). Now refused as UC0 is: UCG0 (the filed repro verbatim), UCG1 (a store and a method),
# UCG2 (an `i64` capture), UCG3 (an untyped `&q` capture), UCG4 (a nested closure's capture of a capture), on every leg
# (`uc_rows`), and silent under --syntax-only (UC12). Controls (x86_64): a struct-typed capture reads its own copy (UCG5),
# a closure capturing no `x` reads the global (UCG6), a plain `x` the capture (UCG7).
# Every UC row but the UC3 / UC4 controls runs on x86_64 and again from the aarch64, cx and PE compilers (CPX, `uc_rows`).
# (Mutants: a scratch copy of the tree with the one change, its build/cycc; CPX's cross compilers come from it too.
# Re-measured 2026-10-20 after the review's CPX extension:)
#   the tree before (4b6958340)                         -> RED 48: UC0-UC2 UC5-UC11 UC13 UC14 ("undefined variable"),
#                                                          x4 legs (x86_64, CPX aarch64 / cx / PE)
#   `_cl_cap_fld_any` = `_CL_CAP_FIELD_IDX` (the rung)   -> RED 48: the same
#   `_ann_refd_said` without its capture arm             -> RED 24: UC2 UC7-UC11 (a second, no-struct error) x4 legs
#   `_cl_cap_origin` not following `_cl_ctx_up`          -> RED 8: UC8 UC10 (a capture of a capture) x4 legs
#   the tree before D96 (4ae0873f3: the `FINDVAR >= 0` exit) -> RED 20: UCG0-UCG4 (compiled: the global's field) x4 legs
echo "6.7.16 — .field / a field store / .m() on an untyped closure capture is an untyped local's:"
SM="; a method call needs its struct declaration (missing include?)"
SS="; a '.field' assignment needs its struct declaration (missing include?)"
UCA='include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x = 5; var f = |k| { return x.a + k; }; return fncall1(f, 0); }
syscall(60, main());
'
UCB='include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x = 5; var f = |k| { x.a = k; return x.m(); }; return fncall1(f, 0); }
syscall(60, main());
'
UCC='include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Foo = 5; var f = |k| { return x.a + k; }; return fncall1(f, 0); }
syscall(60, main());
'
UCG='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
var x = Q { 7, 8 };
fn main(): i64 { var x = 5; var f = |k| { return x.a + k; }; return fncall1(f, 0); }
syscall(60, main());
'
UCGH='include "lib/syscalls.cyr"
struct Q { a; b; }
impl Q { fn m(self): i64 { return self.b; } }
var x = Q { 7, 8 };
'
refuse_at "UC0 |k| x.a + k  (the filed repro)" "3:54: $SN 'x'$SA" "$UCA"
refuse_at "UC1 x.a = k; x.m()  (store, method)" "3:47: $SN 'x'$SS|3:62: $SN 'x'$SM" "$UCB"
refuse_at "UC2 var x: Foo = 5; |k| x.a  (refused)" "3:25: unknown type 'Foo' for variable 'x'" "$UCC"
refuse_at "UC3 control: outside the closure" "3:39: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x = 5; return x.a; }
syscall(60, main());
'
accept "UCG5 control: a struct capture, a struct global" "$UCGH"'fn main(): i64 { var x: Q = Q { 1, 2 }; var f = |k| { return x.a * 10 + x.m() + k; }; return fncall1(f, 0); }
syscall(60, main());
' 12 'syscall(60, 12);'
accept "UCG6 control: no x captured: the global" "$UCGH"'fn main(): i64 { var y = 5; var f = |k| { return x.a * 10 + x.m() + k + y; }; return fncall1(f, 0); }
syscall(60, main());
' 83 'syscall(60, 83);'
accept "UCG7 control: a plain x is the capture" "$UCGH"'fn main(): i64 { var x = 5; var f = |k| { return x + k; }; return fncall1(f, 1); }
syscall(60, main());
' 6 'syscall(60, 6);'
accept "UC4 control: a struct-typed capture" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct Q { a; b; }
fn main(): i64 { alloc_init(); var x: Q = Q { 1, 2 }; var f = |k| { return x.a + k; }; return fncall1(f, 0); }
syscall(60, main());
' 1 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Q = Q { 1, 2 }; return x.a; }
syscall(60, main());
'
# UC5-UC11, UC13, UC14 and UC12 run as one function: on x86_64 here, and again from every cross compiler (CPX,
# `cross_rows` below) — the brief's acceptance is each UC row on x86_64 / aarch64 / cx / PE. $1 = the label prefix.
uc_rows() {
    refuse_at "${1}UC5 a captured f64v2's .a" "3:57: SIMD vector has no named fields" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var v: f64v2; var f = |k| { return v.a + k; }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC6 a nested closure's capture of a capture" "3:68: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x = 5; var f = |k| { var g = |j| { return x.a + j; }; return fncall1(g, k); }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC7 refused: store, method, field" "3:25: unknown type 'Foo' for variable 'x'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Foo = 5; var f = |k| { x.a = k; return x.m() + x.b; }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC8 refused, read by a nested closure" "3:25: unknown type 'Foo' for variable 'x'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Foo = 5; var f = |k| { var g = |j| { return x.a + j; }; return fncall1(g, k); }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC9 refused in a closure, nested read" "3:39: unknown type 'Foo' for variable 'x'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var f = |k| { var x: Foo = 5; var g = |j| { return x.a + j; }; return fncall1(g, k); }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC10 refused, two closures deep" "3:25: unknown type 'Foo' for variable 'x'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Foo = 5; var f = |k| { var g = |j| { var h = || x.a; return fncall0(h) + j; }; return fncall1(g, k); }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UC11 a refused parameter, captured" "3:10: unknown type 'Foo' for parameter 'q'" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(q: *Foo): i64 { var f = |k| { return q.a + k; }; return fncall1(f, 0); }
fn main(): i64 { return 0; }
syscall(60, main());
'
    refuse_at "${1}UC13 the shadow of a refused x, captured" "3:25: unknown type 'Foo' for variable 'x'|3:84: $SN 'x'$SA" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var x: Foo = 5; if (1 == 1) { var x = 7; var f = |k| { return x.a + k; }; return fncall1(f, 0); } return 0; }
syscall(60, main());
'
    refuse_at "${1}UC14 y.m<i64>(1) on a capture" "3:58: $SN 'y'$SM" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn main(): i64 { var y = 5; var f = |k| { return y.m<i64>(1) + k; }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UCG0 D96: the filed repro (a struct global x)" "5:54: $SN 'x'$SA" "$UCG"
    refuse_at "${1}UCG1 D96: a store and a method" "5:47: $SN 'x'$SS|5:62: $SN 'x'$SM" "$UCGH"'fn main(): i64 { var x = 5; var f = |k| { x.a = k; return x.m(); }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UCG2 D96: an i64 capture" "5:59: $SN 'x'$SA" "$UCGH"'fn main(): i64 { var x: i64 = 5; var f = |k| { return x.b + k; }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UCG3 D96: an untyped &q capture" "5:75: $SN 'x'$SA" "$UCGH"'fn main(): i64 { var q = Q { 3, 4 }; var x = &q; var f = |k| { return x.b + k; }; return fncall1(f, 0); }
syscall(60, main());
'
    refuse_at "${1}UCG4 D96: a nested closure's capture" "5:68: $SN 'x'$SA" "$UCGH"'fn main(): i64 { var x = 5; var f = |k| { var g = |j| { return x.a + j; }; return fncall1(g, k); }; return fncall1(f, 0); }
syscall(60, main());
'
    # UC12: --syntax-only (cyrius lint) — silent, rc 0, as for an untyped local.
    for so in UCA UCB UCC UCG; do
        eval "src=\$$so"
        printf '%s' "$src" > "$D/so.cyr"
        rc=0; "$CC" --syntax-only < "$D/so.cyr" > /dev/null 2> "$D/so.err" || rc=$?
        nrefuse=$((nrefuse+1))
        if [ "$rc" -eq 0 ] && ! grep -q '^error\|^warning' "$D/so.err"; then
            printf '  ok(silent): %sUC12 --syntax-only %s\n' "$1" "$so"; pass=$((pass+1))
        else
            printf '  FAIL: %sUC12 --syntax-only %s rc=%s: %s\n' "$1" "$so" "$rc" "$(head -1 "$D/so.err")"; fail=$((fail+1))
        fi
    done
}
uc_rows ""

# AS (6.7.14, the user's decision D27 (a), 2026-10-16; issues/2026-10-16-struct-call-result-assigned-to-scalar-keeps-
# first-word.md) — a struct result over 8 B ASSIGNED to a scalar (a local, a parameter or a global declared `: i64`,
# `: u8`, `: f64`, `: cstring`, any annotation naming no struct) is refused with D24's words, "cannot assign 'x: i64'
# from 'mkp', which returns the struct 'Q' - declare 'x: Q' or bind a field", once per statement: the free call, a
# method, an operator, a known `&f` callee, a classic-for init and step, in parentheses, in a fn and at top level.
# Through 6.7.13 each stored the struct's first word, narrowed (the three filed repros exited 77), silently. A struct of
# 8 B or less and a `Str` keep their word (AK1 AK2); a `: bool` keeps its own refusal (AS21); over 16 B at top level the
# call's no-frame refusal is the one error (AS20). The destination's annotation is its declaration's in scope (AS19:
# a closed block's `var x: u8` is not the `x: i64` assigned).
#   the tree before (6.7.14 receives R2)                 -> RED 25: every AS row but AS20 AS21 (compiled)
#   `_try_struct_call_assign` without its `_asa_call`    -> RED 12: AS0 AS1-AS4 AS12-AS14 AS16-AS19
#   `_pcmpe_struct_assign` without its `_asa_rec`        -> RED 13: AS0m AS0o AS0oy AS0og AS5-AS11 AS15 AS22
#   `_asa_back` not stepping over a closed `}` / `)`     -> RED 1: AS19 (named 'x: u8')
#   `_asa_back` without its `_asa_for_hdr` (AF, below)   -> RED 8: AF1-AF4 AF6 (built), AF5 AFK1 AFK2 (the outer 'x: i64')
echo "6.7.14 (D27) — a struct result over 8 B assigned to a scalar is refused by name:"
AR=docs/development/issues/repros/2026-10-16-struct-call-result-assigned-to-scalar-keeps-first-word
AM="cannot assign 'x: i64' from 'mkp', which returns the struct 'Q' - declare 'x: Q' or bind a field"
AQ='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
struct Q3 { a; b; c; }
struct P1 { a; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn mk3(): Q3 { var q: Q3; q.a = 333; q.b = 4; q.c = 5; return q; }
fn mk1(): P1 { var q: P1; q.a = 333; return q; }
impl Q { fn mk(self): Q { var q: Q; q.a = 333; q.b = 4; return q; } }
impl Q3 { fn mk(self): Q3 { var q: Q3; q.a = 333; return q; } }
fn Q_add(l: *Q, r: *Q): Q { var q: Q; q.a = l.a + r.a; q.b = l.b + r.b; return q; }
var G: i64 = 0;
var GU: u8 = 0;
'
refuse "AS0 x = mkp()  (the filed repro)" "$AM" "$(cat $AR.cyr)" one
refuse "AS0m x = b.mk()  (the filed repro)" "cannot assign 'x: i64' from 'Q\.mk', which returns the struct 'Q'" "$(cat $AR-method.cyr)" one
refuse "AS0o x = a + c  (the filed repro)" "cannot assign 'x: i64' from 'Q_add', which returns the struct 'Q'" "$(cat $AR-operator.cyr)" 3
refuse "AS0oy y = a + c  (u8, same)" "cannot assign 'y: u8' from 'Q_add'" "$(cat $AR-operator.cyr)" 3
refuse "AS0og G = a + c  (global, same)" "cannot assign 'G: i64' from 'Q_add'" "$(cat $AR-operator.cyr)" 3
refuse "AS1 x = mkp()  (u8 local)" "cannot assign 'x: u8' from 'mkp'" "$AQ"'fn main(): i64 { var x: u8 = 0; x = mkp(); return x; }'"$E" one
refuse "AS2 x = mkp()  (f64 local)" "cannot assign 'x: f64' from 'mkp'" "$AQ"'fn main(): i64 { var x: f64 = 0.0; x = mkp(); return 7; }'"$E" one
refuse "AS3 G = mkp()  (global, in a fn)" "cannot assign 'G: i64' from 'mkp'" "$AQ"'fn main(): i64 { G = mkp(); return G; }'"$E" one
refuse "AS4 G = mkp()  (global, top level)" "cannot assign 'G: i64' from 'mkp'" "$AQ"'G = mkp();
syscall(60, G);
' one
refuse "AS5 x = b.mk()  (u8 local)" "cannot assign 'x: u8' from 'Q\.mk'" "$AQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: u8 = 0; x = b.mk(); return x; }'"$E" one
refuse "AS6 x = b.mk()  (f64 local)" "cannot assign 'x: f64' from 'Q\.mk'" "$AQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: f64 = 0.0; x = b.mk(); return 7; }'"$E" one
refuse "AS7 G = B.mk()  (top level)" "cannot assign 'G: i64' from 'Q\.mk'" "$AQ"'var B = Q { 1, 2 };
G = B.mk();
syscall(60, G);
' one
refuse "AS8 x = a + c  (f64 local)" "cannot assign 'x: f64' from 'Q_add'" "$AQ"'fn main(): i64 { var a = Q { 300, 2 }; var c = Q { 33, 2 }; var x: f64 = 0.0; x = a + c; return 7; }'"$E" one
refuse "AS9 x = fncall0(&mkp)" "$AM" "$AQ"'fn main(): i64 { var x: i64 = 0; x = fncall0(&mkp); return x; }'"$E" one
refuse "AS10 x = callptr(&mkp)  (u8)" "cannot assign 'x: u8' from 'mkp'" "$AQ"'fn main(): i64 { var x: u8 = 0; x = callptr(&mkp); return x; }'"$E" one
refuse "AS11 GU = fncall0(&mkp)  (top level)" "cannot assign 'GU: u8' from 'mkp'" "$AQ"'GU = fncall0(&mkp);
syscall(60, GU);
' one
refuse "AS12 for (..; ..; x = mkp())  (a step)" "$AM" "$AQ"'fn main(): i64 { var x: i64 = 0; var i = 0; for (i = 0; i < 1; x = mkp()) { i = i + 1; } return x; }'"$E" one
refuse "AS13 for (x = mkp(); ..)  (an init)" "$AM" "$AQ"'fn main(): i64 { var x: i64 = 0; for (x = mkp(); x < 0; x = x + 1) { } return x; }'"$E" one
refuse "AS14 x = mk3()  (24 B)" "cannot assign 'x: i64' from 'mk3', which returns the struct 'Q3'" "$AQ"'fn main(): i64 { var x: i64 = 0; x = mk3(); return x; }'"$E" one
refuse "AS15 x = b.mk()  (24 B method)" "cannot assign 'x: i64' from 'Q3\.mk'" "$AQ"'fn main(): i64 { var b = Q3 { 1, 2, 3 }; var x: i64 = 0; x = b.mk(); return x; }'"$E" one
refuse "AS16 x = mkp()  (an i64 parameter)" "$AM" "$AQ"'fn f(x: i64): i64 { x = mkp(); return x; }
fn main(): i64 { return f(1); }'"$E" one
refuse "AS17 x = (mkp())  (in parentheses)" "$AM" "$AQ"'fn main(): i64 { var x: i64 = 0; x = (mkp()); return x; }'"$E" one
refuse "AS18 x = mkp()  (a cstring local)" "cannot assign 'x: cstring' from 'mkp'" "$AQ"'fn main(): i64 { var x: cstring = 0; x = mkp(); return 5; }'"$E" one
refuse "AS19 x = mkp()  (a closed block's x: u8)" "$AM" "$AQ"'fn main(): i64 { var x: i64 = 0; if (x == 0) { var x: u8 = 1; x = 2; } x = mkp(); return x; }'"$E" one
refuse "AS20 G = mk3()  (top level, 24 B: no frame)" "$MT" "$AQ"'G = mk3();
syscall(60, G);
' one
refuse "AS21 x = mkp()  (a bool keeps its refusal)" "cannot assign a value that is not a bool to bool 'x'" "$AQ"'fn main(): i64 { var x: bool = false; x = mkp(); return 5; }'"$E" one
refuse "AS22 x = (b.mk())  (in parentheses)" "cannot assign 'x: i64' from 'Q\.mk'" "$AQ"'fn main(): i64 { var b = Q { 1, 2 }; var x: i64 = 0; x = (b.mk()); return x; }'"$E" one
accept "AK1 x = mk1()  (8 B: the word)" "$AQ"'fn main(): i64 { var x: i64 = 0; x = mk1(); var y: u8 = 0; y = mk1(); return x - 300 + y; }'"$E" 110 \
    "$AQ"'fn main(): i64 { var x: i64 = 333; var y: u8 = 77; return x - 300 + y; }'"$E"
accept "AK2 x = mks()  (a Str: the handle)" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn mks(): Str { return str_from("abcde"); }
fn main(): i64 { alloc_init(); var x: i64 = 0; x = mks(); var s: Str = x; return s.len(); }
syscall(60, main());
' 5 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn main(): i64 { alloc_init(); var s: Str = str_from("abcde"); return s.len(); }
syscall(60, main());
'
accept "AK3 x = mkp().a  (bind a field)" "$AQ"'fn main(): i64 { var x: i64 = 0; x = mkp().a; var b = Q { 1, 2 }; var y: u8 = 0; y = b.mk().b; return x - 300 + y; }'"$E" 37 \
    "$AQ"'fn main(): i64 { var x: i64 = 333; var y: u8 = 4; return x - 300 + y; }'"$E"
# AF — a classic-for header's `var` is in its body's scope, though the walk steps over the header as a closed `( )`
# (`_asa_for_hdr`, the 6.7.14 receives review): the header's `x: u8` is the destination (AF1-AF4 AF6 stored the word
# silently, exit 77; AF5 was refused naming the outer 'x: i64'), and an untyped header `x` shadowing an outer `x: i64`
# is that untyped `x` (AFK1 AFK2: through 6.7.14's review they were refused naming the outer 'x: i64'; through 6.7.14
# they kept the word, exit 77; since 6.7.15's D33 an untyped destination is refused, naming the header's 'x').
refuse "AF1 for (var x: u8 ..) { x = mkp(); }" "cannot assign 'x: u8' from 'mkp'" "$AQ"'fn main(): i64 { var r = 0; for (var x: u8 = 0; x < 1; x = x + 1) { x = mkp(); r = x; } return r; }'"$E" one
refuse "AF2 for (var x: u8 ..) { x = b.mk(); }" "cannot assign 'x: u8' from 'Q\.mk'" "$AQ"'fn main(): i64 { var r = 0; var b = Q { 1, 2 }; for (var x: u8 = 0; x < 1; x = x + 1) { x = b.mk(); r = x; } return r; }'"$E" one
refuse "AF3 for (var x: u8 ..) { x = a + c; }" "cannot assign 'x: u8' from 'Q_add'" "$AQ"'fn main(): i64 { var r = 0; var a = Q { 300, 2 }; var c = Q { 33, 2 }; for (var x: u8 = 0; x < 1; x = x + 1) { x = a + c; r = x; } return r; }'"$E" one
refuse "AF4 for (var x: u8 ..) { x = fncall0(&mkp); }" "cannot assign 'x: u8' from 'mkp'" "$AQ"'fn main(): i64 { var r = 0; for (var x: u8 = 0; x < 1; x = x + 1) { x = fncall0(&mkp); r = x; } return r; }'"$E" one
refuse "AF5 for (var x: u8 ..) { if (..) { x = mkp(); } }" "cannot assign 'x: u8' from 'mkp'" "$AQ"'fn main(): i64 { var x: i64 = 0; var r = 0; for (var x: u8 = 0; x < 1; x = x + 1) { if (r == 0) { x = mkp(); } r = x; } return r; }'"$E" one
refuse "AF6 for (var x: u8 ..) { x = mkp(); }  (top level)" "cannot assign 'x: u8' from 'mkp'" "$AQ"'var r = 0;
for (var x: u8 = 0; x < 1; x = x + 1) { x = mkp(); r = x; }
syscall(60, r);
' one
UM="cannot assign 'x' from 'mkp', which returns the struct 'Q' - declare 'x: Q' or bind a field"
refuse "AFK1 x: i64; for (var x = 0 ..) { x = mkp(); }" "$UM" "$AQ"'fn main(): i64 { var x: i64 = 0; var r = 0; for (var x = 0; x < 1; x = x + 1) { x = mkp(); r = x; } return r; }'"$E" one
refuse "AFK2 x: i64; for (var a, x = two() ..) { x = mkp(); }" "$UM" "$AQ"'fn two(): (i64, i64) { return (1, 2); }
fn main(): i64 { var x: i64 = 0; var r = 0; for (var a, x = two(); a < 2; a = a + 1) { x = mkp(); r = x; } return r; }'"$E" one

# AP (6.7.15, the user's decision D32 (a), 2026-10-18; issues/2026-10-17-struct-result-assigned-to-pointer-or-untyped-
# scalar-keeps-first-word.md) — a struct result over 8 B ASSIGNED to a `*T` (a local, a parameter or a global declared
# `*i64`, `*u8`, `**Q`, any `*T` but `*S` of the result's own struct) is refused with D14's words, "cannot assign
# 'p: *i64' from 'mkp', which returns the struct 'Q' - declare 'p: Q' and take `&p`", once: the free call, a method, an
# operator, a known `&f` callee, a for step, in parentheses, in a fn and at top level. Through 6.7.14 each stored the
# struct's first word as the pointer (the filed repro faulted at `*p`, 139), with no diagnostic or only the
# typed-pointer warning. A `*Q` destination of the same struct copies through the pointer, as since 6.7.10 (APK1); a
# struct of 8 B or less keeps its word (APK2).
# AU (the user's decision D33 (a)) — the same into an UNTYPED destination (`var x = 0;`, an untyped parameter or
# global, a destructure name, a for-in name, a closure's parameter): D27's words without an annotation, "cannot assign
# 'x' from 'mkp', which returns the struct 'Q' - declare 'x: Q' or bind a field". Through 6.7.14 each kept the first
# word (the filed repro exited 77). 8 B or less and a `Str` keep their word (AUK1 AUK3); a variable declared from the
# struct copies (AUK2); a closure's capture keeps its own one refusal (AUK4).
#   the tree before (6.7.15 receives R3, D31's commit)   -> RED 31: AP0-AP13, AU0-AU14, AFK1 AFK2 (compiled)
#   the tree before D33 (D32's commit)                   -> RED 17: AU0-AU14 AFK1 AFK2 (compiled)
#   `_asa_judge` without its `_asa_ptr` arm               -> RED 14: AP0-AP13 (compiled)
#   `_asa_judge` without its untyped (`a == 0`) arm       -> RED 17: AU0-AU14 AFK1 AFK2 (compiled)
#   `_asa_ann` answering 0 for a name that is no variable -> RED 1: AUK5 (two errors)
# `_asa_ptr`'s own-struct test is a guard no row reaches: a `*Q` destination of the result's struct is a handle,
# copied before `_asa_refuse` (APK1 builds and copies with the test removed — measured).
echo "6.7.15 (D32 / D33) — a struct result over 8 B assigned to a *T or an untyped variable is refused by name:"
PM="cannot assign 'p: \*i64' from 'mkp', which returns the struct 'Q' - declare 'p: Q' and take \`&p\`"
PQ="$AQ"'var GP: *i64 = 0;
var GW = 0;
fn two(): (f64, f64) { return (1.5, 2.5); }
'
refuse "AP0 p = mkp() into *i64  (the filed repro)" "$PM" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn main(): i64 {
    var p: *i64 = 0;
    p = mkp();
    return *p;
}
syscall(60, main());
' one
refuse "AP1 p = mkp()  (a *u8 local)" "cannot assign 'p: \*u8' from 'mkp', which returns the struct 'Q' - declare 'p: Q' and take" "$PQ"'fn main(): i64 { var p: *u8 = 0; p = mkp(); return 1; }'"$E" one
refuse "AP2 p = mkp()  (a *i64 parameter)" "$PM" "$PQ"'fn f(p: *i64): i64 { p = mkp(); return 1; }
fn main(): i64 { return f(0); }'"$E" one
refuse "AP3 GP = mkp()  (a *i64 global, in a fn)" "cannot assign 'GP: \*i64' from 'mkp'.* take \`&GP\`" "$PQ"'fn main(): i64 { GP = mkp(); return 1; }'"$E" one
refuse "AP4 GP = mkp()  (top level)" "cannot assign 'GP: \*i64' from 'mkp'" "$PQ"'GP = mkp();
syscall(60, 1);
' one
refuse "AP5 p = b.mk()  (a method)" "cannot assign 'p: \*i64' from 'Q\.mk', which returns the struct 'Q'" "$PQ"'fn main(): i64 { var b = Q { 1, 2 }; var p: *i64 = 0; p = b.mk(); return 1; }'"$E" one
refuse "AP6 p = a + c  (an operator)" "cannot assign 'p: \*i64' from 'Q_add'" "$PQ"'fn main(): i64 { var a = Q { 1, 2 }; var c = Q { 3, 4 }; var p: *i64 = 0; p = a + c; return 1; }'"$E" one
refuse "AP7 p = fncall0(&mkp)" "$PM" "$PQ"'fn main(): i64 { var p: *i64 = 0; p = fncall0(&mkp); return 1; }'"$E" one
refuse "AP8 p = callptr(&mkp)  (*u8)" "cannot assign 'p: \*u8' from 'mkp'" "$PQ"'fn main(): i64 { var p: *u8 = 0; p = callptr(&mkp); return 1; }'"$E" one
refuse "AP9 for (..; ..; p = mkp())  (a step)" "$PM" "$PQ"'fn main(): i64 { var p: *i64 = 0; for (var i = 0; i < 1; p = mkp()) { i = i + 1; } return 1; }'"$E" one
refuse "AP10 p = mk3()  (24 B)" "cannot assign 'p: \*i64' from 'mk3', which returns the struct 'Q3' - declare 'p: Q3'" "$PQ"'fn main(): i64 { var p: *i64 = 0; p = mk3(); return 1; }'"$E" one
refuse "AP11 p = (mkp())  (in parentheses)" "$PM" "$PQ"'fn main(): i64 { var p: *i64 = 0; p = (mkp()); return 1; }'"$E" one
refuse "AP12 GP = B.mk()  (top level, a method)" "cannot assign 'GP: \*i64' from 'Q\.mk'" "$PQ"'var B = Q { 1, 2 };
GP = B.mk();
syscall(60, 1);
' one
refuse "AP13 p = mkp()  (a **Q local)" "cannot assign 'p: \*\*Q' from 'mkp'" "$PQ"'fn main(): i64 { var q: Q; var pq: *Q = &q; var p: **Q = &pq; p = mkp(); return 1; }'"$E" one
accept "APK1 p = mkp() into *Q  (copies through p)" "$PQ"'fn main(): i64 { var q: Q; q.a = 1; q.b = 2; var p: *Q = &q; p = mkp(); return q.b - 400; }'"$E" 44 \
    "$PQ"'fn main(): i64 { var q: Q; q.a = 333; q.b = 444; return q.b - 400; }'"$E"
accept "APK2 p = mk1() into *i64  (8 B: the word)" "$PQ"'fn main(): i64 { var p: *i64 = 0; p = mk1(); var w = p; return w - 300; }'"$E" 33 \
    "$PQ"'fn main(): i64 { var p = 333; return p - 300; }'"$E"
refuse "AU0 x = mkp() into var x = 0  (the filed repro)" "$UM" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn main(): i64 {
    var x = 0;
    x = mkp();
    return x;
}
syscall(60, main());
' one
refuse "AU1 x = mkp()  (an untyped parameter)" "$UM" "$PQ"'fn f(x): i64 { x = mkp(); return x; }
fn main(): i64 { return f(0); }'"$E" one
refuse "AU2 GW = mkp()  (an untyped global, in a fn)" "cannot assign 'GW' from 'mkp', which returns the struct 'Q' - declare 'GW: Q' or bind a field" "$PQ"'fn main(): i64 { GW = mkp(); return GW; }'"$E" one
refuse "AU3 GW = mkp()  (top level)" "cannot assign 'GW' from 'mkp'" "$PQ"'GW = mkp();
syscall(60, GW);
' one
refuse "AU4 a = mkp()  (a destructure name)" "cannot assign 'a' from 'mkp'" "$PQ"'fn main(): i64 { var q, a = two(); a = mkp(); return 1; }'"$E" one
refuse "AU5 x = b.mk()  (a method)" "cannot assign 'x' from 'Q\.mk', which returns the struct 'Q'" "$PQ"'fn main(): i64 { var b = Q { 1, 2 }; var x = 0; x = b.mk(); return x; }'"$E" one
refuse "AU6 x = a + c  (an operator)" "cannot assign 'x' from 'Q_add'" "$PQ"'fn main(): i64 { var a = Q { 1, 2 }; var c = Q { 3, 4 }; var x = 0; x = a + c; return x; }'"$E" one
refuse "AU7 x = fncall0(&mkp)" "$UM" "$PQ"'fn main(): i64 { var x = 0; x = fncall0(&mkp); return x; }'"$E" one
refuse "AU8 x = callptr(&mkp)" "$UM" "$PQ"'fn main(): i64 { var x = 0; x = callptr(&mkp); return x; }'"$E" one
refuse "AU9 for (..; ..; x = mkp())  (a step)" "$UM" "$PQ"'fn main(): i64 { var x = 0; for (var i = 0; i < 1; x = mkp()) { i = i + 1; } return x; }'"$E" one
refuse "AU10 x = mk3()  (24 B)" "cannot assign 'x' from 'mk3', which returns the struct 'Q3'" "$PQ"'fn main(): i64 { var x = 0; x = mk3(); return x; }'"$E" one
refuse "AU11 x = (mkp())  (in parentheses)" "$UM" "$PQ"'fn main(): i64 { var x = 0; x = (mkp()); return x; }'"$E" one
# AU12's leading `var t` puts the closure's parameter off slot 0, which Q_add's `l: *Q` left typed; since 6.7.16 the
# parameter is untyped in any slot (CP0-CP7 below).
refuse "AU12 |x| { x = mkp(); }  (a closure's parameter)" "$UM" "$PQ"'fn main(): i64 { var t = 1; var k = |x| { x = mkp(); return x; }; return callptr(k, t); }'"$E" one
refuse "AU13 for x in 0..3 { x = mkp(); }  (a for-in name)" "$UM" "$PQ"'fn main(): i64 { for x in 0..3 { x = mkp(); } return 1; }'"$E" one
accept "AUK1 x = mk1() into var x = 0  (8 B: the word)" "$PQ"'fn main(): i64 { var x = 0; x = mk1(); return x - 300; }'"$E" 33 \
    "$PQ"'fn main(): i64 { var x = 333; return x - 300; }'"$E"
accept "AUK2 var x = mkp(); x = mkp();  (copies)" "$PQ"'fn main(): i64 { var x = mkp(); x.b = 1; x = mkp(); return x.b - 400; }'"$E" 44 \
    "$PQ"'fn main(): i64 { var x: Q; x.a = 333; x.b = 444; return x.b - 400; }'"$E"
accept "AUK3 x = mks() into var x = 0  (a Str: the handle)" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn mks(): Str { return str_from("abcde"); }
fn main(): i64 { alloc_init(); var x = 0; x = mks(); var s: Str = x; return s.len(); }
syscall(60, main());
' 5 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
fn main(): i64 { alloc_init(); var s: Str = str_from("abcde"); return s.len(); }
syscall(60, main());
'
refuse "AU14 GW2 = mkp()  (a global destructure name declared below)" "cannot assign 'GW2' from 'mkp'" "$PQ"'fn main(): i64 { GW2 = mkp(); return 1; }
var GW1, GW2 = two();'"$E" one
refuse "AUK5 undefx = mkp()  (an undefined name: its own error)" "undefined variable 'undefx'" "$PQ"'fn main(): i64 { undefx = mkp(); return 1; }'"$E" one
refuse "AUK4 t = mkp() on a capture  (its own refusal)" "'t' is captured by value; a captured name is not assignable in a closure" "$PQ"'fn main(): i64 { var t = 0; var k = |y| { t = mkp(); return t + y; }; return callptr(k, 0); }'"$E" one

# CP (6.7.16, issues/archived/2026-10-18-closure-parameter-keeps-an-earlier-fns-slot-type.md) — A CLOSURE'S PARAMETER IS UNTYPED
# IN EVERY SLOT. The closure prologue (`_PARSE_FACTOR_IMPL`'s `|params|` arm) wrote only a parameter's name and depth
# word; the slot's type word (GLTYPE) and slice word are kept per slot INDEX across fns, so a parameter in the slot an
# earlier fn's typed local or parameter used (here `fn h(w: *Q)`, slot 0) was read as that type: `x.b`, `x.m()` and
# `x.b = 5` compiled through *Q and faulted (rc 0, exit 139), and `x = mkp()` copied the struct through x (exit 139)
# where D33 refuses it. Now each parameter (and the hidden env slot) is declared by `_cl_param_slot` (parse/fn/call_named.cyr),
# which resets the type words as PARSE_FN_DEF's untyped parameter does: each is refused as an untyped name's. CP6 /
# CP7: a plain use is unchanged (exit 42), and an earlier `fn h(w: f64)` no longer makes `x + 1` "f64 arithmetic with
# a non-f64 right operand". CPX (the end): CP0 / CP1 from the aarch64, cx and PE compilers.
#   the tree before (13200c3d1)                          -> RED 7: CP0-CP5 (compiled), CP7 (the f64 warning)
#   `_cl_param_slot` without its SLTYPE reset            -> RED 7: the same
#   the env slot left on its old writes                  -> GREEN (no use reads the env slot's type: a guard)
echo "6.7.16 — a closure's parameter is untyped whatever an earlier fn left in its slot:"
NSF="no struct type in scope for 'x'; a '.field' access needs its struct declaration (missing include?)"
CPA='include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(w: *Q): i64 { return 0; }
fn main(): i64 { var k = |x| { return x.b; }; return callptr(k, 0); }
syscall(60, main());
'
CPB='include "lib/syscalls.cyr"
struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn h(x: *Q): i64 { return 0; }
fn main(): i64 { var k = |x| { x = mkp(); return x; }; return callptr(k, 0); }
syscall(60, main());
'
refuse_at "CP0 |x| x.b after fn h(w: *Q)  (the filed repro)" "4:42: $NSF" "$CPA"
refuse_at "CP1 |x| { x = mkp(); }  (the filed D33 row)" "5:36: $UM" "$CPB"
refuse_at "CP2 |x| x.m()  (a method)" "5:42: no struct type in scope for 'x'; a method call needs its struct declaration (missing include?)" 'include "lib/syscalls.cyr"
struct Q { a; b; }
impl Q { fn m(self): i64 { return self.b; } }
fn h(w: *Q): i64 { return 0; }
fn main(): i64 { var k = |x| { return x.m(); }; return callptr(k, 0); }
syscall(60, main());
'
refuse_at "CP3 |x| { x.b = 5; }  (a field store)" "4:36: no struct type in scope for 'x'; a '.field' assignment needs its struct declaration (missing include?)" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(w: *Q): i64 { return 0; }
fn main(): i64 { var k = |x| { x.b = 5; return 0; }; return callptr(k, 0); }
syscall(60, main());
'
refuse_at "CP4 after fn h(w: Q)  (a struct by value)" "4:42: $NSF" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(w: Q): i64 { return 0; }
fn main(): i64 { var k = |x| { return x.b; }; return callptr(k, 0); }
syscall(60, main());
'
refuse_at "CP5 a capturing closure (env slot 0, x slot 1)" "4:54: $NSF" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(v, w: *Q): i64 { return 0; }
fn main(): i64 { var t = 2; var k = |x| { return x.b + t; }; return callptr(k, 0); }
syscall(60, main());
'
refuse_at "CPK1 control: var t = 1; first  (another slot)" "4:53: $NSF" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(w: *Q): i64 { return 0; }
fn main(): i64 { var t = 1; var k = |x| { return x.b; }; return callptr(k, t); }
syscall(60, main());
'
accept "CP6 |x| x + 1 after fn h(w: *Q)" 'include "lib/syscalls.cyr"
struct Q { a; b; }
fn h(w: *Q): i64 { return 0; }
fn main(): i64 { var k = |x| { return x + 1; }; return callptr(k, 41); }
syscall(60, main());
' 42 'include "lib/syscalls.cyr"
fn main(): i64 { var k = |x| { return x + 1; }; return callptr(k, 41); }
syscall(60, main());
'
# CP7: the value AND a silent compile (the stale f64 slot type warned "f64 arithmetic with a non-f64 right operand").
printf '%s' 'include "lib/syscalls.cyr"
fn h(w: f64): i64 { return 0; }
fn main(): i64 { var k = |x| { return x + 1; }; return callptr(k, 41); }
syscall(60, main());
' > "$D/cp7.cyr"
naccept=$((naccept+1))
cp7=$(_run "$D/cp7.cyr")
if [ "$cp7" = 42 ] && ! grep -q '^warning\|^error' "$D/a.err"; then
    printf '  ok(accepted): %-27s exit=42, no diagnostic\n' "CP7 |x| x + 1 after fn h(w: f64)"; pass=$((pass+1))
else
    printf '  FAIL: %-34s exit=%s, want 42 and no diagnostic (%s)\n' "CP7 |x| x + 1 after fn h(w: f64)" "$cp7" \
        "$(grep '^warning\|^error' "$D/a.err" | head -1)"; fail=$((fail+1))
fi

echo "acceptances — the same shapes with matching types, and the right VALUE:"
accept "K1 var p: Pt = b.v" 'struct Pt { x; y; }
struct Box { v: Pt; n; }
fn main(): i64 { var b: Box; b.v.x = 3; b.v.y = 4; b.n = 9; var p: Pt = b.v; return p.x * 10 + p.y; }'"$E" 34 'struct Pt { x; y; }
fn main(): i64 { var p: Pt; p.x = 3; p.y = 4; return p.x * 10 + p.y; }'"$E"
accept "K2 h.o = x.dup()  (3 B method)" "$T"'fn main(): i64 { var x: Odd; var h: H; h.t = 1; h.o = x.dup(); return h.o.a * 10 + h.o.b + h.t * 100; }'"$E" 134 \
    "$T"'fn main(): i64 { var h: H; h.t = 1; h.o.a = 3; h.o.b = 4; return h.o.a * 10 + h.o.b + h.t * 100; }'"$E"
accept "K3 z = x.dup()  (3 B method)" "$T"'fn main(): i64 { var x: Odd; var z: Odd; z = x.dup(); return z.a * 10 + z.b; }'"$E" 34 \
    "$T"'fn main(): i64 { var z: Odd; z.a = 3; z.b = 4; return z.a * 10 + z.b; }'"$E"
accept "K4 var z: Odd = x + x  (operator)" "$T"'fn main(): i64 { var x: Odd; x.a = 1; x.b = 2; var z: Odd = x + x; return z.a * 10 + z.b; }'"$E" 24 \
    "$T"'fn main(): i64 { var z: Odd; z.a = 2; z.b = 4; return z.a * 10 + z.b; }'"$E"
accept "K5 var z: P8 = x.dup()  (8 B)" "$T"'fn main(): i64 { var x: P8; var z: P8 = x.dup(); return z.x * 10 + z.y; }'"$E" 67 \
    "$T"'fn main(): i64 { var z: P8; z.x = 6; z.y = 7; return z.x * 10 + z.y; }'"$E"
accept "K6 h.p = mkp8()  (8 B free call)" "$T"'fn main(): i64 { var h: HP; h.k = 1; h.p = mkp8(); return h.p.x * 10 + h.p.y + h.k * 100; }'"$E" 189 \
    "$T"'fn main(): i64 { var h: HP; h.k = 1; h.p.x = 8; h.p.y = 9; return h.p.x * 10 + h.p.y + h.k * 100; }'"$E"
accept "K7 var z: Odd = mkodd()" "$T"'fn main(): i64 { var z: Odd = mkodd(); var w: Odd; w = mkodd(); return z.a * 10 + w.b; }'"$E" 56 \
    "$T"'fn main(): i64 { var z: Odd; z.a = 5; z.b = 6; var w: Odd; w.a = 5; w.b = 6; return z.a * 10 + w.b; }'"$E"
accept "K8 s = mk(p)  (generic, same T)" "$G"'fn main(): i64 { var p: Pt; p.x = 2; p.y = 7; var s: Box<Pt>; s.n = 0; s = mk(p); return s.v.x + s.v.y * 10 + s.n * 100; }'"$E" 60 \
    "$G"'fn main(): i64 { var s: Box<Pt>; s.v.x = 2; s.v.y = 7; s.n = 5; return s.v.x + s.v.y * 10 + s.n * 100; }'"$E"
# Top level, same types: the leading block's check (`_gvi_expr`) and PARSE_VAR's global arm
# must leave a matching <= 8 B result alone. Controls set the same global field by field.
accept "K9 var GZ: Odd = mkodd()  (lead)" "$T"'var GZ: Odd = mkodd();
syscall(60, GZ.a * 10 + GZ.b);
' 56 "$T"'var GZ = Odd { 0, 0 };
GZ.a = 5;
GZ.b = 6;
syscall(60, GZ.a * 10 + GZ.b);
'
accept "K10 var GZ: Odd = mkodd()  (top)" "$T"'var GY = Od2 { 7, 8 };
GY.c = 3;
var GZ: Odd = mkodd();
syscall(60, GZ.a * 10 + GZ.b);
' 56 "$T"'var GY = Od2 { 7, 8 };
GY.c = 3;
var GZ = Odd { 0, 0 };
GZ.a = 5;
GZ.b = 6;
syscall(60, GZ.a * 10 + GZ.b);
'
accept "K11 var GZ: Od2 = GY.same()  (lead)" "$T"'var GY = Od2 { 7, 8 };
var GZ: Od2 = GY.same();
syscall(60, GZ.c * 10 + GZ.d);
' 12 "$T"'var GY = Od2 { 7, 8 };
var GZ = Od2 { 0, 0 };
GZ.c = 1;
GZ.d = 2;
syscall(60, GZ.c * 10 + GZ.d);
'

accept "ZK1 var GE: E = E0.mk()  (zone 8 B)" "$ZQ"'var GE: E = E0.mk();
syscall(60, GE.a);
' 7 "$ZQ"'var GE = E { 0 };
GE.a = 7;
syscall(60, GE.a);
'
# 6.7.15 (the user's D35 (a), 2026-10-18): an untyped global from a 9-16 B method is refused as the annotated one is —
# this row pinned it holding the first word (exit 50) through 6.7.14
# (issues/archived/2026-10-17-top-level-untyped-method-operator-or-known-callee-struct-result-keeps-word.md)
refuse "ZK2 var G2 = Q0.mk()  (untyped 16 B: refused)" "'Q.mk' returns a struct by value, and a struct result needs storage in a fn's frame" "$ZQ"'var G2 = Q0.mk();
syscall(60, G2 * 10);
' one
accept "ZK3 G2 = Q0.mk() in a fn  (the fix-it)" "$ZQ"'var G2: Q = Q { 0, 0 };
fn init(): i64 { G2 = Q0.mk(); return 0; }
init();
syscall(60, G2.a * 10 + G2.b);
' 57 "$ZQ"'var G2: Q = Q { 0, 0 };
G2.a = 5;
G2.b = 7;
syscall(60, G2.a * 10 + G2.b);
'

# CPX (6.7.16) — the closure rows (CP0 CP1, every UC row but the UC3 / UC4 controls: UC0-UC2, `uc_rows`' UC5-UC11 UC13
# UC14, the UCG rows (D96) and UC12's --syntax-only) from every cross compiler built from this tree (the frontend is
# shared; this pins it).
# The cross compilers are built from the tree's src/, so a mutant is a tree mutant.
echo "6.7.16 — the closure rows (CP, UC) from the aarch64, cx and PE compilers:"
echo "=== a struct result stored in a name typed by T (6.7.16, the user's D1, 2026-10-19): no scalar instance ==="
# `var y: T = mkp();` (`y = mkp();`, `p = mkp();` into a `*T` / `**T`) with mkp's struct over 8 B: each scalar instance
# refused the line by name (6.7.11's D24, 6.7.14's D27, 6.7.15's D32), but the base — the T = i64 instance — was exempt
# (`_rcv_tp_base`), so `g(5)` / `g(u)` kept the struct's first word (the filed repro: 77, 333 mod 256). The generic is a
# stub now: its scalar calls are refused by name, the note naming the line. A struct of 8 B or less and a `Str` are one
# word, which a scalar keeps; the struct instance copies. docs/development/issues/2026-10-18-generic-instance-t-
# annotation-takes-struct-first-word.md
TG0='include "lib/syscalls.cyr"
struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn g<T>(x: T): i64 { var y: T = mkp(); return y; }
fn main(): i64 { var u: u8 = 5; return g(u); }
syscall(60, main());
'
TGM="generic 'g' has no i64 (or other scalar) instance"
refuse "TG0 the filed repro verbatim: g(u)" "$TGM" "$TG0" one
if grep -q "^  note: <source>:4:26: 'g' stores a struct result over 8 bytes in 'y', typed by its type parameter\$" "$D/r.err"; then
    printf '  ok(refused): %-28s\n' "TG0n the note names 4:26"; pass=$((pass+1))
else printf '  FAIL: %-34s %s\n' "TG0n the note" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
TH='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct Q { a; b; }
struct Q8 { a; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn mk8(): Q8 { var q: Q8; q.a = 21; return q; }
fn mks(): Str { return str_from("abc"); }
impl Q { fn mk(self): Q { var q: Q; q.a = 301; q.b = 2; return q; } }
fn Q_add(a: Q, c: Q): Q { var q: Q; q.a = a.a + c.a; q.b = 1; return q; }
fn g<T>(x: T): i64 { var y: T = mkp(); return y; }
fn ga<T>(x: T): i64 { var y: T = x; y = mkp(); return 9; }
fn gpa<T>(y: T): i64 { y = mkp(); return 9; }
fn gp<T>(x: T): i64 { var p: *T = &x; p = mkp(); return 9; }
fn gpp<T>(x: T): i64 { var pp: **T = 0; pp = mkp(); return 9; }
fn gm<T>(x: T): i64 { var b: Q; var y: T = b.mk(); return 9; }
fn gw<T>(x: T): i64 { var y: T = ((mkp())); return 9; }
fn gf<T>(x: T): i64 { var y: T = fncall0(&mkp); return 9; }
fn go<T>(x: T): i64 { var a: Q; a.a = 300; var c: Q; c.a = 1; var y: T = a + c; return 9; }
fn gl<T>(x: T): i64 { var y: T = mkl(); return 9; }
fn k<T>(x: T): i64 { return g(x); }
fn g8<T>(x: T): i64 { var y: T = mk8(); return y; }
fn gs<T>(x: T): i64 { var y: T = mks(); return 9; }
fn gq<T>(x: T): i64 { var y: T = mkp(); return y.b - 400; }
fn gqa<T>(x: T): i64 { var y: T = x; y = mkp(); return y.b - 400; }
fn gqp<T>(x: T): i64 { var p: *T = &x; p = mkp(); return x.b - 400; }
fn gd<T>(x: T): i64 { var p: *T = &x; *p = mkp(); return 9; }
fn gdd<T>(x: T): i64 { var p: *T = &x; var pp: **T = &p; **pp = mkp(); return 9; }
fn gdq<T>(x: T): i64 { var p: *T = &x; *p = mkp(); return x.b - 400; }
fn mkl(): Q { var q: Q; q.a = 1; q.b = 2; return q; }
struct G1<U> { v: U; }
struct B1 { a; }
struct E1 { a; }
fn mkg1<U>(v: U): G1<U> { var g: G1<U>; g.v = v; return g; }
fn B1_add<U>(l: B1, r: U): G1<U> { var g: G1<U>; g.v = r; return g; }
fn E1_add<U>(l: E1, r: U): U { return r; }
impl B1 {
    fn mkg<U>(self, v: U): G1<U> { var g: G1<U>; g.v = v; return g; }
    fn idm<U>(self, v: U): U { return v; }
}
fn pk2<A, C>(a: A, c: C): G1<A> { var g: G1<A>; g.v = a; return g; }
struct G2<A, C> { a: A; }
fn pk3<A, C>(a: A, c: C): G2<A, C> { var g: G2<A, C>; g.a = a; return g; }
fn gc3<T>(x: T): i64 { var q: Q; var y: T = pk3(q, 5); return 9; }
fn gc<T>(x: T): i64 { var q: Q; q.a = 1; var y: T = mkg1(q); return 9; }
fn gcx<T>(x: T): i64 { var q: Q; var y: T = mkg1<Q>(q); return 9; }
fn gcm<T>(x: T): i64 { var b: B1; var q: Q; var y: T = b.mkg(q); return 9; }
fn gct<T>(x: T): i64 { var b: B1; var q: Q; var y: T = b.idm(q); return 9; }
fn gco<T>(x: T): i64 { var b: B1; var q: Q; var y: T = b + q; return 9; }
fn gce<T>(x: T): i64 { var e: E1; var q: Q; var y: T = e + q; return 9; }
fn gca<T>(x: T): i64 { var q: Q; var y: T = x; y = mkg1(q); return 9; }
fn gc2<T>(x: T): i64 { var q: Q; var y: T = pk2(q, 5); return 9; }
fn gck<T>(x: T): i64 { return gco(x); }
fn gk1<T>(x: T): i64 { var y: T = mkg1(x); return 9; }
fn gk2<T>(x: T): i64 { var b: B1; var y: T = b + x; return 9; }
fn gk3<T>(x: T): i64 { var q: Q8; q.a = 21; var y: T = mkg1(q); return y; }
fn gk4<T>(x: T): i64 { var q: Q; q.a = 3; q.b = 44; var y: T = mkg1(q); return y.v.b; }
'
TE='
syscall(60, main());
'
refuse "TG1 g(5)" "$TGM" "$TH"'fn main(): i64 { return g(5); }'"$TE" one
refuse "TG2 g<i64>(5)" "$TGM" "$TH"'fn main(): i64 { return g<i64>(5); }'"$TE" one
refuse "TG3 g<i32>(5): the stub's words (D24's before)" "$TGM" "$TH"'fn main(): i64 { return g<i32>(5); }'"$TE" one
refuse "TG4 y = mkp(); (var y: T) at i64 (D27)" "generic 'ga' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return ga(5); }'"$TE" one
refuse "TG4b y = mkp(); (a y: T parameter)" "generic 'gpa' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gpa(5); }'"$TE" one
refuse "TG5 p = mkp(); (p: *T) at i64 (D32)" "generic 'gp' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gp(5); }'"$TE" one
refuse "TG5b pp = mkp(); (pp: **T)" "generic 'gpp' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gpp(5); }'"$TE" one
refuse "TG6 var y: T = b.mk(); (a method)" "generic 'gm' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gm(5); }'"$TE" one
refuse "TG7 var y: T = ((mkp())); (wrapped)" "generic 'gw' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gw(5); }'"$TE" one
refuse "TG8 var y: T = fncall0(&mkp);" "generic 'gf' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gf(5); }'"$TE" one
refuse "TG9 var y: T = a + c; (Q_add)" "generic 'go' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return go(5); }'"$TE" one
refuse "TG10 the callee declared below the generic" "generic 'gl' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gl(5); }'"$TE" one
refuse "TG11 k(5): a generic forwarding its T to g" "generic 'k' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return k(5); }'"$TE" one
refuse "TG12 &g" "$TGM" "$TH"'fn main(): i64 { var f = &g; return 1; }'"$TE" one
accept "TA1 g(q) at T = Q copies (y.b 444)" "$TH"'fn main(): i64 { var q: Q; q.a = 7; q.b = 8; return gq(q); }'"$TE" 44 'syscall(60, 44);'
accept "TA2 an 8 B result into y: T at i64 keeps its word" "$TH"'fn main(): i64 { return g8(5); }'"$TE" 21 'syscall(60, 21);'
accept "TA3 a Str result into y: T at i64 keeps its word" "$TH"'fn main(): i64 { alloc_init(); return gs(5); }'"$TE" 9 'syscall(60, 9);'
accept "TA4 y = mkp(); at T = Q copies" "$TH"'fn main(): i64 { var q: Q; q.a = 7; q.b = 8; return gqa(q); }'"$TE" 44 'syscall(60, 44);'
accept "TA5 p = mkp(); (p: *T) at T = Q copies through p" "$TH"'fn main(): i64 { var q: Q; q.a = 7; q.b = 8; return gqp(q); }'"$TE" 44 'syscall(60, 44);'
# TA6-TA6c (6.7.16, the user's D99, 2026-10-20): a store THROUGH a `*T` / `**T` is a stub line too — at a scalar T it lands
# in a scalar, refused in a plain fn (the DP rows) — so `gd(5)` / `gd<i32>(5)` / `gdd(5)` are refused, the note naming
# the pointer (they compiled and kept Q's first word, 41ca7d41c through 94a79ff72); TA6d at T = Q copies.
refuse "TA6 *p = mkp(); (p: *T) at i64: a stub (D99)" "generic 'gd' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gd(5); }'"$TE" one
if grep -q "^  note: <source>:[0-9]*:[0-9]*: 'gd' stores a struct result over 8 bytes through 'p', a pointer to its type parameter\$" "$D/r.err"; then
    printf '  ok(refused): %-28s\n' "TA6n the note names p"; pass=$((pass+1))
else printf '  FAIL: %-34s %s\n' "TA6n the note" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
refuse "TA6b *p = mkp(); at gd<i32>(5)" "generic 'gd' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gd<i32>(5); }'"$TE" one
refuse "TA6c **pp = mkp(); (pp: **T) at i64" "generic 'gdd' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gdd(5); }'"$TE" one
accept "TA6d *p = mkp(); at T = Q copies through p" "$TH"'fn main(): i64 { var q: Q; q.a = 7; q.b = 8; return gdq(q); }'"$TE" 44 'syscall(60, 44);'
refuse "TA12 *(p + 0) = mkp(); (p: *T) at i64" "generic 'gda' has no i64 (or other scalar) instance" "$TH"'fn gda<T>(x: T): i64 { var p: *T = &x; *(p + 0) = mkp(); return 9; }
fn main(): i64 { return gda(5); }'"$TE" one
accept "TA12b ... at T = Q copies (its base parse judges nothing)" "$TH"'fn gda<T>(x: T): i64 { var p: *T = &x; *(p + 0) = mkp(); return x.b - 400; }
fn main(): i64 { var q: Q; return gda(q); }'"$TE" 44 'syscall(60, 44);'
accept "TA13 *p = a + a + a; (p: *T) at T = Q copies: the base judges no T-typed store" "$TH"'fn gdo<T>(p: *T): i64 { var a: Q; a.a = 0; a.b = 0; *p = a + a + a; return 9; }
fn main(): i64 { var q: Q; q.a = 5; q.b = 6; gdo(&q); return q.b; }'"$TE" 1 'syscall(60, 1);'
# TG23-TG25 / TA14 (met beside D99): the stub scan's struct-result reader took one operator only (`_gs_top_op`), a
# receiver in parentheses as none (`_gs_recv_wrap`) and a generic call or method receiver as its base (`_gs_recv_call`),
# so each of these generics compiled at i64 and kept the result's first word, where the plain fn refuses the line.
refuse "TG23 var y: T = a + c + a; (an operator chain)" "generic 'gch' has no i64 (or other scalar) instance" "$TH"'fn gch<T>(x: T): i64 { var a: Q; var c: Q; var y: T = a + c + a; return 9; }
fn main(): i64 { return gch(5); }'"$TE" one
refuse "TG23b y = a + c + a; (a chain, y: T)" "generic 'gch2' has no i64 (or other scalar) instance" "$TH"'fn gch2<T>(x: T): i64 { var a: Q; var c: Q; var y: T = x; y = a + c + a; return 9; }
fn main(): i64 { return gch2(5); }'"$TE" one
refuse "TG23c *p = a + c + a; (p: *T)" "generic 'gch3' has no i64 (or other scalar) instance" "$TH"'fn gch3<T>(p: *T): i64 { var a: Q; var c: Q; *p = a + c + a; return 9; }
fn main(): i64 { var x = 5; return gch3(&x); }'"$TE" one
refuse "TG24 var y: T = (a + c).mk(); (a wrapped receiver)" "generic 'gcw' has no i64 (or other scalar) instance" "$TH"'fn gcw<T>(x: T): i64 { var a: Q; var c: Q; var y: T = (a + c).mk(); return 9; }
fn main(): i64 { return gcw(5); }'"$TE" one
refuse "TG24b *p = (a + c).mk(); (p: *T)" "generic 'gcw2' has no i64 (or other scalar) instance" "$TH"'fn gcw2<T>(p: *T): i64 { var a: Q; var c: Q; *p = (a + c).mk(); return 9; }
fn main(): i64 { var x = 5; return gcw2(&x); }'"$TE" one
refuse "TG25 *p = b.idm(a).mk(); (a generic method receiver)" "generic 'gcg' has no i64 (or other scalar) instance" "$TH"'fn gcg<T>(p: *T): i64 { var a: Q; var b: B1; *p = b.idm(a).mk(); return 9; }
fn main(): i64 { var x = 5; return gcg(&x); }'"$TE" one
refuse "TG25b var y: T = mkg1(a).v.mk(); (a generic call receiver)" "generic 'gcf' has no i64 (or other scalar) instance" "$TH"'fn gcf<T>(x: T): i64 { var a: Q; var y: T = mkg1(a).v.mk(); return 9; }
fn main(): i64 { return gcf(5); }'"$TE" one
refuse "TG25c var g = mkg1(a); var y: T = g.v.mk(); (a local from a generic call)" "generic 'gcl' has no i64 (or other scalar) instance" "$TH"'fn gcl<T>(x: T): i64 { var a: Q; var g = mkg1(a); var y: T = g.v.mk(); return 9; }
fn main(): i64 { return gcl(5); }'"$TE" one
accept "TA14 var y: T = a + c + a; at T = Q copies" "$TH"'fn gch4<T>(x: T): i64 { var a: Q; a.a = 0; var c: Q; c.a = 0; var y: T = a + c + a; return y.b; }
fn main(): i64 { var q: Q; return gch4(q); }'"$TE" 1 'syscall(60, 1);'
accept "TA14b *p = (a + c).mk(); at T = Q copies through p" "$TH"'fn gcw3<T>(p: *T): i64 { var a: Q; var c: Q; *p = (a + c).mk(); return 9; }
fn main(): i64 { var q: Q; q.b = 6; gcw3(&q); return q.b; }'"$TE" 2 'syscall(60, 2);'
refuse "TA11 *w.p = mkp(); (a carrier's *T field) at i64" "generic 'gdw' has no i64 (or other scalar) instance" "$TH"'struct Wt<U> { p: *U; }
fn gdw<T>(w: Wt<T>): i64 { *w.p = mkp(); return 9; }
fn main(): i64 { var k = 5; var w: Wt<i64>; w.p = &k; return gdw(w); }'"$TE" one
accept "TA11b ... at Wt<Q> copies through w.p" "$TH"'struct Wt<U> { p: *U; }
fn gdw<T>(w: Wt<T>): i64 { *w.p = mkp(); return 9; }
fn main(): i64 { var q: Q; var w: Wt<Q>; w.p = &q; gdw(w); return q.b - 400; }'"$TE" 44 'syscall(60, 44);'
# 6.7.16 — D1 AT A GENERIC CALLEE: its result is read at the binding its call makes (`_gs_gcall`, `_gs_mret`, `_gs_opg`),
# a generic operator fn's at its dispatch's (D85 (a)). Each compiled and kept the 16 B `G1<Q>`'s (or Q's) first word.
refuse "TG13 var y: T = mkg1(q); (G1<Q>)" "generic 'gc' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gc(5); }'"$TE" one
refuse "TG14 var y: T = mkg1<Q>(q);" "generic 'gcx' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gcx(5); }'"$TE" one
refuse "TG15 var y: T = b.mkg(q); (a method)" "generic 'gcm' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gcm(5); }'"$TE" one
refuse "TG16 var y: T = b.idm(q); (a : U method)" "generic 'gct' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gct(5); }'"$TE" one
refuse "TG17 var y: T = b + q; (B1_add<Q>)" "generic 'gco' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gco(5); }'"$TE" one
refuse "TG18 var y: T = e + q; (a : U operator)" "generic 'gce' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gce(5); }'"$TE" one
refuse "TG19 y = mkg1(q); (y: T)" "generic 'gca' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gca(5); }'"$TE" one
refuse "TG20 var y: T = pk2(q, 5); (one name of two)" "generic 'gc2' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gc2(5); }'"$TE" one
refuse "TG21 gck(5): a generic forwarding its T to gco" "generic 'gck' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gck(5); }'"$TE" one
refuse "TG22 var y: T = pk3(q, 5); (G2<Q, i64>)" "generic 'gc3' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gc3(5); }'"$TE" one
accept "TA7 var y: T = mkg1(x); (x: T) at i64: not a stub" "$TH"'fn main(): i64 { return gk1(5); }'"$TE" 9 'syscall(60, 9);'
accept "TA8 var y: T = b + x; (x: T) at i64: not a stub" "$TH"'fn main(): i64 { return gk2(5); }'"$TE" 9 'syscall(60, 9);'
accept "TA9 an 8 B G1<Q8> into y: T at i64 keeps its word" "$TH"'fn main(): i64 { return gk3(5); }'"$TE" 21 'syscall(60, 21);'
accept "TA10 var y: T = mkg1(q); at T = G1<Q> copies" "$TH"'fn main(): i64 { var q: Q; q.a = 1; q.b = 2; return gk4(mkg1(q)); }'"$TE" 44 'syscall(60, 44);'

echo "=== 6.7.16 (D99): a struct result over 8 B stored through a pointer to a scalar is refused, as its siblings ==="
# issues/archived/2026-10-20-dereference-store-of-struct-result-keeps-first-word.md — `*p = mkp();` (p: *i64) stored Q's first
# word (the filed repro exited 77), silently, where `y = mkp();` (D27) and `p = mkp();` (D32) are refused. DP0 the
# filed repro verbatim; DP1-DP19 every operand the compiler types as a pointer to no struct (a `*u8` / `*f64` / `*bool`
# local, a parameter, a global, a field, a `: *i64` call, `p + n`, `**pp`, `*pp` of a `**i64` or of a `**Pt`, a capture)
# and every struct result (a method, an operator, a known `&f`, wrapped, 24 B, a for step); DP20 `*(&x)` is x (D27 /
# D33's words); DP21 a fixed `*i64` in a generic is refused at its definition; DPK1-DPK4 an 8 B result, a `Str`, a
# field of the result, a `*Q` of the result's own struct keep their store. The generic twin is the stub rule (TA6-TA6c
# re-pinned; TA11 a carrier's `*T` field).
DQ='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct Q { a; b; }
struct Q3 { a; b; c; }
struct S8 { v; }
struct Pt { x; y; }
struct W { pi: *i64; n; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn mk3(): Q3 { var q: Q3; q.a = 333; q.b = 1; q.c = 2; return q; }
fn mk8(): S8 { var s: S8; s.v = 9; return s; }
fn mks(): Str { return str_from("abc"); }
impl Q { fn dup(self): Q { return mkp(); } }
fn Q_add(l: Q, r: Q): Q { return mkp(); }
var GX = 5;
var GP: *i64 = &GX;
fn gpi(): *i64 { return GP; }
'
DM="cannot assign '\*p: i64' from 'mkp', which returns the struct 'Q' - store it through a '\*Q' or bind a field"
DP0S='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct S8 { v; }
struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn g(x: i64): i64 { var p: *i64 = &x; *p = mkp(); return x; }
fn main(): i64 { return g(5); }
syscall(60, main());
'
refuse_at "DP0 the filed repro verbatim (its one error, at the call)" "6:44: $(printf '%s' "$DM" | tr -d '\\')" "$DP0S"
refuse "DP1 *p through a *u8" "cannot assign '\*p: u8' from 'mkp'" "$DQ"'fn main(): i64 { var x: u8 = 5; var p: *u8 = &x; *p = mkp(); return x; }'"$TE" one
refuse "DP2 *p through a *f64" "cannot assign '\*p: f64' from 'mkp'" "$DQ"'fn main(): i64 { var x: f64 = 1.5; var p: *f64 = &x; *p = mkp(); return 0; }'"$TE" one
refuse "DP3 *p through a *bool" "cannot assign '\*p: bool' from 'mkp'" "$DQ"'fn main(): i64 { var x: bool = false; var p: *bool = &x; *p = mkp(); return 0; }'"$TE" one
refuse "DP4 a *i64 parameter" "$DM" "$DQ"'fn f(p: *i64): i64 { *p = mkp(); return 0; }
fn main(): i64 { var x = 5; return f(&x); }'"$TE" one
refuse "DP5 *GP, a *i64 global" "cannot assign '\*GP: i64' from 'mkp'" "$DQ"'fn main(): i64 { *GP = mkp(); return GX; }'"$TE" one
refuse "DP6 *w.pi, a *i64 field" "cannot assign '\*w\.pi: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var w: W; w.pi = &x; *w.pi = mkp(); return x; }'"$TE" one
refuse "DP7 *gpi(), a : *i64 call" "cannot assign '\*gpi(): i64' from 'mkp'" "$DQ"'fn main(): i64 { *gpi() = mkp(); return GX; }'"$TE" one
refuse "DP8 *(p + 0)" "cannot assign '\*(p + 0): i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *(p + 0) = mkp(); return x; }'"$TE" one
refuse "DP9 **pp of a **i64" "cannot assign '\*\*pp: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; var pp: **i64 = &p; **pp = mkp(); return x; }'"$TE" one
refuse "DP10 *pp of a **i64 (a *i64 slot, D32's)" "cannot assign '\*pp: \*i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; var pp: **i64 = &p; *pp = mkp(); return x; }'"$TE" one
refuse "DP11 *pp of a **Pt (another struct's slot)" "cannot assign '\*pp: \*Pt' from 'mkp'" "$DQ"'fn main(): i64 { var t: Pt; var p: *Pt = &t; var pp: **Pt = &p; *pp = mkp(); return 0; }'"$TE" one
refuse "DP12 a closure's captured *i64" "$DM" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; var f = || { *p = mkp(); return 0; }; fncall0(f); return x; }'"$TE" one
refuse "DP13 a method's result" "cannot assign '\*p: i64' from 'Q\.dup'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p: *i64 = &x; *p = q.dup(); return x; }'"$TE" one
refuse "DP14 an operator's result" "cannot assign '\*p: i64' from 'Q_add'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p: *i64 = &x; *p = q + q; return x; }'"$TE" one
refuse "DP15 fncall0(&mkp)" "$DM" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = fncall0(&mkp); return x; }'"$TE" one
refuse "DP16 callptr(&mkp)" "$DM" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = callptr(&mkp); return x; }'"$TE" one
refuse "DP17 ((mkp())), wrapped" "$DM" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = ((mkp())); return x; }'"$TE" one
refuse "DP18 mk3(), 24 B" "cannot assign '\*p: i64' from 'mk3', which returns the struct 'Q3' - store it through a '\*Q3'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = mk3(); return x; }'"$TE" one
refuse "DP18b an operator chain a + a + a" "cannot assign '\*p: i64' from 'Q_add'" "$DQ"'fn main(): i64 { var a: Q; var x = 5; var p: *i64 = &x; *p = a + a + a; return x; }'"$TE" one
refuse "DP19 a for step" "$DM" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; for (var i = 0; i < 1; *p = mkp()) { i = i + 1; } return x; }'"$TE" one
refuse "DP20 *(&x) is x: D27 / D33's words" "cannot assign 'x: i64' from 'mkp', which returns the struct 'Q' - declare 'x: Q' or bind a field" "$DQ"'fn main(): i64 { var x: i64 = 5; *(&x) = mkp(); return x; }'"$TE" one
refuse "DP20b *(&u) of an untyped u" "cannot assign 'u' from 'mkp', which returns the struct 'Q' - declare 'u: Q' or bind a field" "$DQ"'fn main(): i64 { var u = 5; *(&u) = mkp(); return u; }'"$TE" one
refuse "DP21 a fixed *i64 in a generic, uncalled" "cannot assign '\*pk: i64' from 'mkp'" "$DQ"'fn g6<T>(x: T): i64 { var k = 5; var pk: *i64 = &k; *pk = mkp(); return k; }
fn main(): i64 { return 0; }'"$TE" one
accept "DPK1 an 8 B result keeps its word" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = mk8(); return x; }'"$TE" 9 'syscall(60, 9);'
accept "DPK2 a Str result keeps its handle" "$DQ"'fn main(): i64 { alloc_init(); var x = 0; var p: *i64 = &x; *p = mks(); var s: Str = x; return s.len(); }'"$TE" 3 'syscall(60, 3);'
accept "DPK3 a field of the result" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; *p = mkp().a; return x - 300; }'"$TE" 33 'syscall(60, 33);'
accept "DPK4 *pq of a *Q copies (6.7.11)" "$DQ"'fn main(): i64 { var q: Q; var pq: *Q = &q; *pq = mkp(); return q.b - 400; }'"$TE" 44 'syscall(60, 44);'
# DS (the s16 review, D99 carried to a subscript store): `p[i] = mkp();` through a typed pointer to a scalar is refused as
# `*(p + i) = mkp();` is, named as spelled ('p[0]: i64'): a `*i64` local, a `*i64` field, a `: *i64` call, a `*i64` global,
# a `*f64` / `*u8` with a method's and an operator's result, wrapped, `fncall0(&mkp)`, a for step, after the first
# top-level statement (each compiled and kept Q's first word: 77); DSK1 `pp[0][0]` is the subscript's own one error;
# DSK2 / DSK3 a field of the result, an 8 B result keep their word; TA15 / TA15b / TA15n the generic's `p[0] = mkp();`
# (p: *T) is a stub line (`_gs_sub_sres`), TA15c a scalar store through `p[0]` in a generic is no stub.
refuse "DS1 p[0] through a *i64" "cannot assign 'p\[0\]: i64' from 'mkp', which returns the struct 'Q'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = mkp(); return x; }'"$TE" one
refuse "DS2 w.pi[0], a *i64 field" "cannot assign 'w\.pi\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var w: W; w.pi = &x; w.pi[0] = mkp(); return x; }'"$TE" one
refuse "DS3 gpi()[0], a : *i64 call" "cannot assign 'gpi()\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { gpi()[0] = mkp(); return GX; }'"$TE" one
refuse "DS4 GP[0], a *i64 global" "cannot assign 'GP\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { GP[0] = mkp(); return GX; }'"$TE" one
refuse "DS5 p[0] through a *f64, a method's result" "cannot assign 'p\[0\]: f64' from 'Q\.dup'" "$DQ"'fn main(): i64 { var q: Q; var x: f64 = 1.5; var p: *f64 = &x; p[0] = q.dup(); return 0; }'"$TE" one
refuse "DS6 p[1] through a *u8, an operator's result" "cannot assign 'p\[1\]: u8' from 'Q_add'" "$DQ"'fn main(): i64 { var q: Q; var b: u8[2]; var p: *u8 = &b; p[1] = q + q; return 0; }'"$TE" one
refuse "DS7 ((mkp())), wrapped" "cannot assign 'p\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = ((mkp())); return x; }'"$TE" one
refuse "DS8 fncall0(&mkp)" "cannot assign 'p\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = fncall0(&mkp); return x; }'"$TE" one
refuse "DS9 a for step" "cannot assign 'p\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; for (var i = 0; i < 1; p[0] = mkp()) { i = i + 1; } return x; }'"$TE" one
refuse "DS10 mk3(), 24 B" "cannot assign 'p\[0\]: i64' from 'mk3', which returns the struct 'Q3'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = mk3(); return x; }'"$TE" one
refuse "DS11 after the first top-level statement" "cannot assign 'GP\[0\]: i64' from 'mkp'" "$DQ"'syscall(1, 1, "", 0);
GP[0] = mkp();
fn main(): i64 { return GX; }'"$TE" one
refuse "DSK1 pp[0][0] of a **i64: the subscript's own one error" "cannot subscript 'pp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; var pp: **i64 = &p; pp[0][0] = mkp(); return x; }'"$TE" one
accept "DSK2 p[0] = mkp().a, a field of the result" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = mkp().a; return x - 300; }'"$TE" 33 'syscall(60, 33);'
accept "DSK3 p[0] = mk8(), an 8 B result keeps its word" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = mk8(); return x; }'"$TE" 9 'syscall(60, 9);'
refuse "TA15 p[0] = mkp(); (p: *T) at i64: a stub (D99)" "generic 'gds' has no i64 (or other scalar) instance" "$TH"'fn gds<T>(x: T): i64 { var p: *T = &x; p[0] = mkp(); return 9; }
fn main(): i64 { return gds(5); }'"$TE" one
if grep -q "^  note: <source>:[0-9]*:[0-9]*: 'gds' stores a struct result over 8 bytes through 'p', a pointer to its type parameter\$" "$D/r.err"; then
    printf '  ok(refused): %-28s\n' "TA15n the note names p"; pass=$((pass+1))
else printf '  FAIL: %-34s %s\n' "TA15n the note" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
refuse "TA15b ... at gds<i32>(5)" "generic 'gds' has no i64 (or other scalar) instance" "$TH"'fn gds<T>(x: T): i64 { var p: *T = &x; p[0] = mkp(); return 9; }
fn main(): i64 { return gds<i32>(5); }'"$TE" one
accept "TA15c p[0] = 7; (p: *T) at i64 is no stub" "$TH"'fn gdk<T>(x: T): i64 { var p: *T = &x; p[0] = 7; return x + 7; }
fn main(): i64 { return gdk(5); }'"$TE" 14 'syscall(60, 14);'

echo "=== 6.7.17 (D13): a struct result over 8 B stored through an UNTYPED pointer is refused, in D99's words without the type ==="
# issues/archived/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-a-word.md row B1 — `*p = mkp();` with `var p = &x;`
# stored Q's first word (77), silently. UP0 the filed repro verbatim; UP1-UP13 every untyped operand and struct result;
# UPK1-UPK5 a field of the result, an 8 B result, a `Str`, a `*Q` of its own struct, `*(&q)` keep their store.
UPM="cannot assign '\*p' from 'mkp', which returns the struct 'Q' - store it through a '\*Q' or bind a field"
UP0S='struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn main(): i64 { var x = 0; var p = &x; *p = mkp(); return x; }
syscall(60, main());
'
refuse_at "UP0 the filed repro B1 verbatim (its one error, at the call)" "3:46: $(printf '%s' "$UPM" | tr -d '\\')" "$UP0S"
refuse "UP1 p = alloc(16)" "$UPM" "$DQ"'fn main(): i64 { var p = alloc(16); *p = mkp(); return load64(p); }'"$TE" one
refuse "UP2 *(p + 8) of an untyped p" "cannot assign '\*(p + 8)' from 'mkp'" "$DQ"'fn main(): i64 { var p = alloc(16); *(p + 8) = mkp(); return 0; }'"$TE" one
refuse "UP3 an untyped global" "cannot assign '\*GU' from 'mkp'" "$DQ"'var GU = 0;
fn main(): i64 { GU = &GX; *GU = mkp(); return GX; }'"$TE" one
refuse "UP4 after the first top-level statement" "cannot assign '\*GU' from 'mkp'" "$DQ"'var GU = &GX;
syscall(1, 1, "", 0);
*GU = mkp();
fn main(): i64 { return GX; }'"$TE" one
refuse "UP5 a method's result" "cannot assign '\*p' from 'Q\.dup'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p = &x; *p = q.dup(); return x; }'"$TE" one
refuse "UP6 an operator's result" "cannot assign '\*p' from 'Q_add'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p = &x; *p = q + q; return x; }'"$TE" one
refuse "UP7 ((mkp())), wrapped" "$UPM" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = ((mkp())); return x; }'"$TE" one
refuse "UP8 fncall0(&mkp)" "$UPM" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = fncall0(&mkp); return x; }'"$TE" one
refuse "UP9 mk3(), 24 B" "cannot assign '\*p' from 'mk3', which returns the struct 'Q3' - store it through a '\*Q3'" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = mk3(); return x; }'"$TE" one
refuse "UP10 a for step" "$UPM" "$DQ"'fn main(): i64 { var x = 5; var p = &x; for (var i = 0; i < 1; *p = mkp()) { i = i + 1; } return x; }'"$TE" one
refuse "UP11 an untyped parameter" "$UPM" "$DQ"'fn f(p): i64 { *p = mkp(); return 0; }
fn main(): i64 { var x = 5; return f(&x); }'"$TE" one
refuse "UP12 a closure's captured untyped pointer" "$UPM" "$DQ"'fn main(): i64 { var x = 5; var p = &x; var f = || { *p = mkp(); return 0; }; fncall0(f); return x; }'"$TE" one
refuse "UP13 an untyped pointer in a generic" "$UPM" "$DQ"'fn gu<T>(p, v: T): i64 { *p = mkp(); return 0; }
fn main(): i64 { var x = 5; return gu(&x, 1); }'"$TE" one
accept "UPK1 *p = mkp().a, a field of the result" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = mkp().a; return x - 300; }'"$TE" 33 'syscall(60, 33);'
accept "UPK2 an 8 B result keeps its word" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = mk8(); return x; }'"$TE" 9 'syscall(60, 9);'
accept "UPK3 a Str result keeps its handle" "$DQ"'fn main(): i64 { alloc_init(); var x = 0; var p = &x; *p = mks(); var s: Str = x; return s.len(); }'"$TE" 3 'syscall(60, 3);'
accept "UPK4 *(&q) of a Q is q = mkp()" "$DQ"'fn main(): i64 { var q: Q; *(&q) = mkp(); return q.b - 400; }'"$TE" 44 'syscall(60, 44);'
accept "UPK5 an untyped store of a word keeps it" "$DQ"'fn main(): i64 { var x = 5; var p = &x; *p = 7; return x; }'"$TE" 7 'syscall(60, 7);'

echo "=== 6.7.17 (D16): a struct result over 8 B stored into a scalar FIELD or an array ELEMENT is refused, as its siblings ==="
# issues/archived/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-a-word.md row B4 — `w.n = mkp();` and `buf[0] = mkp();`
# kept Q's first word (77; the globals' 154), silently. FE0-FE0c the filed repros verbatim; FE1-FE17 every field store
# (through a `*W`, a chain, a capture, a for step, top level, narrow / float / `*i64` / `*Pt` fields, a method, an
# operator, 24 B, wrapped, `fncall0`), every array element (an index variable, `u8[N]`, a global at top level), a
# slice's `.len`, a struct literal's element (positional, named, a global's); FE18-FE19 generics (a `Box<T>` field and
# literal at a scalar T are stub lines; a plain field is refused at the definition); FEK1-FEK7 what keeps its store.
FQ='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct Q { a; b; }
struct Q3 { a; b; c; }
struct S8 { v; }
struct Pt { x; y; }
struct W { n; pi: *i64; }
struct WF { c: u8; d: i32; f: f64; pp: *Pt; q: Q; }
struct V { w: W; }
struct Box<T> { v: T; n; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn mk3(): Q3 { var q: Q3; q.a = 333; q.b = 1; q.c = 2; return q; }
fn mk8(): S8 { var s: S8; s.v = 9; return s; }
fn mks(): Str { return str_from("abc"); }
impl Q { fn dup(self): Q { return mkp(); } }
fn Q_add(l: Q, r: Q): Q { return mkp(); }
var GW = W { 1, 0 };
var GB: i64[2];
'
FTE='
fn main(): i64 { return g(); }
syscall(60, main());
'
FM="cannot assign 'w\.n: i64' from 'mkp', which returns the struct 'Q' - store it through a '\*Q' or bind a field"
refuse "FE0 the filed repro B4 verbatim: w.n = mkp();" "$FM" 'struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
struct W { n; pi: *i64; }
fn g(): i64 { var w = W { 1, 0 }; w.n = mkp(); return w.n; }
syscall(60, g());
' one
refuse "FE0b the filed repro: buf[0] = mkp();" "cannot assign 'buf\[0\]: i64' from 'mkp'" 'struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn g(): i64 { var buf: i64[2]; buf[0] = mkp(); return buf[0]; }
syscall(60, g());
' one
refuse "FE0c the filed repro: GW.n = mkp(); GB[1] = mkp(); (its two lines)" "cannot assign 'GW\.n: i64' from 'mkp'" "$FQ"'fn g(): i64 { GW.n = mkp(); GB[1] = mkp(); return GW.n + GB[1]; }'"$FTE" 2
if grep -q "cannot assign 'GB\[1\]: i64' from 'mkp'" "$D/r.err"; then printf '  ok(refused): %-40s\n' "FE0c its second line, GB[1]"; pass=$((pass+1))
else printf '  FAIL: %-46s %s\n' "FE0c its second line, GB[1]" "$(grep '^error' "$D/r.err" | sed -n 2p)"; fail=$((fail+1)); fi
refuse "FE1 pw.n through a *W" "cannot assign 'pw\.n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; var pw: *W = &w; pw.n = mkp(); return w.n; }'"$FTE" one
refuse "FE2 a chain v.w.n" "cannot assign 'v\.w\.n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var v: V; v.w.n = mkp(); return v.w.n; }'"$FTE" one
refuse "FE3 a closure's captured struct" "$FM" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; var f = || { w.n = mkp(); return 0; }; fncall0(f); return w.n; }'"$FTE" one
refuse "FE4 a for step" "$FM" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; for (var i = 0; i < 1; w.n = mkp()) { i = 1; } return w.n; }'"$FTE" one
refuse "FE5 after the first top-level statement" "cannot assign 'GW\.n: i64' from 'mkp'" "$FQ"'syscall(1, 1, "", 0);
GW.n = mkp();
fn g(): i64 { return GW.n; }'"$FTE" one
refuse "FE6 a u8 field" "cannot assign 'w\.c: u8' from 'mkp'" "$FQ"'fn g(): i64 { var w: WF; w.c = mkp(); return w.c; }'"$FTE" one
refuse "FE6b an i32 field" "cannot assign 'w\.d: i32' from 'mkp'" "$FQ"'fn g(): i64 { var w: WF; w.d = mkp(); return w.d; }'"$FTE" one
refuse "FE7 an f64 field" "cannot assign 'w\.f: f64' from 'mkp'" "$FQ"'fn g(): i64 { var w: WF; w.f = mkp(); return 0; }'"$FTE" one
refuse "FE8 a *i64 field" "cannot assign 'w\.pi: \*i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.pi = mkp(); return 0; }'"$FTE" one
refuse "FE9 a *Pt field (another struct)" "cannot assign 'w\.pp: \*Pt' from 'mkp'" "$FQ"'fn g(): i64 { var w: WF; w.pp = mkp(); return 0; }'"$FTE" one
refuse "FE10 a method's result" "cannot assign 'w\.n: i64' from 'Q\.dup'" "$FQ"'fn g(): i64 { var q: Q; var w = W { 1, 0 }; w.n = q.dup(); return w.n; }'"$FTE" one
refuse "FE11 an operator's result" "cannot assign 'w\.n: i64' from 'Q_add'" "$FQ"'fn g(): i64 { var q: Q; var w = W { 1, 0 }; w.n = q + q; return w.n; }'"$FTE" one
refuse "FE12 mk3(), 24 B" "cannot assign 'w\.n: i64' from 'mk3', which returns the struct 'Q3'" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.n = mk3(); return w.n; }'"$FTE" one
refuse "FE13 ((mkp())), wrapped" "$FM" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.n = ((mkp())); return w.n; }'"$FTE" one
refuse "FE14 fncall0(&mkp)" "$FM" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.n = fncall0(&mkp); return w.n; }'"$FTE" one
refuse "FE15 an element at an index variable" "cannot assign 'buf\[i\]: i64' from 'mkp'" "$FQ"'fn g(): i64 { var buf: i64[2]; var i = 1; buf[i] = mkp(); return buf[1]; }'"$FTE" one
refuse "FE15b a u8 array's element" "cannot assign 'b\[1\]: u8' from 'mkp'" "$FQ"'fn g(): i64 { var b: u8[4]; b[1] = mkp(); return b[1]; }'"$FTE" one
refuse "FE15c a global array at top level" "cannot assign 'GB\[0\]: i64' from 'mkp'" "$FQ"'syscall(1, 1, "", 0);
GB[0] = mkp();
fn g(): i64 { return GB[0]; }'"$FTE" one
refuse "FE16 a slice's .len" "cannot assign 's\.len: i64' from 'mkp'" "$FQ"'fn g(): i64 { var a: i64[2]; var s: [i64] = &a; s.len = mkp(); return 0; }'"$FTE" one
refuse "FE17 a struct literal's element" "cannot assign 'n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { mkp(), 0 }; return w.n; }'"$FTE" one
refuse "FE17b ... a named element" "cannot assign 'n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { n: mkp(), pi: 0 }; return w.n; }'"$FTE" one
refuse "FE17c ... a global's, in the declaration zone" "cannot assign 'n: i64' from 'mkp'" "$FQ"'var GW2 = W { mkp(), 0 };
fn g(): i64 { return GW2.n; }'"$FTE" one
# 6.8.6: the element's own field, though its value holds a closure with a literal in it: 'c: u8', a field of another struct
refuse "FE17d ... whose call is given a closure with a literal of its own" "cannot assign 'n: i64' from 'mkf'" "$FQ"'fn mkf(f): Q { return mkp(); }
fn g(): i64 { var w = W { mkf(|x| { var t = Q3 { 1, 2, 3 }; return t.c; }), 0 }; return w.n; }'"$FTE" one
refuse "FE18 b.v = mkp(); (b: Box<T>) at i64: a stub" "generic 'gf' has no i64 (or other scalar) instance" "$FQ"'fn gf<T>(x: T): i64 { var b: Box<T>; b.v = mkp(); return 7; }
fn g(): i64 { return gf(5); }'"$FTE" one
refuse "FE18b p.v through a *Box<T>: a stub" "generic 'gp' has no i64 (or other scalar) instance" "$FQ"'fn gp<T>(p: *Box<T>): i64 { p.v = mkp(); return 7; }
fn g(): i64 { var b: Box<i64>; return gp(&b); }'"$FTE" one
refuse "FE18c Box<T> { mkp(), 1 } at i64: a stub" "generic 'gl' has no i64 (or other scalar) instance" "$FQ"'fn gl<T>(x: T): i64 { var b = Box<T> { mkp(), 1 }; return 7; }
fn g(): i64 { return gl(5); }'"$FTE" one
refuse "FE19 a plain field in a generic: at its definition" "$FM" "$FQ"'fn gw<T>(x: T): i64 { var w = W { 1, 0 }; w.n = mkp(); return 7; }
fn g(): i64 { return 7; }'"$FTE" one
# 6.8.6 (the check of the merged tree): a `Vec<..>` field's cell is no width. Its name was none, so the compiler died with SIGSEGV in the
# middle of the message (6.8.5 in a plain fn, the release's tree in a generic too, called or not), and a `Vec<Q>` field was an `i8`.
FEV="$FQ"'struct Wv { l: Vec<i64>; n; }
struct Ws { l: Vec<Q>; n; }
struct Wt<T> { l: Vec<T>; v: T; }
'
refuse "FE20 a Vec<i64> field" "cannot assign 'w\.l: Vec' from 'mkp', which returns the struct 'Q'" "$FEV"'fn g(): i64 { var w: Wv; w.l = mkp(); return 0; }'"$FTE" one
refuse "FE20b ... a literal's element" "cannot assign 'l: Vec' from 'mkp', which returns the struct 'Q'" "$FEV"'fn g(): i64 { var w = Wv { mkp(), 3 }; return 0; }'"$FTE" one
refuse "FE20c a Vec<Q> field" "cannot assign 'w\.l: Vec' from 'mkp', which returns the struct 'Q'" "$FEV"'fn g(): i64 { var w: Ws; w.l = mkp(); return 0; }'"$FTE" one
refuse "FE20d a generic's Vec<T> field" "cannot assign 'r\.l: Vec' from 'mkp', which returns the struct 'Q'" "$FEV"'fn gv<T>(x: T): i64 { var r: Wt<T>; r.l = mkp(); return 0; }
fn g(): i64 { return gv(5); }'"$FTE" one
refuse "FE20e ... a literal's element" "cannot assign 'l: Vec' from 'mkp', which returns the struct 'Q'" "$FEV"'fn gv<T>(x: T): i64 { var r = Wt<T> { mkp(), x }; return 0; }
fn g(): i64 { return gv(5); }'"$FTE" one
accept "FEK8 ... in a generic nothing calls" "$FEV"'fn gv<T>(x: T): i64 { var r: Wt<T>; r.l = mkp(); return 0; }
fn g(): i64 { return 7; }'"$FTE" 7 'syscall(60, 7);'
accept "FEK1 w.n = mkp().a, a field of the result" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.n = mkp().a; return w.n - 300; }'"$FTE" 33 'syscall(60, 33);'
accept "FEK2 an 8 B result keeps its word" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; w.n = mk8(); return w.n; }'"$FTE" 9 'syscall(60, 9);'
accept "FEK3 a Q field copies" "$FQ"'fn g(): i64 { var w: WF; w.q = mkp(); return w.q.b - 400; }'"$FTE" 44 'syscall(60, 44);'
accept "FEK4 b.v = mkp(); at T = Q copies" "$FQ"'fn gf<T>(x: T): i64 { var b: Box<T>; b.v = mkp(); return b.v.b - 400; }
fn g(): i64 { var q: Q; return gf(q); }'"$FTE" 44 'syscall(60, 44);'
accept "FEK5 Box<T> { mkp(), 1 } at T = Q copies (an untyped var)" "$FQ"'fn gl<T>(x: T): i64 { var b = Box<T> { mkp(), 1 }; return b.v.b - 400; }
fn g(): i64 { var q: Q; return gl(q); }'"$FTE" 44 'syscall(60, 44);'
accept "FEK6 buf[0] = mkp().b, a field of the result" "$FQ"'fn g(): i64 { var buf: i64[2]; buf[0] = mkp().b; return buf[0] - 400; }'"$FTE" 44 'syscall(60, 44);'
accept "FEK7 a Str result into an i64 field keeps its handle" "$FQ"'fn g(): i64 { alloc_init(); var w = W { 1, 0 }; w.n = mks(); var s: Str = w.n; return s.len(); }'"$FTE" 3 'syscall(60, 3);'

echo "=== 6.7.17 (D15): a compound assignment with a struct result over 8 B on its right is refused, in its = form's words ==="
# issues/archived/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-a-word.md row B3 — `*p += mk3();` and `y += mk3();` added
# Q's first word (the filed repro exited 116), silently. CO0 the filed repro verbatim (its two lines, each its `=` form's
# words); CO1-CO19 every OP= destination (a typed / untyped / parameter / global name, top level, `*p` typed and untyped,
# `*(&x)`, a field, an f64 field, a captured struct's field, an array's and a `*i64`'s element, a global array, a
# `*i64` name, a slice's `.len`, a for step) and result (a method, an operator, `fncall0`); COK1-COK3 a field of the
# result, 8 B, a wrapped result's field.
CO0S='struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn mk3(): Q { var q: Q; q.a = 3; q.b = 4; return q; }
fn main(): i64 { var x = 10; var p: *i64 = &x; *p += mk3(); var y = 100; y += mk3(); return x + y; }
syscall(60, main());
'
refuse "CO0 the filed repro B3 verbatim (its two lines)" "cannot assign '\*p: i64' from 'mk3', which returns the struct 'Q' - store it through a '\*Q' or bind a field" "$CO0S" 2
if grep -q "cannot assign 'y' from 'mk3', which returns the struct 'Q' - declare 'y: Q' or bind a field" "$D/r.err"; then printf '  ok(refused): %-40s\n' "CO0 its second line, y (D33's words)"; pass=$((pass+1))
else printf '  FAIL: %-46s %s\n' "CO0 its second line, y" "$(grep '^error' "$D/r.err" | sed -n 2p)"; fail=$((fail+1)); fi
CQ="$FQ"'var GY = 5;
'
refuse "CO1 y -= mk3(); a typed i64" "cannot assign 'y: i64' from 'mk3', which returns the struct 'Q3' - declare 'y: Q3' or bind a field" "$CQ"'fn g(): i64 { var y: i64 = 100; y -= mk3(); return y; }'"$FTE" one
refuse "CO2 an i64 parameter" "cannot assign 'y: i64' from 'mkp'" "$CQ"'fn f(y: i64): i64 { y += mkp(); return y; }
fn g(): i64 { return f(1); }'"$FTE" one
refuse "CO3 an untyped global" "cannot assign 'GY' from 'mkp'" "$CQ"'fn g(): i64 { GY *= mkp(); return GY; }'"$FTE" one
refuse "CO4 after the first top-level statement" "cannot assign 'GY' from 'mkp'" "$CQ"'syscall(1, 1, "", 0);
GY += mkp();
fn g(): i64 { return GY; }'"$FTE" one
refuse "CO5 *p += through an untyped p" "cannot assign '\*p' from 'mkp'" "$CQ"'fn g(): i64 { var x = 10; var p = &x; *p += mkp(); return x; }'"$FTE" one
refuse "CO6 *(&x) += is x += (D27's words)" "cannot assign 'x: i64' from 'mkp'" "$CQ"'fn g(): i64 { var x: i64 = 1; *(&x) += mkp(); return x; }'"$FTE" one
refuse "CO7 a field" "cannot assign 'w\.n: i64' from 'mkp'" "$CQ"'fn g(): i64 { var w = W { 1, 0 }; w.n += mkp(); return w.n; }'"$FTE" one
refuse "CO8 an f64 field (no float warning beside it)" "cannot assign 'w\.f: f64' from 'mkp'" "$CQ"'fn g(): i64 { var w: WF; w.f += mkp(); return 0; }'"$FTE" one
if grep -q '^warning' "$D/r.err"; then printf '  FAIL: %-46s %s\n' "CO8w no warning" "$(grep '^warning' "$D/r.err" | head -1)"; fail=$((fail+1))
else printf '  ok(refused): %-40s\n' "CO8w no warning beside it"; pass=$((pass+1)); fi
refuse "CO9 a closure's captured struct's field" "cannot assign 'w\.n: i64' from 'mkp'" "$CQ"'fn g(): i64 { var w = W { 1, 0 }; var f = || { w.n += mkp(); return 0; }; fncall0(f); return 0; }'"$FTE" one
refuse "CO10 an array's element" "cannot assign 'b\[0\]: i64' from 'mkp'" "$CQ"'fn g(): i64 { var b: i64[2]; b[0] = 1; b[0] += mkp(); return b[0]; }'"$FTE" one
refuse "CO11 a global array's element" "cannot assign 'GB\[1\]: i64' from 'mkp'" "$CQ"'fn g(): i64 { GB[1] |= mkp(); return GB[1]; }'"$FTE" one
refuse "CO12 a *i64's element p[0]" "cannot assign 'p\[0\]: i64' from 'mkp'" "$CQ"'fn g(): i64 { var x = 1; var p: *i64 = &x; p[0] += mkp(); return x; }'"$FTE" one
refuse "CO13 a *i64 name p += (D32's words)" "cannot assign 'p: \*i64' from 'mkp', which returns the struct 'Q' - declare 'p: Q' and take" "$CQ"'fn g(): i64 { var x = 1; var p: *i64 = &x; p += mkp(); return 0; }'"$FTE" one
refuse "CO14 a slice's .len" "cannot assign 's\.len: i64' from 'mkp'" "$CQ"'fn g(): i64 { var a: i64[2]; var s: [i64] = &a; s.len += mkp(); return 0; }'"$FTE" one
refuse "CO15 a for step" "cannot assign 'y' from 'mkp'" "$CQ"'fn g(): i64 { var y = 1; for (var i = 0; i < 1; y += mkp()) { i = 1; } return y; }'"$FTE" one
refuse "CO16 a method's result" "cannot assign 'y' from 'Q\.dup'" "$CQ"'fn g(): i64 { var q: Q; var y = 1; y += q.dup(); return y; }'"$FTE" one
refuse "CO17 an operator's result" "cannot assign 'y' from 'Q_add'" "$CQ"'fn g(): i64 { var q: Q; var y = 1; y += q + q; return y; }'"$FTE" one
refuse "CO18 fncall0(&mkp)" "cannot assign 'y' from 'mkp'" "$CQ"'fn g(): i64 { var y = 1; y += fncall0(&mkp); return y; }'"$FTE" one
refuse "CO19 a field's for step" "cannot assign 'w\.n: i64' from 'mkp'" "$CQ"'fn g(): i64 { var w = W { 1, 0 }; for (var i = 0; i < 1; w.n += mkp()) { i = 1; } return w.n; }'"$FTE" one
accept "COK1 y += mkp().a, a field of the result" "$CQ"'fn g(): i64 { var y = 1; y += mkp().a; return y - 300; }'"$FTE" 34 'syscall(60, 34);'
accept "COK2 an 8 B result keeps its word" "$CQ"'fn g(): i64 { var y = 1; y += mk8(); return y; }'"$FTE" 10 'syscall(60, 10);'
accept "COK3 y += (mkp()).b, a wrapped result's field" "$CQ"'fn g(): i64 { var y = 1; y += (mkp()).b; return y - 400; }'"$FTE" 45 'syscall(60, 45);'
# 6.7.17 (D15, its review) — THROUGH A GENERIC'S T: at a scalar instance `y += R` (y: T), `*p += R` / `p[0] -= R`
# (p: *T), `b.v |= R` (b: *Box<T>) and a for step combined Q's first word (78), silently (CO24b: `gc<i32>` was refused
# in the instance's words, "cannot assign 'y: T'", where `y = R` is a stub): the base parse leaves a T-typed store to
# the D1 stub scan (`_dsr_tdep`), which read only the `=` forms. Now it reads `OP=` as its `=` form (`_gs_cop_de`,
# `_gs_cop_asg`): no scalar instance, the call refused naming the line. COK4 / COK5: 8 B and a field of the result
# keep their word.
CGM="generic 'gc' has no i64 (or other scalar) instance"
refuse "CO20 y += mkp(); (y: T) at i64: a stub" "$CGM" "$CQ"'fn gc<T>(x: T): i64 { var y: T = x; y += mkp(); return 7; }
fn g(): i64 { return gc(1); }'"$FTE" one
refuse "CO21 *p += mkp(); (p: *T) at i64: a stub" "$CGM" "$CQ"'fn gc<T>(p: *T): i64 { *p += mkp(); return 7; }
fn g(): i64 { var z = 1; return gc(&z); }'"$FTE" one
refuse "CO22 p[0] -= mkp(); (p: *T) at i64: a stub" "$CGM" "$CQ"'fn gc<T>(p: *T): i64 { p[0] -= mkp(); return 7; }
fn g(): i64 { var z = 1; return gc(&z); }'"$FTE" one
refuse "CO23 b.v |= mkp(); (b: *Box<T>) at i64: a stub" "$CGM" "$CQ"'fn gc<T>(b: *Box<T>): i64 { b.v |= mkp(); return 7; }
fn g(): i64 { var b: Box<i64>; b.v = 1; return gc(&b); }'"$FTE" one
refuse "CO24 a for step y += mkp(); (y: T) at i64: a stub" "$CGM" "$CQ"'fn gc<T>(x: T): i64 { var y: T = x; for (var i = 0; i < 1; y += mkp()) { i = 1; } return 7; }
fn g(): i64 { return gc(1); }'"$FTE" one
refuse "CO24b gc<i32>(1): the stub's words, as y = mkp() has" "$CGM" "$CQ"'fn gc<T>(x: T): i64 { var y: T = x; y += mkp(); return 7; }
fn g(): i64 { return gc<i32>(1); }'"$FTE" one
accept "COK4 *p += mk8(); (p: *T), 8 B keeps its word" "$CQ"'fn gc<T>(p: *T): i64 { *p += mk8(); return 0; }
fn g(): i64 { var z = 1; gc(&z); return z; }'"$FTE" 10 'syscall(60, 10);'
accept "COK5 y += mkp().a; (y: T), a field of the result" "$CQ"'fn gc<T>(x: T): i64 { var y: T = x; y += mkp().a; return y - 300; }
fn g(): i64 { return gc(1); }'"$FTE" 34 'syscall(60, 34);'

echo "=== 6.7.17 (D106): a struct VALUE that is no call into a word slot is refused as the struct call is there ==="
# The vala review's blocked item, decided by the user (D106, 2026-10-22: "refuse it as the struct call is there", the
# struct twin of D24): `y = q;`, `var z: i64 = q;`, `w.n = q;`, `buf[0] = q;`, `*p = q;`, `y += q;` and `W { q, 0 }`
# with q a 16-byte Q kept q's first word (77), silently, where each refuses `mkp()`. SV0 the review's repro verbatim
# (154 through 6.7.16); SV1-SV19 every source (a local, wrapped, a by-value parameter, a capture, a global, `*pq`, a
# struct-typed field) and slot (a name, a declaration in a fn, the zone and after the first statement, a field, an
# element, `*p` typed and untyped, `p: *i64`, a compound, a literal's element, a for step); SV20-SV22 through a
# generic's T (stub lines, as `mkp()` is); SVK1-SVK5 what keeps its word (8 B, a handle's address, a field of the
# value), its copy (a struct destination, `*pq`, `w.pq`) and the generic at T = Q.
SV0S='struct Q { a; b; }
fn main(): i64 { var q = Q { 333, 444 }; var y: i64 = 0; y = q; var z: i64 = q; return y + z; }
syscall(60, main());
'
refuse_at "SV0 the review's repro verbatim (its two lines)" "2:62: cannot assign 'y: i64' from 'q', which is the struct 'Q' - declare 'y: Q' or bind a field|2:78: cannot initialise 'z: i64' from 'q', which is the struct 'Q' - declare 'z: Q' or bind a field" "$SV0S"
SQ="$FQ"'var GQ = Q { 333, 444 };
var GY = 5;
'
SVW="which is the struct 'Q'"
refuse "SV1 y = q; an untyped y (D33's words)" "cannot assign 'y' from 'q', $SVW - declare 'y: Q' or bind a field" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var y = 0; y = q; return y; }'"$FTE" one
refuse "SV2 y = ((q)); a u8 y, wrapped" "cannot assign 'y: u8' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var y: u8 = 0; y = ((q)); return y; }'"$FTE" one
refuse "SV3 var z: f64 = q;" "cannot initialise 'z: f64' from 'q', $SVW - declare 'z: Q' or bind a field" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var z: f64 = q; return 0; }'"$FTE" one
refuse "SV4 w.n = q; a field" "cannot assign 'w\.n: i64' from 'q', $SVW - store it through a '\*Q' or bind a field" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var w = W { 1, 0 }; w.n = q; return w.n; }'"$FTE" one
refuse "SV5 buf[0] = q; an element" "cannot assign 'buf\[0\]: i64' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var buf: i64[2]; buf[0] = q; return buf[0]; }'"$FTE" one
refuse "SV6 *p = q; an untyped p (D13's words)" "cannot assign '\*p' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var x = 0; var p = &x; *p = q; return x; }'"$FTE" one
refuse "SV7 *p = q; a *i64 p (D99's words)" "cannot assign '\*p: i64' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var x = 0; var p: *i64 = &x; *p = q; return x; }'"$FTE" one
refuse "SV8 y += q; a compound (D15)" "cannot assign 'y' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var y = 1; y += q; return y; }'"$FTE" one
refuse "SV9 W { q, 0 }, a literal's element" "cannot assign 'n: i64' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var w = W { q, 0 }; return w.n; }'"$FTE" one
refuse "SV10 y = *pq; a dereference" "cannot assign 'y' from '\*pq', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var pq: *Q = &q; var y = 0; y = *pq; return y; }'"$FTE" one
refuse "SV11 y = w.q; a struct-typed field" "cannot assign 'y' from 'w\.q', $SVW" "$SQ"'fn g(): i64 { var w: WF; var y = 0; y = w.q; return y; }'"$FTE" one
refuse "SV12 a by-value parameter" "cannot assign 'y' from 'q', $SVW" "$SQ"'fn f(q: Q): i64 { var y = 0; y = q; return y; }
fn g(): i64 { var q = Q { 333, 444 }; return f(q); }'"$FTE" one
refuse "SV13 a closure's captured copy" "cannot assign 'y' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var f = || { var y = 0; y = q; return y; }; return fncall0(f); }'"$FTE" one
refuse "SV14 GY = GQ; globals in a fn" "cannot assign 'GY' from 'GQ', $SVW" "$SQ"'fn g(): i64 { GY = GQ; return GY; }'"$FTE" one
refuse "SV15 after the first top-level statement" "cannot initialise 'GZ: i64' from 'GQ', $SVW" "$SQ"'syscall(1, 1, "", 0);
var GZ: i64 = GQ;
fn g(): i64 { return GZ; }'"$FTE" one
refuse_at "SV16 the declaration zone: var GZ: i32 = GQ;" "24:15: cannot initialise 'GZ: i32' from 'GQ', which is the struct 'Q' - declare 'GZ: Q' or bind a field" "$SQ"'var GZ: i32 = GQ;
fn g(): i64 { return GZ; }'"$FTE"
refuse "SV17 var p: *i64 = q; (D14's words)" "cannot initialise 'p: \*i64' from 'q', $SVW - declare 'p: Q' and take" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var p: *i64 = q; return 0; }'"$FTE" one
refuse "SV18 p = q; p a *i64 (D32's words)" "cannot assign 'p: \*i64' from 'q', $SVW - declare 'p: Q' and take" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var x = 0; var p: *i64 = &x; p = q; return 0; }'"$FTE" one
refuse "SV19 a for step y = q" "cannot assign 'y' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var y = 0; for (var i = 0; i < 1; y = q) { i = 1; } return y; }'"$FTE" one
SGM="generic 'gv' has no i64 (or other scalar) instance"
refuse "SV20 y = q; (y: T) at i64: a stub" "$SGM" "$SQ"'fn gv<T>(x: T): i64 { var y: T = x; var q = Q { 333, 444 }; y = q; return 7; }
fn g(): i64 { return gv(1); }'"$FTE" one
refuse "SV21 *p = q; (p: *T, q a parameter) at i64: a stub" "$SGM" "$SQ"'fn gv<T>(p: *T, q: Q): i64 { *p = q; return 7; }
fn g(): i64 { var z = 1; var q = Q { 333, 444 }; return gv(&z, q); }'"$FTE" one
refuse "SV22 b.v += q; (b: *Box<T>) at i64: a stub" "$SGM" "$SQ"'fn gv<T>(b: *Box<T>): i64 { var q: Q; q.a = 333; b.v += q; return 7; }
fn g(): i64 { var b: Box<i64>; b.v = 1; return gv(&b); }'"$FTE" one
accept "SVK1 an 8 B struct value keeps its word" "$SQ"'fn g(): i64 { var s = S8 { 7 }; var y = 0; y = s; var z: i64 = s; var w = W { 1, 0 }; w.n = s; y += s; return y + z + w.n; }'"$FTE" 28 'syscall(60, 28);'
accept "SVK2 a handle keeps its address" "$SQ"'fn g(): i64 { var h: Q = alloc(16); var y = 0; y = h; var z: i64 = h; var x = 0; var p = &x; *p = h; if (y == z) { if (x == z) { return 3; } } return 0; }'"$FTE" 3 'syscall(60, 3);'
accept "SVK3 a struct destination copies" "$SQ"'fn g(): i64 { var q = Q { 3, 4 }; var r: Q = q; r = GQ; r = q; var pq: *Q = &r; *pq = q; var w: WF; w.q = q; return r.a * 10 + w.q.b; }'"$FTE" 34 'syscall(60, 34);'
accept "SVK4 a field of the value keeps its word" "$SQ"'fn g(): i64 { var q = Q { 3, 4 }; var y = 0; y = q.a; var z: i64 = (q).b; y += q.b; return y * 10 + z; }'"$FTE" 74 'syscall(60, 74);'
accept "SVK5 y = q; (y: T) at T = Q copies" "$SQ"'fn gv<T>(x: T): i64 { var y: T = x; var q = Q { 3, 4 }; y = q; return y.a * 10 + y.b; }
fn g(): i64 { var q = Q { 1, 2 }; return gv(q); }'"$FTE" 34 'syscall(60, 34);'

echo "=== 6.7.17 (D111, agent default): a struct value or call over 8 B in the word slots no written rule decides ==="
# The vala review's second blocked item (D111, AGENT DEFAULT, the struct twin of D24 / D101): `take(q)`,
# `take(mkp())` (x: i64), `syscall(60, q)`, `return q;` from `: i64`, `if (q)`, `b[q]`, `q == r` passed the first
# word, silently. SW0 the item's repro verbatim (its first error: the panic latch), SW1-SW19 every slot and source;
# SWK1-SWK4 what a written rule keeps: an untyped parameter and an indirect call's argument take the word (guide § "A struct over 8 bytes is not a word"),
# an operand after an integer one and a unary `-` / `~` / `!` is word arithmetic (6.7.11; the user's 2026-10-13), a fn
# with no declared return forwards; 8 B, a handle, a field of the value, `+ - * /` dispatch.
SW0S='struct Q { a; b; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn take(x: i64): i64 { return x; }
fn main(): i64 { var q = Q { 333, 444 }; return take(q) + take(mkp()) + (1 + q) - 999; }
syscall(60, main());
'
refuse_at "SW0 the item's repro verbatim (its first error)" "4:54: a struct value cannot be passed to an integer parameter - 'q' is the struct 'Q', passed to parameter 'x' of 'take'" "$SW0S"
WQ="$SQ"'fn take(x: i64): i64 { return x; }
fn tf(x: f64): i64 { return 0; }
fn tu(x): i64 { return x; }
'
SWP="a struct value cannot be passed to an integer parameter"
SWU="a struct value cannot be used as an integer"
SWR="a struct value cannot be returned as i64"
refuse "SW1 take(mkp()), a call into x: i64" "$SWP - 'mkp' returns the struct 'Q', passed to parameter 'x' of 'take'" "$WQ"'fn g(): i64 { return take(mkp()); }'"$FTE" one
refuse "SW2 tf(q), an f64 parameter" "a struct value cannot be passed to an f64 parameter - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return tf(q); }'"$FTE" one
refuse "SW3 take(q.dup()), a method's result" "$SWP - 'Q.dup' returns the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return take(q.dup()); }'"$FTE" one
refuse "SW4 syscall(60, q)" "$SWP - 'q' is the struct 'Q', passed to 'syscall'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return syscall(60, q); }'"$FTE" one
refuse "SW5 store64(p, q)" "$SWP - 'q' is the struct 'Q', passed to 'store64'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var x = 0; store64(&x, q); return x; }'"$FTE" one
refuse "SW6 return q; from an : i64 fn" "$SWR - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return q; }'"$FTE" one
refuse "SW7 return mkp(); from an : i64 fn" "$SWR - 'mkp' returns the struct 'Q'" "$WQ"'fn g(): i64 { return mkp(); }'"$FTE" one
refuse "SW8 return (w.q); a struct-typed field" "$SWR - 'w\.q' is the struct 'Q'" "$WQ"'fn g(): i64 { var w: WF; return (w.q); }'"$FTE" one
refuse "SW9 if (q)" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; if (q) { return 1; } return 0; }'"$FTE" one
refuse "SW10 while (mkp())" "$SWU - 'mkp' returns the struct 'Q'" "$WQ"'fn g(): i64 { while (mkp()) { return 1; } return 0; }'"$FTE" one
refuse "SW11 b[q], an index" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var b: i64[4]; return b[q]; }'"$FTE" one
refuse "SW12 q == r, a left operand" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var r = q; if (q == r) { return 1; } return 0; }'"$FTE" one
refuse "SW13 *pq % 2" "$SWU - '\*pq' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var pq: *Q = &q; return *pq % 2; }'"$FTE" one
refuse "SW14 a range bound 0..q" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var s = 0; for x in 0..q { s = s + 1; } return s; }'"$FTE" one
refuse "SW15 match q { .. }" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; match q { 3 => { return 1; } _ => { return 2; } } return 0; }'"$FTE" one
refuse "SW16 a for condition" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; for (var i = 0; q; i = i + 1) { return 1; } return 0; }'"$FTE" one
refuse "SW17 a by-value parameter into x: i64" "$SWP - 'q' is the struct 'Q', passed to parameter 'x' of 'take'" "$WQ"'fn f(q: Q): i64 { return take(q); }
fn g(): i64 { var q = Q { 3, 4 }; return f(q); }'"$FTE" one
refuse "SW18 a global into x: i64" "$SWP - 'GQ' is the struct 'Q'" "$WQ"'fn g(): i64 { return take(GQ); }'"$FTE" one
refuse "SW19 at top level: take(GQ)" "$SWP - 'GQ' is the struct 'Q'" "$WQ"'var r0 = take(GQ);
fn g(): i64 { return r0; }'"$FTE" one
# SW20 (6.7.21, met beside D6) — a top-level call over 16 B into x: i64 refuses itself ("needs storage in a fn's
# frame"); through 6.7.20 D111's line came first (at the callee), then the frame refusal past the `(` (two errors). One
# now, at the callee: `_ssc_arg` runs only when the argument reported nothing (`_bx_pcmpe_arg`). RED on ec63c2194 (2
# error lines).
refuse "SW20 at top level: take(mk24()), the call's one refusal" "'mk24' $MT" "$WQ"'fn mk24(): Q3 { var q: Q3; q.a = 1; return q; }
var r0 = take(mk24());
fn g(): i64 { return r0; }'"$FTE" one
# SWM (6.8.0, met by the sret lane) — a method's result a `return` refuses by its tokens is named as the source spells
# it, 'Q.dup', as the argument (SW3) and every parse-record refusal name it: `return q.dup();` from a scalar fn said
# 'dup' (`_ssc_tok`, now `_ssc_tmeth`). SWM1-SWM3 RED on f8bc6e778 ('dup'); SWMK a free call keeps its name (green).
refuse "SWM1 return q.dup(); from an : i64 fn" "$SWR - 'Q\.dup' returns the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return q.dup(); }'"$FTE" one
refuse "SWM2 return (q.dup()); a parameter's" "$SWR - 'Q\.dup' returns the struct 'Q'" "$WQ"'fn f(q: Q): i64 { return (q.dup()); }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWM3 return v.w.dup(); after a field" "$SWR - 'Q\.dup' returns the struct 'Q'" "$WQ"'struct VQ { w: Q; n; }
fn f(v: VQ): i64 { return v.w.dup(); }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWMK return mkp(); a free call keeps its name" "$SWR - 'mkp' returns the struct 'Q'" "$WQ"'fn g(): i64 { return mkp(); }'"$FTE" one
# SWP (6.8.0, met by the sret lane beside AGENT DEFAULT a32) — A STRUCT CALL RESULT OVER 8 B RETURNED FROM A FN DECLARED
# TO RETURN A POINTER: `return mkp();` from a fn returning `*Q`, `*Pt`, `*u8`, `**Q` handed back the result's first word
# as the pointer, silently (333), where `var h: *Pt = mkp();` (6.7.13's D14, "at every path": 6.7.14's D28 (a)), a
# literal's pointer element (D16) and an argument refuse it. D111's return arm (`_ssc_rscal`) let no pointer return
# through; it now lets one through (`_ssc_rp`) for a whole call, a method, an operator, a known `&f` call, an `#inline`
# fn's and a generic's — its base too, since a temporary is no pointer at any T (SWP10, named as written; an instance
# whose base is a stub names its type as bound, SWP8) — and leaves a struct VALUE to the `*S` return arms (a24 / a32).
# SWP1-SWP10 RED on f8bc6e778 (they compiled); SWPK1 a regression row (green before); SWPX SWP1 on aarch64 / cx / PE.
SWPR="a struct value cannot be returned as"
refuse "SWP1 return mkp(); from a fn returning *Q" "$SWPR \*Q - 'mkp' returns the struct 'Q'" "$WQ"'fn rp(): *Q { return mkp(); }
fn g(): i64 { return rp(); }'"$FTE" one
refuse "SWP2 ... returning *Pt" "$SWPR \*Pt - 'mkp' returns the struct 'Q'" "$WQ"'fn rp(): *Pt { return mkp(); }
fn g(): i64 { return rp(); }'"$FTE" one
refuse "SWP3 ... returning *u8, a 24-byte Q3" "$SWPR \*u8 - 'mk3' returns the struct 'Q3'" "$WQ"'fn rp(): *u8 { return mk3(); }
fn g(): i64 { return rp(); }'"$FTE" one
refuse "SWP4 return (mkp()); returning **Q" "$SWPR \*\*Q - 'mkp' returns the struct 'Q'" "$WQ"'fn rp(): **Q { return (mkp()); }
fn g(): i64 { return rp(); }'"$FTE" one
refuse "SWP5 return q.dup(); a method" "$SWPR \*Q - 'Q\.dup' returns the struct 'Q'" "$WQ"'fn rp(q: Q): *Q { return q.dup(); }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWP6 return a + b; an operator" "$SWPR \*Q - 'Q_add' returns the struct 'Q'" "$WQ"'fn rp(a: Q, b: Q): *Q { return a + b; }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWP7 return fncall0(&mkp);" "$SWPR \*Q - 'mkp' returns the struct 'Q'" "$WQ"'fn rp(): *Q { return fncall0(&mkp); }
fn g(): i64 { return rp(); }'"$FTE" one
refuse "SWP8 a generic instance at T = Pt (its base a stub)" "$SWPR \*Pt - 'mkp' returns the struct 'Q'" "$WQ"'fn rp<T>(x: T): *T { var z = x.x; return mkp(); }
fn g(): i64 { var p = Pt { 1, 2 }; return rp(p); }'"$FTE" one
refuse "SWP9 an #inline fn, replayed twice" "$SWPR \*Q - 'mkp' returns the struct 'Q'" "$WQ"'#inline fn rp(): *Q { return mkp(); }
fn g(): i64 { return rp() + rp(); }'"$FTE" one
accept "SWPK1 kept: an 8-byte struct, a Str, *p, p" "$WQ"'fn r8(): *S8 { return mk8(); }
fn rs(): *Str { return mks(); }
fn rd(p: *Q): *Q { return *p; }
fn rq(p: *Q): *Q { return p; }
fn g(): i64 { var q = mkp(); var s: *Str = rs(); return (r8() == 9) + (str_len(s) == 3) + (rd(&q) == &q) + (rq(&q) == &q) + 38; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
refuse "SWP10 a generic's base *T: refused at the definition" "$SWPR \*T - 'mkp' returns the struct 'Q'" "$WQ"'fn rp<T>(): *T { return mkp(); }
fn g(): i64 { return 42; }'"$FTE" one
# SWS (6.8.0, met by the sret lane beside AGENT DEFAULT a32; the user's 6.7.16 D1 read at a `return`) — A GENERIC
# RETURNING A CONCRETE STRUCT OVER 8 B THROUGH A RETURN TYPE NAMED BY ITS TYPE PARAMETER (`: T`, `: *T`, `: **T`) has no
# scalar instance: at T = i64 (the base) `return mkp();` / `return q;` / `return *p;` / a handle's `*q` handed back the
# first word (77 / 7, silently), which a plain fn refuses (D111; a32; SWP), and the base parse leaves a T-typed return
# to its instances. The stub scan marks it (`_gs_ret_sres`, kind 8): its scalar calls are refused by name, the note
# naming the value: `*`s and a name, a handle's `*h`, `*n.p` of a `*Q` field, `*gq()` / `*n.pq()` of a `: *Q` call or
# method, `*(p + 0)`. Through `: *T` only a struct VALUE makes the stub (a struct T takes its address); a call's result
# is a temporary at every T, refused at the definition (SWS5). SWS1-SWS11 RED on f8bc6e778 (they compiled); SWSK1 / SWSK2 regression rows (green before); SWSX SWS1
# on aarch64 / cx / PE.
SWSM="generic 'gs' has no i64 (or other scalar) instance"
SWSN="'gs' returns a struct over 8 bytes through its return type, which names its type parameter"
sws_note() {  # $1 label  $2 the note's line:col
    if grep -qF "  note: <source>:$2: $SWSN" "$D/r.err"; then printf '  ok(refused): %-28s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %-34s %s\n' "$1" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
}
refuse "SWS1 gs(5): return mkp(); through : T" "$SWSM" "$WQ"'fn gs<T>(x: T): T { return mkp(); }
fn g(): i64 { return gs(5); }'"$FTE" one
sws_note "SWS1n the note names the value" "27:28"
refuse "SWS2 gs(p, 5): return *p; of a *Q through : T" "$SWSM" "$WQ"'fn gs<T>(p: *Q, x: T): T { return *p; }
fn g(): i64 { var q = mkp(); return gs(&q, 5); }'"$FTE" one
sws_note "SWS2n" "27:35"
refuse "SWS3 gs(q, 5): return q; of a q: Q" "$SWSM" "$WQ"'fn gs<T>(q: Q, x: T): T { return q; }
fn g(): i64 { return gs(mkp(), 5); }'"$FTE" one
refuse "SWS4 gs<i64>(p): return *p; through : *T" "$SWSM" "$WQ"'fn gs<T>(p: *Q): *T { return *p; }
fn g(): i64 { var q = mkp(); return gs<i64>(&q); }'"$FTE" one
sws_note "SWS4n" "27:30"
refuse "SWS5 return mkp(); through : *T: refused at the definition, no stub" "$SWPR \*T - 'mkp' returns the struct 'Q'" "$WQ"'fn gs<T>(): *T { return mkp(); }
fn g(): i64 { return gs<i64>(); }'"$FTE" one
refuse "SWS6 gs<i64>(pp): return **pp; through : **T" "$SWSM" "$WQ"'fn gs<T>(pp: **Q): **T { return **pp; }
fn g(): i64 { var q = mkp(); var p: *Q = &q; return gs<i64>(&p); }'"$FTE" one
refuse "SWS7 gs(5): a handle's *h through : T" "$SWSM" "$WQ"'fn gs<T>(x: T): T { var h: Q = alloc(16); return *h; }
fn g(): i64 { alloc_init(); return gs(5); }'"$FTE" one
refuse "SWS8 gs<i64>(n): *n.p of a *Q field through : *T" "$SWSM" "$WQ"'struct NQ { p: *Q; k; }
fn gs<T>(n: NQ): *T { return *n.p; }
fn g(): i64 { var q = mkp(); var n: NQ = NQ { &q, 1 }; return gs<i64>(n); }'"$FTE" one
refuse "SWS9 gs<i64>(): *gq() of a : *Q call" "$SWSM" "$WQ"'fn gq(): *Q { return alloc(16); }
fn gs<T>(): *T { return *gq(); }
fn g(): i64 { alloc_init(); return gs<i64>(); }'"$FTE" one
refuse "SWS10 gs<i64>(n): *n.pq() of a : *Q method" "$SWSM" "$WQ"'struct NQ { p: *Q; k; }
impl NQ { fn pq(self): *Q { return self.p; } }
fn gs<T>(n: NQ): *T { return *n.pq(); }
fn g(): i64 { var q = mkp(); var n: NQ = NQ { &q, 1 }; return gs<i64>(n); }'"$FTE" one
refuse "SWS11 gs<i64>(p): *(p + 0) through : *T" "$SWSM" "$WQ"'fn gs<T>(p: *Q): *T { return *(p + 0); }
fn g(): i64 { var q = mkp(); return gs<i64>(&q); }'"$FTE" one
accept "SWSK1 kept: the struct instances, x: T, a closure's return" "$WQ"'fn gs<T>(x: T): T { return mkp(); }
fn gp<T>(p: *Q): *T { return *p; }
fn id<T>(x: T): T { return x; }
fn gc<T>(x: T): T { var c = |k| { return mkp(); }; return x; }
fn g(): i64 { var q = mkp(); var r: Q = gs(mkp()); return (r.a == 333) + (gp<Q>(&q) == &q) + (id(5) == 5) + (gc(7) == 7) + 38; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWSK2 kept: a stub-shaped generic never called at a scalar T" "$WQ"'fn gs<T>(x: T): T { return mkp(); }
fn gn<T>(p: *Q): *T { return *p; }
fn g(): i64 { return 42; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWD (6.8.0, met by the sret lane beside a32) — THE D1 STUB SCAN READS A DEREFERENCE OF A POINTER TO A CONCRETE STRUCT
# AS THE STRUCT VALUE IT IS (`_gs_sres_big` asks `_gs_dx_big`), and a `var y: *T = ..` declaration as `p = ..` into a
# `p: *T` (`_gs_var_sres`; of a struct VALUE only, `_gs_tval_big`). `var h: *T = *p;` of a `p: *Q` warned "assigning
# non-pointer to typed pointer" at the base even when every call bound T = Q (where it is p, a24), and at T = i64 kept
# Q's first word; `var y: T = *p;`, `y = *p;` and `*d = *p;` (d: *T) kept it at T = i64, silently. SWD1-SWD4 RED on
# f8bc6e778; SWDK1 (no warning at T = Q only) RED; SWDK2 regression (green): `var h: *T = mkp();` is D14's refusal at
# the definition, a temporary at every T, as before.
SWDM="generic 'gd' has no i64 (or other scalar) instance"
refuse "SWD1 gd<i64>(&q): var h: *T = *p;" "$SWDM" "$WQ"'fn gd<T>(p: *Q): *T { var h: *T = *p; return h; }
fn g(): i64 { var q = mkp(); return gd<i64>(&q); }'"$FTE" one
if grep -qF "  note: <source>:27:27: 'gd' stores a struct result over 8 bytes in 'h', typed by its type parameter" "$D/r.err"; then
    printf '  ok(refused): %-28s\n' "SWD1n the note names h"; pass=$((pass+1))
else printf '  FAIL: %-34s %s\n' "SWD1n the note" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
refuse "SWD2 gd(&q, 5): var y: T = *p;" "$SWDM" "$WQ"'fn gd<T>(p: *Q, x: T): i64 { var y: T = *p; return 7; }
fn g(): i64 { var q = mkp(); return gd(&q, 5); }'"$FTE" one
refuse "SWD3 gd(&q, 5): y = *p; (y: T)" "$SWDM" "$WQ"'fn gd<T>(p: *Q, x: T): i64 { var y: T = x; y = *p; return 7; }
fn g(): i64 { var q = mkp(); return gd(&q, 5); }'"$FTE" one
refuse "SWD4 gd(&q, &z): *d = *p; (d: *T)" "$SWDM" "$WQ"'fn gd<T>(p: *Q, d: *T): i64 { *d = *p; return 7; }
fn g(): i64 { var q = mkp(); var z = 0; return gd(&q, &z); }'"$FTE" one
printf '%s' "$WQ"'fn gd<T>(p: *Q): *T { var h: *T = *p; return h; }
fn g(): i64 { var q = mkp(); var r: *Q = gd<Q>(&q); return (r == &q) + 41; }'"$FTE" > "$D/swdk.cyr"
nrefuse=$((nrefuse+1))
rc=0; "$CC" < "$D/swdk.cyr" > "$D/swdk.bin" 2> "$D/swdk.err" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/swdk.bin" ]; then printf '  FAIL: %-34s did not build: %s\n' "SWDK1" "$(grep '^error' "$D/swdk.err" | head -1)"; fail=$((fail+1))
elif grep -q '^warning' "$D/swdk.err"; then printf '  FAIL: %-34s %s\n' "SWDK1 a warning" "$(grep '^warning' "$D/swdk.err" | head -1)"; fail=$((fail+1))
else
    chmod +x "$D/swdk.bin"; r=0; ( ulimit -c 0; timeout 60 "$D/swdk.bin" ) > /dev/null 2>&1 || r=$?
    if [ "$r" = 42 ]; then printf '  ok(accepted): %-27s exit=42, no warning\n' "SWDK1 gd<Q> only: h is p"; pass=$((pass+1))
    else printf '  FAIL: %-34s exit=%s, want 42\n' "SWDK1" "$r"; fail=$((fail+1)); fi
fi
refuse "SWDK2 kept: var h: *T = mkp(); is D14's, at the definition" "cannot initialise 'h: \*T' from 'mkp', which returns the struct 'Q'" "$WQ"'fn gd<T>(x: T): i64 { var h: *T = mkp(); return 7; }
fn g(): i64 { return gd(5); }'"$FTE" one
# SWS12-SWS24 / SWD5-SWD10 (6.8.0, the sret review) — THE SPELLINGS THE D1 READER MISSED: a GLOBAL — an inline one's
# value (`return GQ;` through `: T` / `: *T`, `var y: T = GQ;`, `y = GQ;`, `b.v = GQ;`, `Box<T> { GQ, 1 }`: D106's
# "a struct value that is no call", `_gs_sval_glob`), `*GPQ` of a `*Q` global, `**GPPQ` of a `**Q` one, a handle
# global's `*GHQ` (`_gs_dx_gsid`) — the `*`s through wrapping parentheses (`*(*pp)`), a known `&f` through fncallN /
# callptr, a generic callee whose `: *Q` names no type parameter (`*gg(1)`), and `**` of a `: **Q` call, method or
# field (`**gpp()`, `**n.mpp()`, `**n.pp`), and `*p` of a `p: *Box<T>` / a generic callee's `: *Box<U>` (the generic
# struct sized by its base record, its layout at T = i64, as a by-value `q: Box<T>` already was). Each gave the
# struct's FIRST WORD at T = i64 with no diagnostic (exit 333 & 255 = 77) — RED on 473ed9dd1 (they compiled). SWSK3 /
# SWDK3 the same generics at T = Q (green before and after); SWSK4 what stays no stub: a parameter or a for-in variable
# named like the global, a handle global's own word, `*GPPQ` (a `*Q`), an 8-byte global, a generic callee's `: *Q`
# where Q is its own type parameter (whose token names no struct), `*p` of a `*W<T>` whose base record is 8 bytes.
SWV="$WQ"'var GPQ: *Q = 0;
var GPPQ: **Q = 0;
var GHQ: Q = 0;
var G8 = S8 { 5 };
struct NP { pp: **Q; k; }
impl NP { fn mpp(self): **Q { return self.pp; } }
fn gqp(): *Q { return &GQ; }
fn gpp(): **Q { return &GPQ; }
fn gg<U>(u: U): *Q { return &GQ; }
fn setg(): i64 { GPQ = &GQ; GPPQ = &GPQ; GHQ = &GQ; return 0; }
'
refuse "SWS12 gs(5): return GQ; an inline global through : T" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return GQ; }
fn g(): i64 { return gs(5); }'"$FTE" one
sws_note "SWS12n the note names the global" "37:28"
refuse "SWS13 gs(5): return GQ; through : *T" "$SWSM" "$SWV"'fn gs<T>(x: T): *T { return GQ; }
fn g(): i64 { return gs(5); }'"$FTE" one
refuse "SWS14 gs(5): return *GPQ; of a *Q global" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *GPQ; }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
refuse "SWS15 gs(5): return **GPPQ; of a **Q global" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return **GPPQ; }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
refuse "SWS16 gs(5): return *GHQ; of a handle global" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *GHQ; }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
refuse "SWS17 gs(pp, 5): return *(*pp); wrapped" "$SWSM" "$SWV"'fn gs<T>(pp: **Q, x: T): T { return *((*pp)); }
fn g(): i64 { setg(); return gs(&GPQ, 5); }'"$FTE" one
refuse "SWS18 gs(5): return *fncall0(&gqp);" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *fncall0(&gqp); }
fn g(): i64 { return gs(5); }'"$FTE" one
refuse "SWS19 gs(5): return *callptr(&gqp);" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *callptr(&gqp); }
fn g(): i64 { return gs(5); }'"$FTE" one
refuse "SWS20 gs(5): return *gg(1); a generic's : *Q" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *gg(1); }
fn g(): i64 { return gs(5); }'"$FTE" one
refuse "SWS20b gs(5): return *gg<i64>(1);" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *gg<i64>(1); }
fn g(): i64 { return gs(5); }'"$FTE" one
refuse "SWS21 gs(5): return **gpp(); a : **Q call" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return **gpp(); }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
refuse "SWS22 gs(n, 5): return **n.pp; a **Q field" "$SWSM" "$SWV"'fn gs<T>(n: NP, x: T): T { return **n.pp; }
fn g(): i64 { setg(); var n = NP { &GPQ, 1 }; return gs(n, 5); }'"$FTE" one
refuse "SWS23 gs(n, 5): return **n.mpp(); a : **Q method" "$SWSM" "$SWV"'fn gs<T>(n: NP, x: T): T { return **n.mpp(); }
fn g(): i64 { setg(); var n = NP { &GPQ, 1 }; return gs(n, 5); }'"$FTE" one
refuse "SWS24 gs(5): return *(GPQ + 0);" "$SWSM" "$SWV"'fn gs<T>(x: T): T { return *(GPQ + 0); }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
refuse "SWS25 gs(&b, 5): return *p; of a p: *Box<T>" "$SWSM" "$SWV"'fn gs<T>(p: *Box<T>, x: T): T { return *p; }
fn g(): i64 { var b: Box<i64>; b.v = 1; b.n = 2; return gs(&b, 5); }'"$FTE" one
refuse "SWS26 gs(5): return *gb(1); a generic's : *Box<U>" "$SWSM" "$SWV"'fn gb<U>(u: U): *Box<U> { return alloc(16); }
fn gs<T>(x: T): T { return *gb(1); }
fn g(): i64 { alloc_init(); return gs(5); }'"$FTE" one
refuse "SWD5 gd(5): var y: T = *GPQ;" "$SWDM" "$SWV"'fn gd<T>(x: T): T { var y: T = *GPQ; return y; }
fn g(): i64 { setg(); return gd(5); }'"$FTE" one
refuse "SWD6 gd(5): var y: T = GQ;" "$SWDM" "$SWV"'fn gd<T>(x: T): T { var y: T = GQ; return y; }
fn g(): i64 { return gd(5); }'"$FTE" one
refuse "SWD7 gd(5): y = GQ; (y: T)" "$SWDM" "$SWV"'fn gd<T>(x: T): T { var y: T = x; y = GQ; return y; }
fn g(): i64 { return gd(5); }'"$FTE" one
refuse "SWD8 gd(&z): *d = *GPQ; (d: *T)" "$SWDM" "$SWV"'fn gd<T>(d: *T): i64 { *d = *GPQ; return 7; }
fn g(): i64 { setg(); var z = 0; return gd(&z); }'"$FTE" one
refuse "SWD9 gd(&b): b.v = GQ; (b: *Box<T>)" "$SWDM" "$SWV"'fn gd<T>(b: *Box<T>): i64 { b.v = GQ; return 7; }
fn g(): i64 { var b: Box<i64>; b.v = 1; return gd(&b); }'"$FTE" one
refuse "SWD10 gd(5): Box<T> { GQ, 1 }" "$SWDM" "$SWV"'fn gd<T>(x: T): i64 { var b = Box<T> { GQ, 1 }; return 7; }
fn g(): i64 { return gd(5); }'"$FTE" one
accept "SWSK3 the same returns at T = Q" "$SWV"'fn s14<T>(x: T): T { return *GPQ; }
fn s15<T>(x: T): T { return **GPPQ; }
fn s16<T>(x: T): T { return *GHQ; }
fn s17<T>(pp: **Q, x: T): T { return *((*pp)); }
fn s18<T>(x: T): T { return *fncall0(&gqp); }
fn s20<T>(x: T): T { return *gg(1); }
fn s21<T>(x: T): T { return **gpp(); }
fn s22<T>(n: NP, x: T): T { return **n.pp; }
fn s24<T>(x: T): T { return *(GPQ + 0); }
fn s13<T>(x: T): *T { return GQ; }
fn g(): i64 { setg(); var n = NP { &GPQ, 1 }; var a: Q = s14(GQ); var b: Q = s15(GQ); var c: Q = s16(GQ); var d: Q = s17(&GPQ, GQ);
  var e: Q = s18(GQ); var f: Q = s20(GQ); var h: Q = s21(GQ); var i: Q = s22(n, GQ); var j: Q = s24(GQ); var p: *Q = s13(GQ);
  return (a.a == 333) + (b.b == 444) + (c.a == 333) + (d.b == 444) + (e.a == 333) + (f.b == 444) + (h.a == 333) + (i.b == 444) + (j.a == 333) + (p == &GQ) + 32; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWDK3 the same stores at T = Q copy" "$SWV"'fn d5<T>(x: T): T { var y: T = *GPQ; return y; }
fn d6<T>(x: T): T { var y: T = GQ; return y; }
fn d7<T>(x: T): T { var y: T = x; y = GQ; return y; }
fn d8<T>(d: *T): i64 { *d = *GPQ; return 7; }
fn g(): i64 { setg(); var l = Q { 1, 2 }; var a: Q = d5(l); var b: Q = d6(l); var c: Q = d7(l); d8(&l);
  return (a.a == 333) + (b.b == 444) + (c.a == 333) + (l.b == 444) + 38; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWSK4 kept: no stub where no struct value is" "$SWV"'fn k1<T>(x: T, GQ: T): T { return GQ; }
fn k2<T>(x: T): T { var r: T = x; for GQ in 0..2 { r = GQ; } return r; }
fn k3<T>(x: T): T { var f = |GPQ| { var y: T = *GPQ; return 0; }; return x; }
fn k4<T>(x: T): T { return GHQ; }
fn k5<T>(x: T): T { return *GPPQ; }
fn k6<T>(x: T): T { return G8; }
fn gd<Q>(u: *Q): *Q { return u; }
fn k7<T>(x: T): T { var z = 5; return *gd(&z); }
struct W1<T> { v: T; }
fn k8<T>(p: *W1<T>, x: T): T { return *p; }
fn g(): i64 { setg(); var w: W1<i64>; w.v = 9; return (k1(5, 6) == 6) + (k2(5) == 1) + (k3(5) == 5) + (k4(5) == &GQ) + (k5(5) == &GQ) + (k6(5) == 5) + (k7(1) == 5) + (k8(&w, 1) == 9) + 34; }'"$FTE" 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWN (6.8.0, met by the dstub lane beside AGENT DEFAULT a36) — a refused return names the callee and the struct as the
# source spells them: `return mk1(c);` said "'c' returns the struct 'P3'" (the last name in the call, an argument's:
# `_ssc_tok`, now `_ssc_cnm`), and a generic struct's instance was its table name, 'Bx$P3' (`_ssc_err`, now `_sn_pr`).
# SWN1-SWN5 RED on 5d558852d; SWNK a regression row (green before).
SWNP='include "lib/fnptr.cyr"
struct P3 { x; y; z; }
struct Bx<U> { v: U; n; }
var GL: P3 = P3 { 7, 8, 9 };
var GB: Bx<P3> = Bx<P3> { GL, 1 };
fn mk1(a: i64): P3 { var r: P3 = P3 { a, 2, 3 }; return r; }
fn mkb(): Bx<P3> { var r: Bx<P3>; r.v = GL; r.n = 1; return r; }
fn take(x: i64): i64 { return x; }
'
refuse "SWN1 return mk1(c); names the callee" "$SWR - 'mk1' returns the struct 'P3'" "$SWNP"'fn f(c: i64): i64 { return mk1(c); }
fn g(): i64 { return f(1); }'"$FTE" one
refuse "SWN2 return (mk1(c + 1)); from a *u8 fn" "a struct value cannot be returned as \*u8 - 'mk1' returns the struct 'P3'" "$SWNP"'fn f(c: i64): *u8 { return (mk1(c + 1)); }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWN3 return fncall1(&mk1, c); names mk1" "$SWR - 'mk1' returns the struct 'P3'" "$SWNP"'fn f(c: i64): i64 { return fncall1(&mk1, c); }
fn g(): i64 { return f(1); }'"$FTE" one
refuse "SWN4 return b; of a b: Bx<P3>" "$SWR - 'b' is the struct 'Bx<P3>'" "$SWNP"'fn f(b: Bx<P3>): i64 { return b; }
fn g(): i64 { return 0; }'"$FTE" one
refuse "SWN5 take(mkb())" "$SWP - 'mkb' returns the struct 'Bx<P3>', passed to parameter 'x' of 'take'" "$SWNP"'fn g(): i64 { return take(mkb()); }'"$FTE" one
refuse "SWNK return GL.dup(c); a method keeps its name" "$SWR - 'P3\.dup' returns the struct 'P3'" "$SWNP"'impl P3 { fn dup(self, c): P3 { var r: P3 = P3 { c, 2, 3 }; return r; } }
fn f(c: i64): i64 { return GL.dup(c); }
fn g(): i64 { return f(1); }'"$FTE" one
# SWA (6.8.0, AGENT DEFAULT a36, the coordinator's, 2026-12-21; no issue file: met repairing struct_handle_deref.sh's
# mutants M-PR4 and M-VR5) — THE D1 STUB SCAN READS EVERY STRUCT VALUE A `: T` / `: *T` / `: **T` RETURN HANDS BACK THAT
# A PLAIN FN RETURNING `i64` / `*i64` REFUSES. The reader typed a dereference's operand only bare or as `(*pp)`, and a
# local only when a literal or a free call initialised it, so with `p: *P3` `return *(p);` — and `*(&GL)`, `*(&l)`, `var
# l: P3 = GL; return l;`, `var l: P3 = o.s; return l;` — handed the struct's FIRST WORD to the T = i64 instance,
# silently (exit 7; the spec's five, SWA0-SWA4 verbatim). Now `_gs_dx_sid` reads a `*`'s operand as the plain fn's
# `_hl_dpsid` does (any parentheses, `& NAME`, `k + p`, arithmetic on a field / call / `*pp`, `*idp(p)` of a `: *U`
# generic, an impl's untyped `self`), and `_gs_sval_sid` a local by what its declaration copies: every initialiser form,
# typed and untyped, a chain of copies by a loop. Each `swa` row states the class both ways: the plain fn refuses the
# value (green before) and the generic is a stub at i64, through each of the three returns.
# RED on 5d558852d (this gate laid over it): SWA0-SWA4, SWA0t, SWAX and the generic half of every swa row whose spelling
# the reader missed, SWAT, SWAM, SWAD, SWAC, and SWAK1 (a `b: Bx<i32>` of 8 B was a false stub, sized by its base
# record). Regression rows, green before: the plain halves, SWAS1, SWAF.
SWAG="generic 'g' has no i64 (or other scalar) instance"
SWAH='struct P3 { x; y; z; }
struct O { s: P3; n; }
var GL: P3 = P3 { 7, 8, 9 };
'
SWA0S="$SWAH"'fn g<T>(p: *P3): *T { return *(p); }
fn main(): i64 { var p: *P3 = &GL; var h = g<i64>(p); return h; }
syscall(60, main());
'
SWA1S="$SWAH"'fn g<T>(x: T): *T { return *(&GL); }
fn main(): i64 { var p: *P3 = &GL; var h = g<i64>(5); return h; }
syscall(60, main());
'
SWA2S="$SWAH"'fn g<T>(x: T): *T { var l: P3 = P3 { 1, 2, 3 }; return *(&l); }
fn main(): i64 { var p: *P3 = &GL; var h = g<i64>(5); return h; }
syscall(60, main());
'
SWA3S="$SWAH"'fn g<T>(x: T): *T { var l: P3 = GL; return l; }
fn main(): i64 { var p: *P3 = &GL; var h = g<i64>(5); return h; }
syscall(60, main());
'
SWA4S="$SWAH"'fn g<T>(x: T): *T { var o: O = O { GL, 1 }; var l: P3 = o.s; return l; }
fn main(): i64 { var p: *P3 = &GL; var h = g<i64>(5); return h; }
syscall(60, main());
'
swa_note() {  # $1 label  $2 the note's line:col
    if grep -qF "  note: <source>:$2: 'g' returns a struct over 8 bytes through its return type, which names its type parameter" "$D/r.err"; then
        printf '  ok(refused): %-28s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %-34s %s\n' "$1" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
}
refuse "SWA0 the repro verbatim: return *(p);" "$SWAG" "$SWA0S" one
swa_note "SWA0n the note names the value" "4:30"
refuse "SWA1 return *(&GL);" "$SWAG" "$SWA1S" one
swa_note "SWA1n" "4:28"
refuse "SWA2 return *(&l);" "$SWAG" "$SWA2S" one
swa_note "SWA2n" "4:56"
refuse "SWA3 var l: P3 = GL; return l;" "$SWAG" "$SWA3S" one
swa_note "SWA3n" "4:44"
refuse "SWA4 var l: P3 = o.s; return l;" "$SWAG" "$SWA4S" one
swa_note "SWA4n" "4:69"
refuse "SWA0t g<i32>(p)" "$SWAG" "$(printf '%s' "$SWA0S" | sed 's/g<i64>/g<i32>/')
" one
refuse "SWA0t g<f64>(p)" "$SWAG" "$(printf '%s' "$SWA0S" | sed 's/g<i64>/g<f64>/')
" one
SWAP='include "lib/alloc.cyr"
include "lib/fnptr.cyr"
struct P3 { x; y; z; }
struct O { s: P3; n; }
struct N { p: *P3; pp: **P3; k; }
struct Bx<U> { v: U; n: U; }
var GL: P3 = P3 { 7, 8, 9 };
var GO: O = O { GL, 1 };
var GP: *P3 = &GL;
var GPP: **P3 = &GP;
var GH: P3 = 0;
var GN: N = N { &GL, 0, 3 };
var GB: Bx<P3> = Bx<P3> { GL, GL };
fn mk(): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; }
fn gp(): *P3 { return &GL; }
fn gpp(): **P3 { return &GP; }
fn idp<U>(u: *U): *U { return u; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x, a.y + b.y, a.z + b.z }; return r; }
impl P3 {
    fn dup(self): P3 { var r: P3 = P3 { self.x, self.y, self.z }; return r; }
    fn me(self): *P3 { return self; }
}
'
SWAA='p: *P3, pp: **P3, q: P3, o: *O, n: *N, b: Bx<P3>, c: i64'
SWAC='&GL, &GP, GL, &GO, &GN, GB, 1'
SWAV="is the struct 'P3'\|is the struct 'Bx<P3>'\|returns the struct 'P3'\|returns the struct 'Bx<P3>'"
swa() {  # $1 label  $2 the body, its `return` last  [$3 the returns, `T *T **T`]  [$4 the prelude, $SWAP]
    # The returns hold `*`: unquoted, `*T` / `**T` would name the files of the root ending in `T` (the gate runs there)
    # wherever a caller left file-name expansion on. Off here, and put back as the caller had it.
    case $- in *f*) swa_glob=0 ;; *) swa_glob=1; set -f ;; esac
    for ty in ${3:-T *T **T}; do
        refuse "$1 [plain ${ty%T}i64]" "$SWAV" "${4:-$SWAP}"'fn g('"$SWAA"'): '"${ty%T}"'i64 { '"$2"' }
fn main(): i64 { alloc_init(); GH = alloc(24); var r = g('"$SWAC"'); return 0; }
syscall(60, main());
' one
        refuse "$1 [: $ty]" "$SWAG" "${4:-$SWAP}"'fn g<T>('"$SWAA"'): '"$ty"' { '"$2"' }
fn main(): i64 { alloc_init(); GH = alloc(24); var r = g<i64>('"$SWAC"'); return 0; }
syscall(60, main());
' one
    done
    if [ "$swa_glob" = 1 ]; then set +f; fi
}
set -f   # the lists below hold `*`
# the value itself: a dereference's operand in any parentheses, `& NAME`, arithmetic either way round, a generic's `: *U`
while IFS= read -r e; do swa "SWAE return $e;" "return $e;"; done <<'EOF'
*(p)
*((p))
(*(p))
*(GP)
**(pp)
*(*(pp))
**(GPP)
*(GH)
*(&GL)
*&GL
*((&GL))
*(&q)
**(&p)
**&p
**(&GP)
*(1 + p)
*((p + 1))
*((p) + 1)
*(1 + GP)
*(p + 1 - 1)
*(*pp + 1)
*(n.p + 1)
*(gp() + 1)
*(n.p)
**(n.pp)
*(gp())
**(gpp())
*(fncall0(&gp))
*(callptr(&gp))
*idp(p)
*(idp(&GL))
*idp<P3>(p)
*(p.me())
b.v
(b).v
b
EOF
# `var l: P3 = E; return l;`, each E a copy: a value, a `*S` name, a `*pp`; and l itself through `*(&l)`
SWAL='var l0: P3 = P3 { 1, 2, 3 }; var h0: P3 = alloc(24); '
while IFS= read -r e; do swa "SWAI var l: P3 = $e;" "${SWAL}var l: P3 = $e; return l;"; done <<'EOF'
(GL)
l0
q
(q)
p
(p)
GP
*p
*(p)
**pp
*pp
*(p + 1)
*(&GL)
*(&l0)
*(&p)
*GP
*GH
*h0
*(h0)
(o.s)
(*o).s
GO.s
mk()
(mk())
GL.dup()
p.dup()
GL + GL
*p + *p
fncall0(&mk)
callptr(&mk)
*gp()
*gpp()
*n.p
*idp(p)
b.v
EOF
swa "SWAI return *(&l); of a copy" 'var l: P3 = *(p); return *(&l);'
# `var l = E; return l;`: a copy of a name that holds one, or of a struct result
while IFS= read -r e; do swa "SWAU var l = $e;" "${SWAL}var l = $e; return l;"; done <<'EOF'
GL
(GL)
l0
q
mk()
(mk())
GL.dup()
GL + GL
fncall0(&mk)
EOF
# where the declaration sits, and what it copies in turn
while IFS='|' read -r w e; do swa "SWAB $w" "$e"; done <<'EOF'
no initialiser|var l: P3; l = GL; return l;
reassigned|var l: P3 = GL; l = mk(); return l;
an if body|if (c) { var l: P3 = GL; return l; } return 0;
an else body|if (c) { return 0; } else { return *(p); }
a while body|while (c) { var l: P3 = *p; return *(&l); } return 0;
a for body|for (var i = 0; i < 3; i = i + 1) { var l: P3 = GO.s; return l; } return 0;
a match arm|match (c) { 1 => { return *(p); } _ => { return 0; } } return 0;
an outer block's|var l: P3 = GL; if (c) { return l; } return 0;
shadowing a word|var l = 5; if (c) { var l: P3 = GL; return l; } return 0;
a chain, typed|var a: P3 = GL; var l: P3 = a; return l;
a chain, untyped|var a = GL; var l = a; var m = l; return m;
a chain, mixed|var a: P3 = GL; var k = a; var l: P3 = k; return l;
an untyped copy's field|var l = GO; return l.s;
... its *P3 field|var l = GN; return *(l.p);
a generic struct's literal|var l = Bx<P3> { GL, GL }; return l.v;
... a copy, whole|var l: Bx<P3> = b; return l;
a *P3 local|var l: *P3 = p; return *(l);
EOF
swa "SWAT return *p + *p;" 'return *p + *p;' T
swa "SWAT return *GP + GL;" 'return *GP + GL;' T
swa "SWAT return **pp + GL;" 'return **pp + GL;' T
swa "SWAT return callptr(&mk);" 'return callptr(&mk);' T
for e in '*self' '*(self)' '(*self)'; do
    refuse "SWAM a method's return $e;" "has no i64 (or other scalar) instance" "$SWAP"'impl P3 { fn zf<T>(self): *T { return '"$e"'; } }
fn main(): i64 { var r = GL.zf<i64>(); return 0; }
syscall(60, main());
' one
done
set +f
refuse "SWAM a method's var l: P3 = self;" "has no i64 (or other scalar) instance" "$SWAP"'impl P3 { fn zf<T>(self): *T { var l: P3 = self; return l; } }
fn main(): i64 { var r = GL.zf<i64>(); return 0; }
syscall(60, main());
' one
refuse "SWAM an #inline fn's return *(p);" "$SWAG" "$SWAP"'#inline fn g<T>(p: *P3): *T { return *(p); }
fn main(): i64 { var r = g<i64>(&GL); return 0; }
syscall(60, main());
' one
# the same readers in a store typed by T (6.7.16's D1, 6.7.17's D106): the note's words are the store's
while IFS= read -r e; do
    refuse "SWAD $e" "$SWAG" "$SWAP"'fn g<T>(p: *P3, x: T, d: *T, bx: *Bx<T>): i64 { var l: P3 = GL; '"$e"' return 7; }
fn main(): i64 { var z = 1; var bx: Bx<i64>; bx.v = 1; return g(&GL, 5, &z, &bx); }
syscall(60, main());
' one
    if grep -qF "'g' stores a struct result over 8 bytes" "$D/r.err"; then printf '  ok(refused): %-28s\n' "SWADn $e"; pass=$((pass+1))
    else printf '  FAIL: %-34s %s\n' "SWADn $e" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
done <<'EOF'
var y: T = l;
var y: T = *(p);
var y: T = x; y = l;
*d = *(p);
bx.v = l;
var w = Bx<T> { l, x };
var h: *T = l;
var h: *T = *(p);
EOF
# a chain of copies is read once a link, not twice (a receiver and an operand): 2^40 readings without the memo
SWACS=$(i=1; while [ $i -lt 40 ]; do printf 'var a%d = a%d.dup() + GL; ' "$i" $((i - 1)); i=$((i + 1)); done)
printf '%s' "$SWAP"'fn g<T>(x: T): *T { var a0 = GL; '"$SWACS"'return a39; }
fn main(): i64 { var r = g(5); return 0; }
syscall(60, main());
' > "$D/swac.cyr"
nrefuse=$((nrefuse+1))
timeout 20 "$CC" < "$D/swac.cyr" > "$D/swac.bin" 2> "$D/swac.err" || true
if grep -q "$SWAG" "$D/swac.err"; then printf '  ok(refused): %-28s\n' "SWAC 40 untyped links of dup() + GL"; pass=$((pass+1))
else printf '  FAIL: %-34s %s\n' "SWAC 40 untyped links" "not refused within 20 s: $(head -1 "$D/swac.err")"; fail=$((fail+1)); fi
accept "SWAK1 kept at i64: a word is no struct value" "$SWAP"'struct S8 { w: i32; v: i32; }
var G8: S8 = S8 { 5, 0 };
fn k1<T>(x: T): *T { var h: P3 = alloc(24); return h; }
fn k2<T>(x: T): *T { var h: P3 = gp(); return h; }
fn k3<T>(x: T): *T { var h: P3 = GH; return h; }
fn k4<T>(x: T): T { var l: S8 = G8; return l; }
fn k5<T>(x: T): T { var l = G8; return *(&l); }
fn k7<T>(pp: **P3): *T { return *(pp); }
fn k8<T>(p: *P3): *T { var l = p; return l; }
fn k9<T>(x: T): T { var l: P3 = GL; var r: T = x; for l in 0..3 { r = l; } return r; }
fn ka<T>(x: T): T { var l: P3 = GL; if (x) { var l = 6; return l; } return 0; }
fn kb<T>(b: Bx<i32>, x: T): T { return b; }
fn kc<T>(x: T): T { var l: P3 = GL; return l.y; }
fn kd<T>(x: T): T { var l = GO; return l.s.y; }
fn ke<T>(h: P3, u: *T): T { return *(u); }
fn kf<T>(x: T): *T { var a: P3[2]; store64(&a, 5); return a; }
fn main(): i64 {
    alloc_init(); GH = alloc(24);
    var b: Bx<i32>; b.v = 3; b.n = 0; var z = 4;
    return (k1<i64>(1) != 0) + (k2<i64>(1) == &GL) + (k3<i64>(1) == GH) + (k4(1) == 5) + (k5(1) == 5) + (k7<i64>(&GP) == &GL)
        + (k8<i64>(&GL) == &GL) + (k9(5) == 2) + (ka(1) == 6) + (kb(b, 1) == 3) + (kc(1) == 8) + (kd(1) == 8) + (ke(GL, &z) == 4)
        + (kf<i64>(1) != 0) + 28;
}
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWAK2 kept at i64: a byte address is no *P3" "$SWAP"'fn k1<T>(x: T): T { var h: P3 = GH; return *(h + 8); }
fn k2<T>(x: T): T { return *(GH + 8); }
fn k3<T>(x: T): T { return *(8 + &GL); }
fn k4<T>(x: T): T { return *(&GL + 16); }
fn main(): i64 { alloc_init(); GH = alloc(24); GH.y = 5; return (k1(1) == 5) + (k2(1) == 5) + (k3(1) == 8) + (k4(1) == 9) + 38; }
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWAS1 kept at T = P3: each spelling is the struct" "$SWAP"'fn s1<T>(p: *P3): T { return *(p); }
fn s2<T>(x: T): T { return *(&GL); }
fn s3<T>(x: T): T { var l: P3 = GL; return l; }
fn s4<T>(o: *O): T { var l: P3 = o.s; return l; }
fn s5<T>(x: T): T { var l = GL; return l; }
fn s6<T>(p: *P3): T { return *(1 + p); }
fn s7<T>(n: *N): T { return *(n.p); }
fn s8<T>(p: *P3): T { return *idp(p); }
fn s9<T>(b: Bx<P3>): T { return b.v; }
fn sa<T>(p: *P3): *T { return *(p); }
fn sb<T>(x: T): *T { return *(&GL); }
fn sc<T>(p: *P3): *T { return *(1 + p); }
var GA: i64[6];
fn main(): i64 {
    GA[4] = 30; var pa: *P3 = &GA;
    var r1: P3 = s1<P3>(&GL); var r2: P3 = s2(GL); var r3: P3 = s3(GL); var r4: P3 = s4<P3>(&GO); var r5: P3 = s5(GL);
    var r6: P3 = s6<P3>(pa); var r7: P3 = s7<P3>(&GN); var r8: P3 = s8<P3>(&GL); var r9: P3 = s9<P3>(GB);
    return (r1.y == 8) + (r2.z == 9) + (r3.y == 8) + (r4.x == 7) + (r5.z == 9) + (r6.y == 30) + (r7.y == 8) + (r8.x == 7)
        + (r9.z == 9) + (sa<P3>(&GL) == &GL) + (sb(GL) == &GL) + (sc<P3>(pa) == pa + 1) + 30;
}
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
for e in 'var l: P3 = GL; return l;' 'var l: P3 = P3 { 1, 2, 3 }; return *(&l);' 'var l = GL; return l;' 'return *(&q);'; do
    refuse "SWAF kept at T = P3, a frame's: $e" "from a fn returning \*P3 - it lives in this frame and would dangle" "$SWAP"'fn g<T>(q: P3): *T { '"$e"' }
fn main(): i64 { var r = g<P3>(GL); return 0; }
syscall(60, main());
' one
done
# SWAO (6.8.0, met beside a36) — A NAME INSIDE A `var` THAT DECLARES IT AGAIN IS THE ONE AROUND IT, as the parser binds
# every initialiser (6.8.1, D3: a free call's too, `var l: P3 = mk2(l);` — own_initialiser_reads_outer.sh): the token
# scans stopped at the declaration being written, so `var l: P3 = l;` in an inner block, and `var o: P3 = o.s;`, were
# typed by themselves and l's first word went to the T = i64 instance. RED (the generic halves) with the walk as it was;
# SWAOK the same at T = P3 and a word's own redeclaration.
while IFS= read -r e; do swa "SWAO $e" "$e"; done <<'EOF'
var l: P3 = GL; if (c) { var l: P3 = l; return l; } return 0;
var l = GL; if (c) { var l = l; return l; } return 0;
var l: P3 = GL; if (c) { var l = l.dup(); return l; } return 0;
if (c) { var q: P3 = q; return q; } return 0;
if (c) { var p: P3 = p; return p; } return 0;
if (c) { var GL: P3 = GL; return GL; } return 0;
if (c) { var o: P3 = o.s; return o; } return 0;
EOF
accept "SWAOK kept: a word's own redeclaration, and T = P3's" "$SWAP"'fn k1<T>(x: T): T { var l = 5; if (x) { var l = l + 1; return l; } return 0; }
fn k2<T>(p: *P3): *T { if (p) { var p = p; return p; } return 0; }
fn k3<T>(x: T, c: i64): T { var l: P3 = GL; if (c) { var l: P3 = l; l.y = 30; return l; } return l; }
fn main(): i64 { var r: P3 = k3(GL, 1); return (k1(1) == 6) + (k2<i64>(&GL) == &GL) + r.y + (GL.y == 8) + 9; }
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWB (6.8.0, met beside a36) — NO FALSE STUB: a word the scan read as a struct. An operator's left operand that is a
# `*S` (`p + 1`, `n.p + 1`, `gp() + 1`) or a handle (`h + 1`) steps or adds to a word, but beside a `P3_add` the reader
# dispatched it (`_gs_op_sid` typed the operand by its receiver), so the generic had no scalar instance though the T = i64
# one is right (6.7.24 too); and `c + o.s`, `c * o.s`, `-o.s` — an integer operator's operand, word arithmetic (6.8.0's
# a18) — were read as the field they end in (`_gs_sfld_big`). SWBK1 / SWBK2 RED on 5d558852d (refused at the call).
accept "SWBK1 a pointer or a handle steps, P3_add there" "$SWAP"'fn k1<T>(p: *P3): T { return p + 1; }
fn k2<T>(n: *N): T { return n.p + 1; }
fn k3<T>(x: T): T { return gp() + 1; }
fn k4<T>(pp: **P3): T { return *pp + 1; }
fn k5<T>(x: T): T { var h: P3 = GH; return h + 1; }
fn k6<T>(x: T): T { return GH + 1; }
fn k7<T>(p: *P3): T { return p.me() + 1; }
fn main(): i64 {
    alloc_init(); GH = alloc(24);
    return (k1<i64>(&GL) == &GL + 24) + (k2<i64>(&GN) == &GL + 24) + (k3(1) == &GL + 24) + (k4<i64>(&GP) == &GL + 24)
        + (k5(1) == GH + 1) + (k6(1) == GH + 1) + (k7<i64>(&GL) == &GL + 24) + 35;
}
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
accept "SWBK2 a field after an integer operator is a word" "$SWAP"'fn k1<T>(o: *O, c: T): T { return c + o.s; }
fn k2<T>(c: T): T { return c * GO.s; }
fn k3<T>(o: *O): T { return -o.s; }
fn k4<T>(c: T, o: *O): *T { return c + o.s; }
fn main(): i64 { return (k1(&GO, 3) == 10) + (k2(2) == 14) + (k3<i64>(&GO) + 7 == 0) + (k4(3, &GO) == 10) + 38; }
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWV (6.8.0, met beside a36: the plain fn's reader had the gap too) — A GENERIC CALL'S STRUCT RESULT BY VALUE, AND A
# GENERIC METHOD'S, TYPED BY ITS TOKENS AS A PLAIN CALL'S (`_gen_call_vsid` in `_hl_pchain`, `_mch_mres` in
# `_hl_psteps`). `return gmk(1);` / `idv(GL)` / `o.gv(GL)` from a fn declared a scalar or a pointer (6.7.17's D111, the
# pointer return's call arm) — judged before the value's parse — and a struct-typed field after such a call
# (`gbox(GL).v`, `o.gb(GL).v`) in every word slot D106 / D111 judge took the first word in silence, where `mk()` and
# `mkb().v` are refused; `*o.gm(p)` of a `: *U` method was no struct value: `var l: P3 = *o.gm(p);` bound a handle to the
# first word (SIGSEGV). SWV rows RED on 5d558852d (they compiled), the generic halves with them; SWVA1 (139);
# tests/tcyr/crossos/generic_ptr_struct_source.tcyr runs the values on every host.
SWVP="$SWAP"'fn gmk<U>(u: U): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; }
fn idv<U>(u: U): U { return u; }
fn gbox<U>(u: U): Bx<U> { var r: Bx<U>; r.v = u; r.n = u; return r; }
impl O {
    fn gv<U>(self, u: U): U { return u; }
    fn gm<U>(self, u: *U): *U { return u; }
    fn gb<U>(self, u: U): Bx<U> { var r: Bx<U>; r.v = u; r.n = u; return r; }
    fn gz<U>(self): *U { return &GL; }
}
fn take(x: i64): i64 { return x; }
'
swv() {  # $1 the value: refused in a plain `: i64` / `: *i64` return and as a word, a stub through `: *T` (but a call's result)
    for ty in 'i64' '*i64'; do
        refuse "SWV return $1; [plain $ty]" "$SWAV" "$SWVP"'fn g('"$SWAA"'): '"$ty"' { return '"$1"'; }
fn main(): i64 { return 0; }
syscall(60, main());
' one
    done
    refuse "SWV var y = 1; y = $1;" "cannot assign 'y' from " "$SWVP"'fn g('"$SWAA"'): i64 { var y = 1; y = '"$1"'; return y; }
fn main(): i64 { return 0; }
syscall(60, main());
' one
    refuse "SWV take($1)" "$SWP" "$SWVP"'fn g('"$SWAA"'): i64 { return take('"$1"'); }
fn main(): i64 { return 0; }
syscall(60, main());
' one
    refuse "SWV if ($1)" "$SWU" "$SWVP"'fn g('"$SWAA"'): i64 { if ('"$1"') { return 1; } return 0; }
fn main(): i64 { return 0; }
syscall(60, main());
' one
    refuse "SWV return $1; [: T]" "$SWAG" "$SWVP"'fn g<T>('"$SWAA"'): T { return '"$1"'; }
fn main(): i64 { var r = g<i64>('"$SWAC"'); return 0; }
syscall(60, main());
' one
}
set -f
for e in 'gmk(1)' 'gmk<i64>(1)' 'idv(GL)' '(idv(GL))' 'idv<P3>(GL)' 'o.gv(GL)' 'o.gv<P3>(GL)' 'gbox(GL)' 'gbox(GL).v' \
    '(gbox(GL)).v' 'gbox<P3>(GL).v' 'o.gb(GL).v' 'o.gb<P3>(GL).v' 'idv(GO).s' '*o.gm(p)' '*(o.gm(p))' '*o.gm<P3>(p)' '*o.gz<P3>()'; do swv "$e"; done
for e in 'gbox(GL).v' 'o.gb<P3>(GL).v' '*o.gm(p)' '*(o.gm(p))' '*o.gm<P3>(p)'; do
    refuse "SWV return $e; [: *T]" "$SWAG" "$SWVP"'fn g<T>('"$SWAA"'): *T { return '"$e"'; }
fn main(): i64 { var r = g<i64>('"$SWAC"'); return 0; }
syscall(60, main());
' one
done
set +f
refuse "SWV return idv(GL); through : *T, at the definition" "$SWPR \*T - 'idv' returns the struct 'P3'" "$SWVP"'fn g<T>(x: T): *T { return idv(GL); }
fn main(): i64 { var r = g<i64>(1); return 0; }
syscall(60, main());
' one
accept "SWVA1 *o.gm(p) and gbox(GL).v into a struct copy" "$SWVP"'fn sum(v: P3): i64 { return v.x + v.y + v.z; }
fn main(): i64 {
    var z = 1; var a: P3 = *GO.gm(&GL); var b: P3 = *GO.gm<P3>(&GL); var c: P3; c = *GO.gm(&GL);
    var d: P3 = gbox(GL).v; var e: P3 = GO.gb(GL).v; var f: P3 = idv(GO).s;
    return (a.y == 8) + (b.z == 9) + (c.x == 7) + (d.y == 8) + (e.z == 9) + (f.x == 7) + (sum(*GO.gm(&GL)) == 24)
        + (sum(gbox(GL).v) == 24) + (gbox(GL).v.y == 8) + (gbox(5).v == 5) + (idv(6) == 6) + (*GO.gm(&z) == 1) + 30;
}
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWAX (6.8.0, the dstub review; a regression of a36, and older spellings of its class) — A TYPE-ARGUMENT LIST'S `,` ENDS
# NO EXPRESSION. The D1 reader ends an initialiser or a returned value at a `,` of its own depth (`_gs_expr_end`), so
# `var l: P3 = pick<P3, i64>(GL, 1); return l;` was read as `pick<P3` — a handle — and the T = i64 instance returned l's
# first word: a stub on 5d558852d (read by `_tok_init_sid`), exit 7 after a36 (SWAX1, the regression row). The same `,`
# left `return pick<P3, i64>(GL, 1);`, `return gbx2<P3, i64>(GL, 1).v;` and their copies unread through 6.7.24 (RED on
# 5d558852d too). `_gs_targs_end` steps a call's list, closed before its `(` (`_gs_top_op`'s rule).
SWXP="$SWAP"'fn pick<A, B>(a: A, b: B): A { return a; }
fn gbx2<U, V>(u: U, v: V): Bx<U> { var r: Bx<U>; r.v = u; r.n = u; return r; }
struct Pr<A, B> { a: A; b: B; }
impl P3 { fn pk2<A, B>(self, a: A, b: B): A { return a; } }
'
set -f   # the returns hold `*`
swa "SWAX1 var l: P3 = pick<P3, i64>(GL, 1); return l;" 'var l: P3 = pick<P3, i64>(GL, 1); return l;' 'T *T **T' "$SWXP"
while IFS= read -r e; do swa "SWAX $e" "$e" 'T *T **T' "$SWXP"; done <<'EOF'
var l: P3 = pick<P3, P3>(GL, GL); return l;
var l: P3 = pick<P3, f64>(GL, 1.0); return l;
var l: P3 = pick<P3, O>(GL, GO); return l;
var l: P3 = pick<P3, Bx<P3>>(GL, b); return l;
var l = pick<P3, i64>(GL, 1); return l;
var l: P3 = pick<P3, i64>(GL, 1) + GL; return l;
var l: P3 = pick<P3, i64>(GL, 1).dup(); return l;
var l: P3 = GL.pk2<P3, i64>(GL, 1); return l;
var l: P3 = pick<P3, i64>(GL, 1); return *(&l);
return gbx2<P3, i64>(GL, 1).v;
var l = Pr<P3, i64> { GL, 1 }; return l.a;
EOF
while IFS= read -r e; do swa "SWAX $e" "$e" T "$SWXP"; done <<'EOF'
return pick<P3, i64>(GL, 1);
return pick<P3, i64>(GL, 1).dup();
return pick<P3, i64>(GL, 1) + GL;
return (pick<P3, i64>(GL, 1));
EOF
set +f
refuse "SWAX var y: T = l; of a pick<P3, i64> copy" "$SWAG" "$SWXP"'fn g<T>(x: T): i64 { var l: P3 = pick<P3, i64>(GL, 1); var y: T = l; return 7; }
fn main(): i64 { return g(5); }
syscall(60, main());
' one
accept "SWAXK kept: a word through a two-type list, and T = P3's" "$SWXP"'fn k1<T>(x: T): T { var l = pick<i64, P3>(5, GL); return l; }
fn k2<T>(x: T): T { var c = 3; var y = c < 4; return y; }
fn k3<T>(x: T): T { var l: P3 = pick<P3, i64>(GL, 1); return l; }
fn k4<T>(x: T): T { var l = pick<P3, i64>(GL, 1); return l.y; }
fn main(): i64 { var r: P3 = k3(GL); return k1(1) + k2(1) + r.y + k4(1) + 20; }
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
# SWAQ (6.8.0, met by the dstub review; a regression of a36, and older spellings of the same value) — A CALL WITH A
# CLOSURE'S BODY AMONG ITS ARGUMENTS IS A CALL. The D1 reader's group scan stopped at the body's `;` (`_gs_grp_close`),
# and its walk back to a call's `(` at the body's braces (`_tok_open_back`), so `var l: P3 = mk1(fncall0(|| { return 1;
# })); return l;` — a stub on 5d558852d (`_tok_init_sid` read the call by its name) — handed l's first word to the T =
# i64 instance after a36 (regression rows, green on 5d558852d: SWAQ1 and the untyped, `callptr` and `+ GL` copies), and
# `return mk1(fncall0(|| { .. }));`, its `.dup()`, `.. + GL`, `GL.ap(|a| { .. })` and `*(&l)` of the copy did through
# 6.7.24 (RED on 5d558852d too). A literal argument (refused by the parse) is no closure: SWAQK2 keeps its refusal.
SWQP="$SWXP"'fn mk1(a: i64): P3 { var r: P3 = P3 { a, 2, 3 }; return r; }
fn mk2(a: P3): P3 { return a; }
fn w1(a: i64): i64 { return a; }
impl P3 { fn ap(self, f: i64): P3 { var r: P3 = P3 { self.x + 1, self.y, self.z }; return r; } }
'
set -f   # the returns hold `*`
swa "SWAQ1 var l: P3 = mk1(fncall0(|| { return 1; })); return l;" 'var l: P3 = mk1(fncall0(|| { return 1; })); return l;' 'T *T **T' "$SWQP"
while IFS= read -r e; do swa "SWAQ $e" "$e" 'T *T **T' "$SWQP"; done <<'EOF'
var l = mk1(fncall0(|| { var z = 1; return z; })); return l;
var l: P3 = mk1(callptr(|a| { if (a) { return 1; } return 2; }, 1)); return l;
var l: P3 = GL.ap(|a| { if (a) { return 1; } return 2; }); return l;
var l: P3 = mk1(fncall0(|| { return 1; })).dup(); return l;
var l: P3 = mk1(fncall0(|| { return 1; })) + GL; return l;
var l: P3 = mk1(fncall0(|| { return 1; })); return *(&l);
EOF
while IFS= read -r e; do swa "SWAQ $e" "$e" T "$SWQP"; done <<'EOF'
return mk1(fncall0(|| { return 1; }));
return mk1(fncall0(|| { var z = 1; return z; })).dup();
return mk1(fncall0(|| { return 1; })) + GL;
return GL + mk1(fncall0(|| { return 1; }));
return GL.dup().ap(|| { return 1; });
EOF
set +f
accept "SWAQK kept: a closure argument's word, and T = P3's" "$SWQP"'fn k1<T>(x: T): T { return w1(fncall0(|| { var z = 2; return z; })); }
fn k2<T>(x: T): T { var l = w1(fncall0(|| { return 3; })); return l; }
fn k3<T>(x: T): T { var l: P3 = mk1(fncall0(|| { return 5; })); return l; }
fn k4<T>(x: T): T { return GL.ap(|| { return 1; }).y; }
fn main(): i64 { var r: P3 = k3(GL); return k1(1) + k2(1) + r.x + k4(1) + 24; }
syscall(60, main());
' 42 'fn main(): i64 { return 42; }
syscall(60, main());
'
refuse "SWAQK2 kept: a literal argument is the parse's refusal" "6:31: a struct literal is an initializer" "$SWAH"'fn mk2(a: P3): P3 { return a; }
impl P3 { fn dup(self): P3 { var r: P3 = P3 { self.x, self.y, self.z }; return r; } }
fn g<T>(x: T): T { return mk2(P3 { 1, 2, 3 }).dup(); }
fn main(): i64 { var r = g<i64>(5); return 0; }
syscall(60, main());
' one
# SWAR (6.8.0, the dstub review) — THE D1 READER KEEPS ONLY A DECLARATION'S OWN ANSWER. `_gs_sval_sid` kept the walk's
# answer per declaration (`_gsv`), also when it was 0 for that use alone: a use under a rebinding of the name (a for-in
# variable, a closure's parameter) or inside its declaration's own initialiser (a closure's body there). A use outside
# it, read later, took that 0 for "none inline", so `var l: P3 = GL; for l in 0..3 { if (c) { return l; } } return l;`
# had a T = i64 instance returning l's first word (exit 7; the plain fn refuses it). RED on 8a230ae23 (each generic
# half); the order reversed was a stub already. SWAK1's k9 keeps the rebound use a word.
set -f   # the returns hold `*`
swa "SWAR1 a for-in l first" 'var l: P3 = GL; for l in 0..3 { if (c) { return l; } } return l;' 'T *T **T' "$SWQP"
swa "SWAR2 a closure's l first" 'var l: P3 = GL; var f = |l| { return l; }; return l;' 'T *T **T' "$SWQP"
# (6.8.1, D3: a use inside its own initialiser reads the outer name, so these two have one, a word)
swa "SWAR3 a use in its own initialiser first" 'var l = 2; if (c) { var l: P3 = mk1(fncall0(|| { var z = 1; return l; })); return l; } return 0;' 'T *T **T' "$SWQP"
while IFS= read -r e; do swa "SWAR $e" "$e" 'T *T **T' "$SWQP"; done <<'EOF'
var l: P3 = GL; for l in 0..3 { if (c) { return l; } } var m: P3 = l; return m;
var l: P3 = GL; for l in 0..3 { if (c) { return l; } } return *(&l);
var l: P3 = GL; var f = |l| { return l; }; return *(&l);
var l: P3 = GL; var f = |l| { return l; }; var m = l; return m;
var l = 2; if (c) { var l = mk1(fncall0(|| { var z = 1; return l; })); return l; } return 0;
EOF
set +f
# SW21 - SW24 (6.7.23, met beside the inline enum) - AT TOP LEVEL. `syscall(60, mr());` with mr over 16 B said its frame
# refusal and D111's, two errors at one place (`_sop_rchk`). `var e: Q = (mq());` of 9-16 B COMPILED, in both zones, and
# read `e.b` through the first word (SIGSEGV): `_refuse_toplevel_pair_init` did not look inside the parentheses; after the
# first statement the unwrapped one was reported at its `=`. `mq() + 1` with no `Q_add` named "the left operand of
# 'struct'", the program's first word. RED on 2ce25fe83: each of the four.
SWT='struct R { a: i64; b: i64; c: i64; }
struct Q { a: i64; b: i64; }
fn mr(): R { var r = R { 1, 2, 3 }; return r; }
fn mq(): Q { var q = Q { 1, 2 }; return q; }
'
refuse_at "SW21 syscall(60, mr()): the call's one refusal" "5:13: 'mr' $MT — call it inside a fn" "$SWT"'syscall(60, mr());
'
refuse_at "SW22 (mq()) into a global, both zones" "5:12: 'mq' $MT — call it inside a fn|8:13: 'mq' $MT — call it inside a fn" "$SWT"'var e: Q = (mq());
var k = 0;
k = 1;
var h: Q = ((mq()));
syscall(60, e.b + h.b);
'
refuse_at "SW23 ... unwrapped, at the call" "7:12: 'mq' $MT — call it inside a fn" "$SWT"'var k = 0;
k = 1;
var e: Q = mq();
'
refuse "SW24 mq() + 1, no fn defines the operator" "5:16: the left operand of the operator is passed by address (a struct over 8 bytes)" "$SWT"'var t = mq() + 1;
'
accept "SWK1 an untyped parameter and fncall1 take the word" "$WQ"'fn g(): i64 { var q = Q { 333, 444 }; return tu(q) - 333 + fncall1(&tu, q) - 333 + tu(mkp()) - 330; }'"$FTE" 3 'syscall(60, 3);'
accept "SWK2 an operand after an integer one, a unary - / !" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; var s = 1 + q; var n = -q; var z = !q; return s * 10 + n + 3 + z; }'"$FTE" 40 'syscall(60, 40);'
accept "SWK3 8 B, a handle, a field of the value keep their word" "$WQ"'fn g(): i64 { var s = S8 { 5 }; var h: Q = alloc(16); h.a = 1; var q = Q { 3, 4 }; var b: i64[8]; b[s] = 1; if (s) { if (h) { return take(s) + take(q.a) + b[5] + (h != 0); } } return 0; }'"$FTE" 10 'syscall(60, 10);'
accept "SWK4 q + r dispatches, a fn with no declared return forwards its pair" "$WQ"'fn fw() { return mkp(); }
fn g(): i64 { var q = Q { 3, 4 }; var r = q + q; var a, b = fw(); return r.b - 400 + b - 444 + a - 333; }'"$FTE" 44 'syscall(60, 44);'

# SWG (6.7.21, met in issues/archived/2026-11-08-small-struct-result-payload-read-as-address.md) — THE SAME SLOTS IN A GENERIC'S
# INSTANCE. A name typed by a type parameter the instance binds to a struct over 8 B (`x: T`, `var y: T = x;` at T = Q
# or Q3) is that struct, as the non-generic fn's `x: Q` is: `_ssv_scal` read T's "bound" code (`_tn_resolve_at`, class
# 4) as a scalar annotation and stood the refusal down, and `_ssc_ret` skipped the return of EVERY generic fn, not only
# a `: T` one — so each SWG row compiled and used x's first word (exit 3, the row's `q.a`). At T = S8 (8 B) or i64, a
# field of x, a `*T` and a `: T` return keep their meaning (SWGK1-SWGK3). SWGX SWG1 on aarch64 / cx / PE.
# (a scratch copy of the tree with the one change, its 2-stage cycc, this gate run from it with CYCC=:)
#   M-SWG1 CYCC= the tree before it (59adf8f8d)          -> RED 12: SWG1-SWG11, SWGX SWG1 [pe] (aarch64 / cx build from
#                                                         the tree)
#   M-SWG2 `_ssv_scal` without its type-parameter line   -> RED 13: SWG1-SWG7 SWG9-SWG11, SWGX SWG1 x3
#   M-SWG3 `_ssc_rtp` answering 1 in every generic       -> RED 2: SWG7 SWG8
WG="$WQ"'fn gt<T>(x: T): i64 { return take(x); }
fn gi<T>(x: T): T { return x; }
'
refuse "SWG1 take(x), x: T at T = Q" "$SWP - 'x' is the struct 'Q', passed to parameter 'x' of 'take'" "$WG"'fn g(): i64 { var q = Q { 3, 4 }; return gt(q); }'"$FTE" one
refuse "SWG2 take(x) at an explicit T = Q3" "$SWP - 'x' is the struct 'Q3', passed to parameter 'x' of 'take'" "$WG"'fn g(): i64 { var q: Q3; q.a = 3; return gt<Q3>(q); }'"$FTE" one
refuse "SWG3 var y: T = x; take(y)" "$SWP - 'y' is the struct 'Q', passed to parameter 'x' of 'take'" "$WG"'fn gy<T>(x: T): i64 { var y: T = x; return take(y); }
fn g(): i64 { var q = Q { 3, 4 }; return gy(q); }'"$FTE" one
refuse "SWG4 z = x; z: i64" "cannot assign 'z: i64' from 'x', $SVW - declare 'z: Q' or bind a field" "$WG"'fn ga<T>(x: T): i64 { var z: i64 = 0; z = x; return z; }
fn g(): i64 { var q = Q { 3, 4 }; return ga(q); }'"$FTE" one
refuse "SWG5 var z: i64 = x;" "cannot initialise 'z: i64' from 'x', $SVW" "$WG"'fn gd<T>(x: T): i64 { var z: i64 = x; return z; }
fn g(): i64 { var q = Q { 3, 4 }; return gd(q); }'"$FTE" one
refuse "SWG6 if (x)" "$SWU - 'x' is the struct 'Q'" "$WG"'fn gc<T>(x: T): i64 { if (x) { return 3; } return 0; }
fn g(): i64 { var q = Q { 3, 4 }; return gc(q); }'"$FTE" one
refuse "SWG7 return x; from a generic : i64" "$SWR - 'x' is the struct 'Q'" "$WG"'fn gr<T>(x: T): i64 { return x; }
fn g(): i64 { var q = Q { 3, 4 }; return gr(q); }'"$FTE" one
refuse "SWG8 return mkp(); from a generic : i64" "$SWR - 'mkp' returns the struct 'Q'" "$WG"'fn gm<T>(x: T): i64 { return mkp(); }
fn g(): i64 { return gm(5); }'"$FTE" one
refuse "SWG9 x == y, both T" "$SWU - 'x' is the struct 'Q'" "$WG"'fn ge<T>(x: T, y: T): i64 { if (x == y) { return 3; } return 0; }
fn g(): i64 { var q = Q { 3, 4 }; return ge(q, q); }'"$FTE" one
refuse "SWG10 syscall(60, x)" "$SWP - 'x' is the struct 'Q', passed to 'syscall'" "$WG"'fn gs<T>(x: T): i64 { return syscall(60, x); }
fn g(): i64 { var q = Q { 3, 4 }; return gs(q); }'"$FTE" one
refuse "SWG11 b[0] = x; an element" "cannot assign 'b\[0\]: i64' from 'x', $SVW" "$WG"'fn gb<T>(x: T): i64 { var b: i64[2]; b[0] = x; return b[0]; }
fn g(): i64 { var q = Q { 3, 4 }; return gb(q); }'"$FTE" one
accept "SWGK1 at T = S8 and i64 the word" "$WG"'fn g(): i64 { var s = S8 { 5 }; return gt(s) + gt(2); }'"$FTE" 7 'syscall(60, 7);'
accept "SWGK2 a : T return at T = Q copies" "$WG"'fn g(): i64 { var q = Q { 3, 4 }; var r: Q = gi(q); return r.a * 10 + r.b; }'"$FTE" 34 'syscall(60, 34);'
accept "SWGK3 a field of x, a *T keep their word" "$WG"'fn gf<T>(x: T): i64 { return take(x.a); }
fn gp<T>(p: *T): i64 { if (take(p) != 0) { return 1; } return 0; }
fn g(): i64 { var q = Q { 3, 4 }; return gf(q) * 10 + gp(&q); }'"$FTE" 31 'syscall(60, 31);'

echo "=== 6.8.6 (D3): a struct behind a call whose type argument is a type parameter or a generic struct ==="
# SWT (6.8.6, issues/archived/2026-12-27-a-struct-over-8-bytes-is-its-first-word-behind-two-generic-calls.md; the user's D3,
# 2026-12-28: "refuse both, as their neighbours are") - AN EXPLICIT TYPE ARGUMENT IS READ AS THE CALL READS IT.
# `_gen_ret_bound` looked the list's name up among the structs, so `return idv<T>(x);` in `fn g<T>(x: T): i64` asked for
# a struct named `T`, and `idv<Bx<TT>>(..)` has no one name: both were "no struct" and gave the first word (SWT1 the
# filed repro, 7). Every SWT row compiled before it; SWTK5 (three refused, the generic one too) and SWTK6 (3) are right
# programs it refused or misread. SWTK1-SWTK4 are what stays. SWTL: a list with an error of its own says that one error
# (this judge runs before the list's parse: it named the struct alone, or both). On every compiler: cross_rows.
XT0='struct TT { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn g<T>(x: T): i64 { return idv<T>(x); }
fn m(): i64 { var t = TT { 7, 8 }; return g(t); }
syscall(60, m());
'
XTP='struct TT { a: i64; b: i64; }
struct T1 { a: i64; }
struct Bx<T> { v: T; n: i64; }
fn idv<U>(x: U): U { return x; }
fn two<A, B>(a: A, b: B): B { return b; }
fn bx<U>(x: U): Bx<U> { var r: Bx<U>; r.v = x; r.n = 5; return r; }
fn w(n: i64): i64 { return n; }
impl TT { fn gm<U>(self, u: U): U { return u; } }
'
XTE='
syscall(60, m());
'
swt_g() {  # $1 label  $2 g's declared return  $3 its body, x: T  $4 the message: refused once, at T = TT
    refuse "$1" "$4" "$XTP"'fn g<T>(x: T): '"$2"' { '"$3"' }
fn m(): i64 { var t = TT { 7, 8 }; return g(t); }'"$XTE" one
}
swt_p() {  # $1 label  $2 the body of a plain fn, x a TT  $3 the message: refused once
    refuse "$1" "$3" "$XTP"'fn m(): i64 { var x = TT { 7, 8 }; '"$2"' }'"$XTE" one
}
refuse_at "SWT1 the filed repro verbatim" "3:29: a struct value cannot be returned as i64 - 'idv' returns the struct 'TT'" "$XT0"
swt_g "SWT1b return (idv<T>(idv<T>(x)));" i64 'return (idv<T>(idv<T>(x)));' "$SWR - 'idv' returns the struct 'TT'"
swt_g "SWT2 return two<i64, T>(1, x);" i64 'return two<i64, T>(1, x);' "$SWR - 'two' returns the struct 'TT'"
swt_g "SWT2b return two<T, T>(x, x);" i64 'return two<T, T>(x, x);' "$SWR - 'two' returns the struct 'TT'"
swt_g "SWT3 return idv<Bx<T>>(bx<T>(x));" i64 'return idv<Bx<T>>(bx<T>(x));' "$SWR - 'idv' returns the struct 'Bx"
swt_g "SWT3b two<T, Bx<Bx<T>>>" i64 'return two<T, Bx<Bx<T>>>(x, bx<Bx<T>>(bx<T>(x)));' "$SWR - 'two' returns the struct 'Bx"
swt_p "SWT4 plain: return idv<Bx<TT>>(bx<TT>(x));" 'return idv<Bx<TT>>(bx<TT>(x));' "$SWR - 'idv' returns the struct 'Bx<TT>'"
swt_p "SWT4b plain: return idv<Bx<TT>>(..).v;" 'return idv<Bx<TT>>(bx<TT>(x)).v;' "$SWR - 'idv<Bx<TT>>(bx<TT>(x))\.v' is the struct 'TT'"
swt_p "SWT5 plain: var y: i64 = idv<Bx<TT>>(..).v;" 'var y: i64 = idv<Bx<TT>>(bx<TT>(x)).v; return y;' "cannot initialise 'y: i64' from 'idv<Bx<TT>>(bx<TT>(x))\.v', which is the struct 'TT'"
swt_p "SWT5b plain: y = idv<Bx<TT>>(..).v;" 'var y = 0; y = idv<Bx<TT>>(bx<TT>(x)).v; return y;' "cannot assign 'y' from 'idv<Bx<TT>>(bx<TT>(x))\.v', which is the struct 'TT'"
swt_p "SWT6 plain: w(idv<Bx<TT>>(..).v)" 'return w(idv<Bx<TT>>(bx<TT>(x)).v);' "$SWP - 'idv<Bx<TT>>(bx<TT>(x))\.v' is the struct 'TT', passed to parameter 'n' of 'w'"
swt_p "SWT6b plain: if (idv<Bx<TT>>(..).v)" 'if (idv<Bx<TT>>(bx<TT>(x)).v) { return 7; } return 0;' "$SWU - 'idv<Bx<TT>>(bx<TT>(x))\.v' is the struct 'TT'"
swt_g "SWT7 from a fn returning *TT" '*TT' 'return idv<T>(x);' "a struct value cannot be returned as \*TT - 'idv' returns the struct 'TT'"
swt_g "SWT7b from a fn returning f64" f64 'return idv<T>(x);' "a struct value cannot be returned as f64 - 'idv' returns the struct 'TT'"
refuse "SWT8 a generic method" "$SWR - 'idv' returns the struct 'TT'" "$XTP"'impl T1 { fn gi<U>(self, u: U): i64 { return idv<U>(u); } }
fn m(): i64 { var t = TT { 7, 8 }; var o = T1 { 1 }; return o.gi(t); }'"$XTE" one
refuse "SWT8b an #inline generic, called above" "$SWR - 'idv' returns the struct 'TT'" "$XTP"'fn m(): i64 { var t = TT { 7, 8 }; return g(t); }
#inline
fn g<T>(x: T): i64 { if (x.a) { return idv<T>(x); } return 0; }'"$XTE" one
# SWT9: a method called with its type argument is named as the source spells it; the last name before the `(` was its
# argument's ('x').
swt_p "SWT9 return x.gm<TT>(x); names the method" 'return x.gm<TT>(x);' "$SWR - 'TT\.gm' returns the struct 'TT'"
swt_p "SWT9b ... after a chain, in parentheses" 'return (idv(x).gm<Bx<TT>>(bx(x)));' "$SWR - 'TT\.gm' returns the struct 'Bx<TT>'"
swt_g "SWT9c ... in a generic" i64 'var t = TT { 1, 2 }; return t.gm<T>(x);' "$SWR - 'TT\.gm' returns the struct 'TT'"
swt_p "SWTL1 return idv<TT,>(x);" 'return idv<TT,>(x);' "a type argument is a type name, got '>'"
swt_p "SWTL2 return idv<TT, TT>(x);" 'return idv<TT, TT>(x);' "'idv' takes 1 type argument, 2 given"
swt_g "SWTL3 return idv<T, T>(x); in a generic" i64 'return idv<T, T>(x);' "'idv' takes 1 type argument, 2 given"
swt_g "SWTL4 return idv<T,>(x); in a generic" i64 'return idv<T,>(x);' "a type argument is a type name, got '>'"
swt_p "SWTL5 return idv<Bx<TT, TT>>(..);" 'return idv<Bx<TT, TT>>(bx<TT>(x));' "'Bx' takes 1 type argument, 2 given"
swt_p "SWTL6 return x.gm<TT, TT>(x);" 'return x.gm<TT, TT>(x);' "'TT\.gm' takes 1 type argument, 2 given"
swt_p "SWTL7 kept: a comparison in the arguments is no list" 'return two(x.a < x.b, x);' "$SWR - 'two' returns the struct 'TT'"
accept "SWTK1 kept: T = i64, i8 and a struct of 8 B" "$XTP"'fn g<T>(x: T): i64 { return idv<T>(x); }
fn m(): i64 { var t = T1 { 7 }; var c: i8 = 3; return g(t) * 10 + g(7) + g<i8>(c); }'"$XTE" 80 'syscall(60, 80);'
accept "SWTK2 kept: return two<T, i64>(x, 3);" "$XTP"'fn g<T>(x: T): i64 { return two<T, i64>(x, 3); }
fn m(): i64 { var t = TT { 7, 8 }; return g(t); }'"$XTE" 3 'syscall(60, 3);'
accept "SWTK3 kept: a field, return idv<T>(x).b;" "$XTP"'fn g<T>(x: T): i64 { return idv<T>(x).b; }
fn m(): i64 { var t = TT { 7, 8 }; return g(t) * 10 + idv<Bx<TT>>(bx<TT>(t)).n; }'"$XTE" 85 'syscall(60, 85);'
accept "SWTK4 kept: a : T return copies" "$XTP"'fn g<T>(x: T): T { return idv<T>(x); }
fn m(): i64 { var t = TT { 7, 8 }; var r: TT = g(t); return r.a * 10 + r.b; }'"$XTE" 78 'syscall(60, 78);'
accept "SWTK5 return idv<Bx<TT>>(..).v; from a fn returning TT" "$XTP"'fn h(b: TT): TT { return idv<Bx<TT>>(bx<TT>(b)).v; }
fn m(): i64 { var t = TT { 7, 8 }; var r: TT = h(t); return r.a * 10 + r.b; }'"$XTE" 78 'syscall(60, 78);'
accept "SWTK5b ... of 24 B" "$XTP"'fn h(b: Q3): Q3 { return idv<Bx<Q3>>(bx<Q3>(b)).v; }
struct Q3 { a: i64; b: i64; c: i64; }
fn m(): i64 { var t = Q3 { 1, 2, 3 }; var r: Q3 = h(t); return r.a * 100 + r.b * 10 + r.c; }'"$XTE" 123 'syscall(60, 123);'
accept "SWTK5c ... of 40 B" "$XTP"'fn h(b: Q5): Q5 { return idv<Bx<Q5>>(bx<Q5>(b)).v; }
struct Q5 { a: i64; b: i64; c: i64; d: i64; e: i64; }
fn m(): i64 { var t = Q5 { 1, 2, 3, 4, 5 }; var r: Q5 = h(t); return r.a * 100 + r.b * 10 + r.d + r.e; }'"$XTE" 129 'syscall(60, 129);'
accept "SWTK5d ... from a : T generic" "$XTP"'fn h<T>(b: T): T { return idv<Bx<T>>(bx<T>(b)).v; }
fn m(): i64 { var t = TT { 7, 8 }; var r: TT = h(t); return r.a * 10 + r.b + h(5); }'"$XTE" 83 'syscall(60, 83);'
accept "SWTK6 a Str field of idv<Bx<Str>>(h): strlen and an overload" 'include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
'"$XTP"'fn sh(x): i64 { return 1; }
fn sh_str(x: Str): i64 { return x.len(); }
fn m(): i64 {
    alloc_init();
    var h: Bx<Str>; h.v = str_from("abcd"); h.n = 1;
    return strlen(idv<Bx<Str>>(h).v) * 10 + sh(idv<Bx<Str>>(h).v);
}'"$XTE" 44 'syscall(60, 44);'
# SWTS (6.8.6, the same cause in the D1 stub scan, met beside SWT) - A GENERIC THAT RETURNS OR STORES A T, CALLED AT AN
# i64, HAS NO SUCH INSTANCE WHEN THE VALUE IS A STRUCT (6.7.16's D1). The scan that says so read a list's plain names
# alone too: `return idv<Bx<TT>>(b);` and `return two<T, TT>(x, t);` in a `: T` generic gave h(5) the first word, and a
# name declared `b: Bx<TT>` was the base `Bx` when a call was given it (`return idv(b).v;`), as was the struct a `: *U`
# call points to (`idp(&b).v`). Of 1,526 values and slots compared with a plain fn's, 489 compiled where the plain fn is
# refused; none does now. Each SWTS row compiled before; SWTSK runs what must not be taken for one.
XTS="$XTP"'struct One<T> { v: T; }
fn idp<U>(x: *U): *U { return x; }
fn gpb<U>(x: *Bx<U>): *Bx<U> { return x; }
fn mk(): TT { var r = TT { 7, 8 }; return r; }
impl TT { fn gmp<U>(self, u: *U): *U { return u; } }
'
XTG="generic 'h' has no i64 (or other scalar) instance: it uses its type parameter as a struct"
swts() {  # $1 label  $2 h's body, x: T, t a TT, b a Bx<TT>, c a Bx<T>, o a One<TT>, q a One<Bx<T>>
    refuse "$1" "$XTG" "$XTS"'fn h<T>(x: T, t: TT, b: Bx<TT>, c: Bx<T>, o: One<TT>, q: One<Bx<T>>, p: *T): T { '"$2"' }
fn m(): i64 {
    var t = mk(); var b = bx(t); var c = bx(3); var o: One<TT>; o.v = t; var q: One<Bx<i64>>; q.v = c; var z = 9;
    return h(5, t, b, c, o, q, &z);
}'"$XTE" one
}
swts "SWTS1 return idv<Bx<TT>>(b);" 'return idv<Bx<TT>>(b);'
swts "SWTS2 return two<T, TT>(x, t);" 'return two<T, TT>(x, t);'
swts "SWTS3 return bx<T>(x);" 'return bx<T>(x);'
swts "SWTS4 return *idp<Bx<T>>(&c);" 'return *idp<Bx<T>>(&c);'
swts "SWTS5 return idv(b).v;" 'return idv(b).v;'
swts "SWTS6 return idp(&b).v;" 'return idp(&b).v;'
swts "SWTS7 return gpb(&b).v;" 'return gpb(&b).v;'
swts "SWTS8 return t.gmp(&b).v;" 'return t.gmp(&b).v;'
swts "SWTS9 return idv(o);" 'return idv(o);'
swts "SWTS10 return q; a One<Bx<T>>" 'return q;'
swts "SWTS11 return two<Bx<TT>, TT>(b, t);" 'return two<Bx<TT>, TT>(b, t);'
swts "SWTS12 var y: T = idv<Bx<T>>(c);" 'var y: T = idv<Bx<T>>(c); return y;'
swts "SWTS13 x = t.gm<Bx<TT>>(b);" 'x = t.gm<Bx<TT>>(b); return x;'
swts "SWTS14 *p = idv<Bx<TT>>(b);" '*p = idv<Bx<TT>>(b); return x;'
accept "SWTSK1 kept: a word behind each, at an i64" "$XTS"'fn k1<T>(x: T, t: TT): T { return two<TT, T>(t, x); }
fn k2<T>(x: T, c: Bx<T>): T { return idv<Bx<T>>(c).v; }
fn k3<T>(x: T, c: Bx<T>): T { return idp<Bx<T>>(&c).v; }
fn k4<T>(x: T, o: One<T>): T { return idv<One<T>>(o); }
fn k5<T>(x: T, t: TT): T { return two<T, TT>(x, t).b; }
fn k6<T>(x: T, c: Bx<T>): T { return gpb<T>(&c).n; }
fn m(): i64 { var t = mk(); var c = bx(3); var o: One<i64>; o.v = 2; return k1(5, t) + k2(5, c) + k3(5, c) + k4(5, o) + k5(5, t) + k6(5, c); }'"$XTE" 26 'syscall(60, 26);'
accept "SWTSK2 kept: at a TT each copies" "$XTS"'fn k1<T>(x: T, b: Bx<T>): T { return idv<Bx<T>>(b).v; }
fn k2<T>(x: T, b: Bx<T>): T { return idp(&b).v; }
fn k3<T>(x: T, t: TT): T { return two<T, TT>(x, t); }
fn k4<T>(x: T, b: Bx<T>): T { return *idp<T>(&x); }
fn m(): i64 {
    var t = mk(); var b = bx(t);
    var r1: TT = k1(t, b); var r2: TT = k2(t, b); var r3: TT = k3(t, t); var r4: TT = k4(t, b);
    return r1.b + r2.b + r3.b + r4.b;
}'"$XTE" 32 'syscall(60, 32);'
accept "SWTSK3 kept: a type parameter named as a struct is" 'struct T { a: i64; b: i64; }
fn idv<U>(x: U): U { return x; }
fn h<T>(x: T): T { return idv<T>(x); }
fn m(): i64 { return h(7); }'"$XTE" 7 'syscall(60, 7);'

# SWTF (6.8.6, the check of the merged tree) - A FIELD THAT IS A STRUCT AT EVERY T TAKES ONE: `struct Ft<T, U> { u: U; v: T; .. }`
# with U a TT, a `f: TT`, a `b: Bx<T>` and a `p: *Bx<T>`. The scan counted a struct in any field and any element of a literal over T, so
# f(5) had "no i64 instance". 6.8.5 said it for `r.u = t;`, not for `two<T, TT>(x, t)`, whose list it did not read. Of 1,200 fields,
# values and stores compared with a plain fn's, 146 right ones were refused at an i64; none is now, and no wrong one is taken.
XTF="$XTS"'struct Ft<T, U> { u: U; v: T; f: TT; b: Bx<T>; p: *Bx<T>; }
'
accept "SWTF1 a field store: a U that is a TT, a TT, a Bx<T>, through a *Bx<T>" "$XTF"'fn k<T>(x: T, t: TT, c: Bx<T>): i64 {
    var r: Ft<T, TT>; var z = c; r.p = &z; r.u = two<T, TT>(x, t); r.f = t; r.b = bx<T>(x); r.b.n = 3; c.n = 9; r.p = c;
    return r.u.b + r.f.a + r.b.n + z.n;
}
fn m(): i64 { var t = mk(); return k(5, t, bx(5)) + k(t, t, bx(t)); }'"$XTE" 54 'syscall(60, 54);'
accept "SWTF2 the elements of a literal, by their place" "$XTF"'fn k<T>(x: T, t: TT, c: Bx<T>): i64 {
    var r: Ft<T, TT> = Ft<T, TT> { two<T, TT>(x, t), x, mk(), idv<Bx<T>>(c), 0 };
    return r.u.b + r.f.a + r.b.n;
}
fn m(): i64 { var t = mk(); return k(5, t, bx(5)) + k(t, t, bx(t)); }'"$XTE" 40 'syscall(60, 40);'
accept "SWTF7 an element by its name, a Bx<T> into a *Bx<T>" "$XTF"'struct Np<T> { k: i64; p: *Bx<T>; }
fn k<T>(x: T, c: Bx<T>): i64 { var r: Np<T> = Np<T> { k: 1, p: c }; return r.k + r.p.n; }
fn m(): i64 { var t = mk(); return k(5, bx(5)) + k(t, bx(t)); }'"$XTE" 12 'syscall(60, 12);'
swtf() {  # $1 label  $2 a body, x: T, t a TT: still no i64 instance
    refuse "$1" "$XTG" "$XTF"'fn h<T>(x: T, t: TT): T { '"$2"' return x; }
fn m(): i64 { return h(5, mk()); }'"$XTE" one
}
swtf "SWTF3 T's own field: r.v = t;" 'var r: Ft<T, TT>; r.v = t;'
swtf "SWTF4 T's own element" 'var c: Bx<T>; var r: Ft<T, TT> = Ft<T, TT> { t, t, t, c, 0 };'
swtf "SWTF5 ... by its name" 'var r: Bx<T> = Bx<T> { n: 3, v: t };'
refuse "SWTF6 ... behind two that are a struct's leaves" "cannot assign 'v: i64' from 't', which is the struct 'TT'" "$XTF"'fn h<T>(x: T, t: TT): T { var c: Bx<T>; var r: Ft<T, TT> = Ft<T, TT> { 1, 2, t, t, c, 0 }; return x; }
fn m(): i64 { return h(5, mk()); }'"$XTE" one
# SWTG (6.8.6, the review of the rows above) - AN ELEMENT MAY FILL A T FURTHER DOWN. `Bx<Bx<T>> { mk(), 8, 5 }` is right at T = TT, and
# so are `Ft<T, TT> { 1, 2, t, .. }` and `Bx<T> { 7, 8, 5 }`. The base judges what an i64 makes of them, and what it holds is said where
# the base is used. The first cut of SWTF refused the first where it is written; 6.8.5 refused the last, and `>>> {` at a struct.
XTH="$XTF"'struct Vs<T> { s: TT; v: T; n: i64; }
fn m9(): i64 { return 9; }
'
accept "SWTG1 a struct that fills the T of a nested Bx<T>, by its place" "$XTH"'fn k<T>(x: T, t: TT): i64 {
    var r = Bx<Bx<T>> { mk(), 8, 5 }; var s = Bx<Bx<T>> { t, 8, r.n }; var u: Ft<T, TT> = Ft<T, TT> { t, x, t, mk(), 4, 0 };
    var w = Bx<Bx<Bx<T>>> { mk(), 7, 8, 5 }; var z = Bx<Bx<Bx<T>>> { bx(t), 6, 3 };
    return s.n + s.v.n + u.b.n + w.v.v.n + z.v.v.n + z.n;
}
fn m(): i64 { var t = mk(); return k(t, t); }'"$XTE" 32 'syscall(60, 32);'
refuse "SWTG2 ... at an i64" "$XTG" "$XTH"'fn h<T>(x: T, t: TT): i64 { var r = Bx<Bx<T>> { t, 8, 5 }; return r.n; }
fn m(): i64 { return h(5, mk()); }'"$XTE" one
refuse "SWTG2b ... a list that ends in >>>" "$XTG" "$XTH"'fn h<T>(x: T, t: TT): i64 { var r = Bx<Bx<Bx<T>>> { t, 7, 8, 5 }; return r.n; }
fn m(): i64 { return h(5, mk()); }'"$XTE" one
accept "SWTG3 right at an i64: a struct behind elements that are a struct's leaves" "$XTH"'fn k<T>(x: T, t: TT, c: Bx<T>): i64 {
    var r: Ft<T, TT> = Ft<T, TT> { 1, 2, x, t, c, 0 }; var s = Bx<Vs<Bx<T>>> { t, c, 4, 5 }; return r.u.b + r.f.b + s.v.n + s.n;
}
fn m(): i64 { var t = mk(); return k(5, t, bx(5)) + k(t, t, bx(t)); }'"$XTE" 38 'syscall(60, 38);'
accept "SWTG4 what is no element of a TT at an i64: a T into a TT, then the T" "$XTH"'fn k<T>(x: T, t: TT): i64 { var r = Vs<T> { x, t, 5 }; return r.s.b + r.v.b + r.n; }
fn m(): i64 { var t = mk(); return k(t, t); }'"$XTE" 21 'syscall(60, 21);'
accept "SWTG4b ... a TT into a Bx<T>, behind elements that are a struct's leaves" "$XTH"'fn k<T>(x: T, t: TT): i64 { var r = Vs<Bx<T>> { 1, 2, t, 8, 5 }; return r.v.v.b + r.v.n + r.n; }
fn m(): i64 { var t = mk(); return k(t, t); }'"$XTE" 21 'syscall(60, 21);'
accept "SWTG5 more elements than at an i64" "$XTH"'fn k<T>(x: T, t: TT): i64 { var u: Vs<T>; u.s = t; var r = Bx<T> { 7, 8, 5 }; return r.n + sizeof(T); }
fn m(): i64 { var t = mk(); return k(t, t); }'"$XTE" 21 'syscall(60, 21);'
accept "SWTG6 ... in a generic nothing calls" "$XTH"'fn k<T>(x: T): i64 { var r = Bx<T> { 7, 8, 5 }; return r.n; }
fn m(): i64 { return m9(); }'"$XTE" 9 'syscall(60, 9);'
refuse "SWTG7 ... at an i64" "17:44: expected '}', got number 5" "$XTH"'fn k<T>(x: T): i64 { var r = Bx<T> { 7, 8, 5 }; return r.n; }
fn m(): i64 { return k(5); }'"$XTE" one
refuse "SWTG8 ... one too many at every T, in a generic nothing calls" "expected '}', got number 5" "$XTH"'fn k<T>(x: T): i64 { var r = Bx<T> { x, 8, 5 }; return r.n; }
fn m(): i64 { return m9(); }'"$XTE" one
refuse "SWTG9 a struct of another type into a field that has no T, in a generic nothing calls" "cannot copy 'c' into a struct field of a different struct type: 's'" "$XTH"'fn k<T>(x: T, c: Bx<i64>): i64 { var r = Vs<T> { c, x, 5 }; return r.n; }
fn m(): i64 { return m9(); }'"$XTE" one
refuse "SWTG9b ... by a longer list" "cannot copy 'c' into a struct field of a different struct type: 's'" "$XTH"'fn k<T>(x: T, c: Bx<i64>): i64 { var r = Vs<Bx<Bx<T>>> { c, x, 1, 2, 5 }; return r.n; }
fn m(): i64 { return m9(); }'"$XTE" one
refuse "SWTG10 a struct that contains itself: that error alone about it" "field 'v' makes a struct contain itself" "$XTH"'struct Sl<T> { v: Sl<T>; n: i64; }
fn k<T>(x: T, t: TT): i64 { var r = Sl<T> { t, 5 }; return 1; }
fn m(): i64 { return m9(); }'"$XTE"

refuse "SWTC1 h.k += g(t); g's first call at a type, whose body has a field's += of its own" "cannot assign 'h\.k: i32' from 'g', which returns the struct 'TT'" \
    "$XTP"'struct Hk { k: i32; j: i64; }
fn g<T>(x: T): T { var h: Hk; h.j = 1; h.j += 2; return x; }
fn m(): i64 { var t = TT { 7, 8 }; var h: Hk; h.k = 1; h.k += g(t); return h.k; }'"$XTE" one
refuse_at "SWTC2 return gk<TT>(t); of a vector, gk's first call at a type, whose body holds a call in a value" "5:27: a vector value cannot be returned as i64 - 'gk' returns a vector" \
    'struct TT { a: i64; b: i64; }
fn mkv(a: i64): f64v2 { var v: f64v2; store64(&v, a); store64(&v + 8, a); return v; }
fn k6(a: i64, b: f64): i64 { return a; }
fn gk<T>(x: T): f64v2 { var q = 0; q = k6(1, 2.5); var v: f64v2 = mkv(1); return v; }
fn m(o: TT): i64 { return gk<TT>(o); }
syscall(60, 0);
'

echo "=== 6.8.6 (D3): a struct stored behind a generic call in the destination ==="
# TGD (6.8.6, the same issue, its second repro; the user's D3 and agent default a4, 2026-12-28) - A STORE WHOSE
# DESTINATION CALLS A GENERIC FN IS JUDGED AS ANY STORE IS. `_dsr_tdep` left one to "each instance" wherever it stood: a
# plain fn and the top level have none, so `idp(&u).a = t;` stored t's first word (TGD1 the filed repro verbatim, 72),
# through `[0]`, `*ga(&u)` and a call in the index alone too. A generic's base used at an i64 has none either: TGD10-
# TGD15 are its stores, held until something uses it (fn/held.cyr), and a literal's element. Every TGD row but TGD10d
# compiled before it. TGDK1-TGDK5 stay: a scalar, a struct destination, and a base that no i64 uses.
XD0='struct TT { a: i64; b: i64; }
fn idp<U>(x: *U): *U { return x; }
fn m(): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a * 10 + u.b; }
syscall(60, m());
'
XDP='struct TT { a: i64; b: i64; }
struct Wv { t: TT; p: *TT; n: i64; }
struct Bx<T> { v: T; n: i64; }
struct D2<A, B> { x: A; y: B; k: i64; }
fn idv<U>(x: U): U { return x; }
fn idp<U>(x: *U): *U { return x; }
fn mk(): TT { var r = TT { 7, 8 }; return r; }
fn ga<U>(x: *U): *i64 { return x; }
fn ix<U>(x: U): i64 { return x; }
fn at<U>(p: *U, i: i64): *U { return p + i; }
'
XDS="which is the struct 'TT' - store it through a '\*TT' or bind a field"
XDM="'mk', which returns the struct 'TT' - store it through a '\*TT' or bind a field"
tgd_p() {  # $1 label  $2 the store, in a plain fn: t and u a TT, wv a Wv, k a *i64  $3 the message: refused once
    refuse "$1" "$3" "$XDP"'fn m(): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; var wv = Wv { t, &u, 3 }; var k: *i64 = &u; '"$2"' return u.a * 10 + wv.n; }'"$XTE" one
}
tgd_g() {  # $1 label  $2 the generic h  $3 m's body, t a TT  $4 the message: refused once
    refuse "$1" "$4" "$XDP$2"'
fn m(): i64 { var t = TT { 7, 8 }; '"$3"' }'"$XTE" one
}
tgd_k() {  # $1 label  $2 the generic h  $3 m's body, t a TT  $4 the exit
    accept "$1" "$XDP$2"'
fn m(): i64 { var t = TT { 7, 8 }; '"$3"' }'"$XTE" "$4" "syscall(60, $4);"
}
refuse_at "TGD1 the filed repro verbatim" "3:69: cannot assign 'idp(&u).a: i64' from 't', which is the struct 'TT' - store it through a '*TT' or bind a field" "$XD0"
tgd_p "TGD2 idp<TT>(&u).a = t;" 'idp<TT>(&u).a = t;' "cannot assign 'idp<TT>(&u)\.a: i64' from 't', $XDS"
tgd_p "TGD3 idp(&u).a = mk();" 'idp(&u).a = mk();' "cannot assign 'idp(&u)\.a: i64' from $XDM"
tgd_p "TGD3b idp(&u).a = idv(t);" 'idp(&u).a = idv(t);' "cannot assign 'idp(&u)\.a: i64' from 'idv', which returns the struct 'TT'"
tgd_p "TGD3c idp(&u).a = *(&t);" 'idp(&u).a = *(&t);' "cannot assign 'idp(&u)\.a: i64' from '\*(&t)', $XDS"
tgd_p "TGD3d idp(&u).a = wv.t;" 'idp(&u).a = wv.t;' "cannot assign 'idp(&u)\.a: i64' from 'wv\.t', $XDS"
tgd_p "TGD4 idp(&u).a += t;" 'idp(&u).a += t;' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_p "TGD4b a for step" 'for (var i = 0; i < 1; idp(&u).a = t) { i = i + 1; }' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_p "TGD5 ga(&u)[0] = t;" 'ga(&u)[0] = t;' "cannot assign 'ga(&u)\[0\]: i64' from 't', $XDS"
tgd_p "TGD6 *ga(&u) = t;" '*ga(&u) = t;' "cannot assign '\*ga(&u): i64' from 't', $XDS"
tgd_p "TGD6b *idv(k) = t;, a : U call" '*idv(k) = t;' "cannot assign '\*idv(k)' from 't', $XDS"
tgd_p "TGD7 *(k + ix(1)) = t;" '*(k + ix(1)) = t;' "cannot assign '\*(k + ix(1)): i64' from 't', $XDS"
tgd_p "TGD7b idp(&wv).n = t;" 'idp(&wv).n = t;' "cannot assign 'idp(&wv)\.n: i64' from 't', $XDS"
tgd_p "TGD7c idp(&wv).t.a = t;" 'idp(&wv).t.a = t;' "cannot assign 'idp(&wv)\.t\.a: i64' from 't', $XDS"
tgd_p "TGD7d idp(&wv).p.a = t;" 'idp(&wv).p.a = t;' "cannot assign 'idp(&wv)\.p\.a: i64' from 't', $XDS"
XDZ="$XDP"'var t = TT { 7, 8 };
var u = TT { 1, 2 };
'
refuse "TGD8 the declaration zone" "cannot assign 'idp(&u)\.a: i64' from 't', $XDS" "$XDZ"'idp(&u).a = t;
syscall(60, u.a);
' one
refuse "TGD9 at top level after a statement" "cannot assign '\*ga(&u): i64' from 't', $XDS" "$XDZ"'var k = 0;
k = 1;
*ga(&u) = t;
syscall(60, u.a);
' one
tgd_g "TGD10 a base used at an i64, h(3)" 'fn h<T>(n: T): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a; }' 'return h(3);' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_g "TGD10b ... #inline" '#inline
fn h<T>(n: T): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a; }' 'return h(3);' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_g "TGD10c ... that nothing calls" 'fn h<T>(n: T): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a; }' 'return 5;' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_g "TGD10d ... at both, h(t) and h(3)" 'fn h<T>(n: T): i64 { var t = TT { 7, 8 }; var u = TT { 1, 2 }; idp(&u).a = t; return u.a; }' 'return h(t) + h(3);' "cannot assign 'idp(&u)\.a: i64' from 't', $XDS"
tgd_g "TGD11 h(&b), b a Bx<i64>" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.v; }' 'var b = Bx<i64> { 1, 2 }; return h(&b);' "cannot assign 'idp(b)\.v: i64' from $XDM"
tgd_g "TGD11b ... beside a Bx<TT>" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return 3; }' 'var b = Bx<i64> { 1, 2 }; var c = Bx<TT> { t, 2 }; return h(&c) + h(&b);' "cannot assign 'idp(b)\.v: i64' from $XDM"
tgd_g "TGD11c ... through another generic" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return 3; }
fn h2<T>(b: *Bx<T>): i64 { return h(b); }' 'var b = Bx<i64> { 1, 2 }; return h2(&b);' "cannot assign 'idp(b)\.v: i64' from $XDM"
refuse "TGD12 ... called above the definition" "cannot assign 'idp(b)\.v: i64' from $XDM" "$XDP"'fn m(): i64 { var b = Bx<i64> { 1, 2 }; return h(&b); }
fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.v; }'"$XTE" one
tgd_g "TGD13 Bx<i64> { mk(), 5 } in h(3)" 'fn h<T>(n: T): i64 { var b = Bx<i64> { mk(), 5 }; return b.v; }' 'return h(3);' "cannot assign 'v: i64' from $XDM"
tgd_g "TGD13b Bx<i64> { 1, mk() }" 'fn h<T>(n: T): i64 { var b = Bx<i64> { 1, mk() }; return b.n; }' 'return h(3);' "cannot assign 'n: i64' from $XDM"
tgd_g "TGD13c Bx<i64> { v: mk(), n: 5 }" 'fn h<T>(n: T): i64 { var b = Bx<i64> { v: mk(), n: 5 }; return b.v; }' 'return h(3);' "cannot assign 'v: i64' from $XDM"
tgd_g "TGD14 var a: T[2]; a[0] = t; in h(3)" 'fn h<T>(n: T): i64 { var a: T[2]; var t = TT { 7, 8 }; a[0] = t; return a[0]; }' 'return h(3);' "cannot assign 'a\[0\]: i64' from 't', $XDS"
refuse "TGD15 a closure in a base used at an i64" "cannot assign 'idp(b)\.v: i64' from $XDM" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
'"$XDP"'fn h<T>(b: *Bx<T>): i64 { var c = |z| { idp(b).v = mk(); return 5; }; return fncall1(c, 1); }
fn m(): i64 { alloc_init(); var b = Bx<i64> { 1, 2 }; return h(&b); }'"$XTE" one
tgd_k "TGDK1 kept: an i64 through idp(&u).a" '' 'var u = TT { 1, 2 }; idp(&u).a = 5; ga(&u)[1] = 2; *(ga(&u) + ix(0)) += 1; return u.a * 10 + u.b;' 62
tgd_k "TGDK2 kept: *idp(&u) = t; a struct field, a *TT field" '' 'var u = TT { 1, 2 }; var wv = Wv { u, &u, 3 }; *idp(&u) = t; idp(&wv).t = t; idp(&wv).p = mk(); return u.a * 10 + wv.t.b - 1;' 77
tgd_k "TGDK3 kept: h(&b) at a Bx<TT> alone, called below" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.n; }' 'var b = Bx<TT> { t, 5 }; b.v.b = 1; var n = h(&b); return b.v.b * 10 + n;' 85
accept "TGDK3b ... called above" "$XDP"'fn m(): i64 { var t = TT { 7, 1 }; var b = Bx<TT> { t, 5 }; b.v.b = 1; var n = h(&b); return b.v.b * 10 + n; }
fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.n; }'"$XTE" 85 'syscall(60, 85);'
tgd_k "TGDK3c ... and that nothing calls" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.n; }' 'return 5;' 5
tgd_k "TGDK4 kept: *at(p, 0) = mk(); at a TT" 'fn h<T>(p: *T): i64 { *at(p, 0) = mk(); return p.a * 10 + p.b; }' 'var u = TT { 1, 2 }; return h(&u);' 78
tgd_k "TGDK5 kept: Bx<T> { mk(), 5 } and D2<i64, T> { 1, mk(), 5 } at a TT" 'fn h<T>(n: T): i64 { var b = Bx<T> { mk(), 5 }; var d = D2<i64, T> { 1, mk(), 5 }; return b.v.b * 10 + d.y.a; }' 'return h(t);' 87
# TGDS (6.8.6, met beside TGD) - A GENERIC WITH `*b = c;` INTO A `*Bx<T>` IS JUDGED ONLY WHERE IT IS USED. It has no i64
# instance (the D1 stub scan: `_gs_dsr_stmt`), so its body is not parsed at an i64. At an i64 `bn(c)`, `var y: Bx<T> =
# mbx();`, `return x;` through a `: TT` and the rest of TGDS4 are errors that a TT does not have. While they were not held
# for the use, giving such a generic its i64 instance refused each of these right programs, one that nothing calls too.
# (They are held now: table T, struct-*, of generic_judged_where_used.sh.)
tgd_k "TGDS1 kept: *b = c; at a Bx<TT>" 'fn h<T>(b: *Bx<T>, c: Bx<T>): i64 { *b = c; return b.n; }' 'var b = Bx<TT> { t, 2 }; b.v.b = 1; var c = Bx<TT> { t, 4 }; var n = h(&b, c); return b.v.b * 10 + n;' 84
TGS='struct O<T> { b: Bx<T>; k: i64; }
struct WT { t: TT; k: i64; }
enum E: union { X(Bx<TT>); N(i64); }
fn mbx(): Bx<TT> { var b: Bx<TT>; b.v = mk(); b.n = 5; return b; }
fn bn(b: Bx<TT>): i64 { return b.n; }
fn bg<U>(b: Bx<U>): i64 { return b.n; }
'
tgd_k "TGDS2 kept: *p = mbx(); a call that returns a Bx<TT>, at a TT" "$TGS"'fn f<T>(x: T, p: *Bx<T>): i64 { *p = mbx(); return p.n; }' 'var b = mbx(); b.n = 1; return f(t, &b);' 5
tgd_k "TGDS3 kept: *p = c; return bn(c); at a TT" "$TGS"'fn f<T>(x: T, p: *Bx<T>, c: Bx<T>): i64 { *p = c; return bn(c); }' 'var b = mbx(); b.n = 1; return f(t, &b, mbx());' 5
TGS="$TGS"'fn rx<T>(x: T, p: *Bx<T>, c: Bx<T>): TT { *p = c; return x; }
fn rc<T>(x: T, p: *Bx<T>, c: Bx<T>): Bx<TT> { *p = c; return c; }
fn rm<T>(x: T, p: *Bx<T>, c: Bx<T>): Bx<T> { *p = c; return mbx(); }
fn rp<T>(x: T, p: *Bx<T>, c: Bx<T>): Bx<TT> { *p = c; return *p; }
fn rv<T>(x: T, p: *Bx<T>, c: Bx<T>): TT { *p = c; return c.v; }
fn f<T>(x: T, p: *Bx<T>, c: Bx<T>, d: Bx<TT>, o: *O<TT>): i64 {
    *p = c;
    var y1: Bx<TT> = c; var y2: Bx<TT> = *p; var y3: Bx<T> = mbx(); var y4: Bx<T>; y4 = d;
    o.b = c;
    var l1 = O<TT> { c, 1 }; var l2 = Bx<TT> { x, 2 }; var l3 = WT { x, 3 }; var e: E = X(c);
    return y1.n + y2.n + y3.n + y4.n + o.b.n + l1.k + l2.n + l3.k + bn(*p) + bg<TT>(c) + bg<T>(d);
}'
tgd_k "TGDS4 kept: a declaration, an assignment, a field, a literal, an argument, a return, behind *p = c; at a TT" "$TGS" 'var b = mbx(); var c = mbx(); c.n = 4; var o: O<TT>;
    var n = f(t, &b, c, mbx(), &o); var r = rx(t, &b, c); var s = rc(t, &b, c); var q = rm(t, &b, c); var u = rp(t, &b, c); var w = rv(t, &b, c);
    return n + r.a + s.n + q.n + u.n + w.b;' 69
tgd_k "TGDS5 kept: ... that nothing calls" "$TGS" 'return 5;' 5

echo "=== 6.8.2 (D4): a struct over 8 B into a generic's integer or float parameter ==="
# SWH (6.8.2, issues/archived/2026-12-23-a-struct-passed-to-a-scalar-parameter-of-a-generic-compiles.md; the user's D4,
# 2026-12-23: "refuse it") - A GENERIC'S SCALAR PARAMETER IS A PLAIN FN'S. `_ssc_arg` let every generic through, because
# its type parameter binds at the call, so `g(1, GL)` with `n: i64` passed GL's first word. SWH0 the filed repro
# verbatim; SWH1-SWH25 the shapes of the call, of the value and of the parameter: one error each, naming the parameter
# and the generic, one for two instances. SWH26-SWH28: a parameter `: U` bound to a float is a float's. All RED on the
# commit before it (they compiled). SWHK: what a written rule lets through, a `: U` parameter first, runs with its value.
# On every compiler (`swh_rows` in cross_rows); the values on the hosts are crossos/struct_and_word_arguments.tcyr.
# SWHF, SWHO (6.8.2's a7, AGENT DEFAULT) - THE PLAIN FN'S OWN RULE HAD HOLES: a call above the definition (pass 1 recorded
# no integer parameter, `_bx_pscan`), so SW1 was refused below `take` and passed the first word above it; and the right
# operand of an operator whose fn takes an integer or a float there, which passed the operand's ADDRESS (`_op_rhs`). A
# call through a `dyn` is the third: indirect_call_args_checked.sh, D. RED on the commit before but SWHF5 (such an
# initializer is read after every definition) and SWHO11. SWHKF, SWHKO are what they let through.
SWH='struct P3 { a: i64; b: i64; c: i64; }
var GL = P3 { 1, 2, 3 };
fn mk(): P3 { var q = P3 { 1, 2, 3 }; return q; }
fn P3_add(p: P3, q: P3): P3 { return p; }
fn g<U>(x: U, n: i64): i64 { return n; }
'
swh() {  # $1 label  $2 the line:col  $3 the value's half of the message  $4 parameter  $5 fn  $6 source  [$7 its type]
    refuse_at "$1" "$2: a struct value cannot be passed to ${7:-an integer} parameter - $3, passed to parameter '$4' of '$5'" "$6"
}
SWGL="'GL' is the struct 'P3'"
swh_rows() {  # $1 "" or " [leg]"
swh "SWH0$1 the filed repro verbatim" "4:18" "$SWGL" n g 'struct P3 { a: i64; b: i64; c: i64; }
var GL = P3 { 1, 2, 3 };
fn g<U>(x: U, n: i64): i64 { return n; }
syscall(60, g(1, GL) & 255);
'
swh "SWH1$1 type arguments written" "6:23" "$SWGL" n g "$SWH"'syscall(60, g<i64>(1, GL) & 255);
'
swh "SWH2$1 U a struct too" "6:19" "$SWGL" n "g<P3>" "$SWH"'syscall(60, g(GL, GL) & 255);
'
swh "SWH3$1 ... written" "6:23" "$SWGL" n "g<P3>" "$SWH"'syscall(60, g<P3>(GL, GL) & 255);
'
swh "SWH4$1 a local" "6:51" "'l' is the struct 'P3'" n g "$SWH"'fn m(): i64 { var l = P3 { 1, 2, 3 }; return g(1, l); }
syscall(60, m());
'
swh "SWH5$1 a field" "7:48" "'w.p' is the struct 'P3'" n g "$SWH"'struct W { p: P3; }
fn m(): i64 { var w: W; w.p.a = 4; return g(1, w.p); }
syscall(60, m());
'
swh "SWH6$1 a dereference" "6:33" "'*p' is the struct 'P3'" n g "$SWH"'fn m(p: *P3): i64 { return g(1, *p); }
syscall(60, m(&GL));
'
swh "SWH7$1 a call's result" "6:27" "'mk' returns the struct 'P3'" n g "$SWH"'fn m(): i64 { return g(1, mk()); }
syscall(60, m());
'
swh "SWH8$1 an operator's result" "6:27" "'P3_add' returns the struct 'P3'" n g "$SWH"'fn m(): i64 { return g(1, GL + GL); }
syscall(60, m());
'
swh "SWH9$1 a generic struct" "7:56" "'a' is the struct 'Bx'" n g "$SWH"'struct Bx<T> { v: T; w: i64; z: i64; }
fn m(): i64 { var a = Bx<i64> { 4, 5, 6 }; return g(1, a); }
syscall(60, m());
'
swh "SWH10$1 an inline enum" "7:44" "'e' is the struct 'E'" n g "$SWH"'enum E: union { V(P3); W(i64); }
fn m(): i64 { var e: E = W(3); return g(1, e); }
syscall(60, m());
'
swh "SWH11$1 a generic method" "8:46" "$SWGL" n Q.k "$SWH"'struct Q { z: i64; }
impl Q { fn k<U>(self, x: U, n: i64): i64 { return n; } }
fn m(): i64 { var q = Q { 1 }; return q.k(1, GL); }
syscall(60, m());
'
swh "SWH12$1 ... its type arguments written" "8:51" "$SWGL" n Q.k "$SWH"'struct Q { z: i64; }
impl Q { fn k<U>(self, x: U, n: i64): i64 { return n; } }
fn m(): i64 { var q = Q { 1 }; return q.k<i64>(1, GL); }
syscall(60, m());
'
swh "SWH13$1 from another generic, two instances of it" "6:34" "$SWGL" n g "$SWH"'fn o<V>(y: V): i64 { return g(1, GL); }
fn m(): i64 { return o(1) + o(GL); }
syscall(60, m());
'
swh "SWH14$1 its value of type V, where V is the struct" "6:34" "'y' is the struct 'P3'" n g "$SWH"'fn o<V>(y: V): i64 { return g(1, y); }
fn m(): i64 { return o(4) + o(GL); }
syscall(60, m());
'
swh "SWH15$1 a generic nothing calls" "6:33" "$SWGL" n g "$SWH"'fn o<V>(y: V): V { var r = g(1, GL); return y; }
syscall(60, 4);
'
swh "SWH16$1 a named argument" "6:21" "$SWGL" n g "$SWH"'syscall(60, g(1, n: GL) & 255);
'
swh "SWH17$1 a parameter with a default" "7:18" "$SWGL" n h "$SWH"'fn h<U>(x: U, n: i64 = 3): i64 { return n; }
syscall(60, h(1, GL) & 255);
'
swh "SWH18$1 a bounded U" "9:19" "$SWGL" n "h<P3>" "$SWH"'trait Sh { fn ar(self): i64; }
impl Sh for P3 { fn ar(self): i64 { return self.b; } }
fn h<U: Sh>(x: U, n: i64): i64 { return n; }
syscall(60, h(GL, GL) & 255);
'
swh "SWH19$1 two type parameters" "7:21" "$SWGL" k h "$SWH"'fn h<U, V>(x: U, n: V, k: i64): i64 { return k; }
syscall(60, h(1, 2, GL) & 255);
'
swh "SWH20$1 #inline" "8:27" "$SWGL" n h "$SWH"'#inline
fn h<U>(x: U, n: i64): i64 { return n; }
fn m(): i64 { return h(1, GL) + h(2, 3); }
syscall(60, m());
'
swh "SWH21$1 before the type parameter's own" "7:15" "$SWGL" n h "$SWH"'fn h<U>(n: i64, x: U): i64 { return n; }
syscall(60, h(GL, 1) & 255);
'
swh "SWH22$1 : u8" "7:18" "$SWGL" n h "$SWH"'fn h<U>(x: U, n: u8): i64 { return n; }
syscall(60, h(1, GL) & 255);
'
swh "SWH23$1 : f64" "7:18" "$SWGL" n h "$SWH"'fn h<U>(x: U, n: f64): i64 { return 5; }
syscall(60, h(1, GL) & 255);
' "an f64"
swh "SWH24$1 : f32" "7:18" "$SWGL" n h "$SWH"'fn h<U>(x: U, n: f32): i64 { return 5; }
syscall(60, h(1, GL) & 255);
' "an f32"
swh "SWH25$1 one returning a generic struct" "8:31" "$SWGL" w mkbx "$SWH"'struct Bx<T> { v: T; w: i64; z: i64; }
fn mkbx<T>(v: T, w: i64): Bx<T> { var b: Bx<T>; b.v = v; b.w = w; return b; }
fn m(): i64 { var b = mkbx(1, GL); return b.w; }
syscall(60, m());
'
swh "SWH26$1 x: U where the call writes U = f64" "6:20" "$SWGL" x "g<f64>" "$SWH"'syscall(60, g<f64>(GL, 4) & 255);
' "an f64"
swh "SWH27$1 ... f32" "6:20" "$SWGL" x "g<f32>" "$SWH"'syscall(60, g<f32>(GL, 4) & 255);
' "an f32"
swh "SWH28$1 ... where another argument makes it f64" "7:20" "$SWGL" y "h<f64>" "$SWH"'fn h<U>(x: U, y: U): i64 { return 6; }
syscall(60, h(1.5, GL) & 255);
' "an f64"
swh "SWHF1$1 a plain fn called above its definition" "6:27" "$SWGL" n h "$SWH"'fn m(): i64 { return h(1, GL); }
fn h(x: i64, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHF2$1 ... a generic" "6:27" "$SWGL" n h "$SWH"'fn m(): i64 { return h(1, GL); }
fn h<U>(x: U, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHF3$1 ... its type arguments written" "6:32" "$SWGL" n h "$SWH"'fn m(): i64 { return h<i64>(1, GL); }
fn h<U>(x: U, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHF4$1 ... a method" "7:46" "$SWGL" n Q.k "$SWH"'struct Q { z: i64; }
fn m(): i64 { var q = Q { 1 }; return q.k(1, GL); }
impl Q { fn k(self, x: i64, n: i64): i64 { return n; } }
syscall(60, m());
'
swh "SWHF5$1 ... in the declaration zone" "6:14" "$SWGL" n h "$SWH"'var r = h(1, GL);
fn h(x: i64, n: i64): i64 { return n; }
syscall(60, r);
'
swh "SWHF6$1 ... after the first statement" "8:11" "$SWGL" n h "$SWH"'var z = 0;
z = 2;
var r = h(GL);
fn h(n: u32): i64 { return n; }
syscall(60, r);
'
swh "SWHF7$1 ... through callptr" "6:37" "$SWGL" n h "$SWH"'fn m(): i64 { return callptr(&h, 1, GL); }
fn h(x: i64, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHF8$1 ... #inline" "6:27" "$SWGL" n h "$SWH"'fn m(): i64 { return h(1, GL); }
#inline
fn h(x: i64, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHD1$1 a call through a dyn" "9:68" "$SWGL" n "dyn Sh.ar" "$SWH"'trait Sh { fn ar(self, n: i64): i64; }
struct Q { z: i64; }
impl Sh for Q { fn ar(self, n: i64): i64 { return n; } }
fn m(): i64 { var q = Q { 3 }; var d: dyn Sh = &q; return 1 + d.ar(GL); }
syscall(60, m());
'
SWHOH='struct P3 { a: i64; b: i64; c: i64; }
struct P2 { a: i64; b: i64; }
struct W { p: P3; }
var GL = P3 { 1, 2, 3 };
var G2 = P2 { 1, 2 };
fn mk(): P3 { var q = P3 { 1, 2, 3 }; return q; }
fn mk2(): P2 { var q = P2 { 1, 2 }; return q; }
fn P3_add(p: P3, n: i64): i64 { return n; }
fn P3_sub(p: P3, n: i64): P3 { p.a = n; return p; }
fn P3_mul(p: P3, n: f64): i64 { return 5; }
fn P2_add(p: P2, n: i64): i64 { return n; }
'
swh "SWHO1$1 an operator whose second parameter is an integer" "12:50" "'q' is the struct 'P3'" n P3_add "$SWHOH"'fn m(): i64 { var q = P3 { 7, 2, 3 }; return q + q; }
syscall(60, m());
'
swh "SWHO2$1 ... a float" "12:27" "$SWGL" n P3_mul "$SWHOH"'fn m(): i64 { return GL * GL; }
syscall(60, m());
' "an f64"
swh "SWHO3$1 ... a field" "12:59" "'w.p' is the struct 'P3'" n P3_add "$SWHOH"'fn m(): i64 { var w: W; w.p.a = 6; w.p.b = 1; return GL + w.p; }
syscall(60, m());
'
swh "SWHO4$1 ... a dereference, in parentheses" "12:34" "'*p' is the struct 'P3'" n P3_add "$SWHOH"'fn m(p: *P3): i64 { return GL + (*p); }
syscall(60, m(&GL));
'
swh "SWHO5$1 ... a call's result" "12:27" "'mk' returns the struct 'P3'" n P3_add "$SWHOH"'fn m(): i64 { return GL + mk(); }
syscall(60, m());
'
swh "SWHO6$1 ... an operator's result" "12:28" "'P3_sub' returns the struct 'P3'" n P3_add "$SWHOH"'fn m(): i64 { return GL + (GL - 1); }
syscall(60, m());
'
swh "SWHO7$1 ... one returning a struct" "12:32" "$SWGL" n P3_sub "$SWHOH"'fn m(): i64 { var r: P3 = GL - GL; return r.a; }
syscall(60, m());
'
swh "SWHO8$1 ... declared below, #inline" "14:27" "$SWGL" n P3_div "$SWHOH"'struct Z { z: i64; }
var one = 1;
fn m(): i64 { return GL / GL; }
#inline
fn P3_div(p: P3, n: i64): i64 { return n; }
syscall(60, m());
'
swh "SWHO9$1 ... at T = P3 in a generic" "12:33" "'x' is the struct 'P3'" n P3_add "$SWHOH"'fn o<T>(x: T): i64 { return x + x; }
fn m(): i64 { return o(GL); }
syscall(60, m());
'
swh "SWHO10$1 ... at top level, a 16-byte call's result" "12:14" "'mk2' returns the struct 'P2'" n P2_add "$SWHOH"'var r = G2 + mk2();
syscall(60, r);
'
refuse_at "SWHO11$1 ... one that refused itself: that error alone" "12:14: 'mk' $MT — call it inside a fn" "$SWHOH"'var r = GL + mk();
syscall(60, r);
'
refuse_at "SWHO12$1 ... each statement's" "12:35: $SWP - $SWGL, passed to parameter 'n' of 'P3_add'|12:52: $SWP - $SWGL, passed to parameter 'n' of 'P3_add'" "$SWHOH"'fn m(): i64 { var a = 1; a = GL + GL; var b = GL + GL; return a + b; }
syscall(60, m());
'
}
swh_rows ""
SWHKH='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
struct S8 { v: i64; }
'"$SWH"'fn two<U>(x: U): i64 { return x.b; }
fn wd<U>(x: U, n): i64 { return n; }
fn pt<U>(x: U, p: *P3): i64 { return p.b; }
fn st<U>(x: U, q: P3, n: i64): i64 { return q.c * 10 + n; }
'
swhk() {  # $1 label  $2 the body of m  $3 its value
    accept "$1" "$SWHKH"'fn m(): i64 { alloc_init(); '"$2"' }
syscall(60, m());
' "$3" "syscall(60, $3);"
}
swhk "SWHK1 a struct into x: U, inferred and written" "return two(GL) * 10 + g(GL, 4) + two<P3>(GL);" 26
# 6.8.7 (the user's D3): the struct itself is refused there, where 6.8.2's a8 took its word: ID in refused_in_every_spelling.sh
swhk "SWHK2 x: U where the call makes U an i64: a field of the struct" "return g<i64>(GL.a, 4);" 4
swhk "SWHK3 an 8-byte struct: its word" "var s = S8 { 9 }; return g(1, s) + g(s, s);" 18
swhk "SWHK4 a Str, a *P3 and a handle: the address" 'var s: Str = str_from("abc"); var p: *P3 = &GL; var h: P3 = alloc(24); h.b = 7; return load64(g(1, s) + 8) * 10 + load64(g(1, p) + 8) + load64(g(1, h) + 8);' 39
swhk "SWHK5 an array's name, a u128, a field of the struct" "var t: i64[3]; t[0] = 7; var u: u128 = 9; return g(1, t) * 10 + g(1, u) + g(1, GL.b);" 81
swhk "SWHK6 an untyped parameter: the word" "return wd(1, GL) * 10 + wd(GL, mk());" 11
swhk "SWHK7 a *P3 and a P3 parameter beside a scalar one" "return pt(1, GL) + st(GL, GL, 4);" 36
# ... above the definition: a struct and a type parameter named as an integer type is, a redefined fn (its last counts)
accept "SWHKF1 a struct named u8, declared below the fn" 'fn m(): i64 { return h(GL, 1) + k(4, GL); }
fn h(x: u8, n: i64): i64 { return x.b * 10 + n; }
fn k<U>(y: U, x: u8): i64 { return x.c * 100; }
struct u8 { a: i64; b: i64; c: i64; }
var GL = u8 { 1, 2, 3 };
syscall(60, m() - 300);
' 21 'syscall(60, 21);'
accept "SWHKF2 a type parameter named u8, f64" "$SWH"'fn m(): i64 { return h(GL, 1) + k(GL, 2) * 10; }
fn h<u8>(x: u8, n: i64): i64 { return x.b + n; }
fn k<f64>(x: f64, n: i64): i64 { return x.c + n; }
syscall(60, m());
' 53 'syscall(60, 53);'
accept "SWHKF3 the last definition's parameter is untyped" "$SWH"'fn h(x: i64, n: i64): i64 { return n; }
fn m(): i64 { return h(1, GL); }
fn h(x: i64, n): i64 { return n + 4; }
syscall(60, m());
' 5 'syscall(60, 5);'
accept "SWHKF4 words into a fn below, #inline and not" "$SWHKH"'fn m(): i64 { var s = S8 { 9 }; var p: *P3 = &GL; return h(s, GL.b) + i(0, s) + i(2, GL.c) + load64(h(0, p) + 8); }
fn h(x: i64, n: i64): i64 { return x + n; }
#inline
fn i(x: i64, n: i64): i64 { if (x == 0) { return n; } return x * n; }
syscall(60, m());
' 28 'syscall(60, 28);'
accept "SWHKO1 an operator's word: 8 bytes, a pointer, a field, an integer" "$SWHOH"'struct S8 { v: i64; }
fn S8_add(a: S8, n: i64): i64 { return a.v + n; }
fn m(): i64 { var s = S8 { 9 }; var p: *P3 = &GL; return (GL + s) + (s + s) + load64((GL + p) + 8) + (GL + GL.c) + (GL + 4); }
syscall(60, m());
' 36 'syscall(60, 36);'

echo "=== 6.8.4 (D4): a struct over 8 B into a parameter of another type of one word ==="
# SWW (6.8.4, issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md, row 2; the user's D4, 2026-12-25: "refuse it") -
# A PARAMETER DECLARED AN ENUM, `cstring`, `Vec`, `Result`, `Option` OR `Tagged` IS ONE WORD, AS AN INTEGER IS. An argument
# was the one place that let the struct through: `h(s)` with `x: C` compiled and x was s's first word, where `var x: C =
# s;`, `x = s;` and a field of type C refuse it. SWW0 the filed program verbatim; SWW <type> ten calls each, one error a
# call: above the definition and below, a call's result, a generic, a method, `callptr(&h, ..)`, an operator, a named
# argument, `#inline`, at top level. A call through a `dyn`: indirect_call_args_checked.sh D15. RED on 6.8.3 (they
# compiled). SWWK, SWWI: what stands beside them keeps its value and, `#inline`, its code.
# On every compiler (`sww_rows` in cross_rows); the values on the hosts are crossos/struct_and_word_arguments.tcyr.
SWWH='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct P3 { a: i64; b: i64; c: i64; }
enum C { A; B; }
enum Op: stack { Yes(v); No(v); }
enum Bx { V(x); W; }
struct Q { z: i64; }
var GL = P3 { 1, 2, 3 };
fn mk(): P3 { var q = P3 { 1, 2, 3 }; return q; }
'
sww() {  # $1 the type  [$2 " [leg]"]
    w=
    for e in "10:25 GL h" "19:7 GL h" "20:7 mk h" "21:10 GL g" "22:9 GL Q.k" "23:17 GL h" "24:11 GL P3_add" "25:16 GL n" "26:7 GL i" "29:11 GL h"; do
        set -- "$1" "${2:-}" $e
        case $4 in mk) v="'mk' returns the struct 'P3'" ;; *) v=$SWGL ;; esac
        w="$w${w:+|}$3: a struct value cannot be passed to an integer parameter - $v, passed to parameter 'x' of '$5'"
    done
    refuse_at "SWW $1$2" "$w" "${SWWH}fn ab(): i64 { return h(GL); }
fn h(x: $1): i64 { return 5; }
fn g<U>(u: U, x: $1): i64 { return 5; }
impl Q { fn k(self, x: $1): i64 { return 5; } }
fn P3_add(p: P3, x: $1): i64 { return 5; }
fn n(x: $1, y: i64): i64 { return 5; }
#inline
fn i(x: $1): i64 { return 5; }
fn m(): i64 { var q = Q { 1 }; var r = 0;
r = h(GL);
r = h(mk());
r = g(1, GL);
r = q.k(GL);
r = callptr(&h, GL);
r = (GL + GL);
r = n(y: 1, x: GL);
r = i(GL);
return r; }
enum Late { LA; LB; }
var r = h(GL);
syscall(60, r);
"
}
sww_rows() {  # $1 "" or " [leg]"
refuse_at "SWW0$1 the filed program verbatim" "4:48: a struct value cannot be passed to an integer parameter - 's' is the struct 'P3', passed to parameter 'x' of 'h'" 'struct P3 { a: i64; b: i64; c: i64; }                                                   # 2: exits 9
enum C { A; B; }
fn h(x: C): i64 { return x; }
fn m(): i64 { var s = P3 { 9, 2, 3 }; return h(s); }
syscall(60, m());
'
for t in C Late Op Bx cstring Vec "Vec<i64>" "Vec<P3>" Result Option Tagged; do sww "$t" "$1"; done
swh "SWWC$1 a cstring beside a type parameter" "6:65" "$SWGL" s cs "$SWH"'fn cs<U>(x: U, s: cstring): i64 { return 5; } syscall(60, cs(1, GL));
'
}
sww_rows ""
accept "SWWK1 the word of 8 bytes, a field, a pointer, a handle, a Str" "$SWWH"'include "lib/str.cyr"
struct S8 { v: i64; }
fn h(x: C): i64 { return x; }
fn c(x: cstring): i64 { return x; }
fn e(x: Vec<i64>): i64 { return x; }
fn t(x: Tagged): i64 { return x; }
fn m(): i64 { alloc_init(); var s = S8 { 9 }; var p: *P3 = &GL; var l: P3 = alloc(24); l.b = 7; var st: Str = str_from("abc");
return h(s) + c(s) + e(s) + t(s) + h(B) + h(GL.b) + load64(h(p) + 8) + load64(c(l) + 8) + load64(e(p) + 16) + load64(h(st) + 8) + ab2(); }
fn ab2(): i64 { return later(GL.c); }
fn later(x: C): i64 { x = x + 1; return x; }
fn un(x): i64 { return x; }
syscall(60, m() + un(GL));
' 59 'syscall(60, 59);'
accept "SWWK2 an enum: union and a program's own struct of such a name, below the fn" 'struct P3 { a: i64; b: i64; c: i64; }
fn m(): i64 { var p = P3 { 1, 2, 3 }; var u: E = W(p); var r = Result { 4, 5, 6 }; var v = Vec { 7, 8, 9 }; return un(u) + re(r) * 10 + ve(v); }
fn un(x: E): i64 { match (x) { N(k) => { return k; } W(p) => { return p.b; } } return 0; }
fn re(x: Result): i64 { return x.b; }
fn ve(x: Vec): i64 { return x.c; }
enum E: union { N(i64); W(P3); }
struct Result { a: i64; b: i64; c: i64; }
struct Vec { a: i64; b: i64; c: i64; }
syscall(60, m());
' 61 'syscall(60, 61);'
accept "SWWK3 a type parameter named as an enum is" 'struct P3 { a: i64; b: i64; c: i64; }
enum C { A; B; }
var GL = P3 { 1, 2, 3 };
fn h<C>(x: C): i64 { return x.b; }
fn m(): i64 { return h(GL) + h<P3>(GL) * 10; }
syscall(60, m());
' 22 'syscall(60, 22);'
# SWWI - an #inline fn's parameter of an enum is the untyped one's code: read in place where a local is, no code for a 0
swwi() {  # $1 label  $2 the source, @ where the type goes  $3 its value
    accept "$1" "$(printf '%s' "$2" | sed 's/@/: C/g')
" "$3" "syscall(60, $3);"
    cp "$D/a1.cyr" "$D/i1.cyr"; printf '%s\n' "$2" | sed 's/@//g' > "$D/i2.cyr"
    "$CC" < "$D/i1.cyr" > "$D/i1.bin" 2>/dev/null || :
    "$CC" < "$D/i2.cyr" > "$D/i2.bin" 2>/dev/null || :
    naccept=$((naccept+1))
    if [ -s "$D/i1.bin" ] && cmp -s "$D/i1.bin" "$D/i2.bin"; then printf '  ok(same code): %s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %-34s its code is not the untyped parameter'"'"'s\n' "$1"; fail=$((fail+1)); fi
}
swwi "SWWI1 a local read twice" 'enum C { A; B; }
#inline
fn tw(x@): i64 { return x + x; }
fn m(a: i64): i64 { var l = a + 1; return tw(l) + tw(l); }
syscall(60, m(3));' 16
swwi "SWWI2 a 0 in a vector's lane" 'enum C { A; B; }
#inline
fn mk2(x@, y@): f64v2 { var v: f64v2; store64(&v + 0, x); store64(&v + 8, y); return v; }
fn m(a: i64): i64 { var w: f64v2 = mk2(a, 0); return load64(&w) + load64(&w + 8); }
syscall(60, m(3));' 3

echo "=== 6.8.0 (D1): a struct field after parentheses, (h).e, is refused wherever h.e is ==="
# The filed repro (issues/archived/2026-12-19-a-struct-field-after-parentheses-keeps-its-first-word.md), decided by the user (D1,
# 2026-12-20: "refuse it as h.e is"): `y = (h).e;` and `w(2, (h).e)` passed the field's first word (exit 42, no
# diagnostic) where `h.e` is refused. `_ssv_at` (parse/deref_store.cyr) read a chain from its first name, so a value
# beginning `(` was typed no struct; its `_ssv_pfld` arm types the head as `_pf_ty` does (a name, a pointer, `*p`, a
# call, a method, a field, a known `&f` call) or, inside the parentheses, an operator's result or a dereference
# (`_ssv_ety`), then the steps, and every reader inherits it. SP0 the repro verbatim (its two lines, 42 through
# 6.7.24); SP1-SP28 `(h).e` in every D106 / D111 slot (a name, a typed declaration, a field, an element, `*p` untyped
# and typed, a compound, a literal's element, a for step, an integer / f64 / builtin / syscall argument, `==`, `%`,
# `if`, `while`, an index, a range bound, `match`, a for condition, `return` from `: i64`, `Ok(..)`, at top level, in
# the declaration zone and after it); SPH 17 heads by seven readers; SPU an inline union enum field (16 B) and SP8
# an 8-byte struct at a variant's payload, as `Ok(h.o)` (6.7.21's D6); SPN a pointer parameter (refused in its own
# words through 6.7.24 too: a regression row); SP29 a known `&f` callee's integer parameter (6.8.0's D2: f(..)'s argument,
# so refused as SP10 is; SPK9 kept the word before it); SPK what keeps its word or its struct (the values on every backend:
# tests/tcyr/crossos/paren_struct_field_value.tcyr); SPX SP0 / SP10 / SPH `(h + h)` / SP8 on aarch64 / cx / PE.
# (the tree before it: a `git archive` of 8431d9a6e with this gate laid over it, its own build/cycc; each mutant: its
# `# mutant:` line in this header, programs/dev/mutate.cyr; 2026-12-20:)
#   M-SP1 the tree before it (8431d9a6e)               -> RED 171: SP0-SP29 SP8 SPU1 SPU2 (compiled), SPH x119,
#                                                         SPX x12, SPC1-SPC4 SPCX x3 (SP29 kept the word there, SPK9)
#   M-SP2 `_ssv_at` without its `t == 10` arm          -> RED 164: SP0-SP29 SP8 SPU1 SPU2 (compiled), SPH x119, SPX x12
#   M-SP3 `_ssv_pty` without its `_ssv_ety` fallback   -> RED 24: SPH `(h + h).e` `(*(&h)).e` `((h + h).me()).e` x7 each,
#                                                         SPX `if ((h + h).e)` x3
#   M-SP4 `_ssv_pfld` without its `_hl_cp` test        -> RED 1: SPK11 (a `*E` field's word refused as the struct)
#   M-SP5 `_ssv_lty` reading a handle's struct         -> RED 2: SPN3 SPN4 (a handle's `+` refused as a struct value,
#                                                         before the parse refuses it)
#   M-SPC `_ssv_at` without its `t == 137` arm          -> RED 7: SPC1-SPC4, SPCX x3 (the tree at 41eadfa8a)
SPS='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/result.cyr"
struct E { t: i64; p: i64; }
struct S8 { v: i64; }
enum U: union { V(i64); N(); }
struct H { z: i64; e: E; o: S8; u: U; w: i64; pe: *E; }
struct O { h: H; }
struct W2 { n: i64; m: i64; }
struct HG { z: i64; e: E; }
struct H2 { k: i64; e: E; }
impl E { fn sum(self): i64 { return self.t + self.p; } }
impl H { fn me(self): H { var r: H; r.z = 0; r.e.t = 40; r.e.p = 1; r.w = 5; return r; } }
fn E_add(x: E, y: E): E { var r: E; r.t = x.t + y.t; r.p = x.p + y.p; return r; }
fn H_add(x: H, y: H): H { var r: H; r.z = 0; r.e.t = x.e.t; r.e.p = 1; r.w = 3; return r; }
fn mk(): H { var r: H; r.z = 0; r.e.t = 40; r.e.p = 1; r.w = 2; return r; }
fn take(x: i64): i64 { return x; }
fn tf(x: f64): i64 { return 0; }
fn tp(x: *i64): i64 { return 0; }
fn tpe(x: **E): i64 { return 0; }
fn fe(k: i64, s: E): i64 { return s.t + s.p + k; }
fn fpe(k: i64, s: *E): i64 { return s.t + s.p + k; }
fn w(k: i64, x: i64): i64 { return x + k; }
var ge = E { 40, 1 };
var gh = HG { 0, ge };
'
SPF='fn g(hp: H): i64 {
var h: H; h.e.t = 40; h.e.p = 1; h.o.v = 20; h.w = 16; var ph: *H = &h; var pph: **H = &ph; var hh: H = alloc(64); var o: O; o.h = h; var y = 0; var x = 0;
'
SPE='
return y; }
fn main(): i64 { alloc_init(); var h: H; h.e.t = 40; h.e.p = 1; return g(h); }
syscall(60, main());
'
SP0S='struct E { t: i64; p: i64; }
struct H { z: i64; e: E; }
fn w(k: i64, x: i64): i64 { return x + k; }
fn main(): i64 { var h: H; h.e.t = 40; h.e.p = 1; var y = 0; y = (h).e; return w(2, (h).e) + y - 40; }
syscall(60, main());
'
refuse_at "SP0 the filed repro verbatim (its two lines)" "4:66: cannot assign 'y' from '(h).e', which is the struct 'E' - declare 'y: E' or bind a field|4:85: a struct value cannot be passed to an integer parameter - '(h).e' is the struct 'E', passed to parameter 'x' of 'w'" "$SP0S"
SPV="'(h)\.e', which is the struct 'E'"
SPI="'(h)\.e' is the struct 'E'"
sp() {  # $1 label  $2 the message  $3 the statement in g
    refuse "$1" "$2" "$SPS$SPF$3$SPE" one
}
sp "SP1 y = (h).e; (D33's words)" "cannot assign 'y' from $SPV - declare 'y: E' or bind a field" 'y = (h).e;'
sp "SP2 var z: i64 = (h).e;" "cannot initialise 'z: i64' from $SPV - declare 'z: E' or bind a field" 'var z: i64 = (h).e;'
sp "SP3 var pz: *i64 = (h).e; (D14's words)" "cannot initialise 'pz: \*i64' from $SPV - declare 'pz: E' and take" 'var pz: *i64 = (h).e;'
sp "SP4 w.n = (h).e; a field" "cannot assign 'w\.n: i64' from $SPV - store it through a '\*E' or bind a field" 'var w = W2 { 1, 0 }; w.n = (h).e;'
sp "SP5 b[0] = (h).e; an element" "cannot assign 'b\[0\]: i64' from $SPV" 'var b: i64[2]; b[0] = (h).e;'
sp "SP6 *p = (h).e; an untyped p" "cannot assign '\*p' from $SPV" 'var p = &x; *p = (h).e;'
sp "SP7 *p = (h).e; a *i64 p" "cannot assign '\*p: i64' from $SPV" 'var p: *i64 = &x; *p = (h).e;'
sp "SP8c y += (h).e; a compound" "cannot assign 'y' from $SPV" 'y += (h).e;'
sp "SP9 W2 { (h).e, 0 }, a literal's element" "cannot assign 'n: i64' from $SPV" 'var w = W2 { (h).e, 0 };'
sp "SP10 take((h).e), an i64 parameter" "$SWP - $SPI, passed to parameter 'x' of 'take'" 'y = take((h).e);'
sp "SP11 tf((h).e), an f64 parameter" "a struct value cannot be passed to an f64 parameter - $SPI" 'y = tf((h).e);'
sp "SP12 store64(&x, (h).e)" "$SWP - $SPI, passed to 'store64'" 'store64(&x, (h).e);'
sp "SP13 syscall(39, (h).e)" "$SWP - $SPI, passed to 'syscall'" 'y = syscall(39, (h).e);'
sp "SP14 (h).e == 1" "$SWU - $SPI" 'if ((h).e == 1) { y = 1; }'
sp "SP15 (h).e % 2" "$SWU - $SPI" 'y = (h).e % 2;'
sp "SP16 if ((h).e)" "$SWU - $SPI" 'if ((h).e) { y = 1; }'
sp "SP17 while ((h).e)" "$SWU - $SPI" 'while ((h).e) { y = 1; }'
sp "SP18 b[(h).e], an index" "$SWU - $SPI" 'var b: i64[4]; y = b[(h).e];'
sp "SP19 a range bound 0..(h).e" "$SWU - $SPI" 'for i in 0..(h).e { y = 1; }'
sp "SP20 match (h).e { .. }" "$SWU - $SPI" 'match (h).e { 3 => { y = 1; } _ => { y = 2; } }'
sp "SP21 a for condition" "$SWU - $SPI" 'for (var i = 0; (h).e; i = i + 1) { y = 1; }'
sp "SP22 return (h).e; from an : i64 fn" "$SWR - $SPI" 'return (h).e;'
sp "SP23 Ok((h).e), a variant's payload" "a struct value cannot be a variant's payload - $SPI, passed to 'Ok'" 'var tg, vl = Ok((h).e);'
sp "SP24 a for step y = (h).e" "cannot assign 'y' from $SPV" 'for (var i = 0; i < 1; y = (h).e) { i = 1; }'
refuse "SP25 at top level: take((gh).e)" "$SWP - '(gh)\.e' is the struct 'E', passed to parameter 'x' of 'take'" "$SPS"'var r0 = take((gh).e);
syscall(60, r0);
' one
refuse "SP26 after the first top-level statement" "cannot initialise 'GZ: i64' from '(gh)\.e', which is the struct 'E'" "$SPS"'syscall(1, 1, "", 0);
var GZ: i64 = (gh).e;
syscall(60, GZ);
' one
refuse_at "SP27 the declaration zone: var GZ: i32 = (gh).e;" "27:15: cannot initialise 'GZ: i32' from '(gh).e', which is the struct 'E' - declare 'GZ: E' or bind a field" "$SPS"'var GZ: i32 = (gh).e;
syscall(60, GZ);
'
sp "SP28 a by-value parameter's field (hp).e" "cannot assign 'y' from '(hp)\.e', which is the struct 'E'" 'y = (hp).e;'
# 6.8.0 (D2): a known `&f` callee's argument is f(..)'s, so its integer parameter refuses it as `w(2, (h).e)` does (it was
# SPK9 through T1, 42: the word, by w's declaration; indirect_call_args_checked.sh F)
sp "SP29 callptr(&w, 2, (h).e), a known callee's i64 parameter (6.8.0, D2)" "$SWP - $SPI, passed to parameter 'x' of 'w'" 'y = callptr(&w, 2, (h).e);'
# SPH — each head the refusal types, by seven readers: a name (`_asa_sval`), a typed declaration before the value is
# parsed (`_svin_val`), a field store (`_dsr_val`), an i64 argument (`_ssc_arg`), a condition (`_sop_rchk`), a return
# before the value is parsed (`_ssc_tok`), a variant's payload (`_ssc_vpay`).
sph() {  # $1 the value as written
    q=$(printf '%s' "$1" | sed 's/[][\.*^$]/\\&/g')
    sp "SPH y = $1" "cannot assign 'y' from '$q', which is the struct 'E'" "y = $1;"
    sp "SPH var z: i64 = $1" "cannot initialise 'z: i64' from '$q', which is the struct 'E'" "var z: i64 = $1;"
    sp "SPH w.n = $1" "cannot assign 'w\.n: i64' from '$q', which is the struct 'E'" "var w = W2 { 1, 0 }; w.n = $1;"
    sp "SPH take($1)" "$SWP - '$q' is the struct 'E', passed to parameter 'x' of 'take'" "y = take($1);"
    sp "SPH if ($1)" "$SWU - '$q' is the struct 'E'" "if ($1) { y = 1; }"
    sp "SPH return $1" "$SWR - '$q' is the struct 'E'" "return $1;"
    sp "SPH Ok($1)" "a struct value cannot be a variant's payload - '$q' is the struct 'E', passed to 'Ok'" "var tg, vl = Ok($1);"
}
sph '(h).e'
sph '(ph).e'
sph '(*ph).e'
sph '(mk()).e'
sph '((h)).e'
sph '(o.h).e'
sph '(o).h.e'
sph '(hp).e'
sph '(gh).e'
sph '(hh).e'
sph '(ph + 1).e'
sph '(**pph).e'
sph '(h.me()).e'
sph '(callptr(&mk)).e'
sph '(h + h).e'
sph '(*(&h)).e'
sph '((h + h).me()).e'
sp "SPU1 take((h).u), an inline union enum field" "$SWP - '(h)\.u' is the struct 'U', passed to parameter 'x' of 'take'" 'y = take((h).u);'
sp "SPU2 y = (h).u;" "cannot assign 'y' from '(h)\.u', which is the struct 'U'" 'y = (h).u;'
sp "SP8 Ok((h).o), an 8-byte struct, at every size (6.7.21's D6)" "a struct value cannot be a variant's payload - '(h)\.o' is the struct 'S8', passed to 'Ok'" 'var tg, vl = Ok((h).o);'
# SPN — a pointer parameter refused the field in its own words through 6.7.24 and still does: green before (a regression row)
sp "SPN tp((h).e), a *i64 parameter (unchanged)" "cannot pass 'e' to a parameter that is not a pointer to its struct type in a call to 'tp'" 'y = tp((h).e);'
sp "SPN tpe((h).e), a **E parameter (unchanged)" "cannot pass 'e' to a parameter that is not a pointer to its struct type in a call to 'tpe'" 'y = tpe((h).e);'
# SPN3 / SPN4 — a handle's `+` is pointer arithmetic, no struct: the parse's own refusal alone, also where the slot judges
# before the value is parsed (`_ssv_lty` reads a name's struct only when it is inline: `_hl_amp_sid`)
sp "SPN3 var z: i64 = (hh + hh).e; a handle's +" "a field is read only from a struct value - the value in these parentheses is not a struct" 'var z: i64 = (hh + hh).e;'
sp "SPN4 return (hh + hh).e;" "a field is read only from a struct value - the value in these parentheses is not a struct" 'return (hh + hh).e;'
spk() {  # $1 label  $2 the statements in g (y the result)  $3 the exit
    accept "$1" "$SPS$SPF$2$SPE" "$3" "syscall(60, $3);"
}
spk "SPK1 (h).w, a word field" 'y = take((h).w);' 16
spk "SPK2 (h).e.t, a field of the field" 'y = (h).e.t + take((h).e.p);' 41
spk "SPK3 (h).o, 8 bytes, its word" 'y = (h).o; y = y + take((h).o);' 40
spk "SPK4 var e: E = (h).e;" 'var e: E = (h).e; y = e.t + e.p;' 41
spk "SPK5 e = (h).e; into an E" 'var e: E; e.t = 0; e.p = 0; e = (h).e; y = e.t + e.p;' 41
spk "SPK6 by-value and *E arguments" 'y = fe(1, (h).e) + fpe(1, (h).e) - 42;' 42
spk "SPK7 (h).e + (h).e, (h).e.sum()" 'var r = (h).e + (h).e; y = r.t + r.p + (h).e.sum() - 41;' 82
spk "SPK8 a field store, a literal's element" 'var a: H2; a.k = 0; a.e = (h).e; var b = H2 { 1, (h).e }; y = a.e.t + b.e.p + b.k;' 42
spk "SPK10 (h + h).e, (*(&h)).e where an E is taken" 'var a: E = (h + h).e; y = fe(0, (*(&h)).e) + a.p;' 42
spk "SPK11 (h).pe, a *E field, its word" 'var ee: E; ee.t = 7; h.pe = &ee; y = (h).pe.t + take((h).pe) - take(&ee);' 7
# SPC (6.8.0, met beside D1) — THE SAME FIELD OF A KNOWN `&f` CALL SPELLED `callptr`. `fncall0(&mk).e` was refused in
# each slot (a name heads its chain: `_ssv_fld`, `_hl_pchain`'s 6.7.16 known-callee arm) and `callptr(&mk).e` in none:
# `callptr` is a keyword token, so `_ssv_at` read no chain from it and the field's first word went on (`y = 40`). Its
# `t == 137` arm reads it as the name's (D106's words, D111's). RED on 41eadfa8a: SPC1-SPC4, SPCX x3.
sp "SPC1 y = callptr(&mk).e;" "cannot assign 'y' from 'callptr(&mk)\.e', which is the struct 'E'" 'y = callptr(&mk).e;'
sp "SPC2 var z: i64 = callptr(&mk).e;" "cannot initialise 'z: i64' from 'callptr(&mk)\.e', which is the struct 'E'" 'var z: i64 = callptr(&mk).e;'
sp "SPC3 take(callptr(&mk).e)" "$SWP - 'callptr(&mk)\.e' is the struct 'E', passed to parameter 'x' of 'take'" 'y = take(callptr(&mk).e);'
sp "SPC4 return callptr(&mk).e;" "$SWR - 'callptr(&mk)\.e' is the struct 'E'" 'return callptr(&mk).e;'
sp "SPC5 y = fncall0(&mk).e; (as through 6.7.24: a regression row)" "cannot assign 'y' from 'fncall0(&mk)\.e', which is the struct 'E'" 'y = fncall0(&mk).e;'
spk "SPCK callptr(&mk).e.t, callptr(&mk).w, var e: E = callptr(&mk).e" 'var e: E = callptr(&mk).e; y = e.p + callptr(&mk).e.t + take(callptr(&mk).w) - 1;' 42

echo "=== 6.8.0 (a11): a whole operator struct result over 8 B is refused where a method's is ==="
# AGENT DEFAULT a11 (6.8.0's; the staged find 2026-12-20-a-whole-operator-struct-result-in-a-condition-or-return-keeps-its-
# first-word.md): 6.7.17's D111 judged a struct value or call in the word slots by FACTOR (`_sop_rchk`) and a `return` by
# its tokens (`_ssc_tok`), so `if (h.me())` and `if ((h + h))` were refused and `if (h + h)` with `fn H_add(..): H` (24 B)
# took the result's first word in silence: no factor spans an operator's whole result, and the tokens typed none. Now
# `_sop_lchk`'s caller judges the whole expression where no operator continues it (`_sop_xchk`: an operator applied last,
# its record `_dsr_rec`, `_sop_ctx`'s slot, or a scalar fn's whole `return` value, `_sop_xret`), in D111's words naming
# the operator's fn. SO0 / SO0b the find's two repros verbatim (42 through 6.7.24); SO1-SO22 each slot where
# `h.me()` is refused (`if`, `while`, `elif`, `switch`, an if-expression's and a `for` condition, an index read and
# store, both range bounds, `match`, `return` / `return (..)` from `: i64` and `: f64`, `syscall` / `store64` /
# `load64`, a closure, a generic's instance, top level at 16 B); SOH twelve operator shapes by four readers; SOK what keeps
# its meaning (8 B, a `: *Q` operator fn's pointer, a struct destination, a field of the result, word arithmetic after an
# integer operand, `!` of it); SOX SO0 / SO0b / SO6 / SO15 on aarch64 / cx / PE. (the tree before it: the lane's head
# bb41cf133 with this gate laid over it; each mutant: its `# mutant:` line in this header, programs/dev/mutate.cyr;
# 2026-12-20:)
#   M-SO1 the tree before it (bb41cf133)                -> RED 84: SO0 SO0b SO1-SO22 (compiled), SOH x48, SOX x12
#   M-SO2 `_sop_lchk` routing no expression's end      -> RED 84: every row M-SO1 names (the return arm is reached
#                                                         through it)
#   M-SO3 `_sop_xchk` without its return arm            -> RED 20: SO0b SO12-SO14 SO20, SOH x12 (return), SOX SO0b x3
#   M-SO4 `_sop_xret` reading no wrapping parentheses   -> RED 1: SO13 (`return (h + h);`)
#   M-SO5 `_sop_xchk` without its builtin arm (kind 3)  -> RED 19: SO15-SO17 SO22, SOH x12 (store64), SOX SO15 x3
SOS='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct H { a: i64; b: i64; c: i64; }
struct P { a: i64; b: i64; }
struct S8 { v: i64; }
struct Q { a: i64; b: i64; c: i64; }
struct B<T> { a: T; b: T; c: T; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
fn H_sub(x: H, y: H): H { var r: H; r.a = x.a - y.a + 42; r.b = 0; r.c = 0; return r; }
fn H_mul(x: H, y: H): H { var r: H; r.a = x.a * 2; r.b = 0; r.c = 0; return r; }
fn H_div(x: H, y: H): H { var r: H; r.a = 42; r.b = 0; r.c = 0; return r; }
fn P_add(x: P, y: P): P { var r: P; r.a = x.a + y.a; r.b = 0; return r; }
fn S8_add(x: S8, y: S8): S8 { var r: S8; r.v = x.v + y.v; return r; }
var gq = Q { 0, 0, 0 };
fn Q_add(x: Q, y: Q): *Q { gq.a = x.a + y.a; return &gq; }
fn B_add<T>(x: B<T>, y: B<T>): B<T> { var r: B<T>; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
impl H { fn me(self): H { return self; } }
fn mk(): H { var r: H; r.a = 21; r.b = 0; r.c = 0; return r; }
fn gi<T>(x: T): i64 { if (x + x) { return 1; } return 0; }
fn gr<T>(x: T): i64 { return x + x; }
var gp = P { 21, 0 };
'
SOF='fn g(hp: H): i64 {
var h: H; h.a = 21; h.b = 0; h.c = 0; var p: P; p.a = 21; p.b = 0; var s: S8; s.v = 21; var bb: B<i64>; bb.a = 21; bb.b = 0; bb.c = 0; var y = 0; var x = 0;
'
SOE='
return y; }
fn main(): i64 { alloc_init(); var h: H; h.a = 21; h.b = 0; h.c = 0; return g(h); }
syscall(60, main());
'
SO0S='struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
impl H { fn me(self): H { return self; } }
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; if (h + h) { return h.a + h.a; } return 1; }
syscall(60, main());
'
SO0B='struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
fn f(h: H): i64 { return h + h; }
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; return f(h); }
syscall(60, main());
'
SOA="'H_add' returns the struct 'H'"
refuse_at "SO0 the find's repro verbatim: if (h + h)" "4:60: $SWU - $SOA" "$SO0S"
refuse_at "SO0b the find's repro verbatim: return h + h; from : i64" "3:26: $SWR - $SOA" "$SO0B"
so() {  # $1 label  $2 the message  $3 the statements in g
    refuse "$1" "$2" "$SOS$SOF$3$SOE" one
}
so "SO1 if (h + h)" "$SWU - $SOA" 'if (h + h) { y = 1; }'
so "SO2 while (h + h)" "$SWU - $SOA" 'while (h + h) { y = 1; break; }'
so "SO3 elif (h + h)" "$SWU - $SOA" 'if (y == 1) { y = 3; } elif (h + h) { y = 1; }'
so "SO4 switch (h + h)" "$SWU - $SOA" 'switch (h + h) { case 42: y = 1; break; default: y = 2; }'
so "SO5 an if-expression's condition" "$SWU - $SOA" 'y = if (h + h) { 1 } else { 2 };'
so "SO6 b[h + h], an index" "$SWU - $SOA" 'var b: i64[64]; y = b[h + h];'
so "SO7 b[h + h] = 1, a store's index" "$SWU - $SOA" 'var b: i64[64]; b[h + h] = 1;'
so "SO8 a range's end 0..h + h" "$SWU - $SOA" 'for i in 0..h + h { y = 1; }'
so "SO9 a range's start h + h..50" "$SWU - $SOA" 'for i in h + h..50 { y = 1; }'
so "SO10 match h + h { .. }" "$SWU - $SOA" 'match h + h { 42 => { y = 1; } _ => { y = 2; } }'
so "SO11 a for condition" "$SWU - $SOA" 'for (var i = 0; h + h; i = i + 1) { y = 1; break; }'
so "SO12 return h + h; from an : i64 fn" "$SWR - $SOA" 'return h + h;'
so "SO13 return (h + h);" "$SWR - $SOA" 'return (h + h);'
refuse "SO14 return h + h; from an : f64 fn" "a struct value cannot be returned as f64 - $SOA" "$SOS"'fn f(h: H): f64 { return h + h; }
fn main(): i64 { return 0; }
syscall(60, main());
' one
so "SO15 syscall(39, h + h)" "$SWP - $SOA, passed to 'syscall'" 'if (y == 1) { y = syscall(39, h + h); }'
so "SO16 store64(&x, h + h)" "$SWP - $SOA, passed to 'store64'" 'store64(&x, h + h);'
so "SO17 load64(h + h)" "$SWP - $SOA, passed to 'load64'" 'if (y == 1) { y = load64(h + h); }'
so "SO18 a closure's condition" "$SWU - $SOA" 'var cl = || { if (h + h) { return 1; } return 0; }; y = fncall0(cl);'
refuse "SO19 a generic's instance at H: if (x + x)" "$SWU - $SOA" "$SOS$SOF"'y = gi(h);'"$SOE" one
refuse "SO20 a generic's instance at H: return x + x;" "$SWR - $SOA" "$SOS$SOF"'y = gr(h);'"$SOE" one
refuse "SO21 top level, 16 B: if (gp + gp)" "$SWU - 'P_add' returns the struct 'P'" "$SOS"'var y = 0;
if (gp + gp) { y = 1; }
syscall(60, y);
' one
refuse "SO22 top level, 16 B: syscall(60, gp + gp)" "$SWP - 'P_add' returns the struct 'P', passed to 'syscall'" "$SOS"'syscall(60, gp + gp);
' one
# SOH — each operator shape by four readers: a condition and an index (`_sop_xchk`), a return (`_sop_xret`), a builtin's
# argument (`_sop_xchk`, kind 2)
soh() {  # $1 the value as written  $2 the operator's fn  $3 its struct
    sm="'$2' returns the struct '$3'"
    so "SOH if ($1)" "$SWU - $sm" "if ($1) { y = 1; }"
    so "SOH b[$1]" "$SWU - $sm" "var b: i64[64]; y = b[$1];"
    so "SOH return $1" "$SWR - $sm" "return $1;"
    so "SOH store64(&x, $1)" "$SWP - $sm, passed to 'store64'" "store64(&x, $1);"
}
soh 'h - h' H_sub H
soh 'h * h' H_mul H
soh 'h / h' H_div H
soh 'h + h + h' H_add H
soh 'h.me() + h' H_add H
soh '(h) + (h)' H_add H
soh 'mk() + h' H_add H
soh '(h + h) * h' H_mul H
soh 'h + (h + h)' H_add H
soh 'hp + hp' H_add H
soh 'p + p' P_add P
soh 'bb + bb' B_add B
sok() {  # $1 label  $2 the statements in g (y the result)  $3 the exit
    accept "$1" "$SOS$SOF$2$SOE" "$3" "syscall(60, $3);"
}
sok "SOK1 an 8-byte result: its word in if / an index" 'if (s + s) { y = 1; } var b: i64[64]; b[42] = 5; y = y + b[s + s];' 6
accept "SOK2 an 8-byte result: return s + s;" "$SOS"'fn rs(s: S8): i64 { return s + s; }
'"$SOF"'y = rs(s);'"$SOE" 42 'syscall(60, 42);'
sok "SOK3 a struct destination" 'var r: H = h + h; if (r.a == 42) { y = 1; } r = h - h; y = y + r.a;' 43
sok "SOK4 a : *Q operator fn's pointer" 'var q: Q; q.a = 21; q.b = 0; q.c = 0; if (q + q) { y = 2; } var pq: *Q = q + q; y = y + pq.a;' 44
sok "SOK5 a field of the result" 'if ((h + h).a == 42) { y = 1; } var b: i64[64]; b[42] = 4; y = y + b[(h + h).a];' 5
sok "SOK6 after an integer operand, under !: word arithmetic" 'x = 1 + h + h; if (x == 43) { y = 1; } y = y + 6; if (!(h + h)) { y = 9; }' 7

# TV (6.7.16, the user's D102, 2026-10-20; issues/archived/2026-10-20-generic-untyped-local-from-type-parameter-value-refused.md)
# — AN UNTYPED `var y = x;` HOLDING A VALUE OF T TAKES T'S TYPE IN EACH INSTANCE. The stub scan saw no T-typed name in y,
# so the i64 base parsed `y.b` at the definition: the filed repro (TV0) was rc 1, "no struct type in scope for 'y'",
# though valid at T = Q, and `y = mkp();` on it had 6.7.15's D33 words. y is now a T-typed name (`_gs_uvar` /
# `_gs_vkind`, parse/fn/def.cyr) — from x, wrapped, another untyped var, a generic call's `: U` / `: G<..U..>` result bound
# to such a value, a carrier `b: Box<T>` by value — so its struct uses make the generic a stub, refused at a scalar call
# with the stub's note (TV1-TV5), compiled when never called (TV6), and a bounded `y.show()` is a bounded site
# (`_bnr_uvar`; tests/tcyr/crossos/generic_struct_only_lines.tcyr V1-V15 run the struct instances on every backend). A
# `*T` source and `x + 1` stay untyped, as the instance types them (TV7, TV8). A bounded `y.show()` / `z.show()` (z =
# `id(x)`) calls the bound's impl at i64 (TV9) and at Pt (TV9p); with no `impl Show for i64` the bound's refusal (TV9n).
# TVX: TV1 / TV2 on aarch64 / cx / PE.
# (a scratch copy of the tree with the one change, its 2-stage cycc, this gate run from it with CYCC=:)
#   MTV1 the tree before D102 (7fd3db958)                -> RED 17: TV0 TV6 TV9 (refused at the definition), TV1-TV5
#                                                         TV1n TV2n TV5n ("no struct type", D33's words), TVX TV1 TV2 x3
#   MTV2 `_gs_uvar` adding nothing                      -> RED 10: TV0 TV1 TV1n TV3 TV4 TV5 TV5n, TVX TV1 x3
#   MTV3 `_gs_dst_tp` without its untyped-var arm       -> RED 5: TV2 TV2n (D33's words), TVX TV2 x3
#   MTV4 `_bnr_uvar` recording nothing                  -> RED 1: TV9 (refused as a stub at i64)
#   MTV5 `_gs_vcall` answering 0 (no generic call)      -> RED 2: TV3, TV9 (`z = id(x)`: refused at the definition)
echo "=== an untyped var y = x; holding a value of T takes T's type in each instance (6.7.16, the user's D102) ==="
TV0='include "lib/syscalls.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var y = x; return y.b; }
fn main(): i64 { var q = Q { 3, 4 }; return g(q); }
syscall(60, main());
'
accept "TV0 the filed repro verbatim: 4" "$TV0" 4 'syscall(60, 4);'
TVH='include "lib/syscalls.cyr"
struct Q { a; b; }
struct Box<T> { v: T; n; }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn id<T>(v: T): T { return v; }
fn vb<T>(x: T): i64 { return x.b; }
'
TV1="$TVH"'fn g<T>(x: T): i64 { var y = x; return y.b; }
fn main(): i64 { return g(5); }
syscall(60, main());
'
TV2="$TVH"'fn g<T>(x: T): i64 { var y = x; y = mkp(); return 9; }
fn main(): i64 { return g(5); }
syscall(60, main());
'
# $1 label  $2 the note's text (after "note: <source>:")
tv_note() {
    if grep -qF "  note: <source>:$2" "$D/r.err"; then printf '  ok(refused): %-28s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %-34s %s\n' "$1" "$(grep '^  note' "$D/r.err" | head -1)"; fail=$((fail+1)); fi
}
refuse "TV1 g(5): y.b, y = x's" "$TGM" "$TV1" one
tv_note "TV1n the note names 7:40" "7:40: 'g' takes a field of a value typed by its type parameter"
refuse "TV2 g(5): y = mkp(), y = x's (D1)" "$TGM" "$TV2" one
tv_note "TV2n the note names 7:33" "7:33: 'g' stores a struct result over 8 bytes in 'y', typed by its type parameter"
refuse "TV3 g(5): var y = id(x); y.b" "$TGM" "$TVH"'fn g<T>(x: T): i64 { var y = id(x); return y.b; }
fn main(): i64 { return g(5); }
syscall(60, main());
' one
refuse "TV4 g(bx), Box<i64>: var y = b; y.v.b" "$TGM" "$TVH"'fn g<T>(b: Box<T>): i64 { var y = b; return y.v.b; }
fn main(): i64 { var bx: Box<i64>; bx.v = 1; return g(bx); }
syscall(60, main());
' one
refuse "TV5 g(5): y forwarded to a stub" "$TGM" "$TVH"'fn g<T>(x: T): i64 { var y = x; return vb(y); }
fn main(): i64 { return g(5); }
syscall(60, main());
' one
tv_note "TV5n the forward's note" "7:40: 'g' forwards its type parameter to 'vb'"
accept "TV6 never called: compiles" "$TVH"'fn g<T>(x: T): i64 { var y = x; y = mkp(); return y.b; }
fn main(): i64 { return 0; }
syscall(60, main());
' 0 'syscall(60, 0);'
refuse_at "TV7 var y = p; (p: *T): untyped" "7:44: $SN 'y'$SA" "$TVH"'fn g<T>(p: *T): i64 { var y = p; return y.b; }
fn main(): i64 { return 0; }
syscall(60, main());
'
refuse_at "TV8 var y = x + 1;: untyped" "7:47: $SN 'y'$SA" "$TVH"'fn g<T>(x: T): i64 { var y = x + 1; return y.b; }
fn main(): i64 { return 0; }
syscall(60, main());
'
TV9H='include "lib/syscalls.cyr"
struct Pt { x; y; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
fn id<T>(v: T): T { return v; }
fn g<T: Show>(x: T): i64 { var y = x; var z = id(x); return y.show() + z.show(); }
'
accept "TV9 bounded y.show() at i64: impl Show for i64" "$TV9H"'impl Show for i64 { fn show(self): i64 { return self + 100; } }
fn main(): i64 { return g(5); }
syscall(60, main());
' 210 'syscall(60, 210);'
accept "TV9p bounded y.show() at Pt" "$TV9H"'fn main(): i64 { var p = Pt { 3, 4 }; return g(p); }
syscall(60, main());
' 68 'syscall(60, 68);'
refuse "TV9n bounded, no impl Show for i64: the bound's" "does not implement trait 'Show'" "$TV9H"'fn main(): i64 { return g(5); }
syscall(60, main());
' one
# TV10-TV10s (the f16b review of D102, 2026-10-21): neither a chain of untyped copies nor a nest of generic calls is cut
# short — y takes T's type at any length, as each instance types it. `_gs_vkind` had one 8-level budget for both, so a
# 10-copy chain (TV10), a chain of 9 mixing copies and `id(..)` (TV10b) and `id(..)` 9 deep (TV10c) stayed untyped:
# "no struct type in scope for 'y10'" at the definition at T = Q (tests/tcyr/crossos/generic_struct_only_lines.tcyr
# V16-V18 run them), and at 5 instead of the stub's refusal. A declaration whose own initializer holds the use is no T
# value, and the walk ends there (TV10s: `var z = z;`, the undefined name alone — 6.7.17: z, its refused initializer's,
# stands down at `z.b`, issues/archived/2026-10-21-refused-source-cascades-or-names-the-wrong-error.md; it was two errors).
#   MTV6 the lane head before the fix (0ae54834c)           -> RED 11: TV10 TV10n TV10b TV10bn TV10c, TVX TV10 TV10b x3
#   MTV7 `_gs_vkind` without the `e > u` guard              -> TV10s never ends (the walk re-reads `var z = z;`)
TV10="$TVH"'fn g<T>(x: T): i64 { var y1 = x; var y2 = y1; var y3 = y2; var y4 = y3; var y5 = y4; var y6 = y5; var y7 = y6; var y8 = y7; var y9 = y8; var y10 = y9; return y10.b; }
fn main(): i64 { return g(5); }
syscall(60, main());
'
TV10b="$TVH"'fn g<T>(x: T): i64 { var a = x; var b = id(a); var c = b; var d = id(c); var e = d; var f = id(e); var h = f; var i = id(h); var j = i; return j.b; }
fn main(): i64 { return g(5); }
syscall(60, main());
'
refuse "TV10 g(5): a 10-copy chain's y10.b" "$TGM" "$TV10" one
tv_note "TV10n the note names 7:159" "7:159: 'g' takes a field of a value typed by its type parameter"
refuse "TV10b g(5): copies and id() mixed, 9" "$TGM" "$TV10b" one
tv_note "TV10bn the note names 7:144" "7:144: 'g' takes a field of a value typed by its type parameter"
refuse "TV10c g(5): id(..) nested 9 deep" "$TGM" "$TVH"'fn g<T>(x: T): i64 { var y = id(id(id(id(id(id(id(id(id(x))))))))); return y.b; }
fn main(): i64 { return g(5); }
syscall(60, main());
' one
refuse_at "TV10s var z = z; ends: the one error" "7:30: undefined variable 'z' (missing include or enum?)" "$TVH"'fn g<T>(x: T): i64 { var z = z; return z.b; }
fn main(): i64 { return 0; }
syscall(60, main());
'
# TV11-TV11l (the f16b review of D102, 2026-10-21): a name a closure parameter, a for-in variable or a destructure's
# later name rebinds is not the T value. `_tok_name_decl` reads only `var NAME` and the fn's own parameters, so D102's
# readers reached g's `x: T` past `|x|`, `for x in` and `var q, x = two();` (and `idp(p)` past `|p|`, `first(b)` past
# `|b|`): y counted as T-typed, so a never-called g compiled (TV11, the review's repro verbatim, and TV11c-TV11f; each
# refused at the definition before D102), `g(5)` named a field of a T value in its note (TV11b), and a bounded
# `y.show()` called the bound's impl on the word — SIGSEGV at T = Pt (TV11g-TV11i). Each is again the no-struct line at
# the definition (`_gs_rebound`, parse/fn/def.cyr); the same name read after the closure, after the loop, or after a
# block holding the destructure is the T value (TV11j-TV11l; generic_struct_only_lines.tcyr V19-V21 on every backend).
#   MTV8 the tree before this fix (d458f47dc)               -> RED 9: TV11 TV11b-TV11i (TV11g-TV11i: rc 0, exit 139)
#   MTV9 `_gs_rebound` without its for-in / destructure arms -> RED 4: TV11e TV11f TV11h TV11i
TVR='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
struct Box<T> { v: T; n; }
fn idp<T>(p: *T): T { var r: T = *p; return r; }
fn first<T>(b: Box<T>): T { var r: T = b.v; return r; }
fn two(): (i64, i64) { return (1, 2); }
'
TVM='fn main(): i64 { return 0; }
syscall(60, main());
'
refuse_at "TV11 |x| { var y = x; y.b }: the repro" "4:57: $SN 'y'$SA" 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var f = |x| { var y = x; return y.b; }; return fncall1(f, 5); }
fn main(): i64 { return 0; }'
refuse_at "TV11b g(5): the no-struct line, no stub" "4:57: $SN 'y'$SA" 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var f = |x| { var y = x; return y.b; }; return fncall1(f, 5); }
fn main(): i64 { return g(5); }
syscall(60, main());
'
refuse_at "TV11c |p| { var y = idp(p); }" "8:63: $SN 'y'$SA" "$TVR"'fn g<T>(p: *T): i64 { var f = |p| { var y = idp(p); return y.b; }; return fncall1(f, 5); }
'"$TVM"
refuse_at "TV11d |b| { var y = first(b); }" "8:69: $SN 'y'$SA" "$TVR"'fn g<T>(b: Box<T>): i64 { var f = |b| { var y = first(b); return y.b; }; return fncall1(f, 5); }
'"$TVM"
refuse_at "TV11e for x in 0..3 { var y = x; }" "8:71: $SN 'y'$SA" "$TVR"'fn g<T>(x: T): i64 { var s = 0; for x in 0..3 { var y = x; s = s + y.b; } return s; }
'"$TVM"
refuse_at "TV11f { var q, x = two(); var y = x; }" "8:64: $SN 'y'$SA" "$TVR"'fn g<T>(x: T): i64 { { var q, x = two(); var y = x; return y.b + q; } }
'"$TVM"
TVB='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Show for i64 { fn show(self): i64 { return self + 100; } }
fn two(): (i64, i64) { return (1, 2); }
'
TVBM='fn main(): i64 { var p = Pt { 2, 4 }; return g(p); }
syscall(60, main());
'
refuse_at "TV11g bounded |x| y.show() at Pt" "8:66: $SN 'y'$SM" "$TVB"'fn g<T: Show>(x: T): i64 { var f = |x| { var y = x; return y.show(); }; return fncall1(f, 5); }
'"$TVBM"
refuse_at "TV11h bounded for x in: y.show() at Pt" "8:80: $SN 'y'$SM" "$TVB"'fn g<T: Show>(x: T): i64 { var s = 0; for x in 0..2 { var y = x; s = s + y.show(); } return s; }
'"$TVBM"
refuse_at "TV11i bounded var q, x: y.show() at Pt" "8:72: $SN 'y'$SM" "$TVB"'fn g<T: Show>(x: T): i64 { { var q, x = two(); var y = x; return y.show() + q; } }
'"$TVBM"
TVQM='fn main(): i64 { var q = Q { 3, 4 }; return g(q); }
syscall(60, main());
'
accept "TV11j |x| closed before var y = x;: x's" "$TVR"'fn g<T>(x: T): i64 { var f = |x| { return x + 1; }; var y = x; return y.b + fncall1(f, 1); }
'"$TVQM" 6 'syscall(60, 6);'
accept "TV11k for x in, then var y = x;: x's" "$TVR"'fn g<T>(x: T): i64 { var s = 0; for x in 0..3 { s = s + x; } var y = x; return y.b + s; }
'"$TVQM" 7 'syscall(60, 7);'
accept "TV11l var q, x in a closed block: x's" "$TVR"'fn g<T>(x: T): i64 { var r = 0; if (r == 0) { var q, x = two(); r = q + x; } var y = x; return y.b + r; }
'"$TVQM" 7 'syscall(60, 7);'

# RB (6.7.17, the user's D1, 2026-10-22; issues/2026-10-21-generic-tparam-name-rebound-by-closure-param-forin-destructure-
# read-as-t-sigsegv.md) — A NAME A CLOSURE PARAMETER, A FOR-IN VARIABLE OR A DESTRUCTURE'S LATER NAME REBINDS IS ITS OWN,
# UNTYPED, AS A PLAIN FN READS IT — g's own `x: T` too, not only D102's `var y = x;` (TV11). The scans' name tables
# (`_gsn`, `_gcr`, `_bnr_tab`) and `_tok_name_decl`'s readers had no scope for them, so in `fn g<T: Show>(x: T)` a
# closure's `|x| { return x.show(); }`, `for x in 0..2 { .. x.show() .. }` and `var q, x = two(); x.show()` were bounded
# sites of g's x: rc 0, SIGSEGV at T = Pt (RB0-RB2, the filed repros), `g(7)` exit 105 (RB3); and `x.b`, `x = mkp();`,
# `return &n;`, `p[0] = mkp();`, a forward into a stub, a carrier's `b.v.b` / `gx(b)` on the rebound name made the generic
# a stub — compiled never called (RB4-RB14; RB16 / RB16b a rebound struct receiver `|p| p.pick(t)` / `p.mk()` read as
# g's `p: P`), refused at a scalar call with a note blaming T. Each is now the plain fn's
# refusal at the definition (`_gsn_live`, `_gcr_live`, `_gs_rebound_at`, parse/fn/def.cyr). The rebinding's own reach
# is the parser's: a range's end bound reads the loop variable (RB15-RB15c), a destructure's right-hand side the enclosing
# name (RBK6, which the new readers had refused), a range's start bound the enclosing one (RBK7). Controls RBK1-RBK5:
# g's own x after a rebinding closes, a captured T value in a closure, a carrier after `|b|` (RBK8: a captured `p`) — unchanged
# (tests/tcyr/crossos/generic_struct_only_lines.tcyr V22-V28 run them on every backend). RBX: RB0 RB1 RB2 RB4 on
# aarch64 / cx / PE. (trait_bounds_checked.sh RB: a bounded site on a rebound receiver is no site.)
# (a scratch copy of the tree with the one change, its 2-stage cycc, this gate run from it with CYCC=:)
#   MRB1 the tree before (e65604d5d)                         -> RED 32: RB0-RB3 (rc 0, exit 139 / 105), RB4 RB4b RB5
#                                                             RB6-RB14 RB15b RB15c RB16 RB16b (compiled, or the stub's words; RB15
#                                                             was refused: `..x` read as a field name), RBX x3 (12)
#   MRB2 `_bnd_sites` without its rebound test               -> RED 13: RB0-RB3, RBX RB0 RB1 RB2 x3 (rc 0)
#   MRB3 `_gsn_live` = `_gsn_has` (the T-name table by name)  -> RED 13: RB3 RB4 RB4b RB5 RB6 RB8 RB13 RB14 RB15b RB15c,
#                                                             RBX RB4 x3
#   MRB4 `_gs_mvar_holds` reading its right-hand side        -> RED 2: RBK6 RBK6n
#   MRB5 `_gs_forin_holds` without its end-bound arm          -> RED 2: RB15b RB15c
#   MRB6 `_bnd_fsite` without its rebound test               -> GREEN here (its refusal is the base parse's either way);
#                                                             RED in trait_bounds_checked.sh RB4 (the contract's words)
#   MRB7 `_gs_recv_sid` without its rebound test             -> RED 2: RB16 RB16b (compiled: the stub)
echo "=== a name a closure's parameter, a for-in variable or a destructure rebinds is untyped (6.7.17, the user's D1) ==="
RB0='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Show for i64 { fn show(self): i64 { return self + 100; } }
fn g<T: Show>(x: T): i64 { var f = |x| { return x.show(); }; return fncall1(f, 5); }
fn main(): i64 { var p = Pt { 2, 4 }; return g(p); }
syscall(60, main());
'
RBI='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Show for i64 { fn show(self): i64 { return self + 100; } }
'
RBPM='fn main(): i64 { var p = Pt { 2, 4 }; return g(p); }
syscall(60, main());
'
RB1="$RBI"'fn g<T: Show>(x: T): i64 { var s = 0; for x in 0..2 { s = s + x.show(); } return s; }
'"$RBPM"
RB2="$RBI"'fn two(): (i64, i64) { return (1, 2); }
fn g<T: Show>(x: T): i64 { { var q, x = two(); return x.show() + q; } }
'"$RBPM"
RB4='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var f = |x| { return x.b; }; return fncall1(f, 5); }
fn main(): i64 { return 0; }
syscall(60, main());
'
refuse_at "RB0 the filed repro: |x| x.show() at Pt" "7:55: $SN 'x'$SM" "$RB0"
refuse_at "RB1 the filed for x in: x.show() at Pt" "7:69: $SN 'x'$SM" "$RB1"
refuse_at "RB2 the filed var q, x (in a block, 6.8.2): x.show() at Pt" "8:61: $SN 'x'$SM" "$RB2"
refuse_at "RB3 g(7): exit 105 before" "7:55: $SN 'x'$SM" "$RBI"'fn g<T: Show>(x: T): i64 { var f = |x| { return x.show(); }; return fncall1(f, 5); }
fn main(): i64 { return g(7); }
syscall(60, main());
'
refuse_at "RB4 the review's |x| x.b, never called" "4:46: $SN 'x'$SA" "$RB4"
refuse_at "RB4b ... g(5): no stub, no T note" "4:46: $SN 'x'$SA" 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var f = |x| { return x.b; }; return fncall1(f, 5); }
fn main(): i64 { return g(5); }
syscall(60, main());
'
refuse_at "RB5 for x in 0..3 { x.b }, never called" "4:60: $SN 'x'$SA" 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
fn g<T>(x: T): i64 { var s = 0; for x in 0..3 { s = s + x.b; } return s; }
fn main(): i64 { return 0; }
syscall(60, main());
'
RBH='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct S8 { a; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Show for i64 { fn show(self): i64 { return self + 100; } }
fn mkp(): Q { var q: Q; q.a = 333; q.b = 444; return q; }
fn vb<T>(x: T): i64 { return x.b; }
fn gx<T>(b: Box<T>): i64 { return b.v.b; }
fn two(): (i64, i64) { return (1, 2); }
fn pr(a: i64): (i64, i64) { return (a, a + 1); }
'
RBM='fn main(): i64 { return 0; }
syscall(60, main());
'
RBVB="generic 'vb' has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument"
RBGX="$(printf '%s' "$RBVB" | sed "s/'vb'/'gx'/")"
RBUM="cannot assign 'y' from 'mkp', which returns the struct 'Q' - declare 'y: Q' or bind a field"
refuse_at "RB6 { var q, x = two(); x.b }" "15:53: $SN 'x'$SA" "$RBH"'fn g<T>(x: T): i64 { { var q, x = two(); return x.b + q; } }
'"$RBM"
refuse_at "RB7 |b| b.v.b (a carrier)" "15:51: $SN 'b'$SA" "$RBH"'fn g<T>(b: Box<T>): i64 { var f = |b| { return b.v.b; }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB8 |x| vb(x) (a forward)" "15:46: $RBVB" "$RBH"'fn g<T>(x: T): i64 { var f = |x| { return vb(x); }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB9 |b| gx(b) (a carrier forward)" "15:51: $RBGX" "$RBH"'fn g<T>(b: Box<T>): i64 { var f = |b| { return gx(b); }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB10 |y| { y = mkp(); } (D33)" "15:40: $RBUM" "$RBH"'fn g<T>(y: T): i64 { var f = |y| { y = mkp(); return 0; }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB11 for n in: return &n; (D18)" "15:44: a fn returning the struct \`S8\` takes a value of that struct, or a pointer to one — \`&n\` is the address of n's slot, not a struct" "$RBH"'fn g<T>(n: T): S8 { for n in 0..2 { return &n; } var r: S8; return r; }
'"$RBM"
refuse_at "RB12 |p| { p[0] = mkp(); }" "15:38: cannot subscript 'p': it is not a typed array, a *T or a slice local - declare \`var a: T[N]\` or \`p: *T\` (T an integer, f64, f32 or bool), or load / store at an explicit byte offset" "$RBH"'fn g<T>(p: *T): i64 { var f = |p| { p[0] = mkp(); return 0; }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB13 for x in: vb(x)" "15:48: $RBVB" "$RBH"'fn g<T>(x: T): i64 { for x in 0..2 { return vb(x); } return 0; }
'"$RBM"
refuse_at "RB14 { var q, x = two(); vb(x) }" "15:52: $RBVB" "$RBH"'fn g<T>(x: T): i64 { { var q, x = two(); return vb(x) + q; } }
'"$RBM"
refuse_at "RB15 for x in 0..x.b: the loop's x" "15:49: $SN 'x'$SA" "$RBH"'fn g<T>(x: T): i64 { var s = 0; for x in 0..x.b { s = s + 1; } return s; }
'"$RBM"
refuse_at "RB15b for x in 0..(x.b): the loop's x" "15:49: $SN 'x'$SA" "$RBH"'fn g<T>(x: T): i64 { var s = 0; for x in 0..(x.b) { s = s + 1; } return s; }
'"$RBM"
refuse_at "RB15c for x in 0..vb(x): the loop's x" "15:48: $RBVB" "$RBH"'fn g<T>(x: T): i64 { var s = 0; for x in 0..vb(x) { s = s + 1; } return s; }
'"$RBM"
RBP='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Q { a; b; }
struct P { k; }
impl P { fn pick<U>(self, u: U): i64 { return u.b; } }
impl P { fn mk(self): Q { var q: Q; q.a = 1; q.b = 2; return q; } }
'
refuse_at "RB16 |p| p.pick(t): p the closure's" "7:55: $SN 'p'$SM" "$RBP"'fn g<T>(p: P, t: T): i64 { var f = |p| { return p.pick(t); }; return fncall1(f, 5); }
'"$RBM"
refuse_at "RB16b |p| { var y: T = p.mk(); }" "7:57: $SN 'p'$SM" "$RBP"'fn g<T>(p: P, t: T): i64 { var f = |p| { var y: T = p.mk(); return 0; }; return fncall1(f, 5); }
'"$RBM"
accept "RBK8 |k| p.pick(t) + k: g's p, captured" "$RBP"'fn g<T>(p: P, t: T): i64 { var f = |k| { return p.pick(t) + k; }; return fncall1(f, 1); }
fn main(): i64 { var p = P { 1 }; var q = Q { 3, 4 }; return g(p, q); }
syscall(60, main());
' 5 'syscall(60, 5);'
RBQM='fn main(): i64 { var q = Q { 3, 4 }; return g(q); }
syscall(60, main());
'
accept "RBK1 x.show() after |x| and for x in close" "$RBH"'fn g<T: Show>(x: T): i64 { var f = |x| { return x + 1; }; var s = 0; for x in 0..2 { s = s + x; } return x.show() + fncall1(f, 1) + s; }
'"$RBPM" 27 'syscall(60, 27);'
accept "RBK2 x.show() after a block's var q, x" "$RBH"'fn g<T: Show>(x: T): i64 { var r = 0; if (r == 0) { var q, x = two(); r = q + x; } return x.show() + r; }
'"$RBPM" 27 'syscall(60, 27);'
accept "RBK3 a captured x: |k| x.show() + k" "$RBH"'fn g<T: Show>(x: T): i64 { var f = |k| { return x.show() + k; }; return fncall1(f, 5); }
'"$RBPM" 29 'syscall(60, 29);'
accept "RBK4 x.b after |x| closes" "$RBH"'fn g<T>(x: T): i64 { var f = |x| { return x + 1; }; return x.b + fncall1(f, 1); }
'"$RBQM" 6 'syscall(60, 6);'
accept "RBK5 b.v.b after |b| closes" "$RBH"'fn g<T>(b: Box<T>): i64 { var f = |b| { return b + 1; }; return b.v.b + fncall1(f, 1); }
fn main(): i64 { var b: Box<Q>; b.v.a = 1; b.v.b = 9; return g(b); }
syscall(60, main());
' 11 'syscall(60, 11);'
RBK6="$RBH"'fn g<T>(x: T): i64 { { var q, x = pr(x.b); return q + x; } }
'
accept "RBK6 var q, x = pr(x.b);: the RHS's x" "$RBK6$RBQM" 9 'syscall(60, 9);'
refuse "RBK6n ... g(5): the stub's" "$TGM" "$RBK6"'fn main(): i64 { return g(5); }
syscall(60, main());
' one
accept "RBK7 for x in x.a..5: the start's x" "$RBH"'fn g<T>(x: T): i64 { var s = 0; for x in x.a..5 { s = s + 1; } return s; }
'"$RBQM" 2 'syscall(60, 2);'

# RBN (6.7.17, the user's D1, the integrator's ruling at the genr finish pass): NEVER CALLED, IN A SKIPPED BASE TOO.
# A generic whose i64 base is not parsed — bounded with no `impl` of its bound for i64, or a stub (`var k = x.y;`
# elsewhere) — was judged only in its instances, so its rebound `x.show()` / `x.y` (a closure's `|x|`, a `for x in`,
# a destructure's later name) compiled when never called; D1 refuses them at the definition, called or not, as the
# same body with `impl Show for i64` (a parsed base) does. RBN rows: never called x {closure, for-in, destructure} x
# {method, field} x {an i64 impl, none, a stub base}: each exactly the parsed base's line (`_rbs_begin` / `_rbs_tok`,
# parse/fn/def.cyr). RBNC: called at Pt with no i64 impl, still exactly one line (the instance's report at the same
# token is the same report). RBNK: g's own x past the rebindings, a destructure's right-hand side and a range's start
# in a skipped base still compile and run. RBNX: RBN on aarch64 / cx / PE.
# (each a scratch copy of the tree with the one change, its 2-stage cycc, this gate run from it; MRBN1 the compiler
# alone, run from the real tree with CYCC=, so its aarch64 / cx legs cross-build the fixed src)
#   MRBN1 the compiler before the fix (l6717-integ 761023ca2) -> RED 15: the 12 none / stub rows and RBNS (compiled,
#                                                               rc 0), RBNX [pe] x2; the i64 rows, RBNC, RBNK green
#   MRBN2 `_rbs_tok` reporting nothing                        -> RED 19: the 12 none / stub rows, RBNS, RBNX x6
#   MRBN3 `_rbs_use` without its statement arm (no store)     -> RED 1: RBNS (the '.field' access words)
RBNB='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.x * 10 + self.y; } }
impl Pt { fn other(self): i64 { return 77; } }
fn two(): (i64, i64) { return (1, 2); }
'
RBNI='impl Show for i64 { fn show(self): i64 { return self + 100; } }
'
RBNO='# no impl Show for i64
'
RBNM='fn main(): i64 { return 0; }
syscall(60, main());
'
rbn_g() {  # $1 form (cl fi ds)  $2 use  $3 "stub" for the stub base -> the generic's line
    if [ "${3:-}" = stub ]; then
        case $1 in
            cl) printf 'fn g<T>(x: T): i64 { var k = x.y; var f = |x| { return %s; }; return fncall1(f, 5) + k; }\n' "$2" ;;
            fi) printf 'fn g<T>(x: T): i64 { var k = x.y; var s = 0; for x in 0..2 { s = s + %s; } return s + k; }\n' "$2" ;;
            ds) printf 'fn g<T>(x: T): i64 { var k = x.y; { var q, x = two(); return %s + q + k; } }\n' "$2" ;;
        esac
    else
        case $1 in
            cl) printf 'fn g<T: Show>(x: T): i64 { var f = |x| { return %s; }; return fncall1(f, 5); }\n' "$2" ;;
            fi) printf 'fn g<T: Show>(x: T): i64 { var s = 0; for x in 0..2 { s = s + %s; } return s; }\n' "$2" ;;
            ds) printf 'fn g<T: Show>(x: T): i64 { { var q, x = two(); return %s + q; } }\n' "$2" ;;
        esac
    fi
}
rbn_rows() {  # $1 form  $2 / $3 the method / field line:col with a parsed or bound-bad base  $4 / $5 the stub's
    refuse_at "RBN i64 $1 x.show()" "$2: $SN 'x'$SM" "$RBNB$RBNI$(rbn_g $1 'x.show()')
$RBNM"
    refuse_at "RBN i64 $1 x.y" "$3: $SN 'x'$SA" "$RBNB$RBNI$(rbn_g $1 'x.y')
$RBNM"
    refuse_at "RBN none $1 x.show()" "$2: $SN 'x'$SM" "$RBNB$RBNO$(rbn_g $1 'x.show()')
$RBNM"
    refuse_at "RBN none $1 x.y" "$3: $SN 'x'$SA" "$RBNB$RBNO$(rbn_g $1 'x.y')
$RBNM"
    refuse_at "RBN stub $1 x.other()" "$4: $SN 'x'$SM" "$RBNB$RBNO$(rbn_g $1 'x.other()' stub)
$RBNM"
    refuse_at "RBN stub $1 x.y" "$5: $SN 'x'$SA" "$RBNB$RBNO$(rbn_g $1 'x.y' stub)
$RBNM"
}
rbn_rows cl 9:55 9:52 9:63 9:59
rbn_rows fi 9:69 9:66 9:77 9:73
rbn_rows ds 9:61 9:59 9:69 9:66
refuse_at "RBNS none: a statement |x| { x.y = 3; }" "9:46: $SN 'x'$SS" "$RBNB$RBNO"'fn g<T: Show>(x: T): i64 { var f = |x| { x.y = 3; return 0; }; return fncall1(f, 5); }
'"$RBNM"
RBNP='fn main(): i64 { var p = Pt { 2, 4 }; return g(p); }
syscall(60, main());
'
refuse_at "RBNC none, called at Pt: one line" "9:55: $SN 'x'$SM" "$RBNB$RBNO$(rbn_g cl 'x.show()')
$RBNP"
accept "RBNK1 none: g's own x past |x| and for x in" "$RBNB$RBNO"'fn g<T: Show>(x: T): i64 { var f = |x| { return x + 1; }; var s = 0; for x in 0..2 { s = s + x; } return x.show() + fncall1(f, 1) + s; }
'"$RBNP" 27 'syscall(60, 27);'
accept "RBNK2 stub: var q, x = pr2(x.y); the RHS's x" "$RBNB$RBNO"'fn pr2(v): (i64, i64) { return (v, 1); }
fn g<T>(x: T): i64 { { var q, x = pr2(x.y); return q + x; } }
'"$RBNP" 5 'syscall(60, 5);'
accept "RBNK3 none: for x in x.y..9, the start's x" "$RBNB$RBNO"'fn g<T: Show>(x: T): i64 { var s = 0; for x in x.y..9 { s = s + 1; } return s; }
'"$RBNP" 5 'syscall(60, 5);'
accept "RBNK4 none, never called: g's own x past the rebindings" "$RBNB$RBNO"'fn g<T: Show>(x: T): i64 { var f = |x| { return x + 1; }; var q, z = two(); return x.show() + fncall1(f, 1) + q + z; }
'"$RBNM" 0 'syscall(60, 0);'

# WR (6.7.17, met reviewing the genr lane): a whole argument's wrap carries what it wraps in the stub scan too, as the
# parser binds it (the guide: parentheses around the WHOLE argument carry what they wrap). `vb((x))`, `gxw((b))`,
# `var r = idp((&x)); r.b` and `var r = first((b)); r.a` forwarded / typed nothing (`_gs_arg_named`, `_gs_carries`,
# `_gs_cb_pp`, `_gs_cb_carr` read the argument's first token), so the generic kept its i64 base and was refused at the
# definition, called or not — naming the callee ("generic 'vb' has no i64 ... instance") or "no struct type in scope for
# 'r'" — where the unwrapped spelling made it a stub. Now the struct call runs (WRa-WRd; generic_struct_only_lines.tcyr
# V29-V33 on every backend) and the scalar call is refused with the stub's words (WR1-WR4, WR1n the forward's note).
#   MWR1 the tree before the fix (l6717-integ 45c7ff467)    -> RED 9: WR1-WR4 (the callee's words / "no struct type"),
#                                                             WR1n (the callee's note), WRa-WRd (refused at the definition)
echo "=== a wrapped whole argument forwards / types T in the stub scan, as the parser binds it (6.7.17) ==="
WRH='include "lib/syscalls.cyr"
struct Q { a; b; }
struct Box<T> { v: T; n; }
fn vb<T>(x: T): i64 { return x.b; }
fn gxw<T>(b: Box<T>): i64 { return b.v.b + b.n; }
fn idp<T>(p: *T): T { var r: T = *p; return r; }
fn first<T>(b: Box<T>): T { var r: T = b.v; return r; }
'
WR1G='fn g<T>(x: T): i64 { return vb((x)); }
'
WR2G='fn g<T>(b: Box<T>): i64 { return gxw((b)); }
'
WR3G='fn g<T>(x: T): i64 { var r = idp((&x)); return r.b; }
'
WR4G='fn g<T>(b: Box<T>): i64 { var r = first((b)); return r.a; }
'
WRS='fn main(): i64 { return g(5); }
syscall(60, main());
'
WRB='fn main(): i64 { var bx: Box<i64>; bx.v = 1; bx.n = 2; return g(bx); }
syscall(60, main());
'
WRQ='fn main(): i64 { var q = Q { 3, 4 }; return g(q); }
syscall(60, main());
'
WRQB='fn main(): i64 { var bx: Box<Q>; bx.v.a = 3; bx.v.b = 4; bx.n = 6; return g(bx); }
syscall(60, main());
'
refuse "WR1 vb((x)) at g(5): the stub's" "$TGM" "$WRH$WR1G$WRS" one
tv_note "WR1n the forward's note" "8:29: 'g' forwards its type parameter to 'vb'"
refuse "WR2 gxw((b)) at Box<i64>" "$TGM" "$WRH$WR2G$WRB" one
refuse "WR3 var r = idp((&x)); r.b at g(5)" "$TGM" "$WRH$WR3G$WRS" one
refuse "WR4 var r = first((b)); r.a at Box<i64>" "$TGM" "$WRH$WR4G$WRB" one
accept "WRa vb((x)) at Q" "$WRH$WR1G$WRQ" 4 'syscall(60, 4);'
accept "WRb gxw((b)) at Box<Q>" "$WRH$WR2G$WRQB" 10 'syscall(60, 10);'
accept "WRc var r = idp((&x)); r.b at Q" "$WRH$WR3G$WRQ" 4 'syscall(60, 4);'
accept "WRd var r = first((b)); r.a at Box<Q>" "$WRH$WR4G$WRQB" 3 'syscall(60, 3);'

# CF (6.7.17, the genr review, beside the user's D2): inside a generic a struct carrier's T field `b.v` (`b: Box<T>`,
# `v: T`), whole in an argument, is a value of T as a T-typed name is (`_gs_cfv`, parse/fn/def.cyr). Since D2 the
# instance binds it (`rdb(b.v)` at `Box<Q>` calls `rdb$Q`), but the stub scan read only a name: `rdb(b.v)` and
# `var r = idt(b.v); r.b` kept the i64 base, refused at the definition naming rdb / "no struct type in scope for 'r'",
# called or not, where `var y: T = b.v; rdb(y)` was a stub. Now the struct call runs (CFa, CFb; the tcyr's F17 rows on
# every backend), the scalar call is refused with the stub's words (CF1, CF1n, CF2), and a bounded `r.show()` on such
# an `r` is a bounded site at every T (CF3, `impl Show for i64`).
#   MCF1 the tree before the fix (97918d988)                  -> RED 6: CF1 CF2 (rdb's words / "no struct type"), CF1n,
#                                                               CFa CFb CF3 (refused at the definition)
echo "=== a carrier's T field, whole in an argument, is a value of T in the stub scan (6.7.17, beside D2) ==="
CFH='include "lib/syscalls.cyr"
struct Q { a; b; }
struct Box<T> { v: T; n; }
fn rdb<T>(x: T): i64 { return x.b; }
fn idt<T>(x: T): T { return x; }
'
CF1G='fn g<T>(b: Box<T>): i64 { return rdb(b.v); }
'
CF2G='fn g<T>(b: Box<T>): i64 { var r = idt(b.v); return r.b; }
'
CFS='fn main(): i64 { var bi: Box<i64>; bi.v = 4; bi.n = 0; return g(bi); }
syscall(60, main());
'
CFQ='fn main(): i64 { var bq: Box<Q>; bq.v.a = 3; bq.v.b = 4; bq.n = 0; return g(bq); }
syscall(60, main());
'
refuse "CF1 rdb(b.v) at Box<i64>: the stub's" "$TGM" "$CFH$CF1G$CFS" one
tv_note "CF1n the forward's note" "6:34: 'g' forwards its type parameter to 'rdb'"
refuse "CF2 var r = idt(b.v); r.b at Box<i64>" "$TGM" "$CFH$CF2G$CFS" one
accept "CFa rdb(b.v) at Box<Q>" "$CFH$CF1G$CFQ" 4 'syscall(60, 4);'
accept "CFb var r = idt(b.v); r.b at Box<Q>" "$CFH$CF2G$CFQ" 4 'syscall(60, 4);'
accept "CF3 bounded r.show() on idt(b.v) at Box<i64>" "$CFH"'trait Show { fn show(self): i64; }
impl Show for i64 { fn show(self): i64 { return self + 100; } }
fn g<T: Show>(b: Box<T>): i64 { var r = idt(b.v); return r.show(); }
'"$CFS" 104 'syscall(60, 104);'

cross_rows() {  # $1 the leg's name
    swh_rows " [$1]"
    sww_rows " [$1]"
    refuse_at "CPX [$1] CP0" "4:42: $NSF" "$CPA"
    refuse_at "CPX [$1] CP1" "5:36: $UM" "$CPB"
    refuse_at "CPX [$1] UC0" "3:54: $SN 'x'$SA" "$UCA"
    refuse_at "CPX [$1] UC1" "3:47: $SN 'x'$SS|3:62: $SN 'x'$SM" "$UCB"
    refuse_at "CPX [$1] UC2" "3:25: unknown type 'Foo' for variable 'x'" "$UCC"
    uc_rows "CPX [$1] "
    refuse "TGX [$1] TG0" "$TGM" "$TG0" one
    refuse "TVX [$1] TV1" "$TGM" "$TV1" one
    refuse "TVX [$1] TV2" "$TGM" "$TV2" one
    refuse "TVX [$1] TV10" "$TGM" "$TV10" one
    refuse "TVX [$1] TV10b" "$TGM" "$TV10b" one
    refuse_at "RBX [$1] RB0" "7:55: $SN 'x'$SM" "$RB0"
    refuse_at "RBX [$1] RB1" "7:69: $SN 'x'$SM" "$RB1"
    refuse_at "RBX [$1] RB2" "8:61: $SN 'x'$SM" "$RB2"
    refuse_at "RBX [$1] RB4" "4:46: $SN 'x'$SA" "$RB4"
    refuse_at "RBNX [$1] none cl x.show()" "9:55: $SN 'x'$SM" "$RBNB$RBNO$(rbn_g cl 'x.show()')
$RBNM"
    refuse_at "RBNX [$1] stub fi x.y" "9:73: $SN 'x'$SA" "$RBNB$RBNO$(rbn_g fi 'x.y' stub)
$RBNM"
    refuse "TGX [$1] TG13" "generic 'gc' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gc(5); }'"$TE" one
    refuse "TGX [$1] TG17" "generic 'gco' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gco(5); }'"$TE" one
    refuse_at "DPX [$1] DP0" "6:44: $(printf '%s' "$DM" | tr -d '\\')" "$DP0S"
    refuse "DPX [$1] TA6" "generic 'gd' has no i64 (or other scalar) instance" "$TH"'fn main(): i64 { return gd(5); }'"$TE" one
    refuse "DPX [$1] DP9" "cannot assign '\*\*pp: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; var pp: **i64 = &p; **pp = mkp(); return x; }'"$TE" one
    refuse "DPX [$1] DP13" "cannot assign '\*p: i64' from 'Q\.dup'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p: *i64 = &x; *p = q.dup(); return x; }'"$TE" one
    refuse "DSX [$1] DS1" "cannot assign 'p\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { var x = 5; var p: *i64 = &x; p[0] = mkp(); return x; }'"$TE" one
    refuse "DSX [$1] DS3" "cannot assign 'gpi()\[0\]: i64' from 'mkp'" "$DQ"'fn main(): i64 { gpi()[0] = mkp(); return GX; }'"$TE" one
    refuse "DSX [$1] TA15" "generic 'gds' has no i64 (or other scalar) instance" "$TH"'fn gds<T>(x: T): i64 { var p: *T = &x; p[0] = mkp(); return 9; }
fn main(): i64 { return gds(5); }'"$TE" one
    refuse_at "UPX [$1] UP0" "3:46: $(printf '%s' "$UPM" | tr -d '\\')" "$UP0S"
    refuse "UPX [$1] UP5" "cannot assign '\*p' from 'Q\.dup'" "$DQ"'fn main(): i64 { var q: Q; var x = 5; var p = &x; *p = q.dup(); return x; }'"$TE" one
    refuse "COX [$1] CO5" "cannot assign '\*p' from 'mkp'" "$CQ"'fn g(): i64 { var x = 10; var p = &x; *p += mkp(); return x; }'"$FTE" one
    refuse "COX [$1] CO7" "cannot assign 'w\.n: i64' from 'mkp'" "$CQ"'fn g(): i64 { var w = W { 1, 0 }; w.n += mkp(); return w.n; }'"$FTE" one
    refuse "COX [$1] CO21" "$CGM" "$CQ"'fn gc<T>(p: *T): i64 { *p += mkp(); return 7; }
fn g(): i64 { var z = 1; return gc(&z); }'"$FTE" one
    refuse_at "SVX [$1] SV0" "2:62: cannot assign 'y: i64' from 'q', which is the struct 'Q' - declare 'y: Q' or bind a field|2:78: cannot initialise 'z: i64' from 'q', which is the struct 'Q' - declare 'z: Q' or bind a field" "$SV0S"
    refuse "SVX [$1] SV4" "cannot assign 'w\.n: i64' from 'q', $SVW" "$SQ"'fn g(): i64 { var q = Q { 333, 444 }; var w = W { 1, 0 }; w.n = q; return w.n; }'"$FTE" one
    refuse_at "SWX [$1] SW0" "4:54: a struct value cannot be passed to an integer parameter - 'q' is the struct 'Q', passed to parameter 'x' of 'take'" "$SW0S"
    refuse "SWX [$1] SW6" "$SWR - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; return q; }'"$FTE" one
    refuse "SWX [$1] SW9" "$SWU - 'q' is the struct 'Q'" "$WQ"'fn g(): i64 { var q = Q { 3, 4 }; if (q) { return 1; } return 0; }'"$FTE" one
    refuse "SWGX [$1] SWG1" "$SWP - 'x' is the struct 'Q', passed to parameter 'x' of 'take'" "$WG"'fn g(): i64 { var q = Q { 3, 4 }; return gt(q); }'"$FTE" one
    refuse_at "SWTX [$1] SWT1" "3:29: a struct value cannot be returned as i64 - 'idv' returns the struct 'TT'" "$XT0"
    swt_p "SWTX [$1] SWT5" 'var y: i64 = idv<Bx<TT>>(bx<TT>(x)).v; return y;' "cannot initialise 'y: i64' from 'idv<Bx<TT>>(bx<TT>(x))\.v', which is the struct 'TT'"
    refuse_at "TGDX [$1] TGD1" "3:69: cannot assign 'idp(&u).a: i64' from 't', which is the struct 'TT' - store it through a '*TT' or bind a field" "$XD0"
    tgd_g "TGDX [$1] TGD11" 'fn h<T>(b: *Bx<T>): i64 { idp(b).v = mk(); return b.v; }' 'var b = Bx<i64> { 1, 2 }; return h(&b);' "cannot assign 'idp(b)\.v: i64' from $XDM"
    refuse_at "SPX [$1] SP0" "4:66: cannot assign 'y' from '(h).e', which is the struct 'E' - declare 'y: E' or bind a field|4:85: a struct value cannot be passed to an integer parameter - '(h).e' is the struct 'E', passed to parameter 'x' of 'w'" "$SP0S"
    sp "SPX [$1] SP10" "$SWP - $SPI, passed to parameter 'x' of 'take'" 'y = take((h).e);'
    sp "SPX [$1] SPH if ((h + h).e)" "$SWU - '(h + h)\.e' is the struct 'E'" 'if ((h + h).e) { y = 1; }'
    sp "SPX [$1] SP8" "a struct value cannot be a variant's payload - '(h)\.o' is the struct 'S8', passed to 'Ok'" 'var tg, vl = Ok((h).o);'
    sp "SPCX [$1] SPC3" "$SWP - 'callptr(&mk)\.e' is the struct 'E', passed to parameter 'x' of 'take'" 'y = take(callptr(&mk).e);'
    refuse_at "SOX [$1] SO0" "4:60: $SWU - $SOA" "$SO0S"
    refuse_at "SOX [$1] SO0b" "3:26: $SWR - $SOA" "$SO0B"
    so "SOX [$1] SO6" "$SWU - $SOA" 'var b: i64[64]; y = b[h + h];'
    so "SOX [$1] SO15" "$SWP - $SOA, passed to 'syscall'" 'if (y == 1) { y = syscall(39, h + h); }'
    refuse "SWSX [$1] SWS1" "generic 'gs' has no i64 (or other scalar) instance" "$WQ"'fn gs<T>(x: T): T { return mkp(); }
fn g(): i64 { return gs(5); }'"$FTE" one
    refuse "SWSX [$1] SWS14" "generic 'gs' has no i64 (or other scalar) instance" "$SWV"'fn gs<T>(x: T): T { return *GPQ; }
fn g(): i64 { setg(); return gs(5); }'"$FTE" one
    refuse "SWSX [$1] SWD6" "generic 'gd' has no i64 (or other scalar) instance" "$SWV"'fn gd<T>(x: T): T { var y: T = GQ; return y; }
fn g(): i64 { return gd(5); }'"$FTE" one
    refuse "SWAX [$1] SWA0 the repro verbatim" "$SWAG" "$SWA0S" one
    refuse "SWAX [$1] SWA1" "$SWAG" "$SWA1S" one
    refuse "SWAX [$1] SWA2" "$SWAG" "$SWA2S" one
    refuse "SWAX [$1] SWA3" "$SWAG" "$SWA3S" one
    refuse "SWAX [$1] SWA4" "$SWAG" "$SWA4S" one
    refuse "SWPX [$1] SWP1" "a struct value cannot be returned as \*Q - 'mkp' returns the struct 'Q'" "$WQ"'fn rp(): *Q { return mkp(); }
fn g(): i64 { return rp(); }'"$FTE" one
    refuse "FEX [$1] FE1" "cannot assign 'pw\.n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { 1, 0 }; var pw: *W = &w; pw.n = mkp(); return w.n; }'"$FTE" one
    refuse "FEX [$1] FE15b" "cannot assign 'b\[1\]: u8' from 'mkp'" "$FQ"'fn g(): i64 { var b: u8[4]; b[1] = mkp(); return b[1]; }'"$FTE" one
    refuse "FEX [$1] FE17" "cannot assign 'n: i64' from 'mkp'" "$FQ"'fn g(): i64 { var w = W { mkp(), 0 }; return w.n; }'"$FTE" one
    refuse "FEX [$1] FE18" "generic 'gf' has no i64 (or other scalar) instance" "$FQ"'fn gf<T>(x: T): i64 { var b: Box<T>; b.v = mkp(); return 7; }
fn g(): i64 { return gf(5); }'"$FTE" one
}
CC0=$CC
. "$ROOT/tests/gates/drivers.inc"
for d in $(drv_distinct target); do   # 6.8.2: every image the compilers write (aarch64, cx and PE through 6.8.1)
    [ "$d" = main ] && continue   # the rows above
    if drv_emit "$d" "$D/drv"; then CC="$D/drv/$d.emit"; cross_rows "$(drv "$d" label)"; CC=$CC0
    else printf '  FAIL: %s: %s\n' "$d" "$DRV_WHY"; fail=$((fail+1)); fi
done

echo "struct_result_type_refused: $pass passed, $fail failed ($nrefuse refusals, $naccept acceptances)"
# FLOOR (the wave-4 integration, 2026-10-21: 6.7.16's D102 review 367 (f16b) and the generic-callee / D99 rows 401 (s16:
# + DS, TA15, DSX), each over the genbind review's 300 — 300 + 67 + 101; 345 at D102, 327 at D96; 6.7.17's D13 + 25, D16 + 48, D15 + 29 (+ 11 at its review), D106 + 34, D111 + 33; D1 (genr) + 44; the genr review's WR + 8, CF + 5; the genr finish's RBN + 30; 6.7.21's SWG + 17, SW20 + 1; 6.8.0's SWP + 14, SWM + 4, SWS + 16, SWD + 6; the sret review's SWS / SWD + 31; 1105 counted at the wave-4 integration, which merged no other rows into this gate; the dstub lane's SWN / SWA / SWAO / SWB / SWV 1910; its review's SWAX + 82, SWAQ + 54, SWAR + 48): a lost row block —
# 6.8.4: 2782 rows with SWW. 6.8.6: 2901 with SWT and TGD, the floor 2815; 2908 with SWTF and 2909 with SWTC1, 2824; 2915 with FE20, 2928 with SWTG, 2840; 2929 with SWTC2.
# a source variable emptied, a leg's loop dropped — is RED, not a shorter green.
if [ $((nrefuse + naccept)) -lt 2840 ]; then
    echo "FAIL: struct_result_type_refused ran $((nrefuse + naccept)) rows, under its floor of 2840"; exit 1
fi
[ "$fail" -eq 0 ] || exit 1
exit 0
