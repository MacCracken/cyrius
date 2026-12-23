#!/bin/sh
# tests/gates/memory/coverage_floors_reader.sh — 6.7.22 (test-suite pass E)
#
# THE COVERAGE FLOORS ARE READ RIGHT: WHAT COUNTS, WHAT DOES NOT, AND WHAT IS RED.
#
# WHY. coverage_mode_corpus.sh axis E holds each core lib/ module to its line in
# tests/data/coverage_floors.txt, over the records of the whole corpus: minutes of work, and green every
# day. This gate runs the same reader (coverage_floors.inc) over a small lib/ and written records, so
# each rule is seen to go red, and the reader's mutants cost seconds.
#
# ROWS
#   T1  the figures: a core module, one named for a target but entered here (core), a Linux arm beside
#       its agnos, cx and Windows ones (the first two not counted, the third is), the peers, the fold left out
#   T2  every module at its floor: green, and the total
#   V1  a fn no longer entered: RED, naming the module, both figures and the fn, and the total
#   V2  a record of the same name in another file, or at another line, enters nothing here: RED
#   V3  a public fn added with no test: RED. A tested one removed: not RED
#   V4  a module under 60 % with no reason on its line: RED
#   V5  a module with no line; a line for a fold, a peer or a file that is gone; two lines for one module; a
#       line that is neither form; no `core` line, or two: RED each
#   V6  the total under its floor, every module at its own: RED
#   V7  better than the floor, and a reason no longer needed: a note each, not RED
#   V8  two lib/ files of one base name (the report prints base names): RED
#   V9  a coverage report that failed, or measured nothing: RED
#   R   the real tests/data/coverage_floors.txt against the real lib/: every core module has its one line,
#       every line a module, and the total's floor is at least the 84.3 % the pass opened at
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/memory/coverage_floors_reader.sh`):
# mutant: one_less tests/gates/memory/coverage_floors.inc _cf_judge "if (left > may) bad(" => "if (left > may + 1) bad(" -> "V1 a fn no longer entered"
# mutant: no_total tests/gates/memory/coverage_floors.inc _cf_judge "(t[1] * 10 + t[2]) * sm" => "0" -> "V6 the total under its floor"
# mutant: no_reason tests/gates/memory/coverage_floors.inc _cf_judge "&& NF < 3) bad(" => "&& NF < 2) bad(" -> "V4 under 60 % with no reason"
# mutant: unlisted tests/gates/memory/coverage_floors.inc _cf_judge "if (!(O[i] in seen)) bad(" => "if (0) bad(" -> "V5 a module with no line"
# mutant: twice tests/gates/memory/coverage_floors.inc _cf_judge "if (m in seen) {" => "if (0) {" -> "V5 two lines for one module"
# mutant: rc_dropped tests/gates/memory/coverage_floors.inc _cf_judge "if [ \"${CF_RC:-1}\" != 0 ]; then" => "if false; then" -> "V9 a report that failed"
# mutant: fold_counted tests/gates/memory/coverage_floors.inc _cf_measure "if (m in F) next" => "" -> "T1 the figures"
# mutant: suffix_is_peer tests/gates/memory/coverage_floors.inc _cf_measure "if (target(m) != \"\" && N[m] == 0) { peer" => "if (target(m) != \"\") { peer" -> "T1 the figures"
# mutant: riscv64_is_core tests/gates/memory/coverage_floors.inc _cf_measure "            if (p ~ /_riscv64_linux\\.cyr$/) return \"riscv64\"\n" => "" -> "T1 the figures"
# mutant: base_name tests/gates/memory/coverage_floors.inc _cf_measure "if (b in P) print \"twice \" b" => "" -> "V8 two files of one base name"
# mutant: windows_arm tests/gates/memory/coverage_floors.inc _cf_arms "\"CYRIUS_TARGET_CX\"" => "\"CYRIUS_TARGET_WIN\"" -> "T1 the figures"
# Under scripts/stub-sweep.sh's stubs the CLI does not build: RED.
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=coverage_floors_reader
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/memory/coverage_floors.inc"
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" && [ -s "$W/cyrius" ] \
    || { echo "FAIL: $G: cbt/cyrius.cyr does not build: $(grep -m1 '^error' "$W/build.err")"; exit 1; }
chmod +x "$W/cyrius"

# ── the fixture tree and its records ──────────────────────────────────────────────────────────────
FX="$W/fx"
mkdir -p "$FX/lib" "$FX/docs"
printf '| Lib | Folded at |\n|---|---|\n| `lib/fold.cyr` | v1 |\n' > "$FX/docs/ecosystem.md"
printf 'fn f_one(): i64 { return 1; }\n' > "$FX/lib/fold.cyr"
printf 'fn a_one(): i64 { return 1; }\nfn a_two(): i64 { return 2; }\nfn a_three(): i64 { return 3; }\nfn _a_own(): i64 { return 4; }\n' > "$FX/lib/a.cyr"
for f in p p_macos p_agnos p_riscv64_linux; do printf 'fn open_it(): i64 { return 1; }\nfn close_it(): i64 { return 2; }\n' > "$FX/lib/$f.cyr"; done
printf 'fn q_only(): i64 { return 1; }\n' > "$FX/lib/q_win.cyr"
cat > "$FX/lib/arm.cyr" <<'CYR'
#ifdef CYRIUS_TARGET_LINUX
fn lock(): i64 { return 1; }
#endif
#ifdef CYRIUS_TARGET_AGNOS
fn lock(): i64 { return 2; }
fn agnos_only(): i64 { return 3; }
#endif
#ifdef CYRIUS_TARGET_CX
fn lock(): i64 { return 4; }
#endif
#ifdef CYRIUS_TARGET_WIN
fn lock(): i64 { return 5; }
fn win_only(): i64 { return 6; }
#endif
CYR
cat > "$W/dump" <<'REC'
# cyrius-coverage 1
7 lib/a.cyr:1 a_one
2 lib/a.cyr:2 a_two
1 lib/p.cyr:1 open_it
1 lib/p.cyr:2 close_it
3 lib/q_win.cyr:1 q_only
4 lib/arm.cyr:2 lock
1 lib/a.cyr:4 _a_own
REC
cat > "$W/floors" <<'FLR'
# a comment
core 66.6

lib/a.cyr 2/3
lib/arm.cyr 1/3  the others are the Windows arm
lib/p.cyr 2/2
lib/q_win.cyr 1/1
FLR

# measure <name> <tree> <dump>: the figures in $W/<name>; judge <name> <floors>: its verdict there
measure() { _cf_union "$3" > "$W/$1.u"; _cf_measure "$W/cyrius" "$2" "$W/$1.u" "$W/$1"; }
judge() { _cf_judge "$W/$1" "$2"; }
# red <name> <row> <text>: RED, and a line of it holds <text>; green <name> <row>: no RED line
red() { if grep -qF -- "$3" "$W/$1/red"; then ok "$2"; else bad "$2: want '$3', got '$(head -2 "$W/$1/red" | tr '\n' ';')'"; fi; }
green() { if [ -s "$W/$1/red" ]; then bad "$2: $(head -2 "$W/$1/red" | tr '\n' ';')"; else ok "$2"; fi; }

# ── T ─────────────────────────────────────────────────────────────────────────────────────────────
measure base "$FX" "$W/dump"
cat > "$W/want" <<'TAB'
arm lib/arm.cyr agnos agnos_only
arm lib/arm.cyr agnos lock
arm lib/arm.cyr cx lock
core lib/a.cyr 2 3
core lib/arm.cyr 1 3
core lib/p.cyr 2 2
core lib/q_win.cyr 1 1
miss lib/a.cyr a_three
miss lib/arm.cyr lock
miss lib/arm.cyr win_only
peer lib/p_agnos.cyr 2 agnos
peer lib/p_macos.cyr 2 macOS
peer lib/p_riscv64_linux.cyr 2 riscv64
TAB
if [ "$CF_RC" = 0 ] && cmp -s "$W/want" "$W/base/table"; then ok "T1 the figures"
else bad "T1 the figures: rc $CF_RC; $(diff "$W/want" "$W/base/table" | grep '^[<>]' | tr '\n' ';') $(head -1 "$W/base/err")"; fi
judge base "$W/floors"
green base "T2 every module at its floor"
if [ "$(cat "$W/base/sum")" = "core: 6/9 entered (66.6 %; floor 66.6 %) over 4 modules" ] && [ ! -s "$W/base/notes" ]; then ok "T2 the total, and no note"
else bad "T2 the total, and no note: '$(cat "$W/base/sum")' '$(head -1 "$W/base/notes")'"; fi

# ── V: the records ────────────────────────────────────────────────────────────────────────────────
grep -v ' a_two$' "$W/dump" > "$W/d1"
measure v1 "$FX" "$W/d1"; judge v1 "$W/floors"
red v1 "V1 a fn no longer entered" "lib/a.cyr: 1/3 entered, under its floor 2/3: 2 public fn(s) never entered, 1 allowed. Never entered: a_three a_two"
red v1 "V1 ... and the total with it" "core: 5/9 entered (55.5 %), under its floor 66.6 %"
{ cat "$W/d1"; echo '1 lib/p.cyr:2 a_two'; } > "$W/d2"
measure v2 "$FX" "$W/d2"; judge v2 "$W/floors"
red v2 "V2 the name at another file's line" "lib/a.cyr: 1/3 entered"
{ cat "$W/d1"; echo '1 lib/a.cyr:3 a_two'; } > "$W/d2b"
measure v2b "$FX" "$W/d2b"; judge v2b "$W/floors"
red v2b "V2 the name at another line of the file" "lib/a.cyr: 1/3 entered"
cp -R "$FX" "$W/fx3"; printf 'fn a_new(): i64 { return 5; }\n' >> "$W/fx3/lib/a.cyr"
measure v3 "$W/fx3" "$W/dump"; judge v3 "$W/floors"
red v3 "V3 a public fn added with no test" "lib/a.cyr: 2/4 entered, under its floor 2/3"
sed 's/^core .*/core 60.0/' "$W/floors" > "$W/f3"
cp -R "$FX" "$W/fx3b"; sed -i 's/^fn a_two.*/# gone/' "$W/fx3b/lib/a.cyr"
sed 's/^lib\/a\.cyr .*/& below 60 % now/' "$W/f3" > "$W/f3b"
measure v3b "$W/fx3b" "$W/d1"; judge v3b "$W/f3b"
green v3b "V3 a tested fn removed"
cp -R "$FX" "$W/fx8"; mkdir "$W/fx8/lib/sub"; cp "$FX/lib/a.cyr" "$W/fx8/lib/sub/a.cyr"
measure v8 "$W/fx8" "$W/dump"; judge v8 "$W/floors"
red v8 "V8 two files of one base name" "two lib/ files are named a.cyr"

# ── V: the floors file ────────────────────────────────────────────────────────────────────────────
# over <row> <text> <sed script>: T1's figures judged by the edited floors file
over() { sed "$3" "$W/floors" > "$W/fl"; judge base "$W/fl"; red base "$1" "$2"; }
over "V4 under 60 % with no reason" "lib/arm.cyr: 1/3 entered (33.3 %), under 60 % with no reason on its line" 's/  the others.*//'
over "V5 a module with no line" 'lib/p.cyr: no floor; add `lib/p.cyr 2/2`' '/^lib\/p\.cyr/d'
over "V5 a line for a fold" "lib/fold.cyr: its line names no core module" '$a lib/fold.cyr 0/1 a fold'
over "V5 a line for a peer" "lib/p_agnos.cyr: its line names no core module" '$a lib/p_agnos.cyr 0/2 a peer'
over "V5 a line for a file that is gone" "lib/gone.cyr: its line names no core module" '$a lib/gone.cyr 1/1'
over "V5 two lines for one module" "lib/a.cyr: two lines" '$a lib/a.cyr 0/3 looser'
over "V5 a line of neither form" "line 8: neither" '$a lib/a.cyr two of three'
over "V5 no core line" 'no `core <percent>` line' '/^core/d'
over "V5 two core lines" 'a second `core` line' '$a core 1.0'
over "V6 the total under its floor" "core: 6/9 entered (66.6 %), under its floor 66.7 %" 's/^core .*/core 66.7/'
if [ "$(grep -c . "$W/base/red")" = 1 ]; then ok "V6 ... and nothing else is red"; else bad "V6 ... and nothing else is red: $(tr '\n' ';' < "$W/base/red")"; fi
sed 's/^lib\/a\.cyr .*/lib\/a.cyr 1\/3 an old reason/' "$W/floors" > "$W/f7"; judge base "$W/f7"
green base "V7 better than the floor"
if grep -q '^lib/a.cyr: 2/3 entered, better than its floor 1/3 - raise the line$' "$W/base/notes" && grep -q '^lib/a.cyr: 66.6 % entered - its reason can go$' "$W/base/notes"; then ok "V7 ... with a note for each"
else bad "V7 ... with a note for each: $(tr '\n' ';' < "$W/base/notes")"; fi

# ── V9: no figures ────────────────────────────────────────────────────────────────────────────────
_cf_measure /bin/false "$FX" "$W/base.u" "$W/v9"; judge v9 "$W/floors"
red v9 "V9 a report that failed" "the coverage report exited 1"
mkdir -p "$W/fx9/lib" "$W/fx9/docs"; cp "$FX/docs/ecosystem.md" "$W/fx9/docs/"; cp "$FX/lib/fold.cyr" "$W/fx9/lib/"
measure v9b "$W/fx9" "$W/dump"; judge v9b "$W/floors"
red v9b "V9 a lib/ with no core module" "no core module was measured"

# ── R: the real file against the real lib/, over no record at all (the corpus's are axis E's) ─────
echo '# cyrius-coverage 1' > "$W/none"
measure r "$ROOT" "$W/none"; judge r "$ROOT/tests/data/coverage_floors.txt"
NC=$(grep -c '^core ' "$W/r/table" || true)
grep -E 'no floor|names no core module|two lines|neither|`core|exited|two lib/' "$W/r/red" > "$W/r.bad" || true
if [ "$NC" -ge 60 ] && [ ! -s "$W/r.bad" ]; then ok "R the floors file: $NC core modules, one line each"
else bad "R the floors file: $NC core modules (want >= 60); $(head -3 "$W/r.bad" | tr '\n' ';')"; fi
CT=$(sed -n 's/^core \([0-9]*\)\.\([0-9]\)$/\1\2/p' tests/data/coverage_floors.txt)
if [ "${CT:-0}" -ge 843 ]; then ok "R the total's floor is at least 84.3 %"; else bad "R the total's floor is '${CT:-none}' tenths of a percent, under 84.3 %"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G ($GATE_ROWS rows: what counts as a core module's public fn, and every way a floor goes red)"
exit 0
