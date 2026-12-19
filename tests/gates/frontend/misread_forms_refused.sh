#!/bin/sh
# tests/gates/frontend/misread_forms_refused.sh — 6.7.22
#
# FORMS THE PARSER TOOK FOR ANOTHER, each compiled with no message (the user's decisions f1, f2, f3 and f5, 2026-12-18). A
# refusal is ONE error line at its place, no warning, no binary; what stays valid runs and gives the value it gave.
#
#   F   f1: `for x in a` over a fixed array, whose first bytes were read as a vec's header (a crash): a local, a static, a
#       global, a bare and a `stack` one, every element kind, `(a)`, `&a`, `(&a)`, a capture, a generic's array (once), one
#       with no vec.cyr in the program, an `#inline` body; its loop variable adds nothing (F9) and the statement after it
#       reports its own error (F15); an array field keeps its message (F16)
#       runs: a vec in a local, a global, a parameter, a field, a call's result, a `*T`, a one-word buffer (fn, top level,
#       capture); a local that shadows a global array; a range from an array's first word
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
# L rows are the same refusals under --syntax-only (`cyrius lint`); LS1 is silent there: an unknown call's result took the
# type of its last argument, so `o.m(1.5) + 1` with `o` a sibling's struct was warned of as f64 arithmetic.
#
# mutant: array_walked src/frontend/parse/ctrl.cyr _for_in_arr "if (_fixed_arr(S, TOKVAL(S, nt)) == 0) { return 0; }" => "if (0 == 0) { return 0; }" -> "F1 "
# mutant: address_walked src/frontend/parse/ctrl.cyr _for_in_arr "if (TOKTYP(S, nt) == 27) {" => "if (0 == 1) {" -> "F6 "
# mutant: capture_walked src/frontend/parse/ctrl.cyr _fixed_arr "return _fixed_arr_n(S, 2, ix, noff);" => "return 0;" -> "F10 "
# mutant: loop_variable_said src/frontend/parse/ctrl.cyr _for_in_arr "_ann_refd_mark(S, xoff);" => "" -> "F9 "
# mutant: vec_calls_kept src/frontend/parse/ctrl.cyr _for_in_vcall "if (bad == 1) { EMOVI(S, 0); return 0; }" => "" -> "F12 "
# mutant: unknown_call_is_float src/frontend/parse/decl/array.cyr _synonly_args "SESTYPE(S, 0);" => "" -> "LS1 "
# mutant: one_word_refused src/frontend/parse/ctrl.cyr _for_in_arr "if (_fa_n <= 1) { return 0; }" => "" -> "FV7 "
set -u
G=misread_forms_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
LEGS="x86_64 aarch64 cx pe"
for p in "main_aarch64 cc_aarch64" "main_cx cc_cx"; do
    set -- $p
    if ! timeout 120 "$CC" < "src/$1.cyr" > "$T/$2" 2> /dev/null || [ ! -s "$T/$2" ]; then echo "FAIL: $G: src/$1.cyr did not build"; exit 1; fi
done
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cc_aarch64" "$T/cc_cx" "$T/cxvm"
SKIPS=0
QEMU=1
command -v qemu-aarch64 > /dev/null 2>&1 || { QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 not installed); their programs are compiled"; }

build() {   # <leg> <file> [flag]
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" ${3:-} < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        *)       timeout 60 "$T/cc_$1" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
    esac
    got=$(grep -aE '^(error|warning)' "$2.err" || true)
}
# refused <row> <line:col> <message> <what> <source>: that line alone and no binary, from each compiler.
refused() {
    printf '%b' "$5" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -eq 0 ]; then bad "$1 ($leg): $4: BUILT"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $4: refused, with a binary"
        elif [ "$got" != "error:<source>:$2: $3" ]; then bad "$1 ($leg): $4: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $4"; fi
    done
}
# linted <row> <line:col> <message> <what> <source>: the same line from --syntax-only.
linted() {
    printf '%b' "$5" > "$T/$1.cyr"
    build x86_64 "$T/$1" --syntax-only
    if [ "$rc" -ne 0 ] && [ "$got" = "error:<source>:$2: $3" ]; then ok "$1 (--syntax-only): $4"
    else bad "$1 (--syntax-only): $4: rc $rc $(echo "$got" | head -3 | tr '\n' '|')"; fi
}
# silent <row> <what> <source>: --syntax-only says nothing and exits 0.
silent() {
    printf '%b' "$3" > "$T/$1.cyr"
    build x86_64 "$T/$1" --syntax-only
    if [ "$rc" -eq 0 ] && [ -z "$got" ]; then ok "$1 (--syntax-only): $2"; else bad "$1 (--syntax-only): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; fi
}
# lines <row> <what> <every error and warning line, \n between> <source>
lines() {
    printf '%b' "$4" > "$T/$1.cyr"
    build x86_64 "$T/$1"
    if [ "$rc" -ne 0 ] && [ "$got" = "$(printf '%b' "$3")" ]; then ok "$1: $2"; else bad "$1: $2: rc $rc $(echo "$got" | tr '\n' '|')"; fi
}
# runs <row> <exit> <what> <source>: compiles with no error from each compiler and gives that exit status.
runs() {
    printf '%b' "$4" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 ($leg): $3: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=$2 ;;   # compiled only: tests/tcyr/ runs on real Windows
        esac
        if [ "$x" -eq "$2" ]; then ok "$1 ($leg): $3"; else bad "$1 ($leg): $3: exit $x, want $2"; fi
    done
}

echo "F. for .. in over a fixed array"
V='include "lib/alloc.cyr"\ninclude "lib/vec.cyr"\n'
VH='fn mkv(): i64 { alloc_init(); var v = vec_new(); vec_push(v, 4); vec_push(v, 5); return v; }\n'
arr() { printf '%s' "\`for .. in\` walks a range or a vec, and '$1' is a fixed array - $2"; }
A3=$(arr a 'write `for i in 0..3 { .. a[i] .. }`')
AS=$(arr a 'write `for i in 0..3 { .. &a + i * sizeof(T) .. }`')
AB=$(arr a 'declare it `var a: T[N]` and write `for i in 0..N { .. a[i] .. }`')
refused F1 7:14 "$A3" "the filed program" "${V}fn main(): i64 {\n    alloc_init();\n    var a: i64[3];\n    a[0] = 1; a[1] = 2; a[2] = 3; var n = 0;\n    for x in a { n += x; }\n    return n;\n}\n"
refused F2 5:10 "$A3" "a global, at top level" "${V}var a: u8[3] = { 1, 2, 3 };\nvar n = 0;\nfor x in a { n += x; }\nsyscall(60, n);\n"
refused F3 3:38 "$AB" "a bare one" "${V}fn main(): i64 { var a[24]; for x in a { } return 0; }\n"
refused F4 3:44 "$AB" "a stack one" "${V}fn main(): i64 { stack var a[24]; for x in a { } return 0; }\n"
refused F5 3:43 "$A3" "in parentheses" "${V}fn main(): i64 { var a: f32[3]; for x in (a) { } return 0; }\n"
refused F6 3:42 "$A3" "its address" "${V}fn main(): i64 { var a: f64[3]; for x in &a { } return 0; }\n"
refused F7 3:44 "$A3" "its address in parentheses" "${V}fn main(): i64 { var a: bool[3]; for x in (&a) { } return 0; }\n"
refused F8 3:43 "$AS" "pointers" "${V}fn main(): i64 { var a: *i64[3]; for x in a { } return 0; }\n"
refused F9 2:52 "$AS" "structs, the loop variable's fields read and stored" "struct Pt { x; y; }\nfn main(): i64 { var a: Pt[3]; var n = 0; for p in a { n += p.x; p.y = n; } return n; }\n"
refused F10 3:67 "$A3" "a capture" "${V}fn main(): i64 { var a: i64[3]; var f = |k| { var n = k; for x in a { n += x; } return n; }; return callptr(f, 1); }\n"
refused F11 3:55 "$A3" "a generic's, three instances" "${V}fn g<T>(t: T): i64 { var a: T[3]; var n = 0; for x in a { n += 1; } return n; }\nfn main(): i64 { return g<i32>(1) + g<f32>(2) + g(3); }\n"
refused F12 1:42 "$A3" "no vec.cyr in the program" "fn main(): i64 { var a: i64[3]; for x in a { } return 0; }\n"
refused F13 3:78 "$AS" "u128s, the second of two statements" "${V}fn main(): i64 { var b: i64[2]; b[0] = 1; var a: u128[3]; b[1] = 2; for x in a { } return 0; }\n"
refused F14 3:43 "$A3" "named as its loop variable" "${V}fn main(): i64 { var a: i64[3];  for a in a { } return 0; }\n"
lines F15 "the next statement's own error, and the body's" "error:<source>:3:42: $A3\nerror:<source>:3:46: undefined variable 'y'\nerror:<source>:3:63: undefined variable 'zz' (missing include or enum?)" "${V}fn main(): i64 { var a: i64[3]; for x in a { y = 1; } var q = zz; return 0; }\n"
refused F16 4:51 "array field 'w' used as a value - subscript an element, or copy it whole into a field of the same T[N]" "an array field keeps its message" "${V}struct S { w: i64[3]; }\nfn main(): i64 { var s: S; s.w[0] = 1; for x in s.w { } return 0; }\n"
linted LF1 3:42 "$A3" "a local" "${V}fn main(): i64 { var a: i64[3]; for x in a { } return 0; }\n"
linted LF2 4:28 "$AB" "a global's address" "${V}var a[3];\nfn main(): i64 { for x in  &a { } return 0; }\n"
runs FV1 45 "a vec in a local, in order" "${V}${VH}fn main(): i64 { var v = mkv(); var n = 0; for x in v { n = n * 10 + x; } return n; }\n"
runs FV2 45 "a global, at top level" "${V}${VH}var v = mkv();\nvar n = 0;\nfor x in v { n = n * 10 + x; }\nsyscall(60, n);\n"
runs FV3 99 "a parameter and a call's result" "${V}${VH}fn f(v): i64 { var n = 0; for x in v { n += x; } return n; }\nfn main(): i64 { var n = f(mkv()) * 10; for x in (mkv()) { n += x; } return n; }\n"
runs FV4 9 "a field" "${V}${VH}struct S { k; v; }\nfn main(): i64 { var s: S; s.v = mkv(); var n = 0; for x in s.v { n += x; } return n; }\n"
runs FV5 9 "a *T" "${V}${VH}fn f(p: *i64): i64 { var n = 0; for x in p { n += x; } return n; }\nfn main(): i64 { return f(mkv()); }\n"
runs FV6 9 "a local over a global array of its name" "${V}${VH}var v: i64[3];\nfn main(): i64 { var v = mkv(); var n = 0; for x in v { n += x; } return n; }\n"
runs FV7 9 "a one-word buffer that holds a vec's address" "${V}${VH}fn main(): i64 { var v[8]; store64(&v, mkv()); var n = 0; for x in v { n += x; } return n; }\n"
runs FV8 18 "... a top-level one, and a capture" "${V}${VH}var v[1];\nfn main(): i64 { store64(&v, mkv()); var w[8]; store64(&w, mkv()); var n = 0; for x in v { n += x; } var f = |k| { var m = k; for x in w { m += x; } return m; }; return callptr(f, n); }\n"
runs FV9 7 "a range from an array's first word" "fn main(): i64 { var a: i64[3]; a[0] = 3; var n = 0; for x in a..5 { n += x; } return n; }\n"

echo "S. a float subscript"
silent LS1 "a sibling's method called with a float gives no float: lint warned of f64 arithmetic" "fn f(o: T9): i64 { var n = o.m(1.5) + 1; return n + o.k.m(2, 1.5) * 3; }\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((100 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: a fixed array in for .. in is one error at its place on four compilers, and every vec still walks"
