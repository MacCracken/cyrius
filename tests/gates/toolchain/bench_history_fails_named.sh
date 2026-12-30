#!/bin/sh
# tests/gates/toolchain/bench_history_fails_named.sh — 6.7.21
#
# scripts/bench-history.sh names every bench whose rows are missing, and the run ends 1.
#
# THE DEFECT (6.7.21 strcore review). run_bench recorded what a bench printed and the run ended 0
# whatever had happened to the bench: one that did not compile printed `SKIP: <name> (compile failed)`;
# one that was missing compiled cycc's EMPTY stdin (`cat missing | cycc` exits 0 with a runnable
# binary that prints nothing); one that ran to exit 0 having printed no row recorded nothing. Each read
# as a green run, so CI's `bench-history.sh --tier2` job stayed green with a tier bench's rows gone. (A
# bench that EXITS non-zero was made a FAIL earlier in 6.7.21, 40e450d9a; C5 keeps it pinned.) Now each
# is `FAIL: <name> …`, its rows are not recorded, and every tier's exit ends 1 naming the count.
#
# HOW. Never on the tree: a COPY of the script in a scratch root (it derives its root from its own
# path) with a stub build/cycc — a shell script that "compiles" a stub bench (`ROW <name>`) into a shell
# script printing one row `  stub/<name>: 1ns avg …`, refuses a source holding STUB_NOCOMPILE (exit 1
# and an error line), emits a program that prints no row for STUB_NOROW and one that prints its row and
# exits 3 for STUB_EXIT3, and emits a silent program for EMPTY stdin (the real cycc's answer).
#   C0  control: --tier1 with good stubs -> exit 0, every tier-1 row recorded, no FAIL line
#   C1  bench_str does not compile -> exit 1, `FAIL: bench_str does not compile standalone (cycc exit
#       1)` with the stub's error line, no stub/bench_str row, the other tier-1 rows recorded, the
#       count on stderr
#   C2  the same at --tier2 (CI's run) -> exit 1, and over the whole script (every tier) -> exit 1
#   C3  bench_vec missing -> exit 1, `FAIL: bench_vec is missing`, no row from an empty-stdin compile
#   C4  bench_alloc exits 0 with no row -> exit 1, `FAIL: bench_alloc exited 0 but printed no row`
#   C5  bench_freelist prints its row and exits 3 -> exit 1, `FAIL: bench_freelist exited 3`, its row
#       NOT recorded
#   C6  the copy run from ANOTHER directory -> every bench compiled from the copy's root (the stub
#       marks a compile whose cwd holds no lib/.stub_root `_elsewhere`): cycc resolves `include
#       "lib/…"` from its cwd and falls back to the toolchain store, so a run started elsewhere benched
#       the installed stdlib (bench_str against the 6.7.20 slot died of SIGKILL) and timed tier 3's
#       failing self-compiles
#   C7  (the whole-script run) each phase of the stub's CYRIUS_PROF line is a compiler/phase_<name> row
#       in ns with its decimals kept, whole numbers too: `emit=0.377` is 377000, not 0
#   C8  (the whole script) benches/loop_instructions.sh ends with 1 -> exit 1, `FAIL: loop_instructions exited 1` and its
#       reason; with 77 (a target this box cannot run) the reason and no FAIL. CHANGELOG [6.8.7]
# C0 - C6 (but the whole-script run) under sh, and again under `bash -eo pipefail` when bash is
# installed: the script runs under sh, but a `var=$(failing_cmd)` that trips set -e must not hide here.
#
# MUTATION PROOF (2026-12-14, each a scratch root holding this gate and a mutated script; GREEN on the
# fixed one):
#   m1  run_bench's compile branch back to `cat "$src" | "$CC" … || { SKIP; return; }`   18 (C1-C3)
#   m2  the no-row FAIL dropped                                                           4 (C4)
#   m3  6.7.20's script (dfa5614ea: no bench's status read at all)                       29 (C1-C5)
#   m4  the missing-file test dropped (the redirect fails: "does not compile", not named) 2 (C3)
#   m5  the script's `cd "$REPO_ROOT"` dropped                                            4 (C6)
# mutant: counter_unjudged scripts/bench-history.sh - "        echo \"  FAIL: loop_instructions exited $li_rc\"\n" => "" -> "C8 sh: a loop that is wrong is named"
# mutant: phase_decimals_cut scripts/bench-history.sh - "'[a-z]+=[0-9.]+'" => "'[a-z]+=[0-9]+'" -> "C7 sh: every phase"
set -u
G=bench_history_fails_named
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
SCRIPT="$ROOT/scripts/bench-history.sh"
fails=0
checks=0

check() {
    checks=$((checks + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}

[ -f "$SCRIPT" ] || { echo "FAIL: $G — $SCRIPT missing"; exit 1; }
command -v timeout > /dev/null 2>&1 || { echo "FAIL: $G — needs timeout(1)"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# The benches each tier runs, read from the script, so a renamed or added bench follows.
TIER1=$(sed -n '/^# ── Tier 1/,/^if \[ "\$TIER" = "--tier1" \]/p' "$SCRIPT" \
    | grep -oE 'benches/[a-z_0-9]+\.bcyr' | sed 's|benches/||; s|\.bcyr$||')
ALL=$(grep -oE '^run_bench "\$REPO_ROOT/benches/[a-z_0-9]+\.bcyr"' "$SCRIPT" | sed 's|.*benches/||; s|\.bcyr"$||')
n1=$(printf '%s\n' "$TIER1" | grep -c . || :)
nall=$(printf '%s\n' "$ALL" | grep -c . || :)
for b in bench_str bench_vec bench_alloc bench_freelist; do
    printf '%s\n' "$TIER1" | grep -qx "$b" || { echo "FAIL: $G — premise: $b is not a tier-1 bench of the script"; exit 1; }
done
[ "$n1" -ge 6 ] && [ "$nall" -ge $((n1 + 6)) ] \
    || { echo "FAIL: $G — premise: tier 1 runs $n1 benches, the script $nall (floors 6 / tier 1 + 6)"; exit 1; }
echo "  (tier 1: $n1 benches; every tier: $nall)"

# mkroot DIR: the script, the stub compiler, a good stub source for every bench, a src/main.cyr.
mkroot() {
    mkdir -p "$1/scripts" "$1/build" "$1/benches" "$1/src" "$1/lib" || return 1
    cp "$SCRIPT" "$1/scripts/bench-history.sh" || return 1
    : > "$1/lib/.stub_root"
    echo 'var x = 1;' > "$1/src/main.cyr"
    cat > "$1/build/cycc" <<'STUB'
#!/bin/sh
src=$(cat)
[ "${CYRIUS_PROF:-}" = 1 ] && echo "prof: compile 309.584 ms (pp=41.448 lex=33 scan=25.912 parse=200.050 gvar=8.598 fixup=0.070 emit=0.377 write=0.129 ms)" >&2
echo '#!/bin/sh'
[ -n "$src" ] || { echo 'exit 0'; exit 0; }
case "$src" in
    *STUB_NOCOMPILE*) echo "error:<stdin>:1: stub: this bench does not compile" >&2; exit 1 ;;
esac
name=$(printf '%s\n' "$src" | sed -n 's/^ROW \([a-z_0-9]*\).*/\1/p' | head -n 1)
[ -f lib/.stub_root ] || name="${name}_elsewhere"
case "$src" in
    *STUB_NOROW*) echo 'exit 0' ;;
    *STUB_EXIT3*) echo "echo '  stub/$name: 1ns avg (min=1ns max=1ns) [1 iters]'"; echo 'exit 3' ;;
    *) echo "echo '  stub/$name: 1ns avg (min=1ns max=1ns) [1 iters]'" ;;
esac
exit 0
STUB
    chmod +x "$1/build/cycc" || return 1
    for b in $ALL; do echo "ROW $b" > "$1/benches/$b.bcyr" || return 1; done
    # The counter of the loops' instructions (6.8.7): one line, then what STUB_COUNT says it ends with.
    printf 'echo "x86_64 sieve 5"\necho "stub: why" >&2\nexit "${STUB_COUNT:-0}"\n' > "$1/benches/loop_instructions.sh"
}

# run TAG ROOT SHELL [ARGS] — the copy run from its own root; TAG.out / TAG.err / rc in $rc.
# (CWD=<dir> runs it from there instead.)
run() {
    tag=$1; r=$2; shl=$3; shift 3
    rc=0
    (cd "${CWD:-$r}" && GIT_DIR="$T/no-git" timeout 120 $shl "$r/scripts/bench-history.sh" "$@") \
        > "$T/$tag.out" 2> "$T/$tag.err" || rc=$?
}
# rows ROOT [NAME] — stub rows the run recorded (all, or NAME's)
rows() {
    awk -F, -v n="${2:-}" 'NR > 1 && $4 ~ /^stub\// && (n == "" || $4 == "stub/" n)' "$1/bench-history.csv" \
        | wc -l | tr -d ' '
}
fl() { grep -c "$2" "$T/$1.out" || :; }

SHELLS="sh"
command -v bash > /dev/null 2>&1 && SHELLS="sh bash"
for s in $SHELLS; do
    shl=sh
    [ "$s" = bash ] && shl="bash -eo pipefail"
    echo "== $shl =="

    R="$T/$s-c0"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    run "$s-c0" "$R" "$shl" --tier1
    check "C0 $s: --tier1 with good benches exits 0" 0 "$rc"
    check "C0 $s: every tier-1 row recorded" "$n1" "$(rows "$R")"
    check "C0 $s: no FAIL line" 0 "$(fl "$s-c0" 'FAIL')"

    R="$T/$s-c1"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    echo "ROW bench_str STUB_NOCOMPILE" > "$R/benches/bench_str.bcyr"
    run "$s-c1" "$R" "$shl" --tier1
    check "C1 $s: an uncompilable bench ends the run 1" 1 "$rc"
    check "C1 $s: it is named" 1 "$(fl "$s-c1" '^  FAIL: bench_str does not compile standalone (cycc exit 1)')"
    check "C1 $s: its error line is shown" 1 "$(fl "$s-c1" 'error:<stdin>:1: stub: this bench does not compile')"
    check "C1 $s: no SKIP line" 0 "$(fl "$s-c1" 'SKIP')"
    check "C1 $s: no row of it" 0 "$(rows "$R" bench_str)"
    check "C1 $s: the other tier-1 rows recorded" $((n1 - 1)) "$(rows "$R")"
    check "C1 $s: the count on stderr" 1 "$(grep -c '^error: 1 benchmark(s) failed' "$T/$s-c1.err" || :)"
    run "$s-c2" "$R" "$shl" --tier2
    check "C2 $s: the same at --tier2 (CI's run) ends 1" 1 "$rc"
    check "C2 $s: ... naming it" 1 "$(fl "$s-c2" '^  FAIL: bench_str does not compile standalone')"
    if [ "$s" = sh ]; then
        run "$s-c2all" "$R" "$shl"
        check "C2 $s: the same over every tier ends 1" 1 "$rc"
        check "C2 $s: ... after BENCHMARKS.md is written" 1 "$(fl "$s-c2all" '^Updated BENCHMARKS.md')"
        check "C7 $s: every phase of the CYRIUS_PROF line is a row, in ns" \
            "pp=41448000 lex=33000000 scan=25912000 parse=200050000 gvar=8598000 fixup=70000 emit=377000 write=129000" \
            "$(awk -F, '$4 ~ /^compiler\/phase_/ {sub(/^compiler\/phase_/, "", $4); printf "%s%s=%s", s, $4, $5; s = " "}' "$R/bench-history.csv")"
        R="$T/$s-c8"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
        STUB_COUNT=1 run "$s-c8" "$R" "$shl"
        check "C8 $s: a loop whose count failed ends the run 1" 1 "$rc"
        check "C8 $s: a loop that is wrong is named" 1 "$(fl "$s-c8" '^  FAIL: loop_instructions exited 1')"
        check "C8 $s: ... with its reason" 1 "$(fl "$s-c8" '^      stub: why')"
        R="$T/$s-c8b"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
        STUB_COUNT=77 run "$s-c8b" "$R" "$shl"
        check "C8 $s: a target that cannot run here is no failure" 0 "$rc"
        check "C8 $s: ... and is named" 1 "$(fl "$s-c8b" '^  stub: why')"
    fi

    R="$T/$s-c3"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    rm -f "$R/benches/bench_vec.bcyr"
    run "$s-c3" "$R" "$shl" --tier1
    check "C3 $s: a missing bench ends the run 1" 1 "$rc"
    check "C3 $s: it is named" 1 "$(fl "$s-c3" '^  FAIL: bench_vec is missing')"
    check "C3 $s: the other tier-1 rows recorded" $((n1 - 1)) "$(rows "$R")"

    R="$T/$s-c4"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    echo "ROW bench_alloc STUB_NOROW" > "$R/benches/bench_alloc.bcyr"
    run "$s-c4" "$R" "$shl" --tier1
    check "C4 $s: a bench printing no row ends the run 1" 1 "$rc"
    check "C4 $s: it is named" 1 "$(fl "$s-c4" '^  FAIL: bench_alloc exited 0 but printed no row')"

    R="$T/$s-c5"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    echo "ROW bench_freelist STUB_EXIT3" > "$R/benches/bench_freelist.bcyr"
    run "$s-c5" "$R" "$shl" --tier1
    check "C5 $s: a bench exiting 3 ends the run 1" 1 "$rc"
    check "C5 $s: it is named" 1 "$(fl "$s-c5" '^  FAIL: bench_freelist exited 3')"
    check "C5 $s: its row NOT recorded" 0 "$(rows "$R" bench_freelist)"

    R="$T/$s-c6"; mkroot "$R" || { echo "FAIL: $G — could not stage $R"; exit 1; }
    mkdir -p "$T/elsewhere"
    CWD="$T/elsewhere" run "$s-c6" "$R" "$shl" --tier1
    check "C6 $s: a run started in another directory exits 0" 0 "$rc"
    check "C6 $s: every tier-1 bench compiled from the copy's root" "$n1" \
        "$(awk -F, 'NR > 1 && $4 ~ /^stub\// && $4 !~ /_elsewhere$/' "$R/bench-history.csv" | wc -l | tr -d ' ')"
    check "C6 $s: none compiled from the caller's directory" 0 \
        "$(awk -F, 'NR > 1 && $4 ~ /_elsewhere$/' "$R/bench-history.csv" | wc -l | tr -d ' ')"
done
case "$SHELLS" in *bash*) ;; *) echo "  SKIP: bash not installed: the bash -eo pipefail pass did not run"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)) ;; esac

echo ""
if [ "$fails" -gt 0 ]; then
    for f in "$T"/*.err; do
        [ -s "$f" ] && { echo "  ($(basename "$f"), first lines)"; sed -n '1,3p' "$f" | sed 's/^/    /'; }
    done
    echo "FAIL: $G — $fails of $checks checks failed"
    exit 1
fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — $checks checks"
exit 0
