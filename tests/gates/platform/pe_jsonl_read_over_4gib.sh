#!/bin/sh
# 6.7.20 — patra's jsonl_read reads a file over 4 GiB whole on Windows (patra 1.17.2, refolded).
#
# THE BUG. jsonl_read handed the whole remaining length to one read. Windows' ReadFile takes a
# 32-bit (DWORD) count, so a file of 2^32 + 16 bytes asked for (2^32 + 16) mod 2^32 = 16 bytes, then
# for 0 — read as the end of the file — and answered 16 bytes split into 2 lines. Measured before the
# refold (patra 1.17.1), on cass and under wine alike: line 1 8 bytes, not 2^32 + 8.
# issues/archived/2026-12-11-fold-io-loops-pass-one-request-over-int-max.md.
#
# THE FIX. patra 1.17.2's _pt_rw_chunk: each read asks for at most 1 GiB (the shape of cyrius's own
# _io_rw_chunk), refolded byte-identical by 6.7.20.
#
# WHY A GATE. The row is J2 of tests/tcyr/crossos/fold_io_rw_over_int_max.tcyr, built only with
# FOLD_IO_RUN_J2 defined: jsonl_read keeps 2^32 + 17 bytes resident and walks them twice byte by byte,
# and on cass the build and the whole file took 71 s idle and J2 alone 84 s beside another run — no
# margin inside cross-os-selfhost.sh's 90 s per-test budget, so the corpus run skips J2 by name. This
# gate builds the file for PE with FOLD_IO_RUN_J2 defined and runs it under wine (wine is NOT
# hardware: by hand on cass at 6.7.20, the J2 shape read line 1 as 8 bytes on 1.17.1, and the
# whole file passed 20 of 20 on 1.17.2).
#
# THE AXES.
#   floor  the J2 block carries >= J2FLOOR assertions (rows deleted fail here, never shrink it)
#   build  the PE build, once as the corpus builds it and once with FOLD_IO_RUN_J2 defined
#   run    both under wine: each exits 0 with `N passed, 0 failed`; the J2 build prints the J2 group
#          header (J2 ran, not its skip) and passes exactly the J2 block's assertions more than the
#          corpus build — every J2 row ran and held (a static count of the whole file cannot be the
#          oracle: the P1 rows are a runtime branch PE never takes)
# J2 refused by the host (fl_alloc of 2^32 + 17 bytes, or the file not made) is a named SKIP (77);
# so is a missing wine or build/cycc. Nothing is written in the tree: the run is in a mktemp -d.
#
# MUTATION LEDGER — built and run 2026-12-12 at 6.7.20 (x86_64 Linux + wine), each a scratch copy of
# the tree with this gate in it:
#   mutant                                                    result
#   lib/patra.cyr = patra 1.17.1 (no _pt_rw_chunk: the .tcyr's FAIL run (J2 build): 16 passed, 1
#     C3 rows removed, as the helper did not exist)                failed — J2 line 1 got 8, expected
#                                                                  4294967304
#   J2's `if (j2mk == 0)` never taken (J2 silently not run)   FAIL run: the J2 group did not run
#   one J2 assertion deleted                                   FAIL floor: 5 assertions, floor 6
# Without the mutants: PASS, 20 = 14 + 6, ~65 s with a fresh prefix (J2 itself ~20-35 s).
# CHANGELOG [6.7.20]

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
SRC="$ROOT/tests/tcyr/crossos/fold_io_rw_over_int_max.tcyr"
J2FLOOR=6

[ -x "$CC" ] || { echo "SKIP: $CC missing"; exit 77; }
[ -f "$SRC" ] || { echo "  FAIL: $SRC is missing — the cross-OS companion for this gate is gone"; exit 1; }

fail=0
# The J2 block's assertions: the lines between `#ifdef FOLD_IO_RUN_J2` and its `#endif`.
j2n=$(awk '/^[[:space:]]*#ifdef FOLD_IO_RUN_J2/ { on = 1; d = 0; next }
    on && /^[[:space:]]*#if/ { d++; next }
    on && /^[[:space:]]*#endif/ { if (d == 0) { on = 0 } else { d-- }; next }
    on && /(^|[^a-z_])assert(_eq)?\(/ { n++ }
    END { print n + 0 }' "$SRC")
if [ "$j2n" -lt "$J2FLOOR" ]; then
    echo "  FAIL floor: the J2 block carries $j2n assertions, floor is $J2FLOOR — rows were deleted, or the block is gone"
    exit 1
fi
echo "  ok floor: $j2n assertions in the J2 block (floor $J2FLOOR)"

if ! command -v wine > /dev/null 2>&1; then
    echo "SKIP: wine absent — J2 (jsonl_read over 2^32 on PE) not run; the cass corpus run skips it by name"
    exit 77
fi

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp"; exit 1; }
# A PRIVATE wine prefix, and wine's own HOME / XDG_CACHE_HOME, under $D — never the user's
# ~/.wine or ~/.cache (a fresh prefix writes $HOME/.cache: mesa shader caches). The EXIT
# teardown stops THIS prefix's wineserver and removes its server dir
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
trap '_wine_down; rm -rf "$D"' EXIT

# --- build: the .tcyr for PE, as the corpus builds it (a) and with FOLD_IO_RUN_J2 defined (j);
# includes resolve from the tree root ---
for v in a j; do
    rc=0
    if [ "$v" = "j" ]; then
        ( cd "$ROOT" && { echo '#define FOLD_IO_RUN_J2'; cat "$SRC"; } | CYRIUS_TARGET_WIN=1 "$CC" > "$D/$v.exe" 2> "$D/$v.err" ) || rc=$?
    else
        ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$SRC" > "$D/$v.exe" 2> "$D/$v.err" ) || rc=$?
    fi
    if [ "$rc" != "0" ] || [ ! -s "$D/$v.exe" ]; then
        echo "  FAIL build ($v): the PE build did not compile (rc $rc)"
        grep -m3 "^error" "$D/$v.err" | sed 's/^/      /'
        exit 1
    fi
done
echo "  ok build: the PE build, with and without FOLD_IO_RUN_J2"

# --- run: under wine, each in its own directory (the .tcyr makes its files CWD-relative) ---
_run() {   # $1 = a | j -> $D/$1.out; the exit code in $D/$1.rc
    mkdir -p "$D/w$1" && cp "$D/$1.exe" "$D/w$1/t.exe"
    _rc=0
    ( cd "$D/w$1" && ulimit -c 0; WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' \
        timeout 900 wine t.exe > "$D/$1.out" 2> "$D/$1.err2" ) || _rc=$?
    echo "$_rc" > "$D/$1.rc"
}
_passed() {   # $1 = a | j -> the last summary's "N" when it reports 0 failed, else nothing
    sed -n 's/^\([0-9][0-9]*\) passed, 0 failed.*/\1/p' "$D/$1.out" | tail -1
}
_run a
_run j
if grep -qE 'skip: (fl_alloc\(2\^32 \+ 17\) refused|the 2\^32 \+ 16-byte file could not be made)' "$D/j.out"; then
    echo "SKIP: J2 could not run under wine on this host:"
    grep -E 'skip: .*J2 not run' "$D/j.out" | sed 's/^/      /'
    exit 77
fi
ra=$(cat "$D/a.rc"); rj=$(cat "$D/j.rc")
pa=$(_passed a); pj=$(_passed j)
if [ "$ra" != "0" ] || [ -z "$pa" ]; then
    echo "  FAIL run (corpus build): wine exit $ra, no clean summary"
    grep -hm8 "FAIL" "$D/a.out" "$D/a.err2" | sed 's/^/      /'
    fail=1
elif ! grep -q '^=== J2: ' "$D/j.out"; then
    echo "  FAIL run: the J2 group did not run in the FOLD_IO_RUN_J2 build (exit $rj)"
    grep -E 'skip: J2' "$D/j.out" | sed 's/^/      /'
    fail=1
elif [ "$rj" != "0" ] || [ -z "$pj" ] || [ "$((pj - pa))" != "$j2n" ]; then
    echo "  FAIL run (J2 build): wine exit $rj, summary '$(grep -E '^[0-9]+ passed' "$D/j.out" | tail -1)' — want $((pa + j2n)) passed (the corpus build's $pa + J2's $j2n), 0 failed"
    grep -hm8 "FAIL" "$D/j.out" "$D/j.err2" | sed 's/^/      /'
    fail=1
else
    echo "  ok run: $pj rows hold under wine — the corpus build's $pa and J2's $j2n (hardware: J2 by hand on cass)"
fi

if [ "$fail" != "0" ]; then
    echo "pe_jsonl_read_over_4gib: FAIL"
    exit 1
fi
echo "pe_jsonl_read_over_4gib: PASS"
exit 0
