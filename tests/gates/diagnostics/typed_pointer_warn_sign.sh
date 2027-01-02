#!/bin/sh
# v6.5.24 — `assigning non-pointer to typed pointer` must test the RIGHT SIGN.
#
# The local-variable arm of this warning gated on `lt > 0`, but in the local SLTYPE scheme
# a positive type is a narrow WIDTH (1/2/4) or a FLOAT TAG (F64_TYID 0x40000001 /
# F32_TYID 0x40000002); the pointer-like case is stored NEGATIVE as `0 - sid`
# (src/frontend/parse/decl/var.cyr). The test was therefore inverted, with a failure mode
# in BOTH directions at once — it fired on every width- or float-annotated local, and
# never on a real typed-pointer local, so the check was unreachable for its own purpose.
# The GLOBAL arm of the same warning (`vt < 0`, src/frontend/parse/parse.cyr:~1550) had always
# used the correct convention, so the two arms silently disagreed.
#
# ⛔ WHY A GATE. This is a WARNING, so no .tcyr can catch it: warnings don't change exit
# codes, and the false positives were visible only as noise in consumer builds. That is
# how it survived — and it was not harmless. The f64/f32 half BLOCKED a consumer feature:
# `acc = f32_op(acc, ...)` is the canonical ranga/ganita loop body, so shipping the f32
# math tier while this warned would have put a bogus warning in every consumer's f32 loop.
#
# ⭐ AXIS 4 IS THE ANTI-VACUOUS ONE. Axes 1-3 all assert an ABSENCE, so deleting the
# warning outright would make them all pass. Axis 4 requires the warning to still fire on
# a genuine typed pointer, which is also the case that never worked before this fix.
#
# Axis 19 (6.8.5): a struct handle's name into a pointer to its struct.
# Axis 20 (6.8.7): an if-expression whose branches are pointers of two steps.
# mutant: handle_is_no_pointer src/frontend/parse/decl/gvar_init.cyr _tp_same_h "    if (_hl_hdl(S, a, e) == sid) { return 1; }\n" => "" -> "axis 19 TH4"
# mutant: branches_of_two_steps_are_no_pointer src/frontend/parse/decl/gvar_init.cyr _tp_same_h "    if (TOKTYP(S, a) == 15) {" => "    if (0 == 1) {" -> "axis 20 TH6"
# mutant: a_branch_of_no_type_is_a_pointer src/frontend/parse/decl/gvar_init.cyr _tp_br "    if (_hl_pw(S, a, e) > 0) { return 1; }\n    return 0;" => "    return 1;" -> "axis 20 TH7"
# mutant: a_comparison_is_a_pointer src/frontend/parse/decl/gvar_init.cyr _tp_br "    if (_gz_split(S, a, e) == 0 - 2) { return 0; }" => "" -> "axis 20 TH8"
# mutant: a_structs_own_bytes_are_a_pointer src/frontend/parse/decl/gvar_init.cyr _tp_warn_asg "    if (GLAGG(S, li) == 0) { h = 1; }" => "    h = 1;" -> "axis 21 TS5"
# mutant: branches_that_are_handles_warn src/frontend/parse/decl/gvar_init.cyr _tp_same_h "if (_tp_same_h(S, o + 1, a, sid, w) == 0) { return 0; }" => "return 0;" -> "axis 21 TS1"
# mutant: zone_value_of_the_type_warns src/frontend/parse/decl/gvar_init.cyr _tp_warn_gv "    if (_tp_same(S, st, _gv_ptr_sid(S, slot), _gv_ptr_word(S, slot)) == 1) { return 0; }\n" => "" -> "axis 21 TS1z"
# mutant: array_of_pointers_is_no_pointer src/frontend/parse/decl/gvar_init.cyr _tp_same_h "        if (k == w) { return 1; }\n" => "" -> "axis 21 TS2"
# mutant: array_of_pointers_is_no_handle src/frontend/parse/decl/gvar_init.cyr _tp_same_h "{ if (_pa_d == 2) { return 1; } }" => "{ }" -> "axis 21 TS2"
# mutant: a_str_handle_is_no_handle src/frontend/parse/decl/gvar_init.cyr _tp_warn_asg "    if (GLAGG(S, li) == 0) { h = 1; }" => "" -> "axis 21 TS1"
# mutant: generic_base_warns_unused src/frontend/parse/decl/gvar_init.cyr _tp_warn "    if (_tp_held(S, st) == 1) { return 0; }\n" => "" -> "axis 21 TS3"
# mutant: held_warning_is_lost src/frontend/parse/expr/pexpr.cyr _gtw_say "{ WARN_AT(S, t, \"assigning non-pointer to typed pointer\", 38); }" => "{ }" -> "axis 21 TS4"
# mutant: base_used_above_is_held src/frontend/parse/decl/gvar_init.cyr _tp_held "    if (_gtw_used(fi) == 1) { return 0; }\n" => "" -> "axis 21 TS4"
# mutant: any_value_in_a_base_is_held src/frontend/parse/decl/gvar_init.cyr _tp_held "    if (_gtd_dep(S, _gtw_tf(fi), st, GTI(S)) == 0) { return 0; }\n" => "" -> "axis 21 TS4"
# mutant: a_moved_pointer_compared_is_one src/frontend/parse/decl/gvar_init.cyr _tp_same_h "    if (_gz_split(S, a, e) == 0 - 2) { return 0; }" => "" -> "axis 20 TH8"
# mutant: handle_into_a_double_pointer src/frontend/parse/types/ptr_ann.cyr _ppd_bad "        if (dd > 1) { return 0; }" => "" -> "axis 16 SC3"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build/cycc missing"; exit 77; }
cd "$ROOT"
T=$(mktemp --suffix=.cyr) && [ -f "$T" ] || { echo "FAIL: typed_pointer_warn_sign: mktemp --suffix=.cyr failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
E=$(mktemp) && [ -f "$E" ] || { echo "FAIL: typed_pointer_warn_sign: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
O=$(mktemp) && [ -f "$O" ] || { echo "FAIL: typed_pointer_warn_sign: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
X=$(mktemp -d) && [ -d "$X" ] || { echo "FAIL: typed_pointer_warn_sign: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# The five-leg rows' PE runs use a PRIVATE wine prefix under $X (never ~/.wine), torn down with its server dir on
# exit (`-k` leaves /tmp/.wine-<uid>/server-<dev>-<ino> behind) — tuple_checked.sh's helper.
WP="$X/wine"
WHM="$X/whome"
_x_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_x_down; rm -rf "$X"; rm -f "$T" "$E" "$O"' EXIT

# Compile $T and put stderr in $E. NEVER merge stderr into the binary stream.
build() { "$CC" < "$T" > "$O" 2>"$E" || true; }
warns() { grep -c "assigning non-pointer to typed pointer" "$E" || true; }

fail=0

# --- axis 1: narrow-width annotated local must not warn on ordinary reassignment ---
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var w: i32 = 5;
    w = 6;
    return w;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -ne 0 ]; then echo "  FAIL axis 1: 'var w: i32; w = 6;' emitted $n typed-pointer warning(s)"; fail=1
else echo "  ok axis 1: narrow-width local (i32) does not warn"; fi

# --- axis 2: f64-annotated local must not warn (the half that gated the ganita f32 tier) ---
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var acc: f64 = f64_from(1);
    acc = f64_add(acc, f64_from(2));
    return f64_to(acc);
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -ne 0 ]; then echo "  FAIL axis 2: 'var acc: f64; acc = f64_add(..)' emitted $n typed-pointer warning(s)"; fail=1
else echo "  ok axis 2: f64 accumulator does not warn"; fi

# --- axis 3: f32-annotated local must not warn (same tag class, distinct TYID) ---
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var s: f32 = f32_from(f64_from(1));
    s = f32_from(f64_from(2));
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -ne 0 ]; then echo "  FAIL axis 3: 'var s: f32; s = ..' emitted $n typed-pointer warning(s)"; fail=1
else echo "  ok axis 3: f32 local does not warn"; fi

# --- axis 4 (ANTI-VACUOUS): a real typed pointer assigned a non-pointer MUST warn ---
# Before this fix this case produced NO warning at all — the check could not reach it.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x: i64; y: i64; }
fn main(): i64 {
    var p: Pt = 0;
    p = 7;
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -lt 1 ]; then echo "  FAIL axis 4 (anti-vacuous): struct-typed local assigned a non-pointer did NOT warn — the check is unreachable again, or was deleted"; fail=1
else echo "  ok axis 4: struct-typed local assigned a non-pointer warns (check is reachable)"; fi

# --- axis 5 (v6.5.28): the assignment path must consult the callee's DECLARED return type ---
# v6.5.27's sign fix made this check reach real typed-pointer locals for the FIRST time, and
# exposed the gap behind it: the DECLARATION path resolves the callee's return sid
# (parse/decl/var.cyr: peek `IDENT (`, FINDFN, GFRS) but the ASSIGNMENT path did not. So
# `var t: Str = mk();` was accepted while `t = mk();` — the same call, the same binding —
# warned. Two paths disagreeing about one expression. Filed from abaco.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
struct Str { p: i64; n: i64; }
fn mk(): Str { var s: Str = 0; return s; }
fn main(): i64 {
    var t: Str = mk();
    t = mk();
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -ne 0 ]; then echo "  FAIL axis 5: 't = mk()' warned $n time(s) — the assignment path still ignores the callee's declared return type"; fail=1
else echo "  ok axis 5: assigning a call whose declared return is a struct does not warn"; fi

# --- axis 6 (ANTI-VACUOUS for axis 5): a genuine non-pointer assignment MUST still warn ---
# Axis 5 asserts an absence; without this, suppressing the warning entirely would pass it.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
struct Str { p: i64; n: i64; }
fn main(): i64 {
    var p: Str = 0;
    p = 7;
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -lt 1 ]; then echo "  FAIL axis 6 (anti-vacuous): 'p = 7' on a struct-typed local did NOT warn — the check was suppressed, not fixed"; fail=1
else echo "  ok axis 6: a genuine non-pointer assignment still warns"; fi

# --- axis 7 (v6.5.29): `&x` IS a pointer — the one expression that cannot be a non-pointer ---
# The address-of branch of parse_expr never called SPSC, so `var p: *i64 = &nodes;` — the
# canonical idiom — warned. Found by MEASURING the warning's blast radius across programs/
# after the .28 fix, not by a filing: 9 warnings, of which these were the only ones with no
# defensible reading (the rest assign an `i64`-DECLARED value to a pointer, where the warning
# is type-accurate whatever one thinks of the ergonomics).
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
var nodes[80];
fn main(): i64 {
    var p: *i64 = &nodes;
    var q: *i64 = &nodes + 16;
    var loc = 7;
    var r: *i64 = &loc;
    store64(p, 1);
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
n=$(warns)
if [ "$n" -ne 0 ]; then echo "  FAIL axis 7: '&x' assigned to a *i64 warned $n time(s) — address-of still reports no pointer scale"; fail=1
else echo "  ok axis 7: &global, &global+n and &local are all recognised as pointers"; fi

# --- axis 8 (ANTI-VACUOUS for axis 7): scale 1, not 8 — the arithmetic must not re-scale ---
# EPTR_SCALE multiplies the addend by the scale, so any value above 1 silently re-scales every
# existing `&x + n` site. This asserts the ARITHMETIC, not the warning: bytes, not slots.
# ⚠ Must exercise the ADDRESS-OF expression itself, not a `*i64`-declared local: a local
# declared `*i64` carries its own DECLARED scale of 8, so `p + 3` is slot arithmetic by
# design and says nothing about what `&buf` reports. (First draft of this axis made exactly
# that conflation and failed against correct code.)
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
var buf[64];
fn main(): i64 {
    store8(&buf + 3, 42);
    var v = load8(&buf + 3);
    return v;
}
var ec = main();
syscall(60, ec);
EOF
build
chmod +x "$O" 2>/dev/null || true
# ⚠ `set -e` is on: a bare `"$O"; rc=$?` ABORTS the gate the moment the fixture exits 42 —
# which is the PASSING case here. The `|| rc=$?` form is the only one that survives it.
rc=0
"$O" >/dev/null 2>&1 || rc=$?
if [ "$rc" -ne 42 ]; then echo "  FAIL axis 8 (anti-vacuous): '&buf + 3' addressed byte $rc, not byte 3 — the pointer scale is re-scaling byte arithmetic"; fail=1
else echo "  ok axis 8: &x + n stays BYTE arithmetic (scale 1)"; fi

# --- axis 9 (6.6.17): a `name: *T` field and a `fn f(): *T` result ARE pointers ---
# Both positions were parse errors before 6.6.17. Their value carries T's step as its pointer
# scale, so binding it to a `*T` local must not warn; axes 4 and 6 keep the warning reachable.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
struct Pt { x; y; }
struct H { p: *Pt; n; }
var arr[4];
fn first(h: *H): *Pt { return h.p; }
fn main(): i64 {
    var h: H;
    h.p = &arr; h.n = 0;
    var a: *Pt = h.p;
    var b: *Pt = first(&h);
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
crc=0
"$CC" < "$T" > "$O" 2>"$E" || crc=$?
n=$(warns)
if [ "$crc" -ne 0 ]; then echo "  FAIL axis 9: a *T field / a *T return did not compile (rc $crc)"; fail=1
elif [ "$n" -ne 0 ]; then echo "  FAIL axis 9: a *T field / a *T return bound to a *T local warned $n time(s)"; fail=1
else echo "  ok axis 9: a *T field and a *T return are pointers"; fi

# --- axis 10 (6.6.17): a `*T` PARAMETER, a CAPTURED `*T` local and `G += n` on a `*T` global are
# pointers — each loaded (or left) with scale 0 before 6.6.17, so these copies warned falsely.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
var arr[8];
var G: *i32 = 0;
fn f(p: *i32): i64 {
    var q: *i32 = p;
    var c: *i16 = &arr;
    var k = || { var r: *i16 = c; return r; };
    G = &arr;
    G += 1;
    return callptr(k) + q;
}
var ec = 0;
syscall(60, ec);
EOF
crc=0
"$CC" < "$T" > "$O" 2>"$E" || crc=$?
n=$(warns)
if [ "$crc" -ne 0 ]; then echo "  FAIL axis 10: the fixture did not compile (rc $crc)"; fail=1
elif [ "$n" -ne 0 ]; then echo "  FAIL axis 10: a *T param / a captured *T / G += n warned $n time(s)"; fail=1
else echo "  ok axis 10: a *T param, a captured *T and G += n are pointers"; fi

# --- axis 11 (6.6.17): a difference of pointers with different element sizes is refused by name.
# It used to scale the right pointer by the left one's step and compile a meaningless number.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
var arr[8];
fn f(p: *i64, b: *u8): i64 { return p - b; }
var ec = 0;
syscall(60, ec);
EOF
crc=0
"$CC" < "$T" > "$O" 2>"$E" || crc=$?
if [ "$crc" -ne 0 ] && grep -q "pointer difference of pointers with different element sizes" "$E"; then
    echo "  ok axis 11: *i64 - *u8 is refused by name"
else echo "  FAIL axis 11: *i64 - *u8 was not refused by name (rc $crc)"; fail=1; fi

# --- axis 12 (6.7.13, the user's decision D18 (a), 2026-10-15; issues/archived/2026-10-12-typed-pointer-non-pointer-warning-gaps.md) ---
# The warning at EVERY `*T` site, the literal 0 exempt. It was missing for a declaration-zone `*T` global (replayed
# by EMIT_GVAR_INITS, or baked when it folds) and for an assignment to a `*T` local or `p: *T` parameter of a scalar T;
# and `= 0` / `p = 0` (a null pointer) warned where the warning fired at all. P1-P3: the filed commands verbatim
# (0 / 0 / 1 before, 1 / 1 / 1 now); the issue's whole table, each row its warning count.
# MUTATION LEDGER (2026-10-16, a scratch copy of src/ with the one edit, this gate run as CYCC=<mutant>):
#   the fix reverted (the lane's previous tip, 98801809)  -> RED 21: P1 P2, z_i64 z_u8 z_pt z_add z_3 z_re3 z_neg,
#       z_after0 t_asg0 f_decl0 f_asg f_asg8 f_asg32 f_asg3 f_par f_pt0 f_g0 f_ld z_8b
#   M-TP1 `_tp_null` answering 0 (no null exemption)      -> RED 12: axis 10 (`var G: *i32 = 0;`), z_0 z_re0 z_re3 (its
#       superseded `= 0` replayed) z_after0 t_asg0 f_decl0 f_asg0 f_par0 f_pt0 f_g f_g0 (the zone `= 0`)
#   M-TP2 the local arm without the typed-pointer bit     -> RED 7: P2, f_asg f_asg8 f_asg32 f_asg3 f_par f_ld
#   M-TP3 `_tp_warn_gv` answering 0 (the zone replay)     -> RED 6: P1, z_i64 z_u8 z_pt z_add z_8b
#   M-TP4 PARSE_GVAR_REG without `_tp_warn_baked`         -> RED 3: z_3 z_re3 z_neg
#   M-TP5 `_tp_warn_gv` without its refused-line tests     -> RED 2: z_ref z_ref3
tprow() {   # <name> <want> <what> <source, printf %b>
    printf '%b' "$4" > "$T"
    build
    n=$(warns)
    if [ "$n" -ne "$2" ]; then echo "  FAIL axis 12 $1: $3 — $n warning(s), want $2"; fail=1
    else echo "  ok axis 12 $1: $3 — $n"; fi
}
tprow P1 1 "the filed command 1, verbatim: zone var p: *i64 = x; (0 before)" 'var x = 3;\nvar p: *i64 = x;\nsyscall(60, 0);\n'
tprow P2 1 "the filed command 2, verbatim: fn p = x; into a *i64 local (0 before)" 'fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = x;\n    return 0;\n}\nsyscall(60, f());\n'
tprow P3 1 "the filed command 3, verbatim: fn var q: *i64 = x; (the control)" 'fn f(): i64 {\n    var x = 3;\n    var q: *i64 = x;\n    return 0;\n}\nsyscall(60, f());\n'
tprow z_i64 1 "zone: var x = 3; var p: *i64 = x; (0 before)" "var x = 3;\nvar p: *i64 = x;\nsyscall(60, 0);\n"
tprow z_u8 1 "zone: var p: *u8 = x; (0 before)" "var x = 3;\nvar p: *u8 = x;\nsyscall(60, 0);\n"
tprow z_pt 1 "zone: var p: *Pt = x; (0 before)" "struct Pt { a; b; }\nvar x = 3;\nvar p: *Pt = x;\nsyscall(60, 0);\n"
tprow z_add 1 "zone: var p: *i64 = x + 1; (0 before)" "var x = 3;\nvar p: *i64 = x + 1;\nsyscall(60, 0);\n"
tprow z_3 1 "zone: var p: *i64 = 3; baked into the image (0 before)" "var p: *i64 = 3;\nsyscall(60, 0);\n"
tprow z_0 0 "zone: var p: *i64 = 0; the null literal (D18)" "var p: *i64 = 0;\nsyscall(60, 0);\n"
tprow z_amp 0 "zone: var p: *i64 = &x; a pointer" "var x = 3;\nvar p: *i64 = &x;\nsyscall(60, 0);\n"
tprow z_gp 0 "zone: var p: *i64 = gp(); a : *i64 call" "var Y = 4;\nfn gp(): *i64 { return &Y; }\nvar p: *i64 = gp();\nsyscall(60, 0);\n"
tprow z_re0 0 "zone: a redeclaration = 0 (baked) is the null literal" "var p: *i64 = 0;\nvar p: *i64 = 0;\nsyscall(60, 0);\n"
tprow z_re3 1 "zone: a redeclaration = 3 (baked) warns" "var p: *i64 = 0;\nvar p: *i64 = 3;\nsyscall(60, 0);\n"
tprow z_neg 1 "zone: var p: *i64 = 0 - 1; folds, not the literal 0" "var p: *i64 = 0 - 1;\nsyscall(60, 0);\n"
tprow z_after 1 "top level after a statement: var p: *i64 = x; (the control)" "var x = 3;\nsyscall(39);\nvar p: *i64 = x;\nsyscall(60, 0);\n"
tprow z_after0 0 "top level after a statement: var p: *i64 = 0; (D18: 1 before)" "syscall(39);\nvar p: *i64 = 0;\nsyscall(60, 0);\n"
tprow t_asg 1 "top level: p = x; (the control)" "var x = 3;\nvar p: *i64 = &x;\np = x;\nsyscall(60, 0);\n"
tprow t_asg0 0 "top level: p = 0; (D18: 1 before)" "var x = 3;\nvar p: *i64 = &x;\np = 0;\nsyscall(60, 0);\n"
tprow f_decl 1 "fn: var q: *i64 = x; (the control)" "fn f(): i64 {\n    var x = 3;\n    var q: *i64 = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_decl1 2 "fn: var q: *i64 = x + 1; var r: *i64 = 3; (2)" "fn f(): i64 {\n    var x = 3;\n    var q: *i64 = x + 1;\n    var r: *i64 = 3;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_decl0 0 "fn: var q: *i64 = 0; (D18: 1 before)" "fn f(): i64 {\n    var q: *i64 = 0;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_asg 1 "fn: p = x; into a *i64 local (0 before)" "fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_asg8 1 "fn: p = x; into a *u8 local (0 before)" "fn f(): i64 {\n    var x = 3;\n    var p: *u8 = &x;\n    p = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_asg32 1 "fn: p = x; into a *i32 local (0 before)" "fn f(): i64 {\n    var x = 3;\n    var p: *i32 = &x;\n    p = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_asg3 1 "fn: p = 3; into a *i64 local (0 before)" "fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = 3;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_asg0 0 "fn: p = 0; into a *i64 local (D18)" "fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = 0;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_par 1 "fn: p = x; into a p: *i64 parameter (0 before)" "fn f(p: *i64): i64 {\n    var x = 3;\n    p = x;\n    return 0;\n}\nsyscall(60, f(0));\n"
tprow f_par0 0 "fn: p = 0; into a p: *i64 parameter (D18)" "fn f(p: *i64): i64 {\n    p = 0;\n    return 0;\n}\nsyscall(60, f(0));\n"
tprow f_pt 1 "fn: p = x; into a *Pt local (the control)" "struct Pt { a; b; }\nfn f(): i64 {\n    var x = 3;\n    var q: Pt = Pt { 1, 2 };\n    var p: *Pt = &q;\n    p = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_pt0 0 "fn: p = 0; into a *Pt local (D18: 1 before)" "struct Pt { a; b; }\nfn f(): i64 {\n    var q: Pt = Pt { 1, 2 };\n    var p: *Pt = &q;\n    p = 0;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_g 1 "fn: G = x; into a *i64 global (the control)" "var G: *i64 = 0;\nfn f(): i64 {\n    var x = 3;\n    G = x;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_g0 0 "fn: G = 0; into a *i64 global (D18: 1 before)" "var Y = 1;\nvar G: *i64 = &Y;\nfn f(): i64 {\n    G = 0;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_amp 0 "fn: p = &y; a pointer" "fn f(): i64 {\n    var x = 3;\n    var y = 4;\n    var p: *i64 = &x;\n    p = &y;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_gp 0 "fn: p = gp(); a : *i64 call" "var Y = 4;\nfn gp(): *i64 { return &Y; }\nfn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = gp();\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_cmp 0 "fn: p += 1; p = p + 1; p -= 1; on a *i64 local" "fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p += 1;\n    p = p + 1;\n    p -= 1;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_cmp8 0 "fn: p += 1; p = p + 2; var q: *u8 = p + 1; on a *u8 local" "fn f(): i64 {\n    var b = 3;\n    var p: *u8 = &b;\n    p += 1;\n    p = p + 2;\n    var q: *u8 = p + 1;\n    return 0;\n}\nsyscall(60, f());\n"
tprow f_cmpp 0 "fn: p += 1; p = p + 2; on a p: *u8 parameter" "fn f(p: *u8): i64 {\n    p += 1;\n    p = p + 2;\n    return 0;\n}\nsyscall(60, f(0));\n"
tprow f_ld 1 "fn: p = load64(&x); a word into a *i64 local (0 before)" "fn f(): i64 {\n    var x = 3;\n    var p: *i64 = &x;\n    p = load64(&x);\n    return 0;\n}\nsyscall(60, f());\n"
tprow z_ref 0 "zone: var X: *P2 = mkp(); refused by D24, no warning beside the refusal" 'struct P2 { a; b; }\nfn mkp(): P2 { var r: P2 = P2 { 1, 2 }; return r; }\nvar X: *P2 = mkp();\nsyscall(60, 0);\n'
tprow z_ref3 0 "zone: var X: *P3 = mk3(); refused (no frame), no warning beside the refusal" 'struct P3 { a; b; c; }\nfn mk3(): P3 { var r: P3 = P3 { 1, 2, 3 }; return r; }\nvar X: *P3 = mk3();\nsyscall(60, 0);\n'
tprow z_8b 1 "zone: var X: *P1 = mk1(); an 8 B struct's word warns, as in a fn (D14)" 'struct P1 { a; }\nfn mk1(): P1 { var r: P1 = P1 { 1 }; return r; }\nvar X: *P1 = mk1();\nsyscall(60, 0);\n'

# --- axis 13 (6.7.14, the user's decision D26 (a), 2026-10-16; issues/archived/2026-10-16-known-callee-pointer-or-f64-result-untyped.md) ---
# A known `&f` callee's `: *T` result carries the pointer type, as the direct call `gp()` does: `var w: *P2 = fncall0(&gp);`
# warned "assigning non-pointer to typed pointer" (the result was an untyped word) where `var x: *P2 = gp();` is quiet.
# A callee held in a variable stays a word and still warns (K4). The step half (`fncall0(&gp) + 1` steps one P2) is
# tests/tcyr/crossos/fncall_scalar_result.tcyr's.
#   the fix reverted (the lane's D27 commit)              -> RED 5: K0 K1 K2 K3 K5 (1 warning each)
#   `_call_scale_fix` without its `_icall_ps_beg` line     -> RED 5: K0 K1 K2 K3 K5 (the factor's fix reset the step)
KP='struct P2 { a; b; }\nvar G: P2 = P2 { 11, 22 };\nvar GI = 5;\nfn gp(): *P2 { return &G; }\nfn gi(): *i64 { return &GI; }\n'
tprow K0 0 "the filed repro 1, verbatim: var w: *P2 = fncall0(&gp); (1 before)" "$(cat docs/development/issues/repros/2026-10-16-known-callee-pointer-or-f64-result-untyped.cyr)"
tprow K1 0 "fn: var w: *P2 = callptr(&gp); (1 before)" "include \"lib/fnptr.cyr\"\n${KP}fn f(): i64 {\n    var w: *P2 = callptr(&gp);\n    return w.b;\n}\nsyscall(60, f());\n"
tprow K2 0 "fn: w = fncall0(&gp); into a *P2 local (1 before)" "include \"lib/fnptr.cyr\"\n${KP}fn f(): i64 {\n    var w: *P2 = &G;\n    w = fncall0(&gp);\n    return w.b;\n}\nsyscall(60, f());\n"
tprow K3 0 "zone: var W: *P2 = fncall0(&gp); (1 before)" "include \"lib/fnptr.cyr\"\n${KP}var W: *P2 = fncall0(&gp);\nsyscall(60, W.b);\n"
tprow K4 1 "fn: a callee held in a variable is a word (the control, D31)" "include \"lib/fnptr.cyr\"\n${KP}fn f(): i64 {\n    var fp = &gp;\n    var w: *P2 = fncall0(fp);\n    return w.b;\n}\nsyscall(60, f());\n"
tprow K5 0 "fn: var q: *i64 = fncall0(&gi); (1 before)" "include \"lib/fnptr.cyr\"\n${KP}fn f(): i64 {\n    var q: *i64 = fncall0(&gi);\n    return *q;\n}\nsyscall(60, f());\n"

# --- axis 14 (6.7.14; issues/archived/2026-10-16-typed-pointer-warning-string-literal-and-address-of-subscript.md) ---
# A STRING LITERAL alone into a BYTE pointer (`*u8` / `*i8`) is a pointer: `var s: *u8 = "abc";`, `t = "xyz";` and the
# zone's `var p: *u8 = "abc";` warned (D18 (a) carried the warning to the assignment and the zone), on valid code that
# runs right (the C-string idiom). And a `*T` destination whose value was refused as `&a[i]` warned beside the refusal.
# `_tp_exempt` (the null literal and the byte pointer's string) and `_tp_refd_at` (the `&a[i]` refusal's token; the value
# spanning it is not warned about). 6.7.14 left any other `*T` from a string literal warning (SK1-SK3).
#   the bite reverted (the D28 commit, b646484c)          -> RED 9: S0 S0z S1 S2 (warned) S0a A2 A3 A4 A5 (a warning beside)
#   `_tp_exempt` without its string arm                   -> RED 4: S0 S0z S1 S2
#   `_sub_post` without the `_tp_refd_at` mark            -> RED 5: S0a A2 A3 A4 A5
#   `_tp_warn_l` passing no element kind                  -> RED 2: S0 (`t = "xyz";`) S1 (`p = "xy";`, a parameter)
#     (retired by 6.7.15's D59: no element kind is read, `_tp_warn_l` is gone)
# (A1 A6 A7, a declaration, were quieted by the D28 commit's `_tp_warn_decl` / the zone's `_scv_err`.)
# 6.7.15 (6.7.14's D53 applied as worded — the user's decision D59, 2026-10-18;
# issues/archived/2026-10-17-6714-behaviour-changes-beyond-the-decisions-text.md item 18): NO string literal warns into ANY `*T`,
# as the literal 0 never does — SK1-SK3 (`*i64`, the zone's `*i64`, a one-byte struct's `*B1`) and SK4 (`*f64`, `*i32`,
# a `*P2`) are quiet; a value that is no literal (SK5) still warns. Warning text only: the binaries are unchanged.
#   `_tp_exempt` with 6.7.14's `_ek_w(ed) != 1` test (the lane before D59) -> RED 4: SK1 (2) SK2 (1) SK3 (2) SK4 (3)
tpx() {   # <name> <want warnings> <want errors> <want exit or -> <what> <source, printf %b>
    printf '%b' "$6" > "$T"
    build
    n=$(warns)
    ne=$(grep -c '^error' "$E" || true)
    x=-
    if [ "$4" != - ] && [ -s "$O" ]; then chmod +x "$O"; x=0; "$O" > /dev/null 2>&1 || x=$?; fi
    if [ "$n" -ne "$2" ] || [ "$ne" -ne "$3" ] || [ "$x" != "$4" ]; then
        echo "  FAIL axis $AX $1: $5 — $n warning(s) / $ne error(s) / exit $x, want $2 / $3 / $4"; fail=1
    else echo "  ok axis $AX $1: $5 — $n / $ne / exit $x"; fi
}
RS=docs/development/issues/repros/2026-10-16-typed-pointer-warning-string-literal-and-address-of-subscript
[ -f "$RS.cyr" ] && [ -f "$RS-zone.cyr" ] && [ -f "$RS-address-of-subscript.cyr" ] || { echo "FAIL: typed_pointer_warn_sign: $RS*.cyr missing"; exit 1; }
AX=14   # the axis `tpx` names in its lines (its axis 15 and 16 rows said 'axis 14')
tpx S0 0 0 218 "the filed repro 1 verbatim: var s: *u8 = \"abc\"; t = \"xyz\"; (2 warnings before)" "$(cat "$RS.cyr")"
tpx S0z 0 0 98 "the filed zone repro verbatim: var p: *u8 = \"abc\"; (1 warning before)" "$(cat "$RS-zone.cyr")"
tpx S0a 0 1 - "the filed &a[i] repro verbatim: p = &a[1]; refused once (a warning beside it before)" "$(cat "$RS-address-of-subscript.cyr")"
tpx S1 0 0 30 "fn: var s: *i8 = \"abc\"; p = \"xy\"; into a p: *u8 parameter; G = \"q\"; into a *u8 global" 'fn f(p: *u8): i64 {\n    var s: *i8 = "abc";\n    p = "xy";\n    return load8(s) + load8(p);\n}\nvar G: *u8 = 0;\nfn g(): i64 { G = "q"; return load8(G); }\nsyscall(60, f(0) + g() - 300);\n'
tpx S2 0 0 241 "top level after a statement: var q: *u8 = \"x\"; r = \"yz\";" 'syscall(39);\nvar q: *u8 = "x";\nvar r: *u8 = 0;\nr = "yz";\nsyscall(60, load8(q) + load8(r));\n'
tpx SK1 0 0 0 "D59: a *i64 from a string literal is quiet (a declaration, an assignment; 2 warnings through 6.7.14)" 'fn main(): i64 {\n    var s: *i64 = "abc";\n    var t: *i64 = 0;\n    t = "xyz";\n    return 0;\n}\nsyscall(60, main());\n'
tpx SK2 0 0 0 "D59: the zone's var p: *i64 = \"abc\"; is quiet (1 through 6.7.14)" 'var p: *i64 = "abc";\nsyscall(60, 0);\n'
tpx SK3 0 0 0 "D59: a *B1 (a 1-byte struct, step 1) from a string literal is quiet (zone, fn; 2 through 6.7.14)" 'struct B1 { a: u8; }\nvar p: *B1 = "abc";\nfn f(): i64 { var q: *B1 = "abc"; return 0; }\nsyscall(60, f());\n'
tpx SK4 0 0 90 "D59: *f64, *i32 and a *P2 from a string literal are quiet, and read the literal's bytes (3 through 6.7.14)" 'struct P2 { a; b; }\nvar G: *P2 = 0;\nfn main(): i64 {\n    var f: *f64 = "abcdefgh";\n    var i: *i32 = "abcd";\n    G = "hijklmnopqrstuvw";\n    return load8(f) + load8(i) - load8(G);\n}\nsyscall(60, main());\n'
tpx SK5 2 0 0 "control: a value that is no literal still warns into a *i64 (a declaration, an assignment)" 'fn main(): i64 {\n    var n = 5;\n    var s: *i64 = n;\n    s = 7;\n    return 0;\n}\nsyscall(60, main());\n'
tpx A1 0 1 - "fn: var q: *i64 = &a[0]; refused once" 'fn main(): i64 {\n    var a: i64[4];\n    var q: *i64 = &a[0];\n    return 0;\n}\nsyscall(60, main());\n'
tpx A2 0 1 - "fn: G = &a[1]; into a *i64 global, refused once" 'var G: *i64 = 0;\nfn main(): i64 {\n    var a: i64[4];\n    G = &a[1];\n    return 0;\n}\nsyscall(60, main());\n'
tpx A3 0 1 - "top level: P = &A[1]; into a *i64 global, refused once" 'var A: i64[4];\nvar P: *i64 = 0;\nsyscall(39);\nP = &A[1];\nsyscall(60, 0);\n'
tpx A4 0 1 - "fn: pp = &ps[1]; into a *Pt local, refused once" 'struct Pt { a; b; }\nfn main(): i64 {\n    var ps: Pt[4];\n    var pp: *Pt = &ps;\n    pp = &ps[1];\n    return 0;\n}\nsyscall(60, main());\n'
tpx A5 0 1 - "fn: p = &b[1]; with b a *i64, refused once" 'fn main(): i64 {\n    var a: i64[4];\n    var b: *i64 = &a;\n    var p: *i64 = &a;\n    p = &b[1];\n    return 0;\n}\nsyscall(60, main());\n'
tpx A6 0 1 - "zone: var P: *i64 = &A[1]; refused once" 'var A: i64[4];\nvar P: *i64 = &A[1];\nsyscall(60, 0);\n'
tpx A7 0 1 - "top level after a statement: var P: *i64 = &A[1]; refused once" 'var A: i64[4];\nsyscall(39);\nvar P: *i64 = &A[1];\nsyscall(60, 0);\n'

# --- axis 15 (6.7.15; issues/archived/2026-10-17-string-literal-expression-into-byte-pointer-still-warns.md) ---
# A string literal's address plus or minus ONE integer operand (an integer / char literal or a single name), and the
# literal under parentheses that wrap it whole, are its address too: `var s: *u8 = "abc" + 1;` and `var t: *u8 =
# ("xyz");` warned (6.7.14 exempted the literal only alone before the `;`). `_tp_str_exempt` (parse/decl/gvar_init.cyr), at every
# site `_tp_exempt` serves: a declaration in a fn, after the first statement and in the zone, an assignment. Any other
# expression is judged as before (SLK1, SLK2). Warning text only: no binary changes (each row's exit is the one before).
#   `_tp_exempt` without `_tp_str_exempt` (the literal alone, the lane before the bite) -> RED 6: SL0 (2) SL1 (6)
#                                                                 SL2 (4) SL3 (3) SL4 (1) SL5 (1)
AX=15
tpx SL0 0 0 218 "the filed repro verbatim: \"abc\" + 1 and (\"xyz\") into a *u8 (2 warnings before)" 'include "lib/syscalls.cyr"\nfn main(): i64 {\n    var s: *u8 = "abc" + 1;\n    var t: *u8 = ("xyz");\n    return load8(s) + load8(t);\n}\nsyscall(60, main());\n'
tpx SL1 0 0 111 "fn: \"abc\" + 1, (\"xyz\"), ((\"x\")), \"abc\" - 0, (\"abc\" + 1), (\"abc\") + n are quiet" 'fn main(): i64 {\n    var n = 1;\n    var a: *u8 = "abc" + 1;\n    var b: *u8 = ("xyz");\n    var c: *u8 = (("x"));\n    var d: *u8 = "abc" - 0;\n    var e: *u8 = ("abc" + 1);\n    var f: *u8 = ("abc") + n;\n    return load8(a) + load8(b) + load8(c) + load8(d) + load8(e) + load8(f) - 520;\n}\nsyscall(60, main());\n'
tpx SL2 0 0 135 "assignments: t = (\"xyz\"); t = \"abc\" + n; into a *u8 local, a parameter, a *u8 global" 'var G: *u8 = 0;\nfn f(p: *u8): i64 {\n    var n = 2;\n    var t: *u8 = 0;\n    t = ("xyz");\n    var r = load8(t);\n    t = "abc" + n;\n    p = (("pq")) + 1;\n    G = ("g") - 0;\n    return r + load8(t) + load8(p) + load8(G) - 300;\n}\nsyscall(60, f(0));\n'
tpx SL3 0 0 192 "zone: var P: *u8 = (\"abc\"); var P2: *u8 = \"abc\" + 1; var Q: *i64 = ((\"abcdefgh\")) - 0;" 'var P: *u8 = ("abc");\nvar P2: *u8 = "abc" + 1;\nvar Q: *i64 = (("abcdefgh")) - 0;\nsyscall(60, load8(P) + load8(P2) + load8(Q) - 100);\n'
tpx SL4 0 0 120 "after a first statement: var q: *u8 = (\"x\") + 0;" 'syscall(39);\nvar q: *u8 = ("x") + 0;\nsyscall(60, load8(q));\n'
tpx SL5 0 0 98 "a *i64 from (\"abc\") + 1 (D59 and the shape together)" 'fn main(): i64 {\n    var s: *i64 = ("abc") + 1;\n    return load8(s);\n}\nsyscall(60, main());\n'
tpx SLK1 1 0 - "control: var p: *u8 = \"abc\" + x * 2; still warns (not one operand)" 'fn main(): i64 {\n    var x = 1;\n    var p: *u8 = "abc" + x * 2;\n    return 0;\n}\nsyscall(60, main());\n'
tpx SLK2 1 0 - "control: a char literal plus 0 is no string: var p: *u8 = 'a' + 0; still warns" 'fn main(): i64 {\n    var p: *u8 = '"'"'a'"'"' + 0;\n    return 0;\n}\nsyscall(60, main());\n'

# --- axis 16 (6.7.16; issues/archived/2026-10-18-str-call-into-str-pointer-declaration-or-global-warns-typed-pointer.md) ---
# A `: Str` call into a `*Str` declaration or global is quiet now (tests/gates/diagnostics/false_warnings_valid_shapes.sh
# SP0 SP1): `_tp_call_pointee` takes only a value whose declared type IS the pointee and that pointee a `Str` (a handle,
# the header's address) — since the field bite, every value the `*T` local's arm types (`_tpv_sid`: a call, a method,
# a `: Str` field, a `Str` name, wrapped whole; false_warnings_valid_shapes.sh SF0-SF3). These still warn: a `: Q1` call (an 8-byte struct, its word) into a `*Str` — a declaration in a
# fn and in the zone, a global assignment, the method forms (SC1); a `: P1` call into a `*P1` (a struct of 8 B or less is
# returned as its word, not an address — SC2); `str_from(..)` into a `**Str` (SC3); a `: Str` call that is not the
# whole value (SC4). 6.8.9: a declaration refuses the `: Q1` call too. Mutation: `_tp_call_pointee` without its `Str` test -> RED SC2 and axis 12's z_8b (0 warnings, the
# struct's word taken as an address); `_tpv_sid` taking a call's return whatever follows the call (its whole-value test,
# `_tpv_end_at`) -> RED SC4 (6.7.16's first form, `_tp_fcall_ret`, is gone). 6.8.8: an assignment of it is refused (`_ppd_sval`).
AX=16
SCH='include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct Q1 { a; }\nstruct H { name: Str; n; }\nfn H_mq(self: H): Q1 { var q: Q1; q.a = 3; return q; }\nfn mkq(): Q1 { var q: Q1; q.a = 3; return q; }\nvar _ai = alloc_init();\n'
tpx SC1 0 5 - "a : Q1 call into a *Str, declared (6.8.9) or assigned (6.8.8), as into a *P: refused, once each (five warnings through 6.8.7)" "${SCH}var GP: *Str = 0;\nvar GQ: *Str = mkq();\nfn main(): i64 {\n    var h: H = alloc(16);\n    var p: *Str = mkq();\n    GP = mkq();\n    var m: *Str = h.mq();\n    GP = h.mq();\n    return 0;\n}\nsyscall(60, main());\n"
tpx SC2 1 0 - "a : P1 call into a *P1 (an 8-byte struct's word, no address)" 'struct P1 { a; }\nfn mk1(): P1 { var p: P1; p.a = 7; return p; }\nfn main(): i64 { var o: *P1 = mk1(); return 0; }\nsyscall(60, main());\n'
tpx SC3 2 0 - "str_from(..) into a **Str declaration and global" "${SCH}var GPP: **Str = 0;\nfn main(): i64 {\n    var pp: **Str = str_from(\"x\");\n    GPP = str_from(\"y\");\n    return 0;\n}\nsyscall(60, main());\n"
tpx SC4 2 0 - "a : Str call that is not the whole value: str_from(..) + 0 into a *Str declaration and global" "${SCH}var GP: *Str = 0;\nfn main(): i64 {\n    var p: *Str = str_from(\"x\") + 0;\n    GP = str_from(\"y\") + 0;\n    return 0;\n}\nsyscall(60, main());\n"

# ── the five-leg rows (6.7.16) ────────────────────────────────────────────────────────────────────
# `tp5` compiles a row on x86_64, PE and Mach-O (the env legs of $CC) and on the aarch64 / cx compilers built from this
# tree, and wants rc 0, a binary, and EXACTLY its warning lines (`L:C` each, "assigning non-pointer to typed pointer";
# no other error or warning line) on each; a row with an exit runs on x86_64, aarch64 (qemu), cx (cxvm) and PE (wine).
# Without qemu-aarch64 / wine the runs are a SKIP by name and the gate exits 77.
X5=0
X5N=0
_x5_init() {
    [ "$X5" -eq 1 ] && return 0
    X5=1
    X5L="x86_64 pe macho"
    if "$CC" < src/main_aarch64.cyr > "$X/cc_a64" 2> /dev/null && [ -s "$X/cc_a64" ]; then chmod +x "$X/cc_a64"; X5L="$X5L aarch64"
    else echo "  FAIL five-leg rows: src/main_aarch64.cyr did not build"; fail=1; fi
    if "$CC" < src/main_cx.cyr > "$X/cc_cx" 2> /dev/null && [ -s "$X/cc_cx" ] && "$CC" < programs/cxvm.cyr > "$X/cxvm" 2> /dev/null && [ -s "$X/cxvm" ]; then
        chmod +x "$X/cc_cx" "$X/cxvm"; X5L="$X5L cx"
    else echo "  FAIL five-leg rows: src/main_cx.cyr or programs/cxvm.cyr did not build"; fail=1; fi
    HAVE_QEMU=1; command -v qemu-aarch64 > /dev/null 2>&1 || { HAVE_QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
    HAVE_WINE=1; command -v wine > /dev/null 2>&1 || { HAVE_WINE=0; echo "  SKIP: the PE runs (wine is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
}
_x5_cc() {   # <leg> <name>: $X/<name>.<leg> (+ .err); rc in $rc
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$X/$2.cyr" > "$X/$2.$1" 2> "$X/$2.$1.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$X/$2.cyr" > "$X/$2.$1" 2> "$X/$2.$1.err" || rc=$? ;;
        macho)   CYRIUS_MACHO=1 timeout 60 "$CC" < "$X/$2.cyr" > "$X/$2.$1" 2> "$X/$2.$1.err" || rc=$? ;;
        aarch64) timeout 60 "$X/cc_a64" < "$X/$2.cyr" > "$X/$2.$1" 2> "$X/$2.$1.err" || rc=$? ;;
        cx)      timeout 60 "$X/cc_cx" < "$X/$2.cyr" > "$X/$2.$1" 2> "$X/$2.$1.err" || rc=$? ;;
    esac
}
_x5_run() {   # <leg> <name>: the exit in $got ('-' for a leg that does not run here)
    got=0
    case $1 in
        x86_64)  timeout 30 "$X/$2.$1" > /dev/null 2>&1 || got=$? ;;
        aarch64) if [ "$HAVE_QEMU" = 0 ]; then got=-; return 0; fi
                 timeout 60 qemu-aarch64 "$X/$2.$1" > /dev/null 2>&1 || got=$? ;;
        cx)      timeout 60 "$X/cxvm" < "$X/$2.$1" > /dev/null 2>&1 || got=$? ;;
        pe)      if [ "$HAVE_WINE" = 0 ]; then got=-; return 0; fi
                 mkdir -p "$WHM"; cp "$X/$2.$1" "$X/$2.exe"
                 (cd "$X" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > /dev/null 2>&1) || got=$? ;;
        *)       got=- ;;
    esac
}
tp5() {   # <name> <what> <source (printf %b)> <want warnings: `L:C` per line, or empty> <want exit or ->
    _x5_init
    printf '%b' "$3" > "$X/$1.cyr"
    : > "$X/$1.want"
    for lc in $4; do echo "warning:<source>:$lc: assigning non-pointer to typed pointer" >> "$X/$1.want"; done
    for leg in $X5L; do
        _x5_cc "$leg" "$1"
        X5N=$((X5N + 1))
        grep -E '^(error|warning)' "$X/$1.$leg.err" > "$X/$1.$leg.got" || true
        if [ "$rc" -ne 0 ] || [ ! -s "$X/$1.$leg" ]; then echo "  FAIL axis $AX $1 ($leg): $2 — rc $rc: $(grep '^error' "$X/$1.$leg.err" | head -1)"; fail=1; continue; fi
        if ! cmp -s "$X/$1.$leg.got" "$X/$1.want"; then echo "  FAIL axis $AX $1 ($leg): $2 — got $(wc -l < "$X/$1.$leg.got") line(s): $(tr '\n' '|' < "$X/$1.$leg.got") want: $(tr '\n' '|' < "$X/$1.want")"; fail=1; continue; fi
        x=-
        if [ "$5" != - ]; then chmod +x "$X/$1.$leg"; _x5_run "$leg" "$1"; x=$got; fi
        if [ "$x" != - ] && [ "$x" != "$5" ]; then echo "  FAIL axis $AX $1 ($leg): $2 — exit $x, want $5"; fail=1
        else echo "  ok axis $AX $1 ($leg): $2 — $(wc -l < "$X/$1.$leg.got") warning(s), exit $x"; fi
    done
}

# --- axis 16, the `*T` LOCAL (6.7.16; issues/archived/2026-10-19-str-call-into-other-struct-pointer-local-not-warned.md) ---
# The local arm kept ANY struct a call is declared to return (v6.5.28), whatever the local points at and whatever followed
# the call, so `p = str_from(..);` into a `*P` local said nothing where the declaration and a `*P` global warn — p held a
# `Str` header's address and `p.b` read its length. Into a `*T` local or `p: *T` parameter (the typed-pointer bit) the
# value is now typed as one whole primary and kept only when it is T (`_asg_ret_peek` / `_tpv_sid`, parse/assign_copy.cyr); a handle
# (`var a: P3 = ..`, no `*`) keeps the call arm: a struct call into it is a rebind at any type (6.6.16 (C2)), quiet as its
# declaration and a handle global are. Warning text only: each row's binary and exit are the ones before.
#   the lane's compiler before the bite (54f7790b)                          -> RED SC5 (11:24 missing) SC6 (none of 5)
#   `_asg_ret_peek` without the handle arm (a `P3` handle typed as a `*T`)    -> RED SC7 (`a = str_from(..)` warned)
#   `_tpv_sid` taking a call's return whatever follows the call              -> RED SC6 (`mkh().n`, `str_from(..) + 0`) SC7
#   `_tpv_sid` not walking the fields after a call                            -> RED SC7 (`mkh().name`, `mkh().nm()` warned)
tpx SC5 0 3 - "the filed repro verbatim: str_from(..) into another struct's *P, a local, a global, a declaration: refused, once each (6.8.6; three warnings since 6.7.16)" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct P { a; b; }\nvar GP: *P = 0;\nfn main(): i64 {\n    alloc_init();\n    var s: P;\n    s.a = 1;\n    s.b = 2;\n    var p: *P = &s;\n    p = str_from("abc");\n    GP = str_from("abc");\n    var d: *P = str_from("abc");\n    return p.b + s.b * 10;\n}\nsyscall(60, main());\n'
tp5 SC5w "... and through + 0 (a value that is not the whole call) each still warns" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct P { a; b; }\nvar GP: *P = 0;\nfn main(): i64 {\n    alloc_init();\n    var s: P;\n    s.a = 1;\n    s.b = 2;\n    var p: *P = &s;\n    p = str_from("abc") + 0;\n    GP = str_from("abc") + 0;\n    var d: *P = str_from("abc") + 0;\n    return p.b + s.b * 10;\n}\nsyscall(60, main());\n' "11:28 12:29 13:36" 23
SCL='include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct P { a; b; }\nstruct P1 { a; }\nstruct P3 { a; b; c; }\nstruct Q1 { a; }\nstruct H { name: Str; n; }\nfn mk1(): P1 { var r: P1; r.a = 7; return r; }\nfn mkp(): P { var r: P; r.a = 4; r.b = 5; return r; }\nfn mkq(): Q1 { var q: Q1; q.a = 3; return q; }\nfn mkh(): H { var h: H = alloc(16); h.name = str_from("cd"); h.n = 4; return h; }\nfn H_nm(self: H): Str { return self.name; }\n'
tp5 SC6 "into a *T: a p: *P parameter, a *i64 local, an 8-byte struct's field, a call's i64 field, a call that is not the whole value (all quiet before)" "${SCL}fn fp(p: *P): i64 {\n    p = str_from(\"abc\") + 0;\n    return 0;\n}\nfn main(): i64 {\n    alloc_init();\n    var x = 1;\n    var q: *i64 = &x;\n    q = str_from(\"abc\");\n    var h: *Str = 0;\n    var k: *Str = mkq().a;\n    h = mkh().n;\n    h = str_from(\"x\") + 0;\n    var s: P;\n    return fp(&s);\n}\nsyscall(60, main());\n" "14:28 21:24 23:26 24:16 25:26" 0
tp5 SC7 "controls, quiet: a : Str call / field / method into a *Str, into a Str handle, a : P1 / : P call copied through a *P1 / *P, a Str call into an untyped name" "${SCL}fn main(): i64 {\n    alloc_init();\n    var h: *Str = 0;\n    h = str_from(\"abc\");\n    var t: Str = str_from(\"x\");\n    t = str_from(\"wxyz\");\n    var l: *Str = 0;\n    l = mkh().name;\n    var m: *Str = 0;\n    m = mkh().nm();\n    var s1: P1;\n    var o: *P1 = &s1;\n    o = mk1();\n    var s: P;\n    var p: *P = &s;\n    p = mkp();\n    var a = 0;\n    a = str_from(\"ab\");\n    var u = a;\n    return str_len(h) + str_len(t) * 2 + str_len(l) * 3 + str_len(m) * 4 + s1.a * 5 + s.b * 6 + str_len(u) * 7;\n}\nsyscall(60, main());\n" "" 104

# --- axis 17, the classic-for STEP (6.7.16; met with issues/archived/2026-10-19-str-call-into-other-struct-pointer-local-not-warned.md) ---
# The warning is given at every `*T` site (6.7.13's D18 (a)), but a plain classic-for step `p = 7` / `G = 7` / `q = x`
# into a `*T` local, parameter or global (or a struct handle) said nothing: the step shared the statement's store and
# its aggregate dispatch (6.6.12, 6.6.20), not its warning. `_for_step_tpw` (parse/ctrl.cyr) is the statement's test,
# with the step's `)` as the value's end for the exemptions (`_tp_term`), so `p = 0`, `p = (0)`, a string literal, a
# pointer, a `: Str` call into a `*Str` (wrapped too) and a struct call into a handle stay quiet; a compound step `q += 1`
# is never warned (as the statement). The tuple (R12) and `&a[i]` refusals in a step are not warned beside.
# Warning text only: each row's binary is the one before.
#   the lane's compiler before the bite (ff48c444)                         -> RED FS1 (none of 7) FS3 (4:25 missing)
#   `_for_step_tpw` judging with `_tp_term` left at `;`                     -> RED FS2 (the null / string / wrap exemptions) FS3
#   `_for_step_aggregate`'s `_asg_ret_peek` with `_tp_term` left at `;`     -> RED FS2 (`h = (str_from(..))` warned)
AX=17
tp5 FS1 "a plain step into a *T: a *P local, a *P global, a *i64, a : Str call + 0 into a *P, a P3 handle, x + 1, a p: *P parameter (all quiet before)" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct P { a; b; }\nstruct P3 { a; b; c; }\nvar G: *P = 0;\nvar GI: *i64 = 0;\nfn fp(p: *P): i64 {\n    var j = 0;\n    for (j = 0; j < 1; p = 9) { j = j + 1; }\n    return 0;\n}\nfn main(): i64 {\n    alloc_init();\n    var s: P;\n    var p: *P = &s;\n    var x = 3;\n    var q: *i64 = &x;\n    var a: P3 = alloc(24);\n    var i = 0;\n    for (i = 0; i < 1; p = 7) { i = i + 1; }\n    for (i = 0; i < 1; G = 7) { i = i + 1; }\n    for (i = 0; i < 1; q = x) { i = i + 1; }\n    for (i = 0; i < 1; p = str_from("ab") + 0) { i = i + 1; }\n    for (i = 0; i < 1; a = 5) { i = i + 1; }\n    for (i = 0; i < 1; GI = x + 1) { i = i + 1; }\n    return fp(&s);\n}\nsyscall(60, main());\n' "9:29 20:29 21:29 22:29 23:46 24:29 25:34" 0
tp5 FS2 "controls, quiet: p = 0, p = (0), G = 0, a string literal (+ 1, wrapped), a pointer, a : *i64 call, a : Str call into a *Str (wrapped), a Str call into an untyped name, q += 0" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct P { a; b; }\nstruct P3 { a; b; c; }\nvar G: *P = 0;\nvar Y = 4;\nfn gp(): *i64 { return &Y; }\nfn main(): i64 {\n    alloc_init();\n    var s: P;\n    s.a = 1;\n    s.b = 2;\n    var p: *P = &s;\n    var x = 3;\n    var q: *i64 = &x;\n    var u: *u8 = 0;\n    var h: *Str = 0;\n    var a = 0;\n    var i = 0;\n    for (i = 0; i < 1; p = 0) { i = i + 1; }\n    for (i = 0; i < 1; p = (0)) { i = i + 1; }\n    for (i = 0; i < 1; G = 0) { i = i + 1; }\n    for (i = 0; i < 1; u = "abc") { i = i + 1; }\n    var r = load8(u);\n    for (i = 0; i < 1; u = ("abc") + 1) { i = i + 1; }\n    r = r + load8(u);\n    for (i = 0; i < 1; q = gp()) { i = i + 1; }\n    r = r + load64(q);\n    for (i = 0; i < 1; q = &x) { i = i + 1; }\n    r = r + load64(q);\n    for (i = 0; i < 1; h = (str_from("wxyz"))) { i = i + 1; }\n    r = r + str_len(h);\n    for (i = 0; i < 1; h = str_from("v")) { i = i + 1; }\n    r = r + str_len(h);\n    for (i = 0; i < 1; a = str_from("xy")) { i = i + 1; }\n    var w = a;\n    r = r + str_len(w);\n    for (i = 0; i < 1; p = &s) { i = i + 1; }\n    r = r + p.b;\n    for (i = 0; i < 1; q += 0) { i = i + 1; }\n    return r;\n}\nsyscall(60, main());\n' "" 211
tp5 FS3 "top level: a step G = 7 into a *P global warns, G = 0 does not" 'struct P { a; b; }\nvar G: *P = 0;\nvar i = 0;\nfor (i = 0; i < 1; G = 7) { i = i + 1; }\nfor (i = 0; i < 1; G = 0) { i = i + 1; }\nsyscall(60, i);\n' "4:25" 1
[ "$X5N" -ge 30 ] || { echo "  FAIL axes 16-17: the five-leg rows ran $X5N row-legs (floor 30)"; fail=1; }

# --- axis 18 (6.7.16; met in the s16 lane's D73 bite) ---
# A `Str` HANDLE's name into a `*Str` is quiet too: a handle holds the header's address, as a `*Str` does. A `Str` handle
# GLOBAL (`var p: *Str = GA;`, `GQ = GA;`, `((GA))`, in a fn, after a statement, in the zone) and a closure's captured
# handle (`var y: *Str = h;`, `GQ = h;`) warned "assigning non-pointer to typed pointer" — a handle LOCAL was already quiet
# (TH1: 0 warnings, 8 before). A `Str` handle into a `*Q1` still warns (TH2). An untyped top-level global from a `: Str`
# call (`var bb = str_from(..)`) into a `*Str` is quiet (TH3): f16's reader (`_tpv_sid`, bccbc3318) takes the name's
# recorded `: Str` result, though `bb.len` stays "no struct type in scope" (s16 pinned it warning; f16 made it quiet;
# the wave-4 integration keeps the quiet one — the value IS a header's address). Mutation: `_tp_call_pointee` without
# its `_tp_hdl_name` arm -> RED TH1 (8 warnings).
AX=18
tpx TH1 0 0 54 "a Str handle global / a captured handle into a *Str declaration or global: in a fn, a closure, after a statement, the zone (8 warnings before)" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nvar GA: Str = 0;\nvar GQ: *Str = 0;\nvar GZ: *Str = GA;\nvar GZ2: *Str = (GA);\nfn f(h: Str): i64 {\n    var y: *Str = GA;\n    GQ = ((GA));\n    var c = || { var y3: *Str = h; GQ = h; return str_len(y3); };\n    return str_len(y) + callptr(c) + str_len(GQ);\n}\nvar _ai = alloc_init();\nGA = str_from("ab");\nvar LY: *Str = GA;\nGQ = (GA);\nvar r = str_len(LY) * 10 + str_len(GQ) + f(str_from("xyz")) * 100;\nsyscall(60, r % 256);\n'
tpx TH2 0 1 - "control: a Str handle global into a *Q1 is refused (6.8.6; it warned)" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nstruct Q1 { a; }\nvar GA: Str = 0;\nvar _ai = alloc_init();\nvar q: *Q1 = GA;\nsyscall(60, 0);\n'
tpx TH3 0 0 - "an untyped top-level global from a : Str call into a *Str is quiet" 'include "lib/syscalls.cyr"\ninclude "lib/str.cyr"\nvar GQ: *Str = 0;\nvar _ai = alloc_init();\nvar bb = str_from("x");\nGQ = bb;\nsyscall(60, 0);\n'

# --- axis 19 (6.8.5; met in the lane's unit L3) ---
# Any struct's handle into a pointer to that struct is quiet, as TH1's `Str` handle is: a handle holds the struct's address. A
# handle global (in a fn, after a statement, in the zone, in parentheses) and a captured handle (a generic struct's too)
# warned; a handle local never did. Into another struct's pointer, with something added, and an untyped or integer value: as
# before.
AX=19
HK='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/fnptr.cyr"\nstruct K3 { x; y; z; }\nstruct Q1 { a; }\nstruct Bx<T> { v: T; n; }\nvar GH: K3 = 0;\nvar GQ: *K3 = 0;\n'
tpx TH4 0 0 15 "a struct handle global / a captured handle into a pointer to its struct: in a fn, a closure, after a statement, the zone (8 warnings before)" "${HK}var GZ: *K3 = GH;\nvar GZ2: *K3 = (GH);\nvar _a = alloc_init();\nGH = alloc(24);\nvar LQ: *K3 = GH;\nGQ = (GH);\nfn f(): i64 {\n    var p: *K3 = GH;\n    GQ = GH;\n    var h: K3 = alloc(24);\n    var b: Bx<i64> = alloc(16);\n    var c = |x| { var q: *K3 = h; var r: *Bx<i64> = (b); return (q == h) + (r == b) * 2; };\n    return (p == GH) * 4 + (GQ == GH) * 8 + fncall1(c, 0);\n}\nsyscall(60, f());\n"
tpx TH5 3 2 - "controls: into another struct's pointer (refused, 6.8.6), a sum, an untyped global, an integer" "${HK}var GU = 0;\nvar _a = alloc_init();\nGH = alloc(24);\nfn f(): i64 {\n    var p: *Q1 = GH;\n    var h: K3 = alloc(24);\n    var c = |x| { var q: *Q1 = h; return 0; };\n    var r: *K3 = GH + 0;\n    var s: *K3 = GU;\n    var t: *K3 = 7;\n    return 0;\n}\nsyscall(60, f());\n"

# --- axis 20 (6.8.7) ---
# An if-expression whose every branch is a pointer is one. `q = if (c) { p } else { &l };` warned: p steps by its struct's size, `&l` by one
# byte, so the value kept neither step, and a value with no step was "no pointer". Each branch is what it is alone: an address, a typed
# pointer, a string, the literal 0, such an if-expression. Into a struct that holds its bytes the word is stored in the first field (guide,
# "Struct copies"), so there the warning stays, as it does for an untyped branch.
AX=20
IE='include "lib/syscalls.cyr"\ninclude "lib/fnptr.cyr"\nstruct P { a; b; }\nvar g: P = P { 1, 2 };\nvar gp: *P = &g;\nvar gh: P = &g;\nvar gc = 1;\nfn mkp(): *P { return &g; }\nfn dbl(x: i64): i64 { return x * 2; }\n'
tp5 TH6 "each of these is a pointer: into a *P, a p: *P parameter, a *P global, a handle, a for step, a *u8; elif, a branch in a branch, a call, a step, the literal 0, a string moved, a fn (16 warnings before)" "${IE}var z: *P = if (gc) { gp } else { &g };\ngc = 1;\nvar y: *P = if (gc) { gp } else { &g };\nfn f(p: *P, c): i64 {\n    var l = P { 1, 5 };\n    var q: *P = if (c) { p } else { &l };\n    q = if (c) { p } else { &l };\n    q = (if (c) { (&l) } else { p });\n    q = if (c == 2) { p } elif (c) { &l } else { mkp() };\n    q = if (c) { if (c) { &l } else { p } } else { p + 0 };\n    q = if (c) { &l } else { 0 };\n    q = if (c) { &l + 0 } else { callptr(&mkp) };\n    p = if (c) { p } else { &l };\n    gp = if (c) { p } else { &l };\n    var h: P = &g;\n    h = if (c) { &l } else { p };\n    for (var i = 0; i < 1; q = if (c) { &l } else { gp }) { i += 1; }\n    var b: *u8 = \"abc\";\n    var s: *u8 = \"x\";\n    s = if (c) { b } else { \"y\" };\n    s = if (c) { \"zya\" + 2 } else { b };\n    var k: *fn(i64): i64 = &dbl;\n    k = if (c) { &dbl } else { |x| x + 1 };\n    return q.b * 10 + h.b + load8(s) - 97 + z.b + y.b;\n}\nsyscall(60, f(&g, 1));\n" "" 59
tp5 TH7 "controls: an untyped branch, a number, a comparison; and a struct that holds its bytes, a local and a by-value parameter" "${IE}fn v(x: P, p: *P, c): i64 {\n    x = if (c) { p } else { 0 };\n    return x.b;\n}\nfn f(p: *P, u, c): i64 {\n    var q: *P = if (c) { p } else { u };\n    q = if (c) { u } else { p };\n    q = if (c) { p } else { 7 };\n    q = if (c) { p } else { p == u };\n    var o = P { 3, 4 };\n    o = if (c) { p } else { 0 };\n    return o.b + v(g, p, c);\n}\nsyscall(60, f(&g, 5, 1));\n" "11:32 15:40 16:32 17:32 18:37 20:32" 6
tp5 TH8 "a comparison is no pointer, whatever it compares: an address, a string or a pointer moved, on its left" "${IE}fn f(p: *P, c): i64 {\n    var q: *P = if (c) { p } else { &g + 8 == p };\n    q = if (c) { p } else { \"ab\" + 1 == p };\n    q = if (c) { p + 1 > p } else { p };\n    q = if (c) { p } else { &g + 1 > 5 && c };\n    return q == 0;\n}\nsyscall(60, f(&g, 0));\n" "11:50 12:44 13:40 14:46" 1

# --- axis 21 (6.8.8) ---
# A value of the destination's own type is no "non-pointer", though it has no step: a handle that a call through `&f`, an if-expression of
# handles or a generic call gives (TS1), the name of an array of `*T` (TS2), `x: T` and `*p` with `p: *T` at the type the instance was made
# for (TS3). A generic's base, compiled at i64 whether anything calls it so or not, says its warning when it is used (TS4), as a mix's is
# (6.8.0). TS5: what still warns.
AX=21
SV='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\ninclude "lib/fnptr.cyr"\nstruct P { a; b; }\nstruct Q { a; }\nstruct R { a; b; c; }\nvar g: P = P { 1, 2 };\nvar gq: Q = Q { 6 };\nvar gr: R = R { 1, 2, 3 };\nvar gt: Str = Str { "abcd", 4 };\nvar gh: Str = 0;\nvar gs: *Str = 0;\nfn mks(): Str { return str_from("abc"); }\nfn id<T>(x: T): T { return x; }\n'
tp5 TS1 "into a Str handle, a *Str, a parameter, a for step, a closure: through &f, wrapped, an if-expression of handles, of a *Str and an address, a generic's (12 warnings before)" "${SV}fn f(s: Str, p: *Str, c): i64 {\n    var n = 0;\n    s = callptr(&mks); n += s.len;\n    s = (fncall0(&mks)); n += s.len;\n    s = if (c) { p } else { &gt }; n += s.len;\n    var a = mks();\n    s = if (c) { a } else { s }; n += s.len;\n    s = id<Str>(mks()); n += s.len;\n    s = id(a); n += s.len;\n    p = callptr(&mks); n += p.len;\n    p = if (c) { a } else { s }; n += p.len;\n    var q: *Str = callptr(&mks); n += q.len;\n    for (var i = 0; i < 1; s = callptr(&mks)) { i += 1; }\n    var k = |x| { var t: Str = gt; t = callptr(&mks); return t.len + x; };\n    return n + s.len + fncall1(k, 0);\n}\nalloc_init();\ngh = callptr(&mks);\ngs = callptr(&mks);\nsyscall(60, f(gt, &gt, 1) + gh.len + gs.len);\n" "" 40
tpx TS1z 0 0 0 "... in the declaration zone (1 warning before)" "${SV}var z: *Str = callptr(&mks);\nsyscall(60, 0);\n"
tp5 TS2 "the name of an array of pointers into a pointer of its element's type, and a handle: a local, a global, i32, a *P pointer (8 warnings before)" "${SV}var ga: *P[2];\nvar gi: i32 = 5;\nvar gp: *P = 0;\nvar z: *P = ga;\nfn f(): i64 {\n    var pa: *P[2];\n    store64(&pa, &g);\n    store64(&ga, &g);\n    var p: *P = pa;\n    var n = p.b;\n    p = ga; n += p.b;\n    var h: P = &g;\n    h = pa; n += h.b;\n    gp = pa; n += gp.b;\n    var pi: *i32[2];\n    store64(&pi, &gi);\n    var i: *i32 = pi; n += *i;\n    i = pi; n += *i;\n    var pp: **P[2];\n    store64(&pp, &gp);\n    var d: **P = pp;\n    return n + (*d).b;\n}\nsyscall(60, f());\n" "" 20
tp5 TS3 "x: T and *p with p: *T at the type of the call: a Str handle, a struct of 16, 8 and 24 bytes and a Str that hold their bytes, var y: T (9 warnings before)" "${SV}fn a<T>(x: T): i64 { var s: Str = gt; s = x; var y: T = x; s = y; return s.len; }\nfn b<T>(p: *T): i64 { var o = P { 5, 6 }; o = *p; return o.a * 10 + o.b; }\nfn c<T>(x: T): i64 { var o = P { 5, 6 }; o = x; return o.a * 10 + o.b; }\nfn d<T>(p: *T): i64 { var o = Q { 5 }; o = *p; return o.a; }\nfn e<T>(p: *T, x: T): i64 { var o = R { 0, 0, 0 }; o = *p; var n = o.c; o = x; return n + o.c; }\nfn i<T>(p: *T): i64 { var o = Str { \"\", 0 }; o = *p; return o.len; }\nalloc_init();\nsyscall(60, a(mks()) + b(&g) + c(g) + d(&gq) + e(&gr, gr) + i(&gt));\n" "" 43
tp5 TS4 "a generic at an i64 warns, once, called by a fn or by another generic; one that nothing calls says nothing; a value without T is judged at once" "${SV}fn a<T>(x: T): i64 {\n    var s: Str = gt;\n    s = x;\n    return 1;\n}\nfn b<T>(x: T): i64 { return a(x); }\nfn c<T>(x: T): i64 {\n    var s: Str = gt;\n    s = x;\n    return 1;\n}\nfn d<T>(x: T, k): i64 {\n    var s: Str = gt;\n    s = k;\n    return 1;\n}\nfn e(): i64 { return z(3); }\nfn z<T>(x: T): i64 {\n    var s: Str = gt;\n    s = x;\n    return 1;\n}\nsyscall(60, b(3) + b(4) + e());\n" "19:10 30:10 36:10" 3
tp5 TS5 "controls: a word that is no pointer, a branch that is one, a comparison of handles, an array of another type, an address or 0 into a struct of 8 bytes; an if of handles into a Str that holds its bytes copies (6.8.9), an array of *P into a P copies, and says nothing (6.8.9)" "${SV}fn f(h: Str, u, c): i64 {\n    var s: Str = gt;\n    s = u;\n    s = if (c) { h } else { u };\n    s = if (c) { h } else { h == s };\n    var pi: *i32[2];\n    var b: *u8 = pi;\n    var ai: i64[2];\n    var i: *i64 = ai;\n    var o = Str { \"\", 0 };\n    o = if (c) { h } else { h };\n    var pa: *P[2];\n    store64(&pa, &g);\n    var v = P { 1, 2 };\n    v = pa;\n    var w = Q { 3 };\n    w = if (c) { &gq } else { 0 };\n    return 7;\n}\nsyscall(60, f(gt, 5, 1));\n" "19:10 20:32 21:37 23:20 25:21 33:34" 7

[ "$fail" -eq 0 ] || { echo "FAIL: typed-pointer-warn-sign"; exit 1; }
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: typed-pointer-warn-sign — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: typed-pointer-warn-sign — warns on typed pointers only, not on width/float-annotated locals; at every *T site (the declaration zone, a *T local / parameter of a scalar T), the literal 0 exempt (D18), a string literal into a byte pointer exempt and a refused &a[i] not warned beside (6.7.14); a string literal into any *T exempt (D59, 6.7.15), plus or minus one integer operand and under parentheses (6.7.15); a : Str call into a *Str, a call into a *T local only of T (6.7.16); a classic-for step warns as the statement does (6.7.16); a Str handle's name (6.7.16)"
