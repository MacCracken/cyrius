#!/bin/sh
# generic_type_arg_unknown_refused.sh — 6.6.8 bite 1b: an explicit type argument that names no
# type (`id<Nope>(4)`) is refused by name, and a forwarded type parameter (`inner<T>(p)` inside a
# generic) resolves to its binding.
#
# ⛔ WHY. `_parse_one_type_arg` classified a type-arg as a TYPE NAME only. A name that was none
# came back 0 — which the instantiation machinery reads as "unbound", i.e. the BASE emission — so
#   * `id<Nope>(4)` compiled clean and ran the i64 base (measured: exit 5), and
#   * `inner<T>(p)` inside `fn outer<T>` hit the same 0: a callee that uses T as a struct became
#     the `rax = 0` dead stub (`outer<Pt>(p)` returned 2, want 16), or — for a body small enough
#     to inline — a compile error raised from outer's own base emission, which nothing calls.
# A bound type parameter now resolves to its binding, and 0 is never a type. The runtime values
# are pinned cross-host by tests/tcyr/crossos/generic_forward_tparam.tcyr; this gate pins the
# compile-time halves the .tcyr runner cannot (a refusal, and exit codes of tiny programs).
#
#   A  id<Nope>(4)                                 -> refused, message names 'Nope'
#   B  a type-arg that is a VARIABLE, not a type    -> refused, message names it
#   C  outer<Pt>(p) forwarding to a looping inner<T> -> 16 (was 2)
#   D  the same with an inlinable inner<T>           -> 16 (was a compile error)
#   E  control: id<i64>(4) / id<i32>(4) / id<Pt>     -> build and run
#   F  id<Color>(4), Color a declared enum            -> refused, message says it is an enum
#   G  id<u64> / <u8> / <u32> / <bool> / <ptr>        -> refused by name (not in the type-arg
#      vocabulary, which is the return-type vocabulary plus f32: a struct, i8/i16/i32/i64, f32/f64, or
#      a bound type parameter — an alias would silently pick a width; these all used to run the i64
#      base). `id<f32>` left this row at 6.7.21 (the user's D8: f32 IS a type argument; its rows are
#      tests/gates/frontend/generic_f32_type_arg.sh's)
#
# ⛔ 6.6.10 (bite 7) — A GENERIC THAT USES T AS A STRUCT HAS NO SCALAR INSTANCE. Its base is the
# `rax = 0` dead stub, and whether it was one was known only while that base was being emitted —
# so every row below BUILT on 6.6.9 and returned 0 (or failed with a misleading "no struct type in
# scope for 'p'"). Each is now refused by name, 'g' (or the forwarding 'outer'):
#   H  g<i64>(5), g(5), `return g<i64>(5)`, `return g(5)`, g<i32>(5), and an inlinable body
#   I  TRANSITIVE: outer<T> forwarding `g<T>(p)` / `g(p)`, called outer<i64>(5) / outer(5) —
#      and with the three fns defined in REVERSE order (the facts are recorded in pass 1)
#   J  `&g` (the address is the stub's)
#   K  two struct type args inferred, or a struct beside a scalar: refused by name 6.6.10 → 6.7.0
#      (it was 0 silently before). ⭐ 6.7.1 (C3) LIFTED the refusal — these build and RUN now,
#      with the right value; the full matrix is tests/tcyr/crossos/generic_two_param_struct.tcyr
#   L  a stub generic returning a struct, received as `var r: Box<i64> = mkb(5)` (its own call path)
#   N  a bad type argument in a `var x = f<..>(..)` receive is reported ONCE (the receive now
#      resolves the instance ahead of the call's own parse, and must not report it a second time)
#   K  (review) the same on every path that emits its OWN call — `var r = mk3(p, q)`,
#      `var r = mk2(p, 1)`, a struct argument, `r = mk2(p, 6)`, and the explicit `mk2<Pt, i64>(p, ..)`
#      receive and assignment: `_gen_resolve_call` swallowed the failed instantiation and the BASE
#      ran with T = i64, silently (6.6.10 refused them once each). Since 6.7.1 each RUNS with the
#      right value; receiving the `Box<Pt>` result into a plain `Box` is refused as a type mismatch,
#      once, as the one-parameter `mk1(p)` is.
#   O  (review) a `pp: *Pt` parameter binds T to i64 (it is a pointer), not to the pointee:
#      `g(pp)` is refused like `g(5)`, `f(pp) - pp` runs the base (exit 1)
#   P  (review) at top level, `w1s(mkw(gp))` — a register-pair INSTANCE result as a struct
#      argument — is refused by name (the class was read from the 8 B base: SIGSEGV)
#   CF (6.7.11) a generic that reads its STRUCT CARRIER's T field as a struct (`b.v.y`, `b: Box<T>`)
#      has no i64 instance: the filed repro builds and exits 44 (CF1; it failed "expected ';', got '.'"
#      at the definition, called or not), `gy(bi)` / `gy<i32>(bi)` with `bi: Box<i32>` and `gy(bf)`
#      with `bf: Box<f64>` are refused naming 'gy' (CF2-CF4), an uncalled definition builds (CF5), and
#      a field typed `Box<T>` one hop down (`o.inner.v.y`, out of the scan's reach) builds through the
#      documented `var t: T = o.inner.v;` (CF6). The runtime rows are generic_struct_inference.tcyr G12.
#      Filed: docs/development/issues/archived/2026-10-10-generic-base-reads-carrier-field-as-struct.md
#      CF7-CF8 (6.7.14) the stub scan's tables grow: the struct-carrier table (`_gcr`) and the T-typed
#      names (`_gsn`) held 64 entries per generic and dropped the 65th without a word, so a later carrier's
#      `z.v.y` failed "expected ';', got '.'" and a later T-typed local's `z.y` "no struct type in scope
#      for 'z'". CF7 the filed repro (a parameter, 63 `var cN: Box<T>;`, then `z`): exit 44; CF7b 130
#      carriers (two growths): 44; CF8 a parameter, 65 `var cN: T = b;`, then `z.y`: 44; CF8b 130: 44.
#      The bounded receivers' table (`_bnr_tab`) is trait_bounds_checked.sh's B1.
#      Filed: docs/development/issues/archived/2026-10-14-generic-carrier-table-caps-at-64-silently.md
#   FC (6.7.14) a generic forwarding its T INSIDE A STRUCT CARRIER into a stub generic is a stub too: the scan's
#      forwarding mode followed a T-typed name only in the callee's direct carrying position, so `gx(mk1(x))` and
#      `gx(b)` (`b: Box<T>`) into `fn gx<T>(b: Box<T>)` (whose `b.v.y` makes it a stub) left the forwarder an i64
#      base, refused at its definition naming 'gx', called or not. The callee's struct-carrier positions are
#      followed now, given a carrier's name or a generic call carrying T (`_gs_fwd_carr` / `_gs_carries`). FC0 the
#      filed repro verbatim (12); FC1 the local form; FC2 `outer<Pt>(p)`; FC3 / FC3b `outer(5)` refused naming
#      'outer'; FC4 a control into a non-stub carrier generic (its base runs); FC5 the method spelling; FC6
#      `mk1<T>(x)`, a nested `wrap(b)`, two levels; FC7 the definition alone. The runtime rows on every target are
#      generic_forward_tparam.tcyr. Filed: docs/development/issues/2026-10-14-generic-forwarding-carrier-into-stub-
#      generic-refused.md
#      Mutants (2026-10-16, a one-edit scratch copy of the tree each, its 2-stage cycc, this gate run from it):
#      MFC1 no carrier positions (the bite reverted) -> RED 8: FC0-FC3b, FC5-FC7 (each refused naming 'gx');
#      MFC2 `_gs_carries` without its call arm (carrier names only) -> RED 6: FC0 FC2 FC3 FC5 FC6 FC7; MFC3 `_gs_mfwd`
#      without `_gs_fwd_carr` -> RED 1: FC5
#   FC8-FC12 (6.7.15) the forwarder's T-typed VALUE itself, whole in the stub's carrier position (`gx(x)`, `x: T`):
#      `_gs_carries` answered 0 for a bare T-typed name at depth 0, so the forwarder kept an i64 base whose `gx(x)`
#      was refused at its definition naming 'gx'; it now carries T as it does nested. FC8 the filed repro verbatim
#      (12); FC9 `outer(5)` refused naming 'outer'; FC10 a control into a non-stub carrier generic given a carrier
#      (9, unchanged); FC11 a `p: *T` name, the method spelling, beside a second type parameter, a `var y: T` local,
#      two levels (82); FC12 / FC12b into a BOUNDED carrier generic (its base bad for its bound; the bound judgement's
#      forward scan reads the same position): `outer(b)` 12, `outer(5)` refused naming 'outer' at the call. The
#      runtime rows on every target are generic_forward_tparam.tcyr FC9-FC14. Filed: docs/development/issues/
#      2026-10-16-generic-passing-t-value-into-stub-carrier-position-refused.md
#      Mutant (2026-10-18): the depth-0 `return 0` back (the lane's previous compiler) -> RED 5: FC8 FC9 FC11 FC12
#      FC12b (refused at outer's definition naming 'gx' / 'gxb')
#   NN (6.7.14) a type argument that is NO NAME — `Box<1 + 2>`, `Box<u128>`, `id<1 + 2>(3)`, `Box<"s">`, `id<*Pt>`,
#      `Box<>`, `Box<true>`: its token's VALUE was read as a name-pool offset ("unknown type 'truct'" / "'struct'" /
#      "'num'" / "'enum'", a string SIGSEGV'd the compiler), the caret one token late, the call's `+ 2>(3)` left to the
#      statement ("expected ';'", "expected '}'" at EOF), a signature's twice (pass 1 and pass 2). `_targ_not_name`
#      refuses it once at the token ("a type argument is a type name, got number 1"; "u128 cannot be a type
#      argument ..."), steps the argument to its `,` / `>` and reads it as i64. NN0 the filed repro verbatim; NN1-NN8
#      the other tokens and positions; a control. Filed: docs/development/issues/2026-10-14-type-argument-non-name-
#      reported-with-garbage-name.md
#      Mutants (2026-10-16, a one-edit scratch copy of the tree each, its 2-stage cycc, this gate run from it):
#      MNN1 `_parse_one_type_arg` without the non-name arm -> RED 9: NN0-NN8 (the garbage names, the cascade, a
#      signature's twice); MNN2 `_targ_skip_arg` stepping one token -> RED 5: NN0 NN4-NN7 (the cascade); MNN3
#      `_targ_skip_arg` reading a `>` inside `( .. )` as a close -> RED 1: NN5 ("expected '=', got ')'")
#   UG (6.7.14, the user's D2 (a), 2026-10-16) `Name<..>` AS A TYPE ARGUMENT, Name no type: the `<` arm of
#      `_parse_one_type_arg` skipped the list and read class 0, "unbound" — the i64 base: `g<Nonexist<u8>>(0)` ran the
#      base and `var c: Box<Nonexist<u8>>;` declared the base Box (the filed repro exited 11), while `g<Nonexist>(0)`
#      was refused; `h<T<u8>>` inside a generic reached h's base. `_targ_bad_gen` refuses each once, at the name —
#      "unknown type 'Nonexist' as a type argument (...)", "a type parameter takes no type arguments: 'T'" — skips the
#      list and reads i64. UG0 the filed repro verbatim; UG1-UG8 the positions (nested, a type parameter in a call /
#      a field / a local, Two<..>'s either argument, sizeof, a field, a global, two calls, a generic body with three
#      instances); a control (Vec<..>, a generic struct declared below, a forwarded Box<T>, Box<Box<Pt>>). The built-in
#      slice's word form is slice_position_refused.sh's K3 (D3 (a)).
#      Filed: docs/development/issues/archived/2026-10-10-unknown-generic-name-accepted-as-type-argument.md
#      Mutants (2026-10-16, a one-edit scratch copy of the tree each, its 2-stage cycc, this gate run from it):
#      MUG1 `_parse_one_type_arg` without the `_targ_bad_gen` call -> RED 9: UG0-UG8 (each BUILT); MUG2
#      `_targ_bad_gen` without its type-parameter arm -> RED 2: UG2 UG3 ("unknown type 'T'"); MUG3
#      `_targ_bad_gen` reporting without `_tn_once` -> RED 1: UG8 (three lines, one per instance)
#   SG (6.7.14, the user's D6 (a), 2026-10-16) A SIGNATURE'S GENERIC STRUCT READS ITS TYPE ARGUMENTS AT THE DEFINITION:
#      `_gtype_sid` kept the base when an argument did not resolve, so `fn gm(m: Mp<K, V>, b)` (K / V declared nowhere)
#      compiled as the base `Mp`, `m: Box<Zork>` took a `Box<i64>`, while `var m: Mp<K, V>;` was refused. PARSE_FN_DEF's
#      pass 2 reads a parameter's and a return's list as a local's annotation does, minting nothing (`_gtype_sid_def`
#      -> `_targ_chk`). SG0 the filed repro verbatim (once, naming 'K'); SG1-SG7 Mp<Nonexist, i64>, *Mp<K, V>, : Mp<K, V>,
#      m: Box<Zork> called with a Box<i64>, nested and a method's, a generic's own signature with three instances (once),
#      a fn called above its definition; a control (a generic's own K, V; a struct declared below the fns).
#      Filed: docs/development/issues/archived/2026-10-09-undeclared-generic-type-arguments-accepted.md
#      Mutant (2026-10-16, a one-edit scratch copy of the tree, its 2-stage cycc, this gate run from it): MSG1
#      `_gtype_sid_def` without its `_targ_chk` call -> RED 8: SG0-SG7 (each BUILT, as on the compiler before it)
#   NG (6.7.15, the user's D6 (a), 2026-10-18) `Name<..>` ON A NON-GENERIC STRUCT OR A SCALAR: the list was skipped
#      unread — `var c: Pt<i64>;`, `g<Pt<i32>>(0)`, `g<i64<u8>>(0)`, `var b: Box<Pt<nosuch>>;`, `fn f(p: Pt<i64>)`, a
#      `: Pt<i64>` return and `Vec<Pt<nosuch>>` compiled (the filed repro exited 31) and a name inside was never checked.
#      `_ngt_refuse` refuses each once, at the name — "'Pt' is not a generic struct: it takes no type arguments", "'i64'
#      takes no type arguments" — the list skipped and the name's own type read, so nothing cascades. NG0 the filed repro
#      verbatim; NG1-NG8 the positions (a Vec element's in a local and a field; a parameter, a return, `*Pt<..>` both
#      ways, a scalar parameter; local annotations; a literal head, `Box<i32<u8>>`, sizeof, `g<f64<u8>>`; globals; a
#      generic body with three instances; `Box<Result<..>>` keeping its own refusal alone; a pointer return in source
#      order, not pass 1's); a control (Box<Pt>, Box<Box<Pt>>, Vec<i64>, Vec<Box<Pt>>, Vec<Vec<i64>>, g<Box<Pt>>).
#      Filed: docs/development/issues/archived/2026-10-16-non-generic-type-given-type-arguments-compiles.md
#      Mutants (2026-10-18, a one-edit scratch copy of src/ each, its cycc built from it, this gate run with CYCC= it):
#      MNG1 `_ngt_refuse` answering 0 (the bite off) -> RED 8: NG0-NG6, NG8 (each BUILT); MNG2 `_gen_ann_sid`'s
#      non-generic arm without it -> RED 7: NG0 NG2-NG6 NG8; MNG3 its scalar arm without it -> RED 2: NG3 NG5; MNG4 the
#      parameter site without it -> RED 1: NG2; MNG5 `_parse_one_type_arg`'s `<` arm without it -> RED 2: NG0 NG4; MNG6
#      `_vec_el_args` without it -> RED 1: NG1; MNG7 `_ptr_step_peek`'s pass-1 early return gone -> RED 1: NG8 (pass 1
#      reported first); MNG8 `_ptr_tok_sid`'s early return gone -> RED 1: NG8; MNG9 the struct-return site without it
#      -> RED 1: NG2. Defensive, no killing row (named):
#      `_ngt_refuse`'s `_tn_once` — `ERR_IDENT`'s own repeat check (`_err_dup`, 6.7.14) already prints a report at one
#      token once; kept so the latch matches `_tn_refuse`'s.
#   SR (6.7.15, the user's D7 (a), 2026-10-18) THREE MORE SIGNATURE POSITIONS READ A GENERIC STRUCT'S TYPE ARGUMENTS AT
#      THE DEFINITION, as SG's parameter and return do: a multi-value return element `(Box<Zork>, i64)` (`_mret_elem`
#      took `_gtype_sid`, which keeps the base), a trait member's `b: Box<nosuch>` (`_trs_type` skipped the list) and a
#      `*fn(Box<Zork>): i64` parameter type (`_pty_name` skipped it) compiled as the base `Box` (the filed repro exited
#      1). Each is read by `_targ_chk` — every refusal once at its token, nothing instantiated — the fn's and the trait
#      member's own type parameters names. SR0 the filed repro verbatim (three lines); SR1 the element in a generic with
#      two instances (once); SR2 a member's `*Box<Box<Zork>>` parameter and `(Box<Zork>, i64)` return; SR2b a member's
#      walk ends at its first refusal (one report per member, as the reader's others); SR3 `*fn(Box<Zork>)` in a generic
#      with three instances (once); SR4 `**Box<Zork>` (refused before too) still once; a control ((Box<Pt>, i64),
#      `b: Box<i64>` / `Box<U>` / `*fn(Box<U>)` in a member, `*fn(Box<Pt>)`, a generic's own `*fn(Box<U>)`, Box<Later>
#      with Later declared below, in each position).
#      Filed: docs/development/issues/archived/2026-10-16-generic-type-args-unread-in-mret-trait-and-fn-pointer-signatures.md
#      Mutants (2026-10-18, a one-edit scratch copy of src/ each, its cycc built from it, this gate run with CYCC= it):
#      the lane's previous compiler (373ab3d29) -> RED 6: SR0-SR4 (each built; SR4's `**Box<Zork>` alone was refused); MSR1 `_mret_elem`
#      on `_gtype_sid` again -> RED 2: SR0 SR1; MSR2 `_trs_targs` answering 0 -> RED 3: SR0 SR2 SR2b; MSR3 `_pty_targs`
#      answering 0 -> RED 3: SR0 SR3 SR4; MSR4 `_targ_is_tp` without the member's `_trs_fn` arm -> RED 1: the SR control
#      ("unknown type 'U'"); MSR5 `_trs_targs` not ending the walk -> RED 1: SR2b (two lines)
#   PL (6.7.16) A `**Box<Zork>` PARAMETER'S REFUSAL SWALLOWED THE NEXT PARAMETER'S ERROR: the slot's pointee pin is read
#      while the `*` is marked (`_mark_ptr_param` -> `_param_pin` -> .. -> `_gen_ann_sid`), whose refusal sets the panic
#      latch, so `fn ap(p: **Box<Zork>, q: Nope)` reported 'Zork' alone (`*Box<Zork>` reported both). The latch is put
#      back around the pin's read, as `_targ_chk` does; the refusal stands at its token once (the parameter reader's
#      read of the same list repeats it). PL0 the filed repro verbatim (two lines); PL1 a generic's, two instances; PL2
#      `***Box<Zork>`; PL3 two such parameters, then one more; a control (`**Box<Pt>`, exit 4). SR4 stays once.
#      Filed: docs/development/issues/archived/2026-10-18-double-pointer-generic-parameter-refusal-swallows-the-next.md
#      Mutant (2026-10-20): the lane's previous compiler (1e3aad696) -> RED 4: PL0-PL3 (the first line alone)
#   NR (6.7.16, the user's D7, 2026-10-19) `Name<..>` ON A NON-GENERIC STRUCT OR A SCALAR IN THE POSITIONS D6 DID NOT
#      REACH: a pointer field `p: *Pt<i64>` (its pointee above or further down, `_fld_ngt`), a trait member's type
#      (`_trs_ngt`: a refusal ends the member's walk, as the reader's others), a multi-value element (`_mret_elem`), a
#      `*fn( .. )` type and a `**Pt<..>` parameter (`_pty_name`), a `*i32<u8>` local / global / return / field / element
#      (`_ptr_annot`) compiled with the list unread (the filed stage1 exited 7); a scalar return `: i64<u8>`, a by-value
#      field `f: Pt<i64>` / `g: i64<u8>` and a slice element `[Pt<i64>]` were parse errors (a return's cascaded). Each
#      is D6's line, once, at the name, the list stepped (`_ngt_skip`, `_tn_slice_ngt`); the impl check counts a
#      `Pt<..>` return as its reader's refusal (`_tr_rt_bad`), so neither side adds "'P.r' returns ..". NR0-NR5 the
#      filed programs verbatim; NR6-NR10 the rest of each reader's positions, a generic's instances once; NR11 / NR12 a
#      member's and a method's `: Pt<i64>` against the other's `: Pt`; NRX --syntax-only silent, as D6; a control.
#      Filed: docs/development/issues/archived/2026-10-18-non-generic-type-arguments-unrefused-in-remaining-positions.md
#      Mutants (2026-10-20): the lane's previous compiler (b56d6abb7) -> RED 14 (NR0-NR12, NRX: built, parse errors,
#      the impl's line); MNR1 `_tr_rt_bad` without its `_ngt_tail` arm -> RED 2: NR11 NR12 (the impl check's line).
#      NR13 (a find repaired in passing): a union's by-value field, PARSE_UNION_DEF's parallel copy of the struct's
#      field reader, the same; its mutant (the D7 commit's compiler, 4c6a024a3) -> RED 1: NR13 (the parse error).
#      NR14 (a find repaired in passing): a slice's pointer element `[*Pt<i64>]` (`_tn_slice_ptr_el`) the same; its
#      mutant (the compiler before it, eafa5a40d) -> RED 1: NR14 (the parse errors).
#   NT (6.7.16, the user's D93, 2026-10-20) A TUPLE ELEMENT GIVEN TYPE ARGUMENTS — `(i64<u8>, i64)`, `(f64<i32>, ..)`,
#      `(bool<u8>, ..)` in a field, a global, a parameter or a local — compiled with the list stepped unread (`_tup_elem`),
#      while the same tuple as a trait member's parameter or a multi-value return was refused. D7's line once at the
#      element's name (`_tup_ngt`), silent under --syntax-only, pass 1's quiet scan and the replay silent. NT0 the filed
#      tup.cyr verbatim (five lines); NT1 a generic body, three instances (once, beside R4's line); NT2 a global after
#      the first statement and a nested list; NT3 an element that is no tuple type keeps its own line; NTX; a control.
#      Filed: docs/development/issues/archived/2026-10-20-tuple-element-scalar-type-arguments-unread.md
#      Mutant (2026-10-21): the lane's previous compiler (d06199187) -> RED 3: NT0 NT1 NT2 (each built, or R4's line
#      alone); NT3, NTX and the control green on it.
#   NS (6.7.16, the user's D89, 2026-10-20) A GENERIC STRUCT INSTANCE AS A SLICE ELEMENT — `[Box<i64>]`, `slice<Box<i64>>`,
#      `[*Box<i64>]` — was a parse error ("expected ']', got '<'"; the word form "expected '='" + "undefined variable
#      'i64'"), where `[Pt]` declares. It declares (`_tn_slice_gen`: the instance, its width the instance's size;
#      `_tn_slice_gptr`: a pointer element's list read by `_targ_chk`), and its list is read as any annotation's. NS0 the
#      filed repro verbatim (7); NS1 an unknown type; NS2 D5's extra argument in each spelling; NS3 D7's inside the
#      list; NS4 a generic body, three instances (once); NSX. The run rows (the widths, the reads, a generic's instances)
#      are tests/tcyr/crossos/slice_generic_element.tcyr.
#      Filed: docs/development/issues/archived/2026-10-20-generic-struct-slice-element-parse-error.md
#      Mutant (2026-10-21): the lane's previous compiler (7ec606f70) -> RED 5: NS0-NS4 (the parse errors); NSX green.
#   NC (6.7.16) A TYPE ARGUMENT'S NAME REFUSAL IS AT THE NAME — "unknown type 'Nope' as a type argument", "'Color' is an
#      enum, not a type argument" and "generic type-args must be a scalar .. Result/Option/.. are unsupported" pointed at
#      the token after the name (the `>`, `,` or `<`: both readers had consumed it), where the `Nope<i8>` form and every
#      annotation refusal point at the name. NC0 one of each, each at its name; the SG / SR / PL / NS rows' positions
#      moved with it (and generic_struct_field.sh PD2 / PA1 / PA3 / PA4, struct_field_type_unknown_refused.sh VP0 / VP7,
#      handle_type_args.sh, traits_checked.sh TRR10, dyn_checked.sh F8r7 / F8p8). Mutant (2026-10-21): the lane before
#      (b7dcf25da) -> RED NC0 and the 20 moved rows.
#   UC (6.7.16) AN EXPLICIT-GENERIC CALL OF A NAME THAT IS NOTHING — `nofn<i64>(1)` — read its type arguments as
#      comparisons: "undefined variable 'nofn'", "undefined variable 'i64'", "expected ';', got '>'" (three lines for one
#      mistake); as a statement "expected '=', got '<'" first; under --syntax-only (lint's pre-pass) a sibling module's
#      generic called so was a false syntax error. Now `_call_undef`'s callee (6.7.15): "undefined function 'nofn'" once,
#      at the name, the list, the call and its chain stepped (`_ugc_call`; the statement, `_stmt_undef_gcall`), silent
#      under --syntax-only — when every name in the list is a type here (`_ugc_open`), so a shift or two comparisons of
#      values keep their reading (UC9, UC10). UC1-UC8, UCX (a find met fixing
#      issues/archived/2026-10-18-pair-class-return-refusal-beside-the-values-own-error.md). Mutants (2026-10-20, a scratch copy
#      of the tree, its 2-stage cycc, this gate run from it): the compiler before it (e9df2922) -> RED 15: UC1-UC8 (three
#      lines), UCX x7; MUC1 `_ugc_open` taking any list (`_tok_targs_close`) -> RED 2: UC9 UC10 ("undefined function
#      'zz'", UC10 an arity line too); MUC2 `_stmt_explicit_generic` without the statement arm -> RED 4: UC2 UC3, UCX uc2
#      uc3 (CF1 / UG0 read the issue archive, which the scratch copies left out: not counted).
#      6.7.20 (met in the lint sibling-trait fix): a list name that is NOTHING here (`_ugc_nothing`) is a type name too —
#      comparisons do not chain, so `nofn < Nope > (1)` is no expression; it was three lines, and under --syntax-only a
#      sibling's generic called with a sibling's struct (`f<Sq>(p)`) a false "expected ';', got '>'". A `,` at the
#      list's top between such names reads as type arguments only at the statement's own level (`_ugc_bare`). And
#      --syntax-only parses the call's arguments and chain (`_ugc_synonly`; they were stepped unread). UC11-UC15 one
#      line each, UCX for them, UC16 / UC17 controls (inside a bracket: two comparisons; a value in the list), UCS1-UCS3
#      an argument's grammar error reported, UCS4 named arguments and a chain clean. Mutants (2026-12-12, a scratch copy
#      of src/ each, CYCC= its cycc): the compiler before (4bac72c96) -> RED 14 (every new row but UC16 / UC17);
#      `_ugc_bare` answering 1 -> RED 1: UC16; answering 0 -> RED 5: UC14 UC15, UCX uc14 uc15, UCS ucs3.
#      The 6.7.20 review: the statement level is every statement block (`_ugc_bhead`: else, loop, bare, match arm,
#      closure, defer, do, @unsafe, case label, for-in) — UC18-UC29 and their UCX, UC30 / UC31 struct-literal controls.
#      Mutant (2026-12-13, CYCC= the compiler before): `_ugc_block` with `)` and a fn header only -> RED 24: UC18-UC29
#      ("expected '=', got '<'" in a build too) and their UCX; UC30 / UC31 green.
#   M  CONTROLS that must still build and run: a 20,000,001-deep scalar generic TAIL recursion
#      (exit 1; the prototype that diverted every generic off the tail path made it rc 139), a
#      stub generic nobody calls with a scalar (exit 3), and the struct call of every H/I shape
#      (exit 12 / 14). A vector local as an inferred argument (its descriptor once read as "struct 2093") built and
#      ran (exit 10) through 6.7.16; since 6.7.17's D24 (the user: a vector value that is no call follows the call, which
#      6.7.16's D101 refuses into a word parameter) it is refused by name, inferred or `tw<i64>(a)` alike, and never
#      as a struct.
#
# Mutations: drop the `_tp_resolve` consult in _type_arg_leaf -> C, D RED (refused as unknown
# `T`). Drop the refusal -> A, B, F, G RED (rc 0). Drop the `_is_enum_name` arm -> F RED
# (refused, but as an "unknown type"). (6.6.8's third mutation, "let _call_forwarded_base inline
# -> D RED", went GREEN at 6.6.10 and that fn was retired: outer's base is now a transitive stub
# whose body is skipped, so no replay of the inlinable inner<T> is left for it to suppress.)
# 6.6.10 (src/frontend/parse/fn/; each run on a scratch tree, never the repo):
#   `_gen_call_head` never calls _refuse_gen_stub     -> H, I RED (rc 0, the stub's 0)
#   drop `_tc_generic_divert` from _tc_must_divert     -> H's `return g(5)` RED (rc 0)
#   _tc_generic_divert returns 1 for EVERY generic      -> M's tail recursion RED (rc 139)
#   `_gen_close` returns at once (no transitive half)   -> I RED (rc 0)
#   drop the `_gen_addr_check` call (parse/expr/factor.cyr)    -> J RED (rc 0)
#   6.7.1: `_instantiate_generic_fn` refusing a struct beside a second type argument again (the
#   pre-6.7.1 `-3`) -> K RED (refused, rc 1)
#   drop the `_gen_own_call_check` in the asv_pair receive (parse/decl/var.cyr; both struct receives are
#   `_var_srcv` since 6.7.20) -> L RED (rc 0)
#   drop the vector guard in _infer_conc_at_cursor      -> M's vector row RED
#   drop the `_targs_resolvable` early-out in _gen_resolve_call -> N RED (reported twice)
#   6.7.11: `_gs_use` mode 0 without `_gs_cfield` -> CF1 / CF5 RED (the definition fails), CF2-CF4
#   RED (refused, but by the parse error, not by name)
#   6.7.14 (a one-edit scratch copy of the tree each, its 2-stage mutant cycc, this gate run from it):
#   `_gcr_add` dropping at 64 again -> CF7 / CF7b RED ("expected ';', got '.'"), CF8 green;
#   `_gsn_add` dropping at 64 again -> CF8 / CF8b RED ("no struct type in scope for 'z'"), CF7 green
#   (review) `_is_ptr_param` / `_mark_ptr_param` inert -> O RED;
#   `_refuse_toplevel_pair_arg` on FINDFN -> P RED (BUILT)
# The runtime halves (inference on every path, signature types) are mutation-proven by
# tests/tcyr/crossos/generic_struct_inference.tcyr — its header lists them.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: generic_type_arg_unknown_refused: no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "SKIP: generic_type_arg_unknown_refused: mktemp -d failed"; exit 77; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT"
fails=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }
build() { rc=0; "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$?; }
refused() { # <name> <ident> <what>
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif ! grep -q "unknown type '$2' as a type argument" "$T/$1.err"; then
        bad "$3: refused, but not by name: $(grep '^error' "$T/$1.err" | head -1)"
    else ok "$3: refused, naming '$2'"; fi
}
exits() {   # <name> <want> <what>
    build "$1"
    if [ "$rc" -ne 0 ]; then bad "$3: rc $rc: $(grep '^error' "$T/$1.err" | head -1)"; return; fi
    chmod +x "$T/$1.bin"; got=0; "$T/$1.bin" || got=$?
    if [ "$got" -eq "$2" ]; then ok "$3: exit $got"; else bad "$3: exit $got, want $2"; fi
}

printf 'fn id<T>(v: T): i64 { return v + 1; }\nfn main(): i64 { return id<Nope>(4); }\nsyscall(60, main());\n' > "$T/a.cyr"
refused a Nope "A: an unknown type name as a type argument"
printf 'fn id<T>(v: T): i64 { return v + 1; }\nfn main(): i64 { var k = 3; return id<k>(4); }\nsyscall(60, main());\n' > "$T/b.cyr"
refused b k "B: a variable as a type argument"

printf 'struct Pt { x; y; }\nfn inner<T>(p: T): i64 { var s = 0; var i = 0; while (i < 4) { s = s + p.y; i = i + 1; } return s + p.x; }\nfn outer<T>(p: T): i64 { var r = inner<T>(p); return r + 2; }\nfn top(a): i64 { var p: Pt; p.x = a; p.y = 3; var r = outer<Pt>(p); return r; }\nsyscall(60, top(2));\n' > "$T/c.cyr"
exits c 16 "C: a forwarded T reaches the looping struct instance"
printf 'struct Pt { x; y; }\nfn inner<T>(p: T): i64 { return p.y * 4 + p.x; }\nfn outer<T>(p: T): i64 { var r = inner<T>(p); return r + 2; }\nfn top(a): i64 { var p: Pt; p.x = a; p.y = 3; return outer<Pt>(p); }\nsyscall(60, top(2));\n' > "$T/d.cyr"
exits d 16 "D: a forwarded T reaches the inlinable struct instance"

printf 'struct Pt { x; y; }\nfn id<T>(v: T): i64 { return v + 1; }\nfn gx<T>(p: T): i64 { return p.x; }\nfn main(): i64 { var p: Pt; p.x = 30; p.y = 1; return id<i64>(4) + id<i32>(4) + gx<Pt>(p); }\nsyscall(60, main());\n' > "$T/e.cyr"
exits e 40 "E: control: i64 / i32 / struct type arguments"

printf 'enum Color { RED; GREEN; }\nfn id<T>(v: T): i64 { return v + 1; }\nfn main(): i64 { return id<Color>(4); }\nsyscall(60, main());\n' > "$T/f.cyr"
build f
if [ "$rc" -eq 0 ]; then bad "F: an enum name as a type argument: BUILT (rc 0)"
elif ! grep -q "'Color' is an enum, not a type argument" "$T/f.err"; then
    bad "F: an enum name as a type argument: refused, but not as an enum: $(grep '^error' "$T/f.err" | head -1)"
else ok "F: an enum name as a type argument: refused as an enum"; fi

for w in u64 u8 u32 bool ptr; do
    printf 'fn id<T>(v: T): i64 { return v + 1; }\nfn main(): i64 { return id<%s>(4); }\nsyscall(60, main());\n' "$w" > "$T/g_$w.cyr"
    refused "g_$w" "$w" "G: '$w' as a type argument"
done

# ── 6.6.10 (bite 7): a generic that uses T as a struct has no scalar instance ──────────────────
stubref() {   # <name> <fn-named> <what> — refused, naming <fn-named>, as having no i64 instance
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif ! grep -q "generic '$2' has no i64 (or other scalar) instance" "$T/$1.err"; then
        bad "$3: refused, but not by name: $(grep '^error' "$T/$1.err" | head -1)"
    elif grep -q "no struct type in scope" "$T/$1.err"; then
        bad "$3: refused, but ALSO with the misleading 'no struct type in scope'"
    else ok "$3: refused, naming '$2'"; fi
}
GL='fn g<T>(p: T): i64 { var s = 0; var i = 0; while (i < 2) { s = s + p.y; i = i + 1; } return s + p.x; }'
GF='fn g<T>(p: T): i64 { return p.y * 2 + p.x; }'
PT='struct Pt { x; y; }'
MKP='var p: Pt; p.x = 2; p.y = 5;'
n=0
for call in 'g<i64>(5) + 7' 'g(5) + 7' 'g<i32>(5)'; do
    n=$((n + 1))
    printf '%s\n%s\nfn main(): i64 { return %s; }\nsyscall(60, main());\n' "$PT" "$GL" "$call" > "$T/h$n.cyr"
    stubref "h$n" g "H: $call"
done
for call in 'g<i64>(5)' 'g(5)'; do
    n=$((n + 1))
    printf '%s\n%s\nfn main(): i64 { return %s; }\nsyscall(60, main());\n' "$PT" "$GL" "$call" > "$T/h$n.cyr"
    stubref "h$n" g "H: return $call (tail position)"
done
for call in 'g<i64>(5) + 7' 'g(5) + 7'; do
    n=$((n + 1))
    printf '%s\n%s\nfn main(): i64 { return %s; }\nsyscall(60, main());\n' "$PT" "$GF" "$call" > "$T/h$n.cyr"
    stubref "h$n" g "H: $call, an inlinable body"
done

OE='fn outer<T>(p: T): i64 { var r = g<T>(p); return r + 2; }'
OI='fn outer<T>(p: T): i64 { var r = g(p); return r + 2; }'
printf '%s\n%s\n%s\nfn main(): i64 { return outer<i64>(5) + 7; }\nsyscall(60, main());\n' "$PT" "$GL" "$OE" > "$T/i1.cyr"
stubref i1 outer "I: outer<i64>(5), outer forwarding g<T>(p)"
printf '%s\n%s\n%s\nfn main(): i64 { return outer(5) + 7; }\nsyscall(60, main());\n' "$PT" "$GL" "$OI" > "$T/i2.cyr"
stubref i2 outer "I: outer(5), outer forwarding g(p) by inference"
printf '%s\nfn main(): i64 { return outer(5) + 7; }\n%s\n%s\nsyscall(60, main());\n' "$PT" "$OI" "$GL" > "$T/i3.cyr"
stubref i3 outer "I: the same, main -> outer -> g defined in REVERSE order"
printf '%s\nfn outer2<T>(p: T): i64 { return outer(p) + 1; }\n%s\n%s\nfn main(): i64 { return outer2(5); }\nsyscall(60, main());\n' "$PT" "$OI" "$GL" > "$T/i4.cyr"
stubref i4 outer2 "I: two levels of forwarding"

printf 'include "lib/fnptr.cyr"\n%s\n%s\nfn main(): i64 { %s var f = &g; return fncall1(f, &p) + 7; }\nsyscall(60, main());\n' "$PT" "$GL" "$MKP" > "$T/j.cyr"
stubref j g "J: &g"

build_refused_by() {   # <name> <grep> <what>
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif ! grep -q "$2" "$T/$1.err"; then bad "$3: refused, but not as expected: $(grep '^error' "$T/$1.err" | head -1)"
    else ok "$3: refused"; fi
}
# K (6.7.1, C3) — a struct beside a second type argument RUNS (refused 6.6.10 → 6.7.0).
printf '%s\nstruct Q { a; b; c; }\nfn g2<T, U>(p: T, q: U): i64 { var s = 0; var i = 0; while (i < 1) { s = s + p.y + q.c; i = i + 1; } return s; }\nfn main(): i64 { %s var q: Q; q.a = 1; q.b = 1; q.c = 9; return g2(p, q); }\nsyscall(60, main());\n' "$PT" "$MKP" > "$T/k1.cyr"
exits k1 14 "K: g2(p, q), two struct type args inferred"
printf '%s\nfn g2<T, U>(p: T, n: U): i64 { var s = 0; var i = 0; while (i < n) { s = s + p.y; i = i + 1; } return s; }\nfn main(): i64 { %s return g2(p, 2); }\nsyscall(60, main());\n' "$PT" "$MKP" > "$T/k2.cyr"
exits k2 10 "K: g2(p, 2), a struct beside a scalar"

# ...and on every path that emits its OWN call. Receiving the `Box<Pt>` result into a plain `Box`
# (the base, a different layout) is a type mismatch, refused ONCE as `mk1(p)`'s is.
mismatch_once() {   # <name> <what>
    build "$1"
    k=$(grep -c "cannot copy 'mk[123]' into a variable of a different struct" "$T/$1.err" || true)
    if [ "$rc" -eq 0 ]; then bad "$2: BUILT (rc 0)"
    elif [ "$k" -ne 1 ]; then bad "$2: refused $k times as a mismatch, want 1: $(grep '^error' "$T/$1.err" | head -1)"
    else ok "$2: refused once, as a type mismatch"; fi
}
BX='struct Box<T> { v: T; n; }
struct Q { a; b; c; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 8; return b; }
fn mk2<T, U>(x: T, n: U): Box<T> { var b: Box<T>; b.v = x; b.n = n; return b; }
fn mk3<T, U>(x: T, y: U): Box<T> { var b: Box<T>; b.v = x; b.n = 7; return b; }
fn bsp(b: Box<Pt>): i64 { return b.n + b.v.y; }'
n=0
for row in '7|var q: Q; q.c = 1; var r = mk3(p, q); return r.n;' '1|var r = mk2(p, 1); return r.n;' \
        '9|return bsp(mk2(p, 4));' '8|var r: Box<Pt>; r = mk2(p, 6); return r.n + r.v.x;' \
        '1|var r: Box<Pt> = mk2<Pt, i64>(p, 1); return r.n;' '8|var r: Box<Pt>; r = mk2<Pt, i64>(p, 6); return r.n + r.v.x;' \
        'X|var r: Box; r = mk2(p, 6); return r.n;' 'X|var r: Box; r = mk2<Pt, i64>(p, 6); return r.n;' \
        'X|var r: Box; r = mk1(p); return r.n;'; do
    n=$((n + 1))
    want=${row%%|*}
    body=${row#*|}
    printf '%s\n%s\nfn main(): i64 { %s %s }\nsyscall(60, main());\n' "$PT" "$BX" "$MKP" "$body" > "$T/ko$n.cyr"
    if [ "$want" = X ]; then mismatch_once "ko$n" "K: $body"
    else exits "ko$n" "$want" "K: $body"; fi
done

printf '%s\nstruct Box<T> { v: T; n; }\nfn mkb<T>(p: T): Box<T> { var b: Box<T>; b.n = p.x; return b; }\nfn main(): i64 { var r: Box<i64> = mkb(5); return r.n; }\nsyscall(60, main());\n' "$PT" > "$T/l.cyr"
stubref l mkb "L: var r: Box<i64> = mkb(5), a stub generic on the struct-receive path"

# O (review) — a `pp: *Pt` parameter is a POINTER: it binds T to i64, like a `var q: *Pt` local,
# not to the pointee (the parameter loop skips the `*`, so its slot is typed `Pt`). A struct-using
# generic is then refused by name; an arithmetic one runs the base.
printf '%s\n%s\nfn h(pp: *Pt): i64 { return g(pp); }\nfn main(): i64 { %s return h(&p); }\nsyscall(60, main());\n' "$PT" "$GL" "$MKP" > "$T/o1.cyr"
stubref o1 g "O: g(pp) for a \`pp: *Pt\` parameter binds i64"
printf '%s\nfn f<T>(v: T): i64 { return v + 1; }\nfn h(pp: *Pt): i64 { return f(pp) - pp; }\nfn main(): i64 { %s return h(&p); }\nsyscall(60, main());\n' "$PT" "$MKP" > "$T/o2.cyr"
exits o2 1 "O: f(pp) - pp for a \`pp: *Pt\` parameter runs the i64 base"

# P (review) — at top level a register-pair INSTANCE result as a struct argument has no frame to
# land in: refused by name like a plain fn's (the class was read from the 8 B base: SIGSEGV).
printf '%s\nstruct W1<T> { v: T; }\nfn mkw<T>(x: T): W1<T> { var w: W1<T>; w.v = x; return w; }\nfn w1s(w: W1<Pt>): i64 { return w.v.x + w.v.y * 10; }\nvar gp: Pt = Pt { 2, 5 };\nsyscall(60, w1s(mkw(gp)));\n' "$PT" > "$T/p1.cyr"
build_refused_by p1 "'mkw' returns a struct by value, and a struct result needs storage in a fn's frame" "P: w1s(mkw(gp)) at top level, a W1<Pt> pair instance"

# Q (6.6.11, L9) — A GLOBAL TYPED WITH A GENERIC STRUCT INSTANCE. A declaration-zone global
# (before the first top-level statement) is registered by PARSE_GVAR_REG, which took `W1<Pt>` as
# the 8 B BASE: `G.v.x` did not parse and `w1s(G)` read the wrong storage (204, want 52). Its
# initialiser is replayed by EMIT_GVAR_INITS, which never reached the rax:rdx refusal, so even a
# NON-generic `var G: Pt = mkp(2);` there built and SIGSEGV'd on `G.x`; after a statement the
# refusal resolved the callee with FINDFN (the 8 B base's class 0), so the generic form built too.
MKW='struct W1<T> { v: T; }
fn mkw<T>(x: T): W1<T> { var w: W1<T>; w.v = x; return w; }
fn w1s(w: W1<Pt>): i64 { return w.v.x + w.v.y * 10; }
var gp: Pt = Pt { 2, 5 };'
MKPP='fn mkp(a): Pt { var w: Pt; w.x = a; w.y = 5; return w; }'
PAIR="returns a struct by value, and a struct result needs storage in a fn's frame"
printf '%s\n%s\nvar G: W1<Pt> = mkw(gp);\nsyscall(60, w1s(G));\n' "$PT" "$MKW" > "$T/q1.cyr"
build_refused_by q1 "'mkw' $PAIR" "Q: var G: W1<Pt> = mkw(gp) before the first statement (was 204)"
printf '%s\n%s\nvar k = 0;\nk = 1;\nvar G: W1<Pt> = mkw(gp);\nsyscall(60, w1s(G));\n' "$PT" "$MKW" > "$T/q2.cyr"
build_refused_by q2 "'mkw' $PAIR" "Q: the same after a statement (was rc 139)"
printf '%s\n%s\nvar G: W1<Pt> = mkw<Pt>(gp);\nsyscall(60, w1s(G));\n' "$PT" "$MKW" > "$T/q3.cyr"
build_refused_by q3 "'mkw' $PAIR" "Q: the explicit mkw<Pt>(gp) before the first statement"
printf '%s\n%s\nvar G: Pt = mkp(2);\nsyscall(60, G.x + G.y * 10);\n' "$PT" "$MKPP" > "$T/q4.cyr"
build_refused_by q4 "'mkp' $PAIR" "Q: a NON-generic var G: Pt = mkp(2) before the first statement (was SIGSEGV)"
printf '%s\n%s\nvar gr: W1<Pt>;\nfn f(): i64 { gr.v.x = 2; return gr.v.x; }\nsyscall(60, f());\n' "$PT" "$MKW" > "$T/q5.cyr"
build_refused_by q5 "uninitialized variable not allowed" "Q: a bare var gr: W1<Pt>; is the uninitialised refusal"
grep -q "expected '=', got '.'" "$T/q5.err" && bad "Q: gr.v.x on a bare var gr: W1<Pt>; did not parse (the global was the 8 B base)"
printf 'include "lib/alloc.cyr"\n%s\n%s\nvar G: W1<Pt> = alloc(16);\nfn f(): i64 { G.v.x = 2; G.v.y = 5; return w1s(G); }\nvar r = f();\nsyscall(60, r + G.v.x);\n' "$PT" "$MKW" > "$T/q6.cyr"
exits q6 54 "Q: a W1<Pt> global holding an address: G.v.x written in a fn, read at top level, w1s(G)"
printf 'include "lib/alloc.cyr"\n%s\n%s\nvar k = 0;\nk = 1;\nvar G: W1<Pt> = alloc(16);\nG.v.x = 3; G.v.y = 4;\nsyscall(60, w1s(G) + G.v.y);\n' "$PT" "$MKW" > "$T/q7.cyr"
exits q7 47 "Q: control: the same after a statement (PARSE_VAR already instantiated)"
printf 'struct B1<T> { v: T; }\nfn mkb<T>(x: T): B1<T> { var b: B1<T>; b.v = x; return b; }\nvar B: B1<i32> = mkb<i32>(7);\nsyscall(60, B.v);\n' > "$T/q8.cyr"
exits q8 7 "Q: control: an 8 B instance global from its call (rax, no pair)"

printf 'fn cnt<T>(n: T, acc: T): T { if (n == 0) { return acc; } return cnt(n - 1, acc + 1); }\nfn main(): i64 { return cnt(20000001, 0) & 127; }\nsyscall(60, main());\n' > "$T/m1.cyr"
exits m1 1 "M: a 20,000,001-deep scalar generic tail recursion"
printf '%s\n%s\nfn main(): i64 { return 3; }\nsyscall(60, main());\n' "$PT" "$GL" > "$T/m2.cyr"
exits m2 3 "M: a stub generic nobody calls with a scalar"
printf 'include "lib/simd.cyr"\nfn tw<T>(v: T): i64 { return 5; }\nfn tl<T>(v: T): i64 { var s = 0; var i = 0; while (i < 2) { s = s + 1; i = i + 1; } return s + 3; }\nfn main(): i64 { var a: f64v2; return tw(a) + tl(a); }\nsyscall(60, main());\n' > "$T/m3.cyr"
build_refused_by m3 "4:42: a vector value cannot be passed to an integer parameter - 'a' is a vector, passed to parameter 'v' of 'tw'" "M: a vector local as an inferred argument (6.7.17's D24)"
# ...and the explicit `<i64>` spelling alike. Read as "struct 2093" the inference once minted an instance named from
# out-of-table memory: no refusal may name a struct.
sed 's/tw(a) + tl(a)/tw<i64>(a) + tl<i64>(a)/' "$T/m3.cyr" > "$T/m3x.cyr"
build_refused_by m3x "4:47: a vector value cannot be passed to an integer parameter - 'a' is a vector, passed to parameter 'v' of 'tw'" "M: the explicit tw<i64>(a) (6.7.17's D24)"
if grep -q 'struct [0-9]' "$T/m3.err" "$T/m3x.err"; then bad "M: a vector argument's refusal names a struct id"
else ok "M: a vector argument's refusal names no struct id"; fi
printf '%s\n%s\nfn tail(a): i64 { var p: Pt; p.x = a; p.y = 5; return g(p); }\nfn main(): i64 { %s var r = g(p); return r * 0 + tail(2); }\nsyscall(60, main());\n' "$PT" "$GL" "$MKP" > "$T/m4.cyr"
exits m4 12 "M: the struct call of the H shapes (var r = g(p); return g(p))"
printf '%s\n%s\nfn main(): i64 { %s return outer(p); }\n%s\nsyscall(60, main());\n' "$PT" "$OI" "$MKP" "$GL" > "$T/m5.cyr"
exits m5 14 "M: the struct call of the I shape, reverse order (outer(p) -> g(p))"

printf 'fn idv<T>(a: T): T { return a; }\nfn main(): i64 { var v: f64v2; var a = idv<f64v2>(v); return 42; }\nsyscall(60, main());\n' > "$T/n.cyr"
build n
nerr=$(grep -c "generic type-args must be a scalar" "$T/n.err" || true)
if [ "$rc" -eq 0 ]; then bad "N: var a = idv<f64v2>(v): BUILT (rc 0)"
elif [ "$nerr" -ne 1 ]; then bad "N: var a = idv<f64v2>(v): the refusal printed $nerr times, want 1"
else ok "N: var a = idv<f64v2>(v): refused once"; fi

# ── 6.7.11: a struct carrier's T field read as a struct ────────────────────────────────────────
cp docs/development/issues/repros/2026-10-10-generic-base-reads-carrier-field-as-struct.cyr "$T/cf1.cyr" 2> /dev/null \
    || { bad "CF1: the filed repro is missing"; : > "$T/cf1.cyr"; }
exits cf1 44 "CF1: the filed repro, verbatim (gy(b) * 10 + gy<Pt>(b))"
CFH='struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn gy<T>(b: Box<T>): i64 { return b.v.y; }'
printf '%s\nfn go(): i64 { var bi: Box<i32>; bi.v = 3; bi.n = 8; return gy(bi); }\nsyscall(60, go());\n' "$CFH" > "$T/cf2.cyr"
stubref cf2 gy "CF2: gy(bi), bi: Box<i32>"
printf '%s\nfn go(): i64 { var bi: Box<i32>; bi.v = 3; bi.n = 8; return gy<i32>(bi); }\nsyscall(60, go());\n' "$CFH" > "$T/cf3.cyr"
stubref cf3 gy "CF3: gy<i32>(bi)"
printf '%s\nfn go(): i64 { var bf: Box<f64>; bf.v = 1.5; bf.n = 8; return gy(bf); }\nsyscall(60, go());\n' "$CFH" > "$T/cf4.cyr"
stubref cf4 gy "CF4: gy(bf), bf: Box<f64>"
printf '%s\nsyscall(60, 5);\n' "$CFH" > "$T/cf5.cyr"
exits cf5 5 "CF5: the definition alone, never called"
printf 'struct Pt { x; y; }\nstruct Box<T> { v: T; n; }\nstruct Out<T> { inner: Box<T>; k; }\nfn gd<T>(o: Out<T>): i64 { var t: T = o.inner.v; return t.y; }\nfn go(): i64 { var o: Out<Pt>; o.inner.v.x = 1; o.inner.v.y = 6; o.k = 2; return gd(o); }\nsyscall(60, go());\n' > "$T/cf6.cyr"
exits cf6 6 "CF6: one hop down (o.inner.v), through the documented T-typed local"

# CF7-CF8 (6.7.14): more than 64 carriers / T-typed names in one generic. `cfgen <name> <n> <decl>`:
# `gy<T>(b: <param>)` with <n> locals `var cN<decl>`, then `var z<decl> = b;`; the body's last line is $CFR.
cfgen() {
    { printf 'include "lib/syscalls.cyr"\nstruct Pt { x; y; }\nstruct Box<T> { v: T; n; }\nfn gy<T>(b: %s): i64 {\n' "$CFP"
      k=1; while [ "$k" -le "$2" ]; do printf '    var c%d%s;\n' "$k" "$3"; k=$((k + 1)); done
      printf '    var z%s = b;\n    %s\n}\n%s\nsyscall(60, main());\n' "$CFZ" "$CFR" "$CFM"; } > "$T/$1.cyr"
}
CFP='Box<T>'; CFZ=': Box<T>'; CFR='return z.v.y;'
CFM='fn main(): i64 { var b: Box<Pt>; b.v.x = 3; b.v.y = 44; b.n = 1; return gy(b); }'
cfgen cf7 63 ': Box<T>'
exits cf7 44 "CF7: the filed repro — a parameter, 63 \`var cN: Box<T>;\` carriers, then \`z.v.y\` (the 65th was dropped)"
cfgen cf7b 130 ': Box<T>'
exits cf7b 44 "CF7b: 130 carriers (the table grows twice)"
CFP='T'; CFZ=': T'; CFR='return z.y;'
CFM='fn main(): i64 { var p: Pt; p.x = 3; p.y = 44; return gy(p); }'
cfgen cf8 65 ': T = b'
exits cf8 44 "CF8: a parameter, 65 \`var cN: T = b;\` T-typed locals, then \`z.y\`"
cfgen cf8b 130 ': T = b'
exits cf8b 44 "CF8b: 130 T-typed locals (the table grows twice)"

# ── 6.7.14: a generic forwarding its T inside a struct carrier into a stub generic ─────────────────
cat > "$T/fc0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 8; return b; }
fn gx<T>(b: Box<T>): i64 { return b.n + b.v.y; }
fn outer<T>(x: T): i64 { return gx(mk1(x)); }
fn go(): i64 {
    var p: Pt; p.x = 3; p.y = 4;
    return outer(p);
}
syscall(60, go());
EOF
exits fc0 12 "FC0: the filed repro, verbatim (outer(p) -> gx(mk1(x)), 8 + 4)"
FCH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn mk1<T>(x: T): Box<T> { var b: Box<T>; b.v = x; b.n = 8; return b; }
fn gx<T>(b: Box<T>): i64 { return b.n + b.v.y; }'
FCP='var p: Pt; p.x = 3; p.y = 4;'
fcmk() {   # <name> <decls> <go body>
    printf '%s\n%s\nfn go(): i64 { %s }\nsyscall(60, go());\n' "$FCH" "$2" "$3" > "$T/$1.cyr"
}
FCL='fn outer<T>(x: T): i64 { var b: Box<T> = mk1(x); return gx(b); }'
fcmk fc1 "$FCL" "$FCP return outer(p);"
exits fc1 12 "FC1: the carrier spelled as a local, \`var b: Box<T> = mk1(x); return gx(b);\`"
fcmk fc2 'fn outer<T>(x: T): i64 { return gx(mk1(x)); }' "$FCP return outer<Pt>(p);"
exits fc2 12 "FC2: outer<Pt>(p), explicit"
fcmk fc3 'fn outer<T>(x: T): i64 { return gx(mk1(x)); }' 'return outer(5);'
stubref fc3 outer "FC3: outer(5) — the forwarder is a stub, refused naming it"
fcmk fc3b "$FCL" 'return outer(5);'
stubref fc3b outer "FC3b: the local form, outer(5)"
fcmk fc4 'fn gn<T>(b: Box<T>): i64 { return b.n + 1; }
fn outer<T>(x: T): i64 { return gn(mk1(x)); }' "$FCP return outer(p) * 10 + outer(5);"
exits fc4 99 "FC4: control — a forwarder into a NON-stub carrier generic keeps its i64 base (outer(5) runs)"
fcmk fc5 'struct P { a; }
impl P { fn pick<T>(self, b: Box<T>): i64 { return self.a + b.v.y; } }
fn om<T>(q: P, x: T): i64 { var b: Box<T> = mk1(x); return q.pick(b); }
fn om2<T>(q: P, x: T): i64 { return q.pick(mk1(x)); }' "$FCP var q: P = P { 10 }; return om(q, p) + om2(q, p);"
exits fc5 28 "FC5: the method spelling, q.pick(b) / q.pick(mk1(x)) into a stub generic method"
fcmk fc6 'fn wrap<T>(b: Box<T>): Box<T> { var c: Box<T> = b; c.n = 9; return c; }
fn o1<T>(x: T): i64 { return gx(mk1<T>(x)); }
fn o2<T>(x: T): i64 { var b: Box<T> = mk1(x); return gx(wrap(b)); }
fn o3<T>(x: T): i64 { return o1(x) + 100; }' "$FCP return o1(p) + o2(p) + o3(p);"
exits fc6 137 "FC6: gx(mk1<T>(x)) 12 + gx(wrap(b)) 13 + a two-level o3 -> o1 112"
fcmk fc7 'fn outer<T>(x: T): i64 { return gx(mk1(x)); }' 'return 7;'
exits fc7 7 "FC7: the definition alone, never called (it was refused there)"

# ── 6.7.15: the forwarder's T-typed VALUE itself, whole in the stub's carrier position ──────────────
cat > "$T/fc8.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn gx<T>(b: Box<T>): i64 { return b.n + b.v.y; }
fn outer<T>(x: T): i64 { return gx(x); }
fn go(): i64 { var b: Box<Pt>; b.v.x = 3; b.v.y = 4; b.n = 8; return outer(b); }
syscall(60, go());
EOF
exits fc8 12 "FC8: the filed repro, verbatim (outer(b), b: Box<Pt> -> gx(x): 8 + 4; refused at outer's definition before)"
FCB='var b: Box<Pt>; b.v.x = 3; b.v.y = 4; b.n = 8;'
fcmk fc9 'fn outer<T>(x: T): i64 { return gx(x); }' 'return outer(5);'
stubref fc9 outer "FC9: outer(5) — the forwarder is a stub, refused naming it"
fcmk fc10 'fn gn<T>(b: Box<T>): i64 { return b.n + 1; }
fn outer<T>(x: T): i64 { return gn(x); }' "$FCB return outer(b);"
exits fc10 9 "FC10: control — a forwarder into a NON-stub carrier generic, given a carrier, unchanged (8 + 1)"
fcmk fc11 'struct P { a; }
impl P { fn pick<T>(self, b: Box<T>): i64 { return self.a + b.v.y; } }
fn op<T>(p: *T): i64 { return gx(p); }
fn om<T>(q: P, x: T): i64 { return q.pick(x); }
fn o2<T, U>(k: U, x: T): i64 { return gx(x) + k; }
fn ol<T>(x: T): i64 { var y: T = x; return gx(y) + 100; }
fn oo<T>(x: T): i64 { var q: P = P { 10 }; return op(&x) + om(q, x); }' "$FCB return op(&b) + o2(20, b) + ol(b) + oo(b) - 100;"
exits fc11 82 "FC11: a *T name (12), the method spelling (14), beside a second type parameter (32), a T-typed local (112), two levels (26)"
fcmk fc12 'trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.y; } }
fn gxb<T: Show>(b: Box<T>): i64 { return b.n + b.v.show(); }
fn outer<T>(x: T): i64 { return gxb(x); }' "$FCB return outer(b);"
exits fc12 12 "FC12: into a BOUNDED carrier generic (its i64 base bad for its bound): outer(b) 12 (refused at outer's definition before)"
fcmk fc12b 'trait Show { fn show(self): i64; }
impl Show for Pt { fn show(self): i64 { return self.y; } }
fn gxb<T: Show>(b: Box<T>): i64 { return b.n + b.v.show(); }
fn outer<T>(x: T): i64 { return gxb(x); }' 'return outer(5);'
build fc12b
if [ "$rc" -eq 0 ]; then bad "FC12b: outer(5) into the bounded carrier generic: BUILT (rc 0)"
elif ! grep -q "generic 'outer' has no i64 instance: it forwards its type parameter to 'gxb'" "$T/fc12b.err"; then
    bad "FC12b: outer(5): refused, but not naming outer: $(grep '^error' "$T/fc12b.err" | head -1)"
else ok "FC12b: outer(5) into the bounded carrier generic: refused naming 'outer' at the call"; fi

# ── 6.7.14: a type argument that is no name ────────────────────────────────────────────────────
# `errs <name> <n> <what> <line>...`: refused with exactly <n> `^error` lines, each <line> among them (grep -F).
errs() {
    nm=$1; want=$2; what=$3; shift 3
    build "$nm"
    k=$(grep -c '^error' "$T/$nm.err" || true)
    if [ "$rc" -eq 0 ]; then bad "$what: BUILT (rc 0)"; return; fi
    if [ "$rc" -ne 1 ]; then bad "$what: the compiler died (rc $rc)"; return; fi
    if [ "$k" -ne "$want" ]; then bad "$what: $k error lines (want $want): $(grep '^error' "$T/$nm.err" | head -3 | tr '\n' ' ')"; return; fi
    for l in "$@"; do
        if ! grep -qF -- "$l" "$T/$nm.err"; then bad "$what: no line '$l': $(grep '^error' "$T/$nm.err" | head -3 | tr '\n' ' ')"; return; fi
    done
    ok "$what: refused, $k error line(s) as wanted"
}
NM="a type argument is a type name, got"
U1="u128 cannot be a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)"
cat > "$T/nn0.cyr" <<'EOF'
struct Box<T> { v: T; }
fn id<T>(x: T): T { return x; }
fn main(): i64 {
    var a: Box<1 + 2>;
    var b: Box<u128>;
    return id<1 + 2>(3);
}
syscall(60, main());
EOF
errs nn0 3 "NN0: the filed repro verbatim — one error per argument, at its token, no cascade (was 'truct' / 'struct' x3 + 2)" \
    "error:<source>:4:16: $NM number 1" "error:<source>:5:16: $U1" "error:<source>:6:15: $NM number 1"
NNH='struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Two<A, B> { a: A; b: B; }
fn id<T>(x: T): T { return x; }'
nn() { printf '%s\n%s\nsyscall(60, 7);\n' "$NNH" "$2" > "$T/$1.cyr"; }
nn nn1 'fn f(): i64 { var a: Box<"s">; return 0; }'
errs nn1 1 "NN1: Box<\"s\"> (its string offset read as a name: a garbage name, or the compiler died, rc 139)" "$NM string"
nn nn2 'fn f(x: Box<1>): i64 { return 0; }'
errs nn2 1 "NN2: a parameter's Box<1>, once (twice: pass 1 and pass 2)" "error:<source>:5:13: $NM number 1"
nn nn3 'fn g<T>(x: T): *Box<1> { return 0; }
fn h(): i64 { var a = g(1); var b = g<i32>(2); return 0; }'
errs nn3 1 "NN3: a generic's *Box<1> return with two instances, once (three times)" "$NM number 1"
nn nn4 'fn f(): i64 { var a: Two<1 + 2, 3>; var b: Two<i32, 1>; return 0; }'
errs nn4 3 "NN4: Two<1 + 2, 3> and Two<i32, 1> — each argument once" \
    "error:<source>:5:26: $NM number 1" "error:<source>:5:33: $NM number 3" "error:<source>:5:53: $NM number 1"
nn nn5 'fn f(): i64 { var a: Box<1 + (2 > 1)>; var b: Box<Box<1>>; var c: Two<Box<1>, i32>; return sizeof(Two<Box<1>, i32>); }'
errs nn5 4 "NN5: a comparison inside parentheses, a nested Box<Box<1>> (its >>), Two<Box<1>, i32>, sizeof(..) — no cascade" \
    "error:<source>:5:26: $NM number 1"
nn nn6 'fn f(): i64 { var p: Pt; return id<1 + 2>(3) + id<i32>(3) + id<*Pt>(p) + id<>(4); }'
errs nn6 3 "NN6: id<1 + 2>(3), id<*Pt>(p), id<>(4) in one expression" "$NM number 1" "$NM '*'" "$NM '>'"
nn nn7 'fn f(): i64 { var a: Box<true>; var b: Box<fn>; var c: Box<-1>; return 0; }'
errs nn7 3 "NN7: Box<true>, Box<fn>, Box<-1>" "$NM true" "$NM fn" "$NM '-'"
nn nn8 'fn f(): i64 { return id<u128>(3); }'
errs nn8 1 "NN8: id<u128>(3), by its text, once (twice)" "$U1"
printf '%s\nfn main(): i64 { var a: Box<i64>; a.n = 3; var b: Two<Pt, i32>; b.b = 4; return a.n + b.b + id<i32>(3) + sizeof(Box<i16>) - 20; }\nsyscall(60, main());\n' "$NNH" > "$T/nnk.cyr"
exits nnk 0 "NN control: Box<i64>, Two<Pt, i32>, id<i32>(3), sizeof(Box<i16>) (10) unchanged"

# ── 6.7.14: `Name<..>` as a type argument, Name no type (the user's D2 (a), 2026-10-16) ──────────
UK="unknown type 'Nonexist' as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)"
TPA="a type parameter takes no type arguments: 'T'"
cp docs/development/issues/repros/2026-10-10-unknown-generic-name-accepted-as-type-argument.cyr "$T/ug0.cyr" 2> /dev/null \
    || { bad "UG0: the filed repro is missing"; : > "$T/ug0.cyr"; }
errs ug0 2 "UG0: the filed repro verbatim — both lines refused by name, once each, at the name (it ran the i64 base: exit 11)" \
    "error:<source>:6:16: $UK" "error:<source>:8:14: $UK"
UGH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Two<A, B> { a: A; b: B; }'
ug() { printf '%s\n%s\nsyscall(60, 7);\n' "$UGH" "$2" > "$T/$1.cyr"; }
ug ug1 'fn f(): i64 { var c: Box<Box<Nonexist<u8>>>; c.n = 3; return c.n; }'
errs ug1 1 "UG1: nested, Box<Box<Nonexist<u8>>> (its >>> closes three lists)" "error:<source>:5:30: $UK"
ug ug2 'fn h<T>(x): i64 { return sizeof(T); }
fn g<T>(x): i64 { return h<T<u8>>(0); }
fn f(): i64 { return g<Pt>(0) + g<i32>(0) + g(1); }'
errs ug2 1 "UG2: h<T<u8>>(0) inside a generic, with three instances — once (g\$Pt reached h's base)" "error:<source>:6:28: $TPA"
ug ug3 'struct W<T> { b: Box<T<u8>>; k; }
fn g<T>(x): i64 { var q: Box<T<i32>>; return 0; }
fn f(): i64 { var w: W<Pt>; return g<Pt>(0) + sizeof(W<Pt>); }'
errs ug3 2 "UG3: a type parameter given arguments in a generic struct's field and a generic's local — once each" \
    "error:<source>:5:22: $TPA" "error:<source>:6:30: $TPA"
ug ug4 'fn f(): i64 { var t: Two<Nonexist<u8>, i32>; var u: Two<i32, Nonexist<Box<i64>>>; return sizeof(Box<Nonexist<u8>>); }'
errs ug4 3 "UG4: either argument of Two<..>, a nested list inside the skipped one, sizeof(..)" \
    "error:<source>:5:26: $UK" "error:<source>:5:62: $UK" "error:<source>:5:101: $UK"
ug ug5 'struct H { b: Box<Nonexist<u8>>; n; }'
errs ug5 1 "UG5: a struct field's Box<Nonexist<u8>>" "error:<source>:5:19: $UK"
ug ug6 'fn f(): i64 { return 0; }
var GB: Box<Nonexist<u8>> = 0;'
errs ug6 1 "UG6: a global's Box<Nonexist<u8>>" "error:<source>:6:13: $UK"
ug ug7 'fn g<T>(x): i64 { return sizeof(T); }
fn f(): i64 { var a = g<Nonexist<u8>>(0); return a + g<Nonexist<i64>>(1); }'
errs ug7 2 "UG7: two explicit calls in two statements — once each, no instance minted, no cascade" \
    "error:<source>:6:25: $UK" "error:<source>:6:56: $UK"
ug ug8 'fn g<T>(x): i64 { var c: Box<Nonexist<T>>; return sizeof(T); }
fn f(): i64 { return g<Pt>(0) + g<i32>(0) + g(1); }'
errs ug8 1 "UG8: a generic body's Box<Nonexist<T>> with three instances — once (the base and each instance re-read it)" "error:<source>:5:30: $UK"
cat > "$T/ugk.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/vec.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn g<T>(x): i64 { return sizeof(T); }
fn h<T>(x): i64 { return g<Box<T>>(0); }
fn main(): i64 {
    var b: Box<Box<Pt>>;
    b.v.v.y = 2;
    return g<Vec<i64>>(0) + g<Later<i32>>(0) * 10 + h<Pt>(0) * 100 + b.v.v.y * 1000 + sizeof(Box<Box<Pt>>) * 10000;
}
struct Later<T> { a: T; b: T; }
syscall(60, (main() - 322168) / 100000);
EOF
exits ugk 0 "UG control: g<Vec<i64>>(0) 8, g<Later<i32>> (declared below) 16, h<Pt> forwarding g<Box<T>> 32, Box<Box<Pt>> 32 B, unchanged"

# ── 6.7.14: a signature's generic struct reads its type arguments at the definition (the user's D6 (a)) ─────
TA="as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)"
cat > "$T/sg0.cyr" <<'EOF'
struct Mp<K, V> { k: K; v: V; }
fn gm(m: Mp<K, V>, b) { return b; }
syscall(60, 0);
EOF
errs sg0 1 "SG0: the filed repro verbatim — refused once, naming 'K' (it compiled, rc 0)" "error:<source>:2:13: unknown type 'K' $TA"
SGH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Mp<K, V> { k: K; v: V; }'
sg() { printf '%s\n%s\nsyscall(60, 0);\n' "$SGH" "$2" > "$T/$1.cyr"; }
sg sg1 'fn gm(m: Mp<Nonexist, i64>, b) { return b; }'
errs sg1 1 "SG1: a parameter's Mp<Nonexist, i64>" "error:<source>:5:13: unknown type 'Nonexist' $TA"
sg sg2 'fn gm(m: *Mp<K, V>, b) { return b; }'
errs sg2 1 "SG2: a parameter's *Mp<K, V>" "error:<source>:5:14: unknown type 'K' $TA"
sg sg3 'fn gm(b): Mp<K, V> { var m: Mp<i64, i64>; return m; }'
errs sg3 1 "SG3: a return's : Mp<K, V>" "error:<source>:5:14: unknown type 'K' $TA"
sg sg4 'fn gm(m: Box<Zork>): i64 { return m.n; }
fn f(): i64 { var b: Box<i64>; b.n = 3; return gm(b); }'
errs sg4 1 "SG4: m: Box<Zork>, called with a Box<i64> (it took it)" "error:<source>:5:14: unknown type 'Zork' $TA"
sg sg5 'fn ga(m: Box<Box<Zork>>): i64 { return 0; }
fn gb(m: Mp<Box<Zork>, i64>): i64 { return 0; }
impl Pt { fn mm(self, m: Box<Zork>): i64 { return 0; } }'
errs sg5 3 "SG5: nested Box<Box<Zork>>, Mp<Box<Zork>, i64>, a method's Box<Zork> — once each" \
    "error:<source>:5:18: unknown type 'Zork' $TA" "error:<source>:6:17: unknown type 'Zork' $TA" "error:<source>:7:30: unknown type 'Zork' $TA"
sg sg6 'fn gm<T>(m: *Box<T>, n: *Mp<T, Zork>): i64 { return sizeof(T); }
fn f(): i64 { return gm<Pt>(0, 0) + gm<i32>(0, 0) + gm(0, 0); }'
errs sg6 1 "SG6: a generic's own signature, Zork not its type parameter, three instances — once" "error:<source>:5:32: unknown type 'Zork' $TA"
sg sg7 'fn f(): i64 { return gm(0); }
fn gm(m: *Box<Zork>): i64 { return 0; }'
errs sg7 1 "SG7: a fn called above its definition (pass 1 read the signature first)" "error:<source>:6:15: unknown type 'Zork' $TA"
cat > "$T/sgk.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Mp<K, V> { k: K; v: V; }
fn gm<K, V>(m: Mp<K, V>, b): i64 { return m.v + b + sizeof(K); }
fn gk(m: Box<Later>): i64 { return m.v.a + m.n; }
fn gr(a): Box<Later> { var r: Box<Later>; r.v.a = a; r.n = 1; return r; }
fn gp(m: *Box<Later>): i64 { return m.n; }
fn main(): i64 {
    var m: Mp<Pt, i64>;
    m.v = 3;
    var b: Box<Later>;
    b.v.a = 5; b.n = 7;
    var r = gr(9);
    return gm(m, 2) + gk(b) + gp(&b) + r.v.a;
}
struct Later { a; }
syscall(60, main());
EOF
exits sgk 49 "SG control: a generic's own fn gm<K, V>(m: Mp<K, V>, b) (21), Box<Later> / *Box<Later> parameters and a : Box<Later> return with Later declared below the fns (12 + 7 + 9)"

# ── 6.7.15: `Name<..>` on a non-generic struct or a scalar (the user's D6 (a), 2026-10-18) ──────────
NGS="'Pt' is not a generic struct: it takes no type arguments"
NGI="takes no type arguments"
cat > "$T/ng0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn g<T>(x): i64 { return sizeof(T); }
fn main(): i64 {
    var c: Pt<i64>;
    c.x = 3;
    var b: Box<Pt<nosuch>>;
    b.n = 4;
    return c.x + b.n + g<Pt<i32>>(0) + g<i64<u8>>(0);
}
syscall(60, main());
EOF
errs ng0 4 "NG0: the filed repro verbatim — each shape refused once, at the name (it compiled: exit 31)" \
    "error:<source>:6:12: $NGS" "error:<source>:8:16: $NGS" "error:<source>:10:26: $NGS" "error:<source>:10:42: 'i64' $NGI"
NGH='include "lib/syscalls.cyr"
include "lib/vec.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn g<T>(x): i64 { return sizeof(T); }'
ng() { printf '%s\n%s\nsyscall(60, 7);\n' "$NGH" "$2" > "$T/$1.cyr"; }
ng ng1 'fn f(): i64 { var w: Vec<Pt<nosuch>> = 0; return 0; }
struct H { items: Vec<Pt<i64>>; k; }'
errs ng1 2 "NG1: a Vec element, a local's and a field's (Vec<Pt<nosuch>>, Vec<Pt<i64>>)" \
    "error:<source>:6:26: $NGS" "error:<source>:7:23: $NGS"
ng ng2 'fn f(p: Pt<i64>): i64 { return 7; }
fn h(): Pt<i64> { var p: Pt; return p; }
fn k(p: *Pt<i64>, q: i32<u8>): *Pt<i64> { return p; }'
errs ng2 5 "NG2: a parameter, a return, a pointer parameter, a scalar parameter, a pointer return — at the definition, called or not" \
    "error:<source>:6:9: $NGS" "error:<source>:7:9: $NGS" "error:<source>:8:10: $NGS" "error:<source>:8:22: 'i32' $NGI" "error:<source>:8:33: $NGS"
ng ng3 'fn f(): i64 { var x: i64<u8> = 5; var y: f64<i32> = 1.5; var p: *Pt<i64> = 0; var q: Pt<i64> = Pt { 1, 2 }; return x; }'
errs ng3 4 "NG3: local annotations — a scalar, f64, a pointer, a struct with its initialiser" \
    "error:<source>:6:22: 'i64' $NGI" "error:<source>:6:42: 'f64' $NGI" "error:<source>:6:66: $NGS" "error:<source>:6:86: $NGS"
ng ng4 'fn f(): i64 { var p = Pt<i64> { 1, 2 }; var b: Box<i32<u8>>; return sizeof(Pt<i64>) + g<f64<u8>>(0) + p.y; }'
errs ng4 4 "NG4: a struct literal head, a scalar inside Box<..>, sizeof(..), an explicit f64<u8>" \
    "error:<source>:6:23: $NGS" "error:<source>:6:52: 'i32' $NGI" "error:<source>:6:76: $NGS" "error:<source>:6:89: 'f64' $NGI"
ng ng5 'var G: Pt<i64> = Pt { 1, 2 };
var X: i64<u8> = 3;'
errs ng5 2 "NG5: globals — a struct with its initialiser, a scalar" "error:<source>:6:8: $NGS" "error:<source>:7:8: 'i64' $NGI"
ng ng6 'fn h<T>(x: T): i64 { var c: Pt<T>; c.x = 1; return c.x + sizeof(T); }
fn f(): i64 { var b: Box<Pt>; return h(1) + h(b) + h<i32>(2); }'
errs ng6 1 "NG6: a generic body's Pt<T> with three instances — once" "error:<source>:6:29: $NGS"
ng ng7 'fn f(): i64 { var r: Box<Result<i64>>; return 0; }'
errs ng7 1 "NG7: Box<Result<..>> keeps its own refusal, alone" "generic type-args must be a scalar (i8/i16/i32/i64/f32/f64) or a struct"
# NG8: in source order — a fn's `*Pt<..>` return is refused where pass 2 reads the definition, not by pass 1's scan
# (which ran ahead of every earlier fn's errors).
ng ng8 'fn a(): i64 { var q: i64 = 1 2; return q; }
fn k(): *Pt<i64> { return 0; }
fn m(p: i64): *Pt<i64> { return 0; }'
errs ng8 3 "NG8: a pointer return's refusal in source order" "error:<source>:7:10: $NGS" "error:<source>:8:16: $NGS"
if [ "$(grep '^error' "$T/ng8.err" | head -1 | cut -d: -f2-3)" != "<source>:6" ]; then
    bad "NG8: the first error is not line 6's (pass 1 reported ahead): $(grep '^error' "$T/ng8.err" | head -1)"
else ok "NG8: line 6's error first (pass 2 reports the pointer returns)"; fi
printf '%s\nfn main(): i64 { var b: Box<Pt>; b.n = 1; var c: Box<Box<Pt>>; c.n = 2; var w: Vec<i64> = 0; var v: Vec<Box<Pt>> = 0; var u: Vec<Vec<i64>> = 0; var p: Pt; p.y = 3; return b.n + c.n + p.y + g<Pt>(0) + g<Box<Pt>>(0) + g<Vec<i64>>(0) - 54; }\nsyscall(60, main());\n' "$NGH" > "$T/ngk.cyr"
exits ngk 0 "NG control: Box<Pt>, Box<Box<Pt>>, Vec<i64>, Vec<Box<Pt>>, Vec<Vec<i64>>, g<Pt> 16, g<Box<Pt>> 24, g<Vec<i64>> 8, unchanged"

# ── 6.7.15: a multi-value element, a trait member's signature and a `*fn(..)` parameter (the user's D7 (a)) ───────
cat > "$T/sr0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Box<T> { v: T; n; }
fn mv(): (Box<Zork>, i64) { return (0, 1); }
trait Sh { fn a(self, b: Box<nosuch>): i64; }
fn ap(cb: *fn(Box<Zork>): i64): i64 { return 0; }
fn main(): i64 { var a, c = mv(); return c + ap(0); }
syscall(60, main());
EOF
errs sr0 3 "SR0: the filed repro verbatim — each position refused once, at its argument (it compiled: exit 1)" \
    "error:<source>:3:15: unknown type 'Zork' $TA" "error:<source>:4:30: unknown type 'nosuch' $TA" "error:<source>:5:19: unknown type 'Zork' $TA"
SRH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct P { k; }'
sr() { printf '%s\n%s\nsyscall(60, 7);\n' "$SRH" "$2" > "$T/$1.cyr"; }
sr sr1 'fn mv<T>(x: T): (Box<Zork>, T) { return (0, x); }
fn f(): i64 { var a, c = mv(1); var d, e = mv<i32>(2); return c + e; }'
errs sr1 1 "SR1: a multi-value element in a generic with two instances — once" "error:<source>:5:22: unknown type 'Zork' $TA"
sr sr2 'trait Sh { fn a(self, q: *Box<Box<Zork>>): i64; fn b(self): (Box<Zork2>, i64); }'
errs sr2 2 "SR2: a member's *Box<Box<Zork>> parameter and (Box<Zork2>, i64) return" \
    "error:<source>:5:35: unknown type 'Zork' $TA" "error:<source>:5:66: unknown type 'Zork2' $TA"
sr sr2b 'trait Sh { fn a(self, b: Box<nosuch>, c: Nope): i64; }'
errs sr2b 1 "SR2b: a member's walk ends at its first refusal (one report per member)" "error:<source>:5:30: unknown type 'nosuch' $TA"
sr sr3 'fn gp<U>(cb: *fn(Box<Zork>, U): i64, u: U): i64 { return 2; }
fn f(): i64 { var p: Pt; return gp(0, 1) + gp<i32>(0, 2) + gp(0, p); }'
errs sr3 1 "SR3: *fn(Box<Zork>, U) in a generic with three instances — once" "error:<source>:5:22: unknown type 'Zork' $TA"
sr sr4 'fn ap(p: **Box<Zork>): i64 { return 0; }
fn aq(cb: *fn(i64): Box<Zork2>): i64 { return 0; }'
errs sr4 2 "SR4: **Box<Zork> (refused before) and a *fn(..)'s Box<Zork2> return — once each" \
    "error:<source>:5:16: unknown type 'Zork' $TA" "error:<source>:6:25: unknown type 'Zork2' $TA"
cat > "$T/srk.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct P { k; }
fn mv(): (Box<Pt>, i64) { return (0, 1); }
fn ml(): (Box<Later>, i64) { return (0, 2); }
trait Sh { fn a(self, b: Box<i64>): i64; fn g<U>(self, b: Box<U>): U; fn g2<U>(self, c: *fn(Box<U>): i64): i64; fn h(self, l: *Box<Later>): (Box<Later>, i64); }
impl Sh for P { fn a(self, b: Box<i64>): i64 { return 3; } fn g<U>(self, b: Box<U>): U { return 0; } fn g2<U>(self, c: *fn(Box<U>): i64): i64 { return 0; } fn h(self, l: *Box<Later>): (Box<Later>, i64) { return (0, 4); } }
fn ap(cb: *fn(Box<Pt>): i64, cl: *fn(Box<Later>): i64): i64 { return 5; }
fn gp<U>(cb: *fn(Box<U>): i64, u: U): i64 { return 6; }
fn main(): i64 {
    var a, c = mv();
    var d, e = ml();
    var p = P { 1 };
    var b: Box<i64>;
    var f, g = p.h(0);
    return c + e + p.a(b) + g + ap(0, 0) + gp(0, 1) + gp<i32>(0, 2) - 27;
}
struct Later { z; }
syscall(60, main());
EOF
exits srk 0 "SR control: (Box<Pt>, i64), a member's Box<i64> / own Box<U> / *fn(Box<U>), *fn(Box<Pt>), a generic's own *fn(Box<U>), Box<Later> (declared below) in each position, unchanged"

# ── 6.7.16: a `**Box<Zork>` parameter's refusal leaves the next parameter's error standing ────────────────────────────
cat > "$T/pl0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Box<T> { v: T; n; }
fn ap(p: **Box<Zork>, q: Nope): i64 { return 0; }
syscall(60, 4);
EOF
errs pl0 2 "PL0: the filed repro verbatim — the type argument and the next parameter, each once (q: Nope was swallowed)" \
    "error:<source>:3:16: unknown type 'Zork' $TA" "error:<source>:3:26: unknown type 'Nope' for parameter 'q'"
PLH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }'
pl() { printf '%s\n%s\nsyscall(60, 4);\n' "$PLH" "$2" > "$T/$1.cyr"; }
pl pl1 'fn gp<T>(p: **Box<Zork>, q: Nope, t: T): i64 { return 0; }
fn f(): i64 { return gp(0, 0, 1) + gp<i32>(0, 0, 2); }'
errs pl1 2 "PL1: a generic's **Box<Zork> (its pin read under the binding) with two instances — each once" \
    "error:<source>:4:19: unknown type 'Zork' $TA" "error:<source>:4:29: unknown type 'Nope' for parameter 'q'"
pl pl2 'fn ap(p: ***Box<Zork>, q: Nope): i64 { return 0; }'
errs pl2 2 "PL2: ***Box<Zork> — each once" "error:<source>:4:17: unknown type 'Zork' $TA" "error:<source>:4:27: unknown type 'Nope' for parameter 'q'"
pl pl3 'fn ap(p: **Box<Zork>, q: **Box<Zork2>, r: Nope): i64 { return 0; }'
errs pl3 3 "PL3: two **Box<..> refusals and the parameter after them — each once" \
    "error:<source>:4:16: unknown type 'Zork' $TA" "error:<source>:4:32: unknown type 'Zork2' $TA" "error:<source>:4:43: unknown type 'Nope' for parameter 'r'"
printf '%s\nfn ap(p: **Box<Pt>, q: i64): i64 { return q; }\nsyscall(60, ap(0, 4));\n' "$PLH" > "$T/plk.cyr"
exits plk 4 "PL control: fn ap(p: **Box<Pt>, q: i64) with ap(0, 4), unchanged"

# ── 6.7.16: `Name<..>` on a non-generic struct or a scalar in the positions D6 did not reach (the user's D7) ──────────
cat > "$T/nr0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct H { p: *Pt<i64>; k; }
trait Sh { fn m(self, p: Pt<i64>): i64; }
fn mv(): (Pt<i64>, i64) { var p: Pt; return (p, 3); }
fn ap(cb: *fn(Pt<i64>): i64): i64 { return 0; }
fn dp(p: **Pt<i64>): i64 { return 0; }
fn main(): i64 { var h: H; h.k = 7; return h.k + ap(0) + dp(0); }
syscall(60, main());
EOF
errs nr0 6 "NR0: the filed stage1 verbatim — a pointer field, a trait member, a multi-value element, a *fn(..) and a ** parameter, each once at the name (it compiled: exit 7); and, since 6.7.16's D90, mv's \`return (p, 3)\` of the 16-byte p" \
    "error:<source>:3:16: $NGS" "error:<source>:4:26: $NGS" "error:<source>:5:11: $NGS" "error:<source>:6:15: $NGS" "error:<source>:7:12: $NGS" \
    "error:<source>:5:46: 'mv' returns struct 'Pt' (16 bytes) as a multi-value element - return its pointer, or its fields as elements"
cat > "$T/nr1.cyr" <<'EOF'
struct Pt { x; y; }
fn f(): i64<u8> { return 3; }
syscall(60, f());
EOF
errs nr1 1 "NR1: the filed scalar return verbatim — one line at the name (was 'expected {' and 'undefined variable u8')" "error:<source>:2:9: 'i64' $NGI"
cat > "$T/nr2.cyr" <<'EOF'
struct Pt { x; y; }
struct H { f: Pt<i64>; g: i64<u8>; k; }
fn s(): i64 { var a: [Pt<i64>] = 0; return 0; }
syscall(60, 7);
EOF
errs nr2 3 "NR2: the filed by-value fields and slice element verbatim — one line each, at the name (were parse errors)" \
    "error:<source>:2:15: $NGS" "error:<source>:2:27: 'i64' $NGI" "error:<source>:3:23: $NGS"
printf 'fn f(): i64 { var d: *i32<u8> = 0; return 0; }\nfn main(): i64 { return f() + 7; }\n' > "$T/nr3.cyr"
errs nr3 1 "NR3: the filed *i32<u8> local verbatim (it compiled: exit 7)" "error:<source>:1:23: 'i32' $NGI"
printf 'var gd: *i32<u8> = 0;\nfn main(): i64 { return 7; }\n' > "$T/nr4.cyr"
errs nr4 1 "NR4: the filed *i32<u8> global verbatim (it compiled: exit 7)" "error:<source>:1:10: 'i32' $NGI"
printf 'fn f(): *i32<u8> { return 0; }\nfn main(): i64 { var p = f(); return 7; }\n' > "$T/nr5.cyr"
errs nr5 1 "NR5: the filed : *i32<u8> return verbatim (it compiled: exit 7)" "error:<source>:1:10: 'i32' $NGI"
NRH='include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct P { k; }'
nr() { printf '%s\n%s\nsyscall(60, 7);\n' "$NRH" "$2" > "$T/$1.cyr"; }
nr nr6 'trait Sh { fn r(self): Pt<i64>; fn q(self, a: *Pt<i64>): (Pt<i64>, i64); fn n(self, a: i32<u8>, b: Nope): i64; }'
errs nr6 3 "NR6: a trait member's return, a pointer parameter (its walk ends there: one line per member) and a scalar, its next parameter's Nope unreported" \
    "error:<source>:5:24: $NGS" "error:<source>:5:48: $NGS" "error:<source>:5:88: 'i32' $NGI"
nr nr7 'fn ap(cb: *fn(i64): Pt<i64>, cc: *fn(i32<u8>): i64): i64 { return 0; }
fn dq(p: **i32<u8>): i64 { return 0; }'
errs nr7 3 "NR7: a *fn(..)'s own return, a scalar inside *fn(..), a **i32<u8> parameter" \
    "error:<source>:5:21: $NGS" "error:<source>:5:38: 'i32' $NGI" "error:<source>:6:12: 'i32' $NGI"
nr nr8 'struct H { p: *Later<i64>; q: *i32<u8>; r: **Pt<i64>; k; }
struct Later { z; }'
errs nr8 3 "NR8: pointer fields — a pointee declared further down, a scalar, behind two *" \
    "error:<source>:5:16: 'Later' is not a generic struct: it takes no type arguments" "error:<source>:5:32: 'i32' $NGI" "error:<source>:5:46: $NGS"
nr nr9 'fn mv(): (*i32<u8>, i64<u8>) { return (0, 3); }
fn s(): i64 { var a: slice<Pt<i64>> = 0; var b: [i64<u8>] = 0; return 0; }
fn f(): f64<i32> { return 3.0; }
fn g(): bool<u8> { return true; }'
errs nr9 6 "NR9: multi-value elements (a pointer, a scalar), slice<Pt<..>>, [i64<u8>], f64 and bool returns — one line each" \
    "error:<source>:5:12: 'i32' $NGI" "error:<source>:5:21: 'i64' $NGI" "error:<source>:6:28: $NGS" "error:<source>:6:50: 'i64' $NGI" "error:<source>:7:9: 'f64' $NGI" "error:<source>:8:9: 'bool' $NGI"
nr nr10 'struct G<T> { v: T; p: *Pt<i64>; q: Pt<i64>; }
fn h<T>(x: T): i64 { var d: *i32<u8> = 0; return 1; }
fn f(): i64 { var a: G<i64>; var b: G<i32>; var c: G<Pt>; return h(1) + h<i32>(2); }'
errs nr10 3 "NR10: a generic struct's fields with three instances and a generic body with two — once each" \
    "error:<source>:5:25: $NGS" "error:<source>:5:37: $NGS" "error:<source>:6:30: 'i32' $NGI"
nr nr11 'trait Sh { fn r(self): Pt<i64>; }
impl Sh for P { fn r(self): Pt { var q: Pt; return q; } }'
errs nr11 1 "NR11: a member's : Pt<i64> with an impl's : Pt — the member's line alone (the impl check adds no 'returns Pt')" "error:<source>:5:24: $NGS"
nr nr12 'trait Sh { fn r(self): Pt; }
impl Sh for P { fn r(self): Pt<i64> { var q: Pt; return q; } }'
errs nr12 1 "NR12: an impl's : Pt<i64> against a member's : Pt — the method's line alone, in D6's words" "error:<source>:6:29: $NGS"
nr nr13 'union U { f: Pt<i64>; g: i64<u8>; h: f64<i32>; k; }'
errs nr13 3 "NR13: a union's by-value fields, as a struct's (was 'expected identifier, got <', the first alone)" \
    "error:<source>:5:14: $NGS" "error:<source>:5:26: 'i64' $NGI" "error:<source>:5:38: 'f64' $NGI"
nr nr14 'fn s(): i64 { var a: [*Pt<i64>] = 0; var b: slice<*i32<u8>> = 0; var c: [*Pt] = 0; return 0; }'
errs nr14 2 "NR14: a slice's pointer element, [*Pt<i64>] and slice<*i32<u8>> (were 'expected ]' / 'expected =' + a cascade)" \
    "error:<source>:5:24: $NGS" "error:<source>:5:52: 'i32' $NGI"
rc=0; "$CC" --syntax-only < "$T/nr2.cyr" > /dev/null 2> "$T/nrx.err" || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/nrx.err"; then ok "NRX: --syntax-only says nothing (as D6's positions)"
else bad "NRX: --syntax-only rc $rc: $(grep '^error' "$T/nrx.err" | head -1)"; fi
cat > "$T/nrk.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct H { p: *Box<Pt>; q: *Pt; r: **Pt; s: *i32; b: Box<i64>; v: Pt; k; }
trait Sh { fn m(self, p: Pt, b: Box<i64>, c: *fn(Box<Pt>): i64): (Pt, i64); }
struct P { k; }
impl Sh for P { fn m(self, p: Pt, b: Box<i64>, c: *fn(Box<Pt>): i64): (Pt, i64) { return (p.x, 3); } }
fn ap(cb: *fn(Box<Pt>): i64, p: **Box<Pt>): i64 { return 4; }
fn mv(): (Box<i64>, *i32) { var b: Box<i64>; return (b.n, 0); }
fn r(): i64 { return 5; }
fn main(): i64 {
    var h: H; h.k = 1;
    var d: *i32 = 0;
    var a: [Pt] = 0;
    var e, c = mv();
    var o = P { 1 };
    var p: Pt;
    var b: Box<i64>;
    var x, y = o.m(p, b, 0);
    return h.k + ap(0, 0) + r() + y - 13;
}
syscall(60, main());
EOF
exits nrk 0 "NR control: *Box<Pt> / *Pt / **Pt / *i32 / Box<i64> fields, a member's Pt / Box<i64> / *fn(Box<Pt>), *fn(Box<Pt>) and **Box<Pt> parameters, (Box<i64>, *i32), [Pt], *i32 — unchanged"

# NT (6.7.16, the user's D93, 2026-10-20) — a tuple element given type arguments, `(i64<u8>, i64)`: the element reader
# (`_tup_elem`: a local, a global, a parameter, a field) stepped the list unread. D7's line once at the element's name.
cat > "$T/nt0.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct H { t: (i64<u8>, f64<i32>); k; }
var G: (bool<u8>, i64) = (true, 2);
fn s(u: (i64<u8>, i64)): i64 { var v: (i64<u8>, i64) = (1, 2); return 0; }
fn main(): i64 { var h: H; h.k = 7; return h.k; }
syscall(60, main());
EOF
errs nt0 5 "NT0: the filed tup.cyr verbatim — five lines, one at each element's name (it compiled: exit 7)" \
    "error:<source>:2:16: 'i64' $NGI" "error:<source>:2:25: 'f64' $NGI" "error:<source>:3:9: 'bool' $NGI" "error:<source>:4:10: 'i64' $NGI" "error:<source>:4:40: 'i64' $NGI"
printf 'fn g<T>(x: T): i64 { var v: (i64<u8>, i64) = (1, 2); return 0; }\nfn main(): i64 { g(1); g(2.0); return g<i32>(3); }\n' > "$T/nt1.cyr"
errs nt1 2 "NT1: a generic body with three instances — the element's line once, beside R4's (as an 'i32' element's)" \
    "error:<source>:1:29: a tuple type in a generic fn is refused" "error:<source>:1:30: 'i64' $NGI"
printf 'fn f(): i64 { var a = 1; return a; }\nvar q = f();\nvar w: (f64<u8>, bool<i8>) = (1.0, true);\nfn s(): i64 { var t: (i64, i64<Pt<i64>>) = (1, 2); return t.0; }\nsyscall(60, s());\n' > "$T/nt2.cyr"
errs nt2 3 "NT2: a global after the first statement (both elements) and a local's second element whose list nests" \
    "error:<source>:3:9: 'f64' $NGI" "error:<source>:3:18: 'bool' $NGI" "error:<source>:4:28: 'i64' $NGI"
printf 'fn s(): i64 { var v: (i32<u8>, i64) = (1, 2); return 0; }\nsyscall(60, s());\n' > "$T/nt3.cyr"
errs nt3 1 "NT3 control: an element that is no tuple type keeps its own line alone" "error:<source>:1:23: a tuple element is i64, f64 or bool, not 'i32'"
cat > "$T/ntk.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct H { t: (i64, f64); k; }
var G: (bool, i64) = (true, 2);
fn s(u: (i64, i64)): i64 { var v: (i64, f64) = (1, 2.0); return u.0 + v.0; }
fn main(): i64 { var h: H; h.k = 7; return h.k + s((1, 2)) + G.1; }
syscall(60, main());
EOF
exits ntk 11 "NT control: (i64, f64) / (bool, i64) / (i64, i64) in a field, a global, a parameter and a local — unchanged"
rc=0; "$CC" --syntax-only < "$T/nt0.cyr" > /dev/null 2> "$T/ntx.err" || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/ntx.err"; then ok "NTX: --syntax-only on nt0 says nothing (as D6 / D7)"
else bad "NTX: --syntax-only rc $rc: $(grep '^error' "$T/ntx.err" | head -1)"; fi

# NS (6.7.16, the user's D89, 2026-10-20) — a generic struct instance as a slice element declares, as `[Pt]` does
# (`_tn_slice_gen` / `_tn_slice_gptr`); its list is read as any annotation's: each refusal in it once, at its token.
cat > "$T/ns0.cyr" <<'EOF'
struct Pt { x; y; }
struct Box<T> { v: T; n; }
fn s(): i64 { var e: [Box<i64>] = 0; var f: slice<Box<i64>> = 0; var g: [*Box<i64>] = 0; return 7; }
fn main(): i64 { return s(); }
EOF
exits ns0 7 "NS0: the filed repro verbatim — [Box<i64>], slice<Box<i64>>, [*Box<i64>] declare (it was 'expected ]' + 3)"
NSH='struct Pt { x; y; }
struct Box<T> { v: T; n; }'
ns() { printf '%s\n%s\nfn main(): i64 { return s(); }\n' "$NSH" "$2" > "$T/$1.cyr"; }
ns ns1 'fn s(): i64 { var e: [Box<Zork>] = 0; var f: slice<*Box<Zork>> = 0; return 7; }'
errs ns1 2 "NS1: [Box<Zork>] and slice<*Box<Zork>> — the unknown type once each" \
    "error:<source>:3:27: unknown type 'Zork' as a type argument" "error:<source>:3:57: unknown type 'Zork' as a type argument"
ns ns2 'fn s(): i64 { var e: [Box<i64, i64>] = 0; var f: slice<Box<i64, Pt>> = 0; var g: [*Box<i32, i32>] = 0; return 7; }'
errs ns2 3 "NS2: an extra type argument in each spelling — D5's line once each" \
    "error:<source>:3:32: 'Box' takes 1 type argument, 2 given" "error:<source>:3:65: 'Box' takes 1 type argument, 2 given" "error:<source>:3:93: 'Box' takes 1 type argument, 2 given"
ns ns3 'fn s(): i64 { var e: [*Box<Pt<i64>>] = 0; var f: [Box<Pt<i64>>] = 0; return 7; }'
errs ns3 2 "NS3: a non-generic struct given arguments inside the list — D7's line at its name" \
    "error:<source>:3:28: $NGS" "error:<source>:3:55: $NGS"
ns ns4 'fn g<T>(x: T): i64 { var e: [Box<Zork>] = 0; var f: [Box<T>] = 0; return 1; }
fn s(): i64 { return g(1) + g(2.0) + g<i32>(3); }'
errs ns4 1 "NS4: a generic body with three instances — once (its [Box<T>] the instance's)" "error:<source>:3:34: unknown type 'Zork' as a type argument"
rc=0; "$CC" --syntax-only < "$T/ns2.cyr" > /dev/null 2> "$T/nsx.err" || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/nsx.err"; then ok "NSX: --syntax-only on ns2 says nothing (as an annotation's D5)"
else bad "NSX: --syntax-only rc $rc: $(grep '^error' "$T/nsx.err" | head -1)"; fi

# NC (6.7.16) — a type argument's name refusal is at the name: "unknown type 'Nope' as a type argument", "'Color' is an
# enum, not a type argument" and the special-type line pointed at the token after the name (the `>`, `,` or `<`), where
# the `Nope<i8>` form and every annotation refusal point at the name (`_targ_at_name`, `_reject_special_type_arg`).
cat > "$T/nc0.cyr" <<'NCEOF'
struct Box<T> { v: T; n; }
enum Color { R, G }
fn g<T>(x: T): i64 { return 1; }
fn a(): i64 { return g<Nope>(4); }
fn b(): i64 { var bb: Box<Nope>; return 0; }
fn c(): i64 { var bb: Box<Color>; return 0; }
fn d(): i64 { var bb: Box<Option>; return 0; }
fn e(): i64 { var bb: *Box<Nope> = 0; return 0; }
fn f(): i64 { return g<Nope<i8>>(4); }
fn main(): i64 { return 0; }
NCEOF
errs nc0 6 "NC0: an explicit call's, a by-value and a pointer annotation's, an enum's and a special type's argument — each at its name (as the Nope<i8> form)" \
    "error:<source>:4:24: unknown type 'Nope' $TA" "error:<source>:5:27: unknown type 'Nope' $TA" \
    "error:<source>:6:27: 'Color' is an enum, not a type argument" "error:<source>:7:27: generic type-args must be a scalar" \
    "error:<source>:8:28: unknown type 'Nope' $TA" "error:<source>:9:24: unknown type 'Nope' $TA"

# UC (6.7.16) — an explicit-generic call of a name that is nothing (`nofn<i64>(1)`): "undefined function 'nofn'" once, at
# the name (`_ugc_call`, `_stmt_undef_gcall`); the list read only when every name in it is a type here (`_ugc_open`).
UCH='struct Pt { v; }
struct Box<T> { v: T; }
fn take2(a, b): i64 { return a; }
'
uc() { printf '%sfn main(): i64 { %s return 0; }\nsyscall(60, main());\n' "$UCH" "$2" > "$T/$1.cyr"; }
UF="undefined function 'nofn'"
uc uc1 'var x = nofn<i64>(1);'
errs uc1 1 "UC1: var x = nofn<i64>(1); — once (was 'nofn' / 'i64' undefined variables + \"expected ';', got '>'\")" "error:<source>:4:26: $UF"
uc uc2 'nofn<i64>(1);'
errs uc2 1 "UC2: the statement nofn<i64>(1); — once (was \"expected '=', got '<'\" + 2)" "error:<source>:4:18: $UF"
uc uc3 'nofn<i64>(1).n = 5;'
errs uc3 1 "UC3: nofn<i64>(1).n = 5; — the chain and the store stepped with it" "error:<source>:4:18: $UF"
uc uc4 'var x = nofn<i64, Pt>(1, 2);'
errs uc4 1 "UC4: two type arguments" "error:<source>:4:26: $UF"
uc uc5 'var x = nofn<Box<i64>>(1).v;'
errs uc5 1 "UC5: a nested Box<i64> (the >> close) and a .field" "error:<source>:4:26: $UF"
uc uc6 'return nofn<u8>(1);'
errs uc6 1 "UC6: return nofn<u8>(1); (u8: a type, if no type argument)" "error:<source>:4:25: $UF"
uc uc7 'var x = nofn<i64>(1) + yy;'
errs uc7 2 "UC7: an error after the call is its own" "error:<source>:4:26: $UF" "error:<source>:4:41: undefined variable 'yy' (missing include or enum?)"
printf 'fn gen<T>(x: T): i64 { return nofn<T>(x); }\nfn main(): i64 { return gen(1) + gen<i32>(2); }\nsyscall(60, main());\n' > "$T/uc8.cyr"
errs uc8 1 "UC8: nofn<T>(x) in a generic body parsed three times — once" "error:<source>:1:31: $UF"
uc uc9 'var x = zz < 2 >> (3);'
errs uc9 1 "UC9 control: zz < 2 >> (3) is a shift — the variable, as before" "error:<source>:4:26: undefined variable 'zz' (missing include or enum?)"
uc uc10 'var b = 1; var c = 2; var x = take2(zz < b, c > (3));'
errs uc10 1 "UC10 control: two comparisons of values — the variable, as before" "error:<source>:4:54: undefined variable 'zz' (missing include or enum?)"
for f in uc1 uc2 uc3 uc4 uc5 uc6 uc8; do
    rc=0; "$CC" --syntax-only < "$T/$f.cyr" > /dev/null 2> "$T/$f.sx" || rc=$?
    if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/$f.sx"; then ok "UCX $f: --syntax-only (a sibling module's generic) says nothing"
    else bad "UCX $f: --syntax-only rc $rc: $(grep '^error' "$T/$f.sx" | head -1)"; fi
done

# UC (6.7.20, met in the lint sibling-trait fix) — a list name that is NOTHING here (`_ugc_nothing`) is a type name too:
# cyrius comparisons do not chain, so `nofn < Nope > (1)` is no expression. A `,` at the list's top between such names
# reads as type arguments only at the statement's own level (`_ugc_bare`); inside a bracket it stays two comparisons.
uc uc11 'var x = nofn<Nope>(1);'
errs uc11 1 "UC11: var x = nofn<Nope>(1); — once (was 'nofn' / 'Nope' undefined variables + \"expected ';', got '>'\")" "error:<source>:4:26: $UF"
uc uc12 'nofn<Nope>(1);'
errs uc12 1 "UC12: the statement nofn<Nope>(1); — once (was \"expected '=', got '<'\")" "error:<source>:4:18: $UF"
uc uc13 'var x = nofn<Box<Nope>>(1).v;'
errs uc13 1 "UC13: a nested Box<Nope> and a .field" "error:<source>:4:26: $UF"
uc uc14 'return nofn<Nope, Pt>(1, 2);'
errs uc14 1 "UC14: return nofn<Nope, Pt>(1, 2); — a comma at the statement's level" "error:<source>:4:25: $UF"
printf '%sfn main(): i64 {\n    if (1 == 1) { var y = nofn<Nope, Zork>(1, 2) + 1; return y; }\n    return 0;\n}\nsyscall(60, main());\n' "$UCH" > "$T/uc15.cyr"
errs uc15 1 "UC15: var y = nofn<Nope, Zork>(..) + 1 in an if's block" "error:<source>:5:27: $UF"
uc uc16 'var x = take2(nofn < Nope, Zork > (3));'
errs uc16 3 "UC16 control: inside a bracket, two comparisons of names that are nothing — the variables, as before" \
    "error:<source>:4:32: undefined variable 'nofn'" "error:<source>:4:39: undefined variable 'Nope'" "error:<source>:4:45: undefined variable 'Zork'"
uc uc17 'var n = 2; var x = zz < n > (3);'
errs uc17 2 "UC17 control: zz < n > (3), n a local — the variable and the chained comparison, as before" \
    "error:<source>:4:37: undefined variable 'zz'" "error:<source>:4:44: expected ';', got '>'"
for f in uc11 uc12 uc13 uc14 uc15; do
    rc=0; "$CC" --syntax-only < "$T/$f.cyr" > /dev/null 2> "$T/$f.sx" || rc=$?
    if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/$f.sx"; then ok "UCX $f: --syntax-only (a sibling module's generic and struct) says nothing"
    else bad "UCX $f: --syntax-only rc $rc: $(grep '^error' "$T/$f.sx" | head -1)"; fi
done
# UCS (6.7.20) — --syntax-only parses such a call (`_ugc_synonly`): its arguments and its `.m(..)` chain, where it stepped
# them unread, so `nofn<i64>(1 2)` passed lint's pre-pass. Each grammar error is reported at its token, once.
uc ucs1 'var x = nofn<i64>(1 2);'
uc ucs2 'var x = nofn<Nope>(1).m(2 3);'
uc ucs3 'nofn<Nope, Pt>(1, 2 3);'
uc ucs4 'var x = nofn<Nope>(k: 1, j: 2).f + nofn<i64>(1).m(q: 3).g;'
for x in ucs1:4:38 ucs2:4:44 ucs3:4:38; do
    f=${x%%:*}; at=${x#*:}
    rc=0; "$CC" --syntax-only < "$T/$f.cyr" > /dev/null 2> "$T/$f.sx" || rc=$?
    if [ "$rc" -ne 0 ] && [ "$(grep -c '^error' "$T/$f.sx")" -eq 1 ] && grep -q "^error:<source>:$at: expected ')'" "$T/$f.sx"; then
        ok "UCS $f: --syntax-only reports the argument's grammar error at $at, alone"
    else bad "UCS $f: --syntax-only rc $rc: $(grep '^error' "$T/$f.sx" | head -2 | tr '\n' '|')"; fi
done
rc=0; "$CC" --syntax-only < "$T/ucs4.cyr" > /dev/null 2> "$T/ucs4.sx" || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/ucs4.sx"; then ok "UCS ucs4 control: named arguments and a chain parse clean under --syntax-only"
else bad "UCS ucs4: --syntax-only rc $rc: $(grep '^error' "$T/ucs4.sx" | head -1)"; fi
# UC18-UC29 (the 6.7.20 review) — the statement's own level is EVERY statement block (`_ugc_bhead`), not only one a
# `)` or a fn header opens: `nofn<Nope, Zork>(p, 2);` in an else, loop, bare (after a statement or a block), match-arm,
# closure (`|x|`, `||`), defer, do, @unsafe, case-label or for-in block was "expected '=', got '<'" in a build and under
# --syntax-only (lint's false refusal of a sibling's generic). Now once, "undefined function 'nofn'", and silent under
# --syntax-only. UC30 / UC31 controls: inside a struct literal's braces (`P2 {`, `B2<i64> {`) the `,` parts two fields
# — two comparisons, the variables, as before.
for x in "uc18|59|var p = 1; if (p == 2) { p = 3; } else { nofn<Nope, Zork>(p, 2); }" \
         "uc19|36|var p = 1; loop { nofn<Nope, Zork>(p, 2); break; }" \
         "uc20|31|var p = 1; { nofn<Nope, Zork>(p, 2); }" \
         "uc21|46|var p = 1; match p { 1 => { nofn<Nope, Zork>(p, 2); } _ => { p = 0; } }" \
         "uc22|32|var c = |x| { nofn<Nope, Zork>(x, 2); return 0; };" \
         "uc23|31|var c = || { nofn<Nope, Zork>(1, 2); return 0; };" \
         "uc24|37|var p = 1; defer { nofn<Nope, Zork>(p, 2); }" \
         "uc25|34|var p = 1; do { nofn<Nope, Zork>(p, 2); p = p + 1; } while (p < 3);" \
         "uc26|39|var p = 1; @unsafe { nofn<Nope, Zork>(p, 2); }" \
         "uc27|52|var p = 1; switch (p) { case 1: { nofn<Nope, Zork>(p, 2); } default: { p = 0; } }" \
         "uc28|34|for i in 0..3 { nofn<Nope, Zork>(i, 2); }" \
         "uc29|54|var p = 1; if (p == 1) { p = 2; } { nofn<Nope, Zork>(p, 2); }"; do
    f=${x%%|*}; r=${x#*|}; col=${r%%|*}; body=${r#*|}
    uc "$f" "$body"
    errs "$f" 1 "$(echo "$f" | tr a-z A-Z): $body — once" "error:<source>:4:$col: $UF"
    rc=0; "$CC" --syntax-only < "$T/$f.cyr" > /dev/null 2> "$T/$f.sx" || rc=$?
    if [ "$rc" -eq 0 ] && ! grep -q '^error' "$T/$f.sx"; then ok "UCX $f: --syntax-only (a sibling module's generic and structs) says nothing"
    else bad "UCX $f: --syntax-only rc $rc: $(grep '^error' "$T/$f.sx" | head -1)"; fi
done
printf '%sstruct P2 { a; b; }\nstruct B2<T> { a: T; b; }\nfn main(): i64 { var q = P2 { zz < Nope, Zork > (3) }; return 0; }\nsyscall(60, main());\n' "$UCH" > "$T/uc30.cyr"
errs uc30 3 "UC30 control: P2 { zz < Nope, Zork > (3) } — two fields, two comparisons: the variables, as before" \
    "error:<source>:6:31: undefined variable 'zz'" "error:<source>:6:36: undefined variable 'Nope'" "error:<source>:6:42: undefined variable 'Zork'"
printf '%sstruct P2 { a; b; }\nstruct B2<T> { a: T; b; }\nfn main(): i64 { var q = B2<i64> { zz < Nope, Zork > (3) }; return 0; }\nsyscall(60, main());\n' "$UCH" > "$T/uc31.cyr"
errs uc31 3 "UC31 control: B2<i64> { zz < Nope, Zork > (3) } — a generic struct's literal (a \`>\` head), as before" \
    "error:<source>:6:36: undefined variable 'zz'" "error:<source>:6:41: undefined variable 'Nope'" "error:<source>:6:47: undefined variable 'Zork'"

# ── 6.7.17: under CYRIUS_MONOMORPH=0, as the default build (the user's D102, 2026-10-22) ──────────
# `fn g(p: Pt<i64>)`, `i64<u8>` and every sibling position compiled under the flag: `_ngt_tail` answered 0 for every
# name there (no struct is recorded as generic), the local / sizeof / slice reader (`_gen_ann_sid`), the pointer field
# (`_fld_ngt`) and the slice's pointer element (`_tn_slice_gptr`) asked nothing, and a generic's list was stepped
# unread. A struct is generic by its declaration's tokens under the flag (`_struct_gen_tok`), and a generic's list is
# walked for such names (`_ngt_fl_args`).
# FL  NG's, NR's and NT's programs give under the flag exactly the default build's error lines (the ones with an
#     explicit call — ng0 ng4 ng6 nr10 nt1, D7's line under the flag — and SR's / PL's, whose other lines judge a
#     generic's type arguments, which the flag does not read, are left out; their positions are FM's).
# FM  the remaining positions, one line each in both builds: a literal head, a generic body's `Pt<T>`, a type
#     argument's `Box<Pt<i64>>` / `Box<i64<u8>>` / a type parameter's `Box<U<i8>>`, `[*Pt<i64>]` / `slice<*Box<Pt<..>>>`,
#     a trait member's, a `*fn(Box<Pt<..>>)`, a `**Box<Pt<..>>` parameter (the next one's error still its own), an
#     enum / union / Option / cstring list, `#assert sizeof(Pt<i64>)`, a struct declared below.
# FLK the controls build under the flag (and FLX runs one on x86_64, aarch64, cx; PE builds); FLA the refusal from the
#     aarch64, cx and PE compilers under the flag.
# Mutant (2026-10-22): the compiler before this fix (aed26b207) -> RED every FL row but nt3 (a tuple element's line,
# read in both builds already), FM fm1-fm7 [mono0] (each built, or its other lines alone) and FLA [pe]; FM [plain],
# FLK, FLX and FLA [a64] / [cx] (those two compilers build from the tree) green.
for f in ng1 ng2 ng3 ng5 ng8 nr0 nr1 nr2 nr3 nr4 nr5 nr6 nr7 nr8 nr9 nr11 nr12 nr13 nr14 nt0 nt2 nt3; do
    [ -f "$T/$f.cyr" ] || { bad "FL $f: no program $T/$f.cyr (its row moved?)"; continue; }
    rc=0; "$CC" < "$T/$f.cyr" > /dev/null 2> "$T/$f.fd" || rc=$?
    rf=0; CYRIUS_MONOMORPH=0 "$CC" < "$T/$f.cyr" > /dev/null 2> "$T/$f.ff" || rf=$?
    d=$(grep '^error' "$T/$f.fd" || true); fl=$(grep '^error' "$T/$f.ff" || true)
    if [ "$rf" -ne 1 ] || [ "$rc" -ne 1 ] || [ "$d" != "$fl" ]; then bad "FL $f: CYRIUS_MONOMORPH=0 rc $rf [$(echo "$fl" | head -2 | tr '\n' '|')], the default build rc $rc [$(echo "$d" | head -2 | tr '\n' '|')]"
    else ok "FL $f: CYRIUS_MONOMORPH=0 gives the default build's $(echo "$d" | grep -c '^error' || true) line(s)"; fi
done
FMH='include "lib/syscalls.cyr"
include "lib/tagged.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
enum Color { R, G }
union W { a; b; }'
fm() { printf '%s\n%s\nsyscall(60, 7);\n' "$FMH" "$2" > "$T/$1.cyr"; }
fm fm1 'fn f(): i64 { var p = Pt<i64> { 1, 2 }; return p.y; }'
fm fm2 'fn h<T>(x: T): i64 { var c: Pt<T>; c.x = 1; return c.x + sizeof(T); }
fn f(): i64 { var b: Box<Pt>; return h(1) + h(b); }'
fm fm3 'fn f<U>(u: U): i64 { var a: Box<Pt<i64>>; var b: Box<i64<u8>>; var c: Box<U<i8>>; return 0; }'
fm fm4 'fn s(): i64 { var a: [*Pt<i64>] = 0; var b: slice<*Box<Pt<i64>>> = 0; return 0; }'
fm fm5 'trait Sh { fn r(self, a: Box<Pt<i64>>): i64; fn q(self): *Pt<i64>; }
fn ap(cb: *fn(Box<Pt<i64>>): i64): i64 { return 0; }
fn pp(p: **Box<Pt<i64>>, q: Nope): i64 { return 0; }'
fm fm6 'fn e(c: Color<i64>, w: W<i64>, o: Option<i64>, s: cstring<i64>): i64 { return 0; }'
fm fm7 '#assert sizeof(Pt<i64>) == 16
fn d(p: Later<i64>): i64 { return 0; }
struct Later { z; }'
NGF="'Pt' is not a generic struct: it takes no type arguments"
for leg in plain mono0; do
    KENV=""; [ "$leg" = mono0 ] && KENV="CYRIUS_MONOMORPH=0"
    for row in "fm1|1|7:23: $NGF|a struct literal's head" "fm2|1|7:29: $NGF|a generic body's Pt<T>, two instances — once" \
        "fm3|3|7:33: $NGF|7:54: 'i64' takes no type arguments|7:75: a type parameter takes no type arguments: 'U'|a type argument's Pt<..> / i64<..> / U<..>" \
        "fm4|2|7:24: $NGF|7:56: $NGF|[*Pt<..>], slice<*Box<Pt<..>>>" \
        "fm5|5|7:30: $NGF|7:59: $NGF|8:19: $NGF|9:16: $NGF|9:29: unknown type 'Nope' for parameter 'q'|a trait member's, a *fn(..)'s, a **Box<..> parameter's (the next one's error its own)" \
        "fm6|4|7:9: 'Color' takes no type arguments|7:24: 'W' is not a generic struct: it takes no type arguments|7:35: 'Option' takes no type arguments|7:51: 'cstring' takes no type arguments|an enum's, a union's, Option's, cstring's list" \
        "fm7|2|7:16: $NGF|8:9: 'Later' is not a generic struct: it takes no type arguments|#assert sizeof(..), a struct declared below"; do
        nm=${row%%|*}; r=${row#*|}; n=${r%%|*}; r=${r#*|}
        rc=0; env $KENV "$CC" < "$T/$nm.cyr" > /dev/null 2> "$T/$nm.$leg.err" || rc=$?
        k=$(grep -c '^error' "$T/$nm.$leg.err" || true)
        if [ "$rc" -ne 1 ] || [ "$k" -ne "$n" ]; then bad "FM $nm [$leg]: rc $rc, $k line(s), want $n: $(grep '^error' "$T/$nm.$leg.err" | head -3 | tr '\n' '|')"; continue; fi
        miss=""; i=1
        while [ "$i" -le "$n" ]; do
            l=${r%%|*}; r=${r#*|}
            grep -qF -- "error:<source>:$l" "$T/$nm.$leg.err" || miss="$miss [$l]"
            i=$((i + 1))
        done
        if [ -n "$miss" ]; then bad "FM $nm [$leg]: missing$miss"; else ok "FM $nm [$leg]: $r"; fi
    done
done
fm flk 'include "lib/vec.cyr"
struct Q { b: Box<i64>; p: *Box<Pt>; }
fn f(b: Box<Box<i64>>): i64 { var c: Box<Pt>; var s: [Box<i64>] = 0; var t: [*Box<Pt>] = 0; var v: Vec<Box<Pt>> = 0; var q: Q; q.b.v = 4; return q.b.v + sizeof(Box<i64>); }
fn main(): i64 { var b: Box<Box<i64>>; return f(b); }'
sed -i 's/^syscall(60, 7);$/syscall(60, main());/' "$T/flk.cyr"
rc=0; CYRIUS_MONOMORPH=0 "$CC" < "$T/flk.cyr" > "$T/flk.bin" 2> "$T/flk.err" || rc=$?
if [ "$rc" -ne 0 ]; then bad "FLK: CYRIUS_MONOMORPH=0 rc $rc: $(grep '^error' "$T/flk.err" | head -2 | tr '\n' '|')"
else chmod +x "$T/flk.bin"; got=0; "$T/flk.bin" || got=$?
    if [ "$got" -eq 20 ]; then ok "FLK: generic lists (Box<i64>, Box<Box<..>>, [Box<..>], [*Box<Pt>], Vec<Box<Pt>>, a field, sizeof) build and run under the flag: exit 20"
    else bad "FLK: exit $got, want 20"; fi
fi
for f in nrk ntk; do   # ngk makes an explicit call: D7's line under the flag
    [ -f "$T/$f.cyr" ] || { bad "FLK $f: no program"; continue; }
    rf=0; CYRIUS_MONOMORPH=0 "$CC" < "$T/$f.cyr" > "$T/$f.flb" 2> "$T/$f.ff" || rf=$?
    if [ "$rf" -eq 0 ]; then ok "FLK $f: the control builds under CYRIUS_MONOMORPH=0"
    else bad "FLK $f: CYRIUS_MONOMORPH=0 rc $rf: $(grep '^error' "$T/$f.ff" | head -1)"; fi
done
A64="$T/cc_a64"; CXC="$T/cc_cx"; CXVM="$T/cxvm"
if "$CC" < src/main_aarch64.cyr > "$A64" 2> /dev/null && [ -s "$A64" ] && "$CC" < src/main_cx.cyr > "$CXC" 2> /dev/null && [ -s "$CXC" ] \
   && "$CC" < programs/cxvm.cyr > "$CXVM" 2> /dev/null && [ -s "$CXVM" ]; then
    chmod +x "$A64" "$CXC" "$CXVM"
    for leg in a64 cx pe; do
        case $leg in a64) C="$A64" ;; cx) C="$CXC" ;; pe) C="CYRIUS_TARGET_WIN=1 $CC" ;; esac
        rc=0; sh -c "CYRIUS_MONOMORPH=0 $C" < "$T/fm6.cyr" > /dev/null 2> "$T/fla.$leg.err" || rc=$?
        if [ "$rc" -eq 1 ] && [ "$(grep -c '^error' "$T/fla.$leg.err" || true)" -eq 4 ] && grep -qF "error:<source>:7:9: 'Color' takes no type arguments" "$T/fla.$leg.err"; then ok "FLA [$leg]: fm6 under the flag, its four lines"
        else bad "FLA [$leg]: rc $rc: $(grep '^error' "$T/fla.$leg.err" | head -2 | tr '\n' '|')"; fi
        rc=0; sh -c "CYRIUS_MONOMORPH=0 $C" < "$T/flk.cyr" > "$T/flx.$leg" 2> "$T/flx.$leg.err" || rc=$?
        if [ "$rc" -ne 0 ]; then bad "FLX [$leg]: the control under the flag: rc $rc: $(grep '^error' "$T/flx.$leg.err" | head -1)"; continue; fi
        got=0
        case $leg in
            a64) if ! command -v qemu-aarch64 > /dev/null 2>&1; then echo "  SKIP: FLX [a64], the run (qemu-aarch64 is not installed)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); continue; fi
                 chmod +x "$T/flx.$leg"; timeout 120 qemu-aarch64 "$T/flx.$leg" > /dev/null 2>&1 || got=$? ;;
            cx)  timeout 120 "$CXVM" < "$T/flx.$leg" > /dev/null 2>&1 || got=$? ;;
            pe)  got=20 ;;   # built (rc 0); the PE run is the cross-OS leg's
        esac
        if [ "$got" -eq 20 ]; then ok "FLX [$leg]: the control under the flag (exit 20, PE built)"; else bad "FLX [$leg]: exit $got, want 20"; fi
    done
else bad "FLA: the aarch64 / cx compilers or cxvm did not build from the tree"; fi

if [ "$fails" -ne 0 ]; then echo "FAIL: generic_type_arg_unknown_refused — $fails axis(es) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: generic_type_arg_unknown_refused — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: generic_type_arg_unknown_refused — a type-arg naming no type is refused by name (A-B); a forwarded type parameter resolves to its binding (C-D); scalar and struct type-args unchanged (E); an enum or an unlisted scalar name is refused by name (F-G); a generic using T as a struct is refused at every scalar call, tail call, forwarding generic and &g (H-J, L), a struct beside a second type argument runs on every path and a mismatched receive is refused once (K, 6.7.1), a \`*Pt\` parameter binds i64 (O), a top-level pair instance argument is refused (P), a global typed with a generic instance is the instance and a top-level pair initialiser is refused in either zone (Q), scalar tail recursion and the struct calls still run (M), a bad type argument in a receive is reported once (N), and a struct carrier's T field read as a struct makes the base the stub (CF, 6.7.11), past 64 carriers and T-typed names too (CF7-CF8, 6.7.14), and a forwarder passing its T inside a carrier into a stub is a stub (FC, 6.7.14), its T-typed value whole there too (FC8-FC12, 6.7.15); a type argument that is no name is refused once at its token, by what it is, with no cascade (NN, 6.7.14); \`Name<..>\` whose Name is no type, or a type parameter, is refused once by name (UG, 6.7.14); a signature's generic struct reads its type arguments at the definition (SG, 6.7.14); \`Name<..>\` on a non-generic struct or a scalar is refused once at the name (NG, 6.7.15); a multi-value element, a trait member's signature and a \`*fn(..)\` parameter read theirs too (SR, 6.7.15); a \`**Box<..>\` parameter's refusal leaves the next parameter's error standing (PL, 6.7.16); \`Name<..>\` on a non-generic struct or a scalar is refused once at the name in the positions D6 did not reach too (NR, 6.7.16) and at a tuple element (NT, 6.7.16); a generic struct instance declares as a slice element, its list read (NS, 6.7.16); a type argument's name refusal is at the name (NC, 6.7.16); an explicit-generic call of a name that is nothing is \`undefined function\` once, silent under --syntax-only (UC, 6.7.16); under CYRIUS_MONOMORPH=0 a non-generic's list is refused as the default build refuses it, in every position (FL / FM / FLA, 6.7.17's D102)"
