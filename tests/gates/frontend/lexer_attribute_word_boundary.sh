#!/bin/sh
# lexer_attribute_word_boundary.sh — v6.6.6 bite 5a.
#
# A COMMENT WHOSE FIRST WORD MERELY STARTS WITH AN ATTRIBUTE NAME WAS PARSED AS
# CODE. The `#` branch of src/frontend/lex/lex.cyr compared a byte PREFIX for each of
# its ten attributes (`#assert`, `#regalloc`, `#deprecated`, `#must_use`, `#pure`,
# `#io`, `#alloc`, `#naked`, `#inline`, `#pe_import`) and, on a match, emitted the
# token and kept lexing the SAME line — with no check that the name had ENDED. So
#
#     #ioctl numbers
#
# lexed as `#io` + the identifier `ctl`, and the rest of the "comment" became
# code: `error: expected '=', got identifier 'numbers'`, pointing at the comment's
# SECOND WORD rather than at the cause. The set of words that broke a comment was
# invisible to the author. Filed as
# docs/development/issues/archived/2026-09-19-lexer-attribute-prefix-swallows-comments.md.
#
# v6.6.6 added LEXATTRBOUND: an attribute name must be followed by whitespace or
# end of input — or `(`, at the THREE sites that pass ap=1. Strictly more
# permissive — no program that compiled before could contain `#io<ident-byte>`,
# because the tail was parsed as code and failed.
#
# ⚠ THE FIRST CUT TOOK `(` AS A BOUNDARY AT ALL TEN SITES, which left the filed
# defect standing for a narrower input class: `#io(fd) reads a byte` still died
# with `unexpected '('`, and so did `#naked(truth)`, `#pure(ly)`, `#alloc(16)`,
# `#inline(always)`, `#must_use(result)` and `#regalloc(2)`. Only `#deprecated(`
# and `#pe_import(` are syntax. `#assert(` keeps ap=1 on purpose (axis B11): the
# compiler rejects that form OUT LOUD today, and a comment reading would silently
# drop an assertion — a loud error on rare prose beats a silent hole in a check.
#
# The review round found the same shape TWICE MORE, in the preprocessor's own
# scanners (PP_NAMEBOUND now bounds them) and once more in the api-surface tool.
# Group D covers those; the shape, not the name, is what this gate pins.
#
# ⭐ HOW EXPECTED IS DERIVED THE OTHER WAY ROUND. Group A never asks the compiler
# what a comment should produce. It compiles the SPACED twin (`# ioctl numbers`),
# which no prefix rule can ever read as an attribute, and requires the unspaced
# form to produce a BYTE-IDENTICAL binary. The oracle is a different program.
#
# Group B is the over-correction guard: every attribute must still ARM. Its
# attribute list is DERIVED from src/frontend/lex/attr.cyr itself (the
# `token NNN = HASH_*` table above LEXATTRWORD), and the gate fails if that
# census does not match the probe table below or the rows of LEXATTRWORD (6.6.20;
# before that, the LEXATTRBOUND call sites) — so a new attribute added without a
# row here turns this gate RED instead of being silently uncovered.
#
# Axes:
#   A0      the spaced twin itself still compiles (anti-vacuous)
#   A1..A7  each comment from the filing's table compiles AND is byte-identical
#           to its spaced twin (A1 is the filed repro verbatim)
#   A8..A9  the `(` shapes the first cut still refused: `#io(fd) reads a byte`,
#           `#naked(truth) hurts`
#   B0      census: attr.cyr's attribute set == the probe table == the boundary
#           call-site count
#   B1..B10 each attribute still arms, by its own observable effect
#   B11     `#assert(` is STILL A LOUD ERROR (the deliberate exception above)
#   C1      cyrlint reads `#ioctl notes {` as a COMMENT (no false brace warning)
#   C2      cyrfmt --check agrees with the compiler about the same line
#   C3      over-correction guard: cyrlint still reads `#naked fn f() {` as an
#           attribute (the v6.6.5 defect this must not undo)
#   C4      cyrdoc reads an attribute-prefixed comment as DOCUMENTATION — the
#           third mirror, which this gate claimed to cover from the day it landed
#           and did not; scored against the spaced twin so it cannot be vacuous
#   C5      over-correction guard for cyrdoc: a real `#inline` is still an
#           attribute, so the fn below it is still reported undocumented
#   C6      the cbt CLI (`cyrius coverage`, cbt/core.cyr _src_blank_noncode — the
#           FOURTH mirror, 6.6.8) reads `#ioctl ...` / `#io(fd) ...` as comments, so
#           the names in them are not references
#   C7      over-correction guard for the cbt CLI: a real `#inline` / `#deprecated(`
#           stays code, so the call after it still counts
#   C0      (6.7.11) census: the six source-scanning tools (cyrlint, cyrfmt, cyrdoc,
#           cbt/srcscan.cyr, cyrius_api_surface, cyaudit) each include
#           src/frontend/lex/attr.cyr and none carries a hand row of a word derived from
#           LEXATTRWORD's rows
#   C8..C12 (6.7.11) every derived word, as `#<w> q`, `#<w>(q)` and `#<w>x q`, reads as the
#           lexer reads it in cyrlint (C8), cyrfmt (C9), cyrdoc (C10), the cbt CLI's
#           `cyrius coverage` (C11) and cyaudit vet (C12); F9 the same for api-surface
#   E1..E6  the three probes left unbounded in the same file after D (bite 5h):
#           ISENDIF, ISENDPLAT, ISSRCLINE. ISELSE already carried the boundary
#           inline, which is why these three stood out. `#endifoo note` — a
#           COMMENT — CLOSED a conditional, so code inside a skipped `#ifdef`
#           was compiled in silently; `#@srclinex 10` shifted every diagnostic
#           in the file by one line. E2/E4/E6 are the arm axes.
#   F1..F7  the FIFTH mirror, programs/cyrius_api_surface.cyr (6.6.10): same-line
#           attributed fns (F1), a multi-line `#inline` / `#naked` / `#deprecated("x")`
#           fn no longer drops every later fn (F2, F3), `async fn` (F4) — each scored
#           against the fns the COMPILER emits for the same source; F5 is anti-vacuous
#           (`#ioctl notes {` is still a comment); F6 an unreadable source is an error by
#           name, not a silently short snapshot; F7 (6.7.19) a source past 2 MiB is scanned
#           WHOLE — its last fn is listed (the 2 MiB read cap is gone: mabda 4.5.3 reached it).
#   F8/F8b  (6.7.3) the tool's `#derive` body walk reads an ATTRIBUTE line as code
#           (PP_LEXST_AT), so a string opened there hides the `}` and the fn below
#           it, as it does for the compiler; F8b is anti-vacuous.
#   D1..D6  the SAME root cause in the preprocessor (review round): PP_IS_HOST_ONLY
#           and the `#derive` line, whose one reader since 6.7.23 is src/frontend/lex/derive_line.cyr
#           DERIVE_LINE (three probes in lex/pp/ and a copy in programs/cyrius_api_surface.cyr before it). These
#           fail SILENTLY rather than with a diagnostic, which is why they are here
#           and not left to the filing's table: `#host_onlyish note` marked a module
#           host-only and broke every bare-metal build that included it, and
#           `#derive(Serialize)x note` armed the derive machinery and CHANGED THE
#           EMITTED BINARY (4472 B vs the twin's 4456 B) with rc=0 either way.
#
# MUTATION LEDGER (2026-09-19, cycc 1,310,920 B, measured). Each mutation is
# applied to a scratch copy of the tree, a compiler is built from it with the good
# cycc, and the gate is run against that compiler (CYCC) with ROOT set to the
# scratch tree; the tree is restored afterwards. Only the FAILING axes are listed.
#   M1  LEXATTRBOUND body replaced by `return 1;` (the pre-6.6.6 prefix match)
#       → 9 FAIL: A1..A9, each reproducing the filing's error message verbatim
#         (A1 `expected '=', got identifier 'numbers'`)
#   M2  LEXATTRBOUND body replaced by `return 0;` (nothing ever arms)
#       → 11 FAIL: B1..B11 — the axis group that stops the fix being "make every
#         `#` a comment"; A0..A9 stay green, which is the point of having both.
#   M3  the `b == 40` (`(`) row deleted from LEXATTRBOUND
#       → 3 FAIL: B3 (#deprecated), B9 (#pe_import() and B11 (#assert( goes silent)
#   M10 the `(` row made unconditional again — `if (b == 40) { return 1; }`, i.e.
#       the review round's first cut, `(` a boundary at all ten sites
#       → 2 FAIL: A8, A9 (`#io(fd) reads a byte`, `#naked(truth) hurts`)
#   M4  one LEXATTRBOUND call site neutered (`#io` → `if (1 == 1)`)
#       → 4 FAIL: B0 on the call-site census (9 != 10), plus A1, A7 and A8
#       6.6.20: the ten inline byte chains became ONE list, LEXATTRWORD (shared with
#       the preprocessor's PP_LEXST_AT), whose every `_lex_attr_is` row checks its own
#       boundary — so a word can no longer exist without one. The surviving form of
#       M4 is a deleted ROW (`io`): → 2 FAIL, B0 (`9 LEXATTRWORD rows`, set
#       difference `io`) and B5 (`#io` no longer arms). M1 re-measured on the new
#       shape: A1..A9 RED with the filing's messages, as above.
#   M5  `_lx_attr_bound` in programs/cyrlint.cyr forced to 1 → 1 FAIL: C1
#   M6  `_cf_attr_bound` in programs/cyrfmt.cyr  forced to 1 → 1 FAIL: C2
#   M7  PP_NAMEBOUND body replaced by `return 1;` (the preprocessor's prefix match)
#       → 6 FAIL: D1 (a comment refuses the bare-metal build), D3 (the derive
#         comment compiles to DIFFERENT bytes), D4 (a comment generates
#         accessors), E1 (a comment closes a skipped #ifdef, and the code inside
#         it compiles), E3 (same for #ifplat), E5 (a comment shifts every
#         diagnostic line). D6 stays green — it is the mirror, and M9 is its
#         mutation.
#   M8  PP_NAMEBOUND body replaced by `return 0;` (nothing ever arms)
#       → D2, D5, E2, E4, E6 RED, and the mutated compiler can no longer build
#         cyrlint, cyrfmt, cyrdoc or api-surface AT ALL — every `#endif` in their
#         sources stops closing — so groups C and D6 report build failures rather
#         than axis results. Recorded as measured; it is the widest blast radius
#         of any mutation here and the clearest proof the boundary is load-bearing.
#   M9  `_api_derive_bound` in programs/cyrius_api_surface.cyr forced to 1
#       → 1 FAIL: D6, listing four accessors for a comment
#       6.7.23: the tool asks the compiler's reader, so the copy is gone. Its successor, the boundary test
#       dropped from DERIVE_LINE (derive_options_refused.sh's `no_boundary`) → D3, D4 and D6 RED.
#   M11 `_doc_attr_bound` in programs/cyrdoc.cyr forced to 1 → 1 FAIL: C4
#   M12 `_doc_attr_bound` in programs/cyrdoc.cyr forced to 0 → 1 FAIL: C5
#   M13 `_src_attr_bound` in cbt/core.cyr forced to 1 → 1 FAIL: C6 (6.6.8)
#   M14 `_src_attr_bound` in cbt/core.cyr forced to 0 → 1 FAIL: C7 (6.6.8)
#   real tree → 41/41 green (6.6.8: C6/C7 added); 49/49 at 6.6.10 (group F added)
#   6.6.10 (group F, measured against the tool from programs/cyrius_api_surface.cyr):
#   M15 the 6.6.9 tool (no attribute knowledge, `if (nbytes > 0)`)
#       → 6 FAIL: F1, F2, F3, F4, F6, F7 (F5 green)
#   M16 `_asf_attr_bound` forced to 1 → 1 FAIL: F5 (a comment's `{` counted)
#   M17 the depth clamp removed, attribute skip in the brace scan reverted to comment-to-EOL
#       → 2 FAIL: F2, F3 (the later fns vanish again)
#      (6.7.22: that scan counts no braces any more, and reads the `#derive` lines alone; F9 probes it)
#   6.6.11: F4 scored against the compiler too (it used a literal list while DCE never
#   reported the fn after an async fn), F4b anti-vacuous; F6 on a root host is a SKIP
#   (the gate exits 77 unless an axis failed), no longer a pass.
#   M18 the EJMP0/EPATCH pair restored in _async_emit_constructor (parse/fn/def.cyr)
#       → 2 FAIL: F4, F4b (the compiler's list loses f_after)
#   6.7.3 (F8/F8b; real tree → 51/51):
#   M19 the 6.7.2 tool (_asf_body_close walks with _asf_lexst: every `#` a comment)
#       → 1 FAIL: F8 (it lists `ghost`)
#   6.7.11 (C0, C8..C12, F9; real tree → 58/58). The six tools now INCLUDE
#   src/frontend/lex/attr.cyr, so the per-tool `_*_attr_bound` copies that M5, M6 and M11..M16
#   forced are gone; a mirror defect now means a hand row coming back, or a tool not
#   including the list. Each mutant is a scratch copy of the tree, its compiler built from it:
#   M20 a hand row restored in one tool (cyrlint: `"#io"` read as a comment)
#       → 2 FAIL: C0 (programs/cyrlint.cyr:<line>(#io)), C8 ([#io q] want code, got comment)
#   M21 an eleventh word (`packed`, ap 0) added to LEXATTRWORD only
#       → 1 FAIL: B0 (11 LEXATTRWORD rows, set difference `packed`); the six tools read it
#         as the lexer does, because they include the list
#   M22 M21 with the six tools' 6.7.10 hand copies restored
#       → 8 FAIL: B0, C0 (no include + every hand row), and C8, C9, C10, C11, C12, F9 each
#         on `[#packed q] want code, got comment` — the drift this release removes
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp"; exit 1; }
trap 'rm -rf "$D"' EXIT

pass=0; fail=0; skipped=""
ulimit -c 0 2>/dev/null || true

# Compile $D/<name>.cyr. Sets `rc`; fails the axis loudly on an empty binary.
compile() {
    rc=0
    ( cd "$D" && "$CC" < "$1.cyr" > "$1.bin" 2> "$1.err" ) || rc=$?
    if [ "$rc" -eq 0 ] && [ ! -s "$D/$1.bin" ]; then
        printf '  FAIL: %s compiled to an EMPTY binary\n' "$1"
        fail=$((fail+1)); rc=99
    fi
    [ -s "$D/$1.bin" ] && chmod +x "$D/$1.bin"
    return 0
}

# ── Group A — the filing's table. Every row must compile and match its spaced twin.
printf '# ioctl numbers\nvar A = 42;\nsyscall(60, A);\n' > "$D/twin.cyr"
compile twin
if [ "$rc" -ne 0 ]; then
    printf '  FAIL: axis A0 — the spaced twin `# ioctl numbers` does not compile: %s\n' \
        "$(head -1 "$D/twin.err" | cut -c1-90)"
    fail=$((fail+1))
else
    got=0; ( "$D/twin.bin" ) || got=$?
    if [ "$got" = 42 ]; then
        printf '  ok: axis A0 — the spaced twin compiles and runs (exit 42)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis A0 — spaced twin exit=%s, want 42\n' "$got"
        fail=$((fail+1))
    fi
fi

ax=0
for row in 'ioctl numbers' 'allocator notes' 'inlined by hand' 'assertion holds' \
           'purely local' 'naked-eye check' 'iota' 'io(fd) reads a byte' \
           'naked(truth) hurts'; do
    ax=$((ax+1))
    printf '#%s\nvar A = 42;\nsyscall(60, A);\n' "$row" > "$D/a$ax.cyr"
    compile "a$ax"
    if [ "$rc" -ne 0 ]; then
        printf '  FAIL: axis A%s — `#%s` did not compile: %s\n' \
            "$ax" "$row" "$(grep -m1 error "$D/a$ax.err" | cut -c1-90)"
        fail=$((fail+1)); continue
    fi
    if ! cmp -s "$D/a$ax.bin" "$D/twin.bin"; then
        printf '  FAIL: axis A%s — `#%s` compiled, but not to the spaced twin'\''s bytes\n' \
            "$ax" "$row"
        fail=$((fail+1)); continue
    fi
    got=0; ( "$D/a$ax.bin" ) || got=$?
    if [ "$got" = 42 ]; then
        printf '  ok: axis A%s — `#%s` is a comment (binary == spaced twin)\n' "$ax" "$row"
        pass=$((pass+1))
    else
        printf '  FAIL: axis A%s — `#%s` exit=%s, want 42\n' "$ax" "$row" "$got"
        fail=$((fail+1))
    fi
    rm -f "$D/a$ax.bin"
done

# ── Axis B0 — census. Three independent counts of "how many attributes are there".
#    (a) the token table above LEXATTRWORD (`token NNN = HASH_*`)
#    (b) the `_lex_attr_is` rows in LEXATTRWORD — each one a word AND its boundary
#        check, so a row is a word the lexer arms (6.6.20: one list, shared by LEX and
#        the preprocessor's PP_LEXST_AT; it was ten inline byte chains, one
#        LEXATTRBOUND call site each)
#    (c) the probe table below
#    6.7.11: both (a) and (b) live in src/frontend/lex/attr.cyr, the pure file lex.cyr and the
#    six source-scanning tools include (axis C0).
LEXATTR=src/frontend/lex/attr.cyr
grep -oE 'token [0-9]+ = HASH_[A-Z_]+' "$LEXATTR" \
    | sed 's/.*HASH_//' | tr 'A-Z' 'a-z' | sort -u > "$D/census.txt"
ncensus=$(grep -c . "$D/census.txt" || true)
grep -oE '_lex_attr_is\(base, q, n, "[a-z_]+"' "$LEXATTR" \
    | sed 's/.*"\([a-z_]*\)"/\1/' | sort > "$D/rows.txt"
nbound=$(grep -c . "$D/rows.txt" || true)
PROBED='alloc assert deprecated inline io must_use naked pe_import pure regalloc'
for a in $PROBED; do printf '%s\n' "$a"; done | sort > "$D/probed.txt"
nprobed=$(grep -c . "$D/probed.txt" || true)
missing="$(comm -3 "$D/probed.txt" "$D/census.txt" | tr -d '\t' | tr '\n' ' ')$(comm -3 "$D/probed.txt" "$D/rows.txt" | tr -d '\t' | tr '\n' ' ')"
if [ "$ncensus" = "$nbound" ] && [ "$ncensus" = "$nprobed" ] && [ -z "$(printf '%s' "$missing" | tr -d ' ')" ]; then
    printf '  ok: axis B0 — %s attributes in lex/attr.cyr, %s LEXATTRWORD rows, %s probed\n' \
        "$ncensus" "$nbound" "$nprobed"
    pass=$((pass+1))
else
    printf '  FAIL: axis B0 — census mismatch: lex/attr.cyr lists %s, %s LEXATTRWORD rows, %s probed; set difference: %s\n' \
        "$ncensus" "$nbound" "$nprobed" "$missing"
    fail=$((fail+1))
fi

# Each attribute still arms. `want` is a string that must appear in the compiler's
# stderr (or `exit:N` for an exit code) and that a COMMENT can never produce.
arm() {
    ax=$1; want=$2; desc=$3
    printf '%b' "$4" > "$D/$ax.cyr"
    compile "$ax"
    case "$want" in
        exit:*)
            if [ "$rc" -ne 0 ]; then
                printf '  FAIL: axis %s — %s: did not compile: %s\n' \
                    "$ax" "$desc" "$(grep -m1 error "$D/$ax.err" | cut -c1-90)"
                fail=$((fail+1)); return 0
            fi
            got=0; ( "$D/$ax.bin" ) || got=$?
            if [ "$got" = "${want#exit:}" ]; then
                printf '  ok: axis %s — %s (exit %s)\n' "$ax" "$desc" "$got"
                pass=$((pass+1))
            else
                printf '  FAIL: axis %s — %s: exit=%s, want %s\n' \
                    "$ax" "$desc" "$got" "${want#exit:}"
                fail=$((fail+1))
            fi
            ;;
        *)
            if grep -qF "$want" "$D/$ax.err"; then
                printf '  ok: axis %s — %s\n' "$ax" "$desc"
                pass=$((pass+1))
            else
                printf '  FAIL: axis %s — %s: no "%s" in the diagnostics (%s)\n' \
                    "$ax" "$desc" "$want" "$(head -1 "$D/$ax.err" | cut -c1-70)"
                fail=$((fail+1))
            fi
            ;;
    esac
    rm -f "$D/$ax.bin"
}

arm B1 '#assert' '#assert still evaluates (a false assert is an error)' \
'#assert 1 == 2\nvar A = 42;\nsyscall(60, A);\n'
arm B2 'exit:7' '#regalloc still arms (same-line fn survives)' \
'#regalloc fn f(): i64 { return 7; }\nvar A = f();\nsyscall(60, A);\n'
arm B3 "is deprecated: old" '#deprecated("...") still warns at the call site' \
'#deprecated("old")\nfn f(): i64 { return 1; }\nvar A = f();\nsyscall(60, A);\n'
arm B4 '#must_use result' '#must_use still warns on a discarded result' \
'#must_use\nfn f(): i64 { return 1; }\nfn g(): i64 { f(); return 0; }\nvar A = g();\nsyscall(60, A);\n'
arm B5 '#pure fn calls #io fn' '#pure and #io still arm (the purity warning)' \
'#io\nfn w(): i64 { return 0; }\n#pure\nfn p(): i64 { w(); return 3; }\nvar A = p();\nsyscall(60, A);\n'
arm B6 '#pure fn calls #alloc fn' '#alloc still arms' \
'#alloc\nfn a1(): i64 { return 8; }\n#pure\nfn p(): i64 { a1(); return 3; }\nvar A = p();\nsyscall(60, A);\n'
arm B7 '#naked fn' '#naked still arms (return rejected in a naked body)' \
'#naked fn f(): i64 { return 7; }\nvar A = 1;\nsyscall(60, A);\n'
arm B8 '#inline ignored' '#inline still arms (the cannot-honour warning)' \
'#inline\nfn f(a, b, c, d, e, g, h): i64 { return a + b + c + h; }\nvar A = f(1,2,3,4,5,6,7);\nsyscall(60, A);\n'
# B9 uses the `(` form on purpose: it is the second attribute (with #deprecated)
# whose boundary byte is `(` rather than whitespace, so dropping that row from
# LEXATTRBOUND would turn every real `#pe_import("dll", "sym")` into a comment and
# silently drop the PE import table.
arm B9 'expected string, got number 3' '#pe_import( still arms (the `(` boundary)' \
'#pe_import(3)\nvar A = 42;\nsyscall(60, A);\n'
arm B10 "expected '('" '#pe_import arms at end of line too (the whitespace boundary)' \
'#pe_import\nvar A = 42;\nsyscall(60, A);\n'
# B11 is the DELIBERATE EXCEPTION, and it is an axis so that a later "no paren
# anywhere" tidy-up cannot make it silent. `#assert(8 == 9)` is plainly an assertion
# the author wrote, and reading it as a comment would DROP a compile-time check without
# a word. So `#assert` passes ap=1 like `#deprecated` and `#pe_import`, and stays loud.
# (6.7.2: #assert takes any const expression, so `(8 == 9)` is a parenthesised one now
# and the assertion FAILS by name; until 6.7.2 the `(` itself was refused.)
arm B11 '#assert failed' \
'#assert( stays a LOUD error rather than becoming a silent comment' \
'#assert(8 == 9)\nvar A = 42;\nsyscall(60, A);\n'

# ── Group C — the tools that scan cyrius source must take the same boundary as the lexer,
#    or a tool disagrees with the compiler about which `#` lines are comments. Since 6.7.11
#    they include the lexer's own list (src/frontend/lex/attr.cyr; C0 below).
build_tool() {
    "$CC" < "programs/$1.cyr" > "$D/$1" 2> "$D/$1.buildlog" || {
        printf '  FAIL: could not build %s\n' "$1"; fail=$((fail+1)); return 1; }
    [ -s "$D/$1" ] || { printf '  FAIL: %s built EMPTY\n' "$1"; fail=$((fail+1)); return 1; }
    chmod +x "$D/$1"
    return 0
}

printf '#ioctl notes here {\n#io(fd) reads a byte {\n#naked\nfn isr(): i64 { return 1; }\n' > "$D/tool.cyr"
printf '#naked fn isr(): i64 { return 1; }\n' > "$D/tool_attr.cyr"

if build_tool cyrlint; then
    out=$("$D/cyrlint" "$D/tool.cyr" 2>&1) || true
    if printf '%s' "$out" | grep -q '^0 warnings'; then
        printf '  ok: axis C1 — cyrlint reads `#ioctl notes here {` and `#io(fd) ... {` as comments\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis C1 — cyrlint warned on an attribute-prefixed comment: %s\n' \
            "$(printf '%s' "$out" | grep -m1 warning | cut -c1-90)"
        fail=$((fail+1))
    fi
    out=$("$D/cyrlint" "$D/tool_attr.cyr" 2>&1) || true
    if printf '%s' "$out" | grep -q '^0 warnings'; then
        printf '  ok: axis C3 — cyrlint still reads `#naked fn f() {` as an attribute\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis C3 — cyrlint lost the attribute reading: %s\n' \
            "$(printf '%s' "$out" | grep -m1 warning | cut -c1-90)"
        fail=$((fail+1))
    fi
fi

# C4/C5 — cyrdoc, the THIRD mirror reader. ⚠ This axis did not exist until the
# review round, although this gate's registration in programs/checks/main.cyr and
# the archived filing BOTH claimed it covered "all three mirror readers", and that
# claim was the stated reason for not putting the coverage in cyrlint_cross_line.sh
# where the filing's acceptance asked for it. cyrdoc's observable is different from
# cyrlint's and cyrfmt's: `_doc_attr_len` decides whether a `#` line above a fn is
# DOCUMENTATION (a comment) or an ATTRIBUTE, so an attribute-prefixed comment read
# as an attribute leaves the fn undocumented and `--check` exits 1.
if build_tool cyrdoc; then
    printf '#ioctl notes here {\nfn dd(): i64 { return 1; }\n' > "$D/doc_c.cyr"
    printf '#io(fd) reads a byte\nfn dd(): i64 { return 1; }\n' > "$D/doc_p.cyr"
    printf '# ioctl notes here {\nfn dd(): i64 { return 1; }\n' > "$D/doc_t.cyr"
    printf '#inline\nfn dd(): i64 { return 1; }\n' > "$D/doc_a.cyr"
    rcd=0; "$D/cyrdoc" --check "$D/doc_t.cyr" >/dev/null 2>&1 || rcd=$?
    rcc=0; "$D/cyrdoc" --check "$D/doc_c.cyr" >/dev/null 2>&1 || rcc=$?
    rcp=0; "$D/cyrdoc" --check "$D/doc_p.cyr" >/dev/null 2>&1 || rcp=$?
    if [ "$rcd" -ne 0 ]; then
        printf '  FAIL: axis C4 — the SPACED twin is not documentation to cyrdoc either (rc=%s); the axis would be vacuous\n' "$rcd"
        fail=$((fail+1))
    elif [ "$rcc" -eq 0 ] && [ "$rcp" -eq 0 ]; then
        printf '  ok: axis C4 — cyrdoc reads `#ioctl notes here {` and `#io(fd) ...` as documentation\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis C4 — cyrdoc read an attribute-prefixed comment as an attribute (word form rc=%s, paren form rc=%s)\n' \
            "$rcc" "$rcp"
        fail=$((fail+1))
    fi
    rca=0; "$D/cyrdoc" --check "$D/doc_a.cyr" >/dev/null 2>&1 || rca=$?
    if [ "$rca" -ne 0 ]; then
        printf '  ok: axis C5 — cyrdoc still reads a real `#inline` as an attribute (fn stays undocumented)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis C5 — cyrdoc lost the attribute reading: `#inline` counted as the fn'"'"'s doc comment\n'
        fail=$((fail+1))
    fi
fi

if build_tool cyrfmt; then
    rcf=0; "$D/cyrfmt" --check "$D/tool.cyr" >/dev/null 2>&1 || rcf=$?
    if [ "$rcf" -eq 0 ]; then
        printf '  ok: axis C2 — cyrfmt --check agrees the line is a comment\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis C2 — cyrfmt --check rejected an attribute-prefixed comment (rc=%s)\n' "$rcf"
        fail=$((fail+1))
    fi
fi

# C6/C7 — the cbt CLI, the FOURTH mirror reader (6.6.8). `cyrius coverage` now blanks the
# non-code bytes of every test (cbt/core.cyr `_src_blank_noncode`), and whether a `#` line
# is a comment or an attribute decides whether the names after it are REFERENCES: a comment
# read as an attribute counts the names in it (coverage reads high), an attribute read as a
# comment hides a real call (coverage reads low). Its attribute table is `_src_attr_len` /
# `_src_attr_bound`, so it takes the lexer's boundary like the three above.
cbt_ok=1
"$CC" < cbt/cyrius.cyr > "$D/cyrius" 2> "$D/cyrius.buildlog" || cbt_ok=0
[ -s "$D/cyrius" ] || cbt_ok=0
if [ "$cbt_ok" -eq 0 ]; then
    printf '  FAIL: could not build the cbt CLI (cbt/cyrius.cyr)\n'
    fail=$((fail+1))
else
    chmod +x "$D/cyrius"
    mkdir -p "$D/cov/src" "$D/cov/tests"
    printf 'fn c_word(): i64 { return 1; }\nfn c_paren(): i64 { return 2; }\nfn c_inline(): i64 { return 3; }\nfn c_dep(): i64 { return 4; }\n' > "$D/cov/src/m.cyr"
    printf '#ioctl c_word notes\n#io(fd) c_paren reads a byte\n#inline fn w1(): i64 { return c_inline(); }\n#deprecated("x") fn w2(): i64 { return c_dep(); }\n' > "$D/cov/tests/t.tcyr"
    ( cd "$D/cov" && "$D/cyrius" -v coverage ) > "$D/cov.out" 2>&1 || true
    if ! grep -q 'Functions referenced: [0-9]*/4 ' "$D/cov.out"; then
        printf '  FAIL: axes C6/C7 — the cbt CLI did not measure the 4-fn fixture: %s\n' \
            "$(grep -m1 -E 'error|referenced' "$D/cov.out" | cut -c1-90)"
        fail=$((fail+1))
    else
        if grep -qx '  src/m.cyr: c_word' "$D/cov.out" && grep -qx '  src/m.cyr: c_paren' "$D/cov.out"; then
            printf '  ok: axis C6 — cyrius coverage reads `#ioctl ...` and `#io(fd) ...` as COMMENTS (their names are not references)\n'
            pass=$((pass+1))
        else
            printf '  FAIL: axis C6 — cyrius coverage read an attribute-prefixed comment as code, so a name in it counted as a reference\n'
            fail=$((fail+1))
        fi
        if grep -q ': c_inline$' "$D/cov.out" || grep -q ': c_dep$' "$D/cov.out"; then
            printf '  FAIL: axis C7 — cyrius coverage read a real `#inline` / `#deprecated(` as a comment and hid the call after it\n'
            fail=$((fail+1))
        else
            printf '  ok: axis C7 — a real `#inline` / `#deprecated("x")` stays code (the call after it counts)\n'
            pass=$((pass+1))
        fi
    fi
fi

# ── C0 + C8..C12 (6.7.11) — ONE LIST, NOT SIX COPIES. The six tools that scan cyrius source
#    (cyrlint, cyrfmt, cyrdoc, cbt/srcscan.cyr — the CLI and cyrius-lsp —, cyrius_api_surface
#    and cyaudit) each carried a hand-copied ten-row table of the lexer's attribute words, and
#    only cyaudit's was held to LEXATTRWORD; a word added to the lexer would have left five of
#    them reading its line as a comment. They now INCLUDE src/frontend/lex/attr.cyr.
#    C0 is the census: each of the six includes it (a column-0 directive) and none carries a
#    hand row of its own — a `"#<word>"` literal (the memeq form) or a `"<word>", 0|1)` row
#    (the _attr_is form) for any word DERIVED from LEXATTRWORD's rows.
#    C8..C12 (and F9 for api-surface) probe EVERY derived word through each tool in three
#    forms: `#<w> q` (an attribute: code), `#<w>(q)` (code only where the row passes ap=1 —
#    `(` ends only #assert, #deprecated and #pe_import) and `#<w>x q` (a comment). The
#    expected reading is derived from the row, never from the tool.
TOOLS6='programs/cyrlint.cyr programs/cyrfmt.cyr programs/cyrdoc.cyr cbt/srcscan.cyr programs/cyrius_api_surface.cyr programs/cyaudit.cyr'
grep -oE '_lex_attr_is\(base, q, n, "[a-z_]+", [01]\)' "$LEXATTR" \
    | sed 's/.*"\([a-z_]*\)", \([01]\))/\1 \2/' > "$D/wordap.txt"
nwords=$(grep -c . "$D/wordap.txt" || true)
c0bad=""
for t in $TOOLS6; do
    grep -qE '^include "src/frontend/lex/attr\.cyr"' "$t" || c0bad="$c0bad $t:no-include"
    while read -r w ap; do
        hits=$(grep -nE "\"#$w\"|\"$w\", [01]\\)" "$t" | cut -d: -f1 | paste -sd, - || true)
        [ -z "$hits" ] || c0bad="$c0bad $t:$hits(#$w)"
    done < "$D/wordap.txt"
done
if [ "$nwords" -lt 10 ]; then
    printf '  FAIL: axis C0 — only %s rows derived from LEXATTRWORD (want >= 10): the derivation is broken\n' "$nwords"
    fail=$((fail+1))
elif [ -z "$c0bad" ]; then
    printf '  ok: axis C0 — the six tools include src/frontend/lex/attr.cyr and carry no hand row of the %s words\n' "$nwords"
    pass=$((pass+1))
else
    printf '  FAIL: axis C0 — a tool holds its own attribute list or lacks the include:%s\n' "$c0bad"
    fail=$((fail+1))
fi

# The probe forms: `fhead <word> <form>` prints the line head; `fwant <ap> <form>` the reading
# the lexer gives it (code / comment).
fhead() {
    case "$2" in
        s) printf '#%s q' "$1" ;;
        p) printf '#%s(q)' "$1" ;;
        x) printf '#%sx q' "$1" ;;
    esac
}
fwant() {
    case "$2" in
        s) echo code ;;
        p) if [ "$1" = 1 ]; then echo code; else echo comment; fi ;;
        x) echo comment ;;
    esac
}
# dprobe <axis> <label> <fn>: run `<fn> <word> <form>` (prints code / comment / anything else)
# for every derived word and form; the axis fails listing each probe that disagrees.
dprobe() {
    dax=$1; dlabel=$2; dfn=$3
    dbad=""; dn=0
    while read -r w ap; do
        for fm in s p x; do
            dn=$((dn+1))
            dgot=$("$dfn" "$w" "$fm")
            dexp=$(fwant "$ap" "$fm")
            [ "$dgot" = "$dexp" ] || dbad="$dbad [$(fhead "$w" "$fm")] want $dexp, got $dgot;"
        done
    done < "$D/wordap.txt"
    if [ "$dn" -lt 30 ]; then
        printf '  FAIL: axis %s — %s: only %s probes ran (want 3 per word, >= 30)\n' "$dax" "$dlabel" "$dn"
        fail=$((fail+1))
    elif [ -z "$dbad" ]; then
        printf '  ok: axis %s — %s: all %s derived probes read as the lexer reads them\n' "$dax" "$dlabel" "$dn"
        pass=$((pass+1))
    else
        printf '  FAIL: axis %s — %s:%s\n' "$dax" "$dlabel" "$dbad"
        fail=$((fail+1))
    fi
}
mkdir -p "$D/dp"
# cyrlint: the `{` after the head is counted only on a code line, so the `}` two lines down
# is unmatched (a warning) exactly when the head reads as a comment.
dp_lint() {
    printf '%s {\n    x;\n}\n' "$(fhead "$1" "$2")" > "$D/dp/l.cyr"
    if timeout 10 "$D/cyrlint" "$D/dp/l.cyr" < /dev/null 2>&1 | grep -q '^0 warnings'; then echo code; else echo comment; fi
}
# cyrfmt --check: on a code line the `{` indents the next line, so `    x;` is canonical
# (rc 0); on a comment line it is not (rc 1).
dp_fmt() {
    printf '%s {\n    x;\n}\n' "$(fhead "$1" "$2")" > "$D/dp/f.cyr"
    drc=0; timeout 10 "$D/cyrfmt" --check "$D/dp/f.cyr" < /dev/null > /dev/null 2>&1 || drc=$?
    case "$drc" in 0) echo code ;; 1) echo comment ;; *) echo "rc=$drc" ;; esac
}
# cyrdoc --check: a comment line above a fn documents it (rc 0); an attribute does not (rc 1).
dp_doc() {
    printf '%s\nfn dd(): i64 { return 1; }\n' "$(fhead "$1" "$2")" > "$D/dp/d.cyr"
    drc=0; timeout 10 "$D/cyrdoc" --check "$D/dp/d.cyr" < /dev/null > /dev/null 2>&1 || drc=$?
    case "$drc" in 0) echo comment ;; 1) echo code ;; *) echo "rc=$drc" ;; esac
}
# cyaudit vet: on a code line the string opened after the head closes on the next line, so the
# include below it is a directive (MISSING); on a comment line the next line's quote opens a
# string that swallows the include (no dependencies).
dp_audit() {
    printf '%s 1 == 1, "x\ny"\ninclude "lib/missing_mod.cyr"\n' "$(fhead "$1" "$2")" > "$D/dp/a.cyr"
    ( cd "$D/dp" && timeout 10 "$D/cyaudit" vet a.cyr ) < /dev/null > "$D/dp/a.out" 2>&1 || true
    if grep -qE 'MISSING +lib/missing_mod.cyr' "$D/dp/a.out"; then echo code
    elif grep -q 'no dependencies' "$D/dp/a.out"; then echo comment
    else echo "other: $(head -1 "$D/dp/a.out" | cut -c1-40)"; fi
}
[ -x "$D/cyrlint" ] && dprobe C8 'cyrlint (_lx_attr_len)' dp_lint
[ -x "$D/cyrfmt" ] && dprobe C9 'cyrfmt --check (_cf_attr_len)' dp_fmt
[ -x "$D/cyrdoc" ] && dprobe C10 'cyrdoc --check (_doc_attr_len)' dp_doc
if build_tool cyaudit; then dprobe C12 'cyaudit vet (_au_attr_len)' dp_audit; fi
# C11 — srcscan, through `cyrius coverage`: a name on a code line is a reference, a name on a
# comment line is not. One project, one fn per probe; the probe's `q` is that fn's name.
if [ "$cbt_ok" -eq 1 ]; then
    rm -rf "$D/dcov"; mkdir -p "$D/dcov/src" "$D/dcov/tests"
    : > "$D/dcov/src/m.cyr"; : > "$D/dcov/tests/t.tcyr"
    while read -r w ap; do
        for fm in s p x; do
            printf 'fn c_%s_%s(): i64 { return 1; }\n' "$w" "$fm" >> "$D/dcov/src/m.cyr"
            fhead "$w" "$fm" | sed "s/q/c_${w}_${fm}/" >> "$D/dcov/tests/t.tcyr"
            printf ' notes\n' >> "$D/dcov/tests/t.tcyr"
        done
    done < "$D/wordap.txt"
    ( cd "$D/dcov" && "$D/cyrius" -v coverage ) < /dev/null > "$D/dcov.out" 2>&1 || true
    dp_cov() {
        if ! grep -q 'Functions referenced: ' "$D/dcov.out"; then echo "no-measure"
        elif grep -qx "  src/m.cyr: c_$1_$2" "$D/dcov.out"; then echo comment
        else echo code; fi
    }
    dprobe C11 'cyrius coverage (srcscan _src_attr_len)' dp_cov
fi

# ── Group D — THE SAME ROOT CAUSE IN THE PREPROCESSOR (v6.6.6, review round).
#    LEXATTRBOUND fixed the lexer's `#` branch. Two more `#`-name probes in
#    src/frontend/lex/pp.cyr matched a byte PREFIX with no boundary, and there the
#    failure is SILENT rather than a diagnostic: `#host_onlyish note` marked a module
#    host-only (breaking every bare-metal build that included it) and
#    `#derive(Serialize)x note` armed the derive machinery and CHANGED THE EMITTED
#    BINARY. Both are scored against a spaced twin, as group A is.

# D1/D2 — PP_IS_HOST_ONLY. A CYRIUS_KERNEL build is a bare-metal ELF, so these axes
# compare BYTES and exit codes of the COMPILER, never run the output.
mkdir -p "$D/ho"
printf 'include "m.cyr"\nvar A = hf();\nsyscall(60, A);\n' > "$D/ho/e.cyr"
ho_build() {
    printf '%b' "$2" > "$D/ho/m.cyr"
    horc=0
    ( cd "$D/ho" && CYRIUS_KERNEL=1 "$CC" < e.cyr > "$1.bin" 2> "$1.err" ) || horc=$?
}
ho_build hosp '# host_onlyish note\nfn hf(): i64 { return 7; }\n'
if [ "$horc" -ne 0 ]; then
    printf '  FAIL: axis D1 — the spaced twin `# host_onlyish` does not build: %s\n' \
        "$(head -1 "$D/ho/hosp.err" | cut -c1-90)"
    fail=$((fail+1))
else
    ho_build hoat '#host_onlyish note\nfn hf(): i64 { return 7; }\n'
    if [ "$horc" -ne 0 ]; then
        printf '  FAIL: axis D1 — `#host_onlyish note` (a COMMENT) refused the bare-metal build: %s\n' \
            "$(head -1 "$D/ho/hoat.err" | cut -c1-90)"
        fail=$((fail+1))
    elif cmp -s "$D/ho/hoat.bin" "$D/ho/hosp.bin"; then
        printf '  ok: axis D1 — `#host_onlyish note` is a comment (bytes == spaced twin)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis D1 — `#host_onlyish note` built, but not to the spaced twin'"'"'s bytes\n'
        fail=$((fail+1))
    fi
fi
ho_build hoarm '#host_only\nfn hf(): i64 { return 7; }\n'
if [ "$horc" -ne 0 ] && grep -q 'host-only module' "$D/ho/hoarm.err"; then
    printf '  ok: axis D2 — a real `#host_only` module is still refused under CYRIUS_KERNEL\n'
    pass=$((pass+1))
else
    printf '  FAIL: axis D2 — `#host_only` no longer arms (rc=%s): %s\n' \
        "$horc" "$(head -1 "$D/ho/hoarm.err" | cut -c1-70)"
    fail=$((fail+1))
fi

# D3 — `#derive(Serialize)`. The comment form must be byte-identical to its spaced twin; on the
# defect it COMPILED TOO, just to different bytes, so rc alone would not have caught it.
printf '# derive(Serialize)x note\nstruct P { a: i64 }\nvar A = 42;\nsyscall(60, A);\n' > "$D/dvsp.cyr"
printf '#derive(Serialize)x note\nstruct P { a: i64 }\nvar A = 42;\nsyscall(60, A);\n' > "$D/dvat.cyr"
compile dvsp
if [ "$rc" -ne 0 ]; then
    printf '  FAIL: axis D3 — the spaced twin `# derive(Serialize)x` does not compile\n'
    fail=$((fail+1))
else
    compile dvat
    if [ "$rc" -ne 0 ]; then
        printf '  FAIL: axis D3 — `#derive(Serialize)x note` did not compile: %s\n' \
            "$(grep -m1 error "$D/dvat.err" | cut -c1-90)"
        fail=$((fail+1))
    elif cmp -s "$D/dvat.bin" "$D/dvsp.bin"; then
        printf '  ok: axis D3 — `#derive(Serialize)x note` is a comment (binary == spaced twin)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis D3 — `#derive(Serialize)x note` armed the derive (binary != spaced twin)\n'
        fail=$((fail+1))
    fi
fi

# D4/D5 — #derive(accessors), by the generated getters rather than by bytes: the
# comment form must leave `P_a` UNDEFINED, the real form must run.
accbody='struct P { a: i64; b: i64; }\nvar p[2];\nfn main() { P_set_a(&p, 20); P_set_b(&p, 22); syscall(60, P_a(&p) + P_b(&p)); }\n'
printf "#derive(accessors)x note\n$accbody" > "$D/dacc0.cyr"
printf "#derive(accessors)\n$accbody" > "$D/dacc1.cyr"
rc=0; ( cd "$D" && "$CC" < dacc0.cyr > dacc0.bin 2> dacc0.err ) || rc=$?
if [ "$rc" -ne 0 ] && grep -q "undefined function 'P_a'" "$D/dacc0.err"; then
    printf '  ok: axis D4 — `#derive(accessors)x note` does not generate accessors\n'
    pass=$((pass+1))
else
    printf '  FAIL: axis D4 — a comment armed #derive(accessors) (compiler rc=%s)\n' "$rc"
    fail=$((fail+1))
fi
compile dacc1
if [ "$rc" -ne 0 ]; then
    printf '  FAIL: axis D5 — a real `#derive(accessors)` did not compile: %s\n' \
        "$(grep -m1 error "$D/dacc1.err" | cut -c1-90)"
    fail=$((fail+1))
else
    got=0; ( "$D/dacc1.bin" ) || got=$?
    if [ "$got" = 42 ]; then
        printf '  ok: axis D5 — a real `#derive(accessors)` still arms (exit 42)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis D5 — #derive(accessors) stopped arming: exit=%s, want 42\n' "$got"
        fail=$((fail+1))
    fi
fi
rm -f "$D/dacc1.bin" "$D/dacc0.bin" "$D/dvat.bin" "$D/dvsp.bin"

# D6 — programs/cyrius_api_surface.cyr, which lists the synthesized accessors: it copied the
# compiler's derive detection, the missing boundary with it, until 6.7.23 (DERIVE_LINE is
# both's now). Expected is computed a different way again: the comment form's
# snapshot must equal the snapshot of a file carrying NO derive line at all.
if build_tool cyrius_api_surface; then
    api_snap() {
        rm -rf "$D/api"; mkdir -p "$D/api/src" "$D/api/lib"
        printf "$1" > "$D/api/src/m.cyr"
        ( cd "$D/api" && "$D/cyrius_api_surface" --update --snapshot="$2" ) >/dev/null 2>&1 || true
    }
    apibody='struct P { a: i64; b: i64; }\nfn keep(): i64 { return 1; }\n'
    api_snap "$apibody"                          "$D/none.snap"
    api_snap "#derive(accessors)x note\n$apibody" "$D/cmt.snap"
    api_snap "#derive(accessors)\n$apibody"       "$D/arm.snap"
    nnone=$(grep -c . "$D/none.snap" 2>/dev/null || echo 0)
    narm=$(grep -c . "$D/arm.snap" 2>/dev/null || echo 0)
    if [ "$narm" -le "$nnone" ]; then
        printf '  FAIL: axis D6 — api-surface no longer lists derived accessors (%s vs %s entries)\n' \
            "$narm" "$nnone"
        fail=$((fail+1))
    elif cmp -s "$D/cmt.snap" "$D/none.snap"; then
        printf '  ok: axis D6 — api-surface reads `#derive(accessors)x note` as a comment (%s entries, armed %s)\n' \
            "$nnone" "$narm"
        pass=$((pass+1))
    else
        printf '  FAIL: axis D6 — api-surface listed accessors for a COMMENT: %s\n' \
            "$(comm -13 "$D/none.snap" "$D/cmt.snap" | tr '\n' ' ')"
        fail=$((fail+1))
    fi
fi

# ── Group E — the THREE remaining unbounded probes in the same file (v6.6.6 bite
#    5h). ISELSE already carried a word boundary inline; ISENDIF, ISENDPLAT and
#    ISSRCLINE did not, and all three fail silently: `#endifoo note` — a COMMENT —
#    CLOSED a conditional, so code inside a skipped `#ifdef` was compiled in with
#    no diagnostic, and `#@srclinex 10` shifted every diagnostic in the file by a
#    line. Scored against the spaced twin, the same way group A is.

# Compare $1.cyr against its twin $1_t.cyr: same compiler rc and same first error.
twin_axis() {
    ax=$1; desc=$2
    rcu=0; ( cd "$D" && "$CC" < "$ax.cyr" > "$ax.bin" 2> "$ax.err" ) || rcu=$?
    rct=0; ( cd "$D" && "$CC" < "${ax}_t.cyr" > "${ax}_t.bin" 2> "${ax}_t.err" ) || rct=$?
    gu=$(head -1 "$D/$ax.err" | cut -c1-60); gt=$(head -1 "$D/${ax}_t.err" | cut -c1-60)
    if [ "$rcu" = "$rct" ] && [ "$gu" = "$gt" ]; then
        printf '  ok: axis %s — %s (matches its spaced twin: rc=%s)\n' "$ax" "$desc" "$rcu"
        pass=$((pass+1))
    else
        printf '  FAIL: axis %s — %s: unspaced rc=%s [%s], twin rc=%s [%s]\n' \
            "$ax" "$desc" "$rcu" "$gu" "$rct" "$gt"
        fail=$((fail+1))
    fi
    rm -f "$D/$ax.bin" "$D/${ax}_t.bin"
}

printf '#ifdef NOPE_XYZ\nvar A = 1;\n#endifoo note\nvar A = 42;\n#endif\nsyscall(60, A);\n'  > "$D/E1.cyr"
printf '#ifdef NOPE_XYZ\nvar A = 1;\n# endifoo note\nvar A = 42;\n#endif\nsyscall(60, A);\n' > "$D/E1_t.cyr"
twin_axis E1 '`#endifoo note` does not close a skipped #ifdef'

# E2 — the arm axis: a real #endif must still RESUME the skipped region, or
# everything after it stays swallowed and E1 passes for the wrong reason.
printf '#ifdef NOPE_XYZ\nvar Z = UNDEFINED_THING;\n#endif\nvar A = 7;\nsyscall(60, A);\n' > "$D/E2.cyr"
compile E2
if [ "$rc" -ne 0 ]; then
    printf '  FAIL: axis E2 — a real `#endif` no longer closes the block: %s\n' \
        "$(grep -m1 error "$D/E2.err" | cut -c1-80)"
    fail=$((fail+1))
else
    got=0; ( "$D/E2.bin" ) || got=$?
    if [ "$got" = 7 ]; then
        printf '  ok: axis E2 — a real `#endif` still closes the block (exit 7)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis E2 — #endif stopped arming: exit=%s, want 7\n' "$got"
        fail=$((fail+1))
    fi
fi
rm -f "$D/E2.bin"

# E3/E4 — #endplat. Written so the answer does not depend on the host arch: one
# #ifplat block is taken and the other skipped whichever way round it runs.
printf '#ifplat aarch64\nvar Q = 1;\n#endplatx note\nvar R = UNDEFINED_THING_X;\n#endplat\nvar B = 7;\nsyscall(60, B);\n'  > "$D/E3.cyr"
printf '#ifplat aarch64\nvar Q = 1;\n# endplatx note\nvar R = UNDEFINED_THING_X;\n#endplat\nvar B = 7;\nsyscall(60, B);\n' > "$D/E3_t.cyr"
twin_axis E3 '`#endplatx note` does not close an #ifplat'

printf '#ifplat x86\nvar A = 5;\n#endplat\n#ifplat aarch64\nvar A = 5;\n#endplat\nvar B = 7;\nsyscall(60, B);\n' > "$D/E4.cyr"
compile E4
if [ "$rc" -ne 0 ]; then
    printf '  FAIL: axis E4 — a real `#endplat` no longer closes the block: %s\n' \
        "$(grep -m1 error "$D/E4.err" | cut -c1-80)"
    fail=$((fail+1))
else
    got=0; ( "$D/E4.bin" ) || got=$?
    if [ "$got" = 7 ]; then
        printf '  ok: axis E4 — a real `#endplat` still closes the block (exit 7)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis E4 — #endplat stopped arming: exit=%s, want 7\n' "$got"
        fail=$((fail+1))
    fi
fi
rm -f "$D/E4.bin"

# E5/E6 — #@srcline. The observable is the LINE NUMBER in a diagnostic, so the
# comment form must report its twin's line and the real directive must not.
printf '#@srclinex 10\nvar BAD = UNDEFINED_X;\n'  > "$D/E5.cyr"
printf '# @srclinex 10\nvar BAD = UNDEFINED_X;\n' > "$D/E5_t.cyr"
twin_axis E5 '`#@srclinex 10` does not shift the diagnostic line'

printf '#@srcline 10\nvar BAD = UNDEFINED_X;\n'  > "$D/E6.cyr"
printf '# @srcline 10\nvar BAD = UNDEFINED_X;\n' > "$D/E6_t.cyr"
( cd "$D" && "$CC" < "E6.cyr"   > /dev/null 2> "E6.err" )   || true
( cd "$D" && "$CC" < "E6_t.cyr" > /dev/null 2> "E6_t.err" ) || true
l6=$(head -1 "$D/E6.err" | sed -n 's/^error:<source>:\([0-9]*\):.*/\1/p')
l6t=$(head -1 "$D/E6_t.err" | sed -n 's/^error:<source>:\([0-9]*\):.*/\1/p')
if [ -n "$l6" ] && [ -n "$l6t" ] && [ "$l6" != "$l6t" ]; then
    printf '  ok: axis E6 — a real `#@srcline` still arms (line %s vs the comment form'"'"'s %s)\n' "$l6" "$l6t"
    pass=$((pass+1))
else
    printf '  FAIL: axis E6 — #@srcline stopped arming: real=[%s] comment=[%s]\n' "$l6" "$l6t"
    fail=$((fail+1))
fi

# ── Group F — the FIFTH mirror (6.6.10): programs/cyrius_api_surface.cyr's line reader
#    had no attribute knowledge. Its declaration test wanted `fn ` at the first non-blank,
#    so a SAME-LINE `#inline fn` / `#regalloc fn` / `#deprecated("x") fn` / `async fn` was
#    never public surface; and its brace scan read the attribute's `#` as a comment, which
#    skipped the attributed fn's `{` while its `}` still counted — depth -1, and EVERY later
#    fn in the file vanished from the snapshot. Separately, an unreadable source was
#    skipped and one at the 2 MiB read cap scanned truncated, both at rc 0 under --update.
#    ⭐ The oracle is the COMPILER: each fixture must compile and name the listed fns
#    (CYRIUS_DCE_VERBOSE lists every emitted-but-uncalled fn), so an expected list cannot
#    drift from what the language accepts.
if [ -x "$D/cyrius_api_surface" ] || build_tool cyrius_api_surface; then
    # fsnap <name> <printf-fmt>: the tool's snapshot of a one-file project, names only.
    fsnap() {
        rm -rf "$D/apif"; mkdir -p "$D/apif/src" "$D/apif/lib"
        printf "$2" > "$D/apif/src/f.cyr"
        frc=0
        ( cd "$D/apif" && "$D/cyrius_api_surface" --update --scope=project --snapshot="$D/$1.snap" ) \
            > "$D/$1.out" 2>&1 || frc=$?
        sed 's/.*:://; s|/.*||' "$D/$1.snap" 2>/dev/null | sort | paste -sd' ' -
    }
    # femit <name> <printf-fmt> [env]: the fns the COMPILER emits for the same source.
    femit() {
        printf "$2" > "$D/$1.cyr"
        ( cd "$D" && env ${3:-X_=1} CYRIUS_DCE_VERBOSE=1 "$CC" < "$1.cyr" > /dev/null 2> "$1.dce" ) || true
        sed -n 's/^  dead: \([A-Za-z0-9_]*\)$/\1/p' "$D/$1.dce" | sort | paste -sd' ' -
    }
    # fsyms <name> <printf-fmt>: every fn the compiler emitted (its CYRIUS_SYMS dump, written after an error
    # too) — the oracle for a fixture that does not compile: 6.7.20 prints no dead-code note after an error
    # (dce_note_not_after_error.sh), so femit reads [] there. `$` names are the compiler's own.
    fsyms() {
        printf "$2" > "$D/$1.cyr"
        rm -f "$D/$1.syms"
        ( cd "$D" && CYRIUS_SYMS="$D/$1.syms" "$CC" < "$1.cyr" > /dev/null 2> "$1.dce" ) || true
        awk 'NF == 2 && index($2, "$") == 0 { print $2 }' "$D/$1.syms" 2>/dev/null | sort | paste -sd' ' -
    }
    faxis() {   # faxis <id> <label> <want> <got>
        if [ "$3" = "$4" ]; then printf '  ok: axis %s — %s (%s)\n' "$1" "$2" "$4"; pass=$((pass+1))
        else printf '  FAIL: axis %s — %s: want [%s], got [%s]\n' "$1" "$2" "$3" "$4"; fail=$((fail+1)); fi
    }
    F1='fn f_before() { return 0; }\n#inline fn f_inl(a) { return a; }\n#regalloc fn f_ra(a) { return a; }\n#deprecated("use f_new() instead") fn f_old(a, b) { return a; }\n#must_use pub fn f_mu() { return 0; }\npub #inline fn f_pi() { return 0; }\nfn f_last() { return 0; }\n'
    faxis F1 'same-line attributed fns are public surface' "$(femit F1 "$F1")" "$(fsnap F1 "$F1")"
    F2='fn f_before() { return 0; }\n#inline fn f_mid() {\n    return 1;\n}\nfn f_after() { return 2; }\nfn f_later(a) { return a; }\n'
    faxis F2 'a MULTI-LINE #inline fn no longer drops every later fn' "$(femit F2 "$F2")" "$(fsnap F2 "$F2")"
    # 6.7.20: f_nk's body is an `asm` block (iretq). It was `return 1;`, refused in a #naked fn ("body must end
    # in asm"), so F3 read the dead list a FAILED compile printed — none since 6.7.20.
    F3='fn f_before() { return 0; }\n#naked fn f_nk() {\n    asm { 0x48; 0xCF; }\n}\n#deprecated("x") fn f_dep(a) {\n    return a;\n}\nfn f_after() { return 2; }\n'
    faxis F3 'multi-line #naked and #deprecated("x") fns, then a later fn' "$(femit F3 "$F3")" "$(fsnap F3 "$F3")"
    # 6.6.11: the compiler is the oracle here too. Until 6.6.11 the dead list never named the
    # fn AFTER an async fn: `_async_emit_constructor` emitted a skip-jmp outside every fn's
    # range, which the DCE seed pass took as a root for the next fn, so this axis carried a
    # literal list. The jmp is gone; the fixture's `include "lib/alloc.cyr"` adds lib fns
    # to the dead list, so only `f_*` is compared. The include resolves from $D: link the
    # TREE's lib there (without it, it fell through to the live store's lib).
    # Mutation: restore the EJMP0/EPATCH pair in _async_emit_constructor -> F4 RED
    # (the compiler's list loses f_after).
    ln -sfn "$ROOT/lib" "$D/lib"
    F4='include "lib/alloc.cyr"\nfn f_before() { return 0; }\nasync fn f_fut(a) {\n    return a;\n}\nfn f_after() { return 2; }\n'
    F4E=$(femit F4 "$F4" CYRIUS_ASYNC=1 | tr ' ' '\n' | grep '^f_' | paste -sd' ' -)
    rm -f "$D/lib"
    faxis F4 'an async fn and the fn after it are public surface' "$F4E" "$(fsnap F4 'fn f_before() { return 0; }\nasync fn f_fut(a) {\n    return a;\n}\nfn f_after() { return 2; }\n')"
    faxis F4b 'ANTI-VACUOUS: the compiler emits all three f_ fns' "f_after f_before f_fut" "$F4E"
    # ANTI-VACUOUS: a COMMENT that only starts like an attribute still hides its `{` — the
    # attribute skip must not turn `#ioctl notes {` into code (depth 1 would drop f_after).
    F5='fn f_before() { return 0; }\n#ioctl notes {\n#io(fd) reads {\nfn f_after() { return 2; }\n'
    faxis F5 'ANTI-VACUOUS: `#ioctl notes {` / `#io(fd) reads {` stay comments' "$(femit F5 "$F5")" "$(fsnap F5 "$F5")"
    # F8 (6.7.3) — the `#derive` body walk (_asf_body_close) reads an attribute line as CODE, as
    # the compiler's copy loop does (PP_PARSE_STRUCT_DEF walks with PP_LEXST_AT): the string it
    # opens hides the `}` and the `fn ghost` line below it. The parser then refuses the build —
    # an attribute is not a field — but the PP has already emitted the derive fns, and the DCE
    # list names exactly which. No VALID program tells the two walks apart (an attribute in a
    # derive body never compiles), so this keeps the tool in step on the input it can meet.
    F8='#derive(accessors)\nstruct gh {\n    a;\n    #assert 1 == 1, "x\n}\nfn ghost(q) { return q; }\n"\n}\nfn after_two(x) { return x; }\n'
    F8E=$(fsyms F8 "$F8")
    faxis F8 'an attribute line in a #derive body is code: the body closes where the compiler closes it' "$F8E" "$(fsnap F8 "$F8")"
    faxis F8b 'ANTI-VACUOUS: the compiler emits the accessors and after_two, and no ghost' "after_two gh_a gh_set_a" "$F8E"
    # F9 (6.7.11) — every word DERIVED from LEXATTRWORD's rows, in the three probe forms of
    # C8..C12, through the `#derive` scan: a code line's `"` opens a string, which hides the `#derive` after
    # it, a comment line's does not. (A `{` did this job until 6.7.22: a `#derive` counts at any depth now, and
    # the fns a file declares are cbt/srcscan.cyr's to read.) One module per probe, so a file's open string
    # cannot leak into the next.
    rm -rf "$D/apid"; mkdir -p "$D/apid/src" "$D/apid/lib"
    while read -r w ap; do
        for fm in s p x; do
            printf 'fn f_before() { return 0; }\n%s "\n#derive(accessors)\nstruct f { after; }\n' "$(fhead "$w" "$fm")" \
                > "$D/apid/src/p_${w}_${fm}.cyr"
        done
    done < "$D/wordap.txt"
    ( cd "$D/apid" && "$D/cyrius_api_surface" --update --scope=project --snapshot="$D/F9.snap" ) \
        < /dev/null > "$D/F9.out" 2>&1 || true
    dp_asf() {
        if ! grep -qx "p_$1_$2::f_before/0" "$D/F9.snap" 2>/dev/null; then echo "unscanned"
        elif grep -qx "p_$1_$2::f_after/1" "$D/F9.snap"; then echo comment
        else echo code; fi
    }
    dprobe F9 'api-surface #derive scan (_asf_attr_len)' dp_asf
    # F6/F7 — a source is scanned WHOLE, or it is an error by name: never a short snapshot.
    rm -rf "$D/apir"; mkdir -p "$D/apir/src" "$D/apir/lib"
    printf 'fn f_x() { return 0; }\n' > "$D/apir/src/x.cyr"
    printf 'fn f_y() { return 0; }\n' > "$D/apir/src/y.cyr"
    chmod 000 "$D/apir/src/y.cyr"
    if [ -r "$D/apir/src/y.cyr" ]; then
        printf '  skip: axis F6 — could not run: this user can read a mode-000 file (root)\n'
        skipped="F6 (root can read a mode-000 file)"
    else
        frc=0
        ( cd "$D/apir" && "$D/cyrius_api_surface" --update --scope=project --snapshot="$D/F6.snap" ) > "$D/F6.out" 2>&1 || frc=$?
        faxis F6 'an UNREADABLE source is an error by name (rc 3)' "3 1" "$frc $(grep -c 'cannot read source file: src/y.cyr' "$D/F6.out")"
    fi
    chmod 644 "$D/apir/src/y.cyr"
    { printf 'fn f_x2() { return 0; }\n'; i=0; while [ "$i" -lt 34000 ]; do printf '# padding padding padding padding padding padding padding pad\n'; i=$((i + 1)); done; printf 'fn f_tail() { return 0; }\n'; } > "$D/apir/src/big.cyr"
    frc=0
    ( cd "$D/apir" && "$D/cyrius_api_surface" --update --scope=project --snapshot="$D/F7.snap" ) > "$D/F7.out" 2>&1 || frc=$?
    # 6.7.19: the tool's fixed 2 MiB buffer (an error by name at the cap since 6.6.10) is a buffer
    # that grows to the file, so a source past 2 MiB is scanned to its LAST fn at rc 0 — mabda
    # 4.5.3's 2.66 MB bundle made the cap refuse the stdlib's own snapshot. CHANGELOG [6.7.19]
    faxis F7 "a source past 2 MiB ($(wc -c < "$D/apir/src/big.cyr" | tr -d ' ') B) is scanned whole: rc 0, its first and last fn listed" "0 1 1" "$frc $(grep -cx 'big::f_x2/0' "$D/F7.snap" 2>/dev/null) $(grep -cx 'big::f_tail/0' "$D/F7.snap" 2>/dev/null)"
fi

if [ "$fail" -gt 0 ]; then
    printf 'FAIL: lexer-attribute-word-boundary — %s of %s axes failed\n' "$fail" "$((pass+fail))"
    exit 1
fi
# 6.6.11: an axis that could not run is a SKIP (exit 77), not a pass — a failure still wins.
if [ -n "$skipped" ]; then
    printf 'SKIP: lexer-attribute-word-boundary — %s/%s axes green, not run: %s\n' "$pass" "$pass" "$skipped"
    exit 77
fi
printf 'PASS: lexer-attribute-word-boundary — %s/%s axes green\n' "$pass" "$pass"
