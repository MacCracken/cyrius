#!/bin/sh
# tests/gates/frontend/struct_operand_refused.sh — 6.7.23
#
# THE RIGHT OPERAND OF AN OPERATOR ON A STRUCT: WHERE IT ENDS, AND WHAT IT MAY BE. The values are tests/tcyr/crossos/
# struct_operator_grouping.tcyr; here are the refusals, and one run per reader of the operand's end, so that a mutant of
# each has a row to turn red (issues/archived/2026-12-19-struct-operators-star-and-slash-group-to-the-right.md).
#
#   G   the operand of `*` and `/` is one factor and the chain goes on with the result, for each reader that asks where it
#       ends: the parse, the field's whole-operand record, a generic operator fn's binding, an inline enum's bare tag.
#       Through 6.7.22 `a / b / c` was `a / (b / c)`, and `q * q * 2.0` gave 2.0's bits to R_mul as its struct (139)
#   B   parentheses: `a + (b) * c` wraps the term's first factor, not the operand; `a + ((h.f))` wraps all of it, twice.
#       The first dropped `* c` or passed a word as an address, the second looked behind one pair only (139)
#   T   another struct than the operator fn's parameter is refused in any parentheses, as without: one error at the
#       operand, no binary, the next statement's own error still reported. `q + ((p))` and `q + (mkp())` compiled
#
# Every row runs on the x86_64, aarch64, cx and PE compilers; a program that runs does so on the first three (qemu, cxvm).
#
# mutant: operand_is_a_term src/frontend/parse/fn/call_agg.cyr _op_rhs "if (_op_fac(S, rb) == 1) { _fac_q(S); } else { PARSE_TERM(S); }" => "PARSE_TERM(S);" -> "G1 "
# mutant: slash_is_a_term src/frontend/parse/fn/call_agg.cyr _op_fac "t == 8 || t == 9 || t == 119" => "t == 8 || t == 119" -> "G1 "
# mutant: wrapping_star_is_a_term src/frontend/parse/fn/call_agg.cyr _op_fac "t == 8 || t == 9 || t == 119" => "t == 8 || t == 9" -> "G3 "
# mutant: field_ends_a_term src/frontend/parse/decl/field.cyr _fla_lit_end "_op_opd_cont(S, _fla_opd, PEEKT(S))" => "_op_term_cont(PEEKT(S))" -> "G4 "
# mutant: generic_binds_a_term src/frontend/parse/fn/def.cyr _opr_end "_op_opd_cont(S, rb, t)" => "_op_term_cont(t)" -> "G5 "
# mutant: tag_ends_a_term src/frontend/parse/types/enum_union.cyr _eu_whole "_op_opd_cont(S, _eu_opd, t)" => "_op_term_cont(t)" -> "G6 "
# mutant: wrap_of_the_first_factor src/frontend/parse/fn/call_agg.cyr _op_wrap "if (_op_opd_cont(S, rb, TOKTYP(S, _pw_end)) == 1) { return 0; }" => "" -> "B1 "
# mutant: wrap_of_one_pair src/frontend/parse/fn/call_agg.cyr _op_wrap "    return k;" => "    return 1;" -> "B3 "
# mutant: type_behind_one_pair src/frontend/parse/expr/term.cyr _op_in "    return k;" => "    return 1;" -> "T2 "
# mutant: type_unwrapped src/frontend/parse/expr/term.cyr _op_in "if (_pw_end != e) { return 0; }" => "return 0;" -> "T1 "
set -u
G=struct_operand_refused
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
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
# runs <row> <what> <source>: builds with no error or warning from each compiler, and exits 9.
runs() {
    printf '%b' "$3" > "$T/$1.cyr"
    for leg in $LEGS; do
        build "$leg" "$T/$1"
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$1.$leg" ] || [ -n "$got" ]; then
            bad "$1 ($leg): $2: rc $rc $(echo "$got" | head -3 | tr '\n' '|')"; continue
        fi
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

# F is 24 bytes, N 8; `mul` 3l + r, `div` 5l - r, `add` 2l + r: every grouping another number. R has a dot product.
F='struct F { v: i64; p: i64; q: i64; }\nstruct H { z: i64; f: F; }\nfn mk(v): F { var r: F; r.v = v; r.p = 0; r.q = 0; return r; }\nfn F_mul(l: F, r: F): F { return mk(l.v * 3 + r.v); }\nfn F_div(l: F, r: F): F { return mk(l.v * 5 - r.v); }\nfn F_add(l: F, r: F): F { return mk(l.v * 2 + r.v); }\n'
L='fn main(): i64 { var a = mk(1); var b = mk(10); var c = mk(100); var h: H; h.z = 7; h.f = b; var r: F;\n'
N='struct N { v: i64; }\nfn N_mul(l: N, r: N): N { var x: N; x.v = l.v * 3 + r.v; return x; }\nfn N_div(l: N, r: N): N { var x: N; x.v = l.v * 5 - r.v; return x; }\n'
X='}\nsyscall(60, main());\n'

echo "G. the right operand of * and / is one factor"
runs G1 "a / b / c is (a / b) / c" "${F}${L}r = a / b / c; return r.v + 134; $X"
runs G2 "q * q * 2.0, a dot product's f64" "struct R { a: f64; b: f64; }\nimpl R { fn mul(self, o: R): f64 { return self.a * o.a + self.b * o.b; } }\nfn main(): i64 { var q = R { 1.0, 1.0 }; var d: f64 = q * q * 2.0; return f64_to(d) + 5; $X"
runs G3 "*% is *" "${N}fn main(): i64 { var a = N { 1 }; var b = N { 10 }; var c = N { 100 }; var r = a *% b / c; return r.v + 44; $X"
runs G4 "a field in the middle" "${F}${L}r = a / h.f / c; return r.v + 134; $X"
runs G5 "a generic operator fn binds the operand alone" "${F}struct V { v: i64; }\nfn V_mul<T>(a: V, b: T): V { var r: V; r.v = a.v * 100 + sizeof(T); return r; }\nfn main(): i64 { var v = V { 1 }; var f = mk(1); var n = V { 1 }; var r = v * f * n; return r.v - 12399; $X"
G6S='enum E: union { V(i64); W(); }\nfn E_mul(a: E, b: E): E { return a; }\nfn main(): i64 { var e: E = V(1); var d: E = e * W * e; return d.tag; '
refused G6 "an inline enum's bare tag before the next *" "error:<source>:3:50: 'W' alone is a tag, not a value of 'E' - write \`W()\`" "${G6S}$X"
runs G7 "a + b * c keeps its precedence" "${F}${L}r = a + b * c; return r.v - 123; $X"

echo "B. parentheses: the first factor's, and the whole operand's"
D='struct D { v: i64; p: i64; }\nfn D_mul(l: D, r: D): D { var x: D; x.v = l.v * 3 + r.v; x.p = 0; return x; }\nfn D_add(l: D, r: D): D { var x: D; x.v = l.v * 2 + r.v; x.p = 0; return x; }\n'
runs B1 "a + (b) * c of 16 bytes: the product is the operand" "${D}fn main(): i64 { var a = D { 1, 0 }; var b = D { 10, 0 }; var c = D { 100, 0 }; var r = a + (b) * c; return r.v - 123; $X"
runs B2 "a + (h.f) * c" "${F}${L}r = a + (h.f) * c; return r.v - 123; $X"
runs B3 "a + ((h.f))" "${F}${L}r = a + ((h.f)); return r.v - 3; $X"
runs B4 "a / ((h.f)) / ((c))" "${F}${L}r = a / ((h.f)) / ((c)); return r.v + 134; $X"

Q='struct Q { a: i64; b: i64; }\nstruct P { a: i64; }\nfn Q_add(a: Q, b: Q): i64 { return a.a + b.b; }\nfn Q_mul(a: Q, b: Q): i64 { return a.a + b.b; }\nfn mkp(): P { var r: P; r.a = 5; return r; }\n'
M='fn main(): i64 { var q = Q { 1, 8 }; var p = P { 3 };\n'
diff() { printf '%s' "error:<source>:$1: cannot pass '$2' to a parameter of a different struct type in a call to '$3'"; }
echo "T. another struct, in parentheses"
refused T1 "q + (p)" "$(diff 7:12 p Q_add)" "${Q}${M}return q + (p); $X"
refused T2 "q + ((p))" "$(diff 7:12 p Q_add)" "${Q}${M}return q + ((p)); $X"
refused T3 "q + (mkp())" "$(diff 7:12 mkp Q_add)" "${Q}${M}return q + (mkp()); $X"
refused T4 "q * ((mkp())) * 2" "$(diff 7:12 mkp Q_mul)" "${Q}${M}return q * ((mkp())) * 2; $X"
refused T5 "... and the next statement's own error" "$(diff 7:11 p Q_add)\nerror:<source>:8:8: undefined variable 'zz' (missing include or enum?)" "${Q}${M}q.a = q + ((p));\nreturn zz; $X"
runs T6 "q + ((q)) is that struct" "${Q}${M}return q + ((q)); $X"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G — $GATE_FAILS row(s) red"; exit 1; fi
FLOOR=$((68 - SKIPS))
[ "$GATE_ROWS" -ge "$FLOOR" ] || { echo "FAIL: $G: $GATE_ROWS rows ran (floor $FLOOR)"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: a struct operator's right operand ends where its grouping says, and is of the struct the fn takes"
