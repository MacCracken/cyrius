#!/bin/sh
# Gate: every denominator the capacity meter prints equals the cap actually ENFORCED (v6.5.40).
#
# THE DEFECT CLASS — three occurrences, in this one block, at three different times:
#   * `code_size` reported against a stale 1 MiB until v6.4.73. A healthy stiva 3.0.6 build
#     printed `code_size: 2822736 / 1048576` — **269 %** — and `cyrius capacity --json`
#     published that ratio to anything consuming it.
#   * `identifiers` reported against a stale 524288 until v6.5.40, after the pool grew to 8 MB.
#     CI caught it printing `identifiers: 200751 / 524288` while `_capacity_warnings` had
#     already been updated to 8388608 — the two user-facing numbers disagreed with each other.
#   * `var_table` reported against 8192, which is the INITIAL `_var_cap`, not the ceiling.
#     `_var_grow` doubles it and refuses only past 1048576, so the meter over-reported
#     utilization by up to 128x: a project with 20,000 globals read as 244 % while being fine.
#     Latent — nothing had raised a var-heavy build against it.
#
# ⭐ WHY A GATE AND NOT A CAREFUL EDIT. Every one of these is a hand-maintained duplicate of a
# fact the compiler already enforces elsewhere, printed to users as a percentage. The same
# shape this cycle keeps finding wrong (heap-map sizes vs regions, gate counts vs files,
# declared string lengths vs strings, the TLS slot window vs TLOCAL_MAX_SLOTS). A one-off
# correction of a self-drifting value is not a fix — the third occurrence proved that.
#
# ⚠ A WRONG DENOMINATOR IS WORSE THAN A MISSING METER. It reads as authoritative, and both
# directions cause harm: too small tells a healthy project it is at 269 % and provokes a
# pointless refactor; too large hides a real approach to a hard limit until the build fails.
#
# 6.7.20 — ONE METER, EVERY DRIVER. The meter was an inline block in src/main.cyr and
# src/main_win.cyr only, so the aarch64, Mach-O and cx compilers printed nothing under
# CYRIUS_STATS=1 and `cyrius capacity` there said "no stats output from compiler". It is now
# `_capacity_stats` (src/common/util.cyr), run from `_capacity_warnings`, which all seven drivers
# call. Axis 1 reads it there; axis 3 refuses a driver with its own "cyrius stats:" block, a
# driver that never calls `_capacity_warnings`, and a native driver passing another code cap.
# Mutation (2026-12-12): the 6.7.19 sources -> axis 1 RED (no `_capacity_stats`); a copy of the
# block planted in src/main_x86_macho.cyr -> axis 3 RED; the `_capacity_warnings` call dropped
# from src/main_aarch64_macho.cyr -> axis 3 RED. The printed meter per driver is
# capacity_spawn_argv.sh M1-M4 and the cross-OS legs' CAP rows (ecb, ach, pi).
# 6.8.8 — THE FIXUP TABLE'S TWO CAPS. It grows to 67,108,864 entries on every native target since 6.2.0, and is 1,048,576 on cx, whose
# table is fixed. The meter and the 85 % warning measured against 1,048,576 everywhere (`cyrius capacity --check` failed a program at 2 %
# of its table), and `&f`, a closure, a dyn and an async fn refused a program there that a call let pass. This gate read its cap off one of
# those stale checks, so it was green. `_fixup_max` says both now; axis 4 runs a program past the old cap.
# mutant: meter_shows_the_first_size src/common/util.cyr _capacity_stats "PRNUM(_fixup_max());" => "PRNUM(1048576);" -> "axis 1"
# mutant: warned_against_the_first_size src/common/util.cyr _capacity_warnings "if (GFCNT(S) * 100 / _fixup_max() >= 85) {" => "if (GFCNT(S) * 100 / 1048576 >= 85) {" -> "axis 2"
# mutant: address_refused_at_the_first_size src/frontend/parse/expr/factor.cyr _pf_amp "        _fixup_full(fc);" => "        if (fc >= 1048576) { _ew(\"error: fixups\\n\", 14); _die(1); }" -> "axis 4"
# mutant: cx_table_never_full src/common/util.cyr _fixup_full "    _die(1);\n" => "" -> "axis 1: _fixup_full"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
fail() { echo "FAIL: capacity_meter_denominators: $1"; exit 1; }
num() { grep -oE "$2" "$ROOT/$1" | grep -oE '[0-9]+' | tail -1; }

# ── the caps as ENFORCED, each read from the site that raises the hard error ────────
CAP_FN=$(num      src/frontend/parse/fn/table.cyr  'if \(nc > [0-9]+\)')
GUARD_ID=$(num    src/frontend/lex/lex.cyr       'if \(npos >= [0-9]+\)')
CAP_VAR=$(num     src/common/util.cyr        'if \(_var_cap \* 2 > [0-9]+\)')
fnbody() { awk -v h="fn $1(" 'index($0, h) == 1 { f = 1 } f { print } f && /^}/ { exit }' "$ROOT/src/common/util.cyr"; }
CAP_FIX=$(fnbody _fixup_max | sed -n 's/^    return \([0-9]*\);$/\1/p')                     # the native targets'
CAP_FIXCX=$(fnbody _fixup_max | sed -n 's/^    if (_fixup_cap == 0) { return \([0-9]*\); }$/\1/p')   # cx's
CAP_STR=$(num     src/common/util.cyr        '^var _STR_MAX = [0-9]+;')
# ⚠ NOT via num(): `_capacity_warnings(S, 67108864, 1)` contains TWO numbers and num()'s
# `tail -1` picks the trailing `1`, silently deriving a cap of 1. Take the first argument.
CAP_CODE=$(grep -oE '_capacity_warnings\(S, [0-9]+, 1\)' "$ROOT/src/main.cyr" \
           | sed -E 's/.*\(S, ([0-9]+), 1\)/\1/' | head -1)
# The identifier GUARD trips 272 bytes early (LEXID inner-loop slack), so the reportable
# pool size is guard + 272. Derived, not transcribed.
CAP_ID=$(( GUARD_ID + 272 ))

for pair in "fn:$CAP_FN" "id:$CAP_ID" "var:$CAP_VAR" "fix:$CAP_FIX" "fixcx:$CAP_FIXCX" "str:$CAP_STR" "code:$CAP_CODE"; do
    v=${pair#*:}
    [ -n "$v" ] && [ "$v" -gt 0 ] 2>/dev/null \
        || fail "could not derive the ${pair%%:*} cap from its enforcement site — the gate is blind, not the meter correct"
done

# ── axis 1: the meter's printed denominators ───────────────────────────────────────
# Extracted positionally from the meter, in the order it prints them. 6.7.20: the meter is ONE
# fn, `_capacity_stats` (src/common/util.cyr), which every driver reaches through
# `_capacity_warnings`; until then it was an inline block in src/main.cyr and src/main_win.cyr
# only. Four table denominators are literals; fixup_table prints `_fixup_max()` (6.8.8), which its two refusals
# compare with, and code_size the caller's own code-region cap (`PRNUM(codebuf_cap)`), checked here as the shape and in
# axis 3 as every driver's value.
# ⚠ Anchored on the emitted STRING LITERALS (`" / N\n"`), not on a sed line-range: a comment
# in this very block mentioned 67108864 while explaining the v6.4.73 fix, and a range ending at
# /67108864/ stopped on the COMMENT and silently dropped the real code_size denominator. (It did
# exactly that on this gate's first run — reporting 5 of 6.)
MBODY=$(awk '/^fn _capacity_stats\(/{f=1} f{print} f && /^}/{exit}' "$ROOT/src/common/util.cyr")
[ -n "$MBODY" ] || fail "axis 1: no fn _capacity_stats in src/common/util.cyr — the meter moved and this gate can no longer read it"
STATS=$(printf '%s\n' "$MBODY" | grep -oE '"[[:space:]]/[[:space:]][0-9]+' | grep -oE '[0-9]+' | head -6)
set -- $STATS
[ "$#" -eq 3 ] || fail "axis 1: expected 3 literal denominators in _capacity_stats, found $# — the meter changed shape and this gate can no longer read it"
M_FN=$1; M_ID=$2; M_VAR=$3; M_STR=
if printf '%s\n' "$MBODY" | grep -A1 'string_data:' | grep -q 'PRNUM(_STR_MAX);'; then M_STR=$CAP_STR; fi
printf '%s\n' "$MBODY" | grep -A1 'fixup_table:' | grep -q 'PRNUM(_fixup_max());' \
    || fail "axis 1: _capacity_stats does not print fixup_table against _fixup_max()"
fnbody _fixup_grow | grep -qF 'if (nc > _fixup_max()) {' || fail "axis 1: _fixup_grow does not refuse past _fixup_max()"
FULL=$(fnbody _fixup_full | tr -d '\n')
case $FULL in *'|| fc < _fixup_max()) { return 0; }'*"fixup table full ($CAP_FIXCX)"*'_die(1);'*) ;;
    *) fail "axis 1: _fixup_full does not refuse cx's table at _fixup_max(), $CAP_FIXCX" ;; esac
n=$(grep -rn 'fixup table full (' "$ROOT/src" --include=*.cyr | grep -c '_ew(' || true)
[ "$n" = 1 ] || fail "axis 1: $n places refuse a full fixup table, want _fixup_full alone"
printf '%s\n' "$MBODY" | grep -A1 'code_size:' | grep -q 'PRNUM(codebuf_cap)' \
    || fail "axis 1: _capacity_stats does not print code_size against its codebuf_cap argument"
M_CODE=$CAP_CODE

chk() {  # chk <label> <meter> <enforced>
    [ "$2" = "$3" ] || fail "axis 1: the meter prints $1 against $2 but the enforced cap is $3 — users are shown a percentage computed from the wrong denominator"
}
chk fn_table    "$M_FN"   "$CAP_FN"
chk identifiers "$M_ID"   "$CAP_ID"
chk var_table   "$M_VAR"  "$CAP_VAR"
chk string_data "$M_STR"  "$CAP_STR"
chk code_size   "$M_CODE" "$CAP_CODE"

# ── axis 2: _capacity_warnings must agree with the meter ───────────────────────────
# Two independent hand-maintained copies of the same six facts. They DID disagree at 6.5.40 —
# the warning had been updated to the new pool and the meter had not — so a build could warn
# "identifier buffer at 87%" while the meter serenely reported 2%.
W=$(grep -oE 'GFNC\(S\) \* 100 / [0-9]+|GNPOS\(S\) \* 100 / [0-9]+|GVCNT\(S\) \* 100 / [0-9]+' "$ROOT/src/common/util.cyr" \
     | grep -oE '[0-9]+$' | awk '!seen[NR%2]++ || 1' | awk 'NR%2==1')
set -- $W
[ "$(fnbody _capacity_warnings | grep -c 'GSPOS(S) \* 100 / _STR_MAX')" = 2 ] || fail "axis 2: _capacity_warnings does not measure string_data against _STR_MAX"
[ "$#" -ge 3 ] || fail "axis 2: expected 3 _capacity_warnings denominators, found $#"
[ "$(fnbody _capacity_warnings | grep -c 'GFCNT(S) \* 100 / _fixup_max()')" = 2 ] || fail "axis 2: _capacity_warnings does not measure fixup_table against _fixup_max()"
chkw() { [ "$2" = "$3" ] || fail "axis 2: _capacity_warnings uses $2 for $1 but the meter prints $3 — the two user-facing numbers disagree"; }
chkw fn_table    "$1" "$M_FN"
chkw identifiers "$2" "$M_ID"
chkw var_table   "$3" "$M_VAR"

# ── axis 3: ONE meter, reached by every driver ─────────────────────────────────────
# No driver carries its own "cyrius stats:" block (a second copy is how the denominators drifted
# and how five drivers had no meter at all), every driver calls `_capacity_warnings` (which runs
# the meter), and every native driver passes the same 64 MiB code cap.
for drv in "$ROOT"/src/main.cyr "$ROOT"/src/main_*.cyr; do
    b=${drv#"$ROOT"/}
    if grep -q '"cyrius stats:' "$drv"; then fail "axis 3: $b prints its own capacity meter — it must call _capacity_warnings"; fi
    grep -qE '^[[:space:]]*_capacity_warnings\(S, ' "$drv" || fail "axis 3: $b never calls _capacity_warnings — CYRIUS_STATS=1 prints nothing there"
    case "$b" in
        src/main_cx.cyr) ;;
        *) grep -qE "^[[:space:]]*_capacity_warnings\(S, $CAP_CODE, 1\)" "$drv" \
               || fail "axis 3: $b passes a code cap other than $CAP_CODE" ;;
    esac
done
[ "$(grep -c '"cyrius stats:' "$ROOT/src/common/util.cyr")" = 1 ] || fail "axis 3: src/common/util.cyr does not hold exactly one meter"

# ── axis 4: a program past the fixup table's first size (6.8.8) ────────────────────────
# 1,060,000 reads of a global, a fixup each, and behind them the address of a fn, a closure with a capture and one without, a dyn and an
# async fn: each refused the program. What it prints is the meter's line, and what it gives is 3+1 + 2+1 + 2+5 + 9 + 4 = 27.
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || fail "axis 4: no compiler at $CC"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: capacity_meter_denominators: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
awk 'BEGIN {
    print "include \"lib/alloc.cyr\"\ninclude \"lib/fnptr.cyr\"\ninclude \"lib/syscalls.cyr\"\ninclude \"lib/async.cyr\""
    print "struct P { a: i64; }\ntrait Tr { fn t(self): i64; }\nimpl Tr for P { fn t(self): i64 { return self.a; } }\nvar g = 1;"
    n = 0
    while (n < 1060000) {
        printf "fn r%d(): i64 { var s = 0;\n", n
        for (l = 0; l < 10; l++) { printf "s = s + g"; for (j = 0; j < 1000; j++) { printf "+g"; n++ } print ";" }
        print "return s; }"
    }
    print "async fn job(x): i64 { return x + 1; }\nfn f(x): i64 { return x + 1; }"
    print "fn m(): i64 { var k = 5; var o = P { 9 }; var p = &f; var c = |x| x + 1; var e = |x| x + k; var d: dyn Tr = &o; var u = job(3);"
    print "return callptr(p, 3) + callptr(c, 2) + fncall1(e, 2) + d.t() + future_force(u); }\nalloc_init();\nsyscall(60, m());"
}' > "$T/big.cyr"
( cd "$ROOT" && CYRIUS_ASYNC=1 CYRIUS_STATS=1 "$CC" < "$T/big.cyr" > "$T/big" 2> "$T/big.err" ) || fail "axis 4: refused: $(grep '^error' "$T/big.err" | head -2 | tr '\n' ' ')"
used=$(sed -n "s|^  fixup_table: \([0-9]*\) / $CAP_FIX\$|\1|p" "$T/big.err")
[ -n "$used" ] && [ "$used" -gt "$CAP_FIXCX" ] || fail "axis 4: want over $CAP_FIXCX of $CAP_FIX fixups: $(grep 'fixup_table' "$T/big.err")"
chmod +x "$T/big"; rc=0; "$T/big" || rc=$?
[ "$rc" = 27 ] || fail "axis 4: the program ends $rc, want 27"
( cd "$ROOT" && "$CC" < src/main_cx.cyr > "$T/cx" 2> /dev/null ) && chmod +x "$T/cx" || fail "axis 4: src/main_cx.cyr does not build"
echo 'syscall(60, 0);' | CYRIUS_STATS=1 "$T/cx" 2>&1 > /dev/null | grep -q "^  fixup_table: 0 / $CAP_FIXCX\$" || fail "axis 4: cx does not measure against its fixed table, $CAP_FIXCX"

echo "PASS: capacity_meter_denominators (all 6 meter denominators equal the enforced caps: fn=$CAP_FN id=$CAP_ID var=$CAP_VAR fix=$CAP_FIX (cx $CAP_FIXCX) str=$CAP_STR code=$CAP_CODE; one meter, every driver reaches it; $used fixups in one program)"
