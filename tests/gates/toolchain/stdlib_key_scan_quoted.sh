#!/bin/sh
# v6.5.30 — the `[deps] stdlib` key scan must not match the word inside a QUOTED VALUE,
# in EVERY copy of the scan — not just the one that was filed.
#
# ⛔ THE DEFECT, AND WHY IT IS HERE TWICE. niyama's `[package] description` reads
# "...foldable into stdlib per sandhi pattern", eleven lines above its real `[deps] stdlib`
# key. The identifier-boundary guard passes (preceded by a space) and the comment-line guard
# passes (not a `#` line), so `_distlib_union_declared_stdlib` locked onto the DESCRIPTION,
# `_parse_toml_str_array` walked forward to the next `[` — a section header — and returned
# empty. Zero leaves meant the `vec_len(req_leaves) > 0` guard was false and `cyrius distlib`
# wrote **no sidecar at all**, silently, for a bundle that was otherwise correct.
#
# ⚠ THIS IS THE SAME BUG, THE SAME PHRASE, AND THE SAME MANIFEST SHAPE AS THE bayan DEFECT
# FIXED AT v6.5.17 — bayan's description says "foldable into stdlib per the sandhi pattern"
# too. That fix corrected `cmd_deps` and introduced the shared `_toml_key_at` helper. It did
# NOT sweep the other two copies of the scan, so the identical defect sat in
# `_distlib_union_declared_stdlib` and `_libsync_declared_mods` for thirteen releases and
# re-surfaced through a different consumer. The lesson is the one the `_cfo` family taught
# four times over: GREP THE SHAPE, NOT THE SITE. Hence axis 3 — a STRUCTURAL axis that fails
# if any copy of the scan drifts back to a hand-rolled guard.
#
# ⭐ 6.6.18 (D4, P4 option 2): `cyrius distlib` no longer reads `[deps] stdlib` at all — its
# union was removed and the sidecar is compile-verified — so the behavioural axes moved to
# `cyrius deps`, the scan that still reads the key (it vendors the declared leaves into ./lib).
# Axis 4 pins the other half: the published sidecar is byte-identical with and without the key.
# Axis 3's floor dropped from 3 scan sites to 2 (the distlib union's copy is gone).
# 6.7.21 (test-suite pass B): the compiler under test failing to build what this gate stages (the CLI,
# cycc_aarch64) is a FAIL — it exited 77, so a broken compiler read as "could not run". CHANGELOG [6.7.21]
#
# Re-run by programs/dev/mutate.cyr (6.7.22): the filed byte scan itself (the first 'stdlib' anywhere, then the
# next '['), `lib sync` reading the key past the one helper, distlib publishing the declared leaves.
# mutant: byte_scan cbt/deps/keys.cyr _dep_declared_stdlib "var v = _toml_find(buf, n, \"deps\", \"stdlib\");" => "var v = 0;\n    while (v + 6 < n && memeq(buf + v, \"stdlib\", 6) == 0) { v = v + 1; }\n    while (v < n && load8(buf + v) != 91) { v = v + 1; }\n    if (load8(buf + v + 1) != 34) { return 0; }" -> "axis 1: no lib/syscalls.cyr"
# mutant: own_reader cbt/commands/lib_sync.cyr _libsync_declared_mods "_dep_declared_stdlib(_mf_buf, _mf_len)" => "_mf_strs(\"deps\", \"stdlib\")" -> "axis 3 (structural): [deps] stdlib is read outside"
# mutant: declared_union cbt/commands/distlib/distlib.cyr cmd_distlib "var named_deps = _distlib_named_deps(mbuf, mlen);" => "var named_deps = _distlib_named_deps(mbuf, mlen);\n    var _du = _mf_strs(\"deps\", \"stdlib\");\n    var _di = 0;\n    while (_du != 0 && _di < vec_len(_du)) { vec_push(req_leaves, vec_get(_du, _di)); _di = _di + 1; }" -> "axis 4: the sidecar changed"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CLI=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
# 6.7.22: a missing CLI is a FAIL. It fell back to ~/.cyrius/bin/cyrius, the last release's scan.
[ -x "$CLI" ] || { echo "FAIL: stdlib_key_scan_quoted: no CLI at $CLI"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
cd "$ROOT"
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: stdlib_key_scan_quoted: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/pkg/src" "$W/pkg/dist" "$W/home/bin"
# The CLI resolves its tools from its own directory; distlib's verify (axis 4) also needs the
# aarch64 cross compiler, built from this tree.
cp "$CC" "$W/home/bin/cycc" && cp "$CLI" "$W/home/bin/cyrius" \
    && "$CC" < src/main_aarch64.cyr > "$W/home/bin/cycc_aarch64" 2>/dev/null \
    && chmod +x "$W/home/bin/cycc" "$W/home/bin/cyrius" "$W/home/bin/cycc_aarch64" \
    || { echo "FAIL: stdlib_key_scan_quoted: could not stage cycc + cycc_aarch64 beside the CLI — the compiler under test did not build it"; exit 1; }
CLI="$W/home/bin/cyrius"
cp -R "$ROOT/lib" "$W/home/lib"
CYRIUS_HOME="$W/home"; export CYRIUS_HOME
cd "$W/pkg"
fail=0

# The manifest shape that triggers it: `stdlib` inside a quoted description, ABOVE the key.
manifest() {  # manifest <with-stdlib-key: 1|0>
    printf '[package]\nname = "qz"\nversion = "0.1.0"\ndescription = "qz — a thing; foldable into stdlib per sandhi pattern"\n\n' > cyrius.cyml
    [ "$1" = 1 ] && printf '[deps]\nstdlib = ["syscalls", "string"]\n\n' >> cyrius.cyml
    printf '[lib]\nmodules = ["src/a.cyr"]\n' >> cyrius.cyml
}
manifest 1
printf 'fn qz_one(): i64 { return strlen("q"); }\n' > src/a.cyr
printf 'include "src/a.cyr"\n' > src/lib.cyr

# ── axes 1-2: `cyrius deps` finds the REAL key below the quoted 'stdlib' ─────────────────
rc=0; CYRIUS_RESOLVED=1 "$CLI" deps > "$W/log" 2>&1 || rc=$?
if [ "$rc" -ne 0 ]; then
    echo "  FAIL premise: cyrius deps exited $rc; axes would pass vacuously"
    sed -n '1,4p' "$W/log" | sed 's/^/    /'
    echo "FAIL: stdlib-key-scan-quoted"; exit 1
fi
echo "  ok premise: cyrius deps ran"
if [ -f lib/syscalls.cyr ]; then
    echo "  ok axis 1: the declared leaves were vendored despite the quoted 'stdlib' above the key"
else
    echo "  FAIL axis 1: no lib/syscalls.cyr — the scan matched 'stdlib' inside the description and resolved nothing"
    fail=1
fi
if [ -f lib/string.cyr ]; then
    echo "  ok axis 2: both declared leaves present (syscalls, string)"
else
    echo "  FAIL axis 2 (anti-vacuous): lib/string.cyr missing — the key parsed short"; fail=1
fi

# ── axis 4: the published sidecar does not depend on the key ─────────────────────────────
D4=0; CYRIUS_RESOLVED=1 "$CLI" distlib > "$W/d1.log" 2>&1 || D4=$?
if [ "$D4" -eq 0 ] && [ -f dist/qz.deps ]; then cp dist/qz.deps "$W/with.deps"
else echo "  FAIL axis 4 premise: distlib exited $D4 / no sidecar: $(head -3 "$W/d1.log" | tr '\n' ' ')"; fail=1; fi
manifest 0
CYRIUS_RESOLVED=1 "$CLI" distlib > "$W/d2.log" 2>&1 || true
if [ -f "$W/with.deps" ] && cmp -s "$W/with.deps" dist/qz.deps; then
    echo "  ok axis 4: the sidecar is byte-identical with and without a [deps] stdlib key [$(grep -v '^#' dist/qz.deps | tr '\n' ' ')]"
else
    echo "  FAIL axis 4: the sidecar changed when the [deps] stdlib key was removed — declared leaves are being published"; fail=1
fi

cd "$ROOT"
# axis 3 (structural). 6.6.20: the scan is gone — `[deps] stdlib` is read by ONE helper on the
# one manifest reader (`_dep_declared_stdlib` -> `_toml_find(buf, n, "deps", "stdlib")`,
# cbt/deps/keys.cyr), and every reader of the key calls it. This axis counted `"stdlib", 6` byte
# scans and required each to route through `_toml_key_at`; a fourth hand-rolled copy is exactly
# what it exists to catch, so it now requires there be NO byte scan and that both readers (cmd_deps,
# `lib sync`'s _libsync_declared_mods) call the helper.
# `{ grep -c … || true; }`: with no raw scan left grep -c exits 1 (no file matched) — the PASSING
# case — and under `bash -eo pipefail` that failed the pipeline and ended the gate. CHANGELOG [6.7.18]
raw=$({ grep -c '"stdlib", 6' $(find cbt/commands cbt/deps -name '*.cyr' | LC_ALL=C sort) || true; } | awk -F: '{s+=$2} END{print s}')
users=$({ grep -c '_dep_declared_stdlib(' $(find cbt/commands cbt/deps -name '*.cyr' | LC_ALL=C sort) || true; } | awk -F: '{s+=$2} END{print s}')
# 6.7.22: and nothing else names the key. The count alone (a definition and two calls) was met by cmd_deps'
# two calls with `lib sync` reading it some other way.
other=$({ grep -rn '"deps", "stdlib"' cbt || true; } | { grep -v '^cbt/deps/keys\.cyr:' || true; })
if [ "$raw" -ne 0 ]; then
    echo "  FAIL axis 3 (structural): $raw raw \"stdlib\", 6 byte scan(s) in cbt/ — a hand-rolled key scan has been reintroduced"
    fail=1
elif [ -n "$other" ]; then
    echo "  FAIL axis 3 (structural): [deps] stdlib is read outside _dep_declared_stdlib: $(printf '%s' "$other" | tr '\n' ' ')"
    fail=1
elif ! grep -q '_toml_find(buf, n, "deps", "stdlib")' cbt/deps/keys.cyr || [ "$users" -lt 3 ]; then
    echo "  FAIL axis 3 (structural): the [deps] stdlib readers do not all go through _dep_declared_stdlib (definition + $((users - 1)) caller(s); want 2)"
    fail=1
else
    echo "  ok axis 3: no raw stdlib byte scan; cmd_deps and lib sync read [deps] stdlib through _dep_declared_stdlib"
fi

[ "$fail" -eq 0 ] || { echo "FAIL: stdlib-key-scan-quoted"; exit 1; }
echo "PASS: stdlib-key-scan-quoted — a quoted 'stdlib' never masquerades as the key, in every copy of the scan; the sidecar never depends on the key"
