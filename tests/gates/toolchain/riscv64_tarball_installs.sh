#!/bin/sh
# Gate: the riscv64 Linux release archive holds a whole toolchain for riscv64 (6.8.4). Through 6.8.3 no release ran there.
#
# AXES
#   1  scripts/build-linux-riscv64-tarball.sh, run with a mode of the caller's shell set, exits 0 and writes the archive and
#      a .sha256 that matches, one top-level directory in it
#   2  its bin/ is exactly cycc_cx, every [release] bin but cybs (x86_64 assembly) and every [release] script, each program
#      a riscv64 ELF; bin/cycc has the bytes that the cross compiler of this tree writes for src/main_riscv64.cyr; the shell
#      twin, the templates and install.sh are the tree's
#   3  (qemu-riscv64) cycc, cycc_cx with cxvm, cyrius, cyriusly and cyrfmt do their work, cyrsign takes a signature that the
#      x86_64 cyrsign made and refuses it for another file, and every other program starts
#   7  release.yml: one job runs the builder and uploads what it wrote, and `release` waits for it and downloads it
#
# Without qemu-riscv64, or where the system has neither the namespace nor an entry, axis 3 says so and the gate exits 77.
# On the board: the rv leg of scripts/cross-os-selfhost.sh. CHANGELOG [6.8.4]
# mutant: cross_as_native scripts/build-linux-riscv64-tarball.sh - "\"$WORK/cc_x\" < src/main_riscv64.cyr > \"$WORK/$STAGE/bin/cycc\"" => "cp \"$WORK/cc_x\" \"$WORK/$STAGE/bin/cycc\"" -> "axis 1"
# mutant: a_bin_left_out scripts/release-bins.sh _skip "cybs|cycc|cyrius)" => "cybs|cycc|cyrius|cyrld)" -> "axis 2: bin/cyrld is MISSING"
# mutant: callers_mode_ships scripts/build-linux-riscv64-tarball.sh - "unset CYRIUS_BOUNDS " => "unset " -> "axis 2: bin/cycc is not"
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
cp "$ROOT/cyrius.cyml" "$ROOT/VERSION" "$ROOT/LICENSE" "$CO/"; cp "$CC" "$CO/build/cycc"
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
[ -s "$X/lib/syscalls_riscv64_linux.cyr" ] || bad "axis 2: lib/ has no syscalls_riscv64_linux.cyr"
if [ "$GATE_FAILS" = "$red" ]; then WHOLE=1; ok "axis 2: bin/ is the $NB riscv64 programs and the $NS scripts, and the rest of the archive is the tree's"
else WHOLE=0; fi

# ── axis 3 ──
mkdir -p "$W/qns"
NSOK=1; qemu_ns_setup riscv64 "$W/qns" || NSOK=0
if [ -z "$QEMU" ]; then SKIPS="$SKIPS axis 3: $QEMU_NS_WHY;"
elif [ "$WHOLE" = 0 ]; then echo "  not run: axis 3: the archive is not whole"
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
