#!/bin/sh
# Gate: a `: stack` pair forwarded by a fn is a pair to a caller ABOVE it, whatever spells the receiver (6.7.23, met in the
# names review).
#
# THE DEFECT. A caller above reads the forwarder from its tokens (`_pair_prescan`). A receiver those did not type fell back
# to "the one `T_h` every struct agrees on"; with two structs whose `h` disagree there is none, the forwarder carried no
# flag, and the caller's `?` took the pair for a box and dereferenced the tag (rc 139, no message), or `var v = f(d);`
# kept the tag in silence. Through a generic, `return gen<Q>(q, d);`, the same, with a false mixed-return warning beside it.
#
# ROWS. Q's `h` returns a pair, W's one value. `both` compiles the caller below the forwarder (the parser's own answer) and
# above it (the scan's): no message, exit 5 each.
#   G  a generic at the binding its call makes: explicit, inferred, by `*T`, its second type parameter, a bound, through a
#      second generic, recursive, mutual, a generic method, one whose own local is a copy, carriers `Box<T>` / `*Box<T>`;
#      the two bindings of one generic in one program; a single bind of one is refused, of the other is not
#   R  a receiver: a copied name, in parentheses, twice, a global's, a `*Q` local, a method's and an operator's result, a
#      generic struct's field (by annotation and by literal), an operator over `self`, a generic one too
#   O  `(a + b).h(d)`: `?`, both values bound, a single bind refused - the parser did not read that one itself
#   W  a generic that mixes a pair and one value at its binding is warned about once, by its own name
# On every target: tests/tcyr/crossos/pair_question_forward.tcyr.
#
# mutant: gen_by_template src/frontend/parse/pair_scan.cyr _tok_fn_flags "return fl | _tok_gen_pair(S, a, t, fi);" => "return fl;" -> "G explicit"
# mutant: param_unbound src/frontend/parse/pair_scan.cyr _tok_type_sid "var r = _gpb_sid(TOKVAL(S, k));" => "var r = 0;" -> "G explicit"
# mutant: targ_unbound src/frontend/parse/pair_scan.cyr _tok_gen_tp_sid "r = _gpb_sid(TOKVAL(S, k));" => "r = 0;" -> "G through a second generic"
# mutant: recursion_unseen src/frontend/parse/pair_scan.cyr _tok_gen_pair "vec_set(_gpb_v, b + 3, 2);" => "" -> "G a recursive one"
# mutant: one_binding src/frontend/parse/pair_scan.cyr _gpb_find " && vec_get(_gpb_v, b + 1) == c0" => "" -> "G two bindings"
# mutant: gen_return_plain src/frontend/parse/pair_check.cyr _ret_is_variant "if (_tok_fn_pair(S, a, t, rf) == 1) { return 0; }" => "" -> "G explicit"
# mutant: chain_return_plain src/frontend/parse/pair_check.cyr _riv_chain "if (_tok_fn_pair(S, a, t, rf) == 1) { return 0; }" => "if ((GFLG(S, rf) & 256) != 0) { return 0; }" -> "G a generic method ending a chain"
# mutant: copy_untyped src/frontend/parse/pair_scan.cyr _tok_decl_sid "if (_pbw_on == 1) { r = _tok_vinit_sid(S, a, i + 2, r); }" => "" -> "R a copied name"
# mutant: pointer_untyped src/frontend/parse/pair_scan.cyr _tok_decl_sid "if (pt != 3 || _pbw_on == 1) {" => "if (pt != 3) {" -> "R a pointer local"
# mutant: instance_unread src/frontend/parse/pair_scan.cyr _tok_type_sid "if (_gs_p1end == 0) { return r; }" => "return r;" -> "R a generic struct's field"
# mutant: carrier_by_base src/frontend/parse/pair_scan.cyr _tok_sc_name "if (_pbw_on == 1) { is = _tok_vinit_sid(S, a, d + 2, is); }" => "" -> "G a struct carrier"
# mutant: op_unread src/frontend/parse/pair_check.cyr _mco_chain "_mch_opr = 1;" => "" -> "O its"
# mutant: self_unread src/frontend/parse/fn/generic.cyr _gs_iself "if (fi < 0) { return _tok_iself(S, a, r); }" => "if (fi < 0) { return 0; }" -> "R a generic operator over self"
# mutant: gen_unwarned src/frontend/parse/pair_check.cyr _warn_mixed_pair_returns "    _warn_mixed_gens(S);" => "" -> "W a generic"
# mutant: gen_warned_twice src/frontend/parse/pair_check.cyr _warn_mixed_gens "if (_gpb_first(b) == 1) {" => "if (1 == 1) {" -> "W a generic"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: pair_scan_types_receivers: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: pair_scan_types_receivers: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: pair_scan_types_receivers: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$ROOT/tests/gates/gate.inc"

compile() { printf "$1" > "$T/m.cyr"; rc=0; ( cd "$T" && timeout 60 "$CC" < m.cyr > m.bin 2> m.err ) || rc=$?; }
said() { grep -E 'undefined|error|warning' "$T/m.err" | head -2 | tr '\n' '|'; }
# runs <row> <want exit> <printf-fmt>: compiles with no message at all
runs() {
    compile "$3"
    if [ "$rc" != 0 ] || [ ! -s "$T/m.bin" ]; then bad "$1: does not compile (rc $rc): $(said)"; return; fi
    if grep -qE 'error|warning' "$T/m.err"; then bad "$1: $(said)"; return; fi
    chmod +x "$T/m.bin"; got=0; timeout 10 "$T/m.bin" || got=$?
    if [ "$got" = "$2" ]; then ok "$1"; else bad "$1: exit $got, want $2"; fi
}
# says <row> <want rc> <text of its one message> <printf-fmt>
says() {
    compile "$4"; n=$(grep -cE '^(error|warning):' "$T/m.err")
    if [ "$rc" = "$2" ] && [ "$n" = 1 ] && grep -E '^(error|warning):' "$T/m.err" | grep -qF "$3"; then ok "$1"
    else bad "$1: rc $rc, $n message(s), want rc $2 and one: $3: $(said)"; fi
}
H='enum Res: stack { Yes(v); No(e); }\nstruct Q { a; }\nstruct W { a; }\nimpl Q { fn h(self, d) { if (d == 0) { return No(9); } return Yes(self.a / d); } fn cp(self): Q { var r = Q { self.a }; return r; } }\nimpl W { fn h(self, d): i64 { return d; } }\nfn Q_add(a: Q, b: Q): Q { var r = Q { a.a }; return r; }\nstruct Box<T> { v: T; }\nstruct M { z; }\nvar gq = Q { 8 };\n'
FW='fn fwd(d) { var v = viag(d)?; return Yes(v + 1); }\n'
E='var t, v = fwd(2);\nsyscall(60, t * 100 + v);\n'
both() { runs "$1, the caller below" 5 "$H$2$FW$E"; runs "$1, the caller above" 5 "$H$FW$2$E"; }
V='fn viag(d) { var q = Q { 8 }; '
GEN='fn gen<T>(x: T, d) { return x.h(d); }\n'

both "G explicit" "$GEN${V}return gen<Q>(q, d); }\n"
both "G inferred" "$GEN${V}return (gen(q, d)); }\n"
both "G by a pointer" "fn gen<T>(x: *T, d) { return x.h(d); }\n${V}return gen(&q, d); }\n"
both "G its second type parameter" "fn gen<A, B>(y: A, x: B, d) { return x.h(d); }\n${V}var w = W { 3 }; return gen<W, Q>(w, q, d); }\n"
both "G a bound" "trait Tr { fn k(self, d); }\nimpl Tr for Q { fn k(self, d) { return Yes(self.a / d); } }\nimpl W { fn k(self, d): i64 { return 1; } }\nfn gen<T: Tr>(x: T, d) { return x.k(d); }\n${V}return gen(q, d); }\n"
both "G through a second generic" "${GEN}fn mid<U>(x: U, d) { return gen<U>(x, d); }\n${V}return mid<Q>(q, d); }\n"
both "G a recursive one" "fn gen<T>(x: T, d) { if (d > 50) { return gen<T>(x, d - 1); } return x.h(d); }\n${V}return gen<Q>(q, d); }\n"
both "G two that call each other" "fn ga<T>(x: T, d) { if (d > 50) { return gb<T>(x, d - 1); } return x.h(d); }\nfn gb<T>(x: T, d) { return ga<T>(x, d); }\n${V}return gb<Q>(q, d); }\n"
both "G a generic method" "impl M { fn m<T>(self, x: T, d) { return x.h(d); } }\n${V}var m = M { 1 }; return m.m(q, d); }\n"
both "G a generic method, explicit" "impl M { fn m<T>(self, x: T, d) { return x.h(d); } }\n${V}var m = M { 1 }; return m.m<Q>(q, d); }\n"
both "G a generic method ending a chain" "struct MM { m: M; }\nimpl M { fn m<T>(self, x: T, d) { return x.h(d); } }\n${V}var m = M { 1 }; var mm = MM { m }; return mm.m.m(q, d); }\n"
both "G a copy in its body" "fn gen<T>(x: T, d) { var y = x; return y.h(d); }\n${V}return gen(q, d); }\n"
both "G a struct carrier" "fn gen<T>(b: Box<T>, d) { return b.v.h(d); }\n${V}var b = Box<Q> { q }; return gen(b, d); }\n"
both "G a carrier by pointer" "fn gen<T>(b: *Box<T>, d) { return b.v.h(d); }\n${V}var b = Box<Q> { q }; return gen(&b, d); }\n"
TW='fn t2(d): i64 { var v = viaw(d); return v + 1; }\n'
VW='fn viaw(d): i64 { var w = W { 8 }; return gen<W>(w, d); }\n'
runs "G two bindings of one generic" 53 "$H$FW$TW$GEN$VW${V}return gen<Q>(q, d); }\nvar t, v = fwd(2);\nsyscall(60, v * 10 + t2(2));\n"
says "G a single bind of the pair" 1 "a \`: stack\` enum returns two values — bind both" "${H}fn t2(d): i64 { var v = viag(d); return v; }\n$GEN${V}return gen<Q>(q, d); }\nsyscall(60, 0);\n"

both "R a copied name" "${V}var y = q; return y.h(d); }\n"
both "R a copied name in parentheses" "${V}var y = (q); return y.h(d); }\n"
both "R a copy of a copy" "${V}var y = q; var z = y; return z.h(d); }\n"
both "R a copied global" "fn viag(d) { var y = gq; return y.h(d); }\n"
both "R a pointer local" "${V}var y: *Q = &q; return y.h(d); }\n"
both "R a method's result" "${V}var y = q.cp(); return y.h(d); }\n"
both "R an operator's result" "${V}var y = q + q; return y.h(d); }\n"
both "R an operator over self" "impl Q { fn s(self, d) { var y = self.cp() + self.cp(); return y.h(d); } }\nimpl W { fn s(self, d): i64 { return d; } }\n${V}return q.s(d); }\n"
both "R a generic operator over self" "fn Q_sub<U>(l: Q, r: U): Q { var x = Q { l.a }; return x; }\nimpl Q { fn s(self, d) { var y = self.cp() - 3; return y.h(d); } }\nimpl W { fn s(self, d): i64 { return d; } }\n${V}return q.s(d); }\n"
both "R a generic struct's field" "${V}var b = Box<Q> { q }; return b.v.h(d); }\n"
both "R a generic struct parameter's field" "fn viab(b: Box<Q>, d) { return b.v.h(d); }\n${V}var b = Box<Q> { q }; return viab(b, d); }\n"

runs "O its \`?\`" 5 "${H}fn fwd(d) { var q = Q { 8 }; var v = (q + q).h(d)?; return Yes(v + 1); }\n$E"
runs "O its two values" 4 "${H}fn f(d): i64 { var q = Q { 8 }; var t, v = (q + q + q).h(d); return t * 100 + v; }\nsyscall(60, f(2));\n"
says "O its single bind" 1 "a \`: stack\` enum returns two values — bind both" "${H}fn f(d): i64 { var q = Q { 8 }; var v = (q + q).h(d); return v; }\nsyscall(60, f(2));\n"
both "O forwarded" "${V}return (q + q).h(d); }\n"

says "W a generic that mixes at its bindings" 0 "\`gen\` returns a \`: stack\` pair on another path but a SINGLE value here" "${H}struct N { a; }\nimpl N { fn h(self, d) { return Yes(d); } }\nfn gen<T>(x: T, d) { if (d > 50) { return 7; } return x.h(d); }\nfn viag(d) { var q = Q { 8 }; return gen<Q>(q, d); }\nfn vian(d) { var n = N { 8 }; return gen<N>(n, d); }\nvar t, v = viag(2);\nvar t1, v1 = vian(2);\nsyscall(60, v + v1);\n"
runs "W none where it is one value at each" 2 "$H$GEN${VW}syscall(60, viaw(2));\n"

[ "$GATE_ROWS" -ge 59 ] || [ "$GATE_FAILS" -gt 0 ] || bad "only $GATE_ROWS rows ran, want 59"
if [ "$GATE_FAILS" = 0 ]; then echo "PASS: pair_scan_types_receivers — $GATE_ROWS rows: a forwarded pair is a pair to the caller above it, through a generic's binding and every receiver the parser types"; exit 0; fi
echo "FAIL: pair_scan_types_receivers — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows failed"
exit 1
