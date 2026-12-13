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
#   M1-M4  the meter (CYRIUS_STATS=1) on the drivers this host runs: main_aarch64.cyr, main_cx.cyr
#       (code cap 4 MiB), main_win.cyr, main_aarch64_native.cyr under qemu-aarch64 (a named SKIP
#       without it). 6.7.20 moved the meter into `_capacity_stats` (src/common/util.cyr); the
#       aarch64, Mach-O and cx compilers printed none. The Mach-O drivers run only on a Mac: the
#       cross-OS legs' CAP rows (ecb, ach; pi for the native aarch64 one).
#   W1  (wine; a named SKIP without it) cyrius.exe capacity over a spaced CYRIUS_HOME — the PE
#       arm (`_win_capacity_spawn`, cmd.exe with the path quoted)
#
# MUTATION LEDGER (2026-12-12, 6.7.20; CAP_CLI=<a CLI> runs the rows against a prebuilt CLI):
#   the CLI built from 29899ef7d's cbt/ (the sh -c spawn)       -> C1, C2, C4 RED; C0, C3 GREEN
#   the argv spawn passing `_envp` (CYRIUS_STATS not injected)   -> C0-C4 RED (no stats block)
#   `_cc_child_envp(inj, 0)` -> `_cc_child_envp(vec_new(), 0)`   -> the same: C0-C4 RED
#   src/ at 94fe172dd (the meter inline in main.cyr / main_win.cyr) -> M1, M2, M4 RED; M3 GREEN
#
# Exit 77 = could not run (the compiler is missing).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
NAME=capacity_spawn_argv

[ -x "$CC" ] || { echo "SKIP: $NAME — $CC missing"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# W1's PRIVATE wine prefix under $T (never ~/.wine), torn down with its server dir on exit.
_wine_down() {
    [ -d "$T/wine" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$T/wine" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$T/wine" 2>/dev/null || echo 0)")"
    WINEPREFIX="$T/wine" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$T/wine" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$T"' EXIT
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

# ── M1-M4: the meter itself on every driver this host can run (6.7.20: one `_capacity_stats`,
# src/common/util.cyr, reached through `_capacity_warnings`; the aarch64, Mach-O and cx compilers
# printed no meter, so `cyrius capacity` there said "no stats output from compiler"). ──────────
meter() {  # meter <label> <code cap> <compiler...> — CYRIUS_STATS=1 over m.cyr
    _l=$1; _cap=$2; shift 2
    ( cd "$P" && CYRIUS_STATS=1 "$@" < m.cyr > /dev/null 2> "$T/m.err" ) || true
    if grep -q '^cyrius stats:$' "$T/m.err" && grep -q "^  code_size: *[0-9]* / $_cap\$" "$T/m.err" \
       && grep -q '^  fn_name_hash: ' "$T/m.err"; then ok "$_l: the meter, code_size against $_cap"
    else bad "$_l: no meter under CYRIUS_STATS=1: $(head -3 "$T/m.err" | tr '\n' ' ')"; fi
}
mk() { ( cd "$ROOT" && "$CC" < "$1" > "$2" 2> /dev/null ) && chmod +x "$2"; }
if mk src/main_aarch64.cyr "$T/cc_a64"; then meter "M1  main_aarch64.cyr (the aarch64 cross compiler)" 67108864 "$T/cc_a64"
else bad "M1  could not build src/main_aarch64.cyr"; fi
if mk src/main_cx.cyr "$T/cc_cx"; then meter "M2  main_cx.cyr (the cx compiler)" 4194304 "$T/cc_cx"
else bad "M2  could not build src/main_cx.cyr"; fi
if mk src/main_win.cyr "$T/cc_wx"; then meter "M3  main_win.cyr (the PE cross compiler)" 67108864 "$T/cc_wx"
else bad "M3  could not build src/main_win.cyr"; fi
if command -v qemu-aarch64 > /dev/null 2>&1 && [ -x "$T/cc_a64" ]; then
    if ( cd "$ROOT" && "$T/cc_a64" < src/main_aarch64_native.cyr > "$T/cc_a64n" 2> /dev/null ) && chmod +x "$T/cc_a64n"; then
        meter "M4  main_aarch64_native.cyr (qemu-aarch64)" 67108864 qemu-aarch64 "$T/cc_a64n"
    else bad "M4  could not build src/main_aarch64_native.cyr"; fi
else
    echo "  SKIP: M4 — no qemu-aarch64 (the native aarch64 driver's meter is the pi leg's CAP row)"
fi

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
    else
        bad "W1  (wine) could not build the PE toolchain"
    fi
else
    echo "  SKIP: W1 — wine not installed (the PE arm of cmd_capacity is not exercised here)"
fi

[ "$fails" -eq 0 ] || { echo "FAIL: $NAME ($fails row(s))"; exit 1; }
echo "PASS: $NAME (cyrius capacity execs the compiler by its path — a spaced or quote-bearing home reports the stats; CYRIUS_STATS=1 injected first; every driver here prints the meter)"
exit 0
