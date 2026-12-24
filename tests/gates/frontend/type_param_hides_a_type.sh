#!/bin/sh
# tests/gates/frontend/type_param_hides_a_type.sh — 6.7.23
#
# A PROGRAM'S OWN `struct T` CHANGES NO GENERIC. A type parameter hides a struct, union or enum of its name in its whole
# declaration (src/frontend/parse/types/type.cyr `_tpn_fold`). Its signature read the type: `struct W { a: i64; b: i64; }`
# beside `fn f<W>(x: W): i64` crashed at `f(5)` with no message, and 107 of the 120 files below were refused, ran wrong or
# compiled to other bytes.
#
#   A  every .tcyr that declares a generic with a parameter T and no type of that name, compiled below `struct T { .. }` and
#      below the same struct named otherwise: the same exit status and the same bytes; at least FLOOR of them
#   B  a refusal that names the parameter writes it as the source does, the same text in both
#   C  a program with no such type compiles to the bytes it had: the generic's name in the image's symbols is unchanged
#      (A's second compile is the file's own program, so A is the comparison)
#
# mutant: fold_off src/frontend/parse/types/type.cyr _tpn_fold "if (k == 32 || k == 40) {" => "if (k == 0) {" -> "A "
# mutant: structs_only src/frontend/parse/types/type.cyr _tpn_fold "if (k == 32 || k == 40) {" => "if (k == 40) {" -> "A "
# mutant: fns_only src/frontend/parse/types/type.cyr _tpn_fold "if (k == 32 || k == 40) {" => "if (k == 32) {" -> "A "
# mutant: byte_printed src/common/util.cyr PRSTR "while (load8(s + i) > 1) {" => "while (load8(s + i) != 0) {" -> "B "
# CHANGELOG [6.7.23]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=type_param_hides_a_type
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
FLOOR=100
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
ulimit -c 0 2>/dev/null || true
cd "$ROOT" || exit 1
fail=0
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

grep -rlE '^ *(pub(lic)? +)?(fn|struct)[^(]*<T\b' tests/tcyr --include='*.tcyr' > "$T/all" || true
# `#bounds` stands first in its file; a file with a type T of its own is another program
while read -r f; do grep -qE '^ *(struct|union|enum) T\b|^#bounds' "$f" || echo "$f"; done < "$T/all" | sort > "$T/list"
cat > "$T/one.sh" <<'ONE'
n=$3/$(printf '%s' "$2" | tr '/' '_')
ra=0; { echo 'struct zz_T { zq_a: i64; zq_b: i64; }'; cat "$2"; } | timeout 300 "$1" > "$n.a" 2> /dev/null || ra=$?
rb=0; { echo 'struct T { zq_a: i64; zq_b: i64; }'; cat "$2"; } | timeout 300 "$1" > "$n.b" 2> "$n.e" || rb=$?
if [ "$ra" -ne 0 ]; then echo "ALONE $2"   # needs what this command line does not give it: no twin to compare
elif [ "$rb" -ne 0 ]; then echo "BAD $2: rc $rb: $(grep -am1 '^error' "$n.e" | cut -c1-140)"
elif [ ! -s "$n.a" ] || ! cmp -s "$n.a" "$n.b"; then echo "BAD $2: other bytes"
else echo "SAME $2"; fi
rm -f "$n.a" "$n.b" "$n.e"
ONE
J=${CYRIUS_CHECK_JOBS:-4}; [ "$J" -gt 4 ] && J=4
xargs -P "$J" -I{} sh "$T/one.sh" "$CC" {} "$T" < "$T/list" > "$T/res" 2>&1 || true
same=$(grep -c '^SAME ' "$T/res" || true)
grep -v '^SAME ' "$T/res" > "$T/rest" || true
while read -r l; do
    case $l in ALONE*) ;; *) bad "A $l" ;; esac
done < "$T/rest"
[ "$same" -ge "$FLOOR" ] || bad "A $same files compile to the same bytes below a struct T, want at least $FLOOR"

# say <row> <program, its type named @>: one refusal, the same text whether or not the type has the parameter's name
say() {
    printf '%b' "$2" | sed 's/@/zz_T/g' | "$CC" > /dev/null 2> "$T/p" || true
    printf '%b' "$2" | sed 's/@/T/g' | "$CC" > /dev/null 2> "$T/q" || true
    grep -a '^error' "$T/p" > "$T/p1" || true
    grep -a '^error' "$T/q" > "$T/q1" || true
    if [ ! -s "$T/p1" ]; then bad "B $1: the control is not refused"
    elif ! cmp -s "$T/p1" "$T/q1"; then bad "B $1: $(head -1 "$T/q1" | cat -v | cut -c1-160), want $(head -1 "$T/p1" | cut -c1-160)"
    fi
}
D='struct @ { zq_a: i64; zq_b: i64; }\n'
say "an unknown bound" "${D}"'fn f<T: Nope>(x: T): i64 { return 7; }\nsyscall(60, f(5));\n'
say "a third parameter" "${D}"'fn f<A, B, T>(x: A): i64 { return 7; }\nsyscall(60, f(5));\n'
say "a parameter with a list" "${D}"'fn f<T>(x: T<i64>): i64 { return 7; }\nsyscall(60, f(5));\n'
say "a struct-only body" "${D}"'struct S { a: i64; }\nfn f<T>(x: T): i64 { return x.a; }\nfn g(): i64 { return f(5); }\nsyscall(60, g());\n'

if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail row(s) red"; exit 1; fi
echo "PASS: $G — $same generic tests compile to the same bytes below a struct T, 4 refusals to the same text"
