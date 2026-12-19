#!/bin/sh
# redefinition_layout_and_enum_over_var.sh — 6.6.9 bite 3. Two silent redefinitions are
# reported.
#
# (1) A second `struct X` / `union X` with a DIFFERENT layout. REGSTRUCT appended and FINDSTRUCT
#     returned the first match, so the second definition was registered and never read: sizeof
#     and every field offset came from the first, with no diagnostic. Two `#derive(accessors)`
#     structs `SP` of 5 and 3 fields built rc 0 with sizeof(SP) = 40. (6.6.11: a derived
#     redefinition with other field names, order or size is now a build error — the derive
#     layout backstop, tests/gates/diagnostics/derive_layout_backstop.sh F — so `sp_derive`
#     redefines SP with the same names at the same offsets and another field TYPE — the garjan +
#     prani DcBlocker shape, an 8-byte struct type — which still builds and warns, now at line 5.)
#     6.7.20: an 8-byte field's type counts too — f64, bool and a `*T`'s pointee (sp_f64, sp_f64r,
#     sp_bool, sp_ptr, sp_step, sp_elem, sp_pab, sp_ppab, sp_genw, un_ptr, un_bool) — while u64 / i64
#     (no recorded kind), a `*u64` / `*i64` pointee (stepped alike: sp_pu64, as the guide says) and every
#     identically spelled pointer field stay silent (sp_u64, sp_pself,
#     sp_pbelow, sp_ppbelow, sp_ppself, sp_fsame, sp_semi): the 6.6.11 note that "f64 / i64 / untyped
#     do not differ to the parser" was stale from 6.6.10 (GFFK) on
#     (issues/archived/2026-12-09-struct-redefinition-ignores-an-8-byte-fields-type.md).
# (2) An ENUM constant declared after a global of the same name whose value is ZERO or COMPUTED
#     (`var A = 0;`, `var A = f();`, `var A = "s";`). CHK_ENUM_SHADOW refuses the opposite
#     order and CHKDUPVAL compares two literals, but this pairing was silent. Every later use
#     folded to the constant, including in the variable's own module.
#
# Both are WARNINGS: the builds that carry them today keep compiling.
#
# Anti-vacuous rows: an IDENTICAL redefinition stays silent; distinct names stay silent; a zero
# constant over a zero var is not reported; the literal-vs-enum conflict keeps its existing
# CHKDUPVAL wording. 6.7.12 (the user's decision D30, 2026-10-15): a CONSTANT zero prior (`var A = 0;`,
# ev_zero) is a recorded constant now, so it takes the literal's CHKDUPVAL wording too (it took this
# gate's enum-over-var wording, which keeps the computed priors: ev_call, ev_str). The compilers are built FROM SOURCE, so reverting either fix turns this RED.
#
# The mutants (programs/dev/mutate.cyr; CHANGELOG [6.7.22]): (1) the redefinition unreported, an identical one reported, the
# f64 kind, the bool mark and the pointee left out of the comparison; (2) the enum constant over a computed global unreported.
# mutant: layout_unsaid src/frontend/parse/types/struct_def.cyr _chk_struct_redef "if (prev == 0) { return 0; }" => "return 0;" -> "x86 sp_derive: 0 line(s)"
# mutant: same_reported src/frontend/parse/types/struct_def.cyr _chk_struct_redef "if (_struct_same_layout(S, prev - 1, sid - 1) == 1) { return 0; }" => "" -> "x86 sp_same: 1 line(s)"
# mutant: f64_alike src/frontend/parse/types/struct_def.cyr _struct_same_layout "if (GFFK(S, a, i) != GFFK(S, b, i)) { return 0; }" => "" -> "x86 sp_f64: 0 line(s)"
# mutant: bool_alike src/frontend/parse/types/struct_def.cyr _struct_same_layout "if (GFBOOL(S, a, i) != GFBOOL(S, b, i)) { return 0; }" => "" -> "x86 sp_bool: 0 line(s)"
# mutant: pointee_alike src/frontend/parse/types/struct_def.cyr _struct_same_layout "if (_fld_ptr_same(S, a, b, i) == 0) { return 0; }" => "" -> "x86 sp_ptr: 0 line(s)"
# mutant: enum_unsaid src/frontend/parse/types/lookup.cyr CHK_ENUM_OVER_VAR "if (newval == 0) { return 0; }" => "return 0;" -> "x86 ev_call: 0 line(s)"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: redefinition_layout_and_enum_over_var: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL redefinition_layout_and_enum_over_var: no compiler at $CC"; exit 1; }
cd "$R" || exit 1
"$CC" < src/main.cyr > "$T/x86" 2>"$T/eb" || { echo "FAIL redefinition_layout_and_enum_over_var: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2>"$T/eb" || { echo "FAIL redefinition_layout_and_enum_over_var: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

fx() { printf '%s\n' "$2" > "$T/$1.cyr"; }
# (1) struct / union redefinition
fx sp_derive 'struct W { v; }
#derive(accessors)
struct SP { a; b; c; d; e; }
#derive(accessors)
struct SP { a: W; b; c; d; e; }
syscall(60, sizeof(SP));'
fx sp_width 'struct SP { a; b: i32; }
struct SP { a; b; }
syscall(60, sizeof(SP));'
fx sp_kind 'struct SP { a; b; }
union SP { a; b; }
syscall(60, sizeof(SP));'
fx un_field 'union U { a; b; }
union U { a; c; }
syscall(60, sizeof(U));'
fx sp_same 'struct SP { a; b: i32; }
struct SP { a; b: i32; }
syscall(60, sizeof(SP));'
fx sp_distinct 'struct SP { a; b; }
struct SQ { a; }
syscall(60, sizeof(SP));'
# 6.7.20: an 8-byte field's type (warn) and the identically spelled shapes (silent)
fx sp_f64 'struct SP { a; b; }
struct SP { a; b: f64; }
syscall(60, sizeof(SP));'
fx sp_f64r 'struct SP { a; b: f64; }
struct SP { a; b; }
syscall(60, sizeof(SP));'
fx sp_bool 'struct SP { a; b; }
struct SP { a; b: bool; }
syscall(60, sizeof(SP));'
fx sp_ptr 'struct SP { a; b; }
struct SP { a; b: *u8; }
syscall(60, sizeof(SP));'
fx sp_step 'struct SP { a; b: *u8; }
struct SP { a; b: *i64; }
syscall(60, sizeof(SP));'
fx sp_elem 'struct SP { a; b: *f64; }
struct SP { a; b: *i64; }
syscall(60, sizeof(SP));'
fx sp_pab 'struct A { x; y; }
struct B { x; y; }
struct SP { a; p: *A; }
struct SP { a; p: *B; }
syscall(60, sizeof(SP));'
fx sp_ppab 'struct A { x; y; }
struct B { x; y; }
struct SP { a; p: **A; }
struct SP { a; p: **B; }
syscall(60, sizeof(SP));'
fx sp_genw 'struct Box<T> { v: T; }
struct SP { a; p: *Box<i32>; }
struct SP { a; p: *Box<i64>; }
syscall(60, sizeof(SP));'
fx un_ptr 'union U { a; p: *u8; }
union U { a; p: *i64; }
syscall(60, sizeof(U));'
fx un_bool 'union U { a; b; }
union U { a; b: bool; }
syscall(60, sizeof(U));'
fx sp_u64 'struct SP { a; b; }
struct SP { a; b: u64; }
syscall(60, sizeof(SP));'
fx sp_pu64 'struct SP { a; b: *u64; }
struct SP { a; b: *i64; }
syscall(60, sizeof(SP));'
fx sp_pself 'struct SP { a; p: *SP; }
struct SP { a; p: *SP; }
syscall(60, sizeof(SP));'
fx sp_pbelow 'struct SP { a; p: *B; }
struct SP { a; p: *B; }
struct B { x; y; }
syscall(60, sizeof(SP));'
fx sp_ppbelow 'struct SP { a; p: **B; }
struct SP { a; p: **B; }
struct B { x; y; }
syscall(60, sizeof(SP));'
fx sp_ppself 'struct SP { a; p: **SP; }
struct SP { a; p: **SP; }
syscall(60, sizeof(SP));'
fx sp_fsame 'struct Box<T> { v: T; }
struct SP { a; b: f64; c: bool; p: *u8; q: *Box<i64>; cb: *fn(i64): i64; }
struct SP { a; b: f64; c: bool; p: *u8; q: *Box<i64>; cb: *fn(i64): i64; }
syscall(60, sizeof(SP));'
fx sp_semi 'struct SP { a; p: *u8 }
struct SP { a; p: *u8; }
syscall(60, sizeof(SP));'
# (2) enum constant over a zero / computed global
fx ev_call 'fn g() { return 9; }
var A = g();
enum Pv { A = 4130; }
syscall(60, A & 255);'
fx ev_str 'var A = "x";
enum Pv { A = 4130; }
syscall(60, A & 255);'
fx ev_zero 'var A = 0;
enum Pv { A = 4130; }
syscall(60, A & 255);'
fx ev_zero_zero 'var A = 0;
enum Pv { A = 0; }
syscall(60, A & 255);'
fx ev_enum_enum 'enum Pv { A = 3; }
enum Qv { A = 3; }
syscall(60, A & 255);'
fx ev_literal 'var A = 4098;
enum Pv { A = 4130; }
syscall(60, A & 255);'

# expect <compiler> <fixture> <needle or -> <count>
expect() {
  # Every status a red row can produce is caught (`rc=0; … || rc=$?`, `|| true`): under
  # `bash -eo pipefail` a failing compile, a zero-count grep -c or an empty diagnostic pipe would
  # otherwise end the gate with no verdict (CHANGELOG [6.7.16]; gates_verdict_under_pipefail.sh).
  rc=0; "$T/$1" < "$T/$2.cyr" > "$T/o" 2>"$T/e" || rc=$?
  if [ "$rc" -ne 0 ]; then _bad "$1 $2: rc $rc (a warning must not fail the build)"; grep '^error' "$T/e" | head -2 || true; return; fi
  n=$(grep -c "$3" "$T/e" || true)
  if [ "$n" -ne "$4" ]; then _bad "$1 $2: $n line(s) matching '$3', expected $4"; grep -v '^note' "$T/e" | head -3 | cut -c1-160 | sed 's/^/      /' || true; return; fi
  pass=$((pass + 1))
}
LAY='redefined with a different layout'
EOV='is an enum constant here and a global variable before it'
for c in x86 aarch64; do
  expect "$c" sp_derive   "struct 'SP' $LAY" 1
  expect "$c" sp_width    "struct 'SP' $LAY" 1
  expect "$c" sp_kind     "union 'SP' $LAY" 1
  expect "$c" un_field    "union 'U' $LAY" 1
  expect "$c" sp_same     "$LAY" 0
  expect "$c" sp_distinct "$LAY" 0
  for f in sp_f64 sp_f64r sp_bool sp_ptr sp_step sp_elem sp_pab sp_ppab sp_genw; do expect "$c" $f "struct 'SP' $LAY" 1; done
  expect "$c" un_ptr      "union 'U' $LAY" 1
  expect "$c" un_bool     "union 'U' $LAY" 1
  for f in sp_u64 sp_pu64 sp_pself sp_pbelow sp_ppbelow sp_ppself sp_fsame sp_semi; do expect "$c" $f "$LAY" 0; done
  expect "$c" ev_call      "duplicate symbol 'A' $EOV" 1
  expect "$c" ev_str       "duplicate symbol 'A' $EOV" 1
  expect "$c" ev_zero      "duplicate symbol 'A' redefined with conflicting value" 1   # 6.7.12 (D30): a constant zero is compared
  expect "$c" ev_zero      "$EOV" 0
  expect "$c" ev_zero_zero "duplicate symbol" 0
  expect "$c" ev_enum_enum "duplicate symbol" 0
  expect "$c" ev_literal   "redefined with conflicting value" 1
  expect "$c" ev_literal   "$EOV" 0
done
# the warning names the redefinition's line (line 5, the second `struct SP`)
"$T/x86" < "$T/sp_derive.cyr" > "$T/o" 2>"$T/e" || true
if grep -q "^warning:<source>:5:.*struct 'SP' $LAY" "$T/e"; then pass=$((pass + 1)); else _bad "sp_derive: the warning does not point at the second definition"; grep "$LAY" "$T/e" | head -1 || true; fi

if [ "$fail" -ne 0 ]; then echo "FAIL redefinition_layout_and_enum_over_var: $fail row(s) red, $pass green"; exit 1; fi
echo "PASS redefinition_layout_and_enum_over_var: $pass rows — a re-laid-out struct/union and an enum over a zero/computed global are reported on x86 and aarch64, the benign shapes stay silent"
exit 0
