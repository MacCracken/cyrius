#!/bin/sh
# tests/gates/toolchain/cyrlint_init_order_data_and_address.sh
#
# cyrlint's init-order rule warns where a read really is a silent zero, and nowhere else: a later global EMITTED AS DATA
# already holds its value, and a use of its ADDRESS does not depend on when its initializer runs.
#
# THE FILED DEFECT (docs/development/issues/2026-12-21-cyrlint-init-order-rule-warns-a-silent-zero-that-is-an-address-or-
# a-constant.md). Every later name was read as a zero: `var GX = GN; var GN = 5;` (exits 5), `var GP: *P3 = &GB;` and
# D17's `var GP: *P3 = GB;` (exit 2) each drew "silent zero at init", as did the zero that is one, `var GN = f();`.
#
# ORACLES, none of them cyrlint. Axis 1: the six filed programs, compiled and run. Axis 2: ONE program that compares each
# slot with `&Y` at run time and prints the ones that hold something else; the warned set must be that set. Axis 3: the
# COMPILER'S OWN REPORT — an x86 `kernel;` build names every initializer it did not emit as data — against cyrlint's
# verdict for the same shapes: the two must be the same set, and the set must be the one typed here (cyrlint is built
# from the compiler's folder files, so a change there moves both together; the typed set is what notices). Axis 4: names
# that are no read, redeclarations, `#if` arms, files; each program is run where the target can say.
#
# mutant: enum_arm src/frontend/parse/decl/const_fold.cyr _CF_FACTOR "if (t == 2) { if (_cf_enum == 1) { return _CF_ENUM(S); } }" => "" -> "axis 3: the shapes cyrlint calls late"
# mutant: data_unasked programs/lint/init_order.cyr _iu_covered "if (_iu_baked(e - 1) == 1) { return 1; }" => "" -> "axis 1 c"
# mutant: data_always programs/lint/init_order.cyr _iu_baked "_iu_data(load64(_iu_en + vi * 64 + 16))" => "1" -> "axis 1 d"
# mutant: no_float programs/lint/init_order.cyr _iu_data "if (_gai_ok == 1) { return 1; }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: payload_no_const programs/lint/init_order.cyr _iu_ix_enum "            _iu_ent(2, i, en);\n" => "            _iu_ent(2 + (_iu_t(i + 1) == 10) * 3, i, en);\n" -> "axis 3: cyrlint and the compiler agree"
# mutant: payload_value programs/lint/init_order.cyr _iu_ix_enum "{ eq = _iu_mate(eq) + 1; }" => "{ eq = 0; }" -> "axis 3: cyrlint and the compiler agree"
# mutant: enum_values programs/lint/init_order.cyr _iu_build "return _iu_enum_vals();" => "return 0;" -> "axis 3: cyrlint and the compiler agree"
# mutant: no_enum_fold programs/lint/init_order.cyr _iu_data "    _cf_enum = 1;" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: no_literal programs/lint/init_order.cyr _iu_data "if (at != 0) {" => "if (at == 0 - 1) {" -> "axis 3: cyrlint and the compiler agree"
# mutant: no_array programs/lint/init_order.cyr _iu_data "if (IS_ARR_FIELD(_iut_ft) == 1) { return 1; }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: wide_plain programs/lint/init_order.cyr _iu_data "if (_iut_ft == 0 - 16) { plain = 0; }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: struct_plain programs/lint/init_order.cyr _iu_data "sid = _iut_ft; plain = 0;" => "sid = _iut_ft;" -> "axis 3: cyrlint and the compiler agree"
# mutant: nan_data programs/lint/init_order.cyr _iu_binop "{ return _iu_nov(); }   # a NaN" => "{ }" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_kind programs/lint/init_order.cyr _iu_cst "k = _iu_ann_kind(j + 1); " => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_unread programs/lint/init_order.cyr _iu_cst "if (k < 0) { k = load64(&o); }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_true programs/lint/init_order.cyr _iu_operand "    _iu_fk = 3;\n    if (t == 169)" => "    _iu_fk = 0;\n    if (t == 169)" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_compare programs/lint/init_order.cyr _iu_binop "    _iu_fk = 3;\n" => "    _iu_fk = 0;\n" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_if programs/lint/init_order.cyr _iu_ifx "if (_iu_fk != 3) { rk = _iu_fk; }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_if_bool programs/lint/init_order.cyr _iu_ifx "if (_iu_fk != 3) { rk = _iu_fk; }" => "rk = 0;" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_call programs/lint/init_order.cyr _iu_ret_kind "return _iu_ann_kind(m + 2);" => "return 0;" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_call_bare programs/lint/init_order.cyr _iu_ret_kind "if (_iu_home(f) == 0) { break; }" => "break;" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_builtin programs/lint/init_order.cyr _iu_ret_kind "    if (_iu_nf(nm, 24) == 221) { return 1; }\n" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_not programs/lint/init_order.cyr _iu_unary_ev "return v == 0;" => "return 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: const_inverted programs/lint/init_order.cyr _iu_unary_ev "return v ^ (0 - 1);" => "return v;" -> "axis 3: cyrlint and the compiler agree"
# mutant: skipped_operand programs/lint/init_order.cyr _iu_nov "if (_iu_skip == 0) { _iu_ferr = 1; }" => "_iu_ferr = 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: guess_denormal programs/lint/init_order.cyr _iu_guess "return f64_div(f64_from(12345679), f64_from(10000019));" => "return 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: guess_one programs/lint/init_order.cyr - "var _IU_GUESS = 0x7FFFFFFF;" => "var _IU_GUESS = 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: float_compare programs/lint/init_order.cyr _iu_fcmp "return f64_eq(a, b);" => "return 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: pointer_two_lists programs/lint/init_order.cyr _iu_type_ptr "if (_iu_gtodd(u + 1, e) == 1) { _iut_half = 1; e = e - 1; }" => "_iut_half = 1; e = e - 1;" -> "axis 3: cyrlint and the compiler agree"
# mutant: generic_unbound programs/lint/init_order.cyr _iu_env "store64(r + 8, _iut_ft);" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: macro_call programs/lint/init_order.cyr _iu_id "if (mt != 0) { x = _iu_expand(buf, e, n, mt, off); }" => "" -> "axis 3: cyrlint and the compiler agree"
# mutant: macro_in_order programs/lint/init_order.cyr _iu_build "    _iu_defs = 1;   # an included file cannot define one (the compiler refuses it by name)\n    if (_iu_mdn > 0) { _iu_main(buf, total); }" => "    _iu_mdn = 0;" -> "axis 4 macro below"
# mutant: macro_any_name programs/lint/init_order.cyr _iu_define "    if (load8(buf + p) < 65 || load8(buf + p) > 90) { return 0; }\n" => "    if (_is_id_start(load8(buf + p)) == 0) { return 0; }\n" -> "axis 4 macro name"
# mutant: macro_any_arm programs/lint/init_order.cyr _iu_macro "if (_iu_in(load64(r + 8), _iu_arm) == 1) { return load64(r); }" => "return load64(r);" -> "axis 4 macro in two arms"
# mutant: macro_ambiguous programs/lint/init_order.cyr _iu_macro "n > 1 || " => "" -> "axis 4 macro in either arm"
# mutant: macro_literal programs/lint/init_order.cyr _iu_expand "var j = _lx_skip(txt, i, ml);" => "var j = i;" -> "axis 3: cyrlint and the compiler agree"
# mutant: macro_number programs/lint/init_order.cyr _iu_expand "elif (_is_id_cont(load8(src)) == 1) {" => "elif (_is_id_start(load8(src)) == 1) {" -> "axis 3: cyrlint and the compiler agree"
# mutant: macro_kept programs/lint/init_order.cyr _iu_expand "if (_iu_xb == 0) {\n" => "if (1 == 1) {\n" -> "axis 6 macro calls"
# mutant: macro_or_fn programs/lint/init_order.cyr _iu_macro "n > 1 || (_iu_nf(nm, 56) & 4) != 0" => "n > 1" -> "axis 4 macro or fn"
# mutant: amp_value programs/lint/init_order.cyr _iu_addr "return _iu_amp(r - 1);" => "return 0;" -> "axis 2: the warned names"
# mutant: amp_read programs/lint/init_order.cyr _iu_amp "if (_iu_unary(p - 1) == 1) { return 0; }" => "" -> "axis 2: the warned names"
# mutant: load_read programs/lint/init_order.cyr _iu_amp "return _iu_ord(p) != 0;" => "return 1;" -> "axis 2: the warned names"
# mutant: decl_slot programs/lint/init_order.cyr _iu_slot "return _iu_takes(_iu_pslot(), want);" => "return 0;" -> "axis 2: the warned names"
# mutant: field_chain programs/lint/init_order.cyr _iu_addr "s = _iu_fsid(s, TOKVAL(0, e + 1));" => "s = 0;" -> "axis 2: the warned names"
# mutant: paren_wrap programs/lint/init_order.cyr _iu_addr "a = a - 1;" => "s = 0;" -> "axis 2: the warned names"
# mutant: lit_named programs/lint/init_order.cyr _iu_slot_lit "return _iu_takes(_iu_fa(s - 1, i, 24), want);" => "return 0;" -> "axis 2: the warned names"
# mutant: lit_positional programs/lint/init_order.cyr _iu_slot_lit "return _iu_takes(ps, want);" => "return 0;" -> "axis 2: the warned names"
# mutant: lit_nested programs/lint/init_order.cyr _iu_leaf "if (ft > 1 && _iu_whole(ft) == 0) { r = _iu_leaf(ft, o, a); }" => "if (ft < 0 - 99) { r = 0; }" -> "axis 2: the warned names"
# mutant: lit_whole programs/lint/init_order.cyr _iu_leaf "_iu_whole(ft) == 0" => "1 == 1" -> "axis 2: the warned names"
# mutant: arg_slot programs/lint/init_order.cyr _iu_slot "return _iu_slot_arg(h, o, lab, _iu_ord(a), want);" => "return 0;" -> "axis 2: the warned names"
# mutant: arg_any programs/lint/init_order.cyr _iu_every "if (r == 0) { return 0; }" => "" -> "axis 2 calls: the warned names"
# mutant: arg_self programs/lint/init_order.cyr _iu_slot_arg "if (_iu_every(nm, s, h, lab, k + 1, want) == 0)" => "if (_iu_every(nm, s, h, lab, k, want) == 0)" -> "axis 2: the warned names"
# mutant: call_full programs/lint/init_order.cyr _iu_every_full "if (s != 0 && m != 0) {" => "if (s != 0 && m == 0) {" -> "axis 2 calls: the warned names"
# mutant: call_first_split programs/lint/init_order.cyr _iu_every_full "if (_iu_every(m, s, h, lab, k, want) == 0) { return 0; }" => "return _iu_every(m, s, h, lab, k, want);" -> "axis 2 calls: the warned names"
# mutant: call_whose programs/lint/init_order.cyr _iu_of "return t == s;" => "return 1;" -> "axis 2 calls: the warned names"
# mutant: call_trait_default programs/lint/init_order.cyr _iu_of "if ((_iu_nf(n, 56) & 16) != 0) { return 1; }" => "" -> "axis 2 calls: the warned names"
# mutant: call_trait_name programs/lint/init_order.cyr _iu_of "return memeq(_iu_np + _iu_nf(s, 0) + d, _iu_np + _iu_nf(t, 0), _iu_nf(t, 8));" => "return 0;" -> "axis 2 calls: the warned names"
# mutant: call_mod programs/lint/init_order.cyr _iu_of "return (_iu_nf(s, 56) & 8) != 0;" => "return 0;" -> "axis 2 calls: the warned names"
# mutant: call_bare programs/lint/init_order.cyr _iu_every "else { mine = s == 0; }" => "else { mine = 1; }" -> "axis 2 calls: the warned names"
# mutant: call_by_hand programs/lint/init_order.cyr _iu_slot_arg "if (s != 0) { n = _iu_join(s, nm); }" => "" -> "axis 2 calls: the warned names"
# mutant: call_receiver_type programs/lint/init_order.cyr _iu_slot_arg "var s = _iu_recv(h);" => "var s = 0;" -> "axis 2 calls: the warned names"
# mutant: call_receiver_field programs/lint/init_order.cyr _iu_recv "s = _iu_fsid(s, TOKVAL(0, b + 1));" => "" -> "axis 2 calls: the warned names"
# mutant: call_receiver programs/lint/init_order.cyr _iu_addr "return _iu_slot_arg(e + 1, o, 0, 0 - 1, _iu_sf(s, 0));" => "return 0;" -> "axis 2 calls: the warned names"
# mutant: call_through_pointer programs/lint/init_order.cyr _iu_icall "return memeq(p, \"fncall\", 6);" => "return 0;" -> "axis 2 calls: the warned names"
# mutant: call_callptr programs/lint/init_order.cyr _iu_icall "if (_iu_nis(nm, \"callptr\") == 1) { return 1; }" => "" -> "axis 2 calls: the warned names"
# mutant: call_ctor programs/lint/init_order.cyr _iu_ix_enum "if (un == 1 && _iu_t(i + 1) == 10) {" => "if (un == 2) {" -> "axis 2 calls: the warned names"
# mutant: slot_type programs/lint/init_order.cyr _iu_takes "if (ps == want || ps < 0) { return 1; }" => "return 1;" -> "axis 2b"
# mutant: not_inline programs/lint/init_order.cyr _iu_inline "    if (sid == 0) { return 0; }\n    _iu_dep = _iu_dep + 1;" => "    if (sid != 0) { return sid; }\n    _iu_dep = _iu_dep + 1;" -> "axis 2: the warned names"
# mutant: copy_inline programs/lint/init_order.cyr _iu_inline "if (_iu_t(_iu_ve) != 5) { return 0; }" => "return 0;" -> "axis 2: the warned names"
# mutant: str_slot programs/lint/init_order.cyr _iu_pslot "if (_iut_ft == 1) { return _iu_sf(1, 0); }" => "" -> "axis 2 Str"
# mutant: member programs/lint/init_order.cyr _iu_noref "if (p == 41) { return _iu_t(r - 2) != 41; }" => "" -> "axis 4 member"
# mutant: label programs/lint/init_order.cyr _iu_noref "if (n == 49 && _iu_up(r) != 0) {" => "if (n == 0 - 1) {" -> "axis 4 label"
# mutant: closure programs/lint/init_order.cyr _iu_silent " || _iu_closure(x) == 1" => "" -> "axis 4 closure"
# mutant: earlier programs/lint/init_order.cyr _iu_covered "if (nt < x || nt >= _iu_mn) { return 1; }" => "" -> "axis 4 redeclared"
# mutant: arm_blind programs/lint/init_order.cyr _iu_covered "if (_iu_in(_iu_arm_of(nt), c) == 1 || _iu_in(_iu_arm_of(nt), d) == 1) {" => "if (1 == 1) {" -> "axis 4 arm"
# mutant: arms_apart programs/lint/init_order.cyr _iu_silent "if (_iu_apart(_iu_arm_of(r), _iu_arm_of(y)) == 1) { return 1; }" => "" -> "axis 4 arms apart"
# mutant: include_unread programs/lint/init_order.cyr _iu_read "    if (n >= 0) { return n; }" => "    n = 0 - 1;" -> "axis 4 include"
# mutant: include_beside programs/lint/init_order.cyr _iu_read "    n = file_read_whole_into(&_iu_rb, full, _MAX_FILE);" => "    n = 0 - 1;" -> "axis 4 beside"
# mutant: deep_nest programs/lint/init_order.cyr _iu_safe "if (d + run > 500) { return 0; }" => "" -> "axis 6 parens"
# mutant: per_file programs/cyrlint.cyr lint_globals_init_order "    _iu_ready = 0;" => "" -> "axis 4 two files"
# mutant: capped programs/cyrlint.cyr _gio_name "    _gio_tab = _iu_fit(" => "    if (_gio_n >= 256) { return 0; }\n    _gio_tab = _iu_fit(" -> "axis 5b past 256"
# mutant: buckets_kept programs/cyrlint.cyr lint_globals_init_order "        store64(_gio_hb + load64(_gio_tab + _gio_n * 40 + 32) * 16, 0);\n" => "" -> "axis 4 two files"
# mutant: chain_lost programs/cyrlint.cyr _gio_name "    else { store64(_gio_tab + (load64(b + 8) - 1) * 40 + 24, _gio_n); }\n" => "" -> "axis 5b first later"
# mutant: unbounded programs/lint/init_order.cyr _iu_silent "    if (_iu_work > 50000000) { return 0; }\n" => "" -> "axis 6 one name"
# mutant: names_unread programs/cyrlint.cyr _gio_line_decls "_gio_more_names(buf, id_end, total, lineno, pass, decl)" => "decl" -> "axis 4 destructure"
# mutant: own_is_later programs/cyrlint.cyr _gio_more_names "        last = q;\n" => "" -> "axis 4 its own names"
# mutant: same_line programs/cyrlint.cyr _gio_more_names "        lineno = lineno + _count_nl(buf, p, q);\n" => "" -> "axis 4 destructure"
# CHANGELOG [6.8.1]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$(pwd)/$CC" ;; esac
cd "$ROOT" || exit 2
G=cyrlint_init_order_data_and_address
[ -x "$CC" ] || { echo "FAIL: $G — no compiler at $CC"; exit 1; }
command -v timeout > /dev/null 2>&1 || { echo "FAIL: $G — needs timeout(1)"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
checks=0
check() {   # $1 label, $2 expected, $3 got
    checks=$((checks + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}

# The cyrlint under test is built here, from this tree.
if ! "$CC" < programs/cyrlint.cyr > "$T/cyrlint" 2> "$T/build.err" || [ "$(wc -c < "$T/cyrlint")" -lt 20000 ]; then
    echo "FAIL: $G — programs/cyrlint.cyr does not build"; sed -n '1,5p' "$T/build.err"; exit 1
fi
chmod +x "$T/cyrlint"

# The init-order warnings of the files given, "line:name:declared-at|..." in $W; a crash, a timeout or a missing summary
# is the verdict itself.
lint() {
    rc=0
    timeout 20 "$T/cyrlint" "$@" > "$T/lo" 2> "$T/le" || rc=$?
    if [ "$rc" != 0 ] || ! tail -1 "$T/lo" | grep -q '^[0-9]* warnings'; then W="HARD:rc=$rc"; return 0; fi
    W=$(sed -n 's/^  warn line \([0-9]*\): global var init refs .\([A-Za-z_0-9]*\). declared at line \([0-9]*\).*/\1:\2:\3/p' \
        "$T/le" | paste -sd'|' -)
}
# Compile $1 and run it: its exit code in $RC, its output in $T/run.out; a refused program is "refused".
run() {
    RC=refused
    if "$CC" < "$1" > "$T/prog" 2> "$T/cc.err"; then
        chmod +x "$T/prog"
        RC=0
        timeout 10 "$T/prog" > "$T/run.out" 2>&1 || RC=$?
    else sed -n '1,3p' "$T/cc.err" | sed 's/^/      /'; fi
}
# One program on stdin: $1 its row, $2 the exit code, $3 the warnings.
row() {
    cat > "$T/p.cyr"
    run "$T/p.cyr"
    check "$1: the program exits $2" "$2" "$RC"
    lint "$T/p.cyr"
    check "$1: cyrlint says [$3]" "$3" "$W"
}

echo "axis 1 — the filed programs, verbatim"
row "axis 1 a (&GB)" 2 "" <<'EOF'
struct P3 { x; y; z; }
var GP: *P3 = &GB;
var GB: P3 = P3 { 1, 2, 3 };
syscall(60, GP.y);
EOF
row "axis 1 b (GB in a *P3 slot)" 2 "" <<'EOF'
struct P3 { x; y; z; }
var GP: *P3 = GB;
var GB: P3 = P3 { 1, 2, 3 };
syscall(60, GP.y);
EOF
row "axis 1 c (a constant)" 5 "" <<'EOF'
var GX = GN;
var GN = 5;
syscall(60, GX);
EOF
row "axis 1 d (runs at init)" 0 "2:GN:3" <<'EOF'
fn f(): i64 { return 5; }
var GX = GN;
var GN = f();
syscall(60, GX);
EOF
row "axis 1 e (a constant, in an expression)" 6 "" <<'EOF'
var GX = GN + 1;
var GN = 5;
syscall(60, GX);
EOF
row "axis 1 g (typed, mixed)" 0 "2:GN:3" <<'EOF'
fn f(): i64 { return 5; }
var GX = GN;
var GN: i64 = 5 + f();
syscall(60, GX);
EOF
row "axis 1 pub (6.6.5's case)" 1 "2:B:3" <<'EOF'
fn g(): i64 { return 2; }
pub var A = 1 + B;
var B = g();
syscall(60, A);
EOF

echo "axis 2 — every slot that takes an address, and the value uses beside them"
# Every later global's initializer runs at startup, so only an address use is safe. The program prints the names whose
# slot does not hold the address: those read a zero, and those lines must be the warned ones.
cat > "$T/slots.cyr" <<'EOF'
struct P3 { x; y; z; }
struct P1 { v; }
struct W { p: *P3; n; }
struct W2 { n; p: *P3; }
struct V { k; w: W2; }
struct O { s: P3; k; }
struct OP { o: O; k; }
struct SV { s: P3; n; }
struct SP { s: P3; p: *P3; }
struct AP { a: i64[2]; p: *P3; }
struct Box<T> { p: *T; n; }
fn f(): i64 { return 9; }
fn idp(p: *P3): i64 { return p; }
fn idg<T>(p: *T): i64 { return p; }
fn id2(n: i64, p: *P3): i64 { return p; }
fn idu(p): i64 { return p; }
fn idv(p: P3): i64 { return p.y; }
fn say(name, len, held, addr): i64 {
    if (held != addr) { syscall(1, 1, name, len); syscall(1, 1, "\n", 1); }
    return 0;
}
var EB: P3 = P3 { 1, 2, 3 };
impl P3 {
    fn mp(self, o: *P3): i64 { return o; }
    fn my(self): i64 { return self.y; }
}
var a01 = &GB;
var a02: *P3 = &GB;
var a03: *P3 = GB;
var a04: *P3 = ((GB));
var a05: *P3 = GO.s;
var a06: *P3 = (GO.s);
var a07: *P3 = (GO).s;
var a08: *P3 = GQ.o.s;
var a09: *P1 = GS;
var a10: *O = GO;
var a11 = W { GB, 1 };
var a12 = W { n: 2, p: (GO.s) };
var a13 = W { p: GB, n: 2 };
var a14 = W { &GB, 1 };
var a15 = V { 1, 2, GB };
var a16 = Box<P3> { GB, 1 };
var a17 = idp(GB);
var a18 = idp((GO.s));
var a19 = idg(GB);
var a20 = id2(1, GB);
var a21 = id2(p: GB, n: 1);
var a22 = EB.mp(GB);
var a23 = &GB + 8;
var a24: **P3 = &GP;
var a25: *P3 = GC;
var a26: *P3 = GD;
var a27 = idu(&GB);
var a28 = AP { 1, 2, GB };
var a29 = SP { EB, GB };
var v01 = GB;
var v02 = GB.y;
var v03 = GO.s;
var v04 = GP;
var v05 = SV { GB, 5 };
var v06 = idv(GB);
var v07 = idu(GB);
var v08 = load64(&GB + 8);
var v09 = *(&GN);
var v10 = *&GN;
var v11 = GB.my();
var v12: *P1 = GR;
var v13 = 3 & GN;
var v14 = SP { GB, &EB };
var GB: P3 = P3 { f(), 8, 7 };
var GO: O = O { f(), 8, 7, 6 };
var GQ = OP { f(), 1, 2, 3, 4 };
var GS: P1 = P1 { f() };
var GN = f();
var GP: *P3 = &GB;
var GC: P3 = EB;
var GD: P3 = *(&EB);
var GR: P1 = f();
say("a01", 3, a01, &GB);
say("a02", 3, a02, &GB);
say("a03", 3, a03, &GB);
say("a04", 3, a04, &GB);
say("a05", 3, a05, &GO);
say("a06", 3, a06, &GO);
say("a07", 3, a07, &GO);
say("a08", 3, a08, &GQ);
say("a09", 3, a09, &GS);
say("a10", 3, a10, &GO);
say("a11", 3, a11.p, &GB);
say("a12", 3, a12.p, &GO);
say("a13", 3, a13.p, &GB);
say("a14", 3, a14.p, &GB);
say("a15", 3, a15.w.p, &GB);
say("a16", 3, a16.p, &GB);
say("a17", 3, a17, &GB);
say("a18", 3, a18, &GO);
say("a19", 3, a19, &GB);
say("a20", 3, a20, &GB);
say("a21", 3, a21, &GB);
say("a22", 3, a22, &GB);
say("a23", 3, a23, &GB + 8);
say("a24", 3, a24, &GP);
say("a25", 3, a25, &GC);
say("a26", 3, a26, &GD);
say("a27", 3, a27, &GB);
say("a28", 3, a28.p, &GB);
say("a29", 3, a29.p, &GB);
say("v01", 3, v01, 9);
say("v02", 3, v02, 8);
say("v03", 3, v03, &GO);
say("v04", 3, v04, &GB);
say("v05", 3, v05.s.y, 8);
say("v06", 3, v06, 8);
say("v07", 3, v07, &GB);
say("v08", 3, v08, 8);
say("v09", 3, v09, 9);
say("v10", 3, v10, 9);
say("v11", 3, v11, 8);
say("v12", 3, v12, &GR);
say("v13", 3, v13, 1);
say("v14", 3, v14.s.y, 8);
syscall(60, 0);
EOF
# slots LABEL FILE NAMES: the names FILE prints at run time, and those of its warned lines, are both NAMES.
slots() {
    run "$2"
    check "$1: the program runs" 0 "$RC"
    check "$1: the slots that did not get the address, at run time" "$3" "$(paste -sd' ' "$T/run.out")"
    lint "$2"
    # each warned line's declared name
    warned=$(printf '%s\n' "$W" | tr '|' '\n' | while IFS=: read -r l _; do
        [ -z "$l" ] || case "$l" in *[!0-9]*) echo "$W" ;; *) sed -n "${l}s/^var \([a-z0-9]*\).*/\1/p" "$2" ;; esac
    done | paste -sd' ' -)
    check "$1: the warned names are exactly those" "$3" "$warned"
}
slots "axis 2" "$T/slots.cyr" "v01 v02 v03 v04 v05 v06 v07 v08 v09 v10 v11 v12 v13 v14"
# Which fn a call names: `S_m` is a method of S's, a trait's for S (`S_T_m` too), a trait's default body, one written by
# hand, or a fn below `mod S;`; `x.m(..)` is the one of x's struct; `callptr(&f, ..)` and `fncallN(&f, ..)` pass on to
# f; `A(..)` makes a `: union` enum's variant. The receiver is an argument too.
cat > "$T/calls.cyr" <<'EOF'
include "lib/fnptr.cyr"
struct P3 { x; y; z; }
struct Q_a { x; y; z; }
struct O { s: P3; k; }
struct Bx<T> { v: T; n; }
enum E: union { AP(*P3); AV(P3); AN(i64); }
fn f(): i64 { return 9; }
fn id2(n, p: *P3): i64 { return p; }
fn idv(p: P3): i64 { return p.y; }
trait T { fn sh(self, o: *P3): i64 { return o; } fn sv(self, o: P3): i64 { return o.y; } }
trait T2 { fn sh2(self, o: *P3): i64; fn sv2(self, o: P3): i64; }
impl T for P3 { }
impl T2 for P3 { fn sh2(self, o: *P3): i64 { return o; } fn sv2(self, o: P3): i64 { return o.y; } }
impl P3 {
    fn mp(self, o: *P3): i64 { return o; }
    fn mv(self, o: P3): i64 { return o.y; }
    fn mt<U>(self, o: *U): i64 { return o; }
    fn both(self, o: *P3): i64 { return o; }
    fn a_m(self, o: *P3): i64 { return o; }
}
impl Q_a {
    fn m_p(self, o: *P3): i64 { return o; }
    fn mp(self, o: P3): i64 { return o.y; }
    fn both(self, o: P3): i64 { return o.y; }
}
impl Bx { fn mb(self, o: *P3): i64 { return o; } }
fn P3_hp(p: *P3, o: *P3): i64 { return o; }
fn P3_hv(p: P3, o: P3): i64 { return o.y; }
fn P3_hr(p: *P3): i64 { return p; }
fn mv(o: *P3): i64 { return o; }
fn a_m_p(Q): i64 { return Q; }   # `Q_a_m_p` is no `Q`'s
fn pkq(): *Q_a { return &EQ; }
mod net;
pub fn blob(o: *P3): i64 { return o; }
pub fn blobv(o: P3): i64 { return o.y; }
mod app;
fn held(e: E): i64 { match e { AP(p) => { return p; } AV(p) => { return p.y; } AN(n) => { return n; } } return 0; }
fn say(name, len, h, addr): i64 {
    if (h != addr) { syscall(1, 1, name, len); syscall(1, 1, "\n", 1); }
    return 0;
}
var EB: P3 = P3 { 1, 2, 3 };
var EQ: Q_a = Q_a { 1, 2, 3 };
var EO: O = O { 1, 2, 3, 4 };
var EX: Bx<i64> = Bx<i64> { 1, 2 };
var EP: *P3 = &EB;
var a01 = P3_mp(EB, GB);
var a02 = P3_mp(o: GB, self: EB);
var a03 = P3_sh2(EB, GB);
var a04 = P3_T2_sh2(EB, GB);
var a05 = P3_sh(EB, GB);
var a06 = P3_T_sh(EB, GB);
var a07 = P3_mt<P3>(EB, GB);
var a08 = Q_a_m_p(EQ, GB);
var a09 = P3_hp(&EB, GO.s);
var a10 = net_blob(GB);
var a11 = EB.both(GB);
var a12 = EO.s.both(GB);
var a13 = (EO.s).both(GB);
var a14 = EP.both(GB);
var a15 = EB.hp(GB);
var a16 = EB.sh(GB);
var a17 = GB.hr();
var a18 = GO.s.hr();
var a19 = callptr(&P3_mp, &EB, GB);
var a20 = fncall2((&id2), 1, GB);
var a21 = mv(GB);
var a22 = P3_a_m(EB, GB);
var a23 = Bx_mb(EX, GB);
var a24 = AP(GB);
var v01 = P3_mv(EB, GB);
var v02 = P3_sv2(EB, GB);
var v03 = P3_T2_sv2(EB, GB);
var v04 = P3_sv(EB, GB);
var v05 = P3_T_sv(EB, GB);
var v06 = Q_a_mp(EQ, GB);
var v07 = P3_hv(EB, GB);
var v08 = net_blobv(GB);
var v09 = EQ.both(GB);
var v10 = EB.hv(GB);
var v11 = GB.hv(EB);
var v12 = callptr(&P3_mv, &EB, GB);
var v13 = fncall1(&idv, GB);
var v14: E = AV(GB);
var v15 = pkq().both(GB);
var GB: P3 = P3 { f(), 8, 7 };
var GO: O = O { f(), 8, 7, 6 };
say("a01", 3, a01, &GB);
say("a02", 3, a02, &GB);
say("a03", 3, a03, &GB);
say("a04", 3, a04, &GB);
say("a05", 3, a05, &GB);
say("a06", 3, a06, &GB);
say("a07", 3, a07, &GB);
say("a08", 3, a08, &GB);
say("a09", 3, a09, &GO);
say("a10", 3, a10, &GB);
say("a11", 3, a11, &GB);
say("a12", 3, a12, &GB);
say("a13", 3, a13, &GB);
say("a14", 3, a14, &GB);
say("a15", 3, a15, &GB);
say("a16", 3, a16, &GB);
say("a17", 3, a17, &GB);
say("a18", 3, a18, &GO);
say("a19", 3, a19, &GB);
say("a20", 3, a20, &GB);
say("a21", 3, a21, &GB);
say("a22", 3, a22, &GB);
say("a23", 3, a23, &GB);
say("a24", 3, held(a24), &GB);
say("v01", 3, v01, &GB);
say("v02", 3, v02, &GB);
say("v03", 3, v03, &GB);
say("v04", 3, v04, &GB);
say("v05", 3, v05, &GB);
say("v06", 3, v06, &GB);
say("v07", 3, v07, &GB);
say("v08", 3, v08, &GB);
say("v09", 3, v09, &GB);
say("v10", 3, v10, &GB);
say("v11", 3, v11, &GB);
say("v12", 3, v12, &GB);
say("v13", 3, v13, &GB);
say("v14", 3, held(v14), &GB);
say("v15", 3, v15, &GB);
syscall(60, 0);
EOF
slots "axis 2 calls" "$T/calls.cyr" "v01 v02 v03 v04 v05 v06 v07 v08 v09 v10 v11 v12 v13 v14 v15"
row "axis 2 Str (a handle's slot takes the address of an inline Str)" 7 "6:LS:7" <<'EOF'
include "lib/str.cyr"
fn len_of(s: Str): i64 { return s.len; }
var A: Str = LS;
var B: *Str = LS;
fn raw(s): i64 { return s; }
var C = raw(LS);
var LS: Str = Str { "abc" + "", 3 };
syscall(60, A.len + (B == &LS) + len_of(A) + C);
EOF
# A slot of another type is refused by the compiler; the rule still does not call it an address.
printf 'struct P { x; y; }\nstruct Q { x; y; }\nfn f(): i64 { return 1; }\nvar A: *Q = G;\nvar G: P = P { f(), 2 };\n' > "$T/other.cyr"
lint "$T/other.cyr"
check "axis 2b: a pointer to another struct takes no address of this one" "4:G:5" "$W"

echo "axis 3 — emitted as data: the compiler's own report of the same shapes"
cat > "$T/shapes" <<'EOF'
var d01 = 5;
var d02 = 0;
var d03 = -5;
var d04 = 0x1F & 7 | 1 << 4;
var d05 = CI;
var d06 = E.EB;
var d07 = EB + 1;
var d08 = CSQ * 2;
var d09 = 1.5;
var d10 = -1.5;
var d11 = (1.5 + 2.5) / 0.0;
var d12 = 1.5 * CF;
var d13: f64 = 1.5 * E.EB;
var d14: f32 = 2.5;
var d15: f64 = CF32;
var d16: bool = true;
var d17 = CB;
var d18 = 'x' + 1;
var d19 = if (EB == 5) { 1 } elif (1) { 3 } else { 2 };
var d20: i8 = 0 - 3;
var d21: u128 = 5;
var d22: *P3 = 0;
var d23 = 16 >>> 2;
var d24: P1 = 5;
var d25 = P3 { 1, CI, EB };
var d26 = P3 { z: 3, x: 1, y: CI };
var d27: P3 = (P3 { 1, 2, 3 });
var d28 = NN { 1, 2, 3, 4 };
var d29 = PF { 1.5, 2.5, 3 };
var d30 = BX<P1> { 4, 5 };
var d31 = (1, 2);
var d32: (i64, f64) = (CI, 1.5);
var d33: i64[3] = { 1, 2, 3 };
var d34[4];
var d35: i64[3];
var d36 = AF { 1, 2, 3 };
var d37 = ZF { 5 };
var d38 = SQ(3) + 1;
var d39 = LATE_C + 1;
var d40 = PLAIN;
var d41 = 1 +
  2;
var d42: Vec<i64> = E.EB;
var d43 = B2<i64, P1> { 1, 2 };
var d44 = 7 / (CZ + 1);
var d45 = BX<P3> { 1, 2, 3, 4 };
var d46: f64 = CF32 * 2.0;
var d47 = CF / CFN * CZ;
var d48 = CFR * 2.0;
var d49 = CIF * 2.0;
var d50 = 8 / CNZ;
var d51 = CT + CTT;
var d52 = AT { 1, 2, 3 };
var d53 = 8 / (CSQ - 1);
var d54 = SOME;
var d55 = M.SOME + 1;
var d56 = 1.5 * M.NEXT;
var d57 = KC;
var d58 = K.KB;
var d59 = UB;
var d60 = P3 { U.UB, SOME, KA };
var d61 = 8 / UD;
var d62: *BX<BX<P1>> = 0;
var d63: Vec<BX<BX<P1>>> = 5;
var r01 = f(1);
var r02 = "abc";
var r03 = &d01;
var r04 = d01;
var r05 = 1 < 2;
var r06 = !0;
var r07 = ~0;
var r08 = sizeof(P3);
var r09 = 1 / CZ;
var r10 = 0.0 / 0.0;
var r11 = 1 + 1.5;
var r12 = CF - CF / 0.0 + CF / 0.0;
var r13 = 5 +% 3;
var r14 = CS;
var r15 = csq(4);
var r16: P1 = EB;
var r17: u128 = EB;
var r18 = P3 { 1, f(2), 3 };
var r19 = PF { CF, 2.5, 3 };
var r20 = P3 { 1.5, 2, 3 };
var r21 = NN { d25, 4 };
var r22 = (1, f(2));
var r23 = d25;
var r24 = UU { 1, 2 };
var r25 = BX<f64> { CF, 5 };
var r26 = SQ(f(3));
var r27 = 1 && 1;
var r28 = CI + CF;
var r29 = BU { 1 < 2, 1 };
var r30 = CFN * CSQ / CFZ - CFN / CFZ;
var r31 = CF + CT;
var r32 = 1.5 / CTT;
var r33 = 1.5 + (CB);
var r34 = CF * CIB;
var r35 = CF / CBF;
var r36 = CF - CNZ;
var r37 = P3 { CIF, 1, 3 };
var r38 = 8 / CIF;
var r39 = 8 / CNOT;
var r40 = 8 / CIZ;
var r41 = 8 / CSC;
var r42 = 8 / CEQ;
var r43 = SOME(3);
var r44 = 8 / UE;
var r45 = 8 / M.LATE0;
var d64 = HX(f(1));
var r46 = 8 / CQ(5);
EOF
cat > "$T/pre" <<'EOF'
#define SQ(x) ((x) * (x))
#define HX(xa) (0xa)
#define CQ(a) ('a' - 97)
struct P3 { x; y; z; }
struct P1 { v; }
struct E0 { }
struct NN { a: P3; k; }
struct PF { a: f64; b: f32; c; }
struct BX<T> { v: T; k; }
struct B2<A, B> { a: A; b: B; }
struct AF { a: i32[2]; k; }
struct ZF { e: E0; k; }
struct AT { a: i32[3 & ~1]; k; }
struct BU { b: bool; k; }
union UU { a; b; }
enum E { EA; EB = 5; }
enum M { SOME(v); PLAIN; EIGHT(v, w) = 8; NEXT; LATE0 = CVIA; }
enum K: stack { KA(v); KB(); KC(v) = 9; }
enum U: union { UA(i64) = 3; UB(P3) = 5; UC(); UD(); UE(i64) = 0; }
const CVIA = CZERO;
const CZERO = 0;
const CI = 5;
const CZ = CI - 5;
const CF = 1.5;
const CF32: f32 = 2.5;
const CFZ = CF - 1.5;
const CFN = cfn(2.0);
const CB = CI > 2;
const CS = "xx";
const CSQ = csq(3);
const CFR = f64_from(3);
const CBF = cbf(3);
const CT = true;
const CTT = (CT);
const CNOT = !CI;
const CNZ = !CZ;
const CIZ = ~(0 - 1);
const CIF = if (CI > 1) { 1.5 } else { 2.5 };
const CIB = if (CI > 9) { true } elif (CI > 1) { false } else { CT };
const CSC = 0 && 1 / CZ;
const CEQ = CF == 2.5;
const fn cbf(x): bool { return x > 1; }
impl P1 { fn cbf(self): i64 { return 0; } }
const fn csq(x) { return x * x; }
const fn cfn(x: f64): f64 { return x; }
fn f(a) { return a; }
fn alloc(n) { return 0; }
EOF
NAMES=$(sed -n 's/^var \([a-z0-9]*\).*/\1/p' "$T/shapes")
LATE=$(printf '%s\n' "$NAMES" | grep '^r' | paste -sd' ' -)
check "axis 3: the table holds its shapes (floor)" yes "$([ "$(printf '%s\n' "$NAMES" | wc -l)" -ge 108 ] && echo yes || echo no)"
{ grep '^#define' "$T/pre"; for v in $NAMES; do echo "var rd_$v = $v;"; done; grep -v '^#define' "$T/pre"; cat "$T/shapes"
  echo 'const LATE_C = 4;'; } > "$T/shapes.cyr"
lint "$T/shapes.cyr"
judged=$(printf '%s\n' "$W" | tr '|' '\n' | cut -d: -f2 | paste -sd' ' -)
check "axis 3: the shapes cyrlint calls late are the ones that run at startup" "$LATE" "$judged"
{ echo 'kernel;'; cat "$T/pre" "$T/shapes"; echo 'const LATE_C = 4;'; echo 'syscall(60, 0);'; } > "$T/kernel.cyr"
if [ "$(uname -m)" = x86_64 ]; then
    "$CC" < "$T/kernel.cyr" > "$T/kernel.bin" 2> "$T/kernel.err"; krc=$?
    check "axis 3: the kernel build compiles (its report is printed only then)" 0 "$krc"
    [ "$krc" = 0 ] || grep -m3 'error' "$T/kernel.err" | sed 's/^/      /'
    said=$(sed -n "s/.*in a kernel build the initializer of '\([a-z0-9]*\)' runs after.*/\1/p" "$T/kernel.err" | paste -sd' ' -)
    check "axis 3: cyrlint and the compiler agree on every shape" "$said" "$judged"
else
    echo "  NOT RUN (named): axis 3's comparison with the kernel build's report — only an x86_64 compiler makes one"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

echo "axis 4 — names that are no read, redeclarations, #if arms, files"
row "axis 4 payload tag (a payload variant's bare name is a constant)" 5 "" <<'EOF'
var rd = yy;
enum E: union { A(i64) = 0; B(i64) = 5; }
var yy = B;
syscall(60, rd);
EOF
row "axis 4 macro below (every definition is read before a call expands)" 7 "" <<'EOF'
var rd = yy;
var yy = ADD(3, 4);
#define ADD(a, b) ((a) + (b))
syscall(60, rd);
EOF
row "axis 4 macro name (one that begins with no capital never expands: a fn's call)" 0 "4:yy:5|6:zz:7" <<'EOF'
#define add(a, b) ((a) + (b))
fn add(a, b) { return a + b; }
fn _K(x) { return x; }
var rd = yy;
var yy = add(3, 4);
var rz = zz;
var zz = _K(3);
#define _K(x) (x)
syscall(60, rd + rz);
EOF
row "axis 4 macro in two arms (a call expands as the arm it is in defines it)" 3 "6:za:7" <<'EOF'
fn f(x): i64 { return x; }
#ifndef CYRIUS_NO_SUCH_FLAG
var rd = yy;
var yy = K(3);
#define K(x) (x)
var ra = za;
var za = K(f(4));
#else
#define K(x) f(x)
var rd = yy;
var yy = 1;
var ra = 0;
#endif
syscall(60, rd + ra);
EOF
row "axis 4 macro in either arm (which one is compiled is not known here)" 0 "7:yy:8" <<'EOF'
fn f(x): i64 { return x; }
#ifdef CYRIUS_NO_SUCH_FLAG
#define K(x) (x)
#else
#define K(x) f(x)
#endif
var rd = yy;
var yy = K(3);
syscall(60, rd);
EOF
row "axis 4 macro or fn (a definition under an #if, a fn of the name beside it)" 0 "6:yy:7" <<'EOF'
fn f(x): i64 { return x; }
#ifdef CYRIUS_NO_SUCH_FLAG
#define K(x) (x)
#endif
fn K(x) { return f(x) + 1; }
var rd = yy;
var yy = K(3);
syscall(60, rd);
EOF
row "axis 4 label and field label" 24 "" <<'EOF'
struct S { n; k; }
fn g(x: i64, y: i64): i64 { return x * 10 + y; }
fn f(): i64 { return 7; }
var a = g(y: 1, x: 2);
var b = S { n: 2, k: 3 };
var x = f();
var n = f();
syscall(60, a + b.k);
EOF
row "axis 4 member (a field, a tuple's, offsetof's)" 13 "" <<'EOF'
struct S { n; k; }
fn f(): i64 { return 7; }
var s = S { 2, 3 };
var a = s.n + offsetof(S, k);
var b = t.1;
var t = (2, 3);
var n = f();
var k = f();
syscall(60, a + b);
EOF
row "axis 4 closure (its body runs when it is called)" 8 "3:c:4" <<'EOF'
fn f(): i64 { return 7; }
var b = |a| c + a;
var d = callptr(b, 1) + c;
var c = f();
syscall(60, callptr(b, d));
EOF
row "axis 4 redeclared (an earlier value, a later constant)" 12 "" <<'EOF'
fn f(): i64 { return 7; }
var a = f();
var b = a;
var a = f();
var d = c;
var c = f();
var c = 5;
syscall(60, b + d);
EOF
row "axis 4 destructure (each of its names is set there)" 22 "3:s:9|4:q:8|5:p:7" <<'EOF'
fn f(): i64 { return 5; }
fn three(x) { return (f(), x, 7); }
var a = 10 + s;
var b = q;
var c = p + 5;
var d = 0;
var p,   # the first, here
    q,
    s = three(d);
var e = s + q;
syscall(60, a + b + c + e);
EOF
row "axis 4 its own names (no later declaration)" 56 "3:r:4" <<'EOF'
fn f(): i64 { return 5; }
fn two(x, y) { return (f() + x, 6 + y); }
var p, q = two(q, r);
var r = f();
syscall(60, p * 10 + q);
EOF
row "axis 4 other arm (never compiled with the reader)" 6 "" <<'EOF'
fn f(): i64 { return 7; }
#ifdef CYRIUS_NO_SUCH_FLAG
var a = f();
#else
var b = a + 1;
#endif
var a = 5;
syscall(60, b);
EOF
row "axis 4 arms apart (the reader and the declaration are never compiled together)" 8 "" <<'EOF'
fn f(): i64 { return 7; }
#ifdef CYRIUS_NO_SUCH_FLAG
var b = a + 1;
#else
var a = f();
var b = 1;
#endif
syscall(60, a + b);
EOF
row "axis 4 arm (a constant that is compiled only sometimes covers only its own arm)" 1 "5:a:6" <<'EOF'
fn f(): i64 { return 7; }
#ifdef CYRIUS_NO_SUCH_FLAG
var a = 3;
#endif
var b = a + 1;
var a = f();
syscall(60, b);
EOF
row "axis 4 nested arms" 1 "6:a:12" <<'EOF'
fn f(): i64 { return 7; }
#ifndef CYRIUS_NO_SUCH_FLAG
#ifdef CYRIUS_NO_SUCH_FLAG
var a = 3;
#elif CYRIUS_NO_SUCH_FLAG == 0
var b = a + 1;
#endif
#endif
#ifdef CYRIUS_NO_SUCH_FLAG
var a = 5;
#else
var a = f();
#endif
syscall(60, b);
EOF
mkdir -p "$T/inc/sub"
printf 'const INC_K = 6;\nenum IncE { INC_A = 3; }\nstruct IncS { x; y; }\ninclude "inc/sub/deep.cyr"\n' > "$T/inc/names.cyr"
printf 'const INC_D = INC_LOOP;\nconst INC_LOOP = 2;\ninclude "inc/names.cyr"\n' > "$T/inc/sub/deep.cyr"
cat > "$T/inc_main.cyr" <<'EOF'
include "inc/names.cyr"
fn f(): i64 { return 7; }
var a = b + c + d;
var p: *IncS = q;
var z = u;
var b = INC_K;
var c = INC_A + 1;
var d = INC_D;
var q = IncS { f(), 2 };
var u = INC_K + f();
syscall(60, a + (p == &q) + z);
EOF
( cd "$T" && "$CC" < inc_main.cyr > prog 2> cc.err && chmod +x prog ) || sed -n '1,3p' "$T/cc.err"
RC=0; "$T/prog" || RC=$?
check "axis 4 include: the program exits 13" 13 "$RC"
( cd "$T" && ./cyrlint inc_main.cyr > lo 2> le ); rc=$?
check "axis 4 include: a constant, an enum and a struct of an included file (its own include, a cycle)" "0 5:u:10" \
    "$rc $(sed -n 's/^  warn line \([0-9]*\): global var init refs .\([a-z]*\). declared at line \([0-9]*\).*/\1:\2:\3/p' "$T/le" | paste -sd'|' -)"
lint "$T/inc_main.cyr"
check "axis 4 beside: the same, linted from another directory (the include found beside the file)" "5:u:10" "$W"
printf 'var a = b;\nvar b = NO_SUCH_NAME;\n' > "$T/unknown.cyr"
lint "$T/unknown.cyr"
check "axis 4 unknown: a value no file declares is reported" "1:b:2" "$W"
printf 'fn f(): i64 { return 7; }\nvar a = b;\nvar b = f();\n' > "$T/two1.cyr"
printf 'var a = b;\nconst K = 3;\nvar b = K;\nvar c = d;\nfn f(): i64 { return 7; }\nvar d = f();\n' > "$T/two2.cyr"
lint "$T/two1.cyr" "$T/two2.cyr" "$T/two1.cyr"
check "axis 4 two files: one run judges each on its own names" "2:b:3|4:d:6|2:b:3" "$W"

echo "axis 5 — this tree's own sources: only the reads that are zeros"
lint tests/tcyr/crossos/struct_field_ptr_slot.tcyr
check "axis 5: the filed test file (drew two)" "" "$W"
find lib src cbt programs tests/tcyr -type f \( -name '*.cyr' -o -name '*.tcyr' \) | LC_ALL=C sort > "$T/files"
check "axis 5: files swept (floor)" yes "$([ "$(wc -l < "$T/files")" -ge 1000 ] && echo yes || echo no)"
srx=0
timeout 120 xargs "$T/cyrlint" < "$T/files" > "$T/so" 2> "$T/se" || srx=$?
check "axis 5: every file was linted" "0 $(wc -l < "$T/files" | tr -d ' ')" "$srx $(grep -c '^=== cyrlint: ' "$T/so")"
# forward_read_constant_global's frc_computed and struct_receive_paren_call's ZBX are set by a call, and tested as zeros.
check "axis 5: the warnings" "ZBX frc_computed" \
    "$(sed -n "s/.*global var init refs '\([A-Za-z_0-9]*\)'.*/\1/p" "$T/se" | LC_ALL=C sort | paste -sd' ' -)"

echo "axis 5b — every global of the file, however many (the table held 256 and the rule was silent past them)"
{ echo 'fn f(): i64 { return 5; }'; awk 'BEGIN { for (i = 0; i < 3000; i++) printf "var g%d = %d;\n", i, i }'
  echo 'var A = B + g2999;'; echo 'var B = f();'; echo 'syscall(60, A - 2999);'; } > "$T/many.cyr"
run "$T/many.cyr"
check "axis 5b past 256: the program exits 0 (B read as 0)" 0 "$RC"
lint "$T/many.cyr"
check "axis 5b past 256: the read after 3,000 globals" "3002:B:3003" "$W"
printf 'fn f(): i64 { return 5; }\nvar b = f();\nvar a = c;\n#ifdef CYRIUS_NO_SUCH_FLAG\nvar c = f();\n#else\nvar c = f() + 1;\n#endif\n' > "$T/first.cyr"
lint "$T/first.cyr"
check "axis 5b first later: the first later declaration is the one named" "3:c:5" "$W"
printf 'fn f(): i64 { return 5; }\n#ifdef CYRIUS_NO_SUCH_FLAG\nvar a = c;\n#else\nvar c = f();\n#endif\nvar c = f() + 1;\n' > "$T/first.cyr"
lint "$T/first.cyr"
check "axis 5b first later: one the reader never meets is passed over for the next" "3:c:7" "$W"

echo "axis 6 — input that does not compile neither crashes nor hangs it"
rep() { awk -v s="$1" -v n="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", s }'; }
{ echo 'var a = b;'; printf 'var b = '; rep '(' 300000; printf 1; rep ')' 300000; echo ';'; } > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 parens: 300,000 deep" "1:b:2" "$W"
{ echo 'var a = b;'; printf 'var b = '; rep '- ' 300000; echo '1;'; } > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 minus: 300,000 in a row" "1:b:2" "$W"
{ echo 'struct S0 { a; }'; awk 'BEGIN { for (i = 1; i < 60; i++) printf "struct S%d { a: S%d; b: S%d; }\n", i, i - 1, i - 1 }'
  echo 'struct R { r: R; }'; echo 'var a = b;'; echo 'var b = S59 { 1, 2 };'; echo 'var c = d;'; echo 'var d = R { 1 };'; } > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 structs: 2^59 leaves, one inside itself" "62:b:63|64:d:65" "$W"
{ printf 'var a = b'; rep ' + b' 20000; echo ';'; rep 'var b = f();
' 200; } > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 refs: 20,001 references" 20001 "$(printf '%s\n' "$W" | tr '|' '\n' | grep -c ':b:2$')"
awk 'BEGIN { for (i = 0; i < 20000; i++) print "var b = b + b;" }' > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 one name: declared and read 20,000 times" "1:b:2" "${W%%|*}"
{ echo 'fn f(): i64 { return 5; }'; echo '#define SQ(x) ((x) * (x))'; echo 'var a = b + c;'; echo 'var b = SQ(3);'
  awk 'BEGIN { for (i = 0; i < 8000; i++) printf "var m%d = SQ(%d);\n", i, i }'; echo 'var c = f();'; } > "$T/h.cyr"
mrc=0; ( ulimit -v 200000 && timeout 20 "$T/cyrlint" "$T/h.cyr" > "$T/lo" 2> "$T/le" ) || mrc=$?
check "axis 6 macro calls: 8,000 in 200 MB (each kept 64 KiB)" "0 1" "$mrc $(grep -c "global var init refs 'c'" "$T/le")"
{ echo '#ifdef X'; rep 'var a = b;
' 20000; echo '#else'; rep 'var b = f();
' 20000; echo '#endif'; } > "$T/h.cyr"
lint "$T/h.cyr"; check "axis 6 two arms: 20,000 reads, 20,000 declarations" finished "$(case "$W" in HARD*) echo "$W" ;; *) echo finished ;; esac)"
for s in 'var b' 'var b =' 'var b: ' 'var b: B<' 'var b = "abc' "var b = 'a" 'var b = P {' 'var b = (1, ' '#define M(
var b = M(1' 'enum E { A = ' 'struct S { a: *' 'fn b(x: ' 'include "' '#if X
#else
#else'; do
    printf 'var a = b;\n%s' "$s" > "$T/h.cyr"
    lint "$T/h.cyr"
    case "$W" in HARD*) check "axis 6 cut short at [$s]" "no crash" "$W" ;; *) checks=$((checks + 1)) ;; esac
done

echo
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails of $checks checks"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $checks checks"
