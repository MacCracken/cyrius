#!/bin/sh
# cx_zero_globals_memory_only.sh — 6.7.20 (6.7.20's a7, agent default 2026-12-13; the cx writer of
# issues/archived/2026-12-07-zero-initialised-globals-are-written-into-the-file.md). A .cyx does not carry its zero-initialised
# globals: its header carries the zero tail's size, and cxvm reserves and zero-fills the tail past the file part.
#
# THE DEFECT. main_cx.cyr laid a .cyx out as [code][every global, in declaration order][strings] and wrote all of it:
# the zero globals were zero bytes in the file. The issue's cx repro (`var zb: u8[65536];`, a store and a load) was a
# 65,680 B .cyx (96 B without zb), and tests/tcyr/crossos/globals_zero_memory_only.tcyr's 1,242,644 B. The native
# writers took the zero globals out of the file in 6.7.20 (zero_globals_memory_only.sh); cx was the remaining writer.
#
# THE FIX. main_cx.cyr lays the globals out with the native writers' fns (util.cyr _gv_lay_init / _gv_lay_zero, the
# same globals zero): [code][the globals with a value][strings][a 16-byte gap][the zero globals]. The file ends after
# the strings; the header is format version 2 — "CYX", 2, the entry offset (u32), the zero tail's size (u64) — and
# programs/cxvm.cyr reads version 1 (8-byte header, the image the whole file) and version 2 (the image the file part
# plus the tail, which reads zero; the guest break starts past it). Any other version is refused by name; an older
# cxvm refuses a version-2 .cyx by its own version check (measured: the 6.7.19 cxvm prints `error: unsupported .cyx
# format version`, exit 1). The image is bounded by cxvm's 8 MiB guest memory: cycc_cx refuses one past it
# (util.cyr _check_mem_cap, kind 2: `error: globals too large (N/8388608 bytes of memory)`), and cxvm refuses a
# header whose tail takes it past it.
#
# ROWS
#   B   the compile-time bound (util.cyr _mem_cap_limit, kind 2) equals cxvm's guest memory (_CX_MEM_SIZE), read from
#       both sources.
#   S1  the issue's cx repro: a version-2 .cyx of at most 200 B whose zero tail holds zb (>= 65,536 B), exit 1 on
#       cxvm (natively 1).
#   S2  tests/tcyr/crossos/globals_zero_memory_only.tcyr on cxvm: every assertion passes (the count derived from the
#       source), exit 0; its zero tail holds zg_buf + zg_big (>= 1,114,112 B); and the file does not grow with them:
#       the same file with both buffers shrunk to 8 B compiles to a .cyx of the SAME size.
#   H   the heap starts past the tail: a guest that grows brk by 64 KiB and fills it with -1 leaves its zero
#       globals (a u8[4096], an i64) zero and its valued one intact, the break past them — exit 42 natively and on
#       cxvm.
#   L   the guide's adjacency example (the zero-global paragraph) on cx: `var a: u8 = 0; var b: u8 = 0;` puts b at
#       &a + 1, `var c: u8 = 1; var d: u8 = 0;` does not put d at &c + 1 — exit 43 (until 6.7.20 cx kept declaration
#       order: 41).
#   V   an old (version-1) .cyx runs on this cxvm: S1's, S2's, H's and L's .cyx rewritten as version 1 (the 8-byte
#       header, the zero tail written out as bytes, as a version-1 writer wrote it) give the same exit and stdout.
#   R1  cycc_cx refuses two zero arrays of 5,000,000 + 4,000,000 B: exit 1, no output, `globals too large
#       (N/8388608 bytes of memory)` with N >= 9,000,000, the cx line, both arrays named, the cx tip.
#   R2  the boundary: an image of exactly 8,388,608 B builds and runs (exit 7); 8 B more is refused, naming
#       8388616/8388608.
#   R3  cxvm refuses a version-2 header whose tail takes the image one byte past the guest memory (`error: .cyx
#       exceeds cxvm's guest memory (8388608 B of code and data)`, exit 1) and a negative tail, and runs the same
#       file with the tail that fills it exactly (exit 7: a program that never touches the guest stack).
#   R4  cxvm names a version it does not read (`unsupported .cyx format version 3 (this cxvm reads 1 and 2)`) and
#       refuses a version-2 header cut short (`not a .cyx file`).
#
# MUTATIONS (each measured: the tree edited in a scratch copy, cycc_cx / cxvm rebuilt and passed in as CYCC_CX /
# CXVM, this gate run; 2026-12-13)
#   MU1 main_cx.cyr writes the zero tail into the file again (after the strings)  -> RED S1 (152 -> 65,704 B), S2
#       (1,242,672 B vs the shrunk twin's 128,576), R2 (the exact-fit image is a file cxvm's read cap refuses)
#   MU2 cxvm drops the tail's reservation (`_cx_image_len = copy_len;`)           -> RED H (exit 3: the heap's fill
#       overwrote zt) and V h (its version-1 twin, the tail written out, still exits 42)
#   MU3 main_cx.cyr's `_check_mem_cap(S, cp + _gv_zend, 2)` removed                -> RED R1, R2 (both build: 104 B and
#       a .cyx cxvm refuses only at load)
#   MU4 cxvm's tail bound removed                                                  -> RED R3 (the +1 tail loads, exit 7)
#   MU5 the cut point's cycc_cx + cxvm (version 1, every global in the file)        -> RED 11 of 13: S1 (65,680 B),
#       S2 (1,242,644 B), L (exit 41: d at &c + 1), V x4, R1-R4 (all but B and H)
#   MU6 the kind-2 bound in util.cyr 8388600                                       -> RED B, R1, R2
#
# Exit 77 = could not run (no compiler at $CC, no timeout(1) / od); never a SKIP line with exit 0. Safe under
# `bash -eo pipefail`.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
G=cx_zero_globals_memory_only
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
for tool in timeout od; do
    command -v "$tool" >/dev/null 2>&1 || { echo "SKIP: $G — no $tool(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
done
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

if [ -n "$CYCC_CX" ]; then
    [ -x "$CYCC_CX" ] || { echo "FAIL: $G — CYCC_CX=$CYCC_CX is not executable"; exit 1; }
    CX=$CYCC_CX
else
    CX=$T/cycc_cx
    "$CC" < src/main_cx.cyr > "$CX" 2> "$T/eb" || true
    chmod +x "$CX"
    [ -s "$CX" ] || { echo "FAIL: $G — cannot build the cx compiler from src/main_cx.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi
if [ -n "$CXVM" ]; then
    [ -x "$CXVM" ] || { echo "FAIL: $G — CXVM=$CXVM is not executable"; exit 1; }
    VM=$CXVM
else
    VM=$T/cxvm
    "$CC" < programs/cxvm.cyr > "$VM" 2> "$T/eb" || true
    chmod +x "$VM"
    [ -s "$VM" ] || { echo "FAIL: $G — cannot build cxvm from programs/cxvm.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
fi

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# cxc SRC OUT — compile SRC for cx; CRC = cycc_cx's exit, its stderr in OUT.err.
cxc() { CRC=0; "$CX" < "$1" > "$2" 2> "$2.err" || CRC=$?; }
# vmrun CYX OUT — run a .cyx on cxvm in $T; RC = its exit, stdout in OUT, stderr in OUT.err.
vmrun() { RC=0; (cd "$T" && timeout 300 "$VM" < "$1" > "$2" 2> "$2.err") || RC=$?; }
# natrun SRC — compile SRC natively and run it; NRC = its exit (nobuild when it did not compile).
natrun() {
    NRC=0
    "$CC" < "$1" > "$T/n.bin" 2> /dev/null || NRC=nobuild
    [ -s "$T/n.bin" ] || NRC=nobuild
    [ "$NRC" = nobuild ] && return
    chmod +x "$T/n.bin"; (cd "$T" && timeout 120 ./n.bin > /dev/null 2>&1) || NRC=$?
}
sz() { wc -c < "$1" | tr -d ' '; }
ver() { od -An -t u1 -j 3 -N 1 "$1" | tr -d ' '; }
ztail() { od -An -t u8 -j 8 -N 8 "$1" | tr -d ' '; }
# le64 V — V's 8 bytes, little-endian (octal escapes: dash's printf has no \x)
le64() {
    v=$1; k=0
    while [ "$k" -lt 8 ]; do printf "\\$(printf '%03o' $((v & 255)))"; v=$((v >> 8)); k=$((k + 1)); done
}
# hdr2 TAIL — a version-2 header, entry 0, the given zero tail
hdr2() { printf 'CYX\002\000\000\000\000'; le64 "$1"; }
# to_v1 IN OUT — a version-2 .cyx as a version-1 writer wrote it: the 8-byte header, the file part, the tail's bytes
to_v1() {
    tl=$(ztail "$1")
    { printf 'CYX\001'; dd if="$1" bs=1 skip=4 count=4 2>/dev/null; tail -c +17 "$1"; head -c "$tl" /dev/zero; } > "$2"
}

# ---- B: the bound -------------------------------------------------------------------------------------------
lim_c=$(sed -n '/^fn _mem_cap_limit(kind)/,/^}/s/.*if (kind == 2) { return \([0-9]*\); }.*/\1/p' src/common/util.cyr)
lim_v=$(sed -n 's/^var _CX_MEM_SIZE = \([0-9]*\);.*/\1/p' programs/cxvm.cyr)
if [ -n "$lim_c" ] && [ "$lim_c" = "$lim_v" ]; then ok "B the compile-time bound $lim_c = cxvm's guest memory"
else bad "B the compile-time bound '$lim_c' (util.cyr _mem_cap_limit kind 2) is not cxvm's _CX_MEM_SIZE '$lim_v'"; fi

# ---- S1: the issue's cx repro -------------------------------------------------------------------------------
printf 'var zb: u8[65536];\nfn m(): i64 { store8(&zb, 1); return load8(&zb); }\nsyscall(60, m());\n' > "$T/s1.cyr"
cxc "$T/s1.cyr" "$T/s1.cyx"
if [ "$CRC" != 0 ]; then bad "S1 the repro does not compile for cx (rc $CRC): $(head -c 200 "$T/s1.cyx.err")"
else
    vmrun "$T/s1.cyx" "$T/s1.out"; natrun "$T/s1.cyr"
    s=$(sz "$T/s1.cyx"); v=$(ver "$T/s1.cyx"); t=$(ztail "$T/s1.cyx")
    if [ "$s" -le 200 ] && [ "$v" = 2 ] && [ "$t" -ge 65536 ] && [ "$RC" = 1 ] && [ "$NRC" = 1 ]; then
        ok "S1 the repro is a $s B .cyx (version $v, zero tail $t B), exit 1 on cxvm and natively"
    else bad "S1 the repro: $s B (want <= 200), version $v (want 2), zero tail $t (want >= 65536), cxvm exit $RC, native $NRC (want 1): $(head -c 200 "$T/s1.out.err")"; fi
fi

# ---- S2: globals_zero_memory_only.tcyr ----------------------------------------------------------------------
GZ=tests/tcyr/crossos/globals_zero_memory_only.tcyr
want=$(grep -c 'assert_eq(' "$GZ")
cxc "$GZ" "$T/s2.cyx"
sed -e 's/^var zg_buf: u8\[65536\];/var zg_buf: u8[8];/' -e 's/^var zg_big: u8\[1048576\];/var zg_big: u8[8];/' "$GZ" > "$T/s2t.cyr"
if cmp -s "$GZ" "$T/s2t.cyr"; then bad "S2 the twin's sed matched nothing: $GZ no longer declares zg_buf / zg_big as written"
elif [ "$CRC" != 0 ]; then bad "S2 $GZ does not compile for cx (rc $CRC): $(grep -m1 '^error' "$T/s2.cyx.err")"
else
    vmrun "$T/s2.cyx" "$T/s2.out"
    s=$(sz "$T/s2.cyx"); t=$(ztail "$T/s2.cyx")
    cxc "$T/s2t.cyr" "$T/s2t.cyx"; ts=$(sz "$T/s2t.cyx")
    if [ "$want" -ge 28 ] && [ "$RC" = 0 ] && grep -q "^$want passed, 0 failed" "$T/s2.out" && [ "$t" -ge 1114112 ] && [ "$CRC" = 0 ] && [ "$s" = "$ts" ]; then
        ok "S2 $GZ: $want passed on cxvm; a $s B .cyx (zero tail $t B), the same size with both buffers shrunk to 8 B"
    else bad "S2 $GZ: exit $RC, '$(grep -a 'passed, ' "$T/s2.out" | tail -1)' (want $want passed), zero tail $t (want >= 1114112), $s B vs the shrunk twin's $ts B (rc $CRC; want equal)"; fi
fi

# ---- H: the heap starts past the tail -----------------------------------------------------------------------
cat > "$T/h.cyr" <<'EOF'
var zt: u8[4096];
var vk = 9;
var zs = 0;
fn probe(): i64 {
    var b0 = syscall(12, 0);
    var b1 = syscall(12, b0 + 65536);
    if (b1 != b0 + 65536) { return 2; }
    var i = b0;
    while (i < b1) { store64(i, 0 - 1); i = i + 8; }
    var s = 0;
    i = 0;
    while (i < 4096) { s = s | load8(&zt + i); i = i + 1; }
    if (s != 0) { return 3; }
    if (b0 < &zt + 4096) { return 4; }
    if (vk != 9) { return 5; }
    if (zs != 0) { return 6; }
    return 42;
}
syscall(60, probe());
EOF
cxc "$T/h.cyr" "$T/h.cyx"
if [ "$CRC" != 0 ]; then bad "H the heap probe does not compile for cx (rc $CRC)"
else
    vmrun "$T/h.cyx" "$T/h.out"; natrun "$T/h.cyr"
    if [ "$RC" = 42 ] && [ "$NRC" = 42 ]; then ok "H a 64 KiB brk heap filled with -1 leaves the zero globals zero, the break past them (exit 42, natively too)"
    else bad "H the heap probe exits $RC on cxvm, $NRC natively (want 42; 3 a zero global overwritten, 4 the break inside it): $(head -c 200 "$T/h.out.err")"; fi
fi

# ---- L: the guide's adjacency example ----------------------------------------------------------------------
printf 'var a: u8 = 0;\nvar b: u8 = 0;\nvar c: u8 = 1;\nvar d: u8 = 0;\nvar r = 0;\nif (&b - &a == 1) { r = r + 1; }\nif (&d - &c != 1) { r = r + 2; }\nsyscall(60, r + 40);\n' > "$T/l.cyr"
cxc "$T/l.cyr" "$T/l.cyx"
if [ "$CRC" != 0 ]; then bad "L the guide's example does not compile for cx (rc $CRC)"
else
    vmrun "$T/l.cyx" "$T/l.out"
    if [ "$RC" = 43 ]; then ok "L the guide's adjacency example on cx: b at &a + 1, d not at &c + 1 (exit 43)"
    else bad "L the guide's adjacency example exits $RC on cx (want 43: 40 + 1 b at &a + 1, + 2 d not at &c + 1)"; fi
fi

# ---- V: a version-1 .cyx still runs -------------------------------------------------------------------------
for c in s1 s2 h l; do
    if [ ! -s "$T/$c.cyx" ] || [ "$(ver "$T/$c.cyx")" != 2 ]; then bad "V $c: no version-2 .cyx to rewrite"; continue; fi
    vmrun "$T/$c.cyx" "$T/$c.v2out"; r2=$RC
    to_v1 "$T/$c.cyx" "$T/$c.v1.cyx"
    vmrun "$T/$c.v1.cyx" "$T/$c.v1out"; r1=$RC
    if [ "$(ver "$T/$c.v1.cyx")" = 1 ] && [ "$r1" = "$r2" ] && cmp -s "$T/$c.v1out" "$T/$c.v2out"; then
        ok "V $c as version 1 ($(sz "$T/$c.v1.cyx") B, the tail written out) runs as version 2 does (exit $r1)"
    else bad "V $c as version 1: exit $r1 vs $r2, stdout $(cmp -s "$T/$c.v1out" "$T/$c.v2out" && echo same || echo differs): $(head -c 200 "$T/$c.v1out.err")"; fi
done

# ---- R1: the compile-time refusal ---------------------------------------------------------------------------
printf 'var a: u8[5000000];\nvar b: u8[4000000];\nvar k = 3;\nsyscall(60, k);\n' > "$T/r1.cyr"
cxc "$T/r1.cyr" "$T/r1.cyx"
n=$(sed -n 's/^error: globals too large (\([0-9]*\)\/8388608 bytes of memory)$/\1/p' "$T/r1.cyx.err")
if [ "$CRC" = 1 ] && [ ! -s "$T/r1.cyx" ] && [ -n "$n" ] && [ "$n" -ge 9000000 ] \
   && grep -q "^  a .cyx's code and globals must stay within cxvm's guest memory$" "$T/r1.cyx.err" \
   && grep -q '^    5000000 bytes: a$' "$T/r1.cyx.err" && grep -q '^    4000000 bytes: b$' "$T/r1.cyx.err" \
   && grep -q '^  tip: build this program for a native target' "$T/r1.cyx.err"; then
    ok "R1 9 MB of zero globals refused at compile time: globals too large ($n/8388608), both arrays named"
else bad "R1 rc $CRC, $(sz "$T/r1.cyx") B written (want 1, none): $(head -c 400 "$T/r1.cyx.err")"; fi

# ---- R2: the boundary ---------------------------------------------------------------------------------------
printf 'var a: u8[9000000];\nsyscall(60, 7);\n' > "$T/r2a.cyr"
cxc "$T/r2a.cyr" "$T/r2a.cyx"
n=$(sed -n 's/^error: globals too large (\([0-9]*\)\/8388608 bytes of memory)$/\1/p' "$T/r2a.cyx.err")
if [ "$CRC" != 1 ] || [ -z "$n" ]; then bad "R2 a 9,000,000 B zero array not refused by size (rc $CRC): $(head -c 200 "$T/r2a.cyx.err")"
else
    x=$((9000000 - (n - 8388608)))
    printf 'var a: u8[%s];\nsyscall(60, 7);\n' "$x" > "$T/r2b.cyr"
    cxc "$T/r2b.cyr" "$T/r2b.cyx"; rb=$CRC
    vmrun "$T/r2b.cyx" "$T/r2b.out"
    printf 'var a: u8[%s];\nsyscall(60, 7);\n' "$((x + 8))" > "$T/r2c.cyr"
    cxc "$T/r2c.cyr" "$T/r2c.cyx"
    if [ "$rb" = 0 ] && [ "$RC" = 7 ] && [ "$CRC" = 1 ] && [ ! -s "$T/r2c.cyx" ] \
       && grep -q '^error: globals too large (8388616/8388608 bytes of memory)$' "$T/r2c.cyx.err"; then
        ok "R2 an image of exactly 8,388,608 B builds and runs (exit 7); 8 B more is refused (8388616/8388608)"
    else bad "R2 u8[$x]: rc $rb, cxvm exit $RC (want 0, 7: $(head -c 120 "$T/r2b.out.err")); u8[$((x + 8))]: rc $CRC (want 1): $(head -1 "$T/r2c.cyx.err")"; fi
fi

# ---- R3: cxvm bounds the tail -------------------------------------------------------------------------------
# A program that never touches the guest stack (R2's), so a tail that leaves it no stack still runs to its exit.
printf 'var z: u8[64];\nsyscall(60, 7);\n' > "$T/r3.cyr"
cxc "$T/r3.cyr" "$T/r3.cyx"
if [ "$CRC" = 0 ] && [ "$(ver "$T/r3.cyx")" = 2 ]; then
    fp=$(( $(sz "$T/r3.cyx") - 16 ))
    { hdr2 $((8388608 - fp)); tail -c +17 "$T/r3.cyx"; } > "$T/r3a.cyx"
    { hdr2 $((8388608 - fp + 1)); tail -c +17 "$T/r3.cyx"; } > "$T/r3b.cyx"
    { hdr2 -1; tail -c +17 "$T/r3.cyx"; } > "$T/r3c.cyx"
    vmrun "$T/r3a.cyx" "$T/r3a.out"; ra=$RC
    vmrun "$T/r3b.cyx" "$T/r3b.out"; rb=$RC
    vmrun "$T/r3c.cyx" "$T/r3c.out"; rc3=$RC
    m="^error: .cyx exceeds cxvm's guest memory (8388608 B of code and data)$"
    if [ "$ra" = 7 ] && [ "$rb" = 1 ] && grep -q "$m" "$T/r3b.out.err" && [ "$rc3" = 1 ] && grep -q "$m" "$T/r3c.out.err"; then
        ok "R3 a tail that fills the guest memory runs (exit 7); one byte more and a negative tail are refused by name"
    else bad "R3 exact tail exit $ra (want 7: $(head -c 80 "$T/r3a.out.err")), +1 exit $rb ($(head -c 80 "$T/r3b.out.err")), negative exit $rc3 ($(head -c 80 "$T/r3c.out.err"))"; fi
else bad "R3 no version-2 .cyx to rewrite (rc $CRC)"; fi

# ---- R4: versions -------------------------------------------------------------------------------------------
printf 'CYX\003\000\000\000\000\000\000\000\000' > "$T/r4a.cyx"
printf 'CYX\002\000\000\000\000\000\000\000\000' > "$T/r4b.cyx"
vmrun "$T/r4a.cyx" "$T/r4a.out"; ra=$RC
vmrun "$T/r4b.cyx" "$T/r4b.out"; rb=$RC
if [ "$ra" = 1 ] && grep -q '^error: unsupported .cyx format version 3 (this cxvm reads 1 and 2)$' "$T/r4a.out.err" \
   && [ "$rb" = 1 ] && grep -q '^error: not a .cyx file$' "$T/r4b.out.err"; then
    ok "R4 version 3 is named and refused; a version-2 header cut short is not a .cyx"
else bad "R4 version 3: exit $ra '$(head -1 "$T/r4a.out.err")'; a 12-byte version-2 file: exit $rb '$(head -1 "$T/r4b.out.err")'"; fi

WANT=13
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail of $((fail + pass)) rows"; exit 1; fi
[ "$pass" -eq "$WANT" ] || { echo "FAIL: $G — $pass rows ran, want $WANT"; exit 1; }
echo "PASS: $G — $pass/$WANT rows: a .cyx carries its zero tail's size, not its bytes (the issue's repro $(sz "$T/s1.cyx") B, globals_zero_memory_only $(sz "$T/s2.cyx") B and unchanged by 1.1 MB of zero buffers), cxvm reserves the tail under the heap, an old .cyx still runs, an image past cxvm's 8 MiB is refused at compile time and at load, versions are named"
