#!/bin/sh
# compiler_arena_refused.sh — 6.6.20. A compiler that cannot map its 246 MiB arena says so.
#
# Every Linux-hosted fork grew its arena with `syscall(SYS_BRK, S + 0xF600000)` and IGNORED the
# result (main.cyr, main_aarch64.cyr, main_aarch64_native.cyr, main_cx.cyr's Linux arm), and
# main_win.cyr / main_cx.cyr's Windows arm used the mmap / VirtualAlloc result unchecked. Under an
# rlimit (`ulimit -v`, `ulimit -d` — a CI runner, a container, a shared box) the arena was simply
# not there, and cycc died on its first heap store: SIGSEGV, exit 139, not one word. The Mach-O
# paths already refused by name.
#
# Rows: each Linux-runnable fork (tests/gates/drivers.inc) under `ulimit -v` exits 1 naming the arena (and never 139); x86
# under `ulimit -d` too; the native aarch64 fork under qemu-aarch64, swept across limits because
# qemu itself needs a share of the address space — every limit must end in qemu's own refusal,
# the named arena refusal or a clean compile, never a guest SIGSEGV, and at least one must reach
# the named refusal (anti-vacuous). Positive control: with no limit every fork compiles the probe.
# The PE VirtualAlloc arms (cycc.exe, cx.exe) cannot be starved under wine; they are checked by
# reading only. cycc_cx's agnos arm cannot run here either (no agnos userland on this host): it
# grew its arena with brk, and agnos syscall 12 is sync(), which returns 0, so S was 0 and no
# arena existed. Its rows build the agnos cycc_cx, require the named agnos refusal in that binary
# (and not in the Linux one), and read the arm: mmap(27), never brk / syscall 12.
#
# MUTATION LEDGER (6.6.20, scratch copies of src/, never the repo):
#   real tree                                       -> GREEN
#   main.cyr's check deleted (`if (_arena_top < …)` -> `if (0 == 1)`), cycc rebuilt
#                                                   -> RED "x86 ulimit -v 200000: rc 139" + "x86 ulimit -d"
#   the native fork's check deleted the same way    -> RED "a64n: 5 limit(s) ended in a signal"
#                                                      + "no limit in the sweep reached the named refusal"
#   main_cx.cyr's agnos arm put back to `var S = syscall(SYS_BRK, 0); syscall(SYS_BRK, S + 0xF600000);`
#                                                   -> RED "agnos_cx: the agnos build lacks the named refusal"
#                                                      + "agnos_cx: the arm calls brk / syscall 12"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT" || { echo "FAIL: compiler_arena_refused: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: compiler_arena_refused: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: compiler_arena_refused: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fail=0; rows=0
bad() { echo "  FAIL: compiler_arena_refused $1"; fail=$((fail + 1)); }
ulimit -c 0   # the pre-fix shape is a SIGSEGV; never leave a core behind

mkdir "$T/cc"
printf 'var x = 7;\nsyscall(60, x);\n' > "$T/p.cyr"

# Run "$3"... under `ulimit $1 $2` in a SUBSHELL: the limit binds only the command, and the
# `exec` replaces the subshell (which inherits none of this script's traps), never this script —
# so the EXIT trap above still runs (check_sh_targeted_path_cleans_up.sh axis 3's census).
# A limit the shell cannot set is exit 3, never a silent unlimited run.
ulrun() { ( ulimit -c 0; ulimit "$1" "$2" || exit 3; shift 2; exec "$@" ); }

# one row: $1 label, $2 ulimit flag, $3 limit (KiB), $4 command
limited() {
    rows=$((rows + 1))
    rc=0
    ulrun "$2" "$3" "$4" < "$T/p.cyr" > "$T/o" 2> "$T/e" || rc=$?
    if [ "$rc" != 1 ] || ! grep -q 'cannot map the 246 MiB compiler arena' "$T/e"; then
        bad "$1 ulimit $2 $3: rc $rc, stderr '$(head -c 160 "$T/e" | tr '\n' ' ')' (want rc 1 naming the compiler arena)"
    fi
}
for d in $(drivers here=direct); do
    l=$(drv "$d" label); c="$T/cc/$d"
    drv_cc "$d" "$T/cc" || { echo "FAIL: compiler_arena_refused: $DRV_WHY"; exit 1; }
    rows=$((rows + 1)); rc=0
    "$c" < "$T/p.cyr" > "$T/o" 2> "$T/e" || rc=$?
    [ "$rc" = 0 ] && [ -s "$T/o" ] || bad "$l positive control: rc $rc with no limit"
    limited "$l" -v 200000 "$c"
done
limited x86 -d 150000 "$CC"
# 6.8.9: with the memory that a program of one line needed through 6.8.8 (1,570 MiB), and with 600,000 KiB, the compiler
# compiles itself. Between the two nothing is refused: 6.8.8 compiled it at 1,700,000 and refused at 1,850,000, for the heap
# took its first 256 MiB and the source had none left.
for v in 600000 1000000 1610000 1850000; do
    rows=$((rows + 1)); rc=0
    ulrun -v "$v" "$CC" < src/main.cyr > "$T/o" 2> "$T/e" || rc=$?
    [ "$rc" = 0 ] && [ "$(wc -c < "$T/o")" -gt 1000000 ] || bad "x86 compiles itself under ulimit -v $v: rc $rc, '$(grep -a -m1 '^error' "$T/e")'"
done

for d in $(drivers here!=direct here!=none); do   # under an emulator
    l=$(drv "$d" label); rc=0
    drv_cc "$d" "$T/cc" || rc=$?
    case $rc in
        0) ;;
        77) echo "  SKIP (named): the $l row — $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); continue ;;
        *) echo "FAIL: compiler_arena_refused: $DRV_WHY"; exit 1 ;;
    esac
    named=0; segv=0
    for v in 300000 350000 400000 450000 500000 600000; do
        rc=0
        ulrun -v "$v" "$T/cc/$d" < "$T/p.cyr" > "$T/o" 2> "$T/e" || rc=$?
        grep -q 'cannot map the 246 MiB compiler arena' "$T/e" && named=$((named + 1))
        [ "$rc" -ge 128 ] && [ "$rc" != 255 ] && { segv=$((segv + 1)); echo "    $l ulimit -v $v: rc $rc (a signal)"; }
    done
    rows=$((rows + 1))
    [ "$segv" = 0 ] || bad "$l: $segv limit(s) ended in a signal, not a refusal"
    [ "$named" -ge 1 ] || bad "$l: no limit in the sweep reached the named arena refusal (the row is vacuous)"
done

# cycc_cx's agnos arm (read-only rows; see the header).
AGMSG='cannot map the 246 MiB compiler arena (agnos mmap refused it)'
rows=$((rows + 1))
if ! CYRIUS_TARGET_AGNOS=1 sh -c "cat src/main_cx.cyr | $CC > $T/cx_ag 2> $T/cx_ag.err" \
   || [ "$(wc -c < "$T/cx_ag" | tr -d ' ')" -lt 1024 ]; then
    bad "agnos_cx: CYRIUS_TARGET_AGNOS=1 build of src/main_cx.cyr failed: $(grep -m1 -i error "$T/cx_ag.err")"
elif ! grep -aqF "$AGMSG" "$T/cx_ag"; then
    bad "agnos_cx: the agnos build lacks the named refusal '$AGMSG'"
fi
rows=$((rows + 1))
grep -aqF "$AGMSG" "$T/cc/main_cx" && bad "agnos_cx: the LINUX cycc_cx carries the agnos refusal (the arm is not #ifdef'd)"
awk '/^#ifdef CYRIUS_TARGET_AGNOS/{b=1; t=""; next} b&&/^#endif/{if (t ~ /var S =/) printf "%s", t; b=0; next} b{t=t $0 "\n"}' \
    src/main_cx.cyr > "$T/agarm"
rows=$((rows + 1))
if [ ! -s "$T/agarm" ]; then
    bad "agnos_cx: no '#ifdef CYRIUS_TARGET_AGNOS' arm assigning the arena base S in src/main_cx.cyr"
else
    grep -v '^ *#' "$T/agarm" | grep -Eq 'SYS_BRK|syscall\(12[,)]' && bad "agnos_cx: the arm calls brk / syscall 12 (sync() on agnos: S = 0, no arena)"
    grep -v '^ *#' "$T/agarm" | grep -q 'syscall(27, 0xF600000)' || bad "agnos_cx: the arm does not map the arena with agnos mmap(27)"
fi

if [ "$fail" -ne 0 ]; then echo "FAIL compiler_arena_refused: $fail of $rows row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: compiler_arena_refused — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS compiler_arena_refused: $rows rows — every compiler that runs here ($(drivers here!=none | tr '\n' ' ')) refuses an unmappable arena by name; cycc_cx's agnos arm maps with mmap(27) and refuses by name"
exit 0
