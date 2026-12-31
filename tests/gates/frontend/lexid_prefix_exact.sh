#!/bin/sh
# lexid_prefix_exact.sh — v6.5.56. Identifier dedup must be an EXACT compare, not a prefix one.
#
# THE DEFECT (P0, live v6.5.50 → v6.5.55). `LEXID`'s dedup loop walked `klen` bytes of a
# candidate entry and never checked that the STORED entry ENDED there. A shorter identifier that
# is a prefix of a longer one in the same hash bucket therefore matched it and took its pool
# offset, so the two names became ONE symbol:
#     var ah = 7; var ahxaa = 99;   ->  reading `ah` gave 99
# Exit 0, no diagnostic, wrong value. 127 repos under ~/Repos carry at least one colliding pair
# (217 in total), `agnos` among them.
#
# ⭐ WHY IT WAS CORRECT BEFORE .50, AND WHY THAT MATTERS FOR THIS GATE. While `bucket = klen`,
# one chain held exactly one length, so entries in a chain could not differ in length and the
# prefix compare WAS exact. v6.5.50 replaced that with a content hash and removed the invariant
# WITHOUT adding the check it had been standing in for — and left the comment asserting "dedup
# remains an exact byte-compare" in place. A property that holds as a side effect of an unrelated
# invariant is exactly what breaks silently when the invariant moves.
#
# ⛔ THE SELF-HOST FIXPOINT CANNOT DETECT THIS AND MUST NOT BE USED AS THE GATE. cycc's own
# source has ZERO colliding prefix pairs out of 54,089 identifiers, and the aliasing is
# deterministic, so it reproduces identically across generations: the fixpoint stays
# byte-identical while consumer output is wrong. That is why this gate pins the PROPERTY on a
# known-colliding pair instead — the v6.5.36 lesson, applied before it cost a release.
#
# ⚠ Builds the compiler FROM SOURCE: the dedup under test lives in the compiler being built.
#
# ⛔ A NAMED PAIR COLLIDES ONLY UNDER THE KEY IT WAS FOUND WITH. 6.6.9 made the bucket key FNV-1a over the
# whole name: `ah` / `ahxaa` fell into two buckets, the compare under test never ran on them, and this gate
# passed a compiler without it until 6.7.22. Axes 1, 3 and 4 use a pair of TODAY's key (`ah` / `ahdfpz`, bucket
# 1900); axis 2 keeps the consumer's names as met (two buckets today). Axis 6 is not tied to a key: 600 names,
# each a prefix of every longer one, are 179,700 prefix pairs over 16384 buckets, about eleven on one chain
# under a key that spreads them. (A key of the length alone puts none there, and needs no check.) Their letters
# vary: one letter repeated walks a cycle of FNV-1a's low 14 bits, 16384 names long for 'q' (no pair in 600) and
# 64 for 'b', so it says nothing about a spread of names.
#
# The mutants (programs/dev/mutate.cyr; CHANGELOG [6.7.22]): the stored entry's end never checked, caught by
# the named pair and by the ladder.
# mutant: prefix_compare src/frontend/lex/lex.cyr LEXID "if (eq == 1) { if (load8(S + 0xEC00000 + eoff + klen) != 0) { eq = 0; } }" => "" -> "axis1: 'ah' read as 99"
# mutant: prefix_compare_ladder src/frontend/lex/lex.cyr LEXID "if (eq == 1) { if (load8(S + 0xEC00000 + eoff + klen) != 0) { eq = 0; } }" => "" -> "axis6 (shorter first)"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: lexid_prefix_exact: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: lexid_prefix_exact: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL lexid_prefix_exact: no compiler at $CC"; exit 1; }
"$CC" < "$R/src/main.cyr" > "$T/cc" 2>/dev/null || { echo "FAIL lexid_prefix_exact: stage1 build failed"; exit 1; }
chmod +x "$T/cc"

run() {  # $1 = source, $2 = expected exit
  "$T/cc" < "$1" > "$T/p" 2>"$T/e" || { echo "compile-failed"; return; }
  chmod +x "$T/p"; "$T/p"; echo "$?"
}

fail=0

# axis 1 — locals: the shorter name is a prefix of the longer, same bucket.
cat > "$T/a1.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 { var ah = 7; var ahdfpz = 99; syscall(60, ah, 0, 0, 0, 0); return 0; }
EOF
G=$(run "$T/a1.cyr"); [ "$G" = "7" ] || { echo "FAIL lexid_prefix_exact axis1: 'ah' read as $G, expected 7 (bound to 'ahdfpz')"; fail=1; }

# axis 2 — the shape found live in a consumer (whirl's _cli_body / _cli_bodyerr).
cat > "$T/a2.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 { var _cli_body = 11; var _cli_bodyerr = 22; syscall(60, _cli_body, 0, 0, 0, 0); return 0; }
EOF
G=$(run "$T/a2.cyr"); [ "$G" = "11" ] || { echo "FAIL lexid_prefix_exact axis2: '_cli_body' read as $G, expected 11"; fail=1; }

# axis 3 — DECLARATION ORDER REVERSED. The canonical offset is the first occurrence, so the
# longer-first order exercises the other side of the chain walk.
cat > "$T/a3.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 { var ahdfpz = 99; var ah = 7; syscall(60, ah + ahdfpz, 0, 0, 0, 0); return 0; }
EOF
G=$(run "$T/a3.cyr"); [ "$G" = "106" ] || { echo "FAIL lexid_prefix_exact axis3: ah+ahdfpz = $G, expected 106 (7+99)"; fail=1; }

# axis 4 — FUNCTION names, not just variables: the same pool backs both.
cat > "$T/a4.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn ah(): i64 { return 7; }
fn ahdfpz(): i64 { return 99; }
fn main(): i64 { syscall(60, ah(), 0, 0, 0, 0); return 0; }
EOF
G=$(run "$T/a4.cyr"); [ "$G" = "7" ] || { echo "FAIL lexid_prefix_exact axis4: fn 'ah()' returned $G, expected 7"; fail=1; }

# axis 5 — CONTROL, so the gate cannot pass by breaking dedup entirely. Two names that are NOT
# prefixes must still be distinct, and a repeated name must still dedup to one symbol.
cat > "$T/a5.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 {
    var alpha = 3; var beta = 5;
    var s = 0; var i = 0;
    while (i < 4) { s = s + alpha; i = i + 1; }
    syscall(60, s + beta, 0, 0, 0, 0);
    return 0;
}
EOF
G=$(run "$T/a5.cyr"); [ "$G" = "17" ] || { echo "FAIL lexid_prefix_exact axis5 (control): got $G, expected 17 — dedup is broken for NON-prefix names"; fail=1; }

# axis 6 — THE LADDER: qb, qbt, qbtx … 600 globals, each holding its own length and read back. Declared shorter
# first, a later read of a short name meets the longer ones ahead of it on the chain; longer first, its own
# declaration does. The program exits with how many read wrong (200 for more).
ladder() {  # $1 = 1 shorter first, 0 longer first
  awk -v up="$1" 'BEGIN {
    n = 600; s = "q"; x = 7
    for (i = 1; i <= n; i++) { x = (x * 1103 + 12345) % 65536; s = s substr("abcdefghijklmnopqrstuvwxyz", int(x / 64) % 26 + 1, 1); nm[i] = s }
    print "include \"lib/syscalls.cyr\""
    for (i = 1; i <= n; i++) { k = up ? i : n + 1 - i; printf "var %s = %d;\n", nm[k], k }
    print "fn main(): i64 {\n    var wrong = 0;"
    for (i = 1; i <= n; i++) printf "    if (%s != %d) { wrong = wrong + 1; }\n", nm[i], i
    print "    if (wrong > 200) { wrong = 200; }\n    syscall(60, wrong, 0, 0, 0, 0);\n    return 0;\n}" }'
}
ladder 1 > "$T/a6up.cyr"; ladder 0 > "$T/a6dn.cyr"
for o in up dn; do
  [ "$(grep -c '^var q' "$T/a6$o.cyr")" = 600 ] || { echo "FAIL lexid_prefix_exact axis6: the ladder program was not written"; fail=1; }
done
G=$(run "$T/a6up.cyr"); [ "$G" = "0" ] || { echo "FAIL lexid_prefix_exact axis6 (shorter first): $G of 600 nested prefixes read another name's value"; fail=1; }
G=$(run "$T/a6dn.cyr"); [ "$G" = "0" ] || { echo "FAIL lexid_prefix_exact axis6 (longer first): $G of 600 nested prefixes read another name's value"; fail=1; }

[ $fail -eq 0 ] || exit 1
echo "PASS lexid_prefix_exact: prefix pairs stay distinct (locals, consumer shape, both orders, fns, a ladder of 600) + non-prefix control"
exit 0
