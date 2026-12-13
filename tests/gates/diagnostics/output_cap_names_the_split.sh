#!/bin/sh
# output_cap_names_the_split.sh — 6.7.20 (refactor FIXUP-split). Every image writer refuses an output over the
# output buffer's cap (`_output_cap`, 1 GiB) through ONE fn, `_check_output_cap` (src/backend/common/runtime.cyr),
# and the refusal names the code / data / strings split and the three largest vars.
#
# WHY. EMITELF_USER carried its own ~60-line copy of the check — the only one that named the split. EMITELF_SHARED
# and EMITELF_OBJ refused with one line that named nothing ("error: .so output too large", "error: .o output too
# large"), and the PE, Mach-O, aarch64 and kernel writers, which called the shared one, never named the split. The
# split is printed from the caller's own data size: PE checks inside FIXUP (`_pe_layout`), before FIXUP stores the
# data size, so a check that read the stored cell said "data: 0" for a 1.1 GB global (measured while writing this).
#
# ROWS (the fixture: `var big[140000000] = {1};` — 1,120,000,000 bytes with a value, so in the file — plus two
# small globals; 6.7.20: a zero global is memory only, so a 1.12 GB zero `big` now builds a 4 KB image,
# zero_globals_memory_only.sh row L): x86 ELF, `shared;`,
# `object;`, `kernel;`, PE (CYRIUS_TARGET_WIN=1), x86 Mach-O (CYRIUS_MACHO=1), aarch64 ELF, aarch64 `kernel;`, arm64
# Mach-O (CYRIUS_MACHO_ARM=1): each exits 1, writes no output, and prints the cap line, `code: N data: D strings: 0`
# with D the fixture's data size (at least the 1,120,000,000 bytes of `big`), the largest vars naming `big`, and
# the tip. ANTI-VACUOUS: the same fixture with `big` at 1,000 slots builds on every row.
# MUTATION (6.7.20, built and run): EMITELF_SHARED back to its one-line refusal -> the `shared;` row RED; PE's
# `_check_output_cap` reading the stored data size (L64(S + 0x18FCD0)) instead of `_gv_isz` -> the PE row RED
# ("data: 0").
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL output_cap_names_the_split: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL output_cap_names_the_split: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0

"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL output_cap_names_the_split: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2> "$T/eb" || { echo "FAIL output_cap_names_the_split: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# fixture <mode-line> <slots> — the program, with `mode-line` (or nothing) in front
fixture() {
  { [ "$1" = - ] || echo "$1"
    echo "var big[$2] = {1};"
    echo "var small[64];"
    echo "var mid[4096];"
    echo "fn f(): i64 { store8(&big, 1); return 0; }"
    echo "var r = f();"; } > "$T/in.cyr"
}
# comp <env-assignment|-> <compiler> — stdout in $T/o, stderr in $T/e, the status in $T/rc. The refusal's exit 1 is
# taken with `|| r=$?`: a bare status ended the gate with no output under `bash -eo pipefail` (GitHub's run: shell).
comp() {
  r=0
  if [ "$1" = - ]; then env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM -u CYRIUS_DCE "$T/$2" < "$T/in.cyr" > "$T/o" 2> "$T/e" || r=$?
  else env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM -u CYRIUS_DCE "$1" "$T/$2" < "$T/in.cyr" > "$T/o" 2> "$T/e" || r=$?; fi
  echo "$r" > "$T/rc"
}

for cfg in "x86-ELF - x86 -" "x86-shared - x86 shared;" "x86-object - x86 object;" "x86-kernel - x86 kernel;" \
           "PE CYRIUS_TARGET_WIN=1 x86 -" "x86-Mach-O CYRIUS_MACHO=1 x86 -" "aarch64-ELF - aarch64 -" \
           "aarch64-kernel - aarch64 kernel;" "arm64-Mach-O CYRIUS_MACHO_ARM=1 aarch64 -"; do
  set -- $cfg
  fixture "$4" 140000000
  comp "$2" "$3"
  rc=$(cat "$T/rc")
  D=$(sed -n 's/^  code: [0-9][0-9]* data: \([0-9][0-9]*\) strings: 0$/\1/p' "$T/e" | head -1 || true)
  if [ "$rc" != 1 ]; then _bad "$1: rc $rc, want 1 (the image is over the 1 GiB cap): $(head -c 200 "$T/e")"
  elif [ -s "$T/o" ]; then _bad "$1: wrote $(wc -c < "$T/o") bytes of output for a refused image"
  elif ! grep -q '^error: output too large ([0-9]*/1073741824 bytes)$' "$T/e"; then _bad "$1: no 'error: output too large (N/1073741824 bytes)' line: $(grep -m1 'error' "$T/e" || echo none)"
  elif [ -z "$D" ]; then _bad "$1: no '  code: N data: D strings: 0' line after the cap line"
  elif [ "$D" -lt 1120000000 ]; then _bad "$1: the split says data: $D, under the 1,120,000,000 bytes of 'big' alone"
  elif ! grep -q '^    1120000000 bytes: big$' "$T/e"; then _bad "$1: the largest vars do not name 'big' first"
  elif ! grep -q '^  tip: heap-allocate large var buf\[N\] arrays' "$T/e"; then _bad "$1: no tip line"
  else pass=$((pass + 1)); fi
  fixture "$4" 1000
  comp "$2" "$3"
  rc=$(cat "$T/rc")
  if [ "$rc" != 0 ] || [ ! -s "$T/o" ]; then _bad "$1 twin: the in-cap fixture did not build (rc $rc): $(head -c 200 "$T/e")"
  else pass=$((pass + 1)); fi
done

if [ "$fail" -ne 0 ]; then echo "FAIL output_cap_names_the_split: $fail of $((fail + pass)) rows"; exit 1; fi
[ "$pass" -eq 18 ] || { echo "FAIL output_cap_names_the_split: $pass rows ran, want 18"; exit 1; }
echo "PASS output_cap_names_the_split: $pass rows — nine writers refuse an over-cap image through one check that names the code/data/strings split and the largest vars; the in-cap twins build"
