#!/usr/bin/env bash
# Repro: five float mixes that compile with no diagnostic at 6.7.18 and compute on the wrong bits, and a warning whose
# text names the wrong type, beside two forms that do warn (kinds 0 and 5). Each form is one fn on one line, so a
# diagnostic on it names that line; the tag at the end of the line (`# F1a`) is how this script finds it. The tags:
#   F1x  an f32 compared with a non-f32 right operand (item 1)
#   F2x  an integer left of an f32 (item 2)
#   F3x  an f32 value into an f64 slot (item 3)
#   F4x  an integer constant passed to a float builtin's float parameter (item 4)
#   F5x  `%` with a float left operand (item 5)
#   W6   `d < x` with x an f32: it warns, but says "f64 and integer" (item 6)
#   C0, C5  controls: kinds 0 and 5 warn (they prove the type check is on)
#   N1a, N1b, N4  exact forms that must stay silent (literal 0, `f32_from(0.5)`, `f64_from(7)`)
# A form is fixed when it is diagnosed or when its value is right. Exits 1 while any F form is silent and wrong or W6's
# text still says "integer"; 2 when the build fails or a control is silent; 3 when an N form warns; 0 when fixed.
#
#   bash docs/development/issues/repros/2026-12-09-f32-comparison-and-other-float-mixes-are-not-diagnosed.sh; echo $?
set -u
root=$(cd "$(dirname "$0")/../../../.." && pwd)
w=$root/build/upstream-repros/f32-float-mixes
rm -rf "$w"
mkdir -p "$w"
cat > "$w/m.cyr" <<'CYR'
# x, y, a, b: f32; d, e: f64; n: i64. One form per line; the tag ends the line.
struct RpR { w: f64; }

fn f1a(x: f32): i64 { return x < 0.5; }                                                      # F1a
fn f1b(x: f32): i64 { return x == 0.5; }                                                     # F1b
fn f1c(x: f32): i64 { return x < 1; }                                                        # F1c
fn f1d(x: f32, n: i64): i64 { return x < n; }                                                # F1d
fn f1e(x: f32, d: f64): i64 { return x < d; }                                                # F1e
fn f1f(x: f32, d: f64): i64 { return x == d; }                                               # F1f
fn f2a(n: i64, x: f32): i64 { return n < x; }                                                # F2a
fn f2b(n: i64, x: f32): i64 { var r: f32 = n * x; return load64(&r) & 0xFFFFFFFF; }          # F2b
fn f2c(x: f32): i64 { var r: f32 = 2 * x; return load64(&r) & 0xFFFFFFFF; }                  # F2c
fn f2d(x: f32): i64 { var r: f32 = 0 - x; return load64(&r) & 0xFFFFFFFF; }                  # F2d
fn f3a(x: f32): i64 { var e: f64 = x; return load64(&e); }                                   # F3a
fn f3b(x: f32): i64 { var e: f64 = 1.0; e = x; return load64(&e); }                          # F3b
fn _rp_g(e: f64): i64 { return load64(&e); }
fn f3c(x: f32): i64 { return _rp_g(x); }                                                     # F3c
fn f3d(x: f32): i64 { var p = RpR { 1.0 }; p.w = x; var e: f64 = p.w; return load64(&e); }  # F3d
fn _rp_r(x: f32): f64 { return x; }                                                          # F3e
fn f3e(x: f32): i64 { var e: f64 = _rp_r(x); return load64(&e); }
fn f3f(a: f32, b: f32): i64 { var e: f64 = a * b; return load64(&e); }                       # F3f
fn f4a(): i64 { var e: f64 = f64_sqrt(4); return load64(&e); }                               # F4a
fn f4b(): i64 { var e: f64 = f64_floor(7); return load64(&e); }                              # F4b
fn f4c(): i64 { var r: f32 = f32_from(7); return load64(&r) & 0xFFFFFFFF; }                  # F4c
fn f5a(x: f32, y: f32): i64 { var r: f32 = x % y; return load64(&r) & 0xFFFFFFFF; }          # F5a
fn f5b(d: f64, e: f64): i64 { var r: f64 = d % e; return load64(&r); }                       # F5b
fn f6(d: f64, x: f32): i64 { return d < x; }                                                 # W6
fn c0(d: f64): i64 { return d < 1; }                                                         # C0
fn c5(x: f32): i64 { var r: f32 = x + 0.25; return load64(&r) & 0xFFFFFFFF; }                # C5
fn n1a(x: f32): i64 { return x < 0; }                                                        # N1a
fn n1b(x: f32): i64 { return x < f32_from(0.5); }                                            # N1b
fn n4(): i64 { var e: f64 = f64_from(7); return load64(&e); }                                # N4

fn _rp_len(s): i64 { var k = 0; while (load8(s + k) != 0) { k = k + 1; } return k; }
fn _rp_put(s): i64 { syscall(1, 1, s, _rp_len(s)); return 0; }
# v as nd hex digits, or as 0 / 1 when nd is 0.
fn _rp_val(v, nd): i64 {
    if (nd == 0) {
        if (v == 0) { _rp_put("0"); } else { _rp_put("1"); }
        return 0;
    }
    var b[16];
    var i = 0;
    while (i < nd) {
        var nib = (v >> ((nd - 1 - i) * 4)) & 15;
        if (nib < 10) { store8(&b + i, 48 + nib); } else { store8(&b + i, 87 + nib); }
        i = i + 1;
    }
    _rp_put("0x");
    syscall(1, 1, &b, nd);
    return 0;
}
fn _rp_row(tag, form, got, want, nd): i64 {
    _rp_put(tag); _rp_put(" "); _rp_put(form); _rp_put(" = "); _rp_val(got, nd);
    _rp_put(", right "); _rp_val(want, nd);
    if (got != want) { _rp_put(", wrong 1\n"); } else { _rp_put(", wrong 0\n"); }
    return 0;
}

fn main(): i64 {
    _rp_row("F1a", "x < 0.5 [x 0.25]", f1a(f32_from(0.25)), 1, 0);
    _rp_row("F1b", "x == 0.5 [x 0.5]", f1b(f32_from(0.5)), 1, 0);
    _rp_row("F1c", "x < 1 [x 0.5]", f1c(f32_from(0.5)), 1, 0);
    _rp_row("F1d", "x < n [x 0.5, n 1]", f1d(f32_from(0.5), 1), 1, 0);
    _rp_row("F1e", "x < d [x 0.25, d 0.5]", f1e(f32_from(0.25), 0.5), 1, 0);
    _rp_row("F1f", "x == d [x 0.5, d 0.5]", f1f(f32_from(0.5), 0.5), 1, 0);
    _rp_row("F2a", "n < x [n 1, x 0.5]", f2a(1, f32_from(0.5)), 0, 0);
    _rp_row("F2b", "n * x [n 2, x 1.5]", f2b(2, f32_from(1.5)), 0x40400000, 8);
    _rp_row("F2c", "2 * x [x 1.5]", f2c(f32_from(1.5)), 0x40400000, 8);
    _rp_row("F2d", "0 - x [x 1.5]", f2d(f32_from(1.5)), 0xBFC00000, 8);
    _rp_row("F3a", "var e: f64 = x [x 0.5]", f3a(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3b", "e = x [x 0.5]", f3b(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3c", "x to an f64 parameter [x 0.5]", f3c(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3d", "p.w = x, w: f64 [x 0.5]", f3d(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3e", "return x from a : f64 fn [x 0.5]", f3e(f32_from(0.5)), 0x3FE0000000000000, 16);
    _rp_row("F3f", "var e: f64 = a * b [a 0.5, b 3]", f3f(f32_from(0.5), f32_from(3.0)), 0x3FF8000000000000, 16);
    _rp_row("F4a", "f64_sqrt(4)", f4a(), 0x4000000000000000, 16);
    _rp_row("F4b", "f64_floor(7)", f4b(), 0x401C000000000000, 16);
    _rp_row("F4c", "f32_from(7)", f4c(), 0x40E00000, 8);
    _rp_row("F5a", "x % y [x 5.5, y 2]", f5a(f32_from(5.5), f32_from(2.0)), 0x3FC00000, 8);
    _rp_row("F5b", "d % e [d 7.5, e 2]", f5b(7.5, 2.0), 0x3FF8000000000000, 16);
    _rp_row("W6", "d < x [d 0.25, x 0.5]", f6(0.25, f32_from(0.5)), 1, 0);
    _rp_row("C0", "d < 1 [d 0.5]", c0(0.5), 1, 0);
    _rp_row("C5", "x + 0.25 [x 0.5]", c5(f32_from(0.5)), 0x3F400000, 8);
    _rp_row("N1a", "x < 0 [x -1]", n1a(f32_from(-1.0)), 1, 0);
    _rp_row("N1b", "x < f32_from(0.5) [x 0.25]", n1b(f32_from(0.25)), 1, 0);
    _rp_row("N4", "f64_from(7)", n4(), 0x401C000000000000, 16);
    return 0;
}

var r = main();
syscall(60, r);
CYR
cd "$root" || exit 2
cyrius build "$w/m.cyr" "$w/m" > "$w/build.log" 2>&1 || { cat "$w/build.log"; echo "repro: the build failed"; exit 2; }
"$w/m" > "$w/run.out" || { echo "repro: the program failed"; exit 2; }
# The diagnostics a tag's line got: "warning:<source>:<line>:<col>: <text>" (the first one shares the compile line).
diag() {
    ln=$(grep -n "# $1\$" "$w/m.cyr" | cut -d: -f1)
    grep -o -E "warning:(<source>|[^ :]*m\.cyr):$ln:[0-9]+: [^:]*\$" "$w/build.log" |
        sed -E 's/^warning:[^:]*:[0-9]+:[0-9]+: //'
}
open=0 ctl=0 over=0 warned=0 forms=0
while read -r tag rest; do
    d=$(diag "$tag")
    n=0
    [ -n "$d" ] && n=$(printf '%s\n' "$d" | wc -l)
    warned=$((warned + n))
    printf '%-4s %s | warned %d%s\n' "$tag" "$rest" "$n" "${d:+: $(printf '%s' "$d" | tr '\n' ';')}"
    case $tag in
        F*) forms=$((forms + 1)); [ "$n" -eq 0 ] && case $rest in *"wrong 1") open=$((open + 1)) ;; esac ;;
        W6) forms=$((forms + 1)); case $d in *integer*) open=$((open + 1)) ;; esac ;;
        C*) [ "$n" -eq 0 ] && ctl=$((ctl + 1)) ;;
        N*) [ "$n" -gt 0 ] && over=$((over + 1)) ;;
    esac
done < "$w/run.out"
echo "warnings on the forms' lines: $warned; open: $open of $forms (silent and wrong, or W6's text)"
if [ "$ctl" -gt 0 ]; then echo "repro: a control is silent (is CYRIUS_TYPE_CHECK off?)"; exit 2; fi
if [ "$open" -gt 0 ]; then
    echo "repro: DEFECT PRESENT (a float mix compiles silently and computes on the bits)"
    exit 1
fi
if [ "$over" -gt 0 ]; then echo "repro: fixed, but $over exact N form(s) now warn"; exit 3; fi
echo "repro: fixed (each form is diagnosed or computes the right value)"
exit 0
