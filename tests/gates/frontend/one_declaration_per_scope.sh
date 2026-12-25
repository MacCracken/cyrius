#!/bin/sh
# Gate: one scope declares a name once, and a name is the innermost declaration's, whatever declares it: a `var`, a
# destructure, a `stack` array, a const, a closure's parameter (the user's D2 of 6.8.2, 2026-12-23;
# docs/development/issues/archived/2026-12-23-a-destructure-may-declare-a-name-its-scope-already-has.md). A block written
# outside every fn is such a scope too (6.8.4's D3, 2026-12-25).
#
# THE DEFECTS. `var y = 7; var a, y = pr();`, `var z, z = pr();` and `const y = 7; stack var y[3];` compiled with no message,
# the later one read. At top level a `var` after the first statement took a const's name, and a destructure or an array
# an enum constant's. A closure's own names were compared with the consts of the fn around it as if in one scope: its
# parameter read the const, its own `var` was refused, its own const outlived it. No `var` in a top-level block hid a
# const of a block around it. Through 6.8.3 a second `var` in a top-level block was a new variable, as at plain top level.
#
# ROWS (each program's exit status and every error and warning line it gets)
#   F  the filed programs
#   D  a destructure over each kind of declaration of its scope, in a fn
#   L  one list naming a variable twice; `_` is a name
#   K  a `stack var` over a const
#   W  where the scope is another body's: a generic (called, twice, never), a method, a closure, an arm, a for header,
#      an #inline fn, a lambda in the right-hand side
#   N  what follows the refusal keeps its own error, and the refusal gives way to the right-hand side's
#   Z  the declaration zone, the statements after it, a top-level block
#   B  a top-level block declares a name once, by a `var` or a destructure: the filed programs, each kind of block, each
#      kind of declaration, a `switch` and an `@unsafe { }` in one (they open no scope), what the refusal leaves alone
#   T  a top-level name is a const or a global; an array or a destructure over an enum constant
#   S  a const and the names of the scopes in and around its own: blocks, closures, top level
#   O  still allowed: an inner block, a loop variable, a second top-level `var`, the re-assignment; for a top-level block
#      too, and a `switch` and an `@unsafe { }` outside every block
# Each runs on every target this box can run and is compiled for the two Macs. The values on real hardware:
# tests/tcyr/crossos/names_of_nested_scopes.tcyr.
#
# mutant: list_unasked src/frontend/parse/decl/receive.cyr _dt_dup "if (STREQ(S, noff, _dtn2) == 1) { return _dtk2; }" => "" -> "L1 "
# mutant: list_third_unasked src/frontend/parse/decl/receive.cyr _dt_dup "if (STREQ(S, _dtn2, _dtn3) == 1) { return _dtk3; }" => "" -> "L4 "
# mutant: list_first_and_third src/frontend/parse/decl/receive.cyr _dt_dup "if (STREQ(S, noff, _dtn3) == 1) { return _dtk3; }" => "" -> "L3 "
# mutant: first_name_unasked src/frontend/parse/decl/receive.cyr _dt_dup "if (_dt_scope_has(S, noff) == 1) { return _dtk1; }" => "" -> "D1 "
# mutant: second_name_unasked src/frontend/parse/decl/receive.cyr _dt_dup "if (_dt_scope_has(S, _dtn2) == 1) { return _dtk2; }" => "" -> "D2 "
# mutant: third_name_unasked src/frontend/parse/decl/receive.cyr _dt_dup "if (_dt_scope_has(S, _dtn3) == 1) { return _dtk3; }" => "" -> "D3 "
# mutant: any_depth src/frontend/parse/decl/receive.cyr _dt_scope_has "if (GLDEP(S, li) != GSDEP(S)) { return 0; }" => "" -> "O1 "
# mutant: const_unasked src/frontend/parse/decl/receive.cyr _dt_scope_has "if (_lc_dup_ix(S, noff) >= 0) { return 1; }" => "" -> "D6 "
# mutant: no_value_said_twice src/frontend/parse/decl/receive.cyr _dt_dup "if (PEEKT(S) != 4) { return 0; }" => "" -> "Z8 "
# mutant: not_in_sync src/frontend/parse/decl/receive.cyr _dt_dup_say "if (p0 == 0) { _pair_sync_ti = sv; }" => "_pair_sync_ti = 0 - 1;" -> "N7 "
# mutant: stack_unasked src/frontend/parse/stmt.cyr _stmt_stack_var "_lc_var_dup(S, stk_noff);" => "" -> "F3 "
# mutant: zone_unasked src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "_dt_dup_say(S, _dt_dup(S, noff));" => "" -> "Z1 "
# mutant: zone_latch_kept src/frontend/parse/fn/def.cyr _tl_var1 "if (_ended_in_sync(S, ti) == 1) { _panic = 0; }" => "" -> "Z7 "
# mutant: statement_var_over_const src/frontend/parse/decl/var.cyr PARSE_VAR "_cst_var_dup(S, noff);" => "" -> "T3 "
# mutant: later_names_over_const src/frontend/parse/decl/receive.cyr _dt_scope_has "return _cst_top_has(S, noff);" => "return 0;" -> "T1 "
# mutant: block_var_over_const src/frontend/parse/fn/const_eval.cyr _cst_top_has " || GSDEP(S) > 0" => "" -> "T9 "
# mutant: module_const_unasked src/frontend/parse/fn/const_eval.cyr _cst_top_has "_mod_dname(S, noff)" => "noff" -> "T12 "
# mutant: enum_first_name src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "_gv_enum_chk(S, _dtk1);" => "" -> "T5 "
# mutant: enum_second_name src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "_gv_enum_chk(S, _dtk2);" => "" -> "T6 "
# mutant: enum_third_name src/frontend/parse/decl/gvar.cyr PARSE_GVAR_REG "if (dgn == 3) { _gv_enum_chk(S, _dtk3); }" => "" -> "T7 "
# mutant: enum_array src/frontend/parse/decl/tuple_lit.cyr PARSE_GVAR_ARR "_gv_enum_chk(S, sti + 1);" => "" -> "T8 "
# mutant: enum_in_a_module src/frontend/parse/decl/gvar.cyr _gv_enum_chk "if (rn != noff) { _mod_enum_chk(S, noff, rn, 0, 0); }" => "" -> "T13 "
# mutant: closure_reads_the_const src/frontend/parse/fn/const_eval.cyr _lc_hid "if (i < _lc_own) { return 1; }" => "" -> "S7 "
# mutant: hidden_at_the_closure src/frontend/parse/fn/const_eval.cyr _lc_enter "S64(e + 8, L64(e + 8) + (_lc_lvl << 40));" => "" -> "S11 "
# mutant: hidden_for_good src/frontend/parse/fn/const_eval.cyr _lc_leave "S64(e + 8, L64(e + 8) & 0xFFFFFFFF);" => "" -> "S12 "
# mutant: closure_const_stays src/frontend/parse/fn/const_eval.cyr _lc_leave "_lc_n = _lc_own;" => "" -> "S14 "
# mutant: closure_scope_shared src/frontend/parse/fn/const_eval.cyr _lc_base "if (_lc_own > _lc_floor) { return _lc_own; }" => "" -> "S8 "
# mutant: block_var_no_scope src/frontend/parse/fn/const_eval.cyr _lc_hid "return _gvs_in(S, name, d);" => "return 0;" -> "S1 "
# mutant: block_const_over_var src/frontend/parse/fn/const_eval.cyr _lc_dup_check "elif (_gvs_in(S, name, GSDEP(S)) == 1) { dup = 1; }" => "" -> "S4 "
# mutant: context_reads_the_block src/frontend/parse/fn/const_eval.cyr _var_here "return _gvs_in(S, noff, 1);" => "return 0;" -> "S18 "
# mutant: context_reads_the_capture src/frontend/parse/fn/const_eval.cyr _var_here "if (_cl_snap_find(S, noff) >= 0) { return 1; }" => "" -> "S19 "
# mutant: block_unasked src/common/util.cyr _blk_has "return _gvs_in(S, noff, GSDEP(S));" => "return 0;" -> "B1 "
# mutant: block_around_it_too src/common/util.cyr _blk_has "_gvs_in(S, noff, GSDEP(S))" => "_gvs_in(S, noff, 1)" -> "O7 "
# mutant: closure_asks_the_block src/common/util.cyr _blk_has "if (GINFN(S) == 1) { return 0; }" => "" -> "O11 "
# mutant: block_destructure_unasked src/frontend/parse/decl/receive.cyr _dt_scope_has "if (_blk_has(S, noff) == 1) { return 1; }" => "" -> "B2 "
# mutant: block_var_unasked src/frontend/parse/decl/var.cyr _var_stmt "dup = _blk_has(S, TOKVAL(S, k));" => "" -> "B1 "
# mutant: block_said_first src/frontend/parse/decl/var.cyr _var_stmt "    PARSE_VAR(S);\n    if (dup == 1) {" => "    if (dup == 1) { STI(S, k); ERRDUPVAR(S); STI(S, k - 1); }\n    PARSE_VAR(S);\n    if (dup == 2) {" -> "B21 "
# mutant: block_cursor_left src/frontend/parse/decl/var.cyr _var_stmt "        STI(S, e);\n" => "" -> "B22 "
# mutant: closure_ends_the_block src/frontend/parse/fn/const_eval.cyr _lc_enter "_gvs_lo = _gvs_lo + GSDEP(S) + 1;" => "" -> "S17 "
set -u
G=one_declaration_per_scope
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
cp -R "$ROOT/lib" "$T/w/lib" || { echo "FAIL: $G: no copy of lib/"; exit 1; }
cd "$T/w" || exit 1

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
done

# line <a wanted line, short>: `L:C KIND` (`F:L:C KIND` in file F) names the message; `error:..` / `warning:..` is whole.
line() {
    case $1 in error:* | warning:*) printf '%s\n' "$1"; return 0 ;; esac
    at=${1% *}
    case $at in *:*:*) ;; *) at="<source>:$at" ;; esac
    k=${1##* }
    case $k in
        dup) m="duplicate variable" ;;
        const) m="'y' is already declared in this scope (a const)" ;;
        scope) m="'y' is already declared in this scope" ;;
        top) m="'y' is already declared as a top-level const" ;;
        enum) m="variable 'y' shadows an enum constant (rename the variable)" ;;
        variable) m="'y' is a variable - a const context takes only constants" ;;
        *) m="undefined variable '$k' (missing include or enum?)" ;;
    esac
    printf 'error:%s: %s\n' "$at" "$m"
}
# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>
row() {
    printf '%b' "$5" > p.cyr
    : > want
    if [ "$4" != - ]; then printf '%s\n' "$4" | tr '|' '\n' | while IFS= read -r l; do line "$l"; done > want; fi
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
P='fn pr(): (i64, i64) { return (1, 2); }\n'
P3='fn p3(): (i64, i64, i64) { return (1, 2, 3); }\n'
R='syscall(60, f());\n'
AL='include "lib/alloc.cyr"\n'
Q='var q = 1; q = 2;\n'
C='const y = 7;\n'
E='enum E { y = 7; }\n'

echo "F. the filed programs"
row F1 "two vars" no "2:35 dup" "\nfn f(): i64 { var y = 7; var y = 2; return y; }\n$R"
row F2 "a destructure over a var, and one of its own list" no "2:33 dup|2:50 dup" "${P}fn f(): i64 { var y = 7; var a, y = pr(); var z, z = pr(); return y * 10 + z; }\n$R"
row F3 "a stack array over a const" no "1:38 const" "fn f(): i64 { const y = 1; stack var y[3]; return y; }\n$R"

echo "D. a destructure over a declaration of its scope"
row D1 "a var, the first name" no "2:30 dup" "${P}fn f(): i64 { var y = 7; var y, a = pr(); return y; }\n$R"
row D2 "a var, the second" no "2:33 dup" "${P}fn f(): i64 { var y = 7; var a, y = pr(); return y; }\n$R"
row D3 "a var, the third" no "2:36 dup" "${P3}fn f(): i64 { var y = 7; var a, b, y = p3(); return y; }\n$R"
row D4 "a parameter" no "2:23 dup" "${P}fn f(y): i64 { var a, y = pr(); return y; }\nsyscall(60, f(9));\n"
row D5 "an earlier destructure's name" no "2:36 dup" "${P}fn f(): i64 { var a, y = pr(); var y, b = pr(); return y; }\n$R"
row D6 "a const" no "2:35 const" "${P}fn f(): i64 { const y = 7; var a, y = pr(); return y; }\n$R"
row D7 "a const, the third name" no "2:38 const" "${P3}fn f(): i64 { const y = 7; var a, b, y = p3(); return y; }\n$R"
row D8 "a const, the first" no "2:32 const" "${P}fn f(): i64 { const y = 7; var y, a = pr(); return y; }\n$R"
row D9 "an array" no "2:34 dup" "${P}fn f(): i64 { var y: i64[2]; var y, a = pr(); return a; }\n$R"
row D10 "a stack array" no "2:39 dup" "${P}fn f(): i64 { stack var y[16]; var a, y = pr(); return y; }\n$R"
row D11 "a struct" no "3:32 dup" "struct S { a; b; }\n${P}fn f(): i64 { var y: S; var a, y = pr(); return y; }\n$R"
row D12 "a tuple" no "2:38 dup" "${P}fn f(): i64 { var y = (1, 2); var a, y = pr(); return y; }\n$R"
row D13 "two Results under one tag's name" no "3:37 dup" 'include "lib/alloc.cyr"\ninclude "lib/result.cyr"\nfn f(): i64 { var t, a = Ok(3); var t, b = Ok(4); return a + b; }\nsyscall(60, f());\n'
row D14 "a var after it" no "2:41 dup" "${P}fn f(): i64 { var a, y = pr(); var y = 1; return y; }\n$R"

echo "L. one list"
row L1 "the first two" no "2:22 dup" "${P}fn f(): i64 { var z, z = pr(); return z; }\n$R"
row L2 "all three: once" no "2:22 dup" "${P3}fn f(): i64 { var z, z, z = p3(); return z; }\n$R"
row L3 "the first and the third" no "2:25 dup" "${P3}fn f(): i64 { var z, a, z = p3(); return z; }\n$R"
row L4 "the last two" no "2:25 dup" "${P3}fn f(): i64 { var a, z, z = p3(); return z; }\n$R"
row L5 "_ in one list" no "2:22 dup" "${P}fn f(): i64 { var _, _ = pr(); return 5; }\n$R"
row L6 "_ in two" no "2:36 dup" "${P}fn f(): i64 { var _, a = pr(); var _, b = pr(); return a + b; }\n$R"
row L7 "a fourth name is its own refusal" no "error:<source>:2:28: a multi-value destructure binds 2 or 3 names - a call returns at most 3 values" "${P3}fn f(): i64 { var a, b, c, a = p3(); return a; }\n$R"

echo "K. a stack array"
row K1 "over a const, in a loop" no "1:65 const" "fn f(): i64 { var i = 0; while (i < 2) { const y = 1; stack var y[8]; i = i + 1; } return i; }\n$R"
row K2 "over a var, as ever" no "1:40 dup" "fn f(): i64 { var y = 7; stack var y[3]; return 5; }\n$R"
row K3 "in a block inside the const's" 7 - "fn f(): i64 { const y = 7; if (y == 7) { stack var y[8]; store64(&y, 3); } return y; }\n$R"

echo "W. another body's scope"
row W1 "a generic" no "2:40 dup" "${P}fn f<T>(x: T): i64 { var y = 7; var a, y = pr(); return y; }\nsyscall(60, f(3));\n"
row W2 "a generic called with two types: once" no "2:26 dup" "${P}fn f<T>(x: T): i64 { var x, a = pr(); return a; }\nfn m(): i64 { var z: u8 = 1; return f(3) + f(z); }\nsyscall(60, m());\n"
row W3 "a generic nothing calls" no "2:38 dup" "${P}fn f<T>(x: T): T { var y = 7; var a, y = pr(); return x; }\nsyscall(60, 4);\n"
row W4 "a generic nothing calls, a method of its T" no "3:60 dup" "struct Pt { x; y; }\nimpl Pt { fn pair(self): (i64, i64) { return (1, 2); } }\nfn f<T>(x: T): i64 { var k = x.y; var q, r = x.pair(); var q, s = x.pair(); return q + r + s + k; }\nsyscall(60, 4);\n"
row W5 "a method's parameter" no "3:38 dup" "struct S { a; }\n${P}impl S { fn m(self, y): i64 { var a, y = pr(); return y; } }\nfn g(): i64 { var s = S { 1 }; return s.m(3); }\nsyscall(60, g());\n"
row W6 "a closure's parameter" no "2:36 dup" "${P}fn f(): i64 { var g = |y| { var a, y = pr(); return y; }; return callptr(g, 5); }\n$R"
row W7 "an arm's payload" no "3:59 dup" "${P}enum E: union { V(i64); W(i64); }\nfn f(): i64 { var e: E = V(3); match e { V(y) => { var b, y = pr(); return y; } W(b) => { return b; } } return 0; }\n$R"
row W8 "a for header's own list" no "2:27 dup" "${P}fn f(): i64 { for (var a, a = pr(); a < 5; a = a + 1) { } return 3; }\n$R"
row W9 "a for header's variable, in the body" no "2:70 dup" "${P}fn f(): i64 { var s = 0; for (var y = 0; y < 5; y = y + 1) { var bb, y = pr(); s = s + y; } return s; }\n$R"
row W10 "an #inline fn, called twice: once" no "3:23 dup" "${P}#inline\nfn h(y): i64 { var a, y = pr(); return y; }\nfn f(): i64 { return h(4) + h(5); }\n$R"
row W11 "a closure in the right-hand side has its own names" 32 - "${AL}fn ap(g): (i64, i64) { return (callptr(g, 1), 2); }\n${P}fn f(): i64 { var b, a = ap(|x| { var a, b = pr(); return b + x; }); return b * 10 + a; }\n$R"

echo "N. what follows"
row N1 "the next statement's own error" no "2:52 dup|2:69 zz" "${P}fn f(): i64 { var n = 0; var a = 1; var b = 2; var a, c = pr(); n = zz; return n; }\n$R"
row N2 "a use of the name is no error" no "2:33 dup|3:22 ww" "${P}fn f(): i64 { var y = 7; var a, y = pr(); y = y + a; return y; }\nfn g(): i64 { return ww; }\n$R"
row N3 "a for header's step, body and the statement after it" no "2:50 dup|2:71 zq|2:81 zr|2:91 zt" "${P}fn f(): i64 { var s = 0; var ab = 1; for (var a, a = pr(); a < 5; a = zq) { s = zr; } s = zt; return s; }\n$R"
row N4 "a block in a closure of the right-hand side" no "3:47 dup|3:125 zz" "${AL}fn ap(g): (i64, i64) { return (callptr(g, 1), 2); }\nfn f(): i64 { var n = 0; var aa = 1; var bbb, aa = ap(|x| { var c = 1; if (x > 0) { return c; } return 2; }); n = 2; return zz; }\n$R"
row N5 "no right-hand side: that is the error" no "error:<source>:1:34: expected '=', got ';'" "fn f(): i64 { var a = 1; var b, a; return a; }\n$R"
row N6 "no call on the right: that is the error" no "error:<source>:1:37: multi-value destructure needs a call on the right-hand side" "fn f(): i64 { var a = 1; var b, a = 5; return a; }\n$R"
row N7 "... in a statement that begins with a (" no "4:47 dup|5:7 zz" "${P}struct M { q; }\nimpl M { fn o(self, x: i64): i64 { return x; } }\nfn f(): i64 { var m = M { 1 }; var a = 1; var a, c = pr();\n(m).o(zz); return c; }\n$R"

echo "Z. top level: the declaration zone, after the first statement, a block"
row Z1 "one list in the zone" no "2:8 dup" "${P}var z, z = pr();\nsyscall(60, z);\n"
row Z2 "... its first and third" no "2:11 dup" "${P3}var z, a, z = p3();\nsyscall(60, z);\n"
row Z3 "... after the first statement" no "3:8 dup" "${P}${Q}var z, z = pr();\nsyscall(60, z);\n"
row Z4 "... in a block" no "3:22 dup" "${P}${Q}if (q == 2) { var z, z = pr(); q = z; }\nsyscall(60, q);\n"
row Z5 "a block's const" no "3:35 const" "${P}${Q}if (q == 2) { const y = 7; var a, y = pr(); q = y; }\nsyscall(60, q);\n"
row Z6 "pub" no "2:12 dup" "${P}pub var z, z = pr();\nsyscall(60, z);\n"
row Z7 "two in the zone, and the next declaration's error" no "2:8 dup|3:8 dup|4:9 zz" "${P}var z, z = pr();\nvar w, w = pr();\nvar k = zz;\nsyscall(60, z);\n"
row Z8 "no right-hand side: that is the error" no "error:<source>:1:9: expected '=', got ';'" "var z, z;\nsyscall(60, z);\n"
row Z9 "after the first statement, the next one's error" no "3:8 dup|4:5 zz" "${P}${Q}var z, z = pr();\nq = zz;\nsyscall(60, z);\n"

echo "B. a top-level block"
row B1 "the filed program" no "1:48 dup" 'var q = 1; q = 2; if (q == 2) { var y = 7; var y = 3; q = y; } syscall(60, q);\n'
row B2 "a destructure's second name over a var" no "3:33 dup" "${P}${Q}if (q == 2) { var y = 7; var a, y = pr(); q = y; }\nsyscall(60, q);\n"
row B3 "... its first, its third" no "4:30 dup|5:36 dup" "${P}${P3}${Q}if (q == 2) { var y = 7; var y, a = pr(); q = y; }\nif (q == 2) { var y = 7; var a, b, y = p3(); q = y; }\nsyscall(60, q);\n"
row B4 "a var over a destructure's name" no "3:36 dup" "${P}${Q}if (q == 2) { var a, y = pr(); var y = 7; q = y; }\nsyscall(60, q);\n"
row B5 "a for body over its header's variable" no "2:48 dup" "${Q}for (var y = 0; y < 2; y = y + 1) { q = 3; var y = 5; q = y; }\nsyscall(60, q);\n"
row B6 "an elif, an else" no "2:48 dup|2:79 dup" "${Q}if (q == 1) { } elif (q == 2) { var y = 7; var y = 3; } else { var y = 7; var y = 3; }\nsyscall(60, q);\n"
row B7 "a while, a loop, a do" no "2:33 dup|3:23 dup|4:21 dup" "${Q}while (q == 2) { var y = 7; var y = 3; q = y; }\nloop { var y = 7; var y = 3; q = y; break; }\ndo { var y = 7; var y = 3; q = y; } while (q == 2);\nsyscall(60, q);\n"
row B8 "a for-in body, a block of its own, a match arm" no "2:32 dup|3:18 dup|4:35 dup" "${Q}for i in 0..2 { var y = 7; var y = 3; q = y; }\n{ var y = 7; var y = 3; q = y; }\nmatch (q) { 2 => { var y = 7; var y = 3; q = y; } _ => { q = 0; } }\nsyscall(60, q);\n"
row B9 "an arm's payload" no "4:32 dup" "enum E: union { V(i64); W(i64); }\n${Q}var e: E = V(3);\nmatch e { V(y) => { q = 1; var y = 5; q = y; } W(b) => { q = b; } }\nsyscall(60, q);\n"
row B10 "each kind of declaration" no "3:34 dup|4:39 dup|5:37 dup|6:38 dup|7:36 dup|8:34 dup|9:47 dup" "struct S { a; b; }\n${Q}if (q == 2) { var y: i64[2]; var y: i64[4]; }\nif (q == 2) { var y = S { 1, 2 }; var y = S { 3, 4 }; }\nif (q == 2) { var y: i64 = (1); var y = (1, 2); }\nif (q == 2) { var y = |a| a + 1; var y = 2; }\nif (q == 2) { var y: [u8] = 0; var y: [u8] = 0; }\nif (q == 2) { var y: u8 = 7; var y: f64 = 3.0; }\nif (q == 2) { var y: u128 = 1; var k = 2; var y = &k; }\nsyscall(60, q);\n"
row B11 "a second and a third time" no "2:30 dup|2:41 dup" "${Q}if (q == 2) { var y = 7; var y = 3; var y = 4; q = y; }\nsyscall(60, q);\n"
row B12 "a block in a block, over its own alone" no "2:43 dup" "${Q}if (q == 2) { var y = 7; { var y = 2; var y = 3; q = y; } }\nsyscall(60, q);\n"
row B13 "... and the one around it, after it" no "2:45 dup" "${Q}if (q == 2) { var y = 7; { var y = 2; } var y = 3; q = y; }\nsyscall(60, q);\n"
row B14 "two unbraced cases of a switch in it" no "2:73 dup" "${Q}if (q == 2) { switch (q) { case 1: var y = 7; q = y; break; case 2: var y = 3; q = y; break; } }\nsyscall(60, q);\n"
row B15 "a case and the block after the switch" no "2:60 dup" "${Q}if (q == 2) { switch (q) { case 2: var y = 7; q = y; } var y = 3; q = y; }\nsyscall(60, q);\n"
row B16 "a braced case of a switch outside every block" no "2:39 dup" "${Q}switch (q) { case 2: { var y = 7; var y = 3; q = y; } }\nsyscall(60, q);\n"
row B17 "an @unsafe block in it" no "2:40 dup" "${Q}if (q == 2) { var y = 7; @unsafe { var y = 3; q = y; } }\nsyscall(60, q);\n"
printf 'mod us;\nvar q = 1; q = 2;\nif (q == 2) { var y = 7; var y = 3; q = y; }\n' > mb.cyr
row B18 "a block of a file below a mod" no "mb.cyr:3:30 dup" 'include "mb.cyr"\nsyscall(60, 0);\n'
row B19 "the next statement's own error" no "2:30 dup|2:41 zz|3:5 zt" "${Q}if (q == 2) { var y = 7; var y = 3; q = zz; }\nq = zt;\nsyscall(60, q);\n"
row B20 "the statement's error in sync, and the name" no "2:30 dup|2:34 zz" "${Q}if (q == 2) { var y = 7; var y = zz; q = y; }\nsyscall(60, q);\n"
row B21 "no value: that is the error" no "error:<source>:2:34: unexpected ';'" "${Q}if (q == 2) { var y = 7; var y = ; q = y; }\nsyscall(60, q);\n"
row B22 "an initializer over two lines, and a closure" no "4:5 dup|6:5 dup" "${Q}if (q == 2) {\nvar y = 7;\nvar y = 1 +\n    2;\nvar y = |a| { var b = a; return b; };\n}\nsyscall(60, q);\n"

echo "T. a const or a global; an enum constant"
row T1 "a destructure's second name over a const, in the zone" no "3:8 top" "${P}${C}var a, y = pr();\nsyscall(60, y);\n"
row T2 "... its third, the const below" no "2:11 top" "${P3}var a, b, y = p3();\n${C}syscall(60, y);\n"
row T3 "a var over a const, after the first statement" no "3:5 top" "${C}${Q}var y = 2;\nsyscall(60, y);\n"
row T4 "... a destructure, an array, a struct, the const below them, and the next one's error" no "4:8 top|5:5 top|6:5 top|7:5 zz" "struct S { a; b; }\n${P}${Q}var a, y = pr();\nvar y: i64[2];\nvar y = S { 1, 2 };\nq = zz;\n${C}syscall(60, 0);\n"
row T5 "a destructure over an enum constant, the first name" no "3:5 enum" "${P}${E}var y, a = pr();\nsyscall(60, y);\n"
row T6 "... the second" no "3:8 enum" "${P}${E}var a, y = pr();\nsyscall(60, y);\n"
row T7 "... the third" no "3:11 enum" "${P3}${E}var a, b, y = p3();\nsyscall(60, y);\n"
row T8 "an array over an enum constant" no "2:5 enum" "${E}var y[4];\nsyscall(60, y);\n"
row T9 "a block's var over a const hides it there" 37 - "${C}${Q}if (q == 2) { var y = 3; q = y; }\nsyscall(60, q * 10 + y);\n"
row T10 "a fn's below the first statement too" 37 - "${C}${Q}fn f(): i64 { var y = 3; return y; }\nsyscall(60, f() * 10 + y);\n"
row T11 "an array with a list of values" no "2:5 enum" "${E}var y: u8[4] = { 1, 2 };\nsyscall(60, 0);\n"
printf 'mod us;\nconst y = 3;\nvar q = 1; q = 2;\nvar y = 4;\n' > mc.cyr
row T12 "below a mod" no "mc.cyr:4:5 top" 'include "mc.cyr"\nsyscall(60, 0);\n'
printf 'mod us;\nenum E { y = 3; }\nvar y[4];\n' > me.cyr
row T13 "an enum constant of the file below a mod" no "me.cyr:3:5 enum" 'include "me.cyr"\nsyscall(60, 0);\n'

echo "S. a const and the scopes in and around it"
row S1 "a block's const, hidden by a var in a block inside" 27 - "${Q}if (q == 2) { const y = 7; { var y = 2; q = y; } q = q * 10 + y; }\nsyscall(60, q);\n"
row S2 "... by a destructure's name there" 27 - "${P}${Q}if (q == 2) { const y = 7; { var a, y = pr(); q = y; } q = q * 10 + y; }\nsyscall(60, q);\n"
row S3 "... by a loop variable" 37 - "${Q}var s = 0;\nif (q == 2) { const y = 7; for y in 0..3 { s = s + y; } q = s * 10 + y; }\nsyscall(60, q);\n"
row S4 "a const after a var in one block" no "2:32 scope" "${Q}if (q == 2) { var y = 7; const y = 3; q = y; }\nsyscall(60, q);\n"
row S5 "... after a destructure" no "3:38 scope" "${P}${Q}if (q == 2) { var a, y = pr(); const y = 3; q = y; }\nsyscall(60, q);\n"
row S6 "a const in a loop over its variable's name" 157 - "${Q}var s = 0;\nif (q == 2) { const y = 7; for y in 0..3 { const y = 5; s = s + y; } q = s * 10 + y; }\nsyscall(60, q);\n"
FC='fn f(): i64 { var q = 1; if (q == 1) { const y = 7; '
FE=' } return 0; }\n'
row S7 "a closure's parameter over a const of the block it stands in" 11 - "${FC}var g = |y| y + 1; return callptr(g, 10);${FE}$R"
row S8 "a closure's own var over the fn's const" 12 - "fn f(): i64 { const y = 7; var g = |x| { var y = 2; return x + y; }; return callptr(g, 10); }\n$R"
row S9 "... its own destructure" 12 - "${P}${FC}var g = |x| { var a, y = pr(); return x + y; }; return callptr(g, 10);${FE}$R"
row S10 "... its own const" 19 - "fn f(): i64 { const y = 7; var g = |x| { const y = 2; return x + y; }; return callptr(g, 10) + y; }\n$R"
row S11 "a closure where a var hides the const reads the var" 12 - "${AL}fn f(): i64 { const y = 7; var r = 0; if (r == 0) { var y = 2; var g = |x| x + y; r = callptr(g, 10); } return r; }\n$R"
row S12 "... and the const is read again after both" 197 - "${AL}fn f(): i64 { const y = 7; var r = 0; if (r == 0) { var y = 2; var g = |x| x + y; r = callptr(g, 10); } var h = |x| x + y; return r * 15 + callptr(h, 10); }\n$R"
row S13 "a closure reads the fn's const by name" 17 - "fn f(): i64 { const y = 7; var g = |x| x + y; return callptr(g, 10); }\n$R"
row S14 "a closure's const ends with it" no "1:82 y" "fn f(): i64 { var g = |x| { const y = 5; return x + y; }; return callptr(g, 1) + y; }\n$R"
row S15 "... and another may follow" 9 - "fn f(): i64 { var g = |x| { const y = 5; return x + y; }; const y = 3; return callptr(g, 1) + y; }\n$R"
row S16 "a block in a closure leaves the const of the block around it" 8 - "var y = 90;\n${FC}var g = |x| { if (x > 0) { return 1; } return 2; }; return y + callptr(g, 1);${FE}$R"
row S17 "... and the end of the top-level block it stands in" no "2:92 y" "${Q}if (q == 2) { var y = 2; var g = |x| { if (x > 0) { return 4; } return 5; }; } syscall(60, y);\n"
row S18 "a const context reads a block's var over a top-level const" no "3:44 variable" "${C}${Q}if (q == 2) { var y = 2; switch (7) { case y: { q = 1; } default: { q = 3; } } }\nsyscall(60, q);\n"
row S19 "... and a captured one" no "3:83 variable" "${AL}${C}fn f(): i64 { var r = 0; if (r == 0) { var y = 2; var g = |x| { switch (x) { case y: { return 1; } default: { return 2; } } return 3; }; r = callptr(g, 7); } return r; }\n$R"
row S20 "a closure in a closure" 12 - "${AL}fn f(): i64 { const y = 7; var g = |x| { if (x > 0) { var y = 2; var h = |z| z + y; return callptr(h, x); } return 0; }; return callptr(g, 10); }\n$R"
row S21 "a top-level block's const and a closure in it" 127 - "${AL}${Q}if (q == 2) { const y = 7; { var y = 2; var g = |x| x + y; q = callptr(g, 10); } q = q * 10 + y; }\nsyscall(60, q);\n"

echo "O. still allowed"
row O1 "an inner block names it again" 72 - "${P}fn f(): i64 { var y = 7; var r = 0; { var a, y = pr(); r = y; } return y * 10 + r; }\n$R"
row O2 "a parameter's name in a block, the right-hand side reading it" 93 - "fn two(v): (i64, i64) { return (1, v); }\nfn f(y): i64 { var r = 0; if (y == 9) { var a, y = two(y / 3); r = y; } return y * 10 + r; }\nsyscall(60, f(9));\n"
row O3 "a loop variable's name, in the body" 6 - "${P}fn f(): i64 { var s = 0; for y in 0..3 { var a, y = pr(); s = s + y; } return s; }\n$R"
row O4 "the re-assignment" 21 - "${P}fn f(): i64 { var y = 7; var a = 0; a, y = pr(); return y * 10 + a; }\n$R"
row O5 "a second top-level var" 2 - "${P}var y = 7;\nvar a, y = pr();\nsyscall(60, y);\n"
row O6 "... after the first statement" 2 - "${P}${Q}var y = 7;\nvar a, y = pr();\nsyscall(60, y);\n"
row O7 "... in a block inside a top-level one" 237 - "${P}${Q}var r = 0;\nif (q == 2) { var y = 7; { var a, y = pr(); r = y; } { var y = 3; r = r * 10 + y; } r = r * 10 + y; }\nsyscall(60, r);\n"
row O8 "an #inline fn's names and its caller's" 98 - "${P}#inline\nfn h(x): i64 { var a, y = pr(); return x + y; }\nfn f(): i64 { var y = 7; var a = 1; var r = h(2); r = r + h(3); return r * 10 + y + a; }\n$R"
row O9 "a generic's names and its caller's" 48 - "${P}fn h<T>(x: T): i64 { var a, y = pr(); return y; }\nfn f(): i64 { var y = 7; var a = 1; var r = h(2); r = r + h(3); return r * 10 + y + a; }\n$R"
row O10 "a top-level block after another, and after one in it" 147 - "${Q}var r = 0;\nif (q == 2) { var y = 1; r = y; }\nif (q == 2) { { var y = 4; r = r * 10 + y; } var y = 7; r = r * 10 + y; }\nsyscall(60, r);\n"
row O11 "a closure in a top-level block has its own names, in a block too" 136 - "${AL}${Q}if (q == 2) { var y = 1; var g = |x| { var y = 5; if (x > 0) { var y = 7; x = x + y; } return x + y; }; q = callptr(g, 1) * 10 + callptr(g, 0) + y; }\nsyscall(60, q);\n"
row O12 "an #inline fn's and a generic's names, called from one" 15 - "#inline\nfn h(x): i64 { var y = x + 1; return y; }\nfn g<T>(x: T): i64 { var y = x + 2; return y; }\n${Q}if (q == 2) { var y = 1; q = h(1) + h(2) + g(1) + g(4) + y; }\nsyscall(60, q);\n"
row O13 "for loops in a row, and a loop variable's name in a for-in body" 26 - "${Q}q = 0;\nif (q == 0) { for (var y = 0; y < 2; y = y + 1) { q = q + 1; } for (var y = 0; y < 2; y = y + 1) { q = q + 1; } for y in 0..3 { var y = 5; q = q + y; } var y = 7; q = q + y; }\nsyscall(60, q);\n"
row O14 "braced cases of a switch in a top-level block" 3 - "${Q}if (q == 2) { switch (q) { case 1: { var y = 7; q = y; break; } case 2: { var y = 3; q = y; break; } } }\nsyscall(60, q);\n"
row O15 "two unbraced cases of a switch outside every block" 3 - "${Q}switch (q) { case 1: var y = 7; q = y; break; case 2: var y = 3; q = y; break; }\nsyscall(60, q);\n"
row O16 "an @unsafe block outside every block" 34 - "${Q}@unsafe { var y = 7; var y = 3; q = y; }\nvar y = 4;\nsyscall(60, q * 10 + y);\n"
row O17 "a global's and an enum constant's name in a top-level block" 38 - "enum E { k = 7; }\nvar y = 5;\n${Q}if (q == 2) { var y = 3; var k = 8; q = y * 10 + k; }\nsyscall(60, q + (y - 5) * 100 + (k - 7) * 100);\n"

if [ "$GATE_ROWS" -lt 790 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 790)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a scope declares a name once, and a name is its innermost declaration's$DRV_NOTYET_SAID"
