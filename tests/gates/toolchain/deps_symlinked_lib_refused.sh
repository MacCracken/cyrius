#!/bin/sh
# Gate: `cyrius deps` REFUSES to vendor into a symlinked lib/ (v6.5.37).
#
# THE INCIDENT (2026-09-01). `nous/lib` was a directory-level symlink to `~/.cyrius/lib`,
# itself a symlink to `~/.cyrius/versions/6.5.36/lib` — the LIVE stdlib snapshot. nous
# pins cyrius 6.3.35, so `_dep_find_stdlib_dir()` correctly resolved the SOURCE to
# `versions/6.3.35/lib` and the resolver then wrote each leaf to `lib/<mod>.cyr` —
# straight through the symlink and INTO the 6.5.36 snapshot. 27 files of 6.3.35-era
# stdlib replaced the shipped ones. `lib/alloc.cyr` lost `fn _alloc_zero`, the
# memory-reuse information-leak fix from v6.4.1 (daimon VULN-007).
#
# ⭐ AND IT PROPAGATED. `~/.cyrius/lib` is the global DEFAULT source, so every other repo
# then read the corruption back out: shabda ingested it 12 seconds later. A single
# `cyrius deps` in one old-pinned repo silently downgraded the stdlib for the machine.
#
# ⚠ CLAUDE.md has forbidden the directory-level `lib` symlink since the v5.5.30–v5.5.33
# sakshi corruption and even ships `find` commands to detect it — but the remedy was
# always a human noticing. THE TOOL NEVER REFUSED. That is what this gate pins.
#
# ⛔ TWO GUARDS, AND THE SECOND ONE IS THE LOAD-BEARING ONE. `cbt/cyrius.cyr`'s
# `_try_redirect_to_pinned()` re-execs `~/.cyrius/versions/<pin>/bin/cyrius` BEFORE any
# command dispatch. So for an old-pinned repo, control never reaches this build's
# resolver at all — a guard living only in `_dep_copy_file` would protect repos pinned
# at >= 6.5.37 and nothing else, and the repos most likely to carry a stale lib/ are
# exactly the old-pinned ones. The dispatcher guard runs in the binary that is always
# current (`~/.cyrius/bin/cyrius` tracks the newest install), so it covers delegation to
# ANY old binary, including ones built before this fix existed and never rebuilt.
#
# Axis 3 is the one that fails if someone "simplifies" the guard to `refuse whenever lib
# is a symlink`: the cyrius source repo's own ./lib IS the stdlib and must keep working.
#
# 6.7.22: axes 2, 4, 5 and 6 could not go red. 6.6.2 moved the dispatcher's guard above every early return, so
# `cyrius deps` in axis 2's tree never reached the resolver's; axis 4 ran --version, no verb; axis 5 ran
# `fmt --check`, which copies nothing; axis 6's tree met the resolver's guard, which prints the same words. And
# axis 1b skipped wherever one version is installed: the home is this gate's own now, the older version a stand-in.
#
# MUTATION (programs/dev/mutate.cyr runs these): the dispatcher's guard off; the resolver's blind to a linked
# file, or to a linked directory; refusing a real directory; the dispatcher's for every verb; the resolver's for
# a copy that vendors nothing; CYRIUS_RESOLVED=1 stepping over the dispatcher's.
# mutant: dispatcher_off cbt/cyrius.cyr _try_redirect_to_pinned "if (_writes == 1 && is_symlink" => "if (_writes == 2 && is_symlink" -> "axis 1: refusal did not name the symlink"
# mutant: file_link_ok cbt/deps/vendor.cyr _dep_dest_is_linked "if (is_symlink(str_from(dst)) == 1) { return dst; }" => "" -> "axis 1c: exit 0 on a per-FILE symlink"
# mutant: dir_link_ok cbt/deps/vendor.cyr _dep_dest_is_linked "if (is_symlink(str_from(buf)) == 1) { return buf; }" => "" -> "axis 2: build's resolve overwrote"
# mutant: any_dir_refused cbt/deps/vendor.cyr _dep_dest_is_linked "if (is_symlink(str_from(buf)) == 1) { return buf; }" => "return buf;" -> "axis 3: normal vendoring broke"
# mutant: every_verb cbt/cyrius.cyr _try_redirect_to_pinned "var _writes = 0;" => "var _writes = 1;" -> "axis 4: the verb"
# mutant: not_vendor_gated cbt/deps/vendor.cyr _dep_copy_file "if (_dep_vendor_mode == 1) {" => "if (_dep_vendor_mode >= 0) {" -> "axis 5: `cyrius lsp` into a home"
# mutant: resolved_disarms cbt/cyrius.cyr _try_redirect_to_pinned "if (_verb != 0) {" => "if (_verb != 0 && _cyrius_resolved == 0) {" -> "axis 6: refused under CYRIUS_RESOLVED=1 but not for the symlink reason"
# CHANGELOG [6.7.22]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYRIUS=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
[ -x "$CYRIUS" ] || CYRIUS=$(command -v cyrius)
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: deps_symlinked_lib_refused: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: deps_symlinked_lib_refused: no compiler at $CC"; exit 1; }
# This gate's own home, laid out as install.sh lays one out (bin and lib are links into versions/<v>), with a
# second version, 0.0.2, whose `cyrius` does what one older than 6.5.37 did: write lib/ with no guard.
VER=$(cat "$ROOT/VERSION")
CYRIUS_HOME="$WORK/home"; export CYRIUS_HOME
mkdir -p "$CYRIUS_HOME/versions/$VER/bin" "$CYRIUS_HOME/versions/0.0.2/bin" "$CYRIUS_HOME/deps"
cp -R "$ROOT/lib" "$CYRIUS_HOME/versions/$VER/lib"
cp "$CC" "$CYRIUS_HOME/versions/$VER/bin/cycc" && cp "$CYRIUS" "$CYRIUS_HOME/versions/$VER/bin/cyrius"
chmod +x "$CYRIUS_HOME/versions/$VER/bin/"*
CYRIUS="$CYRIUS_HOME/versions/$VER/bin/cyrius"   # the cycc it compiles with is the one beside it (find_tools, cbt/core.cyr)
ln -s "versions/$VER/bin" "$CYRIUS_HOME/bin"; ln -s "versions/$VER/lib" "$CYRIUS_HOME/lib"
printf '%s\n' "$VER" > "$CYRIUS_HOME/current"
printf '#!/bin/sh\nmkdir -p lib\nfor m in alloc io vec; do echo "# WRITTEN BY 0.0.2" > "lib/$m.cyr"; done\n' > "$CYRIUS_HOME/versions/0.0.2/bin/cyrius"
chmod +x "$CYRIUS_HOME/versions/0.0.2/bin/cyrius"
fail() { echo "FAIL: deps_symlinked_lib_refused: $1"; exit 1; }

# ── axis 1: symlinked lib + a pin that would DELEGATE → refuse, write nothing ────────
# The pin is deliberately a version that is not installed, so this axis does not depend
# on which versions happen to exist on the box. The guard is ordered ahead of the
# "pinned version not installed" error precisely so this is deterministic.
mkdir -p "$WORK/a/snap" "$WORK/a/proj"
for m in alloc io vec; do echo "# SENTINEL $m" > "$WORK/a/snap/$m.cyr"; done
BEFORE=$(ls "$WORK/a/snap" | wc -l | tr -d ' ')
ln -s "$WORK/a/snap" "$WORK/a/proj/lib"
cat > "$WORK/a/proj/cyrius.cyml" <<'EOF'
[package]
name = "probe"
version = "0.1.0"
cyrius = "0.0.1-absent"
[deps]
stdlib = ["alloc", "io", "vec"]
EOF
set +e
OUT=$(cd "$WORK/a/proj" && "$CYRIUS" deps 2>&1); RC=$?
set -e
[ "$RC" -ne 0 ] || fail "axis 1: exit 0 — the vendor into a symlinked lib/ was not refused"
echo "$OUT" | grep -q "SYMLINKED" || fail "axis 1: refusal did not name the symlink; got: $OUT"
AFTER=$(ls "$WORK/a/snap" | wc -l | tr -d ' ')
[ "$BEFORE" = "$AFTER" ] || fail "axis 1: symlink target gained files ($BEFORE -> $AFTER)"
for m in alloc io vec; do
    grep -q SENTINEL "$WORK/a/snap/$m.cyr" || fail "axis 1: $m.cyr was overwritten THROUGH the symlink"
done

# ── axis 1b: the delegation itself, to a version that IS installed ───────────────────
# Axis 1 pins a version that is not installed, so no execve ever happens: alone it proves the guard is
# ORDERED ahead of the missing-pin error, not that it stops the corruption the incident caused. Here the
# pin is installed, so without the guard control leaves for versions/0.0.2/bin/cyrius and that process
# writes through the link. The control half is the same pin with a real lib/: it must be handed over.
mk_old() {   # mk_old <dir>: a project pinned to 0.0.2
    mkdir -p "$1"
    cat > "$1/cyrius.cyml" <<'EOF'
[package]
name = "probe"
version = "0.1.0"
cyrius = "0.0.2"
[deps]
stdlib = ["alloc", "io", "vec"]
EOF
}
mk_old "$WORK/d/real"; mk_old "$WORK/d/proj"; mkdir -p "$WORK/d/snap"
set +e
( cd "$WORK/d/real" && "$CYRIUS" deps ) > "$WORK/d/real.out" 2>&1
set -e
grep -q 'WRITTEN BY 0.0.2' "$WORK/d/real/lib/alloc.cyr" 2>/dev/null \
    || fail "axis 1b control: deps in a project pinned to 0.0.2 was not handed to that version: $(head -2 "$WORK/d/real.out")"
for m in alloc io vec; do echo "# SENTINEL $m" > "$WORK/d/snap/$m.cyr"; done
ln -s "$WORK/d/snap" "$WORK/d/proj/lib"
set +e
OUT1B=$(cd "$WORK/d/proj" && "$CYRIUS" deps 2>&1); RC1B=$?
set -e
[ "$RC1B" -ne 0 ] || fail "axis 1b: exit 0 — delegated to 0.0.2 and vendored through the symlink"
for m in alloc io vec; do
    grep -q SENTINEL "$WORK/d/snap/$m.cyr" || fail "axis 1b: $m.cyr overwritten by the delegated 0.0.2"
done

# ── axis 1c: PER-FILE symlink — lib/ is a REAL dir holding a symlinked FILE ─────────
# ⛔ THE AXIS THE FIRST CUT OF THIS GUARD SHIPPED GREEN OVER. v6.5.37's initial guard walked
# directory PREFIXES only, so it caught `lib -> <snapshot>` and sailed past
# `lib/alloc.cyr -> <snapshot>/alloc.cyr`: exit 0, target overwritten, silent. This is not an
# exotic shape — CLAUDE.md calls single-file `lib/<dep>.cyr` symlinks "legitimate `cyrius
# deps` output", and three live instances sit under ~/.cyrius/deps/sigil/*/lib/sakshi.cyr.
# A gate written only around the directory shape passes while the file shape corrupts, which
# is the v6.5.36 lesson verbatim: a gate pinning the mechanism passes while the mechanism is
# wrong. Both shapes are asserted, permanently.
mkdir -p "$WORK/f/snap" "$WORK/f/proj/lib"
echo "# SENTINEL alloc" > "$WORK/f/snap/alloc.cyr"
ln -s "$WORK/f/snap/alloc.cyr" "$WORK/f/proj/lib/alloc.cyr"
cat > "$WORK/f/proj/cyrius.cyml" <<EOF
[package]
name = "probe"
version = "0.1.0"
cyrius = "$VER"
[deps]
stdlib = ["alloc"]
EOF
set +e
OUTF=$(cd "$WORK/f/proj" && "$CYRIUS" deps 2>&1); RCF=$?
set -e
[ "$RCF" -ne 0 ] || fail "axis 1c: exit 0 on a per-FILE symlink — the guard checks directory prefixes only"
grep -q SENTINEL "$WORK/f/snap/alloc.cyr" || fail "axis 1c: the symlinked FILE's target was overwritten"

# ── axis 2: symlinked lib + CURRENT pin (no re-exec), both guards ────────────────────
# `deps` is refused by the dispatcher. `build` is not one of its verbs, and resolves the manifest's deps
# before it compiles: that run meets the resolver's own guard, and nothing else stands before the write.
mkdir -p "$WORK/b/snap" "$WORK/b/proj"
for m in alloc io vec; do echo "# SENTINEL $m" > "$WORK/b/snap/$m.cyr"; done
ln -s "$WORK/b/snap" "$WORK/b/proj/lib"
cat > "$WORK/b/proj/cyrius.cyml" <<EOF
[package]
name = "probe"
version = "0.1.0"
cyrius = "$VER"
[deps]
stdlib = ["alloc", "io", "vec"]
EOF
set +e
OUT2=$(cd "$WORK/b/proj" && "$CYRIUS" deps 2>&1); RC2=$?
set -e
[ "$RC2" -ne 0 ] || fail "axis 2: deps exited 0 in a symlinked-lib tree: $OUT2"
printf 'fn main(): i64 { return 0; }\n' > "$WORK/b/proj/m.cyr"
set +e
OUT2B=$(cd "$WORK/b/proj" && "$CYRIUS" build m.cyr "$WORK/b/m.out" 2>&1); RC2B=$?
set -e
for m in alloc io vec; do
    grep -q SENTINEL "$WORK/b/snap/$m.cyr" || fail "axis 2: build's resolve overwrote $m.cyr THROUGH the symlink — the resolver's guard is missing"
done
[ "$RC2B" -ne 0 ] || fail "axis 2: build exited 0 over a symlinked lib/"
echo "$OUT2B" | grep -q "SYMLINKED" || fail "axis 2: build's refusal did not name the symlink: $OUT2B"

# ── axis 3: a NORMAL project with a real lib/ still vendors ──────────────────────────
# The guard must be about the symlink, not about vendoring. If this axis fails the fix
# has broken every consumer on the planet, which is worse than the bug.
mkdir -p "$WORK/c/proj"
cat > "$WORK/c/proj/cyrius.cyml" <<EOF
[package]
name = "probe"
version = "0.1.0"
cyrius = "$VER"
[deps]
stdlib = ["alloc", "io", "vec"]
EOF
set +e
OUT3=$(cd "$WORK/c/proj" && "$CYRIUS" deps 2>&1); RC3=$?
set -e
[ "$RC3" -eq 0 ] || fail "axis 3: normal vendoring broke (exit $RC3): $OUT3"
COUNT=$(ls "$WORK/c/proj/lib"/*.cyr 2>/dev/null | wc -l | tr -d ' ')
[ "$COUNT" -gt 0 ] || fail "axis 3: normal project vendored 0 files"

# ── axis 4: a read-only verb still works inside an affected tree ─────────────────────
# Scoping the dispatcher guard to write verbs is deliberate: a broken tree should still
# be inspectable. If this fails, the guard was widened past the verbs that vendor.
#
# ⚠ Uses the CURRENT-pin tree (b), not the absent-pin tree (a). In (a) EVERY command
# exits 1 — `_try_redirect_to_pinned` hard-errors on an uninstalled pin and deliberately
# never slides to latest — so asserting success there would be testing that pre-existing
# policy, not this guard, and it fails for a reason that has nothing to do with symlinks.
set +e
(cd "$WORK/b/proj" && "$CYRIUS" --version >/dev/null 2>&1); RC4=$?
OUT4=$(cd "$WORK/b/proj" && "$CYRIUS" version 2>&1); RC4V=$?
set -e
[ "$RC4" -eq 0 ] || fail "axis 4: --version broke inside a symlinked-lib tree (exit $RC4)"
[ "$RC4V" -eq 0 ] || fail "axis 4: the verb \`version\` was refused inside a symlinked-lib tree (exit $RC4V): $OUT4"

# ── axis 5: a TOOLCHAIN install through a symlinked dir must still WORK ─────────────
# ⛔ THE OTHER HALF THE FIRST CUT GOT WRONG, in the opposite direction. `~/.cyrius/bin` IS a
# symlink into `versions/<v>/bin` on every normal install, so an ungated guard refuses
# `cyrius lsp install` and every sibling that writes there — and `cbt/cyrius.cyr` ignored
# `_dep_copy_file`'s return, printing "Installed: <path>" over a copy that never happened.
# The refusal is therefore gated on `_dep_vendor_mode`, set only by deps/update/lib-sync.
# This axis pins that gating: without it the guard is a self-inflicted outage that REPORTS
# SUCCESS. The install itself runs: `cyrius lsp`, in a source root of this gate's own, into this gate's home,
# whose bin/ is the link every install has.
mkdir -p "$WORK/g/programs"
printf '[package]\nname = "lspsrc"\nversion = "0.1.0"\n' > "$WORK/g/cyrius.cyml"
printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$WORK/g/programs/cyrius-lsp.cyr"
set +e
OUTG=$(cd "$WORK/g" && CYRIUS_RESOLVED=1 "$CYRIUS" lsp 2>&1); RCG=$?
set -e
[ "$RCG" -eq 0 ] || fail "axis 5: \`cyrius lsp\` into a home whose bin/ is a link was refused (exit $RCG) — the guard is not vendor-gated: $OUTG"
[ -s "$CYRIUS_HOME/versions/$VER/bin/cyrius-lsp" ] || fail "axis 5: \`cyrius lsp\` exited 0 and installed nothing: $OUTG"

# ── axis 6: CYRIUS_RESOLVED=1 must not disarm the dispatcher guard (v6.6.2) ────────
# `_try_redirect_to_pinned` opened with `if (_cyrius_resolved == 1) { return 0; }`, and the
# symlink guard sat ~80 lines BELOW that, so an exported CYRIUS_RESOLVED=1 skipped the whole
# function and with it the only guard that runs before an old delegated binary vendors.
# Run in axis 1's tree, whose pin is not installed: the resolver stops there at the pin, so only the
# dispatcher's guard can name the symlink.
# ⚠ HONEST SCOPE: this is defence-in-depth, not a closed live hole. A binary >= 6.5.37 still
# refuses via the resolver's own `_dep_dest_is_linked`, so the pre-fix code also declined —
# later, and with a message about the pin rather than about the symlink. What this axis pins
# is the invariant: an ENVIRONMENT VARIABLE MUST NOT BE ABLE TO SKIP A SAFETY GUARD. The
# guard now runs above every early return in the function.
set +e
OUT6=$( cd "$WORK/a/proj" && CYRIUS_RESOLVED=1 "$CYRIUS" deps 2>&1 ); RC6=$?
set -e
[ "$RC6" -ne 0 ] || fail "axis 6: deps SUCCEEDED under CYRIUS_RESOLVED=1 in a symlinked-lib tree"
echo "$OUT6" | grep -q 'SYMLINKED' || fail "axis 6: refused under CYRIUS_RESOLVED=1 but not for the symlink reason: $OUT6"

echo "PASS: deps_symlinked_lib_refused (8 axes: delegate-refuse, delegate-real, per-file, resolver-refuse, normal-op, read-only, install-unaffected, resolved-cannot-disarm)"
