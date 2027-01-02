#!/bin/sh
# tests/gates/frontend/derive_fields_jump_cap.sh — 6.7.19
#
# A `#derive(Serialize)` struct of 256 fields of any one field kind (the derive's cap, S+0x1FC000) builds on every x86
# target, and so does one of 6.7.18's largest count of that kind; both decoders and the writer run on it.
#
# THE DEFECT (the 6.7.19 agree review, then its jumpcap unit). Each codec the derive writes for a struct (`T_to_json`,
# `T_from_json` the pairs form, `T_from_json_str` the scanner) is ONE function the user cannot split, and an x86
# function holds at most 1023 jump targets (the LASE table, src/backend/x86/jump.cyr; past it the build is refused:
# `error: function exceeds 1023 jump targets (x86 LASE cap) - split the function`). An `if` in a field's code is one
# target (its `return` another, each `&&` / `||` two more), times the struct's fields. 6.7.19's a6 / D5 arms (a `Str` /
# `cstring` read quoted, `null` or as text), its refusal checks and the `Vec<#derive struct>` element loop both decoders
# now run cut the largest struct that built below 6.7.18's: 42 `Str` fields where 6.7.18 built 76, 21 `Vec<pt>` where
# it built 23, 139 nested structs where it built 164, 97 integers where it built 98, 46 `f64` / `f32` where it built
# 47, 162 `bool` where it built 164, 203 fields typed with a struct no derive registered where it built 247 (x86_64
# ELF; PE and x86 Mach-O share the backend). Now every field kind's work is a shared helper emitted once per
# compilation and a field's arm a call (src/frontend/lex/pp/serialize.cyr PP_DFKIND's note): the scanner finds a key's
# field once (`_cy_json_key`) and runs its arm under one `if`, so every kind builds at the 256-field cap.
#
# Rows — one per field kind, each a program of two structs of that kind, `Big` of 256 fields (with
# `#derive(accessors)` stacked: 512 accessors; none for `pt[2]`, which has no accessor) and `Mid` of 6.7.18's largest count (measured with 6.7.18's own cycc
# and lib, 2026-12-11), built from the tree root with the stdlib a derive needs, then run: both decoders on `{}` give
# every field its zero (written back `0`, `0.0`, `false`, `null`, `{"x":0,"y":0}` or `[]`), and on a full document (a
# distinct value in every field) give it back, written by `T_to_json`, byte for byte. A `Str` / `cstring` row's field
# 1 is `null` (6.7.19's D5: 0, written `null`) and field 2 the number 5 (6.7.19's a6: its text, written `"5"`). On a
# `Vec` row every field of both decoders' `{}` result is an empty vec, a non-zero handle with no elements (6.7.19's a9:
# a missing Vec key), read from the struct: `T_to_json` writes a 0 handle `[]` too, so the text cannot see it.
#   kind        Mid (6.7.18)   kind        Mid (6.7.18)   kind          Mid (6.7.18)
#   untyped     98             f64         47             nested `pt`   164
#   i64         98             f32         47             Vec<i64>      109
#   i8          98             bool        164            Vec<f64>      109
#   u32         98             Str         76             Vec<pt>       23
#   cstring     42             (`pt` is `#derive(Serialize) struct pt { x; y; }`)
#   enum `ev`   128 (6.7.21's a29: a field of a two-variant derived enum never built before; `ev` is
#   Vec<ev>     128  `#derive(Serialize) enum ev { EA = 3; EB = 7; }`, a missing field `null`, 0 being no variant)
#   u64, u64[2], Vec<u64>  128 each (6.7.23: no u64 field built before)
#   pr, Vec<pr>, pr[2], and (`rb`) the structs themselves in the array form, their fields `pr`  128 each (6.7.23, D23:
#               `#derive(Serialize, array) struct pr { x; y; }`)
#   a matrix (6.7.23, D26: `#derive(Serialize, matrix = v0(n, n), ..)`, `*f64` blocks on one count): 255 and 128
#   `t_<kind>` (6.7.23): an `enum E: union` of 256 variants that each carry that kind, and one of 128, their codecs an `if`
#               a variant; `t_no` has one payload and 255 variants of none. Each variant's document there and back.
#   `d_<kind>` (6.7.23, D29): the same struct under `#derive(Debug)` alone, and (a kind a variant carries) an `enum E: union` of
#               256 variants of it: the text of both forms, every field's, every variant's.
#   `s_<kind>` (6.8.9): the same under `#derive(Serialize, strict)`, whose reader has an `if` a field and one call in it: a whole
#               document there and back, one without its last field refused, `{}` refused.
#   i16[2], f32[2], bool[2], pt[2]  128 each (6.7.22's inline arrays: no array field built before; a missing one is its zeros)
# on the x86 targets the cap applies to: x86_64 ELF (plain and CYRIUS_RELEASE=1), PE (CYRIUS_TARGET_WIN=1,
# run under wine in a private prefix; without wine the PE rows are built only and the gate exits 77, a SKIP) and
# x86_64 Mach-O (CYRIUS_MACHO=1, built: its magic checked; it runs on ach, outside this gate).
#
# MUTATION LEDGER (2026-12-11; a scratch copy of the tree with the one change, its 2-stage cycc as CYCC):
#   the integration head's compiler (78eb34daa, before the jumpcap unit)  -> RED 52: every row on every leg refused by
#                                                                            the LASE error (its Vec<i64> / Vec<f64>
#                                                                            stop at 242, the rest at 6.7.19's counts)
#   the scanner's key dispatch back to the `if` / `elif` chain of name    -> RED 52: the chain alone is four targets a
#   compares (`_kl == n && memeq(..)`), the arms still helper calls          field, 1024 at 256 fields
#   `_cy_json_key` answering the next field's index                        -> RED 39: every run leg exits 3 (the scanner's
#                                                                            document), the Mach-O builds stay green
#   the scanner never fills a missing Vec key (PP_DVEC_END's `fill == 1`   -> RED 9: every Vec row's run legs exit 9
#   made `fill == 9`; the jumpcap review's mutation)                         (Big's scanner `{}`: a 0 handle, written
#                                                                            `[]` as an empty vec is); Mach-O builds green
# Its first form (the agree lane: 127 Vec<i64>, 127 Vec<f64>, 20 Vec<pt>, as derive_vec_fields_jump_cap.sh): the agree
# lane's compiler before its review fix (9141b6cda) -> RED 12; the integration head before it (5710513b1) -> RED 9.
# 6.7.21's a29 (2026-12-14), the two enum rows: the tree before (93b330527) -> RED 7: `enum ev` refused on all four legs
# (the derive's layout check: the field sized as the enum's member table), `Vec<ev>`'s run legs exit 3 (its document
# decoded to empty vecs).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=derive_fields_jump_cap
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit by
# gate.inc's `_wine_down`.
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null

fails=0
pass=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

WINE=0
skips=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: the PE rows' runs (wine not installed; the PE builds are still checked)"; skips=1; fi

# gen <kind> <mid>: the row's program. It exits 0 and prints `ok`, or exits 1..12 naming the check that failed
# (Big: 1 scanner `{}`, 2 pairs `{}`, 3 scanner document, 4 pairs document; Mid: 5..8; a `Vec` row's `{}` decode
# holding a field that is not an empty vec: 9 Big's scanner, 10 its pairs form, 11 / 12 Mid's).
#   ty  the field's type; z the zero's text; V / W cyrius statements appending field i's value to `sb` as the
#   document holds it (V) and as `T_to_json` writes it back (W, V when unset); isv 1 on a `Vec` row.
gen() {
    k=$1; mid=$2; st=0; SX=''
    case $k in s_*) st=1; SX=', strict'; k=${k#s_} ;; esac
    case $k in t_*) gen_tag "${k#t_}" "$mid"; return ;; d_*) gen_dbg "${k#d_}"; return ;; esac
    W=''
    isv=0
    case $k in vi|vf|vp|ve|vu|vr) isv=1 ;; esac
    big=256; CNT=''; OB=''; OM=''
    if [ "$k" = mx ]; then   # 255 blocks and the count they share, the first field
        big=255; CNT='    n;\n'
        i=0; while [ "$i" -lt "$big" ]; do OB="$OB, matrix = v$i(n, n)"; [ "$i" -lt "$mid" ] && OM="$OM, matrix = v$i(n, n)"; i=$((i + 1)); done
    fi
    arr=0; none='{}'; FORM="Serialize$SX"; PB="&Big_from_json"; PM="&Mid_from_json"
    [ "$k" = rb ] && { arr=1; none='[]'; FORM="Serialize, array$SX"; PB=0; PM=0; }
    [ "$st" = 1 ] && { PB=0; PM=0; }
    case $k in
        un)   ty='';              z='0';     V='str_builder_add_int(sb, i * 7 - 300);' ;;
        i64)  ty=': i64';         z='0';     V='str_builder_add_int(sb, i * 7 - 300);' ;;
        i8)   ty=': i8';          z='0';     V='str_builder_add_int(sb, i % 200 - 100);' ;;
        u32)  ty=': u32';         z='0';     V='str_builder_add_int(sb, 4000000000 - i);' ;;
        u64)  ty=': u64';         z='0';     V='str_builder_add_cstr(sb, "184467440737095510"); str_builder_add_int(sb, 10 + i % 90);' ;;
        au)   ty=': u64[2]';      z='[0,0]'
              V='str_builder_add_cstr(sb, "[9223372036854775808,"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "]");' ;;
        vu)   ty=': Vec<u64>';    z='[]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",18446744073709551615]");' ;;
        f64)  ty=': f64';         z='0.0';   V='str_builder_add_int(sb, i); str_builder_add_cstr(sb, ".5");' ;;
        f32)  ty=': f32';         z='0.0';   V='str_builder_add_int(sb, i); str_builder_add_cstr(sb, ".5");' ;;
        bool) ty=': bool';        z='false'; V='if (i % 2 == 0) { str_builder_add_cstr(sb, "true"); } else { str_builder_add_cstr(sb, "false"); }' ;;
        str|cstr)
              ty=': Str'; [ "$k" = cstr ] && ty=': cstring'
              z='null'
              V='if (i == 1) { str_builder_add_cstr(sb, "null"); } elif (i == 2) { str_builder_add_cstr(sb, "5"); } else { str_builder_add_cstr(sb, "\"s"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "\""); }'
              W='if (i == 1) { str_builder_add_cstr(sb, "null"); } elif (i == 2) { str_builder_add_cstr(sb, "\"5\""); } else { str_builder_add_cstr(sb, "\"s"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "\""); }' ;;
        nest) ty=': pt';          z='{"x":0,"y":0}'
              V='str_builder_add_cstr(sb, "{\"x\":"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",\"y\":"); str_builder_add_int(sb, 0 - i); str_builder_add_cstr(sb, "}");' ;;
        nr|rb) ty=': pr';         z='[0,0]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ","); str_builder_add_int(sb, 0 - i); str_builder_add_cstr(sb, "]");' ;;
        vr)   ty=': Vec<pr>';     z='[]'
              V='str_builder_add_cstr(sb, "[["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",1],[2,3]]");' ;;
        ar)   ty=': pr[2]';       z='[[0,0],[0,0]]'
              V='str_builder_add_cstr(sb, "[["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",1],[2,3]]");' ;;
        vi)   ty=': Vec<i64>';    z='[]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ","); str_builder_add_int(sb, i + 1); str_builder_add_cstr(sb, "]");' ;;
        vf)   ty=': Vec<f64>';    z='[]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ".5]");' ;;
        vp)   ty=': Vec<pt>';     z='[]'
              V='str_builder_add_cstr(sb, "[{\"x\":"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",\"y\":1}]");' ;;
        en)   ty=': ev';          z='null'
              V='if (i % 2 == 0) { str_builder_add_cstr(sb, "\"EA\""); } else { str_builder_add_cstr(sb, "\"EB\""); }' ;;
        ve)   ty=': Vec<ev>';     z='[]'
              V='str_builder_add_cstr(sb, "[\"EB\",\"EA\"]");' ;;
        mx)   ty=': *f64';        z='[]'
              V='str_builder_add_cstr(sb, "[[0.5,"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ".5],[1.0,2.0]]");' ;;
        ai)   ty=': i16[2]';      z='[0,0]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ","); str_builder_add_int(sb, 0 - i); str_builder_add_cstr(sb, "]");' ;;
        af)   ty=': f32[2]';      z='[0.0,0.0]'
              V='str_builder_add_cstr(sb, "["); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ".5,-2.0]");' ;;
        ab)   ty=': bool[2]';     z='[false,false]'
              V='if (i % 2 == 0) { str_builder_add_cstr(sb, "[true,false]"); } else { str_builder_add_cstr(sb, "[false,true]"); }' ;;
        as)   ty=': pt[2]';       z='[{"x":0,"y":0},{"x":0,"y":0}]'
              V='str_builder_add_cstr(sb, "[{\"x\":"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, ",\"y\":1},{\"x\":2,\"y\":3}]");' ;;
    esac
    [ -n "$W" ] || W=$V
    [ "$st" = 1 ] && V=$W   # a strict Str takes no number
    zq=$(printf '%s' "$z" | sed 's/"/\\"/g')
    for m in syscalls string str alloc fmt vec hashmap result fnptr io bayan; do printf 'include "lib/%s.cyr"\n' "$m"; done
    case $k in en|ve) printf '#derive(Serialize)\nenum ev { EA = 3; EB = 7; }\n' ;; esac
    printf '#derive(Serialize%s)\nstruct pt { x; y; }\n' "$SX"
    case $k in nr|rb|vr|ar) printf '#derive(Serialize, array%s)\nstruct pr { x; y; }\n' "$SX" ;; esac
    [ "$k" = as ] || [ "$k" = ar ] || printf '#derive(accessors)\n'   # an array of structs has no accessor (6.7.22)
    printf '#derive(%s)\nstruct Big {\n' "$FORM$OB"; printf "$CNT"
    i=0; while [ "$i" -lt "$big" ]; do printf '    v%d%s;\n' "$i" "$ty"; i=$((i + 1)); done
    printf '}\n#derive(%s)\nstruct Mid {\n' "$FORM$OM"; printf "$CNT"
    i=0; while [ "$i" -lt "$mid" ]; do printf '    v%d%s;\n' "$i" "$ty"; i=$((i + 1)); done
    printf '}\n'
    cat <<EOF
# field i's value as the document holds it (w 0) or as T_to_json writes it back (w 1)
fn val(sb, i, w): i64 {
    if (w == 0) { $V } else { $W }
    return 0;
}
# the document of n fields: every field's value (z 0), or every field's zero (z 1, as written back)
fn doc(n, w, z): i64 {
    var sb = str_builder_new();
    var i = 0;
    while (i < n) {
        if ($arr == 1) {
            if (i == 0) { str_builder_add_cstr(sb, "["); } else { str_builder_add_cstr(sb, ","); }
        } else {
            if (i == 0) { str_builder_add_cstr(sb, "{\""); } else { str_builder_add_cstr(sb, ",\""); }
            str_builder_add_cstr(sb, "v"); str_builder_add_int(sb, i); str_builder_add_cstr(sb, "\":");
        }
        if (z == 1) { str_builder_add_cstr(sb, "$zq"); } else { val(sb, i, w); }
        i = i + 1;
    }
    if ($arr == 1) { str_builder_add_cstr(sb, "]"); } else { str_builder_add_cstr(sb, "}"); }
    return str_builder_build(sb);
}
# T_to_json(p) through the writer at fn pointer \`enc\`, 0 for a 0 struct
fn back(enc, p): i64 {
    if (p == 0) { return 0; }
    var sb = str_builder_new();
    fncall2(enc, p, sb);
    return str_builder_build(sb);
}
fn same(a, b): i64 {
    if (a == 0) { return 0; }
    return str_eq(a, b);
}
# 1 iff each of struct p's n fields (a Vec row: every field a Vec, 8 bytes at i * 8) is an empty vec, a non-zero
# handle with no elements (6.7.19's a9: a missing Vec key). \`T_to_json\` writes a 0 handle \`[]\` as it writes an
# empty vec, so the written-back text cannot tell them apart.
fn empties(p, n): i64 {
    if (p == 0) { return 0; }
    var i = 0;
    while (i < n) {
        var v = load64(p + i * 8);
        if (v == 0) { return 0; }
        if (vec_len(v) != 0) { return 0; }
        i = i + 1;
    }
    return 1;
}
# one struct of n fields: its scanner \`ds\`, pairs form \`dp\` and writer \`enc\`; the failure codes from \`r\` + 1, and
# (a Vec row) the empty-vec codes from \`rv\` + 1
fn run(n, ds, dp, enc, r, rv): i64 {
    if ($arr + $st > 0) {   # the array form, a strict type: no pairs form, no missing key
        if (fncall1(ds, "$none") != 0) { return r + 1; }
        if (fncall1(ds, str_data(doc(n - 1, 0, 0))) != 0) { return r + 2; }
        if (same(back(enc, fncall1(ds, str_data(doc(n, 0, 0)))), doc(n, 1, 0)) != 1) { return r + 3; }
        return 0;
    }
    var zs = doc(n, 0, 1);
    var ps = fncall1(ds, "{}");
    if (same(back(enc, ps), zs) != 1) { return r + 1; }
    var pp = fncall1(dp, bayan_json_parse(str_from("{}")));
    if (same(back(enc, pp), zs) != 1) { return r + 2; }
    if ($isv == 1) {
        if (empties(ps, n) != 1) { return rv + 1; }
        if (empties(pp, n) != 1) { return rv + 2; }
    }
    var d = str_data(doc(n, 0, 0));
    var want = doc(n, 1, 0);
    if (same(back(enc, fncall1(ds, d)), want) != 1) { return r + 3; }
    if (same(back(enc, fncall1(dp, bayan_json_parse(str_from(d)))), want) != 1) { return r + 4; }
    return 0;
}
fn main(): i64 {
    alloc_init();
    var r = run($big, &Big_from_json_str, $PB, &Big_to_json, 0, 8);
    if (r != 0) { return r; }
    r = run($mid, &Mid_from_json_str, $PM, &Mid_to_json, 4, 10);
    if (r != 0) { return r; }
    println("ok");
    return 0;
}
var rc = main();
syscall(SYS_EXIT, rc);
EOF
}

# gen_tag <kind> <mid>: `enum Big: union` of 256 variants of the kind, `Mid` of <mid>: every variant's document read and
# written back (exit 1 / 2; Mid's 5 / 6), and its name alone refused where it has a payload (3 / 7).
gen_tag() {
    tmid=$2
    for m in syscalls string str alloc fmt vec hashmap result fnptr io bayan; do printf 'include "lib/%s.cyr"\n' "$m"; done
    printf '#derive(Serialize%s)\nstruct pt { x; y; }\n' "$SX"
    case $1 in
        no)   t=''; v='' ;;
        f32)  t='f32'; v='0.5' ;;
        bool) t='bool'; v='true' ;;
        str)  t='Str'; v='\"s,}\"' ;;
        nest) t='pt'; v='{\"x\":1,\"y\":-2}' ;;
        vf)   t='Vec<f64>'; v='[0.5,1.5]' ;;
        vp)   t='Vec<pt>'; v='[{\"x\":1,\"y\":2},{\"x\":3,\"y\":4}]' ;;
    esac
    for e in "Big 256 b" "Mid $tmid m"; do
        set -- $e
        printf '#derive(Serialize%s)\nenum %s: union {\n' "$SX" "$1"
        i=0; while [ "$i" -lt "$2" ]; do
            if [ "$i" -eq 0 ] && [ -z "$t" ]; then printf '    %s0(f64);\n' "$3"; else printf '    %s%d(%s);\n' "$3" "$i" "$t"; fi
            i=$((i + 1))
        done
        printf '}\n'
    done
    n=1; [ -n "$t" ] && n=0
    cat <<EOF
fn add(sb, s: cstring): i64 { str_builder_add_cstr(sb, s); return 0; }
# variant i's document: its payload, or (\`bare\` 1) its name alone
fn doc(p: cstring, i, bare): i64 {
    var sb = str_builder_new();
    if (bare == 0) { add(sb, "{"); }
    add(sb, "\""); add(sb, p); str_builder_add_int(sb, i); add(sb, "\"");
    if (bare == 0) { add(sb, ":$v}"); }
    return str_builder_build(sb);
}
fn run(p: cstring, n, ds, enc): i64 {
    for (var i = $n; i < n; i += 1) {
        var j = doc(p, i, $n);
        var e = fncall1(ds, str_data(j));
        if (e == 0) { return 1; }
        var sb = str_builder_new();
        fncall2(enc, e, sb);
        if (str_eq(str_builder_build(sb), j) != 1) { return 2; }
        if ($n == 0) { if (fncall1(ds, str_data(doc(p, i, 1))) != 0) { return 3; } }
    }
    return 0;
}
fn main(): i64 {
    alloc_init();
    var r = run("b", 256, &Big_from_json_str, &Big_to_json);
    if (r != 0) { return r; }
    r = run("m", $tmid, &Mid_from_json_str, &Mid_to_json);
    if (r != 0) { return r + 4; }
    println("ok");
    return 0;
}
var rc = main();
syscall(SYS_EXIT, rc);
EOF
}

# gen_dbg <kind>: 'Big', 256 fields of the kind, all 0 but an i8's (field i holds i % 100): exit 1 / 2 when its text is not every
# field's, without and with 'alternate'; 'Tag', 256 variants that carry the kind: 3 when one's is not its own.
gen_dbg() {
    u=1
    case $1 in
        i8)   t=i8; v=0 ;;
        u64)  t=u64; v=0 ;;
        f64)  t=f64; v=0.0 ;;
        f32)  t=f32; v=0.0 ;;
        bool) t=bool; v=false ;;
        str)  t=Str; v=null ;;
        cstr) t=cstring; v=null ;;
        nest) t=pt; v='pt { x: 0, y: 0 }' ;;
        en)   t=ev; v=0 ;;
        vi)   t='Vec<i64>'; v='[]' ;;
        vv)   t='Vec<Vec<pt>>'; v='[]' ;;
        ai)   t='i16[2]'; v='[0, 0]'; u=0 ;;
        as)   t='pt[2]'; v='[pt { x: 0, y: 0 }, pt { x: 0, y: 0 }]'; u=0 ;;
        tup)  t='(i64, f64, bool)'; v='(0, 0.0, false)'; u=0 ;;
    esac
    for m in syscalls string str alloc vec fnptr io float_text; do printf 'include "lib/%s.cyr"\n' "$m"; done
    printf '#derive(Debug)\nstruct pt { x; y; }\n#derive(Debug)\nenum ev { EA = 3; EB = 7; }\n#derive(Debug)\nstruct Big {\n'
    i=0; while [ "$i" -lt 256 ]; do printf '    v%d: %s;\n' "$i" "$t"; i=$((i + 1)); done
    printf '}\n#derive(Debug)\nenum Tag: union {\n'
    i=0; while [ "$i" -lt 256 ]; do if [ "$u" = 1 ]; then printf '    b%d(%s);\n' "$i" "$t"; else printf '    b%d(i64);\n' "$i"; fi; i=$((i + 1)); done
    printf '}\n'
    tv=$v; [ "$u" = 1 ] || tv=0
    i8=0; [ "$1" = i8 ] && i8=1
    cat <<EOF
fn add(sb, s: cstring): i64 { return str_builder_add_cstr(sb, s); }
fn main(): i64 {
    alloc_init();
    var p = alloc(sizeof(Big));
    memset(p, 0, sizeof(Big));
    if ($i8 == 1) { for (var i = 0; i < 256; i += 1) { store8(p + i, i % 100); } }
    var w = str_builder_new();
    add(w, "Big {");
    for (var i = 0; i < 256; i += 1) {
        if (i > 0) { add(w, ","); }
        add(w, " v"); str_builder_add_int(w, i); add(w, ": ");
        if ($i8 == 1) { str_builder_add_int(w, i % 100); } else { add(w, "$v"); }
    }
    add(w, " }");
    var sb = str_builder_new();
    if (Big_debug(p, sb, 0) != 0) { return 1; }
    if (str_eq(str_builder_build(sb), str_builder_build(w)) != 1) { return 1; }
    sb = str_builder_new();
    if (Big_debug(p, sb, 1) != 0) { return 2; }
    var a = str_builder_build(sb);
    var n = 0;
    for (var i = 0; i + 6 <= str_len(a); i += 1) { if (memeq(str_data(a) + i, "\n    v", 6) == 1) { n = n + 1; } }
    if (n != 256) { return 2; }
    var e = alloc(sizeof(Tag));
    for (var i = 0; i < 256; i += 1) {
        memset(e, 0, sizeof(Tag));
        store64(e, i);
        sb = str_builder_new();
        if (Tag_debug(e, sb, 0) != 0) { return 3; }
        w = str_builder_new();
        add(w, "b"); str_builder_add_int(w, i); add(w, "($tv)");
        if (str_eq(str_builder_build(sb), str_builder_build(w)) != 1) { return 3; }
    }
    println("ok");
    return 0;
}
var rc = main();
syscall(SYS_EXIT, rc);
EOF
}

# row <kind> <mid> <what>: build and run the row on each leg
row() {
    id=$1
    gen "$1" "$2" > "$D/$id.cyr"
    for leg in elf rel pe macho; do
        o="$D/${id}_$leg"
        crc=0
        case $leg in
            elf)   "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
            rel)   CYRIUS_RELEASE=1 "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
            pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$id.cyr" > "$o.exe" 2> "$o.err" || crc=$? ;;
            macho) CYRIUS_MACHO=1 "$CC" < "$D/$id.cyr" > "$o" 2> "$o.err" || crc=$? ;;
        esac
        what="$3 $leg: 256 and $2 fields"
        if [ "$crc" != 0 ]; then bad "$what: refused (rc $crc): $(grep -m1 '^error' "$o.err" || head -1 "$o.err")"; continue; fi
        rc=0; out=''
        case $leg in
            elf|rel)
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
row un 98 'untyped'
row i64 98 'i64'
row i8 98 'i8'
row u32 98 'u32'
row u64 128 'u64'
row au 128 'u64[2]'
row vu 128 'Vec<u64>'
row nr 128 'nested array-form pr'
row vr 128 'Vec<pr>'
row ar 128 'pr[2]'
row rb 128 'the array form, of pr'
row f64 47 'f64'
row f32 47 'f32'
row bool 164 'bool'
row str 76 'Str'
row cstr 42 'cstring'
row nest 164 'nested pt'
row vi 109 'Vec<i64>'
row vf 109 'Vec<f64>'
row vp 23 'Vec<pt>'
row en 128 'enum ev'
row ve 128 'Vec<ev>'
row ai 128 'i16[2]'
row af 128 'f32[2]'
row ab 128 'bool[2]'
row as 128 'pt[2]'
row mx 128 'a matrix of *f64'
row t_no 128 'an inline enum, no payload'
row t_f32 128 'an inline enum of f32'
row t_bool 128 'an inline enum of bool'
row t_str 128 'an inline enum of Str'
row t_nest 128 'an inline enum of pt'
row t_vf 128 'an inline enum of Vec<f64>'
row t_vp 128 'an inline enum of Vec<pt>'
row d_i8 256 'Debug of i8'
row d_u64 256 'Debug of u64'
row d_f64 256 'Debug of f64'
row d_f32 256 'Debug of f32'
row d_bool 256 'Debug of bool'
row d_str 256 'Debug of Str'
row d_cstr 256 'Debug of cstring'
row d_nest 256 'Debug of pt'
row d_en 256 'Debug of enum ev'
row d_vi 256 'Debug of Vec<i64>'
row d_vv 256 'Debug of Vec<Vec<pt>>'
row d_ai 256 'Debug of i16[2]'
row d_as 256 'Debug of pt[2]'
row d_tup 256 'Debug of a tuple'
for k in un i8 u64 f64 f32 bool str cstr nest en vi vf vp vr ve ai af ab as ar nr rb mx t_no t_str t_nest t_vp; do row s_$k 128 "strict, $k"; done

# anti-vacuous: every row reached a verdict on each of the four legs
total=$((pass + fails))
if [ "$total" -ne 300 ]; then bad "the rows reached $total verdicts (want 300: 75 rows x 4 legs)"; fi
echo "$G: $pass passed, $fails failed"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — the PE rows were built, not run (no wine); every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G"
exit 0
