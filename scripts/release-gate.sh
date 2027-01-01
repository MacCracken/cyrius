#!/bin/sh
# scripts/release-gate.sh — THE consolidated pre-tag release gate.
#
# Run this and get GREEN before EVERY `.NN` version-bump + tag + handoff. It is the
# SINGLE source of truth for "what must pass before a release", so no individual gate
# gets run à la carte and skipped.
#
# Why this exists: the v6.3.0 seed break (2026-06-28). A compiler change passed the
# cycc self-host fixpoint + check.sh + cross-OS, so it looked release-ready — but
# `seed-derive-cycc.sh` was NOT run (it had only ever been framed as a minor/major
# *closeout* check). The change broke the seed -> cybs -> cycc chain; CI caught it,
# not us. KEY LESSON, baked in here: **the cycc self-host fixpoint does NOT cover the
# seed chain.** cybs (the hand-assembly bootstrap compiler the seed assembles) is far
# more limited than build/cycc and fails SILENTLY on things build/cycc compiles fine.
# So seed-derive is its own mandatory gate, EVERY release, for ANY src/ change.
# See: feedback_seed_derive_mandatory_cybs_limits.
#
# Gates (fail-fast — stops at the first RED):
#   1. self-host fixpoint   build/cycc reproduces itself + == cycc(src)
#  1b. ARM binary lockstep  build/cycc-native-aarch64 == what this tree cross-builds
#                           (the ONE tracked cross-bin; nothing checked it and it went
#                            ~60 releases stale — v6.6.6. Skipped under --quick.)
#   2. SEED DERIVE          seed -> cybs -> cycc byte-identical          [the critical one]
#   3. check.sh             all gates green; a SKIP fails unless RG_SKIP_ALLOW names it (empty
#                           since 6.7.16: no SKIP passes)
#  3b. stub sweep           no gate passes on a compiler that does nothing (scripts/stub-sweep.sh:
#                           every gate in a scratch copy, under a stub that accepts all and emits
#                           nothing and one that refuses all). Started in the background after
#                           step 3, judged after step 4. Skipped under --quick.
#  3c. gate mutants         every defect a gate declares it catches (its `# mutant:` header lines)
#                           still turns its named row red (programs/dev/mutate.cyr, in scratch
#                           copies). Beside 3b, judged after it. Skipped under --quick.
#   4. cross-OS self-host   ecb (macOS-arm64) + ach (Intel-Mac) + cass (Windows) + pi
#                           (aarch64) + rv (riscv64), REAL hardware; then the UNION: every .tcyr that calls
#                           assert_summary( ran a real assertion on some leg (6.7.21)
#   5. bench                record self_compile + cycc size              (non-blocking)
#
# Usage:
#   sh scripts/release-gate.sh            full gate (run before tag/handoff)
#   sh scripts/release-gate.sh --quick    steps 1-3 only, without 3b / 3c (LOCAL ITERATION — NOT release-ready)
#   sh scripts/release-gate.sh --gate-mutants [DIR]
#                                         step 3c alone, over the tree DIR (default: this checkout);
#                                         tests/gates/toolchain/release_gate_gate_mutants.sh
#   sh scripts/release-gate.sh --check-verdict <check.sh output> <its exit status>
#                                         step 3's verdict alone, over a saved run; runs
#                                         nothing (tests/gates/toolchain/release_gate_check_verdict.sh);
#                                         this mode alone reads RG_SKIP_ALLOW_FIXTURE (below)
#   sh scripts/release-gate.sh --union-verdict <tcyr root> <leg output>...
#                                         step 4's union alone, over saved leg outputs; runs
#                                         nothing (tests/gates/toolchain/release_gate_union_verdict.sh)

# Step 3 — the gates allowed to SKIP (exit 77, "could not run its check"), by exact path, one
# per line. ANY other SKIP fails the step. check.sh itself exits 0 over a SKIP ("GREEN, with N
# gate(s) SKIPPED"), and this gate used to take that 0, so the one mandated pre-tag gate went
# green over gates that never checked anything (CI runs its delegated rows under
# CYRIUS_CHECK_NO_SKIP=1; this did not). Each entry needs its reason; widening the list is a
# decision, not a fix. CHANGELOG [6.6.20]
# EMPTY since 6.7.16: the release gate allows NO SKIP. Its two entries existed only for runtime
# axes run under another project's built binary, and those axes left the gates (a language does
# not gate on other projects — docs/development/issues/2026-10-19-gates-read-other-projects-
# checkouts.md). The mechanism stays: an entry here is a decision with its reason, never a fix.
RG_SKIP_ALLOW=""

# Step 3's verdict over a check.sh output file <$1> and its exit status <$2>. Prints what it
# read; returns 1 with the reason in _RG_WHY. A function so a gate can drive it with fixtures.
_rg_check_verdict() {
    _RG_WHY=""
    # The DRIVER's tally — the check binary prints it on the line after its ════ rule, as
    # `N passed, M failed, K skipped (T total)`. The old `grep "passed, N failed" | tail -1`
    # took the LAST such line, which in a full run is a shell gate's own count. Exactly one
    # line may match, or the verdict says it cannot tell which is the driver's.
    _rg_dl=$(awk -v rule='════════════════════════' \
        'prev == rule && /^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped \([0-9]+ total\)/ { print } { prev = $0 }' "$1")
    _rg_dn=$(printf '%s\n' "$_rg_dl" | grep -c . || true)
    echo "  driver: ${_rg_dl:-<no tally line>}"
    # v6.6.6: check.sh prints its own end-of-run summary naming what failed and what NEVER RAN
    # — the actionable part, and "NOT RUN" is not a pass.
    sed -n '/check.sh summary/,$p' "$1" | sed 's/^/  /'
    if [ "$2" != "0" ]; then
        grep -E "^  FAIL|^  SKIP|NOT RUN" "$1" | tail -12
        # 6.7.7: the driver's own failing rows, named — check.sh's summary says only "the cyrius check
        # binary", so a RED test suite never named its file (the first 6.7.7 gate run).
        _rg_tf=$(grep -E '^  [A-Za-z0-9_./-]+ +(FAIL|TIMEOUT)' "$1" | head -20 || true)
        if [ -n "$_rg_tf" ]; then echo "  driver rows that failed:"; printf '%s\n' "$_rg_tf" | sed 's/^/  /'; fi
        _RG_WHY="check.sh exited $2 — see its summary above (the binary's 'N passed, M failed' line does NOT cover the shell gates)"
        return 1
    fi
    if [ "$_rg_dn" != "1" ]; then
        _RG_WHY="cannot identify the check driver's tally line (found $_rg_dn lines of the shape 'N passed, M failed, K skipped (T total)' after its rule; expected exactly 1)"
        return 1
    fi
    case "$_rg_dl" in
        *", 0 failed,"*) ;;
        *) _RG_WHY="the check driver reports failures: $_rg_dl"; return 1 ;;
    esac
    # Every SKIP check.sh lists (shell gates and the driver's own rows) must be allowlisted,
    # and the list must agree with its own `skipped:` count — a summary we cannot parse is red.
    _rg_ns=$(sed -n '/check.sh summary/,$p' "$1" | sed -n 's/^  skipped: *\([0-9][0-9]*\) .*/\1/p' | head -1)
    if [ -z "$_rg_ns" ]; then
        _RG_WHY="check.sh's summary carries no 'skipped: N' count — cannot tell what was skipped"
        return 1
    fi
    _rg_sk=$(sed -n '/check.sh summary/,$p' "$1" | awk '
        /^  SKIPPED / { inl = 1; next }
        inl && /^    / { sub(/^    /, ""); sub(/^\(driver row\) /, ""); print; next }
        { inl = 0 }')
    _rg_skn=$(printf '%s\n' "$_rg_sk" | grep -c . || true)
    if [ "$_rg_skn" != "$_rg_ns" ]; then
        _RG_WHY="check.sh says $_rg_ns skipped but lists $_rg_skn — cannot tell what was skipped"
        return 1
    fi
    _rg_bad=""
    if [ -n "$_rg_sk" ]; then
        _rg_bad=$(printf '%s\n' "$_rg_sk" | while IFS= read -r _rg_s; do
            if printf '%s\n' "$RG_SKIP_ALLOW" | grep -qxF -e "$_rg_s"; then
                echo "  allowed SKIP: $_rg_s" >&2
            else
                printf ' %s' "$_rg_s"
            fi
        done)
    fi
    if [ -n "$_rg_bad" ]; then
        _RG_WHY="check.sh SKIPPED gate(s) not on RG_SKIP_ALLOW:$_rg_bad — a gate that could not run its check is not a pass"
        return 1
    fi
    return 0
}

# Step 4's UNION (6.7.21). lib/assert.cyr's assert_skip tallies a row that cannot run on a host
# apart from the passes, and every .tcyr reader grades a file whose every row is a skip SKIP —
# never PASS. A file that skips on EVERY leg asserted nothing anywhere, and no single leg can see
# that, so the legs each print one `TCYR_REAL <leg> <relpath> <N>` line per file (N = its real
# passes): check.sh's driver (`linux`), cross-os-libtest-runner.sh on ecb / ach / pi / rv and the cass leg.
# Every .tcyr under <$1> whose SOURCE calls assert_summary( (the readers' own source-derived rule,
# so frontend/struct_sid_20_21_field.tcyr is exempt) needs max N >= 1 over linux, ecb, ach, cass,
# pi and rv; a leg that did not run the file counts 0 there (CYRIUS_CROSS_OS_FULL=0 fails closed). A
# leg that reported no line at all is named as blind. $2... are the files holding the lines.
# Returns 1 with the reason in _RG_WHY. CHANGELOG [6.7.21]
RG_UNION_LEGS="linux ecb ach cass pi rv"
_rg_union_verdict() {
    _RG_WHY=""
    _rg_ur=$1; shift
    if [ ! -d "$_rg_ur" ]; then _RG_WHY="the union has no tcyr root at $_rg_ur"; return 1; fi
    _rg_ul=$(find "$_rg_ur" -name '*.tcyr' | sort | while IFS= read -r _rg_f; do
        if grep -q 'assert_summary(' "$_rg_f"; then printf '%s\n' "${_rg_f#"$_rg_ur"/}"; fi
    done)
    _rg_un=$(printf '%s\n' "$_rg_ul" | grep -c . || true)
    if [ "$_rg_un" = 0 ]; then
        _RG_WHY="the union found no .tcyr under $_rg_ur that calls assert_summary( — its corpus reader is blind"
        return 1
    fi
    # The file list first (`W <relpath>`), then every leg's lines.
    _rg_ub=$({ printf '%s\n' "$_rg_ul" | sed 's/^/W /'; cat "$@" 2>/dev/null | tr -d '\r'; } | awk -v legs="$RG_UNION_LEGS" '
        BEGIN {
            nl = split(legs, L, " ")
            for (i = 1; i <= nl; i++) seen[L[i]] = 0
        }
        $1 == "W" && NF == 2 { nw++; W[nw] = $2; next }
        $1 == "TCYR_REAL" && NF == 4 && ($2 in seen) && $4 ~ /^[0-9]+$/ {
            seen[$2]++; k = $2 SUBSEP $3
            if (!(k in N) || $4 + 0 > N[k]) N[k] = $4 + 0
        }
        END {
            for (i = 1; i <= nl; i++) if (seen[L[i]] == 0) print "  the " L[i] " leg reported no TCYR_REAL line: its reader is blind (or predates 6.7.21)"
            for (j = 1; j <= nw; j++) {
                mx = 0; d = ""
                for (i = 1; i <= nl; i++) {
                    k = L[i] SUBSEP W[j]; v = (k in N) ? N[k] : 0
                    if (v > mx) mx = v
                    d = d " " L[i] "=" v
                }
                if (mx < 1) print "  " W[j] ": no real assertion on any leg (" substr(d, 2) ")"
            }
        }')
    echo "  union: $_rg_un .tcyr call assert_summary(; legs: $RG_UNION_LEGS"
    if [ -n "$_rg_ub" ]; then
        printf '%s\n' "$_rg_ub" | head -40
        _rg_ubn=$(printf '%s\n' "$_rg_ub" | grep -c . || true)
        [ "$_rg_ubn" -le 40 ] || echo "  ... and $((_rg_ubn - 40)) more"
        _RG_WHY="the union of the legs: $_rg_ubn problem(s) above — a .tcyr that asserted nothing on every leg is not a pass (make one leg run a real row, or the file is dead)"
        return 1
    fi
    return 0
}

# Step 3c (6.7.22, test-suite pass D). A gate's `# mutant:` header lines are the defects it says it
# catches; programs/dev/mutate.cyr applies each alone in a scratch copy of the tree and requires the NAMED
# row red. Run over the gates of the tree <$1>, its report to <$2>, its files under <$3> (both absolute).
# Returns 1 with the reason in _RG_WHY. Its floor is the number of `# mutant:` lines counted here, so a
# line the driver does not read is RED, not missing. A mutant NOT MEASURED (its gate exits 77 with nothing
# changed) is RED too: a gate that could not run its check is not a pass. It never writes <$1>.
# A gate is a script of tests/gates or of scripts/: qemu-boot-gate.sh declares its own since 6.8.4.
# RG_MUTATE_JOBS sets the workers: half the CPUs. It was a quarter, at most 4, which was 2 h 31 min of 6.8.5's first
# run (4,189 mutants, 24 CPUs) and 33 min everything else: the cross-OS legs wait for their hosts, step 3b is 4 min.
_rg_gate_mutants() {
    _RG_WHY=""
    _rg_ml=$(cd "$1" && find tests/gates scripts -name '*.sh' -exec grep -l '^# mutant:' {} + 2>/dev/null | LC_ALL=C sort || true)
    _rg_mn=$(cd "$1" && find tests/gates scripts -name '*.sh' -exec grep -h '^# mutant:' {} + 2>/dev/null | grep -c . || true)
    if [ "${_rg_mn:-0}" = 0 ]; then
        _RG_WHY="no gate under $1/tests/gates or $1/scripts declares a mutant — the reader is blind"; echo "$_RG_WHY" > "$2"; return 1
    fi
    _rg_mj=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
    case "$_rg_mj" in ''|*[!0-9]*) _rg_mj=4 ;; esac
    _rg_mj=$((_rg_mj / 2)); [ "$_rg_mj" -lt 1 ] && _rg_mj=1
    case "${RG_MUTATE_JOBS:-}" in ''|*[!0-9]*|0) ;; *) _rg_mj=$RG_MUTATE_JOBS ;; esac
    mkdir -p "$3/tmp"
    # the tree's own compiler throughout, never a caller's $CYCC: it is the one the steps above proved
    if ! "$1/build/cycc" < programs/dev/mutate.cyr > "$3/mutate" 2> "$3/mutate.err" || [ ! -s "$3/mutate" ]; then
        _RG_WHY="programs/dev/mutate.cyr does not build: $(grep -m1 '^error' "$3/mutate.err")"; echo "$_RG_WHY" > "$2"; return 1
    fi
    chmod +x "$3/mutate"
    _rg_mrc=0
    # shellcheck disable=SC2086  # gate paths hold no blank (check_gate_census reads them as words too)
    TMPDIR="$3/tmp" "$3/mutate" --tree "$1" --cc "$1/build/cycc" --jobs "$_rg_mj" --timeout 900 --floor "$_rg_mn" $_rg_ml > "$2" 2>&1 || _rg_mrc=$?
    if [ "$_rg_mrc" != 0 ]; then
        _RG_WHY="the gate mutants exited $_rg_mrc — a gate no longer catches a defect it declares (SURVIVED / WRONG ROW), or one could not be applied or measured (its RED / NOT MEASURED lines)"
        return 1
    fi
    return 0
}

# Stop the process <$1> and everything it started, by PID. A gate under mutate.cyr runs below a `timeout`
# that leads a process group of its own, so ending the parent alone would leave it running.
_rg_stop() {
    _rg_sl=""; _rg_sq=$1
    while [ -n "$_rg_sq" ]; do
        _rg_sl="$_rg_sl $_rg_sq"; _rg_sn=""
        # (ps exits 1 for a process with no child: under pipefail that would end the stop half way)
        for _rg_sp in $_rg_sq; do _rg_sn="$_rg_sn $({ ps -o pid= --ppid "$_rg_sp" 2>/dev/null || true; } | tr '\n' ' ')"; done
        _rg_sq=$(echo $_rg_sn)
    done
    kill -TERM $_rg_sl 2>/dev/null || true
    wait "$1" 2>/dev/null || true
}

if [ "${1:-}" = "--union-verdict" ]; then
    [ -d "${2:-}" ] && [ -n "${3:-}" ] ||
        { echo "usage: sh scripts/release-gate.sh --union-verdict <tcyr root> <leg output>..." >&2; exit 2; }
    _rg_uroot=$2; shift 2
    if _rg_union_verdict "$_rg_uroot" "$@"; then echo "STEP 4 UNION: GREEN"; exit 0; fi
    echo "STEP 4 UNION: RED — $_RG_WHY"
    exit 1
fi

if [ "${1:-}" = "--check-verdict" ]; then
    [ -f "${2:-}" ] && [ -n "${3:-}" ] ||
        { echo "usage: sh scripts/release-gate.sh --check-verdict <check.sh output> <its exit status>" >&2; exit 2; }
    # A FIXTURE allow list, read by this mode alone (it runs nothing, so it certifies nothing):
    # with RG_SKIP_ALLOW empty, a gate still proves the allowed-SKIP path — and that the entries
    # match by exact path — through it. Step 3 below never reads it. (6.7.16)
    if [ -n "${RG_SKIP_ALLOW_FIXTURE+x}" ]; then RG_SKIP_ALLOW=$RG_SKIP_ALLOW_FIXTURE; fi
    if _rg_check_verdict "$2" "$3"; then echo "STEP 3: GREEN"; exit 0; fi
    echo "STEP 3: RED — $_RG_WHY"
    exit 1
fi

cd "$(dirname "$0")/.." || exit 2
# 6.7.8 (C2-7) — the bounds-checked mode belongs to the CALLER's shell, never to a self-build: an
# inherited CYRIUS_BOUNDS=1 would switch it on for every compile below. A gate that tests the mode
# sets it itself.
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
# 6.8.8 — CYRIUS_RELEASE too: an inherited 0 builds src/main.cyr plain, over its `#release`. CHANGELOG [6.8.8]
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE
# 6.7.8 — so does the allocator poison mode: the compiler includes lib/alloc.cyr, which reads
# CYRIUS_POISON (`1` on; `0` or empty off; any other value refused — 6.7.11), so an inherited `1`
# builds a poison-mode compiler that is not build/cycc, and any other non-0 value stops the build.
# Unset, not blanked. Step 3's check.sh runs without it too — the release verdict is the default
# build's; a poison run of the suite is `CYRIUS_POISON=1 sh scripts/check.sh`, which keeps it for its
# tests. Gate: tests/gates/toolchain/selfbuild_poison_scrubbed.sh
unset CYRIUS_POISON
if [ "${1:-}" = "--gate-mutants" ]; then
    _rg_mt=$(cd "${2:-.}" 2>/dev/null && pwd) || { echo "usage: sh scripts/release-gate.sh --gate-mutants [a tree]" >&2; exit 2; }
    _rg_mw=$(mktemp -d) && [ -d "$_rg_mw" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
    _rg_mv=0; _rg_gate_mutants "$_rg_mt" "$_rg_mw/out" "$_rg_mw" || _rg_mv=1
    cat "$_rg_mw/out"; rm -rf "$_rg_mw"
    if [ "$_rg_mv" = 0 ]; then echo "STEP 3c: GREEN"; else echo "STEP 3c: RED — $_RG_WHY"; fi
    exit "$_rg_mv"
fi
QUICK=0
[ "${1:-}" = "--quick" ] && QUICK=1

# $2 (optional) is a file holding the failed command's stderr, printed with the verdict.
# v6.6.6: every compile below used to send stderr to /dev/null, so a failing one printed
# a one-line verdict and threw the compiler's own diagnostic away — the operator is then
# told WHAT failed and nothing about WHY, which is the swallowed-compile-error shape
# check.sh's v6.5.40 note exists to prevent. CHANGELOG [6.6.6]
# v6.6.6: CHECKED — an unchecked mktemp leaves the variable EMPTY on a full or unwritable
# temp dir, and every "$V/x" below then becomes "/x". CHANGELOG [6.6.6]
T=$(mktemp -d) && [ -d "$T" ] || { echo "error: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 1; }
fail() {
    echo ""
    echo "================================================================"
    echo "RELEASE GATE: RED — $1"
    if [ -n "${2:-}" ] && [ -s "$2" ]; then
        echo "---------------- stderr from the failed command -----------------"
        sed 's/^/  /' "$2"
        echo "----------------------------------------------------------------"
    fi
    echo "Do NOT version-bump / tag / hand off until this is GREEN."
    echo "================================================================"
    # 6.7.0: cross-OS legs still running in the background (the parallel gate) are stopped; each
    # removes its own local and remote staging on the way out (cross-os-selfhost.sh's trap).
    if [ -n "${_RG_LEG_PIDS:-}" ]; then kill -TERM $_RG_LEG_PIDS 2>/dev/null || true; wait $_RG_LEG_PIDS 2>/dev/null || true; fi
    # 6.7.21: so is step 3b's sweep (its own trap ends every gate it is running and removes its copy).
    if [ -n "${_RG_SWEEP_PID:-}" ]; then kill -TERM "$_RG_SWEEP_PID" 2>/dev/null || true; wait "$_RG_SWEEP_PID" 2>/dev/null || true; fi
    # 6.7.22: so is step 3c's run, whose scratch copies are under $T.
    if [ -n "${_RG_MUT_PID:-}" ]; then _rg_stop "$_RG_MUT_PID"; fi
    # 6.7.7: check.sh's full output outlives a RED run (in a private mktemp file, never a fixed
    # name) — it was removed with $T, so the first 6.7.7 run's failing test could not be named.
    if [ -s "$T/check.out" ]; then
        _rg_kd=$(mktemp -d) && [ -d "$_rg_kd" ] || { echo "error: mktemp -d failed — check.sh's output stays in $T"; exit 1; }
        cp "$T/check.out" "$_rg_kd/check.out" && echo "check.sh's full output is kept at $_rg_kd/check.out"
    fi
    rm -rf "$T"
    exit 1
}
step() { echo ""; echo "=== [$1] $2 ==="; }

chmod +x bootstrap/asm build/cycc 2>/dev/null

# 1. self-host fixpoint -------------------------------------------------------
step "1/5" "self-host fixpoint (build/cycc reproduces itself byte-identical)"
cat src/main.cyr | ./build/cycc > "$T/g1" 2> "$T/g1.err" || fail "cycc failed to compile src/main.cyr" "$T/g1.err"
chmod +x "$T/g1"
cat src/main.cyr | "$T/g1" > "$T/g2" 2> "$T/g2.err" || fail "gen1 (cycc's self-build) crashed compiling src/main.cyr" "$T/g2.err"
cmp -s "$T/g1" "$T/g2" || fail "self-host fixpoint broken (gen1 != gen2)"
cmp -s "$T/g1" build/cycc || fail "build/cycc is NOT cycc(src) — rebuild build/cycc, it's stale or wrong"
echo "  OK: byte-identical ($(wc -c < build/cycc) B)"

# 1b. TRACKED ARM BINARY IN LOCKSTEP WITH THE TREE ---------------------------
#
# build/cycc-native-aarch64 is the ONE cross-binary this repo tracks, because it is the
# only one that cannot be regenerated by cross-compiling on the target: ARM hardware
# self-host needs a binary that already runs on ARM. Everything downstream trusts it —
# install.sh --refresh-only copies it into versions/<v>/bin/, verify-store.sh restores
# it from the tag, and an ARM install falls back to it.
#
# ⛔ NOTHING CHECKED IT. Not check.sh, not this gate, not CI: the pi leg builds its own
# compilers fresh from source, so a stale tracked binary is invisible everywhere. It sat
# at a 2026-07-02 build for ~60 releases and 2.5 months (940,536 B against a tree that
# produced 1,505,480 B) and by the end it was not merely old but WRONG — 6.6.5 moved the
# aarch64 peer's SYS_UNLINKAT from 35 to 263, so the stale emitter had no 263->35 row and
# `sys_unlink` compiled against the 6.6.5 stdlib traced as `fanotify_mark`. 6.6.5 bite 5
# regenerated it BY HAND; this is the gate that makes the next drift impossible.
#
# The derivation is deterministic, local and ~1 s — no ARM hardware needed. It is NOT in
# check.sh deliberately: it needs a full cross-build of two compilers and check.sh is the
# fast inner loop. CHANGELOG [6.6.6]
step "1b/5" "tracked build/cycc-native-aarch64 == what this tree cross-builds"
if [ "$QUICK" = "1" ]; then
    echo "  SKIPPED under --quick (it goes stale on every compiler bite; --quick is not release-ready anyway)"
elif [ ! -f build/cycc-native-aarch64 ]; then
    fail "build/cycc-native-aarch64 is MISSING — it is tracked; restore it (git checkout build/cycc-native-aarch64) or regenerate it, see below"
else
    ./build/cycc < src/main_aarch64.cyr > "$T/xa64" 2> "$T/xa64.err" || fail "cycc could not cross-build src/main_aarch64.cyr" "$T/xa64.err"
    chmod +x "$T/xa64"
    "$T/xa64" < src/main_aarch64_native.cyr > "$T/nat" 2> "$T/nat.err" || fail "the aarch64 cross-compiler could not build src/main_aarch64_native.cyr" "$T/nat.err"
    if ! cmp -s "$T/nat" build/cycc-native-aarch64; then
        _lsd=$(git log -1 --format=%ad --date=short -- build/cycc-native-aarch64 2>/dev/null)
        echo "  tracked:   $(wc -c < build/cycc-native-aarch64) B${_lsd:+  (last committed $_lsd)}"
        echo "  this tree: $(wc -c < "$T/nat") B"
        # SAY WHERE, and say it from cmp — equal sizes with different bytes is the common
        # case (a changed instruction, not a changed layout), and a size line alone reads
        # like a false positive when the two numbers match.
        echo "  $(cmp "$T/nat" build/cycc-native-aarch64 2>&1 | head -1 | sed 's/^.*differ/differ/')"
        echo ""
        echo "  WHAT THIS MEANS: the committed ARM compiler was built from OLDER sources than"
        echo "  the ones in this tree, so ARM users would install a compiler that does not"
        echo "  contain this release's backend/stdlib changes. It is a stale ARTEFACT, not a"
        echo "  broken build — nothing else is wrong."
        echo "  HOW TO FIX (deterministic, local, no ARM hardware — then re-run this gate):"
        echo "      cyrius pulsar                      # the supported way (CLAUDE.md)"
        echo "  or, equivalently, by hand:"
        echo "      ./build/cycc < src/main_aarch64.cyr > build/cycc_aarch64"
        echo "      chmod +x build/cycc_aarch64"
        echo "      build/cycc_aarch64 < src/main_aarch64_native.cyr > build/cycc-native-aarch64"
        echo "      chmod +x build/cycc-native-aarch64"
        fail "build/cycc-native-aarch64 is STALE — it is not what this tree cross-builds"
    fi
    echo "  OK: in lockstep ($(wc -c < build/cycc-native-aarch64) B)"
fi

# 2. SEED DERIVE — the gate v6.3.0 missed ------------------------------------
step "2/5" "seed -> cybs -> cycc derivation (the cycc fixpoint does NOT cover this)"
sh scripts/seed-derive-cycc.sh > "$T/seed.out" 2>&1
if ! grep -q "machine-derivable from the" "$T/seed.out"; then
    tail -8 "$T/seed.out"
    fail "SEED DERIVATION BROKEN — cybs cannot reproduce build/cycc from the 29KB seed. NEVER tag this."
fi
echo "  OK: build/cycc is machine-derivable from the seed"

# 3. check.sh -----------------------------------------------------------------
# 6.7.0 — THE CROSS-OS LEGS RUN ALONGSIDE check.sh. They were walked one by one AFTER it, so
# the gate took ~46 minutes: check.sh, then ecb, ach, cass and pi in turn. cross-os-selfhost.sh has
# been safe to run concurrently since 6.6.6 (private local + remote staging per run) and its work
# is mostly on the remote host, so the legs start here and are WAITED FOR, in host order, at step
# 4. CYRIUS_GATE_SERIAL=1 keeps the old walk. CHANGELOG [6.7.0]
_RG_PAR=1
if [ "${CYRIUS_GATE_SERIAL:-0}" = "1" ]; then _RG_PAR=0; fi
_RG_LEG_PIDS=""
if [ "$QUICK" != "1" ] && [ "$_RG_PAR" = "1" ]; then
    for H in ecb ach cass pi rv; do
        sh scripts/cross-os-selfhost.sh "$H" "crossos" > "$T/co.$H.out" 2>&1 &
        eval "_RG_PID_$H=\$!"
        _RG_LEG_PIDS="$_RG_LEG_PIDS $!"
    done
    echo "  (the cross-OS legs ecb ach cass pi rv started in the background — step 4 waits for them)"
fi

step "3/5" "check.sh (full gate suite)"
# v6.5.0: capture the EXIT STATUS, not just the printed summary.
#
# This step used to grep only for "N passed, 0 failed" — the count emitted by the
# cyrius check BINARY. But check.sh also runs shell gates AFTER that binary
# (qemu-boot, sign-efi, and the v6.5.0 valform-simd / fileid-substrate /
# visibility-private gates). A failure in any of those aborts check.sh with a
# non-zero exit while the earlier summary line still says "0 failed" — so the
# release gate reported GREEN over a red gate. Found when the fileid-substrate
# matcher broke and the release gate did not notice.
#
# 6.6.20: the verdict is `_rg_check_verdict` (top of this file): check.sh's exit status, the
# DRIVER's tally line (not the last "passed, N failed" a shell gate printed), and every SKIP
# on RG_SKIP_ALLOW (empty since 6.7.16, so any SKIP is RED) — check.sh exits 0 over a SKIP, and
# that 0 used to be taken as green.
#
# `|| rc=$?` keeps this working under `set -e`.
rc=0
sh scripts/check.sh > "$T/check.out" 2>&1 || rc=$?
_rg_check_verdict "$T/check.out" "$rc" || fail "$_RG_WHY"

# 3b. no gate passes on a do-nothing compiler ---------------------------------
# 6.7.21 (test-suite pass B). A gate that runs its compiled fixture and checks rc == 0 passes on a
# compiler that emits NOTHING (the empty output runs as an empty shell script); 6.7.20's inventory
# found 10. scripts/stub-sweep.sh runs every registered gate in a scratch copy with every compiler
# replaced by a logging stub — A accepts all and emits nothing, B refuses all — and is RED on a gate
# that stays green AND called the stub (VACUOUS), or exits 77 after calling it (SKIPPED AFTER A
# COMPILER CALL: a compiler that fails is a FAIL, never a SKIP), naming it. It names every gate it
# did not measure (EXCLUDED by reason, SKIPPED, TIMED OUT, NOT REACHED) and reports the
# compiler-free ones. It never touches this tree or the install store. Started here in the
# BACKGROUND, so its minutes hide behind step 4's remote legs; judged after them.
# CYRIUS_GATE_SERIAL=1 runs it here in the foreground. Not under --quick, and never inside check.sh
# (it sweeps check.sh's own gates); its self-proof is tests/gates/toolchain/stub_sweep_self_proof.sh.
# CHANGELOG [6.7.21]
_RG_SWEEP_PID=""
_rg_sweep_verdict() {  # $1 = the sweep's exit status
    sed 's/^/  /' "$T/sweep.out"
    if [ "$1" != 0 ]; then
        fail "the stub sweep exited $1 — a gate passes on a compiler that does nothing (VACUOUS above), skips once it has called one (SKIPPED AFTER A COMPILER CALL above), or the sweep could not measure (its RED / error lines above)"
    fi
    echo "  OK: no gate passes on a do-nothing compiler"
}
if [ "$QUICK" != "1" ]; then
    step "3b/5" "stub sweep — no gate passes on a compiler that does nothing (scratch copy, stubs A and B)"
    if [ "$_RG_PAR" = "1" ]; then
        sh scripts/stub-sweep.sh > "$T/sweep.out" 2>&1 &
        _RG_SWEEP_PID=$!
        echo "  (started in the background — judged after step 4)"
    else
        _rg_sw=0; sh scripts/stub-sweep.sh > "$T/sweep.out" 2>&1 || _rg_sw=$?
        _rg_sweep_verdict "$_rg_sw"
    fi
fi

# 3c. every defect a gate declares it catches, it still catches ----------------
# 6.7.22 (test-suite pass D). A gate's mutation proof was prose: measured once, by hand, and true of the
# tree of that day. The declared ones are applied again here (`_rg_gate_mutants`). Not in check.sh: it is
# minutes of work, and a gate's own run does not depend on it. Like 3b it runs in the BACKGROUND beside
# step 4's remote legs and is judged after them; CYRIUS_GATE_SERIAL=1 runs it in the foreground. Its
# gate: tests/gates/toolchain/release_gate_gate_mutants.sh. CHANGELOG [6.7.22]
_RG_MUT_PID=""
_rg_mut_verdict() {  # $1 = the run's exit status
    if [ "$1" != 0 ]; then
        grep -E '^  (RED|NOT MEASURED) ' "$T/mut.out" | head -40
        fail "gate mutants: $(tail -1 "$T/mut.out") — a gate no longer catches a defect it declares, or one could not be applied or measured (the lines above)"
    fi
    echo "  OK: $(tail -1 "$T/mut.out")"
}
if [ "$QUICK" != "1" ]; then
    step "3c/5" "gate mutants — every defect a gate declares it catches still turns its named row red"
    if [ "$_RG_PAR" = "1" ]; then
        _rg_gate_mutants "$PWD" "$T/mut.out" "$T/mut" &
        _RG_MUT_PID=$!
        echo "  (started in the background — judged after step 4)"
    else
        _rg_mv=0; _rg_gate_mutants "$PWD" "$T/mut.out" "$T/mut" || _rg_mv=$?
        _rg_mut_verdict "$_rg_mv"
    fi
fi

if [ "$QUICK" = "1" ]; then
    rm -rf "$T"
    echo ""
    echo "RELEASE GATE: --quick PASSED steps 1-3."
    echo "*** NOT RELEASE-READY *** — the stub sweep (3b), the gate mutants (3c), cross-OS (4) + bench (5) were SKIPPED."
    echo "Run without --quick before version-bump / tag / handoff."
    exit 0
fi

# 4. cross-OS self-host + cross-host platform LIBTEST. Walked SEQUENTIALLY for load and for
# readable output — NOT for safety any more: v6.6.6 gave cross-os-selfhost.sh per-run local
# and remote staging, so concurrent runs no longer clobber (the old reason written here). v6.3.43 promoted LIBTEST from an opt-in fallback to a
# STANDING per-host gate — the platform-variant tcyr (fs/thread/sync/alloc/args/process/
# syscalls on cass+ecb) run on real hardware every release, so macOS/Windows stdlib rot
# is caught here, not by ports.
#
# 6.7.12 (D8, the user, 2026-10-15): the hosts in cross-os-selfhost.sh's CO_FULL_HOSTS (ecb,
# ach, pi, and cass since 6.7.14, when its full run reached zero) run the WHOLE tcyr corpus for the
# same call — the policy lives in that script so `cyrius audit` runs the identical leg.
# v6.5.11: the selector is the SUBDIRECTORY tests/tcyr/crossos (it was the filename
# prefix "vr01_"). A directory is checked for existence and cannot silently under-match;
# cross-os-selfhost.sh additionally cross-checks the remote's ran-count against the count
# selected locally, closing the "LIBTEST_OK: <host> (0 tests)" green-over-nothing path.
step "4/5" "cross-OS self-host + cross-host platform tcyr: ecb (macOS-arm64) + ach (Intel-Mac x86-macho) + cass (Windows) + pi (aarch64) + rv (riscv64) — REAL hardware"
# v6.4.59: ach (Intel Mac, x86_64 Mach-O) added — its compiler self-hosts + the
# usable toolchain works (wrapper argv/env/arch via r15). Without it in this
# ONE mandated pre-tag gate, x86-macho could rot green behind a CI check exactly
# like macOS-arm64 did for ~9 minors (the found-by-ports incident). The ach recipe
# has the exit-42 rot-guard + the crossos subdir fires its platform libtest.
# 6.8.4: the rv leg also installs the riscv64 release archive on the board and works with it (INSTALL_FAIL: rv), because no
# machine of GitHub's can. The Macs' and Windows' install checks run in CI and in `cyrius audit`. CHANGELOG [6.8.4]
for H in ecb ach cass pi rv; do
    echo "  --- $H ---"
    if [ "$_RG_PAR" = "1" ]; then
        eval "_rg_p=\$_RG_PID_$H"
        wait "$_rg_p" 2>/dev/null || true
    else
        sh scripts/cross-os-selfhost.sh "$H" "crossos" > "$T/co.$H.out" 2>&1
    fi
    cp "$T/co.$H.out" "$T/co.out"
    if ! grep -q "SELFHOST_OK: $H" "$T/co.out"; then
        tail -8 "$T/co.out"
        fail "cross-OS self-host FAILED on $H (a green CI check is NOT this — run the compiler on the hardware)"
    fi
    # 6.7.12 (D8): a host in cross-os-selfhost.sh's CO_FULL_HOSTS runs the WHOLE tcyr corpus
    # here, not the crossos subset — the leg's own `corpus:` line says which. CHANGELOG [6.7.12]
    _rg_corp="tests/tcyr/crossos"
    if grep -q "^  corpus: ALL " "$T/co.out"; then _rg_corp="the full tcyr corpus"; fi
    if ! grep -q "LIBTEST_OK: $H" "$T/co.out"; then
        # What each failing test said (cass prints them as `    <test>: <line>`, 6.8.0): the tail
        # alone dropped them, and $T goes with the gate. CHANGELOG [6.8.0]
        grep -E '^    [A-Za-z0-9_./-]+\.tcyr: ' "$T/co.out" | head -24 || true
        tail -8 "$T/co.out"
        fail "cross-host platform tcyr FAILED on $H (found-by-ports stdlib rot — see the failing test in $_rg_corp)"
    fi
    echo "  OK: $H SELFHOST_OK + LIBTEST_OK ($_rg_corp)"
done
# 6.7.21: the union of the legs' per-file real-assertion counts — a .tcyr whose every row is
# an assert_skip on every leg asserted nothing anywhere (see `_rg_union_verdict`). CHANGELOG [6.7.21]
echo "  --- the union (check.sh linux + ecb ach cass pi rv): every .tcyr asserts for real on some leg ---"
_rg_union_verdict tests/tcyr "$T/check.out" "$T/co.ecb.out" "$T/co.ach.out" "$T/co.cass.out" "$T/co.pi.out" "$T/co.rv.out" || fail "$_RG_WHY"
echo "  OK: every .tcyr that calls assert_summary( ran a real assertion on at least one leg"

if [ -n "$_RG_SWEEP_PID" ]; then
    step "3b/5" "stub sweep — waiting for the background run started after step 3"
    _rg_sw=0; wait "$_RG_SWEEP_PID" || _rg_sw=$?
    _RG_SWEEP_PID=""
    _rg_sweep_verdict "$_rg_sw"
fi
if [ -n "$_RG_MUT_PID" ]; then
    step "3c/5" "gate mutants — waiting for the background run started after step 3"
    _rg_mv=0; wait "$_RG_MUT_PID" || _rg_mv=$?
    _RG_MUT_PID=""
    _rg_mut_verdict "$_rg_mv"
fi

# 5. bench (non-blocking — record the delta, triage per the growth-tax rule) ---
step "5/5" "bench (self_compile + cycc size — record in CHANGELOG; non-blocking)"
sh scripts/bench-history.sh 2>&1 | grep -iE "self_compile|size/cycc" | head || echo "  (bench ran)"

rm -rf "$T"
echo ""
echo "================================================================"
# v6.6.4: the install store must equal its tags. Advisory here (the release gate runs BEFORE
# the tag, so the slot about to be cut is untagged and not judged); what it catches is the
# PREVIOUS releases' slots having been written from a drifted tree — the shape that made the
# installed "6.6.2" stdlib 6.6.3's. Repair with `sh scripts/verify-store.sh --restore <v>`.
step "store" "verify-store (every tagged install slot == its tag; advisory)"
if ! sh scripts/verify-store.sh; then
    echo "  warning: the install store does not match its tags — run scripts/verify-store.sh --restore <v> before handing off"
fi

echo ""
echo "RELEASE GATE: GREEN — safe to version-bump + tag + hand off."
echo "  Then, AFTER the tag: sh scripts/install.sh --refresh-only   (tree == tag → the new slot is written from the tag; stamped)"
echo "  Record the bench self_compile + cycc-size delta in the CHANGELOG."
echo "================================================================"
