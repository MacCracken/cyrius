#!/bin/sh
# Gate: a wrapper resolves the cycc SITTING BESIDE IT, so a version pin binds the compiler too
# (v6.5.42).
#
# THE DEFECT. `find_tools()` derived `cycc` from `$CYRIUS_HOME`/`$HOME` and NOTHING else, so
# `~/.cyrius/versions/6.5.32/bin/cyrius` resolved `~/.cyrius/bin/cycc` — the CURRENT compiler —
# while its own sibling `versions/6.5.32/bin/cycc` sat right there. A versioned toolchain
# therefore compiled with whatever cycc happened to be installed, and a manifest pin was not
# binding on the compiler at all. Proven semantically rather than cosmetically: a program built
# through the 6.5.32 wrapper produced output byte-identical to cycc 6.5.39's and exercised
# 6.5.39 semantics on a discriminator built from the v6.5.36 enum Critical.
#
# ⚠ v6.5.37 made this STRICTLY WORSE rather than adjacent. It fixed `_try_redirect_to_pinned`
# so the pin redirect fires for essentially every consumer — meaning consumers reliably got the
# pinned WRAPPER and the CURRENT COMPILER. The mismatch became the default path, not a corner.
#
# ⛔ AXIS 2 IS THE ONE THAT MATTERS MOST and it guards a fix in the opposite direction. v6.5.37
# also made `./build/cycc` win INSIDE the cyrius source repo, because otherwise every
# wrapper-driven gate compiles the corpus with the last RELEASED compiler and a compiler change
# cannot be tested through the wrapper at all. The sibling branch is ordered deliberately AFTER
# that one; put it first and this repo's own test suite silently stops testing the new compiler.
#
# ⚠ AXIS 3: invoked bare off $PATH there is no path in argv(0). A wrapper with no cycc beside it must fall
# through to the installed toolchain, NOT guess from the CWD.
# AXIS 4 (6.8.8): one with a cycc beside it takes that one, as by its path: with versions/<v>/bin first in PATH a bare
# `cyrius` compiled with ~/.cyrius/bin/cycc, another version's. The pin of a project still wins (axis 5), and Linux says
# which file the program is when argv(0) lies about it (axis 4b: PATH has another wrapper of the name).
#
# Re-run by programs/dev/mutate.cyr (6.7.22): the sibling never looked for; the sibling ahead of the source repo's
# ./build/cycc; a wrapper with no path in argv(0) taking the CWD for its directory. The last one SURVIVED until
# axis 3's project held a cycc of its own: there was nothing for the guess to find.
# mutant: no_sibling cbt/core.cyr find_tools "if (file_exists(_cand) == 1) { _sib_cc = _cand; }" => "" -> "axis 1: a versioned wrapper resolved"
# mutant: sibling_first cbt/core.cyr find_tools "if (file_exists(\"./build/cycc\") == 1 && _dep_is_cyrius_source_repo() == 1) {" => "if (_sib_cc == 0 && file_exists(\"./build/cycc\") == 1 && _dep_is_cyrius_source_repo() == 1) {" -> "axis 2: inside the cyrius source repo"
# mutant: cwd_guess cbt/core.cyr _wrapper_self "    return path_which(a0);" => "    return \"./cyrius\";" -> "axis 3b: "
# mutant: bare_name_has_no_place cbt/core.cyr _wrapper_dir "        a0 = _wrapper_self(a0);" => "        a0 = 0;" -> "axis 3c: "
# mutant: path_is_believed cbt/core.cyr _wrapper_self "    if (n > 0) { store8(buf + n, 0); return buf; }\n" => "" -> "axis 4b: "
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac   # axis 3b builds in a directory of its own
[ -x "$CC" ] || { echo "FAIL: wrapper_resolves_sibling_cycc: no compiler at $CC"; exit 1; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: wrapper_resolves_sibling_cycc: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: wrapper_resolves_sibling_cycc: $1"; exit 1; }

# Build the wrapper from source with that compiler directly — never the installed `cyrius`,
# which in a scratch dir is the LAST RELEASE and would test the wrong binary (a mistake made
# four separate times during v6.5.37).
( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$WORK/cyrius" ) 2>/dev/null \
    || fail "could not build cbt/cyrius.cyr"
chmod +x "$WORK/cyrius"

mkdir -p "$WORK/versions/9.9.9/bin" "$WORK/home/bin" "$WORK/proj" "$WORK/pathdir"
cp "$WORK/cyrius" "$WORK/versions/9.9.9/bin/cyrius"
cp "$CC" "$WORK/versions/9.9.9/bin/cycc"      # the sibling
cp "$CC" "$WORK/home/bin/cycc"                # the "installed" one
cp "$WORK/cyrius" "$WORK/pathdir/cyrius"
cp "$CC" "$WORK/proj/cycc"                    # the one a guess from the CWD would find (axis 3; 6.7.22)

# ── anti-vacuous: the two candidate paths must be DISTINGUISHABLE ──────────────────
# If `which` could only ever print one path, axes 1 and 3 would agree for the wrong reason.
[ "$WORK/versions/9.9.9/bin/cycc" != "$WORK/home/bin/cycc" ] || fail "fixture paths collapsed"

# ── axis 1: a versioned wrapper picks its SIBLING, not $CYRIUS_HOME/bin ────────────
W1=$( cd "$WORK/proj" && CYRIUS_HOME="$WORK/home" "$WORK/versions/9.9.9/bin/cyrius" which 2>&1 | head -1 )
[ "$W1" = "$WORK/versions/9.9.9/bin/cycc" ] \
    || fail "axis 1: a versioned wrapper resolved '$W1', expected its sibling '$WORK/versions/9.9.9/bin/cycc' — a version pin still does not bind the compiler"

# ── axis 2: REGRESSION GUARD — in the cyrius source repo, ./build/cycc still wins ──
W2=$( cd "$ROOT" && CYRIUS_HOME="$WORK/home" "$WORK/versions/9.9.9/bin/cyrius" which 2>&1 | head -1 )
[ "$W2" = "./build/cycc" ] \
    || fail "axis 2: inside the cyrius source repo the wrapper resolved '$W2', expected './build/cycc' — v6.5.37's in-repo fix has been re-broken and this repo's wrapper-driven gates are now testing the last RELEASED compiler"

# ── axis 3: bare-name off $PATH falls through rather than guessing ─────────────────
W3=$( cd "$WORK/proj" && PATH="$WORK/pathdir:$PATH" CYRIUS_HOME="$WORK/home" cyrius which 2>&1 | head -1 )
[ "$W3" = "$WORK/home/bin/cycc" ] \
    || fail "axis 3: invoked bare off \$PATH the wrapper resolved '$W3', expected the installed '$WORK/home/bin/cycc' — it has no cycc beside it and must not guess"

# ── axis 3b: ... and with nothing that says where the program is (no /proc, no PATH hit) it does not guess either ─────
# A build whose /proc path is one that no system has stands in for a host without it.
sed 's|"/proc/self/exe"|"/proc/self/no-such-link"|' "$ROOT/cbt/core.cyr" > "$WORK/core.cyr"
cmp -s "$WORK/core.cyr" "$ROOT/cbt/core.cyr" && fail "axis 3b: cbt/core.cyr no longer reads /proc/self/exe"
mkdir -p "$WORK/tree" && cp -r "$ROOT/cbt" "$ROOT/lib" "$WORK/tree/" && mkdir -p "$WORK/tree/src" && cp -r "$ROOT/src/." "$WORK/tree/src/"
cp "$WORK/core.cyr" "$WORK/tree/cbt/core.cyr"
( cd "$WORK/tree" && "$CC" < cbt/cyrius.cyr > "$WORK/noproc" ) 2>/dev/null || fail "axis 3b: the wrapper without /proc does not build"
chmod +x "$WORK/noproc"
mkdir -p "$WORK/np/bin" && cp "$WORK/noproc" "$WORK/np/bin/cyrius" && cp "$CC" "$WORK/np/bin/cycc"
cp "$WORK/noproc" "$WORK/proj/cyrius"
W3b=$( cd "$WORK/proj" && PATH="/usr/bin:/bin" CYRIUS_HOME="$WORK/home" bash -c "exec -a cyrius '$WORK/np/bin/cyrius' which" 2>&1 | head -1 )
[ "$W3b" = "$WORK/home/bin/cycc" ] \
    || fail "axis 3b: with nothing to say where the program is the wrapper resolved '$W3b', expected the installed '$WORK/home/bin/cycc'"
W3c=$( cd "$WORK/proj" && PATH="$WORK/np/bin:/usr/bin:/bin" CYRIUS_HOME="$WORK/home" cyrius which 2>&1 | head -1 )
[ "$W3c" = "$WORK/np/bin/cycc" ] \
    || fail "axis 3c: without /proc the PATH entry that has the wrapper gives '$W3c', expected its sibling '$WORK/np/bin/cycc'"

# ── axis 4: a bare name off $PATH takes the cycc beside the wrapper it is ──────────
W4=$( cd "$WORK/proj" && PATH="$WORK/versions/9.9.9/bin:$PATH" CYRIUS_HOME="$WORK/home" cyrius which 2>&1 | head -1 )
[ "$W4" = "$WORK/versions/9.9.9/bin/cycc" ] \
    || fail "axis 4: versions/9.9.9/bin first in PATH: a bare cyrius resolved '$W4', expected the cycc beside it"
W4b=$( cd "$WORK/proj" && PATH="$WORK/np/bin:$PATH" CYRIUS_HOME="$WORK/home" bash -c "exec -a cyrius '$WORK/versions/9.9.9/bin/cyrius' which" 2>&1 | head -1 )
[ "$W4b" = "$WORK/versions/9.9.9/bin/cycc" ] \
    || fail "axis 4b: started by its path under the bare name, with another wrapper in PATH, it resolved '$W4b'"

# ── axis 5: the project's pin wins over the wrapper that PATH gives ────────────────
mkdir -p "$WORK/home/versions/8.8.8/bin" "$WORK/pinned"
printf '#!/bin/sh\necho "the pinned wrapper"\n' > "$WORK/home/versions/8.8.8/bin/cyrius"; chmod +x "$WORK/home/versions/8.8.8/bin/cyrius"
printf '[package]\nname = "pinned"\nversion = "0.1.0"\ncyrius = "8.8.8"\n' > "$WORK/pinned/cyrius.cyml"
W5=$( cd "$WORK/pinned" && PATH="$WORK/versions/9.9.9/bin:$PATH" CYRIUS_HOME="$WORK/home" cyrius which 2>&1 | head -1 )
[ "$W5" = "the pinned wrapper" ] || fail "axis 5: a project that pins 8.8.8 ran '$W5', expected 8.8.8's wrapper"

echo "PASS: wrapper_resolves_sibling_cycc (the cycc beside the wrapper, by its path and by its bare name; ./build/cycc still wins in-repo; the pin of a project wins; no guess)"
