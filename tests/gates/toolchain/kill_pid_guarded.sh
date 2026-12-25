#!/bin/sh
# Gate: no test signals a pid it has not checked (6.7.23).
#
# THE DEFECT. crossos/exec_feed.tcyr reads a process id from what a child wrote on stderr; its
# reader answers -1 when the child wrote none. Under qemu-aarch64 no child could start, so the test
# asked `sys_kill(-1, 0)` (0: some process exists) and then sent `sys_kill(-1, 9)`: SIGKILL to every
# process of the user, which ended every login and every build on the box (2026-12-19). A fork the
# system refuses answers -errno, so `sys_kill(pid, 9)` after an unchecked fork is the same call
# (EPERM is -1). Seven more tests and two gates held that shape. In a CI container, as root, it ends
# the container.
#
# 6.8.3: a child that sleeps and then does `sys_kill(sys_getppid(), 14)` signals whoever has adopted it when its test has
# died in between. A mutant did that to a test under lib_mutants_killed.sh: the check driver's supervisor took the
# SIGALRM, and the gate stopped with exit 142. tests/fixtures/sig_interrupt.cyr's _si_to_parent asks first.
#
# THE RULE, over every tests/tcyr/**/*.tcyr, every tests/fixtures/**/*.cyr and every probe inside tests/gates/**/*.sh: a
# `sys_kill(P, S)` whose S is not the literal 0 has for P either `sys_getpid()` (never `sys_getppid()`), or
# a plain variable that the same fn (or, at top level, the file) has compared before or on that line:
# `P > 0`, `P > 1`, `P < 0`, `P < 1`, `P <= 0`, `P <= 1`, or `P = sys_getppid()`. Anything else
# (a load, a call, a negated pid) is named: put it in a variable and check that.
# A lint cannot prove the comparison guards the call. It stops the call nobody thought about.
#
# AXES
#   1  the corpus: zero violations, and at least CORPUS_FLOOR files and 20 checked calls walked.
#   2  fixtures: each bad shape is refused by line, each good shape is accepted.
#   M  each clause of the rule deleted from a copy of the lint accepts the fixture it exists for.
# ⛔ The fixtures are read by the lint and never compiled or run.
# mutant: parsed_pid tests/tcyr/crossos/exec_feed.tcyr _end "    if (pid <= 1) { return 0; }\n" => "" -> "crossos/exec_feed.tcyr"
# mutant: reaped_unchecked tests/tcyr/crypto/tls_libssl_idle_timeout.tcyr _st_reap "    if (pid <= 1) { return 0; }                      # a refused fork's -1 is every process\n" => "" -> "tls_libssl_idle_timeout.tcyr"
# CHANGELOG [6.7.23]
set -eu

NAME=kill_pid_guarded
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME — mktemp"; exit 1; }
trap 'rm -rf "$D"' EXIT
NFAIL=0
_fail() { echo "  FAIL: $1"; NFAIL=$((NFAIL + 1)); }

# Prints "FILE:LINE: why" per violation, and one "#calls N" line at the end.
LINT='
FNR == 1 { delete ok }
/^[ \t]*#/ { next }
/^[ \t]*(echo|check|ok|printf) / { next }
/^(public |private )?fn / { delete ok }
{
    s = $0
    while (match(s, /[A-Za-z_][A-Za-z0-9_]* *(>|<=|<) *[01][^0-9A-Za-z_]/)) {
        v = substr(s, RSTART, RLENGTH); sub(/ *[<>].*/, "", v); ok[v] = 1
        s = substr(s, RSTART + RLENGTH)
    }
    if (match($0, /[A-Za-z_][A-Za-z0-9_]* *= *sys_getppid\(\)/)) {
        v = substr($0, RSTART, RLENGTH); sub(/ *=.*/, "", v); ok[v] = 1
    }
    s = $0
    while (match(s, /sys_kill\(/)) {
        s = substr(s, RSTART + RLENGTH)
        d = 1; a = ""; b = ""; second = 0
        for (i = 1; i <= length(s) && d > 0; i++) {
            c = substr(s, i, 1)
            if (c == "(") d++
            if (c == ")") { d--; if (d == 0) break }
            if (c == "," && d == 1) { second = 1; continue }
            if (second) b = b c; else a = a c
        }
        gsub(/^[ \t]+|[ \t]+$/, "", a); gsub(/^[ \t]+|[ \t]+$/, "", b)
        if (b == "0") continue
        calls++
        if (a == "sys_getpid()") continue
        if (a == "sys_getppid()") { print FILENAME ":" FNR ": `sys_getppid()` is whoever has adopted this child: use _si_to_parent"; continue }
        if (a !~ /^[A-Za-z_][A-Za-z0-9_]*$/) { print FILENAME ":" FNR ": the pid `" a "` is not a checked variable"; continue }
        if (!(a in ok)) print FILENAME ":" FNR ": `" a "` is signalled and never compared with 0 or 1"
    }
}
END { print "#calls " calls + 0 }
'

lint() { awk "$1" "$2"; }

echo "axis 1 — the corpus:"
floor=$(head -1 "$ROOT/tests/tcyr/CORPUS_FLOOR")
find "$ROOT/tests/tcyr" -name '*.tcyr' -type f > "$D/tcyr.lst"
find "$ROOT/tests/fixtures" -name '*.cyr' -type f > "$D/fix.lst"
find "$ROOT/tests/gates" -name '*.sh' -type f ! -name "$NAME.sh" > "$D/sh.lst"
nf=$(wc -l < "$D/tcyr.lst")
[ "$nf" -ge "$floor" ] || _fail "only $nf .tcyr files walked, the floor is $floor"
[ "$(wc -l < "$D/sh.lst")" -ge 400 ] || _fail "only $(wc -l < "$D/sh.lst") gates walked"
[ "$(wc -l < "$D/fix.lst")" -ge 100 ] || _fail "only $(wc -l < "$D/fix.lst") fixtures walked"
cat "$D/tcyr.lst" "$D/fix.lst" "$D/sh.lst" | tr '\n' '\0' | xargs -0 grep -lZ 'sys_kill(' > "$D/kill.lst" || true
xargs -0 awk "$LINT" < "$D/kill.lst" > "$D/live" || _fail "the lint did not run over the corpus"
calls=$(sed -n 's/^#calls //p' "$D/live" | awk '{ n += $1 } END { print n + 0 }')
[ "$calls" -ge 20 ] || _fail "only $calls calls walked: the lint reads nothing"
grep -v '^#calls' "$D/live" | sed "s|^$ROOT/||" > "$D/bad" || true
if [ -s "$D/bad" ]; then
    while IFS= read -r l; do _fail "$l"; done < "$D/bad"
else
    echo "  ok: $nf .tcyr files, $calls signalling calls, each pid checked"
fi

echo "axis 2 — fixtures:"
bad() {   # bad <name> <line wanted> ; the source on stdin
    cat > "$D/$1.tcyr"
    lint "$LINT" "$D/$1.tcyr" | grep -q "^$D/$1.tcyr:$2: " && echo "  ok: refused: $1" || _fail "accepted: $1"
}
good() {
    cat > "$D/$1.tcyr"
    if lint "$LINT" "$D/$1.tcyr" | grep -v '^#calls' > "$D/$1.out"; then _fail "refused: $1: $(head -1 "$D/$1.out")"; else echo "  ok: accepted: $1"; fi
}
bad parsed_pid 4 <<'F'
fn _end(pid): i64 {
    # pid > 0 in a comment is no check
    if (sys_kill(pid, 0) != 0) { return 0; }
    sys_kill(pid, 9);
    return 1;
}
F
bad unchecked_fork 3 <<'F'
var pid = sys_fork();
if (pid == 0) { sys_exit(0); }
sys_kill(pid, SIGKILL);
F
bad checked_elsewhere 5 <<'F'
fn a(pid): i64 { if (pid <= 1) { return 0; }
    return 1;
}
fn b(pid): i64 {
    sys_kill(pid, 9);
    return 0;
}
F
bad loaded_pid 1 <<'F'
if (load64(&p) > 0) { sys_kill(load64(&p), 9); }
F
bad negated_pid 1 <<'F'
if (pid > 0) { sys_kill(0 - pid, 9); }
F
bad whoever_adopted_it 4 <<'F'
var pid = sys_fork();
if (pid == 0) {
    sleep_ms(100);
    sys_kill(sys_getppid(), 14);
}
F
good checked <<'F'
fn r(pid, sig): i64 {
    if (pid <= 1) { return 0; }
    sys_kill(pid, sig);
    return 1;
}
fn s(q): i64 { if (q > 0) { sys_kill(q, 9); } return 0; }
var pp = sys_getppid();
sys_kill(pp, 14);
sys_kill(sys_getpid(), 15);
sys_kill(0 - 1, 0);
F

echo "axis M — each clause deleted accepts its fixture:"
mut() {   # mut <clause> <text to delete> <fixture>
    _m=$(printf '%s' "$LINT" | T="$2" awk 'BEGIN { RS = "\001"; t = ENVIRON["T"] } { i = index($0, t); if (i == 0) exit 3; printf "%s", substr($0, 1, i - 1) substr($0, i + length(t)) }') \
        || { _fail "M $1: the clause is not in the lint"; return 0; }
    if lint "$_m" "$D/$3.tcyr" | grep -v '^#calls' > /dev/null; then _fail "M $1: $3 is still refused"; else echo "  ok: $1 deleted: $3 is accepted"; fi
}
mut per_fn '/^(public |private )?fn / { delete ok }' checked_elsewhere
mut comments '/^[ \t]*#/ { next }' parsed_pid
mut variables 'print FILENAME ":" FNR ": the pid `" a "` is not a checked variable"; ' negated_pid
mut adopted 'print FILENAME ":" FNR ": `sys_getppid()` is whoever has adopted this child: use _si_to_parent"; ' whoever_adopted_it
mut compared 'if (!(a in ok)) print FILENAME ":" FNR ": `" a "` is signalled and never compared with 0 or 1"' unchecked_fork

if [ "$NFAIL" -ne 0 ]; then echo "FAIL: $NAME — $NFAIL check(s) failed"; exit 1; fi
echo "PASS: $NAME ($nf .tcyr files, $calls signalling calls)"
