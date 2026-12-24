#!/bin/sh
# deprecated_every_read_path.sh — 6.7.20 (6.7.20's D2 / D7, a3; proposals/archived/2026-11-09-deprecated-constants.md,
# issues/archived/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md). `#deprecated("msg")` before a top-level
# `var` or `const` is that global's: every use of its name — a read, a write, `&X`, a const context — warns
# `'NAME' is deprecated: msg` EXACTLY ONCE, at the name's own line and column, on every compiler; no byte of any binary
# changes; `--strict` does not escalate it; and the attribute never reaches the next fn.
#
# ⛔ THE DEFECT (measured on 6.7.19, the filed repro verbatim): the attribute armed the pending pair for the next FN.
# The read of OLD_V warned nothing, and the unrelated `helper` warned "'helper' is deprecated: use NEW_V" at every
# call — in the declaration zone, after the first top-level statement, and through pass 1's tail walk (a call parsed
# above a late declaration's next fn). A `const` the same.
#
# ⭐ THE FIX: a per-global message table (GVDEP / SVDEP, src/common/util.cyr); `_GVAR_VIS` (every global registration)
# takes the pending pair at module scope (`_gdep_take`), the const pre-scan carries the last `#deprecated ( STR )`
# forward to the const as the passes carry it to a var (`_cst_pend`: over a statement, `#assert`, `mod`, a top-level
# block; `pub` in either order, `_cst_lead_pub`); each declaration's end drops the pair (`_dep_decl_end`); the warning
# (`_GDEP_WARN`, parse/fn/call.cyr) rides the `private` check (`_vis_check_var`) at the name nearest the cursor, a
# write names its target (FINDVAR_AT), and the two constant folds that read a name without resolving it
# (`_cf_gconst`, `_CF_ENUM`) warn as they fold.
#
# ROWS — the compilers built FROM THIS TREE: x86 (src/main.cyr), PE through main.cyr (CYRIUS_TARGET_WIN=1), PE through
# main_win.cyr, the aarch64 cross, cx, and the aarch64-native fork under qemu-aarch64 when present. For each:
#   1. each fixture's `#W` / `#Wn` marks are EXACTLY the warned lines, n warnings on a `#Wn` line — a silent path, a
#      double fire and a warning on a name that is not the global (a parameter, a local, a field, a method) are red;
#   2. every warning's column is its name's column in the source line;
#   3. the attribute-free twin (`#assert 1, "msg";` in its place, so the string pool is the same) compiles to a
#      BYTE-IDENTICAL binary and warns nothing;
#   4. the filed repro verbatim: one deprecation warning, `34:12: 'OLD_V' is deprecated: use NEW_V`, none naming
#      `helper` (its `#must_use` half is 6.7.20's D9, warned at the attribute and dropped: attribute_lands_on_its_item.sh);
#   5. the proposal's taar block as an INCLUDED library: each renamed constant warns at the consumer's line;
#   6. a message's control bytes print escaped (D1's `_ew_msg`): one line per use;
#   7. (D7) `--strict` builds the same binary with the same warnings — a deprecated var, const and fn stay usable;
#   7b. (x86) `pub #deprecated("…") const` in a `private` file is public, as `#deprecated("…") pub const` is (it was
#      "private to its file": only the token before `const` was asked); a const with no `pub` stays private;
#   8. a fixture floor and a marked-site floor, so an empty set cannot pass.
#
# MUTATION LEDGER (6.7.20, measured: a scratch copy of the tree with ONE edit, its compilers rebuilt by this gate):
#   a. `_vis_check_var` without `_gdep_check`                         -> 66 red (every fixture, all six compilers)
#   b. the statement's store asks FINDVAR, not FINDVAR_AT              -> 12 red (`X = X + 1` warned once; --strict)
#   m. the for step's store the same                                    -> 6 red (writes: the step's target silent)
#   l. a name nowhere near the cursor named at the cursor, not skipped  -> 12 red (a second warning at a long
#        compound value's `;`, at no name's column)
#   n. `_gdep_near` without the token after the cursor                  -> 6 red (`var q = OLD_PT;`, a whole-struct
#        copy resolved at its `=`, silent)
#   c. `_cf_gconst` without its warning                                 -> 6 red (`C * 2 + V + Q`: Q silent)
#   d. `_CF_ENUM` without its warning                                   -> 6 red (`var b1: i64 = OLD_C;` silent)
#   e. `_GVAR_VIS` without `_gdep_take`                                 -> 54 red (every var row, the filed repro)
#   f. `_cst_record` records no `_cst_pend` message                      -> 61 red (every const row)
#   p. the const takes it only right after its `( STR )` (the 6.7.20     -> 19 red (transparent: over `#assert`, a
#        backward read, before the review)                                  statement, `mod`, a block; `pub` first)
#   q. `_cst_pend` inside a top-level `for ( .. )`'s parens               -> 6 red (the loop's `var` ended it)
#   r. a `*fn( .. )` type taken for a fn definition                       -> 6 red (a block's `*fn` var ended it)
#   s. a top-level block's fn does not end it                             -> 6 red (the const after it warned too)
#   i / j. pass 1's / pass 2's zone `var` keeps its pending pair        -> 60 red each (the fn after it marked)
#   g. the tail walk's `var` / `const` arm without `_dep_decl_end`      -> 12 red (early()'s forward calls warn)
#   h / k. a late `var` / `const` statement keeps the pass-2 pair       -> 12 red each (the fn after it warns)
#   o. `_gdep_name_at` takes a field / method / struct literal label     -> 12 red (fieldnear: `OLD = q.OLD;` warned
#        named like the global (no skip)                                     at the field too; the label row)
#   o2. the struct literal label's skip alone dropped                    -> 6 red (the label row)
#   o3. a range's `..OLD_N` skipped as a field                            -> 6 red (aggr's `for j in 0..OLD_N` silent)
# The compound load's target (`_asg_compound_load`) needs no named token: it is resolved with its name just behind
# the cursor, and the store names the target.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: deprecated_every_read_path: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL deprecated_every_read_path: no compiler at $CC"; exit 1; }
cd "$R" || exit 1
ROOT=$R
. "$ROOT/tests/gates/drivers.inc"

# ── the compilers, from this tree ──────────────────────────────────────────────────────────────
"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL deprecated_every_read_path: could not build src/main.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
CC="$T/x86"   # it builds the rest
printf '#!/bin/sh\nCYRIUS_TARGET_WIN=1 exec "%s" "$@"\n' "$T/x86" > "$T/pe_main"; chmod +x "$T/pe_main"
COMPILERS="x86 pe_main"
for f in $(drivers here!=none driver!=main); do   # tests/gates/drivers.inc
    crc=0; drv_cc "$f" "$T" || crc=$?
    case $crc in
        0) COMPILERS="$COMPILERS $f" ;;
        77) echo "  SKIP (named): $f — $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)) ;;
        *) echo "FAIL deprecated_every_read_path: $DRV_WHY"; exit 1 ;;
    esac
done

fail=0
pass=0
_ok()  { pass=$((pass + 1)); }
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# want FIXTURE — one line number per expected warning (a `#Wn` line n times), sorted.
want() { awk '{ if (match($0, /#W[0-9]*$/)) { m = substr($0, RSTART + 2); n = (m == "") ? 1 : m + 0; for (i = 0; i < n; i++) print NR } }' "$1" | sort -n; }
# got ERR — the line of each deprecation warning, sorted.
got() { sed -n "s/^warning:<source>:\([0-9]*\):[0-9]*: '[^']*' is deprecated.*/\1/p" "$1" | sort -n; }
# cols FIXTURE ERR — each warning whose column is not its name's column in the source line.
cat > "$T/cols.awk" <<'EOF'
NR == FNR { src[FNR] = $0; next }
/^warning:<source>:[0-9]+:[0-9]+: '[^']*' is deprecated/ {
    split($0, a, ":"); l = a[3] + 0; c = a[4] + 0
    q = index($0, "'"); rest = substr($0, q + 1); nm = substr(rest, 1, index(rest, "'") - 1)
    if (substr(src[l], c, length(nm)) != nm) print l ":" c " " nm
}
EOF
cols() { awk -f "$T/cols.awk" "$1" "$2"; }
# twin FIXTURE OUT — the attribute swapped for an `#assert` carrying the same literal (the string pool is emitted
# whole, so the text is in .rodata either way).
twin() { sed 's/#deprecated(\(.*\))$/#assert 1, \1;/' "$1" > "$2"; }

# ── the fixtures. `#W` marks a line that carries exactly one warning, `#Wn` n of them. ─────────
mkdir -p "$T/fx"
cat > "$T/fx/reads.cyr" <<'EOF'
# Zone globals: reads in fn bodies and at top level; `pub` before and after the attribute; an f64 and a string const.
#deprecated("use NEW_V")
var OLD_V = 7;
#deprecated("use NEW_C")
const OLD_C = 5;
pub #deprecated("pub first")
const OLD_P = 3;
#deprecated("pub after")
pub const OLD_Q = 2;
#deprecated("f64")
const OLD_F = 1.5;
#deprecated("str")
const OLD_S = "abc";
var NEW_V = 7;
struct Pt { x; y; }
fn plain(): i64 { return OLD_V; }   #W
fn addr(): i64 { var p = &OLD_V; return load64(p); }   #W
fn cmpr(): i64 {
    if (OLD_V == 7) {   #W
        return OLD_C;   #W
    }
    return 0;
}
fn two(): i64 { return OLD_V + OLD_V; }   #W2
fn pubs(): i64 { return OLD_P + OLD_Q; }   #W2
fn folds(): i64 { return OLD_C * 2 + NEW_V + OLD_Q; }   #W2
fn flt(): i64 { var d: f64 = OLD_F; return load64(&d) & 1; }   #W
fn strc(): i64 { return load8(OLD_S); }   #W
fn sw(x): i64 {
    switch (x) {
        case OLD_C: return 1;   #W
        default: return 2;
    }
    return 0;
}
fn main(): i64 {
    var s = plain() + addr() + cmpr() + two() + pubs() + folds() + flt() + strc() + sw(5);
    var q = Pt { x: 1, y: 2 };
    return s + q.x;
}
var rc = main() + OLD_V;   #W
syscall(60, rc & 0);
EOF
cat > "$T/fx/constctx.cyr" <<'EOF'
# Const contexts: an array size, an enum value, another const, #assert, a default, a local const — above and below.
var arr_above[OLD_K];   #W
enum E1 { EA = OLD_K; }   #W
const K0 = OLD_K - 1;   #W
#deprecated("k")
const OLD_K = 4;
const K2 = OLD_K + 1;   #W
#assert OLD_K == 4;   #W
var arr_below[OLD_K * 2];   #W
enum E2 { EB = OLD_K + 2; }   #W
fn lc(): i64 { const L = OLD_K * 2; return L; }   #W
fn dflt(a, b = OLD_K): i64 { return a + b; }   #W
fn useit(): i64 { return dflt(1) + dflt(2) + EA + EB + K0 + K2; }
var t = useit() + lc();
syscall(60, t & 0);
EOF
cat > "$T/fx/writes.cyr" <<'EOF'
# Writes (a3): `=`, `op=`, `X = X + 1`, `X += X`, a long value, a value on the next line, `&X` — in a fn and at top
# level.
#deprecated("use NEW_V")
var OLD_V = 7;
var NEW_V = 1;
fn w1(): i64 { OLD_V = 3; return 0; }   #W
fn w2(): i64 { OLD_V += 1; return 0; }   #W
fn w3(): i64 { OLD_V = OLD_V + 1; return 0; }   #W2
fn w4(): i64 { OLD_V += OLD_V; return 0; }   #W2
fn w5(): i64 { OLD_V = NEW_V * 2 + NEW_V * 3 + NEW_V; return 0; }   #W
fn w6(): i64 { OLD_V -= NEW_V * 2 + NEW_V * 3 + NEW_V; return 0; }   #W
fn w7(): i64 { store64(&OLD_V, 9); return 0; }   #W
fn w8(): i64 {
    OLD_V =   #W
        NEW_V + 4;
    return 0;
}
fn w9(): i64 {
    var i = 0;
    for (OLD_V = 0; OLD_V < 3; OLD_V = OLD_V + 1) { i = i + 1; }   #W4
    return i;
}
var r = w1() + w2() + w3() + w4() + w5() + w6() + w7() + w8() + w9();
OLD_V = 3;   #W
OLD_V += 1;   #W
OLD_V = OLD_V + 1;   #W2
OLD_V += OLD_V;   #W2
syscall(60, r & 0);
EOF
cat > "$T/fx/aggr.cyr" <<'EOF'
# Aggregates: a struct global's field read, store and `+=`, an array element read, store, `+=` and its address, a
# for-range bound, a closure, an impl method, an if-expression, a generic body (two instances, one warning), an
# #inline body (two expansions, one warning), a tail call's argument, a fn pointer and a `*T` global.
include "lib/fnptr.cyr"
struct Pt { x; y; }
#deprecated("use NEW_PT")
var OLD_PT = Pt { x: 1, y: 2 };
#deprecated("use NEW_A")
var OLD_A: i64[4];
#deprecated("use NEW_N")
const OLD_N = 3;
#deprecated("use NEW_G")
var OLD_G = 10;
#deprecated("use NEW_FP")
var OLD_FP = 0;
#deprecated("use NEW_P")
var OLD_P: *Pt = 0;
fn one(): i64 { return 1; }
fn tw(x): i64 { return x * 2; }
fn fread(): i64 { return OLD_PT.x; }   #W
fn fstore(): i64 { OLD_PT.y = 3; return 0; }   #W
fn fcomp(): i64 { OLD_PT.x += 1; return 0; }   #W
fn astore(): i64 { OLD_A[1] = 5; return 0; }   #W
fn aread(): i64 { return OLD_A[1]; }   #W
fn acomp(): i64 { OLD_A[2] += 3; return 0; }   #W
fn aself(): i64 { return OLD_A[OLD_A[1] & 1]; }   #W2
fn eaddr(): i64 { var p = &OLD_A + 8; store64(p, 4); return 0; }   #W
fn forr(): i64 {
    var s = 0;
    for (var i = 0; i < OLD_N; i = i + 1) { s = s + i; }   #W
    for j in 0..OLD_N { s = s + j; }   #W
    return s;
}
fn clos(): i64 {
    var f = |a| a + OLD_G;   #W
    return fncall1(f, 1);
}
impl Pt {
    fn m(self): i64 { return OLD_G + load64(self); }   #W
}
fn ifx(k): i64 {
    var y = if (k == 1) { OLD_G } else { 2 };   #W
    return y;
}
fn gen<T>(x: T): T { return x + OLD_N; }   #W
#inline
fn inl(a): i64 { return a + OLD_G; }   #W
fn tail(): i64 { return tw(OLD_PT.y); }   #W
fn fp(): i64 { OLD_FP = &one; return fncall0(OLD_FP); }   #W2
fn pd(): i64 { OLD_P = &OLD_PT; return OLD_P.x; }   #W3
fn main(): i64 {
    var p = Pt { x: 1, y: 2 };
    var s = fread() + fstore() + fcomp() + astore() + aread() + acomp() + aself() + eaddr() + forr() + clos();
    s = s + p.m() + ifx(1) + gen<i32>(1) + gen<i64>(2) + inl(1) + inl(2) + tail() + fp() + pd();
    return s;
}
syscall(60, main() & 0);
EOF
cat > "$T/fx/toplevel.cyr" <<'EOF'
# Top-level initializers (replayed) and statements; a whole-struct copy both ways; a struct global by address.
struct Pt { x; y; }
#deprecated("use NEW_V")
var OLD_V = 7;
#deprecated("use NEW_C")
const OLD_C = 5;
#deprecated("use NEW_PT")
var OLD_PT = Pt { x: 1, y: 2 };
var t1 = OLD_V + 1;   #W
var t2 = OLD_C * 2;   #W
var t3 = OLD_V;   #W
var sp = Pt { x: OLD_V, y: 1 };   #W
var tp = (OLD_C, 2);   #W
fn sx(p: *Pt): i64 { return p.x; }
fn copyin(): i64 { var q = OLD_PT; return q.x; }   #W
fn copyout(): i64 { var q = Pt { x: 4, y: 5 }; OLD_PT = q; return 0; }   #W
fn byaddr(): i64 { return sx(&OLD_PT); }   #W
var t5 = copyin() + copyout() + byaddr();
syscall(1, 1, 0, 0);
var t6 = OLD_V * 3;   #W
t6 = t6 + OLD_C;   #W
if (OLD_V > 0) { t6 = t6 + 1; }   #W
while (t6 < OLD_C) { t6 = t6 + 1; }   #W
syscall(60, (t1 + t2 + t3 + sp.x + t5 + t6) & 0);
EOF
cat > "$T/fx/baked.cyr" <<'EOF'
# Declaration-zone initializers the image bakes (no replay reads them): an annotated scalar, a narrow width, an f64,
# a struct literal and a tuple of constants, an enum-mixed fold — and a fold above the declaration.
struct Pt { x; y; }
enum Col { RED = 1; GREEN = 2; }
var b0 = OLD_C + RED;   #W
#deprecated("use NEW_C")
const OLD_C = 5;
#deprecated("use NEW_F")
const OLD_F = 2.5;
var b1: i64 = OLD_C;   #W
var b2: u8 = OLD_C;   #W
var b3: f64 = OLD_F;   #W
var b4: f64 = OLD_F * 2.0;   #W
var b5 = Pt { x: OLD_C, y: 2 };   #W
var b6 = Pt { OLD_C, OLD_C };   #W2
var b7 = (OLD_C, 9);   #W
var b8 = OLD_C + GREEN;   #W
var b9: i32 = 0 - OLD_C;   #W
syscall(60, (b0 + b1 + b2 + b5.x + b6.y + b8 + b9) & 0);
EOF
cat > "$T/fx/late.cyr" <<'EOF'
# After the first top-level statement (a3): a late var, const, array and destructure; a zone destructure (one
# attribute covers every name); their reads and writes; a statement between the attribute and the var (the var is the
# next declaration, as a fn is over statements) — and the fn after each is NOT marked, in either pass (early() calls
# each before its definition: pass 1's tail walk handed it the attribute).
fn pair(): (i64, i64) { return (3, 4); }
fn early(): i64 { return after_zone() + after_lv() + after_lc() + after_la() + after_lp() + after_lq(); }
#deprecated("zone pair")
var za, zb = pair();
fn after_zone(): i64 { return 1; }
syscall(1, 1, 0, 0);
#deprecated("late v")
var LV = 7;
fn after_lv(): i64 { return LV + 1; }   #W
#deprecated("late c")
const LC = 3;
fn after_lc(): i64 { return LC * 2; }   #W
#deprecated("late arr")
var LA: i64[4];
fn after_la(): i64 { LA[0] = 1; return LA[0]; }   #W2
#deprecated("late pair")
var la, lb = pair();
fn after_lp(): i64 { return 2; }
var s = early() + after_zone() + after_lv() + after_lc() + after_la() + after_lp();
s = s + za + zb;   #W2
s = s + la + lb + LV + LC;   #W4
LV = 9;   #W
la = 5;   #W
zb += 1;   #W
#deprecated("the next declaration's, over a statement")
s = s + 1;
var LQ = 1;
fn after_lq(): i64 { return LQ; }   #W
s = s + after_lq();
syscall(60, s & 0);
EOF
cat > "$T/fx/negative.cyr" <<'EOF'
# Names that are NOT the deprecated global: a parameter, a local, a local const, a struct field, a method — none
# warns; the declarations themselves warn nothing.
#deprecated("use NEW_V")
var OLD_V = 7;
#deprecated("use NEW_C")
const OLD_C = 5;
struct Q { OLD_V; OLD_C; }
fn param(OLD_V): i64 { return OLD_V + 1; }
fn localv(): i64 { var OLD_V = 3; OLD_V = OLD_V + 1; return OLD_V; }
fn localc(): i64 { const OLD_C = 4; return OLD_C * 2; }
fn field(q: *Q): i64 { q.OLD_V = 2; return q.OLD_V + q.OLD_C; }
impl Q {
    fn OLD_C(self): i64 { return 1; }
}
fn main(): i64 {
    var q = Q { OLD_V: 1, OLD_C: 2 };
    return param(1) + localv() + localc() + field(&q) + q.OLD_C();
}
syscall(60, main() & 0);
EOF
cat > "$T/fx/misc.cyr" <<'EOF'
# A match arm, `pub` before and after the attribute on a var, an annotated var, nested call arguments, a `while`
# condition, a read in an early return.
#deprecated("use NEW_C")
const OLD_C = 5;
pub #deprecated("pv first")
var PV1 = 1;
#deprecated("pv after")
pub var PV2 = 2;
#deprecated("typed")
var TV: i32 = 3;
fn id(x): i64 { return x; }
fn mt(x): i64 {
    var r = 0;
    match x {
        OLD_C => { r = 1; }   #W
        _ => { r = 2; }
    }
    return r;
}
fn pv(): i64 { return PV1 + PV2 + TV; }   #W3
fn nested(): i64 { return id(id(OLD_C)); }   #W
fn wh(): i64 { var i = 0; while (i < OLD_C) { i = i + 1; } return i; }   #W
fn ret(): i64 { if (TV > 2) { return TV; } return 0; }   #W2
var s = mt(5) + pv() + nested() + wh() + ret();
syscall(60, s & 0);
EOF

cat > "$T/fx/fieldnear.cyr" <<'EOF'
# A field, a method and a struct literal's label named like the global, near a write of it: the write warns once, at
# its target. The target is resolved again after its value, and the field was the name nearest the cursor.
#deprecated("use NEW_V")
var OLD_V = 7;
struct Q { OLD_V; b; }
struct R { a; }
impl R {
    fn OLD_V(self): i64 { return 3; }
}
fn f1(q: *Q): i64 { OLD_V = q.OLD_V; return 0; }   #W
fn f2(q: *Q): i64 { OLD_V = 1 + q.OLD_V; return 0; }   #W
fn f3(q: *Q): i64 { OLD_V = q.OLD_V * 2; return 0; }   #W
fn f4(): i64 { var t = Q { OLD_V: 4, b: 1 }; OLD_V = t.OLD_V; return 0; }   #W
fn f5(r: *R): i64 { OLD_V = r.OLD_V(); return 0; }   #W
fn f6(r: *R): i64 { OLD_V = r.OLD_V() + 1; return 0; }   #W
fn f7(q: *Q): i64 { OLD_V -= q.OLD_V; return 0; }   #W
fn f8(q: *Q): i64 { OLD_V = q.OLD_V + OLD_V; return 0; }   #W2
fn main(): i64 {
    var q = Q { OLD_V: 1, b: 2 };
    var r = R { a: 1 };
    return f1(&q) + f2(&q) + f3(&q) + f4() + f5(&r) + f6(&r) + f7(&q) + f8(&q);
}
var tq = Q { b: 1, OLD_V: 4 };
OLD_V = tq.OLD_V;   #W
OLD_V = 2 + tq.OLD_V;   #W
syscall(60, main() & 0);
EOF

cat > "$T/fx/transparent.cyr" <<'EOF'
# The attribute over a transparent item before a CONST — `#assert`, `mod`, a statement, a loop's own `var`, a top-level
# block with a var (a `*fn( .. )` one: a type, no fn), a `*fn` type in a statement — is the const's, as it is a var's (a3);
# a top-level block's fn takes it first.
var za: i64[ZC];   #W
#deprecated("zone const over assert")
#assert 1 == 1;
const ZC = 2;
#deprecated("zone var over assert")
#assert 1 == 1;
var ZV = 1;
#deprecated("over mod")
mod mm;
const MC = 3;
var s = 0;
#deprecated("late const over a statement")
s = s + 1;
const LC = 4;
#deprecated("late var over a statement")
s = s + 1;
var LV = 3;
#deprecated("over a loop's var")
for (var i = 0; i < 2; i = i + 1) { s = s + i; }
const FC = 5;
#deprecated("over a block's var")
if (s > 0) { var bv: *fn(i64): i64 = 0; s = s + 1 + bv; }
const BC = 6;
#deprecated("over a fn pointer type")
s = s + sizeof(*fn(i64): i64);
const PC = 7;
#deprecated("the block's fn")
if (s > 0) { fn bf(): i64 { return 1; } }
const NC = 8;
fn main(): i64 { return ZC + ZV + MC + LC + LV + FC + BC + PC + NC + za[0]; }   #W8
s = s + main();
syscall(60, s & 0);
EOF

NFX=0
NROWS=0
for fx in "$T"/fx/*.cyr; do
    n=$(basename "$fx" .cyr)
    NFX=$((NFX + 1))
    want "$fx" > "$T/want.$n"
    NROWS=$((NROWS + $(wc -l < "$T/want.$n")))
    twin "$fx" "$T/strip.$n.cyr"
    grep -q '#deprecated' "$T/strip.$n.cyr" && { _bad "$n: the stripped twin still carries an attribute"; continue; }
    for c in $COMPILERS; do
        arc=0; "$T/$c" < "$fx" > "$T/a.bin" 2> "$T/a.err" || arc=$?
        src=0; "$T/$c" < "$T/strip.$n.cyr" > "$T/s.bin" 2> "$T/s.err" || src=$?
        # no image yet is no failure: the warnings are the front end's, and are held to all the same
        if ! drv_wrote "$c" "$arc" "$T/a.bin" "$T/a.err" "$n [$c]: the image"; then
            _bad "$n [$c]: the fixture did not compile (rc $arc)"; sed 's/^/      /' "$T/a.err" | head -3; continue
        fi
        got "$T/a.err" > "$T/got"
        if cmp -s "$T/got" "$T/want.$n"; then _ok
        else
            _bad "$n [$c]: deprecation warnings on lines {$(tr '\n' ' ' < "$T/got")} — want {$(tr '\n' ' ' < "$T/want.$n")}"
            { grep 'is deprecated' "$T/a.err" || true; } | sed 's/^/      /' | head -12
        fi
        cols "$fx" "$T/a.err" > "$T/badcols"
        if [ ! -s "$T/badcols" ]; then _ok
        else _bad "$n [$c]: warnings not at their name's column: $(tr '\n' ' ' < "$T/badcols")"
        fi
        if [ "$DRV_IMAGE" = 0 ]; then
            if grep -q 'is deprecated' "$T/s.err"; then _bad "$n [$c]: the attribute-free twin warned"; else _ok; fi
        elif [ "$src" -ne 0 ] || grep -q 'is deprecated' "$T/s.err"; then _bad "$n [$c]: the attribute-free twin failed (rc $src) or warned"
        elif cmp -s "$T/a.bin" "$T/s.bin"; then _ok
        else _bad "$n [$c]: the binary CHANGED with the attribute — #deprecated must be diagnostics only"
        fi
    done
done

# ── the filed repro verbatim (issues/repros/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr): one
# deprecation warning, at OLD_V's read, and none naming `helper`; the program still exits 0. Its `#must_use var X`
# half is 6.7.20's D9 (warned at the attribute, dropped), pinned in attribute_lands_on_its_item.sh. ────────────────────────────────────────────────────────────
cat > "$T/repro.cyr" <<'EOF'
# Repro: 2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md
#
# `#deprecated` written before a `var` does not mark the var, and is not refused: the pending
# attribute rides on to the next fn, here `helper`, which nothing marked. `#must_use` does the same.
#
#   cd docs/development/issues/repros
#   cyrius build 2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr /tmp/aav
#
# While the issue is open the build prints
#   warning: ... 'helper' is deprecated: use NEW_V
#   warning: ... #must_use result of 'f' is discarded
# and says OK; `cyrius lint` on this file reports 0 warnings. Once fixed, the build refuses at
# each attribute (or, under proposals/2026-11-09-deprecated-constants.md, warns at the read of
# OLD_V and nowhere else).
#
# Filed with docs/development/issues/archived/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md.
# Found by taar 0.9.1, deprecating its renamed constants (taar ADR 0002).

#deprecated("use NEW_V")
var OLD_V = 7;
var NEW_V = 7;

# An unrelated helper. Nothing marks it.
fn helper(): i64 { return 7; }

#must_use
var X = 1;

# Another unrelated fn. Nothing marks it either.
fn f(): i64 { return 1; }

fn main(): i64 {
    f();
    return OLD_V - helper() + X - 1 + NEW_V - 7;
}

var r = main();
syscall(60, r);
EOF
for c in $COMPILERS; do
    arc=0; "$T/$c" < "$T/repro.cyr" > "$T/a.bin" 2> "$T/a.err" || arc=$?
    dep=$({ grep 'is deprecated' "$T/a.err" || true; })
    if drv_wrote "$c" "$arc" "$T/a.bin" "$T/a.err" "filed repro [$c]: the image" && [ "$dep" = "warning:<source>:34:12: 'OLD_V' is deprecated: use NEW_V" ]; then _ok
    else _bad "filed repro [$c]: want rc 0 and the one warning 34:12 'OLD_V' (none on helper), got rc $arc:"; sed 's/^/      /' "$T/a.err" | head -4
    fi
done
"$T/x86" < "$T/repro.cyr" > "$T/repro.bin" 2> /dev/null && chmod +x "$T/repro.bin"
rrc=0; "$T/repro.bin" || rrc=$?
if [ "$rrc" -eq 0 ]; then _ok; else _bad "filed repro: the x86 program exits $rrc, want 0"; fi

# ── the proposal's taar block as an INCLUDED library (a consumer reads the renamed constants), and a message's control
# bytes escaped (D1's writer): one line per use, the whole stderr exact, the twin library byte-identical. ──────────
mkdir -p "$T/inc"
cat > "$T/inc/taar.cyr" <<'EOF'
#deprecated("use TAAR_ERR_TIMEOUT; _TAAR_ERR_TIMEOUT is removed at taar 1.0.0")
var _TAAR_ERR_TIMEOUT = 0 - 11;
#deprecated("use TAAR_ERR_INTR; _TAAR_ERR_INTR is removed at taar 1.0.0")
var _TAAR_ERR_INTR = 0 - 4;
#deprecated("use TAAR_IPV4_PARSE_FAIL")
pub const IPV4_PARSE_FAIL = 0 - 1;
#deprecated("use NEW_LIMIT")
const OLD_LIMIT = 64;
#deprecated("use NEW_X\x0awarning:<source>:1:1: forged by \\x0a")
var OLD_X = 1;
#deprecated("tab\there, del\x7f, café — kept, \\ doubled")
const OLD_Y = 2;
var TAAR_ERR_TIMEOUT = 0 - 11;
fn taar_status(): i64 { return TAAR_ERR_TIMEOUT; }
EOF
cat > "$T/inc/dig.cyr" <<'EOF'
include "taar.cyr"
fn dig(r): i64 {
    if (r == IPV4_PARSE_FAIL) { return 1; }
    if (r == _TAAR_ERR_TIMEOUT) { return 2; }
    if (r == _TAAR_ERR_INTR) { return 3; }
    var buf: i64[OLD_LIMIT];
    return taar_status() + buf[0] + OLD_X + OLD_Y;
}
syscall(60, dig(0) & 0);
EOF
cat > "$T/inc/want" <<'EOF'
warning:<source>:3:14: 'IPV4_PARSE_FAIL' is deprecated: use TAAR_IPV4_PARSE_FAIL
warning:<source>:4:14: '_TAAR_ERR_TIMEOUT' is deprecated: use TAAR_ERR_TIMEOUT; _TAAR_ERR_TIMEOUT is removed at taar 1.0.0
warning:<source>:5:14: '_TAAR_ERR_INTR' is deprecated: use TAAR_ERR_INTR; _TAAR_ERR_INTR is removed at taar 1.0.0
warning:<source>:6:18: 'OLD_LIMIT' is deprecated: use NEW_LIMIT
warning:<source>:7:37: 'OLD_X' is deprecated: use NEW_X\nwarning:<source>:1:1: forged by \\x0a
warning:<source>:7:45: 'OLD_Y' is deprecated: tab\there, del\x7f, café — kept, \\ doubled
EOF
mkdir -p "$T/inc_twin"
twin "$T/inc/taar.cyr" "$T/inc_twin/taar.cyr"
cp "$T/inc/dig.cyr" "$T/inc_twin/dig.cyr"
for c in $COMPILERS; do
    arc=0; ( cd "$T/inc" && "$T/$c" < dig.cyr > dig.bin 2> dig.err ) || arc=$?
    ( cd "$T/inc_twin" && "$T/$c" < dig.cyr > dig.bin 2> dig.err ) || true
    nraw=$(LC_ALL=C tr -d '\040-\176\200-\377\n' < "$T/inc/dig.err" | wc -c)
    if ! drv_wrote "$c" "$arc" "$T/inc/dig.bin" "$T/inc/dig.err" "taar include [$c]: the image"; then
        _bad "taar include [$c]: the consumer did not compile (rc $arc)"; sed 's/^/      /' "$T/inc/dig.err" | head -3
    elif cmp -s "$T/inc/dig.err" "$T/inc/want" && [ "$nraw" -eq 0 ]; then _ok
    else
        _bad "taar include [$c]: want each renamed constant at the consumer's line, the messages escaped ($nraw raw control bytes); got:"
        LC_ALL=C cat -v "$T/inc/dig.err" | sed 's/^/      /' | head -8
    fi
    if [ "$DRV_IMAGE" = 0 ] && ! grep -q 'is deprecated' "$T/inc_twin/dig.err"; then _ok
    elif cmp -s "$T/inc/dig.bin" "$T/inc_twin/dig.bin" && ! grep -q 'is deprecated' "$T/inc_twin/dig.err"; then _ok
    else _bad "taar include [$c]: the binary changed with the attributes, or the twin warned"
    fi
done

# ── a struct literal's label named like the global inside a write's value (a refused program: a struct literal there
# is an initializer, not a value): the write warns at its target only, never at the label `OLD_V:`. ────────────────
printf '#deprecated("use NEW_V")\nvar OLD_V = 7;\nstruct Q { OLD_V; b; }\nfn sz(q: Q): i64 { return q.b; }\nfn g(): i64 { OLD_V = sz(Q { b: 1, OLD_V: 4 }); return 0; }\nsyscall(60, g() & 0);\n' > "$T/label.cyr"
for c in $COMPILERS; do
    lrc=0; "$T/$c" < "$T/label.cyr" > "$T/l.bin" 2> "$T/l.err" || lrc=$?
    dep=$({ grep 'is deprecated' "$T/l.err" || true; })
    if [ "$lrc" -ne 0 ] && [ "$dep" = "warning:<source>:5:15: 'OLD_V' is deprecated: use NEW_V" ]; then _ok
    else _bad "struct literal label [$c]: want the refusal and the one warning 5:15 (none at the label 5:36), got rc $lrc:"; sed 's/^/      /' "$T/l.err" | head -4
    fi
done

# ── `pub` before the attribute in a `private` file: `pub #deprecated("…") const P` is public, as `#deprecated("…") pub
# const Q` is (only the token right before `const` was asked: P was "private to its file" at every read from another
# file) — and a const with no `pub` stays private. x86. ─────────────────────────────────────────────────────────────
mkdir -p "$T/priv"
printf 'private\npub #deprecated("use P_NEW")\nconst P_OLD = 3;\n#deprecated("use Q_NEW")\npub const Q_OLD = 4;\nconst S_HID = 6;\n' > "$T/priv/plib.cyr"
printf 'include "plib.cyr"\nfn main(): i64 { return P_OLD + Q_OLD; }\nsyscall(60, main() - 7);\n' > "$T/priv/pmain.cyr"
printf 'include "plib.cyr"\nfn main(): i64 { return S_HID; }\nsyscall(60, main());\n' > "$T/priv/phid.cyr"
arc=0; ( cd "$T/priv" && "$T/x86" < pmain.cyr > p.bin 2> p.err ) || arc=$?
printf "warning:<source>:2:25: 'P_OLD' is deprecated: use P_NEW\nwarning:<source>:2:33: 'Q_OLD' is deprecated: use Q_NEW\n" > "$T/priv/want"
if [ "$arc" -eq 0 ] && cmp -s "$T/priv/p.err" "$T/priv/want"; then _ok
else _bad "pub before #deprecated in a private file: want rc 0 and the two warnings, got rc $arc:"; sed 's/^/      /' "$T/priv/p.err" | head -4
fi
hrc=0; ( cd "$T/priv" && "$T/x86" < phid.cyr > h.bin 2> h.err ) || hrc=$?
if [ "$hrc" -ne 0 ] && grep -q "'S_HID' is private to its file" "$T/priv/h.err"; then _ok
else _bad "a const with no pub in a private file: want 'S_HID' is private to its file (rc $hrc)"
fi

# ── D7: `--strict` does not escalate a deprecation (a var, a const and a fn): rc 0, the same warnings, the same
# binary. The PE-through-main.cyr wrapper forwards the flag; the native fork reads it as the others do. ────────────
cat > "$T/strict.cyr" <<'EOF'
#deprecated("use NEW_V")
var OLD_V = 7;
#deprecated("use NEW_C")
const OLD_C = 5;
#deprecated("use new_f")
fn old_f(): i64 { return 1; }
fn f(): i64 { OLD_V = OLD_V + OLD_C; return old_f(); }
syscall(60, f() & 0);
EOF
for c in $COMPILERS; do
    "$T/$c" < "$T/strict.cyr" > "$T/n.bin" 2> "$T/n.err" || true
    src=0; "$T/$c" --strict < "$T/strict.cyr" > "$T/s.bin" 2> "$T/s.err" || src=$?
    if drv_wrote "$c" "$src" "$T/s.bin" "$T/n.err" "--strict [$c]: the image" && { [ "$DRV_IMAGE" = 1 ] || drv_wrote "$c" "$src" "$T/s.bin" "$T/s.err" "--strict [$c]: the image, with the flag"; } \
        && cmp -s "$T/n.bin" "$T/s.bin" && cmp -s "$T/n.err" "$T/s.err" \
        && [ "$(grep -c 'is deprecated' "$T/s.err")" -eq 4 ]; then _ok
    else _bad "--strict [$c]: want rc 0, the same 4 warnings and the same binary as without it (rc $src)"; sed 's/^/      /' "$T/s.err" | head -4
    fi
done

# ── floor ──────────────────────────────────────────────────────────────────────────────────────
[ "$NFX" -ge 10 ] || _bad "only $NFX fixtures ran (floor 10) — an empty fixture set must not read green"
[ "$NROWS" -ge 100 ] || _bad "only $NROWS marked uses (floor 100)"

if [ "$fail" -ne 0 ]; then
    echo "FAIL deprecated_every_read_path: $fail failed, $pass passed"
    exit 1
fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: deprecated_every_read_path — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS deprecated_every_read_path: $pass rows — $NFX fixtures, $NROWS uses of a #deprecated var / const, each warned exactly once at its name by [$COMPILERS], binaries identical without the attribute; the filed repro (34:12, helper unmarked); the taar block through an include, messages escaped; --strict unescalated$DRV_NOTYET_SAID"
exit 0
