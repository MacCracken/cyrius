#!/bin/sh
# bench_include_cost.sh — what `include "lib/<m>.cyr"` ALONE costs a build: compile ms and binary bytes.
#
# 6.7.21 (stdlib pass P0). A program pays for every module it includes whether it calls it or not:
# the compiler lexes, parses and emits the whole closure (DCE is opt-in), so a heavy include is
# compile time and binary size in every consumer. Nothing measured it. One probe per hot module —
# a source that is nothing but `include "lib/<m>.cyr"` — compiled from the repo root (so the
# include resolves as in the tree), plus ws / ws_server / tls (the heaviest closures) and
# `deps_prepend`: every module of this repo's own cyrius.cyml `[deps] stdlib`, the prepend each of
# its builds gets. Compile time is the MIN of $BENCH_INCLUDE_RUNS runs (default 5); the size is
# exact. The stdlib pass's P5 reads the ws rows. CHANGELOG [6.7.21]
#
# Usage: sh benches/bench_include_cost.sh        (CYCC=<compiler> to measure another one)
# Output: `  include/<m>: <ms> ms, <bytes> B` — no " avg", so scripts/bench-history.sh's row parser
# skips it. Exit 1 when any probe fails to compile (named).
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
RUNS=${BENCH_INCLUDE_RUNS:-5}
[ -x "$CC" ] || { echo "error: compiler $CC not found or not executable" >&2; exit 1; }
case "$RUNS" in ''|*[!0-9]*|0) echo "error: BENCH_INCLUDE_RUNS must be a positive integer (got '$RUNS')" >&2; exit 1 ;; esac

# A CHECKED private directory (gates_never_write_tree.sh axis 7): every probe and binary lives here.
D=$(mktemp -d) && [ -d "$D" ] || { echo "error: could not create a private temp directory (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM

MODS="string alloc str fmt vec hashmap hashmap_fast io fs chrono regex sha1 bench unicode/casefold unicode/normalize ws ws_server tls"

# this repo's [deps] stdlib list, read from the manifest (the lines between `stdlib = [` and `]`)
DEPS=$(awk '/^\[deps\]/{on=1; next} /^\[/{on=0} on && /stdlib *= *\[/{l=1} l{print} l && /\]/{exit}' "$ROOT/cyrius.cyml" \
    | tr ',' '\n' | sed -n 's/.*"\([^"]*\)".*/\1/p')
[ -n "$DEPS" ] || { echo "error: no [deps] stdlib list read from $ROOT/cyrius.cyml" >&2; exit 1; }

# probe NAME SOURCE-FILE: min-of-$RUNS compile ms and the binary's bytes
fail=0
probe() {
    name=$1; src=$2
    best=""; i=0
    while [ "$i" -lt "$RUNS" ]; do
        t0=$(date +%s%N)
        if ! (cd "$ROOT" && "$CC" < "$src" > "$D/out" 2> "$D/err"); then
            echo "  FAIL include/$name: does not compile alone"
            grep -m2 '^error' "$D/err" | sed 's/^/      /' || true
            fail=1
            return 0
        fi
        t1=$(date +%s%N)
        ms=$(( (t1 - t0) / 1000000 ))
        if [ -z "$best" ] || [ "$ms" -lt "$best" ]; then best=$ms; fi
        i=$((i + 1))
    done
    echo "  include/$name: $best ms, $(wc -c < "$D/out" | tr -d ' ') B"
}

echo "=== Include cost (min of $RUNS compiles; $CC) ==="
for m in $MODS; do
    f="$D/probe.cyr"
    printf 'include "lib/%s.cyr"\n' "$m" > "$f"
    probe "$m" "$f"
done
f="$D/deps.cyr"
: > "$f"
for m in $DEPS; do printf 'include "lib/%s.cyr"\n' "$m" >> "$f"; done
probe "deps_prepend" "$f"

[ "$fail" -eq 0 ] || exit 1
exit 0
