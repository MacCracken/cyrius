#!/bin/sh
# Gate: an enum constant and a top-level `const` of one name have one value, the last definition's, for every read (the
# user's D1 of 6.8.2, 2026-12-23; docs/development/issues/archived/2026-12-22-an-enum-member-beats-a-later-const-of-its-name.md).
#
# THE DEFECT. `enum E { ZQ = 3; } const ZQ = 7;` exited with 3 under "last definition wins", and in either order one name
# had two values: an expression read the enum constant, a case label, a default, an enum value, `#assert` and another
# const read the const. The warning stood at the enum constant in both orders, called a string or float const "a global
# variable before it (computed)", and compared neighbours in the order they were registered, so a const after two enums
# was never compared with the second. Comparing them evaluated the const on the spot, before the enums further down.
#
# ROWS (each program's exit status and every error and warning line it gets)
#   T  the issue's five programs, as filed
#   O  both orders in each const context: a case label, another const, a default, an enum value, `#assert`, a struct
#      field's array size, a const fn, an index checked at compile time
#   K  a string, an f64, an f32 and a bool const, both orders; the same value is silent
#   M  two enums and a const in every order; `E.ZQ` is always the enum's
#   P  a `private` file's const over another file's enum constant is refused there, as its `var` is; `E.ZQ` is not
#   F  one file under a `mod`: its const is `us_ZQ` outside and its enum constant `ZQ`, and inside it the last one is `ZQ`
#   V  a payload, `: stack` and `: union` variant keeps its constructor; an arm that calls it is refused as ever
#   A  a const after the first statement, a deprecated one, a fn's own; one whose value names an enum below it
#   X  an enum value, a top-level array's size and a field's are read in source order (the guide says so): above the enum the name is
#      still the const
# Each runs on every target this box can run and is compiled for the two Macs. The values on real hardware:
# tests/tcyr/crossos/enum_const_last_definition.tcyr.
#
# mutant: const_keeps_its_slot src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "if (cl != 0) { _cst_reslot(S, cl - 1); }" => "" -> "T1 "
# mutant: any_const_is_later src/frontend/parse/types/lookup.cyr _cst_after "if (L64(_cst_tab + ci * 64 + 16) < GTI(S)) { return 0; }" => "" -> "T2 "
# mutant: context_reads_const src/frontend/parse/fn/const_eval.cyr _cst_find "if (GVENUMID(S, vi) != 0) { return 0 - 1; }" => "" -> "O2 "
# mutant: module_member_wins src/frontend/parse/types/lookup.cyr _enum_dup_chk "if (cm != 0) {" => "if (0 == 1) {" -> "F1 "
# mutant: module_member_loses src/frontend/parse/types/lookup.cyr _enum_dup_chk "_mod_ent_plain(S, _mod_vm, noff);" => "" -> "F3 "
# mutant: warned_at_the_enum src/frontend/parse/fn/const_eval.cyr _cst_dup_sweep "L64(_cst_tab + i * 64 + 16) + 1" => "L64(m)" -> "T1 "
# mutant: const_pair_unsaid src/frontend/parse/fn/const_eval.cyr _cst_sweep "_cst_dup_sweep(S);" => "" -> "T1 "
# mutant: float_const_unsaid src/frontend/parse/fn/const_eval.cyr _cst_dup_one "if (k == 0 || k == 3) {" => "if (k != 9) {" -> "K9 "
# mutant: prior_is_the_const src/frontend/parse/types/lookup.cyr _enum_dup_chk "_fv_prior(S, noff)" => "_findvar_raw(S, noff)" -> "M1 "
# mutant: member_said_twice src/frontend/parse/fn/const_eval.cyr _cst_dup_one "if (_enum_dup_seen(ti) == 1) { return 0; }" => "" -> "F7 "
# mutant: shadow_asks_the_const src/frontend/parse/types/lookup.cyr CHK_ENUM_SHADOW "_fv_prior(S, noff)" => "_findvar_raw(S, noff)" -> "F8 "
# mutant: literal_asks_the_const src/frontend/parse/types/lookup.cyr CHKDUPVAL "_fv_prior(S, noff)" => "_findvar_raw(S, noff)" -> "F9 "
# mutant: private_lost src/frontend/parse/fn/const_eval.cyr _cst_reslot "if (GVFI(S, o) != 0) { SVFI(S, v, GVFI(S, o)); }" => "" -> "P1 "
# mutant: deprecated_lost src/frontend/parse/fn/const_eval.cyr _cst_reslot "if (GVDEP(S, o) != 0) { SVDEP(S, v, GVDEP(S, o) - 1); }" => "" -> "A2 "
# mutant: evaluated_at_the_enum src/frontend/parse/fn/const_eval.cyr _cst_reslot "SVECP(S, v, load8(_vecp_base + o));" => "SVECP(S, v, GVECP(S, o));" -> "A4 "
# mutant: refused_const_compared src/frontend/parse/fn/const_eval.cyr _cst_dup_one "if (L64(e + 32) != 2) { return 0; }" => "" -> "A6 "
# mutant: constructor_by_value src/frontend/parse/switch.cyr _mva_vi "if (_mva_o != 0) { return _enum_slot(S, vn); }" => "" -> "V4 "
# mutant: advice_names_the_const src/frontend/parse/switch.cyr _mva_err "if (_findvar_core(S, TOKVAL(S, _mva_v)) != vi) {" => "if (0 == 1) {" -> "V4 "
# mutant: variant_by_value src/frontend/parse/expr/postfix.cyr _fn_enum_var "_enum_slot(S, noff)" => "0 - (GVENUMID(S, _findvar_core(S, noff)) == 0)" -> "V5 "
set -u
G=enum_const_one_value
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

DUP="duplicate symbol 'ZQ' redefined with conflicting value (last definition wins)"
# file <name> <text>: a file the next rows include.
file() { printf '%b' "$2" > "$1"; }
# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>. A line `L:C` alone is the
# conflict warning there, `F:L:C` in file F; any other is whole.
row() {
    printf '%b' "$5" > p.cyr
    : > want
    if [ "$4" != - ]; then
        printf '%s\n' "$4" | tr '|' '\n' | while IFS= read -r l; do
            case $l in
                error:* | warning:*) printf '%s\n' "$l" ;;
                *:*:*) printf 'warning:%s: %s\n' "$l" "$DUP" ;;
                *) printf 'warning:<source>:%s: %s\n' "$l" "$DUP" ;;
            esac
        done > want
    fi
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" < p.cyr > "p.$leg" 2> err || rc=$?
        DRV_IMAGE=0   # 0 with a row that is to run: its target has not got an emitter the program needs yet
        if [ "$3" != no ]; then drv_wrote "$d" "$rc" "p.$leg" err "$1 ($leg): $2" || DRV_IMAGE=1; fi
        grep -aE '^(error|warning):' err > got || true
        if ! cmp -s got want; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-140 got | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        [ "$DRV_IMAGE" = 1 ] || continue
        if [ "$rc" != 0 ] || [ ! -s "p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/w/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "p.$leg.exe"
    done
}

E='enum E { ZQ = 3; }\n'
C='const ZQ = 7;\n'
Z='syscall(60, ZQ);\n'

echo "T. the issue's table"
row T1 "an enum constant, then a const" 7 2:7 "$E$C$Z"
row T2 "a const, then an enum constant" 3 2:10 "$C$E$Z"
row T3 "an enum constant, then a var" 7 2:8 "${E}var ZQ = 7;\n$Z"
row T4 "an enum constant, then another enum's" 7 2:16 "${E}enum D { ZQ = 7; }\n$Z"
row T5 "a const, then a const" no "error:<source>:2:7: const 'ZQ' is declared twice" "const ZQ = 3;\n$C$Z"

echo "O. the const contexts, the const last (odd) and the enum constant last (even)"
SW='fn f(x): i64 { switch (x) { case ZQ: { return 1; } default: { return 0; } } return 0; }\nsyscall(60, f(7) * 10 + f(3));\n'
row O1 "a case label" 10 2:7 "$E$C$SW"
row O2 "a case label" 1 2:10 "$C$E$SW"
row O3 "another const" 77 2:7 "$E${C}const Y = ZQ;\nsyscall(60, Y * 10 + ZQ);\n"
row O4 "another const" 33 2:10 "$C${E}const Y = ZQ;\nsyscall(60, Y * 10 + ZQ);\n"
row O5 "a parameter default" 77 2:7 "$E${C}fn f(x = ZQ): i64 { return x; }\nsyscall(60, f() * 10 + ZQ);\n"
row O6 "a parameter default" 33 2:10 "$C${E}fn f(x = ZQ): i64 { return x; }\nsyscall(60, f() * 10 + ZQ);\n"
row O7 "an enum value" 77 2:7 "$E${C}enum D { DD = ZQ; }\nsyscall(60, DD * 10 + ZQ);\n"
row O8 "an enum value" 33 2:10 "$C${E}enum D { DD = ZQ; }\nsyscall(60, DD * 10 + ZQ);\n"
row O9 "#assert" 7 2:7 "$E$C#assert ZQ == 7, \"the const\";\n$Z"
row O10 "#assert" 3 2:10 "$C$E#assert ZQ == 3, \"the enum constant\";\n$Z"
row O11 "a field's array size" 56 2:7 "$E${C}struct A { a: i64[ZQ]; }\nsyscall(60, sizeof(A));\n"
row O12 "a field's array size" 24 2:10 "$C${E}struct A { a: i64[ZQ]; }\nsyscall(60, sizeof(A));\n"
CF='const fn g(x): i64 { return x * ZQ; }\nconst R = g(2);\nsyscall(60, R * 3 + g(1));\n'
row O13 "a const fn, evaluated and run" 49 2:7 "$E$C$CF"
row O14 "a const fn, evaluated and run" 21 2:10 "$C$E$CF"
row O15 "an index past the end, a float const above" 0 "2:10|warning:<source>:3:49: index 9 is out of range [0, 4) for 'a' (an error under the bounds-checked mode)" "const ZQ = 1.5;\nenum E { ZQ = 9; }\nfn f(): i64 { var a: i64[4]; if (a[0] == 99) { a[ZQ] = 1; } return 0; }\nsyscall(60, f());\n"

echo "K. every kind of const"
row K1 "a string const last" 97 2:7 "${E}const ZQ = \"abc\";\nsyscall(60, load8(ZQ));\n"
row K2 "a string const first" 3 2:10 "const ZQ = \"abc\";\n$E$Z"
row K3 "an f64 const last" 6 2:7 "${E}const ZQ = 1.5;\nsyscall(60, f64_to(ZQ * 4.0));\n"
row K4 "an f64 const first" 3 2:10 "const ZQ = 1.5;\n$E$Z"
row K5 "an f32 const last" 1 2:7 "${E}const ZQ: f32 = 1.5;\nvar b: f32 = ZQ + ZQ;\nsyscall(60, b == 3.0);\n"
row K6 "an f32 const first" 3 2:10 "const ZQ: f32 = 1.5;\n$E$Z"
row K7 "a bool const last" 9 2:7 "${E}const ZQ = true;\nfn f(b: bool): i64 { if (b) { return 9; } return 0; }\nsyscall(60, f(ZQ));\n"
row K8 "a bool const first" 3 2:10 "const ZQ = true;\n$E$Z"
row K9 "0.0 beside an enum constant of zero: the same bits, another value" 6 2:7 "enum E { ZQ; }\nconst ZQ = 0.0;\nsyscall(60, f64_to((ZQ + 1.5) * 4.0));\n"
row K10 "the same value, the const last" 7 - "enum E { ZQ = 7; }\n$C$Z"
row K11 "the same value, the const first" 7 - "${C}enum E { ZQ = 7; }\n$Z"
row K12 "true over 1 is a bool" 9 - "enum E { ZQ = 1; }\nconst ZQ = true;\nfn f(b: bool): i64 { if (b) { return 9; } return 0; }\nsyscall(60, f(ZQ));\n"

echo "M. two enums and a const"
A1='enum A { ZQ = 1; }\n'
B2='enum B { ZQ = 2; }\n'
QS='syscall(60, A.ZQ * 100 + B.ZQ * 10 + ZQ);\n'
row M1 "the const last" 127 "2:16|3:7" "$A1$B2$C$QS"
row M2 "the const between" 122 "2:7|3:10" "$A1$C$B2$QS"
row M3 "the const first" 122 "2:10|3:16" "$C$A1$B2$QS"
row M4 "the first enum has the const's value" 17 "2:16|3:7" "enum E { ZQ = 7; }\nenum D { ZQ = 3; }\n${C}fn f(x): i64 { switch (x) { case ZQ: { return 1; } default: { return 0; } } return 0; }\nsyscall(60, f(7) * 10 + ZQ);\n"
row M5 "the qualified name, the const last" 37 2:7 "$E${C}syscall(60, E.ZQ * 10 + ZQ);\n"
row M6 "the qualified name as a case label" 1 2:7 "$E${C}fn f(x): i64 { switch (x) { case E.ZQ: { return 1; } case ZQ: { return 2; } default: { return 0; } } return 0; }\nsyscall(60, f(3));\n"
row M7 "a write names the const" no "2:7|error:<source>:3:4: cannot assign to const 'ZQ' - a const has no storage (declare it \`var\` to change it)" "$E${C}ZQ = 5;\nsyscall(60, 0);\n"

echo "P. private files"
file a.cyr 'private\nenum EA { ZQ = 3; }\npublic fn fa(): i64 { return ZQ; }\n'
file aq.cyr 'private\nenum EA { ZQ = 3; }\npublic fn fa(): i64 { return EA.ZQ; }\n'
file b.cyr 'private\nconst ZQ = 7;\npublic fn fb(): i64 { return ZQ; }\n'
file bv.cyr 'private\nvar ZQ = 7;\npublic fn fb(): i64 { return ZQ; }\n'
IN='include "a.cyr"\n'
AB='syscall(60, fa() * 10 + fb());\n'
PV="error:a.cyr:3:30: 'ZQ' is private to its file"
row P1 "the enum's file, then the const's" no "$PV|b.cyr:2:7" "${IN}include \"b.cyr\"\n$AB"
row P2 "... as a private var's is" no "$PV|bv.cyr:2:8" "${IN}include \"bv.cyr\"\n$AB"
row P3 "... reading its enum by name" 37 "b.cyr:2:7" "include \"aq.cyr\"\ninclude \"b.cyr\"\n$AB"
row P4 "the const's file, then the enum's" 33 "a.cyr:2:11" "include \"b.cyr\"\n$IN$AB"

echo "F. a file with a mod"
SF='fn fa(): i64 { return ZQ; }\nfn fc(x): i64 { switch (x) { case ZQ: { return 1; } default: { return 0; } } return 0; }\n'
file ec.cyr "mod us;\n$E$C$SF"
file ce.cyr "mod us;\n$C$E$SF"
file ece.cyr "mod us;\n$E${C}enum D { ZQ = 4; }\n$SF"
file cee.cyr "mod us;\n$C${E}enum D { ZQ = 3; }\n$SF"
file ef.cyr "mod us;\n${E}fn h(): i64 { return 5; }\nvar ZQ = h();\n"
file ev.cyr "mod us;\n${E}var ZQ = 3;\n"
file c.cyr "$C"
FC='syscall(60, us_fa() * 20 + us_fc(7) * 10 + us_fc(3));\n'
row F1 "the const last" 150 "ec.cyr:3:7" "include \"ec.cyr\"\n$FC"
row F2 "... and from outside" 73 "ec.cyr:3:7" 'include "ec.cyr"\nsyscall(60, us_ZQ * 10 + ZQ);\n'
row F3 "the enum constant last" 61 "ce.cyr:3:10" "include \"ce.cyr\"\n$FC"
row F4 "the const between two enums" 80 "ece.cyr:3:7|ece.cyr:4:16" "include \"ece.cyr\"\n$FC"
row F5 "two enums of one value below the const" 61 "cee.cyr:3:10" "include \"cee.cyr\"\n$FC"
row F6 "another file's const above both" 61 "cee.cyr:3:10" "const ZQ = 3;\ninclude \"cee.cyr\"\n$FC"
row F7 "both files' consts differ: one warning" 61 "ce.cyr:3:10" "${C}include \"ce.cyr\"\n$FC"
row F8 "a computed var over its file's enum constant, another file's const below" no "error:ef.cyr:4:8: variable 'ZQ' shadows an enum constant (rename the variable)" 'include "ef.cyr"\ninclude "c.cyr"\nsyscall(60, 0);\n'
row F9 "a var of its file's enum constant's value, another file's const below" 37 "c.cyr:1:7" 'include "ev.cyr"\ninclude "c.cyr"\nsyscall(60, us_ZQ * 10 + ZQ);\n'

echo "V. a variant with a constructor"
AL='var heap: i64[8];\nfn alloc(n): i64 { return &heap; }\n'
row V1 "a payload variant" 42 4:7 "${AL}enum E { ZQ(v) = 3; }\n${C}var p = ZQ(5);\nsyscall(60, load64(p) * 10 + load64(p + 8) + ZQ);\n"
row V2 "a : stack variant" 42 2:7 "enum E: stack { ZQ(v) = 3; }\n${C}var t, v = ZQ(5);\nsyscall(60, t * 10 + v + ZQ);\n"
row V3 "a : union variant" 59 2:7 "enum E: union { ZQ(i64); ZR(); }\n${C}fn f(e: E): i64 { match e { ZQ(x) => { return x; } ZR() => { return 2; } } return 9; }\nfn m(): i64 { var a: E = ZQ(5); var b: E = ZR(); return f(a) * 10 + f(b); }\nsyscall(60, m() + ZQ);\n"
row V4 "an arm that calls it" no "4:7|error:<source>:6:1: a match arm names a variant, and \`ZQ(v)\` calls its constructor - write \`E.ZQ =>\`; a box b has its tag at load64(b) and its payload from load64(b + 8)" "${AL}enum E { ZQ(v) = 3; ZR = 4; }\n${C}fn f(x): i64 { match x {\nZQ(v) => { return v; } _ => { return 3; } } return 9; }\nsyscall(60, f(7));\n"
row V5 "a field of its call, above the enum" no "error:<source>:3:17: cannot take a field of the result of 'ZQ': it does not return a struct|5:7" "${AL}fn g(): i64 { ZQ(5).n += 1; return 0; }\nenum E { ZQ(v) = 3; }\n${C}syscall(60, g());\n"
row V6 "an arm counts for its enum by the qualified name" 12 2:7 "enum E { ZQ = 3; ZR = 4; }\n${C}fn f(x): i64 { match x { E.ZQ => { return 1; } ZR => { return 2; } } return 9; }\nsyscall(60, f(3) * 10 + f(4));\n"
row V7 "an arm that calls it, under a later var" no "4:8|error:<source>:6:1: a match arm names a variant, and \`ZQ(v)\` calls its constructor - write \`E.ZQ =>\`; a box b has its tag at load64(b) and its payload from load64(b + 8)" "${AL}enum E { ZQ(v) = 3; ZR = 4; }\nvar ZQ = 7;\nfn f(x): i64 { match x {\nZQ(v) => { return v; } _ => { return 3; } } return 9; }\nsyscall(60, f(7));\n"
row V8 "a field of its call above the enum, under a later var" no "error:<source>:3:17: cannot take a field of the result of 'ZQ': it does not return a struct|5:8" "${AL}fn g(): i64 { ZQ(5).n += 1; return 0; }\nenum E { ZQ(v) = 3; }\nvar ZQ = 7;\nsyscall(60, g());\n"

echo "A. where the const stands, and what it says"
row A1 "after the first statement" 7 4:7 "${E}var a = 1;\na = 2;\n$C$Z"
row A2 "a deprecated const" 7 "2:26|warning:<source>:3:13: 'ZQ' is deprecated: old" "$E#deprecated(\"old\") $C$Z"
row A3 "a fn's own const is neither" 73 - "${E}fn f(): i64 { const ZQ = 7; return ZQ; }\nsyscall(60, f() * 10 + ZQ);\n"
row A4 "a const over an enum constant, its value from an enum below" 7 3:7 "${E}enum F { FA = 1; }\nconst ZQ = FA + 6;\n$Z"
row A5 "an enum constant over a const, its value from an enum below" 3 2:10 "const ZQ = FA + 6;\n${E}enum F { FA = 1; }\n$Z"
row A6 "a refused const says its own error alone" no "error:<source>:2:12: unknown name 'NOPE' in a const context" "${E}const ZQ = NOPE;\n$Z"
row A7 "a const over an enum constant names itself, not the enum's" no "error:<source>:2:15: const 'ZQ' is defined in terms of itself" "${E}const ZQ = ZQ + 4;\n$Z"
row A8 "a const under an enum constant reads the enum's in its own value" 73 2:10 "const ZQ = ZQ + 4;\n${E}const Y = ZQ + 4;\nsyscall(60, Y * 10 + ZQ);\n"

echo "X. pass 1 reads an enum value, an array's size and a field's in source order"
row X1 "above the enum the name is the const" 73 3:10 "${C}enum D { DD = ZQ; }\n${E}syscall(60, DD * 10 + ZQ);\n"
row X2 "... and in a const such a value reads" 73 4:10 "const Y = ZQ;\n${C}enum D { DD = Y; }\n${E}syscall(60, Y * 10 + ZQ);\n"
row X3 "a struct field's array size" 56 3:10 "${C}struct A { a: i64[ZQ]; }\n${E}syscall(60, sizeof(A));\n"
row X4 "a union field's array size" 56 3:10 "${C}union A { a: i64[ZQ]; b: i64; }\n${E}syscall(60, sizeof(A));\n"
row X5 "a top-level array's size" 7 3:10 "${C}var a: i64[ZQ] = { 1, 2, 3, 4, 5, 6, 7 };\n${E}syscall(60, a[6]);\n"

if [ "$GATE_ROWS" -lt 400 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 400)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: the last of an enum constant and a const of one name is its value for every read, warned about once, at the later name$DRV_NOTYET_SAID"
