#!/bin/sh
# Gate: a struct-typed FIELD value into a `*S` slot of its own S is the field's ADDRESS — 6.8.0 (AGENT DEFAULT a34, the
# coordinator's, 2026-12-21; met by 6.8.0's sret review, older than 6.8.0).
#
# With `struct O { s: P3; k; }`, `GO.s` is a P3 VALUE that lives inside GO. An `s: *P3` argument takes its address
# (`ida(GO.s)` passes `&GO + offsetof(O, s)`), as 6.7.17's D17 has `var h: *P3 = GL;` take an inline name's and 6.8.0's
# a33 a literal's `*P3` element and a `: *P3` return. The field fell through to the word load in the other `*S` slots:
# a struct literal's `*P3` element (`W { GO.s, 1 }`) and `return GO.s;` from a fn returning `*P3` stored its FIRST
# WORD as the pointer, silently (the staged repro exited 7), and `var h: *P3 = GO.s;` warned "assigning non-pointer to
# typed pointer" and took it too. The arms (src/frontend/parse/decl/struct_copy.cyr): the type of the value by its
# tokens (`_sfv_ty`: a chain ending `. name`, a plain struct leaf), where it lives (`_sfv_org`: memory that outlives
# the fn, this frame, a temporary), and its address from the whole-field record an argument arms (`_sfv_take`:
# decided by its tokens BEFORE the parse, nothing loaded): the element before the parse in EMIT_STRUCT_FIELD_W
# (`_spd_flx`), the declaration from `_var_value` (`_spd_pvf`), the declaration zone from `_gci_init` (`_spd_gzf`), the
# return from `_psv_rvn` (`_psv_rvf`, `_sfv_rret`); a temporary's and another struct's after the parse (`_spd_flit`,
# `_spd_fdecl`).
#
#   F0  the staged repro verbatim: its exit is the low byte of `&GO + offsetof(O, s)` (read from its twin with rp's
#       `return &GO;` — s is O's first field — the same code, so the same layout; 7, GO.s's first word, before); F0b
#       its `rp().y + w.p.z` twin (17; 139 before).
#   F1  the element: `W { GO.s, 1 }`, named, `((GO.s))`, `(GO).s` (a head in parentheses), a nested leaf, `GWW.o.s`.
#   F2  ... through a pointer: `o.s` of a `*O`, a `: *O` call's `gpo().s`, a `*O` field's `wp.o.s`, a handle's `q.s`.
#   F3  a frame's field in its own frame, the element and the declaration: a local's, a by-value parameter's (24 B, and
#       an 8-byte O1's), a tight frame that writes the field after its address was taken; F3t a frame's field passed on
#       from a tail position (the frame escapes, `_fn_local_addr`: no `jmp`).
#   F4  the declaration zone (named, `(GB.s)` of a global declared below), F4b top level after a statement; F4c / F4d
#       a known `&f` call's field (`fncall0(&gpo).s`, `callptr(&gpo).s`), the declaration and the element, in the zone
#       and after a statement (6.8.0 fval review: the address was taken from the field read's stamp, which the call's
#       top-level code passed, so each kept the FIRST WORD — the zone's declaration silently, its warning gone).
#   F5  the declaration in a fn: `GO.s`, `(GO.s)`, `o.s` of a `*O`, `GWW.o.s`, `gpo().s`, `(GO).s` — no warning.
#   F6  a generic struct's `*T` at T = P3 (`Box<P3> { GO.s, 1 }`), an `#inline` fn's element, a generic's
#       `Box<T> { o.s, 1 }` at T = P3.
#   F7  the return: `return GO.s;`, `((GO.s))`, `o.s` of a `*O`, `w.o.s` of a `*WW`, `gpo().s`, `(*p).s`, `(GO).s`,
#       a known `&f` call's (`fncall0(&gpo).s`, `callptr(&gpo).s`), an `#inline` fn's, a generic's `*T` at T = P3, a
#       generic's `*P3`, a method's `self.s` (an untyped and a `*O` self) — the field recorded as an argument's is
#       (`_sfv_rret`), nothing loaded.
#   F8  a frame's field returned is refused as would-dangle, in a33's words naming the chain: *cannot return the inline
#       P3 'l.s' from a fn returning \*P3 - it lives in this frame and would dangle (return a handle: var q: P3 =
#       alloc(sizeof(P3)); q = l.s;)* — a local's, a by-value parameter's, `(l.s)`, an 8-byte parameter's into a `*P1`,
#       `(*(&l)).s`, a typed `self: O`'s, a nested `w.o.s` of a local, an `#inline` fn's and a generic's instance once.
#   F9  a temporary's field (`mk().s`: a call's, a method's, `(mk()).s`, `mkw().o.s`) into each slot is refused (a
#       temporary, as 6.7.13's D14 refuses the call): *cannot initialise 'h: \*P3' from 'mk().s', a field of the
#       temporary result of 'mk()' - store it in a variable and take its field*; the return *... would dangle (return a
#       handle: ...)*. F9f at top level the call's own refusal stays the one error (a regression row, green before);
#       F9h / F9i a method's result there (`GO.dup().s`: the zone's element, a declaration after a statement), whose
#       first token is no call token the call's refusal marks — `_sfv_tmp_err`'s own top-level test keeps it one error.
#   F10 another struct's field into the declaration is refused in D17's words (`GO.q`, a P2; `GO.m`, an 8-byte P1; in
#       the zone), into a return over 8 B in a33's (`*P3`, `*u8`, `**P3`, a generic's base with a concrete `*P2`).
#   F11 a NULL `*ON` head (`offsetof(ON, s)` 8): `var h: *P3 = o.s;`, `W { o.s, 1 }`, `((*o).s)`, a null `*ON` field's
#       `wp.o.s`, a null `: *ON` call's `g0().s` — the offset, as `ida(o.s)` passes it; F11b a null `*ON` global's
#       `GPN.s` / `(*GPN).s` in the zone and after a statement (6.8.0 fval review: the element and the declarations
#       loaded the field's first word before taking its address — a dead load through the head: SIGSEGV, PE 5).
#   Each RED before but F9f (it compiled — silently, or with the false warning — and took the first word).
# Kept (regression rows, green before): FK1 `W { GO.q, 1 }` refused in `_dsr_lit`'s words; FK2 an 8-byte field of
# another struct keeps its word in the element and the return; FK3 `&GO.s` stays refused with 6.7.13's D3 (b) hint;
# FK4 an ASSIGNMENT (`h = GO.s` of a local and of a parameter, `h = (GO.s)`, `w.p = GO.s`, `pw.p = GO.s`, `GX = GO.s`,
# `*pp = GO.s`) copies the field into the pointee, as `h = GL` does (6.7.17's D14; a24 amended); FK5 the argument
# (`ida(GO.s)`, `ida(mk().s)`: the call's temporary lives through the call); FK6 an untyped fn's `return GO.s;` is the
# first word, an `i64` fn's D111's refusal; FK7 `--syntax-only` judges none of it; FK8 a `Str` field into a `*Str`
# slot keeps its handle (D19 / D20). FA tests/tcyr/crossos/struct_field_ptr_slot.tcyr.
#
#   T  (met beside a34, pre-existing) a top-level struct literal whose element is a struct call over 16 B (`WX { mk(),
#      1 }` into an `i64` field, `WQ { mk(), 1 }` into another struct's `*P2`) said its call's refusal (*'mk' returns a
#      struct by value, and a struct result needs storage in a fn's frame*) and then 6.7.17's D16 store refusal at the
#      same call: `_refuse_toplevel_struct_call` marks its token once (`_tn_once`), which `_dsr_err` asks. T1 / T2 one
#      error each (two before).
#   E  (met beside a34, pre-existing) a struct CALL result over 8 B into a literal's `*S` element of its OWN S (`W {
#      mkp3(), 1 }`) stored the result's FIRST WORD as the pointer, silently, where `var h: *P3 = mkp3();` is refused
#      (6.7.13's D14) and `return mkp3();` too: 6.7.17's D16 element refusal (`_dsr_lit`, deref_store.cyr) read the field
#      store's own-struct exemption (`w.p = mkp3()` copies into the pointee), and a literal has no pointee. Refused in
#      D16's words now: E1 a call, E2 named `(mkp3())`, E3 a method's and an operator's, E4 a nested leaf, E5 a generic
#      struct's `*T` at T = P3, E6 a 16-byte result (rax:rdx), E7 `fncall0(&mkp3)`. Each RED before. Kept: EK1 an
#      8-byte result keeps its word; EK2 `w.p = mkp3();` copies into the pointee (D14); EK3 a struct VALUE of S is no
#      call — `W { GL, 1 }`, named `(GL)`, a local's, a by-value parameter's, a nested leaf, `Box<P3> { GL, 1 }`, the
#      zone's — and stays a33's address (`_dsr_lit`'s `_dsr_isv` exemption: since 670c293b2 a struct-typed field of S
#      is `_spd_flx`'s, before the parse, so a name is the value that reaches it).
#   G  (met beside a34, pre-existing) the D1 stub scan (6.7.16's D1, the user's) did not read a struct-typed FIELD of a
#      concrete struct over 8 B as a struct value: `var h: *T = GO.s;`, `var y: T = GO.s;`, `return o.s;` through `: *T`
#      and `: T`, `return w.o.s;` / `return gpo().s;`, `Bx<T> { GO.s, 1 }` handed the field's FIRST WORD to the T = i64
#      instance, silently, where a name of the struct (`GL`) makes the generic a stub; and a generic only ever called at
#      a struct T warned "assigning non-pointer to typed pointer" at its base for `var h: *T = o.s;`. `_gs_sfld_big`
#      (handle.cyr), asked beside `_gs_sval_big` by `_gs_sres_big` and `_gs_tval_big`: G1-G6 the i64 call refused (*generic
#      'dg' has no i64 (or other scalar) instance*), G7 the P3-only generic runs with no warning. Each RED before. Kept:
#      GK1 a T-typed field (`b.v` of a `*Bx<T>`) is no stub; GK2 an 8-byte field keeps its word at T = i64.
#      G8-G17 (6.8.0 fval review) the receivers the scan's reader (`_gs_recv_sid`) left untyped, each the first word at
#      T = i64, silently: a `*O` GLOBAL (`GP.s`, `Bx<T> { GP.s, 1 }`, `GPQ.dup()` of a `*P3` global's method), a
#      dereference head `(*GP).s` / `((*GP)).s`, a known `&f` call (`fncall0(&gpo).s`, `callptr(&gpo).s`,
#      `fncall0(&gpo).sv()`), a `var lp: *O` LOCAL's `lp.s`, a stepped pointer `(GP + 0).s` — typed as a `p: *O`
#      parameter is (`_gs_recv_pnm`, `_gs_recv_kf`, `_gs_recv_step`), each refused at T = i64. Kept: GK3 each at T = P3
#      is the struct; GK4 at T = i64 `GP + 1` (an operand steps the pointer, even beside an `O_add`: only a receiver
#      before a `.` is typed), an 8-byte `GP.m` and word fields stay words.
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-21; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (6856ee0c1, this gate laid over it) -> RED: F0-F9e, F9g-F10g, FA on every leg (F9f, FK1-FK8 green)
#   M-FS1 EMIT_STRUCT_FIELD_W without `_spd_flit`        -> F9b
#   M-FS2 `_spd_decl` without `_spd_fdecl`               -> F9a
#   M-FS3 `_gci_init` without `_spd_gzf`                 -> F4
#   M-FS4 `_psv_rvn` without `_psv_rvf`                  -> F7
#   M-FS5 `_sfv_org` without the pointer on the way      -> F2
#   M-FS6 `_sfv_nm` finding no frame                     -> F8a
#   M-FS7 `_sfv_hd` without the dereference              -> F7
#   M-FS8 `_sfv_take` not escaping the frame             -> F3t
#   M-FS9 `_spd_pvf` without typing the pointer          -> F5
#   M-FS10 `_spd_flit` without the temporary's refusal   -> F9b
#   M-FS11 `_sfv_tmp_err` at top level                   -> F9h (F9f stopped catching it at 8a7624c7d: the call's
#          refusal marks `mk`, which `_tn_once` reads first; a method's `GO.dup().s` starts at GO)
#   M-FS12 `_spd_fdecl` warning beside its refusal       -> F9a
#   M-FS13 `_psv_rv_err` naming the chain's first name   -> F8a
#   M-FS14 `_spd_fdecl` taking another struct's field    -> F10a
#   M-FS15 `_psv_rvf` without the 8-byte test            -> FK2
#   M-FS16 `_sfv_slot` ignoring the slot's struct        -> FK1
#   M-FS17 `_sfv_rret` without the field's address       -> F7
#   the review fix's parent (6d9aa1dbd, this gate laid over it) -> RED: F4c, F4d, F11, F11b on every leg
#   M-FS18 EMIT_STRUCT_FIELD_W without `_spd_flx`        -> F11
#   M-FS19 `_var_value` without `_spd_pvf`               -> F5
#   M-FS20 `_sfv_take` arming no record (`_sfv_miss`'s guard: refused, never the first word) -> F1
#   the T commit's parent (24176037d, this gate laid over it) -> RED: T1, T2 on every leg
#   M-FT1 `_refuse_toplevel_struct_call` not marking its token -> T1
#   the E commit's parent (8a7624c7d, this gate laid over it) -> RED: E1-E7 on every leg (EK1-EK3 green)
#   M-FE1 `_dsr_lit` exempting the own struct's call again  -> E1
#   M-FE2 `_dsr_lit` refusing the own struct's value too    -> EK3 (F1 stopped catching it at 670c293b2: its fields
#          are `_spd_flx`'s, before the parse, and never reach `_dsr_lit`; F9b / F9g / F9h go red too, a temporary's
#          field refused in D16's words before a34's)
#   the G commit's parent (a0a81255c, this gate laid over it) -> RED: G1-G7 on every leg (GK1, GK2 green)
#   M-FG1 `_gs_tval_big` without `_gs_sfld_big`           -> G3
#   M-FG2 `_gs_sres_big` without it                       -> G4
#   M-FG3 `_gs_sfld_big` without the 8-byte test          -> GK2
#   the review fix's parent (e1b687818, this gate laid over it) -> RED: G8-G17 on every leg (GK3, GK4 green)
#   M-FG4 `_gs_recv_sid` without the `*S` local / global arm -> G8
#   M-FG5 `_gs_recv_call` without the known `&f` arm     -> G10
#   M-FG6 `_gs_recv_wrap` without the stepped pointer    -> G15
#   M-FG7 `_gs_recv_pnm` reading no local                -> G14
#   M-FG8 `_gs_recv_dot` typing an operand too           -> GK4 (withdrawn 2026-12-21: see below)
# mutant: M-FS1 src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "                _spd_flit(S, ps, t0, lfn);" => "" -> "F9b "
# mutant: M-FS2 src/frontend/parse/decl/struct_copy.cyr _spd_decl "{ return _spd_fdecl(S, sid, start, ann); }" => "{ return 0; }" -> "F9a "
# mutant: M-FS3 src/frontend/parse/decl/struct_copy.cyr _gci_init "    if (_spd_gzf(S, dgv, gps, dnoff) == 1) { return 1; }" => "" -> "F4 "
# mutant: M-FS4 src/frontend/parse/decl/struct_copy.cyr _psv_rvn "        if (_psv_rvf(S, ti, e, sid) == 1) { return 1; }" => "" -> "F7 "
# mutant: M-FS5 src/frontend/parse/decl/struct_copy.cyr _sfv_org "        if (_hl_pchain(S, a, d) > 0) { if (_hl_cp == 1) { return 0; } }" => "" -> "F2 "
# mutant: M-FS6 src/frontend/parse/decl/struct_copy.cyr _sfv_nm "    if (_hl_amp_sid(S, noff) <= 0) { return 0; }\n    return 1;" => "    return 0;" -> "F8a "
# mutant: M-FS7 src/frontend/parse/decl/struct_copy.cyr _sfv_hd "        if (n >= 0) { return _sfv_nm(S, TOKVAL(S, n)); }\n        return 0;" => "        if (n >= 0) { return _sfv_nm(S, TOKVAL(S, n)); }" -> "F7 "
# mutant: M-FS8 src/frontend/parse/decl/struct_copy.cyr _sfv_take "{ _fn_local_addr = 1; }" => "{ _fn_local_addr = 0; }" -> "F3t "
# mutant: M-FS9 src/frontend/parse/decl/struct_copy.cyr _spd_pvf "    SPSC(S, ps);" => "" -> "F5 "
# mutant: M-FS10 src/frontend/parse/decl/struct_copy.cyr _spd_flit "    if (_sfv_org(S, a, pe) == 2) { return _sfv_tmp_err(S, a, pe, ps, fnm); }" => "" -> "F9b "
# mutant: M-FS11 src/frontend/parse/decl/struct_copy.cyr _sfv_tmp_err "    if (GINFN(S) != 1) { return 0; }" => "" -> "F9h "
# mutant: M-FS12 src/frontend/parse/decl/struct_copy.cyr _spd_fdecl "        _ptr_refd_ti = ann;" => "" -> "F9a "
# mutant: M-FS13 src/frontend/parse/decl/struct_copy.cyr _psv_rv_pn "    if (_psv_rvse > n) { return _sfv_pspan(S, n, _psv_rvse); }" => "" -> "F8a "
# mutant: M-FS14 src/frontend/parse/decl/struct_copy.cyr _spd_fdecl "    if (t != sid) { return _agg_span_err(S, 0 - sid, 0 - t, TOKVAL(S, ann - 2), a, pe, TOKVAL(S, pe - 1)); }" => "    if (t != sid) { return 0; }" -> "F10a "
# mutant: M-FS15 src/frontend/parse/decl/struct_copy.cyr _psv_rvf "        if (_rcv_big(S, t) == 0) { return 0; }" => "" -> "FK2 "
# mutant: M-FS16 src/frontend/parse/decl/struct_copy.cyr _sfv_slot "    if (_sfv_ty(S, a, pe) != sid) { return 0; }" => "    if (_sfv_ty(S, a, pe) <= 0) { return 0; }" -> "FK1 "
# mutant: M-FS17 src/frontend/parse/decl/struct_copy.cyr _sfv_rret "    _fld_addr_ra(S, _fsc_fidx, _fsc_fsid, _fsc_foff, 0 - 1);" => "" -> "F7 "
# mutant: M-FS18 src/frontend/parse/decl/struct_lit.cyr EMIT_STRUCT_FIELD_W "{ if (_spd_flx(S, ps, t0) == 0) {" => "{ if (0 == 0) {" -> "F11 "
# mutant: M-FS19 src/frontend/parse/decl/gvar.cyr _var_value "        if (_spd_pvf(S, ann, ps) == 1) { return 0; }" => "" -> "F5 "
# mutant: M-FS20 src/frontend/parse/decl/struct_copy.cyr _sfv_take "    _fla_want = a;\n" => "" -> "F1 "
# mutant: M-FT1 src/frontend/parse/fn/call_agg.cyr _refuse_toplevel_struct_call "    _tn_once(S, ti);" => "" -> "T1 "
# mutant: M-FE1 src/frontend/parse/deref_store.cyr _dsr_lit "{ if (_dsr_isv == 1) { return 0; } }" => "{ return 0; }" -> "E1 "
# mutant: M-FE2 src/frontend/parse/deref_store.cyr _dsr_lit "{ if (_dsr_isv == 1) { return 0; } }" => "{ }" -> "EK3 "
# mutant: M-FG1 src/frontend/parse/decl/handle.cyr _gs_tval_big "    if (_gs_sfld_big(S, fi, j, _gs_expr_end(S, j)) == 1) { return 1; }" => "" -> "G3 "
# mutant: M-FG2 src/frontend/parse/fn/generic.cyr _gs_sres_big "    if (_gs_sfld_big(S, fi, j, e) == 1) { return 1; }" => "" -> "G4 "
# mutant: M-FG3 src/frontend/parse/decl/handle.cyr _gs_sfld_big "{ return _rcv_big(S, _gs_sfld_sid(S, fi, j, e)); }" => "{ return _gs_sfld_sid(S, fi, j, e) > 0; }" -> "GK2 "
# mutant: M-FG4 src/frontend/parse/fn/generic.cyr _gs_recv_sid "    if (sid == 0) { sid = _gs_recv_pnm(S, a, r); }" => "" -> "G8 "
# mutant: M-FG5 src/frontend/parse/fn/generic.cyr _gs_recv_call "    if (kf >= 0) { return _gs_recv_kf(S, kf); }" => "" -> "G10 "
# mutant: M-FG6 src/frontend/parse/fn/def.cyr _gs_recv_wrap "        if (s > 0) { return s; }\n    }" => "    }" -> "G15 "
# mutant: M-FG7 src/frontend/parse/fn/generic.cyr _gs_recv_pnm "    if (TOKTYP(S, d + 1) != 49) { return 0; }" => "    return 0;" -> "G14 "
# M-FG8 (`_gs_recv_dot` typing an operand too -> GK4) was withdrawn by the dstub lane (2026-12-21): an operator's left
# operand is read by `_gs_opd_sid`, which takes a `*S` for a word first (struct_result_type_refused.sh M-SWB1 -> SWBK1),
# so the test went from `_gs_recv_sid`, and `_gs_recv_pnm` types the name wherever it is asked. `_gs_recv_dot` still
# guards `_gs_recv_wrap`'s stepped-pointer arm (src/frontend/parse/fn/def.cyr), where its always-1 mutant SURVIVES AS AN
# EQUIVALENT ONE (the dstub review, 2026-12-21): the one wrap that arm meets not before a `.` is an operator's left
# operand, `(p + 1) + x`, which `_gs_opd_sid` answers as a word (a plain `*S` stepped) before it asks the wrap; for a
# `Str` or a dyn the judge counts no operator result (`_rcv_big`), and a tuple's name starts with `(`: no operator fn
# is its.
# was: M-FG8 src/frontend/parse/fn/generic.cyr _gs_recv_dot "    if (TOKTYP(S, k) == 41) { return 1; }\n    return 0;" => "    return 1;" -> "GK4 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=struct_field_ptr_slot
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

echo "=== F (a34): a struct-typed field value into a *S slot of its own S is the field's address ==="
printf '%s\n' 'struct P3 { x; y; z; }' 'struct O { s: P3; k; }' 'struct W { p: *P3; n; }' 'var GO: O = O { 7, 8, 9, 1 };' \
  'fn rp(): *P3 { return GO.s; }' 'fn main(): i64 { var w: W = W { GO.s, 1 }; return rp(); }' 'syscall(60, main());' > "$T/F0.cyr"
# the twin: rp's `return &GO;` (`&GO + offsetof(O, s)`, s the first field) — the same code, so GO's layout
sed 's/^fn rp(): \*P3 { return GO.s; }$/fn rp(): *O { return \&GO; }/' "$T/F0.cyr" > "$T/F0t.cyr"
rows=$((rows + 1))
for leg in $(legs); do
    [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
    compile "$leg" F0
    if [ "$crc" -ne 0 ] || [ ! -s "$T/F0.$leg" ] || grep -qE '^(error|warning)' "$T/F0.$leg.err"; then
        bad "F0 ($leg): rc $crc or a diagnostic: $(grep -E '^(error|warning)' "$T/F0.$leg.err" | head -1 || true)"; continue; fi
    compile "$leg" F0t
    if [ "$crc" -ne 0 ] || [ ! -s "$T/F0t.$leg" ]; then bad "F0 ($leg): its twin did not build"; continue; fi
    execute "$leg" F0t
    want=$got
    execute "$leg" F0
    if [ "$got" = "$want" ]; then ok "F0 the repro verbatim: rp() is &GO + offsetof(O, s) (exit $got, its low byte; GO.s's first word 7 before) ($leg)"
    else bad "F0 ($leg): exit $got, want (&GO + offsetof(O, s)) & 255 = $want"; fi
done
sed 's/return rp(); }$/return rp().y + w.p.z; }/' "$T/F0.cyr" > "$T/F0b.cyr"
runs F0b 17 "the repro's twin: rp().y + w.p.z is 8 + 9 (139 before)"
FH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct P1 { v; }
struct O { s: P3; k; q: P2; m: P1; }
struct O1 { s: P1; k; }
struct W { p: *P3; n; }
struct W2 { n; p: *P3; }
struct V { w: W2; k; }
struct W1 { p: *P1; n; }
struct WW { o: O; j; }
struct WP { o: *O; j; }
var GO: O = O { 7, 8, 9, 1, 5, 6, 3 };
var GWW: WW = WW { 1, 2, 3, 4, 5, 6, 7, 8 };
fn ida(s: *P3): *P3 { return s; }
fn gs(): *P3 { return &GO + offsetof(O, s); }
fn mk(): O { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return l; }
fn gpo(): *O { return &GO; }
fn rawq(): *P3 { return alloc(24); }
'
fsrc() { printf '%s%s\nsyscall(60, main());\n' "$FH" "$2" > "$T/$1.cyr"; }
# frow <name> <line:col> <fragment> <fns> <what>: the fns from line 22, then a `main` that calls none of them
frow() {
    printf '%s%s\nfn main(): i64 { return 0; }\nsyscall(60, main());\n' "$FH" "$4" > "$T/$1.cyr"
    refused "$1" "$2: $3" "$5"
}
fsrc F1 'fn main(): i64 {
    var s = gs();
    var w: W = W { GO.s, 1 };
    var wn: W = W { n: 1, p: GO.s };
    var wp: W = W { ((GO.s)), 1 };
    var wh: W = W { (GO).s, 1 };
    var v: V = V { 1, GO.s, 2 };
    var ww: W = W { GWW.o.s, 1 };
    return (w.p == s) + (wn.p == s) + (wp.p == s) + (wh.p == s) + (v.w.p == s) + (ww.p == &GWW + offsetof(WW, o) + offsetof(O, s)) + w.p.y + v.w.p.z + 19;
}'
runs F1 42 "W { GO.s, 1 }, named, ((GO.s)), (GO).s, a nested leaf V { 1, GO.s, 2 }, GWW.o.s: the field's address (its first word before)"
fsrc F2 'fn eo(o: *O): i64 { var w: W = W { o.s, 1 }; return (w.p == gs()) * 10 + w.p.y; }
fn main(): i64 {
    alloc_init();
    var wo: W = W { gpo().s, 1 };
    var wp: WP = WP { &GO, 0 };
    var wf: W = W { wp.o.s, 1 };
    var q: O = alloc(sizeof(O));
    q.s.y = 8;
    var wq: W = W { q.s, 1 };
    return eo(&GO) + (wo.p == gs()) * 10 + (wf.p == gs()) * 5 + (wq.p == q) * 9 + wq.p.y - 8;
}'
runs F2 42 "through a pointer: o.s of a *O, gpo().s of a : *O call, wp.o.s of a *O field, q.s of a handle"
fsrc F3 'fn ev(o: O): i64 { var w: W = W { o.s, 1 }; var h: *P3 = o.s; o.s.y = 30; return (w.p == &o + offsetof(O, s)) + (h == w.p) + w.p.y + h.y; }
fn e1(o: O1): i64 { var w: W1 = W1 { o.s, 1 }; var h: *P1 = o.s; o.s.v = 7; return w.p.v + h.v; }
fn tl(): i64 { var l: O1 = O1 { 3, 4 }; var w: W1 = W1 { l.s, 1 }; l.s.v = 42; return w.p.v; }
fn main(): i64 {
    var l: O = O { 1, 2, 3, 4, 5, 6, 7 };
    var w: W = W { l.s, 1 };
    var h: *P3 = l.s;
    l.s.y = 5;
    var m: O1 = O1 { 3, 4 };
    return (w.p == &l + offsetof(O, s)) + (h == w.p) + w.p.y + (ev(l) == 62) + (e1(m) == 14) + (tl() == 42) + l.s.y + 27;
}'
runs F3 42 "a frame's field in its own frame: a local's, a 24-byte and an 8-byte by-value parameter's, the element and the declaration; a tight frame"
fsrc F3t 'fn tg(p: *P1): i64 { var a: i64[4]; a[0] = 91; a[1] = 92; a[2] = 93; a[3] = 94; return p.v + a[0] + a[1] + a[2] + a[3] - 370; }
fn tc(n: i64): i64 { var l: O1 = O1 { n, 4 }; var h: *P1 = l.s; return tg(h); }
fn te(n: i64): i64 { var l: O1 = O1 { n, 4 }; var w: W1 = W1 { l.s, 1 }; return tg(w.p); }
fn main(): i64 { return tc(20) + te(22); }'
runs F3t 42 "a frame's field passed on from a tail position: the frame outlives the call (no jmp)"
printf '%s%s\n' "$FH" 'var GW: W = W { GO.s, 1 };
var GWN: W = W { n: 2, p: (GB.s) };
var GH: *P3 = GO.s;
var GHB: *P3 = (GB.s);
var GB: O = O { 4, 5, 6, 7, 8, 9, 10 };
fn main(): i64 { return (GW.p == gs()) + (GWN.p == &GB) + (GH == gs()) + (GHB == &GB) + GW.p.y + GHB.z + 24; }
syscall(60, main());' > "$T/F4.cyr"
runs F4 42 "the declaration zone: W { GO.s, 1 }, the named W { n: 2, p: (GB.s) }, var GH: *P3 = GO.s;, (GB.s) of a global declared below"
printf '%s%s\n' "$FH" 'alloc_init();
var GW3: W = W { GO.s, 1 };
var GH3: *P3 = ((GO.s));
syscall(60, (GW3.p == gs()) * 20 + (GH3 == gs()) * 13 + GW3.p.x + GH3.x - 5);' > "$T/F4b.cyr"
runs F4b 42 "top level after a statement: W { GO.s, 1 } and var GH3: *P3 = ((GO.s));"
printf '%s%s\n' "$FH" 'var GK1: *P3 = fncall0(&gpo).s;
var GK2: *P3 = callptr(&gpo).s;
var GKW: W = W { fncall0(&gpo).s, 1 };
var GKN: W = W { n: 2, p: (callptr(&gpo).s) };
fn main(): i64 { var s = gs(); return (GK1 == s) * 10 + (GK2 == s) * 10 + (GKW.p == s) * 10 + (GKN.p == s) * 12 + GK1.y - GKN.p.x - 1; }
syscall(60, main());' > "$T/F4c.cyr"
runs F4c 42 "the declaration zone: a known &f call's field, fncall0(&gpo).s / callptr(&gpo).s, the declaration and the element (the first word before, the declaration silently)"
printf '%s%s\n' "$FH" 'alloc_init();
var GK1: *P3 = fncall0(&gpo).s;
var GK2: *P3 = callptr(&gpo).s;
var GKW: W = W { fncall0(&gpo).s, 1 };
var GKN: W = W { n: 2, p: (callptr(&gpo).s) };
syscall(60, (GK1 == gs()) * 10 + (GK2 == gs()) * 10 + (GKW.p == gs()) * 10 + (GKN.p == gs()) * 12 + GK1.y - GKN.p.x - 1);' > "$T/F4d.cyr"
runs F4d 42 "top level after a statement: the same four (the declaration warned and took the first word, the element silently)"
fsrc F5 'fn dr(o: *O): *P3 { var h: *P3 = o.s; return h; }
fn main(): i64 {
    var s = gs();
    var h: *P3 = GO.s;
    var h2: *P3 = (GO.s);
    var h4: *P3 = GWW.o.s;
    var h5: *P3 = gpo().s;
    var h6: *P3 = (GO).s;
    return (h == s) + (h2 == s) + (dr(&GO) == s) + (h4 == &GWW + offsetof(WW, o) + offsetof(O, s)) + (h5 == s) + (h6 == s) + h.y + h6.z + 19;
}'
runs F5 42 "var h: *P3 = GO.s;, (GO.s), o.s of a *O, GWW.o.s, gpo().s, (GO).s: the address, no warning (it warned and took the first word)"
fsrc F6 'struct Box<T> { p: *T; n; }
#inline
fn eli(): i64 { var w: W = W { GO.s, 1 }; return (w.p == gs()) * 10 + w.p.z; }
fn eg<T>(o: *O): i64 { var b: Box<T> = Box<T> { o.s, 1 }; return (b.p == gs()) * 10 + 1; }
fn main(): i64 { var b: Box<P3> = Box<P3> { GO.s, 1 }; return (b.p == gs()) + eli() + eg<P3>(&GO) + b.p.y + 3; }'
runs F6 42 "a generic struct's *T at T = P3 (Box<P3> { GO.s, 1 }), an #inline fn's element, a generic's Box<T> { o.s, 1 } at T = P3"
fsrc F7 'fn r0(): *P3 { return GO.s; }
fn r1(): *P3 { return ((GO.s)); }
fn ro(o: *O): *P3 { return o.s; }
fn rw(w: *WW): *P3 { return w.o.s; }
fn rg(): *P3 { return gpo().s; }
fn rd(p: *O): *P3 { return (*p).s; }
fn rh(): *P3 { return (GO).s; }
#inline
fn ri(): *P3 { return GO.s; }
fn rgt<T>(o: *O): *T { return o.s; }
fn rgc<T>(x: T): *P3 { return GO.s; }
impl O { fn sp(self): *P3 { return self.s; } fn sq(self: *O): *P3 { return self.s; } }
fn rf(): *P3 { return fncall0(&gpo).s; }
fn rc(): *P3 { return callptr(&gpo).s; }
fn main(): i64 {
    var s = gs();
    return (r0() == s) + (r1() == s) + (ro(&GO) == s) + (rw(&GWW) == &GWW + offsetof(WW, o) + offsetof(O, s)) + (rg() == s) + (rd(&GO) == s) + (rh() == s) + (ri() == s) + (rgt<P3>(&GO) == s) + (rgc(1) == s) + (GO.sp() == s) + (GO.sq() == s) + (rf() == s) + (rc() == s) + r0().y + ri().z + 11;
}'
runs F7 42 "return GO.s;, ((GO.s)), o.s, w.o.s, gpo().s, (*p).s, (GO).s, fncall0(&gpo).s, callptr(&gpo).s, an #inline fn's, a generic's *T at T = P3 and its *P3, a method's self.s: the address (the first word before)"
MD="from a fn returning *P3 - it lives in this frame and would dangle (return a handle: var q: P3 = alloc(sizeof(P3)); q ="
frow F8a 22:61 "cannot return the inline P3 'l.s' $MD l.s;)" 'fn rl(): *P3 { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return l.s; }' "return l.s; of a frame local's field, refused as would-dangle (it compiled: the first word)"
frow F8b 22:27 "cannot return the inline P3 'o.s' $MD o.s;)" 'fn rv(o: O): *P3 { return o.s; }' "return o.s; of a by-value parameter's"
frow F8c 22:62 "cannot return the inline P3 'l.s' $MD l.s;)" 'fn rl(): *P3 { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return (l.s); }' "return (l.s);"
frow F8d 22:28 "cannot return the inline P1 'o.s' from a fn returning *P1 - it lives in this frame and would dangle (return a handle: var q: P1 = alloc(sizeof(P1)); q = o.s;)" 'fn r1(o: O1): *P1 { return o.s; }' "an 8-byte by-value parameter's field into a *P1"
frow F8e 22:61 "cannot return the inline P3 '(*(&l)).s' $MD (*(&l)).s;)" 'fn rl(): *P3 { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return (*(&l)).s; }' "return (*(&l)).s; (*(&l) is l)"
frow F8f 22:39 "cannot return the inline P3 'self.s' $MD self.s;)" 'impl O { fn sp(self: O): *P3 { return self.s; } }' "a by-value self: O's field"
frow F8g 22:66 "cannot return the inline P3 'w.o.s' $MD w.o.s;)" 'fn rw(): *P3 { var w: WW = WW { 1, 2, 3, 4, 5, 6, 7, 8 }; return w.o.s; }' "a local's nested field w.o.s"
fsrc F8h '#inline
fn ri(): *P3 { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return l.s; }
fn rgv<T>(o: WW): *T { return o.o.s; }
fn main(): i64 { return ri().y + ri().z + rgv<P3>(GWW).y + rgv<P3>(GWW).z; }'
rows=$((rows + 1))
for leg in $(legs); do
    compile "$leg" F8h
    n=$(grep -c '^error' "$T/F8h.$leg.err" || true)
    if [ "$crc" -ne 0 ] && [ "$n" -eq 2 ] && grep -qF "23:61: cannot return the inline P3 'l.s' $MD l.s;)" "$T/F8h.$leg.err" \
       && grep -qF "24:31: cannot return the inline P3 'o.o.s' $MD o.o.s;)" "$T/F8h.$leg.err" && [ ! -s "$T/F8h.$leg" ]; then
        ok "F8h an #inline fn's (replayed twice) and a generic's instance at T = P3 (called twice): each once ($leg)"
    else bad "F8h ($leg): rc $crc, $n error lines (want 2, each once): $(grep '^error' "$T/F8h.$leg.err" | head -3 | tr '\n' ' ')"; fi
done
TF="a field of the temporary result of"
fsrc F9a 'fn main(): i64 { var h: *P3 = mk().s; return 0; }'
refused F9a "22:31: cannot initialise 'h: *P3' from 'mk().s', $TF 'mk()' - store it in a variable and take its field" "var h: *P3 = mk().s; refused, no warning (it warned and took the first word)"
fsrc F9b 'fn main(): i64 { var w: W = W { mk().s, 1 }; return 0; }'
refused F9b "22:33: cannot initialise 'p: *P3' from 'mk().s', $TF 'mk()' - store it in a variable and take its field" "W { mk().s, 1 } (it compiled: the first word)"
frow F9c 22:23 "cannot return 'mk().s' from a fn returning *P3 - $TF 'mk()' would dangle (return a handle: var q: P3 = alloc(sizeof(P3)); q = mk().s;)" 'fn rm(): *P3 { return mk().s; }' "return mk().s;"
fsrc F9d 'impl O { fn dup(self): O { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return l; } }
fn main(): i64 { var h: *P3 = GO.dup().s; return 0; }'
refused F9d "23:31: cannot initialise 'h: *P3' from 'GO.dup().s', $TF 'GO.dup()'" "a method's result: var h: *P3 = GO.dup().s;"
frow F9e 22:23 "cannot return '(mk()).s' from a fn returning *P3 - $TF 'mk()' would dangle" 'fn re(): *P3 { return (mk()).s; }' "return (mk()).s; (a head in parentheses)"
printf '%s%s\n' "$FH" 'alloc_init();
var GH: *P3 = mk().s;
syscall(60, 0);' > "$T/F9f.cyr"
refused F9f "23:15: 'mk' returns a struct by value, and a struct result needs storage in a fn's frame" "top level after a statement: the call's own refusal is the one error"
FD='impl O { fn dup(self): O { var l: O = O { 1, 2, 3, 4, 5, 6, 7 }; return l; } }'
printf '%s%s\n%s\n' "$FH" "$FD" 'var GW: W = W { GO.dup().s, 1 };
syscall(60, 0);' > "$T/F9h.cyr"
refused F9h "23:20: 'O.dup' returns a struct by value, and a struct result needs storage in a fn's frame" "the zone's W { GO.dup().s, 1 }: the method's own refusal is the one error"
printf '%s%s\n%s\n' "$FH" "$FD" 'alloc_init();
var GH: *P3 = GO.dup().s;
syscall(60, 0);' > "$T/F9i.cyr"
refused F9i "24:18: 'O.dup' returns a struct by value, and a struct result needs storage in a fn's frame" "top level after a statement: var GH: *P3 = GO.dup().s; one error"
fsrc F9g 'struct Box<T> { p: *T; n; }
fn mkw(): WW { var l: WW = WW { 1, 2, 3, 4, 5, 6, 7, 8 }; return l; }
fn main(): i64 { var b: Box<P3> = Box<P3> { mkw().o.s, 1 }; return 0; }'
refused F9g "24:45: cannot initialise 'p: *P3' from 'mkw().o.s', $TF 'mkw()'" "a generic struct's *T element of a nested field mkw().o.s"
fsrc F10a 'fn main(): i64 { var h: *P3 = GO.q; return 0; }'
refused F10a "22:35: cannot copy 'GO.q' into a variable of a different struct/vector type: 'h'" "var h: *P3 = GO.q; of a P2 field refused in D17's words (it warned and took the first word)"
fsrc F10b 'fn main(): i64 { var h: *P3 = GO.m; return 0; }'
refused F10b "22:35: cannot copy 'GO.m' into a variable of a different struct/vector type: 'h'" "an 8-byte P1 field, as D17 refuses an 8-byte name"
printf '%s%s\n' "$FH" 'var GH: *P3 = GO.q;
fn main(): i64 { return 0; }
syscall(60, main());' > "$T/F10c.cyr"
refused F10c "22:15: cannot copy 'GO.q' into a variable of a different struct/vector type: 'GH'" "the declaration zone's var GH: *P3 = GO.q;"
VX="which is the struct 'P2', from 'rp', which returns '*P3' - return it from a fn returning '*P2', or bind a field"
frow F10d 22:23 "cannot return 'GO.q', $VX" 'fn rp(): *P3 { return GO.q; }' "return GO.q; of a P2 field from a fn returning *P3 (its first word before)"
frow F10e 22:23 "cannot return 'GO.s', which is the struct 'P3', from 'rp', which returns '*u8'" 'fn rp(): *u8 { return GO.s; }' "into a *u8"
frow F10f 22:24 "cannot return 'GO.s', which is the struct 'P3', from 'rp', which returns '**P3'" 'fn rp(): **P3 { return GO.s; }' "into a **P3"
frow F10g 22:31 "cannot return 'GO.s', which is the struct 'P3', from 'rgc', which returns '*P2'" 'fn rgc<T>(x: T): *P2 { return GO.s; }' "a generic's base with a concrete *P2 (judged there)"
fsrc F11 'struct ON { k; s: P3; }
struct WN { o: *ON; j; }
fn idn(s: *P3): *P3 { return s; }
fn g0(): *ON { return 0; }
fn dn(o: *ON): i64 {
    var h: *P3 = o.s;
    var w: W = W { o.s, 1 };
    var wn: W = W { n: 1, p: ((*o).s) };
    var b = 8;
    return (h == b) + (w.p == b) + (wn.p == b) + (h == idn(o.s)) * 2;
}
fn main(): i64 {
    var wp: WN = WN { 0, 0 };
    var h: *P3 = wp.o.s;
    var w: W = W { g0().s, 1 };
    return dn(0) * 6 + (h == 8) * 6 + (w.p == 8) * 6;
}'
runs F11 42 "a null *ON head (offsetof(ON, s) 8): var h: *P3 = o.s;, W { o.s, 1 }, ((*o).s), a null field's wp.o.s, a null call's g0().s - the offset, as ida(o.s) (SIGSEGV before: the first word was loaded)"
printf '%s%s\n' "$FH" 'struct ON { k; s: P3; }
var GPN: *ON = 0;
var GHN: *P3 = GPN.s;
var GWN: W = W { GPN.s, 1 };
var GHD: *P3 = (*GPN).s;
var GZ = 1;
GZ = 2;
var GHN2: *P3 = GPN.s;
var GWN2: W = W { n: 3, p: (GPN.s) };
syscall(60, (GHN == 8) * 8 + (GWN.p == 8) * 8 + (GHD == 8) * 8 + (GHN2 == 8) * 9 + (GWN2.p == 8) * 9);' > "$T/F11b.cyr"
runs F11b 42 "a null *ON global's GPN.s / (*GPN).s / W { GPN.s, 1 } in the zone and after a statement: the offset (SIGSEGV at start-up before)"
fsrc FK1 'fn main(): i64 { var w: W = W { GO.q, 1 }; return 0; }'
refused FK1 "22:33: cannot assign 'p: *P3' from 'GO.q', which is the struct 'P2' - store it through a '*P2' or bind a field" "kept: W { GO.q, 1 } refused in _dsr_lit's words (a regression row)"
fsrc FK2 'fn r(): *P3 { return GO.m; }
fn main(): i64 { var w: W = W { GO.m, 1 }; return (w.p == 3) * 20 + (r() == 3) * 22; }'
runs FK2 42 "kept: an 8-byte field of another struct keeps its word in a *P3 element and a *P3 return (a regression row)"
fsrc FK3 'fn main(): i64 { var h: *P3 = &GO.s; return 0; }'
refused FK3 "22:34: the address of a field is not taken - write \`&GO + offsetof(O, s)\`" "kept: &GO.s stays refused with 6.7.13's D3 (b) hint (a regression row)"
fsrc FK4 'var GX: *P3 = 0;
fn ap(h: *P3): i64 { var h0 = h; h = GO.s; return (h == h0) * 2 + h.y - 8; }
fn main(): i64 {
    alloc_init();
    var h: *P3 = rawq();
    var h0 = h;
    h = GO.s;
    var h1: *P3 = rawq();
    var h10 = h1;
    h1 = (GO.s);
    var w: W = W { rawq(), 1 };
    var w0 = w.p;
    w.p = GO.s;
    var pw: *W = &w;
    pw.p = GWW.o.s;
    GX = rawq();
    var g0 = GX;
    GX = GO.s;
    var hp: *P3 = rawq();
    var hp0 = hp;
    var pp: **P3 = &hp;
    *pp = GO.s;
    return (h == h0) * 5 + (h1 == h10) * 5 + (w.p == w0) * 5 + (GX == g0) * 5 + (hp == hp0) * 5 + ap(rawq()) * 3 + h.y + w.p.x + 2;
}'
runs FK4 42 "kept: an assignment (h = GO.s, a parameter, h = (GO.s), w.p = GO.s, pw.p = GWW.o.s, GX = GO.s, *pp = GO.s) copies into the pointee, as h = GL does (a regression row)"
fsrc FK5 'fn main(): i64 { return (ida(GO.s) == gs()) * 30 + ida(mk().s).y + ida(mk().s).z * 3; }'
runs FK5 41 "kept: the argument ida(GO.s) is the address, ida(mk().s) the call's temporary (it lives through the call; a regression row)"
fsrc FK6 'fn ru() { return GO.s; }
fn main(): i64 { return ru() * 6; }'
runs FK6 42 "kept: an untyped fn's return GO.s; is the first word (a regression row)"
frow FK6b 22:23 "a struct value cannot be returned as i64 - 'GO.s' is the struct 'P3'" 'fn ri(): i64 { return GO.s; }' "kept: an i64 fn's return GO.s; is 6.7.17's D111 refusal (a regression row)"
rows=$((rows + 1))
if "$CC" --syntax-only < "$T/F8a.cyr" > /dev/null 2> "$T/FK7a.err" && ! grep -q '^error' "$T/FK7a.err" \
   && "$CC" --syntax-only < "$T/F9a.cyr" > /dev/null 2> "$T/FK7b.err" && ! grep -q '^error' "$T/FK7b.err"; then
    ok "FK7 --syntax-only does not judge the frame's return nor the temporary (a regression row)"
else bad "FK7 --syntax-only refused the F8a / F9a source: $(grep '^error' "$T/FK7a.err" "$T/FK7b.err" | head -1 || true)"; fi
fsrc FK8 'struct OS { t: Str; k; }
struct WS { p: *Str; n; }
fn rs(o: *OS): *Str { return o.t; }
fn main(): i64 { alloc_init(); var o: OS = OS { 0, 1 }; o.t = str_from("ab"); var w: WS = WS { o.t, 1 }; var h: *Str = o.t; return str_len(w.p) * 10 + str_len(h) * 10 + str_len(rs(&o)); }'
runs FK8 42 "kept: a Str field (a handle) into a *Str element, declaration and return is its handle (6.7.16's D19 / D20; a regression row)"
tcyr FA tests/tcyr/crossos/struct_field_ptr_slot.tcyr

echo "=== T (met): a top-level literal's struct call element over 16 B is refused once, at the call ==="
TS="'mk' returns a struct by value, and a struct result needs storage in a fn's frame"
printf '%s%s\n' "$FH" 'struct WX { n; m; }
var GX: WX = WX { mk(), 1 };
fn main(): i64 { return 0; }
syscall(60, main());' > "$T/T1.cyr"
refused T1 "23:19: $TS" "WX { mk(), 1 } into an i64 field: the call's refusal alone (D16's followed it)"
printf '%s%s\n' "$FH" 'struct WQ { p: *P2; n; }
var a = 1;
var GQ: WQ = WQ { n: 1, p: (mk()) };
syscall(60, 0);' > "$T/T2.cyr"
refused T2 "24:29: $TS" "after a statement, WQ { n: 1, p: (mk()) } into another struct's *P2: the call's refusal alone"

echo "=== E (met): a struct call result into a literal's *S element of its own struct is refused, as D14 refuses it ==="
EH="$FH"'struct Box<T> { p: *T; n; }
struct WQ2 { p: *P2; n; }
var GL: P3 = P3 { 7, 8, 9 };
fn mkp3(): P3 { var l: P3 = P3 { 1, 2, 3 }; return l; }
fn mkq(): P2 { var l: P2 = P2 { 4, 5 }; return l; }
fn mk1(): P1 { var l: P1 = P1 { 3 }; return l; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x, a.y + b.y, a.z + b.z }; return r; }
impl P3 { fn dup(self): P3 { var r: P3 = P3 { self.x, self.y, self.z }; return r; } }
'
esrc() { printf '%s%s\nsyscall(60, main());\n' "$EH" "$2" > "$T/$1.cyr"; }
DS="- store it through a '*P3' or bind a field"
esrc E1 'fn main(): i64 { var w: W = W { mkp3(), 1 }; return 0; }'
refused E1 "30:33: cannot assign 'p: *P3' from 'mkp3', which returns the struct 'P3' $DS" "W { mkp3(), 1 } of its own struct (it stored the first word)"
esrc E2 'fn main(): i64 { var w: W = W { n: 1, p: (mkp3()) }; return 0; }'
refused E2 "30:43: cannot assign 'p: *P3' from 'mkp3', which returns the struct 'P3' $DS" "the named W { n: 1, p: (mkp3()) }"
esrc E3 'fn main(): i64 { var w: W = W { GL.dup(), 1 }; var w2: W = W { GL + GL, 1 }; return 0; }'
rows=$((rows + 1))
for leg in $(legs); do
    compile "$leg" E3
    n=$(grep -c '^error' "$T/E3.$leg.err" || true)
    if [ "$crc" -ne 0 ] && [ "$n" -eq 2 ] && grep -qF "30:33: cannot assign 'p: *P3' from 'P3.dup', which returns the struct 'P3' $DS" "$T/E3.$leg.err" \
       && grep -qF "30:64: cannot assign 'p: *P3' from 'P3_add', which returns the struct 'P3' $DS" "$T/E3.$leg.err" && [ ! -s "$T/E3.$leg" ]; then
        ok "E3 a method's W { GL.dup(), 1 } and an operator's W { GL + GL, 1 }: each refused ($leg)"
    else bad "E3 ($leg): rc $crc, $n error lines (want 2): $(grep '^error' "$T/E3.$leg.err" | head -2 | tr '\n' ' ')"; fi
done
esrc E4 'fn main(): i64 { var v: V = V { 1, mkp3(), 2 }; return 0; }'
refused E4 "30:36: cannot assign 'p: *P3' from 'mkp3', which returns the struct 'P3' $DS" "a nested leaf V { 1, mkp3(), 2 }"
esrc E5 'fn main(): i64 { var b: Box<P3> = Box<P3> { mkp3(), 1 }; return 0; }'
refused E5 "30:45: cannot assign 'p: *P3' from 'mkp3', which returns the struct 'P3' $DS" "a generic struct's *T at T = P3"
esrc E6 'fn main(): i64 { var w: WQ2 = WQ2 { mkq(), 1 }; return 0; }'
refused E6 "30:37: cannot assign 'p: *P2' from 'mkq', which returns the struct 'P2' - store it through a '*P2' or bind a field" "a 16-byte result (rax:rdx) into its own *P2"
printf '%s%s%s\n' 'include "lib/fnptr.cyr"
' "$EH" 'fn main(): i64 { var w: W = W { fncall0(&mkp3), 1 }; return 0; }
syscall(60, main());' > "$T/E7.cyr"
refused E7 "31:33: cannot assign 'p: *P3' from 'mkp3', which returns the struct 'P3' $DS" "fncall0(&mkp3), a known &f call's"
esrc EK1 'struct W1b { p: *P1; n; }
fn main(): i64 { var w: W1b = W1b { mk1(), 1 }; return (w.p == 3) * 42; }'
runs EK1 42 "kept: an 8-byte result keeps its word in a *P1 element, as D14 keeps it (a regression row)"
esrc EK2 'fn main(): i64 { alloc_init(); var w: W = W { rawq(), 1 }; var w0 = w.p; w.p = mkp3(); return (w.p == w0) * 36 + w.p.x + w.p.y + w.p.z; }'
runs EK2 42 "kept: w.p = mkp3(); copies into the pointee (6.7.17's D14; a regression row)"
esrc EK3 'var GWL: W = W { GL, 1 };
fn ev(q: P3): i64 { var w: W = W { q, 1 }; return (w.p == &q) * 10 + w.p.z; }
fn main(): i64 {
    var l: P3 = P3 { 1, 2, 3 };
    var w: W = W { GL, 1 };
    var wn: W = W { n: 1, p: (GL) };
    var wl: W = W { l, 1 };
    var v: V = V { 1, GL, 2 };
    var b: Box<P3> = Box<P3> { GL, 1 };
    return (w.p == &GL) + (wn.p == &GL) + (wl.p == &l) + (v.w.p == &GL) + (b.p == &GL) + (GWL.p == &GL) + ev(GL) + w.p.y + wl.p.z + 6;
}'
runs EK3 42 "kept: a struct VALUE of P3 into its own *P3 element is a33's address, never D16's refusal: W { GL, 1 }, named (GL), a local's, a by-value parameter's, a nested leaf, Box<P3> { GL, 1 }, the zone's (a regression row)"

echo "=== G (met): the D1 stub scan reads a struct-typed field of a concrete struct as a struct value ==="
GH="$FH"'struct Bx<T> { v: T; n; }
'
gsrc() { printf '%s%s\nsyscall(60, main());\n' "$GH" "$2" > "$T/$1.cyr"; }
NI="has no i64 (or other scalar) instance: it uses its type parameter as a struct"
gsrc G1 'fn dg<T>(x: T): i64 { var h: *T = GO.s; return h; }
fn main(): i64 { return dg<i64>(1); }'
refused G1 "24:33: generic 'dg' $NI" "var h: *T = GO.s; at T = i64 (it took the field's first word)"
gsrc G2 'fn dg<T>(x: T): i64 { var y: T = GO.s; return y; }
fn main(): i64 { return dg<i64>(1); }'
refused G2 "24:33: generic 'dg' $NI" "var y: T = GO.s; at T = i64"
gsrc G3 'fn rg<T>(o: *O): *T { return o.s; }
fn main(): i64 { var h: *i64 = rg<i64>(&GO); return h; }'
refused G3 "24:40: generic 'rg' $NI" "return o.s; through a *T return at T = i64"
gsrc G4 'fn rg<T>(o: *O): T { return o.s; }
fn main(): i64 { return rg<i64>(&GO); }'
refused G4 "24:33: generic 'rg' $NI" "return o.s; through a : T return at T = i64"
gsrc G5 'fn rw<T>(w: *WW): *T { return w.o.s; }
fn rc<T>(x: T): *T { return gpo().s; }
fn main(): i64 { var h: *i64 = rw<i64>(&GWW); var k: *i64 = rc(5); return h + k; }'
rows=$((rows + 1))
for leg in $(legs); do
    compile "$leg" G5
    n=$(grep -c '^error' "$T/G5.$leg.err" || true)
    if [ "$crc" -ne 0 ] && [ "$n" -eq 2 ] && grep -qF "25:40: generic 'rw' $NI" "$T/G5.$leg.err" \
       && grep -qF "25:64: generic 'rc' $NI" "$T/G5.$leg.err" && [ ! -s "$T/G5.$leg" ]; then
        ok "G5 return w.o.s; and return gpo().s; through a *T at T = i64: both refused ($leg)"
    else bad "G5 ($leg): rc $crc, $n error lines (want 2): $(grep '^error' "$T/G5.$leg.err" | head -2 | tr '\n' ' ')"; fi
done
gsrc G6 'fn bl<T>(x: T): i64 { var b: Bx<T> = Bx<T> { GO.s, 1 }; return b.n; }
fn main(): i64 { return bl<i64>(1); }'
refused G6 "24:33: generic 'bl' $NI" "a generic struct's T element Bx<T> { GO.s, 1 } at T = i64"
gsrc G7 'fn dg<T>(o: *O): i64 { var h: *T = o.s; return (h == gs()) * 42; }
fn main(): i64 { return dg<P3>(&GO); }'
runs G7 42 "a generic only called at T = P3: var h: *T = o.s; is the field's address, no warning at its base (it warned)"
gsrc GK1 'fn gv<T>(b: *Bx<T>): T { return b.v; }
fn main(): i64 { var b: Bx<i64> = Bx<i64> { 40, 2 }; return gv<i64>(&b) + b.n; }'
runs GK1 42 "kept: a T-typed field b.v of a *Bx<T> through : T is no stub (a regression row)"
gsrc GK2 'fn g1<T>(x: T): T { return GO.m; }
fn main(): i64 { return g1<i64>(1) * 14; }'
runs GK2 42 "kept: an 8-byte field (GO.m, a P1) through : T keeps its word at T = i64 (a regression row)"
GX='var GP: *O = &GO;
var GQ: P3 = P3 { 7, 8, 9 };
var GPQ: *P3 = &GQ;
impl P3 { fn dup(self): P3 { var t: P3 = *self; return t; } }
impl O { fn sv(self): P3 { var t: P3 = self.s; return t; } }
'
# gx <name> <generic> <what>: the generic on line 28 after GX, then a main calling it at T = i64 (line 29); refused there
gx() {
    printf '%s%s%s\nfn main(): i64 { var a = rg<i64>(); return 0; }\nsyscall(60, main());\n' "$GH" "$GX" "$2" > "$T/$1.cyr"
    refused "$1" "29:34: generic 'rg' $NI" "$3"
}
gx G8 'fn rg<T>(): T { return GP.s; }' "return GP.s; (GP a *O global) through : T at T = i64 (the field's first word before, silently)"
gx G9 'fn rg<T>(): T { return (*GP).s; }' "return (*GP).s; (a dereference head)"
gx G10 'fn rg<T>(): T { return fncall0(&gpo).s; }' "return fncall0(&gpo).s; (a known &f call's field)"
gx G11 'fn rg<T>(): *T { return callptr(&gpo).s; }' "return callptr(&gpo).s; through a *T"
gx G12 'fn rg<T>(): i64 { var b: Bx<T> = Bx<T> { GP.s, 1 }; return b.n; }' "Bx<T> { GP.s, 1 } at T = i64"
gx G13 'fn rg<T>(): T { return GPQ.dup(); }' "return GPQ.dup(); (GPQ a *P3 global: the method's P3 result)"
gx G14 'fn rg<T>(): T { var lp: *O = &GO; return lp.s; }' "return lp.s; of a var lp: *O local"
gx G15 'fn rg<T>(): T { return (GP + 0).s; }' "return (GP + 0).s; (a *O stepped)"
gx G16 'fn rg<T>(): T { return fncall0(&gpo).sv(); }' "return fncall0(&gpo).sv(); (a known &f call's method)"
gx G17 'fn rg<T>(): *T { var y: *T = ((*GP)).s; return y; }' "var y: *T = ((*GP)).s; (a wrapped dereference)"
printf '%s%s%s\n' "$GH" "$GX" 'fn r1<T>(): T { return GP.s; }
fn r2<T>(): T { return (*GP).s; }
fn r3<T>(): T { return fncall0(&gpo).s; }
fn r4<T>(): *T { return callptr(&gpo).s; }
fn r5<T>(): i64 { var b: Bx<T> = Bx<T> { GP.s, 1 }; return b.v.y; }
fn r6<T>(): T { return GPQ.dup(); }
fn r7<T>(): T { var lp: *O = &GO; return lp.s; }
fn r8<T>(): T { return (GP + 0).s; }
fn r9<T>(): T { return fncall0(&gpo).sv(); }
fn main(): i64 {
    var t = r1<P3>().y + r2<P3>().y + r3<P3>().y + r4<P3>().y + r5<P3>() + r6<P3>().y + r7<P3>().y + r8<P3>().y;
    return t + r9<P3>().y - 30;
}
syscall(60, main());' > "$T/GK3.cyr"
runs GK3 42 "kept: each of G8-G16's generics at T = P3 is the struct (or its address through *T), as before"
printf '%s%s%s\n' "$GH" "$GX" 'fn O_add(a: O, b: O): O { var t: O = O { 1, 2, 3, 4, 5, 6, 7 }; return t; }
fn k1<T>(): T { var y: T = GP + 1; return y - GP; }
fn k2<T>(): T { return GP.m; }
fn k3<T>(): T { var lp: *O = &GO; return lp.k + fncall0(&gpo).k + (GP + 0).k; }
fn main(): i64 { return k1<i64>() + k2<i64>() + k3<i64>() - 20; }
syscall(60, main());' > "$T/GK4.cyr"
runs GK4 42 "kept: at T = i64 a *O global stepped as an operand (GP + 1, no dispatch), an 8-byte field (GP.m) and word fields through a *O local, a known &f call and a stepped pointer stay words"

FLOOR=82
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: a struct-typed field value into a *S slot of its own S is its address, a frame's return and a temporary's refused (a34); a top-level literal's struct call is refused once; a struct call into a *S element of its own struct is refused; the D1 stub reads a struct-typed field"
