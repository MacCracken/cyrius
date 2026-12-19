#!/bin/sh
# tests/gates/frontend/derive_debug_rustc_oracle.sh — 6.7.23
# (issues/2026-11-13-derive-debug-and-shortest-float-digits.md; D29, D30).
#
# `#derive(Debug)` writes what rustc's `#[derive(Debug)]` prints for the same type and value, `{:?}` and `{:#?}`, BYTE FOR
# BYTE. No expected text is written here: the two programs declare the same types, build the same values from the same
# numbers, and print them.
#   axis 1  named, unit and tuple structs, unit and data-carrying variants, nested four deep; Vecs, Vecs of Vecs, arrays and
#           tuples, empty ones too; every integer width at both ends; bool; f64 and f32; strings with every ASCII byte
#   axis 2  2,000 rows of drawn values through one struct of every kind, in both forms
#   axis 3  ANTI-VACUOUS: the rows are counted, and a stream with one byte changed or its last row cut is found
# No rustc (on PATH or ~/.cargo/bin), or one that cannot build: SKIP by name (exit 77). Honours $CYCC.
# What Rust escapes and Debug here does not (a character that does not print for a reason but its being a control one) is
# in the guide, and no row holds one. Rust prints no raw pointer and no `null`: tests/tcyr/crossos/derive_debug.tcyr does.
#
# MUTATION PROOF (`cyrius run programs/dev/mutate.cyr tests/gates/frontend/derive_debug_rustc_oracle.sh`; its HOME is a scratch
# one, so a rustup rustc needs RUSTUP_HOME set to the real ~/.rustup):
# mutant: dbg-no-comma src/frontend/lex/pp/debug.cyr PP_DBG_LAYOUT "elif (alt != 0) { r = str_builder_putc_a(a, sb, 44); r" => "elif (alt != 0) { r" -> "axis 1"
# mutant: dbg-flat src/frontend/lex/pp/debug.cyr PP_DBG_BYADDR "_alt, _lv + 1" => "_alt, _lv" -> "axis 1"
# mutant: dbg-unsigned src/frontend/lex/pp/debug.cyr PP_DBG_HELPER "PP_DLOAD_EXPR(out, op, \"p\", w, 0, b > 32)" => "PP_DLOAD_EXPR(out, op, \"p\", w, 0, 1)" -> "axis 1"
# mutant: dbg-u64 src/frontend/lex/pp/debug.cyr PP_DBG_KIND "{ return 512; }" => "{ return 32; }" -> "axis 1"
# mutant: dbg-hex src/frontend/lex/pp/debug.cyr PP_DBG_QUOTE "if (e > 15) {" => "if (e >= 0) {" -> "axis 1"
# mutant: dbg-del src/frontend/lex/pp/debug.cyr PP_DBG_QUOTE "c < 127" => "c < 128" -> "axis 1"
# mutant: dbg-list-brackets src/frontend/lex/pp/debug.cyr PP_DBG_LAYOUT "if (n == 0) { r = str_builder_putc_a(a, sb, c); }" => "if (n == 0) { r = 0; }" -> "axis 1"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$PWD/$CC" ;; esac
G=derive_debug_rustc_oracle
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
skip() { echo "  SKIP (named): $G — $1"; exit 77; }
RUSTC=""
if command -v rustc > /dev/null 2>&1; then RUSTC=rustc
elif [ -x "${HOME:-/nonexistent}/.cargo/bin/rustc" ]; then RUSTC="$HOME/.cargo/bin/rustc"
fi
[ -n "$RUSTC" ] || skip "no rustc (on PATH or ~/.cargo/bin)"

cat > "$T/o.rs" <<'EOF'
#![allow(dead_code)]
#[derive(Debug, Clone)] struct Unit;
#[derive(Debug, Clone)] struct DVec3(f64, f64, f64);
#[derive(Debug, Clone)] struct PowerLaw { consistency: f64, power_index: f64 }
#[derive(Debug, Clone, Copy)] enum Regime { Laminar, Turbulent }
#[derive(Debug, Clone)] enum Fluid { Newton, Law(PowerLaw), Wet(f64), Many(Vec<Regime>), At(DVec3), Reg(Regime) }
#[derive(Debug, Clone)] struct Node { id: i32, kids: Vec<Node> }
#[derive(Debug, Clone)] struct Deep { law: Fluid, rows: Vec<Vec<f64>>, nodes: Vec<Node>, pair: [DVec3; 2], u: Unit, none: [i64; 0] }
#[derive(Debug, Clone)]
struct All { a: i8, b: i16, c: i32, d: i64, e: u8, f: u16, g: u32, h: u64, o: bool, x: f64, y: f32, t: (i64, f64, bool), s: String,
    ab: [i16; 3], af: [f32; 2], v: Vec<i64>, w: Vec<u64>, q: Vec<bool>, z: Vec<String>, k: Regime, l: Fluid }
fn show<T: std::fmt::Debug>(n: &mut u64, v: &T) { println!("{:?}", v); println!("{:#?}", v); *n += 1; }
fn rnd(s: &mut u64) -> u64 { *s ^= *s << 13; *s ^= *s >> 7; *s ^= *s << 17; *s }
fn main() {
    let mut n = 0u64;
    show(&mut n, &Unit);
    show(&mut n, &DVec3(1.0, -2.5, 0.0));
    show(&mut n, &Fluid::Newton);
    show(&mut n, &Fluid::Law(PowerLaw { consistency: 0.5, power_index: 0.8 }));
    show(&mut n, &Fluid::Wet(0.1));
    show(&mut n, &Fluid::Many(vec![]));
    show(&mut n, &Fluid::Many(vec![Regime::Laminar, Regime::Turbulent]));
    show(&mut n, &Fluid::At(DVec3(0.5, 0.25, 0.125)));
    show(&mut n, &Fluid::Reg(Regime::Turbulent));
    let kid = Node { id: -2, kids: vec![] };
    let mid = Node { id: 2, kids: vec![kid.clone(), kid.clone()] };
    show(&mut n, &Deep { law: Fluid::At(DVec3(1.0, 2.0, 3.0)), rows: vec![vec![], vec![1.5, 2.5]],
        nodes: vec![Node { id: 1, kids: vec![mid, kid] }], pair: [DVec3(0.0, 0.0, 0.0), DVec3(7.0, 8.0, 9.0)], u: Unit, none: [] });
    let mut a = All { a: i8::MIN, b: i16::MIN, c: i32::MIN, d: i64::MIN, e: u8::MAX, f: u16::MAX, g: u32::MAX, h: u64::MAX, o: true,
        x: 0.0, y: 0.0, t: (0, 0.0, false), s: (0u8..128).map(|c| c as char).collect(), ab: [0; 3], af: [0.0; 2], v: vec![], w: vec![],
        q: vec![], z: vec![], k: Regime::Laminar, l: Fluid::Newton };
    show(&mut n, &a);
    let mut s = 0x9E3779B97F4A7C15u64;
    for i in 0..2000u64 {
        let r = rnd(&mut s);
        a.a = r as i8; a.b = r as i16; a.c = r as i32; a.d = r as i64; a.e = r as u8; a.f = r as u16; a.g = r as u32; a.h = r;
        a.o = r & 1 == 1;
        a.x = f64::from_bits(rnd(&mut s)); a.y = f32::from_bits(rnd(&mut s) as u32);
        a.t = (-(i as i64), i as f64 / 8.0, r & 2 == 2);
        a.s = (0..r % 9).map(|j| ((r >> (j * 7)) & 127) as u8 as char).collect();
        a.ab = [r as i16, (r >> 16) as i16, (r >> 32) as i16];
        a.af = [f32::from_bits(r as u32), i as f32];
        a.v = (0..i % 4).map(|j| (r >> j) as i64).collect();
        a.w = (0..i % 3).map(|j| r >> j).collect();
        a.q = (0..i % 5).map(|j| (r >> j) & 1 == 1).collect();
        a.z = (0..i % 3).map(|j| "ab\n".repeat(j as usize)).collect();
        a.k = if r & 4 == 4 { Regime::Turbulent } else { Regime::Laminar };
        a.l = match i % 4 { 0 => Fluid::Newton, 1 => Fluid::Wet(i as f64 / 3.0), 2 => Fluid::Many(vec![a.k; (i % 3) as usize]),
            _ => Fluid::At(DVec3(i as f64, -0.0, 1e16)) };
        show(&mut n, &a);
    }
    println!("rows {}", n);
}
EOF
if ! "$RUSTC" -O -o "$T/o" "$T/o.rs" > "$T/rustc.out" 2>&1; then sed -n 1,5p "$T/rustc.out"; skip "$RUSTC cannot build the oracle"; fi
"$T/o" > "$T/rust.txt" || skip "the oracle does not run"

cat > "$T/d.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/float_text.cyr"
include "lib/str.cyr"
include "lib/alloc.cyr"
include "lib/vec.cyr"
include "lib/fnptr.cyr"
include "lib/result.cyr"
include "lib/hashmap.cyr"
include "lib/io.cyr"
include "lib/bayan.cyr"
#derive(Debug)
struct Unit { }
#derive(Serialize, array)
#derive(Debug, name = "DVec3")
struct V3 { x: f64; y: f64; z: f64; }
#derive(Debug)
struct PowerLaw { consistency: f64; power_index: f64; }
#derive(Debug)
enum Regime { Laminar; Turbulent; }
#derive(Debug)
enum Fluid: union { Newton(); Law(PowerLaw); Wet(f64); Many(Vec<Regime>); At(V3); Reg(Regime); }
#derive(Debug)
struct Node { id: i32; kids: Vec<Node>; }
#derive(Debug)
struct Deep { law: Fluid; rows: Vec<Vec<f64>>; nodes: Vec<Node>; pair: V3[2]; u: Unit; none: Vec<i64>; }
#derive(Debug)
struct All { a: i8; b: i16; c: i32; d: i64; e: u8; f: u16; g: u32; h: u64; o: bool; x: f64; y: f32; t: (i64, f64, bool); s: Str;
    ab: i16[3]; af: f32[2]; v: Vec<i64>; w: Vec<u64>; q: Vec<bool>; z: Vec<Str>; k: Regime; l: Fluid; }
var n = 0;
var sb = 0;
fn show(f, p): i64 {
    store64(sb + 8, 0);
    if ((fncall3(f, p, sb, 0) | str_builder_putc(sb, 10) | fncall3(f, p, sb, 1) | str_builder_putc(sb, 10)) != 0) { syscall(60, 9); }
    var at = load64(sb);
    var left = load64(sb + 8);
    while (left > 0) { var w = syscall(SYS_WRITE, 1, at, left); if (w <= 0) { syscall(60, 8); } at = at + w; left = left - w; }
    n = n + 1;
    return 0;
}
var seed = 0x9E3779B97F4A7C15;
fn rnd(): i64 { seed = seed ^ (seed << 13); seed = seed ^ (seed >> 7); seed = seed ^ (seed << 17); return seed; }
fn v3(x: f64, y: f64, z: f64): V3 { var v: V3; v.x = x; v.y = y; v.z = z; return v; }
fn law(x: f64, y: f64): PowerLaw { var p: PowerLaw; p.consistency = x; p.power_index = y; return p; }
fn fl(i, k, g): Fluid {
    if (i == 0) { return Newton(); }
    if (i == 1) { return Wet(f64_div(f64_from(k), 3.0)); }
    var m = vec_new();
    for (var j = 0; j < k % 3; j += 1) { vec_push(m, g); }
    return Many(m);
}
fn one(p: *Fluid): i64 { return show(&Fluid_debug, p); }
fn main(): i64 {
    sb = str_builder_new();
    var u: Unit;
    show(&Unit_debug, &u);
    var v = v3(1.0, 0.0 - 2.5, 0.0); show(&V3_debug, &v);
    var f = Newton(); one(&f);
    f = Law(law(0.5, 0.8)); one(&f);
    f = Wet(0.1); one(&f);
    var m = vec_new(); f = Many(m); one(&f);
    vec_push(m, Laminar); vec_push(m, Turbulent); one(&f);
    f = At(v3(0.5, 0.25, 0.125)); one(&f);
    f = Reg(Turbulent); one(&f);
    var kid: Node; kid.id = 0 - 2; kid.kids = vec_new();
    var mid: Node; mid.id = 2; mid.kids = vec_new(); vec_push(mid.kids, &kid); vec_push(mid.kids, &kid);
    var top: Node; top.id = 1; top.kids = vec_new(); vec_push(top.kids, &mid); vec_push(top.kids, &kid);
    var d: Deep;
    memset(&d, 0, sizeof(Deep));
    d.law = At(v3(1.0, 2.0, 3.0));
    d.rows = vec_new(); vec_push(d.rows, vec_new()); m = vec_new(); vec_push(m, 1.5); vec_push(m, 2.5); vec_push(d.rows, m);
    d.nodes = vec_new(); vec_push(d.nodes, &top);
    store64(&d + offsetof(Deep, pair) + 24, 7.0); store64(&d + offsetof(Deep, pair) + 32, 8.0); store64(&d + offsetof(Deep, pair) + 40, 9.0);
    show(&Deep_debug, &d);
    var at = alloc(sizeof(All));
    memset(at, 0, sizeof(All));
    var all: *All = at;
    all.a = 128; all.b = 32768; all.c = 2147483648; all.d = 1 << 63; all.e = 255; all.f = 65535; all.g = 0 - 1; all.h = 0 - 1; all.o = true;
    var asc = alloc(128);
    for (var i = 0; i < 128; i += 1) { store8(asc + i, i); }
    all.s = str_new(asc, 128);
    show(&All_debug, all);
    for (var i = 0; i < 2000; i += 1) {
        var r = rnd();
        all.a = r; all.b = r; all.c = r; all.d = r; all.e = r; all.f = r; all.g = r; all.h = r; all.o = (r & 1) == 1;
        store64(at + offsetof(All, x), rnd()); store32(at + offsetof(All, y), rnd());
        var t = at + offsetof(All, t);
        store64(t, 0 - i); store64(t + 8, f64_div(f64_from(i), 8.0)); store64(t + 16, (r >> 1) & 1);
        var b = alloc(9);
        var k = r % 9;
        if (r < 0) { k = ((r >> 1) % 9 * 2 + (r & 1)) % 9; }   # Rust's r is unsigned
        for (var j = 0; j < k; j += 1) { store8(b + j, (r >> (j * 7)) & 127); }
        all.s = str_new(b, k);
        all.ab[0] = r; all.ab[1] = r >> 16; all.ab[2] = r >> 32;
        store32(at + offsetof(All, af), r); store32(at + offsetof(All, af) + 4, f32_from(f64_from(i)));
        all.v = vec_new(); for (var j = 0; j < i % 4; j += 1) { vec_push(all.v, r >> j); }
        all.w = vec_new(); for (var j = 0; j < i % 3; j += 1) { vec_push(all.w, r >> j); }
        all.q = vec_new(); for (var j = 0; j < i % 5; j += 1) { vec_push(all.q, (r >> j) & 1); }
        all.z = vec_new(); for (var j = 0; j < i % 3; j += 1) { if (j == 0) { vec_push(all.z, str_from("")); } else { vec_push(all.z, str_from("ab\n")); } }
        all.k = (r >> 2) & 1;
        if (i % 4 == 3) { var w = v3(f64_from(i), 0.0, 0.0); store64(&w + 8, 1 << 63); store64(&w + 16, 0x4341C37937E08000); all.l = At(w); }
        else { all.l = fl(i % 4, i, all.k); }
        show(&All_debug, all);
    }
    print("rows ", 5); print_num(n); println("");
    return 0;
}
var rc = main();
syscall(60, rc);
EOF
if ! "$CC" < "$T/d.cyr" > "$T/d" 2> "$T/d.err" || [ ! -s "$T/d" ]; then
    echo "FAIL: $G: the cyrius program does not compile: $(grep -m2 '^error' "$T/d.err")"; exit 1
fi
chmod +x "$T/d"
drc=0; "$T/d" > "$T/cyr.txt" || drc=$?
[ "$drc" -eq 0 ] || bad "axis 1: the cyrius program exits $drc"
# the array of none is a Vec of none here: cyrius has no T[0]
if cmp -s "$T/rust.txt" "$T/cyr.txt"; then echo "  axes 1, 2: $(tail -1 "$T/cyr.txt") in both forms, $(wc -c < "$T/cyr.txt" | tr -d ' ') bytes, rustc's"
else
    l=$(cmp "$T/rust.txt" "$T/cyr.txt" | sed 's/.*line //'); ax="axis 2"
    [ "${l:-999999}" -le 600 ] && ax="axis 1"
    bad "$ax: line ${l:-?} differs: rustc '$(sed -n "${l:-1}p" "$T/rust.txt" | cut -c1-160)', here '$(sed -n "${l:-1}p" "$T/cyr.txt" | cut -c1-160)'"
fi
[ "$(tail -1 "$T/rust.txt")" = "rows 2011" ] || bad "axis 3: the oracle says '$(tail -1 "$T/rust.txt")', want 'rows 2011'"
sed '$d' "$T/rust.txt" > "$T/cut.txt"; cmp -s "$T/cut.txt" "$T/cyr.txt" && bad "axis 3: a cut stream passes"
sed '1s/Unit/unit/' "$T/rust.txt" > "$T/one.txt"; cmp -s "$T/one.txt" "$T/cyr.txt" && bad "axis 3: a changed byte passes"
if [ "$fails" -ne 0 ]; then echo "FAIL: $G: $fails check(s) failed"; exit 1; fi
echo "PASS: $G"
