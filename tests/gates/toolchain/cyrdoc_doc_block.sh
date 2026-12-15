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
#
# ROWS (the cyrdoc under test is built HERE from programs/cyrdoc.cyr by build/cycc; each
# compiled fixture is a premise: it compiles and exits as written)
#   D1  a fn under `#ifndef X` with code above it is UNDOCUMENTED (--check names it, exit
#       = the count) and its markdown entry carries no doc line
#   D2  `# doc` / `#ifndef X` / `#inline` / fn: the doc is "doc for h" (not "ifndef X"), and
#       --check counts h documented
#   D3  every directive word the preprocessor consumes, `#<w> X` alone above a fn: undocumented;
#       its word-boundary twin `#<w>x note` is a comment, so the fn is documented
#   T1  a tab-indented doc (`<TAB># tab doc`, and `<SP><TAB><SP># mixed doc`) renders without its
#       indentation and `#`: only spaces were stripped, so the line printed whole, `#` and all
#
# MUTATION LEDGER (6.7.21) — each a scratch copy of programs/cyrdoc.cyr, built here through
# CYRDOC_SRC=<copy> (the knob exists for this ledger; unset, the gate builds programs/cyrdoc.cyr):
#   M1  the 6.7.20 cyrdoc (`git show <6.7.20>:programs/cyrdoc.cyr`)              RED D1, D2, D3, T1
#   M2  the walk above a fn no longer steps over directive lines                 RED D1, D2
#   M3  `_doc_dir_at` matching a byte prefix (no `_lex_attr_is` boundary)        RED D3
#   M4  the doc strip skipping spaces only (the 6.7.20 strip)                    RED T1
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
for w in ifdef ifndef if elif else endif ifplat endplat define ref derive host_only @file @srcline @incdir @module @pkgver; do
    D3N=$((D3N + 1))
    printf 'fn g(): i64 { return 0; }\n#%s X\npub fn f(): i64 { return 1; }\n' "$w" > "$W/w.cyr"
    chk w.cyr
    [ "$CRC" = 2 ] && [ "$(undoc)" = "g f" ] || D3BAD="$D3BAD [#$w X: rc $CRC, '$(undoc)']"
    printf 'fn g(): i64 { return 0; }\n#%sx note\npub fn f(): i64 { return 1; }\n' "$w" > "$W/w.cyr"
    chk w.cyr; gen w.cyr
    [ "$CRC" = 1 ] && [ "$(undoc)" = "g" ] && [ "$(entry f)" = "${w}x note" ] || D3BAD="$D3BAD [#${w}x note: rc $CRC, '$(undoc)', doc '$(entry f)']"
done
if [ -z "$D3BAD" ] && [ "$D3N" -ge 17 ]; then echo "  ok D3: $D3N directive words — \`#<w> X\` is no doc, \`#<w>x note\` is one"
else fail "D3 ($D3N words):$D3BAD"; fi

# ── T1: a tab-indented doc ──
printf '\t# tab doc\nfn t1(): i64 { return 1; }\n \t # mixed doc\nfn t2(): i64 { return 2; }\nsyscall(60, t1() + t2());\n' > "$W/tab.cyr"
if premise "$W/tab.cyr" 3; then
    gen tab.cyr
    if [ "$GRC" = 0 ] && [ "$(entry t1)" = "tab doc" ] && [ "$(entry t2)" = "mixed doc" ]; then echo "  ok T1: a tab-indented doc renders without its indentation and \`#\`"
    else fail "T1: rc $GRC, t1 '$(entry t1)' (want 'tab doc'), t2 '$(entry t2)' (want 'mixed doc')"; fi
else fail "T1 premise: tab.cyr does not compile and exit 3 (compile rc $prc, exit $xrc)"; fi

if [ "$FAIL" -gt 0 ]; then echo "FAIL: $G — $FAIL row(s)"; exit 1; fi
echo "PASS: $G"
exit 0
