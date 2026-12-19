#!/bin/sh
# Gate: cyrius-lsp colors every word the compiler reserves as a statement keyword (6.7.22).
#
# WHY. The server's semantic-token keyword list (_lsp_is_keyword in programs/cyrius-lsp.cyr) is a
# HAND list, and nothing held it to the compiler's: through 6.7.21 it lacked eleven reserved words —
# `switch`, `case`, `mod`, `pub`, `public`, `use`, `asm`, `private`, `object`, `async`, `await` — so an
# editor and Claude Code's LSP tool saw `switch (x) { case 1: … }` colored as plain identifiers.
#
# WHAT. The required set is DERIVED from the compiler, never written here: every token IS_KEYWORD_TOK
# (src/common/util.cyr) reserves, spelled by TOKNAME (`pub'/'public` is one token, both spellings),
# less the two builtins IS_KEYWORD_TOK lists by hand (`f64_sqrt`, `callptr` — calls, colored as
# such); plus the five keyword-like builtins of TOKNAME_BUILTIN (`union`, `defer`, `secret`, `async`,
# `await`), each checked still reserved. The server is built from the tree and DRIVEN: a document of
# one word per line, `textDocument/semanticTokens/full`, and every line must come back as one token
# of type 5 (keyword) covering the whole word — the end-to-end answer, not a grep of the source.
#
# MUTATION (programs/dev/mutate.cyr runs these): `switch` out of the server's list, as through 6.7.21; a word the
# compiler starts to reserve and the server does not know.
# mutant: switch_plain programs/cyrius-lsp.cyr _lsp_is_keyword "if (memeq(buf + off, \"switch\", 6) == 1) { return 1; }" => "" -> "reserved words the server does not color as keywords: switch"
# mutant: new_keyword src/common/util.cyr TOKNAME "return \"switch\"" => "return \"choose\"" -> "reserved words the server does not color as keywords: choose"
# CHANGELOG [6.7.22]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=lsp_keywords_cover_the_reserved_set
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
[ "$(uname -s)" = Linux ] || { echo "SKIP: $G: cyrius-lsp is driven here on Linux only"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "FAIL: $G: $*"; FAIL=1; }
ulimit -c 0 2>/dev/null

# ── the required set, from the compiler ──────────────────────────────────────────────────────
U=src/common/util.cyr
awk '/^fn IS_KEYWORD_TOK\(/,/^}/' "$U" | grep -o 'typ == [0-9]*' | awk '{ print $3 }' > "$W/typ"
while read -r t; do
    awk -v T="$t" '/^fn TOKNAME\(/,/^}/ { if ($0 ~ "typ == " T "\\)") { match($0, /return "[^"]*"/); print substr($0, RSTART + 8, RLENGTH - 9) } }' "$U"
done < "$W/typ" | sed "s#'/'#\\
#g" | grep -v '^$' > "$W/kw.all"
for b in f64_sqrt callptr; do
    grep -qx "$b" "$W/kw.all" || fail "IS_KEYWORD_TOK no longer hand-lists the builtin '$b' — re-derive the exclusions"
done
grep -v -x -e f64_sqrt -e callptr "$W/kw.all" > "$W/kw"
awk '/^fn TOKNAME_BUILTIN\(/,/^}/' "$U" | grep -o 'return "[^"]*"' | sed 's/return "//; s/"$//' > "$W/builtin"
for b in union defer secret async await; do
    if grep -qx "$b" "$W/builtin"; then echo "$b" >> "$W/kw"; else fail "'$b' is no longer a TOKNAME_BUILTIN name"; fi
done
sort -u "$W/kw" -o "$W/kw"
N=$(wc -l < "$W/kw" | tr -d ' ')
[ "$N" -ge 37 ] || fail "only $N words derived (floor 37: 32 statement keywords + 5 builtins) — the derivation read nothing"

# ── the server, built from the tree and driven ───────────────────────────────────────────────
mkdir -p "$W/bin" "$W/home" "$W/cwd"
"$CC" < programs/cyrius-lsp.cyr > "$W/bin/cyrius-lsp" 2> "$W/lsp.err" && [ -s "$W/bin/cyrius-lsp" ] \
  || { echo "FAIL: $G: programs/cyrius-lsp.cyr does not build:"; tail -3 "$W/lsp.err" | sed 's/^/      /'; exit 1; }
chmod +x "$W/bin/cyrius-lsp"
D="$W/kw.cyr"
cp "$W/kw" "$D"
msg() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c)" "$1"; }
{ msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
  msg '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file://'"$D"'","languageId":"cyrius","version":1,"text":""}}}'
  msg '{"jsonrpc":"2.0","id":2,"method":"textDocument/semanticTokens/full","params":{"textDocument":{"uri":"file://'"$D"'"}}}'
  msg '{"jsonrpc":"2.0","id":3,"method":"shutdown"}'; } \
  | ( cd "$W/cwd" && env -i HOME="$W/home" PATH=/usr/bin:/bin timeout 120 "$W/bin/cyrius-lsp" 2> "$W/run.err" ) \
  | tr '\r' '\n' > "$W/out"
grep -o '"id":2,"result":{"data":\[[0-9,]*\]' "$W/out" | sed 's/.*\[//; s/\]$//' | tr ',' '\n' > "$W/data"
[ -s "$W/data" ] || { echo "FAIL: $G: no semanticTokens answer (id 2):"; head -c 400 "$W/out" | sed 's/^/      /'; exit 1; }
# Each 5-tuple is (deltaLine, deltaStart, length, type, mods): print "<line> <start> <len> <type>".
awk 'BEGIN { line = 0; col = 0 } NR % 5 == 1 { dl = $1 } NR % 5 == 2 { ds = $1 } NR % 5 == 3 { ln = $1 }
     NR % 5 == 4 { if (dl > 0) { line += dl; col = ds } else { col += ds }; print line, col, ln, $1 }' "$W/data" > "$W/tok"
i=0; miss=""
while read -r w; do
    grep -q "^$i 0 ${#w} 5\$" "$W/tok" || miss="$miss $w"
    i=$((i + 1))
done < "$W/kw"
[ -z "$miss" ] || fail "reserved words the server does not color as keywords:$miss"
[ "$FAIL" = 0 ] && echo "PASS $G: all $N reserved words (IS_KEYWORD_TOK's statement keywords through TOKNAME, and five reserved builtins) come back from cyrius-lsp as keyword tokens"
exit $FAIL
