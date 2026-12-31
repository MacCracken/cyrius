#!/bin/sh
# tests/gates/frontend/closure_captured_struct_word.sh — 6.8.5
#
# IN A CLOSURE, THE BARE NAME OF A CAPTURED STRUCT WHERE A WORD IS WANTED IS REFUSED (docs/development/issues/
# 2026-12-25-a-captured-struct-by-its-bare-name-is-an-address.md; the user's decision D4, 2026-12-25; for an inline `Str` and a
# slice an agent default, a3).
#
# THE DEFECT (6.8.4 and before, every target). `100 - s` with `var s = K3 { 5, 6, 7 };` was 95 in the fn and, in a closure
# that captured s, 100 minus the address of the closure's copy, with no message. Now: "'s' is the address of the closure's
# copy here - write `&s` for the address, or a field: `s.x`".
# 6.8.8 (agent default b51): a `Str` HANDLE (`var s = str_from("ab");`) behind `- * / % << >>` or a unary `-` / `~` was the address of
# its header with no message; it is refused too, in words that are true of it (K10). Elsewhere a handle is its word (K7, K11).
#
# THE FIX. The read notes the name (`_cwp_note`, src/frontend/parse/expr/closure.cyr), what reads it as the struct takes the
# note back (`_cwp_take`), and what is left at the end of the statement is refused (`_cwp_end`).
#
# ROWS. F: the reported program, as it was filed. P: each place that wants a word, one closure each, refused with that one line
# and no other on x86_64; the same line with `&s` builds, and the word that arrives is the copy's address. Q: all the places
# in one program, for every target: as many errors as places; and the `&s` program's sum where it runs. K: the kinds of
# struct, and the field each message names. O: what was refused before keeps its own one line. W: an error elsewhere in the
# statement hides a refusal only when it comes after the name; one in a body does not. G: generics - a struct of T is judged
# at each T, in the fn's own i64 body when something calls it. U: beside a fn nothing defines there is no second error.
# A: a closure made in a coroutine. N: `return s;`, --syntax-only, a statement of thousands. T: tests/tcyr/crossos/
# closure_captured_struct_word.tcyr, what still means the struct or its word, on every target.
#
# mutant: nothing_noted src/frontend/parse/expr/closure.cyr _cwp_note "    if (_panic + _syntax_only != 0) { return 0; }" => "    if (_panic + _syntax_only != 9) { return 0; }" -> "F1 "
# mutant: str_slot_not_taken src/frontend/parse/decl/struct_copy.cyr _istr_ra " else { _cwp_take(S, TOKVAL(S, _istr_ti)); }" => "" -> "T (x86"
# mutant: pointer_slot_not_taken src/frontend/parse/decl/struct_copy.cyr _spd_ra "_cwp_take(S, noff); return _cl_cap_amp(S, noff);" => "return _cl_cap_amp(S, noff);" -> "T (x86"
# mutant: operand_not_taken src/frontend/parse/expr/term.cyr _OP_OPERAND_ADDR "_cwp_takec(S, 0 - 1000000 - svar); " => "" -> "T (x86"
# mutant: slice_not_taken src/frontend/parse/expr/wide.cyr _slv_put "            if (_slv_k == 4) { _cwp_takec(S, _slv_v); }\n" => "" -> "T (x86"
# mutant: returned_name_refused src/frontend/parse/expr/closure.cyr _cwp_note "    if (_cl_cap_retv(S, ti) == 1) { return 0; }\n" => "" -> "T (x86"
# mutant: second_line_said src/frontend/parse/expr/closure.cyr _cwp_end "if (L64(_cwp_e(i) + 8) == now) { " => "if (L64(_cwp_e(i) + 8) <= now) { " -> "O7 "
# mutant: tuple_noted src/frontend/parse/expr/closure.cyr _cwp_note "        if (_tup_is(S, 0 - t) + _dyn_is(S, 0 - t) != 0) { return 0; }\n" => "" -> "O8 "
# mutant: body_error_hides src/frontend/parse/expr/closure.cyr _cwp_end "S64(_cwp_e(i) + 8, _err_n); }" => "i = i; }" -> "W2 "
# mutant: closure_has_no_end src/frontend/parse/expr/factor.cyr _pf_closure "    _cwp_end(S, cl_cw, cl_ce);" => "" -> "W3 "
# mutant: base_judged_at_once src/frontend/parse/expr/closure.cyr _cwp_say "if (_gtw_used(fi) == 0)" => "if (_gtw_used(fi) == 9)" -> "G1 "
# mutant: names_of_the_base src/frontend/parse/expr/closure.cyr _cwp_say "_cwp_least(S, tf, t)" => "_cwp_least(S, fi, t)" -> "G8 "
# mutant: names_where_it_ends src/frontend/parse/expr/closure.cyr _cwp_say "_cwp_least(S, tf, t)" => "_cwp_least(S, _gtw_tf(fi), t)" -> "G15 "
# mutant: closure_ends_the_replay src/frontend/parse/expr/pexpr.cyr _gtw_cl_enter "    var tf = _gtw_tf(b);" => "    var tf = b;" -> "G8 "
# mutant: held_at_every_t src/frontend/parse/expr/closure.cyr _cwp_say "if (_cwp_least(S, tf, t) <= 8)" => "if (_cwp_least(S, tf, t) <= 99)" -> "G11 "
# mutant: held_without_t src/frontend/parse/expr/closure.cyr _cwp_least "    if (_gtd_dep(S, fi, t, t + 1) == 0) { return 9; }" => "" -> "G14 "
# mutant: written_type_unread src/frontend/parse/expr/closure.cyr _cwp_least "if (_lsz_gen(S, d + 2) > 0)" => "if (1 == 0)" -> "G11 "
# mutant: copy_unread src/frontend/parse/expr/closure.cyr _cwp_least "while (d >= 0 && " => "while (1 == 0 && " -> "G11 "
# mutant: second_argument_unread src/frontend/parse/expr/closure.cyr _lsz_t "    if (k > 0) { z1 = " => "    if (k > 0) { a = " -> "G11 "
# mutant: argument_of_an_instance src/frontend/parse/expr/closure.cyr _lsz_c "    if (c < 0) { return _tn_bytes(S, _tn_from_rc(c)); }" => "    if (c < 0) { return m; }" -> "G11 "
# mutant: plain_field_unread src/frontend/parse/expr/closure.cyr _lsz_g "        else { z = z + FIELDSZ(S, GETFTYPE(S, g - 1, i)); }" => "" -> "G11 "
# mutant: pointer_field_unread src/frontend/parse/expr/closure.cyr _lsz_t "    if (TOKTYP(S, a) == 8) { return 8; }" => "    if (TOKTYP(S, a) == 8) { return 0; }" -> "G11 "
# mutant: sized_at_an_i64 src/frontend/parse/expr/closure.cyr _cwp_least "    var m = 1;" => "    var m = 8;" -> "G12 "
# mutant: no_empty_struct src/frontend/parse/expr/closure.cyr _cwp_least "{ m = 0; }" => "{ }" -> "G13 "
# mutant: held_never_said src/frontend/parse/expr/pexpr.cyr _gtw_say "if (k < 0) { _cwp_err(S, t, 0 - 1 - k); }" => "if (k < 0) { t = t; }" -> "G2 "
# mutant: said_per_instance src/frontend/parse/expr/closure.cyr _cwp_err "    if (_tn_once(S, t) == 0) { return 0; }" => "" -> "G4 "
# mutant: undefined_callee_too src/frontend/parse/fn/sig.cyr _arg_push_snap "        _cwp_arg(S, fi, noff, st, en);" => "" -> "U1 "
# mutant: late_enum_is_undefined src/frontend/parse/expr/closure.cyr _cwp_arg "        if (_fn_enum_var(S, noff) == 1) { return 0; }\n" => "" -> "U3 "
# mutant: refused_twice src/frontend/parse/expr/closure.cyr _cwp_arg "    if (_err_n == en) {" => "    if (_err_n >= en) {" -> "O10 "
# mutant: passed_as_first_word src/frontend/parse/expr/callee.cyr _icall_word "    if (_cwp_is(S, t) == 1) { return 0; }" => "" -> "P11 "
# mutant: said_by_syntax_only src/frontend/parse/expr/closure.cyr _cwp_note "_panic + _syntax_only" => "_panic" -> "N2 "
# mutant: notes_not_moved src/frontend/parse/expr/closure.cyr _cwp_grow "i < _cwp_n * 4" => "i < _cwp_n" -> "N3 "
# mutant: operand_takes_inner_note src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (bare == 0) { ev = 0 - 1; }\n" => "" -> "P50 "
# mutant: handle_not_noted src/frontend/parse/expr/closure.cyr _cwp_strh "    if (_cl_snap_type(esl) >= 0) { return 0; }" => "    if (_cl_snap_type(esl) >= 0 - 99999) { return 0; }" -> "K10 "
# mutant: handle_operand_not_taken src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (fi >= 0) { _cwp_opd(S, rb); }\n" => "" -> "K11 "
# mutant: a_pointer_to_one_refused src/frontend/parse/expr/closure.cyr _cwp_strh "    if (_cl_snap_ptrp(esl) == 1) { return 0; }\n" => "" -> "K13 "
# mutant: a_left_operand_refused src/frontend/parse/expr/closure.cyr _cwp_strh "    if (e >= 2) { return 0; }" => "" -> "K13 "
# mutant: a_pointers_distance_refused src/frontend/parse/expr/closure.cyr _cwp_strh "            if (_hl_name_pw(S, TOKVAL(S, a - 2)) != 0) { return 0; }\n" => "" -> "K13 "
# mutant: an_address_of_a_name_refused src/frontend/parse/expr/closure.cyr _cwp_strh "            if (TOKTYP(S, a - 3) == 27) { return 0; }\n" => "" -> "K13 "
# mutant: a_dereference_refused src/frontend/parse/expr/closure.cyr _cwp_strh "elif (t == 8) { if (e != 1) { if (e != 11) { if (e != 29) { return 0; } } } }" => "" -> "K13 "
# mutant: handle_said_by_syntax_only src/frontend/parse/expr/closure.cyr _cwp_strh "_panic + _syntax_only" => "_panic" -> "N2h "
# mutant: untyped_operand_refused src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (fi >= 0) { _cwp_opd(S, rb); }" => "    if (str == 1) { _cwp_opd(S, rb); }" -> "K12 "
# mutant: distance_refused src/frontend/parse/expr/closure.cyr _cwp_strh "            if (_hl_name_ty(S, TOKVAL(S, a - 2)) != 0) { return 0; }\n" => "" -> "K11 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=closure_captured_struct_word
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX CYRIUS_DIAG_UNBUFFERED
export CYRIUS_ASYNC=1
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
skips=0
mkdir -p "$T/cc"

HD='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fnptr.cyr"
include "lib/vec.cyr"
include "lib/slice.cyr"
include "lib/tagged.cyr"
struct K1 { x; }
struct K3 { x; y; z; }
struct F2 { a; b; }
struct Bx<T> { v: T; n; }
struct P2<T> { a: T; b: T; }
struct Far { lat: f64; lon: f64; }
union Un { a: i64; b: i64[3]; }
enum Sh: union { Ci(i64); Re(i64); }
trait Shape { fn area(self): i64; }
impl Shape for K3 { fn area(self): i64 { return self.x * self.y; } }
impl K3 { fn wd(self, k): i64 { return k; } }
var g_buf: i64[8];
var gn = 0;
fn rd(p): i64 { return p; }
fn at(p): i64 { return load64(p + 8); }
fn rdi(p: i64): i64 { return p; }
fn rd3(a, b, c): i64 { return b; }
fn rdd(p, k = 3): i64 { return p; }
#inline
fn rin(p): i64 { return p; }
fn F2_sub(a: F2, b): i64 { return b; }
fn K3_sub(a: K3, b): i64 { return b; }
#inline
fn F2_add(a: F2, b): i64 { return b; }
'
SETK='var s = K3 { 5, 6, 7 }; var o = K3 { 8, 9, 1 };'
SETS='var s: Str = Str { "abcd", 6 }; var o: Str = str_from("ab");'
SETL='var s: [u8] = 0; slice_set(&s, &g_buf, 6); var o: [u8] = 0; slice_set(&o, &g_buf, 3);'
WITH='var fp = &rd; var cl = |z| z; var v = vec_new(); var me = K3 { 1, 1, 1 };'
MSG="' is the address of the closure's copy here - write \`&"

# comp <compiler> <source> <out> [flag]: rc is its status, got its error and warning lines
comp() {
    rc=0
    timeout 120 "$1" ${4:+"$4"} < "$2" > "$3" 2> "$T/err" || rc=$?
    grep -aE '^(error|warning)' "$T/err" > "$T/got" || true
    N=$(wc -l < "$T/got" | tr -d ' ')
    [ ! -s "$3" ] || chmod +x "$3"
}
# want <field>: the one line a refusal of `s` is, without its place
want() { echo "'s$MSG""s\` for the address, or a field: \`s.$1\`"; }
said() { sed -n "${1:-1}p" "$T/got" | sed 's/^[a-z]*:[^:]*:[0-9]*:[0-9]*: //'; }
heads() { sed 's/^\([a-z]*:[^:]*:[0-9]*:[0-9]*\): .*/\1/' "$T/got" | tr '\n' ' '; }

echo "F. the reported program"
cat > "$T/f.cyr" <<'X'
include "lib/alloc.cyr"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
struct K3 { x; y; z; }
fn main(): i64 { alloc_init(); var s = K3 { 5, 6, 7 }; var a: i64[2]; a[0] = 4; a[1] = 6; var f = |x| 100 - s; var g = |x| x + a; return (100 - s == 95) + (fncall1(f, 0) == 95) * 2 + (0 + a == 4) * 4 + (fncall1(g, 0) == 4) * 8; }
syscall(60, main());
X
comp "$CC" "$T/f.cyr" "$T/f"
if [ "$rc" != 0 ] && [ "$N" = 1 ] && [ "$(cat "$T/got")" = "error:<source>:5:109: $(want x)" ]; then ok "F1 100 - s in the closure, at the name"
else bad "F1 rc $rc, $N lines: $(head -2 "$T/got")"; fi

# The places. <id>|<what is captured: K a struct, S an inline Str, L a slice; more than one: the row for each>|<statement>.
# `@` is the name; the statement leaves in r the word that arrived there.
cat > "$T/places" <<'X'
P1|K S L|r = 100 - (100 - @);
P2|K S L|r = 0 - 1 * @; r = 0 - r;
P3|K S L|r = &s; if (load64(8 + @) != 6) { r = 0; }
P4|K S L|if (0 != @) { r = &s; }
P5|K S L|if (1 && @) { r = &s; }
P6|K S L|while (r < @) { r = &s; }
P7|K S L|do { r = &s; } while (r < @);
P8|K S L|for (var i = 0; i < @; i = &s) { r = &s; }
P9|K S L|for (var i = 0; i < 1; i = i + @) { r = &s; }
P10|K S L|r = rd(@);
P11|K S L|r = callptr(fp, @);
P12|K S L|r = fncall1(fp, @);
P13|K S L|r = fncall1(cl, @);
P14|K S L|r = callptr(&rd, @);
P15|K S L|r = rd(((@)));
P16|K S L|r = rd3(1, @, 2);
P17|K S L|r = rd3(a: 1, c: 2, b: @);
P18|K S L|r = rdd(@);
P19|K S L|r = rin(@);
P20|K S L|r = me.wd(@);
P21|K S L|vec_push(v, @); r = vec_get(v, 0);
P22|K S L|var d = || rd(@); r = fncall0(d) - &s; if (r != 0) { r = &s; }
P23|K S L|var d = |y| { return at(@) + y; }; r = &s; if (fncall1(d, 1) != 7) { r = 0; }
P24|K S L|var d = |y| |z| at(@) + y + z; r = &s; if (fncall1(fncall1(d, 1), 1) != 8) { r = 0; }
P25|K S L|if (x == 1) { return 100 - @; } r = &s;
P29|K S L|if (x == 1) { return rd(@); } r = &s;
P26|K S L|defer { gn = rd(@); } r = &s;
P27|K S L|@unsafe { r = rd(@); }
P28|K S L|r = if (x == 0) { rd(@) } else { 0 };
P30|S L|var n = 0; n = @; r = n;
P31|S L|var n: i64 = @; r = n;
P32|S L|gn = @; r = gn;
P33|S L|var f: F2; f.a = @; r = f.a;
P34|S L|var f = F2 { @, 1 }; r = f.a;
P35|S L|var f = F2 { b: 1, a: @ }; r = f.a;
P36|S L|var a: i64[2]; a[1] = @; r = a[1];
P37|S L|var b[8]; store64(&b, @); r = load64(&b);
P38|S L|var b: i64[2]; var q: *i64 = &b; *q = @; r = *q;
P39|S L|var b: i64[2]; var q: *i64 = &b; q[1] = @; r = q[1];
P40|S L|var tt = (@, 1); r = tt.0;
P41|S L|var a, b = Ok(@); r = b;
P42|S L|var a = 0; var b = 0; a, b = Ok(@); r = b;
P43|S L|r = if (x == 0) { @ } else { 0 };
P44|S L|if (@) { r = &s; }
P45|S L|switch (@) { case 0: { r = 0; } default: { r = &s; } }
P46|S|var h: Str = if (x == 0) { @ } else { o }; r = h;
P47|L|var q = @; r = q;
P48|L|r = &s; if (@ + 8 == 8) { r = 0; }
P49|L|r = &s; if (slice_len(@) != 6) { r = 0; }
P50|K S L|var q = F2 { 1, 2 }; r = q - rd(@);
P51|K S L|var q = F2 { 1, 2 }; r = q + (0 + rd(@));
P52|K|r = s - rd(@);
X
NP=$(grep -c . "$T/places")
[ "$NP" -ge 52 ] || { echo "FAIL: $G: $NP places (floor 52)"; exit 1; }
setof() { case $1 in K) echo "$SETK" ;; S) echo "$SETS" ;; *) echo "$SETL" ;; esac; }
fldof() { case $1 in K) echo x ;; S) echo data ;; *) echo ptr ;; esac; }
# body <kind> <statement, the name written> <n>: a fn whose closure runs it and answers 11 when r is the copy's address
body() { echo "fn p$3(): i64 { $(setof "$1") $WITH var f = |x| { var r = 0; $2 return (r == &s) * 10 + (load64(r + 8) == 6); }; return fncall1(f, 0); }"; }
echo "$HD" > "$T/q.cyr"
echo "$HD" > "$T/a.cyr"
echo "P. each place that wants a word (x86_64)"
n=0
while IFS='|' read -r id kinds st; do
    red=""
    for k in $kinds; do
        n=$((n + 1))
        # shellcheck disable=SC1003
        bare=$(echo "$st" | sed 's/^@unsafe/\\unsafe/; s/@/s/; s/^\\unsafe/@unsafe/')
        addr=$(echo "$st" | sed 's/^@unsafe/\\unsafe/; s/@/\&s/; s/^\\unsafe/@unsafe/')
        body "$k" "$bare" "$n" >> "$T/q.cyr"
        body "$k" "$addr" "$n" >> "$T/a.cyr"
        { echo "$HD"; body "$k" "$bare" 0; echo 'alloc_init(); syscall(60, p0());'; } > "$T/p.cyr"
        comp "$CC" "$T/p.cyr" "$T/p"
        if [ "$rc" = 0 ] || [ "$N" != 1 ] || [ "$(said)" != "$(want "$(fldof "$k")")" ]; then red="$red [$k: rc $rc, $N lines: $(head -2 "$T/got" | tr '\n' ' ')]"; fi
        { echo "$HD"; body "$k" "$addr" 0; echo 'alloc_init(); syscall(60, p0());'; } > "$T/p.cyr"
        comp "$CC" "$T/p.cyr" "$T/p"
        x=0
        if [ "$rc" = 0 ] && [ "$N" = 0 ]; then timeout 20 "$T/p" > /dev/null 2>&1 || x=$?; else x="rc $rc: $(head -1 "$T/got")"; fi
        [ "$x" = 11 ] || red="$red [$k, with &s: $x, want 11]"
    done
    if [ -z "$red" ]; then ok "$id $st ($kinds)"; else bad "$id $st:$red"; fi
done < "$T/places"

echo "Q. all of them, every target"
{ printf 'fn all(): i64 { var n = 0;'; i=1; while [ "$i" -le "$n" ]; do printf ' if (p%s() == 11) { n = n + 1; }\n' "$i"; i=$((i + 1)); done
  echo ' return n; }'; echo 'alloc_init(); var e = all(); sys_exit(e);'; } > "$T/tail"
cat "$T/tail" >> "$T/q.cyr"
cat "$T/tail" >> "$T/a.cyr"
LEGS=""
for d in $(drv_distinct target); do
    l=$(drv "$d" label)
    qrc=0; drv_emit "$d" "$T/cc" || qrc=$?
    [ "$qrc" = 0 ] || { bad "Q ($l): $DRV_WHY"; continue; }
    LEGS="$LEGS $d"
    comp "$T/cc/$d.emit" "$T/q.cyr" "$T/q"
    m=$(grep -cF "$MSG" "$T/got" || true)
    if [ "$rc" != 0 ] && [ "$m" = "$n" ] && [ "$N" = "$n" ]; then ok "Q1 ($l): $n places, $n errors"
    else bad "Q1 ($l): rc $rc, $m of $N lines are the refusal, for $n places: $(grep -vF "$MSG" "$T/got" | head -2)"; fi
    comp "$T/cc/$d.emit" "$T/a.cyr" "$T/a"
    if [ "$rc" != 0 ] || [ "$N" != 0 ]; then bad "Q2 ($l): with &s: rc $rc: $(head -2 "$T/got")"; continue; fi
    qrc=0; drv_runs "$d" || qrc=$?
    if [ "$qrc" != 0 ]; then ok "Q2 ($l): with &s: compiled"; [ "$(drv "$d" runs)" = none ] || { echo "  SKIP: $l: $DRV_WHY"; skips=$((skips + 1)); }; continue; fi
    x=0; DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/a" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" = "$n" ]; then ok "Q2 ($l): with &s: the copy's address at all $n"; else bad "Q2 ($l): with &s: right at $x of $n"; fi
done

# one <id> <what> <the fns, and main's body in M> <the lines wanted, their place taken off; none: it builds> [<flag>]
one() {
    printf '%s\n%s\nalloc_init();\nvar e = go();\nsys_exit(e);\n' "$HD" "$3" > "$T/o.cyr"
    comp "$CC" "$T/o.cyr" "$T/o" "${5:-}"
    sed 's/^[a-z]*:[^:]*:[0-9]*:[0-9]*: //' "$T/got" > "$T/have"
    [ -z "$4" ] && : > "$T/need" || printf '%s\n' "$4" > "$T/need"
    if [ -z "$4" ]; then [ "$rc" = 0 ] || { bad "$1 $2: rc $rc: $(head -2 "$T/got")"; return 0; }
    elif [ "$rc" = 0 ]; then bad "$1 $2: BUILT"; return 0; fi
    if cmp -s "$T/have" "$T/need"; then ok "$1 $2"; else bad "$1 $2: $N lines: $(head -3 "$T/got" | cut -c1-200 | tr '\n' ' ')"; fi
}
# zero <row>: ... and the program that it built ends with 0, its values as in the fn
zero() {
    rc=0; ( ulimit -c 0; timeout 20 "$T/o" > /dev/null 2>&1 ) || rc=$?
    if [ "$rc" = 0 ]; then ok "$1 its values"; else bad "$1 its values: the program ends with $rc, not 0"; fi
}
c1() { echo "fn go(): i64 { $1 var f = |x| { $2 }; return fncall1(f, 0); }"; }
ref() { echo "'$1$MSG$1\` for the address, or a field: \`$1.$2\`"; }

echo "K. the kinds of struct, and the field that is named"
one K1 "a generic struct" "$(c1 'var b: Bx<i64> = Bx<i64> { 5, 6 };' 'return 1 + b;')" "$(ref b v)"
one K2 "a union" "$(c1 'var u: Un; u.a = 5;' 'return 1 + u;')" "$(ref u a)"
one K3 "an inline enum" "$(c1 'var e: Sh = Re(3);' 'return 1 + e;')" "$(ref e tag)"
one K4 "a struct of two f64" "$(c1 'var p = Far { 1.5, 2.5 };' 'return 1 + p;')" "$(ref p lat)"
one K5 "a by-value parameter" 'fn g(k: K3): i64 { var f = |x| 100 - k; return fncall1(f, 0); } fn go(): i64 { var s = K3 { 5, 6, 7 }; return g(s); }' "$(ref k x)"
one K6 "a struct of 9 bytes" "$(c1 'var b: Bx<i8> = Bx<i8> { 5, 6 };' 'return 1 + b;')" "$(ref b v)"
one K7 "a struct of 8 bytes, a handle and a Str handle are their word" "$(c1 'var a = K1 { 5 }; var h: K3 = alloc(24); var t: Str = str_from("ab");' 'return rd(a) + (rd(h) == 0) + (rd(t) == 0) - 5;')" ""
zero K7
# 6.8.8 (agent default b51): behind an operator that gives no address from one, a `Str` handle is refused as the inline `Str` is.
# Each statement alone: refused with one line; the same on `s.len` builds.
hs="' is the address of its Str's header here - write a field: \`s.data\`"
red=""
while IFS= read -r st; do
    for want_ in refused builds; do
        nm=s; [ "$want_" = refused ] || nm=s.len
        { echo "$HD"; c1 'var s = str_from("abcd");' "var r = 5; $(echo "$st" | sed "s/@/$nm/") return r;"; echo 'alloc_init(); var e = go(); sys_exit(e);'; } > "$T/o.cyr"
        comp "$CC" "$T/o.cyr" "$T/o"
        if [ "$want_" = refused ]; then [ "$rc" != 0 ] && [ "$N" = 1 ] && [ "$(said)" = "'s$hs" ] || red="$red [$st: rc $rc, $(head -1 "$T/got")]"
        else [ "$rc" = 0 ] && [ "$N" = 0 ] || red="$red [$st on s.len: rc $rc, $(head -1 "$T/got")]"; fi
    done
done <<'X'
r = x - @;
r = 100 - (@);
r = (x + 1) * @;
r = 100 / @;
r = 100 % @;
r = x << @;
r = x -% @;
r = -@;
r = ~@;
r -= @;
return x - @;
X
if [ -z "$red" ]; then ok "K10 a Str handle behind an integer operator (11 statements)"; else bad "K10 a Str handle behind an integer operator:$red"; fi
one K11 "a Str handle that is an operator fn's Str, its word or a distance is read" 'fn K3_mul(a: K3, b: Str): i64 { return b.len; } fn mk3(): K3 { var k = K3 { 1, 2, 3 }; return k; } '"$(c1 'var s = str_from("abcd"); var k = K3 { 1, 2, 3 };' 'var t: Str = s; if (s == 0) { return 1; } return k * s + mk3() * s - 4 + (t - s) + (s - s) + load64(s + 8) + load64(8 + s) - rd(s) + rd(s) - 12;')" ""
zero K11
one K12 "... and an operator fn's untyped parameter, whatever its left operand is" 'struct HK { k: K3; } fn K3_mul(a: K3, b): i64 { return load64(b + 8); } fn mk3(): K3 { var k = K3 { 1, 2, 3 }; return k; } '"$(c1 'var s = str_from("abcd"); var k = K3 { 1, 2, 3 }; var h: HK; h.k = k; var pk: *K3 = &k;' 'return k * s + mk3() * s + (k) * s + h.k * s + *pk * s + mk3() * (s) - 24;')" ""
zero K12
one K13 "... and where no operator stands before the name for it: a \`*Str\`, \`s * 0\`, \`u - s\` of a pointer, \`&n - s\`, \`*s\`" "$(c1 'var s = str_from("abcd"); var n = 3; var p: *Str = 0; var u: *u8 = s;' 'var d: Str = *s; return (x - p) + (x - s * 0) + (u - s) + (&n - s) * 0 + d.len - 4;')" ""
zero K13
one K8 "two in one expression: each has its line" "fn go(): i64 { $SETK var f = |x| x + s + o; return fncall1(f, 0); }" "$(ref s x)
$(ref o x)"
# 6.8.7 (the user's D3): the first operand of an expression body is judged as behind a `return` (O3), so `s == o` has O3's one line
one K9 "the first operand of an expression body" "fn go(): i64 { $SETK var f = |x| s == o; return fncall1(f, 0); }" "a struct value cannot be used as an integer - 's' is the struct 'K3'"

echo "O. what was refused before keeps its one line"
one O1 "an i64 parameter" "$(c1 "$SETK" 'return rdi(s);')" "a struct value cannot be passed to an integer parameter - 's' is the struct 'K3', passed to parameter 'p' of 'rdi'"
one O2 "a bare condition" "$(c1 "$SETK" 'if (s) { return 1; } return 2;')" "a struct value cannot be used as an integer - 's' is the struct 'K3'"
one O3 "on the left of a compare" "$(c1 "$SETK" 'return s == 5;')" "a struct value cannot be used as an integer - 's' is the struct 'K3'"
one O4 "into an i64" "$(c1 "$SETK" 'var w: i64 = s; return w;')" "cannot initialise 'w: i64' from 's', which is the struct 'K3' - declare 'w: K3' or bind a field"
one O5 "n -= s" "$(c1 "$SETK" 'var n = 9; n -= s; return n;')" "cannot assign 'n' from 's', which is the struct 'K3' - declare 'n: K3' or bind a field"
one O6 "a slice of another width" "$(c1 "$SETL" 'var r: [i64] = s; return r.len;')" "slice 's' has 1-byte elements and goes into a slice of 8-byte ones - a length counts elements, so give this one its own: slice_set(&dst, slice_ptr(&src), n)"
one O7 "a slice plus 1 into a slice" "$(c1 "$SETL" 'var r: [u8] = 1 + s; return r.len;')" "this value has no length - write slice_set(&r, p, n)"
one O8 "a tuple on both sides" "$(c1 'var a = (1, 2); var b = (3, 4);' 'return a == b;')" "tuple 'a' used as a value - take an element (\`t.0\`) or copy it whole into a tuple"
one O9 "a dyn" "$(c1 "$SETK var d: dyn Shape = &s; var e: dyn Shape = &o;" 'return d == e;')" "dyn Shape 'd' used as a value - call one of its methods, or copy it whole into a dyn"
one O10 "a *i64 parameter, refused before the value is read" "fn rp(p: *i64): i64 { return load64(p); }
$(c1 "$SETK" 'return rp(s);')" "cannot pass 's' to a parameter that is not a pointer to its struct type in a call to 'rp' - pass &s for its address"

echo "W. another error in the statement"
one W1 "before the name: both are said" "$(c1 "$SETK" 'return zz + rd(s);')" "undefined variable 'zz' (missing include or enum?)
$(ref s x)"
one W2 "in a loop's body: the condition's and the step's are said" "$(c1 "$SETK" 'for (var i = 0; i < rd(s); i = i + rd(o)) { zz = 1; } return 0;')" "$(ref s x)
$(ref o x)
undefined variable 'zz'"
one W3 "after a closure's expression body: both are said" "$(c1 "$SETK" 'return rd3(fncall1(|y| rd(s), 1), zz, 1);')" "$(ref s x)
undefined variable 'zz' (missing include or enum?)"
one W4 "in a closure's body, beside a name before it" "$(c1 "$SETK" 'return rd3(s, fncall1(|y| { zz = 1; return y; }, 1), 1);')" "$(ref s x)
undefined variable 'zz'"

echo "G. generics"
P2='var p: P2<T>; p.a = v; p.b = v; var f = |x| rd(p) & 255; return fncall1(f, 0);'
one G1 "a struct of T, called at i8 alone, where it has 2 bytes" "fn g<T>(v: T): i64 { $P2 } fn go(): i64 { var k: i8 = 7; return g<i8>(k); }" ""
x=0; timeout 20 "$T/o" > /dev/null 2>&1 || x=$?
[ "$x" = 7 ] && ok "G1 it runs: 7" || bad "G1 it runs: exit $x, want 7"
one G2 "... called at i64 too" "fn g<T>(v: T): i64 { $P2 } fn go(): i64 { var k: i8 = 7; return g<i8>(k) + g(7); }" "$(ref p a)"
one G3 "... at i64 by another generic that is called" "fn g<T>(v: T): i64 { $P2 } fn h<T>(v: T): i64 { return g(v); } fn go(): i64 { return h(7); }" "$(ref p a)"
one G4 "T itself, at two structs: one line" 'fn g<T>(v: T): i64 { var f = |x| rd(v) & 255; return fncall1(f, 0); } fn go(): i64 { var s = K3 { 5, 6, 7 }; var t = F2 { 1, 2 }; return g(s) + g(t) + g(5); }' "$(ref v x)"
one G5 "T itself in one nothing calls" 'fn g<T>(v: T): i64 { var f = |x| rd(v) & 255; return fncall1(f, 0); } fn go(): i64 { return 0; }' ""
one G6 "a struct without T in one nothing calls" 'fn g<T>(v: T): i64 { var s = K3 { 5, 6, 7 }; var f = |x| rd(s); return fncall1(f, 0); } fn go(): i64 { return 0; }' "$(ref s x)"
one G7 "... and whose body no i64 fits, read at the end of the build" 'fn g<T>(v: T): T { var s = K3 { 5, 6, 7 }; var r: T = v; var f = |x| rd(s) + r.q; return v; } fn go(): i64 { return 0; }' "$(ref s x)"
# 6.8.5: g's body, written in place of the call, names g's type parameter in h's (#inline): it was judged at once.
GI="#inline
fn g<U>(v: U): i64 { var p = P2<U> { v, v }; var f = |x| { var k = |y| rd(p) & 255; return fncall1(k, x); }; return fncall1(f, 0); }
#inline
fn h<U>(v: U): i64 { return g<U>(v); }
fn hh<T>(v: T): i64 { return h<T>(v); }"
one G8 "an #inline generic in an #inline one in another, called at i8 alone" "$GI fn go(): i64 { var k: i8 = 7; return hh<i8>(k); }" ""
x=0; timeout 20 "$T/o" > /dev/null 2>&1 || x=$?
[ "$x" = 7 ] && ok "G8 it runs: 7" || bad "G8 it runs: exit $x, want 7"
one G9 "... called by nothing" "$GI fn go(): i64 { return 0; }" ""
one G15 "in an argument that such a body reads in place" "fn iv<U>(z: U): U { return z; }
fn g<T>(v: T): i64 { var p = P2<T> { v, v }; var f = |x| { var z = iv(rd(p)); return z & 255; }; return fncall1(f, 0); }
fn go(): i64 { var k: i8 = 7; return g<i8>(k); }" ""
x=0; timeout 20 "$T/o" > /dev/null 2>&1 || x=$?
[ "$x" = 7 ] && ok "G15 it runs: 7" || bad "G15 it runs: exit $x, want 7"
one G10 "... called at i64 too" "$GI fn go(): i64 { var k: i8 = 7; return hh<i8>(k) + hh(7); }" "$(ref p a)"
# 6.8.5: such a struct may be a word at some T, or at none: `Bx<T>`, a T and an i64, has 9 bytes at an i8.
PR='struct Pr<A, B> { a: A; b: B; }
struct Hd<A> { p: *A; q: A; }
trait Sho { fn sho(self): i64; }
impl Sho for i32 { fn sho(self): i64 { return self; } }
struct Bd<A: Sho> { a: A; b: A; }
fn mkf<U>(v: U): Pr<U, f64> { var r: Pr<U, f64>; r.a = v; r.b = 1.0; return r; }'
RS='var f = |x| rd(s) & 255; return fncall1(f, 0);'
one G11 "a struct of T that is over 8 bytes at every T, called by nothing: each is said" "$PR
fn g1<T>(v: T): i64 { var s = Bx<T> { v, 1 }; $RS }
fn g2<T>(v: T): i64 { var s: Bx<T>; s.v = v; $RS }
fn g3<T>(v: T, s: *Bx<T>, t: Bx<T>): i64 { var f = |x| rd(t); return fncall1(f, 0); }
fn g4<T>(v: T): i64 { var s = Pr<i64, T> { 1, v }; $RS }
fn g5<T>(v: T): i64 { var q: Pr<T, i64>; q.b = 1; var s = q; $RS }
fn g6<T>(v: T): i64 { var s = mkf(v); $RS }
fn g7<T>(v: T): i64 { var s: Pr<P2<T>, P2<Hd<T>>>; $RS }
fn go(): i64 { return 0; }" "$(ref s v)
$(ref s v)
$(ref t v)
$(ref s a)
$(ref s a)
$(ref s a)
$(ref s a)"
one G12 "... over 8 at some T alone, called by nothing" "$PR
fn g1<T>(v: T): i64 { var s = P2<T> { v, v }; $RS }
fn g2<T>(v: T): i64 { var s: Pr<P2<T>, P2<T>>; $RS }
fn g3<T>(v: T): i64 { var s = Pr<i32, T> { 1, v }; $RS }
fn g4<T: Sho>(v: T): i64 { var s = Bd<T> { v, v }; $RS }
fn go(): i64 { return 0; }" ""
one G14 "a struct without T that no declaration writes, called by nothing" "fn mk2(): P2<i64> { var r: P2<i64>; return r; }
fn g<T>(v: T): i64 { var s = mk2(); $RS } fn go(): i64 { return 0; }" "$(ref s a)"
one G13 "... whose T has no field: 8 bytes, its name a word" "fn g<T>(v: T): i64 { var s: Bx<T>; s.n = 7; $RS } struct Nl { } fn go(): i64 { var e: Nl; return g<Nl>(e); }" ""
x=0; timeout 20 "$T/o" > /dev/null 2>&1 || x=$?
[ "$x" = 7 ] && ok "G13 it runs: 7" || bad "G13 it runs: exit $x, want 7"

echo "U. a fn nothing defines"
NO="undefined function 'nofn'
undefined function 'nofn' (reachable call site)
refusing to emit binary with 1 reachable undefined function(s) (pass --allow-undef to downgrade)"
printf '%s\n%s\nalloc_init();\nvar e = go();\nsys_exit(e);\n' "$HD" "$(c1 "$SETK" 'return nofn(s);')" > "$T/o.cyr"
comp "$CC" "$T/o.cyr" "$T/o"
if [ "$rc" != 0 ] && [ "$(sed 's/^[a-z]*: //' "$T/got")" = "$NO" ]; then ok "U1 its argument is not judged"; else bad "U1 rc $rc: $(head -3 "$T/got" | tr '\n' ' ')"; fi
one U2 "what is computed in the argument is, under --allow-undef" "$(c1 "$SETK" 'return nofn(rd(s));')" "$(ref s x)
warning: undefined function 'nofn'
warning: undefined function 'nofn' (reachable call site)" --allow-undef
one U3 "an enum's constructor above its enum" "$(c1 "$SETL" 'var q = Late(s); return load64(q + 8);')
enum Lt { Late(i64); Nev(); }" "$(ref s ptr)"

echo "A. a closure made in a coroutine"
AS='include "lib/fmt.cyr"
include "lib/async.cyr"
fn np(): i64 { return 0; }
fn force(F): i64 { future_force(F); return future_force(F); }'
one A1 "before an await, and after it" "$AS
async fn co(k): i64 { var s = K3 { k, k + 1, k + 2 }; var f = |x| 100 - s; var z = await np(); var g = |x| rd(s); return fncall1(f, 0); }
fn go(): i64 { return force(co(5)); }" "$(ref s x)
$(ref s x)"
AW="$HD
$AS
async fn co(k): i64 { var s = K3 { k, k + 1, k + 2 }; var f = |x| at(&s) * 10; var z = await np(); var g = |x| at(&s) + s.x; return fncall1(f, 0) + fncall1(g, 0) + (100 - s); }
alloc_init();
var e = force(co(5));
sys_exit(e);"
echo "$AW" > "$T/aw.cyr"
for d in $LEGS; do
    l=$(drv "$d" label)
    [ "$(drv "$d" backend)" != cx ] || continue
    comp "$T/cc/$d.emit" "$T/aw.cyr" "$T/aw"
    if [ "$rc" != 0 ] || [ "$N" != 0 ]; then bad "A2 ($l): with &s: rc $rc: $(head -2 "$T/got")"; continue; fi
    drv_runs "$d" || { ok "A2 ($l): with &s: compiled"; continue; }
    x=0; DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/aw" > /dev/null 2>&1 < /dev/null || x=$?
    if [ "$x" = 166 ]; then ok "A2 ($l): with &s: 166"; else bad "A2 ($l): with &s: exit $x, want 166"; fi
done

echo "N. the rest"
one N1 "return s; and an expression body" "fn go(): i64 { $SETK var f = |x| { return ((s)); }; var g = |x| s; return load64(fncall1(f, 0) + 8) + load64(fncall1(g, 0) + 16); }" ""
printf '%s\n' 'struct K3 { x; y; z; }' "fn go(): i64 { $SETK var f = |x| other(s) + (100 - s); return 0; }" > "$T/y.cyr"
comp "$CC" "$T/y.cyr" "$T/y" --syntax-only
if grep -qF "$MSG" "$T/got"; then bad "N2 --syntax-only: $(head -1 "$T/got")"; else ok "N2 --syntax-only says nothing: other(s) may be another file's fn that takes a K3"; fi
{ echo "$HD"; c1 'var s = str_from("abcd");' 'return other(x) * s;'; echo 'alloc_init(); var e = go(); sys_exit(e);'; } > "$T/y.cyr"
comp "$CC" "$T/y.cyr" "$T/y" --syntax-only
if grep -qF "$hs" "$T/got"; then bad "N2h --syntax-only: $(head -1 "$T/got")"; else ok "N2h ... nor of a \`Str\` handle: other(x) may give a struct with an operator fn"; fi
{ echo "$HD"; echo "fn go(): i64 { $SETK var f = |x| 0"; awk 'BEGIN { for (i = 0; i < 1500; i++) print "    + rd(s)"; }'; echo '    ; return 0; }'; echo 'alloc_init(); syscall(60, go());'; } > "$T/m.cyr"
comp "$CC" "$T/m.cyr" "$T/m"
m=$(grep -cF "$MSG" "$T/got" || true)
u=$(sed 's/: .*//' "$T/got" | sort -u | wc -l | tr -d ' ')
if [ "$m" = 1500 ] && [ "$u" = 1500 ]; then ok "N3 1,500 names in one statement: a line for each"; else bad "N3 1,500 names in one statement: $m refusals at $u places"; fi

echo "T. the corpus file"
TC=tests/tcyr/crossos/$G.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
NTC=$(grep -c '^assert_eq(' "$TC" || true)
[ "$NTC" -ge 39 ] || { echo "FAIL: $G: only $NTC rows in $TC (floor 39)"; exit 1; }
for d in $LEGS; do
    l=$(drv "$d" label)
    comp "$T/cc/$d.emit" "$TC" "$T/t"
    if [ "$rc" != 0 ] || [ "$N" != 0 ]; then bad "T ($l): rc $rc: $(head -2 "$T/got")"; continue; fi
    drv_runs "$d" || { ok "T ($l): compiled"; continue; }
    x=0; DRV_TIMEOUT=60 drv_run "$d" "$T/cc" "$T/t" > "$T/out" 2>&1 < /dev/null || x=$?
    last=$(tr -d '\r' < "$T/out" | tail -1)
    if [ "$x" = 0 ] && [ "$last" = "$NTC passed, 0 failed ($NTC total)" ]; then ok "T ($l): $last"
    else bad "T ($l): exit $x, '$last' (want $NTC passed): $(grep -a FAIL "$T/out" | head -2 | tr '\r\n' '  ')"; fi
done

if [ "$GATE_FAILS" = 0 ] && [ "$GATE_ROWS" -lt 111 ]; then bad "only $GATE_ROWS rows ran (floor 111)"; fi
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G - $skips target(s) above could not run here; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G - $GATE_ROWS rows: a captured struct's bare name where a word is wanted is refused, and the struct where it is wanted"
