#!/bin/sh
# pp_else_after_else.sh — 6.7.20 (issues/archived/2026-12-09-a-second-else-or-an-elif-after-else-is-accepted-silently.md; the
# user's D10, 2026-12-12: an ERROR at the directive).
#
# A CONDITIONAL TAKES ONE `#else`, AND IT IS ITS LAST ARM. A second `#else`, or an `#elif` below the `#else`, is an
# error at that directive naming its file, line and column — "#else after #else" / "#elif after #else" — as a stray
# `#else` with no open block has been since 6.6.20. Through 6.7.19 both were accepted silently: the level's state byte
# records no "#else seen", so a second #else flipped the level again and an #elif after the #else was read as one of an
# emitting or done level. `#ifdef NOPE` / A / `#else` / B / `#else` / C / `#endif` compiled B (A under -D NOPE); C
# never compiled, rc 0, no diagnostic. The check is one bit per level (`_pp_else_seen`, cleared by PP_PUSH_LEVEL, set
# and tested by `_pp_else_after`) in the conditional handler both preprocessor passes share (`_pp_cond_line`, 6.7.20).
# After the error the arm below it is skipped (GCC's recovery), so ONE diagnostic is printed, not a cascade.
#
# ROWS
#   R  the issue's programs through `cyrius build` (the reporter's path: cbt built from this tree, a throwaway
#      CYRIUS_HOME): else2.cyr with and without -D NOPE, elif.cyr (LVL 3), inc.cyr (the second #else in an included
#      file) with and without -D NOPE — each refused at its directive's file:line:col with exactly one diagnostic and
#      no binary; the depth-0 stray #else control keeps its 6.6.20 message.
#   P  the shapes, raw cycc, in the main source (PP_PASS) and in an included file (PP_IFDEF_PASS): seven openers (an
#      arm taken or not: #ifdef both ways, #ifndef, #ifplat x86 / aarch64 closed by #endplat, #if both ways) x a second
#      #else / an #elif after the #else; an indented directive in a fn body (its column); a nested level's second
#      #else; the outer level's second #else after an inner block opened and closed below its #else; a second #else
#      inside a SKIPPED outer block (the block's shape is wrong whatever is emitted); #elif then #else after an #else
#      (two errors); the 64th level (bit 63), in both passes.
#   G  over-correction: valid #if / #elif / #elif / #else chains (each arm selected), sibling blocks at one depth each
#      with its own #else, #else at several depths, 64 nested levels each with one #else — in the main source and in
#      an included file whose entry closed an #else block first (a level's bit from PP_PASS must not reach
#      PP_IFDEF_PASS) — compile silently with the arm the directives select.
#   F  the forks share the preprocessor: the cross compilers built from this tree (aarch64, cx, PE) refuse the issue's
#      else2.cyr at 6:1 and compile a valid chain. What a fork writes is not run: where binfmt_misc hands a PE to
#      wine, `./a.bin` ran it in the user's ~/.wine. CHANGELOG [6.8.2]
#   S  the shared handler's level stack stays the preprocessor's: an included file that leaves a level unclosed (its
#      error does not stop the compile) must not move the parser's module scope — the entry's `struct` after a
#      statement is "must come before the first top-level statement (line 3)", not "not inside a block". The stack's
#      globals were first named `_pp_depth` / `_pp_skip`, and `_pp_depth` is also PARSE_PROG's nesting
#      (parse/decl/static_init.cyr): two top-level `var`s of one name and one initialiser merge without a warning, so
#      PARSE_PROG started at the preprocessor's final depth. S2 keeps the class shut: every top-level `var` of the
#      single-copy shared compiler (src/frontend, src/common, src/backend/common) is declared once.
#
# MUTATION LEDGER (6.7.20, each applied to a scratch copy of src/, a compiler built from it, the gate run with
# CYCC= that compiler):
#   M1 `_pp_else_after` reports nothing      -> 40 RED: R1-R5 and all 35 P rows (rc 0, an arm lost); G, F and R6 green
#   M2 PP_PUSH_LEVEL's bit clear removed     -> 26 RED, each a false "#else after #else" on a valid block: G main
#                                               siblings / nested and every G included row (the entry's own #else
#                                               block set level 0's bit in PP_PASS; the main chains and deep64 stay
#                                               green), the 14 P included rows (an extra error at the file's first
#                                               #else), and the three F forks (src/main_*.cyr no longer compile)
#   M3 `_pp_else_after` never sets the bit   -> the same 40 rows as M1
#   the parent (85138ea8e's cycc)            -> the same 40 rows (rc 0, no diagnostic)
#   M4 the level stack's globals named `_pp_depth` / `_pp_skip` again (d4307e981's src/ and cycc) -> S1, S2 RED
# mutant: fork_program_run tests/gates/frontend/pp_else_after_else.sh run_cc " && [ $# -lt 3 ]; then" => "; then" -> "fork: its program was run here"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: pp_else_after_else: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pp_else_after_else: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
unset CYRIUS_DEFINES CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON CYRIUS_DCE 2>/dev/null || true

pass=0; fail=0
ok()  { printf '  ok: %s\n' "$1"; pass=$((pass+1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail+1)); }

# Compile <dir>/<entry> with compiler $3 (default $CC) from <dir>; sets rc, got (the exit; `-` when there is no binary,
# or a compiler was named: a fork's program is another system's), and diag (the stderr lines that are diagnostics).
run_cc() {
    _cc=${3:-$CC}
    rm -f "$1/a.bin"
    rc=0; ( cd "$1" && "$_cc" < "$2" > a.bin 2> a.err ) || rc=$?
    got=-
    if [ "$rc" -eq 0 ] && [ -s "$1/a.bin" ] && [ $# -lt 3 ]; then
        chmod +x "$1/a.bin"; got=0; "$1/a.bin" > /dev/null 2>&1 || got=$?
    fi
    diag=$(grep -E '^(error|warning|note)' "$1/a.err" || true)
}

# refuse <row> <dir> <entry> <expected diagnostics, one per line>: rc != 0, no binary, and the diagnostics EXACTLY.
refuse() {
    run_cc "$2" "$3"
    if [ "$rc" -ne 0 ] && [ ! -s "$2/a.bin" ] && [ "$diag" = "$4" ]; then ok "$1 — refused: $(printf '%s' "$4" | tr '\n' '|')"
    else bad "$1 — rc $rc exit $got, want a refusal reading exactly [$(printf '%s' "$4" | tr '\n' '|')]; got [$(printf '%s' "$diag" | tr '\n' '|')]"; fi
}

# accept <row> <dir> <entry> <exit>: rc 0, an empty stderr, the exit the directives select.
accept() {
    run_cc "$2" "$3"
    if [ "$rc" -eq 0 ] && [ "$got" = "$4" ] && [ ! -s "$2/a.err" ]; then ok "$1 — compiles silently, exit $got"
    else bad "$1 — rc $rc exit $got (want 0 / $4, silent), stderr: $(head -1 "$2/a.err" | cut -c1-90)"; fi
}

# ── R: the issue's programs, through `cyrius build` ─────────────────────────────────────────────────────────────
R="$D/r"; mkdir -p "$R" "$D/home/bin"
printf 'var r = 0;\n#ifdef NOPE\nr = r + 1;\n#else\nr = r + 2;\n#else\nr = r + 4;\n#endif\nsyscall(60, r);\n' > "$R/else2.cyr"
printf '#define LVL 3\nvar r = 0;\n#if LVL == 1\nr = r + 1;\n#else\nr = r + 2;\n#elif LVL == 3\nr = r + 4;\n#endif\nsyscall(60, r);\n' > "$R/elif.cyr"
printf '#ifdef NOPE\nr = r + 1;\n#else\nr = r + 2;\n#else\nr = r + 4;\n#endif\n' > "$R/arms.cyr"
printf 'var r = 0;\ninclude "arms.cyr"\nsyscall(60, r);\n' > "$R/inc.cyr"
printf 'var r = 0;\n#else\nr = r + 1;\nsyscall(60, r);\n' > "$R/stray.cyr"
if "$CC" < cbt/cyrius.cyr > "$D/cyrius" 2> "$D/cbt.err" && [ -s "$D/cyrius" ]; then
    chmod +x "$D/cyrius"
    ln -s "$CC" "$D/home/bin/cycc"
    # cli <row> <expected diagnostic> <cyrius build args...>
    cli() {
        _row=$1; _want=$2; shift 2
        rm -f "$R/out"
        rc=0; ( cd "$R" && env CYRIUS_HOME="$D/home" CYRIUS_RESOLVED=1 "$D/cyrius" build "$@" out ) > "$R/cb.out" 2> "$R/cb.err" || rc=$?
        diag=$(grep -E '^(error|warning|note)' "$R/cb.err" || true)
        if [ "$rc" -ne 0 ] && [ ! -e "$R/out" ] && [ "$diag" = "$_want" ]; then ok "$_row — cyrius build $* refused: $_want"
        else bad "$_row — cyrius build $*: rc $rc, binary $([ -e "$R/out" ] && echo written || echo none), want exactly [$_want], got [$(printf '%s' "$diag" | tr '\n' '|')]"; fi
    }
    cli R1 'error:<source>:6:1: #else after #else' else2.cyr
    cli R2 'error:<source>:6:1: #else after #else' -D NOPE else2.cyr
    cli R3 'error:<source>:7:1: #elif after #else' elif.cyr
    cli R4 'error:arms.cyr:5:1: #else after #else' inc.cyr
    cli R5 'error:arms.cyr:5:1: #else after #else' -D NOPE inc.cyr
    cli R6 'error:<source>:2:1: #else without a matching #if / #ifdef / #ifndef / #ifplat' stray.cyr
else
    bad "R — cbt/cyrius.cyr does not build with $CC: $(grep -m1 error "$D/cbt.err" | cut -c1-90)"
fi

# ── P: every opener x {a second #else, an #elif after the #else}, main source and included file ────────────────────
# Opener, its closer, and its name in the row (x86_64 host, nothing defined but LVL 3).
P="$D/p"; mkdir -p "$P"
for spec in 'ifdef_skip|#ifdef NOPE|#endif' 'ifdef_take|#ifdef CYRIUS_ARCH_X86|#endif' 'ifndef_take|#ifndef NOPE|#endif' \
            'ifplat_take|#ifplat x86|#endplat' 'ifplat_skip|#ifplat aarch64|#endplat' 'if_take|#if LVL == 3|#endif' \
            'if_skip|#if LVL == 1|#endif'; do
    nm=${spec%%|*}; rest=${spec#*|}; op=${rest%%|*}; cl=${rest#*|}
    for sec in else elif; do
        if [ "$sec" = else ]; then line='#else'; msg='#else after #else'; else line='#elif LVL == 3'; msg='#elif after #else'; fi
        # main: the second directive on line 7
        mkdir -p "$P/m_${nm}_$sec"
        printf '#define LVL 3\nvar r = 0;\n%s\nr = r + 1;\n#else\nr = r + 2;\n%s\nr = r + 4;\n%s\nsyscall(60, r);\n' "$op" "$line" "$cl" \
            > "$P/m_${nm}_$sec/m.cyr"
        refuse "P main $nm + $sec" "$P/m_${nm}_$sec" m.cyr "error:<source>:7:1: $msg"
        # included: the entry closes an #else block of its own first; the second directive is the include's line 5
        mkdir -p "$P/i_${nm}_$sec"
        printf '%s\nr = r + 1;\n#else\nr = r + 2;\n%s\nr = r + 4;\n%s\n' "$op" "$line" "$cl" > "$P/i_${nm}_$sec/arms.cyr"
        printf '#define LVL 3\nvar r = 0;\n#ifdef NOPE\n#else\n#endif\ninclude "arms.cyr"\nsyscall(60, r);\n' > "$P/i_${nm}_$sec/m.cyr"
        refuse "P included $nm + $sec" "$P/i_${nm}_$sec" m.cyr "error:arms.cyr:5:1: $msg"
    done
done

mkdir -p "$P/indent"
printf 'fn f(): i64 {\n    var r = 0;\n    #ifdef NOPE\n    r = 1;\n    #else\n    r = 2;\n    #else\n    r = 4;\n    #endif\n    return r;\n}\nsyscall(60, f());\n' \
    > "$P/indent/m.cyr"
refuse "P indented, in a fn body" "$P/indent" m.cyr 'error:<source>:7:5: #else after #else'
mkdir -p "$P/nested"
printf 'var r = 0;\n#ifdef CYRIUS_ARCH_X86\n#ifdef NOPE\nr = 1;\n#else\nr = 2;\n#else\nr = 4;\n#endif\n#else\nr = 8;\n#endif\nsyscall(60, r);\n' \
    > "$P/nested/m.cyr"
refuse "P a nested level's second #else (the outer's own #else is fine)" "$P/nested" m.cyr 'error:<source>:7:1: #else after #else'
mkdir -p "$P/outer"
printf 'var r = 0;\n#ifdef NOPE\nr = 1;\n#else\n#ifdef CYRIUS_ARCH_X86\nr = 2;\n#else\nr = 3;\n#endif\n#else\nr = 4;\n#endif\nsyscall(60, r);\n' \
    > "$P/outer/m.cyr"
refuse "P the outer's second #else after an inner block opened and closed below its #else" "$P/outer" m.cyr \
    'error:<source>:10:1: #else after #else'
mkdir -p "$P/skipped"
printf 'var r = 0;\n#ifdef NOPE\n#ifdef CYRIUS_ARCH_X86\nr = 1;\n#else\nr = 2;\n#else\nr = 4;\n#endif\n#endif\nsyscall(60, r);\n' \
    > "$P/skipped/m.cyr"
refuse "P a second #else inside a skipped outer block" "$P/skipped" m.cyr 'error:<source>:7:1: #else after #else'
mkdir -p "$P/two"
printf '#define LVL 3\nvar r = 0;\n#if LVL == 1\nr = 1;\n#else\nr = 2;\n#elif LVL == 3\nr = 4;\n#else\nr = 8;\n#endif\nsyscall(60, r);\n' \
    > "$P/two/m.cyr"
refuse "P an #elif then an #else after the #else: two errors" "$P/two" m.cyr \
    "$(printf 'error:<source>:7:1: #elif after #else\nerror:<source>:9:1: #else after #else')"
# The 64th level (d 63, the mask's top bit): 64 openers on lines 2-65 (the included file's line 1 is a comment), the
# second #else on line 69 in both.
mkdir -p "$P/deep_m" "$P/deep_i"
awk 'BEGIN { print "var r = 0;"; for (i = 0; i < 64; i++) print "#ifdef CYRIUS_ARCH_X86";
             print "r = r + 1;"; print "#else"; print "r = r + 2;"; print "#else"; print "r = r + 4;";
             for (i = 0; i < 64; i++) print "#endif"; print "syscall(60, r);" }' > "$P/deep_m/m.cyr"
refuse "P the 64th level's second #else (bit 63), main source" "$P/deep_m" m.cyr 'error:<source>:69:1: #else after #else'
awk 'BEGIN { print "# deep"; for (i = 0; i < 64; i++) print "#ifdef CYRIUS_ARCH_X86";
             print "r = r + 1;"; print "#else"; print "r = r + 2;"; print "#else"; print "r = r + 4;";
             for (i = 0; i < 64; i++) print "#endif" }' > "$P/deep_i/arms.cyr"
printf 'var r = 0;\ninclude "arms.cyr"\nsyscall(60, r);\n' > "$P/deep_i/m.cyr"
refuse "P the 64th level's second #else (bit 63), included file" "$P/deep_i" m.cyr 'error:arms.cyr:69:1: #else after #else'

# ── G: valid shapes stay valid ──────────────────────────────────────────────────────────────────────────────────
G="$D/g"; mkdir -p "$G"
# g_both <row> <body: the text of the blocks, `r` accumulating> <exit>: the body in the entry, and the body in an
# included file whose entry closed an #else block first.
g_both() {
    mkdir -p "$G/$1_m" "$G/$1_i"
    { printf '%s\nvar r = 0;\n' "${4:-}"; printf "$2"; printf 'syscall(60, r);\n'; } > "$G/$1_m/m.cyr"
    accept "G main $1" "$G/$1_m" m.cyr "$3"
    printf "$2" > "$G/$1_i/arms.cyr"
    printf '%s\nvar r = 0;\n#ifdef NOPE\n#else\n#endif\ninclude "arms.cyr"\nsyscall(60, r);\n' "${4:-}" > "$G/$1_i/m.cyr"
    accept "G included $1" "$G/$1_i" m.cyr "$3"
}
CHAIN='#if LVL == 1\nr = 1;\n#elif LVL == 2\nr = 2;\n#elif LVL == 3\nr = 4;\n#else\nr = 8;\n#endif\n'
g_both chain_1 "$CHAIN" 1 '#define LVL 1'
g_both chain_2 "$CHAIN" 2 '#define LVL 2'
g_both chain_3 "$CHAIN" 4 '#define LVL 3'
g_both chain_4 "$CHAIN" 8 '#define LVL 4'
g_both siblings '#ifdef NOPE\nr = r + 1;\n#else\nr = r + 2;\n#endif\n#ifdef CYRIUS_ARCH_X86\nr = r + 4;\n#else\nr = r + 8;\n#endif\n#ifplat aarch64\nr = r + 16;\n#else\nr = r + 32;\n#endplat\n' 38
g_both nested '#ifdef NOPE\nr = r + 1;\n#else\n#ifdef CYRIUS_ARCH_X86\nr = r + 2;\n#else\nr = r + 4;\n#endif\n#ifndef NOPE\nr = r + 8;\n#else\nr = r + 16;\n#endif\n#endif\n#ifdef CYRIUS_ARCH_X86\n#ifdef NOPE\nr = r + 32;\n#else\nr = r + 64;\n#endif\n#else\nr = r + 128;\n#endif\n' 74
DEEP=$(awk 'BEGIN { for (i = 0; i < 64; i++) printf "#ifdef CYRIUS_ARCH_X86\\n"; printf "r = 5;\\n";
                    for (i = 0; i < 64; i++) printf "#else\\nr = 9;\\n#endif\\n" }')
g_both deep64 "$DEEP" 5

# ── S: the level stack does not reach the parser ────────────────────────────────────────────────────────────────
S="$D/s"; mkdir -p "$S"
printf '#ifndef NOPE\nvar b = 1;\n' > "$S/inc1.cyr"
printf 'include "inc1.cyr"\nvar a = 2;\nsyscall(39);\nstruct P { x; }\nsyscall(60, a);\n' > "$S/m.cyr"
refuse "S1 an included file's unclosed level leaves the entry at module scope" "$S" m.cyr \
    "$(printf 'error:inc1.cyr:1:1: this #if / #ifdef / #ifndef / #ifplat has no matching #endif\nerror:<source>:4:1: a `struct` declaration must come before the first top-level statement (line 3)')"
dups=$(find src/frontend src/common src/backend/common -name '*.cyr' -exec grep -hoE '^var [A-Za-z_][A-Za-z0-9_]*' {} + \
    | sort | uniq -d | sed 's/^var //' | tr '\n' ' ')
nvars=$(find src/frontend src/common src/backend/common -name '*.cyr' -exec grep -hoE '^var [A-Za-z_][A-Za-z0-9_]*' {} + | wc -l)
if [ "$nvars" -lt 500 ]; then bad "S2 — only $nvars top-level vars found in the shared compiler (floor 500): the scan is broken"
elif [ -z "$dups" ]; then ok "S2 the shared compiler's $nvars top-level vars are each declared once"
else bad "S2 — top-level vars declared twice in src/frontend + src/common + src/backend/common (a same-initialiser twin merges silently): $dups"; fi

# ── F: the forks share the preprocessor ─────────────────────────────────────────────────────────────────────────
F="$D/f"; mkdir -p "$F/bad" "$F/good"
cp "$R/else2.cyr" "$F/bad/m.cyr"
{ printf '#define LVL 3\nvar r = 0;\n'; printf "$CHAIN"; printf 'syscall(60, r);\n'; } > "$F/good/m.cyr"
for d in $(drivers here=direct driver!=main); do
    nm=$(drv "$d" label)
    if drv_cc "$d" "$F"; then
        run_cc "$F/bad" m.cyr "$F/$d"
        if [ "$rc" -ne 0 ] && [ ! -s "$F/bad/a.bin" ] && [ "$diag" = 'error:<source>:6:1: #else after #else' ]; then
            ok "F $nm fork refuses else2.cyr: $diag"
        else bad "F $nm fork, else2.cyr: rc $rc, diagnostics [$(printf '%s' "$diag" | tr '\n' '|')]"; fi
        run_cc "$F/good" m.cyr "$F/$d"
        if [ "$got" != - ]; then bad "F $nm fork: its program was run here (exit $got)"
        elif [ "$rc" -eq 0 ] && [ -s "$F/good/a.bin" ] && [ ! -s "$F/good/a.err" ]; then ok "F $nm fork compiles a valid #if / #elif / #else chain silently"
        else bad "F $nm fork, the valid chain: rc $rc, stderr: $(head -1 "$F/good/a.err" | cut -c1-90)"; fi
    else
        bad "F $nm: $DRV_WHY"
    fi
done

if [ "$fail" -gt 0 ]; then
    printf 'FAIL: pp_else_after_else — %s of %s rows failed\n' "$fail" "$((pass+fail))"
    exit 1
fi
printf 'PASS: pp_else_after_else — %s/%s rows green (a second #else / an #elif after #else refused at the directive: the issue'"'"'s programs through cyrius build, every opener in both passes, nesting, skipped blocks, the 64th level; valid chains, siblings and deep nesting compile; the forks agree; the level stack stays out of the parser)\n' "$pass" "$pass"
