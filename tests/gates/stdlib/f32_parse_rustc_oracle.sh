#!/bin/sh
# tests/gates/stdlib/f32_parse_rustc_oracle.sh — 6.7.23 (issues/archived/2026-11-12-no-f32-decimal-parse.md).
#
# lib/math.cyr's f32_parse_n is rustc's `str::parse::<f32>` and f32_from_i64 / f32_from_u64 are its
# `as f32`, BIT FOR BIT; f64_parse_n, which shares their tiers, is still `str::parse::<f64>`. Every
# expected value comes from rustc, through a Rust oracle built here (inputs through black_box).
#   axis 1  a cyrius driver prints 280,000 rows `<kind> <input> <answer>`: decimals of 1 to 25 digits
#           over both formats' exponent range; the shortest f64 digits next to a binary32 midpoint
#           (the f64 parse lands ON the midpoint for a share of them); binary32 midpoints written as
#           integers of up to 39 digits, exactly and one unit either side; subnormal midpoints (odd multiples
#           of 2^-150) exactly, just above and just below; i64s and u64s, half of
#           them a midpoint or its neighbour. The oracle recomputes each row and fails on any
#           difference, a count below the floor, or a cut stream (the end row counts the rows).
#   axis 2  ANTI-VACUOUS on the rows: at least 1,000 parse rows and 1,000 integer rows are ones where
#           two roundings (`parse::<f64>() as f32`, `(n as f64) as f32`) give another answer, so a
#           driver that stops reaching the midpoints is RED, not green.
#   axis 3  ANTI-VACUOUS on the oracle: it fails a twice-rounded row, a stream without its end row
#           and one below the floor, and passes a right one.
# No rustc (on PATH or ~/.cargo/bin), or one that cannot build: SKIP by name (exit 77). Honours $CYCC.
#
# MUTATION PROOF (`cyrius run programs/dev/mutate.cyr tests/gates/stdlib/f32_parse_rustc_oracle.sh`
# replays it; its HOME is a scratch one, so the driver sets RUSTUP_HOME to the real ~/.rustup), each
# one alone; tests/tcyr/crossos/f32_parse_correctly_rounded.tcyr is RED on each too:
# mutant: f32p-twice lib/math.cyr _f64_parse_n "if (_f32p_mid(r) == 0) { return f32_from(r); }" => "return f32_from(r);" -> "axis 1"
# mutant: f32p-subnormal lib/math.cyr _f32p_mid "if (be < 897) { k = 925 - be; }" => "" -> "axis 1"
# mutant: f32p-exact-53 lib/math.cyr _f64p_exact "mb = 24; bias = 127;" => "mb = 25; bias = 127;" -> "axis 1"
# mutant: f32i-twice lib/math.cyr f32_from_i64 "(n | ((n & 2047) + 2047)) & 0xFFFFFFFFFFFFF800" => "n" -> "axis 1"
# mutant: f32u-sticky lib/math.cyr f32_from_u64 "(u >> 1) | (u & 1)" => "u >> 1" -> "axis 1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: f32_parse_rustc_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: f32_parse_rustc_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: f32_parse_rustc_oracle: no compiler at $CC"; exit 1; }

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

RUSTC=""
if command -v rustc > /dev/null 2>&1; then RUSTC=rustc
elif [ -x "${HOME:-/nonexistent}/.cargo/bin/rustc" ]; then RUSTC="$HOME/.cargo/bin/rustc"
fi
if [ -z "$RUSTC" ]; then
    echo "  SKIP (named): f32_parse_rustc_oracle — no rustc (on PATH or ~/.cargo/bin)"
    exit 77
fi

cat > "$T/oracle.rs" <<'EOF'
// oracle <floor> <twice>: read driver rows on stdin, recompute each from its input, fail on any
// difference, on fewer than <floor> rows, on fewer than <twice> parse / integer rows that two
// roundings would answer differently, or on a cut stream.
use std::hint::black_box as bb;
use std::io::{self, BufRead};

fn main() {
    let a: Vec<u64> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let (mut n, mut bad, mut tp, mut ti, mut end) = (0u64, 0u64, 0u64, 0u64, None);
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let f: Vec<&str> = line.split(' ').collect();
        if f[0] == "Z" { end = f.get(1).and_then(|s| s.parse::<u64>().ok()); continue; }
        if f.len() != 3 { eprintln!("  bad row: {}", line); bad += 1; continue; }
        let want = match f[0] {
            "f" => {
                let once = bb(f[1]).parse::<f32>().unwrap().to_bits();
                if (bb(f[1]).parse::<f64>().unwrap() as f32).to_bits() != once { tp += 1; }
                once as u64
            }
            "d" => bb(f[1]).parse::<f64>().unwrap().to_bits(),
            "i" => {
                let v = bb(f[1]).parse::<i64>().unwrap();
                if ((bb(v) as f64) as f32).to_bits() != (v as f32).to_bits() { ti += 1; }
                (bb(v) as f32).to_bits() as u64
            }
            "u" => {
                let v = bb(u64::from_str_radix(f[1], 16).unwrap());
                if ((bb(v) as f64) as f32).to_bits() != (v as f32).to_bits() { ti += 1; }
                (bb(v) as f32).to_bits() as u64
            }
            _ => { eprintln!("  bad row: {}", line); bad += 1; continue; }
        };
        n += 1;
        if u64::from_str_radix(f[2], 16) != Ok(want) {
            if bad < 8 { eprintln!("  got {}   rust {:x}", line, want); }
            bad += 1;
        }
    }
    if end != Some(n) { eprintln!("  the end row says {:?}, {} rows read (cut)", end, n); std::process::exit(1); }
    if n < a[0] { eprintln!("  {} rows, below the floor {}", n, a[0]); std::process::exit(1); }
    if bad > 0 { eprintln!("  {} of {} rows differ from Rust", bad, n); std::process::exit(1); }
    if tp < a[1] || ti < a[1] { eprintln!("  only {} parse and {} integer rows tell one rounding from two (floor {})", tp, ti, a[1]); std::process::exit(1); }
    println!("rows={} mismatches=0, two roundings differ on {} parse and {} integer rows", n, tp, ti);
}
EOF
if ! "$RUSTC" -O -o "$T/oracle" "$T/oracle.rs" > "$T/rustc.out" 2>&1; then
    echo "  SKIP (named): f32_parse_rustc_oracle — $RUSTC cannot build the oracle:"
    sed -n 1,5p "$T/rustc.out"
    exit 77
fi

cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/fmt.cyr"
include "lib/math.cyr"

var _ob[8192];
var _on = 0;
var _rows = 0;
var _rs = 0x9E3779B97F4A7C15;
var _tx[64];                       # the row's decimal text
var _tn = 0;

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
fn _ch(c): i64 { store8(&_ob + _on, c); _on = _on + 1; return 0; }
fn _hx(v): i64 { _on = _on + fmt_hex_buf(v, &_ob + _on); return 0; }
fn _rnd(): i64 {
    var s = _rs;
    s = s ^ (s << 13);
    s = s ^ (s >> 7);
    s = s ^ (s << 17);
    _rs = s;
    return s;
}
fn _below(k): i64 { return (_rnd() >> 1) % k; }
fn _tch(c): i64 { store8(&_tx + _tn, c); _tn = _tn + 1; return 0; }
fn _tint(v): i64 { _tn = _tn + fmt_int_buf(v, &_tx + _tn); return 0; }
fn _row(kind, v): i64 {
    if (_on > 60000) { _flush(); }
    _ch(kind); _ch(32);
    memcpy(&_ob + _on, &_tx, _tn);
    _on = _on + _tn;
    _ch(32); _hx(v); _ch(10);
    _rows = _rows + 1;
    _tn = 0;
    return 0;
}
fn _sign(): i64 { if ((_rnd() & 1) == 1) { _tch(45); } return 0; }
fn _fd(): i64 {                                     # the text through both parsers
    var n = _tn;
    var d = f64_parse_n(&_tx, n);
    _row(102, f32_parse_n(&_tx, n));
    _tn = n;
    return _row(100, d);
}
# 1 to 25 random digits with a point somewhere and an exponent over both formats' range
fn _rdec(): i64 {
    _sign();
    var k = 1 + _below(25);
    var dot = _below(k + 1);
    var i = 0;
    while (i < k) { _tch(48 + _below(10)); if (i == dot) { _tch(46); } i = i + 1; }
    _tch(101);
    if (_below(4) == 0) { _tint(_below(700) - 370); } else { _tint(_below(86) - 50); }
    return _fd();
}
# m * 2^e as 17 significant digits (a 1e-17 relative error at most): near a binary32 midpoint when
# m is 25 bits and odd, so its f64 is often the midpoint itself
fn _rmid(): i64 {
    _sign();
    var m = ((1 << 23) | (_rnd() & 0x7FFFFF)) * 2 + 1;
    var e = _below(37);
    # e in [0, 37): the digits are m << e, exact, below 2^62, and one unit either side
    _tint((m << e) + _below(3) - 1);
    if (_below(2) == 0) { _tch(46); var z = _below(30); while (z > 0) { _tch(48); z = z - 1; } _tch(48 + _below(2)); }
    return _fd();
}
# an odd multiple of half a binary32 ulp in [1, 2): 1 + (2j + 1) / 2^24 to 16 decimals, whose f64
# is the midpoint while the decimal lies beside it
fn _rshort(): i64 {
    _sign();
    var j = (_rnd() & 0x7FFFFF) * 2 + 1;
    # j * 10^16 / 2^24, rounded: j < 2^24, so j * 5^16 (38 bits) / 2^8 is exact in an i64
    var f = (j * 152587890625 + 128) >> 8;
    _tch(49); _tch(46);
    var p = 1000000000000000;
    while (p > 0) { _tch(48 + (f / p) % 10); p = p / 10; }
    _tch(101);
    _tint(0);
    return _fd();
}
# (2j + 1) * 2^-150, the midpoint of two subnormal binary32 values, = (2j + 1) * 5^150 * 10^-150: all
# its digits (the tie), all of them and a 1 (above), or the first 17 (below: its f64 is the midpoint)
var _dg[40];
fn _rsub(): i64 {
    _sign();
    var v = (_rnd() & ((1 << (1 + _below(23))) - 1)) * 2 + 1;
    var nd = 0;
    while (v > 0) { store8(&_dg + nd, v % 10); v = v / 10; nd = nd + 1; }
    var s = 0;
    while (s < 25) {                                 # 5^150 = (5^6)^25
        var cy = 0;
        var i = 0;
        while (i < nd) { cy = cy + load8(&_dg + i) * 15625; store8(&_dg + i, cy % 10); cy = cy / 10; i = i + 1; }
        while (cy > 0) { store8(&_dg + nd, cy % 10); cy = cy / 10; nd = nd + 1; }
        s = s + 1;
    }
    var k = nd;
    var c = _below(3);
    if (c == 0) { k = 17; }
    var q = 0;
    while (q < k) { _tch(48 + load8(&_dg + nd - 1 - q)); q = q + 1; }
    if (c == 1) { _tch(49); k = k + 1; }
    _tch(101);
    _tint(nd - k - 150);
    return _fd();
}
fn _rint(): i64 {
    var v = _rnd() >> (1 + _below(62));
    if ((_rnd() & 1) == 1) {
        var k = 25 + _below(38);
        v = ((((1 << 23) | (_rnd() & 0x7FFFFF)) * 2 + 1) << (k - 24)) + _below(3) - 1;
    }
    if ((_rnd() & 1) == 1) { v = 0 - v; }
    _tint(v);
    return _row(105, f32_from_i64(v));
}
fn _ruint(): i64 {
    var v = _rnd();
    if ((_rnd() & 1) == 1) {
        v = ((((1 << 23) | (_rnd() & 0x7FFFFF)) * 2 + 1) << 39) + _below(3) - 1;
    }
    _tn = fmt_hex_buf(v, &_tx);
    return _row(117, f32_from_u64(v));
}
fn run(): i64 {
    var i = 0;
    while (i < 40000) { _rdec(); _rmid(); _rshort(); i = i + 1; }
    i = 0;
    while (i < 10000) { _rint(); _ruint(); _rsub(); i = i + 1; }
    _flush();
    _ch(90); _ch(32);
    _on = _on + fmt_int_buf(_rows, &_ob + _on);
    _ch(10);
    return _flush();
}
run();
syscall(SYS_EXIT, 0);
EOF
if ! "$CC" < "$T/drv.cyr" > "$T/drv" 2> "$T/drv.err" || [ ! -s "$T/drv" ]; then
    _fail "the driver does not compile: $(sed -n 1,3p "$T/drv.err")"
else
    chmod +x "$T/drv"
    # --- axes 1 and 2 ---
    "$T/drv" > "$T/rows.txt" || _fail "axis 1: the driver failed"
    if "$T/oracle" 280000 1000 < "$T/rows.txt" > "$T/out.txt" 2> "$T/err.txt"; then
        echo "  axis 1: $(cat "$T/out.txt")"
    else
        _fail "axis 1: f32_parse_n / f64_parse_n / f32_from_i64 / f32_from_u64 against rustc:"
        cat "$T/err.txt"
    fi
fi

# --- axis 3 ---
printf 'f 1.0000000596046448 3f800001\nZ 1\n' | "$T/oracle" 1 0 > /dev/null 2>&1 || _fail "axis 3: the oracle refused a right row"
printf 'f 1.0000000596046448 3f800000\nZ 1\n' | "$T/oracle" 1 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a twice-rounded row"
printf 'f 1.0000000596046448 3f800001\n' | "$T/oracle" 1 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a cut stream"
printf 'f 1.5 3fc00000\nZ 1\n' | "$T/oracle" 2 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a stream below the floor"
printf 'f 1.5 3fc00000\nZ 1\n' | "$T/oracle" 1 1 > /dev/null 2>&1 && _fail "axis 3: the oracle passed rows that two roundings answer the same"

if [ "$FAILS" -ne 0 ]; then
    echo "FAIL: f32_parse_rustc_oracle: $FAILS check(s) failed"
    exit 1
fi
echo "PASS: f32_parse_rustc_oracle — the f32 parse and the integer conversions are rustc's, rounded once"
