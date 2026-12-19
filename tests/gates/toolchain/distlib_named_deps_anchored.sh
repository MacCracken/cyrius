#!/bin/sh
# v6.5.28 — `_distlib_named_deps` must recognise a `[deps.X]` SECTION HEADER only, never the
# same text appearing in comment prose.
#
# THE BUG. The exclude-set scan matched the literal `[deps.` ANYWHERE in the manifest buffer
# with no line anchoring (`_distlib_named_deps`, cbt/commands/distlib/modular.cyr), so a comment explaining the layout registered
# its example dep as a real one. Because that set means "this is a fold, not a stdlib leaf",
# the named leaf was then EXCLUDED from the generated `.deps` sidecar. Filed from patra
# (11 leaves emitted against 12 declared, `sakshi` missing) and confirmed in libro.
# Silent packaging corruption: the BUNDLE stays correct, so nothing fails — only a clean-room
# consumer resolving from the sidecar comes up short, which is what the sidecar is FOR.
#
# ⚠ THE UPSTREAM SYMPTOM NO LONGER REPRODUCES. At patra 1.13.8 the manifest contains no
# `[deps.` text at all (the triggering comment was removed upstream), so the end-to-end
# repro in the filing is gone. This gate therefore tests the PARSER RULE directly rather than
# re-staging a consumer tree — a defect whose only witness has been edited away still needs a
# regression test, and one that depends on a third-party file staying wrong is not a test.
#
# MUTATION (programs/dev/mutate.cyr runs these): a comment read as a header; a multi-line value read line by line; no
# header collected; a named dep written to the plain sidecar.
# mutant: comment_is_header cbt/commands/distlib/modular.cyr _distlib_named_deps "p = _toml_line(mbuf, mlen, p, &info);" => "while (p < mlen && (load8(mbuf + p) == 35 || load8(mbuf + p) == 32)) { p = p + 1; }\n        p = _toml_line(mbuf, mlen, p, &info);" -> "axis 1: a commented [deps.X] excluded its leaf"
# mutant: string_is_header cbt/commands/distlib/modular.cyr _distlib_named_deps "p = _toml_line(mbuf, mlen, p, &info);" => "var ls = p;\n        p = _toml_line(mbuf, mlen, p, &info);\n        if (load64(&info) == 3) { p = _toml_eol(mbuf, mlen, ls); }" -> "axis 2: a [deps.fmt] inside a multi-line string"
# mutant: none_collected cbt/commands/distlib/modular.cyr _distlib_named_deps "{ vec_push(named_deps, nd); }" => "{ }" -> "axis 3 (anti-vacuous)"
# mutant: sidecar_lists_dep cbt/commands/distlib/distlib.cyr cmd_distlib "if (is_nd == 0) {" => "if (is_nd >= 0) {" -> "axis 4: rc="
# CHANGELOG [6.7.22]
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
fail=0
#
# 6.6.20 — axes 1-3 were GREPS FOR THE OLD SCANNER'S TEXT (`bol == 1 && ndi + 6 …`, `in_cmt = 1`,
# `vec_push(named_deps, nd)`), so they pinned an implementation, not the rule — and the rule had
# a hole they could not see: a `[deps.X]` at the start of a line INSIDE a `"""` value registered
# X. `_distlib_named_deps` now reads headers through the resolver's own rule (`_dep_hdr_name`, cbt/deps/keys.cyr, on
# `_toml_line`, cbt/manifest.cyr), and these axes test the RULE: a built CLI, a manifest, and the
# `--modular` index it writes (a named dep's leaf is left out of the index; any other is listed).
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: distlib-named-deps-anchored: no compiler at $CC"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: distlib-named-deps-anchored: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
if [ -n "${CYRIUS_GATE_CLI:-}" ]; then
    [ -x "$CYRIUS_GATE_CLI" ] || { echo "FAIL: distlib-named-deps-anchored: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is not executable"; exit 1; }
    # an EMPTY file "executes" (as an empty shell script, exit 0): named, not read as a CLI doing nothing
    [ -s "$CYRIUS_GATE_CLI" ] || { echo "FAIL: distlib-named-deps-anchored: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is EMPTY"; exit 1; }
    cp "$CYRIUS_GATE_CLI" "$W/cyrius"
else
    cat cbt/cyrius.cyr | "$CC" > "$W/cyrius" 2>/dev/null || { echo "FAIL: distlib-named-deps-anchored: cbt/cyrius.cyr does not build"; exit 1; }
    [ -s "$W/cyrius" ] || { echo "FAIL: distlib-named-deps-anchored: cbt/cyrius.cyr built an EMPTY binary"; exit 1; }
fi
# The verify of axis 4 compiles for every target with the cycc and cycc_aarch64 beside the CLI: the compiler
# under test and one it builds. With none there the CLI took the caller's home's. CHANGELOG [6.7.22]
cp "$CC" "$W/cycc" && "$CC" < src/main_aarch64.cyr > "$W/cycc_aarch64" 2>/dev/null && [ -s "$W/cycc_aarch64" ] \
    || { echo "FAIL: distlib-named-deps-anchored: could not stage cycc + cycc_aarch64 beside the CLI — the compiler under test did not build it"; exit 1; }
chmod +x "$W/cyrius" "$W/cycc" "$W/cycc_aarch64"
P="$W/q"; mkdir -p "$P/src"
cat > "$P/cyrius.cyml" <<'EOF'
[package]
name = "q"
version = "0.0.1"
language = "cyrius"
description = """
To vendor us, write:
[deps.fmt]
"""

# [deps.math] — layout notes: a comment that BEGINS with a header
  # [deps.alloc] — and an indented one

[lib]
modules = ["src/a.cyr"]

  [deps.str]
path = "../nowhere"
modules = []

[ deps.vec ]
path = "../nowhere"
modules = []
EOF
printf 'include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/math.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
fn q_a(): i64 { return 4; }
' > "$P/src/a.cyr"
rc=0; ( cd "$P" && "$W/cyrius" distlib --modular > "$W/out" 2>&1 ) || rc=$?
IDX="$P/dist/q/index.cyml"
row=$(grep '^a = ' "$IDX" 2>/dev/null || true)
# axis 1 — comment prose (at column 0 and indented) does not register a dep.
case "$row" in
    *'"lib:math"'*'"lib:alloc"'*) echo "  ok axis 1: a commented [deps.math] / indented # [deps.alloc] register nothing (both leaves listed)" ;;
    *) echo "  FAIL axis 1: a commented [deps.X] excluded its leaf (rc=$rc): [$row] $(head -2 "$W/out")"; fail=1 ;;
esac
# axis 2 — a `[deps.X]` line inside a multi-line string value is not a header.
case "$row" in
    *'"lib:fmt"'*) echo "  ok axis 2: a [deps.fmt] inside a \"\"\" description registers nothing (lib:fmt listed)" ;;
    *) echo "  FAIL axis 2: a [deps.fmt] inside a multi-line string excluded its leaf: [$row]"; fail=1 ;;
esac
# axis 3 (ANTI-VACUOUS) — real headers, indented or spaced, ARE collected.
if [ "$rc" -eq 0 ] && [ -n "$row" ] && ! printf '%s' "$row" | grep -q 'lib:str"\|lib:vec"'; then
    echo "  ok axis 3: the real '  [deps.str]' and '[ deps.vec ]' headers exclude their leaves"
else
    echo "  FAIL axis 3 (anti-vacuous): rc=$rc, a real [deps.X] header was not collected: [$row]"; fail=1
fi

# axis 4 (BEHAVIOURAL) — the PLAIN `cyrius distlib` sidecar, the artifact the defect was filed
# against (patra's dist/patra.deps: 11 leaves against 12 declared). On the same manifest it must
# list exactly the four leaves no real header claims — string, fmt, math (commented at column 0)
# and alloc (an indented comment) — and leave out str and vec (real headers). 6.7.16: this
# replaces reading another checkout's sidecar ($HOME/Repos/patra/dist/patra.deps), a file this
# tree's CLI never wrote; a language does not gate on other projects
# (docs/development/issues/archived/2026-10-19-gates-read-other-projects-checkouts.md).
rc4=0; ( cd "$P" && "$W/cyrius" distlib > "$W/out4" 2>&1 ) || rc4=$?
leaves=$(grep -v '^#' "$P/dist/q.deps" 2>/dev/null | grep . | sort | tr '\n' ' ' || true)
if [ "$rc4" -eq 0 ] && [ "$leaves" = "alloc fmt math string " ]; then
    echo "  ok axis 4: the plain sidecar dist/q.deps lists exactly alloc fmt math string (str, vec excluded)"
else
    echo "  FAIL axis 4: rc=$rc4, dist/q.deps lists [${leaves% }], want [alloc fmt math string]: $(head -3 "$W/out4")"; fail=1
fi

[ "$fail" -eq 0 ] || { echo "FAIL: distlib-named-deps-anchored"; exit 1; }
echo "PASS: distlib-named-deps-anchored — only real [deps.X] section headers register, comment prose does not"
