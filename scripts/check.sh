#!/bin/sh
# scripts/check.sh — thin shim around programs/checks/main.cyr.
#
# v5.9.1 (2026-05-06) — first slot of the v5.9.x sovereignty pass
# (bash-toolchain → cyrius). The dispatcher logic that used to live
# here (~743 LOC of bash) moved into cyrius. At v6.0.90 the monolithic
# programs/check.cyr (10.2K LoC) was split into programs/checks/
# (slim dispatcher main.cyr + per-suite files). This shim:
#   1. cd's to the repo root so child gates see the expected CWD,
#   2. builds build/cyrius_check on demand (mirrors the v5.8.44
#      auto-build pattern for build/cyrius_api_surface),
#   3. runs the binary and exits with its status — NEVER `exec`, because the
#      EXIT trap that removes the staged CYRIUS_HOME must run. CHANGELOG [6.6.6]
#
# USAGE: `sh scripts/check.sh` is the full run. `sh scripts/check.sh <selector>` runs ONE
# driver suite, one gate bucket or one gate; `--list` prints every selector and an
# unrecognised one exits 2 listing them. Both selector vocabularies are DERIVED from the
# registrations (the driver's own suite table; this file's `_chk_gate` lines plus the
# `_gate(…, "tests/gates/…")` literals in programs/checks/*.cyr), never written down twice.
# CHANGELOG [6.6.6]
#
# The fmt/lint walkers live in lib/audit_walk.cyr only (the driver's fmt + lint suites and
# `cyrius audit` share them). Their bash twin scripts/lib/audit-walk.sh had no caller left
# and was deleted at 6.6.7.

set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# ── ⛔ v6.6.6: EVERY GATE RUNS, AND THE VERDICT IS THE SUMMARY AT THE END ─────────────
#
# THE DEFECT. This script is `set -e` and used to invoke the check binary as a bare
# `"$CHECK_BIN"`, then the shell gates below it as bare `sh "$ROOT/tests/gates/…"`. So the
# FIRST red row anywhere aborted the whole script: one failing row in the checks driver —
# a stale doc stamp, say — and NOT ONE of the shell gates after it ever executed, while the
# binary's own "N passed, M failed" line was the last thing printed and read exactly like a
# full run. Measured this release: bite 14's genuinely RED `method_call_runs_every_callee`
# gate was invisible for a whole slot behind a stale doc-stamp row. A suite that stops at
# the first failure reports the first failure, not the state of the tree.
#
# THE RULE, and it is the reason for the manifest below: a gate that did not run is NOT a
# pass and must never be summarised as one. The expected gate list is derived from THIS
# FILE'S OWN SOURCE (`^_chk_gate "$ROOT/…"`), so it cannot drift from the calls; anything on
# that list with no recorded result is printed under NOT RUN. The summary is an EXIT trap,
# so it prints even if something aborts the script anyway — an abort then shows up as a
# long NOT RUN list rather than as silence. CHANGELOG [6.6.6]
_CHK_RESULTS=""       # one "<STATUS> <name>" line per gate that produced a result
_CHK_FAILS=0
_CHK_STAGED_DIR=""    # the throwaway CYRIUS_HOME to remove, when we staged one
_CHK_STARTED=0        # 1 once we are past setup, i.e. once a summary is meaningful
_CHK_DRIVER="programs/checks (the cyrius check binary)"

# The shell gates this script is supposed to run, read back out of its OWN source. One
# reader for the summary and for the selector below, so a targeted run and the NOT RUN
# bookkeeping can never disagree about what the registered set is.
_chk_shell_manifest() {
    grep -oE '^_chk_gate "\$ROOT/[^"]+"' "$ROOT/scripts/check.sh" \
        | sed 's|^_chk_gate "\$ROOT/||; s|"$||'
}
# What THIS run is expected to produce results for. A full run expects all of them; a
# targeted shell-gate run narrows it, so the summary does not report the rest as NOT RUN.
_CHK_MANIFEST=$(_chk_shell_manifest)

# ⛔ 6.6.8 — EVERY CHILD RUNS AS `& wait`, UNDER THE SUPERVISOR, AND A SIGNAL IS FORWARDED.
# A gate used to run as a foreground `sh "$_g"` and the driver as a foreground `"$CHECK_BIN"`.
# Three measured defects came with that:
#   * POSIX runs a trap only after the FOREGROUND command returns, so `kill <this pid>` did
#     nothing until the current gate finished — and when the driver was that command, until
#     the whole ~13-minute driver run finished. `wait` is interruptible; a foreground child
#     is not. So each child runs in the background and is waited for, and the INT/TERM/HUP
#     traps below forward SIGTERM to it (TERM, not the signal received: a `&` job starts with
#     SIGINT ignored, and that ignore is inherited) and wait for it before the summary.
#   * a SIGKILLed check.sh left the gate's sh at PPID=1 with its children alive, and no gate
#     run here had any deadline. Each gate now runs under `cyrius_check --run-gate`
#     (programs/checks/run_gate.cyr): a subreaper in THIS process group (no setsid, so
#     Ctrl-C, `timeout sh check.sh` and `kill -- -PGID` keep reaching everything) with
#     PDEATHSIG, the CYRIUS_CHECK_LONG_TIMEOUT deadline, and TERM -> grace -> KILL of the
#     gate's whole tree so its EXIT trap still removes its mktemp dir.
#   * the driver supervises itself the same way (it re-execs under the supervisor), so a
#     forwarded TERM ends ITS tree in order too. CHANGELOG [6.6.8]
_CHK_CHILD=""
_CHK_RC=0
_chk_run_bg() {
    "$@" &
    _CHK_CHILD=$!
    _CHK_RC=0
    wait "$_CHK_CHILD" || _CHK_RC=$?
    _CHK_CHILD=""
    return 0
}

# Run one shell gate. ALWAYS returns 0 — `set -e` must not turn a red gate into an abort;
# the tally is the verdict.
_chk_gate() {
    _g=$1
    shift
    _gn=${_g#"$ROOT/"}
    if [ ! -f "$_g" ]; then
        echo "  FAIL: $_gn — gate script is MISSING"
        _CHK_RESULTS="$_CHK_RESULTS
MISSING $_gn"
        _CHK_FAILS=$((_CHK_FAILS + 1))
        return 0
    fi
    if [ "$_CHK_PAR" = 1 ]; then _chk_enqueue "$_g"; return 0; fi
    _chk_run_bg "$CHECK_BIN" --run-gate "$_g" "$@"
    _chk_score "$_gn" "$_CHK_RC"
    return 0
}
# The verdict of one gate run: `$1` its name, `$2` the exit status `--run-gate` reported.
_chk_score() {
    _gn=$1
    _grc=$2
    if [ "$_grc" = 0 ]; then
        _CHK_RESULTS="$_CHK_RESULTS
PASS $_gn"
    elif [ "$_grc" = 77 ]; then
        # ⛔ 6.6.11: 77 is the gate saying it could NOT run its check (a missing tool, host or
        # fixture — its own SKIP line above says which). It used to have no way to say so but
        # `exit 0`, and was scored PASS. A SKIP is its own result and its own count, never a
        # pass; under CYRIUS_CHECK_NO_SKIP=1 it is a FAIL — the same rule the driver's rows
        # follow (`_gate_score` in programs/checks/main.cyr). CHANGELOG [6.6.11]
        if [ "$_CHK_NO_SKIP" = 1 ]; then
            echo "  ^^ SKIP REFUSED (CYRIUS_CHECK_NO_SKIP=1 — a gate that could not run is a FAIL): $_gn"
            _CHK_RESULTS="$_CHK_RESULTS
FAIL $_gn"
            _CHK_FAILS=$((_CHK_FAILS + 1))
        else
            echo "  ^^ SKIP (exit 77 — the gate could not run its check; NOT a pass): $_gn"
            _CHK_RESULTS="$_CHK_RESULTS
SKIP $_gn"
            _CHK_SKIPS=$((_CHK_SKIPS + 1))
        fi
    elif [ "$_grc" = 124 ]; then
        # 124 from --run-gate is its deadline and nothing else (a gate's own 124 is reported
        # as 1 — programs/checks/run_gate.cyr). A timeout is a failure, and says it was one.
        # CHANGELOG [6.6.8]
        echo "  ^^ TIMEOUT (killed at the CYRIUS_CHECK_LONG_TIMEOUT deadline): $_gn"
        _CHK_RESULTS="$_CHK_RESULTS
FAIL $_gn"
        _CHK_FAILS=$((_CHK_FAILS + 1))
        _CHK_TIMEOUTS=$((_CHK_TIMEOUTS + 1))
    else
        echo "  ^^ FAILED (exit $_grc): $_gn"
        _CHK_RESULTS="$_CHK_RESULTS
FAIL $_gn"
        _CHK_FAILS=$((_CHK_FAILS + 1))
    fi
    return 0
}

# The driver's verdict (`$1`, its exit status) and its SKIP rows (`--skip-report`) into the tally.
_chk_driver_result() {
    _CHK_DRIVER_RC=$1
    while IFS= read -r _dsk || [ -n "$_dsk" ]; do
        [ -n "$_dsk" ] || continue
        _CHK_RESULTS="$_CHK_RESULTS
DSKIP $_dsk"
        _CHK_DRV_SKIPS=$((_CHK_DRV_SKIPS + 1))
    done < "$_CHK_DRV_SKIPS_F"
    _CHK_SKIPS=$((_CHK_SKIPS + _CHK_DRV_SKIPS))
    if [ "$_CHK_DRIVER_RC" = "0" ]; then
        _CHK_RESULTS="$_CHK_RESULTS
PASS $_CHK_DRIVER"
    else
        _CHK_RESULTS="$_CHK_RESULTS
FAIL $_CHK_DRIVER"
        _CHK_FAILS=$((_CHK_FAILS + 1))
        echo ""
        echo "  ^^ FAILED (exit $_CHK_DRIVER_RC): $_CHK_DRIVER"
        echo "  CONTINUING — the shell gates below still run; the verdict is the summary at the end."
    fi
    return 0
}

# 6.7.0 — the parallel full run (see the driver block below for why). Worker count: CYRIUS_CHECK_JOBS
# (1 = the serial run), default half the online CPUs, capped at 8.
_chk_jobs() {
    _j="${CYRIUS_CHECK_JOBS:-}"
    if [ -z "$_j" ]; then
        _j=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
        case "$_j" in ''|*[!0-9]*) _j=2 ;; esac
        _j=$((_j / 2))
        if [ "$_j" -gt 8 ]; then _j=8; fi
        if [ "$_j" -lt 1 ]; then _j=1; fi
    fi
    case "$_j" in
        ''|*[!0-9]*|0) printf "error: CYRIUS_CHECK_JOBS must be a positive integer (1 = serial); got '%s'\n" "$_j" >&2; exit 2 ;;
    esac
    echo "$_j"
}
# A gate for the pool, or — `# check: serial` in its text — for the quiet run after it.
_chk_enqueue() {
    if grep -q '^# check: serial' "$1" 2>/dev/null; then echo "$1" >> "$_CHK_PDIR/serial"
    else echo "$1" >> "$_CHK_PDIR/queue"; fi
    return 0
}
# Start the driver in the background (its `_gate` rows skipped) and queue its gate scripts.
_chk_par_start() {
    _chk_driver_gate_manifest | while IFS= read -r _m; do [ -n "$_m" ] && _chk_enqueue "$ROOT/$_m"; done
    CYRIUS_CHECK_GATES_ELSEWHERE=1 "$CHECK_BIN" --skip-report "$_CHK_DRV_SKIPS_F" > "$_CHK_PDIR/driver.log" 2>&1 &
    _CHK_DRV_PID=$!
    _CHK_CHILD="$_CHK_DRV_PID"
    echo "check: PARALLEL run — the driver in the background; every gate script queued for a pool of $_CHK_JOBS (CYRIUS_CHECK_JOBS=1 for the serial run)"
    return 0
}
# Run the pool, wait for the driver, run the serial gates, then report everything in order.
_chk_par_drain() {
    [ "$_CHK_PAR" = 1 ] || return 0
    cat > "$_CHK_PDIR/one.sh" <<'ONE'
echo $$ >> "$CHK_PD/pids"
i=${1%% *}
g=${1#* }
"$CHK_BIN" --run-gate "$g" > "$CHK_PD/$i.log" 2>&1
echo $? > "$CHK_PD/$i.rc"
ONE
    awk '{print NR " " $0}' "$_CHK_PDIR/queue" > "$_CHK_PDIR/numbered"
    CHK_PD="$_CHK_PDIR" CHK_BIN="$CHECK_BIN" xargs -P "$_CHK_JOBS" -I{} sh "$_CHK_PDIR/one.sh" {} < "$_CHK_PDIR/numbered" &
    _xp=$!
    _CHK_CHILD="$_CHK_DRV_PID $_xp"
    _CHK_RC=0
    wait "$_xp" || true
    wait "$_CHK_DRV_PID" || _CHK_RC=$?
    _CHK_CHILD=""
    cat "$_CHK_PDIR/driver.log"
    _chk_driver_result "$_CHK_RC"
    while IFS= read -r _ln; do
        _i=${_ln%% *}
        _g=${_ln#* }
        cat "$_CHK_PDIR/$_i.log" 2>/dev/null
        _r=$(cat "$_CHK_PDIR/$_i.rc" 2>/dev/null || echo 1)
        _chk_score "${_g#"$ROOT/"}" "$_r"
    done < "$_CHK_PDIR/numbered"
    if [ -s "$_CHK_PDIR/serial" ]; then
        echo "check: the $(wc -l < "$_CHK_PDIR/serial" | tr -d ' ') \`# check: serial\` gate(s), alone:"
        _CHK_PAR=0
        while IFS= read -r _g; do _chk_gate "$_g"; done < "$_CHK_PDIR/serial"
        _CHK_PAR=1
    fi
    return 0
}

_CHK_DONE=0
_CHK_SIGNAL=""
_CHK_TIMEOUTS=0
_CHK_SKIPS=0
_CHK_DRV_SKIPS=0        # of _CHK_SKIPS, the driver's own SKIP rows (its --skip-report)
_CHK_DRV_SKIPS_F=""
_CHK_DRV_SKIPS_RM=""    # the private dir holding it, when no staged home did
_CHK_PAR=0              # 6.7.0: 1 = this full run is the PARALLEL one (_chk_par_*)
_CHK_PDIR=""            # its private work dir (queue, per-gate logs and exit codes)
_CHK_DRV_PID=
_CHK_NO_SKIP=0
# CYRIUS_CHECK_NO_SKIP: "1" = a gate that exits 77 (could not run) is a FAIL; unset, empty or
# "0" = it is reported and counted as a SKIP. Anything else is REFUSED (exit 2) — `=true` or
# `=yes` silently meaning "off" would make the strict mode a no-op. The SAME contract as the
# driver's `_read_no_skip` (programs/checks/main.cyr), which reads the same variable for its
# own rows; this file used to read it not at all. Called only once a RUN is about to start
# (`--list` / `--resolve` / `--registry` run nothing and ignore it). CHANGELOG [6.6.11]
_chk_read_no_skip() {
    case "${CYRIUS_CHECK_NO_SKIP:-}" in
        ''|0) _CHK_NO_SKIP=0 ;;
        1)    _CHK_NO_SKIP=1 ;;
        *)    printf "error: CYRIUS_CHECK_NO_SKIP must be 1 (a SKIP gate fails) or 0/unset; got '%s'\n" \
                  "$CYRIUS_CHECK_NO_SKIP" >&2
              exit 2 ;;
    esac
}
_chk_finish() {
    _xrc=$?
    # INT/TERM handlers `exit`, which re-enters via the EXIT trap in some shells.
    if [ "$_CHK_DONE" = "1" ]; then exit "$_xrc"; fi
    _CHK_DONE=1
    case "$_CHK_SIGNAL" in
        INT)  _xrc=130 ;;
        TERM) _xrc=143 ;;
        HUP)  _xrc=129 ;;
    esac
    if [ -n "$_CHK_STAGED_DIR" ]; then rm -rf "$_CHK_STAGED_DIR"; fi
    if [ -n "$_CHK_DRV_SKIPS_RM" ]; then rm -rf "$_CHK_DRV_SKIPS_RM"; fi
    if [ -n "$_CHK_PDIR" ]; then rm -rf "$_CHK_PDIR"; fi
    # A run interrupted while building the driver leaves its per-run side files (6.6.20).
    if [ -n "${_CHK_BIN_NEW:-}" ]; then rm -f "$_CHK_BIN_NEW" "$_CHK_BIN_ERR"; fi
    if [ "$_CHK_STARTED" != "1" ]; then exit "$_xrc"; fi

    # Everything THIS run is supposed to have produced a result for (the full registered
    # set, or the subset a targeted run selected — see _CHK_MANIFEST).
    _manifest="$_CHK_MANIFEST"
    _total=$(printf '%s\n' "$_manifest" | grep -c . || true)
    _notrun=""
    _nnot=0
    for _m in $_manifest; do
        if ! printf '%s\n' "$_CHK_RESULTS" | grep -qx "PASS $_m"; then
            if ! printf '%s\n' "$_CHK_RESULTS" | grep -qxE "(FAIL|MISSING|SKIP) $_m"; then
                _notrun="$_notrun $_m"
                _nnot=$((_nnot + 1))
            fi
        fi
    done
    echo ""
    echo "── check.sh summary ────────────────────────────────────────────────"
    # Two INDEPENDENTLY derived numbers that have to add up: results recorded (counted
    # from the tally) and gates with no result (counted from the manifest). If they do not
    # sum to the registered total, this bookkeeping is itself broken — say so rather than
    # printing a self-consistent lie, which is the failure mode this whole block exists for.
    _res_n=$(printf '%s\n' "$_CHK_RESULTS" | grep -cE '^(PASS|FAIL|MISSING|SKIP) (tests/gates|scripts)/' || true)
    printf '  shell gates: %s of %s produced a result, %s NOT RUN\n' "$_res_n" "$_total" "$_nnot"
    printf '  failures:    %s (the check binary counts as one row here)\n' "$_CHK_FAILS"
    printf '  skipped:     %s (%s shell gate(s) exited 77 + %s driver row(s) — could not run their check; NOT passes%s)\n' \
        "$_CHK_SKIPS" "$((_CHK_SKIPS - _CHK_DRV_SKIPS))" "$_CHK_DRV_SKIPS" \
        "$( [ "$_CHK_NO_SKIP" = 1 ] && echo '' || echo '; CYRIUS_CHECK_NO_SKIP=1 makes them failures' )"
    if [ "$_CHK_TIMEOUTS" != "0" ]; then
        printf '  timeouts:    %s of those failures were a gate killed at its deadline (CYRIUS_CHECK_LONG_TIMEOUT) — see the TIMEOUT lines\n' "$_CHK_TIMEOUTS"
    fi
    if [ "$((_res_n + _nnot))" != "$_total" ]; then
        printf '  ⚠ BOOKKEEPING: %s + %s != %s — this summary cannot be trusted\n' \
            "$_res_n" "$_nnot" "$_total"
    fi
    if [ "$_CHK_FAILS" != "0" ]; then
        echo "  FAILED:"
        printf '%s\n' "$_CHK_RESULTS" | grep -E '^(FAIL|MISSING) ' | sed 's/^/    /'
    fi
    if [ "$_CHK_SKIPS" != "0" ]; then
        echo "  SKIPPED — these ran but could not check anything, and are NOT passes:"
        printf '%s\n' "$_CHK_RESULTS" | grep -E '^SKIP ' | sed 's/^SKIP /    /'
        printf '%s\n' "$_CHK_RESULTS" | grep -E '^DSKIP ' | sed 's/^DSKIP /    (driver row) /'
    fi
    if [ "$_nnot" != "0" ]; then
        echo "  NOT RUN — these did NOT execute and are NOT passes:"
        for _m in $_notrun; do echo "    $_m"; done
    fi
    if [ -n "$_CHK_SIGNAL" ]; then
        echo "  INTERRUPTED by SIG$_CHK_SIGNAL — the running child was sent SIGTERM and waited for"
        echo "────────────────────────────────────────────────────────────────────"
        exit "$_xrc"
    fi
    if [ "$_CHK_FAILS" = "0" ] && [ "$_nnot" = "0" ] && [ "$_CHK_SKIPS" != "0" ]; then
        echo "  GREEN, with $_CHK_SKIPS gate(s) SKIPPED — no failure, but not everything was checked"
        echo "────────────────────────────────────────────────────────────────────"
        exit "$_xrc"
    fi
    if [ "$_CHK_FAILS" = "0" ] && [ "$_nnot" = "0" ]; then
        echo "  ALL GREEN"
        echo "────────────────────────────────────────────────────────────────────"
        exit "$_xrc"
    fi
    echo "────────────────────────────────────────────────────────────────────"
    exit 1
}
# INT/TERM as well as EXIT: interrupting a long run is exactly when you most need to be
# told which gates never executed, and dash does not run an EXIT trap on an untrapped INT.
# 6.6.8: the signal is FORWARDED (as SIGTERM) to the child being waited for, and that child
# is waited for, before the summary — see _chk_run_bg.
_chk_on_signal() {
    _CHK_SIGNAL=$1
    if [ -n "$_CHK_CHILD" ]; then
        # shellcheck disable=SC2086 — a list of pids in a parallel run (_chk_par_drain)
        kill -TERM $_CHK_CHILD 2>/dev/null || true
        if [ -n "$_CHK_PDIR" ] && [ -f "$_CHK_PDIR/pids" ]; then kill -TERM $(cat "$_CHK_PDIR/pids") 2>/dev/null || true; fi
        wait $_CHK_CHILD 2>/dev/null || true
    fi
    _chk_finish
}
trap _chk_finish EXIT
trap '_chk_on_signal INT' INT
trap '_chk_on_signal TERM' TERM
trap '_chk_on_signal HUP' HUP

# ── v6.6.6 (bite 27b): REAP THE STAGED HOMES A KILLED RUN LEFT BEHIND ────────────────
#
# THE DEFECT. The EXIT/INT/TERM trap above removes this run's staged CYRIUS_HOME, and bite
# 25b fixed the one path that escaped it. Neither can help with SIGKILL: no trap runs, and
# the ~19 MB tree stays in $TMPDIR for ever. Five of them (95 MB) were sitting in /tmp when
# this was written, the oldest three hours old, on a box where /tmp is RAM.
#
# ⚠ REAPED BY AGE AND BY OWNERSHIP, NEVER BY COUNT — the same rule, and for the same
# reason, as cross-os-selfhost.sh's `_co_reap_stale` for its `_cyaud_*` staging dirs: "keep
# the newest N" deletes a LIVE run's tree the moment two runs overlap, and several lanes run
# check.sh at once on this box. So a home is reclaimed only when BOTH hold:
#   * it has not been touched for $CYRIUS_CHECK_REAP_MINS minutes (default 240 — a full run
#     is ~13 minutes, so four hours is finished by definition), AND
#   * the run that created it is gone. Every home carries `.owner`, written with the
#     creating shell's PID as the FIRST thing after mktemp, so the window in which a live
#     home looks unowned is microseconds; `kill -0` is the liveness oracle, and a PID we
#     cannot signal counts as ALIVE (the safe direction — we decline to delete).
# Best-effort throughout: a reap that fails must never fail the run.
#
# ⛔ VALIDATE THE KNOB BEFORE USING IT — it is the age gate's only input and a bad value
# turns the gate OFF, not up. As first written this was used raw in `[ "$_CHK_REAP_MINS"
# -gt 0 ]`, so `CYRIUS_CHECK_REAP_MINS=4h` made that test ERROR (`[: 4h: integer expected`,
# rc 2 → false), the `-mmin` filter was skipped, and EVERY unowned home became eligible
# whatever its age — measured: a two-minute-old home was reaped. That is live on this box,
# where lanes running a check.sh older than this change stage homes with no `.owner` at
# all: one typo'd env var and a running lane's home is deleted. Same `*[!0-9]*` guard
# `_chk_home_is_owned` already applies to the `.owner` PID, and it is LOUD — a knob that
# silently did not mean what you typed is how this defect got written in the first place.
# CHANGELOG [6.6.6]
_CHK_REAP_MINS="${CYRIUS_CHECK_REAP_MINS:-240}"
case "$_CHK_REAP_MINS" in
    ''|*[!0-9]*)
        printf "check: CYRIUS_CHECK_REAP_MINS='%s' is not a whole number of minutes — using 240\n" \
            "$_CHK_REAP_MINS" >&2
        _CHK_REAP_MINS=240
        ;;
esac
# ⛔ 6.6.8: the two DEADLINE knobs, checked once here the same way. The binary read them with
# atoi, so `2m` meant 2 s and `abc`, '' or ` 120` meant 0 — which DISABLES the deadline. The
# binary now refuses a non-digit value itself (lib/regression.cyr), but every child it spawns
# would say so again; here it is said once and the variable is dropped, so every child uses
# the default. 0 stays valid: it is the documented "no deadline". At most 9 digits, the
# binary's own limit — a longer value passed here and was then refused by every child, once
# each, which is the repetition this block exists to stop. CHANGELOG [6.6.8]
for _kv in CYRIUS_CHECK_TIMEOUT CYRIUS_CHECK_LONG_TIMEOUT; do
    eval "_kval=\${$_kv-__unset__}"
    case "$_kval" in
        __unset__) ;;
        ''|*[!0-9]*|??????????*)
            printf "check: %s='%s' is not a whole number of seconds (digits only, at most 9) — IGNORED, the default deadline stays in force\n" \
                "$_kv" "$_kval" >&2
            unset "$_kv"
            ;;
    esac
done
# 6.7.6 (lane C) — the dependency switches belong to the CALLER's shell, never to the suite: a
# CYRIUS_LOCAL=1 in a profile (the documented way to build against sibling checkouts) would turn
# every gate whose fixture declares a `path` beside git/tag into a local-mode run, and
# CYRIUS_LOCKED / CYRIUS_LIB_OVERLAY likewise. A gate that tests one sets it itself.
unset CYRIUS_LOCAL CYRIUS_LOCKED CYRIUS_LIB_OVERLAY
# 6.7.8 (C2-7) — the bounds-checked mode belongs to the CALLER's shell, never to a self-build: an
# inherited CYRIUS_BOUNDS=1 would switch it on for every compile below. A gate that tests the mode
# sets it itself.
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE
# 6.7.8 — the allocator poison mode is the other way round: an inherited CYRIUS_POISON STAYS for
# the suite (`CYRIUS_POISON=1 sh scripts/check.sh` compiles every test in the poison mode; a gate that
# measures the normal build — the compiler's bytes, the block cache — unsets it itself, 6.7.22), but
# never reaches a SELF-BUILD. The compiler and the toolchain include lib/alloc.cyr, which reads it
# (`1` on; `0` or empty off; any other value refused — 6.7.11), so the staged toolchain refresh and
# the check driver would be built in the poison mode — different binaries, written into build/ and
# kept for the next run — or, under any other non-0 value, not built at all.
# Every self-build below runs through `_chk_selfbuild <cmd> <args...>` (the cyrius check driver's
# own self-host rows already spawn the compiler with an empty environment; its .tcyr phase hands
# each compile the caller's CYRIUS_POISON — `_tcyr_cc_envp`, CHANGELOG [6.7.19]).
# Gate: tests/gates/toolchain/selfbuild_poison_scrubbed.sh. CHANGELOG [6.7.8]
_chk_selfbuild() { ( unset CYRIUS_POISON; "$@" ); }
_chk_home_is_owned() {
    [ -f "$1/.owner" ] || return 1
    _op=$(cat "$1/.owner" 2>/dev/null || true)
    case "$_op" in
        ''|*[!0-9]*) return 1 ;;
    esac
    kill -0 "$_op" 2>/dev/null
}
_chk_reap_stale_homes() {
    _rtmp="${TMPDIR:-/tmp}"
    [ -d "$_rtmp" ] || return 0
    _reaped=0
    for _h in "$_rtmp"/cyrius-check-home.*; do
        [ -d "$_h" ] || continue
        if [ "$_CHK_REAP_MINS" -gt 0 ]; then
            # find is the age oracle; -mmin/-maxdepth are POSIX and present on BSD find too.
            [ -n "$(find "$_h" -maxdepth 0 -type d -mmin +"$_CHK_REAP_MINS" 2>/dev/null)" ] || continue
        fi
        if _chk_home_is_owned "$_h"; then continue; fi
        rm -rf "$_h" 2>/dev/null || true
        [ -d "$_h" ] || _reaped=$((_reaped + 1))
    done
    if [ "$_reaped" -gt 0 ]; then
        printf "check: reaped %s stale staged CYRIUS_HOME tree(s) in %s (unowned, older than %s min)\n" \
            "$_reaped" "$_rtmp" "$_CHK_REAP_MINS"
    fi
}
_chk_reap_stale_homes

# ── 6.6.20: the CLI's own temp dirs, left by a process that died without cleaning up ──
# `cyrius` makes `$TMPDIR/cyrius-<pid>[-t<nonce>][-<n>]` and removes it on a NORMAL exit
# (`_cbt_tmpdir_cleanup`, cbt/build.cyr) and, since 6.7.12, on SIGTERM / SIGINT / SIGHUP (the kill
# handler, cbt/sigclean.cyr, which unlinks the in-flight compile's scratch first). Any other signal
# death skips that — SIGPIPE from `cyrius … | head` leaves an EMPTY dir, SIGKILL leaves
# `test_bin` / `cc_err` — and the
# installed 6.6.0–6.6.5 CLIs never cleaned up at all, so the dirs pile up by the hundred.
# The same rule as the homes above: by AGE ($CYRIUS_CHECK_REAP_MINS) and by OWNERSHIP (the
# pid in the NAME is dead to both `kill -0` and `ps -p` — a pid we cannot signal is not
# dead), never by count; only names of exactly that shape, only dirs this user owns.
# Best-effort: a reap that fails never fails the run. CHANGELOG [6.6.20]
# ⛔ AND BY CONTENTS (6.7.11, user 2026-10-13). This was `rmdir` only, so a run killed mid-compile
# (by any signal until 6.7.12's handler; by SIGKILL still) kept its dir for ever: the in-flight compile's `cpp_<pid>`, `cc_err` and `<out>.tmp.<pid>` (on
# 2026-10-13, 485 dead-pid dirs in /tmp held only such names; 3 held test_bin + test_out — the
# CLI's failure paths already unlink, so these are kills). A dir is removed WHOLE when every entry is a
# regular file named in the CLI's scratch vocabulary below; anything else — `test_bin` (a
# SIGKILLed test's post-mortem) and `test_out` with it, the `cyrius lsp` build it tells the user
# to copy out, a directory, a link, a name not listed — keeps the dir and all of it.
# The vocabulary is every `_cbt_tmpfile` name in cbt/ but those post-mortems and the three
# directories (`deps`, `locked-deps`, `pin-move-deps`), plus the names an older CLI wrote (`sha_out`;
# `covx_out` / `fuzz_outa` / `fuzz_outb`, a captured run reads a pipe since 6.7.21) — tests/gates/toolchain/check_stale_home_reaper.sh derives
# it from cbt/ and fails when this list and the source part. `_N` names take a number
# (`cpp_<pid>`, `dlverifyerr<t>`); any listed name may carry compile()'s `.tmp.<digits>` (its output
# before the rename; the digits a random draw since 6.7.18, CYRIUS-2026-0046).
_CHK_CLI_SCRATCH="cap_err cap_out cc_err covx_out dep_verify_conv dep_verify_index dep_verify_out dep_verify_paths distlib_err distlib_onbase dt_src fuzz_err fuzz_errb fuzz_outa fuzz_outb git_err git_rev_out lint_err lint_out ls_remote pulsar_a pulsar_b pulsar_c run_out self_b sha_out soak_b wprobe wt_err wt_out"
_CHK_CLI_SCRATCH_N="check_ cov_ cpp_ distchk_ dlverifyerr dlverifyout"
_chk_cli_scratch() {  # $1 = an entry's name: 0 when it is the CLI's compile scratch
    _cs=${1%.tmp.*}
    if [ "$_cs" != "$1" ]; then
        case ${1#"$_cs".tmp.} in ''|*[!0-9]*) return 1 ;; esac
    fi
    for _cw in $_CHK_CLI_SCRATCH; do [ "$_cs" = "$_cw" ] && return 0; done
    for _cw in $_CHK_CLI_SCRATCH_N; do
        case $_cs in
            "$_cw"*) case ${_cs#"$_cw"} in ''|*[!0-9]*) ;; *) return 0 ;; esac ;;
        esac
    done
    return 1
}
# 0 (and every entry removed) when dir $1 holds only scratch files; 1, untouched, otherwise.
_chk_reap_scratch_dir() {
    for _cf in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        [ -e "$_cf" ] || [ -L "$_cf" ] || continue
        [ -f "$_cf" ] && [ ! -L "$_cf" ] && _chk_cli_scratch "${_cf##*/}" || return 1
    done
    for _cf in "$1"/* "$1"/.[!.]* "$1"/..?*; do
        [ -f "$_cf" ] && rm -f "$_cf"
    done
    rmdir "$1" 2>/dev/null
}
_chk_pid_alive() {
    kill -0 "$1" 2>/dev/null && return 0
    ps -p "$1" > /dev/null 2>&1
}
_chk_reap_dead_cli_tmpdirs() {
    _rtmp="${TMPDIR:-/tmp}"
    [ -d "$_rtmp" ] || return 0
    _reaped=0
    _reaped_s=0
    for _d in "$_rtmp"/cyrius-[0-9]*; do
        [ -d "$_d" ] && [ ! -L "$_d" ] && [ -O "$_d" ] || continue
        _r=${_d##*/}
        _r=${_r#cyrius-}
        case "$_r" in *[!0-9t-]*) continue ;; esac
        _pid=${_r%%-*}
        case "$_pid" in ''|*[!0-9]*) continue ;; esac
        case "${_r#"$_pid"}" in ''|-t[0-9]*|-[0-9]*) ;; *) continue ;; esac
        if [ "$_CHK_REAP_MINS" -gt 0 ]; then
            [ -n "$(find "$_d" -maxdepth 0 -type d -mmin +"$_CHK_REAP_MINS" 2>/dev/null)" ] || continue
        fi
        _chk_pid_alive "$_pid" && continue
        if rmdir "$_d" 2>/dev/null; then _reaped=$((_reaped + 1)); continue; fi
        _chk_reap_scratch_dir "$_d" && _reaped_s=$((_reaped_s + 1))
    done
    if [ "$_reaped" -gt 0 ]; then
        printf "check: reaped %s empty cyrius-<pid> temp dir(s) in %s (their process is gone, older than %s min)\n" \
            "$_reaped" "$_rtmp" "$_CHK_REAP_MINS"
    fi
    if [ "$_reaped_s" -gt 0 ]; then
        printf "check: reaped %s cyrius-<pid> temp dir(s) holding only compile scratch in %s (their process is gone, older than %s min)\n" \
            "$_reaped_s" "$_rtmp" "$_CHK_REAP_MINS"
    fi
    return 0
}
_chk_reap_dead_cli_tmpdirs

# ── 6.7.16: a capture verb's file, left by a process killed mid-capture ──
# lib/regression.cyr's capture verbs create `<base>/audit_xc_<pid>` / `audit_xa_<pid>` (then
# `.1` … `.63` past a taken name) and, since 6.7.16, unlink it right after the create. Until then
# the name was unlinked only after the read-back, so a process SIGKILLed mid-capture (the check
# driver at a deadline, check_driver_bounded.sh's runner, the user) left it for ever — since
# CYRIUS-2026-0036's O_EXCL a later process with that pid skips the name instead of reusing it.
# The same rule as the CLI dirs above: by AGE and by the pid in the NAME being dead, only names of
# exactly `audit_x[ca]_<digits>[.<digits>]`, only REGULAR files THIS user owns — never a symlink
# (rm takes the link, never its target, and a planted one is not ours) or another user's name.
# The base is the verb's own: $TMPDIR when absolute, else /tmp. Gate:
# tests/gates/toolchain/check_stale_home_reaper.sh axes 17-22. CHANGELOG [6.7.16]
_chk_reap_dead_capture_files() {
    case "${TMPDIR:-}" in /*) _rtmp=$TMPDIR ;; *) _rtmp=/tmp ;; esac
    [ -d "$_rtmp" ] || return 0
    _reaped=0
    for _f in "$_rtmp"/audit_x[ca]_[0-9]*; do
        [ -f "$_f" ] && [ ! -L "$_f" ] && [ -O "$_f" ] || continue
        _r=${_f##*/}
        _r=${_r#audit_x?_}
        case "$_r" in ''|*[!0-9.]*|.*|*.|*.*.*) continue ;; esac   # <digits>[.<digits>] only
        _pid=${_r%%.*}
        if [ "$_CHK_REAP_MINS" -gt 0 ]; then
            [ -n "$(find "$_f" -maxdepth 0 -type f -mmin +"$_CHK_REAP_MINS" 2>/dev/null)" ] || continue
        fi
        _chk_pid_alive "$_pid" && continue
        rm -f "$_f" 2>/dev/null || true
        [ -e "$_f" ] || [ -L "$_f" ] || _reaped=$((_reaped + 1))
    done
    if [ "$_reaped" -gt 0 ]; then
        printf "check: reaped %s capture file(s) audit_x[ca]_<pid> in %s (their process is gone, older than %s min)\n" \
            "$_reaped" "$_rtmp" "$_CHK_REAP_MINS"
    fi
    return 0
}
_chk_reap_dead_capture_files

# ── v6.6.4: the suite runs against a THROWAWAY CYRIUS_HOME staged from the working tree ──
#
# Gates that stage a consumer pinned at `cyrius = "$(cat VERSION)"` resolve their stdlib
# and wrapper from `$CYRIUS_HOME/versions/<VERSION>/`. Between a tag and the next bump
# that slot is the RELEASED snapshot, so a mid-slot lib/ or cbt/ change was invisible to
# them — and the documented workaround (copy lib/ into the released slot, or run the
# same-version `version-bump.sh`) was the exact write that corrupted the installed 6.6.1
# and 6.6.2 stdlibs (issues/archived/2026-09-13-hisab-refresh-only-overwrites-released-snapshot.md).
# install.sh now REFUSES that write. So the suite stages its own home: `versions/<VERSION>`
# is populated from the tree by `install.sh --refresh-only` (a fresh mktemp home never held
# a release, so no override is needed), every OTHER slot of the live store and the dep cache
# are aliased in read-only-by-convention (older pins and sibling checkouts keep resolving),
# and the live store is never written. Set CYRIUS_HOME yourself to bypass the staging.
# ⚠ Side effects of the staging run, inherited from --refresh-only: stale gitignored build/*
# bins are rebuilt from the tree (cycc_win unconditionally) and .git/hooks/pre-commit is
# (re)installed — the same things every version-bump does. PATH is prefixed with the staged
# bin/ so `command -v cyrius` is the TREE-BUILT wrapper: the live one returns early from
# `_try_redirect_to_pinned` when a consumer's pin equals its own version, so a consumer
# pinned at VERSION would otherwise be served by the RELEASED cbt, and a cbt regression in
# the tree would pass twelve wrapper-driven gates (found by the bite-4 review).
# v6.6.6 (bite 27a): a FUNCTION, called after the selector is resolved. `check.sh --list`
# and `check.sh <typo>` used to stage 19 MB and a full toolchain refresh before printing
# their one line of output. Nothing about resolving a selector needs a home.
_chk_stage_home() {
  _CHK_LIVE_HOME="${CYRIUS_HOME:-$HOME/.cyrius}"
  if [ -z "${CYRIUS_HOME:-}" ]; then
    _CHK_HOME=$(mktemp -d "${TMPDIR:-/tmp}/cyrius-check-home.XXXXXX") && [ -d "$_CHK_HOME" ] || { printf "error: mktemp -d failed for the throwaway CYRIUS_HOME (TMPDIR=%s)\n" "${TMPDIR:-/tmp}" >&2; exit 1; }
    # v6.6.6 (bite 27b): stamp the owner FIRST, before anything slow, so a concurrent run's
    # reaper can never mistake this home for abandoned. See _chk_reap_stale_homes above.
    printf '%s\n' "$$" > "$_CHK_HOME/.owner"
    _CHK_VER="$(tr -d '[:space:]' < VERSION)"
    mkdir -p "$_CHK_HOME/versions"
    if [ -d "$_CHK_LIVE_HOME/versions" ]; then
        for _slot in "$_CHK_LIVE_HOME"/versions/*; do
            [ -d "$_slot" ] || continue
            [ "$(basename "$_slot")" = "$_CHK_VER" ] && continue
            ln -s "$_slot" "$_CHK_HOME/versions/$(basename "$_slot")"
        done
    fi
    [ -d "$_CHK_LIVE_HOME/deps" ] && ln -s "$_CHK_LIVE_HOME/deps" "$_CHK_HOME/deps"
    [ -f "$_CHK_LIVE_HOME/signed-since" ] && cp "$_CHK_LIVE_HOME/signed-since" "$_CHK_HOME/signed-since"
    if ! _chk_selfbuild env CYRIUS_HOME="$_CHK_HOME" sh "$ROOT/scripts/install.sh" --refresh-only > "$_CHK_HOME/.stage.log" 2>&1; then
        printf "error: could not stage a throwaway CYRIUS_HOME from the tree:\n" >&2
        cat "$_CHK_HOME/.stage.log" >&2
        rm -rf "$_CHK_HOME"
        exit 1
    fi
    export CYRIUS_HOME="$_CHK_HOME"
    export CYRIUS_CHECK_STAGED_HOME=1
    export PATH="$_CHK_HOME/bin:$PATH"
    _CHK_STAGED_DIR="$_CHK_HOME"   # removed by the single _chk_finish EXIT trap
    printf "check: staged CYRIUS_HOME=%s (versions/%s from the tree; other slots + deps aliased from %s; PATH prefixed with its bin/)\n" "$_CHK_HOME" "$_CHK_VER" "$_CHK_LIVE_HOME"
  fi
}

CHECK_BIN="$ROOT/build/cyrius_check"
# v6.0.90: programs/check.cyr split into programs/checks/ (slim dispatcher
# main.cyr + per-suite files). CHECK_SRC is the dispatcher; the rebuild
# trigger watches EVERY suite file (a single-file -nt test would miss a
# stale binary after a suite edit — masking a regression).
CHECK_SRC="$ROOT/programs/checks/main.cyr"
CC="$ROOT/build/cycc"

# ⛔ v6.5.42: watch the INCLUDED lib files too, not just programs/checks/*.cyr. The suite
# includes lib/audit_walk.cyr (and others), so a change there produced NO rebuild and the run
# silently exercised a stale binary — measured: a fix to the audit walkers appeared to have no
# effect at all, and the wrong conclusion was nearly drawn from it. Same failure family as the
# swallowed compile error below: the suite must not be able to run against source it was not
# built from.
# ⛔ v6.6.6: watch ALL of lib/, not a hand-listed subset. The line above named exactly one
# included lib module (audit_walk.cyr) while the suite includes thirteen, so the same
# stale-binary failure the note describes was still live for the other twelve — bite 8c
# made lib/regression.cyr the substrate for every child the driver spawns and a change
# there produced NO rebuild. A hand-maintained list of a derivable set is the shape this
# release keeps finding wrong; `lib/*.cyr` is a superset that costs one extra ~1 s rebuild
# and cannot rot. CHANGELOG [6.6.6]
NEWEST_SRC="$(ls -t "$ROOT"/programs/checks/*.cyr "$ROOT"/lib/*.cyr 2>/dev/null | head -1)"
# Rebuild if: no binary, the glob matched nothing (force a rebuild so the
# build fails loudly rather than running a stale binary), or any suite file
# is newer than the binary.
if [ ! -x "$CHECK_BIN" ] || [ -z "$NEWEST_SRC" ] || [ "$NEWEST_SRC" -nt "$CHECK_BIN" ]; then
    if [ ! -x "$CC" ]; then
        printf "error: build/cycc missing — run 'sh bootstrap/bootstrap.sh' first.\n" >&2
        exit 1
    fi
    # ⛔ v6.5.40: FAIL LOUDLY. This was `> "$CHECK_BIN" 2>/dev/null` with no status check, so a
    # compile error in the suite was invisible AND left a truncated $CHECK_BIN that was then
    # chmod +x'd and run — producing either no output at all or a stale-looking result with no
    # hint that the suite never built. Cost real time during v6.5.40 (an undefined helper in a
    # debug edit produced a completely silent run). The compiler's own diagnostics are the
    # thing you need here, so they are shown.
    # ⛔ v6.6.6: build to a SIDE FILE and rename into place. Writing the redirect straight
    # at $CHECK_BIN fails ETXTBSY whenever a previous run's check binary is still alive —
    # which is exactly what an interrupted or killed run leaves behind, reparented to PID 1
    # — and that aborted the whole suite before a single gate ran, for a reason that has
    # nothing to do with the tree. Measured while writing this bite: one orphaned
    # cyrius_check cost a full 13-minute run. rename(2) over a running binary is fine; the
    # running process keeps its own inode. Same shape as the `cp new && mv -f` recipe
    # CLAUDE.md prescribes for build/cycc. CHANGELOG [6.6.6]
    # ⛔ 6.6.20: the side files are PER RUN (`.new.<pid>`). With one fixed `.new`, two selectors
    # started in ONE worktree both rebuilt into the same file: the second's `>` truncated the
    # first's half-written binary, the first renamed it away, and the second's `chmod` / `mv`
    # then failed under `set -e` — a red run for a reason that is not the tree. The final rename
    # stays shared and atomic: each run installs a complete binary built from the same sources.
    # Gate: tests/gates/toolchain/check_concurrent_selectors_one_tree.sh. CHANGELOG [6.6.20]
    _CHK_BIN_NEW="$CHECK_BIN.new.$$"
    _CHK_BIN_ERR="$CHECK_BIN.err.$$"
    if ! cat "$CHECK_SRC" | _chk_selfbuild "$CC" > "$_CHK_BIN_NEW" 2>"$_CHK_BIN_ERR"; then
        printf "error: the check suite failed to compile:\n" >&2
        cat "$_CHK_BIN_ERR" >&2
        rm -f "$_CHK_BIN_NEW" "$_CHK_BIN_ERR"
        exit 1
    fi
    rm -f "$_CHK_BIN_ERR"
    chmod +x "$_CHK_BIN_NEW"
    mv -f "$_CHK_BIN_NEW" "$CHECK_BIN"
    _CHK_BIN_NEW=""
    _CHK_BIN_ERR=""
fi

# ── ⛔ v6.6.6 (bite 27a): A TARGETED RUN RUNS THAT SUITE — AND A TYPO IS AN ERROR ─────
#
# THE DEFECT. `sh scripts/check.sh <anything>` ran the WHOLE suite. The argument was
# forwarded to the check binary (bite 25b even gated that it was forwarded) and the binary
# threw it away: programs/checks/main.cyr includes lib/args.cyr, never called args_init(),
# and no line of it read argv(n). So `check.sh nosuchsuitename` ran all 130 registered rows
# for thirteen minutes and reported on all of them — an unrecognised name was not an error,
# it was a full run. The comment that stood here ("On a targeted run … run only the
# driver") described the intended behaviour, not the behaviour.
#
# THE TWO HALVES. A run is the cyrius driver AND the shell gates below, so selection has to
# cover both or a "targeted run" silently means "the driver half, all of it". Hence three
# kinds of selector, and EVERY one of them is DERIVED, never listed here:
#   * a driver suite — asked of the binary (`--list-suites`), which answers out of its own
#     suite table, the same table its run loop walks;
#   * a shell-gate BUCKET (`codegen`, `frontend`, …, plus `scripts`) — derived from this
#     file's own `_chk_gate` lines, the same read `_chk_finish` uses for NOT RUN;
#   * a single shell gate, by basename.
# A hand-written list of any of the three is the shape this release keeps finding rotted.
#
# An unknown selector exits 2 and PRINTS the valid ones. Neither it nor `--list` stages a
# CYRIUS_HOME — _chk_stage_home is called only once a selector has resolved.
#
# ⛔ A NAME IN TWO VOCABULARIES RESOLVES; IT IS NOT REFUSED. This block's first cut called
# such a name "ambiguous" and exited 2, and that made `sh scripts/check.sh heapmap`
# — a driver suite `--list` itself advertises, and the one the CHANGELOG bullet quoted a
# timing for — UNREACHABLE, because tests/gates/memory/heapmap.sh has the same basename.
# (The 25 ms that bullet reported WAS the refusal; a real `check.sh heapmap` is ~1.2 s.) Derived over all three vocabularies it was the only collision, so the whole
# "ambiguous" branch existed to reject exactly one advertised selector. A refusal that
# hides a name the tool itself prints is not caution; it is the same shape as the rest of
# this release's finds — the checker disagreeing with the thing it checks. So:
#   * PRECEDENCE, stated once: suite > bucket > gate. An unqualified name always resolves.
#   * QUALIFIED FORMS `suite:x` / `bucket:x` / `gate:x` reach the shadowed one, so nothing
#     registered anywhere is unreachable by any spelling. A qualifier that names nothing in
#     THAT vocabulary is an error — it is an explicit request, not a guess.
#   * A shadowed name says so on stderr when it resolves, and `--list` marks it.
# `check.sh --resolve <sel>…` answers what each selector resolves to and runs NOTHING, which
# is what lets a gate assert that every name `--list` prints resolves. CHANGELOG [6.6.6]
#
# ⛔ The driver-suite path keeps bite 25b's property: the driver's exit status IS the
# verdict and no summary is printed, because the shell-gate manifest is not part of that
# run. It goes through `exit`, never `exec`, so the EXIT trap still removes the staged home
# (that was 25b's bug: `exec` replaces the process and runs no trap).
# CHANGELOG [6.6.6]
# ⚠ A full run drives its shell gates from TWO registries and a selector has to see both.
# The other one is `_gate(<name>, "<path>")` inside programs/checks/*.cyr — the rows the check
# binary runs as part of its `regression` phase. Both are read back out of the CALLS, so
# neither can drift from what actually runs.
# ⛔ 6.6.8: the claim that stood here — "the union is exactly the files under tests/gates/,
# nothing registered twice, nothing orphaned" — was FALSE the day it was next true: ten gates
# added at 6.6.6 were called as bare `sh "$ROOT/…"` lines, which this reader does not see, so
# they aborted the run on failure and no selector could reach them (`check.sh frontend` ran 33
# of the 39 frontend gates and could report ALL GREEN). And the driver reader took only
# `"tests/gates/…"` literals, so the driver's `scripts/differential-smoke.sh` row was
# unreachable too. The union is now a CHECKED property, not a sentence:
# tests/gates/toolchain/check_gate_census.sh reads `--registry` (this reader, duplicates kept)
# and fails on an unregistered gate, a gate registered twice, a registration with no file, a
# driver `_gate(` call whose path is not a literal, and any line here that runs a gate outside
# `_chk_gate`. CHANGELOG [6.6.8]
_chk_driver_gate_manifest() {
    # Only the PATH literal that ends a `_gate(` call — a script named anywhere else in the
    # driver (e.g. `scripts/install.sh`) is not a registration, and neither is a commented-out
    # call.
    grep -hE '(^|[^A-Za-z0-9_])_gate\(' "$ROOT"/programs/checks/*.cyr | grep -vE '^[[:space:]]*#' \
        | grep -oE '"(tests/gates|scripts)/[A-Za-z0-9_./-]+\.sh"\);' | sed 's/");$//; s/^"//'
}
# Every registration, ONE LINE PER CALL — duplicates kept, so a gate registered twice is
# visible (`--registry` prints this; the census gate counts it). Everything else reads the
# de-duplicated set.
_chk_gate_registry_raw() { _chk_shell_manifest; _chk_driver_gate_manifest; }
_chk_gate_registry() { _chk_gate_registry_raw | sort -u; }
_chk_shell_buckets() { _chk_gate_registry | sed 's|/[^/]*$||; s|^tests/gates/||' | sort -u; }
_chk_shell_names()   { _chk_gate_registry | sed 's|.*/||; s|\.sh$||' | sort -u; }
_chk_driver_suites() { "$CHECK_BIN" --list-suites 2>/dev/null; }
# The three vocabularies, read once per process. Cached because the annotated `--list` and
# `--resolve` ask about them a few hundred times and _chk_driver_suites is a process spawn.
_chk_vocab() {
    [ -n "${_CHK_V_READ:-}" ] && return 0
    _CHK_V_SUITE=$(_chk_driver_suites)
    _CHK_V_BUCKET=$(_chk_shell_buckets)
    _CHK_V_GATE=$(_chk_shell_names)
    # A name more than one vocabulary claims. Derived by counting duplicates across all
    # three, so it cannot be a hand-kept list of known collisions (today: `heapmap`).
    _CHK_V_SHADOWED=$(printf '%s\n%s\n%s\n' "$_CHK_V_SUITE" "$_CHK_V_BUCKET" "$_CHK_V_GATE" \
        | grep -v '^$' | sort | uniq -d)
    _CHK_V_READ=1
}
# Every kind a bare name belongs to, in PRECEDENCE order, one per line. The three readers
# above are the only source; this function adds no vocabulary of its own.
_chk_kinds_of() {
    _chk_vocab
    printf '%s\n' "$_CHK_V_SUITE"  | grep -qx -- "$1" && echo suite
    printf '%s\n' "$_CHK_V_BUCKET" | grep -qx -- "$1" && echo bucket
    printf '%s\n' "$_CHK_V_GATE"   | grep -qx -- "$1" && echo gate
    return 0
}
# Mark a name that more than one vocabulary claims, so `--list` never advertises a selector
# without saying which spelling reaches it.
_chk_annotate() {
    _chk_vocab
    while read -r _n; do
        [ -n "$_n" ] || continue
        if printf '%s\n' "$_CHK_V_SHADOWED" | grep -qx -- "$_n"; then
            _ak=$(_chk_kinds_of "$_n" | tr '\n' ' ' | sed 's/ *$//')
            _aw=${_ak%% *}
            printf '  %s   [claimed by %s — bare "%s" runs the %s; qualify (%s) for the rest]\n' \
                "$_n" "$_ak" "$_n" "$_aw" \
                "$(printf '%s\n' "$_ak" | tr ' ' '\n' | grep -v "^$_aw$" | grep -v '^$' | sed "s|\$|:$_n|" | tr '\n' ' ' | sed 's/ *$//')"
        else
            printf '  %s\n' "$_n"
        fi
    done
    return 0
}
_chk_list_selectors() {
    echo "usage: sh scripts/check.sh [<selector>]   (no selector = the full run)"
    echo "       a selector may be qualified: suite:<name>, bucket:<name>, gate:<name>"
    echo "       sh scripts/check.sh --resolve <selector>...   says what each resolves to, runs nothing"
    echo "       sh scripts/check.sh --registry   prints every gate registration (one per call), runs nothing"
    echo ""
    echo "driver suites (programs/checks/main.cyr — runs that phase of the check binary):"
    _chk_driver_suites | _chk_annotate
    echo "gate buckets (runs every registered gate in that bucket, from both registries):"
    _chk_shell_buckets | _chk_annotate
    echo "gates (runs that one gate script):"
    _chk_shell_names | _chk_annotate
}

# Resolve ONE selector. Sets _CHK_KIND (suite|bucket|gate) and _CHK_SEL (the bare name).
# $2 = "quiet" to skip the shadow note (used by --resolve, which prints its own line).
# Returns 2 and explains on stderr when nothing is registered by that name.
_chk_resolve() {
    _r_in=$1
    _r_want=""
    case "$_r_in" in
        suite:*)  _r_want=suite;  _CHK_SEL=${_r_in#suite:}  ;;
        bucket:*) _r_want=bucket; _CHK_SEL=${_r_in#bucket:} ;;
        gate:*)   _r_want=gate;   _CHK_SEL=${_r_in#gate:}   ;;
        *)        _CHK_SEL=$_r_in ;;
    esac
    _r_kinds=$(_chk_kinds_of "$_CHK_SEL")
    if [ -n "$_r_want" ]; then
        if ! printf '%s\n' "$_r_kinds" | grep -qx -- "$_r_want"; then
            printf "error: no %s is registered under the name '%s'\n" "$_r_want" "$_CHK_SEL" >&2
            _chk_list_selectors >&2
            return 2
        fi
        _CHK_KIND=$_r_want
        return 0
    fi
    if [ -z "$_r_kinds" ]; then
        printf "error: unknown check selector '%s' — nothing registered by that name\n" "$_CHK_SEL" >&2
        _chk_list_selectors >&2
        return 2
    fi
    # First line = highest precedence (suite > bucket > gate), as _chk_kinds_of emits them.
    _CHK_KIND=$(printf '%s\n' "$_r_kinds" | head -1)
    _r_rest=$(printf '%s\n' "$_r_kinds" | tail -n +2 | tr '\n' ' ' | sed 's/ *$//')
    if [ -n "$_r_rest" ] && [ "${2:-}" != "quiet" ]; then
        printf "check: '%s' is registered as a %s and as a %s — running the %s; use %s to reach the rest\n" \
            "$_CHK_SEL" "$_CHK_KIND" "$_r_rest" "$_CHK_KIND" \
            "$(printf '%s\n' "$_r_rest" | tr ' ' '\n' | grep -v '^$' | sed "s|\$|:$_CHK_SEL|" | tr '\n' ' ' | sed 's/ *$//')" >&2
    fi
    return 0
}

if [ $# -gt 0 ]; then
    case "$1" in
        --list|-l|--list-suites|--help|-h)
            _chk_list_selectors
            exit 0
            ;;
        --registry)
            # Every gate registration, one line per CALL (duplicates kept), from the SAME
            # readers the selectors and NOT RUN use. Runs nothing, stages nothing. The census
            # gate reads this, so it can never check a different set than the one that runs.
            # CHANGELOG [6.6.8]
            _chk_gate_registry_raw
            exit 0
            ;;
        --resolve)
            shift
            [ $# -gt 0 ] || { printf "error: --resolve needs at least one selector\n" >&2; exit 2; }
            # Read the vocabularies HERE: _chk_kinds_of runs inside $( ), which inherits the
            # cache but cannot fill it, so without this every selector re-spawns the driver.
            _chk_vocab
            _CHK_RES_RC=0
            for _s in "$@"; do
                if _chk_resolve "$_s" quiet; then
                    printf '%s %s\n' "$_CHK_KIND" "$_CHK_SEL"
                else
                    printf 'UNRESOLVED %s\n' "$_s"
                    _CHK_RES_RC=2
                fi
            done
            exit "$_CHK_RES_RC"
            ;;
    esac
    if [ $# -gt 1 ]; then
        printf "error: check.sh takes at most ONE selector (got %s: %s)\n" "$#" "$*" >&2
        _chk_list_selectors >&2
        exit 2
    fi
    _chk_resolve "$1" || exit 2
    _chk_read_no_skip

    _chk_stage_home
    if [ "$_CHK_KIND" = "suite" ]; then
        _chk_run_bg "$CHECK_BIN" "$_CHK_SEL"
        exit "$_CHK_RC"
    fi
    # A bucket or a single gate. Narrow the manifest FIRST so the end-of-run summary
    # reports on exactly what was selected instead of calling the other ~128 NOT RUN.
    if [ "$_CHK_KIND" = "bucket" ]; then
        _CHK_MANIFEST=$(_chk_gate_registry | grep -E "^(tests/gates/)?$_CHK_SEL/")
    else
        _CHK_MANIFEST=$(_chk_gate_registry | grep -E "(^|/)$_CHK_SEL\.sh\$")
    fi
    _CHK_SEL_N=$(printf '%s\n' "$_CHK_MANIFEST" | grep -c . || true)
    [ "$_CHK_SEL_N" -gt 0 ] || { printf "error: selector '%s' resolved to 0 gates — the registry reader and the selector disagree\n" "$_CHK_SEL" >&2; exit 2; }
    printf "check: selector '%s' -> %s of %s registered gate(s)\n" \
        "$_CHK_SEL" "$_CHK_SEL_N" "$(_chk_gate_registry | grep -c . || true)"
    _CHK_STARTED=1
    for _m in $_CHK_MANIFEST; do
        _chk_gate "$ROOT/$_m"
    done
    exit 0    # _chk_finish turns the tally into the verdict
fi

_chk_read_no_skip
_chk_stage_home
_CHK_JOBS=$(_chk_jobs) || exit 2
if [ "$_CHK_JOBS" -gt 1 ]; then
    _CHK_PAR=1
    _CHK_PDIR=$(mktemp -d "${TMPDIR:-/tmp}/cyrius-check-par.XXXXXX") && [ -d "$_CHK_PDIR" ] || { printf "error: mktemp -d failed for the parallel run (TMPDIR=%s)\n" "${TMPDIR:-/tmp}" >&2; exit 1; }
    : > "$_CHK_PDIR/queue"
    : > "$_CHK_PDIR/serial"
    : > "$_CHK_PDIR/pids"
    # every registered gate produces a result here — the driver's own included
    _CHK_MANIFEST=$(_chk_gate_registry)
fi

# ⛔ v6.6.6: RECORD the driver's verdict, do NOT abort on it. `"$CHECK_BIN"` used to be a
# bare command under `set -e`, so any red row in it skipped every shell gate below — see the
# header. The shell gates cover things the binary cannot, and a red doc stamp is no reason to
# stop looking at them.
_CHK_STARTED=1
# ⛔ 6.6.11: the driver's own SKIP rows reach THIS verdict. The driver exits 0 over a SKIP (it
# is not a failure), so its rc alone recorded `PASS` for a run in which ~30 driver-registered
# gates could not run, and the summary said ALL GREEN. `--skip-report` has it append each
# SKIP row to a file; every line is a result here and a SKIP in the count. CHANGELOG [6.6.11]
if [ -n "$_CHK_STAGED_DIR" ]; then
    _CHK_DRV_SKIPS_D="$_CHK_STAGED_DIR"
else
    _CHK_DRV_SKIPS_D=$(mktemp -d "${TMPDIR:-/tmp}/cyrius-check-skips.XXXXXX") && [ -d "$_CHK_DRV_SKIPS_D" ] || { printf "error: mktemp -d failed for the driver's skip report (TMPDIR=%s)\n" "${TMPDIR:-/tmp}" >&2; exit 1; }
    _CHK_DRV_SKIPS_RM="$_CHK_DRV_SKIPS_D"
fi
_CHK_DRV_SKIPS_F="$_CHK_DRV_SKIPS_D/.driver-skips"
: > "$_CHK_DRV_SKIPS_F"
# 6.7.0 — THE PARALLEL FULL RUN (the default; CYRIUS_CHECK_JOBS=1 is the serial one). The serial
# run took ~45 minutes on a 16-core box because it ran the driver's phases, then its ~195
# `_gate` rows, then the ~226 shell gates below, ONE AT A TIME — CI looks fast only because it
# splits a subset across ~20 runners. Here the driver starts in the background with
# CYRIUS_CHECK_GATES_ELSEWHERE=1 (it skips its `_gate` rows), every registered gate script — the
# driver's and the shell ones — goes into ONE pool of $_CHK_JOBS `--run-gate` workers (deadline,
# PDEATHSIG and tree-kill unchanged), and a gate marked `# check: serial` (a timing tripwire or a
# scaling ratio, which load would falsify) runs alone after the pool. Logs print in registry
# order and score exactly as the serial run scores them. CHANGELOG [6.7.0]
if [ "$_CHK_PAR" = 1 ]; then
    _chk_par_start
else
_chk_run_bg "$CHECK_BIN" --skip-report "$_CHK_DRV_SKIPS_F"
_chk_driver_result "$_CHK_RC"
fi

# v6.2.28 D7: the bare-metal kernel BOOT gate — a real QEMU execution of the
# kernel built via the formalized triple. This anti-rots the v6.2.27 kernel
# codegen the way the macho port never was (a green checkmark is not
# verification; the kernel actually running IS). Visibly skips when qemu is
# absent rather than masquerading as green.
_chk_gate "$ROOT/scripts/qemu-boot-gate.sh"

# v6.4.47 (arc #3): UEFI Authenticode signing end-to-end gate — `cyrius sign-efi`
# signs a synthetic PE and an independent oracle (openssl + from-scratch PE-hash)
# confirms the signature is one a real UEFI firmware would accept. Skips if openssl
# is absent. The sign path is lib/CLI-only (cycc byte-identical), so this is the
# behavioral gate for the signer.
_chk_gate "$ROOT/scripts/sign-efi-gate.sh"

# v6.4.81: value-form SIMD must exist on every EMIT path, not just the native
# forks. main.cyr's PE/Mach-O CROSS arms were missing CYRIUS_HAS_VAL_SIMD_PARAMS
# since v6.4.31, so the same source built differently depending on WHERE it was
# built. Host-side by necessity: a tcyr runs natively on each host and therefore
# exercises main_win.cyr (always correct), never the cross path.
_chk_gate "$ROOT/tests/gates/platform/valform_simd_crosstarget.sh"
# 6.7.20: the target predefines read each env knob where they test it — `_read_env` shares one
# scratch buffer, and `CYRIUS_MACHO=1 CYRIUS_MACHO_ARM=0` predefined CYRIUS_TARGET_LINUX into a Mach-O.
_chk_gate "$ROOT/tests/gates/platform/target_predefine_env_reads.sh"

# v6.5.0 Phase 1 (public/private visibility): every fn must be attributed to the
# source file its `fn` keyword is in. Phase 2 turns that partition into a visibility
# boundary, so a wrong stamp means `private` silently mis-scopes. Gated here at
# Phase 1 — while the table is still recorded-not-enforced — so the substrate is
# never write-only and never unverified.
_chk_gate "$ROOT/tests/gates/frontend/fileid_substrate.sh"

# v6.5.0 Phase 2: file-scoped `private` / per-item `public`, WARN mode. Asserts
# per-RESOLUTION-PATH (ordinary / tail / operator), because enforcement that covers
# only the obvious path is the v6.4.81 `_cfo` shape repeating — that class was
# declared fixed three times before the fourth occurrence turned up in a path nobody
# had enumerated.
_chk_gate "$ROOT/tests/gates/frontend/visibility_private.sh"
_chk_gate "$ROOT/tests/gates/frontend/string_token_decoders.sh"
_chk_gate "$ROOT/tests/gates/frontend/public_marker_scoped_to_its_item.sh"
_chk_gate "$ROOT/tests/gates/frontend/derive_with_public.sh"
# 6.7.19 — the `#derive` registration tables grow: 513 registrations build (512 was a per-compile-unit
# cap, refused as "in one file"), 900 across two files answer, a registration made before a growth
# reads back after it, 1,600 cross two doublings. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_cap_compile_unit.sh"
# 6.7.19 — a `#derive(Serialize)` struct of 256 fields (the derive's cap) of any one field kind, and of 6.7.18's largest
# count of that kind, builds on every x86 target: each codec is one function under the 1023 jump-target (LASE) cap,
# and a field's arm is a call to a shared helper (thirteen kinds, decoded both ways from `{}` and a full document,
# written back). Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_fields_jump_cap.sh"

# v6.5.1: overload-suffix dispatch must be ARITY-AWARE and POSITION-CONSISTENT.
# Asserts across assign / return-tail / nested-arg because the two defects it covers
# were *position-specific* — the redirect ignored the target's arity on the assign and
# nested paths, and PARSE_RETURN's tail path skipped the dispatch entirely, so the same
# call spelled two ways ran two different functions. The 253-file corpus changes 0 bytes
# under the arity fix, i.e. it had ZERO coverage of the shape, which is why this must be
# a gate and not a .tcyr.
_chk_gate "$ROOT/tests/gates/frontend/overload_arity_dispatch.sh"

# v6.5.1: the agnos O_RDWR flag-map gate (v6.4.27) was CI-ONLY — `ci.yml` ran it and
# nothing local did, so `release-gate.sh` could report GREEN while CI went RED. It did
# exactly that this release: the arity escalation above turned the gate's `sys_unlink(path)`
# into a hard error (agnos's wrapper is length-carrying and takes 2 args), and the local
# gate never noticed. A gate CI runs but the release gate does not is the same blind spot
# as grading check.sh by its stdout instead of its exit status — fixed the same way, by
# making the local gate actually run it. `tests/gates/memory/heapmap.sh` is the only other CI-only
# script and it is genuinely redundant: `_heapmap_gate()` in the check binary covers it.
_chk_gate "$ROOT/tests/gates/platform/io_rdwr_agnos.sh"
# v6.5.54: the NOP-harvest compactor must run under IR mode, and the resulting compiler
# must WORK. It was gated off for every IR mode, so CYRIUS_IR=3 shipped 19,067 NOP
# instructions against the default path's 44 (+65,320 B of .text). The gate could not
# simply be lifted: the compactor moves code and the IR records a code position per node,
# so without the stage-3c CP repair the IR-built cycc dies at startup with
# `alloc_init: mmap failed` — mutation-proven, and that reproduction check, not the NOP
# count, is what this gate is really asserting.
_chk_gate "$ROOT/tests/gates/codegen/ir_nop_harvest.sh"
# 6.7.20: the in-place NOP fills of DSE, both LASE arms and the inline-param harvest are deleted by the
# per-fn compactor, not executed — none of them wrote its run table, so every fill stayed in the program.
_chk_gate "$ROOT/tests/gates/codegen/nop_fills_compacted.sh"
# 6.7.20: no `jmp` to the next byte at a fn's entry (the defer-init jmp, emitted only for a body that can
# register a defer) or after its last `return` (taken back unless a branch already lands past it).
_chk_gate "$ROOT/tests/gates/codegen/jmp_to_next.sh"
# 6.7.20: a condition that ends in a comparison branches on the compare's flags (no setCC / movzx / test), `&&` /
# `||` in a condition are jumps (no 0 / 1 built and tested), and an `&&` / `||` value link tests its left operand
# once (not a push / xor / mov / pop / cmp shuttle) and compares its right one once (ESETCC compares itself).
_chk_gate "$ROOT/tests/gates/codegen/cond_branch_shapes.sh"
# 6.7.20: a constant right operand reaches rcx without a trip round the stack (`push; mov eax, K; mov rcx, rax;
# pop rax` is `mov ecx, K`), CYRIUS_IR=1 still emits the default bytes, and CYRIUS_IR=3 still folds over it.
_chk_gate "$ROOT/tests/gates/codegen/const_rhs_fold.sh"
# 6.7.23: an f64 / f32 expression's temporaries stay in xmm registers (`a * b + c` on locals was 24 instructions), no
# float operand is pushed when the other one's code leaves the registers alone, and CYRIUS_IR=1 builds the same bytes
# on float programs.
_chk_gate "$ROOT/tests/gates/codegen/float_temporaries_in_xmm.sh"
# 6.8.0 (B9): aarch64 keeps float locals in v16-v31 (no `ldur d` / `stur` of one in the pair loops' inner loops), drops
# the move where a store takes a d register's value, a load fills the register itself or an operation reads it, and
# refuses a local across a call, an address taken, inline asm and a store a branch lands on.
_chk_gate "$ROOT/tests/gates/codegen/float_locals_in_v_registers.sh"
# 6.8.0: an 8-byte field of a frame struct is read and written at its slot (`a.x += h` emits no lea), the pair loop on
# struct values against its f64-locals form, on x86 / aarch64 / cx / PE and under the modes that rewrite code; and a
# struct-valued `#inline` fn, operator and method replayed (in a coroutine body too), its struct parameters read in
# place where no one can tell (B2-B4).
_chk_gate "$ROOT/tests/gates/codegen/struct_value_loop_cost.sh"

# v6.5.54: ir_build_edges must resolve jump targets within a function. Both BB finders
# scanned the whole program per jump (one of them nesting a node scan inside that), which
# put CYRIUS_IR=3 at 13,967 ms against 672 ms — 21x, and ALL of it here: with FOLD, LASE,
# DCE and DSE all disabled it was still 13,910 ms. Pins the COST, not the mechanism, so any
# sub-quadratic scheme passes.
_chk_gate "$ROOT/tests/gates/codegen/ir_edges_scaling.sh"

# v6.5.55: `enum N: stack` must construct payload variants with NO allocation, the plain boxed
# form must be untouched, and a variant too wide for the (tag, payload) pair must be REJECTED
# rather than silently truncated. Axis 3 is the point: v6.5.15 already tried to stop boxing, by
# relocating the box to a per-call-site global, and shipped a compiler that reported a failed
# file open as SUCCESS in a retaining loop while passing every gate of its day. This gate builds
# N values at ONE call site, keeps them all live, and checks each — and pairs every zero-growth
# assertion with a non-zero control so it cannot go vacuous.
_chk_gate "$ROOT/tests/gates/codegen/stack_enum_no_alloc.sh"

# 6.6.17 — a string only a diagnostic reads (a `#deprecated` / `#assert` message, #derive's
# generated ones too) leaves no bytes in the binary: the lexer moves it to a side table. Binaries
# that differ only in such messages are byte-identical; the messages still print.
_chk_gate "$ROOT/tests/gates/codegen/compile_time_strings_not_emitted.sh"

# v6.5.56 P0: identifier dedup must be an EXACT compare. It was a PREFIX compare that happened to
# be exact only while `bucket = klen` put one length per chain; v6.5.50's content hash removed
# that invariant without adding the terminator check it had been standing in for, so a shorter
# identifier took a longer one's pool offset and the two became ONE symbol
# (`var ah = 7; var ahxaa = 99;` read `ah` as 99, exit 0). 127 repos carry a colliding pair.
# ⛔ The self-host fixpoint CANNOT see this — cycc's own source has 0 colliding pairs of 54,089,
# and the mutation proof confirms a deliberately-broken compiler still reproduces itself
# byte-identically. This gate pins the PROPERTY on known-colliding pairs instead.
_chk_gate "$ROOT/tests/gates/frontend/lexid_prefix_exact.sh"

# 6.6.11 (B05, L8 + the mulh64x premise find): `sizeof(T)` and `mulh64` match WHOLE names.
# Both sizeof sites (expression + #assert) sized a scalar by a byte PREFIX, so sizeof(i16v8)
# was 2, sizeof(i8zz) 1, and `#assert sizeof(i16v8) == 2` passed; PARSE_FACTOR matched
# `mulh64` by a 6-byte prefix, so a user fn `mulh64x(a, b)` compiled as the intrinsic (0 for
# small args). 7 refusal rows, 3 anti-vacuous sizing rows, 3 mulh64x/intrinsic rows.
_chk_gate "$ROOT/tests/gates/frontend/sizeof_whole_name.sh"

# 6.6.20 (BACKLOG-03): the identifier-spelled intrinsics sizeof / mulh64 / fncall0..8 are
# RESERVED as declared names. They sit in neither util.cyr reserved table, so `fn mulh64`
# compiled and every call got the intrinsic, `fn fncall1(a, b)` compiled and its call jumped
# through `a` (SIGSEGV), and `var sizeof` declared with every read a parse error. Every
# declaration form is refused by name; only a file named fnptr.cyr may declare fncall0..8.
# 6.7.17 (D32): axis 5 also refuses a value builtin as a whole statement (`load8(p);`, `f64_sqrt(x);`) in D11's words.
_chk_gate "$ROOT/tests/gates/frontend/intrinsic_names_reserved.sh"

# v6.5.56: `private fn h()` must be rejected rather than silently privatising the whole file
# (twelve releases live, no diagnostic). Axes 2-3 keep the fix honest: the own-line and
# `private;` forms are the legitimate spellings and must keep working. 6.7.17 (the user's D31): the file-level line
# after the first top-level statement compiles (the PL rows; "unexpected private" before, its latch swallowing the
# next statement's error), and in a body it is "unexpected private" in sync.
_chk_gate "$ROOT/tests/gates/frontend/private_per_item_rejected.sh"

# 6.6.5: `private` was enforced only against definitions PASS 1 REGISTERED, and pass 1 skipped
# impl bodies, `mod` fns and everything after the first top-level statement — so a call that
# merely came EARLIER in the stream reached a private method from any file. The same root
# produced FALSE refusals (the guide's own two-file example, refused on include order alone),
# false arity errors, and silent SIGSEGVs (a forward call's >8 B struct param took the mask-0
# ABI). Axis 1 is static 7-fork parity — miss one fork and the hole comes back on that target
# only; axis 2 compares the FORWARD refusal set against the BACKWARD one, so the expectation
# is produced by a different compiler path, not a list in the gate.
_chk_gate "$ROOT/tests/gates/frontend/private_forward_reference.sh"

# 6.6.5: `s.m(x)` and `M_m(&s, x)` are one call syntax with TWO marshalling paths, and the
# method one ran NONE of PARSE_FNCALL's callee gates — four silent failures in one argument
# loop (struct-by-value SIGSEGV, an unwrapped `: Str` literal, a vector pushed as an int arg,
# an integer literal into `: cstring`), plus no arity check at all. Every row is a
# DIFFERENTIAL against the identical free fn, so the expected value comes from PARSE_FNCALL
# rather than from a list in the gate: a fifth gate added there and forgotten here fails.
_chk_gate "$ROOT/tests/gates/frontend/method_call_runs_every_callee_gate.sh"

# 6.6.6: a top-level name declared twice is ONE global and the last definition wins. The
# redeclaration used to get a second slot, so `var a = 5; var b = a; var a = 5;` read b as 0
# and the "(last definition wins)" collision warning described a semantics the compiler did not
# implement. Rows are checked against no-redeclaration CONTROL programs, with a cx leg (the one
# target that stores the value rather than baking it) and an aarch64 leg under qemu.
# 6.7.12 (D30): + rows W / XF — a conflicting value warns over an earlier constant zero (`var a = 0;`
# then `var a = 5;`, and the two-file pair), as over any other constant; a same value stays silent.
_chk_gate "$ROOT/tests/gates/frontend/global_redeclaration_one_definition.sh"

# 6.6.20 (BACKLOG-01): a redefined FN binds every call to its last definition, as its warning
# says. A call to an already-defined fn baked the entry it saw (ECALLTO), so `var x = g();`
# between two `fn g` bound the FIRST while tail calls and forward calls bound the last (212 for
# the three shapes on x86, aarch64 and cx). The earlier entry now jumps to the winner; #inline
# replay and generic instances read pass 1's redefinition flag; a redefinition CALLED differently
# (return type, parameter masks, variadic) is refused like the 6.5.37 arity mismatch. x86, qemu,
# cxvm and wine, plus a CYRIUS_DCE=1 row where elimination moves the winner under the redirect.
_chk_gate "$ROOT/tests/gates/frontend/fn_redefinition_binds_last.sh"

# 6.6.6: a block-bodied closure in a declaration-zone `var` used to end the program. Pass 1 and
# pass 2 both found the end of the declaration by scanning to the first `;`, and the closure body
# carries one — so both stopped at its `}` and every statement below was dropped, silently. Rows
# are checked against CONTROL programs whose declarations take the (always-correct) PARSE_PROG
# path instead, with cx / aarch64-qemu / PE-wine legs and a static 7-fork parity axis, because
# the pass-2 skip is copied into every `src/main*.cyr`.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_decl_block_closure.sh"

# 6.7.9: a closure at top level captured a global from the last fn's dead locals when the names
# matched — the local table is not cleared at a fn's end, and the closure's capture lookup read
# it. SIGSEGV on x86_64 / aarch64, a wrong value on cx; host, cx and aarch64-qemu legs.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_closure_stale_locals.sh"

# 6.7.9: a field name in a closure body (`p.y`, a struct literal's `y:` label) was taken as a
# capture of the enclosing local `y` — refused without lib/alloc.cyr, or a needless heap env.
# A range's `0..y` and a value after a label stay captures; host, cx and aarch64-qemu legs.
_chk_gate "$ROOT/tests/gates/frontend/closure_field_names_not_captured.sh"

# 6.7.11: a name a closure body declares — a `for … in` variable, a local `const`, a destructure's
# second / third name — was taken as a capture of the enclosing local of that name. Each is now
# shadowed from where the parser binds it; a range's start bound, a collection and a destructure's
# right-hand side stay reads (controls with a same-named global); host, cx and aarch64-qemu legs.
_chk_gate "$ROOT/tests/gates/frontend/closure_declared_names_not_captured.sh"

# 6.8.1: `var l: P3 = mk2(l);` read the new, unwritten l. A use of the declared name inside its own initialiser reads
# the outer binding, undefined with none (the user's decision D3); x86_64, aarch64-qemu, cx and PE legs.
# Also: a name that is nothing, where a vector or a dyn is taken, is that one error; and a generic's scans read a name
# declared again as the parser does.
_chk_gate "$ROOT/tests/gates/frontend/own_initialiser_reads_outer.sh"

# 6.8.1 (the user's D4): a generic nothing instantiates reports every error its body has whatever T is, as a plain fn
# does; x86_64, PE, Mach-O, aarch64 and cx legs.
_chk_gate "$ROOT/tests/gates/frontend/stub_body_type_checked.sh"

# 6.7.11: inside a closure, `s.len` / `s.ptr` of a captured slice was "undefined variable 's'"
# while `slice_len(&s)` read the copy. The fields read the captured copy (the user's decision (a),
# 2026-10-13); a store into it is refused by name; host, cx and aarch64-qemu legs, and an async
# coroutine row on every leg but cx. 6.7.12 (D29): an untyped `var q = p;` of a struct value is a typed copy
# (`q.y` in a fn and in a closure; a `*T`, an untyped impl self and an untyped global stay words);
# + a PE (wine) leg and crossos/untyped_struct_name_copy.tcyr on every leg.
_chk_gate "$ROOT/tests/gates/frontend/closure_captured_slice_fields.sh"

# 6.8.5 (D4): in a closure the bare name of a captured struct over 8 bytes, an inline Str or a slice was the address of the
# closure's copy where a word is wanted (`100 - s`: 100 minus an address), with no message, on every target. It is refused:
# every such place, `&s` and `s.x` beside it, what still wants the struct, generics, coroutines; every target, and
# crossos/closure_captured_struct_word.tcyr whole.
_chk_gate "$ROOT/tests/gates/frontend/closure_captured_struct_word.sh"

# 6.8.5: a name a closure captured was looked up among the globals where an argument is taken or judged: `|x| v3(s)` with a
# captured address `s` and a global struct `s` passed the global, with no message. 23 shapes beside seven globals of the name,
# T of a captured generic struct, and crossos/closure_capture_hides_global.tcyr on every target.
_chk_gate "$ROOT/tests/gates/frontend/closure_capture_hides_global.sh"

# 6.8.5 (D5): calling an `async fn` and making a closure that captures stored through `alloc`'s answer when it was 0: a crash
# with nothing said, on every target. The program stops with a line that names what was being made and exit 70 (a kernel
# image halts): every place a Future or a closure is made, on every target, an `alloc` of the program's own, agnos under a
# tracer, two kernels under qemu-system (exit 77 without it), and not a byte of it in a program that makes neither.
_chk_gate "$ROOT/tests/gates/frontend/future_closure_no_memory_stops.sh"

# 6.7.13: a closure's capture of a narrow scalar local (i8 .. i32, u8 .. u32) copied the slot's whole raw word: a
# captured `i8` holding -3 read 253 on every target, a positive one the slot's stale upper bytes on aarch64 / cx. The
# env copy loads it at its width, sign-extended for a signed one; the filed repro and crossos/closure_capture_narrow_
# scalar.tcyr on x86_64 / IR=3 / aarch64-qemu / cx / PE (wine); async rows (a non-suspending async fn's capture, the
# suspending async fn's refusal by name).
_chk_gate "$ROOT/tests/gates/frontend/closure_capture_narrow_scalar.sh"

# 6.6.6 bite 19a: a `var` declared inside a TOP-LEVEL block is scoped to that block, like one
# in a fn body. It used to register a GLOBAL — and the global var table had no scope mechanism
# at all — so `if (c == 1) { var t = 5; } syscall(60, t);` compiled and exited 5 while the same
# shape inside a fn is `undefined variable 't'`. One spelling, two scoping rules. Rows are
# checked against no-block CONTROL programs; the refusal rows assert the error names the
# variable, the note says where to declare it, and no binary is emitted.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_block_var_scope.sh"

# 6.8.2 (the user's D2): a scope declares a name once - a destructure's names, twice in one list included, and a `stack var`
# over a const, which compiled - and a name is its innermost declaration's: a closure's own names and a top-level block's
# against the consts around them. One top-level name is a const or a global after the first statement too (6.8.2's a4).
# Host, PE (wine), aarch64, riscv64 (qemu) and cx legs run; both Macs compile.
_chk_gate "$ROOT/tests/gates/frontend/one_declaration_per_scope.sh"

# 6.8.6 (the user's D2): what a `switch`'s labels say. `case 6: case 7: return 1;` did nothing for a 6, with no message: a
# warning at the first of the labels that stand together, an error under --strict. `case 6, 7: return 1;` gives both
# values one body: what a list does (crossos/switch_value_list.tcyr on every target), what is refused in one. A value
# written twice ran its last body from the jump table (x86_64 and PE) and its first everywhere else: the first.
_chk_gate "$ROOT/tests/gates/frontend/switch_labels.sh"

# 6.8.4 (the user's D6): a parameter list names each parameter once - a fn's, a method's, a closure's, a trait member's.
# `fn f(y, y)` compiled and the last one was read. Said once per name, for a generic's instances and an inherited
# default too. Host, PE (wine), aarch64, riscv64 (qemu) and cx legs run; both Macs compile.
_chk_gate "$ROOT/tests/gates/frontend/parameter_named_once.sh"

# 6.6.6 bite 19f: a function-like `#define` must not change the source every other pass
# produced. PP_IFDEF_PASS does not copy its filtered output back to input_buf, and
# PP_MACRO_PASS reads input_buf and writes preprocess_out — so merely HAVING one function-like
# macro in scope put stripped `#ifdef` arms back into the build (an aarch64 `x0` in an x86
# compile) and truncated the source at the 1 MB helper window. An object-like `#define` never
# ran the pass, which is why it stood. Row C is a byte-for-byte binary differential.
_chk_gate "$ROOT/tests/gates/frontend/macro_pass_preserves_ifdef_filtering.sh"

# 6.6.6 bite 19b: a file may DECLARE a global whose name another file has made `private`.
# v6.5.0 put the cross-file check inside FINDVAR so every REFERENCE is covered by one check,
# but PARSE_GVAR_REG's sit_shadow probe and CHKDUPVAL are not references — they ask "does this
# name exist?" while REGISTERING one — and the check turned that answer into an accusation
# against a file's own declaration. The enforcement rows D-G are the point: deleting the check
# would pass every accepting row.
_chk_gate "$ROOT/tests/gates/frontend/private_does_not_block_own_declaration.sh"

# 6.6.6 bite 19c: the duplicate-symbol warning went SILENT once a program had registered 1024
# vars — CHKDUPVAL opened with a blanket `pi >= 1024` return, which is the ENUM fold table's
# bound applied to both halves of the probe; gvar_initval is a grown table with no such cap.
# The programs that collide are exactly the large ones. The SYS_* note went with it, so row D
# asserts the note's lines too: a fix that restored only the warning would pass otherwise.
_chk_gate "$ROOT/tests/gates/frontend/duplicate_symbol_warning_at_scale.sh"

# 6.6.9 bite 1: gvar_toks (the deferred-initializer table) GROWS past its 4096-entry region
# instead of refusing "too many initialized globals" — the 6.6.6 bite-19e cap gate became this
# acceptance gate: every registration shape past 4096 compiles and runs, a constant
# redeclaration past 4096 still supersedes, a kernel replay past 4096 stores into the
# declaration-zone slot, and (statically) every store goes through the one growing path.
_chk_gate "$ROOT/tests/gates/memory/gvar_toks_grows_past_4096.sh"

# 6.6.6 bite 19d: a global initializer that READS a constant declared below it got 0 on cx and
# the right value on every other target. cx opts out of the static-init path (its globals live
# in cxvm memory zeroed at startup), which left the deferred replay — in declaration order —
# as the only thing that gives a global its value. Rows are checked against controls declared
# in dependency order AND run on the host, so cx is compared with a second implementation.
_chk_gate "$ROOT/tests/gates/codegen/cx_forward_read_constant_global.sh"

# 6.6.6 (review fix to bite 19f's .tcyr): the cross-OS lib-test runner graded tests/tcyr/crossos/
# by EXIT CODE alone, and a process that runs no user code exits 0 — so "the compiler emitted a
# binary that does nothing" and "every assertion passed" were one verdict. Measured on the 6.6.5
# compiler, crossos/macro_expansion_with_include.tcyr compiled to a 43,512-byte binary that
# printed nothing and exited 0: a PASS over the preprocessor defect it is named for. The runner
# now requires the binary's own "N passed" line for any test whose source calls assert_summary.
# 6.8.2: and it fails a file that does not compile, by name, on every POSIX host (row J); cass has a loop of its own.
_chk_gate "$ROOT/tests/gates/toolchain/crossos_runner_rejects_a_silent_binary.sh"
# 6.8.2: scripts/qemu-corpus.sh runs the riscv64 and aarch64 .tcyr on this box, a test's own children included (a private
# binfmt_misc entry, no root). A real failure is red, and so is a name on its list of what qemu cannot do that no longer
# fails: a list that only hides would make the quick loop before the board say nothing.
_chk_gate "$ROOT/tests/gates/toolchain/qemu_corpus_runs.sh"
# 6.6.11 B01: no .tcyr may end in a shape that exits 0 after an assertion failed. A file that
# defines `fn main` AND calls `main();` at top level without exiting runs the body twice (the
# epilogue auto-calls a defined main) and exits with the second run's `return 0` —
# crossos/derive_accessor_widths.tcyr printed `1 failed` and exited 0 on x86, aarch64 and PE.
# The other shape is `assert_summary();` then a literal `syscall(60, 0)` (platform/pwd_grp).
_chk_gate "$ROOT/tests/gates/toolchain/tcyr_epilogue_shape.sh"

# 6.7.23: a test that signals a pid it never checked can send kill(-1, SIGKILL): every process of the user.
_chk_gate "$ROOT/tests/gates/toolchain/kill_pid_guarded.sh"
# 6.7.14: five ws tests kept the sandhi_server_find_header / base64_encode stand-ins they wrote
# before lib/ws_server.cyr included sandhi and bayan itself (6.6.19 R2): every compile warned
# `duplicate fn`, and in sock_send_all_short_write the stub bound last. Gone; each compiles clean.
_chk_gate "$ROOT/tests/gates/toolchain/ws_tests_no_duplicate_fn.sh"
# 6.6.11 B01: the check driver's .tcyr reader requires the assert summary. It scored
# `failed == 0 && ec == 0` off the FIRST " failed" substring of stdout, so a test that died
# before assert_summary (its FAIL rows go to stderr, never captured) and exited 0, or printed
# `0 passed, 0 failed`, read PASS. Now: the LAST `N passed, M failed` line, N >= 1, M == 0, ec 0.
_chk_gate "$ROOT/tests/gates/toolchain/check_driver_requires_summary.sh"
# 6.6.17 (g2): the .tcyr phase hands each test a throwaway HOME holding a copy of the fdlopen
# helper. With no HOME at all the libssl groups of tls_libssl_read_errors / _session_cache /
# _worker_thread SKIPped on every check.sh run; the invoking HOME is still never reached.
_chk_gate "$ROOT/tests/gates/toolchain/check_tcyr_home_has_helper.sh"
# 6.7.20 — lib/fdlopen.cyr finds its helper wherever HOME sits in the environment: it read ONE 8 KiB
# window of /proc/self/environ, so a HOME past it read as "no helper" (getenv's 6.5.36 window). It reads
# lib/io.cyr's env_block now. Mutation in the header.
_chk_gate "$ROOT/tests/gates/platform/fdlopen_helper_home_whole_environment.sh"
# 6.6.17 (g4): the path-A drift row reads each src/frontend/parse/ file WHOLE, sized by fstat,
# through its last fn. It read a fixed 256 KB, and parse_decl / parse_expr / parse_fn had
# outgrown that, so a direct emit in their tails was never scanned.
_chk_gate "$ROOT/tests/gates/toolchain/check_parse_drift_reads_whole.sh"
# 6.7.18: the CVE-05 NPOS_GUARD scan fails BY NAME on a file it names and cannot find — it skipped one in
# silence, so a split or a rename under its list scanned nothing and read PASS.
_chk_gate "$ROOT/tests/gates/toolchain/check_cve05_scan_names_missing.sh"
# 6.7.20: the cap-drift row names the file a lost inline cap was read from (it said lex.cyr for main.cyr's
# read bound), and its PASS line the caps' sizes (it said 1MB / 512KB for 24 MB / 8 MB).
_chk_gate "$ROOT/tests/gates/toolchain/check_cap_drift_names_its_file.sh"
# 6.6.12 B12 (T4): a .tcyr whose data file is missing fails WITH A COUNT, never a signal.
# text/unicode_normconf.tcyr run outside the repo root printed its FAIL, then stored its
# terminator at corpus + (-ENOENT) — 2 bytes before a fresh mapping — and died of SIGSEGV
# (139), so the tally never printed. The negative length is now clamped: rc 2, `1 passed, 2 failed`.
_chk_gate "$ROOT/tests/gates/toolchain/tcyr_missing_corpus_is_a_count.sh"
# 6.7.21 (stdlib pass P0): every benches/**/*.bcyr compiles standalone, RUNS to exit 0, prints its rows and
# leaves its TMPDIR empty; bench_include_cost.sh measures every module it names; and bench_hashmap with
# its keys in one borrowed buffer (the filed shape: its lookup rows timed a miss and exited 0) exits 1.
_chk_gate "$ROOT/tests/gates/toolchain/bench_rows_pass_and_check.sh"
# 6.7.21 (strcore review): bench-history.sh names a bench that is missing, does not compile, prints no row
# or exits non-zero, records none of its rows and ends 1 at every tier — "SKIP: <name> (compile failed)"
# ended 0, so CI's --tier2 job stayed green with a tier bench's rows gone. Under sh and bash -eo pipefail.
_chk_gate "$ROOT/tests/gates/toolchain/bench_history_fails_named.sh"
# 6.8.2: CYRIUS_PROF=1's phase names are the work they time. The parse was printed as `gvar=` (and `parse=0`), kernel
# mode exchanged the two, and a phase under 1 ms read 0. Ratios inside one compile, so it runs alone (`# check: serial`).
_chk_gate "$ROOT/tests/gates/toolchain/prof_phases_name_their_work.sh"
# 6.6.11 B01: ci.yml's three full-corpus .tcyr loops (ubuntu, AGNOS container, native arm64)
# grade by the same rule. They passed `ec == 0` plus an optional `N failed` count, so a test
# that died before its summary and exited 0 had no count to read and scored PASS. Each step's
# own `tcyr_verdict` is extracted and run under bash -eo pipefail over 9 cases, plus a mutant.
_chk_gate "$ROOT/tests/gates/toolchain/ci_tcyr_loops_require_summary.sh"
# 6.6.6: copying between two DIFFERENT struct (or vector) types is an error, not an 8-byte
# store. Both copy paths answered a type mismatch with `return 0`, which falls through to the
# generic scalar store: `p = q` between a P3 and a Q3 copied ONE word of three and left the
# rest of `p` stale, and `var p: P3 = q;` stored q's ADDRESS into a struct-typed slot (p.x read
# a stack address) — both silent, exit 0. The LITERAL form has been a hard error since 6.6.5.
# Acceptance rows are checked against field-by-field CONTROL programs, and the pointer-bind and
# scalar-source paths are pinned so a future tightening cannot quietly take them out.
_chk_gate "$ROOT/tests/gates/frontend/struct_copy_type_checked.sh"

# 6.6.11 (B02, L4+L5+L1): a struct RESULT is type-checked against its struct destination. A <= 8 B
# struct result from a method or overloaded operator was never recorded (`_sc_post` returned early
# for class 0), so `h.o = y.same()`, `z = y.same()`, `var z: Odd = y + y` stored an Od2 into an Odd
# silently; `p = mkq()` / `p = mkr()` / `z = mkod2()` / generic `s = mk(r.v)` stored one word of a
# DIFFERENT struct (the sid test sat after `_try_struct_call_assign`'s early exits); an 8 B struct
# FIELD skipped every check; `var p: Pt = h.q` from a field of another type SIGSEGV'd; a top-level /
# leading-block global took a mismatched struct result silently (16 B: SIGSEGV). 30 refusal rows
# (3/8/16/24 B, generic, field/assign/declaration, fn / top level / leading block) checked on the
# MESSAGE, 11 same-type acceptances each checked against a field-by-field control. Mutation-proven
# (ledger in header).
_chk_gate "$ROOT/tests/gates/frontend/struct_result_type_refused.sh"

# 6.6.12 (B02, R1): a struct LITERAL is type-checked at its head and at each nested struct field.
# A generic literal `Box<Pt> { p, 5 }` failed at all three heads (PARSE_VAR, PARSE_GVAR_REG's
# lookahead, the EMIT_GVAR_INITS replay) with "undefined variable 'Box'"; `_lit_head` now resolves
# the instance with the annotation's own resolver, so a mismatched annotation is refused by name —
# in a fn, in the leading declaration block (which never compared a literal with its annotation:
# `var G: Pt = Q { .. }` compiled) and after a statement. A nested struct field now takes a whole
# struct value, and a value of another struct type is refused by name (local, global, field, call,
# method); a struct call with no frame at top level is refused, as the ONLY error. 16 refusal rows on
# the MESSAGE, 4 acceptances each against a field-by-field control. Mutation-proven (ledger in header).
_chk_gate "$ROOT/tests/gates/frontend/struct_literal_type_refused.sh"

# 6.6.12 (B03, V3 + V4): a struct copy whose SOURCE is a field or a global is type-checked. A
# struct-typed field passed as a by-value struct argument (`take(r.v)`) is checked against the
# parameter's struct (recorded per fn, SFPSID — the instance's for a generic) and refused by name
# when it differs: in a fn, a callee defined after the call, top level, a generic instance, a
# method. A top-level copy-init (`var G: Pt = A;` / `= X.f;`) from a source of another struct type
# is refused by name in the leading declaration block and after a statement, at every width, and a
# leading-block source declared BELOW the destination is refused by name (pass 1 cannot see it). 12
# refusal rows on the MESSAGE (each the only error), 2 acceptances against field-by-field controls.
# Mutation-proven (ledger in header). The copy/layout half is struct_field_value_copy.tcyr (crossos).
_chk_gate "$ROOT/tests/gates/frontend/struct_copy_source_type_refused.sh"

# 6.7.3 (repair lane): a struct ARGUMENT is type-checked against its parameter. Only a struct-typed
# field into an address-passed parameter was (6.6.12, above); every other argument was pushed as it
# came and read with the callee's layout (`bq(p)`, a Pt into `b: Q`: 0; `bs(mk1(p))`, a Box<Pt> into
# `b: Box`: 4 where 8 is right; `q + mkp()`: SIGSEGV). Refused by name in the field arm's words:
# locals (inline, pointer-mode, `*T`), globals, captures, free calls, method / operator results,
# fields, the three argument loops, generic instance vs base both ways, a by-value struct of 8 B or
# less and a `Str` handle parameter, an operator's two operands and a method's `self`. `&p`, an
# untyped value and a fn pointer stay accepted. 44 refusal rows on the MESSAGE (each the only
# error), 9 acceptances against field-by-field controls. Mutation-proven (ledger in header). The
# runtime half is tests/tcyr/crossos/struct_arg_type_accepted.tcyr (crossos).
_chk_gate "$ROOT/tests/gates/frontend/struct_arg_type_refused.sh"

# 6.8.6 (the user's D1): a pointer to one struct is not stored in a pointer to another. `var s: *Size = &at;` with `at` a
# `Pos` compiled with no message and read at.y as a width, and storing it first was a way past the argument's rule above.
# Refused at the value, once, in a declaration, an assignment, a field, a literal's element, `*pp = q`, a return and one
# value of several; a handle and a branch of an `if` value too; a generic is judged at the types it is used at. Every
# target compiles the rows and runs the right ones; crossos/struct_pointer_stores.tcyr has the values.
_chk_gate "$ROOT/tests/gates/frontend/struct_pointer_store_refused.sh"

# 6.8.7: a value is typed the same however it is written. The readers that type a receiver, a list of type arguments or a
# right-hand side before it is parsed each knew some spellings; `(*gpf()).rg(3)` in a forwarder below its caller was a
# SIGSEGV, `(l).f(5)` of a `: f64` method an integer. The filed programs, on every target; crossos/spelling_twins.tcyr has
# each spelling beside its plain one.
_chk_gate "$ROOT/tests/gates/frontend/spelling_twins.sh"

# 6.8.7 (the user's D3): what one spelling refuses, every spelling refuses. A value that is no word went into a place that takes a
# word when it was written in a way the refusal did not read: a call through `fncallN(&f, ..)` as a branch of an `if` value was a
# SIGSEGV, a vector's lane or a struct's first word went on as an integer. Each filed program and its twins, by the exact lines, on
# every target.
_chk_gate "$ROOT/tests/gates/frontend/refused_in_every_spelling.sh"

# 6.8.8 (the user's E8): `expr?` asks which enum the called fn gives. On an `Option` it returns the `None` and goes on with the
# value of a `Some`; it compared the tag with 0 and did the opposite. An `Either`, and what cannot be known, are refused by name.
# `none()?`, the enum below its use and the eighth forwarder of a chain read through the tag (SIGSEGV). Every target;
# crossos/option_propagation.tcyr on real machines.
_chk_gate "$ROOT/tests/gates/frontend/propagation_by_enum.sh"

# 6.8.6: the first store behind a `case` or a `default` is judged as any other. Right behind the label a vector's first
# lane and a struct's first word were stored or added with no message, where the line below it is refused.
_chk_gate "$ROOT/tests/gates/frontend/store_after_switch_label.sh"

# 6.7.23 — the right operand of an operator on a struct: after `*` / `/` it is one factor (`a / b / c` was `a / (b / c)`),
# parentheses count as its own only when they wrap the whole of it, another struct is refused inside any of them, and a
# float or a constant given for a struct passed by value over 8 bytes is refused in any call.
_chk_gate "$ROOT/tests/gates/frontend/struct_operand_refused.sh"
# 6.8.0 (a17, agent default) — `+% -% *%` on a struct over 8 bytes call its operator fn, as `+ - *` do: D111's word-slot
# judge took them for integer operators (`var r: H = h +% h;` refused); its result in a word slot is refused naming the
# fn. (a18, agent default) a struct operand after an integer one, or under a unary `-` / `~` / `!`, is word arithmetic
# whatever operator follows (`if (1 + q == 22)`, `x * q % 4`, `-q == 1`, `x + h * h == 43` were refused as the next
# operator's left operand); `q == 1`, `x + q % 2` stay refused. Each row on x86_64 / aarch64 / cx / PE, the crossos
# values files on every leg, mutation-proven (header).
_chk_gate "$ROOT/tests/gates/frontend/struct_operand_binding.sh"

# 6.7.11 (the struct lane, the user's decision 2026-10-13): the value a fn returning a struct of 8 B
# or less returns is checked by its struct, as the 9-16 B and > 16 B classes check theirs: another
# struct's local, by-value parameter, global, `(u)`, call (a tail-call shape too), field, method,
# `*pu`, a `*U` local or parameter and a handle of another struct (local, global) are refused by
# name; a `*S` LOCAL of the fn's own struct is the struct it points at (it returned the address).
# Refusals on the MESSAGE (each the only error), acceptances against field-by-field controls,
# mutation-proven (ledger in header). The runtime half: struct_ptrmode_return_copy.tcyr (crossos).
_chk_gate "$ROOT/tests/gates/frontend/small_struct_return_type_refused.sh"

# 6.7.13 (the struct lane, the user's decision D7 (1), 2026-10-15): an INLINE `Str` (`Str { .. }`) is its
# header's address wherever a `Str` value is taken — a `Str` parameter, `var h: Str = t;` /
# `var h = t;` (a handle bound to t's header) and `h = t` into a handle; through 6.7.12 each took the
# `data` word as the header (the filed `f(t)` exited 0 where 7 is right, on every target). `return t;`
# from a fn returning `Str` and a store into a `Str` global, field or through a `*Str` are refused by
# name (the header would dangle); a global's or a capture's is not. The filed repro and the crossos
# values file on every leg, the refusals on four compilers, mutation-proven (ledger in header).
# 6.7.14 (D20 (a), 2026-10-16): `t = a` into an inline `Str` from a `Str` handle (a name, a `: Str` call or
# method, a `Str` field) copies the header (it stored the handle into t.data), and a bare `var t: Str;` is D7 (1)'s.
_chk_gate "$ROOT/tests/gates/frontend/inline_str_value.sh"
# 6.8.0 (a20, agent default) — `*q` of a struct HANDLE (`var q: P3 = alloc(24);`, a pointer-mode global, a capture of
# one) is the struct q points at, as `*p` of a `*P3` is: `var l: P3 = *q;` SIGSEGV'd, `l = *q` stored the first word.
# (a21) a store through a handle is the store through a `*S` / `*Str` (`*u = t` refused as would-dangle); (a22) `*t` of
# an inline struct value is refused by name at its `*`; `**(&q)` is `*q` and `**(&t)` is `*t` (`*(&n)` is n).
# (a24) `*p` of a `*S` into a `*S` slot — a declaration, a literal's element, a `: *S` return — is p, as D73 has it for
# `*Str` (it took the record's first word). Each row on x86_64 / aarch64 / cx / PE, the crossos values file on every
# leg, mutation-proven (header).
_chk_gate "$ROOT/tests/gates/frontend/struct_handle_deref.sh"
# 6.8.0 (a34, agent default) — a struct-typed FIELD value (`GO.s`, `o.s` through a `*O`, `w.o.s`, `(GO).s`) into a `*S`
# slot of its own S — a declaration, a literal's element, a `: *S` return — is the field's address, as an `s: *S`
# argument takes it (they took its first word; the declaration warned). A frame's field returned and a temporary's
# (`mk().s`) are refused. Each row on x86_64 / aarch64 / cx / PE, the crossos values file on every leg, mutation-proven
# (header).
_chk_gate "$ROOT/tests/gates/frontend/struct_field_ptr_slot.sh"
# 6.8.0 (a35, agent default) — a fn returning a struct BY VALUE takes a global's value and a struct-typed field's value
# in its `return` (`return GL;`, `return (GL);`, `return GO.s;`, `return p.s;`, `return b.v;`) and returns a copy, as
# `return &GL;` does — at every size, in an `#inline` fn, a generic's instance and a method (over 8 B they were
# refused). Another struct's value is refused by name. Each row on x86_64 / aarch64 / cx / PE, the crossos values file
# on every leg, mutation-proven (header).
_chk_gate "$ROOT/tests/gates/frontend/struct_return_global_field.sh"

# 6.7.13 (the struct lane, the user's decision D8 (a), 2026-10-15): a field of a `: *T` call's result is an
# lvalue — `gp().n = 5;`, `gp().m += 5;` (the address once), `gp().h.n = 5;`, `gpg<H>().n = 5;` and a
# method's `o.gp().n = 5;` store through the returned pointer; through 6.7.12 each was refused "the result
# is a temporary", which a struct returned by value keeps. The filed repro and the crossos values file on
# every leg, the by-value refusals on four compilers, mutation-proven (ledger in header).
_chk_gate "$ROOT/tests/gates/frontend/call_ptr_field_store.sh"

# 6.6.12 (B04, R3): a `.field` on a CALL RESULT is refused by name wherever it cannot compile — at
# top level for every return class (no frame to hold the result; each the only error, including
# the leading declaration block and a struct-typed initialiser), on a callee that returns no
# struct, and for a struct-typed field of the result into a destination of a different struct type
# (a `var` and a by-value argument). A `return f(..).x;` from a struct-returning fn gets the struct-
# return diagnostic (without the step-aside the pair form compiled SILENTLY). Under --syntax-only a
# field of an unresolved call is not a syntax error, and the call's arguments are still parsed.
# Mutation ledger in its header. The acceptance rows are the CF group of
# tests/tcyr/crossos/generic_struct_inference.tcyr. (6.6.12 B05, R2) G1-G2: an EXPLICIT generic
# call as a bare top-level statement, struct-returning (`mkg<i32>(1);`, with and without `.a`), is
# refused by name like `mk3(1);` (was `expected '=', got '<'`); G3: `mu<i32>(3);` on a #must_use
# generic warns. 18 rows.
_chk_gate "$ROOT/tests/gates/frontend/call_result_field.sh"

# 6.7.14 (the receives lane, the user's decision D24 (a), 2026-10-16): a `.field` / `.m(..)` after parentheses around
# a struct value reads it as unwrapped — `(s).a`, `((s)).a`, `(p).a`, `(*p).a`, `(s).m()`, `(mk1()).a`, `(mk3(5)).b`, a
# method / operator / known `&f` / `: *T` result, a struct-typed field, and the statement `(s).m();` (each was
# "expected ';', got '.'" or "unexpected '('"); a non-struct inside, a store `(s).a = v;` and a top-level struct
# result refused once by name. The filed repro and the crossos values file on every leg, mutation-proven (header).
_chk_gate "$ROOT/tests/gates/frontend/paren_field_access.sh"

# 6.6.12 (B20, R4): array subscripts `a[i]`, `a[i] = v`, `a[i] OP= v` on `var a: T[N]`. Before
# 6.6.12 the language had no subscript at all (`expected ';', got '['`). Axis 1: fifteen refusals by
# name (four bare `var a[N]` shapes, a scalar, a pointer, a `stack var`, a u128 element, an
# unknown name, six f64/f32/bool/struct element rows naming that shape - B20 review fix). Axis 2: four typed controls run. Axis 3: the crossos runtime file by default
# and under CYRIUS_IR=3. Axis 4: --syntax-only clean. Axis 5: a slice local's bounds-checked s[i]
# untouched. RED on 6.6.11 (22 failures); five mutations in its header, each RED.
_chk_gate "$ROOT/tests/gates/frontend/array_subscript_forms.sh"

# 6.6.6: a vector-returning fn `return`s only what the vector return ABI can carry. PARSE_RETURN
# handled exactly `return IDENT;` for a local of the matching class and fell through to the
# SCALAR path for everything else, so `fn bad(): f64v2 { return 5; }` compiled clean and handed
# back a half-written register pair — and so did a bare `return;`, `return x + y;` (which
# returned Y UNCHANGED), `return load64(&v);` and a call to a scalar or wrong-width fn. The
# same shape as bite 16c's 9-16 byte struct pair, one type class over. Two sites: the tail-call
# path takes `return f(..);` before the vector branch sees it. Legs: host, cx, qemu-aarch64,
# qemu-riscv64, wine-PE (emulation is NOT hardware — the cross-OS legs are).
_chk_gate "$ROOT/tests/gates/codegen/simd_return_shapes.sh"
# 6.7.11 — a pointer-to-vector parameter (`p: *f64v2`) is a pointer, not a value-form vector: `rd(&b)`
# compiles, `rd(b)` passes b's address (the user's decision, 2026-10-13: it faulted), a vector of
# another type is refused by name. The two filed repros, the decision row, 10 refusals and 27 rows,
# x86 / IR / DCE / aarch64 / riscv64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/simd_pointer_param.sh"
# 6.7.14 — a pointer-to-pointer pin holds 16383 pointees (bit 62 + a 14-bit pin in the step word; 6.7.13's
# per-struct pins hit "max 126" at 127 distinct `**S` structs): the filed generator at 127 and 1024 structs,
# 2048 pins, a pin past 1500 typing its dereferences and keeping its struct, the cap refused once; x86 / IR=3 /
# aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/double_pointer_pin_capacity.sh"

# 6.6.5: the `return f(args);` tail path must divert to PARSE_FNCALL for exactly the
# arguments PARSE_FNCALL treats specially — no more. The `: Str` literal divert added here
# was armed by a literal at ANY paren depth, so `return deep(n-1, str_from("x"))` lost its
# TAIL CALL and a correct bounded recursion started SIGSEGVing. Depth 1 is PARSE_FNCALL's
# own criterion. The gate pins its own stack limit so the verdict is not the box's.
_chk_gate "$ROOT/tests/gates/codegen/tail_call_literal_divert_depth.sh"

# v6.5.57: copying an aggregate must copy EVERY word. `dst = src;` used to copy only the first
# 8 bytes for structs AND vectors — reported as a SIMD bug, but a two-field struct truncated
# identically. Axis 7 keeps THREE aggregates live because the fix also had to close a latent
# register-allocator bug: an aggregate's fields are reached as `lea rcx,[rbp+base]`, so only its
# base slot ever appears as an rbp disp and the picker could promote a later word whose real
# writes go through rcx. With only two aggregates the picker never reaches its `count > 1`
# threshold and a build with that exclusion removed still passes.
_chk_gate "$ROOT/tests/gates/codegen/aggregate_copy_all_words.sh"

# v6.5.58: the SIMD-param inline predicate must SEE a wide parameter whatever its width.
# `_fn_has_simd_param` scanned slots [0, pc), but a wide param's SLTYPE lives on its NAMED slot,
# after (slots-1) anonymous fillers — so the window contained it only for TWO 128-bit params.
# Single-128-bit and ALL 256-bit params were invisible and never inlined. Axis 2 is the control:
# an i64-param fn must still be called, because general inlining is default-off for a measured
# reason and this predicate exists to admit the SIMD wrappers WITHOUT switching it on.
_chk_gate "$ROOT/tests/gates/codegen/simd_param_inline_reach.sh"

# v6.5.59: an INLINED 256-bit return must carry all four lanes. The replay re-parses the callee
# inside the CALLER's function context, so `return r;` emitted the caller's return convention —
# which moves ONE XMM. A 256-bit return is a PAIR, so lanes 2-3 were left stale, exit 0, no
# diagnostic. ⭐ Every lane is asserted: a lane-0 check passes while half the vector is wrong,
# which is why no existing SIMD test caught it.
_chk_gate "$ROOT/tests/gates/codegen/inline_simd256_return_lanes.sh"

# v6.5.60, REWRITTEN v6.5.62: the fixed-lane SIMD wrappers must not pay a per-call AVX2 dispatch,
# and the ymm kernel must keep its advantage where that advantage is real. ⛔ This gate's axis 2
# used to REQUIRE the per-call gate by grep, i.e. it asserted the opposite of the truth — it would
# have gone red on the correct change and stayed green through the wrong one, and never had a
# chance at the +59 % that shipped at v6.5.24. Measured one variable at a time: the dispatch CALL
# was the whole cost (~25 %); ymm at a fixed 4 lanes is free. Axes now measure behaviour.
_chk_gate "$ROOT/tests/gates/codegen/simd_valueform_no_avx_transition.sh"

# 6.7.19: simd_has_avx2() / simd_has_fma() answer 1 only where ymm code runs — the OS saves the ymm
# state (OSXSAVE, AVX, XCR0 bits 2:1) and leaf 7 exists — or the ymm kernel they gate dies with
# SIGILL (qemu-x86_64 -cpu max,-xsave / Haswell,level=4,-avx2 / max,level=0 rows).
_chk_gate "$ROOT/tests/gates/platform/simd_avx2_os_check.sh"
# 6.7.23: f64_fma (a·b + c rounded once) gives glibc's bits with FMA3 and without it, and never a SIGILL: the CPU
# test is the one above (lib/cpuid.cyr), the fallback integer code (qemu-x86_64 -cpu Nehalem / max,-xsave rows).
_chk_gate "$ROOT/tests/gates/platform/f64_fma_no_fma3.sh"
# 6.7.20: sakshi's invariant-TSC probe answers 0 where the CPU answers no leaf 0x80000007 (sakshi 2.7.1,
# refolded): under a capped `xlevel` EDX bit 8 was another leaf's (qemu-x86_64 level=1,xlevel=… rows).
_chk_gate "$ROOT/tests/gates/platform/sakshi_invariant_tsc_capped_leaf.sh"
# 6.7.20: patra's jsonl_read reads a file over 4 GiB whole on Windows (patra 1.17.2, refolded): the one
# ReadFile's DWORD count wrapped 2^32 + 16 to 16. fold_io_rw_over_int_max.tcyr's J2, too slow for cass's
# per-test budget, built with FOLD_IO_RUN_J2 and run under wine (named SKIP without wine).
_chk_gate "$ROOT/tests/gates/platform/pe_jsonl_read_over_4gib.sh"
# 6.8.3: mmap_file_ro / mmap_file_rw give the file's bytes on Windows (they gave zeros, for a bad fd too) and
# cyr_mmap refuses a file there: mmap_files.tcyr's PE build, run under wine (named SKIP without wine). So is
# slice_helpers_all.tcyr's and io_count_past_32_bits.tcyr's: a read of 4 GiB was one of 0 bytes there, the file's end.
_chk_gate "$ROOT/tests/gates/platform/pe_mmap_reads_file.sh"
# 6.8.3: Windows' async_with_timeout is -1, with nothing run, when its timer cannot be made, set or waited for (it had no
# deadline then): each call refused in a copy of lib/, the probe's PE build under wine (named SKIP without wine).
_chk_gate "$ROOT/tests/gates/platform/pe_async_deadline_not_armed.sh"

# v6.5.63: `#inline` must actually inline, must WARN when it cannot, and must not change results.
# The directive had NO handler anywhere in src/ until now — it lexed as a comment and did nothing,
# silently, while consumers wrote it (svara has four markers in src/formant.cyr, and its own
# src/lod.cyr records measuring one at "+0.7% -- noise": a measurement of an optimisation that was
# not there). ⭐ The failure mode is a quiet revert to doing nothing, which a results-only test
# cannot see, so axis 1 counts call sites and axis 2 pins the diagnostic. Mutation-proven: arming
# nothing gives "with=100 without=100" and axis 1 fires.
_chk_gate "$ROOT/tests/gates/codegen/inline_directive.sh"
# 6.7.13: an indirect call as an argument of an inline-replayed fn keeps its own arguments — its callee spill slots
# count in the frame's high-water (D30's `la(callptr(&mkv, 4, 2))` read 2 for 42 on x86_64).
_chk_gate "$ROOT/tests/gates/codegen/inline_replay_indirect_call_spill.sh"
_chk_gate "$ROOT/tests/gates/codegen/dce_data_vaddr_frozen.sh"
# 6.7.11: CYRIUS_DCE=1 compacts a `kernel;` image (agnos-filed): a kept dead body's call into removed
# code becomes ud2, never a live address; the compacted kernel BOOTS under QEMU (exit 77 without it).
_chk_gate "$ROOT/tests/gates/codegen/dce_kept_dead_calls.sh"
_chk_gate "$ROOT/tests/gates/codegen/dce_kernel_compaction_boots.sh"
# 6.7.20 (sakshi-filed): a zero-initialised global is memory only on every image writer — ELF p_memsz > p_filesz
# (x86 / aarch64 / riscv64, W^X off, PIE, DCE, shared;, the three kernels), Mach-O vmsize > filesize, PE VirtualSize >
# SizeOfRawData, object; a NOBITS .bss cyrld links; the issue's zbuf is no larger than nobuf; the probes run,
# the kernels boot (exit 77 without qemu-aarch64 / qemu-riscv64 / wine / qemu-system).
_chk_gate "$ROOT/tests/gates/codegen/zero_globals_memory_only.sh"
# 6.7.20 (met): cyrld starts each module's .data 16-aligned — after a 1-byte .data the next module's i64 sat at
# an odd address.
_chk_gate "$ROOT/tests/gates/codegen/cyrld_module_data_aligned.sh"
# 6.8.5: what cyrld links out of `object;` modules computes what the sources compute as one unit: a fn reached only through
# its address was dropped, two modules that each made a closure, a Future or a derived codec clashed over a name of the
# compiler's own, a program with a dyn did not link, and a constant with a byte E8 in it was changed.
_chk_gate "$ROOT/tests/gates/codegen/cyrld_links_module_fns.sh"
# 6.7.20 (met): an `object;` unit's >8-byte globals are 16-aligned in .data / .bss (the m128 pad an image has).
_chk_gate "$ROOT/tests/gates/codegen/object_globals_m128_aligned.sh"

# v6.6.3: a directive must reach EVERY per-target fork, and must not be INERT on any of them.
# cyrius has seven forks of the entry point and each carries its OWN copy of the top-level
# directive dispatch, in TWO regions — pass 1 must CONSUME the token, pass 2 must ARM the flag.
# v6.6.3 shipped #inline's consume into all seven and its ARM into one, which turned native
# aarch64 CI red (missing consume at the SECOND region -> the pass-1 scan terminates and every
# later declaration goes unregistered, surfacing as "unexpected struct" on an innocent line) and,
# underneath that, left #inline silently INERT on aarch64, aarch64-macho, x86-macho, PE and cx.
# ⭐ Axis 2 cannot be faked by a grep: it compiles the same fixture twice through each fork's own
# compiler and requires the outputs to DIFFER — byte-identical output IS the proof of inertness,
# and needs no disassembler, so it can never degrade into a skip. Mutation-proven on four
# separate reverts (guard drop, arm drop, flag-consumer break, cx pass-2 revert).
# 6.6.9 (bite 2): it read GREEN while six forks armed none of #must_use/#deprecated/#pure/#io/
# #alloc before the first statement. Now: one dispatcher (_tl_directive) structurally, and the
# four warnings measured in BOTH positions on every runnable fork, plus #assert, bare
# #deprecated and cx #naked rows.
_chk_gate "$ROOT/tests/gates/frontend/directive_fork_parity.sh"

# 6.6.17: the top-level scans (pass 1, pass 2, enum inits) live ONCE in src/frontend/parse/fn/def.cyr
# and every src/main*.cyr fork calls them; a fork that re-grows its own copy (reads PEEKT, calls
# a scan arm) is refused. Static — the byte-identical proof of the DRY is in CHANGELOG [6.6.17].
_chk_gate "$ROOT/tests/gates/frontend/toplevel_scan_shared.sh"

# v6.5.64: a fixed-lane vector op on three &local operands must emit the DIRECT form (two rbp
# loads, the packed op, one store) with its result reload ELIDED by SLASE — while a real batch
# keeps its pointer+loop kernel and stays correct. ⛔ The instruction saving is NOT the point and
# was measured worth ZERO on its own (a replica removing exactly that scaffolding ran 33.99 ms vs
# 33.96 ms); the win is the removed store-to-load forward, which is why axis 2 asserts the elided
# reload rather than a short instruction stream. Axis 3 is the anti-vacuous control: the fast path
# is chosen by token lookahead, so a loosened precondition would emit a 16-byte op over a real
# batch's extent.
_chk_gate "$ROOT/tests/gates/codegen/simd_direct_form.sh"
# 6.8.2: the same on aarch64, one NEON operation: no kernel loop, a parameter's dead copy taken out of the code, no load
# of a vector v0 still holds; a batch and `&global` operands keep the loop.
_chk_gate "$ROOT/tests/gates/codegen/simd_direct_form_aarch64.sh"

# 6.7.23: a body that declares a vector, stores each lane once in order and returns it is built in registers on x86, known by
# its shape and never by a library name; a splat is a broadcast. The values on every target are
# tests/tcyr/crossos/simd_lane_build_and_read.tcyr. CHANGELOG [6.7.23]
_chk_gate "$ROOT/tests/gates/codegen/simd_lane_build.sh"

# v6.5.67: a `: stack` enum value is TWO registers (rax=tag, rdx=payload). Consuming it where only
# one survives must be a hard ERROR. v6.5.55 shipped the representation with nothing recording
# which calls produce a pair, so the idiomatic forwarding shape silently kept the tag and dropped
# the payload — measured p==9 (a stale rdx) where 3 was correct, exit 0, allocator delta 0, i.e.
# the v6.5.15 "failure reported as success" class on the payload. `?` was worse: rc=0 then SIGSEGV,
# because it dereferences the tag. ⭐ Axis 6 is the anti-vacuous control — a BOXED Result must be
# entirely unaffected, or the check would refuse the documented idiom at ~1,864 ecosystem sites.
_chk_gate "$ROOT/tests/gates/frontend/stack_enum_lossy_context.sh"

# 6.7.21 (D6, the user's decision, 2026-12-14) — a struct VALUE is no `: stack` variant's payload, at every size: `Ok(n)`
# carried one word (an 8-byte record's bytes, a larger one's first field) and binding it back to a struct read that word
# as an address (SIGSEGV). Refused naming the struct, every source and spelling, every backend's frontend; a pointer, a
# handle, a `Str`, a field and packed bytes still carry (tests/tcyr/crossos/stack_payload_struct_carried.tcyr runs them).
_chk_gate "$ROOT/tests/gates/diagnostics/stack_payload_struct_refused.sh"

# v6.5.68: cycc's x86 LENGTH DECODER must be able to walk every function body cycc emits.
# `DECODE_LEN` feeds `RA_SCAN_LOOPS`, which finds the backward edges that drive v6.5.35's
# loop-aware live-interval extension in the register allocator — on the DEFAULT path — and
# nothing had ever verified it against the bytes cyrius actually emits. Two gaps: `0x99`
# (CQO, emitted before EVERY integer division) had no case, so the picker fell back to
# whole-function intervals in every function using `/` or `%`; and the whole `0F`+imm8-after-
# ModR/M class (`0F BA` BT-group, `0F 70`-`73` shift groups, `0F C2`/`C4`/`C5`/`C6`) returned
# a length ONE BYTE SHORT. ⭐ The second is why this gate walks code instead of checking a
# size: an incomplete decoder returns 0 and callers fall back safely, but a WRONG length
# desynchronises the walk over a real backward edge — and the reverted-fix mutant is byte-for-
# byte the SAME SIZE as the correct compiler, so no size or NOP-count assertion can see it.
_chk_gate "$ROOT/tests/gates/codegen/decode_len_coverage.sh"

# 6.7.20: DECODE_LEN answers a one-byte opcode from a class table (`_dlt`) and defers everything else
# to the full decoder; the two must agree at every byte offset of cycc's own image and in every REX x
# opcode x ModR/M x SIB case, and a class must never hide a jump from RA_SCAN_LOOPS.
_chk_gate "$ROOT/tests/gates/codegen/decode_len_fast_path.sh"

# 6.7.14 — an `asm { }` block assembles what its source says or refuses it by name (D16): `in` reaches
# its emitter (it lexes as the for-in keyword), in / out encode the accumulator's width (out dx, eax
# was EE), an operand they cannot take is refused naming it, and the guide's Inline Assembly block
# keeps its bytes in a kernel and a program.
_chk_gate "$ROOT/tests/gates/codegen/asm_mnemonics_whole.sh"

# v6.5.68: the NOP runs the IR passes write AFTER every per-function compaction has already
# run are collected by a whole-program pass, and the COMPACTED compiler must be a working one
# that emits exactly the bytes the uncompacted one does. ⭐ The byte count only proves the
# pass ran; axis 2 — compile with the compacted compiler and compare — is the assertion that
# matters, because moving code invalidates every stored code position and ONE unrepaired
# table is a silent miscompile. v6.5.54 demonstrated exactly that by lifting the per-fn pass's
# IR gate without repairing `IR_NODE_CP`, producing a cycc that died with
# `alloc_init: mmap failed`. Seven tables are repaired here, including the entry trampoline's
# hand-emitted disp32, which no emitter registers at all.
_chk_gate "$ROOT/tests/gates/codegen/wholeprogram_nop_compaction.sh"

# v6.5.69: an `async fn` that awaits MID-BODY suspends and resumes where it left off. Before
# this, `await` lowered to a synchronous `future_force` call and a parked task re-entered its
# body FROM THE TOP — so the natural shape compiled clean and did nothing (a TTY relay written
# that way relays ZERO bytes and hangs). ⭐ Axis 1 asserts a side-effect TRACE, not a value:
# the arithmetic still lands on the right number under restart-from-top, so a value assertion
# passes on a compiler with no transform at all. Axis 2/3 are the anti-vacuous pair — an
# `async fn` with no mid-body await must compile to BIT-IDENTICAL bytes, which is why the
# transform is selected by the body rather than by the keyword. 6.8.4: aarch64 and riscv64 have a
# coroutine frame of their own, and every axis but 3 runs on both (qemu).
_chk_gate "$ROOT/tests/gates/frontend/coroutine_midbody_suspend.sh"
# 6.8.4 — a vector verb in such a fn reads its operands from the coroutine's heap frame. The vector emitters read the
# dead stack: every pointer+count verb crashed, an operation on three vector locals left its result unwritten, and a
# vector passed to a fn arrived as garbage. 32 shapes, each against a plain fn with the same body, on x86_64,
# CYRIUS_IR=3, CYRIUS_DCE=1, PE (wine), aarch64 and riscv64 (qemu); and the vector shapes a coroutine still refuses by
# name, which PE compiles.
# Its mutants are its `# mutant:` lines.
_chk_gate "$ROOT/tests/gates/codegen/coroutine_vector_operands.sh"
# 6.8.7 — an `async fn` declared `: f64` / `: f32` gives its float: on x86_64 its caller took the Future's address out of
# xmm0, where nothing had put it, and `await` was 0.0 or a crash. Every road to a call and every kind of return, plain
# and in a coroutine, on every target this box can run and in five modes. Its mutants are its `# mutant:` lines.
_chk_gate "$ROOT/tests/gates/codegen/async_float_values.sh"
# 6.7.11 (returns) — an `async fn` returning several values (declared `: (T1, T2[, T3])`, or
# `return (a, b)` / `ret2` in its body) is refused by name: a Future carries one i64, and the second
# value was dropped (`rethi()` after a memoised force read a stale register). Mutation ledger in
# the header.
_chk_gate "$ROOT/tests/gates/frontend/async_multi_value_return_refused.sh"
# 6.8.4 — and so is a `: stack` enum's value, a tag and a payload: `return Ok(x);`, a forwarded call that gives one,
# and a `?`, whose error path returns it. The Future kept the tag, and the payload was gone with no message. Every
# target; one word (`None()`, a pointer to a record) is returned as before. Its mutants are its `# mutant:` lines.
_chk_gate "$ROOT/tests/gates/frontend/async_stack_enum_return_refused.sh"

# v6.5.71: `#derive(accessors)` getters/setters reach the inline-replay path — a measured 3.45x
# on the accessor shape, for generated code nobody hand-tunes. ⛔ Axis 2 is the load-bearing
# anti-regression: the obvious implementation (emit `#inline` into the generated text) CANNOT
# work, because derive bodies are flattened onto ONE LINE for line-number fidelity and `#` opens
# a COMMENT — so the `#` swallows the rest of that line including the NEXT `#derive`. The request
# therefore travels beside the text as a recorded name hash. Axis 1 counts CALLS, not values: an
# inlining change is invisible to a result assertion (mutation-proven — disabling the side
# channel leaves every answer correct and moves callq 3 -> 7).
_chk_gate "$ROOT/tests/gates/frontend/derive_accessors_inlined.sh"

# v6.5.72: `CYRIUS_DCE=1` REMOVES dead code instead of padding it — the flag found unreachable
# functions, overwrote them with 0x90 and reclaimed ZERO bytes while telling users to "set
# CYRIUS_DCE=1 to eliminate". ⭐ Axis 2 is load-bearing: moving code invalidates every stored
# code position, and one unrepaired table is a silent miscompile — this took four attempts and
# six distinct causes, the last being ftype-3 fixups (absolute function addresses behind
# indirect calls), which no body-level check can see because every body still decodes. A byte
# count proves the pass ran; only compiling WITH the result proves it was repaired.
_chk_gate "$ROOT/tests/gates/codegen/dce_eliminates.sh"

# 6.6.20: the compiler's own dead code is a RATCHET. In every fork, each unreachable fn
# defined under src/ is on a recorded floor (tests/fixtures/dead_code_floor.txt), or it is marked
# `#inline` and src/ names it somewhere (6.8.2: its calls are replayed, so its body is dead); one that
# newly goes dead FAILS by name, and so does a floor entry that is no longer dead (so the floor
# cannot keep an allowance nobody uses). The closeout dead-code pass found the arm64 Mach-O
# writer (15.8 KB) compiled into every x86-family compiler, a superseded TS JSX walker, and
# backend stubs "kept for parse.cyr" that no shared file referenced; a floor recorded only in
# prose had let them sit.
_chk_gate "$ROOT/tests/gates/codegen/dead_code_floor.sh"

# 6.7.15: the dead-code seed pass asked which fn holds each call site with a scan of the whole fn
# table, so every x86 / aarch64 build paid O(call sites x fns) in FIXUP (16,000 fns: 9.9 s, x88 for
# 8x the fns; cycc's self-compile 1.3 s). The merged-range index answers the same question by
# binary search. Serial ratio rows (8x the fns under 10x) on x86 and aarch64, and an exactness row:
# a call after a generic instance nested in a dead fn is still inside it.
_chk_gate "$ROOT/tests/gates/codegen/dce_seed_pass_linear.sh"
# 6.7.20 (refactor dce-seed-gaps) — the seed reads only the code outside every fn (the gaps between the merged
# ranges, up to the code's end): it read all of [0, acp), the W^X data base — 2.1 MB for 20 KB of top-level code in
# a self-compile. Counted (CYRIUS_DEBUG_PHASES=1's `read=`), x86 and aarch64, with a root in every gap.
_chk_gate "$ROOT/tests/gates/codegen/dce_seed_reads_top_level.sh"
# 6.7.18 (optimize) — the DCE propagation reaches every fn a live fn calls: it was a fixpoint capped at 512 rounds, and
# a call chain defined callee-first needs a round per link, so a 700-deep chain's tail was noted unreachable and
# CYRIUS_DCE=1 NOP-filled it (exit 132, not 188). A worklist now, each live body scanned once (x86 and aarch64).
_chk_gate "$ROOT/tests/gates/codegen/dce_propagation_closure.sh"
# 6.7.21 — a `shared;` object's exports are dead-code roots: a host reaches them through .dynsym, so the pass read every
# export unreachable and CYRIUS_DCE=1 NOP-filled them (a dlopen host's exported_one(5) returned garbage, 12 without it).
_chk_gate "$ROOT/tests/gates/codegen/dce_shared_exports_rooted.sh"
# 6.7.21 — an `&f` reaches f from the fn that holds it (the innermost one), not from nowhere: an address load inside a
# fn nothing calls kept f and everything f calls (the filed repro's addr: 12,712 B for noaddr's 4,520). x86 / WX=0 /
# aarch64 / PE soundness rows: a live &f, a top-level one, a closure, a dyn, a nested generic instance, an async Future.
_chk_gate "$ROOT/tests/gates/codegen/dce_address_taken_host.sh"
# 6.7.21 — CYRIUS_DCE=1 lays out only the globals some surviving code names: a buffer or a table only dead fns used kept
# its memory (and its file bytes, with a value) — the filed repro's 4 KiB ring, memsz 0x2018 for 0x1018. x86 ELF / --pie /
# WX=0 / kernel; (boots) / shared; / PE / x86 Mach-O / aarch64 ELF / arm64 Mach-O, and the live globals keep their values.
_chk_gate "$ROOT/tests/gates/codegen/dce_drops_dead_globals.sh"
# 6.7.21 — CYRIUS_DCE=1 keeps only the string bytes some surviving code reads: a literal in a dead fn, a const only dead
# fns read, a global's string initializer only dead fns name — the filed repro's 100,000-byte literal stayed (104,528 B
# for 4,520). Equal bytes stay one copy while any reader lives; a NUL-holding literal keeps its window. Every target.
_chk_gate "$ROOT/tests/gates/codegen/dce_drops_dead_literals.sh"


# v6.5.2: every folded stdlib that builds for Linux must also build for agnos.
# `lib/yukti.cyr` shipped SIX agnos ABI errors for months — including `sys_mount` called
# with 5 args against agnos's 0-parameter no-op stub, so yukti returned Ok() for a mount
# that never happened — because NO gate had ever compiled a folded stdlib for a non-Linux
# target. Parity (Linux-OK-but-agnos-broken) rather than "must build", since the distlib
# bundles deliberately do not carry their own stdlib deps. Reports its own coverage: 11/12
# today, niyama skipped and named.
_chk_gate "$ROOT/tests/gates/platform/folds_agnos_parity.sh"

# 6.6.12 (B14: SA8, SA9, SB4) — yukti + mabda + vani + sakshi compile together with no
# cross-fold collision. One global namespace and a duplicate only WARNS (last definition wins),
# so mabda's `var PCI_VENDOR_AMD = 0x1002` and yukti's enum `PCI_VENDOR_AMD = 0x1022` re-routed
# each other by include order, and mabda's and vani's `_sk_emit_err` did the same; vani's
# drain/drop/state returned a raw integer beside Err, read as the tag. Both yukti/mabda orders;
# each build also RUNS and must keep both vendor ids. Red on the 6.6.11 folds in both orders.
# 6.7.12 (D30): every fold in docs/ecosystem.md compiles together (both orders, no collision
# warning in a fold), and a census refuses a top-level var / fn name declared by two folds whatever
# its value (sankoch / niyama's same-value `_bre_err` shape, which the compiler cannot see).
_chk_gate "$ROOT/tests/gates/toolchain/fold_namespace_collisions.sh"

# v6.5.2: ir_const_fold must not erase a following jump. EJCC/EJMP0 were the only two
# x86 emitters that recorded their IR node AFTER emitting bytes, so the node's CP was the
# END of the jump; const_fold's NOP-fill span (CP(ni+1) - CP(ni_a)) then ran 5-6 bytes long
# and swallowed it, and `return <const>;` fell through. CYRIUS_IR=3-only, so the default
# corpus was 0/253 unaffected and could never have caught it. Capstone assertion is that
# IR=3 self-hosts a byte-identical cycc — the strongest semantics-preserving statement
# available on the largest program in the tree.
_chk_gate "$ROOT/tests/gates/ir-opt/ir3_fold_jump_span.sh"

# v6.5.3: a diagnostic's LINE must survive include expansion. Main-source errors used to
# report `actual - includes_before_it` (line 2 said 1; two includes still said 1). Ten
# shapes, incl. include-once skips and a NESTED include — mutation-proven: 8 of 10 fail on
# the 6.5.2 binary, and the 2 that pass are the regression guards.
_chk_gate "$ROOT/tests/gates/diagnostics/diag_line_after_include.sh"

# v6.5.34: `#@pkgver`'s "is the constant referenced?" scan ran on the ENTRY FILE's raw text,
# before includes expanded — so CYRIUS_PKG_VERSION resolved from the entry file and failed
# from an included one, the reverse of what a byte-0 marker implies. Filed by agnostic. The
# scan moved to the tail of PP_PASS, where the unit is expanded; the declaration is emitted
# optimistically at the top and BLANKED TO SPACES if unused, so the binary of a program that
# never asked for the feature is unchanged (auto_deps_verb_gate axis 5) and no line moves.
_chk_gate "$ROOT/tests/gates/frontend/pkgver_visible_in_includes.sh"

# 6.7.22 — `kernel;` / `shared;` / `object;` are the build's entry file's lines: in an included file or a `[build]
# modules` file each is refused by name on six targets (a dependency's `shared;` silently turned the program that
# included it into a shared object). 37 rows, 4 mutants.
_chk_gate "$ROOT/tests/gates/frontend/mode_line_entry_only.sh"

# 6.7.22 (the user's D3) — `mod NAME;` prefixes the functions of the file that says it and no other: an included
# library's `mod us;` ran on to the end of the program, so the includer's `fn main` was `us_main` and nothing linked.
# 20 rows, 5 mutants.
_chk_gate "$ROOT/tests/gates/frontend/mod_scope_is_its_file.sh"

# 6.7.23 (the user's D9, D10, D11): what a `mod` covers. Inside its file a fn, a global and a const go by the short name, the
# file's own first; other files write `us_NAME`. A short call was undefined or ran another file's plain fn, and two
# libraries' `var cnt` were one variable. 70 rows, 27 mutants.
_chk_gate "$ROOT/tests/gates/frontend/mod_covers_its_names.sh"
# 6.7.23 — a type parameter hides a struct, union or enum of its name in its whole declaration: every generic test
# compiles to the same bytes below a `struct T` of the program's own. 4 mutants.
_chk_gate "$ROOT/tests/gates/frontend/type_param_hides_a_type.sh"
# 6.8.0 (agent default a14) — and a builtin type of its name: `fn g<i32>(x: i32)` bound to a struct gives what `<T>`
# gives (it crashed), an #inline body's `sizeof(i32)` replayed in it the builtin's; `<T = i64>` names no parameter.
# 6 mutants.
_chk_gate "$ROOT/tests/gates/frontend/tparam_builtin_spelling_hidden.sh"

# 6.7.23: a `: stack` pair forwarded through a generic (`return gen<Q>(q, d);`) or a receiver the token scan did not type (a
# copied name, a generic struct's field, an operator's result) was no pair to a caller above it: its `?` dereferenced the
# tag. 59 rows, 15 mutants.
_chk_gate "$ROOT/tests/gates/frontend/pair_scan_types_receivers.sh"

# 6.7.22: a directive's operand that is not what the directive reads (`#ifdef AA;`, `#if L==2`, `== 0x10`, `&& B`) is warned
_chk_gate "$ROOT/tests/gates/frontend/pp_operand_not_a_name_warns.sh"
# 6.7.15 — include-once keys on the whole spelling: the table's 128 B entries kept 127 bytes and the lookup
# compared all of them, so a 128+ character spelling was never "already included" and a second `include` of it
# ran its top-level statements again (no message, since v4.8.4-alpha2). The table now holds a pointer per
# entry to the alloc'd spelling. The filed repro (128 / 127), 308 and 766 characters, two spellings sharing
# 250, the count's edge; x86 / aarch64 / cx / PE / cycc_win. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/include_once_long_spelling.sh"
# 6.7.17 (the user's D29) — an include line ends at its file name: source after the name on the line (`include "x"; var
# y = 1;`, a second include) was dropped unread; now refused by name in both preprocessor copies (PP_PASS, PP_IFDEF_PASS:
# PP_INCLUDE_TAIL); a `#ref` line likewise (the user's D92: PP_REF_TAIL), its declarations on its own line, and expanded
# in an included file too (the user's D100: PP_REF_LINE from PP_IFDEF_PASS). 36 rows on x86 / aarch64 / cx / PE.
# Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/include_line_tail.sh"
# 6.7.19 (the user's D1, 2026-12-11; defaults a1 / a2) — string literals joined by `+` are ONE literal (the lexer's
# `_lex_str_join`: bytes in order, one NUL, one intern); `"ab" + "c"` used to compile as the sum of two addresses. The
# stops (an include boundary, an attribute word, an attribute line's LF) hold, and a pair left unjoined is refused by
# name at its `+`. 26 rows on x86 / aarch64 / cx / PE; the byte-exact rows are tests/tcyr/crossos/
# string_literal_plus_join.tcyr. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/string_literal_plus_join.sh"

# v6.5.5: an IR_RAW_EMIT marker only shields raw bytes until the NEXT RECORDED node.
# ESWITCH_DISPATCH_PRE recorded one marker at the top, then emitted four recorded nodes
# (EPUSHR/EMOVI/EMOVCA/EPOPR) BEFORE its raw `sub rax, rcx` / `cmp rax, rcx` — so those
# raw bytes had no node and DCE could not see they READ RCX. It eliminated the MOV_CA
# feeding them and the switch dispatched on a stale rcx. Filed against cyrius-doom as a
# LASE bug; it is DCE (CYRIUS_LASE_OFF disables the shared NOP-filler for all three
# passes, which is why the bisection pointed at LASE). CYRIUS_IR=3-only — markers emit no
# bytes, so default codegen is byte-identical and the default corpus could never see it.
_chk_gate "$ROOT/tests/gates/ir-opt/ir3_switch_dce.sh"

# v6.5.34: the three remaining CYRIUS_IR=3 divergences, one per pass — LASE eliminating a
# load whose width conversion IS the semantics, const_fold pairing operands across the NOPs
# it wrote itself, and ESTOC (`mov [rcx], rax`, the struct field store) recording no IR node
# so DCE killed the `mov rcx, rax` addressing it. That last one is the SECOND occurrence of
# the class the ir3_switch_dce gate above documents: bytes emitted with no node are bytes
# liveness cannot see. All three are IR=3-only, so all 282 corpus files passed throughout.
# With this, default-vs-IR=3 is at ZERO divergences across the whole corpus.
_chk_gate "$ROOT/tests/gates/ir-opt/ir3_substrate_correctness.sh"

# v6.5.35: the linear-scan register allocator finally USES the intervals it has computed
# since v5.6.19. Two things blocked it, and the roadmap's "it is one line" framing named only
# the first: every interval's end was force-set to the fn end (a DELIBERATE v5.6.22 guard —
# naive time-sharing miscompiles across a backward edge; measured, it fails 69 of 282), and
# `picked` was a LIFETIME cap of 5 that blocked assignment however many registers expire had
# freed. Loop-aware extension via RA_SCAN_LOOPS replaces the blanket guard; the lifetime cap
# now applies only when the bisection knob asks. -8.5% frame accesses on consumer programs.
_chk_gate "$ROOT/tests/gates/ir-opt/regalloc_cross_bb.sh"

# 6.6.20 — the whole-program compaction registries. WPJS (rel32/disp32 sources) was a fixed
# 49,152 slots that cycc's own build fills to 88 %, and one more declined the whole pass; it now
# spills to alloc'd storage. A registry that does saturate is named on the CYRIUS_IR=3 path too,
# which declined in silence (the CYRIUS_DCE=1 path has named it since 6.6.18).
_chk_gate "$ROOT/tests/gates/ir-opt/wp_compact_registry_caps.sh"

# 6.7.14 — the IR tables are one alloc()'d arena that grows (src/common/ir.cyr), not six fixed
# S + 0x… bands with hard caps: CYRIUS_IR stopped ("IR node buffer full" / "IR block table full")
# on programs the default build compiled. The filed 3.0 MB repro and a 150k-BB program build and
# run under IR=1 / IR=3, the grown IR scales exactly with a never-grown build, cycc's own IR builds
# are sound, and no retired band literal or heap-map row is left.
_chk_gate "$ROOT/tests/gates/ir-opt/ir_arena_grows.sh"
# 6.7.20: the CYRIUS_IR=2 dump names every IR op (eleven printed "???", six of them recorded on every x86 build).
_chk_gate "$ROOT/tests/gates/ir-opt/ir_dump_names.sh"

# ⛔ v6.6.1 — `f64_exp`/`f64_exp2` returned NaN for ±inf on BOTH the native x87 path and the
# aarch64 polyfill: the range reduction subtracts a multiple of the argument from itself, so
# ±inf becomes `inf - inf`. Filed from ganita's P(-1) audit, where sinh/cosh(±inf) came back NaN
# and the consumer could not tell whose bug it was.
_chk_gate "$ROOT/tests/gates/codegen/f64_exp_infinite_argument.sh"
# 6.7.21 (the user's D2) — lib/math.cyr's f64_fmod / f64_rem_euclid / f32_fmod / f32_rem_euclid are
# glibc's fmod / fmodf and Rust's rem_euclid bit for bit: 10^6 + 250,000 pairs through a C oracle, the
# checked-in special grid and the crossos row's pinned hashes re-derived from glibc (SKIP without cc).
_chk_gate "$ROOT/tests/gates/stdlib/f64_fmod_glibc_oracle.sh"
# 6.7.21 — lib/math.cyr's Rust f64 / f32 surface (the class tests, fract / round, the saturating `as` casts,
# min / max / copysign / total_cmp / clamp, u64 as f64, u64 saturating add) is rustc's bit for bit: the crossos
# row's 1,379-row table re-derived from rustc, 10^6 random rows recomputed by it (SKIP without rustc).
_chk_gate "$ROOT/tests/gates/stdlib/f64_rust_surface_oracle.sh"
# 6.7.23 — lib/math.cyr's f32_parse_n is rustc's parse::<f32> and f32_from_i64 / f32_from_u64 its `as f32` (one
# rounding), and f64_parse_n, which shares their tiers, still its parse::<f64>: 280,000 rows recomputed by rustc,
# the midpoints where two roundings differ among them (SKIP without rustc).
_chk_gate "$ROOT/tests/gates/stdlib/f32_parse_rustc_oracle.sh"
# 6.7.23 — lib/float_text.cyr's fmt_float_fixed / fmt_float_exp and their f32 forms are rustc's `{:.N}` / `{:.Ne}`
# byte for byte: 200,000 rows reformatted by rustc, exact ties and decade carries among them (SKIP without rustc).
_chk_gate "$ROOT/tests/gates/stdlib/float_text_rustc_oracle.sh"
# 6.7.23 — the shortest digits of an f64 / f32 that read back: fmt_float_debug / _display are rustc's `{:?}` / `{}`,
# fmt_float_serde serde_json's text, 320,000 rows reprinted by rustc, exact ties among them; and lib/float_text.cyr
# shares no name with lib/bayan.cyr, whose printers use the same method (SKIP without rustc, after that axis).
_chk_gate "$ROOT/tests/gates/stdlib/float_shortest_rustc_oracle.sh"
# 6.7.21 — lib/math.cyr's exp / exp2 polyfills (aarch64's f64_exp / f64_exp2) are Arm's table-driven design bit for
# bit against a C port, within 1 ulp of MPFR, misrounding at most 0.2 % of normal / 0.01 % of subnormal results
# (fdlibm's kernel: ~10 % and ~0.9 %); the 2^(j/128) table and the crossos row's pins re-derived (SKIP without MPFR).
_chk_gate "$ROOT/tests/gates/stdlib/exp_polyfill_mpfr_oracle.sh"
# 6.7.22 (P3) — a short line or field from println / println_int / str_println / fmt_hex0x / fmt_pad / fmt_float is
# one write with 6.7.21's bytes: the write calls in each helper's body, the crossos row here and on cxvm, 4 mutants.
_chk_gate "$ROOT/tests/gates/stdlib/print_helpers_one_write.sh"
# 6.8.0 — one fatal exit: the nine target-neutral stdlib aborts (vec, map, builder, unwrap, result_unwrap, checked
# overflow, both bounds aborts, ARENA_FULL_ABORT) call lib/fatal.cyr's _fatal_exit, and on agnos each is exit#0 (the
# arena's was 60, SYS_WINSIZE there: it printed and returned 0), run against the fake agnos kernel; plus the census.
_chk_gate "$ROOT/tests/gates/stdlib/fatal_exit_one_definition.sh"

# ⛔ v6.6.1 — `clock_now_ns()` on AGNOS read #40 (timer_ticks), which is FROZEN in a foreground
# `run` program (IF cleared, so the 100 Hz ISR never fires). Anything timing itself measured
# exactly zero. #95 (rdtsc) is the only correct monotonic source there — and cyrius already
# documented that, two files away from the code that walked into it.
_chk_gate "$ROOT/tests/gates/platform/agnos_monotonic_clock_rdtsc.sh"
# 6.7.22 — clock_epoch_secs asks Linux for CLOCK_REALTIME_COARSE and clock_epoch_ns for
# CLOCK_REALTIME (read from qemu -strace: the values cannot tell them apart), and cxvm serves the
# wall-clock ids as wall time. Mutations in its header.
_chk_gate "$ROOT/tests/gates/platform/clock_epoch_secs_coarse.sh"

# 6.8.6 — CYRIUS_DCE=1 takes dead code out of every x86_64 image: what is left is byte for byte the program without it, on 16
# layouts, and the ones this box can run do run. From 6.5.72 to 6.6.0 a PE lost its imports that way and faulted before main,
# and an Intel Mach-O its data; from 6.6.1 to 6.8.5 both, --pie and `shared;` declined.
_chk_gate "$ROOT/tests/gates/codegen/dce_every_layout_compacts.sh"

# 6.8.4 — CYRIUS_DCE=1 takes dead bodies out of aarch64 and riscv64 ELF and arm64 Mach-O images too, by reading each word
# that stays and writing the ones that go somewhere for where both ends are now. A word read wrong is a jump into the
# middle of another fn, so each kind of site has a row: every form against llvm-mc's words, a program with one place of
# each kind, data in an asm block that looks like a branch, a dead fn that stays, a compiler that writes a distance wrong
# (it must refuse its own image), the compacted aarch64 compiler and 175 corpus files (exit 77 without qemu-user).
_chk_gate "$ROOT/tests/gates/codegen/dce_word_compaction.sh"

# 6.8.6 — CYRIUS_DCE=1 takes the dead bodies out of an x86_64 Mach-O too. It filled them with nops since 6.6.1; what had
# crashed on Intel Macs was the data, which follows the code there and stayed behind. The images run here:
# tests/fixtures/darwin_x86_run.cyr maps one where its header says and answers its system calls from Linux. A probe, cyrfmt
# and the compiler, compacted, do what the ELF does, with CYRIUS_IR=3 too (exit 77 without x86_64 Linux).
_chk_gate "$ROOT/tests/gates/codegen/dce_x86_macho_compaction.sh"

# 6.8.4 — with --allow-undef the address of a fn that nothing defines is 0 in every x86_64 image; it was the first
# instruction's minus 1, so `if (p != 0)` took it for a fn. ELF, --pie and PE run; `shared;`, `kernel;`, agnos, Mach-O and
# UEFI are read, a PE's relocations with them; an `object;` still leaves the name to the linker (exit 77 without wine).
_chk_gate "$ROOT/tests/gates/codegen/x86_undefined_fn_address.sh"

# ⛔ v6.6.1 — `cyrius install`/`cyriusly install` copied binaries IN PLACE, so reinstalling the
# version you are running overwrote the running image and died with ETXTBSY. v6.5.3 fixed exactly
# this in ONE of THREE copy paths; the tarball path (what `cyriusly install` uses) survived and
# was reported from a clean machine. The installer is frozen into each release's immutable tag,
# so a broken one cannot be hot-fixed for an already-published version.
_chk_gate "$ROOT/tests/gates/toolchain/install_atomic_over_running_binary.sh"

# ⛔ v6.6.1 — a silent miscompile that shipped in v6.5.57 and was live for 17 releases.
# `X = Y;` between two locals copied the number of slots the TYPE implies rather than the number
# the VARIABLES occupy, so assigning one struct POINTER to another wrote over neighbouring
# locals. Found only because it corrupted a loop bound in a consumer and the loop then walked
# off its buffer into the process stack.
_chk_gate "$ROOT/tests/gates/codegen/aggregate_copy_assign_slots.sh"

# ⛔ v6.6.2 — THE BOXED TAGGED-UNION PRIMITIVES, AND THE GATE THAT WOULD HAVE CAUGHT v6.6.0.
# `tagged_new` and `payload` were deleted at v6.6.0 as "nothing in the ecosystem called it
# (verified across all 12 sibling stdlibs)". The survey was real and right for those twelve; the
# CLAIM was ecosystem-wide, and the class that used the primitive — DOMAIN libraries — was never
# in scope. agnostik calls `tagged_new` 19 times, agnova 9.
#
# ⭐ THE FULL RELEASE GATE WENT GREEN THROUGH ALL OF IT, and always would: cycc's own source
# includes neither tagged.cyr nor result.cyr, so the self-host fixpoint and seed-derive are
# structurally blind to this module. An ecosystem survey cannot be PROVED from inside this repo,
# but the capability can be pinned — axis 1 reds if any boxed_* function is removed.
# Axis 2 is the subtler half: v6.6.0 also SILENTLY REDEFINED `tag()` and `is_tag()` at unchanged
# arity, so a box read returned the pointer while three documents certified the row "unchanged".
# It asserts every retired spelling produces `undefined function`, never a plausible number.
# ⛔ v6.6.2 — A SIMD INTRINSIC READ ITS DESTINATION POINTER FROM A SLOT NOTHING WROTE.
# Every f64v_*/f32v_*/iv_* handler took `var vbase = GFLC(S);` and did not raise GFLC until after
# all arguments were parsed, so an argument that allocates a frame local — the inline replay, a
# #derive(accessors) getter, a #inline fn, a callptr — bound it to the intrinsic's own destination
# slot. Filed by hisab as a 6.5.71 derive regression; it is neither derive-specific nor a 6.5.71
# regression (reachable via callptr since 6.0.70). Two failure modes: SIGSEGV with the register
# picker on, and a SILENT write into the argument object with it off.
# ⚠ The fixpoint and seed-derive are blind — cycc has zero call sites of these intrinsics.
_chk_gate "$ROOT/tests/gates/codegen/simd_intrinsic_operand_slots.sh"
# 6.7.22 — iv_and / iv_or / iv_xor / iv_shr / iv_shl / iv_tbl8 and their lib/simd.cyr wrappers: the three crossos
# files on x86, aarch64 (qemu), cx (cxvm) and PE (wine), the written-count refusals, and the packed instructions
# themselves on x86 and aarch64 (a per-lane loop would pass every value row). Ten `# mutant:` lines.
_chk_gate "$ROOT/tests/gates/codegen/simd_iv_ops_every_target.sh"

# ⛔ v6.6.2 — an `object;` build exported libc-reserved names as PREEMPTIBLE globals, so a linked
# C library's own calls bound to cyrius's implementations. `memchr` returns an OFFSET or -1 where
# C returns a POINTER or NULL — inverted in both directions. samvada's process HUNG inside
# sd_bus_call_method; the link succeeded, no duplicate-symbol error, and the failure surfaced in a
# function the cyrius author never called. mabda has hand-carried an `objcopy -L` list for this,
# and that list is wrong in both directions. Now STV_HIDDEN for the 12 derived names (memmove joined
# in 6.7.19); the gate re-derives the intersection, so the list cannot fall behind lib/.
_chk_gate "$ROOT/tests/gates/codegen/object_hides_libc_names.sh"

_chk_gate "$ROOT/tests/gates/toolchain/boxed_union_primitives.sh"

# ⛔ v6.6.2 — THE PROCESS FIX. A public stdlib symbol cannot disappear without its accounting
# being WRITTEN DOWN. v6.6.0 deleted `tagged_new`/`payload` on a survey of the 12 fold-table
# stdlibs, then recorded the result as "nothing in the ecosystem" — and the class that used the
# primitive (DOMAIN libraries) was structurally invisible to that survey.
# When a name vanishes from docs/api-surface.snapshot relative to the last RELEASE TAG, the gate
# reds unless docs/retired-symbols.allow accounts for it with a migration reference, naming any
# file in this checkout that still calls it. 6.7.16: it censuses THIS checkout only (lib/ vendors
# the folds) and requires the row for every removal — it no longer walks the consumer repos beside
# the checkout (a language does not gate on other projects), so it never SKIPs.
_chk_gate "$ROOT/tests/gates/toolchain/removed_symbol_census.sh"

# 6.7.15 — the gates filed for stopping WITHOUT A VERDICT under `bash -eo pipefail` (GitHub's
# `run:` shell) reach their verdict there: each runs as `bash -eo pipefail <gate>` and must end on
# its PASS (or a named SKIP) line; the rows above run them under `sh`. 6.7.18: `# check: serial` (its own
# bounded workers, among them test_runner_bounded's timing run, alone after the pool).
_chk_gate "$ROOT/tests/gates/toolchain/gates_verdict_under_pipefail.sh"

# ⛔ v6.6.2 — THE GUIDE TAUGHT AN API THE COMPILER NO LONGER HAD. Its Result worked example was
# the PRE-FLIP one — five compile errors, two lines under the table announcing the arity change —
# and a second instance sat in the #derive(Serialize) section. Nothing in the tree could see it.
# ⭐ It also pins the `f32_from` contract, which NO compile can catch: `f32_from` takes an f64 BIT
# PATTERN, so `f32_from(1)` reads integer 1 as f64 bits (a denormal ~5e-324) and narrows to f32
# ZERO. Every SIMD example in the guide did that, and the same mistake had made
# tests/tcyr/simd/simd_f32v8.tcyr VACUOUS — the broken expression on BOTH sides of all 15
# assertions, so they were 0 == 0 and passed whether or not f32v8 SIMD worked.
_chk_gate "$ROOT/tests/gates/toolchain/guide_examples_compile.sh"

# ⛔ v6.6.2 — `cyrius build <foreign-src>` OVERWROTE THE RUNNING COMPILER at the v6.6.0 cut: this
# repo's manifest declares `output = build/cycc`, and the one-argument ladder means "that src +
# the manifest output", so building a TEST wrote an 842 KB binary over the compiler. Recoverable
# only because a stage binary happened to be in /tmp. The roadmap's pinned `.2` occupant.
# ⚠ The gate runs entirely in a temp tree against a COPY — pointed at the real build/cycc, the
# gate would itself be the destructive act.
_chk_gate "$ROOT/tests/gates/toolchain/build_refuses_compiler_overwrite.sh"

# ⛔ v6.6.2 — `funcgate-stage.sh` opened with an unguarded `rm -rf "$H"`, and its whole contract
# is "stage a THROWAWAY CYRIUS_HOME". Pointed at $HOME/.cyrius on 2026-09-07 it destroyed the
# entire installed store; 104 of 126 manifests under ~/Repos then pinned a version with no
# snapshot, and `_try_redirect_to_pinned` fires before dispatch, so those repos could not run ANY
# verb — not even `--version`. The only protection was a sentence in handoff.md, and this tree's
# own history says that file sat stale for thirty-eight releases at a stretch.
# ⚠ This gate does NOT stage into a live home — it drives the refusal paths with temp trees and
# a redirected HOME, so it is safe in check.sh where funcgate-stage.sh itself is not.
_chk_gate "$ROOT/tests/gates/toolchain/funcgate_refuses_live_home.sh"

# 6.6.20 — release-gate.sh step 3's verdict over a check.sh run, driven with fixtures through
# `release-gate.sh --check-verdict` (it runs neither check.sh nor the release gate). Step 3
# took check.sh's exit 0 over SKIPped gates (check.sh exits 0 on "GREEN, with N SKIPPED") and
# printed the last shell gate's tally as the driver's. Every SKIP must now be on RG_SKIP_ALLOW —
# empty since 6.7.16, so the release gate passes no SKIP at all.
_chk_gate "$ROOT/tests/gates/toolchain/release_gate_check_verdict.sh"

# 6.7.21 — release-gate.sh step 4's UNION, driven with fixtures through `release-gate.sh
# --union-verdict` (and one row through the real check driver and cross-OS runner): every .tcyr
# that calls assert_summary( needs a real assertion (N >= 1 in its legs' `TCYR_REAL <leg> <file>
# <N>` lines) on at least one of linux, ecb, ach, cass and pi — a file whose every row is an
# assert_skip on every leg asserted nothing anywhere, and each leg alone grades it SKIP.
_chk_gate "$ROOT/tests/gates/toolchain/release_gate_union_verdict.sh"
# 6.7.22 (test-suite pass D) — release-gate.sh step 3c, the gates' declared mutants, over small trees through
# `release-gate.sh --gate-mutants <dir>`: a survivor, a mutant NOT MEASURED, a tree that declares none and a
# `# mutant:` line the driver does not read are each RED; a stopped run leaves no process; the step is wired.
_chk_gate "$ROOT/tests/gates/toolchain/release_gate_gate_mutants.sh"

# 6.7.21 — a ratchet at 0 tautological assertion sites: a counted assertion that passes whatever the code
# does (`assert(1, ..)`, `assert(1 == 1, ..)`, `assert_eq(1, 1, ..)`, any value compared with itself, a
# literal to assert_nonnull) read as a real pass on a host that ran nothing — 72 in 49 .tcyr, five of
# them nothing else off their own platform. Each is refused by file and line; mutation in the header.
_chk_gate "$ROOT/tests/gates/toolchain/tcyr_no_tautological_asserts.sh"

# 6.6.20 — every cross-OS leg (release-gate step 4: ecb, ach, cass, pi) runs the same three cx
# checks: the guest-I/O fixture (42), the thread fixture (255) and the native cycc_cx round
# trip. The ach leg ran the thread fixture only. Static: it reads cross-os-selfhost.sh.
_chk_gate "$ROOT/tests/gates/toolchain/cross_os_legs_cx_parity.sh"

# 6.6.20 — every scripts/ file a release-tarball builder names exists. The x86-macOS builder
# `[ -f ]`-guarded a copy of a README that never existed, so it silently shipped none.
_chk_gate "$ROOT/tests/gates/toolchain/tarball_inputs_exist.sh"

# 6.7.12 — both macOS tarballs ship every cyrius.cyml [release] scripts entry: the builders
# hand-copied two of the three and left cyrius-watch.sh out. They now stage the list through
# scripts/release-scripts.sh, which fails on a listed entry it cannot find (the user's D4).
_chk_gate "$ROOT/tests/gates/toolchain/macos_tarball_ships_release_scripts.sh"

# 6.7.14 — every POSIX tarball builder (release.yml's x86_64 and aarch64 Linux steps, both macOS
# builders, and since 6.8.4 the riscv64 Linux one) stages [release] scripts through that one helper:
# the aarch64 step shipped none (no `cyrius repl` on a binary install), and the x86_64 step carried
# its own parse. Static.
_chk_gate "$ROOT/tests/gates/toolchain/release_tarballs_ship_release_scripts.sh"

# 6.7.14 — the aarch64-linux tarball ships every [release] bin, built for aarch64 (the user's D59):
# release.yml's aarch64 step, run in a scratch checkout, ships each bin but cybs as an AArch64 ELF
# (it shipped cycc, cyrsign, cyrius-init and the cyriusly script: no `cyrius` CLI on an ARM install).
# 6.8.5: its bin/cycc is src/main_aarch64_native.cyr's compiler, the one CI and the pi leg test and `cyrius self` builds.
_chk_gate "$ROOT/tests/gates/toolchain/aarch64_tarball_ships_release_bins.sh"

# 6.8.4 — the riscv64 Linux archive, from its one builder: it holds every [release] bin for riscv64, install.sh installs it
# into a toolchain that works (under qemu), and an install that cannot be done says why and leaves no slot: no archive, a
# machine that cannot start the seed, an archive with no bin/ or no lib/.
_chk_gate "$ROOT/tests/gates/toolchain/riscv64_tarball_installs.sh"

# 6.7.14 — scripts/cyrius-watch.sh builds through `cyrius build` (the user's D60): the bare
# `cat | cycc` it ran failed an entry-relative include, hid the diagnostic, emptied the output on
# a failed build, and on Apple Silicon wrote an unsigned binary that was killed at launch.
_chk_gate "$ROOT/tests/gates/toolchain/cyrius_watch_builds_like_build.sh"

# 6.6.20 — two selectors started in ONE worktree both rebuild build/cyrius_check without
# colliding: the driver compiles into a per-run side file (`.new.<pid>`), not one fixed name.
_chk_gate "$ROOT/tests/gates/toolchain/check_concurrent_selectors_one_tree.sh"

# 6.6.20 — the TLS gates' `serve` (tls_first_use_thread_race, tls_libssl_hostname_binding) reads
# a fresh log per attempt. A reused log name let the readiness grep read an EARLIER server's
# ACCEPT before the backgrounded child's truncation — the S0 flake removed as shipped at 6.6.14
# that recurred at 6.6.19. Runs each gate's own serve against a fake openssl; no network.
_chk_gate "$ROOT/tests/gates/concurrency/tls_serve_fresh_log.sh"

# 6.7.22 — a thread's stack is mapped MAP_STACK: where huge pages are `always`, its first push made the
# kernel zero a 2 MiB page. Read from VmFlags in /proc/self/smaps, not from a clock.
_chk_gate "$ROOT/tests/gates/concurrency/thread_stack_no_huge_page.sh"

# v6.6.4: a RELEASED version's install slot is written from its TAG, never from a drifted
# tree. `install.sh --refresh-only` (and through it `cyrius pulsar`), `cyrius lsp` and the
# retired CLAUDE.md hand-copy recipe all keyed a store write on the working-tree VERSION —
# which between a tag and the next bump still names the released version — so the installed
# "6.6.2" stdlib was 6.6.3's byte for byte and "6.6.3"'s cross-compilers were built two
# commits before the tag. The guard refuses when tag exists ∧ tree drifted ∧ destination
# live; `scripts/verify-store.sh` audits every tagged slot against its tag (+ `--restore`).
# 6.8.4: a slot of another machine's programs (an ELF that is not x86_64, a Mach-O) is not judged by them, and not restored.
# ⚠ Runs entirely in a mktemp mini-repo against a mktemp store — never the live ~/.cyrius.
_chk_gate "$ROOT/tests/gates/toolchain/released_slot_written_from_tag.sh"

# 6.6.20 (RS-02): `--refresh-only` installs no bin it did not rebuild. cybs (no programs/
# source) shipped a June build/cybs into 16 tagged slots, each stamped tree-matches-tag: yes,
# plus the in-flight 6.6.20; a bin or cross-bin whose mapped source is missing, or whose rebuild
# fails, now REFUSES; verify-store re-assembles cybs from the tag and names every bin it could
# not verify. Mini repos + mktemp homes only — never the live ~/.cyrius. 6.8.2: each cross-bin of the
# real manifest is built by release.yml, a refresh, a source install and a restore, to the same bytes.
_chk_gate "$ROOT/tests/gates/toolchain/refresh_never_installs_a_stale_bin.sh"

# v6.6.3: every TRACKED path must be checkoutable on Windows/macOS. A file named `c -l)|XX|` —
# debris from a mis-quoted shell redirect — was committed, and the whole five-step release gate
# ran GREEN over it, cross-OS leg included, because that leg SCPs binaries to ecb/ach/cass/pi and
# never checks the repo out on them. The Windows job did, and git aborted before compiling a byte:
# "error: invalid path" / "git.exe failed with exit code 128". ⭐ It reported as "Windows PE32+
# failing" — a platform's entire coverage voided by a FILENAME, invisible to every gate we own
# because they all inspect file CONTENT. Reads the INDEX, not the worktree: the index is what CI
# checks out, so deleting the file locally does not clear this until the deletion is staged.
_chk_gate "$ROOT/tests/gates/toolchain/tracked_paths_portable.sh"
# 6.7.21: no tracked word mixes Latin and Cyrillic letters — ten comments spelled "macOS" with a
# Cyrillic O, which reads right and greps as nothing. CHANGELOG [6.7.21]
_chk_gate "$ROOT/tests/gates/toolchain/tracked_words_one_script.sh"

# ⚠ ORDERING (v6.6.2): `scripts/agnos-crossbuild-gate.sh` is LAST on purpose, and that matters.
# check.sh runs under `set -e`, so the first gate to exit non-zero aborts the whole script and
# every gate BELOW it silently never runs. That is exactly what happened when the seven v6.6.2
# gates were first appended after this one: the suite reported "240 passed, 0 failed", the agnos
# gate failed for an ENVIRONMENTAL reason (agnoshi pins 6.5.36, which the 2026-09-07 toolchain
# wipe removed), and not one of the new gates executed — a green summary over unrun gates, which
# is the exact shape of the macOS rot this tree keeps re-learning.
# ⭐ THE RULE: a gate that depends on another MACHINE (an ssh host) belongs at the END, after
# everything that depends only on this repo — anything else lets an absent host hide a real
# in-repo regression. No gate depends on a sibling checkout since 6.7.16: a language does not gate
# on other projects (docs/development/issues/archived/2026-10-19-gates-read-other-projects-checkouts.md;
# tests/gates/toolchain/gates_read_only_the_tree.sh refuses such a read).

# ⛔ v6.6.0 — THE AGNOS CROSS-BUILD GATE, MOVED FROM CI-ONLY TO HERE, AND THE REASON MATTERS.
# This gate compiles nine in-tree CYRIUS_TARGET_AGNOS fixtures (net/entropy/clock/TLS #45-#55,
# the server-socket peer #56/#57, fs dir-listing, sync, io locks, signals, the GPU band; the tenth,
# agnoshi from a sibling checkout, left in 6.7.16).
# It lived ONLY in `.github/workflows/ci.yml`, so `release-gate.sh` — the thing CLAUDE.md calls
# the single consolidated pre-tag check — was structurally blind to it.
#
# ⚠ THAT BLINDNESS SHIPPED A RED CI AT v6.6.0. The Result value-form flip changed the arity of
# every Result, and three of this gate's fixtures are heredoc'd cyrius programs using the old
# boxed idiom (`var sr = tcp_socket(); ... payload(sr)`). The repo-wide migration swept `lib/`,
# `src/`, `tests/`, `programs/`, `benches/` and `cbt/` — every place cyrius CODE lives — and
# missed fixtures embedded in `scripts/`. The full release gate went GREEN (240/240, four hosts)
# and CI still failed, which is the inverse of the macOS-rot lesson and just as bad: there, a CI
# job that never ran the compiler hid a break for nine minors; here, a gate that ran ONLY in CI
# meant the local authority could not see one. A gate the release gate cannot run is not a gate
# the release gate can vouch for.
#
# ⚖️ THE OTHER THREE CI-ONLY SCRIPTS STAY IN CI, and that is a decision, not an oversight.
# `funcgate-stage.sh` / `funcgate-posix.sh` STAGE AN INSTALL into $CYRIUS_HOME and then drive the
# installed CLI end-to-end; running them from check.sh would rewrite the developer's live
# ~/.cyrius in the middle of a check — and this release lost the whole toolchain once already by
# treating that tree as scratch. `build-cycc-verify.sh` is a packaging verifier for the release
# tarball, not a source gate. All three were run by hand at the v6.6.0 cut and pass; the agnos
# gate is the one that both compiles cyrius source AND could regress from a language change,
# which is exactly the class that belongs in the local gate.
_chk_gate "$ROOT/scripts/agnos-crossbuild-gate.sh"

# ⛔ 6.6.5 — rsp was 8 bytes off 16-byte alignment at any call emitted INSIDE an expression.
# cycc's expression codegen is a stack machine (`push rax` per pending value) and nothing
# padded for those pending values at a call; the only alignment invariant was the frame
# rounding, which holds BETWEEN statements. `f(0, c())` entered its callee misaligned and
# `var t = c(); f(0, t);` did not, so a C callee spilling SSE with `movaps` — what gcc emits
# for ordinary code — took a #GP. Filed from mabda 4.1.3 (a SIGSEGV inside NVK's
# create_buffer) and, underneath it, the whole PE base was INVERTED: Windows enters at
# rsp ≡ 8 and cyrius never re-aligned, so on Windows it was the STATEMENT-level calls that
# were misaligned, including cyrius's own CreateFileW reroute.
#
# ⭐ This gate uses a gcc-assembled leaf that measures `(rsp+8) & 15` with the CPU. The fix
# added a compile-time depth counter, and a gate that asked THAT counter would share the
# model it is checking — measured: making ECALLCLEAN skip the emitted `pop rcx` while STILL
# decrementing `_xdepth` produces ZERO compile-time desync reports and 24 misaligned rows
# here. (Deleting the byte AND the decrement is a different mutant and DOES desync, 200
# reports; the gate header carries the full ledger.)
#
# 6.6.5 second cut: it also enforces a ROW FLOOR. The driver keeps a row counter and used
# not to return it, so deleting rows from run() left this gate printing PASS with the same
# message. Two independently derived counts now have to agree with each other and clear 56:
# the probe call sites grepped STATICALLY out of the driver source, and the `ROWS nnn` line
# the driver prints at RUNTIME.
_chk_gate "$ROOT/tests/gates/codegen/call_site_stack_alignment.sh"

# 6.6.6: past the int register ceiling the CALLEE must home each int parameter from its
# int-class ordinal into its own frame slot, counting stack slots from the CALLER's int-class
# total. The old second pass re-derived all three from `pc` (every parameter, any class), so a
# value-form vector next to 6+ ints — or an x86 retptr — bound later ints to the wrong slots,
# silently, on every backend. A generated matrix (vector class x position x 5..9 ints, two
# vectors, struct return) with digit-string expectations, on x86 + aarch64 + riscv64 (qemu) + cx (cxvm)
# + Win64 (wine). Hardware legs: tests/tcyr/crossos/simd_param_int_stack_args.tcyr.
_chk_gate "$ROOT/tests/gates/codegen/stack_param_homing_matrix.sh"

# 6.6.20: an aarch64 call of ANY width takes back exactly the stack it pushed and reads every
# argument, and a local past 64 KiB keeps its value. ECALLCLEAN's `add sp, sp, #imm12` was
# unguarded: from 262 arguments sp was never restored (`#0, lsl #12`), at 263 it moved 64 KiB,
# at 518 an MTE `addg` (SIGILL on pi / Apple Silicon), SIGILL everywhere from 519; the [sp,#imm]
# marshalling past 2048 arguments read slots 32 KiB low (its `str` became an `ldr`), the callee's
# [x29,#imm] past 2053 parameters likewise, and every fp displacement past 64 KiB (param 8192+,
# any local after a 64 KiB buffer) went through a 16-bit-truncated `movz`. cx had the frame-size
# half too: ESUBRSP's lone `movi r252` lowered sp by a 64 KiB+ frame's size mod 64 KiB (now a
# movhi slot). Static words derived in the shell + qemu-aarch64 runs at the measured thresholds
# and a frame probe (exit 77 without qemu) + the host oracle + a cxvm leg (frame probe, the
# twin's cx rows). Hardware: tests/tcyr/crossos/wide_call_stack_unwind.tcyr.
_chk_gate "$ROOT/tests/gates/codegen/wide_call_stack_unwind.sh"

# 6.7.20 (D4, A64-PEEP): the aarch64 stack-machine shuttles fold, three ways. (a) A one-word right
# operand goes straight into x1 (push / mov / pop dropped), with every frontend result stamp inside
# the fold voided (`x + ok` read as a bool otherwise) — rows A1-A5. (b) A comparison used as a
# condition branches on its own flags, `cmp; cset; b.<!c>` (the `cmp x0, #0` after the cset goes),
# with EPATCH clearing `_flags_cp` so a label's other path keeps its test — rows B1-B3. (c) A call's
# arguments, from the last one back, are made in their registers (6.8.8; before, the last one alone was
# `mov xN, x0`, not a back-to-back push / `ldr xN`) — rows C1-C2. Words derived in
# the shell, censuses, qemu runs (exit 77 without qemu), the bool refusals against x86, the stamp
# list against the frontend's `= GCP(S)`. Hardware: tests/tcyr/crossos/binop_one_word_operand.tcyr,
# branch_on_comparison.tcyr and call_last_argument_register.tcyr.
_chk_gate "$ROOT/tests/gates/codegen/aarch64_stack_shuttle_peepholes.sh"

# 6.7.20: `cycc --emit-js` never cuts its output at a size cap. `_ej` dropped every byte past a
# fixed 2 MiB at exit 0 (a 3,004,390-byte .ts gave 2,097,152 bytes of JS); the cap is now the
# output buffer's own (`_output_cap`, 1 GiB) and output past it is refused by name, nothing
# written — exercised through a scratch compiler built from this tree with a 4 MiB cap.
_chk_gate "$ROOT/tests/gates/toolchain/emit_js_size_caps.sh"

# 6.8.4: `cycc --emit-js` writes every token that is not a type's, or refuses the file by its name and line. A name
# spelled like a keyword came out as nothing (`p.finally(1)` as `p.(1)`), and so did `static`, `get`, a label, an enum;
# a JSX text lost the blanks at its ends; all at exit 0. The rows of the three filings word for word, the keywords in
# every place of a name, the refusals by their line, and the fixtures byte for byte. Its mutants are in its header.
_chk_gate "$ROOT/tests/gates/toolchain/emit_js_rows.sh"

# 6.8.4: the JavaScript of those fixtures runs under node and prints what the TypeScript means. Exit 77 without node.
_chk_gate "$ROOT/tests/gates/toolchain/emit_js_runs_under_node.sh"

# 6.6.6: the CHECK DRIVER's own children are bounded, and none outlives the runner. Every
# fork site in programs/checks/ and lib/regression.cyr was fork + execve + BLOCKING waitpid
# with no deadline and no death signal, so one spinning .tcyr hung check.sh itself (measured
# ~5 min this release, no output, no verdict) and killing the run reparented the test to PID
# 1 where it kept burning a core — the v6.5.19 `cyrius test` incident, one runner over. Axis
# 1b is the one that matters and the first cut of the gate did NOT have it: with PDEATHSIG in
# place, a deadline that ABANDONS instead of killing passes every single-child axis.
_chk_gate "$ROOT/tests/gates/toolchain/check_driver_bounded.sh"

# ⛔ 6.6.5 — a fn-local STRUCT LITERAL was a GLOBAL slot, and whether an aggregate local was
# inline or a pointer was GUESSED from the neighbouring slot's name. The first made a literal
# shared across recursion, threads and files (a global and a fn-local literal of the same name
# in ONE file returned 2 where 6 is right, silently, with no `private` involved). The second
# was wrong since 5.8.17 for any pointer-mode struct local declared after a closed block or
# after a callptr / bitset / SIMD temporary — SCOPE_POP writes the same -1 marker the guess
# read as "inline" — and it was live in a consumer: stiva's fleet.cyr let a 512 MB node pass a
# 1024 MB memory constraint. The gate below carries the two-file and env-var axes the .tcyr
# corpus cannot express, plus the aarch64 / riscv64 / cx emulator legs; the hardware legs are
# tests/tcyr/crossos/aggregate_storage_class.tcyr + hidden_temp_reentrancy.tcyr.
_chk_gate "$ROOT/tests/gates/codegen/fn_local_storage_class.sh"

# 6.6.5 — the CENSUS under it. The hidden-temporary defect was a HABIT, not one lowering: five
# constructs each open-coded the same four lines to get a scratch word and each passed name
# offset 0, which is the program's FIRST LEXED WORD. This pins the SHAPE at the source so the
# sixth cannot slip in, with derived counts and an anti-vacuous floor on every axis.
_chk_gate "$ROOT/tests/gates/codegen/hidden_temp_census.sh"

# 6.6.7 (bite 1): `defer` / `break` / `continue` in a position they cannot honour are refused
# with a named diagnostic and no binary (top-level defer, return/`?`/break/continue out of a
# defer body, break/continue with nothing to leave in the same fn — incl. from a closure), and
# `defer` in a coroutine `async fn` runs exactly once, at completion. Shell gate because the
# refusals are compile-time and CYRIUS_ASYNC cannot be set from a .tcyr. The runtime nested-fn
# rows are tests/tcyr/crossos/defer_every_return_path.tcyr.
_chk_gate "$ROOT/tests/gates/diagnostics/defer_misuse_refused.sh"

# 6.8.5 (the user's D1) — a `#naked` body has no frame: a `var`, a parameter's name and a statement that takes a stack slot of
# its own were places in the CALLER's frame (a wrong value there, compile rc 0). Refused, once, at the place.
_chk_gate "$ROOT/tests/gates/diagnostics/naked_fn_slots_refused.sh"

# 6.6.7 (bite 2): a defer / secret runs on EVERY return path (tail-shaped `return f(..)` and
# `return Ok(x)` included) with the whole return convention intact, and never rides an inline
# replay. The runtime rows are tests/tcyr/crossos/defer_every_return_path.tcyr; this gate adds
# what a .tcyr cannot reach — async (CYRIUS_ASYNC), the #inline warning, the aarch64 and riscv64 (qemu) /
# PE (wine) legs of that tcyr, and cx rows — every compiler built from source.
_chk_gate "$ROOT/tests/gates/codegen/defer_every_return_path.sh"

# 6.6.7 bite 5 — a `#derive` whose field table disagrees with the parser's struct layout fails
# the build (an `#assert sizeof` inside the first generated fn body — never at top level, where
# it would end the declaration phase and reject every later struct/enum).
_chk_gate "$ROOT/tests/gates/diagnostics/derive_layout_backstop.sh"

# 6.6.7 bite 3 — fsync/fdatasync (74/75) FLUSH on PE (kernel32!FlushFileBuffers) and
# MoveFileExW is write-through. POSIX oracle + emitter shape (the write-through bit's ONLY
# guard — nothing can observe durability) + wine; hardware is the cass leg.
_chk_gate "$ROOT/tests/gates/platform/pe_fsync_flushes.sh"

# 6.8.7: a link on Windows. xreadlink says what a symlink or a junction names (it was -1 for every path, so a program that
# tests for a link with it saw none and removed the files behind it), and unlink takes a link to a directory away. The
# crossos tests' Windows builds, run under wine; the hardware is the cass leg.
_chk_gate "$ROOT/tests/gates/platform/pe_links_read_and_removed.sh"

# 6.6.7 bite 4 — every agnos syscall site hands the kernel a defined a4 (r10): its own 4th arg
# or an explicit zero. agnos read#5/write#1 block only when a4 == 0; an undefined r10 made one
# println block or drop bytes by call history. Disassembly class check + agnos-only proof.
_chk_gate "$ROOT/tests/gates/platform/agnos_syscall_a4_defined.sh"

# 6.6.7 bite 4 — the agnos peer RUN against a scripted fake kernel (PTRACE_SYSEMU,
# tests/fixtures/agnos_sctrace.cyr): the registers each wrapper hands the kernel — a4 defined,
# spawn/redirect/endow argument packing and guards, the wait/kill/peer surface, the loopback
# listen class; 6.6.17: the BSD socket verbs (sys_socket..sys_accept4) on the adapter, their
# arity against the Linux-common wrappers, and the agnos build of the CLI (cbt/cyrius.cyr).
# 6.7.20: the agnos build of src/main.cyr — the native agnos cycc — run whole (axis 14, C7):
# every flag the Linux cycc reads, its refusals named, the agnos self-host fixpoint.
_chk_gate "$ROOT/tests/gates/platform/agnos_peer_fake_kernel.sh"
# 6.8.8 — ... and the same rows with CYRIUS_FZ=1, for the pass that writes whole fns again writes the system calls too.
_chk_gate "$ROOT/tests/gates/platform/agnos_written_fns.sh"

# 6.8.6 — an agnos program as FAE, AGNOS's own format, with DUST: the format's rules applied by a second reader, the
# program run beside its ELF under the fake kernel, the stack of a fault walked by the file's DUST, and each refusal.
_chk_gate "$ROOT/tests/gates/platform/agnos_fae_file.sh"

# 6.7.11 — on agnos a NEGATIVE fd is not a tagged socket fd: the filed repro (an agnos ELF run on
# the x86_64 host) prints 0 0 -1 -1 12345 — no socket, no conn, sys_close(-1) = -1, slot 7
# untouched. Built-in mutants put each of the three fix lines back alone and must go RED.
_chk_gate "$ROOT/tests/gates/platform/agnos_negative_fd_not_socket.sh"

# 6.7.20 — on agnos a NULL path to a lib/io.cyr path wrapper answers -14, as every other target answers: each
# wrapper took strlen(0) and faulted. Each call an agnos ELF run on the x86_64 host; a built-in mutant without
# the guards must not exit 14.
_chk_gate "$ROOT/tests/gates/platform/agnos_null_path_efault.sh"

# 6.6.7 bite 4 — an agnos socket read waits for its deadline on a REAL clock (#95, then the RTC
# armed on its first non-zero read, then — only with no clock — the pause count) and a timeout
# is -11, not EOF; a stalled send is retried. Fake-kernel tiers (6.7.16: the live exchange under
# mirshi, another project's binary, left the gate — that run is agnos's own CI's).
_chk_gate "$ROOT/tests/gates/platform/agnos_sock_recv_bound.sh"

# 6.6.20 (NET-01) — lib/ws.cyr's ws_close closes its socket through sock_close, never a raw
# syscall(3) (agnos spawn: no FIN, a leaked conn slot, a disarmed endowment; Windows CloseHandle
# on a SOCKET). Fake-kernel axes (#50 not #3, the slot reused, 10 cycles on 8 slots) + a PE
# disassembly of the ws_close body (calls sock_close, never the CloseHandle import).
_chk_gate "$ROOT/tests/gates/platform/ws_close_socket_route.sh"

# 6.6.13 (I8-prim) — _agnos_sock_send_dl(rearm=0) bounds an agnos socket send by the CALLER's
# deadline (the whole transfer, progress or not); rearm=1 — sys_write's route — keeps the 6.6.7
# stall bound. agnos has no poll, so this is native TLS's write deadline there. Fake kernel.
_chk_gate "$ROOT/tests/gates/platform/agnos_sock_send_deadline.sh"

# 6.6.13 (I8, CYRIUS-2026-0017) — native TLS's per-connection deadline on agnos: a record read hands the
# time left to sock_recv's poll, a record write to _agnos_sock_send_dl(rearm=0), so the CALLER's
# deadline (not the socket's 30 s default, not a re-armed stall bound) ends them with
# TLS_ERR_TIMEOUT; no deadline, no change. Fake kernel (agnos has no poll and no SSH host).
_chk_gate "$ROOT/tests/gates/platform/agnos_tls_deadline.sh"

# 6.7.19 (issues/archived/2026-12-08-native-tls-io-and-nb-connect-fail-on-eintr.md) — native TLS's blocking
# record read / write and net_connect_nb's wait survive -EINTR (a stop / continue, a handler without
# SA_RESTART): tls_native_io_eintr.tcyr + net_connect_nb_eintr.tcyr on x86_64 and under
# qemu-aarch64 (SKIP by name without it); pi / ecb / ach run them in the cross-OS leg. Ledger in header.
_chk_gate "$ROOT/tests/gates/platform/io_eintr_retried.sh"

# 6.7.19 — every fn lib/ defines more than once (a target peer: alloc_*, syscalls_*, args / async /
# process / sync / thread, an #ifdef arm) declares one return type: an untyped peer changed overload
# dispatch on its target only (`println(sys_write(..))` / `println(alloc_used() - b)` read the count
# as an address on Windows / macOS). Static; target_peers_return_i64.tcyr runs it on the hosts.
_chk_gate "$ROOT/tests/gates/platform/target_peer_return_types_agree.sh"

# 6.8.1 (issues/archived/2026-12-22-windows-peer-lacks-sys-recvmsg.md) — every public fn that
# lib/syscalls.cyr gives one target it gives all eight, or a row of the gate says why not, with one
# parameter count (agnos aside); every shared call builds for Linux, macOS and Windows, no warning.
# Until 6.8.1 the standalone Windows peer lacked 47 sys_* that Linux and macOS have (sys_recvmsg, sys_fstat).
_chk_gate "$ROOT/tests/gates/platform/peer_wrapper_census.sh"

# 6.6.7 — a REFUSED MAPPING is 0 from fl_alloc (never a store through -ENOMEM), and PE
# alloc_init aborts loudly on a refused VirtualAlloc like its Linux/macOS peers. Axis 2 is the
# arena refill under `ulimit -v`, which the crossos .tcyr cannot reach portably.
_chk_gate "$ROOT/tests/gates/memory/alloc_failure_returns_zero.sh"

# 6.7.22 — a large (> 4096) fl_alloc block freed and allocated again is mapped once: the mmap /
# munmap of 1,000 cycles counted with qemu-x86_64 -strace (SKIP by name without it), every munmap
# the mapped length, fl_calloc of a reused block zero. Four mutants, rebuilt each run.
_chk_gate "$ROOT/tests/gates/memory/freelist_large_block_maps_once.sh"

# 6.6.20 (HEAP-09) — a compiler that cannot map its 246 MiB arena refuses by name instead of
# dying with SIGSEGV 139 and no message: x86, the aarch64 cross, cx and the PE host stage under
# `ulimit -v`, x86 under `ulimit -d`, the native aarch64 fork under qemu across a limit sweep.
_chk_gate "$ROOT/tests/gates/memory/compiler_arena_refused.sh"

# 6.6.7 (bite 9) — the lint and doc walkers FAIL CLOSED. A cyrlint/cyrdoc that crashed, hung,
# refused the file or did not exist scored "0 findings" in `cyrius audit`, the driver's lint
# suite and CI (live in rekha: a 1.65 MB file cyrlint refuses read "ok: lint clean"). Drives
# the walkers against fake and real tools, the driver's lint suite against a fake cyrlint, and
# `cyrius audit` over the rekha shape; each fix is mutation-proven in the gate header.
_chk_gate "$ROOT/tests/gates/toolchain/audit_walk_fails_closed.sh"

# 6.6.10 (bite 15) — every tree walker FAILS, by name, on a directory it cannot list. lib/fs.cyr
# read an unreadable directory as empty and is_dir called it a file, so `chmod 000 tests/bad` made
# `cyrius test` read "1 passed, 0 failed" rc 0 and `cyrius audit` "ok: lint clean". W1-W13: test,
# tests, audit, fuzz, bench, deps --lock/--verify, clean, cyrius_type_audit, cyriusly list, the
# smoke/soak harness ROOT, vidya_load_dir; the chmod rows SKIP by name under root. A1-A4 (every
# uid): an ABSENT directory stays an empty scope, not an error. Proven red on the 6.6.9 tree.
_chk_gate "$ROOT/tests/gates/toolchain/walkers_fail_closed_unreadable_dir.sh"

# 6.7.11 — dir_list / dir_list_checked / dir_list_into open with O_DIRECTORY: a FIFO (a file, a
# dangling link) at the path fails at the open (-ENOTDIR), where O_RDONLY alone blocked in
# open(2) for good. x86 + qemu-aarch64 under `timeout`; a built-in O_RDONLY mutant must block.
# Hardware: tests/tcyr/crossos/fs_dirlist.tcyr's FIFO rows (Linux + macOS hosts).
_chk_gate "$ROOT/tests/gates/platform/dir_list_fifo_refused.sh"

# 6.7.22 (P3) — dir_walk takes each entry's type from the listing: walking tests/ makes no stat and no
# readlink (qemu-x86_64 -strace), at most 200 heap bytes a path, and the same list when the filesystem
# records no type; the crossos row on cxvm (against the 6.7.21 walker's rule); agnos's arm over scripted
# records; 4 built-in mutants.
_chk_gate "$ROOT/tests/gates/platform/fs_walk_types_from_listing.sh"

# 6.7.12 — lib/audit_walk.cyr's Linux lister (behind audit_fmt_walk / audit_lint_walk /
# audit_doc_walk) opens with O_DIRECTORY too: a FIFO or a file handed to a walker is reported as
# an unlistable directory (ENOTDIR) at once, where O_RDONLY alone blocked the walk for good. x86 +
# qemu-aarch64 under `timeout`; a built-in O_RDONLY mutant must block.
_chk_gate "$ROOT/tests/gates/platform/audit_walk_fifo_refused.sh"

# 6.7.12 — lib/args.cyr's Linux args_init reads /proc/self/cmdline to EOF: a command line past
# 2 MiB (ARG_MAX follows `ulimit -s`, up to 6 MiB) is read whole, where one read of a 2 MiB
# buffer returned its prefix with no error; a failed open is the open's -errno, not 0 (D7). The
# filed repro under a raised stack limit, x86 + qemu-aarch64; built-in one-line mutants. 6.7.21:
# the stack path too, and the /proc path as the fallback (the anchor zeroed).
_chk_gate "$ROOT/tests/gates/platform/args_init_long_cmdline.sh"

# 6.7.21 — a Linux executable reads argv and envp from its initial stack through the `_args_sp0`
# anchor its landing stores before any initializer: the filed repro under `ulimit -n 3` and in an
# unprivileged chroot without /proc, the stack blob equal to /proc's for every argument shape, the
# entry shapes and a thread, a `shared;` object's /proc fallback, x86 + qemu-aarch64 + the native.
_chk_gate "$ROOT/tests/gates/platform/linux_argv_without_proc.sh"

# 6.7.21 — the auxv comes from the same initial stack (lib/syscalls.cyr `_auxv_copy`, behind
# dynlib_read_auxv and auxv_get): the filed repro under `ulimit -n 3`, in a chroot without /proc and
# with every fd used up; fdlopen's secure-exec test reads the stack's AT_SECURE (a non-dumpable
# process is no secure exec, a real setuid exec in a user namespace is one, no readable auxv fails
# closed); fdlopen loads non-dumpable and in a chroot without /proc (both were -9), and with every
# fd held answers -1, its helper unopenable (it was -9); qemu-aarch64; cx keeps its answer.
_chk_gate "$ROOT/tests/gates/platform/linux_auxv_without_proc.sh"
# 6.7.22 — a SET-ID start with fd 0, 1 or 2 closed opens /dev/null on it before the program runs: the filed
# repro in a real set-id exec (cycc, --pie, cyrld-linked), no syscall added to an ordinary start, aarch64
# under qemu through a forged entry stack, and the three mutants that reopen the hole.
_chk_gate "$ROOT/tests/gates/platform/secure_exec_reopens_std_fds.sh"
# 6.8.0 — pam_unix_authenticate runs unix_chkpwd with `nonull`: through the REAL helper, in a private user +
# mount namespace with a literal passwd and shadow, the empty password never authenticates (an empty shadow or
# passwd field, a $6$ or yescrypt hash of ""), a set one does, and the mode put back to nullok reopens all four.
# A named SKIP where unshare -Urm is refused (pi) or the helper is missing.
_chk_gate "$ROOT/tests/gates/platform/pam_refuses_empty_password.sh"

# 6.6.10 (bite 15) — cyrius-lsp indexes every declaration spelling through cbt/srcscan.cyr's
# `_src_next` (the reader coverage and distlib use): pub/public, attributes, indentation,
# fn<TAB>, generics, pub/secret var, destructures, enums + members, structs — and nothing in a
# comment, a string or a fn body; files read whole (past 1 MiB). The 6.6.9 LSP fails 15 of 25.
# 6.6.12 (B11, S3), axis 5: the symbol index has no silent cap — the last of 6000 long-named fns
# in one include, a fn in the 300th included file and sigil's last fn all resolve (the 6.6.11
# LSP's fixed row / names / paths / file caps answered null past the cut).
_chk_gate "$ROOT/tests/gates/toolchain/lsp_indexes_every_decl_spelling.sh"

# 6.6.17 — cyrius-lsp reads the open document sized by fstat (it was a fixed 1 MB read, so a
# definition past the cut answered null) and refuses a document over 64 MiB by name.
_chk_gate "$ROOT/tests/gates/toolchain/lsp_reads_whole_document.sh"

# 6.7.22 — cyrius-lsp colors every word the compiler reserves: the statement keywords IS_KEYWORD_TOK
# reserves (spelled by TOKNAME) and five keyword-like builtins, driven through semanticTokens/full.
# The hand list had lacked switch / case / mod / pub / public / use / asm / private / object / async /
# await; the required set is derived from the compiler, so the list cannot drift again.
_chk_gate "$ROOT/tests/gates/toolchain/lsp_keywords_cover_the_reserved_set.sh"

# 6.7.22 — cyrius-lsp answers workspace/symbol: a case-folded name search over every indexed file
# (Claude Code's LSP tool asks it to find a symbol across a project; nothing answered it before).
_chk_gate "$ROOT/tests/gates/toolchain/lsp_workspace_symbol.sh"

# 6.7.12 — cyrius-lsp publishes each diagnostic at cycc's column (the column out of the message),
# on the URI of the file it names (an included file's error is not pinned to the open file's
# line), clears a file a recompile no longer names, compiles every cyrius extension, and in a
# project checks the open file itself (`cyrius check --with-deps --no-redirect`; a toolchain
# without the flag is checked again without it). The 6.7.11 server fails 8 of its 9 rows. 6.7.13 —
# outside a project it compiles what `cyrius check <file>` compiles from its working directory
# (the CLI, else cycc with `#@incdir`), so a loose file's sibling include resolves. 6.7.14 (D47 /
# D54) — a loose file reads no pin of the server's working directory (CYRIUS_RESOLVED=1 and
# CYRIUS_NO_WARN_PIN_DRIFT=1 on its check), while a project file keeps its pin's redirect.
# 6.7.16 — a server started with its fd 1 closed gives its `cyrius check` / cycc child a /dev/null
# stdout (each child redirect keeps a fd that is already its target), R19-R21.
_chk_gate "$ROOT/tests/gates/toolchain/lsp_diagnostics_file_column.sh"

# 6.7.16 — cyrius-lsp checks a project file through its UNIT, not alone: a fragment through the
# entry that includes it (the manifest's [build] entry first, then the fewest include hops, then
# path order), a Windows / agnos / macOS-only lib/ peer through its public module under that target's
# selector, an aarch64- or cx-only one as a NOTE (no compile), a public lib/ module as `include
# "lib/<m>.cyr"` alone (no [deps] prepend), and `[lsp] skip` never. One compile serves every
# fragment of a unit until a file it depends on changes on disk; the compiler's output is read
# whole (it kept 8,191 bytes). F1-F23 (each with its mutant), and S: every src/, lib/ and
# bootstrap/cybs.cyr file of this tree opened in one session, each one's own list empty but for
# named entries' and NOTEs' (55 false errors on src/frontend/parse/ctrl.cyr before).
_chk_gate "$ROOT/tests/gates/toolchain/lsp_fragment_compiles_its_unit.sh"

# 6.7.12 — programs/wc.cyr (a demo) right-justifies its counts to the widest, one space apart (a
# count of 8+ digits fused with the one before: `0 110000000`), and splits words on all six C
# `isspace` bytes (VT and FF joined words). No gate ran the demos before.
_chk_gate "$ROOT/tests/gates/toolchain/wc_demo_columns.sh"

# 6.6.7 (bite 10) — the NEXT version-bump can rewrite every document anchor in the live tree.
# Step 5's stamp sed admitted only a date in the parenthetical, so the hand-annotated stamp
# matched nothing and the bump exited 0 (twice: 6.6.7, and — measured — 6.6.8); steps 3/4
# were unverified and the "Updated:" list was unconditional. Runs `version-bump.sh
# --docs-only` over scratch copies of the live docs plus fixtures; mutation-proven in the header.
_chk_gate "$ROOT/tests/gates/toolchain/version_bump_doc_anchors.sh"

# 6.6.8 (bite 1) — a TOP-LEVEL `for x in a..b` / `for x in vec` binds a live global. Its loop
# variable was a fn FRAME slot, and top-level code has no frame: every one segfaulted (x86,
# aarch64), page-faulted under wine, or wrote into dyld's frame on arm64 Mach-O, and every
# read of the name was undefined. Host rows + qemu/wine legs; mutation-proven in the header.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_for_in.sh"

# 6.6.8 (bite 1b) — a `#` directive inside a `#derive`d declaration (or between the `#derive`
# line and it) is refused by name: the derive's walk read it as a comment and counted the fields
# of every branch, while the parser compiled one. Mutation-proven in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_directive_refused.sh"
# 6.7.23 (D15) — a `#derive(..)` line the compiler does not know stops the build and names the word; it was a comment, so
# `#derive(Sreialize)` derived nothing. One reader (lex/derive_line.cyr) answers for cycc and for api-surface, cyrdoc and
# srcscan. Mutants declared in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_options_refused.sh"
# 6.7.23 (D28) — `#derive(Serialize, writer)` emits T_to_json / T_to_json_a and no reader, in a unit that also holds full
# derives (either first), and is refused by name where a reader is needed. Mutants declared in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_writer_only.sh"
# 6.7.23 — `#derive(Serialize)` on an enum with payloads: an `enum E: union` alone, its payloads' types derived; each thing
# it does not take is one error, by name. Mutants declared in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_tagged_refused.sh"
# 6.7.23 — `#derive(Debug)` (D29, D30): what it does not take is one error, by name, a float without its printer's include
# among them; and its text is rustc's own, byte for byte (SKIP without rustc). Mutants declared in both headers.
_chk_gate "$ROOT/tests/gates/frontend/derive_debug_refused.sh"
_chk_gate "$ROOT/tests/gates/frontend/derive_debug_rustc_oracle.sh"

# 6.6.8 (bite 1b) — a forwarded type parameter (`inner<T>(p)` in a generic body) resolves to its
# binding; it read as "no type" and silently hit the i64 base (outer<Pt> returned 2, want 16). A
# type-arg naming no type is refused by name. Mutation-proven in the header. 6.7.11 (CF): a generic that
# reads its struct carrier's T field as a struct (`b.v.y`, `b: Box<T>`) has a stub base — the definition
# failed to parse, called or not; a scalar binding of it is refused by name.
_chk_gate "$ROOT/tests/gates/frontend/generic_type_arg_unknown_refused.sh"

# 6.6.8 (bite 1b) — inside a coroutine `async fn`: fncallN / callptr / a closure call through the
# HEAP-frame slot (ECALLIND called the stack slot: SIGSEGV), and a completed coroutine answers a
# later force with its value instead of resuming its last suspend. Mutation-proven in the header.
# 6.6.12 (B05, T8b): axis M — no dead jmp +0 after a coroutine's resume dispatch. 6.8.4: every row but M on
# aarch64 and riscv64 too, and three new ones: an await in a float expression, a far parameter, a frame past 4 KiB.
_chk_gate "$ROOT/tests/gates/frontend/coroutine_fnptr_and_completion.sh"

# 6.6.8 (bite 2) — every syscall a macOS build reaches is ROUTED on both Macs: each literal site
# at its real arity (probed through the Mach-O compilers' own diagnostic, per a Darwin reach
# table), and every shipped program / crossos test compiled for each Mac with zero "not routed"
# warnings. An unrouted arm64-macOS number used to re-run the previous syscall silently; the
# class shipped eight times. Controls + mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/platform/darwin_syscall_literals_routed.sh"

# 6.7.16 (D76) — every stdlib decline a macOS build reaches answers -78 (Darwin's ENOSYS), never
# -38 (Linux's ENOSYS, Darwin's ENOTSOCK): a census of lib/ per Mac over the #ifdef frames and fn
# bodies, the per-target peers derived from the include sites. sys_prctl / sys_gettid /
# sys_sched_kicks answered -38 there. Controls + mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/platform/macos_declines_answer_darwin_enosys.sh"

# 6.6.10 (bite 14) — the WHOLE .tcyr corpus compiles for PE, x86 Mach-O, arm64 Mach-O, agnos and
# (6.8.2) riscv64, or the file is on that leg's allowlist, and the allowlists only SHRINK (an
# allowlisted file that compiles is a FAIL too). Nothing cross-built tests/tcyr outside crossos/: 9 PE, 1 Mach-O and 37
# agnos files did not compile. Axis 0 (a never-compiles and an always-compiles fixture per leg) and
# a 350-file floor keep it from reading nothing. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/toolchain/tcyr_corpus_cross_compiles.sh"

# 6.6.10 (bite 14) — a refused alloc() in the first-party stdlib returns the fn's sentinel: a lib/
# copy whose alloc refuses exactly the k-th call drives the fns that allocate, in probes of their own for lib/ws.cyr,
# lib/ws_server.cyr and lib/http.cyr (~1 s) — each returns its sentinel, REACHES the k-th call, and succeeds
# at count+1. The gate's last line counts the rows. Complements T's static census.
# Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/memory/stdlib_alloc_refusal_sentinels.sh"

# 6.6.8 (bite 3) — unshare / chroot / pivot_root / capget / capset / process_vm_* / mknodat are
# named in every peer, wrapped on every target, and on ELF-aarch64 the x86 number each peer
# spells reaches the kernel as that call (qemu-aarch64 -strace axis; decoded ESYSXLAT rows
# judged against the committed kernel tables). Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/platform/ns_caps_family_routed.sh"

# 6.6.8 (bite 3) — fcntl goes through sys_fcntl and O_NONBLOCK through fd_set_nonblocking, whose
# bit is private and per-target (a fold that redefines the public O_NONBLOCK — yukti's EjectConst
# did — cannot change it); no in-tree code hand-rolls either; PE / agnos decline with -38; the
# crossos test runs on the host and under qemu-aarch64. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/platform/fcntl_wrapper_only.sh"

# 6.6.8 (bite 4) — an INT-left `+ - * /` with an f64 right operand WARNS (kind 2 of
# _FLT_TYPE_WARN): `0 - 1.5` was integer arithmetic on 1.5's bits (-3.0), silently. WARN only,
# the ADR-002 posture of kind 1; no false positive on unary minus, f64/f64 or int/int.
_chk_gate "$ROOT/tests/gates/diagnostics/f64_int_mix_warn.sh"
# 6.7.23 — an f32 beside another type: a float literal there is an f32 on either side (the user's D1), an f32 stored into
# an f64 widens (D2), and every other mix warns, naming the types. The filed program (bhava's f32 port) on x86_64, aarch64
# and cx, one form a line with its exact text, CYRIUS_TYPE_CHECK=0; mutants in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/f32_mix_warn.sh"
# 6.7.20 — a TRUTH TEST of a float (`if (x)`, `while`, `for`, an if-expression, `&&` / `||` operands, `!x`) WARNS (kind 6
# of _FLT_TYPE_WARN): it tests the word, so -0.0 is true. WARN only — the value stays the documented raw-bits test;
# comparisons, integer / bool / u128 / pointer tests are silent. Five compile legs, four run legs; mutations in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/float_truth_test_warn.sh"
# 6.7.21 (the user's D7) — `offsetof(T, f)`, a field path's byte offset wherever sizeof is (contextual, not reserved);
# the `&x.f` refusal's advice names its base (a `*T`, a handle, a value); a `*T` stepped into another record's `*U` and
# `&p ± n` of a pointer's own slot warn. The filed repro verbatim on four compilers; mutations in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/field_offset_advice.sh"

# 6.6.8 (bite 6) — the Linux heap comes up on a board smaller than its 256 MB first chunk: the
# grain-sized chunk is MAP_NORESERVE and a refusal falls back to 16 MB chunks (as PID 1 in a
# -m 256M VM it panicked). Row 4, the starved-VM PID-1 boot, is opt-in: CYRIUS_ALLOC_VM=1.
_chk_gate "$ROOT/tests/gates/memory/alloc_first_chunk_small_board.sh"

# 6.6.8 (bite 6) — every allocation check lib/io.cyr gained holds when ITS call alone is
# refused (per-call fault injection): file_write_atomic / file_replace_atomic / getenv.
_chk_gate "$ROOT/tests/gates/memory/io_alloc_refused_per_call.sh"

# 6.8.3 — no lib/ module keeps heap memory in a top-level variable without a reviewed reason: alloc_reset() gives that
# memory to the program (display(int_as_display(n)) called an address the program had stored). The places are
# stdlib_inventory.cyr --kept's; a new one, and a reviewed row that matches none, are red.
_chk_gate "$ROOT/tests/gates/memory/heap_kept_in_globals.sh"

# 6.8.5 — in poison mode no address gets a second owner: a freed fl block waits, a large one and what alloc_reset()
# leaves are closed (Windows and agnos: filled and kept), so a stale pointer is a signal or a report. The issue's
# program and the cross-host rows on every target this box runs, the memory, the address space, and what `cyrius fuzz`
# says of it.
_chk_gate "$ROOT/tests/gates/memory/poison_never_reissues.sh"

# 6.8.5 — every test and fuzz harness that calls alloc_reset(), found by a search, passes in poison mode: that is where
# the mode finds memory a module keeps across a reset, and nothing built the test files so.
_chk_gate "$ROOT/tests/gates/memory/reset_files_pass_poison.sh"

# 6.7.19 — a whole-file read takes the file's size of heap, not 2-4x it: the filed repro's
# 2^24, 2^24 + 1 and max rows at <= 1.01x, max + 1 still -EFBIG, a pipe on stdin read to end
# of file with no empty doubled buffer (issues/archived/2026-10-28-file-read-whole-keeps-outgrown-buffers.md).
_chk_gate "$ROOT/tests/gates/memory/read_whole_heap.sh"

# 6.7.21 (a6) — one element past VEC_CAP_MAX / MAP_CAP_MAX the _a setters return -1, the container
# unchanged; the plain vec_push / map_set / map_u64_set keep their exit and still name the cap
# ("capacity overflow") or the refused allocation ("alloc failed"), which they now tell apart
# themselves. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/memory/capacity_cap_exits.sh"

# 6.6.8 (bite 6) — cx runtime foundations: cxvm's register file holds fp/sp, atomic_cas /
# fetch_add work on cx, the hash seed is published / OS-drawn / varies, clock_gettime is
# translated, and call_site_stack_alignment.tcyr runs on cx.
_chk_gate "$ROOT/tests/gates/toolchain/cx_runtime_foundations.sh"

# 6.6.8 bite 7 — lib/process_agnos.cyr against the fake kernel's proc* modes: spawn_path#43 with
# SPAWN_F_ARGV|CLEANFD and the exact argv blob, WAIT_BLOCK (and its pre-1.57.7 poll fallback), a
# capture that reads to EOF BEFORE it reaps, refusals before any syscall, no spawn#3 / 8 MB alloc.
_chk_gate "$ROOT/tests/gates/platform/agnos_process_spawn.sh"

# 6.6.8 bite 7 — an accepted agnos socket inherits its listener's recv/send timeouts (Linux
# semantics), and an outbound conn that reuses the conn_id does not.
_chk_gate "$ROOT/tests/gates/platform/agnos_accept_timeout_inherit.sh"

# 6.6.8 bite 7 — the agnos peers of process.cyr and regression.cyr define every host verb at the
# same arity (derived from the #ifndef CYRIUS_TARGET_AGNOS regions, not a hand list).
_chk_gate "$ROOT/tests/gates/platform/agnos_process_peer_parity.sh"

# 6.7.22 — exec_feed (bytes into a child's stdin while its stderr is read): agnos's syscalls against the
# fake kernel, the .tcyr natively and on cxvm, what the child wrote just before it exited (Linux, agnos,
# wine), and eight mutants (SIGPIPE, the exit, the deadlock, PATH, the last read on each of the three).
_chk_gate "$ROOT/tests/gates/platform/exec_feed_contract.sh"

# 6.6.10 bite 13 — lib/regression_agnos.cyr's spawn / capture / deadline verbs run real children
# (they were constant stubs): pipes on fds 0/1/2 armed through #62, outputs DRAINED by one
# interleaved non-blocking pump (a write-all-then-read pump deadlocks: mode rgin), the source
# streamed, kill_tree(9) at the deadline, counted in the SHARED regression_deadline_kills;
# terminate_children over proclist#99. Fake kernel, stateful rg* modes; mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/platform/agnos_regression_spawn.sh"

# 6.6.10 bite 13 — lib/async_agnos.cyr: async_timeout forks the body (it ran INLINE and ignored
# `ms`), reads only a whole 8-byte result, and kills the child's tree at the deadline;
# async_run_process spawns from disk under a deadline; async_spawn_process is a serial task. Fake
# kernel as* modes (fork answered as the parent OR the child — one side per trace).
_chk_gate "$ROOT/tests/gates/platform/agnos_async_process.sh"

# 6.8.1 — lib/thread_agnos.cyr is concurrent on a kernel with threads (agnos 1.58.0, #117 - #120) and
# serial on an older one: the shared thread corpus on both, run by a ptrace kernel that makes real
# threads (tests/fixtures/agnos_threads_kernel.cyr) and holds the program to the kernel's contract.
_chk_gate "$ROOT/tests/gates/platform/agnos_threads.sh"

# 6.6.8 (bite 9) — `cyrius header` had NO gate. It matched only a column-0 `pub fn `, so a bare
# `fn` and `public fn` (the same token) never got a prototype, it ignored the file-scope
# `private` rule, and it read a fixed 64 KiB (every fn past the cut silently dropped, rc=0).
# Spellings, the private rule and a >64 KiB file; mutation-proven in the gate header.
# 6.7.11 — and the RETURN TYPE: a struct over 8 bytes and a dyn (cyr_val2 under #ifndef _WIN64,
# cyr_valN by value), a two-value return (x86_64 SysV only), sizes held to cycc's sizeof, refusals
# by name, a C caller linked.
_chk_gate "$ROOT/tests/gates/toolchain/header_spellings_and_size.sh"

# 6.6.8 (bite 10) — `cyrius vet` / `deny` (cyaudit) see exactly the compiler's includes: column 0,
# outside a string, the WHOLE file (a fixed 256 KB read hid a later include from both, rc 0), and
# a path judged by COMPONENT (`lib/../../x` was trusted by vet and passed deny). The compiler is
# the oracle for what an include is; mutation-proven in the header. 6.7.3 axis 7: an ATTRIBUTE
# line is code (PP_LEXST_AT), so its multi-line string no longer hides the next include from
# vet / deny; cyaudit's word list is held to LEXATTRWORD's (6.7.11: it includes src/frontend/lex/attr.cyr).
_chk_gate "$ROOT/tests/gates/toolchain/cyaudit_include_directives.sh"

# 6.6.8 (bite 10) — `cyrius api-surface` lists exactly what the COMPILER emits: the `#derive`
# families by name, arity (`_to_json` is `(ptr, sb)`) and visibility (a `private` file), plus
# `pub fn` and wrapped signatures. The oracle is the compiler's own emission, both ways (every
# listed fn is callable at its arity from another file; every omitted one is private).
_chk_gate "$ROOT/tests/gates/toolchain/api_surface_derive_matches_emitter.sh"

# 6.6.8 (bite 8) — every gate under tests/gates/ is registered EXACTLY ONCE and runs through
# `_chk_gate` or the driver; ten 6.6.6 gates were bare `sh` lines no selector could reach.
_chk_gate "$ROOT/tests/gates/toolchain/check_gate_census.sh"

# 6.6.9 (bite 1) — compile time is LINEAR in the global count: constants, enum members,
# deferred initializers and references at 10k vs 20k, as a ratio (limit 3.0x; the 6.6.8
# compiler read ~4x on every row — the var table had no name index, so each registration paid
# two full STREQ walks and every reference a reverse one).
_chk_gate "$ROOT/tests/gates/frontend/globals_scale_linear.sh"

# 6.6.19 (B0b) — string-literal interning is LINEAR in the literal count: LEX scanned the whole
# string pool for every new literal (3k 573 ms, 9k 4,983 ms; a 1.9 MB literal ahead of 3k small
# ones 11.4 s vs 0.92 s after them). Ratio rows (N vs 2N literals < 3.0x; blob before vs after
# < 2.0x) + semantic rows (sharing unchanged, B0a's repro, a #deprecated message wound back).
_chk_gate "$ROOT/tests/gates/frontend/string_intern_scale_linear.sh"

# 6.7.15 — the pointer-to-pointer pin intern is LINEAR in the distinct `**T` pointees: `_pp_intern` scanned every pin
# (6.7.14 raised the cap to 16383; 15360 pins 4.5 s). A ratio row (4096 vs 15360 pins < 6.0x; the scan read ~10x).
_chk_gate "$ROOT/tests/gates/frontend/double_pointer_pin_scale_linear.sh"

# 6.7.18 (optimize) — the hottest paths make the calls they should, COUNTED by the coverage mode (deterministic): the
# token and state accessors read their cells directly (6.7.17: 141 L64 calls per lexed token, a quarter of a
# self-compile's samples inside one-line accessors).
_chk_gate "$ROOT/tests/gates/frontend/hot_path_call_counts.sh"

# 6.6.10 (bite 2) — a TOP-LEVEL destructure grows the var table before storing its names:
# gi1+1/gi1+2 were written before SVCNT, past the 8192 band (aliasing var_sizes[0]/var_types[0]:
# a lost name, or g0 silently read 0) and at the grown 16384 cap into the next table. 8 rows,
# both caps.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_destructure_var_cap.sh"

# 6.6.20 (HEAP-02, the use-alias table overflow bug) — the `use mod.fn;` alias table refuses its 65th entry by name before
# any store: use_from / use_to abut, so the 65th alias re-bound alias #1 (a silent wrong call) and
# later ones walked the heap to gvar_cnt (SIGSEGV past ~5062). 5 rows: 64 resolves, 65/200/5100 refused.
_chk_gate "$ROOT/tests/gates/frontend/use_alias_table_cap.sh"

# 6.6.9 (bite 2) — a REACHABLE undefined call is refused on every backend whatever its shape:
# an aarch64 TAIL call (fixup type 4) used to build rc 0 and die SIGILL, and a reference from an
# unreachable fn that came first hid every later live call of the same fn (x86/aarch64/PE). The
# four aarch64/Mach-O forks now print the pre-pass "undefined function" warning like x86.
_chk_gate "$ROOT/tests/gates/diagnostics/undefined_tail_call_refused.sh"

# 6.6.9 (bite 2) — the "large static data" advisory prints on x86/x86-Mach-O/PE/aarch64/
# arm64-Mach-O/cx, not x86 ELF alone; silent for small statics and for cx's own alloc heap.
_chk_gate "$ROOT/tests/gates/diagnostics/large_static_data_every_backend.sh"
# 6.7.17 — the compiler's own build prints no "large static data" advisory: every fork source
# through the x86 stage compiler, and each host's self-host shape (PE, both Mach-O, aarch64);
# the TS front end's 64 KB scratch stack is alloc()'d on first use. A 160 KB control still warns.
_chk_gate "$ROOT/tests/gates/diagnostics/self_compile_no_large_static_advisory.sh"
_chk_gate "$ROOT/tests/gates/diagnostics/tls_sigil_include_warning_free.sh"

# 6.6.9 (bite 3) — a "requires lib/<x>.cyr" / "async is gated" error EXITS 1 on every backend:
# aarch64 (7 f64 polyfills, slice, await, async fn) and cx (slice, await, async fn) used to
# SIGSEGV (rc 139) right after the diagnostic, decoding the -1 fn index as a var fixup.
_chk_gate "$ROOT/tests/gates/diagnostics/missing_helper_error_exits_1.sh"

# 6.6.13 (M2) — `var a: T[N]` is sized by its element (tests/tcyr/crossos/typed_array_elem_size.tcyr
# runs the sizes on every host). This pins the compile-time half: a non-integer element's subscript
# is refused (the decl-zone `i8v16[4]` one compiled), an unknown or later-declared element type is
# refused by name, N * sizeof(T) cannot wrap, and bool / enum / cstring / a generic fn's own T[N]
# (default and CYRIUS_MONOMORPH=0) keep compiling.
_chk_gate "$ROOT/tests/gates/diagnostics/typed_array_elem_refusals.sh"

# 6.6.16 (C8) — one type-name resolver (tests/tcyr/frontend/type_name_resolver.tcyr runs the
# sizes): a name that is no type, or a prefix misspelling (`i8x`), is refused by name at every
# annotation site, sizeof and #assert sizeof — once, no cascade, no binary — and every name of the
# vocabulary still compiles where it is taken (a Str param by name, enums, type parameters).
_chk_gate "$ROOT/tests/gates/diagnostics/type_name_refused.sh"

# 6.6.17 (a5) — `var a, b = f();` where f provably returns ONE value (pass 1 records it, so a
# forward call is judged too) is refused naming f, at fn scope and in both top-level zones; the
# declaration zone gets the whole destructure contract. Pair-carrying callees still destructure.
_chk_gate "$ROOT/tests/gates/diagnostics/destructure_one_value_refused.sh"

# 6.6.16 (C1) — a global array initializer `var X: T[N] = { .. }` is N elements of T, baked into the
# image (tests/tcyr/crossos/global_array_initializer.tcyr runs the values on every host). These pin:
# the shapes it refuses by name (count, range, a non-constant, an element type no list fills, a list
# inside a top-level block); that a `kernel;` build (x86 and EFI) carries the bytes in its image
# with no store behind the program; and that cx bakes the same bytes into the .cyx var data that
# cxvm copies into the guest, and they hash equal to the host image's (and aarch64's under qemu).
_chk_gate "$ROOT/tests/gates/frontend/array_initializer_refusals.sh"
_chk_gate "$ROOT/tests/gates/platform/kmode_array_initializer_baked.sh"
_chk_gate "$ROOT/tests/gates/codegen/cx_array_initializer.sh"

# 6.6.16 (C6) — in an x86 `kernel;` build a global initializer that names an enum holds its value
# from the first instruction: a scalar that folds and an all-constant struct literal are baked into
# the image (run under CYRIUS_ELF64_KERNEL=1, image-scanned for the default kernel build and EFI),
# and what the late replay still runs is named once per declaration — true only there (no warning
# in a host build, an aarch64 kernel build, or an EFI build with efi_main).
_chk_gate "$ROOT/tests/gates/platform/kmode_enum_initializer_baked.sh"

# 6.7.19 — memset / memcpy / memmove move 8-byte chunks, every store 8-aligned: an aarch64 `kernel;`
# image runs them with the MMU off (Device-nGnRnE, where an unaligned access faults) — memset at
# every dst offset, co-aligned copies, and copies whose src and dst differ mod 8 (aligned loads
# merged by shifts) — booted under qemu-system-aarch64 (exit 77 without it).
_chk_gate "$ROOT/tests/gates/platform/mem_chunks_bare_metal_aarch64.sh"

# 6.8.4 — `&f` in an aarch64 kernel image was 16 bytes below f (the instructions that set sp stand in front of the code),
# and a call through it ran the end of the fn before: the map and an image that is booted, plain and with --pie (exit 77
# without qemu-system-aarch64). 6.8.6 — sp starts at a multiple of 16, which a processor asks for and QEMU does not,
# and at a base in the upper half sp and each address in the code are there.
_chk_gate "$ROOT/tests/gates/platform/aarch64_kernel_fn_address.sh"

# 6.8.6 — a kernel linked in the upper half, or with its heap there, calls its fns and its closures through values: one
# program booted on x86_64, aarch64 and riscv64 behind a loader of the gate's own, with the memory it was loaded in mapped
# at no other address, plain, with CYRIUS_DCE=1 and with --pie. The top bit marks a closure and is set in each address there
# (exit 77, by name, without one of the three qemu-system emulators). A program keeps the mark it had.
_chk_gate "$ROOT/tests/gates/platform/kernel_upper_half_boots.sh"

# 6.8.4 — the same program (tests/fixtures/mem_chunks_kernel.cyr) in a riscv64 kernel image under qemu-system-riscv64:
# the bytes are right at every offset (exit 77 without it). QEMU's riscv64 faults on no unaligned word; aarch64's does.
_chk_gate "$ROOT/tests/gates/platform/mem_chunks_bare_metal_riscv64.sh"

# 6.8.4 — a riscv64 kernel image boots under QEMU's own firmware, as an ELF and as the image alone, and from a loader that
# leaves junk in the registers and behind the image: the entry (stack, .bss, tp, FPU, trap vector), the firmware's
# console and reset, a trap taken and returned with `sret`, a syscall as a trap that a handler answers, and what stops
# the core (an exit, the end, a trap with no handler) (exit 77 without qemu-system-riscv64).
_chk_gate "$ROOT/tests/gates/platform/riscv64_kernel_boots.sh"

# 6.6.13 (M3) — inside a closure, copying a captured struct copies its bytes
# (tests/tcyr/crossos/closure_capture_struct_copy.tcyr runs the copies on every host). This pins
# the compile-time half: a captured struct or vector of ANOTHER type is refused by name in the field
# store, struct literal, assignment and declaration, as the local form is, and emits no binary.
_chk_gate "$ROOT/tests/gates/diagnostics/closure_capture_struct_copy_mismatch.sh"

# 6.7.11 (issues/archived/2026-10-08-struct-operator-results.md #6) — a write to a captured NAME in a closure (`x += d`,
# `x = x + d`, a for init or step, `a, x = f()`) is refused naming the capture, not "undefined variable 'x'";
# a name declared nowhere stays undefined, a captured struct's field and a read still build.
_chk_gate "$ROOT/tests/gates/diagnostics/closure_capture_name_write_named.sh"

# 6.6.9 (bite 3) — `return None();` (any nullary `: stack` variant) beside `return Some(v);` is
# a whole variant, not a dropped tag: no mixed-return warning. The dropped-tag shapes still warn.
_chk_gate "$ROOT/tests/gates/frontend/stack_enum_mixed_return_warning.sh"

# 6.6.16 (H2) — a closure's `return <: stack call>` belongs to the CLOSURE: the pair scans skip a
# closure body, so the enclosing fn is neither refused "bind both" nor warned. The filed hisab
# repro runs verbatim against the tree through a throwaway home; real mixed returns still warn.
_chk_gate "$ROOT/tests/gates/frontend/stack_enum_closure_return_scope.sh"

# 6.6.16 (H1) — fncall0..8 and callptr at TRUE TOP LEVEL dispatch an escaped capturing closure:
# a top-level indirect call opens its own micro-frame (it was never lowered there: SIGSEGV on
# x86/aarch64, 0xC0000005 on PE, 0 for every callee on cx; callptr was refused). The filed hisab
# repro and closure_escape_dispatch.tcyr's top-level section on x86, qemu (aarch64, riscv64), wine and cxvm.
_chk_gate "$ROOT/tests/gates/codegen/toplevel_indirect_call.sh"

# 6.6.16 (C5) — a named `fn` / `async fn` inside a fn body, closure, impl method or generic body
# is ONE named error ("fn 'inner' is defined inside fn 'outer'"), its tokens skipped so nothing
# cascades — it used to compile and crash (SIGILL / SIGSEGV). A fn in a top-level block still runs.
_chk_gate "$ROOT/tests/gates/diagnostics/nested_fn_refused.sh"

# 6.6.16 (C9) — `#deprecated("msg")` warns EXACTLY ONCE, on the call's own line, on every path:
# a call before the definition (pass 1 now records it), `&f`, `o.m()`, the struct receives,
# operator dispatch, the PE vector paths, a generic instance, an `#inline` / generic re-parse;
# a tail call is reported at 14:18, not the next token. Binaries identical without the attribute.
_chk_gate "$ROOT/tests/gates/diagnostics/deprecated_every_call_path.sh"

# 6.7.20 (D2 / D7, a3) — its twin for a `#deprecated` `var` / `const`: every read, write, `&X` and const-context use
# warns EXACTLY ONCE at the name's own line and column, on every compiler (folds and baked initializers included);
# the attribute never reaches the next fn (zone, after the first statement, pass 1's tail walk); `--strict` does not
# escalate it; binaries identical without it; the filed repro and the proposal's taar block through an include.
_chk_gate "$ROOT/tests/gates/diagnostics/deprecated_every_read_path.sh"

# 6.6.17 — C9's twin for `private`: a tail call's error names its own line, not the `}` after it;
# and `expected '}', got end of file` names <file>:line:col just past the last source byte (it
# had no file and a line past the end, and an included file's EOF showed a `#@file` marker).
_chk_gate "$ROOT/tests/gates/diagnostics/diag_location_eof_and_tail_private.sh"

# 6.6.17 — four false warnings on valid code, each with a row proving the warning still fires on
# a wrong shape: `undefined function` for a fn in a top-level block called earlier, and `assigning
# non-pointer to typed pointer` for a same-typed global, a `: Str` method and a `: Str` field.
_chk_gate "$ROOT/tests/gates/diagnostics/false_warnings_valid_shapes.sh"

# 6.6.17 — a fn attribute lands on the definition it precedes: not on a generic instance a
# top-level statement mints in between, and on an impl method (whose body refused every
# directive); #must_use and #pure's #io / #alloc checks reach the dot call `p.m(..)`.
_chk_gate "$ROOT/tests/gates/diagnostics/attribute_lands_on_its_item.sh"
# 6.7.14 — #pure's #io / #alloc check sees a callee defined LATER (pass 1 records the pair, as it
# records #deprecated): plain, tail and method calls, after a statement, in a block. Mutations in the header.
_chk_gate "$ROOT/tests/gates/frontend/pure_effect_later_callee.sh"
# 6.7.14 — `#inline` on an `async fn` is warned (its body runs through its Future; nothing names
# `f$impl`), by name, once; the binary is unchanged. Mutation in the header.
_chk_gate "$ROOT/tests/gates/frontend/inline_async_warned.sh"
# 6.7.14 — a call-site diagnostic names its callee as the source spells it: a method `S.ri` (it printed the
# mangled `S_ri`), a generic call `g<i32>` (`g$i32`); a method form's arity counts as written, without `self`.
_chk_gate "$ROOT/tests/gates/frontend/call_site_callee_spelling.sh"

# 6.7.14 — every token number the lexer emits has a name: 24 operator / literal tokens (`<=`, `&&`,
# `+%`, `...`, `?`, `@unsafe`, a float literal, ..) said "got unknown". The issue's derivation over
# the lexer and the three TOKNAME tables, and its 25-row loop. Mutation in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/tokname_every_emitted_token.sh"
# 6.7.14 — a `struct` / `enum` / `union` / `trait` / `impl` / `mod` / `use` / `pub` declaration after the first
# top-level statement is ONE error naming the rule and the statement's line (D13 (a)), an include of a file declaring
# one at the include's line; an `async fn` there is a function (D14 (a)). Mutation in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/decl_after_statement_named.sh"
# 6.7.17 — every diagnostic byte the parser and the emitters write goes through `_ew` (util.cyr), the writer a muted
# read of a never-parsed body relies on: no raw `syscall(SYS_WRITE, 2, ..)` in the files a parse reaches. Mutation in
# the header.
_chk_gate "$ROOT/tests/gates/diagnostics/diagnostic_writer_census.sh"
# 6.7.18 — every compiler source file a compiled message of cycc names exists: the #derive field cap still said
# "raise in lex_pp.cyr" after the frontend moves. The gate builds cycc from the tree. Measured RED on the parent.
_chk_gate "$ROOT/tests/gates/diagnostics/compiled_messages_name_live_files.sh"
# 6.7.16 — a refusal made in sync (a subscript or `*p` refusal whose statement parses on to its `;`) clears only its
# latch: the NEXT statement is parsed and its own error reported (`y = pa[0]; y = zz9;` lost zz9's). x86_64,
# aarch64, cx, PE and Mach-O. Mutation in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/in_sync_refusal_next_statement.sh"
# 6.7.17 — a statement missing its `;` is one error and what follows is parsed: the next fn is not "inside" the last,
# the next statement's own error is reported, a zone `var` entry ends where its `;` is missing (issues/archived/2026-10-21-
# statement-missing-semicolon-loses-what-follows.md). x86_64, PE, aarch64, cx. Mutation in the header.
_chk_gate "$ROOT/tests/gates/diagnostics/missing_semicolon_recovers.sh"
# 6.7.17 — a builtin's or an identifier intrinsic's malformed call (`var y = load8;`, `store8(p;`, `iv_add(p, p;`) is
# one error: its arm's `(` / `,` / `)` checks never step a `;` or `}`, so the block still closes and the next fn's
# own error is reported (it was "fn 'g' is defined inside fn 'main'"). Every builtin, four shapes, x86_64 /
# aarch64 / cx / PE; and a bare name as a statement (`p;`): one "expected '='", the next statement its own. Mutation in
# the header.
_chk_gate "$ROOT/tests/gates/diagnostics/builtin_call_malformed_keeps_block.sh"

# 6.6.16 (C10) — cycc's `lib/...` include fallback reads CYRIUS_HOME's store slot, else HOME's,
# from the WHOLE environment: both orders, empty = unset, no fall-through to HOME, past 4 KB / 8 KB
# and across read boundaries, the 1984-B bound never truncated — x86, aarch64, cx, the PE cross and
# the native aarch64 fork under qemu, all built from the tree. The selection is the compile's own
# reachable-undefined refusal, so nothing has to run.
_chk_gate "$ROOT/tests/gates/toolchain/include_fallback_cyrius_home.sh"

# 6.8.5 — the same on Windows and macOS: outside a project a program finds the installed library (through 6.8.4 `cyrius run
# hello.cyr` in a directory of its own stopped there with "cannot open include file: lib/string.cyr"). cycc.exe and cycc_cx.exe
# under wine, every row of the home's rule and nothing from the drive's root; the Windows CLI's hint; the macOS compilers read;
# agnos has none; the hardware legs and the install checks run the README's program.
_chk_gate "$ROOT/tests/gates/toolchain/include_fallback_every_host.sh"

# 6.6.17 — the CLI picks its home by cycc's rule (first duplicate wins, empty = unset, the whole
# environment read): `cyrius which` and an include-fallback probe agree on every row; a 600+ B
# CYRIUS_HOME is read by cyrius.exe under wine (SKIP by name without wine).
_chk_gate "$ROOT/tests/gates/toolchain/cli_home_matches_cycc.sh"

# 6.6.9 (bite 3) — a second struct/union with a different layout (the first silently won) and
# an enum constant over a zero/computed global of the same name are warned, not silent.
_chk_gate "$ROOT/tests/gates/frontend/redefinition_layout_and_enum_over_var.sh"

# 6.6.9 (bite 4) — x86 f64_sin / f64_cos (ELF, PE, x86 Mach-O) call lib/math.cyr's fdlibm polyfill,
# not x87 fsin / fcos (66-bit π: sin(π) 1.6e11 ulp off, |x| >= 2^63 returned unchanged).
_chk_gate "$ROOT/tests/gates/codegen/x86_trig_calls_polyfill.sh"

# 6.6.9 (bite 5) — O_NOFOLLOW / O_DIRECTORY / O_CREAT|O_EXCL mean on PE what they mean on Linux
# (CreateFileW resolved a final reparse point for EVERY disposition: O_EXCL over a dangling link
# created its target, O_NOFOLLOW|O_TRUNC truncated a link's target, O_DIRECTORY opened files).
# 6.6.11 (B06, I1+I2) — and a path is used under ITS OWN NAME: the seven narrow-path reroutes
# widened one BYTE per WCHAR and cut at 260 units (a 288-byte O_CREAT open wrote the file at its
# 260-unit prefix; café.txt failed). Axis 2b pins the one shared MultiByteToWideChar(CP_UTF8,
# MB_ERR_INVALID_CHARS) + GetFullPathNameW `\\?\` sequence and its page probe per call site; axis 4
# runs tests/tcyr/crossos/pe_path_utf8_long.tcyr natively (POSIX oracle) and under wine (UTF-8
# locale). Whole-gate SKIP is exit 77. Runtime ~12 s with wine.
_chk_gate "$ROOT/tests/gates/platform/pe_open_posix_semantics.sh"
# 6.6.9 (bite 5) — agnos file_create_exclusive is one atomic AO_EXCL create (was a file_exists
# pre-check + plain create), a refusal classified -EEXIST by lstat#102.
_chk_gate "$ROOT/tests/gates/platform/agnos_create_exclusive_atomic.sh"

# 6.6.9 (bite 8) — the Windows CLI: `_file_size` is open + lseek, not a raw stat (-38 on PE, so
# distlib's verify was inert and `distlib --check` always STALE), and cyrius.exe finds the tools
# in its own bin/ (GetModuleFileNameW, not a '/'-only argv(0) scan). Wine axes SKIP without wine.
_chk_gate "$ROOT/tests/gates/toolchain/cli_pe_file_size_and_sibling_tools.sh"

# 6.6.11 (B09: J4/J6) — a CLI child inherits the WHOLE environment. `load_environ` read
# /proc/self/environ into a fixed 8 KB buffer (every variable past it dropped in every child) and,
# on macOS, left `_envp` EMPTY. Linux/aarch64 axis here; the macOS half is the ecb/ach row in
# cross-os-selfhost.sh. Exit 77 with no /proc/self/environ or no compiler.
_chk_gate "$ROOT/tests/gates/toolchain/cli_child_env_complete.sh"
# 6.7.20 (refactor cbt-env-one-reader) — the CLI reads its environment ONCE, whole, and finds every
# variable it honours wherever it sits: five readers with 32 / 64 KiB caps lost a
# CYRIUS_TEST_TIMEOUT, TMPDIR or CYRIUS_NO_WARN_SHADOW_LIB behind a 40 KB variable; the first of
# duplicate entries wins. Exit 77 with no /proc/self/environ or no compiler.
_chk_gate "$ROOT/tests/gates/toolchain/cli_env_one_reader.sh"
# 6.7.20 (refactor cbt-capacity-argv-spawn) — `cyrius capacity` execs the compiler by its path with
# CYRIUS_STATS=1 injected first (`_cc_child_envp`); its `/bin/sh -c "CYRIUS_STATS=1 <cc>"` split a
# home with a space in it ("compile failed — no capacity numbers"). Wine row W1 SKIPs without wine.
# 6.8.6: with CYRIUS_DCE=1 the meter and the warning of a nearly full table count the whole program too, for they run
# before FIXUP in each native driver; a program refused after the meter is still rc 1. And capacity does not pass on the
# compiler's advice to set CYRIUS_DCE=1.
_chk_gate "$ROOT/tests/gates/toolchain/capacity_spawn_argv.sh"
# 6.6.12 (B10: S-B1) — cbt `_macho_fill_environ` returns <= cap - 1 and keeps only WHOLE entries.
# Its per-entry NUL was stored unconditionally, so a macOS environment larger than the buffer
# returned pos > cap and every caller's `store8(eb + en, 0)` landed past its allocation. The
# macOS-only fn is extracted into an x86 logic probe (40 x 25-byte entries, cap 64, canary);
# the ecb/ach half was verified by hand and is in the CHANGELOG. Exit 77 with no compiler.
_chk_gate "$ROOT/tests/gates/toolchain/macho_fill_environ_bounded.sh"
# 6.6.11 (B09: I3) — cyrius.exe honours CYRIUS_RESOLVED=1 and runs a pinned versions/<pin>/bin/
# cyrius.exe as a child (sys_execve is a -38 stub on PE), propagating its exit code. Wine; 77 without.
_chk_gate "$ROOT/tests/gates/toolchain/cli_pe_pinned_redirect.sh"
# 6.7.16 — `cyrius sign-efi` reaches the shipped helper on Windows: cyrius.exe runs cyrsign-efi.exe
# as a child (`sys_execve` is a -38 stub on PE) and exits with its code; every target names a missing
# helper (`.exe` on Windows) and the real source, and a failed POSIX execve its errno. Linux rows
# always; wine rows W1-W4 (named SKIP without wine). The static half is cbt_fork_sites_have_pe_arm
# axis 7; the hardware half the cass leg.
_chk_gate "$ROOT/tests/gates/platform/win_cli_sign_efi_spawns.sh"
# 6.7.16 (6.7.16's D84) — the Windows tarball's cyriusly.exe refuses install / update / setup /
# uninstall / cmdtools / use --global by name (rc 1, nothing on stdout, the store unchanged — no
# *.cyrtmp* link) and list / version / use <v> / --help / --version work; axis S: every `_cmd_*`
# fn reaching /bin/sh or a link switch has the Windows refusal first. Wine axes are a named SKIP
# without wine; the cass leg runs them on hardware.
_chk_gate "$ROOT/tests/gates/platform/win_cyriusly_posix_verbs_refused.sh"
# 6.6.20 (the package-pin path bug) — a `[package].cyrius` pin that is not a version's shape (a leading digit, then
# [0-9A-Za-z._-], no `..`) is refused by name at the one reader: a traversal pin made the redirect
# execve a repo-shipped payload/bin/cyrius on every verb, and lib sync / deps / distlib / the lock /
# --version / --print-config used it under CYRIUS_RESOLVED=1. The PE axis runs under wine (named
# SKIP without it; cass runs it on hardware).
_chk_gate "$ROOT/tests/gates/toolchain/manifest_pin_shape_refused.sh"
# 6.7.22 (the user's f4) — an [embed] NAME is compared with the names the compiler registers: below `mod net;` the key
# `blob` builds and `net_blob` is refused (it built, and the source's fn replaced the accessor), and so is a name the
# compiler makes, a method's, a trait default's or a #derive's.
_chk_gate "$ROOT/tests/gates/toolchain/embed_registered_names.sh"
# 6.6.20 (SEC-04, the file-include manifest read bug) — `[package] version = "${file:PATH}"` is read by the [embed] rules
# (_proj_path_bad + the link-free _proj_read): `../x`, an absolute path, a committed `VERSION ->
# ../x` link, `.git/config`, a hard link, a FIFO (it HUNG the build) and a file past 511 bytes are
# refused by name, and a value holding a control byte (a two-line file, a literal `\n`) is refused
# — it is written after `#@pkgver`, where a line break started a new SOURCE line. The ./VERSION
# fallback (`_project_version`: distlib's stamp, `cyrius package`) reads through the same checks.
_chk_gate "$ROOT/tests/gates/toolchain/pkgver_file_interp_confined.sh"
# 6.6.20 (SEC-02, the build-output quoting bug) — a manifest [build] output is confined to the project (it reached
# /bin/sh unquoted on macOS and was cmd.exe's redirect target on Windows); codesign runs by argv.
_chk_gate "$ROOT/tests/gates/toolchain/build_output_confined.sh"
# 6.6.20 (RS-04) — cyriusly's version operand is a version (a leading digit, [0-9A-Za-z.-], no
# `..`) in BOTH peers (programs/cyriusly.cyr and scripts/cyriusly): `uninstall ../versions`
# deleted the whole store, the active version included, and `install` spliced the operand into a
# /bin/sh -c line. A fake curl on PATH; nothing reaches the network.
# 6.7.3 (the cyriusly cmdtools CWD-script bug) — the compiled `cyriusly cmdtools` ran the CURRENT directory's scripts/cyriusly
# (any checkout's script, with the user's privileges); it runs <home>/versions/<current>/scripts/
# cyriusly only, refusing by name otherwise, and every store writer ships that twin (axes 7, 9:
# install.sh's tarball and refresh-only paths run hermetically, in throwaway homes).
_chk_gate "$ROOT/tests/gates/toolchain/cyriusly_version_operand_refused.sh"
# 6.7.12 — the compiled `cyriusly setup` refuses by name without build/cycc (bootstrap.sh builds no
# cycc: it ran 15 compiles against the missing compiler and left 15 zero-byte tools), builds no
# cross_bins (its `cc5_` loop never matched; install.sh owns them), and installs the default build
# whatever compile-mode switch the shell holds (an inherited CYRIUS_BOUNDS=1 installed a bounds
# cyrfmt). A git-archive copy, throwaway HOME / CYRIUS_HOME.
# 6.8.4: on a machine that cannot start the seed, both setups and bootstrap.sh refuse in one line and build nothing.
_chk_gate "$ROOT/tests/gates/toolchain/cyriusly_setup_bootstrap_and_env.sh"
# 6.7.12 — `cyrius package` refuses a missing [build] entry by name (rc 1, `error: no such file:
# <entry>`, no build/ created): it skipped the compile, printed `package ready: build/<out>` and
# exited 0 with no artifact. A real entry builds byte-identical to `cyrius build`.
_chk_gate "$ROOT/tests/gates/toolchain/package_missing_entry.sh"
# 6.7.12 — cyrius_type_audit counts a generic fn (`fn g<T>(..)`): it required `(` right after the
# name, so a public generic fn was missing from the counts and the unannotated list. The filed
# repro (2/2) and the shapes (bounded, nested-generic parameter, blanks around `<..>`).
_chk_gate "$ROOT/tests/gates/toolchain/type_audit_generic_fns.sh"
# 6.7.12 (D22) — cyrius api-surface writes a variadic fn as `name/MIN-` (va/1-, zv/0-): the `...`
# tail counted as a parameter (va/2, zv/1), so a variadic fn read as a fixed one of that count.
_chk_gate "$ROOT/tests/gates/toolchain/api_surface_variadic_arity.sh"
# 6.7.21 — what cyrdoc reads as a fn's doc: the whole contiguous `#` block directly above it (a26: a
# multi-line doc rendered as its last line), stopping at a blank, code, attribute or directive line or a
# banner; a preprocessor directive line (`#endif`, `#ifndef X`) is no doc comment and, between the doc
# and the fn, is stepped over as an attribute line is. --check counts as before, except that a directive line
# alone no longer documents a fn (gate row D1). Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/toolchain/cyrdoc_doc_block.sh"
# 6.7.12 (D20) — ONE emit target per run: two of --aarch64 / --win / --agnos / --target=<v> are refused
# by name before anything resolves or compiles (`--win --aarch64` built the aarch64 ELF at rc 0,
# `--aarch64 --target=js` an aarch64 ELF named .js after reading stdin); a pair that names one target builds as the
# --target alone: `--aarch64 --target=aarch64-bare-metal-elf` here, and since 6.8.4 `--riscv64` with either riscv64
# bare-metal target (cli_riscv64_target.sh K3); each single unchanged. 6.8.4: the line that
# says where a kernel image is entered is the file's own, whatever set the load base.
_chk_gate "$ROOT/tests/gates/toolchain/target_selectors_exclusive.sh"
# 6.8.2 — the target that is named is the one a verb compiles for and runs, or the verb refuses it by name: `--target=cx`
# and `--target=js` were read by `build` alone, so `cyrius run --target=cx a.cyr` ran an x86_64 program and
# `cyrius check --target=cx` gave cycc's verdict. Every verb over every row of the CLI's own target table.
_chk_gate "$ROOT/tests/gates/toolchain/cli_target_is_used_or_refused.sh"
# 6.8.2 — `cyrius --riscv64` on x86_64 Linux: build, run, test and the other verbs write and run riscv64 programs, a dep's
# `target = "riscv64"` is read (an x86_64 dep was taken for every architecture but aarch64), and a missing compiler or
# qemu is named: `cyrius run --aarch64` without qemu exited 127 and printed nothing. 6.8.4: --target=riscv64-bare-metal-elf
# and -bin, a kernel image as an ELF and alone.
_chk_gate "$ROOT/tests/gates/toolchain/cli_riscv64_target.sh"
# 6.8.2 — a cx guest has a command line and a stdin of its own (`cxvm p.cyx a b`, `cyrius run p.cyx a b`): cxvm read the
# program from its stdin and nothing else, so a guest had neither and the CLI refused a .cyx's arguments.
_chk_gate "$ROOT/tests/gates/toolchain/cx_guest_command_line.sh"
# 6.7.12 — `cyrius deps` names each lib/ file it did not vendor (a leaf dropped from [deps] stdlib, a
# dropped dep's module): they stayed vendored and locked and nothing said so. Notice only — lib/ and
# cyrius.lock unchanged; silent for a `lib sync --full` lib/ and under -q. 6.7.20: a lock written after a
# resolve keeps such a file's row (an edit to it stays an edit for --verify / --locked; --relock accepts).
_chk_gate "$ROOT/tests/gates/toolchain/deps_out_of_closure_named.sh"
# 6.7.20 — a [features] entry listing its own name (`ranga = ["ranga", "mabda"]`) turns on the optional
# dep of that name: the walk read the self-member as a cycle and dropped it, rc 0, no message. A
# [groups] entry listing its own name is the stdlib leaf of that name when one exists (`fmt = ["fmt",
# "string"]` vendors fmt; D15) and a cycle when none does (`std = ["std", "fmt"]`, as 6.7.19). Other
# cycles still end.
_chk_gate "$ROOT/tests/gates/toolchain/deps_feature_names_own_dep.sh"
# 6.7.12 — the 6.7.6 review's CLI leftovers: `_abs_path(".")` is the cwd (no `/./` in joined paths),
# the deps summary counts every refused section (the exit status alone is clamped), and
# `lib sync --dry-run` prints paths, not pointers.
_chk_gate "$ROOT/tests/gates/toolchain/cli_path_reporting_leftovers.sh"
# 6.7.12 — distlib's sidecar verify credits a named dep with the include CLOSURE of its sidecar
# leaves (tagged → boxed), not only the listed ones: a pure module published `boxed`. 6.7.13 — and
# a fold `cyrius deps` kept over a named dep's thin profile (6.6.11 S2) is that dep's need too.
_chk_gate "$ROOT/tests/gates/toolchain/distlib_named_dep_transitive.sh"
# 6.7.14 — distlib's sidecar verify and bundle self-check read the PINNED stdlib (versions/<pin>/lib)
# through the compiler's lib/ overlay, not the CLI's own version slot; ./lib and an overlay the run
# set (--locked, no vendored lib/) still win.
_chk_gate "$ROOT/tests/gates/toolchain/distlib_reads_pinned_stdlib.sh"
# 6.7.12 (D10) — `cyrius deps --verify` / `--locked` on a CRLF checkout of a committed lib/ (git
# core.autocrlf) still FAIL — cyrius.lock proves the exact bytes — but a file whose bytes with CRLF
# read as LF hash to the locked value is named `CRLF checkout: add \`lib/** -text\` to .gitattributes`
# (it was a bare `hash mismatch`, and --locked said "run `cyrius deps`", which re-locks the CRLF
# bytes); `cyrius init` / `port` ship that .gitattributes. Wine leg named SKIP without wine.
_chk_gate "$ROOT/tests/gates/toolchain/deps_verify_crlf_checkout.sh"
# 6.7.12 (D5) — the toolchain-pin drift check (warn; fail under CYRIUS_STRICT_PIN / --strict-pin) runs
# in EVERY host's compiler: it was `#ifdef CYRIUS_TARGET_LINUX`, so cycc.exe and both Mach-O compilers
# built a drifted pin silently, rc 0. The Linux rows unchanged; the PE / Mach-O compilers carry and
# call it; cycc.exe and cyrius.exe under wine (named SKIP without wine).
_chk_gate "$ROOT/tests/gates/toolchain/strict_pin_every_host.sh"
# 6.6.20 (SEC-07, CYRIUS-2026-0035) — with a trusted verifier present, a release at or above the first
# signed release (6.2.31) whose SHA256SUMS / .sig cannot be fetched is REFUSED by name in
# install.sh, ci.sh and install.ps1: the TOFU signed-since floor only guarded versions at/above the
# highest one verified locally, so a tampered 6.6.15 (or anything, with no floor file, or an
# attacker-chosen pre-signing "latest") installed and went active; `cyriusly install <v>` ran <v>'s
# own pre-SEC-07 installer, so it still did. A stub curl and verifier; no network. install.ps1's
# functional half runs on cass; here it is static.
_chk_gate "$ROOT/tests/gates/toolchain/install_signature_required.sh"
# 6.7.7 — every install path ships the cyrius-init templates to versions/<v>/programs, where the
# installed cyrius-init resolves them: install.sh's source-bootstrap path copied bin/ and lib/ only,
# so `cyrius init` / `cyrius port` had no templates after a source install. install.sh's tarball,
# refresh-only and source-bootstrap paths and scripts/ci.sh run hermetically (stub curl / git,
# throwaway homes); install.ps1 is static. 6.8.2: install.sh's closing list names what it installed.
_chk_gate "$ROOT/tests/gates/toolchain/install_paths_ship_init_templates.sh"
# 6.7.20 — `cyrius port` keeps the project it ports: a file it has (CLAUDE.md, roadmap, state,
# guides, VERSION) is kept, its ci.yml / release.yml move to <old>/.github/workflows/, the manifest
# reads ${file:VERSION}, [test] stdlib carries bench, the stubs are documented (bench + audit rc 0,
# init's scaffolds too), the dry run names every move / create / skip, and a moved lock file the
# .gitignore ignores gets `!/<old>/<lock>` (git's matching, checked against git).
_chk_gate "$ROOT/tests/gates/toolchain/port_keeps_project_files.sh"
# 6.7.7 — scripts/ci.sh installs the x86_64-linux tarball release.yml actually packs (ONE top-level
# cyrius-<v>-x86_64-linux/ directory): it untarred that into $CYRIUS_HOME and linked
# versions/<v>/bin/*, a layout no release has had, so every real install failed "cycc not found"
# while the gates fed it a fabricated versions/<v>/ tarball. The gate builds its tarball by running
# release.yml's own package step; a stub curl serves it, throwaway homes, no network. 6.7.9: that
# step ships every [release] script, scripts/shims/ first (cyrius-repl.sh never shipped), and fails
# on one it cannot find. 6.8.2: the binaries are the ones release.yml's build step makes, its Verify
# step is run over them, and the installed release builds and runs a riscv64 program.
_chk_gate "$ROOT/tests/gates/toolchain/ci_installs_the_release_tarball.sh"
# 6.6.20 (CLN-13) — no stdlib include of cbt/cyrius.cyr brings in only dead code (lib/tagged.cyr
# did: 18 dead fns on every target). Static census over the include closure, self-tested.
_chk_gate "$ROOT/tests/gates/toolchain/cli_includes_all_used.sh"
# 6.6.11 (B10: K7) — `cyrius soak` says what a failed self-host step DID (signal, empty output,
# a real status) through `_raw_fail_describe`, never the raw `_self_host_step` return as an
# "exit". Exit 77 with no compiler or CLI.
_chk_gate "$ROOT/tests/gates/toolchain/cyrius_soak_describes_failures.sh"
# 6.8.8 — in a project that is no compiler's an iteration of `cyrius soak` is the project's tests, as `cyrius test` runs
# them. It took src/main.cyr for a compiler and failed. Exit 77 with no compiler.
_chk_gate "$ROOT/tests/gates/toolchain/soak_in_a_project.sh"
# 6.6.11 (B10: S2) — a named dep's THIN PROFILE of a package the consumer declares as a stdlib
# leaf (bote → libro → sigil-mldsa) is neither vendored nor auto-included; the fold is the
# package and the build succeeds on it alone. 6.8.5: in every order of the tables, and by the unit in the test scope.
# Exit 77 with no compiler, CLI or lib/sigil.cyr.
_chk_gate "$ROOT/tests/gates/toolchain/deps_stdlib_profile_not_vendored.sh"
# 6.6.11 (B10: K5/K8) — a distlib `.deps` sidecar is the UNION over every target, identical
# whichever host / target env runs it, with a named owner rule for target-partial symbols.
# Exit 77 with no compiler or CLI.
_chk_gate "$ROOT/tests/gates/toolchain/distlib_sidecar_host_independent.sh"

# 6.6.9 (bite 9) — a temp dir the CLI cannot write is named as that: the dep-cache check says
# "could NOT be verified" (reason 10) instead of calling a healthy cache tampered, the hasher
# names its capture, lint's pre-pass refuses instead of passing an unparsable file; an absolute
# $TMPDIR is the temp base. Namespace axes SKIP without unprivileged userns.
_chk_gate "$ROOT/tests/gates/toolchain/deps_cache_capture_failure_named.sh"

# 6.6.9 (bite 9) — cyrius.lock covers every .cyr `cyrius deps` leaves in lib/: a newly declared
# stdlib leaf is locked, a stdlib-only project gets its first lock (deps AND build), an empty
# lock is present-but-empty, and `deps --verify` fails a file with no lock line, by name.
_chk_gate "$ROOT/tests/gates/toolchain/deps_lock_new_leaf_locked.sh"

# 6.6.17 — `cyrius lib sync` is held to the 6.6.4 stdlib-leaf guard (a snapshot moved under an
# unchanged pin is refused by name, nothing written; `--relock` accepts) and re-locks only the
# rows it wrote: removed files' rows dropped, every other row kept, commit pins kept. At a moved
# pin no lock writer — the resolve (6.7.12, D19), the bare `deps --lock` and a scoped `lib sync`
# (6.7.13, D42) — stamps the new pin over lib/ files it did not write.
_chk_gate "$ROOT/tests/gates/toolchain/lib_sync_relocks.sh"
# 6.7.20 — `cyrius lib sync` and `cyrius update` read a [deps] stdlib list as `cyrius deps` does: a
# [groups] name, the built-in `std` and a group's own leaf (D15) expand (they were "not in the
# snapshot", rc 1, while deps resolved the same manifest). lib/ compared with a by-name control.
_chk_gate "$ROOT/tests/gates/toolchain/lib_sync_reads_groups.sh"

# 6.6.9 (bite 10, CYRIUS-2026-0009) — no cbt string literal names a shared /tmp/ path, and `cyrius self`
# stages both compilers in the private 0700 temp dir (the /bin/sh script at /tmp/cyr_*_$$ is
# gone), names a failed step, refuses a 0-byte compiler (the script scored it PASS), and leaves
# nothing behind; `_copy_binary` leaves no dst when it fails (the macOS stage leak).
_chk_gate "$ROOT/tests/gates/toolchain/cbt_no_shared_tmp_paths.sh"
# 6.7.18 (the verb / stage split of cbt/commands.cyr and cbt/deps.cyr) — every gate, script and workflow
# reads the CLI's source recursively: a flat `cbt/*.cyr` glob skips cbt/commands/ and cbt/deps/ in silence.
_chk_gate "$ROOT/tests/gates/toolchain/cbt_readers_recursive.sh"
# 6.6.20 (SEC-05, CYRIUS-2026-0034) — a crash-safe replace's sibling temp ("<path>.cyrtmp.<pid>.<ctr>",
# predictable) is created O_EXCL|O_NOFOLLOW: a link planted there redirected file_write_atomic /
# _aw_open's write into the file it named and was renamed over the path. cyrfmt --write and
# deps --lock skip planted names, refuse by name when 64 are taken; only _io_tmp_open builds it.
_chk_gate "$ROOT/tests/gates/toolchain/atomic_temp_exclusive.sh"
# 6.7.22 (a12) — a crash-safe replace whose fsync FAILS keeps the old file and answers the error; one
# the filesystem refuses still writes. file_write_atomic and cbt's _aw_commit dropped the answer: a
# flush that failed EIO was renamed over the good file at exit 0. So do `deps` (it deleted a vendored copy
# before writing it) and `lib sync` (it dropped each copy's answer). The flushes are scripted by ptrace.
_chk_gate "$ROOT/tests/gates/toolchain/flush_failure_keeps_file.sh"
# 6.7.15 (CYRIUS-2026-0036) — lib/regression.cyr's capture verbs wrote the child's output to a
# pid-predictable "/tmp/<prefix><pid>" opened O_CREAT|O_TRUNC: a planted link was followed. Each
# candidate is created O_EXCL|O_NOFOLLOW 0600 under $TMPDIR, a taken name is skipped, all 64 taken
# is refused by name; no lib/ literal names a /tmp path outside its allowlist.
_chk_gate "$ROOT/tests/gates/toolchain/regression_capture_exclusive.sh"

# 6.6.9 (bite 11) — a check-driver row that did not run its check (missing tool, host or
# fixture) prints SKIP and is tallied as a SKIP, never as a PASS; CYRIUS_CHECK_NO_SKIP=1 (what
# CI's delegated steps run under) makes every SKIP a FAIL. 86 rows used to score it as a pass.
# 6.8.2: and no shell gate ends in PASS over a leg it could not run; it names the leg and exits 77.
_chk_gate "$ROOT/tests/gates/toolchain/check_driver_skip_is_not_pass.sh"

# 6.6.9 (bite 11) — CI runs the check driver's rows (fmt, lint, object-init, linker,
# shared-dlopen, capacity) under CYRIUS_CHECK_NO_SKIP=1 instead of carrying hand-copied shell
# twins of them; no workflow run: line references tests/fixtures/; the .tcyr floor is written
# once (tests/tcyr/CORPUS_FLOOR); every CI self-host step uses cross-os-selfhost.sh's fork.
_chk_gate "$ROOT/tests/gates/toolchain/ci_steps_delegate_to_driver.sh"

# 6.6.17 (P1) — every cyrius.cyml key the ecosystem, the init templates and package-format.md
# use is declared in `cyrius help manifest` (read / held / dropped / info), and the guide's table
# says the same. The expected keys come from what consumers write, not from the vocabulary.
_chk_gate "$ROOT/tests/gates/toolchain/manifest_key_inventory.sh"

# 6.6.17 (P1) — every [build] / [package] / [sections] read goes through ONE reader that reads the
# WHOLE manifest (refused by name past 16 MiB) and parses values as TOML: a [build] past 64 KiB, a
# key after a multi-line array, literal / escaped strings, the CYML body, `cyrius package`.
_chk_gate "$ROOT/tests/gates/toolchain/manifest_one_reader.sh"

# 6.7.20 (a8) — a manifest that EXISTS and cannot be read (permission, a directory, a dangling
# symlink, a loop, EACCES on the project directory) is refused by name by every verb, under the pin
# redirect and CYRIUS_RESOLVED=1 alike; a dependency's manifest and a test.cyml too. Only ENOENT is
# "no manifest" (the absent controls are unchanged).
_chk_gate "$ROOT/tests/gates/toolchain/manifest_unreadable_refused.sh"

# 6.6.17 (P1) — `cyrius build --print-config` prints every value with its origin (argument >
# environment > manifest > default) and builds / resolves nothing; checked against verbatim
# consumer manifests, with the expected values parsed from the fixtures by awk.
_chk_gate "$ROOT/tests/gates/toolchain/build_print_config.sh"

# 6.6.17 (P1) — [build] dce / strict / defines resolve argument > environment > manifest > default
# at every rung, observed where they land (a stub cycc's argv + CYRIUS_DCE, the program's exit
# code); mistyped values refused; held target / dropped features / unknown keys warned by name.
# 6.8.6: `dce` is on by default and one key for every verb that compiles a program, one row a verb (capacity always off;
# distlib, publish, package, lint and lsp what the shell has), and --no-dce.
_chk_gate "$ROOT/tests/gates/toolchain/build_config_precedence.sh"

# 6.8.6 — `cyrius build --agnos` as a FAE file: the switch at each rung, the project's name and version in the head, the
# files as from the root, the refusals, and a build that is stopped.
_chk_gate "$ROOT/tests/gates/toolchain/build_agnos_fae.sh"

# 6.6.17 (P1) — on Windows the resolved dce / strict reach cycc.exe (CYRIUS_DCE in its
# environment, --strict on its command line): a PE stub compiler under a private wine prefix.
# 6.8.6: the program that run, test or fuzz starts next sees the shell's environment, not the compiler's; `capacity`
# hands cycc.exe CYRIUS_DCE=0. SKIP by name without wine.
_chk_gate "$ROOT/tests/gates/toolchain/build_config_windows_arm.sh"

# 6.6.20 (REFACTOR-10 / CBTB-10) — compile() hands the compiler its flags from ONE list
# (`_cc_flags`): the POSIX argv is built and sized from it, the PE command line joins it. The real
# helpers run for all 8 flag combinations (the old fixed argv[32] held 4 slots for 5 writers).
_chk_gate "$ROOT/tests/gates/toolchain/compile_flag_list.sh"

# 6.6.20 (CBTB-03) — a failed fork is a NAMED failure in every forking verb and in the LSP: under
# `ulimit -u 1` build keeps the old binary and leaves no temp (it used to print `OK (0 bytes)`, exit
# 0 and rename its empty write-probe over the binary), and `hooks install` no longer reports a hook
# it never installed. Derived half: every sys_fork in cbt/ + cyrius-lsp is checked and no
# sys_waitpid result is discarded. SKIP by name where the limit is not enforced (root).
_chk_gate "$ROOT/tests/gates/toolchain/cli_fork_failure_named.sh"

# 6.7.0 — `cyrius --help` lists every verb main() dispatches exactly once (sub-forms as their own
# lines), lists nothing main() does not dispatch, names the --version / --help / -h aliases, and
# puts every description on one column. The verb set is derived from main()'s streq(cmd, …) sites;
# a runtime probe of the built CLI is the second oracle. Six verbs had no line through 6.6.20.
_chk_gate "$ROOT/tests/gates/toolchain/help_lists_every_verb.sh"

# 6.6.17 (P1) — bare `cyrius test` runs [build] test (file / dir / list) first, then tests/, each
# file once; a missing target is a named failure; absent key = unchanged; an argument wins.
_chk_gate "$ROOT/tests/gates/toolchain/test_runs_build_test.sh"

# 6.6.17 (P1 m6) — manifest keys compare whole (`dev-stdlib` is not `stdlib`, `test-only` is not
# `test`) and [deps.NAME] path / git / tag / target are TOML strings: `'…'` reads, a bare value is
# refused by name, a quoted word in a comment inside an array is not an element.
_chk_gate "$ROOT/tests/gates/toolchain/toml_key_boundary_and_values.sh"

# 6.6.17 (P5-A) — `cyrius coverage` takes RUN programs as a TEXT corpus ([coverage] programs, or
# --programs which wins), `*` within one path segment, empty globs named, corpus programs not
# measured, and --per-entry names which entry references which fn. Execution coverage is --exec (below).
_chk_gate "$ROOT/tests/gates/toolchain/coverage_run_programs.sh"

# 6.7.10 (P5-B) — `cyrius coverage --exec[=<glob>]` / `[coverage] exec`: every .tcyr (as `cyrius test`
# runs it) and every exec program built with CYRIUS_COVERAGE=1 and run; a public fn counts once a
# run's dump records entering it (a path component, a `<source>` fn and a `$` suffix never count
# another fn). A failed run is named and fails the run after the report; the text mode is
# 6.7.9's stdout byte for byte; the Windows arm under wine puts the environment back before the program runs.
_chk_gate "$ROOT/tests/gates/toolchain/coverage_exec_cli.sh"
# 6.7.22 (test-suite pass E) — the executed count is by DECLARATION, file and line: a platform's file and
# an `#ifdef` arm this host did not compile stay unexecuted (by name they read as run: 450 of this
# repo's 6,602 lib/ fns), counted as twins with the host named; every spelling of a path is one file;
# the project's own dist/ bundle counts for its modules, a vendored one for nothing.
_chk_gate "$ROOT/tests/gates/toolchain/coverage_exec_by_declaration.sh"
# 6.7.22 (D-a14) — header, coverage, api-surface, cyrdoc, the type audit and the LSP name every fn of a
# file, wherever it stands on its line: each shape against the object's own symbol table. They read the
# one declaration a line opens with, so the second fn of a line had no prototype and was in no total.
_chk_gate "$ROOT/tests/gates/toolchain/declarations_read_by_every_tool.sh"

# 6.6.10 (bite 12) — the check driver runs only tools it BUILT from this tree in this run:
# all nine executables it runs come from its private run dir, planted build/ stubs and a
# ~/.cyrius/bin copy are ignored, and a tool that does not compile is a FAIL naming it.
_chk_gate "$ROOT/tests/gates/toolchain/check_driver_builds_its_tools.sh"
# 6.7.20 (cbt-ship-cli-dce) — the CLI ships DCE-compacted on every system (since 6.8.6; x86_64 Linux alone until 6.8.4) from
# every builder (install.sh `_tool_cc`, release.yml, the scripts/build-*-tarball.sh, both cyriusly setups, the check
# driver; pulsar is cbt_self_builds_scrub_env P3), and every verb runs in the compacted bytes as in the plain ones.
_chk_gate "$ROOT/tests/gates/toolchain/cli_ships_dce.sh"

# 6.6.16 (G1) — every gate runs from `/`: the --run-gate supervisor chdirs there before it
# starts a gate and refuses a relative script path, so a gate that does not cd to the root it
# derives from $0 is red on every run instead of green because check.sh ran from the root.
_chk_gate "$ROOT/tests/gates/toolchain/gates_run_from_foreign_cwd.sh"

# 6.7.16 — a gate reads THIS checkout (its build/, its throwaway CYRIUS_HOME, TMPDIR) and never
# another project's: no $HOME/Repos, /home/<user>/, CYRIUS_SIBLING_ROOT, $ROOT/.. or dirname
# "$ROOT" in a non-comment line of tests/gates, programs/checks or scripts/*.sh (the root
# variables derived per file), allowlist of zero; planted reads RED by rule, clean fixture
# spellings clean, every tracked file of the three roots scanned. The user, 2026-10-19:
# "LANGUAGES DO NOT GATE ON OTHER PROJECTS."
_chk_gate "$ROOT/tests/gates/toolchain/gates_read_only_the_tree.sh"

# 6.6.20 (RLM-01) — every `_regression_wait_deadline` in lib/regression.cyr and the check driver
# consumes its result before the status buffer is decoded: a deadline (0) or an unobserved child
# (-1, waitpid never wrote it) is never read as an exit code. Static, with a clean-fixture + per-rule
# mutant self-test; the runtime rows are tests/tcyr/platform/regression_wait_unobserved.tcyr.
_chk_gate "$ROOT/tests/gates/toolchain/regression_wait_status_checked.sh"

# 6.7.16 — lib/regression.cyr's fd shapes hold on every target: every open's flag argument is 0,
# 1 or the per-target O_* constants (577, Linux's O_WRONLY|O_CREAT|O_TRUNC, is
# O_WRONLY|O_ASYNC|O_CREAT on Darwin: a caller's out_path kept its old tail), and every fork child
# that puts the parent's out_fd onto 1 after its stdin redirect lifts it first
# (`_regression_lift_fd`; floor 3, the RED line names the verb). Static, with a fixture +
# per-shape mutant self-test and nine live mutants of the file itself; the runtime rows are
# tests/tcyr/crossos/regression_out_path_truncated.tcyr and regression_capture_stdin_closed.tcyr.
_chk_gate "$ROOT/tests/gates/toolchain/regression_child_fd_shapes.sh"

# 6.7.16 — a child the CLI, the check driver or a programs/ tool forks gets the std fds its
# redirects name with the parent's fd 0, 1 or 2 closed: every redirect goes through a same-fd
# guard (`_cbt_redirect`, `_regression_redirect`, a twin) and a parent-opened fd is lifted above 2
# first. Runtime rows: the filed `build --target=js … 1>&-` repro, native / cx builds, run x.cyx, the
# cx JIT build and the driver's output row with each std fd closed; a static census of cbt/ and
# programs/ (no unguarded sys_dup2 / sys_close pair; fixture, mutant and three live mutants).
_chk_gate "$ROOT/tests/gates/toolchain/cli_child_redirect_closed_std_fds.sh"

# 6.6.10 (bite 12) — the harness never stores through a refused allocation: test_scratch
# panics by name on x86, qemu-aarch64, wine and cxvm; bench_new returns 0; the regression verbs
# return -1 before any fork. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/memory/harness_alloc_refused.sh"

# 6.6.10 (bite 12) — every first-party `alloc(` result is zero-checked before its first use:
# a census against a SHRINK-ONLY allowlist (a new unchecked site fails, a fixed site fails
# until its allowlist line is deleted), with a self-tested detector and a mutation row.
_chk_gate "$ROOT/tests/gates/memory/stdlib_alloc_checked_census.sh"

# 6.6.20 (RLM-05) — every `&local` buffer handed to fmt_hex_buf / fmt_int_buf holds the
# callee's worst case (17 / 21 bytes): fmt_sprintf's %x scratch was [16] and its NUL landed
# on the neighbouring slot. A census (latent: no run-time probe sees it), with a self-tested
# detector, a floor and a mutation row.
_chk_gate "$ROOT/tests/gates/memory/fmt_buf_callers_sized.sh"

# 6.6.10 — gates added by bites that finished after lane T's registration pass, registered at
# integration (check_gate_census axis 1 found them unregistered on the merged tree):
# cx float unary ops run (bite 10); the dead-static hint on every backend (bite 10); integer
# literals >= 2^64 refused (bite 8); unknown/forward struct field types refused (bite 5); agnos
# proc_kill_tree refused by name (bite 11); cycc_cx reads its environment (bite 10); object mode
# refused where no emitter exists (bite 10); a PE-hosted ELF object (bite 10); the Job-object PE
# reroutes routed (bite 17); process errno constants on every target (bite 11).
_chk_gate "$ROOT/tests/gates/codegen/cx_float_unary_ops_run.sh"
_chk_gate "$ROOT/tests/gates/diagnostics/dead_static_hint_every_backend.sh"
_chk_gate "$ROOT/tests/gates/frontend/integer_literal_overflow_refused.sh"
_chk_gate "$ROOT/tests/gates/frontend/struct_field_type_unknown_refused.sh"
_chk_gate "$ROOT/tests/gates/frontend/impl_self_typed.sh"
_chk_gate "$ROOT/tests/gates/frontend/traits_checked.sh"
_chk_gate "$ROOT/tests/gates/frontend/generic_struct_field.sh"   # 6.7.1 (C3)
_chk_gate "$ROOT/tests/gates/frontend/trait_bounds_checked.sh"   # 6.7.1 (C3)
_chk_gate "$ROOT/tests/gates/frontend/bound_forward_chain_scale.sh"   # 6.7.15 (the memoised bound judgement; serial)
_chk_gate "$ROOT/tests/gates/frontend/generic_definitions_scale_linear.sh"   # 6.7.16 (a signature's type parameter scans nothing; serial)
_chk_gate "$ROOT/tests/gates/frontend/const_checked.sh"   # 6.7.2 (B1, C1)
_chk_gate "$ROOT/tests/gates/frontend/bool_checked.sh"    # 6.7.3 (B2)
_chk_gate "$ROOT/tests/gates/frontend/enum_const_not_lvalue.sh"   # 6.7.3 (repair lane)
_chk_gate "$ROOT/tests/gates/frontend/enum_member_separator.sh"   # 6.7.16 (D12): `enum E { A B }` is one error at B
_chk_gate "$ROOT/tests/gates/frontend/struct_field_separator.sh"   # 6.7.16 (D69): `struct P { a b }` is one error at b
_chk_gate "$ROOT/tests/gates/frontend/struct_duplicate_field.sh"   # 6.7.20 (D6): `struct D { x; x; }` warns, --strict refuses it
_chk_gate "$ROOT/tests/gates/frontend/if_expr_checked.sh"   # 6.7.4 (B3)
_chk_gate "$ROOT/tests/gates/frontend/loop_do_checked.sh"   # 6.7.5 (B5)
_chk_gate "$ROOT/tests/gates/frontend/default_named_args_checked.sh"   # 6.7.7 (B6); 6.7.11 SC rows (the source scanners)
_chk_gate "$ROOT/tests/gates/frontend/field_compound_checked.sh"   # 6.7.5 (B8)
_chk_gate "$ROOT/tests/gates/toolchain/cybs_lexer_drops_nothing.sh"   # 6.7.6 (Break 1 lane B)
_chk_gate "$ROOT/tests/gates/codegen/cx_backend_parity.sh"   # 6.7.6 (Break 1 lane F)
_chk_gate "$ROOT/tests/gates/memory/lib_buffers_sized_by_const.sh"   # 6.7.6 (Break 1 lane H)
_chk_gate "$ROOT/tests/gates/toolchain/test_absorbs_tests.sh"   # 6.7.6 (Break 1 lane G)
_chk_gate "$ROOT/tests/gates/frontend/silent_values_checked.sh"   # 6.7.6 (Break 1, lane D)
_chk_gate "$ROOT/tests/gates/codegen/struct_value_codegen.sh"   # 6.7.6 (Break 1, lane E)
_chk_gate "$ROOT/tests/gates/frontend/tuple_checked.sh"   # 6.7.7 (B4)
# 6.7.14 — a declaration-zone global's pointer annotation is replayed whole: `var P: **i64 = 0;` before the first
# statement was "expected '=', got identifier 'i64'" (the replay stepped one `*`), a refused `*( .. )` a second error.
_chk_gate "$ROOT/tests/gates/frontend/zone_pointer_annotation.sh"
# 6.7.14 — a named-field struct literal initialises a declaration-zone global (it was "undefined variable 'a'" before
# the first statement, the guide's Structs example included), baked in a kernel build like a positional one.
_chk_gate "$ROOT/tests/gates/frontend/zone_named_struct_literal.sh"
# 6.8.2 — a declaration-zone struct literal above the struct it names is the global it is below it: it was an 8-byte word
# the literal was stored past (the compiler crashed from three constant words on). Each program runs with the struct below
# and with it first, on the host, PE (wine), aarch64, riscv64 (qemu) and cx; both Macs compile.
_chk_gate "$ROOT/tests/gates/frontend/zone_literal_above_its_struct.sh"
# 6.7.14 — a declaration-zone global whose initializer folds to a constant runs nothing at startup (`var X = C;` was
# baked AND stored; `var R = INT_MIN % -1;` / an enum-named INT_MIN / -1 re-ran the division and trapped on x86_64
# and cx — the user's decision D11 (b)); the orderings keep their values on x86_64 / aarch64 / cx.
_chk_gate "$ROOT/tests/gates/frontend/const_init_bake_and_fold.sh"
# 6.7.13 (D3 (b)) — `&x.f`, the address of a struct field, is refused by name once (it failed to parse with no
# word of why: "expected ')', got '.'"), its steps consumed so the parse stays in step; `&E.V`, `&o`, `&o + 8` stay.
_chk_gate "$ROOT/tests/gates/frontend/address_of_field_refused.sh"
# 6.7.22 (D1) — an inline array field `w: T[N]`: a bad N, an element no subscript loads, the whole field as a value, a
# copy from another T[N], its address, a literal of the wrong length and a #derive, each refused by name, once.
_chk_gate "$ROOT/tests/gates/frontend/array_field_refused.sh"
# 6.7.22 (the user's f1) — `for x in a` over a fixed array is one error at the collection, with the counted loop to write:
# it compiled as a walk of a vec and crashed. (f2) A float subscript, `a[1.5]`, whose bits were the index, is one error at
# the index. (f3) A `mod` with no name, which did nothing, is one error, and the reference tools keep the names below it.
# (f5) A named struct literal may leave out a field of no size. Four compilers; what stays valid still gives its value.
# 6.7.23 (the user's D12, D13) — and over a slice, a struct, a Str, a float, a narrow integer or a constant.
_chk_gate "$ROOT/tests/gates/frontend/misread_forms_refused.sh"
# 6.7.23 (the user's D14) — a `match` arm `Rect(w, h) =>` called the constructor and never matched a box: one error at the
# arm, with the arm to write; a `: stack` enum's `None() =>` and a plain fn's call stay arms. Four compilers.
_chk_gate "$ROOT/tests/gates/frontend/variant_call_arm_refused.sh"
# 6.7.23 (the user's D19; `enum E: union { V(T); W(); }`) — what the inline enum refuses: a declaration with no payload, a
# bare member, several types in a variant, itself by value, one tag twice; a literal, a store to `.tag`, a tag given for a
# value, `?`. Each is one error at its token on four compilers; what stands beside it runs.
_chk_gate "$ROOT/tests/gates/frontend/inline_enum_refused.sh"
# 6.7.23 — `callptr(&f, .., s)` pushed the first word of a struct its callee takes by value, and crashed: a known callee's
# argument is now taken or refused as the direct call's, a callee held in a variable keeps the word with one warning at
# the argument, and fncallN's count is judged of its own call when another is nested in it. Four compilers.
_chk_gate "$ROOT/tests/gates/frontend/indirect_call_args_checked.sh"
# 6.7.8 (C2-1b) — a slice read `s[i]` is a whole value as a left operand: a constant index armed the
# constant folder (`return s[0] + 10;` exited 134, `s[1] * 2` SIGSEGV'd), a `*T` / struct index left
# its step / type. x86 (plain, IR=1, IR=3, DCE=1), aarch64, cx, PE legs; mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/slice_read_left_operand.sh"
# 6.7.8 (C2) — what a subscript is and what it refuses by name. ST (C2-2a): a stale slice width is
# no slice — an untyped / closure parameter in a slot an earlier fn's slice held compiled `y[0]`,
# `y.len` as a slice (and refused `y += 1`); the slice bit 62 decides. x86 / IR=3 / aarch64 / cx / PE.
_chk_gate "$ROOT/tests/gates/frontend/pointer_subscript_checked.sh"
# 6.7.8 (C2-2b) — every classic-for step ends at its `)`: the scalar and subscript arms never looked,
# so `i += 1 2`, `a[0] += 1 2`, `i += 1 ; junk` built silently and `a = b 2` stored one word of a
# struct. Junk refused once on every arm; every arm still runs its step on x86 / IR / DCE /
# aarch64 / cx / PE; fork parity. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/for_step_terminator_checked.sh"
# 6.7.8 (C2-6a) — slices: `s[i] = v`, `s[i] OP= v` and the for step store at a bounds-checked
# address (out of range: exit 134 in every mode, every leg); a slice parameter, return,
# field, `*[T]`, declaration-zone global, slice of slices and type argument are refused by name, once
# (they were generic parse errors). x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/slice_position_refused.sh"
# 6.8.5 — a slice stored into a slice brings its length and 0 clears both words, in every fn, a closure, a coroutine and at
# top level: an index out of the copied range stops with exit 134, where it read. Another element width is refused by name.
# x86_64 (IR=3 and the bounds mode too), aarch64 and riscv64 under qemu.
_chk_gate "$ROOT/tests/gates/frontend/slice_store_both_words.sh"
# 6.8.5 — a slice element is read and stored where it stands, not by a call into lib/slice.cyr (51 -> 33 instructions round a
# loop's element on x86_64): every width at its edges, what an index may do to the slice, and exit 134 out of range on every
# target; no `_slice_idx_` fn entered under coverage; 4,000 subscripts in one fn; refused once without lib/slice.cyr.
_chk_gate "$ROOT/tests/gates/frontend/slice_element_in_place.sh"
# 6.7.8 (C2-6c) — an [i8] / [i16] / [i32] slice element reads sign-extended (a stored -3 read 253,
# `s[0] < 0` was false), as a typed array, a `*T` and a field do; `s[i] OP= v` loads it the same way;
# the unsigned controls zero-extend. x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/slice_signed_read.sh"
# 6.7.8 (C2-7) — the bounds-checked mode's switch: CYRIUS_BOUNDS (1 / 0 / empty = no rung / other
# refused by name) and a `#bounds` line honoured ONLY in the entry file's leading block — after code,
# inside a conditional, in an included or a spliced `[build] modules` file it is refused by name; the
# environment beats the line; the CYRIUS_BOUNDS predefine; kernel / EFI / shared / object refused
# under the mode; the five self-build scripts unset it. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/bounds_mode_checked.sh"
# 6.7.10 (P5-B) — the execution-coverage mode. Group S (P5B-1), its switch: CYRIUS_COVERAGE (1 / 0 /
# empty / other refused by name) and the required CYRIUS_COVERAGE_FILE (no default; the 255 B edge);
# the CYRIUS_COVERAGE predefine; kernel / EFI / shared / object refused under the mode; no source
# spelling; the flag table's headroom; mode off byte-identical. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/coverage_exec_hits.sh"
# 6.7.8 (C2-10) — the corpus runs clean under the bounds-checked mode: every subscript-using .tcyr
# compiles with CYRIUS_BOUNDS=1 (no constant-index diagnostic) and each that reaches the checker runs
# in the driver's .tcyr environment to exit 0 with no `bounds:` line; every lib module compiles under
# the mode exactly as without it; floors on the files selected and reached; a planted trip is caught.
_chk_gate "$ROOT/tests/gates/memory/bounds_mode_corpus.sh"
# 6.7.10 (P5B-5) — the corpus runs unchanged under the execution-coverage mode: every .tcyr compiled
# plain and with CYRIUS_COVERAGE=1, on x86 and under CYRIUS_IR=3, gives the same compile status and
# exit, and every run that exits 0 leaves a well-formed record (floors from tests/tcyr/CORPUS_FLOOR);
# an instrumented cycc reproduces cycc; planted no-record / exit / compile deltas and a malformed
# dump are caught. `# check: serial` (its own workers, alone after the pool). Ledger in the header.
_chk_gate "$ROOT/tests/gates/memory/coverage_mode_corpus.sh"
# 6.7.22 (test-suite pass E) — the coverage floors' reader (tests/gates/memory/coverage_floors.inc, axis E of the
# corpus gate above) over a small lib/: what counts as a core module's public fn (no fold, no peer of another
# target, no agnos / cx arm), every way a floor goes RED, and tests/data/coverage_floors.txt against the real lib/.
_chk_gate "$ROOT/tests/gates/memory/coverage_floors_reader.sh"
# 6.8.8 — a fn that sets a key to 0, or burns the stack behind one, leaves no word of it in dead stack or in a register,
# with whole fns written again too (CYRIUS_FZ=1): 36 shapes, 240 programs of programs/dev/wiped_keys.cyr and 40 new ones.
_chk_gate "$ROOT/tests/gates/memory/wiped_keys.sh"
# 6.7.15 — the corpus runs clean under CYRIUS_IR=3 + CYRIUS_DCE=1 together (the IR=3 seam compacts
# code before FIXUP's dead-code pass reads parse-time positions; only the pair acts on a stale one):
# every .tcyr compiles and exits 0 in the driver's .tcyr environment, a pinned expected-failure list
# (empty) that can only shrink, the floor from tests/tcyr/CORPUS_FLOOR; a planted pair-only exit and
# a stale pin are caught. `# check: serial` (its own workers, alone after the pool). Ledger in the header.
_chk_gate "$ROOT/tests/gates/ir-opt/ir3_dce_corpus.sh"
# 6.8.7 — generated programs give what their model says, in the default build and under CYRIUS_IR=3 + CYRIUS_DCE=1, and
# on aarch64, riscv64 (qemu) and cx: 3,100 seeds of programs/dev/oracle.cyr (1,000 on those), 1,100 pinned by a digest. The
# corpus above has the shapes somebody thought of. `# check: serial` (its own workers, alone after the pool).
# 6.8.8: and 720 seeds that nobody has run, new each time, with whole fns written again (CYRIUS_FZ=1).
_chk_gate "$ROOT/tests/gates/ir-opt/generated_programs.sh"
# 6.7.8 — an inherited CYRIUS_POISON never reaches a self-build (the compiler includes
# lib/alloc.cyr, which reads it; seed-derive went RED under it): seed-derive, release-gate,
# version-bump and bootstrap unset it; check.sh keeps it for its suite and scrubs only its own
# self-builds (`_chk_selfbuild`). Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/toolchain/selfbuild_poison_scrubbed.sh"
# 6.7.7 — a 9-16 B struct return and a multi-value return agree on aarch64: the struct pair (x0:x1)
# and the multi-value slot (x2) were read across each other — `var p: P = f()` of a `return (a, b);`,
# `var a, b = f()` / `rethi()` of a `return p;` — silently wrong on pi / ecb. x86 + qemu legs (aarch64, riscv64).
_chk_gate "$ROOT/tests/gates/codegen/struct_pair_multi_value_crossing.sh"
# 6.7.11 (returns) — a multi-value call where a named struct is expected (an argument, a method
# argument, a declaration, a field, an assignment; every size) is refused by name, R17's wording: its
# first value was taken as the struct's address (SIGSEGV) or as one field. x86 / aarch64 / cx / PE;
# the crossing, `*P`, `Str` and scalar controls run. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/multi_value_into_named_struct.sh"
# 6.7.11 (returns) — a local's struct receive from a call: `var x = (mk());` receives the struct as
# `var x = mk();` does (it held the first word: SIGSEGV through a by-value parameter), and an
# annotation naming no struct (`var x: i64 = mkp();`, u8, f64, bool, ..) is refused by name (it took
# the struct over the annotation). x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/struct_receive_inference_checked.sh"
# 6.7.8 (dyn D1) — cx returns a 9-16 B struct in r0:r4 (its pair emitters were ERR_MSG stubs, so no
# program returning or receiving one built for cx): every receive / producer shape, native vs cxvm.
_chk_gate "$ROOT/tests/gates/codegen/cx_struct_pair.sh"
# 6.7.11 — cx calls the `fn main` a program defines from the entry epilogue, as every image target
# does (the user's decision (a), 2026-10-13): `var g = 3; fn main(): i64 { return 7; }` exited 3 on
# cxvm, `fn main` alone 0, and a .tcyr leaving `main` to the epilogue ran no assertion. The filed
# repro, twice when also called, the exact name; three .tcyr pass on cxvm, two pinned at the filed
# guest-contract limits. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_auto_call_main.sh"
# 6.7.14 (D55, the user 2026-10-16: "cxvm answers -38") — cxvm answers a guest syscall it neither
# translates nor lists as scalar-only -ENOSYS without reaching the host: the filed
# `cyr_munmap(0x400000, …)` killed cxvm (139) and `fstat(1, 0x600100)` wrote over its globals once the
# 8 MiB guest overlapped cxvm's link addresses. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_guest_syscall_refusal.sh"
# 6.7.15 — cxvm serves the calls it lists through the HOST's own stdlib wrappers, not the guest's
# x86-Linux number, which the aarch64 / Mach-O compilers renumbered into other calls (on aarch64 a
# guest lseek ran getxattr and fork ran close; on arm64 macOS kill ran lseek): one fixture
# (tests/fixtures/cx_host_dispatch.cyr) natively, on the x86 cxvm, an aarch64 cxvm under qemu and a
# PE cxvm under wine; cxvm builds for both Mach-O targets with no unrouted number. Mutation ledger in
# the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_host_dispatch.sh"
# 6.7.20 (D16, the user 2026-12-13: "a cx guest sees the host's environment on every host") — cxvm
# serves its own environment through two cx host calls (a guest opened /proc/self/environ, so on a Mac's
# and a Windows host's cxvm every variable read as unset, and on cass a planted C:\proc\self\environ was
# read), and off Linux a guest path naming /proc never reaches the host: x86 / aarch64 (qemu) exact
# against the native oracle, PE (wine) as Windows looks a name up. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_guest_environment.sh"
# 6.7.20 (a11, CYRIUS-2026-0055) — a Windows host's cxvm refuses every Linux system root a guest's stdlib
# opens (bin dev etc lib lib64 proc run sbin sys tmp usr), read as Linux reads the path and as Windows
# resolves it: on cass a planted C:\etc\passwd was the guest's passwd and a planted C:\dev\urandom its
# random bytes. The x86 cxvm (the rule off) and a PE cxvm under wine, a C: plant among the rows.
# Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_guest_system_roots.sh"
# 6.7.14 — cx alloc() bumps over the guest break cxvm serves (brk in guest space, the stack trapping
# at the break) instead of a 128 KB static buffer written into every allocating .cyx: 3 MiB round
# trip, the named exhaustion, zeroed reuse of stack memory, audit_walk_fifo past alloc. Mutation
# ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_heap_guest_brk.sh"
# 6.7.20 (a7, the cx writer of issues/archived/2026-12-07-zero-initialised-globals-are-written-into-the-file.md) — a .cyx
# carries its zero-initialised globals' size, not their bytes: format version 2's header holds the zero tail, which
# cxvm reserves under the heap and zero-fills; cxvm still runs a version-1 .cyx and names any other version; an
# image past cxvm's 8 MiB guest memory is refused at compile time and at load. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/cx_zero_globals_memory_only.sh"
# 6.7.8 (dyn D4) — `dyn` is reserved and `dyn Tr` is a type: each struct position takes it, every open
# position is refused by name, uninitialised / value / address / word uses refused (decision 7). The
# integration's AL / IX rows: the slice and declared-scalar slot stamps apart, and where dyn meets C2's
# subscripts, `*p` width, slices and the bounds-checked mode (tests/tcyr/crossos/dyn_subscripts.tcyr).
_chk_gate "$ROOT/tests/gates/frontend/dyn_checked.sh"
# 6.7.9 — an unmatched `}` at module scope is refused in pass 1, once, positioned (it silently ended
# the unit: everything after it dropped, rc 0; in a multi-file build "undefined" errors in other
# files — agnos's report). Every placement, the three-file shape, --syntax-only, every runnable
# fork; the legitimate module-scope braces still compile and run. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/stray_brace_refused.sh"
# 6.7.9 — unary `-` / `~` on a constant binds tighter than a literal operator after it: the run-time
# fold folded the operand and dropped the operator (`-K + 10` was 15, `~5 * 2` 10; the rewind leaked
# unary minus's pushed 0). The filed repro and 77 rows, x86 / IR / DCE / aarch64 / cx / PE.
_chk_gate "$ROOT/tests/gates/frontend/unary_constant_fold.sh"
# 6.7.9 — a call's result is typed by its callee, never by its last argument: a method's result kept
# the last argument's type (`p.m(1.5) * 2` was 0, `p.m(p) * 10` dispatched P_mul) and a `: f64` method
# was untyped (`p.area() + 1.0` an integer add); a free struct call's field kept it too
# (`mk(1.5).a * 2`). The three filed repros, the warnings, and 34 rows, x86 / IR / DCE / aarch64 / cx / PE.
_chk_gate "$ROOT/tests/gates/frontend/call_result_type.sh"
# 6.7.9 — a generic call whose T = f64 is inferred, or names T only in its return, is an f64: `gid(h)`
# ran the i64 base and `gid(h) * 2.0` / `gg<f64>(&h) * 2.0` multiplied bits; the f64 instance runs and
# its result is typed f64 on every spelling, a generic method's included, and a bound is met at f64.
# 6.7.11: a bound with no `impl … for i64` is met at f64 too (`gb(h)` / `gb<f64>(h)` / `p.bm(h)` were
# refused naming i64, or ran the dead stub), and a refused explicit instance gets one note, its type's.
# The filed repros, the warnings, the bounds, and 56 rows, x86 / IR / DCE / aarch64 / cx / PE.
_chk_gate "$ROOT/tests/gates/frontend/generic_f64_result.sh"
# 6.7.21 — f32 is a type argument and an f32 argument binds T = f32 (the user's D8): `g<f32>(x)` was refused and
# `g(f)` ran the i64 instance on the bits. The filed repro, the warnings (an integer constant into `x: T` at f32 and
# f64), the refusals, the instance names (`$f32`, never `$i32`) and 109 rows, x86 / IR / DCE / aarch64 / cx / PE.
# Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_f32_type_arg.sh"
# 6.7.21 — a top-level statement reads the global it names, never a parameter or local of the last-defined fn: the
# fn epilogue left the local count set, so a top-level generic call bound T from the stale local (each row since its
# binding landed: an f64 6.7.9, a struct pointer 6.7.14, an i32 pointee 6.7.15, a struct value at least 6.6.11) and a
# top-level compound assignment loaded the global from a frame slot (SIGSEGV on x86_64; 0xC0000005 on Windows; a
# wrong value on cx and macOS arm64). The spec's 19 repros, the refusals
# and 30 rows, x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_toplevel_stale_local.sh"
# 6.7.11 — a scalar type argument never shares a generic instance with a struct: f64's fragment was a
# bare `i`, so `gen<f64>` and `gen<i>` (a `struct i`) shared `gen$i` and the second call ran the first's
# body. f64 is `$f64`, and a struct named exactly like a scalar is `$.f64` (the user's decision C,
# 2026-10-13). The filed repro, Box, struct f64, struct i32, the dumped names, and 18 rows, x86 / IR /
# DCE / aarch64 / cx / PE. Mutation ledger in the header. (A two-parameter generic's nested instance
# names still collide: issues/archived/2026-10-14-two-param-generic-nested-instance-names-collide.md.)
# 6.7.15: an explicit `gx<Box<i64>>` is the base `Box`, as its annotation is (rows E, every leg).
_chk_gate "$ROOT/tests/gates/frontend/generic_instance_names_distinct.sh"
# 6.7.15 — a nested type argument closed by `>>` / `>>>` and followed by `,` leaves the `,` to the
# enclosing list: `g2<P<P<R>>, i16>` bound B to i64 (exit 8 for 2), `Two<P<P<R>>, i16>` was 24 bytes, and
# `fn f(a: Box<Box<Pt>>, b: i64)` read `b` as a type argument. Both halves (the owed close checked before a
# `,`; kept across the inner instance's minting), the filed repro, sizes, parameters, a method, a receive,
# and 16 rows, x86 / IR / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_nested_shift_close.sh"
# 6.7.16 — a type-argument list longer than its generic declares is refused once, at the first extra
# argument: `var b: Box<i64, i64>;` with `struct Box<T>` and `g<i32, Pt>(5)` on `fn g<T>` compiled, the
# extra argument dropped (the user's D5). The filed repros, every struct and fn-call position, a generic
# body once, --syntax-only silent, the controls x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_type_arg_count_refused.sh"
# 6.7.16 — a third type parameter is refused at its declaration, once, by name: `fn g3<A, B, C>` bound C
# to nothing (`sizeof(C)` read 8 for a 24-byte struct) and `struct Three<A, B, C>` laid it out as an i64
# (the user's D8). Its uses say nothing more, a bound on it goes with it, source order, --syntax-only, the
# controls x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_tparam_count_refused.sh"
# 6.7.16 — a type-argument list on a fn or method that is not generic is refused once, at its name, and the call
# parsed as its plain spelling: `nf<i64>(6)` / `p.m<i64>(1)` read the `<` as less-than ("undefined variable 'nf'",
# "unknown field 'm'" + "undefined variable 'i64'"). A fn, a method on every receiver, a bounded T's member, no such
# method, --syntax-only silent, comparisons and generic callees unchanged, every cross compiler. Mutation ledger in
# the header.
_chk_gate "$ROOT/tests/gates/frontend/type_args_on_nongeneric_refused.sh"
# 6.7.11 — a generic METHOD call reaches the instance its arguments bind, as the free spelling does: a
# struct binding ran the i64 base (`p.pick(q)` returned 0 from the dead stub; a `Box<V>` carrier was
# refused), and a scalar binding of a stub is refused naming the fn (the user's decision A, 2026-10-13;
# `p.pick(9)` returned 0). The filed repro, a chain and a trait member, the refusals, a forwarder through
# a field-chain or call receiver, and 49 rows, x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in
# the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_method_infer.sh"
# 6.7.16 — a method ending a chain on any receiver the method arm takes (`w.p.m2()`, `w.q.m2()` through a `*P` field,
# `w.gp().m2()`, `mk().p.m2()`, `callptr(&gw, &w).p.m2()`, `(*pw).p.m2()`) is a method call to every pair / multi-value
# lookahead, as on a single name: the destructure ("needs a call" before — the filed repro), a tuple capture, a pair's
# `?` (SIGSEGV before) / lossy binds / forward, a dyn source, the zone, each refusal word for word, the dropped-tag
# warning, a forwarder below its caller. x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/method_receiver_chain_lookaheads.sh"
# 6.7.16 — a generic's multi-value element typed by its type parameter is the instance's binding, as a `: T` return
# is: `var a, b = mm2<f64>(h);` bound `a` as an integer word (the filed repro 7, want 10), in every spelling — free,
# inferred, method (the inferred `p.mm(h)` resolved to its instance), a tuple capture (refused before), top level.
# The checks read the instance's signature; a generic's tuple local is refused once. x86 / IR / DCE / aarch64 / cx /
# PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_multi_value_element.sh"
_chk_gate "$ROOT/tests/gates/frontend/mret_struct_element_refused.sh"   # 6.7.16 (D90): a struct value over 8 B is no return element
_chk_gate "$ROOT/tests/gates/frontend/handle_type_args.sh"   # 6.7.16 (D88): a list after an enum / Result / Option / Tagged / cstring, by declaration
# 6.7.14 — a `p: *T` parameter binds what its pointer argument points at (`&G` / `&l`, a `*S` global,
# parameter, capture, field chain or `: *S` call) and an `x: T` one binds no pointer (the user's decision
# D8 (a), 2026-10-16): only a `*S` local bound, through both shapes. The filed repro's nine rows, a
# `: *S` call and a struct value, the refusals, and the tcyr's PB group, x86 / IR / aarch64 / cx / PE.
# Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_ptr_param_infer.sh"
# 6.7.14 — a `pp: **T` parameter binds T to the struct a `**S` argument points through to, as `st<S>(pps)` does (the
# user's decision D40 A, 2026-10-16): `st(pps)` ran the i64 base (`*pp + 1` stepped 8; `take(**pp)` faulted). The
# filed repros, a `**S` parameter, a generic method, the explicit spelling, and the tcyr's GI / GK rows, x86 / IR /
# aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_double_pointer_infer.sh"
# 6.8.0 (AGENT DEFAULT a23) — a dereference passed to a generic's pointer parameter (`p: *U`, `pp: **U`, a `*Box<U>` /
# `Box<U>` carrier) binds as the pointer it reads (`sz(*pp)` 24 with `pp: **H`, not 8); a generic forwarding `*pp` of
# its `**T` into a stub is a stub, and `var r = gd(*pp);` is typed. The brief's repro, the spellings and positions,
# the crossos values file, the keeps, x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_deref_pointer_param.sh"
# 6.8.0 (AGENT DEFAULT a30) — a generic base's mix of a value typed by T with a declared float (`a + half(d) * 2.0` in
# `fn blend<T>`) is said where the base is bound (`blend(3, 5)`, `&blend`), not at the definition: none called only at
# f64 or never called. The filed repro, the arms and spellings in the crossos values file, never called, and the true
# warnings that stay, x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_base_float_mix_warn.sh"
# 6.8.5 (the user's D1) — an error a generic has at an i64 alone (`if (n) { x } else { 1.5 }`, `idv(*r).a`) is printed when
# something uses it at one, not at the definition; what is wrong at every T, there. Never called, called at the type that
# takes it, and at an i64 beside, on a driver of each target.
_chk_gate "$ROOT/tests/gates/frontend/generic_judged_where_used.sh"
# 6.8.0 (AGENT DEFAULT a31) — a field chain whose leaf is declared `f64` / `f32` / `i8` / `i16` / `i32` binds a generic's
# `x: T` as that type (`ad(v.x, v.x)` the f64 instance, 3, not the bits' sum; `szt(v.y)` of an i32 field 4), and a
# method leaf as its free call. The brief's repro, every chain spelling and kind, the crossos values file, and the
# keeps (untyped, unsigned, bool, pointer, struct and array fields), x86 / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_scalar_field_infer.sh"
# 6.7.14 — a program's own struct (or union) named like a vector type is that struct as a parameter type too (the
# user's decision D41 A, 2026-10-16): `fn g(v: f32v4)` took the SIMD vector ("SIMD vector has no named fields"). The
# filed repro, every vector name, a union, a struct declared below the fn (the two scans agree), beside lib/simd.cyr,
# the vector controls and the crossos rows, x86 / IR / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/struct_named_like_vector.sh"
# 6.7.15 — a call above a fn whose signature names a struct declared below that fn reads the signature the
# definition reads (`_psig_reread`): 16 / 24 B by value, `*S`, every return shape, the untyped and vector-named
# receives — the filed repros verbatim, the controls and the crossos rows, x86 / IR / aarch64 / cx / PE. Mutation
# ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/forward_call_struct_declared_below.sh"
# 6.7.15 — a method on a `Str` field (`w.s.len()`, `w.s.clone()`, `w.s.eq(x)`) parses and passes the field's value,
# the header, as `self` (`_load_str_hop`): the filed repros verbatim, the controls and the crossos rows, x86 / IR /
# DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/str_field_method.sh"
# 6.7.15 — `*pu` through a typed `*u128` is refused by name, as `pu[0]` is (the user's D20, 2026-10-18): read or
# stored, every operand shape, at the `*` (`_deref_u128`) — the filed programs verbatim, one error per shape on the
# x86 / aarch64 / cx / PE compilers, and the untyped / `*pp` / halves controls run on every leg. Mutation ledger in the
# header.
_chk_gate "$ROOT/tests/gates/frontend/u128_deref_refused.sh"
# 6.7.14 — an error inside a generic body is printed once, not once per instance (and inline replay): the
# util.cyr emitters and the shared undefined-name report record (token, identity) and print a repeat as
# nothing, its note with it. The filed repro, the issue's table, two different errors, the other emitters,
# the block-scope note, instance-dependent messages and a per-token control. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/generic_body_error_once.sh"
# 6.7.15 — a `: T` generic whose T binds no struct at the call, received into a struct-annotated local, is a handle,
# as the non-generic word-returning call is (the user's D13 (a), 2026-10-18): the filed repros, gid(alloc(24)) read
# and written, each scalar binding as its non-generic twin, the struct bindings unchanged, a refused call's one
# error, and tests/tcyr/crossos/generic_t_return_handle.tcyr, x86 / IR / aarch64 / cx / PE (Mach-O compiles).
_chk_gate "$ROOT/tests/gates/frontend/generic_t_return_decl.sh"
# 6.7.11 — a `return` outside a fn body (top level, a top-level block) is refused by name, once, while
# the parse goes on (the user's decision (a), 2026-10-13): it compiled with no diagnostic and did not
# return — x86 / PE ran on past it, aarch64 / cx hung at it. The issue's table, the blocks, and the
# controls (a closure, an #inline fn, a fn in a top-level block), x86 / aarch64 / cx / PE / cycc_win, a
# built leg run under `timeout 5`. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/toplevel_return_checked.sh"
# 6.7.9 — `&q` of a `q: *P` parameter is its slot: for P over 8 B it was the pointee (6.6.6's by-value
# arm also fired for a `*P`), so `load64(&q)` read q's first field and `store64(&q, o)` wrote the
# caller's struct. The filed repro, the size probe, the #naked halves and 19 rows, x86 / IR / DCE /
# aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/address_of_pointer_param.sh"
# 6.7.11 — a fn parameter's type is read whole, by the trait-signature grammar plus a bare `*fn` (the
# user's decision, 2026-10-13): `**T` / `***T` / `*fn( .. ): T` parameters compile, and a non-type
# (`a: 5`, `a: +`, `a: ;`, a string) is refused by name, once. The two filed repros, 21 refusals, the
# pass agreement and 23 rows, x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/param_type_grammar.sh"
# 6.7.17 — a `*fn( .. )` declares a local, a global (either zone), a struct / union field and a slice element as the one
# pointer word a parameter's does (the user's D8): the filed repros with no error or warning, a refusal inside the type
# once with the declaration's words, the token scans (a `*fn`'s `fn` is no fn's own) and the rows of
# tests/tcyr/crossos/fn_pointer_typed_holders.tcyr, x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/fn_pointer_holders.sh"
# 6.7.17 — a pointer type behind any number of `*` is a slice's pointer element (the user's D93): `[**i64]`,
# `slice<**i64>`, `[**fn( .. )]` compile with no error or warning, a refusal behind two `*` is the one-star line, and the
# rows of tests/tcyr/crossos/slice_pointer_element_stars.tcyr, x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the
# header.
_chk_gate "$ROOT/tests/gates/frontend/pointer_type_positions.sh"
# 6.7.7 — a whole-struct store into a packed global of 3 / 5 / 6 / 7 bytes wrote 8 (EVSTORE_W stored
# exactly only 1 / 2 / 4), over the next global: the filed repro and every size 1..16 x every store
# form, x86 / IR / DCE / aarch64 / riscv64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/global_struct_store_width.sh"
# 6.7.10 (B7-1) — the handle line: a struct local of 8 B or less initialised from anything that is not
# a struct value of its type is a handle, as over 8 B (and `var q: S = *p` copies at every size). The
# filed repro, 220 rows against their 16 B twins, the compile rows, a 7 B handle ending a mapping and an
# async body, x86 / IR / DCE / aarch64 / riscv64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/small_struct_handle_line.sh"
# 6.8.7 — a fn that reaches its closing `}` without a `return` hands back 0 (the user's D2): every form of result, on every
# target this box can run; nothing is written where the end cannot be reached (the clearings counted in the x86 bytes).
_chk_gate "$ROOT/tests/gates/codegen/fn_end_hands_back_zero.sh"
# 6.8.7 — a pointer steps by a power of two without a multiply on x86_64, aarch64, riscv64 and cx, and x86_64's shift has
# its IR node (CYRIUS_IR=3 folded a constant index over it).
_chk_gate "$ROOT/tests/gates/codegen/pointer_step_is_a_shift.sh"
# 6.8.7 — eight hot loops (benches/loops.cyr) run no more instructions than tests/data/loop_instructions.txt says, on
# x86_64, aarch64, riscv64 and cx: exact counts from qemu, not times. A gain has to be written down there.
_chk_gate "$ROOT/tests/gates/codegen/loop_instruction_counts.sh"
# 6.8.7: on aarch64 and riscv64 an operand that is a slot, a global or a constant does not go round the stack (each shape
# counted in instructions), and no word that a branch skips is made to write another register: `bytes[a / b] = v` did.
# 6.8.8: nor does one of several steps, nor a call's argument.
_chk_gate "$ROOT/tests/gates/codegen/operands_off_the_stack.sh"
# 6.8.7: an aarch64 program makes an address with `adrp; add`, right at every edge of a 4 KiB page and 1.9 GB away; a
# kernel keeps the linked address in three words, for its start may run elsewhere.
_chk_gate "$ROOT/tests/gates/codegen/aarch64_short_addresses.sh"
# 6.8.7 — x86_64: an operator's operands are in registers or in its own address, not on the stack (src/backend/x86/opnd.cyr).
# What is gone is counted in the bytes of small fns and of the compiler; the values are crossos/operand_shapes.tcyr's.
_chk_gate "$ROOT/tests/gates/codegen/operands_without_the_stack.sh"
# 6.8.8 — x86_64: with CYRIUS_FZ=1 every fn is read back from its own code as nodes. One that is left alone keeps its code:
# the same bytes for the compiler and seven tests when there is no room to write a fn again, and for Windows, a kernel, an
# object; that it does read, where each node was read, and the layout of its state.
_chk_gate "$ROOT/tests/gates/codegen/fn_nodes.sh"
# 6.8.8 — ... and how many: the compiler for three targets, the whole library for two, seven tests; each reason why a fn is
# left alone, by its name; the flags where two ways meet; the registers of a system call.
_chk_gate "$ROOT/tests/gates/codegen/fn_nodes_share.sh"
# 6.8.8 — ... and written again: the compiler writes itself and the default one, values worked out by hand, asm and `#naked`
# neighbours, what must still fault, fifteen tests in three modes, and fns that do not fit.
_chk_gate "$ROOT/tests/gates/codegen/fn_written.sh"
# 6.8.7 — cyrlint names an `assert_summary()` whose result reaches neither a `return` nor an exit: with the rule above
# such a test exits 0 whatever fails. No file of the tree has one.
_chk_gate "$ROOT/tests/gates/toolchain/cyrlint_summary_lost.sh"
# 6.7.14 — a program's own `struct Result` / `Option` / `Tagged` is a plain struct (it was the stdlib's
# handle by name: its by-value parameter took the first field, SIGSEGV), the stdlib's stay byte-identical:
# the filed repro, the cmp rows and 29 rows, x86 / IR / DCE / aarch64 / riscv64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/codegen/struct_named_like_stdlib_handle.sh"
# 6.8.5 (the user's D1) — and `struct cstring`, a parameter's type that was the built-in word (139 at three fields), while a
# library's `s: cstring` beside it stays the string: every shape byte for byte the same program under another name, on a driver
# of each target; the whole library beside such a struct; which files are a library's; a derived struct's field of the type.
_chk_gate "$ROOT/tests/gates/frontend/struct_named_cstring.sh"
# 6.7.10 (B7-2) — u8 / u16 / u32 / f32 struct fields are their widths (packed): 199 rows (sizeof /
# offsets, zero-extension and wrap, the by-value class sweep at every size 1..17 and 20), the
# redefinition warnings, the dyn / top-level refusals that follow the size, the derive's layout,
# x86 / IR / DCE / aarch64 / cx / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/narrow_fields_checked.sh"
# 6.7.10 (B7-4) — `#derive(Serialize)` takes a `: cstring` field (NULL <-> null, a fresh unescaped
# copy on decode): the issue's repro verbatim and 167 codec checks; (B7-4b) a `Str` field unescapes in
# both decoders — x86 / IR / DCE / aarch64 / PE. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_cstring_field.sh"
# 6.7.21 — a refused allocation inside a #derive(Serialize) reader (the pairs form's key, a Str / cstring copy, a
# nested object's parse) is the decoder's 0, never a struct with that field absent: the filed repro verbatim and
# derive_decoders_agree.tcyr, x86 / IR / DCE / aarch64 / PE (and cx). Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/frontend/derive_reader_refused_alloc.sh"
_chk_gate "$ROOT/tests/gates/codegen/by_value_arg_copy.sh"   # 6.7.7 (call arguments)
# 6.7.6 (Break 1, lane C) — cyrius.cyml git first, local development by an explicit switch
_chk_gate "$ROOT/tests/gates/toolchain/lib_overlay_include.sh"
_chk_gate "$ROOT/tests/gates/toolchain/deps_git_first_local_switch.sh"
_chk_gate "$ROOT/tests/gates/toolchain/deps_locked_writes_nothing.sh"
_chk_gate "$ROOT/tests/gates/toolchain/deps_sources_reported.sh"
_chk_gate "$ROOT/tests/gates/toolchain/manifest_unknown_keys_warned.sh"
_chk_gate "$ROOT/tests/gates/toolchain/deps_update_refetches_untagged.sh"
# 6.8.0 (kana's filing) — resolves of one git dep at once share the cache safely: a clone is built
# beside its entry and renamed in whole, a killed resolve's leftover is swept, and `cyrius update`'s
# re-fetch of an untagged entry waits for its readers. Mutation ledger in the header.
_chk_gate "$ROOT/tests/gates/toolchain/deps_cache_concurrent_resolve.sh"
_chk_gate "$ROOT/tests/gates/toolchain/operands_checked_before_resolve.sh"
# 6.7.6 (Break 1, lane C, the test half) — the [test] section, `scope = "test"`, test.cyml
_chk_gate "$ROOT/tests/gates/toolchain/test_section.sh"
_chk_gate "$ROOT/tests/gates/toolchain/deps_test_scope.sh"
_chk_gate "$ROOT/tests/gates/toolchain/test_cyml_per_directory.sh"
_chk_gate "$ROOT/tests/gates/toolchain/test_exit_code_contract.sh"
# 6.7.21 (a14) — `cyrius test` captures a test's stdout through a pipe: under a size limit that cut
# the old capture file every line arrives (ELF, --aarch64, --win under wine), and a run whose
# output could not be echoed whole is a named FAIL.
_chk_gate "$ROOT/tests/gates/toolchain/test_capture_tail.sh"
_chk_gate "$ROOT/tests/gates/toolchain/cybs_call_arity_named.sh"
_chk_gate "$ROOT/tests/gates/toolchain/cybs_undefined_fn_named.sh"   # 6.7.11 (infra)
_chk_gate "$ROOT/tests/gates/toolchain/cybs_word_tables_typed.sh"   # 6.8.2 (lane inl)
_chk_gate "$ROOT/tests/gates/toolchain/cybs_diagnostics_named.sh"   # 6.7.11 (infra)
_chk_gate "$ROOT/tests/gates/platform/agnos_proc_kill_tree_refused.sh"
_chk_gate "$ROOT/tests/gates/platform/cx_compiler_reads_env.sh"

# 6.6.20 (REVBE-03 + REFACTOR-04) — the compiler reads its WHOLE environment: `_read_env` made one
# 8191-byte read, so a selector the CLI appends behind a large inherited environment was lost
# (`cyrius build --win` -> ELF, rc 0) and a value straddling the cut was read short; a value over
# 255 B is refused by name on every target instead of cut.
_chk_gate "$ROOT/tests/gates/platform/compiler_reads_whole_environment.sh"
_chk_gate "$ROOT/tests/gates/platform/object_mode_non_elf_refused.sh"

# 6.6.17 — the Windows fork honours `--syntax-only` (cbt passes it to cycc.exe for `cyrius lint`);
# x86, the PE cross and cycc.exe under wine, each with an anti-vacuous no-flag row.
_chk_gate "$ROOT/tests/gates/platform/syntax_only_flag_pe.sh"
_chk_gate "$ROOT/tests/gates/platform/pe_hosted_elf_object.sh"
_chk_gate "$ROOT/tests/gates/platform/pe_job_reroutes_routed.sh"

# 6.6.11 (B07, I4) — lib/net.cyr's socket verbs reach ws2_32 on PE. Every verb issued the Linux
# socket numbers, none routed on CYRIUS_TARGET_WIN, so each returned -38 and http_* could not work
# on Windows. Axes: 0xF045-0xF04A (accept/shutdown/send/recv/ioctlsocket/WSAPoll) routed at their
# arity and warned one short, named in the routed-number note, imported; and a PE build of every
# net.cyr/http.cyr verb leaves no unrouted literal syscall attributed to either file. Compile-only
# (~2 s); behaviour is tests/tcyr/crossos/net_loopback_tcp.tcyr + net_resolve_pe.tcyr on cass.
# Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_socket_reroutes_routed.sh"

# 6.6.12 (B08, Q5 + S-B3) — kernel32!GetLastError is routed on PE (0xF04B) and lib/fs_win.cyr
# reads it after FindNextFileW returns 0: that 0 is both the end and a failure part-way, and with
# no reroute every 0 was the end, so a listing that failed half-way came back as a complete,
# shorter directory. Axes: 0xF04B routed at argc 1 and warned at argc 2, named in the
# routed-number note (printed whole — its byte count was hand-kept), imported; every FindNextFileW
# loop reads GetLastError, then FindClose, then tests 18; no lib/ module hands 0xF016/0xF019 a
# stdlib-widened buffer (narrow UTF-8 since 6.6.12, for the long-path fix); fs_dirlist.tcyr under
# wine. Hardware: the same .tcyr + pe_path_utf8_long.tcyr on cass. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_last_error_reroute.sh"

# 6.7.19 (a13) — a Windows environment value round-trips as UTF-8: kernel32!GetEnvironmentVariableW
# is routed (0xF050) and getenv, the compiler's `_read_env` and the CLI read through it; the
# exec_env / exec_env_str / async_spawn_process blocks and the CLI's `_win_setenv` write characters
# (they zero-extended every byte, and every reader answered in the ANSI code page). Axes: 0xF050
# routed at argc 4 and warned at argc 3, named in the routed-number note, imported by cycc.exe and
# cyrius.exe in place of GetEnvironmentVariableA; no first-party code asks 0xF015; under wine
# env_value_round_trip.tcyr, a CJK CYRIUS_LIB_OVERLAY, and `cyrius.exe test` with a CJK home in a
# Cyrillic + CJK project. Hardware: the same .tcyr on cass. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_getenv_wide_reroute.sh"

# 6.7.21 (a12) — a file another descriptor holds open renames, is replaced and unlinks on Windows as
# on Linux: EOPEN_PE opens with dwShareMode 7 (FILE_SHARE_DELETE added), and `_win_rename` retries
# MoveFileExW's -13 onto a held file by handle with POSIX semantics (0xF051, SetFileInformationByHandle
# FileRenameInfoEx). Axes: 0xF051 routed at argc 3 and warned at argc 2, ENDS the routed-number note,
# imported; every inlined open passes share mode 7 (none 3); `_win_rename` asks 0xF051 after
# MoveFileExW; the reroute's answers and held_open_rename_unlink.tcyr under wine. Hardware: the same
# .tcyr on cass (the replace rows: wine refuses FileRenameInfoEx). Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_rename_by_handle_reroute.sh"

# 6.7.12 (windows lane) — kernel32!LockFileEx / UnlockFileEx are routed on PE (0xF04C / 0xF04D)
# and xflock's Windows arm emulates flock with them; it was `return -1`, so patra's open-time WAL
# recovery never ran on Windows. Axes: routed at argc 7 / 6 and warned one short, named in the
# routed-number note (printed whole — it pins the note's end now), imported; xflock's PE arm
# calls _xflock_win, which locks ONE sentinel byte at 2^63 - 1 (Windows byte locks are mandatory);
# the filed repro exits 11 and xflock_two_handle.tcyr passes under wine. Hardware: the same .tcyr
# on cass (wine does not enforce a byte lock on another handle's I/O). Whole-gate SKIP is exit 77.
# 6.7.13 (stdlib lane) — axis 6: a re-lock to the mode the handle holds is a no-op that never lets
# go of the sentinel (the mode is a lock on its own byte, probed first); xflock_relock_keeps_lock.tcyr
# under wine too, bounded. Hardware: that .tcyr's threaded rows on cass (red there on 6.7.12).
_chk_gate "$ROOT/tests/gates/platform/pe_lockfileex_reroute.sh"

# 6.7.14 (platform lane, P1) — a FAILED ReadFile / WriteFile / SetFilePointerEx / CreateFileW
# answers -errno on PE through ONE GetLastError table (a shared stub after EEXIT); it read as end
# of file / 0 bytes written / a seek to 0 / -1. Axes: the three crossos .tcyr natively (the POSIX
# oracle); every read / write / seek / open IAT call is followed by its failure check and a call to
# the shared stub (literal and var-held routes); the stub's rows map exactly the documented Win32
# codes and ReadFile's keeps 109 / 38 as 0; lib/io.cyr classifies Windows' -13 over a directory;
# the filed repros and the .tcyr under wine. Hardware: the same .tcyr on cass. Whole-gate SKIP is
# exit 77.
# 6.7.15 (platform lane, P2) — CloseHandle joins it: a close answers 0, or -errno through the same
# stub (it answered the BOOL, 1 / 0); close_answer.tcyr natively and under wine, the CloseHandle
# sites' shape, the filed close repro (exit 91).
_chk_gate "$ROOT/tests/gates/platform/pe_reroute_failure_errno.sh"

# 6.7.20 (w3lib lane, K2; agent default a10) — every Winsock send the stdlib makes asks for at most
# 16 MiB (`_win_send_chunk`): Windows copies a send whole into kernel memory charged to the commit
# and refuses one it cannot cover WSAENOBUFS, so a busy cass refused net_rw_over_int_max.tcyr's
# 1 GiB send (S1). Axes: a static census (every send / WSASend site in lib/ and cbt/ passes the
# bound) and net_send_chunk_bound.tcyr + net_rw_over_int_max.tcyr under wine. Hardware: the same
# .tcyr on cass. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/win_send_chunk_bound.sh"

# 6.7.20 (a16) / 6.7.21 (D3) — async_relay_once loses no byte it read: a short write resumes; a
# would-block write stops it when the source is a file, moved back by what was not written (the bytes
# taken, or -EAGAIN for none), and waits for the write side otherwise (fd_wait_ready; cx sleeps 1 ms).
# It wrote once and answered the bytes WRITTEN (a 32 MiB file into a full non-blocking socket lost
# 30.9 MB); a16 then waited at every would-block, so the filed repro never returned. A blocking
# socket's -EAGAIN is SO_SNDTIMEO's expiry and the answer. Rows: a 1 MiB file into a non-blocking
# stdout pipe drained after 1 s, relayed to EOF, natively, on cx and under qemu-aarch64; agnos's
# resume loop under the scripted fake kernel (G5); the crossos .tcyr under wine and natively; the
# filed repro verbatim (G7); a FIFO source keeps a16 (G8), and /dev/zero (the .tcyr's R9: on the Macs
# fstat's type is what refuses a character device); the move-back decision on cx (G9: a guest
# has no fstat, so a source whose SEEK_END lies before its position is refused — Darwin's character
# devices answer 0). Hardware: the same .tcyr on every cross-OS host, async_relay_moves_back_only_
# files on the POSIX hosts' cxvm too. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/async_relay_once_writes_all.sh"

# 6.7.21 — a park with a deadline: async_wait_fd_ms / async_wait_writable_ms / async_wait_rw_ms park
# until the fd is ready or `ms` pass, and async_timed_out says which. The reactor waited with no
# limit (a task parked on a quiet socket was never woken), and on Windows async_wait_fd did not park
# at all (6.7.21's a9: AFD poll, one poll per socket). Rows: the crossos .tcyr natively, under
# qemu-aarch64 and under wine (D1 - D12: the deadline, data first, deadline order, a full socket, no
# stale registration, ms < 0, no sentinel task, the Windows park, a second waiter survives the
# first's expiry, a retired waiter leaves the fd to the other, outside a task a park answers -1 and
# async_timed_out 0, the plain writable / rw parks and async_wait_rw_ms on a full socket); its cx
# build runs its named SKIP; the agnos surface links. Hardware: the same .tcyr on every cross-OS
# host. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/async_wait_fd_deadline.sh"

# 6.7.15 (platform lane, P2) — a seek on fd 0 / 1 / 2 reaches the std stream on PE: ELSEEK_PE maps
# them through GetStdHandle (`_pe_fd_to_handle_rcx`), as the read / write / flush reroutes do; they
# reached SetFilePointerEx as the handle values 0 / 1 / 2 and failed -9. Axes: the filed repro
# natively (`3 0 0 1 100`; a piped stdin -29); every SetFilePointerEx site goes through the map with
# offset / whence parked across it; the repro under wine (`3 0 0 1 100`; a piped stdin wine's
# `-1 0 0 1 97`). Hardware: the repro on cass (`3 0 0 1 100`; piped `3 0 0 1 97`) is in the
# CHANGELOG. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_lseek_std_fds.sh"

# 6.7.15 (platform lane, P5; D38) — --lex-ts / --parse-ts / --emit-js run the TypeScript front end
# on every compiler (they were skipped off x86_64 Linux and the TS compiled as cyrius). Axes: the
# filed repro on the native aarch64 compiler (qemu); every runnable driver (the aarch64 and Windows
# cross compilers, the aarch64 compilers under qemu, cycc.exe under wine) gives x86_64's exit codes,
# stdout and stderr over the TS corpus from stdin and as `<flag> <file>`, and cycc.exe splits a
# quoted / non-ASCII path; both Mach-O compilers built, the right arch, the TS modes in them;
# ts_test_runner 1/1 in an aarch64 install layout. Hardware: the cross-OS legs. SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/ts_flags_every_driver.sh"

# 6.7.12 (windows lane, W2) — cbt's [embed] / ${file:} open refuses a file a directory link leads
# outside the project on Windows and on macOS arm64, where it used to open the whole path (the
# name check then the open: a junction planted in between was followed). Axes: 0xF04E
# GetFinalPathNameByHandleW routed at argc 5 and warned one short, named in the routed-number note
# (printed whole — it pins the note's end now), imported; `_embed_open_win` refuses -ELOOP unless
# lib/fs_win.cyr win_handle_under says 1 (a prefix ending at a separator); the arm64-macOS build
# folds openat to Darwin openat 463 with the dirfd kept, no open(5) shift; embed_open_under_root.tcyr
# natively, under qemu-aarch64 and under wine. Hardware: the same .tcyr on cass and ecb.
# Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/toolchain/embed_link_race_pe.sh"

# 6.6.16 (net-3, N5) — every WSAGetLastError (0xF024) and every int-returning ws2_32 result in
# lib/ is read masked to 32 bits: their PE emitters define only eax. Static (no compiler, no wine;
# the defect is ABI-latent — cass zero-extends today), with a built-in clean-fixture + per-rule
# mutant self-test. The values are pinned on cass by tests/tcyr/crossos/fd_wait_ready.tcyr.
_chk_gate "$ROOT/tests/gates/platform/pe_wsa_lasterr_masked.sh"

# 6.7.20 (backref, K1; the refactor pass) — the PE auto-import registry is one table: the PeImp
# enum and the `_pe_imp_tab` records (src/backend/pe/emit.cyr) agree member for record, with one
# `_pe_imp_ids` slot per id and a last record that ends its bundle; a slip calls the wrong Win32
# function with no error anywhere. Each record's dll digit, read through `_pe_dll_name`, names the
# DLL Win32 exports it from (axis G: ws2_32 for WSA* and the lower-case socket names, shell32 /
# dxgi / bcryptprimitives for their one name each, kernel32 otherwise) — a wrong DLL does not load.
# Also: every enum member under src/ fits cybs's unchecked 256-slot constant table, and a write +
# read + mkdir PE build imports the stdio / widen bundles by name, once each. Static, plus one build.
_chk_gate "$ROOT/tests/gates/platform/pe_import_table_order.sh"

# 6.7.20 (rpe, R1; the user's D13) — `#pe_import("<dll>", "<name>")` imports the name from that DLL:
# each DLL a program names is its own import descriptor (through 6.7.19 every name went under
# kernel32.dll and a user32 import kept the program from loading on Windows). One entry per name,
# the DLL matched as Windows matches it (case, a missing `.dll`); a name from two DLLs, an empty or
# NUL-holding name and any import under CYRIUS_TARGET_EFI=1 refused by name; 59 DLLs beside the five;
# ignored off a PE. The import table is read from each PE by a reader the gate builds. On hardware:
# tests/tcyr/crossos/pe_import_dll_honoured.tcyr.
_chk_gate "$ROOT/tests/gates/platform/pe_import_dll_honoured.sh"

# 6.7.20 (rpe, R2; the user's D14) — under CYRIUS_TARGET_EFI=1 every syscall the PE backend
# reroutes to a DLL is refused at the call, naming the import and its DLL (UEFI resolves no DLL
# imports). Through 6.7.19 only kernel32 was refused: a ProcessPrng / shell32 / dxgi / ws2_32
# reroute built at rc 0, calling through an IAT slot the image does not have. One error per call;
# the same programs build for Windows with the import under its DLL and run under wine.
_chk_gate "$ROOT/tests/gates/platform/efi_reroutes_refused.sh"

# 6.8.5: a UEFI image gives the firmware its registers back (rbx, rbp, rdi, rsi, r12 - r15, xmm6 - xmm15) however it returns:
# each image is mapped into a Linux process and called as firmware calls it. r13 - r15 never came back, and after an exit from
# inside a fn the firmware faulted on its own rbx (OVMF).
_chk_gate "$ROOT/tests/gates/platform/efi_exit_keeps_registers.sh"

# 6.6.20 (sec-pe SEC-08, the Windows bare-name process-start bug) — on Windows a System32 program is started by its absolute
# GetSystemDirectoryW path, never by a bare name: CreateProcessW searches the PARENT'S CURRENT
# DIRECTORY before System32, so a cmd.exe committed to a checkout ran on every `cyrius build` and a
# committed certutil.exe forged `deps --lock`'s hashes (measured on cass). Axis 0 (static): no
# lib/ or cbt/ literal starts a command line with a bare System32 name. Axes 1-4 (wine; plant
# beside the caller — wine does not search the cwd): build, test, capacity, deps --lock and the
# stdlib's exec_cmd / _win_compile_spawn never run the plant. The cwd vector itself is graded on
# real Windows by tests/tcyr/crossos/system_programs_not_from_cwd.tcyr. Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_system_programs_absolute.sh"

# 6.7.20 (a12, CYRIUS-2026-0056) — a NATIVE PE build never opens a Linux system file: on Windows
# "/etc/passwd" is the drive-relative C:\etc\passwd any local user may create (measured on cass: a
# planted one made pwd_getpwnam("root") answer `/planted`). lib/pwd.cyr, grp.cyr and shadow.cyr answer
# "no database" there (-1, a missing file's answer on Linux). R1 (emit-level): the PE build carries none
# of the paths; R2 / R3 (wine) the filed repro prints `no root entry` and every lookup is -1; R4 x86
# Linux unchanged. The sweep's rows: R5 / R6 dynlib_read_auxv (no /proc/self/auxv on PE: -1); R7 wine's
# file trace: a PE probe calling every swept fn (regression's no-capture verbs too) opens no /-rooted path;
# R8 the PE CLI's `audit --internal` / `repl` start no drive-relative /bin/sh (a planted C:\bin\sh RAN on cass).
# Whole-gate SKIP is exit 77.
_chk_gate "$ROOT/tests/gates/platform/pe_no_drive_root_system_files.sh"

_chk_gate "$ROOT/tests/gates/platform/process_errno_constants_every_target.sh"

# 6.6.18 (XLAT-1) — aarch64 folds a literal syscall number's ESYSXLAT chain at compile time (no
# `cmp x8` word left on ELF or arm64 Mach-O; qemu -strace twins against the runtime chain, named
# SKIP without qemu-aarch64). Cross-builds cycc_aarch64 from src with $CYCC.
_chk_gate "$ROOT/tests/gates/platform/esysxlat_fold.sh"

# 6.7.14 — the aarch64 W^X layout 6.7.13's D45 keeps: two LOADs, the data at a 64 KB-aligned file
# offset (0x10000 for a one-line program, zero pad before it, p_align 0x10000), the 64 KB step past
# 64 KB of code, one RWE LOAD under CYRIUS_WX=0; qemu legs SKIP by name. Cross-builds with $CYCC.
_chk_gate "$ROOT/tests/gates/platform/aarch64_wx_layout_64k.sh"

# 6.7.12 (D1) — a raw syscall literal inside a native-aarch64 region that a compat row renumbers
# is warned (the number it becomes, what that runs, and the 1000+N spelling or none) and still
# translated: the filed repro verbatim (qemu exit stays 22), the 1009 control, 39 → 1039, no-row
# and outside-region silence, enum constants / included files / the stdlib silent, and the
# repro's binary byte-identical to its region-free twin. qemu legs SKIP by name.
# 6.7.14 (D61) — the region carries through include (a per-arch file included under the guard is
# judged), an enum / const DECLARED in a region is judged where it was declared, and every lib/*.cyr
# built for aarch64 stays at zero warnings; the 6.7.14 filed repro verbatim (axis 11).
_chk_gate "$ROOT/tests/gates/platform/native_region_literal_warns.sh"

# 6.7.12 (D2) — the x86 Mach-O twin of esysxlat_fold: a literal syscall number folds its
# EMACHO_SYSXLAT chain to its row's classed number (read from the emitter) with only the fork / pipe
# fixup half it needs; run-time numbers share one stub per arity class, patched through the disp32
# registry after the per-fn compaction / wp_compact move code; every x86 driver emits the stubs and
# FIXUP refuses a driver that did not; CYRIUS_IR=1 builds byte-identical; the x86-macOS compiler
# carries at most one chain per class (733 inline at the slot open).
_chk_gate "$ROOT/tests/gates/platform/emacho_sysxlat_fold.sh"

# 6.6.18 (XLAT-4) — the pre-commit hook refuses an un-folded build/cycc-native-aarch64: a COPY of
# scripts/hooks/pre-commit in a throwaway `git init` (6.7.11: the bound is 1.10x build/cycc, under 700K–3M).
_chk_gate "$ROOT/tests/gates/toolchain/precommit_arm_size_band.sh"

# 6.7.17 — the native TLS 1.3 server's key_share loop is O(shares) (CYRIUS-2026-0037): a 16 KB
# ClientHello of 1,610 shares on the last of 4,025 groups costs at most 5x the CPU of one share
# (respond_hello's own CPU time, best of 5, re-measured up to 3 rounds); a fixture over 10 s FAILS.
# `# check: serial`. x86_64 Linux only (exit 77 elsewhere, by name).
_chk_gate "$ROOT/tests/gates/platform/tls13_key_share_scan_linear.sh"

# 6.7.17 — the developer, fold and release helpers are cyrius programs (programs/dev, programs/folds,
# programs/release), each byte-identical to the Python / shell script it replaced on a fixture input
# (the goldens under tests/fixtures/helpers/golden were taken from the scripts before they went).
_chk_gate "$ROOT/tests/gates/toolchain/dev_helpers_match_golden.sh"

# 6.7.20 (refactor FIXUP-split) — every image writer refuses an image over the output cap through one check
# (`_check_output_cap`, runtime.cyr) that names the code / data / strings split and the three largest vars:
# x86 ELF, `shared;`, `object;`, `kernel;`, PE, x86 Mach-O, aarch64 ELF, aarch64 `kernel;`, arm64 Mach-O.
_chk_gate "$ROOT/tests/gates/diagnostics/output_cap_names_the_split.sh"
# 6.7.20 — a failed compile prints its errors and no dead-code note (`N unreachable fns`, `N bytes of dead code
# eliminated`): x86 ELF, PE, x86 Mach-O, aarch64 ELF, arm64 Mach-O, riscv64 ELF, CYRIUS_DCE unset and 1. 6.8.6: nor does a
# build that is refused after its layout, and a build that succeeds prints one.
_chk_gate "$ROOT/tests/gates/diagnostics/dce_note_not_after_error.sh"
# 6.7.21 (test-suite pass B) — scripts/stub-sweep.sh (release-gate.sh step 3b, never run here: it sweeps
# every gate) tells a vacuous gate from a working one: over a fixture tree it names VACUOUS, SKIPPED AFTER A
# COMPILER CALL (both RED), COMPILER-FREE, SKIPPED, TIMED OUT, EXCLUDED and NOT REACHED gates, is GREEN only
# without a red one, trips its floor, copies a git tree's staged changes, ends only the running gates when
# interrupted, and five mutants of it (no call log; no /proc attribution; the overlay read from the index; no
# skip-after-a-call arm; a finished gate's pid kept) are caught. `# check: serial`.
_chk_gate "$ROOT/tests/gates/toolchain/stub_sweep_self_proof.sh"
# 6.7.22 (test-suite pass C, the driver) — programs/dev/mutate.cyr applies each DECLARED mutant (tests/data/
# mutants/*.txt, a gate's `# mutant:` header line) alone in a scratch copy and requires its named row red.
# First over a fixture tree (a stale anchor, a survivor, a killer already red, a wrong row, a malformed
# line ... each RED by name), then the real lists at 100 %: 21 slice / overflow / str / regex mutants, 9 network-
# parser bounds, 27 failed TLS handshake writes, one raw read. A change that moves an anchored line
# re-derives the anchor with it.
_chk_gate "$ROOT/tests/gates/toolchain/lib_mutants_killed.sh"
# 6.7.22 (test-suite pass F) — tests/gates/gate.inc holds the helpers a gate sources (`ok`, `bad`, `_wine_down
# <prefix>`: one copy for the 138 the wine gates carry). Run here: the line formats and counters, the
# wineserver calls on the prefix it is handed, that prefix's server dir gone and no other's, a no-op without
# a prefix, an EXIT trap under `bash -eo pipefail`, and a real wineserver stopped (H6: SKIP by name without wine).
# 6.8.2: and tests/gates/cli_stage.inc, which puts the CLI and the compilers `cyrius distlib` runs into a directory.
_chk_gate "$ROOT/tests/gates/toolchain/gate_inc_helpers.sh"
# 6.7.22 (test-suite pass E) — programs/dev/cccov.cyr, compiler coverage: the tree's compiler built in the
# execution-coverage mode compiles a corpus and itself, and the src/ fns it never entered are listed. Over
# one- and two-file corpora here: its src/main.cyr is $CYCC byte for byte, every listed fn is declared at the
# line named, a corpus file that does not compile or another compiler is RED, --jobs 2 equals --jobs 1.
_chk_gate "$ROOT/tests/gates/toolchain/compiler_coverage_helper.sh"

# 6.7.22 (the stdlib pass's P5): this repo's own [deps] stdlib prepend carries no module that no program takes from it
_chk_gate "$ROOT/tests/gates/toolchain/deps_prepend_weight.sh"

# 6.7.0: a parallel run executes everything queued above, then reports (_chk_par_drain).
_chk_par_drain
