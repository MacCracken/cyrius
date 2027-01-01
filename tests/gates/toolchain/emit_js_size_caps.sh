#!/bin/sh
# tests/gates/toolchain/emit_js_size_caps.sh — 6.7.20 (lane backref, a met find: no issue file)
#
# `cycc --emit-js` never cuts or garbles its output at a size cap: output up to the buffer is
# written whole, and output past it is refused by name with nothing written.
#
# ⛔ WHAT IT DID BEFORE. `_ej` (src/backend/js/emit.cyr) stored a byte only while the length was
# under a fixed 2,097,152 and dropped every byte past it, and TS_JS_EMIT never looked: a
# 3,004,390-byte .ts of 300 `let vN = "<10,000 a>";` lines gave exit 0 and exactly 2,097,152 bytes
# of JavaScript — a module cut mid-string. The buffer under it was already `_output_base`, the
# 1 GiB lazily mapped output buffer (src/common/heap_regions.cyr), so the cap is now that buffer's
# own, `_output_cap`, and reaching it is refused: rc 1, "error: --emit-js: output exceeds N bytes;
# nothing written", stdout empty (a cut module still parses, as a different program).
#
#   R1  the filed shape, verbatim: the 300-line 3,004,390-byte .ts -> rc 0 and stdout
#       byte-identical to the input (the emitter re-emits these lines unchanged; the expected text
#       is the generator's, never the compiler's)
#   R2  the refusal, at a cap a gate can reach: a scratch compiler built from THIS tree's src/
#       with only heap_regions.cyr's `_output_cap = 1073741824;` line set to 4194304 (the buffer
#       stays 1 GiB). Output of exactly 4,194,304 bytes -> rc 0, whole (R2a); 4,194,305 -> rc 1,
#       nothing on stdout, the message naming 4194304 — so the JS cap IS `_output_cap`, no literal
#       of its own (R2b). One GiB of output is not a gate's to make (a 1 GiB RSS and ~10 s).
#   R3  (met with it) the type-only names pruned from `export { }` lived in a fixed 512-slot table
#       and the 513th was never recorded: 513 interfaces then `export { T512, x }` emitted
#       `export { T512, x };` and node refused the module ("Export 'T512' is not defined"). The
#       table is alloc()'d to the count; 600 declarations (interface / type alias / export
#       interface) and two exports naming them -> exactly `const x = 1;` + `export { x };`.
#   R4  (met with it) CYRIUS_JSX_PRAGMA was copied up to 63 bytes, so a longer one became a call
#       of a cut name (`AbcdefghijAbc…("div", …)` for a 77-byte `…Abcdefghij.create`), exit 0. The
#       copy takes the env reader's whole value: 77 and 255 bytes are called whole; 256 is the
#       reader's own refusal (6.6.20: a warning naming the variable, the default `h` + prelude).
#   R5  (met with it, once R1's cut was gone) the emitter decodes each token's span, `offset << 24 |
#       length` with bit 48 the async flag: past 16 MiB the offset wrapped into the flag. A
#       16,800,046-byte source ending `function fff() { return 1; }` `let zzz = 42;` emitted
#       `async function aaa() { return a; }` `let aaa = aa;`, exit 0. --emit-js refuses a source
#       over 16,777,215 bytes by name (src/frontend/ts/driver.cyr; --lex-ts / --parse-ts decode no
#       span and keep the 24 MiB cap): 16,777,215 bytes ending in that tail -> whole, the fn plain
#       and both names right (R5a); one byte more -> rc 1, nothing written, the message (R5b);
#       the tail again past 16 MiB (the measured shape) -> refused the same way (R5c).
#   R6  (6.8.4, met) the tables between the source and the output. A token past the 262,144th was dropped and
#       nobody asked: a file whose statement ended right there lost what followed, exit 0. 262,143 tokens and
#       the end are written whole (R6a), one more is refused (R6b). An import list is written as it is read, and
#       one that passed the end of the child table went on into the parser's own state behind it: 5,000 names in
#       front of that end are written (R6c), 8,000 across it are refused by name (R6d).
#   R7  (6.8.4) nesting. The lexer's walk over JSX, the parser and the emitter call themselves for what is nested, and
#       ran out of stack: SIGSEGV at 10,000 brackets or 200,000 `<a>`. The lexer's mode stack holds 8,192 entries and
#       was not bounded: past it stand the lexer's line and position (9,000 `<a>` on one line: "line 5"). Now 2,000
#       levels are written, and each family is refused by name and line where it does not fit.
#
# mutant: token_table_cuts src/frontend/ts/lex.cyr TS_LEX "    if (TS_GETERR(ts_base) != 0) { return 0 - 1; }\n" => "" -> "R6b"
# mutant: child_table_runs_over src/frontend/ts/parse.cyr TS_AST_CHILDREN_SET "    if (at >= TS_AST_CHILDREN_CAP) { return 0 - 1; }\n" => "" -> "R6d"
# mutant: full_table_unnamed src/backend/js/emit.cyr TS_JS_REFUSE_PARSE "if (full == 1 || full == 2) {" => "if (full < 0) {" -> "R6d"
# mutant: mode_stack_runs_over src/frontend/ts/lex.cyr TS_LEX "if (TS_TEMPLATE_DEPTH(ts_base) >= 8190 || _ts_jsx_deep == 1) {" => "if (_ts_jsx_deep == 1) {" -> "R7 elements at 9000"
# mutant: walk_has_no_end src/frontend/ts/lex.cyr TS_JSX_END "    if (TS_IS_DEEP() == 1) { _ts_jsx_deep = 1; return 0 - 1; }\n" => "" -> "R7 elements at 200000"
# mutant: braces_have_no_end src/frontend/ts/lex.cyr TS_JSX_CODE "    if (TS_IS_DEEP() == 1) { _ts_jsx_deep = 1; return 0 - 1; }\n" => "" -> "R7 braces-in-markup at 80000"
# mutant: prefixes_have_no_end src/frontend/ts/parse.cyr TS_PARSE_UNARY "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 prefixes at 200000"
# mutant: new_has_no_end src/frontend/ts/parse.cyr TS_PARSE_NEW "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 new at 250000"
# mutant: types_have_no_end src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 types at 80000"
# mutant: type_arguments_tried_again src/frontend/ts/parse.cyr TS_TRY_TYPE_ARGS "    if (TS_PARSE_GETERR(ts_base) == 20) { return 0 - 1; }\n" => "" -> "R7 type-arguments at 40000"
# mutant: patterns_have_no_end src/frontend/ts/parse.cyr TS_PARSE_BINDING_PATTERN "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 patterns at 80000"
# mutant: blocks_have_no_end src/frontend/ts/parse.cyr TS_PARSE_STMT "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 labelled blocks at 60000"
# mutant: elements_have_no_end src/frontend/ts/parse.cyr TS_PARSE_JSX_ELEMENT "    if (TS_PARSE_DEEP(ts_base) == 1) { return 0 - 1; }\n" => "" -> "R7 elements in brackets"
# mutant: chain_has_no_end src/backend/js/emit.cyr _TS_JS "    if (TS_IS_DEEP() == 1) { return _ej_unsupported(ts_base, \"syntax nested this deep\"); }\n" => "" -> "R7 members at 80000"
# mutant: calls_have_no_end src/backend/js/emit.cyr _ej_jsx "    if (TS_IS_DEEP() == 1) { return _ej_unsupported(ts_base, \"syntax nested this deep\"); }\n" => "" -> "R7 elements in chain"
# MUTATION LEDGER (6.7.20, each a scratch copy of src/ + this gate, build/cycc rebuilt from it):
#   M1  `_ej` back to `if (_js_len >= 2097152) { return 0; }`            -> RED R1, R2a
#   M2  TS_JS_EMIT's `if (_js_full == 1)` refusal deleted                -> RED R2b (rc 0, 4 MiB out)
#   M3  `_ej`'s test `>` (one byte past the cap stored)                 -> RED R2b (rc 0, cap + 1)
#   M4  `_js_cap = 1073741824;` (a literal, not `_output_cap`)           -> RED R2b
#   M5  the type-name count clamped to 512 again                         -> RED R3
#   M6  the pragma copy bounded at 63 again                              -> RED R4 (77, 255)
#   M7  the driver's `bl > 16777215` refusal deleted                     -> RED R5b, R5c (async aaa)
#   M8  the refusal one byte early (`bl > 16777214`)                     -> RED R5a
#   Real tree -> GREEN.
set -u
CC=${CYCC:-}
case $CC in ''|/*) ;; *) CC=$PWD/$CC ;; esac
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
G=emit_js_size_caps
CC=${CC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
fail=0
_ok()   { echo "  ok: $1"; }
_bad()  { echo "  FAIL: $1"; fail=1; }

A=$(head -c 10000 /dev/zero | tr '\0' a)
A2=$(head -c 10100 /dev/zero | tr '\0' a)

# _gen <bytes> <file> — `let vI = "<a…>";` lines, exactly <bytes> long (the last literal sized
# to land on it). The emitter re-emits each line as written, so the file is its own expected JS.
_gen() {
    _n=$1; _sz=0; _i=0
    {
        while [ "$_sz" -lt "$_n" ]; do
            _h="let v$_i = \""
            _full=$((${#_h} + 10003))
            _rem=$((_n - _sz))
            if [ "$_rem" -ge $((_full + 64)) ]; then
                printf '%s%s";\n' "$_h" "$A"; _sz=$((_sz + _full))
            else
                printf '%s%s";\n' "$_h" "$(printf '%s' "$A2" | head -c $((_rem - ${#_h} - 3)))"; _sz=$_n
            fi
            _i=$((_i + 1))
        done
    } > "$2"
}

# _emit <compiler> <in> <tag> — runs --emit-js; leaves $T/<tag>.js, $T/<tag>.err, _rc.
_emit() {
    _rc=0
    "$1" --emit-js "$2" > "$T/$3.js" 2> "$T/$3.err" || _rc=$?
}

# ── R1 — the filed shape, verbatim ──────────────────────────────────────────────────────────
i=0
while [ $i -lt 300 ]; do printf 'let v%d = "%s";\n' $i "$A"; i=$((i + 1)); done > "$T/r1.ts"
n1=$(wc -c < "$T/r1.ts" | tr -d ' ')
_emit "$CC" "$T/r1.ts" r1
o1=$(wc -c < "$T/r1.js" | tr -d ' ')
if [ "$n1" != 3004390 ]; then
    _bad "R1 — the generator wrote $n1 bytes, not the filed 3,004,390"
elif [ "$_rc" = 0 ] && cmp -s "$T/r1.ts" "$T/r1.js"; then
    _ok "R1 — the 3,004,390-byte .ts: rc 0, all $o1 bytes of JS, identical to the source"
else
    _bad "R1 — the 3,004,390-byte .ts: rc $_rc, $o1 bytes of JS (want rc 0 and $n1 identical bytes): $(head -c 200 "$T/r1.err")"
fi
rm -f "$T/r1.ts" "$T/r1.js"

# ── R2 — the refusal, through a scratch compiler whose `_output_cap` is 4 MiB ───────────────
HR=src/common/heap_regions.cyr
CAPLINE='_output_cap = 1073741824;'
if [ "$(grep -c "^$CAPLINE" "$HR")" != 1 ]; then
    _bad "R2 — $HR has no single '$CAPLINE' line to lower (the gate's premise moved)"
else
    sed "s/^$CAPLINE/_output_cap = 4194304;/" "$HR" > "$T/hr.cyr"
    awk -v f="$T/hr.cyr" '
        $0 == "include \"src/common/heap_regions.cyr\"" { while ((getline l < f) > 0) print l; n++; next }
        { print }
        END { if (n != 1) exit 3 }' src/main.cyr > "$T/main_cap.cyr" \
        || _bad "R2 — src/main.cyr does not include $HR exactly once"
    crc=0
    "$CC" < "$T/main_cap.cyr" > "$T/cc_cap" 2> "$T/cc_cap.err" || crc=$?
    chmod +x "$T/cc_cap"
    if [ "$crc" != 0 ] || [ ! -s "$T/cc_cap" ]; then
        _bad "R2 — the 4 MiB-cap compiler did not build (rc $crc): $(grep -v '^note:' "$T/cc_cap.err" | head -3)"
    else
        _gen 4194304 "$T/r2a.ts"
        _emit "$T/cc_cap" "$T/r2a.ts" r2a
        o=$(wc -c < "$T/r2a.js" | tr -d ' ')
        if [ "$_rc" = 0 ] && cmp -s "$T/r2a.ts" "$T/r2a.js"; then
            _ok "R2a — output of exactly the cap (4,194,304 bytes): rc 0, whole"
        else
            _bad "R2a — output of exactly the cap: rc $_rc, $o bytes (want rc 0, 4194304 identical): $(head -c 200 "$T/r2a.err")"
        fi
        _gen 4194305 "$T/r2b.ts"
        _emit "$T/cc_cap" "$T/r2b.ts" r2b
        o=$(wc -c < "$T/r2b.js" | tr -d ' ')
        want='error: --emit-js: output exceeds 4194304 bytes; nothing written'
        if [ "$_rc" = 1 ] && [ "$o" = 0 ] && [ "$(cat "$T/r2b.err")" = "$want" ]; then
            _ok "R2b — one byte past the cap: rc 1, nothing written, '$want'"
        else
            _bad "R2b — one byte past the cap: rc $_rc, $o bytes written, stderr '$(head -c 200 "$T/r2b.err")' (want rc 1, 0 bytes, '$want')"
        fi
        rm -f "$T"/r2?.ts "$T"/r2?.js
    fi
fi

# ── R3 — every type-only name is pruned from `export { }`, however many the module declares ─
# 600 declarations (interface / type alias / export interface, in turn), then a named export
# mixing them with a value and one naming only types: the JS is the value and its export.
i=0
while [ $i -lt 600 ]; do
    case $((i % 3)) in
        0) printf 'interface T%d { a: number; }\n' $i ;;
        1) printf 'type T%d = number;\n' $i ;;
        2) printf 'export interface T%d { b: string; }\n' $i ;;
    esac
    i=$((i + 1))
done > "$T/r3.ts"
printf 'const x = 1;\nexport { T0, T1, T2, T511, T512, T513, T599, x };\nexport { T598, T599 };\n' >> "$T/r3.ts"
printf 'const x = 1;\nexport { x };\n' > "$T/r3.want"
_emit "$CC" "$T/r3.ts" r3
if [ "$_rc" = 0 ] && cmp -s "$T/r3.want" "$T/r3.js"; then
    _ok "R3 — 600 type declarations: every type name pruned from both exports, 'export { x };' left"
else
    _bad "R3 — 600 type declarations: rc $_rc, JS '$(tr '\n' '|' < "$T/r3.js")' (want rc 0, 'const x = 1;|export { x };|')"
fi

# ── R4 — CYRIUS_JSX_PRAGMA is used whole ────────────────────────────────────────────────────
printf 'const e = <div id="a">hi</div>;\n' > "$T/r4.tsx"
for len in 77 255; do
    P=$(head -c $((len - 7)) /dev/zero | tr '\0' P).create
    rc=0
    CYRIUS_JSX_PRAGMA=$P "$CC" --emit-js "$T/r4.tsx" > "$T/r4.js" 2> "$T/r4.err" || rc=$?
    want="const e = $P(\"div\", { id: \"a\" }, \"hi\");"
    if [ "$rc" = 0 ] && [ "$(cat "$T/r4.js")" = "$want" ] && [ ! -s "$T/r4.err" ]; then
        _ok "R4 — a $len-byte CYRIUS_JSX_PRAGMA is called whole"
    else
        _bad "R4 — a $len-byte CYRIUS_JSX_PRAGMA: rc $rc, JS '$(head -c 160 "$T/r4.js")…' (want the whole name)"
    fi
done
# One byte more is the env reader's refusal (6.6.20, every knob): a warning naming it, the default
# `h` and its prelude — never a cut name.
P=$(head -c 249 /dev/zero | tr '\0' P).create
rc=0
CYRIUS_JSX_PRAGMA=$P "$CC" --emit-js "$T/r4.tsx" > "$T/r4.js" 2> "$T/r4.err" || rc=$?
if [ "$rc" = 0 ] && [ "$(cat "$T/r4.err")" = 'warning: ignoring CYRIUS_JSX_PRAGMA: its value is longer than 255 bytes' ] \
    && [ "$(tail -n 1 "$T/r4.js")" = 'const e = h("div", { id: "a" }, "hi");' ] && grep -q '^function h(' "$T/r4.js"; then
    _ok "R4 — a 256-byte CYRIUS_JSX_PRAGMA: the env reader's warning, the default h and its prelude"
else
    _bad "R4 — a 256-byte CYRIUS_JSX_PRAGMA: rc $rc, stderr '$(cat "$T/r4.err")', last line '$(tail -n 1 "$T/r4.js" | head -c 120)'"
fi

# ── R5 — a source the 24-bit spans cannot address is refused, the last one they can is whole ─
# A filler of `let` lines and a tail whose fn would read as async and whose names would come
# from the wrong offset if a span wrapped; the expected JS is the filler + the tail as the
# emitter re-indents it (streamed into cmp: two 16 MiB files at most under $T, never three).
TAIL='function fff() { return 1; }
let zzz = 42;
'
TAILJS='function fff() {
  return 1;
}
let zzz = 42;
'
FILL=$((16777215 - ${#TAIL}))
_gen $FILL "$T/r5.ts"
printf '%s' "$TAIL" >> "$T/r5.ts"
n5=$(wc -c < "$T/r5.ts" | tr -d ' ')
_emit "$CC" "$T/r5.ts" r5
if [ "$n5" != 16777215 ]; then
    _bad "R5a — the generator wrote $n5 bytes, not 16,777,215"
elif [ "$_rc" = 0 ] && { head -c $FILL "$T/r5.ts"; printf '%s' "$TAILJS"; } | cmp -s - "$T/r5.js"; then
    _ok "R5a — a 16,777,215-byte source: rc 0, whole, its last fn not async and its names its own"
else
    _bad "R5a — a 16,777,215-byte source: rc $_rc, tail '$(tail -n 4 "$T/r5.js" | tr '\n' '|' | head -c 120)' (want '$(printf '%s' "$TAILJS" | tr '\n' '|')')"
fi
rm -f "$T/r5.js"
# R5b one byte more (2^24: a token as long as the source would not fit the length field);
# R5c the tail again, past 16 MiB — the shape that came out async and misnamed.
printf ' ' >> "$T/r5.ts"
for row in b c; do
    [ "$row" = c ] && printf '%s' "$TAIL" >> "$T/r5.ts"
    n5=$(wc -c < "$T/r5.ts" | tr -d ' ')
    _emit "$CC" "$T/r5.ts" r5
    want="error: --emit-js: the source is $n5 bytes, over the 16777215 that 24-bit token spans address; nothing written"
    o=$(wc -c < "$T/r5.js" | tr -d ' ')
    if [ "$_rc" = 1 ] && [ "$o" = 0 ] && [ "$(cat "$T/r5.err")" = "$want" ]; then
        _ok "R5$row — a $n5-byte source: rc 1, nothing written, refused by name"
    else
        _bad "R5$row — a $n5-byte source: rc $_rc, $o bytes written (tail '$(tail -n 4 "$T/r5.js" | tr '\n' '|' | head -c 120)'), stderr '$(head -c 200 "$T/r5.err")' (want rc 1, 0 bytes, '$want')"
    fi
done
rm -f "$T/r5.ts" "$T/r5.js"

# ── R6 — a file that fills the token table, or the table of lists, is whole or refused ──────
# `;class C {;;;..}`: a token each, and next to no node.
for row in a:262138 b:262139; do
    { printf ';class C {'; head -c "${row#*:}" /dev/zero | tr '\0' ';'; printf '}'; [ "${row%:*}" = a ] || printf '\nf();'; } > "$T/r6.ts"
    _emit "$CC" "$T/r6.ts" r6
    if [ "${row%:*}" = a ]; then rc=0; js='class C {
}'; err=; else rc=1; js=; err='error: --emit-js: line 2: ts lex error, code 2; nothing written'; fi
    if [ "$_rc" = "$rc" ] && [ "$(cat "$T/r6.js")" = "$js" ] && [ "$(cat "$T/r6.err")" = "$err" ]; then
        _ok "R6${row%:*} — ${row#*:} lone \`;\` in a class: rc $rc${err:+, $err}"
    else
        _bad "R6${row%:*} — ${row#*:} lone \`;\` in a class: rc $_rc, JS '$(tr '\n' '|' < "$T/r6.js" | head -c 80)', stderr '$(head -c 160 "$T/r6.err")' (want rc $rc, '$js', '$err')"
    fi
done
# Nine blocks of 7,000 empty ones take two places each of the 131,072 in the table; the names follow.
for row in c:5000 d:8000; do
    n=${row#*:}
    awk -v n="$n" 'BEGIN {
        for (b = 0; b < 9; b++) { print "{"; for (i = 0; i < 7000; i++) print "{}"; print "}" }
        printf "import { a0"; for (i = 1; i < n; i++) printf ", a%d", i; print " } from \"m\";\nf();" }' > "$T/r6.ts"
    _emit "$CC" "$T/r6.ts" r6
    tail -n 2 "$T/r6.ts" > "$T/r6.want"
    err='error: --emit-js: line 63020: a file with more syntax than the front end'"'"'s tables hold is not supported; nothing written'
    if [ "${row%:*}" = c ] && [ "$_rc" = 0 ] && tail -n 2 "$T/r6.js" | cmp -s "$T/r6.want" -; then
        _ok "R6c — an import of $n names in front of the table's end: rc 0, whole"
    elif [ "${row%:*}" = d ] && [ "$_rc" = 1 ] && [ ! -s "$T/r6.js" ] && [ "$(cat "$T/r6.err")" = "$err" ]; then
        _ok "R6d — an import of $n names across it: rc 1, nothing written, refused by name"
    else
        _bad "R6${row%:*} — an import of $n names: rc $_rc, $(wc -c < "$T/r6.js") bytes, stderr '$(head -c 200 "$T/r6.err")'"
    fi
done
rm -f "$T"/r6.*

# ── R7 — what is nested too deep is refused; no input ends the compiler by a signal ─────────
_rep() { awk -v n="$1" -v t="$2" 'BEGIN { while (n-- > 0) printf "%s", t }'; }      # _rep N TEXT, on one line
ulimit -c 0 2> /dev/null || :
# (6.8.8: the compiler is an optimized build and takes half the stack for a level, so bare blocks fill the tables first)
# label | in front | what opens a level | the innermost | what closes it | behind | how many levels | the refusal
while IFS='|' read -r l a o m c z n w; do
    [ -n "$l" ] || continue
    for d in 2000 $n; do
        { printf '\n%s' "$a"; _rep "$d" "$o"; printf '%s' "$m"; [ -z "$c" ] || _rep "$d" "$c"; printf '%s;\n' "$z"; } > "$T/r7.ts"
        _rc=0; timeout 60 "$CC" --emit-js "$T/r7.ts" > "$T/r7.js" 2> "$T/r7.err" || _rc=$?
        if [ "$d" = 2000 ]; then
            if [ "$_rc" = 0 ] && [ -s "$T/r7.js" ] && [ ! -s "$T/r7.err" ]; then _ok "R7 $l at $d — rc 0, written"
            else _bad "R7 $l at $d — rc $_rc, stderr '$(head -c 160 "$T/r7.err")' (want rc 0)"; fi
        elif [ "$_rc" = 1 ] && [ ! -s "$T/r7.js" ] && [ "$(cat "$T/r7.err")" = "error: --emit-js: line 2: $w; nothing written" ]; then
            _ok "R7 $l at $d — rc 1, $w"
        else _bad "R7 $l at $d — rc $_rc, $(wc -c < "$T/r7.js") bytes, stderr '$(head -c 160 "$T/r7.err")' (want rc 1, none, 'line 2: $w')"; fi
    done
done <<'ROWS'
elements|x = |<a>|t|</a>||9000 200000|ts lex error, code 21
braces-in-markup|x = <a>{|{a:|1|}|}</a>|80000|ts lex error, code 21
templates|x = |`${|1|}`||9000|ts lex error, code 21
brackets|x = |(|a|)||80000|syntax nested this deep is not supported
objects|x = |{a:|1|}||60000|syntax nested this deep is not supported
prefixes|x = |!|a|||200000|syntax nested this deep is not supported
new|x = |new |a|||250000|syntax nested this deep is not supported
types|let x: |[|a|]||80000|syntax nested this deep is not supported
type-arguments|f|<A||>|()|40000|syntax nested this deep is not supported
patterns|let |[|a|]| = b|80000|syntax nested this deep is not supported
blocks||{||}||80000|a file with more syntax than the front end's tables hold is not supported
labelled blocks||a:{||}||60000|syntax nested this deep is not supported
members|x = a|.b||||80000|syntax nested this deep is not supported
ROWS
# Two kinds of nesting that fit alone and not together: elements inside as many brackets, and under as long a chain, as the
# compiler's stack holds by itself. That number is looked for, since it is the frames' (6.8.8: 19,940 and 38,221, twice what
# a plain build of the compiler holds): with the elements too it is refused, and no signal.
# _deep <brackets | chain> <how many> <elements>: the exit in _rc
_deep() {
    { printf 'x = '
      if [ "$1" = brackets ]; then _rep "$2" '('; _rep "$3" '<a>'; printf 'b'; _rep "$3" '</a>'; _rep "$2" ')'
      else _rep "$3" '<a>'; [ "$3" -gt 0 ] || printf 'a'; _rep "$3" '</a>'; _rep "$2" '.b'; fi
      printf ';\n'; } > "$T/r7a.ts"
    _rc=0; timeout 60 "$CC" --emit-js "$T/r7a.ts" > "$T/r7.js" 2> "$T/r7.err" || _rc=$?
}
for k in brackets chain; do
    lo=2000; hi=60000      # the first is written, the second refused
    while [ $((hi - lo)) -gt 20 ]; do
        mid=$(((lo + hi) / 2)); _deep "$k" "$mid" 0
        if [ "$_rc" = 0 ]; then lo=$mid; else hi=$mid; fi
    done
    _deep "$k" "$lo" 8180
    if [ "$lo" -gt 2000 ] && [ "$_rc" = 1 ] && [ ! -s "$T/r7.js" ] && grep -q 'syntax nested this deep is not supported' "$T/r7.err"; then _ok "R7 elements in $k — $lo of them alone are written, 8180 elements too are refused by name"
    else _bad "R7 elements in $k — $lo of them alone are written, and 8180 elements too end with rc $_rc, $(wc -c < "$T/r7.js") bytes, '$(head -c 160 "$T/r7.err")' (want rc 1, refused by name)"; fi
done
rm -f "$T"/r7*

if [ "$fail" = 0 ]; then echo "PASS $G"; exit 0; fi
echo "FAIL $G"
exit 1
