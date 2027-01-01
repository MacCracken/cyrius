#!/bin/sh
# precommit_staged_artifact.sh — the pre-commit hook refuses a contaminated or cut-short compiler, and judges the STAGED
# blob, not the file in the working tree.
#
# WHY. build/cycc and build/cycc-native-aarch64 are tracked binaries, and a foreign or cut-short one was committed more than
# once. 6.6.20 (RS-05): the hook read "$bin" from the working tree, so a contaminated blob committed whenever the working
# copy was good. (Through 6.8.7 this gate, precommit_arm_size_band.sh, also held the ARM compiler's size against x86's,
# 1.25x at most, to refuse one that had lost its fold of system-call numbers. build/cycc is an optimized build since 6.8.8
# and the ARM one is not, so the two sizes say nothing of each other. The fold: platform/esysxlat_fold.sh; the bytes:
# step 1b of scripts/release-gate.sh.)
#
# Runs a COPY of scripts/hooks/pre-commit inside a throwaway `git init` under mktemp, against fabricated binaries (ELF
# magic + e_machine at offset 18, zero-padded to the size under test) staged in that repo. Nothing in the tree or its .git
# is touched — the installed .git/hooks/pre-commit is a shared copy that only install.sh / check.sh reinstall.
#   row 1   ARM 2,431,672 B beside an x86 build/cycc of 1,700,000 B (1.43x)  — accepted: no size is held against another
#   row 2   ARM 4,100,000 B                                                  — REFUSED (the 4M ceiling)
#   row 3   ARM   600,000 B                                                  — REFUSED (the 700K floor)
#   row 4   ARM 1,323,072 B with an x86_64 e_machine                         — REFUSED (the architecture check)
# Rows on build/cycc (a fabricated 1,300,000 B x86_64 ELF is "good", 24 bytes of `MZ…` "bad"):
#   row 5   staged bad,  working copy good    — REFUSED  (was accepted: the hook read the good file)
#   row 6   staged good, working copy bad     — accepted (anti-vacuous: the index is what is judged)
#   row 7   staged bad,  working copy deleted — REFUSED  (was skipped: `[ -e "$bin" ] || continue`)
#   row 8   x86 600,000 B and 4,100,000 B     — REFUSED, each
#
# mutant: ratio_is_back scripts/hooks/pre-commit - "        build/cycc-native-aarch64)\n            # ⚠" => "        build/cycc-native-aarch64)\n            [ \"$size\" -le 2125000 ] || { _fail \"over 1.25x\"; status=1; }\n            # ⚠" -> "row 1"
# mutant: arm_ceiling_gone scripts/hooks/pre-commit - "[ \"$size\" -gt 4000000 ]; then\n                _fail \"$bin size" => "[ \"$size\" -gt 9000000 ]; then\n                _fail \"$bin size" -> "row 2"
# mutant: machine_not_asked scripts/hooks/pre-commit - "if [ \"$emach\" != \"$want\" ]; then" => "if [ -z \"$emach\" ]; then" -> "row 4"
# mutant: the_file_is_judged scripts/hooks/pre-commit - "if ! git cat-file blob \":$bin\" > \"$blob\"; then" => "if ! cp \"$bin\" \"$blob\"; then" -> "row 5"
# mutant: a_deleted_file_is_skipped scripts/hooks/pre-commit - "    git cat-file -e \":$bin\" 2>/dev/null || continue\n" => "    git cat-file -e \":$bin\" 2>/dev/null || continue\n    [ -e \"$bin\" ] || continue\n" -> "row 7"
# mutant: cycc_floor_gone scripts/hooks/pre-commit - "            if [ \"$size\" -lt 700000 ] || [ \"$size\" -gt 4000000 ]; then\n                _fail \"build/cycc size" => "            if [ \"$size\" -gt 4000000 ]; then\n                _fail \"build/cycc size" -> "row 8"
# CHANGELOG [6.6.20] [6.8.8]
set -u
G=precommit_staged_artifact
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
HOOK="$ROOT/scripts/hooks/pre-commit"
[ -f "$HOOK" ] || { echo "FAIL: $G: $HOOK missing"; exit 1; }
command -v git > /dev/null 2>&1 || { echo "SKIP: $G: git absent"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$ROOT/tests/gates/gate.inc"

R="$T/repo"
mkdir -p "$R/build"
git -C "$R" init -q
cp "$HOOK" "$T/pre-commit"

elf() {      # elf <file in build/> <size> <e_machine byte 18, an octal escape>
    rm -f "$R/build/$1"; head -c "$2" /dev/zero > "$R/build/$1"
    printf '\177ELF' | dd of="$R/build/$1" conv=notrunc 2> /dev/null
    printf "$3" | dd of="$R/build/$1" bs=1 seek=18 conv=notrunc 2> /dev/null
}
# judged <row> <accepted | refused> <what> [<what the hook has to say>]: its verdict on what is staged; the index is emptied
judged() {
    rc=0; (cd "$R" && sh "$T/pre-commit" > "$T/out" 2>&1) || rc=$?
    git -C "$R" rm -q -r -f --cached build; rm -f "$R"/build/*
    case "$2:$rc" in accepted:0 | refused:1) v=right ;; *) v=wrong ;; esac
    [ -z "${4:-}" ] || grep -qF -- "$4" "$T/out" || v=wrong
    if [ "$v" = right ]; then ok "$1: $3: $2"
    else bad "$1: $3: not $2 (exit $rc): $(tail -2 "$T/out" | tr '\n' ' ')"; fi
}
arm() { elf cycc-native-aarch64 "$1" "$2"; git -C "$R" add build/cycc-native-aarch64; }

elf cycc 1700000 '\076'; git -C "$R" add build/cycc
arm 2431672 '\267'; judged "row 1" accepted "an ARM compiler of 2,431,672 B beside an x86 one of 1,700,000"
arm 4100000 '\267'; judged "row 2" refused "an ARM compiler of 4,100,000 B" "outside the expected 700K–4M range"
arm 600000 '\267'; judged "row 3" refused "an ARM compiler of 600,000 B" "outside the expected 700K–4M range"
arm 1323072 '\076'; judged "row 4" refused "an x86_64 file in the ARM compiler's place" "wrong architecture"

# ── rows 5-7: the staged blob, not the working-tree file ──────────────────────────────────
put() {      # put <good | bad | gone>: build/cycc in the working tree
    rm -f "$R/build/cycc"
    case "$1" in good) elf cycc 1300000 '\076' ;; bad) printf 'MZ not an elf, truncated' > "$R/build/cycc" ;; esac
}
staged() { put "$1"; git -C "$R" add build/cycc; put "$2"; }
staged bad good; judged "row 5" refused "24 bytes of MZ staged, a good file in the working tree" "build/cycc is not an ELF"
staged good bad; judged "row 6" accepted "a good compiler staged, a bad file in the working tree"
staged bad gone; judged "row 7" refused "24 bytes of MZ staged, no file in the working tree" "build/cycc is not an ELF"
elf cycc 600000 '\076'; git -C "$R" add build/cycc; judged "row 8" refused "a build/cycc of 600,000 B" "outside the expected 700K–4M range"
elf cycc 4100000 '\076'; git -C "$R" add build/cycc; judged "row 8" refused "a build/cycc of 4,100,000 B" "outside the expected 700K–4M range"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows, a foreign or cut-short compiler is refused, judged from the index"
