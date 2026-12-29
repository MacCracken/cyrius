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
#   axis 1  every unreachable fn DEFINED UNDER src/, in each of the forks (tests/gates/drivers.inc),
#           is on that fork's row of tests/fixtures/dead_code_floor.txt (stdlib fns pulled in from
#           lib/ are external API surface and are not counted). A fn that newly goes dead is NAMED: delete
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
#           6.8.2: a fn with `#inline` on the line above it is left out. Its body is replayed at each call, so the
#           fn itself is dead as soon as every call of it is replayed: 47 marked fns are 273 (fn, fork) pairs, and
#           a floor that lists them would hide a marked fn that nobody calls any more. So
#   axis 1b no marked fn is without a use: src/ names each one (comments and string literals taken out) somewhere
#           besides its own definition. A name in the fn's own body is no use, and neither is one in a marked fn that
#           is itself without a use: a marked fn that calls itself, or two that call each other, are dead and axis 1
#           does not list them. And no fork's build says that it ignored a mark (`#inline ignored`): such a fn is
#           called as before, and its mark only takes it off axis 1's list. CHANGELOG [6.8.2]
#   axis 2  no top-level `var` in src/ is never read (comment-stripped occurrences that are
#           neither its declaration nor an assignment to it). The 6.6.20 pass found
#           `_LOOPVAR_OK` declared four times (twice in cx/emit.cyr), `_cx_spill_idx` named by
#           cx's header as managing spill registers the backend keeps on the VM stack,
#           `_stmt_topcall_fi` described as #must_use's tracker while _must_use_warn works
#           without it, and `_pe_rdata_gvar_off` "always 0". ALLOW holds the named constants
#           that document an enum / offset band and are intentionally unread; a name in it that is read, or gone,
#           is red too (6.8.7: two were read, so an unread global of their name would have passed).
#
# `--write` regenerates the floor from the tree (review the diff — it is the whole point).
# Each fork is compiled for its own host (drv_image): the two aarch64-hosted ones by the cross
# compiler this gate builds first (cycc_aarch64 is an x86 binary).
#
# MUTATION PROOF (6.7.22, re-run by programs/dev/mutate.cyr): a fn nothing calls added to src/ and a floor entry for a
# fn that is live (axis 1, both directions), and a global nothing reads added to src/ (axis 2). 6.8.2: the marks not
# read (axis 1); a marked fn that only a comment and a string name, one that only it calls, two that only call each
# other, and a mark the compiler ignores (axis 1b).
# mutant: new_dead_fn src/backend/common/runtime.cyr - "fn _dce_target_word(S): i64 {" => "fn _dce_mut_dead(): i64 { return 0; }\nfn _dce_target_word(S): i64 {" -> "src/ fn(s) newly unreachable"
# mutant: live_on_the_floor tests/fixtures/dead_code_floor.txt - "EADD_RSP_IMM8 x86m\n" => "EADD_RSP_IMM8 x86m\n_dce_target_word x86\n" -> "no longer dead"
# mutant: unread_global src/backend/common/runtime.cyr - "fn _dce_target_word(S): i64 {" => "var _dce_mut_unread = 1;\nfn _dce_target_word(S): i64 {" -> "axis2: top-level globals in src/ that nothing reads"
# mutant: allowed_and_read src/common/util.cyr _kfold_reset "    return 0;\n" => "    return _dm_k;\n" -> "a name in ALLOW needs it no longer"
# mutant: marks_unread tests/gates/codegen/dead_code_floor.sh _marked "{ p = $0 }" => "{ p = 0 }" -> "src/ fn(s) newly unreachable"
# mutant: marked_and_unused src/backend/common/runtime.cyr - "fn _dce_target_word(S): i64 {" => "var _dce_mut_s = \"_dce_mut_mk\";   # _dce_mut_mk(S)\n#inline\nfn _dce_mut_mk(S): i64 { return S; }\nfn _dce_target_word(S): i64 {" -> "axis1b: `#inline` fn(s) that nothing under src/ names"
# mutant: marked_calls_itself src/backend/common/runtime.cyr - "fn _dce_target_word(S): i64 {" => "#inline\nfn _dce_mut_rec(S): i64 { if (S == 0) { return 0; } return _dce_mut_rec(S - 1); }\nfn _dce_target_word(S): i64 {" -> "axis1b: `#inline` fn(s) that nothing under src/ names"
# mutant: marked_call_each_other src/backend/common/runtime.cyr - "fn _dce_target_word(S): i64 {" => "#inline\nfn _dce_mut_a(S): i64 {\n    if (S == 0) { return 0; }\n    return _dce_mut_b(S - 1);\n}\n#inline\nfn _dce_mut_b(S): i64 {\n    if (S == 0) { return 1; }\n    return _dce_mut_a(S - 1);\n}\nfn _dce_target_word(S): i64 {" -> "axis1b: `#inline` fn(s) that nothing under src/ names"
# mutant: mark_ignored src/frontend/lex/pp/directive.cyr - "fn PP_LEXST_AT(base" => "#inline\nfn PP_LEXST_AT(base" -> "the compiler ignored `#inline`"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL dead_code_floor: cannot cd to $R"; exit 1; }
ROOT=$R
. "$ROOT/tests/gates/drivers.inc"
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
find src -name '*.cyr' | sort > "$T/files"

# _marked — the src/ fns with `#inline` on the line above, one per line. The mark has a line of its own: beside the
# fn, cybs reads the whole line as a comment.
_marked() {
    awk 'p ~ /^[ \t]*#inline[ \t]*$/ && /^[ \t]*fn / { s = $0; sub(/^[ \t]*fn /, "", s); sub(/\(.*/, "", s); print s }
         { p = $0 }' $(cat "$T/files") | sort -u
}
_marked > "$T/marked"

# _fork DRIVER — compiled for its own host, appends "FN FORK" for each src/-defined dead fn
_fork() {
    _n=$(drv "$1" label)
    if ! drv_image "$1" "$T/cc" "$T/$_n"; then
        echo "FAIL dead_code_floor axis1: $_n: $DRV_WHY"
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
    if grep '#inline ignored' "$T/$_n.err" > "$T/ignored"; then
        echo "FAIL dead_code_floor axis1b: $_n — the compiler ignored \`#inline\` (shorten the body or take the mark off):"
        sed 's/^/    /' "$T/ignored"
        fails=$((fails + 1))
    fi
    comm -12 "$T/srcfns" "$T/$_n.dead" | comm -23 - "$T/marked" | sed "s/\$/ $_n/" >> "$T/actual"
}
mkdir "$T/cc"
export CYRIUS_DCE_VERBOSE=1
nfork=0
for d in $(drivers); do _fork "$d"; nfork=$((nfork + 1)); done
unset CYRIUS_DCE_VERBOSE
sort -u "$T/actual" -o "$T/actual"

if [ "${1:-}" = "--write" ]; then
    [ "$fails" -eq 0 ] || { echo "FAIL dead_code_floor --write: a fork did not build; floor NOT written"; exit 1; }
    {
        echo "# dead_code_floor.txt — the unreachable fns DEFINED UNDER src/ that each compiler fork carries."
        echo "# Read by tests/gates/codegen/dead_code_floor.sh; regenerate with its --write and REVIEW the diff."
        echo "# One line per fn: NAME FORK..., a fork by its label in tests/gates/drivers.inc:"
        for d in $(drivers); do echo "#   $(drv "$d" label) = src/$d.cyr"; done
        echo "# Each is live in another fork that compiles the same file (IR passes only the x86 backend drives, PE- or"
        echo "# Mach-O-only emitters, ...)."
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

# ── axis 1b — every `#inline` fn of src/ is used ──────────────────────────────────────────────
# `cur` is the fn a line is in. A name inside a marked fn waits in `by` until that fn is known to be used.
awk 'FILENAME == ARGV[1] { M[$1] = 1; next }
FNR == 1 { cur = "" }
{
    s = $0
    gsub(/\047\\?.\047/, " ", s)               # a char literal: it can hold a quote or a #
    gsub(/"([^"\\]|\\.)*"/, " ", s)
    sub(/#.*/, "", s)
    opens = match(s, /^[ \t]*\}?fn[ \t]+[A-Za-z_][A-Za-z0-9_]*/)
    if (opens) { cur = substr(s, RSTART, RLENGTH); sub(/.*[ \t]/, "", cur) }
    ends = opens ? (s ~ /\}[ \t]*$/) : (s ~ /^\}/)     # a fn on one line, or the brace at column 0
    gsub(/(^|[^A-Za-z0-9_])fn[ \t]+[A-Za-z_][A-Za-z0-9_]*/, " ", s)
    while (match(s, /[A-Za-z_][A-Za-z0-9_]*/)) {
        w = substr(s, RSTART, RLENGTH)
        if (w in M) { if (cur in M) by[cur, w] = 1; else used[w] = 1 }
        s = substr(s, RSTART + RLENGTH)
    }
    if (ends) cur = ""
}
END {
    do {
        more = 0
        for (e in by) { split(e, p, SUBSEP); if ((p[1] in used) && !(p[2] in used)) { used[p[2]] = 1; more = 1 } }
    } while (more)
    for (f in M) if (!(f in used)) print f
}' "$T/marked" $(cat "$T/files") | sort > "$T/unused"
if [ -s "$T/unused" ]; then
    echo "FAIL dead_code_floor axis1b: \`#inline\` fn(s) that nothing under src/ names, but for its own body or another such fn (delete them; the mark keeps them off axis 1's list):"
    sed 's/^/    /' "$T/unused"
    fails=$((fails + 1))
fi

# ── axis 2 — no never-read top-level globals in src/ ──────────────────────────────────────────
# Named constants that document a band (TS lexer/AST enum members and offsets, the future type id) — read nowhere by
# design. And (6.8.7) the record of a remainder by a power of two, `_dm_*`, declared once in src/common/util.cyr for the
# backends that will set and read it: the first reader makes this gate name the entry to take out.
ALLOW="FUTURE_TYID TS_AST_DECL_TYPE_PARAM TS_AST_DECORATOR TS_AST_ERROR TS_AST_EXPORT_NAMED
TS_AST_JSX_CLOSING TS_AST_JSX_NAME TS_AST_JSX_OPENING TS_AST_PATTERN_DEFAULT
TS_LS_NAME_BUF_USED TS_LS_STR_POOL_USED TS_NAMES_OFF TS_NAME_IDX_OFF TS_STR_POOL_OFF
TS_TOK_BACKTICK TS_TOK_NEWLINE _dm_end _dm_at _dm_k"
grep -hoE '^var [A-Za-z_][A-Za-z0-9_]*' $(cat "$T/files") | awk '{print $2}' | sort -u > "$T/gnames"
[ -s "$T/gnames" ] || { echo "FAIL dead_code_floor axis2: found no top-level var under src/"; exit 1; }
: > "$T/stale"
awk -v allow="$ALLOW" -v stale="$T/stale" '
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
    for (t in ok) if (!(t in G) || (t in rd)) printf "%s %s\n", t, (t in G) ? "is read" : "is not declared" > stale
}' "$T/gnames" $(cat "$T/files") | sort > "$T/noread"
if [ -s "$T/noread" ]; then
    echo "FAIL dead_code_floor axis2: top-level globals in src/ that nothing reads (delete them, or add a band constant to ALLOW with a reason):"
    sed 's/^/    /' "$T/noread"
    fails=$((fails + 1))
fi

if [ -s "$T/stale" ]; then
    echo "FAIL dead_code_floor axis2: a name in ALLOW needs it no longer (take it out, or the next unread global of that name passes):"
    LC_ALL=C sort "$T/stale" | sed 's/^/    /'
    fails=$((fails + 1))
fi

if [ "$fails" -ne 0 ]; then exit 1; fi
echo "PASS dead_code_floor: $(wc -l < "$T/actual" | tr -d ' ') src/ dead-fn entries across $nfork forks, all on the floor; $(wc -l < "$T/marked" | tr -d ' ') \`#inline\` fns, each used; no never-read src/ globals"
exit 0
