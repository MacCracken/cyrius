#!/bin/sh
# Gate: cyrius-lsp answers every request, and no notification (6.8.8).
#
# WHY. A request that the server does not know (`textDocument/completion`, `workspace/executeCommand`) got no answer, and an editor that
# waits for one hangs or shows a time-out. The protocol wants error -32601, MethodNotFound. A message with no `id` is a notification
# and never gets an answer, unknown or not.
#
# WHAT, against the server built from this tree:
#   1  an unknown request, compact and spaced: one answer with its id and -32601, naming the method
#   2  an unknown notification: nothing; `$/cancelRequest` too, whose params hold an `id` of their own
#   3  the id comes back as it was written: a string's, an escape in it, one that stands behind the params; for a known request too
#      (a string id was answered as 0)
#   4  the message's own method counts: a request whose params name another method, and a known method with no id
#   5  an answer (an id and no method) gets none, and the server still answers what comes after all this
#
# mutant: unknown_is_silent programs/cyrius-lsp.cyr main "        else { handle_unknown(body, m); }\n" => "" -> "1: "
# mutant: notification_is_answered programs/cyrius-lsp.cyr json_get_id "    if (a < 0) { return 0; }" => "    if (a < 0) { return \"null\"; }" -> "2: "
# mutant: any_id_is_its_own programs/cyrius-lsp.cyr _lsp_top "if (depth == 1 && " => "if (depth >= 1 && " -> "2: "
# mutant: string_id_is_cut programs/cyrius-lsp.cyr _lsp_str_end "        if (c == 92 && load8(body + i) != 0) { i = i + 1; }\n" => "" -> "3: "
# mutant: an_answer_is_a_question programs/cyrius-lsp.cyr main "        if (m == 0) { continue; }" => "        if (m == 0) { m = \"none\"; }" -> "5: "
# CHANGELOG [6.8.8]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=lsp_answers_every_request
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
[ "$(uname -s)" = Linux ] || { echo "SKIP: $G: cyrius-lsp is driven here on Linux only"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
ulimit -c 0 2>/dev/null

mkdir -p "$W/home" "$W/cwd"
"$CC" < programs/cyrius-lsp.cyr > "$W/lsp" 2> "$W/lsp.err" && [ -s "$W/lsp" ] \
  || { echo "FAIL: $G: programs/cyrius-lsp.cyr does not build:"; tail -3 "$W/lsp.err" | sed 's/^/      /'; exit 1; }
chmod +x "$W/lsp"
msg() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c)" "$1"; }
{ msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
  msg '{"jsonrpc":"2.0","method":"initialized","params":{}}'
  msg '{"jsonrpc":"2.0","id":2,"method":"textDocument/completion","params":{"position":{"line":0,"character":0}}}'
  msg '{ "jsonrpc": "2.0", "id": 3, "method": "workspace/executeCommand", "params": { "command": "x" } }'
  msg '{"jsonrpc":"2.0","method":"workspace/didChangeConfiguration","params":{"settings":{}}}'
  msg '{"jsonrpc":"2.0","method":"$/cancelRequest","params":{"id":77}}'
  msg '{"jsonrpc":"2.0","id":"a-4","method":"no/such"}'
  msg '{"jsonrpc":"2.0","method":"no/such","params":{"id":78,"list":[{"id":79}]},"id":"q\"5"}'
  msg '{"jsonrpc":"2.0","id":"w-6","method":"workspace/symbol","params":{"query":"zz_nothing"}}'
  msg '{"jsonrpc":"2.0","id":7,"method":"no/such","params":{"method":"workspace/symbol","query":"zz"}}'
  msg '{"jsonrpc":"2.0","method":"workspace/symbol","params":{"query":"zz"}}'
  msg '{"jsonrpc":"2.0","id":8,"result":null}'
  msg '{"jsonrpc":"2.0","id":9,"method":"workspace/symbol","params":{"query":"zz_nothing"}}'
  msg '{"jsonrpc":"2.0","id":10,"method":"shutdown"}'; } \
  | ( cd "$W/cwd" && env -i HOME="$W/home" PATH=/usr/bin:/bin timeout 120 "$W/lsp" 2> "$W/run.err" ) \
  | tr '\r' '\n' | sed 's/Content-Length: [0-9]*$//' | grep '^{' | grep -v '"capabilities"' > "$W/out"

# row <id> <what> <the answers wanted, joined by a space> <a pattern: which answers it looks at>
row() {
    got=$({ grep -E "$4" "$W/out" || true; } | tr '\n' ' ' | sed 's/ $//')
    if [ "$got" = "$3" ]; then echo "  ok $1: $2"; else echo "FAIL: $1: $2"; echo "      got  $got"; echo "      want $3"; FAIL=1; fi
}
no() { printf '{"jsonrpc":"2.0","id":%s,"error":{"code":-32601,"message":"method not found: %s"}}' "$1" "$2"; }
row 1 "an unknown request is answered with -32601" "$(no 2 textDocument/completion) $(no 3 workspace/executeCommand)" '"id":[23],'
row 2 "a notification gets no answer" "" 'didChangeConfiguration|cancelRequest|"id":7[789]|"id":(0|null)?,'
row 3 "the id comes back as it was written" "$(no '"a-4"' no/such) $(no '"q\"5"' no/such) "'{"jsonrpc":"2.0","id":"w-6","result":[]}' '"id":"'
row 4 "the message's own method counts" "$(no 7 no/such)" '"id":7,'
row 5 "an answer gets none, and the server goes on" '{"jsonrpc":"2.0","id":9,"result":[]} {"jsonrpc":"2.0","id":10,"result":null}' '"id":(8|9|10),'
n=$(wc -l < "$W/out" | tr -d ' ')
[ "$n" = 8 ] || { echo "FAIL: 5: $n answers in all, want 8"; FAIL=1; }
[ "$FAIL" = 0 ] && echo "PASS $G: every request has its answer, -32601 for one that the server does not know; no notification has one"
exit $FAIL
