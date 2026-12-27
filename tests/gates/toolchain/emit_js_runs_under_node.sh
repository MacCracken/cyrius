#!/bin/sh
# tests/gates/toolchain/emit_js_runs_under_node.sh — 6.8.4
#
# The JavaScript `cycc --emit-js` writes for tests/fixtures/ts_emit/ RUNS, and prints what the .out beside each
# source says. tests/gates/toolchain/emit_js_rows.sh compares the bytes and needs nothing; this one asks an engine
# whether those bytes mean what the TypeScript means, so a wrong text that was taken over into the .js is caught.
#
# Each .out was compared with what node's own TypeScript transform makes of the same source; those of the .tsx
# (that transform does not lower JSX) were worked out by hand. m.js.txt is the module the fixtures import.
# A fixture with no .out is red, and so are fewer fixtures than the floor.
#
# No node on the box, or one that cannot load what the fixtures use (top-level `await`, `with { type: "json" }`):
# exit 77, by name.
#
# mutant: text_loses_its_edge src/backend/js/emit.cyr _ej_jsx_text "if (i == end) { to = end; }" => "if (i == end) { }" -> "jsx: node rc 0"
# mutant: property_not_set src/backend/js/emit.cyr _ej_ctor_body "return _ej_body_of(ts_base, src, list, props, 1);" => "return _ej_body(ts_base, src, list);" -> "param_props: node rc"
# mutant: string_member_reversed src/backend/js/emit.cyr _ej_enum_member "if (is != 2) { _ejs(\"] = \"); _ej_member_str(src, nm); }" => "_ejs(\"] = \"); _ej_member_str(src, nm);" -> "enums: node rc"
# mutant: static_unwritten src/backend/js/emit.cyr _ej_member_mods "\"static \"" => "\"\"" -> "members: node rc 1"
# mutant: fragment_is_an_element src/backend/js/emit.cyr _ej_prelude "t === null ? document.createDocumentFragment() : " => "" -> "fragment: node rc 0"
set -u
CC=${CYCC:-}
case $CC in ''|/*) ;; *) CC=$PWD/$CC ;; esac
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
G=emit_js_runs_under_node
CC=${CC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL $G: no compiler at $CC"; exit 1; }
command -v node > /dev/null 2>&1 || { echo "SKIP: $G — node is not on PATH; nothing ran (emit_js_rows.sh has the bytes)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
unset NODE_OPTIONS FORCE_COLOR CYRIUS_JSX_PRAGMA
NO_COLOR=1; export NO_COLOR
_node() { ( cd "$T" && timeout 60 node --no-warnings "$1" ); }     # a wrong loop may never end
cp tests/fixtures/ts_emit/m.js.txt "$T/m.js"
printf '{"type":"module"}\n' > "$T/package.json"
printf '{"k":1}\n' > "$T/data.json"
printf '%s\n' 'import d from "./data.json" with { type: "json" };' 'console.log(await d.k);' > "$T/probe.js"
if [ "$(_node probe.js 2> /dev/null)" != 1 ]; then
    echo "SKIP: $G — node $(node --version 2> /dev/null) does not load a module with \`with { type: \"json\" }\`; nothing ran"; exit 77
fi
fail=0; n=0
for f in tests/fixtures/ts_emit/*.ts tests/fixtures/ts_emit/*.tsx; do
    b=$(basename "$f"); b=${b%.*}; n=$((n + 1)); want=tests/fixtures/ts_emit/$b.out
    [ -f "$want" ] || { echo "  FAIL: $b: no .out beside it"; fail=1; continue; }
    rc=0; "$CC" --emit-js "$f" > "$T/$b.js" 2> "$T/$b.err" || rc=$?
    if [ "$rc" != 0 ]; then echo "  FAIL: $b: not written, rc $rc: $(head -1 "$T/$b.err")"; fail=1; continue; fi
    rc=0; _node "$b.js" > "$T/$b.got" 2> "$T/$b.err" || rc=$?
    if [ "$rc" != 0 ] || ! cmp -s "$want" "$T/$b.got"; then
        echo "  FAIL: $b: node rc $rc: $(grep -m1 Error "$T/$b.err" || :)"; fail=1
        diff "$want" "$T/$b.got" | head -6 | sed 's/^/      /' || :
    fi
done
[ "$n" -ge 9 ] || { echo "  FAIL: $n fixtures (floor 9)"; fail=1; }
[ "$fail" = 0 ] || { echo "FAIL $G"; exit 1; }
echo "PASS $G: $n modules run under node $(node --version) and print what they should"
exit 0
