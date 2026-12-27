#!/bin/sh
# Gate: a dependency must not overwrite a stdlib leaf the snapshot already provided (v6.5.39).
#
# THE DEFECT (filed 2026-09-01, confirmed in two consumer repos). A named dep whose NAME
# collides with a declared `[deps] stdlib` leaf lands its own resolved artifact on
# `lib/<leaf>.cyr` and WINS, because the resolver's phase order guarantees it: Phase 1 copies
# the stdlib from the pinned snapshot, Phase 2 does named deps, Phase 3 the transitive BFS —
# and Phase 3 is structurally LAST. Measured at 6.5.38: `cyrius lib sync` writes sakshi
# 2.4.12 and the very next `cyrius deps` silently reverts it to the dep's version, exit 0,
# no diagnostic. Measured blast radius: 12 of the ~101 stdlib modules share a name with a
# standalone package repo; 16 of 126 sibling repos are in the collision shape and 8 already
# carry a leaf that differs from their own pin's snapshot.
#
# ⚠ THE FILING'S NAMED MECHANISM IS WRONG, and axis 1's sentinel is built to prove which
# source actually wins. The filing concluded "from the named dep's own lib/" from a
# byte-identity, but several files share those bytes. The real source is the dep's RESOLVED
# ARTIFACT. Here the "dep" is a local path package whose dist file contains a sentinel string
# that exists nowhere else on the box, so a clobber is identifiable rather than inferred.
#
# ⛔ AXIS 4 IS THE ONE THAT CONSTRAINS THE FIX, and it rejects the obvious implementation.
# The tempting test is "does <stdlib_dir>/<name>.cyr exist?" — but every one of the ~101
# stdlib modules exists in the snapshot, so that would ALSO refuse a project that legitimately
# depends on a package of that name WITHOUT declaring it as a stdlib leaf, leaving it with no
# `lib/<name>.cyr` at all. The discriminator has to be "did Phase 1 actually copy this leaf",
# i.e. the stdlib seen-set. Axis 4 fails for the existence-test implementation and passes for
# the seen-set one.
#
# ⚠ FULLY HERMETIC: path deps only, no git, no network, no dependence on which versions
# happen to be in ~/.cyrius/deps. The only external requirement is an installed snapshot for
# the current VERSION, which every other toolchain gate already assumes.
#
# MUTATION (programs/dev/mutate.cyr runs these): the dep wins; the refusal not said; the snapshot asked instead of
# what Phase 1 copied; the thin profile vendored beside the fold.
# mutant: dep_wins cbt/deps/named.cyr - "if (_dep_stdlib_seen_has(_cl_stem) == 1) {" => "if (_dep_stdlib_seen_has(_cl_stem) == 2) {" -> "axis 1: the dep's artifact CLOBBERED the stdlib leaf"
# mutant: unsaid cbt/deps/named.cyr - "_dep_refuse_stdlib_clobber(_cl_stem, src, dst);" => "" -> "axis 2: the leaf was preserved but nothing was reported"
# mutant: snapshot_asked cbt/deps/named.cyr - "if (_dep_stdlib_seen_has(_cl_stem) == 1) {" => "if (file_exists(_cyr_path(_dep_find_stdlib_dir(), _cl_stem)) == 1) {" -> "axis 4: "
# mutant: profile_lands cbt/deps/stdlib.cyr _dep_is_leaf_profile "if (c == 45 || c == 95) { return 1; }" => "" -> "axis 2b: lib/sakshi-thin.cyr was vendored"
# 6.8.5: a leaf taken for the stale copy of a dep's module; a `modular` sub-module over a leaf, and one refused where no
# leaf was copied.
# mutant: leaf_unlinked cbt/deps/stdlib.cyr _dep_keep_fold_over_profile "if (streq(stem, owner) == 0 && _dep_stdlib_seen_has(stem) == 0) {" => "if (streq(stem, owner) == 0) {" -> "axis 6: the declared leaf lib/thread_local.cyr was deleted"
# mutant: modular_lands cbt/deps/submodule.cyr _dep_pull_submodule "if (_cs != 0 && _dep_stdlib_seen_has(_cs) == 1) {" => "if (_cs == 0) {" -> "axis 7: a modular sub-module CLOBBERED"
# mutant: modular_snapshot_asked cbt/deps/submodule.cyr _dep_pull_submodule "if (_cs != 0 && _dep_stdlib_seen_has(_cs) == 1) {" => "if (file_exists(_cyr_path(_dep_find_stdlib_dir(), _cs)) == 1) {" -> "axis 7: with no leaf 'thread_local' the sub-module must land"
# CHANGELOG [6.7.22] [6.8.5]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: deps_stdlib_leaf_not_clobbered: no compiler at $CC"; exit 77; }
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: deps_stdlib_leaf_not_clobbered: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: deps_stdlib_leaf_not_clobbered: $1"; exit 1; }

# ⛔ BUILD the CLI from source rather than resolving one. `$ROOT/build/cyrius` does not exist
# in a normal tree, so the usual `${CYRIUS_BIN:-build/cyrius}` fallback silently tests the
# INSTALLED cyrius — which is the previous release. That is the same "the wrapper resolves the
# installed toolchain" trap that produced four wrong results during v6.5.37, one level up.
( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$WORK/cyrius" ) 2>/dev/null \
    || fail "could not build cbt/cyrius.cyr with $CC"
chmod +x "$WORK/cyrius"
CYRIUS="$WORK/cyrius"

V=$(cat "$ROOT/VERSION")
SNAP="${CYRIUS_HOME:-$HOME/.cyrius}/versions/$V/lib/sakshi.cyr"   # v6.6.4: the CLI copies from $CYRIUS_HOME — compare against the SAME store
[ -f "$SNAP" ] || { echo "SKIP: deps_stdlib_leaf_not_clobbered: no stdlib snapshot at $SNAP (install not refreshed for $V)"; exit 77; }

SENTINEL="FAKE-SAKSHI-SENTINEL-deps-gate"

# A local package whose NAME collides with a stdlib leaf, and whose content is identifiable.
mk_tree() {   # mk_tree <root> <declare-sakshi-as-stdlib: yes|no>
    R="$1"
    mkdir -p "$R/fakesakshi/dist" "$R/mydep/dist" "$R/consumer"
    printf '# %s\nfn fake_sakshi_marker(): i64 { return 424242; }\n' "$SENTINEL" > "$R/fakesakshi/dist/sakshi.cyr"
    printf '[package]\nname = "sakshi"\nversion = "9.9.9"\n' > "$R/fakesakshi/cyrius.cyml"
    # 6.6.11 (S2): a THIN PROFILE of the same package, and a src/ module that vendors as
    # lib/sakshi_<x>.cyr — the shapes the stem-equality refusal never saw.
    mkdir -p "$R/fakesakshi/src"
    printf '# %s thin\nfn fake_sakshi_thin(): i64 { return 7; }\n' "$SENTINEL" > "$R/fakesakshi/dist/sakshi-thin.cyr"
    printf '# %s extra\nfn fake_sakshi_extra(): i64 { return 8; }\n' "$SENTINEL" > "$R/fakesakshi/src/extra.cyr"
    printf '# mydep\nfn mydep_hello(): i64 { return 1; }\n' > "$R/mydep/dist/mydep.cyr"
    cat > "$R/mydep/cyrius.cyml" <<EOF
[package]
name = "mydep"
version = "0.1.0"

[deps.sakshi]
path = "../fakesakshi"
modules = ["dist/sakshi.cyr", "dist/sakshi-thin.cyr", "src/extra.cyr"]
EOF
    if [ "$2" = "yes" ]; then STDLIB='stdlib = ["syscalls", "alloc", "string", "sakshi"]'
    else                      STDLIB='stdlib = ["syscalls", "alloc", "string"]'; fi
    cat > "$R/consumer/cyrius.cyml" <<EOF
[package]
name = "consumer"
version = "0.1.0"

[deps]
cyrius = "$V"
$STDLIB

[deps.mydep]
path = "../mydep"
modules = ["dist/mydep.cyr"]
EOF
}

# ── axis 1: the declared stdlib leaf SURVIVES a same-named transitive dep ───────────
mk_tree "$WORK/a" yes
set +e
OUT=$(cd "$WORK/a/consumer" && "$CYRIUS" deps 2>&1); RC=$?
set -e
[ "$RC" -eq 0 ] || fail "axis 1: deps failed (exit $RC) — the guard must skip one module, not break resolution: $OUT"
[ -f "$WORK/a/consumer/lib/sakshi.cyr" ] || fail "axis 1: lib/sakshi.cyr is absent — the guard skipped the copy without the snapshot having landed"
if grep -q "$SENTINEL" "$WORK/a/consumer/lib/sakshi.cyr"; then
    fail "axis 1: the dep's artifact CLOBBERED the stdlib leaf — lib/sakshi.cyr carries the sentinel"
fi
cmp -s "$WORK/a/consumer/lib/sakshi.cyr" "$SNAP" \
    || fail "axis 1: lib/sakshi.cyr survived the sentinel but does not match the pinned snapshot"

# ── axis 2: the refusal is ANNOUNCED, and names both sides ─────────────────────────
# A silent skip would be a different bug wearing this fix's clothes: the consumer would have
# no way to learn their manifest declares the same name twice.
echo "$OUT" | grep -q "refusing to overwrite stdlib leaf" \
    || fail "axis 2: the leaf was preserved but nothing was reported; got: $OUT"
echo "$OUT" | grep -q "sakshi" || fail "axis 2: the warning does not name the leaf"
echo "$OUT" | grep -q "skipped" || fail "axis 2: the warning does not name the artifact it skipped"

# ── axis 2b (6.6.11, S2): nor is a THIN PROFILE of the same package vendored ───────────
# `lib/sakshi-thin.cyr` and `lib/sakshi_extra.cyr` never collided with the leaf's own stem,
# so they landed next to the stdlib fold — two copies of one library in one unit (bote's
# sigil). The fold is the package: neither file is vendored, and the note names each.
for f in sakshi-thin sakshi_extra; do
    [ -f "$WORK/a/consumer/lib/$f.cyr" ] && fail "axis 2b: lib/$f.cyr was vendored beside the declared stdlib leaf 'sakshi'"
done
echo "$OUT" | grep -q "dist/sakshi-thin.cyr not vendored" || fail "axis 2b: the skipped thin profile is not named; got: $OUT"
echo "$OUT" | grep -q "src/extra.cyr not vendored" || fail "axis 2b: the skipped src module is not named; got: $OUT"

# ── axis 3: `lib sync` then `deps` must not revert — the filed acceptance criterion ──
set +e
( cd "$WORK/a/consumer" && "$CYRIUS" lib sync ) >/dev/null 2>&1
A=$(wc -c < "$WORK/a/consumer/lib/sakshi.cyr")
( cd "$WORK/a/consumer" && "$CYRIUS" deps ) >/dev/null 2>&1
B=$(wc -c < "$WORK/a/consumer/lib/sakshi.cyr")
set -e
[ "$A" = "$B" ] || fail "axis 3: 'deps' reverted what 'lib sync' wrote ($A B -> $B B) — the filed round-trip still fails"

# ── axis 4: ⛔ a package dep NOT declared as stdlib must STILL land ─────────────────
# This is what rejects the existence-test implementation. If the guard keys on "does the
# snapshot have a file of this name" instead of "did Phase 1 copy it", this project ends up
# with NO lib/sakshi.cyr and every symbol in it undefined.
mk_tree "$WORK/b" no
set +e
OUT2=$(cd "$WORK/b/consumer" && "$CYRIUS" deps 2>&1); RC2=$?
set -e
[ "$RC2" -eq 0 ] || fail "axis 4: deps failed (exit $RC2) for a legitimate package dep: $OUT2"
[ -f "$WORK/b/consumer/lib/sakshi.cyr" ] \
    || fail "axis 4: a package dep NOT declared as stdlib got NO lib/sakshi.cyr — the guard is over-broad and keyed on the wrong test"
grep -q "$SENTINEL" "$WORK/b/consumer/lib/sakshi.cyr" \
    || fail "axis 4: lib/sakshi.cyr exists but is not the dep's artifact — the undeclared case was silently served the snapshot instead"
# …and so do its thin profile and src module (the S2 rule keys on the DECLARED leaf too).
[ -f "$WORK/b/consumer/lib/sakshi-thin.cyr" ] && [ -f "$WORK/b/consumer/lib/sakshi_extra.cyr" ] \
    || fail "axis 4: without a stdlib 'sakshi', the package's thin profile and src module must still land"

# ── axis 5: anti-vacuous — the collision path was really exercised ──────────────────
# If the fixture stopped producing a collision (a manifest key renamed, path deps changing
# shape), axes 1-3 would pass for the wrong reason. The unguarded build MUST clobber.
[ -f "$WORK/b/consumer/lib/mydep.cyr" ] \
    || fail "axis 5: the intermediate dep did not resolve at all — the fixture is not exercising the transitive path the defect lives on"

# ── axis 6 (6.8.5): a leaf named like a dep's module is not that module's STALE COPY ─
# The leaves `thread` and `thread_local`, and a dep `thread` whose src/local.cyr vendors as
# lib/thread_local.cyr. The fold rule skipped the module, then unlinked the leaf Phase 1 had
# copied there: a declared leaf missing from lib/ and the lock, at rc 0.
mk_thread() {   # mk_thread <root> <leaves> <the dep's selection line>
    mkdir -p "$1/thread/src" "$1/thread/dist/thread" "$1/consumer"
    printf '[package]\nname = "thread"\nversion = "9.9.9"\n' > "$1/thread/cyrius.cyml"
    printf '# %s\nfn fake_thread_marker(): i64 { return 7; }\n' "$SENTINEL" > "$1/thread/src/local.cyr"
    cp "$1/thread/src/local.cyr" "$1/thread/dist/thread/local.cyr"
    printf 'local = []\n' > "$1/thread/dist/thread/index.cyml"
    printf '[package]\nname = "consumer"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = [%s]\n\n[deps.thread]\npath = "../thread"\n%s\n' \
        "$V" "$2" "$3" > "$1/consumer/cyrius.cyml"
}
SNAPD=$(dirname "$SNAP")
mk_thread "$WORK/c" '"thread", "thread_local"' 'modules = ["src/local.cyr"]'
set +e
OUT3=$(cd "$WORK/c/consumer" && "$CYRIUS" deps 2>&1); RC3=$?
set -e
[ "$RC3" -eq 0 ] || fail "axis 6: deps failed (exit $RC3): $OUT3"
echo "$OUT3" | grep -q "src/local.cyr not vendored" || fail "axis 6: the skipped module is not named; got: $OUT3"
cmp -s "$WORK/c/consumer/lib/thread_local.cyr" "$SNAPD/thread_local.cyr" \
    || fail "axis 6: the declared leaf lib/thread_local.cyr was deleted as the dep's stale copy"
grep -q '  lib/thread_local\.cyr$' "$WORK/c/consumer/cyrius.lock" || fail "axis 6: cyrius.lock does not hold lib/thread_local.cyr"

# ── axis 7 (6.8.5): a `modular` sub-module does not land on a stdlib leaf either ─────
mk_thread "$WORK/d" '"thread_local"' 'modular = ["local"]'
set +e
OUT4=$(cd "$WORK/d/consumer" && "$CYRIUS" deps 2>&1); RC4=$?
set -e
[ "$RC4" -eq 0 ] || fail "axis 7: deps failed (exit $RC4): $OUT4"
cmp -s "$WORK/d/consumer/lib/thread_local.cyr" "$SNAPD/thread_local.cyr" \
    || fail "axis 7: a modular sub-module CLOBBERED the declared leaf lib/thread_local.cyr"
echo "$OUT4" | grep -q "refusing to overwrite stdlib leaf 'thread_local'" || fail "axis 7: the refusal is not said; got: $OUT4"
mk_thread "$WORK/e" '"syscalls"' 'modular = ["local"]'
( cd "$WORK/e/consumer" && "$CYRIUS" deps ) >/dev/null 2>&1 || fail "axis 7: deps failed with no such leaf"
grep -q "$SENTINEL" "$WORK/e/consumer/lib/thread_local.cyr" || fail "axis 7: with no leaf 'thread_local' the sub-module must land"

echo "PASS: deps_stdlib_leaf_not_clobbered (declared leaf survives + refusal announced + no thin profile beside it + lib-sync round-trip holds + undeclared package dep still lands + a leaf spelled like a dep's module stays, over a modular one too)"
