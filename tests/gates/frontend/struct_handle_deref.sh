#!/bin/sh
# Gate: a struct HANDLE and an INLINE struct value under `*` — 6.8.0 (AGENT DEFAULTS a20, a21 and a22, the coordinator's,
# 2026-12-20; met by 6.8.0's typing lane beside a13, older than 6.8.0) — `*p` into a `*S` slot (a24, 2026-12-21) —
# `return *p;` of another struct from a fn returning a typed pointer (a32, 2026-12-21) — and an inline struct value into
# a literal's `*S` element or a `: *S` return (a33, 2026-12-21).
#
# A struct variable whose slot holds the record's ADDRESS is a handle (6.7.10's handle line: `var q: P3 = alloc(24);`,
# a pointer-mode global, a closure's capture of one). It is typed `P3`, not `*P3`, so the dereference typer
# (`_hl_dpsid`, src/frontend/parse/decl/handle.cyr) answered 0 for `*q`, and `*q` read the record's FIRST WORD: every
# struct slot then took that word as the record.
#
#   H  (a20) `*q` of a plain struct handle is the struct q points at, as `*p` of a `*P3` is (6.7.10's decision 6) and as
#      a13 made `*u` of a `Str` handle: `_hl_dpsid`'s handle arm (`_hl_hdl` -> `_hl_hst`) types it a `*P3`. H0 the
#      staged repro verbatim (139 -> 42); H1 `l = *q` (12 with a false warning -> 42); H2 `sz(*q)` (139); H3 `o.s = *q`
#      and `O { *q, 1 }` (10; refused); H4 `return *q;` (refused "struct-return fn: return must be a bare local
#      identifier"); H5 `(*q).y`, `((*q).me()).y` (refused "not a struct") and `*(*n).p` of a `*P3` field (refused);
#      H6 `*q + l` dispatches P3_add (139); H7 a handle global, a capture, a bound handle (139); H8 a 4-byte handle's
#      `*q` reads 4 bytes (`_deref_small`; it read 8, past the record); H9 top level, in the declaration zone and after
#      a statement (139); H10 `var l: T = *q;` at T = P3 (139). HA tests/tcyr/crossos/struct_handle_deref.tcyr. Each RED
#      before.
#      H11-H16 (the 6.8.0 typing3 review, MF5) `**(&q)` is `*q`: `*(&q)` is q (6.7.13), a handle under another `*` too
#      (`_hl_dampn`, read by `_hl_hst`, `_hl_hstr` and `_hl_dinl`) — H11 `sz(**(&q))`, `var l: P3 = *(*(&q));`, `**&q`
#      (139); H12 `m = **(&q)`, `o.s = **(&q)`, `O { **(&q), 1 }` (a word stored; refused); H13 `(**(&q)).y`, `**(&q) =
#      t`, `**(&q) + t`, `return **(&q);` (each refused, or 139); H14 a handle global's and a captured handle's (139);
#      H15 a 4-byte handle's reads 4 bytes (it read 8); H16 `**(&u)` of a `Str` handle is its header (it bound the data
#      pointer). HK5 / HK6 `var l: P2 = **(&q);` and `if (**(&q))` refused as `*q`'s are (they compiled). Each RED
#      before. HK7 an untyped `var x = **(&q);` takes the first word, as `var x = *q;` does (a regression row). HK8
#      `**(&q) += 1` refused naming the struct 'q' points at, as `*q += 1` is (S5) — it named '*q' and hinted `**q = **q
#      + b` (`_dst_stars`; struct_copy_type_checked.sh W9 / W10 the `*P3` twin, u128_deref_refused.sh R20 and
#      simd_return_shapes.sh VSK12 the u128 / vector ones).
#      HK1 `var l: P2 = *q;` refused by name as `*p` is (it compiled: a P2 handle on the first word); HK2 / HK2b `if (*q)`
#      and `*q % 2` refused in D111's words as `*p`'s are (they read the first word); HK3 an untyped `var x = *q;` takes
#      the first word, as `*p` does (a regression row, green before); HK4 a zone `var W: P3 = *U;` whose U the zone types
#      from a struct call says the call's refusal alone (a regression row: a second error, in a `Str`'s words, came with
#      the first cut).
#   S  (a21) a store THROUGH a struct handle is the same store through a `*S` / `*Str`: the store consumers (`_dst_struct`,
#      `_dsr_*`, `_istr_dsdx` / `_istr_dsto` / `_istr_dsvc`, the write scan `_deref_struct_at`) ask `_hl_dpsid` with its
#      handle arm, where a13 kept them on `_hl_dpsid_p` (no handle). S0 the staged repro verbatim, `*u = t` of a frame's
#      inline `Str` through a `Str` handle, refused as would-dangle (6.7.13's D7 (1); it stored t's data word: 3); S1a-S1c
#      the same through a `Str` parameter, a handle global, a `Str` field; S2 `*u = gt`, `*GU = h`, `*o.s = gt`, `*u = *p`
#      store the address, as through a `*Str` (D7 (1), 6.7.16's D73; they stored the data word); S3 `*o.s = mkq()` in a
#      `*Str`'s D18 words; S4 a plain handle's `*q = t` / `mk3(10)` / `*p2` / `p2` / `h2` / `GT` copy, a global's and a
#      capture's too (refused, or a word stored, before); S5 `*q += 1` refused as `*p += 1` is (it added to the first
#      word); S6 `*q = t2` of another struct in `*p`'s words; S7 a 4-byte handle's `*q = 9` / `*q = s` write its 4 bytes
#      (`*q = 9` wrote 8). Each RED before. S8 `*q = 10` stores the word (a regression row, green before). The `Str` rows
#      HSK1-HSK3 of inline_str_value.sh are re-pinned the same way.
#   I  (a22) `*t` of an INLINE struct value is refused by name, once, at the `*`: t is no pointer, and its dereference
#      read t's first word as an address. `_deref_inl` (expr/deref.cyr), after the operand's parse in the read and the
#      store, asks `_deref_sv`: the operand typed a plain struct or `Str` value by its tokens (`_hl_dinl`: a name, a
#      struct-typed field, a call or method result, `*p` of a `*S`, wrapped) that is no handle, or a whole struct result
#      its parse recorded (an operator's, a generic call's). *cannot dereference 't': it is an inline struct value
#      (struct 'P3'), not a pointer - use 't' itself, or '&t' for its address*. I0 the staged repro verbatim (139);
#      I0b-I0e its `Str` t in an assignment, a by-value argument (a `Str` parameter, `str_len`) and a field store (139);
#      I1a-I1l a P3 local in a declaration, an assignment, an argument, a field store, a store and `+=` through it, `if
#      (*t)`, `(*t).y`, `*(t)`, `*t + t`, `x * *t % 2` (D111's words before: `_sop_dinl` leaves it to the `*`) and
#      `rdb(*t)` (the generic's scalar-call refusal before: `_slit_arg_err` asks `_deref_inl_tok`); I2a `return *t;` from
#      a fn returning P3 ("struct-return fn: return must be a bare local identifier" before: `_ret_struct_big` asks
#      `_deref_inl_tok`); I2b-I2j a by-value parameter, an inline global, a closure's captured copy, a struct-typed field,
#      a call's result, `**p`, an 8-byte struct, a generic's and an operator's result; I3 the declaration zone; I4 a
#      generic's `*v` at two struct instances, once. Each RED before (compiled, or refused in other words). IK1 `*(&t)`,
#      `*p` of a `*P3`, `*q` of a handle, `*a` of an untyped word (a regression row); IK3 `--syntax-only` is not
#      judged by type, as 6.7.17's D111 is not (a regression row); IK2 a never-called generic's body is, since 6.8.1.
#      I5 `**(&t)` of an inline P3 / `Str` t is `*t`, refused at its `*` (the review's MF5 sibling: it compiled, 139).
#   P  (a24, AGENT DEFAULT, the coordinator's, 2026-12-21) `*p` of a `*S` — and `*q` of an S handle, and `**pp` of a
#      `**S` — into a `*S` slot is p, the record's address, for every struct: 6.7.16's D73 (the user's, for `*Str`)
#      applied to its class, as `var h: *P3 = l;` takes `&l`. The slot's arm asks `_psv_vdx` (decl/struct_copy.cyr):
#      the source one dereference of a `*S` with the slot's S, only its operand parsed. P0 the repro verbatim (a false
#      "assigning non-pointer to typed pointer" and 139 -> 10); P1 a declaration in a fn, `((*p))`, `**pp`, `*n.p`,
#      `*gp()` (`_istr_pvd`); P2 top level: the declaration zone (`_psv_gz`) and after a statement, a declaration and a
#      literal; P3 a literal's `*P3` element, positional and named (`_sfw_ps`, `_istr_ldx`); P4 `return *p;` from a fn
#      returning `*P3`, a generic's at T = P3, an `#inline` fn's (`_psv_rsid`); P6 a handle's `*q` (a local, a handle
#      global, a capture) in each slot; P7 a 1-word and a 4-byte struct; P8 a struct with a `Str` field. Each took the
#      record's first word (the declarations warned). RED before. P5 the `s: *P3` argument passed p already (a
#      regression row). Kept: PK1 `*p` into an inline P3 copies, an untyped `var x = *p;` is the first word; PK2 an
#      ASSIGNMENT into a `*P3` — a local, a parameter, a global, a `*P3` field, through a `**P3` (`*pd = *p`), through
#      a `***P3` (`**ppf = *p`), a handle's `*q` — copies the record into the pointee, as `h = l` does (6.7.11's ST-2;
#      6.7.17's D14, the user's, for the field and the slots through a `**P3` / `***P3`); PK3 `var h: *P2 = *p;` of a
#      `*P3` warns and takes the first word, PK4 / PK5 `W2 { *p, 1 }` and `idb(*p)` into a `*P2` are refused
#      (regression rows, green before).
#   R  (a32, AGENT DEFAULT, the coordinator's, 2026-12-21) `return *p;` of a `*P3` — `*q` of a P3 handle, `**pp` of a
#      `**P3` — from a fn returning a typed pointer that is no `*P3` is refused at its `*`, in the words the literal's
#      element (PK4) and the argument (PK5) use: *cannot return '*p', which is the struct 'P3', from 'rpo', which
#      returns '*P2' - return it from a fn returning '*P3', or bind a field* (6.8.6: 'p' itself would be refused, D1; it is
#      the advice where the fn returns a pointer to no struct). It returned P3's first word as the pointer, silently. The
#      return arm (`_istr_rdx`, decl/struct_copy.cyr) asks `_psv_rxs` once `_psv_vdx` (a24) declines. R0 the repro
#      verbatim (exit 10 before); R1a-R1f `((*p))`, `**pp`, a handle's `*q`, an `#inline` fn's, `*n.p`, `*gx()`; R2a /
#      R2b a generic's instance (its `*T` at T = P2, its `p: *T` at T = P3), named as written; R2c once per return (an
#      `#inline` fn replayed twice; a generic's base with a concrete `*P2` and its P3 instance); R3a-R3g into a `*Str`, a
#      `**P2`, a `**P3`, a `*u8`, a `*i64`, a `*S1`, a later return; R3h a generic's base into a `*Box<T>` (a pointer to a
#      struct at every T: judged in the base, named as written). Each compiled before (RED). Kept (regression rows,
#      green before): RK1 an untyped return of `*p` is the first word, `*pp` of a `**P3` is the pointer, a 1-word
#      struct's and a `*Str`'s `*p` keep their word (as the element does), a closure's return is its own, a generic's
#      `*T` at T = P3 is p (a24); RK5 a generic's base is not judged by its `*T` (`_psv_rtp`), where one is parsed: the
#      earlier definition of a redefined generic (the last one's D1 mark is not its own); RK2 an `i64` return keeps 6.7.17's D111 refusal; RK3 a
#      `Str` fn's keeps its own; RK4 `--syntax-only` does not judge it.
#   V  (a33, AGENT DEFAULT, the coordinator's, 2026-12-21) an inline struct VALUE — an inline global, a local, a
#      by-value parameter, a captured copy — into a literal's `*S` element or a `: *S` return of its own struct is its
#      ADDRESS, as 6.7.17's D17 has `var h: *P3 = GL;` and `ida(GL)` take it; a frame's return is refused as
#      would-dangle, in the words 6.7.16's D19 has for `Str`: *cannot return the inline P3 'l' from a fn returning \*P3
#      - it lives in this frame and would dangle (return a handle: var q: P3 = alloc(sizeof(P3)); q = l;)*. Into another
#      typed pointer a struct over 8 B is refused, as the element refuses it: *cannot return 'GQ', which is the struct
#      'P2', from 'rp', which returns '\*P3' - return it from a fn returning '\*P2', or bind a field*. Each took the
#      value's FIRST WORD, silently. The element's arm is `_spd_lit` (after `_dsr_lit` in EMIT_STRUCT_FIELD_W), the
#      return's `_psv_rvn` (from `_istr_rdx`; decl/struct_copy.cyr). V0 the repro verbatim (its exit (&GL) & 255, read
#      from its twin with rp's `return &GL;` — the same code, so the same layout; GL's first word 7 before), V0b its
#      `rp().y + w.p.z` twin (17; 139 before); V1 `W { GL, 1 }`, named, `(GL)`, `((GL))`, a nested leaf; V2 a local's
#      and a by-value parameter's (24 B, 8 B) in its own frame; V3 / V3b the declaration zone (a global declared below,
#      named, nested) and after a statement; V5 a generic struct's `*T` at T = P3, an `#inline` fn's, a generic's; V6
#      an 8-byte and a 4-byte struct, element and return; V7 `return GL;`, `(GL)`, `((GL))`, an `#inline` fn's, a
#      generic's `*T` at T = P3 and its `*P3`, a method's. V8a-V8h a frame's return refused (a local, a by-value
#      parameter, `(l)`, `*(&l)`, an 8-byte local, a 16-byte parameter, an `#inline` fn's and a generic's instance,
#      each once); V9a-V9l another struct's refused (`GQ`, a frame local, `(GQ)`, into a `*i64`, `*u8`, `**P3`,
#      `*Str`, `*P1`, a by-value parameter, an `#inline` fn's once, a generic's instance named as written, a generic's
#      base with a concrete `*P2`). Each RED before. Kept (regression rows, green before): V4 a closure's captured
#      copy into the element is its environment's address; VK1 `W { GQ, 1 }` refused in `_dsr_lit`'s words; VK2 an
#      8-byte struct of another type keeps its word in the element and the return; VK3 / VK3b an inline `Str` keeps
#      6.7.16's D19; VK4 an ASSIGNMENT `w.p = GL` / `h = GL` copies into the pointee (6.7.17's D14, 6.7.11's ST-2); VK5
#      D17's declaration and argument, a24's `return *(&GL);`; VK6 an untyped fn's `return GL;` is the first word; VK7
#      an `i64` fn's is D111's refusal; VK8 `return *(&GQ);` keeps a32's words; VK9 `--syntax-only` does not judge it;
#      V9m-V9o (the dstub lane, 2026-12-21; RED before) a generic's INSTANCE whose body calls a generic at a new binding,
#      or names a new struct instance, before its return is still an instance (`_inst_name`, put back by the nested
#      `_instantiate_generic_fn` / `_instantiate_generic_struct`): the rest of its body read as a base, whose `*T`
#      return is not judged, so another struct's value returned its first word (6.7.24 too).
#      VK11 (the dstub lane, 2026-12-21) `return *(&p);` of a WORD from a fn returning a `*i64`, a `*u8`, a `**P3` or a
#      generic's `*T` is p: `_psv_rvd` took a name with no struct for one of the fn's own, which has none (RED before:
#      "cannot return the inline ? 'p'"; 6.7.24 compiled it).
#      VK10 a generic's base is not judged by its `*T` (`_psv_rvx`'s `_psv_rtp`), as RK5's. Every other base whose
#      `*T` return hands back a struct over 8 B is a stub, never parsed (a36: struct_result_type_refused.sh SWA reads
#      every spelling a plain fn refuses), so an earlier definition of a redefined generic is the one base these reach.
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-20; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (d84e6b70a, this gate laid over it) -> RED: H0-H10, HA, HK1, HK2, HK2b on every leg
#   M-HD1 `_hl_hdl` without the plain handle arm        -> H0
#   M-HD2 `_sci_star` without it (`* IDENT ;`)          -> H0
#   M-HD3 `_hl_hst_nm` without the capture arm          -> H7
#   M-HD4 `_hl_hst_nm` without the global arm           -> H7
#   M-HD5 `_deref_small` without the handle arm         -> H8
#   M-HD6 `_pf_ty` without it (`*(*n).p`)             -> H5
#   M-HD7 `_hl_dstep` without the handle line           -> H6
#   the a20 commit (dbbf639a6, this gate laid over it)  -> RED: S0-S7, HA on every leg (S8 green)
#   M-HS1 `_dst_struct` without the handle arm          -> S4
#   the a21 commit (8a7bf09a1, this gate laid over it)  -> RED: I0-I4 on every leg (IK1-IK3 green)
#   M-ID1 `_deref_read` without `_deref_inl`             -> I0
#   M-ID2 `_deref_store` without it                     -> I1e
#   M-ID3 `_sop_rchk` without `_sop_dinl`               -> I1k
#   M-ID4 `_hl_dinl` taking a handle for a value        -> IK1
#   M-ID5 `_ret_struct_big` without `_deref_inl_tok`    -> I2a
#   M-ID6 `_slit_arg_err` without it                    -> I1l
#   M-ID7 the refusal keyed by its struct               -> I4
#   M-ID8 `_deref_sv` without the recorded results      -> I2j
#   M-ID9 `_deref_sv` without a generic call's result   -> I2i (withdrawn 2026-12-21, the dstub lane: the token typer
#                                                         reads a generic call's struct result since then, `_hl_dinl`
#                                                         types `*gid(t)` before the arm, and the arm went)
#   M-ID10 `_deref_inl` under --syntax-only             -> IK3
#   the review fix's parent (21298bbc4, this gate laid over it) -> RED: H11-H16, HK5, HK6, I5, HA on the x86_64 and PE
#                                                         legs (aarch64 / cx build their compiler from the tree's src)
#   M-HD8 `_hl_hst` without its `*(&q)` arm             -> H11
#   M-HD9 `_hl_hstr` without it                         -> H16
#   M-HD10 `_hl_dampn` not reading through parentheses   -> H11 (`*(*(&q))`; `**&q` still typed)
#   M-ID11 `_hl_dinl` without it                        -> I5
#   M-DS1 `_dst_stars` without its `& NAME` test         -> HK8 (it named '*q')
#   2026-12-21 (a24; d2e154eba's tree, this gate laid over it) -> RED: P0-P4, P6-P8, HA on every leg (P5, PK1-PK5 green)
#   M-PS1 `_istr_pvd` asking `Str` only (D73's arm)      -> P0
#   M-PS2 `_istr_pvd` without typing the value           -> P6 (a handle's `*q` warned)
#   M-PS3 `_gci_init` without `_psv_gz`                  -> P2
#   M-PS4 `_sfw_set` without the `*S` field's struct     -> P3
#   M-PS5 `_psv_rsid` answering no `*S`                  -> P4
#   2026-12-21 (a32; f8bc6e778's tree, this gate laid over it) -> RED: R0-R3g on every leg (RK1-RK4 green)
#   M-PR1 `_istr_rdx` without `_psv_rxs`                 -> R0
#   M-PR2 `_istr_rdx` reading no typed pointer return     -> R0
#   M-PR3 `_psv_rtp` skipping every generic's base        -> R2c
#   M-PR4 `_rt_tdep` not reading the return's T           -> RK5
#   M-PR5 `_psv_rxs` without the 8-byte / `Str` test      -> RK1
#   M-PR6 `_psv_rx_err` without its once-test             -> R2c
#   M-PR7 `_psv_fnm` without the instance's spelling      -> R2a
#   M-PR8 `_psv_rtn` without the struct record            -> R2a
#   M-PR9 `_psv_rxs` under --syntax-only                  -> RK4
#   M-PR10 `_psv_rty` naming the base's return by record  -> R3h
#   2026-12-21 (a33; 071bfd80c's tree, this gate laid over it) -> RED: V0-V3b, V5-V9l on every leg (V4, VK1-VK9 green)
#   M-VA1 EMIT_STRUCT_FIELD_W without `_spd_lit`         -> V1
#   M-VA2 `_spd_lit` not reading through parentheses     -> V1
#   M-VA3 `_spd_lit` taking another struct's value       -> VK2
#   M-VR1 `_istr_rdx` without `_psv_rvn`                 -> V7
#   M-VR2 `_psv_rvn` without its `*(&l)` arm             -> V8d
#   M-VR3 `_psv_rvd` refusing no frame                   -> V8a
#   M-VR4 `_psv_rvx` without the 8-byte test             -> VK2
#   M-VR5 `_psv_rvx` judging a generic's base `*T`       -> VK10 (V7 until the integration below)
#   M-VR6 `_psv_rv_err` without its once-test            -> V8h
#   M-VR7 the would-dangle words naming the base's `*T`  -> V8h
#   M-VR8 the other struct's words without the fn's name -> V9k
#   2026-12-21 (the 6.8.0 integration, the release gate's step 3c): M-VR2 STALE — a34 (24176037d) put `_psv_rvf`
#   before `_psv_rvn`'s `*(&l)` arm, which is now a block's last line: re-anchored there. M-PR4 / M-VR5 SURVIVED since
#   a1de67958 (the sret review): the D1 stub reader reads `*(*pp)` and `return GL;` through `: *T`, so RK1's rnx and
#   V7's rg are stubs whose base is never parsed. RK1 gains rnw (`*(p)`) and rnl (`*(&l)`); VK10 is new.
#   2026-12-21 (a36, the dstub lane): the reader reads those too, so M-PR4 / M-VR5 lost them; with
#   `_rt_tdep` instrumented, it answered 1 for a struct over 8 B in no tracked source and in no generated generic that
#   compiles (1,333 bodies through `: T` / `: *T` / `: **T`, never called, at i64, at the struct) — an earlier
#   definition of a redefined generic is the shape that reaches it: M-PR4 -> RK5, M-VR5 -> VK10 (now that shape).
# mutant: M-RX1 src/frontend/parse/decl/struct_copy.cyr _psv_rx_err "if (_hl_fn_psid(fi) > 0 || _pps_of_pin(S, _ps_pin(_fn_ret_ps(fi))) > 0) {" => "if (_hl_fn_psid(fi) > 0) {" -> "R3b "
# mutant: M-RX2 src/frontend/parse/decl/struct_copy.cyr _psv_rx_err "if (_hl_fn_psid(fi) > 0 || _pps_of_pin(S, _ps_pin(_fn_ret_ps(fi))) > 0) {" => "if (0 == 1) {" -> "R0 "
# mutant: M-RX3 src/frontend/parse/decl/struct_copy.cyr _psv_rx_err "if (_hl_fn_psid(fi) > 0 || _pps_of_pin(S, _ps_pin(_fn_ret_ps(fi))) > 0) {" => "if (0 == 0) {" -> "R3e "
# mutant: M-HD1 src/frontend/parse/decl/handle.cyr _hl_hdl "    return _hl_hst(S, a, e);" => "    return 0;" -> "H0 "
# mutant: M-HD2 src/frontend/parse/decl/handle.cyr _sci_star "    if (_hl_hdl(S, ti + 1, ti + 2) > 0) { return 0; }" => "    if (_hl_hstr(S, ti + 1, ti + 2) > 0) { return 0; }" -> "H0 "
# mutant: M-HD3 src/frontend/parse/decl/handle.cyr _hl_hst_nm "            return _hl_hst_sid(S, 0 - _cl_snap_type(esl));" => "            return 0;" -> "H7 "
# mutant: M-HD4 src/frontend/parse/decl/handle.cyr _hl_hst_nm "    return _hl_hst_sid(S, GVTYPE(S, gvi));" => "    return 0;" -> "H7 "
# mutant: M-HD5 src/frontend/parse/expr/deref.cyr _deref_small "    if (st < 1) { if (_hl_hst(S, d + 1, GTI(S)) <= 0) { return 0; } }" => "    if (st < 1) { return 0; }" -> "H8 "
# mutant: M-HD6 src/frontend/parse/expr/postfix.cyr _pf_ty "        if (t <= 0) { t = _hl_hdl(S, a + 1, e); }" => "        if (t <= 0) { t = _hl_hstr(S, a + 1, e); }" -> "H5 "
# mutant: M-HD7 src/frontend/parse/decl/handle.cyr _hl_dstep "    if (_hl_dhs == 1) { return 1; }" => "" -> "H6 "
# mutant: M-HS1 src/frontend/parse/deref_store.cyr _dst_struct "    var sid = _hl_dpsid(S, d + 1, GTI(S));" => "    var sid = _hl_psid(S, d + 1, GTI(S));" -> "S4 "
# mutant: M-ID1 src/frontend/parse/expr/deref.cyr _deref_read "    if (_deref_inl(S, d) == 1) { return 0; }" => "" -> "I0 "
# mutant: M-ID2 src/frontend/parse/deref_store.cyr _deref_store "    _deref_inl(S, d);" => "" -> "I1e "
# mutant: M-ID3 src/frontend/parse/deref_store.cyr _sop_rchk "    if (_sop_dinl(S, ti0) == 1) { return 0; }" => "" -> "I1k "
# mutant: M-ID4 src/frontend/parse/decl/handle.cyr _hl_dinl "    if (_hl_hdl(S, a, e) > 0) { return 0; }" => "" -> "IK1 "
# mutant: M-ID5 src/frontend/parse/fn/ret_agg.cyr _ret_struct_big "            _deref_inl_tok(S, GTI(S), _hl_dx_end(S, GTI(S), _ret_term));" => "" -> "I2a "
# mutant: M-ID6 src/frontend/parse/expr/undef.cyr _slit_arg_err "        if (_deref_inl_tok(S, w0, _arg_next(S, a)) == 1) { return 1; }" => "" -> "I1l "
# mutant: M-ID7 src/frontend/parse/expr/deref.cyr _deref_inl_say "_derr_seen(d, \"_deref_inl_say\", 0, 1)" => "_derr_seen(d, \"_deref_inl_say\", sid, 1)" -> "I4 "
# mutant: M-ID8 src/frontend/parse/expr/deref.cyr _deref_sv "    if (_sc_whole(S, a) != 0 - 2) { return _hl_hst_sid(S, _sc_sid); }" => "" -> "I2j "
# mutant: M-ID10 src/frontend/parse/expr/deref.cyr _deref_inl "    if (_syntax_only == 1) { return 0; }\n    var sid" => "    var sid" -> "IK3 "
# mutant: M-HD8 src/frontend/parse/decl/handle.cyr _hl_hst "        if (n < 0) { return 0; }\n        return _hl_hst(S, n, n + 1);" => "        return 0;" -> "H11 "
# mutant: M-HD9 src/frontend/parse/decl/handle.cyr _hl_hstr "        if (n >= 0) { return _hl_hstr(S, n, n + 1); }\n" => "" -> "H16 "
# mutant: M-HD10 src/frontend/parse/decl/handle.cyr _hl_dampn "    var c = _ie_unparen(S, b + 1, pe);" => "    var c = b + 1;\n    _ie_pe = pe;" -> "H11 "
# mutant: M-ID11 src/frontend/parse/decl/handle.cyr _hl_dinl "        if (n >= 0) { return _hl_dinl(S, n, n + 1); }\n" => "" -> "I5 "
# mutant: M-DS1 src/frontend/parse/deref_store.cyr _dst_stars "    if (_hl_dampn(S, b + n - 1, _ie_pe) >= 0) { return n - 1; }\n" => "" -> "HK8 "
# mutant: M-PS1 src/frontend/parse/decl/struct_copy.cyr _istr_pvd "    var sid = _ptr_ann_sid_tp(S, ann);" => "    var sid = _STR_SID(S);" -> "P0 "
# mutant: M-PS2 src/frontend/parse/decl/struct_copy.cyr _istr_pvd "    SPSC(S, ps);\n" => "" -> "P6 "
# mutant: M-PS3 src/frontend/parse/decl/struct_copy.cyr _gci_init "    if (_psv_gz(S, dgv) == 1) { return 1; }" => "" -> "P2 "
# mutant: M-PS4 src/frontend/parse/decl/struct_lit.cyr _sfw_set "    _sfw_ps = _fld_ptr_sid(S, si, fi);" => "    _sfw_ps = _istr_pfs(S, si, fi) * _STR_SID(S);" -> "P3 "
# mutant: M-PS5 src/frontend/parse/decl/struct_copy.cyr _psv_rsid "    return load64(_fn_rpsid + fi * 8);" => "    return 0;" -> "P4 "
# mutant: M-PR1 src/frontend/parse/decl/struct_copy.cyr _istr_rdx "    return _psv_rxs(S, ti, e);" => "    return 0;" -> "R0 "
# mutant: M-PR2 src/frontend/parse/decl/struct_copy.cyr _istr_rdx "    } elif (_fn_ret_ps(_ret_fi()) <= 0) { return 0; }" => "    } elif (1 == 1) { return 0; }" -> "R0 "
# mutant: M-PR3 src/frontend/parse/decl/struct_copy.cyr _psv_rtp "    if (GFTP(S, fi) == 0) { return 0; }\n    if (fi != _cur_fn_ix) { return 1; }" => "    if (GFTP(S, fi) == 0) { return 0; }\n    return 1;" -> "R2c "
# mutant: M-PR4 src/frontend/parse/decl/struct_copy.cyr _rt_tdep "    return _rcv_tp_base(S, k);" => "    return 0;" -> "RK5 "
# mutant: M-PR5 src/frontend/parse/decl/struct_copy.cyr _psv_rxs "    if (_rcv_big(S, ds) == 0) { return 0; }" => "" -> "RK1 "
# mutant: M-PR6 src/frontend/parse/decl/struct_copy.cyr _psv_rx_err "    if (_tn_once(S, a) == 0) { return 0; }" => "" -> "R2c "
# mutant: M-PR7 src/frontend/parse/decl/struct_copy.cyr _psv_fnm "    if (fi == _cur_fn_ix) { return PRSTR(S + 0xEC00000 + _cur_fn_src(S)); }" => "" -> "R2a "
# mutant: M-PR8 src/frontend/parse/decl/struct_copy.cyr _psv_rtn "        if (ps > 0) { return _sn_pr(S, ps); }" => "" -> "R2a "
# mutant: M-PR9 src/frontend/parse/decl/struct_copy.cyr _psv_rxs "    if (_syntax_only == 1) { return 0; }\n    if (e < 0)" => "    if (e < 0)" -> "RK4 "
# mutant: M-PR10 src/frontend/parse/decl/struct_copy.cyr _psv_rty "    if (fi == _cur_fn_ix) { if (_inst_name == 0) { return _vsc_rtype(S); } }" => "" -> "R3h "
# mutant: M-VA1 src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "_spd_lit(S, ps, t0);" => "" -> "V1 "
# mutant: M-VA2 src/frontend/parse/decl/struct_copy.cyr _spd_lit "    var b = _ie_unparen(S, t0, GTI(S));" => "    var b = t0;\n    _ie_pe = GTI(S);" -> "V1 "
# mutant: M-VA3 src/frontend/parse/decl/struct_copy.cyr _spd_lit "    if (_hl_amp_sid(S, TOKVAL(S, b)) != ps) { return 0; }" => "    if (_hl_amp_sid(S, TOKVAL(S, b)) <= 0) { return 0; }" -> "VK2 "
# mutant: M-VR1 src/frontend/parse/decl/struct_copy.cyr _istr_rdx "        if (_psv_rvn(S, sid) == 1) { return 1; }" => "" -> "V7 "
# mutant: M-VR2 src/frontend/parse/decl/struct_copy.cyr _psv_rvn "        return _psv_rvd(S, _hl_dampn(S, a, _ie_pe), sid);" => "        return 0;" -> "V8d "
# mutant: M-VR3 src/frontend/parse/decl/struct_copy.cyr _psv_rvd "    if (FINDLOCAL(S, TOKVAL(S, n)) < 0) { return 0; }" => "    return 0;" -> "V8a "
# mutant: M-VR9 src/frontend/parse/decl/struct_copy.cyr _psv_rvd "    if (sid <= 0) { return 0; }" => "" -> "VK11 "
# mutant: M-VR4 src/frontend/parse/decl/struct_copy.cyr _psv_rvx "    if (_rcv_big(S, t) == 0) { return 0; }" => "" -> "VK2 "
# mutant: M-IN1 src/frontend/parse/fn/generic.cyr _inst_parse "    _inst_name = sv_in;" => "    _inst_name = 0;" -> "V9m "
# mutant: M-IN2 src/frontend/parse/fn/generic.cyr _instantiate_generic_struct "    _inst_name = sv_in;" => "    _inst_name = 0;" -> "V9n "
# mutant: M-VR5 src/frontend/parse/decl/struct_copy.cyr _psv_rvx "    if (_psv_rtp(S) == 1) { return 0; }" => "" -> "VK10 "
# mutant: M-VR6 src/frontend/parse/decl/struct_copy.cyr _psv_rv_err "    if (_tn_once(S, n) == 0) { return 0; }" => "" -> "V8h "
# mutant: M-VR7 src/frontend/parse/decl/struct_copy.cyr _psv_rv_err "        _psv_rty(S, fi);\n        PRSTR(\" - it lives" => "        _vsc_rtype(S);\n        PRSTR(\" - it lives" -> "V8h "
# mutant: M-VR8 src/frontend/parse/decl/struct_copy.cyr _psv_rv_err "        _psv_fnm(S, fi);" => "        PRSTR(\"?\");" -> "V9k "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=struct_handle_deref
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
WP="$T/wine"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT"
fails=0
skips=0
rows=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

A64="$T/cc_a64"
QEMU=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$A64" 2> "$T/cc_a64.err" && [ -s "$A64" ]; then chmod +x "$A64"; QEMU=1
    else bad "src/main_aarch64.cyr did not build: $(grep '^error' "$T/cc_a64.err" | head -1 || true)"; fi
else echo "  SKIP the aarch64 leg — qemu-aarch64 not installed"; skips=$((skips + 1)); fi
CX=0
CXC="$T/cc_cx"
if "$CC" < src/main_cx.cyr > "$CXC" 2> "$T/cc_cx.err" && [ -s "$CXC" ] \
   && "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/cxvm.err" && [ -s "$T/cxvm" ]; then
    chmod +x "$CXC" "$T/cxvm"; CX=1
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build: $(grep '^error' "$T/cc_cx.err" "$T/cxvm.err" | head -1 || true)"; fi
WINE=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP the PE run leg — wine not installed (the PE refusals still run)"; skips=$((skips + 1)); fi

# compile <leg> <name>: $T/<name>.<leg> (+ .err); rc in $crc
compile() {
    crc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        aarch64) timeout 60 "$A64" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        cx)      timeout 60 "$CXC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
    esac
}
legs() {
    l="x86_64"
    [ "$QEMU" -eq 1 ] && l="$l aarch64"
    [ "$CX" -eq 1 ] && l="$l cx"
    echo "$l pe"
}
# execute <leg> <name>: runs $T/<name>.<leg>; its exit in $got, its last output line in $last
execute() {
    got=0
    chmod +x "$T/$2.$1"
    case $1 in
        x86_64)  timeout 60 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        aarch64) timeout 120 qemu-aarch64 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        cx)      timeout 120 "$T/cxvm" < "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        pe)      cp "$T/$2.$1" "$T/$2.exe"
                 (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > "$T/$2.$1.out" 2> /dev/null) || got=$? ;;
    esac
    last=$(tail -1 "$T/$2.$1.out" | tr -d '\r')
}
# refused <name> <fragment> <what>: the source is $T/<name>.cyr; ONE `^error` line, holding <fragment>; no warning,
# no binary
refused() {
    rows=$((rows + 1))
    for leg in $(legs); do
        compile "$leg" "$1"
        n=$(grep -c '^error' "$T/$1.$leg.err" || true)
        w=$(grep -c '^warning' "$T/$1.$leg.err" || true)
        if [ "$crc" -eq 0 ]; then bad "$1 $3 ($leg): BUILT (rc 0)"
        elif ! grep '^error' "$T/$1.$leg.err" | head -1 | grep -qF "$2"; then bad "$1 $3 ($leg): refused, but not as expected: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"
        elif [ "$n" -ne 1 ]; then bad "$1 $3 ($leg): $n error lines (want 1)"
        elif [ "$w" -ne 0 ]; then bad "$1 $3 ($leg): a warning beside the refusal: $(grep '^warning' "$T/$1.$leg.err" | head -1 || true)"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): refused, but a binary was written"
        else ok "$1 $3 ($leg): refused"; fi
    done
}
# runs <name> <want> <what>: compiles with no error or warning and exits <want> on every leg
runs() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        if grep -q '^warning' "$T/$1.$leg.err"; then bad "$1 $3 ($leg): a warning: $(grep '^warning' "$T/$1.$leg.err" | head -1)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# dupruns <name> <want> <what>: as `runs`, but "duplicate fn" is the one warning wanted (a redefined fn: the last wins)
dupruns() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        w=$(grep '^warning' "$T/$1.$leg.err" || true)
        case $w in *"duplicate fn '"*) ;; *) bad "$1 $3 ($leg): no duplicate fn warning: the row is not the shape it states"; continue ;; esac
        if [ "$(echo "$w" | wc -l)" -ne 1 ]; then bad "$1 $3 ($leg): a second warning: $w"; continue; fi
        execute "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# tcyr <name> <file>: the crossos values file builds and passes every assertion on every leg
tcyr() {
    rows=$((rows + 1))
    [ -f "$2" ] || { bad "$1 $2 is missing"; return; }
    N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$2")
    cp "$2" "$T/$1.cyr"
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $2 ($leg): did not build: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" -eq 0 ] && [ "$last" = "$N passed, 0 failed ($N total)" ]; then ok "$1 ($leg): $last"
        else bad "$1 ($leg): exit $got, '$last' (want $N passed): $(grep FAIL "$T/$1.$leg.out" | head -2 | tr '\n' ' ')"; fi
    done
}
SWU="a struct value cannot be used as an integer"

echo "=== H (a20): *q of a plain struct handle is the struct q points at, as *p of a *P3 is ==="
HH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct O { s: P3; n; }
struct N { p: *P3; k; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }
fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x, a.y + b.y, a.z + b.z }; return r; }
fn rawq(): *P3 { return alloc(24); }
impl P3 { fn me(self): P3 { return self; } }
'
hsrc() { printf '%s%s\nsyscall(60, main());\n' "$HH" "$2" > "$T/$1.cyr"; }
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x: i64; y: i64; z: i64; }' \
  'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = *q; return l.x + l.y + l.z; }' \
  'syscall(60, main());' > "$T/H0.cyr"
runs H0 42 "the staged repro verbatim: var l: P3 = *q; (139 before)"
hsrc H1 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = P3 { 0, 0, 0 }; l = *q; q.x = 0; return sz(l); }'
runs H1 42 "l = *q copies (12 before, with a false warning)"
hsrc H2 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; return sz(*q) + sz((*q)) - 42; }'
runs H2 42 "sz(*q), sz((*q)) into a by-value parameter"
hsrc H3 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var z: P3 = P3 { 0, 0, 0 }; var o: O = O { z, 1 }; o.s = *q; var o2: O = O { *q, 1 }; q.x = 0; return sz(o.s) + sz(o2.s) - 42; }'
runs H3 42 "o.s = *q and O { *q, 1 } (a field store, a literal element)"
hsrc H4 'fn rq(): P3 { var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; return *q; }
fn main(): i64 { alloc_init(); return sz(rq()); }'
runs H4 42 "return *q; from a fn returning P3"
hsrc H5 'fn main(): i64 {
    alloc_init();
    var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2;
    var n: N = alloc(16); n.p = rawq(); n.p.x = 10; n.p.y = 30; n.p.z = 2;
    var l: P3 = *(*n).p;
    return ((*q).me()).y + (*q).y + sz(l) - 60;
}'
runs H5 42 "(*q).y, ((*q).me()).y, *(*n).p (a *P3 field after (*n))"
hsrc H6 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = P3 { 0, 0, 0 }; var r: P3 = *q + l; return sz(r); }'
runs H6 42 "*q + l dispatches P3_add"
hsrc H7 'var GQ: P3 = 0;
fn main(): i64 {
    alloc_init();
    GQ = alloc(24); GQ.x = 10; GQ.y = 30; GQ.z = 2;
    var lg: P3 = *GQ;
    var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2;
    var c = |k| { var lc: P3 = *q; return sz(lc) + k; };
    var q2: P3 = q;
    var lb: P3 = *q2;
    var r = fncall1(c, 10);
    GQ.x = 0; q.x = 0;
    return sz(lg) + r + sz(lb) - 42 - 52;
}'
runs H7 42 "*GQ of a handle global, *q of a captured handle, *q2 of a bound handle"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct S4 { a: i32; }' 'fn main(): i64 {' '    alloc_init();' \
  '    var b = alloc(16);' '    store64(b, 0x2300000007);' '    var q: S4 = b;' '    var x = *q;' '    var l: S4 = *q;' \
  '    return x + (x >> 32) * 100 + l.a + 28;' '}' 'syscall(60, main());' > "$T/H8.cyr"
runs H8 42 "a 4-byte handle's *q reads its 4 bytes, as *p does (it read 8: 0x23 from past the record)"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'fn sz(v: P3): i64 { return v.x + v.y + v.z; }' \
  'fn rawp(): *P3 { return alloc(24); }' 'fn mkp(): *P3 { var p: *P3 = rawp(); p.x = 10; p.y = 30; p.z = 2; return p; }' \
  'var GQ: P3 = mkp();' 'var W: P3 = *GQ;' 'var W2: P3 = (*GQ);' 'GQ.x = 0;' 'var GH: P3 = mkp();' 'var L: P3 = *GH;' \
  'var M: P3 = P3 { 0, 0, 0 };' 'M = *GH;' 'GH.x = 0;' 'syscall(60, sz(W) + W2.x + sz(L) + M.x - 62);' > "$T/H9.cyr"
runs H9 42 "top level: *GQ in the declaration zone, *GH after a statement (a declaration and an assignment)"
hsrc H10 'fn gl<T>(n): i64 { var q: T = alloc(24); q.x = n; q.y = 30; q.z = 2; var l: T = *q; q.x = 0; return l.x + l.y + l.z; }
fn main(): i64 { alloc_init(); return gl<P3>(10); }'
runs H10 42 "var l: T = *q; at T = P3"
tcyr HA tests/tcyr/crossos/struct_handle_deref.tcyr
hsrc HK1 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); var l: P2 = *q; return 0; }'
refused HK1 "cannot copy '*q' into a variable of a different struct/vector type: 'l'" "var l: P2 = *q; refused as *p is (it compiled)"
hsrc HK2 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); if (*q) { return 1; } return 0; }'
refused HK2 "$SWU - '*q' is the struct 'P3'" "if (*q) refused in D111's words, as if (*p) is (it read the first word)"
hsrc HK2b 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); return *q % 2; }'
refused HK2b "$SWU - '*q' is the struct 'P3'" "*q % 2, as *p % 2"
hsrc HK3 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var x = *q; return x + 32; }'
runs HK3 42 "an untyped var x = *q; takes the first word, as *p does (a regression row)"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'fn sz(v: P3): i64 { return v.x + v.y + v.z; }' \
  'fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }' 'var U = mk3(10);' 'var W: P3 = *U;' \
  'syscall(60, sz(W));' > "$T/HK4.cyr"
refused HK4 "5:9: 'mk3' returns a struct by value, and a struct result needs storage in a fn's frame" "a zone *U of a struct call says the call's refusal alone (a regression row)"
HQ='alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2;'
hsrc H11 "fn main(): i64 { $HQ var l: P3 = *(*(&q)); var l2: P3 = **&q; q.x = 0; return sz(l) + sz(l2) + sz(**(&q)) - 74; }"
runs H11 42 "sz(**(&q)), var l: P3 = *(*(&q));, **&q: **(&q) is *q (139 before)"
hsrc H12 "fn main(): i64 { $HQ var m: P3 = P3 { 0, 0, 0 }; m = **(&q); var z: P3 = P3 { 0, 0, 0 }; var o: O = O { z, 1 }; o.s = **(&q); var o2: O = O { **(&q), 1 }; q.x = 0; return sz(m) + sz(o.s) + sz(o2.s) - 84; }"
runs H12 42 "m = **(&q), o.s = **(&q), O { **(&q), 1 } copy (a word stored, or refused, before)"
hsrc H13 "fn rq2(): P3 { var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; return **(&q); }
fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 0; q.y = 0; q.z = 0; var t: P3 = P3 { 10, 30, 2 }; **(&q) = t; t.x = 0; var r: P3 = **(&q) + t; return (**(&q)).y + sz(rq2()) + sz(r) - 104; }"
runs H13 42 "(**(&q)).y, **(&q) = t, **(&q) + t dispatches P3_add, return **(&q); (refused, or 139, before)"
hsrc H14 "var GQ: P3 = 0;
fn main(): i64 { $HQ GQ = alloc(24); GQ.x = 10; GQ.y = 30; GQ.z = 2; var lg: P3 = **(&GQ); GQ.x = 0; var c = |k| { var lc: P3 = **(&q); return sz(lc) + k; }; return sz(lg) + fncall1(c, 0) - 42; }"
runs H14 42 "**(&GQ) of a handle global, **(&q) of a captured handle (139 before)"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct S4 { a: i32; }' 'fn main(): i64 {' '    alloc_init();' \
  '    var b = alloc(16);' '    store64(b, 0x2300000007);' '    var q: S4 = b;' '    var x = **(&q);' '    var l: S4 = **(&q);' \
  '    return x + (x >> 32) * 100 + l.a + 28;' '}' 'syscall(60, main());' > "$T/H15.cyr"
runs H15 42 "a 4-byte handle's **(&q) reads its 4 bytes, as *q does (it read 8)"
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn main(): i64 { alloc_init(); var u = str_from("ab"); var w: Str = **(&u); return str_len(w) + str_len(**(&u)) + 38; }' \
  'syscall(60, main());' > "$T/H16.cyr"
runs H16 42 "**(&u) of a Str handle is its header, as *u is (it bound the data pointer: 38)"
hsrc HK5 "fn main(): i64 { $HQ var l: P2 = **(&q); return 0; }"
refused HK5 "cannot copy '**(&q)' into a variable of a different struct/vector type: 'l'" "var l: P2 = **(&q); refused as *q is (it compiled)"
hsrc HK6 "fn main(): i64 { $HQ if (**(&q)) { return 1; } return 0; }"
refused HK6 "$SWU - '**(&q)' is the struct 'P3'" "if (**(&q)) refused in D111's words, as if (*q) is (it read the first word)"
hsrc HK7 "fn main(): i64 { $HQ var x = **(&q); return x + 32; }"
runs HK7 42 "an untyped var x = **(&q); takes the first word, as var x = *q; does (a regression row)"
hsrc HK8 "fn main(): i64 { $HQ **(&q) += 1; return 0; }"
refused HK8 "compound assignment to the struct 'q' points at is refused - a struct value is not an integer or a float (write \`*p = *p + b\`)" "**(&q) += 1 names q, as *q += 1 does (it named '*q', hinting **q = **q + b)"

echo "=== S (a21): a store THROUGH a struct handle is the store through a *S / *Str ==="
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn main(): i64 { alloc_init(); var u = str_from("abc"); var t: Str = Str { "xy", 2 }; *u = t; return str_len(u); }' \
  'syscall(60, main());' > "$T/S0.cyr"
refused S0 "4:92: cannot store the inline Str 't' through a pointer - its header lives in this frame and would dangle" "the staged repro verbatim: *u = t refused as through a *Str (it stored t's data word: 3)"
SH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct W { s: Str; n; }
struct Q1 { a; b; }
fn mkq(): Q1 { var r: Q1; r.a = 7; r.b = 8; return r; }
var gt: Str = Str { "xyz", 3 };
var GU: Str = 0;
'
ssrc() { printf '%s%s\nsyscall(60, main());\n' "$SH" "$2" > "$T/$1.cyr"; }
ssrc S1a 'fn st(u: Str): i64 { var t: Str = Str { "xy", 2 }; *u = t; return str_len(u); }
fn main(): i64 { alloc_init(); return st(str_from("abc")); }'
refused S1a "cannot store the inline Str 't' through a pointer" "*u = t through a Str parameter"
ssrc S1b 'fn main(): i64 { alloc_init(); GU = str_from("abc"); var t: Str = Str { "xy", 2 }; *GU = t; return str_len(GU); }'
refused S1b "cannot store the inline Str 't' through a pointer" "*GU = t through a Str handle global"
ssrc S1c 'fn main(): i64 { alloc_init(); var o: W = W { str_from("abc"), 1 }; var t: Str = Str { "xy", 2 }; *o.s = t; return str_len(o.s); }'
refused S1c "cannot store the inline Str 't' through a pointer" "*o.s = t through a Str field"
ssrc S2 'fn st(u: Str): i64 { var p: *Str = str_from("klmn"); *u = *p; return (load64(u) == p) * 10 + str_len(u); }
fn main(): i64 {
    alloc_init();
    var u = str_from("abc");
    *u = gt;
    var r = (load64(u) == &gt) * 10 + str_len(u);
    GU = str_from("abc");
    var h = str_from("pq");
    *GU = h;
    r = r + (load64(GU) == h) * 10 + str_len(GU);
    var o: W = W { str_from("abc"), 1 };
    *o.s = gt;
    r = r + (load64(o.s) == &gt) * 10;
    return r + st(str_from("abc")) - 7;
}'
runs S2 42 "*u = gt, *GU = h, *o.s = gt, *u = *p (a parameter) store the address, as through a *Str (D7 (1), D73)"
ssrc S3 'fn main(): i64 { alloc_init(); var o: W = W { str_from("abc"), 1 }; *o.s = mkq(); return 0; }'
refused S3 "cannot copy 'mkq' into a variable of a different struct/vector type: 's'" "*o.s = mkq() in a *Str's D18 words (it said D13's)"
PSH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct S4 { a: i32; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }
fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }
fn rawq(): *P3 { return alloc(24); }
var GT: P3 = P3 { 1, 1, 40 };
var GQ: P3 = 0;
'
psh() { printf '%s%s\nsyscall(60, main());\n' "$PSH" "$2" > "$T/$1.cyr"; }
psh S4 'fn main(): i64 {
    alloc_init();
    var q: P3 = alloc(24);
    var t: P3 = P3 { 1, 1, 40 };
    *q = t;
    t.x = 9;
    var r = sz(q) - 42;
    *q = mk3(10);
    r = r + sz(q) - 42;
    var p2: *P3 = rawq(); p2.x = 10; p2.y = 30; p2.z = 2;
    q.x = 0;
    *q = *p2;
    r = r + sz(q) - 42;
    q.x = 0;
    *q = p2;
    r = r + sz(q) - 42;
    var h2: P3 = alloc(24); h2.x = 1; h2.y = 1; h2.z = 40;
    *q = h2;
    r = r + sz(q) - 42;
    *q = GT;
    r = r + sz(q) - 42;
    GQ = alloc(24);
    *GQ = h2;
    var c = |k| { *q = t; return sz(q) + k; };
    return r + sz(GQ) + fncall1(c, 0) - 41 - 9;
}'
runs S4 42 "*q = t / mk3(10) / *p2 / p2 / h2 / GT copy, *GQ = h2, *q = t in a closure (refused or a word before)"
psh S5 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); *q += 1; return 0; }'
refused S5 "compound assignment to the struct 'q' points at is refused" "*q += 1 refused as *p += 1 is (it added to the first word)"
psh S6 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); var t2: P2 = P2 { 1, 2 }; *q = t2; return 0; }'
refused S6 "cannot copy 't2' into a variable of a different struct/vector type: 'q'" "*q = t2 of another struct, in *p's words (it said D13's)"
psh S7 'fn main(): i64 {
    alloc_init();
    var b = alloc(16);
    store64(b, 0 - 1);
    var q: S4 = b;
    *q = 9;
    var s: S4 = S4 { 7 };
    var r = (load64(b) >> 32 == 0xFFFFFFFF) * 10 + q.a;
    *q = s;
    return r + (load64(b) >> 32 == 0xFFFFFFFF) * 10 + q.a + 6;
}'
runs S7 42 "a 4-byte handle: *q = 9 and *q = s write its 4 bytes, as through a *S4 (*q = 9 wrote 8)"
psh S8 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.y = 30; q.z = 2; *q = 10; return sz(q); }'
runs S8 42 "*q = 10 stores the word, as through a *P3 (a regression row)"

echo "=== I (a22): *t of an INLINE struct value is refused by name, once, at the * ==="
IDX="cannot dereference"
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn main(): i64 { alloc_init(); var t: Str = Str { "ab", 2 }; var w: Str = *t; return str_len(w); }' \
  'syscall(60, main());' > "$T/I0.cyr"
refused I0 "4:75: $IDX 't': it is an inline struct value (struct 'Str'), not a pointer - use 't' itself, or '&t' for its address" "the staged repro verbatim: var w: Str = *t; (139 before)"
ISH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct W { s: Str; n; }
fn tk(v: Str): i64 { return str_len(v); }
'
# srow <name> <col> <use> <what>: the `Str` t of I0 in `fn main`, one refusal at line 6, column <col>
srow() {
    printf '%sfn main(): i64 { alloc_init(); var t: Str = Str { "ab", 2 }; %s }\nsyscall(60, main());\n' "$ISH" "$3" > "$T/$1.cyr"
    refused "$1" "6:$2: $IDX 't': it is an inline struct value (struct 'Str'), not a pointer" "$4"
}
srow I0b 94 'var w: Str = str_from("q"); w = *t; return str_len(w);' "w = *t; of a Str (an assignment, 139 before)"
srow I0c 72 'return tk(*t);' "tk(*t) into a Str parameter (139 before)"
srow I0d 103 'var o: W = W { str_from("q"), 1 }; o.s = *t; return str_len(o.s);' "o.s = *t; into a Str field (a field store, 139 before)"
srow I0e 77 'return str_len(*t);' "str_len(*t) (139 before)"
IH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct S8 { v; }
struct O { s: P3; n; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }
fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x, a.y + b.y, a.z + b.z }; return r; }
fn gid<T>(x: T): T { return x; }
fn rdb<T>(x: T): i64 { return x.y; }
fn rawq(): *P3 { return alloc(24); }
var GT: P3 = P3 { 10, 30, 2 };
'
isrc() { printf '%s%s\nsyscall(60, main());\n' "$IH" "$2" > "$T/$1.cyr"; }
# irow <name> <col> <operand> <use> <what>: the source `fn main` body, one refusal at line 12, column <col>
irow() {
    isrc "$1" "fn main(): i64 { alloc_init(); var t: P3 = P3 { 10, 30, 2 }; $4 }"
    refused "$1" "12:$2: $IDX '$3': it is an inline struct value (struct 'P3'), not a pointer" "$5"
}
irow I1a 74 t 'var l: P3 = *t; return sz(l);' "var l: P3 = *t; (a declaration, 139)"
irow I1b 94 t 'var l: P3 = P3 { 0, 0, 0 }; l = *t; return sz(l);' "l = *t; (an assignment, 139)"
irow I1c 72 t 'return sz(*t);' "sz(*t) (a by-value argument, 139)"
irow I1d 119 t 'var z: P3 = P3 { 0, 0, 0 }; var o: O = O { z, 1 }; o.s = *t; return sz(o.s);' "o.s = *t; (a field store, 139)"
irow I1e 62 t '*t = 5; return 0;' "*t = 5; (a store through it, 139)"
irow I1f 62 t '*t += 1; return 0;' "*t += 1;"
irow I1g 66 t 'if (*t) { return 1; } return 0;' "if (*t) (139)"
irow I1h 70 t 'return (*t).y;' "(*t).y (refused not-a-struct)"
irow I1i 74 '(t)' 'var l: P3 = *(t); return sz(l);' "*(t), wrapped"
irow I1j 74 t 'var l: P3 = *t + t; return sz(l);' "*t + t, an operator's left operand (139)"
irow I1k 84 t 'var x = 3; return x * *t % 2;' "x * *t % 2: the dereference's refusal, not t's struct (D111's words before)"
irow I1l 73 t 'return rdb(*t);' "rdb(*t): not the generic's scalar-call refusal"
isrc I2a 'fn rs(): P3 { var t: P3 = P3 { 10, 30, 2 }; return *t; }
fn main(): i64 { return sz(rs()); }'
refused I2a "12:52: $IDX 't': it is an inline struct value (struct 'P3')" "return *t; from a fn returning P3 (refused in other words before)"
isrc I2b 'fn f(v: P3): i64 { var l: P3 = *v; return sz(l); }
fn main(): i64 { var t: P3 = P3 { 10, 30, 2 }; return f(t); }'
refused I2b "12:32: $IDX 'v': it is an inline struct value (struct 'P3')" "*v of a by-value parameter (139)"
isrc I2c 'fn main(): i64 { var l: P3 = *GT; return sz(l); }'
refused I2c "12:30: $IDX 'GT': it is an inline struct value (struct 'P3')" "*GT of an inline global (139)"
isrc I2d 'fn main(): i64 { var t: P3 = P3 { 10, 30, 2 }; var c = |k| { var l: P3 = *t; return sz(l) + k; }; return fncall1(c, 0); }'
refused I2d "12:74: $IDX 't': it is an inline struct value (struct 'P3')" "*t of a closure's captured copy (139)"
isrc I2e 'fn main(): i64 { var z: P3 = P3 { 10, 30, 2 }; var o: O = O { z, 1 }; var l: P3 = *o.s; return sz(l); }'
refused I2e "12:83: $IDX 'o.s': it is an inline struct value (struct 'P3'), not a pointer - use 'o.s' itself" "*o.s of a struct-typed field (139)"
isrc I2f 'fn main(): i64 { var l: P3 = *mk3(10); return sz(l); }'
refused I2f "12:30: $IDX 'mk3(10)': it is an inline struct value (struct 'P3')" "*mk3(10) of a call's result (139)"
isrc I2g 'fn main(): i64 { alloc_init(); var p: *P3 = rawq(); p.x = 10; var l: P3 = **p; return sz(l); }'
refused I2g "12:75: $IDX '*p': it is an inline struct value (struct 'P3')" "**p of a *P3 (139)"
isrc I2h 'fn main(): i64 { var s: S8 = S8 { 42 }; var x = *s; return x; }'
refused I2h "12:49: $IDX 's': it is an inline struct value (struct 'S8')" "*s of an 8-byte inline struct (139)"
isrc I2i 'fn main(): i64 { var t: P3 = P3 { 10, 30, 2 }; var l: P3 = *gid(t); return sz(l); }'
refused I2i "12:60: $IDX 'gid(t)': it is an inline struct value (struct 'P3')" "*gid(t) of a generic's struct result (139)"
isrc I2j 'fn main(): i64 { var t: P3 = P3 { 10, 30, 2 }; var m: P3 = *(t + t); return sz(m); }'
refused I2j "12:60: $IDX '(t + t)': it is an inline struct value (struct 'P3'), not a pointer - use 't + t' itself" "*(t + t) of an operator's result (139)"
printf '%s%s\n' "$IH" 'var W: P3 = *GT;
syscall(60, sz(W));' > "$T/I3.cyr"
refused I3 "12:13: $IDX 'GT': it is an inline struct value (struct 'P3')" "a zone var W: P3 = *GT; (139)"
isrc I4 'fn g<T>(v: T): i64 { var x = *v; return x; }
fn main(): i64 { var q: P3 = P3 { 10, 30, 2 }; var s: S8 = S8 { 4 }; return g(q) + g(s); }'
refused I4 "12:30: $IDX 'v': it is an inline struct value (struct 'P3')" "*v in a generic, two struct instances: once (139)"
isrc I5 'fn main(): i64 { var t: P3 = P3 { 10, 30, 2 }; var l: P3 = **(&t); return sz(l); }'
refused I5 "12:60: $IDX '*(&t)': it is an inline struct value (struct 'P3'), not a pointer - use '*(&t)' itself" "**(&t) of an inline P3: *(&t) is t (139 before)"
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn main(): i64 { alloc_init(); var t: Str = Str { "ab", 2 }; var w: Str = **(&t); return str_len(w); }' \
  'syscall(60, main());' > "$T/I5b.cyr"
refused I5b "4:75: $IDX '*(&t)': it is an inline struct value (struct 'Str')" "**(&t) of an inline Str (139 before)"
isrc IK1 'fn main(): i64 { alloc_init();
    var t: P3 = P3 { 10, 30, 2 };
    var l: P3 = *(&t);
    var p: *P3 = rawq(); p.x = 1; p.y = 1; p.z = 40;
    var m: P3 = *p;
    var q: P3 = alloc(24); q.x = 0; q.y = 0; q.z = 0;
    var n: P3 = *q;
    var a = alloc(8); store64(a, 0);
    return sz(l) + sz(m) + sz(n) + sz(*q) + *a - 42;
}'
runs IK1 42 "*(&t) is t, *p of a *P3, *q of a handle (sz(*q) too), *a of an untyped word are no inline value (a regression row)"
isrc IK2 'fn g<T>(v: T): i64 { var t: P3 = P3 { 1, 2, 3 }; var x = *t; return v.x + x; }
fn main(): i64 { return 42; }'
refused IK2 "12:58: $IDX 't': it is an inline struct value (struct 'P3')" "in a never-called generic too (6.8.1, D4: it compiled)"
rows=$((rows + 1))
if "$CC" --syntax-only < "$T/I0.cyr" > /dev/null 2> "$T/IK3.err" && ! grep -q '^error' "$T/IK3.err"; then
    ok "IK3 --syntax-only does not judge *t by type, as D111 is not (a regression row)"
else bad "IK3 --syntax-only refused the I0 source: $(grep '^error' "$T/IK3.err" | head -1 || true)"; fi

echo "=== P (a24): *p of a *S into a *S slot is p, the record's address, for every struct ==="
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'fn rawq(): *P3 { return alloc(24); }' \
  'fn main(): i64 { alloc_init(); var p: *P3 = rawq(); p.x = 10; var h: *P3 = *p; return h.x; }' \
  'syscall(60, main());' > "$T/P0.cyr"
runs P0 10 "the repro verbatim: var h: *P3 = *p; is p (139 with a false warning before)"
PH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct S1 { v; }
struct S4 { a: i32; }
struct SW { s: Str; n; }
struct W { p: *P3; n; }
struct W1 { p: *S1; n; }
struct WS { p: *SW; n; }
struct N { p: *P3; k; }
fn rawq(): *P3 { return alloc(24); }
fn mkp(): *P3 { var p: *P3 = rawq(); p.x = 10; p.y = 30; p.z = 2; return p; }
fn ida(s: *P3): *P3 { return s; }
var GX: *P3 = 0;
'
psrc() { printf '%s%s\nsyscall(60, main());\n' "$PH" "$2" > "$T/$1.cyr"; }
psrc P1 'fn gp(): *P3 { return GX; }
fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    GX = p;
    var pp: **P3 = &p;
    var n: N = N { p, 1 };
    var h: *P3 = *p;
    var h2: *P3 = ((*p));
    var h3: *P3 = **pp;
    var h4: *P3 = *n.p;
    var h5: *P3 = *gp();
    return (h == p) + (h2 == p) + (h3 == p) + (h4 == p) + (h5 == p) + 37;
}'
runs P1 42 "var h: *P3 = *p; / ((*p)) / **pp / *n.p / *gp() in a fn are p (the first word, with a false warning, before)"
printf '%s%s\n' "$PH" 'var GP: *P3 = mkp();
var GH: *P3 = *GP;
var GH2: *P3 = ((*GP));
var GW: W = W { *GP, 1 };
var R0 = (GH == GP) + (GH2 == GP) + (GW.p == GP);
GP.x = 10;
var GH3: *P3 = *GP;
var GW3: W = W { *GP, 1 };
syscall(60, R0 + (GH3 == GP) + (GW3.p == GP) + 37);' > "$T/P2.cyr"
runs P2 42 "top level: *GP into a *P3 global and a literal's *P3 element, in the declaration zone and after a statement"
psrc P3 'fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    var w: W = W { *p, 1 };
    var w2: W = W { n: 2, p: (*p) };
    return (w.p == p) + (w2.p == p) + 40;
}'
runs P3 42 "W { *p, 1 } and W { n: 2, p: (*p) }: the literal's *P3 element is p (the first word before)"
psrc P4 'fn rpd(p: *P3): *P3 { return *p; }
fn rpw(p: *P3): *P3 { return ((*p)); }
fn rgd<T>(p: *T): *T { return *p; }
#inline fn rpi(p: *P3): *P3 { return *p; }
fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    return (rpd(p) == p) + (rpw(p) == p) + (rgd<P3>(p) == p) + (rpi(p) == p) + 38;
}'
runs P4 42 "return *p; / ((*p)) from a fn returning *P3, a generic's at T = P3, an #inline fn's (the first word before)"
psrc P5 'fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    var pp: **P3 = &p;
    return (ida(*p) == p) + (ida(**pp) == p) + (ida(((*p))) == p) + 39;
}'
runs P5 42 "ida(*p), ida(**pp), ida(((*p))) into an s: *P3 parameter pass p (a regression row: p before too)"
psrc P6 'var GQ: P3 = 0;
fn rpq(): *P3 { var q: P3 = GQ; return *q; }
fn main(): i64 {
    alloc_init();
    var q: P3 = alloc(24);
    GQ = alloc(24);
    var h: *P3 = *q;
    var hg: *P3 = *GQ;
    var w: W = W { *q, 1 };
    var c = |k| { var hc: *P3 = *q; return (hc == q) + k; };
    return (h == q) + (hg == GQ) + (w.p == q) + (rpq() == GQ) + (ida(*q) == q) + fncall1(c, 36);
}'
runs P6 42 "*q of a P3 handle (a local, a handle global, a capture) into a *P3 declaration, element, return, argument is q"
psrc P7 'fn rp1(p: *S1): *S1 { return *p; }
fn rp4(p: *S4): *S4 { return *p; }
fn ida1(s: *S1): *S1 { return s; }
fn r1(): *S1 { return alloc(8); }
fn r4(): *S4 { return alloc(8); }
fn main(): i64 {
    alloc_init();
    var p1: *S1 = r1();
    p1.v = 5;
    var p4: *S4 = r4();
    var h1: *S1 = *p1;
    var h4: *S4 = *p4;
    var w1: W1 = W1 { *p1, 1 };
    return (h1 == p1) + (h4 == p4) + (w1.p == p1) + (rp1(p1) == p1) + (rp4(p4) == p4) + (ida1(*p1) == p1) + 36;
}'
runs P7 42 "a 1-word S1 and a 4-byte S4: the declaration, the element, the return, the argument are p"
psrc P8 'fn rps(p: *SW): *SW { return *p; }
fn ids(s: *SW): *SW { return s; }
fn rsw(): *SW { return alloc(24); }
fn main(): i64 {
    alloc_init();
    var p: *SW = rsw();
    p.n = 5;
    var h: *SW = *p;
    var w: WS = WS { *p, 1 };
    return (h == p) + (w.p == p) + (rps(p) == p) + (ids(*p) == p) + 38;
}'
runs P8 42 "a struct with a Str field: the declaration, the element, the return, the argument are p"
psrc PK1 'fn main(): i64 { alloc_init(); var p: *P3 = mkp(); var l: P3 = *p; var x = *p; p.x = 0; return sz(l) + x - 10; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }'
runs PK1 42 "kept: *p into an inline P3 copies the record, an untyped var x = *p; is the first word (a regression row)"
psrc PK2 'fn ap(x: *P3, p: *P3): i64 { var x0 = x; x = *p; return (x == x0) * (x.x == 10); }
fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    var q: P3 = alloc(24);
    q.x = 10;
    var h: *P3 = rawq();
    var h0 = h;
    h = *p;
    var r = (h == h0) * (h.x == 10);
    GX = rawq();
    var g0 = GX;
    GX = *p;
    r = r + (GX == g0) * (GX.x == 10);
    var w: W = W { rawq(), 1 };
    var w0 = w.p;
    w.p = *p;
    r = r + (w.p == w0) * (w.p.x == 10);
    var d: *P3 = rawq();
    var d0 = d;
    var pd: **P3 = &d;
    *pd = *p;
    r = r + (d == d0) * (d.x == 10);
    var f: *P3 = rawq();
    var f0 = f;
    var pf: **P3 = &f;
    var ppf: ***P3 = &pf;
    **ppf = *p;
    r = r + (f == f0) * (f.x == 10);
    var e: *P3 = rawq();
    var e0 = e;
    e = *q;
    r = r + (e == e0) * (e.x == 10);
    return r + ap(rawq(), p) + 35;
}'
runs PK2 42 "kept: an assignment into a *P3 (a local, a parameter, a global, a *P3 field, through a **P3, through a ***P3 (**ppf = *p); *q of a handle) copies the record into its pointee, as h = l (6.7.11's ST-2; 6.7.17's D14; a regression row)"
psrc PK3 'fn main(): i64 { alloc_init(); var p: *P3 = mkp(); var h: *P2 = *p; return (h == 10) + 41; }'
rows=$((rows + 1))
for leg in $(legs); do
    [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
    compile "$leg" PK3
    if [ "$crc" -ne 0 ] || [ ! -s "$T/PK3.$leg" ]; then bad "PK3 ($leg): did not build: $(grep '^error' "$T/PK3.$leg.err" | head -1 || true)"; continue; fi
    nw=$(grep -c '^warning' "$T/PK3.$leg.err" || true)
    if [ "$nw" -ne 1 ] || ! grep '^warning' "$T/PK3.$leg.err" | grep -qF "17:67: assigning non-pointer to typed pointer"; then
        bad "PK3 ($leg): want one warning at 17:67 'assigning non-pointer to typed pointer': $(grep '^warning' "$T/PK3.$leg.err" | head -2 | tr '\n' ' ')"; continue; fi
    execute "$leg" PK3
    if [ "$got" = 42 ]; then ok "PK3 kept: var h: *P2 = *p; of a *P3 warns and takes the first word ($leg): exit 42"
    else bad "PK3 ($leg): exit $got, want 42"; fi
done
psrc PK4 'struct W2 { p: *P2; n; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); var w: W2 = W2 { *p, 1 }; return 0; }'
refused PK4 "cannot assign 'p: *P2' from '*p', which is the struct 'P3'" "kept: W2 { *p, 1 } of a *P3 into a *P2 element is refused (a regression row)"
psrc PK5 'fn idb(s: *P2): *P2 { return s; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); return idb(*p); }'
refused PK5 "cannot pass '*p' to a parameter of a different struct type in a call to 'idb'" "kept: idb(*p) of a *P3 into an s: *P2 parameter is refused (a regression row)"

echo "=== R (a32): return *p of another struct from a fn returning a typed pointer is refused, as W2 { *p, 1 } and idb(*p) are ==="
RX="which is the struct 'P3', from"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'struct P2 { a; b; }' 'fn rawq(): *P3 { return alloc(24); }' \
  'fn rpo(p: *P3): *P2 { return *p; }' 'fn main(): i64 { alloc_init(); var p: *P3 = rawq(); p.x = 10; return rpo(p); }' \
  'syscall(60, main());' > "$T/R0.cyr"
refused R0 "5:30: cannot return '*p', which is the struct 'P3', from 'rpo', which returns '*P2' - return it from a fn returning '*P3', or bind a field" "the repro verbatim: return *p; of a *P3 from a fn returning *P2 (exit 10, silent, before)"
# rrow <name> <line:col> <fragment> <fns> <what>: the fns from line 17, then a `main` that calls none of them
rrow() {
    printf '%s%s\nfn main(): i64 { alloc_init(); return 0; }\nsyscall(60, main());\n' "$PH" "$4" > "$T/$1.cyr"
    refused "$1" "$2: cannot return $3" "$5"
}
rrow R1a 17:32 "'*p', $RX 'rpw', which returns '*P2' - return it from a fn returning '*P3'" 'fn rpw(p: *P3): *P2 { return ((*p)); }' "return ((*p));"
rrow R1b 17:32 "'**pp', $RX 'rpp', which returns '*P2' - return it from a fn returning '*P3'" 'fn rpp(pp: **P3): *P2 { return **pp; }' "return **pp; of a **P3"
rrow R1c 17:57 "'*q', $RX 'rpq', which returns '*P2' - return it from a fn returning '*P3'" 'fn rpq(): *P2 { var q: P3 = alloc(24); q.x = 10; return *q; }' "return *q; of a P3 handle"
rrow R1d 17:38 "'*p', $RX 'rpi', which returns '*P2'" '#inline fn rpi(p: *P3): *P2 { return *p; }' "an #inline fn's return *p; (at its definition, never called)"
rrow R1e 17:28 "'*n.p', $RX 'rpn', which returns '*P2' - return it from a fn returning '*P3'" 'fn rpn(n: N): *P2 { return *n.p; }' "return *n.p; (a *P3 field)"
rrow R1f 18:24 "'*gx()', $RX 'rpg', which returns '*P2' - return it from a fn returning '*P3'" 'fn gx(): *P3 { return GX; }
fn rpg(): *P2 { return *gx(); }' "return *gx(); (a call returning *P3)"
psrc R2a 'fn rgo<T>(p: *P3): *T { return *p; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); return rgo<P2>(p); }'
refused R2a "17:32: cannot return '*p', $RX 'rgo<P2>', which returns '*P2'" "a generic's instance at T = P2 (its *T), named as written"
psrc R2b 'fn rgi<T>(p: *T): *P2 { return *p; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); return rgi<P3>(p); }'
refused R2b "17:32: cannot return '*p', $RX 'rgi<P3>', which returns '*P2'" "a generic's instance at T = P3 (its p: *T)"
psrc R2c '#inline fn rpi(p: *P3): *P2 { return *p; }
fn rpt<T>(p: *P3, v: T): *P2 { return *p; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); return rpi(p) + rpi(p) + rpt(p, 1) + rpt<P3>(p, mkp()); }'
rows=$((rows + 1))
for leg in $(legs); do
    compile "$leg" R2c
    n=$(grep -c '^error' "$T/R2c.$leg.err" || true)
    if [ "$crc" -eq 0 ]; then bad "R2c ($leg): BUILT (rc 0)"
    elif [ "$n" -ne 2 ] || ! grep -q "^error:<source>:17:38: cannot return '\*p', $RX 'rpi'" "$T/R2c.$leg.err" \
       || ! grep -q "^error:<source>:18:39: cannot return '\*p', $RX 'rpt'" "$T/R2c.$leg.err"; then
        bad "R2c ($leg): want one refusal per return (17:38 rpi, 18:39 rpt): $(grep '^error' "$T/R2c.$leg.err" | tr '\n' ' ')"
    elif grep -q '^warning' "$T/R2c.$leg.err"; then bad "R2c ($leg): a warning: $(grep '^warning' "$T/R2c.$leg.err" | head -1)"
    else ok "R2c once per return: an #inline fn replayed twice, a generic's base (a concrete *P2) and its P3 instance ($leg): refused"; fi
done
rrow R3a 17:31 "'*p', $RX 'rps', which returns '*Str'" 'fn rps(p: *P3): *Str { return *p; }' "into a *Str"
rrow R3b 17:31 "'*p', $RX 'rpp', which returns '**P2' - return it from a fn returning '*P3'" 'fn rpp(p: *P3): **P2 { return *p; }' "into a **P2"
rrow R3c 17:31 "'*p', $RX 'rpp', which returns '**P3'" 'fn rpp(p: *P3): **P3 { return *p; }' "into a **P3 (its own struct, one * too many)"
rrow R3d 17:30 "'*p', $RX 'rpu', which returns '*u8'" 'fn rpu(p: *P3): *u8 { return *p; }' "into a *u8"
rrow R3e 17:31 "'*p', $RX 'rpi', which returns '*i64' - return 'p' itself, or bind a field" 'fn rpi(p: *P3): *i64 { return *p; }' "into a *i64"
rrow R3f 17:30 "'*p', $RX 'rp1', which returns '*S1'" 'fn rp1(p: *P3): *S1 { return *p; }' "into a *S1 (a 1-word struct)"
rrow R3g 17:56 "'*p', $RX 'rpe', which returns '*P2'" 'fn rpe(p: *P3): *P2 { if (p == 0) { return 0; } return *p; }' "a later return of the fn"
rrow R3h 18:42 "'*p', $RX 'gb', which returns '*Box<T>'" 'struct Box<T> { v: T; n; }
fn gb<T>(p: *P3, x: T): *Box<T> { return *p; }' "a generic's base into a *Box<T> (judged there, named as written)"
psrc RK1 'fn ru(p: *P3) { return *p; }
fn rpd(pp: **P3): *P3 { return *pp; }
fn rp1(p: *S1): *P2 { return *p; }
fn rp1u(p: *S1): *u8 { return *p; }
fn rss(s: *Str): *u8 { return *s; }
fn rc(p: *P3): *P2 { var c = |k| { return *p; }; return fncall1(c, 0); }
fn rgo<T>(p: *P3): *T { return *p; }
fn rnv<T>(p: *P3): *T { return *p; }
fn r1(): *S1 { return alloc(8); }
fn main(): i64 {
    alloc_init();
    var p: *P3 = mkp();
    var p1: *S1 = r1();
    p1.v = 5;
    var s: *Str = str_from("ab");
    var r = (ru(p) == 10) + (rpd(&p) == p) + (rp1(p1) == 5) + (rp1u(p1) == 5) + (rss(s) == s.data);
    return r + (rc(p) == 10) + (rgo<P3>(p) == p) + 35;
}'
runs RK1 42 "kept: an untyped return of *p is the first word; *pp of a **P3 from a *P3 fn is the pointer; a 1-word struct's *p keeps its word, as the element does, and a *Str's into a *u8 (6.8.8: into a *P2 it is refused); a closure's return is its own; a generic's *T at T = P3 is p and an uncalled one compiles (a regression row)"
psrc RK5 'fn rnd<T>(p: *P3): *T { return *p; }
fn rnd<T>(p: *P3): *T { return p; }
fn main(): i64 { alloc_init(); var p: *P3 = mkp(); return (rnd<P3>(p) == p) + 41; }'
dupruns RK5 42 "kept: an earlier definition of a redefined generic, whose base is parsed though the D1 mark is the last one's, is not judged by its *T (a regression row)"
psrc RK2 'fn ri(p: *P3): i64 { return *p; }
fn main(): i64 { alloc_init(); return ri(mkp()); }'
refused RK2 "17:29: a struct value cannot be returned as i64 - '*p' is the struct 'P3'" "kept: an i64 return of *p of a P3 is 6.7.17's D111 refusal (a regression row)"
psrc RK3 'fn rv(p: *P3): Str { return *p; }
fn main(): i64 { alloc_init(); var s: Str = rv(mkp()); return 0; }'
refused RK3 "17:29: a fn returning the struct \`Str\` takes a value of that struct, or a pointer to one" "kept: a Str fn's return *p of a P3 keeps its own words (a regression row)"
rows=$((rows + 1))
if "$CC" --syntax-only < "$T/R0.cyr" > /dev/null 2> "$T/RK4.err" && ! grep -q '^error' "$T/RK4.err"; then
    ok "RK4 --syntax-only does not judge the return by type, as D111 is not (a regression row)"
else bad "RK4 --syntax-only refused the R0 source: $(grep '^error' "$T/RK4.err" | head -1 || true)"; fi

echo "=== V (a33): an inline struct value into a literal's *S element or a *S return is its address, a frame's return refused ==="
printf '%s\n' 'struct P3 { x; y; z; }' 'struct W { p: *P3; n; }' 'var GL: P3 = P3 { 7, 8, 9 };' 'fn rp(): *P3 { return GL; }' \
  'fn main(): i64 { var w: W = W { GL, 1 }; return rp(); }' 'syscall(60, main());' > "$T/V0.cyr"
sed 's/return GL; }$/return \&GL; }/' "$T/V0.cyr" > "$T/V0t.cyr"   # rp's `return &GL;`: the same code, so GL's layout
rows=$((rows + 1))
for leg in $(legs); do
    [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
    compile "$leg" V0
    if [ "$crc" -ne 0 ] || [ ! -s "$T/V0.$leg" ] || grep -qE '^(error|warning)' "$T/V0.$leg.err"; then
        bad "V0 ($leg): rc $crc or a diagnostic: $(grep -E '^(error|warning)' "$T/V0.$leg.err" | head -1 || true)"; continue; fi
    compile "$leg" V0t
    if [ "$crc" -ne 0 ] || [ ! -s "$T/V0t.$leg" ]; then bad "V0 ($leg): its return &GL; twin did not build"; continue; fi
    execute "$leg" V0t
    want=$got
    execute "$leg" V0
    if [ "$got" = "$want" ]; then ok "V0 the repro verbatim: rp() is &GL (exit $got, (&GL) & 255; GL's first word 7 before) ($leg)"
    else bad "V0 ($leg): exit $got, want (&GL) & 255 = $want"; fi
done
printf '%s\n' 'struct P3 { x; y; z; }' 'struct W { p: *P3; n; }' 'var GL: P3 = P3 { 7, 8, 9 };' 'fn rp(): *P3 { return GL; }' \
  'fn main(): i64 { var w: W = W { GL, 1 }; return rp().y + w.p.z; }' 'syscall(60, main());' > "$T/V0b.cyr"
runs V0b 17 "the repro's twin: rp().y + w.p.z is 8 + 9 (139 before)"
VH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct P1 { v; }
struct S4 { a: i32; }
struct W { p: *P3; n; }
struct W2 { n; p: *P3; }
struct V { w: W2; k; }
struct W1 { p: *P1; n; }
struct W4 { p: *S4; n; }
var GL: P3 = P3 { 7, 8, 9 };
var GQ: P2 = P2 { 5, 6 };
var G1: P1 = P1 { 3 };
fn ida(s: *P3): *P3 { return s; }
'
vsrc() { printf '%s%s\nsyscall(60, main());\n' "$VH" "$2" > "$T/$1.cyr"; }
vsrc V1 'fn main(): i64 {
    var w: W = W { GL, 1 };
    var wn: W = W { n: 1, p: GL };
    var wp: W = W { (GL), 1 };
    var wpp: W = W { ((GL)), 1 };
    var v: V = V { 1, GL, 2 };
    return (w.p == &GL) + (wn.p == &GL) + (wp.p == &GL) + (wpp.p == &GL) + (v.w.p == &GL) + w.p.y + v.w.p.z + 20;
}'
runs V1 42 "W { GL, 1 }, W { n: 1, p: GL }, W { (GL), 1 }, W { ((GL)), 1 } and a nested leaf V { 1, GL, 2 } are &GL (GL's first word before)"
vsrc V2 'fn fs(s: P3): i64 { var w: W = W { s, 1 }; return (w.p == &s) * 10 + w.p.z; }
fn f1(s: P1): i64 { var w: W1 = W1 { s, 1 }; return (w.p == &s) * 10 + w.p.v; }
fn main(): i64 {
    var l: P3 = P3 { 1, 2, 3 };
    var w: W = W { l, 1 };
    l.y = 5;
    var m: P1 = P1 { 4 };
    var w1: W1 = W1 { m, 1 };
    return (w.p == &l) + w.p.y + fs(l) + f1(m) + (w1.p == &m) + 8;
}'
runs V2 42 "a local's W { l, 1 } and a by-value parameter's W { s, 1 } (24 B, 8 B) take the address in their own frame, as var h: *P3 = l; does"
vsrc V3 'var GW: W = W { GL, 1 };
var GWn: W = W { n: 1, p: (GL) };
var GWb: W = W { GB, 1 };
var GV: V = V { 1, GL, 2 };
var GB: P3 = P3 { 1, 2, 3 };
fn main(): i64 { return (GW.p == &GL) + (GWn.p == &GL) + (GWb.p == &GB) + (GV.w.p == &GL) + GW.p.z + GWb.p.y + 27; }'
runs V3 42 "the declaration zone: W { GL, 1 }, named, a global declared below, a nested leaf"
printf '%s%s\n' "$VH" 'alloc_init();
var GW3: W = W { GL, 1 };
var GW4: W = W { n: 2, p: ((GL)) };
syscall(60, (GW3.p == &GL) * 20 + (GW4.p == &GL) * 13 + GW3.p.x + GW4.p.x - 5);' > "$T/V3b.cyr"
runs V3b 42 "top level after a statement: W { GL, 1 } and the named W { n: 2, p: ((GL)) }"
vsrc V4 'fn main(): i64 { alloc_init(); var l: P3 = P3 { 7, 8, 9 }; var c = |k| { var w: W = W { l, 1 }; var h: *P3 = l; return (w.p == h) * 34 + w.p.y; }; return fncall1(c, 0); }'
runs V4 42 "kept: a closure's captured copy into the element is its environment's address, as var h: *P3 = l; there (a regression row)"
vsrc V5 'struct Box<T> { p: *T; n; }
#inline
fn wpi(): i64 { var w: W = W { GL, 1 }; return (w.p == &GL) * 10 + w.p.z; }
fn wg<T>(x: T): i64 { var b: Box<T> = Box<T> { x, 1 }; return (b.p == &x) * 10; }
fn main(): i64 { var b: Box<P3> = Box<P3> { GL, 1 }; return (b.p == &GL) + wpi() + wg(GL) + b.p.y + 4; }'
runs V5 42 "a generic struct's *T at T = P3 (Box<P3> { GL, 1 }), an #inline fn's element, a generic's Box<T> { x, 1 } at T = P3"
vsrc V6 'var G4: S4 = S4 { 6 };
fn r1(): *P1 { return G1; }
fn r4(): *S4 { return G4; }
fn main(): i64 { var w: W1 = W1 { G1, 1 }; var w4: W4 = W4 { G4, 1 }; return (w.p == &G1) + (r1() == &G1) + (w4.p == &G4) + (r4() == &G4) + w.p.v + r4().a + 29; }'
runs V6 42 "an 8-byte and a 4-byte struct: the element and the return are the address"
vsrc V7 'fn r0(): *P3 { return GL; }
fn r1(): *P3 { return (GL); }
fn r2(): *P3 { return ((GL)); }
#inline
fn ri(): *P3 { return GL; }
fn rg<T>(x: T): *T { return GL; }
fn rc<T>(x: T): *P3 { return GL; }
impl P2 { fn gp(self): *P3 { return GL; } }
fn main(): i64 { return (r0() == &GL) + (r1() == &GL) + (r2() == &GL) + (ri() == &GL) + (rg<P3>(GL) == &GL) + (rc(1) == &GL) + (GQ.gp() == &GL) + r0().y + ri().z + 18; }'
runs V7 42 "return GL;, (GL), ((GL)), an #inline fn's, a generic's *T at T = P3, a generic's *P3, a method's: &GL (its first word before)"
MD="from a fn returning *P3 - it lives in this frame and would dangle (return a handle: var q: P3 = alloc(sizeof(P3)); q ="
# vrow <name> <line:col> <fragment> <fns> <what>: the fns from line 17, then a `main` that calls none of them
vrow() {
    printf '%s%s\nfn main(): i64 { return 0; }\nsyscall(60, main());\n' "$VH" "$4" > "$T/$1.cyr"
    refused "$1" "$2: cannot return $3" "$5"
}
vrow V8a 17:51 "the inline P3 'l' from a fn returning *P3 - it lives in this frame and would dangle (return a handle: var q: P3 = alloc(sizeof(P3)); q = l;)" 'fn rl(): *P3 { var l: P3 = P3 { 7, 8, 9 }; return l; }' "return l; of a frame local, refused as would-dangle (it compiled: l's first word)"
vrow V8b 17:28 "the inline P3 's' $MD s;)" 'fn rs(s: P3): *P3 { return s; }' "return s; of a by-value parameter"
vrow V8c 17:52 "the inline P3 'l' $MD l;)" 'fn rl(): *P3 { var l: P3 = P3 { 7, 8, 9 }; return (l); }' "return (l);"
vrow V8d 17:54 "the inline P3 'l' $MD l;)" 'fn rl(): *P3 { var l: P3 = P3 { 7, 8, 9 }; return *(&l); }' "return *(&l); (6.7.13: *(&l) is l; it returned &l)"
vrow V8e 17:45 "the inline P1 'm' from a fn returning *P1 - it lives in this frame and would dangle (return a handle: var q: P1 = alloc(sizeof(P1)); q = m;)" 'fn rm(): *P1 { var m: P1 = P1 { 3 }; return m; }' "an 8-byte local"
vrow V8f 17:28 "the inline P2 's' from a fn returning *P2" 'fn rs(s: P2): *P2 { return s; }' "a 16-byte by-value parameter"
vsrc V8g '#inline
fn ri(): *P3 { var l: P3 = P3 { 7, 8, 9 }; return l; }
fn main(): i64 { return ri().y + ri().z; }'
refused V8g "18:51: cannot return the inline P3 'l' $MD l;)" "an #inline fn's, replayed twice: once"
vsrc V8h 'fn rg<T>(s: T): *T { return s; }
fn main(): i64 { var l: P3 = P3 { 7, 8, 9 }; var q: P2 = P2 { 1, 2 }; return rg(l).y + rg(q).a; }'
refused V8h "17:29: cannot return the inline P3 's' $MD s;)" "a generic's instance at T = P3 (its *T), once beside its P2 instance"
VX="from 'rp', which returns '*P3' - return it from a fn returning"
vrow V9a 17:23 "'GQ', which is the struct 'P2', from 'rp', which returns '*P3' - return it from a fn returning '*P2', or bind a field" 'fn rp(): *P3 { return GQ; }' "return GQ; of another struct from a fn returning *P3 (its first word before)"
vrow V9b 17:51 "'l', which is the struct 'P3', from 'rp', which returns '*P2' - return it from a fn returning '*P3'" 'fn rp(): *P2 { var l: P3 = P3 { 1, 2, 3 }; return l; }' "a frame local of another struct"
vrow V9c 17:24 "'GQ', which is the struct 'P2', $VX '*P2'" 'fn rp(): *P3 { return (GQ); }' "return (GQ);"
vrow V9d 17:24 "'GL', which is the struct 'P3', from 'rp', which returns '*i64'" 'fn rp(): *i64 { return GL; }' "into a *i64"
vrow V9e 17:23 "'GL', which is the struct 'P3', from 'rp', which returns '*u8'" 'fn rp(): *u8 { return GL; }' "into a *u8"
vrow V9f 17:24 "'GL', which is the struct 'P3', from 'rp', which returns '**P3'" 'fn rp(): **P3 { return GL; }' "into a **P3 (its own struct, one * too many)"
vrow V9g 17:24 "'GL', which is the struct 'P3', from 'rp', which returns '*Str'" 'fn rp(): *Str { return GL; }' "into a *Str"
vrow V9h 17:23 "'GL', which is the struct 'P3', from 'rp', which returns '*P1'" 'fn rp(): *P1 { return GL; }' "into a *P1 (an 8-byte struct)"
vrow V9i 17:28 "'s', which is the struct 'P3', from 'rp', which returns '*P2'" 'fn rp(s: P3): *P2 { return s; }' "a by-value parameter of another struct"
vsrc V9j '#inline
fn rp(): *P3 { return GQ; }
fn main(): i64 { return rp() + rp(); }'
refused V9j "18:23: cannot return 'GQ', which is the struct 'P2', $VX '*P2'" "an #inline fn's, replayed twice: once"
vsrc V9k 'fn rgo<T>(x: *T): *T { return GL; }
fn main(): i64 { return rgo<P2>(&GQ); }'
refused V9k "17:31: cannot return 'GL', which is the struct 'P3', from 'rgo<P2>', which returns '*P2'" "a generic's instance at T = P2 (its *T), named as written"
vrow V9l 17:31 "'GL', which is the struct 'P3', from 'rgc', which returns '*P2'" 'fn rgc<T>(x: T): *P2 { return GL; }' "a generic's base with a concrete *P2 (judged there)"
vsrc V9m 'fn idv<U>(u: U): U { return u; }
fn rgo<T>(x: T): *T { var z = x.a; var l: P3 = idv(GL); return l; }
fn main(): i64 { return rgo<P2>(GQ); }'
refused V9m "18:64: cannot return 'l', which is the struct 'P3', from 'rgo<P2>', which returns '*P2'" "a generic's instance whose body called a generic at a new binding before its return (compiled: l's first word)"
vsrc V9n 'struct Bx<U> { v: U; n; }
fn rgo<T>(x: T): *T { var z = x.a; var b: Bx<P1>; b.n = 1; return GL; }
fn main(): i64 { return rgo<P2>(GQ); }'
refused V9n "18:67: cannot return 'GL', which is the struct 'P3', from 'rgo<P2>', which returns '*P2'" "... or named a new struct instance, Bx<P1> (compiled)"
vsrc V9o 'fn idv<U>(u: U): U { return u; }
fn rgo<T>(x: T): *T { var z = x.x; var l: P3 = idv(GL); return l; }
fn main(): i64 { return rgo<P3>(GL); }'
refused V9o "18:64: cannot return the inline P3 'l' $MD l;)" "... at T = P3, its own struct: the frame's refusal names '*P3' (it said '*T')"
vsrc VK1 'fn main(): i64 { var w: W = W { GQ, 1 }; return 0; }'
refused VK1 "17:33: cannot assign 'p: *P3' from 'GQ', which is the struct 'P2' - store it through a '*P2' or bind a field" "kept: W { GQ, 1 } of another struct into a *P3 element is refused (a regression row)"
vsrc VK2 'fn r(): *P3 { return G1; }
fn main(): i64 { var w: W = W { G1, 1 }; return (w.p == 3) * 20 + (r() == 3) * 22; }'
runs VK2 42 "kept: an 8-byte struct of another type keeps its word in a *P3 element and a *P3 return (a regression row)"
vsrc VK3 'struct WS { p: *Str; n; }
var gt: Str = Str { "abc", 3 };
fn rs(): *Str { return gt; }
fn main(): i64 { var w: WS = WS { gt, 1 }; return (w.p == &gt) * 20 + (rs() == &gt) * 19 + str_len(rs()); }'
runs VK3 42 "kept: an inline Str global into a *Str element and a *Str return is its header's address (6.7.16's D19; a regression row)"
vrow VK3b 18:55 "the inline Str 't' from a fn returning *Str - its header lives in this frame and would dangle (return a handle: str_new(data, len))" 'struct WS { p: *Str; n; }
fn rs(): *Str { var t: Str = Str { "abc", 3 }; return t; }' "kept: a frame's inline Str returned from a fn returning *Str keeps D19's words (a regression row)"
vsrc VK4 'fn rawq(): *P3 { return alloc(24); }
fn main(): i64 {
    alloc_init();
    var w: W = W { rawq(), 1 };
    var w0 = w.p;
    w.p = GL;
    var h: *P3 = rawq();
    var h0 = h;
    h = GL;
    return (w.p == w0) * 10 + (w.p != &GL) * 10 + (h == h0) * 10 + w.p.y + h.z - 5;
}'
runs VK4 42 "kept: an assignment w.p = GL / h = GL copies GL into the pointee (6.7.17's D14; 6.7.11's ST-2; a regression row)"
vsrc VK5 'fn rd(): *P3 { return *(&GL); }
fn main(): i64 { var h: *P3 = GL; return (h == &GL) * 20 + (ida(GL) == &GL) * 13 + (rd() == &GL) * 9; }'
runs VK5 42 "kept: var h: *P3 = GL; and ida(GL) (6.7.17's D17) and return *(&GL); (a24) are &GL (a regression row)"
vsrc VK6 'fn ru() { return GL; }
fn main(): i64 { return ru() * 6; }'
runs VK6 42 "kept: an untyped fn's return GL; is GL's first word (a regression row)"
vsrc VK7 'fn ri(): i64 { return GL; }
fn main(): i64 { return ri(); }'
refused VK7 "17:23: a struct value cannot be returned as i64 - 'GL' is the struct 'P3'" "kept: an i64 fn's return GL; is 6.7.17's D111 refusal (a regression row)"
vsrc VK8 'fn rd(): *P3 { return *(&GQ); }
fn main(): i64 { return 0; }'
refused VK8 "17:23: cannot return '*(&GQ)', which is the struct 'P2', from 'rd', which returns '*P3'" "kept: return *(&GQ); of another struct keeps a32's words (a regression row)"
rows=$((rows + 1))
if "$CC" --syntax-only < "$T/V8a.cyr" > /dev/null 2> "$T/VK9a.err" && ! grep -q '^error' "$T/VK9a.err" \
   && "$CC" --syntax-only < "$T/V9a.cyr" > /dev/null 2> "$T/VK9b.err" && ! grep -q '^error' "$T/VK9b.err"; then
    ok "VK9 --syntax-only does not judge the return by type, as D111 and a32 are not (a regression row)"
else bad "VK9 --syntax-only refused the V8a / V9a source: $(grep '^error' "$T/VK9a.err" "$T/VK9b.err" | head -1 || true)"; fi
vsrc VK11 'fn rw(c: i64): *i64 { return *(&c); }
fn rp(p: *i64): *i64 { return *(&p); }
fn rq(pp: **P3): **P3 { return *(&pp); }
fn ru(p: *u8): *u8 { return *((&p)); }
fn rg<T>(p: *T): *T { return *(&p); }
fn main(): i64 {
    var x: i64 = 5;
    var p: *P3 = &GL;
    return (rw(&x) == &x) + (*rp(&x) == 5) + (rq(&p) == &p) + (ru(&x) == &x) + (rg<i64>(&x) == &x) + (rg<P3>(&GL) == &GL) + 36;
}'
runs VK11 42 "return *(&p); of a word from a fn returning a *i64, *u8, **P3, or a generic's *T is p (6.7.13): 6.8.0's a33 refused it as 'the inline ?', a dangling frame value (6.7.24 compiled it)"
vsrc VK10 'fn rgl<T>(x: T): *T { return GL; }
fn rgl<T>(x: T): *T { return 0; }
fn main(): i64 { return (rgl(5) == 0) + 41; }'
dupruns VK10 42 "kept: an earlier definition of a redefined generic returning an inline P3 is not judged by its *T (a regression row)"

FLOOR=154
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: *q of a struct handle is the struct q points at, as *p of a *S is (a20); a store through a handle is the store through a *S / *Str (a21); *t of an inline struct value is refused at the * (a22); *p of a *S into a *S slot is p (a24); return *p of another struct from a typed-pointer fn is refused (a32); an inline struct value into a *S element or return is its address, a frame's return refused (a33)"
