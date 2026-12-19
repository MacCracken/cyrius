#!/bin/sh
# Gate: `cyrius audit` walks the test/bench/fuzz tree, recursively (v6.5.42).
#
# THE DEFECT. The sweep pushed only `src/` and `programs/` (plus `lib/` in this repo) into its
# directory list, so `tests/`, `benches/` and `fuzz/` were never formatted, linted or checked —
# **the suite that guards the compiler was itself unaudited.** 289 `.tcyr` files, every shell
# gate's fixtures, and every bench.
#
# ⛔ TWO INDEPENDENT HALVES, AND EITHER ALONE STILL REPORTS A CLEAN VERDICT OVER NOTHING:
#   1. SCOPE — `tests/` was not in the list at all.
#   2. DESCENT — the walkers listed each directory and nothing beneath it, and the suite lives
#      at `tests/tcyr/<bucket>/*.tcyr`, TWO levels down. Adding `tests/` to a flat lister finds
#      a directory containing only directories and audits zero files, while the `scope:` banner
#      cheerfully prints "tests".
#   3. EXTENSION — `_aw_is_cyr` matched only `.cyr`. The tail scan is anchored at `len-4`, so
#      "foo.tcyr" ends in "tcyr", not ".cyr", and did NOT fall out of the same check. All three
#      had to change together.
#
# ⭐ AXIS 2 IS THE NON-VACUOUS ONE AND IT IS THE WHOLE POINT. "audit passes" proves nothing
# here — it is exactly what the broken version did. The gate plants a deliberately
# mis-formatted `.tcyr` two levels down and requires audit to FAIL on it, then removes it and
# requires audit to pass. Without that, every fix to this reports success by not looking.
#
# ⛔ v6.6.6 — THE PROBE GOES INTO A SCRATCH COPY OF THE TREE, NEVER INTO tests/. This gate used
# to write its probe to $ROOT/tests/tcyr/lang/ and rely on `rm` + an EXIT trap to take it back
# out — a write-then-restore of the tree it checks, the shape that let syscall_xlat_generated.sh
# restore an EMPTY file over a tracked source at the 6.6.5 close. SIGKILL (a timeout, a dying
# parent) runs no trap: measured in a scratch copy of 6.6.5, a kill ~105 s in left
# `?? tests/tcyr/lang/_audit_scope_probe.tcyr` behind, and a real 6.6.5 check.sh run found one
# left by two killed runs. `cyrius audit` now runs in $WORK/t, a copy of every directory it
# walks plus the manifest and the four tools it resolves from ./build, so the tree is only
# ever READ. tests/gates/toolchain/gates_never_write_tree.sh pins it. CHANGELOG [6.6.6]
#
# ⛔ 6.6.17 — THE SCRATCH TREE CARRIES NO RUNNABLE SUITE. Every `cyrius audit` ends with its
# tests stage (the whole .tcyr corpus, compiled and run) and its bench stage, and this gate ran
# the verb FOUR times, once only to read the scope banner: ~250 s an audit, ~750 s for the gate
# against check.sh's 900 s long deadline, and a TIMEOUT at the 6.6.16 merge under load.
# Measured: fmt+lint+docs are ~7 s of an audit, the tests stage ~243 s. Nothing below reads
# either late stage — the probe is a passing test precisely so the tests stage stays quiet — so
# the copy drops every .tcyr and .bcyr. That leaves the probe the ONLY .tcyr in the tree and
# axis 2 measuring exactly what it did (scope, descent, the .tcyr suffix); axis 1 reads the
# banner off the BASE run instead of an audit of its own. CHANGELOG [6.6.17]
#
# MUTATION (programs/dev/mutate.cyr runs these): tests/ dropped from the scope; the walker not
# descending; the .tcyr suffix not recognised.
# mutant: scope_drops_tests cbt/commands/audit.cyr - "if (is_dir(str_from(\"tests\")) == 1) { vec_push(dirs, str_from(\"tests\")); }" => "" -> "axis 1: audit scope does not include 'tests'"
# mutant: no_descent lib/audit_walk.cyr audit_fmt_walk "if (_awdt == _AW_DT_DIR) {" => "if (0 == 1) {" -> "axis 2: adding a mis-formatted tests/tcyr/lang/*.tcyr moved the fmt count"
# mutant: cyr_suffix_only lib/audit_walk.cyr audit_fmt_walk " || _aw_is_cyr_variant(name) == 1" => "" -> "axis 2: adding a mis-formatted tests/tcyr/lang/*.tcyr moved the fmt count"
# CHANGELOG [6.7.22]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: audit_scope_covers_suite: no compiler at $CC"; exit 1; }
fail() { echo "FAIL: audit_scope_covers_suite: $1"; exit 1; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: audit_scope_covers_suite: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT

# The scratch tree. `_audit_sweep` walks lib/ src/ programs/ tests/ benches/ fuzz/ cbt/ (lib/
# and cbt/ only when cyrius.cyml names the package `cyrius`, so the manifest comes too) and
# resolves cyrfmt/cyrlint/cyrdoc from ./build when ./build/cycc exists. Copies, never links: a
# symlinked subtree would put the tree back under the probe.
T="$WORK/t"
mkdir -p "$T/build" || fail "could not create the scratch tree under $WORK"
for d in lib src programs tests benches fuzz cbt; do
    [ -d "$ROOT/$d" ] || continue
    cp -R "$ROOT/$d" "$T/$d" || fail "could not copy $d/ into the scratch tree (a full TMPDIR?)"
done
for f in cyrius.cyml cyrius.lock VERSION; do
    [ -f "$ROOT/$f" ] || continue
    cp "$ROOT/$f" "$T/$f" || fail "could not copy $f into the scratch tree"
done
cp "$CC" "$T/build/cycc" || fail "could not copy the compiler ($CC) into the scratch tree"
for b in cyrfmt cyrlint cyrdoc; do
    [ -x "$ROOT/build/$b" ] || continue
    cp "$ROOT/build/$b" "$T/build/$b" || fail "could not copy build/$b into the scratch tree"
done
[ -x "$T/build/cyrfmt" ] || fail "build/cyrfmt missing — the fmt stage would print 'skip' and axis 2 could measure nothing"
# No runnable suite in the copy (the 6.6.17 note above). The directories stay, so the scope
# banner still names tests/ and benches/ and the probe still lands two levels down. The strip
# also removes any probe a pre-6.6.6 run left in a working tree, which counted in BASE would
# collapse axis 2's +1 to BASE -> BASE and read as a broken descent (6.6.5).
find "$T/tests" "$T/benches" -type f \( -name '*.tcyr' -o -name '*.bcyr' \) -exec rm -f {} + \
    || fail "could not strip the runnable suite from the scratch tree"
left=$(find "$T/tests" "$T/benches" -type f \( -name '*.tcyr' -o -name '*.bcyr' \) | wc -l)
[ "$left" -eq 0 ] || fail "$left .tcyr/.bcyr file(s) survived the strip — the audit would run them and this gate would be slow again"
PROBE="$T/tests/tcyr/lang/_audit_scope_probe.tcyr"
[ -d "$T/tests/tcyr/lang" ] || fail "tests/tcyr/lang/ is missing from the scratch tree — the probe has nowhere to go"
[ -d "$T/benches" ] || fail "benches/ is missing from the scratch tree — axis 1 could not see it"

# Built from source with the compiler under test — never the installed `cyrius`, which is the last
# release and would test the wrong binary.
( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$WORK/cyrius" ) 2>/dev/null \
    || fail "could not build cbt/cyrius.cyr"
chmod +x "$WORK/cyrius"

# ── axis 2: ⭐ NON-VACUOUS — adding one bad file TWO LEVELS DOWN must move the fmt count ──
# ⚠ Three things this gate cannot do, each learned the hard way on its own earlier versions:
#   1. It cannot assert "audit passes" — the OLD un-widened audit passed too. Until 6.7.20 the
#      tree itself failed the fmt stage (src/main.cyr's predefine ladder, a residual since
#      v6.4.78), and BASE > 0 below leaned on that file; 6.7.20 formatted it, so the copy now
#      carries its own mis-formatted SEED one level down (programs/) and BASE counts it.
#   2. It cannot grep the whole transcript for the probe's name. The first version did, and the
#      match came from `cyrius audit`'s own TEST stage failing an invalid `.tcyr` — so the gate
#      passed with the recursive descent deliberately removed, measuring the test runner rather
#      than the audit walker. The probe is now a VALID test that passes the test stage and is
#      mis-formatted so only fmt objects.
#   3. It cannot require the probe to be NAMED. The fmt stage caps its file list at 20 and
#      prints "… and N more", and widening the scope surfaced ~86 pre-existing unformatted
#      files, so the probe lands past the cap.
# What is left, and is exact: the fmt stage's TOTAL must rise by exactly one when the probe is
# added. That is reached only if the scope includes `tests/`, the walkers descend two levels,
# and `.tcyr` is recognised.
fmt_total() {   # named-lines + the "… and N more" remainder, from an audit transcript
    sec=$(awk '/── fmt ──/{f=1;next} f && /^── /{exit} f' "$1")
    named=$(printf '%s\n' "$sec" | grep -cE '^    [^ …]' || true)
    more=$(printf '%s\n' "$sec" | grep -oE '… and [0-9]+ more' | grep -oE '[0-9]+' || true)
    [ -z "$more" ] && more=0
    echo $((named + more))
}

# ⚠ 6.6.5 — no probe in BASE: the strip above has already removed any stale one from the COPY.
# 6.7.20 — the SEED: BASE must be > 0 for a +1 to be told from a blind fmt section (no lines read
# as 0 failing files), and the tree is cyrfmt-clean now, so the copy is given one mis-formatted
# file of its own, in a directory the walker reads without descending. CHANGELOG [6.7.20]
SEED="$T/programs/_audit_scope_seed.cyr"
[ -d "$T/programs" ] || fail "programs/ is missing from the scratch tree — the seed has nowhere to go"
printf 'fn _ass_seed(a): i64 {\n        return a;\n}\n' > "$SEED" || fail "could not write the seed into the scratch tree"
set +e
( cd "$T" && "$WORK/cyrius" audit > "$WORK/base.out" 2>&1 )
set -e

# ── axis 1: the scope banner names the suite directories (read off the BASE run) ──────
SCOPE=$(grep -m1 '^  scope:' "$WORK/base.out" || true)
[ -n "$SCOPE" ] || fail "axis 1: audit printed no 'scope:' line at all"
for d in tests benches fuzz; do
    echo "$SCOPE" | grep -qw "$d" || fail "axis 1: audit scope does not include '$d' — got: $SCOPE"
done

BASE=$(fmt_total "$WORK/base.out")
[ "$BASE" -gt 0 ] || fail "axis 2 setup: the fmt stage reported 0 failing files with the seed planted, so a +1 delta cannot be measured — the section markers or the cap wording changed and this gate is blind"

cat > "$PROBE" <<'PROBE_EOF'
# valid but deliberately mis-formatted probe for audit_scope_covers_suite.
# It PASSES `cyrius test` (so the test stage stays quiet) and is over-indented by four spaces,
# which cyrfmt normalises — so only the fmt stage objects to it.
include "lib/assert.cyr"
include "lib/syscalls.cyr"
fn _asp_add(a, b): i64 {
        return a + b;
}
fn main(): i64 {
    assert_eq(_asp_add(2, 3), 5, "probe adds");
    var r = assert_summary();
    return r;
}
var ec = main();
syscall(60, ec);
PROBE_EOF

set +e
( cd "$T" && "$WORK/cyrius" audit > "$WORK/bad.out" 2>&1 )
set -e
WITH=$(fmt_total "$WORK/bad.out")
rm -f "$PROBE"
[ "$WITH" -eq $((BASE + 1)) ] \
    || fail "axis 2: adding a mis-formatted tests/tcyr/lang/*.tcyr moved the fmt count $BASE -> $WITH (expected $((BASE + 1))) — the scope banner says 'tests' but nothing two levels beneath it is being read (recursive descent or the .tcyr extension is missing)"

# ── axis 3: the count returns once the probe is removed ───────────────────────────
# Guards the opposite error: a count that drifts on its own would satisfy axis 2 by accident.
set +e
( cd "$T" && "$WORK/cyrius" audit > "$WORK/good.out" 2>&1 )
set -e
AFTER=$(fmt_total "$WORK/good.out")
[ "$AFTER" -eq "$BASE" ] \
    || fail "axis 3: the fmt count did not return to $BASE after the probe was removed (got $AFTER) — it is drifting between runs, so axis 2's +1 proves nothing"

echo "PASS: audit_scope_covers_suite (scope names tests/benches/fuzz; a mis-formatted .tcyr two levels down moves the fmt count $BASE -> $WITH and back — measured in a scratch copy with no runnable suite, the tree is only read)"
