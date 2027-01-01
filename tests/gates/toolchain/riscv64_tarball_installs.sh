#!/bin/sh
# Gate: the riscv64 Linux release archive holds a whole toolchain for riscv64, scripts/install.sh installs it into one that
# works, and an install that cannot be done says why and leaves nothing behind (6.8.4).
#
# THE DEFECT. Through 6.8.3 no release ran on a riscv64 machine, and install.sh refused one by its name. Where a machine
# could not build from source (any riscv64 or aarch64 one), --refresh-only and the install without an archive ended in
# "Exec format error", and both left an empty versions/<v>, which `cyriusly list` shows as an installed version. So did an
# archive with no bin/ or no lib/ in it.
#
# AXES
#   1  scripts/build-linux-riscv64-tarball.sh, run with a mode of the caller's shell set, exits 0 and writes the archive and
#      a .sha256 that matches, one top-level directory in it
#   2  its bin/ is exactly cycc_cx, every [release] bin but cybs (x86_64 assembly) and every [release] script, each program
#      a riscv64 ELF; bin/cycc has the bytes that the cross compiler of this tree writes for src/main_riscv64.cyr; the shell
#      twin, the templates, install.sh, VERSION and the two LICENSE files are the tree's
#   3  (qemu-riscv64) cycc, cycc_cx with cxvm, cyrius, cyriusly and cyrfmt do their work, cyrsign takes a signature that the
#      x86_64 cyrsign made and refuses it for another file, and every other program starts
#   4  (qemu-riscv64, and the namespace of scripts/qemu-ns.sh or the host's own binfmt entry) install.sh with a `uname` that
#      answers riscv64 installs the archive, and scripts/funcgate-posix.sh's consumer flow passes on what it installed
#   5  install.sh with no archive to fetch, and --refresh-only (stubs for uname, curl and git; the "seed that cannot start"
#      is bootstrap/asm with the number of no machine in its ELF header):
#        a riscv64 before 6.8.4  it asked for cyrius-<v>-riscv64-linux.tar.gz, and says that 6.8.4 is the first release; no
#                                clone, nothing written; the same with a cyrsign there, not "a stripped signature"
#        the seed cannot start   refused in one line that names what to do; the clone's bootstrap.sh does not run; no
#                                directory is made. riscv64 and aarch64
#        ... on x86_64 Linux     the machine is not the reason (a checkout or TMPDIR mounted noexec is one), and what the
#                                shell said of the seed is in the line
#        git is not there        (the board has none) one line: the tag and git, and on riscv64 and aarch64, which can seldom
#                                build a clone, that a release with an archive is to be asked for; nothing written
#        the seed starts         the machine's name does not matter: --refresh-only fills the slot, and the clone's
#                                bootstrap.sh runs. That one fails here, and leaves no slot either
#   6  an archive with no bin/, an empty one, no lib/, an empty one, another machine's, another version's: refused by name,
#      no slot, `cyriusly list` does not show the version, and a slot that was there keeps its programs. The whole archive
#      installs. A CYRIUS_INSTALL_TARBALL that names no file is refused, and nothing is fetched in its place
#   7  release.yml: one job runs the builder and uploads what it wrote, and `release` waits for it and downloads it
#
# Without qemu-riscv64, or where the system has neither the namespace nor an entry, axes 3 and 4 say so and the gate exits 77.
# On the board: the rv leg of scripts/cross-os-selfhost.sh. CHANGELOG [6.8.4]
# mutant: cross_as_native scripts/build-linux-riscv64-tarball.sh - "\"$WORK/cc_x\" < src/main_riscv64.cyr > \"$WORK/$STAGE/bin/cycc\"" => "cp \"$WORK/cc_x\" \"$WORK/$STAGE/bin/cycc\"" -> "axis 1"
# mutant: a_bin_left_out scripts/release-bins.sh _skip "cybs|cycc|cyrius)" => "cybs|cycc|cyrius|cyrld)" -> "axis 2: bin/cyrld is MISSING"
# mutant: notices_left_out scripts/build-linux-riscv64-tarball.sh - "cp VERSION LICENSE LICENSE-THIRD-PARTY" => "cp VERSION LICENSE" -> "axis 2: LICENSE-THIRD-PARTY is not the tree's"
# mutant: callers_mode_ships scripts/build-linux-riscv64-tarball.sh - "unset CYRIUS_BOUNDS " => "unset " -> "axis 2: bin/cycc is not"
# mutant: rv_machine_unknown scripts/install.sh - "    riscv64) ARCH=\"riscv64\" ;;\n" => "" -> "axis 4"
# mutant: first_release_unsaid scripts/install.sh - "! _version_ge \"$VERSION\" 6.8.4; then" => "false; then" -> "axis 5: riscv64, 6.8.3"
# mutant: asked_of_uname scripts/install.sh _seed_starts "    [ -f \"$1\" ] || return 0\n" => "    [ \"$ARCH\" = x86_64 ]; return\n" -> "axis 5: riscv64, the seed starts, --refresh-only"
# mutant: refresh_not_asked scripts/install.sh - "&& ! _seed_starts bootstrap/asm; then" => "&& false; then" -> "axis 5: riscv64, the seed cannot start, --refresh-only"
# mutant: refresh_reason_unsaid scripts/install.sh - "    [ \"${ARCH}-${OS_SUFFIX}\" != x86_64-linux ] \\\n        || err \"--refresh-only:" => "    true \\\n        || err \"--refresh-only:" -> "axis 5: x86_64, the seed does not start, --refresh-only"
# mutant: clone_reason_unsaid scripts/install.sh - "    [ \"$ARCH\" != x86_64 ] || _seed_starts bootstrap/asm" => "    true || _seed_starts bootstrap/asm" -> "axis 5: x86_64, the seed does not start, no archive"
# mutant: no_git_no_help scripts/install.sh - "    [ \"$ARCH\" = x86_64 ] || _no_clone=" => "    true || _no_clone=" -> "axis 5: riscv64, no archive and no git"
# mutant: clone_not_asked scripts/install.sh - "    _seed_starts bootstrap/asm \\\n" => "    true \\\n" -> "axis 5: riscv64, the seed cannot start, no archive"
# mutant: slot_before_download scripts/install.sh - "TARBALL=\"cyrius-${VERSION}-${ARCH}-${OS_SUFFIX}.tar.gz\"\n" => "TARBALL=\"cyrius-${VERSION}-${ARCH}-${OS_SUFFIX}.tar.gz\"\nmkdir -p \"$CYRIUS_HOME/versions/$VERSION/bin\"\n" -> "axis 5: riscv64, 6.8.3"
# mutant: slot_before_unpack scripts/install.sh - "    tar xzf \"$TMPDIR/$TARBALL\" -C \"$TMPDIR\"\n" => "    mkdir -p \"$CYRIUS_HOME/versions/$VERSION/bin\"\n    tar xzf \"$TMPDIR/$TARBALL\" -C \"$TMPDIR\"\n" -> "axis 6: no bin/"
# mutant: bin_not_asked scripts/install.sh - "    [ -n \"$(ls -A \"$EXTRACTED/bin\" 2>/dev/null)\" ] \\\n" => "    true \\\n" -> "axis 6: no bin/"
# mutant: lib_not_asked scripts/install.sh - "    [ -n \"$(ls -A \"$EXTRACTED/lib\" 2>/dev/null)\" ] \\\n" => "    true \\\n" -> "axis 6: no lib/"
# mutant: empty_is_enough scripts/install.sh - "[ -n \"$(ls -A \"$EXTRACTED/lib\" 2>/dev/null)\" ]" => "[ -d \"$EXTRACTED/lib\" ]" -> "axis 6: an empty lib/"
# mutant: any_archive_will_do scripts/install.sh - "    [ -d \"$EXTRACTED\" ] \\\n" => "    true \\\n" -> "axis 6: another machine's"
# mutant: no_such_file_fetches scripts/install.sh - "    [ -f \"$CYRIUS_INSTALL_TARBALL\" ] || err " => "    [ -f \"$CYRIUS_INSTALL_TARBALL\" ] || echo " -> "axis 6: no such file"
# mutant: release_does_not_wait .github/workflows/release.yml - "build-aarch64, build-riscv64, build-macos" => "build-aarch64, build-macos" -> "axis 7"
# mutant: release_does_not_fetch .github/workflows/release.yml - "          name: release-riscv64\n          path: dist/\n\n      - uses: actions/download" => "          name: release-aarch64\n          path: dist/\n\n      - uses: actions/download" -> "axis 7"
set -u
NAME=riscv64_tarball_installs
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/scripts/qemu-ns.sh"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $NAME: no compiler at $CC"; exit 1; }
for t in tar gzip sha256sum awk cmp od dd; do command -v "$t" > /dev/null 2>&1 || { echo "SKIP: $NAME: no $t"; exit 77; }; done
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "${W:?}"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE
SKIPS=""
V=$(tr -d '[:space:]' < "$ROOT/VERSION"); STAGE="cyrius-$V-riscv64-linux"; TB="$STAGE.tar.gz"
_plain() { sed 's/\x1b\[[0-9;]*m//g' "$1"; }
_last() { _plain "$1" | grep . | tail -1 | cut -c1-300; }

# A checkout of what the builder reads, with the compiler under test as its build/cycc.
CO="$W/co"; mkdir -p "$CO/build" "$W/tmp"
cp "$ROOT/cyrius.cyml" "$ROOT/VERSION" "$ROOT/LICENSE" "$ROOT/LICENSE-THIRD-PARTY" "$CO/"; cp "$CC" "$CO/build/cycc"
for d in scripts lib programs cbt src; do cp -R "$ROOT/$d" "$CO/$d"; done

# ── axis 1 ──
rc=0
env -i PATH=/usr/bin:/bin HOME="$W/tmp" TMPDIR="$W/tmp" CYRIUS_BOUNDS=1 sh "$CO/scripts/build-linux-riscv64-tarball.sh" "$W/dist" > "$W/out" 2>&1 || rc=$?
if [ "$rc" != 0 ] || [ ! -s "$W/dist/$TB" ] || ! ( cd "$W/dist" && sha256sum -c "$TB.sha256" > /dev/null 2>&1 ); then
    bad "axis 1: the builder: exit $rc, $TB $([ -s "$W/dist/$TB" ] && echo "there, its .sha256 does not match" || echo missing): $(grep -m1 -E '^(ERROR|error)' "$W/out" || tail -1 "$W/out")"
    echo "FAIL: $NAME"; exit 1
fi
mkdir "$W/x"; tar xzf "$W/dist/$TB" -C "$W/x" || { echo "FAIL: $NAME: the archive does not unpack"; exit 1; }
X="$W/x/$STAGE"
if [ "$(ls -A "$W/x")" = "$STAGE" ]; then ok "axis 1: $TB, a .sha256 that matches, one top-level directory"
else bad "axis 1: the top level of $TB is $(ls -A "$W/x" | tr '\n' ' ')"; fi

# ── axis 2 ──
_rel() { sed -n '/^\[release\]/,/^\[/p' "$ROOT/cyrius.cyml" | grep -E "^$1[[:space:]]*=" | grep -oE '"[^"]+"' | tr -d '"'; }
BINS="cycc_cx $(_rel bins | grep -vx cybs | tr '\n' ' ')"; SCRIPTS=$(_rel scripts | tr '\n' ' ')
NB=$(echo $BINS | wc -w); NS=$(echo $SCRIPTS | wc -w)
[ "$NB" -ge 16 ] && [ "$NS" -ge 3 ] || { echo "FAIL: $NAME: read $NB programs and $NS scripts from cyrius.cyml (floors 16 and 3): the reader is blind"; exit 1; }
_rv() { [ "$(od -An -tx1 -N5 "$1" | tr -d ' \n')$(od -An -tx1 -j18 -N2 "$1" | tr -d ' \n')" = 7f454c4602f300 ]; }
red=$GATE_FAILS
for b in $BINS; do
    if [ ! -f "$X/bin/$b" ]; then bad "axis 2: bin/$b is MISSING"
    elif [ ! -x "$X/bin/$b" ] || ! _rv "$X/bin/$b"; then bad "axis 2: bin/$b is not an executable riscv64 ELF"; fi
done
got=$(ls -A "$X/bin" | LC_ALL=C sort | tr '\n' ' '); want=$(echo $BINS $SCRIPTS | tr ' ' '\n' | LC_ALL=C sort | tr '\n' ' ')
[ "$got" = "$want" ] || bad "axis 2: bin/ holds [$got], want [$want]"
( cd "$CO" && ./build/cycc < src/main_riscv64.cyr > "$W/cross" 2> /dev/null && chmod +x "$W/cross" && "$W/cross" < src/main_riscv64.cyr > "$W/native" 2> /dev/null ) \
    || { echo "FAIL: $NAME: src/main_riscv64.cyr does not build"; exit 1; }
cmp -s "$W/native" "$X/bin/cycc" || bad "axis 2: bin/cycc is not what the cross compiler of this tree writes for src/main_riscv64.cyr"
for s in $SCRIPTS; do
    f="$ROOT/scripts/shims/$s"; [ -f "$f" ] || f="$ROOT/scripts/$s"
    [ -x "$X/bin/$s" ] && cmp -s "$f" "$X/bin/$s" || bad "axis 2: bin/$s is not an executable copy of the tree's"
done
cmp -s "$X/scripts/cyriusly" "$ROOT/scripts/cyriusly" || bad "axis 2: scripts/cyriusly is not the tree's shell twin"
diff -r "$X/programs/cyrius-init-templates" "$ROOT/programs/cyrius-init-templates" > /dev/null 2>&1 || bad "axis 2: the templates are not the tree's"
cmp -s "$X/install.sh" "$ROOT/scripts/install.sh" || bad "axis 2: install.sh is not the tree's"
for f in VERSION LICENSE LICENSE-THIRD-PARTY; do cmp -s "$X/$f" "$ROOT/$f" || bad "axis 2: $f is not the tree's"; done
[ -s "$X/lib/syscalls_riscv64_linux.cyr" ] || bad "axis 2: lib/ has no syscalls_riscv64_linux.cyr"
if [ "$GATE_FAILS" = "$red" ]; then WHOLE=1; ok "axis 2: bin/ is the $NB riscv64 programs and the $NS scripts, and the rest of the archive is the tree's"
else WHOLE=0; fi

# ── axis 3 ──
mkdir -p "$W/qns"
NSOK=1; qemu_ns_setup riscv64 "$W/qns" || NSOK=0
if [ -z "$QEMU" ]; then SKIPS="$SKIPS axes 3 and 4: $QEMU_NS_WHY;"
elif [ "$WHOLE" = 0 ]; then echo "  not run: axes 3 and 4: the archive is not whole"
else
    R="$W/run"; mkdir -p "$R/h/.cyrius"; echo "$V" > "$R/h/.cyrius/current"; cd "$R" || exit 1
    red=$GATE_FAILS
    q() { env HOME="$R/h" CYRIUS_HOME="$R/h/.cyrius" TMPDIR="$W/tmp" "$QEMU" "$@"; }
    echo 'var x = 42;' > p.cyr
    q "$X/bin/cycc" < p.cyr > p 2> /dev/null; chmod +x p; rc=0; q ./p || rc=$?
    [ $rc = 42 ] || bad "axis 3: the program that bin/cycc writes exits $rc, want 42"
    q "$X/bin/cycc_cx" < p.cyr > p.cyx 2> /dev/null; rc=0; q "$X/bin/cxvm" p.cyx || rc=$?
    [ $rc = 42 ] || bad "axis 3: the .cyx that bin/cycc_cx writes exits $rc in bin/cxvm, want 42"
    q "$X/bin/cyrius" version 2>&1 | grep -x "cyrius $V" > /dev/null || bad "axis 3: bin/cyrius version does not say cyrius $V"
    q "$X/bin/cyriusly" version 2>&1 | grep -x "cyriusly $V" > /dev/null || bad "axis 3: bin/cyriusly version does not say cyriusly $V"
    printf 'fn f(){\nreturn 1;\n}\n' > f.cyr
    q "$X/bin/cyrfmt" f.cyr 2>&1 | grep -x '    return 1;' > /dev/null || bad "axis 3: bin/cyrfmt does not indent a body"
    ( cd "$CO" && ./build/cycc < programs/cyrsign.cyr > "$W/xsign" 2> /dev/null ) && chmod +x "$W/xsign" || { echo "FAIL: $NAME: programs/cyrsign.cyr does not build"; exit 1; }
    "$W/xsign" keygen > key; sed -n 's/^pub *//p' key > pub; echo one > SUMS; echo two > other
    CYRIUS_RELEASE_SK=$(sed -n 's/^seed *//p' key) "$W/xsign" sign SUMS > /dev/null
    rc=0; q "$X/bin/cyrsign" verify SUMS SUMS.sig pub > /dev/null 2>&1 || rc=$?
    rc2=0; q "$X/bin/cyrsign" verify other SUMS.sig pub > /dev/null 2>&1 || rc2=$?
    [ $rc = 0 ] && [ $rc2 != 0 ] || bad "axis 3: bin/cyrsign on a signature made on x86_64: $rc for the file, $rc2 for another one (want 0, and not 0)"
    # A program that starts prints its usage, or what it misses, and ends by itself.
    for b in $BINS; do
        case $b in cycc | cycc_cx) continue ;; esac
        rc=0; q "$X/bin/$b" < /dev/null > start 2>&1 || rc=$?
        [ $rc -lt 126 ] && [ -s start ] || bad "axis 3: bin/$b with no argument: exit $rc, $(wc -c < start) bytes printed"
    done
    [ "$GATE_FAILS" = "$red" ] && ok "axis 3: under qemu the compilers, the VM, the CLI, cyriusly, cyrfmt and cyrsign work, and the rest starts"
    cd "$ROOT" || exit 1
fi

# ── the stubs of axes 4 to 6 ──
UN=$(command -v uname)
mkdir -p "$W/stub"
printf '#!/bin/sh\n[ "${1:-}" = -m ] && { echo "${FAKE_M:-riscv64}"; exit 0; }\nexec "%s" "$@"\n' "$UN" > "$W/stub/uname"
chmod +x "$W/stub/uname"

# ── axis 4 ──
if [ -n "$QEMU" ] && [ "$WHOLE" = 1 ]; then
    if [ "$NSOK" = 0 ]; then SKIPS="$SKIPS axis 4: $QEMU_NS_WHY;"
    else
        N="$W/ns"; mkdir -p "$N/stub" "$N/h" "$N/tmp"
        cp "$W/dist/$TB" "$W/dist/$TB.sha256" "$ROOT/scripts/install.sh" "$ROOT/scripts/funcgate-posix.sh" "$N/"; cp "$W/stub/uname" "$N/stub/"
        cat > "$N/in.sh" <<IN
J=\$PWD
export HOME="\$J/h" TMPDIR="\$J/tmp" CYRIUS_HOME="\$J/h/.cyrius" PATH="\$J/stub:/usr/bin:/bin"
rc=0; CYRIUS_VERSION=$V CYRIUS_INSTALL_TARBALL="\$J/$TB" sh install.sh > inst.out 2>&1 || rc=\$?
rc2=0; sh funcgate-posix.sh "\$CYRIUS_HOME/bin/cyrius" "\$J/flow" "\$CYRIUS_HOME" > flow.out 2>&1 || rc2=\$?
"\$CYRIUS_HOME/bin/cyriusly" list > list.out 2>&1
echo "install \$rc, flow \$rc2" > verdict
IN
        ( qemu_ns_exec "$N" env -i PATH=/usr/bin:/bin sh in.sh ) > "$W/ns.out" 2>&1 || true
        if [ "$(cat "$N/verdict" 2> /dev/null)" = "install 0, flow 0" ] && grep -q 'checksum verified' "$N/inst.out" && grep -q '^FUNCGATE_OK' "$N/flow.out" \
           && grep -qxF "  * $V (active)" "$N/list.out" && cmp -s "$N/h/.cyrius/versions/$V/bin/cycc" "$W/native"; then
            ok "axis 4: install.sh installs it on a riscv64 machine, and init, lib sync, deps, build and run pass there"
        else bad "axis 4: $(cat "$N/verdict" 2> /dev/null || head -1 "$W/ns.out"); install.sh: $(_last "$N/inst.out"); the flow: $(tail -1 "$N/flow.out")"; fi
    fi
fi

# ── axis 5 ──
# curl has nothing, and says what it was asked for; git "clones" the mini tree $W/src, whose bootstrap.sh says that it ran.
printf '#!/bin/sh\necho "$*" >> "%s"\nexit 22\n' "$W/curl.log" > "$W/stub/curl"
printf '#!/bin/sh\nif [ "$1" != clone ]; then "%s" "$@"; exit; fi\necho "$*" >> "%s"\nfor d in "$@"; do :; done\ncp -R "%s/." "$d/"\n' \
    "$(command -v git || echo false)" "$W/git.log" "$W/src" > "$W/stub/git"
chmod +x "$W/stub/curl" "$W/stub/git"
mkdir -p "$W/src/bootstrap" "$W/src/build" "$W/src/lib" "$W/src/scripts" "$W/cwd"
cp "$ROOT/bootstrap/asm" "$ROOT/bootstrap/asm.cyr" "$ROOT/bootstrap/cybs.cyr" "$W/src/bootstrap/"
printf 'echo ran >> "%s"\nexit 1\n' "$W/boot.log" > "$W/src/bootstrap/bootstrap.sh"
cp "$ROOT/scripts/install.sh" "$W/src/scripts/"; cp "$CC" "$W/src/build/cycc"; echo 9.9.9 > "$W/src/VERSION"
echo 'fn x(): i64 { return 0; }' > "$W/src/lib/x.cyr"
printf '[release]\nbins = ["cycc", "cybs"]\ncross_bins = []\nscripts = []\n' > "$W/src/cyrius.cyml"
cp "$W/src/bootstrap/asm" "$W/seed.runs"; cp "$W/src/bootstrap/asm" "$W/seed.foreign"
printf '\376\377' | dd of="$W/seed.foreign" bs=1 seek=18 conv=notrunc 2> /dev/null
[ "$("$W/seed.runs" < /dev/null | od -An -tx1 -N4 | tr -d ' \n')" = 7f454c46 ] || { echo "SKIP: $NAME: this machine cannot start bootstrap/asm"; exit 77; }
rc=0; "$W/seed.foreign" < /dev/null > "$W/out" 2>&1 || rc=$?
# (a program is asked for by its first bytes: the shell's refusal names $W, and a random name can hold the letters ELF)
[ $rc = 126 ] && [ "$(od -An -tx1 -N4 "$W/out" | tr -d ' \n')" != 7f454c46 ] || { echo "FAIL: $NAME: the seed that is for no machine started (exit $rc)"; exit 1; }
# inst <dir> <machine> [NAME=value...] <install.sh and its arguments>: a home that is not there yet, unless KEEP=1
KEEP=0
inst() {
    _id=$1; _im=$2; shift 2
    [ "$KEEP" = 1 ] || rm -rf "${W:?}/home"
    rm -f "$W/curl.log" "$W/git.log" "$W/boot.log"; : > "$W/curl.log"
    RC=0
    ( cd "$_id" && env -i FAKE_M="$_im" PATH="$W/stub:/usr/bin:/bin" HOME="$W/uh" CYRIUS_HOME="$W/home" TMPDIR="$W/tmp" "$@" ) > "$W/out" 2>&1 || RC=$?
    _plain "$W/out" > "$W/said"
}
# said <text>: the installer's error is one line, and has the text
said() { [ "$(grep -c '^  x ' "$W/said")" = 1 ] && grep '^  x ' "$W/said" | grep -F -- "$1" > /dev/null; }
_what() { echo "exit $RC, $([ -e "$W/home/versions" ] && echo "versions/ holds: $(ls "$W/home/versions" | tr '\n' ' ')" || echo "no versions/"), clones: $(cat "$W/git.log" 2> /dev/null | wc -l), bootstrap.sh $([ -e "$W/boot.log" ] && echo ran || echo "did not run"): $(_last "$W/out")"; }

for sign in "" " with a cyrsign there"; do
    rm -rf "${W:?}/home"; KEEP=0
    if [ -n "$sign" ]; then KEEP=1; mkdir -p "$W/home/bin"; printf '#!/bin/sh\nexit 1\n' > "$W/home/bin/cyrsign"; chmod +x "$W/home/bin/cyrsign"; fi
    inst "$W/cwd" riscv64 CYRIUS_VERSION=6.8.3 sh "$ROOT/scripts/install.sh"
    if [ $RC = 1 ] && said "there is no Cyrius 6.8.3 for riscv64-linux: the first release that has one is 6.8.4" && said "CYRIUS_VERSION=6.8.4 sh install.sh" \
       && grep -q '/6\.8\.3/cyrius-6\.8\.3-riscv64-linux\.tar\.gz ' "$W/curl.log" && [ ! -e "$W/git.log" ] && [ "$(ls -A "$W/home" 2> /dev/null)" = "${sign:+bin}" ]; then
        ok "axis 5: riscv64, 6.8.3$sign: one line that names the first release; no clone, nothing written"
    else bad "axis 5: riscv64, 6.8.3$sign: $(_what)"; fi
done
KEEP=0
mv "$W/stub/git" "$W/git.clones"; printf '#!/bin/sh\nexit 127\n' > "$W/stub/git"; chmod +x "$W/stub/git"
for m in riscv64 aarch64 x86_64; do
    inst "$W/cwd" $m CYRIUS_VERSION=9.9.9 sh "$ROOT/scripts/install.sh"
    h=0; said "ask for a release that has an archive for $m-linux: CYRIUS_VERSION=<version> sh install.sh" && h=1
    if [ $RC = 1 ] && said "could not clone tag 9.9.9" && said "Verify the tag exists, and that git is installed." && [ $h = "$([ $m = x86_64 ] && echo 0 || echo 1)" ] && [ ! -e "$W/home" ]; then
        ok "axis 5: $m, no archive and no git: one line that says what works, nothing written"
    else bad "axis 5: $m, no archive and no git: $(_what)"; fi
done
mv "$W/git.clones" "$W/stub/git"
cp "$W/seed.foreign" "$W/src/bootstrap/asm"
inst "$W/cwd" x86_64 CYRIUS_VERSION=9.9.9 sh "$ROOT/scripts/install.sh"
if [ $RC = 1 ] && said "bootstrap/asm, the seed, does not start in the clone: " && grep -qiE "bootstrap/asm: .*format.*; is $W/tmp on a file system mounted noexec\\? Another place for the clone: TMPDIR=<directory> sh install.sh\$" "$W/said" \
   && [ -s "$W/git.log" ] && [ ! -e "$W/boot.log" ] && [ ! -e "$W/home" ]; then ok "axis 5: x86_64, the seed does not start, no archive: one line with the reason and TMPDIR's directory; the clone's bootstrap.sh does not run, nothing written"
else bad "axis 5: x86_64, the seed does not start, no archive: $(_what)"; fi
inst "$W/src" x86_64 sh scripts/install.sh --refresh-only
if [ $RC = 1 ] && said "bootstrap/asm, the seed, does not start here: " && grep -qiE 'bootstrap/asm: .*format.*; is this directory on a file system mounted noexec\?$' "$W/said" && [ ! -e "$W/home" ]; then
    ok "axis 5: x86_64, the seed does not start, --refresh-only: one line with the reason, nothing written"
else bad "axis 5: x86_64, the seed does not start, --refresh-only: $(_what)"; fi
for m in riscv64 aarch64; do
    cp "$W/seed.foreign" "$W/src/bootstrap/asm"
    inst "$W/cwd" $m CYRIUS_VERSION=9.9.9 sh "$ROOT/scripts/install.sh"
    if [ $RC = 1 ] && said "no prebuilt Cyrius 9.9.9 for $m-linux could be fetched, and this machine cannot build it" && said "CYRIUS_VERSION=<version> sh install.sh" \
       && [ -s "$W/git.log" ] && [ ! -e "$W/boot.log" ] && [ ! -e "$W/home" ]; then ok "axis 5: $m, the seed cannot start, no archive: one line; the clone's bootstrap.sh does not run, nothing written"
    else bad "axis 5: $m, the seed cannot start, no archive: $(_what)"; fi
    inst "$W/src" $m sh scripts/install.sh --refresh-only
    if [ $RC = 1 ] && said "this machine ($m-linux) cannot start them. Install a release instead: sh scripts/install.sh" && [ ! -e "$W/home" ]; then
        ok "axis 5: $m, the seed cannot start, --refresh-only: one line, nothing written"
    else bad "axis 5: $m, the seed cannot start, --refresh-only: $(_what)"; fi
    cp "$W/seed.runs" "$W/src/bootstrap/asm"
    inst "$W/cwd" $m CYRIUS_VERSION=9.9.9 sh "$ROOT/scripts/install.sh"
    if [ $RC != 0 ] && [ -s "$W/git.log" ] && [ -s "$W/boot.log" ] && [ ! -e "$W/home/versions" ]; then ok "axis 5: $m, the seed starts, no archive: the source install begins; it fails, and leaves no slot"
    else bad "axis 5: $m, the seed starts, no archive: $(_what)"; fi
    inst "$W/src" $m sh scripts/install.sh --refresh-only
    if [ $RC = 0 ] && [ -x "$W/home/versions/9.9.9/bin/cycc" ] && [ -x "$W/home/versions/9.9.9/bin/cybs" ] && [ -s "$W/home/versions/9.9.9/lib/x.cyr" ]; then
        ok "axis 5: $m, the seed starts, --refresh-only: the slot is filled"
    else bad "axis 5: $m, the seed starts, --refresh-only: $(_what)"; fi
done

# ── axis 6 ──
( cd "$ROOT" && "$CC" < programs/cyriusly.cyr > "$W/cyriusly" 2> /dev/null ) && chmod +x "$W/cyriusly" || { echo "FAIL: $NAME: programs/cyriusly.cyr does not build"; exit 1; }
lists() { env HOME="$W/uh" CYRIUS_HOME="$W/home" "$W/cyriusly" list 2>&1 | grep '9\.9\.9' > /dev/null; }
# arch <name of the top directory>: a small archive to spoil, in $A
arch() { rm -rf "${W:?}/a"; A="$W/a/$1"; mkdir -p "$A/bin" "$A/lib"; printf '#!/bin/sh\necho new\n' > "$A/bin/cycc"; chmod +x "$A/bin/cycc"; cp "$W/src/lib/x.cyr" "$A/lib/"; }
OWN=cyrius-9.9.9-riscv64-linux
# refused <what is wrong with $A> <text>: with no 9.9.9 there, then over one
refused() {
    ( cd "$W/a" && tar czf "$W/a.tar.gz" * ) || exit 1
    inst "$W/cwd" riscv64 CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/a.tar.gz" sh "$ROOT/scripts/install.sh"
    if [ $RC = 1 ] && said "$2" && [ ! -e "$W/home/versions" ] && ! lists; then :
    else bad "axis 6: $1: $(_what)$(lists && echo "; cyriusly list shows it")"; return; fi
    rm -rf "${W:?}/home"; mkdir -p "$W/home/versions/9.9.9/bin" "$W/home/versions/9.9.9/lib"
    echo old > "$W/home/versions/9.9.9/bin/cycc"; echo old > "$W/home/versions/9.9.9/lib/x.cyr"
    KEEP=1; inst "$W/cwd" riscv64 CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/a.tar.gz" sh "$ROOT/scripts/install.sh"; KEEP=0
    if [ $RC = 1 ] && [ "$(cat "$W/home/versions/9.9.9/bin/cycc" "$W/home/versions/9.9.9/lib/x.cyr" 2>&1 | tr '\n' ' ')" = "old old " ]; then
        ok "axis 6: $1: refused by name, no slot, cyriusly list does not show 9.9.9; over an installed 9.9.9 its files stay"
    else bad "axis 6: $1: over an installed 9.9.9: $(_what); its bin/cycc: $(head -c 40 "$W/home/versions/9.9.9/bin/cycc" 2>&1 | tr '\n' ' ')"; fi
}
arch $OWN; rm -rf "${A:?}/bin"; refused "no bin/" "has no bin/"
arch $OWN; rm -f "${A:?}/bin/cycc"; refused "an empty bin/" "has no bin/"
arch $OWN; rm -rf "${A:?}/lib"; refused "no lib/" "has no lib/"
arch $OWN; rm -f "${A:?}/lib/x.cyr"; refused "an empty lib/" "has no lib/"
arch cyrius-9.9.9-aarch64-linux; refused "another machine's" "it holds cyrius-9.9.9-aarch64-linux and this install wants $OWN"
arch cyrius-9.9.8-riscv64-linux; refused "another version's" "it holds cyrius-9.9.8-riscv64-linux and this install wants $OWN"
arch $OWN; ( cd "$W/a" && tar czf "$W/a.tar.gz" * )
inst "$W/cwd" riscv64 CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/a.tar.gz" sh "$ROOT/scripts/install.sh"
if [ $RC = 0 ] && lists && [ "$("$W/home/bin/cycc")" = new ] && [ -s "$W/home/lib/x.cyr" ]; then ok "axis 6: the whole one installs, and cyriusly list shows 9.9.9"
else bad "axis 6: the whole one: $(_what)"; fi
inst "$W/cwd" riscv64 CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/no-such.tar.gz" sh "$ROOT/scripts/install.sh"
if [ $RC = 1 ] && said "CYRIUS_INSTALL_TARBALL names no file: $W/no-such.tar.gz" && [ ! -s "$W/curl.log" ] && [ ! -e "$W/git.log" ] && [ ! -e "$W/home" ]; then
    ok "axis 6: no such file: refused by its path, nothing fetched"
else bad "axis 6: no such file: $(_what), fetched: $(head -1 "$W/curl.log")"; fi

# ── axis 7 ──
WF="$ROOT/.github/workflows/release.yml"
J=$(awk '/^  [a-z0-9-]+:$/ { j = $1; sub(/:$/, "", j) } /^ *sh scripts\/build-linux-riscv64-tarball\.sh dist$/ { print j }' "$WF")
A=$(awk -v j="$J" '/^  [a-z0-9-]+:$/ { on = ($1 == j ":") } on && /upload-artifact@/ { u = 1 } on && u && /^ *name: / { print $2; exit }' "$WF")
REL=$(awk '/^  release:$/ { on = 1; next } on && /^  [a-z0-9-]+:$/ { exit } on' "$WF")
if [ -n "$J" ] && [ -n "$A" ] && printf '%s\n' "$REL" | grep -E '^ *needs: ' | tr -d '[],' | tr ' ' '\n' | grep -x "$J" > /dev/null \
   && printf '%s\n' "$REL" | grep -A2 'download-artifact@' | grep -x " *name: $A" > /dev/null; then ok "axis 7: release.yml's $J builds it, and the release waits for it and downloads $A"
else bad "axis 7: release.yml: the job that runs the builder is '$J', its artifact '$A'; the release job does not wait for it, or does not download it"; fi

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $NAME: $GATE_FAILS row(s) red"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $NAME: $GATE_ROWS rows passed;$SKIPS (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME: $GATE_ROWS rows"
