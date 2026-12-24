#!/bin/sh
# Gate: scripts/qemu-corpus.sh runs .tcyr files of riscv64 and aarch64 on this box and says the truth about each (6.8.2).
#
# WHY. qemu-user runs one process: a test that starts another riscv64 program, or itself, has its exec refused by the
# kernel, and 21 of the files riscv64 compiled at 6.8.1 failed here for that alone. The script gives each job a user
# namespace with a binfmt_misc entry of its own. What else qemu cannot do is a list in the script, and a list that hides
# failures is worth nothing: a name on it whose file does not fail must turn the run red.
#
# HOW. A small checkout in this gate's scratch: this tree's src/, lib/, the script and the runner, and a corpus of its own,
# whose files are named as the script's list names them where a row needs a listed name. $CYCC (default build/cycc) builds
# the cross compiler. The verdicts are read from the script's output, one row each.
#
#   A1 - A6  five files: one that passes, one with a real failed assertion, one that starts itself, one that only skips,
#            and one on the list that passes. The run is red, for the second and the fifth, and for no other
#   B1 - B3  the run is green when nothing is wrong, and a listed file that fails is said by its reason; the program a test
#            left behind is gone with the job
#   C1 - C2  a listed file that measures time is run again, alone: green when it passes there, red when it does not
#   D1 - D2  --compiles leaves out, and counts, what stops at sakshi's missing arm; a file that does not compile for
#            another reason is a failure, listed or not
#   E1 - E3  what cannot run says so: a refused namespace is 77 with the reason, a corpus under its floor and a file that
#            is not there are refused
#   F1       aarch64: the file that starts itself, and the one that passes
#
# 77, by name, without qemu-riscv64 or where the system refuses the namespace.
# CHANGELOG [6.8.2]
# mutant: entry_not_registered scripts/qemu-corpus.sh _in_job "cat \"$1\" > /proc/sys/fs/binfmt_misc/register" => "true" -> "row A3"
# mutant: argv0_is_the_path scripts/qemu-corpus.sh - ":$QEMU:P\"" => ":$QEMU:\"" -> "row A3"
# mutant: list_means_ignore scripts/qemu-corpus.sh - "&& ! grep -q \"^$f \" \"$D/first\"; then" => "&& false; then" -> "row A5"
# mutant: list_hides_no_build scripts/qemu-corpus.sh - "if [ -n \"$why\" ] && \"$D/cc\" < \"tests/tcyr/$f\" > /dev/null 2>&1; then" => "if [ -n \"$why\" ]; then" -> "row D2"
# mutant: no_pid_namespace scripts/qemu-corpus.sh _in_job " --pid --fork --kill-child --mount-proc" => "" -> "row B3"
# mutant: timing_is_known scripts/qemu-corpus.sh - "if [ ! -s \"$D/failed\" ]; then echo \"  ran again" => "if true; then echo \"  ran again" -> "row C2"
# mutant: runs_without_the_entry scripts/qemu-corpus.sh - "    || _cannot \"this system refuses" => "    || echo \"this system refuses" -> "row E1"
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
cp "$ROOT/scripts/qemu-corpus.sh" "$ROOT/scripts/cross-os-libtest-runner.sh" "$R/scripts/"
echo 1000 > "$R/tests/tcyr/CORPUS_FLOOR"

INC='include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/args.cyr"\ninclude "lib/io.cyr"\ninclude "lib/assert.cyr"\n'
END='var r = assert_summary();\nsys_exit(r);\n'
_f() { printf "$INC$2$END" > "$C/$1.tcyr"; }   # <name> <body, a printf format>
LEFT="qc-left-$$"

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
# It passes when it is the only file of its job: the runner's list has one line then.
_f sync_mutex_contended 'var b[4096];\nvar n = file_read_all("_list", &b, 4096);\nvar lines = 0;\nvar i = 0;\nwhile (i < n) { if (load8(&b + i) == 10) { lines = lines + 1; } i = i + 1; }\nassert_eq(lines, 1, "alone");\n'
_f arm 'assert_eq(_SK_SYS_NOWHERE, 4, "never compiled");\n'
_f thread_detach 'assert_eq(not_declared_anywhere, 4, "never compiled");\n'

# _run <name> <arch> <option or ""> <file>...: the script over those files, one job; its exit code in RC, its output in OUT
_run() {
    OUT="$T/$1.out"; _r_arch=$2; _r_opt=$3; shift 3
    for _r_f in "$@"; do echo "tests/tcyr/crossos/$_r_f.tcyr"; done > "$T/list"
    RC=0
    # shellcheck disable=SC2086 # no option is no word
    TMPDIR="$T" CYCC="$CC" CYRIUS_QEMU_JOBS=1 PATH="${STUB:-}$PATH" \
        sh "$R/scripts/qemu-corpus.sh" "$_r_arch" $_r_opt "$T/list" > "$OUT" 2>&1 || RC=$?
}
_has() { grep -qF -- "$1" "$OUT"; }
_row() {   # <row> <what it says> <the test's status>
    if [ "$3" = 0 ]; then ok "row $1: $2"; else bad "row $1: $2; rc $RC, the script said:"; sed 's/^/      /' "$OUT" | cut -c1-200; fi
}
_t() { if "$@"; then echo 0; else echo 1; fi; }
_not() { if "$@"; then return 1; fi; }

# ── A ──
_run a riscv64 "" pass wrong self skip ns_rootfs_syscalls
if [ "$RC" = 77 ]; then echo "SKIP: qemu_corpus_runs: $(head -1 "$OUT")"; exit 77; fi
_row A1 "a file that passes is no failure" "$(_t _not _has 'FAIL: crossos/pass.tcyr')"
_row A2 "a real failed assertion is a failure" "$(_t _has 'FAIL: crossos/wrong.tcyr')"
_row A3 "a file that starts itself runs its child, by the name it gave it" "$(_t _not _has 'FAIL: crossos/self.tcyr')"
_row A4 "a file that only skips is a skip, by name" "$(_t _has 'SKIP (no real assertion under qemu): crossos/skip.tcyr')"
_row A5 "a listed file that passes is an error" "$(_t _has 'FAIL: crossos/ns_rootfs_syscalls.tcyr is on the list of what qemu-riscv64 cannot do, and it did not fail')"
_row A6 "the run is red, with the counts" "$(_t [ "$RC,$(tail -1 "$OUT")" = '1,FAIL: qemu-corpus: riscv64 under qemu-riscv64: 5 of 5 .tcyr run: 3 passed, 1 skipped, 0 failed as listed, 2 wrong' ])"

# ── B ──
_run b riscv64 "" pass self path_failure_errno
_row B1 "nothing wrong: green" "$(_t [ "$RC,$(tail -1 "$OUT")" = '0,PASS: qemu-corpus: riscv64 under qemu-riscv64: 3 of 3 .tcyr run: 2 passed, 0 skipped, 1 failed as listed, 0 wrong' ])"
_row B2 "a listed file that fails is said, with its reason" "$(_t _has 'known: crossos/path_failure_errno.tcyr: an empty path')"
# The name is in the child's command line: qemu's own, then the program's.
left=$(for p in /proc/[0-9]*/cmdline; do { tr '\0' ' ' < "$p"; } 2> /dev/null | grep -F "$LEFT" || true; done)
_row B3 "the program a test left running is gone with its job (still there: ${left:-none})" "$(_t [ -z "$left" ])"

# ── C ──
_run c1 riscv64 "" pass sync_mutex_contended
_row C1 "a listed file that measures time is run again alone, and passes there" "$(_t eval '[ "$RC" = 0 ] && _has "ran again alone, and passed: crossos/sync_mutex_contended.tcyr"')"
_f sync_mutex_contended 'assert_eq(2 + 2, 5, "never right");\n'
_run c2 riscv64 "" pass sync_mutex_contended
_row C2 "one that fails there too is a failure" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/sync_mutex_contended.tcyr"')"

# ── D ──
_run d riscv64 --compiles pass arm thread_detach
_row D1 "--compiles leaves out what stops at sakshi's missing arm, and counts it" "$(_t eval '_has "left out: 0 wait for an emitter of riscv64, 1 for sakshi" && _has "2 of 3 .tcyr run: 1 passed"')"
_row D2 "a file that does not compile for another reason is a failure, a listed one too" "$(_t eval '[ "$RC" = 1 ] && _has "FAIL: crossos/thread_detach.tcyr"')"

# ── E ──
mkdir "$T/stub"
printf '#!/bin/sh\necho "unshare: unshare failed: Operation not permitted" >&2\nexit 1\n' > "$T/stub/unshare"
chmod +x "$T/stub/unshare"
STUB="$T/stub:"
_run e1 riscv64 "" pass
STUB=""
_row E1 "a refused namespace is 77 with the reason, and nothing runs" "$(_t eval '[ "$RC" = 77 ] && _has "SKIP: qemu-corpus: this system refuses" && _has "Operation not permitted" && _not _has ".tcyr run:"')"
OUT="$T/e2.out"; RC=0
CYCC="$CC" TMPDIR="$T" sh "$R/scripts/qemu-corpus.sh" riscv64 > "$OUT" 2>&1 || RC=$?
_row E2 "a corpus under its floor is refused" "$(_t eval '[ "$RC" = 1 ] && _has "under the floor of 1000"')"
_run e3 riscv64 "" pass no_such_file
_row E3 "a listed path that is no file is refused" "$(_t eval '[ "$RC" = 2 ] && _has "no such file: tests/tcyr/crossos/no_such_file.tcyr"')"

# ── F ──
legs=""
if command -v qemu-aarch64 > /dev/null 2>&1 || command -v qemu-aarch64-static > /dev/null 2>&1; then
    _run f aarch64 "" pass self
    _row F1 "aarch64: the same, a file that starts itself among them" "$(_t [ "$RC,$(tail -1 "$OUT")" = '0,PASS: qemu-corpus: aarch64 under qemu-aarch64: 2 of 2 .tcyr run: 2 passed, 0 skipped, 0 failed as listed, 0 wrong' ])"
else legs="; row F1 not run: qemu-aarch64 is not installed"; fi

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: qemu_corpus_runs: $GATE_FAILS row(s) red"; exit 1; fi
if [ -n "$legs" ]; then echo "SKIP: qemu_corpus_runs: $GATE_ROWS rows passed$legs (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: qemu_corpus_runs: $GATE_ROWS rows"
