#!/bin/sh
# tests/gates/toolchain/compiler_coverage_helper.sh — 6.7.22 (test-suite pass E)
#
# programs/dev/cccov.cyr MEASURES THE COMPILER IT SAYS IT MEASURES, AND IS RED WHEN IT CANNOT.
#
# WHY. The helper builds this tree's compiler in the execution-coverage mode, has it compile a corpus
# and src/main.cyr, and prints the src/ fns no compile entered; the closeout's dead-code pass starts
# from that list. A list from a compiler that is not the tree's, from a corpus that did not compile,
# or with a fn at the wrong line sends that pass the wrong way and looks just as good. The whole
# corpus takes minutes, so this gate drives the helper over one- and two-file corpora.
#
# ROWS
#   V1  a one-file corpus: exit 0, and the instrumented compiler's src/main.cyr is $CYCC, byte for byte
#   V2  every listed `<file>:<line> <name>` is that fn's declaration in the source, and the listed
#       count is the figure's total less its entered
#   V3  a corpus file moves the list: EMIT_F64_BINOP is never entered until a file multiplies two f64
#   V4  a corpus file that does not compile is named, with the compiler's error: exit 1, no figure
#   V5  a compiler that is not what the tree builds (one byte longer): exit 1, no figure
#   V6  an empty corpus, a missing one, a --jobs that is no number: exit 2
#   V7  --jobs 2 prints what --jobs 1 prints: the workers' hits are joined
#   V8  the caller's CYRIUS_DCE, CYRIUS_RELEASE, CYRIUS_BOUNDS and CYRIUS_WX do not reach the compiles. The helper drops
#       the first three by name, so the fourth is the one that asks for the rule on every CYRIUS_ name
#   V9  a fn only another mode reaches (src/backend/pe/, js/, macho/, src/frontend/ts/) is counted
#       apart, not listed
#   V10 nothing is left in $TMPDIR
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/compiler_coverage_helper.sh`):
# mutant: any_compiler programs/dev/cccov.cyr _cc_worker "} elif (hc_eq(mine, want) == 0) {" => "} elif (hc_n(mine) == 0) {" -> "V5 a compiler"
# mutant: any_rc programs/dev/cccov.cyr _cc_worker "if (r != 0 || got == 0) {" => "if (got == 0) {" -> "V4 a corpus file"
# mutant: first_only programs/dev/cccov.cyr _cc_run "if (hc_at(h, i) == 1) {" => "if (k == 0 && hc_at(h, i) == 1) {" -> "V7 --jobs 2"
# mutant: env_kept programs/dev/cccov.cyr _cc_env "if (hc_pre(hc_s(e), \"CYRIUS_\") == 0) {" => "if (1 == 1) {" -> "V8 the caller's switches"
# mutant: modes_listed programs/dev/cccov.cyr _cc_report "if (m >= 0) {" => "if (m > 99) {" -> "V9 another mode"
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=compiler_coverage_helper
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
case "$(uname -s)-$(uname -m)" in Linux-x86_64) ;; *) echo "SKIP: $G: the helper runs on x86_64 Linux"; exit 77 ;; esac
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
. "$ROOT/tests/gates/gate.inc"

"$CC" < programs/dev/cccov.cyr > "$W/cccov" 2> "$W/build.err" && [ -s "$W/cccov" ] \
    || { echo "FAIL: $G: programs/dev/cccov.cyr does not build: $(grep -m1 '^error' "$W/build.err")"; exit 1; }
chmod +x "$W/cccov"
mkdir -p "$W/tmp" "$W/one" "$W/two/sub" "$W/bad" "$W/none"
printf 'syscall(60, 0);\n' > "$W/one/a.tcyr"
cp "$W/one/a.tcyr" "$W/two/a.tcyr"
printf 'var u: f64 = 1.5;\nvar v: f64 = u * 2.0;\nsyscall(60, 0);\n' > "$W/two/sub/b.tcyr"
cp "$W/one/a.tcyr" "$W/bad/a.tcyr"
printf 'fn f(): i64 { return 1 +; }\nsyscall(60, f());\n' > "$W/bad/broken.tcyr"
: > "$W/none/not_a_test.txt"

# cc <corpus> <args...> — the helper over $W/<corpus>: stdout $W/out, stderr $W/err, status RC
cc() {
    _c=$1; shift; RC=0
    TMPDIR="$W/tmp" timeout 600 "$W/cccov" --tree "$ROOT" --cc "${USE:-$CC}" --corpus "$W/$_c" "$@" > "$W/out" 2> "$W/err" || RC=$?
}
said() { echo "(rc $RC: $(grep -h 'RED\|error\|usage' "$W/out" "$W/err" | head -2 | tr '\n' '|'))"; }
figure() { sed -n 's/^cccov: src\/ fns entered *\([0-9]*\) of *\([0-9]*\) .*/\1 \2/p' "$1"; }

cc one
cp "$W/out" "$W/one.out"
if [ "$RC" = 0 ] && grep -qF "the instrumented compiler's src/main.cyr is $CC" "$W/out"; then ok "V1 the instrumented compiler compiles src/main.cyr to $CC, byte for byte"
else bad "V1 a one-file corpus $(said)"; fi
# each listed line, read back from the source it names
awk '/^  src\/[^ ]*:[0-9]* [^ ]*$/ {
        split($1, a, ":"); f = a[1]; n = a[2] + 0; listed++
        if (!(f in have)) { have[f] = 1; k = 0; while ((getline t < f) > 0) { k++; text[f, k] = t } close(f) }
        s = " " text[f, n] " "; gsub(/[^A-Za-z0-9_]+/, " ", s)
        if (index(s, " fn " $2 " ") == 0) { wrong++; if (wrong < 4) print "      " $0 }
     }
     END { print "listed " listed + 0 " wrong " wrong + 0 }' "$W/one.out" > "$W/lines"
set -- $(figure "$W/one.out") 0 0
L=$(sed -n 's/^listed \([0-9]*\) wrong 0$/\1/p' "$W/lines")
if [ "${L:-0}" -gt 1000 ] && [ "$1" -gt 1000 ] && [ $(($2 - $1)) = "$L" ]; then ok "V2 all $L listed fns are declared at the line named, and $1 entered + $L = $2"
else bad "V2 the list ($1 of $2; $(tail -1 "$W/lines"))"; head -3 "$W/lines"; fi

cc two
cp "$W/out" "$W/two.out"
if [ "$RC" = 0 ] && grep -q '^  src/backend/x86/float.cyr:[0-9]* EMIT_F64_BINOP$' "$W/one.out" && ! grep -q ' EMIT_F64_BINOP$' "$W/two.out"; then
    ok "V3 EMIT_F64_BINOP leaves the list when a corpus file multiplies two f64"
else bad "V3 EMIT_F64_BINOP $(said)"; fi
cc bad
if [ "$RC" = 1 ] && grep -q '^  RED .*/bad/broken.tcyr does not compile: error' "$W/out" && ! grep -q 'fns entered' "$W/out"; then
    ok "V4 a corpus file that does not compile is named, and nothing is reported"
else bad "V4 a corpus file that does not compile $(said)"; fi
cp "$CC" "$W/cc_other" && printf 'x' >> "$W/cc_other"
USE="$W/cc_other"; cc one; USE=""
if [ "$RC" = 1 ] && grep -qF "RED the instrumented compiler's compile of src/main.cyr is not $W/cc_other" "$W/out" && ! grep -q 'fns entered' "$W/out"; then
    ok "V5 a compiler this tree does not build is refused"
else bad "V5 a compiler this tree does not build $(said)"; fi
V6=""
cc none; [ "$RC" = 2 ] && grep -q 'no .tcyr under ' "$W/err" || V6="$V6 empty $(said)"
cc missing; [ "$RC" = 2 ] && grep -q 'not a directory: ' "$W/err" || V6="$V6 missing $(said)"
cc one --jobs two; [ "$RC" = 2 ] && grep -q -- '--jobs takes a number' "$W/err" || V6="$V6 --jobs $(said)"
if [ -z "$V6" ]; then ok "V6 an empty corpus, a missing one and --jobs two are setup errors"; else bad "V6 setup errors:$V6"; fi
cc two --jobs 2
if [ "$RC" = 0 ] && cmp -s "$W/out" "$W/two.out"; then ok "V7 --jobs 2 prints what --jobs 1 prints"
else bad "V7 --jobs 2 $(said) $(figure "$W/out") against $(figure "$W/two.out")"; fi
export CYRIUS_DCE=1 CYRIUS_RELEASE=1 CYRIUS_BOUNDS=1 CYRIUS_WX=0
cc one
unset CYRIUS_DCE CYRIUS_RELEASE CYRIUS_BOUNDS CYRIUS_WX
if [ "$RC" = 0 ] && cmp -s "$W/out" "$W/one.out"; then ok "V8 the caller's switches do not reach the compiles"
else bad "V8 the caller's switches $(said)"; fi
if ! grep -q '^  src/\(backend/pe\|backend/js\|backend/macho\|frontend/ts\)/' "$W/one.out" \
    && grep -q '^not in the figure: src/backend/js/ [1-9][0-9]*, src/backend/macho/ [1-9][0-9]*, src/backend/pe/ [1-9][0-9]*, src/frontend/ts/ [1-9][0-9]*,' "$W/one.out"; then
    ok "V9 another mode's directories are counted apart"
else bad "V9 another mode's directories: $(grep '^not in the figure' "$W/one.out")"; fi
left=$(ls -A "$W/tmp")
if [ -z "$left" ]; then ok "V10 no scratch is left behind"; else bad "V10 scratch left behind: $left"; fi

[ "$GATE_ROWS" -ge 10 ] || bad "only $GATE_ROWS rows ran"
[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G — $GATE_FAILS row(s)"; exit 1; }
echo "PASS: $G ($GATE_ROWS rows: programs/dev/cccov.cyr measures the tree's own compiler, names each never-entered fn at its line, and is RED when it cannot measure)"
