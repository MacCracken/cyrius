#!/bin/sh
# Gate: every `cyrius init` scaffold artifact is DISCOVERED by its verb.
#
# THE FAMILY. `cyrius init` writes all three corpora to `tests/` — `_tests_rel`
# (programs/cyrius-init.cyr:867-873) hardcodes the literal `"tests/"` for ALL THREE
# extensions, and no `benches/` or `fuzz/` directory is ever created. The three verbs
# each grew their walk independently, so each had to learn `tests/` separately:
#
#   v6.4.72  cyrius test   — hardcoded tests/tcyr/ missed a suite at tests/<name>.tcyr
#   v6.4.78  cyrius bench  — benches/ + tests/bcyr/ only; tests/<name>.bcyr invisible
#   v6.5.6   cyrius fuzz   — fuzz/ only, so a scaffolded tests/<name>.fcyr was NEVER
#                            run: `cyrius init` wrote a harness and `cyrius fuzz` then
#                            reported "No fuzz harnesses found in fuzz/"
#
# The first two shipped UNGATED, which is why the third survived to 6.5.6 — nothing
# asserted the family invariant, only the instances. This gate is the invariant: scaffold
# a project, then require each verb to find its own artifact. A fourth corpus added later
# fails here rather than silently going unrun.
#
# WHY IT MATTERS BEYOND DISCOVERY. A harness that is never discovered is never run, so
# defects in it are invisible — `proj-fcyr` carried a broken exit epilogue (fixed in the
# same v6.5.6 patch) that no consumer could ever have observed, because the file the
# scaffolder wrote was unreachable by the verb meant to run it.
#
# Re-run by programs/dev/mutate.cyr (6.7.22): the scaffolder writing elsewhere; each verb's walk of tests/ dropped
# (the three shipped defects); a flat walk; a directory argument ignored, or run over nothing; an empty
# directory passed; tests/bcyr walked twice; an unopenable target let through.
# mutant: scaffold_elsewhere programs/cyrius-init.cyr _tests_rel "\"tests/\"" => "\"corpus/\"" -> "tests/vprobe.tcyr exists"
# mutant: test_walk cbt/commands/tests.cyr _tests_suite "{ _tests_walk(\"tests\"); }" => "{ _tests_walk(\"tests/tcyr\"); }" -> "src/test.cyr and tests/vprobe.tcyr both ran"
# mutant: bench_walk cbt/commands/benches.cyr _bench_all "_bench_walk_dir(\"tests\", &pass_store, &fail_store, &found_store);" => "" -> "no 'No benchmarks found'"
# mutant: fuzz_walk cbt/commands/fuzz.cyr cmd_fuzz "_fuzz_walk_dir(\"tests\", &pass_store, &fail_store, &found_store);" => "" -> "no 'No fuzz harnesses found'"
# mutant: flat_walk cbt/commands/tests.cyr _corpus_walk_d "if (is_symlink(str_from(full)) == 0) { n = n + _corpus_walk_d(full, cd, depth + 1); }" => "" -> "test tests finds tests/unit/nested.tcyr"
# mutant: argument_ignored cbt/commands/benches.cyr cmd_bench "if (source != 0) {" => "if (source == 1) {" -> "cyrius bench benches/perf runs that subtree alone"
# mutant: argument_unrun cbt/commands/fuzz.cyr cmd_fuzz "_fuzz_walk_dir(source, &pass_store, &fail_store, &found_store);" => "return 0;" -> "cyrius fuzz fuzz/deep runs that subtree alone"
# mutant: empty_passes cbt/commands/benches.cyr cmd_bench "if (load64(&dfound) == 0) {" => "if (load64(&dfound) == 2) {" -> "cyrius bench tests exits non-zero"
# mutant: walked_twice cbt/commands/benches.cyr _bench_all "    _bench_walk_dir(\"tests\", &pass_store, &fail_store, &found_store);" => "    _bench_walk_dir(\"tests\", &pass_store, &fail_store, &found_store);\n    _bench_walk_dir(\"tests/bcyr\", &pass_store, &fail_store, &found_store);" -> "no explicit tests/bcyr walk"
# mutant: target_unchecked cbt/commands/api_doc_vet.cyr _cmd_target_ok "    _err_ctx(verb, t);\n    return 0;" => "    return 1;" -> "doc says error:"
# 6.8.6: the scaffold's lib/ is the whole stdlib. `init` left lib/unicode/ out, and each verb that resolves then listed 89
# files of lib/ as outside the declared footprint: a note for a project that vendors less than the whole.
# mutant: lib_flat programs/cyrius-init.cyr _vendor_dir "            n = n + _vendor_dir(from, dstf, inplace);\n" => "" -> "lib/ is the whole stdlib"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: scaffold_verb_discovery: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

# The tree's CLI and its tools in a throwaway home, the compiler under test beside them: the CLI prefers the cycc
# in its own directory (find_tools, cbt/core.cyr), so run out of build/ it compiled with build/cycc, and
# with no CYRIUS_HOME of check.sh's it read the live store. CHANGELOG [6.7.22]
V=$(tr -d '[:space:]' < VERSION); H="$D/home"; CYRIUS="$H/bin/cyrius"
mkdir -p "$H/bin" "$H/versions/$V" "$H/programs"
for b in cyrius cyrius-init cyrdoc cyaudit cyrfmt cyrlint; do
    [ -x "$ROOT/build/$b" ] && cp "$ROOT/build/$b" "$H/bin/$b" || { echo "FAIL: scaffold-verb-discovery — build/$b not built"; exit 1; }
done
[ -x "$CC" ] && cp "$CC" "$H/bin/cycc" && cp VERSION "$H/VERSION" && printf '%s\n' "$V" > "$H/current" && cp -R lib "$H/versions/$V/lib" \
  && cp -R programs/cyrius-init-templates "$H/programs/cyrius-init-templates" || { echo "FAIL: scaffold-verb-discovery — cannot stage a home with $CC"; exit 1; }
CYRIUS_HOME="$H"; export CYRIUS_HOME

# ── Scaffold once; all axes read the same project. A failed scaffold is axis 0's FAIL rows, so its
# status is not the gate's: `|| true`, or `bash -eo pipefail` ended the gate here with no output.
# CHANGELOG [6.7.19]
( cd "$D" && "$CYRIUS" init vprobe --bin >/dev/null 2>&1 ) || true
P="$D/vprobe"
echo "axis 0 — the scaffolder writes all three corpora (and where):"
for ext in tcyr bcyr fcyr; do
    check "tests/vprobe.$ext exists" "yes" "$([ -f "$P/tests/vprobe.$ext" ] && echo yes || echo no)"
done
mods() { ( cd "$1" 2> /dev/null && find . -name '*.cyr' | LC_ALL=C sort | cksum ); }
check "lib/ is the whole stdlib" "$(mods "$H/versions/$V/lib")" "$(mods "$P/lib")"

# ── AXES 1-3: each verb must FIND its artifact and run it. The verb's own count, whole line: the
# exit code was 0 over nothing, and (6.7.22) the absence of a "nothing found" message is no
# evidence either — axis 1 looked for words `cyrius test` never prints, and axis 2 passed on a CLI
# that stopped at its first error. `cyrius test` runs the manifest's src/test.cyr, then tests/.
run_verb() { ( cd "$P" && timeout 300 "$CYRIUS" "$@" 2>&1 ); }
lines() { printf '%s\n' "$out" | grep -cxF -- "$1" || true; }   # output lines that are exactly $1

echo "axis 1 — cyrius test discovers tests/vprobe.tcyr (v6.4.72):"
out=$(run_verb test || true)
check "src/test.cyr and tests/vprobe.tcyr both ran" 1 "$(lines '2 passed, 0 failed')"
check "no word on lib/ from a new project" 0 "$(printf '%s\n' "$out" | grep -c 'declared footprint' || true)"

echo "axis 2 — cyrius bench discovers tests/vprobe.bcyr (v6.4.78):"
out=$(run_verb bench || true)
check "no 'No benchmarks found'" "0" "$(printf '%s' "$out" | grep -ci 'no benchmarks found' || true)"
check "bench ran tests/vprobe.bcyr, and it alone" "1 1" "$(lines '  tests/vprobe.bcyr') $(lines '=== 1 passed, 0 failed ===')"

echo "axis 3 — cyrius fuzz discovers tests/vprobe.fcyr (v6.5.6 — the one that was broken):"
out=$(run_verb fuzz || true)
check "no 'No fuzz harnesses found'" "0" "$(printf '%s' "$out" | grep -ci 'no fuzz harnesses found' || true)"
check "reports a passing harness" 1 "$(lines '=== 1 passed, 0 failed ===')"

# ── AXIS 4: SUBFOLDERS. A corpus file at any depth must be found, and an explicit
# subfolder argument must be honoured. This is the intended contract and always was;
# `cyrius tests <dir>` has recursed since v6.0.62 and bench/fuzz were simply never
# brought along, so a benchmark under `benches/perf/` silently never ran while the
# command reported success. Top-level-only was a defect, not a design choice — do not
# "fix" this axis back to a flat scan.
echo "axis 4 — a corpus file in a SUBFOLDER is discovered by the bare verb:"
mkdir -p "$P/tests/unit" "$P/benches/perf" "$P/fuzz/deep"
cp "$P/tests/vprobe.tcyr" "$P/tests/unit/nested.tcyr" || true     # no scaffold: axis 0 is already red
cp "$P/tests/vprobe.bcyr" "$P/benches/perf/nested.bcyr" || true
cp "$P/tests/vprobe.fcyr" "$P/fuzz/deep/nested.fcyr" || true
out=$(run_verb bench || true)
check "bench finds benches/perf/nested.bcyr" "1 1" "$(lines '  benches/perf/nested.bcyr') $(lines '=== 2 passed, 0 failed ===')"
out=$(run_verb fuzz || true)
check "fuzz finds fuzz/deep/nested.fcyr" "1 1" "$(printf '%s\n' "$out" | grep -c '^  fuzz/deep/nested.fcyr ' || true) $(lines '=== 2 passed, 0 failed ===')"
out=$(run_verb test tests || true)
# The verb's own line, whole: the scaffolded test's assert summary also says "2 passed" (two
# assertions), so a substring was met with the nested file not found at all (6.7.22).
check "test tests finds tests/unit/nested.tcyr" 1 "$(lines '2 passed, 0 failed')"

echo "axis 5 — an explicit SUBFOLDER argument is honoured (the callout form):"
# 6.7.22: with the count. Each subtree holds ONE of the two files its verb finds bare, so an argument
# that is ignored counts 2 and one that runs nothing (v6.5.6's bench: rc 0, no output) counts none.
for pair in "bench:benches/perf" "fuzz:fuzz/deep" "test:tests/unit"; do
    v=${pair%%:*}; d=${pair##*:}
    rc=0; out=$(run_verb "$v" "$d") || rc=$?
    check "cyrius $v $d runs that subtree alone" "0 1" \
        "$rc $(printf '%s\n' "$out" | grep -cxE '(=== )?1 passed, 0 failed( ===)?' || true)"
done
rm -f "$P/tests/vprobe.bcyr" "$P/tests/vprobe.fcyr"   # axis 6's `bench tests` needs a directory with none

echo "axis 6 — an unusable argument is REFUSED, not silently ignored:"
for pair in "bench:no-such-dir" "fuzz:no-such.fcyr" "bench:tests"; do
    v=${pair%%:*}; a=${pair##*:}
    rc=0; ( cd "$P" && timeout 300 "$CYRIUS" "$v" "$a" >/dev/null 2>&1 ) || rc=$?
    check "cyrius $v $a exits non-zero" 1 "$rc"
done

# ── AXIS 7: no double-count. The walks are now RECURSIVE, so `tests/bcyr` must NOT
# also be walked explicitly — it lives under `tests/` and would be visited twice.
echo "axis 7 — recursion did not introduce a double-count:"
n_bench=$(grep -cE '_bench_walk_dir\("(benches|tests)"' cbt/commands/benches.cyr || true)
check "_bench_walk_dir roots (benches + tests, NOT tests/bcyr)" 2 "$n_bench"
n_bcyr=$(grep -c '_bench_walk_dir("tests/bcyr"' cbt/commands/benches.cyr || true)
check "no explicit tests/bcyr walk" 0 "$n_bcyr"
n_repo=$(ls fuzz/*.fcyr 2>/dev/null | wc -l | tr -d ' ')
n_fl=0; [ "$n_repo" -ge 20 ] && n_fl=1   # a floor, never a pinned count (6.7.22: raised to the 20 there are)
check "fuzz/*.fcyr on disk (floor 20)" 1 "$n_fl"


# ── v6.5.8: ARGUMENT HYGIENE ACROSS THE VERB SURFACE.
# A sweep of all 17 verbs with a bogus target found FIVE that silently ignored it and
# exited 0: coverage, doc, audit, vet and deny. The worst was `doc`, which printed NOTHING
# and returned success — empty output from a doc generator is indistinguishable from "this
# file has no documentation", so a mistyped path read as a finding about the code rather
# than a user error. Same family as the `bench` fail-open fixed at v6.5.7 and the
# `capacity` green-placebo at v6.4.73: a tool that accepts an argument it does not act on
# is worse than one that rejects it, because the output looks like an answer to the
# question that was asked.
#
# ⚠ Exit codes are captured WITHOUT a pipe. `cmd | tail` yields tail's status, not the
# CLI's — that mistake made an earlier run of this very sweep report rc=0 for all 17 verbs
# and conclude, wrongly, that nothing was broken.
echo "verb argument hygiene — a bogus target is rejected, never absorbed:"
CYB="$CYRIUS"
VD=$(mktemp -d) && [ -d "$VD" ] || { echo "FAIL: scaffold_verb_discovery: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
( cd "$VD" && printf '[package]\nname = "vh"\nversion = "0.1.0"\n' > cyrius.cyml )
for v in doc vet deny audit coverage; do
    # `vrc=0; ( … ) || vrc=$?`: each verb FAILS by design here, and `( … ); vrc=$?` ended the gate
    # at the first one under `bash -eo pipefail` (rc 1, no verdict). CHANGELOG [6.7.18]
    vrc=0; ( cd "$VD" && timeout 30 "$CYB" "$v" __no_such_target_xyz__ > vh.out 2>&1 ) || vrc=$?
    check "$v rejects a bogus target" 1 "$([ "$vrc" -ne 0 ] && echo 1 || echo 0)"
    check "$v says error:" 1 "$(grep -c 'error:' "$VD/vh.out" || true)"
done
# The good paths must still work — a rejection that also breaks valid invocations is not a fix.
vrc=0; ( cd "$ROOT" && timeout 60 "$CYB" doc lib/fmt.cyr > "$VD/ok.out" 2>&1 ) || vrc=$?
check "doc on a real file still succeeds" "0 yes" "$vrc $(grep -q 'fmt_int_buf' "$VD/ok.out" && echo yes || echo no)"
rm -rf "$VD"

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: scaffold-verb-discovery — test/bench/fuzz each find what cyrius init writes"
    exit 0
fi
echo "FAIL: scaffold-verb-discovery — $fails assertion(s) failed"
exit 1
