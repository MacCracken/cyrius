#!/bin/sh
# Gate: which operator a struct operand over 8 bytes belongs to — 6.8.0 (AGENT DEFAULTS a17 and a18, the coordinator's,
# 2026-12-20; two false refusals older than 6.8.0, met by 6.8.0's typing lane beside a11).
#
# 6.7.17's D111 refuses a struct value or call over 8 bytes as the LEFT operand of an operator that does not dispatch
# (`q == r`, `q % 2`) and keeps an operand after an integer one, or under a unary `-` / `~` / `!`, as word arithmetic
# (`if (x + q)`, `y = 1 + q;`). Its judge (`_sop_ctx`, src/frontend/parse/deref_store.cyr) read the token after the value:
#
#   W  (a17) it counted only `+ - * /` as dispatching, where the parse dispatches `+% -% *%` too (the guide: an alias for
#      the bare operator), so `var r: H = h +% h;` was refused "a struct value cannot be used as an integer - 'h' is the
#      struct 'H'" where `h + h` calls H_add; `if (h +% h)` was refused in those words, not a11's naming H_add. Now the
#      dispatch set is the parse's own (`_is_op_dispatch_tok`). W0-W4 run (each refused before); W5 a top-level 16-byte
#      result is refused as `gp + gp` is; WA tests/tcyr/crossos/struct_wrapping_operator_dispatch.tcyr; WK1-WK4 the a11
#      / 6.7.23 refusals in their words, naming the operator's fn (RED before: the 'h' words); WK5 a saturating `+|`
#      does not dispatch (a regression row, green before).
#   P  (a18) it read that token with no precedence, so `if (1 + q == 22)` refused q as the comparison's left operand
#      where q is the right operand of the tighter `+`: and `x * q == 21`, `x + q & 3`, `-q == 1`, `!q == 0`, and an
#      operator's result after an integer one (`x + h * h == 43`, `_sop_lchk`). Now the value an operator before it
#      binds at least as tightly is that operator's (`_sop_prec`). P1-P5 the reported shapes, P6-P10 (each refused
#      before); PA tests/tcyr/crossos/struct_word_arithmetic_precedence.tcyr; PK1-PK10 what stays refused, the value the
#      left operand (regression rows, green before; PK9 `x && q == 21` and PK10 `x || q && 1` pin the comparison, `&&`
#      and `||` tiers: a looser operator before the value, a tighter one after it). PK6 `x * *q % 2` (q an inline Q) is refused at its `*` since 6.8.0's
#      a22 (an inline struct value is no pointer): re-pinned to that message (it said 'q' is the struct 'Q').
#
#   O  (6.8.5) the right operand of an operator fn is its value: `q - rd(q)` passed the ADDRESS of q, the last name the
#      operand reads, in place of the call's result, in silence (`_op_rhs`). OA tests/tcyr/crossos/
#      struct_operator_operand_inner_name.tcyr (21 of its 29 assertions red before).
#
# Every row runs on x86_64, aarch64 (qemu-aarch64), cx (cxvm) and PE (wine, a private prefix); a missing tool is a SKIP
# that names it. A refusal is one error line naming the value, no warning, no binary.
#
# MUTATION LEDGER (2026-12-20; each mutant a scratch copy of the tree with the one change, its 2-stage cycc, this gate
# run from the copy with CYCC=, every leg the mutant's; replayed by programs/dev/mutate.cyr from the lines below):
#   the tree before (b6e3637f0, this gate laid over it) -> RED 88: W0-W5, WA, WK1-WK4, P1-P10, PA on every leg
#   the a17 commit (d1a294edc, this gate laid over it) -> RED 44: P1-P10, PA on every leg
#   M-OB1 `_sop_ctx` with `+ - * /` alone dispatching   -> RED 44: W0-W5, WA, WK1-WK4 on every leg (the 'h' words)
#   M-OB2 `_sop_rchk` without its precedence test       -> RED 40: P1-P8 P10, PA on every leg
#   M-OB3 `_sop_lchk` without its precedence test       -> RED 12: P9, P4 (`q.me()` is a term `_sop_lchk` judges too),
#                                                         PA on every leg
#   M-OB4 `_sop_prec` without its `~` / `!` arm         -> RED 8: P6, PA on every leg
#   M-OB5 `_sop_prec` without its unary `-` arm         -> RED 8: P5, PA on every leg
#   M-OB6 `_sop_prec` letting a prefix `*` bind by tier -> retired at 6.8.0's a22: every struct value a prefix `*` can
#         take is an inline one, refused at the `*` first (struct_handle_deref.sh I1k), so it is an equivalent mutant
#   M-OB7 `_sop_prec` taking an equal tier as looser   -> RED 12: P7 P8, PA on every leg
#   M-OB8 `_sop_lvl` with `&&` at `||`'s tier           -> PK10 (`x || q && 1` compiled)
#   M-OB9 `_sop_lvl` with comparisons at `&&`'s tier    -> PK9 (`x && q == 21` compiled)
# mutant: M-OB1 src/frontend/parse/deref_store.cyr _sop_ctx "if (_is_op_dispatch_tok(n) == 1) { return 0; }" => "if (n >= 6) { if (n <= 9) { return 0; } }" -> "W0 "
# mutant: M-OB2 src/frontend/parse/deref_store.cyr _sop_rchk "    if (k == 4) { if (_sop_prec(S, ti0, TOKTYP(S, GTI(S))) == 1) { return 0; } }" => "" -> "P1 "
# mutant: M-OB3 src/frontend/parse/deref_store.cyr _sop_lchk "if (_sop_prec(S, beg, typ) == 1) { return 0; }" => "" -> "P9 "
# mutant: M-OB4 src/frontend/parse/deref_store.cyr _sop_prec "    if (p == 37 || p == 171) { return 1; }\n" => "" -> "P6 "
# mutant: M-OB5 src/frontend/parse/deref_store.cyr _sop_prec "            if (p == 7) { return 1; }\n" => "" -> "P5 "
# mutant: M-OB7 src/frontend/parse/deref_store.cyr _sop_prec "    if (lp >= _sop_lvl(n)) { return 1; }" => "    if (lp > _sop_lvl(n)) { return 1; }" -> "P7 "
# mutant: M-OB8 src/frontend/parse/deref_store.cyr _sop_lvl "    if (t == 53) { return 2; }" => "    if (t == 53) { return 1; }" -> "PK10 "
# mutant: M-OB9 src/frontend/parse/deref_store.cyr _sop_lvl "    if (t >= 17) { if (t <= 22) { return 3; } }" => "    if (t >= 17) { if (t <= 22) { return 2; } }" -> "PK9 "
# mutant: inner_name_is_operand src/frontend/parse/fn/call_agg.cyr _op_rhs "    if (bare == 0) { ev = 0 - 1; }\n" => "" -> "OA "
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

echo "=== P (a18): an operand after an integer one, or under a unary operator, is word arithmetic whatever follows ==="
PH='include "lib/syscalls.cyr"
struct Q { a: i64; b: i64; c: i64; }
struct H { a: i64; b: i64; c: i64; }
fn H_add(x: H, y: H): H { var r: H; r.a = x.a + y.a; r.b = 0; r.c = 0; return r; }
fn H_mul(x: H, y: H): H { var r: H; r.a = x.a * 2; r.b = 0; r.c = 0; return r; }
impl Q { fn me(self): Q { return self; } }
'
PB='var q: Q; q.a = 21; q.b = 2; q.c = 3; var x = 1; var h: H; h.a = 21; h.b = 0; h.c = 0; var pq: *Q = &q;'
psrc() { printf '%sfn main(): i64 { %s\n%s\nreturn 0; }\nsyscall(60, main());\n' "$PH" "$PB" "$2" > "$T/$1.cyr"; }
psrc P1 'if (1 + q == 22) { return 42; }'
runs P1 42 "if (1 + q == 22) (refused as the comparison's left operand before)"
psrc P2 'if (x + q < 50) { return 42; }'
runs P2 42 "if (x + q < 50)"
psrc P3 'if (x * q == 21) { return 42; }'
runs P3 42 "if (x * q == 21)"
psrc P4 'if (1 + q.me() == 22) { return 42; }'
runs P4 42 "if (1 + q.me() == 22)"
psrc P5 'q.a = 0 - 1; if (-q == 1) { return 42; }'
runs P5 42 "if (-q == 1)"
psrc P6 'if (!q == 0) { if (~q == 0 - 22) { return 42; } }'
runs P6 42 "!q == 0, ~q == -22"
psrc P7 'return 40 + (x + q & 3);'
runs P7 42 "x + q & 3 is (x + q) & 3"
psrc P8 'return 41 + x * q % 4;'
runs P8 42 "x * q % 4 is (x * q) % 4"
psrc P9 'if (x + h * h == 43) { return 42; }'
runs P9 42 "x + h * h == 43: an operator's result after an integer one"
psrc P10 'if (21 == q && x + *pq || 0) { return 42; }'
runs P10 42 "21 == q && x + *pq || 0"
tcyr PA tests/tcyr/crossos/struct_word_arithmetic_precedence.tcyr
psrc PK1 'if (q == 1) { return 1; }'
refused PK1 "$SWU - 'q' is the struct 'Q'" "q == 1: q the left operand (a regression row)"
psrc PK2 'return x + q % 2;'
refused PK2 "$SWU - 'q' is the struct 'Q'" "x + q % 2: q the left operand of the tighter %"
psrc PK3 'if (x == q % 2) { return 1; }'
refused PK3 "$SWU - 'q' is the struct 'Q'" "x == q % 2"
psrc PK4 'if ((q) == 1) { return 1; }'
refused PK4 "$SWU - 'q' is the struct 'Q'" "(q) == 1"
psrc PK5 'if (q.me() < 1) { return 1; }'
refused PK5 "$SWU - 'Q.me' returns the struct 'Q'" "q.me() < 1"
psrc PK6 'return x * *q % 2;'
refused PK6 "cannot dereference 'q': it is an inline struct value (struct 'Q'), not a pointer" "x * *q % 2: refused at the * (6.8.0's a22)"
psrc PK7 'return x + h * h % 2;'
refused PK7 "$SWU - 'H_mul' returns the struct 'H', the left operand of '%'" "x + h * h % 2: the product the left operand of %"
psrc PK8 'if (q && 1) { return 1; }'
refused PK8 "$SWU - 'q' is the struct 'Q'" "q && 1"
psrc PK9 'if (x && q == 21) { return 1; }'
refused PK9 "$SWU - 'q' is the struct 'Q'" "x && q == 21: q the left operand of the tighter =="
psrc PK10 'if (x || q && 1) { return 1; }'
refused PK10 "$SWU - 'q' is the struct 'Q'" "x || q && 1: q the left operand of the tighter &&"

echo "=== O (6.8.5): the right operand is its value, not the last name it reads ==="
tcyr OA tests/tcyr/crossos/struct_operator_operand_inner_name.tcyr

FLOOR=34
[ "$rows" -ge "$FLOOR" ] || bad "only $rows rows ran (floor $FLOOR)"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails failed ($rows rows, $skips legs skipped)"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $rows rows: +% -% *% on a struct over 8 bytes call its operator fn (a17); a struct operand after an integer one or under a unary operator is word arithmetic whatever follows (a18); the right operand of an operator fn is its value, whatever name it reads last (6.8.5); the value an operator takes as its left operand stays refused"
