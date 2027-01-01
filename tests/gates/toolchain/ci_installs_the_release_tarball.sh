#!/bin/sh
# ci_installs_the_release_tarball.sh — 6.7.7. scripts/ci.sh installs the x86_64-linux tarball
# release.yml ACTUALLY publishes, and the gate builds that tarball with release.yml's own package
# step instead of a layout written by hand.
#
# ⛔ THE DEFECT. release.yml's "Package x86_64 tarball" step packs ONE top-level directory,
# `tar czf "${STAGE}.tar.gz" "$STAGE"` with STAGE=cyrius-<v>-x86_64-linux (bin/, lib/,
# programs/cyrius-init-templates/, scripts/cyriusly, VERSION, the two LICENSE files, install.sh). ci.sh untarred
# that straight into $CYRIUS_HOME and then linked $CYRIUS_HOME/versions/<v>/bin/* — a layout no
# release has ever had — so every real install left the tree at $CYRIUS_HOME/cyrius-<v>-x86_64-linux/,
# linked nothing and failed "cycc not found". It read green because the two gates that ran ci.sh
# (release_verify_private_temp.sh, install_signature_required.sh) fed it a FABRICATED tarball in
# the versions/<v>/ shape the script expected: a check that shares a defect with what it checks.
#
# ⭐ THE TARBALL HERE IS release.yml's. The step's `run:` body is read out of the workflow and run
# under `bash -e` (GitHub's default `run:` shell) in a scratch checkout holding what it reads — the
# tree's cyrius.cyml, VERSION, the two LICENSE files, scripts/, lib/, src/, cbt/, programs/, bootstrap/asm, and a
# build/ that release.yml's own "Build tools" step fills from them with $CYCC (6.8.2; stubs but for
# the compiler and the CLI before), so every binary the gate installs is the one a release ships. A
# change to the packaging is a change to what this gate installs. A stub curl serves the step's dist/
# as the release host; no network, throwaway HOME / CYRIUS_HOME / TMPDIR, never the live store. Off
# x86_64 Linux the compiler cannot run: build/ holds stubs, and the axes that run a binary say so.
#
# AXES
#   1  ANTI-VACUOUS: the package step was found in release.yml, ran green, and produced
#      dist/cyrius-<v>-x86_64-linux.tar.gz (+ .sha256) whose every entry sits under that one
#      top-level directory.
#   2  ci.sh installs it, under `sh` and under `bash -eo pipefail`: exit 0, "cycc:  ok"; every
#      file of the tarball's bin/ lands byte-identical in versions/<v>/bin and resolves through
#      $CYRIUS_HOME/bin; versions/<v>/lib is the tarball's stdlib (syscalls.cyr present — what the
#      CLI's pinned-stdlib probe checks); versions/<v>/programs/cyrius-init-templates and
#      versions/<v>/scripts/cyriusly are the tree's; versions/<v>/VERSION and current name <v>;
#      nothing is left at $CYRIUS_HOME/cyrius-<v>-x86_64-linux and nothing in TMPDIR.
#   3  the INSTALLED cycc (through $CYRIUS_HOME/bin) compiles `var x = 42;` to a program that
#      exits 42 (x86_64 Linux hosts).
#   4  a tarball that is not release-shaped is REFUSED by name — non-zero, no cycc linked, no
#      `current`: the fabricated versions/<v>/ layout the old gates built, and a
#      cyrius-<v>-x86_64-linux/ with bin/ but no lib/ (install.sh refuses that one too).
#      6.8.4: so are an empty bin/, an empty lib/, and a bin/ with no cycc or no cyrius in it, on a
#      machine with no home yet (none is made) and over an earlier version (no versions/<v>,
#      `current` and the compiler as they were). An empty bin/ went through: `cycc:  ok`, exit 0,
#      current = <v>, and the earlier compiler still answered. scripts/install.ps1 did the same;
#      it is read here (its two refusals stand before the first directory it makes), and
#      scripts/cass-install-gate.ps1 runs four such stages on real Windows, and looks at what is
#      left in %TEMP% (every install left the unpacked archive there).
#   5  over a home install.sh made — $CYRIUS_HOME/bin and lib DIRECTORY links into versions/<old>
#      (`_switch_active`) — under `sh` and `bash -eo pipefail`: exit 0; versions/<old> keeps exactly
#      its entries, each a regular file byte-identical to before (never a link into the new slot);
#      every tarball bin resolves through $CYRIUS_HOME/bin and $CYRIUS_HOME/lib is the new stdlib.
#   6  (6.7.9) on the FRESH home of axis 2, in both shells: $CYRIUS_HOME/lib is a link naming
#      versions/<v>/lib (it was never created — install.sh's `_switch_active` makes it, ci.sh's
#      plain-bin branch did not), and the INSTALLED cyrius builds a project whose cyrius.cyml has
#      no `cyrius =` pin and `[deps] stdlib = ["string", "syscalls"]` — the stdlib found through
#      $CYRIUS_HOME/lib, `_dep_find_stdlib_dir` fallback (c) — to a program exiting 6.
#   7  (6.7.9) over a plain-bin home whose lib already exists, in both shells: a link into
#      versions/<old> (the home ci.sh itself leaves, re-installed at a newer version) and a legacy
#      REAL directory: $CYRIUS_HOME/lib becomes a link naming versions/<v>/lib, versions/<old>
#      keeps exactly its entries, every tarball bin resolves through $CYRIUS_HOME/bin.
#   8  (6.7.9) the package step ships every script cyrius.cyml's [release] lists (read here by a
#      reader of the gate's own, its count checked against the step's) into the tarball's bin/,
#      executable and byte-identical to scripts/shims/<s> when that exists, else scripts/<s> —
#      cyrius-repl.sh, the CLI's repl shim, was never in a tarball — and the INSTALLED `cyrius repl`
#      (axis 2's sh home) runs it and evaluates `return 6 * 7;` to "= 42". On a fixture checkout: a
#      name in both places ships the shims/ copy (install.sh's order), a scripts/-only name ships,
#      and a listed name in neither place fails the step, naming it, with no tarball.
#   9  (6.7.10) every [release] cross_bins entry but cycc-native-aarch64 (the aarch64-HOSTED
#      compiler; the aarch64 tarball ships its own cycc) is built by a release.yml line ending
#      `> ./build/<bin>` and is in the tarball's bin/, byte-identical to build/'s copy. cycc_cx was
#      listed and built by install.sh but never packed — a tarball install had cxvm and no cx
#      compiler (found by sakshi 2.5.9's cx CI lane).
#   10 (6.8.2) in both of axis 2's homes the INSTALLED cyrius builds a two-line program with
#      --riscv64: a RISC-V ELF (e_machine 243) that qemu-riscv64 runs to its exit code. Without qemu
#      the bytes are read and the run is named as left out.
#   11 (6.8.2) release.yml's "Verify x86_64 binary" step passes over what its "Build tools" step
#      built, and fails naming cycc_riscv64 for one that is an empty file, and for an x86-64 compiler
#      in its place (it runs, and writes x86-64).
#   12 (6.8.2) nothing that did not build ships: a tool or a cross compiler whose source does not
#      compile fails the Build tools step, a listed bin with no source fails it by name, and any one
#      binary missing from build/ fails the package step, naming it, with no tarball. Each compile
#      stood left of an `&&`, where `bash -e` goes on, and most copies behind `[ -f ] &&`: an archive
#      could ship with an empty compiler, or without one.
#   13 (6.8.4) the archive's CLI is started before versions/<v> is made: for one that is an ELF for no
#      machine ci.sh exits 1 and makes nothing, no home either; it names the machine and install.sh,
#      and on x86_64 Linux, where neither helps, the reason. It ended in `cyrius: ok`, exit 0, on an
#      aarch64 machine. The CLI is started in the home (TMPDIR may be noexec) and outside the
#      caller's project: in one whose pin is not installed ci.sh installs, and says the version.
#
# MUTATION LEDGER (6.7.7, measured: this gate run from a scratch root carrying a mutated copy)
#   a. the 6.7.6 ci.sh verbatim                 -> axis 2 RED in both shells (exit 1, "cycc not
#                                                  found"), both axis-4 rows RED (the fabricated
#                                                  tarball INSTALLS, exit 0); axis 3 needs axis 2;
#                                                  axis 5 RED (exit 0, the OLD binaries and stdlib
#                                                  still active, current = <v>)
#   b. a half fix: still extracted into the home,  -> axis 2 RED (no versions/<v>/bin, lib,
#      linking $CYRIUS_HOME/cyrius-<v>-…/bin/*        templates, twin or VERSION; the tree left
#                                                  in the home), axis 4 RED (no-lib installs)
#   c. the templates copy dropped               -> axis 2 RED (both shells)
#   d. the shell-twin copy dropped              -> axis 2 RED (both shells)
#   e. the release-shape check dropped          -> axis 4 RED (both rows: refused, but by a cp
#                                                  error that names nothing)
#   f. only its `lib` half dropped              -> axis 4 RED (the no-lib row)
#   g. the stdlib copy dropped                  -> axis 2 RED (both shells)
#   h. release.yml's x86_64 STAGE renamed       -> RED before any install: the tarball is no
#                                                  longer the cyrius-<v>-x86_64-linux ci.sh fetches
#   i. the per-file `ln -sf` loop for every     -> axis 5 RED in both shells: every bin of the
#      home (the first cut of this fix)            tarball written into versions/<old>/bin, its cycc
#                                                  and cyrius now LINKS into versions/<v>; lib still
#                                                  the old slot's; axes 1-4 green
#   j. the lib re-point dropped                 -> axis 5 RED (lib still the old slot's stdlib)
#   k. `ln -sf` (no -n) for the bin link        -> axis 5 RED (versions/<old>/bin/bin appears; the
#                                                  old binaries still active)
# (6.7.9, measured the same way)
#   l. the 6.7.8 ci.sh verbatim                 -> axis 6 RED in both shells ($CYRIUS_HOME/lib
#                                                  ABSENT), axis 7 RED in all four rows (the old
#                                                  stdlib still active); axes 1-5 green
#   m. `ln -sf` (no -n) in `_point_lib`         -> axes 5 and 7-link RED in both shells
#                                                  (versions/<old>/lib/lib planted, lib still old)
#   n. its legacy real-directory removal dropped -> axis 7-dir RED in both shells (lib/lib planted
#                                                  inside the real directory, lib still old)
#   o. only the plain-bin branch's `_point_lib` -> axis 6 RED in both shells, axis 7 RED in all
#      dropped                                     four rows
#   p. (anti-vacuous probe of axis 6's build) the -> axis 6 RED in both shells: "error: cannot find
#      gate removing $CYRIUS_HOME/lib before it    cyrius stdlib", the consumer's symptom
#   q. the 6.7.8 release.yml verbatim (scripts/  -> axis 8 RED in all four rows: cyrius-repl.sh
#      only, a missing one skipped)                MISSING, the installed `cyrius repl` exit 127,
#                                                  the scripts/ copy shipped, the step exit 0 with
#                                                  a tarball; axes 1-7 green
#   r. the `else` (neither place) branch dropped -> axis 8's missing-script row RED (exit 0, built)
#   s. scripts/ looked in before scripts/shims/  -> axis 8's both-places row RED (the flat copy)
#   t. its `exit 1` dropped (named, not failed)  -> axis 8's missing-script row RED (exit 0, built)
# (6.7.10, measured the same way)
#   u. the 6.7.9 release.yml verbatim           -> axis 9 RED: cycc_cx not built, not in bin/
#   v. only the package step's cycc_cx copy      -> axis 9 RED: cycc_cx MISSING from bin/
#      dropped
#   w. only the build step's cycc_cx line dropped -> axis 9 RED: release.yml never builds it
# The tree -> PASS.
# (6.8.2: re-run by programs/dev/mutate.cyr)
# mutant: not_started scripts/ci.sh - "if [ -z \"$_cli\" ]; then" => "if false; then" -> "axis 13: Linux aarch64"
# mutant: reason_unsaid scripts/ci.sh - "    if [ \"$(uname -s)-$(uname -m)\" = Linux-x86_64 ]; then" => "    if false; then" -> "axis 13: Linux x86_64"
# mutant: home_stays scripts/ci.sh - "    [ \"$_made_home\" = 0 ] || rmdir" => "    true || rmdir" -> "axis 13: Linux aarch64"
# mutant: started_in_the_project scripts/ci.sh - "_cli=$(cd \"$PD\" && ./cyrius version 2>/dev/null)" => "_cli=$(\"$PD/cyrius\" version 2>/dev/null)" -> "axis 13: in a project"
# mutant: started_in_tmpdir scripts/ci.sh - "PD=$(mktemp -d \"$CYRIUS_HOME/.start.XXXXXX\")" => "PD=$(mktemp -d \"$TD/start.XXXXXX\")" -> "axis 13: the CLI is started"
# mutant: a_directory_is_enough scripts/ci.sh - "    [ -n \"$(ls -A \"$EX/$_need\" 2>/dev/null)\" ] || {" => "    [ -d \"$EX/$_need\" ] || {" -> "axis 4: an empty lib/"
# mutant: no_compiler_installs scripts/ci.sh - "    [ -f \"$EX/bin/$_need\" ] || {" => "    true || {" -> "axis 4: a bin/ with no cycc"
# mutant: slot_before_the_look scripts/ci.sh - "EX=\"$TD/$STAGE\"\n" => "EX=\"$TD/$STAGE\"\nmkdir -p \"$CYRIUS_HOME/versions/$VERSION/bin\"\n" -> "axis 4: an empty bin/"
# mutant: home_before_the_look scripts/ci.sh - "EX=\"$TD/$STAGE\"\n" => "EX=\"$TD/$STAGE\"\nmkdir -p \"$CYRIUS_HOME/bin\"\n" -> "axis 4: an empty bin/"
# mutant: ps1_looks_too_late scripts/install.ps1 - "$VerDir = Join-Path $CyriusHome \"versions\\$Ver\"\n" => "$VerDir = Join-Path $CyriusHome \"versions\\$Ver\"\nNew-Item -ItemType Directory -Force -Path \"$VerDir\\bin\" | Out-Null\n" -> "axis 4: install.ps1"
# mutant: ps1_leaves_the_tree scripts/install.ps1 - "trap { Remove-Unpacked; break }\n" => "" -> "axis 4: install.ps1 leaves"
# mutant: ps1_empty_lib_passes scripts/install.ps1 - "if (-not (Get-ChildItem -LiteralPath \"$Stage\\lib\" -Force -ErrorAction SilentlyContinue)) {" => "if (-not (Test-Path \"$Stage\\lib\")) {" -> "axis 4: install.ps1"
# mutant: rv_not_packed .github/workflows/release.yml - "          cp \"build/cycc_riscv64\" \"$STAGE/bin/\"\n" => "" -> "axis 9: cross-bin cycc_riscv64 is MISSING"
# mutant: rv_not_built .github/workflows/release.yml - "          cat src/main_riscv64.cyr | ./build/cycc > ./build/cycc_riscv64\n" => "" -> "axis 9: release.yml never builds ./build/cycc_riscv64"
# mutant: rv_wrong_source .github/workflows/release.yml - "cat src/main_riscv64.cyr | ./build/cycc" => "cat src/main.cyr | ./build/cycc" -> "axis 10"
# mutant: rv_kind_unchecked .github/workflows/release.yml - "file build/cycc_riscv64 | grep -q \"ELF 64-bit.*x86-64\"" => "true" -> "axis 11: an empty file"
# mutant: rv_output_unchecked .github/workflows/release.yml - "file build/riscv64_probe | grep -q \"ELF 64-bit.*RISC-V\"" => "true" -> "axis 11: an x86-64 compiler"
# mutant: tool_failure_passes .github/workflows/release.yml - "> \"./build/$tool\"\n            chmod" => "> \"./build/$tool\" && chmod" -> "axis 12: a programs/cyrld.cyr"
# mutant: cross_failure_passes .github/workflows/release.yml - "> ./build/cycc_aarch64\n          chmod" => "> ./build/cycc_aarch64 && chmod" -> "axis 12: a src/main_aarch64.cyr"
# mutant: no_source_skipped .github/workflows/release.yml - "[ -f \"programs/$tool.cyr\" ] || { echo \"ERROR: cyrius.cyml [release] bins lists $tool, and programs/$tool.cyr does not exist\"; exit 1; }" => "[ -f \"programs/$tool.cyr\" ] || continue" -> "axis 12: a listed bin with no source"
# mutant: missing_tool_skipped .github/workflows/release.yml - "            cp \"build/$bin\" \"$STAGE/bin/\"" => "            [ -f \"build/$bin\" ] && cp \"build/$bin\" \"$STAGE/bin/\"" -> "axis 12: no build/cyrld"
# mutant: missing_cross_skipped .github/workflows/release.yml - "          cp \"build/cycc_win\" \"$STAGE/bin/\"" => "          [ -f \"build/cycc_win\" ] && cp \"build/cycc_win\" \"$STAGE/bin/\"" -> "axis 12: no build/cycc_win"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
NAME=ci_installs_the_release_tarball
CC=${CYCC:-"$ROOT/build/cycc"}
WF="$ROOT/.github/workflows/release.yml"

for t in tar gzip sha256sum bash awk diff cmp; do
    command -v "$t" > /dev/null 2>&1 || { echo "SKIP: $NAME — no $t on this host"; exit 77; }
done
[ -x "$CC" ] || { echo "SKIP: $NAME — $CC missing"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
ulimit -c 0 2> /dev/null || true   # qemu-user writes a core file into the working directory
fail=0
bad() { echo "  FAIL $1"; [ -f "$W/out" ] && sed 's/\x1b\[[0-9;]*m//g' "$W/out" | tail -4 | LC_ALL=C tr -c '[:print:]\n' '?' | sed 's/^/    /'; fail=1; }

V=$(tr -d '[:space:]' < "$ROOT/VERSION")
[ -n "$V" ] || { echo "FAIL: $NAME — empty VERSION"; exit 1; }
STAGE="cyrius-$V-x86_64-linux"
TB="$STAGE.tar.gz"

# ── the build, verify and package steps, read out of release.yml ──
step_body() {   # step_body <step name> — the step's `run:` body, its indentation removed
    awk -v n="$1" '
    { t = $0; sub(/^ *- name: /, "", t); sub(/ *$/, "", t) }
    f == 0 && $0 ~ /^ *- name: / && t == n { f = 1; next }
    f == 1 && $0 ~ /^ *run: \|/ { f = 2; next }
    f == 1 && $0 ~ /^ *- / { exit }
    f == 2 {
        if ($0 ~ /^[[:space:]]*$/) { print ""; next }
        match($0, /^ */); ind = RLENGTH
        if (base == "") base = ind
        if (ind < base) exit
        print substr($0, base + 1)
    }' "$WF"
}
step_body 'Package x86_64 tarball' > "$W/package.sh"
step_body 'Build tools' > "$W/buildtools.sh"
step_body 'Verify x86_64 binary' > "$W/verify.sh"
a1=0
NL=$(grep -c . "$W/package.sh" || true)
{ [ "$NL" -ge 10 ] && grep -qF 'tar czf "${STAGE}.tar.gz" "$STAGE"' "$W/package.sh"; } \
    || { echo "FAIL: $NAME — could not read the 'Package x86_64 tarball' step out of release.yml ($NL lines); update this gate's reader"; exit 1; }
{ grep -qF 'cat cbt/cyrius.cyr |' "$W/buildtools.sh" && grep -qF 'file build/cycc |' "$W/verify.sh"; } \
    || { echo "FAIL: $NAME — could not read the 'Build tools' and 'Verify x86_64 binary' steps out of release.yml; update this gate's reader"; exit 1; }
# the tarball name the step packs is the one ci.sh fetches (TARBALL="cyrius-${VERSION}-x86_64-linux.tar.gz")
grep -qF 'STAGE="cyrius-${VER}-x86_64-linux"' "$W/package.sh" \
    || { echo "FAIL: $NAME — release.yml's x86_64 package step no longer packs cyrius-\${VER}-x86_64-linux, the tarball scripts/ci.sh fetches: $(grep -m1 '^STAGE=' "$W/package.sh")"; exit 1; }
grep -qF 'TARBALL="cyrius-${VERSION}-x86_64-linux.tar.gz"' "$ROOT/scripts/ci.sh" \
    || { echo "FAIL: $NAME — scripts/ci.sh no longer fetches cyrius-\${VERSION}-x86_64-linux.tar.gz, the tarball release.yml's x86_64 step packs"; exit 1; }

# ── a scratch checkout holding what the step reads ──
CO="$W/co"
mkdir -p "$CO/build" "$CO/bootstrap" "$W/stub" "$W/bhome" "$W/btmp"
cp "$ROOT/cyrius.cyml" "$ROOT/VERSION" "$ROOT/LICENSE" "$ROOT/LICENSE-THIRD-PARTY" "$CO/"
for d in scripts lib programs cbt src; do cp -R "$ROOT/$d" "$CO/$d"; done
cp "$ROOT/bootstrap/asm" "$CO/bootstrap/asm"
X64=0
[ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] && X64=1   # this host runs what the steps build
_rel() {   # _rel <key> — one [release] array of cyrius.cyml (the step's and install.sh's reader)
    awk -v k="$1" '
        /^\[release\]/ { in_r = 1; next }
        in_r && /^\[/ { exit }
        in_r && $1 == k {
            sub(/^[^=]+= \[/, ""); sub(/\].*$/, "")
            gsub(/[",]/, " "); gsub(/ +/, " ")
            sub(/^ +/, ""); sub(/ +$/, ""); print; exit
        }' "$ROOT/cyrius.cyml"
}
NB=0
for b in $(_rel bins) $(_rel cross_bins); do
    printf '#!/bin/sh\necho "stub %s %s"\n' "$b" "$V" > "$CO/build/$b"
    chmod +x "$CO/build/$b"
    NB=$((NB + 1))
done
[ "$NB" -ge 10 ] || { echo "FAIL: $NAME — only $NB [release] bin(s) read from cyrius.cyml; the reader is blind"; exit 1; }
cp "$CC" "$CO/build/cycc"
# run_step <checkout> <body> — a step of the workflow in a checkout, as the runner runs it (`bash -e`)
run_step() {
    RC=0
    ( cd "$1" && env -i PATH="$W/stub:/usr/bin:/bin" HOME="$W/bhome" TMPDIR="$W/btmp" GITHUB_REF_NAME="$V" \
        bash -e "$2" ) > "$W/out" 2>&1 || RC=$?
}
if [ "$X64" -eq 1 ]; then
    # cybs is the bootstrap step's (bootstrap/bootstrap.sh's recipe); every other bin is this step's
    { rm -f "$CO/build/cybs" && "$CO/bootstrap/asm" < "$ROOT/bootstrap/cybs.cyr" > "$CO/build/cybs" && chmod 755 "$CO/build/cybs"; } \
        || { echo "FAIL: $NAME — the seed did not assemble bootstrap/cybs.cyr"; exit 1; }
    run_step "$CO" "$W/buildtools.sh"
    [ "$RC" -eq 0 ] || { bad "axis 1: release.yml's Build tools step exit $RC"; echo "FAIL: $NAME"; exit 1; }
else
    # the CLI real (axis 6 runs it where it can): the tree's cbt/cyrius.cyr, built by the tree's compiler
    ( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$CO/build/cyrius" 2> "$W/cli.err" ) && [ -s "$CO/build/cyrius" ] \
        || { echo "FAIL: $NAME — cbt/cyrius.cyr does not build: $(grep -m1 error "$W/cli.err")"; exit 1; }
    chmod 755 "$CO/build/cyrius"
fi
# the release host (and anything the step might fetch): a stub curl, never the network
cat > "$W/stub/curl" <<EOF
#!/bin/sh
out=""; url=""
while [ \$# -gt 0 ]; do case "\$1" in -o) out=\$2; shift 2 ;; -*) shift ;; *) url=\$1; shift ;; esac; done
case "\$url" in
    */releases/download/$V/*) f="\$RELDIR/\${url##*/}" ;;
    *) exit 22 ;;
esac
[ -f "\$f" ] || exit 22
if [ -n "\$out" ]; then cp "\$f" "\$out"; else cat "\$f"; fi
EOF
chmod +x "$W/stub/curl"

run_step "$CO" "$W/package.sh"
if [ "$RC" -ne 0 ] || [ ! -f "$CO/dist/$TB" ] || [ ! -f "$CO/dist/$TB.sha256" ]; then
    bad "axis 1: release.yml's package step exit $RC; dist/$TB $( [ -f "$CO/dist/$TB" ] && echo present || echo MISSING)"
    echo "FAIL: $NAME"; exit 1
fi
TOPS=$(tar tzf "$CO/dist/$TB" | sed 's|^\./||; s|/.*||' | LC_ALL=C sort -u | tr '\n' ' ')
[ "$TOPS" = "$STAGE " ] || { bad "axis 1: the tarball's top-level entries are '$TOPS', not the one directory $STAGE"; a1=1; }
mkdir -p "$W/expect"
tar xzf "$CO/dist/$TB" -C "$W/expect" || { echo "FAIL: $NAME — cannot unpack the built tarball"; exit 1; }
EXP="$W/expect/$STAGE"
NBIN=$(find "$EXP/bin" -type f | grep -c . || true)
[ "$NBIN" -ge "$NB" ] || { bad "axis 1: the tarball's bin/ holds $NBIN file(s), fewer than the $NB [release] bins staged"; a1=1; }
[ "$a1" -eq 0 ] && echo "  ok axis 1: release.yml's package step built $TB — one top-level directory, $NBIN files in bin/"

# run_ci <home> <shell...> — ci.sh <v> against the stub release host, in a fresh home
# (fresh_home <home> + run_ci_in <home> <shell...> to seed the home in between)
fresh_home() { rm -rf "$1"; mkdir -p "$1/tmp" "$1/cwd"; }
run_ci() { fresh_home "$1"; run_ci_in "$@"; }
run_ci_in() {
    _h=$1; shift
    RC=0
    ( cd "$_h/cwd" && env -i HOME="$_h" CYRIUS_HOME="$_h/.cyrius" PATH="$W/stub:/usr/bin:/bin" TMPDIR="$_h/tmp" \
        RELDIR="$RELDIR" "$@" "$ROOT/scripts/ci.sh" "$V" ) > "$W/out" 2>&1 || RC=$?
}

# mkproj <dir> — a project of a two-line program over the stdlib, with no `cyrius =` pin; it exits 6
mkproj() {
    mkdir -p "$1/src"
    printf '[package]\nname = "nopin"\nversion = "0.1.0"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/nopin"\n\n[deps]\nstdlib = ["string", "syscalls"]\n' > "$1/cyrius.cyml"
    printf 'var r = strlen("stdlib");\nsys_exit_group(r);\n' > "$1/src/main.cyr"
}
# in_home <shell> <dir> <cmd...> — a command run in <dir> against axis 2's home of that shell
in_home() {
    _hh="$W/h-${1%% *}"; _cd=$2; shift 2
    ( cd "$_cd" && env -i HOME="$_hh" CYRIUS_HOME="$_hh/.cyrius" PATH="$_hh/.cyrius/bin:/usr/bin:/bin" TMPDIR="$_hh/tmp" "$@" ) > "$W/out" 2>&1
}

# ── axis 2 (+3, 6, 10): ci.sh installs the real tarball ──
RELDIR="$CO/dist"
for sh_ in "sh" "bash -eo pipefail"; do
    H="$W/h-${sh_%% *}/.cyrius"
    # shellcheck disable=SC2086  # the shell and its flags are words by construction
    run_ci "$W/h-${sh_%% *}" $sh_
    VD="$H/versions/$V"
    a2=0
    if [ "$RC" -ne 0 ] || ! grep -q 'cycc:  ok' "$W/out"; then
        bad "axis 2 [$sh_]: ci.sh exit $RC"; a2=1
    else
        for f in "$EXP/bin"/*; do
            b=$(basename "$f")
            cmp -s "$f" "$VD/bin/$b" || { bad "axis 2 [$sh_]: versions/$V/bin/$b $( [ -e "$VD/bin/$b" ] && echo 'differs from the tarball' || echo MISSING)"; a2=1; break; }
            cmp -s "$f" "$H/bin/$b" || { bad "axis 2 [$sh_]: \$CYRIUS_HOME/bin/$b does not resolve to the installed $b"; a2=1; break; }
        done
        { [ -f "$VD/lib/syscalls.cyr" ] && diff -r "$EXP/lib" "$VD/lib" > /dev/null 2>&1; } \
            || { bad "axis 2 [$sh_]: versions/$V/lib is not the tarball's stdlib"; a2=1; }
        diff -r "$ROOT/programs/cyrius-init-templates" "$VD/programs/cyrius-init-templates" > /dev/null 2>&1 \
            || { bad "axis 2 [$sh_]: versions/$V/programs/cyrius-init-templates is not the tree's"; a2=1; }
        cmp -s "$ROOT/scripts/cyriusly" "$VD/scripts/cyriusly" \
            || { bad "axis 2 [$sh_]: versions/$V/scripts/cyriusly is not the tree's shell twin"; a2=1; }
        { [ "$(cat "$VD/VERSION" 2>/dev/null)" = "$V" ] && [ "$(cat "$H/current" 2>/dev/null)" = "$V" ]; } \
            || { bad "axis 2 [$sh_]: versions/$V/VERSION or current does not name $V"; a2=1; }
        [ -e "$H/$STAGE" ] && { bad "axis 2 [$sh_]: the tarball's tree was left at \$CYRIUS_HOME/$STAGE"; a2=1; }
        [ -z "$(ls -A "$W/h-${sh_%% *}/tmp" 2>/dev/null)" ] || { bad "axis 2 [$sh_]: ci.sh left files in TMPDIR: $(ls -A "$W/h-${sh_%% *}/tmp" | head -3 | tr '\n' ' ')"; a2=1; }
    fi
    [ "$a2" -eq 0 ] && echo "  ok axis 2 [$sh_]: ci.sh installed the release tarball — bin/ ($NBIN files, linked), lib/, the init templates and the shell twin in versions/$V, current = $V"
    # axis 3: the installed compiler runs
    if [ "$a2" -eq 0 ] && [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
        RC3=0
        echo 'var x = 42;' | "$H/bin/cycc" > "$W/p42" 2> /dev/null && chmod +x "$W/p42" && "$W/p42" || RC3=$?
        [ "$RC3" -eq 42 ] && echo "  ok axis 3 [$sh_]: the installed cycc compiles var x = 42; to a program exiting 42" \
            || bad "axis 3 [$sh_]: the installed cycc's program exited $RC3, not 42"
        rm -f "$W/p42"
    elif [ "$a2" -eq 0 ]; then
        echo "  SKIP: axis 3 [$sh_]: the x86_64-linux cycc cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
    # axis 6: the fresh home's stdlib name — what a manifest with no `cyrius =` pin resolves
    # (`_dep_find_stdlib_dir` fallback (c), cbt/deps/stdlib.cyr)
    [ "$a2" -eq 0 ] || continue
    a6=0
    { [ -L "$H/lib" ] && [ "$(readlink "$H/lib")" = "$VD/lib" ] && diff -r "$EXP/lib" "$H/lib" > /dev/null 2>&1; } \
        || { bad "axis 6 [$sh_]: \$CYRIUS_HOME/lib is $( [ -L "$H/lib" ] && echo "a link to $(readlink "$H/lib")" || { [ -e "$H/lib" ] && echo 'not a link' || echo ABSENT; }), not a link to versions/$V/lib"; a6=1; }
    if [ "$a6" -eq 0 ] && [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
        P="$W/h-${sh_%% *}/nopin"
        mkproj "$P"
        RC6=0
        in_home "$sh_" "$P" "$H/bin/cyrius" build || RC6=$?
        if [ "$RC6" -ne 0 ] || [ ! -x "$P/build/nopin" ]; then
            bad "axis 6 [$sh_]: the installed cyrius cannot build a project with no \`cyrius =\` pin (exit $RC6)"; a6=1
        else
            RC6=0; "$P/build/nopin" || RC6=$?
            [ "$RC6" -eq 6 ] || { bad "axis 6 [$sh_]: the no-pin project's program exited $RC6, not 6"; a6=1; }
        fi
        rm -rf "$P"
        [ "$a6" -eq 0 ] && echo "  ok axis 6 [$sh_]: on a fresh home \$CYRIUS_HOME/lib links versions/$V/lib, and the installed cyrius builds a project with no \`cyrius =\` pin from it"
    elif [ "$a6" -eq 0 ]; then
        echo "  ok axis 6 [$sh_]: on a fresh home \$CYRIUS_HOME/lib links versions/$V/lib"
        echo "  SKIP: axis 6 [$sh_], the no-pin build: the x86_64-linux CLI cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
    # axis 10: the installed release builds for riscv64 (cycc_riscv64 and the stdlib's riscv64 peers are both in it)
    if [ "$X64" -eq 1 ]; then
        P="$W/h-${sh_%% *}/rv"
        mkproj "$P"
        RC10=0; a10=0
        in_home "$sh_" "$P" "$H/bin/cyrius" build --riscv64 || RC10=$?
        EM=$(od -An -tx1 -N20 "$P/build/nopin" 2> /dev/null | tr -d ' \n')
        case "$RC10 $EM" in
            "0 7f454c4602"*f300) ;;
            *) bad "axis 10 [$sh_]: the installed \`cyrius build --riscv64\` exit $RC10, its output's first bytes '${EM:-none}' (want a 64-bit ELF of machine f300)"; a10=1 ;;
        esac
        if [ "$a10" -eq 0 ] && command -v qemu-riscv64 > /dev/null 2>&1; then
            RC10=0; qemu-riscv64 "$P/build/nopin" > "$W/out" 2>&1 || RC10=$?
            [ "$RC10" -eq 6 ] && echo "  ok axis 10 [$sh_]: the installed \`cyrius build --riscv64\` writes a RISC-V ELF that exits 6 under qemu-riscv64" \
                || bad "axis 10 [$sh_]: the riscv64 program exited $RC10 under qemu-riscv64, not 6"
        elif [ "$a10" -eq 0 ]; then
            echo "  SKIP: axis 10 [$sh_]: the installed \`cyrius build --riscv64\` writes a RISC-V ELF, not run: no qemu-riscv64 on PATH (package qemu-user)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
        fi
        rm -rf "$P"
    else
        echo "  SKIP: axis 10 [$sh_]: the x86_64-linux CLI cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
done

# ── axis 4: a tarball that is not release-shaped is refused ──
mkdir -p "$W/fab/versions/$V/bin" "$W/fab/versions/$V/lib" "$W/fabrel"
printf '#!/bin/sh\necho fabricated\n' > "$W/fab/versions/$V/bin/cycc"
cp "$W/fab/versions/$V/bin/cycc" "$W/fab/versions/$V/bin/cyrius"
chmod +x "$W/fab/versions/$V/bin/cycc" "$W/fab/versions/$V/bin/cyrius"
printf 'fn x(): i64 { return 0; }\n' > "$W/fab/versions/$V/lib/x.cyr"
{ ( cd "$W/fab" && tar czf "$W/fabrel/$TB" versions ) && ( cd "$W/fabrel" && sha256sum "$TB" > "$TB.sha256" ); } \
    || { echo "FAIL: $NAME — cannot build the axis-4 tarball"; exit 1; }
RELDIR="$W/fabrel"
run_ci "$W/h-fab" sh
H="$W/h-fab/.cyrius"
if [ "$RC" -ne 0 ] && grep -q "not a Cyrius release tarball" "$W/out" && [ ! -e "$H/bin/cycc" ] && [ ! -e "$H/current" ]; then
    echo "  ok axis 4: a tarball in the fabricated versions/<v>/ layout is refused by name (exit $RC), nothing linked or activated"
else
    bad "axis 4: the fabricated versions/<v>/ tarball: exit $RC, cycc $( [ -e "$H/bin/cycc" ] && echo LINKED || echo absent), current $( [ -e "$H/current" ] && echo WRITTEN || echo absent)"
fi
# a release-shaped directory with bin/ and NO lib/ is not a toolchain either (install.sh refuses it too)
rm -rf "$W/fab" "$W/fabrel"
mkdir -p "$W/fab/$STAGE/bin" "$W/fabrel"
cp "$EXP/bin/cycc" "$EXP/bin/cyrius" "$W/fab/$STAGE/bin/"
{ ( cd "$W/fab" && tar czf "$W/fabrel/$TB" "$STAGE" ) && ( cd "$W/fabrel" && sha256sum "$TB" > "$TB.sha256" ); } \
    || { echo "FAIL: $NAME — cannot build the axis-4 no-lib tarball"; exit 1; }
run_ci "$W/h-nolib" sh
H="$W/h-nolib/.cyrius"
if [ "$RC" -ne 0 ] && grep -q "has no $STAGE/lib/" "$W/out" && [ ! -e "$H/bin/cycc" ] && [ ! -e "$H/current" ]; then
    echo "  ok axis 4: a release-shaped tarball with no lib/ is refused by name (exit $RC), nothing linked or activated"
else
    bad "axis 4: the no-lib tarball: exit $RC, cycc $( [ -e "$H/bin/cycc" ] && echo LINKED || echo absent), current $( [ -e "$H/current" ] && echo WRITTEN || echo absent)"
fi
# spoiled <what> <text>: $W/fab/$STAGE as an archive, refused by that text with no home and over an earlier version
OLD=0.0.1
spoiled() {
    { rm -f "$W/fabrel/$TB" && ( cd "$W/fab" && tar czf "$W/fabrel/$TB" "$STAGE" ) && ( cd "$W/fabrel" && sha256sum "$TB" > "$TB.sha256" ); } \
        || { echo "FAIL: $NAME — cannot build the axis-4 tarball: $1"; exit 1; }
    H="$W/h-spoiled/.cyrius"; run_ci "$W/h-spoiled" sh; _sr=$RC
    { [ "$RC" -ne 0 ] && grep -qF "$2" "$W/out" && [ ! -e "$H" ]; } \
        || { bad "axis 4: $1, no home yet: exit $RC, $( [ -e "$H" ] && echo "the home holds: $(ls -A "$H" | tr '\n' ' ')" || echo 'no home made')"; return; }
    fresh_home "$W/h-spoiled"; mkdir -p "$H/versions/$OLD/bin" "$H/versions/$OLD/lib"
    for b in cycc cyrius; do printf '#!/bin/sh\necho old\n' > "$H/versions/$OLD/bin/$b"; chmod 755 "$H/versions/$OLD/bin/$b"; done
    echo "$OLD" > "$H/current"; ln -s "$H/versions/$OLD/bin" "$H/bin"; ln -s "$H/versions/$OLD/lib" "$H/lib"
    run_ci_in "$W/h-spoiled" sh
    if [ "$RC" -ne 0 ] && grep -qF "$2" "$W/out" && [ "$(ls "$H/versions")" = "$OLD" ] && [ "$(cat "$H/current")" = "$OLD" ] && [ "$("$H/bin/cycc")" = old ]; then
        echo "  ok axis 4: $1 is refused by name (exit $_sr and $RC): no home made, and over $OLD nothing changed"
    else bad "axis 4: $1, over $OLD: exit $RC, versions/ holds $(ls "$H/versions" | tr '\n' ' '), current $(cat "$H/current")"; fi
}
whole() { rm -rf "$W/fab"; mkdir -p "$W/fab/$STAGE/bin" "$W/fab/$STAGE/lib"; cp "$EXP/bin/cycc" "$EXP/bin/cyrius" "$W/fab/$STAGE/bin/"; echo 'fn x(): i64 { return 0; }' > "$W/fab/$STAGE/lib/x.cyr"; }
whole; rm -f "$W/fab/$STAGE/bin"/*; spoiled "an empty bin/" "has no $STAGE/bin/, or an empty one"
whole; rm -f "$W/fab/$STAGE/lib"/*; spoiled "an empty lib/" "has no $STAGE/lib/, or an empty one"
for b in cycc cyrius; do whole; rm -f "$W/fab/$STAGE/bin/$b"; spoiled "a bin/ with no $b" "has no $STAGE/bin/$b "; done
# install.ps1: the two throws, before the first line that makes a directory in the home (the unpack one is in %TEMP%)
PS="$ROOT/scripts/install.ps1"
ps_line() { grep -nF -- "$1" "$PS" | head -1 | cut -d: -f1; }
P1=$(ps_line 'if (-not (Test-Path -LiteralPath "$Stage\bin\cycc.exe" -PathType Leaf)) {')
P2=$(ps_line 'if (-not (Get-ChildItem -LiteralPath "$Stage\lib" -Force -ErrorAction SilentlyContinue)) {')
PM=$(grep -n 'New-Item' "$PS" | grep -vF -- '-Path $tmp ' | head -1 | cut -d: -f1)
if [ -n "$P1" ] && [ -n "$P2" ] && [ -n "$PM" ] && [ "$P1" -lt "$PM" ] && [ "$P2" -lt "$PM" ] \
   && [ "$(sed -n "$((P1 + 1))p;$((P2 + 1))p" "$PS" | grep -c '^    throw "no ')" = 2 ] \
   && [ "$(grep -oE '@\("(no|empty)-(bin|lib)"' "$ROOT/scripts/cass-install-gate.ps1" | sort -u | grep -c .)" = 4 ]; then
    echo "  ok axis 4: install.ps1 refuses a stage with no bin\\cycc.exe or an empty lib\\ before it makes a directory, and the cass gate runs four such stages"
else
    bad "axis 4: install.ps1: the look for bin\\cycc.exe is on line ${P1:-none}, for lib\\ on ${P2:-none}, the first directory is made on ${PM:-none}; or a look does not throw, or scripts/cass-install-gate.ps1 lacks one of the four stages"
fi
if grep -qx 'trap { Remove-Unpacked; break }' "$PS" && awk '/^Remove-Unpacked$/ { r = NR } /^Write-Host "Cyrius \$Ver installed/ { w = NR } END { exit !(r && w && r < w) }' "$PS" \
   && [ "$(grep -c '^Assert-NothingLeft "' "$ROOT/scripts/cass-install-gate.ps1")" = 2 ]; then
    echo "  ok axis 4: install.ps1 removes the unpacked archive, after an install and after a refusal, and the cass gate looks for it after both"
else bad "axis 4: install.ps1 leaves the unpacked archive in %TEMP%, or scripts/cass-install-gate.ps1 does not look for it"; fi

# ── axis 5: over a home install.sh made, ci.sh re-points the links and leaves the old slot alone ──
# install.sh's `_switch_active` makes $CYRIUS_HOME/bin and lib DIRECTORY links into the active
# slot. The per-file `ln -sf versions/<v>/bin/X $CYRIUS_HOME/bin/X` wrote THROUGH that link, turning
# every binary of the old slot into a link into the new one (lib stayed on the old stdlib).
RELDIR="$CO/dist"
for sh_ in "sh" "bash -eo pipefail"; do
    HH="$W/h5-${sh_%% *}"; H="$HH/.cyrius"; OD="$H/versions/$OLD"
    fresh_home "$HH"
    mkdir -p "$OD/bin" "$OD/lib"
    for b in cycc cyrius; do printf '#!/bin/sh\necho "old %s %s"\n' "$b" "$OLD" > "$OD/bin/$b"; done
    chmod 755 "$OD/bin/cycc" "$OD/bin/cyrius"
    printf '# only in the old slot\n' > "$OD/lib/old_only.cyr"
    echo "$OLD" > "$OD/VERSION"; echo "$OLD" > "$H/current"
    ln -s "$OD/bin" "$H/bin"; ln -s "$OD/lib" "$H/lib"
    rm -rf "$W/old5"; cp -R "$OD" "$W/old5"
    # shellcheck disable=SC2086  # the shell and its flags are words by construction
    run_ci_in "$HH" $sh_
    a5=0
    { [ "$RC" -eq 0 ] && grep -q 'cycc:  ok' "$W/out"; } || { bad "axis 5 [$sh_]: ci.sh over an install.sh-shaped home exit $RC"; a5=1; }
    # the old slot: the same entries, every one a regular file (never a link), byte-identical
    [ "$(cd "$OD" && find . | LC_ALL=C sort | tr '\n' ' ')" = "$(cd "$W/old5" && find . | LC_ALL=C sort | tr '\n' ' ')" ] \
        || { bad "axis 5 [$sh_]: versions/$OLD's entries changed: $(cd "$OD" && find . | LC_ALL=C sort | tr '\n' ' ')"; a5=1; }
    for f in bin/cycc bin/cyrius lib/old_only.cyr VERSION; do
        { [ -f "$OD/$f" ] && [ ! -L "$OD/$f" ] && cmp -s "$W/old5/$f" "$OD/$f"; } \
            || { bad "axis 5 [$sh_]: versions/$OLD/$f $( [ -L "$OD/$f" ] && echo "is now a LINK to $(readlink "$OD/$f")" || echo 'changed or gone')"; a5=1; }
    done
    # the active names: every bin and the stdlib resolve into the new slot
    for f in "$EXP/bin"/*; do
        b=$(basename "$f")
        cmp -s "$f" "$H/bin/$b" || { bad "axis 5 [$sh_]: \$CYRIUS_HOME/bin/$b does not resolve to versions/$V/bin/$b"; a5=1; break; }
    done
    diff -r "$EXP/lib" "$H/lib" > /dev/null 2>&1 \
        || { bad "axis 5 [$sh_]: \$CYRIUS_HOME/lib is not versions/$V/lib$( [ -e "$H/lib/old_only.cyr" ] && echo " (still the old slot's stdlib)")"; a5=1; }
    [ "$(cat "$H/current" 2>/dev/null)" = "$V" ] || { bad "axis 5 [$sh_]: current does not name $V"; a5=1; }
    [ "$a5" -eq 0 ] && echo "  ok axis 5 [$sh_]: over a home whose bin / lib link into versions/$OLD, ci.sh re-points both to versions/$V and leaves versions/$OLD byte-identical"
done

# ── axis 7: a plain-bin home with a stdlib name already there gets it re-pointed ──
# `link`: the home ci.sh itself leaves (a plain bin/ of per-file links, lib a link into
# versions/<old>) — a cached CI home re-installed at a newer version. `dir`: lib a legacy REAL
# directory, as install.sh's `_relink_active` replaces it.
for kind in link dir; do
    for sh_ in "sh" "bash -eo pipefail"; do
        HH="$W/h7-$kind-${sh_%% *}"; H="$HH/.cyrius"; OD="$H/versions/$OLD"
        fresh_home "$HH"
        mkdir -p "$OD/bin" "$OD/lib" "$H/bin"
        for b in cycc cyrius; do printf '#!/bin/sh\necho "old %s %s"\n' "$b" "$OLD" > "$OD/bin/$b"; ln -s "$OD/bin/$b" "$H/bin/$b"; done
        chmod 755 "$OD/bin/cycc" "$OD/bin/cyrius"
        printf '# only in the old slot\n' > "$OD/lib/old_only.cyr"
        echo "$OLD" > "$OD/VERSION"; echo "$OLD" > "$H/current"
        if [ "$kind" = link ]; then ln -s "$OD/lib" "$H/lib"; else cp -R "$OD/lib" "$H/lib"; fi
        rm -rf "$W/old7"; cp -R "$OD" "$W/old7"
        # shellcheck disable=SC2086  # the shell and its flags are words by construction
        run_ci_in "$HH" $sh_
        a7=0
        { [ "$RC" -eq 0 ] && grep -q 'cycc:  ok' "$W/out"; } || { bad "axis 7 $kind [$sh_]: ci.sh over a plain-bin home exit $RC"; a7=1; }
        [ "$(cd "$OD" && find . | LC_ALL=C sort | tr '\n' ' ')" = "$(cd "$W/old7" && find . | LC_ALL=C sort | tr '\n' ' ')" ] \
            || { bad "axis 7 $kind [$sh_]: versions/$OLD's entries changed: $(cd "$OD" && find . | LC_ALL=C sort | tr '\n' ' ')"; a7=1; }
        { [ -L "$H/lib" ] && [ "$(readlink "$H/lib")" = "$H/versions/$V/lib" ] && diff -r "$EXP/lib" "$H/lib" > /dev/null 2>&1; } \
            || { bad "axis 7 $kind [$sh_]: \$CYRIUS_HOME/lib is not a link to versions/$V/lib$( [ -e "$H/lib/old_only.cyr" ] && echo " (still the old stdlib)")"; a7=1; }
        for f in "$EXP/bin"/*; do
            b=$(basename "$f")
            cmp -s "$f" "$H/bin/$b" || { bad "axis 7 $kind [$sh_]: \$CYRIUS_HOME/bin/$b does not resolve to versions/$V/bin/$b"; a7=1; break; }
        done
        [ "$a7" -eq 0 ] && echo "  ok axis 7 $kind [$sh_]: over a plain-bin home whose lib is $( [ "$kind" = link ] && echo "a link into versions/$OLD" || echo 'a legacy real directory'), \$CYRIUS_HOME/lib now links versions/$V/lib and versions/$OLD is unchanged"
    done
done

# ── axis 8: every [release] script ships — scripts/shims/ first, as install.sh — and a listed ──
# script found nowhere fails the package step (it was skipped silently: no cyrius-repl.sh, ever)
# the listed names, read WITHOUT the step's awk (a reader the gate shares with the step reads green)
SCR=$(awk '/^\[release\]/ { r = 1; next } r && /^\[/ { exit } r && /^scripts[ \t]*=/ { print }' "$ROOT/cyrius.cyml" \
    | grep -o '"[^"]*"' | tr -d '"' | tr '\n' ' ')
NS=0; NSH=0; a8=0; rm -f "$W/out"
for s in $SCR; do
    NS=$((NS + 1))
    if [ -f "$ROOT/scripts/shims/$s" ]; then src="scripts/shims/$s"; NSH=$((NSH + 1)); else src="scripts/$s"; fi
    { [ -f "$EXP/bin/$s" ] && [ -x "$EXP/bin/$s" ] && cmp -s "$ROOT/$src" "$EXP/bin/$s"; } \
        || { bad "axis 8: [release] script $s $( [ -e "$EXP/bin/$s" ] && echo "is in the tarball's bin/ but is not an executable copy of $src" || echo "is MISSING from the tarball's bin/ ($src)")"; a8=1; }
done
# shellcheck disable=SC2046  # word count of the step reader's list
[ "$NS" -ge 1 ] && [ "$NS" -eq $(echo $(_rel scripts) | wc -w) ] \
    || { echo "FAIL: $NAME — axis 8 read $NS [release] script(s), the step's reader $(echo $(_rel scripts) | wc -w); a reader is blind"; exit 1; }
[ "$a8" -eq 0 ] && echo "  ok axis 8: all $NS [release] scripts are in the tarball's bin/, executable and byte-identical to their source ($NSH from scripts/shims/)"
# the symptom: `cyrius repl` from the installed CLI (axis 2's sh home) finds its shim and evaluates
H="$W/h-sh/.cyrius"
if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] && [ -x "$H/bin/cyrius" ]; then
    mkdir -p "$W/repl" && ln -sfn "$H/lib" "$W/repl/lib"
    RC=0
    ( cd "$W/repl" && printf 'return 6 * 7;\n:q\n' | env -i HOME="$W/h-sh" CYRIUS_HOME="$H" PATH="$H/bin:/usr/bin:/bin" \
        TMPDIR="$W/h-sh/tmp" "$H/bin/cyrius" repl ) > "$W/out" 2>&1 || RC=$?
    { [ "$RC" -eq 0 ] && grep -q '= 42$' "$W/out" && grep -q '^> bye$' "$W/out"; } \
        && echo "  ok axis 8: the installed \`cyrius repl\` runs its shim from \$CYRIUS_HOME/bin and evaluates 6 * 7 = 42" \
        || bad "axis 8: the installed \`cyrius repl\` exit $RC, no '= 42'"
else
    echo "  SKIP: axis 8 (repl): the x86_64-linux CLI cannot run on $(uname -s)-$(uname -m), or axis 2 installed none"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
# the lookup itself, on a fixture checkout: a name in both places ships the shims/ copy, a flat-only
# name ships, and a listed name in neither place fails the step by name with no tarball
CO8="$W/co8"
cp -R "$CO" "$CO8" && rm -rf "$CO8/dist" "${CO8:?}/$STAGE" || { echo "FAIL: $NAME — cannot copy the axis-8 checkout"; exit 1; }
printf '#!/bin/sh\necho shims\n' > "$CO8/scripts/shims/zz_both.sh"
printf '#!/bin/sh\necho flat\n' > "$CO8/scripts/zz_both.sh"
printf '#!/bin/sh\necho flat-only\n' > "$CO8/scripts/zz_flat.sh"
sed 's/^scripts = \["/scripts = ["zz_both.sh", "zz_flat.sh", "/' "$CO/cyrius.cyml" > "$CO8/cyrius.cyml"
grep -q '^scripts = \["zz_both.sh", "zz_flat.sh", "' "$CO8/cyrius.cyml" \
    || { echo "FAIL: $NAME — cannot list the axis-8 fixture scripts in cyrius.cyml (its [release] scripts line changed shape)"; exit 1; }
run_step "$CO8" "$W/package.sh"
X8="$W/x8"; mkdir -p "$X8"
if [ "$RC" -ne 0 ] || ! tar xzf "$CO8/dist/$TB" -C "$X8" 2> /dev/null; then
    bad "axis 8: the package step over the fixture listing exit $RC, no tarball"
elif ! cmp -s "$CO8/scripts/shims/zz_both.sh" "$X8/$STAGE/bin/zz_both.sh"; then
    bad "axis 8: a script in both scripts/shims/ and scripts/ shipped $( [ -e "$X8/$STAGE/bin/zz_both.sh" ] && echo 'the scripts/ copy' || echo 'NOT AT ALL'), not the scripts/shims/ one (install.sh's order)"
elif ! cmp -s "$CO8/scripts/zz_flat.sh" "$X8/$STAGE/bin/zz_flat.sh"; then
    bad "axis 8: a script only in scripts/ did not ship"
else
    echo "  ok axis 8: a listed script in both places ships the scripts/shims/ copy, one only in scripts/ ships"
fi
rm -rf "$CO8/dist" "${CO8:?}/$STAGE"
sed 's/^scripts = \["/scripts = ["zz_missing.sh", "/' "$CO/cyrius.cyml" > "$CO8/cyrius.cyml"
run_step "$CO8" "$W/package.sh"
if [ "$RC" -ne 0 ] && grep -q 'zz_missing\.sh' "$W/out" && [ ! -e "$CO8/dist/$TB" ]; then
    echo "  ok axis 8: a listed script in neither scripts/shims/ nor scripts/ fails the package step by name (exit $RC), no tarball"
else
    bad "axis 8: a listed script found nowhere: the step exit $RC, $( grep -q 'zz_missing\.sh' "$W/out" && echo 'named' || echo 'NOT named'), tarball $( [ -e "$CO8/dist/$TB" ] && echo BUILT || echo absent)"
fi

# ── axis 9: every x86_64 cross-bin is built and ships (cycc_cx never did: cxvm without its compiler) ──
a9=0; NC=0
for b in $(_rel cross_bins); do
    [ "$b" = "cycc-native-aarch64" ] && continue   # the aarch64-hosted compiler: not an x86_64 tool
    NC=$((NC + 1))
    { grep -qE "> \./build/$b( |\$)" "$WF" && { [ "$X64" -eq 0 ] || ! grep -aq '^echo "stub ' "$CO/build/$b"; }; } || { bad "axis 9: release.yml never builds ./build/$b"; a9=1; }
    cmp -s "$CO/build/$b" "$EXP/bin/$b" \
        || { bad "axis 9: cross-bin $b $( [ -e "$EXP/bin/$b" ] && echo "is in the tarball's bin/ but is not build/'s copy" || echo "is MISSING from the tarball's bin/")"; a9=1; }
done
[ "$NC" -ge 3 ] || { echo "FAIL: $NAME — axis 9 read $NC x86_64 cross-bin(s) from [release] cross_bins; the reader is blind"; exit 1; }
[ "$a9" -eq 0 ] && echo "  ok axis 9: all $NC x86_64 cross-bins ([release] cross_bins but cycc-native-aarch64) are built by release.yml and in the tarball's bin/"

# ── axis 11: release.yml's Verify step — green over what its build step made, red over a wrong cycc_riscv64 ──
# verify_with <row> <text the step must print> — the step over build/ with $W/other as its cycc_riscv64
verify_with() {
    cp "$W/other" "$CO/build/cycc_riscv64" && chmod 755 "$CO/build/cycc_riscv64"
    run_step "$CO" "$W/verify.sh"
    { [ "$RC" -ne 0 ] && grep -qF "ERROR: $2" "$W/out"; } \
        && echo "  ok axis 11: $1 in cycc_riscv64's place fails the Verify step by name (exit $RC)" \
        || bad "axis 11: $1 in cycc_riscv64's place: the Verify step exit $RC, without 'ERROR: $2'"
}
if [ "$X64" -eq 0 ]; then
    echo "  SKIP: axis 11: the x86_64-linux compilers cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif ! command -v file > /dev/null 2>&1; then
    echo "  SKIP: axis 11: no \`file\` on this host, and the Verify step reads every binary with it"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    run_step "$CO" "$W/verify.sh"
    { [ "$RC" -eq 0 ] && grep -q '^PASS: cycc_riscv64 ' "$W/out"; } \
        && echo "  ok axis 11: release.yml's Verify step passes over what its Build tools step built, cycc_riscv64 among them" \
        || bad "axis 11: release.yml's Verify step exit $RC over what its Build tools step built"
    : > "$W/other"; verify_with "an empty file" "cycc_riscv64 not an x86_64 ELF"
    cp "$CC" "$W/other"; verify_with "an x86-64 compiler" "cycc_riscv64 does not write a RISC-V ELF"
fi

# ── axis 12: a binary that did not build, or is not there, stops the release ──
if [ "$X64" -eq 1 ]; then
    C12="$W/co12"
    cp -R "$CO" "$C12" && rm -rf "$C12/dist" "${C12:?}/$STAGE" || { echo "FAIL: $NAME — cannot copy the axis-12 checkout"; exit 1; }
    cp "$EXP/bin/cycc_riscv64" "$C12/build/"   # axis 11 left another one there
    for p in programs/cyrld.cyr src/main_aarch64.cyr; do
        printf 'fn broken( {\n' > "$C12/$p"
        run_step "$C12" "$W/buildtools.sh"
        { [ "$RC" -ne 0 ] && grep -q '^error' "$W/out"; } \
            && echo "  ok axis 12: a $p that does not compile fails the Build tools step (exit $RC)" \
            || bad "axis 12: a $p that does not compile: the Build tools step exit $RC"
        cp "$CO/$p" "$C12/$p"
    done
    sed 's/^bins = \[/bins = ["zz_nope_bin", /' "$CO/cyrius.cyml" > "$C12/cyrius.cyml"
    run_step "$C12" "$W/buildtools.sh"
    { [ "$RC" -ne 0 ] && grep -q 'zz_nope_bin' "$W/out"; } \
        && echo "  ok axis 12: a listed bin with no source fails the Build tools step by name (exit $RC)" \
        || bad "axis 12: a listed bin with no source: the Build tools step exit $RC, $(grep -q 'zz_nope_bin' "$W/out" && echo named || echo 'NOT named')"
    cp "$CO/cyrius.cyml" "$C12/cyrius.cyml"
    for b in $(_rel bins) $(_rel cross_bins); do
        [ "$b" = cycc-native-aarch64 ] && continue   # not in this archive
        rm -f "$C12/build/$b"
        run_step "$C12" "$W/package.sh"
        { [ "$RC" -ne 0 ] && grep -q "build/$b'*:" "$W/out" && [ ! -e "$C12/dist/$TB" ]; } \
            || bad "axis 12: no build/$b: the package step exit $RC, tarball $([ -e "$C12/dist/$TB" ] && echo BUILT || echo absent)"
        cp "$CO/build/$b" "$C12/build/$b"; rm -rf "$C12/dist" "${C12:?}/$STAGE"
        n12=$((${n12:-0} + 1))
    done
    [ "${n12:-0}" -ge 10 ] || { echo "FAIL: $NAME — axis 12 read ${n12:-0} binaries from [release]; the reader is blind"; exit 1; }
    [ "$fail" -eq 0 ] && echo "  ok axis 12: with any one of the $n12 binaries missing from build/ the package step fails naming it, and writes no tarball"
else
    echo "  SKIP: axis 12: the x86_64-linux compiler cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ── axis 13: the archive's programs start here, or ci.sh says why not and makes nothing ──
RELDIR="$W/fabrel"
pack() { ( cd "$W/fab" && tar czf "$W/fabrel/$TB" "$STAGE" ) && ( cd "$W/fabrel" && sha256sum "$TB" > "$TB.sha256" ) || { echo "FAIL: $NAME — cannot build the axis-13 tarball"; exit 1; }; }
printf '#!/bin/sh\n[ "${1:-}" = -m ] && { cat "%s"; exit 0; }\n[ "${1:-}" = -s ] && { echo Linux; exit 0; }\nexec "%s" "$@"\n' "$W/machine" "$(command -v uname)" > "$W/stub/uname"
chmod +x "$W/stub/uname"
whole
# the CLI with the number of no machine in its ELF header
printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\002\000\376\377' > "$W/fab/$STAGE/bin/cyrius"; head -c 4096 /dev/zero >> "$W/fab/$STAGE/bin/cyrius"
pack
for m in aarch64 x86_64; do
    echo $m > "$W/machine"
    if [ $m = aarch64 ]; then want="error: this machine (Linux aarch64) cannot start the programs of $TB, which are x86_64 Linux ones; install with scripts/install.sh, which takes this machine's archive"
    else want="error: the programs of $TB do not start in $W/h13/.cyrius: "; fi
    run_ci "$W/h13" sh
    if [ "$RC" = 1 ] && grep -qF "$want" "$W/out" && { [ $m = aarch64 ] || grep -q '; is it on a file system mounted noexec?$' "$W/out"; } \
       && [ "$(grep -c '^error: ' "$W/out")" = 1 ] && ! grep -q ' ok$' "$W/out" && [ ! -e "$W/h13/.cyrius" ]; then
        echo "  ok axis 13: Linux $m, and the CLI does not start: refused by name, nothing made"
    else bad "axis 13: Linux $m, and the CLI does not start: exit $RC, $( [ -e "$W/h13/.cyrius" ] && echo "the home holds: $(ls -A "$W/h13/.cyrius" | tr '\n' ' ')" || echo 'no home made')"; fi
done
whole; printf '#!/bin/sh\necho "started in $(pwd -P)"\n' > "$W/fab/$STAGE/bin/cyrius"; pack
run_ci "$W/h13" sh; HP=$(cd "$W/h13/.cyrius" 2> /dev/null && pwd -P)
if [ "$RC" = 0 ] && grep -qF "  cyrius: started in $HP/.start." "$W/out" && [ "$(ls -A "$HP" | LC_ALL=C sort | tr '\n' ' ')" = "bin current lib versions " ]; then
    echo "  ok axis 13: the CLI is started in the home, and what it was started from is gone"
else bad "axis 13: the CLI is started somewhere else, or something is left: exit $RC, $(grep '^  cyrius: ' "$W/out"), the home holds: $(ls -A "$HP" | tr '\n' ' ')"; fi
rm -f "$W/stub/uname"
if [ "$X64" -eq 1 ]; then
    RELDIR="$CO/dist"; fresh_home "$W/h13"
    printf '[package]\nname = "pinned"\nversion = "0.1.0"\ncyrius = "0.0.7"\n' > "$W/h13/cwd/cyrius.cyml"
    run_ci_in "$W/h13" sh
    if [ "$RC" = 0 ] && grep -qx "  cyrius: cyrius $V" "$W/out"; then echo "  ok axis 13: in a project whose pin is not installed ci.sh installs $V and says so"
    else bad "axis 13: in a project whose pin is not installed: exit $RC, $(grep '^  cyrius: ' "$W/out")"; fi
else
    echo "  SKIP: axis 13, in a project: the x86_64-linux CLI cannot run on $(uname -s)-$(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

[ "$fail" -eq 0 ] || { echo "FAIL: $NAME"; exit 1; }
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME (ci.sh installs the tarball release.yml's package step builds — bin/, lib/, the init templates and the shell twin into versions/<v>, linked and runnable — links its stdlib as \$CYRIUS_HOME/lib for a project with no pin, refuses one that is not release-shaped, and re-points an install.sh or plain-bin home without touching its old slot; the step ships every [release] script, scripts/shims/ first, and fails on one it cannot find; every x86_64 cross-bin is built and packed, and the installed release builds for riscv64; a binary that did not build stops the release)"
