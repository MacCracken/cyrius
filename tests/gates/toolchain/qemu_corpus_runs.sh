#!/bin/sh
# Gate: scripts/qemu-corpus.sh runs .tcyr files of riscv64 and aarch64 on this box and says the truth about each (6.8.2).
#
# WHY. qemu-user runs one process: a test that starts another riscv64 program, or itself, has its exec refused by the
# kernel, and 21 of the files riscv64 compiled at 6.8.1 failed here for that alone. The script gives each job a user
# namespace with a binfmt_misc entry of its own (scripts/qemu-ns.sh, whose mutants are here too). What else qemu cannot do
# is a list in the script, and a list that hides failures is worth nothing: a name on it whose file does not fail must turn
# the run red.
#
# HOW. A small checkout in this gate's scratch: this tree's src/, lib/, the script and the runner, and a corpus of its own,
# whose files are named as the script's list names them where a row needs a listed name. $CYCC (default build/cycc) builds
# the cross compiler. The verdicts are read from the script's output, one row each.
#
#   A1 - A6  five files: one that passes, one with a real failed assertion, one that starts itself, one that only skips,
#            and one on the list that passes. The run is red, for the second and the fifth, and for no other
#   B1 - B3  the run is green when nothing is wrong, and a listed file that fails is said by its reason; the program a test
#            left behind is gone with the job
#   A7       ... and the failed row itself is printed
#   C1 - C4  a file that measures time and failed beside another is run again, alone: green when it passes there, red when it
#            does not. One that measures no time is a failure whatever its second run does. A file marked `# corpus: serial`
#            has no other in its job
#   D1       a file that does not compile is a failure, listed or not
#   E1 - E3  what cannot run says so: a refused namespace is 77 with the reason, a corpus under its floor and a file that
#            is not there are refused
#   E4 - E5  a refused namespace on a host that has an entry of its own, as CI's has: the files run on it, and it says so;
#            an entry that loses argv[0] is not taken
#   F1       aarch64: the file that starts itself, and the one that passes
#   G1 - G4  a row of the list for an older qemu alone (a stand-in that names its version): under that one the file is
#            known, and an error when it passes; one that may fail is neither; under a newer one it is a failure
#   H1 - H2  a file has the emulator's limit of time, not the board's 90 s (the runner's copy here takes a hundredth of
#            what it is given), and the caller's own limit when there is one: the file it ends is named
#   I1       a file is compiled as `cyrius test` compiles it: its dead code is not in it, and the compiler's switch is not
#            in its environment (6.8.6)
#
# 77, by name, without qemu-riscv64 or where the system refuses the namespace.
# CHANGELOG [6.8.2]
# mutant: entry_not_registered scripts/qemu-ns.sh qemu_ns_exec "cat \"$1\" > /proc/sys/fs/binfmt_misc/register" => "true" -> "row A3"
# mutant: argv0_is_the_path scripts/qemu-ns.sh - ":$QEMU:P\"" => ":$QEMU:\"" -> "row A3"
# mutant: list_means_ignore scripts/qemu-corpus.sh - "&& ! grep -q \"^$f \" \"$D/first\"; then" => "&& false; then" -> "row A5"
# mutant: list_hides_no_build scripts/qemu-corpus.sh - "if [ -n \"$why\" ] && \"$D/cc\" < \"tests/tcyr/$f\" > /dev/null 2>&1; then" => "if [ -n \"$why\" ]; then" -> "row D1"
# mutant: no_pid_namespace scripts/qemu-ns.sh - " --pid --fork --kill-child --mount-proc" => "" -> "row B3"
# mutant: timing_is_known scripts/qemu-corpus.sh - "if [ -s \"$D/failed\" ]; then note=" => "if false; then note=" -> "row C2"
# mutant: any_file_excused scripts/qemu-corpus.sh - "elif grep -qE \"$_TIMED\" \"tests/tcyr/$f\"; then" => "elif true; then" -> "row C3"
# mutant: serial_in_the_pool scripts/qemu-corpus.sh - "xargs grep -l '^# corpus: serial' /dev/null < \"$D/sel\" > \"$D/serial\"" => ": > \"$D/serial\"" -> "row C4"
# mutant: reason_not_shown scripts/qemu-corpus.sh _report "sed -n 's/^__LIBTEST_SAID__ /    /p' \"$D/$1/out\"" => ":" -> "row A7"
# mutant: runs_without_the_entry scripts/qemu-corpus.sh - "|| _cannot \"$QEMU_NS_WHY\"" => "|| echo \"$QEMU_NS_WHY\"" -> "row E1"
# mutant: host_entry_not_used scripts/qemu-ns.sh - "    QEMU_NS=\"\"\n" => "    return 1\n" -> "row E4"
# mutant: host_entry_loses_argv0 scripts/qemu-ns.sh - " && grep -q '^flags: [A-Z]*P' \"$_qn_he\"" => "" -> "row E5"
# mutant: older_row_always_holds scripts/qemu-corpus.sh - "if (num(v) >= num(substr(h, RSTART + 8))) next; " => "" -> "row G4"
# mutant: older_row_never_holds scripts/qemu-corpus.sh - "if (num(v) >= num(substr(h, RSTART + 8))) next; " => "next; " -> "row G1"
# mutant: may_fail_must_fail scripts/qemu-corpus.sh - "    [ -n \"$why\" ] || why=$(_listed 'may fail' \"$f\")\n" => "" -> "row G3"
# mutant: the_boards_limit scripts/qemu-corpus.sh - "CYRIUS_LIBTEST_TIMEOUT=${CYRIUS_LIBTEST_TIMEOUT:-600}" => "CYRIUS_LIBTEST_TIMEOUT=90" -> "row H1"
# mutant: compiled_plain scripts/qemu-corpus.sh _job "sh _run.sh \"CYRIUS_DCE=1 ./_cc\"" => "sh _run.sh ./_cc" -> "row I1"
# mutant: switch_left_on scripts/qemu-corpus.sh _job "sh _run.sh \"CYRIUS_DCE=1 ./_cc\"" => "env CYRIUS_DCE=1 sh _run.sh ./_cc" -> "row I1"
# mutant: callers_limit_unread scripts/qemu-corpus.sh - "CYRIUS_LIBTEST_TIMEOUT=${CYRIUS_LIBTEST_TIMEOUT:-600}" => "CYRIUS_LIBTEST_TIMEOUT=600" -> "row H2"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: qemu_corpus_runs: no compiler at $CC"; exit 1; }
command -v qemu-riscv64 > /dev/null 2>&1 || command -v qemu-riscv64-static > /dev/null 2>&1 \
    || { echo "SKIP: qemu_corpus_runs: qemu-riscv64 is not installed (package qemu-user)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mktemp"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true

R="$T/tree"
C="$R/tests/tcyr/crossos"
mkdir -p "$R/scripts" "$R/cbt" "$R/programs" "$C"
cp -r "$ROOT/src" "$ROOT/lib" "$ROOT/VERSION" "$R/"
cp "$ROOT/scripts/qemu-corpus.sh" "$ROOT/scripts/qemu-ns.sh" "$ROOT/scripts/cross-os-libtest-runner.sh" "$R/scripts/"
echo 1000 > "$R/tests/tcyr/CORPUS_FLOOR"

INC='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/args.cyr"\ninclude "lib/io.cyr"\ninclude "lib/assert.cyr"\n'
END='var r = assert_summary();\nsys_exit(r);\n'
_f() { printf "$INC$2$END" > "$C/$1.tcyr"; }   # <name> <body, a printf format>
LEFT="qc-left-$$"
_ver() { "$(command -v "$1" || command -v "$1-static")" --version | awk 'NR == 1 { split($3, p, "."); print p[1] "." p[2] }'; }

_f pass 'assert_eq(2 + 2, 4, "arithmetic");\n'
_f wrong 'assert_eq(2 + 2, 4, "right");\nassert_eq(2 + 2, 5, "deliberately wrong");\n'
_f skip 'assert_skip("no such thing here");\n'
# It starts itself, under an argv[0] that is not its path; the child answers 7 when it reads that name back. Then it starts
# itself once more and leaves that child running (row B3).
_f self 'var nap: i64[2];
nap[0] = 20;
nap[1] = 0;
args_init();
if (argc() == 2) {
    if (streq(argv(1), "stay") == 1) { syscall(SYS_NANOSLEEP, &nap, 0); sys_exit(0); }
    if (streq(argv(0), "another-name") == 1) { sys_exit(7); }
    sys_exit(8);
}
fn start(name, word): i64 {
    var av: i64[3];
    av[0] = name;
    av[1] = word;
    av[2] = 0;
    var ev: i64[1];
    ev[0] = 0;
    var pid = sys_fork();
    if (pid == 0) { sys_execve("./_lt", &av, &ev); sys_exit(9); }
    return pid;
}
var st[8];
store64(&st, 0);
var kid = start("another-name", "x");
assert_eq(sys_waitpid(kid, &st, 0), kid, "the child was waited for");
assert_eq((load64(&st) >> 8) & 0xFF, 7, "the child ran, and read its own argv[0]");
assert(start("'"$LEFT"'", "stay") > 0, "a second child is left running");
'
# Two names of the script's list: the first passes here, the second fails.
_f ns_rootfs_syscalls 'assert_eq(2 + 2, 4, "arithmetic");\n'
_f path_failure_errno 'assert_eq(2 + 2, 5, "what qemu cannot do");\n'
# They pass when they are the only file of their job: the runner's list has one line then. The first's source sets a time.
ALONE='var b[4096];\nvar n = file_read_all("_list", &b, 4096);\nvar lines = 0;\nvar i = 0;\nwhile (i < n) { if (load8(&b + i) == 10) { lines = lines + 1; } i = i + 1; }\nassert_eq(lines, 1, "alone");\n'
_f timed "# no more than one deadline\n$ALONE"
_f untimed "$ALONE"
{ echo '# corpus: serial'; cat "$C/untimed.tcyr"; } > "$C/marked.tcyr"
_f thread_detach 'assert_eq(not_declared_anywhere, 4, "never compiled");\n'

# _run <name> <arch> <file>...: the script over those files, one job; its exit code in RC, its output in OUT. $STUB goes
# before PATH for the script alone, $WRAP before its command.
_run() {
    OUT="$T/$1.out"; _r_arch=$2; shift 2
    for _r_f in "$@"; do echo "tests/tcyr/crossos/$_r_f.tcyr"; done > "$T/list"
    RC=0
    # shellcheck disable=SC2086 # a wrapper is words
    TMPDIR="$T" CYCC="$CC" CYRIUS_QEMU_JOBS=1 STUB="${STUB:-}" \
        ${WRAP:-} sh -c 'PATH="$STUB$PATH" exec sh "$@"' sh "$R/scripts/qemu-corpus.sh" "$_r_arch" "$T/list" > "$OUT" 2>&1 || RC=$?
}
_has() { grep -qF -- "$1" "$OUT"; }
_row() {   # <row> <what it says> <the test's status>
    if [ "$3" = 0 ]; then ok "row $1: $2"; else bad "row $1: $2; rc $RC, the script said:"; sed 's/^/      /' "$OUT" | cut -c1-200; fi
}
_t() { if "$@"; then echo 0; else echo 1; fi; }
_not() { if "$@"; then return 1; fi; }

RV=$(_ver qemu-riscv64)

# ── A ──
_run a riscv64 pass wrong self skip ns_rootfs_syscalls
if [ "$RC" = 77 ]; then echo "SKIP: qemu_corpus_runs: $(head -1 "$OUT")"; exit 77; fi
_row A1 "a file that passes is no failure" "$(_t _not _has 'FAIL: crossos/pass.tcyr')"
_row A2 "a real failed assertion is a failure" "$(_t _has 'FAIL: crossos/wrong.tcyr')"
_row A3 "a file that starts itself runs its child, by the name it gave it" "$(_t _not _has 'FAIL: crossos/self.tcyr')"
_row A4 "a file that only skips is a skip, by name" "$(_t _has 'SKIP (no real assertion under qemu): crossos/skip.tcyr')"
_row A5 "a listed file that passes is an error" "$(_t _has 'FAIL: crossos/ns_rootfs_syscalls.tcyr is on the list of what qemu-riscv64 cannot do, and it did not fail')"
_row A6 "the run is red, with the counts" "$(_t [ "$RC,$(tail -1 "$OUT")" = '1,FAIL: qemu-corpus: riscv64 under qemu-riscv64 '"$RV"': 5 .tcyr run: 3 passed, 1 skipped, 0 failed as listed, 2 wrong' ])"
_row A7 "the failed row is printed" "$(_t _has 'FAIL: deliberately wrong')"

# ── B ──
_run b riscv64 pass self path_failure_errno
_row B1 "nothing wrong: green" "$(_t [ "$RC,$(tail -1 "$OUT")" = '0,PASS: qemu-corpus: riscv64 under qemu-riscv64 '"$RV"': 3 .tcyr run: 2 passed, 0 skipped, 1 failed as listed, 0 wrong' ])"
_row B2 "a listed file that fails is said, with its reason" "$(_t _has 'known: crossos/path_failure_errno.tcyr: an empty path')"
# The name is in the child's command line: qemu's own, then the program's.
left=$(for p in /proc/[0-9]*/cmdline; do { tr '\0' ' ' < "$p"; } 2> /dev/null | grep -F "$LEFT" || true; done)
_row B3 "the program a test left running is gone with its job (still there: ${left:-none})" "$(_t [ -z "$left" ])"

# ── C ──
_run c1 riscv64 pass timed
_row C1 "a file that measures time is run again alone, and passes there" "$(_t eval '[ "$RC" = 0 ] && _has "ran again alone, and passed: crossos/timed.tcyr" && _has "2 .tcyr run: 2 passed, 0 skipped, 0 failed as listed, 0 wrong"')"
_f timed '# no more than one deadline\nassert_eq(2 + 2, 5, "never right");\n'
_run c2 riscv64 pass timed
_row C2 "one that fails there too is a failure" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/timed.tcyr"')"
_run c3 riscv64 pass untimed
_row C3 "one that measures no time is a failure though it passes alone" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/untimed.tcyr" && _has "it measures no time" && _has "2 .tcyr run: 1 passed, 0 skipped, 0 failed as listed, 1 wrong"')"
_run c4 riscv64 pass marked
_row C4 "a marked file has its job to itself, at once" "$(_t eval '[ "$RC" = 0 ] && _not _has "again" && _has "2 .tcyr run: 2 passed"')"
_f sync_mutex_contended 'assert_eq(2 + 2, 5, "never right");\n'

# ── D ──
_run d riscv64 pass thread_detach
_row D1 "a file that does not compile is a failure, a listed one too" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/thread_detach.tcyr"')"

# ── E ──
mkdir "$T/stub"
printf '#!/bin/sh\necho "unshare: unshare failed: Operation not permitted" >&2\nexit 1\n' > "$T/stub/unshare"
chmod +x "$T/stub/unshare"
# The host of rows E1, E4 and E5: an `unshare` that refuses, and a binfmt_misc of its own with one entry for riscv64, or
# with none (whatever this box has). Row G's has the directory $T/host.qv at /srv: each job has a /tmp of its own, which hides
# this gate's scratch when that is in /tmp.
cat > "$T/host" <<'EOF'
#!/bin/sh
# host <the entry's flags, or none> <command...>
f=$1; shift
exec unshare --user --map-root-user --mount --pid --fork --kill-child --mount-proc sh -c '
    mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc || exit 99
    case $1 in *:none) ;; *) printf "%s" "$1" > /proc/sys/fs/binfmt_misc/register || exit 99 ;; esac
    if [ -d "$0.qv" ]; then mount --bind "$0.qv" /srv || exit 99; fi
    u=$2; g=$3; shift 3
    exec unshare --user --map-user="$u" --map-group="$g" "$@"' \
    "$0" ":qemu-riscv64:M:18:\\xf3\\x00::$(command -v qemu-riscv64 || command -v qemu-riscv64-static):$f" "$(id -u)" "$(id -g)" "$@"
EOF
STUB="$T/stub:"
WRAP="sh $T/host none"
_run e1 riscv64 pass
STUB=""; WRAP=""
_row E1 "a refused namespace is 77 with the reason, and nothing runs" "$(_t eval '[ "$RC" = 77 ] && _has "SKIP: qemu-corpus: this system refuses" && _has "Operation not permitted" && _not _has ".tcyr run:"')"
OUT="$T/e2.out"; RC=0
CYCC="$CC" TMPDIR="$T" sh "$R/scripts/qemu-corpus.sh" riscv64 > "$OUT" 2>&1 || RC=$?
_row E2 "a corpus under its floor is refused" "$(_t eval '[ "$RC" = 1 ] && _has "under the floor of 1000"')"
_run e3 riscv64 pass no_such_file
_row E3 "a listed path that is no file is refused" "$(_t eval '[ "$RC" = 2 ] && _has "no such file: tests/tcyr/crossos/no_such_file.tcyr"')"
STUB="$T/stub:"
WRAP="sh $T/host P"
_run e4 riscv64 pass self
_row E4 "with the namespace refused and an entry on the host, the files run on that entry" "$(_t eval '[ "$RC" = 0 ] && _has "own entry /proc/sys/fs/binfmt_misc/qemu-riscv64" && _has "2 .tcyr run: 2 passed"')"
WRAP="sh $T/host C"
_run e5 riscv64 pass self
_row E5 "an entry that does not keep argv[0] is not taken" "$(_t eval '[ "$RC" = 77 ] && _has "no entry /proc/sys/fs/binfmt_misc/qemu-riscv64 that keeps argv[0]" && _not _has ".tcyr run:"')"
STUB=""; WRAP=""

# ── F ──
legs=""
if command -v qemu-aarch64 > /dev/null 2>&1 || command -v qemu-aarch64-static > /dev/null 2>&1; then
    _run f aarch64 pass self
    _row F1 "aarch64: the same, a file that starts itself among them" "$(_t [ "$RC,$(tail -1 "$OUT")" = '0,PASS: qemu-corpus: aarch64 under qemu-aarch64 '"$(_ver qemu-aarch64)"': 2 .tcyr run: 2 passed, 0 skipped, 0 failed as listed, 0 wrong' ])"
else legs="; row F1 not run: qemu-aarch64 is not installed"; fi

# ── G ──
# _old <version>: a qemu-riscv64 that says it is that version. The kernel runs it as the entry's interpreter too.
_old() {
    mkdir -p "$T/host.qv"
    { echo '#!/bin/sh'
      echo 'if [ "$1" = --version ]; then echo "qemu-riscv64 version '"$1"' (a stand-in)"; exit 0; fi'
      echo "exec '$(command -v qemu-riscv64 || command -v qemu-riscv64-static)' \"\$@\""; } > "$T/host.qv/qemu-riscv64"
    chmod +x "$T/host.qv/qemu-riscv64"
}
_f mount_api_wrappers 'assert_eq(2 + 2, 5, "what an older qemu cannot do");\n'
STUB="/srv:"
WRAP="sh $T/host none"
_old 10.2.1
_run g1 riscv64 pass mount_api_wrappers
_row G1 "a row for an older qemu holds under one" "$(_t eval '[ "$RC" = 0 ] && _has "known: crossos/mount_api_wrappers.tcyr: qemu-user has no fsopen"')"
_f mount_api_wrappers 'assert_eq(2 + 2, 4, "it can");\n'
_run g2 riscv64 pass mount_api_wrappers
_row G2 "and there a file that passes is an error" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/mount_api_wrappers.tcyr is on the list of what qemu-riscv64 cannot do, and it did not fail"')"
_run g3 riscv64 pass sync_mutex_contended
G3=$RC; cp "$OUT" "$T/g3f.out"
_f sync_mutex_contended 'assert_eq(2 + 2, 4, "right");\n'
_run g3 riscv64 pass sync_mutex_contended
_row G3 "a file that may fail there is no error, failing (rc $G3) or passing" "$(_t eval '[ "$G3,$RC" = 0,0 ] && grep -qF "known: crossos/sync_mutex_contended.tcyr: a system call takes less" "$T/g3f.out" && _has "2 passed, 0 skipped, 0 failed as listed, 0 wrong"')"
_f mount_api_wrappers 'assert_eq(2 + 2, 5, "what an older qemu cannot do");\n'
_old 11.1.0
_run g4 riscv64 pass mount_api_wrappers
_row G4 "from 11.1 on the same failure is one" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/mount_api_wrappers.tcyr"')"
STUB=""; WRAP=""

# ── H ──
_f slow 'var nap: i64[2];
nap[0] = 2;
nap[1] = 0;
syscall(SYS_NANOSLEEP, &nap, 0);
assert_eq(2 + 2, 4, "it had the time");
'
sed 's/^LT_TIMEOUT=.*/LT_TIMEOUT=$((${CYRIUS_LIBTEST_TIMEOUT:-90} \/ 100))/' "$ROOT/scripts/cross-os-libtest-runner.sh" > "$R/scripts/cross-os-libtest-runner.sh"
grep -q '^LT_TIMEOUT=$((' "$R/scripts/cross-os-libtest-runner.sh" || { echo "FAIL: qemu_corpus_runs: the runner's LT_TIMEOUT line is not where row H expects it"; exit 1; }
unset CYRIUS_LIBTEST_TIMEOUT
_run h1 riscv64 slow
_row H1 "a file has the emulator's limit, not the board's" "$(_t eval '[ "$RC" = 0 ] && _has "1 .tcyr run: 1 passed"')"
export CYRIUS_LIBTEST_TIMEOUT=100
_run h2 riscv64 slow
unset CYRIUS_LIBTEST_TIMEOUT
_row H2 "the caller's own limit holds, and the file it ends is named" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/slow.tcyr (HANG@1s)"')"

# ── I ──
_f elim 'fn never(): i64 { return strlen("Zq7-read by a dead fn alone"); }
var b = alloc(4000000);
var n = file_read_all("_lt", b, 4000000);
var seen = 0;
var i = 0;
while (i + 3 < n) {
    if (load8(b + i) == 90 && load8(b + i + 1) == 113 && load8(b + i + 2) == 55 && load8(b + i + 3) == 45) { seen = seen + 1; }
    i = i + 1;
}
assert(n > 1000, "the program was read");
assert_eq(seen, 0, "the string of a dead fn is not in it");
assert_eq(getenv("CYRIUS_DCE"), 0, "the switch of the compiler is not here");
'
_run i1 riscv64 elim
_row I1 "a file is compiled without its dead code, and the switch is not in its environment" "$(_t eval '[ "$RC" = 0 ] && _has "1 .tcyr run: 1 passed"')"

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: qemu_corpus_runs: $GATE_FAILS row(s) red"; exit 1; fi
if [ -n "$legs" ]; then echo "SKIP: qemu_corpus_runs: $GATE_ROWS rows passed$legs (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: qemu_corpus_runs: $GATE_ROWS rows"
