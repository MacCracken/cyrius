#!/bin/sh
# macho_diagnostic_parity.sh — v6.5.43
#
# macho_route_parity.sh compares the two Mach-O backends' ROUTE TABLES. This gate compares
# their DIAGNOSTICS, which had drifted just as far and was invisible to that gate.
#
# ⛔ WHAT THIS EXISTS FOR. Since v5.5.15 the arm64 backend warned "syscall not routed" on any
# number ESYSXLAT/__got does not handle. The x86 Mach-O backend had NO such warning AT ALL —
# `_TARGET_MACHO == 1` simply was not checked — so on Intel-Mac a missing route was silent at
# compile time and a SIGSYS at runtime. That is not hypothetical: `ioctl` sat unrouted on the
# x86 peer and was found at v6.5.36 only by reading the table, and v6.5.16's own notes list
# five ach corpus failures whose common cause was an unrouted number nobody was warned about.
# Adding the x86 arm at v6.5.43 immediately named two numbers in cycc's own macOS build.
#
# Two properties, because either alone passes for the wrong reason:
#   1. BOTH backends are checked in parse_expr — a warning that exists for one arch only is
#      exactly the state this gate was written to end.
#   2. The x86 answer comes from EMACHO_SYSXLAT's OWN rows (query mode), not a second
#      hardcoded list. v6.0.65 had to delete precisely such a list on the ARM side after it
#      drifted to 9 entries against ~40 real routes, so re-introducing one on the x86 side
#      would recreate a bug we have already paid for once.
#
# 6.7.22 - the x86 warning could lose the number, or never be called, and this gate was green: it counted
# PRNUM(sc_num) over the whole file (other warnings print one) and never asked who calls the warning. Each
# arm is read on its own now, comments off, and both are COMPILED: a build for either target warns on a
# number nothing routes, by name, and not on a routed one; a Linux build says nothing. CHANGELOG [6.7.22]
#
# MUTATION (programs/dev/mutate.cyr runs these): the x86 warning loses its number; the arm64 one does;
# nothing calls the warning; the x86 arm answers for no target; a hand-kept number joins the x86 query; one of
# its two numbers commented out; the arm64 warning never reached, then asked for an answer no query gives.
# mutant: x86_number_gone src/frontend/parse/expr/callee.cyr _macho_warn_unrouted "PRNUM(sc_num);\n            _ew(\n              \" not routed by the Mach-O x86" => "_ew(\n              \" not routed by the Mach-O x86" -> "the x86 Mach-O warning does not print the syscall number"
# mutant: arm_number_gone src/frontend/parse/expr/callee.cyr _macho_warn_unrouted "PRNUM(sc_num);\n            _ew(\n              \" not routed by the Mach-O ARM" => "_ew(\n              \" not routed by the Mach-O ARM" -> "the arm64 Mach-O warning does not print the syscall number"
# mutant: never_called src/frontend/parse/cov.cyr - "{ _macho_warn_unrouted(sc_num, argc); }" => "{ }" -> "nothing in the parser calls _macho_warn_unrouted"
# mutant: x86_arm_gone src/frontend/parse/expr/callee.cyr _macho_warn_unrouted "if (_TARGET_MACHO == 1) {\n        var sx_ok" => "if (_TARGET_MACHO == 3) {\n        var sx_ok" -> "_macho_warn_unrouted has no _TARGET_MACHO == 1 arm"
# mutant: parallel_list src/backend/x86/emit.cyr _macho_x86_routes "if (n == 35) { return 1; }" => "if (n == 35) { return 1; } if (n == 999) { return 1; }" -> "unexpected literal route list"
# mutant: literal_commented src/backend/x86/emit.cyr _macho_x86_routes "    if (n == 35) { return 1; }" => "    # if (n == 35) { return 1; }" -> "unexpected literal route list"
# mutant: arm_never_raised src/frontend/parse/expr/callee.cyr _macho_warn_unrouted "if (_TARGET_MACHO != 1) { if (_TARGET_MACHO != 2) { return 0; } }" => "if (_TARGET_MACHO != 1) { return 0; }" -> "an arm64 Mach-O build of syscall(999, 1) and syscall(39) warned"
# mutant: arm_dead_test src/frontend/parse/expr/callee.cyr _macho_warn_unrouted "if (sc_ok == 0) {" => "if (sc_ok == 2) {" -> "an arm64 Mach-O build of syscall(999, 1) and syscall(39) warned"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL macho_diagnostic_parity: cannot cd to $ROOT" >&2; exit 1; }   # its compiles resolve includes from here
PE="$ROOT/src/frontend/parse/expr/callee.cyr"   # 6.7.18: parse/expr.cyr split by seam
XE="$ROOT/src/backend/x86/emit.cyr"
fail() { echo "FAIL macho_diagnostic_parity: $1" >&2; exit 1; }

# 1. both arches warn. _macho_warn_unrouted, comments off, and the `{ … }` block of each target in it.
WU=$(awk '/^fn _macho_warn_unrouted\(/ { f = 1 } f { t = $0; sub(/#.*/, "", t); print t } f && /^}/ { exit }' "$PE")
[ -n "$WU" ] || fail "_macho_warn_unrouted missing from $PE"
_arm() { printf '%s\n' "$WU" | awk -v g="if (_TARGET_MACHO == $1) {" 'index($0, g) { f = 1 } f { print; n = gsub(/\{/, "{"); m = gsub(/\}/, "}"); d += n - m; if (d <= 0) f = 0 }'; }
_arm_warns() {   # <target> <name> <query>
    A=$(_arm "$1")
    [ -n "$A" ] || fail "_macho_warn_unrouted has no _TARGET_MACHO == $1 arm ($2): a missing row is silent at compile time and SIGSYS at runtime, the pre-6.5.43 state"
    printf '%s\n' "$A" | grep -cF "$3(sc_num)" > /dev/null || fail "the $2 Mach-O arm does not ask $3"
    printf '%s\n' "$A" | grep -cF 'not routed by the Mach-O' > /dev/null || fail "the $2 Mach-O arm does not warn"
    # 3. it NAMES the offending number. A warning that fires 470 times during cycc's own build without
    # saying which syscall reads as noise and gets scrolled past.
    printf '%s\n' "$A" | grep -cF 'PRNUM(sc_num);' > /dev/null || fail "the $2 Mach-O warning does not print the syscall number (PRNUM)"
}
_arm_warns 2 arm64 _macho_arm_routes
_arm_warns 1 x86 _macho_x86_routes
find "$ROOT/src/frontend/parse" -name '*.cyr' -exec sed 's/#.*//' {} + | grep -F '_macho_warn_unrouted(' | grep -cv '^fn ' > /dev/null \
    || fail "nothing in the parser calls _macho_warn_unrouted: no build warns"

# 2. single source of truth: _macho_x86_routes must REPLAY EMACHO_SYSXLAT, not list numbers.
grep -q 'fn _macho_x86_routes' "$XE" || fail "_macho_x86_routes missing from the x86 backend"
sed -n '/^fn _macho_x86_routes/,/^}/p' "$XE" | sed 's/#.*//' | grep -c 'EMACHO_SYSXLAT(' > /dev/null \
  || fail "_macho_x86_routes does not replay EMACHO_SYSXLAT — a second hardcoded route list is the v6.0.65 bug being reintroduced"

# The only literals allowed in the query fn are the parse_expr reroutes (228/35), which have
# no _msx row by design. Anything else means someone started a parallel list.
LITS=$(sed -n '/^fn _macho_x86_routes/,/^}/p' "$XE" | sed 's/#.*//' | grep -oE 'n == [0-9]+' | grep -oE '[0-9]+' | sort -n -u | tr '\n' ' ')
[ "$LITS" = "35 228 " ] || fail "unexpected literal route list in _macho_x86_routes: '$LITS' (expected exactly the two parse_expr reroutes '35 228 ')"

# 4. compiled: each Mach-O build says it, about that number alone, and a Linux build does not.
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || fail "no compiler at $CC"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: macho_diagnostic_parity: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
printf 'syscall(999, 1);\nsyscall(39);\nsyscall(60, 0);\n' > "$T/p.cyr"
CYRIUS_MACHO=1 "$CC" < "$T/p.cyr" > "$T/m" 2> "$T/m.err" || true
CYRIUS_MACHO=0 "$CC" < "$T/p.cyr" > "$T/l" 2> "$T/l.err" || true
[ -s "$T/m" ] && [ -s "$T/l" ] || fail "the probe did not build: $(cat "$T/m.err" "$T/l.err" | head -1)"
SAID=$(grep -oE 'syscall [0-9]+ not routed by the Mach-O x86' "$T/m.err" | tr '\n' ';' || true)
[ "$SAID" = "syscall 999 not routed by the Mach-O x86;" ] || fail "an x86 Mach-O build of syscall(999, 1) and syscall(39) warned '$SAID', not about 999 alone"
if grep 'not routed' "$T/l.err" > /dev/null; then fail "a Linux build warns about a Mach-O route"; fi
"$CC" < "$ROOT/src/main_aarch64.cyr" > "$T/cc_a64" 2> /dev/null && [ -s "$T/cc_a64" ] && chmod +x "$T/cc_a64" \
    || fail "src/main_aarch64.cyr does not build"
CYRIUS_MACHO_ARM=1 "$T/cc_a64" < "$T/p.cyr" > "$T/a" 2> "$T/a.err" || true
[ -s "$T/a" ] || fail "the arm64 probe did not build: $(head -1 "$T/a.err")"
SAID=$(grep -oE 'syscall [0-9]+ not routed by the Mach-O ARM' "$T/a.err" | tr '\n' ';' || true)
[ "$SAID" = "syscall 999 not routed by the Mach-O ARM;" ] || fail "an arm64 Mach-O build of syscall(999, 1) and syscall(39) warned '$SAID', not about 999 alone"

echo "PASS macho_diagnostic_parity: both Mach-O backends warn on unrouted syscalls, x86 answers from EMACHO_SYSXLAT's own rows, both name the number"
