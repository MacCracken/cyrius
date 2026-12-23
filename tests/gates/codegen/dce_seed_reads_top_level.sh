#!/bin/sh
# dce_seed_reads_top_level.sh — 6.7.20 (refactor dce-seed-gaps). FIXUP's dead-code SEED pass reads only the code
# outside every fn — the gaps between the merged fn ranges, up to the code's end — on x86, aarch64 and riscv64, and
# still finds every root there.
#
# WHY. The seed looks for calls from top-level code: a call outside every fn marks its target live. It read every
# byte (x86) / word (aarch64) of [0, acp) and asked each E8 / E9 / BL / B whether a fn held it. Under W^X acp is the
# 2 MB-aligned data base, not the code's end: a self-compile read 2,096,976 bytes on x86 (4,194,128 on the aarch64
# cross) to find calls in 20,459 (13,212) bytes of top-level code. [cp, acp) is never in the image — the writer
# copies cp bytes of code and pads to the data page — so a call read there is the stale tail of code the emitter
# took back, never a root (none in the corpus: measured, every .tcyr's dead list and CYRIUS_DCE=1 image is
# byte-identical to the reading of [0, acp)). The count is CYRIUS_DEBUG_PHASES=1's `[dce] <arch> seed done read=N`:
# deterministic — no timing.
#
# ROWS, each on x86, on the aarch64 cross (src/main_aarch64.cyr built by the tree's compiler) and on the riscv64 one
# (6.8.1: there acp is the code's end, so R's first half has no pad to leave out and holds the count alone):
#   R  read: 400 one-line fns and a 3-statement top level — the seed reads under 4,096 bytes while acp (the W^X data
#      base) is over 1,000,000; and the same fns with 400 top-level calls read more than 400 x 5 bytes (the count is
#      the top level's, anti-vacuous).
#   G  roots from every gap: top-level calls before the first fn, between two fns and after the last one make their
#      targets live; a fn called only from a dead fn stays dead (the gap walk asks nothing inside a fn, so it must
#      never step into one): CYRIUS_DCE_VERBOSE=1 lists exactly `dead: dd` and `dead: de`.
# The no-index path (the merged ranges could not be built: an alloc failed, or a range too wide to pack) reads all
# of [0, cp) and asks each site — not reachable from a fixture; stated, not gated.
# MUTATION (6.7.20, built and run): `_fx_dce_seed` scanning [0, acp) again -> x86 R RED (read=acp); `_dce_gap_next`
# returning lo (never past a fn) -> G RED on both arches (`de`, called only from the dead `dd`, is a root).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL dce_seed_reads_top_level: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL dce_seed_reads_top_level: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT" || exit 1
ulimit -c 0

"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL dce_seed_reads_top_level: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
"$T/x86" < src/main_aarch64.cyr > "$T/aarch64" 2> "$T/eb" || { echo "FAIL dce_seed_reads_top_level: could not build src/main_aarch64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/aarch64"
"$T/x86" < src/main_riscv64.cyr > "$T/riscv64" 2> "$T/eb" || { echo "FAIL dce_seed_reads_top_level: could not build src/main_riscv64.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/riscv64"
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# 400 one-line fns; a top level of 3 statements (few) or 400 calls (many)
awk 'BEGIN { for (i = 0; i < 400; i++) printf "fn f%d(x): i64 { return x + %d; }\n", i, i
  print "var r = f0(1);"; print "r = f1(r);"; print "syscall(60, r & 255);" }' > "$T/few.cyr"
awk 'BEGIN { for (i = 0; i < 400; i++) printf "fn f%d(x): i64 { return x + %d; }\n", i, i
  print "var r = 1;"; for (i = 0; i < 400; i++) printf "r = f%d(r);\n", i; print "syscall(60, r & 255);" }' > "$T/many.cyr"
cat > "$T/gaps.cyr" <<'EOF'
var r = la(1);
fn la(x): i64 { return x + 1; }
r = r + lb(2);
fn lb(x): i64 { return x + 2; }
fn dd(x): i64 { return de(x) + 3; }
fn de(x): i64 { return x + 4; }
r = r + lc(3);
fn lc(x): i64 { return x + 5; }
r = r + ld(4);
fn ld(x): i64 { return x + 6; }
syscall(60, r & 255);
EOF

# seed <compiler> <fixture> — the `[dce] .. seed done read=N` and `seed begin .. acp=N` numbers into RD / AC
seed() {
  r=0
  CYRIUS_DEBUG_PHASES=1 "$T/$1" < "$T/$2.cyr" > "$T/o" 2> "$T/e" || r=$?
  RD=$(sed -n 's/^\[dce\] [a-z0-9]* seed done read=\([0-9][0-9]*\)$/\1/p' "$T/e" | head -1 || true)
  AC=$(sed -n 's/^\[dce\] [a-z0-9]* seed begin fnc=[0-9]* acp=\([0-9][0-9]*\)$/\1/p' "$T/e" | head -1 || true)
  [ "$r" = 0 ] || RD=
}

for a in x86 aarch64 riscv64; do
  pad=1000000; [ "$a" = riscv64 ] && pad=10000
  seed "$a" few
  RF=$RD; AF=$AC
  seed "$a" many
  RM=$RD
  if [ -z "$RF" ] || [ -z "$AF" ] || [ -z "$RM" ]; then _bad "$a R: no '[dce] .. seed done read=' / 'acp=' line ($(grep -m1 'dce\|error' "$T/e" || echo 'nothing'))"
  elif [ "$AF" -le "$pad" ]; then _bad "$a R: acp is $AF, want over $pad — the fixture no longer has what this row leaves unread (anti-vacuous)"
  elif [ "$RF" -ge 4096 ]; then _bad "$a R: the seed read $RF bytes of a program with a 3-statement top level (acp $AF) — it is reading inside the fns or past the code's end again"
  elif [ "$RM" -le 2000 ]; then _bad "$a R: 400 top-level calls, and the seed read only $RM bytes — it is not reading the top level"
  else pass=$((pass + 1)); echo "  ok: $a R — read $RF bytes (acp $AF) for 3 top-level statements, $RM for 400 calls"; fi
  r=0
  CYRIUS_DCE_VERBOSE=1 "$T/$a" < "$T/gaps.cyr" > "$T/o" 2> "$T/e" || r=$?
  got=$(sed -n 's/^  dead: //p' "$T/e" | LC_ALL=C sort | tr '\n' ' ' || true)
  if [ "$r" != 0 ]; then _bad "$a G: the gaps fixture did not build (rc $r): $(head -c 200 "$T/e")"
  elif [ "$got" != "dd de " ]; then _bad "$a G: dead fns [$got], want [dd de ] — a root in a gap was missed, or a call inside a fn was taken as one"
  else pass=$((pass + 1)); echo "  ok: $a G — the calls before, between and after the fns are roots; dd and de stay dead"; fi
done

if [ "$fail" -ne 0 ]; then echo "FAIL dce_seed_reads_top_level: $fail of $((fail + pass)) rows"; exit 1; fi
[ "$pass" -eq 6 ] || { echo "FAIL dce_seed_reads_top_level: $pass rows ran, want 6"; exit 1; }
echo "PASS dce_seed_reads_top_level: 6 rows — the seed reads the top-level code only, and finds its roots in every gap, on x86, aarch64 and riscv64"
