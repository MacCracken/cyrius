#!/bin/sh
# dce_address_taken_host.sh — 6.7.21. An `&f` reaches f from the fn that holds it, as a call does: the dead-code
# pass (FIXUP's reachability, x86 and aarch64) roots an address load only outside every fn, and follows one inside
# a fn from that fn — the innermost one. issues/archived/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.md
#
# THE DEFECT. Every type-3 fixup (an address load: `&f`, a closure literal, a dyn's vtable fill, an async fn's
# Future) was a ROOT wherever it sat (runtime.cyr _dce_t3_roots), so an `&f` inside a fn nothing calls kept f and
# everything f calls: the filed repro's `addr` built to 12,712 B where `noaddr` is 4,520 B, big_fn (~9.6 KB) kept.
# A pointer exists only once its load has run. Now a load outside every fn (top-level code) or with no site is a
# root; one inside a fn is an edge from the INNERMOST fn whose range holds it (`_dce_inner_host`: a generic instance
# is emitted inside the fn that first needs it, so the outer fn can be dead while the instance is live — the first
# match in fn order would be the outer fn, and unsound); one in a redefined fn's losing body is neither, as a call
# there is. The propagations follow the edges when they pop a fn (`_dce_t3_push`).
#
# ROWS
#   R1  x86 ELF, the filed repro's three programs built as it builds them (CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1):
#       `addr` is exactly as large as `noaddr`, big_fn is listed dead in all three, and `addr` exits 0.
#   R2  the `addr` note lists big_fn dead on aarch64 ELF (the cross compiler built from src/main_aarch64.cyr), PE
#       (CYRIUS_TARGET_WIN=1), x86 Mach-O (CYRIUS_MACHO=1) and arm64 Mach-O (CYRIUS_MACHO_ARM=1).
#   R3  soundness, each program built with CYRIUS_DCE=1 and run, exit-checked, on x86 ELF (W^X), CYRIUS_WX=0,
#       aarch64 (qemu-aarch64) and PE (wine; a private prefix); a loud SKIP by name when a runner is absent:
#       S1 `&f` in a live fn called through fncall1 (8); S2 `&f` at top level (9); S3 a closure formed in a live fn
#       (10); S4 a dyn formed in a live fn calls its method (11) and Tri_area, formed only in a dead fn, is listed
#       dead; S5 a generic instance taking `&tgt`, emitted inside a dead fn and called from a live one (42; tgt not
#       listed dead); S6 `&old_tgt` in a redefined fn's losing body (42; old_tgt listed dead); S7 an async fn's
#       Future, CYRIUS_ASYNC=1 (42; dead_add$impl listed dead, add$impl not).
#   R4  x86 ELF, 33,001 fns: tgt (index > 32,768) reached only through `&tgt` in a live fn exits 42 under
#       CYRIUS_DCE=1, and `&f32999` in a dead fn leaves f32999 dead.
#   R5  the reachable-undefined verdict (runtime.cyr _dce_undef_site) judges a call by its innermost host too: an
#       undefined `nope(s)` in a generic instance emitted inside a dead fn and called from a live one is refused
#       (rc 1, "(reachable call site)") on x86 ELF, PE, x86 Mach-O, aarch64 ELF and arm64 Mach-O — it built rc 0
#       when the dead outer fn judged it, the call left as the ud2 sentinel; the twin defining nope builds.
#
# MUTATION PROOF (6.7.21, each built from a scratch copy of src/ and run through this gate with CYCC= and
# CYCC_AARCH64= its x86 and aarch64 compilers):
#   M1 `_dce_t3_roots` answering `_dce_t3_all` (every type-3 a root again) -> RED on R1 (big_fn kept: addr
#      12,712 B), R2 (all four targets), S4 / S6 / S7 on all four (Tri_area, old_tgt, dead_add$impl kept) and R4.
#   M2 `_dce_t3_host` asking `_dce_host_fn` (the first fn in index order holding the site) for the innermost
#      `_dce_inner_host` -> RED on S5 on all four targets: dead_outer holds the instance, so tgt is noted dead and
#      NOP-filled (the x86 CYRIUS_DCE=1 binary exits 139).
#   M3 `_dce_undef_site` asking `_dce_host_fn` again -> RED on R5 on all five targets (rc 0).
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=dce_address_taken_host
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit (gate.inc's _wine_down).
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_COVERAGE CYRIUS_PIE CYRIUS_WX CYRIUS_RELEASE \
    CYRIUS_TARGET_WIN CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_ASYNC
cd "$ROOT" || exit 1
FAIL=0
SKIP=""
ok()  { echo "  ok [$1]"; }
bad() { echo "FAIL: $G [$1]"; FAIL=1; }
# dead <stderr file>: the CYRIUS_DCE_VERBOSE=1 list, one line.
dead() { sed -n 's/^  dead: //p' "$1" | tr '\n' ' '; }
deadmsg() { dead "$1" | cut -c1-160; }
has() { case " $(dead "$1") " in *" $2 "*) return 0 ;; esac; return 1; }
# Every run is CPU-bound; the wall clock only backstops a blocked one.
cpu_run() { _cs=$1; _ws=$2; shift 2; (ulimit -S -t "$_cs" 2>/dev/null; exec timeout "$_ws" "$@"); }

# ── the filed repro's programs, generated as repros/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh does ──
{
    echo 'var g: i64 = 0;'
    echo 'fn big_fn(x): i64 {'
    i=1
    while [ $i -le 200 ]; do echo "    g = g + x * $i;"; i=$((i + 1)); done
    echo '    return g;'
    echo '}'
    echo 'var hook: i64 = 0;'
} > "$D/head.cyr"
TAIL='fn main(): i64 { return 0; }
var exit_code = main(); syscall(60, exit_code);'
{ cat "$D/head.cyr"; echo 'fn dead_setter(): i64 { hook = 0; return 0; }'; echo "$TAIL"; } > "$D/noaddr.cyr"
{ cat "$D/head.cyr"; echo 'fn dead_setter(): i64 { hook = &big_fn; return 0; }'; echo "$TAIL"; } > "$D/addr.cyr"
{ cat "$D/head.cyr"; echo 'fn dead_setter(): i64 { hook = |a| big_fn(a); return 0; }'; echo "$TAIL"; } > "$D/closure.cyr"

# ── R1: x86 ELF ──────────────────────────────────────────────────────────────────────────────────────────────
r1ok=1
for p in noaddr addr closure; do
    rc=0; CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$CC" < "$D/$p.cyr" > "$D/$p" 2> "$D/$p.err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/$p" ]; then bad "R1 $p: did not build (rc $rc): $(head -1 "$D/$p.err")"; r1ok=0
    elif ! has "$D/$p.err" big_fn; then bad "R1 $p: big_fn is not listed dead ($(deadmsg "$D/$p.err"))"; r1ok=0; fi
done
if [ "$r1ok" = 1 ]; then
    na=$(wc -c < "$D/noaddr" | tr -d ' '); ad=$(wc -c < "$D/addr" | tr -d ' ')
    chmod +x "$D/addr"; x=0; cpu_run 20 60 "$D/addr" || x=$?
    if [ "$ad" != "$na" ]; then bad "R1: addr is $ad B, noaddr $na B — the &big_fn in dead_setter kept big_fn"
    elif [ "$x" -ne 0 ]; then bad "R1: the CYRIUS_DCE=1 addr exits $x, want 0"
    else ok "R1 x86 ELF: addr $ad B = noaddr $na B, big_fn dead in noaddr / addr / closure, addr exits 0"; fi
fi

# ── R2: the note on the other targets ────────────────────────────────────────────────────────────────────────
# The aarch64 compiler: CYCC_AARCH64 when given (a mutation run's), else cross-built from this tree's src.
A64=${CYCC_AARCH64:-}
if [ -z "$A64" ]; then
    arc=0; "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> "$D/cc_a64.err" || arc=$?
    if [ "$arc" -ne 0 ] || [ ! -s "$D/cc_a64" ]; then bad "R2: cycc could not cross-build src/main_aarch64.cyr (rc $arc)"
    else chmod +x "$D/cc_a64"; A64="$D/cc_a64"; fi
fi
r2() {  # r2 <label> <compiler> <env assignment>
    rc=0; env "$3" CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$2" < "$D/addr.cyr" > "$D/r2.out" 2> "$D/r2.err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/r2.out" ]; then bad "R2 $1: addr did not build (rc $rc): $(head -1 "$D/r2.err")"
    elif ! has "$D/r2.err" big_fn; then bad "R2 $1: big_fn is not listed dead ($(deadmsg "$D/r2.err"))"
    else ok "R2 $1: big_fn dead"; fi
}
[ -n "$A64" ] && r2 "aarch64 ELF" "$A64" CYRIUS_X=0
r2 "PE" "$CC" CYRIUS_TARGET_WIN=1
r2 "x86 Mach-O" "$CC" CYRIUS_MACHO=1
[ -n "$A64" ] && r2 "arm64 Mach-O" "$A64" CYRIUS_MACHO_ARM=1
mkdir "$D/cc"
RV="$D/cc/main_riscv64"
drv_cc main_riscv64 "$D/cc" || { bad "R2: $DRV_WHY"; RV=; }
[ -n "$RV" ] && r2 "riscv64 ELF" "$RV" CYRIUS_X=0

# ── R3: soundness ────────────────────────────────────────────────────────────────────────────────────────────
cat > "$D/s1.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn plus3(x): i64 { return x + 3; }
fn live_user(): i64 { var p = &plus3; return fncall1(p, 5); }
syscall(60, live_user());
EOF
cat > "$D/s2.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn plus4(x): i64 { return x + 4; }
var hook = &plus4;
fn run(): i64 { return fncall1(hook, 5); }
syscall(60, run());
EOF
cat > "$D/s3.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn plus5(x): i64 { return x + 5; }
fn mk(): i64 { return |a| plus5(a); }
fn run(): i64 { var c = mk(); return fncall1(c, 5); }
syscall(60, run());
EOF
cat > "$D/s4.cyr" <<'EOF'
trait Shape { fn area(self): i64; }
struct Sq { s; }
impl Shape for Sq { fn area(self): i64 { return self.s * self.s; } }
struct Tri { s; }
impl Shape for Tri { fn area(self): i64 { return self.s * 3; } }
fn area_of(o: dyn Shape): i64 { return o.area(); }
fn live_dyn(): i64 { var a = Sq { 3 }; return area_of(&a); }
fn dead_dyn(): i64 { var t = Tri { 3 }; return area_of(&t); }
syscall(60, live_dyn() + 2);
EOF
cat > "$D/s5.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn tgt(x): i64 { return x + 40; }
fn g<T>(x: T): i64 {
    var p = &tgt;
    var s = 0;
    var i = 0;
    while (i < 3) { s = s + fncall1(p, x); i = i + 1; }
    return s - fncall1(p, x) - fncall1(p, x);
}
fn dead_outer(): i64 { return g<i8>(1); }
fn live_user(): i64 { return g<i8>(2); }
syscall(60, live_user());
EOF
cat > "$D/s6.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn old_tgt(x): i64 { return x + 100; }
fn new_tgt(x): i64 { return x + 2; }
fn pick(x): i64 { var p = &old_tgt; return fncall1(p, x); }
fn pick(x): i64 { var p = &new_tgt; return fncall1(p, x); }
syscall(60, pick(40));
EOF
cat > "$D/s7.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
async fn add(a, b): i64 { return a + b; }
async fn dead_add(a, b): i64 { return a * b; }
fn main(): i64 {
    alloc_init();
    var f = add(40, 2);
    return await f;
}
syscall(60, main());
EOF
# s3row <row> <want exit> <dead names> <live names>, on every target
ROWS3="S1:8:: S2:9:: S3:10:: S4:11:Tri_area:Sq_area S5:42:dead_outer:tgt S6:42:old_tgt:new_tgt S7:42:dead_add\$impl:add\$impl"
QEMU=0; command -v qemu-aarch64 > /dev/null 2>&1 && QEMU=1
WINE=0; command -v wine > /dev/null 2>&1 && WINE=1
[ "$QEMU" = 1 ] || SKIP="$SKIP aarch64-run(qemu-aarch64 absent)"
[ "$WINE" = 1 ] || SKIP="$SKIP PE-run(wine absent)"
RVQ=0; drv_runs main_riscv64 && RVQ=1
[ "$RVQ" = 1 ] || SKIP="$SKIP riscv64-run($DRV_WHY)"
for row in $ROWS3; do
    r=${row%%:*}; rest=${row#*:}; want=${rest%%:*}; rest=${rest#*:}; dn=${rest%%:*}; ln=${rest#*:}
    src="$D/$(echo "$r" | tr 'S' 's').cyr"
    for t in x86 wx0 a64 rv64 pe; do
        case $t in
            x86) c="$CC"; e=CYRIUS_X=0; o="$D/$r.x86" ;;
            wx0) c="$CC"; e=CYRIUS_WX=0; o="$D/$r.wx0" ;;
            a64) [ -n "$A64" ] || continue; c="$A64"; e=CYRIUS_X=0; o="$D/$r.a64" ;;
            rv64) [ -n "$RV" ] || continue; c="$RV"; e=CYRIUS_X=0; o="$D/$r.rv64" ;;
            pe) c="$CC"; e=CYRIUS_TARGET_WIN=1; o="$D/$r.exe" ;;
        esac
        rc=0; env "$e" CYRIUS_ASYNC=1 CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$c" < "$src" > "$o" 2> "$o.err" || rc=$?
        if [ "$rc" -ne 0 ] || [ ! -s "$o" ]; then bad "R3 $r $t: did not build (rc $rc): $(grep -m1 'error' "$o.err")"; continue; fi
        if [ -n "$dn" ] && ! has "$o.err" "$dn"; then bad "R3 $r $t: $dn is not listed dead ($(deadmsg "$o.err"))"; continue; fi
        if [ -n "$ln" ] && has "$o.err" "$ln"; then bad "R3 $r $t: $ln is listed dead — it is reached"; continue; fi
        chmod +x "$o"; x=0
        case $t in
            a64) [ "$QEMU" = 1 ] || { ok "R3 $r $t: the note (run SKIPPED: no qemu-aarch64)"; continue; }
                 cpu_run 60 180 qemu-aarch64 "$o" > /dev/null 2>&1 || x=$? ;;
            rv64) [ "$RVQ" = 1 ] || { ok "R3 $r $t: the note (run SKIPPED: $DRV_WHY)"; continue; }
                 cpu_run 60 180 "$(drv main_riscv64 runs)" "$o" > /dev/null 2>&1 || x=$? ;;
            pe) [ "$WINE" = 1 ] || { ok "R3 $r $t: the note (run SKIPPED: no wine)"; continue; }
                mkdir -p "$WHM"
                (cd "$D" && cpu_run 120 600 env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                    WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' wine "./$r.exe" > /dev/null 2>&1) || x=$? ;;
            *) cpu_run 20 60 "$o" > /dev/null 2>&1 || x=$? ;;
        esac
        if [ "$x" -ne "$want" ]; then bad "R3 $r $t: the CYRIUS_DCE=1 binary exits $x, want $want"
        else ok "R3 $r $t: exits $want${dn:+, $dn dead}${ln:+, $ln live}"; fi
    done
done

# ── R4: 33,001 fns ───────────────────────────────────────────────────────────────────────────────────────────
awk 'BEGIN { print "include \"lib/fnptr.cyr\""
             for (i = 0; i < 33000; i++) printf "fn f%d(): i64 { return %d; }\n", i, i % 7
             print "fn tgt(): i64 { return 42; }"
             print "fn use_it(): i64 { var p = &tgt; return fncall0(p); }"
             print "fn dead_use(): i64 { var q = &f32999; return fncall0(q); }"
             print "syscall(60, use_it());" }' > "$D/big.cyr"
rc=0; CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 "$CC" < "$D/big.cyr" > "$D/big" 2> "$D/big.err" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/big" ]; then bad "R4: the 33,001-fn program did not build (rc $rc)"
else
    chmod +x "$D/big"; x=0; cpu_run 20 60 "$D/big" > /dev/null 2>&1 || x=$?
    if [ "$x" -ne 42 ]; then bad "R4: the CYRIUS_DCE=1 33,001-fn program exits $x, want 42"
    elif has "$D/big.err" tgt || has "$D/big.err" use_it; then bad "R4: tgt or use_it is listed dead"
    elif ! has "$D/big.err" f32999; then bad "R4: f32999 (its &f only in a dead fn) is not listed dead"
    else ok "R4 x86 ELF: 33,001 fns, tgt past index 32,768 reached through &tgt: exits 42; f32999 dead"; fi
fi

# ── R5: the reachable-undefined verdict asks the innermost host too ─────────────────────────────────────────
# g$i8 is emitted inside dead_outer (its first use) and called from live_user: its `nope(s)` is reachable, so the
# build is refused. The twin defines nope and builds (anti-vacuous).
cat > "$D/u.cyr" <<'EOF'
fn g<T>(x: T): i64 {
    var s = 0;
    var i = 0;
    while (i < 3) { s = s + x; i = i + 1; }
    if (s > 100) { return nope(s); }
    return s;
}
fn dead_outer(): i64 { return g<i8>(1); }
fn live_user(): i64 { return g<i8>(2); }
syscall(60, live_user());
EOF
{ echo 'fn nope(x): i64 { return x; }'; cat "$D/u.cyr"; } > "$D/ut.cyr"
r5() {  # r5 <label> <compiler> <env assignment>
    rc=0; env "$3" "$2" < "$D/u.cyr" > "$D/u.out" 2> "$D/u.err" || rc=$?
    trc=0; env "$3" "$2" < "$D/ut.cyr" > "$D/ut.out" 2> "$D/ut.err" || trc=$?
    if [ "$rc" -ne 1 ] || ! grep -q "undefined function 'nope' (reachable call site)" "$D/u.err" \
        || ! grep -q '^error: refusing to emit binary with 1 reachable undefined' "$D/u.err"; then
        bad "R5 $1: the call in the live instance is not refused (rc $rc): $(tail -1 "$D/u.err")"
    elif [ "$trc" -ne 0 ] || [ ! -s "$D/ut.out" ]; then bad "R5 $1: the twin defining nope does not build (rc $trc)"
    else ok "R5 $1: nope() in g\$i8 (inside dead_outer, called by live_user) is refused as reachable; the twin builds"; fi
}
r5 "x86 ELF" "$CC" CYRIUS_X=0
r5 "PE" "$CC" CYRIUS_TARGET_WIN=1
r5 "x86 Mach-O" "$CC" CYRIUS_MACHO=1
[ -n "$A64" ] && r5 "aarch64 ELF" "$A64" CYRIUS_X=0
[ -n "$A64" ] && r5 "arm64 Mach-O" "$A64" CYRIUS_MACHO_ARM=1
[ -n "$RV" ] && r5 "riscv64 ELF" "$RV" CYRIUS_X=0

[ -n "$SKIP" ] && echo "  SKIP:$SKIP"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
if [ -n "$SKIP" ]; then echo "SKIP: $G — the legs named above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G (an &f in a dead fn keeps nothing; a live one, a top-level one, a closure, a dyn, a nested instance and an async Future run on x86 / WX=0 / aarch64 / riscv64 / PE)"
exit 0
