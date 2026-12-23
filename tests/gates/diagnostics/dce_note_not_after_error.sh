#!/bin/sh
# dce_note_not_after_error.sh — 6.7.20. A compile that failed prints its errors, not FIXUP's dead-code notes.
#
# WHY. The compile goes on to FIXUP after an error (the multi-error contract: a reachable undefined call is still
# reported), and FIXUP printed `note: N unreachable fns (... set CYRIUS_DCE=1 to eliminate ...)` under the error —
# advice for an image the failed build never writes, and a count that was the error's: `fn m( { return d(); }`
# cuts m's header, its body is never compiled, and `d` read "unreachable". Under CYRIUS_DCE=1 the x86 ELF build went
# on to eliminate the dead code and say "note: N bytes of dead code eliminated" too. Both are skipped on a failed
# compile now (runtime.cyr _dce_dead_note, shared by the x86 and aarch64 FIXUPs; x86/fixup.cyr _fx_dce).
#
# ROWS, each on x86 ELF, PE (CYRIUS_TARGET_WIN=1), x86 Mach-O (CYRIUS_MACHO=1), aarch64 ELF, arm64 Mach-O
# (CYRIUS_MACHO_ARM=1) and riscv64 ELF (6.8.1), with CYRIUS_DCE unset and =1:
#   E  the error fixture exits 1, writes nothing, prints its error and no line of a dead-code note.
#   T  the twin without the error (anti-vacuous): it builds, and its one dead fn is noted.
#   U  (6.7.21) a reachable call to an undefined fn — the refusal FIXUP makes itself ("refusing to emit binary"):
#      exit 1, nothing written, no line of a dead-code note. The verdict ran after the note, so the note (with its
#      "set CYRIUS_DCE=1 to eliminate") printed above the refusal; it runs before the sweep now (both FIXUPs).
#   A  (6.7.21) the U fixture with --allow-undef (anti-vacuous): it builds, and its one dead fn is noted.
# MUTATION (6.7.20, built and run): the `_had_error` test in _dce_dead_note taken out -> E RED on every row;
# the one in _fx_dce taken out -> the x86 ELF CYRIUS_DCE=1 E row RED ("bytes of dead code eliminated").
# MUTATION (6.7.21): the gate run from a copy of the parent commit's src/ (the verdict after the note) -> U RED on
# all ten rows.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL dce_note_not_after_error: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL dce_note_not_after_error: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0

"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL dce_note_not_after_error: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2> "$T/eb" || { echo "FAIL dce_note_not_after_error: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
"$T/x86" < src/main_riscv64.cyr > "$T/riscv64" 2> "$T/eb" || { echo "FAIL dce_note_not_after_error: could not build src/main_riscv64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/riscv64"
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

printf 'fn d(): i64 { return 1; }\nfn dead(): i64 { return 2; }\nfn m( { return d(); }\nvar r = 0;\n' > "$T/err.cyr"
printf 'fn d(): i64 { return 1; }\nfn dead(): i64 { return 2; }\nfn m(): i64 { return d(); }\nvar r = m();\n' > "$T/ok.cyr"
printf 'fn dead(): i64 { return 2; }\nfn m(): i64 { return nope(); }\nvar r = m();\n' > "$T/und.cyr"

# comp <env-assignment|-> <compiler> <dce 0|1> <fixture> [flag] — stdout $T/o, stderr $T/e, status $T/rc
comp() {
  r=0
  if [ "$1" = - ]; then env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM CYRIUS_DCE="$3" "$T/$2" ${5:-} < "$T/$4.cyr" > "$T/o" 2> "$T/e" || r=$?
  else env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM CYRIUS_DCE="$3" "$1" "$T/$2" ${5:-} < "$T/$4.cyr" > "$T/o" 2> "$T/e" || r=$?; fi
  echo "$r" > "$T/rc"
}

for cfg in "x86-ELF - x86" "PE CYRIUS_TARGET_WIN=1 x86" "x86-Mach-O CYRIUS_MACHO=1 x86" "aarch64-ELF - aarch64" \
           "arm64-Mach-O CYRIUS_MACHO_ARM=1 aarch64" "riscv64-ELF - riscv64"; do
  set -- $cfg
  for dce in 0 1; do
    comp "$2" "$3" "$dce" err
    rc=$(cat "$T/rc")
    if [ "$rc" != 1 ]; then _bad "$1 DCE=$dce E: rc $rc, want 1: $(head -c 200 "$T/e")"
    elif [ -s "$T/o" ]; then _bad "$1 DCE=$dce E: wrote $(wc -c < "$T/o") bytes for a failed compile"
    elif ! grep -q "^error:<source>:3:7: expected identifier, got '{'" "$T/e"; then _bad "$1 DCE=$dce E: not the fixture's error: $(head -1 "$T/e")"
    elif grep -q 'unreachable fns\|dead code eliminated' "$T/e"; then _bad "$1 DCE=$dce E: a dead-code note under the error: $(grep -m1 'unreachable fns\|dead code eliminated' "$T/e" | cut -c1-120)"
    else pass=$((pass + 1)); fi
    comp "$2" "$3" "$dce" ok
    rc=$(cat "$T/rc")
    if [ "$rc" != 0 ] || [ ! -s "$T/o" ]; then _bad "$1 DCE=$dce T: the twin did not build (rc $rc): $(head -c 200 "$T/e")"
    elif ! grep -q '^note: 1 unreachable fns (' "$T/e"; then _bad "$1 DCE=$dce T: the twin's dead fn is not noted: $(head -c 200 "$T/e")"
    else pass=$((pass + 1)); fi
    comp "$2" "$3" "$dce" und
    rc=$(cat "$T/rc")
    if [ "$rc" != 1 ]; then _bad "$1 DCE=$dce U: rc $rc, want 1: $(head -c 200 "$T/e")"
    elif [ -s "$T/o" ]; then _bad "$1 DCE=$dce U: wrote $(wc -c < "$T/o") bytes for a refused build"
    elif ! grep -q '^error: refusing to emit binary with 1 reachable undefined function' "$T/e"; then _bad "$1 DCE=$dce U: not the refusal: $(tail -1 "$T/e")"
    elif grep -q 'unreachable fns\|dead code eliminated' "$T/e"; then _bad "$1 DCE=$dce U: a dead-code note with the refusal: $(grep -m1 'unreachable fns\|dead code eliminated' "$T/e" | cut -c1-120)"
    else pass=$((pass + 1)); fi
    comp "$2" "$3" "$dce" und --allow-undef
    rc=$(cat "$T/rc")
    if [ "$rc" != 0 ] || [ ! -s "$T/o" ]; then _bad "$1 DCE=$dce A: --allow-undef did not build (rc $rc): $(head -c 200 "$T/e")"
    elif ! grep -q '^note: 1 unreachable fns (' "$T/e"; then _bad "$1 DCE=$dce A: the dead fn is not noted under --allow-undef: $(head -c 200 "$T/e")"
    else pass=$((pass + 1)); fi
  done
done

if [ "$fail" -ne 0 ]; then echo "FAIL dce_note_not_after_error: $fail of $((fail + pass)) rows"; exit 1; fi
[ "$pass" -eq 48 ] || { echo "FAIL dce_note_not_after_error: $pass rows ran, want 48"; exit 1; }
echo "PASS dce_note_not_after_error: $pass rows — a failed compile prints its error and no dead-code note, a refused reachable undefined call too (x86 ELF, PE, x86 Mach-O, aarch64 ELF, arm64 Mach-O, riscv64 ELF; CYRIUS_DCE unset and 1); the twins and --allow-undef note their dead fn"
