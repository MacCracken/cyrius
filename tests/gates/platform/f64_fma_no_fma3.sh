#!/bin/sh
# tests/gates/platform/f64_fma_no_fma3.sh — 6.7.23
#
# f64_fma(a, b, c) GIVES THE SAME BITS WITH AND WITHOUT FMA3, AND NEVER A SIGILL. On x86_64 lib/math.cyr's f64_fma
# runs vfmadd231sd where `_simd_fma3()` (lib/cpuid.cyr) says it can — the CPU's FMA bit AND the OS saving the AVX
# state, since the instruction is VEX-encoded — and the integer `_f64_fma_soft` everywhere else. Reading the FMA bit
# alone dies with SIGILL under `noxsave`, the defect 6.7.19 fixed in simd_has_fma().
# Filed: docs/development/issues/archived/2026-11-15-no-scalar-fma.md (the user's D22, 2026-12-19: a lib/math.cyr fn)
#
# x86_64 Linux only (qemu-x86_64 user mode stands in for each CPU; anything else is a named SKIP, exit 77, as is a
# missing qemu-x86_64). Every run is under `ulimit -c 0`: qemu writes a ~270 MB core on a SIGILL.
#   R  the FILED repro, verbatim (behind the stdlib includes its `cyrius build` prepend supplied), exits 0 natively
#      and under each CPU model below: -2^-60, where a * b + c gives 0
#   T  tests/tcyr/crossos/f64_fma.tcyr exits 0 natively and under each model: its rows and the 20,000-triple
#      checksum are glibc's fma(), so the hardware and the software path cannot differ
#   P  the path the tcyr names: software under Nehalem (no FMA3), max,-xsave and Haswell,-xsave (the FMA bit without
#      the OS state); vfmadd231sd under Haswell and max; natively what /proc/cpuinfo's fma flag says
#   H  the instruction RUNS where P names it: with a `_f64_fma_soft` that returns a marker, f64_fma still
#      gives -2^-60 under max, and the marker under Nehalem. Without this row a dispatch that always took the
#      software path would pass every row above: the bits are the same
#
#   G  the tcyr's expected words are glibc's: every literal row, its 20,000-triple checksum and its count of triples
#      where two roundings differ are re-derived here by a C program over the same operands and the same generator
#      (no C compiler, or no glibc: that row alone is skipped, by name)
#
# Mutants (re-run: cyrius run programs/dev/mutate.cyr tests/gates/platform/f64_fma_no_fma3.sh):
# mutant: soft_rounds_twice lib/math.cyr _f64_fma_soft "    var ha = a & _F64M_ABS;" => "    if (f64_is_finite(a) == 1) { return f64_add(f64_mul(a, b), c); }\n    var ha = a & _F64M_ABS;" -> "T  tcyr [Nehalem]"
# mutant: cpu_test_forced lib/cpuid.cyr _simd_fma3 "    _fma_cache = yes;\n    return yes;" => "    _fma_cache = 1;\n    return 1;" -> "R  repro [max,-xsave]"
# mutant: os_state_unchecked lib/cpuid.cyr _simd_fma3 "if (_simd_os_ymm() == 1)" => "if (1 == 1)" -> "T  tcyr [max,-xsave]"
# mutant: always_software lib/math.cyr f64_fma "if (_fma_cache != 1)" => "if (_fma_cache != 3)" -> "H  [max]"
# mutant: nan_as_computed lib/math.cyr f64_fma "if (f64_is_nan(r) == 1) { return _F64M_DNAN; }" => "" -> "T  tcyr [max]"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$R/build/cycc"}
case "$CC" in /*) ;; *) CC="$(pwd)/$CC" ;; esac
cd "$R" || exit 2
G=f64_fma_no_fma3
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

# $1 = label, $2 = source, $3 = the directory its include "lib/…" resolves in. Prints nothing on success.
build() {
    rc=0
    (cd "$3" && "$CC" < "$2" > "$T/$1" 2> "$T/$1.err") || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/$1" ]; then
        bad "$1 does not build (rc $rc: $(grep -v 'unreachable fns' "$T/$1.err" | head -2 | tr '\n' ' ' || true))"
        return 1
    fi
    chmod +x "$T/$1"
    return 0
}

# $1 = binary, $2 = qemu -cpu model or "native"; output in $T/out, status in $RC. The outer 2>/dev/null takes the
# subshell's own "Illegal instruction" job line (the row says it).
run() {
    RC=0
    if [ "$2" = native ]; then (cd "$T" && "$T/$1" > "$T/out" 2>&1) 2>/dev/null || RC=$?
    else (cd "$T" && qemu-x86_64 -cpu "$2" "$T/$1" > "$T/out" 2>&1) 2>/dev/null || RC=$?
    fi
}
said() { grep -v TCG "$T/out" | tr '\n' ' ' | cut -c1-160 || true; }

MODELS="Nehalem max,-xsave Haswell,-xsave Haswell max"
# $1 = model: the path f64_fma must take there
want_path() {
    case "$1" in
        Haswell|max) echo vfmadd231sd ;;
        native)
            fl=$(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null || true)
            case " ${fl#*:} " in *" fma "*) echo vfmadd231sd ;; *) echo software ;; esac ;;
        *) echo software ;;
    esac
}

# ---- R: the filed repro, verbatim, behind the stdlib its `cyrius build` prepend supplied ----
RP=docs/development/issues/repros/2026-11-15-no-scalar-fma.cyr
if [ ! -s "$RP" ]; then bad "R  the filed repro is not at $RP"
else
    { for m in syscalls string alloc str fmt io; do echo "include \"lib/$m.cyr\""; done; cat "$RP"; } > "$T/repro.cyr"
    if build repro "$T/repro.cyr" "$R"; then
        for m in native $MODELS; do
            run repro "$m"
            if [ "$RC" = 0 ] && grep -q 'f64_fma(a, b, c): *0xbc30000000000000$' "$T/out"; then ok "R  repro [$m] exits 0, -2^-60"
            else bad "R  repro [$m] exits $RC (expected 0 and 0xbc30000000000000): $(said)"; fi
        done
    fi
fi

# ---- T + P: the crossos row under each model, and the path it names ----
if build tcyr "$R/tests/tcyr/crossos/f64_fma.tcyr" "$R"; then
    for m in native $MODELS; do
        run tcyr "$m"
        sum=$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$T/out" | tail -1 || true)
        if [ "$RC" = 0 ] && echo "$sum" | grep -q ' 0 failed'; then ok "T  tcyr [$m] exits 0 ($sum)"
        else bad "T  tcyr [$m] exits $RC ($sum): $(grep -E 'FAIL|signal' "$T/out" | head -3 | tr '\n' ' ' || true)"; fi
        got=$(sed -n 's/^f64_fma: path = //p' "$T/out" | head -1 || true)
        want=$(want_path "$m")
        if [ "$got" = "$want" ]; then ok "P  [$m] $got"
        else bad "P  [$m] path is [$got], expected $want"; fi
    done
fi

# ---- H: a software path that returns a marker shows which of the two ran ----
mkdir "$T/marked" && cp -R lib "$T/marked/lib"
awk '{ print } /^fn _f64_fma_soft\(a, b, c\): i64 \{$/ { print "    return 0x4242;"; n++ } END { exit n == 1 ? 0 : 1 }' \
    lib/math.cyr > "$T/marked/lib/math.cyr" || bad "H  lib/math.cyr's _f64_fma_soft is not where this row marks it"
cat > "$T/h.cyr" <<'EOC'
include "lib/syscalls.cyr"
include "lib/math.cyr"
var r: f64 = f64_fma(0x3FF0000000400000, 0x3FEFFFFFFF800000, 0xBFF0000000000000);
var b = load64(&r);
var rc = 3;
if (b == 0xBC30000000000000) { rc = 0; }
if (b == 0x4242) { rc = 42; }
syscall(60, rc);
EOC
if build h "$T/h.cyr" "$T/marked"; then
    for m in max Nehalem; do
        run h "$m"
        want=0; what="the instruction"
        if [ "$m" = Nehalem ]; then want=42; what="the software path"; fi
        if [ "$RC" = "$want" ]; then ok "H  [$m] f64_fma ran $what"
        else bad "H  [$m] exits $RC, expected $want ($what: 0 = the instruction, 42 = the software path)"; fi
    done
fi

# ---- G: the tcyr's literals against glibc's fma() ----
cat > "$T/g.c" <<'EOC'
#include <gnu/libc-version.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define SIGN 0x8000000000000000ull
#define FRAC 0x000FFFFFFFFFFFFFull
#define INF_ 0x7FF0000000000000ull
#define DNAN 0xFFF8000000000000ull
static double d(uint64_t u) { double x; memcpy(&x, &u, 8); return x; }
static uint64_t u(double x) { uint64_t r; memcpy(&r, &x, 8); return (r & ~SIGN) > INF_ ? DNAN : r; }
static uint64_t once(uint64_t a, uint64_t b, uint64_t c) { volatile double x = d(a), y = d(b), z = d(c); return u(fma(x, y, z)); }
static uint64_t twice(uint64_t a, uint64_t b, uint64_t c) { volatile double x = d(a), y = d(b), z = d(c), p = x * y; return u(p + z); }
static uint64_t st = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { st ^= st << 13; st ^= st >> 7; st ^= st << 17; return st; }
static uint64_t we(uint64_t x, uint64_t e) { return (x & (SIGN | FRAC)) | (e << 52); }
static const uint64_t SP[8] = { 0, SIGN, INF_, INF_ | SIGN, 0x7FF8000000000001ull, 1, 0x3FF0000000000000ull, 0x7FEFFFFFFFFFFFFFull };
int main(void) {
    char l[512];
    uint64_t h = 0xCBF29CE484222325ull, a = 0, b = 0, c = 0;
    long n = 0, bad = 0, two = 0;
    while (fgets(l, sizeof l, stdin)) {            /* a, b, c, the row's word and, for row1, its two-rounding word */
        uint64_t v[5] = { 0 };
        int k = 0;
        for (char *t = strtok(l, ", \n"); t && k < 5; t = strtok(0, ", \n")) v[k++] = strtoull(t, 0, 0);
        n++;
        if (k < 4 || once(v[0], v[1], v[2]) != v[3] || (k == 5 && twice(v[0], v[1], v[2]) != v[4])) {
            bad++;
            printf("row %ld: glibc's fma is 0x%016llX\n", n, (unsigned long long)once(v[0], v[1], v[2]));
        }
    }
    for (int i = 0; i < 20000; i++) {
        uint64_t p = rnd(), q = rnd(), r = rnd(), s = rnd();
        switch (i & 7) {
        case 0: a = p; b = q; c = r; break;
        case 1: a = we(p, 1020 + (s & 7)); b = we(q, 1020 + (s >> 3 & 7)); c = we(r, 1017 + (s >> 6 & 15)); break;
        case 2: a = we(p, 1000 + (s & 31)); b = we(q, 1000 + (s >> 5 & 31)); c = (u(d(a) * d(b)) ^ SIGN) + (s >> 10 & 3); break;
        case 3: { int64_t ea = 1 + (s & 1023), eb = 963 - ea + (int64_t)(s >> 10 & 127);
                  a = we(p, ea); b = we(q, eb < 1 ? 1 : eb); c = r & (SIGN | FRAC >> (s >> 17 & 51)); break; }
        case 4: a = we(p & 0x800FFFFC00000000ull, 1000 + (s & 63)); b = we(q & 0x800FFFFFF8000000ull, 1000 + (s >> 6 & 63));
                c = we(r & 0x800F800000000000ull, 1000 + (s >> 12 & 127)); break;
        case 5: a = we(p, 1500 + (s & 255)); b = we(q, 1570 - (s & 255) - (s >> 8 & 3)); c = we(r, 2040 + (s >> 10 & 7) % 7); break;
        case 6: a = p & (SIGN | FRAC >> (s & 51)); b = we(q, 1 + (s >> 6 & 2045)); c = r & (SIGN | FRAC >> (s >> 17 & 51)); break;
        case 7: a = SP[p & 7]; b = SP[q & 7]; c = r & 8 ? SP[r & 7] : s; break;
        }
        uint64_t f = once(a, b, c);
        two += twice(a, b, c) != f;
        h = (h ^ f) * 0x100000001B3ull;
        h ^= h >> 29;
    }
    printf("rows %ld bad %ld checksum 0x%016llX two %ld\n", n, bad, (unsigned long long)h, two);
    return 0;
}
EOC
TC=tests/tcyr/crossos/f64_fma.tcyr
HOSTCC=$(command -v cc || command -v gcc || command -v clang || true)
if [ -z "$HOSTCC" ]; then echo "  SKIP (named): G  no C compiler (cc, gcc or clang on PATH): the literals are not re-derived"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif ! printf '#include <gnu/libc-version.h>\nint main(void){return 0;}\n' | "$HOSTCC" -x c -o "$T/gp" - 2> /dev/null; then
    echo "  SKIP (named): G  $HOSTCC builds no glibc program here: the literals are not re-derived"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif ! "$HOSTCC" -O1 -ffp-contract=off -o "$T/g" "$T/g.c" -lm 2> "$T/g.err"; then bad "G  the C oracle does not build: $(head -2 "$T/g.err" | tr '\n' ' ')"
else
    awk '/^row1?\("/ { on = 1; l = "" } on { l = l $0 } on && /\);$/ { print l; on = 0 }' "$TC" |
        sed -nE 's/^row1?\("[^"]*", *([^"]*)\);$/\1/p' | sed 's/SIGN/0x8000000000000000/g; s/DNAN/0xFFF8000000000000/g' > "$T/g.rows"
    "$T/g" < "$T/g.rows" > "$T/g.out" || true
    want="rows 34 bad 0 checksum $(sed -nE 's/^ *assert_eq\(h1, (0x[0-9A-F]+), .*/\1/p' "$TC") two $(sed -nE 's/^ *assert_eq\(two, ([0-9]+), .*/\1/p' "$TC")"
    got=$(tail -1 "$T/g.out" || true)
    if [ "$got" = "$want" ]; then ok "G  glibc's fma: $got"
    else bad "G  glibc's fma says [$got], the tcyr [$want]: $(grep '^row ' "$T/g.out" | head -3 | tr '\n' ' ' || true)"; fi
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G — $fails row(s)"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G"
exit 0
