#!/bin/sh
# CYRIUS_DCE=1 refuses a program in which a dead fn that holds a switch jump table follows a longer live fn.
#
# Self-proving: exit 0 when the program builds with CYRIUS_DCE=1 and runs, 1 when it does not.
# Filed with docs/development/issues/2026-12-23-dce-refuses-a-live-fn-after-a-dead-jump-table.md. Usage:
#   sh <this file> [cycc]        cycc defaults to ~/.cyrius/bin/cycc
CC=${1:-$HOME/.cyrius/bin/cycc}
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
cat > "$T/a.cyr" <<'END'
fn live(a, b): i64 {
    if (a == b) { return 1; }
    var s = 0;
    while (a > 0) {
        s = s * 31 + a * 3 + b * 5 - (a ^ b);
        s = s ^ (s >> 7);
        s = s + a * b + (s & 255) * 17;
        a = a - 1;
    }
    return s;
}
fn dead(x): i64 {
    switch (x) {
        case 0: return 10;
        case 1: return 21;
        case 2: return 32;
        case 3: return 43;
        case 4: return 54;
        case 5: return 65;
        case 6: return 76;
        case 7: return 87;
    }
    return 0;
}
fn main(): i64 { return live(3, 4) & 0; }
var r = main();
syscall(231, r);
END
CYRIUS_DCE=1 "$CC" < "$T/a.cyr" > "$T/a" 2> "$T/err" || { cat "$T/err"; exit 1; }
chmod +x "$T/a"
"$T/a" || { echo "built, and exits $?"; exit 1; }
echo "builds and runs"
