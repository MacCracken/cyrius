#!/bin/sh
# dead_code_floor.sh — 6.6.20. The compiler's own dead code is a RATCHET, not a note: it fails
# when a src/ fn newly goes dead AND when a floor entry stops being dead.
#
# ⛔ WHY. cycc prints `note: N unreachable fns` on every build, and the closeout's dead-code pass
# "records the floor" — in prose, which nothing reads back. Measured at the 6.6.20 open: x86 cycc
# carried 73 unreachable fns / 36,937 B, 24 of them defined in src/ and dead in EVERY fork that
# compiles their file — the arm64 Mach-O writer (15.8 KB, 43 % of the dead bytes) compiled into
# every x86-family compiler, a TS JSX walker superseded at v5.7.6, x86-named stubs in the aarch64
# and cx backends whose comments claimed parse.cyr needed them (no shared file had referenced them
# for releases), and a helper only the cx fork calls living in shared parse/fn/. None of it was
# a bug a test could see; all of it was something a reader had to wade through and trust.
#
#   axis 1  every unreachable fn DEFINED UNDER src/, in each of the 7 forks, is on that fork's
#           row of tests/fixtures/dead_code_floor.txt (stdlib fns pulled in from lib/ are
#           external API surface and are not counted). A fn that newly goes dead is NAMED: delete
#           it, move it to the backend/fork that calls it (the 6.6.20 `_gvar_bytes_named` /
#           emit_arm64.cyr fix), or — only if it is genuinely external surface, or dead here and
#           live in another fork that compiles the same file — add it to the floor. A floor
#           entry that is no longer dead (the fn went live, or was deleted) FAILS too: drop it,
#           or rerun --write. Only noting it would leave the allowance in place, so the same fn
#           could later go dead in that fork again and never be named.
#           ⚠ A list, not a per-fork count: a count lets one fn going live hide another going
#           dead, and when it trips it can only print the whole floor.
#           ⚠ The parse is cross-checked against the compiler's own `note: N unreachable fns`,
#           so a change to the `dead:` line format cannot turn this gate into a silent pass.
#   axis 2  no top-level `var` in src/ is never read (comment-stripped occurrences that are
#           neither its declaration nor an assignment to it). The 6.6.20 pass found
#           `_LOOPVAR_OK` declared four times (twice in cx/emit.cyr), `_cx_spill_idx` named by
#           cx's header as managing spill registers the backend keeps on the VM stack,
#           `_stmt_topcall_fi` described as #must_use's tracker while _must_use_warn works
#           without it, and `_pe_rdata_gvar_off` "always 0". ALLOW holds the named constants
#           that document an enum / offset band and are intentionally unread.
#
# `--write` regenerates the floor from the tree (review the diff — it is the whole point).
# The fork commands mirror scripts/version-bump.sh; the two aarch64-hosted forks are built by
# the cross compiler this gate builds first (cycc_aarch64 is an x86 binary).
#
# MUTATION PROOF (6.7.22, re-run by programs/dev/mutate.cyr): a fn nothing calls added to src/ and a floor entry for a
# fn that is live (axis 1, both directions), and a global nothing reads added to src/ (axis 2).
# mutant: new_dead_fn src/backend/common/runtime.cyr - "fn _dce_target_word(S, a64): i64 {" => "fn _dce_mut_dead(): i64 { return 0; }\nfn _dce_target_word(S, a64): i64 {" -> "src/ fn(s) newly unreachable"
# mutant: live_on_the_floor tests/fixtures/dead_code_floor.txt - "EADD_RSP_IMM8 x86m\n" => "EADD_RSP_IMM8 x86m\n_dce_target_word x86\n" -> "no longer dead"
# mutant: unread_global src/backend/common/runtime.cyr - "fn _dce_target_word(S, a64): i64 {" => "var _dce_mut_unread = 1;\nfn _dce_target_word(S, a64): i64 {" -> "axis2: top-level globals in src/ that nothing reads"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL dead_code_floor: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL dead_code_floor: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
FLOOR="$R/tests/fixtures/dead_code_floor.txt"
[ -x "$CC" ] || { echo "FAIL dead_code_floor: no compiler at $CC"; exit 1; }
fails=0

# ── axis 1 — per-fork floor of src/-defined unreachable fns ───────────────────────────────────
grep -rhoE '^[[:space:]]*\}?fn [A-Za-z_][A-Za-z0-9_]*\(' src --include='*.cyr' \
    | sed -E 's/^[[:space:]]*\}?fn //; s/\($//' | sort -u > "$T/srcfns"
[ -s "$T/srcfns" ] || { echo "FAIL dead_code_floor: found no fn definitions under src/"; exit 1; }
: > "$T/actual"

# _fork NAME ENV COMPILER SOURCE  — appends "FN FORK" for each src/-defined dead fn
_fork() {
    _n=$1; _e=$2; _c=$3; _s=$4
    if ! env $_e CYRIUS_DCE_VERBOSE=1 "$_c" < "$_s" > "$T/$_n.bin" 2> "$T/$_n.err"; then
        echo "FAIL dead_code_floor axis1: $_n ($_s) did not build"; sed -n 1,5p "$T/$_n.err"
        fails=$((fails + 1)); return 0
    fi
    # `|| true`: a fork with no dead fns prints neither line, and under `bash -eo pipefail` a
    # no-match grep would end the gate silently.
    { grep '^  dead: ' "$T/$_n.err" || true; } | awk '{print $2}' | sort -u > "$T/$_n.dead"
    _note=$({ grep -o 'note: [0-9]* unreachable fns' "$T/$_n.err" || true; } | awk '{print $2; exit}')
    _nd=$(wc -l < "$T/$_n.dead" | tr -d ' ')
    if [ "${_note:-0}" != "$_nd" ]; then
        echo "FAIL dead_code_floor axis1: $_n — the compiler reports ${_note:-no} unreachable fns but $_nd \`  dead: NAME\` lines parsed (CYRIUS_DCE_VERBOSE output changed?)"
        fails=$((fails + 1)); return 0
    fi
    comm -12 "$T/srcfns" "$T/$_n.dead" | sed "s/\$/ $_n/" >> "$T/actual"
}
_fork x86  ""                    "$CC" src/main.cyr
_fork a64  ""                    "$CC" src/main_aarch64.cyr
_fork cx   ""                    "$CC" src/main_cx.cyr
_fork win  "CYRIUS_TARGET_WIN=1" "$CC" src/main_win.cyr
_fork x86m "CYRIUS_MACHO=1"      "$CC" src/main_x86_macho.cyr
if [ -s "$T/a64.bin" ]; then
    chmod +x "$T/a64.bin"
    _fork a64n ""                   "$T/a64.bin" src/main_aarch64_native.cyr
    _fork a64m "CYRIUS_MACHO_ARM=1" "$T/a64.bin" src/main_aarch64_macho.cyr
else
    # A cross build that exits 0 with no output would otherwise skip both aarch64-hosted forks
    # and let the PASS line claim 7 forks after checking 5.
    echo "FAIL dead_code_floor axis1: the aarch64 cross compiler (a64) produced no binary, so a64n (main_aarch64_native.cyr) and a64m (main_aarch64_macho.cyr) were NOT checked"
    fails=$((fails + 1))
fi
sort -u "$T/actual" -o "$T/actual"

if [ "${1:-}" = "--write" ]; then
    [ "$fails" -eq 0 ] || { echo "FAIL dead_code_floor --write: a fork did not build; floor NOT written"; exit 1; }
    {
        echo "# dead_code_floor.txt — the unreachable fns DEFINED UNDER src/ that each compiler fork carries."
        echo "# Read by tests/gates/codegen/dead_code_floor.sh; regenerate with its --write and REVIEW the diff."
        echo "# One line per fn: NAME FORK... — x86 = cycc (main.cyr), a64 = cycc_aarch64 cross"
        echo "# (main_aarch64.cyr), cx = cyrius-x (main_cx.cyr), win = PE32+ (main_win.cyr), x86m = x86-macOS"
        echo "# (main_x86_macho.cyr), a64n = aarch64-native (main_aarch64_native.cyr), a64m = arm64-macOS"
        echo "# (main_aarch64_macho.cyr). Each is live in another fork that compiles the same file (IR"
        echo "# passes only the x86 backend drives, PE- or Mach-O-only emitters, ...) — except TS_PEEKLINE,"
        echo "# which tests/tcyr/frontend/ts_lex_combined.tcyr calls."
        awk '{ if ($1 != prev) { if (prev != "") print line; line = $1; prev = $1 } line = line " " $2 }
             END { if (prev != "") print line }' "$T/actual"
    } > "$FLOOR"
    echo "dead_code_floor: wrote $(grep -vc '^#' "$FLOOR") fns ($(wc -l < "$T/actual" | tr -d ' ') fork entries) to tests/fixtures/dead_code_floor.txt"
    exit 0
fi

[ -s "$FLOOR" ] || { echo "FAIL dead_code_floor: missing $FLOOR (generate it with --write)"; exit 1; }
grep -v '^#' "$FLOOR" | awk 'NF { for (i = 2; i <= NF; i++) print $1, $i }' | sort -u > "$T/allowed"
comm -23 "$T/actual" "$T/allowed" > "$T/new"
comm -13 "$T/actual" "$T/allowed" > "$T/gone"
if [ -s "$T/new" ]; then
    echo "FAIL dead_code_floor axis1: $(wc -l < "$T/new" | tr -d ' ') src/ fn(s) newly unreachable (FN FORK) — delete, move to the fork that calls it, or add to tests/fixtures/dead_code_floor.txt and say why in the commit:"
    sed 's/^/    /' "$T/new"
    fails=$((fails + 1))
fi
if [ -s "$T/gone" ]; then
    echo "FAIL dead_code_floor axis1: $(wc -l < "$T/gone" | tr -d ' ') floor entr(y/ies) no longer dead (FN FORK) — the fn went live or was deleted; drop it from tests/fixtures/dead_code_floor.txt (or rerun with --write and review the diff):"
    sed 's/^/    /' "$T/gone"
    fails=$((fails + 1))
fi

# ── axis 2 — no never-read top-level globals in src/ ──────────────────────────────────────────
# Named constants that document a band (TS lexer/AST enum members and offsets, the future type
# id) — read nowhere by design. `_strict_mode` is removed by DEAD-07 in the same release.
ALLOW="FUTURE_TYID TS_AST_DECL_TYPE_PARAM TS_AST_DECORATOR TS_AST_ERROR TS_AST_EXPORT_NAMED
TS_AST_JSX_CLOSING TS_AST_JSX_NAME TS_AST_JSX_OPENING TS_AST_PATTERN_DEFAULT TS_AST_STMT_LABELED
TS_LS_NAME_BUF_USED TS_LS_STR_POOL_USED TS_NAMES_OFF TS_NAME_IDX_OFF TS_STR_POOL_OFF
TS_TOK_BACKTICK TS_TOK_NEWLINE _strict_mode"
find src -name '*.cyr' | sort > "$T/files"
grep -hoE '^var [A-Za-z_][A-Za-z0-9_]*' $(cat "$T/files") | awk '{print $2}' | sort -u > "$T/gnames"
[ -s "$T/gnames" ] || { echo "FAIL dead_code_floor axis2: found no top-level var under src/"; exit 1; }
awk -v allow="$ALLOW" '
BEGIN { n = split(allow, a, /[ \t\n]+/); for (i = 1; i <= n; i++) if (a[i] != "") ok[a[i]] = 1 }
FNR == NR { G[$1] = 1; next }
{
    s = $0
    if (index(s, "#") > 0) {                 # drop a # comment that is not inside a string
        o = ""; q = 0
        for (i = 1; i <= length(s); i++) {
            c = substr(s, i, 1)
            if (c == "\"" && (i == 1 || substr(s, i - 1, 1) != "\\")) q = !q
            if (c == "#" && !q) break
            o = o c
        }
        s = o
    }
    d = ""
    if (match(s, /^[ \t]*var[ \t]+[A-Za-z_][A-Za-z0-9_]*/)) {
        d = substr(s, RSTART, RLENGTH); sub(/^[ \t]*var[ \t]+/, "", d)
    }
    prev = ""
    while (match(s, /[A-Za-z_][A-Za-z0-9_]*/)) {
        t = substr(s, RSTART, RLENGTH)
        b = (RSTART > 1) ? substr(s, RSTART - 1, 1) : prev
        rest = substr(s, RSTART + RLENGTH)
        if ((t in G) && b !~ /[0-9]/) {
            if (t == d) { if (!(t in where)) where[t] = FILENAME ":" FNR }
            else if (b != "&" && b != "." && rest ~ /^[ \t]*(\[[^]]*\])?[ \t]*=([^=]|$)/) wr[t]++
            else rd[t]++
        }
        prev = substr(t, length(t), 1)
        s = rest
    }
}
END {
    for (t in G) if (!(t in rd) && !(t in ok))
        printf "%s %s writes=%d\n", t, (t in where) ? where[t] : "?", wr[t] + 0
}' "$T/gnames" $(cat "$T/files") | sort > "$T/noread"
if [ -s "$T/noread" ]; then
    echo "FAIL dead_code_floor axis2: top-level globals in src/ that nothing reads (delete them, or add a band constant to ALLOW with a reason):"
    sed 's/^/    /' "$T/noread"
    fails=$((fails + 1))
fi

if [ "$fails" -ne 0 ]; then exit 1; fi
echo "PASS dead_code_floor: $(wc -l < "$T/actual" | tr -d ' ') src/ dead-fn entries across 7 forks, all on the floor; no never-read src/ globals"
exit 0
