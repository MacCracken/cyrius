#!/bin/sh
# cyrld_module_data_aligned.sh — 6.7.20 (met while teaching cyrld the object .bss). cyrld starts each
# module's .data 16-aligned, so a later module's globals keep their natural alignment.
#
# THE DEFECT. cyrld (programs/cyrld.cyr) concatenated the modules' .data sections at the running sum of their
# sizes, ignoring sh_addralign (8). A module whose .data ends off an 8-byte boundary — `var f: u8 = 1;` is
# 1 byte — put every global of the NEXT module at an odd address: its i64 at `& 7 == 1`, against "every
# global starts at its natural alignment" (6.6.13, the guide's *Where globals land*). x86 tolerates the
# plain access; an m128 operand (16 B) or an atomic on aarch64 does not.
# ROWS: A — two objects, the first with a 1-byte .data, the second with an i64 and an array: linked by cyrld
# in that order, the second module's globals are 8-aligned (exit 1: the first module's value, no
# misalignment digits); B — the other order (anti-vacuous: aligned before the fix too).
# MUTATION (6.7.20): the `align16` of each module's .data base removed (assign_data_layout) -> A RED, exit 111
# (the i64 and the array each at 1 mod 8).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: cyrld_module_data_aligned: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cyrld_module_data_aligned: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: cyrld_module_data_aligned: no compiler at $CC"; exit 1; }
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/e" && [ -s "$T/cyrld" ] \
  || { echo "FAIL: cyrld_module_data_aligned: cannot build programs/cyrld.cyr: $(head -3 "$T/e")"; exit 1; }
chmod +x "$T/cyrld"
cat > "$T/m1.cyr" <<'EOF'
object;
var m1_flag: u8 = 1;
fn m1_get(): i64 { return m1_flag; }
EOF
cat > "$T/m2.cyr" <<'EOF'
object;
var m2_word = 0x1122334455667788;
var m2_tab[24] = {1, 2, 3};
var r = (&m2_word & 7) * 100 + (&m2_tab & 7) * 10 + m1_get();
syscall(60, r);
EOF
"$CC" < "$T/m1.cyr" > "$T/m1.o" 2> "$T/e" && "$CC" < "$T/m2.cyr" > "$T/m2.o" 2>> "$T/e" \
  || { echo "FAIL: cyrld_module_data_aligned: the objects did not build: $(head -3 "$T/e")"; exit 1; }
fail=0
pass=0
# row <label> <first .o> <second .o>
row() {
  x=0; "$T/cyrld" -o "$T/e.$1" "$T/$2" "$T/$3" > "$T/ld.$1" 2>&1 || x=$?
  if [ "$x" != 0 ]; then echo "  FAIL: $1: cyrld exits $x: $(head -c 200 "$T/ld.$1")"; fail=$((fail + 1)); return; fi
  chmod +x "$T/e.$1"; x=0; timeout 60 "$T/e.$1" > /dev/null 2>&1 || x=$?
  if [ "$x" = 1 ]; then pass=$((pass + 1))
  else echo "  FAIL: $1: the linked program exits $x, want 1 (100 x the i64's address mod 8 + 10 x the array's + 1)"; fail=$((fail + 1)); fi
}
row A m1.o m2.o
row B m2.o m1.o
if [ "$fail" -ne 0 ]; then echo "FAIL cyrld_module_data_aligned: $fail of 2 rows"; exit 1; fi
echo "PASS cyrld_module_data_aligned: 2 rows — after a module with a 1-byte .data, the next module's i64 and array are 8-aligned in either link order"
exit 0
