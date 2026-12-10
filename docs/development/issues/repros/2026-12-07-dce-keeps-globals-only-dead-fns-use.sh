#!/bin/sh
# repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh
#
# A 4 KiB top-level buffer that only a dead fn touches, built with CYRIUS_DCE=1
# on x86_64. Two programs:
#   without   — `fn main` alone
#   deadbuf   — plus `var _ring: u8[4096];`, written only by a dead fn
#
# Measured on cyrius 6.7.18, x86_64 Linux:
#   without    4456 B   data LOAD filesz 0x000008 memsz 0x001008
#   deadbuf    8552 B   data LOAD filesz 0x001008 memsz 0x002008
#   (deadbuf's note: 1 unreachable fns, the writer)
#
# Expected: deadbuf matches without. The buffer goes with the last live code
# that uses it.
#
# Usage: sh 2026-12-07-dce-keeps-globals-only-dead-fns-use.sh

set -eu
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
TAIL='fn main(): i64 { return 0; }
var exit_code = main(); syscall(60, exit_code);'

printf '%s\n' "$TAIL" > "$W/without.cyr"
printf 'var _ring: u8[4096];\nfn dead_ring_put(b): i64 { store8(&_ring + 7, b); return 0; }\n%s\n' "$TAIL" > "$W/deadbuf.cyr"

cyrius --version | head -1
for p in without deadbuf; do
    ( cd "$W" && CYRIUS_DCE=1 cyrius build "$p.cyr" "$p" >/dev/null 2>&1 )
    printf '%-9s %6d B   ' "$p" "$(wc -c < "$W/$p")"
    readelf -lW "$W/$p" | awk '/LOAD/ && / RW / { printf "data LOAD filesz %s memsz %s\n", $5, $6 }'
done
