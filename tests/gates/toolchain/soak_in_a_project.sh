#!/bin/sh
# tests/gates/toolchain/soak_in_a_project.sh — 6.8.8
#
# `cyrius soak [N]` IN A PROJECT THAT IS NO COMPILER'S runs the project's tests N times, as `cyrius test` runs them, and then the .scyr
# harnesses. It compiled the project's `src/main.cyr` as if it were a compiler, ran that program with its source on stdin and called the
# iteration failed: exit 1, however the tests and the harnesses went.
# docs/development/issues/archived/2026-12-30-small-finds-of-the-documentation-sweep.md, item 4. In a compiler's tree (`src/main_cx.cyr` stands in it)
# an iteration is the self-host and tests/tcyr, as before: cyrius_soak_describes_failures.sh, walkers_fail_closed_unreadable_dir.sh.
#
# ROWS: each program prints a mark, so that what ran is counted, not read off the verdict.
#   1  two iterations: each runs the test, none the project's own program; the harness runs once, exit 0
#   2  a test that fails is a failed iteration, and exit 1; the next iteration runs all the same
#   3  [test] modules and defines reach the tests (they do under `cyrius test`), and not the harness
#   4  a declared [test] files entry runs in each iteration, once
#   5  a project with a harness and no test: the harness decides, 0 and 1
#   6  neither: refused by name, exit 1
#   7  the tree of a compiler is told by src/main_cx.cyr: with it the self-host step is there again
#
# mutant: project_is_a_compiler cbt/build.cyr _is_compiler_tree "return file_exists(\"src/main_cx.cyr\");" => "return 1;" -> "1: rc "
# mutant: failed_iteration_passes cbt/commands/soak_smoke.cyr _soak_project "        if (r != 0) { bad = bad + 1; }\n" => "" -> "2: rc "
# mutant: no_test_scope cbt/manifest.cyr _tc_scope_verb "    if (streq(verb, \"soak\") == 1) { return 1 - _is_compiler_tree(); }\n" => "" -> "3: rc "
# mutant: harness_is_a_test cbt/commands/soak_smoke.cyr cmd_soak "        _test_scope = 0;" => "" -> "3: rc "
# mutant: harness_has_the_tests_defines cbt/commands/soak_smoke.cyr cmd_soak "        _defines = defs;" => "" -> "3: rc "
# mutant: counts_carry_over cbt/commands/tests.cyr _tests_suite "    _pass = 0; _fail = 0; _test_skip = 0;\n" => "" -> "2: rc "
# mutant: nothing_is_green cbt/commands/soak_smoke.cyr _soak_harnesses "    if (soak_fail < 0 && scyr_found == 0 && scyr_fail == 0) {" => "    if (1 == 2) {" -> "6: rc "
set -u
G=soak_in_a_project
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$(pwd)/$CC ;; esac
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
fails=0
rows=0
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" || { echo "FAIL: $G: cbt/cyrius.cyr does not build"; tail -3 "$W/build.err"; exit 1; }
chmod +x "$W/cyrius"
mkdir -p "$W/home/bin" && cp "$CC" "$W/home/bin/cycc" || { echo "FAIL: $G: could not stage the compiler"; exit 1; }

# prog <path> <marker> <exit>; proj <name> <manifest lines>
prog() { mkdir -p "$(dirname "$1")"; printf 'syscall(1, 1, "MARK-%s\\n", %d);\nsyscall(60, %d);\n' "$2" $((${#2} + 6)) "$3" > "$1"; }
proj() { mkdir -p "$W/$1"; printf '[package]\nname = "%s"\nversion = "0.1.0"\n\n%b' "$1" "$2" > "$W/$1/cyrius.cyml"; prog "$W/$1/src/main.cyr" main 7; }
soak() { d=$1; shift; RC=0; ( cd "$W/$d" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 120 "$W/cyrius" soak "$@" ) > "$W/out" 2>&1 < /dev/null || RC=$?; }
n() { grep -c "$1" "$W/out" || true; }
# row <id> <what> <wanted> <got>
row() {
    if [ "$3" = "$4" ]; then rows=$((rows + 1)); echo "  ok $1: $2"
    else fails=$((fails + 1)); echo "  FAIL: $1: rc and counts [$4], want [$3]: $2"; sed 's/^/      /' "$W/out" | head -12; fi
}

proj p1 ''; prog "$W/p1/tests/a.tcyr" test 0; prog "$W/p1/tests/scyr/h.scyr" harness 0
soak p1 2
row 1 "two iterations of the tests, then the harness" "0 2 1 0 1" "$RC $(n '^MARK-test$') $(n 'MARK-harness$') $(n MARK-main) $(n '^=== soak complete: 2/2 passed, 0 failed ===$')"

proj p2 ''; prog "$W/p2/tests/deep/a.tcyr" test 3; prog "$W/p2/tests/b.tcyr" other 0; prog "$W/p2/soak/h.scyr" harness 0
soak p2 2
row 2 "a failing test fails its iteration" "1 2 2 1 1 2" "$RC $(n '^MARK-test$') $(n '^MARK-other$') $(n 'MARK-harness$') $(n '^=== soak complete: 0/2 passed, 2 failed ===$') $(n '^1 passed, 1 failed$')"

proj p3 '[test]\nmodules = ["src/m.cyr"]\ndefines = ["WANTED"]\n'
echo 'fn from_module(): i64 { return 0; }' > "$W/p3/src/m.cyr"
mkdir -p "$W/p3/tests/scyr"
printf '#ifdef WANTED\nsyscall(1, 1, "MARK-test\\n", 10);\nsyscall(60, from_module());\n#endif\nsyscall(60, 4);\n' > "$W/p3/tests/a.tcyr"
printf '#ifdef WANTED\nsyscall(60, 5);\n#endif\nfn from_module(): i64 { return 6; }\nsyscall(1, 1, "MARK-harness\\n", 13);\nsyscall(60, from_module() - 6);\n' > "$W/p3/tests/scyr/h.scyr"
soak p3 1
row 3 "[test] reaches the tests, not the harness" "0 1 1 1 0" "$RC $(n '^MARK-test$') $(n 'MARK-harness$') $(n '^=== soak complete: 1/1 passed') $(n warning)"

proj p4 '[test]\nfiles = ["src/check.cyr", "tests/a.tcyr"]\n'; prog "$W/p4/src/check.cyr" declared 0; prog "$W/p4/tests/a.tcyr" test 0
soak p4 3
row 4 "a declared file runs in each iteration" "0 3 3 1" "$RC $(n '^MARK-declared$') $(n '^MARK-test$') $(n '^=== soak complete: 3/3 passed')"

proj p5 ''; prog "$W/p5/tests/scyr/h.scyr" harness 0
soak p5 2; r5="$RC $(n 'MARK-harness$') $(n MARK-main)"
prog "$W/p5/tests/scyr/i.scyr" bad 1
soak p5 2
row 5 "a harness and no test: the harness decides" "0 1 0 / 1 1 1" "$r5 / $RC $(n 'MARK-harness$') $(n 'MARK-bad$')"

proj p6 ''
soak p6 1
row 6 "nothing to run is refused by name" "1 1 0" "$RC $(n '^error: soak: nothing to run (looked for .tcyr under tests/, and for .scyr under tests/scyr/ and soak/, recursively)$') $(n MARK-main)"

proj p7 ''; prog "$W/p7/tests/a.tcyr" test 0; : > "$W/p7/src/main_cx.cyr"
soak p7 1
row 7 "in a compiler's tree the self-host comes first" "1 1 0" "$RC $(n 'FAIL: self-host step 2 exited 7') $(n '^MARK-test$')"

echo
if [ "$fails" != 0 ]; then echo "FAIL: $G — $fails of $((rows + fails)) rows"; exit 1; fi
if [ "$rows" -lt 7 ]; then echo "FAIL: $G — $rows rows, fewer than 7"; exit 1; fi
echo "PASS: $G — $rows rows: in a project that is no compiler's, soak runs the project's tests"
