#!/bin/sh
# Repro: a second `struct X` / `union X` that changes only an 8-byte field's type (i64, u64, f64, bool, a `*T`)
# compiles with no warning, and the FIRST definition's type governs every access. A change of a narrow field's kind
# (i32 to f32, u32 to i32) warns `redefined with a different layout`, as 6.7.10 made it.
#
# Part 1 builds one two-definition program per pair and counts the warning (1 is right).
# Part 2 runs the three cases that compute a wrong value, each beside a one-definition control. The values stay the
# first definition's after a fix: the missing warning is the defect.
# Exits 1 while an f64, bool or `*T` row is silent, or run.cyr's build prints fewer than three warnings. The u64 row
# is printed but not judged (a u64 field compiles as an i64).
#
#   sh docs/development/issues/repros/2026-12-09-struct-redefinition-ignores-an-8-byte-fields-type.sh; echo $?
set -u
root=$(cd "$(dirname "$0")/../../../.." && pwd)
w=$root/build/upstream-repros/struct-redefinition-8-byte-field
rm -rf "$w"
mkdir -p "$w"
cd "$w" || exit 2
cyrius --version | head -1

pair() {   # name, first field, second field
    printf 'struct S { a; %s; }\nstruct S { a; %s; }\n' "$2" "$3" > "$1.cyr"
    printf 'fn main(): i64 { return sizeof(S); }\nvar r = main();\nsyscall(60, r);\n' >> "$1.cyr"
    n=$(cyrius build "$1.cyr" "$1" 2>&1 | grep -c 'redefined with a different layout')
    printf '  %-10s -> %-10s  warnings: %s\n' "$2" "$3" "$n"
    eval "w_$1=$n"
}
echo "== part 1: { a; X; } then { a; Y; }"
pair f64 'b' 'b: f64'
pair f64r 'b: f64' 'b'
pair u64 'b' 'b: u64'
pair bool 'b' 'b: bool'
pair ptr 'b' 'b: *u8'
pair fptr 'b: f64' 'b: *f64'
pair step 'b: *u8' 'b: *i64'
pair elem 'b: *f64' 'b: *i64'
pair f32 'b: i32' 'b: f32'
pair uns 'b: u32' 'b: i32'

cat > run.cyr <<'CYR'
# F, P and U are each defined twice; G, Q and V once each, with the second definition's types.
# b is 1.5 in F, G, U and V (b + b is 3.0, 0x4008000000000000); b points at { 10, 20 } in P and Q (b[1] is 20).
struct F { a; b; }
struct F { a; b: f64; }
struct G { a; b: f64; }
struct P { a; b: *u8; }
struct P { a; b: *i64; }
struct Q { a; b: *i64; }
union U { a; b; }
union U { a; b: f64; }
union V { a; b: f64; }

fn say(s, n): i64 { syscall(1, 1, s, n); return 0; }
fn hex(x): i64 {
    var buf[19];
    store8(&buf, 48);
    store8(&buf + 1, 120);
    var i = 0;
    while (i < 16) {
        var d = (x >> (60 - 4 * i)) & 15;
        if (d < 10) { store8(&buf + 2 + i, 48 + d); } else { store8(&buf + 2 + i, 87 + d); }
        i = i + 1;
    }
    store8(&buf + 18, 10);
    syscall(1, 1, &buf, 19);
    return 0;
}

fn main(): i64 {
    var h: f64 = 1.5;
    var f: F;
    f.a = 0;
    f.b = h;
    var sf: f64 = f.b + f.b;
    say("struct F (two definitions), b + b: ", 35);
    hex(load64(&sf));
    var g: G;
    g.a = 0;
    g.b = h;
    var sg: f64 = g.b + g.b;
    say("struct G (one definition),  b + b: ", 35);
    hex(load64(&sg));
    var u: U;
    u.b = h;
    var su: f64 = u.b + u.b;
    say("union U (two definitions),  b + b: ", 35);
    hex(load64(&su));
    var v: V;
    v.b = h;
    var sv: f64 = v.b + v.b;
    say("union V (one definition),   b + b: ", 35);
    hex(load64(&sv));
    var buf[16];
    store64(&buf, 10);
    store64(&buf + 8, 20);
    var p: P;
    p.a = 0;
    p.b = &buf;
    say("struct P (two definitions), b[1]:  ", 35);
    hex(p.b[1]);
    var q: Q;
    q.a = 0;
    q.b = &buf;
    say("struct Q (one definition),  b[1]:  ", 35);
    hex(q.b[1]);
    return 0;
}

var rc = main();
syscall(60, rc);
CYR
echo "== part 2: run.cyr"
n=$(cyrius build run.cyr run 2>&1 | grep -c 'redefined with a different layout')
echo "  redefinition warnings: $n (3 is right: F, P, U)"
./run
silent=0
for k in f64 f64r bool ptr fptr step elem; do
    eval "c=\$w_$k"
    [ "$c" -eq 0 ] && silent=$((silent + 1))
done
if [ "$silent" -ne 0 ] || [ "$n" -lt 3 ]; then
    echo "repro: DEFECT PRESENT (an 8-byte field's type change is silent, and the first definition governs)"
    exit 1
fi
echo "repro: fixed"
exit 0
