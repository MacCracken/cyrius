#!/bin/sh
# 6.7.19 (a13) — a Windows environment value round-trips as UTF-8. kernel32!GetEnvironmentVariableW
# is routed (0xF050); lib/io.cyr's getenv, the compiler's own `_read_env` and the CLI read through
# it and give the value back as UTF-8, and every writer — the block exec_env / exec_env_str /
# async_spawn_process hand a child, and the CLI's `_win_setenv` — writes the UTF-8 as characters.
#
# ⛔ WHY: a cyrius string is UTF-8 and a Windows environment is UTF-16. The blocks zero-extended
# every byte (`é` reached the child as `Ã©`), and every reader asked GetEnvironmentVariableA, which
# answers in the ANSI code page, where a character with no form there is lost: `café 日` (9 bytes)
# reached a cyrius child with its 0x97 turned to '?' (wine, cass), a CYRIUS_HOME or CYRIUS_LIB_OVERLAY holding a
# CJK character named `?` (the CLI could not find its toolchain; the compiler could not open the
# overlay's include). A value the CLI set with SetEnvironmentVariableA and a child read back with the
# A call came through only while the ANSI code page was single-byte — so the readers and the writers
# move together, or that path breaks (axis 7 pins it).
#
# THE AXES
#   axis 1  `syscall(0xF050, a, b, c)` (argc 4) builds with CYRIUS_TARGET_WIN=1 and is not reported
#           as unrouted; with two arguments it IS reported — the route is literal-and-arity.
#   axis 2  the routed-number note names `0xF050 (kernel32: GetEnvironmentVariableW)` and is printed
#           whole past it (6.7.21: 0xF051 follows it, and the END — the note's hand-counted byte
#           length — is pinned by the newest reroute's gate, pe_rename_by_handle_reroute.sh; this one
#           did from 6.7.19).
#   axis 3  the axis-1 build IMPORTS GetEnvironmentVariableW; the PE compiler (src/main_win.cyr) and
#           the PE CLI (cbt/cyrius.cyr) import it and do NOT import GetEnvironmentVariableA (objdump
#           -p; skipped by name without an objdump that reads PE).
#   axis 4  STATIC: no code line in lib/, cbt/ or src/ calls 0xF015 (GetEnvironmentVariableA): every
#           environment read on Windows goes through the W reader. (The reroute itself stays for
#           programs that call it.)
#   axis 5  BEHAVIOUR under wine (the cass cross-OS leg runs the same .tcyr on real Windows):
#           tests/tcyr/crossos/env_value_round_trip.tcyr's PE build reports 0 failed, at least 60
#           rows — values through exec_env, exec_env_str, async_spawn_process and async_run_process,
#           the reader's conversion, the writers' blocks, values SetEnvironmentVariableW holds.
#   axis 6  under wine: cycc.exe honours a CJK CYRIUS_LIB_OVERLAY (`ov日`) —
#           `include "lib/evqov.cyr"` opens `ov日/evqov.cyr` and the program it builds exits 42.
#   axis 7  under wine: cyrius.exe, its CYRIUS_HOME a CJK directory, runs `cyrius test` on a unit in a
#           Cyrillic + CJK project directory; the unit reads CYRIUS_TEST_DIR (the CLI's
#           `_win_setenv`) as that path's UTF-8 and opens CYRIUS_TEST_FILE (exit 0).
# Any axis that could not run makes the gate a SKIP (77), never a PASS.
#
# MUTATION LEDGER — every mutant BUILT AND RUN 2026-12-11 (x86_64 Linux + wine 11, each in a copy
# of the tree; the compiler rows with the mutant as build/cycc):
#   the 0xF050 row removed from _pe_route_lit                    axes 1, 3, 5 (47 rows), 6 and 7 FAIL
#   the note's byte count left at 1730                           axis 2 FAIL (the note is cut after 0xF04F)
#   the block writers byte-widened again (process_win / async_win) axis 5 FAIL (15 rows)
#   cbt's `_win_setenv` back on SetEnvironmentVariableA           axis 7 FAIL (the unit exits 14)
#   cbt's `_win_getenv_alloc` back on 0xF015                      axes 3, 4 and 7 FAIL (the home reads `?`)
#   the compiler's `_read_env` back on 0xF015                     axes 3, 4 and 6 FAIL
# CHANGELOG [6.7.19]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=pe_getenv_wide_reroute
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $G: build/cycc missing"; exit 77; }
TC="$ROOT/tests/tcyr/crossos/env_value_round_trip.tcyr"
[ -f "$TC" ] || { echo "FAIL: $G: $TC is missing"; exit 1; }

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix, and wine's own HOME / XDG_CACHE_HOME, under $D — never the user's
# ~/.wine or ~/.cache. The EXIT teardown stops THIS prefix's wineserver and removes its server dir
# (/tmp/.wine-<uid>/server-<dev>-<ino>), which `wineserver -k` leaves behind. CHANGELOG [6.6.17]
WP="$D/wp"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT INT TERM

pass=0; fail=0; skips=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf '  SKIP: %s\n' "$1"; skips=$((skips + 1)); }

# wine, in a UTF-8 locale (wine decodes the host environment and file names through it), in $1.
wrun() {
    _d=$1; shift
    ( cd "$_d" && ulimit -c 0; LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$@" )
}

build() {  # $1 = file stem, $2 = the syscall's argument list
    printf 'fn main(): i64 {\n    var j = syscall(%s);\n    return j & 0;\n}\nvar r = main();\nsyscall(60, r);\n' "$2" > "$D/$1.cyr"
    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$1.cyr" > "$D/$1.exe" 2> "$D/$1.err"
}

# imports <exe> <out>: 0 when objdump read its import directory into <out>.
imports() { objdump -p "$1" > "$2" 2>/dev/null && grep -q 'DLL Name' "$2"; }

# axis 1: routed at argc 4, reported at argc 3.
rc=0; build g "0xF050, 0, 0, 0" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/g.exe" ]; then bad "axis 1: syscall(0xF050, a, b, c) did not build for PE (rc $rc)"
elif grep -q "syscall 61520 with" "$D/g.err"; then bad "axis 1: syscall(0xF050, a, b, c) is reported as not routed"
else ok; fi
build s "0xF050, 0, 0"
if grep -q "syscall 61520 with 2 argument" "$D/s.err"; then ok
else bad "axis 1: syscall(0xF050, a, b) (one argument short) was not reported"; fi

# axis 2: the note names 0xF050 and is printed whole past it.
if grep -q '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/s.err"; then
    note=$(grep '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/s.err" || true)
    case "$note" in
        *'+ 0xF050 (kernel32: GetEnvironmentVariableW) + '*) ok ;;
        *'+ 0xF050 (kernel32: GetEnvironmentVariableW).') ok ;;
        *'0xF050 (kernel32: GetEnvironmentVariableW)'*) bad "axis 2: the note names 0xF050 but is cut short after it — its byte count is wrong" ;;
        *) bad "axis 2: the routed-number note does not name 0xF050 (kernel32: GetEnvironmentVariableW) — or it is cut short: ...$(printf '%s' "$note" | tail -c 60)" ;;
    esac
else
    bad "axis 2: the unrouted probe printed no routed-number note"
fi

# axis 3: the imports — the probe's, the PE compiler's and the PE CLI's.
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$D/cycc.exe" 2> "$D/cw.err" )
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < cbt/cyrius.cyr > "$D/cyrius.exe" 2> "$D/cl.err" )
if [ ! -s "$D/cycc.exe" ] || [ ! -s "$D/cyrius.exe" ]; then
    bad "axis 3: the PE compiler or the PE CLI did not build: $(grep -m2 '^error' "$D/cw.err" "$D/cl.err" | tr '\n' ' ')"
elif [ -s "$D/g.exe" ] && imports "$D/g.exe" "$D/imp_g.txt"; then
    if grep -qE '[[:space:]]GetEnvironmentVariableW$' "$D/imp_g.txt"; then ok
    else bad "axis 3: the syscall(0xF050) build does not import kernel32!GetEnvironmentVariableW"; fi
    for b in cycc cyrius; do
        imports "$D/$b.exe" "$D/imp_$b.txt" || { bad "axis 3: objdump could not read $b.exe's imports"; continue; }
        if ! grep -qE '[[:space:]]GetEnvironmentVariableW$' "$D/imp_$b.txt"; then
            bad "axis 3: $b.exe does not import GetEnvironmentVariableW — its environment reads are not the W call"
        elif grep -qE '[[:space:]]GetEnvironmentVariableA$' "$D/imp_$b.txt"; then
            bad "axis 3: $b.exe still imports GetEnvironmentVariableA — a reader still answers in the ANSI code page"
        else ok; fi
    done
else
    skip "axis 3 (no objdump that reads PE)"
fi

# axis 4: static — no first-party code line asks GetEnvironmentVariableA.
a_sites=$(cd "$ROOT" && for f in $(find lib cbt src -name '*.cyr' | LC_ALL=C sort); do
    { grep -nE 'syscall\((0xF015|61461)[,)]' "$f" || true; } | { grep -vE '^[0-9]+:[[:space:]]*#' || true; } \
        | sed "s|^|$f:|"; done)
nfiles=$(cd "$ROOT" && find lib cbt src -name '*.cyr' | wc -l)
if [ "$nfiles" -lt 200 ]; then
    bad "axis 4 (anti-vacuous): only $nfiles .cyr files under lib/ cbt/ src/ (floor 200)"
elif [ -n "$a_sites" ]; then
    bad "axis 4: GetEnvironmentVariableA (0xF015) is still asked: $(printf '%s' "$a_sites" | head -3 | tr '\n' ' ')"
else ok; fi

if ! command -v wine > /dev/null 2>&1; then
    skip "axes 5-7 (wine absent — the cass cross-OS leg runs env_value_round_trip.tcyr on real Windows)"
else
    # axis 5: the crossos file.
    mkdir -p "$D/w5"
    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$TC" > "$D/w5/t.exe" 2> "$D/t.err" )
    if [ ! -s "$D/w5/t.exe" ]; then
        bad "axis 5: the PE build of env_value_round_trip.tcyr produced no binary: $(grep -m2 '^error' "$D/t.err" | tr '\n' ' ')"
    else
        wrc=0; wrun "$D/w5" t.exe > "$D/t.out" 2>&1 || wrc=$?
        sum=$(sed -n 's/^\([0-9][0-9]*\) passed, \([0-9][0-9]*\) failed.*/\1 \2/p' "$D/t.out" | tail -1)
        np=${sum% *}; nf=${sum#* }
        if [ -z "$sum" ]; then
            bad "axis 5: the PE run under wine printed no summary (exit $wrc)"
        elif [ "$wrc" != 0 ] || [ "$nf" != 0 ]; then
            bad "axis 5: env_value_round_trip.tcyr under wine: $np passed, $nf failed (exit $wrc)"
            grep -m6 'FAIL:' "$D/t.out" | sed 's/^/      /'
        elif [ "$np" -lt 60 ]; then
            bad "axis 5: env_value_round_trip.tcyr under wine ran only $np rows (floor 60)"
        else ok; fi
    fi

    # axis 6: the compiler reads a CJK CYRIUS_LIB_OVERLAY.
    if [ -s "$D/cycc.exe" ]; then
        mkdir -p "$D/w6/ov日"
        printf 'fn evqov(): i64 { return 42; }\n' > "$D/w6/ov日/evqov.cyr"
        printf 'include "lib/evqov.cyr"\nvar r = evqov();\nsyscall(60, r);\n' > "$D/w6/p.cyr"
        crc=0; ( export CYRIUS_LIB_OVERLAY="ov日"; wrun "$D/w6" "$D/cycc.exe" < "$D/w6/p.cyr" > "$D/w6/p.exe" 2> "$D/w6/p.err" ) || crc=$?
        if [ "$crc" != 0 ] || [ ! -s "$D/w6/p.exe" ]; then
            bad "axis 6: cycc.exe with CYRIUS_LIB_OVERLAY=ov日 did not build the probe (rc $crc): $(grep -m1 '^error' "$D/w6/p.err")"
        else
            prc=0; wrun "$D/w6" p.exe > /dev/null 2>&1 || prc=$?
            if [ "$prc" = 42 ]; then ok
            else bad "axis 6: the overlay probe exited $prc under wine (42 expected)"; fi
        fi
    else
        bad "axis 6: no PE compiler to run (axis 3's build failed)"
    fi

    # axis 7: the CLI's home, its _win_setenv and the unit's getenv, all non-ASCII.
    VER=$(sed -n 's/^var _VERSION_TOOLCHAIN *= *"\(.*\)";.*/\1/p' "$ROOT/src/version_str.cyr")
    H="$D/日home"
    P="$D/w7/проект日"
    if [ -z "$VER" ] || [ ! -s "$D/cycc.exe" ] || [ ! -s "$D/cyrius.exe" ]; then
        bad "axis 7: no PE toolchain to run (version '$VER'; axis 3's builds)"
    else
        mkdir -p "$H/bin" "$H/versions/$VER" "$P/src" "$P/tests"
        cp "$D/cycc.exe" "$D/cyrius.exe" "$H/bin/" && cp -R "$ROOT/lib" "$H/versions/$VER/lib"
        printf '%s\n' "$VER" > "$H/current"
        printf '[package]\nname = "evp"\nversion = "0.1.0"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\n\n[deps]\nstdlib = ["syscalls", "alloc", "string", "fmt", "io"]\n' "$VER" > "$P/cyrius.cyml"
        printf 'syscall(SYS_EXIT, 0);\n' > "$P/src/main.cyr"
        cat > "$P/tests/e.tcyr" <<'EOF'
alloc_init();
var d = getenv("CYRIUS_TEST_DIR");
var f = getenv("CYRIUS_TEST_FILE");
if (d == 0) { syscall(SYS_EXIT, 11); }
if (f == 0) { syscall(SYS_EXIT, 12); }
# CYRIUS_TEST_DIR ends `<project>` + a separator + `tests`, the project directory Cyrillic + CJK
var want = "проект日";
var wl = strlen(want);
var dl = strlen(d);
if (dl < wl + 6) { syscall(SYS_EXIT, 13); }
if (memeq(d + dl - wl - 6, want, wl) != 1) { syscall(SYS_EXIT, 14); }
# CYRIUS_TEST_FILE names this file: it opens
var fd = file_open(f, 0, 0);
if (fd < 0) { syscall(SYS_EXIT, 15); }
file_close(fd);
syscall(SYS_EXIT, 0);
EOF
        trc=0; ( export CYRIUS_HOME="Z:$H" CYRIUS_RESOLVED=1; wrun "$P" "$H/bin/cyrius.exe" test 'tests\e.tcyr' < /dev/null ) > "$D/w7.out" 2>&1 || trc=$?
        if [ "$trc" = 0 ] && ! grep -q 'FAIL' "$D/w7.out"; then ok
        else
            bad "axis 7: cyrius.exe test in a non-ASCII project under a non-ASCII CYRIUS_HOME (rc $trc): $(grep -v '^note' "$D/w7.out" | grep -m2 . | tr '\n' ' ')"
        fi
    fi
    _wine_down
fi

echo "$pass passed, $fail failed"
if [ "$fail" -ne 0 ]; then echo "FAIL: $G"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: $G — $skips axis/axes above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
[ "$pass" -ge 10 ] || { echo "FAIL: $G: only $pass rows ran (floor 10)"; exit 1; }
echo "PASS: $G — 0xF050 routed at its arity, named in the note, imported by the compiler and the CLI in place of GetEnvironmentVariableA; no first-party code asks the A call; a value round-trips through every env verb under wine; a CJK overlay, home and test directory reach the compiler, the CLI and a unit whole"
