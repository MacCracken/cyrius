#!/bin/sh
# Gate: the cross-OS lib-test runner must not score a PASS for a binary that ran nothing
# (6.6.6, review fix to bite 19f's .tcyr).
#
# THE DEFECT. scripts/cross-os-libtest-runner.sh is the leg that executes tests/tcyr/crossos/
# on real ecb / ach / cass / pi, and it graded by EXIT CODE alone. A process that executes no
# user code at all exits 0, so "the compiler emitted a binary that does nothing" and "every
# assertion passed" were the same verdict.
#
# That is not hypothetical. MEASURED on the 6.6.5 compiler (a968ed07's build/cycc),
# tests/tcyr/crossos/macro_expansion_with_include.tcyr compiles rc 0 to a 43,512-byte binary
# that prints NOTHING and exits 0 — a PASS scored over the exact preprocessor defect the file
# is named for. The macro pass had replaced the `#ifdef`-filtered source with its own
# unfiltered input and truncated it at the 1 MB helper window, so the whole top-level program
# was gone: assertions, summary line, exit syscall and the file's own `var rc = 92;` seed
# alike. No in-file trick can catch that, because the trick is part of the text that vanished.
# The judgement has to come from outside the binary.
#
# THE CONTRACT NOW ENFORCED. Every .tcyr ends in `assert_summary()`, which prints
# "N passed, M failed (T total)" to stdout. The runner captures stdout and, for a test file
# that calls assert_summary, requires that line with N >= 1. The requirement is DERIVED from
# the test file rather than listed here, so it cannot rot when a test is renamed. Measured
# over the whole corpus at 6.6.6: 332 of 333 .tcyr call assert_summary and all 332 print a
# line with N >= 1; the one that does not (tests/tcyr/frontend/struct_sid_20_21_field.tcyr)
# opts itself out by not calling it, and is not in the crossos set. Row D pins that opt-out.
#
# HOW THE ROWS ARE BUILT, stated plainly because row B is a SIMULATION. The runner's input is
# (test source, binary behaviour). Row B supplies a source whose text contains
# `assert_summary(` and a program that prints nothing and exits 0 — i.e. exactly the pair the
# 6.6.5 compiler produced for macro_expansion_with_include.tcyr, reproduced without needing a
# historical compiler in the gate. It is the runner that is under test here, not the
# preprocessor; the preprocessor's own detector is
# tests/gates/frontend/macro_pass_preserves_ifdef_filtering.sh.
#
# EXPECTED VALUES are computed a DIFFERENT WAY from the actual: each row's expectation is the
# runner's own `__LIBTEST_SUMMARY__ <pass> <fail>` pair, which the runner counts by walking
# the directory, while the gate states the pair from the number of files it planted.
#
# MUTATION LEDGER (6.6.6 — the mutant is a scratch COPY of the runner with the summary check
# deleted, i.e. the shape the runner shipped in before this fix):
#   1. summary check removed  -> row B reports "1 0" (a PASS for the silent binary) -> RED
#   2. real runner            -> GREEN (4 rows)
#
# 6.6.11 — THE SUMMARY MUST ALSO SAY `0 failed`. The runner read N from the summary and
# ignored M, so a binary that PRINTED `1 passed, 1 failed` and exited 0 scored PASS. Rows E
# and F are that pair: E is the real main-twice shape (`fn main` + a top-level `main();` —
# the executable epilogue auto-calls a defined main as well, so the process exits with the
# second run's `return 0`; crossos/derive_accessor_widths.tcyr shipped in that shape), F is
# the explicit `assert_summary(); syscall(60, 0);` shape platform/pwd_grp.tcyr shipped in.
# MUTATION (6.6.11, run on every invocation as row N): a copy of the runner with the M==0
# branch deleted reports "1 0" for row E -> the ledger is a measurement, not a claim.
#
# 6.7.21 — A SKIP IS A SKIP. lib/assert.cyr's assert_skip tallies a row that cannot run on this
# host apart (`N passed, M failed, K skipped (T total)`, N real passes only). The runner grades a
# clean exit whose last summary reads `0 passed, 0 failed, K skipped` (K >= 1) SKIP: the summary's
# THIRD field (`__LIBTEST_SUMMARY__ <pass> <fail> <skip>`), named in `__LIBTEST_SKIPPED__`, and
# every file's real-assertion count goes back as `TCYR_REAL <host> <relpath> <N>` ($5 names the
# host) for the release gate's union. Rows G (skip only -> 0 0 1), H (a real row and a skip ->
# 1 0 0), I (skip only, exit 3 -> 0 1 0); the TCYR_REAL lines of rows A, G and H. MUTANT READERS
# (each run on every invocation as rows P and Q, each must misgrade the skip-only file): a skip
# counted as a pass -> "1 0 0"; the K field ignored (the `_nk=` read deleted) -> "0 1 0". THE CASS
# LEG: scripts/cross-os-selfhost.sh's own copy of the rule (`_co_tcyr_grade`, extracted) over the
# same shapes, CRLF output included, and its two mutant readers.
#
# 6.8.1 — THE RUNNER CAN RUN A LIST. LT_LIST names the files (scripts/qemu-corpus.sh gives each of its jobs one). A list
# it cannot read, or a path in it that is not there, must give no summary (rows L1 - L3), which the caller refuses.
# CHANGELOG [6.8.1]
# mutant: list_ignored scripts/cross-os-libtest-runner.sh - "if [ -n \"${LT_LIST:-}\" ]; then" => "if false; then" -> "row L1"
# mutant: listed_file_missing scripts/cross-os-libtest-runner.sh - "[ -f \"$t\" ] || { echo \"__LIBTEST_NOFILE__ $t\"; exit 3; }" => ":" -> "row L2"
# 6.8.2 — THE WHOLE CORPUS HAS ITS FLOOR HERE TOO. The leg compared the host's count with its own, never with
# tests/tcyr/CORPUS_FLOOR: a reader blind on both sides gave a small LIBTEST_OK. Rows R1 - R5 run `_co_corpus_floor`,
# extracted, and read that the leg asks it before it says `corpus: ALL`. CHANGELOG [6.8.2]
# mutant: floor_unread scripts/cross-os-selfhost.sh _co_corpus_floor "[ \"$1\" -ge \"$_cfl\" ]" => "true" -> "row R1"
# mutant: floor_not_a_number scripts/cross-os-selfhost.sh _co_corpus_floor "return 1 ;; esac" => "return 0 ;; esac" -> "row R4"
# mutant: floor_not_asked scripts/cross-os-selfhost.sh - "    _co_corpus_floor \"$SEL_N\" || exit 1\n" => "" -> "row R5"
# 6.8.2 — A FILE THAT DOES NOT COMPILE IS A FAILURE, BY NAME. The 6.8.1 board leg had two classes of files riscv64 could
# not build yet, counted apart. Every file compiles there now, so a class for the others would only hide one that stopped.
# Row J: a file the compiler refuses, beside one that passes, is failed and named, on every host the runner serves.
# CHANGELOG [6.8.2]
# mutant: unbuilt_file_passed_over scripts/cross-os-libtest-runner.sh - "    [ -s _lt ] || ok=0\n" => "    [ -s _lt ] || { sk=$((sk + 1)); continue; }\n" -> "row J"
# 6.8.5 — A FAILING FILE'S OUTPUT COMES BACK. The next file wrote over it, and the leg named the file alone: a red on pi that
# did not come back could not be explained. The FAIL lines, the last lines, and a refused file's error go back as
# `__LIBTEST_SAID__ <relpath>: <line>`, and both callers print them. Rows C, E, J (what is said), B (nothing was), A (a file
# that passes says nothing), T (the callers). It says first how the run ended: an exit, a signal (K), the limit, or a compile that
# was refused. CHANGELOG [6.8.5]
# mutant: signal_reads_as_an_exit scripts/cross-os-libtest-runner.sh - "        129|1[3-5][0-9]) echo" => "        999) echo" -> "row K"
# mutant: failing_file_not_said scripts/cross-os-libtest-runner.sh - " _said \"$rel\" \"$rc\"; fi" => " fi" -> "row C"
# mutant: compile_error_dropped scripts/cross-os-libtest-runner.sh - "$CC_CMD > _lt 2>_ltout" => "$CC_CMD > _lt 2>/dev/null" -> "row J"
# mutant: selfhost_leg_does_not_print scripts/cross-os-selfhost.sh - "sed -n 's/^__LIBTEST_SAID__ /    /p'" => "sed -n ''" -> "row T"
# mutant: qemu_corpus_does_not_print scripts/qemu-corpus.sh - "sed -n 's/^__LIBTEST_SAID__ /    /p'" => "sed -n ''" -> "row T"
#
# 6.8.6 — THE CORPUS IS COMPILED AS `cyrius test` COMPILES IT, without its dead code, and the switch is for the compiler
# alone. Rows U: the command that each POSIX leg hands the runner, taken from the script; cass's line, on which `set` holds
# for the test too unless it is taken back.
# mutant: leg_compiles_plain scripts/cross-os-selfhost.sh - "ach) LT_CC='CYRIUS_DCE=1 ./r1';" => "ach) LT_CC='./r1';" -> "row U ach"
# mutant: cass_switch_left scripts/cross-os-selfhost.sh - "&& set CYRIUS_DCE=&& $WLT >" => "&& $WLT >" -> "row U cass"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC="${CYCC:-$ROOT/build/cycc}"
RUNNER="$ROOT/scripts/cross-os-libtest-runner.sh"
[ -x "$CC" ] || { echo "FAIL: crossos_runner_rejects_a_silent_binary: $CC missing"; exit 1; }
[ -f "$RUNNER" ] || { echo "FAIL: crossos_runner_rejects_a_silent_binary: runner missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
NFAIL=0
NROWS=0
bad() { echo "  FAIL: $1"; NFAIL=$((NFAIL + 1)); }

# A throwaway HOME: the runner cd's to ~/_cyaud, so HOME is what points it at the staged tree.
mkdir -p "$D/_cyaud/lib"
cp "$ROOT"/lib/*.cyr "$D/_cyaud/lib/"
cp "$CC" "$D/_cyaud/cc"

# A file that really asserts and really prints its summary.
REAL='include "lib/assert.cyr"\nvar r1 = assert_eq(2 + 2, 4, "arithmetic");\nvar rc = assert_summary();\nsyscall(60, rc);\n'
# A file whose TEXT calls assert_summary( but whose program prints nothing and exits 0 — the
# 6.6.5 macro-pass outcome, reproduced without a historical compiler.
SILENT='# a dropped program: the text below would have run assert_summary() and exited on it\nsyscall(60, 0);\n'
# A file that asserts, prints its summary, and FAILS — the exit-code leg must still work.
FAILING='include "lib/assert.cyr"\nvar r1 = assert_eq(2 + 2, 5, "deliberately wrong");\nvar rc = assert_summary();\nsyscall(60, rc);\n'
# A file that never mentions assert_summary: silent, exit 0, and legitimately a PASS.
OPTOUT='var q = 0;\nsyscall(60, q);\n'
# 6.6.11: main runs twice (the epilogue auto-calls a defined main), prints `1 passed, 1 failed`
# on the top-level run, and the process exits 0 from the second run's `return 0`.
TWICE='include "lib/assert.cyr"\nfn main() {\n    assert_eq(2 + 2, 4, "right");\n    assert_eq(2 + 2, 5, "deliberately wrong");\n    return 0;\n}\nmain();\nvar rc = assert_summary();\n'
# 6.6.11: prints its failing summary, then exits with a literal 0.
EXIT0='include "lib/assert.cyr"\nvar r1 = assert_eq(2 + 2, 4, "right");\nvar r2 = assert_eq(2 + 2, 5, "deliberately wrong");\nvar rc = assert_summary();\nsyscall(60, 0);\n'
# 6.7.21: every row an assert_skip; a real row beside a skip; every row a skip, then exit 3.
SKIPONLY='include "lib/assert.cyr"\nvar s1 = assert_skip("this host has no frob route: the frob row");\nvar rc = assert_summary();\nsyscall(60, rc);\n'
SKIPMIX='include "lib/assert.cyr"\nvar r1 = assert_eq(2 + 2, 4, "arithmetic");\nvar s1 = assert_skip("this host has no frob route: the frob row");\nvar rc = assert_summary();\nsyscall(60, rc);\n'
SKIPEXIT3='include "lib/assert.cyr"\nvar s1 = assert_skip("this host has no frob route: the frob row");\nvar rc = assert_summary();\nsyscall(60, 3);\n'

# 6.8.5: a signal ends it before its summary.
FAULTS='include "lib/assert.cyr"\nvar r1 = assert_eq(2 + 2, 4, "right");\nstore64(0, 1);\nvar rc = assert_summary();\nsyscall(60, rc);\n'

# 6.8.2: the compiler refuses it.
BROKEN='include "lib/assert.cyr"\nvar r1 = assert_eq(not_declared_anywhere, 4, "never compiled");\nvar rc = assert_summary();\nsyscall(60, rc);\n'

# _row <id> <dir> <want-pass> <want-fail> <runner> <file-spec>...
# Each file-spec is "name:BODYVAR". The summary's third field (6.7.21's skip count) must equal
# $_WS (0 unless a row sets it).
_WS=0
_row() {
    NROWS=$((NROWS + 1))
    _id=$1; _dir=$2; _wp=$3; _wf=$4; _rn=$5
    shift 5
    rm -rf "$D/_cyaud/tests/tcyr/$_dir"
    mkdir -p "$D/_cyaud/tests/tcyr/$_dir"
    for _spec in "$@"; do
        _nm=${_spec%%:*}; _bv=${_spec#*:}
        eval "_body=\$$_bv"
        printf '%b' "$_body" > "$D/_cyaud/tests/tcyr/$_dir/$_nm.tcyr"
    done
    set +e
    _out=$(cd "$D/_cyaud" && HOME="$D" sh "$_rn" './cc' 0 "$_dir" . fixturehost 2>&1)
    set -e
    _sum=$(printf '%s\n' "$_out" | grep '__LIBTEST_SUMMARY__' | tail -1)
    [ -n "$_sum" ] || { bad "row $_id: the runner produced no summary at all"; return 0; }
    _gp=$(printf '%s\n' "$_sum" | awk '{print $2}')
    _gf=$(printf '%s\n' "$_sum" | awk '{print $3}')
    _gs=$(printf '%s\n' "$_sum" | awk '{print $4}')
    [ "$_gp" = "$_wp" ] || bad "row $_id: $_gp passed, want $_wp"
    [ "$_gf" = "$_wf" ] || bad "row $_id: $_gf failed, want $_wf"
    [ "${_gs:-none}" = "$_WS" ] || bad "row $_id: skipped field '${_gs:-none}', want $_WS"
    _ROW_OUT=$_out
}
# _real <id> <relpath> <want-N> — the TCYR_REAL line the last row printed for <relpath>.
_real() {
    _rl=$(printf '%s\n' "$_ROW_OUT" | grep -E "^TCYR_REAL fixturehost $2 [0-9]+$" || true)
    [ "$_rl" = "TCYR_REAL fixturehost $2 $3" ] || bad "row $1: want 'TCYR_REAL fixturehost $2 $3', got '$_rl'"
}

# A — a genuine test passes, so the check is not a blanket refusal.
_row A ga 1 0 "$RUNNER" "good:REAL"
_real A ga/good.tcyr 1
_quiet() { if printf '%s\n' "$_ROW_OUT" | grep -q "^__LIBTEST_SAID__ $2"; then bad "row $1: a file that passed is quoted"; fi; }
_says() {   # $1 = id, $2 = relpath, $3 = a text one of its __LIBTEST_SAID__ lines holds
    printf '%s\n' "$_ROW_OUT" | grep "^__LIBTEST_SAID__ $2: " > "$D/said" || true
    grep -qF "$3" "$D/said" || bad "row $1: what $2 said does not come back: want '$3', got '$(head -3 "$D/said" | tr '\n' '|')'"
}
_quiet A ga/good.tcyr
# B — THE ROW THIS GATE EXISTS FOR: exit 0, no output, and the source says it asserts.
_row B gb 0 1 "$RUNNER" "silent:SILENT"
printf '%s\n' "$_ROW_OUT" | grep -q 'printed NO assert summary' \
    || bad "row B: the failure does not say the binary printed no summary"
_says B gb/silent.tcyr "(nothing was printed)"
# C — the exit-code leg is untouched: a test that runs and FAILS is still a failure.
_row C gc 0 1 "$RUNNER" "failing:FAILING"
_says C gc/failing.tcyr "deliberately wrong"
_says C gc/failing.tcyr "0 passed, 1 failed"
_says C gc/failing.tcyr "(exit 1)"
_row K gk 0 1 "$RUNNER" "faults:FAULTS"
_says K gk/faults.tcyr "(ended by signal 11, exit 139)"
# D — a file that never calls assert_summary is not subject to the check (the corpus has one).
_row D gd 1 0 "$RUNNER" "optout:OPTOUT"
# E — 6.6.11: `1 failed` in the summary, exit 0 via main-twice. Must be a failure.
_row E ge 0 1 "$RUNNER" "twice:TWICE"
printf '%s\n' "$_ROW_OUT" | grep -q 'assert summary reports 1 failed' \
    || bad "row E: the failure does not name the summary's failed count"
# F — 6.6.11: `1 failed` in the summary, exit 0 via a literal `syscall(60, 0)`.
_row F gf 0 1 "$RUNNER" "exit0:EXIT0"
# G — 6.7.21: every row an assert_skip -> a SKIP: neither passed nor failed, named, N = 0.
_WS=1
_row G gg 0 0 "$RUNNER" "skiponly:SKIPONLY"
_WS=0
printf '%s\n' "$_ROW_OUT" | grep -qx '__LIBTEST_SKIPPED__ gg/skiponly.tcyr' \
    || bad "row G: the skip is not named in __LIBTEST_SKIPPED__"
_real G gg/skiponly.tcyr 0
# H — 6.7.21: one real row beside a skip passes, N = 1.
_row H gh 1 0 "$RUNNER" "skipmix:SKIPMIX"
_real H gh/skipmix.tcyr 1
# I — 6.7.21: every row a skip, but the process exits 3 -> a failure, never a SKIP.
_row I gi 0 1 "$RUNNER" "skipexit3:SKIPEXIT3"
# J — 6.8.2: a file that does not compile is a failure and named; the one beside it still counts.
_row J gj 1 1 "$RUNNER" "broken:BROKEN" "good:REAL"
printf '%s\n' "$_ROW_OUT" | grep -qx '__LIBTEST_FAILED__ gj/broken.tcyr' \
    || bad "row J: the file that does not compile is not named in __LIBTEST_FAILED__"
_says J gj/broken.tcyr "not_declared_anywhere"
_says J gj/broken.tcyr "(it does not compile)"
_quiet J gj/good.tcyr
# T — 6.8.5: both callers print those lines.
for _cl in cross-os-selfhost.sh qemu-corpus.sh; do
    NROWS=$((NROWS + 1))
    grep -qF "sed -n 's/^__LIBTEST_SAID__ /    /p'" "$ROOT/scripts/$_cl" || bad "row T: $_cl does not print what a failing file said"
done

# L — 6.8.1: LT_LIST runs what it names and nothing else; what it cannot run it never sums up.
printf 'tests/tcyr/gl/good.tcyr\n' > "$D/_cyaud/lt_one"
printf 'tests/tcyr/gl/good.tcyr\ntests/tcyr/gl/gone.tcyr\n' > "$D/_cyaud/lt_gone"
: > "$D/_cyaud/lt_empty"
export LT_LIST=lt_one
_row L1 gl 1 0 "$RUNNER" "good:REAL" "bad:FAILING"
unset LT_LIST
printf '%s\n' "$_ROW_OUT" | grep -q '^TCYR_REAL fixturehost gl/bad' && bad "row L1: a file the list does not name ran"
_nolist() {   # $1 = id, $2 = the list, $3 = what the runner must say
    NROWS=$((NROWS + 1))
    set +e
    _out=$(cd "$D/_cyaud" && HOME="$D" LT_LIST="$2" sh "$RUNNER" './cc' 0 gl . fixturehost 2>&1); _lrc=$?
    set -e
    [ "$_lrc" != 0 ] || bad "row $1: exit 0"
    printf '%s\n' "$_out" | grep -q '__LIBTEST_SUMMARY__' && bad "row $1: a summary for a list it could not run"
    printf '%s\n' "$_out" | grep -qxF "$3" || bad "row $1: want '$3', got '$(printf '%s' "$_out" | head -2 | tr '\n' ' ')'"
    return 0
}
_nolist L2 lt_gone "__LIBTEST_NOFILE__ tests/tcyr/gl/gone.tcyr"
_nolist L3 lt_empty "__LIBTEST_NOLIST__ lt_empty"

# R — 6.8.2: scripts/cross-os-selfhost.sh's `_co_corpus_floor`, extracted, over a floor of 40.
CSH="$ROOT/scripts/cross-os-selfhost.sh"
mkdir -p "$D/fl/tests/tcyr"
awk '/^_co_corpus_floor\(\) \{$/ { on = 1 } on { print } on && /^}$/ { exit }' "$CSH" > "$D/floor.sh"
_floor() {   # $1 = id, $2 = the floor file's first line, $3 = the count, $4 = want rc, $5 = what it must print
    NROWS=$((NROWS + 1))
    printf '%s\n# a note\n' "$2" > "$D/fl/tests/tcyr/CORPUS_FLOOR"
    _frc=0
    _fo=$(cd "$D/fl" && . "$D/floor.sh" && _co_corpus_floor "$3" 2>&1) || _frc=$?
    [ "$_frc" = "$4" ] && [ "$_fo" = "$5" ] || bad "row $1: a floor of '$2' over $3 files: exit $_frc '$_fo', want $4 '$5'"
}
_floor R1 40 39 1 "LIBTEST_FAIL: 39 .tcyr under tests/tcyr, under the floor of 40"
_floor R2 40 40 0 ""
_floor R3 40 41 0 ""
_floor R4 many 41 1 "LIBTEST_FAIL: line 1 of tests/tcyr/CORPUS_FLOOR is 'many', not a number"
NROWS=$((NROWS + 1))
grep -B1 '^    echo "  corpus: ALL ' "$CSH" | grep -qxF '    _co_corpus_floor "$SEL_N" || exit 1' \
    || bad "row R5: the leg says 'corpus: ALL' without asking for the floor"

# ── mutant: the runner with the summary check deleted. Row B must then read "1 0".
MUT="$D/runner_mut.sh"
awk '
  /^        # ⛔ 6.6.6 — EXIT 0 FROM A BINARY THAT RAN NOTHING IS NOT A PASS\./ { skip = 1 }
  skip && /^        fi$/ { skip = 0; next }
  !skip { print }
' "$RUNNER" > "$MUT"
if grep -q 'printed NO assert summary' "$MUT"; then
    bad "mutant: the summary check was not removed — the ledger below is not proven"
else
    # The mutation proof RUNS on every invocation rather than sitting in a comment: if row M
    # does not report a PASS for the silent binary, the block this gate protects was never
    # load-bearing and the ledger above is a claim, not a measurement.
    _row M gm 1 0 "$MUT" "silent:SILENT"
fi

# ── mutant 2 (6.6.11): the runner with the M==0 branch deleted. Row E must then read "1 0".
MUT2="$D/runner_mut2.sh"
awk '
  /^            elif \[ "\$_nf" -ne 0 \]; then$/ { skip = 1; next }
  skip { skip = 0; next }
  { print }
' "$RUNNER" > "$MUT2"
if grep -q 'assert summary reports $_nf failed' "$MUT2"; then
    bad "mutant 2: the M==0 branch was not removed — the 6.6.11 ledger is not proven"
else
    _row N gn 1 0 "$MUT2" "twice:TWICE"
fi

# ── mutant readers (6.7.21): a skip counted as a pass, and the K field ignored. Each must
# misgrade the skip-only file, or row G proves nothing.
MUT3="$D/runner_mut3.sh"
sed 's/then sk=\$((sk + 1)); skipped="\$skipped \$rel"$/then p=$((p + 1))/' "$RUNNER" > "$MUT3"
if cmp -s "$MUT3" "$RUNNER"; then
    bad "mutant 3: the skip branch was not edited — the skip-as-pass reader is not proven"
else
    _row P gp 1 0 "$MUT3" "skiponly:SKIPONLY"
fi
MUT4="$D/runner_mut4.sh"
grep -v '^ *_nk=\$(' "$RUNNER" > "$MUT4" || true
if cmp -s "$MUT4" "$RUNNER"; then
    bad "mutant 4: the K read was not removed — the K-ignored reader is not proven"
else
    _row Q gq 0 1 "$MUT4" "skiponly:SKIPONLY"
fi

# ── the cass leg (6.7.21): scripts/cross-os-selfhost.sh grades each Windows run in-line with its
# own copy of the rule, `_co_tcyr_grade SRC RC OUT` (cass's shell is cmd.exe, so the runner above
# cannot run there). The function is extracted from the script and run over (source, exit,
# output) triples, CRLF output included, plus its two mutant readers.
awk '/^ *_co_tcyr_grade\(\) \{/ { on = 1 } on { print } on && /^ *}$/ { exit }' "$CSH" > "$D/cass_grade.sh"
# (6.8.0) A timed-out cass test is reaped before the next one runs. The `timeout` kills the local
# ssh only; the test kept running on cass, held $WLT and $WLO, and every later test's compile and
# output failed and graded "ran nothing" (6.8.0's release gate: one hang, 578 more). Reproduced on
# cass by hand: a hung test, then a good one -> rc 0 with no output; with the reap -> 47 / 47.
# Row R (structural, the leg needs the host): between the loop's `timeout N ssh` and its grading,
# a 124 is followed by `taskkill /F /IM $WLT`. Its mutant, the reap line deleted, must read RED.
_reap_ok() {   # $1 = a copy of cross-os-selfhost.sh; 0 when the cass loop reaps a timeout
    awk '/cass_out=\$\(timeout [0-9]+ ssh/ { on = 1 } on { print } on && /_co_tcyr_grade "\$t"/ { exit }' "$1" > "$D/cass_loop.sh"
    grep -q '"\$rc" = "124"' "$D/cass_loop.sh" && grep -q 'taskkill /F /IM \$WLT' "$D/cass_loop.sh"
}
if ! _reap_ok "$CSH"; then
    bad "cass R: the cass loop does not reap a timed-out test (taskkill /F /IM \$WLT after rc 124) before the next"
fi
grep -v 'taskkill /F /IM \$WLT\\"" >/dev/null 2>&1 || true$' "$CSH" > "$D/csh_mut_reap.sh"
if cmp -s "$D/csh_mut_reap.sh" "$CSH"; then
    bad "cass R: the mutant (the reap deleted) edited nothing — row R is not proven"
elif _reap_ok "$D/csh_mut_reap.sh"; then
    bad "cass R: the mutant without the reap still reads as reaping — row R proves nothing"
fi
# (6.8.0) Row S: a failing cass test says why. Its stdout and stderr lived in $WLO / $WLE only until
# the next test, and the leg printed the name alone (net_resolve_deadline failed once in 6.8.0's gate,
# no row named). Both failure arms call _co_cass_said, which keeps them as _fail_<test>.* and prints
# their FAIL lines (shown on cass by hand). Its mutant, the calls deleted, must read RED.
_said_ok() {   # $1 = a copy of cross-os-selfhost.sh; 0 when both failure arms print what the run said
    awk '/^ *for t in \$TESTS; do/ { on = 1 } on { print } on && /^ *done$/ { exit }' "$1" | grep -c '_co_cass_said "\$base" "\$rel"' | grep -qx 2 &&
        grep -q '^ *_co_cass_said() {' "$1"
}
if ! _said_ok "$CSH"; then
    bad "cass S: a failing or timed-out cass test does not print what its run said (_co_cass_said in both arms)"
fi
grep -v '^ *_co_cass_said "\$base" "\$rel"$' "$CSH" > "$D/csh_mut_said.sh"
if cmp -s "$D/csh_mut_said.sh" "$CSH"; then
    bad "cass S: the mutant (the calls deleted) edited nothing — row S is not proven"
elif _said_ok "$D/csh_mut_said.sh"; then
    bad "cass S: the mutant without the calls still reads as printing — row S proves nothing"
fi
if ! grep -q '_co_tcyr_grade "\$t" "\$rc" "\$cass_out"' "$CSH"; then
    bad "cass: the cass loop does not grade with _co_tcyr_grade"
fi
printf 'include "lib/assert.cyr"\nvar rc = assert_summary();\n' > "$D/c_summ.tcyr"
printf 'var q = 0;\nsyscall(60, q);\n' > "$D/c_plain.tcyr"
CR=$(printf '\r')
_cass() {   # $1 = id, $2 = grader, $3 = source, $4 = rc, $5 = output, $6 = want "<skip>|<why substring>|<np>"
    NROWS=$((NROWS + 1))
    _cg=$(sh -c '. "$1"; _co_tcyr_grade "$2" "$3" "$4"; printf "%s|%s|%s" "$_g_skip" "$_g_why" "$_g_np"' _ "$2" "$3" "$4" "$5" 2>&1) || _cg="GRADER-ERROR: $_cg"
    _ws=${6%%|*}; _wr=${6#*|}; _ww=${_wr%%|*}; _wn=${_wr#*|}
    _gs=${_cg%%|*}; _gr=${_cg#*|}; _gw=${_gr%%|*}; _gn=${_gr#*|}
    if [ "$_gs" != "$_ws" ] || [ "$_gn" != "$_wn" ]; then bad "cass $1: got '$_cg', want '$6'"; return 0; fi
    if [ -z "$_ww" ]; then [ -z "$_gw" ] || bad "cass $1: want no failure, got '$_gw'"
    else case "$_gw" in *"$_ww"*) ;; *) bad "cass $1: want a failure naming '$_ww', got '$_gw'" ;; esac; fi
}
if [ -s "$D/cass_grade.sh" ]; then
    _cass good       "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "x
3 passed, 0 failed (3 total)" "0||3"
    _cass crlf       "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "1 passed, 0 failed (1 total)$CR" "0||1"
    _cass die_early  "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "  FAIL: dies early" "0|NO assert summary|"
    _cass zero       "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "0 passed, 0 failed (0 total)" "0|reports 0 assertions|0"
    _cass failed     "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "1 passed, 1 failed (2 total)" "0|reports 1 failed|1"
    _cass skip_only  "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "  not run: no frob route$CR
0 passed, 0 failed, 2 skipped (2 total)$CR" "1||0"
    _cass skip_mixed "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "1 passed, 0 failed, 1 skipped (2 total)" "0||1"
    _cass skip_fail  "$D/cass_grade.sh" "$D/c_summ.tcyr"  0 "0 passed, 1 failed, 1 skipped (2 total)" "0|reports 0 assertions|0"
    _cass skip_rc1   "$D/cass_grade.sh" "$D/c_summ.tcyr"  1 "0 passed, 0 failed, 1 skipped (1 total)" "0||"
    _cass optout     "$D/cass_grade.sh" "$D/c_plain.tcyr" 0 "" "0||"
    # The mutant readers: a skip counted as a pass, and the K field ignored.
    sed 's/then _g_skip=1; return 0; fi/then return 0; fi/' "$D/cass_grade.sh" > "$D/cass_mut_sp.sh"
    grep -v '^ *_g_nk=\$(' "$D/cass_grade.sh" > "$D/cass_mut_ki.sh"
    if cmp -s "$D/cass_mut_sp.sh" "$D/cass_grade.sh" || cmp -s "$D/cass_mut_ki.sh" "$D/cass_grade.sh"; then
        bad "cass: a mutant reader edited nothing — the skip rows are not proven"
    else
        _cass mut_skip_as_pass "$D/cass_mut_sp.sh" "$D/c_summ.tcyr" 0 "0 passed, 0 failed, 2 skipped (2 total)" "0||0"
        _cass mut_k_ignored    "$D/cass_mut_ki.sh" "$D/c_summ.tcyr" 0 "0 passed, 0 failed, 2 skipped (2 total)" "0|reports 0 assertions|0"
    fi
else
    bad "cass: could not extract _co_tcyr_grade from scripts/cross-os-selfhost.sh"
fi

# ── U: how each leg compiles the corpus (6.8.6) ──
awk '/^  case "\$HOST" in$/ { b = "" } { b = b $0 "\n" } /LT_CC=.*;; *$/ { hit = 1 } /^  esac$/ { if (hit) { printf "%s", b; exit } }' "$CSH" > "$D/lt_cc.sh"
for h in ecb ach pi rv; do
    LT_CC=$( HOST=$h; LT_CC=""; . "$D/lt_cc.sh"; printf '%s' "$LT_CC" ) || LT_CC=""
    case $LT_CC in
        "CYRIUS_DCE=1 "*./r1*) ;;
        *) bad "row U $h: the corpus is compiled by '$LT_CC', not without its dead code (CYRIUS_DCE=1 for the compiler)" ;;
    esac
done
grep -qF '&& set CYRIUS_DCE=1&& c2.exe < $wt > $WLT && set CYRIUS_DCE=&& $WLT >' "$CSH" \
    || bad "row U cass: its line does not set CYRIUS_DCE=1 for c2.exe and take it back before the test"

# Anti-vacuity: the floor is DERIVED from this file's own row calls.
WANT=$(grep -cE '^_row [A-J] ' "$0")
[ "$NROWS" -ge "$WANT" ] || bad "only $NROWS rows ran; this file spells $WANT"

if [ "$NFAIL" -gt 0 ]; then
    echo "FAIL: crossos_runner_rejects_a_silent_binary: $NFAIL problem(s) over $NROWS rows"
    exit 1
fi
echo "PASS: the cross-OS runner fails a binary that exits 0 without running its assertions or with a failing summary, and grades a skip-only one SKIP ($NROWS rows)"
exit 0
