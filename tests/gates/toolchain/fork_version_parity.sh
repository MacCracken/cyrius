#!/bin/sh
# FORK-PARITY AXIS — every src/main*.cyr driver answers `--version`.
#
# WHY THIS IS AN AXIS AND NOT A TEST LIST (v6.6.6): four of the seven drivers
# (main_aarch64.cyr, main_aarch64_native.cyr, main_aarch64_macho.cyr,
# main_cx.cyr) had NO `--version` arm, and main_x86_macho.cyr had no
# command-line scan at all. cycc's fall-through for an unrecognised invocation
# is "compile stdin", so on an ARM install `cycc --version` compiled EMPTY input
# and wrote a 65,888-byte ELF to stdout with exit 0 — and the `[custom.cyrius]`
# STARSHIP PROMPT SEGMENT scripts/install.sh installs runs
# `cycc --version | awk '{print $2}'` whenever the shell is inside a cyrius
# project, so the prompt showed a field of that binary as the toolchain version.
# (The installer itself never reads `cycc --version`; this header said it did
# until the review corrected it.) Nothing noticed, because no gate ever ran a
# fork's compiler with a flag.
#
# The fork list is DERIVED from the tree (src/main*.cyr), never written down
# here, so an eighth driver cannot be added without handling --version.
#
# Rows:
#   static   — every derived fork writes a _VERSION_STR_* to fd 1 and exits.
#   runtime  — each fork's BUILT compiler is run where it can run on this host:
#              x86-Linux directly, aarch64 under qemu-aarch64, PE under wine
#              (tests/gates/drivers.inc: `drv_legs`). The Mach-O drivers cannot
#              execute on Linux; they are built and their output is checked to be
#              a real Mach-O (this is NOT hardware verification — the release
#              gate's cross-OS leg is).
#   expected — the version is read from the VERSION file, a DIFFERENT source
#              from the string compiled into the binary (src/version_str.cyr).
#   negative — --version output must be the version line, not a binary: no ELF
#              / MZ / CYX magic, and exactly one line.
#
# MUTATION LEDGER (v6.6.6, run against scratch trees, never the repo):
#   real tree                                                          -> GREEN
#     10 rows, 5.4 s wall
#   pre-fix src (git archive HEAD src, i.e. the four forks with no arm) -> RED
#     "FAIL: static: src/main_aarch64.cyr never references a _VERSION_STR_*"
#   fixed src, cx's "--ve" test flipped 118 -> 119 (static write intact) -> RED
#     "FAIL: runtime cx (main_cx.cyr): --version wrote 24 bytes of CYX magic
#      (compiled empty stdin)"
#   fixed src, main_aarch64.cyr's test flipped 118 -> 119               -> RED
#     "FAIL: runtime aarch64 host cross (main_aarch64.cyr): --version wrote
#      65888 bytes of ELF (compiled empty stdin)"
#   The last two matter: they are the mutants a grep-only gate would pass.
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: fork_version_parity: no compiler at $CC"; exit 77; }
[ -f VERSION ] || { echo "SKIP: VERSION missing"; exit 77; }
VER=$(cat VERSION)
[ -n "$VER" ] || { echo "FAIL: VERSION is empty"; exit 1; }

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fork_version_parity: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $T, never the user's ~/.wine: its one wineserver is shared by
# every concurrent check.sh on the box. The EXIT kill is scoped to THIS prefix and also removes
# its server socket dir (/tmp/.wine-<uid>/server-<dev>-<ino>). CHANGELOG [6.6.16]
# 6.6.17: wine's own HOME and XDG_CACHE_HOME are under $T too (drivers.inc puts them there) — a fresh
# prefix writes $HOME/.cache (mesa shader caches) — and `wineserver -k` leaves the server dir behind, so
# _wine_down removes it. CHANGELOG [6.6.17]
WP="$T/wine"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT

# ── the derived fork list ────────────────────────────────────────────────
FORKS=$(find src -maxdepth 1 -name 'main*.cyr' | sort)
NF=$(printf '%s\n' "$FORKS" | grep -c '\.cyr$' || true)
# Floor: the drivers that existed when the axis landed. A fork REMOVED without
# updating this number is as much a regression as one added without --version.
if [ "$NF" -lt 7 ]; then
    echo "FAIL: only $NF src/main*.cyr drivers found (floor 7) — did the glob break?"
    exit 1
fi

# ── static axis: every fork prints a version string ──────────────────────
for f in $FORKS; do
    if ! grep -q '_VERSION_STR_' "$f"; then
        echo "FAIL: static: $f never references a _VERSION_STR_* (src/version_str.cyr)"
        exit 1
    fi
    # Reference is not enough — an `include` mentions the file. Require an
    # actual write of the string to fd 1.
    # v6.6.6 INTEGRATION: the write may be the raw `syscall(SYS_WRITE, 1, …)` or the
    # checked `_write_out_all(…)` helper the output-write bite added in the same release
    # (a short write of the version string is an error too). Either is a write to fd 1;
    # neither is a mere `include` mention, which is what this axis exists to reject.
    if ! grep -qE '(syscall\(SYS_WRITE, 1, _VERSION_STR_|_write_out_all\(_VERSION_STR_)' "$f"; then
        echo "FAIL: static: $f has no _VERSION_STR_ write to fd 1 — \`cycc --version\` there"
        echo "      falls through to \"compile stdin\" and emits a BINARY on stdout"
        exit 1
    fi
done
echo "  static: $NF/$NF drivers write a version string"

# ── runtime helper ───────────────────────────────────────────────────────
# $1 = row label, $2.. = the command that runs the built compiler.
# Asserts: exit 0, single line, field 2 == $VER, no executable magic.
assert_version() {
    label=$1
    shift
    out="$T/out.$$"
    rc=0
    "$@" --version < /dev/null > "$out" 2> "$T/err.$$" || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "FAIL: runtime $label: --version exited $rc"
        head -3 "$T/err.$$" || true
        return 1
    fi
    bytes=$(wc -c < "$out" | tr -d ' ')
    if [ "$bytes" -eq 0 ]; then
        echo "FAIL: runtime $label: --version produced no output"
        return 1
    fi
    magic=$(od -An -N4 -tx1 "$out" | tr -d ' \n')
    case "$magic" in
        7f454c46*) echo "FAIL: runtime $label: --version wrote $bytes bytes of ELF (compiled empty stdin)"; return 1 ;;
        4d5a*)     echo "FAIL: runtime $label: --version wrote $bytes bytes of PE/MZ (compiled empty stdin)"; return 1 ;;
        cffaedfe*) echo "FAIL: runtime $label: --version wrote $bytes bytes of Mach-O (compiled empty stdin)"; return 1 ;;
        435958*)   echo "FAIL: runtime $label: --version wrote $bytes bytes of CYX magic (compiled empty stdin)"; return 1 ;;
    esac
    lines=$(wc -l < "$out" | tr -d ' ')
    if [ "$lines" -ne 1 ]; then
        echo "FAIL: runtime $label: --version printed $lines lines (want exactly 1)"
        return 1
    fi
    got=$(awk '{print $2}' < "$out")     # the field the installed starship prompt reads
    if [ "$got" != "$VER" ]; then
        echo "FAIL: runtime $label: --version field 2 is '$got', VERSION says '$VER'"
        return 1
    fi
    echo "  runtime $label: $(tr -d '\n' < "$out")"
    return 0
}

# Every driver this box can run (tests/gates/drivers.inc): the compiler $CC makes of it, and the one it makes
# of itself for the system it writes for — cycc.exe under wine, the aarch64 cycc_aarch64 under qemu-aarch64.
mkdir "$T/cc"
export WINEPREFIX="$WP"
drv_legs "$T/cc" || { echo "FAIL: build: $DRV_WHY"; exit 1; }
while IFS='|' read -r l c d; do
    assert_version "$l (src/$d.cyr)" "$c" || exit 1
done < "$T/cc/legs"
sed 's/^/  SKIP (named): not executed: /' "$T/cc/legs.skip"
GATE_SKIPS=$((${GATE_SKIPS:-0} + $(grep -c . "$T/cc/legs.skip" || true)))
# One more on Windows: the cx driver built as a PE.
if drv_runs main_win; then
    if ! CYRIUS_TARGET_WIN=1 "$CC" < src/main_cx.cyr > "$T/cc/cx.exe" 2> "$T/b.err"; then
        echo "FAIL: build src/main_cx.cyr as a PE failed: $(head -1 "$T/b.err")"; exit 1
    fi
    assert_version "cx@wine (src/main_cx.cyr)" drv_run main_win "$T/cc" "$T/cc/cx.exe" || exit 1
fi

# The drivers of another system's own compiler. Nothing here can execute a Mach-O, so the runtime
# proof for these is the release gate's cross-OS leg on ecb/ach. Here: they must BUILD, as CI builds
# them, and the output must be a real Mach-O, so a driver that stopped compiling after a --version
# change is caught.
nm=0
for d in $(drivers here=none); do
    drv_image "$d" "$T/cc" "$T/$d.img" || { echo "FAIL: build: $DRV_WHY"; exit 1; }
    mg=$(od -An -N4 -tx1 "$T/$d.img" | tr -d ' \n')
    case $(drv "$d" target) in
        macho-*) if [ "$mg" != "cffaedfe" ]; then echo "FAIL: src/$d.cyr's image is not a Mach-O (magic $mg)"; exit 1; fi ;;
        *) echo "FAIL: src/$d.cyr writes $(drv "$d" target), whose magic this gate does not know"; exit 1 ;;
    esac
    nm=$((nm + 1))
done
echo "  built: $nm drivers of another system (executed there by the release gate, not here)"

if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: fork_version_parity — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: all $NF src/main*.cyr drivers answer --version with $VER$DRV_NOTYET_SAID"
exit 0
