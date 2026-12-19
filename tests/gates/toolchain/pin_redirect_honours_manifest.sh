#!/bin/sh
# Gate: a consumer's `cyrius = "X.Y.Z"` pin is HONOURED even when src/main.cyr exists (v6.5.37).
#
# THE DEFECT. `_try_redirect_to_pinned()` decided "am I the cyrius source repo?" with
# `file_exists("src/main.cyr")` and returned early — skipping the pin redirect — when that
# file was present. But `src/main.cyr` is the entry point `cyrius init` GENERATES, so the
# test was true for essentially every cyrius project and the manifest pin was silently
# ignored ecosystem-wide. Measured on 6.5.36, one file's difference in the same repo:
#
#     pinned 6.3.35, no src/main.cyr  ->  cyrius 6.3.35                              (honoured)
#     pinned 6.3.35, + src/main.cyr   ->  cyrius 6.5.36
#                                          "manifest-pin: 6.3.35 (drift — wrapper is 6.5.36)"
#
# ⭐ WHY IT SURVIVED SO LONG: the tool PRINTED the pin it was ignoring, and labelled the
# mismatch "drift". Drift reads as a stale manifest — a consumer problem — so every symptom
# pointed away from the redirect. A gate that only checked `--version` in the cyrius repo
# would never see it; the bug needs a CONSUMER tree with the generated entry point present.
#
# ⚠ THIRD OCCURRENCE OF ONE SHAPE. The same `src/main.cyr` ≠ cyrius-repo conflation was
# fixed in `cyrius audit` (v6.0.1, again v6.4.63) and in `_dep_find_stdlib_dir` (v6.5.25,
# the bote/agnosai/majra filing). The v6.5.25 fix note said outright that
# `_dep_is_cyrius_source_repo()` "exists precisely for this ... never a filename probe" —
# and it was still not applied here. This gate exists so the shape cannot come back a
# fourth time in this function.
#
# Blast radius measured before landing: of ~180 sibling repos, 94 begin honouring a pin
# they had been ignoring and all 94 have that version installed; 0 would hit the
# "pinned version is not installed" hard error.
#
# 6.7.22: the pinned version is a stand-in in this gate's own home. It was any other version installed on the
# box, so with one installed axes 1 and 3 did not run and the gate was a SKIP.
#
# MUTATION (programs/dev/mutate.cyr runs these): the filename probe back; the name matched as a prefix; the
# cyrius repo redirected like any other.
# mutant: filename_probe cbt/cyrius.cyr _try_redirect_to_pinned "if (_dep_is_cyrius_source_repo() == 1) { return 0; }" => "if (file_exists(\"src/main.cyr\") == 1) { return 0; }" -> "axis 1: consumer with src/main.cyr"
# mutant: name_prefix cbt/deps/lock.cyr _dep_is_cyrius_source_repo "return streq(nm, \"cyrius\");" => "return memeq(nm, \"cyrius\", 6);" -> "axis 3: 'cyrius-x'"
# mutant: no_exemption cbt/cyrius.cyr _try_redirect_to_pinned "if (_dep_is_cyrius_source_repo() == 1) { return 0; }" => "" -> "axis 2: a repo named 'cyrius' tried to redirect"
# CHANGELOG [6.7.22]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYRIUS=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
[ -x "$CYRIUS" ] || { echo "FAIL: pin_redirect_honours_manifest: no CLI at $CYRIUS"; exit 1; }
VER=$(cat "$ROOT/VERSION")
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: pin_redirect_honours_manifest: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: pin_redirect_honours_manifest: $1"; exit 1; }

# This gate's own home, holding the version the fixtures pin: a stand-in whose `cyrius` says which one it
# is. The redirect is an execve of versions/<pin>/bin/cyrius, so what it lands on needs no more.
OTHER=0.0.2
CYRIUS_HOME="$WORK/home"; export CYRIUS_HOME
unset CYRIUS_RESOLVED
mkdir -p "$CYRIUS_HOME/versions/$OTHER/bin"
printf '#!/bin/sh\necho "cyrius %s"\n' "$OTHER" > "$CYRIUS_HOME/versions/$OTHER/bin/cyrius"
chmod +x "$CYRIUS_HOME/versions/$OTHER/bin/cyrius"

mk() {  # mk <dir> <package-name> <pin> <with-src-main>
    mkdir -p "$WORK/$1"
    printf '[package]\nname = "%s"\nversion = "0.1.0"\ncyrius = "%s"\n' "$2" "$3" > "$WORK/$1/cyrius.cyml"
    if [ "$4" = "yes" ]; then
        mkdir -p "$WORK/$1/src"
        echo 'fn main() { return 0; }' > "$WORK/$1/src/main.cyr"
    fi
}

# ── axis 1: THE FIX — a consumer WITH src/main.cyr honours its pin ───────────────
mk a probe "$OTHER" yes
# awk reads the whole --version output: a `head -1` closed the pipe early and the CLI's SIGPIPE
# (141) ended the gate under pipefail before any axis ran
GOT=$(cd "$WORK/a" && "$CYRIUS" --version 2>/dev/null | awk 'NR == 1 { print $2 }')
[ "$GOT" = "$OTHER" ] || fail "axis 1: consumer with src/main.cyr reported '$GOT', expected the pinned '$OTHER' — the redirect was skipped"

# ── axis 1b: control — the same tree WITHOUT src/main.cyr already worked ─────────
# If this ever diverges from axis 1, the identity test has started depending on a
# file again, which is the whole defect class.
mk b probe "$OTHER" no
GOTB=$(cd "$WORK/b" && "$CYRIUS" --version 2>/dev/null | awk 'NR == 1 { print $2 }')
[ "$GOTB" = "$OTHER" ] || fail "axis 1b: control reported '$GOTB', expected '$OTHER'"
[ "$GOT" = "$GOTB" ] || fail "axis 1b: presence of src/main.cyr changed the result ($GOT vs $GOTB) — the conflation is back"

# ── axis 3: exact-name match — `cyrius-x` must NOT count as the cyrius repo ──────
# _dep_is_cyrius_source_repo matches [package].name exactly. A prefix/substring test
# would silently exempt every cyrius-* project from pinning.
mk c cyrius-x "$OTHER" yes
GOTC=$(cd "$WORK/c" && "$CYRIUS" --version 2>/dev/null | awk 'NR == 1 { print $2 }')
[ "$GOTC" = "$OTHER" ] || fail "axis 3: 'cyrius-x' reported '$GOTC' — it was wrongly treated as the cyrius source repo"

# ── axis 2: ANTI-VACUOUS — a repo named `cyrius` still SKIPS the redirect ────────────
# This is what fails if the guard is deleted rather than corrected: its pin is not installed, so a
# redirect ends in "not installed", not in another version's output.
mk d cyrius "0.0.1-absent" yes
set +e
OUT=$(cd "$WORK/d" && "$CYRIUS" --version 2>&1); RC=$?
set -e
[ "$RC" -eq 0 ] || fail "axis 2: a repo named 'cyrius' tried to redirect (exit $RC): $OUT"
GOTD=$(printf '%s' "$OUT" | awk 'NR == 1 { print $2 }')
[ "$GOTD" = "$VER" ] || fail "axis 2: repo named 'cyrius' reported '$GOTD', expected the running $VER"

echo "PASS: pin_redirect_honours_manifest (4 axes: pin honoured with src/main.cyr, control, exact-name, cyrius-repo exempt)"
