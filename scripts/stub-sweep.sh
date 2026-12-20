#!/bin/sh
# scripts/stub-sweep.sh — NO GATE PASSES ON A DO-NOTHING COMPILER (test-suite pass B, 6.7.21).
#
# THE DEFECT. A gate that compiles a fixture, chmods it, runs it and checks rc == 0 (or "no error
# text") passes on a compiler that accepts every input and emits NOTHING: the empty output runs as
# an empty shell script and exits 0. 6.7.20's inventory found 10 such gates, 6 of them carrying a
# prose "measured red" ledger that never tested this class. A gate is vacuous until a compiler
# that does nothing turns it red.
#
# WHAT THIS DOES. Every registered gate (`check.sh --registry`) runs in a scratch copy of the tree
# twice: once with STUB A (accepts every input, emits nothing, exit 0) and once with STUB B
# (refuses every input: one `error:` line, exit 1). The stub stands in for build/cycc, every other
# compiler in build/ (cycc_*, cycc-*, cc5), $CYCC and a throwaway CYRIUS_HOME's bin/cycc, and LOGS
# each call it receives. Per gate and stub:
#   VACUOUS        exit 0 and the stub was called    -> RED, by name (the step fails)
#   COMPILER-FREE  exit 0 and the stub never called  -> reported, not red (a source scanner, a
#                  cybs-only gate): derived from the run, so no hand-kept allowlist
#   CAUGHT         red, and the stub was called      -> the gate saw the compiler do nothing
#   SKIPPED AFTER A COMPILER CALL
#                  exit 77 and the stub was called   -> RED, by name: "the compiler under test failed
#                  to build what I stage" is a FAIL, never a SKIP (a gate with that shape is green on
#                  a working compiler and can never go red on a broken one)
#   SKIPPED        exit 77, the stub never called    -> named, NOT measured (the copy's environment)
#   TIMED OUT      killed at the deadline            -> named, not green, NOT measured
#   NOT REACHED    red without calling the stub      -> named: the copy's environment stopped it
#                  before any compile, so its vacuity is NOT measured
#   EXCLUDED       never run: a gate whose CODE runs what a scratch copy must not (an install-store
#                  writer: scripts/install.sh, verify-store.sh, version-bump.sh, `cyrius pulsar`;
#                  a nested scripts/check.sh / release-gate.sh; a kill by name pattern) — read
#                  from the gate's non-comment lines, named with its reason, NOT measured
# A stub call that cannot be attributed to a gate is RED too: a vacuous gate could then read as
# compiler-free. Attribution is STUB_SWEEP_LOG in the stub's environment, else the first ancestor
# process's (/proc), so a gate that runs the compiler under `env -i` is still attributed.
# A full-registry run also has a FLOOR on the gates each stub measured (every gate that called it:
# CAUGHT + VACUOUS + SKIPPED AFTER A COMPILER CALL): a copy broken so that no gate reaches a
# compiler would otherwise read green over nothing.
#
# SAFETY. It never runs in, and never writes, the live tree or an install store: the copy is a
# `git clone --shared` of the tree (its `origin` removed) with the working tree's changes against
# HEAD (staged or not), its deletions and its untracked files laid over it; every gate gets its
# own HOME, TMPDIR and WINEPREFIX, all under one mktemp dir; CYRIUS_HOME is a throwaway home laid
# out by hand (no install.sh); PATH loses every entry under a `.cyrius` directory, and its first
# entry holds an `ssh` and an `scp` that refuse (exit 255), so no gate reaches a host. The tools
# in build/ that are NOT compilers (cyrius, cyrlint, cxvm, cybs, ...) are copied in from --tools,
# so a gate that drives the CLI still reaches the stub through it. Each gate runs under `timeout`
# (its whole process group), stdin /dev/null.
#
# WHERE IT RUNS. release-gate.sh step 3b, in the background beside step 4's remote legs (not under
# --quick, never inside check.sh). The self-proof is tests/gates/toolchain/stub_sweep_self_proof.sh
# (a serial gate in check.sh): fixture gates of every class, and two mutants of this script.
#
# USAGE
#   sh scripts/stub-sweep.sh [--tree DIR] [--tools DIR] [--stubs "A B"] [--jobs N]
#                            [--timeout SECONDS] [--floor N] [--keep] [gate ...]
#     gate ...      paths relative to the tree (default: every registration, check.sh --registry)
#     --tree DIR    the tree to copy (default: this script's checkout)
#     --tools DIR   where the built non-compiler tools come from (default: <tree>/build)
#     --stubs LIST  which stubs run (default "A B")
#     --jobs N      gates run at once (default: half the online CPUs, at most 8; STUB_SWEEP_JOBS)
#     --timeout S   per-gate deadline (default 300; STUB_SWEEP_TIMEOUT)
#     --floor N     the measured floor per stub: the gates that called it (default 500 on a
#                   full-registry run, 0 when gates are named; STUB_SWEEP_FLOOR). 6.7.21's first
#                   run measured 575 / 562.
#     --keep        keep the scratch dir (its path is printed)
#   Exit: 0 green · 1 red (a vacuous gate, a skip after a compiler call, an unattributed call, the
#         floor) · 2 usage / setup.
# CHANGELOG [6.7.21]
set -u

_sw_usage() { sed -n '/^# USAGE/,/^# CHANGELOG/p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT
TOOLS=""
STUBS="A B"
JOBS=${STUB_SWEEP_JOBS:-}
TO=${STUB_SWEEP_TIMEOUT:-300}
FLOOR=${STUB_SWEEP_FLOOR:-}
KEEP=0
GATES=""
NGATES_ARG=0
while [ $# -gt 0 ]; do
    case "$1" in
        --tree) [ $# -ge 2 ] || _sw_usage; SRC=$2; shift 2 ;;
        --tools) [ $# -ge 2 ] || _sw_usage; TOOLS=$2; shift 2 ;;
        --stubs) [ $# -ge 2 ] || _sw_usage; STUBS=$2; shift 2 ;;
        --jobs) [ $# -ge 2 ] || _sw_usage; JOBS=$2; shift 2 ;;
        --timeout) [ $# -ge 2 ] || _sw_usage; TO=$2; shift 2 ;;
        --floor) [ $# -ge 2 ] || _sw_usage; FLOOR=$2; shift 2 ;;
        --keep) KEEP=1; shift ;;
        -h|--help) _sw_usage ;;
        -*) echo "stub-sweep: unknown option $1" >&2; _sw_usage ;;
        *) GATES="$GATES
$1"; NGATES_ARG=$((NGATES_ARG + 1)); shift ;;
    esac
done
SRC=$(cd "$SRC" 2>/dev/null && pwd) || { echo "stub-sweep: --tree is not a directory" >&2; exit 2; }
[ -n "$TOOLS" ] || TOOLS="$SRC/build"
for _s in $STUBS; do
    case "$_s" in A|B) ;; *) echo "stub-sweep: --stubs takes A and/or B, got '$_s'" >&2; exit 2 ;; esac
done
if [ -z "$JOBS" ]; then
    JOBS=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
    case "$JOBS" in ''|*[!0-9]*) JOBS=2 ;; esac
    JOBS=$((JOBS / 2)); [ "$JOBS" -gt 8 ] && JOBS=8; [ "$JOBS" -lt 1 ] && JOBS=1
fi
case "$JOBS" in ''|*[!0-9]*|0) echo "stub-sweep: --jobs must be a positive integer, got '$JOBS'" >&2; exit 2 ;; esac
case "$TO" in ''|*[!0-9]*|0) echo "stub-sweep: --timeout must be a positive number of seconds, got '$TO'" >&2; exit 2 ;; esac
if [ -z "$FLOOR" ]; then
    if [ "$NGATES_ARG" -gt 0 ]; then FLOOR=0; else FLOOR=500; fi
fi
case "$FLOOR" in ''|*[!0-9]*) echo "stub-sweep: --floor must be a whole number, got '$FLOOR'" >&2; exit 2 ;; esac
command -v timeout >/dev/null 2>&1 || { echo "stub-sweep: needs coreutils timeout" >&2; exit 2; }
[ -d /proc/self ] || { echo "stub-sweep: needs /proc (Linux) to attribute stub calls" >&2; exit 2; }

W=$(mktemp -d "${TMPDIR:-/tmp}/stub-sweep.XXXXXX") && [ -d "$W" ] || { echo "stub-sweep: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})" >&2; exit 2; }
_SW_POOL=""
_sw_cleanup() {
    if [ -n "$_SW_POOL" ]; then
        kill -TERM "$_SW_POOL" 2>/dev/null || true
        # Each RUNNING gate's `timeout` (the subshell exec'd into it) ends its own process group.
        # Only the pid files still present: one.sh removes its own once it has reaped the gate, so a
        # pid long gone — perhaps reused by another process — is never signalled (a list of every
        # pid the run used was, ~1300 of them). CHANGELOG [6.7.21]
        _n=0
        for _pf in "$W"/run/*.pid; do
            [ -f "$_pf" ] || continue
            _pid=$(cat "$_pf" 2>/dev/null)
            case "$_pid" in ''|*[!0-9]*) continue ;; esac
            _n=$((_n + 1)); kill -TERM "$_pid" 2>/dev/null || true
        done
        echo "stub-sweep: interrupted — ended $_n running gate(s)" >&2
        wait "$_SW_POOL" 2>/dev/null || true
    fi
    # A gate that ran wine leaves a wineserver behind for its private prefix.
    if command -v wineserver >/dev/null 2>&1; then
        for _p in "$W"/*/t/*/wine; do
            [ -d "$_p" ] && WINEPREFIX="$_p" wineserver -k >/dev/null 2>&1 || true
        done
    fi
    if [ "$KEEP" = 1 ]; then echo "stub-sweep: scratch kept at $W" >&2
    else chmod -R u+rwx "$W" 2>/dev/null; rm -rf "$W"; fi
}
trap _sw_cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

_sw_is_cc() {  # $1 = a build/ file name: is it a compiler the stub stands in for?
    case "$1" in cycc|cycc_*|cycc-*|cc5|cc5_*) return 0 ;; esac
    return 1
}

# The stub, mode $1, unattributed-call log $2, written to $3.
_sw_write_stub() {
    {
        echo '#!/bin/sh'
        echo "# stub-sweep stub $1 — $( [ "$1" = A ] && echo 'accepts every input and emits nothing' || echo 'refuses every input' ). Logs every call."
        cat <<'STUB'
_sw_log=${STUB_SWEEP_LOG:-}
if [ -z "$_sw_log" ]; then
    _sw_p=$PPID
    while [ -n "$_sw_p" ] && [ "$_sw_p" -gt 1 ] 2>/dev/null; do
        _sw_log=$(tr '\0' '\n' < "/proc/$_sw_p/environ" 2>/dev/null | sed -n 's/^STUB_SWEEP_LOG=//p' | head -n 1)
        [ -n "$_sw_log" ] && break
        _sw_p=$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$_sw_p/status" 2>/dev/null)
    done
fi
if [ -z "$_sw_log" ]; then
    _sw_log=@UNATTRIBUTED@
    printf '  parent: %s\n' "$(tr '\0' ' ' < "/proc/$PPID/cmdline" 2>/dev/null)" >> "$_sw_log"
fi
printf '%s %s [cwd %s]\n' "${0##*/}" "$*" "$(pwd)" >> "$_sw_log"
# Drain stdin, as the compiler reads its source: a writer piping source in must not die of SIGPIPE.
[ -t 0 ] || cat > /dev/null 2>&1
STUB
        if [ "$1" = A ]; then echo 'exit 0'
        else echo 'echo "error: stub-sweep stub B refuses every input" >&2'; echo 'exit 1'; fi
    } | sed "s|@UNATTRIBUTED@|$2|" > "$3"
    chmod +x "$3"
}

# A scratch copy of $SRC at $1: a shared clone with the working tree's changes laid over it, or a
# plain copy when $SRC is not the top of a git checkout (a fixture tree).
_sw_copy() {
    _top=$(git -C "$SRC" rev-parse --show-toplevel 2>/dev/null || true)
    if [ -n "$_top" ] && [ "$(cd "$_top" && pwd -P)" = "$(cd "$SRC" && pwd -P)" ]; then
        git clone -q --shared "$SRC" "$1" 2> "$W/clone.err" || { cat "$W/clone.err" >&2; return 1; }
        git -C "$1" remote remove origin 2>/dev/null || true
        # Every path whose working-tree file differs from HEAD — staged or not, a new file in the
        # index included — and the untracked (not ignored) files; then every path deleted against
        # HEAD (`git rm` or a plain rm). `ls-files -m` compares with the INDEX, so a staged change
        # never reached the copy and a staged vacuous gate read GREEN. CHANGELOG [6.7.21]
        { git -C "$SRC" diff -z --name-only --no-renames --diff-filter=d HEAD --
          git -C "$SRC" ls-files -z -o --exclude-standard; } > "$W/overlay.lst" || return 1
        if [ -s "$W/overlay.lst" ]; then
            ( cd "$SRC" && tar --null --ignore-failed-read -T "$W/overlay.lst" -cf - 2>/dev/null ) | ( cd "$1" && tar -xf - ) \
                || return 1
        fi
        git -C "$SRC" diff -z --name-only --no-renames --diff-filter=D HEAD -- | ( cd "$1" && xargs -0 rm -f -- ) || true
    else
        mkdir -p "$1" && cp -R "$SRC/." "$1/" || return 1
    fi
    return 0
}

# The scratch for stub $1: the copy, its tools and stubs, a throwaway CYRIUS_HOME.
_sw_stage() {
    _s=$1; _d="$W/$_s"
    mkdir -p "$_d/inv" "$_d/out" "$_d/rc" "$_d/t" || return 1
    : > "$_d/unattributed"
    _sw_copy "$_d/tree" || { echo "stub-sweep: could not copy $SRC" >&2; return 1; }
    mkdir -p "$_d/tree/build"
    _sw_write_stub "$_s" "$_d/unattributed" "$_d/stub" || return 1
    # The built tools that are not compilers, from --tools (copied after the checkout, so they are
    # newer than every source and nothing rebuilds them with the stub).
    if [ -d "$TOOLS" ]; then
        for _f in "$TOOLS"/*; do
            [ -f "$_f" ] && [ -x "$_f" ] || continue
            _n=${_f##*/}
            case "$_n" in .*) continue ;; esac
            if _sw_is_cc "$_n"; then
                cp "$_d/stub" "$_d/tree/build/$_n"
            else
                cp "$_f" "$_d/tree/build/$_n" 2>/dev/null || true
            fi
        done
    fi
    # Every compiler the copy carries (the tracked cycc, cc5, cycc-native-aarch64) is the stub.
    for _f in "$_d/tree/build"/*; do
        [ -f "$_f" ] || continue
        _sw_is_cc "${_f##*/}" && cp "$_d/stub" "$_f"
    done
    [ -f "$_d/tree/build/cycc" ] || cp "$_d/stub" "$_d/tree/build/cycc"
    chmod +x "$_d/tree/build"/* 2>/dev/null
    # The throwaway home, laid out as install.sh lays one out: versions/<v>/{bin,lib}, bin and lib
    # linking to it, `current` naming it. Its compilers are the stub; its tools the copy's.
    _v=$(tr -d '[:space:]' < "$_d/tree/VERSION" 2>/dev/null)
    [ -n "$_v" ] || _v=0.0.0
    _h="$_d/home"
    mkdir -p "$_h/versions/$_v/bin" || return 1
    cp "$_d/tree/build"/* "$_h/versions/$_v/bin/" 2>/dev/null
    [ -d "$_d/tree/lib" ] && cp -R "$_d/tree/lib" "$_h/versions/$_v/lib"
    mkdir -p "$_h/versions/$_v/lib"
    ln -s "versions/$_v/bin" "$_h/bin" && ln -s "versions/$_v/lib" "$_h/lib" || return 1
    echo "$_v" > "$_h/current"
    echo "$_v" > "$_h/versions/$_v/VERSION"
    return 0
}

# The gates: named, or every registration (check.sh --registry, read in a scratch root of its
# own — check.sh rebuilds its driver first, and that must never touch $SRC).
if [ "$NGATES_ARG" -eq 0 ]; then
    _r="$W/registry"
    mkdir -p "$_r/scripts" "$_r/build" "$_r/programs/checks" "$_r/lib" "$_r/tmp"
    cp "$SRC/scripts/check.sh" "$_r/scripts/" 2>/dev/null && cp "$SRC"/programs/checks/*.cyr "$_r/programs/checks/" 2>/dev/null \
        || { echo "stub-sweep: $SRC has no scripts/check.sh + programs/checks/ to read the registry from" >&2; exit 2; }
    cp "$SRC/VERSION" "$_r/" 2>/dev/null || echo 0.0.0 > "$_r/VERSION"
    : > "$_r/lib/placeholder.cyr"
    printf '#!/bin/sh\nexit 0\n' > "$_r/build/cycc"; printf '#!/bin/sh\nexit 0\n' > "$_r/build/cyrius_check"
    chmod +x "$_r/build/cycc" "$_r/build/cyrius_check"
    touch -d '2038-01-01' "$_r/build/cyrius_check"
    GATES=$( cd "$_r" && env -u CYRIUS_HOME TMPDIR="$_r/tmp" sh scripts/check.sh --registry 2> "$W/registry.err" | LC_ALL=C sort -u ) \
        || { echo "stub-sweep: check.sh --registry failed:" >&2; cat "$W/registry.err" >&2; exit 2; }
fi
printf '%s\n' "$GATES" | grep -v '^$' > "$W/gates.all"
NALL=$(grep -c . "$W/gates.all" || true)
[ "$NALL" -gt 0 ] || { echo "stub-sweep: no gates to run" >&2; exit 2; }

# The gates that cannot run in a scratch copy, by what their CODE (not their comments) runs. One
# pattern per reason; the first that matches names the gate. A remote host needs no pattern: the
# PATH's ssh / scp refuse.
_sw_exclusion() {  # $1 = gate file; prints the reason, or nothing
    # A remark after code is no code either: `unset CYRIUS_POISON   # .. under sh scripts/check.sh too` kept 15
    # gates unmeasured. Dropped only where no quote stands before its `#`, so no command is lost. CHANGELOG [6.7.22]
    _code=$(grep -vE '^[[:space:]]*#' "$1" 2>/dev/null | sed "s/^\([^\"'#]*[[:space:]]\)#.*\$/\1/")
    if printf '%s\n' "$_code" | grep -qE '(^|[^A-Za-z0-9_./-])(sh|bash|exec)[[:space:]][^#]*scripts/(install|verify-store|version-bump)\.sh|(cyrius|\$\{?[A-Za-z_]+\}?)"?[[:space:]]+pulsar([[:space:]]|\)|$)'; then
        echo "runs an install-store writer (scripts/install.sh, verify-store.sh, version-bump.sh or cyrius pulsar)"
    elif printf '%s\n' "$_code" | grep -qE '(^|[^A-Za-z0-9_./-])(sh|bash|exec)[[:space:]][^#]*scripts/(check|release-gate)\.sh'; then
        echo "runs a nested suite (scripts/check.sh or release-gate.sh)"
    elif printf '%s\n' "$_code" | grep -qE '(^|[^A-Za-z0-9_])(pkill|killall)([^A-Za-z0-9_]|$)|pgrep[[:space:]]+-[A-Za-z]*f'; then
        echo "kills processes by a name pattern"
    fi
}

for S in $STUBS; do
    _sw_stage "$S" || { echo "stub-sweep: could not stage the scratch copy for stub $S" >&2; exit 2; }
done
FIRST=$(echo $STUBS | cut -d' ' -f1)
: > "$W/run.lst"; : > "$W/excluded"
_i=0
while IFS= read -r g; do
    _i=$((_i + 1))
    if [ ! -f "$W/$FIRST/tree/$g" ]; then
        echo "stub-sweep: $g is not in the copy" >&2; exit 2
    fi
    _why=$(_sw_exclusion "$W/$FIRST/tree/$g")
    if [ -n "$_why" ]; then printf '%s — %s\n' "$g" "$_why" >> "$W/excluded"; continue; fi
    for S in $STUBS; do printf '%s %s %s\n' "$S" "$_i" "$g" >> "$W/run.lst"; done
done < "$W/gates.all"
NEXCL=$(grep -c . "$W/excluded" || true)
NRUN=$((NALL - NEXCL))

# A gate's PATH (one.sh): first an ssh and an scp that refuse, then the throwaway home's bin/, then
# the caller's PATH without any entry under a `.cyrius` directory (an install store's bin/).
mkdir -p "$W/shim" "$W/run"
for _c in ssh scp; do
    printf '#!/bin/sh\necho "stub-sweep: %s is refused in the sweep — no gate reaches a host" >&2\nexit 255\n' "$_c" > "$W/shim/$_c"
    chmod +x "$W/shim/$_c"
done
PATH0=$(printf '%s\n' "$PATH" | tr ':' '\n' | grep -v '/\.cyrius' | paste -sd: -)
cat > "$W/one.sh" <<'ONE'
S=${1%% *}; _rest=${1#* }; i=${_rest%% *}; g=${_rest#* }
T="$SW_W/$S/t/$i"
mkdir -p "$T/tmp" "$T/home"
_t0=$(date +%s)
rc=0
( cd "$SW_W/$S/tree" && exec env -i PATH="$SW_W/shim:$SW_W/$S/home/bin:$SW_PATH0" HOME="$T/home" TMPDIR="$T/tmp" \
    WINEPREFIX="$T/wine" CYRIUS_HOME="$SW_W/$S/home" CYCC="$SW_W/$S/tree/build/cycc" \
    RUSTUP_HOME="${RUSTUP_HOME:-${HOME:-/nonexistent}/.rustup}" \
    STUB_SWEEP_LOG="$SW_W/$S/inv/$i" USER="${USER:-sweep}" LOGNAME="${LOGNAME:-sweep}" LANG="${LANG:-C.UTF-8}" \
    timeout -k 10 "$SW_TO" sh "$g" ) < /dev/null > "$SW_W/$S/out/$i" 2>&1 &
_p=$!
echo "$_p" > "$SW_W/run/$S.$i.pid"
wait "$_p" || rc=$?
rm -f "$SW_W/run/$S.$i.pid"
echo "$rc $(( $(date +%s) - _t0 ))" > "$SW_W/$S/rc/$i"
rm -rf "$T/tmp" "$T/home"
ONE

echo "stub-sweep: $NALL gate(s) — $NRUN run under stub(s) $STUBS, $NEXCL excluded; $JOBS at once, ${TO}s deadline each (scratch: $W)"
_T0=$(date +%s)
SW_W="$W" SW_TO="$TO" SW_PATH0="$PATH0" xargs -P "$JOBS" -I{} sh "$W/one.sh" {} < "$W/run.lst" &
_SW_POOL=$!
wait "$_SW_POOL" || true
_SW_POOL=""
WALL=$(( $(date +%s) - _T0 ))

# ── the verdict ──────────────────────────────────────────────────────────────────────────────────
RED=0
: > "$W/vacuous"; : > "$W/skipcc"; : > "$W/free"; : > "$W/skipped"; : > "$W/timeout"; : > "$W/unreached"
for S in $STUBS; do
    nC=0; nV=0; nKC=0; nF=0; nK=0; nT=0; nU=0
    while read -r s i g; do
        [ "$s" = "$S" ] || continue
        set -- $(cat "$W/$S/rc/$i" 2>/dev/null || echo "255 0")
        rc=$1; secs=$2
        calls=0; [ -f "$W/$S/inv/$i" ] && calls=$(grep -c . "$W/$S/inv/$i" || true)
        last=$(grep -v '^[[:space:]]*$' "$W/$S/out/$i" 2>/dev/null | tail -n 1 | cut -c1-110)
        if [ "$rc" = 0 ] && [ "$calls" -gt 0 ]; then
            nV=$((nV + 1)); printf '%s %s — %s stub call(s); its last line: %s\n' "$S" "$g" "$calls" "$last" >> "$W/vacuous"
        elif [ "$rc" = 0 ]; then
            nF=$((nF + 1)); printf '%s %s\n' "$S" "$g" >> "$W/free"
        elif [ "$rc" = 77 ] && [ "$calls" -gt 0 ]; then
            # The compiler under test was reached and the gate then said "could not run": the class
            # 6.7.21 turned to FAIL in 27 gates. CHANGELOG [6.7.21]
            nKC=$((nKC + 1)); printf '%s %s — %s stub call(s); its last line: %s\n' "$S" "$g" "$calls" "$last" >> "$W/skipcc"
        elif [ "$rc" = 77 ]; then
            nK=$((nK + 1)); printf '%s %s — %s\n' "$S" "$g" "$last" >> "$W/skipped"
        elif [ "$rc" = 124 ] || [ "$rc" = 137 ]; then
            nT=$((nT + 1)); printf '%s %s — killed at %ss (%s stub call(s))\n' "$S" "$g" "$secs" "$calls" >> "$W/timeout"
        elif [ "$calls" -gt 0 ]; then
            nC=$((nC + 1))
        else
            nU=$((nU + 1)); printf '%s %s — exit %s; its last line: %s\n' "$S" "$g" "$rc" "$last" >> "$W/unreached"
        fi
    done < "$W/run.lst"
    nUA=$(grep -vc '^  parent: ' "$W/$S/unattributed" || true)
    echo "  stub $S: $nC caught, $nV VACUOUS, $nKC SKIPPED after a compiler call, $nF compiler-free, $nK skipped, $nT timed out, $nU not reached, $nUA unattributed call(s)"
    if [ "$nUA" -gt 0 ]; then
        RED=1
        echo "  RED: stub $S received $nUA call(s) no gate could be named for — a vacuous gate could read as compiler-free:"
        sed 's/^/      /' "$W/$S/unattributed" | head -20
    fi
    if [ $((nC + nV + nKC)) -lt "$FLOOR" ]; then
        RED=1
        echo "  RED: stub $S measured $((nC + nV + nKC)) gate(s), under the floor of $FLOOR — the copy stopped gates before any compile"
    fi
done
_sw_list() {  # $1 = file, $2 = heading
    [ -s "$1" ] || return 0
    echo "$2"
    sed 's/^/    /' "$1"
}
_sw_list "$W/vacuous" "  VACUOUS — green with a compiler that does nothing (RED):"
_sw_list "$W/skipcc" "  SKIPPED AFTER A COMPILER CALL — exit 77 once the compiler under test was called; its failing is a FAIL, never a SKIP (RED):"
# A gate is compiler-free when no stub that ran it was ever called.
if [ -s "$W/free" ]; then
    _ns=$(echo $STUBS | wc -w)
    cut -d' ' -f2- "$W/free" | LC_ALL=C sort | uniq -c | awk -v n="$_ns" '$1 == n { print $2 }' > "$W/free.all"
    echo "  COMPILER-FREE — green without calling a compiler under every stub (reported, not red): $(grep -c . "$W/free.all" || true)"
    sed 's/^/    /' "$W/free.all"
    cut -d' ' -f2- "$W/free" | LC_ALL=C sort | uniq -c | awk -v n="$_ns" '$1 != n { print $2 }' > "$W/free.some"
    _sw_list "$W/free.some" "  PARTLY COMPILER-FREE — green without a compiler call under one stub only (its other stub's row above says what it did):"
fi
_sw_list "$W/excluded" "  EXCLUDED — cannot run in a scratch copy (NOT measured):"
_sw_list "$W/skipped" "  SKIPPED — exit 77 in the copy, no compiler called (NOT measured):"
_sw_list "$W/timeout" "  TIMED OUT — not green (NOT measured):"
_sw_list "$W/unreached" "  NOT REACHED — red before any compile in the copy (NOT measured):"
[ -s "$W/vacuous" ] && RED=1
[ -s "$W/skipcc" ] && RED=1
echo "stub-sweep: ${WALL}s wall"
if [ "$RED" = 1 ]; then
    echo "stub-sweep: RED — fix each VACUOUS gate with a premise row (a non-empty output that runs to a sentinel exit or a compared marker); a gate SKIPPED AFTER A COMPILER CALL fails instead (exit 1 naming what did not build)"
    exit 1
fi
echo "stub-sweep: GREEN — no gate passes on a do-nothing compiler (stubs $STUBS)"
exit 0
