#!/bin/sh
# stack_enum_mixed_return_warning.sh — 6.6.9 bite 3. The mixed-return warning ("returns a
# `: stack` pair on another path but a SINGLE value here") fires on a dropped TAG, and not on
# a nullary variant, which IS a whole value.
#
# ⛔ WHY. `_warn_mixed_pair_returns` (src/frontend/parse/pair_check.cyr) treated `return IDENT(...)` as
# a pair return only when the callee had fn flag 256. Nullary `: stack` variant constructors
# (`None()`, any `Nope();`) never get 256, and correctly so, because they return the tag
# alone. So `return None();` beside `return Some(v);` was reported as a dropped tag and
# told to `return Err(x);`, which is wrong for an Option. The code was correct; the warning
# fired on every build. kybernet 1.6.20 shipped with it on its PID-1 signal path, and
# agnodrm's audit (scripts/audit.sh) FAILS a build on that text, so for any consumer that
# adopts Option it breaks the build. 6.6.9 marks nullary stack-variant constructors with
# fn flag 512 and treats `return <nullary>()` / `return <nullary>;` as whole variants.
#
# Anti-vacuous rows: the dropped-tag shapes still warn — a forwarded payload (`return rv;`
# after destructuring an Err), a raw `return 0;`, a wrapper fn that gives a value and a local all hide the
# variant from the check. Ok/Err on every path stays silent. (6.8.8: so does a wrapper whose every return is a variant
# without a field, `none_wrapper`: its one word is the tag, and nothing is lost.) The fixture probe also RUNS
# (is_some=1 payload=40 / is_some=0), so "no warning" is not bought with wrong code.
#
# 6.6.16 (C4) rows: a pair forwarded through the explicit generic `g<T>(..)` or the method
# `p.m(..)` beside `return Ok(5)` is silent (both were reported as a dropped tag), the same spellings
# returning ONE value still warn, and a closure is judged through either spelling's `return` / `?`.
# Mutations (scratch tree, measured): `_ret_is_variant` without `_tok_ret_callee` -> gen_pair and
# m_pair red on both targets (4 rows); `_tok_q_is_pair` not rewinding `g<..>(` / `x.m(` to the call's
# first token -> cl_gq_mixed red on both (2 rows). The tree before this fix: 10 rows red.
# The receiver rows (m_*, m3_*; review of the first cut, where 20 of them were red — false warnings
# on a wrapper typed by inference, by scope or through a capture, and missed ones). Mutations,
# each measured red on x86 and aarch64: `_ret_is_variant` treating an unresolved method as plain
# again -> m3_unknown; `_tok_decl_sid` without the initializer inference -> m3_lit_one +
# m3_call_one + m3_gen_one + m3_geni_one, its literal arm alone -> m3_lit_one, its call arm alone ->
# m3_call_one, its generic `: T` arm -> m3_gen_one + m3_geni_one; `_tok_decl_sid` not skipping a
# param's `*` -> m3_ptr_one;
# `_tok_name_sid` not stepping over a closed block -> m3_scope_pair + m3_scope_one; a closure's
# names resolved in the closure alone (no capture) -> m3_cap_one + m3_cap_mixed.
#
# The compilers are built FROM SOURCE, so reverting the fix turns this RED.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: stack_enum_mixed_return_warning: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL stack_enum_mixed_return_warning: no compiler at $CC"; exit 1; }
cd "$R" || exit 1
"$CC" < src/main.cyr > "$T/x86" 2>"$T/eb" || { echo "FAIL stack_enum_mixed_return_warning: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2>"$T/eb" || { echo "FAIL stack_enum_mixed_return_warning: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
NEEDLE='SINGLE value here'

# The filed repro (docs/development/issues/archived/2026-09-23-kybernet-mixed-return-diagnostic-misfires-on-nullary-none.md), verbatim
# apart from the trailing exit so it can be run.
cat > "$T/kyb.cyr" <<'EOF'
include "lib/string.cyr"
include "lib/syscalls.cyr"
include "lib/fmt.cyr"
include "lib/tagged.cyr"

# Some(v) on one path, the nullary None() on the other.
fn pick(x) {
    if (x > 0) {
        return Some(x * 10);
    }
    return None();
}

fn say(label, v) {
    var b[32];
    var l = fmt_int_buf(v, &b);
    sys_write(1, label, strlen(label));
    sys_write(1, &b, l);
    sys_write(1, "\n", 1);
    return 0;
}

fn main() {
    var t1, v1 = pick(4);
    var t2, v2 = pick(0);
    say("pick(4) is_some=", is_some(t1));
    say("pick(4) payload=", v1);
    say("pick(0) is_some=", is_some(t2));
    return 0;
}
var r = main();
sys_exit(r);
EOF
H='include "lib/string.cyr"
include "lib/syscalls.cyr"
include "lib/tagged.cyr"
include "lib/result.cyr"'
fx() { printf '%s\n%s\nvar t, v = f(3);\nsys_exit(t);\n' "$H" "$2" > "$T/$1.cyr"; }
# silent: nullary variants are whole values
fx none_first   'fn f(x) { if (x > 0) { return None(); } return Some(x); }'
fx bare_none    'fn f(x) { if (x > 0) { return Some(x); } return None; }'
fx user_nullary 'enum Tri: stack { Nope(); Yes(v); }
fn f(x) { if (x > 0) { return Yes(x); } return Nope(); }'
fx user_after   'fn f(x) { if (x > 0) { return Yes(x); } return Nope(); }
enum Tri: stack { Nope(); Yes(v); }'
fx okerr        'fn f(x) { if (x > 0) { return Ok(x); } return Err(1); }'
# still warned: the dropped-tag class
fx dropped      'fn g(x) { if (x > 0) { return Ok(x); } return Err(1); }
fn f(x) { var rt, rv = g(x); if (is_err_result(rt) == 1) { return rv; } return Ok(rv); }'
fx raw_zero     'fn f(x) { if (x > 0) { return Some(x); } return 0; }'
fx wrapper      'fn nw(x) { return x; }
fn f(x) { if (x > 0) { return Some(x); } return nw(x); }'
fx none_wrapper 'fn nw() { return None(); }
fn f(x) { if (x > 0) { return Some(x); } return nw(); }'
fx local        'fn f(x) { if (x > 0) { return Some(x); } var n = None(); return n; }'
# 6.6.16 (C4): the explicit generic `g<T>(..)` and the method `p.m(..)` are resolved like `f(..)`
# (`_tok_ret_callee`). Forwarding a pair through either beside `return Ok(5)` warned falsely ("a
# SINGLE value here") because only `name(` was recognised; the same spellings returning ONE value
# must still warn. In a closure (judged as its own unit) the pair is also recognised through
# either spelling's `return` and `?`, which went unwarned.
P2='struct Pt { x; y; }
fn Pt_div(self: Pt, d) { if (d == 0) { return Err(9); } return Ok(self.x / d); }
fn Pt_one(self: Pt): i64 { return self.x; }
fn gd<T>(n: T) { if (n == 0) { return Err(1); } return Ok(n); }
fn gid<T>(n: T): i64 { return n; }'
fx gen_pair     "$P2
fn f(x) { if (x > 5) { return Ok(5); } return gd<i32>(x); }"
fx m_pair       "$P2
fn f(x) { var p: Pt; p.x = x; p.y = 0; if (x > 5) { return Ok(5); } return p.div(1); }"
fx m_single     "$P2
fn f(x) { var p: Pt; p.x = x; p.y = 0; if (x > 5) { return Ok(5); } return p.one(); }"
fx gen_single   "$P2
fn f(x) { if (x > 5) { return Ok(5); } return gid<i32>(x); }"
fx cl_gen_pair  "$P2
fn f(x) { var g = |y| { if (y > 5) { return Ok(5); } return gd<i32>(y); }; return Ok(x); }"
fx cl_m_mixed   "$P2
fn f(x) { var g = |y| { var p: Pt; p.x = y; p.y = 0; if (y > 5) { return p.div(1); } return 0; }; return Ok(x); }"
fx cl_gq_mixed  "$P2
fn f(x) { var g = |y| { var v = gd<i32>(y)?; return v; }; return Ok(x); }"
# The method's RECEIVER, as the warning pass types it (review of the first cut). The parser types
# `var p = Pt { .. }` and flags a wrapper's `return p.div(..)` pair-returning; the warning pass,
# typing only `name: T`, then looked the receiver's NAME up as a fn and called the wrapper's only
# return "a SINGLE value" (m_inf_sole). P3 gives two structs one method name of different pair-ness,
# so the token-typing — not `_tok_method_any`'s one-candidate answer — has to decide those rows:
# by inference (a literal, a call, a generic's bound `: T`), as a `*T` param, by SCOPE (a `var p`
# in a block closed before the call is not seen; the first cut took the lexically-last one), and
# through a closure's CAPTURE. A receiver typed by nothing the tokens can see (a generic fn's
# `p: T` param, with two candidate `_div`s) is UNKNOWN, and unknown is not plain (m3_unknown).
fx m_inf_sole   "$P2
fn f(x) { var p = Pt { x, 0 }; return p.div(1); }"
fx m_inf_beside "$P2
fn f(x) { var p = Pt { x, 0 }; if (x > 5) { return Ok(5); } return p.div(1); }"
fx m_cap_beside "$P2
fn f(x) { var p: Pt; p.x = x; p.y = 0; var g = |y| { if (y > 5) { return Ok(5); } return p.div(y); }; return Ok(x); }"
P3='struct Pt { x; y; }
struct Qt { x; y; }
fn Pt_div(self: Pt, d) { if (d == 0) { return Err(9); } return Ok(self.x / d); }
fn Qt_div(self: Qt, d): i64 { return self.x; }
fn mkp(n): Pt { var p: Pt; p.x = n; p.y = 0; return p; }
fn mkq(n): Qt { var q: Qt; q.x = n; q.y = 0; return q; }
fn idp<T>(v: T): T { return v; }'
fx m3_lit_pair  "$P3
fn f(x) { var p = Pt { x, 0 }; if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_lit_one   "$P3
fn f(x) { var p = Qt { x, 0 }; if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_call_pair "$P3
fn f(x) { var p = mkp(x); if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_call_one  "$P3
fn f(x) { var p = mkq(x); if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_scope_pair "$P3
fn f(x) { var p: Pt; p.x = x; p.y = 0; if (x == 99) { var p: Qt; p.x = 1; } if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_scope_one "$P3
fn f(x) { var p: Qt; p.x = x; p.y = 0; if (x == 99) { var p: Pt; p.x = 1; } if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_cap_one   "$P3
fn f(x) { var p: Qt; p.x = x; p.y = 0; var g = |y| { if (y > 5) { return Ok(5); } return p.div(y); }; return Ok(x); }"
fx m3_cap_mixed "$P3
fn f(x) { var p: Pt; p.x = x; p.y = 0; var g = |y| { if (y > 5) { return p.div(y); } return 0; }; return Ok(x); }"
fx m3_gen_pair  "$P3
fn f(x) { var q: Pt; q.x = x; q.y = 0; var p = idp<Pt>(q); if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_gen_one   "$P3
fn f(x) { var q: Qt; q.x = x; q.y = 0; var p = idp<Qt>(q); if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_geni_one  "$P3
fn f(x) { var q: Qt; q.x = x; q.y = 0; var p = idp(q); if (x > 5) { return Ok(5); } return p.div(1); }"
fx m3_ptr_one   "$P3
fn h(pp: *Qt, x) { if (x > 5) { return Ok(5); } return pp.div(1); }
fn f(x) { var q: Qt; q.x = x; q.y = 0; var t, v = h(&q, x); return Ok(v); }"
fx m3_unknown   "$P3
fn h<T>(p: T, x) { if (x > 5) { return Ok(5); } return p.div(1); }
fn f(x) { var p: Pt; p.x = x; p.y = 0; var t, v = h(p, x); return Ok(v); }"

# 6.7.13: a caller of an inline-replayed pair generic returns ONE value — the replayed `return Ok(v);` is the
# call's value, not the caller's (issues/archived/2026-10-14-inline-replayed-pair-return-flags-the-caller.md: it warned
# "a SINGLE value here" on main's `return v;`). MIR (the `GIDEP == 0` guard dropped) -> ir_replay red on both.
printf '%s\n%s\n' "$H" 'fn gg<T>(v: T) { return Ok(v); }
fn main(): i64 { var t, v = gg<i64>(7); return v; }
sys_exit(main());' > "$T/ir_replay.cyr"
# The same for a replayed `?` (its Err jump lands at the replay's end): MIRQe -> ir_replay_q red on both.
printf '%s\n%s\n' "$H" 'fn inner(v) { if (v == 0) { return Err(5); } return Ok(v * 10); }
fn gq<T>(v: T) { return Ok(inner(v)? + 1); }
fn mid(v): i64 { var t, x = gq<i64>(v); return x; }
sys_exit(mid(3));' > "$T/ir_replay_q.cyr"
# 6.7.13 (D19 A): parentheses around a whole pair call are transparent to the token passes too
# (`_pair_unwrap`): `return (gd<i32>(x));` beside `return Ok(5)` forwards the pair (it warned "a SINGLE
# value here"), a fn whose only return is `return (h(x));` is a forwarder (flagged by PARSE_RETURN's
# peel, it would warn on its sole return), and a closure's wrapped `return` / `?` makes it pair-returning
# (its plain `return 0;` went unwarned); a wrapped ONE value, `(x)` or `(gid<i32>(x))`, still warns.
# (issues/archived/2026-10-14-paren-wrapped-stack-pair-call-escapes-every-pair-check.md) Mutations (scratch trees,
# run 2026-10-15, each red on x86 and aarch64): `_ret_is_variant` without `_pair_unwrap` -> pw_beside,
# pw_m_beside, pw_depth2, pw_sole; `_tok_ret_callee` without it -> pw_cl_mixed, pw_cl_q; `_tok_q_is_pair`
# without its wrap arm -> pw_cl_q.
fx pw_beside    "$P2
fn f(x) { if (x > 5) { return Ok(5); } return (gd<i32>(x)); }"
fx pw_m_beside  "$P2
fn f(x) { var p: Pt; p.x = x; p.y = 0; if (x > 5) { return Ok(5); } return (p.div(1)); }"
fx pw_depth2    "$P2
fn f(x) { if (x > 5) { return Err(5); } return ((gd<i32>(x))); }"
fx pw_sole      "$P2
fn h(x) { if (x == 0) { return Err(1); } return Ok(x); }
fn f(x) { return (h(x)); }"
fx pw_single    "$P2
fn f(x) { if (x > 5) { return Ok(5); } return (gid<i32>(x)); }"
fx pw_value     "$P2
fn f(x) { if (x > 5) { return Ok(5); } return (x); }"
fx pw_cl_mixed  "$P2
fn f(x) { var g = |y| { if (y > 5) { return (gd<i32>(y)); } return 0; }; return Ok(x); }"
fx pw_cl_q      "$P2
fn f(x) { var g = |y| { var v = (gd<i32>(y))?; return v; }; return Ok(x); }"
fx pw_cl_pair   "$P2
fn f(x) { var g = |y| { if (y > 5) { return Ok(5); } return (gd<i32>(y)); }; return Ok(x); }"
# 6.7.15 (issues/archived/2026-10-17-mixed-pair-return-warning-skips-impl-methods.md): an impl METHOD and an inherited trait
# DEFAULT are judged as a fn is — the walk took depth-0 `fn` tokens only, so the filed method (im_repro: exit 50, `t = 5`
# the plain return read as the tag) built silent where its free-fn twin (im_free) warns. `_warn_mixed_impls`
# (parse/pair_scan.cyr): each impl's methods (`_impl_method_entry`, read only) and each default it inherits, an untyped `self`
# typed as the impl's struct (`_pbs_iself`), named as the source spells it (`Pt.qm`); a default inherited by two impls
# warns once (im_default2), an override is judged as its own method (im_override, im_override_ok). Mutations (a scratch
# copy of the tree, the gate run from it, both compilers built from the mutated src; 2026-10-18):
#   the tree before (`_warn_mixed_impls` never called)       -> RED 18: im_repro im_q im_default2 im_override
#                                                               im_override_ok im_generic im_iself im_annot (x86, aarch64),
#                                                               the im_repro / im_default2 position checks
#   `_warn_mixed_default` without its `_wmd_seen` test       -> RED 2: im_default2 (2 warnings, x86, aarch64)
#   `_warn_mixed_method` without `_pbs_iself`                -> RED 2: im_iself (0 — `self.div` unresolved, x86, aarch64)
#   `_warn_mixed_impls` without `_warn_mixed_defaults`       -> RED 7: im_default2 im_override im_override_ok (x86, aarch64),
#                                                               the im_default2 position check
# 6.7.16 (issues/archived/2026-10-18-mixed-return-warning-trait-default-names-first-impl.md): an inherited default's warning names
# the trait's member, `Dv.qd` (`_warn_mixed_default` hands `_warn_mixed_method` the trait's name), not the first impl
# that inherits it — `Pt.qd` sent the reader to an empty `impl Dv for Pt { }`; an override keeps its impl's name
# (im_override_pt: `Pt.qd` at the override, `Dv.qd` for Qt's inherited copy). Mutant (2026-10-20): the lane's previous
# compiler (ac9f22b4d) -> RED 2: the im_default2 and im_override_pt name checks.
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
impl Pt { fn qm(self) { if (self.x > 0) { return Ok(self.x); } return 5; } }
fn main(): i64 { var p = Pt { 0, 0 }; var t, v = p.qm(); return t * 10 + v; }
syscall(60, main());' > "$T/im_repro.cyr"
printf '%s\n' 'include "lib/result.cyr"
fn qm(x) { if (x > 0) { return Ok(x); } return 5; }
fn main(): i64 { var t, v = qm(3); return t * 10 + v; }
syscall(60, main());' > "$T/im_free.cyr"
printf '%s\n' 'include "lib/result.cyr"
fn parse(x) { if (x > 0) { return Ok(x); } return Err(1); }
struct Pt { x; y; }
impl Pt { fn qm(self) { var v = parse(self.x)?; return v; } }
fn main(): i64 { var p = Pt { 1, 0 }; var t, v = p.qm(); return t * 10 + v; }
syscall(60, main());' > "$T/im_q.cyr"
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
impl Pt { fn qv(self) { if (self.x > 0) { return Ok(self.x); } return Err(5); } }
fn main(): i64 { var p = Pt { 0, 0 }; var t, v = p.qv(); return t * 10 + v; }
syscall(60, main());' > "$T/im_variant.cyr"
IMD='include "lib/result.cyr"
trait Dv { fn qd(self) { if (self.x > 0) { return Ok(self.x); } return 5; } }
struct Pt { x; y; }
struct Qt { x; z; }
impl Dv for Pt { }'
printf '%s\n%s\n' "$IMD" 'impl Dv for Qt { }
fn main(): i64 { var p = Pt { 0, 0 }; var q = Qt { 0, 0 }; var t, v = p.qd(); var u, w = q.qd(); return t * 10 + u; }
syscall(60, main());' > "$T/im_default2.cyr"
printf '%s\n%s\n' "$IMD" 'impl Dv for Qt { fn qd(self) { if (self.x > 0) { return Ok(1); } return 7; } }
fn main(): i64 { var p = Pt { 0, 0 }; var q = Qt { 0, 0 }; var t, v = p.qd(); var u, w = q.qd(); return t * 10 + u; }
syscall(60, main());' > "$T/im_override.cyr"
printf '%s\n%s\n' "$IMD" 'impl Dv for Qt { fn qd(self) { if (self.x > 0) { return Ok(1); } return Err(7); } }
fn main(): i64 { var p = Pt { 0, 0 }; var q = Qt { 0, 0 }; var t, v = p.qd(); var u, w = q.qd(); return t * 10 + u; }
syscall(60, main());' > "$T/im_override_ok.cyr"
printf '%s\n' 'include "lib/result.cyr"
trait Dv { fn qd(self) { if (self.x > 0) { return Ok(self.x); } return 5; } }
struct Pt { x; y; }
struct Qt { x; z; }
impl Dv for Pt { fn qd(self) { if (self.x > 0) { return Ok(self.x); } return 5; } }
impl Dv for Qt { }
fn main(): i64 { var p = Pt { 0, 0 }; var q = Qt { 0, 0 }; var t, v = p.qd(); var u, w = q.qd(); return t * 10 + u; }
syscall(60, main());' > "$T/im_override_pt.cyr"
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
impl Pt { fn gq<T>(self, d: T) { if (d == 0) { return Err(9); } return 7; } }
fn main(): i64 { var p = Pt { 0, 0 }; var t, v = p.gq(3); return t * 10 + v; }
syscall(60, main());' > "$T/im_generic.cyr"
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
struct Qt { x; y; }
impl Pt { fn div(self, d) { if (d == 0) { return Err(9); } return Ok(self.x / d); } }
impl Qt { fn div(self, d): i64 { return self.x; } }
impl Qt { fn w(self, d) { if (d > 5) { return Ok(5); } return self.div(d); } }
impl Pt { fn w(self, d) { if (d > 5) { return Ok(5); } return self.div(d); } }
fn main(): i64 { var p = Pt { 6, 0 }; var t, v = p.w(2); return t * 10 + v; }
syscall(60, main());' > "$T/im_iself.cyr"
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
impl Pt { fn qa(self: Pt) { if (self.x > 0) { return Ok(self.x); } return 5; } fn qb(self) { if (self.x > 0) { return Ok(self.x); } return self.y; } }
fn main(): i64 { var p = Pt { 0, 0 }; var t, v = p.qa(); var u, w = p.qb(); return t * 10 + u; }
syscall(60, main());' > "$T/im_annot.cyr"
printf '%s\n' 'include "lib/result.cyr"
struct Pt { x; y; }
impl Pt { fn qc(self) { var f = |k| { if (k > 0) { return Ok(k); } return 3; }; if (self.x > 0) { return Ok(1); } return Err(2); } }
fn main(): i64 { var p = Pt { 0, 0 }; var t, v = p.qc(); return t; }
syscall(60, main());' > "$T/im_closure.cyr"
# warns <compiler> <fixture> <expected count>
warns() {
  rc=0; "$T/$1" < "$T/$2.cyr" > "$T/o" 2>"$T/e" || rc=$?
  if [ "$rc" -ne 0 ]; then _bad "$1 $2: rc $rc (the fixture must build)"; grep '^error' "$T/e" | head -2; return; fi
  n=$(grep -c "$NEEDLE" "$T/e" || true)
  if [ "$n" -ne "$3" ]; then _bad "$1 $2: $n mixed-return warning(s), expected $3"; grep "$NEEDLE" "$T/e" | head -2 | cut -c1-160 | sed 's/^/      /'; return; fi
  pass=$((pass + 1))
}
for c in x86 aarch64; do
  warns "$c" kyb 0
  warns "$c" none_first 0
  warns "$c" bare_none 0
  warns "$c" user_nullary 0
  warns "$c" user_after 0
  warns "$c" okerr 0
  warns "$c" dropped 1
  warns "$c" raw_zero 1
  warns "$c" wrapper 1
  warns "$c" none_wrapper 0
  warns "$c" local 1
  warns "$c" gen_pair 0
  warns "$c" m_pair 0
  warns "$c" m_single 1
  warns "$c" gen_single 1
  warns "$c" cl_gen_pair 0
  warns "$c" cl_m_mixed 1
  warns "$c" cl_gq_mixed 1
  warns "$c" m_inf_sole 0
  warns "$c" m_inf_beside 0
  warns "$c" m_cap_beside 0
  warns "$c" m3_lit_pair 0
  warns "$c" m3_lit_one 1
  warns "$c" m3_call_pair 0
  warns "$c" m3_call_one 1
  warns "$c" m3_scope_pair 0
  warns "$c" m3_scope_one 1
  warns "$c" m3_cap_one 1
  warns "$c" m3_cap_mixed 1
  warns "$c" m3_gen_pair 0
  warns "$c" m3_gen_one 1
  warns "$c" m3_geni_one 1
  warns "$c" m3_ptr_one 1
  warns "$c" m3_unknown 0
  warns "$c" ir_replay 0
  warns "$c" ir_replay_q 0
  warns "$c" pw_beside 0
  warns "$c" pw_m_beside 0
  warns "$c" pw_depth2 0
  warns "$c" pw_sole 0
  warns "$c" pw_single 1
  warns "$c" pw_value 1
  warns "$c" pw_cl_mixed 1
  warns "$c" pw_cl_q 1
  warns "$c" pw_cl_pair 0
  warns "$c" im_repro 1
  warns "$c" im_free 1
  warns "$c" im_q 1
  warns "$c" im_variant 0
  warns "$c" im_default2 1
  warns "$c" im_override 2
  warns "$c" im_override_ok 1
  warns "$c" im_override_pt 2
  warns "$c" im_generic 1
  warns "$c" im_iself 1
  warns "$c" im_annot 2
  warns "$c" im_closure 1
done
# 6.7.15: the method's warning is at its plain return, named as the source spells it (`Pt.qm`, never `Pt_qm`), and
# the default's once at the trait's; the program still computes what it did (a warning only: exit 50).
"$T/x86" < "$T/im_repro.cyr" > "$T/imr" 2>"$T/e"
if grep -q '^warning:<source>:3:64: `Pt.qm` returns a `: stack` pair on another path but a SINGLE value here' "$T/e"; then pass=$((pass + 1))
else _bad "im_repro: the warning is not at 3:64 naming \`Pt.qm\`: $(grep "$NEEDLE" "$T/e" | cut -c1-80)"; fi
chmod +x "$T/imr"; rc=0; "$T/imr" || rc=$?
if [ "$rc" -eq 50 ]; then pass=$((pass + 1)); else _bad "im_repro: exit $rc, want 50 (the warning changes no code)"; fi
# 6.7.16: an inherited default is named as its trait's member, `Dv.qd` — the code's home — not the first inheriting
# impl's `Pt.qd` (an empty `impl Dv for Pt { }`); an override keeps its own impl's name.
"$T/x86" < "$T/im_default2.cyr" > "$T/imd" 2>"$T/e"
if grep -q '^warning:<source>:2:65: `Dv.qd` returns' "$T/e"; then pass=$((pass + 1))
else _bad "im_default2: the one warning is not the default's at 2:65 naming \`Dv.qd\`: $(grep "$NEEDLE" "$T/e" | cut -c1-80)"; fi
chmod +x "$T/imd"; rc=0; "$T/imd" || rc=$?
if [ "$rc" -eq 55 ]; then pass=$((pass + 1)); else _bad "im_default2: exit $rc, want 55 (the warning changes no code)"; fi
"$T/x86" < "$T/im_override_pt.cyr" > /dev/null 2>"$T/e"
if grep -q '^warning:<source>:5:71: `Pt.qd` returns' "$T/e" && grep -q '^warning:<source>:2:65: `Dv.qd` returns' "$T/e"; then pass=$((pass + 1))
else _bad "im_override_pt: not 5:71 \`Pt.qd\` (the override) and 2:65 \`Dv.qd\` (Qt's inherited default): $(grep "$NEEDLE" "$T/e" | cut -c1-80 | tr '\n' ' ')"; fi

# the hint no longer prescribes Err alone (it named `return Err(x);` for an Option)
"$T/x86" < "$T/raw_zero.cyr" > "$T/o" 2>"$T/e"
if grep "$NEEDLE" "$T/e" | grep -q 'None()'; then pass=$((pass + 1)); else _bad "the hint does not name the Option case"; fi
if grep "$NEEDLE" "$T/e" | grep -q 'Did you mean `return Err(x);`'; then _bad "the hint still prescribes Err for every enum"; else pass=$((pass + 1)); fi

# the repro runs correctly (x86 natively)
"$T/x86" < "$T/kyb.cyr" > "$T/kyb" 2>/dev/null && chmod +x "$T/kyb"
out=$("$T/kyb" | tr '\n' ' ')
if [ "$out" = "pick(4) is_some=1 pick(4) payload=40 pick(0) is_some=0 " ]; then pass=$((pass + 1)); else _bad "kyb repro printed '$out'"; fi

if [ "$fail" -ne 0 ]; then echo "FAIL stack_enum_mixed_return_warning: $fail row(s) red, $pass green"; exit 1; fi
echo "PASS stack_enum_mixed_return_warning: $pass rows — nullary variants silent, dropped tags warned, generic and method forwards silent and their single values warned, method receivers typed by scope, inference and capture, a whole-call wrap judged as its call, an impl method and an inherited trait default judged as a fn is (6.7.15), on x86 and aarch64"
exit 0
