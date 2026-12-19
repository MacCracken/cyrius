#!/bin/sh
# Gate: `CYRIUS_PKG_VERSION` must resolve from an INCLUDED file at any depth, not only the entry file.
#
# THE BUG (filed by agnostic 2026-08-20 against 6.5.32, fixed v6.5.34). cbt writes
# `#@pkgver <version>` at byte 0 and cycc replaces it with a real declaration. v6.5.21 made
# that declaration CONDITIONAL — emit nothing unless the source names the constant — for a
# good reason kept below. But the scan ran inside PP_EMIT_PKGVER, whose buffer at that
# moment is the ENTRY FILE's raw text, because includes have not been expanded yet. So the
# constant resolved when the entry file named it and failed when only an `include`d file
# did, which is the exact reverse of what a byte-0 marker suggests:
#     error:src/routes/health.cyr:120:73: undefined variable 'CYRIUS_PKG_VERSION'
#
# ⚠ THE v6.5.33 ATTEMPT AT THIS RESTED ON A FALSE PREMISE and was reverted. It recorded the
# version at the marker and APPENDED the declaration after include expansion; the issue file
# records that "globals declared below their use ARE visible (verified separately)". They
# are NOT — `fn f() { return XYZ; } ... var XYZ = 7;` fails with `undefined variable 'XYZ'`
# on 6.5.33. Any future rework that wants to move the declaration must re-check that claim
# first; it is the reason two attempts went down a path that could not work.
#
# THE FIX. Emit the declaration at the top OPTIMISTICALLY, remember its span, and at the
# end of PREPROCESS (6.7.6; v6.5.34 had it at the tail of PP_PASS, which sees only the entry's own
# includes — axis 5) — where every include IS expanded — scan the finished unit. If nothing
# names the constant, blank the declaration to SPACES: identical byte count, so no line and
# no column moves, and whitespace emits no code.
#
# ⚠ The conditional is not optional (axis 3). Declaring unconditionally puts an unused
# global plus its string data into every binary built through `cyrius build`, changing the
# bytes of programs that never asked for the feature. Axes 3, 6 and 7 below measure exactly
# that (an `auto_deps_verb_gate.sh` axis 5 named here until 6.7.20 never did). ⚠ And the tail scan MUST skip the declaration's own bytes — it
# contains the prefix being searched for, so a whole-buffer scan matches itself, keeps the
# global on every build, and silently restores the unconditional behaviour while still
# looking like it has a test.
#
# mutant: fmark_newline src/frontend/lex/pp/include.cyr PP_FMARK "if (op > 0) { if (load8(out + op - 1) != 10) { store8(out + op, 10); op = op + 1; } }" => "" -> "a column on line 1: same diagnostics"
# mutant: pkgver_own_line src/frontend/lex/pp/pass.cyr PP_PASS "if (op > pvo) { op = PP_FMARK(S, out, op, \"<source>\", 1); }" => "" -> "a #derive on line 1: rc with the marker"
# mutant: pkgver_line_bias src/frontend/lex/pp/pass.cyr PP_PASS "_pp_srcline_bias = _pp_srcline_bias + 1;" => "" -> "a line below an include: same diagnostics"
# mutant: pkgver_bounds_bias src/frontend/lex/pp/preprocess.cyr _bnd_lead_marks "k = k + 1;" => "" -> "a refused #bounds: same diagnostics"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pkgver_visible_in_includes: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

mkdir -p "$D/proj/src/routes"
cat > "$D/proj/src/routes/health.cyr" <<'EOF'
fn health_version(): i64 { return CYRIUS_PKG_VERSION; }
EOF
cat > "$D/proj/body.cyr" <<'EOF'
include "src/routes/health.cyr"
fn main(): i64 { syscall(1, 1, health_version(), 5); return 0; }
var _r = main();
syscall(60, _r);
EOF
printf '#@pkgver 0.1.0\n' > "$D/proj/included.cyr"
cat "$D/proj/body.cyr" >> "$D/proj/included.cyr"

# ── AXIS 1: the filed repro — referenced ONLY from an included file.
# Mutation: move the reference scan back inside PP_EMIT_PKGVER (i.e. scan the marker's own
# buffer instead of the expanded unit) → this axis goes red, axis 2 stays green.
echo "axis 1 — CYRIUS_PKG_VERSION referenced only from an included file:"
rc=0; ( cd "$D/proj" && "$CC" < included.cyr > out.bin 2> err.txt ) || rc=$?
check "compiles" 0 "$rc"
if [ "$rc" = "0" ]; then
    chmod +x "$D/proj/out.bin"
    check "prints the version" "0.1.0" "$("$D/proj/out.bin" 2>/dev/null)"
else
    echo "    compiler said: $(head -c 120 "$D/proj/err.txt")"
fi

# ── AXIS 2: the entry-file case, which worked before and must keep working.
printf '#@pkgver 0.1.0\nfn main(): i64 { syscall(1, 1, CYRIUS_PKG_VERSION, 5); return 0; }\nvar _r = main();\nsyscall(60, _r);\n' > "$D/entry.cyr"
echo "axis 2 — referenced from the entry file (regression guard):"
rc=0; "$CC" < "$D/entry.cyr" > "$D/entry.bin" 2>/dev/null || rc=$?; check "compiles" 0 "$rc"
chmod +x "$D/entry.bin" 2>/dev/null
check "prints the version" "0.1.0" "$("$D/entry.bin" 2>/dev/null)"

# ── AXIS 3: byte-neutrality. A marker on a source that never names the constant must
# produce a binary identical to the same source with no marker at all.
# Mutation: drop the blanking branch (always keep the declaration) → this axis goes red.
printf 'fn main(): i64 { return 0; }\nvar _r = main();\nsyscall(60, _r);\n' > "$D/plain.cyr"
printf '#@pkgver 9.9.9\n' > "$D/marked.cyr"; cat "$D/plain.cyr" >> "$D/marked.cyr"
echo "axis 3 — an unreferenced marker must not perturb the binary:"
"$CC" < "$D/plain.cyr"  > "$D/p.bin" 2>/dev/null
"$CC" < "$D/marked.cyr" > "$D/m.bin" 2>/dev/null
# Floor first, so cmp cannot pass on two empty files.
if [ -s "$D/p.bin" ]; then check "the no-marker build is non-trivial" "yes" "yes"
else check "the no-marker build is non-trivial" "yes" "no"; fi
if cmp -s "$D/p.bin" "$D/m.bin"; then check "marked == unmarked" "yes" "yes"
else check "marked == unmarked" "yes" "no"; fi

# ── AXIS 4: line neutrality. The marker occupies a source line but must not shift
# diagnostics — that is the whole reason this is a directive rather than a cbt prepend.
printf 'fn main(): i64 {\n    var a = 1;\n    return zzz;\n}\nvar _r = main();\n' > "$D/e.cyr"
printf '#@pkgver 9.9.9\n' > "$D/em.cyr"; cat "$D/e.cyr" >> "$D/em.cyr"
echo "axis 4 — the marker does not shift diagnostic line numbers:"
# The compiles are MEANT to fail: `|| true` keeps their rc out of the pipeline (6.7.19: under `bash -eo pipefail`, CI's
# shell, the failing compile ended the gate here, axes 4-6 unrun).
a=$({ "$CC" < "$D/e.cyr"  2>&1 >/dev/null || true; } | head -1 | sed 's/.*<source>:\([0-9]*\):.*/\1/')
b=$({ "$CC" < "$D/em.cyr" 2>&1 >/dev/null || true; } | head -1 | sed 's/.*<source>:\([0-9]*\):.*/\1/')
check "error line without marker" 3 "$a"
check "error line with marker"    3 "$b"

# ── AXIS 5: TWO AND THREE LEVELS DOWN (6.7.6 — the agnostic filing of 2026-10-07, archived as
# docs/development/issues/archived/2026-10-07-pkgver-not-visible-in-nested-includes.md). The
# entry includes mid.cyr, which includes the file that names the constant. The v6.5.34 scan ran at
# the tail of PP_PASS, which expands only the ENTRY's includes (an included file's own `include`
# lines are expanded later, by PP_IFDEF_PASS), so the declaration was blanked under the reference:
#     error:src/inc.cyr:1:..: undefined variable 'CYRIUS_PKG_VERSION'
# Mutation (verified 2026-10-08, a scratch tree run as CYCC=<mutant>): PP_RESOLVE_PKGVER back at the
# tail of PP_PASS (PREPROCESS's call removed) -> both axis-5 `compiles` rows red, axes 1-4 and 6 green.
# Mutation (verified): PP_PKGVER_AT's re-check inverted (a found declaration is never blanked) ->
# axis 3 and axis 6 red (`marked == unmarked`), axes 1, 2, 4, 5 green.
mkdir -p "$D/nest/src"
printf 'fn pkg_v(): i64 { return CYRIUS_PKG_VERSION; }\n' > "$D/nest/src/inc.cyr"
printf 'include "src/inc.cyr"\n' > "$D/nest/src/mid.cyr"
printf 'include "src/mid.cyr"\n' > "$D/nest/src/top.cyr"
NB='fn main(): i64 { syscall(1, 1, pkg_v(), 5); return 0; }\nvar _r = main();\nsyscall(60, _r);\n'
printf '#@pkgver 0.2.0\ninclude "src/mid.cyr"\n'"$NB" > "$D/nest/two.cyr"
printf '#@pkgver 0.3.0\ninclude "src/top.cyr"\n'"$NB" > "$D/nest/three.cyr"
echo "axis 5 — referenced only from a file two / three include levels down:"
for lv in two three; do
    want=0.2.0; [ "$lv" = three ] && want=0.3.0
    rc=0; ( cd "$D/nest" && "$CC" < "$lv.cyr" > "$lv.bin" 2> "$lv.err" ) || rc=$?
    check "$lv levels: compiles" 0 "$rc"
    if [ "$rc" = "0" ]; then
        chmod +x "$D/nest/$lv.bin"
        check "$lv levels: prints the version" "$want" "$("$D/nest/$lv.bin" 2>/dev/null)"
    else
        echo "    compiler said: $(grep '^error' "$D/nest/$lv.err" | head -1 | head -c 160)"
    fi
done

# ── AXIS 6: the unreferenced marker stays byte-neutral when the unit nests includes (the scan now
# covers the files two levels down; none of these names the constant).
mkdir -p "$D/neu/src"
printf 'fn neu_a(): i64 { return 3; }\n' > "$D/neu/src/a.cyr"
printf 'include "src/a.cyr"\nfn neu_b(): i64 { return neu_a() + 1; }\n' > "$D/neu/src/b.cyr"
printf 'include "src/b.cyr"\nfn main(): i64 { return neu_b() - 4; }\nvar _r = main();\nsyscall(60, _r);\n' > "$D/neu/plain.cyr"
printf '#@pkgver 9.9.9\n' > "$D/neu/marked.cyr"; cat "$D/neu/plain.cyr" >> "$D/neu/marked.cyr"
echo "axis 6 — an unreferenced marker over nested includes does not perturb the binary:"
( cd "$D/neu" && "$CC" < plain.cyr > p.bin 2>/dev/null && "$CC" < marked.cyr > m.bin 2>/dev/null )
if [ -s "$D/neu/p.bin" ]; then check "the nested no-marker build is non-trivial" "yes" "yes"
else check "the nested no-marker build is non-trivial" "yes" "no"; fi
if cmp -s "$D/neu/p.bin" "$D/neu/m.bin"; then check "nested: marked == unmarked" "yes" "yes"
else check "nested: marked == unmarked" "yes" "no"; fi

# ── AXIS 7 (6.7.20): A MENTION IS NOT A REFERENCE (issues/archived/2026-11-04-pkgver-declared-by-a-comment-mention.md).
# The scan matched `CYRIUS_PKG_` anywhere in the unit, so a bundle whose COMMENT named the constant
# declared it in every unit that included the bundle, and the literal, first in .rodata, shifted every
# later literal by the version's length. A comment, a string body and a longer name are not references
# (each build byte-identical to the unmarked one); a real reference still keeps the declaration when it
# follows an attribute on its line (LEX reads the rest of that line as code) or a char literal `'"'` /
# `'#'` (which a naive string / comment skip would take for an opener).
# Mutations (verified 6.7.20, CYCC=<mutant>): `_pp_pkgver_scan` matching in every state (the raw byte
# scan) -> the six comment / string rows red; PP_LEXST in place of PP_LEXST_AT on `#` -> attr_line red;
# the left-boundary test dropped -> longer_name red; `'` left out of the walk -> char_quote / char_hash red.
echo "axis 7 — a comment, a string or a longer name naming the constant does not declare it:"
mkdir -p "$D/men/src"
MB='fn main(): i64 { var s = "hi"; syscall(1, 1, s, 2); return 0; }\nvar _r = main();\nsyscall(60, _r);\n'
# men_row <name> <printf-fmt of the source>  — marked build == unmarked build, and no version bytes
men_row() {
    printf "$2" > "$D/men/$1.cyr"
    printf '#@pkgver 7.7.7-mention\n' > "$D/men/$1.m.cyr"; cat "$D/men/$1.cyr" >> "$D/men/$1.m.cyr"
    rc=0; ( cd "$D/men" && "$CC" < "$1.cyr" > "$1.p" 2>/dev/null && "$CC" < "$1.m.cyr" > "$1.m" 2>/dev/null ) || rc=$?
    check "$1: both build" 0 "$rc"
    if [ -s "$D/men/$1.p" ] && cmp -s "$D/men/$1.p" "$D/men/$1.m"; then check "$1: marked == unmarked" yes yes
    else check "$1: marked == unmarked" yes no; fi
    check "$1: no version literal" 0 "$(grep -c -a '7\.7\.7-mention' "$D/men/$1.m" || true)"
}
men_row comment_entry  "# A comment that only names CYRIUS_PKG_VERSION; no code uses it.\n$MB"
printf '# --version is compiled in (CYRIUS_PKG_VERSION) since 2.5.5\nfn bundle_f(): i64 { return 1; }\n' > "$D/men/src/bundle.cyr"
men_row comment_include "include \"src/bundle.cyr\"\n$MB"
men_row comment_trailing "var a = 1;   # CYRIUS_PKG_VERSION\n$MB"
men_row string_only    "var name = \"CYRIUS_PKG_VERSION\";\n$MB"
men_row string_ml      "var name = \"line one\nCYRIUS_PKG_VERSION\";\n$MB"
men_row string_escq    "var name = \"q \\\\\" CYRIUS_PKG_VERSION\";\n$MB"
men_row longer_name    "var my_CYRIUS_PKG_X = 3;\n$MB"
echo "axis 7 — ...and a real reference after an attribute or a char literal still declares it:"
# ref_row <name> <printf-fmt of src/ref.cyr>  — the entry includes it; the binary prints the version
ref_row() {
    printf "$2" > "$D/men/src/$1.cyr"
    printf '#@pkgver 0.7.0\ninclude "src/%s.cyr"\nfn main(): i64 { syscall(1, 1, pkg_v(), 5); return 0; }\nvar _r = main();\nsyscall(60, _r);\n' "$1" > "$D/men/$1.r.cyr"
    rc=0; ( cd "$D/men" && "$CC" < "$1.r.cyr" > "$1.r" 2> "$1.r.err" ) || rc=$?
    check "$1: compiles" 0 "$rc"
    if [ "$rc" = 0 ]; then chmod +x "$D/men/$1.r"; check "$1: prints the version" 0.7.0 "$("$D/men/$1.r" 2>/dev/null)"
    else echo "    compiler said: $(grep '^error' "$D/men/$1.r.err" | head -1 | head -c 160)"; fi
}
ref_row attr_line  '#must_use fn pkg_v(): i64 { return CYRIUS_PKG_VERSION; }\n'
ref_row char_quote "fn pkg_v(): i64 { var q = '\"'; return CYRIUS_PKG_VERSION; }\n"
ref_row char_hash  "fn pkg_v(): i64 { var h = '#'; return CYRIUS_PKG_VERSION; }\n"
ref_row str_hash   'fn pkg_v(): i64 { var h = "# x"; return CYRIUS_PKG_VERSION; }\n'
ref_row str_ml     'var pre = "a\n# b";\nfn pkg_v(): i64 { return CYRIUS_PKG_VERSION; }\n'

# ── AXIS 8 (6.7.22): THE FIRST INCLUDED FILE IS ITS OWN FILE. The declaration ends in no newline, so an `include` on the
# next line wrote its `#@file` marker mid-line, where FM_BUILD does not read one: the file had no span and read as the
# entry's. Its `private` fns were callable from the entry (exit 9 where the build must be refused), and its errors named
# `<source>`. `cyrius build` of any project with a `version` writes exactly this prelude.
# Since axis 9 gave the declaration its own line, PP_FMARK's newline and that line each hold these rows alone: the
# newline's mutant (`fmark_newline`, the header) reddens axis 9's rows.
echo "axis 8 — the file included right below the marker keeps its own name:"
mkdir -p "$D/own"
printf 'private\nfn hid(): i64 { return 9; }\npub fn seen(): i64 { return hid(); }\n' > "$D/own/lib.cyr"
printf 'fn other(): i64 { return 1; }\n' > "$D/own/other.cyr"
printf 'fn bad(): i64 {\n    return zzz;\n}\n' > "$D/own/bad.cyr"
# own_err <row> <want: the first error line, its excerpt dropped> <printf-fmt of the source>
own_err() {
    printf "$3" > "$D/own/e.cyr"
    rc=0; ( cd "$D/own" && "$CC" < e.cyr > e.bin 2> e.err ) || rc=$?
    check "$1: refused" 1 "$rc"
    check "$1: where" "$2" "$(grep '^error' "$D/own/e.err" | head -1 | cut -d"'" -f1-3)"
}
BODY='syscall(60, hid());\n'
own_err "private, no marker"     "error:<source>:2:17: 'hid' is private to its file" "include \"lib.cyr\"\n$BODY"
own_err "private, under pkgver"  "error:<source>:2:17: 'hid' is private to its file" "#@pkgver 0.1.0\ninclude \"lib.cyr\"\n$BODY"
own_err "private, as cbt writes it" "error:<source>:1:17: 'hid' is private to its file" "#@incdir src\n#@pkgver 0.1.0\ninclude \"lib.cyr\"\ninclude \"other.cyr\"\n#@srcline\n$BODY"
own_err "private, second include" "error:<source>:3:17: 'hid' is private to its file" "#@pkgver 0.1.0\ninclude \"other.cyr\"\ninclude \"lib.cyr\"\n$BODY"
own_err "an error in the include" "error:bad.cyr:2:12: undefined variable 'zzz' (missing include or enum?)" "#@pkgver 0.1.0\ninclude \"bad.cyr\"\nsyscall(60, bad());\n"
printf '#@pkgver 0.1.0\ninclude "lib.cyr"\nsyscall(60, seen());\n' > "$D/own/ok.cyr"
rc=0; ( cd "$D/own" && "$CC" < ok.cyr > ok.bin 2> ok.err ) || rc=$?
check "its public fn: compiles" 0 "$rc"
chmod +x "$D/own/ok.bin"; rc=0; ( "$D/own/ok.bin" ) || rc=$?; check "its public fn: runs" 9 "$rc"

# ── AXIS 9 (6.7.22): THE SOURCE'S FIRST LINE IS A LINE OF ITS OWN BELOW THE MARKER. The declaration stood in front of it:
# a `#derive` there was lost ("undefined function 'P_a'"), a diagnostic's column counted the declaration's bytes
# (1:44 for 1:11), and a line below an `include`, or a refused `#bounds`, was numbered one too high. Each source is
# compiled with and without the marker and must say the same, byte for byte (the excerpt and caret included).
# Its mutants (the header): the re-anchor dropped -> the derive and column rows red; the bias dropped -> the two line rows.
echo "axis 9 — the marker changes nothing the source's own lines say:"
same_row() {   # same_row <row> <want rc> <text the diagnostics hold> <printf-fmt of the source>
    printf "$4" > "$D/own/p.cyr"
    { printf '#@pkgver 0.1.0\n'; cat "$D/own/p.cyr"; } > "$D/own/q.cyr"
    rc=0; ( cd "$D/own" && "$CC" < p.cyr > p.bin 2> p.err ) || rc=$?; check "$1: rc without the marker" "$2" "$rc"
    rc=0; ( cd "$D/own" && "$CC" < q.cyr > q.bin 2> q.err ) || rc=$?; check "$1: rc with the marker" "$2" "$rc"
    check "$1: the text expected" 1 "$(grep -cF "$3" "$D/own/p.err" || true)"
    if cmp -s "$D/own/p.err" "$D/own/q.err"; then check "$1: same diagnostics" yes yes
    else check "$1: same diagnostics" yes "no: $(grep -m1 '^error' "$D/own/q.err")"; fi
}
same_row "a #derive on line 1" 0 "" '#derive(accessors)\nstruct P { a; b; }\nvar p = P { 4, 5 };\nsyscall(60, P_a(&p) + 3);\n'
chmod +x "$D/own/q.bin"; rc=0; ( "$D/own/q.bin" ) || rc=$?; check "a #derive on line 1: runs" 7 "$rc"
same_row "a column on line 1" 1 "error:<source>:1:11: expected ';', got number 2" 'var x = 1 2;\n'
same_row "an #assert on line 1" 1 "error:<source>:1:17: #assert failed: x" '#assert 1 == 2, "x"\nsyscall(60, 3);\n'
same_row "a line below an include" 1 "error:<source>:3:11: expected ';', got number 2" 'var a = 1;\ninclude "other.cyr"\nvar x = 1 2;\n'
same_row "a refused #bounds" 1 "error:<source>:2:1: #bounds must sit in the entry file" 'var a = 1;\n#bounds\nsyscall(60, 3);\n'

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: pkgver-visible-in-includes — resolves from includes at any depth, byte- and line-neutral when unused"
    exit 0
fi
echo "FAIL: pkgver-visible-in-includes — $fails assertion(s) failed"
exit 1
