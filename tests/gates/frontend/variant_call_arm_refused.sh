#!/bin/sh
# tests/gates/frontend/variant_call_arm_refused.sh — 6.7.23
#
# A `match` ARM NAMES ITS VARIANT, IT DOES NOT CALL IT (the user's D14, 2026-12-19). `Rect(w, h) =>` called the constructor:
# over a boxed enum the arm never matched (a new box's address against the tag), over a `: stack` one it matched and left
# the names as they were. A refusal is ONE error line at the arm, with the arm to write, no warning, no binary.
#
#   A   refused: a boxed variant's arm with names in scope (A1, the filed probe) and not (A2), with a literal, with no
#       arguments, payload-less; a `: stack` one (A6 the filed probe, A7 - A9) and lib/result.cyr's; `(V(x))`, `E.V(x)`, a
#       `: stack` `E.None()`; with the enum below the match; in a closure, nested, at top level; a plain member's `A(x)`;
#       the names used as a struct or in a closure add nothing; each arm is its own error, and so is what follows
#   K   runs: a `: stack` enum's `None() =>`, in parentheses, above its enum; a plain fn's call, one that shares a plain
#       member's name, a method's, one on a variable that shares an enum's name; a constructor inside a larger arm value;
#       the arms to write
#
#   C   an arm is counted by what it names, however it is written: every variant there, in parentheses (C1), through its
#       enum (C2), both (C3), is no "non-exhaustive match"; one missing is (C5, C6), a second arm for one is a duplicate
#       (C7, C8), two enums are mixed (C9); an expression that opens with a variant (C4, C10) and a local that hides one
#       (C11) name none
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: arm_called src/frontend/parse/switch.cyr _mva_refused "if (_mva_shape(S) == 0) {" => "if (0 == 0) {" -> "A1 "
# mutant: names_left_undefined src/frontend/parse/switch.cyr PARSE_MATCH "_mva_bind(S);" => "" -> "A2 "
# mutant: names_not_marked src/frontend/parse/switch.cyr _mva_bind "_ann_refd_mark(S, noff);" => "" -> "A18 "
# mutant: parenthesised_called src/frontend/parse/switch.cyr _mva_shape "while (TOKTYP(S, i) == 10) { i = i + 1; k = k + 1; }" => "" -> "A10 "
# mutant: qualified_unread src/frontend/parse/switch.cyr _mva_shape "if (TOKTYP(S, i + 1) == 41) {" => "if (0 == 1) {" -> "A11 "
# mutant: stack_advice_lost src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "_var_ctor_set(vcnt, ck + is_stack_enum * 4);" => "_var_ctor_set(vcnt, ck);" -> "A6 "
# mutant: constructor_assumed src/frontend/parse/switch.cyr _mva_err "if (ctor == 0 || ctor == 4) {" => "if (0 == 1) {" -> "A17 "
# mutant: stack_nullary_refused src/frontend/parse/switch.cyr _mva_refused "if (_var_ctor_get(vi) == 5) { vi = 0 - 1; }" => "" -> "K1 "
# mutant: payload_assumed src/frontend/parse/types/enum.cyr PARSE_ENUM_DEF "if (ctor_arity == 0) { ck = 1; }" => "" -> "A5 "
# mutant: own_fn_refused src/frontend/parse/switch.cyr _mva_refused "if (_var_ctor_get(vi) < 8) { vi = 0 - 1; }" => "" -> "K5 "
# mutant: variable_taken_for_enum src/frontend/parse/switch.cyr _mva_vi "if (FINDLOCAL(S, en) >= 0) { return 0 - 1; }" => "" -> "K7 "
# mutant: larger_value_refused src/frontend/parse/switch.cyr _mva_shape "    if (TOKTYP(S, i) != 4) { return 0; }\n    if (TOKTYP(S, i + 1) != 20) { return 0; }\n" => "" -> "K11 "
# mutant: first_token_counted src/frontend/parse/switch.cyr _mva_arm "if (_mva_shape(S) == 0) { return 0 - 1; }" => "if (_mva_shape(S) == 0) { if (TOKTYP(S, GTI(S)) != 2) { return 0 - 1; } _mva_v = _mva_q; }" -> "C4 "
# mutant: hiding_local_counted src/frontend/parse/switch.cyr _mva_arm "if (FINDLOCAL(S, noff) >= 0) { return 0 - 1; }" => "" -> "C11 "
# mutant: enum_path_uncounted src/frontend/parse/switch.cyr _mva_vi "return _enum_variant_in(S, en, vn);" => "return 0 - 1;" -> "C3 "
set -u
G=variant_call_arm_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
LEGS="x86_64"
for d in $(drivers sample=yes); do   # aarch64 and cx
    drv_cc "$d" "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    ln -s "$T/$d" "$T/cc_${d#main_}"
    LEGS="$LEGS ${d#main_}"
done
LEGS="$LEGS pe"
if ! timeout 120 "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> /dev/null || [ ! -s "$T/cxvm" ]; then echo "FAIL: $G: programs/cxvm.cyr did not build"; exit 1; fi
chmod +x "$T/cxvm"
SKIPS=0
QEMU=1
command -v qemu-aarch64 > /dev/null 2>&1 || { QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 not installed); their programs are compiled"; }

build() {   # <leg> <file>
    rc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
        *)       timeout 60 "$T/cc_$1" < "$2.cyr" > "$2.$1" 2> "$2.err" || rc=$? ;;
    esac
    got=$(grep -aE '^(error|warning)' "$2.err" || true)
}
# refused <row> <what> <every error and warning line, \n between> <source>: those lines alone and no binary, from each.
refused() {
    printf '%b' "$4" > "$T/$1.cyr"
    printf '%b' "$3" > "$T/$1.want"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -eq 0 ]; then bad "$1 ($leg): $2: BUILT"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 ($leg): $2: refused, with a binary"
        elif [ "$got" != "$(cat "$T/$1.want")" ]; then bad "$1 ($leg): $2: $(echo "$got" | head -3 | tr '\n' '|')"
        else ok "$1 ($leg): $2"; fi
    done
}
# runs <row> <what> <source>: no error and no warning from each compiler, and exit 9.
runs() {
    printf '%b' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ -n "$got" ]; then bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=9 ;;   # compiled only: tests/tcyr/ runs on real Windows
        esac
        if [ "$x" -eq 9 ]; then ok "$1 ($leg): $2"; else bad "$1 ($leg): $2: exit $x, want 9"; fi
    done
}
# arm <line:col> <the arm's value> <the arm to write> [b|s|p]: the line; a box's, a `: stack` payload's, a plain member's.
arm() {
    how="calls its constructor"; tail=""
    case ${4:-} in
        b) tail="; a box b has its tag at load64(b) and its payload from load64(b + 8)" ;;
        s) tail="; the payload is v of \`var t, v = ..;\`" ;;
        p) how="is a call" ;;
    esac
    printf '%s' "error:<source>:$1: a match arm names a variant, and \`$2\` $how - write \`$3 =>\`$tail"
}

echo "A. an arm that calls its variant"
B='include "lib/alloc.cyr"\nenum Sh { Rect(w, h); Circ(r); Nil(); Big; }\n'
O='enum Op: stack { None(); Pt(x); Qt(y); }\n'
M='fn main(): i64 { alloc_init(); var b = Circ(3); match load64(b) {\n'
D='\n_ => { return 9; } } return 0; }\n'
N='fn main(): i64 { var t, v = Pt(7); match t { None => { return 1; } Qt => { return 2; }\n'
refused A1 "the filed box, its names in scope" "$(arm 4:1 'Rect(w, h)' Rect b)" "${B}fn main(): i64 { alloc_init(); var w = 1; var h = 2; var b = Rect(3, 4); match load64(b) {\nRect(w, h) => { return w; }${D}"
refused A2 "... and not" "$(arm 4:1 'Rect(w, h)' Rect b)" "${B}${M}Rect(w, h) => { return w * h; }${D}"
refused A3 "a literal" "$(arm 4:1 'Circ(3)' Circ b)" "${B}${M}Circ(3) => { return 1; }${D}"
refused A4 "a payload variant with no arguments" "$(arm 4:1 'Circ()' Circ b)" "${B}${M}Circ() => { return 1; }${D}"
refused A5 "a box's payload-less variant" "$(arm 4:1 'Nil()' Nil)" "${B}${M}Nil() => { return 1; }${D}"
refused A6 "the filed : stack one, its name in scope" "$(arm 3:1 'Pt(x)' Pt s)" "${O}fn main(): i64 { var x = 5; var t, v = Pt(7); match t { None => { return 1; } Qt => { return 2; }\nPt(x) => { return x; } } return 0; }\n"
refused A7 "... and not" "$(arm 3:1 'Pt(x)' Pt s)" "${O}${N}Pt(x) => { return x; } } return 0; }\n"
refused A8 "... a literal that compared the tag alone" "$(arm 3:1 'Pt(8)' Pt s)" "${O}${N}Pt(8) => { return 5; } } return 0; }\n"
refused A9 "... a payload-less one given a name" "$(arm 3:1 'None(x)' None)" "${O}fn main(): i64 { var t, v = Pt(7); match t { Pt => { return 1; } Qt => { return 2; }\nNone(x) => { return x; } } return 0; }\n"
refused A10 "in parentheses" "$(arm 4:3 'Circ(r)' Circ b)" "${B}${M}((Circ(r))) => { return r; }${D}"
refused A11 "named through its enum" "$(arm 4:1 'Sh.Circ(r)' Sh.Circ b)" "${B}${M}Sh.Circ(r) => { return r; }${D}"
refused A12 "... a : stack enum's payload-less one" "$(arm 3:1 'Op.None()' Op.None)" "${O}fn main(): i64 { var t = None(); match t {\nOp.None() => { return 1; }${D}"
refused A13 "the enum declared below" "$(arm 3:1 'Circ(r)' Circ b)" "include \"lib/alloc.cyr\"\nfn f(b): i64 { match load64(b) {\nCirc(r) => { return r; }${D}enum Sh { Circ(r); Nil(); }\nfn main(): i64 { alloc_init(); return f(Circ(3)); }\n"
refused A14 "in a closure" "$(arm 4:1 'Circ(r)' Circ b)" "${B}fn main(): i64 { alloc_init(); var b = Circ(3); var f = |k| { match load64(b) {\nCirc(r) => { return r + k; }\n_ => { return 9; } } return 0; }; return callptr(f, 1); }\n"
refused A15 "nested in an arm" "$(arm 5:1 'Circ(r)' Circ b)" "${B}${M}Circ => { match load64(b) {\nCirc(r) => { return r; }\n_ => { return 8; } } }${D}"
refused A16 "at top level" "$(arm 4:1 'Circ(r)' Circ b)" "${B}alloc_init(); var b = Circ(3); var x = 1; match load64(b) {\nCirc(r) => { x = r; }\n_ => { x = 9; } }\nsyscall(60, x);\n"
refused A17 "a plain member" "$(arm 3:1 'A(x)' A p)" "enum K { A; C; }\nfn main(): i64 { match 1 {\nA(x) => { return x; }${D}"
refused A18 "its name's field stored, read in a closure" "$(arm 4:1 'Circ(r)' Circ b)" "${B}${M}Circ(r) => { r.x = 1; var f = |k| k + r; return f; }${D}"
refused A19 "two arms and the next statement" "$(arm 4:1 'Circ(r)' Circ b)\n$(arm 5:1 'Rect(w, h)' Rect b)\nerror:<source>:6:34: undefined variable 'zz' (missing include or enum?)" "${B}${M}Circ(r) => { return r; }\nRect(w, h) => { return w; }\n_ => { return 9; } } var z = 1 + zz; return 0; }\n"
refused A20 "lib/result.cyr's" "$(arm 3:1 'Ok(v)' Ok s)\n$(arm 4:1 'Err(e)' Err s)" "include \"lib/result.cyr\"\nfn main(): i64 { var t, v = Ok(4); match t {\nOk(v) => { return v; }\nErr(e) => { return e; } } return 0; }\n"
refused A21 "a space and a # for arguments" "$(arm 4:1 "Rect(' ', '#')" Rect b)" "${B}${M}Rect(' ', '#') => { return 1; }${D}"

echo "K. what stays an arm"
runs K1 "a : stack enum's None()" "${O}fn main(): i64 { var t = None(); match t { None() => { return 9; } Pt => { return 5; } Qt => { return 2; } } return 0; }\n"
runs K2 "... in parentheses, beside _" "${O}fn main(): i64 { var t = None(); match t { (None()) => { return 9; } _ => { return 5; } } return 0; }\n"
runs K3 "... above its enum" "fn f(t): i64 { match t { None() => { return 9; } Pt => { return 5; } } return 0; }\nenum Op: stack { None(); Pt(x); }\nfn main(): i64 { return f(None()); }\n"
runs K4 "a plain fn's call" "fn dbl(x): i64 { return x * 2; }\nfn main(): i64 { var a = 4; match 8 { dbl(a) => { return 9; } _ => { return 1; } } return 0; }\n"
runs K5 "... of a fn that shares a plain member's name" "enum K { A; C; }\nfn A(x): i64 { return x * 2; }\nfn main(): i64 { match 8 { A(4) => { return 9; } _ => { return 1; } } return 0; }\n"
runs K6 "a method's" "struct Q { x; y; }\nfn Q_tw(self: *Q, k): i64 { return self.x * k; }\nfn main(): i64 { var q: Q; q.x = 4; match 8 { q.tw(2) => { return 9; } _ => { return 1; } } return 0; }\n"
runs K7 "... on a variable that shares the enum's name" "${O}struct Q { x; y; }\nfn Q_Pt(self: *Q, k): i64 { return self.x * k; }\nfn main(): i64 { var Op: Q; Op.x = 4; match 8 { Op.Pt(2) => { return 9; } _ => { return 1; } } return 0; }\n"
runs K8 "a constructor in a larger value" "${B}${M}load64(Circ(4)) => { return 9; }\n_ => { return 1; } } return 0; }\n"
runs K9 "the arms to write, over a box" "${B}${M}Rect => { return 1; }\nCirc => { return 6 + load64(b + 8); }\nNil => { return 2; }\nBig => { return 3; } } return 0; }\n"
runs K10 "... and over a pair" "${O}${N}Pt => { return v + 2; } } return 0; }\n"
runs K11 "a value that opens with a constructor and goes on" "${O}fn main(): i64 { var t, v = Pt(7); match t { Pt(7) + 0 => { return 9; } _ => { return 1; } } return 0; }\n"

echo "C. the variants an arm covers"
# warns <row> <what> <the warning line; none: ''> <source>: builds with that warning alone, from each compiler, and exits 9.
warns() {
    printf '%b' "$4" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ "$got" != "$3" ]; then bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -2 | tr '\n' '|')"; continue; fi
        chmod +x "$T/$1.$leg"
        x=0
        case $leg in
            x86_64)  timeout 20 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            aarch64) if [ "$QEMU" -eq 0 ]; then SKIPS=$((SKIPS + 1)); continue; fi
                     timeout 60 qemu-aarch64 "$T/$1.$leg" > /dev/null 2>&1 < /dev/null || x=$? ;;
            cx)      timeout 60 "$T/cxvm" < "$T/$1.$leg" > /dev/null 2>&1 || x=$? ;;
            pe)      x=9 ;;
        esac
        if [ "$x" -eq 9 ]; then ok "$1 ($leg): $2"; else bad "$1 ($leg): $2: exit $x, want 9"; fi
    done
}
miss() { printf '%s' "warning:<source>:3: non-exhaustive match over enum 'E' — covers $1 of 3 variants; add \`_ =>\` to opt out"; }
E='enum E { A; B; C; }\nenum F { X; Y; }\nfn f(t): i64 { match t {\n'
Z='} return 0; }\nfn main(): i64 { return f(1); }\n'
warns C1 "every variant, two in parentheses" "" "${E}(A) => { return 1; } ((B)) => { return 9; } C => { return 3; } ${Z}"
warns C2 "every variant through the enum" "" "${E}E.A => { return 1; } E.B => { return 9; } E.C => { return 3; } ${Z}"
warns C3 "one through it, two bare" "" "${E}E.A => { return 1; } B => { return 9; } C => { return 3; } ${Z}"
warns C4 "expressions name no variant" "" "${E}A + 0 => { return 1; } 1 => { return 9; } ${Z}"
warns C5 "one missing, through the enum" "$(miss 2)" "${E}E.A => { return 1; } E.B => { return 9; } ${Z}"
warns C6 "one missing, in parentheses" "$(miss 2)" "${E}(A) => { return 1; } (B) => { return 9; } ${Z}"
warns C7 "a second arm through the enum" "warning:<source>:4:39: duplicate match arm 'A'" "${E}A => { return 1; } B => { return 9; } E.A => { return 3; } C => { return 4; } ${Z}"
warns C8 "... in parentheses" "warning:<source>:4:39: duplicate match arm 'A'" "${E}A => { return 1; } B => { return 9; } (A) => { return 3; } C => { return 4; } ${Z}"
warns C9 "two enums, through each" "warning:<source>:3: match arms span multiple enums (exhaustive-coverage check skipped)" "${E}E.A => { return 8; } F.Y => { return 9; } ${Z}"
warns C10 "an expression is no cover for the variant it opens with" "$(miss 2)" "${E}A + 5 => { return 8; } B => { return 9; } C => { return 3; } ${Z}"
warns C11 "a local that hides a variant" "" "enum E { A; B; C; }\nfn f(t): i64 { var A = 1; match t { A => { return 9; } } return 0; }\nfn main(): i64 { return f(1); }\n"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((168 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
if [ "$SKIPS" -gt 0 ]; then echo "SKIP: $G — $SKIPS run(s) of the aarch64 leg could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: an arm that calls its variant is one error with the arm to write, what stays an arm matches, and each is counted by what it names"
