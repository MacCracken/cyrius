#!/bin/sh
# scripts/qemu-corpus.sh — run .tcyr files built for riscv64 or aarch64 on this box, under qemu-user (6.8.2)
#
#   sh scripts/qemu-corpus.sh <riscv64|aarch64> [<what to run>]
#
#   <what to run>  a directory under tests/tcyr (`tests/tcyr/crossos` or `crossos`), one .tcyr, or a file that lists
#                  .tcyr paths from the repo root, one a line (`#` and blank lines are skipped). Default: the whole
#                  corpus, which must be at least tests/tcyr/CORPUS_FLOOR files
#   CYCC           the compiler that builds the cross compiler (default build/cycc)
#   CYRIUS_QEMU_JOBS   files run at once (default 4)
#   CYRIUS_LIBTEST_TIMEOUT   the seconds a file may take (default 600; on the board 90)
#
# Exit: 0 every file did what it should · 1 a failure, or a name on the list below that no longer fails · 2 usage ·
# 77 this box cannot do it, with the reason. With one file its output, or the compiler's errors, are printed.
#
# WHAT IT IS FOR. The board (rv) and pi decide. This is the quick loop before them: the cross compiler is built from
# src/main_<arch>.cyr of this tree, and the files are graded by the program that grades them on the board,
# scripts/cross-os-libtest-runner.sh: the exit code, the assertion summary, a skip by name, a limit of time. Each file is
# compiled as `cyrius test` compiles it and as the hosts' legs do, without its dead code (CYRIUS_DCE=1, for the compiler
# alone). CHANGELOG [6.8.6]
#
# A TEST THAT STARTS A PROGRAM. qemu-user runs one process: the kernel refuses the exec of another riscv64 program
# (ENOEXEC) unless a binfmt_misc entry names qemu for it. scripts/qemu-ns.sh gives each job a namespace with an entry of
# its own, with no root, or takes the host's entry where the system refuses that. With neither the script ends with 77. It
# never runs without an entry, which would report every such test as a defect of the target. Each job runs as this user's
# own uid: as uid 0 the rows that expect EACCES change.
#
# A TEST THAT MEASURES TIME. An emulated program beside others, on a slow machine, can miss a time that it meets on any
# hardware. So a file marked `# corpus: serial`, which the corpus gates run alone after their pool, runs alone after the
# jobs here too. And a file that failed is run once more with nothing beside it. When it passes then and its source reads a
# clock or sets a timeout, the output names it and the run is not red; any other file is a failure whatever its second run
# does. That run is also what shows WHY: its failed rows are printed. With more than 10 failures there are no second runs.
#
# WHAT A TEST CAN REACH. Each job is a copy of the tree with a pid namespace and a /tmp of its own: a test that signals a
# wrong pid reaches its own job only, a program it leaves behind ends with the job, and two jobs whose pids are equal do
# not share a /tmp name (lib/assert.cyr's test_scratch names a file by its pid). The job's first process is the runner's
# shell, never the test: a test whose parent is outside its pid namespace reads getppid() = 0. On the host's entry there
# is only the copy of the tree: that is for a machine that is thrown away, as CI's is.
#
# Its gate: tests/gates/toolchain/qemu_corpus_runs.sh. CHANGELOG [6.8.2]
set -u

# WHAT QEMU CANNOT DO: <arch, or any>|<how>|<file under tests/tcyr>|<why>. Every one passes on the hardware (rv and pi).
# The list only shrinks: a row whose file stops failing is an error. A file that fails here is a defect of the target
# until the board has run it.
#   fails     it fails under qemu every time
#   may fail  it fails on some machines, alone too
# With ` before X.Y` the row is for an older qemu alone. Measured with 10.2.1, Ubuntu 26.04's, which CI installs, and with
# 11.2.0; the mount calls are in qemu's source from 11.1.0 on.
_QC_LIST='
any|fails|crossos/ns_rootfs_syscalls.tcyr|qemu-user has no process_vm_readv and no process_vm_writev: -38
any|fails|crossos/path_failure_errno.tcyr|an empty path beside a NULL one answers -14 under qemu, -2 on Linux
any|fails|crossos/thread_detach.tcyr|the address space it measures holds what qemu maps for each thread
any|fails before 11.1|crossos/mount_api_wrappers.tcyr|qemu-user has no fsopen, fsconfig and fsmount before 11.1: -38
riscv64|may fail before 11.2|crossos/sync_mutex_contended.tcyr|a system call takes less than two compare-and-swaps under qemu 10.2
'

_usage() {
    echo "usage: sh scripts/qemu-corpus.sh <riscv64|aarch64> [<list file> | <tests/tcyr directory> | <file.tcyr>]" >&2
    if [ -n "${1:-}" ]; then echo "qemu-corpus: $1" >&2; fi
    exit 2
}
_cannot() { echo "SKIP: qemu-corpus: $1"; exit 77; }

ARCH=${1:-}
case $ARCH in riscv64 | aarch64) ;; *) _usage ;; esac
shift
WHAT=""
for a in "$@"; do
    case $a in
        -*) _usage "no such option: $a" ;;
        *) [ -z "$WHAT" ] || _usage "one thing to run, not two: $WHAT, $a"; WHAT=$a ;;
    esac
done
# A list may be anywhere, so its path is the caller's; the rest is named from the root.
case $WHAT in /* | "") ;; *) if [ -f "$WHAT" ]; then WHAT="$PWD/$WHAT"; fi ;; esac
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-build/cycc}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
JOBS=${CYRIUS_QEMU_JOBS:-4}
case $JOBS in '' | *[!0-9]* | 0) _usage "CYRIUS_QEMU_JOBS is a number of jobs, not '$JOBS'" ;; esac
# These switch a mode of the compiler on, in the cross compiler it builds and in every test.
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE
# The runner's 90 s are the hardware's. Before 11.2 qemu runs a program with threads many times slower:
# crossos/sankoch_concurrent_codecs.tcyr takes 27 s on the board, 6 s under 11.2 and 85 s under 11.1 on a fast box, and
# was killed at 90 s on CI's, half as fast. The next slowest file takes 41 s. A file that hangs is still named.
CYRIUS_LIBTEST_TIMEOUT=${CYRIUS_LIBTEST_TIMEOUT:-600}
export CYRIUS_LIBTEST_TIMEOUT
ulimit -c 0

D=$(mktemp -d "${TMPDIR:-/tmp}/cyrius-qc.XXXXXX") && [ -d "$D" ] || { echo "qemu-corpus: mktemp -d failed" >&2; exit 2; }
PIDS=""
# KILL: unshare --fork ignores TERM. --kill-child takes the job's whole pid namespace with it.
_end() {
    for p in $PIDS; do kill -9 "$p" 2> /dev/null; done
    wait 2> /dev/null
    rm -rf "$D"
}
trap _end EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# ── what to run ──
case $WHAT in
    "") find tests/tcyr -name '*.tcyr' | LC_ALL=C sort > "$D/sel"
        floor=$(sed -n 1p tests/tcyr/CORPUS_FLOOR)
        case $floor in '' | *[!0-9]*) echo "FAIL: qemu-corpus: line 1 of tests/tcyr/CORPUS_FLOOR is not a number"; exit 1 ;; esac
        if [ "$(grep -c . "$D/sel")" -lt "$floor" ]; then
            echo "FAIL: qemu-corpus: $(grep -c . "$D/sel") .tcyr under tests/tcyr, under the floor of $floor"
            exit 1
        fi ;;
    *.tcyr) WHAT=${WHAT#"$ROOT"/}
        [ -f "$WHAT" ] || WHAT=tests/tcyr/$WHAT
        echo "$WHAT" > "$D/sel" ;;
    *) if [ -f "$WHAT" ]; then sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "$WHAT" > "$D/sel"
       else
           WHAT=${WHAT#"$ROOT"/}
           case $WHAT in tests/tcyr | tests/tcyr/* | /*) ;; *) WHAT=tests/tcyr/$WHAT ;; esac
           [ -d "$WHAT" ] || _usage "no list file, and no directory of the corpus: $WHAT"
           find "$WHAT" -name '*.tcyr' | LC_ALL=C sort > "$D/sel"
       fi ;;
esac
while IFS= read -r t; do
    case $t in *[[:space:]]*) _usage "not a .tcyr path: '$t'" ;; tests/tcyr/*.tcyr) ;; *) _usage "not a .tcyr under tests/tcyr: $t" ;; esac
    [ -f "$t" ] || _usage "no such file: $t"
done < "$D/sel"
N=$(grep -c . "$D/sel")
[ "$N" -gt 0 ] || _usage "nothing to run in ${WHAT:-tests/tcyr}"

# ── can this box do it ──
. "$ROOT/scripts/qemu-ns.sh"
qemu_ns_setup "$ARCH" "$D" || _cannot "$QEMU_NS_WHY"

# ── the rows of the list for this architecture and this qemu: <how>|<file>|<why> ──
# A version that cannot be read is taken for a new one: nothing more is excused.
QV=$("$QEMU" --version 2> /dev/null | sed -n '1s/.* version \([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1.\2/p')
printf '%s' "$_QC_LIST" | awk -F'|' -v a="$ARCH" -v v="${QV:-999.0}" '
    function num(x, p) { split(x, p, "."); return p[1] * 1000 + p[2] }
    $1 == a || $1 == "any" {
        h = $2
        if (match(h, / before /)) { if (num(v) >= num(substr(h, RSTART + 8))) next; h = substr(h, 1, RSTART - 1) }
        print h "|" $3 "|" $4
    }' > "$D/known"

# ── the cross compiler, from this tree ──
[ -x "$CC" ] || { echo "FAIL: qemu-corpus: no compiler at $CC"; exit 1; }
"$CC" < "src/main_$ARCH.cyr" > "$D/cc" 2> "$D/cc.err" && [ -s "$D/cc" ] || {
    echo "FAIL: qemu-corpus: src/main_$ARCH.cyr does not build: $(grep -m1 '^error' "$D/cc.err")"
    exit 1
}
chmod +x "$D/cc"

# ── run them ──
# _job <name> <list>: a copy of the tree, and the runner in it over the list. Its report is <dir>/out.
_job() {
    mkdir -p "$D/$1/tmp" && chmod 1777 "$D/$1/tmp" && cp -r src lib tests cbt programs VERSION "$D/$1/" \
        && cp "$D/cc" "$D/$1/_cc" && cp scripts/cross-os-libtest-runner.sh "$D/$1/_run.sh" && cp "$2" "$D/$1/_list" \
        || { echo "FAIL: qemu-corpus: cannot copy the tree to $D/$1"; exit 1; }
    LT_LIST=_list qemu_ns_exec "$D/$1" sh _run.sh "CYRIUS_DCE=1 ./_cc" 0 "" . "$ARCH" > "$D/$1/out" 2>&1 &
    PIDS="$PIDS $!"
}
# _report <name>: what the job said. P, F and S grow; its failures go to <D>/failed, `<file> <what the runner adds>`.
_report() {
    # shellcheck disable=SC2046 # three numbers
    set -- "$1" $(sed -n 's/^__LIBTEST_SUMMARY__ \([0-9]*\) \([0-9]*\) \([0-9]*\)$/\1 \2 \3/p' "$D/$1/out")
    if [ $# != 4 ]; then
        echo "FAIL: qemu-corpus: job $1 gave no summary:"
        tail -5 "$D/$1/out" | sed 's/^/    /'
        exit 1
    fi
    P=$((P + $2)); F=$((F + $3)); S=$((S + $4))
    sed -n 's/^__LIBTEST_FAILED__//p' "$D/$1/out" | sed 's/ \([^ (]*\.tcyr\)/\n\1 /g' | sed '/^$/d' >> "$D/failed"
    sed -n 's/^__LIBTEST_SAID__ /    /p' "$D/$1/out"   # what each failing file's compile or run said (the runner's `_said`)
    sed -n 's/^__LIBTEST_SKIPPED__ /  SKIP (no real assertion under qemu): /p' "$D/$1/out"
}
_listed() { awk -F'|' -v h="$1" -v f="$2" '$1 == h && $2 == f { print $3 }' "$D/known"; }

# The files that run alone, after the rest (/dev/null keeps grep off stdin and never matches).
xargs grep -l '^# corpus: serial' /dev/null < "$D/sel" > "$D/serial"
grep -vxF -f "$D/serial" "$D/sel" > "$D/pool"
NP=$(grep -c . "$D/pool")
if [ "$JOBS" -gt "$NP" ]; then JOBS=$NP; fi
k=0
while [ "$k" -lt "$JOBS" ]; do
    awk -v n="$JOBS" -v k="$k" 'NR % n == k' "$D/pool" > "$D/list"
    _job "j$k" "$D/list"
    k=$((k + 1))
done
wait
PIDS=""
P=0; F=0; S=0
: > "$D/failed"
k=0
while [ "$k" -lt "$JOBS" ]; do _report "j$k"; k=$((k + 1)); done
if [ -s "$D/serial" ]; then
    _job alone "$D/serial"
    wait
    PIDS=""
    _report alone
fi
if [ $((P + F + S)) != "$N" ]; then echo "FAIL: qemu-corpus: ran $((P + F + S)) of $N files"; exit 1; fi

# ── the verdict ──
BAD=0
KNOWN=0
AGAIN=0
if [ "$N" = 1 ] && [ "$F" = 1 ]; then
    if "$D/cc" < "$(cat "$D/sel")" > /dev/null 2> "$D/one.err"; then cat "$D"/*/_ltout; else grep -A3 '^error' "$D/one.err"; fi
fi
cp "$D/failed" "$D/first"
_TIMED='clock_now_|now_ns|bench_|sleep_ms|SYS_NANOSLEEP|_timeout|deadline'   # the source of a file that measures time
FIRST=$(grep -c . "$D/first")
while read -r f note; do
    why=$(_listed fails "$f")
    [ -n "$why" ] || why=$(_listed 'may fail' "$f")
    if [ -n "$why" ] && "$D/cc" < "tests/tcyr/$f" > /dev/null 2>&1; then
        KNOWN=$((KNOWN + 1)); F=$((F - 1))
        echo "  known: $f: $why"
        continue
    fi
    if [ "$FIRST" -le 10 ]; then
        echo "tests/tcyr/$f" > "$D/list"
        AGAIN=$((AGAIN + 1)); F=$((F - 1))
        _job "again$AGAIN" "$D/list"
        wait
        PIDS=""
        : > "$D/failed"
        _report "again$AGAIN"
        if [ -s "$D/failed" ]; then note="$note(twice: the second time alone)"
        elif grep -qE "$_TIMED" "tests/tcyr/$f"; then echo "  ran again alone, and passed: $f: it measures time $note"; continue
        else P=$((P - 1)); note="$note(run again alone it passed, and it measures no time)"; fi
    fi
    BAD=$((BAD + 1))
    echo "  FAIL: $f $note"
done < "$D/first"
# A row that names no file, whatever qemu it is for; then one whose file ran and did not fail: qemu can do it now, or the
# test changed.
if [ -z "$WHAT" ]; then
    for f in $(printf '%s' "$_QC_LIST" | awk -F'|' 'NF == 4 && !s[$3]++ { print $3 }'); do
        [ -f "tests/tcyr/$f" ] || { BAD=$((BAD + 1)); echo "  FAIL: $f is on the list of what qemu cannot do, and is no file of the corpus: take its row out of scripts/qemu-corpus.sh"; }
    done
fi
for f in $(awk -F'|' '$1 == "fails" { print $2 }' "$D/known"); do
    if grep -qxF "tests/tcyr/$f" "$D/sel" && ! grep -q "^$f " "$D/first"; then
        BAD=$((BAD + 1)); echo "  FAIL: $f is on the list of what qemu-$ARCH cannot do, and it did not fail: take its row out of scripts/qemu-corpus.sh"
    fi
done
V=PASS
if [ "$BAD" != 0 ]; then V=FAIL; fi
echo "$V: qemu-corpus: $ARCH under $(basename "$QEMU")${QV:+ $QV}: $N .tcyr run: $P passed, $S skipped, $KNOWN failed as listed, $BAD wrong"
[ "$BAD" = 0 ]
