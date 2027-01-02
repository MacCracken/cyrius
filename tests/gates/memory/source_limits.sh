#!/bin/sh
# tests/gates/memory/source_limits.sh — 6.8.9
#
# 64 MiB OF SOURCE, AND A REFUSAL THAT NAMES THE SIZE THAT THE PROGRAM HAS. A game with every engine feature was 26.9 MB
# with its libraries and was refused at 24 MiB, by a message that named a size just over the limit whatever the program's
# was (issue 2026-12-31-a-program-built-from-many-libraries-reaches-the-24-mib-source-limit). And one pass did not ask at
# all: a macro's expansions ran over the end of the output into that pass's own input, so a right program of 62 MiB ended
# with "expected ';', got identifier". The limit is asked once, of the finished text (util.cyr, THE SOURCE IN MEMORY).
#
#   A   63 MiB of the entry's own text
#   B   the issue's `comment 65`: refused, with the size that it has
#   C   twelve files of 8 MiB: refused, with the size of all of them
#   D   seven files of 8 MiB, and a chain of seven in which each takes in the next
#   E   80 MiB that are 40 once an `#ifdef` arm is out: taken in by the entry, and by a file that the entry takes in
#   F   a macro's expansions: 60 MiB of them are the program that they spell, 140 MiB are refused with their size
#   G   the last byte: 67,108,864 bytes compile, with what the bounds and the coverage mode append too; one more is refused
#   K  60 MiB of plain code, functions of 35 lines without a comment: 23 million tokens (the issue's `code 60`, whose functions
#      had one line: 660,000 of them, and 131,072 is the limit for those)
#   I   a derive writes each name of a struct again, and a name may be of any length: one struct's fns of 60 MiB and more
#       behind 40 MiB of text are refused with the size that the program has
#   L   a text without an end is given up at 512 MiB, as the entry and as a file (6.8.8 stopped at 24 MiB)
#   H   an error in a file that is taken in names that file, when its block has the place that the entry's had
#
# The text is code with blanks behind it: what a comment line weighs is included_comments_left_out.sh's.
# mutant: limit_back src/common/util.cyr - "var _SRC_CAP = 67108864;" => "var _SRC_CAP = 25165824;" -> "A"
# mutant: count_stops src/common/util.cyr _src_read "            while (r > 0 && n <= _SRC_MOST) { r = syscall(SYS_READ, fd, S + _SRCB, 65536); if (r > 0) { n = n + r; } }\n" => "" -> "B"
# mutant: file_read_once src/frontend/lex/pp/pass.cyr _pp_include_line "while (nr == mx) {" => "while (mx == 0) {" -> "C"
# mutant: moved_unseen_entry src/frontend/lex/pp/pass.cyr PP_PASS "if (handled == 1) { out = _ppo_room(S, op, bl - ip + _PP_ROOM); }" => "" -> "E by the entry"
# mutant: moved_unseen_file src/frontend/lex/pp/pass.cyr PP_IFDEF_PASS "if (handled == 1) { out = _ppo_room(S, op, bl - ip + _PP_ROOM); }" => "" -> "E by a file"
# mutant: not_brought_home src/common/util.cyr _ppo_home "        _wcopy(S + 0x7400000, _ppo, n);\n" => "" -> "E"
# mutant: macro_unasked src/frontend/lex/pp/pass.cyr PP_MACRO_PASS "                    out = _ppo_room(S, op, bl - ip + _PP_ROOM);   # 6.8.9: nobody asked here\n" => "" -> "F 140 MiB"
# mutant: members_uncounted src/frontend/lex/pp/pass.cyr _pp_derive_line " + 16 * (end - ip)" => "" -> "I long field names"
# mutant: name_uncounted src/frontend/lex/pp/pass.cyr _pp_derive_line " + 4096 * _pp_dh_nl" => "" -> "I a long struct name"
# mutant: entry_without_end src/common/util.cyr _src_read "while (r > 0 && n <= _SRC_MOST) {" => "while (r > 0) {" -> "L the entry"
# mutant: file_without_end src/frontend/lex/pp/pass.cyr _pp_include_line "                if (op + mx > _SRC_MOST) { _src_over(op + mx); }\n" => "" -> "L a file"
# mutant: place_kept src/common/util.cyr _srcb_drop "    _SRCB = 0 - S;\n" => "" -> "H"
# CHANGELOG [6.8.9]
set -u
G=source_limits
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

# text <MiB>: that much code, 1,024 steps of x in each MiB
text() { awk -v n="$1" 'BEGIN { s = sprintf("%1013s", ""); for (i = 0; i < n * 1024; i++) print "x = x + 1;" s }'; }
# end <x>: exit 42 when x is that
end() { echo "if (x == $1) { syscall(60, 42); }"; echo "syscall(60, 1);"; }
# runs <row> <file> [<variable>=<value>]...: it compiles, and the program exits 42
runs() {
    row=$1; f=$2; shift 2
    rc=0; env A= "$@" "$CC" < "$f" > o 2> e || rc=$?
    if [ "$rc" != 0 ]; then bad "$row: rc $rc: $(grep -a -m1 '^error' e | cut -c1-200)"; return; fi
    chmod +x o; rc=0; CYRIUS_COVERAGE_FILE="$T/cov" ./o > /dev/null 2>&1 || rc=$?
    if [ "$rc" = 42 ]; then ok "$row"; else bad "$row: the program exits $rc, want 42"; fi
}
# refused <row> <file> <least> <most>: the size in the message lies between the two
refused() {
    rc=0; "$CC" < "$2" > o 2> e || rc=$?
    size=$(sed -n 's/^error: the program is \([0-9]*\) bytes of source with its includes, and the limit is 67108864$/\1/p' e)
    if [ "$rc" = 1 ] && [ ! -s o ] && [ "${size:-0}" -ge "$3" ] && [ "${size:-0}" -le "$4" ]; then ok "$1 ($size bytes)"
    else bad "$1: rc $rc, want 1 and a size from $3 to $4: $(grep -a -m1 '^error' e | cut -c1-200)"; fi
}

{ echo "var x = 0;"; text 63; end $((63 * 1024)); } > a.cyr
runs "A 63 MiB" a.cyr

awk 'BEGIN { s = sprintf("%125s", ""); gsub(/ /, "x", s); for (i = 0; i < 65 * 8192; i++) print "# " s; print "syscall(60, 42);" }' > b.cyr
refused "B 65 MiB of comment in the entry" b.cyr 68157457 68157457

text 8 > t8
{ echo "var x = 0;"; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do ln t8 "c$i.cyr"; echo "include \"c$i.cyr\""; done; } > c.cyr
refused "C twelve files of 8 MiB" c.cyr $((96 * 1048576)) $((96 * 1048576 + 2000))

{ echo "var x = 0;"; for i in 1 2 3 4 5 6 7; do echo "include \"c$i.cyr\""; done; end $((56 * 1024)); } > d.cyr
runs "D seven files of 8 MiB" d.cyr
for i in 1 2 3 4 5 6 7; do { [ "$i" = 7 ] || echo "include \"d$((i + 1)).cyr\""; cat t8; } > "d$i.cyr"; done
{ echo "var x = 0;"; echo 'include "d1.cyr"'; end $((56 * 1024)); } > d.cyr
runs "D a chain of seven" d.cyr

for i in 1 2; do { echo "#ifdef NOT_HERE"; text 20; echo "#else"; text 20; echo "#endif"; } > "e$i.cyr"; done
printf 'include "e1.cyr"\ninclude "e2.cyr"\n' > e0.cyr
{ echo "var x = 0;"; cat e0.cyr; end $((40 * 1024)); } > e.cyr
runs "E by the entry" e.cyr
{ echo "var x = 0;"; echo 'include "e0.cyr"'; end $((40 * 1024)); } > e.cyr
runs "E by a file" e.cyr

# macro <calls>: each spells 15 KB
macro() {
    awk -v n="$1" 'BEGIN { k = sprintf("%15000s", ""); gsub(/ /, "x", k); k = "K" k
        print "const " k " = 1;\n#define ADD(a) (a + " k ")\nvar x = 0;\nfn f(): i64 {"; for (i = 0; i < n; i++) print "    x = ADD(x);"; print "    return 0;\n}\nf();" }'
    end "$1"
}
macro 4000 > f.cyr
runs "F 60 MiB of expansions" f.cyr
macro 9400 > f.cyr
refused "F 140 MiB of expansions" f.cyr 141000000 143000000

{ echo "var x = 0;"; text 64; end $((64 * 1024)); } > g.cyr
# sized <bytes>: the same program with its second line shorter, so that the entry has that many bytes
sized() { awk -v o=$(($(wc -c < g.cyr) - $1)) 'NR == 2 { print substr($0, 1, length($0) - o); next } { print }' g.cyr; }
sized 67108860 > g0.cyr
refused "G the entry's place in the text is a line of it" g0.cyr 67108865 67108900
sized $((67108860 - size + 67108864)) > g0.cyr
sized $((67108860 - size + 67108865)) > g1.cyr
runs "G 67,108,864 bytes" g0.cyr
runs "G 67,108,864 bytes and both modes" g0.cyr CYRIUS_BOUNDS=1 CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$T/cov"
refused "G one byte more" g1.cyr 67108865 67108865

awk 'BEGIN { for (k = 0; k < 16; k++) b = b "    var c" k " = aa * " k + 3 " + bb;\n    if (c" k " > 100) { bb = c" k " - 1; }\n"
    for (i = 0; t < 60 * 1048576 - 60; i++) { s = sprintf("fn f%06d(aa, bb): i64 {\n%s    return bb + %d;\n}\n", i, b, i % 97); printf "%s", s; t += length(s) }
    # f(1, 0): bb stays 0 until aa * 18 is over 100, which it is not
    printf "if (f%06d(1, 0) == %d) { syscall(60, 42); }\nsyscall(60, 1);\n", i - 1, (i - 1) % 97 }' > k.cyr
runs "K 60 MiB of plain code" k.cyr

# derive <MiB in front> <the derives> <x's behind the struct's name> <x's behind each field's>
derive() {
    awk -v m="$1" -v d="$2" -v a="$3" -v b="$4" 'BEGIN { s = sprintf("%1048575s", ""); for (i = 0; i < m; i++) print s
        n = sprintf("%" a "s", ""); gsub(/ /, "x", n); f = sprintf("%" b "s", ""); gsub(/ /, "x", f)
        k = split(d, D, " "); for (i = 1; i <= k; i++) print "#derive(" D[i] ")"
        print "struct P" n " {"; for (i = 0; i < 250; i++) print "  f" i f ": i64;"; print "}\nsyscall(60, 42);" }'
}
derive 47 "accessors Debug" 1 60000 > i.cyr
refused "I long field names" i.cyr 109000000 110000000
derive 47 "Serialize,strict" 1 60000 > i.cyr
refused "I long field names, a strict reader" i.cyr 109000000 111000000
derive 40 accessors 200000 1 > i.cyr
refused "I a long struct name" i.cyr 142000000 143000000

MORE='^error: the program is more than 536870912 bytes of source with its includes, and the limit is 67108864$'
rc=0; yes 'x = 1;' 2> /dev/null | timeout 60 "$CC" > o 2> e || rc=$?
if [ "$rc" = 1 ] && [ ! -s o ] && grep -q "$MORE" e; then ok "L the entry"; else bad "L the entry: rc $rc: $(head -c 200 e)"; fi
ln -s /dev/zero l1.cyr; printf 'include "l1.cyr"\nsyscall(60, 42);\n' > l.cyr
rc=0; ( ulimit -v 2500000 && exec timeout 60 "$CC" ) < l.cyr > o 2> e || rc=$?
if [ "$rc" = 1 ] && [ ! -s o ] && grep -q "$MORE" e; then ok "L a file"; else bad "L a file: rc $rc: $(head -c 200 e)"; fi

# the walk over this stream maps as many pages as the entry's block had (262,144 bytes and two pages)
{ echo "var y = 1;"; echo "#else"; awk 'BEGIN { s = sprintf("%1013s", ""); for (i = 0; i < 225; i++) print "x = x + 1;" s }'; } > h1.cyr
printf 'var x = 0;\ninclude "h1.cyr"\n' > h.cyr
rc=0; "$CC" < h.cyr > o 2> e || rc=$?
if [ "$rc" = 1 ] && grep -q '^error:h1.cyr:2:1: #else without a matching' e; then ok "H the file's name"; else bad "H the file's name: rc $rc: $(grep -a -m1 '^error' e | cut -c1-200)"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: 64 MiB of source, and a program over that is refused with its size"
