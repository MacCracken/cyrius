#!/bin/sh
# tests/gates/stdlib/f64_rust_surface_oracle.sh — 6.7.21 (issues/archived/2026-11-11-f64-min-max-drop-nan-only-as-first-operand.md,
# item 2 and the pramana / sharira / bodh / bhava asks: Rust's f64 / f32 surface in lib/math.cyr).
#
# lib/math.cyr's f64_is_nan / _is_finite / _is_infinite / _is_normal, f64_fract_trunc, f64_round_ties_away,
# f64_to_{i8,i16,i32,i64,u8,u16,u32,u64}_sat, f64_min / f64_max / f64_copysign / f64_total_cmp / f64_clamp,
# f64_from_u64, u64_add_sat and every f32 form answer what rustc's own f64 / f32 methods and `as` casts answer,
# BIT FOR BIT. Every expected value comes from rustc, through a Rust oracle built here (each input through
# black_box, so rustc computes at run time as a release-built port does); nothing is compared with the code
# under test.
#   axis 1  tests/data/f64_rust_surface_oracle.txt — the 1,379 rows tests/tcyr/crossos/f64_rust_surface.tcyr
#           checks on every target — equals what the oracle derives from rustc now (`oracle table`).
#   axis 2  a cyrius driver prints 10^6 rows computed by lib/math.cyr (any bits with specials mixed in; halves
#           and their neighbours up to 2^40; every integer-type bound and three ulps either side; binades up to
#           2^69; near 2^52 / 2^23; u64s at or above 2^63 with a rounding tie in the low bits, near u64::MAX
#           and 2^53; clamp bounds in order) — 200,000 f64 and 200,000 f32 unary rows, 150,000 f64 and 150,000
#           f32 min / max / copysign / total_cmp pairs, 50,000 clamps of each, 100,000 `u64 as f64` and
#           100,000 saturating adds; the oracle recomputes each row from its inputs and fails on any
#           difference, a count below the floor or a cut stream (the end row counts the rows before it).
#   axis 3  ANTI-VACUOUS: the oracle fails a ties-to-even round(0.5), a non-NaN min of two NaNs, a stream
#           without its end row and one below the floor, and passes a right row.
# min / max of two NaNs: Rust documents only "a NaN" (rustc 1.100 x86_64 returns the first operand; cyrius the
# second, 6.7.21's rule), so the oracle takes any NaN there (the table's `n`). The NaN bits the rest pins
# (fract(inf) = 0xFFF8000000000000, a NaN operand quieted) are x86_64's: on another host axes 1 and 2 SKIP by
# name. No rustc (on PATH or ~/.cargo/bin), or one that cannot build: SKIP by name (exit 77). Honours $CYCC.
#
# MUTATION PROOF (6.7.21, each one alone in lib/math.cyr): f64_round_ties_away answering f64_round (ties to
# even), f64_from_u64 halving without its sticky bit, f64_fract_trunc floor-based, _f64_to_sat without its
# upper clamp, f64_to_u64_sat's 2^63 leg dropped, f32_total_cmp keyed on the unextended 32 bits, u64_add_sat
# testing a signed overflow -> each RED here (axis 2) and in tests/tcyr/crossos/f64_rust_surface.tcyr.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: f64_rust_surface_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: f64_rust_surface_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: f64_rust_surface_oracle: no compiler at $CC"; exit 1; }

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

RUSTC=""
if command -v rustc > /dev/null 2>&1; then RUSTC=rustc
elif [ -x "${HOME:-/nonexistent}/.cargo/bin/rustc" ]; then RUSTC="$HOME/.cargo/bin/rustc"
fi
if [ -z "$RUSTC" ]; then
    echo "  SKIP (named): f64_rust_surface_oracle — no rustc (on PATH or ~/.cargo/bin)"
    exit 77
fi
case $(uname -m) in
    x86_64|amd64) ;;
    *) echo "  SKIP (named): f64_rust_surface_oracle — the pinned NaN bits are x86_64 rustc's; this host is $(uname -m)"
       exit 77 ;;
esac

cat > "$T/oracle.rs" <<'EOF'
// The Rust oracle for lib/math.cyr's Rust f64 / f32 surface (CHANGELOG [6.7.21]).
//   oracle table          print tests/data/f64_rust_surface_oracle.txt's rows
//   oracle check <floor>  read driver rows on stdin, recompute each from its inputs, fail on
//                         any difference, on fewer than <floor> rows, or on a cut stream
// Every value passes through black_box, so rustc computes each answer at run time, as a
// release-built port does, never in its constant folder.
use std::hint::black_box as bb;
use std::io::{self, BufRead, Write};

fn b(v: bool) -> u64 { v as u64 }
fn ord(o: std::cmp::Ordering) -> u64 { (o as i64) as u64 }

fn row_d(x: u64) -> String {
    let f = bb(f64::from_bits(x));
    format!("D {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x}", x,
        b(f.is_nan()), b(f.is_finite()), b(f.is_infinite()), b(f.is_normal()),
        bb(f).fract().to_bits(), bb(f).round().to_bits(),
        (bb(f) as i8) as i64 as u64, (bb(f) as i16) as i64 as u64, (bb(f) as i32) as i64 as u64,
        (bb(f) as i64) as u64, (bb(f) as u8) as u64, (bb(f) as u16) as u64, (bb(f) as u32) as u64,
        bb(f) as u64)
}
// min / max of two NaNs: Rust documents only that the answer is a NaN (rustc 1.100 x86_64 returns
// `self` unchanged; cyrius returns the second operand, 6.7.21's rule), so the field is `n`: any NaN.
fn nn64(a: f64, c: f64, v: f64) -> String {
    if a.is_nan() && c.is_nan() { "n".to_string() } else { format!("{:x}", v.to_bits()) }
}
fn nn32(a: f32, c: f32, v: f32) -> String {
    if a.is_nan() && c.is_nan() { "n".to_string() } else { format!("{:x}", v.to_bits()) }
}
fn row_e(x: u64, y: u64) -> String {
    let (a, c) = (bb(f64::from_bits(x)), bb(f64::from_bits(y)));
    format!("E {:x} {:x} {} {} {:x} {:x}", x, y, nn64(a, c, bb(a).min(bb(c))), nn64(a, c, bb(a).max(bb(c))),
        bb(a).copysign(bb(c)).to_bits(), ord(bb(a).total_cmp(&bb(c))))
}
fn row_g(x: u64, lo: u64, hi: u64) -> String {
    let f = bb(f64::from_bits(x));
    format!("G {:x} {:x} {:x} {:x}", x, lo, hi, f.clamp(bb(f64::from_bits(lo)), bb(f64::from_bits(hi))).to_bits())
}
fn row_f(x: u32) -> String {
    let f = bb(f32::from_bits(x));
    format!("F {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x} {:x}", x,
        b(f.is_nan()), b(f.is_finite()), b(f.is_infinite()), b(f.is_normal()),
        bb(f).fract().to_bits(), bb(f).round().to_bits(),
        (bb(f) as i8) as i64 as u64, (bb(f) as i16) as i64 as u64, (bb(f) as i32) as i64 as u64,
        (bb(f) as i64) as u64, (bb(f) as u8) as u64, (bb(f) as u16) as u64, (bb(f) as u32) as u64,
        bb(f) as u64)
}
fn row_h(x: u32, y: u32) -> String {
    let (a, c) = (bb(f32::from_bits(x)), bb(f32::from_bits(y)));
    format!("H {:x} {:x} {} {} {:x} {:x}", x, y, nn32(a, c, bb(a).min(bb(c))), nn32(a, c, bb(a).max(bb(c))),
        bb(a).copysign(bb(c)).to_bits(), ord(bb(a).total_cmp(&bb(c))))
}
fn row_k(x: u32, lo: u32, hi: u32) -> String {
    let f = bb(f32::from_bits(x));
    format!("K {:x} {:x} {:x} {:x}", x, lo, hi, f.clamp(bb(f32::from_bits(lo)), bb(f32::from_bits(hi))).to_bits())
}
fn row_u(u: u64) -> String { format!("U {:x} {:x}", u, (bb(u) as f64).to_bits()) }
fn row_s(a: u64, c: u64) -> String { format!("S {:x} {:x} {:x}", a, c, bb(a).saturating_add(bb(c))) }

fn with_neg64(v: &[u64]) -> Vec<u64> {
    let mut o = Vec::new();
    for &x in v { o.push(x); o.push(x ^ 0x8000_0000_0000_0000); }
    o
}
fn with_neg32(v: &[u32]) -> Vec<u32> {
    let mut o = Vec::new();
    for &x in v { o.push(x); o.push(x ^ 0x8000_0000); }
    o
}

fn table() {
    let mut out = String::new();
    out.push_str("# f64_rust_surface_oracle.txt - the rows tests/tcyr/crossos/f64_rust_surface.tcyr checks (CHANGELOG [6.7.21]).\n");
    out.push_str("# Generated by rustc's own f64 / f32 methods and `as` casts (x86_64, -O, every input through black_box)\n");
    out.push_str("# by tests/gates/stdlib/f64_rust_surface_oracle.sh (`oracle table`), which re-derives this file on every check run.\n");
    out.push_str("# One row per input, every field hex (no 0x; an integer result is its 64-bit two's complement; an f32 its 32 bits):\n");
    out.push_str("#   D x  is_nan is_finite is_infinite is_normal fract round  as i8 i16 i32 i64 u8 u16 u32 u64   (f64)\n");
    out.push_str("#   E x y  min max copysign total_cmp                                                       (f64)\n");
    out.push_str("#   G x lo hi  clamp                                                                         (f64)\n");
    out.push_str("#   F, H, K  the same at f32;  U u  (u as f64);  S a b  a.saturating_add(b) (u64)\n");
    out.push_str("# `n`: min / max of two NaNs, which Rust documents only as a NaN - any NaN of the row's precision.\n");
    // f64 inputs: specials, rounding edges, and every integer bound of the eight `as` targets with its
    // two neighbours; each with both signs (NaNs included).
    let mut v64: Vec<u64> = vec![0, 1, 0x000F_FFFF_FFFF_FFFF, 0x0010_0000_0000_0000, 0x3CB0_0000_0000_0000,
        0x3FD0_0000_0000_0000, 0x3FDF_FFFF_FFFF_FFFF, 0x3FE0_0000_0000_0000, 0x3FE0_0000_0000_0001,
        0x3FF0_0000_0000_0000, 0x3FF8_0000_0000_0000, 0x4004_0000_0000_0000, 0x4006_0000_0000_0000,
        0x400D_9999_9999_999A, 0x4202_A05F_2000_0000, 0x4330_0000_0000_0000, 0x4330_0000_0000_0001,
        0x4340_0000_0000_0000, 0x4325_0000_0000_0001, 0x4011_0000_0000_0000, 0x7FEF_FFFF_FFFF_FFFF,
        0x7FF0_0000_0000_0000, 0x7FF8_0000_0000_0000, 0x7FF0_0000_0000_0001, 0x7FF8_0000_0000_1234,
        70000f64.to_bits(), 0.4f64.to_bits(), 3.7f64.to_bits(), 3.5f64.to_bits()];
    for &bnd in &[127.0f64, 128.0, 255.0, 256.0, 32767.0, 32768.0, 65535.0, 65536.0, 2147483647.0, 2147483648.0,
                  4294967295.0, 4294967296.0, 9223372036854775808.0, 18446744073709551616.0] {
        v64.push(bnd.to_bits()); v64.push(bnd.next_up().to_bits()); v64.push(bnd.next_down().to_bits());
        v64.push((bnd + 0.5).to_bits());
    }
    let v64 = with_neg64(&v64);
    for &x in &v64 { out.push_str(&row_d(x)); out.push('\n'); }
    let w64 = with_neg64(&[0, 1, 0x3FF0_0000_0000_0000, 0x4000_0000_0000_0000, 0x7FEF_FFFF_FFFF_FFFF,
        0x7FF0_0000_0000_0000, 0x7FF8_0000_0000_0000, 0x7FF0_0000_0000_0001, 0x7FF8_0000_0000_0002,
        0x3FF0_0000_0000_0001]);
    for &x in &w64 { for &y in &w64 { out.push_str(&row_e(x, y)); out.push('\n'); } }
    for &(lo, hi) in &[(0.0f64, 1.0f64), (-1.0, 1.0), (0.0, 0.5), (-0.0, 0.0), (f64::NEG_INFINITY, 2.5)] {
        for &x in &w64 { out.push_str(&row_g(x, lo.to_bits(), hi.to_bits())); out.push('\n'); }
    }
    let mut v32: Vec<u32> = vec![0, 1, 0x007F_FFFF, 0x0080_0000, 0x3400_0000, 0x3EFF_FFFF, 0x3F00_0000,
        0x3F00_0001, 0x3F80_0000, 0x3FC0_0000, 0x4020_0000, 0x4060_0000, 0x4B00_0000, 0x4B00_0001,
        0x4B80_0000, 0x7F7F_FFFF, 0x7F80_0000, 0x7FC0_0000, 0x7F80_0001, 0x7FC0_1234,
        70000f32.to_bits(), 0.4f32.to_bits(), 3.7f32.to_bits(), 1e10f32.to_bits()];
    for &bnd in &[127.0f32, 128.0, 255.0, 256.0, 32767.0, 32768.0, 65535.0, 65536.0, 2147483648.0,
                  4294967296.0, 9223372036854775808.0, 18446744073709551616.0] {
        v32.push(bnd.to_bits()); v32.push(bnd.next_up().to_bits()); v32.push(bnd.next_down().to_bits());
    }
    let v32 = with_neg32(&v32);
    for &x in &v32 { out.push_str(&row_f(x)); out.push('\n'); }
    let w32 = with_neg32(&[0, 1, 0x3F80_0000, 0x4000_0000, 0x7F7F_FFFF, 0x7F80_0000, 0x7FC0_0000,
        0x7F80_0001, 0x7FC0_0002, 0x3F80_0001]);
    for &x in &w32 { for &y in &w32 { out.push_str(&row_h(x, y)); out.push('\n'); } }
    for &(lo, hi) in &[(0.0f32, 1.0f32), (-1.0, 1.0), (0.0, 0.5), (-0.0, 0.0), (f32::NEG_INFINITY, 2.5)] {
        for &x in &w32 { out.push_str(&row_k(x, lo.to_bits(), hi.to_bits())); out.push('\n'); }
    }
    let p63: u64 = 1 << 63;
    let us: Vec<u64> = vec![0, 1, 2, (1 << 53) - 1, 1 << 53, (1 << 53) + 1, (1 << 54) + 2, p63 - 1, p63, p63 + 1,
        p63 + 0x3FF, p63 + 0x400, p63 + 0x401, p63 + 0x7FF, p63 + 0x800, p63 + 0x801, p63 + 0xC00, p63 + 0x1400,
        u64::MAX - 0x800, u64::MAX - 0x400, u64::MAX - 0x3FF, u64::MAX - 1, u64::MAX, 0xDEAD_BEEF_CAFE_F00D,
        0x1234_5678_9ABC_DEF0];
    for &u in &us { out.push_str(&row_u(u)); out.push('\n'); }
    let sa: Vec<u64> = vec![0, 1, 7, p63 - 1, p63, p63 + 1, u64::MAX - 1, u64::MAX];
    for &a in &sa { for &c in &sa { out.push_str(&row_s(a, c)); out.push('\n'); } }
    io::stdout().write_all(out.as_bytes()).unwrap();
}

fn hex(s: &str) -> u64 { u64::from_str_radix(s, 16).unwrap_or(u64::MAX) }

// A row equals Rust's field for field; a field Rust gives as `n` takes any NaN of the row's
// precision (E: binary64, H: binary32) and nothing else.
fn same(want: &str, got: &str) -> bool {
    let w: Vec<&str> = want.split(' ').collect();
    let g: Vec<&str> = got.split(' ').collect();
    if w.len() != g.len() { return false; }
    for i in 0..w.len() {
        if w[i] == g[i] { continue; }
        if w[i] != "n" { return false; }
        let v = match u64::from_str_radix(g[i], 16) { Ok(v) => v, Err(_) => return false };
        let nan = if w[0] == "H" { v <= 0xFFFF_FFFF && (v & 0x7FFF_FFFF) > 0x7F80_0000 }
                  else { (v & 0x7FFF_FFFF_FFFF_FFFF) > 0x7FF0_0000_0000_0000 };
        if !nan { return false; }
    }
    true
}

fn check(floor: u64) -> i32 {
    let stdin = io::stdin();
    let (mut n, mut bad, mut end) = (0u64, 0u64, None);
    for line in stdin.lock().lines() {
        let line = line.unwrap();
        let f: Vec<&str> = line.split(' ').collect();
        if f.is_empty() || f[0].is_empty() { continue; }
        let want = match f[0] {
            "D" if f.len() >= 2 => row_d(hex(f[1])),
            "E" if f.len() >= 3 => row_e(hex(f[1]), hex(f[2])),
            "G" if f.len() >= 4 => row_g(hex(f[1]), hex(f[2]), hex(f[3])),
            "F" if f.len() >= 2 => row_f(hex(f[1]) as u32),
            "H" if f.len() >= 3 => row_h(hex(f[1]) as u32, hex(f[2]) as u32),
            "K" if f.len() >= 4 => row_k(hex(f[1]) as u32, hex(f[2]) as u32, hex(f[3]) as u32),
            "U" if f.len() >= 2 => row_u(hex(f[1])),
            "S" if f.len() >= 3 => row_s(hex(f[1]), hex(f[2])),
            "Z" if f.len() == 2 => { end = Some(hex(f[1])); continue; }
            _ => { eprintln!("  bad row: {}", line); bad += 1; continue; }
        };
        n += 1;
        if !same(&want, &line) {
            if bad < 8 { eprintln!("  got  {}\n  rust {}", line, want); }
            bad += 1;
        }
    }
    match end {
        None => { eprintln!("  the stream has no end row (cut)"); return 1; }
        Some(e) if e != n => { eprintln!("  the end row counts {} rows, {} read", e, n); return 1; }
        _ => {}
    }
    if n < floor { eprintln!("  {} rows, below the floor {}", n, floor); return 1; }
    if bad > 0 { eprintln!("  {} of {} rows differ from Rust", bad, n); return 1; }
    println!("rows={} mismatches=0", n);
    0
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    match a.get(1).map(|s| s.as_str()) {
        Some("table") => table(),
        Some("check") => std::process::exit(check(a.get(2).map(|s| s.parse().unwrap_or(0)).unwrap_or(0))),
        _ => { eprintln!("usage: oracle table | oracle check <floor>"); std::process::exit(2); }
    }
}
EOF
if ! "$RUSTC" -O -o "$T/oracle" "$T/oracle.rs" > "$T/rustc.out" 2>&1; then
    echo "  SKIP (named): f64_rust_surface_oracle — $RUSTC cannot build the oracle:"
    sed -n 1,5p "$T/rustc.out"
    exit 77
fi

# --- axis 1: the checked-in table is rustc's answer ---
if ! "$T/oracle" table > "$T/table.txt"; then
    _fail "axis 1: the oracle could not print the table"
elif ! cmp -s "$T/table.txt" tests/data/f64_rust_surface_oracle.txt; then
    _fail "axis 1: tests/data/f64_rust_surface_oracle.txt differs from rustc's rows (regenerate it with this gate's oracle: \`oracle table\`)"
    diff "$T/table.txt" tests/data/f64_rust_surface_oracle.txt | sed -n 1,6p
fi

# --- axis 2: 10^6 rows computed by lib/math.cyr, recomputed by rustc ---
cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/math.cyr"

var _ob[8192];
var _on = 0;
var _rows = 0;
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
fn _ch(c): i64 {
    store8(&_ob + _on, c);
    _on = _on + 1;
    return 0;
}
# v as minimal lowercase hex (unsigned), after a space
fn _hx(v): i64 {
    _ch(32);
    var sh = 60;
    var on = 0;
    while (sh >= 0) {
        var d = (v >> sh) & 15;
        if (d != 0 || on == 1 || sh == 0) {
            on = 1;
            if (d < 10) { _ch(48 + d); } else { _ch(87 + d); }
        }
        sh = sh - 4;
    }
    return 0;
}
fn _tag(t): i64 {
    if (_on > 64000) { _flush(); }
    _ch(t);
    return 0;
}
fn _nl(): i64 { _ch(10); _rows = _rows + 1; return 0; }
fn _rnd(): i64 {
    var s = _rs;
    s = s ^ (s << 13);
    s = s ^ (s >> 7);
    s = s ^ (s << 17);
    _rs = s;
    return s;
}
fn _below(k): i64 { return (_rnd() >> 1) % k; }
fn _sgn64(x): i64 { return x | ((_rnd() & 1) << 63); }
fn _sgn32(x): i64 { return x | ((_rnd() & 1) << 31); }

var _SP64: i64[12] = { 0, 1, 0x000FFFFFFFFFFFFF, 0x0010000000000000, 0x7FEFFFFFFFFFFFFF, 0x7FF0000000000000,
    0x7FF8000000000000, 0x7FF0000000000001, 0x7FF8000000001234, 0x3FF0000000000000, 0x3FE0000000000000,
    0x4330000000000000 };
var _BD64: i64[14] = { 0x405FC00000000000, 0x4060000000000000, 0x406FE00000000000, 0x4070000000000000,
    0x40DFFFC000000000, 0x40E0000000000000, 0x40EFFFE000000000, 0x40F0000000000000, 0x41DFFFFFFFC00000,
    0x41E0000000000000, 0x41EFFFFFFFE00000, 0x41F0000000000000, 0x43E0000000000000, 0x43F0000000000000 };
var _SP32: i64[12] = { 0, 1, 0x007FFFFF, 0x00800000, 0x7F7FFFFF, 0x7F800000, 0x7FC00000, 0x7F800001,
    0x7FC01234, 0x3F800000, 0x3F000000, 0x4B000000 };
var _BD32: i64[12] = { 0x42FE0000, 0x43000000, 0x437F0000, 0x43800000, 0x46FFFE00, 0x47000000, 0x477FFF00,
    0x47800000, 0x4F000000, 0x4F800000, 0x5F000000, 0x5F800000 };

# A binary64 input: any bits, a special, a half and its neighbours, an integer-type bound and its
# neighbours, a random binade up to 2^69, k / 2 for small k, near 2^52, or a value in [0, 1).
fn _g64(): i64 {
    var c = _below(8);
    if (c == 0) { return _rnd(); }
    if (c == 1) { return _sgn64(_SP64[_below(12)]); }
    if (c == 2) {
        var h = f64_add(f64_from(_below(1 << (1 + _below(40)))), 0x3FE0000000000000);
        return _sgn64(h + _below(5) - 2);
    }
    if (c == 3) { return _sgn64(_BD64[_below(14)] + _below(7) - 3); }
    if (c == 4) { return _sgn64(((_below(1093)) << 52) | (_rnd() & 0x000FFFFFFFFFFFFF)); }
    if (c == 5) { return f64_div(f64_from(_below(1201) - 600), 0x4000000000000000); }
    if (c == 6) { return _sgn64(0x4330000000000000 + _below(9) - 4); }
    return ((1013 + _below(10)) << 52) | (_rnd() & 0x000FFFFFFFFFFFFF);
}
# The binary32 twin of _g64 (bounds up to 2^64, binades up to 2^66).
fn _g32(): i64 {
    var c = _below(8);
    if (c == 0) { return _rnd() & 0xFFFFFFFF; }
    if (c == 1) { return _sgn32(_SP32[_below(12)]); }
    if (c == 2) {
        var h = f32_from(f64_add(f64_from(_below(1 << (1 + _below(22)))), 0x3FE0000000000000));
        return _sgn32(h + _below(5) - 2);
    }
    if (c == 3) { return _sgn32(_BD32[_below(12)] + _below(7) - 3); }
    if (c == 4) { return _sgn32(((_below(194)) << 23) | (_rnd() & 0x007FFFFF)); }
    if (c == 5) { return f32_from(f64_div(f64_from(_below(1201) - 600), 0x4000000000000000)); }
    if (c == 6) { return _sgn32(0x4B000000 + _below(9) - 4); }
    return ((117 + _below(10)) << 23) | (_rnd() & 0x007FFFFF);
}
# A u64: any bits, at or above 2^63 with a rounding tie or its neighbours in the low 11 bits, near
# u64::MAX, near 2^53, or small.
fn _gu(): i64 {
    var c = _below(5);
    if (c == 0) { return _rnd(); }
    if (c == 1) { return ((_rnd() | 0x8000000000000000) & 0xFFFFFFFFFFFFF800) | (0x3FE + _below(5)) ; }
    if (c == 2) { return 0 - 1 - _below(4096); }
    if (c == 3) { return (1 << 53) + _below(64) - 32; }
    return _below(1000000);
}

fn _rd(x): i64 {
    _tag(68); _hx(x);
    _hx(f64_is_nan(x)); _hx(f64_is_finite(x)); _hx(f64_is_infinite(x)); _hx(f64_is_normal(x));
    _hx(f64_fract_trunc(x)); _hx(f64_round_ties_away(x));
    _hx(f64_to_i8_sat(x)); _hx(f64_to_i16_sat(x)); _hx(f64_to_i32_sat(x)); _hx(f64_to_i64_sat(x));
    _hx(f64_to_u8_sat(x)); _hx(f64_to_u16_sat(x)); _hx(f64_to_u32_sat(x)); _hx(f64_to_u64_sat(x));
    return _nl();
}
fn _rf(x): i64 {
    _tag(70); _hx(x);
    _hx(f32_is_nan(x)); _hx(f32_is_finite(x)); _hx(f32_is_infinite(x)); _hx(f32_is_normal(x));
    _hx(f32_fract_trunc(x)); _hx(f32_round_ties_away(x));
    _hx(f32_to_i8_sat(x)); _hx(f32_to_i16_sat(x)); _hx(f32_to_i32_sat(x)); _hx(f32_to_i64_sat(x));
    _hx(f32_to_u8_sat(x)); _hx(f32_to_u16_sat(x)); _hx(f32_to_u32_sat(x)); _hx(f32_to_u64_sat(x));
    return _nl();
}
fn _re(x, y): i64 {
    _tag(69); _hx(x); _hx(y); _hx(f64_min(x, y)); _hx(f64_max(x, y)); _hx(f64_copysign(x, y)); _hx(f64_total_cmp(x, y));
    return _nl();
}
fn _rh(x, y): i64 {
    _tag(72); _hx(x); _hx(y); _hx(f32_min(x, y)); _hx(f32_max(x, y)); _hx(f32_copysign(x, y)); _hx(f32_total_cmp(x, y));
    return _nl();
}
# clamp's bounds: two non-NaN values in order (Rust's clamp panics on lo > hi or a NaN bound)
fn _rg(): i64 {
    var x = _g64();
    var lo = _g64();
    var hi = _g64();
    while (f64_is_nan(lo) == 1) { lo = _g64(); }
    while (f64_is_nan(hi) == 1) { hi = _g64(); }
    if (f64_gt(lo, hi) == 1) { var t = lo; lo = hi; hi = t; }
    _tag(71); _hx(x); _hx(lo); _hx(hi); _hx(f64_clamp(x, lo, hi));
    return _nl();
}
fn _rk(): i64 {
    var x = _g32();
    var lo = _g32();
    var hi = _g32();
    while (f32_is_nan(lo) == 1) { lo = _g32(); }
    while (f32_is_nan(hi) == 1) { hi = _g32(); }
    if (f64_gt(f32_to(lo), f32_to(hi)) == 1) { var t = lo; lo = hi; hi = t; }
    _tag(75); _hx(x); _hx(lo); _hx(hi); _hx(f32_clamp(x, lo, hi));
    return _nl();
}

var i = 0;
while (i < 200000) { _rd(_g64()); _rf(_g32()); i = i + 1; }
i = 0;
while (i < 150000) { _re(_g64(), _g64()); _rh(_g32(), _g32()); i = i + 1; }
i = 0;
while (i < 50000) { _rg(); _rk(); i = i + 1; }
i = 0;
while (i < 100000) {
    var u = _gu();
    _tag(85); _hx(u); _hx(f64_from_u64(u)); _nl();
    var a = _gu();
    var b = _gu();
    _tag(83); _hx(a); _hx(b); _hx(u64_add_sat(a, b)); _nl();
    i = i + 1;
}
_tag(90); _hx(_rows); _ch(10);
_flush();
syscall(SYS_EXIT, 0);
EOF
if ! "$CC" < "$T/drv.cyr" > "$T/drv" 2> "$T/drv.err"; then
    _fail "axis 2: the driver does not compile"
    grep -v '^note' "$T/drv.err" | sed -n 1,5p
else
    chmod +x "$T/drv"
    if ! "$T/drv" > "$T/stream.txt"; then
        _fail "axis 2: the driver exited non-zero"
    elif ! "$T/oracle" check 1000000 < "$T/stream.txt" > "$T/check.out" 2>&1; then
        _fail "axis 2: lib/math.cyr differs from rustc"
        sed -n 1,12p "$T/check.out"
    fi
fi

# --- axis 3: the oracle is not vacuous ---
_oracle() {   # <want: 0 pass, 1 fail> <label>; the rows on stdin
    if "$T/oracle" check 1 > /dev/null 2>&1; then got=0; else got=1; fi
    [ "$got" = "$1" ] || _fail "axis 3: the oracle $( [ "$1" = 0 ] && echo failed || echo passed ) $2"
}
printf 'D 3fe0000000000000 0 1 0 1 3fe0000000000000 3ff0000000000000 0 0 0 0 0 0 0 0\nZ 1\n' | _oracle 0 "the right row for 0.5"
printf 'D 3fe0000000000000 0 1 0 1 3fe0000000000000 0 0 0 0 0 0 0 0 0\nZ 1\n' | _oracle 1 "round(0.5) = 0 (ties to even)"
printf 'E 7ff8000000000000 7ff8000000000002 3ff0000000000000 7ff8000000000000 7ff8000000000000 ffffffffffffffff\nZ 1\n' | _oracle 1 "a non-NaN min of two NaNs"
printf 'E 7ff8000000000000 7ff8000000000002 7ff8000000000002 7ff8000000000000 7ff8000000000000 ffffffffffffffff\nZ 1\n' | _oracle 0 "either NaN as min / max of two NaNs"
printf 'D 3fe0000000000000 0 1 0 1 3fe0000000000000 3ff0000000000000 0 0 0 0 0 0 0 0\n' | _oracle 1 "a stream without its end row"
printf 'Z 0\n' | _oracle 1 "a stream below the floor"

if [ "$FAILS" -ne 0 ]; then
    echo "f64_rust_surface_oracle: $FAILS FAILURE(S)"
    exit 1
fi
echo "f64_rust_surface_oracle: lib/math.cyr's Rust f64 / f32 surface = rustc bit for bit (the 1,379-row table, 10^6 random rows; axes 1-3)"
exit 0
