#!/bin/sh
# tests/gates/platform/simd_avx2_os_check.sh — 6.7.19
#
# simd_has_avx2() / simd_has_fma() ANSWER 1 ONLY WHERE YMM CODE RUNS. Until 6.7.19 simd_has_avx2()
# read CPUID.7.0:EBX bit 5 alone and simd_has_fma() CPUID.1:ECX bit 12 alone (lib/simd.cyr). Neither
# checked that the OS saves the ymm state — CPUID.1:ECX.OSXSAVE (bit 27), then XCR0 bits 2:1 = 11b —
# without which every VEX instruction #UDs, and simd_has_avx2() never checked that leaf 7 exists
# (CPUID.0:EAX >= 7: a leaf above the maximum returns the HIGHEST basic leaf's data, and leaf 4's EBX
# bit 5 is part of the cache line size). Under `noxsave` or a hypervisor masking XSAVE both said 1, and
# under a CPUID leaf capped below 7 simd_has_avx2() did (FMA3 is a leaf-1 bit: the cap leaves it standing),
# and the ymm kernel they gate (every gated lib wrapper, every consumer following the guide) died with
# SIGILL. Both now go through `_simd_os_ymm()` (Intel SDM vol. 1 §14.3, §14.5.3, §14.7.1).
# Filed: docs/development/issues/archived/2026-11-19-simd-has-avx2-skips-the-os-check.md
#
# x86_64 Linux only (qemu-x86_64 user mode stands in for each CPU; anything else is a named SKIP,
# exit 77, as is a missing qemu-x86_64). Every run is under `ulimit -c 0` in the scratch dir: qemu
# writes a ~270 MB core on a SIGILL.
#   R  the FILED repro, verbatim (behind the stdlib includes its `cyrius build` prepend supplied),
#      exits 0 natively and under each CPU model below (before: 132, SIGILL, under max,-xsave;
#      1, MISMATCH, under Haswell,level=4,-avx2)
#   T  tests/tcyr/crossos/simd_has_avx2_consistent.tcyr exits 0 natively and under each model: both
#      answers equal an SDM check written apart from lib/simd.cyr's probes, the gated ymm kernels
#      run and match the SSE path whenever an answer is 1, the dispatching wrappers run, and the
#      rule rows drive each bit (the AVX bit and XCR0 no qemu model separates from OSXSAVE)
#   A  the tcyr's printed answers per model: max,-xsave 0/0 · Haswell,level=4,-avx2 0/1 (no leaf 7;
#      FMA and the ymm state are there) · Nehalem 0/0 · max,level=0 (Intel vendor),-xsave 0/0 (leaf
#      1 then reads leaf 0's "ntel", whose bit 27 looks like OSXSAVE — xgetbv must not run) ·
#      Haswell,-xsave 0/0 · max 1/1 (the positive control: the check does not over-refuse) · Haswell,level=1
#      and Haswell,level=6 0/1 (polish F4: the guide's exact rule — a leaf capped at 1-6 leaves the leaf-1 FMA
#      bit standing, where the guide said "a capped CPUID leaf" answers 0 for both)
#   N  the native answers equal the kernel's view in /proc/cpuinfo (the avx2 / fma flags, which
#      Linux clears when it does not enable the ymm state) — an oracle independent of both probes
#
# Since 6.7.23 the probes, `_simd_ymm_rule`, `_simd_os_ymm` and the FMA answer (`_simd_fma3`, which simd_has_fma()
# returns) are in lib/cpuid.cyr, which lib/simd.cyr includes; the AVX2 rule stays in lib/simd.cyr.
#
# MUTATION LEDGER (2026-12-11, each a copy of lib/ with ONE change, the tcyr / repro rebuilt from it):
#   lib/simd.cyr as of 6.7.18 (the fix reverted) -> RED: R exits 132 under max,-xsave and
#     Haswell,-xsave, 1 under Haswell,level=4,-avx2; T does not build (no `_simd_ymm_rule`), and
#     the tcyr without its rule rows, against the old probes, exits 132 under max,-xsave /
#     Haswell,-xsave / Haswell,level=4,-avx2 (f64v256_abs is AVX2) / max,level=0,-xsave, with A
#     red on each (1/1, 1/1, 1/1, 0/1)
#   leaf 1 read without the max-leaf >= 1 guard  -> RED: R and T 132 under max,level=0 (xgetbv #UD)
#   `_simd_ymm_rule` without max_leaf < 1        -> RED: T's rule row "no leaf 1", every run
#   `_simd_avx2_rule` without max_leaf < 7       -> RED: T's rule rows every run; 132 under
#                                                   Haswell,level=4,-avx2
#   xgetbv run without the OSXSAVE test          -> RED: R and T 132 under max,-xsave, Nehalem,
#                                                   max,level=0 and Haswell,-xsave
#   `_simd_ymm_rule` without its OSXSAVE / AVX / XCR0 line -> RED: T's rule rows, every run
#   `_simd_avx2_rule` without its os_ymm line    -> RED: T's rule row every run; 132 under max,-xsave
#   simd_has_fma() without `_simd_os_ymm()`      -> RED: T 132 and A 0/1 under max,-xsave,
#                                                   max,level=0 and Haswell,-xsave
#   simd_has_fma() also 0 below leaf 7 (the guide's old "a capped CPUID leaf" claim as code)
#                                                -> RED: T (fma 0, the SDM check 1) and A 0/0 under
#                                                   Haswell,level=4,-avx2, level=1 and level=6 (measured,
#                                                   polish F4)
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 2
CC=${CYCC:-"$R/build/cycc"}
G=simd_avx2_os_check
if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
    echo "SKIP: $G — runs on an x86_64 Linux host only (qemu-x86_64 user mode models each CPU)"; exit 77
fi
if ! command -v qemu-x86_64 >/dev/null 2>&1; then
    echo "SKIP: $G — qemu-x86_64 is not installed (the CPU-model rows need qemu's user-mode emulator)"; exit 77
fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0
fails=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# The filed repro, VERBATIM (issue § Reproduction), behind the stdlib its `cyrius build` prepend
# supplied (println / println_int, alloc_init, fncall1).
cat > "$T/repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
# Repro for 2026-11-19-simd-has-avx2-skips-the-os-check.md (x86_64 only).
#
# simd_has_avx2() answers from CPUID.7.0:EBX bit 5 alone. It does not check that the OS has
# enabled the AVX register state (CPUID.1:ECX.OSXSAVE, then XCR0 bits 2:1), nor that leaf 7
# exists at all (CPUID.0:EAX >= 7). This file computes the check the Intel SDM prescribes
# beside it and, like a consumer, runs a ymm kernel whenever simd_has_avx2() says yes.
#
#   cyrius build docs/development/issues/repros/2026-11-19-simd-has-avx2-skips-the-os-check.cyr /tmp/avx2os
#   ulimit -c 0                                     # qemu writes a ~270 MB core on the SIGILL
#   /tmp/avx2os;                                    echo $?   # 0 on an AVX2 box: both agree
#   qemu-x86_64 -cpu max,-xsave /tmp/avx2os;            echo $?   # 132 today: SIGILL in the kernel
#   qemu-x86_64 -cpu Haswell,level=4,-avx2 /tmp/avx2os; echo $?   # 1 today: says yes without AVX2
#
# Once simd_has_avx2() does the full check, every line exits 0.

include "lib/simd.cyr"

var _rp_buf[8];

# CPUID.0:EAX (the maximum basic leaf) into *out.
fn rp_cpuid0_eax(out): i64 {
    asm {
        param_load(rdi, 0);
        0x53;                          # push rbx
        0x31; 0xC0;                    # xor eax, eax  (leaf 0)
        0x31; 0xC9;                    # xor ecx, ecx
        0x0F; 0xA2;                    # cpuid
        0x48; 0x89; 0x07;              # mov [rdi], rax
        0x5B;                          # pop rbx
    }
    return 0;
}

# CPUID.1:ECX into *out.
fn rp_cpuid1_ecx(out): i64 {
    asm {
        param_load(rdi, 0);
        0x53;                          # push rbx
        0xB8; 0x01; 0x00; 0x00; 0x00;  # mov eax, 1
        0x31; 0xC9;                    # xor ecx, ecx
        0x0F; 0xA2;                    # cpuid
        0x48; 0x89; 0x0F;              # mov [rdi], rcx
        0x5B;                          # pop rbx
    }
    return 0;
}

# CPUID.7.0:EBX into *out.
fn rp_cpuid7_ebx(out): i64 {
    asm {
        param_load(rdi, 0);
        0x53;                          # push rbx
        0xB8; 0x07; 0x00; 0x00; 0x00;  # mov eax, 7
        0x31; 0xC9;                    # xor ecx, ecx  (sub-leaf 0)
        0x0F; 0xA2;                    # cpuid
        0x48; 0x89; 0x1F;              # mov [rdi], rbx
        0x5B;                          # pop rbx
    }
    return 0;
}

# XCR0 (low 32 bits) into *out. xgetbv itself #UDs unless CPUID.1:ECX.OSXSAVE is set.
fn rp_xcr0(out): i64 {
    asm {
        param_load(rdi, 0);
        0x31; 0xC9;                    # xor ecx, ecx  (XCR0)
        0x0F; 0x01; 0xD0;              # xgetbv        (edx:eax = XCR0)
        0x48; 0x89; 0x07;              # mov [rdi], rax
    }
    return 0;
}

fn rp_get(fp): i64 {
    store64(&_rp_buf, 0);
    fncall1(fp, &_rp_buf);
    return load64(&_rp_buf) & 0xFFFFFFFF;
}

# The check Intel SDM vol. 1 §14.7.1 prescribes for AVX2, plus the max-leaf guard.
fn rp_avx2_usable(): i64 {
    var max_leaf = rp_get(&rp_cpuid0_eax);
    if (max_leaf < 7) { return 0; }
    var ecx = rp_get(&rp_cpuid1_ecx);
    if (((ecx >> 27) & 1) == 0) { return 0; }    # OSXSAVE: the OS uses XSAVE, xgetbv is legal
    if (((ecx >> 28) & 1) == 0) { return 0; }    # AVX
    if ((rp_get(&rp_xcr0) & 6) != 6) { return 0; }  # XCR0: SSE and AVX state enabled
    var ebx = rp_get(&rp_cpuid7_ebx);
    return (ebx >> 5) & 1;                        # AVX2
}

fn main() {
    alloc_init();
    var says = simd_has_avx2();
    var usable = rp_avx2_usable();
    println("simd_has_avx2():");
    println_int(says);
    println("AVX2 usable (SDM check):");
    println_int(usable);
    if (says == 1) {
        # What every gated caller does next: run a 256-bit kernel.
        var a[32];
        var b[32];
        var r[32];
        var i = 0;
        while (i < 4) { store64(&a + i * 8, 1.5); store64(&b + i * 8, 2.0); i = i + 1; }
        f64v256_add(&r, &a, &b, 4);
        println("ymm kernel ran");
    }
    if (says != usable) {
        println("MISMATCH: simd_has_avx2() disagrees with the SDM check");
        return 1;
    }
    return 0;
}

var rc = main();
syscall(60, rc);
EOF

# $1 = label, $2 = source; builds $T/<label> from the tree (cwd = the tree, so include "lib/…"
# resolves). Prints nothing on success.
build() {
    rc=0
    "$CC" < "$2" > "$T/$1" 2> "$T/$1.err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/$1" ]; then
        bad "$1 does not build (rc $rc: $(grep -v 'unreachable fns' "$T/$1.err" | head -2 | tr '\n' ' ' || true))"
        return 1
    fi
    chmod +x "$T/$1"
    return 0
}

# $1 = binary, $2 = qemu -cpu model or "native"; runs it in $T, output in $T/out, status in $RC.
# The outer 2>/dev/null takes the subshell's own "Illegal instruction" job line (the row says it).
run() {
    RC=0
    if [ "$2" = native ]; then (cd "$T" && "$T/$1" > "$T/out" 2>&1) 2>/dev/null || RC=$?
    else (cd "$T" && qemu-x86_64 -cpu "$2" "$T/$1" > "$T/out" 2>&1) 2>/dev/null || RC=$?
    fi
}

MODELS="max,-xsave Haswell,level=4,-avx2 Haswell,level=1 Haswell,level=6 Nehalem"
MODELS="$MODELS max,level=0,vendor=GenuineIntel,-xsave Haswell,-xsave max"

# ---- R: the filed repro, verbatim ----
if build repro "$T/repro.cyr"; then
    for m in native $MODELS; do
        run repro "$m"
        if [ "$RC" = 0 ]; then ok "R  repro [$m] exits 0"
        else bad "R  repro [$m] exits $RC (expected 0): $(grep -v TCG "$T/out" | tr '\n' ' ' | cut -c1-160 || true)"; fi
    done
fi

# ---- T + A: the crossos row under each model, and its printed answers ----
# $1 = model, $2 = the expected "avx2/fma"
expect() {
    case "$1" in
        max,-xsave) echo 0/0 ;;
        Haswell,level=4,-avx2) echo 0/1 ;;
        Haswell,level=1) echo 0/1 ;;
        Haswell,level=6) echo 0/1 ;;
        Nehalem) echo 0/0 ;;
        max,level=0,vendor=GenuineIntel,-xsave) echo 0/0 ;;
        Haswell,-xsave) echo 0/0 ;;
        max) echo 1/1 ;;
        *) echo "?" ;;
    esac
}
answers() {
    sed -n 's/^simd_has_avx2_consistent: simd_has_avx2 = \([01]\), simd_has_fma = \([01]\)$/\1\/\2/p' "$T/out" | head -1 || true
}
TC="$R/tests/tcyr/crossos/simd_has_avx2_consistent.tcyr"
if build tcyr "$TC"; then
    for m in native $MODELS; do
        run tcyr "$m"
        sum=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$T/out" | tail -1 || true)
        if [ "$RC" = 0 ] && echo "$sum" | grep -q ' 0 failed'; then ok "T  tcyr [$m] exits 0 ($sum)"
        else bad "T  tcyr [$m] exits $RC ($sum): $(grep -E 'FAIL|signal' "$T/out" | head -3 | tr '\n' ' ' || true)"; fi
        got=$(answers)
        if [ "$m" = native ]; then
            # N: the kernel's view. A flag line lists every feature Linux enabled.
            fl=$(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null || true)
            if [ -z "$fl" ]; then bad "N  /proc/cpuinfo has no flags line"; continue; fi
            ka=0; kf=0
            case " ${fl#*:} " in *" avx2 "*) ka=1 ;; esac
            case " ${fl#*:} " in *" fma "*) kf=1 ;; esac
            if [ "$got" = "$ka/$kf" ]; then ok "N  native answers $got = /proc/cpuinfo avx2/fma"
            else bad "N  native answers [$got], /proc/cpuinfo says avx2/fma = $ka/$kf"; fi
        else
            want=$(expect "$m")
            if [ "$got" = "$want" ]; then ok "A  [$m] simd_has_avx2/simd_has_fma = $got"
            else bad "A  [$m] simd_has_avx2/simd_has_fma = [$got], expected $want"; fi
        fi
    done
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s)"; exit 1; fi
echo "PASS: $G"
exit 0
