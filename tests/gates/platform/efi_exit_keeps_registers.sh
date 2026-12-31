#!/bin/sh
# tests/gates/platform/efi_exit_keeps_registers.sh — 6.8.5
#
# A UEFI IMAGE GIVES THE FIRMWARE ITS REGISTERS BACK, HOWEVER IT RETURNS.
#
# THE DEFECT (every UEFI image). Firmware calls an image as any MS x64 fn: rbx, rbp, rdi, rsi, r12 - r15 and xmm6 - xmm15 are
# the caller's. The image's landing took r13, r14 and r15 for itself, and an exit from inside a fn (`syscall(60, x)`, and every
# abort of lib/) left what the fns on the way had in the others. The firmware used its own rbx next: a #GP there, under OVMF,
# where an ordinary return had gone well by luck.
#
# THE FIX. The landing begins with the registers on the stack and a return address that puts them back (`EEFI_KEEP_REGS`,
# src/backend/x86/emit.cyr): each `ret` to the firmware goes through it.
#
# ROWS. tests/fixtures/efi_caller.cyr maps an image into a Linux process and calls it as firmware does, with a value of its own
# in each of those registers, and says which came back with another. An image that returns from the end of its top level, one
# from a `syscall(60, x)` there, one from efi_main, one from a fn whose callers have values in registers, one from a fn with
# floats in xmm6 - xmm9, one that stops for a closure without memory, one whose own asm returns: built by cycc, with
# CYRIUS_RELEASE=1 too, and by the Windows compiler's source. On a firmware: _efi_ovmf_fn_exit_gate (programs/checks/platform_efi.cyr).
#
# mutant: registers_not_kept src/backend/x86/emit.cyr _x86_landing "        EEFI_KEEP_REGS(S);\n" => "" -> "from the end"
# mutant: two_of_them_swapped src/backend/x86/emit.cyr EEFI_KEEP_REGS "EDISP32(S, 0x5C415D41);" => "EDISP32(S, 0x5D415C41);" -> "from the end"
# mutant: vectors_not_loaded src/backend/x86/emit.cyr EEFI_KEEP_REGS "_efi_xmms(S, 0x10);" => "_efi_xmms(S, 0x11);" -> "with floats in registers"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC=$(pwd)/$CC ;; esac
G=efi_exit_keeps_registers
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_MONOMORPH \
    CYRIUS_PIE CYRIUS_POISON CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
"$CC" < tests/fixtures/efi_caller.cyr > "$T/caller" 2> "$T/err" && [ -s "$T/caller" ] && chmod +x "$T/caller" \
    || { echo "FAIL: $G: the caller did not build: $(grep -m1 '^error' "$T/err")"; exit 1; }
drv_cc main_win "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
row() { # <what> <status wanted>, the source on stdin
    cat > "$T/s.cyr"
    for b in "cycc $CC CYRIUS_DCE=0" "cycc,_CYRIUS_RELEASE=1 $CC CYRIUS_RELEASE=1" "the_Windows_compiler $T/main_win CYRIUS_DCE=0"; do
        who=${b%% *}; b=${b#* }; l="$1 ($(echo "$who" | tr _ ' ' | sed 's/CYRIUS RELEASE/CYRIUS_RELEASE/'))"
        rc=0; env "${b#* }" CYRIUS_TARGET_EFI=1 "${b%% *}" < "$T/s.cyr" > "$T/i.efi" 2> "$T/err" || rc=$?
        if [ "$rc" -ne 0 ] || [ ! -s "$T/i.efi" ]; then bad "$l: did not build: $(grep -m1 '^error' "$T/err")"; continue; fi
        rc=0; timeout 30 "$T/caller" "$T/i.efi" > "$T/out" 2>&1 || rc=$?
        got=$(tr '\n' ' ' < "$T/out")
        if [ "$rc" -eq 0 ] && [ "$got" = "status $2 " ]; then ok "$l: status $2 and every register"; else bad "$l: exit $rc, '$got' (want 'status $2' and no register named)"; fi
    done
}
row "from the end of its top level" 7 <<'EOF'
var q = 7;
EOF
row "from a syscall(60, x) there" 9 <<'EOF'
var q = 9;
syscall(60, q);
EOF
row "from efi_main" 25 <<'EOF'
fn hot(n) { var t = 0; for (var i = 0; i < n; i += 1) { t = t + i * n; } return t; }
fn efi_main(h, st) { return hot(4) + 1; }
EOF
row "from a fn, with values of its callers in registers" 24 <<'EOF'
fn hot(n) { var t = 0; for (var i = 0; i < n; i += 1) { t = t + i * n; } if (t > 5) { syscall(60, t); } return t; }
fn mid(n) { var a = n * 3; var b = a + n; for (var i = 0; i < n; i += 1) { a = a + b * i; b = b + a; } var c = hot(n); return a + b + c; }
fn efi_main(h, st) { return mid(4) + 1; }
EOF
row "from a fn with floats in registers" 55 <<'EOF'
fn flt(n: i64, x: f64): i64 {
    var a: f64 = x * 2.0; var b: f64 = x + 1.0; var c: f64 = a * b;
    for (var i = 0; i < n; i += 1) { a = a + b * c; b = b + a; c = c - b * x; }
    var r = f64_to(a + b + c);
    if (n > 2) { syscall(60, r & 63); }
    return r;
}
fn efi_main(h, st) { return flt(4, 1.5) & 63; }
EOF
row "from a closure that has no memory" 70 <<'EOF'
var ONE[64];
var LEFT = 1;
fn alloc(n) { if (LEFT == 0) { return 0; } LEFT = LEFT - 1; return &ONE; }
fn mk(k) { return |x| x + k; }
fn efi_main(h, st) { var a = mk(61); if (callptr(a, 4) != 65) { return 1; } mk(4); return 5; }
EOF
row "from an asm block of its own" 3 <<'EOF'
kernel;
asm {
    0x48; 0x83; 0xC4; 0x08;          # add rsp, 8: the landing's seed
    0xB8; 0x03; 0x00; 0x00; 0x00;    # mov eax, 3
    0xC3;                            # ret
}
EOF
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G ($GATE_FAILS row(s) red)"; exit 1; fi
[ "$GATE_ROWS" -ge 21 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran (floor 21)"; exit 1; }
echo "PASS: $G ($GATE_ROWS rows)"
