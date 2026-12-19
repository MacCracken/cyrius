#!/bin/sh
# Gate: manifest key scans read DECLARATIONS, not prose (v6.5.37, A5).
#
# ⛔ THE `stdlib` HOLE IS THE FOURTH OCCURRENCE OF THE COMMENT-PROSE CLASS, AND IT WAS IN THE
# SHARED HELPER INTRODUCED TO END THE CLASS. v6.5.17 fixed it in `cmd_deps` (bayan's
# `[package] description` saying "foldable into stdlib per the sandhi pattern") and created
# `_toml_key_at`; v6.5.30 fixed the un-swept second copy (niyama, same phrase). Both fixes
# relied on `_toml_key_at`'s comment guard — which walks only the LEADING whitespace of a
# line and breaks at the first non-space, so a `#` that opens a comment MID-LINE was never
# seen. Reproduced at 6.5.36 with one line of ordinary prose:
#
#     modules = ["src/lib.cyr"]   # TODO: split; stdlib = ["math"] will move here
#
# -> the sidecar contained exactly `math`, and `cyrius deps` vendored math.cyr and NOTHING
# ELSE, silently, exit 0. Seven declared leaves reduced to one wrong one, in BOTH directions
# at once, because producer and consumer share the helper.
#
# ⚠ The decoy does not have to mention `stdlib` — the scan locks onto any array literal after
# the `#`. Axis 1's decoy is deliberately ordinary developer prose, not a crafted attack.
#
# ⛔ THE `name` SCAN HAD NO GUARDS AT ALL, and it decides the output FILENAME: no left
# boundary, no comment guard, no quote guard, no `[package]` anchor, and no
# `_dep_reject_unsafe_name` (which ran only on the --modular path). Three measured hijacks,
# axes 2-4: a comment, a `display_name` tail, and `../victim/pwned` — the last writing BOTH
# files outside dist/ before any message appeared.
#
# ⭐ 6.6.18 (D4, P4 option 2): `cyrius distlib` no longer reads `[deps] stdlib` (the union was
# removed; the sidecar is compile-verified), so axes 1 and 5 use `cyrius deps` — the reader of
# that key that remains, and the one a consumer runs — as their vehicle, and axis 5 also pins
# that the published sidecar is byte-identical with and without the key.
# 6.7.21 (test-suite pass B): the compiler under test failing to build what this gate stages (the CLI,
# cycc_aarch64) is a FAIL — it exited 77, so a broken compiler read as "could not run". CHANGELOG [6.7.21]
#
# 6.7.22: since 6.6.17 one reader takes the manifest line by line, so the filed decoys of axes 1, 2 and 4b sit
# where two or three of its rules refuse them and no single edit turned them red; axis 4's name led to a
# directory that was not there, so a writer that followed it left nothing to find. Each axis has a second decoy
# one rule alone holds, axis 4's directory exists, and every axis runs.
#
# MUTATION (programs/dev/mutate.cyr runs these): a comment line read as a line; the rest of a value's line read
# as one; a key matched on its tail; any bundle name taken; a table header read out of a comment; the declared
# leaves published.
# mutant: comment_read cbt/manifest.cyr _toml_line "    var c = load8(buf + p);\n    if (c == 91) {" => "    if (load8(buf + p) == 35) { p = _toml_skip_ws(buf, n, p + 1); }\n    var c = load8(buf + p);\n    if (c == 91) {" -> "axis 1: lib/string.cyr was not vendored"
# mutant: value_tail_read cbt/manifest.cyr _toml_line "    return _toml_eol(buf, n, _toml_skip_value(buf, n, p));" => "    p = _toml_skip_ws(buf, n, _toml_skip_value(buf, n, p));\n    if (p < n && load8(buf + p) == 35) { return p + 1; }\n    return _toml_eol(buf, n, p);" -> "axis 2: dist/realprobe.cyr missing"
# mutant: key_tail cbt/manifest.cyr _toml_find "            if (load64(&info + 16) == kl) {\n                if (memeq(buf + load64(&info + 8), key, kl) == 1) {" => "            if (load64(&info + 16) >= kl) {\n                if (memeq(buf + load64(&info + 8) + load64(&info + 16) - kl, key, kl) == 1) {" -> "axis 3: dist/realprobe.cyr missing"
# mutant: any_name cbt/commands/distlib/distlib.cyr _distlib_bad_pkg_name "if (_distlib_valid_profile(name) == 1) { return 0; }" => "return 0;" -> "file(s) written outside dist/ from a traversal name"
# mutant: header_in_comment cbt/manifest.cyr _toml_line "    var c = load8(buf + p);\n    if (c == 91) {" => "    if (load8(buf + p) == 35) { while (load8(buf + p) != 91 && load8(buf + p) != 10) { p = p + 1; } }\n    var c = load8(buf + p);\n    if (c == 91) {" -> "axis 4b: the COMMENTED [lib] header's module list was bundled"
# mutant: declared_union cbt/commands/distlib/distlib.cyr cmd_distlib "var named_deps = _distlib_named_deps(mbuf, mlen);" => "var named_deps = _distlib_named_deps(mbuf, mlen);\n    var _du = _mf_strs(\"deps\", \"stdlib\");\n    var _di = 0;\n    while (_du != 0 && _di < vec_len(_du)) { vec_push(req_leaves, vec_get(_du, _di)); _di = _di + 1; }" -> "axis 5: the sidecar changed"
# CHANGELOG [6.7.22]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYRIUS=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
[ -x "$CYRIUS" ] || { echo "FAIL: manifest_scan_decoys: no CLI at $CYRIUS"; exit 1; }
VER=$(cat "$ROOT/VERSION")
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: manifest_scan_decoys: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
FAILS=0
fail() { echo "FAIL: manifest_scan_decoys: $1"; FAILS=$((FAILS + 1)); }   # every axis runs: each has its own mutant
# The CLI resolves its tools from its own directory, and distlib's verify needs the aarch64
# cross compiler too — staged from this tree (a FAIL if that cannot be done — 6.7.21).
CC=${CYCC:-"$ROOT/build/cycc"}
mkdir -p "$WORK/tools" && cp "$CYRIUS" "$WORK/tools/cyrius" && cp "$CC" "$WORK/tools/cycc" \
    && ( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$WORK/tools/cycc_aarch64" 2>/dev/null ) \
    && chmod +x "$WORK/tools/cyrius" "$WORK/tools/cycc" "$WORK/tools/cycc_aarch64" \
    || { echo "FAIL: manifest_scan_decoys: could not stage cycc + cycc_aarch64 beside the CLI — the compiler under test did not build it"; exit 1; }
CYRIUS="$WORK/tools/cyrius"
# 6.7.22: and a home of its own holding this tree's lib/ — run by hand, the fixtures vendored the installed
# release's stdlib from ~/.cyrius, and with none installed every axis blamed a comment. CHANGELOG [6.7.22]
CYRIUS_HOME="$WORK/home"; export CYRIUS_HOME
mkdir -p "$CYRIUS_HOME/versions/$VER" && cp -R "$ROOT/lib" "$CYRIUS_HOME/versions/$VER/lib" \
    || { echo "FAIL: manifest_scan_decoys: cannot stage the stdlib"; exit 1; }
# CYRIUS_RESOLVED=1: a fixture pinning another version would re-exec a binary built before
# these fixes and the gate would silently test OLD code.
run() { ( cd "$1" && CYRIUS_RESOLVED=1 "$CYRIUS" distlib 2>&1 ); }
rundeps() { ( cd "$1" && CYRIUS_RESOLVED=1 "$CYRIUS" deps 2>&1 ); }

mk() {  # mk <dir> <manifest-body>
    d="$WORK/$1"; mkdir -p "$d/src"
    echo 'fn probe_entry(): i64 { return 1; }' > "$d/src/lib.cyr"
    printf '%s\n' "$2" > "$d/cyrius.cyml"
    echo "$d"
}

# ── axis 1: an inline-comment `stdlib = [...]` must NOT win ─────────────────────────
A=$(mk a "[package]
name = \"probe\"
version = \"0.1.0\"
cyrius = \"$VER\"

[lib]
modules = [\"src/lib.cyr\"]   # TODO: split; stdlib = [\"math\"] will move here

[deps]
# stdlib = [\"math\"]
stdlib = [\"string\", \"fmt\", \"alloc\", \"io\", \"vec\", \"str\", \"syscalls\"]")
rundeps "$A" >/dev/null 2>&1 || true
for l in string fmt alloc io vec str syscalls; do
    [ -f "$A/lib/$l.cyr" ] || fail "axis 1: lib/$l.cyr was not vendored — a comment won the scan, the real [deps] stdlib was not used"
done
[ ! -f "$A/lib/math.cyr" ] || fail "axis 1: lib/math.cyr was vendored — a comment was read as the declaration"

# ── axis 2: a commented `name = ...` must NOT name the bundle ───────────────────────
# above the table, and after a value inside it, ahead of the real key
B=$(mk b "# The package name = \"the crate identifier\"
[package]
version = \"0.1.0\"   # name = \"wrongprobe\"
name = \"realprobe\"
cyrius = \"$VER\"
[lib]
modules = [\"src/lib.cyr\"]
[deps]
stdlib = [\"alloc\"]")
run "$B" >/dev/null 2>&1 || true
[ -f "$B/dist/realprobe.cyr" ] || fail "axis 2: dist/realprobe.cyr missing — a comment named the bundle ($(ls "$B/dist" 2>/dev/null | tr '\n' ' '))"

# ── axis 3: `display_name` must NOT match on its `name` tail ────────────────────────
C=$(mk c "[package]
display_name = \"WRONG\"
name = \"realprobe\"
version = \"0.1.0\"
cyrius = \"$VER\"
[lib]
modules = [\"src/lib.cyr\"]
[deps]
stdlib = [\"alloc\"]")
run "$C" >/dev/null 2>&1 || true
[ -f "$C/dist/realprobe.cyr" ] || fail "axis 3: dist/realprobe.cyr missing — 'display_name' matched ($(ls "$C/dist" 2>/dev/null | tr '\n' ' '))"
[ ! -f "$C/dist/WRONG.cyr" ] || fail "axis 3: dist/WRONG.cyr was written from display_name"

# ── axis 4: a traversal name is refused, and writes NOTHING outside dist/ ───────────
D=$(mk d "[package]
name = \"../victim/pwned\"
version = \"0.1.0\"
cyrius = \"$VER\"
[lib]
modules = [\"src/lib.cyr\"]
[deps]
stdlib = [\"alloc\"]")
# the directory the name leads to exists, or a writer that followed it would fail to open the file
mkdir -p "$D/dist" "$D/victim"
RCD=0; run "$D" > "$WORK/d.out" 2>&1 || RCD=$?
ESCAPED=$(find "$WORK/d" -name 'pwned*' 2>/dev/null | wc -l | tr -d ' ')
[ "$ESCAPED" -eq 0 ] || fail "axis 4: $ESCAPED file(s) written outside dist/ from a traversal name"
[ "$RCD" -ne 0 ] && grep -qF "[package] name '../victim/pwned' cannot name a bundle" "$WORK/d.out" \
    || fail "axis 4: the traversal name was not refused by name (exit $RCD): $(head -1 "$WORK/d.out")"

# ── axis 4b: a commented SECTION HEADER must not redirect the module list ──────────
# ⛔ THE SAME COMMENT-PROSE CLASS ONE LEVEL UP. Every `[section]` scan in cbt/ was a bare
# `memeq(buf + si, "[lib]", 5)` at a raw byte offset — nine of them — so a comment naming a
# section won the scan. One line of ordinary migration prose redirected which SOURCE FILES
# got bundled: the artifact contained `decoy_fn` and not `real_fn`.
#
# ⚠ THE INNER `modules` KEY TEST WAS ALREADY bol+comment-guarded (v6.0.36) AND DID NOT SAVE
# IT. Guarding the key while leaving the header unguarded just means the search starts from
# the wrong place and then finds a correctly-formatted key belonging to the wrong section —
# a guard is only as good as the position it is applied from.
# The second decoy is the shape today's line reader could meet: a comment naming [lib] inside another
# table, above that table's own `modules`.
mkdir -p "$WORK/f/src"
echo 'fn realsec_fn(): i64 { return 1; }'  > "$WORK/f/src/real.cyr"
echo 'fn decoysec_fn(): i64 { return 2; }' > "$WORK/f/src/decoy.cyr"
cat > "$WORK/f/cyrius.cyml" <<EOF
[package]
name = "secprobe"
version = "0.1.0"
cyrius = "$VER"
# note: [lib] modules = ["src/decoy.cyr"] was the old layout
[lib.decoy]
# [lib] kept these until the split
modules = ["src/decoy.cyr"]
[lib]
modules = ["src/real.cyr"]
[deps]
stdlib = ["alloc"]
EOF
run "$WORK/f" >/dev/null 2>&1 || true
[ -f "$WORK/f/dist/secprobe.cyr" ] || fail "axis 4b: no bundle produced"
grep -qs 'realsec_fn' "$WORK/f/dist/secprobe.cyr" || fail "axis 4b: the real module was not bundled — a commented [lib] header won the scan"
! grep -qs 'decoysec_fn' "$WORK/f/dist/secprobe.cyr" || fail "axis 4b: the COMMENTED [lib] header's module list was bundled"

# ── axis 5: ANTI-VACUOUS — an ordinary manifest still works ─────────────────────────
# Without this, refusing everything passes axes 1-4.
E=$(mk e "[package]
name = \"cleanprobe\"
version = \"0.1.0\"
cyrius = \"$VER\"
[lib]
modules = [\"src/lib.cyr\"]
[deps]
stdlib = [\"alloc\", \"io\"]")
echo 'fn probe_entry(): i64 { return alloc(8); }' > "$E/src/lib.cyr"
rundeps "$E" >/dev/null 2>&1 || true
[ -f "$E/lib/alloc.cyr" ] && [ -f "$E/lib/io.cyr" ] || fail "axis 5: an ordinary [deps] stdlib was not vendored — the guards reject valid input"
run "$E" >/dev/null 2>&1 || true
[ -f "$E/dist/cleanprobe.cyr" ] || fail "axis 5: an ordinary manifest produced no bundle — the guards reject valid input"
[ -f "$E/dist/cleanprobe.deps" ] || fail "axis 5: an ordinary manifest produced no sidecar"
grep -qsx 'alloc' "$E/dist/cleanprobe.deps" || fail "axis 5: the sidecar lost the leaf its bundle references"
cp "$E/dist/cleanprobe.deps" "$WORK/e_with.deps" 2>/dev/null || : > "$WORK/e_with.deps"
sed -i.bak '/^\[deps\]/,$d' "$E/cyrius.cyml" && rm -f "$E/cyrius.cyml.bak"
run "$E" >/dev/null 2>&1 || true
cmp -s "$WORK/e_with.deps" "$E/dist/cleanprobe.deps" || fail "axis 5: the sidecar changed when the [deps] stdlib key was removed — declared leaves are being published"

[ "$FAILS" = 0 ] || { echo "FAIL: manifest_scan_decoys ($FAILS)"; exit 1; }
echo "PASS: manifest_scan_decoys (inline-comment stdlib, comment name, display_name, traversal, commented section header, ordinary manifest; the sidecar never depends on the key)"
