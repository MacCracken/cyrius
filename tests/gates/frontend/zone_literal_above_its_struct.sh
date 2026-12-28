#!/bin/sh
# Gate: a declaration in the declaration zone may stand above the struct it names, in its literal (6.8.2) or in its
# annotation (6.8.4, row 6 of issues/archived/2026-12-24-six-shapes-wait-for-a-language-answer.md; the user's D8, 2026-12-25), and
# gives what it gives below it.
#
# THE DEFECT. `var GL = Foo { 1, 2, 3 };` above `struct Foo { a: i64; b: i64; c: i64; }` ended the compiler with SIGSEGV
# and no message: pass 1 registers a global where it stands and knew only the structs above it, so GL was an 8-byte word
# and the whole literal was written into it. 6.8.2 took the literal's struct later, and refused the annotation:
# `var GL: Foo = Foo { 1, 2, 3 };`, `var p: *Foo = 0;` and `var a: Foo[2];` there were "type 'Foo' is declared after its
# use". Now a declaration that names a struct declared below it keeps its slot and its place in the start-up order, and is
# read at the end of pass 1 (`_zw_*`, src/frontend/parse/decl/gvar.cyr). What names such a global waits with it.
#
# Each program is run with the struct below on every target this box can run, compiled for the two Macs, and compiled and
# run once more on x86_64 with the struct first: the exit status and every error and warning are the same. A program with
# a literal, an exit status and no diagnostic is run again with the literal's type as its annotation (its id and an `a`).
# ROWS
#   R  the program that was met, as it was met, and with a use of each kind of GL
#   S  the struct's size and fields: one word to 80 bytes, narrow, float, bool, nested, an array, a tuple, none; the named
#      form, parentheses, a union
#   N  the globals beside it keep their values, the literal computed at startup or not
#   G  a generic struct: a scalar and a struct argument, each of the two declared below, nested, bounded
#   U  uses: by value, returned by value, a method's self, an operator, a dyn, a pointer, copies in both zones, a store
#   A  the annotation: the filed program; a pointer, its step, `**`; an array, its size, the globals beside it; a handle; a
#      list's and a fn type's; an inline enum
#   O  the start-up order, and the program's last declaration
#   M  what reads a waiting global waits: a copy of its field, a list of names, a chain of them
#   B  a name that is a built-in type where it stands is that type, whatever the program declares below
#   D  two declarations of one name: the last literal wins, another type is refused once, at the later one
#   T  an untyped copy of a float field, declared again: what compiled through 6.8.3 does. Above the struct the copy is a
#      word for the declarations below it, below the struct a float: the statuses are written here, not the struct-first ones
#   E  a bad literal, annotation or struct says what it says with the struct first, and nothing more
#   K  what stays: a literal in a fn, a const, a size, a by-value field, a struct after the first statement
#   F  the struct in a file included below, a private file, a file with a mod
#   I  in a kernel build the program sees the literal: it is in the image; on cx an array with no list is not
# The values on real hardware: tests/tcyr/crossos/global_literal_above_struct.tcyr.
#
# mutant: never_waits src/frontend/parse/fn/def.cyr _tl_var1 "if (_zw_hold(S) == 0) { PARSE_GVAR_REG(S); }" => "PARSE_GVAR_REG(S);" -> "R2 "
# mutant: never_read src/frontend/parse/decl/handle.cyr _gz_sweep "_zw_read(S);" => "" -> "R2 "
# mutant: literal_not_asked src/frontend/parse/decl/gvar.cyr _zw_late "if (nm < 0) { nm = _sll_wait(S, _zw_rhs(S, sti)); }" => "" -> "R2 "
# mutant: annotation_not_asked src/frontend/parse/decl/gvar.cyr _zw_late "nm = _zw_ann(S, sti + 2);" => "" -> "A2 "
# mutant: first_name_alone src/frontend/parse/decl/gvar.cyr _zw_ann "while (i < e) {" => "e = k + 2; while (i < e) {" -> "A20 "
# mutant: size_is_type src/frontend/parse/decl/gvar.cyr _zw_ann "if (t == 28 && d == 0) { return 0 - 1; }" => "" -> "K3 "
# mutant: head_alone_waits src/frontend/parse/decl/gvar.cyr _sll_wait "while (ti < o) {" => "o = ti + 1; while (ti < o) {" -> "G5 "
# mutant: wrap_not_read src/frontend/parse/decl/gvar.cyr _sll_wait "ti = ti + k;" => "return 0 - 1;" -> "S12 "
# mutant: reader_reads_now src/frontend/parse/decl/gvar.cyr _zw_waits "if (_nm_get(S, _zw_nm, TOKVAL(S, k)) != 0) { return 1; }" => "" -> "M1 "
# mutant: out_of_order src/frontend/parse/decl/gvar.cyr _zw_read1 "S64(S + 0x19A000, vec_get(_zw_v, i + 2));" => "" -> "O1 "
# mutant: below_in_sight src/frontend/parse/decl/gvar.cyr _zw_read "_fv_hide_hi = nv;" => "" -> "M5 "
# mutant: hidden_answers src/frontend/parse/types/lookup.cyr _findvar_raw "if (hid < 0 && _zw_on == 0) { hid = vi; }" => "if (hid < 0) { hid = vi; }" -> "M5 "
# mutant: word_not_retired src/frontend/parse/decl/gvar.cyr _gv_fold "if (_zw_on == 1) { SVDEAD(S, vi, 1); SVCNT(S, vi + 1); }" => "" -> "M4 "
# mutant: constant_stored_again src/frontend/parse/decl/gvar.cyr _gv_ent_none "if (load64(_gv_ent_base + gi * 8) == 0) { return 1; }" => "" -> "O2 "
# mutant: last_read_is_last src/frontend/parse/decl/gvar.cyr _gv_slvar_at "if (sti < _gv_lv_ti) { return 0; }" => "" -> "O4 "
# mutant: compared_out_of_order src/frontend/parse/decl/gvar.cyr _gvc_add "while (r > _gvc_rec && load64(r - 24) > L64(S + 0x19A000)) {" => "while (0 == 1) {" -> "D17 "
# mutant: constant_unknown src/frontend/parse/decl/gvar.cyr _zw_hold "if (_cf_ok == 1) {" => "if (0 == 1) {" -> "D18 "
# mutant: builtin_lost src/frontend/parse/decl/gvar.cyr _zw_read1 "_zw_bi_hide(S, sti);" => "" -> "B3 "
# mutant: builtin_has_literal src/frontend/parse/decl/gvar.cyr _zw_head "_zw_bi_hide(S, 0 - 1);" => "" -> "B5 "
# mutant: uses_reported src/frontend/parse/decl/gvar.cyr _zw_refd "_ann_refd_mark(S, TOKVAL(S, sti + 1));" => "" -> "K5 "
# mutant: refused_is_read src/frontend/parse/decl/gvar.cyr _zw_read1 "if (_zw_refd(S, sti) == 0) { PARSE_GVAR_REG(S); }" => "PARSE_GVAR_REG(S);" -> "K9 "
# mutant: silent_for_none src/frontend/parse/decl/gvar.cyr _zw_refd "if (_dl_refd_at(S, nm) == 0) { return 0; }" => "" -> "K10 "
# mutant: latch_kept src/frontend/parse/decl/gvar.cyr _zw_read1 "_panic = 0;" => "" -> "E11 "
# mutant: public_lost src/frontend/parse/decl/gvar.cyr _zw_read1 "_pub_pending = vec_get(_zw_v, i + 3);" => "" -> "F4 "
# mutant: public_leaks src/frontend/parse/decl/gvar.cyr _zw_hold "_pub_pending = 0;" => "" -> "F5 "
# mutant: deprecated_lost src/frontend/parse/decl/gvar.cyr _zw_read1 "_pre_dep_pending = vec_get(_zw_v, i + 4);" => "" -> "E12 "
# mutant: float_at_once src/frontend/parse/decl/gvar.cyr _gv_float_copy "if (_zw_nt == 1) { return 0; }" => "" -> "T1 "
# mutant: word_below_the_struct src/frontend/parse/decl/gvar.cyr _zw_untyped "if (_sll_wait(S, _zw_rhs(S, g)) < 0) { return 0; }" => "" -> "T7 "
# mutant: word_of_a_typed_one src/frontend/parse/decl/gvar.cyr _zw_untyped "if (TOKTYP(S, g + 2) == 49) { return 0; }" => "" -> "T10 "
# mutant: another_modules_source src/frontend/parse/decl/gvar.cyr _zw_slot "if (_nm_get(S, _zw_nm, TOKVAL(S, k)) == 0) { _nm_put(S, _zw_nm, TOKVAL(S, k), 1); }" => "_nm_put(S, _zw_nm, TOKVAL(S, k), sti + 2);" -> "T14 "
# mutant: word_for_the_next src/frontend/parse/decl/gvar.cyr _zw_read1 "_zw_nt = vec_get(_zw_v, i + 6);" => "if (vec_get(_zw_v, i + 6) == 1) { _zw_nt = 1; }" -> "T9 "
# mutant: blob_for_none src/frontend/parse/decl/static_init.cyr _gai_cx_blobs "if ((_gv_sup(graw) & 1) == 0 && _gv_ent_none(gi) == 0) {" => "if ((_gv_sup(graw) & 1) == 0) {" -> "I3 "
set -u
G=zone_literal_above_its_struct
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "${T:?}"' EXIT
mkdir -p "$T/cc" "$T/w"
cd "$T/w" || exit 1

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
done

# leg <id> <what> <exit status, or no: refused> <driver> <program>: the diagnostics are the lines of `want`.
leg() {
    leg=$(drv "$4" label)
    rc=0
    timeout 60 "$T/cc/$4.emit" < "$5" > "p.$leg" 2> err || rc=$?
    DRV_IMAGE=0   # 0 with a row that is to run: its target has not got an emitter the program needs yet
    if [ "$3" != no ]; then drv_wrote "$4" "$rc" "p.$leg" err "$1 ($leg): $2" || DRV_IMAGE=1; fi
    grep -aE '^(error|warning):' err > got || true
    if ! cmp -s got want; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-160 got | head -4 | tr '\n' '|')"; return 0; fi
    if [ "$3" = no ]; then
        if [ "$rc" = 0 ] || [ "$rc" -gt 128 ] || [ -s "p.$leg" ]; then bad "$1 ($leg): $2: rc $rc, not refused"; else ok "$1 ($leg): $2: refused"; fi
        return 0
    fi
    [ "$DRV_IMAGE" = 1 ] || return 0
    if [ "$rc" != 0 ] || [ ! -s "p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; return 0; fi
    if ! drv_runs "$4"; then ok "$1 ($leg): $2: compiled"; return 0; fi
    x=0
    DRV_TIMEOUT=60 drv_run "$4" "$T/cc" "$T/w/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
    rm -f "p.$leg.exe"
}
# says <lines>: `want`, ^ between, `-` none.
says() {
    : > want
    if [ "$1" != - ]; then printf '%s\n' "$1" | tr '^' '\n' > want; fi
}
# late <id> <what> <exit status, or no> <lines wanted> <source>: one program, as written, on every leg.
late() {
    says "$4"
    printf '%b' "$5" > p.cyr
    for d in $LEGS; do leg "$1" "$2" "$3" "$d" p.cyr; done
    [ "$ANN" = 1 ] && [ "$4" = - ] || return 0
    sed -E 's/var ([A-Z][A-Z0-9]*) = (\(*)([A-Z][A-Za-z0-9]*(<[^{]*>)?) \{/var \1: \3 = \2\3 {/g' p.cyr > a.cyr
    cmp -s p.cyr a.cyr && return 0
    ANNS=$((ANNS + 1))
    for d in $LEGS; do leg "${1}a" "$2, annotated" "$3" "$d" a.cyr; done
}
# both <id> <what> <exit status, or no> <lines wanted> <above> <the structs, on one line> <rest>: line 1 is empty and the
# structs stand below <above>; then, on x86_64, the structs are line 1 and leave an empty line: every line keeps its number.
both() {
    late "$1" "$2" "$3" "$4" "\n$5$6\n$7"
    printf '%b' "$6\n$5\n$7" > f.cyr
    leg "$1" "$2, the struct first" "$3" main f.cyr
}

F3='struct Foo { a: i64; b: i64; c: i64; }'
F2='struct Foo { a: i64; b: i64; }'
L3='var GL = Foo { 1, 2, 3 };\n'
W='fn w(): i64 { return 4; }\n'
Q="error:<source>"
ANN=1    # 1: a literal's program is run with its annotation too
ANNS=0

echo "R. the program that was met"
late R1 "as it was met" 0 - 'var GL = Foo { 1, 2, 3 };\nstruct Foo { a: i64; b: i64; c: i64; }\nfn g(x: Foo): i64 { return x.b; }\nsyscall(60, 0);\n'
both R2 "GL passed by value, and read" 24 - "$L3" "$F3" 'fn g(x: Foo): i64 { return x.b * 10 + x.c; }\nsyscall(60, g(GL) + GL.a);\n'

echo "S. the struct's size and fields"
both S1 "one word" 7 - 'var GL = Foo { 7 };\n' 'struct Foo { a: i64; }' 'syscall(60, GL.a);\n'
both S2 "two words" 71 - 'var GL = Foo { 1, 7 };\n' "$F2" 'syscall(60, GL.b * 10 + GL.a);\n'
both S3 "80 bytes" 208 - 'var GL = Foo { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 };\nvar NX = 100;\n' 'struct Foo { a; b; c; d; e; f; g; h; i; j; }' 'fn g(x: Foo): i64 { return x.j * 10 + x.i; }\nsyscall(60, g(GL) + NX - GL.a);\n'
both S4 "two bytes" 71 - 'var GL = Foo { 1, 7 };\n' 'struct Foo { a: u8; b: u8; }' 'syscall(60, GL.b * 10 + GL.a);\n'
both S5 "narrow and f32 fields" 96 - 'var GL = Foo { 1, 0 - 2, 1.5, 9 };\n' 'struct Foo { a: u8; b: i32; c: f32; d: u16; }' 'syscall(60, GL.a + GL.d * 10 - GL.b + f64_to(f32_to(GL.c) * 2.0));\n'
both S6 "f64 fields" 10 - 'var GL = Foo { 1.5, 2.5, 0.0 - 1.0 };\n' 'struct Foo { x: f64; y: f64; z: f64; }' 'syscall(60, f64_to(GL.x + GL.y * 4.0 + GL.z));\n'
both S7 "a bool field" 6 - 'var GL = Foo { true, 6 };\n' 'struct Foo { a: bool; b: i64; }' 'if (GL.a) { syscall(60, GL.b); }\nsyscall(60, 0);\n'
both S8 "a nested struct, both below" 34 - 'var GL = Foo { 1, 2, 3, 4 };\n' 'struct In { p: i64; q: i64; } struct Foo { a: i64; n: In; z: i64; }' 'syscall(60, GL.n.q * 10 + GL.z);\n'
both S9 "a whole struct as an element" 63 - 'var IN = In { 5, 6 };\nvar GL = Foo { IN, 3 };\n' 'struct In { p: i64; q: i64; } struct Foo { n: In; z: i64; }' 'syscall(60, GL.n.q * 10 + GL.z);\n'
both S10 "an array field" 45 - 'var GL = Foo { 1, 2, 3, 4, 5 };\n' 'struct Foo { a: u8; w: i32[3]; b: i64; }' 'syscall(60, GL.w[2] * 10 + GL.b);\n'
both S11 "the named form" 123 - 'var GL = Foo { c: 3, a: 1, b: 2 };\n' "$F3" 'syscall(60, GL.a * 100 + GL.b * 10 + GL.c);\n'
both S12 "in parentheses" 123 - 'var GL = ((Foo { 1, 2, 3 }));\n' "$F3" 'syscall(60, GL.a * 100 + GL.b * 10 + GL.c);\n'
both S13 "a tuple field" 53 - 'var GL = Foo { 4, 5, 3 };\n' 'struct Foo { t: (i64, i64); z: i64; }' 'syscall(60, GL.t.1 * 10 + GL.z);\n'
both S14 "no field" 3 - 'var GL = Foo { };\n' 'struct Foo { }' 'syscall(60, 3);\n'
both S15 "a union" no "$Q:2:20: missing struct field in initializer" 'var GL = Foo { 300 };\n' 'union Foo { a: i64; b: u8; }' 'syscall(60, GL.b);\n'
both S16 "every element of a union" 1 - 'var GL = Foo { 300, 1 };\n' 'union Foo { a: i64; b: u8; }' 'syscall(60, GL.b);\n'
both S17 "a link to its own struct" 23 - 'var GL = Foo { 1, 2, 0 };\nvar GM = Foo { 3, 4, &GL };\n' 'struct Foo { a: i64; b: i64; p: *Foo; }' 'syscall(60, GM.p.b * 10 + GM.a);\n'

echo "N. the globals beside it"
both N1 "all computed at startup" 64 - "${W}var GL = Foo { w(), w() + 1, 3 };\nvar N1 = w();\nvar N2 = 12;\n" "$F3" 'syscall(60, GL.a * 10 + GL.b + N1 + N2 + GL.c);\n'
both N2 "zero words above and below it" 7 - "${W}var Z1 = 0;\nvar GL = Foo { w(), w(), w() };\nvar Z2 = 0;\nvar Z3 = 0;\n" "$F3" 'syscall(60, Z1 + Z2 + Z3 + 7);\n'
both N3 "two literals of two structs" 43 - 'var G1 = B3 { 1, 2, 3 };\nvar G2 = A2 { 4, 5 };\nvar G3 = B3 { 6, 7, 8 };\n' 'struct A2 { a: i64; b: i64; } struct B3 { a: i64; b: i64; c: i64; }' 'syscall(60, G1.c * 10 + G2.b + G3.c);\n'
both N4 "an array beside it" 33 - "${L3}var AR: i64[4] = { 1, 2, 3, 4 };\n" "$F3" 'syscall(60, AR[2] * 10 + GL.c);\n'
both N5 "a destructure beside it" 123 - "fn two(): (i64, i64) { return (1, 2); }\n${L3}var p, q = two();\n" "$F3" 'syscall(60, p * 100 + q * 10 + GL.c);\n'
both N6 "never read" 4 - "${L3}var GM = Foo { 1, 2, 3 };\n" "$F3" 'syscall(60, 4);\n'

echo "G. a generic struct"
BX='struct Box<T> { v: T; n: i64; }'
PT='struct Pt { x: i64; y: i64; }'
SH='trait Sh { fn ar(self): i64; }'
both G1 "a scalar argument" 64 - 'var GL = Box<i32> { 5, 2 };\n' "$BX" 'syscall(60, GL.v * 10 + GL.n + sizeof(Box<i32>));\n'
both G2 "no argument" 52 - 'var GL = Box { 5, 2 };\n' "$BX" 'syscall(60, GL.v * 10 + GL.n);\n'
both G3 "a struct argument, the generic declared first" 65 - 'var GL = Box<Pt> { 5, 6, 2 };\nvar Z = 3;\n' "$BX $PT" 'syscall(60, GL.v.y * 10 + GL.n + Z);\n'
both G4 "a struct argument, declared before the generic" 62 - 'var GL = Box<Pt> { 5, 6, 2 };\n' "$PT $BX" 'fn g<T>(b: Box<T>): i64 { return b.n; }\nsyscall(60, GL.v.y * 10 + g(GL));\n'
both G5 "the argument alone below" 62 - "$BX\nvar GL = Box<Pt> { 5, 6, 2 };\n" "$PT" 'syscall(60, GL.v.y * 10 + GL.n);\n'
both G6 "a generic in a generic" 69 - 'var GL = Box<Box<Pt>> { 5, 6, 2, 9 };\n' "$PT $BX" 'syscall(60, GL.v.v.y * 10 + GL.n);\n'
both G7 "a bound that holds" 52 - 'var GL = Box<Pt> { 5, 6, 2 };\n' "$SH $PT impl Sh for Pt { fn ar(self): i64 { return self.x; } } struct Box<T: Sh> { v: T; n: i64; }" 'syscall(60, GL.v.ar() * 10 + GL.n);\n'
both G8 "a bound that does not" no "$Q:2:18: generic 'Box': its type argument does not implement trait 'Sh'^$Q:2:26: expected '}', got number 2" 'var GL = Box<Pt> { 5, 6, 2 };\n' "$SH $PT struct Box<T: Sh> { v: T; n: i64; }" 'syscall(60, GL.n);\n'
both G9 "an argument no file declares" no "$Q:2:14: unknown type 'Zork' as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)" 'var GL = Box<Zork> { 5, 6 };\n' "$BX" 'fn f(): i64 { return GL.n; }\nsyscall(60, GL.v + f());\n'

echo "U. what is done with it"
both U1 "returned by value from a fn above the struct" 2 - "${L3}fn mk(): Foo { return GL; }\n" "$F3" 'fn m(): i64 { var t = mk(); return t.b; }\nsyscall(60, m());\n'
both U2 "a method's self" 121 - 'var GL = Foo { 1, 2, 1 };\n' "$F3 impl Foo { fn sm(self): i64 { return self.a + self.b * 10 + self.c * 100; } }" 'syscall(60, GL.sm());\n'
both U3 "an operator's operands" 42 - "$L3" "$F3" 'fn Foo_add(a: Foo, b: Foo): Foo { var r = Foo { a.a + b.a, a.b + b.b, 0 }; return r; }\nfn m(): i64 { var t = GL + GL; return t.a + t.b * 10; }\nsyscall(60, m());\n'
both U4 "a dyn on it" 2 - "$L3" "$SH $F3 impl Sh for Foo { fn ar(self): i64 { return self.b; } }" 'var DD: dyn Sh = &GL;\nsyscall(60, DD.ar());\n'
both U5 "a pointer to it" 23 - "$L3" "$F3" 'var P: *Foo = &GL;\nsyscall(60, P.b * 10 + P.c);\n'
both U6 "a copy in the zone, below the struct" 82 - "$L3" "$F3" 'var H: Foo = GL;\nH.b = 8;\nsyscall(60, H.b * 10 + GL.b);\n'
both U7 "a small one copied" 114 - 'var G1 = Foo { 1, 7 };\nvar G2 = Foo { 3, 4 };\n' 'struct Foo { a: u8; b: u8; }' 'var G3: Foo = G2;\nfn g(x: Foo): i64 { return x.b * 10 + x.a; }\nsyscall(60, g(G1) + g(G3));\n'
both U8 "fields read between it and the struct" 23 - "${L3}var H = GL.b;\nvar K: i64 = GL.c;\n" "$F3" 'syscall(60, H * 10 + K);\n'
both U9 "an f64 field read there" 5 - 'var GL = Foo { 1.5, 2.5, 1.0 };\nvar H = GL.y;\n' 'struct Foo { x: f64; y: f64; z: f64; }' 'syscall(60, f64_to(H * 2.0));\n'
both U10 "its address taken there" 2 - "${L3}var P = &GL;\n" "$F3" 'syscall(60, load64(P + 8));\n'
both U11 "a fn between them writes a field and copies it" 93 - "${L3}fn m(): i64 { GL.b = 9; var t = GL; return t.b * 10 + GL.c; }\n" "$F3" 'syscall(60, m());\n'
both U12 "stored whole after the first statement" 5 - "${L3}var GN = Foo { 4, 5, 6 };\n" "$F3" 'GL = GN;\nsyscall(60, GL.b);\n'
both U13 "a const and an enum constant below as elements" 54 - 'var GL = Foo { K, EB, 3 };\n' "$F3" 'const K = 5;\nenum E { EA; EB = 4; }\nsyscall(60, GL.a * 10 + GL.b);\n'
both U14 "the program's last declaration" 9 - 'var GL = Foo { 9 };\n' 'struct Foo { a: i64; }' ''

ANN=0
FP='struct Foo { n: In; z: i64; }'
PI='struct In { p: i64; q: i64; }\n'
echo "A. the annotation"
late A1 "as it was filed" 2 - "var GL: Foo = Foo { 1, 2, 3 };\n$F3\nsyscall(60, GL.b);\n"
both A2 "a pointer" 5 - 'var GP: *Foo = 0;\n' "$F3" 'var G2: Foo = Foo { 4, 5, 6 };\nfn m(): i64 { GP = &G2; return GP.b; }\nsyscall(60, m());\n'
both A3 "a pointer to a global above it" 53 - 'var G2 = Foo { 4, 5, 6 };\nvar GP: *Foo = &G2;\nvar Z = 3;\n' "$F3" 'syscall(60, GP.b * 10 + Z);\n'
both A4 "a pointer's step" 24 - 'var GP: *Foo = 0;\n' "$F3" 'GP = GP + 1;\nsyscall(60, GP);\n'
both A5 "a pointer to a pointer" 8 - 'var GP: **Foo = 0;\n' "$F3" 'GP = GP + 1;\nsyscall(60, GP);\n'
both A6 "a pointer to a generic: its step" 24 - 'var GP: *Box<Pt> = 0;\n' "$PT $BX" 'GP = GP + 1;\nsyscall(60, GP);\n'
both A7 "a pointer to a union" 9 - 'var GP: *Foo = 0;\n' 'union Foo { a: i64; b: u8; }' 'var w = 9;\nfn m(): i64 { GP = &w; return GP.b; }\nsyscall(60, m());\n'
FL='fn fl(n): i64 { var i = 0; while (i < n) { store8(&GA + i, 255); i = i + 1; } return 0; }\n'
both A8 "an array: every byte of it is its own" 47 - "${W}var Y = w();\nvar GA: Foo[2];\nvar Z = w() + 3;\n" "$F3" "${FL}fl(48);\nsyscall(60, Y * 10 + Z);\n"
both A9 "an array of a narrow struct" 47 - "${W}var Y = w();\nvar GA: Foo[9];\nvar Z = w() + 3;\n" 'struct Foo { a: u8; b: u16; }' "${FL}fl(9 * sizeof(Foo));\nsyscall(60, Y * 10 + Z);\n"
both A10 "an array of a const's size, declared below" 47 - "${W}var Y = w();\nvar GA: Foo[N];\nvar Z = w() + 3;\n" "$F3 const N = 4;" "${FL}fl(96);\nsyscall(60, Y * 10 + Z);\n"
both A11 "an array of a generic" 47 - "${W}var Y = w();\nvar GA: Box<Pt>[2];\nvar Z = w() + 3;\n" "$PT $BX" "${FL}fl(48);\nsyscall(60, Y * 10 + Z);\n"
both A12 "an array of pointers" 23 "warning:<source>:7:20: assigning non-pointer to typed pointer" 'var GA: *Foo[2];\nvar G2: Foo = Foo { 1, 2, 3 };\n' "$F3" 'store64(&GA + 8, &G2);\nvar p: *Foo = 0;\np = load64(&GA + 8);\nsyscall(60, p.b * 10 + p.c);\n'
both A13 "a handle" 2 - 'var GH: Foo = 0;\n' "$F3" 'var G2 = Foo { 1, 2, 3 };\nfn m(): i64 { GH = &G2; return GH.b; }\nsyscall(60, m());\n'
both A14 "a word in a struct of 8 bytes" 7 - 'var GH: Foo = 7;\n' 'struct Foo { a: i64; }' 'syscall(60, GH);\n'
both A15 "a small struct from a call" 7 - 'var GL: Foo = mk();\n' 'struct Foo { a: i64; }' 'fn mk(): Foo { var s = Foo { 7 }; return s; }\nsyscall(60, GL.a);\n'
both A16 "two structs, declared the other way round" 24 - 'var G1: Foo = Foo { 1, 2 };\nvar G2: Bar = Bar { 3, 4 };\n' "struct Bar { a: i64; b: i64; } $F2" 'syscall(60, G1.b * 10 + G2.b);\n'
both A17 "the elements of a list" 85 - 'var GV: Vec<Foo> = 0;\nvar GW: *Vec<Foo> = 0;\nvar Z = 5;\n' "$F3" 'GV = 80;\nsyscall(60, GV + load64(&GW) + Z);\n'
both A18 "a fn type: a parameter by value" 6 - 'var CB: *fn(Foo): i64 = 0;\n' "$F3" 'syscall(60, load64(&CB) + 6);\n'
both A19 "a fn type: a pointer" 2 - 'var CB: *fn(*Foo): i64 = 0;\n' "$F3" 'fn h(x: *Foo): i64 { return x.b; }\nfn m(): i64 { var s = Foo { 1, 2, 3 }; CB = &h; return callptr(CB, &s); }\nsyscall(60, m());\n'
both A20 "a fn type: its return" 4 - 'var CB: *fn(i64): Foo = 0;\nvar CC: *fn(i64, Foo) = 0;\n' "$F3" 'syscall(60, load64(&CB) + load64(&CC) + 4);\n'
EU='enum E: union { V(i64); W(); }'
MT='fn t(x: E): i64 { match (x) { V(a) => { return a; } W => { return 9; } } return 1; }\n'
both A21 "an inline enum: its constructor" 39 - 'var GE: E = V(3);\nvar GF: E = W();\n' "$EU" "${MT}syscall(60, t(GE) * 10 + t(GF));\n"
both A22 "an inline enum: a copy, a pointer, an array" 51 - 'var GE: E = V(3);\nvar GF: E = GE;\nvar GP: *E = &GE;\nvar GA: E[2];\n' "$EU" "${MT}GF = V(5);\nvar b = load64(&GP);\nGP = GP + 1;\nsyscall(60, t(GE) * 10 + t(GF) + load64(&GP) - b);\n"
both A23 "an array of it whose size names it too" 47 - "${W}var Y = w();\nvar GA: Foo[sizeof(Foo)];\nvar Z = w() + 3;\n" "$F3" "${FL}fl(576);\nsyscall(60, Y * 10 + Z);\n"

echo "O. the start-up order"
SG='var CT = 0;\nfn nx(): i64 { CT = CT + 1; return CT; }\nfn sg(): i64 { store64(&GP, 70); return 1; }\n'
both O1 "computed ones run where they stand" 123 - "${SG}var N1 = nx();\nvar GP = nx();\nvar GL: Foo = Foo { nx(), 0, 0 };\nvar N2 = nx();\n" "$F3" 'syscall(60, N1 * 100 + GP * 10 + GL.a);\n'
both O2 "a constant is not stored over a call above it" 70 "warning:<source>:6:17: assigning non-pointer to typed pointer" "${SG}var N1 = sg();\nvar GP: *Foo = 8;\n" "$F3" 'syscall(60, GP);\n'
both O3 "a call below it stores over a constant" 70 "warning:<source>:5:17: assigning non-pointer to typed pointer" "${SG}var GP: *Foo = 8;\nvar N1 = sg();\n" "$F3" 'syscall(60, GP);\n'
both O4 "the last declaration is the program's exit status" 7 "warning:<source>:2:17: assigning non-pointer to typed pointer" 'var GP: *Foo = 5;\nvar Z = 7;\n' "$F3" ''
both O5 "it is the last" 9 "warning:<source>:3:17: assigning non-pointer to typed pointer" 'var Z = 7;\nvar GP: *Foo = 9;\n' "$F3" ''

echo "M. what reads a waiting global"
late M1 "a copy of its struct field" 72 - "${PI}var GL: Foo = Foo { 1, 2, 3 };\nvar H: In = GL.n;\n$FP\n"'H.q = 7;\nsyscall(60, H.q * 10 + GL.n.q);\n'
late M2 "of a literal's, and a copy of the copy" 78 - "${PI}var GL = Foo { 1, 2, 3 };\nvar H: In = GL.n;\nvar J: In = H;\nvar Z = 6;\n$FP\n"'J.q = 7;\nsyscall(60, J.q * 10 + H.q + Z);\n'
both M3 "its f64 field" 8 - 'var GL: Foo = Foo { 1.5, 2.5 };\nvar H = GL.x;\n' 'struct Foo { x: f64; y: f64; }' 'syscall(60, f64_to(H * 2.0 + GL.y * 2.0));\n'
both M4 "a list of names, declared twice" 128 - "fn tr(x: *Foo): (i64, i64, i64) { return (x.a, x.b, x.c); }\n${L3}var p, q, r = tr(&GL);\nvar p, q, r = tr(&GL);\nvar Z = 5;\n" "$F3" 'syscall(60, p * 100 + q * 10 + r + Z);\n'
both M5 "a source declared below is refused as below the struct" no "$Q:2:15: cannot copy-init 'T1' from a global declared below it (declare the source first): 'SR'" 'var T1: Foo = SR;\n' "$F3" 'var SR: Foo = Foo { 1, 2, 3 };\nsyscall(60, T1.b);\n'
both M6 "a closure over it" 55 - "${L3}var CL = |x| { return GL.b + x; };\nvar Z = 5;\n" "$F3" 'syscall(60, callptr(CL, 3) * 10 + Z);\n'

echo "B. a built-in type's name"
RT='struct Result { a: i64; b: i64; c: i64; }'
late B1 "*Result above the program's own" 8 - "var GP: *Result = 0;\n$RT\nGP = GP + 1;\nsyscall(60, GP);\n"
late B2 "*f64v2 above the program's own" 16 - "var GP: *f64v2 = 0;\nstruct f64v2 { a: i64; b: i64; c: i64; }\nGP = GP + 1;\nsyscall(60, GP);\n"
late B3 "one that waits with another global" 8 "warning:<source>:2:30: assigning non-pointer to typed pointer" "var GW: *Foo = 0;\nvar GP: *Result = load64(&GW);\n$F3 $RT\nGP = GP + 1;\nsyscall(60, GP);\n"
late B4 "a vector global takes no value" no "$Q:1:15: vector global 'GV' takes no initializer but 0; set it through its address (\`&g\` with a \`*_ptr\` form)" "var GV: f64v2 = 5;\nstruct f64v2 { a: i64; b: i64; c: i64; }\nsyscall(60, 0);\n"
late B5 "in a literal it is the struct" 2 - "var GL = Result { 1, 2, 3 };\n$RT\nsyscall(60, GL.b);\n"
late B6 "below the struct it is the struct" 24 "warning:<source>:3:30: assigning non-pointer to typed pointer" "$RT\nvar GW: *Foo = 0;\nvar GP: *Result = load64(&GW);\n$F3\nGP = GP + 1;\nsyscall(60, GP);\n"

ANN=1
echo "D. two declarations of one name"
RD="global 'GL' redeclared with a different type or size (a global has one definition; rename one)"
both D1 "two literals: the last" 5 - "${L3}var GL = Foo { 4, 5, 6 };\n" "$F3" 'syscall(60, GL.b);\n'
both D2 "the second below the struct" 5 - "$L3" "$F3" 'var GL = Foo { 4, 5, 6 };\nsyscall(60, GL.b);\n'
both D3 "a number, then a literal" no "$Q:3:8: $RD" "var GL = 5;\n$L3" "$F3" 'syscall(60, 0);\n'
B6='struct A2 { a: i64; b: i64; } struct B6 { a: i64; b: i64; c: i64; d: i64; e: i64; f: i64; }'
both D4 "a small struct, then a large one" no "$Q:3:8: $RD" 'var GL = A2 { 1, 2 };\nvar GL = B6 { 1, 2, 3, 4, 5, 6 };\n' "$B6" 'syscall(60, 0);\n'
both D5 "a large struct, then a small one" no "$Q:3:8: $RD" 'var GL = B6 { 1, 2, 3, 4, 5, 6 };\nvar GL = A2 { 1, 2 };\n' "$B6" 'syscall(60, 0);\n'
both D6 "one of 8 bytes, then a handle" no "$Q:2:10: $RD" 'var GL = Foo { 1 };\n' 'struct Foo { a: i64; }' 'var GL: Foo = 5;\nsyscall(60, 0);\n'
both D7 "a literal, then a number" no "$Q:3:8: $RD" "${L3}var GL = 5;\n" "$F3" 'syscall(60, 0);\n'
both D8 "an enum constant's name" no "$Q:3:8: variable 'GL' shadows an enum constant (rename the variable)" "enum E { GL = 5; }\n$L3" "$F3" 'syscall(60, 0);\n'
both D10 "a literal, then an annotated one" 5 - "${L3}var GL: Foo = Foo { 4, 5, 6 };\n" "$F3" 'syscall(60, GL.b);\n'
both D11 "an annotated one, then a literal" 5 - "var GL: Foo = Foo { 4, 4, 4 };\nvar GL = Foo { 4, 5, 6 };\nvar Z = 0;\n" "$F3" 'syscall(60, GL.b + Z);\n'
both D12 "a pointer, then the struct" no "$Q:3:13: $RD" "var GL: *Foo = 0;\nvar GL: Foo = Foo { 1, 2, 3 };\n" "$F3" 'syscall(60, GL.b);\n'
both D13 "an array, then a number" no "$Q:3:8: $RD" "var GL: Foo[2];\nvar GL = 5;\n" "$F3" 'syscall(60, GL);\n'
both D14 "a number, then the struct" no "$Q:3:13: $RD" "var GL = 5;\nvar GL: Foo = Foo { 1, 2, 3 };\n" "$F3" 'syscall(60, GL.b);\n'
both D15 "a pointer to another struct" no "$Q:3:14: $RD" "var GL: *Foo = 0;\nvar GL: *Bar = 0;\n" "$F3 struct Bar { a; b; c; }" 'syscall(60, 0);\n'
both D16 "an enum constant's name, annotated" no "$Q:3:13: variable 'GL' shadows an enum constant (rename the variable)" "enum E { GL = 5; }\nvar GL: Foo = Foo { 1, 2, 3 };\n" "$F3" 'syscall(60, 0);\n'
CF="redefined with conflicting value (last definition wins)"
NP="assigning non-pointer to typed pointer"
both D17 "constants of two names, each compared in its order" 73 "warning:<source>:4:14: duplicate symbol 'GP' $CF^warning:<source>:4:18: $NP^warning:<source>:5:14: duplicate symbol 'GP' $CF^warning:<source>:7:7: duplicate symbol 'Z' $CF^warning:<source>:8:7: duplicate symbol 'Z' $CF" 'const KK = 6;\nvar GP: *Foo = 0;\nvar GP: *Foo = KK;\nvar GP: *Foo = 0;\nvar Z = 5;\nvar Z = KK;\nvar Z = 7;\n' "$F3" 'syscall(60, Z * 10 + load64(&GP) + 3);\n'
both D18 "an enum constant of its name below it, and its value" 5 "warning:<source>:2:17: $NP" 'var GP: *Foo = 5;\nenum E { GP = 5; }\n' "$F3" 'syscall(60, GP);\n'
both D19 "a computed one, then a constant: the constant from program start" 67 "warning:<source>:3:19: $NP^warning:<source>:5:17: $NP" "${W}var GP: *Foo = w();\nvar H = load64(&GP);\nvar GP: *Foo = 6;\n" "$F3" 'syscall(60, H * 10 + load64(&GP) + 1);\n'
both D9 "a small struct, then two large ones: once" no "$Q:3:8: $RD" 'var GL = A2 { 1, 2 };\nvar GL = B6 { 1, 2, 3, 4, 5, 6 };\nvar GL = B6 { 1, 2, 3, 4, 5, 6 };\n' "$B6" 'syscall(60, 0);\n'

echo "T. an untyped copy of a float field, declared again"
ANN=0   # the literal's type written, the copy is a float above the struct too: T10, T11
FS='struct Foo { a: f64; b: i64; }\n'
FG='var GL = Foo { 2.5, 7 };\n'
RE="global 'e' redeclared with a different type or size (a global has one definition; rename one)"
late T1 "its f64 field, then a number" 5 - "${FG}var e = GL.a;\nvar e = 5;\n${FS}syscall(60, e);\n"
late T2 "its f32 field, then a number" 5 - 'var GL = Foo { 2.5, 7 };\nvar e = GL.a;\nvar e = 5;\nstruct Foo { a: f32; b: i64; }\nsyscall(60, e);\n'
late T3 "a copy of the copy, then a number" 5 - "${FG}var h = GL.a;\nvar e = h;\nvar e = 5;\n${FS}syscall(60, e);\n"
late T4 "a copy twice: the last, an f64" 7 - "${FG}var GM = Foo { 3.5, 7 };\nvar e = GL.a;\nvar e = GM.a;\n${FS}syscall(60, f64_to(e * 2.0));\n"
late T5 "the struct between the two" 5 - "${FG}var e = GL.a;\n${FS}var e = 5;\nsyscall(60, e);\n"
late T6 "the type written at the second: refused" no "$Q:3:12: $RE" "${FG}var e = GL.a;\nvar e: f64 = 2.0;\n${FS}syscall(60, f64_to(e));\n"
late T7 "the copy below the struct, the type written at the second" 2 - "${FG}${FS}var e = GL.a;\nvar e: f64 = 2.0;\nsyscall(60, f64_to(e));\n"
late T8 "the copy below the struct, then a number: refused" no "$Q:4:7: $RE" "${FG}${FS}var e = GL.a;\nvar e = 5;\nsyscall(60, e);\n"
late T9 "a source of a struct above it, that waits for GL" 5 - "struct Kn { x: f64; y: i64; }\n${FG}var j = GL.a;\nvar k = Kn { GL.a, 3 };\nvar e = k.x;\nvar e: f64 = 5.0;\n${FS}syscall(60, f64_to(e));\n"
both T10 "the source's type written: an f64 where it stands" 2 - 'var GL: Foo = Foo { 2.5, 7 };\nvar e = GL.a;\nvar e: f64 = 2.0;\n' 'struct Foo { a: f64; b: i64; }' 'syscall(60, f64_to(e));\n'
both T11 "the source's type written, then a number: refused" no "$Q:4:7: $RE" 'var GL: Foo = Foo { 2.5, 7 };\nvar e = GL.a;\nvar e = 5;\n' 'struct Foo { a: f64; b: i64; }' 'syscall(60, e);\n'
both T12 "a number, then the copy: an f64" 5 - 'var GL = Foo { 2.5, 7 };\nvar e = 5;\nvar e = GL.a;\n' 'struct Foo { a: f64; b: i64; }' 'syscall(60, f64_to(e * 2.0));\n'
late T13 "a generic above, its argument below; in parentheses" 5 - "struct Bx<T> { v: T; w: f64; }\nvar GL = (Bx<Foo> { 2.5, 7, 1.5 });\nvar e = GL.w;\nvar e = 5;\n${FS}syscall(60, e);\n"
printf '%b' 'mod us;\nstruct Kn { x: f64; y: i64; }\nvar j = Foo { 1.5, 2 };\nvar GL = Kn { j.a, 3 };\n' > mt.cyr
late T14 "a module's own GL, of a struct above it, between" 5 - "${FG}include \"mt.cyr\"\nvar e = GL.a;\nvar e = 5;\n${FS}syscall(60, e);\n"
ANN=1

echo "E. what is wrong is said as with the struct first"
both E1 "too few elements" no "$Q:2:21: missing struct field in initializer" 'var GL = Foo { 1, 2 };\n' "$F3" 'syscall(60, GL.b);\n'
both E2 "too many" no "$Q:2:25: expected '}', got number 4" 'var GL = Foo { 1, 2, 3, 4 };\n' "$F3" 'syscall(60, GL.b);\n'
both E3 "an unknown name" no "$Q:2:19: undefined variable 'zz' (missing include or enum?)" 'var GL = Foo { 1, zz, 3 };\n' "$F3" 'syscall(60, GL.b);\n'
both E4 "a number in a bool field" no "$Q:2:16: cannot store a value that is not a bool into bool field 'a'" 'var GL = Foo { 5, 6 };\n' 'struct Foo { a: bool; b: i64; }' 'syscall(60, GL.b);\n'
late E5 "an annotation of another struct" no "$Q:2:15: struct literal type does not match the declared type of this variable" "struct Bar { a; b; c; }\nvar GL: Bar = Foo { 1, 2, 3 };\n$F3\nsyscall(60, 0);\n"
both E6 "a bool annotation" no "$Q:2:16: a struct literal cannot initialize a bool (a bool takes true / false, a comparison, !x, && / || or another bool)" 'var GL: bool = Foo { 1, 2, 3 };\n' "$F3" 'syscall(60, 0);\n'
late E7 "a struct with an unknown field type: its error alone" no "$Q:2:17: unknown type 'Zork' for struct field 'a'" 'var GL = Foo { 1, 2 };\nstruct Foo { a: Zork; b: i64; }\nsyscall(60, GL.b);\n'
late E8 "a struct with a missing ;: its error alone" no "$Q:2:21: expected ';' between struct fields" 'var GL = Foo { 1, 2 };\nstruct Foo { a: i64 b: i64; }\nsyscall(60, GL.b);\n'
late E9 "a struct defined twice: the first" 3 "warning:<source>:3:8: struct 'Foo' redefined with a different layout — the FIRST definition is the one used (sizeof, field offsets, every access)" "$L3$F3\nstruct Foo { a: i64; }\nsyscall(60, GL.c);\n"
late E10 "its error does not hide the next declaration's" no "$Q:2:15: struct literal type does not match the declared type of this variable^$Q:4:15: unknown type 'Zork' for struct field 'a'" "struct Bar { a; b; c; }\nvar GL: Bar = Foo { 1, 2, 3 };\n$F3\nstruct Q { a: Zork; }\nsyscall(60, 0);\n"

late E11 "nor does an annotated one's" no "$Q:1:15: struct literal type does not match the declared type of this variable^$Q:3:15: unknown type 'Zork' for struct field 'a'^$Q:4:15: struct literal type does not match the declared type of this variable" "var GL: Foo = Bar { 1, 2, 3 };\n$F3 struct Bar { a; b; c; }\nstruct Q { a: Zork; }\nvar GM: Foo = Bar { 1, 2, 3 };\nsyscall(60, 0);\n"
both E12 "a deprecated one is told at its use, not at the fn below it" 3 "warning:<source>:5:36: 'GP' is deprecated: old" '#deprecated("old")\nvar GP: *Foo = 0;\n' "$F3" 'fn nd(): i64 { return 3; } var u = GP;\nsyscall(60, nd());\n'
both E13 "an annotation with no value" no "$Q:2:12: uninitialized variable not allowed; use \`var X = 0;\` or initial value" 'var GL: Foo;\n' "$F3" 'syscall(60, 0);\n'
both E14 "a struct result at top level" no "$Q:2:15: 'mk' returns a struct by value, and a struct result needs storage in a fn's frame — call it inside a fn" 'var GL: Foo = mk();\n' "$F3" 'fn mk(): Foo { var s = Foo { 1, 2, 3 }; return s; }\nsyscall(60, GL.b);\n'
both E15 "a list for an array of structs" no "$Q:2:9: an initializer list for an array of 'Foo' is not supported; store the elements explicitly (a list fills integer, bool, enum, pointer, u128, f64 and f32 elements)" 'var GA: Foo[2] = { 1, 2 };\n' "$F3" 'syscall(60, 0);\n'
both E16 "an unknown name in a fn type, a list on no generic" no "$Q:2:18: unknown type 'Zork' for variable 'CB'^$Q:3:10: 'Foo' is not a generic struct: it takes no type arguments" 'var CB: *fn(Foo, Zork): i64 = 0;\nvar GP: *Foo<i64> = 0;\n' "$F3" 'syscall(60, 0);\n'
both E17 "a tuple's element" no "$Q:2:10: a tuple element is i64, f64 or bool, not struct 'Foo'" 'var GT: (Foo, i64) = (0, 1);\n' "$F3" 'syscall(60, 0);\n'
late E18 "a struct with an unknown field type: its error alone" no "$Q:3:17: unknown type 'Zork' for struct field 'a'" 'var GL: Foo = Foo { 1, 2 };\nvar GP: *Foo = &GL;\nstruct Foo { a: Zork; b: i64; }\nsyscall(60, GL.b + GP.b);\n'

echo "K. what stays"
both K1 "a literal in a fn above the struct" 23 - 'fn m(): i64 { var t = Foo { 1, 2, 3 }; return t.b * 10 + t.c; }\n' "$F3" 'syscall(60, m());\n'
both K2 "a const is no struct" no "$Q:2:11: unknown name 'Foo' in a const context" 'const K = Foo { 1, 2, 3 };\n' "$F3" 'syscall(60, 0);\n'
late K3 "a size that names a struct below" no "$Q:1:20: type 'Foo' is declared after its use; declare it above the first use" "var GA: i64[sizeof(Foo)];\n$F3\nsyscall(60, 0);\n"
late K4 "a by-value field above its struct" no "$Q:1:15: struct field type 'Foo' is declared after its use; declare it before 'H'" "struct H { a: Foo; }\n$F3\nsyscall(60, 0);\n"
late K5 "a struct after the first statement: its error alone" no "$Q:5:1: a \`struct\` declaration must come before the first top-level statement (line 4)" "${L3}fn f(): i64 { GL.a = 3; var t = GL; return GL.b + t.c; }\nvar q = 0;\nq = 1;\n$F3\nsyscall(60, GL.b);\n"
late K8 "an annotation and a pointer, the struct after the first statement: its error alone" no "$Q:5:1: a \`struct\` declaration must come before the first top-level statement (line 4)" "var GL: Foo = 0;\nvar GP: *Foo = 0;\nvar q = 0;\nq = 1;\n$F3\nsyscall(60, GL.b + GP.b);\n"
late K9 "a generic's argument, an array, a field of each: its error alone" no "$Q:7:1: a \`struct\` declaration must come before the first top-level statement (line 6)" "$BX\nvar GM = Box<Foo> { 1, 2 };\nvar GN: Box<Foo> = 0;\nvar GA: Foo[2];\nvar q = 0;\nq = 1;\n$F3\nsyscall(60, GM.v.a + GN.v.a + GA[1]);\n"
says "$Q:1:9: type 'Foo' is declared after its use; declare it above the first use^$Q:1026:12: too many struct definitions (max 1024)"
{ echo 'var GL: Foo = 0;'; i=0; while [ "$i" -lt 1024 ]; do echo "struct S$i { a; }"; i=$((i + 1)); done; echo 'struct Foo { a; }'; } > p.cyr
leg K10 "a struct past the table's end: the annotation's own error too" no main p.cyr
late K6 "a struct no file declares" no "$Q:1:10: undefined variable 'Foo' (missing include or enum?)" "${L3}syscall(60, 0);\n"
late K7 "a struct in a fn's body: its error alone" no "$Q:2:15: a \`struct\` declaration belongs to the declaration section at top level, not inside a fn body" "${L3}fn f(): i64 { $F3 return GL.b; }\nsyscall(60, f());\n"

echo "F. files"
printf '%b' "$F3\n" > foo.cyr
printf '%b' "private\n${L3}include \"foo.cyr\"\npublic fn pv(): i64 { return GL.b * 10 + GL.c; }\n" > pv.cyr
printf '%b' "mod us;\n${L3}include \"foo.cyr\"\nfn md(): i64 { return GL.b * 10 + GL.c; }\n" > md.cyr
late F1 "the struct in a file included below" 23 - "${L3}include \"foo.cyr\"\nsyscall(60, GL.b * 10 + GL.c);\n"
late F2 "a private file's literal" 23 - 'include "pv.cyr"\nsyscall(60, pv());\n'
late F3 "a literal under a mod" 25 - 'include "md.cyr"\nsyscall(60, us_md() + us_GL.b);\n'

printf '%b' "private\npublic ${L3}var GP: *Foo = 0;\ninclude \"foo.cyr\"\n" > pb.cyr
late F4 "a public one in a private file" 2 - 'include "pb.cyr"\nsyscall(60, GL.b);\n'
late F5 "its \`public\` is not the next one's" no "$Q:2:13: 'GP' is private to its file" 'include "pb.cyr"\nsyscall(60, GP);\n'
printf '%b' "mod us;\nvar GP: *Foo = 0;\nenum E { GP = 3; }\ninclude \"foo.cyr\"\nfn mg(): i64 { return GP; }\n" > me.cyr
late F6 "under a mod, an enum constant of its name below it" 34 "warning:me.cyr:3:16: duplicate symbol 'GP' redefined with conflicting value (last definition wins)^warning:<source>:2:10: assigning non-pointer to typed pointer" 'include "me.cyr"\nus_GP = 4;\nsyscall(60, us_mg() * 10 + load64(&us_GP));\n'

echo "I. a kernel build"
# kern <id> <what> <exit status> <late-initializer warnings> <source>
kern() {
    printf '%b' "$5" > k.cyr
    rc=0
    CYRIUS_ELF64_KERNEL=1 "$CC" < k.cyr > k.bin 2> err || rc=$?
    n=$(grep -acE '^(error|warning)' err || true)
    if [ "$rc" != 0 ] || [ ! -s k.bin ]; then bad "$1 (x86): $2: rc $rc: $(grep -am1 '^error' err)"; return 0; fi
    if [ "$n" != "$4" ]; then bad "$1 (x86): $2: $n diagnostics, want $4"; return 0; fi
    chmod +x k.bin
    x=0
    timeout 10 ./k.bin > /dev/null 2>&1 || x=$?
    if [ "$x" = "$3" ]; then ok "$1 (x86): $2: $3"; else bad "$1 (x86): $2: exit $x, want $3"; fi
}
kern I1 "a literal of constants is in the image" 23 0 "kernel;\n$L3$F3\nsyscall(60, GL.b * 10 + GL.c);\n"
kern I2 "a computed one is named as late" 0 1 "kernel;\n${W}var GL = Foo { 1, w(), 3 };\n$F3\nsyscall(60, GL.b);\n"

kern I4 "annotated ones too" 23 0 "kernel;\nvar GL: Foo = Foo { 1, 2, 3 };\nvar GP: *Foo = 0;\n$F3\nsyscall(60, GL.b * 10 + GL.c + load64(&GP));\n"
# An array with no list is no bytes of cx's var data, above its struct as below it.
printf '%b' "var GA: Foo[9000];\n$F3\nsyscall(60, 0);\n" > p.cyr
for d in $LEGS; do
    [ "$(drv "$d" label)" = cx ] || continue
    "$T/cc/$d.emit" < p.cyr > p.cx 2> err || true
    n=$(wc -c < p.cx)
    if [ "$n" -gt 0 ] && [ "$n" -lt 100000 ]; then ok "I3 (cx): an array with no list: $n bytes"; else bad "I3 (cx): an array with no list: $n bytes, want under 100000"; fi
done

if [ "$ANNS" -lt 48 ]; then bad "only $ANNS programs ran annotated (floor 48)"; fi
if [ "$GATE_ROWS" -lt 1200 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 1200)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a declaration above the struct its literal or its annotation names is what it is below it, on every target$DRV_NOTYET_SAID"
