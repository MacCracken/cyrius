#!/bin/sh
# tracked_paths_portable.sh — v6.6.3. Every TRACKED path must be checkoutable on every OS
# this project claims to support.
#
# WHY THIS GATE EXISTS. A file named `c -l)|XX|` — the debris of a mis-quoted shell
# redirect — was committed. On Linux that is a legal filename and NOTHING noticed: the
# full release gate ran GREEN, all five steps, including the cross-OS self-host leg on
# real macOS / Windows / aarch64 hardware. It went green because that leg SCPs binaries
# to the hosts; it never checks the repository out on them. The Windows CI job did, and
# died before compiling a single byte:
#
#     error: invalid path 'c -l)|XX|'
#     The process 'git.exe' failed with exit code 128
#
# ⭐ The failure reported itself as "Windows PE32+ failing", which it was not — the
# toolchain was never reached. A whole platform's coverage was silently voided by a
# filename, and every compiler gate we own was structurally incapable of seeing it,
# because they all inspect FILE CONTENT and this defect lives in the FILE NAME.
#
# The rules below are git's own and Win32's, not a style preference: git refuses to
# check out a path containing <>:"|?* or a control byte, a component ending in a dot or
# space, or a reserved DOS device name. Case-insensitive collisions check out on
# Windows/macOS as ONE file, silently losing the other.
#
# The gate reads the INDEX, not the worktree, because the index is what CI checks out:
# deleting the offending file locally does not clear this until the deletion is staged.
#
# Re-run by programs/dev/mutate.cyr (6.7.22). The guarded thing is a file NAME in the index, which a text edit
# cannot plant, so the gate plants each in a scratch index itself and the mutants weaken one rule (or the reader)
# at a time; the DOS-name rule read the last component only until the directory row was written.
# mutant: no_char_rule tests/gates/toolchain/tracked_paths_portable.sh scan "[<>:\"|?*]|[" => "[" -> "'c -l)|XX|' was not refused as"
# mutant: space_only tests/gates/toolchain/tracked_paths_portable.sh scan "/[ .]$/" => "/[ ]$/" -> "'docs/old./a.md' was not refused as"
# mutant: last_component tests/gates/toolchain/tracked_paths_portable.sh scan "{for(i=1;i<=NF;i++) {n=$i; sub" => "{for(i=NF;i<=NF;i++) {n=$i; sub" -> "'src/aux/x.cyr' was not refused as"
# mutant: console_names tests/gates/toolchain/tracked_paths_portable.sh scan "CON|CONIN[$]|CONOUT[$]|PRN" => "CON|PRN" -> "'docs/CONOUT$.md' was not refused as"
# mutant: case_kept tests/gates/toolchain/tracked_paths_portable.sh scan "tr 'A-Z' 'a-z' < \"$1\"" => "cat \"$1\"" -> "'docs/README.md' was not refused as"
# mutant: long_ok tests/gates/toolchain/tracked_paths_portable.sh scan "length($0) > 240" => "length($0) > 2400" -> "was not refused as 'exceeds 240 characters'"
# mutant: quoted_names tests/gates/toolchain/tracked_paths_portable.sh listing "-c core.quotePath=false" => "-c core.quotePath=true" -> "a portable name was refused"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
command -v git >/dev/null 2>&1 || { echo "FAIL tracked_paths_portable: git not available"; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "FAIL tracked_paths_portable: not a git repo"; exit 1; }

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: tracked_paths_portable: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
# quotePath off: git prints `docs/café.md` as `"docs/caf\303\251.md"`, and the quote read as a forbidden
# character. A control byte, a `"` and a `\` are still quoted, so each is still caught. CHANGELOG [6.7.22]
listing() { git -c core.quotePath=false ls-files; }

bad=0
report() { echo "  $1"; sed 's/^/      /' "$2"; bad=1; }
# scan <listing>: print every rule's finding; `bad` is 1 when there is one
scan() {
    bad=0
    # grep's status is read, not left to `set -e`: 1 (no forbidden character) is the PASSING case and
    # ended the gate under `bash -eo pipefail`; 2 (no -P, a read error) is a scan that did not run, said
    # by name rather than read as clean. CHANGELOG [6.7.18]
    g1=0; grep -P '[<>:"|?*]|[\x01-\x1f]' "$1" > "$T/r1" 2>/dev/null || g1=$?
    [ "$g1" -le 1 ] || { echo "FAIL tracked_paths_portable: grep -P could not scan the paths (rc $g1) — the forbidden-character check did not run"; exit 1; }
    [ ! -s "$T/r1" ] || report 'path contains a character Windows forbids (< > : " | ? * or a control byte):' "$T/r1"

    awk -F/ '{for(i=1;i<=NF;i++) if ($i ~ /[ .]$/) {print; next}}' "$1" > "$T/r2"
    [ ! -s "$T/r2" ] || report 'path component ends in a dot or a space (Windows strips it, then the path collides):' "$T/r2"

    # EVERY component (6.7.22: the last one only): git on Windows refuses `src/aux/x.cyr` as it does `aux.cyr`
    # The names are the ones it refuses (git 2.54 on Windows 11, 6.7.22): CONIN$ and CONOUT$ too, not COM0.
    awk -F/ '{for(i=1;i<=NF;i++) {n=$i; sub(/ *\..*$/,"",n); if (toupper(n) ~ /^(CON|CONIN[$]|CONOUT[$]|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$/) {print; next}}}' "$1" > "$T/r3"
    [ ! -s "$T/r3" ] || report 'path uses a reserved DOS device name:' "$T/r3"

    tr 'A-Z' 'a-z' < "$1" | sort | uniq -d > "$T/r4"
    [ ! -s "$T/r4" ] || report 'paths differ only by case — Windows/macOS check these out as ONE file:' "$T/r4"

    awk 'length($0) > 240 {print length($0)": "$0}' "$1" > "$T/r5"
    [ ! -s "$T/r5" ] || report 'path exceeds 240 characters (MAX_PATH headroom on Windows):' "$T/r5"
}

# ── the rules, on an index of their own (6.7.22) ─────────────────────────────────────────
# One bad name at a time, put into a scratch index (GIT_INDEX_FILE) and read back with the real reader:
# each rule must name it, and the names that ARE portable must pass. The tree's index is not touched.
BLOB=$(git hash-object CLAUDE.md)
# fixture <finding, or "" for none> <path>...
fixture() {
    _w=$1; shift; rm -f "$T/idx"
    for _p in "$@"; do
        GIT_INDEX_FILE="$T/idx" git update-index --add --cacheinfo "100644,$BLOB,$_p" 2> /dev/null \
          || { echo "FAIL tracked_paths_portable: self-test: git would not index '$_p'"; exit 1; }
    done
    GIT_INDEX_FILE="$T/idx" listing > "$T/fx"
    scan "$T/fx" > "$T/fx.out"
    if [ -z "$_w" ]; then
        [ "$bad" = 0 ] || { echo "FAIL tracked_paths_portable: self-test: a portable name was refused: $(tr '\n' ' ' < "$T/fx.out")"; exit 1; }
    elif [ "$(grep -c '^  path' "$T/fx.out" || true)" != 1 ] || ! grep -qF "$_w" "$T/fx.out"; then
        echo "FAIL tracked_paths_portable: self-test: '$1' was not refused as '$_w'"; exit 1
    fi
}
fixture '' 'src/main.cyr' 'docs/café.md' 'lib/com0.cyr' 'docs/a.b.c/nul_.md' 'docs/conin.md' 'docs/CONIN$x' '.github/x'
fixture 'a character Windows forbids' 'c -l)|XX|'
fixture 'a character Windows forbids' "$(printf 'docs/a\tb.md')"
fixture 'ends in a dot or a space' 'docs/trail '
fixture 'ends in a dot or a space' 'docs/old./a.md'
fixture 'a reserved DOS device name' 'lib/nul.cyr'
fixture 'a reserved DOS device name' 'src/aux/x.cyr'
fixture 'a reserved DOS device name' 'docs/CONOUT$.md'
fixture 'a reserved DOS device name' 'conin$ .txt'
fixture 'differ only by case' 'docs/README.md' 'docs/readme.md'
fixture 'exceeds 240 characters' "docs/$(printf '%0240d' 0)"

# ── the tree ─────────────────────────────────────────────────────────────────────────────
listing > "$T/paths" 2>/dev/null
N=$(wc -l < "$T/paths")
# Anti-vacuous floor. An empty or truncated listing must not read as "all paths portable"
# — that is the unmatched-glob fake-PASS this project has been bitten by before.
[ "$N" -ge 500 ] || { echo "FAIL tracked_paths_portable: only $N tracked paths listed, expected >= 500 — the reader went blind"; exit 1; }
scan "$T/paths"

if [ "$bad" -ne 0 ]; then
  echo "FAIL tracked_paths_portable: the repository cannot be checked out on Windows."
  echo "  git aborts the checkout, so EVERY Windows job dies before it compiles anything —"
  echo "  and reports as whatever job name it was wearing, not as a path problem."
  exit 1
fi

echo "PASS tracked_paths_portable: $N tracked paths, all checkoutable on Windows/macOS/Linux"
exit 0
