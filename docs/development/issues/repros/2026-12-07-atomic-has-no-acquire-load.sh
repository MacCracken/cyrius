#!/bin/sh
# lib/atomic.cyr has no acquire load: on aarch64 `atomic_load` is a plain `ldr`, so a reader's two
# loads (flag, then payload) are unordered. Builds a publish/read probe with --aarch64 and prints
# what each lib/atomic.cyr fn compiles to. The binary is stripped; the fns sit in source order.
# Usage: sh 2026-12-07-atomic-has-no-acquire-load.sh
# Needs `cyrius`, `aarch64-linux-gnu-objdump`, and `qemu-aarch64` for the run line.
set -u
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1
cat > acq.cyr <<'EOF'
include "lib/atomic.cyr"

var payload = 0;
var flag = 0;

# Writer: payload, full fence, flag (the lib/freelist.cyr release pattern).
fn writer(): i64 {
    atomic_store(&payload, 42);
    atomic_fence();
    atomic_store(&flag, 1);
    return 0;
}

# Reader: flag, then payload. Nothing orders the second load after the first on aarch64.
fn reader(): i64 {
    if (atomic_load(&flag) == 0) { return 0 - 1; }
    return atomic_load(&payload);
}

fn main(): i64 {
    writer();
    return reader();
}

var exit_code = main();
syscall(60, exit_code);
EOF
cyrius build --aarch64 acq.cyr acq-a64 2>&1 | tail -1
command -v qemu-aarch64 >/dev/null && { qemu-aarch64 ./acq-a64; echo "run (single thread): exit=$?"; }
aarch64-linux-gnu-objdump -d acq-a64 > acq.dis
echo "-- every load/store/barrier instruction that touches a pointer argument, and every bl:"
grep -E 'ldr	x0, \[x0\]|str	x0, \[x1\]|ldaxr|stlxr|clrex|dmb|ldar|stlr|	bl	' acq.dis
echo "-- ldar / stlr present: $(grep -cE '	(ldar|stlr)	' acq.dis)"
