#!/bin/sh
# Gate: a named dep's THIN PROFILE of a package the consumer declares as a stdlib leaf is not
# vendored and not auto-included — the fold is the package, and the build succeeds on it alone
# (6.6.11, S2).
#
# THE DEFECT. bote declares the stdlib leaf `sigil` (the monolith fold) and depends on libro,
# whose `[deps.sigil]` is the thin `dist/sigil-mldsa.cyr` plus `src/{sha_ni,sha256,hex}.cyr`.
# The resolver vendored both into one unit — `_dep_refuse_stdlib_clobber` only caught an
# artifact named exactly `lib/sigil.cyr` — so the build carried 233 `duplicate fn` warnings
# while the two sigil versions matched, and FAILED (compiler exit 1, five arity errors) once the
# 6.6.10 fold moved to 3.13.4 while libro's thin profile stayed at 3.12.18.
#
# The fixture is libro-shaped and BUILDS (a resolve alone would not catch the second half — a
# file dropped from the vendor step but left in the auto-include list is a missing include):
#   thinsig/  package "sigil": dist/sigil-mldsa.cyr + src/hexz.cyr; the profile redefines the
#             fold's `sha256_bsig0` with a DIFFERENT ARITY (and a 0 result), as 3.12.18 vs
#             3.13.4 did
#   librox/   depends on [deps.sigil] = thinsig's two modules; dist/librox.cyr calls the fold's
#             `sha256_bsig0(1)` with the fold's arity (non-zero only from the fold)
#   consumer/ declares stdlib `sigil` (+ libro's stdlib list) and [deps.librox]
# Axes:
#   1. `cyrius deps` succeeds, names the kept fold, and vendors neither profile file
#      (lib/sigil-mldsa.cyr, lib/sigil_hexz.cyr); lib/sigil.cyr is the snapshot's.
#   2. `cyrius build` succeeds: no `duplicate fn`, no missing include, and the program runs.
#   3. a stale lib/sigil-mldsa.cyr from an earlier resolution is removed, not locked.
#   4. ANTI-VACUOUS: with `sigil` NOT declared as a stdlib leaf, the thin profile IS vendored.
#   5. (6.7.22) A PACKAGE MAY FOLD AS TWO FILES. lib/bayan.cyr carries no PDF since bayan 1.11.6 (D5);
#      lib/bayan-pdf.cyr does, so "the fold is the package" is false for a dep's bayan-pdf module: the
#      STDLIB's lib/bayan-pdf.cyr is brought in and included in its place, one copy, and the note says
#      so. The fixture's dep copy answers -7 where the stdlib's answers a handle. Shapes: the leaf
#      `bayan`, `bayan` + `bayan-pdf`, and `bayan-pdf` alone, each with the dep's dist/bayan-pdf.cyr,
#      src/pdf.cyr, modular `pdf` and src/pdf_flow.cyr (a PIECE of the profile: the stem bayan_pdf_flow
#      resolves to bayan-pdf); a dist/bayan-pdf-flow.cyr, the piece spelled with '-'; a stale dep copy is
#      replaced; `--verify` stays green.
#   6. (6.7.22) `bayan-pdf` in [deps] stdlib: deps, the lock and `lib sync` carry the file, and a program
#      that calls bayan_pdf_new with `bayan` alone is refused with the hint naming 'bayan-pdf'.
# MUTATION (6.7.22, measured; CYRIUS_BIN names the CLI graded): a CLI built before the fix -> 14 RED in axis 5,
# all twelve shapes, the '-' row and the relock row (the function undefined with `bayan` alone;
# lib/bayan-pdf.cyr deleted with both declared; two copies, the dep's running, with `bayan-pdf` alone and
# src/ or modular); the profile never looked up in the snapshot (`_dep_snapshot_profile` returning 0) -> the
# same fourteen; its loop trying the whole stem only (`e = e - 1;` made `e = 0;`) -> 4 RED, the three
# src/pdf_flow.cyr shapes and the '-' row; '-' no longer ending a piece (`c == 45` dropped) -> the '-' row RED.
#   7. (6.8.5, D1) THE ORDER OF THE TABLES DOES NOT DECIDE. The rule was asked as a module was copied, of the leaves
#      copied so far; a fold a later table's .deps or `requires` brought came after the profile, and both were compiled
#      (docs/development/issues/archived/2026-12-25-yeo-cy-test-deps-table-order-vendors-a-thin-profile-beside-its-fold.md). Every
#      order and way in resolves to one fold: a later .deps, a later `requires`, a leaf that includes the fold, a
#      dependency's manifest, `modular`, `git`, bayan's second file. Each program also needs an enum value of the
#      package AHEAD of the dep that computes with it, so the fold must land where the profile stood. A fold that a leaf
#      takes in on SOME targets is in the compile on every one, and stays in reach of what that leaf does with it: a
#      listed include is the one that counts, so listed behind that leaf the fold is missing inside it. What the fold needs
#      can be a directory family (`unicode`).
#   8. (6.8.5, a8) A bundle a table pins WHOLE (dist/zfold.cyr) and a fold that comes later: lib/zfold.cyr is the
#      stdlib's file, as in the other order, and a note says so; with the same bytes there is nothing to say. In both
#      cases the leaves that the stdlib's file needs are ahead of it, and a leaf that another file takes in only on its
#      own target (`zpeer_cx`) is not in the compile of this one. A leaf that is only NAMED like a piece (`zpeer_own`; the
#      stdlib's `thread_local`, `hashmap_fast`, `chrono_tz`, `ws_server`) is.
#   9. (6.8.5, a8) THE TEST SCOPE. A leaf of [test] stdlib, a test.cyml's, or one a `scope = "test"` dep brings is in some
#      compiles only: those get the fold in the profile's place, every other keeps the profile, and lib/ holds both. A
#      test-scope profile gives way whole to a leaf every test has, and stays for the tests a test.cyml's leaf misses.
#      The tests alone put a fold ahead of a leaf of [deps] that takes it in on some targets: the build has it inside.
#      The units of one directory have one list, which is made once.
# MUTATION (6.8.5, programs/dev/mutate.cyr runs these): nothing judged again; a `modules` file, or a `modular` one, not
# recorded; the stdlib's second file dropped from the includes with the dep's; one pass, not from the start again; the
# place of a leaf that stands in: the end, not the module's; moved though the compile has it; behind a leaf that takes
# it in on some targets; without what it needs; what it needs not read from the list that names it, from the leaf that
# takes it in, from that one's list, or from under the same `#if`, or a directory family in it passed over; a listed
# file taken for one that is in the compile where another includes it; another target's piece taken along, or listed; a
# file taken for a piece by its name, or though the other one includes it on every target; two leaves that include each
# other read for ever; a dependency taken for the stdlib's by its name; a leaf in the compile on another target taken
# for one that is in this; the dep's entry kept, or the leaf's own not made; axis 8's note not said, or said of the same
# bytes, or the same bytes left in place; the leaf a refused or a replaced bundle stands for not listed; axis 9's units
# not judged, the test scope's own modules not judged again, a test.cyml's leaf taken for every test's, the unit's own
# list not read, that list made anew for each unit, or another directory's taken for it, a fold that a leaf of [deps]
# takes in listed behind it; the snapshot asked for where no leaf is used.
# mutant: judged_once cbt/deps/resolve.cyr _deps_resolve "errors = errors + _dep_judge_vendored(0);" => "_dep_stand_settle(_dep_find_stdlib_dir(), 0 - 1);" -> "table order, the profile's table first, a later .deps brings the fold"
# mutant: module_unrecorded cbt/deps/named.cyr _process_named_deps "_dep_vend_add(dep_name, dst, wdst, mod_path);" => "" -> "table order, a later `requires` brings the fold"
# mutant: modular_unrecorded cbt/deps/submodule.cyr _dep_pull_submodule "_dep_vend_add(pkg, dst_full, wdst, submod);" => "" -> "table order, a `modular` profile"
# mutant: second_file_dropped cbt/deps/stdlib.cyr _dep_keep_fold_over_profile "    _dep_list_leaf(owner);\n" => "    if (prof == 0) { _dep_list_leaf(owner); }\n" -> "first and a later .deps with bayan"
# mutant: one_pass cbt/deps/stdlib.cyr _dep_judge_vendored "        i = 0;\n" => "        i = i - 1;\n" -> "table order, the file that stands in for a later module includes the fold"
# mutant: placed_last cbt/deps/stdlib.cyr _dep_incs_ahead "_dep_vec_insert(v, at, inc);" => "_dep_vec_insert(v, vec_len(v), inc);" -> "table order, the profile's table first, a later .deps brings the fold"
# mutant: always_moved cbt/deps/stdlib.cyr _dep_incs_ahead "if (_dep_leaf_reached(root, leaf, v, at, under) == 1) {" => "if (vec_len(busy) > 0 && _dep_leaf_reached(root, leaf, v, at, under) == 1) {" -> "table order, the profile's table last, behind the dep that needs its enum"
# mutant: behind_the_taker cbt/deps/stdlib.cyr _dep_incs_ahead "if (by >= 0) { at = by; }" => "" -> "table order, a leaf that includes the fold on this target and uses it, the profile's table last"
# mutant: needs_unasked cbt/deps/stdlib.cyr _dep_incs_ahead "_dep_leaf_needs(root, leaf, v);" => "vec_new();" -> "table order, the profile's table first, a later .deps brings the fold"
# mutant: list_unread cbt/deps/leaves.cyr _dep_pull_leaves "_dep_list_note(dep_name, leaf);" => "" -> "table order, a leaf that includes the fold on another target, the profile, then a .deps with the fold"
# mutant: taker_unread cbt/deps/stdlib.cyr _dep_leaf_needs "if (by >= 0) {" => "if (0 == 1) {" -> "table order, a leaf that includes the fold on this target and uses it, the profile's table last"
# mutant: takers_list_unread cbt/deps/stdlib.cyr _dep_leaf_needs "if (_dep_list_before(e) != 0) {" => "if (0 == 1) {" -> "table order, the file that stands in for a later module includes the fold"
# mutant: same_if_unread cbt/deps/stdlib.cyr _dep_leaves_ahead "var ok = _dep_arms_in(vec_get(arms, k), vec_get(arms, i));" => "var ok = 0; if (vec_len(vec_get(arms, k)) == 0) { ok = 1; }" -> "table order, a leaf that includes the fold and what it needs under one #if"
# mutant: listed_unread cbt/deps/stdlib.cyr _dep_leaf_reached "_dep_leaves_listed(v, n, vec_len(v), 0, vec_new())" => "0" -> "table order, a leaf that includes the fold on every target, the profile, then a .deps with the fold"
# mutant: family_unopened cbt/deps/stdlib.cyr _dep_leaf_needs "    ahead = _dep_families_open(root, ahead, listed);\n" => "" -> "table order, the fold needs a directory family, the profile's table first"
# mutant: taken_unread cbt/deps/stdlib.cyr _dep_leaf_needs "if (_dep_list_has(taken, vec_get(listed, i)) == 1) {" => "if (0 == 1) {" -> "a pinned bundle, one that takes in the fold a later table names"
# mutant: piece_along cbt/deps/stdlib.cyr _dep_leaves_ahead "_dep_leaf_piece(root, a) == 1" => "0 == 1" -> "table order, a leaf that includes the fold on another target, behind that target's piece of a leaf"
# mutant: piece_listed cbt/deps/stdlib.cyr _dep_list_leaf "if (_dep_leaf_piece(_dep_find_stdlib_dir(), leaf) == 1) { return 0; }" => "" -> "another target's piece, a dependency with its name, the table last"
# mutant: piece_by_name cbt/deps/stdlib.cyr _dep_leaf_piece "_dep_leaf_inc_if(root, head, leaf) == 1" => "file_exists(_cyr_path(root, head)) == 1" -> "no piece of the file it is named after, zpeer_own, its table first, a later .deps names it"
# mutant: piece_everywhere cbt/deps/stdlib.cyr _dep_leaf_inc_if "if (vec_len(vec_get(arms, k)) == 0) { return 0; }" => "" -> "no piece of the file it is named after, zpeer_all, its table first, a later leaf includes it on another target"
# mutant: mutual_unread cbt/deps/stdlib.cyr _dep_leaves_ahead "if (hit == 0 && _dep_list_has(done, nm) == 0) {" => "if (hit == 0) {" -> "table order, a leaf that includes the fold on this target, behind one that includes it back"
# mutant: name_asked cbt/deps/stdlib.cyr _dep_inc_is_std "return _dep_stdlib_seen_has(stem);" => "return file_exists(_cyr_path(_dep_find_stdlib_dir(), stem));" -> "table order, a dependency called like a leaf that includes the fold, and is none here"
# mutant: if_unread cbt/deps/stdlib.cyr _dep_leaf_reached "_dep_leaf_closure(root, q, 0, " => "_dep_leaf_closure(root, q, 1, " -> "table order, a leaf that includes the fold on another target, the profile's table last"
# mutant: dep_entry_kept cbt/deps/stdlib.cyr _dep_incs_give_way "if (at >= 0) { vec_remove(_dep_includes, at); }" => "" -> "another target's piece, a dependency's module there, its table first"
# mutant: own_entry_lost cbt/deps/stdlib.cyr _dep_push_include_once "have = have - 1;" => "have = have + 0;" -> "another target's piece, named by a table itself"
# mutant: replaced_unsaid cbt/deps/stdlib.cyr _dep_judge_vendored "if (over == 1) { _dep_say_replaced(r); }" => "" -> "a pinned bundle, a later .deps brings the fold: replaced, and said"
# mutant: same_bytes_said cbt/deps/stdlib.cyr _dep_copy_stdlib_recursive "_dep_vend_over(dst_full, 1 + cr);" => "_dep_vend_over(dst_full, 1);" -> "a pinned bundle, with the stdlib's own bytes, its table first: nothing said"
# mutant: same_bytes_in_place cbt/deps/stdlib.cyr _dep_copy_stdlib_recursive "if (cr != 1) { _dep_vend_over" => "if (cr == 0) { _dep_vend_over" -> "a pinned bundle, with the stdlib's own bytes, its table first: nothing said"
# mutant: replaced_unlisted cbt/deps/stdlib.cyr _dep_judge_vendored "                _dep_list_leaf(_dep_lib_dst_stem(dst));\n" => "" -> "a pinned bundle, a later leaf includes the fold on another target"
# mutant: refused_unlisted cbt/deps/named.cyr _process_named_deps "_dep_list_leaf(_cl_stem);" => "" -> "a pinned bundle, an earlier leaf includes the fold on another target"
# mutant: snapshot_wanted cbt/deps/stdlib.cyr _dep_judge_vendored "if (_dep_leaf_none() == 1) { return 0; }" => "" -> "test scope, a project with no leaf, and no snapshot of its pin"
# mutant: snapshot_wanted_by_a_unit cbt/deps/stdlib.cyr _dep_test_unit_incs " || _dep_leaf_none() == 1" => "" -> "test scope, a project with no leaf, and no snapshot of its pin"
# mutant: units_unjudged cbt/deps/resolve.cyr _deps_test_scope "    errs = errs + _dep_judge_test_units();\n" => "" -> "test scope, [test] stdlib brings the fold"
# mutant: unit_keeps_both cbt/manifest.cyr _tc_incs_for "    _tc_cur_all = _dep_test_unit_incs(ls, out);\n" => "" -> "test scope, a test dependency's .deps brings the fold"
# mutant: test_judged_once cbt/deps/resolve.cyr _deps_test_scope "    errs = errs + _dep_judge_vendored(1);\n" => "    _dep_stand_settle(_dep_find_stdlib_dir(), 0 - 1);\n" -> "test scope, the profile and the later .deps both of the test scope"
# mutant: directory_for_all cbt/deps/resolve.cyr _deps_test_scope "every = _tc_manifest_leaves();" => "every = leaves;" -> "test scope, a test.cyml's leaf and a test-scope profile"
# mutant: every_unit cbt/deps/stdlib.cyr _dep_test_unit_incs "        if (owner == 0) { continue; }\n" => "        if (owner == 0) { owner = load64(r + _VD_DEP); }\n" -> "test scope, a test.cyml's leaf: the tests elsewhere keep the profile"
# mutant: unit_list_unread cbt/deps/stdlib.cyr _dep_test_unit_incs "    vec_push(_dep_lists, ls);\n" => "" -> "test scope, [test] stdlib brings the fold"
# mutant: list_made_anew cbt/deps/stdlib.cyr _dep_test_unit_incs "if (had >= 0) { return vec_get(_dep_unit_all, had); }" => "" -> "test scope, one list for the units of a directory"
# mutant: any_list_taken cbt/deps/stdlib.cyr _dep_unit_index "if (vec_len(had) != vec_len(ls)) { k = 0 - 1; }" => "if (vec_len(had) != vec_len(ls)) { return i; }" -> "test scope, a test.cyml's leaf: the tests elsewhere keep the profile"
# mutant: behind_the_builds_leaf cbt/deps/stdlib.cyr _dep_incs_ahead "vec_push(_dep_test_ahead, leaf);" => "vec_push(v, _cyr_path(\"lib\", leaf));" -> "test scope, a leaf of [deps] includes the fold on this target and uses it, a test-scope profile"
# Exit 77 when it could not run (no compiler, no CLI, no stdlib to stage), or not all of it (no /proc for axis 9's memory).
# PREMISE (6.7.21, test-suite pass B): axis 2's program exits 42 on the fold's sha256_bsig0 (it
# exited 0) and must be a non-empty ELF: a compiler that accepted everything and emitted NOTHING
# passed (the CLI wrote an empty app, which ran as an empty shell script and exited 0). MUTATION
# (measured): scripts/stub-sweep.sh's stub A (accepts all, emits nothing) and stub B (refuses all)
# -> RED; build/cycc -> green. CHANGELOG [6.7.21]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
CY=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
VER=$(cat "$ROOT/VERSION")
[ -x "$CC" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no compiler at $CC"; exit 77; }
[ -x "$CY" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no CLI at $CY"; exit 77; }
[ -f "$ROOT/lib/sigil.cyr" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no lib/sigil.cyr in the tree"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: deps_stdlib_profile_not_vendored: mktemp -d failed"; exit 1; }
trap 'rm -rf "$W"' EXIT
fails=0; skipped=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# A hermetic home: the tree's lib/ as the pinned snapshot, and the CLI beside its compiler.
mkdir -p "$W/home/versions/$VER" "$W/home/bin"
cp -R "$ROOT/lib" "$W/home/versions/$VER/lib" && cp "$CY" "$W/home/bin/cyrius" && cp "$CC" "$W/home/bin/cycc" \
    && chmod +x "$W/home/bin/cyrius" "$W/home/bin/cycc" \
    || { echo "SKIP: deps_stdlib_profile_not_vendored: could not stage the hermetic home"; exit 77; }
CLI="$W/home/bin/cyrius"

mkdir -p "$W/thinsig/dist" "$W/thinsig/src" "$W/librox/dist" "$W/consumer/src"
printf '[package]\nname = "sigil"\nversion = "3.12.18"\n' > "$W/thinsig/cyrius.cyml"
printf '# thin profile (an older sigil)\nfn sha256_bsig0(a, b, c): i64 { return 0; }\n' > "$W/thinsig/dist/sigil-mldsa.cyr"
printf 'fn thin_hexz(x): i64 { return x; }\n' > "$W/thinsig/src/hexz.cyr"
cat > "$W/librox/cyrius.cyml" <<EOF
[package]
name = "librox"
version = "1.0.0"

[deps.sigil]
path = "../thinsig"
modules = ["dist/sigil-mldsa.cyr", "src/hexz.cyr"]
EOF
printf 'fn librox_do(): i64 { return sha256_bsig0(1); }\n' > "$W/librox/dist/librox.cyr"
# bote's own stdlib list up to sigil — what the sigil fold needs in scope.
LEAVES='"string", "fmt", "alloc", "vec", "str", "slice", "syscalls", "io", "args", "assert", "hashmap", "bayan", "fnptr", "chrono", "tagged", "freelist", "thread", "atomic", "sync", "thread_local", "sakshi", "ct", "keccak", "random"'
mkcons() {  # mkcons <with-sigil-leaf: yes|no>
    if [ "$1" = yes ]; then ST="$LEAVES, \"sigil\""; else ST="$LEAVES"; fi
    cat > "$W/consumer/cyrius.cyml" <<EOF
[package]
name = "consumer"
version = "0.1.0"
cyrius = "$VER"

[deps]
stdlib = [$ST]

[deps.librox]
path = "../librox"
modules = ["dist/librox.cyr"]
EOF
}
printf 'fn main(): i64 {\n    var r = librox_do();\n    if (r == 0) { return 1; }\n    return 42;\n}\nsyscall(60, main());\n' > "$W/consumer/src/main.cyr"
run() { ( cd "$W/consumer" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 "$CLI" "$@" 2>&1 ); }

# ── axis 1: the resolve keeps the fold and vendors no profile file ─────────────────────
mkcons yes
O1=$(run deps); R1=$?
[ "$R1" = 0 ] && ok "cyrius deps succeeds (rc 0)" || bad "cyrius deps failed (rc $R1): $(echo "$O1" | tail -3)"
[ -f "$W/consumer/lib/sigil-mldsa.cyr" ] && bad "lib/sigil-mldsa.cyr was vendored beside the stdlib fold" || ok "lib/sigil-mldsa.cyr not vendored"
[ -f "$W/consumer/lib/sigil_hexz.cyr" ] && bad "lib/sigil_hexz.cyr was vendored beside the stdlib fold" || ok "lib/sigil_hexz.cyr not vendored"
cmp -s "$W/consumer/lib/sigil.cyr" "$ROOT/lib/sigil.cyr" && ok "lib/sigil.cyr is the snapshot's fold" \
    || bad "lib/sigil.cyr is not the snapshot's fold"
echo "$O1" | grep -q "\[deps.sigil\] dist/sigil-mldsa.cyr not vendored" && ok "the kept fold is named" \
    || bad "no note names the skipped profile module: $(echo "$O1" | tail -3)"

# ── axis 2: the build succeeds on the fold alone ───────────────────────────────────────
O2=$(run build src/main.cyr "$W/consumer/app"); R2=$?
[ "$R2" = 0 ] && ok "cyrius build succeeds (rc 0)" || bad "cyrius build failed (rc $R2): $(echo "$O2" | grep -iE 'error|duplicate' | head -3)"
echo "$O2" | grep -q 'duplicate fn' && bad "the build still carries duplicate fns: $(echo "$O2" | grep 'duplicate fn' | head -2)" || ok "no duplicate fn"
echo "$O2" | grep -qiE 'not found|cannot open|missing include' && bad "a missing include: $(echo "$O2" | grep -iE 'not found|cannot open|missing include' | head -2)" || ok "no missing include"
if [ "$R2" = 0 ]; then
    if [ "$(head -c 4 "$W/consumer/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" != 7f454c46 ]; then
        bad "premise: the build exited 0 but app is not an ELF ($(wc -c < "$W/consumer/app" 2>/dev/null || echo 0) bytes)"
    else
        RA=0; "$W/consumer/app" || RA=$?
        [ "$RA" = 42 ] && ok "the program runs on the fold's sha256_bsig0 (exit 42)" || bad "the program exited $RA, want 42 (1 = it ran the thin profile's sha256_bsig0)"
    fi
fi

# ── axis 3: a stale profile copy from an earlier resolution is removed ─────────────────
cp "$W/thinsig/dist/sigil-mldsa.cyr" "$W/consumer/lib/sigil-mldsa.cyr"
O3=$(run deps); R3=$?
[ "$R3" = 0 ] && [ ! -f "$W/consumer/lib/sigil-mldsa.cyr" ] && ok "a stale lib/sigil-mldsa.cyr is removed" \
    || bad "a stale lib/sigil-mldsa.cyr survived the resolve (rc $R3)"
grep -q 'sigil-mldsa' "$W/consumer/cyrius.lock" 2>/dev/null && bad "cyrius.lock still lists sigil-mldsa" || ok "cyrius.lock does not list it"

# ── axis 4: ANTI-VACUOUS — no stdlib `sigil`, and the thin profile IS the package ──────
rm -rf "$W/consumer/lib" "$W/consumer/cyrius.lock"
mkcons no
O4=$(run deps); R4=$?
[ "$R4" = 0 ] && [ -f "$W/consumer/lib/sigil-mldsa.cyr" ] && [ -f "$W/consumer/lib/sigil_hexz.cyr" ] \
    && ok "without the stdlib leaf the thin profile is vendored (the fixture exercises the path)" \
    || bad "without the stdlib leaf the thin profile was not vendored (rc $R4): $(echo "$O4" | tail -3)"

# ── axis 5: the package's second file — the stdlib's lib/bayan-pdf.cyr stands in for a dep's ────────
mkdir -p "$W/bayan/dist/bayan" "$W/bayan/src" "$W/libx/dist"
printf '[package]\nname = "bayan"\nversion = "1.11.2"\n' > "$W/bayan/cyrius.cyml"
printf '# a dep copy of the PDF profile\nfn bayan_pdf_new(): i64 { return 0 - 7; }\n' > "$W/bayan/dist/bayan-pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/src/pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/dist/bayan/pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/src/pdf_flow.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/dist/bayan-pdf-flow.cyr"
printf 'pdf = []\n' > "$W/bayan/dist/bayan/index.cyml"
printf 'fn libx_do(): i64 { return bayan_pdf_new(); }\n' > "$W/libx/dist/libx.cyr"
C5="$W/cons5"
run5() { ( cd "$C5" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 "$CLI" "$@" 2>&1 ); }
cons5() {  # cons5 <extra stdlib leaves> <with the dep: yes|no>
    rm -rf "$C5"; mkdir -p "$C5/src"
    printf '[package]\nname = "cons5"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["syscalls", "alloc", "string", %s]\n' \
        "$VER" "$1" > "$C5/cyrius.cyml"
    call=bayan_pdf_new
    if [ "$2" = yes ]; then
        printf '\n[deps.libx]\npath = "../libx"\nmodules = ["dist/libx.cyr"]\n' >> "$C5/cyrius.cyml"
        call=libx_do
    fi
    printf 'fn main(): i64 {\n    alloc_init();\n    var d = %s();\n    if (d == 0 - 7) { return 7; }\n    if (d == 0) { return 1; }\n    return 42;\n}\nsyscall(60, main());\n' \
        "$call" > "$C5/src/main.cyr"
}
# shape5 <label> <stdlib leaves> <the dep's selection line>: resolve, build, run; one verdict
shape5() {
    printf '[package]\nname = "libx"\nversion = "1.0.0"\n\n[deps.bayan]\npath = "../bayan"\n%s\n' "$3" > "$W/libx/cyrius.cyml"
    cons5 "$2" yes
    why=""
    OD=$(run5 deps) || why="$why deps failed;"
    cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" || why="$why lib/bayan-pdf.cyr is not the stdlib's;"
    for c in bayan_pdf bayan_pdf_flow bayan-pdf-flow; do
        [ ! -e "$C5/lib/$c.cyr" ] || why="$why the dep's copy was vendored as lib/$c.cyr;"
    done
    [ "$(grep -cE 'lib/bayan[-_]pdf([-_]flow)?\.cyr' "$C5/cyrius.lock" 2>/dev/null)" = 1 ] || why="$why cyrius.lock does not hold one PDF line;"
    echo "$OD" | grep -q 'not vendored — the stdlib ships it as lib/bayan-pdf.cyr' || why="$why no note names the stdlib's file;"
    OB=$(run5 build src/main.cyr "$C5/app") || why="$why build: $(echo "$OB" | grep -m1 -E 'undefined|^error');"
    ! echo "$OB" | grep -qE 'duplicate fn|cannot open|toolchain.s copy' || why="$why $(echo "$OB" | grep -m1 -E 'duplicate fn|cannot open|toolchain.s copy');"
    RA=none
    if [ "$(head -c 4 "$C5/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C5/app" || RA=$?; fi
    [ "$RA" = 42 ] || why="$why the program exited $RA, want 42 (7 = the dep's copy ran);"
    run5 deps --verify > /dev/null || why="$why deps --verify failed;"
    if [ -z "$why" ]; then ok "bayan-pdf, $1: the stdlib's one copy, noted, locked, and it runs"; else bad "bayan-pdf, $1:$why"; fi
}
for leaves in '"bayan"' '"bayan", "bayan-pdf"' '"bayan-pdf"'; do
    l=$(echo "$leaves" | tr -d '"')
    shape5 "leaves $l + a dep's dist/bayan-pdf.cyr" "$leaves" 'modules = ["dist/bayan-pdf.cyr"]'
    shape5 "leaves $l + a dep's src/pdf.cyr" "$leaves" 'modules = ["src/pdf.cyr"]'
    shape5 "leaves $l + a dep's modular pdf" "$leaves" 'modular = ["pdf"]'
    shape5 "leaves $l + a dep's src/pdf_flow.cyr" "$leaves" 'modules = ["src/pdf_flow.cyr"]'
done
shape5 "leaves bayan + a dep's dist/bayan-pdf-flow.cyr" '"bayan"' 'modules = ["dist/bayan-pdf-flow.cyr"]'
# no bayan leaf at all: the dep's copy IS the package's (anti-vacuous); then the leaf is added over it
printf '[package]\nname = "libx"\nversion = "1.0.0"\n\n[deps.bayan]\npath = "../bayan"\nmodules = ["dist/bayan-pdf.cyr"]\n' > "$W/libx/cyrius.cyml"
cons5 '"vec"' yes
run5 deps > /dev/null
cmp -s "$C5/lib/bayan-pdf.cyr" "$W/bayan/dist/bayan-pdf.cyr" && ok "with no bayan leaf the dep's bayan-pdf is vendored (the fixture exercises the path)" \
    || bad "with no bayan leaf the dep's bayan-pdf was not vendored"
sed -i 's/"vec"\]/"bayan"]/' "$C5/cyrius.cyml"
run5 deps --relock > /dev/null
cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" && ok "the leaf bayan added (--relock): the stale dep copy is the stdlib's file now" \
    || bad "the leaf bayan added (--relock): lib/bayan-pdf.cyr is still the dep's copy"

# ── axis 6: the leaf `bayan-pdf` itself, and the hint for a program that lacks it ───────────────────
cons5 '"bayan", "bayan-pdf"' no
why=""
run5 deps > /dev/null || why="$why deps failed;"
grep -q '  lib/bayan-pdf\.cyr$' "$C5/cyrius.lock" 2>/dev/null || why="$why not in cyrius.lock;"
run5 build src/main.cyr "$C5/app" > /dev/null || why="$why build failed;"
RA=0; "$C5/app" || RA=$?; [ "$RA" = 42 ] || why="$why the program exited $RA, want 42;"
rm -rf "$C5/lib"; run5 lib sync > /dev/null; cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" || why="$why lib sync did not bring it;"
[ -z "$why" ] && ok "[deps] stdlib \"bayan-pdf\": deps, the lock, build and lib sync carry lib/bayan-pdf.cyr" || bad "[deps] stdlib \"bayan-pdf\":$why"
cons5 '"bayan"' no
OH=$(run5 build src/main.cyr "$C5/app") && bad "a program that calls bayan_pdf_new with the leaf bayan alone built" \
    || { echo "$OH" | grep -q "hint: 'bayan_pdf_new' is defined by stdlib leaf 'bayan-pdf'" && ok "bayan_pdf_new with the leaf bayan alone: refused, and the hint names 'bayan-pdf'" \
        || bad "bayan_pdf_new with the leaf bayan alone: no hint names 'bayan-pdf': $(echo "$OH" | tail -2)"; }

# ── axis 7 (6.8.5): the ORDER of the tables does not decide ─────────────────────────────────────────
# Three leaves of this home's own, so that each row controls what they hold: `zfold` (the fold; its pick takes three)
# needs `zneed` ahead of it, and `ztop` includes both and uses the fold's enum itself. The dep `zfold` ships thin copies whose pick takes two; `mid`
# needs an enum value of the package AHEAD of itself, as it had it from the thin copy; `user` calls the fold and says so
# in its .deps. Exit 42 = the fold's pick (40) and mid's enum (2).
HL="$W/home/versions/$VER/lib"
printf 'enum ZN { ZN_ONE = 1 }\n' > "$HL/zneed.cyr"
printf 'enum ZF { ZF_ONE = ZN_ONE }\nfn zfold_pick(c, a, b): i64 { if (c == 1) { return a; } return b; }\n' > "$HL/zfold.cyr"
printf 'include "lib/zneed.cyr"\ninclude "lib/zfold.cyr"\nenum ZT { ZT_ONE = ZF_ONE }\nfn ztop_id(x): i64 { return x; }\n' > "$HL/ztop.cyr"
printf '# a leaf of its own, spelled like a piece of zfold\n' > "$HL/zfold_piece.cyr"
A7="$W/a7"
pkg7() { mkdir -p "$A7/$1/dist" "$A7/$1/src"; printf '[package]\nname = "%s"\nversion = "1.0.0"\n' "$1" > "$A7/$1/cyrius.cyml"; }
for k in zfold mid user bare toper outer; do pkg7 "$k"; done
printf 'enum ZF { ZF_ONE = 1 }\nfn zfold_pick(a, b): i64 { return 9; }\n' > "$A7/zfold/dist/zfold-mini.cyr"
printf 'enum ZF { ZF_ONE = 1 }\nfn zfold_pick(c, a, b): i64 { return 9; }\n' > "$A7/zfold/dist/zfold-same.cyr"
cp "$A7/zfold/dist/zfold-mini.cyr" "$A7/zfold/src/piece.cyr"
mkdir -p "$A7/zfold/dist/zfold"; cp "$A7/zfold/dist/zfold-mini.cyr" "$A7/zfold/dist/zfold/mini.cyr"; printf 'mini = []\n' > "$A7/zfold/dist/zfold/index.cyml"
printf 'enum MID { MID_TWO = ZF_ONE + 1 }\nfn mid_two(): i64 { return MID_TWO; }\n' > "$A7/mid/dist/mid.cyr"
printf 'fn user_do(): i64 { return zfold_pick(1, 40, 9) + mid_two(); }\n' > "$A7/user/dist/user.cyr"
cp "$A7/user/dist/user.cyr" "$A7/bare/dist/bare.cyr"; cp "$A7/user/dist/user.cyr" "$A7/toper/dist/toper.cyr"
printf 'zneed\nzfold\n' > "$A7/user/dist/user.deps"
printf 'ztop\n' > "$A7/toper/dist/toper.deps"
printf 'fn outer_id(x): i64 { return x; }\n' > "$A7/outer/dist/outer.cyr"
tab7() { printf '\n[deps.%s]\npath = "%s"\n%s\n' "$1" "$A7/$1" "$2"; }   # tab7 <dep> <its selection lines>
MINI=$(tab7 zfold 'modules = ["dist/zfold-mini.cyr"]')
MID=$(tab7 mid 'modules = ["dist/mid.cyr"]')
USER=$(tab7 user 'modules = ["dist/user.cyr"]')
NL='
'
printf '%s\n' "$MINI$NL$MID$NL$USER" | sed "s|\"$A7/|\"../|" >> "$A7/outer/cyrius.cyml"   # a dependency's paths are relative
C7="$W/cons7"
run7() { ( cd "$C7" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 "$CLI" "$@" 2>&1 ); }
cons7() {  # cons7 <the tables>: a fresh consumer
    rm -rf "$C7"; mkdir -p "$C7/src"
    printf '[package]\nname = "cons7"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["syscalls"]\n%s\n' "$VER" "$1" > "$C7/cyrius.cyml"
    printf 'fn main(): i64 { return user_do(); }\nsyscall(60, main());\n' > "$C7/src/main.cyr"
}
lock7() { grep -c 'lib/zfold[-_.]' "$C7/cyrius.lock" 2>/dev/null || true; }
# judge7 <label> <times the note is said>: resolve, build, run, verify, resolve again; one verdict
judge7() {
    why=""
    OD=$(run7 deps) || why="$why deps failed: $(echo "$OD" | tail -1);"
    [ "$(echo "$OD" | grep -c "^note: \[deps.zfold\] .* not vendored — 'zfold' is a stdlib leaf here")" = "$2" ] || why="$why the note was not said $2 time(s);"
    for f in "$C7"/lib/zfold[-_]*.cyr; do [ ! -e "$f" ] || why="$why lib/${f##*/} stayed beside the fold;"; done
    cmp -s "$C7/lib/zfold.cyr" "$HL/zfold.cyr" || why="$why lib/zfold.cyr is not the stdlib's;"
    [ "$(lock7)" = 1 ] || why="$why cyrius.lock holds $(lock7) zfold lines, want 1;"
    cp "$C7/cyrius.lock" "$W/lock7" 2>/dev/null
    OB=$(run7 build src/main.cyr "$C7/app") || why="$why build: $(echo "$OB" | grep -m1 -E '^error|undefined' || true);"
    ! echo "$OB" | grep -qE 'duplicate fn|cannot open|toolchain.s copy' || why="$why $(echo "$OB" | grep -m1 -E 'duplicate fn|cannot open|toolchain.s copy');"
    RA=none
    if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
    [ "$RA" = 42 ] || why="$why the program exited $RA, want 42;"
    run7 deps --verify > /dev/null || why="$why deps --verify failed;"
    cmp -s "$C7/cyrius.lock" "$W/lock7" || why="$why the second resolve rewrote cyrius.lock;"
    if [ -z "$why" ]; then ok "table order, $1"; else bad "table order, $1:$why"; fi
}
cons7 "$USER$NL$MINI$NL$MID"; judge7 "the profile's table last" 1
cons7 "$MINI$NL$MID$NL$USER"; judge7 "the profile's table first, a later .deps brings the fold" 1
cons7 "$MINI$NL$USER$NL$MID"; judge7 "the profile's table first, the dep that needs its enum last" 1
cons7 "$USER$NL$MID$NL$MINI"; judge7 "the profile's table last, behind the dep that needs its enum" 1
cons7 "$(tab7 outer 'modules = ["dist/outer.cyr"]')"; judge7 "the same tables in a dependency's manifest" 1
cons7 "$MINI$NL$MID$NL$(tab7 bare 'modules = ["dist/bare.cyr"]
requires = ["zneed", "zfold"]')"; judge7 "a later \`requires\` brings the fold" 1
TOPER=$(tab7 toper 'modules = ["dist/toper.cyr"]')
cons7 "$MINI$NL$MID$NL$TOPER"; judge7 "a later .deps brings a leaf that includes the fold" 1
cons7 "$TOPER$NL$MINI$NL$MID"; judge7 "an earlier .deps brings a leaf that includes the fold" 1
cons7 "$(tab7 zfold 'modules = ["dist/zfold-same.cyr"]')$NL$MID$NL$USER"; judge7 "a profile with the fold's own signature" 1
cons7 "$(tab7 zfold 'modular = ["mini"]')$NL$MID$NL$USER"; judge7 "a \`modular\` profile" 1
cons7 "$(tab7 zfold 'modules = ["dist/zfold-mini.cyr", "src/piece.cyr"]')$NL$MID$NL$USER"; judge7 "two modules of the package" 2
# a project's own dependency called like a stdlib file (`args`), which is no leaf here and needs an enum value of another
# dependency ahead of itself: it is no file of the stdlib, and keeps its place
pkg7 mybase; printf 'enum MB { MB_ONE = 1 }\n' > "$A7/mybase/dist/mybase.cyr"
pkg7 args; printf 'enum AR { AR_TWO = MB_ONE + 1 }\nfn args_two(): i64 { return AR_TWO; }\n' > "$A7/args/dist/args.cyr"
[ -f "$HL/args.cyr" ] || bad "table order, premise: the stdlib has no args.cyr"
OWN=$(tab7 mybase 'modules = ["dist/mybase.cyr"]')$NL$(tab7 args 'modules = ["dist/args.cyr"]')
main_own() { printf 'fn main(): i64 { return user_do() + args_two() - 2; }\nsyscall(60, main());\n' > "$C7/src/main.cyr"; }
cons7 "$MINI$NL$MID$NL$OWN$NL$USER"; main_own; judge7 "a dependency called like a stdlib file that is no leaf here" 1
cons7 "$USER$NL$MINI$NL$MID$NL$OWN"; main_own; judge7 "the same dependency, the profile's table behind the fold's" 1
# what an older CLI left: both copies in lib/ and in cyrius.lock
cons7 "$MINI$NL$MID$NL$USER"
run7 deps > /dev/null; cp "$A7/zfold/dist/zfold-mini.cyr" "$C7/lib/zfold-mini.cyr"
{ echo "$(sha256sum "$C7/lib/zfold-mini.cyr" | cut -d' ' -f1)  lib/zfold-mini.cyr"; cat "$C7/cyrius.lock"; } > "$W/lock7b" && cp "$W/lock7b" "$C7/cyrius.lock"
[ "$(lock7)" = 2 ] || bad "table order, premise: the lock with both copies holds $(lock7) zfold lines"
judge7 "a lib/ and a lock that held both copies" 1
# a leaf that includes the fold on ANOTHER target only: the fold is the package on this one too, in both orders
printf 'include "lib/zneed.cyr"\n#ifdef CYRIUS_TARGET_CX\ninclude "lib/zfold.cyr"\n#endif\nfn zcx_id(x): i64 { return x; }\n' > "$HL/zcx.cyr"
pkg7 cxer; cp "$A7/user/dist/user.cyr" "$A7/cxer/dist/cxer.cyr"; printf 'zcx\n' > "$A7/cxer/dist/cxer.deps"
CXER=$(tab7 cxer 'modules = ["dist/cxer.cyr"]')
cons7 "$CXER$NL$MINI$NL$MID"; judge7 "a leaf that includes the fold on another target, the profile's table last" 1
cons7 "$MINI$NL$MID$NL$CXER"; judge7 "a leaf that includes the fold on another target, the profile's table first" 1
# ... and one that includes it on THIS target and uses its enum: the fold must not leave its place there. `leaf7` writes
# a leaf, a dep whose .deps names it (and calls the fold), and that dep's table in $T7.
leaf7() {  # leaf7 <the leaf, and its dep with an r> <the leaf's text> [<the .deps>] [<what the dep's module says>]
    printf "$2" > "$HL/$1.cyr"; pkg7 "$1r"; printf "${3:-$1\\n}" > "$A7/$1r/dist/$1r.deps"
    if [ -n "${4:-}" ]; then printf "$4" > "$A7/$1r/dist/$1r.cyr"; else cp "$A7/user/dist/user.cyr" "$A7/$1r/dist/$1r.cyr"; fi
    T7=$(tab7 "$1r" "modules = [\"dist/$1r.cyr\"]")
}
NCX='#ifndef CYRIUS_TARGET_CX\n'
leaf7 zcl 'include "lib/zneed.cyr"\n'"$NCX"'include "lib/zfold.cyr"\nenum ZC { ZC_ONE = ZF_ONE }\n#endif\nfn zcl_id(x): i64 { return x; }\n'; CLR=$T7
cons7 "$CLR$NL$MINI$NL$MID"; judge7 "a leaf that includes the fold on this target and uses it, the profile's table last" 1
cons7 "$MINI$NL$MID$NL$CLR"; judge7 "a leaf that includes the fold on this target and uses it, the profile's table first" 1
leaf7 zcn "$NCX"'include "lib/zneed.cyr"\ninclude "lib/zfold.cyr"\nenum ZM { ZM_ONE = ZF_ONE }\n#endif\nfn zcn_id(x): i64 { return x; }\n'
cons7 "$T7$NL$MINI$NL$MID"; judge7 "a leaf that includes the fold and what it needs under one #if" 1
printf 'include "lib/zla.cyr"\nfn zlb_id(x): i64 { return x; }\n' > "$HL/zlb.cyr"
leaf7 zla 'include "lib/zlb.cyr"\ninclude "lib/zneed.cyr"\n'"$NCX"'include "lib/zfold.cyr"\nenum ZL { ZL_ONE = ZF_ONE }\n#endif\n'
cons7 "$T7$NL$MINI$NL$MID"; judge7 "a leaf that includes the fold on this target, behind one that includes it back" 1
printf '#ifdef CYRIUS_TARGET_CX\ninclude "lib/zneed.cyr"\n#endif\nfn zfr_id(x): i64 { return x; }\n' > "$HL/zfr.cyr"
leaf7 zcl "$(cat "$HL/zcl.cyr")\\n" 'zfr\nzcl\n'
cons7 "$T7$NL$MINI$NL$MID"; judge7 "the same behind a leaf that includes what the fold needs on another target" 1
printf 'enum ZX { ZX_ONE = ZX_ONLY_THERE }\n' > "$HL/zpeer_cx.cyr"
printf 'fn zpeer_id(x): i64 { return x; }\n#ifdef CYRIUS_TARGET_CX\ninclude "lib/zpeer_cx.cyr"\n#endif\n' > "$HL/zpeer.cyr"
leaf7 zcz 'include "lib/zneed.cyr"\n#ifdef CYRIUS_TARGET_CX\ninclude "lib/zpeer_cx.cyr"\ninclude "lib/zfold.cyr"\n#endif\nfn zcz_id(x): i64 { return x; }\n'
cons7 "$T7$NL$MINI$NL$MID"; judge7 "a leaf that includes the fold on another target, behind that target's piece of a leaf" 1
# a table further on names the fold itself: listed there it would be missing in the leaf ahead, or have to do without
# what its own list has ahead of it
leaf7 zcy '#ifdef CYRIUS_TARGET_CX\ninclude "lib/zfold.cyr"\n#endif\nfn zcy_id(x): i64 { return x; }\n' 'zcy\n' 'fn zcyr_id(x): i64 { return x; }\n'
cons7 "$T7$NL$MINI$NL$MID$NL$USER"; judge7 "a leaf that includes the fold on another target, the profile, then a .deps with the fold" 1
leaf7 zsu 'include "lib/zneed.cyr"\ninclude "lib/zfold.cyr"\nenum ZS { ZS_ONE = ZF_ONE }\n' 'zsu\n' 'fn zsur_id(x): i64 { return x; }\n'
cons7 "$T7$NL$MINI$NL$MID$NL$USER"; judge7 "a leaf that includes the fold on every target, the profile, then a .deps with the fold" 1
# what the fold needs is a directory family (as lib/unicode is one: a name with files and no file of its own), which the
# list ahead of the fold names once: its members go ahead of the fold, with a profile of the fold's own signature too
mkdir -p "$HL/zfam"; printf 'enum ZY { ZY_ONE = 1 }\n' > "$HL/zfam/one.cyr"; printf 'enum ZW { ZW_ONE = ZY_ONE }\n' > "$HL/zfam/two.cyr"
cp "$HL/zfold.cyr" "$W/zfold.one"; cp "$A7/user/dist/user.deps" "$W/user.one"
sed -i 's/ZN_ONE/ZW_ONE/' "$HL/zfold.cyr"; sed -i 's/zneed/zfam/' "$A7/user/dist/user.deps"
cons7 "$MINI$NL$MID$NL$USER"; judge7 "the fold needs a directory family, the profile's table first" 1
cons7 "$(tab7 zfold 'modules = ["dist/zfold-same.cyr"]')$NL$MID$NL$USER"; judge7 "the fold needs a directory family, a profile with the fold's own signature" 1
cons7 "$USER$NL$MINI$NL$MID"; judge7 "the fold needs a directory family, the profile's table last" 1
cp "$W/zfold.one" "$HL/zfold.cyr"; cp "$W/user.one" "$A7/user/dist/user.deps"
# a dependency of one's own called `ztop`, as a leaf that is none here: what THAT file includes is not in this compile
printf 'fn ztop_own(): i64 { return 1; }\n' > "$A7/ztop.cyr"; pkg7 ztop; mv "$A7/ztop.cyr" "$A7/ztop/dist/ztop.cyr"
cons7 "$CXER$NL$(tab7 ztop 'modules = ["dist/ztop.cyr"]')$NL$MINI$NL$MID"; judge7 "a dependency called like a leaf that includes the fold, and is none here" 1
# the stdlib's file brought in for one module (lib/zpair-two.cyr) includes the fold of another, judged before it, and
# needs the leaves of the later table ahead of itself: it does not take the place its dep's copy had
printf 'fn zpair_id(x): i64 { return x; }\n' > "$HL/zpair.cyr"
printf 'include "lib/zfold.cyr"\nfn zpair_two(): i64 { return 2; }\n' > "$HL/zpair-two.cyr"
pkg7 zpair; printf 'fn zpair_two(): i64 { return 9; }\n' > "$A7/zpair/dist/zpair-two.cyr"
pkg7 pairer; cp "$A7/user/dist/user.cyr" "$A7/pairer/dist/pairer.cyr"; printf 'zneed\nzpair\n' > "$A7/pairer/dist/pairer.deps"
cons7 "$MINI$NL$MID$NL$(tab7 zpair 'modules = ["dist/zpair-two.cyr"]')$NL$(tab7 pairer 'modules = ["dist/pairer.cyr"]')"
judge7 "the file that stands in for a later module includes the fold" 1
# `git` dependencies, and `deps --locked` over what they resolved (it refuses a `path` alone)
if command -v git > /dev/null 2>&1; then
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_ALLOW_PROTOCOL=file
    printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$W/gitconfig"
    GT=""
    for k in zfold/zfold-mini mid/mid user/user; do
        ( cd "$A7/${k%/*}" && git init -q . && git add -A && git commit -qm v1 && git tag v1 ) || bad "table order, setup: cannot tag ${k%/*}"
        GT="$GT$NL$(printf '[deps.%s]\ngit = "file://%s"\ntag = "v1"\nmodules = ["dist/%s.cyr"]' "${k%/*}" "$A7/${k%/*}" "${k#*/}")"
    done
    cons7 "$GT"; judge7 "git dependencies, the profile's table first" 1
    OL=$(run7 deps --locked) && ok "table order: deps --locked agrees with what that resolve wrote" || bad "table order: deps --locked after it: $(echo "$OL" | tail -1)"
else bad "table order: git not found, the rows of git dependencies did not run"; fi
# anti-vacuous: nothing brings the fold, and the thin copy is the package
cons7 "$MINI$NL$MID"; printf 'syscall(60, zfold_pick(1, 2) + mid_two());\n' > "$C7/src/main.cyr"
O7=$(run7 deps); run7 build src/main.cyr "$C7/app" > /dev/null; RA=0; "$C7/app" || RA=$?
[ "$RA" = 11 ] && [ -f "$C7/lib/zfold-mini.cyr" ] && [ ! -e "$C7/lib/zfold.cyr" ] && ok "table order: with no fold in reach the thin copy is vendored and runs" \
    || bad "table order: with no fold in reach the thin copy did not run (exit $RA): $(echo "$O7" | tail -1)"
# A pin move whose resolve drops the profile late: the snapshot ships other bytes at that name, and the dry pass must not
# hold the copy against the move (D19).
cons7 "$(tab7 zfold 'modules = ["src/piece.cyr"]')$NL$MID"
run7 deps > /dev/null
cmp -s "$C7/lib/zfold_piece.cyr" "$A7/zfold/src/piece.cyr" || bad "table order, premise: lib/zfold_piece.cyr is not the dep's before the pin move"
printf '%s\n' "$USER" >> "$C7/cyrius.cyml"
sed -i "s/^cyrius\(.\)$VER\$/cyrius\10.0.1/" "$C7/cyrius.lock"
grep -q '^cyrius.0\.0\.1$' "$C7/cyrius.lock" || bad "table order, premise: the lock does not name another pin"
judge7 "a pin move that drops the profile late" 1
# The package's second file: a table pins dist/bayan-pdf.cyr, a later .deps names `bayan`. The stdlib's file stands in.
mkdir -p "$A7/pdfer/dist"; printf '[package]\nname = "pdfer"\nversion = "1.0.0"\n' > "$A7/pdfer/cyrius.cyml"
printf 'fn user_do(): i64 { alloc_init(); var d = bayan_pdf_new(); if (d == 0 - 7) { return 7; } if (d == 0) { return 1; } return 42; }\n' > "$A7/pdfer/dist/pdfer.cyr"
for lf in bayan bayan-pdf; do
    printf 'alloc\nstring\n%s\n' "$lf" > "$A7/pdfer/dist/pdfer.deps"
    for sel in 'modules = ["dist/bayan-pdf.cyr"]' 'modules = ["src/pdf.cyr"]' 'modular = ["pdf"]'; do
        cons7 "$(printf '\n[deps.bayan]\npath = "%s"\n%s\n' "$W/bayan" "$sel")$NL$(tab7 pdfer 'modules = ["dist/pdfer.cyr"]')"
        why=""
        OD=$(run7 deps) || why="$why deps failed;"
        cmp -s "$C7/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" || why="$why lib/bayan-pdf.cyr is not the stdlib's;"
        [ ! -e "$C7/lib/bayan_pdf.cyr" ] || why="$why lib/bayan_pdf.cyr stayed;"
        [ "$(echo "$OD" | grep -c 'not vendored — the stdlib ships it as lib/bayan-pdf.cyr')" = 1 ] || why="$why the note was not said once;"
        OB=$(run7 build src/main.cyr "$C7/app") || why="$why build: $(echo "$OB" | grep -m1 -E 'undefined|^error' || true);"
        ! echo "$OB" | grep -q 'duplicate fn' || why="$why duplicate fn;"
        RA=none
        if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
        [ "$RA" = 42 ] || why="$why the program exited $RA, want 42 (7 = the dep's copy ran);"
        if [ -z "$why" ]; then ok "table order, bayan's $sel first and a later .deps with $lf"; else bad "table order, bayan's $sel first and a later .deps with $lf:$why"; fi
    done
done

# ── axis 8 (6.8.5): a bundle a table pins WHOLE is replaced by a fold that comes later, and that is said ─
# The other order warns ("refusing to overwrite", deps_stdlib_leaf_not_clobbered.sh). The pinned bundle's pick answers 9.
printf 'enum ZF { ZF_ONE = 1 }\nfn zfold_pick(c, a, b): i64 { return 9; }\n' > "$A7/zfold/dist/zfold.cyr"
cp "$HL/zfold.cyr" "$A7/zfold/src/zfold.cyr"
printf 'fn zpair_id(x): i64 { return 9; }\n' > "$A7/zfold/dist/zfold/piece.cyr"; printf 'mini = []\npiece = []\n' > "$A7/zfold/dist/zfold/index.cyml"
# full8 <label> <times the note is said> <the program's exit> <file> [<the note's module>]: the file is the stdlib's
full8() {
    why=""
    for n in first second; do
        OD=$(run7 deps) || why="$why the $n deps failed: $(echo "$OD" | tail -1);"
        [ "$(echo "$OD" | grep -c "^note: \[deps.zfold\] ${5:-.*} replaced — '$4' is a stdlib leaf here, and lib/$4.cyr is the stdlib's file, with other bytes\$")" = "$2" ] \
            || why="$why the $n resolve did not say the note $2 time(s): $(echo "$OD" | grep -m1 deps.zfold || true);"
    done
    cmp -s "$C7/lib/$4.cyr" "$HL/$4.cyr" || why="$why lib/$4.cyr is not the stdlib's;"
    OB=$(run7 build src/main.cyr "$C7/app") || why="$why build: $(echo "$OB" | grep -m1 -E '^error|undefined' || true);"
    ! echo "$OB" | grep -q 'duplicate fn' || why="$why duplicate fn;"
    RA=none
    if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
    [ "$RA" = "$3" ] || why="$why the program exited $RA, want $3;"
    if [ -z "$why" ]; then ok "a pinned bundle, $1"; else bad "a pinned bundle, $1:$why"; fi
}
FULL=$(tab7 zfold 'modules = ["dist/zfold.cyr"]')
cons7 "$FULL$NL$MID$NL$USER"; full8 "a later .deps brings the fold: replaced, and said" 1 42 zfold dist/zfold.cyr
cons7 "$FULL$NL$MID$NL$TOPER"; full8 "a later leaf includes the fold: replaced, and said" 1 42 zfold dist/zfold.cyr
cons7 "$FULL$NL$MID$NL$CXER"; full8 "a later leaf includes the fold on another target: replaced, said, and in the build" 1 42 zfold dist/zfold.cyr
cons7 "$FULL$NL$OWN$NL$MID$NL$USER"; main_own; full8 "beside a dependency called like a stdlib file that is no leaf here: replaced, and said" 1 42 zfold dist/zfold.cyr
cons7 "$CXER$NL$FULL$NL$MID"; full8 "an earlier leaf includes the fold on another target: refused, and in the build" 0 42 zfold
SAME=$(tab7 zfold 'modules = ["src/zfold.cyr"]')
cmp -s "$A7/zfold/src/zfold.cyr" "$HL/zfold.cyr" || bad "a pinned bundle, premise: src/zfold.cyr has not the stdlib's bytes"
cons7 "$SAME$NL$MID$NL$USER"; full8 "with the stdlib's own bytes, its table first: nothing said" 0 42 zfold
cons7 "$USER$NL$SAME$NL$MID"; full8 "with the stdlib's own bytes, its table behind the fold's" 0 42 zfold
cons7 "$CLR$NL$FULL$NL$MID"; full8 "an earlier leaf includes the fold on this target and uses it: refused" 0 42 zfold
cons7 "$FULL$NL$MID$NL$CLR"; full8 "a later leaf includes the fold on this target and uses it: replaced, and said" 1 42 zfold dist/zfold.cyr
cons7 "$SAME$NL$MID$NL$CLR"; full8 "with the stdlib's own bytes, a later leaf includes the fold on this target and uses it" 0 42 zfold
printf 'enum ZA { ZA_ONE = ZF_ONE }\nfn zafter_id(x): i64 { return x; }\n' > "$HL/zafter.cyr"
leaf7 zafter "$(cat "$HL/zafter.cyr")\\n" 'zneed\nzfold\nzafter\n'
cons7 "$SAME$NL$MID$NL$T7"; full8 "with the stdlib's own bytes, a later .deps with a leaf that needs the fold" 0 42 zfold
cp "$HL/ztop.cyr" "$A7/ztop/src/ztop.cyr"
leaf7 zid 'fn zid_id(x): i64 { return x; }\n' 'ztop\n' 'fn zidr_id(x): i64 { return ztop_id(x); }\n'
cons7 "$(tab7 ztop 'modules = ["src/ztop.cyr"]')$NL$USER$NL$MID$NL$T7"; full8 "one that takes in the fold a later table names" 0 42 ztop
printf 'zfold_piece\n' > "$A7/bare/dist/bare.deps"; printf 'fn bare_id(x): i64 { return x; }\n' > "$A7/bare/dist/bare.cyr"
cons7 "$(tab7 zfold 'modular = ["piece"]')$NL$(tab7 bare 'modules = ["dist/bare.cyr"]')"; printf 'syscall(60, bare_id(42));\n' > "$C7/src/main.cyr"
full8 "a \`modular\` sub-module at a leaf's name: replaced, and said" 1 42 zfold_piece piece
# `zpeer_cx` is `zpeer`'s piece for another target, and does not compile here: a dependency's module that has its name
# does not bring it in. The table that names it does (there with a text that compiles).
peer8() {  # peer8 <label> [<the file, zpeer_cx>] [<what it is>]: resolve, build, run
    why=""; f8=${2:-zpeer_cx}; k8=${3:-"another target's piece"}
    OD=$(run7 deps) || why="$why deps failed: $(echo "$OD" | tail -1);"
    cmp -s "$C7/lib/$f8.cyr" "$HL/$f8.cyr" || why="$why lib/$f8.cyr is not the stdlib's;"
    OB=$(run7 build src/main.cyr "$C7/app") || why="$why build: $(echo "$OB" | grep -m1 -E 'error|undefined' || true);"
    RA=none
    if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
    [ "$RA" = 42 ] || why="$why the program exited $RA, want 42;"
    if [ -z "$why" ]; then ok "$k8, $1"; else bad "$k8, $1:$why"; fi
}
pkg7 zpeer; printf 'fn zpeer_id(x): i64 { return 9; }\n' > "$A7/zpeer/src/cx.cyr"
pkg7 zpeer_cx; cp "$A7/zpeer/src/cx.cyr" "$A7/zpeer_cx/dist/zpeer_cx.cyr"
CX8=$(tab7 zpeer 'modules = ["src/cx.cyr"]'); CXN=$(tab7 zpeer_cx 'modules = ["dist/zpeer_cx.cyr"]')
leaf7 zid 'fn zid_id(x): i64 { return x; }\n' 'zpeer\n' 'fn user_do(): i64 { return zpeer_id(42); }\n'
cons7 "$CX8$NL$T7"; peer8 "a dependency's module there, its table first"
cons7 "$T7$NL$CX8"; peer8 "a dependency's module there, its table last"
cons7 "$CXN$NL$T7"; peer8 "a dependency with its name, the table first"
cons7 "$T7$NL$CXN"; peer8 "a dependency with its name, the table last"
printf 'fn zpeer_two(): i64 { return 2; }\n' > "$HL/zpeer_cx.cyr"
leaf7 zid 'fn zid_id(x): i64 { return x; }\n' 'zpeer\nzpeer_cx\n' 'fn user_do(): i64 { return zpeer_id(40) + zpeer_two(); }\n'
cons7 "$CX8$NL$T7"; peer8 "named by a table itself"
# A name that begins like another file's is not yet a piece of it: `zpeer` does not include `zpeer_own` (as `thread` does
# not include `thread_local`), and includes `zpeer_all` on every target. A dependency of that name is replaced by the
# stdlib's file as any other: it is in the compile, where the dependency's module stood (`own8` needs its enum there).
pkg7 own8; printf 'enum OE { OE_TWO = ZO_ONE + 1 }\nfn own_two(): i64 { return OE_TWO; }\n' > "$A7/own8/dist/own8.cyr"
OWN8=$(tab7 own8 'modules = ["dist/own8.cyr"]')
for f in zpeer_own zpeer_all; do
    printf 'enum ZO { ZO_ONE = 1 }\nfn zo_id(x): i64 { return x; }\n' > "$HL/$f.cyr"
    pkg7 "$f"; printf 'enum ZO { ZO_ONE = 1 }\nfn zo_id(x): i64 { return 9; }\n' > "$A7/$f/dist/$f.cyr"
done
printf 'include "lib/zpeer_all.cyr"\n' >> "$HL/zpeer.cyr"
for f in zpeer_own zpeer_all; do
    F8=$(tab7 "$f" "modules = [\"dist/$f.cyr\"]")
    leaf7 zid 'fn zid_id(x): i64 { return x; }\n' "$f\\n" 'fn user_do(): i64 { return zo_id(40) + own_two(); }\n'
    cons7 "$F8$NL$OWN8$NL$T7"; peer8 "$f, its table first, a later .deps names it" "$f" "no piece of the file it is named after"
    leaf7 zie '#ifdef CYRIUS_TARGET_CX\ninclude "lib/'"$f"'.cyr"\n#endif\nfn zie_id(x): i64 { return x; }\n' 'zie\n' 'fn user_do(): i64 { return zo_id(40) + own_two(); }\n'
    cons7 "$F8$NL$OWN8$NL$T7"; peer8 "$f, its table first, a later leaf includes it on another target" "$f" "no piece of the file it is named after"
    cons7 "$T7$NL$F8$NL$OWN8"; peer8 "$f, its table last, a leaf includes it on another target" "$f" "no piece of the file it is named after"
done

# ── axis 9 (6.8.5): the test scope, by the unit ─────────────────────────────────────────────────────
# A build with the thin copy exits 11 (its pick answers 9, mid 2); a test with the fold exits 0 on 42, one with the thin
# copy on 11. The files under tests/f name the fold's three arguments, those under tests/t the thin copy's two.
cons9() {  # cons9 <the tables> <the exit of the build: 11 with the thin copy, 0 with none>
    cons7 "$1"
    mkdir -p "$C7/tests/f"
    if [ "$2" = 11 ]; then printf 'syscall(60, zfold_pick(1, 2) + mid_two());\n' > "$C7/src/main.cyr"; else printf 'syscall(60, 0);\n' > "$C7/src/main.cyr"; fi
    printf 'var r = zfold_pick(1, 40, 9) + mid_two() - 42;\nsyscall(60, r);\n' > "$C7/tests/f/f.tcyr"
    E9=$2; N9=1
}
thin9() { mkdir -p "$C7/tests/t"; printf 'var r = zfold_pick(1, 2) + mid_two() - 11;\nsyscall(60, r);\n' > "$C7/tests/t/t.tcyr"; N9=2; }
leaf9() { printf '[test]\nstdlib = ["zneed", "%s"]\n' "$1"; }
# judge9 <label> <the copies lib/ must hold, sorted> <text the note must have>
judge9() {
    why=""
    OD=$(run7 deps) || why="$why deps failed: $(echo "$OD" | tail -1);"
    [ "$(echo "$OD" | grep -c "^note: \[deps.zfold\] .*$3")" = 1 ] || why="$why the note was not said once: $(echo "$OD" | grep -m1 deps.zfold || true);"
    have=$(cd "$C7/lib" 2>/dev/null && ls | grep '^zfold' | tr '\n' ' ' || true)
    [ "$have" = "$2 " ] || why="$why lib/ holds $have, want $2;"
    cmp -s "$C7/lib/zfold.cyr" "$HL/zfold.cyr" || why="$why lib/zfold.cyr is not the stdlib's;"
    cp "$C7/cyrius.lock" "$W/lock7" 2>/dev/null
    OB=$(run7 build src/main.cyr "$C7/app") || why="$why build: $(echo "$OB" | grep -m1 -E '^error|undefined' || true);"
    ! echo "$OB" | grep -q 'duplicate fn' || why="$why the build has a duplicate fn;"
    RA=none
    if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
    [ "$RA" = "$E9" ] || why="$why the build exited $RA, want $E9;"
    OT=$(run7 test) || why="$why cyrius test failed: $(echo "$OT" | grep -m1 -E '^error|undefined|FAIL' || true);"
    echo "$OT" | grep -q "^$N9 passed, 0 failed\$" || why="$why not $N9 test(s) passed;"
    ! echo "$OT" | grep -q 'duplicate fn' || why="$why a test has a duplicate fn;"
    run7 deps --verify > /dev/null || why="$why deps --verify failed;"
    cmp -s "$C7/cyrius.lock" "$W/lock7" || why="$why cyrius.lock was rewritten;"
    if [ -z "$why" ]; then ok "test scope, $1"; else bad "test scope, $1:$why"; fi
}
LEFT="is left out of the tests that compile with the stdlib's lib/zfold.cyr"
GONE="not vendored — 'zfold' is a stdlib leaf here"
TS='
scope = "test"'
cons9 "$MINI$NL$MID$NL$(leaf9 zfold)" 11; judge9 "[test] stdlib brings the fold: the build keeps the profile" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$MINI$NL$MID$NL$(leaf9 ztop)" 11; judge9 "a leaf of [test] stdlib includes the fold" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$(tab7 zfold 'modular = ["mini"]')$NL$MID$NL$(leaf9 zfold)" 11; judge9 "a \`modular\` profile" "zfold.cyr zfold_mini.cyr" "$LEFT"
cons9 "$MINI$NL$MID$NL$USER$TS" 11; judge9 "a test dependency's .deps brings the fold" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$MINI$NL$MID$NL$(leaf9 zcl)" 11; judge9 "a leaf of [test] stdlib includes the fold on this target and uses it" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$MINI$NL$MID$NL$CLR$TS" 11; judge9 "a test dependency's leaf includes the fold on this target and uses it" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$CLR$NL$MINI$TS$NL$MID$TS" 0; judge9 "a leaf of [deps] includes the fold on this target and uses it, a test-scope profile" "zfold.cyr" "$GONE"
cons9 "$CXER$NL$MINI$TS$NL$MID$TS" 0; judge9 "a leaf of [deps] includes the fold on another target, a test-scope profile" "zfold.cyr" "$GONE"
cons9 "$MINI$TS$NL$MID$TS$NL$USER$TS" 0; judge9 "the profile and the later .deps both of the test scope" "zfold.cyr" "$GONE"
cons9 "$MINI$TS$NL$MID$TS$NL$(leaf9 zfold)" 0; judge9 "a test-scope profile and a leaf every test has" "zfold.cyr" "$GONE"
cons9 "$MINI$NL$MID" 11; leaf9 zfold > "$C7/tests/f/test.cyml"; thin9; judge9 "a test.cyml's leaf: the tests elsewhere keep the profile" "zfold-mini.cyr zfold.cyr" "$LEFT"
cons9 "$MINI$TS$NL$MID$TS" 0; leaf9 zfold > "$C7/tests/f/test.cyml"; thin9; judge9 "a test.cyml's leaf and a test-scope profile" "zfold-mini.cyr zfold.cyr" "$LEFT"
# one name is one file: the test leaf replaces the pinned bundle for the build too, and that is said
cons9 "$FULL$NL$MID$NL$(leaf9 zfold)" 0; sed -i 's/"syscalls"/"syscalls", "zneed"/' "$C7/cyrius.cyml"; judge9 "a bundle pinned whole and a leaf of [test] stdlib" "zfold.cyr" "replaced — 'zfold' is a stdlib leaf here"
# no leaf anywhere: nothing gives way, and the snapshot is not asked for. A home without one resolves, builds and tests
cons7 "$MINI"; sed -i 's/^stdlib = .*//' "$C7/cyrius.cyml"
printf 'syscall(60, zfold_pick(1, 2));\n' > "$C7/src/main.cyr"; mkdir -p "$C7/tests"; printf 'var r = zfold_pick(1, 2) - 9;\nsyscall(60, r);\n' > "$C7/tests/a.tcyr"
mkdir -p "$W/bare/bin" && cp "$CLI" "$W/home/bin/cycc" "$W/bare/bin/"
bare9() { ( cd "$C7" && CYRIUS_HOME="$W/bare" CYRIUS_RESOLVED=1 timeout 300 "$W/bare/bin/cyrius" "$@" 2>&1 ); }
why=""
OD=$(bare9 deps) || why="$why deps failed: $(echo "$OD" | grep -m1 error || true);"
OB=$(bare9 build src/main.cyr "$C7/app") || why="$why build failed: $(echo "$OB" | grep -m1 error || true);"
RA=none
if [ "$(head -c 4 "$C7/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C7/app" || RA=$?; fi
[ "$RA" = 9 ] || why="$why the build exited $RA, want 9;"
OT=$(bare9 test) || why="$why cyrius test failed: $(echo "$OT" | grep -m1 -E 'error|FAIL' || true);"
echo "$OT" | grep -q '^1 passed, 0 failed$' || why="$why not 1 test passed;"
! echo "$OD$OB$OT" | grep -q 'is not installed at' || why="$why the snapshot was asked for;"
[ -z "$why" ] && ok "test scope, a project with no leaf, and no snapshot of its pin" || bad "test scope, a project with no leaf, and no snapshot of its pin:$why"
# The units of one directory have one list: it is made once, not for each unit (the CLI gives no memory back). The most
# memory the CLI itself holds (VmHWM, sampled) in a run of 42 tests, less that in a run of 2, with 24 leaves ahead
# of the fold in [test] stdlib, each of which includes the one before: 2 MB, and 260 MB when each unit's list was made anew.
if [ -r /proc/self/status ]; then
    DL=""; p=zneed; i=0
    while [ "$i" -lt 24 ]; do
        i=$((i + 1)); printf 'include "lib/%s.cyr"\nfn zq%s_id(x): i64 { return x; }\n' "$p" "$i" > "$HL/zq$i.cyr"
        p=zq$i; DL="$DL, \"$p\""
    done
    cons9 "$MINI$NL$MID$NL$(leaf9 zfold)" 11; sed -i "s/^stdlib = \[\"zneed\"/stdlib = [\"zneed\"$DL/" "$C7/cyrius.cyml"
    grep -q '"zq24", "zfold"\]' "$C7/cyrius.cyml" || bad "test scope, premise: the 24 leaves are not in the manifest"
    run7 deps > /dev/null || bad "test scope, premise: deps with 24 leaves failed"
    peak9() {  # peak9 <n>: into $most, KB with n tests (tests/f/f.tcyr and copies of it)
        i=1; while [ "$i" -lt "$1" ]; do i=$((i + 1)); cp "$C7/tests/f/f.tcyr" "$C7/tests/f/f$i.tcyr"; done
        ( cd "$C7" && exec env CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 "$CLI" test > "$W/peak9" 2>&1 ) &
        P9=$!; most=0
        while kill -0 "$P9" 2>/dev/null; do
            now=$(awk '$1 == "VmHWM:" { print $2 }' "/proc/$P9/status" 2>/dev/null || true)
            [ "${now:-0}" -le "$most" ] || most=$now
            sleep 0.02
        done
        wait "$P9" || bad "test scope, premise: $1 tests failed: $(tail -1 "$W/peak9")"
        grep -q "^$1 passed, 0 failed\$" "$W/peak9" || bad "test scope, premise: not $1 tests passed"
    }
    peak9 2; few=$most; peak9 42; grew=$((most - few))
    [ "$few" -gt 0 ] || bad "test scope, premise: no memory was read from /proc/<pid>/status"
    echo "    the CLI's memory: $few KB with 2 tests, $most KB with 42"
    [ "$grew" -lt 16384 ] && ok "test scope, one list for the units of a directory" \
        || bad "test scope, one list for the units of a directory: 40 more tests took $grew KB more, want below 16384"
else echo "  SKIP: test scope, one list for the units of a directory: no /proc/self/status here"; skipped=1; fi
# bayan's second file: the leaf `bayan` in the tests alone, over a profile the build keeps (it answers -7)
cons9 "$(printf '\n[deps.bayan]\npath = "%s"\nmodules = ["src/pdf.cyr"]\n' "$W/bayan")$NL"'[test]
stdlib = ["alloc", "string", "bayan"]' 0
printf 'syscall(60, 0 - bayan_pdf_new());\n' > "$C7/src/main.cyr"
printf 'alloc_init();\nvar d = bayan_pdf_new();\nvar r = 0;\nif (d == 0 || d == 0 - 7) { r = 1; }\nsyscall(60, r);\n' > "$C7/tests/f/f.tcyr"
why=""
OD=$(run7 deps) || why="$why deps failed;"
[ "$(echo "$OD" | grep -c "^note: \[deps.bayan\] src/pdf.cyr is left out of the tests that compile with the stdlib's lib/bayan-pdf.cyr")" = 1 ] || why="$why the note was not said once;"
OB=$(run7 build src/main.cyr "$C7/app") || why="$why build failed;"
RA=0; "$C7/app" || RA=$?; [ "$RA" = 7 ] || why="$why the build exited $RA, want 7 (the dep's);"
OT=$(run7 test) || why="$why cyrius test failed: $(echo "$OT" | grep -m1 -E '^error|undefined|FAIL' || true);"
! echo "$OT" | grep -q 'duplicate fn' || why="$why a test has a duplicate fn;"
[ -z "$why" ] && ok "test scope, the leaf bayan in the tests alone: they get the stdlib's lib/bayan-pdf.cyr, the build keeps the dep's" || bad "test scope, the leaf bayan in the tests alone:$why"

echo ""
if [ "$fails" = 0 ] && [ "$skipped" = 1 ]; then
    echo "SKIP: deps_stdlib_profile_not_vendored — the row named above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"
    exit 77
fi
if [ "$fails" = "0" ]; then
    echo "PASS: deps_stdlib_profile_not_vendored — a thin profile of a stdlib leaf is neither vendored nor included and the fold builds alone; bayan's second file, lib/bayan-pdf.cyr, is the stdlib's own copy in every shape; the order of the tables does not decide; a bundle the stdlib's file replaces is said; and a test that brings the fold compiles with it alone"
    exit 0
fi
echo "FAIL: deps_stdlib_profile_not_vendored — $fails assertion(s) failed"
exit 1
