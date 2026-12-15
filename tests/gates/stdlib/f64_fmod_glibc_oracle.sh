#!/bin/sh
# tests/gates/stdlib/f64_fmod_glibc_oracle.sh — 6.7.21 (the user's D2: the exact f64_fmod / f64_rem_euclid
# proposal, docs/development/proposals/archived/2026-12-02-exact-f64-fmod-and-rem-euclid.md).
#
# lib/math.cyr's f64_fmod / f64_rem_euclid / f32_fmod / f32_rem_euclid answer what glibc's fmod / fmodf
# and Rust's rem_euclid rule answer, BIT FOR BIT, NaN payloads included. Every expected value comes from
# glibc, through a C oracle built here; nothing is compared with the code under test.
#   axis 1  a cyrius driver prints 10^6 binary64 pairs (any bits with specials mixed in; an exponent gap
#           of -16 .. 112; wraps against 24, 360, 2π, 0.1, 86,400, 0.001, 720 and 12; a subnormal y; within
#           2 ulps of an exact multiple) and 250,000 binary32 pairs (any bits, a gap, near multiples of
#           1, 24, 360, 0.1, 2π and 86,400, a subnormal y), each with the two results; the oracle
#           recomputes all four with glibc (fmod through a volatile pointer, so no compiler inlines its
#           own; rem_euclid as r < 0 ? r + |y| : r in the operand's precision) and fails on any
#           difference, on a count below the floor, or on a cut stream (the driver's end line counts
#           the lines before it).
#   axis 2  tests/data/f64_fmod_grid.txt — the 48 x 48 binary64 and 32 x 32 binary32 special grid
#           tests/tcyr/crossos/f64_fmod.tcyr checks on every target — equals the rows the oracle
#           derives from glibc now (`chk grid`).
#   axis 3  the two determinism hashes pinned in tests/tcyr/crossos/f64_fmod.tcyr equal the oracle's
#           over the same xorshift pairs (`chk hash`).
#   axis 4  ANTI-VACUOUS: the oracle fails the inline trunc form's answer (fmod(1, 0.1) = 0), an
#           unquieted NaN, a stream without its end line and a count below the floor, and passes a
#           right row.
# The NaN bits pinned (0xFFF8000000000000 for the invalid cases, an operand's NaN quieted) are x86-64
# glibc's: on another host axis 1 compares a NaN result only as a NaN, and axes 2 and 3 SKIP by name
# (exit 77). No C compiler, or no glibc: SKIP by name (exit 77).
#
# MUTATION PROOF (6.7.21, each one alone in lib/math.cyr): the `%` step taking eleven binades
# (r << 11 wraps negative), x's NaN returned unquieted, the subnormal clamp (`if (s >= ey)`)
# dropped, rem_euclid adding y instead of |y|, |x| = |y| answering +0 whatever x's sign,
# f32_fmod's NaN without its quiet bit, its invalid NaN as 0x7FC00000, and f32_rem_euclid's sum
# chopped (not rounded) to binary32 -> each RED here, in tests/tcyr/crossos/f64_fmod.tcyr and in
# fuzz/f64_fmod.fcyr.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: f64_fmod_glibc_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: f64_fmod_glibc_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: f64_fmod_glibc_oracle: no compiler at $CC"; exit 1; }

FAILS=0
SKIPS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
_skip() { echo "  SKIP (named): $1"; SKIPS=$((SKIPS + 1)); }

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
    echo "  SKIP (named): f64_fmod_glibc_oracle — no C compiler (cc, gcc or clang on PATH, /usr/lib/llvm*/bin/clang)"
    exit 77
fi

cat > "$T/chk.c" <<'EOF'
/* The glibc oracle for lib/math.cyr's f64_fmod / f64_rem_euclid / f32_fmod / f32_rem_euclid:
   glibc's fmod / fmodf, called through a volatile pointer so no compiler inlines its own, and
   Rust's rem_euclid rule (r = x % y; r < 0 ? r + |y| : r) in the operand's own precision.
     chk check <d-floor> <f-floor> nanbits|nanclass   compare the driver's lines on stdin:
         D <x> <y> <fmod> <rem_euclid>   (f64 bits, 16 hex digits)
         F <x> <y> <fmod> <rem_euclid>   (f32 bits, 8 hex digits)
         E <the count of lines before it>
       nanbits compares a NaN result bit for bit (x86-64 glibc's bits), nanclass only that it is one.
     chk grid   print tests/data/f64_fmod_grid.txt's rows (48 x 48 f64, 32 x 32 f32)
     chk hash   print the determinism row's two hashes (tests/tcyr/crossos/f64_fmod.tcyr) */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <gnu/libc-version.h>

static double (*volatile pfmod)(double, double) = fmod;
static float (*volatile pfmodf)(float, float) = fmodf;

static uint64_t d2u(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static double u2d(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }
static uint32_t f2u(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float u2f(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }

static uint64_t rem64(uint64_t x, uint64_t y) {
    double r = pfmod(u2d(x), u2d(y));
    return d2u(r < 0.0 ? r + fabs(u2d(y)) : r);
}
static uint32_t rem32(uint32_t x, uint32_t y) {
    float r = pfmodf(u2f(x), u2f(y));
    return f2u(r < 0.0f ? r + fabsf(u2f(y)) : r);
}
static uint64_t fmod64(uint64_t x, uint64_t y) { return d2u(pfmod(u2d(x), u2d(y))); }
static uint32_t fmod32(uint32_t x, uint32_t y) { return f2u(pfmodf(u2f(x), u2f(y))); }

static int nanbits = 1;
static long bad = 0;
static int same64(uint64_t got, uint64_t want) {
    return got == want || (!nanbits && isnan(u2d(got)) && isnan(u2d(want)));
}
static int same32(uint32_t got, uint32_t want) {
    return got == want || (!nanbits && isnan(u2f(got)) && isnan(u2f(want)));
}
static void report(const char *what, const char *line) {
    if (bad < 8) printf("  MISMATCH %s (want glibc's): %s", what, line);
    bad++;
}

static int check(long dfloor, long ffloor) {
    char line[256];
    long nd = 0, nf = 0, nl = 0, end = -1, dnan = 0, fnan = 0, edge = 0;
    while (fgets(line, sizeof line, stdin)) {
        nl++;
        if (line[0] == 'D') {
            uint64_t x, y, gf, gr;
            if (sscanf(line + 2, "%16lx %16lx %16lx %16lx", &x, &y, &gf, &gr) != 4) { report("unparsable", line); continue; }
            if (!same64(gf, fmod64(x, y))) report("f64_fmod", line);
            if (!same64(gr, rem64(x, y))) report("f64_rem_euclid", line);
            if (isnan(u2d(fmod64(x, y)))) dnan++;
            if (isfinite(u2d(y)) && u2d(rem64(x, y)) == fabs(u2d(y))) edge++;
            nd++;
        } else if (line[0] == 'F') {
            unsigned int x, y, gf, gr;
            if (sscanf(line + 2, "%8x %8x %8x %8x", &x, &y, &gf, &gr) != 4) { report("unparsable", line); continue; }
            if (!same32(gf, fmod32(x, y))) report("f32_fmod", line);
            if (!same32(gr, rem32(x, y))) report("f32_rem_euclid", line);
            if (isnan(u2f(fmod32(x, y)))) fnan++;
            nf++;
        } else if (line[0] == 'E') {
            end = atol(line + 2);
        } else {
            report("unknown line", line);
        }
    }
    printf("  glibc %s: %ld f64 pairs (%ld NaN results, %ld where rem_euclid rounds up to a finite |y|), "
           "%ld f32 pairs (%ld NaN), %ld mismatch(es)\n", gnu_get_libc_version(), nd, dnan, edge, nf, fnan, bad);
    if (end != nl - 1) { printf("  FAIL: the driver's end line is missing or wrong (E %ld after %ld lines)\n", end, nl - 1); return 1; }
    if (nd < dfloor || nf < ffloor) { printf("  FAIL: %ld f64 / %ld f32 pairs, below the floor %ld / %ld\n", nd, nf, dfloor, ffloor); return 1; }
    return bad == 0 ? 0 : 1;
}

static const uint64_t G64[24] = {
    0, 1, 3, 0x000FFFFFFFFFFFFFull, 0x0010000000000000ull, 0x001FFFFFFFFFFFFFull, 0x0020000000000000ull,
    0x3CA0000000000000ull, 0x3FB999999999999Aull, 0x3FF0000000000000ull, 0x3FF8000000000000ull,
    0x4000000000000000ull, 0x4008000000000000ull, 0x4038000000000000ull, 0x4076800000000000ull,
    0x401921FB54442D18ull, 0x40F5180000000000ull, 0x4376345785D8A000ull, 0x7FDFFFFFFFFFFFFFull,
    0x7FE0000000000000ull, 0x7FEFFFFFFFFFFFFFull, 0x7FF0000000000000ull, 0x7FF8000000001234ull,
    0x7FF0000000000001ull
};
static const uint32_t G32[16] = {
    0, 1, 3, 0x007FFFFF, 0x00800000, 0x33800000, 0x3DCCCCCD, 0x3F800000, 0x40400000, 0x41C00000,
    0x43B40000, 0x40C90FDB, 0x7F7FFFFF, 0x7F800000, 0x7FC01234, 0x7F800001
};
static int grid(void) {
    for (int i = 0; i < 48; i++) for (int j = 0; j < 48; j++) {
        uint64_t x = G64[i >> 1] | ((uint64_t)(i & 1) << 63), y = G64[j >> 1] | ((uint64_t)(j & 1) << 63);
        printf("D %016lx %016lx %016lx %016lx\n", x, y, fmod64(x, y), rem64(x, y));
    }
    for (int i = 0; i < 32; i++) for (int j = 0; j < 32; j++) {
        uint32_t x = G32[i >> 1] | ((uint32_t)(i & 1) << 31), y = G32[j >> 1] | ((uint32_t)(j & 1) << 31);
        printf("F %08x %08x %08x %08x\n", x, y, fmod32(x, y), rem32(x, y));
    }
    return 0;
}

/* The determinism row: xorshift64 pairs in four classes each, the results folded FNV-style.
   The order of the generator's calls is part of the row: one call per statement. */
static uint64_t S;
static uint64_t rnd(void) { S ^= S << 13; S ^= S >> 7; S ^= S << 17; return S; }
static uint64_t below(uint64_t k) { return (rnd() >> 1) % k; }
static uint64_t H;
static void fold(uint64_t v) { H = (H ^ v) * 0x100000001B3ull; }
static const uint64_t W64[4] = { 0x4038000000000000ull, 0x4076800000000000ull, 0x401921FB54442D18ull, 0x3FB999999999999Aull };
static const uint32_t W32[4] = { 0x3F800000, 0x41C00000, 0x43B40000, 0x3DCCCCCD };
static int hash(void) {
    S = 0x2545F4914F6CDD1Dull; H = 0xCBF29CE484222325ull;
    for (long i = 0; i < 100000; i++) {
        uint64_t x, y, m, sg, ex, ey;
        int c = i % 4;
        if (c == 0) { x = rnd(); y = rnd(); }
        if (c == 1) {
            ey = 1 + below(1900); ex = ey + below(64);
            m = rnd(); sg = rnd() & 0x8000000000000000ull; x = sg | (ex << 52) | (m & 0x000FFFFFFFFFFFFFull);
            m = rnd(); sg = rnd() & 0x8000000000000000ull; y = sg | (ey << 52) | (m & 0x000FFFFFFFFFFFFFull);
        }
        if (c == 2) {
            m = rnd(); sg = rnd() & 0x8000000000000000ull; y = sg | (m & 0x000FFFFFFFFFFFFFull);
            x = rnd();
        }
        if (c == 3) {
            y = W64[below(4)]; sg = rnd() & 0x8000000000000000ull; y = y | sg;
            m = below(1ull << 41); x = d2u((double)((int64_t)m - (int64_t)(1ull << 40)) / 1024.0);
        }
        fold(fmod64(x, y)); fold(rem64(x, y));
    }
    printf("f64 %016lx\n", H);
    S = 0x2545F4914F6CDD1Dull; H = 0xCBF29CE484222325ull;
    for (long i = 0; i < 25000; i++) {
        uint32_t x, y;
        uint64_t m, sg, ex, ey;
        int c = i % 4;
        if (c == 0) { x = rnd() & 0xFFFFFFFF; y = rnd() & 0xFFFFFFFF; }
        if (c == 1) {
            ey = 1 + below(220); ex = ey + below(32);
            m = rnd(); sg = rnd() & 0x80000000; x = sg | (ex << 23) | (m & 0x007FFFFF);
            m = rnd(); sg = rnd() & 0x80000000; y = sg | (ey << 23) | (m & 0x007FFFFF);
        }
        if (c == 2) {
            m = rnd(); sg = rnd() & 0x80000000; y = sg | (m & 0x007FFFFF);
            x = rnd() & 0xFFFFFFFF;
        }
        if (c == 3) {
            y = W32[below(4)]; sg = rnd() & 0x80000000; y = y | sg;
            m = below(1ull << 24); x = f2u((float)((double)((int64_t)m - (int64_t)(1ull << 23)) / 64.0));
        }
        fold(fmod32(x, y)); fold(rem32(x, y));
    }
    printf("f32 %016lx\n", H);
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 5 && strcmp(argv[1], "check") == 0) {
        nanbits = strcmp(argv[4], "nanbits") == 0;
        return check(atol(argv[2]), atol(argv[3]));
    }
    if (argc >= 2 && strcmp(argv[1], "grid") == 0) return grid();
    if (argc >= 2 && strcmp(argv[1], "hash") == 0) return hash();
    fprintf(stderr, "usage: chk check <d-floor> <f-floor> nanbits|nanclass | chk grid | chk hash\n");
    return 2;
}
EOF
crc=0
"$HOSTCC" -O2 -fno-fast-math -ffp-contract=off -o "$T/chk" "$T/chk.c" -lm > "$T/chk.err" 2>&1 || crc=$?
if [ "$crc" != 0 ]; then
    printf 'int main(void) { return 0; }\n' > "$T/cc0.c"
    if ! "$HOSTCC" -o "$T/cc0" "$T/cc0.c" > /dev/null 2>&1; then
        echo "  SKIP (named): f64_fmod_glibc_oracle — $HOSTCC cannot build a C program here (no working C toolchain)"
        exit 77
    fi
    if grep -q 'gnu/libc-version.h' "$T/chk.err"; then
        echo "  SKIP (named): f64_fmod_glibc_oracle — no glibc here ($HOSTCC finds no <gnu/libc-version.h>)"
        exit 77
    fi
    echo "FAIL: f64_fmod_glibc_oracle: the C oracle did not build with $HOSTCC"
    sed -n '1,5s/^/    /p' "$T/chk.err"
    exit 1
fi
NANMODE=nanbits
case $(uname -m) in
    x86_64|amd64) ;;
    *) NANMODE=nanclass ;;
esac

cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/math.cyr"

var _ob[8192];
var _on = 0;
var _HX = "0123456789abcdef";
var _rs = 0x9E3779B97F4A7C15;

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
fn _line(tag, x, y, f, r, nd): i64 {
    if (_on > 65000) { _flush(); }
    _ch(tag); _ch(32); _hex(x, nd); _ch(32); _hex(y, nd); _ch(32); _hex(f, nd); _ch(32); _hex(r, nd); _ch(10);
    return 0;
}
fn _rnd(): i64 {
    var s = _rs;
    s = s ^ (s << 13);
    s = s ^ (s >> 7);
    s = s ^ (s << 17);
    _rs = s;
    return s;
}
fn _below(k): i64 { return (_rnd() >> 1) % k; }
fn _sg(): i64 { return _rnd() & 0x8000000000000000; }
fn _mk(e, m): i64 { return _sg() | (e << 52) | (m & 0x000FFFFFFFFFFFFF); }
fn _mk32(e, m): i64 { return (_rnd() & 0x80000000) | (e << 23) | (m & 0x007FFFFF); }

var _SPEC: i64[12] = {
    0, 0x8000000000000000, 0x7FF0000000000000, 0xFFF0000000000000, 0x7FF8000000001234,
    0xFFF4000000000042, 0x7FEFFFFFFFFFFFFF, 1, 0x0010000000000000, 0x3FF0000000000000,
    0x000FFFFFFFFFFFFF, 0x7FF0000000000001
};
var _DIV: i64[8] = {
    0x4038000000000000, 0x4076800000000000, 0x401921FB54442D18, 0x3FB999999999999A,
    0x40F5180000000000, 0x3F50624DD2F1A9FC, 0x4086800000000000, 0x4028000000000000
};
var _SPEC32: i64[10] = {
    0, 0x80000000, 0x7F800000, 0xFF800000, 0x7FC01234, 0xFFA00042, 0x7F7FFFFF, 1, 0x00800000, 0x3F800000
};
var _DIV32: i64[6] = { 0x3F800000, 0x41C00000, 0x43B40000, 0x3DCCCCCD, 0x40C90FDB, 0x47A8C000 };

fn _d(x, y): i64 { return _line(68, x, y, f64_fmod(x, y), f64_rem_euclid(x, y), 16); }
fn _f(x, y): i64 { return _line(70, x, y, f32_fmod(x, y), f32_rem_euclid(x, y), 8); }

fn _f64_pair(cls): i64 {
    var x = 0;
    var y = 0;
    if (cls == 0) {
        x = _rnd();
        y = _rnd();
        if (_below(8) == 0) { x = load64(&_SPEC + _below(12) * 8); }
        if (_below(8) == 0) { y = load64(&_SPEC + _below(12) * 8); }
    }
    if (cls == 1) {
        var ey = 1 + _below(1900);
        var ex = ey + _below(129) - 16;
        if (ex < 0) { ex = 0; }
        if (ex > 2046) { ex = 2046; }
        x = _mk(ex, _rnd());
        y = _mk(ey, _rnd());
    }
    if (cls == 2) {
        y = load64(&_DIV + _below(8) * 8) | _sg();
        var k = _below(10000000000) - 5000000000;
        if (_below(2) == 0) { x = f64_div(f64_from(k), 1000.0); } else { x = f64_from(k / 1000); }
    }
    if (cls == 3) {
        y = _mk(0, _rnd());
        var e3 = _below(2047);
        if (_below(4) == 0) { e3 = 0; }
        x = _mk(e3, _rnd());
    }
    if (cls == 4) {
        y = _mk(900 + _below(200), _rnd());
        var k4 = (_rnd() >> (1 + _below(60))) + 1;
        var b4 = f64_mul(f64_from(k4), y);
        x = (b4 + _below(5) - 2) ^ _sg();
    }
    return _d(x, y);
}

fn _f32_pair(cls): i64 {
    var x = 0;
    var y = 0;
    if (cls == 0) {
        x = _rnd() & 0xFFFFFFFF;
        y = _rnd() & 0xFFFFFFFF;
        if (_below(8) == 0) { x = load64(&_SPEC32 + _below(10) * 8); }
        if (_below(8) == 0) { y = load64(&_SPEC32 + _below(10) * 8); }
    }
    if (cls == 1) {
        var ey = 1 + _below(220);
        var ex = ey + _below(49) - 8;
        if (ex < 0) { ex = 0; }
        if (ex > 254) { ex = 254; }
        x = _mk32(ex, _rnd());
        y = _mk32(ey, _rnd());
    }
    if (cls == 2) {
        y = load64(&_DIV32 + _below(6) * 8) | (_rnd() & 0x80000000);
        var k = _below(1 << 20) + 1;
        var b2 = f32_from(f64_mul(f64_from(k), f32_to(y)));
        x = ((b2 + _below(5) - 2) ^ (_rnd() & 0x80000000)) & 0xFFFFFFFF;
    }
    if (cls == 3) {
        y = _mk32(0, _rnd());
        x = _mk32(_below(255), _rnd());
    }
    return _f(x, y);
}

fn main(): i64 {
    var nd = 1000000;
    var nf = 250000;
    var i = 0;
    while (i < nd) { _f64_pair(i % 5); i = i + 1; }
    i = 0;
    while (i < nf) { _f32_pair(i % 4); i = i + 1; }
    _flush();
    # the end line carries the count of lines before it, so a cut stream is caught
    var n = nd + nf;
    var dg[24];
    var k = 0;
    while (n > 0 || k == 0) { store8(&dg + k, 48 + n % 10); n = n / 10; k = k + 1; }
    _ch(69); _ch(32);
    while (k > 0) { k = k - 1; _ch(load8(&dg + k)); }
    _ch(10);
    _flush();
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF

# ── axis 1 — 10^6 binary64 + 250,000 binary32 pairs against glibc ─────────────────────────────
brc=0
"$CC" < "$T/drv.cyr" > "$T/drv" 2> "$T/drv.err" || brc=$?
if [ "$brc" != 0 ] || [ ! -s "$T/drv" ]; then
    echo "FAIL: f64_fmod_glibc_oracle: the driver did not compile (rc $brc)"
    grep '^error' "$T/drv.err" | sed -n '1,3s/^/    /p'
    exit 1
fi
chmod +x "$T/drv"
orc=0
{ drc=0; "$T/drv" || drc=$?; echo "$drc" > "$T/drv.rc"; } | "$T/chk" check 1000000 250000 "$NANMODE" > "$T/chk.out" 2>&1 || orc=$?
cat "$T/chk.out"
drc=$(cat "$T/drv.rc" 2> /dev/null || echo missing)
[ "$drc" = 0 ] || _fail "axis 1: the driver exited $drc"
[ "$orc" = 0 ] || _fail "axis 1: the results differ from glibc's (oracle rc $orc)"
[ "$NANMODE" = nanbits ] || echo "  note: $(uname -m) host — axis 1 compares a NaN result as a NaN, not its bits (x86-64 glibc's bits are pinned)"

# ── axis 2 — the checked-in special grid is glibc's ─────────────────────────────────────────────
# ── axis 3 — the determinism row's pinned hashes are glibc's ───────────────────────────────────
TC=tests/tcyr/crossos/f64_fmod.tcyr
if [ "$NANMODE" = nanbits ]; then
    grep -v '^#' tests/data/f64_fmod_grid.txt > "$T/grid.tree" || true
    "$T/chk" grid > "$T/grid.glibc" || _fail "axis 2: the oracle could not print the grid"
    ng=$(wc -l < "$T/grid.glibc")
    [ "$ng" -eq 3328 ] || _fail "axis 2: the oracle printed $ng grid rows, not 3,328"
    if cmp -s "$T/grid.tree" "$T/grid.glibc"; then
        echo "  axis 2: tests/data/f64_fmod_grid.txt = glibc's $ng grid rows"
    else
        _fail "axis 2: tests/data/f64_fmod_grid.txt differs from glibc's grid"
        diff "$T/grid.tree" "$T/grid.glibc" | sed -n '1,6s/^/    /p'
    fi
    "$T/chk" hash > "$T/hash.glibc" || _fail "axis 3: the oracle could not compute the hashes"
    for _w in f64 f32; do
        want=$(sed -n "s/^$_w //p" "$T/hash.glibc")
        got=$(sed -n "s/.*assert_eq(_dr_$_w(), 0x\([0-9A-Fa-f]*\),.*/\1/p" "$TC" | tr 'A-F' 'a-f')
        if [ -n "$want" ] && [ "$got" = "$want" ]; then
            echo "  axis 3: $TC's $_w hash 0x$got = glibc's"
        else
            _fail "axis 3: $TC pins the $_w hash 0x${got:-<none>}, glibc's is 0x${want:-<none>}"
        fi
    done
else
    _skip "axes 2 and 3 — tests/data/f64_fmod_grid.txt and the pinned hashes carry x86-64 glibc's NaN bits; this host is $(uname -m)"
fi

# ── axis 4 — anti-vacuous: the oracle refuses what it must ─────────────────────────────────────
_oracle() {  # $1 = expected rc (0 or 1), $2 = label, $3 = nan mode, stdin = the stream
    _r=0
    "$T/chk" check 1 0 "$3" > "$T/a4.out" 2>&1 || _r=$?
    if [ "$1" = 0 ] && [ "$_r" != 0 ]; then _fail "axis 4: the oracle refused $2 (rc $_r)"; fi
    if [ "$1" = 1 ] && [ "$_r" != 1 ]; then _fail "axis 4: the oracle accepted $2 (rc $_r)"; fi
    return 0
}
printf 'D 3ff0000000000000 3fb999999999999a 3fb9999999999996 3fb9999999999996\nE 1\n' | _oracle 0 "the right fmod(1, 0.1)" nanbits
printf 'D 3ff0000000000000 3fb999999999999a 0000000000000000 0000000000000000\nE 1\n' | _oracle 1 "the trunc form's fmod(1, 0.1) = 0" nanbits
printf 'D 7ff0000000000001 3ff0000000000000 7ff0000000000001 7ff0000000000001\nE 1\n' | _oracle 1 "an unquieted NaN (nanbits)" nanbits
printf 'D 7ff0000000000001 3ff0000000000000 7ff0000000000001 7ff0000000000001\nE 1\n' | _oracle 0 "an unquieted NaN as a NaN (nanclass)" nanclass
printf 'F 3f800000 3dcccccd 3dcccccd 3dcccccd\nE 1\n' | _oracle 1 "a wrong f32_fmod(1, 0.1f)" nanbits
printf 'D 3ff0000000000000 3fb999999999999a 3fb9999999999996 3fb9999999999996\n' | _oracle 1 "a stream without its end line" nanbits
printf 'E 0\n' | _oracle 1 "a stream below the floor" nanbits

if [ "$FAILS" -ne 0 ]; then
    echo "f64_fmod_glibc_oracle: $FAILS FAILURE(S)"
    exit 1
fi
if [ "$SKIPS" -ne 0 ]; then
    echo "f64_fmod_glibc_oracle: axis 1 and 4 green, $SKIPS leg(s) SKIPPED (named above)"
    exit 77
fi
echo "f64_fmod_glibc_oracle: f64_fmod / f64_rem_euclid / f32_fmod / f32_rem_euclid = glibc bit for bit (axes 1-4)"
exit 0
