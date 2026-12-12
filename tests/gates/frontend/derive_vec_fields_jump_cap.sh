#!/bin/sh
# tests/gates/frontend/derive_vec_fields_jump_cap.sh — 6.7.19
#
# A `#derive(Serialize)` struct with many `Vec` fields builds on every x86 target.
#
# THE DEFECT (the 6.7.19 agree review). Each decoder the derive writes (`T_from_json_str`, the scanner, and
# `T_from_json`, the pairs form) is ONE function the user cannot split, and an x86 function holds at most 1023 jump
# targets (the LASE table, src/backend/x86/jump.cyr; past it the build is refused: `error: function exceeds 1023 jump
# targets (x86 LASE cap) - split the function`). An `if` in a field's code is one target (its `return` another, each
# `&&` two more), times the struct's fields. 6.7.19's a9 (a missing `Vec` key is an empty vec in both decoders) and
# its refused-allocation checks first gave every `Vec` field about six more, so the largest struct that built fell
# from 127 `Vec<i64>` fields to 74 and from 20 `Vec<#derive struct>` fields to 18, where the integration head built
# 127 / 20 and 6.7.18 109 / 23. The arms now take no branch per field: the empty vec and the array decode are the
# shared helpers' (`_cy_vecdec_*` read a value that is no array as an empty vec, `_cy_json_arr` is the pairs form's
# bare-array test, `_cy_vecfill` the scanner's missing key, `_cy_vecpush` an element's push), and a refused
# allocation clears `_vok`, which the decoder checks once, at its end (src/frontend/lex/pp/serialize.cyr PP_DVEC_DEC).
#
# Rows — each a struct of N fields of one kind, built from the tree root with the stdlib a derive needs, then run:
# both decoders on `{}` give every field an empty vec (a handle, `vec_len` 0), and on a document holding the first
# and the last field, those fields' elements and every other field empty, written back by the scanner's result:
#   I  127 `Vec<i64>` fields (the integration head's count; 6.7.18: 109)
#   F  127 `Vec<f64>` fields
#   P   20 `Vec<pt>` fields, `pt` a `#derive`d struct (the integration head's count; 6.7.18: 23)
# on the x86 targets the cap applies to: x86_64 ELF (plain and CYRIUS_IR=3, where LASE runs), PE (CYRIUS_TARGET_WIN=1,
# run under wine in a private prefix; without wine the PE rows are built only and the gate exits 77, a SKIP) and
# x86_64 Mach-O (CYRIUS_MACHO=1, built: its magic checked; it runs on ach, outside this gate). Measured at the fix,
# x86_64 ELF: 241 `Vec<i64>` or `Vec<f64>` fields build, and 21 `Vec<pt>` (the scanner's element loop is the bound).
#
# MUTATION LEDGER (2026-12-11): the lane's compiler before the review fix (9141b6cda: the refusal checks and the
# missing-key fill a branch per `Vec` field) -> RED 12: I, F and P refused on every leg (the LASE error); the
# integration head's compiler (5710513b1) -> RED 9: I, F and P on ELF, IR=3 and PE exit 1 (the scanner left a missing
# `Vec` key 0, before a9; they build there — the cap fell with a9's branches).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=derive_vec_fields_jump_cap
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit — the
# derive_cstring_field.sh helper.
WP="$D/wine"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null

fails=0
pass=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

WINE=0
skips=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: the PE rows' runs (wine not installed; the PE builds are still checked)"; skips=1; fi

# gen <kind> <n>: the row's program. Kinds: i (Vec<i64>), f (Vec<f64>), p (Vec<pt>). It exits 0 and prints `ok`, or
# exits 1..9 naming the check that failed.
gen() {
    k=$1; n=$2; last=$(($2 - 1))
    case $k in i) ty='Vec<i64>'; e1='[1]'; e2='[2,3]'; w1='[1]'; w2='[2,3]' ;;
               f) ty='Vec<f64>'; e1='[1.5]'; e2='[2.5,3.5]'; w1='[1.5]'; w2='[2.5,3.5]' ;;
               p) ty='Vec<pt>'; e1='[{"x":1,"y":2}]'; e2='[{"x":3,"y":4},{}]'; w1='[{"x":1,"y":2}]'; w2='[{"x":3,"y":4},{"x":0,"y":0}]' ;;
    esac
    for m in syscalls string str alloc fmt vec hashmap result fnptr io bayan; do printf 'include "lib/%s.cyr"\n' "$m"; done
    printf '#derive(Serialize)\nstruct pt { x; y; }\n#derive(Serialize)\nstruct Big {\n'
    i=0; while [ "$i" -lt "$n" ]; do printf '    v%d: %s;\n' "$i" "$ty"; i=$((i + 1)); done
    printf '}\n'
    # the document holding v0 and v<last>, as JSON source text and its write-back
    doc=$(printf '{"v0":%s,"v%d":%s}' "$e1" "$last" "$e2")
    want='{'; i=0
    while [ "$i" -lt "$n" ]; do
        [ "$i" -gt 0 ] && want="$want,"
        if [ "$i" = 0 ]; then want="$want\"v$i\":$w1"; elif [ "$i" = "$last" ]; then want="$want\"v$i\":$w2"
        else want="$want\"v$i\":[]"; fi
        i=$((i + 1))
    done
    want="$want}"
    esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
    cat <<EOF
var N = $n;
# 1 when every Vec field of \`p\` is a handle, field 0 holding \`l0\` elements, the last \`ll\`, every other none.
fn shape(p, l0, ll): i64 {
    if (p == 0) { return 0; }
    var i = 0;
    while (i < N) {
        var v = load64(p + i * 8);
        if (v == 0) { return 0; }
        var w = 0;
        if (i == 0) { w = l0; }
        if (i == N - 1) { w = ll; }
        if (vec_len(v) != w) { return 0; }
        i = i + 1;
    }
    return 1;
}
fn back(p): i64 {
    var sb = str_builder_new();
    Big_to_json(p, sb);
    return str_builder_build(sb);
}
fn main(): i64 {
    alloc_init();
    if (shape(Big_from_json_str("{}"), 0, 0) != 1) { return 1; }
    if (shape(Big_from_json(bayan_json_parse(str_from("{}"))), 0, 0) != 1) { return 2; }
    var d = "$(esc "$doc")";
    var a = Big_from_json_str(d);
    var b = Big_from_json(bayan_json_parse(str_from(d)));
    if (shape(a, 1, 2) != 1) { return 3; }
    if (shape(b, 1, 2) != 1) { return 4; }
    if (str_eq_cstr(back(a), "$(esc "$want")") != 1) { return 5; }
    if (str_eq_cstr(back(b), "$(esc "$want")") != 1) { return 6; }
    println("ok");
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
}

# row <id> <kind> <n>: build and run the row on each leg
row() {
    id=$1
    gen "$2" "$3" > "$D/$id.cyr"
    for leg in elf ir3 pe macho; do
        o="$D/${id}_$leg"
        crc=0
        case $leg in
            elf)   "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
            ir3)   CYRIUS_IR=3 "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
            pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$id.cyr" > "$o.exe" 2> "$o.err" || crc=$? ;;
            macho) CYRIUS_MACHO=1 "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
        esac
        what="$id $leg: $3 $4 fields"
        if [ "$crc" != 0 ]; then bad "$what: refused (rc $crc): $(grep -m1 '^error' "$o.err" || head -1 "$o.err")"; continue; fi
        rc=0; out=''
        case $leg in
            elf|ir3)
                chmod +x "$o"
                out=$(timeout 60 "$o" 2>&1) || rc=$? ;;
            pe)
                [ -s "$o.exe" ] || { bad "$what: the PE build is empty"; continue; }
                if [ "$WINE" = 1 ]; then
                    # wine's own status (a pipe into `tr` would report tr's), its output CR-stripped after
                    (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$o.exe" > "$o.out" 2> /dev/null) || rc=$?
                    out=$(tr -d '\r' < "$o.out")
                else ok "$what: built (not run: no wine)"; continue; fi ;;
            macho)
                m=$(od -An -tx1 -N4 "$o" | tr -d ' \n')
                if [ "$m" = cffaedfe ]; then ok "$what: built (Mach-O, magic $m)"; else bad "$what: no Mach-O (magic '$m')"; fi
                continue ;;
        esac
        if [ "$rc" = 0 ] && [ "$out" = ok ]; then ok "$what"
        else bad "$what: exit $rc, printed [$out] (want 0, [ok])"; fi
    done
}

echo "$G"
row I i 127 'Vec<i64>'
row F f 127 'Vec<f64>'
row P p 20 'Vec<pt>'

# anti-vacuous: every row reached a verdict on each of the four legs
total=$((pass + fails))
if [ "$total" -ne 12 ]; then bad "the rows reached $total verdicts (want 12: 3 rows x 4 legs)"; fi
echo "$G: $pass passed, $fails failed"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — the PE rows were built, not run (no wine); every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G"
exit 0
