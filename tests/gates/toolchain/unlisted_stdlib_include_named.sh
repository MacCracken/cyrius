#!/bin/sh
# unlisted_stdlib_include_named.sh — 6.7.20. A project's `include "lib/X.cyr"` of a stdlib module its
# `[deps] stdlib` does not list is NAMED: `cyrius build` says the build compiled the toolchain's copy,
# which neither lib/ nor cyrius.lock covers, and which leaf to list.
# (issues/archived/2026-11-16-unlisted-stdlib-include-resolves-from-the-toolchain.md)
#
# WHY. cycc retries a `lib/` include its CWD cannot open against the toolchain's store slot
# (src/frontend/lex/readfile.cyr, READFILE). For a project that is a module the manifest does not list:
# `cyrius deps` vendors and locks the listed leaves, the build compiles the unlisted one from the
# store, and `cyrius deps --locked` still passes — the lock's contract silently does not cover it, and
# a toolchain upgrade changes it unseen (rasayan's port compiled sakshi, then sandhi and its TLS stack,
# that way). Now compile() runs the compiler with CYRIUS_NOTE_STORE_INCLUDES=1 for a project whose
# dependencies the run resolved, and turns each `note: "lib/X.cyr" read from the toolchain store (...)`
# into one hint (cbt/build.cyr `_cc_relay_err`). The build result is unchanged.
#
# Rows (a throwaway CYRIUS_HOME holding the tree's cycc, CLI and lib/, plus three store-only files:
# zz_root.cyr including zz_leaf.cyr, and zz_dir/zz_sub.cyr):
#   A  the filed project (lists string, fmt, alloc, syscalls, io; includes lib/sakshi.cyr):
#      `cyrius build -v` succeeds, the program runs (level 3), ONE hint naming "sakshi" and [deps]
#      stdlib, no raw note left, lib/sakshi.cyr still not vendored
#   B  anti-vacuous: "sakshi" listed — vendored, built, no hint
#   C  anti-vacuous: lib/sakshi.cyr copied into lib/ by hand (unlisted) — the CWD copy wins, no hint
#   D  anti-vacuous: no manifest — `cyrius build m.cyr out` compiles the store's copy, no hint, no note
#   E  raw cycc: no note line without the switch; with CYRIUS_NOTE_STORE_INCLUDES=1 one note per
#      store file naming its includer; the binary identical either way
#   F  a file included BY a store file is not hinted (listing zz_root vendors zz_leaf too): one hint,
#      for zz_root; under -v zz_leaf's note is relayed, naming "lib/zz_root.cyr"
#   G  a family path: lib/zz_dir/zz_sub.cyr is leaf "zz_dir/zz_sub"
#   H  --locked (cyrius.lock in place): the same hint — the lock does not cover it either
#   I  `cyrius test`: two test units including zz_root give ONE hint (once per run), worded for the
#      test scope ("[deps] stdlib (or [test] stdlib)"); both units pass
#   J  --quiet: no hint, no note
#   K  aarch64 cross (cycc_aarch64) and --target=cx (cycc_cx): the same hint; the aarch64 binary runs under
#      qemu-aarch64 when it is installed (named SKIP otherwise), the .cyx under cxvm
#   L  local mode (CYRIUS_LOCAL=1, a `[deps.sib] path` override in use: the resolve vendors into
#      build/local-deps/lib, read through the overlay): the same hint; the program runs (exit 6)
#
# MUTATION PROOF (6.7.20, scratch trees, never the repo): the parent's cbt/ + src/ with CYCC= its cycc
# -> 10 of 22 RED (A, E, F x2, G, H, I, K x2, L: no hint, no note); the tree's CLI with the parent's
# cycc (it writes no note) -> the same 10; `_cc_store_note_line` hinting a file a store file included
# -> 6 RED (F x2, I, K x2, L: a zz_leaf hint); the once-per-run check dropped -> I RED (two hints).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=unlisted_stdlib_include_named
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
VER=$(cat "$ROOT/VERSION")
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
ulimit -c 0
fail=0; rows=0
bad() { echo "  FAIL: $G $1"; fail=$((fail + 1)); }
row() { rows=$((rows + 1)); }

# ── the throwaway toolchain ─────────────────────────────────────────────────────────────────
H="$W/home"; B="$H/versions/$VER/bin"; L="$H/versions/$VER/lib"
mkdir -p "$B" "$L" "$W/nohome"
cp -r "$ROOT/lib/." "$L/"
printf 'include "lib/zz_leaf.cyr"\nfn zz_root_v(): i64 { return zz_leaf_v() + 2; }\n' > "$L/zz_root.cyr"
printf 'fn zz_leaf_v(): i64 { return 3; }\n' > "$L/zz_leaf.cyr"
mkdir -p "$L/zz_dir"; printf 'fn zz_sub_v(): i64 { return 4; }\n' > "$L/zz_dir/zz_sub.cyr"
( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$B/cyrius" 2> "$W/cli.err" ) && [ -s "$B/cyrius" ] \
    || { echo "FAIL: $G: cbt/cyrius.cyr did not build"; sed -n 1,5p "$W/cli.err"; exit 1; }
( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$B/cycc_aarch64" 2> "$W/a64.err" ) && [ -s "$B/cycc_aarch64" ] \
    || { echo "FAIL: $G: the aarch64 cross compiler did not build"; sed -n 1,5p "$W/a64.err"; exit 1; }
( cd "$ROOT" && "$CC" < src/main_cx.cyr > "$B/cycc_cx" 2> "$W/cx.err" ) && [ -s "$B/cycc_cx" ] \
    || { echo "FAIL: $G: cycc_cx did not build"; sed -n 1,5p "$W/cx.err"; exit 1; }
( cd "$ROOT" && "$CC" < programs/cxvm.cyr > "$W/cxvm" 2> "$W/vm.err" ) && [ -s "$W/cxvm" ] \
    || { echo "FAIL: $G: cxvm did not build"; sed -n 1,5p "$W/vm.err"; exit 1; }
cp "$CC" "$B/cycc" && chmod +x "$W/cxvm" "$B/cyrius" "$B/cycc" "$B/cycc_aarch64" "$B/cycc_cx"
ln -s "versions/$VER/bin" "$H/bin"

# cy <dir> <args...>: the CLI in <dir>, stdout + stderr to $W/out / $W/err, rc in $rc; $CYX adds
# NAME=value words to its environment
CYX=""
cy() {
    d=$1; shift
    rc=0
    ( cd "$d" && env -i PATH="$B:/usr/bin:/bin" HOME="$W/nohome" CYRIUS_HOME="$H" TMPDIR="$W" \
        CYRIUS_NO_WARN_PIN_DRIFT=1 $CYX "$B/cyrius" "$@" < /dev/null > "$W/out" 2> "$W/err" ) || rc=$?
}
# proj <name> <stdlib list> <main body>: a project pinning this tree's version
proj() {
    p="$W/$1"; rm -rf "$p"; mkdir -p "$p/src"
    printf '[package]\nname = "unlisted"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/unlisted"\n\n[deps]\nstdlib = [%s]\n' "$VER" "$2" > "$p/cyrius.cyml"
    printf '%s\n' "$3" > "$p/src/main.cyr"
}
hints() { grep -c '^hint: include "' "$W/err"; }
notes() { grep -c '^note: "' "$W/err"; }
HINT_SAKSHI='^hint: include "lib/sakshi.cyr" compiled the toolchain'"'"'s copy — lib/ and cyrius.lock do not cover it; add "sakshi" to \[deps\] stdlib in cyrius.cyml$'
FILED='include "lib/sakshi.cyr"

fn main(): i64 {
    alloc_init();
    var lv = sakshi_get_level();
    print("sakshi level ", 13);
    fmt_int(lv);
    println("");
    return 0;
}

var r = main();
sys_exit_group(r);'
LISTED='"string", "fmt", "alloc", "syscalls", "io"'

# ── A: the filed project ────────────────────────────────────────────────────────────────────
proj a "$LISTED" "$FILED"
cy "$W/a" deps
[ "$rc" = 0 ] || { echo "FAIL: $G [A]: cyrius deps failed (rc $rc)"; sed -n 1,5p "$W/err"; exit 1; }
row; cy "$W/a" build -v src/main.cyr build/unlisted
if [ "$rc" != 0 ]; then bad "[A] the filed project's build failed (rc $rc): $(grep -m2 'error' "$W/err")"
else
    grep -q "$HINT_SAKSHI" "$W/err" && [ "$(hints)" = 1 ] \
        || bad "[A] want ONE hint naming lib/sakshi.cyr and \"sakshi\" for [deps] stdlib, got $(hints): $(grep -m2 'hint\|note: "' "$W/err")"
    row; [ "$(notes)" = 0 ] || bad "[A] a raw store note was relayed: $(grep -m1 '^note: "' "$W/err")"
    row; lv=$("$W/a/build/unlisted" < /dev/null 2>/dev/null); [ "$lv" = "sakshi level 3" ] || bad "[A] the program printed '$lv' (want 'sakshi level 3')"
    row; [ ! -e "$W/a/lib/sakshi.cyr" ] || bad "[A] lib/sakshi.cyr appeared — the hint must not change the resolve"
fi

# ── B: the leaf listed ──────────────────────────────────────────────────────────────────────
row; proj b "$LISTED, \"sakshi\"" "$FILED"; cy "$W/b" build
{ [ "$rc" = 0 ] && [ -f "$W/b/lib/sakshi.cyr" ] && [ "$(hints)" = 0 ] && [ "$(notes)" = 0 ]; } \
    || bad "[B] sakshi listed: rc $rc, vendored $([ -f "$W/b/lib/sakshi.cyr" ] && echo 1 || echo 0), $(hints) hint(s) (want rc 0, vendored, none)"

# ── C: a hand copy in lib/ ──────────────────────────────────────────────────────────────────
row; proj c "$LISTED" "$FILED"; mkdir -p "$W/c/lib"; cp "$ROOT/lib/sakshi.cyr" "$W/c/lib/sakshi.cyr"; cy "$W/c" build
{ [ "$rc" = 0 ] && [ "$(hints)" = 0 ] && [ "$(notes)" = 0 ]; } || bad "[C] lib/sakshi.cyr present: rc $rc, $(hints) hint(s) (want rc 0, none)"

# ── D: no manifest ──────────────────────────────────────────────────────────────────────────
row; mkdir -p "$W/d"; printf 'include "lib/zz_root.cyr"\nsyscall(60, zz_root_v());\n' > "$W/d/m.cyr"; cy "$W/d" build m.cyr out
xrc=x; [ "$rc" = 0 ] && { xrc=0; "$W/d/out" < /dev/null || xrc=$?; }
{ [ "$xrc" = 5 ] && [ "$(hints)" = 0 ] && [ "$(notes)" = 0 ]; } || bad "[D] no manifest: rc $rc, exit $xrc, $(hints) hint(s), $(notes) note(s) (want exit 5 and neither)"

# ── E: raw cycc ─────────────────────────────────────────────────────────────────────────────
row; erc=0; ( cd "$W/d" && env -i CYRIUS_HOME="$H" HOME="$W/nohome" "$CC" < m.cyr > "$W/e0" 2> "$W/e0.err" ) || erc=$?
{ [ "$erc" = 0 ] && ! grep -q '^note: "' "$W/e0.err"; } || bad "[E] raw cycc without the switch: rc $erc, $(grep -c '^note: "' "$W/e0.err") note(s) (want none)"
row; erc=0; ( cd "$W/d" && env -i CYRIUS_HOME="$H" HOME="$W/nohome" CYRIUS_NOTE_STORE_INCLUDES=1 "$CC" < m.cyr > "$W/e1" 2> "$W/e1.err" ) || erc=$?
{ [ "$erc" = 0 ] \
    && grep -qx "note: \"lib/zz_root.cyr\" read from the toolchain store ($L/zz_root.cyr), included by \"<source>\"" "$W/e1.err" \
    && grep -qx "note: \"lib/zz_leaf.cyr\" read from the toolchain store ($L/zz_leaf.cyr), included by \"lib/zz_root.cyr\"" "$W/e1.err" \
    && [ "$(grep -c '^note: "' "$W/e1.err")" = 2 ]; } \
    || bad "[E] raw cycc with CYRIUS_NOTE_STORE_INCLUDES=1: rc $erc, notes: $(grep '^note: "' "$W/e1.err" | head -3)"
row; cmp -s "$W/e0" "$W/e1" || bad "[E] the switch changed the binary"

# ── F: an include of a store file is not hinted; -v relays its note ─────────────────────────
row; proj f '"syscalls"' 'include "lib/zz_root.cyr"
syscall(60, zz_root_v());'
cy "$W/f" build -v src/main.cyr build/unlisted
{ [ "$rc" = 0 ] && [ "$(hints)" = 1 ] \
    && grep -q '^hint: include "lib/zz_root.cyr" .* add "zz_root" to \[deps\] stdlib in cyrius.cyml$' "$W/err" \
    && grep -q '^note: "lib/zz_leaf.cyr" read from the toolchain store (.*), included by "lib/zz_root.cyr"$' "$W/err" \
    && ! grep -q '^hint: include "lib/zz_leaf' "$W/err"; } \
    || bad "[F] zz_root unlisted (-v): rc $rc, $(hints) hint(s): $(grep '^hint\|^note: "' "$W/err" | head -3)"
row; cy "$W/f" build src/main.cyr build/unlisted
{ [ "$rc" = 0 ] && [ "$(hints)" = 1 ] && [ "$(notes)" = 0 ]; } || bad "[F] without -v: rc $rc, $(hints) hint(s), $(notes) raw note(s) (want 1 and 0)"
row; xrc=0; "$W/f/build/unlisted" < /dev/null || xrc=$?; [ "$xrc" = 5 ] || bad "[F] the program exits $xrc (want 5)"

# ── G: a family path ────────────────────────────────────────────────────────────────────────
row; proj g '"syscalls"' 'include "lib/zz_dir/zz_sub.cyr"
syscall(60, zz_sub_v());'
cy "$W/g" build
{ [ "$rc" = 0 ] && grep -q '^hint: include "lib/zz_dir/zz_sub.cyr" .* add "zz_dir/zz_sub" to \[deps\] stdlib in cyrius.cyml$' "$W/err"; } \
    || bad "[G] lib/zz_dir/zz_sub.cyr: rc $rc: $(grep -m1 '^hint\|^note: "' "$W/err")"

# ── H: --locked ─────────────────────────────────────────────────────────────────────────────
row; [ -f "$W/a/cyrius.lock" ] || bad "[H] premise: project A has no cyrius.lock"
cy "$W/a" build --locked src/main.cyr build/unlisted
{ [ "$rc" = 0 ] && grep -q "$HINT_SAKSHI" "$W/err"; } || bad "[H] --locked: rc $rc: $(grep -m2 '^hint\|error' "$W/err")"

# ── I: cyrius test — once per run, the test scope's wording ────────────────────────────────
row; proj i '"syscalls"' 'syscall(60, 0);'
mkdir -p "$W/i/tests"
printf 'include "lib/zz_root.cyr"\nsyscall(60, zz_root_v() - 5);\n' > "$W/i/tests/one.tcyr"
printf 'include "lib/zz_root.cyr"\nsyscall(60, zz_root_v() - 5);\n' > "$W/i/tests/two.tcyr"
cy "$W/i" test
{ [ "$rc" = 0 ] && [ "$(hints)" = 1 ] \
    && grep -q '^hint: include "lib/zz_root.cyr" .* add "zz_root" to \[deps\] stdlib (or \[test\] stdlib) in cyrius.cyml$' "$W/err"; } \
    || bad "[I] cyrius test, two units: rc $rc, $(hints) hint(s): $(grep '^hint' "$W/err" | head -3)"

# ── J: --quiet ──────────────────────────────────────────────────────────────────────────────
row; cy "$W/f" build --quiet src/main.cyr build/unlisted
{ [ "$rc" = 0 ] && [ "$(hints)" = 0 ] && [ "$(notes)" = 0 ]; } || bad "[J] --quiet: rc $rc, $(hints) hint(s), $(notes) note(s) (want none)"

# ── K: the aarch64 cross and cx compilers ───────────────────────────────────────────────────
row; cy "$W/f" build --aarch64 src/main.cyr build/unlisted_a64
{ [ "$rc" = 0 ] && [ "$(hints)" = 1 ] && grep -q '^hint: include "lib/zz_root.cyr" ' "$W/err"; } \
    || bad "[K] --aarch64: rc $rc, $(hints) hint(s): $(grep -m2 '^hint\|error' "$W/err")"
if command -v qemu-aarch64 >/dev/null 2>&1; then
    row; xrc=0; qemu-aarch64 "$W/f/build/unlisted_a64" < /dev/null || xrc=$?; [ "$xrc" = 5 ] || bad "[K] the aarch64 binary exits $xrc under qemu (want 5)"
else
    echo "  SKIP (named): [K] running the aarch64 binary — qemu-aarch64 is not installed"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
row; cy "$W/f" build --target=cx src/main.cyr build/unlisted.cyx
{ [ "$rc" = 0 ] && [ -s "$W/f/build/unlisted.cyx" ] && [ "$(hints)" = 1 ] && grep -q '^hint: include "lib/zz_root.cyr" ' "$W/err" && [ "$(notes)" = 0 ]; } \
    || bad "[K] --target=cx: rc $rc, $(hints) hint(s): $(grep -m2 '^hint\|^note: "\|error' "$W/err")"
row; xrc=0; "$W/cxvm" < "$W/f/build/unlisted.cyx" || xrc=$?; [ "$xrc" = 5 ] || bad "[K] the .cyx exits $xrc under cxvm (want 5)"

# ── L: local mode (an override in use; the listed leaves are read through build/local-deps/lib) ──
GX="GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=$W/gitconfig GIT_ALLOW_PROTOCOL=file"
printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$W/gitconfig"
mkdir -p "$W/o/sib/dist" "$W/ws"
printf 'fn sib_v(): i64 { return 1; }\n' > "$W/o/sib/dist/sib.cyr"
( cd "$W/o/sib" && env $GX git init -q . && env $GX git add -A && env $GX git commit -qm v1 && env $GX git tag v1 ) > /dev/null 2>&1 \
    && env $GX git clone -q "$W/o/sib" "$W/ws/sib" > /dev/null 2>&1 \
    || { echo "FAIL: $G [L]: cannot stage the local origin"; exit 1; }
P="$W/ws/app"; mkdir -p "$P/src"
printf '[package]\nname = "app"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/app"\n\n[deps]\nstdlib = ["syscalls"]\n\n[deps.sib]\ngit = "file://%s/o/sib"\ntag = "v1"\npath = "../sib"\nmodules = ["dist/sib.cyr"]\n' "$VER" "$W" > "$P/cyrius.cyml"
printf 'build/\n' > "$P/.gitignore"
printf 'include "lib/zz_root.cyr"\nsyscall(60, zz_root_v() + sib_v());\n' > "$P/src/main.cyr"
row; CYX="$GX CYRIUS_LOCAL=1"; cy "$P" build; CYX=""
xrc=x; [ "$rc" = 0 ] && { xrc=0; "$P/build/app" < /dev/null || xrc=$?; }
{ [ "$xrc" = 6 ] && [ -f "$P/build/local-deps/lib/syscalls.cyr" ] && [ "$(hints)" = 1 ] \
    && grep -q '^hint: include "lib/zz_root.cyr" .* add "zz_root" to \[deps\] stdlib in cyrius.cyml$' "$W/err"; } \
    || bad "[L] CYRIUS_LOCAL=1: rc $rc, exit $xrc, $(hints) hint(s): $(grep -m2 '^hint\|error' "$W/err")"

if [ "$fail" -ne 0 ]; then echo "FAIL $G: $fail of $rows row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS $G: $rows rows — an unlisted stdlib include is named with the leaf to list (build, -v, --locked, local mode, test, --aarch64, --target=cx), never for a listed, vendored or manifest-less one, nor a file a store file includes; raw cycc silent without the switch"
exit 0
