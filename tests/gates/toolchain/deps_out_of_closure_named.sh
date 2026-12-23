#!/bin/sh
# deps_out_of_closure_named.sh — 6.7.12. A `cyrius deps` resolve NAMES every lib/ file it did not
# vendor (outside the declared footprint), and writes and deletes nothing more than before.
#
# THE DEFECT (darshana 1.1.3, filed 2026-10-12: issues/2026-10-12-deps-keeps-a-removed-stdlib-
# leaf-vendored-and-locked.md). A resolve copies the declared closure into lib/ and the lock
# covers ALL of lib/, but nothing ever removes a file: a leaf dropped from `[deps] stdlib` stayed
# vendored and locked, `deps --verify` agreed (`16 verified, 0 failed` where a fresh resolve of
# the same manifest locks 15), and nothing reported it.
#
# THE FIX: every path the resolve vendors (written or already identical) is recorded at the one
# write choke point (`_dep_copy_file`), and after a successful default resolve each lib/ `.cyr`
# outside that set is named on stderr, with `rm <file> && cyrius deps --lock` to drop it. Notice
# only: lib/ and cyrius.lock are what they were. Silent when lib/ holds the whole pinned snapshot
# (`lib sync --full` vendors files outside the closure on purpose), and under -q.
#
# ROWS
#   R1  the filed repro: drop `vec` → rc 0, exactly one file named, lib/vec.cyr; the lock
#       byte-unchanged (its vec row kept), lib/vec.cyr kept, `deps --verify` N + 1 verified
#   R1b the remedy it names: `rm lib/vec.cyr && cyrius deps --lock` → no vec row, N verified,
#       and the next `deps` says nothing
#   R1q `deps -q` on the R1 state names nothing
#   R2  the same manifest resolved into an empty directory: silent (anti-vacuous for R1)
#   R3  a `lib sync --full` project: `deps` silent, twice (the identical-copy path)
#   R4  a named dep's module (lib/dd.cyr) and a `[test] stdlib` leaf are never named — on the
#       first resolve (written) and the second (unchanged)
#   R5  the named dep dropped from the manifest: its module IS named, alone
# Mutations (measured, one at a time on cbt/deps/): the notice call dropped → R1 R5 RED; the
# identical-copy path not recorded in the closure → R1 R1b R4 R5 RED (every unchanged file named;
# R3 stays silent, its lib/ holding the whole snapshot).
#
# ⛔ 6.7.20 — THE NOTE WAS FALSE FOR AN EDITED FILE (issues/2026-12-09-deps-relocks-an-edited-lib-file-
# outside-the-footprint.md, from a port's dependency-bundle probe). A resolve that owed a lock
# write re-hashed EVERY lib/ file, so a hand edit to one it did not vendor became its row in the
# same run that printed "lib/ and cyrius.lock keep it", and `deps --verify` and `--locked` passed.
# Now a lock written after a resolve keeps the loaded row of every lib/ file outside the resolve's
# footprint (`_dep_lock_scope`, lib sync's 6.6.17 rule); `--relock` (and the bare `--lock`) accept.
#   R6  the filed row A: optional aa / bb, `deps --features fa,fb`, lib/bb.cyr edited, `build
#       --features fa` (rc 0, the note names lib/bb.cyr): cyrius.lock BYTE-IDENTICAL to the lock
#       before (bb's row kept, every unedited row with it); `deps --verify` FAIL names lib/bb.cyr;
#       `deps --locked --features fa` rc 1 naming it, the remedy restore / `--relock`, not "run
#       `cyrius deps`" (which keeps the row)
#   R7  the filed row C: vec dropped from [deps] stdlib, lib/vec.cyr edited, aa / bb plain named
#       deps, `build` (rc 0): vec's row kept, --verify and --locked name lib/vec.cyr
#   R8  the explicit accept: `deps --relock` on R7's state stamps the edit (vec's row = its bytes'
#       hash), --verify green, --locked green
#   R9  control (row B): a build that owes no lock write leaves the lock alone, --verify names the edit
#   R10 a lib/ file outside the footprint with NO loaded row is hashed, as before (lib/mine.cyr)
#   R11 (the 6.7.20 review) an edit outside the footprint BESIDE a CRLF checkout: `--locked` names both and its
#       summary is the edit's remedy (once the CRLF checkout is fixed), the CRLF note after it — it said "run `cyrius
#       deps` and commit the result", which keeps the row and changes nothing
# Mutations (measured, each built from cbt/ and run as CYRIUS_BIN): the 6.7.19 CLI → R6 R7 R10 RED
# (R10 through vec's re-stamped row);
# the scope set under `--relock` too → R8 RED; a file with no loaded row skipped instead of
# hashed → R10 RED; the edit summary only when every difference is an edit (a9822e8e8) → R11 RED.
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=deps_out_of_closure_named
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
command -v git > /dev/null 2>&1 || { echo "SKIP: $G: git not found (R4 / R5 need a file:// origin)"; exit 77; }
command -v sha256sum > /dev/null 2>&1 || { echo "SKIP: $G: sha256sum missing — cyrius.lock is written from it"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
ulimit -c 0 2>/dev/null

mkdir -p "$W/bin"
if [ -n "${CYRIUS_BIN:-}" ]; then
    cp "$CYRIUS_BIN" "$W/bin/cyrius" || { echo "FAIL: $G: CYRIUS_BIN=$CYRIUS_BIN cannot be copied"; exit 1; }
else
    "$CC" < cbt/cyrius.cyr > "$W/bin/cyrius" 2> "$W/cli.err" && [ -s "$W/bin/cyrius" ] \
      || { echo "FAIL: $G: cbt/cyrius.cyr does not build:"; tail -3 "$W/cli.err" | sed 's/^/      /'; exit 1; }
fi
chmod +x "$W/bin/cyrius"
CLI="$W/bin/cyrius"
V=$(tr -d '[:space:]' < VERSION)
H="$W/home"
mkdir -p "$H/versions/$V" "$H/deps" && cp -r lib "$H/versions/$V/lib" && printf '%s\n' "$V" > "$H/current" \
  || { echo "FAIL: $G: cannot stage the throwaway home"; exit 1; }
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_ALLOW_PROTOCOL=file
printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$W/gitconfig"
mkdir -p "$W/o/dd/dist" && printf 'fn dd_f(): i64 { return 1; }\n' > "$W/o/dd/dist/dd.cyr" \
  && ( cd "$W/o/dd" && git init -q . && git add -A && git commit -qm v1 && git tag v1 ) \
  || { echo "FAIL: $G: cannot build the dd origin"; exit 1; }

P="$W/p"
_cy() { ( cd "$P" && HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 exec "$CLI" "$@" ); }
_mkp() {   # $1 = the [deps] stdlib list; $2 = extra manifest text
    rm -rf "$P"; mkdir -p "$P"
    printf '[package]\nname = "lockprune"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "main.cyr"\noutput = "build/main"\n\n[deps]\nstdlib = [%s]\n%b' "$V" "$1" "$2" > "$P/cyrius.cyml"
    printf 'syscall(SYS_EXIT, 0);\n' > "$P/main.cyr"
}
NOTE='outside the declared footprint'
named() { grep '^  lib/' "$1" | sed 's/^  //' | tr '\n' ' ' | sed 's/ $//'; }   # the files a note lists

# ── R1: the filed repro ──────────────────────────────────────────────────────────────────────
# The counts are alloc's closure, N files with syscalls: 6.7.19 added lib/alloc_scope.cyr to it (alloc.cyr includes it on
# every target — the scoped allocators, alloc_push / alloc_pop), 6.8.0 lib/fatal.cyr (the arena's abort) and 6.8.1
# lib/syscalls_riscv64_linux.cyr (syscalls.cyr's riscv64 arm), so N is 18: R1 verifies N + 1 (vec kept), R1b and R2 N.
# CHANGELOG [6.7.19] [6.8.0] [6.8.1]
N=18
_mkp '"syscalls", "alloc", "vec"'
_cy deps > "$W/r1a.out" 2>&1 || bad "R1 setup: the first deps failed: $(tail -2 "$W/r1a.out")"
grep -q "$NOTE" "$W/r1a.out" && bad "R1 setup: the first resolve already named a file: $(named "$W/r1a.out")"
cp "$P/cyrius.lock" "$W/r1.lock"
sed -i 's/, "vec"\]/]/' "$P/cyrius.cyml"
rc=0; _cy deps > "$W/r1.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r1v.out" 2>&1 || v=$?
if [ "$rc" -eq 0 ] && grep -q "^note: 1 file in lib/ is $NOTE" "$W/r1.out" && [ "$(named "$W/r1.out")" = "lib/vec.cyr" ] \
   && grep -qF '`rm <file> && cyrius deps --lock` drops one from lib/ and cyrius.lock' "$W/r1.out" \
   && cmp -s "$W/r1.lock" "$P/cyrius.lock" && grep -q '  lib/vec.cyr$' "$P/cyrius.lock" && [ -f "$P/lib/vec.cyr" ] \
   && [ "$v" -eq 0 ] && grep -q "^$((N + 1)) verified, 0 failed\$" "$W/r1v.out"; then
    ok "R1 vec dropped from [deps] stdlib: rc 0, the note names lib/vec.cyr alone; lock byte-unchanged, file kept, $((N + 1)) verified"
else bad "R1 (rc=$rc, verify rc=$v '$(tail -1 "$W/r1v.out")', named '$(named "$W/r1.out")'): $(head -3 "$W/r1.out")"; fi

# ── R1q: -q names nothing ──────────────────────────────────────────────────────────────────
rc=0; _cy deps -q > "$W/r1q.out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && ! grep -q "$NOTE" "$W/r1q.out"; then ok "R1q deps -q: no note"
else bad "R1q (rc=$rc): $(head -2 "$W/r1q.out")"; fi

# ── R1b: the remedy the note names ───────────────────────────────────────────────────────────
rm -f "$P/lib/vec.cyr"
rc=0; _cy deps --lock > "$W/r1b.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r1bv.out" 2>&1 || v=$?
rc2=0; _cy deps > "$W/r1b2.out" 2>&1 || rc2=$?
if [ "$rc" -eq 0 ] && ! grep -q 'lib/vec.cyr' "$P/cyrius.lock" && [ "$v" -eq 0 ] && grep -q "^$N verified, 0 failed\$" "$W/r1bv.out" \
   && [ "$rc2" -eq 0 ] && ! grep -q "$NOTE" "$W/r1b2.out"; then
    ok "R1b rm lib/vec.cyr && cyrius deps --lock: no vec row, $N verified, the next deps says nothing"
else bad "R1b (rc=$rc/$rc2, verify rc=$v '$(tail -1 "$W/r1bv.out")'): $(grep -c 'lib/vec.cyr' "$P/cyrius.lock") vec row(s); $(head -2 "$W/r1b2.out")"; fi

# ── R2: the same manifest in an empty directory ──────────────────────────────────────────────
_mkp '"syscalls", "alloc"'
rc=0; _cy deps > "$W/r2.out" 2>&1 || rc=$?
n=$(grep -c '^[0-9a-f]\{64\}  ' "$P/cyrius.lock" 2>/dev/null)
if [ "$rc" -eq 0 ] && ! grep -q "$NOTE" "$W/r2.out" && [ "${n:-0}" -eq "$N" ]; then ok "R2 a fresh resolve of the same manifest: $N locked, no note"
else bad "R2 (rc=$rc, ${n:-0} rows): $(head -2 "$W/r2.out")"; fi

# ── R3: a `lib sync --full` project ─────────────────────────────────────────────────────────
_mkp '"syscalls", "string"'
_cy lib sync --full > "$W/r3s.out" 2>&1 || bad "R3 setup: lib sync --full failed: $(tail -2 "$W/r3s.out")"
rc=0; _cy deps > "$W/r3a.out" 2>&1 || rc=$?
rc2=0; _cy deps > "$W/r3b.out" 2>&1 || rc2=$?
nl=$(find "$P/lib" -name '*.cyr' | wc -l | tr -d ' ')
if [ "$rc$rc2" = "00" ] && [ "$nl" -gt 50 ] && ! grep -q "$NOTE" "$W/r3a.out" "$W/r3b.out"; then
    ok "R3 lib sync --full ($nl files): deps twice, no note"
else bad "R3 (rc=$rc/$rc2, $nl files): $(named "$W/r3a.out" | cut -c1-120) | $(named "$W/r3b.out" | cut -c1-120)"; fi

# ── R4: a named dep's module and a test-scope leaf are in the footprint ──────────────────────
_mkp '"syscalls"' "\n[deps.dd]\ngit = \"file://$W/o/dd\"\ntag = \"v1\"\nmodules = [\"dist/dd.cyr\"]\n\n[test]\nstdlib = [\"assert\"]\n"
rc=0; _cy deps > "$W/r4a.out" 2>&1 || rc=$?
rc2=0; _cy deps > "$W/r4b.out" 2>&1 || rc2=$?
if [ "$rc$rc2" = "00" ] && [ -f "$P/lib/dd.cyr" ] && [ -f "$P/lib/assert.cyr" ] && ! grep -q "$NOTE" "$W/r4a.out" "$W/r4b.out"; then
    ok "R4 lib/dd.cyr (a named dep's module) and lib/assert.cyr ([test] stdlib): not named, written or unchanged"
else bad "R4 (rc=$rc/$rc2): $(named "$W/r4a.out") | $(named "$W/r4b.out") $(grep -m1 -i error "$W/r4a.out")"; fi

# ── R5: the named dep dropped from the manifest ──────────────────────────────────────────────
sed -i '/^\[deps.dd\]/,/^modules/d' "$P/cyrius.cyml"
grep -q 'deps.dd' "$P/cyrius.cyml" && bad "R5 setup: [deps.dd] still in the manifest"
rc=0; _cy deps > "$W/r5.out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && [ "$(named "$W/r5.out")" = "lib/dd.cyr" ] && [ -f "$P/lib/dd.cyr" ]; then
    ok "R5 [deps.dd] dropped: lib/dd.cyr named alone, kept"
else bad "R5 (rc=$rc): named '$(named "$W/r5.out")'"; fi

# ── 6.7.20: a lock written after a resolve keeps the row of every file outside its footprint ──
cp "$CC" "$W/bin/cycc" && chmod +x "$W/bin/cycc" || { echo "FAIL: $G: cannot stage the compiler beside the CLI"; exit 1; }
for d in aa bb; do
    mkdir -p "$W/o/$d/dist" && printf 'fn %s_f(): i64 { return 1; }\n' "$d" > "$W/o/$d/dist/$d.cyr" \
      && ( cd "$W/o/$d" && git init -q . && git add -A && git commit -qm v1 && git tag 1.0.0 ) \
      || { echo "FAIL: $G: cannot build the $d origin"; exit 1; }
done
OPT="\n[deps.aa]\ngit = \"file://$W/o/aa\"\ntag = \"1.0.0\"\nmodules = [\"dist/aa.cyr\"]\noptional = true\n"
OPT="$OPT\n[deps.bb]\ngit = \"file://$W/o/bb\"\ntag = \"1.0.0\"\nmodules = [\"dist/bb.cyr\"]\noptional = true\n"
OPT="$OPT\n[features]\ndefault = []\nfa = [\"aa\"]\nfb = [\"bb\"]\n"
row() { grep "  lib/$1\$" "$P/cyrius.lock" | cut -c1-64; }
sha() { sha256sum "$P/lib/$1" | cut -c1-64; }
EDIT_LOCKED='the tags do not produce it, so `cyrius deps` keeps its row: restore it, or `cyrius deps --relock` locks the edit'
EDIT_REMEDY='the tags do not produce these files and `cyrius deps` keeps their rows: restore them, or run `cyrius deps --relock` and commit the result'
EDIT_REMEDY_CRLF='the tags do not produce the edited files and `cyrius deps` keeps their rows: restore them, or run `cyrius deps --relock` and commit the result once the CRLF checkout is fixed (the note below)'

# ── R6: the filed row A — a feature subset's build ──────────────────────────────────────────
_mkp '"syscalls", "alloc"' "$OPT"
_cy deps --features fa,fb > "$W/r6a.out" 2>&1 || bad "R6 setup: deps --features fa,fb failed: $(tail -2 "$W/r6a.out")"
r0=$(row bb.cyr); cp "$P/cyrius.lock" "$W/r6.lock"
printf '# edited\n' >> "$P/lib/bb.cyr"
rc=0; _cy build --features fa > "$W/r6.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r6v.out" 2>&1 || v=$?
l=0; _cy deps --locked --features fa > "$W/r6l.out" 2>&1 || l=$?
if [ "$rc" -eq 0 ] && [ -x "$P/build/main" ] && [ "$(named "$W/r6.out")" = "lib/bb.cyr" ] && [ -n "$r0" ] \
   && cmp -s "$W/r6.lock" "$P/cyrius.lock" && [ "$(row bb.cyr)" = "$r0" ] && [ "$(sha bb.cyr)" != "$r0" ] \
   && [ "$v" -eq 1 ] && grep -qxF '  FAIL: lib/bb.cyr (hash mismatch)' "$W/r6v.out" \
   && [ "$l" -eq 1 ] && grep -qxF "  differs: lib/bb.cyr: its bytes do not match cyrius.lock — $EDIT_LOCKED" "$W/r6l.out" \
   && grep -qF "error: --locked: 1 difference(s) between what the tags resolve and the committed lib/ + cyrius.lock (named above); nothing was written — $EDIT_REMEDY" "$W/r6l.out" \
   && ! grep -qF 'run `cyrius deps` and commit' "$W/r6l.out"; then
    ok "R6 row A: build --features fa with lib/bb.cyr edited: the lock byte-identical (bb's row kept), --verify and --locked name it, remedy --relock"
else bad "R6 (build rc=$rc verify rc=$v locked rc=$l, bb row ${r0%${r0#????????????????}} -> $(row bb.cyr | cut -c1-16), named '$(named "$W/r6.out")'): $(grep -m2 'differs\|error' "$W/r6l.out" | tr '\n' '|') $(tail -1 "$W/r6v.out")"; fi

# ── R9: control (row B) — a build that owes no lock write ───────────────────────────────────
_cy deps --features fa,fb > /dev/null 2>&1
cp "$P/cyrius.lock" "$W/r9.lock"
printf '# edited\n' >> "$P/lib/aa.cyr"
rc=0; _cy build > "$W/r9.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r9v.out" 2>&1 || v=$?
if [ "$rc" -eq 0 ] && cmp -s "$W/r9.lock" "$P/cyrius.lock" && [ "$v" -eq 1 ] && grep -qxF '  FAIL: lib/aa.cyr (hash mismatch)' "$W/r9v.out"; then
    ok "R9 control: a default build (no named dep resolved) with lib/aa.cyr edited leaves the lock alone; --verify names it"
else bad "R9 (build rc=$rc verify rc=$v): $(head -2 "$W/r9.out") $(tail -1 "$W/r9v.out")"; fi

# ── R7: the filed row C — a leaf dropped from [deps] stdlib, kept and edited ─────────────────
PLAIN="\n[deps.aa]\ngit = \"file://$W/o/aa\"\ntag = \"1.0.0\"\nmodules = [\"dist/aa.cyr\"]\n"
PLAIN="$PLAIN\n[deps.bb]\ngit = \"file://$W/o/bb\"\ntag = \"1.0.0\"\nmodules = [\"dist/bb.cyr\"]\n"
_mkp '"syscalls", "alloc", "vec"' "$PLAIN"
_cy deps > "$W/r7a.out" 2>&1 || bad "R7 setup: deps failed: $(tail -2 "$W/r7a.out")"
sed -i 's/, "vec"\]/]/' "$P/cyrius.cyml"
r0=$(row vec.cyr)
printf 'fn vec_edited(): i64 { return 42; }\n' >> "$P/lib/vec.cyr"
printf 'include "lib/vec.cyr"\nsyscall(SYS_EXIT, vec_edited());\n' > "$P/main.cyr"
rc=0; _cy build > "$W/r7.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r7v.out" 2>&1 || v=$?
l=0; _cy deps --locked > "$W/r7l.out" 2>&1 || l=$?
if [ "$rc" -eq 0 ] && grep -q 'deps resolved' "$W/r7.out" && [ "$(named "$W/r7.out")" = "lib/vec.cyr" ] && [ -n "$r0" ] \
   && [ "$(row vec.cyr)" = "$r0" ] && [ "$(sha vec.cyr)" != "$r0" ] \
   && [ "$v" -eq 1 ] && grep -qxF '  FAIL: lib/vec.cyr (hash mismatch)' "$W/r7v.out" \
   && [ "$l" -eq 1 ] && grep -qxF "  differs: lib/vec.cyr: its bytes do not match cyrius.lock — $EDIT_LOCKED" "$W/r7l.out" \
   && grep -qF "nothing was written — $EDIT_REMEDY" "$W/r7l.out"; then
    ok "R7 row C: vec dropped and lib/vec.cyr edited, build (aa / bb resolved): vec's row kept, --verify and --locked name it"
else bad "R7 (build rc=$rc verify rc=$v locked rc=$l, vec row kept: $([ "$(row vec.cyr)" = "$r0" ] && echo yes || echo no)): $(grep -m2 'differs\|error' "$W/r7l.out" | tr '\n' '|') $(tail -1 "$W/r7v.out")"; fi

# ── R10: a file outside the footprint the lock has no row for is hashed, as before ───────────
printf 'fn mine(): i64 { return 7; }\n' > "$P/lib/mine.cyr"
rc=0; _cy deps > "$W/r10.out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && [ "$(row mine.cyr)" = "$(sha mine.cyr)" ] && [ "$(row vec.cyr)" = "$r0" ] \
   && [ "$(named "$W/r10.out")" = "lib/mine.cyr lib/vec.cyr" ]; then
    ok "R10 lib/mine.cyr (outside the footprint, no row): locked at its hash; vec's kept row still the old one"
else bad "R10 (rc=$rc): mine row '$(row mine.cyr | cut -c1-16)' sha '$(sha mine.cyr | cut -c1-16)', named '$(named "$W/r10.out")'"; fi

# ── R8: --relock is the explicit accept ──────────────────────────────────────────────────────
rc=0; _cy deps --relock > "$W/r8.out" 2>&1 || rc=$?
v=0; _cy deps --verify > "$W/r8v.out" 2>&1 || v=$?
l=0; _cy deps --locked > "$W/r8l.out" 2>&1 || l=$?
if [ "$rc" -eq 0 ] && [ "$(row vec.cyr)" = "$(sha vec.cyr)" ] && [ "$v" -eq 0 ] && grep -q ' 0 failed$' "$W/r8v.out" && [ "$l" -eq 0 ]; then
    ok "R8 deps --relock stamps the edit (vec's row = its bytes), --verify and --locked green"
else bad "R8 (relock rc=$rc verify rc=$v locked rc=$l): $(tail -1 "$W/r8v.out") $(grep -m1 differs "$W/r8l.out")"; fi

# ── R11: an edit beside a CRLF checkout — the summary is still the edit's remedy, the CRLF note after it ────
printf '# edited again\n' >> "$P/lib/vec.cyr"
sed -i 's/$/\r/' "$P/lib/alloc.cyr"
l=0; _cy deps --locked > "$W/r11l.out" 2>&1 || l=$?
if [ "$l" -eq 1 ] && grep -qxF "  differs: lib/vec.cyr: its bytes do not match cyrius.lock — $EDIT_LOCKED" "$W/r11l.out" \
   && grep -qF '  differs: lib/alloc.cyr: lib/ holds other bytes than the tags resolve — CRLF checkout' "$W/r11l.out" \
   && grep -qF "error: --locked: 2 difference(s) between what the tags resolve and the committed lib/ + cyrius.lock (named above); nothing was written — $EDIT_REMEDY_CRLF" "$W/r11l.out" \
   && grep -q '^note: 1 file in lib/ differs only by CRLF line endings' "$W/r11l.out" \
   && ! grep -qF 'run `cyrius deps` and commit' "$W/r11l.out"; then
    ok "R11 lib/vec.cyr edited (outside the footprint) beside a CRLF lib/alloc.cyr: --locked names both, the edit's remedy after the CRLF fix, the CRLF note"
else bad "R11 (locked rc=$l): $(grep 'differs\|error\|note' "$W/r11l.out" | tr '\n' '|')"; fi

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "$pass" -ge 13 ] || { echo "FAIL: $G: only $pass rows ran (floor 13)"; exit 1; }
