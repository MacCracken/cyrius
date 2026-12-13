#!/bin/sh
# object_globals_m128_aligned.sh — 6.7.20 (met while moving an object's zero globals to .bss). An `object;`
# unit's >8-byte globals are 16-aligned in .data and .bss, as in an image.
#
# THE DEFECT. An x86 image pads every global over 8 bytes to a 16-aligned address (v5.5.21: SSE m128 memory
# operands — PXOR / MOVDQA / AESENC m128 — #GP on an 8-aligned array; sigil's AES round keys). An `object;`
# unit was laid out with natural alignment only, in a .data of sh_addralign 8, so `var a = 1; var k[32] =
# {1};` put k at 8 mod 16 wherever the linker placed the section — an m128 operand on it faults.
# THE FIX: the object layout pads as the image does, section-relative (runtime.cyr _gv_layout, m128 1), and
# .data / .bss are sh_addralign 16; cyrld starts each module's .data 16-aligned (cyrld_module_data_aligned.sh).
# ROWS: an object with an i64 then a 32-byte array with a value (.data), and an i64 then a zero 64-byte array
# (.bss), returns `(&k & 15) * 100 + (&z & 15) + 1`: linked by the system cc with a C main (exit 1), and by
# cyrld with a second cyrius object (exit 1). Exit 77 when cc is absent — the cc row named.
# MUTATION (6.7.20): the x86 object layout's m128 back to 0 -> both rows RED, exit 41 (809 mod 256: k and z
# at 8 mod 16).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: object_globals_m128_aligned: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: object_globals_m128_aligned: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: object_globals_m128_aligned: no compiler at $CC"; exit 1; }
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/e" && [ -s "$T/cyrld" ] \
  || { echo "FAIL: object_globals_m128_aligned: cannot build programs/cyrld.cyr: $(head -3 "$T/e")"; exit 1; }
chmod +x "$T/cyrld"
cat > "$T/o.cyr" <<'EOF'
object;
var oa = 1;
var okey[32] = {1};
var oz = 0;
var ozbuf[64];
fn chk(): i64 { return (&okey & 15) * 100 + (&ozbuf & 15) + oa; }
EOF
printf 'object;\nvar r = chk();\nsyscall(60, r);\n' > "$T/m.cyr"
"$CC" < "$T/o.cyr" > "$T/o.o" 2> "$T/e" && "$CC" < "$T/m.cyr" > "$T/m.o" 2>> "$T/e" \
  || { echo "FAIL: object_globals_m128_aligned: the objects did not build: $(head -3 "$T/e")"; exit 1; }
fail=0
pass=0
skip=""
x=0; "$T/cyrld" -o "$T/e1" "$T/m.o" "$T/o.o" > "$T/ld" 2>&1 || x=$?
if [ "$x" != 0 ]; then echo "  FAIL: cyrld: the link exits $x: $(head -c 200 "$T/ld")"; fail=$((fail + 1))
else
  chmod +x "$T/e1"; x=0; timeout 60 "$T/e1" > /dev/null 2>&1 || x=$?
  if [ "$x" = 1 ]; then pass=$((pass + 1)); else echo "  FAIL: cyrld: exits $x, want 1 (100 x the array's address mod 16 + the zero array's + 1)"; fail=$((fail + 1)); fi
fi
if command -v cc > /dev/null 2>&1; then
  printf 'extern long chk(void);\nextern void _cyrius_init(void);\nint main(void) { _cyrius_init(); return (int)chk(); }\n' > "$T/c.c"
  x=0; cc -no-pie -o "$T/e2" "$T/c.c" "$T/o.o" > "$T/cc" 2>&1 || x=$?
  if [ "$x" != 0 ]; then echo "  FAIL: cc: the link failed: $(head -c 200 "$T/cc")"; fail=$((fail + 1))
  else
    x=0; timeout 60 "$T/e2" > /dev/null 2>&1 || x=$?
    if [ "$x" = 1 ]; then pass=$((pass + 1)); else echo "  FAIL: cc: exits $x, want 1"; fail=$((fail + 1)); fi
  fi
else skip=" cc(1 row)"; fi
if [ "$fail" -ne 0 ]; then echo "FAIL object_globals_m128_aligned: $fail rows"; exit 1; fi
if [ -n "$skip" ]; then echo "SKIP object_globals_m128_aligned: $pass rows green; not run (tool absent):$skip"; exit 77; fi
echo "PASS object_globals_m128_aligned: 2 rows — an object's >8-byte globals are 16-aligned in .data and .bss, linked by cyrld and by cc"
exit 0
