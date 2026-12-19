#!/bin/sh
# Gate: cyrius-lsp answers workspace/symbol (6.7.22) — a name search over every indexed file.
#
# WHY. Claude Code's LSP tool asks `workspaceSymbol` to find a symbol across a project; through
# 6.7.21 the server advertised no workspaceSymbolProvider and never answered the method, so an
# agent could reach a symbol only from a file that already used it.
#
# WHAT, against the server built from this tree, on a two-file project (a.cyr includes b.cyr):
#   1  initialize advertises "workspaceSymbolProvider":true
#   2  the query "ALPHA" matches ASCII case folded, across the include: Alpha_one in a.cyr and
#      alpha_two in b.cyr, each at its own file's URI — and nothing else (the struct stays out)
#   3  "betabox" finds the struct BetaBox in b.cyr
#   4  a query nothing contains answers [] (a result, never null or an error)
#
# MUTATION (programs/dev/mutate.cyr runs these): the provider not advertised; the name's case not folded; every
# symbol at the first file's URI; every symbol matches; a name equal to the query missed; a miss unanswered.
# mutant: not_advertised programs/cyrius-lsp.cyr - "str_builder_add_cstr(sb, \"\\\"workspaceSymbolProvider\\\":true,\");" => "" -> "1: initialize does not advertise"
# mutant: case_kept programs/cyrius-lsp.cyr _lsp_name_has "if (a >= 65 && a <= 90) { a = a + 32; }" => "" -> "2: ALPHA did not find Alpha_one"
# mutant: first_file programs/cyrius-lsp.cyr _lsp_add_symbol_info "load64(_sym_path_off + i * 8)" => "load64(_sym_path_off)" -> "2: ALPHA did not find Alpha_one in a.cyr"
# mutant: all_match programs/cyrius-lsp.cyr handle_workspace_symbol "if (_lsp_name_has(i, q, ql) == 1) {" => "if (_lsp_name_has(i, q, ql) >= 0) {" -> "2: ALPHA matched BetaBox"
# mutant: longer_only programs/cyrius-lsp.cyr _lsp_name_has "while (s + ql <= nl) {" => "while (s + ql < nl) {" -> "3: betabox did not find"
# mutant: miss_unanswered programs/cyrius-lsp.cyr handle_workspace_symbol "    send_response(str_data(str_builder_build(sb)));" => "    if (first == 0) { send_response(str_data(str_builder_build(sb))); }" -> "4: a query nothing contains"
# CHANGELOG [6.7.22]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=lsp_workspace_symbol
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
[ "$(uname -s)" = Linux ] || { echo "SKIP: $G: cyrius-lsp is driven here on Linux only"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "FAIL: $G: $*"; FAIL=1; }
ulimit -c 0 2>/dev/null

mkdir -p "$W/bin" "$W/home" "$W/cwd" "$W/p"
"$CC" < programs/cyrius-lsp.cyr > "$W/bin/cyrius-lsp" 2> "$W/lsp.err" && [ -s "$W/bin/cyrius-lsp" ] \
  || { echo "FAIL: $G: programs/cyrius-lsp.cyr does not build:"; tail -3 "$W/lsp.err" | sed 's/^/      /'; exit 1; }
chmod +x "$W/bin/cyrius-lsp"
A="$W/p/a.cyr"; B="$W/p/b.cyr"
printf 'fn alpha_two(): i64 { return 2; }\nstruct BetaBox { x; }\n' > "$B"
printf 'include "%s"\nfn Alpha_one(): i64 { return alpha_two(); }\n' "$B" > "$A"
msg() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c)" "$1"; }
ws() { msg '{"jsonrpc":"2.0","id":'"$1"',"method":"workspace/symbol","params":{"query":"'"$2"'"}}'; }
{ msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
  msg '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file://'"$A"'","languageId":"cyrius","version":1,"text":""}}}'
  ws 2 ALPHA; ws 3 betabox; ws 4 zz_nothing_has_this
  msg '{"jsonrpc":"2.0","id":5,"method":"shutdown"}'; } \
  | ( cd "$W/cwd" && env -i HOME="$W/home" PATH=/usr/bin:/bin timeout 120 "$W/bin/cyrius-lsp" 2> "$W/run.err" ) \
  | tr '\r' '\n' > "$W/out"
res() { grep -o '"id":'"$1"',"result":\[.*\]}' "$W/out" | head -1; }

grep -q '"workspaceSymbolProvider":true' "$W/out" || fail "1: initialize does not advertise workspaceSymbolProvider"
R2=$(res 2)
echo "$R2" | grep -q '"name":"Alpha_one","kind":[0-9]*,"location":{"uri":"file://'"$A"'"' || fail "2: ALPHA did not find Alpha_one in a.cyr: ${R2:-no id-2 result}"
echo "$R2" | grep -q '"name":"alpha_two","kind":[0-9]*,"location":{"uri":"file://'"$B"'"' || fail "2: ALPHA did not find alpha_two in b.cyr across the include: ${R2:-no id-2 result}"
echo "$R2" | grep -q 'BetaBox' && fail "2: ALPHA matched BetaBox"
R3=$(res 3)
echo "$R3" | grep -q '"name":"BetaBox","kind":[0-9]*,"location":{"uri":"file://'"$B"'"' || fail "3: betabox did not find the struct BetaBox in b.cyr: ${R3:-no id-3 result}"
grep -q '"id":4,"result":\[\]}' "$W/out" || fail "4: a query nothing contains did not answer []: $(grep -o '"id":4[^}]*' "$W/out" | head -1)"
[ "$FAIL" = 0 ] && echo "PASS $G: workspace/symbol advertised; a case-folded name search across the include finds each symbol at its own file; a miss answers []"
exit $FAIL
