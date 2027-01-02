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
# 6.7.20 — ONE METER, EVERY DRIVER. The meter was an inline block in src/main.cyr and src/main_win.cyr only, so the
# aarch64, Mach-O and cx compilers printed nothing under CYRIUS_STATS=1 and `cyrius capacity` there said "no stats output
# from compiler". Axis 3 refuses a driver with its own "cyrius stats:" block, a driver that never calls
# `_capacity_warnings`, and a native driver passing another code cap. The printed meter per driver is
# capacity_spawn_argv.sh M1-M4 and the cross-OS legs' CAP rows (ecb, ach, pi).
# 6.8.9 — EVERY LIMIT, AND ONE LIST. A program was refused for its source, its tokens, its enums or its structs, and neither the meter nor
# a warning had said that it was near (issue 2026-12-31-a-program-built-from-many-libraries-reaches-the-24-mib-source-limit).
# `_cap_rows` (src/common/util.cyr) is the one list of both now. Axis 1 holds each row's cap to the question that refuses
# the program, and the number in that refusal's words to the cap; axis 2 compiles a program at 84 % of each, which is
# silent, and one at 86 %, which is warned, and reads both from the meter.
# 6.8.8 — THE FIXUP TABLE'S TWO CAPS. It grows to 67,108,864 entries on every native target since 6.2.0, and is 1,048,576 on cx, whose
# table is fixed. The meter and the 85 % warning measured against 1,048,576 everywhere (`cyrius capacity --check` failed a program at 2 %
# of its table), and `&f`, a closure, a dyn and an async fn refused a program there that a call let pass. This gate read its cap off one of
# those stale checks, so it was green. `_fixup_max` says both now; axis 4 runs a program past the old cap.
# mutant: measured_against_the_first_size src/common/util.cyr _cap_rows "GFCNT(S), _fixup_max());" => "GFCNT(S), 1048576);" -> "axis 1: fixup_table"
# mutant: a_cap_of_its_own src/common/util.cyr _cap_rows "GENUMC(S), _ENUM_MAX);" => "GENUMC(S), 8190);" -> "axis 1: enums"
# mutant: words_left_behind src/frontend/parse/types/struct.cyr REGSTRUCT "(max 2047)" => "(max 1024)" -> "axis 1: structs"
# mutant: row_left_out src/common/util.cyr _cap_rows "    _cap_row(\"consts\", _cst_n, _CONST_MAX);\n" => "" -> "axis 1: consts"
# mutant: warned_too_late src/common/util.cyr _cap_row "if (used * 100 / cap < 85) { return 0; }" => "if (used * 100 / cap < 90) { return 0; }" -> "axis 2"
# mutant: entry_not_counted src/common/util.cyr _cap_rows "    if (_src_entry > n) { n = _src_entry; }\n" => "" -> "axis 2: source"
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
# ⚠ NOT via num(): `_capacity_warnings(S, 67108864, 1)` contains TWO numbers and num()'s
# `tail -1` picks the trailing `1`, silently deriving a cap of 1. Take the first argument.
CAP_CODE=$(grep -oE '_capacity_warnings\(S, [0-9]+, 1\)' "$ROOT/src/main.cyr" \
           | sed -E 's/.*\(S, ([0-9]+), 1\)/\1/' | head -1)
# The identifier GUARD trips 272 bytes early (LEXID inner-loop slack), so the reportable
# pool size is guard + 272. Derived, not transcribed.
CAP_ID=$(( GUARD_ID + 272 ))

for pair in "fn:$CAP_FN" "id:$CAP_ID" "var:$CAP_VAR" "fix:$CAP_FIX" "fixcx:$CAP_FIXCX" "code:$CAP_CODE"; do
    v=${pair#*:}
    [ -n "$v" ] && [ "$v" -gt 0 ] 2>/dev/null \
        || fail "could not derive the ${pair%%:*} cap from its enforcement site — the gate is blind, not the meter correct"
done

# ── axis 1: each row's cap is the one that refuses ─────────────────────────────────
ROWS=$(fnbody _cap_rows | sed -n 's/^    _cap_row("\([a-z_]*\)", \(.*\), \([^,]*\));.*$/\1|\3/p')
want=""
# row <name> <cap> <file> <the question that refuses> [<the refusal's number, in a pattern with N for it>]
row() {
    want="$want $1"
    got=$(printf '%s\n' "$ROWS" | sed -n "s/^$1|//p")
    [ "$got" = "$2" ] || fail "axis 1: $1 is measured against '${got:-nothing}', and '$2' refuses the program"
    grep -qF "$4" "$ROOT/$3" || fail "axis 1: $1: no '$4' in $3: the gate is blind, not the meter right"
    [ -n "${5:-}" ] || return 0
    v=$(sed -n "s/^var $2 = \([0-9]*\);.*/\1/p" "$ROOT/src/common/util.cyr")
    grep -qF "$(echo "$5" | sed "s/N/${v:-?}/")" "$ROOT/$3" || fail "axis 1: $1: the refusal in $3 does not say '$5' with N = ${v:-?}"
}
row fn_table "$CAP_FN" src/frontend/parse/fn/table.cyr "if (nc > $CAP_FN)"
row identifiers "$CAP_ID" src/frontend/lex/lex.cyr "if (npos >= $GUARD_ID)"
row var_table "$CAP_VAR" src/common/util.cyr "if (_var_cap * 2 > $CAP_VAR)"
row fixup_table "_fixup_max()" src/common/util.cyr "if (nc > _fixup_max()) {"
row string_data _STR_MAX src/frontend/lex/lex.cyr "if (spos >= _STR_MAX) { _str_over(); }"
row source _SRC_CAP src/common/util.cyr "if (n > _SRC_CAP) { _src_over(n); }"
row tokens _TOK_MAX src/common/util.cyr "if (n > _TOK_MAX) { return 0; }"
row names _NAME_MAX src/frontend/lex/lex.cyr "if (ec >= _NAME_MAX) {" "table full (N entries)"
row enums _ENUM_MAX src/common/util.cyr "if (v > _ENUM_MAX) {"
row structs _STRUCT_MAX src/frontend/parse/types/struct.cyr "if (sc >= _STRUCT_MAX) {" "definitions (max N)"
row struct_fields _FIELD_MAX src/frontend/parse/types/struct.cyr "if (ent >= _FIELD_MAX) { ERR_MSG" "exhausted (N max)"
row consts _CONST_MAX src/frontend/parse/fn/const_eval.cyr "if (_cst_n >= _CONST_MAX) {" "consts (max N)"
row traits _TRAIT_MAX src/frontend/parse/fn/traits.cyr "if (_tr_n >= _TRAIT_MAX) {" "traits (max N)"
row trait_methods _TRAIT_FN_MAX src/frontend/parse/fn/traits.cyr "if (_trm_n >= _TRAIT_FN_MAX) {" "trait methods (max N)"
row impls _IMPL_MAX src/frontend/parse/fn/traits.cyr "if (_ti_n >= _IMPL_MAX) {" "impl blocks (max N)"
row impl_methods _IMPL_FN_MAX src/frontend/parse/fn/traits.cyr "if (_tim_n >= _IMPL_FN_MAX) {" "impl methods (max N)"
row bounded_calls _BCALL_MAX src/frontend/parse/fn/traits.cyr "if (_bs_n >= _BCALL_MAX) {" "method calls (max N)"
row double_pointers _PP_MAX src/frontend/parse/types/ptr.cyr "if (_pp_n >= _PP_MAX) {" "pointee types (max N)"
have=" $(printf '%s\n' "$ROWS" | sed 's/|.*//' | tr '\n' ' ')"
[ "$have" = "$want " ] || fail "axis 1: the rows are$have and this gate knows$want"
FULL=$(fnbody _fixup_full | tr -d '\n')
case $FULL in *'|| fc < _fixup_max()) { return 0; }'*"fixup table full ($CAP_FIXCX)"*'_die(1);'*) ;;
    *) fail "axis 1: _fixup_full does not refuse cx's table at _fixup_max(), $CAP_FIXCX" ;; esac
n=$(grep -rn 'fixup table full (' "$ROOT/src" --include=*.cyr | grep -c '_ew(' || true)
[ "$n" = 1 ] || fail "axis 1: $n places refuse a full fixup table, want _fixup_full alone"
fnbody _capacity_warnings | grep -qF '_cap_row("code_size", GCP(S), codebuf_cap);' || fail "axis 1: code_size is not measured against the caller's own code cap"

# ── axis 2: 84 % is silent, 86 % is warned ─────────────────────────────────────────
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || fail "axis 2: no compiler at $CC"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: capacity_meter_denominators: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
# near <row> <cap> <what n of them are, in awk>: the two programs, a quarter of a percent over 84 and over 86
NEAR=0
near() {
    for p in 84 86; do
        awk -v n=$(($2 * p / 100 + $2 / 400)) "BEGIN { $3 }" > "$T/n.cyr"; echo 'syscall(60, 42);' >> "$T/n.cyr"
        for st in 0 1; do
            rc=0; ( cd "$ROOT" && if [ "$st" = 1 ]; then export CYRIUS_STATS=1; fi; "$CC" < "$T/n.cyr" > /dev/null 2> "$T/n$st" ) || rc=$?
            [ "$rc" = 0 ] || fail "axis 2: $1: the program at $p % does not compile: $(grep -m1 '^error' "$T/n$st")"
        done
        u=$(sed -n "s|^  $1: *\([0-9]*\) / $2\$|\1|p" "$T/n1")
        [ -n "$u" ] && [ $((u * 100 / $2)) = "$p" ] || fail "axis 2: $1: the meter reads '$(grep "^  $1:" "$T/n1")' for $p % of $2"
        w=$(grep "^warning: $1 at " "$T/n0" || true)
        if [ "$p" = 84 ]; then [ -z "$w" ] || fail "axis 2: $1: warned at 84 %: $w"
        else [ "$w" = "warning: $1 at 86% ($u/$2): a program that has more than that is refused" ] || fail "axis 2: $1: at 86 % '$w'"; fi
    done
    NEAR=$((NEAR + 1))
}
val() { sed -n "s/^var $1 = \([0-9]*\);.*/\1/p" "$ROOT/src/common/util.cyr"; }
near string_data "$(val _STR_MAX)" 'print "var x = 0;"; for (i = 0; n > 0; i++) { k = n < 4096 ? n : 4096; if (k > 8) printf "x = load8(\"%s\");\n", sprintf("%0" (k - 1) "d", i); n -= k }'
near identifiers "$CAP_ID" 'for (i = 0; n > 0; i++) { k = n < 4096 ? n : 4096; if (k > 12) printf "var v%s = 0;\n", sprintf("%0" (k - 2) "d", i); n -= k }'
near source "$(val _SRC_CAP)" 's = sprintf("%1011s", ""); for (n = n - 4000; n > 0; n -= 1024) print "syscall(39);" s'
# ... and of an entry whose text is half gone once it is preprocessed: the limit holds for it as it is read
near source "$(val _SRC_CAP)" 's = sprintf("%1011s", ""); print "#ifdef NOT_HERE"; for (n = n - 4000; n > 0; n -= 1024) print "syscall(39);" s; print "#endif"'
near tokens "$(val _TOK_MAX)" 'printf "const K = 0"; for (i = 0; i < n / 2; i++) printf "+1"; print ";"'
near names "$(val _NAME_MAX)" 'printf "enum E {"; for (i = 0; i < n; i++) printf " V%d;", i; print " }"'
near enums "$(val _ENUM_MAX)" 'for (i = 0; i <= n; i++) printf "enum E%d { V%d_A; }\n", i, i'
near structs "$(val _STRUCT_MAX)" 'for (i = 0; i <= n; i++) printf "struct S%d { a; }\n", i'
near struct_fields "$(val _FIELD_MAX)" 'for (i = 0; i <= n; i++) { if (i % 64 == 0) printf "struct S%d {", i; printf " f%d;", i; if (i % 64 == 63 || i == n) print " }" }'
near consts "$(val _CONST_MAX)" 'for (i = 0; i <= n; i++) printf "const C%d = %d;\n", i, i'
near traits "$(val _TRAIT_MAX)" 'for (i = 0; i <= n; i++) printf "trait T%d { fn t(self): i64; }\n", i'
near trait_methods "$(val _TRAIT_FN_MAX)" 'for (i = 0; i <= n; i++) { if (i % 32 == 0) printf "trait T%d {", i; printf " fn t%d(self): i64;", i; if (i % 32 == 31 || i == n) print " }" }'
M='print "trait T { fn t(self): i64; }"; for (i = 0; i < 128; i++) printf "trait T%d { fn t(self): i64; }\n", i; for (i = 0; i < 64; i++) printf "struct S%d { a: i64; }\n", i;'
near impls "$(val _IMPL_MAX)" "$M"' for (i = 0; i <= n; i++) printf "impl T%d for S%d { fn t(self): i64 { return %d; } }\n", i / 64, i % 64, i'
near impl_methods "$(val _IMPL_FN_MAX)" 'for (i = 0; i <= n; i++) { if (i % 32 == 0) printf "struct S%d { a: i64; }\nimpl S%d {", i, i; printf " fn t%d(self): i64 { return 0; }", i; if (i % 32 == 31 || i == n) print " }" }'
near bounded_calls "$(val _BCALL_MAX)" 'print "trait T { fn t(self): i64; }"; for (i = 0; i <= n; i++) { if (i % 16 == 0) printf "fn g%d<X: T>(x: X): i64 { var s = 0;", i; printf " s = s + x.t();"; if (i % 16 == 15 || i == n) print " return s; }" }'
near double_pointers "$(val _PP_MAX)" 'for (i = 0; i < 1024; i++) { printf "struct S%d { a; b; }\n", i; st = "*"; for (d = 2; d <= 17; d++) { st = st "*"; if (c++ <= n) printf "fn f%d_%d(p: %sS%d): i64 { return 0; }\n", i, d, st, i } }'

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

echo "PASS: capacity_meter_denominators (the 19 tables are measured against the caps that refuse: fn=$CAP_FN id=$CAP_ID var=$CAP_VAR fix=$CAP_FIX (cx $CAP_FIXCX) code=$CAP_CODE and the named ones; $NEAR programs silent at 84 % and warned at 86 %; one meter, every driver reaches it; $used fixups in one program)"
