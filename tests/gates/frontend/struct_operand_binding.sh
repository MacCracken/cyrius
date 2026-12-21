#!/bin/sh
# Gate: which operator a struct operand over 8 bytes belongs to — 6.8.0 (AGENT DEFAULT a17, the coordinator's,
# 2026-12-20; a false refusal older than 6.8.0, met by 6.8.0's typing lane beside a11).
#
# 6.7.17's D111 refuses a struct value or call over 8 bytes as the LEFT operand of an operator that does not dispatch
# (`q == r`, `q % 2`) and keeps an operand after an integer one, or under a unary `-` / `~` / `!`, as word arithmetic
# (`if (x + q)`, `y = 1 + q;`). Its judge (`_sop_ctx`, src/frontend/parse/deref_store.cyr) reads the token after the value:
#
#   W  (a17) it counted only `+ - * /` as dispatching, where the parse dispatches `+% -% *%` too (the guide: an alias for
#      the bare operator), so `var r: H = h +% h;` was refused "a struct value cannot be used as an integer - 'h' is the
#      struct 'H'" where `h + h` calls H_add; `if (h +% h)` was refused in those words, not a11's naming H_add. Now the
#      dispatch set is the parse's own (`_is_op_dispatch_tok`). W0-W4 run (each refused before); W5 a top-level 16-byte
#      result is refused as `gp + gp` is; WA tests/tcyr/crossos/struct_wrapping_operator_dispatch.tcyr; WK1-WK4 the a11
#      / 6.7.23 refusals in their words, naming the operator's fn (RED before: the 'h' words); WK5 a saturating `+|`
#      does not dispatch (a regression row, green before).
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-20; each mutant a scratch copy of the tree with the one change, its 2-stage cycc, this gate
# run from the copy with CYCC=, every leg the mutant's; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (b6e3637f0, this gate laid over it) -> RED 44: W0-W5, WA, WK1-WK4 on every leg
#   M-OB1 `_sop_ctx` with `+ - * /` alone dispatching   -> RED 44: W0-W5, WA, WK1-WK4 on every leg (the 'h' words)
# mutant: M-OB1 src/frontend/parse/deref_store.cyr _sop_ctx "if (_is_op_dispatch_tok(n) == 1) { return 0; }" => "if (n >= 6) { if (n <= 9) { return 0; } }" -> "W0 "
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=struct_operand_binding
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

echo "=== W (a17): +% -% *% on a struct over 8 bytes call its operator fn, as + - * do ==="
WH='include "lib/syscalls.cyr"
struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
fn H_sub(x: H, y: H): H { var r: H; r.a = x.a - y.a + 42; r.b = 0; r.c = 0; return r; }
fn H_mul(x: H, y: H): H { var r: H; r.a = x.a * 2; r.b = 0; r.c = 0; return r; }
'
wsrc() { printf '%s%s\nsyscall(60, main());\n' "$WH" "$2" > "$T/$1.cyr"; }
wsrc W0 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; var r: H = h +% h; return r.a; }'
runs W0 42 "the reported shape: var r: H = h +% h; (refused as an integer use before)"
wsrc W1 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; var r: H = h -% h; return r.a; }'
runs W1 42 "var r: H = h -% h;"
wsrc W2 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; var r: H; r = h *% h; return r.a; }'
runs W2 42 "r = h *% h;"
wsrc W3 'struct P { a: i64; b: i64; }
fn P_add(x: P, y: P): P { var r: P; r.a = x.a + y.a; r.b = 0; return r; }
fn main(): i64 { var p: P; p.a = 21; p.b = 0; var r: P = p +% p; return r.a; }'
runs W3 42 "p +% p, a 16-byte struct"
wsrc W4 'fn gm<T>(v: T, w: T): i64 { var r: T = v +% w; return r.a; }
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; return gm(h, h); }'
runs W4 42 "var r: T = v +% w; at T = H"
printf '%s\n' 'include "lib/syscalls.cyr"' 'struct P { a: i64; b: i64; }' \
  'fn P_add(x: P, y: P): P { var r: P; r.a = x.a + y.a; r.b = 0; return r; }' \
  'var gp = P { 21, 0 };' 'var rp: P = gp +% gp;' 'syscall(60, rp.a);' > "$T/W5.cyr"
refused W5 "5:21: 'P_add' returns a struct by value, and a struct result needs storage in a fn's frame" "a top-level 16-byte gp +% gp: its frame refusal, as gp + gp"
tcyr WA tests/tcyr/crossos/struct_wrapping_operator_dispatch.tcyr
wsrc WK1 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; if (h +% h) { return 1; } return 0; }'
refused WK1 "6:60: $SWU - 'H_add' returns the struct 'H'" "if (h +% h): a11's words naming H_add"
wsrc WK2 'fn f(h: H): i64 { return h *% h; }
fn main(): i64 { return 0; }'
refused WK2 "6:26: a struct value cannot be returned as i64 - 'H_mul' returns the struct 'H'" "return h *% h; from an i64 fn"
wsrc WK3 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; if (h +% h == 1) { return 1; } return 0; }'
refused WK3 "6:60: $SWU - 'H_add' returns the struct 'H'" "h +% h == 1: the result is the comparison's left operand"
wsrc WK4 'fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; return h *% h % 2; }'
refused WK4 "6:63: $SWU - 'H_mul' returns the struct 'H', the left operand of '%'" "h *% h % 2: the product the left operand of %"
printf '%s%s\nsyscall(60, main());\n' "$WH" 'include "lib/overflow.cyr"
fn main(): i64 { var h: H; h.a = 21; h.b = 0; h.c = 0; return h +| h; }' > "$T/WK5.cyr"
refused WK5 "7:63: $SWU - 'h' is the struct 'H'" "h +| h: a saturating operator does not dispatch (a regression row)"

FLOOR=12
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
echo "PASS: $G — $rows rows: +% -% *% on a struct over 8 bytes call its operator fn (a17); its result in a word slot is refused naming that fn ($skips legs skipped)"
