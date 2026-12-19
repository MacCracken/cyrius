#!/bin/sh
# tests/gates/frontend/lint_reports_unparseable.sh — v6.5.19
#
# `cyrius lint` never reports a clean bill of health on a file that does not parse —
# AND never refuses to lint a file it merely cannot RESOLVE.
#
# THE FILED DEFECT (hisab, the residual half of the dead-fn-body filing). On the
# filing's verbatim source, at 6.5.18:
#     cyrius build src/g.cyr build/g   exit=1   error:<source>:1:20: unexpected ';'
#     cyrius lint  src/g.cyr           exit=0   0 warnings
# `programs/cyrlint.cyr` is a line-based scanner with no parser — "does this file
# parse?" is not a question it can ask, so `0 warnings` was a true statement about its
# nine rules and a false one about the file. v6.5.19 runs a compiler syntax pre-pass in
# `cmd_lint` first (cbt/commands/lint.cyr) and forwards the compiler's own diagnostic.
#
# ⭐ AXIS 3 IS THE ONE THAT MATTERS. The cheap implementation — gate on the compiler's
# EXIT CODE — passes axes 1 and 2 and is WRONG: 38 of the 191 files this repo lints
# exit non-zero standalone, 27 with `undefined variable 'X' (missing include or enum?)`
# through the same `_err_head` and the same exit 1 as a syntax error. That version of
# the fix makes `cyrius lint` refuse 20 % of the stdlib. Axis 3 copies `lib/fs.cyr`
# into a bare directory with no manifest and no lib/, checks with `cyrius check` that
# it genuinely cannot resolve there, and then REQUIRES lint to run anyway. A gate
# without it would bless the broken implementation.
#
# ⭐ AXIS 6 IS THE OTHER ONE THAT MATTERS (added v6.5.19, after this gate shipped
# GREEN over a live P1). Axis 3 proves an UNRESOLVABLE file is still linted, but it
# picks `lib/fs.cyr`, which takes `Str` params and never reads `.field` off one — so
# it sails past the actual hole. Six struct-field sites in `src/frontend/parse/decl/field.cyr`
# reported RESOLUTION failures through `ERR(S)`, the SYNTAX emitter, so a module doing
# `total = total + e.size;` with `Entry` declared in a SIBLING FILE — the ordinary
# layout for any project whose manifest concatenates modules — came back
# `unexpected ';'` and was condemned. 3 of stiva's 29 src files, i.e. the repo that
# filed this very issue. In-repo exposure is genuinely zero (246/246 lint), which is
# exactly why the first version of this gate could not see it. Axis 6 proves each
# fixture is WELL-FORMED (the same bytes compile once the sibling is concatenated in
# front) before demanding that lint run it.
#
# ANTI-VACUOUS: axis 2 (a clean file still prints `0 warnings`, exit 0) stops the gate
# being satisfiable by condemning everything; axis 5 requires unresolvable-but-
# well-formed shapes to pass through untouched; axis 7 stops axis 6 being satisfiable
# by switching the pre-pass off for anything containing a dot.
#
# MUTATION PROOF (all four run at v6.5.19, RED then GREEN):
#   * delete `if (_lint_syntax_prepass(file) != 0) { return 1; }` from `cmd_lint`
#     -> 13 RED: axes 1, 4 (all six shapes) and 7; axes 2/3/5/6 green.
#   * replace the message-class test with exit-code gating (`if (cr == 0) return 0`)
#     -> 19 RED: axis 3, axis 5 (u1/u3) and ALL FOUR of axis 6; axes 1/4/7 green.
#     Note it takes axis 6 down too — the cross-file shape exits 1 like any other
#     unresolvable file, which is the whole reason exit-code gating is wrong.
#   * ⭐ SEMANTIC mutation, not textual — revert `src/frontend/parse/decl/field.cyr`'s
#     `if (sid == 0) { ERR_IDENT(...); return 0; }` to the pre-6.5.19
#     `if (sid == 0) { ERR(S); }` and rebuild cycc -> axis 6 RED on x_read/x_write/
#     x_method/x_chain (premise C and the LINTED rows both flip), axes 1-5 green.
#     This is the real defect, reintroduced; a rename or a deleted string proves
#     nothing here.
#   * drop the `unexpected ` row from `_lint_msg_is_syntax` (the tempting "narrow
#     the predicate" shortcut) -> 8 RED across axes 1, 4 and 7, axis 6 green: the
#     filed repro IS `unexpected ';'`, so that shortcut buys axis 6 by gutting the
#     detection the issue asked for. That is why v6.5.19 fixed the compiler instead.
#
# ⛔ 6.6.11 (O4) — THE CLASSIFIER IS INVERTED. Lint used to refuse only when an error's
# message began with an entry of a SYNTAX allow-list, so any refusal the list did not name
# linted `0 warnings`, rc 0 — measured on `#derive(accessors)` over an enum and on a #derive
# over neither a struct nor an enum, both refused by `cyrius build`. Now EVERY compiler
# refusal fails lint, unless each error line is in the named CONTEXT set
# (`_lint_msg_is_context`: `… requires include "…"`, an array sized by another file's enum
# constant, a struct declared in a sibling module). The refusal line now reads "does not parse
# or compile" (a #derive refusal is not a parse failure). Axis 10 is the new refusal
# rows; axis 11 the context controls (ganita- and yukti-shaped); u3 (a duplicate variable,
# which no context can fix) moved from axis 5's lint-anyway set into axis 10.
# MUTATION (6.6.11): `_lint_capture_verdict` back to "refuse only on a syntax-class message"
# -> axis 10 RED (derive rows + u3), axes 1-9, 11 green.
# MUTATION (6.6.11, B10 review): `_lint_syntax_prepass`'s no-error-line branch back to
# "warn and lint anyway" (return 0) -> axis 12 RED (10 rows; its 2 ANTI-VACUOUS rows green), every other axis green.
# 6.7.23 (axis 20): mutants programs/dev/mutate.cyr replays.
# mutant: sibling_refused src/frontend/lex/pp/serialize.cyr _pp_dunseen "    if (_syntax_only == 0) { return 0; }" => "    if (_syntax_only < 2) { return 0; }" -> "d_union is LINTED, not refused"
# mutant: vec_refused src/frontend/lex/pp/serialize.cyr _pp_dunseen "\"Str cstring u128 \"" => "\"Str cstring Vec u128 \"" -> "d_vec is LINTED, not refused"
# mutant: never_passed src/frontend/lex/pp/serialize.cyr _pp_dunseen "return _pp_dword_in(t, \"Str cstring u128 \") == 0;" => "return 1;" -> "has no codec in any file: refused"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

for b in "$ROOT/build/cyrius" "$CC"; do
    if [ ! -x "$b" ]; then
        echo "FAIL: lint-reports-unparseable — $b not built"
        exit 1
    fi
done
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: lint_reports_unparseable: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
# Hermetic toolchain: a CYRIUS_HOME of this tree's binaries and the compiler under test, or the
# gate silently exercises whatever cycc/cyrlint happen to be installed. The CLI is in it too: it
# takes the cycc beside ITSELF first, so `$ROOT/build/cyrius` would run build/cycc, never $CYCC.
mkdir -p "$T/home/bin"
CYRIUS="$T/home/bin/cyrius"
cp "$ROOT/build/cyrius" "$CYRIUS"
cp "$CC" "$T/home/bin/cycc"
# `build/` is gitignored apart from the tracked compilers, and nothing upstream of this
# gate builds cyrlint — so BUILD it (into the home) rather than skip. A gate that skips itself on
# a fresh clone is the placebo shape this repo keeps paying for.
if [ -x "$ROOT/build/cyrlint" ]; then cp "$ROOT/build/cyrlint" "$T/home/bin/cyrlint"
else "$CC" < "$ROOT/programs/cyrlint.cyr" > "$T/home/bin/cyrlint" 2> /dev/null || true; fi
if [ ! -s "$T/home/bin/cyrlint" ]; then
    echo "FAIL: lint-reports-unparseable — no build/cyrlint, and $CC could not build programs/cyrlint.cyr"
    exit 1
fi
chmod +x "$CYRIUS" "$T/home/bin/cycc" "$T/home/bin/cyrlint"
CYRIUS_HOME="$T/home"
export CYRIUS_HOME

# lint $file (relative to $T/w) -> writes $T/o (stdout) and $T/e (stderr), echoes rc
lint() {
    rc=0
    ( cd "$T/w" && timeout 300 "$CYRIUS" lint "$1" > "$T/o" 2> "$T/e" ) || rc=$?
    echo "$rc"
}
mkdir -p "$T/w/src"

# ── AXIS 1 — the filed repro, verbatim.
echo "axis 1 — the filed repro: lint must not bless a file the compiler rejects:"
printf 'fn g_g() { var x = ; this is not cyrius at all ]] ((\n    return 0; }\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/src/g.cyr"
rc=$(lint src/g.cyr)
check "exits non-zero" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
check "no bare '0 warnings' on stdout" 0 "$(grep -c '^0 warnings' "$T/o" || true)"
check "names the syntax error" 1 "$(grep -c "unexpected ';'" "$T/e" || true)"
check "cites line:column" 1 "$(grep -cE ':[0-9]+:[0-9]+: unexpected' "$T/e" || true)"
check "says lint checks did not run" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ── AXIS 2 — ANTI-VACUOUS: a well-formed file still lints normally.
echo "axis 2 — ANTI-VACUOUS: a clean file still lints and reports 0 warnings, exit 0:"
printf 'fn ok_one() { return 1; }\nfn main() { return ok_one(); }\nvar r = main();\n' > "$T/w/clean.cyr"
rc=$(lint clean.cyr)
check "exit" 0 "$rc"
check "prints '0 warnings'" 1 "$(grep -c '^0 warnings' "$T/o" || true)"

# ── AXIS 3 — ⭐ THE DISCRIMINATOR. A real stdlib module, alone in a directory with no
# manifest and no lib/, cannot RESOLVE — and must still be linted.
echo "axis 3 — ⭐ a file that cannot RESOLVE (no manifest, no lib/) is still linted:"
# A file that PARSES but cannot RESOLVE: names nothing in scope defines. ⚠ This used to be a
# copy of lib/fs.cyr, which did not resolve alone only because it relied on its caller for its
# definers — 6.6.9 bite 7 made every stdlib module include its own, so that copy started to
# resolve and this axis's premise went false. A synthetic file keeps the premise independent of
# how self-sufficient the stdlib is. CHANGELOG [6.6.9]
printf '%s\n' \
  'fn fs_copy_probe(p): i64 {' \
  '    var fd = unresolved_open(p, CYR_NO_SUCH_FLAG, 0);' \
  '    if (fd < 0) { return CYR_NO_SUCH_ERR; }' \
  '    return unresolved_close(fd);' \
  '}' \
  'var r = fs_copy_probe("x");' > "$T/w/fs_copy.cyr"
crc=0
( cd "$T/w" && timeout 300 "$CYRIUS" check fs_copy.cyr > "$T/co" 2> "$T/ce" ) || crc=$?
check "premise: the file really does not resolve here (check exits non-zero)" "yes" \
    "$([ "$crc" != 0 ] && echo yes || echo no)"
# v6.5.23 (R1): the resolution sites became REPORT-AND-CONTINUE, so a compile now
# names EVERY unresolved symbol instead of dying on the first. This axis asserts the
# errors are the RESOLUTION class — not how many there are. Pinning the count to 1 was
# pinning the old stop-at-first-error limitation that R1 deliberately removed.
check "premise: and they are RESOLUTION errors, not syntax ones" "yes" \
    "$([ "$(grep -c 'undefined variable' "$T/ce" || true)" -ge 1 ] && echo yes || echo no)"
rc=$(lint fs_copy.cyr)
check "lint still runs (exit 0)" 0 "$rc"
check "lint still reports a count" 1 "$(grep -c 'warnings' "$T/o" || true)"
check "lint does NOT claim a parse failure" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ── AXIS 4 — a spread of syntax shapes, so detection is not keyed on one message.
echo "axis 4 — every syntax shape is caught, not just the filed one:"
i=0
write_broken() { i=$((i + 1)); printf '%b' "$1" > "$T/w/b$i.cyr"; }
write_broken 'fn a() { var x = ; return 0; }\nfn main() { return 0; }\nvar r = main();\n'
write_broken 'fn a() { var x = 1 return x; }\nfn main() { return 0; }\nvar r = main();\n'
write_broken 'fn a() { var s = "unterminated;\n    return 0; }\nfn main() { return 0; }\nvar r = main();\n'
write_broken 'fn a() { return (1 + 2; }\nfn main() { return 0; }\nvar r = main();\n'
write_broken 'fn a(; ) { return 0; }\nfn main() { return 0; }\nvar r = main();\n'
write_broken 'fn main() { return 0; }\nvar r = main()\n}}} ]]] (((\n'
# 6.6.10 (the dropped-at-sign lexer bug): a stray `@` was dropped by the LEXER, so `return @@@;` compiled at rc 0
# and lint printed `0 warnings` over it. Refused by name now, like `$`.
write_broken 'fn a() { return @@@; }\nfn main() { return a(); }\nvar r = main();\n'
write_broken 'fn a() { var y = 5 @- 3; return y; }\nfn main() { return a(); }\nvar r = main();\n'
n=$i
j=1
while [ "$j" -le "$n" ]; do
    rc=$(lint "b$j.cyr")
    check "broken shape $j rejected" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
    check "broken shape $j: no bare '0 warnings'" 0 "$(grep -c '^0 warnings' "$T/o" || true)"
    j=$((j + 1))
done

# ── AXIS 5 — ANTI-VACUOUS the other way: well-formed but unresolvable shapes must be
# linted normally. These are the messages an exit-code-gated implementation would
# mistake for syntax errors.
echo "axis 5 — ANTI-VACUOUS: unresolvable-but-well-formed files are linted, not refused:"
printf 'fn a() { return SOME_UNDEFINED_CONST; }\nfn main() { return a(); }\nvar r = main();\n' > "$T/w/u1.cyr"
printf 'fn a() { return some_undefined_fn(1); }\nfn main() { return a(); }\nvar r = main();\n' > "$T/w/u2.cyr"
for f in u1.cyr u2.cyr; do
    rc=$(lint "$f")
    check "$f linted, not refused (exit 0)" 0 "$rc"
    check "$f no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"
done

# ── AXIS 6 — ⭐ THE SHAPE THAT ACTUALLY BROKE (v6.5.19, P1). A module that reads
# `.field` off a value whose STRUCT IS DECLARED IN A SIBLING FILE. This is the
# ordinary layout for any project whose manifest concatenates modules — no include
# in the consuming file — and it is what `cyrius lint <one file>` is FOR.
#
# At 6.5.18 the compiler reported all six of these through `ERR(S)`, the syntax
# emitter, so `total = total + e.size;` came back `unexpected ';'` and lint (which
# must classify on the message, never the exit code — see axis 3) condemned the
# file. Measured: 3 of stiva's 29 src files, i.e. the repo that FILED this issue.
# Axis 3 alone does NOT cover it: `lib/fs.cyr` takes `Str` params but never reads
# `.field` off one, so it sails straight past the hole.
#
# The premise rows are the load-bearing part. For each shape we prove the file is
# GENUINELY WELL-FORMED CYRIUS — it compiles the moment the sibling is concatenated
# in front of it — and that standalone it fails for a NAME reason. Only then is
# "lint must still lint it" a fair demand rather than a licence to bless garbage.
echo "axis 6 — ⭐ a module using '.field' on a struct declared in a SIBLING file:"
# The shape is copied from the real filing, not invented: stiva/src/build.cyr:619-621
#     var e: TarEntry = vec_get(entries, i);
#     total = total + e.size;
# with `struct TarEntry` in src/storage.cyr. A TYPED LOCAL whose struct name is not
# resolvable in this translation unit — that is what makes it a resolution failure.
printf 'struct Entry { size; kind; }\nstruct Outer { inner: Entry; tag; }\nfn Entry_size2(self) { return 2; }\n' > "$T/w/sib_types.cyr"
# read / write / method / chained — four of the six sites that shared the defect.
printf 'fn total_of(p) {\n    var total = 0;\n    var e: Entry = p;\n    total = total + e.size;\n    return total;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_read.cyr"
printf 'fn set_of(p) {\n    var e: Entry = p;\n    e.size = 7;\n    return 0;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_write.cyr"
printf 'fn call_of(p) {\n    var e: Entry = p;\n    return e.size2();\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_method.cyr"
printf 'fn deep_of(p) {\n    var o: Outer = p;\n    return o.inner.size;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_chain.cyr"
CYCC="$T/home/bin/cycc"
for f in x_read x_write x_method x_chain; do
    # PREMISE A — standalone it does NOT compile (it genuinely lacks context).
    src="$T/w/$f.cyr"
    src_rc=0
    ( cd "$T/w" && "$CYCC" < "$src" > /dev/null 2> "$T/pe" ) || src_rc=$?
    check "premise: $f alone does not compile" "yes" "$([ "$src_rc" != 0 ] && echo yes || echo no)"
    # PREMISE B — and the reason is a NAME, not the grammar: concatenating the
    # sibling struct declaration in front of it makes the SAME BYTES compile.
    cat "$T/w/sib_types.cyr" "$src" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" < "$T/w/joined_$f.cyr" > /dev/null 2> "$T/pj" ) || j_rc=$?
    check "premise: $f compiles once the sibling struct is in scope" 0 "$j_rc"
    # PREMISE C — the standalone diagnostic is NOT of the syntax class.
    check "premise: $f standalone error is not 'unexpected …'/'expected …'" 0 \
        "$(grep -cE '^error:[^ ]*: (unexpected|expected) ' "$T/pe" || true)"
    # THE ASSERTION — lint runs it rather than condemning it.
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
    check "$f reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
    check "$f no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"
done

# ── AXIS 7 — ANTI-VACUOUS for axis 6: a file that mixes a cross-file field access
# with a REAL syntax error is still refused. Without this, axis 6 is satisfiable by
# switching the pre-pass off for anything containing a dot.
echo "axis 7 — ANTI-VACUOUS: a cross-file field access does NOT immunise a broken file:"
printf 'fn total_of(p) {\n    var total = ;\n    var e: Entry = p;\n    total = total + e.size;\n    return total;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_both.cyr"
rc=$(lint x_both.cyr)
check "still refused when a real syntax error is present" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
check "and it names the syntax error" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# The SIXTH site — a genuinely wrong field name in a CHAINED access, with both
# structs in scope. It has no other coverage here, and unlike the four above it is a
# real user error: it must still be REPORTED, still be named, and still not be
# dressed up as a syntax error (which is what would put it back on lint's chopping
# block). `cyrlint` cannot check names, so lint runs it and the compiler catches it.
printf 'fn deep_bad(p) {\n    var o: Outer = p;\n    return o.inner.nope;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_badfield.cyr"
cat "$T/w/sib_types.cyr" "$T/w/x_badfield.cyr" > "$T/w/joined_badfield.cyr"
bf_rc=0
( cd "$T/w" && "$CYCC" < "$T/w/joined_badfield.cyr" > /dev/null 2> "$T/pb" ) || bf_rc=$?
check "a wrong nested field IS an error even with both structs in scope" "yes" \
    "$([ "$bf_rc" != 0 ] && echo yes || echo no)"
check "…and it names the field and the struct" 1 \
    "$(grep -c "unknown field 'nope' on struct 'Entry'" "$T/pb" || true)"
check "…and it is not reported as a syntax error" 0 \
    "$(grep -cE '^error:[^ ]*: (unexpected|expected) ' "$T/pb" || true)"

# ── AXIS 8 — ⭐ THE ORDERING HOLE (v6.5.19). A file that is BOTH unresolvable AND
# syntactically broken, with the RESOLUTION failure FIRST.
#
# This is the axis the gate was missing, and its absence is why the originally filed
# hisab defect was still reachable after the fix that claimed to close it. Axes 3 and 5
# cover unresolvable-but-WELL-FORMED; axis 1 and 4 cover broken-but-RESOLVABLE. Nothing
# covered the intersection — and the intersection was still broken, in exactly the
# filed shape: `0 warnings`, exit 0, on a file that does not parse.
#
# WHY IT FAILED: the pre-pass classifies on the compiler's message, but an undefined
# VARIABLE is a parse-time abort (`--allow-undef` only reaches the fixup stage), and
# the compiler stopped at the FIRST error. So the syntax error on line 2 was never
# reported, no syntax-class message appeared, and lint concluded the file was fine.
# The order matters and nothing tested the order. Fixed by `--syntax-only`
# (src/common/util.cyr), which resolves unknown names to a benign constant so the
# grammar errors survive.
#
# The PREMISE row is the load-bearing part: it proves that a PLAIN compile still stops
# at the resolution error, i.e. the hazard this axis guards is real and not an artefact
# of the fixture. If someone ever makes plain compiles multi-error, that row fails
# loudly rather than the axis quietly becoming vacuous.
echo "axis 8 — ⭐ a file that is BOTH unresolvable AND broken, resolution error FIRST:"
printf 'fn a() { return SOME_UNDEFINED_CONST; }\nfn b() { var x = ; this is not cyrius at all ]] ((\n    return 0; }\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/both.cyr"
CYCC="$T/home/bin/cycc"
p_rc=0
( cd "$T/w" && "$CYCC" < "$T/w/both.cyr" > /dev/null 2> "$T/be" ) || p_rc=$?
# v6.5.23 (R1): a plain compile no longer STOPS at the resolution error — it reports it
# and keeps parsing, so it now reaches the syntax error too. Both premises are restated
# for the post-R1 compiler. ⭐ The axis's real subject is UNCHANGED and still below: lint
# must REFUSE this file and NAME the syntax error. What changed is only that the raw
# compiler no longer hides the second error behind the first — which is the whole point
# of R1, so asserting the old behaviour here would assert the defect.
check "premise: a plain compile reports the RESOLUTION error" "yes" \
    "$([ "$(grep -c 'undefined variable' "$T/be" || true)" -ge 1 ] && echo yes || echo no)"
check "premise: …and R1 means it now reaches the syntax error too" "yes" \
    "$([ "$(grep -c "unexpected ';'" "$T/be" || true)" -ge 1 ] && echo yes || echo no)"
rc=$(lint both.cyr)
check "lint REFUSES it (exit non-zero)" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
check "no bare '0 warnings' on stdout" 0 "$(grep -c '^0 warnings' "$T/o" || true)"
check "names the syntax error hidden behind the resolution one" 1 \
    "$(grep -c "unexpected ';'" "$T/e" || true)"
check "says lint checks did not run" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ANTI-VACUOUS for axis 8: the SAME file with the syntax error removed is unresolvable
# ONLY, and must still be linted. Without this row, axis 8 is satisfiable by refusing
# every file that fails to resolve — which is precisely the P1 that shipped at 6.5.19
# and had to be reverted (see `_syntax_only`'s comment on why panic-mode recovery was
# rejected: it MANUFACTURED an `unexpected else` on a perfectly well-formed file).
printf 'fn a() { return SOME_UNDEFINED_CONST; }\nfn b() { var y = OTHER_UNDEFINED; return y; }\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/both_ok.cyr"
rc=$(lint both_ok.cyr)
check "ANTI-VACUOUS: unresolvable-only sibling is still LINTED (exit 0)" 0 "$rc"
check "ANTI-VACUOUS: and makes no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# The cross-file struct shape (axis 6) with a syntax error added — the same ordering
# hole one class over, since a `.field` resolution failure also precedes the grammar
# error. Guards against fixing only the `undefined variable` half.
printf 'fn total_of(p) {\n    var e: Entry = p;\n    var t = e.size;\n    var q = ;\n    return t;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/both_struct.cyr"
rc=$(lint both_struct.cyr)
check "cross-file field access + a real syntax error is REFUSED" "yes" \
    "$([ "$rc" != 0 ] && echo yes || echo no)"
check "…and the syntax error is named" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ── AXIS 9 — ⭐ THE RETURN-TYPE SITE (v6.5.19, the second half of the same P1).
#
# Axis 6 covers `.field` on a struct declared in a sibling file. The SAME resolution
# class reaches the parser by a second route — a `: T` RETURN TYPE whose struct is in a
# sibling file — and that site was still routed through `ERR_MSG`, the SYNTAX emitter.
# ERR_MSG sets `_panic`; `_sync_skip` then resyncs mid-declaration and the desynced
# parse MANUFACTURES `expected ';', got '='`, which IS in the syntax class. So lint
# condemned the file on an error the compiler invented.
#
# ⭐ FOUND BY MEASUREMENT, NOT BY READING: a sweep of every .cyr under ~/Repos found 10
# refusals, and agnosai's 3 were refusals of a repo whose `cyrius build` EXITS 0. The
# other two repos (abaco, prajna) genuinely do not build, and axis 9b keeps that
# distinction honest — this must not become "never refuse anything".
#
# Note the message `fn return type must be …` is NOT itself in `_lint_msg_is_syntax`.
# That is exactly why the bug was invisible to a reading of the predicate: the
# condemnation came from the CASCADE, not the diagnostic. Any fix that only widened or
# narrowed the message list would have missed it.
echo "axis 9 — ⭐ a fn RETURN TYPE whose struct is declared in a SIBLING file:"
# ⚠ THE `for` LOOP IN THE BODY IS LOAD-BEARING, NOT DECORATION. The cascade is what
# condemns the file, and it only happens when `_sync_skip` — resyncing to the next `;`
# after the return-type error set `_panic` — lands INSIDE a `for` header, where the
# following `i = i + 1` is then read as a fresh statement. A body of plain statements
# produces the return-type error ALONE, which is not in `_lint_msg_is_syntax` and so was
# never refused: that fixture would make this axis pass against the broken build.
# Copied from the real shape (agnosai/src/definitions/packaging.cyr:261-262).
# ⚠ 6.6.6 — `Str2` HAS ONE FIELD, AND THAT IS LOAD-BEARING. It carried two (16 B), which puts
# the fn in the rax:rdx PAIR return class — while the body `return i;` / `return 0;` hands back
# an integer. That only ever "compiled" because the pair-return path accepted ANY expression and
# silently left rdx unwritten, the defect bite 16c closed; with it closed, the premise row below
# ("compiles once the sibling struct is in scope") went RED, correctly — the FIXTURE was wrong,
# not the axis. At one field the struct is returned in rax alone, so `return <i64>;` is the
# documented "a struct as a plain value is its first word" form and the fn is well-formed. The
# cascade this axis needs is unaffected: it comes from the UNRESOLVABLE RETURN TYPE resyncing
# into the `for` header, not from the struct's width (still 2 syntax-class errors, measured).
printf 'struct Str2 { p; }\n' > "$T/w/sib_ret.cyr"
printf 'fn name_of(members): Str2 {\n    for (var i = 0; i < 4; i = i + 1) {\n        return i;\n    }\n    return 0;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_ret.cyr"
# PREMISE — standalone it does not compile, but it is WELL-FORMED: the same bytes
# compile once the sibling struct is concatenated in front.
r_rc=0
( cd "$T/w" && "$CYCC" < "$T/w/x_ret.cyr" > /dev/null 2> "$T/re" ) || r_rc=$?
check "premise: x_ret alone does not compile" "yes" "$([ "$r_rc" != 0 ] && echo yes || echo no)"
cat "$T/w/sib_ret.cyr" "$T/w/x_ret.cyr" > "$T/w/joined_ret.cyr"
jr_rc=0
( cd "$T/w" && "$CYCC" < "$T/w/joined_ret.cyr" > /dev/null 2> "$T/rj" ) || jr_rc=$?
check "premise: x_ret compiles once the sibling struct is in scope" 0 "$jr_rc"
# ⭐ The load-bearing premise: a PLAIN compile REFUSES this file, by a message lint does not
# excuse. Until 6.6.16 that was the manufactured syntax-class cascade (2 errors: the old
# `fn return type must be ...` latched `_panic` and the resync landed inside the `for`
# header). 6.6.16 (C8) names the type and clears its own latch, so the cascade is GONE —
# the second row pins that — and the refusal is `unknown type 'Str2' as a fn return type`,
# which is not in `_lint_msg_is_context` (cbt/commands/lint.cyr): without lint's --syntax-only
# arm this file would still be condemned, so the axis below is not vacuous.
check "premise: a plain compile refuses the return type BY NAME" 1 \
    "$(grep -c "unknown type 'Str2' as a fn return type" "$T/re" || true)"
check "premise: ...with no syntax-class cascade (6.6.16: the refusal no longer resyncs)" 0 \
    "$(grep -cE "^error:[^ ]*: (unexpected|expected) " "$T/re" || true)"
rc=$(lint x_ret.cyr)
check "x_ret is LINTED, not refused (exit 0)" 0 "$rc"
check "x_ret reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
check "x_ret no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ── AXIS 9b — ANTI-VACUOUS for axis 9: a return-type file WITH a real syntax error is
# still refused, so axis 9 cannot be bought by exempting anything containing `: T`.
printf 'fn name_of(members): Str2 {\n    for (var i = 0; i < 4; i = i + 1) {\n        return i;\n    }\n    var q = ;\n    return 0;\n}\nfn main() { return 0; }\nvar r = main();\n' > "$T/w/x_ret_bad.cyr"
rc=$(lint x_ret_bad.cyr)
check "ANTI-VACUOUS: sibling return type + a REAL syntax error is refused" "yes" \
    "$([ "$rc" != 0 ] && echo yes || echo no)"
check "ANTI-VACUOUS: …and the syntax error is named" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"

# ── AXIS 10 (6.6.11, O4) — ⭐ EVERY REFUSAL, not only a syntax-shaped one. These three are
# refused by `cyrius build` and linted `0 warnings`, rc 0 at 6.6.10: two #derive-stage
# refusals with no `<loc>: ` part, and a duplicate variable (no context can make it compile).
echo "axis 10 — ⭐ a file the compiler refuses for a NON-syntax reason is refused, by name:"
printf '#derive(accessors)\nenum Color { RED = 0; GREEN = 1; }\nvar x = 42;\n' > "$T/w/r_acc_enum.cyr"
printf '#derive(accessors)\nfn not_a_type(): i64 { return 1; }\nvar x = 42;\n' > "$T/w/r_derive_neither.cyr"
printf 'fn a() { var x = 1; var x = 2; return x; }\nfn main() { return a(); }\nvar r = main();\n' > "$T/w/u3.cyr"
for f in r_acc_enum r_derive_neither u3; do
    b_rc=0
    ( cd "$T/w" && timeout 300 "$CYRIUS" build "$f.cyr" "$T/w/$f.bin" > /dev/null 2>&1 ) || b_rc=$?
    check "premise: cyrius build refuses $f" "yes" "$([ "$b_rc" != 0 ] && echo yes || echo no)"
    rc=$(lint "$f.cyr")
    check "$f refused by lint (exit non-zero)" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
    check "$f: no bare '0 warnings'" 0 "$(grep -c '^0 warnings' "$T/o" || true)"
    check "$f: says lint checks did not run" 1 "$(grep -c 'does not parse or compile' "$T/e" || true)"
done
check "the accessors-on-enum diagnostic is forwarded" 1 \
    "$(lint r_acc_enum.cyr > /dev/null; grep -c 'applies to a struct; Color is an enum' "$T/e" || true)"

# ── AXIS 11 (6.6.11) — ANTI-VACUOUS for axis 10: the named CONTEXT errors still lint. Each is
# refused standalone and compiles once its context is in front (premise), and lint runs it.
# The shapes of the two in-repo files a standalone lint refuses under lint's own flags:
# lib/ganita.cyr (f64_sin without lib/math.cyr) and lib/yukti.cyr (an array sized by an enum
# constant another file declares).
echo "axis 11 — ANTI-VACUOUS: context-dependent refusals (ganita/yukti shapes) are still linted:"
printf 'fn gsin(x): i64 { return f64_sin(x); }\nvar r = gsin(0);\n' > "$T/w/c_sin.cyr"
printf 'include "lib/math.cyr"\n' > "$T/w/c_sin_ctx.cyr"
printf 'fn ybuf(): i64 {\n    var buf[YK_SZ];\n    return 0;\n}\nvar r = ybuf();\n' > "$T/w/c_enum.cyr"
printf 'enum YkSz { YK_SZ = 16; }\n' > "$T/w/c_enum_ctx.cyr"
mkdir -p "$T/w/lib" && cp "$ROOT/lib/math.cyr" "$ROOT/lib/cpuid.cyr" "$T/w/lib/"   # math includes cpuid (6.7.23)
for f in c_sin c_enum; do
    s_rc=0
    ( cd "$T/w" && "$CYCC" --allow-undef --syntax-only < "$f.cyr" > /dev/null 2> "$T/ce" ) || s_rc=$?
    check "premise: $f alone is refused under lint's flags" "yes" "$([ "$s_rc" != 0 ] && echo yes || echo no)"
    cat "$T/w/${f}_ctx.cyr" "$T/w/$f.cyr" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" --allow-undef --syntax-only < "joined_$f.cyr" > /dev/null 2> "$T/cj" ) || j_rc=$?
    check "premise: $f compiles with its context in front" 0 "$j_rc"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
    check "$f reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
done
# …but a context error does not immunise a real refusal in the same file.
printf 'fn gsin(x): i64 { return f64_sin(x); }\nfn a() { var x = 1; var x = 2; return x; }\nvar r = gsin(0);\n' > "$T/w/c_mixed.cyr"
rc=$(lint c_mixed.cyr)
check "a context error beside a real refusal is still refused" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"

# ── AXIS 12 (6.6.11, B10 review) — a compiler that FAILS after writing something that is not an
# `error:` line (a crash after a warning; an abort in its own words) is a refusal, not "could not
# tell, linting anyway" — which printed a warning, then `0 warnings`, rc 0, the fail-open shape
# axis 10 closed for error lines. Stub compilers in a private home that also holds the CLI: the
# CLI resolves the compiler beside ITSELF first.
# The empty-capture path (a failure that writes nothing) is deliberately not this axis.
echo "axis 12 — a compiler that fails with no error line (crash, own-worded abort) is a refusal:"
mkdir -p "$T/sh/bin"
cp "$CYRIUS" "$T/sh/bin/cyrius" && cp "$T/home/bin/cyrlint" "$T/sh/bin/cyrlint"
printf '#!/bin/sh\necho "warning: something" >&2\nkill -SEGV $$\n' > "$T/sh/segv"
printf '#!/bin/sh\necho "cycc: internal table full" >&2\nexit 3\n' > "$T/sh/ex3"
printf 'var x = 1;\n' > "$T/w/stubbed.cyr"
for stub in segv ex3; do
    cp "$T/sh/$stub" "$T/sh/bin/cycc" && chmod +x "$T/sh/bin/cycc" "$T/sh/bin/cyrius" "$T/sh/bin/cyrlint"
    rc=0
    ( cd "$T/w" && CYRIUS_HOME="$T/sh" timeout 300 "$T/sh/bin/cyrius" lint stubbed.cyr > "$T/o" 2> "$T/e" ) || rc=$?
    check "$stub: refused (exit non-zero)" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
    check "$stub: no bare '0 warnings'" 0 "$(grep -c '^0 warnings' "$T/o" || true)"
    check "$stub: says lint checks were NOT run" 1 "$(grep -c 'without an error line, so lint checks were NOT run' "$T/e" || true)"
    check "$stub: forwards what the compiler wrote" 1 "$(grep -cE '^(warning: something|cycc: internal table full)$' "$T/e" || true)"
done
check "segv: says the compiler did not exit normally" 1 \
    "$(cp "$T/sh/segv" "$T/sh/bin/cycc"; ( cd "$T/w" && CYRIUS_HOME="$T/sh" timeout 300 "$T/sh/bin/cyrius" lint stubbed.cyr > /dev/null 2> "$T/e" ); grep -c 'did not exit normally' "$T/e" || true)"
check "ex3: quotes the compiler's exit status" 1 \
    "$(cp "$T/sh/ex3" "$T/sh/bin/cycc"; ( cd "$T/w" && CYRIUS_HOME="$T/sh" timeout 300 "$T/sh/bin/cyrius" lint stubbed.cyr > /dev/null 2> "$T/e" ); grep -c 'the compiler exited 3' "$T/e" || true)"
# ANTI-VACUOUS: the same private home with the REAL compiler lints the same file clean.
cp "$CC" "$T/sh/bin/cycc"
rc=0
( cd "$T/w" && CYRIUS_HOME="$T/sh" timeout 300 "$T/sh/bin/cyrius" lint stubbed.cyr > "$T/o" 2> "$T/e" ) || rc=$?
check "ANTI-VACUOUS: the real compiler in the same home lints it (exit 0)" 0 "$rc"
check "ANTI-VACUOUS: …and reports 0 warnings" 1 "$(grep -c '^0 warnings' "$T/o" || true)"

# ── AXIS 13 (6.7.14) — ⭐ a CHAIN through a `*T` field whose T is declared in a SIBLING file
# (issues/archived/2026-10-08-syntax-only-chained-field-through-unresolved-pointee.md). `a.f.g` with `f: *Foo` and
# `Foo` declared in another file: the hop through `f` needs Foo's struct id, finds none and stops, and
# `--syntax-only` reported the leftover `.g` as a syntax error the file does not have — "expected '=', got
# '.'" (a store, `OP=`), "expected ';', got '.'" (a read, a method call) — so lint refused valid source.
# Each form: premise (it compiles once the sibling is in front), then `--syntax-only` exits 0 with no
# diagnostic, then lint lints it. The store row is the filed repro verbatim. ANTI-VACUOUS: a real syntax
# error after the chain (`a.f.g = ;`, `a.f.g(1;`) is still reported, and still refuses lint.
# RED on a5b7554a (the lane before the bite): every `--syntax-only` and LINTED row of so_store, so_opeq,
# so_read, so_meth, so_deep; the premise and ANTI-VACUOUS rows green. MUTATIONS (run 2026-10-16): `_fst_on`
# without its --syntax-only chain arm -> so_store, so_opeq RED; `_field_load_on` without it -> so_read,
# so_meth, so_deep RED; `_synonly_chain_call` not walking `(args)` -> so_meth, so_deep RED.
echo "axis 13 — a chain through a '*T' field whose T is in a SIBLING file passes --syntax-only and lint:"
cat > "$T/w/so_store.cyr" <<'EOF'
struct Bar { f: *Foo; n; }      # Foo is declared in another file of the project
fn main() {
    var a: Bar;
    a.f.g = 1;                  # also: a.f.g += 1;  var v = a.f.g;  a.f.g(1);
    return 0;
}
var r = main();
EOF
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    a.f.g += 1;\n    return 0;\n}\nvar r = main();\n' > "$T/w/so_opeq.cyr"
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    var v = a.f.g;\n    return v;\n}\nvar r = main();\n' > "$T/w/so_read.cyr"
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    a.f.m(1);\n    return 0;\n}\nvar r = main();\n' > "$T/w/so_meth.cyr"
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    return a.f.m(1) + a.f.g;\n}\nvar r = main();\n' > "$T/w/so_deep.cyr"
printf 'struct Foo { g; }\nimpl Foo { fn m(self, x) { return x + self.g; } }\n' > "$T/w/so_sib.cyr"
for f in so_store so_opeq so_read so_meth so_deep; do
    cat "$T/w/so_sib.cyr" "$T/w/$f.cyr" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" < "joined_$f.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
    check "premise: $f compiles once Foo is in scope" 0 "$j_rc"
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "$f passes --syntax-only (exit 0)" 0 "$s_rc"
    check "$f --syntax-only prints no diagnostic" 0 "$(grep -cE '^(error|warning)' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
done
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    a.f.g = ;\n    return 0;\n}\nvar r = main();\n' > "$T/w/so_bad1.cyr"
printf 'struct Bar { f: *Foo; n; }\nfn main() {\n    var a: Bar;\n    a.f.m(1;\n    return 0;\n}\nvar r = main();\n' > "$T/w/so_bad2.cyr"
for f in so_bad1 so_bad2; do
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "ANTI-VACUOUS: $f, a syntax error after the chain, is refused by --syntax-only" "yes" "$([ "$s_rc" != 0 ] && echo yes || echo no)"
    check "ANTI-VACUOUS: $f names it at line 4" 1 "$(grep -cE '^error:<source>:4:[0-9]+: (unexpected|expected) ' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "ANTI-VACUOUS: $f still refuses lint" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
done

# ── AXIS 14 (6.7.16) — a CALL in the chain of a receiver whose struct this file cannot see: `a.m<i64>(1)` (6.7.14's
# explicit spelling), `a.h.k(1)`, `a.h.m<i64>(1)` with `a: Foo` and Foo (with `h: *Foo`) a sibling's. The receiver has no
# struct here, and `--syntax-only` walked the rest as `.field`s: the `<` was read as less-than and the stray `>` /
# `(` reported — "expected ';', got '>'" / "got '('" — a syntax error the file does not have (6.7.16's D4 put a bounded T
# bound to a scalar on the same path: trait_bounds_checked.sh BXS). The chain walk (`_synonly_chain_call`) steps a
# method's list by its shape (`_synonly_mlist`) and parses each call's arguments. ANTI-VACUOUS: a syntax error inside
# such a call's arguments is still reported, at its token. RED on f272ffabf (the bite before): every --syntax-only and
# LINTED row of so14a-so14d, and the three position rows (the stray `<` / `(` reported, not the error inside).
# MUTATIONS (2026-10-20, a one-edit scratch copy of src/ each, installed as build/cycc): `_synonly_chain_call` without
# `_synonly_mlist` -> so14a, so14c, so14d RED (+ the so14_bad1 / so14_bad3 position rows); the `sid == 0` arm back on
# `_synonly_skip_chain` -> so14a-so14d RED (+ all three position rows).
# so14e (the genbind review fix): a NAMED argument in those calls — `a.k(x: 1)`, `a.h.k(x: 2)`, `a.m<i64>(x: 2)` — was
# "expected ')', got ':'" (each argument went straight to PCMPE); `_synonly_args` steps the `name:` label, and the
# single-name method arm (`a.k(..)`, `_field_load_on`'s `sid == 0` arm) parses its list through it. ANTI-VACUOUS:
# so14_bad4 / so14_bad5, a named argument followed by a stray token, are refused at it. MUTATIONS (2026-10-20, a
# scratch copy of src/ each, installed as build/cycc): `_synonly_args` without the label step -> RED 5: so14e's three
# --syntax-only / LINTED rows, the so14_bad4 / so14_bad5 position rows (the `:` reported); the method arm back on its own
# PCMPE loop -> RED 4: so14e's three, so14_bad5's position row.
# so14f (met beside that fix): the CHAIN on a single-name call's result — `a.r(1).g`, `a.r(2).k(3)` — was "expected ';',
# got '.'" (the arm parsed the arguments and returned; the `a.h.r(4).g` spelling already walked it): the arm is
# `_synonly_chain_call`. ANTI-VACUOUS: so14_bad6 `a.r(1).k(2 3)` is refused at the stray token. MUTATION (2026-10-20, as
# above): the arm back on `_synonly_args` -> RED 4: so14f's three, so14_bad6's position row (the `.` at 2:11 reported).
echo "axis 14 — a call in the chain of a receiver whose struct is in a SIBLING file passes --syntax-only and lint:"
printf 'struct Foo { g; h: *Foo; }\nimpl Foo { fn m<V>(self, x: V) { return x + self.g; } fn k(self, x) { return x; } fn r(self, x): Foo { var q: Foo; q.g = x; q.h = 0; return q; } }\n' > "$T/w/so14_sib.cyr"
printf 'fn f(a: Foo): i64 {\n    a.m<i64>(1);\n    return a.m<i64>(2) + a.g;\n}\nvar r = 0;\n' > "$T/w/so14a.cyr"
printf 'fn f(a: Foo): i64 {\n    a.h.k(1);\n    return a.h.k(2) + a.h.g;\n}\nvar r = 0;\n' > "$T/w/so14b.cyr"
printf 'fn f(a: Foo): i64 {\n    a.h.m<i64>(1);\n    return a.h.m<i64>(2);\n}\nvar r = 0;\n' > "$T/w/so14c.cyr"
printf 'fn f(a: Foo): i64 {\n    var v = a.m<i64>(1);\n    return v + a.h.m<Foo>(a);\n}\nvar r = 0;\n' > "$T/w/so14d.cyr"
printf 'fn f(a: Foo): i64 {\n    a.k(x: 1);\n    return a.h.k(x: 2) + a.m<i64>(x: 2) + a.h.m<i64>(x: 3) + a.m(x: 4);\n}\nvar r = 0;\n' > "$T/w/so14e.cyr"
printf 'fn f(a: Foo): i64 {\n    var x = a.r(1).g;\n    return a.r(2).k(3) + a.h.r(4).g + x;\n}\nvar r = 0;\n' > "$T/w/so14f.cyr"
for f in so14a so14b so14c so14d so14e so14f; do
    cat "$T/w/so14_sib.cyr" "$T/w/$f.cyr" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" < "joined_$f.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
    check "premise: $f compiles once Foo is in scope" 0 "$j_rc"
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "$f passes --syntax-only (exit 0)" 0 "$s_rc"
    check "$f --syntax-only prints no diagnostic" 0 "$(grep -cE '^(error|warning)' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
done
printf 'fn f(a: Foo): i64 {\n    a.m<i64>(1;\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad1.cyr"
printf 'fn f(a: Foo): i64 {\n    a.h.k(1 2);\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad2.cyr"
printf 'fn f(a: Foo): i64 {\n    a.h.m<i64>(1 2);\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad3.cyr"
printf 'fn f(a: Foo): i64 {\n    a.h.k(x: 1 2);\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad4.cyr"
printf 'fn f(a: Foo): i64 {\n    a.k(x: 1 2);\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad5.cyr"
printf 'fn f(a: Foo): i64 {\n    a.r(1).k(2 3);\n    return 0;\n}\nvar r = 0;\n' > "$T/w/so14_bad6.cyr"
for x in so14_bad1:2:15 so14_bad2:2:13 so14_bad3:2:18 so14_bad4:2:16 so14_bad5:2:14 so14_bad6:2:16; do
    f=${x%%:*}; at=${x#*:}
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "ANTI-VACUOUS: $f, a syntax error inside the call, is refused by --syntax-only" "yes" "$([ "$s_rc" != 0 ] && echo yes || echo no)"
    check "ANTI-VACUOUS: $f names it at $at, alone" "1 1" "$(grep -c '^error' "$T/se") $(grep -cE "^error:<source>:$at: expected " "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "ANTI-VACUOUS: $f still refuses lint" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
done

# ── AXIS 15 (6.7.16) — a LOCAL of a sibling module's struct: `var a: Foo;`, `var b: Box<i64>;` with Foo / Box declared
# in another file. A struct local takes no initializer; under `--syntax-only` the name answers no type, its
# annotation's refusal is silent, and the bare-declaration rule said "uninitialized variable not allowed" — not a
# context message, so lint refused the file. `_synonly_sib_local` accepts a name no type answers there. ANTI-VACUOUS:
# `var p: *Foo;` (a pointer needs its value) and `var x: i64;` keep the refusal, and still refuse lint. RED on
# 9ac212def (the bite before): every --syntax-only and LINTED row of so15a / so15b. MUTATION (2026-10-20, a scratch
# copy of src/ installed as build/cycc): `_synonly_sib_local` answering 0 -> the same rows RED.
echo "axis 15 — a local of a SIBLING file's struct type passes --syntax-only and lint:"
printf 'struct Foo { g; h: *Foo; }\nstruct Box<T> { v: T; n; }\n' > "$T/w/so15_sib.cyr"
printf 'fn f(): i64 {\n    var a: Foo;\n    a.g = 1;\n    return a.g;\n}\nvar r = f();\n' > "$T/w/so15a.cyr"
printf 'fn f(): i64 {\n    var b: Box<i64>;\n    b.n = 2;\n    var c: Box<Foo>;\n    return b.n + c.n;\n}\nvar r = f();\n' > "$T/w/so15b.cyr"
for f in so15a so15b; do
    cat "$T/w/so15_sib.cyr" "$T/w/$f.cyr" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" < "joined_$f.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
    check "premise: $f compiles once its structs are in scope" 0 "$j_rc"
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "$f passes --syntax-only (exit 0)" 0 "$s_rc"
    check "$f --syntax-only prints no diagnostic" 0 "$(grep -cE '^(error|warning)' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
done
printf 'fn f(): i64 {\n    var p: *Foo;\n    return 0;\n}\nvar r = f();\n' > "$T/w/so15_bad1.cyr"
printf 'fn f(): i64 {\n    var x: i64;\n    return 0;\n}\nvar r = f();\n' > "$T/w/so15_bad2.cyr"
for f in so15_bad1 so15_bad2; do
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "ANTI-VACUOUS: $f keeps 'uninitialized variable not allowed' under --syntax-only" "yes 1" "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error:<source>:2:[0-9]*: uninitialized variable not allowed' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "ANTI-VACUOUS: $f still refuses lint" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
done

# ── AXIS 16 (6.7.17, met in the feg review fixes) — a RANGE whose start is a field of a receiver with no struct here:
# `for y in x.a..10` (x untyped, or of a sibling file's struct). `_synonly_skip_chain` took the range's first `.` as a
# field's and said "expected identifier, got '.'" (and the loop read as one over a vector: "undefined function
# 'vec_len'"), so lint refused valid source; now a `.` another `.` follows ends the chain. ANTI-VACUOUS: so16_bad
# `x.a.;` keeps its "expected identifier". RED on the bite before (the merged tree's compiler): so16a / so16b's
# --syntax-only and LINTED rows.
echo "axis 16 — a range starting at a field of a receiver with no struct here passes --syntax-only and lint:"
printf 'struct Foo { g; }\n' > "$T/w/so16_sib.cyr"
printf 'fn f(x): i64 {\n    var s = 0;\n    for y in x.g..10 { s = s + y; }\n    return s;\n}\nvar r = f(0);\n' > "$T/w/so16a.cyr"
printf 'fn f(): i64 {\n    var a: Foo;\n    a.g = 1;\n    var s = 0;\n    for y in a.g..10 { s = s + y; }\n    return s;\n}\nvar r = f();\n' > "$T/w/so16b.cyr"
cat "$T/w/so16_sib.cyr" "$T/w/so16b.cyr" > "$T/w/joined_so16b.cyr"
j_rc=0
( cd "$T/w" && "$CYCC" < "joined_so16b.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
check "premise: so16b compiles once Foo is in scope" 0 "$j_rc"
for f in so16a so16b; do
    s_rc=0
    ( cd "$T/w" && "$CYCC" --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "$f passes --syntax-only (exit 0)" 0 "$s_rc"
    check "$f --syntax-only prints no diagnostic" 0 "$(grep -cE '^(error|warning)' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
done
printf 'fn f(x): i64 {\n    var s = x.g.;\n    return s;\n}\nvar r = f(0);\n' > "$T/w/so16_bad.cyr"
s_rc=0
( cd "$T/w" && "$CYCC" --syntax-only < "so16_bad.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
check "ANTI-VACUOUS: so16_bad keeps 'expected identifier' under --syntax-only" "yes 1" "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error:<source>:2:[0-9]*: expected identifier' "$T/se" || true)"

# ── AXIS 17 (6.7.20, issues/archived/2026-12-06-lint-refuses-impl-of-a-sibling-module-trait.md) — a TRAIT a sibling module
# declares. yantra's layout: `trait Transport` in src/main.cyr, an `impl Transport for ..` in each protocol module,
# the modules concatenated by `[lib] modules`, each linted alone. Lint refused the impl module — "impl of undeclared
# trait 'Transport' for 'YantraCdp'" — and a bound naming the trait ("unknown trait 'Transport' in the bound on type
# parameter 'T'": a fn's, a struct's, a trait member's); and the trait's own module when it calls a bounded generic
# with a type whose impl a sibling holds ("generic 'tp_use': its type argument does not implement trait"). Each is
# now in the context set (`_lint_msg_is_context`), as the sibling struct's are (axis 6). The bounded generic called
# with a scalar (`b_sum(k, 1)`, `b_sum<i64>(4, 1)`) also needed the compiler's cascade fix (trait_bounds_checked.sh
# BU: the stub's "has no i64 instance" after the unknown bound). Rows: the filed repro verbatim (both halves); the
# premise (the two modules joined compile and run: 40; each alone is refused under lint's flags, by the messages
# named and nothing else); both modules lint; ANTI-VACUOUS: either module with a real syntax error is still refused.
# MUTANTS (2026-12-12, installed as build/cyrius / build/cycc): the CLI before the context entries (cbt/ at 94fc7becc)
# -> RED 8: impl_only's two rows, both modules' three LINTED rows each; the compiler before 94fc7becc (the bound's
# cascade) -> RED 4: b.cyr's premise (6 lines: the stub's) and its three LINTED rows.
echo "axis 17 — an impl of, a bound naming, a trait a SIBLING module declares (and its type argument's sibling impl) lints:"
mkdir -p "$T/trl/src"
printf 'impl Tr for P {\n    fn v(self): i64 { return 1; }\n}\n' > "$T/trl/impl_only.cyr"
printf 'trait Tr { fn v(self): i64; }\nimpl Tr for P {\n    fn v(self): i64 { return 1; }\n}\n' > "$T/trl/both.cyr"
cat > "$T/trl/src/a.cyr" <<'EOF'
# the trait's module (yantra's src/main.cyr shape): the trait, a struct, a bounded generic
trait Transport {
    fn send(self, n): i64;
    fn twice(self, n): i64 { return self.send(n) * 2; }
}
struct Cdp { fd; }
fn tp_use<T: Transport>(t: *T, n): i64 { return t.send(n); }
fn a_use(c: *Cdp): i64 { return tp_use<Cdp>(c, 1) + tp_use(c, 2); }
EOF
cat > "$T/trl/src/b.cyr" <<'EOF'
# an impl module (yantra's src/protocol/cdp.cyr shape): impls of the sibling's trait, and bounds naming it
impl Transport for Cdp {
    fn send(self, n): i64 { return self.fd + n; }
}
impl Transport for i64 {
    fn send(self, n): i64 { return self + n; }
}
fn b_sum<T: Transport>(t: T, n): i64 { return t.send(n) + t.twice(n); }
fn b_call(): i64 { var k: i64 = 3; return b_sum(k, 1) + b_sum<i64>(4, 1); }
struct Held<T: Transport> { v: T; n; }
trait Wire { fn w<V: Transport>(self, v: V): i64; }
EOF
printf '[package]\nname = "trl"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/a.cyr", "src/b.cyr"]\n' > "$T/trl/cyrius.cyml"
trl_lint() {  # <file relative to $T/trl> -> $T/o, $T/e; echoes rc
    rc=0
    ( cd "$T/trl" && timeout 300 "$CYRIUS" lint "$1" > "$T/o" 2> "$T/e" ) || rc=$?
    echo "$rc"
}
rc=$(trl_lint impl_only.cyr)
check "the filed repro: impl_only.cyr is LINTED (exit 0)" 0 "$rc"
check "the filed repro: impl_only.cyr no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"
rc=$(trl_lint both.cyr)
check "the filed repro: both.cyr still lints (exit 0, 0 warnings)" "0 1" "$rc $(grep -c '^0 warnings' "$T/o" || true)"
{ cat "$T/trl/src/a.cyr" "$T/trl/src/b.cyr"; printf 'fn main(): i64 { var c = Cdp { 5 }; return a_use(&c) + b_call(); }\nsyscall(60, main());\n'; } > "$T/trl/joined.cyr"
j_rc=0
"$CYCC" < "$T/trl/joined.cyr" > "$T/trl/joined.bin" 2> "$T/trl/je" || j_rc=$?
j_ex=x
if [ "$j_rc" = 0 ]; then chmod +x "$T/trl/joined.bin"; j_ex=0; "$T/trl/joined.bin" || j_ex=$?; fi
check "premise: the two modules joined compile and run (13 + 27)" "0 40" "$j_rc $j_ex"
s_rc=0
"$CYCC" --allow-undef --syntax-only < "$T/trl/src/a.cyr" > /dev/null 2> "$T/trl/se" || s_rc=$?
check "premise: a.cyr alone is refused under lint's flags — its type argument's impl is b.cyr's, nothing else" "yes 1 1" \
    "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error' "$T/trl/se") $(grep -c "^error:<source>:8:33: generic 'tp_use': its type argument does not implement trait 'Transport'" "$T/trl/se" || true)"
s_rc=0
"$CYCC" --allow-undef --syntax-only < "$T/trl/src/b.cyr" > /dev/null 2> "$T/trl/se" || s_rc=$?
check "premise: b.cyr alone is refused under lint's flags — two impls, three bounds (a fn's, a struct's, a member's), nothing else" "yes 5 2 3" \
    "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error' "$T/trl/se") $(grep -c "impl of undeclared trait 'Transport' for '" "$T/trl/se" || true) $(grep -c "unknown trait 'Transport' in the bound on type parameter '" "$T/trl/se" || true)"
for f in a b; do
    rc=$(trl_lint "src/$f.cyr")
    check "src/$f.cyr is LINTED, not refused (exit 0)" 0 "$rc"
    check "src/$f.cyr reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
    check "src/$f.cyr no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"
    { cat "$T/trl/src/$f.cyr"; printf 'fn broken_%s(): i64 { var x = ; return 0; }\n' "$f"; } > "$T/trl/src/${f}_bad.cyr"
    rc=$(trl_lint "src/${f}_bad.cyr")
    check "ANTI-VACUOUS: src/$f.cyr with a real syntax error is still refused, naming it" "yes 1" \
        "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "unexpected ';'" "$T/e" || true)"
done
# A refused bound's method call is a TRAIT use, not a stand-down of the generic's other refusals (the 6.7.20 review): a
# `.field` of T beside the sibling trait's call, the generic called with a scalar, is the build's own stub refusal —
# refused joined, so refused alone — and a grammar error in the scalar call's own statement is reported. MUTANT
# (2026-12-12): the compiler at 94fc7becc..8ff6d8b11 (`_refuse_gen_stub` stood down, `_panic` set silently) -> RED both.
printf 'fn c_get<T: Transport>(t: T, n): i64 { return t.fd + t.send(n); }\nfn c_call(): i64 { return c_get(5, 1); }\n' > "$T/trl/src/c_fld.cyr"
j_rc=0
cat "$T/trl/src/a.cyr" "$T/trl/src/b.cyr" "$T/trl/src/c_fld.cyr" | "$CYCC" > /dev/null 2> "$T/trl/je" || j_rc=$?
check "premise: c_fld.cyr joined to a.cyr + b.cyr is refused, by the stub" "yes 1" \
    "$([ "$j_rc" != 0 ] && echo yes || echo no) $(grep -c "generic 'c_get' has no i64 (or other scalar) instance" "$T/trl/je" || true)"
rc=$(trl_lint src/c_fld.cyr)
check "ANTI-VACUOUS: c_fld.cyr (a .field of T beside the sibling trait's call, called with a scalar) is refused" "yes 1" \
    "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "generic 'c_get' has no i64 (or other scalar) instance" "$T/e" || true)"
printf 'fn c_snd<T: Transport>(t: T, n): i64 { return t.send(n); }\nfn c_call(): i64 { var a = c_snd(5, 1) + 1 2; return a; }\n' > "$T/trl/src/c_gram.cyr"
rc=$(trl_lint src/c_gram.cyr)
check "ANTI-VACUOUS: c_gram.cyr (a grammar error in the scalar call's statement) is refused, naming it" "yes 1" \
    "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "expected ';', got number 2" "$T/e" || true)"

# ── AXIS 18 (6.7.20, issues/archived/2026-11-15-lint-refuses-a-capturing-closure-the-build-accepts.md) — the stdlib the MANIFEST
# supplies. `cyrius build` prepends the manifest's stdlib; lint's lone compile does not (one file, `_skip_deps`), so a
# missing stdlib fn is no refusal there — but a capturing closure's "a capturing closure needs include "lib/alloc.cyr"
# for its heap env" was one, as were an async fn's (`lib/alloc.cyr`) and `await`'s (`lib/async.cyr`, two wordings):
# a library module that builds clean had to include them itself to lint. The compiler's whole "needs include" class
# is a context entry now, beside "requires include". Rows: the filed repro verbatim (premise: with lib/alloc.cyr in
# front it compiles and runs 0; alone under lint's flags it is refused by exactly that message; lint lints it); an
# async fn awaiting another, awaited in a plain fn, under CYRIUS_ASYNC=1 (premise: with its includes it runs 6; alone,
# only "needs include" lines, all three wordings; lint lints it); ANTI-VACUOUS: the closure beside a real syntax error,
# before it and after it, is still refused. MUTANT (2026-12-12, installed as build/cyrius): the CLI before the entry
# (cbt/ at 26fff58ce) -> RED 6: both files' three LINTED rows.
echo "axis 18 — a capturing closure / async fn / await whose stdlib include the manifest supplies lints:"
mkdir -p "$T/w18"
cp "$ROOT/docs/development/issues/repros/2026-11-15-lint-refuses-a-capturing-closure-the-build-accepts.cyr" "$T/w18/n_cl.cyr"
cat > "$T/w18/n_as.cyr" <<'EOF'
async fn five(): i64 { return 5; }
async fn six(): i64 {
    var a = await five();
    return a + 1;
}
fn main(): i64 {
    var f = six();
    var s = await f;                    # six runs to its own await (a coroutine answers 0 there)
    return s + await f;                 # resumed: five() forced, 5 + 1
}
alloc_init();
var r = main();
sys_exit_group(r);
EOF
lint18() {  # <file relative to $T/w18> [env assignment] -> $T/o, $T/e; echoes rc
    rc=0
    ( cd "$T/w18" && env $2 timeout 300 "$CYRIUS" lint "$1" > "$T/o" 2> "$T/e" ) || rc=$?
    echo "$rc"
}
pre18() {  # <name> <includes, one per line> <env> <want exit> <errors alone> <of them "needs include"> <what>
    { printf '%b' "$2"; cat "$T/w18/$1.cyr"; } > "$T/w18/joined_$1.cyr"
    j_rc=0
    ( cd "$ROOT" && env $3 "$CYCC" < "$T/w18/joined_$1.cyr" > "$T/w18/$1.bin" 2> "$T/w18/je" ) || j_rc=$?
    j_ex=x
    if [ "$j_rc" = 0 ]; then chmod +x "$T/w18/$1.bin"; j_ex=0; "$T/w18/$1.bin" || j_ex=$?; fi
    check "premise: $7 with its includes in front compiles and runs" "0 $4" "$j_rc $j_ex"
    s_rc=0
    ( cd "$T/w18" && env $3 "$CYCC" --allow-undef --syntax-only < "$1.cyr" > /dev/null 2> "$T/w18/se" ) || s_rc=$?
    check "premise: $7 alone is refused under lint's flags, by 'needs include' lines alone" "yes $5 $6" \
        "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error' "$T/w18/se") $(grep -c '^error:[^ ]*: [a-z ]* needs include "lib/[a-z]*\.cyr"' "$T/w18/se" || true)"
}
pre18 n_cl 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\n' "" 0 1 1 "the filed repro"
check "premise: the filed repro's line is the closure's" 1 \
    "$(grep -c '^error:<source>:20:34: a capturing closure needs include "lib/alloc.cyr" for its heap env' "$T/w18/se" || true)"
pre18 n_as 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/async.cyr"\n' CYRIUS_ASYNC=1 6 5 5 "async fns and awaits"
check "premise: …in all three wordings (two async fns', main's two awaits', six's await's)" "2 2 1" \
    "$(grep -c 'an async fn needs include "lib/alloc.cyr"' "$T/w18/se" || true) $(grep -c 'await needs include "lib/async.cyr" for future_force$' "$T/w18/se" || true) $(grep -c 'await needs include "lib/async.cyr" for future_force and future_pending' "$T/w18/se" || true)"
for x in n_cl: n_as:CYRIUS_ASYNC=1; do
    f=${x%%:*}; ev=${x#*:}
    rc=$(lint18 "$f.cyr" "$ev")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
    check "$f reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
    check "$f no parse-failure claim" 0 "$(grep -c 'does not parse or compile' "$T/e" || true)"
done
printf 'fn apply(f, x) { return fncall1(f, x); }\nfn c1(): i64 {\n    var k = 3;\n    var g = |x| { return k * x; };\n    return apply(g, 5);\n}\nfn bad(): i64 { var a = ; return 0; }\nvar r = c1();\n' > "$T/w18/n_bad1.cyr"
printf 'fn bad(): i64 { var a = ; return 0; }\nfn apply(f, x) { return fncall1(f, x); }\nfn c1(): i64 {\n    var k = 3;\n    var g = |x| { return k * x; };\n    return apply(g, 5);\n}\nvar r = c1();\n' > "$T/w18/n_bad2.cyr"
for f in n_bad1 n_bad2; do
    rc=$(lint18 "$f.cyr" "")
    check "ANTI-VACUOUS: $f, the closure beside a real syntax error, is still refused, naming it" "yes 1" \
        "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "unexpected ';'" "$T/e" || true)"
done

# ── AXIS 19 (6.7.20, met in the axis-17 fix) — a TYPE ARGUMENT naming a SIBLING module's struct. (a) A sibling module's
# generic called with one — `f6<Sq>(p)`, `h2<Sq, Pt>(p, q)` with f6, h2, Sq and Pt all declared in another file —
# was "expected ';', got '>'" (the list read as comparisons, its names nothing here: `_ugc_open`), a syntax error the
# file does not have. Rows: premise (joined with the sibling it compiles), --syntax-only exits 0 with no diagnostic,
# lint lints it; ANTI-VACUOUS: a grammar error inside such a call's arguments is reported at its token and refuses
# lint (the call was stepped unparsed: `nofn<i64>(p 2)` linted clean). MUTANT (2026-12-12, installed as build/cycc):
# the compiler before (35ad1a078) -> RED 5: tg1's and tg2's --syntax-only and LINTED rows, tg_bad's position row (the
# `>` reported, not the argument's error).
# tg4 (the 6.7.20 review) the same call in an else, loop, bare, match-arm, defer and closure block. MUTANT (2026-12-13,
# installed as build/cycc): the compiler at 1a1290541 (`_ugc_block` heads `)` / a fn header only) -> RED 2: tg4's
# --syntax-only and LINTED rows.
echo "axis 19 — a type argument naming a SIBLING file's struct passes --syntax-only and lint:"
printf 'struct Sq { s; }\nstruct Pt { x; y; }\nfn f6<T>(x: *T): i64 { return 1; }\nfn h2<T, U>(x: *T, y: *U): i64 { return 2; }\n' > "$T/w/tg_sib.cyr"
printf 'fn a(p: *Sq, q: *Pt): i64 {\n    var v = f6<Sq>(p);\n    h2<Sq, Pt>(p, q);\n    return v + h2<Sq, Pt>(p, q);\n}\n' > "$T/w/tg1.cyr"
printf 'fn a(p: *Sq): i64 {\n    if (p != 0) { return f6<Sq>(p); }\n    return f6<i64>(0);\n}\n' > "$T/w/tg2.cyr"
# tg4 (the 6.7.20 review): `h2<Sq, Pt>(p, q);` in every other statement block — else, loop, bare, match arm, defer,
# closure — was still "expected '=', got '<'" (`_ugc_block` knew a `)` and a fn header only)
cat > "$T/w/tg4.cyr" <<'EOF'
fn a4(p: *Sq, q: *Pt): i64 {
    var n = 0;
    if (p == 0) { n = 1; } else { h2<Sq, Pt>(p, q); }
    loop { h2<Sq, Pt>(p, q); break; }
    { h2<Sq, Pt>(p, q); }
    match n { 1 => { h2<Sq, Pt>(p, q); } _ => { n = 2; } }
    defer { h2<Sq, Pt>(p, q); }
    var c = |x| { h2<Sq, Pt>(x, x); return 0; };
    return n;
}
EOF
for f in tg1 tg2 tg4; do
    cat "$T/w/tg_sib.cyr" "$T/w/$f.cyr" > "$T/w/joined_$f.cyr"
    j_rc=0
    ( cd "$T/w" && "$CYCC" < "joined_$f.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
    check "premise: $f compiles once its sibling is in front" 0 "$j_rc"
    s_rc=0
    ( cd "$T/w" && "$CYCC" --allow-undef --syntax-only < "$f.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
    check "$f passes --syntax-only (exit 0, no diagnostic)" "0 0" "$s_rc $(grep -cE '^(error|warning)' "$T/se" || true)"
    rc=$(lint "$f.cyr")
    check "$f is LINTED, not refused (exit 0)" 0 "$rc"
done
# 6.7.23 — and a sibling's struct as the payload of an inline enum's variant, `enum E: union { V(Sq); }`
printf 'enum TgE: union {\n    TgV(Sq);\n    TgP(*Sq);\n    TgN();\n}\n\nfn a(s: Sq): i64 {\n    var e: TgE = TgV(s);\n    return e.tag + sizeof(TgE);\n}\n' > "$T/w/tg5.cyr"
cat "$T/w/tg_sib.cyr" "$T/w/tg5.cyr" > "$T/w/joined_tg5.cyr"
j_rc=0
( cd "$T/w" && "$CYCC" < "joined_tg5.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
check "premise: tg5 compiles once its sibling is in front" 0 "$j_rc"
rc=$(lint tg5.cyr)
check "tg5, a sibling's struct as a variant's payload, is LINTED, not refused (exit 0)" 0 "$rc"
printf 'fn a(p: *Sq): i64 {\n    return f6<Sq>(p 2);\n}\n' > "$T/w/tg_bad.cyr"
s_rc=0
( cd "$T/w" && "$CYCC" --allow-undef --syntax-only < "tg_bad.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
check "ANTI-VACUOUS: tg_bad, a grammar error in the call's arguments, is reported at it, alone" "yes 1 1" \
    "$([ "$s_rc" != 0 ] && echo yes || echo no) $(grep -c '^error' "$T/se") $(grep -c "^error:<source>:2:21: expected ')'" "$T/se" || true)"
rc=$(lint tg_bad.cyr)
check "ANTI-VACUOUS: tg_bad still refuses lint" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
# (b) The generic HERE, the struct a sibling's: `f6<Sq>(p)`, `var c: Bx<Sq>;`, a parameter's / a return's / a field's
# `Bx<Sq>`, `Bx<Bx<Sq>>`, `Vec<Bx<Sq>>`, `sizeof(Bx<Sq>)`, `q.m<Sq>(p)`, a literal `Bx<Sq> { .. }` — each "unknown type
# 'Sq' as a type argument (..)", not in the context set though its `for struct field` twin is (axis 6's class). Now
# it is. Rows: premise (joined it compiles; alone, only that line, once per position), lint lints it; ANTI-VACUOUS:
# an ENUM as a type argument (`f6<Color>(p)`, "'Color' is an enum, not a type argument") and the fixture with a real
# syntax error are still refused. MUTANT (2026-12-12, installed as build/cyrius): the CLI before (cbt/ at b80a35d26) ->
# RED 1: tg3's LINTED row.
printf 'struct Sq { s; }\n' > "$T/w/tg3_sib.cyr"
cat > "$T/w/tg3.cyr" <<'EOF'
struct Bx<T> { v: T; n; }
struct Pp { k; }
impl Pp { fn m<V>(self, x: *V): i64 { return 2; } }
struct W { b: Bx<Sq>; k; }
fn f6<T>(x: *T): i64 { return 1; }
fn a(p: *Sq, q: *Pp, b: *Bx<Sq>): *Bx<Sq> {
    var c: Bx<Sq>;
    var d: Bx<Bx<Sq>>;
    var w: Vec<Bx<Sq>> = 0;
    var e = f6<Sq>(p) + sizeof(Bx<Sq>) + q.m<Sq>(p) + c.n + d.n;
    return b;
}
fn a2(b: Bx<Sq>): i64 { var l = Bx<Sq> { 0, 1 }; return b.n + l.n; }
EOF
cat "$T/w/tg3_sib.cyr" "$T/w/tg3.cyr" > "$T/w/joined_tg3.cyr"
j_rc=0
( cd "$T/w" && "$CYCC" < "joined_tg3.cyr" > /dev/null 2> "$T/sj" ) || j_rc=$?
check "premise: tg3 compiles once Sq is in front" 0 "$j_rc"
s_rc=0
( cd "$T/w" && "$CYCC" --allow-undef --syntax-only < "tg3.cyr" > /dev/null 2> "$T/se" ) || s_rc=$?
tg3_n=$(grep -c '^error' "$T/se" || true)
tg3_m=$(grep -c "^error:<source>:[0-9]*:[0-9]*: unknown type 'Sq' as a type argument (" "$T/se" || true)
check "premise: tg3 alone is refused under lint's flags, by \"unknown type 'Sq' as a type argument\" alone (8 lines: a statement's first)" "yes 8 8" \
    "$([ "$s_rc" != 0 ] && echo yes || echo no) $tg3_n $tg3_m"
rc=$(lint tg3.cyr)
check "tg3 is LINTED, not refused (exit 0)" 0 "$rc"
printf 'enum Color { R, G }\nfn f6<T>(x: *T): i64 { return 1; }\nfn a(p: *Sq): i64 { return f6<Color>(p); }\n' > "$T/w/tg3_enum.cyr"
rc=$(lint tg3_enum.cyr)
check "ANTI-VACUOUS: an enum as a type argument is still refused, by name" "yes 1" \
    "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "'Color' is an enum, not a type argument" "$T/e" || true)"
{ cat "$T/w/tg3.cyr"; printf 'fn broken(): i64 { var x = ; return 0; }\n'; } > "$T/w/tg3_bad.cyr"
rc=$(lint tg3_bad.cyr)
check "ANTI-VACUOUS: tg3 with a real syntax error is still refused, naming it" "yes 1" \
    "$([ "$rc" != 0 ] && echo yes || echo no) $(grep -c "unexpected ';'" "$T/e" || true)"

# ── AXIS 20 (6.7.23) — a `#derive` whose type holds a SIBLING file's derived struct: an array of it, an inline enum's
# payload, a matrix's block. The preprocessor refused a type it had not seen derived, before the parser read a line, so lint
# said the file does not compile where the project builds. Premise: each compiles with the struct's file in front, and a
# plain compile of it alone still refuses the type by name. A type that can have no codec in any file is refused here
# too, and a real error behind the derive is found.
echo "axis 20 — a derive over a SIBLING file's derived struct passes --syntax-only and lint:"
printf '#derive(Serialize)\nstruct Pt { x: f64; }\n#derive(Serialize)\nstruct Vec { x: f64; y: f64; }\n' > "$T/w/d_ctx.cyr"
dlint() {   # <name> <the derive and its type> <what a plain compile of it alone says>
    printf '%b\nvar r = 0;\n' "$2" > "$T/w/$1.cyr"
    d_rc=0; ( cd "$T/w" && "$CYCC" --allow-undef < "$1.cyr" > /dev/null 2> "$T/cd" ) || d_rc=$?
    check "premise: $1 alone is refused by a plain compile, by name" "1 1" "$d_rc $(grep -c "$3" "$T/cd" || true)"
    cat "$T/w/d_ctx.cyr" "$T/w/$1.cyr" > "$T/w/joined_$1.cyr"
    d_rc=0; ( cd "$T/w" && "$CYCC" --allow-undef < "joined_$1.cyr" > /dev/null 2> "$T/cd" ) || d_rc=$?
    check "premise: $1 compiles with its struct's file in front" 0 "$d_rc"
    rc=$(lint "$1.cyr")
    check "$1 is LINTED, not refused (exit 0)" 0 "$rc"
    check "$1 reports a warning count" 1 "$(grep -c 'warnings' "$T/o" || true)"
}
dlint d_arr '#derive(Serialize)\nstruct Sq { two: Pt[2]; }' "'two' is an array of another type"
dlint d_union '#derive(Serialize)\nenum Sh: union { Ci(f64); Po(Pt); }' "variant 'Po' of Sh carries Pt"
dlint d_matrix '#derive(Serialize, matrix = g(r, c))\nstruct Gr { g: *Pt; r; c; }' "'g' of Gr holds no block"
# `Vec` is a name a project may give a struct of its own (a math vector) and derive: lint cannot call it codec-less.
dlint d_vec '#derive(Serialize)\nstruct Sv { two: Vec[2]; }' "'two' is an array of another type"
dlint d_vpay '#derive(Serialize)\nenum Sh: union { Ci(f64); Po(Vec); }' "variant 'Po' of Sh carries Vec"
for d_t in 'struct Sq { two: Str[2]; }' 'enum Sh: union { Ci(f64); Po(u128); }'; do
    printf '#derive(Serialize)\n%s\nvar r = 0;\n' "$d_t" > "$T/w/d_never.cyr"
    rc=$(lint d_never.cyr)
    check "{ $d_t } has no codec in any file: refused" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"
done
printf '#derive(Serialize)\nenum Sh: union { Ci(f64); Po(Pt); }\nfn a() { var q = ; return q; }\nvar r = 0;\n' > "$T/w/d_broken.cyr"
rc=$(lint d_broken.cyr)
check "ANTI-VACUOUS: a syntax error behind such a derive is refused" "yes" "$([ "$rc" != 0 ] && echo yes || echo no)"

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: lint-reports-unparseable — lint tells the truth about parsing AND still lints"
    exit 0
fi
echo "FAIL: lint-reports-unparseable — $fails assertion(s) failed"
exit 1
