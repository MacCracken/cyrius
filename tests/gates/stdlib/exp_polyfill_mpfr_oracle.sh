#!/bin/sh
# tests/gates/stdlib/exp_polyfill_mpfr_oracle.sh — 6.7.21 (issues/2026-11-09-exp-polyfill-double-rounds-
# subnormal-results.md, carried by the user's D2).
#
# lib/math.cyr's `_f64_exp_polyfill` / `_f64_exp2_polyfill` — the f64_exp / f64_exp2 builtins on aarch64
# (Linux and Mach-O), and the fns a program calls for the same bits on every target — are Arm's table-driven
# exp / exp2 (optimized-routines; glibc's since 2.28), no FMA. They replaced fdlibm's e_exp.c kernel, which
# rounded a subnormal result TWICE (y to 53 bits, then the 2^-1000 multiply onto the subnormal grid) and
# misrounded about 10 % of normal results. Every expected value comes from MPFR or from a C port of the
# design built here; nothing is compared with the code under test.
#   axis 1  a cyrius driver prints 2·10^5 seeded arguments in each of four classes (exp with a normal
#           result, x in [-708.25, 709.75); exp with a subnormal one, [-745.125, -708.5); exp2 normal,
#           [-1022, 1024); exp2 subnormal, [-1075, -1022)) and 54 edge arguments through both (the
#           range-check boundaries ± 1 ulp, the slow-path thresholds 512 and 928, the overflow /
#           underflow thresholds, ±0, ±inf, NaNs), each with the polyfill's bits. The checker regenerates every
#           argument, and requires (a) the bits of the C port of the design, bit for bit, (b) at most
#           1 ulp from the correctly rounded value (MPFR 53 bits, binary64's exponent range,
#           subnormalized), with an infinity, a zero and a NaN exactly where MPFR has one, and (c)
#           misrounds at or under a ceiling per class: 0.2 % of normal results, 0.01 % of subnormal
#           ones (6.7.21 measures 0.09 % and 0.002 %; fdlibm's kernel was 9.8 % and 0.9 %).
#   axis 2  `_F64_EXP_T`, the 256-word table in lib/math.cyr, is MPFR's: 2^(j/128) = H_j·(1 + T_j),
#           H_j correctly rounded, T_j the rounded relative rest, word 2j+1 = H_j's bits − (j << 45).
#   axis 3  tests/tcyr/crossos/f64_log_exp_polyfill.tcyr's 128 values of 2^(j/128) are MPFR's, and its
#           four pinned determinism hashes (the first 10^5 arguments of each class) equal the C port's
#           over the same arguments (`chk hash`, from the generator alone).
#   axis 4  ANTI-VACUOUS, on a stream the C port prints (not the driver): the checker refuses a result
#           1 ulp off the port's, a misround rate over a ceiling, a result 2 ulp off, fdlibm's exp(1),
#           an argument the generator did not produce, a cut stream and a count below the floor, and
#           passes a right stream.
# The polyfill is pure f64 add / sub / mul and integer bit operations, so its bits do not depend on the
# host: every axis runs on any host. No C compiler, or no MPFR (mpfr.h + libmpfr): SKIP by name (exit 77).
#
# MUTATION PROOF (6.7.21): lib/math.cyr at 6.7.20 (fdlibm's kernel) -> RED in axis 1 (42,374 results
# not the design's bits; exp / exp2 misround 9.8 % / 9.7 % of normal results, 0.9 % / 0.9 % of
# subnormal ones) and axis 2 (no table); the subnormal path rounding y twice (`_f64_exp_scale` without
# its 1 + y step) -> RED in axis 1 (0.9 % of subnormal results misrounded, 3,602 not the design's) and
# in the crossos row (the repro's three double-rounding rows, the two subnormal hashes).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: exp_polyfill_mpfr_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: exp_polyfill_mpfr_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: exp_polyfill_mpfr_oracle: no compiler at $CC"; exit 1; }

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

HOSTCC=""
for _c in cc gcc clang; do
    if command -v "$_c" > /dev/null 2>&1; then HOSTCC=$_c; break; fi
done
if [ -z "$HOSTCC" ]; then
    for _c in /usr/lib/llvm*/bin/clang; do
        if [ -x "$_c" ]; then HOSTCC=$_c; break; fi
    done
fi
if [ -z "$HOSTCC" ]; then
    echo "  SKIP (named): exp_polyfill_mpfr_oracle — no C compiler (cc, gcc or clang on PATH, /usr/lib/llvm*/bin/clang)"
    exit 77
fi

cat > "$T/chk.c" <<'EOF'
/* The MPFR oracle for lib/math.cyr's _f64_exp_polyfill / _f64_exp2_polyfill.
     chk check <per-class floor> [noport]   read the driver's lines on stdin:
         C <class> <x> <got>   class 0 exp normal, 1 exp subnormal, 2 exp2 normal, 3 exp2 subnormal
         S <op> <x> <got>      an edge argument, op 1 exp, 2 exp2
         E <the count of lines before it>
       noport skips the comparison with the C port (axis 4 uses it to reach the ceilings).
     chk hash        one `hash <class> <h>` line per class: the C port's first 10^5 results, FNV-folded
     chk stream <n>  class 0's first n arguments with the C port's results, and the end line
     chk table       print the 256 words of the 2^(j/128) table from MPFR
     chk cr2         print 2^(j/128) correctly rounded, j = 0 .. 127 */
#include <mpfr.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t d2u(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static double u2d(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }

/* The table, from MPFR at 300 bits: H_j = 2^(j/128) rounded to nearest, T_j = (2^(j/128) - H_j)/H_j
   rounded to nearest; word 2j = T_j, word 2j+1 = H_j's bits - (j << 45). */
static uint64_t TAB[256], CR2[128];
static void mktable(void) {
    mpfr_t v, h, t;
    mpfr_inits2(300, v, h, t, (mpfr_ptr)0);
    for (int j = 0; j < 128; j++) {
        mpfr_set_si(v, j, MPFR_RNDN); mpfr_div_ui(v, v, 128, MPFR_RNDN); mpfr_exp2(v, v, MPFR_RNDN);
        double H = mpfr_get_d(v, MPFR_RNDN);
        mpfr_set_d(h, H, MPFR_RNDN); mpfr_sub(t, v, h, MPFR_RNDN); mpfr_div(t, t, h, MPFR_RNDN);
        TAB[2 * j] = d2u(mpfr_get_d(t, MPFR_RNDN));
        TAB[2 * j + 1] = d2u(H) - ((uint64_t)j << 45);
        CR2[j] = d2u(H);
    }
    mpfr_clears(v, h, t, (mpfr_ptr)0);
}

/* The design in C (Arm optimized-routines math/exp.c, exp2.c; glibc's e_exp.c / e_exp2.c), with no FMA
   (built with -ffp-contract=off) and no TOINT intrinsics: the bits lib/math.cyr must give. */
static double special(double tmp, uint64_t sbits, uint64_t ki, int ub) {
    double scale, y;
    if ((ki & 0x80000000) == 0) {
        sbits -= (uint64_t)ub << 52; scale = u2d(sbits);
        return u2d((uint64_t)(ub + 1023) << 52) * (scale + scale * tmp);
    }
    sbits += 1022ull << 52; scale = u2d(sbits);
    y = scale + scale * tmp;
    if (y < 1.0) {
        double hi, lo;
        lo = scale - y + scale * tmp;
        hi = 1.0 + y;
        lo = 1.0 - hi + y + lo;
        y = (hi + lo) - 1.0;
    }
    return 0x1p-1022 * y;
}
static uint64_t port_exp(uint64_t xb) {
    double x = u2d(xb);
    uint32_t top = (xb >> 52) & 0x7ff;
    int slow = 0;
    if (top < 0x3c9) return d2u(1.0 + x);
    if (top >= 0x408) {
        if (top >= 0x409) {
            if (xb == 0xFFF0000000000000ull) return 0;
            if (top == 0x7ff) return d2u(1.0 + x);
            return (xb >> 63) ? 0 : 0x7FF0000000000000ull;
        }
        slow = 1;
    }
    double kd = u2d(0x40671547652B82FEull) * x + u2d(0x4338000000000000ull);
    uint64_t ki = d2u(kd);
    kd -= u2d(0x4338000000000000ull);
    double r = x + kd * u2d(0xBF762E42FEFA0000ull) + kd * u2d(0xBD0CF79ABC9E3B3Aull);
    uint64_t j = 2 * (ki % 128), sbits = TAB[j + 1] + (ki << 45);
    double r2 = r * r;
    double tmp = u2d(TAB[j]) + r + r2 * (u2d(0x3FDFFFFFFFFFFDBDull) + r * u2d(0x3FC555555555543Cull))
               + r2 * r2 * (u2d(0x3FA55555CF172B91ull) + r * u2d(0x3F81111167A4D017ull));
    if (slow) return d2u(special(tmp, sbits, ki, 1009));
    return d2u(u2d(sbits) + u2d(sbits) * tmp);
}
static uint64_t port_exp2(uint64_t xb) {
    double x = u2d(xb);
    uint32_t top = (xb >> 52) & 0x7ff;
    uint64_t ax = xb & 0x7FFFFFFFFFFFFFFFull;
    int slow = 0;
    if (top < 0x3c9) return d2u(1.0 + x);
    if (top >= 0x408) {
        if (top >= 0x409) {
            if (xb == 0xFFF0000000000000ull) return 0;
            if (top == 0x7ff) return d2u(1.0 + x);
            if (!(xb >> 63)) return 0x7FF0000000000000ull;
            if (ax >= d2u(1075.0)) return 0;
        }
        if (ax > d2u(928.0)) slow = 1;
    }
    double kd = x + u2d(0x42C8000000000000ull);
    uint64_t ki = d2u(kd);
    kd -= u2d(0x42C8000000000000ull);
    double r = x - kd;
    uint64_t j = 2 * (ki % 128), sbits = TAB[j + 1] + (ki << 45);
    double r2 = r * r;
    double tmp = u2d(TAB[j]) + r * u2d(0x3FE62E42FEFA39EFull)
               + r2 * (u2d(0x3FCEBFBDFF82C424ull) + r * u2d(0x3FAC6B08D70CF4B5ull))
               + r2 * r2 * (u2d(0x3F83B2ABD24650CCull) + r * u2d(0x3F55D7E09B4E3A84ull));
    if (slow) return d2u(special(tmp, sbits, ki, 1));
    return d2u(u2d(sbits) + u2d(sbits) * tmp);
}

/* exp / exp2 correctly rounded: MPFR at 53 bits in binary64's exponent range, subnormalized. */
static mpfr_t mx, my;
static uint64_t cr(int op, uint64_t xb) {
    mpfr_set_d(mx, u2d(xb), MPFR_RNDN);
    int t = op == 1 ? mpfr_exp(my, mx, MPFR_RNDN) : mpfr_exp2(my, mx, MPFR_RNDN);
    mpfr_subnormalize(my, t, MPFR_RNDN);
    return d2u(mpfr_get_d(my, MPFR_RNDN));
}
static int isnan64(uint64_t b) { return (b & 0x7FFFFFFFFFFFFFFFull) > 0x7FF0000000000000ull; }
static int isfin64(uint64_t b) { return (b & 0x7FF0000000000000ull) != 0x7FF0000000000000ull; }
static int64_t ord(uint64_t b) { return (b >> 63) ? -(int64_t)(b & 0x7FFFFFFFFFFFFFFFull) : (int64_t)b; }

/* The generator the driver and the crossos row share: xorshift64, x = lo + span·(u·2^-52) for a
   52-bit u. One generator per class, seeded from SEED[c]. */
static const uint64_t SEED[4] = { 0x2545F4914F6CDD1Dull, 0x9E3779B97F4A7C15ull, 0xD1B54A32D192ED03ull, 0x8CB92BA72F3D8DD7ull };
static const double LO[4] = { -708.25, -745.125, -1022.0, -1075.0 };
static const double SPAN[4] = { 1418.0, 36.625, 2046.0, 53.0 };
static uint64_t S[4];
static uint64_t next_x(int c) {
    uint64_t s = S[c];
    s ^= s << 13; s ^= s >> 7; s ^= s << 17;
    S[c] = s;
    double u = (double)(int64_t)(s >> 12) * 0x1p-52;
    return d2u(LO[c] + SPAN[c] * u);
}

static long bad = 0;
static void report(const char *what, const char *line) {
    if (bad < 8) printf("  MISMATCH %s: %s", what, line);
    bad++;
}
static const char *NAME[4] = { "exp, normal results", "exp, subnormal results", "exp2, normal results", "exp2, subnormal results" };

static int check(long floor, int port) {
    char line[256];
    long n[4] = { 0 }, mis[4] = { 0 }, ns = 0, nl = 0, end = -1;
    int64_t maxu = 0;
    for (int c = 0; c < 4; c++) S[c] = SEED[c];
    while (fgets(line, sizeof line, stdin)) {
        nl++;
        if (line[0] == 'C' || line[0] == 'S') {
            unsigned int c;
            uint64_t x, got;
            if (sscanf(line + 2, "%u %16lx %16lx", &c, &x, &got) != 3) { report("unparsable", line); continue; }
            int op;
            if (line[0] == 'C') {
                if (c > 3) { report("no such class", line); continue; }
                if (x != next_x(c)) { report("an argument the generator did not produce", line); continue; }
                op = c < 2 ? 1 : 2;
            } else {
                if (c != 1 && c != 2) { report("no such op", line); continue; }
                op = c;
                ns++;
            }
            uint64_t want = op == 1 ? port_exp(x) : port_exp2(x);
            if (port && got != want) report(op == 1 ? "not the design's exp bits" : "not the design's exp2 bits", line);
            uint64_t w = cr(op, x);
            if (isnan64(w) || isnan64(got)) {
                if (!(isnan64(w) && isnan64(got))) report("a NaN where MPFR has none, or none where it has one", line);
            } else if (!isfin64(w) || !isfin64(got) || w == 0 || got == 0) {
                if (w != got) report("an infinity or zero that is not MPFR's", line);
            } else {
                int64_t u = ord(got) - ord(w);
                if (u < 0) u = -u;
                if (u > maxu) maxu = u;
                if (u > 1) report("more than 1 ulp from the correctly rounded value", line);
                if (u != 0 && line[0] == 'C') mis[c]++;
            }
            if (line[0] == 'C') n[c]++;
        } else if (line[0] == 'E') {
            end = atol(line + 2);
        } else {
            report("unknown line", line);
        }
    }
    int over = 0;
    for (int c = 0; c < 4; c++) {
        /* ceilings: 0.2 % of normal results, 0.01 % of subnormal ones */
        long ceil = (c == 0 || c == 2) ? n[c] / 500 : n[c] / 10000;
        printf("  %-24s %7ld arguments, %4ld misrounded (%.4f %%, ceiling %ld)\n", NAME[c], n[c], mis[c],
               n[c] ? 100.0 * mis[c] / n[c] : 0.0, ceil);
        if (mis[c] > ceil) { printf("  FAIL: %s misrounds %ld, over the ceiling %ld\n", NAME[c], mis[c], ceil); over = 1; }
    }
    printf("  %ld edge results; the largest error %ld ulp; MPFR %s; %ld mismatch(es)\n", ns, (long)maxu, mpfr_get_version(), bad);
    if (end != nl - 1) { printf("  FAIL: the driver's end line is missing or wrong (E %ld after %ld lines)\n", end, nl - 1); return 1; }
    for (int c = 0; c < 4; c++)
        if (n[c] < floor) { printf("  FAIL: %s: %ld arguments, below the floor %ld\n", NAME[c], n[c], floor); return 1; }
    return (bad == 0 && !over) ? 0 : 1;
}

int main(int argc, char **argv) {
    mpfr_set_emin(-1073);
    mpfr_set_emax(1024);
    mpfr_init2(mx, 53);
    mpfr_init2(my, 53);
    mktable();
    if (argc >= 3 && strcmp(argv[1], "check") == 0) return check(atol(argv[2]), !(argc >= 4 && strcmp(argv[3], "noport") == 0));
    if (argc >= 2 && strcmp(argv[1], "hash") == 0) {
        for (int c = 0; c < 4; c++) {
            uint64_t h = 0xCBF29CE484222325ull;
            S[c] = SEED[c];
            for (long i = 0; i < 100000; i++) {
                uint64_t x = next_x(c);
                h = (h ^ (c < 2 ? port_exp(x) : port_exp2(x))) * 0x100000001B3ull;
            }
            printf("hash %d %016lx\n", c, h);
        }
        return 0;
    }
    if (argc >= 3 && strcmp(argv[1], "stream") == 0) {
        long n = atol(argv[2]);
        S[0] = SEED[0];
        for (long i = 0; i < n; i++) { uint64_t x = next_x(0); printf("C 0 %016lx %016lx\n", x, port_exp(x)); }
        printf("E %ld\n", n);
        return 0;
    }
    if (argc >= 2 && strcmp(argv[1], "table") == 0) {
        for (int i = 0; i < 256; i++) printf("0x%016lX\n", TAB[i]);
        return 0;
    }
    if (argc >= 2 && strcmp(argv[1], "cr2") == 0) {
        for (int i = 0; i < 128; i++) printf("0x%016lX\n", CR2[i]);
        return 0;
    }
    fprintf(stderr, "usage: chk check <floor> [noport] | chk hash | chk stream <n> | chk table | chk cr2\n");
    return 2;
}
EOF
crc=0
"$HOSTCC" -O2 -fno-fast-math -ffp-contract=off -o "$T/chk" "$T/chk.c" -lmpfr -lgmp -lm > "$T/chk.err" 2>&1 || crc=$?
if [ "$crc" != 0 ]; then
    printf 'int main(void) { return 0; }\n' > "$T/cc0.c"
    if ! "$HOSTCC" -o "$T/cc0" "$T/cc0.c" > /dev/null 2>&1; then
        echo "  SKIP (named): exp_polyfill_mpfr_oracle — $HOSTCC cannot build a C program here (no working C toolchain)"
        exit 77
    fi
    printf '#include <mpfr.h>\nint main(void) { mpfr_t x; mpfr_init2(x, 53); return 0; }\n' > "$T/mp0.c"
    if ! "$HOSTCC" -o "$T/mp0" "$T/mp0.c" -lmpfr -lgmp > /dev/null 2>&1; then
        echo "  SKIP (named): exp_polyfill_mpfr_oracle — no MPFR here ($HOSTCC finds no <mpfr.h> or cannot link -lmpfr -lgmp)"
        exit 77
    fi
    echo "FAIL: exp_polyfill_mpfr_oracle: the C oracle did not build with $HOSTCC"
    sed -n '1,5s/^/    /p' "$T/chk.err"
    exit 1
fi

cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/math.cyr"

var _ob[8192];
var _on = 0;
var _HX = "0123456789abcdef";

fn _flush(): i64 {
    var p = 0;
    while (p < _on) {
        var w = syscall(SYS_WRITE, 1, &_ob + p, _on - p);
        if (w <= 0) { syscall(SYS_EXIT, 3); }
        p = p + w;
    }
    _on = 0;
    return 0;
}
fn _hex(v, nd): i64 {
    var i = nd - 1;
    var p = &_ob + _on;
    while (i >= 0) {
        store8(p + i, load8(_HX + (v & 15)));
        v = v >> 4;
        i = i - 1;
    }
    _on = _on + nd;
    return 0;
}
fn _ch(c): i64 {
    store8(&_ob + _on, c);
    _on = _on + 1;
    return 0;
}
fn _line(tag, c, x, y): i64 {
    if (_on > 65000) { _flush(); }
    _ch(tag); _ch(32); _ch(48 + c); _ch(32); _hex(x, 16); _ch(32); _hex(y, 16); _ch(10);
    return 0;
}

# The generator tests/tcyr/crossos/f64_log_exp_polyfill.tcyr shares: xorshift64 per class, x = lo +
# span·(u·2^-52) for a 52-bit u.
var _xs = 0;
var _SEED: i64[4] = { 0x2545F4914F6CDD1D, 0x9E3779B97F4A7C15, 0xD1B54A32D192ED03, 0x8CB92BA72F3D8DD7 };
var _LO: i64[4] = { 0xC086220000000000, 0xC087490000000000, 0xC08FF00000000000, 0xC090CC0000000000 };
var _SPAN: i64[4] = { 0x4096280000000000, 0x4042500000000000, 0x409FF80000000000, 0x404A800000000000 };
fn _xs_arg(lo, span): i64 {
    var s = _xs;
    s = s ^ (s << 13);
    s = s ^ (s >> 7);
    s = s ^ (s << 17);
    _xs = s;
    return f64_add(lo, f64_mul(span, f64_mul(f64_from(s >> 12), 0x3CB0000000000000)));
}

# The edge arguments: exp's and exp2's range-check boundaries and slow-path thresholds, each ± 1 ulp.
var _EDGE: i64[23] = {
    0x3C90000000000000, 0x3C9FFFFFFFFFFFFF, 0x4080000000000000, 0x407FFFFFFFFFFFFF, 0x4090000000000000,
    0x408FFFFFFFFFFFFF, 0x408D000000000000, 0x408D000000000001, 0x40862E42FEFA39EF, 0x40862E42FEFA39F0,
    0x40862E42FEFA39EE, 0x4086232BDD7ABCD2, 0x4087490000000000, 0x40874910D52D3051, 0x40874910D52D3052,
    0x4090CC0000000000, 0x4090CBFFFFFFFFFF, 0x4090C80000000000, 0x408FF00000000000, 0x7FEFFFFFFFFFFFFF,
    0x3FF0000000000000, 0x0000000000000001, 0x0010000000000000
};
var _SPECIAL: i64[4] = { 0x7FF0000000000000, 0x7FF8000000000000, 0x7FF0000000000001, 0 };

fn _edge(x): i64 {
    _line(83, 1, x, _f64_exp_polyfill(x));
    _line(83, 2, x, _f64_exp2_polyfill(x));
    return 0;
}

fn main(): i64 {
    var lines = 0;
    var c = 0;
    while (c < 4) {
        _xs = _SEED[c];
        var i = 0;
        while (i < 200000) {
            var x = _xs_arg(_LO[c], _SPAN[c]);
            if (c < 2) { _line(67, c, x, _f64_exp_polyfill(x)); } else { _line(67, c, x, _f64_exp2_polyfill(x)); }
            i = i + 1;
        }
        lines = lines + 200000;
        c = c + 1;
    }
    var e = 0;
    while (e < 23) {
        _edge(_EDGE[e]);
        _edge(_EDGE[e] | 0x8000000000000000);
        e = e + 1;
    }
    e = 0;
    while (e < 4) {
        _edge(_SPECIAL[e]);
        _edge(_SPECIAL[e] | 0x8000000000000000);
        e = e + 1;
    }
    lines = lines + 23 * 4 + 4 * 4;
    _flush();
    # the end line carries the count of lines before it, so a cut stream is caught
    var dg[24];
    var k = 0;
    while (lines > 0 || k == 0) { store8(&dg + k, 48 + lines % 10); lines = lines / 10; k = k + 1; }
    _ch(69); _ch(32);
    while (k > 0) { k = k - 1; _ch(load8(&dg + k)); }
    _ch(10);
    _flush();
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF

# ── axis 1 — 8·10^5 seeded arguments and 54 edge arguments against MPFR and the C port ──────────────
brc=0
"$CC" < "$T/drv.cyr" > "$T/drv" 2> "$T/drv.err" || brc=$?
if [ "$brc" != 0 ] || [ ! -s "$T/drv" ]; then
    echo "FAIL: exp_polyfill_mpfr_oracle: the driver did not compile (rc $brc)"
    grep '^error' "$T/drv.err" | sed -n '1,3s/^/    /p'
    exit 1
fi
chmod +x "$T/drv"
drc=0
"$T/drv" > "$T/drv.all" || drc=$?
[ "$drc" = 0 ] || _fail "axis 1: the driver exited $drc"
orc=0
"$T/chk" check 200000 < "$T/drv.all" > "$T/chk.out" 2>&1 || orc=$?
cat "$T/chk.out"
[ "$orc" = 0 ] || _fail "axis 1: the polyfills are not the design's bits, or misround past a ceiling (checker rc $orc)"

# ── axis 2 — lib/math.cyr's table is MPFR's ──────────────────────────────────────────────────────────
"$T/chk" table > "$T/table.mpfr" || _fail "axis 2: the checker could not print the table"
sed -n '/^var _F64_EXP_T: i64\[256\] = {/,/^};/p' lib/math.cyr | grep -o '0x[0-9A-Fa-f]*' | tr 'a-f' 'A-F' > "$T/table.tree"
nt=$(wc -l < "$T/table.tree")
if [ "$nt" -eq 256 ] && cmp -s "$T/table.tree" "$T/table.mpfr"; then
    echo "  axis 2: lib/math.cyr's _F64_EXP_T = MPFR's 256 words"
else
    _fail "axis 2: lib/math.cyr's _F64_EXP_T ($nt words) is not MPFR's table"
    diff "$T/table.tree" "$T/table.mpfr" | sed -n '1,6s/^/    /p'
fi

# ── axis 3 — the crossos row's 2^(j/128) values and pinned hashes ───────────────────────────────────
TC=tests/tcyr/crossos/f64_log_exp_polyfill.tcyr
"$T/chk" cr2 > "$T/cr2.mpfr" || _fail "axis 3: the checker could not print 2^(j/128)"
sed -n '/^var _CR2: i64\[128\] = {/,/^};/p' "$TC" | grep -o '0x[0-9A-Fa-f]*' | tr 'a-f' 'A-F' > "$T/cr2.tree"
nc=$(wc -l < "$T/cr2.tree")
if [ "$nc" -eq 128 ] && cmp -s "$T/cr2.tree" "$T/cr2.mpfr"; then
    echo "  axis 3: $TC's 128 values of 2^(j/128) = MPFR's"
else
    _fail "axis 3: $TC's _CR2 ($nc words) is not 2^(j/128) correctly rounded"
fi
"$T/chk" hash > "$T/hash.port" || _fail "axis 3: the checker could not compute the hashes"
for _c in 0 1 2 3; do
    want=$(sed -n "s/^hash $_c //p" "$T/hash.port")
    got=$(sed -n "s/.*assert_eq(_exp_hash($_c), 0x\([0-9A-Fa-f]*\),.*/\1/p" "$TC" | tr 'A-F' 'a-f')
    if [ -n "$want" ] && [ "$got" = "$want" ]; then
        echo "  axis 3: $TC's class-$_c hash 0x$got = the C port's"
    else
        _fail "axis 3: $TC pins the class-$_c hash 0x${got:-<none>}, the C port's is 0x${want:-<none>}"
    fi
done

# ── axis 4 — anti-vacuous: the checker refuses what it must ───────────────────────────────────────────
_oracle() {  # $1 = expected rc (0 or 1), $2 = label, $3 = floor, $4 = port|noport; stdin = the stream
    _r=0
    "$T/chk" check "$3" "$4" > "$T/a4.out" 2>&1 || _r=$?
    if [ "$1" = 0 ] && [ "$_r" != 0 ]; then _fail "axis 4: the checker refused $2 (rc $_r)"; fi
    if [ "$1" = 1 ] && [ "$_r" != 1 ]; then _fail "axis 4: the checker accepted $2 (rc $_r)"; fi
    return 0
}
# _flip <hex digit map> — every 250th line's last hex digit through the map (lines 250, 500, ...)
_flip() {
    awk -v from="$1" -v to="$2" '{
        if (NR % 250 == 0) { d = substr($4, 16, 1); i = index(from, d); $4 = substr($4, 1, 15) substr(to, i, 1) }
        print }'
}
# class 0's first 50,000 arguments with the C port's results — not the driver's, so axis 4 judges the
# checker alone
"$T/chk" stream 50000 > "$T/a4.all" || _fail "axis 4: the checker could not print the port's stream"
sed -n '1,50000p' "$T/a4.all" > "$T/a4.c0"
sed -n '50001p' "$T/a4.all" > "$T/a4.end"
G0=$(sed -n '1p' "$T/a4.c0")
cat "$T/a4.c0" "$T/a4.end" | _oracle 0 "class 0's first 50,000 results" 0 port
cat "$T/a4.c0" "$T/a4.end" | _oracle 0 "class 0's first 50,000 results (no port check)" 0 noport
_flip 0123456789abcdef 1032547698badcfe < "$T/a4.c0" | cat - "$T/a4.end" | _oracle 1 "200 results 1 ulp off the port's" 0 port
_flip 0123456789abcdef 1032547698badcfe < "$T/a4.c0" | cat - "$T/a4.end" | _oracle 1 "200 more of 50,000 misrounded by 1 ulp (over the 0.2 % ceiling)" 0 noport
_flip 0123456789abcdef 23016745ab89efcd < "$T/a4.c0" | cat - "$T/a4.end" | _oracle 1 "results 2 ulp off (no port check)" 0 noport
printf 'S 1 3ff0000000000000 4005bf0a8b14576a\nE 1\n' | _oracle 1 "fdlibm's exp(1), 1 ulp high" 0 port
printf 'S 1 3ff0000000000000 4005bf0a8b145769\nE 1\n' | _oracle 0 "the design's exp(1)" 0 port
printf 'C 0 3ff0000000000000 4005bf0a8b145769\nE 1\n' | _oracle 1 "an argument the generator did not produce" 0 port
printf '%s\n' "$G0" | _oracle 1 "a stream without its end line" 0 port
printf '%s\nE 1\n' "$G0" | _oracle 1 "a stream below the floor" 1 port

if [ "$FAILS" -ne 0 ]; then
    echo "exp_polyfill_mpfr_oracle: $FAILS FAILURE(S)"
    exit 1
fi
echo "exp_polyfill_mpfr_oracle: _f64_exp_polyfill / _f64_exp2_polyfill = the design bit for bit, within 1 ulp and under the misround ceilings (axes 1-4)"
exit 0
