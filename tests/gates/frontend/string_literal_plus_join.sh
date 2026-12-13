#!/bin/sh
# Gate: string literals joined by `+` are ONE literal; a pair the lexer cannot join is refused by name (6.7.19, the user's
# D1, 2026-12-11, and its defaults a1 / a2; the proposal docs/development/proposals/archived/2026-10-13-adjacent-string-
# literal-concatenation.md, spelled with `+`).
#
# THE CHANGE: `"ab" + "c"` is the bytes of each piece in order, one NUL and one intern — byte-identical to `"abc"` and the
# same pointer. Until 6.7.19 it compiled as the SUM OF TWO ADDRESSES (no diagnostic). The lexer joins
# (src/frontend/lex/string.cyr `_lex_str_join` / `_lex_join_scan`): spaces, tabs, CR, LF and `#` comments may sit between
# a piece, the `+` and the next piece; it STOPS at an include boundary (a `#@file` marker line), at an attribute word,
# and, on the line an attribute token was emitted on, at that line's LF (a1). A `"a" + "b"` left unjoined reaches the
# parser and is refused at its `+` (a2: `_strjoin_refuse` in the expression primary, the const evaluator, the #assert
# message tail, #deprecated and #pe_import), never compiled. The byte-exact rows on every host are
# tests/tcyr/crossos/string_literal_plus_join.tcyr; this gate holds the diagnostics, the stops and the mutants. Four
# legs: x86_64, aarch64 (the tree's cross compiler; runs under qemu-aarch64), cx (main_cx; runs under the tree's cxvm)
# and PE (CYRIUS_TARGET_WIN=1; runs under wine in a private prefix) — a refusal by its exact error / warning lines and
# no binary, a run by its exit code with no error or warning line.
#   J1   `"ab" + "c"` is the pointer `"abc"` is, and its bytes                       J2  one NUL, after the last piece
#   J3   an error two lines below a three-line join names its own line            J3b no join: LEX alone counts the LFs
#   J4   an unterminated second piece is named at ITS quote and line              J4b a third piece likewise
#   J5   `"\x4" + "1"`: an escape never crosses a boundary (bad hex digit)
#   J6   include boundary: an included file ending `var s = "a" +`, the includer `"b";` -> the refusal, not a join
#   J6b  the same through a `const` (the const evaluator's refusal)               J6c an included file opening `+ "b";`
#   J7   `#assert 1 == 1, "a" + "b"` joins (runs)       J7b a failing one prints the joined message
#   J7c  `#assert 1 == 1, "a" +<LF>"b"` does not join: the refusal, once         J7d `+` leading the next line, too
#   J7e  a message whose LAST piece spans a line: the tail is read on that line (`_str_tok_end`)
#   J7f  a message spanning a raw LF, then `+<LF>"c"`: the attribute line's end still stops the join (the stop keys on
#        the literal's OPENING line, not its closing quote's)          J7g  a later piece spanning one likewise
#   J7h  off an attribute line, a piece spanning a raw LF joins across the next LF as any piece does
#   J7i  a FAILING #assert whose message is refused: the refusal alone, no `#assert failed: <first piece>` (the 6.6.10
#        rule: an error the assert reports itself drops its failure line)      J7j  the same in a fn body
#   J7k  the same in an impl body (`_impl_dir`)
#   J8   `"a" "b"` stays `expected ';', got string` (juxtaposition is not adopted: D1)
#   J9   `include "x" + "y"` and `include "x" "y"` are refused by name (the include tail rule, 6.7.17's D29)
#   J10  `#deprecated("a" +<LF>"b")` is refused, and nothing is recorded (no warning at the call)
#   J11  `#pe_import("kernel32.dll" +<LF>"x", ..)` is refused
#   J12  an attribute word between pieces stops the join (the attribute is the error)
#   J13  an `#ifdef` arm between pieces joins with the TAKEN arm (a `#@a+` marker line on aarch64)
#   J14  `"abc" + 1` is still a pointer offset, `"a" + 'b'` still pointer + 98 (a char never joins)
#   J14b `"a" +% "b"` is not a join (the wrapping add of two pointers, as in 6.7.18)
#   J14c `"a" ++ "b"` is not a join (`unexpected '+'`, as in 6.7.18)
#   J14d `"a" +| "b"` and `"a" +? "b"` are not joins (lib/overflow.cyr's adds of two pointers, as in 6.7.18)
#   J14e `"a" += "b"` is not a join (`unexpected '='`, as in 6.7.18)
# MUTATION LEDGER (2026-12-11, lane strcat S1; a scratch copy of the tree with the one change, its 2-stage cycc run as
# CYCC=, so every leg's compiler carries the mutant):
#   the LFs counted on every scan (join or not)    -> RED J3 J3b J4 J4b J6 J6b J6c J12 on 4 legs, 32 (lines drift)
#   the LFs never committed on a join                        -> RED J3 J4 J4b on 4 legs, 12 (lines lag)
#   a NUL written after every piece                          -> RED J1 J2 J7b J7h J13 on 4 legs, 20 (strlen stops early)
#   the scan crossing a `#@file` marker                      -> RED J6 J6b J6c on 4 legs, 12 (joined across the boundary)
#   the scan crossing the attribute line's LF                -> RED J7c J7d J7f J7g J10 J11 on 4 legs, 24 (joined)
#   the attribute stop keyed on the closing quote's line     -> RED J7f J7g on 4 legs, 8 (joined past the line's end)
#   the parser refusal off (`_strjoin_at` answering 0)       -> RED J6 J6b J6c J7c J7d J7f J7g J10 J11 on 4 legs, 36
#   `_lex_unterm_str` without the joined piece's position    -> RED J4 J4b on 4 legs, 8 (named at the first piece)
#   `_str_tok_end` stopping at the first piece               -> RED J7e on 4 legs, 4 (the tail read on the first line)
#   `_lex_join_scan` stepping one `%` after the `+`          -> RED J14b on 4 legs, 4 (`+%` joined)
#   `_lex_join_scan` accepting a second `+`                  -> RED J14c on 4 legs, 4 (`++` joined)
#   `_lex_join_scan` stepping one `|` or `?` after the `+`   -> RED J14d on 4 legs, 4 (`+|` / `+?` joined)
#   `_lex_join_scan` stepping one `=` after the `+`          -> RED J14e on 4 legs, 4 (`+=` joined)
#   PARSE_STMT's #assert arm without `_asrt_msg_refused`     -> RED J7i J7j J7k on 4 legs, 12 (`#assert failed: a` 1st)
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: string_literal_plus_join: cannot cd to $ROOT"; exit 1; }
CC="${CYCC:-$ROOT/build/cycc}"
case "$CC" in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=string_literal_plus_join
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D for the PE runs (never ~/.wine), torn down with its server dir on exit.
WP="$D/wine"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
NFAIL=0
N=0
bad() { echo "  FAIL: $1"; NFAIL=$((NFAIL + 1)); }

LEGS="x86 pe"
if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then chmod +x "$D/cc_a64"; LEGS="$LEGS a64"
else bad "src/main_aarch64.cyr did not build"; fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] \
   && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then chmod +x "$D/cc_cx" "$D/cxvm"; LEGS="$LEGS cx"
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
QEMU=0; command -v qemu-aarch64 > /dev/null 2>&1 && QEMU=1
WINE=0; command -v wine > /dev/null 2>&1 && WINE=1
[ "$QEMU" = 1 ] || echo "  SKIP: the aarch64 RUNS (qemu-aarch64 not installed; the compiles still run)"
[ "$WINE" = 1 ] || echo "  SKIP: the PE RUNS (wine not installed; the compiles still run)"
# The include fixtures live in the scratch dir, so their includes are absolute.
CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1; export CYRIUS_ALLOW_ABSOLUTE_INCLUDES

comp() {   # <leg> <src> <out>: PRC = the compiler's rc (from $ROOT, where `include "lib/.."` resolves)
    PRC=0
    case "$1" in
        x86) timeout 60 "$CC" < "$2" > "$3" 2> "$3.err" || PRC=$? ;;
        pe)  CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$2" > "$3" 2> "$3.err" || PRC=$? ;;
        a64) timeout 60 "$D/cc_a64" < "$2" > "$3" 2> "$3.err" || PRC=$? ;;
        cx)  timeout 60 "$D/cc_cx" < "$2" > "$3" 2> "$3.err" || PRC=$? ;;
    esac
}
xrun() {   # <leg> <binary>: XRC = its exit code; 1 = no runner on this box (skipped by name above)
    XRC=0
    case "$1" in
        x86) chmod +x "$2"; timeout 60 "$2" > /dev/null 2>&1 || XRC=$? ;;
        a64) [ "$QEMU" = 1 ] || return 1; chmod +x "$2"; timeout 300 qemu-aarch64 "$2" > /dev/null 2>&1 || XRC=$? ;;
        cx)  timeout 300 "$D/cxvm" < "$2" > /dev/null 2>&1 || XRC=$? ;;
        pe)  [ "$WINE" = 1 ] || return 1
             cp "$2" "$2.exe"
             (cd "$D" && WINEPREFIX="$WP" HOME="$D/whome" XDG_CACHE_HOME="$D/whome/.cache" WINEDEBUG=-all \
                 WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$2.exe" > /dev/null 2>&1) || XRC=$? ;;
    esac
    return 0
}
# refuse <id> <what> <source> <want>: refused on every leg (rc != 0, no binary), its error / warning lines exactly <want>
refuse() {
    printf '%s\n' "$3" > "$D/$1.cyr"
    printf '%s\n' "$4" > "$D/$1.want"
    for leg in $LEGS; do
        o="$D/$1_$leg"
        comp "$leg" "$D/$1.cyr" "$o"
        N=$((N + 1))
        grep -E '^(error|warning)' "$o.err" > "$o.got" || true
        if [ "$PRC" -eq 0 ]; then bad "$1 $leg: $2: rc 0 - want the refusal"
        elif ! cmp -s "$o.got" "$D/$1.want"; then bad "$1 $leg: $2: got $(wc -l < "$o.got") lines: $(tr '\n' '|' < "$o.got")"
        elif [ -s "$o" ]; then bad "$1 $leg: $2: refused, but a binary was written"
        else echo "  ok $1 $leg: $2"; fi
    done
}
# runs <id> <what> <source> <exit>: compiles clean on every leg (no error / warning line), and runs to <exit>
runs() {
    printf '%s\n' "$3" > "$D/$1.cyr"
    for leg in $LEGS; do
        o="$D/$1_$leg"
        comp "$leg" "$D/$1.cyr" "$o"
        N=$((N + 1))
        if [ "$PRC" -ne 0 ] || [ ! -s "$o" ] || grep -qE '^(error|warning)' "$o.err"; then
            bad "$1 $leg: $2: rc $PRC: $(grep -E '^(error|warning)' "$o.err" | tr '\n' '|')"
        elif ! xrun "$leg" "$o"; then echo "  ok $1 $leg: $2 (compiled; its run skipped above)"
        elif [ "$XRC" = "$4" ]; then echo "  ok $1 $leg: $2 (exit $4)"
        else bad "$1 $leg: $2: exit $XRC, want $4"; fi
    done
}
JM="string literals joined by '+' must be separated only by spaces, line breaks and comments (an include boundary, an attribute, or the end of an attribute line ends the join)"
ZZ="undefined variable 'zz' (missing include or enum?)"
AT="#assert: expected \`;\` or the end of the line after the message"
printf 'var s = "a" +\n' > "$D/inc_tail.cyr"
printf 'const C = "a" +\n' > "$D/inc_ctail.cyr"
printf '    + "b";\n' > "$D/inc_head.cyr"

runs J1 '"ab" + "c" is the pointer "abc" is, and its bytes' 'include "lib/string.cyr"
var a = "ab" +
    "c";
var b = "abc";
var r = 1;
if (a == b) { if (strlen(a) == 3) { r = 7; } }
syscall(60, r);' 7
runs J2 'one NUL, after the last piece' 'include "lib/string.cyr"
syscall(60, strlen("ab" +
    "c" + "d"));' 4
refuse J3 'an error two lines below a three-line join names its own line' 'var s = "a" +
    "b" +
    "c"
    ;
var u = zz;' "error:<source>:5:9: $ZZ"
refuse J3b 'no join: the LFs and comments after a literal are counted once' 'var t = "x"
    # a comment
    ;
var u = zz;' "error:<source>:4:9: $ZZ"
refuse J4 'an unterminated second piece: its own quote and line' 'var s = "a" +
    "b;
var t = 1;' "error:<source>:2:5: unterminated string literal"
refuse J4b 'an unterminated third piece likewise' 'var s = "a" +
    "b" + "c
var t = 1;' "error:<source>:2:11: unterminated string literal"
refuse J5 'an escape never crosses a boundary' 'var s = "\x4" + "1";' 'error:<source>:1:10: \x escape: bad hex digit'
refuse J6 'an include boundary ends the join: refused at the included `+`' "include \"$D/inc_tail.cyr\"
\"b\";
syscall(60, 3);" "error:$D/inc_tail.cyr:1:13: $JM"
refuse J6b 'the same through a const' "include \"$D/inc_ctail.cyr\"
\"b\";
syscall(60, 3);" "error:$D/inc_ctail.cyr:1:15: $JM"
refuse J6c 'an included file opening with + "b"' "var s = \"a\"
include \"$D/inc_head.cyr\"
syscall(60, 3);" "error:$D/inc_head.cyr:1:5: $JM"
runs J7 '#assert 1 == 1, "a" + "b" joins' '#assert 1 == 1, "a" + "b"
syscall(60, 3);' 3
refuse J7b 'a failing #assert prints the joined message' '#assert 1 == 2, "a" + "b"
syscall(60, 3);' "error:<source>:1:17: #assert failed: ab"
refuse J7c 'an attribute line LF ends the join: the refusal, once' '#assert 1 == 1, "a" +
"b"
syscall(60, 3);' "error:<source>:1:21: $JM"
refuse J7d 'and with the + leading the next line' '#assert 1 == 1, "a"
+ "b"
syscall(60, 3);' "error:<source>:2:1: $JM"
refuse J7e 'a message whose last piece spans a line: its tail read on that line' '#assert 1 == 1, "a" + "b
c" junk
syscall(60, 3);' "error:<source>:2:4: $AT"
refuse J7f 'an attribute-line message spanning a raw LF: the LF after it still ends the join' '#assert 1 == 1, "a
b" +
"c"
syscall(60, 3);' "error:<source>:2:4: $JM"
refuse J7g 'and a later piece spanning one likewise' '#assert 1 == 1, "a" + "b
c" +
"d"
syscall(60, 3);' "error:<source>:2:4: $JM"
runs J7h 'off an attribute line, a piece spanning a raw LF joins across the next LF' 'include "lib/string.cyr"
var s = "a
b" +
"c";
var r = 1;
if (s == "a
bc") { if (strlen(s) == 4) { r = 7; } }
syscall(60, r);' 7
refuse J7i 'a failing #assert whose message is refused: the refusal alone' '#assert 1 == 2, "a" +
"b"
syscall(60, 3);' "error:<source>:1:21: $JM"
refuse J7j 'the same in a fn body' 'fn f(): i64 {
    #assert 1 == 2, "a" +
"b"
    return 0;
}
syscall(60, f());' "error:<source>:2:25: $JM"
refuse J7k 'the same in an impl body' 'struct P { x: i64; }
impl P {
    #assert 1 == 2, "a" +
"b"
    fn g(self): i64 { return 1; }
}
syscall(60, 3);' "error:<source>:3:25: $JM"
refuse J8 '"a" "b" stays a parse error' 'var s = "a" "b";' "error:<source>:1:13: expected ';', got string"
refuse J9 'include "x" + "y" is refused by name' 'include "lib/syscalls.cyr" + "x"
syscall(60, 3);' "error:<source>:1:28: expected the end of the line after an include's file name"
refuse J9b 'include "x" "y" likewise' 'include "lib/syscalls.cyr" "x"
syscall(60, 3);' "error:<source>:1:28: expected the end of the line after an include's file name"
refuse J10 '#deprecated across its line: refused, nothing recorded' '#deprecated("a" +
"b")
fn f(): i64 { return 0; }
syscall(60, f());' "error:<source>:1:17: $JM"
refuse J11 '#pe_import across its line: refused' '#pe_import("kernel32.dll" +
"x", "WriteFile");
syscall(60, 3);' "error:<source>:1:27: $JM"
refuse J12 'an attribute word between pieces stops the join' 'fn f(): i64 {
    var s = "a" +
#inline
    "b";
    return 0;
}
syscall(60, f());' "error:<source>:3:1: unexpected #inline"
runs J13 'an #ifdef arm between pieces joins with the taken arm' 'var s = "x" +
#ifdef CYRIUS_ARCH_AARCH64
    "a64";
#else
    "other";
#endif
#ifdef CYRIUS_ARCH_AARCH64
var w = "xa64";
#else
var w = "xother";
#endif
var r = 1;
if (s == w) { r = 7; }
syscall(60, r);' 7
runs J14 '"abc" + 1 is a pointer offset; "a" + a char is pointer + 98' 'var r = load8("abc" + 1);
if ("a" + '"'"'b'"'"' != "a" + 98) { r = 1; }
syscall(60, r);' 98
runs J14b '"a" +% "b" is not a join' 'var r = 3;
if ("a" +% "b" == "ab") { r = 1; }
syscall(60, r);' 3
refuse J14c '"a" ++ "b" is not a join' 'var s = "a" ++ "b";' "error:<source>:1:14: unexpected '+'"
runs J14d '"a" +| "b" and "a" +? "b" are not joins' 'include "lib/overflow.cyr"
var r = 3;
if ("a" +| "b" == "ab") { r = 1; }
if ("a" +? "b" == "ab") { r = 2; }
syscall(60, r);' 3
refuse J14e '"a" += "b" is not a join' 'var s = "a" += "b";' "error:<source>:1:14: unexpected '='"
# The corpus floor: 33 rows on four legs. A row or a leg lost reads RED, never green.
[ "$N" -ge 132 ] || bad "floor: $N row-legs ran (floor 132) - rows or legs were lost"
if [ "$NFAIL" -ne 0 ]; then
    echo "FAIL: $G: $NFAIL check(s) failed"
    exit 1
fi
echo "PASS: $G - string literals joined by + are one literal, every stop (an include boundary, an attribute, an attribute line's end) holds, and an unjoined pair is refused by name ($N row-legs on $LEGS) (6.7.19, D1, a1, a2)"
exit 0
