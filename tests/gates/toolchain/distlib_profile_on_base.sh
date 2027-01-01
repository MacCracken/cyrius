#!/bin/sh
# distlib_profile_on_base.sh — 6.8.0 (a9; kana's filing,
# docs/development/issues/archived/2026-12-20-distlib-checks-a-profile-without-its-base-bundle-from-kana.md). A
# `[lib.P]` profile that stands on its package's base bundle — a consumer lists `dist/<pkg>.cyr` before
# `dist/<pkg>-P.cyr` — passes `distlib --all`, and its sidecar names only the leaves it adds.
#
# THE DEFECT. Since 6.6.19 (E3) a profile's bundle is checked ALONE. A profile whose modules use a type, a
# constant or a fn of the package's own [lib] modules cannot parse alone (an unknown type and an undefined
# variable stop the parse before --allow-undef can help), so `distlib --all` ended `the generated bundle does not
# compile ... a REAL defect in the bundle` at exit 1, for bundles a consumer compiles — kana's `parallel`, `ai`
# and `bridge`. A qualified `Err.E_BAD` of the base's enum stops the alone compile naming no symbol at all, so
# there the sidecar verify ended it first (`... and no symbol is missing — sidecar NOT written`). The sidecar
# verify read the profile alone too, so its sidecar could not be the profile's own.
# THE RULE (a9). A profile that compiles alone is checked as before (verdict, bundle, sidecar, output) — save a
# call of an `[embed]` accessor its base bundle carries, noted rather than refused (a10; the guide's *A profile on its
# base bundle*).
# One whose verify or self-check fails alone is checked again behind the base bundle, its sidecar naming only the
# leaves it adds; it passes when it compiles there, with one line saying so. If it compiles neither way, the alone
# check's bundle, sidecar, words and exit stand. E3 stays: with `[build] modules` declared the base bundle is made
# of them, and no profile borrows a [build] module's names.
#
# ROWS (a throwaway CYRIUS_HOME with this tree's CLI, compilers and lib — also as versions/6.7.24/lib,
# the slot the filed manifest pins — HOME pointed away, CYRIUS_RESOLVED=1). Before the fix R1, R1b, R5, R6, R7
# and R8 are RED; R2, R2b, R2c, R3, R4, R8b and R9 are green before it (regression rows: what must not move).
# Before a10 (the dist review's find, below) R11, R11b, R11c and R11d are RED; R7's added line is green before it;
# R12 is RED before the --check naming fix.
#   R1   the filed repro VERBATIM (its cyrius.cyml, src/core.cyr, src/extra.cyr; a src/main.cyr including both):
#        `distlib --all` exits 0 and says the profile was checked behind dist/baseprof.cyr; its sidecar names
#        no leaf dist/baseprof.deps names; `distlib --check` then reads both bundles current; the producer's
#        build and a consumer of the two bundles both print 5
#   R1b  a base with a leaf (vec) and a profile that includes it too and adds one (string): the profile's
#        sidecar and requires block name string alone; a consumer of the two bundles runs; `distlib --check`
#        then reads the profiles current, checked behind the COMMITTED base (alone, their sidecars differ)
#   R2   a name neither the profile nor the base defines: exit 1, the 6.7.24 CLI's words (below), no line
#        about the base bundle
#   R2b  a profile on the base with a syntax error: the 6.7.24 CLI's words — the second check's own messages
#        (its verify's "no symbol is missing — sidecar NOT written") are not said
#   R2c  R2 on a base with a leaf (bp2's vec): `distlib bad` gives the 6.7.24 CLI's words, bundle and sidecar —
#        the alone requires block (vec string) put back, equal to the sidecar, not the base-bundle check's (string)
#   R3   two STANDALONE profiles (one calling a consumer hook, so its verify leaves a name undefined): bundle,
#        sidecar and output byte-identical to the 6.7.24 CLI's (`~/.cyrius/versions/6.7.24/bin/cyrius distlib`
#        on this fixture with this home's lib and compilers, 2026-12-20, below)
#   R4   E3: a name only a [build] module defines still fails ("does not compile"), with and without [lib]
#        modules beside it
#   R5   `cyrius distlib extra` alone on the repro: behind the base bundle on disk, and — dist/ removed — behind
#        the one it builds first, each said
#   R6   an on-disk base bundle without its requires block: its sidecar's leaves are still in the check's unit
#        (no `vec_new` / `vec_len` left undefined)
#   R7   [embed]: a profile on the base's type calling the accessor of the embed the base carries passes, with no
#        word of the alone check's names (Pair, D_len); one calling an embed neither carries is refused naming it,
#        as 6.6.19 refuses it
#   R8   a profile whose alone VERIFY fails naming no symbol (the base's `Err.E_BAD`): `distlib --all` passes
#        behind the base, the alone verify's words unsaid; `--check` reads it current; a consumer exits 5
#   R8b  the same with a syntax error, so it fails behind the base too: the 6.7.24 CLI's words and bundle, exit 1,
#        no sidecar
#   R9   `distlib --all` whose base bundle was written and then refused (an [embed] accessor its [lib] does not
#        list) checks no profile behind it: the profile on its Pair fails alone, in the 6.7.24 CLI's words
#   R9b  `distlib extra` behind that refused base on disk: the base's D_len() call is not blamed on the profile
#   R10  a base calling a consumer hook: behind it, the profile's unowned warning names only its own hook
#   R11  (a10; the dist review's find, 2026-12-20, staged as "distlib: a profile calling only its base's embed is
#        refused") its repro VERBATIM — `[lib] embed = ["D"]`, a profile calling only D_len(), compiling alone:
#        `distlib --all` exits 0 with one note naming dist/em.cyr as the carrier (it was refused, "add it there",
#        and the advice carried the bytes twice); its bundle has no [embed] section, its sidecar is the alone
#        check's; `--check` reads both current; a consumer of both builds with no `duplicate fn` and exits 4;
#        `distlib extra` with no dist/ the same
#   R11b every spelling and mix: D(), D_len(), F_len() of two carried embeds in one note, the base fn beside them
#        still warned unowned (6.7.24's warning); an accessor neither carries refused in the 6.7.24 CLI's words
#        (regression row); a profile mixing both refused for the uncarried one alone; `[lib.P] embed` listing it
#        too unchanged — output and bundle bytes the 6.7.24 CLI's (regression row); no note carried over to
#        the next profile of the run; a consumer of the base and the profile exits 105
#   R11c a base bundle made of [build] modules carries `[lib] embed` too: its profile's call is noted
#   R11d `[lib] embed = "D"`, a NAME rather than a list: the same
#   R12  (met while writing R11) `distlib --check` names the committed bundle in its verdicts — the [embed]
#        refusal, the unowned warning, the agnos-only warning, a profile's and a base's sidecar line, a verify
#        failure — never the dist/.check- temp it regenerates into and deletes
#   R12b (the dist review of R12) a file operation on that temp still names the temp, the file it failed on: the
#        verify's own read of dist/.check-<b>.cyr is said as `cannot create` / `cannot read the bundle back` are,
#        not through _distlib_verify_fail's mapping. No run makes that read fail on demand (distlib writes the temp
#        and renames it into place; a second run deleting it is a race), so the row reads its call site
#
#   R13  6.8.9 (mabda's `[lib.blocks]`, 2026-12-31): the package is a folded stdlib, so lib/<pkg>.cyr of the snapshot is its own last
#        release. A profile that leaves one of the package's names open had that fold for the name's declarer: the sidecar named
#        the whole package, or, where a const is in both, the verify ended `.. does not compile (above), and no symbol is missing`.
#        The open name is said, with the way out, as one that no leaf defines; the sidecar does not name the fold; --all, --check
#   R13b nor is the fold of another profile of the package (`lib/<pkg>-<its profile>.cyr`) a leaf, here of the base bundle
#   R13c what stays a leaf: another package's fold of a longer name (box-tools beside box), and a stdlib file, no fold, that the
#        package is named like
#
# MUTATION (programs/dev/mutate.cyr runs these): the base-bundle retry dropped; the profile's sidecar keeping the
# base's leaves; the retry applied to a profile that compiles alone; a [build] modules base lent to a profile;
# the base's leaves left out of the unit; the embed refusal judged on the alone check's names; the dropped check's
# words said; no retry after an alone verify that names no symbol (the trigger, and the flag the verify sets);
# the alone verify's words unsaid when its check stands, and said when the base-bundle check stands; --check
# blind to the committed base bundle; the alone bundle not put back after a failed base-bundle check; a base
# bundle that failed this run lent to its profiles; the base's own undefined names left to the profile (the cut
# dropped, or keeping every name); a10: the base's `[lib] embed` unread, every accessor taken as carried, a
# carried accessor left in the unowned warning, the carrier note unsaid or always singular, a [build]-modules
# base read as carrying nothing; R12: each --check verdict naming the temp again; R12b: the verify's read failure
# of the temp mapped to the committed bundle.
# mutant: retry_dropped cbt/commands/distlib/distlib.cyr _distlib_profile_retry "var base = _distlib_profile_base(pkg_name);" => "var base = 0;" -> "R1: distlib --all on the filed repro"
# mutant: base_leaves_kept cbt/commands/distlib/distlib.cyr _distlib_profile_retry "if (_distlib_vec_has(bl, sd) == 0) { vec_push(own, sd); }" => "vec_push(own, sd);" -> "R1b: dist/bp2-extra.deps"
# mutant: retry_standalone cbt/commands/distlib/distlib.cyr _distlib_profile_on_base "if (r0 != 1) { return 0; }" => "if (r0 > 1) { return 0; }" -> "R3: distlib solo"
# mutant: build_modules_lent cbt/commands/distlib/distlib.cyr _distlib_profile_base "if (_mf_strs(\"build\", \"modules\") != 0) { return 0; }" => "" -> "R4: a name only a [build] module defines"
# mutant: base_leaves_unit cbt/commands/distlib/verify.cyr _distlib_verify_rounds "        _distlib_unit_base_leaves(esb, root, named_deps);\n" => "" -> "R6: a base bundle without its requires block"
# mutant: embed_judged_alone cbt/commands/distlib/distlib.cyr _distlib_profile_on_base "if (r == 1) { return 1; }" => "if (r == 1) { _dl_vnames = a_names; return 1; }" -> "R7: a profile calling the base's embed"
# mutant: dropped_check_said cbt/commands/distlib/distlib.cyr _distlib_profile_retry "_distlib_quiet_end(q, 0);" => "_distlib_quiet_end(q, 1);" -> "R2b: a syntax error behind the base"
# mutant: nosym_no_retry cbt/commands/distlib/distlib.cyr _distlib_profile_on_base "if (vr < 0 && _dl_vnosym == 0) { return 0; }" => "if (vr < 0) { return 0; }" -> "R8: a profile using the base's Err.E_BAD: distlib --all exited"
# mutant: nosym_unset cbt/commands/distlib/targets.cyr _distlib_target_collect "        _dl_vnosym = 1;\n" => "" -> "R8: a profile using the base's Err.E_BAD: distlib --all exited"
# mutant: alone_verify_unsaid cbt/commands/distlib/distlib.cyr cmd_distlib "            _distlib_quiet_say(qab, qan);\n" => "" -> "R8b: the alone verify fails both ways: the output"
# mutant: alone_verify_said cbt/commands/distlib/distlib.cyr cmd_distlib "            _err_count = e0;   # the alone check's words are dropped: what they named is not this run's error\n" => "            _distlib_quiet_say(qab, qan);\n" -> "R8: a profile using the base's Err.E_BAD: distlib --all said the alone verify's words"
# mutant: check_no_base cbt/commands/distlib/distlib.cyr _distlib_profile_base "if (file_exists(bp) == 1) { return bp; }" => "if (file_exists(bp) == 99) { return bp; }" -> "R1b: distlib --check"
# mutant: alone_not_put_back cbt/commands/distlib/distlib.cyr _distlib_profile_on_base "if (_distlib_rewrite(out_path, ab, an) != 0) { return 0 - 1; }" => "" -> "R2c: dist/bp2-bad.cyr"
# mutant: all_base_failed_lent cbt/commands/distlib/all.cyr cmd_distlib_all "_dl_all_base = 2;" => "" -> "R9: a base bundle that failed this run"
# mutant: base_names_blamed cbt/commands/distlib/distlib.cyr _distlib_profile_retry "        _distlib_vnames_own(out_path);\n" => "" -> "R9b: a base on disk calling an unlisted embed"
# mutant: base_names_kept cbt/commands/distlib/distlib.cyr _distlib_vnames_own "if (_src_ids_has(ids, nm, strlen(nm)) == 1) {" => "if (1 == 1) {" -> "R10: base_hook"
# mutant: base_embeds_unread cbt/commands/distlib/distlib.cyr cmd_distlib "if (profile != 0) { bemb = _distlib_base_embeds(); }" => "" -> "R11: the find's repro: distlib --all exited"
# mutant: carried_any cbt/commands/distlib/distlib.cyr _distlib_embed_unlisted "if (_distlib_vec_has(carried, en) == 1) {" => "if (1 == 1) {" -> "R11b: [lib] embed = D, F: the output"
# mutant: carried_warned cbt/commands/distlib/distlib.cyr cmd_distlib "    _distlib_vnames_drop_carried();\n" => "" -> "R11: the find's repro: the output"
# mutant: carrier_unsaid cbt/commands/distlib/distlib.cyr cmd_distlib "    _distlib_embed_base_note(real_path, _distlib_bundle_path(pkg_name, 0));\n" => "" -> "R11: the find's repro: the output"
# mutant: note_singular cbt/commands/distlib/distlib.cyr _distlib_embed_base_note "if (vec_len(_dl_eb_calls) > 1) { many = 1; }" => "" -> "R11b: [lib] embed = D, F: the output"
# mutant: build_base_carries_none cbt/commands/distlib/distlib.cyr _distlib_base_embeds "    var v = _mf_strs(\"lib\", \"embed\");\n" => "    if (_mf_strs(\"build\", \"modules\") != 0) { return 0; }\n    var v = _mf_strs(\"lib\", \"embed\");\n" -> "R11c: a [build]-modules base"
# mutant: check_temp_verify cbt/commands/distlib/unit.cyr _distlib_verify_fail "_err_ctx(what, _distlib_shown_bundle(path));" => "_err_ctx(what, path);" -> "R12: --check on R8b's profile: the verify's failure"
# mutant: check_temp_unowned cbt/commands/distlib/verify.cyr _distlib_report_unowned "str_builder_add_cstr(sb, _distlib_shown_bundle(out_path));" => "str_builder_add_cstr(sb, out_path);" -> "R12: --check: the unowned warning"
# mutant: check_temp_refusal cbt/commands/distlib/distlib.cyr _distlib_embed_unlisted "str_builder_add_cstr(sb, _distlib_shown_bundle(out_path));" => "str_builder_add_cstr(sb, out_path);" -> "R12: --check: the [embed] refusal"
# mutant: check_temp_sidecar cbt/commands/distlib/distlib.cyr cmd_distlib "_ow(_distlib_shown_bundle(sidecar_path));" => "_ow(sidecar_path);" -> "R12: --check on R1b's bp2: the base's sidecar line"
# mutant: check_temp_agnos cbt/commands/distlib/targets.cyr _distlib_target_collect "str_builder_add_cstr(asb, _distlib_shown_bundle(out_path));" => "str_builder_add_cstr(asb, out_path);" -> "R12: --check on an agnos-only failure: the agnos warning"
# mutant: check_temp_read_mapped cbt/commands/distlib/verify.cyr _distlib_verify_rounds "            _err_ctx(\"distlib: sidecar verify cannot read the bundle\", out_path);\n            return 0 - 1;" => "            return _distlib_verify_fail(\"distlib: sidecar verify cannot read the bundle\", out_path);" -> "R12b: the verify's read failure of the temp"
# mutant: own_fold_is_a_leaf cbt/commands/distlib/verify.cyr _distlib_own_bundle "    if (_dl_own_pkg == 0) { return 0; }" => "    if (_dl_own_pkg != 1) { return 0; }" -> "R13: the filed case"
# mutant: own_profiles_fold_is_a_leaf cbt/commands/distlib/verify.cyr _distlib_own_bundle "if (load8(raw + n) != 0) {" => "if (load8(raw + n) != 0) { return 0;" -> "R13b: the base bundle takes"
# mutant: longer_name_is_the_packages cbt/commands/distlib/verify.cyr _distlib_own_bundle "        if (_mf_strs(_cat2(\"lib.\", raw + n + 1), \"modules\") == 0) { return 0; }   # another package's: `box-tools` beside `box`\n" => "" -> "R13c: another package's fold"
# mutant: stdlib_file_is_the_packages cbt/commands/distlib/verify.cyr _distlib_own_bundle "return _distlib_snap_fold(root, i);" => "return 1;" -> "R13c: the stdlib's vec"
# mutant: own_name_is_not_said cbt/commands/distlib/verify.cyr _distlib_report_unowned "if (_distlib_vec_has(_dl_own_nms, vec_get(names, i)) == 1) { str_builder_add_cstr(sb, \", a name of this package\"); }" => "" -> "R13: the filed case: the open name is not said"
# CHANGELOG [6.8.0] [6.8.9]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=distlib_profile_on_base
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
unset CYRIUS_LOCAL CYRIUS_LOCKED CYRIUS_LIB_OVERLAY
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }
ulimit -c 0 2>/dev/null

# The throwaway home: the tree's CLI with the compilers the verify runs beside it, and lib.
H="$W/home"
mkdir -p "$H/versions/6.7.24" "$W/nohome"
. "$ROOT/tests/gates/cli_stage.inc"
stage_cli "$H/bin"
cp -R "$ROOT/lib" "$H/lib"
cp -R "$ROOT/lib" "$H/versions/6.7.24/lib"
# The tree's own VERSION too: a consumer with no pin (R1b's c2) resolves the stdlib through the CLI's own
# version's slot, which is 6.7.24 only until the bump (6.8.0's close: R1b could not open lib/vec.cyr).
V=$(cat "$ROOT/VERSION")
if [ "$V" != 6.7.24 ]; then mkdir -p "$H/versions/$V"; cp -R "$ROOT/lib" "$H/versions/$V/lib"; fi
CY="$H/bin/cyrius"
run() { d=$1; shift; ( cd "$d" && env -u CYRIUS_DCE -u CYRIUS_DEFINES HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 timeout 300 "$CY" "$@" ); }
# The stdlib leaves a sidecar names, one per line (its comment lines dropped).
leaves() { [ -f "$1" ] || return 0; grep -v '^#' "$1" | sed '/^$/d' || true; }
# The first lines of `diff $1 $2`, indented: read from a file, so no reader stops early under pipefail.
showdiff() { diff "$1" "$2" > "$W/dd" 2>&1 || true; sed -n '1,8s/^/      /p' "$W/dd"; }
NOTE_TAIL='as a consumer lists them — its sidecar names only the leaves it adds'

# ── the filed repro, verbatim ─────────────────────────────────────────────────────────────
mkrepro() {  # mkrepro <dir>
    mkdir -p "$1/src"
    cat > "$1/cyrius.cyml" <<'EOF'
# cyrius.cyml
[package]
name = "baseprof"
version = "0.1.0"
language = "cyrius"
cyrius = "6.7.24"

[build]
entry = "src/main.cyr"
output = "build/baseprof"

[deps]
stdlib = ["string", "alloc", "fmt", "io", "syscalls", "str", "vec"]

[lib]
modules = ["src/core.cyr"]

[lib.extra]
modules = ["src/extra.cyr"]
EOF
    cat > "$1/src/core.cyr" <<'EOF'
# src/core.cyr — the base bundle: a type and a constant.
struct Pair { a; b; }
const PAIR_OK = 0;

# Sets both fields of `p`.
fn pair_set(p: *Pair, a, b): i64 {
    p.a = a;
    p.b = b;
    return PAIR_OK;
}
EOF
    cat > "$1/src/extra.cyr" <<'EOF'
# src/extra.cyr — a profile on the base bundle: a program lists dist/baseprof-extra.cyr after dist/baseprof.cyr.

# The sum of the fields of `p`.
fn pair_sum(p: *Pair): i64 {
    if (pair_set(p, p.a, p.b) != PAIR_OK) { return 0; }
    return p.a + p.b;
}
EOF
    printf 'include "src/core.cyr"\ninclude "src/extra.cyr"\n\nfn main(): i64 {\n    var p: Pair;\n    pair_set(&p, 2, 3);\n    fmt_int(pair_sum(&p));\n    println("");\n    return 0;\n}\nvar r = main();\nsyscall(60, r);\n' > "$1/src/main.cyr"
}

# ── R1 ────────────────────────────────────────────────────────────────────────────────────
x=$FAIL
P="$W/baseprof"
mkrepro "$P"
rc=0; run "$P" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R1: distlib --all on the filed repro exited $rc: $(grep -E 'error' "$W/o" | head -2 | tr '\n' ' ')"
grep -qF "  dist/baseprof-extra.cyr does not compile alone: checked behind the base bundle dist/baseprof.cyr (written by this run), $NOTE_TAIL" "$W/o" \
    || fail "R1: distlib --all on the filed repro did not say the profile was checked behind dist/baseprof.cyr"
grep -qE 'the generated bundle does not compile|still undefined' "$W/o" && fail "R1: distlib --all on the filed repro still blames the bundle: $(grep -E 'the generated bundle does not compile|still undefined' "$W/o" | head -1)"
[ -f "$P/dist/baseprof-extra.deps" ] || fail "R1: no dist/baseprof-extra.deps"
leaves "$P/dist/baseprof.deps" > "$W/bl"
leaves "$P/dist/baseprof-extra.deps" | while read -r l; do grep -qx "$l" "$W/bl" && echo "$l"; done > "$W/dup" || true
[ -s "$W/dup" ] && fail "R1: dist/baseprof-extra.deps names the base's leaves: $(tr '\n' ' ' < "$W/dup")"
rc=0; run "$P" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qx '  current: dist/baseprof-extra.cyr' "$W/o" \
    || fail "R1: distlib --check after --all does not read dist/baseprof-extra.cyr current (exit $rc): $(grep -E 'STALE|error' "$W/o" | head -1)"
rc=0; run "$P" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    [ "$("$P/build/baseprof")" = 5 ] || fail "R1: the producer's build of src/main.cyr does not print 5"
else fail "R1: the producer's build failed (exit $rc): $(grep error "$W/o" | head -1)"; fi
C="$W/consumer"
mkdir -p "$C/dist"
cp "$P/dist/baseprof.cyr" "$P/dist/baseprof-extra.cyr" "$C/dist/" 2>/dev/null || :
printf '[package]\nname = "c"\n[build]\nentry = "main.cyr"\noutput = "build/c"\n[deps]\nstdlib = ["string", "alloc", "fmt", "io", "syscalls"]\n' > "$C/cyrius.cyml"
printf 'include "dist/baseprof.cyr"\ninclude "dist/baseprof-extra.cyr"\n\nfn main(): i64 {\n    var p: Pair;\n    pair_set(&p, 2, 3);\n    fmt_int(pair_sum(&p));\n    println("");\n    return 0;\n}\nvar r = main();\nsyscall(60, r);\n' > "$C/main.cyr"
rc=0; run "$C" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    [ "$("$C/build/c")" = 5 ] || fail "R1: a consumer of dist/baseprof.cyr + dist/baseprof-extra.cyr does not print 5"
else fail "R1: a consumer of the two bundles does not build (exit $rc): $(grep error "$W/o" | head -1)"; fi
[ "$FAIL" = "$x" ] && echo "  ok R1: the filed repro passes distlib --all and --check, checked behind dist/baseprof.cyr; a consumer of both bundles prints 5"

# ── R1b ───────────────────────────────────────────────────────────────────────────────────
x=$FAIL
B="$W/bp2"
mkdir -p "$B/src"
printf '[package]\nname = "bp2"\nversion = "0.1.0"\nlanguage = "cyrius"\n\n[lib]\nmodules = ["src/core.cyr"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n\n[lib.solo]\nmodules = ["src/solo.cyr"]\n\n[lib.plain]\nmodules = ["src/plain.cyr"]\n\n[lib.bare]\nmodules = ["src/bare.cyr"]\n' > "$B/cyrius.cyml"
printf 'include "lib/vec.cyr"\nstruct Bag { items; }\nfn bag_new(): i64 { var b = alloc(8); store64(b, vec_new()); return b; }\n' > "$B/src/core.cyr"
printf 'include "lib/vec.cyr"\nfn bag_len(b: *Bag): i64 { return vec_len(b.items) + strlen("x"); }\n' > "$B/src/extra.cyr"
printf 'include "lib/vec.cyr"\nfn solo_count(): i64 { var v = vec_new(); vec_push(v, 1); return vec_len(v) + host_hook(); }\n' > "$B/src/solo.cyr"
printf 'fn plain_count(): i64 { var v = vec_new(); vec_push(v, 1); return vec_len(v); }\n' > "$B/src/plain.cyr"
printf 'fn bag_size(b: *Bag): i64 { return vec_len(b.items); }\n' > "$B/src/bare.cyr"
cp -R "$B" "$W/bp2_pristine"
rc=0; run "$B" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R1b: distlib --all exited $rc: $(grep error "$W/o" | head -1)"
[ "$(leaves "$B/dist/bp2.deps" | tr '\n' ' ')" = "vec " ] || fail "R1b: dist/bp2.deps is not 'vec': $(leaves "$B/dist/bp2.deps" | tr '\n' ' ')"
[ "$(leaves "$B/dist/bp2-extra.deps" | tr '\n' ' ')" = "string " ] \
    || fail "R1b: dist/bp2-extra.deps names $(leaves "$B/dist/bp2-extra.deps" | tr '\n' ' ')— not 'string' alone (vec is the base's)"
sed -n '/^# Requires/,/^$/p' "$B/dist/bp2-extra.cyr" | grep '^include' > "$W/rq" || :
[ "$(cat "$W/rq")" = 'include "lib/string.cyr"' ] || fail "R1b: the requires block of dist/bp2-extra.cyr is not lib/string.cyr alone: $(tr '\n' ' ' < "$W/rq")"
C2="$W/consumer2"
mkdir -p "$C2/dist"
cp "$B/dist/bp2.cyr" "$B/dist/bp2-extra.cyr" "$C2/dist/" 2>/dev/null || :
printf '[package]\nname = "c2"\n[build]\nentry = "main.cyr"\noutput = "build/c2"\n' > "$C2/cyrius.cyml"
printf 'include "dist/bp2.cyr"\ninclude "dist/bp2-extra.cyr"\nvar b = bag_new();\nsyscall(60, bag_len(b) + 40);\n' > "$C2/main.cyr"
rc=0; run "$C2" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    rc=0; "$C2/build/c2" || rc=$?
    [ "$rc" = 41 ] || fail "R1b: a consumer of dist/bp2.cyr + dist/bp2-extra.cyr exits $rc, not 41"
else fail "R1b: a consumer of the two bundles does not build (exit $rc): $(grep error "$W/o" | head -1)"; fi
# --check checks such a profile behind the COMMITTED base bundle: here its sidecar (string) differs from the
# alone one (vec string), so a --check that read it alone would call it STALE.
rc=0; run "$B" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qx '  current: dist/bp2-extra.cyr' "$W/o" && grep -qx '  current: dist/bp2-bare.cyr' "$W/o" \
    || fail "R1b: distlib --check after --all does not read dist/bp2-extra.cyr and dist/bp2-bare.cyr current (exit $rc): $(grep -E 'STALE|error' "$W/o" | head -1)"
for p in extra bare; do
    grep -qF "  dist/bp2-$p.cyr does not compile alone: checked behind the base bundle dist/bp2.cyr (committed), $NOTE_TAIL" "$W/o" \
        || fail "R1b: distlib --check did not check dist/bp2-$p.cyr behind the committed base bundle"
done
[ "$FAIL" = "$x" ] && echo "  ok R1b: a profile on a base with leaves names only the leaf it adds (string, not the base's vec), a consumer of both runs, and --check reads it current behind the committed base"

# ── R2 / R2b: compiles neither way — the 6.7.24 CLI's words ─────────────────────────────
# Its output (the cyrius.lock line, which counts the resolved stdlib, left out), measured 2026-12-20.
x=$FAIL
P2="$W/r2"
mkrepro "$P2"
printf '# src/extra.cyr — a profile on the base bundle, with one name nothing defines.\n\n# The sum of the fields of `p`.\nfn pair_sum(p: *Pair): i64 {\n    if (pair_set(p, p.a, p.b) != PAIR_OK) { return 0; }\n    return p.a + p.b + NOPE_NEVER;\n}\n' > "$P2/src/extra.cyr"
cat > "$W/r2.want" <<'EOF'
dist/baseprof.cyr: 10 lines (v0.1.0)
warn: distlib: dist/baseprof-extra.cyr: 4 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  Pair (every target)
  PAIR_OK (every target)
  NOPE_NEVER (every target)
  pair_set (every target)
dist/baseprof-extra.deps: 0 stdlib leaf requirements
  error:dist/baseprof-extra.cyr:12:17: unknown type 'Pair' for parameter 'p'
  error:dist/baseprof-extra.cyr:13:34: undefined variable 'PAIR_OK' (missing include or enum?)
  error:dist/baseprof-extra.cyr:14:24: undefined variable 'NOPE_NEVER' (missing include or enum?)
error: distlib: the generated bundle does not compile: dist/baseprof-extra.cyr
      (undefined fns are already downgraded — this is a REAL defect
       in the bundle, not the consumer's missing stdlib).
  2 bundle(s) regenerated (base + profiles)
EOF
rc=0; run "$P2" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r2.got"
[ "$rc" = 1 ] || fail "R2: a name neither the profile nor the base defines exited $rc, not 1"
cmp -s "$W/r2.want" "$W/r2.got" || { fail "R2: the output is not the 6.7.24 CLI's:"; showdiff "$W/r2.want" "$W/r2.got"; }
[ "$FAIL" = "$x" ] && echo "  ok R2: a name neither defines still fails, exit 1, in the 6.7.24 CLI's words"
x=$FAIL
P3="$W/r2b"
mkrepro "$P3"
printf '# src/extra.cyr — a profile on the base bundle with a syntax error.\n\n# The sum of the fields of `p`.\nfn pair_sum(p: *Pair): i64 {\n    if (pair_set(p, p.a, p.b) != PAIR_OK) { return 0; }\n    return p.a + p.b +;\n}\n' > "$P3/src/extra.cyr"
cat > "$W/r2b.want" <<'EOF'
dist/baseprof.cyr: 10 lines (v0.1.0)
warn: distlib: dist/baseprof-extra.cyr: 3 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  Pair (every target)
  PAIR_OK (every target)
  pair_set (every target)
dist/baseprof-extra.deps: 0 stdlib leaf requirements
  error:dist/baseprof-extra.cyr:12:17: unknown type 'Pair' for parameter 'p'
  error:dist/baseprof-extra.cyr:13:34: undefined variable 'PAIR_OK' (missing include or enum?)
error: distlib: the generated bundle does not compile: dist/baseprof-extra.cyr
      (undefined fns are already downgraded — this is a REAL defect
       in the bundle, not the consumer's missing stdlib).
  2 bundle(s) regenerated (base + profiles)
EOF
rc=0; run "$P3" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r2b.got"
[ "$rc" = 1 ] || fail "R2b: a syntax error behind the base exited $rc, not 1"
cmp -s "$W/r2b.want" "$W/r2b.got" || { fail "R2b: a syntax error behind the base: the output is not the 6.7.24 CLI's:"; showdiff "$W/r2b.want" "$W/r2b.got"; }
[ "$FAIL" = "$x" ] && echo "  ok R2b: a syntax error behind the base: the 6.7.24 CLI's words, the second check's own unsaid"
# R2c: the same on a base WITH a leaf (bp2's vec), so the alone requires block (vec string) and the one the
# base-bundle check writes (string) differ: the alone bundle must be put back, its block equal to its sidecar.
x=$FAIL
B2C="$W/r2c"
cp -R "$W/bp2_pristine" "$B2C"
printf '\n[lib.bad]\nmodules = ["src/bad.cyr"]\n' >> "$B2C/cyrius.cyml"
printf 'include "lib/vec.cyr"\nfn bag_bad(b: *Bag): i64 { return vec_len(b.items) + strlen("x") + NOPE_Y; }\n' > "$B2C/src/bad.cyr"
run "$B2C" distlib > /dev/null 2>&1 || :
cat > "$W/r2c.want" <<'EOF'
warn: distlib: dist/bp2-bad.cyr: 2 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  Bag (every target)
  NOPE_Y (every target)
  sidecar: 2 leaf(s), compile-verified (1 derived by the verify)
dist/bp2-bad.deps: 2 stdlib leaf requirements
  error:dist/bp2-bad.cyr:14:16: unknown type 'Bag' for parameter 'b'
  error:dist/bp2-bad.cyr:14:68: undefined variable 'NOPE_Y' (missing include or enum?)
error: distlib: the generated bundle does not compile: dist/bp2-bad.cyr
      (undefined fns are already downgraded — this is a REAL defect
       in the bundle, not the consumer's missing stdlib).
EOF
printf '# bp2.cyr -- bundled distribution\n# Version: 0.1.0\n# Profile: bad\n# Generated by: cyrius distlib\n# Do not edit -- rebuild with: cyrius distlib\n\n# Requires (compile-verified; the leaves of dist/bp2-bad.deps):\ninclude "lib/vec.cyr"\ninclude "lib/string.cyr"\n\n# --- bad.cyr ---\n\ninclude "lib/vec.cyr"\nfn bag_bad(b: *Bag): i64 { return vec_len(b.items) + strlen("x") + NOPE_Y; }\n' > "$W/bp2-bad.cyr.want"
printf '# cyrius dep sidecar - stdlib leaves this fold requires in scope.\n# Auto-generated by `cyrius distlib`; consumed by `cyrius deps`.\nvec\nstring\n' > "$W/bp2-bad.deps.want"
rc=0; run "$B2C" distlib bad > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r2c.got"
[ "$rc" = 1 ] || fail "R2c: a name neither defines, on a base with a leaf: exited $rc, not 1"
cmp -s "$W/r2c.want" "$W/r2c.got" || { fail "R2c: a name neither defines, on a base with a leaf: the output is not the 6.7.24 CLI's:"; showdiff "$W/r2c.want" "$W/r2c.got"; }
cmp -s "$W/bp2-bad.cyr.want" "$B2C/dist/bp2-bad.cyr" || { fail "R2c: dist/bp2-bad.cyr is not the 6.7.24 CLI's bytes (its requires block: $(grep '^include "lib/' "$B2C/dist/bp2-bad.cyr" | head -2 | tr '\n' ' '))"; }
cmp -s "$W/bp2-bad.deps.want" "$B2C/dist/bp2-bad.deps" || fail "R2c: dist/bp2-bad.deps is not the 6.7.24 CLI's bytes: $(leaves "$B2C/dist/bp2-bad.deps" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok R2c: compiles neither way on a base with a leaf: the 6.7.24 CLI's words, bundle (requires vec string) and sidecar"

# ── R3: standalone profiles — the 6.7.24 CLI's bytes and words ───────────────────────────
x=$FAIL
B3="$W/r3"
cp -R "$W/bp2_pristine" "$B3"
run "$B3" distlib > /dev/null 2>&1 || :
cat > "$W/solo.want" <<'EOF'
warn: distlib: dist/bp2-solo.cyr: 1 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  host_hook (every target)
  sidecar: 1 leaf(s), compile-verified (0 derived by the verify)
dist/bp2-solo.deps: 1 stdlib leaf requirements
dist/bp2-solo.cyr: 2 lines (v0.1.0)
rc=0
EOF
cat > "$W/plain.want" <<'EOF'
  sidecar: 1 leaf(s), compile-verified (1 derived by the verify)
dist/bp2-plain.deps: 1 stdlib leaf requirements
dist/bp2-plain.cyr: 1 lines (v0.1.0)
rc=0
EOF
printf '# bp2.cyr -- bundled distribution\n# Version: 0.1.0\n# Profile: solo\n# Generated by: cyrius distlib\n# Do not edit -- rebuild with: cyrius distlib\n\n# Requires (compile-verified; the leaves of dist/bp2-solo.deps):\ninclude "lib/vec.cyr"\n\n# --- solo.cyr ---\n\ninclude "lib/vec.cyr"\nfn solo_count(): i64 { var v = vec_new(); vec_push(v, 1); return vec_len(v) + host_hook(); }\n' > "$W/bp2-solo.cyr.want"
printf '# bp2.cyr -- bundled distribution\n# Version: 0.1.0\n# Profile: plain\n# Generated by: cyrius distlib\n# Do not edit -- rebuild with: cyrius distlib\n\n# Requires (compile-verified; the leaves of dist/bp2-plain.deps):\ninclude "lib/vec.cyr"\n\n# --- plain.cyr ---\n\nfn plain_count(): i64 { var v = vec_new(); vec_push(v, 1); return vec_len(v); }\n' > "$W/bp2-plain.cyr.want"
printf '# cyrius dep sidecar - stdlib leaves this fold requires in scope.\n# Auto-generated by `cyrius distlib`; consumed by `cyrius deps`.\nvec\n' > "$W/vec.deps.want"
for p in solo plain; do
    rc=0; run "$B3" distlib $p > "$W/$p.got" 2>&1 || rc=$?
    echo "rc=$rc" >> "$W/$p.got"
    cmp -s "$W/$p.want" "$W/$p.got" || { fail "R3: distlib $p: the output is not the 6.7.24 CLI's:"; showdiff "$W/$p.want" "$W/$p.got"; }
    cmp -s "$W/bp2-$p.cyr.want" "$B3/dist/bp2-$p.cyr" || fail "R3: distlib $p: dist/bp2-$p.cyr is not the 6.7.24 CLI's bytes"
    cmp -s "$W/vec.deps.want" "$B3/dist/bp2-$p.deps" || fail "R3: distlib $p: dist/bp2-$p.deps is not the 6.7.24 CLI's bytes"
done
[ "$FAIL" = "$x" ] && echo "  ok R3: two standalone profiles: bundle, sidecar and output byte-identical to the 6.7.24 CLI's"

# ── R4: E3 — a [build] module lends a profile nothing ───────────────────────────────────
x=$FAIL
Y="$W/y"
mkdir -p "$Y/src"
printf 'var G_ONLY_HERE = 5;\nfn all_one(): i64 { return G_ONLY_HERE; }\n' > "$Y/src/all.cyr"
printf 'fn lib_one(): i64 { return 1; }\n' > "$Y/src/libm.cyr"
printf 'fn p_get(): i64 { return G_ONLY_HERE + lib_one(); }\n' > "$Y/src/p.cyr"
for shape in build-only build-and-lib; do
    if [ "$shape" = build-only ]; then
        printf '[package]\nname = "y"\n[build]\nmodules = ["src/all.cyr"]\n[lib.p]\nmodules = ["src/p.cyr"]\n' > "$Y/cyrius.cyml"
    else
        printf '[package]\nname = "y"\n[build]\nmodules = ["src/all.cyr", "src/libm.cyr"]\n[lib]\nmodules = ["src/libm.cyr"]\n[lib.p]\nmodules = ["src/p.cyr"]\n' > "$Y/cyrius.cyml"
    fi
    rm -rf "$Y/dist"
    rc=0; run "$Y" distlib --all > "$W/o" 2>&1 || rc=$?
    [ "$rc" != 0 ] && grep -qF 'the generated bundle does not compile: dist/y-p.cyr' "$W/o" \
        || fail "R4: a name only a [build] module defines ($shape) did not fail (exit $rc) — a [build] modules base was lent to the profile"
    grep -qF 'checked behind the base bundle' "$W/o" && fail "R4: a name only a [build] module defines ($shape): the profile was checked behind a [build] modules base"
done
[ "$FAIL" = "$x" ] && echo "  ok R4: a name only a [build] module defines still fails (E3), with and without [lib] modules beside it"

# ── R5: `cyrius distlib extra` alone ───────────────────────────────────────────────────
x=$FAIL
rc=0; run "$P" distlib extra > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qF "  dist/baseprof-extra.cyr does not compile alone: checked behind the base bundle dist/baseprof.cyr (on disk), $NOTE_TAIL" "$W/o" \
    || fail "R5: distlib extra with the base bundle on disk (exit $rc): $(grep -E 'error|checked behind' "$W/o" | head -1)"
rm -rf "$P/dist"
rc=0; run "$P" distlib extra > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qF "  dist/baseprof-extra.cyr does not compile alone: checked behind the base bundle dist/baseprof.cyr (built by this run: it was not on disk), $NOTE_TAIL" "$W/o" \
    || fail "R5: distlib extra with no base bundle on disk (exit $rc): $(grep -E 'error|checked behind' "$W/o" | head -1)"
[ -f "$P/dist/baseprof.cyr" ] || fail "R5: distlib extra with no base bundle on disk did not build dist/baseprof.cyr"
[ "$FAIL" = "$x" ] && echo "  ok R5: distlib extra alone is checked behind the base bundle on disk, or the one it builds first — each said"

# ── R6: an on-disk base bundle without its requires block ─────────────────────────────
x=$FAIL
B6="$W/r6"
cp -R "$W/bp2_pristine" "$B6"
run "$B6" distlib > /dev/null 2>&1 || :
grep -v '^include "lib/vec.cyr"$\|^# Requires' "$B6/dist/bp2.cyr" > "$W/stripped" && cp "$W/stripped" "$B6/dist/bp2.cyr"
# `bare` includes nothing: vec_len comes from the base's leaf, as at a consumer.
rc=0; run "$B6" distlib bare > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R6: a base bundle without its requires block: distlib bare exited $rc"
grep -qE '^  vec_(new|len) ' "$W/o" && fail "R6: a base bundle without its requires block: its sidecar's leaf (vec) was not in the check's unit: $(grep -E '^  vec_' "$W/o" | tr '\n' ' ')"
[ -f "$B6/dist/bp2-bare.deps" ] && [ -z "$(leaves "$B6/dist/bp2-bare.deps")" ] \
    || fail "R6: a base bundle without its requires block: dist/bp2-bare.deps is not an empty sidecar (vec is the base's): $(leaves "$B6/dist/bp2-bare.deps" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok R6: an on-disk base bundle without its requires block: its sidecar's leaves are in the profile's check"

# ── R7: [embed] ────────────────────────────────────────────────────────────────────────
x=$FAIL
E="$W/em"
mkdir -p "$E/src" "$E/data"
printf 'abc\n' > "$E/data/d.bin"
printf '[package]\nname = "em"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\nE = "data/d.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\nembed = ["D"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n\n[lib.other]\nmodules = ["src/other.cyr"]\n' > "$E/cyrius.cyml"
printf 'struct Pair { a; b; }\nfn pair_set(p: *Pair, a, b): i64 { p.a = a; p.b = b; return 0; }\n' > "$E/src/core.cyr"
printf 'fn extra_len(p: *Pair): i64 { return p.a + D_len(); }\n' > "$E/src/extra.cyr"
printf 'fn other_len(p: *Pair): i64 { return p.a + E_len(); }\n' > "$E/src/other.cyr"
run "$E" distlib > /dev/null 2>&1 || :
rc=0; run "$E" distlib extra > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qF 'dist/em-extra.cyr does not compile alone: checked behind the base bundle dist/em.cyr' "$W/o" \
    || fail "R7: a profile calling the base's embed D (on the base's Pair) exited $rc: $(grep error "$W/o" | head -1)"
# Behind the base, the base bundle defines Pair and D_len: neither is warned or noted (the alone check named both).
grep -qE 'D_len|Pair|warn:' "$W/o" && fail "R7: a profile calling the base's embed D (on the base's Pair): behind the base, the alone check's names were said: $(grep -E 'D_len|Pair|warn:' "$W/o" | head -1 | cut -c1-100)"
rc=0; run "$E" distlib other > "$W/o" 2>&1 || rc=$?
[ "$rc" != 0 ] && grep -qF 'error: distlib: dist/em-other.cyr calls E_len(), the accessor of [embed] E, but cyrius.cyml [lib.other] embed does not list E' "$W/o" \
    || fail "R7: a profile calling an embed neither carries was not refused naming E (exit $rc)"
[ -f "$E/dist/em-other.deps" ] && fail "R7: the refused profile wrote a sidecar"
[ "$FAIL" = "$x" ] && echo "  ok R7: a profile on the base calling the base's embed passes; an embed neither carries is refused by name"

# ── R8 / R8b: the alone VERIFY fails, naming no symbol ─────────────────────────────────
# A qualified `Err.E_BAD` of the base's enum stops the profile's compile alone with `no struct type in scope for
# 'Err'`, a failure that names no symbol, so the alone verify (not the self-check) is what fails. R8: behind the
# base it compiles. R8b: a syntax error too, so it compiles neither way — the 6.7.24 CLI's words and bundle
# (measured 2026-12-20 on this fixture with this home's lib and compilers).
mkqe() {  # mkqe <dir> <the profile's one line>
    mkdir -p "$1/src"
    printf '[package]\nname = "qe"\nversion = "0.1.0"\nlanguage = "cyrius"\n\n[lib]\nmodules = ["src/core.cyr"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > "$1/cyrius.cyml"
    printf 'struct Pair { a; b; }\nconst PAIR_OK = 0;\nenum Err { E_NONE = 0; E_BAD = 1; }\nfn pair_set(p: *Pair, a, b): i64 { p.a = a; p.b = b; return PAIR_OK; }\n' > "$1/src/core.cyr"
    printf '%s\n' "$2" > "$1/src/extra.cyr"
}
x=$FAIL
Q="$W/qe"
mkqe "$Q" 'fn f(q): i64 { return Err.E_BAD + 4; }'
rc=0; run "$Q" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R8: a profile using the base's Err.E_BAD: distlib --all exited $rc: $(grep error "$W/o" | head -1)"
grep -qF "  dist/qe-extra.cyr does not compile alone: checked behind the base bundle dist/qe.cyr (written by this run), $NOTE_TAIL" "$W/o" \
    || fail "R8: a profile using the base's Err.E_BAD: distlib --all did not say it was checked behind dist/qe.cyr"
grep -qE 'error|no symbol is missing' "$W/o" && fail "R8: a profile using the base's Err.E_BAD: distlib --all said the alone verify's words: $(grep -E 'error|no symbol' "$W/o" | head -1)"
rc=0; run "$Q" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qx '  current: dist/qe-extra.cyr' "$W/o" \
    || fail "R8: a profile using the base's Err.E_BAD: distlib --check does not read it current (exit $rc): $(grep -E 'STALE|error' "$W/o" | head -1)"
CQ="$W/consumer_qe"
mkdir -p "$CQ/dist"
cp "$Q/dist/qe.cyr" "$Q/dist/qe-extra.cyr" "$CQ/dist/" 2>/dev/null || :
printf '[package]\nname = "cq"\n[build]\nentry = "main.cyr"\noutput = "build/cq"\n' > "$CQ/cyrius.cyml"
printf 'include "dist/qe.cyr"\ninclude "dist/qe-extra.cyr"\nsyscall(60, f(0));\n' > "$CQ/main.cyr"
rc=0; run "$CQ" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    rc=0; "$CQ/build/cq" || rc=$?
    [ "$rc" = 5 ] || fail "R8: a profile using the base's Err.E_BAD: a consumer of dist/qe.cyr + dist/qe-extra.cyr exits $rc, not 5"
else fail "R8: a profile using the base's Err.E_BAD: a consumer of the two bundles does not build (exit $rc): $(grep error "$W/o" | head -1)"; fi
[ "$FAIL" = "$x" ] && echo "  ok R8: a profile whose alone verify fails naming no symbol (the base's Err.E_BAD) passes behind the base; a consumer of both exits 5"
x=$FAIL
Q2="$W/qe2"
mkqe "$Q2" 'fn f(q): i64 { return Err.E_BAD + ; }'
cat > "$W/r8b.want" <<'EOF'
dist/qe.cyr: 4 lines (v0.1.0)
  error:<source>:10:33: no struct type in scope for 'Err'; a '.field' access needs its struct declaration (missing include?)
error: distlib: sidecar verify: the bundle with its leaves does not compile for x86_64-linux, and no symbol is missing — sidecar NOT written: dist/qe-extra.cyr
  2 bundle(s) regenerated (base + profiles)
EOF
printf '# qe.cyr -- bundled distribution\n# Version: 0.1.0\n# Profile: extra\n# Generated by: cyrius distlib\n# Do not edit -- rebuild with: cyrius distlib\n\n# --- extra.cyr ---\n\nfn f(q): i64 { return Err.E_BAD + ; }\n' > "$W/qe-extra.cyr.want"
rc=0; run "$Q2" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r8b.got"
[ "$rc" = 1 ] || fail "R8b: the alone verify fails both ways: exited $rc, not 1"
cmp -s "$W/r8b.want" "$W/r8b.got" || { fail "R8b: the alone verify fails both ways: the output is not the 6.7.24 CLI's:"; showdiff "$W/r8b.want" "$W/r8b.got"; }
cmp -s "$W/qe-extra.cyr.want" "$Q2/dist/qe-extra.cyr" || fail "R8b: the alone verify fails both ways: dist/qe-extra.cyr is not the 6.7.24 CLI's bytes"
[ -f "$Q2/dist/qe-extra.deps" ] && fail "R8b: the alone verify fails both ways: a sidecar was written (the 6.7.24 CLI writes none)"
[ "$FAIL" = "$x" ] && echo "  ok R8b: an alone verify that fails behind the base too: the 6.7.24 CLI's words and bundle, exit 1, no sidecar"

# ── R9: --all whose base bundle FAILED this run lends it to no profile ─────────────────
# The base module calls the accessor of an [embed] its [lib] does not list: dist/bf.cyr is written, then refused.
# Its profile uses the base's Pair, so it does not compile alone; behind that rejected base it would. The 6.7.24
# CLI's output (measured 2026-12-20 on this fixture with this home's lib and compilers): the profile's alone failure.
x=$FAIL
BF="$W/bf"
mkdir -p "$BF/src" "$BF/data"
printf 'abc\n' > "$BF/data/d.bin"
printf '[package]\nname = "bf"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > "$BF/cyrius.cyml"
printf 'struct Pair { a; b; }\nfn pair_data(p: *Pair): i64 { return p.a + D_len(); }\n' > "$BF/src/core.cyr"
printf 'fn pair_sum(p: *Pair): i64 { return p.a + p.b; }\n' > "$BF/src/extra.cyr"
cat > "$W/r9.want" <<'EOF'
error: distlib: dist/bf.cyr calls D_len(), the accessor of [embed] D, but cyrius.cyml [lib] embed does not list D — a bundle carries only the embeds it names; add it there
warn: distlib: dist/bf-extra.cyr: 1 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  Pair (every target)
dist/bf-extra.deps: 0 stdlib leaf requirements
  error:dist/bf-extra.cyr:9:17: unknown type 'Pair' for parameter 'p'
error: distlib: the generated bundle does not compile: dist/bf-extra.cyr
      (undefined fns are already downgraded — this is a REAL defect
       in the bundle, not the consumer's missing stdlib).
  2 bundle(s) regenerated (base + profiles)
EOF
rc=0; run "$BF" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r9.got"
[ "$rc" = 1 ] || fail "R9: a base bundle that failed this run: distlib --all exited $rc, not 1"
grep -qF 'checked behind the base bundle' "$W/o" && fail "R9: a base bundle that failed this run: a profile was checked behind it"
cmp -s "$W/r9.want" "$W/r9.got" || { fail "R9: a base bundle that failed this run: the output is not the 6.7.24 CLI's (the profile's alone failure):"; showdiff "$W/r9.want" "$W/r9.got"; }
[ "$FAIL" = "$x" ] && echo "  ok R9: --all whose base bundle failed lends it to no profile: the profile's alone failure, in the 6.7.24 CLI's words"
# R9b: `distlib extra` behind that refused base, ON DISK: the D_len() call is the base's, never the profile's.
x=$FAIL
rc=0; run "$BF" distlib extra > "$W/o" 2>&1 || rc=$?
grep -qF 'dist/bf-extra.cyr calls D_len()' "$W/o" && fail "R9b: a base on disk calling an unlisted embed: the profile was blamed for the base's D_len() call"
[ "$rc" = 0 ] && grep -qF "  dist/bf-extra.cyr does not compile alone: checked behind the base bundle dist/bf.cyr (on disk), $NOTE_TAIL" "$W/o" \
    || fail "R9b: a base on disk calling an unlisted embed: distlib extra (exit $rc): $(grep -E 'error|checked behind' "$W/o" | head -1)"
[ "$FAIL" = "$x" ] && echo "  ok R9b: behind a base on disk that calls an unlisted embed, the profile is not blamed for the base's call"

# ── R10: a name only the base bundle uses is the base's ──────────────────────────────────
# The base calls a consumer hook (base_hook), the profile one of its own (extra_hook): checked behind the base,
# the profile's unowned warning names extra_hook alone — base_hook is warned once, for dist/hk.cyr.
x=$FAIL
HK="$W/hk"
mkdir -p "$HK/src"
printf '[package]\nname = "hk"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/core.cyr"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > "$HK/cyrius.cyml"
printf 'struct Pair { a; b; }\nfn pair_hooked(p: *Pair): i64 { return p.a + base_hook(); }\n' > "$HK/src/core.cyr"
printf 'fn pair_sum(p: *Pair): i64 { return p.a + p.b + extra_hook(); }\n' > "$HK/src/extra.cyr"
rc=0; run "$HK" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R10: a base calling a consumer hook: distlib --all exited $rc: $(grep error "$W/o" | head -1)"
[ "$(grep -c '^  base_hook (every target)$' "$W/o")" = 1 ] || fail "R10: base_hook, used only by the base, is warned $(grep -c '^  base_hook ' "$W/o") time(s), not once (for dist/hk.cyr)"
grep -qF 'warn: distlib: dist/hk-extra.cyr: 1 name(s) still undefined' "$W/o" && grep -qx '  extra_hook (every target)' "$W/o" \
    || fail "R10: the profile's unowned warning is not extra_hook alone: $(grep 'dist/hk-extra.cyr: ' "$W/o" | head -1 | cut -c1-80)"
[ "$FAIL" = "$x" ] && echo "  ok R10: checked behind the base, a profile's unowned warning names only what it uses (extra_hook), not the base's base_hook"

# ── R11 / R11b / R11c: a profile calling an [embed] accessor its BASE bundle carries (a10) ──────────────
# 6.8.0 (a10; the dist review's find, 2026-12-20). A consumer lists dist/<pkg>.cyr first, and `[lib] embed` puts the
# accessor there; a profile that calls it and compiles alone was refused ("add it there"), and following that advice
# carried the bytes twice (the consumer warned `duplicate fn 'D'` / `'D_len'`). Now it is not refused: one note
# names the base bundle as the carrier, the unowned warning leaves the accessor out, and the profile keeps the alone
# check's sidecar. An accessor neither bundle carries is refused in 6.7.24's words.
# R11: the find's repro VERBATIM (its commands, `cyrius distlib --all` run through this home's CLI).
x=$FAIL
mkdir -p "$W/emr"
( cd "$W/emr" || exit 1
mkdir -p em/src em/data && cd em
printf 'abc\n' > data/d.bin
printf '[package]\nname = "em"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\nembed = ["D"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > cyrius.cyml
printf 'struct Pair { a; b; }\nfn pair_set(p: *Pair, a, b): i64 { p.a = a; p.b = b; return 0; }\n' > src/core.cyr
printf 'fn extra_len(): i64 { return D_len(); }\n' > src/extra.cyr
) || fail "R11: the find's repro: setup failed"
ER="$W/emr/em"
cat > "$W/r11.want" <<'EOF'
dist/em.cyr: 2 lines (v0.1.0)
dist/em-extra.deps: 0 stdlib leaf requirements
  dist/em-extra.cyr calls D_len(), the accessor of [embed] D: the base bundle dist/em.cyr carries it ([lib] embed), as a consumer lists them
dist/em-extra.cyr: 1 lines (v0.1.0)
  2 bundle(s) regenerated (base + profiles)
EOF
rc=0; run "$ER" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r11.got"
[ "$rc" = 0 ] || fail "R11: the find's repro: distlib --all exited $rc: $(grep error "$W/o" | head -1 | cut -c1-120)"
cmp -s "$W/r11.want" "$W/r11.got" || { fail "R11: the find's repro: the output is not the base-carrier note:"; showdiff "$W/r11.want" "$W/r11.got"; }
grep -q '^# --- \[embed\] ---$' "$ER/dist/em-extra.cyr" 2>/dev/null && fail "R11: the find's repro: dist/em-extra.cyr carries an [embed] section (the base carries D)"
grep -q '^# --- \[embed\] ---$' "$ER/dist/em.cyr" 2>/dev/null || fail "R11: the find's repro: dist/em.cyr carries no [embed] section"
[ -f "$ER/dist/em-extra.deps" ] && [ -z "$(leaves "$ER/dist/em-extra.deps")" ] \
    || fail "R11: the find's repro: dist/em-extra.deps is not the alone check's empty sidecar"
rc=0; run "$ER" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qx '  current: dist/em.cyr' "$W/o" && grep -qx '  current: dist/em-extra.cyr' "$W/o" \
    || fail "R11: the find's repro: distlib --check does not read both bundles current (exit $rc): $(grep -E 'STALE|error' "$W/o" | head -1 | cut -c1-120)"
CE="$W/consumer_em"
mkdir -p "$CE/dist"
cp "$ER/dist/em.cyr" "$ER/dist/em-extra.cyr" "$CE/dist/" 2>/dev/null || :
printf '[package]\nname = "ce"\n[build]\nentry = "main.cyr"\noutput = "build/ce"\n' > "$CE/cyrius.cyml"
printf 'include "dist/em.cyr"\ninclude "dist/em-extra.cyr"\nsyscall(60, extra_len());\n' > "$CE/main.cyr"
rc=0; run "$CE" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    grep -q 'duplicate fn' "$W/o" && fail "R11: the find's repro: a consumer of dist/em.cyr + dist/em-extra.cyr warns: $(grep 'duplicate fn' "$W/o" | head -1)"
    rc=0; "$CE/build/ce" || rc=$?
    [ "$rc" = 4 ] || fail "R11: the find's repro: a consumer of dist/em.cyr + dist/em-extra.cyr exits $rc, not 4 (D_len)"
else fail "R11: the find's repro: a consumer of the two bundles does not build (exit $rc): $(grep error "$W/o" | head -1)"; fi
rm -rf "$ER/dist"
rc=0; run "$ER" distlib extra > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qxF '  dist/em-extra.cyr calls D_len(), the accessor of [embed] D: the base bundle dist/em.cyr carries it ([lib] embed), as a consumer lists them' "$W/o" \
    || fail "R11: the find's repro: distlib extra (no dist/ on disk) exited $rc: $(grep error "$W/o" | head -1 | cut -c1-120)"
[ "$FAIL" = "$x" ] && echo "  ok R11: the find's repro: a profile calling only its base's D_len() passes with one note; no [embed] section of its own; a consumer of both exits 4, no duplicate fn"
# R11b: every spelling and mix. [lib] embed = D, F; [embed] E is carried by no bundle.
#   both   D(), D_len(), F_len() and the base fn pair_one(): one note (plural) for the three accessors; the unowned
#          warning names pair_one alone (the base fns' warning is 6.7.24's); a consumer of both bundles exits 105
#   plain  no undefined name: no note (none carried over from `both` in the same run)
#   other  E_len() alone: refused in the 6.7.24 CLI's words — regression row
#   mixed  D_len() + E_len(): refused for E_len alone (the 6.7.24 CLI refused both)
#   own    `[lib.own] embed = ["D"]`: carries D itself, as in 6.7.24 — output and bundle bytes the 6.7.24 CLI's
#          (measured 2026-12-20 on this fixture with this home's lib and compilers) — regression row
x=$FAIL
E2="$W/em2"
mkdir -p "$E2/src" "$E2/data"
printf 'abc\n' > "$E2/data/d.bin"
printf 'xy\n' > "$E2/data/f.bin"
printf '[package]\nname = "em2"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\nE = "data/d.bin"\nF = "data/f.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\nembed = ["D", "F"]\n\n' > "$E2/cyrius.cyml"
for pr in both plain other mixed; do printf '[lib.%s]\nmodules = ["src/%s.cyr"]\n\n' "$pr" "$pr" >> "$E2/cyrius.cyml"; done
printf '[lib.own]\nmodules = ["src/own.cyr"]\nembed = ["D"]\n' >> "$E2/cyrius.cyml"
printf 'struct Pair { a; b; }\nfn pair_set(p: *Pair, a, b): i64 { p.a = a; p.b = b; return 0; }\nfn pair_one(): i64 { return 1; }\n' > "$E2/src/core.cyr"
printf 'fn both_sum(): i64 { return load8(D()) + D_len() + F_len() + pair_one(); }\n' > "$E2/src/both.cyr"
printf 'fn plain_one(): i64 { return 1; }\n' > "$E2/src/plain.cyr"
printf 'fn other_len(): i64 { return E_len(); }\n' > "$E2/src/other.cyr"
printf 'fn mixed_len(): i64 { return D_len() + E_len(); }\n' > "$E2/src/mixed.cyr"
printf 'fn own_len(): i64 { return D_len(); }\n' > "$E2/src/own.cyr"
cat > "$W/r11b.want" <<'EOF'
dist/em2.cyr: 3 lines (v0.1.0)
warn: distlib: dist/em2-both.cyr: 1 name(s) still undefined after the sidecar verify converged — the bundle, its leaves and its named deps' modules use them, and no stdlib leaf defines them there (a consumer must supply them, or something is short):
  pair_one (every target)
dist/em2-both.deps: 0 stdlib leaf requirements
  dist/em2-both.cyr calls D(), D_len(), F_len(), the accessors of [embed] D, F: the base bundle dist/em2.cyr carries them ([lib] embed), as a consumer lists them
dist/em2-both.cyr: 1 lines (v0.1.0)
dist/em2-plain.deps: 0 stdlib leaf requirements
dist/em2-plain.cyr: 1 lines (v0.1.0)
error: distlib: dist/em2-other.cyr calls E_len(), the accessor of [embed] E, but cyrius.cyml [lib.other] embed does not list E — a bundle carries only the embeds it names; add it there
error: distlib: dist/em2-mixed.cyr calls E_len(), the accessor of [embed] E, but cyrius.cyml [lib.mixed] embed does not list E — a bundle carries only the embeds it names; add it there
dist/em2-own.deps: 0 stdlib leaf requirements
dist/em2-own.cyr: 1 lines (v0.1.0)
  6 bundle(s) regenerated (base + profiles)
EOF
printf '# em2.cyr -- bundled distribution\n# Version: 0.1.0\n# Profile: own\n# Generated by: cyrius distlib\n# Do not edit -- rebuild with: cyrius distlib\n\n# --- [embed] ---\n\n# [embed] D <- data/d.bin (4 bytes). Generated by cyrius from the file; edit the file.\nfn D(): i64 {\n    return "abc\\x0a"; #skip-lint\n}\nfn D_len(): i64 { return 4; }\n\n# --- own.cyr ---\n\nfn own_len(): i64 { return D_len(); }\n' > "$W/em2-own.cyr.want"
rc=0; run "$E2" distlib --all > "$W/o" 2>&1 || rc=$?
grep -v '^cyrius.lock: ' "$W/o" > "$W/r11b.got"
[ "$rc" = 1 ] || fail "R11b: [lib] embed = D, F: distlib --all exited $rc, not 1 (other and mixed call E)"
cmp -s "$W/r11b.want" "$W/r11b.got" || { fail "R11b: [lib] embed = D, F: the output is not the notes, warnings and refusals above:"; showdiff "$W/r11b.want" "$W/r11b.got"; }
cmp -s "$W/em2-own.cyr.want" "$E2/dist/em2-own.cyr" || fail "R11b: [lib.own] embed = D: dist/em2-own.cyr is not the 6.7.24 CLI's bytes"
CE2="$W/consumer_em2"
mkdir -p "$CE2/dist"
cp "$E2/dist/em2.cyr" "$E2/dist/em2-both.cyr" "$CE2/dist/" 2>/dev/null || :
printf '[package]\nname = "ce2"\n[build]\nentry = "main.cyr"\noutput = "build/ce2"\n' > "$CE2/cyrius.cyml"
printf 'include "dist/em2.cyr"\ninclude "dist/em2-both.cyr"\nsyscall(60, both_sum());\n' > "$CE2/main.cyr"
rc=0; run "$CE2" build > "$W/o" 2>&1 || rc=$?
if [ "$rc" = 0 ]; then
    grep -q 'duplicate fn' "$W/o" && fail "R11b: a consumer of dist/em2.cyr + dist/em2-both.cyr warns: $(grep 'duplicate fn' "$W/o" | head -1)"
    rc=0; "$CE2/build/ce2" || rc=$?
    [ "$rc" = 105 ] || fail "R11b: a consumer of dist/em2.cyr + dist/em2-both.cyr exits $rc, not 105 (a 97 + 4 + 3 + 1)"
else fail "R11b: a consumer of dist/em2.cyr + dist/em2-both.cyr does not build (exit $rc): $(grep error "$W/o" | head -1)"; fi
[ "$FAIL" = "$x" ] && echo "  ok R11b: D(), D_len() and F_len() of the base's embeds noted once; E refused as in 6.7.24; [lib.own] embed unchanged"
# R11c: the base bundle made of [build] modules still carries `[lib] embed` (cmd_distlib(0) reads it): the note too.
x=$FAIL
EB="$W/emb"
mkdir -p "$EB/src" "$EB/data"
printf 'abc\n' > "$EB/data/d.bin"
printf '[package]\nname = "emb"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\n\n[build]\nmodules = ["src/core.cyr"]\n\n[lib]\nembed = ["D"]\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > "$EB/cyrius.cyml"
printf 'fn core_one(): i64 { return 1; }\n' > "$EB/src/core.cyr"
printf 'fn extra_len(): i64 { return D_len(); }\n' > "$EB/src/extra.cyr"
rc=0; run "$EB" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qxF '  dist/emb-extra.cyr calls D_len(), the accessor of [embed] D: the base bundle dist/emb.cyr carries it ([lib] embed), as a consumer lists them' "$W/o" \
    || fail "R11c: a [build]-modules base with [lib] embed = D: distlib --all exited $rc: $(grep -E 'error|calls' "$W/o" | head -1 | cut -c1-120)"
grep -q '^fn D_len(): i64' "$EB/dist/emb.cyr" 2>/dev/null || fail "R11c: a [build]-modules base with [lib] embed = D: dist/emb.cyr does not carry D"
[ "$FAIL" = "$x" ] && echo "  ok R11c: a base bundle made of [build] modules carries [lib] embed: its profile's D_len() call is noted, not refused"
# R11d: `[lib] embed = "D"`, the NAME spelling of the list (6.6.19 reads both): the base carries D all the same.
x=$FAIL
ES="$W/ems"
mkdir -p "$ES/src" "$ES/data"
printf 'abc\n' > "$ES/data/d.bin"
printf '[package]\nname = "ems"\nversion = "0.1.0"\n\n[embed]\nD = "data/d.bin"\n\n[lib]\nmodules = ["src/core.cyr"]\nembed = "D"\n\n[lib.extra]\nmodules = ["src/extra.cyr"]\n' > "$ES/cyrius.cyml"
printf 'fn core_one(): i64 { return 1; }\n' > "$ES/src/core.cyr"
printf 'fn extra_len(): i64 { return D_len(); }\n' > "$ES/src/extra.cyr"
rc=0; run "$ES" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qxF '  dist/ems-extra.cyr calls D_len(), the accessor of [embed] D: the base bundle dist/ems.cyr carries it ([lib] embed), as a consumer lists them' "$W/o" \
    || fail "R11d: [lib] embed = \"D\" (a NAME, not a list): distlib --all exited $rc: $(grep -E 'error|calls' "$W/o" | head -1 | cut -c1-120)"
[ "$FAIL" = "$x" ] && echo "  ok R11d: [lib] embed = \"D\", the NAME spelling: its profile's D_len() call is noted, not refused"

# ── R12: `--check`'s verdicts name the committed bundle, never its `dist/.check-` temp ──────────────────
# Met while writing R11 (6.8.0): under --check, distlib regenerates dist/<b>.cyr into dist/.check-<b>.cyr, deletes
# it before it returns, and its refusals, unowned warnings, sidecar lines and verify failures named that temp —
# `error: distlib: dist/.check-em2-other.cyr calls E_len() ...`, a file no one can open after the run. They name
# dist/<b>.cyr now, as `current:` / `STALE:` do (the refusal, the unowned and the agnos-only warnings, the sidecar
# line of a profile and of a base, a verify failure). RED before on every name below.
x=$FAIL
rc=0; run "$E2" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "R12: --check on [lib] embed = D, F: exited $rc, not 1 (other and mixed call E)"
grep -q '\.check-' "$W/o" && fail "R12: --check on [lib] embed = D, F: a verdict names the temp: $(grep '\.check-' "$W/o" | head -1 | cut -c1-100)"
grep -qF 'error: distlib: dist/em2-other.cyr calls E_len(), the accessor of [embed] E' "$W/o" \
    || fail "R12: --check: the [embed] refusal does not name dist/em2-other.cyr"
grep -qF 'warn: distlib: dist/em2-both.cyr: 1 name(s) still undefined' "$W/o" \
    || fail "R12: --check: the unowned warning does not name dist/em2-both.cyr"
grep -qx 'dist/em2-both.deps: 0 stdlib leaf requirements' "$W/o" \
    || fail "R12: --check: the sidecar line does not name dist/em2-both.deps"
rc=0; run "$Q2" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 1 ] || fail "R12: --check on R8b's profile: exited $rc, not 1"
grep -q '\.check-' "$W/o" && fail "R12: --check on R8b's profile: a verdict names the temp: $(grep '\.check-' "$W/o" | head -1 | cut -c1-100)"
grep -qF 'and no symbol is missing — sidecar NOT written: dist/qe-extra.cyr' "$W/o" \
    || fail "R12: --check on R8b's profile: the verify's failure does not name dist/qe-extra.cyr"
rc=0; run "$B" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R12: --check on R1b's bp2 (a base with a leaf): exited $rc"
grep -q '\.check-' "$W/o" && fail "R12: --check on R1b's bp2: a sidecar line names the temp: $(grep '\.check-' "$W/o" | head -1 | cut -c1-100)"
grep -qx 'dist/bp2.deps: 1 stdlib leaf requirements' "$W/o" || fail "R12: --check on R1b's bp2: the base's sidecar line does not name dist/bp2.deps"
# The agnos-only warning (distlib_sidecar_agnos_target.sh's axis c shape: an agnos-only include of a missing file).
AG="$W/ag"
mkdir -p "$AG/src"
printf '[package]\nname = "ag"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/a.cyr"]\n' > "$AG/cyrius.cyml"
printf '#ifdef CYRIUS_TARGET_AGNOS\ninclude "lib/no_such_leaf_agnos_zz.cyr"\n#endif\nfn ag_one(): i64 { return 1; }\n' > "$AG/src/a.cyr"
run "$AG" distlib > /dev/null 2>&1 || :
rc=0; run "$AG" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R12: --check on an agnos-only failure: exited $rc: $(grep -E 'error|STALE' "$W/o" | head -1 | cut -c1-100)"
grep -q '\.check-' "$W/o" && fail "R12: --check on an agnos-only failure: the warning names the temp: $(grep '\.check-' "$W/o" | head -1 | cut -c1-100)"
grep -qF 'warn: distlib: dist/ag.cyr: the bundle with its leaves does not compile for x86_64-agnos' "$W/o" \
    || fail "R12: --check on an agnos-only failure: the agnos warning does not name dist/ag.cyr"
[ "$FAIL" = "$x" ] && echo "  ok R12: --check's refusals, warnings, sidecar lines and verify failures name dist/<b>.cyr, never the dist/.check- temp"

# ── R12b: a file operation on the temp names the temp ───────────────────────────────────────────────────
# The dist review of R12 (6.8.0): _distlib_verify_fail maps every path it is given, so the verify's own read
# failure of dist/.check-<b>.cyr — a file distlib wrote, gone only when something removed it — named
# dist/<b>.cyr, a file the read never touched. It is said against out_path itself, as the other file operations
# on the temp are (`cannot create`, `write failed`, `cannot read the bundle back for its self-check`). Nothing
# makes that read fail on demand, so the row reads the call site: the error unmapped, and no mapped one left.
x=$FAIL
V=cbt/commands/distlib/verify.cyr
grep -qF '_err_ctx("distlib: sidecar verify cannot read the bundle", out_path);' "$V" \
    || fail "R12b: the verify's read failure of the temp is no longer said against out_path ($V)"
grep -qF '_distlib_verify_fail("distlib: sidecar verify cannot read the bundle"' "$V" \
    && fail "R12b: the verify's read failure of the temp goes through _distlib_verify_fail, which names dist/<b>.cyr ($V)"
for e in '"cannot create", out_path' '"distlib: cannot read the bundle back for its self-check", out_path'; do
    grep -qF "_err_ctx($e)" cbt/commands/distlib/distlib.cyr \
        || fail "R12b: cbt/commands/distlib/distlib.cyr no longer says _err_ctx($e) — the sibling file operations this row matches"
done
[ "$FAIL" = "$x" ] && echo "  ok R12b: a file operation on the --check temp (the verify's read of it) names the temp, the file it failed on"

# ── R13 ── the package's own fold in the snapshot (6.8.9) ─────────────────────────────────
x=$FAIL
VER=$(cat "$ROOT/VERSION")
fold() { printf '# %s.cyr\n# Generated by: cyrius distlib\n# Version: 0.1.0\n%s\n' "$1" "$2" > "$W/$1.fold"; for d in "$H/lib" "$H/versions/$VER/lib"; do cp "$W/$1.fold" "$d/$1.cyr"; done; }
# mkbox <dir> <package> <extra manifest lines>: kept.cyr has a const and box_helper, pack.cyr calls it
mkbox() {
    mkdir -p "$1/src"
    printf '[package]\nname = "%s"\nversion = "0.1.0"\ncyrius = "%s"\n[deps]\nstdlib = ["syscalls"]\n[lib]\nmodules = ["src/kept.cyr", "src/pack.cyr"]\n[lib.blocks]\nmodules = ["src/pack.cyr"]\n%s' "$2" "$VER" "$3" > "$1/cyrius.cyml"
    printf 'fn box_kept(n): i64 { return n + 1; }\nfn box_helper(n): i64 { return box_kept(n) * 2; }\n' > "$1/src/kept.cyr"
    printf 'const BOX_ROOM = 4;\nfn box_pack(n): i64 { return box_helper(n) + BOX_ROOM; }\n' > "$1/src/pack.cyr"
}
OPEN='  box_helper, a name of this package (every target)'
fold box 'fn box_kept(n): i64 { return n + 1; }
fn box_helper(n): i64 { return box_kept(n) * 2; }
const BOX_ROOM = 4;
fn box_pack(n): i64 { return box_helper(n) + BOX_ROOM; }'
P="$W/box"; mkbox "$P" box ''
rc=0; run "$P" distlib blocks > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] || fail "R13: the filed case: distlib blocks exited $rc: $(grep -E 'error' "$W/o" | tail -1)"
grep -qF "$OPEN" "$W/o" || fail "R13: the filed case: the open name is not said"
grep -qF "or a consumer includes dist/box.cyr first" "$W/o" || fail "R13: the filed case: the way out is not said"
[ -f "$P/dist/box-blocks.deps" ] || fail "R13: no dist/box-blocks.deps"
[ -z "$(leaves "$P/dist/box-blocks.deps")" ] || fail "R13: dist/box-blocks.deps names: $(leaves "$P/dist/box-blocks.deps" | tr '\n' ' ')"
rc=0; run "$P" distlib --all > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && [ "$(grep -cF "$OPEN" "$W/o")" = 1 ] || fail "R13: distlib --all (exit $rc) says the open name $(grep -cF "$OPEN" "$W/o") times, want once"
rc=0; run "$P" distlib --check > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qx '  current: dist/box-blocks.cyr' "$W/o" || fail "R13: distlib --check after --all does not read dist/box-blocks.cyr current (exit $rc)"
[ "$FAIL" = "$x" ] && echo "  ok R13: a name that a profile leaves open is said, though lib/box.cyr, the package's own fold, defines it; no leaf 'box'"
x=$FAIL
# the base bundle, and the package's other profile: box_extra is in the fold of [lib.more] alone
fold box-more 'fn box_extra(n): i64 { return n; }'
B="$W/box2"; mkbox "$B" box '[lib.more]
modules = ["src/more.cyr"]
'
printf 'fn box_extra(n): i64 { return n; }\n' > "$B/src/more.cyr"
printf 'fn box_kept(n): i64 { return box_extra(n); }\nfn box_helper(n): i64 { return box_kept(n) * 2; }\n' > "$B/src/kept.cyr"
rc=0; run "$B" distlib > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && grep -qF '  box_extra, a name of this package (every target)' "$W/o" && [ -z "$(leaves "$B/dist/box.deps")" ] \
    || fail "R13b: the base bundle takes lib/box-more.cyr, its own profile's fold, for a leaf (exit $rc): $(leaves "$B/dist/box.deps" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok R13b: nor is lib/box-more.cyr, the fold of its own [lib.more], a leaf of its base bundle"
x=$FAIL
# what stays a leaf: another package's fold of a longer name, and a stdlib file that the package is named like
fold box-tools 'fn box_helper(n): i64 { return n; }'
for d in "$H/lib" "$H/versions/$VER/lib"; do rm "$d/box.cyr"; done
rc=0; run "$P" distlib blocks > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && [ "$(leaves "$P/dist/box-blocks.deps")" = box-tools ] || fail "R13c: another package's fold, box-tools, is no leaf (exit $rc): $(leaves "$P/dist/box-blocks.deps" | tr '\n' ' ')"
Q="$W/vec"; mkbox "$Q" vec ''
printf 'fn box_pack(n): i64 { var v = vec_new(); return vec_len(v) + n; }\n' > "$Q/src/pack.cyr"
rc=0; run "$Q" distlib blocks > "$W/o" 2>&1 || rc=$?
[ "$rc" = 0 ] && [ "$(leaves "$Q/dist/vec-blocks.deps")" = vec ] || fail "R13c: the stdlib's vec is no leaf of a package named vec (exit $rc): $(leaves "$Q/dist/vec-blocks.deps" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok R13c: box-tools, another package's fold, and the stdlib's own vec beside a package named vec stay leaves"

[ "$FAIL" = 0 ] || { echo "FAIL: $G ($FAIL)"; exit 1; }
echo "PASS: $G"
