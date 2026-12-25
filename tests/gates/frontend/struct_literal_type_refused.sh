#!/bin/sh
# Gate: a struct LITERAL is type-checked at its head and at each nested struct field (6.6.12).
#
# THE DEFECTS (measured at 6.6.11, x86_64 Linux):
#
#   R1  A GENERIC struct literal, `Box<Pt> { p, 5 }` / `Box<i64> { 7, 5 }`, failed at every head —
#       PARSE_VAR, PARSE_GVAR_REG's lookahead and the EMIT_GVAR_INITS replay each committed only on
#       `Name {` — with "undefined variable 'Box'". Now `_lit_head` resolves `<args>` to the
#       INSTANCE with `_gen_ann_sid`, the annotation's own resolver, so `var b: Box<Pt> =
#       Box<i64> { .. }` is a mismatch and refused by name, in a fn, in the leading declaration
#       block (which never compared a literal with its annotation at all — `var G: Pt = Q { .. }`
#       compiled) and after the first top-level statement.
#   R1b A nested struct field never took a struct VALUE (`Box { p, 5 }`: "unexpected '}'"). It
#       does now, and a struct value of ANOTHER type is refused by name — a local, a global, a
#       field, a free call, a method — not stored as a word. At top level a 9-16 B call has no frame
#       to land in and is refused by name, like `var G: Pt = mkp();` — and that refusal is the only
#       error: the refused value is the whole nested field, not a leaf the walk descends past.
#
#   D12 (6.7.14, the user's decision D12 (a), 2026-10-16: "No: one named error") A struct literal anywhere but a
#       declaration's whole initializer — an assignment's right side (`G = P { 5 };`, a local, at top level), an
#       argument, an operand, a nested literal element, `return` in every size class, a statement `P { 5 };`,
#       and a generic head `Box<i64> { .. }` in each — was "undefined variable 'P'" (a statement "expected '='")
#       and a cascade of two to five more errors (`return` of a 9-16 B struct: its by-name message, then
#       three). Now ONE error at the name: "a struct literal is an initializer: declare `var t: P = P { .. };`
#       and assign or pass t", the `{ .. }` (and a `.f` / `.m(..)` after it) stepped so nothing cascades, once
#       per token in a generic / #inline replay, under --syntax-only too. And the wrap is transparent:
#       `var q: P = (P { 5, 6 });` (any depth, a fn, either zone) IS the initializer, byte-identical to the
#       unwrapped form; it was "undefined variable 'P'" + "expected ')'" (the run-time values are pinned by
#       tests/tcyr/crossos/struct_literal_wrapped_initializer.tcyr on every target).
#       (issues/archived/2026-10-11-struct-literal-outside-var-initializer-misdiagnosed.md)
#
#   DT  (6.8.4, the user's D5, 2026-12-25) A declared type that is no struct agrees with no struct literal: `var x: i64 =
#       Foo { 1, 2, 3 };` compiled, and x was a Foo (`x.b` read 2), whatever the type and wherever the declaration stood.
#       ONE error at the literal: "a struct literal cannot initialize 'x' - its declared type is not a struct: declare it
#       as 'Foo'". Every type in a fn, in the declaration zone and after the first statement (DT), every place a
#       declaration can stand and every form of the literal (DP), what follows the refusal (DU), and what stays: no type, the
#       struct's own, a type parameter's, a type refused already or unknown to --syntax-only (DK).
#       (issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md, row 3)
#
# Refusal rows are checked on the MESSAGE (and that no binary was written), so a row cannot pass
# on an unrelated syntax error. Acceptance rows are checked against the exit code AND a CONTROL
# that builds the same value field by field.
#
# MUTATION LEDGER (6.6.12, each mutant rebuilt from the fixed tree with the one change):
#   base 6.6.11 build/cycc                          -> RED, 19 of 20: R1-R3/R10 "undefined variable
#                                                      'GBx'", R4-R9 R5c "unexpected '}'", R5b R5d
#                                                      a refusal then "unexpected '}'", R5e
#                                                      "undefined variable 'GBx'", R12 compiled,
#                                                      every acceptance X. (R11, the non-generic
#                                                      head, was already compared by 6.6.5's
#                                                      PARSE_VAR check; it pins the shared helper.)
#   `_lit_ann_check` returns 0                      -> RED R1 R2 R3 R11 R12
#   `_lit_head` returns 0 on `<`                    -> RED R1 R2 R3 R10 A1 A2 A3
#   `_spi_nested` skips its type test (descends)    -> RED R4 R6 R7 R8 R9 R10
#   `_spi_call` never refuses at top level          -> RED R5 R5e
# (6.6.12 review) A top-level refusal was followed by an invented "unexpected '}'": the refused
# value was carried as a scalar LEAF and the walk descended into the nested field, one value short.
#   `_spi_call` returns 2 after a refusal (was 4)   -> RED R5 R5b R5e
#   `_spi_expr`'s `t == -1` returns 2 (was 4)       -> RED R5c
#   `_spi_refused` returns 0                        -> RED R5d
#   6.6.12 B02 as first committed (d00d0d1c)        -> RED R5 R5b R5c R5d R5e
# (The LAYOUT half of the fix — real offsets, recursion — is pinned by the crossos tcyrs
# struct_field_value_copy.tcyr and generic_struct_inference.tcyr, not here.)
#   real tree                                       -> GREEN
# (6.7.14, D12; each mutant built from the fixed tree with the one change)
#   base: the 6.7.14 frontend lane before it        -> RED, 33 of 40 D12 rows: every S row but the two
#     (cb75b8b7)                                       controls S17 S22 (the old "undefined variable 'P'"
#                                                      / "expected '='" + its cascade), W1-W7 ("undefined
#                                                      variable 'P'", "expected ')'"); green: S17 S22, the
#                                                      guide's shapes C1-C3 and X (the tree's own cross
#                                                      compilers)
#   `_slit_stray` returns 0 (the factor's arm off)  -> RED S1-S7 S9-S16 S18-S20 (S8 is `_slit_ret`'s,
#                                                      S21 `_slit_stmt`'s)
#   `_slit_wrap_k` returns 0 (no wrap)              -> RED W1-W7
#   `_refuse_pair_return` without its `_slit_at`    -> RED S6 S12b S20 (the 9-16 B message first)
#   `_slit_ret` returns -1                          -> RED S8 (the > 16 B message + "unexpected ';'")
#   `_slit_tail` returns at once                    -> RED S11 ("expected ';', got '.'" after it)
#   `_slit_err` without `_tn_once`                  -> RED S14 S15 (one error per instance / replay)
#   `_slit_whole` returns 0                         -> RED S5 S5b S5d (the walk carries it as a first leaf:
#                                                      "unexpected '}'")
#   `_slit_open` takes no `<..>` (`P {` only)       -> RED S20 S21 (the generic head: "undefined variable
#                                                      'Box'" + four)
#   `_slit_stmt` returns 0                          -> RED S21 ("expected '=', got '{'" + three)
# (6.7.15, the unclosed wrap; each mutant built from the fixed tree with the one change, measured)
#   `_slit_open_wrap` returns 0 (the 6.7.14 arm)    -> RED WU1-WU6b (the initializer rule first, then the
#                                                      `)`); green: the controls WU7 WU8
#   `_slit_open_wrap` without its `;` test          -> RED WU7 (the operand's literal refusal dropped)
#   `_slit_decl_eq` always 1 (any `=`)              -> RED WU8 (the assignment's literal refusal dropped)
# (6.7.15, D1 (a): the commas; each mutant built from the fixed tree with the one change, measured)
#   the lane's previous compiler (d1777d5f3)        -> RED CM1-CM12 (each compiled, CM8b "unexpected '}'"); CT1-CT4 green
#   `_slit_sep` without its error (the comma        -> RED CM1-CM12
#     optional again)
#   `_slit_sep` without its `;` exception           -> RED CT4 (an unclosed literal named a missing `,`)
#   `_slit_sep` without its `)` exception           -> this gate green; tests/gates/frontend/tuple_checked.sh RED (a tuple
#                                                      literal shares the element store: its last element's `)`)
# (6.7.16, the tuple wording; measured)
#   `_tup_elems` without its `_slit_tup` (the 6.7.15 -> RED TU1-TU5 TU8 (the struct literal's wording); TU6 TU7 green
#     wording)
#
# mutant: word_unasked src/frontend/parse/decl/gvar.cyr _lit_ann_check "{ return _lit_ann_word(S); }" => "{ return 0; }" -> "DT i64 fn"
# mutant: vector_let_through src/frontend/parse/decl/gvar.cyr _lit_ann_check "if (pscale >= 0 || pscale <= 0 - 2048) {" => "if (pscale <= 0 - 2048) { return 0; } if (pscale >= 0) {" -> "DT f64v2 fn"
# mutant: untyped_refused src/frontend/parse/decl/gvar.cyr _lit_ann_word "if (eq == 0 || TOKTYP(S, a + 2) != 49) { return 0; }" => "if (TOKTYP(S, a + 2) != 49) { ERR(S); return 0; }" -> "DK1 "
# mutant: said_after_the_type src/frontend/parse/decl/gvar.cyr _lit_ann_word "if (_ann_said(S, a, eq + 1) == 1) { return 0; }" => "" -> "DK9 "
# mutant: uses_reported src/frontend/parse/decl/gvar.cyr _lit_ann_word "return _ann_refd_mark(S, TOKVAL(S, a - 2));" => "return 0;" -> "DU1 "
# mutant: slice_word_unknown src/frontend/parse/decl/gvar.cyr _lit_ann_open "if (sl == 1) { return 0; }" => "" -> "DT slice<u8> fn"
# mutant: parameter_judged src/frontend/parse/decl/gvar.cyr _lit_ann_open "if (_tn_resolve(S, nm) == 0) { return 1; }" => "if (_tn_resolve(S, nm) == 0) { return _syntax_only; }" -> "DK6 "
# mutant: unknown_judged src/frontend/parse/decl/gvar.cyr _lit_ann_open "if (_tn_resolve(S, nm) == 0) { return 1; }" => "if (_tn_resolve(S, nm) == 0) { return 1 - _syntax_only; }" -> "DK8 "
# mutant: own_name_unread src/frontend/parse/decl/gvar.cyr _lit_ann_open "return STREQ(S, nm, lit);" => "return 0;" -> "DK3 "
# mutant: own_name_wrapped src/frontend/parse/decl/gvar.cyr _lit_ann_word "while (TOKTYP(S, l) == 10) { l = l + 1; }" => "" -> "DK3b "
# mutant: said_at_the_cursor src/frontend/parse/decl/gvar.cyr _lit_ann_word "    STI(S, l);" => "" -> "DT *F8 fn"
# mutant: said_per_instance src/frontend/parse/decl/gvar.cyr _lit_ann_err "_err_once(S, noff * 8 + 7)" => "_err_once(S, _err_n * 8 + 7)" -> "DP7 "
# mutant: local_unbound src/frontend/parse/decl/struct_lit.cyr _STRUCT_LIT_LOCAL "    _ann_refd_bind_l(S, named);" => "" -> "DU4 "
# mutant: global_unbound src/frontend/parse/decl/struct_lit.cyr PARSE_STRUCT_INIT "    _ann_refd_bind_g(S, vcnt);" => "" -> "DU5 "
# mutant: field_of_it_unread src/frontend/parse/decl/gvar.cyr _lit_ann_word "if (e == 41 || e == 28 || _cex_binop(e) == 1) { return 0; }" => "" -> "DU8 "
# mutant: read_keeps_silent src/frontend/parse/decl/gvar.cyr _lit_ann_word "    _unp_syn = 1;" => "" -> "DP6b "
#
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT

ML="struct literal type does not match the declared type of this variable"
MF="into a struct field of a different struct type"
MT="a struct result needs storage in a fn's frame"
pass=0; fail=0; nrefuse=0; naccept=0

refuse() {  # $1 label  $2 expected message  $3 source  [$4 = only: it must be the ONE error]
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    nerr=$(grep -c '^error' "$D/r.err" 2>/dev/null || true)
    if grep -q "$2" "$D/r.err" 2>/dev/null; then
        if [ -s "$D/r.bin" ]; then
            printf '  FAIL: %-40s reported but still emitted a binary\n' "$1"; fail=$((fail+1))
        elif [ "${4:-}" = only ] && [ "$nerr" != 1 ]; then
            printf '  FAIL: %-40s refused, then %s invented error(s): %s\n' "$1" "$((nerr-1))" \
                "$(grep '^error' "$D/r.err" | sed -n 2p)"
            fail=$((fail+1))
        else
            printf '  ok(refused): %-34s\n' "$1"; pass=$((pass+1))
        fi
    else
        printf '  FAIL: %-40s not refused (rc=%s, first line: %s)\n' \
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
        printf '  FAIL: %-40s CONTROL gave %s, want %s — the expectation is wrong\n' "$1" "$ctl" "$3"
        fail=$((fail+1)); return
    fi
    if [ "$got" = "$3" ]; then
        printf '  ok(accepted): %-33s exit=%s (control %s)\n' "$1" "$got" "$ctl"; pass=$((pass+1))
    else
        printf '  FAIL: %-40s exit=%s, want %s (control %s)\n' "$1" "$got" "$3" "$ctl"
        fail=$((fail+1))
    fi
}

T='struct Pt { x; y; }
struct Q { a; b; c; }
struct Box { v: Pt; n; }
struct Big { a; b; c; }
struct BB { k; w: Big; }
struct BQ { k; q: Q; }
struct GBx<T> { v: T; n; }
fn mkpt(a): Pt { var p: Pt; p.x = a; p.y = a + 1; return p; }
fn mkq(a): Q { var p: Q; p.a = a; p.b = a; p.c = a; return p; }
impl Q { fn tw(self): Q { var r: Q; r.a = 1; r.b = 2; r.c = 3; return r; } }
'

# ── R1: the literal head against its annotation ──────────────────────────────────────────────────
refuse "R1 fn: GBx<Pt> = GBx<i64>{..}" "$ML" "$T"'fn f(): i64 { var r: GBx<Pt> = GBx<i64> { 1, 2 }; return r.n; }
syscall(60, f());
'
refuse "R2 lead: GBx<Pt> = GBx<i64>{..}" "$ML" "$T"'var G: GBx<Pt> = GBx<i64> { 1, 2 };
syscall(60, G.n);
'
refuse "R3 after a stmt: GBx<Pt> = GBx<i64>{..}" "$ML" "$T"'var z = 1;
syscall(60, z - 1);
var G: GBx<Pt> = GBx<i64> { 1, 2 };
syscall(60, G.n);
'
refuse "R11 fn: GBx<Pt> = GBx{..} (the base)" "$ML" "$T"'fn f(): i64 { var r: GBx<Pt> = GBx { 1, 2, 3 }; return r.n; }
syscall(60, f());
'
refuse "R12 lead: var G: Pt = Q{..}" "$ML" "$T"'var G: Pt = Q { 1, 2, 3 };
syscall(60, G.x);
'

# ── R1b: a struct value of another type for a nested struct field ─────────────────────────────────
refuse "R4 a local Q into Box.v" "$MF" "$T"'fn f(): i64 { var q: Q; q.a = 1; var b = Box { q, 5 }; return b.n; }
syscall(60, f());
'
refuse "R6 a global Q into Box.v" "$MF" "$T"'var GQ = Q { 1, 2, 3 };
var G = Box { GQ, 5 };
syscall(60, G.n);
'
refuse "R7 a method's Q into Box.v" "$MF" "$T"'fn f(): i64 { var q: Q; var b = Box { q.tw(), 5 }; return b.n; }
syscall(60, f());
'
refuse "R8 a Q field into Box.v" "$MF" "$T"'fn f(): i64 { var bq: BQ; bq.k = 1; var b = Box { bq.q, 5 }; return b.n; }
syscall(60, f());
'
refuse "R9 a call's Q into Box.v" "$MF" "$T"'fn f(): i64 { var b = Box { mkq(1), 5 }; return b.n; }
syscall(60, f());
'
refuse "R10 a generic literal: GBx<Pt>{q, 1}" "$MF" "$T"'fn f(): i64 { var q: Q; var b = GBx<Pt> { q, 1 }; return b.n; }
syscall(60, f());
'
# R13 (6.7.17): a DEREFERENCE of a `*Q` is a Q value (6.7.10's decision 6) — refused by name as the name `q` is, the
# one error; it was a word carried into Box.v's first leaf (`*pq` of a 24-byte Q: then "missing struct field"). The
# copy of the right type is A5 and tests/tcyr/crossos/struct_literal_deref_element.tcyr. Mutation (2026-10-22, CYCC=
# the compiler before the fix): RED R13 R13b ("missing struct field in initializer") A5 (no binary).
refuse "R13 a dereference *pq (a *Q) into Box.v" "cannot copy '\*pq' into a struct field of a different struct type: 'v'" "$T"'fn f(): i64 { var q: Q; var pq: *Q = &q; var b = Box { *pq, 5 }; return b.n; }
syscall(60, f());
' only
refuse "R13b top level: Box { (*GQP), 5 }" "cannot copy '\*GQP' into a struct field of a different struct type: 'v'" "$T"'var GQ = Q { 1, 2, 3 };
var GQP: *Q = &GQ;
var G = Box { (*GQP), 5 };
syscall(60, G.n);
' only
# R14 / R14b (6.7.17, met in the finish pass): a literal with elements PAST its last field is ONE error — `Pt { 1, 2, 3, 4 }`
# in a fn was "expected '}', got number 3" and then "unexpected ';'" and "return outside a fn body": the close took the
# `3` for its `}`, the declaration the `,` for its `;`, and the literal's own `}` closed the fn (one element too many
# happened to land on the `}`). After a refused element the same two followed (R14b). Measured (2026-10-22): the
# integration's compiler (CYCC) -> RED R14 R14b (3 error lines each).
refuse "R14 Pt { 1, 2, 3, 4 } in a fn" "expected '}', got number 3" "$T"'fn f(): i64 { var p = Pt { 1, 2, 3, 4 }; return p.x; }
syscall(60, f());
' only
refuse "R14b Box { q, 1, 2, 3 }: a refusal, then extras" "cannot copy 'q' into a struct field of a different struct type: 'v'" "$T"'fn f(): i64 { var q: Q; var b = Box { q, 1, 2, 3 }; return b.n; }
syscall(60, f());
' only
# ZS (6.7.22): a ZERO-SIZE field (`struct ZE { }`) takes no element. It parsed the next element as its own and carried it
# on unchecked, so an element past the last field was dropped (ZS1), a non-bool went into a bool (ZS2, and nested ZS3),
# and a struct of another type was named against the empty field (ZS4 names the field it reaches). The accepted shapes
# are tests/tcyr/crossos/struct_literal_zero_size_field.tcyr. Measured (2026-12-18, CYCC= the compiler before the fix):
# RED ZS1 ZS2 ZS3 (they built) ZS4 (the wrong field).
ZT='struct ZE { }
struct ZQ { a; b; c; }
struct ZP { x; y; }
struct ZB { e: ZE; b: bool; }
'
refuse "ZS1 an element past a zero-size field" "expected '}', got number 5" "$ZT"'struct ZH { e: ZE; }
fn f(): i64 { var h = ZH { 5 }; return 0; }
syscall(60, f());
' only
refuse "ZS2 a non-bool after a zero-size field" "cannot store a value that is not a bool into bool field 'b'" "$ZT"'fn f(): i64 { var h = ZB { 5 }; return 0; }
syscall(60, f());
' only
refuse "ZS3 the same nested, carried" "cannot store a value that is not a bool into bool field 'b'" "$ZT"'struct ZH { o: ZB; k; }
fn f(): i64 { var h = ZH { 5, 6 }; return 0; }
syscall(60, f());
' only
refuse "ZS4 another struct after a zero-size field" "cannot copy 'q' into a struct field of a different struct type: 'p'" "$ZT"'struct ZH { e: ZE; p: ZP; }
fn f(): i64 { var q: ZQ; var h = ZH { q }; return 0; }
syscall(60, f());
' only
refuse "ZS5 a field with bytes after the zero-size one, missing" "missing struct field in initializer" "$ZT"'struct ZH { k; e: ZE; m; }
fn f(): i64 { var h = ZH { 5 }; return 0; }
syscall(60, f());
' only
refuse "ZS6 another zero-size struct's value, nested" "cannot copy 'f0' into a struct field of a different struct type: 's'" "$ZT"'struct ZF { }
struct ZS { e: ZE; k; }
struct ZH { s: ZS; n; }
fn f(): i64 { var f0: ZF; var h = ZH { f0, 5, 6 }; return 0; }
syscall(60, f());
' only
# The top-level refusal is the ONLY error: the refused value is taken as the whole nested field, not
# descended into (which reported the values it was then short as "unexpected '}'").
T5="$T"'fn mkbig(a): Big { var p: Big; p.a = a; p.b = a + 1; p.c = a + 2; return p; }
impl Pt { fn tw(self): Pt { var r: Pt; r.x = 1; r.y = 2; return r; } }
impl Big { fn tw(self): Big { var r: Big; r.a = 1; return r; } }
var P0 = Pt { 1, 2 };
var B0 = Big { 1, 2, 3 };
'
refuse "R5 top level: Box { mkpt(1), 5 }" "$MT" "$T5"'var G = Box { mkpt(1), 5 };
syscall(60, G.n);
' only
refuse "R5b top level, > 16 B: BB { 9, mkbig(1) }" "$MT" "$T5"'var G = BB { 9, mkbig(1) };
syscall(60, G.k);
' only
refuse "R5c top level, a method: Box { P0.tw(), 5 }" "$MT" "$T5"'var G = Box { P0.tw(), 5 };
syscall(60, G.n);
' only
refuse "R5d top level, > 16 B method: BB { 9, B0.tw() }" "$MT" "$T5"'var G = BB { 9, B0.tw() };
syscall(60, G.k);
' only
refuse "R5e after a stmt: GBx<Pt> { mkpt(1), 5 }" "$MT" "$T5"'var z = 1;
syscall(60, z - 1);
var G = GBx<Pt> { mkpt(1), 5 };
syscall(60, G.n);
' only

# ── acceptance: the same shapes with the right types ─────────────────────────────────────────────
accept "A1 fn: var b: GBx<Pt> = GBx<Pt>{p, 5}" "$T"'fn f(): i64 { var p: Pt; p.x = 1; p.y = 2; var b: GBx<Pt> = GBx<Pt> { p, 5 }; return b.n + b.v.x * 10 + b.v.y * 100; }
syscall(60, f());
' 215 "$T"'fn f(): i64 { var b: GBx<Pt>; b.v.x = 1; b.v.y = 2; b.n = 5; return b.n + b.v.x * 10 + b.v.y * 100; }
syscall(60, f());
'
accept "A2 lead: var G: GBx<Pt> = GBx<Pt>{1, 2, 5}" "$T"'var G: GBx<Pt> = GBx<Pt> { 1, 2, 5 };
syscall(60, G.n + G.v.x * 10 + G.v.y * 100);
' 215 "$T"'fn f(): i64 { var b: GBx<Pt>; b.v.x = 1; b.v.y = 2; b.n = 5; return b.n + b.v.x * 10 + b.v.y * 100; }
syscall(60, f());
'
accept "A3 after a stmt: GBx<i64>{7, 5}" "$T"'var z = 0;
syscall(1, 1, "", z);
var G = GBx<i64> { 7, 5 };
syscall(60, G.v + G.n * 10);
' 57 "$T"'fn f(): i64 { var b: GBx<i64>; b.v = 7; b.n = 5; return b.v + b.n * 10; }
syscall(60, f());
'
accept "A5 fn: Box { *pp, 5 } copies *pp (6.7.17)" "$T"'fn f(): i64 { var p: Pt; p.x = 2; p.y = 3; var pp: *Pt = &p; var b = Box { *pp, 5 }; p.x = 9; return b.n + b.v.x * 10 + b.v.y * 20; }
syscall(60, f());
' 85 "$T"'fn f(): i64 { var b: Box; b.v.x = 2; b.v.y = 3; b.n = 5; return b.n + b.v.x * 10 + b.v.y * 20; }
syscall(60, f());
'
accept "A4 fn: Box { mkpt(2), 5 }" "$T"'fn f(): i64 { var b = Box { mkpt(2), 5 }; return b.n + b.v.x * 10 + b.v.y * 20; }
syscall(60, f());
' 85 "$T"'fn f(): i64 { var b: Box; b.v.x = 2; b.v.y = 3; b.n = 5; return b.n + b.v.x * 10 + b.v.y * 20; }
syscall(60, f());
'

# ── D12 (6.7.14): a struct literal outside an initializer is ONE named error ────────────────────────
# exact1 LABEL SOURCE EXPECTED-ERROR-LINES [compiler-args]: the compile refuses (no binary) and its `error`
# lines are EXACTLY the expected ones (a `warning` line counts too: none may be added).
MS='a struct literal is an initializer: declare `var t: P = P { .. };` and assign or pass t'
exact1() {
    printf '%s' "$2" > "$D/e.cyr"
    rc=0
    cat "$D/e.cyr" | "$CC" ${4:-} > "$D/e.bin" 2>"$D/e.err" || rc=$?
    nrefuse=$((nrefuse+1))
    grep -E '^(error|warning)' "$D/e.err" > "$D/e.got" || true
    printf '%s\n' "$3" > "$D/e.want"
    if [ "$rc" = 0 ] && [ -s "$D/e.bin" ] && [ "${4:-}" != --syntax-only ]; then
        printf '  FAIL: %-40s compiled (rc 0)\n' "$1"; fail=$((fail+1))
    elif [ "$rc" = 0 ]; then
        printf '  FAIL: %-40s rc 0\n' "$1"; fail=$((fail+1))
    elif cmp -s "$D/e.got" "$D/e.want"; then
        printf '  ok(one error): %-32s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-40s got:\n' "$1"; sed 's/^/        /' "$D/e.got"
        printf '        want:\n'; sed 's/^/        /' "$D/e.want"
        fail=$((fail+1))
    fi
}
# same LABEL SRC-A SRC-B: both compile and the binaries are byte-identical (the wrap is transparent).
same() {
    naccept=$((naccept+1))
    printf '%s' "$2" > "$D/s1.cyr"; printf '%s' "$3" > "$D/s2.cyr"
    r1=0; cat "$D/s1.cyr" | "$CC" > "$D/s1.bin" 2>"$D/s1.err" || r1=$?
    r2=0; cat "$D/s2.cyr" | "$CC" > "$D/s2.bin" 2>"$D/s2.err" || r2=$?
    if [ "$r1" != 0 ] || [ "$r2" != 0 ] || [ ! -s "$D/s1.bin" ]; then
        printf '  FAIL: %-40s compile rc %s / %s: %s\n' "$1" "$r1" "$r2" "$(grep -m1 '^error' "$D/s1.err" "$D/s2.err" | head -1)"
        fail=$((fail+1))
    elif cmp -s "$D/s1.bin" "$D/s2.bin"; then
        printf '  ok(identical): %-32s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-40s binaries differ\n' "$1"; fail=$((fail+1))
    fi
}

# S1 — the filed repro, verbatim.
exact1 "S1 filed repro: G = P { 5 };" 'struct P { a; }
var G: P = P { 1 };
fn run(): i64 { G = P { 5 }; return 0; }
var r = run();
syscall(60, G.a);
' "error:<source>:3:21: $MS"
P2='struct P { a; b; }
struct W { p: P; }
struct W2 { p: P; n; }
struct B3 { a; b; c; }
fn f(p: P): i64 { return p.a; }
fn g(x): i64 { return x; }
'
exact1 "S2 a local: l = P { 5, 6 };" "$P2"'fn run(): i64 { var l: P = P { 1, 2 }; l = P { 5, 6 }; return l.a; }
syscall(60, run());
' "error:<source>:7:44: $MS"
exact1 "S3 a by-value argument: f(P { 5, 6 })" "$P2"'fn run(): i64 { return f(P { 5, 6 }); }
syscall(60, run());
' "error:<source>:7:26: $MS"
exact1 "S3b an untyped argument: g(P { 5, 6 })" "$P2"'fn run(): i64 { return g(P { 5, 6 }); }
syscall(60, run());
' "error:<source>:7:26: $MS"
exact1 "S4 top level, after a statement" "$P2"'var G: P = P { 1, 2 };
var z = 1;
z = 2;
G = P { 5, 6 };
syscall(60, G.a + z);
' "error:<source>:10:5: $MS"
exact1 "S4b top level, the first statement" "$P2"'var G: P = P { 1, 2 };
G = P { 5, 6 };
syscall(60, G.a);
' "error:<source>:8:5: $MS"
exact1 "S5 a nested literal element: W { P { 2 } }" "$P2"'fn run(): i64 { var w: W = W { P { 2, 3 } }; return w.p.a; }
syscall(60, run());
' "error:<source>:7:32: $MS"
exact1 "S5c a scalar leaf's element: B3 { P { 1, 2 }, 3, 4 }" "$P2"'fn run(): i64 { var b: B3 = B3 { P { 1, 2 }, 3, 4 }; return b.b; }
syscall(60, run());
' "error:<source>:7:34: $MS"
exact1 "S5d a wrapped nested element: W { (P { 2, 3 }) }" "$P2"'fn run(): i64 { var w: W = W { (P { 2, 3 }) }; return w.p.a; }
syscall(60, run());
' "error:<source>:7:33: $MS"
exact1 "S5b a nested element, then a leaf" "$P2"'fn run(): i64 { var w: W2 = W2 { P { 2, 3 }, 4 }; return w.n; }
syscall(60, run());
' "error:<source>:7:34: $MS"
exact1 "S6 return, a 9-16 B struct" "$P2"'fn mk(): P { return P { 5, 6 }; }
fn run(): i64 { var q: P = mk(); return q.a; }
syscall(60, run());
' "error:<source>:7:21: $MS"
exact1 "S7 return, an 8 B struct" 'struct P { a; }
fn mk(): P { return P { 5 }; }
fn run(): i64 { var q: P = mk(); return q.a; }
syscall(60, run());
' "error:<source>:2:21: $MS"
exact1 "S8 return, a > 16 B struct" 'struct P { a; b; c; }
fn mk(): P { return P { 5, 6, 7 }; }
fn run(): i64 { var q: P = mk(); return q.a; }
syscall(60, run());
' "error:<source>:2:21: $MS"
exact1 "S9 an operand: 1 + P { .. }" "$P2"'fn run(): i64 { var x = 1 + P { 5, 6 }; return x; }
syscall(60, run());
' "error:<source>:7:29: $MS"
exact1 "S10 an operand in a condition" "$P2"'fn run(): i64 { if (P { 1, 2 } == 0) { return 1; } return 2; }
syscall(60, run());
' "error:<source>:7:21: $MS"
exact1 "S11 a selector after it: P { 5 }.a" "$P2"'fn run(): i64 { var y = 0; y = P { 5, 6 }.a; return y; }
syscall(60, run());
' "error:<source>:7:32: $MS"
exact1 "S12 a wrap is no initializer here: l = (..)" "$P2"'fn run(): i64 { var l: P = P { 1, 2 }; l = (P { 5, 6 }); return l.a; }
syscall(60, run());
' "error:<source>:7:45: $MS"
exact1 "S12b f((P { .. })), return (P { .. })" "$P2"'fn mk(): P { return (P { 5, 6 }); }
fn run(): i64 { return f((P { 5, 6 })); }
syscall(60, run());
' "error:<source>:7:22: $MS
error:<source>:8:27: $MS"
exact1 "S13 two statements: each its own error" "$P2"'fn run(): i64 { var l: P = P { 1, 2 }; l = P { 5, 6 }; var m: P = P { 3, 4 }; m = P { 7, 8 }; return l.a; }
syscall(60, run());
' "error:<source>:7:44: $MS
error:<source>:7:83: $MS"
exact1 "S14 a generic body: once, 3 instances" "$P2"'var G: P = P { 1, 2 };
fn gg<T>(x: T): i64 { G = P { 5, 6 }; return 0; }
fn run(): i64 { gg<i32>(1); gg<i64>(2); gg(3); return 0; }
syscall(60, run());
' "error:<source>:8:27: $MS"
exact1 "S15 an #inline body: once, 2 calls" "$P2"'var G: P = P { 1, 2 };
#inline
fn il(x): i64 { G = P { 5, 6 }; return x; }
fn run(): i64 { il(1); il(2); return 0; }
syscall(60, run());
' "error:<source>:9:21: $MS"
exact1 "S16 --syntax-only: the filed repro" 'struct P { a; }
var G: P = P { 1 };
fn run(): i64 { G = P { 5 }; return 0; }
var r = run();
syscall(60, G.a);
' "error:<source>:3:21: $MS" --syntax-only
# S17 — a name that is no struct keeps its own error (the arm needs a declared struct).
refuse "S17 control: an undefined name before {" "error:<source>:1:32: undefined variable 'Q'" 'fn run(): i64 { var x = 0; x = Q { 5 }; return x; }
syscall(60, run());
'
# S18 — the struct's own name is printed.
exact1 "S18 another struct's name: Rect" 'struct Rect { x; y; }
fn run(): i64 { var r: Rect = Rect { 1, 2 }; r = Rect { 3, 4 }; return r.x; }
syscall(60, run());
' 'error:<source>:2:50: a struct literal is an initializer: declare `var t: Rect = Rect { .. };` and assign or pass t'
# S19 — an argument of a builtin.
exact1 "S19 a builtin argument: syscall(60, P{..})" "$P2"'syscall(60, P { 5, 6 });
' "error:<source>:7:13: $MS"

# S20 — a generic literal `Box<i64> { .. }` is a struct literal too: named as written.
exact1 "S20 generic: return, assign, argument" 'struct Box<T> { v: T; w; }
fn f(b: Box<i64>): i64 { return b.v; }
fn mk(): Box<i64> { return Box<i64> { 1, 2 }; }
fn run(): i64 { var q = Box<i64> { 1, 2 }; q = Box<i64> { 3, 4 }; return f(Box<Vec<i64>> { 5, 6 }); }
syscall(60, run());
' 'error:<source>:3:28: a struct literal is an initializer: declare `var t: Box<i64> = Box<i64> { .. };` and assign or pass t
error:<source>:4:48: a struct literal is an initializer: declare `var t: Box<i64> = Box<i64> { .. };` and assign or pass t
error:<source>:4:76: a struct literal is an initializer: declare `var t: Box<Vec<i64>> = Box<Vec<i64>> { .. };` and assign or pass t'
# S21 — a statement `P { .. };` (a fn, top level, a generic head): one error each, in sync.
exact1 "S21 a statement: P { 5 }; Box<i64> { 1, 2 };" 'struct P { a; }
struct Box<T> { v: T; w; }
fn run(): i64 { P { 5 }; Box<i64> { 1, 2 }; return 0; }
P { 6 };
syscall(60, run());
' "error:<source>:3:17: $MS
"'error:<source>:3:26: a struct literal is an initializer: declare `var t: Box<i64> = Box<i64> { .. };` and assign or pass t'"
error:<source>:4:1: $MS"
# S22 — a local named like the struct keeps its statement's syntax error.
exact1 "S22 control: a local P, then P { 5 };" 'struct P { a; }
fn run(): i64 { var P = 3; P { 5 }; return 0; }
syscall(60, run());
' "error:<source>:2:30: expected '=', got '{'"

# SG (6.7.17, met reviewing the genr lane) — a struct literal argument of a GENERIC is the literal's one error too. It
# binds the generic's T to nothing, so the call became the i64 one and was refused as that: a bounded `g(P { .. })`
# "generic 'g': its type argument does not implement trait 'Show'" with a note asking for `impl Show for i64`, a stub
# `rdb(P { .. })` "has no i64 (or other scalar) instance" — naming a type the source never wrote. `_slit_arg_err`
# (parse/expr/undef.cyr) reports the literal first from the scalar-call refusals. SGK: a scalar argument keeps them.
#   the tree before the fix (4cca110c7's compiler)      -> RED 9: SG1-SG9 (the bound's / the stub's words)
#   `_slit_arg_err` without its method arm (the `(`)   -> RED 1: SG5
SGH='struct P { a; b; }
struct Bx<T> { v: T; n; }
struct K { n; }
trait Show { fn show(self): i64; }
impl Show for P { fn show(self): i64 { return self.a; } }
fn g<T: Show>(x: T): i64 { return x.show(); }
fn rdb<T>(v: T): i64 { return v.b; }
fn gb<T: Show>(b: Bx<T>): i64 { return b.n; }
fn gp<T: Show>(p: *T): i64 { return p.show(); }
fn g2<T: Show>(a, x: T): i64 { return x.show() + a; }
impl K { fn m<T: Show>(self, x: T): i64 { return x.show(); } }
'
SGM='a struct literal is an initializer: declare `var t: P = P { .. };` and assign or pass t'
exact1 "SG1 a bounded generic: g(P { 2, 4 })" "$SGH"'fn run(): i64 { return g(P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:26: $SGM"
exact1 "SG2 a stub: rdb(P { 2, 4 })" "$SGH"'fn run(): i64 { return rdb(P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:28: $SGM"
exact1 "SG3 a carrier: gb(Bx<P> { .. })" "$SGH"'fn run(): i64 { return gb(Bx<P> { 2, 4, 5 }); }
syscall(60, run());
' 'error:<source>:12:27: a struct literal is an initializer: declare `var t: Bx<P> = Bx<P> { .. };` and assign or pass t'
exact1 "SG4 through p: *T: gp(P { 2, 4 })" "$SGH"'fn run(): i64 { return gp(P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:27: $SGM"
exact1 "SG5 a generic method: k.m(P { 2, 4 })" "$SGH"'fn run(): i64 { var k = K { 1 }; return k.m(P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:45: $SGM"
exact1 "SG6 wrapped: g((P { 2, 4 }))" "$SGH"'fn run(): i64 { return g((P { 2, 4 })); }
syscall(60, run());
' "error:<source>:12:27: $SGM"
exact1 "SG7 a second argument: g2((1), P { .. })" "$SGH"'fn run(): i64 { return g2((1), P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:32: $SGM"
exact1 "SG8 named: g(x: P { 2, 4 })" "$SGH"'fn run(): i64 { return g(x: P { 2, 4 }); }
syscall(60, run());
' "error:<source>:12:29: $SGM"
exact1 "SG9 a declaration: var r = rdb(P { .. });" "$SGH"'fn run(): i64 { var r = rdb(P { 2, 4 }); return r; }
syscall(60, run());
' "error:<source>:12:29: $SGM"
exact1 "SGK a scalar argument keeps the stub's words" "$SGH"'fn run(): i64 { return rdb(5); }
syscall(60, run());
' "error:<source>:12:28: generic 'rdb' has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument"

# W — the wrap is transparent: `( .. )` around the whole literal initializer IS the initializer.
WH='struct P { a; b; }
struct Bx<T> { v: T; w; }
'
same "W1 fn: var q: P = (P { 5, 6 });" "$WH"'fn run(): i64 { var q: P = (P { 5, 6 }); return q.a; }
syscall(60, run());
' "$WH"'fn run(): i64 { var q: P = P { 5, 6 }; return q.a; }
syscall(60, run());
'
same "W2 the declaration zone" "$WH"'var G: P = (P { 5, 6 });
syscall(60, G.a + G.b);
' "$WH"'var G: P = P { 5, 6 };
syscall(60, G.a + G.b);
'
same "W3 after a statement" "$WH"'var z = 1;
z = 2;
var G: P = (P { 5, 6 });
syscall(60, G.b + z);
' "$WH"'var z = 1;
z = 2;
var G: P = P { 5, 6 };
syscall(60, G.b + z);
'
same "W4 a double wrap, unannotated" "$WH"'fn run(): i64 { var q = ((P { 5, 6 })); return q.b; }
syscall(60, run());
' "$WH"'fn run(): i64 { var q = P { 5, 6 }; return q.b; }
syscall(60, run());
'
same "W5 a generic literal" "$WH"'var G = (Bx<i64> { 7, 8 });
fn run(): i64 { var h = (Bx<i64> { 1, 2 }); return h.w + G.v; }
syscall(60, run());
' "$WH"'var G = Bx<i64> { 7, 8 };
fn run(): i64 { var h = Bx<i64> { 1, 2 }; return h.w + G.v; }
syscall(60, run());
'
same "W6 a named literal" "$WH"'var G: P = (P { b: 6, a: 5 });
fn run(): i64 { var q = ((P { b: 2, a: 1 })); return q.b + G.a; }
syscall(60, run());
' "$WH"'var G: P = P { b: 6, a: 5 };
fn run(): i64 { var q = P { b: 2, a: 1 }; return q.b + G.a; }
syscall(60, run());
'
same "W7 a kernel build (the baked image)" "$WH"'kernel;
var G: P = (P { 5, 6 });
fn kmain(): i64 { return G.a; }
var r = kmain();
' "$WH"'kernel;
var G: P = P { 5, 6 };
fn kmain(): i64 { return G.a; }
var r = kmain();
'

# WU (6.7.15) — an UNCLOSED wrap around a declaration's whole literal initializer (`var t: P = (P { 5, 6 };`) is ONE
# error, the missing `)`: the literal is the initializer the wrap was meant to hold, so the initializer rule is not
# reported first. It was "a struct literal is an initializer: ..." at the name, then "expected ')', got ';'"
# (issues/archived/2026-10-17-unclosed-wrap-around-struct-literal-initializer-names-the-literal-rule.md). Keyed on the
# declaration's `= (` and the `;` after the literal: an operand (WU7) and an assignment (WU8) keep both errors.
exact1 "WU1 filed repro: var t: P = (P { 5, 6 };" 'struct P { a; b; }
fn run(): i64 { var t: P = (P { 5, 6 }; return t.a; }
syscall(60, run());
' "error:<source>:2:39: expected ')', got ';'"
exact1 "WU2 the declaration zone" "$WH"'var G: P = (P { 5, 6 };
syscall(60, G.a);
' "error:<source>:3:23: expected ')', got ';'"
exact1 "WU3 after a statement" "$WH"'var z = 1;
z = 2;
var G: P = (P { 5, 6 };
syscall(60, G.b + z);
' "error:<source>:5:23: expected ')', got ';'"
exact1 "WU4 a double wrap, one ) short, unannotated" "$WH"'fn run(): i64 { var q = ((P { 5, 6 }); return q.b; }
syscall(60, run());
' "error:<source>:3:38: expected ')', got ';'"
exact1 "WU5 a generic literal" "$WH"'fn run(): i64 { var h: Bx<i64> = (Bx<i64> { 1, 2 }; return h.w; }
syscall(60, run());
' "error:<source>:3:51: expected ')', got ';'"
exact1 "WU6 a named literal, the zone" "$WH"'var G: P = (P { b: 6, a: 5 };
syscall(60, G.a);
' "error:<source>:3:29: expected ')', got ';'"
exact1 "WU6b --syntax-only: the filed repro" 'struct P { a; b; }
fn run(): i64 { var t: P = (P { 5, 6 }; return t.a; }
syscall(60, run());
' "error:<source>:2:39: expected ')', got ';'" --syntax-only
exact1 "WU7 control: an operand (P { .. } + 1" "$WH"'fn run(): i64 { var t = (P { 5, 6 } + 1; return 0; }
syscall(60, run());
' "error:<source>:3:26: $MS
error:<source>:3:40: expected ')', got ';'"
exact1 "WU8 control: an assignment t = (P { .. };" "$WH"'fn run(): i64 { var t: P = P { 1, 2 }; t = (P { 5, 6 }; return t.a; }
syscall(60, run());
' "error:<source>:3:45: $MS
error:<source>:3:55: expected ')', got ';'"

# CM (6.7.15, the user's decision D1 (a), 2026-10-18) — a struct literal's elements are separated by commas: a missing
# one is ONE error at the second element, "expected ',' between struct literal elements", positional and named, in a
# fn, after the first statement, in the declaration zone (the bake declines it, so the replay's store reports it; a
# kernel build too), a nested struct's leaves and a nested whole value, a generic literal, a generic fn's body (once),
# --syntax-only. Each compiled, the values where the commas put them (the filed repro exited 6)
# (issues/archived/2026-10-16-struct-literal-elements-need-no-comma.md). Controls: commas, and a trailing comma `P { 1, 2, }` /
# `P { a: 1, b: 2, }`, build byte-identical to the plain form (CT1-CT3); W1-W7 above unchanged.
MC="expected ',' between struct literal elements"
CH='struct P { a; b; }
struct Pt { x; y; }
struct R { o: Pt; w; }
struct Box<T> { v: T; w; }
'
exact1 "CM1 filed repro: P { b: 1 a: 2 }, P { 3 4 }" 'struct P { a; b; }
fn f(): i64 {
    var p = P { b: 1 a: 2 };
    var q = P { 3 4 };
    return p.a + q.b;
}
syscall(60, f());
' "error:<source>:3:22: $MC
error:<source>:4:19: $MC"
exact1 "CM2 fn: positional" "$CH"'fn run(): i64 { var q = P { 3 4 }; return q.b; }
syscall(60, run());
' "error:<source>:5:31: $MC"
exact1 "CM3 fn: named" "$CH"'fn run(): i64 { var q = P { b: 1 a: 2 }; return q.b; }
syscall(60, run());
' "error:<source>:5:34: $MC"
exact1 "CM4 after a statement: positional" "$CH"'var z = 1;
z = 2;
var G = P { 3 4 };
syscall(60, G.b + z);
' "error:<source>:7:15: $MC"
exact1 "CM5 after a statement: named" "$CH"'var z = 1;
z = 2;
var G = P { b: 1 a: 2 };
syscall(60, G.b + z);
' "error:<source>:7:18: $MC"
exact1 "CM6 the zone: positional" "$CH"'var G = P { 3 4 };
syscall(60, G.b);
' "error:<source>:5:15: $MC"
exact1 "CM7 the zone: named" "$CH"'var G = P { b: 1 a: 2 };
syscall(60, G.b);
' "error:<source>:5:18: $MC"
exact1 "CM8 nested leaves: R { 1 2, 3 }" "$CH"'fn run(): i64 { var r = R { 1 2, 3 }; return r.w; }
syscall(60, run());
' "error:<source>:5:31: $MC"
exact1 "CM8b a struct value, then no comma: R { a 3 }" "$CH"'fn run(): i64 { var a = Pt { 1, 2 }; var r = R { a 3 }; return r.w; }
syscall(60, run());
' "error:<source>:5:52: $MC"
exact1 "CM8c the zone, nested: R { 1, 2 3 }" "$CH"'var G = R { 1, 2 3 };
syscall(60, G.w);
' "error:<source>:5:18: $MC"
exact1 "CM9 a generic literal: Box<i64> { 1 2 }" "$CH"'fn run(): i64 { var b = Box<i64> { 1 2 }; return b.w; }
syscall(60, run());
' "error:<source>:5:38: $MC"
exact1 "CM9b the zone: Box<i64> { 1 2 }" "$CH"'var G = Box<i64> { 1 2 };
syscall(60, G.w);
' "error:<source>:5:22: $MC"
exact1 "CM10 a kernel build (the bake)" "$CH"'kernel;
var G = P { 5 6 };
fn kmain(): i64 { return G.a; }
var r = kmain();
' "error:<source>:6:15: $MC"
exact1 "CM11 --syntax-only: the filed repro" 'struct P { a; b; }
fn f(): i64 {
    var p = P { b: 1 a: 2 };
    var q = P { 3 4 };
    return p.a + q.b;
}
syscall(60, f());
' "error:<source>:3:22: $MC
error:<source>:4:19: $MC" --syntax-only
exact1 "CM12 a generic fn's body: once" "$CH"'fn g<T>(x: T): i64 { var p = P { 1 2 }; return p.b + x; }
syscall(60, g(1) + g(2));
' "error:<source>:5:36: $MC"
same "CT1 fn: a trailing comma" "$CH"'fn run(): i64 { var p = P { 1, 2, }; var q = P { b: 4, a: 3, }; var r = R { 1, 2, 3, }; return p.b + q.a + r.w; }
syscall(60, run());
' "$CH"'fn run(): i64 { var p = P { 1, 2 }; var q = P { b: 4, a: 3 }; var r = R { 1, 2, 3 }; return p.b + q.a + r.w; }
syscall(60, run());
'
same "CT2 the zone: a trailing comma" "$CH"'var G = P { 1, 2, };
var H = P { b: 4, a: 3, };
var B = Box<i64> { 5, 6, };
syscall(60, G.b + H.a + B.w);
' "$CH"'var G = P { 1, 2 };
var H = P { b: 4, a: 3 };
var B = Box<i64> { 5, 6 };
syscall(60, G.b + H.a + B.w);
'
exact1 "CT4 control: an unclosed literal P { 1, 2;" "$CH"'fn run(): i64 { var p = P { 1, 2; return p.b; }
syscall(60, run());
' "error:<source>:5:33: expected '}', got ';'"
# TU (6.7.16) — a tuple literal shares the element store, so a missing `,` between its elements said "struct
# literal"; it is "expected ',' between tuple literal elements", at the same token: in a fn, the declaration zone,
# after the first statement, an argument, an assignment, --syntax-only. A struct literal keeps its wording, inside a
# tuple too (TU6, refused earlier as an initializer: that one error)
# (issues/archived/2026-10-18-commaless-tuple-literal-named-as-struct-literal.md).
MU="expected ',' between tuple literal elements"
exact1 "TU1 filed repro: fn (1, 2 3)" 'fn f(): i64 { var t = (1, 2 3); return t.1; }
' "error:<source>:1:29: $MU"
exact1 "TU2 filed repro: the zone (1, 2 3)" 'var t = (1, 2 3);
' "error:<source>:1:15: $MU"
exact1 "TU3 after a statement" 'var z = 1;
z = 2;
var t = (1, 2 3);
syscall(60, t.1);
' "error:<source>:3:15: $MU"
exact1 "TU4 an argument g((1, 2 3))" 'fn g(t: (i64, i64)): i64 { return t.1; }
fn f(): i64 { return g((1, 2 3)); }
' "error:<source>:2:30: $MU"
exact1 "TU5 an assignment t = (4, 5 6)" 'fn f(): i64 { var t: (i64, i64) = (1, 2); t = (4, 5 6); return t.1; }
' "error:<source>:1:53: $MU"
exact1 "TU6 control: (P { 1 2 }, 3) its one error" 'struct P { a; b; }
fn f(): i64 { var t = (P { 1 2 }, 3); return t.1; }
' "error:<source>:2:24: $MS"
exact1 "TU7 control: P { 1 2 } keeps the struct wording" 'struct P { a; b; }
fn f(): i64 { var p = P { 1 2 }; return p.a; }
' "error:<source>:2:29: $MC"
exact1 "TU8 --syntax-only: fn (1, 2 3)" 'fn f(): i64 { var t = (1, 2 3); return t.1; }
' "error:<source>:1:29: $MU" --syntax-only
accept "CT3 commas: the filed repro with them" 'struct P { a; b; }
fn f(): i64 {
    var p = P { b: 1, a: 2 };
    var q = P { 3, 4 };
    return p.a + q.b;
}
syscall(60, f());
' 6 'struct P { a; b; }
fn f(): i64 { var p: P; p.b = 1; p.a = 2; var q: P; q.a = 3; q.b = 4; return p.a + q.b; }
syscall(60, f());
'

# C — the shapes the guide teaches are unchanged: a positional run of a nested struct's leaves and a nested
# struct VALUE element.
CR='struct Pt { x; y; }
struct Rect { o: Pt; w; h; }
'
accept "C1 Rect { 0, 0, 10, 5 } (nested leaves)" "$CR"'fn f(): i64 { var r = Rect { 1, 2, 10, 5 }; return r.o.x + r.o.y * 10 + r.w + r.h; }
syscall(60, f());
' 36 "$CR"'fn f(): i64 { var r: Rect; r.o.x = 1; r.o.y = 2; r.w = 10; r.h = 5; return r.o.x + r.o.y * 10 + r.w + r.h; }
syscall(60, f());
'
accept "C2 Rect { a, 10, 5 } (a struct value)" "$CR"'fn f(): i64 { var a: Pt = Pt { 3, 4 }; var r = Rect { a, 10, 5 }; return r.o.x + r.o.y * 10 + r.w + r.h; }
syscall(60, f());
' 58 "$CR"'fn f(): i64 { var r: Rect; r.o.x = 3; r.o.y = 4; r.w = 10; r.h = 5; return r.o.x + r.o.y * 10 + r.w + r.h; }
syscall(60, f());
'
accept "C3 the zone: Rect { 1, 2, 10, 5 }" "$CR"'var G = Rect { 1, 2, 10, 5 };
syscall(60, G.o.x + G.o.y * 10 + G.w + G.h);
' 36 "$CR"'fn f(): i64 { var r: Rect; r.o.x = 1; r.o.y = 2; r.w = 10; r.h = 5; return r.o.x + r.o.y * 10 + r.w + r.h; }
syscall(60, f());
'

# SH (6.7.16, met beside issues/archived/2026-10-20-literal-of-undeclared-struct-name-cascades-expected-semicolon.md, whose fn repro
# holds one) — A POSITIONAL LITERAL SHORT OF A FIELD IS "missing struct field in initializer", as the named form short of
# one is (`_spi_short`). The walk parsed the literal's `}` as the next leaf's value: "unexpected '}'", naming no rule. At
# its `}`, once, in sync (SH9: the next statement still reports its own). RED on the lane before this bite: SH1-SH9
# ("unexpected '}'").
MSH="missing struct field in initializer"
SHP='struct P { a; b; }
struct Pt { x; y; }
struct B { p: Pt; n; }
'
refuse "SH1 fn: P { 2 }" "$MSH" "${SHP}fn f(): i64 { var y = P { 2 }; return y.a; }
syscall(60, f());
" only
refuse "SH2 zone: P { 2 }" "$MSH" "${SHP}var y = P { 2 };
syscall(60, y.a);
" only
refuse "SH3 after a statement: P { 2 }" "$MSH" "${SHP}var q = 0;
q = 1;
var y = P { 2 };
syscall(60, y.a);
" only
refuse "SH4 nested leaves: B { 1, 2 }" "$MSH" "${SHP}fn f(): i64 { var b = B { 1, 2 }; return b.n; }
syscall(60, f());
" only
refuse "SH5 a whole nested value: B { p }" "$MSH" "${SHP}fn f(): i64 { var p = Pt { 1, 2 }; var b = B { p }; return b.n; }
syscall(60, f());
" only
refuse "SH6 empty: P { }" "$MSH" "${SHP}fn f(): i64 { var y = P { }; return y.a; }
syscall(60, f());
" only
refuse "SH7 a trailing comma: P { 2, }" "$MSH" "${SHP}fn f(): i64 { var y = P { 2, }; return y.a; }
syscall(60, f());
" only
refuse "SH8 nested, one leaf: B { 1 }" "$MSH" "${SHP}var b = B { 1 };
syscall(60, b.n);
" only
printf '%s' "${SHP}fn f(): i64 { var y = P { 2 }; return zz; }
syscall(60, f());
" > "$D/r.cyr"
cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || true
if [ "$(grep '^error' "$D/r.err" | sed 's/: .*//; s/^error:<source>://' | tr '\n' ' ')" = "4:29 4:39 " ] && grep -q "$MSH" "$D/r.err" && grep -q "undefined variable 'zz'" "$D/r.err"; then
    printf '  ok(refused): %-34s\n' "SH9 in sync: the next statement reports"; pass=$((pass+1))
else
    printf '  FAIL: %-40s %s\n' "SH9 in sync: the next statement reports" "$(grep '^error' "$D/r.err" | tr '\n' '|')"; fail=$((fail+1))
fi

# DT (6.8.4, the user's D5) — a declared type that is no struct takes no struct literal.
DD='struct Foo { a: i64; b: i64; c: i64; }
struct F8 { a: i64; }
struct Box<T> { v: T; n: i64; }
enum C { A; B; }
enum OS: stack { P(i64); N(i64); }
'
dmsg() { echo "a struct literal cannot initialize '$1' - its declared type is not a struct: declare it as '$2'"; }
# dt TYPE LITERAL NAME [nozone]: x declared TYPE with LITERAL, a struct spelled NAME, in a fn, in the zone and after the
# first statement: the one error, at the literal.
dt() {
    n=$(printf '%s' "$1" | wc -m)
    exact1 "DT $1 fn" "$DD"'fn m(): i64 { var x: '"$1 = $2"'; return 2; }
enum LE { Z; }
syscall(60, m());
' "error:<source>:6:$((25 + n)): $(dmsg x "$3")"
    if [ "${4:-}" != nozone ]; then
        exact1 "DT $1 zone" "$DD"'var x: '"$1 = $2"';
enum LE { Z; }
syscall(60, 2);
' "error:<source>:6:$((11 + n)): $(dmsg x "$3")"
    fi
    exact1 "DT $1 late" "$DD"'enum LE { Z; }
var q = 0; q = 1; var x: '"$1 = $2"';
syscall(60, q);
' "error:<source>:7:$((29 + n)): $(dmsg x "$3")"
}
FL='Foo { 1, 2, 3 }'
for t in i8 i16 i32 i64 u8 u16 u32 u64 u128 f64 f32 C LE OS cstring Vec 'Vec<Foo>' Result 'Result<i64>' Option Tagged \
    '*Foo' '**Foo' '*i64' '*fn(i64): i64' f64v2 f64v4 f32v4 f32v8 i64v2 i32v4 i16v8 u8v16; do
    dt "$t" "$FL" Foo
done
for t in '[u8]' '[Foo]' 'slice<u8>' slice; do dt "$t" "$FL" Foo nozone; done   # no slice is declared in the zone
dt i64 'F8 { 7 }' F8                     # one word: still a struct
dt i64 'Foo { a: 1, b: 2, c: 3 }' Foo    # the named form
dt '*F8' 'Box<F8> { 1, 2 }' 'Box<F8>'    # a generic's instance, as it is written
dt f64 'Box<i64> { 1, 2 }' 'Box<i64>'

exact1 "DP1 the filed program" 'struct Foo { a: i64; b: i64; c: i64; }
fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }; return x.b; }
syscall(60, m());
' "error:<source>:2:28: $(dmsg x Foo)"
exact1 "DP2 a wrap" "$DD"'fn m(): i64 { var x: i64 = ((Foo { 1, 2, 3 })); return x.b; }
var y: i64 = (F8 { 7 });
syscall(60, m());
' "error:<source>:6:30: $(dmsg x Foo)
error:<source>:7:15: $(dmsg y F8)"
exact1 "DP3 secret var, a for header" "$DD"'fn m(): i64 { secret var x: i64 = Foo { 1, 2, 3 }; for (var y: u8 = Foo { 1, 2, 3 }; y.b < 3; y.b += 1) { } return 2; }
syscall(60, m());
' "error:<source>:6:35: $(dmsg x Foo)
error:<source>:6:69: $(dmsg y Foo)"
exact1 "DP4 a top-level block, a public global" "$DD"'public var x: i64 = Foo { 1, 2, 3 };
var q = 1; q = 2;
if (q == 2) { var y: C = Foo { 1, 2, 3 }; q = y.b; }
syscall(60, q);
' "error:<source>:6:21: $(dmsg x Foo)
error:<source>:8:26: $(dmsg y Foo)"
exact1 "DP5 a closure, a method" "$DD"'impl F8 { fn k(self): i64 { var x: i64 = Foo { 1, 2, 3 }; return x.b; } }
fn m(): i64 { var c = |z| { var y: i64 = Foo { 1, 2, 3 }; return y.b; }; return callptr(c, 1); }
syscall(60, m());
' "error:<source>:6:42: $(dmsg x Foo)
error:<source>:7:42: $(dmsg y Foo)"
exact1 "DP6 a generic nothing calls, a trait default" "$DD"'fn g<T>(t: T): i64 { var x: i64 = Foo { 1, 2, 3 }; return x.b; }
trait Tr { fn d(self): i64 { var y: *Foo = Foo { 1, 2, 3 }; return y.b; } }
syscall(60, 2);
' "error:<source>:6:35: $(dmsg x Foo)
error:<source>:7:44: $(dmsg y Foo)"
exact1 "DP6b ... that reads a field of a T: a type that is no struct whatever T is" "$DD"'fn g<T>(k: T): i64 { var x: *T = Foo { 1, 2, 3 }; return k.a; }
fn h<T>(k: T): i64 { var x: Vec<T> = Foo { 1, 2, 3 }; return k.a; }
fn i<T>(k: T): i64 { var x: slice<T> = Foo { 1, 2, 3 }; return k.a; }
fn j<T>(k: T): i64 { var x: [T] = (Foo { 1, 2, 3 }); return k.a; }
fn l<T>(k: T): i64 { var x: *fn(T): i64 = Foo { k.a, 2, 3 }; return k.a; }
syscall(60, 2);
' "error:<source>:6:34: $(dmsg x Foo)
error:<source>:7:38: $(dmsg x Foo)
error:<source>:8:40: $(dmsg x Foo)
error:<source>:9:36: $(dmsg x Foo)
error:<source>:10:43: $(dmsg x Foo)"
exact1 "DP7 a generic at two types, an #inline fn at two calls: once" "$DD"'fn g<T>(t: T): i64 { var x: *T = Foo { 1, 2, 3 }; return x.b; }
#inline
fn h(z: i64): i64 { var y: i64 = Foo { 1, 2, 3 }; return y.b + z; }
fn m(): i64 { var f = Foo { 4, 5, 6 }; var k = F8 { 4 }; return g(f) + g(k) + h(1) + h(2); }
syscall(60, m());
' "error:<source>:6:34: $(dmsg x Foo)
error:<source>:8:34: $(dmsg y Foo)"
exact1 "DP7b a literal of the generic's own type: once, as it is written" "$DD"'fn g<T>(t: T): i64 { var x: i64 = Box<T> { t, 9 }; return x.n; }
fn m(): i64 { var f = Foo { 4, 5, 6 }; return g(f) + g(3); }
syscall(60, m());
' "error:<source>:6:35: $(dmsg x 'Box<T>')"
exact1 "DP8 the literal above its struct" 'var x: i64 = Late { 1, 2, 3 };
var y: f64v2 = (Late { 1, 2, 3 });
var z: C = Late { 1, 2, 3 };
struct Late { a: i64; b: i64; c: i64; }
enum C { A; B; }
syscall(60, x.b);
' "error:<source>:1:14: $(dmsg x Late)
error:<source>:2:17: $(dmsg y Late)
error:<source>:3:12: $(dmsg z Late)"
exact1 "DP9 --syntax-only" "$DD"'fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }; var y: *Other = Foo { 1, 2, 3 }; return 2; }
' "error:<source>:6:28: $(dmsg x Foo)
error:<source>:6:61: $(dmsg y Foo)" --syntax-only

exact1 "DU1 a global's uses add nothing" "$DD"'var x: i64 = Foo { 1, 2, 3 };
fn m(): i64 { x.b = 3; var y = x; y.b = 4; return x.b + x[0]; }
fn k(): i64 { return x.zz(); }
syscall(60, m() + k());
' "error:<source>:6:14: $(dmsg x Foo)"
exact1 "DU2 nor do a local's" "$DD"'fn m(): i64 { var x: *i64 = Foo { 1, 2, 3 }; x.b = 3; var y = x; x[1] = 4; return y.b + x[0]; }
syscall(60, m());
' "error:<source>:6:29: $(dmsg x Foo)"
exact1 "DU3 nor do those below the first statement" "$DD"'var q = 0; q = 1; var x: *i64 = Foo { 1, 2, 3 };
x.b = 3; x[1] = 4;
syscall(60, x[0]);
' "error:<source>:6:33: $(dmsg x Foo)"
MNS="no struct type in scope for 'x'; a '.field' access needs its struct declaration (missing include?)"
exact1 "DU4 another variable of that name says its own (fn)" "$DD"'fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }; if (x.a == 1) { var x = 7; return x.a; } return 2; }
syscall(60, m());
' "error:<source>:6:28: $(dmsg x Foo)
error:<source>:6:82: $MNS"
exact1 "DU5 ... and below the first statement" "$DD"'var q = 0; q = 1; var x: i64 = Foo { 1, 2, 3 };
q = x.b;
var x = 7;
q = x.a;
syscall(60, q);
' "error:<source>:6:32: $(dmsg x Foo)
error:<source>:9:8: $MNS"
exact1 "DU6 an error in the literal is said too" "$DD"'fn m(): i64 { var x: i64 = Foo { nosuch, 2, 3 }; return x.b; }
syscall(60, m());
' "error:<source>:6:28: $(dmsg x Foo)
error:<source>:6:34: undefined variable 'nosuch' (missing include or enum?)"
exact1 "DU7 no '=': that is the one error" "$DD"'fn m(): i64 { var y: i64 = 3; var x: i64 Foo { 1, 2, 3 }; return y; }
syscall(60, m());
' "error:<source>:6:42: expected '=', got identifier 'Foo'"

exact1 "DU8 a field taken from it, an element, a sum: what goes on is the error" "$DD"'fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }.b; var y: f64 = Box<i64> { 1, 2 }[0]; var z: i64 = Foo { 1, 2, 3 } + 1; return x; }
syscall(60, m());
' "error:<source>:6:43: expected ';', got '.'
error:<source>:6:77: expected ';', got '['
error:<source>:6:111: expected ';', got '+'"
exact1 "DU9 ... in the zone, and below the first statement" "$DD"'var x: i64 = Foo { 1, 2, 3 }.b;
var q = 0; q = 1; var y: i64 = Foo { 1, 2, 3 }.b;
syscall(60, q);
' "error:<source>:6:29: expected ';', got '.'
error:<source>:7:47: expected ';', got '.'"

accept "DK1 no type" "$DD"'var x = Foo { 1, 2, 3 };
fn m(): i64 { var y = (Foo { 4, 5, 6 }); return y.b; }
var q = 0; q = 1; var z = F8 { 7 };
syscall(60, x.b * 10 + m() + z.a);
' 32 'syscall(60, 32);
'
accept "DK2 the struct itself, a generic's own word" "$DD"'var x: Foo = Foo { 1, 2, 3 };
fn m(): i64 { var y: Box = Box<i64> { 4, 5 }; var z: Box<F8> = Box<F8> { 6, 7 }; return y.n + z.n; }
syscall(60, x.b * 10 + m());
' 32 'syscall(60, 32);
'
accept "DK3 a struct Result, Vec, f32v4 of the program's own, above it" 'var x: Result = Result { 1, 2, 3 };
var y: Vec = Vec { 1, 4, 3 };
var z: f32v4 = f32v4 { 1, 8, 3 };
struct Result { a: i64; b: i64; c: i64; }
struct Vec { a: i64; b: i64; c: i64; }
struct f32v4 { a: i64; b: i64; c: i64; }
syscall(60, x.b + y.b + z.b);
' 14 'syscall(60, 14);
'
accept "DK3b ... in a wrap" 'var x: Option = ((Option { 1, 2, 3 }));
struct Option { a: i64; b: i64; c: i64; }
syscall(60, x.b);
' 2 'syscall(60, 2);
'
accept "DK4 ... and below it: Result, cstring, slice, bool" 'struct Result { a: i64; b: i64; c: i64; }
struct cstring { a: i64; b: i64; }
struct slice { a: i64; b: i64; }
struct bool { a: i64; }
var x: Result = Result { 1, 2, 3 };
fn m(): i64 { var y: cstring = cstring { 1, 4 }; var z: slice = slice { 1, 8 }; var w: bool = bool { 16 }; return y.b + z.b + w.a; }
syscall(60, x.b + m());
' 30 'syscall(60, 30);
'
accept "DK5 a type parameter at the struct, over an enum of its name" "$DD"'enum T { TA; TB; }
fn g<T>(t: T): i64 { var x: T = Foo { 1, 2, 3 }; return x.b + t.b; }
fn m(): i64 { var f = Foo { 4, 5, 6 }; return g(f); }
syscall(60, m());
' 7 'syscall(60, 7);
'
accept "DK6 ... at a word, and in a generic nothing calls" "$DD"'enum T { TA; TB; }
fn g<T>(t: T): i64 { var x: T = Foo { 1, 2, 3 }; return x.b; }
fn k<T>(t: T): i64 { var x: T = Foo { 1, 2, 3 }; return 4; }
syscall(60, k(5));
' 4 'syscall(60, 4);
'
exact1 "DK7 a type parameter at another struct: as before" "$DD"'fn g<T>(t: T): i64 { var x: T = Foo { 1, 2, 3 }; return x.b; }
fn m(): i64 { var f = F8 { 4 }; return g(f); }
syscall(60, m());
' "error:<source>:6:33: $ML"
printf '%s' "$DD"'var g: Other = Foo { 1, 2, 3 };
fn m(): i64 { var x: Other = Foo { 1, 2, 3 }; return x.b; }
' > "$D/k.cyr"
naccept=$((naccept+1))
if "$CC" --syntax-only < "$D/k.cyr" > /dev/null 2>"$D/k.err" && ! grep -q '^error' "$D/k.err"; then
    printf '  ok(accepted): %s\n' "DK8 --syntax-only: a type of another file"; pass=$((pass+1))
else
    printf '  FAIL: %-40s %s\n' "DK8 --syntax-only: a type of another file" "$(grep -m1 '^error' "$D/k.err")"; fail=$((fail+1))
fi
exact1 "DK9 a refused type is the one error" "$DD"'fn m(): i64 { var x: Nope = Foo { 1, 2, 3 }; var y: *Nope = Foo { 1, 2, 3 }; var z: i64<u8> = Foo { 1, 2, 3 }; return x.b; }
syscall(60, m());
' "error:<source>:6:22: unknown type 'Nope' for variable 'x'
error:<source>:6:54: unknown type 'Nope' as the target of pointer 'y'
error:<source>:6:85: 'i64' takes no type arguments"
exact1 "DK10 bool and another struct keep their words" "$DD"'fn m(): i64 { var x: bool = Foo { 1, 2, 3 }; var y: F8 = Foo { 1, 2, 3 }; return 2; }
syscall(60, m());
' "error:<source>:6:29: a struct literal cannot initialize a bool (a bool takes true / false, a comparison, !x, && / || or another bool)
error:<source>:6:58: $ML"

# X — the tree's aarch64 and cx compilers (frontend shared): the filed repro is the one error there too.
X1SRC='struct P { a; }
var G: P = P { 1 };
fn run(): i64 { G = P { 5 }; return 0; }
var r = run();
syscall(60, G.a);
'
for d in $(drivers sample=yes); do
    xl=${d#main_}
    if drv_cc "$d" "$D"; then
        printf '%s' "$X1SRC" > "$D/x.cyr"
        xr=0; cat "$D/x.cyr" | "$D/$d" > "$D/x.bin" 2>"$D/x.err" || xr=$?
        if [ "$xr" != 0 ] && [ "$(grep -E '^(error|warning)' "$D/x.err")" = "error:<source>:3:21: $MS" ]; then
            printf '  ok(one error): X %-30s\n' "$xl"; pass=$((pass+1))
        else
            printf '  FAIL: X %-38s rc %s: %s\n' "$xl" "$xr" "$(grep -E '^(error|warning)' "$D/x.err" | tr '\n' '|')"; fail=$((fail+1))
        fi
        printf '%s' "$DD"'var y: f64v2 = Foo { 1, 2, 3 };
fn m(): i64 { var x: i64 = Foo { 1, 2, 3 }; return x.b; }
syscall(60, m());
' > "$D/x.cyr"   # 6.8.4, DT
        xr=0; cat "$D/x.cyr" | "$D/$d" > "$D/x.bin" 2>"$D/x.err" || xr=$?
        if [ "$xr" != 0 ] && [ "$(grep -E '^(error|warning)' "$D/x.err")" = "error:<source>:6:16: $(dmsg y Foo)
error:<source>:7:28: $(dmsg x Foo)" ]; then
            printf '  ok(one error each): XD %-24s\n' "$xl"; pass=$((pass+1))
        else
            printf '  FAIL: XD %-37s rc %s: %s\n' "$xl" "$xr" "$(grep -E '^(error|warning)' "$D/x.err" | tr '\n' '|')"; fail=$((fail+1))
        fi
    else
        printf '  FAIL: X %-38s %s\n' "$xl" "$DRV_WHY"; fail=$((fail+1))
    fi
done

echo "struct_literal_type_refused: $pass passed, $fail failed ($nrefuse refusals, $naccept acceptances)"
[ $((pass + fail)) -ge 278 ] || { echo "FAIL: only $((pass + fail)) rows ran, the floor is 278"; exit 1; }
[ "$fail" -eq 0 ] || exit 1
exit 0
