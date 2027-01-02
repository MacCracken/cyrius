#!/bin/sh
# ref_directive_expands.sh — `#ref "file.toml"` must actually emit `var KEY = VALUE;`.
#
# v6.5.22. Found the hard way during the input_buf relocation: `PP_REF_PASS` calls
# `ISREF(S, ...)`, and `ISREF`'s first parameter is a SOURCE BASE, not the state
# pointer. When the source buffer moved off S+0, that one call site kept reading the
# old address, so `#ref` silently stopped expanding — the directive was ignored and
# the keys simply never appeared, surfacing only as `undefined variable 'K'` at the
# USE site with nothing pointing at the preprocessor.
#
# ⛔ THE WHOLE CORPUS MISSED IT: 271/271 tcyr passed against the broken compiler,
# because `#ref` needs an external .toml alongside the source and no .tcyr sets one
# up. That is why this is a shell gate and not a tcyr — the fixture is the point.
#
# Mutation-proven: against a compiler whose `ISREF(S + _SRCB, ...)` is reverted to
# `ISREF(S, ...)`, axis 1 fails with `undefined variable 'K'`.
#
# 6.8.9, axis 4: the file is read whole. Of a file over 16,384 bytes only those were read, without a word: what stood
# behind them was undefined, and the value that the cut went through was another number. In the entry and in an included
# file, each with a #ref of another length beside it.
# mutant: cut_at_16k src/frontend/lex/pp/directive.cyr PP_REF_EMIT "    while (rnr == _pp_refc) {" => "    if (rnr > 16384) { rnr = 16384; }\n    while (rnr == _pp_refc) {" -> "the #ref file is cut"
# mutant: not_read_again src/frontend/lex/pp/directive.cyr PP_REF_EMIT "    while (rnr == _pp_refc) {" => "    while (rnr > _pp_refc) {" -> "the #ref file is cut"
# CHANGELOG [6.8.9], [6.5.22]
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: ref_directive_expands: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$D"' EXIT

pass=0; fail=0

# axis 1 — a scalar key expands and is readable
printf 'K = 7\n' > "$D/r.toml"
printf '#ref "r.toml"\nfn main() { syscall(60, K); return 0; }\n' > "$D/a.cyr"
RC=0
( cd "$D" && cat a.cyr | "$CC" > a.bin 2>a.err ) || RC=$?
if [ "$RC" -ne 0 ]; then
    printf '  FAIL: #ref scalar did not compile: %s\n' "$(grep -m1 error "$D/a.err" | cut -c1-70)"; fail=$((fail+1))
else
    chmod +x "$D/a.bin"; E=0; "$D/a.bin" || E=$?
    if [ "$E" = "7" ]; then printf '  ok: #ref scalar expands (exit=%s)\n' "$E"; pass=$((pass+1))
    else printf '  FAIL: #ref scalar exit=%s (want 7)\n' "$E"; fail=$((fail+1)); fi
fi

# axis 2 — multiple keys all expand, not just the first
printf 'A = 3\nB = 4\n' > "$D/m.toml"
printf '#ref "m.toml"\nfn main() { syscall(60, A * 10 + B); return 0; }\n' > "$D/b.cyr"
RC=0
( cd "$D" && cat b.cyr | "$CC" > b.bin 2>b.err ) || RC=$?
if [ "$RC" -ne 0 ]; then
    printf '  FAIL: #ref multi-key did not compile: %s\n' "$(grep -m1 error "$D/b.err" | cut -c1-70)"; fail=$((fail+1))
else
    chmod +x "$D/b.bin"; E=0; "$D/b.bin" || E=$?
    if [ "$E" = "34" ]; then printf '  ok: #ref multi-key expands (exit=%s)\n' "$E"; pass=$((pass+1))
    else printf '  FAIL: #ref multi-key exit=%s (want 34)\n' "$E"; fail=$((fail+1)); fi
fi

# axis 3 — a source with NO #ref is unaffected (guards against over-correction)
printf 'fn main() { syscall(60, 9); return 0; }\n' > "$D/c.cyr"
RC=0
( cd "$D" && cat c.cyr | "$CC" > c.bin 2>c.err ) || RC=$?
chmod +x "$D/c.bin" 2>/dev/null || true
E=0; "$D/c.bin" || E=$?
if [ "$E" = "9" ]; then printf '  ok: no-#ref source unaffected (exit=%s)\n' "$E"; pass=$((pass+1))
else printf '  FAIL: no-#ref source exit=%s (want 9)\n' "$E"; fail=$((fail+1)); fi

# axis 4 — a file of 20 KB and one of 180 KB: each key has its own value, 1000 and its number
for n in 1000 9000; do awk -v n=$n 'BEGIN { for (i = 0; i < n; i++) printf "k%d_%d = %d\n", n, i, 10000 + i }' > "$D/k$n.toml"; done
awk 'BEGIN { print "fn all(): i64 {\n    var bad = 0;"; split("1000 9000", N, " ")
    for (j = 1; j < 3; j++) for (i = 0; i < N[j]; i += 7) printf "    bad = bad | (k%d_%d ^ %d);\n", N[j], i, 10000 + i
    print "    return bad;\n}\nif (all() == 0) { syscall(60, 42); }\nsyscall(60, 1);" }' > "$D/use.cyr"
{ printf '#ref "k1000.toml"\n#ref "k9000.toml"\n'; cat "$D/use.cyr"; } > "$D/d1.cyr"
{ printf '#ref "k9000.toml"\n#ref "k1000.toml"\n'; cat "$D/use.cyr"; } > "$D/d2.cyr"; printf 'include "d2.cyr"\n' > "$D/d3.cyr"
for f in d1 d3; do
    RC=0; ( cd "$D" && "$CC" < $f.cyr > d.bin 2> d.err ) || RC=$?
    E=0; if [ "$RC" -eq 0 ]; then chmod +x "$D/d.bin"; "$D/d.bin" || E=$?; fi
    w="the entry's"; [ $f = d1 ] || w="an included file's"
    if [ "$E" = 42 ]; then printf '  ok: %s #ref files of 20 and 180 KB are read whole\n' "$w"; pass=$((pass+1))
    else printf '  FAIL: %s: the #ref file is cut: rc %s, exit %s: %s\n' "$w" "$RC" "$E" "$(grep -m1 error "$D/d.err" | cut -c1-100)"; fail=$((fail+1)); fi
done

if [ "$fail" -gt 0 ]; then
    printf 'FAIL: ref-directive-expands — %s assertion(s) failed\n' "$fail"; exit 1
fi
printf 'PASS: ref-directive-expands — %s/%s axes green\n' "$pass" "$pass"
