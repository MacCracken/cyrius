#!/bin/sh
# lib_sync_reads_groups.sh — `cyrius lib sync` (and `cyrius update`, which runs it) reads a
# `[deps] stdlib` list the way `cyrius deps` does: a [groups] name, the built-in `std` group and
# a group's own name expand to their leaves.
#
# 6.7.20 (met in lane cbtref while fixing D15). `lib sync` took every declared name for a leaf
# stem, so a group was "not in the snapshot". MEASURED on the 6.7.20 wave-1 CLI:
# `stdlib = ["std", "core", "unicode"]` beside `[groups] core = ["string", "fmt"]` — `cyrius deps`
# rc 0; `cyrius lib sync` and `cyrius update` rc 1, "error: declared [deps].stdlib module(s) not
# found in the snapshot: - std - core", nothing copied. `_libsync_declared_mods`
# (cbt/commands/lib_sync.cyr) now expands through `_dep_expand_groups` against the snapshot dir.
#
# Each row compares lib/ (diff -r) with a CONTROL project that declares the same leaves by name,
# synced by the same CLI — the expected set never comes from the expansion under test.
#   L1 the built-in `std`; L2 a manifest group beside a directory family (`unicode`); L3 a group
#   listing its own name that is a leaf (6.7.20's D15: `fmt = ["fmt", "vec"]` is fmt and vec);
#   L4 one listing its own name that no leaf has (`std = ["std", "fmt"]` is fmt); L5 `cyrius
#   update` on L1's manifest; L6 a name that is neither a group nor a snapshot leaf is still
#   refused by name, and the group beside it is not, nothing copied. L7 / L8 (6.7.20, met in lane
#   w3lib): a refusal the manifest read names — a refused [test] stdlib leaf (and `cyrius update`
#   on it, L7b), a value that never closes — stops the sync: rc 1, nothing copied.
#
# Hermetic: a mktemp CYRIUS_HOME holding the in-tree lib/ as the pin's snapshot and the CLI built
# FROM SOURCE. CYRIUS_GATE_CLI=<built cyrius> runs it where build/cycc is foreign; else a
# non-Linux host SKIPs.
#
# Mutation ledger (MEASURED, each mutant built from cbt/ and run via CYRIUS_GATE_CLI):
#   the CLI before the fix (no expansion in lib sync)             -> L1-L6 red (L6: "- core" named)
#   the expansion without the snapshot dir (`_dep_expand_groups(mods, 0)`) -> L3 red
#   the built-in `std` not registered                             -> L1 L5 red
#   (6.7.20 w3lib) the bcb25256a CLI: a named refusal not returned  -> L7 L7b L8 red (rc 0 each;
#                                                                      L8 synced all 114 files)
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
OS=$(uname -s 2>/dev/null || echo unknown)
G=lib_sync_reads_groups
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'chmod -R u+w "$W" 2>/dev/null || true; rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
V=$(tr -d '[:space:]' < "$ROOT/VERSION")

nohost() {
    if [ "$OS" = Linux ]; then echo "FAIL: $G: $1"; exit 1; fi
    echo "SKIP: $G: $1 (pass CYRIUS_GATE_CLI=<built cyrius> to run here)"; exit 77
}
if [ -n "${CYRIUS_GATE_CLI:-}" ]; then
    [ -x "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is not executable"; exit 1; }
    # an EMPTY file "executes" (as an empty shell script, exit 0) and would read as a CLI doing nothing
    [ -s "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is EMPTY"; exit 1; }
    cp "$CYRIUS_GATE_CLI" "$W/cyrius"
else
    [ -x "$CC" ] || nohost "build/cycc missing"
    ( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$W/cyrius" 2>/dev/null ) || nohost "could not build cbt/cyrius.cyr"
    [ -s "$W/cyrius" ] || nohost "cbt/cyrius.cyr built an EMPTY binary"
fi
chmod +x "$W/cyrius"
"$W/cyrius" --version >/dev/null 2>&1 || nohost "the CLI under test does not execute here"
H="$W/home"; mkdir -p "$H/versions/$V/bin" "$H/versions/$V/lib"
cp -r "$ROOT/lib/." "$H/versions/$V/lib/"
cp "$W/cyrius" "$H/versions/$V/bin/cyrius"; chmod +x "$H/versions/$V/bin/cyrius"
printf '%s\n' "$V" > "$H/current"; ln -s "$H/versions/$V/bin" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
CY="$H/versions/$V/bin/cyrius"
export CYRIUS_HOME="$H"

mkp() {   # $1 = project dir; stdin = the [groups] / [deps] lines
    mkdir -p "$1/src"
    { printf '[package]\nname = "p"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n' "$V"; cat; } > "$1/cyrius.cyml"
    printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$1/src/main.cyr"
}
run() {   # $1 = project dir, $2.. = verb; sets rc, writes $1.out / $1.err
    d=$1; shift
    rc=0; if ( cd "$d" && "$CY" "$@" > "$d.out" 2> "$d.err" ); then rc=0; else rc=$?; fi
}
nfiles() { find "$1/lib" -type f 2>/dev/null | wc -l | tr -d ' '; }
same() {  # $1 = project, $2 = control: both synced rc 0, lib/ trees equal and non-empty
    [ "$(nfiles "$1")" -gt 0 ] && diff -r "$1/lib" "$2/lib" >/dev/null
}
ctl() {   # $1 = control dir, $2 = the leaf list (TOML array body)
    printf '[deps]\nstdlib = [%s]\n' "$2" | mkp "$1"
    run "$1" lib sync
    [ "$rc" -eq 0 ] || { echo "FAIL: $G: control $1 (stdlib = [$2]) did not sync: $(head -2 "$1.err")"; exit 1; }
}
firsterr() { head -2 "$1.err" | tr '\n' '|'; }

# ── L1: the built-in `std` group ─────────────────────────────────────────────────────────────
ctl "$W/c1" '"string", "fmt", "alloc", "io", "vec", "str", "syscalls"'
P="$W/l1"; mkp "$P" <<'EOF'
[deps]
stdlib = ["std"]
EOF
run "$P" lib sync
if [ "$rc" -eq 0 ] && same "$P" "$W/c1"; then
    ok "L1 stdlib = [\"std\"]: lib sync vendors the std group's leaves ($(nfiles "$P") files, = the explicit list)"
else bad "L1 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi

# ── L2: a manifest group beside a directory family ──────────────────────────────────────────
ctl "$W/c2" '"string", "fmt", "unicode"'
P="$W/l2"; mkp "$P" <<'EOF'
[groups]
core = ["string", "fmt"]

[deps]
stdlib = ["core", "unicode"]
EOF
run "$P" lib sync
if [ "$rc" -eq 0 ] && same "$P" "$W/c2" && [ -d "$P/lib/unicode" ]; then
    ok "L2 core = [\"string\", \"fmt\"], stdlib = [\"core\", \"unicode\"]: string, fmt and the lib/unicode/ family"
else bad "L2 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi

# ── L3: a group listing its own name that is a leaf (D15) ───────────────────────────────────
ctl "$W/c3" '"fmt", "vec"'
P="$W/l3"; mkp "$P" <<'EOF'
[groups]
fmt = ["fmt", "vec"]

[deps]
stdlib = ["fmt"]
EOF
run "$P" lib sync
if [ "$rc" -eq 0 ] && same "$P" "$W/c3" && [ -f "$P/lib/fmt.cyr" ]; then
    ok "L3 fmt = [\"fmt\", \"vec\"], stdlib = [\"fmt\"]: the fmt leaf and vec"
else bad "L3 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi

# ── L4: a group listing its own name that no leaf has — a cycle, as in `cyrius deps` ────────
ctl "$W/c4" '"fmt"'
P="$W/l4"; mkp "$P" <<'EOF'
[groups]
std = ["std", "fmt"]

[deps]
stdlib = ["std"]
EOF
run "$P" lib sync
if [ "$rc" -eq 0 ] && same "$P" "$W/c4" && [ ! -e "$P/lib/std.cyr" ]; then
    ok "L4 std = [\"std\", \"fmt\"] (the manifest's own std): fmt alone, no lib/std.cyr"
else bad "L4 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi

# ── L5: `cyrius update` runs the same sync ──────────────────────────────────────────────────
P="$W/l5"; mkp "$P" <<'EOF'
[deps]
stdlib = ["std"]
EOF
run "$P" update
if [ "$rc" -eq 0 ] && same "$P" "$W/c1"; then
    ok "L5 cyrius update with stdlib = [\"std\"]: rc 0, lib/ = the std group's leaves"
else bad "L5 (rc=$rc files=$(nfiles "$P")): $(grep -v '^===' "$P.err" | head -2 | tr '\n' '|')"; fi

# ── L6: a name that is neither a group nor a leaf is still refused; the group is not ──────────
P="$W/l6"; mkp "$P" <<'EOF'
[groups]
core = ["string"]

[deps]
stdlib = ["core", "nosuchleaf"]
EOF
run "$P" lib sync
if [ "$rc" -eq 1 ] && grep -qxF '  - nosuchleaf' "$P.err" && ! grep -qxF '  - core' "$P.err" && [ ! -d "$P/lib" ]; then
    ok "L6 stdlib = [\"core\", \"nosuchleaf\"]: refused rc 1 naming nosuchleaf alone, nothing copied"
else bad "L6 (rc=$rc lib=$([ -d "$P/lib" ] && echo present || echo absent)): $(firsterr "$P")"; fi

# ── L7 / L8: a refusal the manifest read NAMED stops the sync (6.7.20, met in lane w3lib) ───
# Through 6.7.19 `lib sync` printed the refusal, then synced as if nothing were declared and
# exited 0: a refused [test] stdlib leaf dropped the test scope; an unclosed value synced the
# WHOLE snapshot. `cyrius update` runs the same sync.
P="$W/l7"; mkp "$P" <<'EOF2'
[deps]
stdlib = ["string"]

[test]
stdlib = ["../evil"]
EOF2
run "$P" lib sync
if [ "$rc" -eq 1 ] && grep -qF "[test] stdlib names '../evil'" "$P.err" && [ ! -d "$P/lib" ]; then
    ok "L7 a refused [test] stdlib leaf: lib sync rc 1, nothing copied"
else bad "L7 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi
run "$P" update
if [ "$rc" -eq 1 ] && [ ! -d "$P/lib" ]; then ok "L7b ... cyrius update: rc 1, nothing copied"
else bad "L7b (rc=$rc files=$(nfiles "$P")): $(grep -v '^===' "$P.err" | head -2 | tr '\n' '|')"; fi
P="$W/l8"; mkp "$P" <<'EOF2'
[deps]
stdlib = ["string"]

[x]
k = ["a"
EOF2
run "$P" lib sync
if [ "$rc" -eq 1 ] && grep -qF "opens a value that never closes" "$P.err" && [ ! -d "$P/lib" ]; then
    ok "L8 a manifest value that never closes: lib sync rc 1, nothing copied (not the whole snapshot)"
else bad "L8 (rc=$rc files=$(nfiles "$P")): $(firsterr "$P")"; fi

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "$pass" -ge 9 ] || { echo "FAIL: $G: only $pass axes ran (floor 9)"; exit 1; }
echo "PASS: $G — lib sync and update expand [groups], the built-in std and a group's own leaf as cyrius deps does, and stop at a refusal the manifest read named"
