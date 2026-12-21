#!/bin/sh
# Gate: copying between two DIFFERENT struct (or vector) types is refused (6.6.6).
#
# THE DEFECT (measured at 6.6.5 and at this lane's parent, x86_64 Linux, NO diagnostic):
#
#     struct P3{x;y;z;} struct Q3{a;b;c;}
#     var p: P3 = mk3(1,2,3);  var q: Q3 = mkq(7,8,9);
#     p = q;        syscall(60, p.z);      -> exit 3, and p.x had silently become 7
#     var p: P3 = q;                       -> p.x read 139 (q's ADDRESS, stored into a
#                                             slot the compiler marks struct-typed)
#
# ROOT CAUSE. Both copy paths — `_try_aggregate_copy_assign` (src/frontend/parse/assign_copy.cyr) and
# `_try_struct_copy_init` (src/frontend/parse/decl/struct_copy.cyr) — answered a type mismatch with
# `return 0`, which falls through to the generic 8-byte store. Neither reported anything.
# The LITERAL form (`var p: P3 = Q3{..}`) has been a hard error since 6.6.5; these two were
# the same rule with nothing behind it. Fixed by `_AGG_ASSIGN_TYPE_ERR` (src/common/util.cyr),
# called from all three bail sites (local source, global source, assignment).
#
# ⚠ A SOURCE WITH NO AGGREGATE TYPE STILL FALLS THROUGH. That is the deliberate pointer-bind
# path ("the C semantics of `P *b = a`", CHANGELOG [6.6.5]) and row A4 pins it, so a future
# tightening cannot quietly take it out. Row A7 pins that a SCALAR source keeps its existing
# warning rather than becoming an error — a different rule, deliberately untouched here.
#
# EXPECTED VALUES. Refusal rows are checked on the MESSAGE, not just on a non-zero exit, so a
# row cannot pass on an unrelated syntax error. Acceptance rows are checked twice: against the
# literal exit code written next to them, and against a CONTROL program that performs the same
# copy FIELD BY FIELD (a different construct, compiled by the same compiler) — so a row cannot
# pass by both sides sharing one defect.
#
# MUTATION LEDGER (6.6.6 — each mutant is a scratch tree from `git archive HEAD` with the one
# call site reverted, rebuilt with build/cycc; ledger measured on the fixed tree):
#   m1 all three call sites reverted to a bare `return 0`  -> RED, 9 of 9 refusal rows
#   m2 assignment site only (parse/assign_copy.cyr)                    -> RED rows R1 R3 R5 R7 R9
#   m3 declaration local-source site only (parse/decl/struct_copy.cyr) -> RED rows R2 R6 R8
#   m4 declaration global-source site only                 -> RED row R4
#   real tree                                              -> GREEN (9 refusals, 7 acceptances)
#
# 6.7.11 — A TYPED `*S` GLOBAL AS THE DESTINATION OF A STRUCT VALUE (the user's decision (a), 2026-10-13;
# issues/archived/2026-10-13-struct-value-into-pointer-global-destination-decision.md): `GP = l` copies `l` into `*GP`, as
# through a `*S` local or parameter, so a struct of ANOTHER type into it is refused by name, as into the local:
# R10-R15 (a local, 1-slot, a top-level global, a call, `*pu`, an operator result), R16 (a call over 8 B at top
# level: no frame for its result, as into a value global); A8 the filed repro verbatim (11 = 1 + 2 + 8; 13 when
# `GP = l` made GP the word 5), A9 `GP = &x` still rebinds. Mutation ledger (2026-10-14, a scratch tree copy with
# the one change, its compiler built by the fixed one, this gate run with CYCC=that compiler):
#   the tree before it (299e6e60)                          -> RED 8: R10-R16 not refused (each stored a word), A8 13
#   M5a `_agc_ptr_global` answering 0                      -> RED 8 (the same rows)
#   M5b `_agc_ptr_global` without the `_agc_src` test      -> GREEN, and struct_value_into_ptr_global.tcyr 138/138:
#                                                             an EQUIVALENT mutant — a `*S` global SOURCE then copies
#                                                             through `_try_aggregate_copy_assign` instead of
#                                                             `_hl_psrc_copy`, the same bytes copied (the corpus
#                                                             differential's one change, struct_pointer_source_copy
#                                                             .tcyr's binary, 60/60 either way); the test keeps every
#                                                             source's code byte-identical
#
# 6.7.11 — `*p = v` THROUGH A `*S` COPIES THE STRUCT (the user's decision (a), 2026-10-13; issues/2026-10-11-deref-
# store-through-struct-pointer-decision.md), so a struct of ANOTHER type is refused by name, as into `G`: R17-R25 (a
# local, a global, a call, `*pu`, an operator, a method, a field, a `*U` local; R24 at top level; R25 1-slot); and
# `*p OP= v` is refused as `l += a` is: C1-C4 (`*p += 1`, `*p += a`, top level `*GP -= 1`, a for step). A10 / A11
# the filed repros verbatim (90 = the whole 16 B struct, 42 through 6.7.10; 77 = nothing stored for a zero-size
# struct, 0 through 6.7.10). Mutation ledger (2026-10-14, the same method):
#   the tree before it (ac419c94)                          -> RED 15: R17-R25 and C1-C4 not refused, A10 42, A11 0
#   M9a `_dst_struct` answering 0                          -> RED 15 (the same rows)
#   M9b `_dst_struct` without the compound refusal         -> RED 4: C1-C4
#
# 6.7.13 — A DEREFERENCE OF AN ADDRESS-OF IS THE STRUCT IT NAMES (issues/2026-10-14-dereference-of-address-of-struct-
# faults.md): `*(&l) = q` of another struct is refused by name (R26), `*(&l) = v` / `*&G = v` copy the whole struct
# (A12; through 6.7.12 one word, l.z stale), and `*(&s) OP= v` kept 6.7.5's first-word op (A13 — not that fix's; refused
# since 6.7.14, below).
# Mutations (2026-10-15, the same method): `_hl_dpsid` answering `_hl_psid` -> RED R26 A12; `_hl_dstep` ignoring the
# `&x` arm's step -> RED R26 A12; `_dst_struct` refusing `*(&s) OP= v` too -> RED A13 (6.7.14 made that the rule).
#
# 6.7.14 — `**pp` THROUGH A `**S` IS THE STRUCT VALUE `*p` IS (issues/2026-10-16-struct-double-pointer-dereference-is-
# no-struct-value.md; 6.7.13's D9 (a) with 6.7.11's decision (a)): `var t: Q3 = **pp;` (R27) and `**pp = q` (R28) of
# another struct are refused by name, as `var t: Q3 = *p;` / `*p = q` are; `**pp += 1` (C5) and a top-level `**GPP -= 1`
# (C6) are refused as `*p OP= v` is; `**pp = u` copies the whole struct (A14: 56; through 6.7.13 one word, 54 — and
# R27 / R28 / C5 / C6 compiled: a handle bound to the first field, one word stored, the first field added to).
#
# 6.7.14 — `*(&s) OP= v` ON A STRUCT IS REFUSED AS `s OP= v` IS (the user's D17 (a), 2026-10-16; issues/2026-10-15-
# compound-assignment-through-address-of-struct-keeps-word-op.md): since 6.7.13 `*(&s)` is the struct value s at every
# other consumer, and its `OP=` was the one spelling left operating on s's first word (the filed repro 134: s.x became
# 13). A13 (the filed repro's statement) and C7-C16 — the filed repro verbatim, `*((&s)) -= 1`, `*&s *= 2`, top-level
# `*(&G) += 1`, a global in a fn, an 8 B and a 16 B struct (field_compound_values.tcyr's Q4, moved here), a by-value
# parameter, a for step, a closure capture — are ONE error each, "compound assignment to struct 's' is refused ...
# (write `a = a + b`)"; a handle's / a scalar's `*(&h) += 8` stays the word op (A15, A16: `&h` is the slot).
# Mutations (2026-10-17, CYCC=the mutant): the lane's compiler before it -> RED 11 (A13, C7-C16 compile: the word op);
# the refusal in the `*p` wording ("the struct 's' points at", the 6.7.11 arm alone) -> RED 11 (the same rows).
# Mutation (2026-10-17, the gate run as CYCC=<the lane's compiler before the fix>): RED 5 — R27 R28 C5 C6 not refused,
# A14 exit 54.
#
# 6.7.15 — `*pp` OF A `**S` AS THE WHOLE SOURCE OF A COPY IS THE `*S` IT READS (issues/2026-10-17-whole-source-copy-from-
# double-pointer-single-deref-stores-pointer-word.md): `l = *pp`, `G = *pp`, `*q = *pp` and `var t: S = *pp;` copy the
# struct it points at, as `l = p` does, so a `**Q3`'s `*qq` into a P3 is refused by name ('qq', as `*pu` names 'pu'):
# R29 `l = *qq`, R30 `var t: P3 = *qq`, R31 `*p = *qq`, R32 top level `GT = *GQQ` (each compiled through 6.7.14 — one
# word stored, or a handle bound). The copies themselves are tests/tcyr/crossos/double_pointer_struct_value.tcyr.
# Mutation (2026-10-18, CYCC=the lane's compiler before the fix): RED 4 — R29-R32 compile.
#
# 6.7.16 — `o.s = *pp` INTO A STRUCT-TYPED FIELD copies the struct `*pp` points at too (issues/2026-10-18-struct-field-
# destination-from-double-pointer-single-deref-stores-pointer-word.md), so a `**Q3`'s `*qq` into a P3 FIELD is refused by
# name with the field's words ("cannot copy '*qq' into a struct field of a different struct type: 's'", as `o.s = *pu`
# is): R33 `o.s = *qq` in a fn, R34 top level `GO.s = (*GQQ)` — ONE error each, no binary (both compiled through 6.7.15:
# the pointer word stored into the field). The copies are double_pointer_struct_value.tcyr's wf_* rows.
# Mutation (2026-10-19, CYCC=the lane's compiler before the fix): RED 2 — R33 / R34 compile.
# 6.7.16 (the user's D17 (a), 2026-10-19; issues/2026-10-18-top-level-declaration-from-double-pointer-single-deref-binds-
# handle.md): a TOP-LEVEL `var G: P3 = *GQQ;` copies too, so it is refused by name — R35 in the declaration zone, R36
# `(*GQQ)` after the first statement (both compiled through 6.7.15: a handle). Mutation (2026-10-20, CYCC=the lane's
# compiler before the fix): RED 2 — R35 / R36 compile.
# 6.7.16 (issues/archived/2026-10-18-struct-value-dereference-refusals-name-operand-last-name.md): the source is named as written,
# from its `*` — R33 '*qq', R34 '*GQQ' (they were 'qq', 'GQQ'); every other printer: struct_arg_type_refused.sh DS.
#
# 6.7.15 — `**pp OP= v` NAMES ITS OPERAND AS WRITTEN (issues/2026-10-17-double-pointer-compound-refusal-names-the-
# pointer-as-the-struct.md): the outer `*`'s operand is `*pp`, so the refusal reads "the struct '*pp' points at" with
# the hint `**pp = **pp + b` — it named 'pp' (a pointer to a pointer) with `*p = *p + b`. W1 the filed repro verbatim,
# W2 C6's top-level `**GPP -= 1`, W3 `*(*pp) += 1`, W4 `***ppp *= 2` ('**ppp'), W5 a for step, W6 a generic called at
# two types (once); W7 / W8 `*p += 1` and `*(&s) -= 1` keep their wording — each ONE error, the full text grepped.
# Mutation (2026-10-18, CYCC=the lane's compiler before the fix): RED 6 — W1-W6 name 'pp' / 'GPP' / 'ppp'.
# 6.7.17 (met beside the user's D17): GW1-GW5 — a refused copy from a struct GLOBAL of another type (`GP = GU`, `p = GU`,
# `t = GU`, after the first statement, a for step) draws its one error and NO "assigning non-pointer to typed pointer"
# beside it, on x86_64 / aarch64 / cx / PE (`_agc_refd`). Mutation (2026-10-22, CYCC=the 6.7.16 compiler, e65604d5d):
# RED 5 — GW1-GW5 warned.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-$ROOT/build/cycc}
[ -x "$CC" ] || { echo "FAIL: compiler $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp"; exit 1; }
trap 'rm -rf "$D"' EXIT

MSG="a different struct/vector type"
pass=0; fail=0; nrefuse=0; naccept=0

refuse() {  # $1 label  $2 source
    printf '%s' "$2" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    if grep -q "$MSG" "$D/r.err" 2>/dev/null; then
        if [ -s "$D/r.bin" ]; then
            printf '  FAIL: %-38s reported but still emitted a binary\n' "$1"; fail=$((fail+1))
        else
            printf '  ok(refused): %-31s\n' "$1"; pass=$((pass+1))
        fi
    else
        printf '  FAIL: %-38s not refused (rc=%s, first line: %s)\n' \
            "$1" "$rc" "$(head -1 "$D/r.err" 2>/dev/null || echo '(no output)')"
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
        printf '  FAIL: %-38s CONTROL gave %s, want %s — the expectation is wrong\n' "$1" "$ctl" "$3"
        fail=$((fail+1)); return
    fi
    if [ "$got" = "$3" ]; then
        printf '  ok(accepted): %-30s exit=%s (control %s)\n' "$1" "$got" "$ctl"; pass=$((pass+1))
    else
        printf '  FAIL: %-38s exit=%s, want %s (control %s)\n' "$1" "$got" "$3" "$ctl"
        fail=$((fail+1))
    fi
}

P3Q3='struct P3{x;y;z;} struct Q3{a;b;c;}
'
MK='fn mk3(x,y,z): P3 { var p: P3; p.x=x; p.y=y; p.z=z; return p; }
fn mkq(a,b,c): Q3 { var q: Q3; q.a=a; q.b=b; q.c=c; return q; }
'

echo "refusals — the copy is between two different types:"
refuse "R1 p = q  (locals, 3 slots)" "$P3Q3$MK"'fn main(): i64 { var p: P3 = P3{1,2,3}; var q: Q3 = Q3{7,8,9}; p = q; return p.z; }
var r = main(); syscall(60, r);
'
refuse "R2 var p: P3 = q  (local src)" "$P3Q3"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; var p: P3 = q; return p.x; }
var r = main(); syscall(60, r);
'
refuse "R3 A = B  (two globals)" "$P3Q3"'var A = P3{1,2,3};
var B = Q3{7,8,9};
A = B;
syscall(60, A.z);
'
refuse "R4 var p: P3 = B  (global src)" "$P3Q3"'var B = Q3{7,8,9};
fn main(): i64 { var p: P3 = B; return p.x; }
var r = main(); syscall(60, r);
'
refuse "R5 p = q  (1-slot structs)" 'struct S1{x;} struct T1{a;}
fn main(): i64 { var p: S1 = S1{1}; var q: T1 = T1{7}; p = q; return p.x; }
var r = main(); syscall(60, r);
'
refuse "R6 var p: S1 = q  (1-slot)" 'struct S1{x;} struct T1{a;}
fn main(): i64 { var q: T1 = T1{7}; var p: S1 = q; return p.x; }
var r = main(); syscall(60, r);
'
refuse "R7 f64v4 = f64v2" 'fn main(): i64 { var a: f64v2; var b: f64v4; store64(&a, 41); b = a; return load64(&b); }
var r = main(); syscall(60, r);
'
refuse "R8 var b: f64v4 = a (f64v2)" 'fn main(): i64 { var a: f64v2; store64(&a, 41); var b: f64v4 = a; return load64(&b); }
var r = main(); syscall(60, r);
'
refuse "R9 struct = vector" 'struct P3{x;y;z;}
fn main(): i64 { var p: P3 = P3{1,2,3}; var v: f64v2; p = v; return p.x; }
var r = main(); syscall(60, r);
'

# 6.7.11: into a typed `*S` GLOBAL, which copies into its pointee (see the header).
PS='struct P3{x;y;z;} struct Q3{a;b;c;}
var GT = P3{0,0,0};
var GP: *P3 = &GT;
'
refuse "R10 GP = q  (a *P3 global, local src)" "$PS"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; GP = q; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R11 GP = q  (1-slot structs)" 'struct S1{x;} struct T1{a;}
var GT = S1{0};
var GP: *S1 = &GT;
fn main(): i64 { var q: T1 = T1{7}; GP = q; return GT.x; }
var r = main(); syscall(60, r);
'
refuse "R12 GP = B  (top level, a global src)" "$PS"'var B = Q3{7,8,9};
GP = B;
syscall(60, GT.z);
'
refuse "R13 GP = mkq()  (a call result)" "$PS$MK"'fn main(): i64 { GP = mkq(7,8,9); return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R14 GP = *pu  (a dereference)" "$PS"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; var pu: *Q3 = &q; GP = *pu; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R15 GP = a + b  (an operator result)" "$PS"'fn Q3_add(l: Q3, r: Q3): Q3 { var t: Q3; t.a = l.a + r.a; t.b = l.b + r.b; t.c = l.c + r.c; return t; }
fn main(): i64 { var a: Q3 = Q3{7,8,9}; var b: Q3 = Q3{0,0,0}; GP = a + b; return GT.z; }
var r = main(); syscall(60, r);
'
# R16 — a 16 B call (rax:rdx) at TOP LEVEL into a `*S` global: no frame for its result, refused as into a value
# global (through 6.7.10 it compiled and made `GP` the result's first word, 7).
printf '%s' 'struct P2{x;y;}
fn mk2(x,y): P2 { var p: P2; p.x=x; p.y=y; return p; }
var GT2 = P2{0,0};
var GP2: *P2 = &GT2;
var e = 0;
GP2 = mk2(7,8);
syscall(60, GT2.y);
' > "$D/r16.cyr"
nrefuse=$((nrefuse+1))
if cat "$D/r16.cyr" | "$CC" > "$D/r16.bin" 2>"$D/r16.err"; then
    printf '  FAIL: %-38s compiled\n' "R16 GP = mk2() at top level"; fail=$((fail+1))
elif grep -q "needs storage in a fn's frame" "$D/r16.err" && [ ! -s "$D/r16.bin" ]; then
    printf '  ok(refused): %-31s\n' "R16 GP = mk2() at top level"; pass=$((pass+1))
else
    printf '  FAIL: %-38s %s\n' "R16 GP = mk2() at top level" "$(head -1 "$D/r16.err")"; fail=$((fail+1))
fi

# 6.7.11: through a `*S`, `*p = v` copies the struct (see the header).
refuse "R17 *p = u  (a local)" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var u: Q3 = Q3{7,8,9}; var p: *P3 = &GT; *p = u; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R18 *p = GU  (a global)" "$P3Q3"'var GT = P3{0,0,0};
var GU = Q3{7,8,9};
fn main(): i64 { var p: *P3 = &GT; *p = GU; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R19 *p = mkq()  (a call)" "$P3Q3$MK"'var GT = P3{0,0,0};
fn main(): i64 { var p: *P3 = &GT; *p = mkq(7,8,9); return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R20 *p = *pu  (a dereference)" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var u: Q3 = Q3{7,8,9}; var pu: *Q3 = &u; var p: *P3 = &GT; *p = *pu; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R21 *p = a + b  (an operator)" "$P3Q3"'fn Q3_add(l: Q3, r: Q3): Q3 { var t: Q3; t.a = l.a + r.a; t.b = l.b + r.b; t.c = l.c + r.c; return t; }
var GT = P3{0,0,0};
fn main(): i64 { var a: Q3 = Q3{7,8,9}; var b: Q3 = Q3{0,0,0}; var p: *P3 = &GT; *p = a + b; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R22 *p = w.u  (a field)" "$P3Q3"'struct WQ { k; u: Q3; }
var GT = P3{0,0,0};
fn main(): i64 { var w: WQ = WQ{0,7,8,9}; var p: *P3 = &GT; *p = w.u; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R23 *p = pu  (a *U local)" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var u: Q3 = Q3{7,8,9}; var pu: *Q3 = &u; var p: *P3 = &GT; *p = pu; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R24 *GP = GU  (top level)" "$P3Q3"'var GT = P3{0,0,0};
var GP: *P3 = &GT;
var GU = Q3{7,8,9};
var e = 0;
*GP = GU;
syscall(60, GT.z);
'
refuse "R25 *p = q  (1-slot structs)" 'struct S1{x;} struct T1{a;}
var GT = S1{0};
fn main(): i64 { var q: T1 = T1{7}; var p: *S1 = &GT; *p = q; return GT.x; }
var r = main(); syscall(60, r);
'
# R26 (6.7.13, issues/archived/2026-10-14-dereference-of-address-of-struct-faults.md) — `*(&l) = q`: a dereference of an
# address-of is the struct `l` names, so a struct of another type is refused by name as `l = q` is (through 6.7.12
# it stored q's address into l's first field).
refuse "R26 *(&l) = q  (another struct)" "$P3Q3"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; var l: P3 = P3{0,0,0}; *(&l) = q; return l.x; }
var r = main(); syscall(60, r);
'
# R27 / R28 (6.7.14) — `**pp` of a `**P3` is a P3 value: another struct is refused by name, into a declaration and
# through `**pp = q`.
refuse "R27 var t: Q3 = **pp  (a **P3)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; var t: Q3 = **pp; return t.a; }
var r = main(); syscall(60, r);
'
refuse "R28 **pp = q  (another struct)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; var q: Q3 = Q3{7,8,9}; **pp = q; return s.x; }
var r = main(); syscall(60, r);
'
# R29-R32 (6.7.15) — `*qq` of a `**Q3` is the `*Q3` it reads: copied as `l = pq` is, so into a P3 refused by name.
refuse "R29 l = *qq  (a **Q3)" "$P3Q3"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; var pq: *Q3 = &q; var qq: **Q3 = &pq; var l: P3 = P3{0,0,0}; l = *qq; return l.z; }
var r = main(); syscall(60, r);
'
refuse "R30 var t: P3 = *qq" "$P3Q3"'fn main(): i64 { var q: Q3 = Q3{7,8,9}; var pq: *Q3 = &q; var qq: **Q3 = &pq; var t: P3 = *qq; return t.z; }
var r = main(); syscall(60, r);
'
refuse "R31 *p = *qq" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var q: Q3 = Q3{7,8,9}; var pq: *Q3 = &q; var qq: **Q3 = &pq; var p: *P3 = &GT; *p = *qq; return GT.z; }
var r = main(); syscall(60, r);
'
refuse "R32 GT = *GQQ  (top level)" "$P3Q3"'var GT = P3{0,0,0};
var GQ = Q3{7,8,9};
var GPQ: *Q3 = &GQ;
var GQQ: **Q3 = &GPQ;
GT = *GQQ;
syscall(60, GT.z);
'
# R33 / R34 (6.7.16) — the same `*qq` into a P3 FIELD: refused by name with the field's words, ONE error, no binary.
frefuse() {  # $1 label  $2 the full error text  $3 source
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    cat "$D/r.cyr" | "$CC" > "$D/r.bin" 2>"$D/r.err" || rc=$?
    nrefuse=$((nrefuse+1))
    ne=$(grep -c '^error' "$D/r.err" || true)
    if [ "$rc" -eq 0 ]; then
        printf '  FAIL: %-38s compiled (rc 0)\n' "$1"; fail=$((fail+1))
    elif ! grep '^error' "$D/r.err" | head -1 | grep -qF "$2"; then
        printf '  FAIL: %-38s refused, but not as expected: %s\n' "$1" "$(grep '^error' "$D/r.err" | head -1)"; fail=$((fail+1))
    elif [ "$ne" -ne 1 ]; then
        printf '  FAIL: %-38s %s error lines (want 1)\n' "$1" "$ne"; fail=$((fail+1))
    elif [ -s "$D/r.bin" ]; then
        printf '  FAIL: %-38s refused, but a binary was written\n' "$1"; fail=$((fail+1))
    else
        printf '  ok(refused): %-31s\n' "$1"; pass=$((pass+1))
    fi
}
frefuse "R33 o.s = *qq  (a **Q3, a P3 field)" "cannot copy '*qq' into a struct field of a different struct type: 's'" "$P3Q3"'struct WO { k; s: P3; }
fn main(): i64 { var q: Q3 = Q3{7,8,9}; var pq: *Q3 = &q; var qq: **Q3 = &pq; var o: WO; o.s = *qq; return o.s.z; }
var r = main(); syscall(60, r);
'
frefuse "R34 GO.s = (*GQQ)  (top level)" "cannot copy '*GQQ' into a struct field of a different struct type: 's'" "$P3Q3"'struct WO { k; s: P3; }
var GO = WO{0,0,0,0};
var GQ = Q3{7,8,9};
var GPQ: *Q3 = &GQ;
var GQQ: **Q3 = &GPQ;
GO.s = (*GQQ);
syscall(60, GO.s.z);
'
# R35 / R36 (6.7.16, the user's D17 (a), 2026-10-19) — a TOP-LEVEL `var G: P3 = *GQQ;` copies the struct `*GQQ` points
# at, as the same line in a fn does (R30), so a `**Q3`'s `*GQQ` is refused by name: R35 in the declaration zone, R36
# `(*GQQ)` after the first statement — ONE error each, no binary (both compiled through 6.7.15: a handle on GQ).
frefuse "R35 var Z: P3 = *GQQ  (the zone)" "cannot copy '*GQQ' into a variable of a different struct/vector type: 'Z'" "$P3Q3"'var GQ = Q3{7,8,9};
var GPQ: *Q3 = &GQ;
var GQQ: **Q3 = &GPQ;
var Z: P3 = *GQQ;
syscall(60, Z.z);
'
frefuse "R36 var T: P3 = (*GQQ)  (after a statement)" "cannot copy '*GQQ' into a variable of a different struct/vector type: 'T'" "$P3Q3"'var GQ = Q3{7,8,9};
var GPQ: *Q3 = &GQ;
var GQQ: **Q3 = &GPQ;
var k = 0;
k = 1;
var T: P3 = (*GQQ);
syscall(60, T.z);
'
# C1-C4 — `*p OP= v` through a `*S`: refused by name, as `l += a` on a struct value is.
CMSG="compound assignment to the struct"
crefuse() {  # $1 label  $2 source
    printf '%s' "$2" > "$D/c.cyr"
    nrefuse=$((nrefuse+1))
    cat "$D/c.cyr" | "$CC" > "$D/c.bin" 2>"$D/c.err" || true
    if grep -q "$CMSG" "$D/c.err" 2>/dev/null && [ ! -s "$D/c.bin" ]; then
        printf '  ok(refused): %-31s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-38s not refused (first line: %s)\n' "$1" "$(head -1 "$D/c.err" 2>/dev/null)"; fail=$((fail+1))
    fi
}
crefuse "C1 *p += 1" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var p: *P3 = &GT; *p += 1; return GT.x; }
var r = main(); syscall(60, r);
'
crefuse "C2 *p += a  (a struct)" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var a: P3 = P3{1,2,3}; var p: *P3 = &GT; *p += a; return GT.x; }
var r = main(); syscall(60, r);
'
crefuse "C3 *GP -= 1  (top level)" "$P3Q3"'var GT = P3{5,0,0};
var GP: *P3 = &GT;
var e = 0;
*GP -= 1;
syscall(60, GT.x);
'
crefuse "C4 *p += 1  (a for step)" "$P3Q3"'var GT = P3{0,0,0};
fn main(): i64 { var p: *P3 = &GT; for (var i = 0; i < 1; *p += 1) { i = 1; } return GT.x; }
var r = main(); syscall(60, r);
'
# C5 / C6 (6.7.14) — `**pp OP= v` through a `**S`, as `*p OP= v` through a `*S` (6.7.11): in a fn and at top level.
crefuse "C5 **pp += 1  (a **P3)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; **pp += 1; return s.x; }
var r = main(); syscall(60, r);
'
crefuse "C6 **GPP -= 1  (top level)" "$P3Q3"'var GT = P3{5,0,0};
var GP: *P3 = &GT;
var GPP: **P3 = &GP;
**GPP -= 1;
syscall(60, GT.x);
'
# W1-W8 (6.7.15) — the refusal's full text: ONE error, no binary.
WTAIL="is refused - a struct value is not an integer or a float"
wrefuse() {  # $1 label  $2 the full refusal text after "error:<source>:L:C: "  $3 source
    printf '%s' "$3" > "$D/w.cyr"
    nrefuse=$((nrefuse+1))
    rc=0
    cat "$D/w.cyr" | "$CC" > "$D/w.bin" 2>"$D/w.err" || rc=$?
    n=$(grep -c '^error' "$D/w.err" || true)
    if [ "$rc" -ne 0 ] && [ ! -s "$D/w.bin" ] && [ "$n" -eq 1 ] && grep -qF ": $2" "$D/w.err"; then
        printf '  ok(refused): %-31s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-38s rc=%s, %s error line(s): %s\n' "$1" "$rc" "$n" "$(grep '^error' "$D/w.err" | head -2 | tr '\n' '|')"; fail=$((fail+1))
    fi
}
wrefuse "W1 **pp += 1  (the filed repro)" "compound assignment to the struct '*pp' points at $WTAIL (write \`**pp = **pp + b\`)" 'struct P3{x;y;z;}
fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; **pp += 1; return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W2 **GPP -= 1  (top level)" "compound assignment to the struct '*GPP' points at $WTAIL (write \`**GPP = **GPP + b\`)" "$P3Q3"'var GT = P3{5,0,0};
var GP: *P3 = &GT;
var GPP: **P3 = &GP;
**GPP -= 1;
syscall(60, GT.x);
'
wrefuse "W3 *(*pp) += 1" "compound assignment to the struct '*pp' points at $WTAIL (write \`**pp = **pp + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; *(*pp) += 1; return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W4 ***ppp *= 2" "compound assignment to the struct '**ppp' points at $WTAIL (write \`***ppp = ***ppp + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; var ppp: ***P3 = &pp; ***ppp *= 2; return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W5 **pp += 1  (a for step)" "compound assignment to the struct '*pp' points at $WTAIL (write \`**pp = **pp + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; for (var i = 0; i < 1; **pp += 1) { i = 1; } return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W6 **pp += 1  (a generic, two types)" "compound assignment to the struct '*pp' points at $WTAIL (write \`**pp = **pp + b\`)" "$P3Q3"'fn g<T>(pp: **P3, t: T): i64 { **pp += 1; return 0; }
fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; g(pp, 1); g(pp, 1.5); return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W7 *p += 1  (one star: unchanged)" "compound assignment to the struct 'p' points at $WTAIL (write \`*p = *p + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; *p += 1; return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W8 *(&s) -= 1  (unchanged)" "compound assignment to struct 's' $WTAIL (write \`a = a + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; *(&s) -= 1; return s.x; }
var r = main(); syscall(60, r);
'
# W9 / W10 (6.8.0, the typing3 review) — `*(&p)` is p, so `**(&p) OP= v` names what `*p OP= v` names: the struct 'p'
# points at (`*p = *p + b`), and `***(&pp)` the struct '*pp' points at. They said '*p' / '**pp' and hinted `**p = **p +
# b` (`_dst_stars`, parse/deref_store.cyr). Measured on the parent's compiler (1d0053071): RED W9 W10 (the old words).
wrefuse "W9 **(&p) += 1" "compound assignment to the struct 'p' points at $WTAIL (write \`*p = *p + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; **(&p) += 1; return s.x; }
var r = main(); syscall(60, r);
'
wrefuse "W10 ***(&pp) -= 1" "compound assignment to the struct '*pp' points at $WTAIL (write \`**pp = **pp + b\`)" "$P3Q3"'fn main(): i64 { var s: P3 = P3{1,2,3}; var p: *P3 = &s; var pp: **P3 = &p; ***(&pp) -= 1; return s.x; }
var r = main(); syscall(60, r);
'
# A13, C7-C16 (6.7.14, D17 (a)) — `*(&s) OP= v` on a struct value s: refused as `s OP= v` is, ONE error, no binary.
SMSG="is refused - a struct value is not an integer or a float (write \`a = a + b\`)"
srefuse() {  # $1 label  $2 the name the refusal names  $3 source
    printf '%s' "$3" > "$D/s.cyr"
    nrefuse=$((nrefuse+1))
    rc=0
    cat "$D/s.cyr" | "$CC" > "$D/s.bin" 2>"$D/s.err" || rc=$?
    n=$(grep -c '^error' "$D/s.err" || true)
    if [ "$rc" -ne 0 ] && [ ! -s "$D/s.bin" ] && [ "$n" -eq 1 ] && grep -qF "compound assignment to struct '$2' $SMSG" "$D/s.err"; then
        printf '  ok(refused): %-31s\n' "$1"; pass=$((pass+1))
    else
        printf '  FAIL: %-38s rc=%s, %s error line(s): %s\n' "$1" "$rc" "$n" "$(grep '^error' "$D/s.err" | head -2 | tr '\n' '|')"; fail=$((fail+1))
    fi
}
srefuse "A13 *(&s) += 10" s "$P3Q3"'fn main(): i64 { var s: P3 = P3{3,4,5}; *(&s) += 10; return s.x * 10 + s.y; }
var r = main(); syscall(60, r);
'
srefuse "C7 the filed repro verbatim" s 'struct P3 { x; y; z; }
fn main(): i64 {
    var s: P3 = P3 { 3, 4, 5 };
    *(&s) += 10;
    var t: P3 = P3 { 3, 4, 5 };
    var p: *P3 = &t;
    return s.x * 10 + s.y;
}
syscall(60, main());
'
srefuse "C8 *((&s)) -= 1" s "$P3Q3"'fn main(): i64 { var s: P3 = P3{3,4,5}; *((&s)) -= 1; return s.x; }
var r = main(); syscall(60, r);
'
srefuse "C9 *&s *= 2" s "$P3Q3"'fn main(): i64 { var s: P3 = P3{3,4,5}; *&s *= 2; return s.x; }
var r = main(); syscall(60, r);
'
srefuse "C10 *(&G) += 1  (top level)" G "$P3Q3"'var G: P3 = P3{3,4,5};
*(&G) += 1;
syscall(60, G.x);
'
srefuse "C11 *(&G) += 1  (a global, in a fn)" G "$P3Q3"'var G: P3 = P3{3,4,5};
fn main(): i64 { *(&G) += 1; return G.x; }
var r = main(); syscall(60, r);
'
srefuse "C12 *(&s) += 10  (8 B)" s 'struct S1 { v; }
fn main(): i64 { var s: S1 = S1 { 3 }; *(&s) += 10; return s.v; }
var r = main(); syscall(60, r);
'
srefuse "C13 *(&h) += 10  (16 B; was Q4)" h 'struct H { n; m; }
fn main(): i64 { var h = H { 3, 4 }; *(&h) += 10; return h.n * 10 + h.m; }
var r = main(); syscall(60, r);
'
srefuse "C14 *(&q) += 1  (a by-value param)" q "$P3Q3"'fn f(q: P3): i64 { *(&q) += 1; return q.x; }
fn main(): i64 { var s: P3 = P3{3,4,5}; return f(s); }
var r = main(); syscall(60, r);
'
srefuse "C15 *(&s) += 1  (a for step)" s "$P3Q3"'fn main(): i64 { var s: P3 = P3{3,4,5}; for (var i = 0; i < 1; *(&s) += 1) { i = 1; } return s.x; }
var r = main(); syscall(60, r);
'
srefuse "C16 *(&s) += k  (a closure capture)" s 'include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct P3 { x; y; z; }
fn main(): i64 { var s: P3 = P3 { 3, 4, 5 }; var f = |k| { *(&s) += k; return s.x; }; return fncall1(f, 1); }
var r = main(); syscall(60, r);
'

echo "acceptances — these must stay legal, with the right VALUE:"
accept "A1 p = q  (same struct type)" 'struct P3{x;y;z;}
fn main(): i64 { var p: P3 = P3{1,2,3}; var q: P3 = P3{7,8,9}; p = q; return p.z; }
var r = main(); syscall(60, r);
' 9 'struct P3{x;y;z;}
fn main(): i64 { var p: P3 = P3{1,2,3}; var q: P3 = P3{7,8,9}; p.x = q.x; p.y = q.y; p.z = q.z; return p.z; }
var r = main(); syscall(60, r);
'
accept "A2 var p: P3 = q (same type)" 'struct P3{x;y;z;}
fn main(): i64 { var q: P3 = P3{7,8,9}; var p: P3 = q; return p.z; }
var r = main(); syscall(60, r);
' 9 'struct P3{x;y;z;}
fn main(): i64 { var q: P3 = P3{7,8,9}; var p: P3; p.x = q.x; p.y = q.y; p.z = q.z; return p.z; }
var r = main(); syscall(60, r);
'
accept "A3 A = B  (same-type globals)" 'struct P3{x;y;z;}
var A = P3{1,2,3};
var B = P3{7,8,9};
A = B;
syscall(60, A.z);
' 9 'struct P3{x;y;z;}
var A = P3{1,2,3};
var B = P3{7,8,9};
A.x = B.x;
A.y = B.y;
A.z = B.z;
syscall(60, A.z);
'
accept "A4 pointer-mode src still binds" 'struct P3{x;y;z;}
fn mk3(x,y,z): P3 { var p: P3; p.x=x; p.y=y; p.z=z; return p; }
fn main(): i64 { var q: P3 = mk3(7,8,9); var p: P3 = q; return p.z; }
var r = main(); syscall(60, r);
' 9 'struct P3{x;y;z;}
fn mk3(x,y,z): P3 { var p: P3; p.x=x; p.y=y; p.z=z; return p; }
fn main(): i64 { var q: P3 = mk3(7,8,9); return q.z; }
var r = main(); syscall(60, r);
'
accept "A5 f64v2 = f64v2" 'fn main(): i64 { var a: f64v2; var b: f64v2; store64(&a, 41); b = a; return load64(&b); }
var r = main(); syscall(60, r);
' 41 'fn main(): i64 { var a: f64v2; store64(&a, 41); return load64(&a); }
var r = main(); syscall(60, r);
'
accept "A6 by-value struct param copy" 'struct P3{x;y;z;}
fn take(p: P3): i64 { var q: P3 = P3{0,0,0}; q = p; return q.z; }
fn main(): i64 { var a: P3 = P3{1,2,3}; return take(a); }
var r = main(); syscall(60, r);
' 3 'struct P3{x;y;z;}
fn take(p: P3): i64 { return p.z; }
fn main(): i64 { var a: P3 = P3{1,2,3}; return take(a); }
var r = main(); syscall(60, r);
'
# A8 — the filed repro, verbatim (issues/archived/2026-10-13-struct-value-into-pointer-global-destination-decision.md):
# 11 = 1 (the local copies) + 2 (`GP = l` copied into GS) + 8 (the parameter copies); 13 through 6.7.10.
accept "A8 GP = l copies into *GP (filed)" 'struct S { a; b; }
var GS = S { 0, 0 };
var GP: *S = 0;
fn viap(q: *S, l: S): i64 { q = l; return 0; }
fn main(): i64 {
    GP = &GS;
    var t: S; t.a = 0; t.b = 0;
    var lp: *S = &t;
    var l: S; l.a = 5; l.b = 8;
    lp = l;
    var r = (t.a == 5 && t.b == 8);
    GP = l;
    r = r + (GS.a == 5) * 2 + (GP == 5) * 4;
    var u: S; u.a = 0; u.b = 0; viap(&u, l); return r + (u.a == 5 && u.b == 8) * 8;
}
syscall(60, main());
' 11 'struct S { a; b; }
var GS = S { 0, 0 };
var GP: *S = 0;
fn main(): i64 {
    GP = &GS;
    var l: S; l.a = 5; l.b = 8;
    GP.a = l.a; GP.b = l.b;
    return 1 + (GS.a == 5) * 2 + (GP == 5) * 4 + 8;
}
syscall(60, main());
'
accept "A9 GP = &x still rebinds" "$PS"'fn main(): i64 { var x: P3 = P3{7,8,9}; GP = &x; return GP.z + GT.z; }
var r = main(); syscall(60, r);
' 9 "$PS"'fn main(): i64 { var x: P3 = P3{7,8,9}; var q = &x; return load64(q + 16) + GT.z; }
var r = main(); syscall(60, r);
'
# A10 / A11 — issues/archived/2026-10-11-deref-store-through-struct-pointer-decision.md's repros, verbatim: 90 (the whole
# 16 B struct; 42 through 6.7.10, only x copied) and 77 (a zero-size struct stores nothing; 0 through 6.7.10).
accept "A10 *p = l copies 16 B (filed)" 'struct P2 { x; y; }
var G: P2 = P2 { 1, 2 };
fn run(): i64 { var l: P2 = P2 { 40, 50 }; var p: *P2 = &G; *p = l; return 0; }
var rr = run();
syscall(60, G.x + G.y);   # actual 42 (only x copied) · 90 for a whole-struct copy · 3 if nothing is stored
' 90 'struct P2 { x; y; }
var G: P2 = P2 { 1, 2 };
fn run(): i64 { var l: P2 = P2 { 40, 50 }; var p: *P2 = &G; p.x = l.x; p.y = l.y; return 0; }
var rr = run();
syscall(60, G.x + G.y);
'
accept "A11 *p = l, zero-size (filed)" 'struct E { }
var G: E = E { };
var N1: i8 = 77;
fn run(): i64 { var l: E; var p: *E = &G; *p = l; return 0; }
var rr = run();
syscall(60, N1);          # actual 0 · 77 if nothing (or the zero bytes of E) is stored
' 77 'struct E { }
var G: E = E { };
var N1: i8 = 77;
fn run(): i64 { var l: E; var p: *E = &G; return 0; }
var rr = run();
syscall(60, N1);
'
# A12 (6.7.13) — `*(&l) = v` / `*&G = v` copy the struct `l` / `G` names (through 6.7.12 one word: l.z
# stale). A13 (6.7.13 kept 6.7.5's first-word op for `*(&s) OP= v`) is refused since 6.7.14: with C7-C16, below.
accept "A12 *(&l) = v, *&G = v copy the struct" "$P3Q3"'var G: P3 = P3{0,0,0};
fn main(): i64 { var v: P3 = P3{1,2,3}; var l: P3 = P3{0,0,0}; *(&l) = v; *&G = v; v.z = 0; return l.z * 10 + G.z; }
var r = main(); syscall(60, r);
' 33 "$P3Q3"'var G: P3 = P3{0,0,0};
fn main(): i64 { var v: P3 = P3{1,2,3}; var l: P3 = P3{0,0,0}; l.z = v.z; G.z = v.z; return l.z * 10 + G.z; }
var r = main(); syscall(60, r);
'
# A14 (6.7.14) — `**pp = u` through a `**P2` copies the whole struct (56; through 6.7.13 one word: 54).
accept "A14 **pp = u copies the struct" 'struct P2 { x; y; }
fn main(): i64 { var s = P2 { 3, 4 }; var p: *P2 = &s; var pp: **P2 = &p; var u = P2 { 5, 6 }; **pp = u; return s.x * 10 + s.y; }
var r = main(); syscall(60, r);
' 56 'struct P2 { x; y; }
fn main(): i64 { var s = P2 { 3, 4 }; var p: *P2 = &s; var u = P2 { 5, 6 }; p.x = u.x; p.y = u.y; return s.x * 10 + s.y; }
var r = main(); syscall(60, r);
'
# A15 / A16 (6.7.14) — `*(&h) OP= v` with h a HANDLE (its `&h` is the slot holding the address) and with a scalar n
# stays 6.7.5's word op: the handle's pointer moves by 8, n becomes 15.
accept "A15 *(&h) += 8  (a handle: its slot)" 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct P3 { x; y; z; }
fn main(): i64 { alloc_init(); var h: P3 = alloc(24); var a = h; *(&h) += 8; return h - a; }
var r = main(); syscall(60, r);
' 8 'include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct P3 { x; y; z; }
fn main(): i64 { alloc_init(); var h = alloc(24); var a = h; h = h + 8; return h - a; }
var r = main(); syscall(60, r);
'
accept "A16 *(&n) += 10  (a scalar)" 'fn main(): i64 { var n = 5; *(&n) += 10; return n; }
var r = main(); syscall(60, r);
' 15 'fn main(): i64 { var n = 5; n = n + 10; return n; }
var r = main(); syscall(60, r);
'
# A7 — a SCALAR source is a different rule (a warning, since before 6.6.6) and must not have
# been swept into the new error. Checked directly rather than through accept(): the point is
# the absence of the refusal, and the value it stores is the pre-existing behaviour.
printf '%s' 'struct P3{x;y;z;}
fn main(): i64 { var p: P3 = P3{1,2,3}; var s = 5; p = s; return p.x; }
var r = main(); syscall(60, r);
' > "$D/a7.cyr"
a7=$(_run "$D/a7.cyr")
naccept=$((naccept+1))
if grep -q "$MSG" "$D/a.err" 2>/dev/null; then
    printf '  FAIL: %-38s a scalar source was swept into the new error\n' "A7 scalar src still only warns"
    fail=$((fail+1))
elif [ "$a7" = "5" ]; then
    printf '  ok(accepted): %-30s exit=5, warning only\n' "A7 scalar src still only warns"; pass=$((pass+1))
else
    printf '  FAIL: %-38s exit=%s, want 5\n' "A7 scalar src still only warns" "$a7"; fail=$((fail+1))
fi

# PN1-PN10 (6.7.16, issues/archived/2026-10-19-pointer-struct-source-refusal-names-call-argument.md): a `*T` struct source that is
# no dereference, refused into a struct of another type, is named AS THE SOURCE SPELLS IT — `l = gq(&q)` 'gq(&q)' (it was
# 'q', the call's argument: the chain's last name), `o.s = gq(&q)` 'gq(&q)', `l = h.pq` 'h.pq' (it was 'pq'), `return
# gq(&q);` `gq(&q)` (it was `q`) — as 6.7.16 names a dereference and 6.7.15 an argument. PN1 the filed repro verbatim
# (its four errors, the whole lines); PN2 pointer arithmetic (the pointer operand's side, 'gq(&q)'); PN3 wrapped
# `(gq(&q))`; PN4 a method `w.mq()`; PN5 a small-struct return `return gq1(&q);` (8 B, `_ret_small_ptr`); PN6 top
# level `GL = gq(&GQ);`; PN7 a for step into a field. Controls: PN8 `l = GP` keeps 'GP', PN9 `l = *pq` keeps '*pq',
# PN10 `return &q;` keeps `&q`. Each ONE line per error, no binary, on the x86_64, aarch64, cx and PE compilers (the
# frontend's words; the cross compilers built from this tree). Mutation (2026-10-20, CYCC=the compiler before the
# fix): RED 7 — PN1-PN7 name the last identifier.
"$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ] || { echo "FAIL: src/main_aarch64.cyr did not build"; exit 1; }
"$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] || { echo "FAIL: src/main_cx.cyr did not build"; exit 1; }
chmod +x "$D/cc_a64" "$D/cc_cx"
pnrefuse() {  # $1 label  $2 the error lines, in order (after "error:<source>:")  $3 source
    printf '%s' "$3" > "$D/pn.cyr"
    printf '%s\n' "$2" | sed 's/^/error:<source>:/' > "$D/pn.want"
    nrefuse=$((nrefuse+1))
    _pnok=1
    for leg in x86_64 aarch64 cx pe; do
        rc=0
        case $leg in
            x86_64)  "$CC" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || rc=$? ;;
            aarch64) "$D/cc_a64" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || rc=$? ;;
            cx)      "$D/cc_cx" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || rc=$? ;;
            pe)      CYRIUS_TARGET_WIN=1 "$CC" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || rc=$? ;;
        esac
        grep '^error' "$D/pn.err" > "$D/pn.got" || true
        if [ "$rc" -eq 0 ]; then printf '  FAIL: %-38s compiled (rc 0) (%s)\n' "$1" "$leg"; _pnok=0
        elif ! cmp -s "$D/pn.got" "$D/pn.want"; then printf '  FAIL: %-38s (%s) got: %s\n' "$1" "$leg" "$(tr '\n' '|' < "$D/pn.got")"; _pnok=0
        elif [ -s "$D/pn.bin" ]; then printf '  FAIL: %-38s refused, but a binary was written (%s)\n' "$1" "$leg"; _pnok=0
        fi
    done
    if [ "$_pnok" -eq 1 ]; then printf '  ok(refused): %-31s (x86_64 aarch64 cx pe)\n' "$1"; pass=$((pass+1)); else fail=$((fail+1)); fi
}
PNH='include "lib/syscalls.cyr"
struct Q3 { a; b; c; }
struct P3 { x; y; z; }
struct Q1 { a; }
struct P1 { x; }
struct O { s: P3; n; }
struct H { k; pq: *Q3; }
impl H { fn mq(self): *Q3 { return self.pq; } }
fn gq(p: *Q3): *Q3 { return p; }
fn gq1(p: *Q1): *Q1 { return p; }
var GQ = Q3 { 1, 2, 3 };
var GL = P3 { 4, 5, 6 };
var GP: *Q3 = &GQ;
'
pnrefuse "PN1 the filed repro, verbatim" "7:48: cannot copy 'gq(&q)' into a variable of a different struct/vector type: 'l'
8:43: cannot copy 'gq(&q)' into a struct field of a different struct type: 's'
9:67: cannot copy 'h.pq' into a variable of a different struct/vector type: 'l'
10:33: a fn returning the struct \`P3\` takes a value of that struct, or a pointer to one — got \`gq(&q)\` (a \`*Q3\`)" 'include "lib/syscalls.cyr"
struct Q3 { a; b; c; }
struct P3 { x; y; z; }
struct O { s: P3; n; }
struct H { k; pq: *Q3; }
fn gq(p: *Q3): *Q3 { return p; }
fn f1(): i64 { var q: Q3; var l: P3; l = gq(&q); return l.x; }
fn f2(): i64 { var q: Q3; var o: O; o.s = gq(&q); return o.n; }
fn f3(): i64 { var q: Q3; var h: H; h.pq = &q; var l: P3; l = h.pq; return l.x; }
fn f4(): P3 { var q: Q3; return gq(&q); }
syscall(60, f1());
'
pnrefuse "PN2 l = gq(&q) + 1" "14:51: cannot copy 'gq(&q)' into a variable of a different struct/vector type: 'l'" "$PNH"'fn f(): i64 { var q: Q3; var l: P3; l = gq(&q) + 1; return l.x; }
'
pnrefuse "PN3 l = (gq(&q))" "14:48: cannot copy 'gq(&q)' into a variable of a different struct/vector type: 'l'" "$PNH"'fn f(): i64 { var q: Q3; var l: P3; l = (gq(&q)); return l.x; }
'
pnrefuse "PN4 l = w.mq(), a method" "14:68: cannot copy 'w.mq()' into a variable of a different struct/vector type: 'l'" "$PNH"'fn f(): i64 { var q: Q3; var w: H; w.pq = &q; var l: P3; l = w.mq(); return l.x; }
'
pnrefuse "PN5 return gq1(&q); (8 B)" "14:32: a fn returning the struct \`P1\` takes a value of that struct, or a pointer to one — got \`gq1(&q)\` (a \`*Q1\`)" "$PNH"'fn f(): P1 { var q: Q1; return gq1(&q); }
'
pnrefuse "PN6 GL = gq(&GQ); top level" "14:13: cannot copy 'gq(&GQ)' into a variable of a different struct/vector type: 'GL'" "$PNH"'GL = gq(&GQ);
'
pnrefuse "PN7 step o.s = gq(&GQ)" "14:61: cannot copy 'gq(&GQ)' into a struct field of a different struct type: 's'" "$PNH"'fn f(): i64 { var o: O; var i = 0; for (i = 0; i < 1; o.s = gq(&GQ)) { i = i + 1; } return 0; }
'
pnrefuse "PN8 l = GP (control)" "14:32: cannot copy 'GP' into a variable of a different struct/vector type: 'l'" "$PNH"'fn f(): i64 { var l: P3; l = GP; return l.x; }
'
pnrefuse "PN9 l = *pq (control)" "14:59: cannot copy '*pq' into a variable of a different struct/vector type: 'l'" "$PNH"'fn f(): i64 { var q: Q3; var pq: *Q3 = &q; var l: P3; l = *pq; return l.x; }
'
pnrefuse "PN10 return &q; (control)" "14:43: a fn returning the struct \`P1\` takes a value of that struct, or a pointer to one — got \`&q\` (a \`*Q1\`)" "$PNH"'fn f(): P1 { var q: Q1; var h: P1; return &q; }
'

# GW (6.7.17, met beside the user's D17): a refused copy from a struct GLOBAL of another type printed "assigning non-pointer
# to typed pointer" beside its refusal — `GP = GU;` / `p = GU;` into a `*P`, `t = GU;` into an inline P, after the
# first statement and in a for step (`_agc_refd` marks the statement refused). gwrefuse: the one error line on the
# four compilers, and no warning.
gwrefuse() {  # $1 label  $2 the error line (after "error:<source>:")  $3 source
    printf '%s' "$3" > "$D/pn.cyr"
    for leg in x86_64 aarch64 cx pe; do
        case $leg in
            x86_64)  "$CC" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || true ;;
            aarch64) "$D/cc_a64" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || true ;;
            cx)      "$D/cc_cx" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || true ;;
            pe)      CYRIUS_TARGET_WIN=1 "$CC" < "$D/pn.cyr" > "$D/pn.bin" 2> "$D/pn.err" || true ;;
        esac
        if grep -q '^warning' "$D/pn.err"; then
            printf '  FAIL: %-38s a warning beside it (%s): %s\n' "$1" "$leg" "$(grep '^warning' "$D/pn.err" | head -1)"
            nrefuse=$((nrefuse+1)); fail=$((fail+1)); return
        fi
    done
    pnrefuse "$1" "$2" "$3"
}
GWH='struct P { a; b; }
struct U { c; d; }
var GU = U { 7, 2 };
var GT = P { 1, 1 };
var GP: *P = &GT;
'
gwrefuse "GW1 GP = GU; (a *P global)" "6:23: cannot copy 'GU' into a variable of a different struct/vector type: 'GP'" "$GWH"'fn main(): i64 { GP = GU; return 0; } syscall(60, main());
'
gwrefuse "GW2 p = GU; (a *P local)" "6:39: cannot copy 'GU' into a variable of a different struct/vector type: 'p'" "$GWH"'fn main(): i64 { var p: *P = &GT; p = GU; return 0; } syscall(60, main());
'
gwrefuse "GW3 t = GU; (an inline P local)" "6:42: cannot copy 'GU' into a variable of a different struct/vector type: 't'" "$GWH"'fn main(): i64 { var t = P { 1, 1 }; t = GU; return 0; } syscall(60, main());
'
gwrefuse "GW4 after the first top-level statement" "8:6: cannot copy 'GU' into a variable of a different struct/vector type: 'GP'" "$GWH"'var k = 0;
k = 1;
GP = GU;
syscall(60, 0);
'
gwrefuse "GW5 a for step" "6:46: cannot copy 'GU' into a variable of a different struct/vector type: 'GP'" "$GWH"'fn main(): i64 { for (var i = 0; i < 1; GP = GU) { i = 1; } return 0; } syscall(60, main());
'

# NW1-NW6 (6.7.17) — an assignment refused for its struct type is ONE diagnostic: `pp = mkq();` into a `*P`, `h = GQ;`
# into a `P` handle from an inline struct global, `h = w.q2;` / `l = w.q;` from a struct-typed field each gave "assigning
# non-pointer to typed pointer" beside the refusal (the statement judged the value the refusal had named). The error
# lines as `pnrefuse` reads them, and no `^warning`, on the x86_64, aarch64, cx and PE compilers. Mutation (2026-10-22,
# CYCC=the compiler before the fix): RED 6 — each the warning beside, on the x86_64 and PE legs (CYCC's own; the
# aarch64 / cx compilers are built from the tree).
nwrefuse() {  # $1 label  $2 the error lines, in order (after "error:<source>:")  $3 source
    printf '%s' "$3" > "$D/nw.cyr"
    printf '%s\n' "$2" | sed 's/^/error:<source>:/' > "$D/nw.want"
    nrefuse=$((nrefuse+1))
    _nwok=1
    for leg in x86_64 aarch64 cx pe; do
        rc=0
        case $leg in
            x86_64)  "$CC" < "$D/nw.cyr" > "$D/nw.bin" 2> "$D/nw.err" || rc=$? ;;
            aarch64) "$D/cc_a64" < "$D/nw.cyr" > "$D/nw.bin" 2> "$D/nw.err" || rc=$? ;;
            cx)      "$D/cc_cx" < "$D/nw.cyr" > "$D/nw.bin" 2> "$D/nw.err" || rc=$? ;;
            pe)      CYRIUS_TARGET_WIN=1 "$CC" < "$D/nw.cyr" > "$D/nw.bin" 2> "$D/nw.err" || rc=$? ;;
        esac
        grep '^error' "$D/nw.err" > "$D/nw.got" || true
        if [ "$rc" -eq 0 ]; then printf '  FAIL: %-38s compiled (rc 0) (%s)\n' "$1" "$leg"; _nwok=0
        elif ! cmp -s "$D/nw.got" "$D/nw.want"; then printf '  FAIL: %-38s (%s) got: %s\n' "$1" "$leg" "$(tr '\n' '|' < "$D/nw.got")"; _nwok=0
        elif grep -q '^warning' "$D/nw.err"; then printf '  FAIL: %-38s a warning beside the refusal (%s): %s\n' "$1" "$leg" "$(grep '^warning' "$D/nw.err" | head -1)"; _nwok=0
        elif [ -s "$D/nw.bin" ]; then printf '  FAIL: %-38s refused, but a binary was written (%s)\n' "$1" "$leg"; _nwok=0
        fi
    done
    if [ "$_nwok" -eq 1 ]; then printf '  ok(refused): %-31s (x86_64 aarch64 cx pe, no warning)\n' "$1"; pass=$((pass+1)); else fail=$((fail+1)); fi
}
NWH='include "lib/syscalls.cyr"
struct Q1 { a; }
struct Q2 { a; b; }
struct P { x; y; }
struct WQ { q: Q1; q2: Q2; n; }
fn mkq(): Q1 { var q: Q1; q.a = 5; return q; }
var GQ: Q1 = Q1 { 5 };
var GPP: *P = 0;
'
nwrefuse "NW1 pp = mkq() into a *P" "9:47: cannot copy 'mkq' into a variable of a different struct/vector type: 'pp'" "$NWH"'fn f(): i64 { var x: P; var pp: *P = &x; pp = mkq(); return pp.x; }
'
nwrefuse "NW2 h = GQ into a P handle" "9:41: cannot copy 'GQ' into a variable of a different struct/vector type: 'h'" "$NWH"'fn f(): i64 { var h: P = alloc(16); h = GQ; return h.x; }
'
nwrefuse "NW3 h = w.q2 into a P handle" "9:56: cannot copy 'q2' into a variable of a different struct/vector type: 'h'" "$NWH"'fn f(): i64 { var w: WQ; var h: P = alloc(16); h = w.q2; return h.x; }
'
nwrefuse "NW4 l = w.q into an inline P" "9:43: cannot copy 'q' into a variable of a different struct/vector type: 'l'" "$NWH"'fn f(): i64 { var w: WQ; var l: P; l = w.q; return l.x; }
'
nwrefuse "NW5 a for step pp = mkq()" "9:77: cannot copy 'mkq' into a variable of a different struct/vector type: 'pp'" "$NWH"'fn f(): i64 { var x: P; var pp: *P = &x; var i = 0; for (i = 0; i < 1; pp = mkq()) { i = 1; } return 0; }
'
nwrefuse "NW6 GPP = mkq() at top level" "9:7: cannot copy 'mkq' into a variable of a different struct/vector type: 'GPP'" "$NWH"'GPP = mkq();
'

# Anti-vacuous: a rewritten row list must move these, and a `refuse`/`accept` helper that
# silently stopped running would leave them at 0.
[ "$nrefuse" -ge 84 ] || { echo "FAIL: only $nrefuse refusal rows ran (floor 84)"; fail=$((fail+1)); }   # 6.7.17: GW (vala) + NW (valb); 6.7.15: + R29-R32, W1-W8; 6.7.16: + R33, R34, R35, R36, PN1-PN10; 6.7.17: + NW1-NW6; 6.8.0: + W9, W10
[ "$naccept" -ge 15 ] || { echo "FAIL: only $naccept acceptance rows ran (floor 15)"; fail=$((fail+1)); }
# And the message this gate greps for must still be the one the compiler emits, spelled in
# exactly one place in src/ — a reworded diagnostic with an unchanged gate greps for nothing
# and every refusal row would report "not refused", which is loud; this says why.
n=$(grep -c "$MSG" src/common/util.cyr || true)
[ "$n" -ge 1 ] || { echo "FAIL: src/common/util.cyr no longer spells '$MSG' — reworded?"; fail=$((fail+1)); }

echo "struct_copy_type_checked: $pass passed, $fail failed ($nrefuse refusals, $naccept acceptances)"
[ "$fail" -eq 0 ]
