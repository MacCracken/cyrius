#!/bin/sh
# large_static_data_every_backend.sh — 6.6.9 bite 2. The "large static data" advisory prints on
# EVERY backend that writes an executable, not just x86_64 ELF.
#
# ⛔ WHY. The warning lived inline in x86 EMITELF_USER, so `var buf[20000]` (160 KB of statics)
# warned on x86_64 Linux and said nothing on PE, x86 Mach-O, aarch64 ELF, arm64 Mach-O and cx —
# the same program, the same 160 KB, five silent targets. It is now one shared emitter
# (`_warn_large_static`, src/frontend/parse/fn/def.cyr) called from each backend's emit path.
#
# Rows:
#   big     160 KB of globals            → the warning on every output shape (each target a driver
#                                          writes: tests/gates/drivers.inc)
#   local   an over-budget fn-local array (static storage) → the warning on every shape
#   small   800 B of globals             → silent everywhere (anti-vacuous: a gate that grepped
#                                          for any "warning" would pass on an always-on emitter)
#   cxheap  a cx program that allocates  → silent: alloc()'s heap is no static data — the guest
#                                          break cxvm serves since 6.7.14 (until then a 128 KB
#                                          `_cx_heap_buf` main_cx.cyr left out by name)
#
# Compilers are built FROM SOURCE, so a revert turns this RED rather than being masked by a
# stale build/ binary. Mach-O output is produced on Linux (it is not run here).
#
# The mutants (6.7.22): each backend's call taken out alone (x86 ELF, the two formats of the shared x86 emitter,
# aarch64, cx), an advisory that always prints, a static cx heap, and a byte count of aarch64's own.
# mutant: x86_elf_silent src/backend/x86/fixup.cyr EMITELF_USER "_warn_large_static(L64(S + 0x18FCD0), L64(S + 0x18FCD8), L64(S + 0x18FCE0));" => "" -> "x86 big: no 'large static data' warning"
# mutant: x86_macho_silent src/backend/x86/fixup.cyr - "if (fmt == 1 || fmt == 3) { _warn_large_static" => "if (fmt == 3) { _warn_large_static" -> "x86m big: no 'large static data' warning"
# mutant: pe_silent src/backend/x86/fixup.cyr - "if (fmt == 1 || fmt == 3) { _warn_large_static" => "if (fmt == 1) { _warn_large_static" -> "win local: no 'large static data' warning"
# mutant: aarch64_silent src/backend/aarch64/fixup.cyr - "if (L64(S + 0x18FCA0) != 1) { _warn_large_static(L64(S + 0x18FCD0), L64(S + 0x18FCD8), L64(S + 0x18FCE0)); }" => "" -> "a64m big: no 'large static data' warning"
# mutant: cx_silent src/main_cx.cyr - "# out. CHANGELOG [6.6.9] [6.7.14]\n_warn_large_static(totvar, 0, 0);" => "" -> "cx big: no 'large static data' warning"
# mutant: always_printed src/frontend/parse/fn/def.cyr _warn_large_static "if (totvar <= 131072) { return 0; }" => "" -> "x86 small: 'large static data' printed"
# mutant: cx_static_heap lib/alloc.cyr - "var _default_allocator_storage: i64[5];" => "var _default_allocator_storage: i64[5];\nvar _mu_heap[20000];" -> "cx cxheap: 'large static data' printed"
# mutant: aarch64_other_count src/backend/aarch64/fixup.cyr - "_warn_large_static(L64(S + 0x18FCD0), " => "_warn_large_static(L64(S + 0x18FCD0) + 8, " -> "bytes, aarch64 '"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: large_static_data_every_backend: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL large_static_data_every_backend: no compiler at $CC"; exit 1; }
cd "$R" || exit 1
ROOT=$R
. "$ROOT/tests/gates/drivers.inc"
"$CC" < src/main.cyr > "$T/x86" 2>"$T/eb" || { echo "FAIL large_static_data_every_backend: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
CC="$T/x86"   # it builds the rest
# a compiler for each output shape, as the label of the driver that writes it: a Mach-O by the cross that emits it
mkdir "$T/cc"
SHAPES=""
for d in $(drv_distinct target); do
  l=$(drv "$d" label)
  drv_emit "$d" "$T/cc" || { echo "FAIL large_static_data_every_backend: $DRV_WHY"; exit 1; }
  [ "$l" = x86 ] || ln -s "$T/cc/$d.emit" "$T/$l"
  SHAPES="$SHAPES $l"
done

printf 'var big[20000];\nvar r = 1;\n' > "$T/big.cyr"
printf 'fn keep(): i64 { var b[200000]; return load8(&b); }\nvar r = keep();\n' > "$T/local.cyr"
printf 'var small[100];\nvar r = 1;\n' > "$T/small.cyr"
cat > "$T/cxheap.cyr" <<'EOF'
include "lib/alloc.cyr"
alloc_init();
var p = alloc(64);
var r = 1;
EOF

fail=0
pass=0
# row <shape> <fixture> <want 1|0>
row() {
  lbl=$1; fx=$2; want=$3
  rc=0; "$T/$lbl" < "$T/$fx.cyr" > "$T/o" 2>"$T/e" || rc=$?
  if [ "$rc" -ne 0 ] && drv_notyet "$lbl" "$T/e"; then drv_notyet_row "$lbl $fx"; return; fi
  if [ "$rc" -ne 0 ] || [ ! -s "$T/o" ]; then echo "  FAIL: $lbl $fx: build rc $rc"; fail=$((fail + 1)); return; fi
  got=0; grep -q '^warning: large static data (' "$T/e" && got=1
  if [ "$got" -ne "$want" ]; then
    if [ "$want" -eq 1 ]; then echo "  FAIL: $lbl $fx: no 'large static data' warning (x86_64 ELF prints it)"
    else echo "  FAIL: $lbl $fx: 'large static data' printed for a program that has none"; fi
    fail=$((fail + 1)); return
  fi
  pass=$((pass + 1))
}
for l in $SHAPES; do
  row "$l" big 1
  row "$l" local 1
  row "$l" small 0
done
row cx cxheap 0
# the byte count is the same figure on every backend that lays statics out flat
n86=$("$T/x86" < "$T/big.cyr" 2>&1 >/dev/null | sed -n 's/^warning: large static data (\([0-9]*\) bytes).*/\1/p')
na64=$("$T/a64" < "$T/big.cyr" 2>&1 >/dev/null | sed -n 's/^warning: large static data (\([0-9]*\) bytes).*/\1/p')
if [ -n "$n86" ] && [ "$n86" = "$na64" ]; then pass=$((pass + 1)); else echo "  FAIL: x86 reports '$n86' bytes, aarch64 '$na64' for the same globals"; fail=$((fail + 1)); fi

if [ "$fail" -ne 0 ]; then echo "FAIL large_static_data_every_backend: $fail row(s) red, $pass green"; exit 1; fi
echo "PASS large_static_data_every_backend: $pass rows — advisory on$SHAPES, silent on small statics and on cx's own heap$DRV_NOTYET_SAID"
exit 0
