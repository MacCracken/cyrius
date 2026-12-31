#!/bin/sh
# cx_indirect_call.sh — v6.5.13. `callptr` works on the cx backend.
#
# WHAT THIS PINS. Three separate defects had to be fixed together, and any one of them
# regressing puts cx fn-pointers back to silently broken:
#   1. `ELOAD_FN_ADDR` was a return-0 STUB, so `&fn` materialised as 0 — every fn pointer
#      was null before anything tried to call it.
#   2. `main_cx.cyr` never set `_fixup_base`, so the shared ELOAD_FN_ADDR path computed an
#      address near NULL and SIGSEGV'd the compiler. That is WHY (1) was a stub.
#   3. `ECALLIND` hard-errored ("not supported on the cx backend"). Now opcode 105 (0x69).
#
# THE ACCEPTANCE IS INDIRECT == DIRECT == THE ANSWER. It was the first equality alone until 6.7.22,
# because cx then had a multiply defect of its own (`x * 2` returned x; fixed in 6.6.4,
# cx_pow2_mul.sh) — and a call boundary wrong in BOTH forms, or programs that never compiled,
# read `ok` in every axis-1 row. CHANGELOG [6.7.22]
#
# ⚠ OPCODE 105 IS PERMANENT and was chosen with a scan covering BOTH notations:
#     grep -oE 'op == (0x[0-9A-Fa-f]+|[0-9]+)' programs/cxvm.cyr
# A decimal-only scan reports 98/99 free when they are pushc/popc — and an arm added for
# 98 shadows pushc, silently corrupting every program that saves a register. That mistake
# cost real time; do not repeat it.
# ⚠ NO `set -e`. These programs exit with their RESULT (42, 51, …) — a non-zero exit is
# the DATA, not a failure — and `set -e` would kill the script at the first case, before
# any bookkeeping. Same trap CLAUDE.md records for CI shell-loop gates.
#
# MUTATION PROOF (6.7.22, re-run by programs/dev/mutate.cyr), the defects above put back one at a time: `&fn` a
# return-0 stub (axis 2), `_fixup_base` unset in the cx driver (axis 3), a second arm for an opcode cxvm already has
# (axis 4), the indirect call's scratch on the argument registers r14 / r15 (axis 5); and every argument popped one
# register high, which both call forms share (axis 1).
# mutant: both_forms_wrong src/backend/cx/emit.cyr ECALLPOPS "CX_EMIT(S, 129, 3 + i, 0, 0);" => "CX_EMIT(S, 129, 4 + i, 0, 0);" -> "x + 1"
# mutant: fn_addr_stub src/backend/cx/emit.cyr ELOAD_FN_ADDR "    S64(fnaddr, GCP(S));" => "    if (S != 0) { return 0; }\n    S64(fnaddr, GCP(S));" -> "&fn is 0"
# mutant: fixup_base_unset src/main_cx.cyr - "_fixup_base = S + 0x150B000;" => "" -> "cx compile rc="
# mutant: pushc_shadowed programs/cxvm.cyr - "elif (op == 97) { cx_call_return(); }" => "elif (op == 97) { cx_call_return(); }\n        elif (op == 98) { _cx_pc = _cx_pc; }" -> "duplicate cxvm dispatch opcode(s): 98"
# mutant: scratch_on_args src/backend/cx/emit.cyr ECALLIND "_cx_fpaddr(S, _cx_ldisp(idx));" => "CX_EMIT(S, 2, 14, 253, 0); CX_MOVI(S, 15, _cx_ldisp(idx)); CX_EMIT(S, 17, 251, 14, 15);" -> "12 args"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: cx_indirect_call: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$D"' EXIT

CC=${CYCC:-"$ROOT/build/cycc"}
"$CC" < src/main_cx.cyr > "$D/cc" 2>/dev/null && [ -s "$D/cc" ] || { echo "FAIL: cx_indirect_call: $CC built no cx compiler from src/main_cx.cyr"; exit 1; }
"$CC" < programs/cxvm.cyr > "$D/vm" 2>/dev/null && [ -s "$D/vm" ] || { echo "FAIL: cx_indirect_call: $CC built no cxvm from programs/cxvm.cyr"; exit 1; }
chmod +x "$D/cc" "$D/vm"

pass=0; fail=0
eqcase() {  # $1 body  $2 params  $3 direct-args  $4 indirect-args  $5 the answer
    printf 'fn t(%s): i64 { return %s; }\nfn main(): i64 { return t(%s); }\nvar r = main();\nsyscall(60, r);\n' "$2" "$1" "$3" > "$D/d.cyr"
    printf 'fn t(%s): i64 { return %s; }\nfn main(): i64 { var f = &t; return callptr(f, %s); }\nvar r = main();\nsyscall(60, r);\n' "$2" "$1" "$4" > "$D/i.cyr"
    cat "$D/d.cyr" | "$D/cc" > "$D/d.cyx" 2>/dev/null || true
    DR=0; timeout 30 "$D/vm" < "$D/d.cyx" >/dev/null 2>&1 || DR=$?
    cat "$D/i.cyr" | "$D/cc" > "$D/i.cyx" 2>/dev/null || true
    IR=0; timeout 30 "$D/vm" < "$D/i.cyx" >/dev/null 2>&1 || IR=$?
    if [ "$DR" = "$5" ] && [ "$IR" = "$5" ]; then printf '  ok: %-16s direct=%s indirect=%s\n' "$1" "$DR" "$IR"; pass=$((pass+1))
    else printf '  FAIL: %-16s direct=%s indirect=%s (want %s)\n' "$1" "$DR" "$IR" "$5"; fail=$((fail+1)); fi
}

echo "axis 1 — callptr result matches the same fn called directly, and both are the answer:"
eqcase "x + 1"       "x"       "41"       "41"       42
eqcase "x - 1"       "x"       "43"       "43"       42
eqcase "99"          "x"       "0"        "0"        99
eqcase "a + b"       "a, b"    "20, 22"   "20, 22"   42
eqcase "a + b + c"   "a, b, c" "10,20,12" "10,20,12" 42

echo "axis 2 — &fn MATERIALISES (the return-0 stub returned 0 for every fn):"
printf 'fn t(x): i64 { return x; }\nfn main(): i64 { var f = &t; return f; }\nvar r = main();\nsyscall(60, r);\n' > "$D/p.cyr"
cat "$D/p.cyr" | "$D/cc" > "$D/p.cyx" 2>/dev/null || true
PV=0; timeout 30 "$D/vm" < "$D/p.cyx" >/dev/null 2>&1 || PV=$?
# 6.7.22: cxvm refuses an empty .cyx with exit 1, so a compile that emitted nothing read as an offset.
if [ ! -s "$D/p.cyx" ]; then printf '  FAIL: the &fn probe did not compile (empty .cyx)\n'; fail=$((fail+1))
elif [ "$PV" -gt 0 ]; then printf '  ok: &fn is a non-zero code offset (%s)\n' "$PV"; pass=$((pass+1))
else printf '  FAIL: &fn is 0 — ELOAD_FN_ADDR is stubbed again\n'; fail=$((fail+1)); fi

echo "axis 3 — the compiler does not SIGSEGV recording a fn-pointer fixup (_fixup_base wired):"
RC=0; cat "$D/p.cyr" | "$D/cc" > /dev/null 2>&1 || RC=$?
if [ "$RC" -eq 0 ]; then printf '  ok: cx compile clean (rc=0)\n'; pass=$((pass+1))
else printf '  FAIL: cx compile rc=%s (139 = _fixup_base unset)\n' "$RC"; fail=$((fail+1)); fi

echo "axis 4 — NO DUPLICATE opcode arm in cxvm's dispatch (radix-blind):"
# ⛔ THIS AXIS IS THE ONE THAT WOULD HAVE SAVED THE MOST TIME. cxvm's chain mixes radix:
# 54 arms decimal (…96, 97, <gap>, 100, 101…) and only 0x62/0x63/0x69 in hex — so a
# decimal-only reader sees 98/99 as a free gap when they are pushc/popc. Adding an
# `op == 98` arm ABOVE the `op == 0x62` arm shadows pushc, which every guest fn prologue
# emits as its frame-pointer save, and the VM silently does nothing for EVERY program.
# Proven equivalent: `op == 98` and `op == 0x62` with the same body compile byte-identically.
# The trap was already written up in backend/cx/emit.cyr — but nothing enforced it.
dups=$(grep -oE 'op == (0x[0-9A-Fa-f]+|[0-9]+)' programs/cxvm.cyr \
       | awk '{v=$3; print (v ~ /^0x/) ? strtonum(v) : v+0}' | sort -n | uniq -d)
if [ -z "$dups" ]; then
    printf '  ok: every dispatch arm is a distinct opcode (both radixes normalised)\n'; pass=$((pass+1))
else
    printf '  FAIL: duplicate cxvm dispatch opcode(s): %s\n' "$(echo $dups)"; fail=$((fail+1))
fi

echo "axis 5 — 12+ arguments (6.6.17): r14 / r15 are ARGUMENT registers from 12 arguments:"
# The call boundary used them as scratch (ECALLIND, the callee's frame movi, each parameter
# store), so argument 11 read a frame address — direct and indirect alike (12581018 for a 12-arg
# weighted sum where 650 is right). Asserted against the EXPECTED value: both forms were wrong.
argcase() {  # $1 n  — t(a0..a(n-1)) returns a(n-2) + 2*a(n-1); args 1..n, so want 3n - 1
    n=$1; ps=""; as=""; i=0
    while [ "$i" -lt "$n" ]; do
        [ "$i" -gt 0 ] && { ps="$ps, "; as="$as, "; }
        ps="${ps}a$i"; as="$as$((i + 1))"; i=$((i + 1))
    done
    want=$((3 * n - 1))
    printf 'fn t(%s): i64 { return a%s + a%s * 2; }\nfn main(): i64 { return t(%s); }\nvar r = main();\nsyscall(60, r);\n' "$ps" "$((n - 2))" "$((n - 1))" "$as" > "$D/n.cyr"
    printf 'fn t(%s): i64 { return a%s + a%s * 2; }\nfn main(): i64 { var f = &t; return callptr(f, %s); }\nvar r = main();\nsyscall(60, r);\n' "$ps" "$((n - 2))" "$((n - 1))" "$as" > "$D/m.cyr"
    cat "$D/n.cyr" | "$D/cc" > "$D/n.cyx" 2>/dev/null || true
    NR=0; timeout 30 "$D/vm" < "$D/n.cyx" >/dev/null 2>&1 || NR=$?
    cat "$D/m.cyr" | "$D/cc" > "$D/m.cyx" 2>/dev/null || true
    MR=0; timeout 30 "$D/vm" < "$D/m.cyx" >/dev/null 2>&1 || MR=$?
    if [ "$NR" = "$want" ] && [ "$MR" = "$want" ]; then printf '  ok: %s args  direct=%s indirect=%s\n' "$n" "$NR" "$MR"; pass=$((pass+1))
    else printf '  FAIL: %s args  direct=%s indirect=%s (want %s)\n' "$n" "$NR" "$MR" "$want"; fail=$((fail+1)); fi
}
argcase 11
argcase 12
argcase 13
argcase 20
argcase 60

echo ""
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "$pass" -ge 13 ] || { echo "FAIL: cx_indirect_call: only $pass rows passed (floor 13)"; exit 1; }
echo "PASS: cx callptr — indirect calls match direct, &fn materialises, no compiler fault"
