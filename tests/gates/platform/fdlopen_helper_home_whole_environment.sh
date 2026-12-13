#!/bin/sh
# fdlopen_helper_home_whole_environment.sh — 6.7.20 (met and fixed by the rplat lane's D16 repair, which
# moved every environment read it touched off /proc/self/environ's own readers).
#
# THE DEFECT. lib/fdlopen.cyr's _fdlopen_helper_path read HOME from ONE 8,192-byte read of
# /proc/self/environ into a fresh alloc(), so a HOME past the first 8 KiB of the environment (a long
# PATH, LS_COLORS or a CI runner's variables before it) was not seen: fdlopen_helper_available()
# answered 0 with the helper in place, and fdlopen_init / the libssl TLS backend failed as if there were
# no helper — the window lib/io.cyr's getenv lost in 6.5.36. It reads lib/io.cyr's env_block now, the
# whole environment, read once.
#
# ROWS (x86_64 Linux: fdlopen is an x86_64-Linux bridge; each under `env -i`, the helper a file at
# <home>/.cyrius/dlopen-helper)
#   H1  HOME after a 9,000-byte variable: 1 (it was 0)
#   H2  HOME after a 70,000-byte variable: 1 (it was 0)
#   H3  HOME first, then the 9,000-byte variable (the control that passed before): 1
#   H4  no HOME: 0
#   H5  HOME naming a directory without a helper, after the 9,000-byte variable: 0 (it discriminates)
#
# MUTATION (measured): lib/fdlopen.cyr at 22830e640 (the one 8 KiB read) in a scratch copy of the tree,
# the gate run from it -> RED 2: H1 and H2 answer 0.
#
# Exit 77 = could not run (no compiler, not x86_64 Linux).
set -u
NAME=fdlopen_helper_home_whole_environment
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $NAME — cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $NAME — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
case "$(uname -s)/$(uname -m)" in
    Linux/x86_64) ;;
    *) echo "SKIP: $NAME — fdlopen is an x86_64-Linux bridge (exit 77: a SKIP, not a PASS)"; exit 77 ;;
esac
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

printf 'include "lib/fdlopen.cyr"\nalloc_init();\nsyscall(60, fdlopen_helper_available());\n' > "$T/p.cyr"
"$CC" < "$T/p.cyr" > "$T/p" 2> "$T/p.err" || true
[ -s "$T/p" ] || { echo "FAIL: $NAME — the probe does not build: $(grep -m1 '^error' "$T/p.err")"; exit 1; }
chmod +x "$T/p"
mkdir -p "$T/h/.cyrius" "$T/empty"
: > "$T/h/.cyrius/dlopen-helper"
chmod 755 "$T/h/.cyrius/dlopen-helper"
P9=$(head -c 9000 /dev/zero | tr '\0' x)
P70=$(head -c 70000 /dev/zero | tr '\0' x)

# _row ID WANT WHAT ENV... — the probe under `env -i ENV...` exits WANT.
_row() {
    _id=$1; _want=$2; _what=$3; shift 3
    _rc=0; env -i "$@" "$T/p" > /dev/null 2>&1 || _rc=$?
    if [ "$_rc" = "$_want" ]; then ok "$_id: $_what: $_rc"
    else bad "$_id: $_what: $_rc, want $_want"; fi
}
_row H1 1 "HOME after a 9,000-byte variable" PAD="$P9" HOME="$T/h"
_row H2 1 "HOME after a 70,000-byte variable" PAD="$P70" HOME="$T/h"
_row H3 1 "HOME first (the control)" HOME="$T/h" PAD="$P9"
_row H4 0 "no HOME" PAD="$P9"
_row H5 0 "HOME without a helper, after the 9,000-byte variable" PAD="$P9" HOME="$T/empty"

WANT=5
if [ "$fail" -ne 0 ]; then echo "FAIL: $NAME — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: $NAME — $pass rows ran, want $WANT"; exit 1; fi
echo "PASS: $NAME — $pass/$WANT rows: fdlopen finds \$HOME/.cyrius/dlopen-helper wherever HOME sits in the environment (it read one 8 KiB window of /proc/self/environ)"
exit 0
