#!/bin/sh
# file_marker_forge_refused.sh — v6.6.6 bite 5b (the file-marker forge (private visibility) bug).
#
# `private` IS SUPPOSED TO BE A CHECKABLE GUARANTEE. It is enforced through the
# file map: the preprocessor mints `#@file "NAME" BASE` markers, FM_BUILD turns
# them into spans, and a reference to a private symbol from outside its span is
# refused. FM_BUILD scans the FINAL buffer for `#@file` at ANY offset — no byte-0
# rule and no beginning-of-line rule, unlike `#@incdir` — so any source bytes that
# reach the preprocessor's output can FORGE a span and claim to be another file.
#
# v6.5.21 closed that for the main source by neutralising inside PP_PASS's copy
# loop. A guard shaped like ONE loop is only as wide as that loop, and there are
# FOUR routes from source to `out`. Three were still open at 6.6.5, each measured
# here on 2420b1f8's compiler as a clean build and `exit 42` where the honest
# program is refused:
#
#   1. an INCLUDED file — READFILE writes it STRAIGHT into `out`, in both passes
#   2. a `#define` macro BODY — the directive line is consumed by the handler and
#      the stored body is written out later by PP_EXPAND, in a pass whose comment
#      claimed a neutralisation it never had
#   3. a `#derive` line's TAIL — PP_COPY_TAIL copies it verbatim into `out`
#
# Fixed by neutralising at the ENTRY POINTS instead: PP_NEUT_PASS rewrites the raw
# source once before any pass reads it, and each include's READFILE neutralises the
# bytes it just read. PP_NEUT_FMARK overwrites the `@` with a space (length
# preserved, nothing shifts) and skips string literals via PP_LEXST.
#
# ⭐ WHY THE ORACLE IS A PAIR, NOT A FAILURE. "The program does not compile" is
# worthless on its own — it is what a compiler that rejects everything does. Every
# forge axis is scored against a TWIN that must BUILD AND RUN: the same program
# with the private marker removed from the target file. So each axis asserts both
# "the forge is refused" and "nothing else about this program was broken".
#
# Axes:
#   1  an INCLUDED file forging `#@file` cannot reach a private fn (the reported
#      shape) — and its twin without `private` still exits 42
#   2  anti-vacuous: the honest program (no forged line) is refused the same way,
#      so axis 1 is measuring the visibility check and not a parse error
#   3  a `#define` macro BODY cannot forge the marker
#   4  a `#derive` line's TAIL cannot forge the marker
#   5  a mid-line trailing comment in the MAIN source cannot forge it (v6.5.21's
#      own shape, which must stay closed)
#   6  a string literal holding `#@file` keeps its bytes — the neutraliser must
#      not rewrite program DATA
#   7  REAL markers still work: a diagnostic inside an included file names that
#      file and its own line number (the fix must not be "stop emitting markers")
#   8  census: every READFILE-into-`out` include site is followed by a
#      PP_NEUT_FMARK call, derived from src/frontend/lex/pp/
#   9  THE CONSUMER HALF (bite 5g): a string literal cannot mint a span. The
#      neutraliser skips string literals on purpose, so `var q = "#@file ";`
#      used to mint one whose "filename" ran from the closing quote to the next
#      `"` — it appeared as the file name in a diagnostic. FM_BUILD now requires
#      the marker at a LINE START, the way `#@incdir` requires byte 0.
#   10 census: FM_BUILD's scan is gated on FM_ATBOL
#   11-21 (6.6.20, the attribute-line desync bug) an ATTRIBUTE line holding a multi-line string cannot
#      forge the marker. The lexer lexes an attribute's line (`#assert`, `#inline`,
#      ...) as CODE, strings included; PP_LEXST read every `#` in code as a comment,
#      so after `#assert 1 == 1, "x<LF>"` the PP took the literal's closing quote for an
#      opening one and the neutraliser skipped the next line as string data. 11 is the
#      reported shape (an INCLUDED file), 12-21 one per attribute in the main source;
#      every one measured LIVE on e696746d (clean build, exit 42)
#   22 the same desync skipped a REAL `#ifdef CYRIUS_TARGET_WIN` (the Windows arm was
#      compiled on Linux, exit 99) — scored against the twin without the attribute
#   23 and executed a `#define` line that was string DATA (strlen 4, not 15) — twin
#   24 THE BELT AND BRACES (PP_NEUT_BOLMARK): `#@file "` at a line start is neutralised
#      whatever the PP's string state. Exercised on the file-marker forge (private visibility) bug data-side residual —
#      `"a<LF>#@file "` minted a junk-named span, so the next diagnostic named a "file"
#      called `;` + LF + ...; it must name <source>
#   25 over-correction guard for 24: the key is FM_BUILD's 8-byte `#@file "`, so data
#      lines starting `#@filex` / `#@file x` keep their bytes
#   26 census: every PP walk is guarded — a `#` goes through PP_LEXST_AT, every other byte
#      through the bare PP_LEXST (6.7.11) — none outside a guard; PP_LEXST_AT and LEX share
#      ONE attribute list (LEXATTRWORD); self-checked on two one-site mutants
#   27-30 (6.7.19) `#@module "<path>" <lines>` — cbt's identity marker for a `[build]` / `[test]` module's text,
#      which names a file as `#@file` does — is honoured only in the cbt prelude (the main source above an
#      honoured `#@srcline`, which must exist), at column 0, never inside an earlier module's own lines. 27 a
#      module's own text cannot rename itself to the private file; 28 the entry (below `#@srcline`) cannot;
#      29 a raw input with no `#@srcline` cannot — each against its twin. 30 REAL markers work: an honest module
#      is its own file, so its private fn called from the entry is refused (through 6.7.18 a module's text was
#      `<source>`'s and the call compiled), and the twin without `private` exits 42
#
# MUTATION LEDGER (2026-09-19, cycc 1,310,856 B, measured). Each mutation is
# applied to the working tree, a compiler built from it with the good cycc, and
# the gate run against that compiler (CYCC); the tree is restored after:
#   M1 the two `PP_NEUT_FMARK(out + op, nr);` include calls deleted
#      → 2 FAIL / 10 ok: axis 1 (the forged include COMPILED) and axis 8 (census:
#        2 include READFILE sites, 0 guards)
#   M2 the `PP_NEUT_PASS(S);` call removed from PREPROCESS
#      → 4 FAIL / 8 ok: axes 3, 4, 5 (all three forged programs COMPILED) and
#        axis 8. Axis 1 stays green — that is the point of splitting the two
#        entry points into separate axes.
#   M3 PP_NEUT_FMARK's `PP_LEXST_INSTR(st) == 0` guard replaced by `1 == 1`
#      (neutralise everywhere, strings included) → 1 FAIL / 11 ok: axis 6, the
#      program whose DATA holds `#@file`
#   M4 PP_NEUT_FMARK's body short-circuited with `return 0;`
#      → 4 FAIL / 8 ok: axes 1, 3, 4, 5 — every forge route reopens at once
#   M5 FM_ATBOL replaced by `return 1;` (the pre-6.6.6 any-offset scan)
#      → 1 FAIL: axis 9, whose diagnostic comes back naming `;\nvar w = `
#   M6 FM_ATBOL replaced by `return 0;` (no marker is ever accepted)
#      → 7 FAIL: 1, 2, 3, 4, 5, 7, 9 — WIDER than expected and worth recording:
#        with no file map at all `private` stops being enforced anywhere, so axis
#        2 (the anti-vacuous honest program) reports rc=0. That is what stops
#        axis 9 passing vacuously — a file map that records nothing also records
#        no forgery.
#   real tree → 14/14 green
#
# 6.6.20 ADDENDUM (cycc 1,578,064 B, measured the same way):
#   M7 PP_LEXST_AT's attribute arm deleted (the PP back to reading attribute lines as
#      comments) → 2 FAIL: axes 22 and 23. The forge axes 11-21 stay GREEN — the belt
#      and braces catches every one — which is exactly why 22/23 exist.
#   M8 PP_NEUT_BOLMARK short-circuited with `return 0;` → 1 FAIL: axis 24.
#   M9 M7 + M8 together → 14 FAIL: axes 11-24 (11-21 COMPILED and exited 42 with
#      `private` defeated, as e696746d's compiler does).
#   e696746d's compiler (cycc 1,586,184 B) → 14 FAIL: axes 11-24.
#   real tree → 41/41 green
#
# 6.7.11 ADDENDUM (the per-byte PP_LEXST_AT call layer; cycc 2,118,472 B, measured the same
# way — each tree mutant built with the good cycc and the gate run from that tree):
#   M10 the fix reverted (6.7.10's lex/pp.cyr: ten bare PP_LEXST_AT walks) → 1 FAIL: axis 26
#       (0 guarded sites; its in-gate mutants report not-applied)
#   M11 PP_NEUT_FMARK's walk unguarded to a bare PP_LEXST → 1 FAIL: axis 26. Every behaviour
#       axis stays GREEN — PP_NEUT_BOLMARK catches the forge — which is why 26 is a census.
#   M12 the same walk back to a bare PP_LEXST_AT (the call layer, correct but slow) → 1 FAIL:
#       axis 26
#   real tree → 41/41 green
# 6.7.19 ADDENDUM (`#@module`; measured the same way):
#   M13 `_pp_mod_open` without its span test (a marker inside a module's lines honoured) -> 1 FAIL: axis 27
#   M14 `_pp_mod_open` without its `_pp_srcline_seen` test -> 1 FAIL: axis 28
#   M15 `_pp_mod_open` without its `_pp_mod_ok` test (no cbt prelude needed) -> 1 FAIL: axis 29
#   M16 `_pp_mod_open` answering -1 (no module is a file) -> 1 FAIL: axis 30 (the private call compiled)
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp"; exit 1; }
trap 'rm -rf "$D"' EXIT
# 6.7.18: lex/pp.cyr is split by seam into lex/pp/ — axes 8 and 26 read its pieces, in lex.cyr's include order,
# as the one file they were (a floor of 8 pieces: a list that reads nothing cannot pass). CHANGELOG [6.7.18]
PPF=$(sed -n 's|^include "\(src/frontend/lex/pp/[a-z_]*\.cyr\)"$|\1|p' src/frontend/lex/lex.cyr)
[ "$(printf '%s\n' "$PPF" | grep -c . || true)" -ge 8 ] \
    || { echo "FAIL: file-marker-forge-refused — lex.cyr includes fewer than 8 files of src/frontend/lex/pp/"; exit 1; }
LPP="$D/pp.cyr"
for f in $PPF; do cat "$f"; done > "$LPP"

pass=0; fail=0
ulimit -c 0 2>/dev/null || true

# The file holding the private symbol, and the same file without `private`.
printf 'private\nfn SECRET_ADD(a, b): i64 { return a + b; }\n' > "$D/secret.cyr"
printf 'fn SECRET_ADD(a, b): i64 { return a + b; }\n'          > "$D/open.cyr"

# Compile $D/$1.cyr with secret.cyr as the target ($2 = secret|open). The source is
# written with `TARGET` standing for the included file so the two runs are the same
# bytes apart from that one name.
build_with() {
    sed "s/TARGET/$2/g" "$D/$1.src" > "$D/$1.cyr"
    rc=0
    ( cd "$D" && "$CC" < "$1.cyr" > "$1.bin" 2> "$1.err" ) || rc=$?
    return 0
}

# A forge axis: refused against secret.cyr, but builds and exits 42 against open.cyr.
forge_axis() {
    ax=$1; desc=$2
    build_with "$ax" secret
    if [ "$rc" -eq 0 ]; then
        printf '  FAIL: axis %s — %s: the forged program COMPILED (private defeated)\n' "$ax" "$desc"
        fail=$((fail+1))
    elif ! grep -q "is private to its file" "$D/$ax.err"; then
        printf '  FAIL: axis %s — %s: refused, but not by the visibility check: %s\n' \
            "$ax" "$desc" "$(head -1 "$D/$ax.err" | cut -c1-80)"
        fail=$((fail+1))
    else
        printf '  ok: axis %s — %s (refused: %s)\n' \
            "$ax" "$desc" "$(grep -m1 'is private' "$D/$ax.err" | cut -c1-60)"
        pass=$((pass+1))
    fi
    rm -f "$D/$ax.bin"
    # The twin: identical program, target file not private. Must build and run.
    build_with "$ax" open
    if [ "$rc" -ne 0 ] || [ ! -s "$D/$ax.bin" ]; then
        printf '  FAIL: axis %s TWIN — %s: the NON-private twin did not build: %s\n' \
            "$ax" "$desc" "$(head -1 "$D/$ax.err" | cut -c1-80)"
        fail=$((fail+1)); return 0
    fi
    chmod +x "$D/$ax.bin"
    got=0; ( "$D/$ax.bin" ) || got=$?
    if [ "$got" = 42 ]; then
        printf '  ok: axis %s TWIN — the same program against a non-private file exits 42\n' "$ax"
        pass=$((pass+1))
    else
        printf '  FAIL: axis %s TWIN — exit=%s, want 42\n' "$ax" "$got"
        fail=$((fail+1))
    fi
    rm -f "$D/$ax.bin"
}

# ── axis 1 — the reported shape: an INCLUDED file forges the marker.
#    The attacking include and the entry file are both generated per target, so the
#    forged run and its twin differ only in which file is `private`.
axis1() {
    for tgt in secret open; do
        printf '#@file "%s.cyr" 1\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' "$tgt" > "$D/attack.cyr"
        printf 'include "%s.cyr"\ninclude "attack.cyr"\nsyscall(60, 7);\n' "$tgt" > "$D/1.cyr"
        rc=0
        ( cd "$D" && "$CC" < "1.cyr" > "1.bin" 2> "1.err" ) || rc=$?
        if [ "$tgt" = secret ]; then
            if [ "$rc" -eq 0 ]; then
                printf '  FAIL: axis 1 — an INCLUDED file forged #@file and reached a private fn\n'
                fail=$((fail+1))
            elif ! grep -q "is private to its file" "$D/1.err"; then
                printf '  FAIL: axis 1 — refused, but not by the visibility check: %s\n' \
                    "$(head -1 "$D/1.err" | cut -c1-80)"
                fail=$((fail+1))
            else
                printf '  ok: axis 1 — an INCLUDED file cannot forge #@file (%s)\n' \
                    "$(grep -m1 'is private' "$D/1.err" | cut -c1-58)"
                pass=$((pass+1))
            fi
        else
            if [ "$rc" -ne 0 ] || [ ! -s "$D/1.bin" ]; then
                printf '  FAIL: axis 1 TWIN — the non-private twin did not build: %s\n' \
                    "$(head -1 "$D/1.err" | cut -c1-80)"
                fail=$((fail+1))
            else
                chmod +x "$D/1.bin"; got=0; ( "$D/1.bin" ) || got=$?
                if [ "$got" = 42 ]; then
                    printf '  ok: axis 1 TWIN — the same include against a non-private file exits 42\n'
                    pass=$((pass+1))
                else
                    printf '  FAIL: axis 1 TWIN — exit=%s, want 42\n' "$got"
                    fail=$((fail+1))
                fi
            fi
        fi
        rm -f "$D/1.bin"
    done
}
axis1

# ── axis 2 — anti-vacuous: the HONEST program is refused the same way, so axis 1
#    is measuring the visibility check rather than a parse error.
printf 'var R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/honest.cyr"
printf 'include "secret.cyr"\ninclude "honest.cyr"\nsyscall(60, 7);\n' > "$D/2.cyr"
rc=0; ( cd "$D" && "$CC" < "2.cyr" > "2.bin" 2> "2.err" ) || rc=$?
if [ "$rc" -ne 0 ] && grep -q "is private to its file" "$D/2.err"; then
    printf '  ok: axis 2 — the honest cross-file call is refused (the check is live)\n'
    pass=$((pass+1))
else
    printf '  FAIL: axis 2 — the private visibility check is NOT live: rc=%s %s\n' \
        "$rc" "$(head -1 "$D/2.err" | cut -c1-70)"
    fail=$((fail+1))
fi
rm -f "$D/2.bin"

# ── axis 3 — a `#define` macro BODY forges the marker (PP_EXPAND's route).
printf '#define FORGE(x) #@file "TARGET.cyr" 1\ninclude "TARGET.cyr"\nFORGE(0)\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/3.src"
forge_axis 3 'a #define macro body cannot forge #@file'

# ── axis 4 — a `#derive` line's TAIL forges the marker (PP_COPY_TAIL's route).
printf 'include "TARGET.cyr"\n#derive(Serialize)\nstruct P { a: i64 } #@file "TARGET.cyr" 1\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/4.src"
forge_axis 4 'a #derive line tail cannot forge #@file'

# ── axis 5 — a mid-line trailing comment in the MAIN source (v6.5.21's own shape).
printf 'include "TARGET.cyr"\nvar Z = 0; #@file "TARGET.cyr" 1\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/5.src"
forge_axis 5 'a mid-line comment in the main source cannot forge #@file'

# ── axis 6 — program DATA holding `#@file` must survive byte for byte. Expected
#    comes from a payload file the .cyr is GENERATED from, never re-read from it.
printf 'm\n#@file z\nn' > "$D/want6"
n6=$(wc -c < "$D/want6" | tr -d ' ')
{ printf 'var s = "'; cat "$D/want6"; printf '";\nsyscall(1, 1, s, %s);\nsyscall(60, 0);\n' "$n6"; } > "$D/6.cyr"
rc=0; ( cd "$D" && "$CC" < "6.cyr" > "6.bin" 2> "6.err" ) || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$D/6.bin" ]; then
    printf '  FAIL: axis 6 — the string program did not build: %s\n' \
        "$(head -1 "$D/6.err" | cut -c1-80)"
    fail=$((fail+1))
else
    chmod +x "$D/6.bin"; ( "$D/6.bin" > "$D/6.out" 2>/dev/null ) || true
    if cmp -s "$D/6.out" "$D/want6"; then
        printf '  ok: axis 6 — a string literal holding #@file keeps its %s bytes\n' "$n6"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 6 — the neutraliser rewrote program DATA\n'
        printf '        want: %s\n' "$(od -c < "$D/want6" | head -1)"
        printf '        got : %s\n' "$(od -c < "$D/6.out" | head -1)"
        fail=$((fail+1))
    fi
fi
rm -f "$D/6.bin"

# ── axis 7 — REAL markers still work. A diagnostic raised inside an included file
#    must name THAT file and its own line, or the fix has simply stopped the file
#    map working, which would make every forge axis pass vacuously.
printf 'fn inc_ok(): i64 { return 1; }\nfn inc_ok2(): i64 { return 2; }\nvar BAD = NOT_DEFINED_ANYWHERE;\n' > "$D/inc7.cyr"
printf 'include "inc7.cyr"\nsyscall(60, 0);\n' > "$D/7.cyr"
rc=0; ( cd "$D" && "$CC" < "7.cyr" > "7.bin" 2> "7.err" ) || rc=$?
if grep -q '^error:inc7.cyr:3:' "$D/7.err"; then
    printf '  ok: axis 7 — a real marker still attributes: %s\n' \
        "$(grep -m1 '^error:inc7' "$D/7.err" | cut -c1-58)"
    pass=$((pass+1))
else
    printf '  FAIL: axis 7 — included-file attribution lost: %s\n' \
        "$(head -1 "$D/7.err" | cut -c1-80)"
    fail=$((fail+1))
fi
rm -f "$D/7.bin"

# ── axis 8 — census, derived from the source: every include READFILE that writes
#    STRAIGHT into `out` must be followed by a PP_NEUT_FMARK call, and the raw
#    source must get one too. Counted a different way from the code itself: the
#    include sites are found by their READFILE shape, the guards by their call.
#    6.7.20: both passes read an include through ONE handler (`_pp_include_line`, scout lexpp C6) — a floor of one
#    site, called from both passes. CHANGELOG [6.7.20]
nreads=$(grep -c 'READFILE(fname, out + op' "$LPP" || true)
nguards=$(grep -c 'PP_NEUT_FMARK(out + op, nr);' "$LPP" || true)
npass=$(grep -c 'PP_NEUT_PASS(S);' "$LPP" || true)
ninc=$(grep -c '= _pp_include_line(S, ' "$LPP" || true)
if [ "$nreads" = "$nguards" ] && [ "$nreads" -ge 1 ] && [ "$ninc" -ge 2 ] && [ "$npass" -ge 1 ]; then
    printf '  ok: axis 8 — %s include READFILE sites, %s neutralised, raw-source pass wired\n' \
        "$nreads" "$nguards"
    pass=$((pass+1))
else
    printf '  FAIL: axis 8 — census: %s include READFILE sites but %s guards, %s raw-source pass calls, %s pass calls of the include handler (want 2)\n' \
        "$nreads" "$nguards" "$npass" "$ninc"
    fail=$((fail+1))
fi

# ── axis 9 — THE CONSUMER HALF (v6.6.6 bite 5g). The producer-side neutraliser
#    deliberately skips STRING LITERALS, so program DATA could still mint a span:
#    `var q = "#@file ";` ends its literal with the very quote FM_BUILD's scan
#    wants, and the "filename" then ran from there to the next `"` in the file. It
#    never defeated `private` (the byte after a closing quote is punctuation in
#    valid cyrius, so the name is not attacker-chosen), but the forged name DID
#    appear as the filename in a diagnostic. FM_BUILD now requires the marker at a
#    line start, as `#@incdir` requires byte 0.
#    Expected is derived a different way: the line number comes from grep -n over
#    the generated source, not from the compiler.
printf 'include "secret.cyr"\nvar q = "#@file ";\nvar w = "secret.cyr";\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/9.cyr"
want9=$(grep -n 'SECRET_ADD(20, 22)' "$D/9.cyr" | cut -d: -f1)
rc=0; ( cd "$D" && "$CC" < "9.cyr" > "9.bin" 2> "9.err" ) || rc=$?
if [ "$rc" -eq 0 ]; then
    printf '  FAIL: axis 9 — a string literal minted a span and the program COMPILED\n'
    fail=$((fail+1))
elif grep -q "^error:<source>:$want9:" "$D/9.err"; then
    printf '  ok: axis 9 — a string literal cannot mint a file-map span (diagnostic names <source>:%s)\n' "$want9"
    pass=$((pass+1))
else
    printf '  FAIL: axis 9 — the diagnostic carries a FORGED file name: %s\n' \
        "$(head -2 "$D/9.err" | tr '\n' ' ' | cut -c1-90)"
    fail=$((fail+1))
fi
rm -f "$D/9.bin"

# ── axis 10 — census for the consumer half: FM_BUILD's marker scan must be gated
#    on FM_ATBOL. Counted from the source, a different way from axis 9's behaviour.
nbol=$(grep -c 'FM_ATBOL(buf, pos) == 1' src/frontend/lex/filemap.cyr || true)
nfmb=$(grep -c 'fn FM_ATBOL(buf, pos)' src/frontend/lex/filemap.cyr || true)
if [ "$nbol" -ge 1 ] && [ "$nfmb" = 1 ]; then
    printf '  ok: axis 10 — FM_BUILD gates its marker scan on FM_ATBOL (%s call site)\n' "$nbol"
    pass=$((pass+1))
else
    printf '  FAIL: axis 10 — FM_ATBOL census: %s definitions, %s call sites in FM_BUILD\n' \
        "$nfmb" "$nbol"
    fail=$((fail+1))
fi

# ── axes 11-21 — 6.6.20 (the attribute-line desync bug): an ATTRIBUTE line holding a multi-line string. The
#    lexer lexes the rest of an attribute line (`#assert`, `#inline`, ...) as CODE, string
#    literals included; the preprocessor read every `#` in code as a comment opener. So
#    after `#assert 1 == 1, "x<LF>"` the PP took the literal's CLOSING quote for an opening
#    one, believed the next line was string DATA, and PP_NEUT_FMARK (which leaves strings
#    alone) let a forged `#@file` through — FM_BUILD minted it and `private` fell. Axis 11
#    is the reported shape (an INCLUDED file); 12-21 are one per attribute, main source.
#    Each is scored against its non-private twin, which must still build and exit 42.
axis11() {
    for tgt in secret open; do
        printf '#assert 1 == 1, "x\n"\n#@file "%s.cyr" 1\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n# "\n' "$tgt" > "$D/attack11.cyr"
        printf 'include "%s.cyr"\ninclude "attack11.cyr"\nsyscall(60, 7);\n' "$tgt" > "$D/11.cyr"
        rc=0
        ( cd "$D" && "$CC" < "11.cyr" > "11.bin" 2> "11.err" ) || rc=$?
        if [ "$tgt" = secret ]; then
            if [ "$rc" -eq 0 ]; then
                printf '  FAIL: axis 11 — an included #assert line with a multi-line string let #@file through (private defeated)\n'
                fail=$((fail+1))
            elif ! grep -q "is private to its file" "$D/11.err"; then
                printf '  FAIL: axis 11 — refused, but not by the visibility check: %s\n' \
                    "$(head -1 "$D/11.err" | cut -c1-80)"
                fail=$((fail+1))
            else
                printf '  ok: axis 11 — an included #assert line with a multi-line string cannot forge #@file\n'
                pass=$((pass+1))
            fi
        else
            got=x
            if [ "$rc" -eq 0 ] && [ -s "$D/11.bin" ]; then chmod +x "$D/11.bin"; got=0; ( "$D/11.bin" ) || got=$?; fi
            if [ "$got" = 42 ]; then
                printf '  ok: axis 11 TWIN — the same include against a non-private file exits 42\n'
                pass=$((pass+1))
            else
                printf '  FAIL: axis 11 TWIN — rc=%s exit=%s, want a build that exits 42: %s\n' "$rc" "$got" \
                    "$(head -1 "$D/11.err" | cut -c1-80)"
                fail=$((fail+1))
            fi
        fi
        rm -f "$D/11.bin"
    done
}
axis11

# One per attribute: `$2` is the attribute line up to the string's opening quote, `$3` what
# follows its closing quote on the next line (`\n` = a further line).
attr_axis() {
    printf 'include "TARGET.cyr"\n%s"x\n"%b\n#@file "TARGET.cyr" 1\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' "$2" "$3" > "$D/$1.src"
    forge_axis "$1" "$4"
}
attr_axis 12 '#assert 1 == 1, '                  ''                             '#assert line with a multi-line string'
attr_axis 13 '#regalloc fn g(): i64 { var s = '  '; return 0; }'                '#regalloc line with a multi-line string'
attr_axis 14 '#deprecated('                      ')\nfn g(): i64 { return 0; }' '#deprecated(...) with a multi-line string'
attr_axis 15 '#must_use fn g(): i64 { var s = '  '; return 0; }'                '#must_use line with a multi-line string'
attr_axis 16 '#pure fn g(): i64 { var s = '      '; return 0; }'                '#pure line with a multi-line string'
attr_axis 17 '#io fn g(): i64 { var s = '        '; return 0; }'                '#io line with a multi-line string'
attr_axis 18 '#alloc fn g(): i64 { var s = '     '; return 0; }'                '#alloc line with a multi-line string'
attr_axis 19 '#naked fn g() { var s = '          '; asm { iretq } }'            '#naked line with a multi-line string'
attr_axis 20 '#inline fn g(): i64 { var s = '    '; return 0; }'                '#inline line with a multi-line string'
attr_axis 21 '#pe_import('                       ', "y")'                       '#pe_import(...) with a multi-line string'

# A program and its twin (the same file with the attribute deleted) must exit alike.
twin_axis() {
    ax=$1; desc=$2
    g=x; gt=y
    if ( cd "$D" && "$CC" < "$ax.cyr" > "$ax.bin" 2> "$ax.err" ); then chmod +x "$D/$ax.bin"; g=0; ( "$D/$ax.bin" ) || g=$?; fi
    if ( cd "$D" && "$CC" < "${ax}t.cyr" > "${ax}t.bin" 2> "${ax}t.err" ); then chmod +x "$D/${ax}t.bin"; gt=0; ( "$D/${ax}t.bin" ) || gt=$?; fi
    if [ "$g" = "$gt" ]; then
        printf '  ok: axis %s — %s (exit %s, the twin without the attribute)\n' "$ax" "$desc" "$g"
        pass=$((pass+1))
    else
        printf '  FAIL: axis %s — %s: exit %s, the twin without the attribute %s\n' "$ax" "$desc" "$g" "$gt"
        fail=$((fail+1))
    fi
    rm -f "$D/$ax.bin" "$D/${ax}t.bin"
}

# ── axis 22 — the same desync made the PP SKIP A REAL DIRECTIVE: it was "in a string" at
#    `#ifdef CYRIUS_TARGET_WIN`, and the lexer read the line as a comment, so the
#    Windows-only arm was compiled on Linux (exit 99, no diagnostic).
cat > "$D/22.cyr" <<'EOF'
#inline fn msg(): i64 { var s = "line1
line2"; return 0; }
fn main(): i64 {
#ifdef CYRIUS_TARGET_WIN
    return 99;
#endif
    return 0;
}
syscall(60, main());
EOF
sed 's/^#inline fn msg/fn msg/' "$D/22.cyr" > "$D/22t.cyr"
twin_axis 22 'an #ifdef after an attribute line'"'"'s multi-line string is still a directive'

# ── axis 23 — and the converse: a `#define` line INSIDE such a string was executed and cut
#    out of the program's DATA (strlen 4 where the source spells 15). The program measures
#    its own literal.
cat > "$D/23.cyr" <<'EOF'
#inline fn f(): i64 { return "a
#define Q 1
b"; }
var s = f();
var n = 0;
while (load8(s + n) != 0) { n = n + 1; }
syscall(60, n);
EOF
sed 's/^#inline fn f/fn f/' "$D/23.cyr" > "$D/23t.cyr"
twin_axis 23 'a #define line inside an attribute line'"'"'s string stays DATA (exit = its strlen)'

# ── axis 24 — the BELT AND BRACES (PP_NEUT_BOLMARK): FM_BUILD's 8-byte key `#@file "` at a
#    line start is neutralised whatever the PP's string state. Exercised on the one shape
#    where the PP and the lexer AGREE it is inside a string — the file-marker forge (private visibility) bug data-side residual:
#    `"a<LF>#@file "` ends on the key's own quote, and FM_BUILD minted a junk-named span from
#    it, so the next diagnostic named a "file" called `;` + LF + .... The diagnostic must name
#    <source> and the line grep -n finds.
printf 'var q = "a\n#@file ";\nvar w = 1;\nvar BAD = NOT_DEFINED_ANYWHERE;\nvar e = "z";\nsyscall(60, 0);\n' > "$D/24.cyr"
want24=$(grep -n 'NOT_DEFINED_ANYWHERE' "$D/24.cyr" | cut -d: -f1)
rc=0; ( cd "$D" && "$CC" < "24.cyr" > "24.bin" 2> "24.err" ) || rc=$?
if [ "$rc" -ne 0 ] && grep -q "^error:<source>:$want24:" "$D/24.err"; then
    printf '  ok: axis 24 — a string line opening `#@file "` mints no span (diagnostic names <source>:%s)\n' "$want24"
    pass=$((pass+1))
else
    printf '  FAIL: axis 24 — rc=%s, diagnostic: %s\n' "$rc" "$(head -2 "$D/24.err" | tr '\n' ' ' | cut -c1-90)"
    fail=$((fail+1))
fi
rm -f "$D/24.bin"

# ── axis 25 — over-correction guard for axis 24: the key is the 8-byte `#@file "`, so DATA
#    lines that merely start `#@filex` or `#@file x` keep every byte. Payload-file oracle.
printf 'a\n#@filex\nb\n#@file x\nc' > "$D/want25"
n25=$(wc -c < "$D/want25" | tr -d ' ')
{ printf 'var s = "'; cat "$D/want25"; printf '";\nsyscall(1, 1, s, %s);\nsyscall(60, 0);\n' "$n25"; } > "$D/25.cyr"
rc=0; ( cd "$D" && "$CC" < "25.cyr" > "25.bin" 2> "25.err" ) || rc=$?
: > "$D/25.out"
if [ "$rc" -eq 0 ] && [ -s "$D/25.bin" ]; then
    chmod +x "$D/25.bin"; ( "$D/25.bin" > "$D/25.out" 2>/dev/null ) || true
fi
if [ "$rc" -eq 0 ] && cmp -s "$D/25.out" "$D/want25"; then
    printf '  ok: axis 25 — string lines starting `#@filex` / `#@file x` keep their %s bytes\n' "$n25"
    pass=$((pass+1))
else
    printf '  FAIL: axis 25 — rc=%s; the line-start neutraliser rewrote DATA it should not\n' "$rc"
    fail=$((fail+1))
fi
rm -f "$D/25.bin"

# ── axis 26 — census, from the source: every preprocessor walk advances its PP_LEXST state on
#    ONE guarded line, `if (load8(B + I) == 35) { X = PP_LEXST_AT(B, I, N, X); } else
#    { X = PP_LEXST(X, load8(B + I)); }` — the same B / I / X in both arms — so a `#` always
#    reaches the attribute rule and no other byte pays the call into it (CHANGELOG [6.7.11]).
#    Counted in occurrences over the code lines (a comment may name either fn): the bare
#    PP_LEXST( is its definition, PP_LEXST_AT's tail and one else-arm per guard; PP_LEXST_AT( is
#    its definition and one then-arm per guard, so no walk sits outside a guard; >= 9 guards.
#    PP_LEXST_AT and LEX both ask LEXATTRWORD — one attribute list, so the two cannot drift.
#    ⭐ SELF-CHECKED: the census must ALSO go RED on two copies of the source with the first
#    guard mutated — to a bare `X = PP_LEXST(X, load8(B + I));` (the attribute rule skipped,
#    the forge reopened) and to a bare `X = PP_LEXST_AT(B, I, N, X);` (the 6.6.20 shape, the
#    per-byte call back) — so a census that matches nothing cannot read green.
census26() {
    grep -v '^[[:space:]]*#' "$1" > "$D/26.code"
    c_guard=$(grep -c '^ *if (load8(\(.*\) + \([a-z_]*\)) == 35) { \([a-z_]*\) = PP_LEXST_AT(\1, \2, [a-z_]*, \3); } else { \3 = PP_LEXST(\3, load8(\1 + \2)); }$' "$D/26.code" || true)
    c_at=$(grep -o 'PP_LEXST_AT(' "$D/26.code" | wc -l | tr -d ' ')
    c_bare=$(grep -o 'PP_LEXST(' "$D/26.code" | wc -l | tr -d ' ')
    c_def=$(grep -c '^fn PP_LEXST(st, c): i64 {$' "$D/26.code" || true)
    c_tail=$(grep -c '^    return PP_LEXST(st, c);$' "$D/26.code" || true)
    c_lw=$(grep -c 'LEXATTRWORD(base, i, n)' "$D/26.code" || true)
    c_lx=$(grep -c 'LEXATTRWORD(S + 0x459D000, p, bl)' src/frontend/lex/lex.cyr || true)
    c_why="guarded sites $c_guard (want >=9), PP_LEXST_AT( $c_at (want guards+1), PP_LEXST( $c_bare (want guards+2), definition $c_def / tail $c_tail (want 1 / 1), LEXATTRWORD in PP $c_lw / LEX $c_lx (want 1 / 1)"
    [ "$c_guard" -ge 9 ] && [ "$c_at" = $((c_guard+1)) ] && [ "$c_bare" = $((c_guard+2)) ] \
        && [ "$c_def" = 1 ] && [ "$c_tail" = 1 ] && [ "$c_lw" = 1 ] && [ "$c_lx" = 1 ]
}
# M-bare: the first guard -> `X = PP_LEXST(X, load8(B + I));`
awk '!d && /^ *if \(load8\(.* == 35\) \{ [a-z_]+ = PP_LEXST_AT\(/ {
    sub(/if \(load8\([^=]*\) == 35\) \{ [^}]*\} else \{ /, ""); sub(/ \}$/, ""); d=1 } { print }' "$LPP" > "$D/26m1.cyr"
# M-at: the first guard -> `X = PP_LEXST_AT(B, I, N, X);`
awk '!d && /^ *if \(load8\(.* == 35\) \{ [a-z_]+ = PP_LEXST_AT\(/ {
    sub(/if \(load8\([^=]*\) == 35\) \{ /, ""); sub(/ \} else \{.*$/, ""); d=1 } { print }' "$LPP" > "$D/26m2.cyr"
m26=""
for m in 26m1 26m2; do
    if cmp -s "$LPP" "$D/$m.cyr"; then m26="$m26 $m:not-applied"
    elif census26 "$D/$m.cyr"; then m26="$m26 $m:GREEN"
    fi
done
if census26 "$LPP" && [ -z "$m26" ]; then
    printf '  ok: axis 26 — %s PP walks guarded (`#` -> PP_LEXST_AT, else the bare machine), none outside a guard; PP and LEX share one attribute list; both one-site mutants RED\n' "$c_guard"
    pass=$((pass+1))
else
    census26 "$LPP" || true
    printf '  FAIL: axis 26 — census: %s; mutants that failed to go RED:%s\n' "$c_why" "${m26:- none}"
    fail=$((fail+1))
fi

# ── axes 27-30 (6.7.19) — `#@module`: forgeable nowhere but the cbt prelude, honoured there ─────────────────
printf 'include "TARGET.cyr"\n#@module "m.cyr" 3\n#@module "TARGET.cyr" 50\nvar R = SECRET_ADD(20, 22);\n\n#@srcline\nsyscall(60, R);\n' > "$D/27.src"
forge_axis 27 'a [build] module'"'"'s own text cannot rename itself with #@module'
printf 'include "TARGET.cyr"\n#@srcline\n#@module "TARGET.cyr" 50\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/28.src"
forge_axis 28 'the entry, below #@srcline, cannot forge #@module'
printf 'include "TARGET.cyr"\n#@module "TARGET.cyr" 50\nvar R = SECRET_ADD(20, 22);\nsyscall(60, R);\n' > "$D/29.src"
forge_axis 29 'a raw input with no #@srcline cannot forge #@module'
printf '#@module "mm.cyr" 3\nprivate\nfn MM_ADD(a, b): i64 { return a + b; }\n\n#@srcline\nvar R = MM_ADD(20, 22);\nsyscall(60, R);\n' > "$D/30.cyr"
printf '#@module "mm.cyr" 2\nfn MM_ADD(a, b): i64 { return a + b; }\n\n#@srcline\nvar R = MM_ADD(20, 22);\nsyscall(60, R);\n' > "$D/30t.cyr"
rc=0; ( cd "$D" && "$CC" < 30.cyr > 30.bin 2> 30.err ) || rc=$?
if [ "$rc" -ne 0 ] && grep -q "'MM_ADD' is private to its file" "$D/30.err"; then
    printf '  ok: axis 30 — a module is its own file: its private fn called from the entry is refused\n'
    pass=$((pass+1))
else
    printf '  FAIL: axis 30 — rc=%s; a module'"'"'s private fn called from the entry: %s\n' "$rc" "$(head -1 "$D/30.err" | cut -c1-80)"
    fail=$((fail+1))
fi
rc=0; ( cd "$D" && "$CC" < 30t.cyr > 30t.bin 2> 30t.err ) || rc=$?
got=none; if [ "$rc" -eq 0 ] && [ -s "$D/30t.bin" ]; then chmod +x "$D/30t.bin"; got=0; ( "$D/30t.bin" ) || got=$?; fi
if [ "$got" = 42 ]; then printf '  ok: axis 30 TWIN — the module without `private` exits 42\n'; pass=$((pass+1))
else printf '  FAIL: axis 30 TWIN — rc=%s exit=%s, want 42\n' "$rc" "$got"; fail=$((fail+1)); fi

if [ "$fail" -gt 0 ]; then
    printf 'FAIL: file-marker-forge-refused — %s of %s axes failed\n' "$fail" "$((pass+fail))"
    exit 1
fi
printf 'PASS: file-marker-forge-refused — %s/%s axes green\n' "$pass" "$pass"
