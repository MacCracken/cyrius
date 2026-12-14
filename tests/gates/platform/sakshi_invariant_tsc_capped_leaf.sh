#!/bin/sh
# tests/gates/platform/sakshi_invariant_tsc_capped_leaf.sh — 6.7.20
#
# sakshi's invariant-TSC probe ANSWERS 0 WHERE THE CPU ANSWERS NO LEAF 0x80000007. Through sakshi
# 2.7.0 `_sk_cpuid_invariant_tsc` ran `mov eax, 0x80000007; cpuid` and trusted EDX bit 8 without
# reading CPUID.80000000h:EAX, the highest extended leaf. A leaf above it returns another leaf's
# data (on Intel, the highest BASIC leaf's), so under a VM `xlevel` cap bit 8 was a foreign bit —
# with the basic leaf capped at 1 it is leaf 1's EDX bit 8 (CX8), which every x86-64 part sets — and
# sakshi's clock init trusted a TSC that may not be invariant (or panicked "invariant TSC absent" on
# a part that has one). Fixed at sakshi 2.7.1 (`_sk_cpuid_max_ext`, `_sk_invariant_tsc_rule`) and
# refolded byte-identical by 6.7.20 (lib/sakshi.cyr).
# Filed: docs/development/issues/archived/2026-12-11-sakshi-invariant-tsc-no-max-extended-leaf-check.md
#
# x86_64 Linux only (qemu-x86_64 user mode stands in for each CPU; anything else is a named SKIP,
# exit 77, as is a missing qemu-x86_64). TCG has no invariant TSC and drops `+invtsc`, so every
# model answers 0 and the native run is the positive control.
#   C  the FILED repro, verbatim, prints 0 under each model: C1 max,vendor=GenuineIntel,level=1,
#      xlevel=0x80000001 (filed: 1) · C2 Haswell,level=1,xlevel=0x80000004 (filed: 1) · C3 max and
#      max,vendor=GenuineIntel (the uncapped models: 0, TCG has no invariant TSC)
#   N  natively the repro's answer equals the kernel's view: Linux sets `nonstop_tsc` in
#      /proc/cpuinfo from the same CPUID bit (arch/x86/kernel/cpu: x86_power bit 8) — an oracle
#      independent of sakshi's probe, and the positive control (1 on an invariant-TSC host)
#   U  `_sk_invariant_tsc_rule` over raw words, natively: max ext 0x80000006 with bit 8 -> 0 ·
#      0x80000007 with bit 8 -> 1 · 0x80000007 without it -> 0 · 0x80000001 with bit 8 (leaf 1's
#      CX8 read through the cap) -> 0 · 0x80000008 with bit 8 -> 1
#
# MUTATION LEDGER (2026-12-12, the tree's lib/sakshi.cyr replaced by sakshi 2.7.0, the fix reverted,
# then restored): RED — C1 and C2 print 1, U does not build (no `_sk_invariant_tsc_rule`); C3 and N
# stay green (the uncapped answers did not change).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 2
CC=${CYCC:-"$R/build/cycc"}
G=sakshi_invariant_tsc_capped_leaf
if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
    echo "SKIP: $G — runs on an x86_64 Linux host only (qemu-x86_64 user mode models each CPU)"; exit 77
fi
if ! command -v qemu-x86_64 >/dev/null 2>&1; then
    echo "SKIP: $G — qemu-x86_64 is not installed (the capped-leaf rows need qemu's user-mode emulator)"; exit 77
fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0
fails=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# The filed repro, VERBATIM (issue § Repro).
cat > "$T/repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/sakshi.cyr"
fn go(): i64 { println_int(_sk_cpuid_invariant_tsc()); return 0; }
var r = go();
syscall(SYS_EXIT, r);
EOF

# The rule over raw words: exits with the number of rows that disagree.
cat > "$T/rule.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/sakshi.cyr"
var B8 = 1 << 8;
var bad = 0;
if (_sk_invariant_tsc_rule(0x80000006, B8) != 0) { bad = bad + 1; println("U1 0x80000006 with bit 8 is not 0"); }
if (_sk_invariant_tsc_rule(0x80000007, B8) != 1) { bad = bad + 1; println("U2 0x80000007 with bit 8 is not 1"); }
var NB8 = 0xFFFFFFFF ^ B8;
if (_sk_invariant_tsc_rule(0x80000007, NB8) != 0) { bad = bad + 1; println("U3 0x80000007 without bit 8 is not 0"); }
if (_sk_invariant_tsc_rule(0x80000001, B8) != 0) { bad = bad + 1; println("U4 0x80000001 with bit 8 is not 0"); }
if (_sk_invariant_tsc_rule(0x80000008, B8) != 1) { bad = bad + 1; println("U5 0x80000008 with bit 8 is not 1"); }
syscall(SYS_EXIT, bad);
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

# $1 = binary, $2 = qemu -cpu model or "native"; output in $T/out (qemu's TCG feature warnings
# go to stderr, kept apart in $T/err), status in $RC.
run() {
    RC=0
    if [ "$2" = native ]; then (cd "$T" && "$T/$1" > "$T/out" 2> "$T/err") 2>/dev/null || RC=$?
    else (cd "$T" && qemu-x86_64 -cpu "$2" "$T/$1" > "$T/out" 2> "$T/err") 2>/dev/null || RC=$?
    fi
}

# ---- C + N: the filed repro ----
if build repro "$T/repro.cyr"; then
    for row in "C1 max,vendor=GenuineIntel,level=1,xlevel=0x80000001" \
               "C2 Haswell,level=1,xlevel=0x80000004" \
               "C3 max" \
               "C3 max,vendor=GenuineIntel"; do
        id=${row%% *}; m=${row#* }
        run repro "$m"
        got=$(head -1 "$T/out" | tr -d '\r')
        if [ "$RC" = 0 ] && [ "$got" = 0 ]; then ok "$id [$m] prints 0"
        else bad "$id [$m] prints [$got], exit $RC (expected 0)"; fi
    done
    run repro native
    got=$(head -1 "$T/out" | tr -d '\r')
    fl=$(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null || true)
    if [ -z "$fl" ]; then bad "N  /proc/cpuinfo has no flags line"
    else
        kn=0
        case " ${fl#*:} " in *" nonstop_tsc "*) kn=1 ;; esac
        if [ "$RC" = 0 ] && [ "$got" = "$kn" ]; then ok "N  native prints $got = /proc/cpuinfo nonstop_tsc"
        else bad "N  native prints [$got], exit $RC; /proc/cpuinfo nonstop_tsc = $kn"; fi
    fi
fi

# ---- U: the rule over raw words ----
if build rule "$T/rule.cyr"; then
    run rule native
    if [ "$RC" = 0 ]; then ok "U  _sk_invariant_tsc_rule: U1-U5 over raw words"
    else bad "U  _sk_invariant_tsc_rule: $RC row(s) disagree: $(tr '\n' ' ' < "$T/out")"; fi
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s)"; exit 1; fi
echo "PASS: $G"
exit 0
