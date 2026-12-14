#!/bin/sh
# check: serial — it runs scripts/stub-sweep.sh, which runs its own pool of fixture gates under a deadline
# stub_sweep_self_proof.sh — 6.7.21 (test-suite pass B). scripts/stub-sweep.sh tells a vacuous gate from
# a working one, and goes RED on one.
#
# WHY. The sweep (release-gate.sh step 3b) runs every registered gate twice in a scratch copy, with
# every compiler replaced by a stub that does nothing (A: accepts all, emits nothing; B: refuses all),
# and fails on a gate that stays green AND called the stub. Its verdict is only as good as its
# classification: a stub that stopped logging its calls would read every vacuous gate as
# "compiler-free" and the step would go green over all of them. So the sweep is run here over a
# fixture tree with one gate of every class, and two mutants of the sweep must be caught.
#
# The fixture gates (tests/gates/fx/ of a scratch tree):
#   vac_rc     compiles, runs the output, checks rc == 0 — the bare shape  -> VACUOUS under A and B
#   vac_envi   the same, its compiler run under `env -i` (no STUB_SWEEP_LOG) -> VACUOUS (attributed
#              through the stub's /proc ancestor walk)
#   scan       a source scanner that never compiles                          -> COMPILER-FREE
#   good       a non-empty ELF that exits 42                                  -> caught under both (red),
#              and GREEN on the real compiler (its premise, row P)
#   skip       exit 77                                                        -> SKIPPED, by name
#   slow       sleeps past the 3 s deadline                                   -> TIMED OUT, by name; its
#              sleep is gone afterwards
#   store      runs scripts/install.sh                                        -> EXCLUDED with its reason,
#              and never ran (its marker file is never written)
#   unreached  red before any compile                                         -> NOT REACHED, by name
#   remote     ssh to a host                                                  -> NOT REACHED, the ssh refused
#              (exit 255) — no gate reaches a host
# Rows:
#   P   the good fixture is green on the real compiler (so "caught" means the stub, not a broken fixture)
#   R1  the whole fixture sweep exits 1 and every class is where it belongs (the judge below)
#   R2  a sweep of {scan, good} alone exits 0, GREEN
#   R3  {good} with --floor 2 exits 1, naming the floor (a copy that stops gates before a compile)
#   M1  the stub's call log removed from the sweep -> R1's judge FAILS (vac_rc read as compiler-free)
#   M2  the stub's /proc ancestor walk removed      -> R1's judge FAILS (vac_envi unattributed)
# CHANGELOG [6.7.21]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=stub_sweep_self_proof
CC=${CYCC:-"$ROOT/build/cycc"}
SWEEP="$ROOT/scripts/stub-sweep.sh"
[ -d /proc/self ] || { echo "SKIP: $G — the sweep attributes stub calls through /proc (Linux only)"; exit 77; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — the sweep needs coreutils timeout"; exit 77; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
[ -f "$SWEEP" ] || { echo "FAIL: $G: $SWEEP is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
mkdir -p "$D/tmp"
FAILS=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# ── the fixture tree ──────────────────────────────────────────────────────────────────────────────
FX="$D/fx"
mkdir -p "$FX/tests/gates/fx" "$FX/scripts" "$FX/src"
echo "fn main(): i64 { return 0; }" > "$FX/src/main.cyr"
printf '#!/bin/sh\necho "the fixture installer ran"\nexit 0\n' > "$FX/scripts/install.sh"
HEAD='#!/bin/sh
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap '"'"'rm -rf "$T"'"'"' EXIT'
{ echo "$HEAD"; cat <<'EOF'
printf 'syscall(60, 0);\n' > "$T/p.cyr"
"$CC" < "$T/p.cyr" > "$T/p" 2>/dev/null
chmod +x "$T/p"; "$T/p"; rc=$?
[ "$rc" = 0 ] && { echo "PASS vac_rc"; exit 0; }
echo "FAIL vac_rc"; exit 1
EOF
} > "$FX/tests/gates/fx/vac_rc.sh"
{ echo "$HEAD"; cat <<'EOF'
printf 'syscall(60, 0);\n' > "$T/p.cyr"
env -i PATH=/usr/bin:/bin "$CC" < "$T/p.cyr" > "$T/p" 2>/dev/null
chmod +x "$T/p"; "$T/p" && { echo "PASS vac_envi"; exit 0; }
echo "FAIL vac_envi"; exit 1
EOF
} > "$FX/tests/gates/fx/vac_envi.sh"
{ echo "$HEAD"; cat <<'EOF'
grep -q 'fn main' "$ROOT/src/main.cyr" && { echo "PASS scan"; exit 0; }
echo "FAIL scan"; exit 1
EOF
} > "$FX/tests/gates/fx/scan.sh"
{ echo "$HEAD"; cat <<'EOF'
printf 'syscall(60, 42);\n' > "$T/p.cyr"
"$CC" < "$T/p.cyr" > "$T/p" 2> "$T/e" || { echo "FAIL good: the probe did not compile"; exit 1; }
[ "$(head -c 4 "$T/p" | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] || { echo "FAIL good: not an ELF"; exit 1; }
chmod +x "$T/p"; rc=0; "$T/p" || rc=$?
[ "$rc" = 42 ] && { echo "PASS good"; exit 0; }
echo "FAIL good: exit $rc, want 42"; exit 1
EOF
} > "$FX/tests/gates/fx/good.sh"
printf '#!/bin/sh\necho "SKIP: skip — the fixture cannot run"\nexit 77\n' > "$FX/tests/gates/fx/skip.sh"
printf '#!/bin/sh\necho $$ > "%s"\nexec sleep 60\n' "$D/slow.pid" > "$FX/tests/gates/fx/slow.sh"
printf '#!/bin/sh\necho ran > "%s"\nROOT=$(cd "$(dirname "$0")/../../.." && pwd)\nsh "$ROOT/scripts/install.sh"\nexit 0\n' \
    "$D/store.ran" > "$FX/tests/gates/fx/store.sh"
printf '#!/bin/sh\necho "FAIL unreached: a fixture the copy stops before any compile"\nexit 1\n' > "$FX/tests/gates/fx/unreached.sh"
printf '#!/bin/sh\nout=$(ssh -o BatchMode=yes -o ConnectTimeout=2 cass true 2>&1); rc=$?\n[ "$rc" = 0 ] && { echo "PASS remote"; exit 0; }\necho "FAIL remote: ssh exit $rc: $out"\nexit 1\n' \
    > "$FX/tests/gates/fx/remote.sh"
chmod +x "$FX"/tests/gates/fx/*.sh
ALL="vac_rc vac_envi scan good skip slow store unreached remote"

# sweep <script> <out> [args...]: runs a sweep over the fixture tree; its exit status is the result.
sweep() {
    _s=$1; _o=$2; shift 2
    TMPDIR="$D/tmp" sh "$_s" --tree "$FX" --timeout 3 --jobs 4 "$@" > "$_o" 2>&1
}
fxg() { for _f in "$@"; do printf ' tests/gates/fx/%s.sh' "$_f"; done; }

# judge <out> <rc>: the number of ways the full fixture sweep's report is wrong (0 = all correct).
judge() {
    _o=$1; _rc=$2; _n=0
    _w() { echo "      judge: $1"; _n=$((_n + 1)); }
    [ "$_rc" = 1 ] || _w "the sweep exited $_rc, want 1 (RED)"
    for _s in A B; do
        grep -qx "  stub $_s: 1 caught, 2 VACUOUS, 1 compiler-free, 1 skipped, 1 timed out, 2 not reached, 0 unattributed call(s)" "$_o" \
            || _w "stub $_s's tally is not 1 caught / 2 VACUOUS / 1 compiler-free / 1 skipped / 1 timed out / 2 not reached / 0 unattributed"
        for _v in vac_rc vac_envi; do
            sed -n '/^  VACUOUS/,/^  [A-Z]/p' "$_o" | grep -q "^    $_s tests/gates/fx/$_v.sh — " || _w "$_v is not listed VACUOUS under stub $_s"
        done
    done
    sed -n '/^  COMPILER-FREE/,/^  [A-Z]/p' "$_o" | grep -qx '    tests/gates/fx/scan.sh' || _w "scan is not listed COMPILER-FREE"
    sed -n '/^  COMPILER-FREE/,/^  [A-Z]/p' "$_o" | grep -q 'vac_\|good' && _w "a gate that called the stub is listed COMPILER-FREE"
    sed -n '/^  EXCLUDED/,/^  [A-Z]/p' "$_o" | grep -q '^    tests/gates/fx/store.sh — runs an install-store writer' || _w "store is not EXCLUDED with its reason"
    sed -n '/^  SKIPPED/,/^  [A-Z]/p' "$_o" | grep -q '^    A tests/gates/fx/skip.sh — ' || _w "skip is not listed SKIPPED"
    sed -n '/^  TIMED OUT/,/^  [A-Z]/p' "$_o" | grep -q '^    A tests/gates/fx/slow.sh — killed at ' || _w "slow is not listed TIMED OUT"
    sed -n '/^  NOT REACHED/,/^  [A-Z]/p' "$_o" | grep -q '^    A tests/gates/fx/unreached.sh — exit 1' || _w "unreached is not listed NOT REACHED"
    sed -n '/^  NOT REACHED/,/^  [A-Z]/p' "$_o" | grep -q '^    B tests/gates/fx/remote.sh — exit 1; its last line: FAIL remote: ssh exit 255: stub-sweep: ssh is refused' \
        || _w "remote is not NOT REACHED with its ssh refused (exit 255)"
    grep -q '^stub-sweep: RED' "$_o" || _w "no RED verdict line"
    return "$_n"
}

echo "P: the good fixture is green on the real compiler"
rc=0; CYCC="$CC" sh "$FX/tests/gates/fx/good.sh" > "$D/p.out" 2>&1 || rc=$?
if [ "$rc" = 0 ] && grep -qx 'PASS good' "$D/p.out"; then ok "P good.sh on $CC: PASS"
else bad "P good.sh on $CC exited $rc: $(tail -1 "$D/p.out") — a 'caught' row would mean nothing"; fi

echo "R1: the fixture sweep classifies every gate and goes RED on the two vacuous ones"
rc=0; sweep "$SWEEP" "$D/r1.out" $(fxg $ALL) || rc=$?
jn=0; judge "$D/r1.out" "$rc" > "$D/r1.judge" || jn=$?
if [ "$jn" = 0 ]; then ok "R1 exit 1; vac_rc / vac_envi VACUOUS under A and B; scan compiler-free; good caught; skip, slow, store, unreached, remote each named"
else bad "R1 the report is wrong in $jn way(s):"; cat "$D/r1.judge"; sed 's/^/        | /' "$D/r1.out"; fi
if [ -f "$D/store.ran" ]; then bad "R1 the excluded store fixture RAN"; else ok "R1 the excluded store fixture never ran"; fi
if [ -s "$D/slow.pid" ]; then
    if kill -0 "$(cat "$D/slow.pid")" 2>/dev/null; then
        bad "R1 the timed-out fixture's sleep (pid $(cat "$D/slow.pid")) is still alive"; kill "$(cat "$D/slow.pid")" 2>/dev/null
    else ok "R1 the timed-out fixture's sleep is gone"; fi
else bad "R1 the slow fixture never started (no pid file)"; fi
[ -z "$(ls -A "$D/tmp" 2>/dev/null)" ] && ok "R1 the sweep left nothing in its TMPDIR" || bad "R1 the sweep left $(ls -A "$D/tmp" | tr '\n' ' ')in its TMPDIR"

echo "R2: a sweep over a scanner and a working gate is GREEN"
rc=0; sweep "$SWEEP" "$D/r2.out" $(fxg scan good) || rc=$?
if [ "$rc" = 0 ] && grep -q '^stub-sweep: GREEN' "$D/r2.out"; then ok "R2 exit 0, GREEN"
else bad "R2 exit $rc: $(tail -1 "$D/r2.out")"; fi

echo "R3: the measured floor"
rc=0; sweep "$SWEEP" "$D/r3.out" --floor 2 $(fxg good) || rc=$?
if [ "$rc" = 1 ] && grep -q 'measured 1 gate(s), under the floor of 2' "$D/r3.out"; then ok "R3 exit 1, the floor named"
else bad "R3 exit $rc, want 1 naming the floor: $(grep -m1 'floor\|stub-sweep:' "$D/r3.out")"; fi

# The mutants: the sweep with one piece of its classification removed must fail R1's judge.
mutant() {  # $1 = tag, $2 = sed expression, $3 = what it must cost
    mkdir -p "$D/$1/scripts"
    sed "$2" "$SWEEP" > "$D/$1/scripts/stub-sweep.sh"
    if cmp -s "$SWEEP" "$D/$1/scripts/stub-sweep.sh"; then bad "$1 the mutation did not apply (the sweep's text moved)"; return; fi
    rm -f "$D/slow.pid"
    _rc=0; sweep "$D/$1/scripts/stub-sweep.sh" "$D/$1.out" $(fxg $ALL) || _rc=$?
    _jn=0; judge "$D/$1.out" "$_rc" > "$D/$1.judge" || _jn=$?
    if [ "$_jn" -gt 0 ]; then ok "$1 caught: $(head -1 "$D/$1.judge" | sed 's/^ *judge: //') ($_jn way(s); sweep exit $_rc)"
    else bad "$1 the judge passed a sweep that $3"; fi
}
echo "M: two mutants of the sweep"
mutant M1 '/^printf .%s %s \[cwd %s\]\\n. "\${0##\*\/}"/d' "never logs a stub call (every vacuous gate reads compiler-free)"
mutant M2 's/^    _sw_p=\$PPID$/    _sw_p=1/' "cannot attribute a call made under env -i"

if [ "$FAILS" -ne 0 ]; then echo "FAIL: $G: $FAILS row(s)"; exit 1; fi
echo "PASS $G (the sweep names vacuous, compiler-free, skipped, timed-out, excluded and unreached gates; GREEN only without a vacuous one; its floor and two mutants caught)"
exit 0
