#!/bin/sh
# Gate: no counted assertion passes whatever the code does — a ratchet at 0 tautological sites (6.7.21).
#
# THE DEFECT. A counted assertion whose verdict is fixed when it is written reads as one real pass
# on a host that ran nothing. The corpus held 72 in 49 .tcyr (the 6.7.21 triage): `assert_eq(1, 1,
# ..)` (57), `assert(1, ..)` (8) and `assert(1 == 1, ..)` (7) — platform placeholders and "reached
# here" markers. Five crossos files (darwin_concurrency_routes, darwin_short_arity_sigsys,
# darwin_unrouted_syscall_faults, pe_path_reroutes_keep_nonvolatile, win_terminate) were nothing BUT
# that placeholder off their own platform, and read `1 passed, 0 failed` — a PASS — everywhere.
# 6.7.21 (test-suite pass A2) made each an `assert_skip("why")` or a real check of the value it
# guarded; this gate keeps the count at 0. Writing it met two more of the class, a value compared
# with itself: stdlib/test_lib.tcyr `assert_eq(want, want, label)` ("always passes; counts toward
# total") and crossos/process_smoke.tcyr `assert_eq(ppid, ppid, ..)` — now the case's stored label
# plus each group's `_assert_pass` delta, and getppid() stable across two calls.
#
# THE RULE — a counted assertion (lib/assert.cyr's family: assert, assert_eq, assert_neq, assert_gt,
# assert_lt, assert_gte, assert_lte, assert_nonnull, assert_streq) is REFUSED when it passes whatever
# the code under test does:
#   assert(C, ..)    C is the literal 1 (`1`, `true`, `0x1`, ...; assert passes only on C == 1) or `!`
#                    of a zero literal; or a literal compared with the SAME literal by ==, <= or >=
#                    (`1 == 1`, `0x10 == 0x10`, `'a' >= 'a'`); or two literals of ONE spelling class
#                    by !=, <, >, <= or >= where the relation holds (`0 < 1`, `1 != 0`, `2 > 1`,
#                    `'b' > 'a'`, `-1 < 0`, `true != false`, `2.5 > 2.25`; 6.7.21's review); or an
#                    || with such an arm, or an && whose every arm is such. Outer parentheses do
#                    not hide it.
#   assert_eq / assert_gte / assert_lte / assert_streq (A, B, ..)  A and B are the same call-free
#                    operand (`1, 1`, `0, 0`, `v, v`, `v + 1, v + 1`; assert_streq's `"a", "a"` too).
#   assert_neq / assert_gt / assert_lt / assert_gte / assert_lte (A, B, ..)  A and B are literals of
#                    one spelling class and the fn's relation holds (`assert_neq(0, 1, ..)`,
#                    `assert_gt(2, 1, ..)`, `assert_lt(0, 1, ..)`).
#   assert_nonnull(P, ..)  P is a non-zero literal or a string literal.
# The spelling classes are dec, hex (0x), oct (0o), float, char ('a' and the lexer's seven escapes)
# and bool, a unary minus allowed on the numeric ones. Their values are taken exactly (digit strings,
# not awk numbers), and as cycc takes them: an inline relation compares two floats as f64 (-0.0 ==
# 0.0), assert_gt and the other fns as the i64 bit pattern (-0.0 the least, `assert_gt(-2.0, -1.0,
# ..)` holds). Not valued, so never refused: an integer at or past 2^63 (its sign is the 64-bit wrap
# — a bit-pattern test) and a float past 15 significant digits (two such can round to one value).
# NOT refused, each for its reason: a comparison of two spelling classes (`assert_eq(0x10, 16, ..)`,
# `assert(0x20 > 15, ..)`, `assert('a' > 96, ..)`), an equality of two spellings of one class
# (`assert(1_000 == 1000, ..)`, `assert_eq(0xff, 0xFF, ..)`) and a folded expression
# (`assert_eq(1 + 1, 2, ..)`) test the lexer and the folder; a self-comparison in assert()
# of a non-literal (`assert(f == f, ..)` is the f64 NaN check); two separate string literals by
# pointer (`assert("a" == "a", ..)`, `assert_eq("a", "a", ..)` test interning); two calls
# (`assert_eq(f(), f(), ..)` may differ); a verdict fixed at FAIL (`assert(0, "unreachable")`,
# `assert(2, ..)`, `assert_neq(1, 1, ..)`, `assert(1 < 0, ..)`) — it fails closed; `#assert 1 == 1,
# ..` (a compile-time directive); `if (1 == 1)` / `while (1 == 1)` (code under test); comments and
# string contents.
# Every `#ifdef` arm is read: a placeholder in another platform's arm is still one.
# The scan covers tests/tcyr/**/*.tcyr (at least CORPUS_FLOOR files) and every other cyrius source
# under tests/ (outside tests/gates/), fuzz/, benches/ and programs/ that calls an assertion — the
# soak, smoke and fuzz harnesses, the demo programs, and the templates `cyrius init` writes
# (programs/cyrius-init-templates: its starter test).
#
# AXES
#   1  the live corpus: at most CEILING (0) sites, each named FILE:LINE; at least CORPUS_FLOOR .tcyr
#      walked; and the scanner kept its place — a string still open at the end of a file, or a file
#      where it judged fewer assertion calls than lines that OPEN with one, is a FAULT by name
#   2  the family: lib/assert.cyr's counted assertion fns (every `fn assert*` but assert_fatal,
#      assert_skip, assert_summary) are exactly the nine the scanner knows — a new one reds this
#      gate until its checked operands are taught here
#   3  fixtures: each tautological spelling refused at its line; each shape above accepted
#   4  ⭐ the ratchet's own fixture mutant: a copy of a real corpus file with one placeholder
#      inserted, walked exactly as axis 1 walks the tree -> RED, naming the file and line
#   5  the live compiler: every refused fixture prints `1 passed, 0 failed` (it IS a counted pass)
#      and every accepted fixed-verdict shape prints `0 passed, 1 failed` (it fails closed) — so a
#      change to lib/assert.cyr's semantics (assert passing on any non-zero C, say) reds this gate
#   M  MUTATION (every run): each scanner rule, deleted, flips the fixture it exists for — a refused
#      spelling is accepted, or an accepted shape is refused, or the blindness check stays silent
#
# MUTATION LEDGER (6.7.21, this gate run in a scratch copy of each tree): the two self-comparisons
# put back (the tree at ae17b726b) -> RED on axis 1 alone, 2 sites (stdlib/test_lib.tcyr:37,
# crossos/process_smoke.tcyr:41); the tree before test-suite pass A2 (2812c2dc8) -> RED on axis 1
# alone, 75 sites: the triage's 72 in 49 .tcyr exactly (`assert_eq(1, 1,` 57, `assert(1,` 8,
# `assert(1 == 1,` 7), the two self-comparisons, and the init template's `assert(1, "true is true")`.
# The 6.7.21 review met the class's literal-relation half accepted (`assert(0 < 1, ..)`,
# `assert_neq(0, 1, ..)`, `assert_gt(2, 1, ..)`, ...: PASS at ceiling 0); the relation rules
# (TAUT-REL, ORD-PAIR, the LIT-* valuing) refuse it — the live corpus held none, so the ceiling holds.
#
# Exit 77 when it could not run (no compiler, for axis 5). CHANGELOG [6.7.21]
set -u

NAME=tcyr_no_tautological_asserts
CEILING=0
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -d "$ROOT/tests/tcyr" ] || { echo "FAIL: $NAME — no tests/tcyr"; exit 1; }
[ -f "$ROOT/lib/assert.cyr" ] || { echo "FAIL: $NAME — no lib/assert.cyr"; exit 1; }
[ -x "$CC" ] || { echo "SKIP: $NAME — no compiler at $CC (axis 5 compiles the fixtures)"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
NFAIL=0
_fail() { echo "  FAIL: $1"; NFAIL=$((NFAIL + 1)); }
_ok() { echo "  ok: $1"; }

# The scanner: POSIX awk, one program, so each mutant below is a textual deletion of a tagged line.
# It lexes the way src/frontend/lex/lex.cyr does where it matters here — `"` strings (escapes, and
# across lines), `'x'` char literals, `#` a comment unless it opens one of LEXATTRWORD's ten
# attribute words or `#define`, whose line goes on as code — then reads each call of the family.
# Prints `SITE FILE:LINE: CALL — why` per tautological assertion and `FAULT FILE:LINE: why` where
# it lost its place.
cat > "$D/scan.awk" <<'EOF'
BEGIN {
    nf = split("assert assert_eq assert_neq assert_gt assert_lt assert_gte assert_lte assert_nonnull assert_streq", fl, " ")
    for (k = 1; k <= nf; k++) { FAM[fl[k]] = 1; alt = alt (k > 1 ? "|" : "") fl[k] }
    # a line that OPENS with a call of the family (the blindness check's independent count)
    OPENRE = "^[ \t]*(var[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*)?(" alt ")[ \t]*\\("
    na = split("assert regalloc deprecated must_use pure io alloc naked inline pe_import define", al, " ")
    for (k = 1; k <= na; k++) ATTR[al[k]] = 1
    SEP = "\034"
    # the relation each ordered fn asserts (lib/assert.cyr: assert_gt(a, b) is assert(a > b, ..))
    ORDOP["assert_neq"] = "!="; ORDOP["assert_gt"] = ">"; ORDOP["assert_lt"] = "<"
    ORDOP["assert_gte"] = ">="; ORDOP["assert_lte"] = "<="
    # a char literal's value: the byte (printable ASCII) or src/frontend/lex/lex.cyr's seven escapes
    for (k = 32; k < 127; k++) ORD[sprintf("%c", k)] = k ""
    ESC["n"] = "10"; ESC["r"] = "13"; ESC["t"] = "9"; ESC["0"] = "0"; ESC["\\"] = "92"; ESC["'"] = "39"; ESC["\""] = "34"
}
FNR == 1 { if (NR > 1) flush(); f = FILENAME; nt = 0; instr = 0; nopen = 0 }
$0 ~ OPENRE { nopen++ }
{ lexline($0, FNR) }
END { if (NR > 0) flush() }

function push(t, ln) { nt++; tok[nt] = t; tl[nt] = ln }

function lexline(s, ln,    c) {
    if (instr) {
        if (!match(s, /^([^"\\]|\\.)*"/)) { sbuf = sbuf "\n" s; return }   # LEX-MULTILINE
        push(sbuf "\n" substr(s, 1, RLENGTH), sline); instr = 0; s = substr(s, RLENGTH + 1)
    }
    while (s != "") {
        if (match(s, /^[ \t\r]+/)) { s = substr(s, RLENGTH + 1); continue }
        c = substr(s, 1, 1)
        if (c == "#") {
            if (match(s, /^#[a-z_]+/) && (substr(s, 2, RLENGTH - 1) in ATTR)) { push(substr(s, 1, RLENGTH), ln); s = substr(s, RLENGTH + 1); continue }   # LEX-ATTR
            return   # LEX-COMMENT
        }
        if (c == "\"") {
            if (match(s, /^"([^"\\]|\\.)*"/)) { push(substr(s, 1, RLENGTH), ln); s = substr(s, RLENGTH + 1); continue }   # LEX-STRING
            instr = 1; sbuf = s; sline = ln; return   # LEX-STRING-OPEN
        }
        if (c == "'" && match(s, /^'(\\.|[^'\\])'/)) { push(substr(s, 1, RLENGTH), ln); s = substr(s, RLENGTH + 1); continue }   # LEX-CHAR
        if (match(s, /^[A-Za-z_][A-Za-z0-9_]*/) || match(s, /^[0-9][0-9A-Za-z_]*(\.[0-9][0-9A-Za-z_]*)?/) || match(s, /^(==|!=|<=|>=|<<|>>|&&|\|\|)/)) {
            push(substr(s, 1, RLENGTH), ln); s = substr(s, RLENGTH + 1); continue
        }
        push(c, ln); s = substr(s, 2)
    }
}

function show(a,   t) { t = a; gsub(SEP, " ", t); return t }

# Balanced outer parentheses off: ( 1 ) -> 1, ( ( 1 ) ) -> 1, but ( 1 ) == ( 1 ) stays.
function strip(a,   n, p, k, d, inner) {
    n = split(a, p, SEP)
    if (n < 3 || p[1] != "(" || p[n] != ")") return a
    d = 0
    for (k = 1; k < n; k++) {
        if (p[k] == "(" || p[k] == "[" || p[k] == "{") d++
        else if (p[k] == ")" || p[k] == "]" || p[k] == "}") d--
        if (d == 0) return a
    }
    inner = p[2]
    for (k = 3; k < n; k++) inner = inner SEP p[k]
    return strip(inner)   # STRIP-PARENS
    return a
}

function islit(a) {
    if (index(a, SEP)) return 0
    return (a ~ /^[0-9]/ || a ~ /^"/ || a ~ /^'/ || a == "true" || a == "false")
}
function isone(a,   t) {
    if (a == "true") return 1
    t = a; gsub(/_/, "", t)
    return (t ~ /^0*1$/ || t ~ /^0[xXbBoO]0*1$/)
}
function nonzero(a,   t) {
    if (a ~ /^"/ || a == "true") return 1
    if (a == "false") return 0
    if (a ~ /^'/) return (a != "'\\0'")
    t = a; gsub(/_/, "", t); sub(/^0[xXbBoO]/, "", t); gsub(/[0.]/, "", t)
    return (t != "")
}
function callfree(a,   n, p, k) {
    n = split(a, p, SEP)
    for (k = 1; k <= n; k++) if (p[k] == "(") return 0   # SELF-CALLFREE
    return 1
}
# Digits without separators or leading zeros, lower case: two magnitudes of one radix compare as
# strings (cmpmag). A float's is INT "." FRAC, FRAC without trailing zeros; FSIG its significant digits.
function mag(t) { gsub(/_/, "", t); t = tolower(t); sub(/^0+/, "", t); return (t == "" ? "0" : t) }
function fmag(a,   ip, fp, s) {
    ip = mag(substr(a, 1, index(a, ".") - 1)); fp = substr(a, index(a, ".") + 1)
    gsub(/_/, "", fp); sub(/0+$/, "", fp)
    s = fp; sub(/^0+/, "", s)
    FSIG = (ip == "0" ? length(s) : length(ip) + length(fp))
    return ip "." fp
}
function cmpmag(x, y) {
    if (length(x) != length(y)) return (length(x) < length(y) ? -1 : 1)
    if (("x" x) == ("x" y)) return 0
    return (("x" x) < ("x" y) ? -1 : 1)
}
function cmpfloat(x, y,   c, fx, fy) {
    c = cmpmag(substr(x, 1, index(x, ".") - 1), substr(y, 1, index(y, ".") - 1))
    if (c != 0) return c
    fx = "x" substr(x, index(x, ".") + 1); fy = "x" substr(y, index(y, ".") + 1)
    if (fx == fy) return 0
    return (fx < fy ? -1 : 1)
}
# 1 when operand a is a literal the relation rules value exactly, leaving LV_CLS (its spelling class:
# dec, hex, oct, float, char, bool), LV_NEG (a unary minus) and LV_MAG. Not valued (0): anything but
# one literal; an integer at or past 2^63 (its sign comes from the 64-bit wrap: a bit-pattern test);
# a float past 15 significant digits (two such can round to one binary64 value); a minus on a char
# or bool. Each class line is tagged for its mutant.
function litval(a) {
    LV_NEG = 0; LV_CLS = ""; LV_TOP = ""; FSIG = 0
    if (substr(a, 1, 2) == "-" SEP) { LV_NEG = 1; a = substr(a, 3) }   # LIT-NEG
    if (index(a, SEP)) return 0
    if (a == "true" || a == "false") { LV_CLS = "bool"; LV_MAG = (a == "true" ? "1" : "0") }   # LIT-BOOL
    if (a ~ /^'.'$/ && (substr(a, 2, 1) in ORD)) { LV_CLS = "char"; LV_MAG = ORD[substr(a, 2, 1)] }   # LIT-CHAR
    if (a ~ /^'\\.'$/ && (substr(a, 3, 1) in ESC)) { LV_CLS = "char"; LV_MAG = ESC[substr(a, 3, 1)] }   # LIT-ESC
    if (a ~ /^0x[0-9a-fA-F_]+$/) { LV_CLS = "hex"; LV_MAG = mag(substr(a, 3)); LV_TOP = "8000000000000000" }   # LIT-HEX
    if (a ~ /^0o[0-7_]+$/) { LV_CLS = "oct"; LV_MAG = mag(substr(a, 3)); LV_TOP = "1000000000000000000000" }   # LIT-OCT
    if (a ~ /^[0-9][0-9_]*$/) { LV_CLS = "dec"; LV_MAG = mag(a); LV_TOP = "9223372036854775808" }   # LIT-DEC
    if (a ~ /^[0-9][0-9_]*\.[0-9][0-9_]*$/) { LV_CLS = "float"; LV_MAG = fmag(a) }   # LIT-FLOAT
    if (LV_CLS == "") return 0
    if (LV_NEG && (LV_CLS == "bool" || LV_CLS == "char")) return 0
    if (LV_TOP != "" && cmpmag(LV_MAG, LV_TOP) >= 0) return 0   # LIT-WRAP
    if (LV_CLS == "float" && FSIG > 15) return 0   # LIT-DIGITS
    return 1
}
# -1, 0 or 1: the order of two valued literals of class cls. bits = 1 orders a float by its IEEE bit
# pattern as an i64 — what assert_gt and the other fns compare (i64 parameters): the sign bit first,
# -0.0 the least, then the magnitude, also below zero; bits = 0 by value — an inline `<`, which cycc
# compiles as an f64 compare (-0.0 == 0.0). Integers, chars and bools are values either way.
function litcmp(cls, na, ma, nb, mb, bits,   c) {
    c = (cls == "float" ? cmpfloat(ma, mb) : cmpmag(ma, mb))
    if (bits && cls == "float") return (na != nb ? (na ? -1 : 1) : c)   # LIT-BITS
    if ((ma == "0" || ma == "0.") && (mb == "0" || mb == "0.")) return 0   # LIT-ZERO
    if (na != nb) return (na ? -1 : 1)
    return (na ? -c : c)
}
function holds(op, k) {
    if (op == "==") return (k == 0)
    if (op == "!=") return (k != 0)
    if (op == "<") return (k < 0)
    if (op == ">") return (k > 0)
    if (op == "<=") return (k <= 0)
    return (k >= 0)
}
# Why `a op b` passes whatever the code does ("" when it does not): two valued literals of ONE
# spelling class whose relation holds. Two classes (`0x20 > 15`) and an equality of two spellings
# (`1_000 == 1000`: TAUT-SELF and SELF-PAIR refuse the same spelling) test the lexer.
function litrel(op, a, b, bits,   ca, na, ma, cb, nb, mb) {
    if (!litval(a)) return ""
    ca = LV_CLS; na = LV_NEG; ma = LV_MAG
    if (!litval(b)) return ""
    cb = LV_CLS; nb = LV_NEG; mb = LV_MAG
    if (ca != cb) return ""   # REL-SAME-CLASS
    if (op == "==") return ""   # REL-EQ-SPELLING
    if (!holds(op, litcmp(ca, na, ma, nb, mb, bits))) return ""
    return "two " ca " literals, " show(a) " " op " " show(b) " always holds"
}

# The parts of a between its depth-0 `op`s, into parts[]; returns how many.
function splitop(a, op, parts,   n, p, k, d, m) {
    n = split(a, p, SEP); d = 0; m = 1; parts[1] = ""
    for (k = 1; k <= n; k++) {
        if (p[k] == "(" || p[k] == "[" || p[k] == "{") d++
        else if (p[k] == ")" || p[k] == "]" || p[k] == "}") d--
        else if (d == 0 && p[k] == op) { m++; parts[m] = ""; continue }
        parts[m] = (parts[m] == "" ? p[k] : parts[m] SEP p[k])
    }
    return m
}
# Why assert(c, ..) passes whatever the code under test does ("" when it does not).
function taut(c,   parts, m, k, ops, o, lr, w) {
    c = strip(c)
    m = splitop(c, "||", parts)
    if (m > 1) {
        for (k = 1; k <= m; k++) { w = taut(parts[k]); if (w != "") return "an || arm is fixed: " w }   # TAUT-OR
        return ""
    }
    m = splitop(c, "&&", parts)
    if (m > 1) {
        for (k = 1; k <= m; k++) if (taut(parts[k]) == "") return ""
        return "every && arm is fixed"   # TAUT-AND
    }
    if (islit(c) && isone(c)) return "the condition is the literal " show(c)   # TAUT-BARE
    if (substr(c, 1, 2) == "!" SEP && islit(substr(c, 3)) && !nonzero(substr(c, 3))) return "the condition is " show(c)   # TAUT-NOT
    split("== <= >=", ops, " ")
    for (o = 1; o <= 3; o++) {
        if (splitop(c, ops[o], lr) == 2) {
            lr[1] = strip(lr[1]); lr[2] = strip(lr[2])
            if (lr[1] != lr[2]) continue
            if (!islit(lr[1])) continue   # TAUT-SELF-LITERAL-ONLY
            if (lr[1] ~ /^"/) continue   # TAUT-SELF-STRING-IDENTITY
            return "compares the literal " show(lr[1]) " with itself"   # TAUT-SELF
        }
    }
    split("== != < > <= >=", ops, " ")
    for (o = 1; o <= 6; o++) {
        if (splitop(c, ops[o], lr) != 2) continue
        w = litrel(ops[o], strip(lr[1]), strip(lr[2]), 0)
        if (w != "") return w   # TAUT-REL
    }
    return ""
}
function judge(name, na, arg,   a, b, w) {
    if (na < 2) return ""
    if (name == "assert") return taut(arg[1])
    if (name == "assert_nonnull") {
        a = strip(arg[1])
        if (islit(a) && nonzero(a)) return "a literal is never null"   # NONNULL-LIT
        return ""
    }
    if (na < 3) return ""
    if (name in ORDOP) {
        w = litrel(ORDOP[name], strip(arg[1]), strip(arg[2]), 1)
        if (w != "") return w   # ORD-PAIR
    }
    if (name == "assert_eq" || name == "assert_gte" || name == "assert_lte" || name == "assert_streq") {
        a = strip(arg[1]); b = strip(arg[2])
        if (a != b || !callfree(a)) return ""
        if (name != "assert_streq" && a ~ /^"/ && !index(a, SEP)) return ""   # SELF-STRING-IDENTITY
        return "compares " show(a) " with itself"   # SELF-PAIR
    }
    return ""
}
function flush(   i, j, d, na, t, arg, why, all, nj) {
    if (instr) { print "FAULT " f ":" sline ": a string opened here never closes — the scanner lost its place"; instr = 0 }
    nj = 0
    for (i = 1; i < nt; i++) {
        if (!(tok[i] in FAM) || tok[i + 1] != "(") continue
        if (i > 1 && tok[i - 1] == ".") continue   # CALL-METHOD
        na = 1; arg[1] = ""; d = 0
        for (j = i + 2; j <= nt; j++) {
            t = tok[j]
            if (t == "(" || t == "[" || t == "{") d++
            else if (t == ")" || t == "]" || t == "}") { if (d == 0) break; d-- }
            else if (t == "," && d == 0) { na++; arg[na] = ""; continue }
            arg[na] = (arg[na] == "" ? t : arg[na] SEP t)
        }
        if (j > nt) continue
        nj++
        why = judge(tok[i], na, arg)
        if (why != "") {
            all = show(arg[1]); for (d = 2; d <= na; d++) all = all ", " show(arg[d])
            print "SITE " f ":" tl[i] ": " tok[i] "(" all ") — " why
        }
    }
    if (nj < nopen) print "FAULT " f ":1: judged " nj " assertion call(s), but " nopen " line(s) open with one — the scanner lost its place (or a statement-shaped assertion sits inside a multi-line string)"   # BLIND-CHECK
    nt = 0
}
EOF
scan() { awk -f "$D/scan.awk" "$@"; }
# first FILE PREFIX — the first line of FILE that starts with PREFIX (a file read: no pipe to stop).
first() { awk -v p="$2" 'index($0, p) == 1 { print; exit }' "$1"; }

# walk <tcyr-root> <tree-root> <out> — scan the set axis 1 scans into <out>; prints `rc n-tcyr n-other`.
walk() {
    find "$1" -name '*.tcyr' | LC_ALL=C sort > "$3.tcyr"
    : > "$3.other"
    for _r in tests fuzz benches programs; do
        [ -d "$2/$_r" ] || continue
        find "$2/$_r" -path "$2/tests/gates" -prune -o -path "$2/tests/tcyr" -prune -o -type f \
          \( -name '*.tcyr' -o -name '*.tcyr.in' -o -name '*.scyr' -o -name '*.smcyr' -o -name '*.fcyr' \
          -o -name '*.bcyr' -o -name '*.cyr' -o -path "$2/programs/cyrius-init-templates/*cyr" \
          -o -path "$2/programs/cyrius-init-templates/*-cyr-*" \) -print \
          | LC_ALL=C sort | while IFS= read -r _f; do
            if grep -qE '(^|[^A-Za-z0-9_.])assert(_[a-z]+)?[ 	]*\(' "$_f" 2>/dev/null; then printf '%s\n' "$_f"; fi
        done >> "$3.other"
    done
    _wrc=0
    cat "$3.tcyr" "$3.other" | tr '\n' '\0' | xargs -0 awk -f "$D/scan.awk" > "$3" 2> "$3.err" || _wrc=$?
    echo "$_wrc $(grep -c . "$3.tcyr" || true) $(grep -c . "$3.other" || true)"
}

echo "axis 1: the live corpus (ceiling $CEILING)"
set -- $(walk "$ROOT/tests/tcyr" "$ROOT" "$D/live")
LRC=$1; NT=$2; NO=$3
FL=$(sed -n 1p "$ROOT/tests/tcyr/CORPUS_FLOOR" 2>/dev/null || true)
[ "$LRC" = 0 ] && [ ! -s "$D/live.err" ] || _fail "axis 1: the scanner failed to run (rc $LRC): $(head -1 "$D/live.err")"
case "$FL" in
    ''|*[!0-9]*) _fail "axis 1: tests/tcyr/CORPUS_FLOOR line 1 is '$FL', not a number" ;;
    *) [ "$NT" -ge "$FL" ] || _fail "axis 1: walked $NT .tcyr, the corpus floor is $FL — the walk went blind" ;;
esac
NS=$(grep -c '^SITE ' "$D/live" || true)
NX=$(grep -c '^FAULT ' "$D/live" || true)
if [ "$NS" -gt "$CEILING" ]; then
    _fail "axis 1: $NS tautological assertion site(s), the ceiling is $CEILING — assert the value the line guards, or write assert_skip(\"why\") for a row this host cannot run:"
    grep '^SITE ' "$D/live" | sed "s|^SITE $ROOT/|      |"
else
    _ok "$NS site(s) in $NT .tcyr + $NO other test source(s) (ceiling $CEILING, floor $FL)"
fi
if [ "$NX" -gt 0 ]; then
    _fail "axis 1: the scanner lost its place in $NX file(s):"
    grep '^FAULT ' "$D/live" | sed "s|^FAULT $ROOT/|      |"
fi

echo "axis 2: the family is lib/assert.cyr's"
FAMILY_LIB=$(sed -n 's/^fn \(assert[A-Za-z0-9_]*\)(.*/\1/p' "$ROOT/lib/assert.cyr" \
    | grep -vx 'assert_fatal\|assert_skip\|assert_summary' | LC_ALL=C sort | tr '\n' ' ' || true)
FAMILY_GATE=$(sed -n 's/.*nf = split("\([a-z_ ]*\)".*/\1/p' "$D/scan.awk" | tr ' ' '\n' | LC_ALL=C sort | tr '\n' ' ')
if [ -n "$FAMILY_GATE" ] && [ "$FAMILY_LIB" = "$FAMILY_GATE" ]; then
    _ok "$(echo $FAMILY_LIB | wc -w) counted assertion fns: $FAMILY_LIB"
else
    _fail "axis 2: lib/assert.cyr's counted assertion fns are '$FAMILY_LIB', the scanner knows '$FAMILY_GATE' — teach the scanner the new fn's checked operands"
fi

echo "axis 3: fixtures"
F="$D/fx"
mkdir -p "$F"
# fx NAME LINE TEXT — a fixture file; LINE is the line a refused one is reported at (0 = accepted).
: > "$D/fx.list"
fx() { printf 'include "lib/assert.cyr"\n%s\nvar r = assert_summary();\n' "$3" > "$F/$1.tcyr"; echo "$1 $2" >> "$D/fx.list"; }
# Refused: every spelling of a verdict fixed at PASS (axis 5 compiles each: `1 passed, 0 failed`).
fx b_bare_one 2 'assert(1, "x");'
fx b_true 2 'assert(true, "x");'
fx b_hex_one 2 'assert(0x1, "x");'
fx b_self_eq 2 'assert(1 == 1, "x");'
fx b_self_hex 2 'assert(0x10 == 0x10, "x");'
fx b_self_le 2 'assert(7 <= 7, "x");'
fx b_self_char_ge 2 "assert('a' >= 'a', \"x\");"
fx b_self_float 2 'assert(1.0 == 1.0, "x");'
fx b_not_zero 2 'assert(!0, "x");'
fx b_or_arm 3 'var v = 2;
assert(v == 3 || 1, "x");'
fx b_and_all 2 'assert(1 == 1 && 2 == 2, "x");'
fx b_paren 2 'assert ( ( 1 ) , "x" );'
fx b_eq_one 2 'assert_eq(1, 1, "x");'
fx b_eq_zero 2 'assert_eq(0, 0, "x");'
fx b_eq_multiline 2 'assert_eq(
    42,
    42,
    "x"
);'
fx b_eq_var 3 'var v = 5;
assert_eq(v, v, "x");'
fx b_eq_expr 3 'var v = 5;
assert_eq(v + 1, (v + 1), "x");'
fx b_gte_var 3 'var v = 5;
assert_gte(v, v, "x");'
fx b_lte_lit 2 'assert_lte(3, 3, "x");'
fx b_streq_lit 2 'assert_streq("a", "a", "x");'
fx b_streq_var 3 'var s = "a";
assert_streq(s, s, "x");'
fx b_nonnull_num 2 'assert_nonnull(1, "x");'
fx b_nonnull_str 2 'assert_nonnull("s", "x");'
fx b_in_branch 3 'var v = 2;
if (v == 2) { assert(1, "reached"); }'
fx b_in_expr 2 'var r0 = assert(1, "x");'
fx b_after_char 2 "var q = '\"'; assert(1, \"x\"); var e = '\"';"
fx b_after_escape 2 'var s = "a \" assert(0, \"y\")"; assert(1, "x");'
fx b_after_multiline 5 'var s = "line one
  assert(0, \"y\")
 # not a comment
"; assert(1, "x");'
fx b_define 2 '#define OK_ROW(n) assert(1, n)
OK_ROW("x");'
fx b_attr_line 2 '#inline fn ok_row(): i64 { assert(1, "x"); return 0; }
ok_row();'
fx b_platform_arm 3 '#ifndef CYRIUS_TARGET_NONE
assert_eq(1, 1, "not on this platform");
#endif'
# two literals of one spelling class by a relation that holds (the 6.7.21 review's six spellings
# first), and each class, sign and float order the values are taken in
fx b_rel_lt 2 'assert(0 < 1, "x");'
fx b_rel_ne 2 'assert(1 != 0, "x");'
fx b_rel_gt 2 'assert(2 > 1, "x");'
fx b_neq_lit 2 'assert_neq(0, 1, "x");'
fx b_gt_lit 2 'assert_gt(2, 1, "x");'
fx b_lt_lit 2 'assert_lt(0, 1, "x");'
fx b_gte_lit 2 'assert_gte(3, 2, "x");'
fx b_rel_paren 2 'assert((0) < (1), "x");'
fx b_rel_in_or 3 'var v = 2;
assert(v == 3 || 0 < 1, "x");'
fx b_rel_hex 2 'assert(0x20 >= 0x1F, "x");'
fx b_lte_oct 2 'assert_lte(0o7, 0o10, "x");'
fx b_rel_char 2 "assert('b' > 'a', \"x\");"
fx b_rel_char_esc 2 "assert('\\n' < 'a', \"x\");"
fx b_rel_bool 2 'assert(true != false, "x");'
fx b_rel_neg 2 'assert(-1 < 0, "x");'
fx b_lt_neg 2 'assert_lt(-2, -1, "x");'
fx b_rel_float 2 'assert(2.5 > 2.25, "x");'
fx b_gt_float_bits 2 'assert_gt(-2.0, -1.0, "x");'
fx b_neq_negzero_float 2 'assert_neq(-0.0, 0.0, "x");'
# Accepted, fixed at FAIL (axis 5 compiles each: `0 passed, 1 failed`).
fx g_zero 0 'assert(0, "unreachable");'
fx g_two 0 'assert(2, "x");'
fx g_neq_self 0 'assert_neq(1, 1, "x");'
fx g_gt_self 0 'var v = 2;
assert_gt(v, v, "x");'
fx g_ne_self 0 'assert(1 != 1, "x");'
fx g_eq_01 0 'assert_eq(0, 1, "x");'
fx g_nonnull_zero 0 'assert_nonnull(0, "x");'
fx g_rel_fail 0 'assert(1 < 0, "x");'
fx g_float_value_fail 0 'assert(-1.0 < -2.0, "x");'
fx g_float_bits_fail 0 'assert_gt(-1.0, -2.0, "x");'
fx g_negzero_fail 0 'assert(-0 != 0, "x");'
fx g_big_fail 0 'assert(0xFFFFFFFFFFFFFFFF > 0x1, "x");'
fx g_float_round_fail 0 'assert(0.1000000000000000001 > 0.1, "x");'
# Accepted, real checks (scanned only).
fx g_directive 0 '#assert 1 == 1, "x";
assert_eq(sizeof(i64), 8, "x");'
fx g_if_while 0 'var v = 0;
if (1 == 1) { v = 1; }
while (1 == 1) { break; }
assert_eq(v, 1, "x");'
fx g_comment 0 '# assert(1, "x");
var v = 1;   # assert_eq(1, 1, "x");
assert_eq(v, 1, "x");'
fx g_string 0 'var s = "assert(1, \"x\"); assert_eq(1, 1, \"x\")";
assert_eq(load8(s), 97, "x");'
fx g_multiline_string 0 'var s = "x
  y assert(1, 2)
";
assert_eq(load8(s), 120, "x");'
fx g_lexer 0 'assert_eq(0x10, 16, "x");
assert_eq(0o17, 15, "x");
assert_eq(1 + 1, 2, "x");'
fx g_cross_class 0 "assert(0x20 > 15, \"x\");
assert_gt(0x20, 15, \"x\");
assert('a' > 96, \"x\");"
fx g_spelling 0 'assert(1_000 == 1000, "x");
assert_eq(0xff, 0xFF, "x");'
fx g_interning 0 'assert("a" == "a", "x");
assert_eq("a", "a", "x");'
fx g_nan 0 'var f: f64 = 1.0;
assert(f == f, "x");'
fx g_calls 0 'fn getv(): i64 { return 1; }
assert_eq(getv(), getv(), "x");'
fx g_real 0 'var v = 1;
assert_eq(v, 1, "x");
assert(v == 1 || v == 2, "x");
assert(v == 1 && 1 == 1, "x");'
fx g_not_family 0 'fn my_assert(c, n): i64 { return assert(c == 1, n); }
my_assert(1, "x");
var a = assert_fatal(1, "x");
assert_skip("x");'
fx g_method 0 'var h = 0;
h.assert_eq(1, 1, "x");'
scan "$F"/*.tcyr > "$D/fx.out" 2> "$D/fx.err" || _fail "axis 3: the scanner failed on the fixtures: $(head -1 "$D/fx.err")"
NB=0; NG=0
while read -r _n _l; do
    _got=$(awk -v p="SITE $F/$_n.tcyr:" 'index($0, p) == 1 { r = substr($0, length(p) + 1); sub(/:.*/, "", r); printf "%s ", r }' "$D/fx.out")
    if [ "$_l" = 0 ]; then
        NG=$((NG + 1))
        [ -z "$_got" ] || _fail "axis 3: $_n was refused (line $_got) — an accepted shape: $(first "$D/fx.out" "SITE $F/$_n.tcyr:")"
    else
        NB=$((NB + 1))
        [ "$_got" = "$_l " ] || _fail "axis 3: $_n — refused at line(s) '$_got', expected exactly line $_l"
    fi
done < "$D/fx.list"
if grep -q '^FAULT ' "$D/fx.out"; then _fail "axis 3: the scanner lost its place in a fixture: $(first "$D/fx.out" FAULT)"; fi
_ok "$NB refused spellings, $NG accepted shapes"

echo "axis 4: the ratchet's own fixture mutant"
# A real corpus file (the first, sorted, that ends in the summary line) with one placeholder put
# back before its summary, walked exactly as axis 1 walks the tree.
SRC=""
while IFS= read -r _f; do
    if grep -q '^var r = assert_summary();' "$_f"; then SRC=$_f; break; fi
done < "$D/live.tcyr"
if [ -z "$SRC" ]; then
    _fail "axis 4: no corpus file ends in 'var r = assert_summary();' to mutate"
else
    mkdir -p "$D/m4/tests/tcyr"
    _sl=$(awk '/^var r = assert_summary\(\);/ { print FNR; exit }' "$SRC")
    awk -v n="$_sl" 'FNR == n { print "assert_eq(1, 1, \"not on this platform\");" } { print }' "$SRC" > "$D/m4/tests/tcyr/mutant.tcyr"
    cp "$SRC" "$D/m4/tests/tcyr/clean.tcyr"
    walk "$D/m4/tests/tcyr" "$D/m4" "$D/m4.out" > /dev/null
    _s=$(awk -v p="SITE $D/m4/tests/tcyr/" 'index($0, p) == 1 { r = substr($0, length(p) + 1); sub(/: .*/, "", r); print r }' "$D/m4.out")
    if [ "$_s" = "mutant.tcyr:$_sl" ]; then
        _ok "a placeholder put into $(echo "$SRC" | sed "s|^$ROOT/||") is RED at mutant.tcyr:$_sl, its clean copy is not"
    else
        _fail "axis 4: the mutant of $(echo "$SRC" | sed "s|^$ROOT/||") read '$_s', expected exactly mutant.tcyr:$_sl"
    fi
fi

echo "axis 5: the live compiler — refused shapes pass, accepted fixed shapes fail"
N5=0
while read -r _n _l; do
    case "$_n" in b_*) _want="1 passed, 0 failed (1 total)" ;; g_zero|g_two|g_*_self|g_eq_01|g_nonnull_zero|g_*_fail) _want="0 passed, 1 failed (1 total)" ;; *) continue ;; esac
    _rc=0
    ( cd "$ROOT" && "$CC" < "$F/$_n.tcyr" > "$D/$_n.bin" 2> "$D/$_n.cerr" ) || _rc=$?
    if [ "$_rc" != 0 ] || [ ! -s "$D/$_n.bin" ]; then
        _fail "axis 5: $_n does not compile (rc $_rc): $(awk '!/^note/ { print; exit }' "$D/$_n.cerr")"; continue
    fi
    chmod +x "$D/$_n.bin"
    "$D/$_n.bin" > "$D/$_n.run" 2>/dev/null || true
    _sum=$(awk '/^[0-9]+ passed, [0-9]+ failed/ { s = $0 } END { print s }' "$D/$_n.run")
    if [ "$_sum" = "$_want" ]; then N5=$((N5 + 1)); else _fail "axis 5: $_n printed '$_sum', expected '$_want'"; fi
done < "$D/fx.list"
_ok "$N5 fixtures compiled and graded as the rule says"

echo "mutants: each scanner rule, deleted, flips its fixture"
NM=0
# mut TAG FIXTURE WANT — WANT is what the mutant must read for FIXTURE: `accepted`, `refused`, `fault`.
mut() {
    grep -vE "# ($1)\$" "$D/scan.awk" > "$D/m_$1.awk"
    if cmp -s "$D/scan.awk" "$D/m_$1.awk"; then _fail "mutant $1: no line carries the tag — the row tests nothing"; return; fi
    awk -f "$D/m_$1.awk" "$F/$2.tcyr" > "$D/m_$1.out" 2>&1 || true
    if grep -q '^FAULT ' "$D/m_$1.out"; then _r=fault; elif grep -q '^SITE ' "$D/m_$1.out"; then _r=refused; else _r=accepted; fi
    if [ "$_r" = "$3" ]; then NM=$((NM + 1)); else _fail "mutant $1: $2 read $_r without the rule, expected $3 — the rule is not what decides it"; fi
}
mut TAUT-BARE b_bare_one accepted
mut TAUT-NOT b_not_zero accepted
mut TAUT-SELF b_self_eq accepted
mut TAUT-SELF-LITERAL-ONLY g_nan refused
mut TAUT-OR b_or_arm accepted
mut TAUT-AND b_and_all accepted
mut STRIP-PARENS b_paren accepted
mut SELF-PAIR b_eq_one accepted
mut SELF-CALLFREE g_calls refused
mut SELF-STRING-IDENTITY g_interning refused
mut TAUT-SELF-STRING-IDENTITY g_interning refused
mut NONNULL-LIT b_nonnull_str accepted
mut CALL-METHOD g_method refused
mut LEX-COMMENT g_comment refused
mut 'LEX-STRING|LEX-STRING-OPEN' g_string refused
mut LEX-CHAR b_after_char accepted
mut LEX-ATTR b_define accepted
mut LEX-MULTILINE g_multiline_string refused
mut TAUT-REL b_rel_lt accepted
mut ORD-PAIR b_gt_lit accepted
mut REL-SAME-CLASS g_cross_class refused
mut REL-EQ-SPELLING g_spelling refused
mut LIT-NEG b_rel_neg accepted
mut LIT-BOOL b_rel_bool accepted
mut LIT-CHAR b_rel_char accepted
mut LIT-ESC b_rel_char_esc accepted
mut LIT-HEX b_rel_hex accepted
mut LIT-OCT b_lte_oct accepted
mut LIT-DEC b_rel_lt accepted
mut LIT-FLOAT b_rel_float accepted
mut LIT-WRAP g_big_fail refused
mut LIT-DIGITS g_float_round_fail refused
mut LIT-BITS g_float_bits_fail refused
mut LIT-ZERO g_negzero_fail refused
# The blindness check: a scanner that cannot close a string on its line (LEX-STRING gone) swallows
# code; here it swallows line 3's assertion and is back in step by the end of the file, so no string
# is left open — the check is what says so, and with it gone too: silence. The full scanner is silent.
printf 'include "lib/assert.cyr"\nvar s = 0;\nassert_eq(s, 0, "x");\nvar t = 1;   # one " quote\nvar r = assert_summary();\n' > "$F/blind.tcyr"
scan "$F/blind.tcyr" > "$D/blind.out" 2>&1 || true
[ ! -s "$D/blind.out" ] || _fail "mutant BLIND-CHECK: the full scanner is not silent on its fixture: $(head -1 "$D/blind.out")"
grep -v '# LEX-STRING$' "$D/scan.awk" > "$D/m_blind.awk"
grep -v '# BLIND-CHECK$' "$D/m_blind.awk" > "$D/m_blind2.awk"
awk -f "$D/m_blind.awk" "$F/blind.tcyr" > "$D/m_blind.out" 2>&1 || true
awk -f "$D/m_blind2.awk" "$F/blind.tcyr" > "$D/m_blind2.out" 2>&1 || true
if grep -q '^FAULT .*judged 0 assertion call(s), but 1 line(s)' "$D/m_blind.out" && ! grep -q '^FAULT \|^SITE ' "$D/m_blind2.out"; then
    NM=$((NM + 1))
else
    _fail "mutant BLIND-CHECK: a blinded scanner read '$(head -1 "$D/m_blind.out")' with the check, '$(head -1 "$D/m_blind2.out")' without — expected a FAULT, then silence"
fi
_ok "$NM mutants flipped their fixture"

if [ "$NFAIL" -gt 0 ]; then
    echo "FAIL: $NAME: $NFAIL problem(s)"
    exit 1
fi
echo "PASS: $NAME ($NS of ceiling $CEILING sites in $NT .tcyr + $NO other test sources, floor $FL; $NB spellings refused, $NG shapes accepted, $N5 compiled to their verdicts, $NM mutants)"
exit 0
