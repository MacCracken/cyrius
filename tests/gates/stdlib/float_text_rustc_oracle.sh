#!/bin/sh
# tests/gates/stdlib/float_text_rustc_oracle.sh — 6.7.23
# (issues/archived/2026-12-03-fmt-float-buf-is-not-rusts-fixed-precision.md).
#
# lib/float_text.cyr's fmt_float_fixed / fmt_float_exp and their f32 twins write rustc's `{:.N}` and `{:.Ne}`
# BYTE FOR BYTE. Every expected text comes from rustc, through a Rust oracle built here.
#   axis 1  a cyrius driver prints 200,000 rows `<kind> <bits> <N> <text>`, half f64 and half f32, half fixed and
#           half exponent form: any bits (NaNs, infinities and subnormals among them), k / 10^j decimals, dyadic
#           values whose N-decimal rounding is an exact tie, values just under a power of ten (the carry), and the
#           powers of two; N from 0 to 40, and 300 to 1100 on 1 row in 64. The oracle formats the same bits and
#           fails on any difference, a count below the floor, or a cut stream (the end row counts the rows).
#   axis 2  ANTI-VACUOUS on the rows: at least 2,000 fixed rows are exact ties and 2,000 exponent rows carry to a
#           new decade (the exponent of one more digit differs), so a driver that loses them is RED, not green.
#   axis 3  ANTI-VACUOUS on the oracle: it fails a half-up row, a signed NaN, a cut stream and one below the
#           floor, and passes a right one.
# No rustc (on PATH or ~/.cargo/bin), or one that cannot build: SKIP by name (exit 77). Honours $CYCC.
#
# MUTATION PROOF (`cyrius run programs/dev/mutate.cyr tests/gates/stdlib/float_text_rustc_oracle.sh` replays it; its
# HOME is a scratch one, so the driver sets RUSTUP_HOME to the real ~/.rustup), each one alone;
# tests/tcyr/crossos/float_text_fixed.tcyr is RED on each too:
# mutant: ftx-half-up lib/float_text.cyr _ftx_round "if ((load8(out + n - 1) & 1) == 0) { return n; }" => "" -> "axis 1"
# mutant: ftx-cut-sticky lib/float_text.cyr _ftx_cut "if (rem != 0) { return 3; }" => "" -> "axis 1"
# mutant: ftx-tie-limbs lib/float_text.cyr _ftx_gen "if (fl == nf - 1) { rem = 2; }" => "rem = 2;" -> "axis 1"
# mutant: ftx-exp-carry lib/float_text.cyr _ftx_exp "ex = ex + 1;" => "ex = ex;" -> "axis 1"
# mutant: ftx-f32-bits lib/float_text.cyr fmt_f32_fixed_buf "f32_to(x)" => "x" -> "axis 1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: float_text_rustc_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: float_text_rustc_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: float_text_rustc_oracle: no compiler at $CC"; exit 1; }

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

RUSTC=""
if command -v rustc > /dev/null 2>&1; then RUSTC=rustc
elif [ -x "${HOME:-/nonexistent}/.cargo/bin/rustc" ]; then RUSTC="$HOME/.cargo/bin/rustc"
fi
if [ -z "$RUSTC" ]; then
    echo "  SKIP (named): float_text_rustc_oracle — no rustc (on PATH or ~/.cargo/bin)"
    exit 77
fi

cat > "$T/oracle.rs" <<'EOF'
// oracle <floor> <shapes>: read driver rows on stdin, format each row's bits, fail on any difference, on fewer
// than <floor> rows, on fewer than <shapes> exact ties (fixed) or decade carries (exponent), or on a cut stream.
use std::io::{self, BufRead};

fn fixed(k: &str, b: u64, d: usize) -> String {
    if k == "F" { format!("{:.*}", d, f64::from_bits(b)) } else { format!("{:.*}", d, f32::from_bits(b as u32)) }
}
fn exp(k: &str, b: u64, d: usize) -> String {
    if k == "E" { format!("{:.*e}", d, f64::from_bits(b)) } else { format!("{:.*e}", d, f32::from_bits(b as u32)) }
}

fn main() {
    let a: Vec<u64> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let (mut n, mut bad, mut ties, mut carries, mut end) = (0u64, 0u64, 0u64, 0u64, None);
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let f: Vec<&str> = line.split(' ').collect();
        if f[0] == "Z" { end = f.get(1).and_then(|s| s.parse::<u64>().ok()); continue; }
        if f.len() != 4 { eprintln!("  bad row: {}", line); bad += 1; continue; }
        let (b, d) = (u64::from_str_radix(f[1], 16).unwrap(), f[2].parse::<usize>().unwrap());
        let want = match f[0] {
            "F" | "G" => {
                // a tie: the digit after the last is 5, and nothing follows it
                if fixed(f[0], b, d + 1).ends_with('5') && fixed(f[0], b, 1080)[..].trim_end_matches('0').len()
                    == fixed(f[0], b, d + 1).len() { ties += 1; }
                fixed(f[0], b, d)
            }
            "E" | "H" => {
                let w = exp(f[0], b, d);
                if w.split('e').nth(1) != exp(f[0], b, d + 20).split('e').nth(1) { carries += 1; }
                w
            }
            _ => { eprintln!("  bad row: {}", line); bad += 1; continue; }
        };
        n += 1;
        if want != f[3] {
            if bad < 8 { eprintln!("  got  {}\n  rust {}", line, want); }
            bad += 1;
        }
    }
    if end != Some(n) { eprintln!("  the end row says {:?}, {} rows read (cut)", end, n); std::process::exit(1); }
    if n < a[0] { eprintln!("  {} rows, below the floor {}", n, a[0]); std::process::exit(1); }
    if bad > 0 { eprintln!("  {} of {} rows differ from Rust", bad, n); std::process::exit(1); }
    if ties < a[1] || carries < a[1] { eprintln!("  only {} ties and {} decade carries (floor {})", ties, carries, a[1]); std::process::exit(1); }
    println!("rows={} mismatches=0, {} exact ties, {} decade carries", n, ties, carries);
}
EOF
if ! "$RUSTC" -O -o "$T/oracle" "$T/oracle.rs" > "$T/rustc.out" 2>&1; then
    echo "  SKIP (named): float_text_rustc_oracle — $RUSTC cannot build the oracle:"
    sed -n 1,5p "$T/rustc.out"
    exit 77
fi

cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/float_text.cyr"

var _ob[8192];
var _on = 0;
var _rows = 0;
var _rs = 0x9E3779B97F4A7C15;
var _p10: i64[10] = { 1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000 };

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
fn _rnd(): i64 {
    var s = _rs;
    s = s ^ (s << 13);
    s = s ^ (s >> 7);
    s = s ^ (s << 17);
    _rs = s;
    return s;
}
fn _below(k): i64 { return (_rnd() >> 1) % k; }
fn _ch(c): i64 { store8(&_ob + _on, c); _on = _on + 1; return 0; }
# one row: the bits, N and the text; `f32` 1 narrows the f64 x first
fn _row(x, f32w, d): i64 {
    if (_on > 60000) { _flush(); }
    var e = _rnd() & 1;
    if ((_rnd() & 1) == 1) { x = x ^ 0x8000000000000000; }
    if (f32w == 1) { x = f32_from(x); }
    var k = 70 - e;                        # F / E
    if (f32w == 1) { k = 71 + e; }         # G / H
    _ch(k); _ch(32);
    _on = _on + fmt_hex_buf(x, &_ob + _on);
    _ch(32);
    _on = _on + fmt_int_buf(d, &_ob + _on);
    _ch(32);
    if (k == 70) { _on = _on + fmt_float_fixed_buf(x, &_ob + _on, d); }
    if (k == 69) { _on = _on + fmt_float_exp_buf(x, &_ob + _on, d); }
    if (k == 71) { _on = _on + fmt_f32_fixed_buf(x, &_ob + _on, d); }
    if (k == 72) { _on = _on + fmt_f32_exp_buf(x, &_ob + _on, d); }
    _ch(10);
    _rows = _rows + 1;
    return 0;
}
fn _dec(): i64 {
    if (_below(64) == 0) { return 300 + _below(801); }
    if (_below(4) == 0) { return _below(41); }
    return _below(8);
}
fn run(): i64 {
    var i = 0;
    while (i < 40000) {
        var w = i & 1;
        # any bits: an f32's own patterns through the exact widening
        var x = _rnd();
        if (w == 1) { x = f32_to(x & 0xFFFFFFFF); }
        _row(x, w, _dec());
        # k / 10^j
        _row(f64_div(f64_from(_below(10000000)), f64_from(_p10[_below(8)])), w, _dec());
        # k + 1/2 over 2^j, at j decimals: the (j + 1)th decimal is a 5 and the last one
        var j = _below(7);
        _row(f64_div(f64_add(f64_from(_below(1 << 16)), 0x3FE0000000000000), f64_from(1 << j)), w, j);
        # just under a power of ten: 10^j - 10^-m
        j = _below(6);
        _row(f64_sub(f64_from(_p10[j]), f64_div(0x3FF0000000000000, f64_from(_p10[_below(7)]))), w, _below(5));
        # a power of two
        if (w == 1) { _row(f32_to(((1 + _below(254)) << 23)), w, _dec()); }
        else { _row((1 + _below(2046)) << 52, w, _dec()); }
        i = i + 1;
    }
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
    if "$T/oracle" 200000 2000 < "$T/rows.txt" > "$T/out.txt" 2> "$T/err.txt"; then
        echo "  axis 1: $(cat "$T/out.txt")"
    else
        _fail "axis 1: fmt_float_fixed / fmt_float_exp / fmt_f32_fixed / fmt_f32_exp against rustc:"
        cut -c1-300 "$T/err.txt"
    fi
fi

# --- axis 3 ---
printf 'F 4004000000000000 0 2\nZ 1\n' | "$T/oracle" 1 0 > /dev/null 2>&1 || _fail "axis 3: the oracle refused a right row"
printf 'F 4004000000000000 0 3\nZ 1\n' | "$T/oracle" 1 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a half rounded up"
printf 'F fff8000000000000 2 -NaN\nZ 1\n' | "$T/oracle" 1 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a signed NaN"
printf 'F 4004000000000000 0 2\n' | "$T/oracle" 1 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a cut stream"
printf 'F 4004000000000000 0 2\nZ 1\n' | "$T/oracle" 2 0 > /dev/null 2>&1 && _fail "axis 3: the oracle passed a stream below the floor"
printf 'F 4004000000000000 0 2\nZ 1\n' | "$T/oracle" 1 1 > /dev/null 2>&1 && _fail "axis 3: the oracle passed rows with no decade carry"

if [ "$FAILS" -ne 0 ]; then
    echo "FAIL: float_text_rustc_oracle: $FAILS check(s) failed"
    exit 1
fi
echo "PASS: float_text_rustc_oracle — the fixed and the exponent text are rustc's, byte for byte"
