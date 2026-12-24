#!/bin/sh
# Gate: the preprocessor's fixed-size tables refuse, BY NAME, what they cannot hold (6.6.20).
#
# Every row compiles a generated program with build/cycc (or $CYCC) and checks the exit code,
# the diagnostic and — where the program is accepted — what the binary returns.
#
# A. The #if / #ifdef / #ifndef / #ifplat per-level state stack at S+0x197F10 is 64 bytes, one
#    per nesting level. Until 6.6.20 none of its seven push sites (PP_PASS 4, PP_IFDEF_PASS 3)
#    checked the depth: each deeper level wrote its state byte upward through live compiler
#    state — silently, until ~24.8K levels hit the jump-target count, and at ~344K levels the
#    bytes landed in gvar_initval and were baked into the binary as global initialisers (a
#    clean compile that exited 49 where 0 is right). Fix: PP_PUSH_LEVEL refuses depth 65 with
#    a located error, in BOTH passes. Rows: 64 levels compile and run for every arm in the
#    main source (PP_PASS) and in an included file (PP_IFDEF_PASS); 65 levels are refused at
#    the 65th directive; 9000 levels are refused by the same message. the if-nesting overflow bug.
#
# B. The function-like macro table (S+0x192000.., 16 macros). The 17th function-like #define
#    was silently DISCARDED (stored only inside `if (msi < 16)`, no else): a same-name fn was
#    called instead (exit 99 where 10 is right), or the use failed as a misleading "undefined
#    function". A redefinition took its own slot and was never used (first match wins and
#    expansion runs after every definition is in), and a function-like #define in an INCLUDED
#    file became a plain flag — never a macro. Fix: PP_MACRO_SLOT refuses the 17th and a
#    redefinition by name; PP_DEFINE_INCLUDED refuses the included form by name. Rows: 16
#    macros expand; the 17th is refused by name with and without a same-name fn; a
#    redefinition is refused; an included function-like #define is refused, located in the
#    included file; one inside a false #ifdef in an included file is NOT refused, and an
#    included object-like #define still works.
#
# C. The #define / flag table (S+0x190800, 16 names incl. the target's builtins). PP_DEFINE
#    APPENDED every definition, so a repeated name took a slot each time — lib/sigil.cyr's four
#    unconditional `#define LINUX` cost four, `include "lib/sandhi.cyr"` alone used 12 and a
#    consumer could add only 4 #defines before "too many preprocessor #define/flag entries" —
#    and a redefinition's value was never read (PP_GETVAL returns the first match). Fix:
#    PP_FLAG_SLOT; a repeat reuses its slot and the LATEST value wins for the conditionals
#    after it in the same file (not across an include — a known gap: a file's conditionals are
#    evaluated before an included file's #defines are registered). Rows: 20 identical #defines
#    compile; sandhi plus 6 user #defines compile; a redefinition is seen by the conditionals
#    after it in its file and not by those before it, in the main source and in an included
#    file.
#
# D. PP_EXPAND copies a macro's parameter names and an invocation's arguments into fn-local
#    `var pnames[512]` / `var args[512]` — 512 BYTES each — and neither copy was bounded (the define-body copy overflow bug
#    bounded only the #define BODY copy). A 516-byte argument came out as an EMPTY expansion
#    and compiled clean (`f()` returned 0 where 7 is right — a silent miscompile); 518+ smashed
#    PP_EXPAND's frame and cycc died of SIGSEGV; a ~600-byte parameter list did the same from
#    the definition side, and a parameter list with no `)` read past the stored definition
#    (SIGSEGV). Fix: both loops refuse, naming the macro, past 511 bytes of names / arguments
#    and separators, and the parameter loop stops at the definition's end. Rows: the largest
#    argument list and parameter list that fit expand correctly; one byte more, the 516-byte
#    silent-miscompile shape and 600 bytes are refused by name; a parameter list with no `)`
#    is refused by name. PP_EXPAND never compared an invocation's argument count with the
#    macro's parameter count either: extra arguments were dropped, and too few made the
#    substitution read stale bytes of `args` left by an EARLIER call (`#define PICK(a, b) b`,
#    `PICK(3, 4)` then `PICK(9)` compiled clean and the second took 4 — a silent miscompile).
#    Fix: PP_MACRO_ARGCHECK refuses a count mismatch and an invocation with no `)` by name;
#    a zero-parameter macro is still invoked as `Z()` / `Z( )`. Rows: too few, too many, an
#    argument to a zero-parameter macro and an unclosed invocation are refused; `Z()`, `Z( )`,
#    an empty single argument, a nested call and a wrapped call still expand. the PP_EXPAND buffer overflow bug.
#
# MUTATION LEDGER (6.6.20, mutant = this tree with the named change, built by build/cycc and
# run as CYCC=<mutant>):
#   A1. PP_PUSH_LEVEL's `d >= 64` check deleted (the pre-6.6.20 behaviour)  -> RED: every A
#       refusal row (main + include + deep)
#   B1. PP_MACRO_SLOT's `_pp_macro_count >= 16` refusal deleted            -> RED: B 17th rows
#   B2. PP_MACRO_SLOT's redefinition refusal deleted                       -> RED: B redefinition
#   B3. PP_IFDEF_PASS calls PP_DEFINE again, not PP_DEFINE_INCLUDED         -> RED: B included row
#   C1. PP_DEFINE's PP_FLAG_SLOT lookup forced to -1 (append, the pre-6.6.20 behaviour)
#                                                                          -> RED: every C row
#   D1. the bound of an argument's byte deleted (`_pp_arg_put` since 6.8.2) -> RED: D argument rows
# mutant: arguments_unbounded src/frontend/lex/pp/macro.cyr _pp_arg_put "    if (ap >= 512) { PP_MACRO_REFUSE(def, \"an invocation's arguments exceed 511 bytes\"); }\n" => "" -> "arguments of 512 bytes"
#   D2. PP_EXPAND's `pp >= 511` parameter bound deleted                     -> RED: D parameter rows
#   D3. PP_EXPAND's end-of-definition stop deleted                          -> RED: D no-`)` row
#   D4. PP_EXPAND's PP_MACRO_ARGCHECK call deleted                          -> RED: D count rows
#   D5. PP_MACRO_ARGCHECK's `closed == 0` refusal deleted                   -> RED: D unclosed row
#   D6. PP_MACRO_ARGCHECK's blank-argument exemption deleted                -> RED: D `Z()` rows
#   real tree                                                              -> GREEN
set -eu
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC="${CYCC:-$ROOT/build/cycc}"
case "$CC" in /*) ;; *) CC="$(pwd)/$CC" ;; esac   # comp() runs from $WORK
[ -x "$CC" ] || { echo "FAIL: pp_table_caps: $CC missing"; exit 1; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: pp_table_caps: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
ulimit -c 0 2>/dev/null || true
NFAIL=0
NROWS=0
bad() { echo "  FAIL: $1"; NFAIL=$((NFAIL + 1)); }

# comp <src>: compile $WORK/<src> from $WORK (relative includes resolve there). Sets $rc; the
# binary is $WORK/out, stderr $WORK/err.
comp() {
    rc=0
    ( cd "$WORK" && "$CC" < "$1" > out 2> err ) || rc=$?
}
# run_ec: the exit code of $WORK/out, or CCFAIL when the compile emitted nothing.
run_ec() {
    [ -s "$WORK/out" ] || { printf 'CCFAIL'; return 0; }
    chmod +x "$WORK/out"
    _e=0; "$WORK/out" > /dev/null 2>&1 || _e=$?
    printf '%s' "$_e"
}
# accept <label> <src> <want-exit>: must compile clean and run to <want-exit>.
accept() {
    NROWS=$((NROWS + 1))
    comp "$2"
    if [ "$rc" != 0 ]; then bad "$1: compile rc $rc, want 0"; head -3 "$WORK/err"; return 0; fi
    _got=$(run_ec)
    [ "$_got" = "$3" ] || bad "$1: exit $_got, want $3"
}
# refuse <label> <src> <stderr-substring>: must fail (rc 1) and say <stderr-substring>.
refuse() {
    NROWS=$((NROWS + 1))
    comp "$2"
    [ "$rc" = 1 ] || { bad "$1: compile rc $rc, want 1"; return 0; }
    grep -qF -- "$3" "$WORK/err" || { bad "$1: diagnostic missing '$3'"; head -3 "$WORK/err"; }
}

# ── A. #if-family nesting stack ──────────────────────────────────────────────────────────
NEST_MSG='#if/#ifdef/#ifndef/#ifplat nesting exceeds 64 levels'
# nest <file> <levels> <directive>: <levels> nested <directive> lines, as many #endif, nothing
# inside — so the program below them is the same whichever way each arm evaluates.
nest() {
    awk -v n="$2" -v d="$3" 'BEGIN { for (i = 0; i < n; i++) print d; for (i = 0; i < n; i++) print "#endif" }' > "$WORK/$1"
}
for arm in '#ifdef PPCAP_NOPE' '#ifndef PPCAP_NOPE' '#if PPCAP_NOPE == 0' '#ifplat x86'; do
    nest m64.cyr 64 "$arm"
    printf 'var g = 7;\nsyscall(60, g);\n' >> "$WORK/m64.cyr"
    accept "main source, 64 x '$arm'" m64.cyr 7
    nest m65.cyr 65 "$arm"
    printf 'var g = 7;\nsyscall(60, g);\n' >> "$WORK/m65.cyr"
    refuse "main source, 65 x '$arm'" m65.cyr "$NEST_MSG"
    grep -qF "<source>:65:" "$WORK/err" || bad "main source, 65 x '$arm': error not located at the 65th directive"
done
# PP_IFDEF_PASS has no #ifplat arm.
for arm in '#ifdef PPCAP_NOPE' '#ifndef PPCAP_NOPE' '#if PPCAP_NOPE == 0'; do
    nest inc64.cyr 64 "$arm"
    printf 'include "inc64.cyr"\nvar g = 7;\nsyscall(60, g);\n' > "$WORK/i64.cyr"
    accept "included file, 64 x '$arm'" i64.cyr 7
    nest inc65.cyr 65 "$arm"
    printf 'include "inc65.cyr"\nvar g = 7;\nsyscall(60, g);\n' > "$WORK/i65.cyr"
    refuse "included file, 65 x '$arm'" i65.cyr "$NEST_MSG"
    grep -qF "inc65.cyr:65:" "$WORK/err" || bad "included file, 65 x '$arm': error not located at inc65.cyr:65"
done
# Far past the cap: the same refusal, not a downstream symptom of the overrun.
nest deep.cyr 9000 '#ifdef PPCAP_NOPE'
printf 'var g = 7;\nsyscall(60, g);\n' >> "$WORK/deep.cyr"
refuse "main source, 9000 levels" deep.cyr "$NEST_MSG"

# ── B. function-like macro table ─────────────────────────────────────────────────────────
# fill <n>: n distinct function-like macros M1..Mn.
fill() { awk -v n="$1" 'BEGIN { for (i = 1; i <= n; i++) printf "#define M%d(x) (x + %d)\n", i, i }'; }
{ fill 15; echo '#define SIXTEENTH(x) (x * 2)'; echo 'var r = SIXTEENTH(5);'; echo 'syscall(60, r);'; } > "$WORK/mac16.cyr"
accept "16 function-like macros, the 16th expands" mac16.cyr 10
{ fill 16; echo '#define SEVENTEENTH(x) (x * 2)'; echo 'fn SEVENTEENTH(x) { return 99; }'; echo 'var r = SEVENTEENTH(5);'; echo 'syscall(60, r);'; } > "$WORK/mac17.cyr"
refuse "17th function-like macro beside a same-name fn" mac17.cyr "<source>:17:1: too many function-like #define macros (max 16): 'SEVENTEENTH'"
{ fill 16; echo '#define SEVENTEENTH(x) (x * 2)'; echo 'var r = SEVENTEENTH(5);'; echo 'syscall(60, r);'; } > "$WORK/mac17u.cyr"
refuse "17th function-like macro, no fn" mac17u.cyr "too many function-like #define macros (max 16): 'SEVENTEENTH'"
printf '#define A(x) (x + 1)\n#define A(x) (x + 2)\nvar r = A(5);\nsyscall(60, r);\n' > "$WORK/redef.cyr"
refuse "function-like macro redefined" redef.cyr "<source>:2:1: function-like macro 'A' is already defined"
printf '#define INC_DBL(x) (x * 2)\n' > "$WORK/incdbl.cyr"
printf 'include "incdbl.cyr"\nfn INC_DBL(x) { return 77; }\nvar r = INC_DBL(5);\nsyscall(60, r);\n' > "$WORK/incfn.cyr"
refuse "function-like macro in an included file" incfn.cyr "incdbl.cyr:1:1: function-like macro 'INC_DBL' is defined in an included file"
printf '#ifdef PPCAP_NOPE\n#define INC_SKIP(x) (x * 2)\n#endif\n#define INC_FLAG 3\n#if INC_FLAG == 3\nvar g = 5;\n#endif\n' > "$WORK/incskip.cyr"
printf 'include "incskip.cyr"\nsyscall(60, g);\n' > "$WORK/incskipm.cyr"
accept "included file: skipped function-like #define, live object-like #define" incskipm.cyr 5

# ── C. #define / flag table ──────────────────────────────────────────────────────────────
awk 'BEGIN { for (i = 0; i < 20; i++) print "#define PPCAP_SAME 1"; print "syscall(60, 4);" }' > "$WORK/same20.cyr"
accept "20 identical #defines (one slot)" same20.cyr 4
ln -s "$ROOT/lib" "$WORK/lib"
{ echo 'include "lib/sandhi.cyr"'; awk 'BEGIN { for (i = 0; i < 6; i++) printf "#define PPCAP_USER%d 1\n", i }'; echo 'syscall(60, 6);'; } > "$WORK/sandhi6.cyr"
accept "lib/sandhi.cyr plus 6 user #defines" sandhi6.cyr 6
# a = 1 iff `X == 1` held BEFORE the redefinition, b = 20 iff `X == 2` holds after it, c = 100
# iff the stale value were still read after it. Want 21.
REDEF='#define X 1\n#if X == 1\nvar a = 1;\n#endif\n#define X 2\n#if X == 2\nvar b = 20;\n#endif\nvar c = 0;\n#if X == 1\nc = 100;\n#endif\n'
printf "$REDEF"'syscall(60, a + b + c);\n' > "$WORK/redefv.cyr"
accept "redefinition, main source: the latest value wins for the rest of the file" redefv.cyr 21
printf "$REDEF" > "$WORK/redefinc.cyr"
printf 'include "redefinc.cyr"\nsyscall(60, a + b + c);\n' > "$WORK/redefim.cyr"
accept "redefinition, included file: the latest value wins for the rest of the file" redefim.cyr 21

# ── D. PP_EXPAND's parameter / argument buffers ─────────────────────────────────────────
ARG_MSG="error: function-like macro 'PICK': an invocation's arguments exceed 511 bytes"
PAR_MSG="error: function-like macro 'PICK': its parameter names exceed 511 bytes"
# argsrc <file> <n>: PICK("<n a's>", 7) inside a fn — the arguments, separators included, are
# n + 5 bytes (two quotes, a NUL, " 7"), so n = 506 is exactly 511.
argsrc() {
    awk -v n="$2" 'BEGIN { s = ""; for (i = 0; i < n; i++) s = s "a";
        print "#define PICK(a, b) b"; print "fn f(): i64 {"; printf "    return PICK(\"%s\", 7);\n", s;
        print "}"; print "var r = f();"; print "syscall(60, r);" }' > "$WORK/$1"
}
# parsrc <file> <n>: #define PICK(<n p's>, b) b — the names and separators are n + 2 bytes,
# so n = 509 is exactly 511.
parsrc() {
    awk -v n="$2" 'BEGIN { s = ""; for (i = 0; i < n; i++) s = s "p";
        printf "#define PICK(%s, b) b\n", s; print "var r = PICK(1, 7);"; print "syscall(60, r);" }' > "$WORK/$1"
}
argsrc arg506.cyr 506; accept "arguments of exactly 511 bytes expand" arg506.cyr 7
argsrc arg507.cyr 507; refuse "arguments of 512 bytes" arg507.cyr "$ARG_MSG"
argsrc arg516.cyr 516; refuse "the 516-byte silent-miscompile shape" arg516.cyr "$ARG_MSG"
argsrc arg600.cyr 600; refuse "arguments of 605 bytes (SIGSEGV before 6.6.20)" arg600.cyr "$ARG_MSG"
parsrc par509.cyr 509; accept "parameter names of exactly 511 bytes expand" par509.cyr 7
parsrc par510.cyr 510; refuse "parameter names of 512 bytes" par510.cyr "$PAR_MSG"
parsrc par600.cyr 600; refuse "parameter names of 602 bytes (SIGSEGV before 6.6.20)" par600.cyr "$PAR_MSG"
printf '#define BAD(a\nvar r = BAD(1);\nsyscall(60, 5);\n' > "$WORK/noparen.cyr"
refuse "a parameter list with no ')' (SIGSEGV before 6.6.20)" noparen.cyr "error: function-like macro 'BAD': its parameter list has no closing ')'"
# Argument count. The too-few row is the stale-args shape: the second call's missing `b` read
# the 4 the first call left in `args` (exit 44 where a refusal is right).
printf '#define PICK(a, b) b\nvar x = PICK(3, 4);\nvar y = PICK(9);\nsyscall(60, x * 10 + y);\n' > "$WORK/few.cyr"
refuse "too few arguments (read a previous call's argument before 6.6.20)" few.cyr "error: function-like macro 'PICK': takes 2 arguments, given 1"
printf '#define PICK(a, b) b\nvar x = PICK(5, 6, 7);\nsyscall(60, x);\n' > "$WORK/many.cyr"
refuse "too many arguments (the extra was dropped before 6.6.20)" many.cyr "error: function-like macro 'PICK': takes 2 arguments, given 3"
printf '#define ONE(a) (a + 1)\nvar x = ONE(4, 5);\nsyscall(60, x);\n' > "$WORK/one2.cyr"
refuse "two arguments to a one-parameter macro" one2.cyr "error: function-like macro 'ONE': takes 1 argument, given 2"
printf '#define Z() 42\nvar x = Z(5);\nsyscall(60, x);\n' > "$WORK/zarg.cyr"
refuse "an argument to a zero-parameter macro" zarg.cyr "error: function-like macro 'Z': takes 0 arguments, given 1"
printf '#define ADD(a, b) (a + b)\nvar x = 1;\nsyscall(60, x);\nADD(1, 2' > "$WORK/unclosed.cyr"
refuse "an invocation with no ')'" unclosed.cyr "error: function-like macro 'ADD': an invocation has no closing ')'"
printf '#define Z() 42\nvar x = Z();\nsyscall(60, x);\n' > "$WORK/z0.cyr"
accept "zero-parameter macro, Z()" z0.cyr 42
printf '#define Z() 42\nvar x = Z( );\nsyscall(60, x);\n' > "$WORK/z0s.cyr"
accept "zero-parameter macro, Z( )" z0s.cyr 42
printf '#define ONE(a) (7 a)\nvar x = ONE();\nsyscall(60, x);\n' > "$WORK/one0.cyr"
accept "one-parameter macro, an empty argument" one0.cyr 7
printf '#define ADD(a, b) (a + b)\nfn g(p, q) { return p * q; }\nvar x = ADD(g(2, 3), 4);\nvar y = ADD(1,\n2);\nsyscall(60, x + y);\n' > "$WORK/nestwrap.cyr"
accept "nested call and wrapped call keep their counts" nestwrap.cyr 13

# Integration rows (6.6.20 merge of s-ppcaps x s-pplex): the macro table finds the NAME after a
# run of blanks, as PP_PASS does since the TAB-separator fix — PP_MACRO_SLOT and
# PP_DEFINE_INCLUDED used to assume `#define ` plus one space.
printf '#define\tTF(x) (x + 1)\nvar x = TF(6);\nsyscall(60, x);\n' > "$WORK/tabdef.cyr"
accept "function-like #define after a TAB" tabdef.cyr 7
printf '#define TF(x) x\n#define\tTF(y) y\nvar x = TF(7);\nsyscall(60, x);\n' > "$WORK/tabredef.cyr"
refuse "function-like redefinition after a TAB" tabredef.cyr "<source>:2:1: function-like macro 'TF' is already defined"
printf '#define\tINCF(x) x\n' > "$WORK/tabinc_r.cyr"
printf 'include "tabinc_r.cyr"\nvar x = 1;\nsyscall(60, x);\n' > "$WORK/tabinc.cyr"
refuse "function-like macro after a TAB in an included file" tabinc.cyr "tabinc_r.cyr:1:1: function-like macro 'INCF' is defined in an included file"

# Integration row (6.6.20, s-ppcaps x s-pplex): s-pplex taught PP_IFDEF_PASS to evaluate #ifplat in
# an INCLUDED file — an eighth push site, which must take the same 64-level cap.
awk 'BEGIN { for (i = 0; i < 65; i++) print "#ifplat x86_64"; for (i = 0; i < 65; i++) print "#endplat" }' > "$WORK/ipl65_r.cyr"
printf 'include "ipl65_r.cyr"\nvar x = 1;\nsyscall(60, x);\n' > "$WORK/ipl65.cyr"
refuse "included file, 65 x '#ifplat'" ipl65.cyr "$NEST_MSG"

if [ "$NFAIL" != 0 ]; then
    echo "FAIL: pp_table_caps: $NFAIL failure(s) across $NROWS rows"
    exit 1
fi
echo "PASS: pp_table_caps: $NROWS rows — #if-family nesting refused past 64 levels in both passes; function-like macro table refuses the 17th, a redefinition and an included definition by name; a repeated #define reuses its flag slot and the latest value wins; macro parameter / argument copies are bounded and an argument-count mismatch refused, by name (6.6.20)"
