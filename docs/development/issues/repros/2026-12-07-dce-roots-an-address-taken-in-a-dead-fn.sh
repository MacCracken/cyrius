#!/bin/sh
# repros/2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh
#
# `big_fn` (~9.6 KB of code) is referenced only from `dead_setter`, which nothing
# calls. Built with CYRIUS_DCE=1 on x86_64. Three programs:
#   noaddr       — dead_setter does not mention big_fn
#   addr         — dead_setter takes `&big_fn`
#   closure      — dead_setter builds `|a| big_fn(a)` instead
#
# Measured on cyrius 6.7.18, x86_64 Linux:
#   noaddr     4472 B   big_fn dead: 1
#   addr      12664 B   big_fn dead: 0
#   closure    4472 B   big_fn dead: 1
#
# Expected: `addr` matches `noaddr`. A `&f` inside a dead fn never runs, so it
# cannot create a pointer to f.
#
# Usage: sh 2026-12-07-dce-roots-an-address-taken-in-a-dead-fn.sh

set -eu
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

{
    echo 'var g: i64 = 0;'
    echo 'fn big_fn(x): i64 {'
    i=1
    while [ $i -le 200 ]; do echo "    g = g + x * $i;"; i=$((i + 1)); done
    echo '    return g;'
    echo '}'
    echo 'var hook: i64 = 0;'
} > "$W/head.cyr"
TAIL='fn main(): i64 { return 0; }
var exit_code = main(); syscall(60, exit_code);'

{ cat "$W/head.cyr"; echo 'fn dead_setter(): i64 { hook = 0; return 0; }'; echo "$TAIL"; } > "$W/noaddr.cyr"
{ cat "$W/head.cyr"; echo 'fn dead_setter(): i64 { hook = &big_fn; return 0; }'; echo "$TAIL"; } > "$W/addr.cyr"
{ cat "$W/head.cyr"; echo 'fn dead_setter(): i64 { hook = |a| big_fn(a); return 0; }'; echo "$TAIL"; } > "$W/closure.cyr"

cyrius --version | head -1
for p in noaddr addr closure; do
    note=$(cd "$W" && CYRIUS_DCE=1 CYRIUS_DCE_VERBOSE=1 cyrius build "$p.cyr" "$p" 2>&1)
    printf '%-8s %6d B   big_fn dead: %s\n' "$p" "$(wc -c < "$W/$p")" \
        "$(printf '%s\n' "$note" | grep -c 'dead: big_fn' || true)"
done
