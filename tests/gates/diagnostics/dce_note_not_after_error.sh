#!/bin/sh
# dce_note_not_after_error.sh — 6.7.20. A compile that failed prints its errors, not FIXUP's dead-code notes.
#
# WHY. The compile goes on to FIXUP after an error (the multi-error contract: a reachable undefined call is still
# reported), and FIXUP printed `note: N unreachable fns (... set CYRIUS_DCE=1 to eliminate ...)` under the error —
# advice for an image the failed build never writes, and a count that was the error's: `fn m( { return d(); }`
# cuts m's header, its body is never compiled, and `d` read "unreachable". Under CYRIUS_DCE=1 the x86 ELF build went
# on to eliminate the dead code and say "note: N bytes of dead code eliminated" too. Both are skipped on a failed
# compile now (runtime.cyr _dce_dead_note, every FIXUP's). Since 6.8.6 the two are one line: a build by the CLI eliminates
# by default, and it printed both.
#
# ROWS, each on x86 ELF, PE (CYRIUS_TARGET_WIN=1), x86 Mach-O (CYRIUS_MACHO=1), aarch64 ELF, arm64 Mach-O
# (CYRIUS_MACHO_ARM=1) and riscv64 ELF (6.8.1), with CYRIUS_DCE unset and =1:
#   E  the error fixture exits 1, writes nothing, prints its error and no line of a dead-code note.
#   T  the twin without the error (anti-vacuous): it builds, its one dead fn is noted, and by one line, with the flag too.
#   U  (6.7.21) a reachable call to an undefined fn — the refusal FIXUP makes itself ("refusing to emit binary"):
#      exit 1, nothing written, no line of a dead-code note. The verdict ran after the note, so the note (with its
#      "set CYRIUS_DCE=1 to eliminate") printed above the refusal; it runs before the sweep now (both FIXUPs).
#   A  (6.7.21) the U fixture with --allow-undef (anti-vacuous): it builds, and its one dead fn is noted, by one line.
#   B  (6.8.1) the bytes the note counts without the flag are the bytes that go with it: a dead #naked fn whose only `ret` is the one before it (a dead body's own, gone once that body was
#      filled: 22 bytes promised, 18 eliminated), and a dead generic instance inside the dead fn it was emitted in
#      (counted twice without the flag: 628 promised, 390 eliminated). CHANGELOG [6.8.1]
# MUTATION (6.7.20, built and run): the `_had_error` test in _dce_dead_note taken out -> E RED on every row;
# the one in _fx_dce taken out -> the x86 ELF CYRIUS_DCE=1 E row RED ("bytes of dead code eliminated"; one test since 6.8.6).
# MUTATION (6.7.21): the gate run from a copy of the parent commit's src/ (the verdict after the note) -> U RED on
# all ten rows.
# mutant: note_after_an_error src/backend/common/runtime.cyr _dce_dead_note "if (_had_error == 1) { return 0; }" => "" -> "x86-ELF DCE=1 E:"
# mutant: note_twice src/backend/common/runtime.cyr _dce_dead_note "if (out > 0) { _dce_out_note(out, dead); }\n    else {" => "if (out > 0) { _dce_out_note(out, dead); }\n    if (1 == 1) {" -> "x86-ELF DCE=1 T:"
# mutant: x86_filled_as_judged src/backend/x86/fixup.cyr _fx_dce_sweep "_bm_set(rmb, fi);" => "_bm_set(rmb, fi); if (dce_enabled == 1) { _fx_dce_fill(S, fnc, rmb); }" -> "x86-ELF B naked:"
# mutant: words_filled_as_judged src/backend/common/dce_words.cyr _dce_word_sweep "_bm_set(sw, fi);" => "_bm_set(sw, fi); if (fill == 1) { _dce_word_fill(S, fnc, sw, nop); }" -> "riscv64-ELF B naked:"
# mutant: nested_counted_twice src/backend/common/runtime.cyr _dce_swept_build "_dce_cover_merge(b, n)" => "n" -> "x86-ELF B nested:"
# mutant: runs_not_merged src/common/ir.cyr _wp_sort_prefix "if (ccp <= pcp + plen) {" => "if (ccp == pcp + plen) {" -> "x86-ELF B nested:"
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
printf 'fn dead(): i64 { return 1; }\n#naked\nfn nk() { asm { 0x90; 0x90; 0x90; 0x90; } }\nfn m(): i64 { return 42; }\nvar r = m();\n' > "$T/naked.cyr"
printf 'fn sv<T>(x: T) { var y: T = 25; return y; }\nfn svh<T>(x: T) { return sv<T>(x); }\nfn dead() { return svh<i8>(1); }\nfn m(): i64 { return 42; }\nvar r = m();\n' > "$T/nested.cyr"

# comp <env-assignment|-> <compiler> <dce 0|1> <fixture> [flag] — stdout $T/o, stderr $T/e, status $T/rc
comp() {
  r=0
  if [ "$1" = - ]; then env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM CYRIUS_DCE="$3" "$T/$2" ${5:-} < "$T/$4.cyr" > "$T/o" 2> "$T/e" || r=$?
  else env -u CYRIUS_TARGET_WIN -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM CYRIUS_DCE="$3" "$1" "$T/$2" ${5:-} < "$T/$4.cyr" > "$T/o" 2> "$T/e" || r=$?; fi
  echo "$r" > "$T/rc"
}

# the one dead fn of the fixture is noted, by the one note there is
noted() { grep -q '^note: \(.* bytes of dead code eliminated (\)*1 unreachable fns' "$T/e" && [ "$(grep -c '^note: ' "$T/e")" = 1 ]; }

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
    elif ! noted; then _bad "$1 DCE=$dce T: the twin's dead fn is not noted by one line: $(head -c 300 "$T/e")"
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
    elif ! noted; then _bad "$1 DCE=$dce A: the dead fn is not noted by one line under --allow-undef: $(head -c 300 "$T/e")"
    else pass=$((pass + 1)); fi
  done
  for fx in "naked 2" "nested 5"; do
    n=${fx#* }; fx=${fx% *}
    comp "$2" "$3" 0 "$fx"; b0=$(sed -n "s/^note: $n unreachable fns (\([0-9]*\) bytes — set.*/\1/p" "$T/e")
    comp "$2" "$3" 1 "$fx"; b1=$(sed -n "s/^note: \([0-9]*\) bytes of dead code eliminated ($n unreachable fns;.*/\1/p" "$T/e")
    if [ "${b1:-0}" = 0 ]; then _bad "$1 B $fx: the fixture's $n dead fns do not go, or are not noted: $(head -c 200 "$T/e")"
    elif [ "$b0" != "$b1" ]; then _bad "$1 B $fx: the note counts ${b0:-no} bytes without the flag, and $b1 go with it"
    else pass=$((pass + 1)); fi
  done
done

if [ "$fail" -ne 0 ]; then echo "FAIL dce_note_not_after_error: $fail of $((fail + pass)) rows"; exit 1; fi
[ "$pass" -eq 60 ] || { echo "FAIL dce_note_not_after_error: $pass rows ran, want 60"; exit 1; }
echo "PASS dce_note_not_after_error: $pass rows — a failed compile prints its error and no dead-code note, a refused reachable undefined call too (x86 ELF, PE, x86 Mach-O, aarch64 ELF, arm64 Mach-O, riscv64 ELF; CYRIUS_DCE unset and 1); the twins and --allow-undef note their dead fn, and its bytes are the ones CYRIUS_DCE=1 takes"
