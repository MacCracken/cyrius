#!/bin/sh
# check: serial — it compares phase times; the parallel check.sh runs it alone, after its pool (6.7.0)
# tests/gates/toolchain/prof_phases_name_their_work.sh — 6.8.2
#
# CYRIUS_PROF=1 prints the compiler's own phase times, and each name is the phase that ran.
#
# Through 6.8.1 the clock was read for `gvar` after the declaration scan, every fn body and the initialisers, so
# `gvar=` held the parse (a self-compile read gvar=278 parse=0), and in kernel mode, which runs the program before
# the initialisers, the two names were exchanged. A phase under 1 ms printed 0. Now each piece of work is timed
# around its own call and added to its phase, the scan has a name of its own (`scan=`), and the line has three
# decimals. src/main.cyr's `_prof_lap` and `_prof_print`. CHANGELOG [6.8.2]
#
# Each row compares phases of ONE compile, so a loaded box slows both sides. The compiler is built from the tree.
#   F   the line: `prof: compile`, the eight phases in order, every number with three decimals. On each program
#       below, and on a two-line one written to /dev/null, whose write is a few microseconds (so 0.00N).
#   S   the phases add up to the total (each number is cut to a microsecond, so at most 9 us are missing).
#   B   8,000 fn bodies:              parse > 5 x gvar, parse > scan, and pp, lex, fixup, emit and write are not 0
#   D   20,000 deferred globals:      gvar > 3 x parse, scan > 3 x parse; the same under `object;`
#   P   20,000 top-level statements:  parse > 5 x gvar
#   KP  a kernel's 20,000 statements: parse > 5 x gvar (they run before its initialisers)
#   KD  a kernel's 5,000 late initialisers: gvar > 3 x parse
#   I   each program's image is the same bytes with and without the knob, and without it there is no line; nor
#       with CYRIUS_PROF=0.
#
# Red on 6.8.1's src/main.cyr: every F row, B's parse, emit and write, D's scan, KP, KD, and S where whole ms were cut.
# mutant: bodies_under_gvar src/main.cyr - "_prof_lap(&_prof_parse_ns);\n\n# Patch jmp" => "\n# Patch jmp" -> "B: "
# mutant: scan_under_parse src/main.cyr - "_prof_lap(&_prof_scan_ns);" => "" -> "D: "
# mutant: inits_under_parse src/main.cyr - "    STI(S, gvar_save_ti);\n    _prof_lap(&_prof_gvar_ns);" => "    STI(S, gvar_save_ti);" -> "D: "
# mutant: kernel_program_under_gvar src/main.cyr - "    _prof_lap(&_prof_parse_ns);   # the program above" => "    # _prof_ the program above" -> "KP: "
# mutant: kernel_inits_under_parse src/main.cyr - "    EMIT_GVAR_INITS(S);\n    _prof_lap(&_prof_gvar_ns);" => "    EMIT_GVAR_INITS(S);" -> "KD: "
# mutant: emit_under_write src/main.cyr - "_prof_lap(&_prof_emit_ns);" => "" -> "B: emit reads 0"
# mutant: lap_not_kept src/main.cyr _prof_lap "    _prof_last = now;\n" => "" -> "S: "
# mutant: no_zero_hundreds src/main.cyr _prof_print "if (us < 100) { syscall(SYS_WRITE, 2, \"0\", 1); }" => "" -> "F: tiny"
# mutant: no_zero_tens src/main.cyr _prof_print "if (us < 10) { syscall(SYS_WRITE, 2, \"0\", 1); }" => "" -> "F: tiny"
# mutant: any_value_is_on src/main.cyr - "    if (load8(_prof_on_env) == 49) { _prof_on = 1; }" => "    _prof_on = 1;" -> "I: tiny"
set -u
G=prof_phases_name_their_work
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: $G: cannot resolve ROOT"; exit 1; }
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
unset CYRIUS_PROF CYRIUS_STATS CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_DCE CYRIUS_COVERAGE CYRIUS_POISON CYRIUS_BOUNDS
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fail=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

"$CC" < "$ROOT/src/main.cyr" > "$D/cc" 2> "$D/cc.err" && [ -s "$D/cc" ] \
    || { echo "FAIL: $G: src/main.cyr does not compile"; sed -n 1,3p "$D/cc.err"; exit 1; }
chmod +x "$D/cc"

awk 'BEGIN { for (i = 0; i < 8000; i++) printf "fn b%d(x): i64 { var y = x + %d; if (y > 9) { y = y - 9; } return y; }\n", i, i
    print "syscall(60, b7(1));" }' > "$D/bodies.cyr"
defer() { awk -v n="$1" 'BEGIN { print "fn f(n: i64): i64 { return n + 1; }"
    for (i = 0; i < n; i++) printf "var g%d = f(%d);\n", i, i }'; }
stmts() { awk 'BEGIN { print "var a = 0;"; for (i = 0; i < 20000; i++) printf "a = a + %d;\n", i }'; }
{ defer 20000; echo 'syscall(60, g6);'; } > "$D/defer.cyr"
{ echo 'object;'; defer 20000; } > "$D/odefer.cyr"
{ stmts; echo 'syscall(60, a & 63);'; } > "$D/stmts.cyr"
{ echo 'kernel;'; stmts; } > "$D/kstmts.cyr"
{ echo 'kernel;'; defer 5000; } > "$D/kdefer.cyr"
printf 'var x = 42;\nsyscall(60, x);\n' > "$D/tiny.cyr"

NUM='[0-9][0-9]*\.[0-9][0-9][0-9]'
FORM="^prof: compile $NUM ms (pp=$NUM lex=$NUM scan=$NUM parse=$NUM gvar=$NUM fixup=$NUM emit=$NUM write=$NUM ms)\$"
# us <line> <phase>: that phase in microseconds (0 when the line has none)
us() { printf '%s\n' "$1" | awk -v p="$2" '{ v = 0; n = split($0, w, /[ (]/)
    for (i = 1; i <= n; i++) if (index(w[i], p "=") == 1) v = substr(w[i], length(p) + 2)
    printf "%.0f\n", v * 1000 }'; }
# more <row> <line> <phase> <times> <phase>: the first is over <times> x the second
more() {
    a=$(us "$2" "$3"); b=$(us "$2" "$5")
    if [ "$a" -gt $((b * $4)) ]; then ok "$1: $3 ${a}us > $4 x $5 ${b}us"
    else bad "$1: $3 ${a}us is not over $4 x $5 ${b}us — $2"; fi
}
form() {  # <program> <line>: rows F and S
    if printf '%s\n' "$2" | grep -q "$FORM"; then ok "F: $1 has the eight phases, three decimals each"
    else bad "F: $1: the line is [$2]"; fi
    gap=$(printf '%s\n' "$2" | awk '{ split($0, h, " "); t = h[3] * 1000; s = 0; n = split($0, w, /[ (]/)
        for (i = 1; i <= n; i++) if (split(w[i], kv, "=") == 2) s += kv[2] * 1000
        printf "%.0f\n", t - s }')
    if [ "$gap" -ge 0 ] && [ "$gap" -le 9 ]; then ok "S: $1: the phases add up to the total (${gap}us cut)"
    else bad "S: $1: the total less the phases is ${gap}us — $2"; fi
}
run() {  # <program>: rows F, S and I; the line in $L
    rc=0; CYRIUS_PROF=1 "$D/cc" < "$D/$1.cyr" > "$D/$1.on" 2> "$D/$1.on.err" || rc=$?
    L=$(sed -n '/^prof:/p' "$D/$1.on.err")
    ro=0; "$D/cc" < "$D/$1.cyr" > "$D/$1.off" 2> "$D/$1.off.err" || ro=$?
    [ "$rc$ro" = 00 ] && [ -s "$D/$1.off" ] || bad "I: $1 does not compile (exit $rc with CYRIUS_PROF=1, $ro without): $(sed -n 1p "$D/$1.off.err")"
    form "$1" "$L"
    if cmp -s "$D/$1.on" "$D/$1.off" && ! grep -q '^prof:' "$D/$1.off.err"; then ok "I: $1 is the same image with and without the knob"
    else bad "I: $1: the image differs with CYRIUS_PROF=1, or a prof: line was printed without it"; fi
}

run bodies
more B "$L" parse 5 gvar
more B "$L" parse 1 scan
for p in pp lex fixup emit write; do
    if [ "$(us "$L" $p)" -gt 0 ]; then ok "B: $p is $(us "$L" $p)us"; else bad "B: $p reads 0 — $L"; fi
done
for p in defer odefer; do
    run $p
    more D "$L" gvar 3 parse
    more D "$L" scan 3 parse
done
run stmts
more P "$L" parse 5 gvar
run kstmts
more KP "$L" parse 5 gvar
run kdefer
more KD "$L" gvar 3 parse

run tiny
CYRIUS_PROF=1 "$D/cc" < "$D/tiny.cyr" 2> "$D/null.err" > /dev/null || bad "F: tiny does not compile to /dev/null"
form "tiny to /dev/null" "$(sed -n '/^prof:/p' "$D/null.err")"
CYRIUS_PROF=0 "$D/cc" < "$D/tiny.cyr" 2> "$D/zero.err" > /dev/null || bad "I: tiny does not compile with CYRIUS_PROF=0"
if grep -q '^prof:' "$D/zero.err"; then bad "I: tiny: CYRIUS_PROF=0 printed a prof: line"; else ok "I: tiny: CYRIUS_PROF=0 prints no line"; fi

if [ "$fail" -gt 0 ]; then echo "FAIL: $G — $fail rows"; exit 1; fi
echo "PASS: $G — each CYRIUS_PROF phase is the work it names, and they add up to the total"
exit 0
