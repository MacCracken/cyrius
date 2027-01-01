#!/bin/sh
# tests/gates/toolchain/cyriusly_setup_bootstrap_and_env.sh — 6.7.12
#
# The compiled `cyriusly setup` (programs/cyriusly.cyr `_cmd_setup`, the Linux x86_64 tarball's
# cyriusly) refuses by name without build/cycc, builds no cross_bins, and installs the DEFAULT
# build of every tool whatever compile-mode switch the caller's shell holds.
#
# THE FILED DEFECT (docs/development/issues/archived/2026-10-12-cyriusly-setup-bootstrap-cross-loop-and-env.md),
# measured on the 6.7.10 slot-open tree:
#   (a) build/cycc missing: setup ran `sh bootstrap/bootstrap.sh` — which assembles cybs and asm
#       from the seed and builds no cycc — and carried on: 15 compiles against the missing
#       compiler (`./build/cycc: No such file or directory`), `built 0 tool(s)`, 15 zero-byte
#       build/<tool> files left by the `>` redirects, then install.sh failed by another name, rc 1.
#   (b) its cross loop stripped the `cc5_` prefix retired at v6.0.0, so every [release] cross_bins
#       name mapped to a src/main_<name>.cyr that does not exist and it never built anything
#       (correcting the prefix would be WRONG: cycc_win needs CYRIUS_TARGET_WIN=1, and
#       cycc-native-aarch64 is built by cycc_aarch64). install.sh --refresh-only owns them.
#   (c) CYRIUS_BOUNDS=1 in the caller's shell: setup exited 0 and the installed bin/cyrfmt was the
#       bounds build (99,280 B), not the default (95,144 B) — the case 6.7.9 closed in the twin.
# The fix (the decided shape: REFUSE rather than derive — deriving would add a compiler-building
# path outside the gated seed-derive script): after bootstrap.sh, a still-missing build/cycc is
# refused by name before any build; the cross loop is gone; the tool loop and the install step
# run behind `unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE;`
# (the static half is bounds_mode_checked.sh row E4).
#
# HOW — a `git archive HEAD` copy of this checkout (build/cycc is tracked) and THIS tree's cyriusly;
# HOME and CYRIUS_HOME are throwaways under the gate's temp dir (checked before each run: the live
# store is never written).
#   A  build/cycc removed: rc 1; the refusal named (`bootstrap did not produce build/cycc`, naming
#      `git checkout build/cycc` and scripts/seed-derive-cycc.sh); no compile ran (no
#      `./build/cycc: No such file`, no `built N tool(s)`); no zero-byte file under build/ and no
#      tool built; no store slot written; build/cycc still absent.
#   B  STATIC: `_cmd_setup` carries no cross_bins loop (no `cc5_`, no `$CROSS`).
#   C  build/cycc present, CYRIUS_BOUNDS=1 inherited: rc 0, and the installed bin/cyrfmt is
#      byte-identical to the default build of programs/cyrfmt.cyr (anti-vacuous: the
#      CYRIUS_BOUNDS=1 build differs). Both references are built in the checkout copy by its own
#      build/cycc (6.7.15): the row holds whatever compiler this tree or CYCC holds.
#   D  6.8.4: a machine that cannot start the seed. All that a checkout is built with is an x86_64 Linux program, so
#      elsewhere setup printed "Exec format error" once a tool, said `built 0 tool(s)` and failed in install.sh, and
#      bootstrap/bootstrap.sh ended in rc 126 with an empty build/cybs left. The compiled setup, the shell twin's
#      and bootstrap.sh, in a small checkout whose seed has the number of no machine in its ELF header: rc 1, one
#      error line, what to do instead, nothing built and no slot. With the seed as it is and a `uname` that says
#      aarch64 (a machine with an emulator) both setups fill the slot: the name of the machine is not asked.
#      The question, `_seed_starts`, has one text in the shell scripts that ask it. Which source bootstrap.sh names
#      for each machine: self_host_src_per_target.sh axis 8.
#      On x86_64 Linux the machine is not the reason (a checkout mounted noexec is one): D1n and D3n want one line with what
#      the shell said, "Permission denied" there and "Exec format error" for this seed. It was thrown away, and all three
#      said that this x86_64 Linux machine cannot start x86_64 Linux programs.
# mutant: setup_not_asked programs/cyriusly.cyr _cmd_setup "if (seed_rc == 3) {" => "if (seed_rc == 99) {" -> "D1 compiled"
# mutant: setup_reason_unsaid programs/cyriusly.cyr - "[ \\\"$(uname -s)-$(uname -m)\\\" = Linux-x86_64 ] || exit 3;" => "exit 3;" -> "D1n compiled"
# mutant: setup_goes_on programs/cyriusly.cyr _cmd_setup "    if (seed_rc == 4) { return 1; }\n" => "" -> "D1n compiled"
# mutant: twin_reason_unsaid scripts/cyriusly - "            if [ \"$(uname -s)-$(uname -m)\" = Linux-x86_64 ]; then   # the machine can" => "            if false; then   # the machine can" -> "D1n twin"
# mutant: boot_reason_unsaid bootstrap/bootstrap.sh - "if [ \"$_on\" = \"Linux x86_64\" ]; then" => "if false; then" -> "D3n"
# mutant: setup_asks_uname programs/cyriusly.cyr - "s=$(bootstrap/asm < /dev/null 2>/dev/null | od -An -tx1 -N4 | tr -d ' \\\\n'); [ \\\"$s\\\" = 7f454c46 ]" => "[ $(uname -m) = x86_64 ]" -> "D2 compiled"
# mutant: twin_not_asked scripts/cyriusly - "        if ! _seed_starts bootstrap/asm; then\n" => "        if false; then\n" -> "D1 twin"
# mutant: twin_asks_uname scripts/cyriusly - "        if ! _seed_starts bootstrap/asm; then\n" => "        if [ \"$(uname -m)\" != x86_64 ]; then\n" -> "D2 twin"
# mutant: boot_not_asked bootstrap/bootstrap.sh - "if ! _seed_starts \"$DIR/asm\"; then" => "if false; then" -> "D3"
# mutant: boot_dir_first bootstrap/bootstrap.sh - "if ! _seed_starts \"$DIR/asm\"; then" => "mkdir -p \"$ROOT/build\"\nif ! _seed_starts \"$DIR/asm\"; then" -> "D3"
# mutant: question_drifts bootstrap/bootstrap.sh _seed_starts "chmod +x \"$1\" 2>/dev/null || true" => "chmod +x \"$1\"" -> "D4"
#
# MUTATION PROOF (each a scratch copy of the tree with programs/cyriusly.cyr mutated, run through
# THIS gate; GREEN 10/10 on the real tree):
#   MA  the post-bootstrap build/cycc check removed                  RED 4: A2-A5 (15 `No such file`,
#                                                                    `built 0 tool(s)`, 15 zero-byte
#                                                                    files, a versions/ dir; A1 stays
#                                                                    green: install.sh's own rc 1)
#   MB  the 6.7.11 cross loop restored                               RED 1: B1
#   MC  the `unset` dropped from the tool loop's shell line          RED 1: C2 (the bounds cyrfmt)
set -u
G=cyriusly_setup_bootstrap_and_env
# The reference builds below are the DEFAULT build: the caller's own switches stay out of them.
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G — no compiler at $CC"; exit 1; }
command -v git > /dev/null 2>&1 || { echo "FAIL: $G — needs git (the checkout copy is a git archive)"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
fails=0
checks=0
check() {
    checks=$((checks + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}

# THIS tree's cyriusly (never build/cyriusly, the store or PATH).
if ! "$CC" < programs/cyriusly.cyr > "$T/cyriusly" 2> "$T/cy.err" || [ ! -s "$T/cyriusly" ]; then
    echo "FAIL: $G — programs/cyriusly.cyr does not build: $(grep -m1 -i error "$T/cy.err")"; exit 1
fi
chmod +x "$T/cyriusly"
# The version is the COPY's (`co` archives HEAD), read where C2 installs it: the working tree's VERSION
# is the next one during a release's bump, before its commit (6.8.0's close read versions/6.8.0, which a
# 6.7.24 copy never writes: a false RED).
# co <dir>: a clean checkout copy (the tracked build/cycc included).
co() {
    mkdir -p "$1" && git -C "$ROOT" archive HEAD | tar -x -C "$1" \
        || { echo "FAIL: $G — git archive of the checkout failed"; exit 1; }
}
# setup_in <checkout> <home> <cyrius_home> <log> [VAR=value ...] -> RC
setup_in() {
    _co=$1; _h=$2; _ch=$3; _log=$4; shift 4
    case "$_ch" in "$T"/*) ;; *) echo "FAIL: $G — CYRIUS_HOME $_ch is not a throwaway under $T"; exit 1 ;; esac
    case "$_h" in "$T"/*) ;; *) echo "FAIL: $G — HOME $_h is not a throwaway under $T"; exit 1 ;; esac
    mkdir -p "$_h"
    RC=0
    (cd "$_co" && env "$@" HOME="$_h" CYRIUS_HOME="$_ch" timeout 600 "$T/cyriusly" setup < /dev/null) > "$_log" 2>&1 || RC=$?
}

echo "== A: build/cycc missing — refused by name, nothing built =="
co "$T/a"
rm -f "$T/a/build/cycc"
setup_in "$T/a" "$T/ha" "$T/cha" "$T/a.log"
check "A1 setup exits 1" 1 "$RC"
check "A2 the refusal is named, with both remedies" "1 1 1" \
    "$(grep -c 'error: bootstrap did not produce build/cycc' "$T/a.log") $(grep -c 'git checkout build/cycc' "$T/a.log") $(grep -c 'scripts/seed-derive-cycc.sh' "$T/a.log")"
check "A3 no compile ran (no 'build/cycc: No such file', no 'built N tool(s)')" "0 0" \
    "$(grep -c 'build/cycc: No such file' "$T/a.log") $(grep -c 'built [0-9]* tool' "$T/a.log")"
check "A4 no zero-byte file under build/, no tool built (build/cyrfmt)" "0 absent" \
    "$(find "$T/a/build" -type f -size 0 | wc -l | tr -d ' ') $([ -e "$T/a/build/cyrfmt" ] && echo present || echo absent)"
check "A5 no store slot written" absent "$([ -e "$T/cha/versions" ] && echo present || echo absent)"
check "A6 build/cycc still absent (setup derives no compiler)" absent "$([ -e "$T/a/build/cycc" ] && echo present || echo absent)"

echo "== B: no cross_bins loop (install.sh --refresh-only owns them) =="
S0=$(grep -n '^fn _cmd_setup(' programs/cyriusly.cyr | head -1 | cut -d: -f1)
[ -n "$S0" ] || { echo "FAIL: $G — programs/cyriusly.cyr has no fn _cmd_setup"; exit 1; }
E0=$(awk -v s="$S0" 'NR > s && /^fn / { print NR - 1; exit }' programs/cyriusly.cyr)
check "B1 _cmd_setup names no cc5_ and no \$CROSS loop" 0 \
    "$(awk -v s="$S0" -v e="${E0:-999999}" 'NR >= s && NR <= e && !/^[[:space:]]*#/ && /cc5_|\$CROSS/' programs/cyriusly.cyr | wc -l | tr -d ' ')"

echo "== C: CYRIUS_BOUNDS=1 inherited — the default build is installed =="
# The references are built in the checkout copy with ITS compiler and sources — what `cyriusly setup` builds
# with — so C2 compares like with like when this tree's build/cycc (or CYCC) is not the committed one: built
# with "$CC" it was a false RED in any tree whose compiler emits other code (CHANGELOG [6.7.15]).
co "$T/c"
(cd "$T/c" && ./build/cycc < programs/cyrfmt.cyr > "$T/cyrfmt.plain" 2> /dev/null)
(cd "$T/c" && CYRIUS_BOUNDS=1 ./build/cycc < programs/cyrfmt.cyr > "$T/cyrfmt.bounds" 2> /dev/null)
check "C0 anti-vacuous: the CYRIUS_BOUNDS=1 build of cyrfmt differs from the default" differs \
    "$(cmp -s "$T/cyrfmt.plain" "$T/cyrfmt.bounds" && echo same || echo differs)"
setup_in "$T/c" "$T/hc" "$T/chc" "$T/c.log" CYRIUS_BOUNDS=1
check "C1 setup exits 0" 0 "$RC"
check "C2 the installed bin/cyrfmt is the default build, byte for byte" identical \
    "$(cmp -s "$T/chc/versions/$(tr -d '[:space:]' < "$T/c/VERSION")/bin/cyrfmt" "$T/cyrfmt.plain" && echo identical || echo differs)"

echo "== D: the seed cannot start on this machine (6.8.4) =="
mkdir -p "$T/stub" "$T/tmp"
printf '#!/bin/sh\n[ "${1:-}" = -m ] && { echo "${FAKE_M:-x86_64}"; exit 0; }\nexec "%s" "$@"\n' "$(command -v uname)" > "$T/stub/uname"
chmod +x "$T/stub/uname"
cp bootstrap/asm "$T/seed.runs"; cp bootstrap/asm "$T/seed.foreign"; chmod +x "$T/seed.runs" "$T/seed.foreign"
printf '\376\377' | dd of="$T/seed.foreign" bs=1 seek=18 conv=notrunc 2> /dev/null
[ "$("$T/seed.runs" < /dev/null | od -An -tx1 -N4 | tr -d ' \n')" = 7f454c46 ] || { echo "SKIP: $G — this machine cannot start bootstrap/asm"; exit 77; }
# (a program is asked for by its first bytes: the shell's refusal names $T, and a random name can hold the letters ELF)
if "$T/seed.foreign" < /dev/null > "$T/seed.out" 2>&1 || [ "$(od -An -tx1 -N4 "$T/seed.out" | tr -d ' \n')" = 7f454c46 ]; then echo "FAIL: $G — the seed that is for no machine started"; exit 1; fi
# mini <dir> <seed>: a checkout with one tool, one lib file and the compiler under test
mini() {
    mkdir -p "$1/bootstrap" "$1/build" "$1/lib" "$1/programs" "$1/scripts"
    cp "$2" "$1/bootstrap/asm"; cp bootstrap/bootstrap.sh bootstrap/asm.cyr bootstrap/cybs.cyr "$1/bootstrap/"
    cp scripts/install.sh "$1/scripts/"; cp "$CC" "$1/build/cycc"; echo 9.9.9 > "$1/VERSION"
    echo 'syscall(60, 7);' > "$1/programs/tiny.cyr"; echo 'fn x(): i64 { return 0; }' > "$1/lib/x.cyr"
    printf '[release]\nbins = ["cycc", "tiny"]\ncross_bins = []\nscripts = []\n' > "$1/cyrius.cyml"
}
# reason <log>: the one line there is, with what the shell said of the seed
reason() { [ "$(wc -l < "$1" | tr -d ' ')" = 1 ] && grep -qiE "^error: bootstrap/asm, the seed, does not start here: .*bootstrap/asm: .*(format|exec|permission).*; is this directory on a file system mounted noexec\\?\$" "$1" && echo said || head -1 "$1"; }
WHY="cyriusly setup builds this checkout with bootstrap/asm and build/cycc, which are x86_64 Linux programs, and this machine cannot start them"
for t in compiled twin; do
    if [ $t = compiled ]; then set -- "$T/cyriusly"; else set -- sh "$ROOT/scripts/cyriusly"; fi
    for seed in foreign runs; do
        W="$T/$t.$seed"; mini "$W/co" "$T/seed.$seed"; RC=0
        (cd "$W/co" && env -i FAKE_M=aarch64 PATH="$T/stub:/usr/bin:/bin" HOME="$W/h" CYRIUS_HOME="$W/ch" TMPDIR="$T/tmp" "$@" setup < /dev/null) > "$W/log" 2>&1 || RC=$?
        if [ $seed = foreign ]; then
            check "D1 $t setup: rc 1, one error line, the install named, nothing else said" "1 1 1 2" \
                "$RC $(grep -cxF "error: $WHY" "$W/log") $(grep -cxF '  install a release instead: cyriusly install <version>' "$W/log") $(wc -l < "$W/log" | tr -d ' ')"
            check "D1 $t setup: build/ holds what it held, no slot" "cycc no-home" "$(ls -A "$W/co/build" | tr '\n' ' ')$([ -e "$W/ch" ] && echo home || echo no-home)"
            RC=0
            (cd "$W/co" && env -i FAKE_M=x86_64 PATH="$T/stub:/usr/bin:/bin" HOME="$W/h" CYRIUS_HOME="$W/ch" TMPDIR="$T/tmp" "$@" setup < /dev/null) > "$W/log" 2>&1 || RC=$?
            check "D1n $t setup, on x86_64 Linux: rc 1, one line with the reason, nothing built, no slot" "1 said cycc no-home" \
                "$RC $(reason "$W/log") $(ls -A "$W/co/build" | tr '\n' ' ')$([ -e "$W/ch" ] && echo home || echo no-home)"
        else
            check "D2 $t setup: the seed starts, uname says aarch64: the slot is filled" "0 yes yes" \
                "$RC $([ -x "$W/ch/versions/9.9.9/bin/tiny" ] && echo yes || echo no) $([ -s "$W/ch/versions/9.9.9/lib/x.cyr" ] && echo yes || echo no)"
        fi
    done
done
W="$T/boot"; mini "$W/co" "$T/seed.foreign"; mv "$W/co/build" "$W/nobuild"; RC=0
(cd "$W/co" && env -i FAKE_M=x86_64 PATH="$T/stub:/usr/bin:/bin" HOME="$W/h" sh bootstrap/bootstrap.sh < /dev/null) > "$W/log" 2>&1 || RC=$?
check "D3n bootstrap.sh, on x86_64 Linux: rc 1, one line with the reason, no build/" "1 said none" "$RC $(reason "$W/log") $([ -e "$W/co/build" ] && echo build/ || echo none)"
RC=0
(cd "$W/co" && env -i FAKE_M=aarch64 PATH="$T/stub:/usr/bin:/bin" HOME="$W/h" sh bootstrap/bootstrap.sh < /dev/null) > "$W/log" 2>&1 || RC=$?
check "D3 bootstrap.sh, elsewhere: rc 1, one error line that names the machine, the install and its compiler named, no build/" "1 1 1 3 none" \
    "$RC $(grep -cxF "ERROR: bootstrap/asm, the seed, is an x86_64 Linux program, and this machine ($(uname -s) aarch64) cannot start it. Nothing was built" "$W/log") $(grep -cxF '  Install a release instead: sh scripts/install.sh' "$W/log") $(wc -l < "$W/log" | tr -d ' ') $([ -e "$W/co/build" ] && echo build/ || echo none)"
# D4: every shell script that asks the question asks it in the same words (indentation aside)
ASK=$(grep -rlE '^ *_seed_starts\(\) \{' bootstrap scripts | LC_ALL=C sort | tr '\n' ' ')
for f in $ASK; do sed -n '/^ *_seed_starts() {/,/^ *}$/p' "$f" | sed 's/^ *//' | cksum; done | sort -u > "$T/asks"
check "D4 _seed_starts has one text in the scripts that ask" "bootstrap/bootstrap.sh scripts/cyriusly scripts/install.sh scripts/verify-store.sh : 1" "$ASK: $(wc -l < "$T/asks" | tr -d ' ')"

echo ""
if [ "$fails" -gt 0 ]; then
    for f in a.log c.log; do [ -s "$T/$f" ] && { echo "  ($f, last lines)"; tail -6 "$T/$f" | sed 's/^/    /'; }; done
    echo "FAIL: $G — $fails of $checks checks failed"
    exit 1
fi
echo "PASS: $G — $checks checks"
exit 0
