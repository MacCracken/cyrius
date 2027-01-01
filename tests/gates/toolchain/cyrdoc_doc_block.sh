#!/bin/sh
# cyrdoc_doc_block.sh — 6.7.21 (the tool lane). What cyrdoc reads as a fn's documentation.
#
# WHY: cyrdoc took the ONE `#` line directly above a fn (past attribute-only lines) as its doc
# comment, and any `#` line that was not an attribute counted — a preprocessor directive too.
# So `#endif` above a fn was its whole documentation (`--check` passed an undocumented public
# fn; the markdown read "endif"), and a doc above `#ifndef CYRIUS_TARGET_AGNOS` / `fn f` came out
# as "ifndef CYRIUS_TARGET_AGNOS" (lib/callback.cyr's fork_with_pre_exec, lib/regression.cyr's
# regression_ssh_skip_check). A directive line is now neither doc text nor the doc's end when it
# sits between the doc and the fn, as an attribute line is.
# And the doc was that one line: a multi-line doc rendered as its LAST line, often a fragment
# (6.7.21's a26: lib/chrono.cyr's iso8601_parse_ok read "the year -4900 at 01:00 instead of being
# refused. ..."). The doc is now the whole contiguous `#` comment block directly above the fn,
# stopping at a blank line, a non-comment line (code, an attribute or directive line) or a banner
# (`#` plus at least one `=` / `-` / `#` / `*` and nothing else but blanks); a bare `#` is the
# paragraph break inside it. `--check` counts as before, except that a directive line alone no
# longer documents a fn (gate row D1): a fn is documented when a doc line sits directly above
# it, past attribute and directive lines.
#
# ROWS (the cyrdoc under test is built HERE from programs/cyrdoc.cyr by build/cycc; each
# compiled fixture is a premise: it compiles and exits as written)
#   D1  a fn under `#ifndef X` with code above it is UNDOCUMENTED (--check names it, exit
#       = the count) and its markdown entry carries no doc line
#   D2  `# doc` / `#ifndef X` / `#inline` / fn: the doc is "doc for h" (not "ifndef X"), and
#       --check counts h documented
#   D3  every directive word the preprocessor consumes (18, `#bounds` among them), `#<w> X` alone
#       above a fn: undocumented; its word-boundary twin `#<w>x note` is a comment, so the fn is
#       documented
#   D4  `#bounds` in compiled entry files (valid cyrius: the preprocessor honours or refuses every
#       `#bounds` line, never reads one as a comment): `# doc` / `#bounds` / fn renders "doc for f";
#       `#bounds` alone above a fn leaves it undocumented; `#bounds# a note` (its word ends at any
#       non-identifier byte, preprocess.cyr `_bnd_word`) is the directive too. 6.8.8: `#release` the same, alone or with a
#       comment behind it; with a text behind it (`#release 1.4`) it is a comment, and documents the fn
#   T1  a tab-indented doc (`<TAB># tab doc`, and `<SP><TAB><SP># mixed doc`) renders without its
#       indentation and `#`: only spaces were stripped, so the line printed whole, `#` and all
#   B0  the filed repro: `cyrdoc lib/chrono.cyr | grep -A1 'fn iso8601_parse_ok'` prints the doc's
#       FIRST line, and the entry is the whole block — derived from the source by awk, not cyrdoc
#   B1  a blank line ends the block            B2  a code line ends it (a trailing comment too)
#   B3  a banner ends it — `# ====`, `# ----`, `####`, an indented `#  * * * *`, `#=-=-=-=`; a
#       titled divider (`# ---- text ----`) is doc text; a bare `#` is a paragraph break (an empty
#       line), dropped at the block's two ends; a banner right above the fn leaves no text
#   B4  `#must_use` / `#deprecated("…")` between the doc and the fn are stepped over; a directive
#       ABOVE the doc ends it; B4b --check counts all 13 fns documented (k, a banner above it, too)
#   B5  a one-line doc with text renders byte-identical (a whitespace-only one renders no line):
#       one-line docs (plain, under an attribute, a bare `#`, extra indentation), the whole markdown
#       byte-identical to 6.7.20's (that cyrdoc passes B4b and B5 — the over-correction guards);
#       B5b a whitespace-only one-line doc (`#` plus blanks; a bare `#<CR>` in a CRLF file) renders
#       no line, at a block's end too
#
# MUTATION LEDGER (6.7.21) — each a scratch copy of programs/cyrdoc.cyr, built here through
# CYRDOC_SRC=<copy> (the knob exists for this ledger; unset, the gate builds programs/cyrdoc.cyr):
#   M1  the 6.7.20 cyrdoc (`git show <6.7.20>:programs/cyrdoc.cyr`)              RED D1-D4, T1, B0-B4, B5b
#   M2  the walk above a fn no longer steps over directive lines                 RED D1, D2, D4
#   M3  `_doc_dir_at` matching a byte prefix (no `_lex_attr_is` boundary)        RED D3
#   M4  the doc strip skipping spaces only (the 6.7.20 strip)                    RED T1
#   M5  the doc is the one line directly above (the walk never climbs)           RED B0-B4, B5b
#   M6  no banner stop (is_banner_line answers 0)                                RED B3
#   M7  a banner needs no mark (a bare `#` ends the block)                       RED B3, B5b
#   M8  the bare `#` lines at the block's ends kept                              RED B3, B5, B5b
#   M9  is_comment_line without the `_doc_dir_at` test                           RED D2, B4
#   M10 the climb stops only at an empty line (a code line is taken)            RED D2, D3, T1, B2-B5b
#   M11 `_doc_dir_at` without the `#bounds` test                                RED D3, D4
#   M12 `_doc_bounds_at` ending the word at a blank only (`_lex_attr_is`'s rule)  RED D4
# mutant: release_line_is_a_doc programs/cyrdoc.cyr _doc_dir_at "    if (_doc_release_at(line, si, len) > 0) { return 1; }\n" => "" -> "D4"
# mutant: release_with_a_text programs/cyrdoc.cyr _doc_release_at "        if (c != 32 && c != 9) { return 0; }" => "        if (c != 32 && c != 9) { return 1; }" -> "D4"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=cyrdoc_doc_block
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }
DOC_SRC=${CYRDOC_SRC:-programs/cyrdoc.cyr}
"$CC" < "$DOC_SRC" > "$W/cyrdoc" 2> "$W/cyrdoc.err" || { echo "FAIL: $G: $DOC_SRC does not build"; tail -3 "$W/cyrdoc.err"; exit 1; }
[ "$(wc -c < "$W/cyrdoc")" -ge 10000 ] || { echo "FAIL: $G: cyrdoc built as a $(wc -c < "$W/cyrdoc")-byte binary"; exit 1; }
chmod +x "$W/cyrdoc"
# premise <file> <want exit>: the fixture compiles and exits as written
premise() { prc=0; "$CC" < "$1" > "$W/p.bin" 2> "$W/p.err" || prc=$?; chmod +x "$W/p.bin" 2> /dev/null; xrc=0; [ "$prc" = 0 ] && { "$W/p.bin" || xrc=$?; }; [ "$prc" = 0 ] && [ "$xrc" = "$2" ]; }
# gen <file>: the markdown into $W/md, GRC its exit; chk <file>: --check into $W/ck, CRC its exit
gen() { GRC=0; ( cd "$W" && timeout 20 "$W/cyrdoc" "$1" ) > "$W/md" 2>&1 < /dev/null || GRC=$?; }
chk() { CRC=0; ( cd "$W" && timeout 20 "$W/cyrdoc" --check "$1" ) > "$W/ck" 2>&1 < /dev/null || CRC=$?; }
# entry <fn name>: the lines of fn <name>'s markdown entry after its `### ` heading, up to the next
# heading, joined with `|` (the entry's closing blank line dropped)
entry() { awk -v n="$1" '/^### `/ { inn = (index($0, "### `fn " n "(") == 1); next } inn { print }' "$W/md" | sed '$ { /^$/d; }' | paste -sd'|' -; }
undoc() { sed -n 's/^  undocumented: //p' "$W/ck" | paste -sd' ' -; }

# ── D1 / D2: the shapes lib/ carries ──
cat > "$W/dir.cyr" <<'EOF'
fn g(): i64 { return 0; }
#ifndef CYRIUS_DOC_GATE_NEVER_DEFINED
fn f(): i64 { return 1; }
#endif
# doc for h
#ifndef CYRIUS_DOC_GATE_NEVER_DEFINED
#inline
fn h(): i64 { return 2; }
#endif
syscall(60, g() + f() + h());
EOF
if premise "$W/dir.cyr" 3; then
    gen dir.cyr; chk dir.cyr
    if [ "$GRC" = 0 ] && [ "$CRC" = 2 ] && [ "$(undoc)" = "g f" ] && [ -z "$(entry f)" ]; then
        echo "  ok D1: a fn under \`#ifndef X\` with code above is undocumented (--check exit 2 names g f; no doc line)"
    else fail "D1: gen rc $GRC, --check rc $CRC (want 2), undocumented '$(undoc)' (want 'g f'), f's entry '$(entry f)' (want empty)"; fi
    if [ "$(entry h)" = "doc for h" ]; then
        echo "  ok D2: \`# doc\` / \`#ifndef X\` / \`#inline\` / fn — the doc is 'doc for h', not the directive"
    else fail "D2: h's entry reads '$(entry h)', want 'doc for h'"; fi
else fail "D1/D2 premise: dir.cyr does not compile and exit 3 (compile rc $prc, exit $xrc)"; head -3 "$W/p.err"; fi

# ── D3: every directive word, and its word-boundary twin ──
D3BAD=""; D3N=0
for w in ifdef ifndef if elif else endif ifplat endplat define ref bounds derive host_only @file @srcline @incdir @module @pkgver; do
    D3N=$((D3N + 1))
    printf 'fn g(): i64 { return 0; }\n#%s X\npub fn f(): i64 { return 1; }\n' "$w" > "$W/w.cyr"
    chk w.cyr
    [ "$CRC" = 2 ] && [ "$(undoc)" = "g f" ] || D3BAD="$D3BAD [#$w X: rc $CRC, '$(undoc)']"
    printf 'fn g(): i64 { return 0; }\n#%sx note\npub fn f(): i64 { return 1; }\n' "$w" > "$W/w.cyr"
    chk w.cyr; gen w.cyr
    [ "$CRC" = 1 ] && [ "$(undoc)" = "g" ] && [ "$(entry f)" = "${w}x note" ] || D3BAD="$D3BAD [#${w}x note: rc $CRC, '$(undoc)', doc '$(entry f)']"
done
if [ -z "$D3BAD" ] && [ "$D3N" -ge 18 ]; then echo "  ok D3: $D3N directive words — \`#<w> X\` is no doc, \`#<w>x note\` is one"
else fail "D3 ($D3N words):$D3BAD"; fi

# ── D4: `#bounds` in compiled entry files — each a premise (it compiles and exits as written) ──
D4BAD=""
printf '# doc for f\n#bounds\npub fn f(): i64 { var a: i64[2]; a[0] = 7; return a[0]; }\nsyscall(60, f());\n' > "$W/bd1.cyr"
printf '#bounds\npub fn g(): i64 { return 3; }\nsyscall(60, g());\n' > "$W/bd2.cyr"
printf '# doc for f\n#bounds# a note\npub fn f(): i64 { var a: i64[2]; a[0] = 7; return a[0]; }\nsyscall(60, f());\n' > "$W/bd3.cyr"
printf '#bounds# a note\npub fn g(): i64 { return 3; }\nsyscall(60, g());\n' > "$W/bd4.cyr"
sed 's/#bounds/#release/' "$W/bd1.cyr" > "$W/rl1.cyr"; sed 's/#bounds/#release/' "$W/bd2.cyr" > "$W/rl2.cyr"
sed 's/#bounds/#release  /' "$W/bd3.cyr" > "$W/rl3.cyr"; sed 's/#bounds/#release/' "$W/bd4.cyr" > "$W/rl4.cyr"
printf '#release 1.4\npub fn g(): i64 { return 3; }\nsyscall(60, g());\n' > "$W/rl5.cyr"
for bd in bd1:7:f:doc bd2:3:g:none bd3:7:f:doc bd4:3:g:none rl1:7:f:doc rl2:3:g:none rl3:7:f:doc rl4:3:g:none; do
    bf=${bd%%:*}; br=${bd#*:}; bx=${br%%:*}; br=${br#*:}; bn=${br%%:*}; bk=${br#*:}
    if premise "$W/$bf.cyr" "$bx"; then
        gen "$bf.cyr"; chk "$bf.cyr"
        if [ "$bk" = doc ]; then
            [ "$GRC" = 0 ] && [ "$(entry "$bn")" = "doc for f" ] && [ "$CRC" = 0 ] || D4BAD="$D4BAD [$bf: rc $GRC, doc '$(entry "$bn")' (want 'doc for f'), --check rc $CRC (want 0)]"
        else
            [ "$GRC" = 0 ] && [ -z "$(entry "$bn")" ] && [ "$CRC" = 1 ] && [ "$(undoc)" = "$bn" ] || D4BAD="$D4BAD [$bf: rc $GRC, doc '$(entry "$bn")' (want none), --check rc $CRC (want 1), undocumented '$(undoc)']"
        fi
    else D4BAD="$D4BAD [$bf premise: compile rc $prc, exit $xrc (want 0, $bx)]"; fi
done
gen rl5.cyr; [ "$(entry g)" = "release 1.4" ] || D4BAD="$D4BAD [rl5: doc '$(entry g)' (want 'release 1.4')]"
if [ -z "$D4BAD" ]; then echo "  ok D4: \`#bounds\` (and \`#bounds# a note\`), and \`#release\`, is no doc — stepped over below a doc, alone it documents nothing"
else fail "D4:$D4BAD"; fi

# ── T1: a tab-indented doc ──
printf '\t# tab doc\nfn t1(): i64 { return 1; }\n \t # mixed doc\nfn t2(): i64 { return 2; }\nsyscall(60, t1() + t2());\n' > "$W/tab.cyr"
if premise "$W/tab.cyr" 3; then
    gen tab.cyr
    if [ "$GRC" = 0 ] && [ "$(entry t1)" = "tab doc" ] && [ "$(entry t2)" = "mixed doc" ]; then echo "  ok T1: a tab-indented doc renders without its indentation and \`#\`"
    else fail "T1: rc $GRC, t1 '$(entry t1)' (want 'tab doc'), t2 '$(entry t2)' (want 'mixed doc')"; fi
else fail "T1 premise: tab.cyr does not compile and exit 3 (compile rc $prc, exit $xrc)"; fi

# ── B0: the filed repro (6.7.21's a26, from the chrono lane): `cyrdoc lib/chrono.cyr | grep -A1
#    'fn iso8601_parse_ok'` printed the doc's LAST line, a fragment. The expected doc is derived
#    here from the source — the contiguous `#` lines directly above the fn, each stripped of its
#    `# ` — never from cyrdoc. ──
want0=$(awk '/^fn iso8601_parse_ok\(/ { for (i = n; i >= 1 && L[i] ~ /^#/; i--) top = i; for (i = top; i <= n; i++) print L[i]; exit } { L[++n] = $0 }' lib/chrono.cyr | sed 's/^# \{0,1\}//')
n0=$(printf '%s\n' "$want0" | grep -c .)
GRC=0; timeout 20 "$W/cyrdoc" lib/chrono.cyr > "$W/md" 2>&1 < /dev/null || GRC=$?
got0=$(entry iso8601_parse_ok | tr '|' '\n')
first0=$(grep -A1 'fn iso8601_parse_ok' "$W/md" | sed -n 2p)
if [ "$n0" -lt 2 ]; then fail "B0 premise: iso8601_parse_ok's doc in lib/chrono.cyr is $n0 line(s) — the row needs a multi-line doc"
elif [ "$GRC" = 0 ] && [ "$got0" = "$want0" ] && [ "$first0" = "$(printf '%s\n' "$want0" | head -1)" ]; then
    echo "  ok B0: the filed repro — iso8601_parse_ok's whole $n0-line doc, its first line right under the heading"
else fail "B0: rc $GRC; the line under the heading is '$first0', want '$(printf '%s\n' "$want0" | head -1)' ($n0 lines expected, $(printf '%s\n' "$got0" | grep -c .) rendered)"; fi

# ── B1 - B5: each stop rule, on one compiled fixture ──
cat > "$W/blk.cyr" <<'EOF'
# a note about something else

# f line one
# f line two
fn f(): i64 { return 1; }
var gx = 1;   # a trailing comment on code
# g line one
# g line two
fn g(): i64 { return gx; }
# section title
# ================
# h line one
# h line two
fn h(): i64 { return 3; }
# section title
# ----------------
# h2 line
fn h2(): i64 { return 4; }
# section title
####
# h3 line
fn h3(): i64 { return 5; }
# section title
    #  * * * *
# h4 line
fn h4(): i64 { return 6; }
# section title
#=-=-=-=
# h5 line
fn h5(): i64 { return 7; }
# ---- a titled divider is text ----
# t line
fn t(): i64 { return 8; }
# p paragraph one
#
# p paragraph two
fn p(): i64 { return 9; }
#
# q line
#
fn q(): i64 { return 10; }
# k doc above a banner
# ================
fn k(): i64 { return 11; }
# a line one
# a line two
#must_use
#deprecated("a is old")
fn a(): i64 { return 12; }
#ifndef CYRIUS_DOC_GATE_NEVER_DEFINED
# c line one
# c line two
fn c(): i64 { return 13; }
#endif
syscall(60, f() + g() + h() + h2() + h3() + h4() + h5() + t() + p() + q() + k() + a() + c() - 90);
EOF
if premise "$W/blk.cyr" 0; then
    gen blk.cyr; chk blk.cyr
    B1=$(entry f); B2=$(entry g)
    B3=""; for fx in h h2 h3 h4 h5 t p q k; do B3="$B3 $fx=[$(entry $fx)]"; done
    B4="a=[$(entry a)] c=[$(entry c)]"
    [ "$GRC" = 0 ] && [ "$B1" = "f line one|f line two" ] && echo "  ok B1: a blank line ends the block (f: 'f line one|f line two')" || fail "B1 (blank): rc $GRC, f '$B1', want 'f line one|f line two'"
    [ "$B2" = "g line one|g line two" ] && echo "  ok B2: a code line ends the block (g: 'g line one|g line two')" || fail "B2 (code): g '$B2', want 'g line one|g line two'"
    want3=" h=[h line one|h line two] h2=[h2 line] h3=[h3 line] h4=[h4 line] h5=[h5 line] t=[---- a titled divider is text ----|t line] p=[p paragraph one||p paragraph two] q=[q line] k=[]"
    [ "$B3" = "$want3" ] && echo "  ok B3: a banner ends the block (=, -, #, * and mixed, indented); a titled divider is text; a bare \`#\` is a paragraph break, dropped at the ends; a banner right above the fn leaves no text" || fail "B3 (banner): got '$B3', want '$want3'"
    [ "$B4" = "a=[a line one|a line two] c=[c line one|c line two]" ] && echo "  ok B4: attribute lines between the doc and the fn are stepped over; a directive above the doc ends it" || fail "B4 (attribute / directive): got '$B4'"
    # --check counts a fn documented when a doc line sits directly above it (past attribute and
    # directive lines) — k's banner included, as before 6.7.21. 13 fns, all documented.
    [ "$CRC" = 0 ] && [ "$(tail -n 1 "$W/ck")" = "13 documented, 0 undocumented (13 total)" ] && echo "  ok B4b: --check counts every fn of the fixture documented, k (a banner above it) too" || fail "B4b: --check rc $CRC: $(tail -n 1 "$W/ck")"
else fail "B1-B4 premise: blk.cyr does not compile and exit 0 (compile rc $prc, exit $xrc)"; head -3 "$W/p.err"; fi

# ── B5: a one-line doc renders exactly as it did (the whole file, byte for byte) ──
cat > "$W/one.cyr" <<'EOF'
fn o0(): i64 { return 0; }
# o1's one line
fn o1(): i64 { return 1; }
# o2's one line, under an attribute
#inline
fn o2(): i64 { return 2; }
#
fn o3(): i64 { return 3; }
#    indented text keeps its extra blanks
fn o4(): i64 { return 4; }
syscall(60, o0() + o1() + o2() + o3() + o4() - 10);
EOF
printf '# API Reference: one.cyr\n\n### `fn o0(): i64`\n\n### `fn o1(): i64`\no1'"'"'s one line\n\n### `fn o2(): i64`\no2'"'"'s one line, under an attribute\n\n### `fn o3(): i64`\n\n### `fn o4(): i64`\n   indented text keeps its extra blanks\n\n' > "$W/one.want"
if premise "$W/one.cyr" 0; then
    gen one.cyr
    if [ "$GRC" = 0 ] && cmp -s "$W/md" "$W/one.want"; then echo "  ok B5: one-line docs (plain, under an attribute, a bare \`#\`, extra indentation) render byte-identical to 6.7.20"
    else fail "B5: rc $GRC; the markdown differs from 6.7.20's: $(diff "$W/one.want" "$W/md" | head -6 | tr '\n' '|')"; fi
else fail "B5 premise: one.cyr does not compile and exit 0 (compile rc $prc, exit $xrc)"; fi

# ── B5b: a whitespace-only one-line doc (`#` plus blanks; a bare `#<CR>` in a CRLF file reads
#    the same) renders no line — 6.7.20 printed its blanks — and a block's trailing one is dropped
#    as a bare `#` is ──
printf '# doc one\n#   \nfn t(): i64 { return 1; }\n\n#  \nfn u(): i64 { return 2; }\nsyscall(60, t() + u());\n' > "$W/ws.cyr"
if premise "$W/ws.cyr" 3; then
    gen ws.cyr; chk ws.cyr
    if [ "$GRC" = 0 ] && [ "$(entry t)" = "doc one" ] && [ -z "$(entry u)" ] && [ "$CRC" = 0 ]; then
        echo "  ok B5b: a whitespace-only one-line doc renders no line (t: 'doc one', u: none; --check counts both)"
    else fail "B5b: rc $GRC, t '$(entry t)' (want 'doc one'), u '$(entry u)' (want none), --check rc $CRC (want 0)"; fi
else fail "B5b premise: ws.cyr does not compile and exit 3 (compile rc $prc, exit $xrc)"; fi
printf '# doc one\r\n#\r\nfn t(): i64 { return 1; }\r\n\r\n#\r\nfn u(): i64 { return 2; }\r\nsyscall(60, t() + u());\r\n' > "$W/wscr.cyr"
if premise "$W/wscr.cyr" 3; then
    gen wscr.cyr
    if [ "$GRC" = 0 ] && [ "$(entry t | tr -d '\r')" = "doc one" ] && [ -z "$(entry u)" ]; then
        echo "  ok B5b: in a CRLF file a bare \`#<CR>\` reads the same (t: 'doc one', u: none)"
    else fail "B5b (CRLF): rc $GRC, t '$(entry t | tr -d '\r')' (want 'doc one'), u '$(entry u | tr '\r' '?')' (want none)"; fi
else fail "B5b premise: wscr.cyr does not compile and exit 3 (compile rc $prc, exit $xrc)"; fi

if [ "$FAIL" -gt 0 ]; then echo "FAIL: $G — $FAIL row(s)"; exit 1; fi
echo "PASS: $G"
exit 0
