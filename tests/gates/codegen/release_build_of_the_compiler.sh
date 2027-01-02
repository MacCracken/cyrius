#!/bin/sh
# check: serial — row T measures time
# tests/gates/codegen/release_build_of_the_compiler.sh — 6.8.8
#
# THE COMPILER THAT SHIPS IS AN OPTIMIZED BUILD OF ITSELF. src/main.cyr asks for one by a line `#release`, so every build of
# it is one: here, by the seed, by CI and by whoever bootstraps. It is the largest program here, so what it writes is the
# strongest thing that can be said of an optimized build. (The rows held the build with CYRIUS_IR=3 before: through 6.5.1
# it refused its own source, 6.5.54's took 21 times as long and kept 19,067 NOPs.)
#
#   A   src/main.cyr asks for it: its build with no variable set is the one with CYRIUS_RELEASE=1, and not the one with 0.
#       So do src/main_x86_macho.cyr, which is cycc on an Intel Mac, and (6.8.9) the four compilers that run on x86_64
#       Linux and write for another system: a cross build took a third more instructions without it
#   W   the optimized compiler writes the plain compiler, byte for byte, as the plain one does. Each of the four cross
#       compilers writes itself for its own system as its plain build does (cx, whose 4 MiB of code it does not fit, this
#       tree's own checks)
#   F   ... and itself
#   N   neither build keeps the NOPs that the passes over a fn's bytes leave: NOP_CEIL at most (the per-fn compactor, parse/fn/def.cyr)
#   S   the release build is no larger than the plain one
#   T   it takes at most three times as long to make (the best of three each, taken in turns)
#
# mutant: the_line_is_gone src/main.cyr - "\n#release\n" => "\n# release\n" -> "A src/main.cyr"
# mutant: the_line_is_gone_macos src/main_x86_macho.cyr - "\n#release\n" => "\n# release\n" -> "A src/main_x86_macho.cyr"
# mutant: the_line_is_gone_aarch64 src/main_aarch64.cyr - "\n#release\n" => "\n# release\n" -> "A src/main_aarch64.cyr"
# mutant: the_line_is_gone_riscv64 src/main_riscv64.cyr - "\n#release\n" => "\n# release\n" -> "A src/main_riscv64.cyr"
# mutant: the_line_is_gone_cx src/main_cx.cyr - "\n#release\n" => "\n# release\n" -> "A src/main_cx.cyr"
# mutant: the_line_is_gone_win src/main_win.cyr - "\n#release\n" => "\n# release\n" -> "A src/main_win.cyr"
# mutant: harvest_off src/frontend/parse/fn/def.cyr - "if (_nrn > 0 && _nrn < 1024 && _jsn < 1024 && _swn <= 256) {" => "if (_nrn > 1024 && _jsn < 1024 && _swn <= 256) {" -> "N plain"
# CHANGELOG [6.8.9], [6.8.8], [6.5.2], [6.5.54]
set -u
G=release_build_of_the_compiler
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_RELEASE CYRIUS_WX
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: $G: neither objdump nor llvm-objdump is installed: the NOPs cannot be counted"; exit 1; }
NOP_CEIL=100

# From the sources: what is judged lies in the compiler that is being built, not in $CC.
CYRIUS_RELEASE=0 "$CC" < src/main.cyr > "$T/plain" 2> "$T/err" && [ -s "$T/plain" ] || { echo "FAIL: $G: the compiler does not build from src/: $(grep -m1 '^error' "$T/err")"; exit 1; }
chmod +x "$T/plain"
rc=0; CYRIUS_RELEASE=1 "$T/plain" < src/main.cyr > "$T/rel" 2> "$T/err" || rc=$?
if [ "$rc" != 0 ] || [ ! -s "$T/rel" ]; then echo "FAIL: $G: CYRIUS_RELEASE=1 does not build the compiler (rc $rc): $(grep -m1 '^error' "$T/err")"; exit 1; fi
chmod +x "$T/rel"
CYRIUS_RELEASE=0 "$T/plain" < src/main.cyr > "$T/plain2" 2> /dev/null || true
"$T/plain" < src/main.cyr > "$T/asked" 2> /dev/null || true
if cmp -s "$T/asked" "$T/rel" && ! cmp -s "$T/asked" "$T/plain2"; then ok "A src/main.cyr asks for an optimized build"
else bad "A src/main.cyr does not ask for an optimized build: $(wc -c < "$T/asked") bytes, $(wc -c < "$T/rel") with CYRIUS_RELEASE=1, $(wc -c < "$T/plain2") with 0"; fi
# asks <driver>: its build with no variable set ($T/<driver>) is the one with CYRIUS_RELEASE=1, and not the one with 0 ($T/<driver>.0)
asks() {
    "$T/plain" < "src/$1.cyr" > "$T/$1" 2> /dev/null || true
    for v in 0 1; do CYRIUS_RELEASE=$v "$T/plain" < "src/$1.cyr" > "$T/$1.$v" 2> /dev/null || true; done
    if [ -s "$T/$1" ] && cmp -s "$T/$1" "$T/$1.1" && ! cmp -s "$T/$1" "$T/$1.0"; then ok "A src/$1.cyr asks for an optimized build"
    else bad "A src/$1.cyr does not ask for an optimized build: $(wc -c < "$T/$1") bytes, $(wc -c < "$T/$1.1") with CYRIUS_RELEASE=1, $(wc -c < "$T/$1.0") with 0"; fi
}
export CYRIUS_MACHO=1
asks main_x86_macho
unset CYRIUS_MACHO
for d in $(drivers here=direct driver!=main); do
    asks "$d"
    chmod +x "$T/$d" "$T/$d.0"
    u="src/$d.cyr"; if [ "$(drv "$d" target)" = cyx ]; then u=programs/checks/main.cyr; fi
    a=0; "$T/$d.0" < "$u" > "$T/o0" 2> /dev/null || a=$?
    b=0; "$T/$d" < "$u" > "$T/o" 2> /dev/null || b=$?
    if [ "$a$b" = 00 ] && [ "$(wc -c < "$T/o")" -gt 500000 ] && cmp -s "$T/o" "$T/o0"; then ok "W $d writes what its plain build writes"
    else bad "W $d does not write what its plain build writes: rc $b, $(wc -c < "$T/o") bytes; the plain one rc $a, $(wc -c < "$T/o0")"; fi
done

rc=0; CYRIUS_RELEASE=0 "$T/rel" < src/main.cyr > "$T/o" 2> "$T/err" || rc=$?
if [ "$rc" = 0 ] && [ -s "$T/o" ] && cmp -s "$T/o" "$T/plain2"; then ok "W it writes the plain compiler"
else bad "W it does not write the plain compiler: rc $rc, $(wc -c < "$T/o") bytes for $(wc -c < "$T/plain2"): $(grep -m1 '^error' "$T/err")"; fi
rc=0; CYRIUS_RELEASE=1 "$T/rel" < src/main.cyr > "$T/o" 2> "$T/err" || rc=$?
if [ "$rc" = 0 ] && [ -s "$T/o" ] && cmp -s "$T/o" "$T/rel"; then ok "F it writes itself"
else bad "F it does not write itself: rc $rc, $(wc -c < "$T/o") bytes for $(wc -c < "$T/rel"): $(grep -m1 '^error' "$T/err")"; fi

# a count of NOPs says something only of an image that the tool could read
for b in plain:plain2 release:rel; do
    "$OD" -d "$T/${b#*:}" 2> /dev/null | awk '/^ *[0-9a-f]+:/ { n++; if ($0 ~ /[ \t]nop[lw]?([ \t]|$)/) k++ } END { print n + 0, k + 0 }' > "$T/n"
    read -r n k < "$T/n"
    if [ "$n" -gt 100000 ] && [ "$k" -le "$NOP_CEIL" ]; then ok "N ${b%:*}: $k NOPs in $n instructions"
    else bad "N ${b%:*}: $k NOPs (want $NOP_CEIL at most) in $n instructions (want over 100,000)"; fi
done
p=$(wc -c < "$T/plain2"); r=$(wc -c < "$T/rel")
if [ "$r" -le "$p" ]; then ok "S $r bytes, plain $p"; else bad "S the release build has $r bytes, the plain one $p"; fi

ms() { s=$(date +%s%N); env "$1" "$T/plain" < src/main.cyr > /dev/null 2>&1; e=$(date +%s%N); echo $(((e - s) / 1000000)); }
a=0; b=0
for i in 1 2 3; do
    x=$(ms CYRIUS_RELEASE=0); y=$(ms CYRIUS_RELEASE=1)
    if [ "$a" = 0 ] || [ "$x" -lt "$a" ]; then a=$x; fi
    if [ "$b" = 0 ] || [ "$y" -lt "$b" ]; then b=$y; fi
done
if [ "$a" -ge 50 ] && [ "$b" -lt $((a * 3)) ]; then ok "T $b ms, plain $a"; else bad "T $b ms, plain $a (want under three times that, and that 50 or more)"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: the compiler is an optimized build, and writes what the plain one writes"
