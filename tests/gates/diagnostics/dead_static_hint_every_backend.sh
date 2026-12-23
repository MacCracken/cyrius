#!/bin/sh
# dead_static_hint_every_backend.sh — 6.6.10. The two fixup diagnostics that read the liveness
# pass say what they mean, on every backend that has one.
#
# (1) THE DEAD-STATIC HINT. Under "warning: large static data", a hint names the static bytes
#     declared inside UNREACHABLE fns ("DCE NOPs code but keeps .bss"). Two defects:
#       - only the x86 FIXUP computed it; the aarch64 FIXUP had live[] and never did, and its
#         EMITELF passed 0, 0 — so the hint never fired on aarch64 ELF or arm64 Mach-O;
#       - the x86 loop counted EVERY dead fn: one static holder plus two empty dead fns printed
#         "inside 3 unreachable fn(s)".
#     Fix: _dead_static_stash (src/backend/common/runtime.cyr), shared by both FIXUPs, counts
#     only dead fns with GFVB > 0. Rows: x86 ELF, PE, x86 Mach-O, aarch64 ELF, arm64 Mach-O each
#     print "200000 bytes inside 1 unreachable fn(s)" for the fixture below; the anti-vacuous
#     twin (the same static in a REACHABLE fn) prints the warning and NO hint. cx has no liveness
#     pass, so it has no hint (stated, not gated).
# (2) THE REACHABLE-UNDEFINED WORDING. The second warning line before the reachable-undefined
#     refusal said "(call site may be unreachable)" — printed ONLY for sites the v5.11.59 filter
#     had judged REACHABLE, one line above "refusing to emit binary with 1 reachable undefined
#     function(s)". It reads "(reachable call site)" now, on x86, PE and aarch64; and the old
#     inverted text appears nowhere.
# CHANGELOG [6.6.10]
#
# 6.7.21 — THE HINT NAMES WHAT CYRIUS_DCE=1 DROPS. The flag drops every global no surviving code names
# (runtime.cyr _dce_data_drops; issues/archived/2026-12-07-dce-keeps-globals-only-dead-fns-use.md), so "DCE NOPs
# code but keeps .bss" became false. Unset, the hint is "N bytes in M global(s) no reachable code uses —
# CYRIUS_DCE=1 drops them" (_dce_data_stash), counted over the globals, not the dead fns' statics: a
# top-level buffer only a dead fn uses is named too (the `top` fixture — 6.6.10's attribution missed it).
# With the flag set the dropped globals are out of the advisory's figure: the dead and top fixtures print
# no warning at all, the live twin still does.
#
# MUTATION (6.6.10, built and run): drop the aarch64 _dead_static_stash call → the aarch64 ELF
# and arm64 Mach-O hint rows go red; restore "count every dead fn" → the three x86-family rows
# say "inside 3" → red; restore the old suffix → the three wording rows go red.
# MUTATION (6.7.21): _dce_data_drops answering 0 (nothing drops) → every hint row and every
# CYRIUS_DCE=1 dead / top row red on all five (no hint; the warning prints with the flag set).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL dead_static_hint_every_backend: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL dead_static_hint_every_backend: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0

"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL dead_static_hint_every_backend: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2> "$T/eb" || { echo "FAIL dead_static_hint_every_backend: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
"$T/x86" < src/main_riscv64.cyr > "$T/riscv64" 2> "$T/eb" || { echo "FAIL dead_static_hint_every_backend: could not build src/main_riscv64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/riscv64"   # 6.8.1: riscv64 ELF has every row aarch64 ELF has
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# one 200000-byte static in a dead fn, plus TWO dead fns that hold nothing
cat > "$T/dead.cyr" <<'EOF'
fn dead_holder(): i64 { var b[200000]; return load8(&b); }
fn dead_empty1(): i64 { return 1; }
fn dead_empty2(): i64 { return 2; }
fn main(): i64 { return 0; }
var r = main();
EOF
# the same static, reachable
cat > "$T/live.cyr" <<'EOF'
fn holder(): i64 { var b[200000]; return load8(&b); }
fn main(): i64 { return holder(); }
var r = main();
EOF
# a TOP-LEVEL buffer only a dead fn uses (6.7.21: the 6.6.10 hint counted fn-local statics only)
cat > "$T/top.cyr" <<'EOF'
var buf: u8[200000];
fn dead_reader(): i64 { return load8(&buf); }
fn main(): i64 { return 0; }
var r = main();
EOF
cat > "$T/undef.cyr" <<'EOF'
fn main(): i64 { return nope(1); }
var r = main();
EOF

# comp <env-assignment|-> <compiler> <fixture> [a second env-assignment] — stderr in $T/e. The rows read stderr, not the status:
# the undef fixture is REFUSED by design, and its exit 1 ended the gate with no output under
# `bash -eo pipefail` (GitHub's run: shell) — so the status is taken with `|| true`. CHANGELOG [6.7.19]
comp() {
  _ce=$1; [ "$_ce" = - ] && _ce=CYRIUS_X=0
  env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM -u CYRIUS_DCE "$_ce" ${4:-CYRIUS_X=0} "$T/$2" < "$T/$3.cyr" > "$T/o" 2> "$T/e" || true
}

HINT='  hint: 200000 bytes in 1 global(s) no reachable code uses — CYRIUS_DCE=1 drops them'
for cfg in "x86-ELF - x86" "PE CYRIUS_TARGET_WIN=1 x86" "x86-Mach-O CYRIUS_MACHO=1 x86" "aarch64-ELF - aarch64" "arm64-Mach-O CYRIUS_MACHO_ARM=1 aarch64" "riscv64-ELF - riscv64"; do
  set -- $cfg
  for fx in dead top; do
    comp "$2" "$3" $fx
    if ! grep -q '^warning: large static data' "$T/e"; then _bad "$1 $fx: no large-static warning at all (anti-vacuous: the fixture must trigger it)"
    elif ! grep -qx "$HINT" "$T/e"; then _bad "$1 $fx: expected '$HINT', got: $(grep -m1 'hint:' "$T/e" || echo 'no hint')"
    else pass=$((pass + 1)); fi
    # 6.7.21: with the flag set the global is dropped, out of the advisory's figure — no warning
    comp "$2" "$3" $fx CYRIUS_DCE=1
    if [ ! -s "$T/o" ]; then _bad "$1 $fx CYRIUS_DCE=1: no output (anti-vacuous)"
    elif grep -q '^warning: large static data' "$T/e"; then _bad "$1 $fx CYRIUS_DCE=1: the dropped global still counts: $(grep -m1 '^warning: large' "$T/e")"
    else pass=$((pass + 1)); fi
  done
  comp "$2" "$3" live
  if ! grep -q '^warning: large static data' "$T/e"; then _bad "$1 live twin: no large-static warning"
  elif grep -q 'hint:' "$T/e"; then _bad "$1 live twin: a hint about unreachable fns for a static in a REACHABLE fn"
  else pass=$((pass + 1)); fi
  comp "$2" "$3" live CYRIUS_DCE=1
  if ! grep -q '^warning: large static data' "$T/e"; then _bad "$1 live twin CYRIUS_DCE=1: no large-static warning — a live static was dropped"
  else pass=$((pass + 1)); fi
done

for cfg in "x86 - x86" "PE CYRIUS_TARGET_WIN=1 x86" "aarch64 - aarch64" "riscv64 - riscv64"; do
  set -- $cfg
  comp "$2" "$3" undef
  if ! grep -q 'refusing to emit binary with 1 reachable undefined' "$T/e"; then _bad "$1 undef: the reachable-undefined refusal did not fire (anti-vacuous)"
  elif ! grep -qx "warning: undefined function 'nope' (reachable call site)" "$T/e"; then _bad "$1 undef: no \"(reachable call site)\" line"
  elif grep -q 'may be unreachable' "$T/e"; then _bad "$1 undef: the inverted \"may be unreachable\" wording is back"
  else pass=$((pass + 1)); fi
done

if [ "$fail" -ne 0 ]; then echo "FAIL dead_static_hint_every_backend: $fail row(s) red, $pass green"; exit 1; fi
echo "PASS dead_static_hint_every_backend: $pass rows — the hint names the globals CYRIUS_DCE=1 drops (a dead fn's static, a top-level buffer only a dead fn uses) on x86 ELF/PE/x86 Mach-O/aarch64 ELF/arm64 Mach-O/riscv64 ELF, and with the flag set they leave the advisory (a reachable twin's stays, with no hint); the reachable-undefined line reads '(reachable call site)'"
exit 0
