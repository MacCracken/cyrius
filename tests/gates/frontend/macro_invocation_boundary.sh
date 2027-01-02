#!/bin/sh
# Gate: what a function-like macro's call is, and what its expansion says (src/frontend/lex/pp/macro.cyr).
#
# A NAME IS A CALL only where an identifier starts and in code (6.6.6). PP_MACRO_PASS took any upper-case byte for the
# start of a name: with `#define ID(a) (a)`, `myID(5)` became `my((5))` and called another fn, and `"ID(5) literal"`
# lost two of its bytes. Both were silent.
# NOTHING IN A COMMENT IS A CALL (6.8.2). Until 6.6.6 a `(` left open in a comment deleted the code down to the next `)`;
# from then on a call in a comment that closed on its line was expanded, and prose that gave the macro another number of
# arguments stopped the compile. A comment inside a call's arguments, or in a body, is a comment too.
# Since 6.8.9 a line that is a comment and nothing else is left out as its file is taken in, and the pass never sees it
# (PP_TAKE_IN): one with a blank, another `#` or a byte over 127 behind its `#`. One with a letter there stays, for it could
# be a word of the language, and so does one with a digit or a sign (`#-- M(`): axes 8 and 12 and rows C1, C2 and C4 have a
# comment line of each kind, and the second of them is the pass's own to step over. CHANGELOG [6.8.9]
# A LITERAL IN AN ARGUMENT IS ONE PIECE (the user's D3 of 6.8.2, 2026-12-23; docs/development/issues/archived/
# 2026-12-23-a-function-like-macros-argument-is-split-inside-a-literal.md): a `,` `)` or `(` in a string or a char
# literal was read as the call's own.
#
# AXES 1 - 12, x86_64, each program against a twin: the same program with the macro RENAMED to one that cannot match, or
# with the call expanded by hand. Equal exit status and byte-identical binaries; no expected value is typed.
#   1  `myID(5)` calls myID                      2  the same after a `_`
#   3  a call inside a string is its bytes       4  ... in a string over two lines
#   5  a call still expands                      6  ... at byte 0 of the file
#   7  the twins of 1 - 4 compile as with no macro at all
#   8  a `(` left open in a comment              9  ... in a comment after code
#  10  a call on an attribute line expands      11  ... wrapped onto the next line
#  12  a `)` in a later comment closes nothing
# ROWS, each on every target this box can run, and compiled for the two Macs: the exit status, and every error and warning
# line.
#   W  a parameter's name in the body is a whole word
#   C  a comment: around a definition, in a wrapped call, in a body
#   B  the bytes of a string or char literal in an argument, and the lines of what follows a wrapped call
#   F  the six filed lines                      L  the value of a literal in an argument
#   O  a literal left open: the lexer's own error, at the literal
#   X  what stays: 511 bytes of arguments, a comma in `{ }` and `| |`, a macro's name in an argument
#   Q  a parameter's name in a literal of the body stays as it is written (agent default a6)
# On real hardware: tests/tcyr/crossos/macro_expansion_with_include.tcyr.
#
# mutant: left_boundary src/frontend/lex/pp/macro.cyr PP_MACRO_START "if (CCLASS(load8(S + _SRCB + ip - 1)) >= 2) { return 0; }" => "" -> "axis 1 "
# mutant: call_in_a_string src/frontend/lex/pp/macro.cyr PP_MACRO_START "if (lst != 0) { return 0; }" => "if (lst == 3) { return 0; }" -> "axis 3 "
# mutant: state_stands_still src/frontend/lex/pp/pass.cyr PP_MACRO_PASS "var adv = 1;" => "var adv = 0;" -> "axis 4 "
# mutant: never_a_call src/frontend/lex/pp/macro.cyr PP_MACRO_START "if (c < 65) { return 0; }" => "return 0;" -> "a5 did not compile"
# mutant: attribute_is_a_comment src/frontend/lex/pp/directive.cyr PP_LEXST_AT "if (LEXATTRWORD(base, i, n) != 0) { return 0; }" => "" -> "a11 did not compile"
# mutant: a_byte_at_a_time src/frontend/lex/pp/macro.cyr PP_EXPAND "if (wl == 0) { wl = 1; }" => "if (arg < 0) { wl = 1; }" -> "W1 "
# mutant: a_number_is_bytes src/frontend/lex/pp/macro.cyr PP_EXPAND "if (wl == 0) { wl = 1; }" => "if (CCLASS(load8(body + bi)) < 3) { wl = 1; }" -> "W6 "
# mutant: a_name_begins_so src/frontend/lex/pp/macro.cyr _pp_param "if (load8(names + at + l) == 0) { return k; }" => "return k;" -> "W7 "
# mutant: comment_is_a_call src/frontend/lex/pp/macro.cyr PP_MACRO_START "if (lst != 0) { return 0; }" => "if (PP_LEXST_INSTR(lst) == 1) { return 0; }" -> "C1 "
# mutant: comment_is_text src/frontend/lex/pp/macro.cyr PP_EXPAND "ap = _pp_arg_put(def, &args, ap, 32);" => "ap = _pp_arg_put(def, &args, ap, c);" -> "C5 "
# mutant: comment_is_nothing src/frontend/lex/pp/macro.cyr PP_EXPAND "ap = _pp_arg_put(def, &args, ap, 32);" => "" -> "C9 "
# mutant: comment_is_counted src/frontend/lex/pp/macro.cyr PP_EXPAND "if (was != 3) {" => "if (1 == 1) {" -> "C16 "
# mutant: body_comment_is_text src/frontend/lex/pp/macro.cyr PP_EXPAND "if (bst == 3) { break; }" => "" -> "C12 "
# mutant: newline_is_a_blank src/frontend/lex/pp/macro.cyr _pp_arg_lit "if (c == 10) { e = 110; }" => "if (c == 10) { c = 32; }" -> "B1 "
# mutant: newline_is_itself src/frontend/lex/pp/macro.cyr _pp_arg_lit "if (c == 10) { e = 110; }" => "" -> "B7 "
# mutant: backslash_twice src/frontend/lex/pp/macro.cyr _pp_arg_lit "if (was != 2) { ap = _pp_arg_put(def, args, ap, 92); }" => "ap = _pp_arg_put(def, args, ap, 92);" -> "B2 "
# mutant: backslash_cr src/frontend/lex/pp/macro.cyr _pp_arg_lit "if (nx == 10) { e = 114; }" => "" -> "B4 "
# mutant: include_in_a_call src/frontend/lex/pp/macro.cyr PP_EXPAND "== 0x002220656C696640" => "== 1" -> "C18 "
# mutant: nul_ends_it src/frontend/lex/pp/macro.cyr _pp_arg_lit "if (c == 0) { e = 48; }" => "" -> "B5 "
# mutant: literal_comma src/frontend/lex/pp/macro.cyr PP_EXPAND "elif (was + st != 0) { ap" => "elif (was + st != 0 && c != 44) { ap" -> "F1 "
# mutant: literal_close src/frontend/lex/pp/macro.cyr PP_EXPAND "elif (was + st != 0) { ap" => "elif (was + st != 0 && c != 41) { ap" -> "F3 "
# mutant: literal_open src/frontend/lex/pp/macro.cyr PP_EXPAND "elif (was + st != 0) { ap" => "elif (was + st != 0 && c != 40) { ap" -> "F5 "
# mutant: open_unasked src/frontend/lex/pp/macro.cyr PP_MACRO_CALLABLE "if (_pp_args_open(S, lp, bl) == 1) { return 0; }" => "" -> "O1 "
# mutant: open_char_unasked src/frontend/lex/pp/macro.cyr _pp_args_open "if (was >= 4) { if (st < 4) { if (c != 39) { return 1; } } }" => "" -> "O3 "
# mutant: code_nul_unasked src/frontend/lex/pp/macro.cyr _pp_args_open "if (c == 0) { if (was == 0 || was == 2 || was == 5) { return 1; } }" => "" -> "O5 "
# mutant: body_literal src/frontend/lex/pp/macro.cyr PP_EXPAND "if (bwas + bst == 0) { arg" => "if (1 == 1) { arg" -> "Q1 "
set -eu
G=macro_invocation_boundary
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
export WINEPREFIX="$D/wp"
trap '_wine_down "$WINEPREFIX"; rm -rf "${D:?}"' EXIT
mkdir -p "$D/cc" "$D/w"
cd "$ROOT"

pass=0; fail=0
ulimit -c 0 2>/dev/null || true

# compile $1.cyr -> $1.bin. Fails loudly on a failed compile or an empty binary.
compile() {
    rc=0
    ( "$CC" < "$D/$1.cyr" > "$D/$1.bin" 2> "$D/$1.err" ) || rc=$?
    if [ "$rc" -ne 0 ]; then
        printf '  FAIL: %s did not compile: %s\n' "$1" \
            "$(grep -m1 error "$D/$1.err" | cut -c1-90)"
        fail=$((fail+1)); return 0
    fi
    if [ ! -s "$D/$1.bin" ]; then
        printf '  FAIL: %s compiled to an EMPTY binary\n' "$1"; fail=$((fail+1)); return 0
    fi
    chmod +x "$D/$1.bin"
    return 0
}
run_exit() { got=0; ( "$D/$1.bin" ) >/dev/null 2>&1 || got=$?; }

# Each probe is written twice: once with the macro named `ID`, once with it named
# `ZID`. The twin keeps the directive, so the two differ only in whether the name
# can be found in the body — nothing else about the file changes.
twin() { sed 's/#define ID(/#define ZID(/' "$D/$1.cyr" > "$D/$1t.cyr"; }
# ── axis 1 — the filed shape.
cat > "$D/a1.cyr" <<'EOF'
#define ID(a) (a)
fn myID(a): i64 { return 9; }
fn my(a): i64 { return 7; }
var r = myID(5);
syscall(60, r);
EOF
twin a1; compile a1; compile a1t
if [ -s "$D/a1.bin" ] && [ -s "$D/a1t.bin" ]; then
    run_exit a1; got1=$got
    run_exit a1t; gotT=$got
    if [ "$got1" != "$gotT" ]; then
        printf '  FAIL: axis 1 — `myID(5)` exits %s, the renamed-macro twin %s\n' "$got1" "$gotT"
        fail=$((fail+1))
    elif ! cmp -s "$D/a1.bin" "$D/a1t.bin"; then
        printf '  FAIL: axis 1 — same exit (%s) but not the twin bytes\n' "$got1"
        fail=$((fail+1))
    else
        printf '  ok: axis 1 — a macro name inside an identifier is not an invocation (exit %s, twin-identical)\n' "$got1"
        pass=$((pass+1))
    fi
fi

# ── axis 2 — `_` before the name.
cat > "$D/a2.cyr" <<'EOF'
#define ID(a) (a)
fn my_ID(a): i64 { return 11; }
fn my_(a): i64 { return 3; }
var r = my_ID(5);
syscall(60, r);
EOF
twin a2; compile a2; compile a2t
if [ -s "$D/a2.bin" ] && [ -s "$D/a2t.bin" ]; then
    run_exit a2; got2=$got
    run_exit a2t; gotT=$got
    if [ "$got2" = "$gotT" ] && cmp -s "$D/a2.bin" "$D/a2t.bin"; then
        printf '  ok: axis 2 — `_` is an identifier byte too (exit %s, twin-identical)\n' "$got2"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 2 — `my_ID(5)` exits %s, twin %s, bytes %s\n' "$got2" "$gotT" \
            "$(cmp -s "$D/a2.bin" "$D/a2t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi

# ── axis 3 — single-line string literal. The program measures its own literal.
cat > "$D/a3.cyr" <<'EOF'
#define ID(a) (a)
var s = "ID(5) literal";
var n = 0;
while (load8(s + n) != 0) { n = n + 1; }
syscall(60, n);
EOF
twin a3; compile a3; compile a3t
if [ -s "$D/a3.bin" ] && [ -s "$D/a3t.bin" ]; then
    run_exit a3; got3=$got
    run_exit a3t; gotT=$got
    if [ "$got3" = "$gotT" ] && cmp -s "$D/a3.bin" "$D/a3t.bin"; then
        printf '  ok: axis 3 — a string literal keeps its bytes (%s, the twin answer)\n' "$got3"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 3 — literal measures %s, the twin %s\n' "$got3" "$gotT"
        fail=$((fail+1))
    fi
fi

# ── axis 4 — MULTI-LINE string: the state has to cross the newline.
printf '#define ID(a) (a)\nvar s = "line1\nID(5) here";\nvar n = 0;\nwhile (load8(s + n) != 0) { n = n + 1; }\nsyscall(60, n);\n' > "$D/a4.cyr"
twin a4; compile a4; compile a4t
if [ -s "$D/a4.bin" ] && [ -s "$D/a4t.bin" ]; then
    run_exit a4; got4=$got
    run_exit a4t; gotT=$got
    if [ "$got4" = "$gotT" ] && cmp -s "$D/a4.bin" "$D/a4t.bin"; then
        printf '  ok: axis 4 — a MULTI-LINE string keeps its bytes (%s, the twin answer)\n' "$got4"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 4 — literal measures %s, the twin %s\n' "$got4" "$gotT"
        fail=$((fail+1))
    fi
fi

# ── axis 5 — over-correction guard: a real invocation still expands.
cat > "$D/a5.cyr" <<'EOF'
#define DBL(a) ((a) * 2)
var r = DBL(21);
syscall(60, r);
EOF
compile a5
if [ -s "$D/a5.bin" ]; then
    run_exit a5
    if [ "$got" = "42" ]; then
        printf '  ok: axis 5 — a real invocation still expands (exit 42)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis 5 — `DBL(21)` exits %s, want 42\n' "$got"
        fail=$((fail+1))
    fi
fi

# ── axis 6 — over-correction guard at byte 0 of the FILE. The boundary test reads
#    the byte BEFORE the name, so offset 0 needs its own arm.
printf 'DBL(20);\n#define DBL(a) syscall(60, (a) + 3)\n' > "$D/a6.cyr"
compile a6
if [ -s "$D/a6.bin" ]; then
    run_exit a6
    if [ "$got" = "23" ]; then
        printf '  ok: axis 6 — an invocation at byte 0 still expands (exit 23)\n'
        pass=$((pass+1))
    else
        printf '  FAIL: axis 6 — invocation at byte 0 exits %s, want 23\n' "$got"
        fail=$((fail+1))
    fi
fi

# ── axis 7 — anti-vacuous. The twins carry a macro that is DEFINED but unmatched;
#    prove that is the same thing as having no macro at all, so axes 1-4 are not
#    comparing two equally-broken compiles. Derived a third way: the `#define` line
#    is replaced by a comment of its own, so the file keeps its line count.
nv=0
for probe in a1 a2 a3 a4; do
    sed 's/^#define ID(.*/# no macro at all/' "$D/$probe.cyr" > "$D/${probe}n.cyr"
    compile "${probe}n"
    if [ -s "$D/${probe}n.bin" ] && cmp -s "$D/${probe}t.bin" "$D/${probe}n.bin"; then
        nv=$((nv+1))
    fi
done
if [ "$nv" -eq 4 ]; then
    printf '  ok: axis 7 — an unmatched macro compiles like no macro at all (4/4 probes)\n'
    pass=$((pass+1))
else
    printf '  FAIL: axis 7 — only %s of 4 twins match the no-macro build\n' "$nv"
    fail=$((fail+1))
fi

# ── axis 8 — a `(` left open in a whole-line comment. The twin renames the MACRO and leaves the comment as written, so
#    the two files differ only in whether that `M(` can be found. Read as a call it takes the code down to the next `)`.
cat > "$D/a8.cyr" <<'EOF'
#define M(a) 0
# TODO: fix M(
#TODO: fix M(
var r = 42;
var t = 1;
syscall(60, r + t);
EOF
sed 's/^#define M(/#define ZM(/' "$D/a8.cyr" > "$D/a8t.cyr"
compile a8; compile a8t
if [ -s "$D/a8.bin" ] && [ -s "$D/a8t.bin" ]; then
    run_exit a8; got8=$got
    run_exit a8t; gotT=$got
    if [ "$got8" = "$gotT" ] && cmp -s "$D/a8.bin" "$D/a8t.bin"; then
        printf '  ok: axis 8 — an unbalanced `(` in a comment keeps the code below it (exit %s, the twin answer)\n' "$got8"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 8 — a `(` in a comment took code: exit %s, twin %s, bytes %s\n' "$got8" "$gotT" \
            "$(cmp -s "$D/a8.bin" "$D/a8t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi

# ── axis 9 — the same in a comment after code.
cat > "$D/a9.cyr" <<'EOF'
#define M(a) 0
var r = 42;  # see M(
var t = 1;
syscall(60, r + t);
EOF
sed 's/^#define M(/#define ZM(/' "$D/a9.cyr" > "$D/a9t.cyr"
compile a9; compile a9t
if [ -s "$D/a9.bin" ] && [ -s "$D/a9t.bin" ]; then
    run_exit a9; got9=$got
    run_exit a9t; gotT=$got
    if [ "$got9" = "$gotT" ] && cmp -s "$D/a9.bin" "$D/a9t.bin"; then
        printf '  ok: axis 9 — a TRAILING comment does not eat the next line (exit %s, the twin answer)\n' "$got9"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 9 — a `(` in a comment after code took code: exit %s, twin %s, bytes %s\n' "$got9" "$gotT" \
            "$(cmp -s "$D/a9.bin" "$D/a9t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi

# ── axis 10 — an ATTRIBUTE line is code, not a comment (PP_LEXST_AT): a call there expands. Against the same file with
#    the call expanded by hand.
cat > "$D/a10.cyr" <<'EOF'
#define N(a) (a + 1)
#inline fn f(): i64 { return N(5); }
var r = f();
syscall(60, r);
EOF
sed 's/return N(5);/return (5 + 1);/' "$D/a10.cyr" > "$D/a10t.cyr"
compile a10; compile a10t
if [ -s "$D/a10.bin" ] && [ -s "$D/a10t.bin" ]; then
    run_exit a10; gotA=$got
    run_exit a10t; gotT=$got
    if [ "$gotA" = "$gotT" ] && cmp -s "$D/a10.bin" "$D/a10t.bin"; then
        printf '  ok: axis 10 — a macro on an ATTRIBUTE line still expands (exit %s, the hand-expanded answer)\n' "$gotA"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 10 — attribute-line expansion: exit %s, hand-expanded %s, bytes %s\n' "$gotA" "$gotT" \
            "$(cmp -s "$D/a10.bin" "$D/a10t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi

# ── axis 11 — ... and a call that wraps onto the next line. A blank line keeps the hand-expanded twin's line count.
printf '#define ADD(a,b) (a + b)\n#inline fn f(): i64 { return ADD(1,\n2); }\nvar r = f();\nsyscall(60, r);\n' > "$D/a11.cyr"
printf '#define ADD(a,b) (a + b)\n#inline fn f(): i64 { return (1 + 2); }\n\nvar r = f();\nsyscall(60, r);\n' > "$D/a11t.cyr"
compile a11; compile a11t
if [ -s "$D/a11.bin" ] && [ -s "$D/a11t.bin" ]; then
    run_exit a11; gotW=$got
    run_exit a11t; gotT=$got
    if [ "$gotW" = "$gotT" ] && cmp -s "$D/a11.bin" "$D/a11t.bin"; then
        printf '  ok: axis 11 — a WRAPPED invocation on an attribute line expands (exit %s, the hand-expanded answer)\n' "$gotW"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 11 — wrapped attribute-line invocation: exit %s, hand-expanded %s, bytes %s\n' "$gotW" "$gotT" \
            "$(cmp -s "$D/a11.bin" "$D/a11t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi

# ── axis 12 — a `)` in a LATER comment, legal prose, closed the comment's `(` and two statements went with it.
cat > "$D/a12.cyr" <<'EOF'
#define M(a) 0
# TODO: fix M(
#TODO: fix M(
var r = 42;
var t = 1;
# and then ) done
#and then ) done
syscall(60, r + t);
EOF
sed 's/^#define M(/#define ZM(/' "$D/a12.cyr" > "$D/a12t.cyr"
compile a12; compile a12t
if [ -s "$D/a12.bin" ] && [ -s "$D/a12t.bin" ]; then
    run_exit a12; gotC=$got
    run_exit a12t; gotT=$got
    if [ "$gotC" = "$gotT" ] && cmp -s "$D/a12.bin" "$D/a12t.bin"; then
        printf '  ok: axis 12 — a stray `)` in a LATER comment cannot close an earlier one (exit %s, the twin answer)\n' "$gotC"
        pass=$((pass+1))
    else
        printf '  FAIL: axis 12 — stray `)` closed the comment paren: exit %s, twin %s, bytes %s\n' "$gotC" "$gotT" \
            "$(cmp -s "$D/a12.bin" "$D/a12t.bin" && echo same || echo differ)"
        fail=$((fail+1))
    fi
fi
# ── the rows ───────────────────────────────────────────────────────────────────────────────────────────────────────
LEGS=""
for d in $(drv_distinct target); do
    drv_emit "$d" "$D/cc" || { echo "FAIL: $G: $d: $DRV_WHY"; exit 1; }
    LEGS="$LEGS $d"
    if [ "$(drv "$d" runs)" = none ]; then continue; fi
    drv_runs "$d" || { echo "  SKIP: the $(drv "$d" label) runs ($DRV_WHY); their programs are compiled"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
done
cd "$D/w"
# row <id> <what> <exit status, or no: refused> <the error and warning lines wanted, | between, `-` none> <source>
# In a source `@` is a `'`, and the escapes are printf's: \n, \r, \0000 (a NUL), \\ (a backslash).
row() {
    printf '%b' "$5" | tr '@' "\047" > p.cyr
    : > want
    if [ "$4" != - ]; then printf '%s\n' "$4" | tr '|' '\n' > want; fi
    for d in $LEGS; do
        leg=$(drv "$d" label)
        rc=0
        timeout 60 "$D/cc/$d.emit" < p.cyr > "p.$leg" 2> err || rc=$?
        DRV_IMAGE=0
        if [ "$3" != no ]; then drv_wrote "$d" "$rc" "p.$leg" err "$1 ($leg): $2" || DRV_IMAGE=1; fi
        # the call no fn answers is said once by name; what the target's link step adds to it is not this gate's
        grep -aE '^(error|warning):' err | grep -avE "reachable (call site|undefined)|function\\(s\\) called" > got || true
        if ! cmp -s got want; then bad "$1 ($leg): $2: rc $rc, said: $(cut -c1-140 got | head -4 | tr '\n' '|')"; continue; fi
        if [ "$3" = no ]; then
            if [ "$rc" = 0 ] || [ -s "p.$leg" ]; then bad "$1 ($leg): $2: BUILT"; else ok "$1 ($leg): $2: refused"; fi
            continue
        fi
        if [ "$DRV_IMAGE" != 1 ]; then continue; fi
        if [ "$rc" != 0 ] || [ ! -s "p.$leg" ]; then bad "$1 ($leg): $2: does not compile, rc $rc"; continue; fi
        if ! drv_runs "$d"; then ok "$1 ($leg): $2: compiled"; continue; fi
        x=0
        DRV_TIMEOUT=60 drv_run "$d" "$D/cc" "$D/w/p.$leg" > /dev/null 2>&1 < /dev/null || x=$?
        if [ "$x" = "$3" ]; then ok "$1 ($leg): $2: $3"; else bad "$1 ($leg): $2: exit $x, want $3"; fi
        rm -f "p.$leg.exe"
    done
}
M='#define M(a) a\n'
N='#define N(a, b) b\n'
A='#define A(a, b) a + b\n'
S='syscall(60, s);\n'
S0='syscall(60, load8(s));\n'
S1='syscall(60, load8(s + 1));\n'

echo "W. a parameter's name is a whole word"
row W1 "the end of a name" 6 - "#define M(a) (xa + a)\nvar xa = 5;\nvar x1 = 9;\nvar s = M(1);\n$S"
row W2 "a digit of a number" 11 - "#define M(a) (a + 0xa)\nvar s = M(1);\n$S"
row W3 "a name that begins with _" 6 - "#define M(a) (_a + a)\nvar _a = 5;\nvar s = M(1);\n$S"
row W4 "the start of a name" 6 - "#define M(a) (a1 + a)\nvar a1 = 5;\nvar s = M(1);\n$S"
row W5 "the end of a keyword" 4 - "#define F(n) fn n(): i64 { return 4; }\nF(g)\nsyscall(60, g());\n"
row W6 "letters of a number" 7 - "#define M(x1, e) (0x1 + x1 + e)\nvar s = M(4, 2);\n$S"
row W7 "a longer parameter, and a shorter one" 213 - "#define T(aa, a, aaa) (a * 100 + aa * 10 + aaa)\nvar s = T(1, 2, 3);\n$S"
row W8 "a field's name is a word" 5 - "#define M(a) (p.a + 1)\nstruct P { a; b; }\nvar p = P { 3, 4 };\nvar s = M(b);\n$S"

echo "C. a comment"
row C1 "prose above the definition" 5 - "# M(a, b) adds\n#M(a, b) adds\n${M}syscall(60, M(5));\n"
row C2 "... below it" 5 - "${M}# see M(1, 2) for more\n#M(1, 2) is more\nsyscall(60, M(5));\n"
row C3 "... after code" 5 - "${M}var s = 5;   # M(a, b): two of them, M(\n$S"
row C4 "a quote in one opens nothing" 5 - "${M}# it@s M(\"x\n#it@s M(\"x\nvar s = M(5);   # M(@x) and more\n$S"
row C5 "in a wrapped call" 3 - "${A}var s = A(1, # one\n2);\n$S"
row C6 "... with a comma" 3 - "${A}var s = A(1, # a, b\n2);\n$S"
row C7 "... with a )" 3 - "${A}var s = A(1, # a )\n2);\n$S"
row C8 "... with quotes" 3 - "${A}var s = A(1, # don@t \"x\n2);\n$S"
row C9 "... it still parts two words" 3 - "${M}fn f(): i64 { M(return# three\n3); return 5; }\nsyscall(60, f());\n"
row C10 "... it does not take the rest of the expansion with it" 2 - "#define S(a, b) a; b\nvar x = 0; var y = 7;\nfn f(): i64 { S(x = 1 # set x\n, y = 2); return y; }\nsyscall(60, f());\n"
row C11 "... before the )" 1 - "${M}var s = M(1 # c\n);\n$S"
row C12 "at the end of a body" 1 - "#define M(a) a # note a\nvar s = M(1);\n$S"
row C13 "... with the ) after the call" 1 - "#define M(a) (a # note\nvar s = M(1));\n$S"
row C14 "an attribute in a body is code" 4 - "#define F(g) #inline fn g(): i64 { return 4; }\nF(k)\nsyscall(60, k());\n"
row C15 "a ) in one ends no call" no "error: function-like macro 'M': an invocation has no closing ')'" "${M}var s = M(1 # )\nsyscall(60, 0);\n"
row C16 "one longer than the arguments may be" 1 - "${M}var s = M(1 # $(printf '%0600d' 0)\n);\n$S"
row C17 "a conditional in a wrapped call" 3 - "${A}var s = A(1,\n#ifdef CYRIUS_ARCH_AARCH64\n2\n#else\n1 + 1\n#endif\n);\n$S"
printf 'x = 2;\n' > two.cyr
row C18 "an include line in one" no "error: function-like macro 'M': an \`include\` line stands in an invocation's arguments" "${M}var x = 7;\nM(\ninclude \"two.cyr\"\n)\nsyscall(60, x);\n"
row C19 "... and one the source only spells" 5 - "${M}var s = M(5 #@file \"two.cyr\" 1\n);\n$S"

echo "B. the bytes of a literal, and the lines below"
row B1 "a newline in a string" 10 - "${M}var s = M(\"a\nb\");\n$S1"
row B2 "... after a backslash" 10 - "${M}var s = M(\"a\\\\\nb\");\n$S1"
row B3 "a CR in a string" 13 - "${M}var s = M(\"a\rb\");\n$S1"
row B4 "... after a backslash, and its newline" 140 - "${M}var s = M(\"a\\\\\r\nb\");\nsyscall(60, load8(s + 1) * 10 + load8(s + 2));\n"
row B5 "a NUL in a string" 98 - "${M}var s = M(\"a\0000b\");\nsyscall(60, load8(s + 2));\n"
row B6 "... and the argument after it" 7 - "${N}var s = N(\"a\0000b\", 7);\n$S"
row B7 "a two-line string used twice: the line of an error after it" no "error:<source>:3:14: undefined variable 'zz' (missing include or enum?)" "#define D(a) load8(a) + load8(a + 1)\nvar s = D(\"a\nb\"); var t = zz;\n$S"
row B8 "... its value" 107 - "#define D(a) load8(a) + load8(a + 1)\nvar s = D(\"a\nb\");\n$S"
row B9 "a call over three lines, and an error after it" no "error:<source>:4:6: undefined variable 'zz' (missing include or enum?)" "#define T(a, b, c) a + b + c\nvar s = T(1,\n2,\n3) + zz;\n$S"
row B10 "a newline in a char literal" 10 - "${M}var s = M(@\n@);\n$S"
row B11 "a NUL in a char literal" 3 - "${M}var s = M(@\0000@);\nsyscall(60, s + 3);\n"
row B12 "a CR in a char literal" 13 - "${M}var s = M(@\r@);\n$S"
row B13 "a wrapped call in a file with CR LF" 3 - "#define A(a, b) a + b\r\nvar s = A(1,\r\n 2);\r\nsyscall(60, s);\r\n"

echo "F. the filed lines"
Z='syscall(60, 0);\n'
row F1 "a comma in a string" 0 - "${M}var s = M(\"x,y\");\n$Z"
row F2 "a comma in a char literal" 0 - "${M}var s = M(@,@);\n$Z"
row F3 "a ) in a string" 0 - "${M}var s = M(\"x)y\");\n$Z"
row F4 "a ) in a char literal" 0 - "${M}var s = M(@)@);\n$Z"
row F5 "a ( in a string" 0 - "${M}var s = M(\"(\");\n$Z"
row F6 "a comma in the second of two strings" 0 - "${N}var s = N(\"a\", \"b,c\");\n$Z"

echo "L. a literal's value"
row L1 "a comma" 44 - "${M}var s = M(\"x,y\");\n$S1"
row L2 "... in a char literal" 44 - "${M}var s = M(@,@);\n$S"
row L3 "a )" 41 - "${M}var s = M(\"x)y\");\n$S1"
row L4 "... in a char literal" 41 - "${M}var s = M(@)@);\n$S"
row L5 "a (" 40 - "${M}var s = M(\"(\");\n$S0"
row L6 "... in a char literal, the second argument" 40 - "${N}var s = N(1, @(@);\n$S"
row L7 "the second of two strings" 44 - "${N}var s = N(\"a\", \"b,c\");\n$S1"
row L8 "an escaped quote and a comma" 44 - "${M}var s = M(\"\\\\\",\");\n$S1"
row L9 "an escaped backslash ends the string" 92 - "${N}var s = N(\",\", \"\\\\\\\\\");\n$S0"
row L10 "an escaped @" 83 - "${A}var s = A(@\\\\@@, @,@);\n$S"
row L11 "the char literal of a @" 83 - "${A}var s = A(@@@, @,@);\n$S"
row L12 "a \" in a char literal, a @ in a string" 34 - "#define N(a, b) a\nvar s = N(@\"@, \"it@s, \");\n$S"
row L13 "a string in parentheses" 7 - "${N}var s = N((\"a,b)\"), 7);\n$S"
row L14 "a # in a string" 2 - "${N}var s = N(\"a # b, c\", 2);\n$S"
row L15 "... in a char literal" 37 - "${A}var s = A(@#@, 2);\n$S"
row L16 "two strings joined over two lines" 41 - "${M}var s = M(\"a,\" +\n\"b)\");\nsyscall(60, load8(s + 3));\n"
row L17 "on an attribute line" 44 - "#define M(a) load8(a)\n#inline fn f(): i64 { return M(\",\"); }\nsyscall(60, f());\n"
row L18 "a comma in a string over two lines" 98 - "${M}var s = M(\"a,\nb\");\nsyscall(60, load8(s + 3));\n"

echo "O. a literal left open"
UN="unterminated string literal"
MB="multi-byte char literal not supported"
row O1 "a string" no "error:<source>:2:11: $UN" "${M}var s = M(\"abc);\nsyscall(60, 0);\n"
row O2 "... the second argument" no "error:<source>:2:14: $UN" "${N}var s = N(1, \"abc);\nsyscall(60, 0);\n"
row O3 "a char literal" no "error:<source>:2:11: $MB" "${M}var s = M(@a);\nvar t = @b@;\nsyscall(60, 0);\n"
row O4 "... with nothing in it" no "error:<source>:2:11: $MB" "${M}var s = M(@\n);\nvar t = @b@;\nsyscall(60, 0);\n"
row O5 "a NUL in code" no "error:<source>:2:12: unexpected character (0x00)" "${M}var s = M(5\0000 + 3);\n$S"
row O6 "a NUL after a backslash" no "error:<source>:2:13: unknown string escape" "${M}var s = M(\"a\\\\\0000b\");\n$S"
row O7 "a string after a call that closes" no "error:<source>:3:9: $UN" "${M}var s = M(\")\");\nvar t = \"abc;\n$S"

echo "X. what stays"
P507=$(printf '%0507d' 0)
row X1 "511 bytes of arguments, a newline two of them" 48 - "${M}var s = M(\"$P507\n\");\n$S0"
row X2 "512" no "error: function-like macro 'M': an invocation's arguments exceed 511 bytes" "${M}var s = M(\"0$P507\n\");\n$S0"
row X3 "a comma in braces parts two arguments" no "error: function-like macro 'M': takes 1 argument, given 2" "${M}struct P { x; y; }\nvar s = M(P { 1, 2 });\n$Z"
row X4 "... in a closure's list" no "error: function-like macro 'M': takes 1 argument, given 2" "${M}fn f(): i64 { var q = M(|x, y| x + y); return 3; }\nsyscall(60, f());\n"
row X5 "a call with no )" no "error: function-like macro 'M': an invocation has no closing ')'" "${M}var s = M(\"(\";\n$Z"
UD="warning: undefined function 'M'"
row X6 "a macro's name in an argument is not expanded" no "$UD" "#define M(a) (a + 1)\nvar s = M(M(1));\n$S"
row X7 "... nor in a body" no "$UD" "#define M(a) (a * 2)\n#define A(a, b) M(a + b)\nvar s = A(1, 2);\n$S"

echo "Q. a parameter's name in a literal of the body"
row Q1 "a char literal" 98 - "#define M(a) (a + @a@)\nvar s = M(1);\n$S"
row Q2 "a string" 97 - "#define M(a) \"x a y\"\nvar s = M(5);\nsyscall(60, load8(s + 2));\n"
row Q3 "... the whole of it" 97 - "#define M(a) \"a\"\nvar s = M(zz);\n$S0"
row Q4 "... after an escaped quote" 97 - "#define M(a) \"\\\\\"a\"\nvar s = M(5);\n$S1"
row Q5 "code after a literal" 98 - "#define M(a) load8(\"a\") + a\nvar s = M(1);\n$S"
row Q6 "a \" in a char literal opens no string" 35 - "#define M(a) (@\"@ + a)\nvar s = M(1);\n$S"

if [ "$fail" -gt 0 ] || [ "$GATE_FAILS" -gt 0 ]; then
    echo "FAIL: $G: $fail of $((pass + fail)) axes and $GATE_FAILS row(s) failed ($GATE_ROWS passed)"
    exit 1
fi
if [ "$pass" != 12 ] || [ "$GATE_ROWS" -lt 588 ]; then echo "FAIL: $G: only $pass axes and $GATE_ROWS rows ran"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $pass axes against their twins, $GATE_ROWS rows on every target$DRV_NOTYET_SAID"
