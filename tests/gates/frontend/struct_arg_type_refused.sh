#!/bin/sh
# Gate: a struct ARGUMENT is type-checked against its parameter (6.7.3, the repair lane).
#
# THE DEFECT (measured on 6.7.3's slot-open build/cycc, x86_64 Linux; every refusal row below
# compiled clean there, exit 0, no diagnostic): an argument's struct type was compared with its
# parameter's only for a struct-typed FIELD into an address-passed parameter (`take(r.v)`,
# 6.6.12). Everything else was pushed as it came and the callee read it with its OWN layout:
#   `bq(p)`, p: Pt (16 B) into `fn bq(b: Q)` (24 B)     -> b.c read past p: 0 (the filed repro)
#   `bs(mk1(p))`, a Box<Pt> into `fn bs(b: Box)`        -> 4 (b.v.y) where n is 8 (the filed repro)
#   a global Pt into bq                                 -> 97, whatever follows it in .data
#   a forwarded by-value parameter, a tail call         -> a stack word (56, 184 on one run)
#   `q + p` with `fn Q_add(a: Q, b: Q)`                 -> 1; `q + mkp()`, `q + p.dup()` -> SIGSEGV
#   `sl(p)` into `fn sl(s: Str)`                        -> SIGSEGV (139)
#   `gx(b)`, b: Box<Pt>, `fn gx<T>(b: Box<T>)`          -> 4 where 8 is right (T was not inferred
#                                                          through Box<T>: the BASE gx ran; refused
#                                                          here 6.7.3 - 6.7.7, inferred since 6.7.8: R18b)
# and every other form below read the wrong struct silently. The RECEIVE path has refused the same
# mismatch since 6.6.6 (`var q: Q = p;` -> "cannot copy 'p' into a variable of a different
# struct/vector type"), so the argument path was the gap.
#
# THE RULE (the user's, 6.7.3): an argument whose STATIC struct type differs from its parameter's
# recorded struct (SFPSID — the instance's for a generic; a generic instance where the base is
# declared, and the reverse, included) is refused by name, in the 6.6.12 field arm's words:
#   cannot pass '<arg>' to a parameter of a different struct type in a call to '<fn>'
# <arg> is the variable, the called fn, the method (as the source spells it, `Pt.dup` — 6.7.14; it printed the fn
# name `Pt_dup`) or the field. Covered: inline, pointer-mode
# and `*T` locals; a global (in a fn and at top level); a closure capture; a free call (a generic
# instance included); a method or operator result (<= 8 B, 9-16 B and > 16 B); a whole field; the
# three argument loops (a call, a method's arguments, a tail call); a callee defined after the
# call (pass 1); a by-value struct of 8 B or less and a `Str` handle parameter (recorded since
# 6.7.3); an operator's two operands (parameters 0 and 1 of the operator fn); a method's `self`
# (parameter 0). STAYS ACCEPTED (no static struct): an untyped value or local, `&p` (as the receive
# path accepts `var q: *Q = &p`), a literal (6.7.23: not over 8 bytes by value, struct_operand_refused.sh), a call
# returning an integer or a pointer, a fn pointer. (6.7.16, D97: a
# pointer to another struct into a `*S` / `**S` is refused — the PD rows; 6.7.17, D10 / D11: into a by-value struct,
# and a pointer of another depth — the PV / PX rows.)
#
# Refusal rows are checked on the MESSAGE, that it is the ONE `^error`, and that no binary was
# written. Acceptance rows are checked against the exit code AND a field-by-field CONTROL;
# `compiles` rows (an accepted shape whose value is meaningless) only that a binary is written.
# The runtime half (every accepted form, every fork) is tests/tcyr/crossos/struct_arg_type_accepted.tcyr.
#
# MUTATION LEDGER (6.7.3, each mutant built from the fixed tree with the one change; measured):
#   base 6.7.3 build/cycc                              -> RED, all 41 refusal rows (compiled clean)
#   `_sarg_type_err` always returns 0                  -> RED, all 41 refusal rows
#   the local arm's `_sarg_type_err` dropped           -> RED R1 R3 R4c R10 R11 R12 R14 R15 R16 R17 R18 R18b R19 R20 R26 R33a R34a (re-measured 2026-10-08;
#                                                         R18b is an acceptance row since 6.7.8)
#   the whole-call check in `_try_push_struct_addr_arg` dropped
#                                                      -> RED R2 R8
#   the `_push_struct_expr_arg` check dropped          -> RED R9
#   the global / capture checks dropped                -> RED R5 R6 / R7
#   `_psid_plain` returns 0 (no by-value / handle record)
#                                                      -> RED R13a R21 R22 R23 R24 R24b R25 R26b R26c
#                                                         R30 R33b R34b
#   `_sc_post` without the -4 record                   -> RED R24 R28b
#   `_fpk_note` records nothing                        -> RED R25
#   `_op_arg_check` returns 0                          -> RED R27 R28 R28b R29 R30
#   `_op_lhs_check` returns 0                          -> RED R31
#   the method-receiver check dropped                  -> RED R32
#   `_psid_def_note` writes a redefined fn's record    -> RED A9 (a false refusal)
#   real tree                                          -> GREEN (41 refusal rows, 12 acceptance rows — R4a R4b R13b accept a typed pointer since the user's decision of 2026-10-08)
#
# 6.7.13 (the vectors lane; issues/2026-10-15-vector-deref-through-address-of-or-double-pointer-into-vector-pointer-
# param.md, the struct analogue) — `**ppq` OF A `**Q` IS THE STRUCT AS AN ARGUMENT: D17 `bqp(**ppq)` passes `*ppq`
# (exit 139 before), D18 a `**Pt` into `*Q` refused by name. Mutation (scratch tree, measured 2026-10-16):
#   `_dlo_ppsid` answers 0                             -> RED D17 (exit 139) D18 (compiled)
#
# 6.7.8 — T IS INFERRED THROUGH A GENERIC STRUCT PARAMETER (`_gs_carrier`, parse/fn/generic.cyr):
# R18b `gx(b)` flips from a refusal to an acceptance (exit 8, control `gx<Pt>(b)`). What stays: an
# `x: T` parameter binds T before the struct carrier does (R18c — the literal's i64, so the
# Box<Pt> is still refused against the base) and a nested `Box<Pair<T>>` binds nothing (R18d). The
# `*Box<T>` carrier's pointer forms are tests/tcyr/crossos/generic_struct_inference.tcyr G8. The
# filed repro is R18f, verbatim. Mutations (scratch tree, measured):
#   `_gs_carrier` records nothing                      -> RED R18b R18f
#   the struct carrier asked before an `x: T` one      -> RED R18c (compiles)
#   real tree                                          -> GREEN (42 refusal rows, 15 acceptance rows)
#
# 6.7.9 — A POINTER INTO A BY-VALUE `b: Box<T>` BINDS T FROM ITS POINTEE (`_gsc_arg`, the user's
# decision 2(b)). 6.7.8 bound nothing for it: the i64 base ran, reading `b.n` at Box<i64>'s offset
# (b.v.y: 4 for 8), silently — R18e pinned that at 4. Now `gx(bp)`, `gx(&b)`, a `*Box<Pt>`
# parameter and a `*Box<Pt>`-returning call call `gx$Pt`, as `gx<Pt>(..)` does: R18e flips to 8,
# R18g (the other three, 888 - 800), R18h the filed repro verbatim (248; 128 before). Every other
# pointer form (a field chain, a `*Box<Pt>` global, `&G`, `&b` of a by-value parameter, a `: T`
# return, `Box<i32>`, a stub base, the pair scans) is generic_struct_inference.tcyr G10.
#   the fix reverted (the 6.7.9 tree before it)        -> RED R18e (4) R18g (156) R18h (128)
#   real tree                                          -> GREEN (42 refusal rows, 17 acceptance rows)
#
# 6.7.10 (B7-1b) — A POINTER INTO A BY-VALUE STRUCT PARAMETER OF 8 B OR LESS PASSES THE STRUCT IT POINTS
# AT (the user's decision 7, 2026-10-12), as over 8 B, where that parameter is address-passed: the
# accepted `&p` / `*T` argument was pushed AS the struct's one word, so the callee read the pointer's
# bits (issues/archived/2026-10-11-typed-pointer-into-small-byvalue-struct-param.md, exit 0 where 111 is right).
# B1 is that repro verbatim, B2-B4 the forms it names (a `*S1` local, `&s`, a `*S1` parameter, a call
# returning one, a generic instance, another struct's `*T1`); B5 pins the boundary (an untyped value is
# the word). The type check is unchanged — no new refusal. Every other form, consumer, size and target:
# tests/tcyr/crossos/small_struct_pointer_arg.tcyr, run by tests/gates/codegen/small_struct_handle_line.sh
# R3 / R4 / PP (its mutation ledger MB1..MB9).
#   the B7-1g compiler (f72166c0)                     -> RED B1 (0) B2 B3 B4 (the pointers' bits)
#   real tree                                          -> GREEN (42 refusal rows, 22 acceptance rows)
#
# 6.7.11 — PARENTHESES WRAPPING A WHOLE ARGUMENT INTO A BY-VALUE STRUCT OF 8 B OR LESS ARE TRANSPARENT
# to the type check (`_expr_struct_sid` / `_ess_wrap`, the user's decision 2026-10-13: refuse by name):
# `bs1((t))` compiled and exited 7 (T1's word read as an S1) through 6.7.10, where `bs1(t)` and every
# wrapped spelling over 8 B were refused (issues/archived/2026-10-08-paren-arg-small-byval-struct-skips-type-check.md).
# W1 is the filed repro verbatim; W2-W9 the wrapped name / call / field / global / tail / method-argument
# spellings; W10 the declared type wrapped (no false refusal); W11 an expression in parentheses stays a
# value; W12 / W13 a tuple literal is not a wrap of its first element. Mutations (each a one-change
# copy of the fixed src built by the fixed compiler; measured):
#   the fix reverted (A2's compiler)                   -> RED W1-W9 (each compiled, exit 7 / 9)
#   `_fpk_want` armed at the wrap, not inside it       -> RED W5 W6
#   the wrapped-name arm dropped                       -> RED W1 W2 W7 W8 W9
#   the wrapped-call arm dropped                       -> RED W3 W4
#   `_ess_call` without the innermost-`)` span check   -> RED W12 (a second error naming 'mkt1')
#   the wrapped name also taken before a `,`           -> RED W13 (a second error naming 't')
#   real tree                                          -> GREEN (53 refusal rows, 24 acceptance rows)
#
# 6.7.11 — A WHOLE DEREFERENCE OF ANOTHER STRUCT'S POINTER INTO A BY-VALUE STRUCT OF 8 B OR LESS IS REFUSED
# BY NAME (`_ess_deref`, the user's decision 2026-10-13: refuse by name; `*p` is a struct value at every
# size, 6.7.10 decision 6): `take8(*pu)` with `pu: *U8` into `s: S8` compiled and exited 7 through 6.7.10,
# where `take8(u)`, the 16 B `take(*pu)` and `var l: S8 = *pu;` were refused
# (issues/archived/2026-10-13-dereference-of-other-struct-into-small-byvalue-param-decision.md). D1 is the filed
# repro verbatim; D2-D9 wrapped, a `: *T` call (named by its last name, as `_dro_check` names it over 8 B),
# a `*T` field, pointer arithmetic, a tail call, `*self` and a `Str` parameter (139 before); D9 a generic
# carrier of the SAME instance binds T through the dereference (the review fix below); D10 the same struct
# (no false refusal); D11 the pointer itself and an untyped `*x`; D12 an operator on the dereference is not
# one. Mutations:
#   the fix reverted (the paren commit's compiler)     -> RED D1-D8 D3b (each compiled)
#   no unwrap (`_ie_unparen`)                          -> RED D2
#   the operand's last name not scanned                -> RED D3 D4 D5 (named 'gt' / 'hp' / a stray token)
#   no whole-dereference test (`_gz_split`)            -> RED D12 (`*tp + 1` refused as `tp`)
#   real tree                                          -> GREEN (63 refusal rows, 27 acceptance rows)
#
# 6.7.13 — A DEREFERENCE OF AN ADDRESS-OF, `*(&t)` / `*&t`, IS THE STRUCT `t` NAMES (issues/2026-10-14-dereference-of-
# address-of-struct-faults.md): another struct's into a by-value parameter is refused by name at 8 B (D13, D14 at top
# level) and over 8 B (D15), and a generic carrier binds T through it (D16; 22 through 6.7.12, the base's layout).
# Mutation (2026-10-15): `_hl_dpsid` answering `_hl_psid` -> RED 4: D13-D15 compiled, D16 exit 22; `_hl_dstep`
# ignoring the `&x` arm's step -> RED D15.
#   real tree                                          -> GREEN (70 refusal rows, 33 acceptance rows)
#
# 6.7.11 (the lane's review) — THE TWO SPELLINGS ABOVE BIND A GENERIC CARRIER'S T AS THEIR PLAIN ONES DO
# (`_gsc_wrap` / `_gsc_deref`, out of `_gsc_arg`): the struct-carrier inference read neither a whole-argument
# wrap nor `* E`, so `gw((w))`, `gw((mkw(6)))` and `gw(*wp)` with `fn gw<T>(w: W1<T>)`, `w: W1<i32>` reached
# the BASE (`w: W1`) — refused "a different struct type" by the two bites above (through 6.7.10 at 8 B or less
# they compiled and read W1<i32> with the base's layout: `w.v = -6` tested >= 0), and over 8 B `gx((b))` /
# `gx(*bp)` were refused so since 6.7.6 / 6.7.10 — where `gw(w)`, `gw(mkw(6))` and `gw(wp)` call `gw$i32`.
# D9 (flipped from a refusal) and G1-G2 accept with the instance's layout (a negative i32 tested < 0); G3 / G4
# a wrapped / dereferenced struct of ANOTHER type stays refused; G5 a tuple literal binds nothing (the
# refusal names the base). The pair scans' half (`_tok_gen_sc_sid`: a `?` above a wrapper typed through
# either spelling) is tests/tcyr/crossos/generic_struct_inference.tcyr G11 (MG12 there: rc 139).
# Mutations (each a one-change copy of the fixed src built by the fixed compiler; measured 2026-10-14):
#   `_gsc_arg` without its `(` arm (`_gsc_wrap`)       -> RED D9 G1 G2 (refused: a different struct type)
#   `_gsc_arg` without its `*` arm (`_gsc_deref`)      -> RED D9 G2 (refused: a different struct type)
#   `_pwrap_in` without its tuple test                 -> RED G5 (the refusal names 'gx$Pt')
#   `_gsc_deref` without its `_gz_split` test          -> no row: an operator on a generic instance's value
#                                                          dispatches `W1$i32_add`, which no source defines, so
#                                                          `gw(*wp + 1)` is refused either way; the test keeps
#                                                          `*wp + 1` from being read as `*(wp + 1)`
#   real tree                                          -> GREEN (65 refusal rows, 30 acceptance rows)
#
# 6.7.11 — A GENERIC CALL'S OWN RESULT BINDS T (`_gsc_call` / `_ic_call_rs` ask the instance the inner call
# reaches, `_gen_call_inst`; the user's decision A, 2026-10-13): R18i (the filed repro, verbatim) and R18j
# (the direct carrier, an explicit inner call, nested) were refused "a different struct type" — against the
# `Box` base, or naming `g$Box`. R18k / R18l: the instance's return is still checked, by name. Every call
# path, the f64 / i32 / `: T` instances and the pair scans: generic_struct_inference.tcyr G13 (its MG16-MG21).
# Mutations (each a one-change copy of the fixed src built by the fixed compiler; measured 2026-10-14):
#   the fix reverted (G2's compiler, ed9456c1)         -> RED R18i R18j (refused: a different struct type)
#   `_gsc_call` reads FINDFN's base (no `_gen_call_inst`) -> RED R18i R18j
#   `_ic_call_rs` without the instance's struct return -> RED R18j (refused naming `g$Box`)
#   `_gsc_arg` / `_gen_arg_whole` without the `<` arm  -> RED R18j (refused: the struct type / the stub)
#   real tree                                          -> GREEN (67 refusal rows, 32 acceptance rows)
#
# 6.7.13 — A STRUCT VALUE INTO A POINTER OF ANOTHER KIND IS REFUSED BY NAME (the user's decision D5 (a), 2026-10-15;
# issues/archived/2026-10-15-struct-local-into-word-pointer-parameter-pushes-first-word.md): `ri(s)` with `p: *i64` / `*u8` /
# `**i64` / `*f64`, s an inline local (8 / 16 B), a by-value parameter, an inline global (a fn, top level), a capture,
# wrapped, a `*T` with T = i64, a method's parameter — "cannot pass 's' to a parameter that is not a pointer to its
# struct type in a call to 'ri' - pass &s for its address" (`_sarg_struct_other`, parse/fn/call_args.cyr); P1 the filed repro
# verbatim, P2-P16, P17 a `*Str` keeps 6.7.3's refusal; PK1 a handle, `&s`, a `*Pt`, `*Pt <- s`, an untyped parameter and `rg(s)` pass; PK2 a `Str` compiles.
# Mutations (each a scratch copy of the tree with the one change, this gate run with its compiler; 2026-10-15):
#   the tree before it (8abca341)                      -> RED 16: P1-P16 (each compiled)
#   `_sarg_byval_small` without the call               -> RED 16: P1-P16
#   `_sarg_struct_other` taking any struct-typed name (`_hl_name_ty`, no inline test) -> RED 2: PK1 (the handle
#                                                         refused), PK2 (the `Str` refused)
#   `_sarg_struct_other` without its `GFPSID` test     -> RED 1: P17 (2 errors: + this refusal)
#   real tree                                          -> GREEN (87 refusal rows, 35 acceptance rows)
#
# 6.7.14 — EVERY STRUCT VALUE INTO A POINTER OF ANOTHER KIND (issues/2026-10-15-struct-field-call-or-dereference-into-word-
# pointer-parameter-pushes-first-word.md; D5 (a) and 6.7.13's D31 already state the rule): a struct-typed field, a by-value
# struct call, a method / operator result, a `*S` / `**S` dereference — wrapped, 8 B, at top level, into a method's,
# a generic's, a `*u8` / `**i64` parameter, in a closure — "cannot pass 's' to a parameter that is not a pointer to its
# struct type in a call to 'ri' - a struct value is no address", once (`_sarg_sval_ptr`, parse/fn/call_args.cyr); V1 the filed
# repro verbatim (one error in each fn), V2-V17; VK1 / VK2 an address, a `*Pt`, a `*Pt` field, a `: *Pt` call and
# method, a `*i64` dereference pass; VK3 a `Str` field compiles.
# Mutations (2026-10-17, the gate run with each compiler):
#   the tree before it (the lane at 7c96547f)          -> RED 17: V1-V17 (each compiled)
#   `_sarg_sval_ptr` without its `_dx_plain` test      -> RED 1: VK3 (the `Str` field refused)
#   `_sarg_sval_ptr` refusing any argument it parses   -> RED 4: PK1 VK1 VK2 VK3 (a handle, `&s`, a `*Pt` field, a `: *Pt` call
#                                                         and method, an address, a `*i64` dereference, a scalar field refused)
#
# 6.7.14 (issues/archived/2026-10-16-struct-argument-refusal-names-method-result-by-mangled-name.md) — a method-result argument is
# named as the source spells it: R9 R23 R24 R24b R28b `Pt.dup` / `Pt.t1` / `Pt.v2` / `Pt.mq` (they printed `Pt_dup` ..),
# R9k a local named `Pt_dup` keeps its name. The multi-target rows are simd_pointer_param.sh SM. Mutations (measured):
#   `_sarg_ident_err` ignoring the call's fn          -> RED 5: R9 R23 R24 R24b R28b
#   `_expr_struct_sid` not recording it (`_ess_fi`)   -> RED 3: R23 R24 R24b
#
# 6.7.15 (issues/archived/2026-10-17-forward-call-struct-parameter-of-struct-declared-below-fn.md) — A CALL ABOVE A FN WHOSE
# PARAMETER NAMES A STRUCT DECLARED BELOW THAT FN reads the signature the definition reads (`_psig_reread`,
# src/frontend/parse/fn/def.cyr): FB1, the filed repro 2 verbatim, `h(t)` into `x: *R2` passes `&t` (77; refused "cannot
# pass 't' ... pass &t" before); FB2, another struct into such a `x: R2`, is refused as it is with R2 declared above
# (compiled clean before: pass 1 recorded no struct, so nothing was checked); FB3, a redefined callee whose FIRST
# definition names a struct below it, checks against its LAST definition's record (7). The run-time rows (8 / 16 / 24
# B, `*S`, a method, generic instances, a vector-named struct, ordinal 62, every return shape) are
# tests/tcyr/crossos/forward_call_struct_declared_below.tcyr. Mutations (each a one-change copy of the fixed src built
# by the fixed compiler; measured 2026-10-18):
#   `_psig_reread` returning at once                   -> RED 2: FB1 (refused) FB2 (compiled)
#   `_psig_one` without its last-definition test       -> RED 1: FB3 (refused: a different struct type)
# 6.7.15 (issues/archived/2026-10-17-struct-receive-and-return-refusals-name-method-result-by-mangled-name.md) — a DESTINATION's
# refusal names a method result as the source spells it too: the struct assignment (`w = s.dup()`), the small-struct
# return, a field, a `*T` / scalar declaration (D14 / D24) and assignment (D27), a struct literal's element and the
# top-level refusal print `Pt.dup` / `Pt.t1` / `Pt.mq` (they printed `Pt_dup` ..). DN1 the filed repro verbatim (its
# two lines), DN2-DN13 each destination, on x86_64 / aarch64 / cx / PE; DNK1-DNK4 a free fn whose name looks mangled
# (`Pt_add`, `Pt_p9`, `Pt_dup2`, `Pt_dup` itself) keeps it. Mutations (measured 2026-10-18, the gate run with each compiler):
#   the tree before it (89fd5ad53)                     -> RED 15: DN1 DN1b DN2-DN13 (each printed `Pt_dup` ..), x4
#   `_err_ident_fn` keying a free fn's report twice    -> RED 1: DNK1 (rc 1 and no error printed: the second key
#     (no `nm == noff` test)                              was the first's, so the report swallowed itself)
# DNW1-DNW3 (met in passing, its own commit): the refused record assignment `w = s.dup();` also printed "assigning
# non-pointer to typed pointer" — it went on to the 8-byte store; it now ends its statement at the refusal.
#   the commit before it (c9e95759d)                   -> RED 2: DNW1 DNW2 (the warning beside the refusal), x4
#
# 6.7.15 (issues/archived/2026-10-17-vector-dereference-refusal-names-operand-last-name.md): D15 / D18, a dereference taken by
# the address-passed arm (`_dro_check`), name the argument as written — '*(&p)', '**ppp' (they named 'p', 'ppp'); the
# multi-target rows are simd_pointer_param.sh OKN.
#
# 6.7.16 (issues/archived/2026-10-18-struct-value-dereference-refusals-name-operand-last-name.md) — EVERY STRUCT VALUE DEREFERENCE
# REFUSED BY ITS STRUCT IS NAMED AS THE SOURCE SPELLS IT, FROM ITS `*` (as the address-passed arm has since 6.7.15): the
# by-value argument (`_ess_anm`), the pointer-of-another-kind argument (`_sval_kind_err`), the small-struct and pointer-arm
# returns (`_ret_sid_refuse_d`), the assignment, field, declaration and top-level copies (`_hl_dname`, the `* IDENT` arms)
# — they quoted the operand's LAST name ('pu' for `*gu(pu)`, 't' for `*gt(&t)`, '*s' for `*gps(&s)`). Re-pinned: D1-D8
# D3b D13 D14 G4 V11; DS1 the filed repro verbatim (its four errors at their columns), DS2-DS17 each printer and
# spelling, DSK1 / DSK2 a name and a `*T` source that is no dereference keep their names — DS on the x86_64, aarch64, cx
# and PE compilers. Mutation (2026-10-19, a scratch tree with the src before the fix, the gate run from it):
#   the fix reverted                                    -> RED 31: the 13 re-pinned rows, DS1-DS3 DS4b DS5-DS17 (DS4's
#                                                          '**pp' reads the same either way)
#   real tree                                           -> GREEN (149 refusal rows — floor 149 — and 41 acceptance rows)
# DSW1-DSW4 (met in passing, its own commit): a refused dereference assignment, `l = *pq`, printed "assigning
# non-pointer to typed pointer" beside its refusal (the 8-byte store it fell to); `_asg_dstar` now marks the statement
# refused (`_asg_tup_refd`), as 6.7.15's DNW rows end `w = s.dup()`. Mutation (2026-10-19, the commit before it):
#   the line reverted                                   -> RED 3: DSW1-DSW3 (the warning beside the refusal), x4; DSW4
#                                                          (the for step) never warned
#   real tree                                           -> GREEN (153 refusal rows — floor 153 — and 41 acceptance rows)
#
# 6.7.16 (D97, the user's decision, 2026-10-20; issues/archived/2026-10-20-pointer-to-other-struct-argument-unchecked.md) — A
# POINTER TO ANOTHER STRUCT INTO A `*S` / `**S` PARAMETER IS REFUSED, in this gate's words, at the argument (`&y` named
# `y`): 6.7.3's "a typed pointer converts freely" (the user's, 2026-10-08) now holds into a BY-VALUE struct parameter
# only (R4b). `nc1(&y)` (`y: Box<Pt>`, `p: *Box<i64>`) read Pt's `y` as Box<i64>'s `n`, silently. PD1-PD3 the filed
# repros verbatim; PD4-PD17 every argument source the compiler types as a pointer to a struct (a `*Qd` local,
# parameter, global, capture, field, call, method, generic call, `pq + 0`, a wrap, `*ppq`, `&GQ`, `&q` of a capture,
# an if-expression, `self`) into every parameter path (a call, a tail call, a method's argument, an untyped `self`
# called by name, a named argument, an operator's right operand), `**` and `***`, generic instances both ways, a
# callee below the call; R4a, R13b and A6 re-pinned (they were accepted); PDK1-PDK5 the declared struct, an untyped
# pointer, `alloc()`, `0`, a generic's binding pass — PD / PDK on the x86_64, aarch64, cx and PE compilers.
# Mutations (2026-10-21, each a scratch copy of the tree with the one change, its compiler built from it, the gate
# run from the copy):
#   the tree before it (0e392a6dd's src)                -> RED 40: R4a R13b A6 PD1-PD17 but PD7 (a captured `*Qd`:
#                                                          6.7.3's capture arm refused it already)
#   `_pa_chk` returning 0                               -> RED 40: the same
#   `_pps_scan` recording nothing (pass 1)              -> RED 2: PD12b PD15d (a callee below its call)
#   `_pps_scan` asking `_targs_resolvable` unbound      -> RED 1: PD15d (a generic's base below its call)
#   `_pps_def_note` recording nothing (the definition)  -> RED 2: PD14 PD15e (a generic instance's `**T`)
#   `_pps_uself` answering 0                            -> RED 1: PD11b (`Pt_m(&q)`)
#   `_pa_amp` without its typed-pointer arm             -> RED 6: PD2 PD12 PD12b PD15c PD15d PD15e (`&q` of a `*S`)
#   `_pa_ie` answering 0                                -> RED 2: PD16 PD16b
#   `_op_rhs` without `_pa_chk`                         -> RED 1: PD11d
#   `_pa_chk` without its same-struct test (refusing    -> RED 28: PDK1 PDK3 PDK4 A1 A5 A6b and 22 rows a pointer to
#     every typed pointer of its depth)                    the declared struct reaches first (R13b R18g R18h B2 D3 D6
#                                                          D10 D17 G2 FB1 DS1-DS3 DS4b DS5 DS7 DS17 PD5 PD9 PD9c PD9d
#                                                          PD14); crossos/struct_arg_type_accepted.tcyr's D97 rows do
#                                                          not build (12 errors)
#   real tree                                           -> GREEN (194 refusal rows — floor 194 — and 44 acceptance rows)
#
# 6.7.17 (D10 / D11, the user's decisions, 2026-10-22; issues/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-
# a-word.md rows A1 / A2) — A POINTER TO ANOTHER STRUCT INTO A BY-VALUE STRUCT PARAMETER (of any size, a tuple, a `Str`
# handle; not a dyn, whose `&p` forms its object) IS REFUSED in this gate's words, and A POINTER OF ANOTHER DEPTH into
# any struct parameter is refused naming both types ("cannot pass '&pq', a '**Pt', to a '*Pt' parameter in a call to
# 'nc4' - a pointer of another depth"): `bq(u)` copied Pt's bytes as a Q (68), `nc4(&pq)` read pq's slot as the Pt (1),
# `nc2(pz)` read a Box as a pointer (139). `&h` of a handle is a `**S` (its `&` is the slot). R4b, B4 and D11 re-derived
# (they accepted a typed pointer of another struct, 6.7.3 - 6.7.16); small_struct_pointer_arg.tcyr's a_other rows
# dropped. PV1 / PX1 / PX2 the filed repros verbatim; PV2-PV13 every source and path into a by-value struct; PX3-PX11b
# every depth, source and path; PVK1-PVK6 the parameter's own struct and depth, `*pp` / `**pp`, a handle's `&h` into
# `**S`, a `*Str` into a `Str`, untyped, `0`, a dyn — PV / PX / PVK on the x86_64, aarch64, cx and PE compilers; the
# runtime half is crossos/struct_arg_type_accepted.tcyr's d10_* / d11_* rows. Mutations (2026-10-22, each a scratch
# copy of the tree with the one change, its compiler built from it, the gate run from the copy):
#   the tree before it (e65604d5d's parse/types.cyr)    -> RED 35: R4b B4 D11 PV1-PV13 but PV12 (a captured `*Pt`:
#                                                          6.7.3's capture arm refused it already) PX1-PX11b
#   `_pa_bv` answering 0 (no by-value arm)              -> RED 19: R4b B4 D11 PV1-PV13 but PV12, PX4 PX5 PX7b PX8
#   the depth test returning 0 (no `_pa_derr`)          -> RED 20: PX1-PX11b
#   `_pa_amp` without `_pa_hamp` (no handle arm)        -> RED 4: PX7 PX7b PX7c PX8
#   `_pa_bv` without its dyn test                       -> RED 1: PVK6 (crossos/dyn_objects.tcyr does not build)
#   real tree                                           -> GREEN (230 refusal rows — floor 230 — and 48 acceptance rows)
#
# 6.7.17 (D107, the user's decision, 2026-10-22: the vala review's blocked item) — A POINTER OF ANOTHER DEPTH INTO A
# STRUCT-POINTER DECLARATION is refused as the argument is, naming both types: "cannot initialise 'u: *Pt' from '&h', a
# '**Pt' - a pointer of another depth" (`_ppd_val` from `_vin_decl`, in a fn and after the first statement; the zone's
# `_ppd_zval`), both ways, every source `_pa_sid` types. PY1 the review's repro verbatim, PY2-PY12, PYK1, x86_64 /
# aarch64 / cx / PE. Mutations (2026-10-22, scratch copies, each compiler built from its copy):
#   the tree before it (D106's commit)                  -> RED 12: PY1-PY12 (compiled; PY1 exited 0 where 3 is right)
#   `_ppd_val` answering 0                              -> RED 12: PY1-PY12
#   `_ppd_zval` answering 0                             -> RED 1: PY8
#   real tree                                           -> GREEN (242 refusal rows — floor 242 — and 49 acceptance rows)
# 6.7.17 (D107's ASSIGNMENT twin, covered by D107) — `u = &h;` / `v = pp;` / `pp = u;` into a name declared a struct
# pointer of another depth (`_ppd_asg`, parse/types/ptr_ann.cyr), "cannot assign 'u: *Pt' from '&h', a '**Pt' - a pointer of
# another depth": PZ1-PZ7, PZK1. Mutations (2026-10-22, the same method):
#   the tree before it (the integration head)           -> RED 7: PZ1-PZ7 (compiled; PZ1 exited 88 where 6 is right)
#   `_ppd_asg` answering 0                              -> RED 7: PZ1-PZ7
#   real tree                                           -> GREEN (249 refusal rows — floor 249 — and 50 acceptance rows)
# 6.7.23 — the hint "pass &s for its address" is left out where `&s` is no address for the parameter (`_pps_other`,
# parse/types/ptr_ann.cyr): P18-P20. `_pps_other` answering 0 -> RED 3: each "advises an address".
#
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT

MA="to a parameter of a different struct type in a call to"
pass=0; fail=0; nrefuse=0; naccept=0

refuse() {  # $1 label  $2 expected message  $3 source — the message must be the ONE error
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    nerr=$(grep -c '^error' "$D/r.err" 2>/dev/null || true)
    if grep -q "$2" "$D/r.err" 2>/dev/null; then
        if [ -s "$D/r.bin" ]; then
            printf '  FAIL: %-46s reported but still emitted a binary\n' "$1"; fail=$((fail+1))
        elif [ "$nerr" != 1 ]; then
            printf '  FAIL: %-46s refused, then %s more error(s): %s\n' "$1" "$((nerr-1))" \
                "$(grep '^error' "$D/r.err" | sed -n 2p)"
            fail=$((fail+1))
        else
            printf '  ok(refused): %-40s\n' "$1"; pass=$((pass+1))
        fi
    else
        printf '  FAIL: %-46s not refused (rc=%s, first line: %s)\n' \
            "$1" "$rc" "$(grep -v '^note' "$D/r.err" 2>/dev/null | head -1 || echo '(no output)')"
        fail=$((fail+1))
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
        printf '  FAIL: %-46s CONTROL gave %s, want %s — the expectation is wrong\n' "$1" "$ctl" "$3"
        fail=$((fail+1)); return
    fi
    if [ "$got" = "$3" ]; then
        printf '  ok(accepted): %-39s exit=%s (control %s)\n' "$1" "$got" "$ctl"; pass=$((pass+1))
    else
        printf '  FAIL: %-46s exit=%s, want %s (control %s): %s\n' "$1" "$got" "$3" "$ctl" \
            "$(grep '^error' "$D/a.err" 2>/dev/null | head -1)"
        fail=$((fail+1))
    fi
}

compiles() {  # $1 label  $2 source — accepted: no error, a binary written (its value is not the point)
    naccept=$((naccept+1))
    printf '%s' "$2" > "$D/c.cyr"
    rc=0
    cat "$D/c.cyr" | "$CC" > "$D/c.bin" 2>"$D/c.err" || rc=$?
    if [ "$rc" = 0 ] && [ -s "$D/c.bin" ] && ! grep -q '^error' "$D/c.err"; then
        printf '  ok(compiles): %-39s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-46s refused (rc=%s): %s\n' "$1" "$rc" "$(grep '^error' "$D/c.err" | head -1)"
        fail=$((fail+1))
    fi
}

T='struct Pt { x; y; }
struct Q { a; b; c; }
struct S1 { u; }
struct T1 { w; }
struct V2 { a; b; }
struct Box<T> { v: T; n; }
struct H { p: Pt; q: Q; t: T1; s: S1; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 8; return b; }
fn mkp(): Pt { var p: Pt; p.x = 3; p.y = 4; return p; }
fn mkq(): Q { var q: Q; q.a = 1; q.b = 2; q.c = 7; return q; }
fn mkt1(): T1 { var t: T1; t.w = 9; return t; }
fn mks1(): S1 { var s: S1; s.u = 5; return s; }
fn bq(b: Q): i64 { return b.c; }
fn bqp(b: *Q): i64 { return b.c; }
fn bs(b: Box): i64 { return b.n; }
fn bi(b: Box<Pt>): i64 { return b.n; }
fn bs1(b: S1): i64 { return b.u; }
fn bs1p(b: *S1): i64 { return b.u; }
fn tt<T>(x: T, y: T): i64 { return y.y + 0; }
fn gx<T>(b: Box<T>): i64 { return b.n; }
impl Pt { fn dup(self): Pt { var r: Pt; r.x = self.x; r.y = self.y; return r; } }
impl Pt { fn takeq(self, b: Q): i64 { return b.c; } }
impl Pt { fn t1(self): T1 { var r: T1; r.w = self.x; return r; } }
impl Pt { fn s1(self): S1 { var r: S1; r.u = self.x; return r; } }
impl Pt { fn v2(self): V2 { var r: V2; r.a = self.x; r.b = self.y; return r; } }
impl Pt { fn mq(self): Q { var r: Q; r.a = self.x; r.b = self.y; r.c = 6; return r; } }
impl Q { fn cc(self): i64 { return self.c; } }
impl Q { fn cc2(self: Q): i64 { return self.c; } }
impl Q { fn useq(self, o: Q): i64 { return o.c; } }
fn Q_add(a: Q, b: Q): i64 { return a.a * 10 + b.c; }
fn S1_add(a: S1, b: S1): i64 { return a.u * 10 + b.u; }
'
PQ='var p: Pt; p.x = 3; p.y = 4; var q: Q; q.a = 1; q.b = 2; q.c = 7;'
TS='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
'
P62='a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21, a22, a23, a24, a25, a26, a27, a28, a29, a30, a31, a32, a33, a34, a35, a36, a37, a38, a39, a40, a41, a42, a43, a44, a45, a46, a47, a48, a49, a50, a51, a52, a53, a54, a55, a56, a57, a58, a59, a60, a61'
A62='0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61'

echo "=== the two filed repros (roadmap, found at the 6.7.1 open) ==="
refuse "R1 bq(p), a Pt into b: Q" "cannot pass 'p' $MA 'bq'" \
    'struct Pt { x; y; }
struct Q { a; b; c; }
fn bq(b: Q) { return b.c; }
fn main() {
    var p: Pt;
    p.x = 3; p.y = 4;
    var r = bq(p);
    return r;
}
var rr = main();
syscall(60, rr);
'
refuse "R2 bs(mk1(p)), a Box<Pt> into b: Box" "cannot pass 'mk1' $MA 'bs'" \
    'struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 8; return b; }
fn bs(b: Box) { return b.n; }
fn main() {
    var p: Pt;
    p.x = 3; p.y = 4;
    return bs(mk1(p));
}
var rr = main();
syscall(60, rr);
'

echo "=== names: locals, globals, captures, calls, method results (address-passed parameters) ==="
refuse "R3 a pointer-mode local" "cannot pass 'p' $MA 'bq'" \
    "include \"lib/alloc.cyr\"
${T}fn go(): i64 { var p: Pt = alloc(16); p.x = 3; p.y = 4; return bq(p); } syscall(60, go());"
# A typed POINTER to another struct: into a `*Q` refused since 6.7.16 (the user's D97: the PD rows), into a by-value Q
# since 6.7.17 (the user's D10, 2026-10-22: the PV rows; 6.7.3 - 6.7.16 it converted freely, the user's of 2026-10-08).
refuse "R4a a \`u: *Pt\` local into b: *Q (6.7.16, D97)" "cannot pass 'u' $MA 'bqp'" \
    "${T}fn go(): i64 { ${PQ} var u: *Pt = &p; return bqp(u); } syscall(60, go());"
refuse "R4b a \`u: *Pt\` local into b: Q (6.7.17, D10)" "cannot pass 'u' $MA 'bq'" \
    "${T}fn go(): i64 { ${PQ} var u: *Pt = &p; return bq(u); } syscall(60, go());"
refuse "R4c a named Pt into b: *Q (implicit &)" "cannot pass 'p' $MA 'bqp'" \
    "${T}fn go(): i64 { ${PQ} return bqp(p); } syscall(60, go());"
refuse "R5 a global, in a fn" "cannot pass 'G' $MA 'bq'" \
    "${T}var G = Pt { 3, 4 }; fn go(): i64 { return bq(G); } syscall(60, go());"
refuse "R6 a global, at top level" "cannot pass 'P0' $MA 'bq'" \
    "${T}var P0 = Pt { 3, 4 }; var r0 = bq(P0); syscall(60, r0);"
refuse "R7 a closure capture" "cannot pass 'p' $MA 'bq'" \
    "include \"lib/fnptr.cyr\"
${T}fn go(): i64 { ${PQ} var f = || bq(p); return fncall0(f); } syscall(60, go());"
refuse "R8 a free call returning Pt" "cannot pass 'mkp' $MA 'bq'" \
    "${T}fn go(): i64 { return bq(mkp()); } syscall(60, go());"
refuse "R9 a method result (Pt.dup)" "cannot pass 'Pt\.dup' $MA 'bq'" \
    "${T}fn go(): i64 { ${PQ} return bq(p.dup()); } syscall(60, go());"
refuse "R9k a local named Pt_dup keeps its name (6.7.14)" "cannot pass 'Pt_dup' $MA 'bq'" \
    "${T}fn go(): i64 { ${PQ} var a = p.dup(); var Pt_dup: Pt; return bq(Pt_dup); } syscall(60, go());"
refuse "R10 a method's ARGUMENT, p.takeq(r)" "cannot pass 'r' $MA 'Pt.takeq'" \
    "${T}fn go(): i64 { ${PQ} var r: Pt; return p.takeq(r); } syscall(60, go());"
refuse "R11 Q_cc(p), an untyped impl self" "cannot pass 'p' $MA 'Q.cc'" \
    "${T}fn go(): i64 { ${PQ} return Q_cc(p); } syscall(60, go());"
refuse "R12 Q_cc2(p), self: Q" "cannot pass 'p' $MA 'Q.cc2'" \
    "${T}fn go(): i64 { ${PQ} return Q_cc2(p); } syscall(60, go());"
refuse "R13a a tail call, by value (8 B)" "cannot pass 't' $MA 'bs1'" \
    "${T}fn f(t: T1): i64 { return bs1(t); } fn go(): i64 { var t: T1; t.w = 9; return f(t); } syscall(60, go());"
refuse "R13b a tail call, \`*Pt\` into b: *Q (6.7.16, D97)" "cannot pass 'u' $MA 'bqp'" \
    "${T}fn f(u: *Pt): i64 { return bqp(u); } fn go(): i64 { ${PQ} return f(&p); } syscall(60, go());"
refuse "R14 a forwarded by-value parameter" "cannot pass 'p' $MA 'bq'" \
    "${T}fn f(p: Pt): i64 { var r = bq(p); return r; } fn go(): i64 { ${PQ} return f(p); } syscall(60, go());"
refuse "R15 a callee defined AFTER the call (pass 1)" "cannot pass 'p' $MA 'later'" \
    "${T}fn go(): i64 { ${PQ} return later(p); } fn later(b: Q): i64 { return b.c; } syscall(60, go());"

echo "=== generics: an instance against its base, and the reverse ==="
refuse "R16 tt(p, q), T bound by p" "cannot pass 'q' $MA 'tt<Pt>'" \
    "${T}fn go(): i64 { ${PQ} return tt(p, q); } syscall(60, go());"
refuse "R17 a trait-bounded bb(p, q)" "cannot pass 'q' $MA 'bb<Pt>'" \
    "${T}trait Sh { fn sh(self): i64; }
impl Sh for Pt { fn sh(self): i64 { return self.y; } }
impl Sh for Q { fn sh(self): i64 { return self.c; } }
fn bb<T: Sh>(x: T, y: T): i64 { return y.sh(); }
fn go(): i64 { ${PQ} return bb(p, q); } syscall(60, go());"
refuse "R18 gx<Pt>(a Box<Q>)" "cannot pass 'bq2' $MA 'gx<Pt>'" \
    "${T}fn go(): i64 { ${PQ} var bq2: Box<Q> = mk1(q); return gx<Pt>(bq2); } syscall(60, go());"
# `gx(b)` did not infer T through `b: Box<T>`, so the BASE gx (T = i64, `b: Box`) was called with
# a Box<Pt> and read b.n at the base's offset — 4 (b.v.y) where 8 is right; refused here 6.7.3 -
# 6.7.7. Since 6.7.8 T is inferred through the struct carrier: `gx$Pt`, as `gx<Pt>(b)`.
accept "R18b gx(b), T inferred through Box<T> (6.7.8)" \
    "${T}fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return gx(b); } syscall(60, go());" \
    8 \
    "${T}fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return gx<Pt>(b); } syscall(60, go());"
# An `x: T` parameter binds T before a struct carrier does (6.7.8: what compiled keeps its meaning):
# the literal binds i64, the base takes `b: Box`, and the Box<Pt> is refused as before.
refuse "R18c g4(b, 7): an x: T parameter binds T first" "cannot pass 'b' $MA 'g4'" \
    "${T}fn g4<T>(b: Box<T>, x: T): i64 { return b.n; } fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return g4(b, 7); } syscall(60, go());"
# T nested a level deeper binds nothing — the base, refused (write `gn<Pt>(b)`).
refuse "R18d gn(b), T nested in Box<Pair<T>>" "cannot pass 'b' $MA 'gn'" \
    "${T}struct Pair<U> { a: U; b: U; } fn gn<T>(b: Box<Pair<T>>): i64 { return b.n; } fn go(): i64 { var b: Box<Pair<Pt>>; b.n = 8; return gn(b); } syscall(60, go());"
# A POINTER passed to a by-value `b: Box<T>` binds T from what it points at (6.7.9, the user's
# decision 2(b)): the parameter is address-passed, so `gx$Pt` receives the same address the base
# did — and reads it with Box<Pt>'s layout. 6.6.10 - 6.7.8 bound nothing: the i64 base read `b.n`
# at Box<i64>'s offset, b.v.y (4 for 8), silently.
accept "R18e a *Box<Pt> local into b: Box<T> binds Pt (6.7.9; was 4)" \
    "${T}fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); var bp: *Box<Pt> = &b; return gx(bp); } syscall(60, go());" \
    8 \
    "${T}fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); var bp: *Box<Pt> = &b; return gx<Pt>(bp); } syscall(60, go());"
accept "R18g &b, a *Box<Pt> parameter and a *Box<Pt>-returning call (6.7.9; was 444)" \
    "${T}fn pid(bp: *Box<Pt>): *Box<Pt> { return bp; } fn vp(bp: *Box<Pt>): i64 { return gx(bp); }
fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return gx(&b) * 100 + vp(&b) * 10 + gx(pid(&b)); } syscall(60, go() - 800);" \
    88 \
    "${T}fn pid(bp: *Box<Pt>): *Box<Pt> { return bp; } fn vp(bp: *Box<Pt>): i64 { return gx<Pt>(bp); }
fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return gx<Pt>(&b) * 100 + vp(&b) * 10 + gx<Pt>(pid(&b)); } syscall(60, go() - 800);"
# The filed repro, verbatim (issues/archived/2026-10-08-generic-inference-through-generic-struct-param.md).
RP="docs/development/issues/repros/2026-10-08-generic-inference-through-generic-struct-param.cyr"
accept "R18f the filed repro, verbatim" "$(cat "$RP")" 8 "$(sed 's/gx(b)/gx<Pt>(b)/' "$RP")"
# The 6.7.9 filed repro, verbatim (issues/archived/2026-10-10-pointer-into-byvalue-generic-carrier-runs-base.md):
# `gx(&b)`, a `*Box<Pt>` local and a `*Box<Pt>` parameter — 128 before (each read 4).
RP2="docs/development/issues/repros/2026-10-10-pointer-into-byvalue-generic-carrier-runs-base.cyr"
accept "R18h the 6.7.9 filed repro, verbatim (was 128)" "$(cat "$RP2")" 248 "$(sed 's/ gx(/ gx<Pt>(/g' "$RP2")"
# A GENERIC call's own result binds T as the instance it reaches (6.7.11, the user's decision A): it was
# typed by the callee BASE's return, the generic `Box`, so `gx(mk1(p))` reached gx's base and was refused
# against the real Box<Pt>, and the direct carrier `g(mk1(p))` minted `g$Box` (issues/2026-10-10-generic-
# call-result-as-carrier-argument-refused.md; R18i is its repro, verbatim).
RP3="docs/development/issues/repros/2026-10-10-generic-call-result-as-carrier-argument-refused.cyr"
accept "R18i gx(mk1(p)), the 6.7.11 filed repro, verbatim" "$(cat "$RP3")" 8 "$(sed 's/gx(mk1(p))/gx<Pt>(mk1(p))/' "$RP3")"
accept "R18j g(mk1(p)), g(mk1<Pt>(p)), gx(mk1(mk1(p))), gx(mk1<Pt>(p))" \
    "${T}fn g<T>(p: T): i64 { return p.n; }
fn go(): i64 { ${PQ} return g(mk1(p)) + g(mk1<Pt>(p)) * 2 + gx(mk1(mk1(p))) * 4 + gx(mk1<Pt>(p)) * 8; } syscall(60, go());" \
    120 \
    "${T}fn g<T>(p: T): i64 { return p.n; }
fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); var bb: Box<Box<Pt>> = mk1(b); return g(b) + g(b) * 2 + gx(bb) * 4 + gx(b) * 8; } syscall(60, go());"
# What the instance returns is still checked against the parameter: another type is refused by name.
refuse "R18k bi(mk1(q)), a Box<Q> from a generic call into b: Box<Pt>" "cannot pass 'mk1' $MA 'bi'" \
    "${T}fn go(): i64 { ${PQ} return bi(mk1(q)); } syscall(60, go());"
refuse "R18l gx<Pt>(mk1(q)): the explicit outer keeps its instance" "cannot pass 'mk1' $MA 'gx<Pt>'" \
    "${T}fn go(): i64 { ${PQ} return gx<Pt>(mk1(q)); } syscall(60, go());"
refuse "R19 a Box<Pt> local into b: Box" "cannot pass 'b' $MA 'bs'" \
    "${T}fn go(): i64 { ${PQ} var b: Box<Pt> = mk1(p); return bs(b); } syscall(60, go());"
refuse "R20 a Box local into b: Box<Pt>" "cannot pass 'b' $MA 'bi'" \
    "${T}fn go(): i64 { var b: Box; b.v = 1; b.n = 8; return bi(b); } syscall(60, go());"

echo "=== a by-value struct of 8 B or less (no address bit: never reached the old arms) ==="
refuse "R21 bs1(t), a T1 local" "cannot pass 't' $MA 'bs1'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; return bs1(t); } syscall(60, go());"
refuse "R22 bs1(mkt1())" "cannot pass 'mkt1' $MA 'bs1'" \
    "${T}fn go(): i64 { return bs1(mkt1()); } syscall(60, go());"
refuse "R23 bs1(p.t1()), an 8 B method result" "cannot pass 'Pt\.t1' $MA 'bs1'" \
    "${T}fn go(): i64 { ${PQ} return bs1(p.t1()); } syscall(60, go());"
refuse "R24 bs1(p.v2()), a 16 B method result" "cannot pass 'Pt\.v2' $MA 'bs1'" \
    "${T}fn go(): i64 { ${PQ} return bs1(p.v2()); } syscall(60, go());"
refuse "R24b bs1(p.mq()), a 24 B method result" "cannot pass 'Pt\.mq' $MA 'bs1'" \
    "${T}fn go(): i64 { ${PQ} return bs1(p.mq()); } syscall(60, go());"
refuse "R25 bs1(h.t), an 8 B field" "cannot pass 't' $MA 'bs1'" \
    "${T}fn go(): i64 { var h: H; h.t.w = 9; return bs1(h.t); } syscall(60, go());"
refuse "R26 bs1p(t), a T1 into b: *S1" "cannot pass 't' $MA 'bs1p'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; return bs1p(t); } syscall(60, go());"
refuse "R26b bs1(q), a Q into b: S1" "cannot pass 'q' $MA 'bs1'" \
    "${T}fn go(): i64 { ${PQ} return bs1(q); } syscall(60, go());"
refuse "R26c a T1 global, at top level" "cannot pass 'GT' $MA 'bs1'" \
    "${T}var GT = T1 { 9 }; var rr = bs1(GT); syscall(60, rr);"

echo "=== an operator's operands (parameters 0 and 1 of the operator fn) and a method's self ==="
refuse "R27 q + p with Q_add(a: Q, b: Q)" "cannot pass 'p' $MA 'Q_add'" \
    "${T}fn go(): i64 { ${PQ} return q + p; } syscall(60, go());"
refuse "R28 q + mkp()" "cannot pass 'mkp' $MA 'Q_add'" \
    "${T}fn go(): i64 { ${PQ} return q + mkp(); } syscall(60, go());"
refuse "R28b q + p.dup()" "cannot pass 'Pt\.dup' $MA 'Q_add'" \
    "${T}fn go(): i64 { ${PQ} return q + p.dup(); } syscall(60, go());"
refuse "R29 q + (p)" "cannot pass 'p' $MA 'Q_add'" \
    "${T}fn go(): i64 { ${PQ} return q + (p); } syscall(60, go());"
refuse "R30 s + t with S1_add (8 B)" "cannot pass 't' $MA 'S1_add'" \
    "${T}fn go(): i64 { var s: S1; s.u = 1; var t: T1; t.w = 9; return s + t; } syscall(60, go());"
refuse "R31 the LEFT operand: Pt_add(a: Q, b: Pt)" "cannot pass 'p' $MA 'Pt_add'" \
    "${T}fn Pt_add(a: Q, b: Pt): i64 { return a.c; } fn go(): i64 { ${PQ} return p + p; } syscall(60, go());"
refuse "R32 the receiver: p.weird() with self: Q" "cannot pass 'p' $MA 'Pt.weird'" \
    "${T}impl Pt { fn weird(self: Q): i64 { return self.c; } } fn go(): i64 { ${PQ} return p.weird(); } syscall(60, go());"

echo "=== a Str handle, and a struct past the per-fn masks' width ==="
refuse "R33a a Str local into b: Q" "cannot pass 's' $MA 'bq'" \
    "${TS}${T}fn go(): i64 { var s = str_from(\"abc\"); return bq(s); } syscall(60, go());"
refuse "R33b a Pt into s: Str" "cannot pass 'p' $MA 'sl'" \
    "${TS}${T}fn sl(s: Str): i64 { return str_len(s); } fn go(): i64 { ${PQ} return sl(p); } syscall(60, go());"
refuse "R34a an address-passed struct at ordinal 62" "cannot pass 'p' $MA 'take62'" \
    "${T}fn take62(${P62}, b: Q): i64 { return b.c; } fn go(): i64 { ${PQ} return take62(${A62}, p); } syscall(60, go());"
refuse "R34b a by-value 8 B struct at ordinal 65" "cannot pass 't' $MA 'take65'" \
    "${T}fn take65(${P62}, b0, b1, b2, b: S1): i64 { return b.u; } fn go(): i64 { var t: T1; t.w = 9; return take65(${A62}, 0, 0, 0, t); } syscall(60, go());"

echo "=== the same shapes with the declared type (no false refusal) ==="
accept "A1 names, global, capture, field, call, method" \
    "include \"lib/alloc.cyr\"
${T}var GQ = Q { 1, 2, 3 };
fn f(b: Q): i64 { return bq(b); }
fn go(): i64 { ${PQ} var qp: Q = alloc(24); qp.c = 4; var u: *Q = &q; var h: H; h.q.c = 5;
  var g = || bq(q);
  return bq(q) + bq(qp) + bqp(u) + bqp(q) + bq(GQ) + fncall0(g) + bq(h.q) + bq(mkq()) + bq(p.mq()) + p.takeq(q) + Q_cc(q) + Q_cc2(q) + q.useq(q) + f(q); }
syscall(60, go());" \
    88 \
    "${T}fn go(): i64 { return 7 + 4 + 7 + 7 + 3 + 7 + 5 + 7 + 6 + 7 + 7 + 7 + 7 + 7; } syscall(60, go());"
accept "A2 generics: instance, explicit, bound, base" \
    "${T}fn go(): i64 { ${PQ} var r: Pt; r.x = 5; r.y = 6; var b: Box<Pt> = mk1(p); var c: Box; c.n = 9;
  return tt(p, r) + bi(b) + bi(mk1(p)) + gx<Pt>(b) + gx<Pt>(mk1(p)) + bs(c); }
syscall(60, go());" \
    47 \
    "${T}fn go(): i64 { return 6 + 8 + 8 + 8 + 8 + 9; } syscall(60, go());"
accept "A3 by value, 8 B: local, call, method, field, *S1" \
    "${T}fn f(s: S1): i64 { return bs1(s); }
fn go(): i64 { ${PQ} var s: S1; s.u = 2; var h: H; h.s.u = 4;
  return bs1(s) + bs1(mks1()) + bs1(p.s1()) + bs1(h.s) + bs1p(s) + f(s); }
syscall(60, go());" \
    18 \
    "${T}fn go(): i64 { return 2 + 5 + 3 + 4 + 2 + 2; } syscall(60, go());"
accept "A4 operators and a chain" \
    "${T}fn Q_mul(a: Q, k): i64 { return a.c * k; }
impl V2 { fn s1(self): S1 { var r: S1; r.u = self.a + self.b; return r; } }
fn go(): i64 { ${PQ} var r: Q; r.a = 2; r.b = 0; r.c = 6; var s: S1; s.u = 1; var s2: S1; s2.u = 3;
  return q + r + (q * 2) + (s + s2) + (s + mks1()) + bs1(p.v2().s1()); }
syscall(60, go());" \
    65 \
    "${T}fn go(): i64 { return 16 + 14 + 13 + 15 + 7; } syscall(60, go());"
accept "A5 the untyped boundary: &q, an untyped name, fncall" \
    "include \"lib/fnptr.cyr\"
${T}fn go(): i64 { ${PQ} var u = &q; return bq(u) + bqp(&q) + fncall1(&bq, &q); }
syscall(60, go());" \
    21 \
    "${T}fn go(): i64 { return 7 * 3; } syscall(60, go());"
# A6: `&p` of a Pt into a `*Q` is a pointer to another struct — refused since 6.7.16 (the user's D97; it compiled);
# A6b the declared Q's `&q` passes.
refuse "A6 &p (a Pt) into b: *Q (6.7.16, D97)" "cannot pass 'p' $MA 'bqp'" \
    "${T}fn go(): i64 { ${PQ} return bqp(&p); } syscall(60, go());"
accept "A6b &q (the declared Q) into b: *Q" \
    "${T}fn go(): i64 { ${PQ} return bqp(&q); } syscall(60, go());" \
    7 \
    "${T}fn go(): i64 { return 7; } syscall(60, go());"
accept "A7 Str handles: a local, a call, an untyped name" \
    "${TS}${T}fn sl(s: Str): i64 { return str_len(s); }
fn go(): i64 { var s = str_from(\"abcd\"); var a: Q = alloc(24); a = str_from(\"xy\"); var u = a;
  return sl(s) + sl(str_from(\"abc\")) + sl(u); }
syscall(60, go());" \
    9 \
    "${T}fn go(): i64 { return 4 + 3 + 2; } syscall(60, go());"
accept "A8 the declared types past the masks' width" \
    "${T}fn take62(${P62}, b: Q): i64 { return b.c; } fn take65(${P62}, b0, b1, b2, b: S1): i64 { return b.u; }
fn go(): i64 { ${PQ} var s: S1; s.u = 5; return take62(${A62}, q) + take65(${A62}, 0, 0, 0, s); }
syscall(60, go());" \
    12 \
    "${T}fn go(): i64 { return 7 + 5; } syscall(60, go());"
accept "A9 a redefined fn: the call checks the LAST definition" \
    "${T}fn rf(p: S1): i64 { return p.u; }
fn go(): i64 { var t: T1; t.w = 9; return rf(t); }
fn rf(p: T1): i64 { return p.w + 1; }
syscall(60, go());" \
    10 \
    "${T}fn go(): i64 { return 9 + 1; } syscall(60, go());"

echo "=== 6.7.10 (B7-1b): a pointer into a by-value struct of 8 B or less passes the struct it points at ==="
# The filed repro, verbatim (docs/development/issues/archived/2026-10-11-typed-pointer-into-small-byvalue-struct-param.md):
# exit 0 through 6.7.9 — each callee read the pointer's bits as its struct. The control passes the structs.
RPB='include "lib/syscalls.cyr"
struct S1 { u; }
struct S4 { a: i32; }
fn bs1(b: S1): i64 { return b.u; }
fn bs4(b: S4): i64 { return b.a; }
fn go(): i64 {
    var s: S1; s.u = 5;
    var t: S4; t.a = 6;
    var sp: *S1 = &s;
    var tp: *S4 = &t;
    var r = 0;
    if (bs1(sp) == 5) { r = r + 1; }      # a `*S1` local into `b: S1` (8 B, passed by value)
    if (bs4(tp) == 6) { r = r + 10; }     # a `*S4` local into `b: S4` (4 B)
    if (bs1(&s) == 5) { r = r + 100; }    # `&s` into `b: S1`
    return r;
}
syscall(60, go());
'
accept "B1 the filed repro, verbatim (was 0)" "$RPB" 111 \
    "$(printf '%s' "$RPB" | sed 's/bs1(sp)/bs1(s)/; s/bs4(tp)/bs4(t)/; s/bs1(&s)/bs1(s)/')"
# The rows the filing asks for: a `*S1` local, `&s`, a `*S1` parameter, a call returning one, a
# generic instance — each the struct it points at (the control copies through the receive path).
accept "B2 a *S1 local, &s, a *S1 parameter, a *S1-returning call (was 0)" \
    "${T}fn sid(u: *S1): *S1 { return u; } fn vp(u: *S1): i64 { var r = bs1(u); return r; }
fn go(): i64 { var s: S1; s.u = 5; var sp: *S1 = &s; return bs1(sp) * 1000 + bs1(&s) * 100 + vp(&s) * 10 + bs1(sid(&s)); } syscall(60, go() - 5400);" \
    155 \
    "${T}fn go(): i64 { var s: S1; s.u = 5; var sp: *S1 = &s; var c: S1 = sp; return bs1(c) * 1000 + bs1(c) * 100 + bs1(c) * 10 + bs1(c); } syscall(60, go() - 5400);"
accept "B3 a generic instance: gw(wp), gw<i32>(wp) into w: W1<T> (was 0)" \
    "struct W1<T> { v: T; } fn gw<T>(w: W1<T>): i64 { return w.v; }
fn go(): i64 { var w: W1<i32>; w.v = 6; var wp: *W1<i32> = &w; return gw(wp) * 10 + gw<i32>(wp); } syscall(60, go());" \
    66 \
    "struct W1<T> { v: T; } fn gw<T>(w: W1<T>): i64 { return w.v; }
fn go(): i64 { var w: W1<i32>; w.v = 6; return gw(w) * 10 + gw<i32>(w); } syscall(60, go());"
# A typed pointer of ANOTHER struct is refused, as over 8 B (6.7.17, the user's D10; through 6.7.16 it converted and
# its bytes were read with the parameter's layout, 99).
refuse "B4 a *T1 into b: S1 (6.7.17, D10)" "cannot pass 'tp' $MA 'bs1'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return bs1(tp) * 10 + bs1(&t); } syscall(60, go());"
# An UNTYPED value is still the struct's word — only a typed pointer or `&x` is copied through.
accept "B5 the untyped boundary: an untyped local holding &s is its word" \
    "${T}fn go(): i64 { var s: S1; s.u = 5; var u = &s; if (bs1(u) == u) { return 7; } return 1; } syscall(60, go());" \
    7 \
    "${T}fn go(): i64 { var s: S1; s.u = 5; var u = &s; var c: S1; c.u = u; if (bs1(c) == u) { return 7; } return 1; } syscall(60, go());"

echo "=== 6.7.11: parentheses wrapping a whole argument into a by-value struct of 8 B or less ==="
# The filed repro, verbatim (issues/archived/2026-10-08-paren-arg-small-byval-struct-skips-type-check.md): it
# compiled and exited 7 (T1's word read as an S1) through 6.7.10, where `bs1(t)` was refused.
refuse "W1 the filed repro, verbatim: bs1((t))" "cannot pass 't' $MA 'bs1'" \
    'struct S1 { v; }
struct T1 { w; }
fn bs1(p: S1): i64 { return p.v; }
fn main(): i64 { var t: T1 = T1 { 7 }; return bs1((t)); }
syscall(60, main());
'
refuse "W2 bs1(((t)))" "cannot pass 't' $MA 'bs1'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; return bs1(((t))); } syscall(60, go());"
refuse "W3 bs1((mkt1()))" "cannot pass 'mkt1' $MA 'bs1'" \
    "${T}fn go(): i64 { return bs1((mkt1())); } syscall(60, go());"
refuse "W4 bs1(((mkt1())))" "cannot pass 'mkt1' $MA 'bs1'" \
    "${T}fn go(): i64 { return bs1(((mkt1()))); } syscall(60, go());"
refuse "W5 bs1((h.t)), an 8 B field" "cannot pass 't' $MA 'bs1'" \
    "${T}fn go(): i64 { var h: H; h.t.w = 9; return bs1((h.t)); } syscall(60, go());"
refuse "W6 bs1(((h.t)))" "cannot pass 't' $MA 'bs1'" \
    "${T}fn go(): i64 { var h: H; h.t.w = 9; return bs1(((h.t))); } syscall(60, go());"
refuse "W7 a T1 global, wrapped, at top level" "cannot pass 'GT' $MA 'bs1'" \
    "${T}var GT = T1 { 9 }; var rr = bs1((GT)); syscall(60, rr);"
refuse "W8 a tail call, wrapped" "cannot pass 't' $MA 'bs1'" \
    "${T}fn f(t: T1): i64 { return bs1((t)); } fn go(): i64 { var t: T1; t.w = 9; return f(t); } syscall(60, go());"
refuse "W9 a method's argument, wrapped" "cannot pass 't' $MA 'Pt.sk'" \
    "${T}impl Pt { fn sk(self, b: S1): i64 { return b.u; } } fn go(): i64 { ${PQ} var t: T1; t.w = 9; return p.sk((t)); } syscall(60, go());"
accept "W10 the declared type, wrapped: a local, a call, a field, a method result" \
    "${T}fn go(): i64 { ${PQ} var s: S1; s.u = 2; var h: H; h.s.u = 4;
  return bs1((s)) + bs1(((s))) + bs1((mks1())) + bs1(((mks1()))) + bs1((h.s)) + bs1((p.s1())); }
syscall(60, go());" \
    21 \
    "${T}fn go(): i64 { return 2 + 2 + 5 + 5 + 4 + 3; } syscall(60, go());"
# Not a wrap of the whole argument: an expression, as without the parentheses (an untyped word).
accept "W11 (t.w), (mkt1().w), (x) + 1: values, not wrapped struct sources" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; var x = 1; return bs1((t.w)) + bs1((mkt1().w)) + bs1((x) + 1); }
syscall(60, go());" \
    20 \
    "${T}fn go(): i64 { return 9 + 9 + 2; } syscall(60, go());"
# A tuple literal is not a wrap of its first element: the literal's own refusal, once, nothing more.
refuse "W12 bs1((mkt1(), 3)): the tuple literal's refusal only" "a tuple \`( .. )\` is a value only" \
    "${T}fn go(): i64 { return bs1((mkt1(), 3)); } syscall(60, go());"
refuse "W13 bs1((t, 3)): the tuple literal's refusal only" "a tuple \`( .. )\` is a value only" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; return bs1((t, 3)); } syscall(60, go());"

echo "=== 6.7.11: a whole dereference of another struct's pointer into a by-value struct of 8 B or less ==="
GW='struct W1<T> { v: T; }
fn gw<T>(w: W1<T>): i64 { if (w.v < 0) { return 1; } return 2; }
fn mkw(a): W1<i32> { var r: W1<i32>; r.v = a; return r; }
'
# The filed repro, verbatim (issues/archived/2026-10-13-dereference-of-other-struct-into-small-byvalue-param-decision.md):
# it compiled and exited 7 (U8's `u` read as an S8) through 6.7.10, where `take8(u)`, the 16 B `take(*pu)`
# and `var l: S8 = *pu;` were refused by name.
refuse "D1 the filed repro, verbatim: take8(*pu)" "cannot pass '\*pu' $MA 'take8'" \
    'struct S8 { v; }
struct U8 { u; }
fn take8(s: S8): i64 { return s.v; }
fn main(): i64 { var u: U8; u.u = 7; var pu: *U8 = &u; return take8(*pu); }
syscall(60, main());
'
DH='struct HP { pt: *T1; ps: *S1; }
fn gt(t: *T1): *T1 { return t; }
fn gs(s: *S1): *S1 { return s; }
'
refuse "D2 bs1((*tp))" "cannot pass '\*tp' $MA 'bs1'" \
    "${T}${DH}fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return bs1((*tp)); } syscall(60, go());"
refuse "D3 bs1(*gt(&t)), a : *T1 call" "cannot pass '\*gt(&t)' $MA 'bs1'" \
    "${T}${DH}fn go(): i64 { var t: T1; t.w = 9; return bs1(*gt(&t)); } syscall(60, go());"
refuse "D3b bs1(*gtg()), a : *T1 call with no argument" "cannot pass '\*gtg()' $MA 'bs1'" \
    "${T}${DH}var GTP: *T1 = 0; fn gtg(): *T1 { return GTP; } fn go(): i64 { var t: T1; t.w = 9; GTP = &t; return bs1(*gtg()); } syscall(60, go());"
refuse "D4 bs1(*hp.pt), a *T1 field" "cannot pass '\*hp\.pt' $MA 'bs1'" \
    "${T}${DH}fn go(): i64 { var t: T1; t.w = 9; var hp: HP; hp.pt = &t; return bs1(*hp.pt); } syscall(60, go());"
refuse "D5 bs1(*(tp + 0)), pointer arithmetic" "cannot pass '\*(tp + 0)' $MA 'bs1'" \
    "${T}${DH}fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return bs1(*(tp + 0)); } syscall(60, go());"
refuse "D6 a tail call, bs1(*tp) with tp: *T1 a parameter" "cannot pass '\*tp' $MA 'bs1'" \
    "${T}${DH}fn f(tp: *T1): i64 { return bs1(*tp); } fn go(): i64 { var t: T1; t.w = 9; return f(&t); } syscall(60, go());"
refuse "D7 bs1(*self) in an impl of T1" "cannot pass '\*self' $MA 'bs1'" \
    "${T}${DH}impl T1 { fn tk(self): i64 { return bs1(*self); } } fn go(): i64 { var t: T1; t.w = 9; return t.tk(); } syscall(60, go());"
# Into a `Str` handle parameter (any size of the pointee): it SIGSEGV'd (139) through 6.7.10, as `sl(p)` did before 6.7.3.
refuse "D8 sl(*tp) into s: Str" "cannot pass '\*tp' $MA 'sl'" \
    "${TS}${T}${DH}fn sl(s: Str): i64 { return str_len(s); } fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return sl(*tp); } syscall(60, go());"
# A generic carrier of the same instance: `*wp` binds T as `wp` does (the lane's review), so `gw$i32` reads
# the i32 -6 as negative — the base read W1<i32>'s word with W1<i64>'s layout (>= 0: 2, through 6.7.10).
accept "D9 gw(*wp) / gw((*wp)) bind T = i32 through the dereference, as gw(wp) does" \
    "${GW}fn go(): i64 { var w: W1<i32>; w.v = 0 - 6; var wp: *W1<i32> = &w; return gw(*wp) * 10 + gw((*wp)); } syscall(60, go());" \
    11 \
    "${GW}fn go(): i64 { var w: W1<i32>; w.v = 0 - 6; var wp: *W1<i32> = &w; return gw(wp) * 10 + gw(w); } syscall(60, go());"
accept "D10 the same struct: *sp, (*sp), *gs(&s), *hp.ps, *self, gw<i32>(*wp)" \
    "${T}${DH}struct W1<T> { v: T; } fn gw<T>(w: W1<T>): i64 { return w.v; }
impl S1 { fn tk(self): i64 { return bs1(*self); } }
fn go(): i64 { var s: S1; s.u = 2; var sp: *S1 = &s; var hp: HP; hp.ps = &s; var w: W1<i32>; w.v = 6; var wp: *W1<i32> = &w;
  return bs1(*sp) + bs1((*sp)) + bs1(*gs(&s)) + bs1(*hp.ps) + s.tk() + gw<i32>(*wp); }
syscall(60, go());" \
    16 \
    "${T}fn go(): i64 { return 2 + 2 + 2 + 2 + 2 + 6; } syscall(60, go());"
# The pointer itself is refused since 6.7.17 (the user's D10; it converted through 6.7.16); an untyped `*x` is the word
# it reads.
refuse "D11 bs1(tp) with tp: *T1 (6.7.17, D10)" "cannot pass 'tp' $MA 'bs1'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return bs1(tp); } syscall(60, go());"
accept "D11b bs1(*x) with x untyped is its word" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; var x = &t; return bs1(*x) * 11; } syscall(60, go());" \
    99 \
    "${T}fn go(): i64 { var s: S1; s.u = 9; return bs1(s) * 11; } syscall(60, go());"
# Not one whole dereference: an operator on it is its operator fn's result (6.7.10, decision 11), an i64 here.
accept "D12 bs1(*tp + 1) with T1_add returning i64: a value" \
    "${T}fn T1_add(a: T1, b): i64 { return a.w + b; } fn go(): i64 { var t: T1; t.w = 9; var tp: *T1 = &t; return bs1(*tp + 1); } syscall(60, go());" \
    10 \
    "${T}fn go(): i64 { var s: S1; s.u = 10; return bs1(s); } syscall(60, go());"

# 6.7.13 (issues/archived/2026-10-14-dereference-of-address-of-struct-faults.md): a dereference of an ADDRESS-OF, `*(&u)` /
# `*&u`, is the struct `u` names, so another struct's is refused by name as `take8(u)` is (through 6.7.12 the 8 B
# row compiled and passed U's bytes, the 16 B row SIGSEGV'd: the first word passed as the address), and a generic
# carrier binds T through it as `gw(w)` does (139 through 6.7.12).
refuse "D13 bs1(*(&t)), t: T1 into b: S1 (8 B)" "cannot pass '\*(&t)' $MA 'bs1'" \
    "${T}fn go(): i64 { var t: T1; t.w = 9; return bs1(*(&t)); } syscall(60, go());"
refuse "D14 bs1(*&t) at top level" "cannot pass '\*&GT1' $MA 'bs1'" \
    "${T}var GT1 = T1 { 9 }; var r = bs1(*&GT1); syscall(60, r);"
refuse "D15 bq(*(&p)), p: Pt into b: Q (over 8 B)" "cannot pass '\\*(&p)' $MA 'bq'" \
    "${T}fn go(): i64 { ${PQ} return bq(*(&p)); } syscall(60, go());"
accept "D16 gw(*(&w)) / gw(*&w) bind T = i32 through the address-of, as gw(w) does" \
    "${GW}fn go(): i64 { var w: W1<i32>; w.v = 0 - 6; return gw(*(&w)) * 10 + gw(*&w); } syscall(60, go());" \
    11 \
    "${GW}fn go(): i64 { var w: W1<i32>; w.v = 0 - 6; return gw(w) * 10 + gw(w); } syscall(60, go());"

# 6.7.13 (issues/archived/2026-10-15-vector-deref-through-address-of-or-double-pointer-into-vector-pointer-param.md, the struct
# analogue): `**pps` of a `pps: **S` is the struct S as an argument — its pin carries S (`_pp_psid`), the outer `*`
# reads it (`_dlo_ppsid`) — so `bqp(**ppq)` passes `*ppq` (it pushed Q's first field as the address: 139) and a `**Pt`
# is refused by name, as `bqp(*pp)` is.
accept "D17 bqp(**ppq), ppq: **Q into b: *Q passes *ppq" \
    "${T}fn go(): i64 { ${PQ} var pq: *Q = &q; var ppq: **Q = &pq; return bqp(**ppq) * 10 + bqp((**ppq)); } syscall(60, go());" \
    77 \
    "${T}fn go(): i64 { ${PQ} var pq: *Q = &q; return bqp(pq) * 10 + bqp(pq); } syscall(60, go());"
refuse "D18 bqp(**ppp), ppp: **Pt into b: *Q" "cannot pass '\\*\\*ppp' $MA 'bqp'" \
    "${T}fn go(): i64 { ${PQ} var pp: *Pt = &p; var ppp: **Pt = &pp; return bqp(**ppp); } syscall(60, go());"

echo "=== 6.7.11 (review): a wrapped or dereferenced argument binds a generic carrier's T ==="
# `gw((w))` and `gw((mkw(-6)))` call `gw$i32`, as `gw(w)` / `gw(mkw(-6))` do: the i32 -6 tests negative.
accept "G1 gw((w)), gw(((w))), gw((mkw(-6))), gw((GW)) bind T = i32" \
    "${GW}var GW: W1<i32> = W1<i32> { 0 };
fn go(): i64 { GW.v = 0 - 6; var w: W1<i32>; w.v = 0 - 6; return gw((w)) + gw(((w))) * 10 + gw((mkw(0 - 6))) * 100 + gw((GW)) * 1000 - 1000; } syscall(60, go());" \
    111 \
    "${GW}var GW: W1<i32> = W1<i32> { 0 };
fn go(): i64 { GW.v = 0 - 6; var w: W1<i32>; w.v = 0 - 6; return gw(w) + gw(w) * 10 + gw(mkw(0 - 6)) * 100 + gw(GW) * 1000 - 1000; } syscall(60, go());"
GB='var GB: Box<Pt> = Box<Pt> { 0, 0, 0 };
fn gpb(): *Box<Pt> { return &GB; }
fn gxp<T>(b: *Box<T>): i64 { return b.n; }
'
# Over 8 B (an address-passed carrier): refused through the base since 6.7.6 (wrapped) / 6.7.10 (`*bp`).
accept "G2 gx((b)), gx(*bp), gx((*bp)), gx(*gpb()), gxp((b)) bind T = Pt" \
    "${T}${GB}fn go(): i64 { GB.n = 8; var b: Box<Pt>; b.n = 8; var bp: *Box<Pt> = &b; return gx((b)) + gx(*bp) + gx((*bp)) + gx(*gpb()) + gxp((b)); } syscall(60, go());" \
    40 \
    "${T}${GB}fn go(): i64 { GB.n = 8; var b: Box<Pt>; b.n = 8; var bp: *Box<Pt> = &b; return gx(b) + gx(bp) + gx(&b) + gx(gpb()) + gxp(&b); } syscall(60, go());"
# Another struct, wrapped or dereferenced, binds nothing: the base meets it and refuses it by name.
refuse "G3 gw((t)) with t: T1" "cannot pass 't' $MA 'gw'" \
    "${T}${GW}fn go(): i64 { var t: T1; t.w = 7; return gw((t)); } syscall(60, go());"
refuse "G4 gw(*tp) with tp: *T1" "cannot pass '\*tp' $MA 'gw'" \
    "${T}${GW}fn go(): i64 { var t: T1; t.w = 7; var tp: *T1 = &t; return gw(*tp); } syscall(60, go());"
# A tuple literal is not a wrap of its first element: no T from `b`, the literal's refusal names the base.
refuse "G5 gx((b, 3)): the tuple literal's refusal, naming the base" "this parameter of 'gx' is not a tuple" \
    "${T}fn go(): i64 { var b: Box<Pt>; b.n = 8; return gx((b, 3)); } syscall(60, go());"

echo "=== 6.7.13 (D5 (a)): a struct value into a pointer of another kind (\`*i64\`, \`*u8\`, \`**T\`, \`*f64\`) ==="
# The filed repro, verbatim (issues/archived/2026-10-15-struct-local-into-word-pointer-parameter-pushes-first-word.md): it
# compiled with no diagnostic and pushed s's first field, 42, as the address — x86_64 139, aarch64 139, cx 253, PE 5.
# The user's decision D5 (a), 2026-10-15: refused by name, as D27 refuses a vector there and 6.7.3 a struct of
# another type into a `*S`. Every row below compiled (and faulted, or read through the first word) through 6.7.12.
MW="to a parameter that is not a pointer to its struct type in a call to"
refuse "P1 the filed repro, verbatim: ri(s), p: *i64" "cannot pass 's' $MW 'ri' - pass &s for its address" \
    'include "lib/syscalls.cyr"
struct Pt { x; y; }
fn ri(p: *i64): i64 { return *p; }
fn main(): i64 {
    var s: Pt;
    s.x = 42;
    s.y = 7;
    return ri(s);
}
var rc = main();
syscall(60, rc);
'
WP='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct P8 { x; }
var GW = Pt { 42, 7 };
var GW8 = P8 { 42 };
fn ri(p: *i64): i64 { return load64(p); }
fn ru(p: *u8): i64 { return load8(p); }
fn rpp(p: **i64): i64 { return 42; }
fn rf(p: *f64): i64 { return load64(p); }
fn rg<T>(p: *T): i64 { return load64(p); }
fn rl(p: *i64): i64 { return 0; }
fn rsp(p: *Str): i64 { return 42; }
impl Q { fn rd(self, p: *i64): i64 { return load64(p); } }
'
refuse "P2 ru(s), p: *u8 (16 B local)" "cannot pass 's' $MW 'ru'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return ru(s); } syscall(60, go());"
refuse "P3 rpp(s), p: **i64" "cannot pass 's' $MW 'rpp'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return rpp(s); } syscall(60, go());"
refuse "P4 rf(s), p: *f64" "cannot pass 's' $MW 'rf'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return rf(s); } syscall(60, go());"
refuse "P5 ri(s), an 8 B local" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn go(): i64 { var s: P8; s.x = 42; return ri(s); } syscall(60, go());"
refuse "P6 ru(s), an 8 B local into *u8" "cannot pass 's' $MW 'ru'" \
    "${T}${WP}fn go(): i64 { var s: P8; s.x = 42; return ru(s); } syscall(60, go());"
refuse "P7 ri(s), s a by-value parameter (16 B)" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn f(s: Pt): i64 { return ri(s); } fn go(): i64 { var s: Pt; s.x = 42; return f(s); } syscall(60, go());"
refuse "P8 ri(s), s a by-value parameter (8 B)" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn f(s: P8): i64 { return ri(s); } fn go(): i64 { var s: P8; s.x = 42; return f(s); } syscall(60, go());"
refuse "P9 ri(GW), an inline global in a fn" "cannot pass 'GW' $MW 'ri' - pass &GW for its address" \
    "${T}${WP}fn go(): i64 { return ri(GW); } syscall(60, go());"
refuse "P10 ri(GW8), an 8 B inline global at top level" "cannot pass 'GW8' $MW 'ri'" \
    "${T}${WP}var r = ri(GW8); syscall(60, r);"
refuse "P11 ri(s), a closure capture (16 B)" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; var c = || { return ri(s); }; return callptr(c); } syscall(60, go());"
refuse "P12 ri(s), a closure capture (8 B)" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn go(): i64 { var s: P8; s.x = 42; var c = || { return ri(s); }; return callptr(c); } syscall(60, go());"
refuse "P13 ri((s))" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return ri((s)); } syscall(60, go());"
refuse "P14 ri(((s))), 8 B" "cannot pass 's' $MW 'ri'" \
    "${T}${WP}fn go(): i64 { var s: P8; s.x = 42; return ri(((s))); } syscall(60, go());"
refuse "P15 rg<i64>(s), T = i64" "cannot pass 's' $MW 'rg'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return rg<i64>(s); } syscall(60, go());"
refuse "P16 q.rd(s), a method's pointer parameter" "cannot pass 's' $MW 'Q.rd'" \
    "${T}${WP}fn go(): i64 { var q: Q; var s: Pt; s.x = 42; return q.rd(s); } syscall(60, go());"
# A `*Str` parameter records the struct Str: another struct into it keeps 6.7.3's refusal, once (not two).
refuse "P17 rsp(s), p: *Str (6.7.3's words, once)" "cannot pass 's' $MA 'rsp'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return rsp(s); } syscall(60, go());"
# 6.7.23: into a pointer to another type `&s` is no address either (a `**Pt` refused it in turn), so the refusal gives
# no hint: a `**Pt`, a `**i64`, a `*fn`, wrapped. `ri(s)` keeps it (P1).
nohint() {   # the last refusal's error line ends at the callee
    if grep -q "^error.* - pass &" "$D/r.err"; then
        printf '  FAIL: %-46s advises an address: %s\n' "$1" "$(grep '^error' "$D/r.err" | head -1)"; fail=$((fail+1))
    else printf '  ok(no hint): %-40s\n' "$1"; pass=$((pass+1)); fi
}
refuse "P18 ppt(s), p: **Pt" "cannot pass 's' $MW 'ppt'" \
    "${T}${WP}fn ppt(p: **Pt): i64 { return 0; } fn go(): i64 { var s: Pt; s.x = 42; return ppt(s); } syscall(60, go());"
nohint "P18 ppt(s), p: **Pt"
refuse "P19 rpp((s)), p: **i64" "cannot pass 's' $MW 'rpp'" \
    "${T}${WP}fn go(): i64 { var s: Pt; s.x = 42; return rpp((s)); } syscall(60, go());"
nohint "P19 rpp((s)), p: **i64"
refuse "P20 rcb(s), p: *fn(i64): i64" "cannot pass 's' $MW 'rcb'" \
    "${T}${WP}fn rcb(p: *fn(i64): i64): i64 { return 0; } fn go(): i64 { var s: Pt; s.x = 42; return rcb(s); } syscall(60, go());"
nohint "P20 rcb(s), p: *fn(i64): i64"
# Controls: a handle's and a Str's word IS the address; `&s` and a `*Pt` pass the address; `*Pt` takes `&s` (6.6.20);
# an untyped parameter takes the word (not this rule); `rg(s)` infers T = Pt (a `*Pt`).
accept "PK1 a handle, &s, a *Pt local, *Pt <- s, an untyped parameter, rg(s), into *i64" \
    "${T}${WP}fn rpt(p: *Pt): i64 { return p.x; } fn rw(p): i64 { return p; }
fn go(): i64 { alloc_init(); var h: Pt = alloc(16); h.x = 42; var s: Pt; s.x = 42; var ps: *Pt = &s;
  return ri(h) + ri(&s) + ri(ps) + rpt(s) + rw(s) + rg(s) - 210; }
syscall(60, go());" \
    42 \
    "${T}fn go(): i64 { return 42; } syscall(60, go());"
# A `Str` is no struct value here (`_dx_plain`): it compiles as before (what its word is, the inline-Str item decides).
compiles "PK2 a Str local into *i64 / *u8 is not refused" \
    "${T}${WP}fn go(): i64 { alloc_init(); var s = str_from(\"hello\"); return rl(s) + ru(s); } syscall(60, go());"

echo "=== 6.7.14: every struct VALUE into a pointer of another kind — a field, a call, a method / operator result, a dereference ==="
# issues/archived/2026-10-15-struct-field-call-or-dereference-into-word-pointer-parameter-pushes-first-word.md: D5 (a) refused a struct
# NAME; a struct-typed field, a by-value struct call, a method or operator result and a `*S` dereference into `p: *i64`
# still pushed the value's first word as the address — x86_64 139, aarch64 139, cx 253, PE 5. The rule D5 (a) and 6.7.13's
# D31 (the vector twin, "at every source") state: refused, ONE error each, the value named without the `&` hint.
MV="to a parameter that is not a pointer to its struct type in a call to"
WX='struct W { s: Pt; }
struct WS { s: Pt; s8: P8; p: *Pt; n; }
struct W2 { s: Pt; }
var GW2 = W2 { 42, 7 };
fn mk(): Pt { var r: Pt; r.x = 42; r.y = 7; return r; }
fn mk8(): P8 { var r: P8; r.x = 42; return r; }
fn gps(): *Pt { return &GW; }
fn Pt_add(a: Pt, b: Pt): Pt { var r: Pt; r.x = a.x + b.x; r.y = a.y + b.y; return r; }
impl Pt { fn me(self: *Pt): *Pt { return self; } }
'
# The filed repro, verbatim: one error in each of f1 / f2 / f3 (lines 6, 7, 8), nothing else.
printf '%s' 'include "lib/syscalls.cyr"
struct Pt { x; y; }
struct W { s: Pt; }
fn ri(p: *i64): i64 { return load64(p); }
fn mk(): Pt { var r: Pt; r.x = 42; r.y = 7; return r; }
fn f1(): i64 { var w: W; w.s.x = 42; return ri(w.s); }
fn f2(): i64 { return ri(mk()); }
fn f3(): i64 { var s: Pt; s.x = 42; var pp: *Pt = &s; return ri(*pp); }
syscall(60, f1());     # f2() / f3() alike
' > "$D/v.cyr"
nrefuse=$((nrefuse+1))
rc=0
cat "$D/v.cyr" | "$CC" > "$D/v.bin" 2>"$D/v.err" || rc=$?
vl=$(grep '^error' "$D/v.err" | sed 's/^error:<source>:\([0-9]*\):.*/\1/' | tr '\n' ' ')
if [ "$rc" != 0 ] && [ ! -s "$D/v.bin" ] && [ "$vl" = "6 7 8 " ] \
   && grep -q "cannot pass 's' $MV 'ri'" "$D/v.err" && grep -q "cannot pass 'mk' $MV 'ri'" "$D/v.err" \
   && grep -q "cannot pass '\*pp' $MV 'ri'" "$D/v.err"; then
    printf '  ok(refused): %-40s\n' "V1 the filed repro, verbatim: f1 / f2 / f3 once each"; pass=$((pass+1))
else
    printf '  FAIL: %-46s rc=%s, error lines [%s]: %s\n' "V1 the filed repro, verbatim" "$rc" "$vl" "$(grep '^error' "$D/v.err" | head -1)"
    fail=$((fail+1))
fi
refuse "V2 ri(w.s), a struct-typed field" "cannot pass 's' $MV 'ri' - a struct value is no address" \
    "${T}${WP}${WX}fn go(): i64 { var w: W; w.s.x = 42; return ri(w.s); } syscall(60, go());"
refuse "V3 ri(mk()), a by-value struct call" "cannot pass 'mk' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { return ri(mk()); } syscall(60, go());"
refuse "V4 ri(*pp), a *Pt dereference" "cannot pass '\*pp' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var s: Pt; s.x = 42; var pp: *Pt = &s; return ri(*pp); } syscall(60, go());"
refuse "V5 ri((w.s)), wrapped" "cannot pass 's' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var w: W; w.s.x = 42; return ri((w.s)); } syscall(60, go());"
refuse "V6 ri(o.dup()), a method result" "cannot pass 'Pt.dup' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var o: Pt; o.x = 42; return ri(o.dup()); } syscall(60, go());"
refuse "V7 ri(**pp), a **Pt dereference" "cannot pass '\*\*pp' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var s: Pt; s.x = 42; var p: *Pt = &s; var pp: **Pt = &p; return ri(**pp); } syscall(60, go());"
refuse "V8 ri(a + b), an operator result" "cannot pass 'Pt_add' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var a: Pt; a.x = 40; var b: Pt; b.x = 2; return ri(a + b); } syscall(60, go());"
refuse "V9 ri(w.s8), an 8 B field" "cannot pass 's8' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var w: WS; w.s8.x = 42; return ri(w.s8); } syscall(60, go());"
refuse "V10 ri(mk8()), an 8 B call" "cannot pass 'mk8' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { return ri(mk8()); } syscall(60, go());"
refuse "V11 ri(*gps()), a : *Pt call dereferenced" "cannot pass '\*gps()' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { return ri(*gps()); } syscall(60, go());"
refuse "V12 ri(GW2.s) at top level" "cannot pass 's' $MV 'ri'" \
    "${T}${WP}${WX}var r = ri(GW2.s); syscall(60, r);"
refuse "V13 q.rd(w.s), a method's pointer parameter" "cannot pass 's' $MV 'Q.rd'" \
    "${T}${WP}${WX}fn go(): i64 { var q: Q; var w: W; w.s.x = 42; return q.rd(w.s); } syscall(60, go());"
refuse "V14 rg<i64>(w.s), T = i64" "cannot pass 's' $MV 'rg'" \
    "${T}${WP}${WX}fn go(): i64 { var w: W; w.s.x = 42; return rg<i64>(w.s); } syscall(60, go());"
refuse "V15 ru(mk()), p: *u8" "cannot pass 'mk' $MV 'ru'" \
    "${T}${WP}${WX}fn go(): i64 { return ru(mk()); } syscall(60, go());"
refuse "V16 rpp(w.s), p: **i64" "cannot pass 's' $MV 'rpp'" \
    "${T}${WP}${WX}fn go(): i64 { var w: W; w.s.x = 42; return rpp(w.s); } syscall(60, go());"
refuse "V17 ri(mk()) in a closure body" "cannot pass 'mk' $MV 'ri'" \
    "${T}${WP}${WX}fn go(): i64 { var c = || { return ri(mk()); }; return callptr(c); } syscall(60, go());"
# Controls: an address is no struct value — `&w + 0`, a `*Pt` local, a `*Pt` field, a `: *Pt` call and method, `&o`
# into `*i64` (42 each); a dereference of a `*i64`, a scalar field, `pi + 0` (the word, 42 each); a `Str` field into
# `*u8` compiles (no struct value, `_dx_plain`).
accept "VK1 &w + 0, a *Pt, a *Pt field, a : *Pt call and method, &o into *i64" \
    "${T}${WP}${WX}fn go(): i64 { var w: WS; w.s.x = 42; w.p = &GW; var o: Pt; o.x = 42; var ps: *Pt = &o;
  return ri(&w + 0) + ri(ps) + ri(w.p) + ri(gps()) + ri(o.me()) + ri(&o) - 210; }
syscall(60, go());" \
    42 \
    "${T}fn go(): i64 { return 42; } syscall(60, go());"
accept "VK2 *ppi (a *i64), a scalar field, pi + 0 into *i64" \
    "${T}${WP}${WX}fn go(): i64 { var x = 42; var pi: *i64 = &x; var ppi: **i64 = &pi; var w: WS; w.n = &x;
  return ri(*ppi) + ri(w.n) + ri(pi + 0) - 84; }
syscall(60, go());" \
    42 \
    "${T}fn go(): i64 { return 42; } syscall(60, go());"
compiles "VK3 a Str field into *u8 is not refused" \
    "${T}${WP}struct HS { t: Str; }
fn go(): i64 { alloc_init(); var h: HS; h.t = str_from(\"hi\"); return ru(h.t) * 0; } syscall(60, go());"

echo "=== 6.7.15: a callee whose parameter names a struct declared below it (FB) ==="
accept "FB1 the filed repro: h(t) into x: *R2, R2 below h" \
    'include "lib/syscalls.cyr"
fn main() { var t: R2 = R2 { 5, 7 }; return g(&t) * 10 + h(t); }
fn g(x: *R2): i64 { return x.b; }
fn h(x: *R2): i64 { return x.b; }
struct R2 { a; b; }
var r = main();
syscall(SYS_EXIT, r);
' \
    77 \
    'include "lib/syscalls.cyr"
struct R2 { a; b; }
fn main() { var t: R2 = R2 { 5, 7 }; return g(&t) * 10 + h(t); }
fn g(x: *R2): i64 { return x.b; }
fn h(x: *R2): i64 { return x.b; }
var r = main();
syscall(SYS_EXIT, r);
'
refuse "FB2 a Pt into x: R2, R2 below the callee" "cannot pass 'p' $MA 'g'" \
    'include "lib/syscalls.cyr"
struct Pt { x; y; }
fn main() { var p: Pt = Pt { 5, 7 }; return g(p); }
fn g(x: R2): i64 { return x.b; }
struct R2 { a; b; c; }
var r = main();
syscall(SYS_EXIT, r);
'
# A redefined callee: every call binds the LAST definition, so the record a forward call checks against is the last
# one's, never the first one's re-read (its `S8a` declared below it).
accept "FB3 a redefined callee whose first definition names a struct below" \
    'include "lib/syscalls.cyr"
struct S8b { v; }
fn c_rd(): i64 { var b: S8b = S8b { 5 }; return rd(b); }
fn rd(x: S8a): i64 { return x.u + 1; }
fn rd(x: S8b): i64 { return x.v + 2; }
struct S8a { u; }
syscall(60, c_rd());
' \
    7 \
    'include "lib/syscalls.cyr"
fn c_rd(): i64 { return 5 + 2; }
syscall(60, c_rd());
'

echo "=== 6.7.15: a DESTINATION's refusal names a method result as the source spells it (x86_64, aarch64, cx, PE) ==="
# issues/archived/2026-10-17-struct-receive-and-return-refusals-name-method-result-by-mangled-name.md: the struct assignment, the
# small-struct return, a field destination, a `*T` / scalar declaration or assignment (D24 / D27), a struct literal's
# element and the top-level refusal printed the struct-call record's fn — `Pt_dup` — where 6.7.14's argument and callee
# refusals print `Pt.dup`. The frontend's text: each row is compiled by the host compiler, the aarch64 and cx compilers
# built from this tree, and the host compiler for PE (CYRIUS_TARGET_WIN=1); one error each, no binary.
A64=""; CXC=""
if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then chmod +x "$D/cc_a64"; A64="$D/cc_a64"
else echo "  FAIL: src/main_aarch64.cyr did not build"; fail=$((fail+1)); fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ]; then chmod +x "$D/cc_cx"; CXC="$D/cc_cx"
else echo "  FAIL: src/main_cx.cyr did not build"; fail=$((fail+1)); fi
# refuse4 <label> <grep pattern> <source> [<error lines>] [nowarn]: on every target, rc != 0, no binary, the pattern in
# the errors, exactly <error lines> `^error` lines (1 by default), and with `nowarn` no `^warning` line.
refuse4() {
    printf '%s' "$3" > "$D/r4.cyr"
    want=${4:-1}
    nrefuse=$((nrefuse+1))
    bad=""
    for leg in x86 a64 cx pe; do
        rc=0
        case $leg in
            x86) "$CC" < "$D/r4.cyr" > "$D/r4.bin" 2> "$D/r4.err" || rc=$? ;;
            a64) [ -n "$A64" ] || continue; "$A64" < "$D/r4.cyr" > "$D/r4.bin" 2> "$D/r4.err" || rc=$? ;;
            cx)  [ -n "$CXC" ] || continue; "$CXC" < "$D/r4.cyr" > "$D/r4.bin" 2> "$D/r4.err" || rc=$? ;;
            pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/r4.cyr" > "$D/r4.bin" 2> "$D/r4.err" || rc=$? ;;
        esac
        n=$(grep -c '^error' "$D/r4.err" || true)
        if [ "$rc" = 0 ] || [ -s "$D/r4.bin" ] || [ "$n" != "$want" ] || ! grep -q "$2" "$D/r4.err"; then
            bad="$bad $leg(rc=$rc, $n error(s): $(grep '^error' "$D/r4.err" | head -1))"
        elif [ "${5:-}" = nowarn ] && grep -q '^warning' "$D/r4.err"; then
            bad="$bad $leg($(grep '^warning' "$D/r4.err" | head -1))"
        fi
    done
    if [ -z "$bad" ]; then printf '  ok(refused x4): %-37s\n' "$1"; pass=$((pass+1))
    else printf '  FAIL: %-46s%s\n' "$1" "$bad"; fail=$((fail+1)); fi
}
DN='struct Pt { x; y; }
struct Q { a; b; c; }
struct P8 { x; }
struct T1 { w; }
struct T2 { w; }
struct H { k; q: Q; t: T1; z; }
struct HP { k; p: Pt; z; }
impl Pt { fn dup(self): Pt { return self; } fn t1(self): T1 { var t: T1; return t; } fn mq(self): Q { var q: Q; return q; }
  fn p8(self): P8 { var r: P8; return r; } }
fn rd1(p: *P8): i64 { return p.x; }
'
# DN1: the filed repro, verbatim — its two refusals, in order, as the source spells each method.
printf '%s' 'struct Pt { x; y; }
struct Q { a; b; c; }
struct T1 { w; }
struct T2 { w; }
impl Pt { fn dup(self): Pt { return self; } fn t1(self): T1 { var t: T1; return t; } }
fn rt(s: *Pt): T2 { return s.t1(); }
fn run(): i64 {
    var s: Pt;
    var w: Q;
    w = s.dup();
    return 0;
}
syscall(60, run());
' > "$D/dn1.cyr"
refuse4 "DN1 the filed repro, verbatim: 2 lines" "6:28: .*got \`Pt\.t1\` (a \`T1\`)" "$(cat "$D/dn1.cyr")" 2
refuse4 "DN1b ... and its second line" "10:16: cannot copy 'Pt\.dup' into a variable of a different struct/vector type: 'w'" "$(cat "$D/dn1.cyr")" 2
refuse4 "DN2 w = s.dup(), a Pt into a Q local" "cannot copy 'Pt\.dup' into a variable of a different struct/vector type: 'w'" \
    "${DN}fn run(): i64 { var s: Pt; var w: Q; w = s.dup(); return 0; } syscall(60, run());"
refuse4 "DN3 return s.t1() from a T2 fn (8 B)" "got \`Pt\.t1\` (a \`T1\`)" \
    "${DN}fn rt(s: *Pt): T2 { return s.t1(); } syscall(60, 0);"
refuse4 "DN4 h.q = s.dup(), a field destination" "cannot copy 'Pt\.dup' into a struct field of a different struct type: 'q'" \
    "${DN}fn run(): i64 { var s: Pt; var h: H; h.q = s.dup(); return 0; } syscall(60, run());"
refuse4 "DN5 h.t = s.dup(), an 8 B field destination" "cannot copy 'Pt\.dup' into a struct field of a different struct type: 't'" \
    "${DN}fn run(): i64 { var s: Pt; var h: H; h.t = s.dup(); return 0; } syscall(60, run());"
refuse4 "DN6 var q: *Q = s.dup() (D14)" "cannot initialise 'q: \*Q' from 'Pt\.dup', which returns the struct 'Pt'" \
    "${DN}fn run(): i64 { var s: Pt; var q: *Q = s.dup(); return 0; } syscall(60, run());"
refuse4 "DN7 var x: i64 = s.mq() (D24)" "cannot initialise 'x: i64' from 'Pt\.mq', which returns the struct 'Q'" \
    "${DN}fn run(): i64 { var s: Pt; var x: i64 = s.mq(); return 0; } syscall(60, run());"
refuse4 "DN8 x = s.mq() into x: i64 (D27)" "cannot assign 'x: i64' from 'Pt\.mq', which returns the struct 'Q'" \
    "${DN}fn run(): i64 { var s: Pt; var x: i64 = 0; x = s.mq(); return x; } syscall(60, run());"
refuse4 "DN9 HP { 7, s.mq(), 8 }, a literal's element" "cannot copy 'Pt\.mq' into a struct field of a different struct type: 'p'" \
    "${DN}fn run(): i64 { var s = Pt { 1, 2 }; var g = HP { 7, s.mq(), 8 }; return g.k; } syscall(60, run());"
refuse4 "DN10 top level: H { 7, s.mq(), 8 }" "'Pt\.mq' returns a struct by value, and a struct result needs storage" \
    "${DN}var s = Pt { 1, 2 }; var G = H { 7, s.mq(), 0, 8 }; syscall(60, G.k);"
refuse4 "DN11 top level: rd1(s.p8()), an 8 B result" "'Pt\.p8' returns a struct by value, and a struct result needs storage" \
    "${DN}var s = Pt { 1, 2 }; var r = rd1(s.p8()); syscall(60, r);"
refuse4 "DN12 top level: (s.mq()).a" "'Pt\.mq' returns a struct by value, and a struct result needs storage" \
    "${DN}var s = Pt { 1, 2 }; var r = (s.mq()).a; syscall(60, r);"
refuse4 "DN13 top level: var G2: Q = s.mq()" "'Pt\.mq' returns a struct by value, and a struct result needs storage" \
    "${DN}var s = Pt { 1, 2 }; var G2: Q = s.mq(); syscall(60, 0);"
# DNW: the refused record assignment stores nothing — "assigning non-pointer to typed pointer" was printed beside the
# refusal (the 8-byte store it fell to), plain and in parentheses; DNW3 the for step.
refuse4 "DNW1 w = s.dup(): one error, no warning" "cannot copy 'Pt\\.dup' into a variable" \
    "${DN}fn run(): i64 { var s: Pt; var w: Q; w = s.dup(); return 0; } syscall(60, run());" 1 nowarn
refuse4 "DNW2 w = (s.dup()): one error, no warning" "cannot copy 'Pt\\.dup' into a variable" \
    "${DN}fn run(): i64 { var s: Pt; var w: Q; w = (s.dup()); return 0; } syscall(60, run());" 1 nowarn
refuse4 "DNW3 a for step w = s.dup(): one error" "cannot copy 'Pt\\.dup' into a variable" \
    "${DN}fn run(): i64 { var s: Pt; var w: Q; var i = 0; for (i = 0; i < 1; w = s.dup()) { i = 1; } return i; } syscall(60, run());" 1 nowarn
# A free fn whose name looks mangled keeps it: an operator fn `Pt_add`, and `Pt_p9` / `Pt_dup2` / `Pt_dup` called by name.
refuse4 "DNK1 w = a + b, the free operator fn Pt_add" "cannot copy 'Pt_add' into a variable of a different struct/vector type: 'w'" \
    "${DN}fn Pt_add(a: Pt, b: Pt): Pt { return a; } fn run(): i64 { var a: Pt; var b: Pt; var w: Q; w = a + b; return 0; } syscall(60, run());"
refuse4 "DNK2 top level: rd1(Pt_p9(s)), a free fn" "'Pt_p9' returns a struct by value, and a struct result needs storage" \
    "${DN}fn Pt_p9(a: Pt): P8 { var r: P8; return r; } var s = Pt { 1, 2 }; var r = rd1(Pt_p9(s)); syscall(60, r);"
refuse4 "DNK3 return Pt_dup2(*s) from a T2 fn" "got \`Pt_dup2\` (a \`T1\`)" \
    "${DN}fn Pt_dup2(a: Pt): T1 { var t: T1; return t; } fn rt(s: *Pt): T2 { return Pt_dup2(*s); } syscall(60, 0);"
refuse4 "DNK4 h.q = Pt_dup(s), a free fn named Pt_dup (no impl)" "cannot copy 'Pt_dup' into a struct field of a different struct type: 'q'" \
    "struct Pt { x; y; }
struct Q { a; b; c; }
struct H { k; q: Q; }
fn Pt_dup(a: Pt): Pt { return a; }
fn run(): i64 { var s: Pt; var h: H; h.q = Pt_dup(s); return 0; } syscall(60, run());"

echo "=== 6.7.16: a struct VALUE dereference refused by its struct is named as the source spells it (x86_64, aarch64, cx, PE) ==="
# issues/archived/2026-10-18-struct-value-dereference-refusals-name-operand-last-name.md: the by-value argument (`_ess_deref`), the
# pointer-of-another-kind argument, the small-struct and pointer-arm returns and every copy destination (`_hl_dstar_x`,
# the `* IDENT` declaration arms) quoted the operand's LAST name — `ri(*gps(&s))` '*s', `take8(*gu(pu))` 'pu', `return
# *gu(pu);` `*pu`, `var s: S8 = *h.pu;` 'pu' — where 6.7.15's address-passed arm already prints the source's spelling.
# DS1 the filed repro verbatim (its four errors, in order, at their columns), DS2-DS17 each printer and spelling.
DS='struct Pt { x; y; }
struct Q3 { a; b; c; }
struct P3 { x; y; z; }
struct U8 { u; }
struct S8 { s; }
struct T { k; }
struct O { s: P3; n; }
struct H { k; pu: *U8; }
impl T { fn take8(self, s: S8): i64 { return s.s; } }
fn take8(s: S8): i64 { return s.s; }
fn ri(p: *i64): i64 { return *p; }
fn ri2(p: *i64, q: *i64): i64 { return *p + *q; }
fn gu(p: *U8): *U8 { return p; }
fn gq(p: *Q3): *Q3 { return p; }
fn gps(p: *Pt): *Pt { return p; }
fn gpt(p: *Pt): *Pt { return p; }
'
printf '%s' 'include "lib/syscalls.cyr"
struct Pt { x; y; }
struct U8 { u; }
struct S8 { s; }
struct H { k; pu: *U8; }
fn ri(p: *i64): i64 { return *p; }
fn take8(s: S8): i64 { return s.s; }
fn gps(p: *Pt): *Pt { return p; }
fn gu(p: *U8): *U8 { return p; }
fn f1(): i64 { var s: Pt; return ri(*gps(&s)); }
fn f2(): i64 { var u: U8; var pu: *U8 = &u; return take8(*gu(pu)); }
fn f3(): S8 { var u: U8; var pu: *U8 = &u; return *gu(pu); }
fn f4(): i64 { var u: U8; var h: H; h.pu = &u; var s: S8 = *h.pu; return s.s; }
syscall(60, f1() + f2());
' > "$D/ds1.cyr"
nrefuse=$((nrefuse+1))
bad=""
for leg in x86 a64 cx pe; do
    rc=0
    case $leg in
        x86) "$CC" < "$D/ds1.cyr" > "$D/ds1.bin" 2> "$D/ds1.err" || rc=$? ;;
        a64) [ -n "$A64" ] || continue; "$A64" < "$D/ds1.cyr" > "$D/ds1.bin" 2> "$D/ds1.err" || rc=$? ;;
        cx)  [ -n "$CXC" ] || continue; "$CXC" < "$D/ds1.cyr" > "$D/ds1.bin" 2> "$D/ds1.err" || rc=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/ds1.cyr" > "$D/ds1.bin" 2> "$D/ds1.err" || rc=$? ;;
    esac
    at=$(grep '^error' "$D/ds1.err" | sed 's/^error:<source>:\([0-9]*:[0-9]*\):.*/\1/' | tr '\n' ' ')
    if [ "$rc" = 0 ] || [ -s "$D/ds1.bin" ] || [ "$at" != "10:37 11:58 12:51 13:58 " ] \
       || ! grep -q "10:37: cannot pass '\*gps(&s)' to a parameter that is not a pointer to its struct type in a call to 'ri'" "$D/ds1.err" \
       || ! grep -q "11:58: cannot pass '\*gu(pu)' $MA 'take8'" "$D/ds1.err" \
       || ! grep -q "12:51: .* got \`\*gu(pu)\` (a \`U8\`)" "$D/ds1.err" \
       || ! grep -q "13:58: cannot copy '\*h\.pu' into a variable of a different struct/vector type: 's'" "$D/ds1.err"; then
        bad="$bad $leg(rc=$rc, errors at [$at]: $(grep '^error' "$D/ds1.err" | head -1))"
    fi
done
if [ -z "$bad" ]; then printf '  ok(refused x4): %-37s\n' "DS1 the filed repro, verbatim (4 errors)"; pass=$((pass+1))
else printf '  FAIL: %-46s%s\n' "DS1 the filed repro, verbatim" "$bad"; fail=$((fail+1)); fi
refuse4 "DS2 t.take8(*gu(pu)), a method callee" "cannot pass '\*gu(pu)' $MA 'T\.take8'" \
    "${DS}fn go(): i64 { var u: U8; var pu: *U8 = &u; var t: T; return t.take8(*gu(pu)); } syscall(60, go());"
refuse4 "DS3 take8((*gu(pu))), wrapped" "cannot pass '\*gu(pu)' $MA 'take8'" \
    "${DS}fn go(): i64 { var u: U8; var pu: *U8 = &u; return take8((*gu(pu))); } syscall(60, go());"
refuse4 "DS4 ri(**pp) and ri((*gps(&s))), both in one call" "cannot pass '\*\*pp' to a parameter that is not" \
    "${DS}fn go(): i64 { var s: Pt; var p: *Pt = &s; var pp: **Pt = &p; return ri2(**pp, (*gpt(&s))); } syscall(60, go());" 2
refuse4 "DS4b ... the second argument named as its own" "cannot pass '\*gpt(&s)' to a parameter that is not" \
    "${DS}fn go(): i64 { var s: Pt; var p: *Pt = &s; var pp: **Pt = &p; return ri2(**pp, (*gpt(&s))); } syscall(60, go());" 2
refuse4 "DS5 return *gq(&q); from a P3 fn (over 8 B)" "got \`\*gq(&q)\` (a \`Q3\`)" \
    "${DS}fn f(): P3 { var q: Q3; return *gq(&q); } syscall(60, 0);"
refuse4 "DS6 return **pp; from a P3 fn" "got \`\*\*pp\` (a \`Q3\`)" \
    "${DS}fn f(): P3 { var q: Q3; var pq: *Q3 = &q; var pp: **Q3 = &pq; return **pp; } syscall(60, 0);"
refuse4 "DS7 return (*gu(pu)); from an S8 fn" "got \`\*gu(pu)\` (a \`U8\`)" \
    "${DS}fn f(): S8 { var u: U8; var pu: *U8 = &u; return (*gu(pu)); } syscall(60, 0);"
refuse4 "DS8 l = *gq(&q), an assignment" "cannot copy '\*gq(&q)' into a variable of a different struct/vector type: 'l'" \
    "${DS}fn go(): i64 { var q: Q3; var l: P3; l = *gq(&q); return l.x; } syscall(60, go());" 1
refuse4 "DS9 o.s = *gq(&q), a struct field" "cannot copy '\*gq(&q)' into a struct field of a different struct type: 's'" \
    "${DS}fn go(): i64 { var q: Q3; var o: O; o.s = *gq(&q); return o.n; } syscall(60, go());"
refuse4 "DS10 var l: P3 = *pq; (* IDENT, a local)" "cannot copy '\*pq' into a variable of a different struct/vector type: 'l'" \
    "${DS}fn go(): i64 { var q: Q3; var pq: *Q3 = &q; var l: P3 = *pq; return l.x; } syscall(60, go());"
refuse4 "DS11 var s: S8 = *pu; (8 B)" "cannot copy '\*pu' into a variable of a different struct/vector type: 's'" \
    "${DS}fn go(): i64 { var u: U8; var pu: *U8 = &u; var s: S8 = *pu; return s.s; } syscall(60, go());"
refuse4 "DS12 var l: P3 = *pq; in a closure (a capture)" "cannot copy '\*pq' into a variable of a different struct/vector type: 'l'" \
    "include \"lib/alloc.cyr\"
${DS}fn go(): i64 { var q: Q3; var pq: *Q3 = &q; var f = || { var l: P3 = *pq; return l.x; }; return callptr(f); } syscall(60, go());"
refuse4 "DS13 var l: P3 = *GPQ; in a fn (a global)" "cannot copy '\*GPQ' into a variable of a different struct/vector type: 'l'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GPQ: *Q3 = &GQ;
fn go(): i64 { var l: P3 = *GPQ; return l.x; } syscall(60, go());"
refuse4 "DS14 top level var GL: P3 = *GPQ; (the zone)" "cannot copy '\*GPQ' into a variable of a different struct/vector type: 'GL'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GPQ: *Q3 = &GQ;
var GL: P3 = *GPQ;
syscall(60, 0);"
refuse4 "DS15 top level var GL: P3 = *gq(&GQ); (the zone)" "cannot copy '\*gq(&GQ)' into a variable of a different struct/vector type: 'GL'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GL: P3 = *gq(&GQ);
syscall(60, 0);"
refuse4 "DS16 top level after a statement: var GL: P3 = (*GPQ);" "cannot copy '\*GPQ' into a variable of a different struct/vector type: 'GL'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GPQ: *Q3 = &GQ;
syscall(60, 0);
var GL: P3 = (*GPQ);"
refuse4 "DS16b top level after a statement: var GL: P3 = *GPQ;" "cannot copy '\*GPQ' into a variable of a different struct/vector type: 'GL'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GPQ: *Q3 = &GQ;
syscall(60, 0);
var GL: P3 = *GPQ;"
refuse4 "DS17 a span over a comment and a line break: one space" "cannot pass '\*gu( pu)' $MA 'take8'" \
    "${DS}fn go(): i64 { var u: U8; var pu: *U8 = &u; return take8(*gu(  # a comment
  pu)); } syscall(60, go());"
# DSW (met in passing, its own commit): the refused dereference ASSIGNMENT also printed "assigning non-pointer to typed
# pointer" — it went on to the 8-byte store (as 6.7.15's DNW `w = s.dup()` did); it now ends at the refusal.
refuse4 "DSW1 l = *pq: one error, no warning" "cannot copy '\*pq' into a variable" \
    "${DS}fn go(): i64 { var q: Q3; var pq: *Q3 = &q; var l: P3; l = *pq; return l.x; } syscall(60, go());" 1 nowarn
refuse4 "DSW2 s = *pu (8 B): one error, no warning" "cannot copy '\*pu' into a variable" \
    "${DS}fn go(): i64 { var u: U8; var pu: *U8 = &u; var s: S8; s = *pu; return s.s; } syscall(60, go());" 1 nowarn
refuse4 "DSW3 l = ((*gq(&q))): one error, no warning" "cannot copy '\*gq(&q)' into a variable" \
    "${DS}fn go(): i64 { var q: Q3; var l: P3; l = ((*gq(&q))); return l.x; } syscall(60, go());" 1 nowarn
refuse4 "DSW4 a for step l = *pq: one error, no warning" "cannot copy '\*pq' into a variable" \
    "${DS}fn go(): i64 { var q: Q3; var pq: *Q3 = &q; var l: P3; var i = 0; for (i = 0; i < 1; l = *pq) { i = 1; } return i; } syscall(60, go());" 1 nowarn
# Controls: a name keeps its own spelling, and so does a `*T` source that is no dereference (`_hl_psrc`).
refuse4 "DSK1 var l: P3 = q; (a name, no dereference)" "cannot copy 'q' into a variable of a different struct/vector type: 'l'" \
    "${DS}fn go(): i64 { var q: Q3; var l: P3 = q; return l.x; } syscall(60, go());"
refuse4 "DSK2 l = GPQ (a *Q3 global, no dereference)" "cannot copy 'GPQ' into a variable of a different struct/vector type: 'l'" \
    "${DS}var GQ = Q3 { 1, 2, 3 };
var GPQ: *Q3 = &GQ;
fn go(): i64 { var l: P3; l = GPQ; return l.x; } syscall(60, go());"

echo "=== 6.7.16 (D97): a pointer to another struct into a \`*S\` / \`**S\` parameter (x86_64, aarch64, cx, PE) ==="
# issues/archived/2026-10-20-pointer-to-other-struct-argument-unchecked.md — refused at the argument in 6.7.3's words (`_pa_chk`,
# parse/types/ptr_ann.cyr); PD1-PD3 the filed repros verbatim. accept4: no error on each compiler, and the x86_64 binary's exit.
accept4() {  # $1 label  $2 source  $3 expected x86_64 exit
    printf '%s' "$2" > "$D/k4.cyr"
    naccept=$((naccept+1))
    bad=""
    for leg in x86 a64 cx pe; do
        rc=0
        case $leg in
            x86) "$CC" < "$D/k4.cyr" > "$D/k4.bin" 2> "$D/k4.err" || rc=$? ;;
            a64) [ -n "$A64" ] || continue; "$A64" < "$D/k4.cyr" > "$D/k4.bin" 2> "$D/k4.err" || rc=$? ;;
            cx)  [ -n "$CXC" ] || continue; "$CXC" < "$D/k4.cyr" > "$D/k4.bin" 2> "$D/k4.err" || rc=$? ;;
            pe)  CYRIUS_TARGET_WIN=1 "$CC" < "$D/k4.cyr" > "$D/k4.bin" 2> "$D/k4.err" || rc=$? ;;
        esac
        if [ "$rc" != 0 ] || [ ! -s "$D/k4.bin" ] || grep -q '^error' "$D/k4.err"; then
            bad="$bad $leg(rc=$rc: $(grep '^error' "$D/k4.err" | head -1))"
        fi
    done
    got=$(_run "$D/k4.cyr")
    [ "$got" = "$3" ] || bad="$bad x86-run(exit $got, want $3)"
    if [ -z "$bad" ]; then printf '  ok(accepted x4): %-36s exit=%s\n' "$1" "$got"; pass=$((pass+1))
    else printf '  FAIL: %-46s%s\n' "$1" "$bad"; fail=$((fail+1)); fi
}
refuse4 "PD1 the filed repro 1: nc1(&y), a Box<Pt> into *Box<i64>" "cannot pass 'y' $MA 'nc1'" \
'include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn nc1(p: *Box<i64>): i64 { return p.n; }
fn main(): i64 { var y: Box<Pt>; y.v.x = 1; y.v.y = 2; y.n = 9; return nc1(&y); }
syscall(60, main());
'
refuse4 "PD2 the filed repro 2: nc2(&q), a **Box<Pt> into **Box<i64>" "cannot pass 'q' $MA 'nc2'" \
'include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn nc2(pp: **Box<i64>): i64 { var p: *Box<i64> = *pp; return p.n; }
fn main(): i64 { var y: Box<Pt>; y.v.x = 1; y.v.y = 2; y.n = 9; var q: *Box<Pt> = &y; return nc2(&q); }
syscall(60, main());
'
refuse4 "PD3 the filed repro 3: nc4(&q), a Qd into *Pt" "cannot pass 'q' $MA 'nc4'" \
'include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Qd { a; b; c; }
fn nc4(p: *Pt): i64 { return p.y; }
fn main(): i64 { var q: Qd; q.a = 1; q.b = 2; q.c = 3; return nc4(&q); }
syscall(60, main());
'
PD='include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
struct Qd { a; b; c; }
struct Box<T> { v: T; n; }
struct W { pq: *Qd; ppq: **Qd; }
var GQ = Qd { 1, 2, 3 };
var GPQ: *Qd = &GQ;
fn nc4(p: *Pt): i64 { return p.y; }
fn n2(pp: **Pt): i64 { var p: *Pt = *pp; return p.y; }
fn n3(ppp: ***Pt): i64 { return 3; }
fn mkpq(q: *Qd): *Qd { return q; }
fn gid<T>(p: *T): *T { return p; }
fn gb<T>(p: *Box<T>): i64 { return p.n; }
fn gt<T>(p: *T): i64 { return sizeof(T); }
fn gpp<T>(pp: **Box<T>): i64 { var p: *Box<T> = *pp; return p.n; }
fn nbp(p: *Box<Pt>): i64 { return p.n; }
impl Pt { fn m(self): i64 { return self.y; } fn ad(self, o: *Pt): i64 { return self.y + o.y; } }
impl Qd { fn gq(self): *Qd { return self; } }
fn Pt_add(a: Pt, b: *Pt): i64 { return a.y + b.y; }
'
refuse4 "PD4 a \`*Qd\` local" "cannot pass 'pq' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; return nc4(pq); } syscall(60, go());"
refuse4 "PD5 a \`*Qd\` parameter, a tail call" "cannot pass 'pq' $MA 'nc4'" \
    "${PD}fn f(pq: *Qd): i64 { return nc4(pq); } fn go(): i64 { var q: Qd; return f(&q); } syscall(60, go());"
refuse4 "PD6 &GQ of a struct global, in a fn" "cannot pass 'GQ' $MA 'nc4'" \
    "${PD}fn go(): i64 { return nc4(&GQ); } syscall(60, go());"
refuse4 "PD6b a \`*Qd\` global" "cannot pass 'GPQ' $MA 'nc4'" \
    "${PD}fn go(): i64 { return nc4(GPQ); } syscall(60, go());"
refuse4 "PD6c &GQ at top level" "cannot pass 'GQ' $MA 'nc4'" \
    "${PD}var r0 = nc4(&GQ); syscall(60, r0);"
refuse4 "PD7 a closure: a captured \`*Qd\`" "cannot pass 'pq' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var f = || nc4(pq); return fncall0(f); } syscall(60, go());"
refuse4 "PD7b a closure: &q of a captured Qd" "cannot pass 'q' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var f = || nc4(&q); return fncall0(f); } syscall(60, go());"
refuse4 "PD8 a \`*Qd\` field" "cannot pass 'w\.pq' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var w: W; w.pq = &q; return nc4(w.pq); } syscall(60, go());"
refuse4 "PD8b a \`**Qd\` field into **Pt" "cannot pass 'w\.ppq' $MA 'n2'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var w: W; w.ppq = &pq; return n2(w.ppq); } syscall(60, go());"
refuse4 "PD9 a \`: *Qd\` call" "cannot pass 'mkpq(&q)' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(mkpq(&q)); } syscall(60, go());"
refuse4 "PD9b a \`: *Qd\` method" "cannot pass 'q\.gq()' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(q.gq()); } syscall(60, go());"
refuse4 "PD9c a generic \`: *T\` call, explicit" "cannot pass 'gid<Qd>(&q)' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(gid<Qd>(&q)); } syscall(60, go());"
refuse4 "PD9d a generic \`: *T\` call, inferred" "cannot pass 'gid(&q)' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(gid(&q)); } syscall(60, go());"
refuse4 "PD10 pointer arithmetic pq + 0" "cannot pass 'pq + 0' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; return nc4(pq + 0); } syscall(60, go());"
refuse4 "PD10b wrapped ((&q))" "cannot pass 'q' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(((&q))); } syscall(60, go());"
refuse4 "PD10c *ppq of a **Qd" "cannot pass '\*ppq' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var ppq: **Qd = &pq; return nc4(*ppq); } syscall(60, go());"
refuse4 "PD10d a **Qd local into **Pt" "cannot pass 'ppq' $MA 'n2'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var ppq: **Qd = &pq; return n2(ppq); } syscall(60, go());"
refuse4 "PD10e *(&ppq) into **Pt" "cannot pass '\*(&ppq)' $MA 'n2'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var ppq: **Qd = &pq; return n2(*(&ppq)); } syscall(60, go());"
refuse4 "PD11 a method's argument p.ad(&q)" "cannot pass 'q' $MA 'Pt\.ad'" \
    "${PD}fn go(): i64 { var p = Pt { 1, 3 }; var q: Qd; return p.ad(&q); } syscall(60, go());"
refuse4 "PD11b Pt_m(&q): an untyped self by name" "cannot pass 'q' $MA 'Pt\.m'" \
    "${PD}fn go(): i64 { var q: Qd; return Pt_m(&q); } syscall(60, go());"
refuse4 "PD11c a named argument nc4(p: &q)" "cannot pass 'q' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; return nc4(p: &q); } syscall(60, go());"
refuse4 "PD11d an operator's right operand p + &q" "cannot pass 'q' $MA 'Pt_add'" \
    "${PD}fn go(): i64 { var p = Pt { 1, 3 }; var q: Qd; return p + &q; } syscall(60, go());"
refuse4 "PD11e self of another struct, in its method" "cannot pass 'self' $MA 'nc4'" \
    "${PD}impl Qd { fn f(self): i64 { return nc4(self); } } fn go(): i64 { var q: Qd; return q.f(); } syscall(60, go());"
refuse4 "PD12 &ppq, a ***Qd into ***Pt" "cannot pass 'ppq' $MA 'n3'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var ppq: **Qd = &pq; return n3(&ppq); } syscall(60, go());"
refuse4 "PD12b a **Pt callee below the call (pass 1)" "cannot pass 'pq' $MA 'later2'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; return later2(&pq); }
fn later2(pp: **Pt): i64 { var p: *Pt = *pp; return p.y; } syscall(60, go());"
refuse4 "PD13 the \`x: T\` binding over a *Box<i32> carrier" "cannot pass 'bi' $MA 'g4sz'" \
    "${PD}fn g4sz<T>(b: *Box<T>, x: T): i64 { return sizeof(T); }
fn go(): i64 { var bi: Box<i32>; bi.v = 7; bi.n = 8; return g4sz(&bi, 5); } syscall(60, go());"
refuse4 "PD14 a *Bx<Q2> carrier's T, then a **P3" "cannot pass 'pps' $MA 'gi_both<Q2>'" \
    "${PD}struct P3 { a; b; c; }
struct Q2 { u; v; }
struct Bx<T> { v: T; w: T; }
fn gi_both<T>(b: *Bx<T>, pp: **T): i64 { return sizeof(T); }
fn go(): i64 { var s: P3; var ps: *P3 = &s; var pps: **P3 = &ps; var bq: Bx<Q2>; return gi_both(&bq, pps); } syscall(60, go());"
refuse4 "PD15 gb<i64>(&y): *Box<i64> against a Box<Pt>" "cannot pass 'y' $MA 'gb'" \
    "${PD}fn go(): i64 { var y: Box<Pt>; y.n = 9; return gb<i64>(&y); } syscall(60, go());"
refuse4 "PD15b gt<Pt>(&q)" "cannot pass 'q' $MA 'gt<Pt>'" \
    "${PD}fn go(): i64 { var q: Qd; return gt<Pt>(&q); } syscall(60, go());"
refuse4 "PD15c gpp<i64>(&py): **Box<i64> against a **Box<Pt>" "cannot pass 'py' $MA 'gpp'" \
    "${PD}fn go(): i64 { var y: Box<Pt>; var py: *Box<Pt> = &y; return gpp<i64>(&py); } syscall(60, go());"
refuse4 "PD15d a generic below its call: glater<i64>(&py)" "cannot pass 'py' $MA 'glater'" \
    "${PD}fn go(): i64 { var y: Box<Pt>; var py: *Box<Pt> = &y; return glater<i64>(&py); }
fn glater<T>(pp: **Box<T>): i64 { return 5; } syscall(60, go());"
refuse4 "PD15e glater<Qd>(&py)" "cannot pass 'py' $MA 'glater<Qd>'" \
    "${PD}fn go(): i64 { var y: Box<Pt>; var py: *Box<Pt> = &y; return glater<Qd>(&py); }
fn glater<T>(pp: **Box<T>): i64 { return 5; } syscall(60, go());"
refuse4 "PD16 an if-expression of \`*Qd\` branches" "cannot pass 'if (c == 1) { pq } else { pq }' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var pq: *Qd = &q; var c = 1; return nc4(if (c == 1) { pq } else { pq }); } syscall(60, go());"
refuse4 "PD16b ... of &q branches, an elif" "cannot pass 'if (c == 1) { &q } elif (c == 2) { &q } else { (&q) }' $MA 'nc4'" \
    "${PD}fn go(): i64 { var q: Qd; var c = 1; return nc4(if (c == 1) { &q } elif (c == 2) { &q } else { (&q) }); } syscall(60, go());"
refuse4 "PD17 the reverse: a Box<i64> into *Box<Pt>" "cannot pass 'z' $MA 'nbp'" \
    "${PD}fn go(): i64 { var z: Box<i64>; z.n = 9; return nbp(&z); } syscall(60, go());"
accept4 "PDK1 the declared struct: &p, a *Pt, a **Pt" \
    "${PD}fn go(): i64 { var p = Pt { 1, 7 }; var pp: *Pt = &p; return nc4(&p) + nc4(pp) + n2(&pp); } syscall(60, go());" 21
accept4 "PDK2 an untyped pointer, alloc(), 0" \
    "include \"lib/alloc.cyr\"
${PD}fn ok3(p: *Pt): i64 { return 4; }
fn go(): i64 { var p = Pt { 1, 7 }; var u = &p; var a = alloc(16); store64(a + 8, 2); return nc4(u) + nc4(a) + ok3(0) + n2(&u); } syscall(60, go());" 20
accept4 "PDK3 generics bind: gb(&y), gt(&q), gpp(&py)" \
    "${PD}fn go(): i64 { var y: Box<Pt>; y.n = 9; var py: *Box<Pt> = &y; var q: Qd; return gb(&y) + gt(&q) + gpp(&py); } syscall(60, go());" 42
accept4 "PDK4 nbp(&y), gb<Pt>(&y), gid<Pt>(&p)" \
    "${PD}fn go(): i64 { var y: Box<Pt>; y.n = 9; var p = Pt { 1, 7 }; return nbp(&y) + gb<Pt>(&y) + nc4(gid<Pt>(&p)); } syscall(60, go());" 25
accept4 "PDK5 an if-expression with a 0 branch" \
    "${PD}fn go(): i64 { var p = Pt { 1, 7 }; var c = 1; return nc4(if (c == 1) { &p } else { 0 }); } syscall(60, go());" 7

echo "=== 6.7.17 (D10 / D11): a pointer to another struct into a by-value struct, a pointer of another depth (x86_64, aarch64, cx, PE) ==="
# issues/archived/2026-10-21-struct-and-pointer-shapes-beyond-d97-d99-take-a-word.md rows A1 / A2 — `_pa_chk` (parse/types/ptr_ann.cyr)
# now reads a BY-VALUE struct parameter as depth 0 (it takes a `*S` of its own struct: B7-1b's copy) and refuses a
# pointer whose stars differ from the parameter's (`_pa_derr`, both types named); `&h` of a handle is a `**S`
# (`_pa_hamp`). PV1 / PX1 / PX2 the filed repros verbatim.
DX="cannot pass"
refuse4 "PV1 the filed repro A1: bq(u) + bq(&p), a *Pt into b: Q" "cannot pass 'u' $MA 'bq'" \
'struct Pt { x; y; }
struct Q { a; b; }
fn bq(b: Q): i64 { return b.a * 10 + b.b; }
fn main(): i64 { var p = Pt { 3, 4 }; var u: *Pt = &p; return bq(u) + bq(&p); }
syscall(60, main());
'
PX1W="cannot pass '&pq', a '\*\*Pt', to a '\*Pt' parameter in a call to 'nc4' - a pointer of another depth"
refuse4 "PX1 the filed repro A2: nc4(&pq), a **Pt into *Pt" "$PX1W" \
'struct Pt { x; y; }
fn nc4(p: *Pt): i64 { return p.x; }
fn main(): i64 { var p = Pt { 3, 4 }; var pq: *Pt = &p; if (nc4(&pq) == &p) { return 1; } return 2; }
syscall(60, main());
'
PX2W="cannot pass 'pz', a '\*Box<i64>', to a '\*\*Box<i64>' parameter in a call to 'nc2' - a pointer of another depth"
refuse4 "PX2 the filed repro A2: nc2(pz), a *Box<i64> into **Box<i64>" "$PX2W" \
'struct Box<T> { v: T; n; }
fn nc2(pp: **Box<i64>): i64 { var p: *Box<i64> = *pp; return p.v; }
fn main(): i64 { var b: Box<i64>; b.v = 5; b.n = 6; var pz: *Box<i64> = &b; if (nc2(pz) == 5) { return 5; } return 2; }
syscall(60, main());
'
PV='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
struct Pt { x; y; }
struct Q { a; b; c; }
struct S1 { u; }
struct T1 { w; }
struct Box<T> { v: T; n; }
struct W { pp: **Pt; pt: *Pt; }
var GP = Pt { 1, 2 };
var GU: *Pt = &GP;
var GH: Pt = 0;
fn bq(b: Q): i64 { return b.c; }
fn bp(b: Pt): i64 { return b.y; }
fn bs1(b: S1): i64 { return b.u; }
fn sl(s: Str): i64 { return 1; }
fn tp(t: (i64, i64)): i64 { return t.0; }
fn nc4(p: *Pt): i64 { return p.y; }
fn n2(pp: **Pt): i64 { return 2; }
fn gx<T>(b: Box<T>): i64 { return b.n; }
fn gpp<T>(pp: **Box<T>): i64 { return 5; }
fn mkpp(pp: **Pt): **Pt { return pp; }
impl Pt { fn takeq(self, b: Q): i64 { return b.c; } fn take4(self, o: *Pt): i64 { return o.y; } }
impl Q { fn cc2(self: Q): i64 { return self.c; } }
fn Q_add(a: Q, b: Q): i64 { return a.c + b.c; }
fn Pt_add(a: Pt, b: *Pt): i64 { return a.y + b.y; }
'
refuse4 "PV2 bq(&p), &p of a Pt into b: Q" "cannot pass 'p' $MA 'bq'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; return bq(&p); } syscall(60, go());"
refuse4 "PV3 8 B or less: bs1(&t), a T1 into b: S1" "cannot pass 't' $MA 'bs1'" \
    "${PV}fn go(): i64 { var t: T1; t.w = 9; return bs1(&t); } syscall(60, go());"
refuse4 "PV4 a Str handle: sl(u), a *Pt into s: Str" "cannot pass 'u' $MA 'sl'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return sl(u); } syscall(60, go());"
refuse4 "PV5 a tuple: tp(&p) into t: (i64, i64)" "cannot pass 'p' $MA 'tp'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; return tp(&p); } syscall(60, go());"
refuse4 "PV6 a method's argument p.takeq(u)" "cannot pass 'u' $MA 'Pt\.takeq'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return p.takeq(u); } syscall(60, go());"
refuse4 "PV7 an operator's right operand q + u" "cannot pass 'u' $MA 'Q_add'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var q: Q; return q + u; } syscall(60, go());"
refuse4 "PV8 a by-value self by name: Q_cc2(&p)" "cannot pass 'p' $MA 'Q\.cc2'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; return Q_cc2(&p); } syscall(60, go());"
refuse4 "PV9 a tail call, a *Pt parameter forwarded" "cannot pass 'u' $MA 'bq'" \
    "${PV}fn f(u: *Pt): i64 { return bq(u); } fn go(): i64 { var p = Pt { 1, 2 }; return f(&p); } syscall(60, go());"
refuse4 "PV10 a named argument bq(b: u)" "cannot pass 'u' $MA 'bq'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return bq(b: u); } syscall(60, go());"
refuse4 "PV11 a *Pt global at top level" "cannot pass 'GU' $MA 'bq'" \
    "${PV}var r0 = bq(GU); syscall(60, r0);"
refuse4 "PV12 a closure's captured *Pt" "cannot pass 'u' $MA 'bq'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var f = || bq(u); return fncall0(f); } syscall(60, go());"
refuse4 "PV13 gx<i64>(bp): a *Box<Pt> into b: Box<i64>" "cannot pass 'bp' $MA 'gx" \
    "${PV}fn go(): i64 { var b: Box<Pt>; b.n = 3; var bp: *Box<Pt> = &b; return gx<i64>(bp); } syscall(60, go());"
PXW="to a '\*Pt' parameter in a call to 'nc4' - a pointer of another depth"
refuse4 "PX3 a **Pt local into *Pt" "cannot pass 'pp', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; return nc4(pp); } syscall(60, go());"
refuse4 "PX4 bp(&u): a **Pt into by-value Pt" "cannot pass '&u', a '\*\*Pt', to a 'Pt' parameter in a call to 'bp' - a pointer of another depth" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return bp(&u); } syscall(60, go());"
refuse4 "PX5 bp(pp): a **Pt local into by-value Pt" "cannot pass 'pp', a '\*\*Pt', to a 'Pt' parameter" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; return bp(pp); } syscall(60, go());"
refuse4 "PX6 n2(&p) / n2(u): a *Pt into **Pt" "cannot pass '&p', a '\*Pt', to a '\*\*Pt' parameter in a call to 'n2'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; return n2(&p); } syscall(60, go());"
refuse4 "PX6b n2(u)" "cannot pass 'u', a '\*Pt', to a '\*\*Pt' parameter in a call to 'n2'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return n2(u); } syscall(60, go());"
refuse4 "PX7 &h of a handle into *Pt" "cannot pass '&h', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { var h: Pt = alloc(16); h.x = 3; h.y = 4; return nc4(&h); } syscall(60, go());"
refuse4 "PX7b &h of a handle into by-value Pt" "cannot pass '&h', a '\*\*Pt', to a 'Pt' parameter" \
    "${PV}fn go(): i64 { var h: Pt = alloc(16); h.x = 3; h.y = 4; return bp(&h); } syscall(60, go());"
refuse4 "PX7c &GH of a handle global into *Pt" "cannot pass '&GH', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { GH = alloc(16); return nc4(&GH); } syscall(60, go());"
refuse4 "PX8 &s of a Str handle into s: Str" "cannot pass '&s', a '\*\*Str', to a 'Str' parameter in a call to 'sl'" \
    "${PV}fn go(): i64 { var s: Str = str_from(\"abc\"); return sl(&s); } syscall(60, go());"
refuse4 "PX9 a ***Pt into **Pt: n2(&pp)" "cannot pass '&pp', a '\*\*\*Pt', to a '\*\*Pt' parameter in a call to 'n2'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; return n2(&pp); } syscall(60, go());"
refuse4 "PX10 a method's argument p.take4(&u)" "cannot pass '&u', a '\*\*Pt', to a '\*Pt' parameter in a call to 'Pt\.take4'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return p.take4(&u); } syscall(60, go());"
refuse4 "PX10b an operator's right operand p + &u" "cannot pass '&u', a '\*\*Pt', to a '\*Pt' parameter in a call to 'Pt_add'" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return p + &u; } syscall(60, go());"
refuse4 "PX10c a named argument nc4(p: pp)" "cannot pass 'pp', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; return nc4(p: pp); } syscall(60, go());"
refuse4 "PX10d a tail call of a **Pt parameter" "cannot pass 'pp', a '\*\*Pt', $PXW" \
    "${PV}fn f(pp: **Pt): i64 { return nc4(pp); } fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return f(&u); } syscall(60, go());"
refuse4 "PX10e at top level: nc4(&GU)" "cannot pass '&GU', a '\*\*Pt', $PXW" \
    "${PV}var r0 = nc4(&GU); syscall(60, r0);"
refuse4 "PX10f a generic: gpp<i64>(bp), a *Box<i64> into **Box<T>" "cannot pass 'bp', a '\*Box<i64>', to a '\*\*Box<i64>' parameter in a call to 'gpp'" \
    "${PV}fn go(): i64 { var b: Box<i64>; var bp: *Box<i64> = &b; return gpp<i64>(bp); } syscall(60, go());"
refuse4 "PX11 a : **Pt call, a **Pt field into *Pt" "cannot pass 'mkpp(&u)', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return nc4(mkpp(&u)); } syscall(60, go());"
refuse4 "PX11b a **Pt field into *Pt" "cannot pass 'w\.pp', a '\*\*Pt', $PXW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var w: W; w.pp = &u; return nc4(w.pp); } syscall(60, go());"
accept4 "PVK1 the own struct: &q, a *Q, pq + 0 into b: Q; Q_cc2(&q)" \
    "${PV}fn go(): i64 { var q: Q; q.c = 3; var pq: *Q = &q; return bq(&q) + bq(pq) + bq(pq + 0) + Q_cc2(&q); } syscall(60, go());" 12
accept4 "PVK2 the same depth: *Pt, &p, **Pt, &u" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; return nc4(u) + nc4(&p) + n2(pp) + n2(&u) + bp(u) + bp(&p); } syscall(60, go());" 12
accept4 "PVK3 *pp and **pp: a *Pt and a Pt value" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var ppp: ***Pt = &pp; return nc4(*pp) + nc4(**pp) + bp(**pp) + n2(*ppp) + nc4(**ppp); } syscall(60, go());" 10
accept4 "PVK4 a handle's &h into **Pt, h into *Pt, a *Str into s: Str" \
    "${PV}fn go(): i64 { var h: Pt = alloc(16); h.x = 3; h.y = 4; GH = h; var s: Str = str_from(\"ab\"); var ps: *Str = s; return n2(&h) + n2(&GH) + nc4(h) + sl(ps); } syscall(60, go());" 9
accept4 "PVK6 a dyn parameter: &p and a *Pt form its object" \
    "${PV}trait Sh { fn sh(self): i64; } impl Sh for Pt { fn sh(self): i64 { return self.y; } }
fn dk(o: dyn Sh): i64 { return o.sh(); }
fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return dk(&p) + dk(u); } syscall(60, go());" 4
accept4 "PVK5 an untyped pointer, alloc(), 0" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u = &p; var a = alloc(16); store64(a + 8, 3); return nc4(u) + nc4(a) + bp(u) + n2(&u) + n2(0); } syscall(60, go());" 11

# 6.7.17 (D107, the user's decision, 2026-10-22: "refuse it, naming both pointer types, as an argument of another depth
# is") — A POINTER OF ANOTHER DEPTH INTO A STRUCT-POINTER DECLARATION (`_ppd_val`, parse/types/ptr_ann.cyr; the zone's
# `_ppd_zval`): "cannot initialise 'u: *Pt' from '&h', a '**Pt' - a pointer of another depth". PY1 the vala review's
# blocked repro verbatim (`u.x` read the handle's slot as the Pt: exit 0 where 3 is right); PY2-PY12 every source and
# path, both ways; PYK1 what stays: the annotation's depth (to any struct), `*pp`, `&h` into `**Pt`, untyped, `0`,
# `alloc`, an inline struct (D17's address).
PYW="a pointer of another depth"
refuse4 "PY1 the review's repro verbatim: var u: *Pt = &h;" "cannot initialise 'u: \*Pt' from '&h', a '\*\*Pt' - $PYW" \
'include "lib/alloc.cyr"
struct Pt { x; y; }
fn nc4(p: *Pt): i64 { return p.x; }
fn main(): i64 { alloc_init(); var h: Pt = alloc(16); h.x = 3; h.y = 4; var u: *Pt = &h; if (u.x == 3) { return 3; } return nc4(u) & 1; }
syscall(60, main());
' 1 nowarn
refuse4 "PY2 var v: *Pt = pp; a **Pt local" "cannot initialise 'v: \*Pt' from 'pp', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var v: *Pt = pp; return v.y; } syscall(60, go());" 1 nowarn
refuse4 "PY3 var pp: **Pt = u; a *Pt into **Pt" "cannot initialise 'pp: \*\*Pt' from 'u', a '\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = u; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY4 a **Pt field w.pp" "cannot initialise 'v: \*Pt' from 'w.pp', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var w: W; w.pp = &u; var v: *Pt = w.pp; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY5 a : **Pt call" "cannot initialise 'v: \*Pt' from 'mpp(&u)', a '\*\*Pt' - $PYW" \
    "${PV}fn mpp(x: **Pt): **Pt { return x; }
fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var v: *Pt = mpp(&u); return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY6 *ppp of a ***Pt" "cannot initialise 'v: \*Pt' from '\*ppp', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var ppp: ***Pt = &pp; var v: *Pt = *ppp; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY7 wrapped ((&u))" "cannot initialise 'v: \*Pt' from '&u', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var v: *Pt = ((&u)); return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY8 the declaration zone: var GV: *Pt = GPP;" "cannot initialise 'GV: \*Pt' from 'GPP', a '\*\*Pt' - $PYW" \
    "${PV}var GPP: **Pt = &GU;
var GV: *Pt = GPP;
syscall(60, 0);" 1 nowarn
refuse4 "PY9 after the first statement: var GV: *Pt = &GH;" "cannot initialise 'GV: \*Pt' from '&GH', a '\*\*Pt' - $PYW" \
    "${PV}alloc_init();
GH = alloc(16);
var GV: *Pt = &GH;
syscall(60, 0);" 1 nowarn
refuse4 "PY10 a closure's captured **Pt" "cannot initialise 'v: \*Pt' from 'pp', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var f = || { var v: *Pt = pp; return 0; }; return fncall0(f); } syscall(60, go());" 1 nowarn
refuse4 "PY11 another struct at another depth: var v: *Q = pp;" "cannot initialise 'v: \*Q' from 'pp', a '\*\*Pt' - $PYW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var v: *Q = pp; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PY12 a Str handle's &s into *Str" "cannot initialise 'ps: \*Str' from '&s', a '\*\*Str' - $PYW" \
    "${PV}fn go(): i64 { alloc_init(); var s: Str = str_from(\"ab\"); var ps: *Str = &s; return 0; } syscall(60, go());" 1 nowarn
accept4 "PYK1 the annotation's depth, *pp, &h into **Pt, untyped, 0, alloc, an inline Pt" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var a: *Pt = u; var b: **Pt = &u; var c: *Pt = *pp; var d: *Q = &p; var h: Pt = alloc(16); h.y = 3; var e: **Pt = &h; var x = &u; var f: **Pt = x; var g: *Pt = 0; var k: *Pt = alloc(16); var m: *Pt = p; var hh: *Pt = *e; return a.y + c.y + m.y + hh.y; } syscall(60, go());" 9
# 6.7.17 (D107's assignment twin, the same decision) — `u = &h;`, `v = pp;`, `pp = u;` into a name declared a pointer
# to a struct at another depth (`_ppd_asg` from `_try_aggregate_copy_assign`: the statement's own `NAME =`): "cannot
# assign 'u: *Pt' from '&h', a '**Pt' - a pointer of another depth". PZ1 the vala review's twin repro (two lines;
# `u.x + v.x` exited 88 where 6 is right), PZ2-PZ7 every destination and path; PZK1 a dereference or field store
# through such a name and the annotation's depth are unchanged.
PZW="a pointer of another depth"
refuse4 "PZ1 the review's twin: u = &h; v = pp; (its two lines)" "cannot assign 'u: \*Pt' from '&h', a '\*\*Pt' - $PZW" \
'include "lib/alloc.cyr"
struct Pt { x; y; }
fn main(): i64 { alloc_init(); var p = Pt { 3, 4 }; var h: Pt = alloc(16); h.x = 3; var u: *Pt = &p; u = &h; var pq: *Pt = &p; var pp: **Pt = &pq; var v: *Pt = &p; v = pp; return u.x + v.x; }
syscall(60, main());
' 2 nowarn
refuse4 "PZ2 pp = u; a *Pt into a **Pt name" "cannot assign 'pp: \*\*Pt' from 'u', a '\*Pt' - $PZW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; pp = u; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PZ3 a *Pt parameter = a **Pt parameter" "cannot assign 'u: \*Pt' from 'pp', a '\*\*Pt' - $PZW" \
    "${PV}fn f(u: *Pt, pp: **Pt): i64 { u = pp; return 0; }
fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; return f(u, &u); } syscall(60, go());" 1 nowarn
refuse4 "PZ4 GU = GPP; globals in a fn" "cannot assign 'GU: \*Pt' from 'GPP', a '\*\*Pt' - $PZW" \
    "${PV}var GPP: **Pt = &GU;
fn go(): i64 { GU = GPP; return 0; } syscall(60, go());" 1 nowarn
refuse4 "PZ5 after the first top-level statement" "cannot assign 'GU: \*Pt' from 'GPP', a '\*\*Pt' - $PZW" \
    "${PV}var GPP: **Pt = &GU;
syscall(1, 1, \"\", 0);
GU = GPP;
syscall(60, 0);" 1 nowarn
refuse4 "PZ6 a for step" "cannot assign 'v: \*Pt' from 'pp', a '\*\*Pt' - $PZW" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var u: *Pt = &p; var pp: **Pt = &u; var v: *Pt = u; for (var i = 0; i < 1; v = pp) { i = 1; } return 0; } syscall(60, go());" 1 nowarn
refuse4 "PZ7 wrapped ((&h)) of a handle" "cannot assign 'v: \*Pt' from '&h', a '\*\*Pt' - $PZW" \
    "${PV}fn go(): i64 { var h: Pt = alloc(16); var p = Pt { 1, 2 }; var v: *Pt = &p; v = ((&h)); return 0; } syscall(60, go());" 1 nowarn
accept4 "PZK1 a store through the name, the annotation's depth" \
    "${PV}fn go(): i64 { var p = Pt { 1, 2 }; var r = Pt { 5, 6 }; var u: *Pt = &p; var pp: **Pt = &u; var v: *Pt = &r; pp = &v; u = *pp; **pp = p; *pp = &p; var w: W; w.pt = u; w.pp = pp; v = &r; return u.y + v.y + r.y; } syscall(60, go());" 6

# Floors (6.7.15): every gate carries one, so a gutted row list cannot pass — the counts this file runs at 6.7.15
# (the structs lane's FB rows and the vectors lane's DN rows together).
[ "$nrefuse" -ge 252 ] || { echo "FAIL: only $nrefuse refusal rows ran (floor 252)"; fail=$((fail+1)); }
[ "$naccept" -ge 50 ] || { echo "FAIL: only $naccept acceptance rows ran (floor 50)"; fail=$((fail+1)); }
echo "  $pass passed, $fail failed ($nrefuse refusal rows, $naccept acceptance rows)"
[ "$fail" -eq 0 ]
