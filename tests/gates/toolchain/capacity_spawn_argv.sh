#!/bin/sh
# 6.7.20 (refactor cbt-capacity-argv-spawn) — `cyrius capacity` runs the compiler by its path,
# whatever characters the path holds.
#
# THE BUG. The POSIX child of cmd_capacity (cbt/commands/capacity.cyr) exec'd
# `/bin/sh -c "CYRIUS_STATS=1 <cc>"` with the compiler path interpolated UNQUOTED, so a toolchain
# home with a space in it (`/Users/Jane Doe/.cyrius`) split the command — `/bin/sh: line 1:
# <...>/home: No such file or directory`, then `error: compile failed — no capacity numbers to
# report` — and a quote or `;` in it was parsed as shell. Every other compiler spawn in the CLI
# passes an argv. Now the child execs the compiler directly with CYRIUS_STATS=1 put FIRST in its
# environment by `_cc_child_envp` (an inherited CYRIUS_STATS entry dropped), as compile() does.
#
# THE CHECK. The tree's CLI and compiler in a throwaway home; `cyrius capacity m.cyr` must print
# the stats block (rc 0, an `fn_table:` line):
#   C0  a home with no special characters (the premise)
#   C1  CYRIUS_HOME with a space in it (the scout's repro)
#   C2  CYRIUS_HOME holding a quote, a `;` and a `$` (the same unquoted interpolation)
#   C3  CYRIUS_STATS=0 inherited: the injected CYRIUS_STATS=1 still reaches the compiler
#   C4  --check over the spaced home: "ok (all caps under 85%)", rc 0
#   C5  (6.8.6) CYRIUS_DCE=1 inherited and `[build] dce = true`: the numbers are those of a compile without it; W2 the
#       same on PE. (The meter read what was left once the dead code had gone: string_data 0; D below is the compiler's half.)
#   C6  (6.8.6) a program with a reachable undefined fn: the meter has printed before the compiler refuses it, and
#       capacity, --check and --json exit 1 all the same, with no table in the JSON and no "ok"
#   C7  (6.8.6) CYRIUS_DCE=1 inherited, a dead fn and a dead 200,000-byte global: capacity and --check say how many bytes
#       are dead and give no advice on CYRIUS_DCE=1. The compiler's lines end with "set CYRIUS_DCE=1 to eliminate" and
#       "CYRIUS_DCE=1 drops them", and this verb always compiles with it off; W3 the same on PE
#   C8  (6.8.6) a warning that shows its source line, `.. + 900 / 3`, and a dead global: --check is "ok" and --json is
#       the tables of the meter. Both took any line of the output that begins with two spaces: --check failed on "1 table(s)
#       at >=85%" for that division, and --json printed the source line, a line feed inside a string, and a table "hint"
#   M   the meter (CYRIUS_STATS=1) on every other driver this host runs (tests/gates/drivers.inc; the
#       code cap is 64 MiB, main_cx.cyr's 4 MiB): a named SKIP for one whose emulator is missing. 6.7.20 moved the meter into one fn (`_cap_rows` since 6.8.9, src/common/util.cyr); the
#       aarch64, Mach-O and cx compilers printed none. The Mach-O drivers run only on a Mac: the
#       cross-OS legs' CAP rows (ecb, ach; pi for the native aarch64 one).
#   D   (6.8.6) the same compilers with CYRIUS_DCE=1: the numbers of a compile without it, and "warning: string_data at N%"
#       is said both ways. The meter ran after FIXUP, which takes the dead code and its literals out, so a build with the
#       flag was never warned: 86% of the literal table was 0. It runs before FIXUP in each driver now.
#   W1  (wine; a named SKIP without it) cyrius.exe capacity over a spaced CYRIUS_HOME — the PE
#       arm (`_win_capacity_spawn`, cmd.exe with the path quoted)
#
# MUTATION LEDGER (2026-12-12, 6.7.20; CAP_CLI=<a CLI> runs the rows against a prebuilt CLI):
#   the CLI built from 29899ef7d's cbt/ (the sh -c spawn)       -> C1, C2, C4 RED; C0, C3 GREEN
#   the argv spawn passing `_envp` (CYRIUS_STATS not injected)   -> C0-C4 RED (no stats block)
#   `_cc_child_envp(inj, 0)` -> `_cc_child_envp(vec_new(), 0)`   -> the same: C0-C4 RED
#   src/ at 94fe172dd (the meter inline in main.cyr / main_win.cyr) -> M RED on main_aarch64, _native and cx; GREEN on main_win
#
# mutant: meter_after_fixup src/main.cyr - "_capacity_warnings(S, 67108864, 1);\nFIXUP(S);\n" => "FIXUP(S);\n_capacity_warnings(S, 67108864, 1);\n" -> "D   main.cyr"
# mutant: meter_after_fixup_rv src/main_riscv64.cyr - "_capacity_warnings(S, 67108864, 1);\nFIXUP(S);\n" => "FIXUP(S);\n_capacity_warnings(S, 67108864, 1);\n" -> "D   main_riscv64.cyr"
# mutant: meter_after_fixup_macho src/main_x86_macho.cyr - "_capacity_warnings(S, 67108864, 1);\nFIXUP(S);\n" => "FIXUP(S);\n_capacity_warnings(S, 67108864, 1);\n" -> "D   order"
# mutant: advice_passed_on cbt/commands/capacity.cyr _cap_show "if (at > 0) {" => "if (at > n) {" -> "C7"
# mutant: advice_of_the_hint cbt/commands/capacity.cyr _cap_advice "memeq(ln, \"  hint: \", 8) == 1" => "memeq(ln, \"  hint: \", 8) == 2" -> "C7"
# mutant: hint_a_table cbt/commands/capacity.cyr _cap_table "    if (i + 3 >= n || memeq(b + i, \" / \", 3) == 0) { return 0; }\n    i = i + 3;\n" => "    while (i < n && (load8(b + i) < 48 || load8(b + i) > 57)) { i = i + 1; }\n" -> "C8"
# mutant: failed_compile_counts cbt/commands/capacity.cyr cmd_capacity "if (cap_failed == 1) {" => "if (cap_failed == 2) {" -> "C6"
# Exit 77 = could not run (the compiler is missing).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
NAME=capacity_spawn_argv

[ -x "$CC" ] || { echo "SKIP: $NAME — $CC missing"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# W1's PRIVATE wine prefix under $T (never ~/.wine), torn down with its server dir on exit.
trap '_wine_down "$T/wine"; rm -rf "$T"' EXIT
VER=$(tr -d '[:space:]' < "$ROOT/VERSION")

H0="$T/home"
mkdir -p "$H0/bin" "$T/h"
cp "$CC" "$H0/bin/cycc" && chmod +x "$H0/bin/cycc"
if [ -n "${CAP_CLI:-}" ]; then
    cp "$CAP_CLI" "$H0/bin/cyrius"
elif ! ( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$H0/bin/cyrius" 2> "$T/cli.err" ); then
    echo "FAIL: $NAME — could not build the tree CLI"; sed -n '1,5p' "$T/cli.err"; exit 1
fi
chmod +x "$H0/bin/cyrius"
H1="$T/home sp"
H2="$T/q'h;\$x y"
cp -R "$H0" "$H1"
cp -R "$H0" "$H2"

P="$T/proj"; mkdir -p "$P"
printf '[package]\nname = "capargv"\nversion = "0.1.0"\ncyrius = "%s"\n' "$VER" > "$P/cyrius.cyml"
printf 'fn f(): i64 { return 7; }\nvar r = f();\n' > "$P/m.cyr"

fails=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
# cap <home> <out> [VAR=value...] [-- capacity args] — prints the rc
cap() {
    _h=$1; _o=$2; shift 2
    _rc=0
    ( cd "$P" && env -i PATH=/usr/bin:/bin HOME="$T/h" CYRIUS_HOME="$_h" CYRIUS_RESOLVED=1 \
        TMPDIR="${TMPDIR:-/tmp}" "$@" ) > "$_o" 2>&1 || _rc=$?
    echo "$_rc"
}
stats() { [ "$1" = 0 ] && grep -q '^  fn_table: ' "$2"; }

rc=$(cap "$H0" "$T/c0.out" "$H0/bin/cyrius" capacity m.cyr)
if stats "$rc" "$T/c0.out"; then ok "C0  a plain home: the stats block"
else bad "C0  a plain home: rc $rc: $(head -2 "$T/c0.out" | tr '\n' ' ')"; fi
rc=$(cap "$H1" "$T/c1.out" "$H1/bin/cyrius" capacity m.cyr)
if stats "$rc" "$T/c1.out"; then ok "C1  CYRIUS_HOME with a space: the stats block"
else bad "C1  CYRIUS_HOME with a space: rc $rc: $(head -2 "$T/c1.out" | tr '\n' ' ')"; fi
rc=$(cap "$H2" "$T/c2.out" "$H2/bin/cyrius" capacity m.cyr)
if stats "$rc" "$T/c2.out"; then ok "C2  CYRIUS_HOME holding ' ; \$ and a space: the stats block"
else bad "C2  CYRIUS_HOME holding ' ; \$: rc $rc: $(head -2 "$T/c2.out" | tr '\n' ' ')"; fi
rc=$(cap "$H0" "$T/c3.out" CYRIUS_STATS=0 "$H0/bin/cyrius" capacity m.cyr)
if stats "$rc" "$T/c3.out"; then ok "C3  CYRIUS_STATS=0 inherited: the injected CYRIUS_STATS=1 still reaches the compiler"
else bad "C3  CYRIUS_STATS=0 inherited: rc $rc: $(head -2 "$T/c3.out" | tr '\n' ' ')"; fi
rc=$(cap "$H1" "$T/c4.out" "$H1/bin/cyrius" capacity --check m.cyr)
if [ "$rc" = 0 ] && grep -q 'cyrius capacity --check: ok (all caps under 85%)' "$T/c4.out"; then
    ok "C4  --check over the spaced home: ok, rc 0"
else bad "C4  --check over the spaced home: rc $rc: $(tail -2 "$T/c4.out" | tr '\n' ' ')"; fi

# C5: a program that is nearly all dead code
mkdir "$T/dead"; cp "$P/cyrius.cyml" "$T/dead/cyrius.cyml"; printf '\n[build]\ndce = true\n' >> "$T/dead/cyrius.cyml"
{ echo 'var r = 0;'; i=0; while [ "$i" -lt 40 ]; do echo "fn d$i(): i64 { return load8(\"literal number $i of a fn nothing calls\"); }"; i=$((i + 1)); done; } > "$T/dead/m.cyr"
nums() { tr -d '\r' < "$1" | awk '/^  (string_data|code_size): / { $1 = $1; printf "%s ", $0 }'; }
P0=$P; P="$T/dead"
sed -i.b 's/^dce = true$/dce = false/' "$P/cyrius.cyml"; rc=$(cap "$H0" "$T/c5a.out" "$H0/bin/cyrius" capacity m.cyr); mv "$P/cyrius.cyml.b" "$P/cyrius.cyml"
rc2=$(cap "$H0" "$T/c5b.out" CYRIUS_DCE=1 "$H0/bin/cyrius" capacity m.cyr)
P=$P0; want5=$(nums "$T/c5a.out")
sd=$(printf '%s' "$want5" | sed -n 's/.*string_data: \([0-9]*\) .*/\1/p')
if [ "$rc/$rc2" = 0/0 ] && [ "${sd:-0}" -gt 1000 ] && [ "$(nums "$T/c5b.out")" = "$want5" ]; then ok "C5  CYRIUS_DCE=1 and dce = true: the tables of the whole program ($want5)"
else bad "C5  capacity with CYRIUS_DCE=1 and dce = true: '$(nums "$T/c5b.out")' (rc $rc2), want '$want5' (rc $rc)"; fi

printf 'fn a(): i64 { return nosuch(1); }\nsyscall(60, a());\n' > "$P/undef.cyr"
c6=""
for f in "" --check --json; do
    rc=$(cap "$H0" "$T/c6.out" "$H0/bin/cyrius" capacity $f undef.cyr)
    { [ "$rc" = 1 ] && grep -q '^  fn_table: ' "$T/c6.out" && grep -q 'compile failed — no capacity numbers to report: undef.cyr' "$T/c6.out" \
        && ! grep -q '"used"\|all caps under' "$T/c6.out"; } || c6="$c6 'capacity $f' rc $rc: $(tail -2 "$T/c6.out" | tr '\n' ' ')"
done
if [ -z "$c6" ]; then ok "C6  a program the compiler refuses after the meter: rc 1 for capacity, --check and --json"
else bad "C6  a program the compiler refuses after the meter:$c6"; fi

# C7: what CYRIUS_DCE=1 would do is no advice to a verb that never reads it
{ echo 'fn user(): i64 { var big[200000]; return load8(&big + 5); }'; echo 'syscall(60, 0);'; } > "$P/big.cyr"
said() {   # said <output>: the two lines on dead code as capacity words them, and no line of advice
    tr -d '\r' < "$1" > "$1.l"
    grep -q '^note: 1 unreachable fns ([0-9]* bytes, counted above; CYRIUS_DCE_VERBOSE=1 to list)$' "$1.l" \
        && grep -qx '  hint: 200000 bytes in 1 global(s) no reachable code uses' "$1.l" \
        && ! grep -q 'CYRIUS_DCE=1' "$1.l"
}
c7=""
for f in "" --check; do for d in 0 1; do
    rc=$(cap "$H0" "$T/c7.out" CYRIUS_DCE=$d "$H0/bin/cyrius" capacity $f big.cyr)
    { [ "$rc" = 0 ] && stats "$rc" "$T/c7.out" && said "$T/c7.out"; } || c7="$c7 'CYRIUS_DCE=$d capacity $f' rc $rc: $(grep 'DCE\|hint' "$T/c7.out" | tr '\n' ' ')"
done; done
if [ -z "$c7" ]; then ok "C7  a dead fn and a dead global: counted, and no advice to set CYRIUS_DCE=1"
else bad "C7  a dead fn and a dead global:$c7"; fi

# C8: only the meter's lines are tables
printf 'fn user(): i64 { var big[200000]; return load8(&big + 5) + 900 / 3; }\nsyscall(60, 0);\n' > "$P/line.cyr"
rc=$(cap "$H0" "$T/c8a.out" "$H0/bin/cyrius" capacity --check line.cyr)
rc2=$(cap "$H0" "$T/c8b.out" "$H0/bin/cyrius" capacity --json line.cyr)
printf '{\n' > "$T/c8.want"
for t in $(sed -n 's/^    *_cap_row("\([a-z_]*\)", .*/\1/p' "$ROOT/src/common/util.cyr") fn_name_hash; do echo "  \"$t\": {\"used\": N, \"cap\": N, \"pct\": N},"; done | sed '$s/,$//' >> "$T/c8.want"
echo '}' >> "$T/c8.want"
sed 's/: [0-9][0-9]*/: N/g' "$T/c8b.out" > "$T/c8.got"
if ! grep -q '^    fn user(): i64 .* 900 / 3; }$' "$T/c8a.out"; then bad "C8  the premise: no warning shows the source line: $(head -2 "$T/c8a.out" | tr '\n' ' ')"
elif [ "$rc/$rc2" = 0/0 ] && grep -q 'ok (all caps under 85%)' "$T/c8a.out" && cmp -s "$T/c8.want" "$T/c8.got"; then ok "C8  a warning's source line and a hint are no tables: --check is ok, --json is the meter's tables"
else bad "C8  a warning's source line and a hint: --check rc $rc: $(tail -1 "$T/c8a.out"); --json rc $rc2: $(tr '\n' ' ' < "$T/c8b.out")"; fi

# ── M: the meter itself on every driver this host can run (6.7.20: one list, `_cap_rows` since 6.8.9,
# src/common/util.cyr, reached through `_capacity_warnings`; the aarch64, Mach-O and cx compilers
# printed no meter, so `cyrius capacity` there said "no stats output from compiler"). ──────────
meter() {  # meter <label> <code cap> <compiler...> — CYRIUS_STATS=1 over m.cyr
    _l=$1; _cap=$2; shift 2
    ( cd "$P" && CYRIUS_STATS=1 "$@" < m.cyr > /dev/null 2> "$T/m.err" ) || true
    if grep -q '^cyrius stats:$' "$T/m.err" && grep -q "^  code_size: *[0-9]* / $_cap\$" "$T/m.err" \
       && grep -q '^  fn_name_hash: ' "$T/m.err"; then ok "$_l: the meter, code_size against $_cap"
    else bad "$_l: no meter under CYRIUS_STATS=1: $(head -3 "$T/m.err" | tr '\n' ' ')"; fi
}
# D: a program that is nearly all dead code, its literals 86% of their table
awk 'BEGIN { print "var r = 0;"; for (i = 0; i < 900; i++) { printf "fn d%d(): i64 {\n    var s = 0;\n", i; for (j = 0; j < 20; j++) { printf "    s = s + load8(\"%05d%03d%0392d\");\n", i, j, 0 }; print "    return s;\n}" } }' > "$T/full.cyr"
dead() {   # dead <driver> <compiler...>
    _l=$1; shift
    for _d in 0 1; do
        ( cd "$P" && CYRIUS_DCE=$_d CYRIUS_STATS=1 "$@" < "$T/full.cyr" > /dev/null 2> "$T/d.n$_d" ) || true
        ( cd "$P" && CYRIUS_DCE=$_d "$@" < "$T/full.cyr" > /dev/null 2> "$T/d.w$_d" ) || true
        grep '^warning: string_data at ' "$T/d.w$_d" > "$T/d.s$_d" || true
    done
    if [ -n "$(nums "$T/d.n0")" ] && [ "$(nums "$T/d.n1")" = "$(nums "$T/d.n0")" ] && [ -s "$T/d.s0" ] && cmp -s "$T/d.s0" "$T/d.s1"; then
        ok "D   $_l.cyr: the same numbers and '$(cut -d'(' -f1 < "$T/d.s1")' with CYRIUS_DCE=1"
    else bad "D   $_l.cyr: with CYRIUS_DCE=1 '$(nums "$T/d.n1")', '$(cat "$T/d.s1")'; without '$(nums "$T/d.n0")', '$(cat "$T/d.s0")'"; fi
}
dead main "$CC"
# ... and in the drivers this host cannot run, by their text: the meter stands before FIXUP in each
n=0; late=""
for f in "$ROOT"/src/main*.cyr; do
    grep -q '^FIXUP(S);' "$f" || continue
    m=$(awk '/^_capacity_warnings\(/ { print NR; exit }' "$f"); x=$(awk '/^FIXUP\(S\);/ { print NR; exit }' "$f")
    n=$((n + 1)); { [ -n "$m" ] && [ "$m" -lt "$x" ]; } || late="$late ${f##*/}"
done
if [ "$n" -ge 7 ] && [ -z "$late" ]; then ok "D   order: the meter runs before FIXUP in all $n native drivers"
else bad "D   order: the meter does not run before FIXUP in:$late ($n drivers read, want 7 or more)"; fi
mkdir "$T/cc"
for d in $(drivers here!=none driver!=main); do
    case $(drv "$d" backend) in cx) capn=4194304 ;; *) capn=67108864 ;; esac
    rc=0; drv_cc "$d" "$T/cc" || rc=$?
    case $rc in
        0) meter "M   $d.cyr" "$capn" "$T/cc/$d"; dead "$d" "$T/cc/$d" ;;
        77) echo "  SKIP: M $d.cyr — $DRV_WHY (its meter is the cross-OS legs' CAP row)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)) ;;
        *) bad "M   $DRV_WHY" ;;
    esac
done

# ── W1 (wine): the PE arm over a spaced home ─────────────────────────────────────────────────
if command -v wine > /dev/null 2>&1; then
    WH="$T/w home"
    mkdir -p "$T/whm" "$WH/bin"
    if ( cd "$ROOT" && "$CC" < src/main_win.cyr > "$T/cc_win" 2>/dev/null && chmod +x "$T/cc_win" \
         && "$T/cc_win" < src/main_win.cyr > "$WH/bin/cycc.exe" 2>/dev/null \
         && "$T/cc_win" < cbt/cyrius.cyr > "$WH/bin/cyrius.exe" 2>/dev/null ); then
        wr=0
        ( cd "$P" && WINEPREFIX="$T/wine" HOME="$T/whm" XDG_CACHE_HOME="$T/whm/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="Z:$WH" CYRIUS_RESOLVED=1 \
            timeout 300 wine "$WH/bin/cyrius.exe" capacity m.cyr ) > "$T/w1.out" 2>&1 < /dev/null || wr=$?
        if [ "$wr" = 0 ] && tr -d '\r' < "$T/w1.out" | grep -q '^  fn_table: '; then
            ok "W1  (wine) cyrius.exe capacity over a spaced CYRIUS_HOME: the stats block"
        else
            bad "W1  (wine) cyrius.exe capacity over a spaced CYRIUS_HOME: rc $wr: $(tr -d '\r' < "$T/w1.out" | tail -2 | tr '\n' ' ')"
        fi
        wr=0
        for d in 0 1; do
            ( cd "$T/dead" && WINEPREFIX="$T/wine" HOME="$T/whm" XDG_CACHE_HOME="$T/whm/.cache" WINEDEBUG=-all CYRIUS_DCE=$d \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="Z:$WH" CYRIUS_RESOLVED=1 \
                timeout 300 wine "$WH/bin/cyrius.exe" capacity m.cyr ) > "$T/w2.$d" 2>&1 < /dev/null || wr=$?
        done
        if [ "$wr" = 0 ] && [ -n "$(nums "$T/w2.0")" ] && [ "$(nums "$T/w2.1")" = "$(nums "$T/w2.0")" ]; then ok "W2  (wine) cyrius.exe capacity with CYRIUS_DCE=1: the same numbers"
        else bad "W2  (wine) cyrius.exe capacity with CYRIUS_DCE=1: '$(nums "$T/w2.1")', want '$(nums "$T/w2.0")' (rc $wr)"; fi
        wr=0
        ( cd "$P" && WINEPREFIX="$T/wine" HOME="$T/whm" XDG_CACHE_HOME="$T/whm/.cache" WINEDEBUG=-all CYRIUS_DCE=1 \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="Z:$WH" CYRIUS_RESOLVED=1 \
            timeout 300 wine "$WH/bin/cyrius.exe" capacity big.cyr ) > "$T/w3.out" 2>&1 < /dev/null || wr=$?
        if [ "$wr" = 0 ] && said "$T/w3.out"; then ok "W3  (wine) cyrius.exe capacity with CYRIUS_DCE=1: no advice to set it"
        else bad "W3  (wine) cyrius.exe capacity with CYRIUS_DCE=1: rc $wr: $(grep 'DCE\|hint' "$T/w3.out" | tr -d '\r' | tr '\n' ' ')"; fi
    else
        bad "W1  (wine) could not build the PE toolchain"
    fi
else
    echo "  SKIP: W1 — wine not installed (the PE arm of cmd_capacity is not exercised here)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

[ "$fails" -eq 0 ] || { echo "FAIL: $NAME ($fails row(s))"; exit 1; }
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME (cyrius capacity execs the compiler by its path — a spaced or quote-bearing home reports the stats; CYRIUS_STATS=1 injected first; every driver here prints the meter, of the whole program with CYRIUS_DCE=1 too)"
exit 0
