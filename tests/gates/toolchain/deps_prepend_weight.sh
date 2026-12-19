#!/bin/sh
# deps_prepend_weight.sh — 6.7.22 (the stdlib pass's P5, W4). This repo's own `[deps] stdlib` goes in front of every
# program `cyrius build` / `bench` / `fuzz` / `run` compiles here, whether the program calls it or not. unicode/casefold
# and unicode/normalize with their tables were over half of it (537,872 bytes with them, 246,128 without) and no
# program took them from there: each one that calls them includes them.
#
# ROWS  1  the prepend compiles alone, under a byte ceiling
#       2  no program is compiled against a name it defines itself: programs/gen_unicode_data.cyr, which writes those
#          tables, could not be built here (`'_UC_COMPAT_MAX_CPS' is already declared as a top-level const`)
#       3  the prepend still gives what programs take from it: unicode_category, with no include of their own
#
# mutant: casefold_back cyrius.cyml - "\"unicode/_categories_data\"," => "\"unicode/_categories_data\", \"unicode/casefold\"," -> "row 1"
# mutant: normalize_back cyrius.cyml - "\"unicode/_categories_data\"," => "\"unicode/_categories_data\", \"unicode/normalize\"," -> "row 2"
# mutant: categories_gone cyrius.cyml - "    \"unicode/_decode\", \"unicode/categories\", \"unicode/_categories_data\",\n" => "" -> "row 3"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/gate.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: deps_prepend_weight: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: deps_prepend_weight: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
CEIL=300000

awk '/^\[deps\]/{on=1; next} /^\[/{on=0} on && /stdlib *= *\[/{l=1} l{print} l && /\]/{exit}' cyrius.cyml \
    | tr ',' '\n' | sed -n 's/.*"\([^"]*\)".*/include "lib\/\1.cyr"/p' > "$D/pre.cyr"
n=$(wc -l < "$D/pre.cyr")
[ "$n" -ge 15 ] || { echo "FAIL: deps_prepend_weight: only $n leaves read from cyrius.cyml's [deps] stdlib (floor 15)"; exit 1; }

# with_pre <source>: compiled behind the prepend, as `cyrius build` feeds it; sets rc
with_pre() {
    rc=0; { cat "$D/pre.cyr"; echo '#@srcline'; cat "$1"; } | "$CC" > "$D/out" 2> "$D/err" || rc=$?
    [ -s "$D/out" ] || rc="$rc, no output"
}
: > "$D/empty.cyr"
with_pre "$D/empty.cyr"
sz=$(wc -c < "$D/out")
if [ "$rc" = 0 ] && [ "$sz" -le "$CEIL" ]; then ok "row 1: the $n leaves alone are $sz bytes (ceiling $CEIL)"
else bad "row 1: the $n leaves alone: rc $rc, $sz bytes (ceiling $CEIL)"; fi
with_pre programs/gen_unicode_data.cyr
if [ "$rc" = 0 ]; then ok "row 2: programs/gen_unicode_data.cyr builds behind the prepend"
else bad "row 2: programs/gen_unicode_data.cyr: rc $rc, $(grep -m1 '^error' "$D/err")"; fi
printf 'alloc_init();\nsyscall(60, unicode_category(65) != unicode_category(97));\n' > "$D/cat.cyr"
with_pre "$D/cat.cyr"
got=-; if [ "$rc" = 0 ]; then chmod +x "$D/out"; got=0; "$D/out" || got=$?; fi
if [ "$rc/$got" = 0/1 ]; then ok "row 3: unicode_category comes from the prepend (A and a differ)"
else bad "row 3: unicode_category from the prepend: rc $rc exit $got, $(grep -m1 -E '^(error|warning)' "$D/err")"; fi

if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: deps_prepend_weight: $GATE_FAILS of 3 rows failed"; exit 1; fi
echo "PASS: deps_prepend_weight: this repo's [deps] prepend is $sz bytes, collides with none of its programs, and keeps unicode_category"
