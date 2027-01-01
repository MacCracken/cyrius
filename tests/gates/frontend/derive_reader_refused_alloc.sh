#!/bin/sh
# tests/gates/frontend/derive_reader_refused_alloc.sh — 6.7.21 (item 2 of
# issues/archived/2026-11-07-derive-serialize-reader-memsets-a-refused-allocation.md)
#
# A REFUSED ALLOCATION INSIDE A `#derive(Serialize)` READER IS ITS FAILURE, 0 — NEVER A STRUCT WITH THAT FIELD ABSENT.
# The two decoders (`T_from_json_str` the scanner, `T_from_json(pairs)` the pairs form) return 0 when an allocation
# a field's read needs is refused: the pairs form's key (it was `str_from("<field>")`, and a refused one passed 0,
# which bayan answers "absent"), a `Str` / `cstring` field's copy (its 0 was stored as the field) and a nested
# object's bayan_json_parse (the inner decoder made a zeroed struct of the 0 and it was copied in). Each decode
# returned its struct, non-zero, holding a value the document did not say. The pairs form now looks the key up as
# the C string it is (`bayan_json_get_by_cstr`: no allocation), and a refused copy or parse clears the decoder's
# `_vok`, so it returns 0 at its end (src/frontend/lex/pp/accessor.cyr PP_DTEXT_HELPERS / PP_DTEXT_ARM,
# serialize.cyr PP_DPAIRS_KEY / PP_DNEST_PAIRS). Item 1 (a refused struct allocation, 6.7.19) is R2's. Item 3 (6.7.21's
# a8, wave 2): the writer that reports a refused allocation, `Name_to_json_a`, is W's; the filed repro's cases 2 / 3 / 4
# (the back-compat writer and str_builder_putc keep their exit, str_join returns 0) are R1's.
#
#   R1  the filed repro VERBATIM (its manifest's stdlib list prepended in order: syscalls string alloc str fmt vec io
#       args math bayan; it replaces `alloc` with one refusing the N-th request after fi_arm(N)), cases 1 (the
#       scanner) and 5 (the pairs form) at N = 0 .. 6. A decode of `{"rate":1.5,"kind":2,"label":"x"}` makes three
#       allocations in each decoder (the struct, the label's decoded bytes, its Str header), so N = 1 .. 3 print
#       `0 returned` and N = 0, 4 .. 6 (nothing refused) the whole struct, `kind = 2, label = x`. Through 6.7.20:
#       case 1 N = 2 / 3 and case 5 N = 4 .. 6 gave `label = (null)`, case 5 N = 3 `kind = 0`, and case 5 N = 2
#       (a refused "rate" key) the struct with rate 0 — each a non-zero struct, exit 0. Cases 2 / 3 / 4 at N = 0 .. 5
#       (6.7.21's wave 2): N = 1 exits 1 "str_builder: alloc failed" for 2 / 3 (the back-compat abort, kept; their
#       `_a` twins are W's), and case 4 (str_join) prints `0 returned` at N = 1 / 2 (6.7.20: exit 139 at N = 1).
#   W   tests/tcyr/crossos/derive_writer_refused.tcyr on every leg, cx included: `Name_to_json_a` (6.7.21's a8)
#       returns -1 for each refused allocation of every field kind's arm and never exits, its bytes the plain
#       writer's; every leg's total the first run's (floor 96).
#   V   (6.7.23) tests/tcyr/crossos/derive_tagged_variants.tcyr on every leg, cx included: each allocation an inline enum's
#       decode makes (its own, a payload's, a `Vec` of it) refused alone is 0, and `E_to_json_a`'s refused grow -1.
#   S   (6.8.9) tests/tcyr/crossos/derive_strict.tcyr on every leg, cx included: each allocation that a strict type's decode makes
#       refused alone is 0, and `T_from_json_why` tells it as that.
#   R2  the filed real-heap repro VERBATIM under `ulimit -v 1048576` (x86_64 legs): the heap exhausted, the
#       scanner prints `0 returned`, exit 0 (6.7.18: exit 139 in the memset; fixed in 6.7.19, kept as a row).
#   R3  (6.7.21's a20 / a21) the fe review's staged repro VERBATIM, on every leg and cx: a document holding a key
#       twice decodes to 0 through both decoders, at the top and in a nested object, and `T_from_json(0)` is 0 — it
#       prints `1` (the slot's tree: 213001, the scanner last-wins and the pairs form's 0 a zeroed struct).
#   D   (6.7.21's a32, the derive review) the staged repro (6.7.21's a32 — a staged find, never filed): D.cyr below, a
#       `Vec<Self>` document argv(1) deep (`{"kids":[` d times, then `]}` d times: 2d levels) through
#       `T_from_json_str`. bayan_json_parse refuses a document nested past 128 levels (`_JP_MAX_DEPTH`, the top-level
#       object counted), and the scanner now refuses at the same level, before it recurses (src/frontend/lex/pp/
#       serialize.cyr PP_DJV_CAP): 64 deep (128 levels) prints 1, 65 deep 0, and the repro's 44,000 deep 0 with exit 0
#       — the tree before faulted there (exit 139 on an 8 MB x86_64 stack; the depths each scanner reached are in
#       CHANGELOG [6.7.21]). On the x86 legs 4,000,000 deep (a 44 MB document) is refused within 3 s, on aarch64
#       (qemu) within 20 s: an element whose decode is refused ends its `Vec` loop, so the scan stops at the cap
#       whatever the document's size (re-walking each refused element, 64 levels of it, took 5.8 s there); and under
#       qemu only that row faults without the entry check (qemu's guest stack outlasts 44,000 levels of the
#       recursion, and the value walk's own cap still answers 0). Every leg runs under `ulimit -s 8192` (PE: its own
#       reserve, under wine), and cx runs D.cyr with each depth compiled in (cxvm passes no arguments). The decode now
#       holds at most 128 levels, so D no longer sees a key set paid once a level (the first cut, a783b69a7): T's
#       chain-of-33 allocation row is the one that does.
#   T   tests/tcyr/crossos/derive_decoders_agree.tcyr on every leg, cx included: its "refused read" rows hold every
#       other shape — a bare value's text copy, a cstring, a nested object's parse (the pairs form), a null / missing
#       key (no failure, no allocation), the pairs form allocating no key, and every allocation of an every-kind
#       struct's decode refused alone, through both decoders, and (6.7.21) the a20 / a21 rows and the key set's — and
#       every leg's total is the x86 run's (floor 831).
#   X   (6.7.21's a8, the derive review) a program that already defines `<T>_to_json_a` / `<E>_to_json_a` for a
#       derived struct / enum: taking 3 parameters it gets the duplicate-fn warning and replaces the derive's writer
#       (the last definition wins: a nested struct's `_to_json_a` calls the user's fn); any other arity stops the
#       build (`duplicate fn '..' disagrees about arity`). The guide said "the duplicate-fn warning" for both. x86 only
#       (the frontend's answer, one on every target).
# Legs: x86_64 ELF (default, CYRIUS_RELEASE=1, CYRIUS_DCE=1), aarch64 (qemu), PE (wine, a private prefix),
# and for T, W and R3 cx (cxvm). R1 / R2 do not run on cx: the repro's own allocator maps its arena with a raw mmap and reads
# argv, and a cx guest has neither (cxvm answers mmap -38 and passes no arguments: docs/stdlib-reference.md § args).
#
# MUTATION LEDGER (2026-12-14; a scratch copy of src/ with the one change, its compiler built by the tree's cycc, this
# gate run with CYCC=<that compiler>; the aarch64 and cx legs' compilers are built from the TREE's src by CYCC, so they
# stay green under every mutant — to mutate those legs too, run the gate from a scratch copy of the tree holding the
# mutated src and its cycc, as the a32 review line below):
#   CYCC= the tree before (6180a0987)                   -> RED 40: R1 case 1 N 2 / 3 and case 5 N 2 .. 6 (7 a leg) and
#                                                          T (25 of its rows) on x86 / IR=1 / IR=3 / DCE=1 / PE
#   the text helpers' refused copy not reported (no     -> RED 25: R1 case 1 N 2 / 3 and case 5 N 2 / 3 and T (10 rows)
#   `ok` store, `_cy_pdec_*` answering 1)                  on the same five legs (`label = (null)`)
#   the pairs key back to `str_from("<field>")`         -> RED 30: R1 case 5 N 2 .. 6 (the keys' allocations shift the
#                                                          count) and T (20 rows) on the same five legs
#   the nested parse's `(_q != 0)` dropped               -> RED 5: T (2 rows) on the same five legs (the repro has no
#                                                          nested field)
#   a missing key's `_cy_pdec_*` answering 0             -> RED 5: T on the same five legs (exit 139 after its first
#                                                          failing row reads the 0)
#   real tree                                            -> GREEN 95
# 6.7.21's a20 / a21 (wave 2, 2026-12-14): CYCC= the tree before (fd8006cd1) -> RED 10: R3 (213001) and T (27 of its
# rows) on x86 / IR=1 / IR=3 / DCE=1 / PE; real tree -> GREEN 102. With the writer (a8, W and R1 cases 2 / 3 / 4):
# CYCC= the tree before -> RED 15: R3, T and W (the tcyr does not build: `Bn8_to_json_a` undefined) on those five
# legs; R1 cases 2 / 3 / 4 green there (the kept abort, and wave 1's str_join); real tree -> GREEN 199.
# The derive review's fixes (2026-12-14): D (+6). CYCC= the first cut (a783b69a7, a 1064-byte key set in every
# scanner's frame) -> RED 10: D (x86 exit 139, PE no output) and T (its chain-of-33 allocation row: the first cut's
# per-object sets allocate no table) on x86 / IR=1 / IR=3 / DCE=1 / PE; real tree -> GREEN 205. X (+3): CYCC= the
# tree before a8 (fd8006cd1, no `_to_json_a` derived) -> X RED 3 (X1 `Q_to_json_a` undefined, X2 / X3 build: rc 0);
# real tree -> GREEN 208. R1 cases 2 / 3 / 4 at N = 5 (+18: the filed repro's N = 1 .. 5, every leg): CYCC= the
# tree before (fd8006cd1) -> case 4 N = 5 green (6.7.21's wave-1 str_join), cases 2 / 3 green (the kept abort's N = 1
# only); real tree -> GREEN 226.
# 6.7.21's a32 (wave 3, 2026-12-14): D reworked (64 / 65 / 44,000 deep on every leg, cx included; 4,000,000 within 3 s
# on the x86 legs: +19). CYCC= the tree before (3418d9141) -> RED 19: T (its a32 rows, then a fault at 44,000 deep) and
# D 65 / 44,000 / 4,000,000 on the four x86 legs, T and D 44,000 on PE; the entry's cap check dropped -> RED 14 (T, D
# 44,000 and 4,000,000 fault on the x86 legs; T and D 44,000 on PE); a `Vec<struct>` element given its object's level
# (`_dd + 0`) -> RED 14 (the same); the `Vec` loop not ending at a refused element -> RED 4 (the x86 legs' 4,000,000
# row past 3 s: 5.8 s, where the tree takes 0.06 s); real tree -> GREEN 245.
# The derive3 review's fix (2026-12-14): D's 4,000,000 row on aarch64 too (+1) — the a64 leg's 44,000 row stays green
# without the entry check. The entry's cap check dropped (`_dd > 128` -> `_dd < 0 - 128`), measured from a scratch
# copy of the tree with that src and its cycc (so the aarch64 and cx compilers are the mutant's) -> RED 17: T and D
# 44,000 / 4,000,000 on the four x86 legs (exit 139), D a64 4,000,000 (exit 139; its 44,000 row and T green), T and D
# 44,000 on PE, T and D 44,000 on cx (`cx heap exhausted`); real tree -> GREEN 246.
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=derive_reader_refused_alloc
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
skips=0
oks=0
ok()  { oks=$((oks + 1)); }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }

# The filed repros, read where the issue keeps them (issues/repros/, or issues/archived/repros/ once it is archived).
RD="$ROOT/docs/development/issues/repros"
[ -f "$RD/2026-11-07-derive-serialize-reader-memsets-a-refused-allocation.cyr" ] \
    || RD="$ROOT/docs/development/issues/archived/repros"
R1F="$RD/2026-11-07-derive-serialize-reader-memsets-a-refused-allocation.cyr"
R2F="$RD/2026-11-07-derive-serialize-reader-memsets-a-refused-allocation-real-heap.cyr"
[ -f "$R1F" ] && [ -f "$R2F" ] \
    || { echo "FAIL: $G: the filed repros are missing (issues/repros/ and archived/repros/)"; exit 1; }
# The manifest's `[deps] stdlib` list, in its order, then the file (a raw cycc build, as `cyrius build` prepends them).
for r in R1 R2; do
    eval "f=\$${r}F"
    for m in syscalls string alloc str fmt vec io args math bayan; do
        printf 'include "lib/%s.cyr"\n' "$m"
    done > "$D/$r.cyr"
    cat "$f" >> "$D/$r.cyr"
done

# The legs this box can run: aarch64 under qemu, PE under wine.
A64=""; WINE=0
if command -v qemu-aarch64 > /dev/null 2>&1; then
    if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then
        chmod +x "$D/cc_a64"; A64="$D/cc_a64"
    else bad "aarch64: src/main_aarch64.cyr did not build"; fi
else echo "  SKIP: aarch64 leg (qemu-aarch64 not installed)"; skips=$((skips + 1)); fi
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: PE leg (wine not installed)"; skips=$((skips + 1)); fi
# cx: the cx compiler and its VM, built from this tree.
CXC=""; CXVM=""
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] \
    && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
    chmod +x "$D/cc_cx" "$D/cxvm"; CXC="$D/cc_cx"; CXVM="$D/cxvm"
else bad "cx: src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
TC=tests/tcyr/crossos/derive_decoders_agree.tcyr
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }
TFLOOR=831
# R3: the 6.7.21 fe review's staged repro, VERBATIM (6.7.21's a20 + a21 — a staged find, never filed): one number — units 1 when the nested pairs decode of
# {"inn":{"x":2,"x":3},"n":5} returned 0 (else tens its inn.x, hundreds its n), thousands the scanner's inn.x of the
# same text, ten-thousands 1 + the top-level pairs decode's n of {"n":1,"n":2} (nothing when it returned 0), hundred-
# thousands the scanner's n of it. The decided answer prints 1: every decode of a document holding a key twice is 0.
# The slot's tree printed 213001 (the scanner last-wins, the pairs form's T_from_json(0) a zeroed struct); a20 alone 203001.
cat > "$D/R3.cyr" <<'R3EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "lib/math.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
struct In { x; }
#derive(Serialize)
struct Out { inn: In; n; }
#derive(Serialize)
struct P { n; }
fn main(): i64 {
    alloc_init();
    var s = "{\"inn\":{\"x\":2,\"x\":3},\"n\":5}";
    var a = Out_from_json(bayan_json_parse(str_from(s)));
    var b = Out_from_json_str(s);
    var r = 0;
    if (a == 0) { r = r + 1; } else { r = r + 10 * load64(a) + 100 * load64(a + 8); }
    if (b != 0) { r = r + 1000 * load64(b); }
    var c = P_from_json(bayan_json_parse(str_from("{\"n\":1,\"n\":2}")));
    var d = P_from_json_str("{\"n\":1,\"n\":2}");
    if (c != 0) { r = r + 10000 * (1 + load64(c)); }
    if (d != 0) { r = r + 100000 * load64(d); }
    fmt_int(r); println("");
    return 0;
}
syscall(60, main());
R3EOF

# D: a `Vec<Self>` document nested argv(1) deep, through the scanner; prints 1 when it decoded (the staged repro).
cat > "$D/D.cyr" <<'DEOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "lib/math.cyr"
include "lib/args.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
struct Node { n; kids: Vec<Node>; }
fn main(): i64 {
    alloc_init();
    args_init();
    var d = atoi(argv(1));
    var buf = alloc(d * 11 + 64);
    var p = 0;
    var i = 0;
    while (i < d) { memcpy(buf + p, "{\"kids\":[", 9); p = p + 9; i = i + 1; }
    i = 0;
    while (i < d) { memcpy(buf + p, "]}", 2); p = p + 2; i = i + 1; }
    store8(buf + p, 0);
    var r = Node_from_json_str(buf);
    fmt_int(r != 0); println("");
    return 0;
}
syscall(60, main());
DEOF

# X: the user's `<name>_to_json_a` of arity 3 (X1, a struct's: the nested writer calls it) and of arity 1 (X2 a
# struct's, X3 an enum's).
XH='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/io.cyr"
include "lib/result.cyr"
include "lib/bayan.cyr"'
printf '%s\n%s\n' "$XH" '#derive(Serialize)
struct P { n; }
#derive(Serialize)
struct Q { p: P; m; }
fn P_to_json_a(a, x, sb): i64 { str_builder_add_cstr(sb, "\"U\""); return 0; }
fn main(): i64 {
    alloc_init();
    var q: Q;
    q.p.n = 1; q.m = 5;
    var sb = str_builder_new();
    var rc = Q_to_json_a(default_alloc(), &q, sb);
    str_println(str_builder_build(sb));
    return rc;
}
syscall(60, main());' > "$D/X1.cyr"
printf '%s\n%s\n' "$XH" '#derive(Serialize)
struct P { n; }
#derive(Serialize)
struct Q { p: P; m; }
fn P_to_json_a(x): i64 { return x + 1; }
fn main(): i64 { alloc_init(); fmt_int(P_to_json_a(4)); println(""); return 0; }
syscall(60, main());' > "$D/X2.cyr"
printf '%s\n%s\n' "$XH" '#derive(Serialize)
enum E { A; B; }
fn E_to_json_a(v): i64 { return v; }
fn main(): i64 { return E_to_json_a(0); }
syscall(60, main());' > "$D/X3.cyr"

# build <leg> <src> <out>: 0 when it built (an `error` line or an empty output is no build).
build() {
    case "$1" in
        x86)   "$CC" < "$2" > "$3" 2> "$3.err" || return 1 ;;
        x86:*) env "${1#x86:}" "$CC" < "$2" > "$3" 2> "$3.err" || return 1 ;;
        a64)   "$A64" < "$2" > "$3" 2> "$3.err" || return 1 ;;
        pe)    CYRIUS_TARGET_WIN=1 "$CC" < "$2" > "$3" 2> "$3.err" || return 1 ;;
        cx)    "$CXC" < "$2" > "$3" 2> "$3.err" || return 1 ;;
    esac
    [ -s "$3" ] || return 1
    grep -q '^error' "$3.err" && return 1
    chmod +x "$3"
    return 0
}
# run <leg> <binary> <args>: OUT (CR stripped) and RC.
run() {
    l=$1; b=$2; shift 2
    RC=0
    case "$l" in
        x86|x86:*) OUT=$(timeout 60 "$b" "$@" 2>&1) || RC=$? ;;
        a64)       OUT=$(timeout 120 qemu-aarch64 "$b" "$@" 2>&1) || RC=$? ;;
        pe)        cp "$b" "$b.exe"
                   OUT=$(cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                       WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$b.exe" "$@" \
                       2> /dev/null) || RC=$? ;;
        cx)        OUT=$(timeout 600 "$CXVM" < "$b" 2>&1) || RC=$? ;;
    esac
    OUT=$(printf '%s' "$OUT" | tr -d '\r')
}

LEGS="x86 x86:CYRIUS_RELEASE=1 x86:CYRIUS_DCE=1"
[ -n "$A64" ] && LEGS="$LEGS a64"
[ "$WINE" = 1 ] && LEGS="$LEGS pe"

# T: the tcyr's total on a leg ("N passed, 0 failed (N total)"), every leg's equal to the first (x86) run's.
TWANT=""
t_leg() {
    tb="$D/t.$(echo "$1" | tr ':=' '__')"
    if ! build "$1" "$TC" "$tb"; then bad "T $1: $TC did not build: $(grep '^error' "$tb.err" | head -1)"; return 0; fi
    run "$1" "$tb"
    last=$(printf '%s\n' "$OUT" | tail -1)
    tot=$(printf '%s\n' "$last" | sed -n 's/^\([0-9][0-9]*\) passed, 0 failed ([0-9]* total)$/\1/p')
    if [ "$RC" != 0 ] || [ -z "$tot" ]; then
        bad "T $1: exit $RC, '$last'"; printf '%s\n' "$OUT" | grep FAIL | head -5; return 0
    fi
    [ -n "$TWANT" ] || TWANT=$tot
    if [ "$tot" -lt "$TFLOOR" ]; then bad "T $1: $tot rows, the floor is $TFLOOR"
    elif [ "$tot" != "$TWANT" ]; then bad "T $1: $tot rows, the x86 run's $TWANT"
    else ok; fi
}
# W (6.7.21's a8): tests/tcyr/crossos/derive_writer_refused.tcyr — `Name_to_json_a` returns -1 for every refused
# allocation and never exits, its bytes the plain writer's — on a leg; every leg's total the first run's (floor 96).
TW=tests/tcyr/crossos/derive_writer_refused.tcyr
WFLOOR=96
WWANT=""
# V (6.7.23): an inline enum's decode and writer, each allocation refused alone, on a leg; S (6.8.9) a strict type's decode.
v_leg() { vs_leg "$1" V tests/tcyr/crossos/derive_tagged_variants.tcyr 95; }
s_leg() { vs_leg "$1" S tests/tcyr/crossos/derive_strict.tcyr 159; }
vs_leg() {
    vb="$D/$2.$(echo "$1" | tr ':=' '__')"
    if ! build "$1" "$3" "$vb"; then bad "$2 $1: $3 did not build: $(grep '^error' "$vb.err" | head -1)"; return 0; fi
    run "$1" "$vb"
    last=$(printf '%s\n' "$OUT" | tail -1)
    tot=$(printf '%s\n' "$last" | sed -n 's/^\([0-9][0-9]*\) passed, 0 failed ([0-9]* total)$/\1/p')
    if [ "$RC" != 0 ] || [ -z "$tot" ]; then bad "$2 $1: exit $RC, '$last'"; printf '%s\n' "$OUT" | grep FAIL | head -5
    elif [ "$tot" -lt "$4" ]; then bad "$2 $1: $tot rows, the floor is $4"
    else ok; fi
}
w_leg() {
    wb="$D/w.$(echo "$1" | tr ':=' '__')"
    if ! build "$1" "$TW" "$wb"; then bad "W $1: $TW did not build: $(grep '^error' "$wb.err" | head -1)"; return 0; fi
    run "$1" "$wb"
    last=$(printf '%s\n' "$OUT" | tail -1)
    tot=$(printf '%s\n' "$last" | sed -n 's/^\([0-9][0-9]*\) passed, 0 failed ([0-9]* total)$/\1/p')
    if [ "$RC" != 0 ] || [ -z "$tot" ]; then
        bad "W $1: exit $RC, '$last'"; printf '%s\n' "$OUT" | grep FAIL | head -5; return 0
    fi
    [ -n "$WWANT" ] || WWANT=$tot
    if [ "$tot" -lt "$WFLOOR" ]; then bad "W $1: $tot rows, the floor is $WFLOOR"
    elif [ "$tot" != "$WWANT" ]; then bad "W $1: $tot rows, the first run's $WWANT"
    else ok; fi
}

# D on a leg, on an 8 MB stack: 64 deep (128 levels) decodes (prints 1); 65 deep and the repro's 44,000 deep are
# refused (0), exit 0; on the x86 legs 4,000,000 deep is refused within 3 s, on aarch64 (qemu) within 20 s — there the
# 44,000 row alone cannot catch a dropped entry check (qemu's guest stack outlasts it: the walk's cap still answers 0),
# the 4,000,000 row faults. cx: D.cyr with the depth compiled in.
d_leg() {
    bd="$D/d.$(echo "$1" | tr ':=' '__')"
    if [ "$1" != cx ]; then
        if ! build "$1" "$D/D.cyr" "$bd"; then
            bad "D $1: the depth probe did not build: $(grep '^error' "$bd.err" | head -1)"; return 0
        fi
    fi
    for dd in 64 65 44000 4000000; do
        case "$1:$dd" in x86*:*|a64:*|*:64|*:65|*:44000) ;; *) continue ;; esac
        if [ "$1" = cx ]; then
            sed "s/var d = atoi(argv(1));/var d = $dd;/" "$D/D.cyr" > "$D/Dcx.cyr"
            if ! build cx "$D/Dcx.cyr" "$bd.$dd"; then
                bad "D cx $dd: the depth probe did not build: $(grep '^error' "$bd.$dd.err" | head -1)"; continue
            fi
            DR=$( (run cx "$bd.$dd"; printf '%s\n%s\n' "$RC" "$OUT") )
        elif [ "$1:$dd" = a64:4000000 ]; then
            DR=$( (ulimit -s 8192 2> /dev/null; RC=0; OUT=$(timeout 20 qemu-aarch64 "$bd" "$dd" 2>&1) || RC=$?
                printf '%s\n%s\n' "$RC" "$OUT") )
        elif [ "$dd" = 4000000 ]; then
            DR=$( (ulimit -s 8192 2> /dev/null; RC=0; OUT=$(timeout 3 "$bd" "$dd" 2>&1) || RC=$?
                printf '%s\n%s\n' "$RC" "$OUT") )
        else
            DR=$( (ulimit -s 8192 2> /dev/null; run "$1" "$bd" "$dd"; printf '%s\n%s\n' "$RC" "$OUT") )
        fi
        RC=$(printf '%s\n' "$DR" | head -1); got=$(printf '%s\n' "$DR" | sed -n '2,$p' | tail -1)
        want=0; [ "$dd" = 64 ] && want=1
        if [ "$RC" = 0 ] && [ "$got" = "$want" ]; then ok
        else bad "D $1: $dd deep: exit $RC, '$got' (want exit 0, '$want'; 4,000,000 within 3 s, 20 s under qemu)"; fi
    done
}
# R3 on a leg: the staged repro prints the decided `1`.
r3_leg() {
    b3="$D/r3.$(echo "$1" | tr ':=' '__')"
    if ! build "$1" "$D/R3.cyr" "$b3"; then bad "R3 $1: the staged repro did not build: $(grep '^error' "$b3.err" | head -1)"; return 0; fi
    run "$1" "$b3"
    got=$(printf '%s\n' "$OUT" | tail -1)
    if [ "$RC" = 0 ] && [ "$got" = 1 ]; then ok; else bad "R3 $1: exit $RC, '$got' (want exit 0, '1')"; fi
}

for leg in $LEGS; do
    t_leg "$leg"
    w_leg "$leg"
    v_leg "$leg"
    s_leg "$leg"
    b="$D/r1.$(echo "$leg" | tr ':=' '__')"
    if ! build "$leg" "$D/R1.cyr" "$b"; then
        bad "R1 $leg: the filed repro did not build: $(grep '^error' "$b.err" | head -1)"; continue
    fi
    for c in 1 5; do
        for n in 0 1 2 3 4 5 6; do
            run "$leg" "$b" "$c" "$n"
            case $n in 1|2|3) want='0 returned' ;; *) want='returned, kind = 2, label = x' ;; esac
            got=$(printf '%s\n' "$OUT" | tail -1)
            if [ "$RC" != 0 ]; then bad "R1 $leg case $c N=$n: exit $RC (want 0): $got"
            elif [ "$n" -ge 1 ] && [ "$n" -le 3 ]; then
                if [ "$got" = "$want" ]; then ok; else bad "R1 $leg case $c N=$n: '$got' (want '$want')"; fi
            else
                case $got in 0\ *) bad "R1 $leg case $c N=$n: '$got' (want a struct, '$want')" ;;
                    *"$want") ok ;;
                    *) bad "R1 $leg case $c N=$n: '$got' (want '... $want')" ;;
                esac
            fi
        done
    done
    # R1 cases 2 (Probe_to_json past the builder's inline buffer) and 3 (str_builder_putc on a full builder): the
    # back-compat verbs keep CYRIUS-2026-0004's exit — N = 1 (the one grow refused) exits 1 "str_builder: alloc
    # failed" (the PE leg drops stderr: its exit alone), any other N `0 returned`; their `_a` twins return -1
    # (tests/tcyr/crossos/derive_writer_refused.tcyr (E)). Case 4 (str_join): N = 1 / 2 (its bytes, its header) `0
    # returned` — 6.7.20 faulted at N = 1 (exit 139) — and N = 0 / 3 / 4 / 5 a Str. (6.7.21's wave 2, the writer unit;
    # N = 5 since the derive review: the filed repro's cases run N = 1 .. 5.)
    for c in 2 3 4; do
        for n in 0 1 2 3 4 5; do
            run "$leg" "$b" "$c" "$n"
            got=$(printf '%s\n' "$OUT" | tail -1)
            if [ "$c" != 4 ] && [ "$n" = 1 ]; then
                if [ "$RC" != 1 ]; then bad "R1 $leg case $c N=1: exit $RC (want 1, the back-compat abort): $got"
                elif [ "$leg" != pe ] && [ "$got" != 'str_builder: alloc failed' ]; then
                    bad "R1 $leg case $c N=1: '$got' (want 'str_builder: alloc failed')"
                else ok; fi
            elif [ "$RC" != 0 ]; then bad "R1 $leg case $c N=$n: exit $RC (want 0): $got"
            elif [ "$c" = 4 ] && [ "$n" != 1 ] && [ "$n" != 2 ]; then
                case $got in 0\ *|'') bad "R1 $leg case 4 N=$n: '$got' (want a Str's address)" ;; *' returned') ok ;;
                    *) bad "R1 $leg case 4 N=$n: '$got' (want '<address> returned')" ;; esac
            elif [ "$got" = '0 returned' ]; then ok
            else bad "R1 $leg case $c N=$n: '$got' (want '0 returned')"; fi
        done
    done
    r3_leg "$leg"
    d_leg "$leg"
    case $leg in
        x86|x86:*)
            b2="$D/r2.$(echo "$leg" | tr ':=' '__')"
            if ! build "$leg" "$D/R2.cyr" "$b2"; then
                bad "R2 $leg: the real-heap repro did not build: $(grep '^error' "$b2.err" | head -1)"; continue
            fi
            RC=0; OUT=$( (ulimit -v 1048576; timeout 120 "$b2") 2>&1) || RC=$?
            if [ "$RC" = 0 ] && [ "$(printf '%s\n' "$OUT" | tail -1)" = '0 returned' ]; then ok
            else bad "R2 $leg: exit $RC, '$(printf '%s\n' "$OUT" | tail -1)' (want exit 0, '0 returned')"; fi ;;
    esac
done

# X (x86): arity 3 replaces the derive's writer with a warning; any other arity is a compile error.
XRC=0; "$CC" < "$D/X1.cyr" > "$D/x1" 2> "$D/x1.err" || XRC=$?
if [ "$XRC" != 0 ] || grep -q '^error' "$D/x1.err"; then bad "X1: the arity-3 P_to_json_a did not build: $(grep '^error' "$D/x1.err" | head -1)"
elif ! grep -q "^warning:<source>:[0-9]*:1: duplicate fn 'P_to_json_a' (last definition wins" "$D/x1.err"; then
    bad "X1: no duplicate-fn warning for the arity-3 P_to_json_a: $(head -2 "$D/x1.err" | tr '\n' '|')"
else
    chmod +x "$D/x1"; run x86 "$D/x1"
    if [ "$RC" = 0 ] && [ "$OUT" = '{"p":"U","m":5}' ]; then ok
    else bad "X1: exit $RC, '$OUT' (want exit 0, '{\"p\":\"U\",\"m\":5}': Q's nested writer calls the user's)"; fi
fi
for x in 2 3; do
    case $x in 2) xn=P_to_json_a ;; 3) xn=E_to_json_a ;; esac
    XRC=0; "$CC" < "$D/X$x.cyr" > "$D/x$x" 2> "$D/x$x.err" || XRC=$?
    if [ "$XRC" != 1 ]; then bad "X$x: rc $XRC for the arity-1 $xn (want 1, a refused build)"
    elif grep -q "^error:<source>:[0-9]*:1: duplicate fn '$xn' disagrees about arity: this one takes 1, the one in <source> takes 3" "$D/x$x.err"; then ok
    else bad "X$x: '$(grep '^error' "$D/x$x.err" | head -1)' (want \"duplicate fn '$xn' disagrees about arity\")"; fi
done

[ -n "$CXC" ] && t_leg cx
[ -n "$CXC" ] && w_leg cx
[ -n "$CXC" ] && v_leg cx
[ -n "$CXC" ] && s_leg cx
[ -n "$CXC" ] && r3_leg cx
[ -n "$CXC" ] && d_leg cx

echo "$G: $oks passed, $fails failed, $skips skipped"
[ "$fails" = 0 ] || exit 1
if [ "$oks" -lt 64 ]; then echo "FAIL: $G: $oks rows ran, the floor is 64 (4 x86 legs x 16)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a refused key, Str / cstring copy, nested parse or struct allocation in a #derive reader" \
    "returns 0, and Name_to_json_a returns -1 for a refused grow: the filed repro (R1), the tcyrs (T, W) and the" \
    "staged repro (R3) on x86 / RELEASE / DCE / aarch64 / PE (T, W, R3 on cx too), the real heap (R2), and a" \
    "Vec<Self> document nested past bayan's 128 levels refused by the scanner, 44,000 deep without a fault (D, cx too)"
exit 0
