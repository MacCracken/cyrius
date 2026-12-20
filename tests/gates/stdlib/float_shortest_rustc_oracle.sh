#!/bin/sh
# tests/gates/stdlib/float_shortest_rustc_oracle.sh — 6.7.23
# (issues/archived/2026-11-13-derive-debug-and-shortest-float-digits.md).
#
# lib/float_text.cyr's shortest texts: fmt_float_debug is rustc's `{:?}`, fmt_float_display its `{}`,
# fmt_float_serde serde_json's text, fmt_float_digits_buf their digits, and the fmt_f32_* twins an f32's, BYTE FOR
# BYTE. Every expected text comes from rustc, through a Rust oracle built here.
#   axis 1  lib/float_text.cyr and lib/bayan.cyr, whose digit core it shares the method of, compile in one program in
#           either order with no duplicate name, and the program runs. Needs no rustc.
#   axis 2  a cyrius driver prints 320,000 rows `<kind> <bits> <text>`, 40,000 of each kind: any bits, k / 10^j
#           decimals, powers of two (the gap below is half the gap above), m * 2^e with a short m (where the exact ties
#           are), powers of ten with their neighbours (both thresholds among them), and subnormals. The oracle prints the
#           same bits and fails on any difference, a count below the floor, or a cut stream. serde_json is no part of
#           rustc: its text is laid out here from digits taken by its rule — of the shortest length, the closest to
#           the exact value, a tie to the even one (`{:.Ne}`, unless that does not read back) — which agrees with the real
#           serde_json (1.0.154, zmij 1.0.23) on every row of tests/data/floattext/.
#   axis 3  ANTI-VACUOUS on the rows: at least 100 serde rows are exact ties, where the two rules differ.
#   axis 4  ANTI-VACUOUS on the oracle: it fails a tie taken the other way, `1` for `1.0`, a signed NaN, a cut stream
#           and one below the floor, and passes right rows.
# No rustc (on PATH or ~/.cargo/bin), or one that cannot build: axis 1 alone, then SKIP by name (exit 77). Honours $CYCC.
#
# MUTATION PROOF (`cyrius run programs/dev/mutate.cyr tests/gates/stdlib/float_shortest_rustc_oracle.sh` replays it; its
# HOME is a scratch one, so the driver sets RUSTUP_HOME to the real ~/.rustup), each one alone;
# tests/tcyr/crossos/float_text_shortest.tcyr is RED on every one of axis 2's too:
# mutant: fts-tie-up lib/float_text.cyr _ftx_shortest "if (half == 0 && tie_even == 1) { next = d & 1; }" => "" -> "axis 2"
# mutant: fts-even-gap lib/float_text.cyr _ftx_shortest "if (f == hidden && e > emin) {" => "if (f == 0) {" -> "axis 2"
# mutant: fts-bounds-open lib/float_text.cyr _ftx_shortest "var even = 1 - (f & 1);" => "var even = 0;" -> "axis 2"
# mutant: fts-first-digit lib/float_text.cyr _ftx_shortest "if (_ftx_bn_cmp(&t, &s) > 0 - even) { _ftx_bn_mul(&s, 10); k = k + 1; }" => "" -> "axis 2"
# mutant: fts-f32-subnormal lib/float_text.cyr _ftx_digits "if (e + cut < 0 - 149) { cut = 0 - 149 - e; }" => "" -> "axis 2"
# mutant: fts-serde-f32-range lib/float_text.cyr _ftx_short "lo = 0 - 6; hi = 12;" => "" -> "axis 2"
# mutant: fts-bayan-name lib/float_text.cyr - "fn _ftx_bn_mul(" => "fn _dsf_bn_mul_pow10(a, k): i64 { return a + k; }\nfn _ftx_bn_mul(" -> "axis 1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: float_shortest_rustc_oracle: cannot cd to $ROOT"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: float_shortest_rustc_oracle: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: float_shortest_rustc_oracle: no compiler at $CC"; exit 1; }

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# --- axis 1 ---
PRE='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/result.cyr"
include "lib/fnptr.cyr"
include "lib/io.cyr"
include "lib/math.cyr"'
# 42 when both print 2^-25 as serde_json does: each kept its own digit core
MAIN='var a[32];
var b[32];
fn run(): i64 {
    var n = fmt_float_serde_buf(0x3E60000000000000, &a);
    if (bayan_f64_to_json_serde(0x3E60000000000000, &b) != n) { return 1; }
    if (memeq(&a, &b, n) == 0) { return 2; }
    if (memeq(&a, "2.9802322387695312e-8", 21) == 0) { return 3; }
    return 42;
}
syscall(SYS_EXIT, run());'
both() {
    printf '%s\ninclude "lib/%s.cyr"\ninclude "lib/%s.cyr"\n%s\n' "$PRE" "$1" "$2" "$MAIN" > "$T/both.cyr"
    if ! "$CC" < "$T/both.cyr" > "$T/both" 2> "$T/both.err" || [ ! -s "$T/both" ]; then
        _fail "axis 1: $1 then $2 does not compile: $(grep -m2 '^error' "$T/both.err")"
        return
    fi
    if grep -E 'duplicate (fn|symbol|var)' "$T/both.err" > "$T/both.dup"; then
        _fail "axis 1: $1 then $2 share a name: $(sed -n 1,3p "$T/both.dup")"
    fi
    chmod +x "$T/both"
    BRC=0; "$T/both" || BRC=$?
    [ "$BRC" -eq 42 ] || _fail "axis 1: $1 then $2: the program exits $BRC, want 42"
}
both float_text bayan
both bayan float_text
[ "$FAILS" -eq 0 ] && echo "  axis 1: float_text and bayan share no name, in either order"

RUSTC=""
if command -v rustc > /dev/null 2>&1; then RUSTC=rustc
elif [ -x "${HOME:-/nonexistent}/.cargo/bin/rustc" ]; then RUSTC="$HOME/.cargo/bin/rustc"
fi
_no_oracle() {
    if [ "$FAILS" -ne 0 ]; then echo "FAIL: float_shortest_rustc_oracle: $FAILS check(s) failed"; exit 1; fi
    echo "  SKIP (named): float_shortest_rustc_oracle axes 2-4 — $1"
    exit 77
}
[ -n "$RUSTC" ] || _no_oracle "no rustc (on PATH or ~/.cargo/bin)"

cat > "$T/oracle.rs" <<'EOF'
// oracle <floor> <ties>: read driver rows on stdin, print each row's bits, fail on any difference, on fewer than
// <floor> rows of any kind, on fewer than <ties> serde rows whose digits are not rustc's own, or on a cut stream.
use std::collections::BTreeMap;
use std::io::{self, BufRead};

// `d.ddde<x>` as its digits and x
fn parts(t: &str) -> (String, i32) {
    let (m, x) = t.split_once('e').unwrap();
    (m.replace('.', ""), x.parse().unwrap())
}
// serde_json's text of |x| > 0: rustc's shortest digits as `up`; `at(n)` is the exact value rounded half to even to
// n digits, `back` whether a text reads back to x
fn serde(up: &str, at: &dyn Fn(usize) -> String, back: &dyn Fn(&str) -> bool, lo: i32, hi: i32) -> (String, bool) {
    let (ud, _) = parts(up);
    let near = at(ud.len());
    let pick = if back(&near) { near.as_str() } else { up };
    let (d, x) = parts(pick);
    let d = d.trim_end_matches('0');
    let n = d.len() as i32;
    let t = if x < lo || x > hi {
        let m = if n > 1 { format!("{}.{}", &d[..1], &d[1..]) } else { d.to_string() };
        format!("{}e{}{}", m, if x > 0 { "+" } else { "" }, x)
    } else if x < 0 {
        format!("0.{}{}", "0".repeat((-x - 1) as usize), d)
    } else if n > x + 1 {
        format!("{}.{}", &d[..(x + 1) as usize], &d[(x + 1) as usize..])
    } else {
        format!("{}{}.0", d, "0".repeat((x + 1 - n) as usize))
    };
    (t, d != ud)
}
fn signed(neg: bool, t: &str) -> String { format!("{}{}", if neg { "-" } else { "" }, t) }

fn main() {
    let a: Vec<u64> = std::env::args().skip(1).map(|s| s.parse().unwrap()).collect();
    let (mut n, mut bad, mut ties, mut end) = (0u64, 0u64, 0u64, None);
    let mut kinds: BTreeMap<char, u64> = "DPSUdpsu".chars().map(|c| (c, 0)).collect();
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let f: Vec<&str> = line.split(' ').collect();
        if f[0] == "Z" { end = f.get(1).and_then(|s| s.parse::<u64>().ok()); continue; }
        let k = f[0].chars().next().unwrap_or(' ');
        if f.len() != 3 || !kinds.contains_key(&k) { eprintln!("  bad row: {}", line); bad += 1; continue; }
        let b = u64::from_str_radix(f[1], 16).unwrap();
        let (x, y) = (f64::from_bits(b), f32::from_bits(b as u32));
        let want = match k {
            'D' => format!("{:?}", x),
            'P' => format!("{}", x),
            'U' => format!("{:e}", x.abs()).replace('.', ""),
            'd' => format!("{:?}", y),
            'p' => format!("{}", y),
            'u' => format!("{:e}", y.abs()).replace('.', ""),
            'S' if !x.is_finite() => "null".to_string(),
            's' if !y.is_finite() => "null".to_string(),
            'S' if x == 0.0 => signed(x.is_sign_negative(), "0.0"),
            's' if y == 0.0 => signed(y.is_sign_negative(), "0.0"),
            'S' => {
                let v = x.abs();
                let (t, tie) = serde(&format!("{:e}", v), &|n| format!("{:.*e}", n - 1, v),
                    &|t| t.parse::<f64>().unwrap() == v, -5, 15);
                if tie { ties += 1; }
                signed(x < 0.0, &t)
            }
            _ => {
                let v = y.abs();
                let (t, tie) = serde(&format!("{:e}", v), &|n| format!("{:.*e}", n - 1, v),
                    &|t| t.parse::<f32>().unwrap() == v, -6, 12);
                if tie { ties += 1; }
                signed(y < 0.0, &t)
            }
        };
        n += 1;
        *kinds.get_mut(&k).unwrap() += 1;
        if want != f[2] {
            if bad < 8 { eprintln!("  got  {}\n  rust {}", line, want); }
            bad += 1;
        }
    }
    if end != Some(n) { eprintln!("  the end row says {:?}, {} rows read (cut)", end, n); std::process::exit(1); }
    if bad > 0 { eprintln!("  {} of {} rows differ from Rust", bad, n); std::process::exit(1); }
    if n < a[0] { eprintln!("  {} rows, below the floor {}", n, a[0]); std::process::exit(1); }
    if kinds.values().any(|&c| c < a[0] / 8) { eprintln!("  a kind below {} rows: {:?}", a[0] / 8, kinds); std::process::exit(1); }
    if ties < a[1] { eprintln!("  only {} ties (floor {})", ties, a[1]); std::process::exit(1); }
    println!("rows={} mismatches=0, {} exact ties", n, ties);
}
EOF
if ! "$RUSTC" -O -o "$T/oracle" "$T/oracle.rs" > "$T/rustc.out" 2>&1; then
    sed -n 1,5p "$T/rustc.out"
    _no_oracle "$RUSTC cannot build the oracle"
fi

cat > "$T/drv.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/float_text.cyr"
include "lib/math.cyr"

var _ob[65536];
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
fn _row(k, x): i64 {
    if (_on > 60000) { _flush(); }
    var d = &_ob + _on;
    store8(d, k);
    store8(d + 1, 32);
    d = d + 2 + fmt_hex_buf(x, d + 2);
    store8(d, 32);
    d = d + 1;
    var ex = 0;
    var n = 0;
    if (k == 68) { n = fmt_float_debug_buf(x, d); }
    if (k == 80) { n = fmt_float_display_buf(x, d); }
    if (k == 83) { n = fmt_float_serde_buf(x, d); }
    if (k == 100) { n = fmt_f32_debug_buf(x, d); }
    if (k == 112) { n = fmt_f32_display_buf(x, d); }
    if (k == 115) { n = fmt_f32_serde_buf(x, d); }
    if (k == 85 || k == 117) {             # the digits, then their exponent; rustc's words if none
        if (k == 85) { n = fmt_float_digits_buf(x, d, 0, &ex); }
        else { n = fmt_f32_digits_buf(x, d, 0, &ex); }
        if (n == 0 && k == 85) { n = fmt_float_display_buf(x & 0x7FFFFFFFFFFFFFFF, d); }
        elif (n == 0) { n = fmt_f32_display_buf(x & 0x7FFFFFFF, d); }
        else {
            store8(d + n, 101);
            n = n + 1;
            n = n + fmt_int_buf(ex, d + n);
        }
    }
    store8(d + n, 10);
    _on = d + n + 1 - &_ob;
    _rows = _rows + 1;
    return 0;
}
# one value in all four texts of its width
fn _four(x, w): i64 {
    if (w == 1) { _row(100, x); _row(112, x); _row(115, x); return _row(117, x); }
    _row(68, x);
    _row(80, x);
    _row(83, x);
    return _row(85, x);
}
fn _pow10(k): i64 {
    var t[16];
    store8(&t, 49);
    store8(&t + 1, 101);
    return f64_parse_n(&t, 2 + fmt_int_buf(k, &t + 2));
}
fn run(): i64 {
    var i = 0;
    while (i < 80000) {
        var w = i & 1;
        var c = (i >> 1) & 7;
        var x = _rnd();                                                            # 0-1: any bits
        if (c == 2 || c == 3) { x = f64_div(f64_from(_below(10000000)), f64_from(_below(7) * 999 + 1)); }
        if (c == 3) { x = f64_mul(f64_from(_below(10000000)), _pow10(0 - _below(12))); }
        if (w == 1 && (c == 2 || c == 3)) { x = f32_from(x); }
        if (w == 0) {
            if (c == 4) { x = _below(2047) << 52; }                                # a power of two, or 0
            if (c == 5) { x = (_below(2047) << 52) | (_below(1024) << 42); }       # a short m, half of them
            if (c == 5 && (i & 16) == 0) { x = ((997 + _below(18)) << 52) | (_below(1024) << 42); }   # where the ties are
            if (c == 6) { x = _pow10(_below(632) - 323) + _below(5) - 2; }         # a power of ten, 2 ulps about
            if (c == 7) { x = _rnd() >> (12 + _below(52)); }                       # a subnormal
        } else {
            if (c == 4) { x = _below(255) << 23; }
            if (c == 5) { x = (_below(255) << 23) | (_below(1024) << 13); }
            if (c == 5 && (i & 16) == 0) { x = ((114 + _below(17)) << 23) | (_below(1024) << 13); }
            if (c == 6) { x = f32_from(_pow10(_below(84) - 45)) + _below(5) - 2; }
            if (c == 7) { x = (_rnd() & 0x7FFFFF) >> _below(23); }
            x = x & 0xFFFFFFFF;
        }
        if ((_rnd() & 3) == 0) {
            if (w == 1) { x = x ^ 0x80000000; } else { x = x ^ 0x8000000000000000; }
        }
        _four(x, w);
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
    # --- axes 2 and 3 ---
    "$T/drv" > "$T/rows.txt" || _fail "axis 2: the driver failed"
    if "$T/oracle" 320000 100 < "$T/rows.txt" > "$T/out.txt" 2> "$T/err.txt"; then
        echo "  axis 2: $(cat "$T/out.txt")"
    else
        _fail "axis 2: the shortest texts against rustc:"
        cut -c1-300 "$T/err.txt"
    fi
fi

# --- axis 4 --- (eight rows, one of each kind; the floor is per kind)
good() {
    printf 'D 3ff0000000000000 1.0\nP 4341c37937e08000 10000000000000000\nS 3e60000000000000 2.9802322387695312e-8\n'
    printf 'U 3e60000000000000 29802322387695313e-8\nd 3dcccccd 0.1\np 80000000 -0\ns 5368d4a5 1000000000000.0\nu 1 1e-45\n'
}
good | { cat; echo 'Z 8'; } | "$T/oracle" 8 1 > /dev/null 2>&1 || _fail "axis 4: the oracle refused right rows"
bad() {
    if good | sed "$1" | { cat; echo "Z 8"; } | "$T/oracle" 8 1 > /dev/null 2>&1; then
        _fail "axis 4: the oracle passed $2"
    fi
}
bad 's/5312e-8/5313e-8/' "a serde tie rounded up"
bad 's/^U \(.*\)3e-8/U \12e-8/' "a Rust tie rounded to even"
bad 's/ 1\.0$/ 1/' "1 for the {:?} of 1.0"
bad 's/^D .*/D fff8000000000000 -NaN/' "a signed NaN"
bad 's/1000000000000\.0/1e+12/' "an f32 past serde_json's threshold"
good | "$T/oracle" 8 1 > /dev/null 2>&1 && _fail "axis 4: the oracle passed a cut stream"
good | { cat; echo 'Z 8'; } | "$T/oracle" 16 1 > /dev/null 2>&1 && _fail "axis 4: the oracle passed a stream below the floor"
good | { cat; echo 'Z 8'; } | "$T/oracle" 8 2 > /dev/null 2>&1 && _fail "axis 4: the oracle passed rows with too few ties"

if [ "$FAILS" -ne 0 ]; then
    echo "FAIL: float_shortest_rustc_oracle: $FAILS check(s) failed"
    exit 1
fi
echo "PASS: float_shortest_rustc_oracle — the shortest digits and their three texts are rustc's and serde_json's"
