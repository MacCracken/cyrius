#!/bin/sh
# 6.7.20 (refactor cbt-env-one-reader) — the CLI reads its environment ONCE, whole, and every
# variable it honours is found wherever it sits in that environment.
#
# THE BUG. Through 6.7.19 the CLI had five readers of its own environment, each with its own cap:
# `_cbt_env_is_1` and `_cbt_env_int` read the first 32 KiB of /proc/self/environ (a fresh 32 KiB
# allocation per call, never freed — `_cbt_env_int` ran once per file a batch verb ran),
# `_cbt_env_str` the first 64 KiB, `load_environ` and `_cbt_environ` (the home) to EOF. So with a
# 40 KB variable ahead of it, CYRIUS_TEST_TIMEOUT=1 was silently ignored (the 300 s default ran: a
# 3 s test PASSED), a TMPDIR past 64 KiB was ignored (the CLI used /tmp), and a
# CYRIUS_NO_WARN_SHADOW_LIB=1 past 32 KiB did not silence the shadow warning. Now one block is read
# (`_cbt_env_block`, cbt/core.cyr), `_envp` is built from it, and one lookup (`_cbt_env_get`)
# answers every name: the FIRST entry of a name wins, an empty value is unset.
#
# THE CHECK. The tree's CLI runs under an EXACT environment (a launcher execs it with the
# NUL-separated entries of a file, in order, duplicates kept — env(1) would merge them). Every row
# puts CYRIUS_HOME (and the variable under test) behind 40-80 KB of padding; HOME names a
# directory with no .cyrius. (The CLI still finds its sibling bin/cycc without a home, so a missed
# CYRIUS_HOME shows in S1c — no pinned snapshot, no warning — and in R1.)
#   P   premise: the launcher hands the environment over exactly (duplicates and order kept).
#   T1  CYRIUS_TEST_TIMEOUT=1 behind 40 KB: a 3 s test is killed "timed out after 1s" (the
#       scout's repro: `_cbt_env_int`). T1c: the same with no padding (the premise of T1).
#   O1  CYRIUS_TEST_TIMEOUT=18446744073709552: its `* 1000` wrapped to a 384 ms deadline that
#       killed a 3 s test; the seconds are capped at 999,999,999 (the bound --timeout and
#       [test] timeout refuse past), so the test finishes. O2: 18446744073709551617 (2^64 + 1)
#       wrapped to 1 s in the digit loop; a run of digits past the i64 range saturates.
#   D1  TMPDIR=<absolute, missing> behind 80 KB: refused by name (`_cbt_env_str`). D1c: an
#       existing TMPDIR behind the same 80 KB: the test passes.
#   S1  CYRIUS_NO_WARN_SHADOW_LIB=1 behind 40 KB silences the ./lib/ shadow warning
#       (`_cbt_env_is_1`). S1c: unset, the warning shows (the fixture shadows).
#   S2  CYRIUS_NO_WARN_SHADOW_LIB=0 then =1 (duplicates): the FIRST wins — the warning shows.
#       Through 6.7.19 the POSIX `_cbt_env_is_1` answered 1 when ANY duplicate was "1".
#   R1  a project pinned 0.0.1 (not installed), CYRIUS_RESOLVED=1 behind 80 KB: it builds.
#       R1c: no CYRIUS_RESOLVED, the pin bites (not installed). R2: CYRIUS_RESOLVED=10 is not
#       "1" — the pin bites (through 6.7.19 POSIX took any value starting with 1; Windows took
#       exactly "1"). R3: CYRIUS_RESOLVED=0 then =1 — the first wins, the pin bites.
#   W1  (wine; a named SKIP without it) cyrius.exe: CYRIUS_TEST_TIMEOUT=1 kills a 3 s test at
#       1 s — the PE arm of the lookup (getenv; no block, so no padding). W2: `--timeout 4294968`
#       (4,294,968,000 ms) lets it finish — WaitForSingleObject's DWORD took the low 32 bits,
#       704 ms (`_win_wait_tree`, lib/process_win.cyr; the stdlib rows are
#       tests/tcyr/crossos/deadline_past_32_bits.tcyr).
# (`_envp` itself — every child seeing the whole environment — is cli_child_env_complete.sh.)
#
# MUTATION LEDGER (2026-12-12, 6.7.20; ENV_CLI=<a CLI> runs the rows against a prebuilt CLI):
#   the CLI built from cf20d8095's cbt/ (the five readers)   -> T1, D1, S1, S2, R2 RED; the rest GREEN
#   the block read into a fixed 32 KiB (no growth)            -> T1, D1, S1c, R1 RED (CYRIUS_HOME and
#                                                                CYRIUS_RESOLVED sit past the cut)
#   `_cbt_env_get` answering the LAST entry of a name         -> S2, R3 RED
#   the CLI built from b9661b8b8's cbt/ (no saturation, no cap) -> O1, O2 RED; the cap alone
#                                                                removed -> O1 RED; the saturation
#                                                                alone removed -> O2 RED
#   ENV_CLI_EXE=<a cyrius.exe whose getenv arm drops CYRIUS_TEST_TIMEOUT> -> W1 RED (the base
#                                                                cyrius.exe passes W1: no regression row)
#   ENV_CLI_EXE=<cyrius.exe built over 48525b98b's lib/process_win.cyr> -> W2 RED (killed at 0.7 s)
#
# Exit 77 = could not run (no compiler, no /proc/self/environ).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
NAME=cli_env_one_reader

[ -x "$CC" ] || { echo "SKIP: $NAME — $CC missing"; exit 77; }
[ -r /proc/self/environ ] || { echo "SKIP: $NAME — no /proc/self/environ on this host"; exit 77; }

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
H="$T/home"
mkdir -p "$H/bin" "$H/versions/$VER" "$T/h" "$T/tmpd"
cp "$CC" "$H/bin/cycc" && chmod +x "$H/bin/cycc"
cp -R "$ROOT/lib" "$H/versions/$VER/lib"
if [ -n "${ENV_CLI:-}" ]; then
    cp "$ENV_CLI" "$H/bin/cyrius"
elif ! ( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$H/bin/cyrius" 2> "$T/cli.err" ); then
    echo "FAIL: $NAME — could not build the tree CLI"; sed -n '1,5p' "$T/cli.err"; exit 1
fi
chmod +x "$H/bin/cyrius"

# The launcher: envlaunch <envfile> <prog> [arg...] execs <prog> with exactly <envfile>'s entries.
cat > "$T/envlaunch.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/io.cyr"
include "lib/args.cyr"

fn main(): i64 {
    alloc_init();
    args_init();
    if (argc() < 3) { return 120; }
    var cap = 1048576;
    var buf = alloc(cap + 1);
    var n = file_read_all(argv(1), buf, cap);
    if (n < 0 || n >= cap) { return 121; }
    store8(buf + n, 0);
    var cnt = 0;
    var i = 0;
    while (i < n) { if (load8(buf + i) == 0) { cnt = cnt + 1; } i = i + 1; }
    var ev = alloc((cnt + 2) * 8);
    var e = 0;
    var s = 0;
    i = 0;
    while (i < n) {
        if (load8(buf + i) == 0) { store64(ev + e * 8, buf + s); e = e + 1; s = i + 1; }
        i = i + 1;
    }
    store64(ev + e * 8, 0);
    var ac = argc();
    var av = alloc(ac * 8);
    var k = 2;
    while (k < ac) { store64(av + (k - 2) * 8, argv(k)); k = k + 1; }
    store64(av + (ac - 2) * 8, 0);
    syscall(59, argv(2), av, ev);
    return 122;
}
var r = main();
syscall(60, r);
EOF
if ! ( cd "$ROOT" && "$CC" < "$T/envlaunch.cyr" > "$T/envlaunch" 2> "$T/el.err" ); then
    echo "FAIL: $NAME — the launcher did not compile"; sed -n '1,5p' "$T/el.err"; exit 1
fi
chmod +x "$T/envlaunch"

PAD=$(head -c 40000 /dev/zero | tr '\0' 'x')
fails=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# envf <file> <entry>... — the NUL-separated environment file; PATH and HOME first, always.
envf() {
    _f=$1; shift
    { printf '%s\0' "PATH=/usr/bin:/bin" "HOME=$T/h"; for _e in "$@"; do printf '%s\0' "$_e"; done; } > "$_f"
}
# run <dir> <envfile> <out> <args...> — the CLI in <dir> under exactly <envfile>; prints the rc.
run() {
    _d=$1; _ef=$2; _o=$3; shift 3
    _rc=0
    ( cd "$_d" && "$T/envlaunch" "$_ef" "$H/bin/cyrius" "$@" ) > "$_o" 2>&1 || _rc=$?
    echo "$_rc"
}

# ── P: the launcher's premise ────────────────────────────────────────────────────────────────
envf "$T/p.env" "ZZ_DUP=0" "PADV=$PAD" "ZZ_DUP=1"
"$T/envlaunch" "$T/p.env" /usr/bin/env > "$T/p.out" 2>&1
if [ "$(sed -n 's/^ZZ_DUP=//p' "$T/p.out" | tr '\n' ' ')" = "0 1 " ] && [ "$(wc -l < "$T/p.out" | tr -d ' ')" = 5 ]; then
    ok "P   the launcher hands over the exact environment (5 entries, ZZ_DUP=0 then ZZ_DUP=1)"
else
    bad "P   the launcher did not hand over the exact environment: $(head -c 120 "$T/p.out" | tr '\n' ' ')"
    echo "FAIL: $NAME"; exit 1
fi

# ── the project fixtures ─────────────────────────────────────────────────────────────────────
P="$T/proj"; mkdir -p "$P"
printf '[package]\nname = "envone"\nversion = "0.1.0"\ncyrius = "%s"\n' "$VER" > "$P/cyrius.cyml"
printf 'syscall(7, 0, 0, 3000);\nsyscall(60, 0);\n' > "$P/slp.tcyr"
printf 'syscall(60, 0);\n' > "$P/ok.tcyr"

# ── T1: CYRIUS_TEST_TIMEOUT behind 40 KB (`_cbt_env_int`) ────────────────────────────────────
envf "$T/t1c.env" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "CYRIUS_TEST_TIMEOUT=1"
rc=$(run "$P" "$T/t1c.env" "$T/t1c.out" test slp.tcyr)
if [ "$rc" != 0 ] && grep -q 'timed out after 1s' "$T/t1c.out"; then
    ok "T1c CYRIUS_TEST_TIMEOUT=1 with no padding kills the 3 s test at 1 s (rc $rc)"
else
    bad "T1c CYRIUS_TEST_TIMEOUT=1 with no padding: rc $rc, no 'timed out after 1s': $(tail -2 "$T/t1c.out" | tr '\n' ' ')"
fi
envf "$T/t1.env" "PADV=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "CYRIUS_TEST_TIMEOUT=1"
rc=$(run "$P" "$T/t1.env" "$T/t1.out" test slp.tcyr)
if [ "$rc" != 0 ] && grep -q 'timed out after 1s' "$T/t1.out"; then
    ok "T1  CYRIUS_TEST_TIMEOUT=1 behind 40 KB kills the 3 s test at 1 s (rc $rc)"
else
    bad "T1  CYRIUS_TEST_TIMEOUT=1 behind 40 KB was not honoured: rc $rc: $(tail -2 "$T/t1.out" | tr '\n' ' ')"
fi

# ── O1 / O2: a CYRIUS_TEST_TIMEOUT too large to multiply or to hold never becomes a short
# deadline (`_cbt_env_int` saturates; `_run_timeout_ms` caps the seconds at 999,999,999) ───────
envf "$T/o1.env" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "CYRIUS_TEST_TIMEOUT=18446744073709552"
rc=$(run "$P" "$T/o1.env" "$T/o1.out" test slp.tcyr)
if [ "$rc" = 0 ]; then
    ok "O1  CYRIUS_TEST_TIMEOUT=18446744073709552 (x 1000 wraps to 384 ms) lets the 3 s test finish"
else
    bad "O1  CYRIUS_TEST_TIMEOUT=18446744073709552 killed the 3 s test (rc $rc): $(grep -o 'timed out after [0-9]*s' "$T/o1.out")"
fi
envf "$T/o2.env" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "CYRIUS_TEST_TIMEOUT=18446744073709551617"
rc=$(run "$P" "$T/o2.env" "$T/o2.out" test slp.tcyr)
if [ "$rc" = 0 ]; then
    ok "O2  CYRIUS_TEST_TIMEOUT=18446744073709551617 (2^64 + 1 wraps to 1) lets the 3 s test finish"
else
    bad "O2  CYRIUS_TEST_TIMEOUT=18446744073709551617 killed the 3 s test (rc $rc): $(grep -o 'timed out after [0-9]*s' "$T/o2.out")"
fi

# ── D1: TMPDIR behind 80 KB (`_cbt_env_str`) ─────────────────────────────────────────────────
envf "$T/d1c.env" "PADV=$PAD" "PADW=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "TMPDIR=$T/tmpd"
rc=$(run "$P" "$T/d1c.env" "$T/d1c.out" test ok.tcyr)
if [ "$rc" = 0 ]; then
    ok "D1c an existing TMPDIR behind 80 KB: the test passes"
else
    bad "D1c an existing TMPDIR behind 80 KB: rc $rc: $(tail -2 "$T/d1c.out" | tr '\n' ' ')"
fi
envf "$T/d1.env" "PADV=$PAD" "PADW=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "TMPDIR=$T/no-such-dir"
rc=$(run "$P" "$T/d1.env" "$T/d1.out" test ok.tcyr)
if [ "$rc" != 0 ] && grep -qF "TMPDIR=$T/no-such-dir does not exist" "$T/d1.out"; then
    ok "D1  a missing TMPDIR behind 80 KB is refused by name (rc $rc)"
else
    bad "D1  a missing TMPDIR behind 80 KB was not seen (rc $rc — the CLI fell back to /tmp): $(tail -2 "$T/d1.out" | tr '\n' ' ')"
fi

# ── S1 / S2: CYRIUS_NO_WARN_SHADOW_LIB (`_cbt_env_is_1`) ─────────────────────────────────────
# A ./lib/ that shadows the pinned stdlib with an older sigil (lib_freshness.sh's fixture).
P4="$T/proj4"; mkdir -p "$P4/lib" "$P4/src"
printf '[package]\nname = "envshadow"\nversion = "0.1.0"\ncyrius = "%s"\n' "$VER" > "$P4/cyrius.cyml"
printf 'var x = 0;\n' > "$P4/src/main.cyr"
printf '# syscalls.cyr\n' > "$P4/lib/syscalls.cyr"
printf '# sigil.cyr -- bundled distribution\n# Version: 3.9.8\n# Generated by: cyrius distlib\n' > "$P4/lib/sigil.cyr"
W='warning: ./lib/ shadows version-pinned'
envf "$T/s1c.env" "PADV=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1"
run "$P4" "$T/s1c.env" "$T/s1c.out" build src/main.cyr "$T/s1c.bin" > /dev/null
if grep -qF "$W" "$T/s1c.out"; then
    ok "S1c the fixture shadows: with CYRIUS_NO_WARN_SHADOW_LIB unset the warning shows"
else
    bad "S1c no shadow warning with the opt-out unset — the fixture proves nothing: $(tail -2 "$T/s1c.out" | tr '\n' ' ')"
fi
envf "$T/s1.env" "PADV=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1" "CYRIUS_NO_WARN_SHADOW_LIB=1"
run "$P4" "$T/s1.env" "$T/s1.out" build src/main.cyr "$T/s1.bin" > /dev/null
if grep -qF "$W" "$T/s1.out"; then
    bad "S1  CYRIUS_NO_WARN_SHADOW_LIB=1 behind 40 KB did not silence the warning"
else
    ok "S1  CYRIUS_NO_WARN_SHADOW_LIB=1 behind 40 KB silences the warning"
fi
envf "$T/s2.env" "CYRIUS_NO_WARN_SHADOW_LIB=0" "CYRIUS_NO_WARN_SHADOW_LIB=1" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1"
run "$P4" "$T/s2.env" "$T/s2.out" build src/main.cyr "$T/s2.bin" > /dev/null
if grep -qF "$W" "$T/s2.out"; then
    ok "S2  CYRIUS_NO_WARN_SHADOW_LIB=0 then =1: the first entry wins, the warning shows"
else
    bad "S2  CYRIUS_NO_WARN_SHADOW_LIB=0 then =1 silenced the warning (a later duplicate decided)"
fi

# ── R1 / R2 / R3: CYRIUS_RESOLVED (find_tools, `_cbt_env_is_1`) ──────────────────────────────
P5="$T/proj5"; mkdir -p "$P5"
printf '[package]\nname = "envpin"\nversion = "0.1.0"\ncyrius = "0.0.1"\n' > "$P5/cyrius.cyml"
printf 'var x = 42;\n' > "$P5/m.cyr"
NI='pins version 0.0.1 but cyrius binary is not installed'
envf "$T/r1c.env" "PADV=$PAD" "PADW=$PAD" "CYRIUS_HOME=$H"
rc=$(run "$P5" "$T/r1c.env" "$T/r1c.out" build m.cyr "$T/r1c.bin")
if [ "$rc" != 0 ] && grep -qF "$NI" "$T/r1c.out"; then
    ok "R1c with no CYRIUS_RESOLVED the 0.0.1 pin bites (not installed)"
else
    bad "R1c with no CYRIUS_RESOLVED the pin did not bite: rc $rc: $(tail -2 "$T/r1c.out" | tr '\n' ' ')"
fi
envf "$T/r1.env" "PADV=$PAD" "PADW=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1"
rc=$(run "$P5" "$T/r1.env" "$T/r1.out" build m.cyr "$T/r1.bin")
if [ "$rc" = 0 ] && [ -s "$T/r1.bin" ]; then
    ok "R1  CYRIUS_RESOLVED=1 (and CYRIUS_HOME) behind 80 KB: the pinned project builds"
else
    bad "R1  CYRIUS_RESOLVED=1 behind 80 KB: rc $rc: $(tail -2 "$T/r1.out" | tr '\n' ' ')"
fi
envf "$T/r2.env" "PADV=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=10"
rc=$(run "$P5" "$T/r2.env" "$T/r2.out" build m.cyr "$T/r2.bin")
if [ "$rc" != 0 ] && grep -qF "$NI" "$T/r2.out"; then
    ok "R2  CYRIUS_RESOLVED=10 is not \"1\": the pin bites"
else
    bad "R2  CYRIUS_RESOLVED=10 read as resolved: rc $rc"
fi
envf "$T/r3.env" "CYRIUS_RESOLVED=0" "PADV=$PAD" "CYRIUS_HOME=$H" "CYRIUS_RESOLVED=1"
rc=$(run "$P5" "$T/r3.env" "$T/r3.out" build m.cyr "$T/r3.bin")
if [ "$rc" != 0 ] && grep -qF "$NI" "$T/r3.out"; then
    ok "R3  CYRIUS_RESOLVED=0 then =1: the first entry wins, the pin bites"
else
    bad "R3  CYRIUS_RESOLVED=0 then =1 read as resolved (a later duplicate decided): rc $rc"
fi

# ── W1 (wine): the PE arm — `_cbt_env_get` asks getenv, and CYRIUS_TEST_TIMEOUT still reaches
# `_cbt_env_int` there (cyrius.exe has no environment block: no padding to prove). ────────────
if command -v wine > /dev/null 2>&1; then
    WP="$T/wine"
    mkdir -p "$T/whm" "$T/wh/bin" "$T/wh/versions/$VER" "$T/wq"
    if ( cd "$ROOT" && "$CC" < src/main_win.cyr > "$T/cc_win" 2>/dev/null && chmod +x "$T/cc_win" \
         && "$T/cc_win" < src/main_win.cyr > "$T/wh/bin/cycc.exe" 2>/dev/null ) \
       && { if [ -n "${ENV_CLI_EXE:-}" ]; then cp "$ENV_CLI_EXE" "$T/wh/bin/cyrius.exe"
            else ( cd "$ROOT" && "$T/cc_win" < cbt/cyrius.cyr > "$T/wh/bin/cyrius.exe" 2>/dev/null ); fi; } \
       && cp -R "$ROOT/lib" "$T/wh/versions/$VER/lib"; then
        printf '[package]\nname = "envwin"\nversion = "0.1.0"\ncyrius = "%s"\n' "$VER" > "$T/wq/cyrius.cyml"
        printf '#ifdef CYRIUS_TARGET_WIN\nsyscall(0xF00F, 3000);\n#endif\nsyscall(60, 0);\n' > "$T/wq/slp.tcyr"
        wr=0
        ( cd "$T/wq" && WINEPREFIX="$WP" HOME="$T/whm" XDG_CACHE_HOME="$T/whm/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="Z:$T/wh" CYRIUS_RESOLVED=1 \
            CYRIUS_TEST_TIMEOUT=1 timeout 300 wine "$T/wh/bin/cyrius.exe" test slp.tcyr ) > "$T/w1.out" 2>&1 < /dev/null || wr=$?
        if [ "$wr" != 0 ] && grep -q 'timed out after 1s' "$T/w1.out"; then
            ok "W1  (wine) cyrius.exe: CYRIUS_TEST_TIMEOUT=1 kills the 3 s test at 1 s (rc $wr)"
        else
            bad "W1  (wine) cyrius.exe did not honour CYRIUS_TEST_TIMEOUT=1: rc $wr: $(tr -d '\r' < "$T/w1.out" | tail -2 | tr '\n' ' ')"
        fi
        wr=0
        ( cd "$T/wq" && WINEPREFIX="$WP" HOME="$T/whm" XDG_CACHE_HOME="$T/whm/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="Z:$T/wh" CYRIUS_RESOLVED=1 \
            timeout 300 wine "$T/wh/bin/cyrius.exe" test --timeout 4294968 slp.tcyr ) > "$T/w2.out" 2>&1 < /dev/null || wr=$?
        if [ "$wr" = 0 ]; then
            ok "W2  (wine) cyrius.exe test --timeout 4294968 (2^32 + 704 ms): the 3 s test finishes"
        else
            bad "W2  (wine) cyrius.exe test --timeout 4294968 killed the 3 s test (rc $wr): $(tr -d '\r' < "$T/w2.out" | grep -o 'timed out after [0-9]*s')"
        fi
    else
        bad "W1  (wine) could not build the PE toolchain"
    fi
else
    echo "  SKIP: W1 — wine not installed (the PE arm of the lookup is not exercised here)"
fi

[ "$fails" -eq 0 ] || { echo "FAIL: $NAME ($fails row(s))"; exit 1; }
echo "PASS: $NAME (one environment block: CYRIUS_TEST_TIMEOUT, TMPDIR, CYRIUS_NO_WARN_SHADOW_LIB, CYRIUS_RESOLVED and CYRIUS_HOME found behind 40-80 KB; the first of duplicates wins)"
exit 0
