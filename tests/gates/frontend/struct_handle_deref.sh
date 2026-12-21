#!/bin/sh
# Gate: a struct HANDLE under `*` — 6.8.0 (AGENT DEFAULTS a20 and a21, the coordinator's, 2026-12-20; met by 6.8.0's
# typing lane beside a13, older than 6.8.0).
#
# A struct variable whose slot holds the record's ADDRESS is a handle (6.7.10's handle line: `var q: P3 = alloc(24);`,
# a pointer-mode global, a closure's capture of one). It is typed `P3`, not `*P3`, so the dereference typer
# (`_hl_dpsid`, src/frontend/parse/decl/handle.cyr) answered 0 for `*q`, and `*q` read the record's FIRST WORD: every
# struct slot then took that word as the record.
#
#   H  (a20) `*q` of a plain struct handle is the struct q points at, as `*p` of a `*P3` is (6.7.10's decision 6) and as
#      a13 made `*u` of a `Str` handle: `_hl_dpsid`'s handle arm (`_hl_hdl` -> `_hl_hst`) types it a `*P3`. H0 the
#      staged repro verbatim (139 -> 42); H1 `l = *q` (12 with a false warning -> 42); H2 `sz(*q)` (139); H3 `o.s = *q`
#      and `O { *q, 1 }` (10; refused); H4 `return *q;` (refused "struct-return fn: return must be a bare local
#      identifier"); H5 `(*q).y`, `((*q).me()).y` (refused "not a struct") and `*(*n).p` of a `*P3` field (refused);
#      H6 `*q + l` dispatches P3_add (139); H7 a handle global, a capture, a bound handle (139); H8 a 4-byte handle's
#      `*q` reads 4 bytes (`_deref_small`; it read 8, past the record); H9 top level, in the declaration zone and after
#      a statement (139); H10 `var l: T = *q;` at T = P3 (139). HA tests/tcyr/crossos/struct_handle_deref.tcyr. Each RED
#      before.
#      HK1 `var l: P2 = *q;` refused by name as `*p` is (it compiled: a P2 handle on the first word); HK2 / HK2b `if (*q)`
#      and `*q % 2` refused in D111's words as `*p`'s are (they read the first word); HK3 an untyped `var x = *q;` takes
#      the first word, as `*p` does (a regression row, green before); HK4 a zone `var W: P3 = *U;` whose U the zone types
#      from a struct call says the call's refusal alone (a regression row: a second error, in a `Str`'s words, came with
#      the first cut).
#   S  (a21) a store THROUGH a struct handle is the same store through a `*S` / `*Str`: the store consumers (`_dst_struct`,
#      `_dsr_*`, `_istr_dsdx` / `_istr_dsto` / `_istr_dsvc`, the write scan `_deref_struct_at`) ask `_hl_dpsid` with its
#      handle arm, where a13 kept them on `_hl_dpsid_p` (no handle). S0 the staged repro verbatim, `*u = t` of a frame's
#      inline `Str` through a `Str` handle, refused as would-dangle (6.7.13's D7 (1); it stored t's data word: 3); S1a-S1c
#      the same through a `Str` parameter, a handle global, a `Str` field; S2 `*u = gt`, `*GU = h`, `*o.s = gt`, `*u = *p`
#      store the address, as through a `*Str` (D7 (1), 6.7.16's D73; they stored the data word); S3 `*o.s = mkq()` in a
#      `*Str`'s D18 words; S4 a plain handle's `*q = t` / `mk3(10)` / `*p2` / `p2` / `h2` / `GT` copy, a global's and a
#      capture's too (refused, or a word stored, before); S5 `*q += 1` refused as `*p += 1` is (it added to the first
#      word); S6 `*q = t2` of another struct in `*p`'s words; S7 a 4-byte handle's `*q = 9` / `*q = s` write its 4 bytes
#      (`*q = 9` wrote 8). Each RED before. S8 `*q = 10` stores the word (a regression row, green before). The `Str` rows
#      HSK1-HSK3 of inline_str_value.sh are re-pinned the same way.
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-20; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (d84e6b70a, this gate laid over it) -> RED: H0-H10, HA, HK1, HK2, HK2b on every leg
#   M-HD1 `_hl_hdl` without the plain handle arm        -> H0
#   M-HD2 `_sci_star` without it (`* IDENT ;`)          -> H0
#   M-HD3 `_hl_hst_nm` without the capture arm          -> H7
#   M-HD4 `_hl_hst_nm` without the global arm           -> H7
#   M-HD5 `_deref_small` without the handle arm         -> H8
#   M-HD6 `_pf_ty` without it (`*(*n).p`)             -> H5
#   M-HD7 `_hl_dstep` without the handle line           -> H6
#   the a20 commit (dbbf639a6, this gate laid over it)  -> RED: S0-S7, HA on every leg (S8 green)
#   M-HS1 `_dst_struct` without the handle arm          -> S4
# mutant: M-HD1 src/frontend/parse/decl/handle.cyr _hl_hdl "    return _hl_hst(S, a, e);" => "    return 0;" -> "H0 "
# mutant: M-HD2 src/frontend/parse/decl/handle.cyr _sci_star "    if (_hl_hdl(S, ti + 1, ti + 2) > 0) { return 0; }" => "    if (_hl_hstr(S, ti + 1, ti + 2) > 0) { return 0; }" -> "H0 "
# mutant: M-HD3 src/frontend/parse/decl/handle.cyr _hl_hst_nm "            return _hl_hst_sid(S, 0 - _cl_snap_type(esl));" => "            return 0;" -> "H7 "
# mutant: M-HD4 src/frontend/parse/decl/handle.cyr _hl_hst_nm "    return _hl_hst_sid(S, GVTYPE(S, gvi));" => "    return 0;" -> "H7 "
# mutant: M-HD5 src/frontend/parse/expr/deref.cyr _deref_small "    if (st < 1) { if (_hl_hst(S, d + 1, GTI(S)) <= 0) { return 0; } }" => "    if (st < 1) { return 0; }" -> "H8 "
# mutant: M-HD6 src/frontend/parse/expr/postfix.cyr _pf_ty "        if (t <= 0) { t = _hl_hdl(S, a + 1, e); }" => "        if (t <= 0) { t = _hl_hstr(S, a + 1, e); }" -> "H5 "
# mutant: M-HD7 src/frontend/parse/decl/handle.cyr _hl_dstep "    if (_hl_dhs == 1) { return 1; }" => "" -> "H6 "
# mutant: M-HS1 src/frontend/parse/deref_store.cyr _dst_struct "    var sid = _hl_dpsid(S, d + 1, GTI(S));" => "    var sid = _hl_psid(S, d + 1, GTI(S));" -> "S4 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=struct_handle_deref
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
WP="$T/wine"
WHM="$T/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT"
fails=0
skips=0
rows=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

A64="$T/cc_a64"
QEMU=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$A64" 2> "$T/cc_a64.err" && [ -s "$A64" ]; then chmod +x "$A64"; QEMU=1
    else bad "src/main_aarch64.cyr did not build: $(grep '^error' "$T/cc_a64.err" | head -1 || true)"; fi
else echo "  SKIP the aarch64 leg — qemu-aarch64 not installed"; skips=$((skips + 1)); fi
CX=0
CXC="$T/cc_cx"
if "$CC" < src/main_cx.cyr > "$CXC" 2> "$T/cc_cx.err" && [ -s "$CXC" ] \
   && "$CC" < programs/cxvm.cyr > "$T/cxvm" 2> "$T/cxvm.err" && [ -s "$T/cxvm" ]; then
    chmod +x "$CXC" "$T/cxvm"; CX=1
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build: $(grep '^error' "$T/cc_cx.err" "$T/cxvm.err" | head -1 || true)"; fi
WINE=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP the PE run leg — wine not installed (the PE refusals still run)"; skips=$((skips + 1)); fi

# compile <leg> <name>: $T/<name>.<leg> (+ .err); rc in $crc
compile() {
    crc=0
    case $1 in
        x86_64)  timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        aarch64) timeout 60 "$A64" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        cx)      timeout 60 "$CXC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
        pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$T/$2.cyr" > "$T/$2.$1" 2> "$T/$2.$1.err" || crc=$? ;;
    esac
}
legs() {
    l="x86_64"
    [ "$QEMU" -eq 1 ] && l="$l aarch64"
    [ "$CX" -eq 1 ] && l="$l cx"
    echo "$l pe"
}
# execute <leg> <name>: runs $T/<name>.<leg>; its exit in $got, its last output line in $last
execute() {
    got=0
    chmod +x "$T/$2.$1"
    case $1 in
        x86_64)  timeout 60 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        aarch64) timeout 120 qemu-aarch64 "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        cx)      timeout 120 "$T/cxvm" < "$T/$2.$1" > "$T/$2.$1.out" 2>&1 || got=$? ;;
        pe)      cp "$T/$2.$1" "$T/$2.exe"
                 (cd "$T" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                     WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > "$T/$2.$1.out" 2> /dev/null) || got=$? ;;
    esac
    last=$(tail -1 "$T/$2.$1.out" | tr -d '\r')
}
# refused <name> <fragment> <what>: the source is $T/<name>.cyr; ONE `^error` line, holding <fragment>; no warning,
# no binary
refused() {
    rows=$((rows + 1))
    for leg in $(legs); do
        compile "$leg" "$1"
        n=$(grep -c '^error' "$T/$1.$leg.err" || true)
        w=$(grep -c '^warning' "$T/$1.$leg.err" || true)
        if [ "$crc" -eq 0 ]; then bad "$1 $3 ($leg): BUILT (rc 0)"
        elif ! grep '^error' "$T/$1.$leg.err" | head -1 | grep -qF "$2"; then bad "$1 $3 ($leg): refused, but not as expected: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"
        elif [ "$n" -ne 1 ]; then bad "$1 $3 ($leg): $n error lines (want 1)"
        elif [ "$w" -ne 0 ]; then bad "$1 $3 ($leg): a warning beside the refusal: $(grep '^warning' "$T/$1.$leg.err" | head -1 || true)"
        elif [ -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): refused, but a binary was written"
        else ok "$1 $3 ($leg): refused"; fi
    done
}
# runs <name> <want> <what>: compiles with no error or warning and exits <want> on every leg
runs() {
    rows=$((rows + 1))
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $3 ($leg): did not build (rc $crc): $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        if grep -q '^warning' "$T/$1.$leg.err"; then bad "$1 $3 ($leg): a warning: $(grep '^warning' "$T/$1.$leg.err" | head -1)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" = "$2" ]; then ok "$1 $3 ($leg): exit $got"; else bad "$1 $3 ($leg): exit $got, want $2"; fi
    done
}
# tcyr <name> <file>: the crossos values file builds and passes every assertion on every leg
tcyr() {
    rows=$((rows + 1))
    [ -f "$2" ] || { bad "$1 $2 is missing"; return; }
    N=$(grep -cE '^[[:space:]]*assert(_[a-z]+)?\(' "$2")
    cp "$2" "$T/$1.cyr"
    for leg in $(legs); do
        [ "$leg" = pe ] && [ "$WINE" -eq 0 ] && continue
        compile "$leg" "$1"
        if [ "$crc" -ne 0 ] || [ ! -s "$T/$1.$leg" ]; then bad "$1 $2 ($leg): did not build: $(grep '^error' "$T/$1.$leg.err" | head -1 || true)"; continue; fi
        execute "$leg" "$1"
        if [ "$got" -eq 0 ] && [ "$last" = "$N passed, 0 failed ($N total)" ]; then ok "$1 ($leg): $last"
        else bad "$1 ($leg): exit $got, '$last' (want $N passed): $(grep FAIL "$T/$1.$leg.out" | head -2 | tr '\n' ' ')"; fi
    done
}
SWU="a struct value cannot be used as an integer"

echo "=== H (a20): *q of a plain struct handle is the struct q points at, as *p of a *P3 is ==="
HH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct O { s: P3; n; }
struct N { p: *P3; k; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }
fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }
fn P3_add(a: P3, b: P3): P3 { var r: P3 = P3 { a.x + b.x, a.y + b.y, a.z + b.z }; return r; }
fn rawq(): *P3 { return alloc(24); }
impl P3 { fn me(self): P3 { return self; } }
'
hsrc() { printf '%s%s\nsyscall(60, main());\n' "$HH" "$2" > "$T/$1.cyr"; }
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x: i64; y: i64; z: i64; }' \
  'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = *q; return l.x + l.y + l.z; }' \
  'syscall(60, main());' > "$T/H0.cyr"
runs H0 42 "the staged repro verbatim: var l: P3 = *q; (139 before)"
hsrc H1 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = P3 { 0, 0, 0 }; l = *q; q.x = 0; return sz(l); }'
runs H1 42 "l = *q copies (12 before, with a false warning)"
hsrc H2 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; return sz(*q) + sz((*q)) - 42; }'
runs H2 42 "sz(*q), sz((*q)) into a by-value parameter"
hsrc H3 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var z: P3 = P3 { 0, 0, 0 }; var o: O = O { z, 1 }; o.s = *q; var o2: O = O { *q, 1 }; q.x = 0; return sz(o.s) + sz(o2.s) - 42; }'
runs H3 42 "o.s = *q and O { *q, 1 } (a field store, a literal element)"
hsrc H4 'fn rq(): P3 { var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; return *q; }
fn main(): i64 { alloc_init(); return sz(rq()); }'
runs H4 42 "return *q; from a fn returning P3"
hsrc H5 'fn main(): i64 {
    alloc_init();
    var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2;
    var n: N = alloc(16); n.p = rawq(); n.p.x = 10; n.p.y = 30; n.p.z = 2;
    var l: P3 = *(*n).p;
    return ((*q).me()).y + (*q).y + sz(l) - 60;
}'
runs H5 42 "(*q).y, ((*q).me()).y, *(*n).p (a *P3 field after (*n))"
hsrc H6 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var l: P3 = P3 { 0, 0, 0 }; var r: P3 = *q + l; return sz(r); }'
runs H6 42 "*q + l dispatches P3_add"
hsrc H7 'var GQ: P3 = 0;
fn main(): i64 {
    alloc_init();
    GQ = alloc(24); GQ.x = 10; GQ.y = 30; GQ.z = 2;
    var lg: P3 = *GQ;
    var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2;
    var c = |k| { var lc: P3 = *q; return sz(lc) + k; };
    var q2: P3 = q;
    var lb: P3 = *q2;
    var r = fncall1(c, 10);
    GQ.x = 0; q.x = 0;
    return sz(lg) + r + sz(lb) - 42 - 52;
}'
runs H7 42 "*GQ of a handle global, *q of a captured handle, *q2 of a bound handle"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct S4 { a: i32; }' 'fn main(): i64 {' '    alloc_init();' \
  '    var b = alloc(16);' '    store64(b, 0x2300000007);' '    var q: S4 = b;' '    var x = *q;' '    var l: S4 = *q;' \
  '    return x + (x >> 32) * 100 + l.a + 28;' '}' 'syscall(60, main());' > "$T/H8.cyr"
runs H8 42 "a 4-byte handle's *q reads its 4 bytes, as *p does (it read 8: 0x23 from past the record)"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'fn sz(v: P3): i64 { return v.x + v.y + v.z; }' \
  'fn rawp(): *P3 { return alloc(24); }' 'fn mkp(): *P3 { var p: *P3 = rawp(); p.x = 10; p.y = 30; p.z = 2; return p; }' \
  'var GQ: P3 = mkp();' 'var W: P3 = *GQ;' 'var W2: P3 = (*GQ);' 'GQ.x = 0;' 'var GH: P3 = mkp();' 'var L: P3 = *GH;' \
  'var M: P3 = P3 { 0, 0, 0 };' 'M = *GH;' 'GH.x = 0;' 'syscall(60, sz(W) + W2.x + sz(L) + M.x - 62);' > "$T/H9.cyr"
runs H9 42 "top level: *GQ in the declaration zone, *GH after a statement (a declaration and an assignment)"
hsrc H10 'fn gl<T>(n): i64 { var q: T = alloc(24); q.x = n; q.y = 30; q.z = 2; var l: T = *q; q.x = 0; return l.x + l.y + l.z; }
fn main(): i64 { alloc_init(); return gl<P3>(10); }'
runs H10 42 "var l: T = *q; at T = P3"
tcyr HA tests/tcyr/crossos/struct_handle_deref.tcyr
hsrc HK1 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); var l: P2 = *q; return 0; }'
refused HK1 "cannot copy '*q' into a variable of a different struct/vector type: 'l'" "var l: P2 = *q; refused as *p is (it compiled)"
hsrc HK2 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); if (*q) { return 1; } return 0; }'
refused HK2 "$SWU - '*q' is the struct 'P3'" "if (*q) refused in D111's words, as if (*p) is (it read the first word)"
hsrc HK2b 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); return *q % 2; }'
refused HK2b "$SWU - '*q' is the struct 'P3'" "*q % 2, as *p % 2"
hsrc HK3 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.x = 10; q.y = 30; q.z = 2; var x = *q; return x + 32; }'
runs HK3 42 "an untyped var x = *q; takes the first word, as *p does (a regression row)"
printf '%s\n' 'include "lib/alloc.cyr"' 'struct P3 { x; y; z; }' 'fn sz(v: P3): i64 { return v.x + v.y + v.z; }' \
  'fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }' 'var U = mk3(10);' 'var W: P3 = *U;' \
  'syscall(60, sz(W));' > "$T/HK4.cyr"
refused HK4 "5:9: 'mk3' returns a struct by value, and a struct result needs storage in a fn's frame" "a zone *U of a struct call says the call's refusal alone (a regression row)"

echo "=== S (a21): a store THROUGH a struct handle is the store through a *S / *Str ==="
printf '%s\n' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/str.cyr"' \
  'fn main(): i64 { alloc_init(); var u = str_from("abc"); var t: Str = Str { "xy", 2 }; *u = t; return str_len(u); }' \
  'syscall(60, main());' > "$T/S0.cyr"
refused S0 "4:92: cannot store the inline Str 't' through a pointer - its header lives in this frame and would dangle" "the staged repro verbatim: *u = t refused as through a *Str (it stored t's data word: 3)"
SH='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
struct W { s: Str; n; }
struct Q1 { a; b; }
fn mkq(): Q1 { var r: Q1; r.a = 7; r.b = 8; return r; }
var gt: Str = Str { "xyz", 3 };
var GU: Str = 0;
'
ssrc() { printf '%s%s\nsyscall(60, main());\n' "$SH" "$2" > "$T/$1.cyr"; }
ssrc S1a 'fn st(u: Str): i64 { var t: Str = Str { "xy", 2 }; *u = t; return str_len(u); }
fn main(): i64 { alloc_init(); return st(str_from("abc")); }'
refused S1a "cannot store the inline Str 't' through a pointer" "*u = t through a Str parameter"
ssrc S1b 'fn main(): i64 { alloc_init(); GU = str_from("abc"); var t: Str = Str { "xy", 2 }; *GU = t; return str_len(GU); }'
refused S1b "cannot store the inline Str 't' through a pointer" "*GU = t through a Str handle global"
ssrc S1c 'fn main(): i64 { alloc_init(); var o: W = W { str_from("abc"), 1 }; var t: Str = Str { "xy", 2 }; *o.s = t; return str_len(o.s); }'
refused S1c "cannot store the inline Str 't' through a pointer" "*o.s = t through a Str field"
ssrc S2 'fn st(u: Str): i64 { var p: *Str = str_from("klmn"); *u = *p; return (load64(u) == p) * 10 + str_len(u); }
fn main(): i64 {
    alloc_init();
    var u = str_from("abc");
    *u = gt;
    var r = (load64(u) == &gt) * 10 + str_len(u);
    GU = str_from("abc");
    var h = str_from("pq");
    *GU = h;
    r = r + (load64(GU) == h) * 10 + str_len(GU);
    var o: W = W { str_from("abc"), 1 };
    *o.s = gt;
    r = r + (load64(o.s) == &gt) * 10;
    return r + st(str_from("abc")) - 7;
}'
runs S2 42 "*u = gt, *GU = h, *o.s = gt, *u = *p (a parameter) store the address, as through a *Str (D7 (1), D73)"
ssrc S3 'fn main(): i64 { alloc_init(); var o: W = W { str_from("abc"), 1 }; *o.s = mkq(); return 0; }'
refused S3 "cannot copy 'mkq' into a variable of a different struct/vector type: 's'" "*o.s = mkq() in a *Str's D18 words (it said D13's)"
PSH='include "lib/alloc.cyr"
struct P3 { x; y; z; }
struct P2 { a; b; }
struct S4 { a: i32; }
fn sz(v: P3): i64 { return v.x + v.y + v.z; }
fn mk3(a): P3 { var r: P3 = P3 { a, 30, 2 }; return r; }
fn rawq(): *P3 { return alloc(24); }
var GT: P3 = P3 { 1, 1, 40 };
var GQ: P3 = 0;
'
psh() { printf '%s%s\nsyscall(60, main());\n' "$PSH" "$2" > "$T/$1.cyr"; }
psh S4 'fn main(): i64 {
    alloc_init();
    var q: P3 = alloc(24);
    var t: P3 = P3 { 1, 1, 40 };
    *q = t;
    t.x = 9;
    var r = sz(q) - 42;
    *q = mk3(10);
    r = r + sz(q) - 42;
    var p2: *P3 = rawq(); p2.x = 10; p2.y = 30; p2.z = 2;
    q.x = 0;
    *q = *p2;
    r = r + sz(q) - 42;
    q.x = 0;
    *q = p2;
    r = r + sz(q) - 42;
    var h2: P3 = alloc(24); h2.x = 1; h2.y = 1; h2.z = 40;
    *q = h2;
    r = r + sz(q) - 42;
    *q = GT;
    r = r + sz(q) - 42;
    GQ = alloc(24);
    *GQ = h2;
    var c = |k| { *q = t; return sz(q) + k; };
    return r + sz(GQ) + fncall1(c, 0) - 41 - 9;
}'
runs S4 42 "*q = t / mk3(10) / *p2 / p2 / h2 / GT copy, *GQ = h2, *q = t in a closure (refused or a word before)"
psh S5 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); *q += 1; return 0; }'
refused S5 "compound assignment to the struct 'q' points at is refused" "*q += 1 refused as *p += 1 is (it added to the first word)"
psh S6 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); var t2: P2 = P2 { 1, 2 }; *q = t2; return 0; }'
refused S6 "cannot copy 't2' into a variable of a different struct/vector type: 'q'" "*q = t2 of another struct, in *p's words (it said D13's)"
psh S7 'fn main(): i64 {
    alloc_init();
    var b = alloc(16);
    store64(b, 0 - 1);
    var q: S4 = b;
    *q = 9;
    var s: S4 = S4 { 7 };
    var r = (load64(b) >> 32 == 0xFFFFFFFF) * 10 + q.a;
    *q = s;
    return r + (load64(b) >> 32 == 0xFFFFFFFF) * 10 + q.a + 6;
}'
runs S7 42 "a 4-byte handle: *q = 9 and *q = s write its 4 bytes, as through a *S4 (*q = 9 wrote 8)"
psh S8 'fn main(): i64 { alloc_init(); var q: P3 = alloc(24); q.y = 30; q.z = 2; *q = 10; return sz(q); }'
runs S8 42 "*q = 10 stores the word, as through a *P3 (a regression row)"

FLOOR=28
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
echo "PASS: $G — $rows rows: *q of a struct handle is the struct q points at, as *p of a *S is (a20); a store through a handle is the store through a *S / *Str (a21) ($skips legs skipped)"
