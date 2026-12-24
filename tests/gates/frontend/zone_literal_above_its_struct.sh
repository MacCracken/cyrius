#!/bin/sh
# Gate: a struct literal in the declaration zone may stand above the struct it names, and gives what it gives below it
# (6.8.2; met while 6.8.2 was planned, on 6.7.24, 6.8.0 and 6.8.1; there is no issue file).
#
# THE DEFECT. `var GL = Foo { 1, 2, 3 };` above `struct Foo { a: i64; b: i64; c: i64; }` ended the compiler with SIGSEGV
# and no message. Pass 1 registers a global where it stands and knew only the structs above it, so GL was an 8-byte word
# and the replay, which knows every struct, wrote the whole literal into it: a literal of constants past the end of its
# blob in the compiler's own heap, a computed one past GL into the globals beside it (the program compiled). `GL.b` was
# "no struct type in scope for 'GL'", and GL declared a second time as a number was taken.
#
# Each program is run with the struct below the literal on every target this box can run, compiled for the two Macs, and
# compiled and run once more on x86_64 with the struct first: the exit status and every error and warning are the same.
# ROWS
#   R  the program that was met, as it was met, and with a use of each kind of GL
#   S  the struct's size and fields: one word to 80 bytes, narrow, float, bool, nested, an array, a tuple, none; the named
#      form, parentheses, a union
#   N  the globals beside it keep their values, the literal computed at startup or not
#   G  a generic struct: a scalar and a struct argument, each of the two declared below, nested, bounded
#   U  uses: by value, returned by value, a method's self, an operator, a dyn, a pointer, copies in both zones, a store
#   D  two declarations of one name: the last literal wins, another type is refused once, at the later one
#   E  a bad literal, annotation or struct says what it says with the struct first, and nothing more
#   K  what stays: a literal in a fn, a const, an annotation above its struct, a struct after the first statement
#   F  the struct in a file included below, a private file, a file with a mod
#   I  in a kernel build the program sees the literal: it is in the image
# The values on real hardware: tests/tcyr/crossos/global_literal_above_struct.tcyr.
#
# mutant: never_waits src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "late = _sll_wait(S, lh_ti);" => "" -> "R2 "
# mutant: struct_not_told src/frontend/parse/fn/def.cyr _tl_decl1 "_sll_decl(S, ti);" => "" -> "R2 "
# mutant: size_not_taken src/frontend/parse/decl/gvar.cyr _sll_set "S64(_vars_base + gvi * 8, STRUCTSZ(S, sid - 1));" => "" -> "N1 "
# mutant: head_alone_waits src/frontend/parse/decl/gvar.cyr _sll_wait "while (ti < o) {" => "o = ti + 1; while (ti < o) {" -> "G3 "
# mutant: wrap_not_read src/frontend/parse/decl/gvar.cyr _sll_wait "ti = ti + k;" => "return 0 - 1;" -> "S12 "
# mutant: small_not_swept src/frontend/parse/decl/gvar.cyr _sll_set "return _gz_reg(S, gvi, 1, sid, 0, vec_get(_sll_v, i + 1));" => "return 0;" -> "D6 "
# mutant: annotation_unread src/frontend/parse/decl/gvar.cyr _sll_take "else { _lit_ann_check(S, 0 - ann, sid, 0); }" => "" -> "E5 "
# mutant: bool_unread src/frontend/parse/decl/gvar.cyr _sll_take "if (ann < 0) { _lit_ann_check(S, 0, sid, 1); }" => "if (ann < 0) { ann = 0; }" -> "E6 "
# mutant: two_structs_one_name src/frontend/parse/decl/gvar.cyr _sll_set "return _gv_shape_err(S, L64(_varn_base + gvi * 8));" => "return 0;" -> "D4 "
# mutant: said_at_the_first src/frontend/parse/decl/gvar.cyr _sll_set "STI(S, at - 1);" => "STI(S, vec_get(_sll_v, i + 1) - 1);" -> "D5 "
# mutant: blob_runs_over src/frontend/parse/decl/gvar_init.cyr _spc_try "if (L64(_vars_base + idx * 8) < STRUCTSZ(S, sid - 1)) { return 0; }" => "" -> "D9 "
# mutant: said_for_each src/frontend/parse/decl/gvar.cyr _sll_set "vec_set(_sll_v, i + 2, 0 - 2);" => "" -> "D9 "
# mutant: latch_kept src/frontend/parse/decl/gvar.cyr _sll_take "if (p0 == 0) { _panic = 0; }" => "" -> "E10 "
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
both D9 "a small struct, then two large ones: once" no "$Q:3:8: $RD" 'var GL = A2 { 1, 2 };\nvar GL = B6 { 1, 2, 3, 4, 5, 6 };\nvar GL = B6 { 1, 2, 3, 4, 5, 6 };\n' "$B6" 'syscall(60, 0);\n'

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

echo "K. what stays"
both K1 "a literal in a fn above the struct" 23 - 'fn m(): i64 { var t = Foo { 1, 2, 3 }; return t.b * 10 + t.c; }\n' "$F3" 'syscall(60, m());\n'
both K2 "a const is no struct" no "$Q:2:11: unknown name 'Foo' in a const context" 'const K = Foo { 1, 2, 3 };\n' "$F3" 'syscall(60, 0);\n'
late K3 "an annotation above its struct" no "$Q:1:9: type 'Foo' is declared after its use; declare it above the first use" "var GL: Foo = Foo { 1, 2, 3 };\n$F3\nsyscall(60, 0);\n"
late K4 "an array of a struct below" no "$Q:1:9: array element type 'Foo' is declared after the array; declare it above the array" "var GL: Foo[2];\n$F3\nsyscall(60, 0);\n"
late K5 "a struct after the first statement: its error alone" no "$Q:5:1: a \`struct\` declaration must come before the first top-level statement (line 4)" "${L3}fn f(): i64 { GL.a = 3; var t = GL; return GL.b + t.c; }\nvar q = 0;\nq = 1;\n$F3\nsyscall(60, GL.b);\n"
late K6 "a struct no file declares" no "$Q:1:10: undefined variable 'Foo' (missing include or enum?)" "${L3}syscall(60, 0);\n"
late K7 "a struct in a fn's body: its error alone" no "$Q:2:15: a \`struct\` declaration belongs to the declaration section at top level, not inside a fn body" "${L3}fn f(): i64 { $F3 return GL.b; }\nsyscall(60, f());\n"

echo "F. files"
printf '%b' "$F3\n" > foo.cyr
printf '%b' "private\n${L3}include \"foo.cyr\"\npublic fn pv(): i64 { return GL.b * 10 + GL.c; }\n" > pv.cyr
printf '%b' "mod us;\n${L3}include \"foo.cyr\"\nfn md(): i64 { return GL.b * 10 + GL.c; }\n" > md.cyr
late F1 "the struct in a file included below" 23 - "${L3}include \"foo.cyr\"\nsyscall(60, GL.b * 10 + GL.c);\n"
late F2 "a private file's literal" 23 - 'include "pv.cyr"\nsyscall(60, pv());\n'
late F3 "a literal under a mod" 25 - 'include "md.cyr"\nsyscall(60, us_md() + us_GL.b);\n'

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

if [ "$GATE_ROWS" -lt 500 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 500)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a struct literal above its struct is the global it is below it, on every target$DRV_NOTYET_SAID"
