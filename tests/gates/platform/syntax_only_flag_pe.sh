#!/bin/sh
# syntax_only_flag_pe.sh — 6.6.17. The Windows compiler fork honours `--syntax-only`.
#
# src/main_win.cyr read --version, --strict and --allow-undef and never --syntax-only, so when
# `cyrius lint` started passing it to cycc.exe the flag was ignored: the pre-pass ran a full,
# resolving compile and a file whose only fault was a missing include was reported as broken.
# Rows: the fixture's one fault is an unresolved name — with the flag the compile is clean
# (rc 0), without it rc 1 naming the name (anti-vacuous). Through x86 (the reference), the
# Linux-hosted PE cross (main_win.cyr's /proc/self/cmdline path) and cycc.exe under wine
# (its GetCommandLineW path). wine is emulation, not hardware: real cass runs at the gate.
#
# 6.7.22 — a cycc.exe that did not build was reported as "wine is not installed" and the gate PASSED on the two
# other compilers; it is a red row. And without wine the gate is a SKIP (77), not a PASS, as the other wine gates of
# this bucket are.
# CHANGELOG [6.7.22]
#
# MUTATION (programs/dev/mutate.cyr runs these): the flag unread by each of the three compilers, one by one; a
# cycc.exe that comes out empty; the flag's effect on without the flag.
# mutant: x86_ignores src/main.cyr - "                    _syntax_only = 1;\n" => "" -> "x86: --syntax-only rc"
# mutant: cross_ignores src/main_win.cyr - "                if (load8(_vbuf + _vi + 2) == 115 && load8(_vbuf + _vi + 3) == 121) {\n                    _syntax_only = 1;\n" => "                if (load8(_vbuf + _vi + 2) == 115 && load8(_vbuf + _vi + 3) == 121) {\n" -> "pe_cross: --syntax-only rc"
# mutant: exe_ignores src/main_win.cyr - "                                if (load8(_vw + _wi + 6) == 121) {\n                                    _syntax_only = 1;\n" => "                                if (load8(_vw + _wi + 6) == 121) {\n" -> "cycc.exe_wine: --syntax-only rc"
# mutant: exe_empty src/main_win.cyr - "_write_out_all(_output_base, olen);\n" => "" -> "cycc.exe: the PE cross did not build it"
# mutant: always_on src/common/util.cyr - "var _syntax_only = 0;" => "var _syntax_only = 1;" -> "x86: without the flag rc"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: syntax_only_flag_pe: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: syntax_only_flag_pe: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: syntax_only_flag_pe: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE prefix, and wine's own HOME / XDG_CACHE_HOME, under $D; the EXIT teardown stops THIS
# prefix's wineserver and removes its server dir, which `wineserver -k` leaves behind.
WP="$D/wine"; mkdir -p "$D/whome"
. "$ROOT/tests/gates/gate.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
export WINEPREFIX="$WP" HOME="$D/whome" XDG_CACHE_HOME="$D/whome/.cache" WINEDEBUG=-all
"$CC" < src/main_win.cyr > "$D/xwin" 2>/dev/null && chmod +x "$D/xwin" \
  || { echo "FAIL: syntax_only_flag_pe: could not build src/main_win.cyr"; exit 1; }
brc=0; "$D/xwin" < src/main_win.cyr > "$D/cycc.exe" 2> "$D/exe.err" || brc=$?
printf 'fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n' > "$D/u.cyr"
fail=0; rows=0; skips=0
# row <label> <cmd...> — the flag must make the compile clean, its absence must not
row() {
  l=$1; shift
  a=0; "$@" --syntax-only < "$D/u.cyr" > "$D/o1" 2> "$D/e1" || a=$?
  b=0; "$@" < "$D/u.cyr" > "$D/o2" 2> "$D/e2" || b=$?
  rows=$((rows + 1))
  [ "$a" = 0 ] || { echo "  FAIL: syntax_only_flag_pe $l: --syntax-only rc $a: $(grep -m1 error "$D/e1")"; fail=$((fail + 1)); }
  { [ "$b" != 0 ] && grep -q "not_declared_anywhere" "$D/e2"; } \
    || { echo "  FAIL: syntax_only_flag_pe $l: without the flag rc $b (want 1, naming the name)"; fail=$((fail + 1)); }
}
row x86 "$CC"
row pe_cross "$D/xwin"
if [ "$brc" != 0 ] || [ ! -s "$D/cycc.exe" ]; then
  echo "  FAIL: syntax_only_flag_pe cycc.exe: the PE cross did not build it (rc $brc, $(wc -c < "$D/cycc.exe" | tr -d ' ') bytes): $(grep -m1 '^error' "$D/exe.err")"
  rows=$((rows + 1)); fail=$((fail + 1))
elif command -v wine >/dev/null 2>&1; then row cycc.exe_wine wine "$D/cycc.exe"
else echo "  SKIP: cycc.exe under wine — wine is not installed"; skips=1; fi
if [ "$fail" -ne 0 ]; then echo "FAIL syntax_only_flag_pe: $fail of $rows row(s) red"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: syntax_only_flag_pe — the cycc.exe row above could not run; the $rows others passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS syntax_only_flag_pe: --syntax-only honoured by x86, the PE cross and cycc.exe ($rows compilers), and its absence still resolves"
exit 0
