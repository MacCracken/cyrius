#!/bin/sh
# tests/gates/toolchain/release_gate_gate_mutants.sh — 6.7.22 (test-suite pass D)
#
# release-gate.sh STEP 3c IS RED WHEN A GATE NO LONGER CATCHES A DEFECT IT DECLARES.
#
# WHY. A gate's `# mutant:` header lines name the defects it catches, and programs/dev/mutate.cyr applies
# them (its own rules: lib_mutants_killed.sh). Nothing in check.sh runs them: it is minutes of work. The
# release gate does, in the background. A step that loses the driver's exit status, reads no gate or takes
# "could not measure" for a pass would print OK over all of it. Driven here over small trees through
# `release-gate.sh --gate-mutants <dir>`: the step's own function, and nothing else of the release gate.
#
# ROWS
#   G1  a gate that kills its mutant: GREEN, and the count
#   G2  a gate that misses one: RED, naming it SURVIVED
#   G3  a gate that exits 77 with nothing changed: RED, NOT MEASURED — it is not a pass
#   G4  a tree whose gates declare none: RED (a blind reader)
#   G5  a `# mutant:` line below a gate's header, which the driver does not read: RED
#   G6  a tree that does not exist: a usage error, exit 2
#   G8  a caller's $CYCC is not used: the tree's own build/cycc is the compiler
#   G9  a gate in scripts/ that declares a mutant is one of them (6.8.4)
#   G7  the tree is not written: every file is the same afterwards
#   S1  `_rg_stop` ends a process, what it started and what runs under a `timeout` of its own, and no other
#   W1  the step is wired: run once in each arm and not under --quick; the background run waited for and
#       judged, the foreground one judged, both by the verdict, which fails the release gate; a red release
#       gate stops the background run
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/release_gate_gate_mutants.sh`):
# mutant: rc_lost scripts/release-gate.sh _rg_gate_mutants "|| _rg_mrc=$?" => "|| :" -> "G2 a gate that misses its mutant"
# mutant: skip_passes scripts/release-gate.sh _rg_gate_mutants "if [ \"$_rg_mrc\" != 0 ]; then" => "if [ \"$_rg_mrc\" != 0 ] && [ \"$_rg_mrc\" != 77 ]; then" -> "G3 a gate that could not run"
# mutant: blind_ok scripts/release-gate.sh _rg_gate_mutants "echo \"$_RG_WHY\" > \"$2\"; return 1\n    fi\n    _rg_mj" => "echo \"$_RG_WHY\" > \"$2\"; return 0\n    fi\n    _rg_mj" -> "G4 no gate declares a mutant"
# mutant: callers_cc scripts/release-gate.sh _rg_gate_mutants " --cc \"$1/build/cycc\"" => "" -> "G8 a caller's compiler is not used"
# mutant: scripts_unread scripts/release-gate.sh _rg_gate_mutants "_rg_ml=$(cd \"$1\" && find tests/gates scripts " => "_rg_ml=$(cd \"$1\" && find tests/gates " -> "G9 a gate in scripts/"
# mutant: parent_only scripts/release-gate.sh _rg_stop "kill -TERM $_rg_sl" => "kill -TERM $1" -> "S1 what it started is gone"
# mutant: not_judged scripts/release-gate.sh - "_RG_MUT_PID=\"\"\n    _rg_mut_verdict \"$_rg_mv\"" => "_RG_MUT_PID=\"\"" -> "W1 the background run is judged"
# mutant: serial_unjudged scripts/release-gate.sh - "|| _rg_mv=$?\n        _rg_mut_verdict \"$_rg_mv\"" => "|| _rg_mv=$?" -> "W1 the foreground run is judged"
# mutant: in_quick scripts/release-gate.sh - "if [ \"$QUICK\" != \"1\" ]; then\n    step \"3c/5\"" => "if true; then\n    step \"3c/5\"" -> "W1 --quick does not run it"
# mutant: left_running scripts/release-gate.sh fail "if [ -n \"${_RG_MUT_PID:-}\" ]; then _rg_stop \"$_RG_MUT_PID\"; fi" => ":" -> "W1 a red release gate stops the run"
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=release_gate_gate_mutants
RG="$ROOT/scripts/release-gate.sh"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
for t in git timeout ps; do
    command -v $t > /dev/null 2>&1 || { echo "SKIP: $G: no $t on PATH (the step needs it)"; exit 77; }
done
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
LEFT=""
trap '[ -z "$LEFT" ] || kill -KILL $LEFT 2> /dev/null || true; rm -rf "$W"' EXIT
. "$ROOT/tests/gates/gate.inc"

# tree <name> <header line> <body>: a tree with one lib fn, this compiler and one gate
tree() {
    FX="$W/$1"
    mkdir -p "$FX/lib" "$FX/build" "$FX/tests/gates/fx"
    cp "$CC" "$FX/build/cycc" && chmod +x "$FX/build/cycc"
    printf 'fn seven(): i64 {\n    return 7;\n}\n' > "$FX/lib/m.cyr"
    printf '#!/bin/sh\n# a fixture gate\n%s\n%s\n' "$2" "$3" > "$FX/tests/gates/fx/g.sh"
}
# step <tree> [args]: the step over $W/<tree>; its output in $W/<tree>.out, its status in RC
step() { RC=0; ( cd "$ROOT" && TMPDIR="$W" RG_MUTATE_JOBS=1 sh "$RG" --gate-mutants "$W/$1" ) > "$W/$1.out" 2>&1 || RC=$?; }
said() { grep -qE -- "$2" "$W/$1.out"; }
got() { echo "(exit $RC: $(tail -2 "$W/$1.out" | tr '\n' ' ' | cut -c1-300))"; }
M='# mutant: six lib/m.cyr seven "return 7;" => "return 6;" -> "seven is 7"'
SEES='if grep -q "return 7;" lib/m.cyr; then echo "  ok: seven is 7"; exit 0; fi
echo "  FAIL: seven is 7"; exit 1'

tree kills "$M" "$SEES"
( cd "$W/kills" && find . -type f -exec cksum {} + | LC_ALL=C sort ) > "$W/before"
step kills
if [ "$RC" = 0 ] && said kills '^mutate: GREEN - 1 of 1 ' && said kills '^STEP 3c: GREEN$'; then ok "G1 a gate that kills its mutant"; else bad "G1 a gate that kills its mutant $(got kills)"; fi
( cd "$W/kills" && find . -type f -exec cksum {} + | LC_ALL=C sort ) > "$W/after"
if cmp -s "$W/before" "$W/after"; then ok "G7 the tree is not written"; else bad "G7 the tree is not written: $(diff "$W/before" "$W/after" | head -2 | tr '\n' ' ')"; fi
tree misses "$M" 'echo "  ok: seven is 7"; exit 0'
step misses
if [ "$RC" = 1 ] && said misses 'SURVIVED' && said misses '^STEP 3c: RED '; then ok "G2 a gate that misses its mutant"; else bad "G2 a gate that misses its mutant $(got misses)"; fi
tree skips "$M" 'echo "SKIP: no tool here"; exit 77'
step skips
if [ "$RC" = 1 ] && said skips 'NOT MEASURED' && said skips '^STEP 3c: RED '; then ok "G3 a gate that could not run"; else bad "G3 a gate that could not run $(got skips)"; fi
# a caller's $CYCC that refuses everything, and a killer that compiles with the one it is handed
tree owncc "$M" '# what it compiles is its own
P=$(mktemp -d) && [ -d "$P" ] || { echo "  FAIL: mktemp -d"; exit 1; }
printf "syscall(60, 7);\n" | "$CYCC" > "$P/p" 2> /dev/null; chmod +x "$P/p"
"$P/p"; [ $? = 7 ] || { echo "  FAIL: the compiler"; exit 1; }
'"$SEES"
printf '#!/bin/sh\necho "error: refused" >&2\nexit 1\n' > "$W/refuse"; chmod +x "$W/refuse"
RC=0; ( cd "$ROOT" && CYCC="$W/refuse" TMPDIR="$W" RG_MUTATE_JOBS=1 sh "$RG" --gate-mutants "$W/owncc" ) > "$W/owncc.out" 2>&1 || RC=$?
if [ "$RC" = 0 ] && said owncc '^STEP 3c: GREEN$'; then ok "G8 a caller's compiler is not used"; else bad "G8 a caller's compiler is not used $(got owncc)"; fi
tree beside "$M" "$SEES"
mkdir "$W/beside/scripts" && sed 's/^\(# mutant: six\) /\1ty /' "$W/beside/tests/gates/fx/g.sh" > "$W/beside/scripts/s-gate.sh"
step beside
if [ "$RC" = 0 ] && said beside '^mutate: GREEN - 2 of 2 ' && said beside 'killed sixty '; then ok "G9 a gate in scripts/"; else bad "G9 a gate in scripts/ $(got beside)"; fi
tree silent '# its proof is prose' "$SEES"
step silent
if [ "$RC" = 1 ] && said silent 'no gate under .* declares a mutant'; then ok "G4 no gate declares a mutant"; else bad "G4 no gate declares a mutant $(got silent)"; fi
tree below '# its line stands below the header' "set -u
$M
$SEES"
step below
if [ "$RC" = 1 ] && said below 'is not read'; then ok "G5 a mutant line below the header"; else bad "G5 a mutant line below the header $(got below)"; fi
step gone
if [ "$RC" = 2 ] && said gone '^usage: '; then ok "G6 a tree that does not exist"; else bad "G6 a tree that does not exist $(got gone)"; fi

# ── S: the stop, on processes of this gate's own ──────────────────────────────────────────────────
sed -n '/^_rg_stop() {/,/^}/p' "$RG" > "$W/stop.inc"
. "$W/stop.inc"
cat > "$W/under.sh" <<'SH'
echo $$ > "$1/under"
sleep 300 &
echo $! > "$1/deep"
wait
SH
sleep 300 & other=$!
sh -c 'timeout 300 sh "$1/under.sh" "$1" & wait' sh "$W" & top=$!
LEFT="$other $top"
i=0; while [ ! -s "$W/deep" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
if [ -s "$W/deep" ]; then
    u=$(cat "$W/under"); d=$(cat "$W/deep"); LEFT="$LEFT $u $d"
    if [ "$(ps -o pgid= -p "$d" | tr -d ' ')" != "$(ps -o pgid= -p "$top" | tr -d ' ')" ]; then ok "S1 premise: the run under timeout is in another process group"; else bad "S1 premise: the run under timeout is in another process group"; fi
    _rg_stop "$top"
    i=0; while { _pid_runs "$u" || _pid_runs "$d"; } && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
    if _pid_runs "$top" || _pid_runs "$u" || _pid_runs "$d"; then bad "S1 what it started is gone"
    else ok "S1 what it started is gone"; LEFT="$other"; fi
    if _pid_runs "$other"; then ok "S1 a process it did not start still runs"; else bad "S1 a process it did not start still runs"; fi
else bad "S1 the processes to stop did not start"; fi
kill "$other" 2> /dev/null || true
wait "$other" 2> /dev/null || true   # its status is the signal's
[ "$LEFT" != "$other" ] || LEFT=""   # all gone: the trap signals no pid that could be another's by now

# ── W: the wiring ─────────────────────────────────────────────────────────────────────────────────
sed 's/^[ \t]*#.*//' "$RG" > "$W/rg.code"
nb=$(grep -c '_rg_gate_mutants "$PWD" "$T/mut.out" "$T/mut" &$' "$W/rg.code" || true)
ns=$(grep -c '_rg_gate_mutants "$PWD" "$T/mut.out" "$T/mut" || _rg_mv=$?$' "$W/rg.code" || true)
if [ "$nb" = 1 ] && [ "$ns" = 1 ]; then ok "W1 the step runs once in each arm"; else bad "W1 the step runs once in each arm ($nb in the background, $ns in the foreground)"; fi
w=$(awk '/wait "\$_RG_MUT_PID" \|\| _rg_mv=\$\?/ { w = 1; next } w && /_rg_mut_verdict "\$_rg_mv"/ { print "judged"; exit } w && /^fi$/ { exit }' "$W/rg.code")
if [ "$w" = judged ]; then ok "W1 the background run is judged"; else bad "W1 the background run is judged"; fi
w=$(awk '/_rg_gate_mutants "\$PWD".*\|\| _rg_mv=\$\?$/ { w = 1; next } w { if ($0 ~ /_rg_mut_verdict "\$_rg_mv"/) print "judged"; exit }' "$W/rg.code")
if [ "$w" = judged ]; then ok "W1 the foreground run is judged"; else bad "W1 the foreground run is judged"; fi
w=$(awk '/^if \[ "\$QUICK" != "1" \]; then$/ { q = 1; next } q && /^fi$/ { q = 0 } q && /step "3c\/5"/ { print "full"; exit }' "$W/rg.code")
if [ "$w" = full ]; then ok "W1 --quick does not run it"; else bad "W1 --quick does not run it"; fi
w=$(awk '/^fail\(\) \{/ { f = 1 } f && /_rg_stop "\$_RG_MUT_PID"/ { print "stops"; exit } f && /^}/ { exit }' "$W/rg.code")
if [ "$w" = stops ]; then ok "W1 a red release gate stops the run"; else bad "W1 a red release gate stops the run"; fi
if awk '/^_rg_mut_verdict\(\)/ { f = 1 } f && /fail "gate mutants/ { print; exit } f && /^}/ { exit }' "$W/rg.code" | grep -q .; then ok "W1 the verdict fails the release gate"; else bad "W1 the verdict fails the release gate"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G ($GATE_ROWS rows: a survivor, an unmeasured mutant and a blind reader are RED; a stopped run leaves nothing)"
exit 0
