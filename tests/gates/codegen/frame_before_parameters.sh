#!/bin/sh
# frame_before_parameters.sh — 6.8.1
#
# EVERY FN RESERVES ITS FRAME BEFORE IT STORES A PARAMETER IN IT.
#
# WHY. What lies below the stack pointer is a signal handler's to overwrite: the kernel writes the handler's frame there
# (aarch64 Linux and riscv64 keep nothing back; x86_64 and macOS keep 128 bytes, 16 parameters). A closure and an
# `async fn`'s constructor stored their parameters first and lowered sp after, so a signal between the two gave the
# closure, or the Future, other arguments than the call's. Measured on a Raspberry Pi, 80,000 signals in one run: 1,707
# of 40,000,000 closure calls and 161 of 4,000,000 Futures were wrong; none since.
#
# The row is the code itself, for a signal cannot be timed to three instructions: in one program with a plain fn, an
# enum constructor, closures of two and of nine parameters, a capturing one, an `async fn` and a fn with nothing to keep,
# the instruction after each `<frame pointer> = sp` lowers sp (the last one's by 0). A row for every driver but cx, whose
# stack no signal reaches; a program that runs here is run too.
#
# mutant: closure_params_first src/frontend/parse/expr/factor.cyr _pf_closure "    var cl_frame_patch = ESUBRSP(S);\n" => "    var cl_frame_patch = 0;\n" -> "frame:"
# mutant: async_params_first src/frontend/parse/fn/def.cyr _async_emit_constructor "    var frame_patch = ESUBRSP(S);\n" => "    var frame_patch = 0;\n" -> "frame:"
# mutant: empty_frame_unread tests/gates/codegen/frame_before_parameters.sh lowers "00010113" => "00000013" -> "frame: rv64:"
# CHANGELOG [6.8.1]
#
# Exit 77 = could not run (an emulator is missing), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=frame_before_parameters
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
export CYRIUS_ASYNC=1
ulimit -c 0
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT

cat > "$T/p.cyr" <<'EOS'
var pool: i64[64];
fn alloc(n): i64 { return &pool; }
enum Shape { Dot; Box(w, h, d); }
fn direct(a, b, c): i64 { if (a) { return b; } return c; }
fn empty(): i64 { return 4; }
async fn later(a, b, c): i64 { return b; }
var two = |a, b| { return b; };
var nine = |a, b, c, d, e, f, g, h, i| { return i; };
fn cap(n): i64 { var f = |a| { return n; }; return 0; }
var box = Box(1, 2, 3);
var fut = later(1, 42, 3);
cap(empty());
syscall(60, direct(1, 42, 3));
EOS
FNS=12  # alloc, Box, direct, empty, later's body and its constructor, two, nine, cap, the closure in cap, and the two fns that
        # stop a program with no memory for a closure or a Future (6.8.5)

# <image> <backend>: the instruction after each one that sets the frame pointer, a line each
after() {
    case $2 in
        x86) od -An -v -tx1 "$1" | tr -d ' \n' | grep -o '554889e5........' | cut -c9- || true ;;
        aarch64) od -An -v -tx4 -w4 "$1" |
            awk '{ w = $1 } p == "910003fd" && q == "a9bf7bfd" { print w } { q = p; p = w }' ;;
        riscv64) od -An -v -tx4 -w4 "$1" | awk '{ w = $1 } p == "00010413" { print w } { p = w }' ;;
    esac
}
# x86_64: sub rsp, imm32 / imm8, or PE's probed `mov eax, imm32`. aarch64: sub sp, sp, #imm. riscv64: addi sp, sp, -imm,
# the lui of a frame past 4 KiB, or the addi sp, sp, 0 of an empty one
lowers() {
    case $1 in
        x86) echo '^(4881ec|4883ec|b8)' ;;
        aarch64) echo '^d1[0-7][0-9a-f][0-9a-f][37bf]ff$' ;;
        riscv64) echo '^([89a-f][0-9a-f][0-9a-f]10113|[0-9a-f]{5}2b7|00010113)$' ;;
    esac
}

NLEG=0
SKIPS=""
for d in $(drivers backend!=cx); do
    l=$(drv "$d" label)
    b=$(drv "$d" backend)
    rc=0; drv_emit "$d" "$T" || rc=$?
    if [ "$rc" = 77 ]; then SKIPS="$SKIPS $l"; echo "  SKIP: $l: $DRV_WHY"; continue; fi
    [ "$rc" = 0 ] || { bad "build: $l: $DRV_WHY"; continue; }
    NLEG=$((NLEG + 1))
    rc=0; "$T/$d.emit" < "$T/p.cyr" > "$T/p.$l" 2> "$T/p.err" || rc=$?
    drv_wrote "$d" "$rc" "$T/p.$l" "$T/p.err" "frame: $l" \
        || { bad "frame: $l: does not compile, exit $rc: $(grep -m1 '^error' "$T/p.err" || true)"; continue; }
    [ "$DRV_IMAGE" = 1 ] || continue
    after "$T/p.$l" "$b" > "$T/after"
    n=$(wc -l < "$T/after" | tr -d ' ')
    [ "$n" -ge "$FNS" ] || { bad "frame: $l: only $n prologues found, want $FNS: the scan does not read them"; continue; }
    odd=$(grep -vE "$(lowers "$b")" "$T/after" | tr '\n' ' ' || true)
    [ -z "$odd" ] && ok "frame: $l: each of $n fns lowers sp first" \
        || bad "frame: $l: $(echo "$odd" | wc -w | tr -d ' ') of $n fns run something else first: $odd"
    rc=0; drv_runs "$d" || rc=$?
    if [ "$rc" = 77 ]; then
        case $(drv "$d" runs) in none) ;; *) SKIPS="$SKIPS $l"; echo "  SKIP: run: $l: $DRV_WHY" ;; esac
        continue
    fi
    rc=0; drv_run "$d" "$T" "$T/p.$l" > "$T/p.out" 2>&1 || rc=$?
    [ "$rc" = 42 ] && ok "run: $l: exit 42" || bad "run: $l: exit $rc, want 42 $(head -c 100 "$T/p.out" | tr '\n' ' ')"
done
[ "$NLEG" -ge 6 ] || bad "only $NLEG drivers were read, want 6"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not run:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows on $NLEG drivers: every fn lowers sp before it stores a parameter$DRV_NOTYET_SAID"
exit 0
