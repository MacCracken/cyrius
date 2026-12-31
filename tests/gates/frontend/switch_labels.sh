#!/bin/sh
# tests/gates/frontend/switch_labels.sh — 6.8.6
#
# WHAT A `switch`'S LABELS SAY (docs/development/issues/archived/2026-12-28-stacked-case-labels-leave-the-first-one-empty-with-no-message.md;
# the user's D2 of 6.8.6, 2026-12-28).
#
# THE DEFECTS (6.8.5 and before). One value in two labels ran the first body with fewer than four labels and on every
# target without a jump table, and the last one on x86_64 and PE with four or more. `case 6, 7: return 1;` was refused
# (*expected ':', got ','*): there was no way to give two values one body. And `case 6: case 7: return 1;`, C's way to
# write it, did nothing for a 6, with no message.
#
# ROWS (each program's exit status and every error and warning line it gets, on every target)
#   D  one value in two labels: the first body, in the compares and in the jump table (agent default a9)
#   L  a list: what is refused in one, each once and in sync; its body is written once. A label with no `:` (L15 - L31): one
#      error, as its body is read from where it begins. A `{` there was stepped, so the labels below were errors too
#   T  tests/tcyr/crossos/switch_value_list.tcyr, what a list does, on every target and in x86_64's compile modes
#   E  a label with no body because another label stands there: one warning for the labels that stand together, at the
#      first, with the line to write; an error under --strict. The filed program, `default`, lists, a nested switch, every
#      kind of body a switch can stand in; after a refused value that error alone; a character and a long list are written
#      whole (E25 - E28)
#   N  what says that nothing is meant: `{ }`, `break;`, the last label before the switch's `}`: silent, under --strict too
#
# mutant: last_of_a_value src/frontend/parse/switch.cyr PARSE_SWITCH "if (load32(ta) == 0) {" => "if (1 == 1) {" -> "D1 (x86"
# mutant: hit_on_another_value src/frontend/parse/switch.cyr _sw_case_hit "return EJCC(S, 0x84);" => "return EJCC(S, 0x85);" -> "L14 (x86"
# mutant: hit_not_patched src/frontend/parse/switch.cyr PARSE_SWITCH "EPATCH(S, vec_get(_sw_hits, hn));" => "" -> "L14 (x86"
# mutant: u128_low_word src/frontend/parse/switch.cyr _sw_case_hit "if (swh != 0 - 1) {" => "if (0 == 1) {" -> "T (x86"
# mutant: type_arguments_part_it src/frontend/parse/fn/const_eval.cyr _cex_operand "if (o >= 0) { return _cex_group(S, o); }" => "" -> "L13 (x86"
# mutant: nothing_said src/frontend/parse/switch.cyr _sw_empty "if (TOKTYP(S, k) != 58 && TOKTYP(S, k) != 59) { return 0; }" => "return 0;" -> "E1 (x86"
# mutant: strict_builds src/frontend/parse/switch.cyr _sw_empty "_had_error = 1; } else {" => "} else {" -> "E3 (x86"
# mutant: said_per_label src/frontend/parse/switch.cyr _sw_empty "        _warn_seen(k, tg, a);   # said with the first\n" => "" -> "E5 (x86"
# mutant: said_per_instance src/frontend/parse/switch.cyr _sw_empty "if (_warn_seen(ci, tg, a) == 1) { return 0; }" => "_warn_seen(ci, tg, a);" -> "E13 (x86"
# mutant: said_after_an_error src/frontend/parse/switch.cyr PARSE_SWITCH " elif (_sw_of_t(S, vt) == 0) { lbad = 1; }" => "" -> "E17 (x86"
# mutant: default_is_a_value src/frontend/parse/switch.cyr _sw_empty "    if (TOKTYP(S, k) == 59) {\n" => "    if (TOKTYP(S, k) == 99) {\n" -> "E6 (x86"
# mutant: the_copy_is_asked src/frontend/parse/switch.cyr _sw_empty "if (_gk_on == 1) {" => "if (_gk_on == 9) {" -> "E21 (x86"
# mutant: copies_share_a_mark src/frontend/parse/switch.cyr _sw_empty "a = _gk_c0;\n            ci = _gk_at(_gk_cb, ci - a);" => "ci = _gk_at(_gk_cb, ci - _gk_c0);" -> "E22 (x86"
# mutant: size_of_t_is_an_error src/frontend/parse/switch.cyr _sw_of_t "{ r = 1; t = _cex_group(S, t + 1); }" => "{ t = _cex_group(S, t + 1); }" -> "E23 (x86"
# mutant: character_cut src/frontend/parse/fn/call_args.cyr _ssn_tok_end "if (load8(S + 0x459D000 + o) == 39) {" => "if (0 == 1) {" -> "E25 (x86"
# mutant: escape_cut src/frontend/parse/fn/call_args.cyr _ssn_tok_end "{ q = o + 4; }" => "{ q = o + 3; }" -> "E26 (x86"
# mutant: labels_at_once src/frontend/parse/switch.cyr _sw_labels "k = _ce_extent(S, a);" => "k = _sw_colon(S, a - 1);" -> "E27 (x86"
# mutant: cut_unsaid src/frontend/parse/fn/call_args.cyr _src_span_nm "    if (wp == lim) { wp = _fsn_lit(S, lim - 1, \" ..\", lim + 8); }" => "" -> "E28 (x86"
# mutant: colon_steps_a_token src/frontend/parse/switch.cyr _sw_step "var b = _sw_body(S, k, 1 - ok);" => "var b = 0 - GTI(S) - 1;" -> "L15 (x86"
# mutant: refused_and_no_colon src/frontend/parse/switch.cyr _sw_step "if (ok == 1) { ERR_EXPECT(S, 49); } else { k = ci + 1; }" => "ERR_EXPECT(S, 49);\n    if (ok == 0) { k = ci + 1; }" -> "L20 (x86"
# mutant: refused_from_its_end src/frontend/parse/switch.cyr _sw_step "else { k = ci + 1; }" => "" -> "L29 (x86"
# mutant: label_said_twice src/frontend/parse/switch.cyr _sw_step "if (b == k) { _err_dup_at(b, 1); }" => "" -> "L25 (x86"
# mutant: open_brace_is_a_body src/frontend/parse/switch.cyr _sw_body "if (t == 13 && _lx_br > 0) { return 0 - i - 1; }" => "" -> "L26 (x86"
# mutant: equals_is_a_statement src/frontend/parse/switch.cyr _sw_body "if (t == 4) { i = i + 1; t = TOKTYP(S, i); }" => "" -> "L24 (x86"
# mutant: assignment_from_its_equals src/frontend/parse/switch.cyr _sw_body "if (v == 0) { return 0 - k; }" => "" -> "L22 (x86"
# mutant: said_after_no_colon src/frontend/parse/switch.cyr PARSE_SWITCH "if (colon == 1 && lbad == 0)" => "if (lbad == 0)" -> "L30 (x86"
# mutant: said_after_no_colon_in_the_table src/frontend/parse/switch.cyr PARSE_SWITCH "if (_sw_step(S, ci, ok) == 1 && lbad == 0) {" => "_sw_step(S, ci, ok);\n                if (lbad == 0) {" -> "L31 (x86"
# mutant: said_after_a_refused_head src/frontend/parse/switch.cyr _sw_empty "    if (_panic == 1) { return 0; }\n" => "" -> "L32 (x86"
# mutant: labels_latch_kept src/frontend/parse/switch.cyr PARSE_SWITCH "    _panic = pl;" => "" -> "L27 (x86"
# mutant: replay_is_no_refusal src/frontend/parse/fn/const_eval.cyr _cst_ctx_val "if (_ew_mute == 0 || _unp_said != u) { end = 0 - end; }" => "" -> "L20 (x86"
# mutant: name_beside_the_offset src/frontend/parse/switch.cyr _sw_of_t "elif (k == 2 && _sw_cname(S, t) == 0) { return 0; }" => "" -> "E29 (x86"
# mutant: string_beside_the_offset src/frontend/parse/switch.cyr _sw_of_t "elif (k == 30 || k == 61) { return 0; }" => "" -> "E31 (x86"
# mutant: constant_is_a_bad_name src/frontend/parse/switch.cyr _sw_cname "if (GVENUMID(S, v) == 0) { return 0; }" => "return 0;" -> "E30 (x86"
# mutant: rest_unscanned src/frontend/parse/switch.cyr PARSE_SWITCH "{ lbad = 1; }\n                if (PEEKT(S) == 31) { STI(S, GTI(S) + 1); } else { lgo = 0; }" => "{ lbad = 1; }\n                lgo = 0;" -> "T (x86"
set -u
G=switch_labels
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
skips=0
hung=0   # 1 = a program did not end (red): the rest are compiled, and not run
mkdir -p "$T/cc"

LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$T/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    [ "$(drv "$d" runs)" = none ] && continue
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; skips=$((skips + 1)); }
done

# row <id> <what> <exit status, or no: refused> <the lines wanted, | between, `-` none> <source>; FLAG is the compiler's
FLAG=""
row() {
    printf '%b' "$5" > "$T/p.cyr"
    : > "$T/want"
    [ "$4" = - ] || printf '%s\n' "$4" | tr '|' '\n' > "$T/want"
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$T/cc/$d.emit" ${FLAG:+"$FLAG"} < "$T/p.cyr" > "$T/p.$leg" 2> "$T/err" || rc=$?
        grep -aE '^(error|warning):' "$T/err" > "$T/got" || true
        if ! cmp -s "$T/got" "$T/want"; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-240 "$T/got" | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        if [ "$rc" != 0 ] || [ ! -s "$T/p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        [ "$hung" = 0 ] || continue
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        [ "$x" -ne 124 ] || hung=1
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "$T/p.$leg.exe"
    done
}
# sw <the labels and bodies>: a fn that answers for d, 9 past the switch
sw() { printf 'const K = 6;\\nfn f(d): i64 { var r = 0; switch (d) { %s } return 9; }\\n' "$1"; }

echo "D. one value in two labels: the first body"
row D1 "the jump table" 1 - "$(sw 'case 1: return 1; case 2: return 2; case 3: return 3; case 4: return 4; case 1: return 5; default: return 0;')syscall(60, f(1));\n"
row D2 "the compares" 1 - "$(sw 'case 6: return 1; case 6: return 2; default: return 0;')syscall(60, f(6));\n"
row D3 "the table's first and last entry, a value twice more, and what stands beside them" 152 - "$(sw 'case 4: return 1; case 9: return 5; case 5: return 2; case 9: return 6; case 4: return 7; case 7: return 3; case 9: return 8; default: return 0;')syscall(60, f(4) * 100 + f(9) * 10 + f(5) + f(6) + f(8));\n"
row D4 "a constant and its number, in the table" 23 - "$(sw 'case K: r = 2; break; case 7: r = 3; break; case 8: r = 4; break; case 5 + 1: r = 5; break; default: r = 6;' | sed 's/return 9/return r/')syscall(60, f(6) * 10 + f(7));\n"

NC="not a compile-time expression: a const context takes literals, consts, enum constants, sizeof, const fn calls and arithmetic"
UK="in a const context"
E2="error:<source>:2"
echo "L. a list: what is refused, once and in sync"
row L1 "no value after the ," no "$E2:48: $NC" "$(sw 'case 1, : return 1;')syscall(60, f(1));\n"
row L2 "no value between two" no "$E2:47: $NC" "$(sw 'case 1,, 2: return 1;')syscall(60, f(1));\n"
row L3 "a bad value in each of two labels: both, and the body's own" no "$E2:48: unknown name 'zz' $UK|$E2:59: undefined variable 'ww' (missing include or enum?)|$E2:68: unknown name 'yy' $UK" "$(sw 'case 1, zz: return ww; case yy, 1: return 2;')syscall(60, f(1));\n"
row L4 "a bad value and a good one: the label below has its own error" no "$E2:45: unknown name 'zz' $UK|$E2:59: expected ':', got return" "$(sw 'case zz, 1: case 2 return 2;')syscall(60, f(1));\n"
row L5 "a string, then a bad name" no "$E2:45: a case label must be an integer|$E2:50: unknown name 'yy' $UK" "$(sw 'case "a", yy: return 1;')syscall(60, f(1));\n"
row L6 "a variable" no "$E2:48: 'd' is a variable - a const context takes only constants" "$(sw 'case 1, d: return 1;')syscall(60, f(1));\n"
row L7 "no : after the last" no "$E2:50: expected ':', got return" "$(sw 'case 1, 2 return 1;')syscall(60, f(1));\n"
row L8 "no , between two" no "$E2:47: expected ':', got number 2" "$(sw 'case 1 2, 3: return 1;')syscall(60, f(1));\n"
row L9 "a range is no value" no "$E2:49: expected ':', got '.'" "$(sw 'case 6, 7..9: return 1;')syscall(60, f(1));\n"
row L10 "an array's size is one value" no "error:<source>:1:17: expected ']', got ','" 'var a: i64[1 + 1, 2];\nsyscall(60, 1);\n'
KF='fn kf<T, U>(a: T): i64 { return a; }\n'
row L13 "a call with type arguments is one value" no "error:<source>:3:45: unknown name 'kf' $UK|error:<source>:3:62: unknown name 'zz' $UK" "$KF$(sw 'case kf<i64, i64>(1), zz: return 1;')syscall(60, f(1));\n"
row L14 "... two compares of constants are two: 1 and 0" 55 - "$(sw 'case K < 7, K > (9): return 5;')syscall(60, f(1) + f(0) * 10);\n"

# a label with no `:`: said once, its body read, and the fn below stands outside this one
WW='fn g(): i64 { return ww; }\n'
W3="error:<source>:3:22: undefined variable 'ww' (missing include or enum?)"
XC="expected ':', got"
row L15 "no : before a {, behind a list" no "$E2:50: $XC '{'|$W3" "$(sw 'case 1, 2 { return 1; } case 3: return 2; default: return 0;')$WW"
row L16 "... no value there: that alone" no "$E2:48: $NC|$W3" "$(sw 'case 1, { return 1; } case 3: return 2; default: return 0;')$WW"
row L17 "... behind one value and default, a real error between them" no "$E2:47: $XC '{'|$E2:76: undefined variable 'zz' (missing include or enum?)|$E2:88: $XC '{'|$W3" "$(sw 'case 1 { return 1; } case 3: return zz; default { return 0; }')$WW"
row L18 "... in the jump table" no "$E2:47: $XC '{'|$E2:68: $XC '{'|$E2:97: undefined variable 'zz' (missing include or enum?)|$E2:109: $NC|$E2:131: $XC '{'|$W3" "$(sw 'case 1 { return 1; } case 2 { return 1; } case 3: return zz; case 4, { return 1; } default { return 0; }')$WW"
row L19 "no : before the switch's }" no "$E2:65: $XC '}'|$W3" "$(sw 'case 1: return 1; case 2')$WW"
row L20 "... no value there" no "$E2:66: $NC|$W3" "$(sw 'case 1: return 1; case 2,')$WW"
row L21 "... behind default" no "$E2:66: $XC '}'|$W3" "$(sw 'case 1: return 1; default')$WW"
row L22 "no : before a statement: a var, an if, a break, an assignment" no "$E2:47: $XC var|$E2:75: $XC if|$E2:91: undefined variable 'zz' (missing include or enum?)|$E2:104: $XC break|$E2:119: $XC identifier 'r'|$W3" "$(sw 'case 1 var x = 3; return x; case 2 if (d) { return zz; } case 3 break; default r = if (d) { 3 } else { 4 };')$WW"
row L23 "a refused if value, a ( left open, a refused call, each before a {" no "$E2:49: unknown name 'zz' $UK|$E2:92: expected ')', got '{'|$E2:111: unknown fn 'kf' $UK|$W3" "$(sw 'case if (zz) { 4 } else { 9 } { return 1; } case (1 { return 2; } case kf(1, n: 2 { return 3; } default: return 0;')$WW"
row L24 "=>, one more number and = in its place" no "$E2:47: $XC '='|$E2:71: $XC number 2|$E2:83: undefined variable 'zz' (missing include or enum?)|$E2:96: $XC '='|$W3" "$(sw 'case 1 => { return 1; } case 1 2: { return zz; } case 3 = { return 2; } default: return 0;')$WW"
row L25 "no : before another label" no "$E2:47: $XC case|$E2:73: $XC case|$W3" "$(sw 'case 1 case 2: return 1; default case 3: return 0;')$WW"
row L26 "a { typed for the :" no "$E2:47: $XC '{'|$E2:71: undefined variable 'zz' (missing include or enum?)|$W3" "$(sw 'case 1 { r = 5; case 2: return zz; default: return 0;')$WW"
row L27 "a body above a refused label has errors of its own" no "$E2:58: unexpected ';'|$E2:68: $NC|$E2:97: undefined variable 'yy' (missing include or enum?)|$W3" "$(sw 'case 5: return 1 +; case 1, { return 1; } case 3: return yy;')$WW"
row L28 "in a generic nothing calls" no "error:<source>:1:58: $XC '{'|error:<source>:1:82: $NC" "fn g<T>(x: T, d): i64 { switch (d) { case offsetof(T, a) { return x.a; } case 3, { return 2; } default: return x.b; } return 9; }\nsyscall(60, 7);\n"
row L29 "a ( left open in a switch in a case: its value is read past both" no "$E2:68: a tuple in a const context - a const is one value (take a tuple at run time: \`var t = ( .. );\`)|$E2:105: undefined variable 'zz' (missing include or enum?)|$W3" "$(sw 'case 1: { switch (r) { case (4 + 1: break; } } case 2, 3: return zz; default: return 0;')$WW"
row L30 "no : between two labels: that alone" no "$E2:46: $XC ';'|$W3" "$(sw 'case 1; case 2: return 1;')$WW"
row L31 "... in the jump table" no "$E2:46: $XC ';'|$W3" "$(sw 'case 1; case 2: return 1; case 3: return 2; case 4: return 3;')$WW"
row L32 "a refused head, then two labels with no body between: that alone" no "error:<source>:1:26: expected ')', got '{'|error:<source>:2:22: undefined variable 'ww' (missing include or enum?)" "fn f(d): i64 { switch (d { case 1: case 2: return 1; } return 9; }\n$WW"

# the body of `case 6, 7:` is there once: the image grows by one compare, not by a second body
B='r = r * 3 + d; r = r ^ d * 5; r = r + d * 7; r = r - d / 3; r = r * 9 + d; r = r ^ d * 11; r = r + d * 13; r = r * 15 - d;'
# many <a fn's text, @ its number>: 40 of it, for `size`
many() {
    i=0
    while [ "$i" -lt 40 ]; do echo "$1" | sed "s/@/$i/"; i=$((i + 1)); done > "$T/s.cyr"
    echo 'syscall(60, 0);' >> "$T/s.cyr"
}
size() { CYRIUS_WX=0 "$T/cc/$1.emit" < "$T/s.cyr" 2> /dev/null | wc -c | tr -d ' '; }   # no pages of 64 KiB between code and data
for d in $LEGS; do
    l=$(drv "$d" label)
    z=""
    for v in "case 6: $B$B$B$B" "case 6, 7: $B$B$B$B" "case 6: $B$B$B$B case 7: $B$B$B$B"; do
        many "fn f@(d): i64 { var r = 0; switch (d) { $v } return r; }"
        z="$z $(size "$d")"
    done
    # shellcheck disable=SC2086 # the three sizes
    set -- $z
    if [ "$1" -gt 0 ] && [ $((($2 - $1) * 4)) -lt $(($3 - $1)) ]; then ok "L11 ($l): one body for a list: $1, $2 and $3 bytes for one label, a list, two labels"
    else bad "L11 ($l): a list's body is not there once: $1, $2 and $3 bytes for one label, a list, two labels"; fi
    [ "$(drv "$d" backend)" = x86 ] || continue
    # 4 bytes for a table's entry, or a compare and a jump
    many "fn f@(d): i64 { switch (d) { case $(seq -s ', ' 1 100): return 1; } return 0; }"
    a=$(size "$d")
    many "fn f@(d): i64 { switch (d) { case $(seq -s ', ' 10 10 1000): return 1; } return 0; }"
    b=$(size "$d")
    if [ "$a" -gt 0 ] && [ $((b - a)) -gt 40000 ]; then ok "L12 ($l): 100 near values in one label are a table: $a bytes, $b for 100 far ones"
    else bad "L12 ($l): 100 near values in one label are no table: $a bytes, $b for 100 far ones"; fi
done

echo "T. what a list does"
TC=tests/tcyr/crossos/switch_value_list.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
# judged <row> <exit> <output>: the file's own verdict; each of its red rows is one here
judged() {
    n=$(tr -d '\r' < "$3" | sed -n 's/^\([0-9]*\) passed, 0 failed.*/\1/p')
    if [ "$2" -eq 0 ] && [ "${n:-0}" -ge 99 ]; then ok "$1: $n rows"; return 0; fi
    tr -d '\r' < "$3" | sed -n 's/^  FAIL: //p' | head -20 > "$T/red"
    while read -r l; do bad "$1: $l"; done < "$T/red"
    bad "$1: exit $2, '$(tail -1 "$3" | tr -d '\r')' (want 99 rows)"
    [ "$2" -ne 124 ] || hung=1
}
for m in "" CYRIUS_RELEASE=1 CYRIUS_DCE=1 CYRIUS_BOUNDS=1; do
    [ "$hung" = 0 ] || break
    if [ -n "$m" ]; then export "${m?}"; fi
    rc=0; timeout 120 "$CC" < "$TC" > "$T/tc" 2> "$T/err" || rc=$?
    unset CYRIUS_RELEASE CYRIUS_DCE CYRIUS_BOUNDS
    if [ "$rc" != 0 ] || grep -qaE '^(error|warning)' "$T/err"; then bad "T (x86${m:+, $m}): rc $rc: $(grep -aE -m1 '^(error|warning)' "$T/err")"; continue; fi
    chmod +x "$T/tc"
    x=0; timeout 60 "$T/tc" > "$T/tc.txt" 2>&1 || x=$?
    judged "T (x86${m:+, $m})" "$x" "$T/tc.txt"
done
for d in $LEGS; do
    [ "$hung" = 0 ] || break
    [ "$d" = main ] && continue
    l=$(drv "$d" label)
    rc=0; timeout 120 "$T/cc/$d.emit" < "$TC" > "$T/tc.$l" 2> "$T/err" || rc=$?
    if [ "$rc" != 0 ] || grep -qaE '^(error|warning)' "$T/err"; then bad "T ($l): rc $rc: $(grep -aE -m1 '^(error|warning)' "$T/err")"; continue; fi
    if ! drv_runs "$d"; then ok "T ($l): compiled"; continue; fi
    x=0; DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/tc.$l" > "$T/tc.txt" 2>&1 < /dev/null || x=$?
    judged "T ($l)" "$x" "$T/tc.txt"
done

# em <place> <has|have> <the labels> <the line to write; d: a default stands there> [error]: the message
em() {
    if [ "$2" = has ]; then a="does"; b="it does"; c=""; else a="do"; b="they do"; c="s"; fi
    if [ "$4" = d ]; then w="remove the label$c for \`default:\` to run"; else w="write \`$4:\` for one body"; fi
    printf '%s\n' "${5:-warning}:<source>:$1: '$3' $2 no body and $a not fall through - $w, or \`$3: { }\` if $b nothing"
}
FILED='include "lib/syscalls.cyr"
fn is_weekend(day): i64 {
    switch (day) {
        case 6: case 7: return 1;
        default: return 0;
    }
    return 9;
}
fn main(): i64 { return is_weekend(6); }
sys_exit_group(main());
'
echo "E. a label with no body before another label"
row E1 "the filed program" 9 "$(em 4:9 has "case 6" "case 6, 7")" "$FILED"
"$CC" < "$T/p.cyr" 2>&1 > /dev/null | sed -n 2,3p > "$T/got" || true
printf '            case 6: case 7: return 1;\n            ^\n' > "$T/want"
if cmp -s "$T/got" "$T/want"; then ok "E1 the line and its caret"; else bad "E1 the line and its caret: $(tr '\n' '|' < "$T/got")"; fi
row E2 "... called with 7" 1 "$(em 4:9 has "case 6" "case 6, 7")" "$(echo "$FILED" | sed 's/is_weekend(6)/is_weekend(7)/')\n"
FLAG=--strict
row E3 "... under --strict" no "$(em 4:9 has "case 6" "case 6, 7" error)" "$FILED"
FLAG=""
row E4 "an assignment for a body" 9 "$(em 2:40 has "case 1" "case 1, 2")" "$(sw 'case 1: case 2: r = 5;')syscall(60, f(1));\n"
row E5 "five labels, the jump table: one line" 9 "$(em 2:40 have "case 1, 2, 3, 4" "case 1, 2, 3, 4, 5")" "$(sw 'case 1: case 2: case 3: case 4: case 5: return 1; default: return 0;')syscall(60, f(2));\n"
row E6 "before default" 9 "$(em 2:40 has "case 1" d)" "$(sw 'case 1: default: return 8;')syscall(60, f(1));\n"
row E7 "two before default" 9 "$(em 2:40 have "case 1, 2" d)" "$(sw 'case 1: case 2: default: return 8;')syscall(60, f(2));\n"
row E8 "twice in one switch" 1 "$(em 2:40 has "case 1" "case 1, 2")|$(em 2:66 has "case 3" "case 3, 4")" "$(sw 'case 1: case 2: return 1; case 3: case 4: return 2; default: return 0;')syscall(60, f(2));\n"
row E9 "a list, then a list" 1 "$(em 2:40 has "case 1, 2" "case 1, 2, 3, 4")" "$(sw 'case 1, 2: case 3, 4: return 1; default: return 0;')syscall(60, f(4));\n"
row E10 "a switch in a case" 4 "$(em 2:61 has "case 1" "case 1, 2")" "$(sw 'case 2: switch (d) { case 1: case 2: return 4; } case 3: return 1; default: return 0;')syscall(60, f(2));\n"
CF='const fn kf(a: i64, n: i64): i64 { return a + n; }\n'
row E11 "values as they are written" 1 "$(em 3:40 have "case K, 0 - 4" "case K, 0 - 4, (1 + 1)")" "$CF$(sw 'case K: case 0 -   4: case (1 + 1): return 1; default: return 0;')syscall(60, f(2));\n"
row E12 "a named argument and an if value among four" 1 "$(em 3:40 have "case kf(1, n: 2), if (1) { 4 } else { 9 }, 5" "case kf(1, n: 2), if (1) { 4 } else { 9 }, 5, 6")" "$CF$(sw 'case kf(1, n: 2): case if (1) { 4 } else { 9 }: case 5: case 6: return 1; default: return 0;')syscall(60, f(6));\n"
GS='switch (d) { case 1: case 2: return 1; default: return 0; } return 9; }\n'
row E13 "a generic at two types: one line" 1 "$(em 1:38 has "case 1" "case 1, 2")" "fn g<T>(x: T, d): i64 { ${GS}var b: i8 = 3;\nsyscall(60, g(5, 2) * g<i8>(b, 2));\n"
row E14 "an #inline fn called twice: one line" 3 "$(em 2:40 has "case 1" "case 1, 2")" "#inline\nfn g(d): i64 { var r = 1; switch (d) { case 1: case 2: r = 3; default: r = 2; } return r; }\nfn m(): i64 { return g(1) * g(2); }\nsyscall(60, m());\n"
row E15 "a closure" 9 "$(em 3:42 has "case 1" "case 1, 2")" "include \"lib/alloc.cyr\"\ninclude \"lib/fnptr.cyr\"\nfn m(): i64 { var f = |d| { switch (d) { case 1: case 2: return 1; default: return 0; } return 9; }; return fncall1(f, 1); }\nsyscall(60, m());\n"
row E16 "outside every fn" 1 "$(em 3:14 has "case 1" "case 1, 2")" "var x = 0;\nx = 1;\nswitch (x) { case 1: case 2: x = 7; }\nsyscall(60, x);\n"
row E17 "a refused value, then a label: that alone" no "$E2:45: unknown name 'zz' $UK" "$(sw 'case zz: case 7: return 1;')syscall(60, f(7));\n"
row E18 "... in the middle of three" no "$E2:53: unknown name 'zz' $UK" "$(sw 'case 1: case zz: case 7: return 1;')syscall(60, f(7));\n"
row E19 "a comment is no body" 9 "$(em 2:40 has "case 1" "case 1, 2")" "$(sw 'case 1: # nothing here\n case 2: return 1;')syscall(60, f(1));\n"
row E20 "nor is one that #ifdef takes out" 9 "$(em 2:40 has "case 1" "case 1, 2")" "$(sw 'case 1:\n#ifdef NO_SUCH_FLAG\n return 5;\n#endif\n case 2: return 1;')syscall(60, f(1));\n"
FLAG=--strict
row E21 "--strict, a generic nothing calls: a body that is all of T is one" 7 - "fn g<T>(x: T, d): i64 { switch (d) { case 1: return x.a; case 2: return 1; default: return x.b; } return 9; }\nsyscall(60, 7);\n"
row E22 "... and three labels with none are one line, at the first" no "$(em 1:38 have "case 1, 2" "case 1, 2, sizeof(T)" error)" "fn g<T>(x: T, d): i64 { switch (d) { case 1: case 2: case sizeof(T): return x.a; default: return x.b; } return 9; }\nsyscall(60, 7);\n"
row E23 "... and a label that is an offset in T is no error of its own" no "$(em 1:38 has "case offsetof(T, a)" "case offsetof(T, a), 9" error)" "fn g<T>(x: T, d): i64 { switch (d) { case offsetof(T, a): case 9: return 1; default: return x.b; } return 9; }\nsyscall(60, 7);\n"
row E24 "... where a bad name is one" no "error:<source>:1:43: unknown name 'zz' $UK" "fn g<T>(x: T, d): i64 { switch (d) { case zz: case 9: return 1; default: return x.b; } return 9; }\nsyscall(60, 7);\n"
FLAG=""
row E25 "a space" 1 "$(em 2:40 has "case ' '" "case ' ', 9")" "$(sw "case ' ': case 9: return 1; default: return 0;")syscall(60, f(9));\n"
row E26 "a # and a space, a tab, a quote after a \\, a space inside a call" 1 "$(em 3:40 have "case '#', ' ', '\\t', '\\'' + 1" "case '#', ' ', '\\t', '\\'' + 1, kf(' ', n: '#')")" "$CF$(sw "case '#', ' ': case '\\\\t'  : case '\\\\''  + 1: case kf(' ', n: '#'): return 1; default: return 0;")syscall(60, f(67));\n"
V=$(seq -s ', ' 10 10 3000)
row E27 "300 values: each is there" 1 "$(em 2:40 has "case $V" "case $V, 7")" "$(sw "case $V: case 7: return 1; default: return 0;")syscall(60, f(7));\n"
V=$(printf '%0960d' 0)
row E28 "a value of 970 digits is cut, and says so" 1 "$(em 2:40 has "case $V .." "case $V .., 7")" "$(sw "case ${V}0000000000: case 7: return 1; default: return 0;")syscall(60, f(7));\n"
FLAG=--strict
OF='offsetof(T, a)'
row E29 "... a bad name beside an offset in T: that alone, in front of it and behind" no "error:<source>:1:60: unknown name 'zz' $UK|error:<source>:1:125: unknown name 'yy' $UK" "fn g<T>(x: T, d): i64 { switch (d) { case $OF + zz: case 9: return x.a; default: return x.b; } switch (d) { case yy + $OF: case 9: return 1; } return 9; }\nsyscall(60, 7);\n"
row E30 "... an offset in T beside constants and its size: said" no "$(em 3:51 have "case $OF + L, A + $OF, $OF + sizeof(T) + E.A" "case $OF + L, A + $OF, $OF + sizeof(T) + E.A, 9" error)" "enum E { A = 1; }\n\nfn g<T>(x: T, d): i64 { const L = 3; switch (d) { case $OF + L: case A + $OF: case $OF + sizeof(T) + E.A: case 9: return x.a; default: return x.b; } return 9; }\nsyscall(60, 7);\n"
row E31 "... a string beside one is no label to write" 7 - "fn g<T>(x: T, d): i64 { switch (d) { case $OF + \"s\": case 9: return x.a; default: return x.b; } return 9; }\nsyscall(60, 7);\n"

echo "N. nothing is meant"
row N1 "an empty block" 9 - "$(sw 'case 6: { } case 7: return 1; default: return 0;')syscall(60, f(6));\n"
row N2 "a break" 9 - "$(sw 'case 6: break; case 7: return 1; default: return 0;')syscall(60, f(6));\n"
row N3 "the last label" 9 - "$(sw 'case 7: return 1; case 6:')syscall(60, f(6));\n"
row N4 "the last label is default" 9 - "$(sw 'case 7: return 1; default:')syscall(60, f(6));\n"
row N5 "the only label" 9 - "$(sw 'case 6:')syscall(60, f(6));\n"
row N6 "a list" 1 - "$(sw 'case 6, 7: return 1; default: return 0;')syscall(60, f(6));\n"
FLAG=""

if [ "$GATE_ROWS" -lt 450 ] && [ "$GATE_FAILS" = 0 ]; then bad "only $GATE_ROWS rows ran (floor 450)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $GATE_ROWS rows: a list gives its values one body, a value's first body is its body, and a label with no body before another is said, on every target"
