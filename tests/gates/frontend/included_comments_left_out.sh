#!/bin/sh
# tests/gates/frontend/included_comments_left_out.sh — 6.8.9
#
# A FILE'S COMMENT LINES ARE LEFT OUT AS IT IS TAKEN IN (src/frontend/lex/pp/directive.cyr PP_TAKE_IN), the entry's too: 44 %
# of a fold's text is such lines, and each walk over the program read them again. Nobody may notice. What the lines are, and
# what they are not:
#
#   L  the line numbers, the columns and the lines that a message shows, below and between comment lines of every kind
#   W  each `#` word of the language does what it did, between comment lines that look like it
#   S  a `#` at the start of a line inside a string, or as a character, is data
#   B  a comment behind code stays: a message shows the line whole
#   E  an error at a file's end is placed on its last line that is not blank, be that a comment
#   H  a `#host_only` below comment lines is found (the first 4,096 bytes of a file as it stands)
#   M  90 MiB of comment in three files are a program of a few bytes; and the entry's do not count in the finished text
#
# mutant: words_taken src/frontend/lex/pp/directive.cyr _pp_cmt_line "d == 13 || d > 127" => "d == 13 || d == 64 || d > 127" -> "W"
# mutant: string_cut src/frontend/lex/pp/directive.cyr PP_TAKE_IN "if (bol == 1) { if (st == 0) { if (i < lim) { i = _pp_cmt_line(b, i, n); } } }" => "if (bol == 1) { if (i < lim) { i = _pp_cmt_line(b, i, n); } }" -> "S"
# mutant: behind_code_taken src/frontend/lex/pp/directive.cyr PP_TAKE_IN "        store8(b + o, c);\n" => "        if (c == 35) { if (st == 3) { if (i < lim) { i = _lex_eol(b, i, n); c = 10; st = 0; } } }\n        store8(b + o, c);\n" -> "B"
# mutant: last_line_taken src/frontend/lex/pp/directive.cyr PP_TAKE_IN "    while (lim > 0 && load8(b + lim - 1) != 10) { lim = lim - 1; }\n" => "    if (lim < n) { lim = lim + 1; }\n" -> "E"
# mutant: break_taken src/frontend/lex/pp/directive.cyr _pp_cmt_line "return _lex_eol(b, q, n);" => "return _lex_eol(b, q, n) + 1;" -> "L"
# mutant: looked_late src/frontend/lex/pp/pass.cyr _pp_include_line "if (top == 1) { if (PP_IS_HOST_ONLY(out + op, nr) == 1) { PP_NOTE_HOST_ONLY(fname); } }" => "nr = PP_TAKE_IN(out + op, nr); if (top == 1) { if (PP_IS_HOST_ONLY(out + op, nr) == 1) { PP_NOTE_HOST_ONLY(fname); } }" -> "H"
# mutant: nothing_taken src/frontend/lex/pp/directive.cyr _pp_cmt_line "    if (load8(b + q) != 35) { return i; }\n" => "    return i;\n" -> "M"
# CHANGELOG [6.8.9]
set -u
G=included_comments_left_out
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE CYRIUS_WX
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1
ulimit -c 0
ln -s "$ROOT/lib" lib

# each row's program as the entry, and taken in by one: runs <row> <file> <exit code>, says <row> <file> <the message's lines>
runs() {
    for w in entry file; do
        f=$2; [ "$w" = entry ] || { f=by.cyr; printf 'include "%s"\n' "$2" > by.cyr; }
        rc=0; "$CC" < "$f" > o 2> e || rc=$?
        if [ "$rc" != 0 ]; then bad "$1 ($w): rc $rc: $(grep -a -m1 '^error' e | cut -c1-200)"; continue; fi
        chmod +x o; rc=0; ./o > out 2>&1 || rc=$?
        if [ "$rc" = "$3" ]; then ok "$1 ($w)"; else bad "$1 ($w): the program exits $rc, want $3: $(head -c 200 out)"; fi
    done
}
says() {
    for w in entry file; do
        f=$2; n='<source>'; [ "$w" = entry ] || { f=by.cyr; n=$2; printf 'include "%s"\n' "$2" > by.cyr; }
        rc=0; "$CC" < "$f" > o 2> e || rc=$?
        sed "s|^\\([a-z]*\\):F:|\\1:$n:|" "$3" > want
        grep -v '^note: ' e > got || true
        if cmp -s want got; then ok "$1 ($w)"; else bad "$1 ($w): rc $rc, line $(cmp want got 2>/dev/null | sed 's/.*line //') differs: $(diff want got | head -6 | tr '\n' '|' | cut -c1-300)"; fi
    done
}

# L: twelve kinds of comment line, each followed by a line with an error in it
awk 'BEGIN {
    n = split("# a word|#|##|#\t tab|    # further in|\t# it'"'"'s one|# \"a quote|#\342\200\224 a dash|# #@file \"x.cyr\" 1|  ## twice|# var u0 = 1;|#", K, "|")
    print "fn f(a: i64): i64 { return a; }"
    for (i = 1; i <= n; i++) { print K[i]; if (i % 3 == 0) print K[i] "\r"; if (i % 4 == 0) print ""; printf "    var v%d = f(%d) + u%d;\n", i, i, i }
    print "# last"
}' > l.cyr
awk '/u[0-9]+;$/ { c = index($0, " + u") + 3; u = substr($0, c, length($0) - c)
    printf "error:F:%d:%d: undefined variable '"'"'%s'"'"' (missing include or enum?)\n    %s\n    ", NR, c, u, $0
    for (i = 1; i < c; i++) printf " "; print "^" }' l.cyr > l.want
[ "$(grep -c '^error' l.want)" = 12 ] || bad "L the fixture has $(grep -c '^error' l.want) errors, want 12"
says "L lines, columns and the lines shown" l.cyr l.want

cat > w.cyr <<'X'
# a file of every word
#define TWO 2
#inline
# inline
fn one(): i64 { return 1; }
#ifdef TWO
# else
var a = 2;
#else
#ifdef TWO
#endif
var a = 90;
# endif
#endif
# derive(accessors)
#derive(accessors)
# between
struct P {
    # a field
    x: i64;
    ## another
    y: i64;   # behind
}
#ifndef TWO
# var a = 7;
var a = 91;
#elif TWO == 2
var b = 10;
#endif
#must_use
fn m(): i64 { return 7; }
#assert sizeof(P) == 16;
#ifplat x86
# not this
var c = 20;
#endplat
var p = P { 3, 4 };
var q = m();
syscall(60, one() + a + b + c + P_x(&p) + P_y(&p) + q - 5);
X
runs "W every # word between comment lines" w.cyr 42
cat > d.cyr <<'X'
#define ADD(p, q) (p + q)   # two
# define ADD(p, q) (p - q)
fn sum(a, b): i64 {
    return ADD(
        # the first
        a,
        #
        b);
}
syscall(60, sum(40, 2));
X
rc=0; "$CC" < d.cyr > o 2> e || rc=$?; x=0; chmod +x o; ./o || x=$?
if [ "$rc$x" = 042 ]; then ok "W a macro's call over comment lines"; else bad "W a macro's call over comment lines: rc $rc, exit $x: $(head -2 e | tr '\n' '|')"; fi
printf '#ref "r.toml"\n# ref "no.toml"\n#reference\nsyscall(60, kk);\n' > r.cyr; printf '# c\nkk = 42\n' > r.toml
runs "W #ref" r.cyr 42
printf '# one\n# two\n#bounds\n# three\nfn g(i): i64 { var b: u8[4]; return b[i]; }\nsyscall(60, g(9) + 1);\n' > b.cyr
rc=0; "$CC" < b.cyr > o 2> e || rc=$?; chmod +x o; x=0; ./o > out 2>&1 || x=$?
if [ "$rc$x" = 0134 ] && grep -qx 'bounds: index 9 out of \[0, 4) at <source>:5' out; then ok "W #bounds in the leading block"; else bad "W #bounds in the leading block: rc $rc, exit $x: $(head -c 200 out)"; fi
printf '# a module\nprivate\n# its own\nfn hid(): i64 { return 1; }\n# #@file "s2.cyr" 1\nfn pub1(): i64 { return hid(); }\n' > s1.cyr
printf 'include "s1.cyr"\n# of the entry\n#@file "s1.cyr" 1\nsyscall(60, hid());\n' > s2.cyr
rc=0; "$CC" < s2.cyr > o 2> e || rc=$?
if [ "$rc" = 1 ] && grep -q "^error:<source>:4:17: 'hid' is private to its file" e; then ok "W a forged #@file is still a comment"; else bad "W a forged #@file: rc $rc: $(head -2 e | tr '\n' '|')"; fi

# the marks that `cyrius build` writes above the program, a module's and the program's own first line
printf '# a prelude\n#@module "m.cyr" 2\n# of the module\nvar m = ya;\n#@srcline\n# of the program\n\nvar b = yb;\n' > k.cyr
rc=0; "$CC" < k.cyr > o 2> e || rc=$?
if [ "$rc" = 1 ] && grep -q "^error:m.cyr:2:9: undefined variable 'ya'" e && grep -q "^error:<source>:3:9: undefined variable 'yb'" e; then ok "W #@module and #@srcline"
else bad "W #@module and #@srcline: rc $rc: $(grep '^error' e | head -2 | tr '\n' '|')"; fi

cat > s.cyr <<'X'
# strings
var s = "one
# two
    ## three
#
#ifdef NOPE
four";
# 'a' "b
var h = '#';
var i = '
';
# five
var t = "x\"
# y";
fn len(p): i64 { var n = 0; while (load8(p + n) != 0) { n = n + 1; } return n; }
fn hashes(p): i64 { var n = 0; var k = 0; while (load8(p + n) != 0) { if (load8(p + n) == 35) { k = k + 1; } n = n + 1; } return k; }
if (len(s) != 41) { syscall(60, len(s)); }
if (hashes(s) != 5) { syscall(60, 2); }
if (len(t) != 6) { syscall(60, 100 + len(t)); }
if (h != 35) { syscall(60, 4); }
if (i != 10) { syscall(60, 5); }
syscall(60, 42);
X
runs "S strings over several lines, '#' and a line break as characters" s.cyr 42

printf '# x\nvar a = 1;   # why a is one\n# y\nvar b = a + zz;   # and "b" too\n# z\n' > c.cyr
printf "error:F:4:13: undefined variable 'zz' (missing include or enum?)\n    var b = a + zz;   # and \"b\" too\n                ^\n" > c.want
says "B a comment behind code" c.cyr c.want

# the last line: a comment, one with blank lines behind it, one with no line break, code
i=0
for t in '# the end\n' '# the end\n\n  \n' '# the end' '    # the end\n'; do
    i=$((i + 1)); printf "fn f(): i64 {\n# in it\n    return 1;\n$t" > "e$i.cyr"
    rc=0; "$CC" < "e$i.cyr" > o 2> e || rc=$?
    l=$(printf "$t" | sed -n '/./{p;q;}'); c=$((${#l} + 1))
    if [ "$rc" = 1 ] && grep -q "^error:<source>:4:$c: expected '}', got end of file" e && [ "$(sed -n 2p e)" = "    $l" ]; then ok "E the last line, $i"
    else bad "E the last line, $i: rc $rc, want 4:$c: $(head -2 e | tr '\n' '|')"; fi
done

{ awk 'BEGIN { for (i = 0; i < 30; i++) print "# the module is for a system with files and processes, and says so below" }'; echo '#host_only'; echo 'fn h(): i64 { return 1; }'; } > host.cyr
printf 'kernel;\ninclude "host.cyr"\nvar x = h();\n' > h.cyr
rc=0; "$CC" < h.cyr > o 2> e || rc=$?
if [ "$rc" = 1 ] && grep -q 'host.cyr' e; then ok "H #host_only below 30 comment lines"; else bad "H #host_only below 30 comment lines: rc $rc: $(head -2 e | tr '\n' '|')"; fi

# ... and in the first 4,096 bytes of the file as it stands, as before: 70 such lines are more
{ awk 'BEGIN { for (i = 0; i < 70; i++) print "# the module is for a system with files and processes, and says so below" }'; echo '#host_only'; echo 'fn h(): i64 { return 1; }'; } > host.cyr
rc=0; "$CC" < h.cyr > o 2> e || rc=$?
if [ "$rc" = 0 ]; then ok "H ... but not below 70"; else bad "H ... but not below 70: rc $rc: $(head -2 e | tr '\n' '|')"; fi

awk 'BEGIN { s = sprintf("%126s", ""); gsub(/ /, "x", s); for (i = 0; i < 30 * 8192; i++) print "#" (i % 2 ? " " : "#") s }' > big1.cyr
for i in 2 3; do ln big1.cyr "big$i.cyr"; done
printf 'include "big1.cyr"\ninclude "big2.cyr"\ninclude "big3.cyr"\nsyscall(60, 42);\n' > big.cyr
rc=0; CYRIUS_STATS=1 "$CC" < big.cyr > o 2> e || rc=$?; n=$(sed -n 's|^  source: *\([0-9]*\) / .*|\1|p' e)
x=0; if [ "$rc" = 0 ]; then chmod +x o; ./o || x=$?; fi
if [ "$rc$x" = 042 ] && [ "${n:-0}" -gt 737280 ] && [ "${n:-0}" -lt 740000 ]; then ok "M 90 MiB of comment are $n bytes: 737,280 line breaks and the rest"; else bad "M 90 MiB of comment: rc $rc, exit $x, source: ${n:-?}: $(grep -a -m1 '^error' e | cut -c1-200)"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: a file's comment lines are left out, and nothing else tells"
