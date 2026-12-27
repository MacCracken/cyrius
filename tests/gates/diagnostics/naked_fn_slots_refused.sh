#!/bin/sh
# naked_fn_slots_refused.sh — 6.8.5: a `#naked` body holds no `var`, names no parameter and takes no hidden stack slot.
#
# A `#naked` fn has no prologue, so its frame register is its caller's. A `var` in its body, or a parameter read, written or
# addressed by its name, was compiled as a frame slot all the same: a place in the CALLER's frame, or where the caller had
# saved a register for its own caller. `fn nk(x): i64 { var k = 7; asm { ret } }` made its caller answer 72, and `var k = x;`
# 2, where 42 is right (aarch64, riscv64, and x86_64 with no register picker), at compile rc 0. So did a slot no name shows:
# a `switch` value, a range loop's variable and end, the struct a call returns, a vector argument (10 for 42).
# The user's D1 of 2026-12-25: refused. issues/archived/2026-12-25-a-var-in-a-naked-fn-is-a-slot-of-its-callers-frame.md
# CHANGELOG [6.8.5]
#
#   R  the report's two programs, with each target's own `ret`: refused, one error, at the `var`. On cx, which has no
#      `#naked`, they exit 42
#   T  the table below, one body a row, on every driver that has `#naked`; cx takes each of them
#   G  a generic's instances (above it, below it, at several types, never called, using T as a struct) and methods: each
#      refusal once, at the template's line
#   L  the `#naked` fns of lib/fdlopen.cyr, lib/dynlib.cyr and lib/sbi.cyr
# What a `#naked` body computes when it is accepted: tests/tcyr/crossos/naked_fn_caller_frame.tcyr.
#
# mutant: names_unread src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "    _nk_body(S); " => "    " -> "R report"
# mutant: slots_given src/common/util.cyr SFLC "if (v > GFLC(S)) { _nk_slot(S); }" => "" -> "T switch"
# mutant: closure_names_missed src/frontend/parse/fn/naked.cyr _nk_name "if (_cl_shadow_find(S, noff) >= 0) { return 0; }" => "" -> "T ok-closure-param"
# mutant: closure_vars_refused src/frontend/parse/fn/naked.cyr _nk_closure "_nk_cl = _nk_cl + 1;" => "" -> "T ok-closure-var"
# mutant: thunk_vars_refused src/frontend/parse/fn/naked.cyr _nk_tok "if (t == 54) {" => "if (t == 5400) {" -> "T ok-thunk"
# mutant: said_twice src/frontend/parse/fn/naked.cyr _nk_due "if (_nk_quiet > 0 || _nk_said == 1) { return 0; }" => "" -> "T var-from-param"
# mutant: said_once_for_all src/frontend/parse/fn/naked.cyr _nk_tok "if (t == 5) { _nk_said = 0; return 0; }" => "" -> "T two-statements"
# mutant: block_is_one src/frontend/parse/expr/closure.cyr _cl_prescan_nested "    _nk_said = 0;   # 6.8.5" => "    # 6.8.5" -> "T if"
# mutant: slot_beside_the_var src/frontend/parse/fn/naked.cyr _nk_slot "if (_nk_told(S, k) == 1) { return 0; }" => "" -> "T var"
# mutant: warning_is_a_report src/frontend/parse/fn/naked.cyr _nk_told "    if (_had_error == 0) { return 0; }\n" => "" -> "T switch-beside-a-warning"
# mutant: closure_block_unread src/frontend/parse/fn/naked.cyr _nk_told "if (p != 35 && p != 54) { return 0; }" => "return 0;" -> "T closure-block"
# mutant: slot_in_a_defer src/frontend/parse/fn/naked.cyr _nk_slot " || _in_defer == 1" => "" -> "T defer"
# mutant: nested_fn_slots src/frontend/parse/state.cyr _fnst_save "    _nk_ti = 0;\n" => "" -> "T ok-naked-instance"
# mutant: instance_written_in src/frontend/parse/fn/inline.cyr _inl_can "if (_cur_fn_naked == 1) { return 0; }" => "" -> "T ok-generic-call"
# mutant: copy_read_again src/frontend/parse/fn/naked.cyr _nk_body "|| _gk_on == 1" => "" -> "G never called"
# mutant: copy_slot_twice src/frontend/parse/fn/naked.cyr _nk_slot "        while (k > 0 && _nk_ends(TOKTYP(S, k - 1)) == 0) { k = k - 1; }\n" => "" -> "G never called"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: naked_fn_slots_refused: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
export WINEPREFIX="$T/wp"
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: naked_fn_slots_refused: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/drivers.inc"
ulimit -c 0 2> /dev/null || true
fail=0
pass=0
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }   # after gate.inc, whose own has another format

# The compilers, built from this tree: every one whose target has `#naked`, and cx.
NK=""
for f in $(drivers target!=cyx); do
    rc=0; drv_emit "$f" "$T" || rc=$?
    if [ "$rc" = 0 ]; then NK="$NK $f"
    elif [ "$rc" = 77 ]; then echo "  SKIP (named): $f: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    else bad "$f does not build: $DRV_WHY"; fi
done
CX=$(drivers target=cyx)
drv_emit "$CX" "$T" || { bad "$CX does not build: $DRV_WHY"; CX=""; }

VAR="var is not allowed in a #naked fn (it has no frame: the slot would be its caller's)"
SLOT="this statement needs a stack slot, and a #naked fn has no frame (the slot would be its caller's)"
par() { printf "a #naked fn cannot use its parameter '%s' by name (it has no frame: the asm reads it where the call put it)" "$1"; }

# comp <driver> <source>: its rc in RC, its error lines (sorted by place) in $T/got
comp() {
    RC=0; "$T/$1.emit" < "$2" > "$T/bin" 2> "$T/err" || RC=$?
    { grep '^error' "$T/err" || true; } | sort -t: -k3,3n -k4,4n > "$T/got"
    return 0
}
# refused <row> <driver>: the last compile stopped, wrote nothing, and said $T/want
refused() {
    if [ "$RC" -ne 0 ] && [ ! -s "$T/bin" ] && cmp -s "$T/got" "$T/want"; then pass=$((pass + 1)); return 0; fi
    bad "$1 [$2]: rc $RC, $(wc -l < "$T/got") error(s) for $(wc -l < "$T/want"): $(diff "$T/got" "$T/want" | sed -n '2,3p' | cut -c1-140 | tr '\n' ' ')"
}
taken() {
    if [ "$RC" -eq 0 ] && [ -s "$T/bin" ] && [ ! -s "$T/got" ]; then pass=$((pass + 1)); return 0; fi
    bad "$1 [$2]: rc $RC, want it to compile: $(head -1 "$T/got" | cut -c1-170)"
}

# ── R ──
for f in $NK; do
    case $(drv "$f" target) in
        *-aarch64) ret='0xC0; 0x03; 0x5F; 0xD6;' ;;
        *-riscv64) ret='0x67; 0x80; 0x00; 0x00;' ;;
        *) ret='0xC3;' ;;
    esac
    for k in 7 x; do
        printf '#naked\nfn nk(x): i64 { var k = %s; asm { %s } }\nfn caller(a, b, c): i64 { nk(1); return a * 100 + b * 10 + c; }\nsyscall(60, caller(0, 4, 2));\n' "$k" "$ret" > "$T/r.cyr"
        printf 'error:<source>:2:17: %s\n' "$VAR" > "$T/want"
        comp "$f" "$T/r.cyr"
        refused "R report: var k = $k" "$f"
    done
done
if [ -n "$CX" ]; then
    for k in 7 x; do
        printf '#naked\nfn nk(x): i64 { var k = %s; }\nfn caller(a, b, c): i64 { nk(1); return a * 100 + b * 10 + c; }\nsyscall(60, caller(0, 4, 2));\n' "$k" > "$T/r.cyr"
        comp "$CX" "$T/r.cyr"
        taken "R report: var k = $k" "$CX"
        rc=0; drv_run "$CX" "$T" "$T/bin" > /dev/null 2>&1 || rc=$?
        if [ "$rc" = 42 ]; then pass=$((pass + 1)); else bad "R report: var k = $k [$CX]: exit $rc, want 42"; fi
    done
fi

# ── T ──
# <row>|<what is said, in the order of the places>|<parameters>|<body>. A `^` stands before each token a report is at. Said:
# v the var, p:<name> the parameter, s the slot, d / c / r the refusals of `defer`, `secret var` and `return`, - nothing.
cat > "$T/rows" <<'ROWS'
var|v|x|^var k = 7;
var-from-param|v|x|^var k = x;
var-typed|v|x|^var k: i32 = 7;
var-float|v||^var k: f64 = 1.5;
var-struct|v||^var p: P3 = P3 { 1, 2, 3 };
var-of-a-call|v||^var p: P3 = mk3(1);
var-bytes|v||^var b[16];
var-array|v||^var b: i64[4];
var-vector|v||^var w: f64v2;
var-u128|v||^var u: u128 = 1;
var-large|v||^var b[200000];
var-stack|v||stack ^var b[16];
var-two|v||^var a, b = two();
var-in-a-for|v||for (^var i = 0; i < 3; i = i + 1) { g = i; }
var-in-a-block|v||{ ^var t = 1; g = t; }
var-in-an-if|v||if (g == 1) { g = 2; ^var t = 1; }
var-in-unsafe|v||@unsafe { ^var t = 1; }
var-named-as-param|v|x|{ ^var x = 1; g = x; }
two-statements|v p:x v|x|^var k = 1; g = ^x; ^var m = 2;
read|p:x|x|g = ^x;
read-twice|p:x|x|g = ^x + x;
write|p:x|x|^x = 1;
write-op|p:x|x|^x += 1;
address|p:x|x|g = &^x;
address-struct|p:q|q: P3|g = &^q;
field|p:q|q: P3|g = ^q.a;
field-write|p:q|q: P3|^q.a = 1;
field-pointer|p:q|q: *P3|g = ^q.a;
method|p:q|q: P3|g = ^q.sum();
deref|p:z|z: *i64|*^z = 1;
index|p:z|z: *i64|^z[1] = 1;
float|p:h|h: f64|gf = ^h;
vector|p:w|w: f64v2|g = load64(&^w);
argument|p:x|x|g = one(^x);
argument-named|p:y|y|g = w2(1, y: ^y);
argument-generic|p:x|x|g = id(^x);
if|p:x p:x|x|if (^x == 1) { g = ^x; }
while|p:x|x|while (^x > 0) { g = 1; }
range-end|p:x|x|for i in 0..^x { g = 1; }
syscall|p:x|x|syscall(1, ^x, 0, 0);
last|p:c|a, b, c|g = ^c;
closure|p:x|x|g = ap(|a| a + ^x, 2);
closure-block|p:x|x|g = ap(|a| { var t = a; return t + ^x; }, 2);
thunk|p:x|x|g = ap(|| ^x, 2);
switch|s||^switch (g) { case 1: g = 2; }
switch-in-an-if|s||if (g == 1) { ^switch (g) { case 1: g = 2; } }
switch-var|s v||^switch (g) { case 1: ^var t = 1; }
range|s||^for i in 0..3 { g = i; }
match|s||^match g { RED => { g = 1; } GREEN => { g = 2; } }
switch-beside-a-warning|s||^switch (ga[9]) { case 1: g = 2; }
range-beside-a-warning|s||^for i in 0..ga[9] { g = i; }
call-pair|s||^g = mk2(3).a;
pair-beside-a-warning|s||^g = ga[9] + mk2(3).a;
call-pair-small|s||^g = mk1(3).a;
call-struct|s||^g3 = mk3(1);
try|s||^g = tr()?;
u128|s||^gu = gu + 1;
u128-compared|s||^if (gu == gu) { g = 1; }
call-struct-argument|s||^g = take3(mk3(1));
call-vector-argument|s||^g = lane(vmk(1));
defer|d|x|^defer { g = x; var t = 1; }
secret|c||^secret var b[8];
return|r|x|^return x;
ok-asm|-|x|
ok-global|-|x|g = g + 1; gf = gf * 2.0; ga[1] = g;
ok-branches|-|x|if (g == 1) { g = 2; } while (g > 0) { g = g - 1; } do { g = 3; } while (g < 3); loop { break; }
ok-field|-|a|g = g3.a; g3.a = 4;
ok-label|-|y|g = w2(1, y: 2);
ok-offsetof|-|b|g = offsetof(P3, b);
ok-call-name|-|one|g = one(1);
ok-const|-|x|const K = 3; g = K;
ok-copy|-|x|g3 = h3; gu = hu;
ok-call-struct-small|-|x|g1 = mk1(3);
ok-asm-word|-|nop|asm { nop; }
ok-closure-param|-|x|g = ap(|x| x + 1, 2);
ok-closure-var|-|x|g = ap(|a| { var x = a; return x; }, 2);
ok-closure-defer|-|x|g = ap(|a| { defer { g = 1; } secret var b[8]; return a; }, 2);
ok-thunk|-|x|g = ap(|| { var t = 1; return t; }, 2);
ok-generic-call|-|x|g = id<i32>(4) + id(5);
ok-naked-instance|-|x|g = raw<i8>(4);
ROWS
cat > "$T/pre" <<'EOF'
include "lib/alloc.cyr"
include "lib/result.cyr"
struct P3 { a: i64; b: i64; c: i64; }
struct P2 { a: i64; b: i64; }
struct P1 { a: i64; }
impl P3 { fn sum(self): i64 { return self.a; } }
enum Col { RED; GREEN; }
var g = 5; var gf: f64 = 1.5; var ga: i64[8]; var g3 = P3 { 1, 2, 3 }; var h3 = P3 { 4, 5, 6 };
var g1 = P1 { 1 }; var gu: u128 = 1; var hu: u128 = 2;
fn mk1(a): P1 { var p: P1 = P1 { a }; return p; }
fn tr(): Result { return Ok(1); }
fn two(): (i64, i64) { return (1, 2); }
fn mk3(a): P3 { var p: P3 = P3 { a, 2, 3 }; return p; }
fn mk2(a): P2 { var p: P2 = P2 { a, 2 }; return p; }
fn take3(p: P3): i64 { return p.a; }
fn vmk(a): f64v2 { var v: f64v2; store64(&v, a); return v; }
fn lane(v: f64v2): i64 { return load64(&v); }
fn one(a): i64 { return a; }
fn w2(a, y: i64 = 2): i64 { return a + y; }
fn ap(f, v): i64 { return v; }
fn id<T>(x: T): T { return x; }
EOF
NL=$(($(wc -l < "$T/pre") + 2))
cat > "$T/post" <<'EOF'
#naked
fn raw<T>(x: T): i64 { asm { 0xC3; } }
syscall(60, &nk & 0);
EOF
nrow=0
while IFS='|' read -r row said params body; do
    [ -n "$row" ] || continue
    nrow=$((nrow + 1))
    head="fn nk($params): i64 { "
    { cat "$T/pre"; printf '#naked\n%s%s asm { 0xC3; } }\n' "$head" "$(printf '%s' "$body" | tr -d '^')"; cat "$T/post"; } > "$T/t.cyr"
    : > "$T/want"
    rest=$body; col=$((${#head} + 1))
    for s in $said; do
        case $s in
            v) m=$VAR ;; s) m=$SLOT ;; p:*) m=$(par "${s#p:}") ;;
            d) m="defer is not allowed in a #naked fn (it has no epilogue to run the block)" ;;
            c) m="secret var is not allowed in a #naked fn (it has no epilogue to zeroise it)" ;;
            r) m="return is not allowed in a #naked fn (body must end in asm: iretq/eret)" ;;
            -) continue ;;
        esac
        at=${rest%%^*}; rest=${rest#*^}; col=$((col + ${#at}))
        printf 'error:<source>:%s:%s: %s\n' "$NL" "$col" "$m" >> "$T/want"
    done
    for f in $NK; do
        comp "$f" "$T/t.cyr"
        if [ "$said" = - ]; then taken "T $row" "$f"; else refused "T $row" "$f"; fi
    done
    if [ -n "$CX" ]; then
        if [ "$row" = ok-asm-word ]; then continue; fi   # cx has no mnemonics
        comp "$CX" "$T/t.cyr"
        taken "T $row" "$CX"
    fi
done < "$T/rows"
[ "$nrow" -ge 80 ] || bad "T: $nrow rows were read (floor 80)"

# ── G ──
cat > "$T/g.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
struct Bx { v: i64; w: i64; }
var g = 0;
fn above(x): i64 { return gen<i16>(x); }
#naked
fn gen<T>(x: T): i64 { var k: T = 1; k = x; asm { 0xC3; } }
#naked
fn st<T>(x: T): i64 { g = x.a; asm { 0xC3; } }
#naked
fn sw<T>(x: T): i64 { switch (g) { case 1: g = 2; } asm { 0xC3; } }
impl Bx {
    #naked
    fn m(self): i64 { self.v = 3; asm { 0xC3; } }
    #naked
    fn m2<T>(self, x: T): i64 { g = x; asm { 0xC3; } }
}
fn all(): i64 {
    var p = P3 { 1, 2, 3 };
    var b = Bx { 1, 2 };
    st<P3>(p); gen<i32>(1); gen<i8>(1); gen(2); sw<i8>(1); sw<i32>(1); sw(1);
    return b.m() + b.m2<i8>(1) + b.m2<i32>(1);
}
syscall(60, all());
EOF
{
    printf 'error:<source>:6:24: %s\n' "$VAR"
    printf 'error:<source>:6:42: %s\n' "$(par x)"
    printf 'error:<source>:8:27: %s\n' "$(par x)"
    printf 'error:<source>:10:23: %s\n' "$SLOT"
    printf 'error:<source>:13:23: %s\n' "$(par self)"
    printf 'error:<source>:15:37: %s\n' "$(par x)"
} > "$T/g.want"
# Nothing calls these: `dead` is read at i64; `deadst` uses T as a struct, so what is checked is a copy of it.
cat > "$T/n.cyr" <<'EOF'
var g = 0;
#naked
fn dead<T>(x: T): i64 { var k = 1; g = x; switch (g) { case 1: g = 2; } asm { 0xC3; } }
#naked
fn deadst<T>(x: T): i64 { var q = x.a; switch (g) { case 1: g = 2; } x.a = 3; asm { 0xC3; } }
syscall(60, 0);
EOF
{
    printf 'error:<source>:3:25: %s\n' "$VAR"
    printf 'error:<source>:3:40: %s\n' "$(par x)"
    printf 'error:<source>:3:43: %s\n' "$SLOT"
    printf 'error:<source>:5:27: %s\n' "$VAR"
    printf 'error:<source>:5:40: %s\n' "$SLOT"
    printf 'error:<source>:5:70: %s\n' "$(par x)"
} > "$T/n.want"
for f in $NK; do
    comp "$f" "$T/g.cyr"; cp "$T/g.want" "$T/want"; refused "G instances and methods" "$f"
    comp "$f" "$T/n.cyr"; cp "$T/n.want" "$T/want"; refused "G never called" "$f"
done

# ── L ──
for f in $NK $CX; do
    printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/fdlopen.cyr"\nvar b[256];\nsyscall(60, dl_setjmp(&b));\n' > "$T/l.cyr"
    comp "$f" "$T/l.cyr"; taken "L lib/fdlopen.cyr" "$f"
done
printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/dynlib.cyr"\nsyscall(60, &_dynlib_tlsdesc & 0);\n' > "$T/l.cyr"
comp main "$T/l.cyr"; taken "L lib/dynlib.cyr" main
RV=$(drivers backend=riscv64)
printf 'include "lib/sbi.cyr"\nsyscall(93, &_sbi_ecall & 0);\n' > "$T/l.cyr"
comp "$RV" "$T/l.cyr"; taken "L lib/sbi.cyr" "$RV"

if [ "$fail" -ne 0 ]; then echo "FAIL: naked_fn_slots_refused: $fail failed, $pass passed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: naked_fn_slots_refused — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: naked_fn_slots_refused: $pass rows — in a #naked body a var, a parameter's name and a hidden stack slot are refused at their place, once for a generic; asm, globals, calls and closures of its own are taken, on [$(echo $NK $CX)]$DRV_NOTYET_SAID"
