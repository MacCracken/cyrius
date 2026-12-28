#!/bin/sh
# refresh_never_installs_a_stale_bin.sh — `install.sh --refresh-only` rebuilds every bin it
# installs whenever anything it is built from changed (or refuses), and verify-store judges the
# one untracked bin it can rebuild.
#
# 6.6.20 (RS-02). `cybs` — the bootstrap compiler, the root of the seed → cybs → cycc chain —
# is listed in cyrius.cyml `bins` but has no programs/cybs.cyr. `_rebuild_stale` returned 0 for
# a missing source, and the copy loop then installed whatever gitignored build/cybs the clone
# held: a 12,344 B June binary that prints `syntax error` on src/main.cyr, in 16 tagged slots
# (6.6.3–6.6.9, 6.6.11–6.6.19), each stamped `tree-matches-tag: yes`, plus the in-flight
# 6.6.20. verify-store judged only
# the TRACKED bins and named only the cross-bins as unverified, so it reported every one OK.
#
# Everything runs in mktemp trees against mktemp homes (HOME too) — never the live ~/.cyrius.
#   axis 1  a tagged mini repo at tree == tag holding a STALE build/cybs: the slot's bin/cybs is
#           the seed-assembled bootstrap/cybs.cyr (and so is build/cybs), not the stale bytes
#   axis 2  a bin listed in `bins` with no source: the refresh REFUSES, names the bin and its
#           missing source, and installs nothing (the planted build/<bin> never reaches the slot,
#           and no slot is made)
#   axis 3  a cybs that fails the closure (it does not compile bootstrap/asm.cyr to the seed):
#           refused, build/cybs removed, the slot's bin/cybs untouched
#   axis 4  verify-store: a slot whose cybs is not the tag's, and whose bin/asm is not the
#           tag's bootstrap/asm, is BAD with both named; untracked bins are NAMED as unverified
#           (and cybs is not among them); --restore re-assembles cybs + restores asm; the report
#           is then clean (anti-vacuous: a correct slot verifies OK)
#   axis 4u 6.8.4: whether this machine can rebuild cybs is asked by starting the tag's seed, not of `uname`: with a
#           `uname` that says aarch64 (a machine with an x86_64 emulator) the foreign cybs is still BAD; a seed that does
#           not start leaves cybs named as not verified there, and is a FAIL on x86_64 Linux, with what the shell said of
#           it: with TMPDIR on a file system mounted noexec every slot had "did not assemble" for a reason
#
# 6.6.20 (RS-03). `_rebuild_stale`'s dependency roots were per-bin — "lib" for programs/<bin>,
# "lib cbt" for `cyrius` — while programs/cyrius-lsp.cyr includes cbt/srcscan.cyr (6.6.10),
# programs/ark.cyr includes programs/nous_stub.cyr and cbt/cyrius.cyr includes
# src/version_str.cyr; and build/cycc was no dependency at all. An edit to any of those left
# the installed binary stale against a fresh compile. Axes run in a tree carrying the real
# sources of those three bins, with mtimes SET (sources + compiler 2020, bins 2021, edit 2022):
#   axis 5  the first refresh builds all three
#   axis 6  ANTI-VACUOUS control: nothing newer than the bins → nothing rebuilt
#   axis 7  edit cbt/srcscan.cyr      → cyrius-lsp rebuilt; installed == a fresh compile
#   axis 8  edit programs/nous_stub.cyr → ark rebuilt; installed == a fresh compile
#   axis 9  edit src/version_str.cyr  → cyrius rebuilt; installed == a fresh compile
#           (each edit axis first proves its edit changes that bin's code)
#   axis 10 build/cycc newer than the bins → all rebuilt
#
# 6.6.20 (RS-02 review): the CROSS-bin arms. cycc_win skipped silently on a missing source or
# compiler and only WARNED on a failed compile; the unknown-entry arm warned it "will copy
# existing build/<bin>". Either way the copy loop installed a build/<bin> nothing rebuilt —
# measured: a broken src/main_win.cyr gave refresh rc 0 and the slot kept the old cycc_win.
#   axis 11 a tiny src/main_win.cyr: cycc_win rebuilt, installed == a fresh PE compile
#           (anti-vacuous — the arm still builds)
#   axis 12 that source broken: refused by name, build/cycc_win removed, the slot's cycc_win
#           still axis 11's bytes
#   axis 13 the source deleted, a stale build/cycc_win planted: refused, naming the source,
#           the slot untouched
#   axis 14 a cross_bins entry with no rebuild rule, its build/<bin> planted: refused by
#           name, never installed
#
# 6.8.2: a cross-bin needs a rule in four files, and only two of them said so when one was missing.
# A name absent from install.sh's source install gave a source install without the compiler, and one
# absent from verify-store.sh's --restore left the slot's old binary in place under a "skip" line.
#   axis 15 every [release] cross_bins entry of the REAL cyrius.cyml, in a mini repo whose
#           src/main_*.cyr are one-line programs, each its own: release.yml's build line for it gives
#           the bytes, and `install.sh --refresh-only`, install.sh's source install (a stub git) and
#           `verify-store.sh --restore` over a slot of wrong binaries each install those bytes.
#           cycc-native-aarch64 is the one entry no line builds: tracked, it is installed as committed
#
# 6.8.4: a refused refresh said "nothing was installed" and left an empty versions/<v>, which `cyriusly list` shows as an
# installed version. Axis 2 requires that no home is made. What a machine that cannot build is told:
# riscv64_tarball_installs.sh axis 5.
#
# 6.8.4: a --restore that could not rebuild a cross-bin said FAIL, left the old file and stamped the slot as the tag's all
# the same, so the next report was OK.
#   axis 16 the tag's src/main_cx.cyr does not compile: --restore exits 1 and names cycc_cx, the slot's SOURCE_COMMIT is as
#           it was, and the report after it is BAD
#   axis 17 a slot that --refresh-only filled, each program of it but bin/cycc replaced by other bytes: --restore puts back
#           what --refresh-only wrote (the CLI with CYRIUS_DCE=1, cybs, a tool, a cross-bin) and stamps the slot. It had
#           stamped it with the tools as they were, and the report says that the stamp is all that vouches for them
#   axis 18 a program that cannot be rebuilt is named, and the slot not stamped, rc 1: a tool whose source is not at the tag,
#           and cybs where the tag's seed does not start
#   axis 19 a file that cannot be written (bin/, lib/, scripts/ of mode 555, a SOURCE_COMMIT of mode 444) is named, never said
#           to be restored, and the slot is not stamped, rc 1. It said `rebuilt bin/cycc_cx` over a cp that had failed, and
#           the report was OK
#   axis 20 a [release] script, a cyrius-init template and dlopen-helper.c of the slot that are not the tag's: BAD, each named,
#           and --restore puts them back. They were in no report, and stamped as they were
# mutant: copies_not_judged scripts/verify-store.sh verify_slot "        if ! git show \"refs/tags/$v:${cp_#*:}\" |" => "        if false && git show \"refs/tags/$v:${cp_#*:}\" |" -> "axis 20"
# mutant: copies_not_restored scripts/verify-store.sh restore_slot "        _slot_from_tag \"${cp_#*:}\"" => "        : \"${cp_#*:}\"" -> "axis 20"
# mutant: tool_not_rebuilt scripts/verify-store.sh restore_slot "            *)            srcf=\"programs/$b.cyr\" ;;\n" => "            *)            continue ;;\n" -> "axis 17"
# mutant: cli_built_plain scripts/verify-store.sh restore_slot "then benv=\"CYRIUS_DCE=1\"; fi" => "then :; fi" -> "axis 17"
# mutant: no_source_unsaid scripts/verify-store.sh restore_slot "[ -f \"$T/$srcf\" ] || { _miss" => "[ -f \"$T/$srcf\" ] || { echo" -> "axis 18: a tool"
# mutant: cybs_skip_stamps scripts/verify-store.sh restore_slot "_miss \"skip bin/cybs" => "echo \"skip bin/cybs" -> "axis 18: cybs"
# mutant: written_or_not scripts/verify-store.sh _slot_put "mv -f \"$_sn\" \"$_sp\" && cmp -s \"$1\" \"$_sp\"; then" => "mv -f \"$_sn\" \"$_sp\"; true; then" -> "axis 19: bin/"
# mutant: unwritten_uncounted scripts/verify-store.sh _miss "bad=$((bad+1))" => ":" -> "axis 19: bin/"
# mutant: stamp_unchecked scripts/verify-store.sh restore_slot "if cp \"$WK/stamp\" \"$slot/SOURCE_COMMIT\"; then" => "if cp \"$WK/stamp\" \"$slot/SOURCE_COMMIT\"; true; then" -> "axis 19: SOURCE_COMMIT"
# mutant: stamped_anyway scripts/verify-store.sh restore_slot "    if [ \"$bad\" -eq 0 ]; then\n" => "    if true; then\n" -> "axis 16"
# mutant: rv_no_refresh_rule scripts/install.sh - "            cycc_riscv64) _rebuild_stale \"cycc_riscv64\" \"src/main_riscv64.cyr\" ;;" => "           " -> "axis 15: scripts/install.sh --refresh-only"
# mutant: rv_no_source_install scripts/install.sh - "        _build_tool \"cycc_riscv64\" \"src/main_riscv64.cyr\"\n" => "        :\n" -> "axis 15: scripts/install.sh's source install"
# mutant: rv_no_restore scripts/verify-store.sh restore_slot "            cycc_riscv64) srcf=src/main_riscv64.cyr ;;\n" => "" -> "axis 15: scripts/verify-store.sh --restore"
# mutant: cybs_asks_uname scripts/verify-store.sh _tag_cybs "    _seed_starts \"$WK/seed\" || {" => "    chmod +x \"$WK/seed\"; [ \"$(uname -m)\" = x86_64 ] || {" -> "axis 4u"
# mutant: dead_seed_passes scripts/verify-store.sh _tag_cybs "[ \"$(uname -s)-$(uname -m)\" = Linux-x86_64 ] || return 2\n" => "return 2\n" -> "axis 4u"
# mutant: dead_seed_unexplained scripts/verify-store.sh _tag_cybs "        _cybs_why=\"the tag's seed does not start here" => "        : \"the tag's seed does not start here" -> "axis 4u"
# mutant: slot_before_the_bins scripts/install.sh - "    _R_BINS=$(_parse_release_array bins)\n" => "    _R_BINS=$(_parse_release_array bins)\n    mkdir -p \"$CYRIUS_HOME/versions/$VERSION/bin\"\n" -> "axis 2"
#
# Mutation ledger (MEASURED in a scratch ROOT at 6.6.20 — re-run, don't trust):
#   install.sh + verify-store.sh as they were at 6.6.19              → axes 1 2 3 4 4r red
#   the `cybs) _rebuild_cybs` arm made a no-op                       → axes 1 3 red
#   `[ -f "$source" ] || return 0` restored in _rebuild_stale         → axis 2 red
#   the closure `cmp` dropped from _rebuild_cybs                      → axis 3 red
#   verify_slot never judges cybs                                     → axis 4 red
#   restore_slot never re-assembles cybs                              → axis 4r red
#   install.sh as of the RS-02 commit (per-bin roots, no cycc dep)    → axes 7 8 9 10 red
#   the union cut back to "lib"                                       → axes 7 8 9 red
#   the union cut back to "lib cbt" (the old `cyrius` arm)            → axes 8 9 red
#   the `build/cycc -nt build/<bin>` dependency dropped               → axis 10 red
#   the cross_bins arms as of the RS-03..CLN-01 commits (warn/skip)   → axes 12 13 14 red
#   only the cycc_win compile failure made fatal (skip arms left)      → axes 13 14 red
#   only the unknown-entry arm made fatal                              → axes 12 13 red
set -eu
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
cd "$ROOT"
G=refresh_never_installs_a_stale_bin
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "SKIP: $G: git not found"; exit 77; }
[ "$(uname -s)/$(uname -m)" = Linux/x86_64 ] || { echo "SKIP: $G: the seed (bootstrap/asm) is an x86-64 Linux ELF"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }

# What a correct cybs IS, computed here the way bootstrap/bootstrap.sh does it.
"$ROOT/bootstrap/asm" < "$ROOT/bootstrap/cybs.cyr" > "$W/cybs.expected" \
  || { echo "FAIL: $G: the seed did not assemble bootstrap/cybs.cyr"; exit 1; }
[ -s "$W/cybs.expected" ] || { echo "FAIL: $G: the seed produced an empty cybs"; exit 1; }
printf '#!/bin/sh\necho stale-june-cybs\nexit 1\n' > "$W/cybs.stale"; chmod +x "$W/cybs.stale"

# ── a mini cyrius repo: VERSION 9.9.9 tagged; cybs + the seed tracked as in the real tree ──
R="$W/repo"; mkdir -p "$R/lib" "$R/build" "$R/scripts" "$R/bootstrap"
cp "$ROOT/scripts/install.sh" "$ROOT/scripts/verify-store.sh" "$R/scripts/"
cp "$ROOT/bootstrap/asm" "$ROOT/bootstrap/asm.cyr" "$ROOT/bootstrap/cybs.cyr" "$R/bootstrap/"
chmod +x "$R/bootstrap/asm"
printf '9.9.9\n' > "$R/VERSION"
printf 'fn probe_lib(): i64 { return 1; }\n' > "$R/lib/probe.cyr"
printf 'tracked-compiler-bytes\n' > "$R/build/cycc"; chmod +x "$R/build/cycc"
printf '/build/*\n!/build/cycc\n' > "$R/.gitignore"
cat > "$R/cyrius.cyml" <<'EOF'
[package]
name = "mini"
version = "9.9.9"

[release]
bins = ["cycc", "cybs", "cyrfmt"]
cross_bins = []
scripts = []
EOF
( cd "$R" && git init -q && git config user.email t@t && git config user.name t \
  && git add -A && git commit -qm "9.9.9" && git tag 9.9.9 )
# cyrfmt has no programs/ source in the mini repo: axis 1 drops it from bins so the refresh
# reaches the copy, axis 2 is the refusal it now earns. (Edits are to cyrius.cyml in a COPY.)
_refresh() {  # _refresh <tree> <home> <tag> → rc echoed; output in $W/<tag>.out / .err
    rc=0
    ( cd "$1" && HOME="$W/userhome" CYRIUS_HOME="$2" sh scripts/install.sh --refresh-only \
        > "$W/$3.out" 2> "$W/$3.err" ) || rc=$?
    echo "$rc"
}
mkdir -p "$W/userhome"

# ── axis 1: tree == tag, a STALE build/cybs in the clone → the slot gets the assembled one ──
R1="$W/repo1"; git clone -q "$R" "$R1"
sed -i 's/^bins = .*/bins = ["cycc", "cybs"]/' "$R1/cyrius.cyml"
( cd "$R1" && git -c user.email=t@t -c user.name=t commit -qam "bins" && git tag -f 9.9.9 >/dev/null )
cp "$W/cybs.stale" "$R1/build/cybs"
rc=$(_refresh "$R1" "$W/home1" a1)
if [ "$rc" -eq 0 ] && cmp -s "$W/home1/versions/9.9.9/bin/cybs" "$W/cybs.expected" \
   && cmp -s "$R1/build/cybs" "$W/cybs.expected" && grep -q 'rebuilt cybs' "$W/a1.out" \
   && grep -q '^tree-matches-tag: yes' "$W/home1/versions/9.9.9/SOURCE_COMMIT"; then
    ok "a stale build/cybs never reaches the slot: bin/cybs is the seed-assembled bootstrap/cybs.cyr (stamp: tree-matches-tag yes)"
else bad "axis 1 (rc=$rc): slot cybs $(wc -c < "$W/home1/versions/9.9.9/bin/cybs" 2>/dev/null || echo none) B, expected $(wc -c < "$W/cybs.expected") B — $(head -2 "$W/a1.err" | tr '\n' ' ')"; fi

# ── axis 2: a listed bin with NO source → refused by name, nothing installed ────────────────
R2="$W/repo2"; git clone -q "$R" "$R2"
printf '#!/bin/sh\necho stale-cyrfmt\n' > "$R2/build/cyrfmt"; chmod +x "$R2/build/cyrfmt"
rc=$(_refresh "$R2" "$W/home2" a2)
if [ "$rc" -ne 0 ] && grep -q "cyrfmt" "$W/a2.err" && grep -q "programs/cyrfmt.cyr" "$W/a2.err" \
   && [ ! -e "$W/home2" ]; then
    ok "a bin with no source (cyrfmt, no programs/cyrfmt.cyr): refused by name (rc=$rc), the planted build/cyrfmt not installed, no slot made"
else bad "axis 2 (rc=$rc): $(head -2 "$W/a2.err" | tr '\n' ' ') / slots: $(ls "$W/home2/versions" 2>/dev/null | tr '\n' ' '), installed: $(ls "$W/home2/versions/9.9.9/bin" 2>/dev/null | tr '\n' ' ')"; fi

# ── axis 3: a cybs that fails the closure → refused, build/cybs removed, slot untouched ─────
R3="$W/repo3"; git clone -q "$R" "$R3"
sed -i 's/^bins = .*/bins = ["cycc", "cybs"]/' "$R3/cyrius.cyml"
printf 'var x = 7;\n' > "$R3/bootstrap/asm.cyr"   # cybs compiles it, to a 184 B ELF that is not the seed
( cd "$R3" && git -c user.email=t@t -c user.name=t commit -qam "broken closure" && git tag -f 9.9.9 >/dev/null )
mkdir -p "$W/home3/versions/9.9.9/bin"; printf 'previous\n' > "$W/home3/versions/9.9.9/bin/cybs"
rc=$(_refresh "$R3" "$W/home3" a3)
if [ "$rc" -ne 0 ] && grep -q "cybs" "$W/a3.err" && [ ! -e "$R3/build/cybs" ] \
   && [ "$(cat "$W/home3/versions/9.9.9/bin/cybs")" = previous ]; then
    ok "a cybs that does not compile bootstrap/asm.cyr to the seed: refused (rc=$rc), build/cybs removed, slot untouched"
else bad "axis 3 (rc=$rc): $(head -2 "$W/a3.err" | tr '\n' ' ')"; fi

# ── axis 4: verify-store rebuilds + compares cybs, checks the seed, names what it did not ───
H4="$W/home4"; S4="$H4/versions/9.9.9"; mkdir -p "$S4/lib" "$S4/bin"
cp "$R/lib/probe.cyr" "$S4/lib/probe.cyr"
cp "$R/build/cycc" "$S4/bin/cycc"
cp "$W/cybs.stale" "$S4/bin/cybs"                                   # not the tag's cybs
printf 'not-the-seed\n' > "$S4/bin/asm"                             # not the tag's bootstrap/asm
printf '#!/bin/sh\n' > "$S4/bin/cyrfmt"                             # untracked, unverifiable here
printf '%s\ntree-matches-tag: yes\n' "$(git -C "$R" rev-list -n1 9.9.9)" > "$S4/SOURCE_COMMIT"
rc=0; ( cd "$R" && CYRIUS_HOME="$H4" sh scripts/verify-store.sh > "$W/a4.out" 2>&1 ) || rc=$?
if [ "$rc" -ne 0 ] && grep -q 'DIFFERS   bin/cybs' "$W/a4.out" && grep -q 'DIFFERS   bin/asm' "$W/a4.out" \
   && grep -q '1 BAD' "$W/a4.out" && grep -q 'NOT verified.*cyrfmt' "$W/a4.out" \
   && ! grep -q 'NOT verified.* cybs' "$W/a4.out"; then
    ok "verify-store: a slot with a foreign cybs and seed is BAD, both named; the untracked cyrfmt is named as unverified"
else bad "axis 4 (rc=$rc): $(cat "$W/a4.out")"; fi
mkdir -p "$W/ustub"; printf '#!/bin/sh\n[ "${1:-}" = -m ] && { echo aarch64; exit 0; }\nexec "%s" "$@"\n' "$(command -v uname)" > "$W/ustub/uname"; chmod +x "$W/ustub/uname"
rc=0; ( cd "$R" && PATH="$W/ustub:$PATH" CYRIUS_HOME="$H4" sh scripts/verify-store.sh > "$W/a4u.out" 2>&1 ) || rc=$?
R4="$W/repo4"; git clone -q "$R" "$R4"; printf '\376\377' | dd of="$R4/bootstrap/asm" bs=1 seek=18 conv=notrunc 2> /dev/null
( cd "$R4" && git -c user.email=t@t -c user.name=t commit -qam "a seed for no machine" && git tag -f 9.9.9 > /dev/null )
( cd "$R4" && PATH="$W/ustub:$PATH" CYRIUS_HOME="$H4" sh scripts/verify-store.sh > "$W/a4v.out" 2>&1 ) || true
( cd "$R4" && CYRIUS_HOME="$H4" sh scripts/verify-store.sh > "$W/a4w.out" 2>&1 ) || true
if [ "$rc" -ne 0 ] && grep -q 'DIFFERS   bin/cybs' "$W/a4u.out" && ! grep -q 'bin/cybs' "$W/a4v.out" && grep -q 'NOT verified.* cybs' "$W/a4v.out" \
   && grep -qi "FAIL      bin/cybs: the tag's seed does not start here: .*format.*; is TMPDIR on a file system mounted noexec?\$" "$W/a4w.out"; then
    ok "verify-store: the seed is started to find out whether cybs can be rebuilt, whatever uname says; one that does not start is named, and a FAIL on x86_64 Linux"
else bad "axis 4u (rc=$rc): $(tail -2 "$W/a4u.out" | tr '\n' '|') / $(tail -2 "$W/a4v.out" | tr '\n' '|') / $(grep cybs "$W/a4w.out" | tr '\n' '|')"; fi
rm -f "$S4/bin/cyrfmt"                                              # no source at the tag: axis 18's shape, not this one's
rc=0; ( cd "$R" && CYRIUS_HOME="$H4" sh scripts/verify-store.sh --restore 9.9.9 > "$W/a4r.out" 2>&1 ) || rc=$?
rc2=0; ( cd "$R" && CYRIUS_HOME="$H4" sh scripts/verify-store.sh > "$W/a4b.out" 2>&1 ) || rc2=$?
if [ "$rc" -eq 0 ] && cmp -s "$S4/bin/cybs" "$W/cybs.expected" && cmp -s "$S4/bin/asm" "$ROOT/bootstrap/asm" \
   && [ "$rc2" -eq 0 ] && grep -q '9.9.9    OK' "$W/a4b.out" && grep -q '0 BAD' "$W/a4b.out"; then
    ok "verify-store --restore: cybs re-assembled from the tag, the seed restored, the report is then clean"
else bad "axis 4r (rc=$rc, report rc=$rc2): $(tail -3 "$W/a4r.out" | tr '\n' ' ') / $(tail -2 "$W/a4b.out" | tr '\n' ' ')"; fi

# ── RS-03 (6.6.20): the dependency set is every include root of every bin, and the compiler ──
# programs/<bin> took "lib" only (cyrius-lsp includes cbt/srcscan.cyr, ark programs/nous_stub.cyr)
# and `cyrius` took "lib cbt" (cbt/cyrius.cyr includes src/version_str.cyr); build/cycc was no
# dependency at all. A tree carrying the real sources of those three bins, in its own `git init`
# (no commits, no tags — no enclosing repo is consulted; the override covers the reused slot).
# Times are SET, not slept on: sources + compiler at 2020, built bins at 2021, an edit at 2022.
L="$W/lsp"; mkdir -p "$L/build" "$L/scripts" "$L/programs" "$L/src"
cp "$ROOT/scripts/install.sh" "$L/scripts/"
cp -RL "$ROOT/lib" "$ROOT/cbt" "$L/"
cp "$ROOT/programs/cyrius-lsp.cyr" "$ROOT/programs/ark.cyr" "$ROOT/programs/nous_stub.cyr" "$L/programs/"
cp "$ROOT/src/version_str.cyr" "$L/src/"
# 6.7.11: cbt/srcscan.cyr includes the lexer's attribute list (src/frontend/lex/attr.cyr); 6.7.23: and its reader of a
# `#derive(..)` line (derive_line.cyr).
mkdir -p "$L/src/frontend/lex"
cp "$ROOT/src/frontend/lex/attr.cyr" "$ROOT/src/frontend/lex/derive_line.cyr" "$L/src/frontend/lex/"
# 6.8.6: cbt/deps/sha256.cyr includes the SHA-256 the compiler has too.
mkdir -p "$L/src/common"
cp "$ROOT/src/common/sha256.cyr" "$L/src/common/"
cp "$CC" "$L/build/cycc"; chmod +x "$L/build/cycc"
printf '9.9.9\n' > "$L/VERSION"
printf '[release]\nbins = ["cycc", "cyrius", "cyrius-lsp", "ark"]\ncross_bins = []\nscripts = []\n' > "$L/cyrius.cyml"
( cd "$L" && git init -q )
HL="$W/homeL"; SL="$HL/versions/9.9.9/bin"
_lrefresh() {  # _lrefresh <tag> → rc echoed
    rc=0
    ( cd "$L" && HOME="$W/userhome" CYRIUS_HOME="$HL" CYRIUS_REFRESH_RELEASED=1 sh scripts/install.sh --refresh-only \
        > "$W/$1.out" 2> "$W/$1.err" ) || rc=$?
    echo "$rc"
}
_settle() {
    find "$L/lib" "$L/cbt" "$L/src" "$L/programs" -name '*.cyr' -exec touch -t 202001010000 {} +
    touch -t 202001010000 "$L/build/cycc"
    for b in cyrius cyrius-lsp ark; do touch -t 202101010000 "$L/build/$b"; done
}
_fresh() {  # _fresh <bin> <source> → $W/fresh.<bin>, compiled from the tree as install.sh does
    # install.sh's `_tool_cc` builds a Linux CLI with CYRIUS_DCE=1 and every other bin
    # plain (cli_ships_dce.sh pins that rule); an inherited CYRIUS_DCE reaches neither (install.sh
    # unsets it), so it is set here for every bin — empty is off. CHANGELOG [6.7.20]
    _fd=
    if [ "$1" = cyrius ] && [ "$(uname -s)" = Linux ]; then _fd=1; fi
    ( cd "$L" && CYRIUS_DCE=$_fd ./build/cycc < "$2" > "$W/fresh.$1" 2>/dev/null )
}
# _edit_axis <name> <bin> <source> <file> <sed-expr> <what>
_edit_axis() {
    cp "$SL/$2" "$W/before.$2"
    cp "$L/$4" "$W/orig.edit"; sed -i "$5" "$L/$4"
    if cmp -s "$W/orig.edit" "$L/$4"; then bad "axis $1: the probe edit to $4 changed nothing — re-derive it"; return 0; fi
    touch -t 202201010000 "$L/$4"
    rc=$(_lrefresh "a$1"); _fresh "$2" "$3"
    if cmp -s "$W/fresh.$2" "$W/before.$2"; then bad "axis $1: the edit to $4 does not change $2's code — the axis would pass vacuously"
    elif [ "$rc" -eq 0 ] && grep -q "rebuilt $2 from $3" "$W/a$1.out" && cmp -s "$SL/$2" "$W/fresh.$2"; then
        ok "$6: $2 rebuilt and the installed binary == a fresh compile"
    else bad "axis $1 (rc=$rc): $2 not rebuilt / installed STALE vs a fresh compile — $(grep -h -m1 -E 'rebuilt|refus' "$W/a$1.out" "$W/a$1.err" | tr '\n' ' ')"; fi
    _settle
}
rc=$(_lrefresh a5)
if [ "$rc" -eq 0 ] && grep -q 'rebuilt cyrius-lsp' "$W/a5.out" && grep -q 'rebuilt ark' "$W/a5.out" && grep -q 'rebuilt cyrius from' "$W/a5.out"; then
    ok "first refresh of the dependency tree builds cyrius, cyrius-lsp and ark"
else bad "axis 5 (rc=$rc): $(head -3 "$W/a5.err" | tr '\n' ' ')"; fi
_settle
rc=$(_lrefresh a6)
if [ "$rc" -eq 0 ] && ! grep -qE 'rebuilt (cyrius|cyrius-lsp|ark) from' "$W/a6.out"; then
    ok "nothing newer than the bins: nothing is rebuilt (anti-vacuous — the union does not rebuild every time)"
else bad "axis 6 (rc=$rc): a no-op refresh rebuilt: $(grep -E 'rebuilt' "$W/a6.out" | tr '\n' ' ')"; fi
_edit_axis 7 cyrius-lsp programs/cyrius-lsp.cyr cbt/srcscan.cyr 's/"#define "/"#definf "/' "an edit to cbt/srcscan.cyr (included by programs/cyrius-lsp.cyr)"
_edit_axis 8 ark programs/ark.cyr programs/nous_stub.cyr '0,/return 0;/s//return 7;/' "an edit to programs/nous_stub.cyr (included by programs/ark.cyr)"
_edit_axis 9 cyrius cbt/cyrius.cyr src/version_str.cyr 's/^\(var _VERSION_TOOLCHAIN *= *\)"[^"]*"/\1"9.9.9-probe"/' "an edit to src/version_str.cyr (included by cbt/cyrius.cyr)"
touch -t 202201010000 "$L/build/cycc"
rc=$(_lrefresh a10)
if [ "$rc" -eq 0 ] && grep -q 'rebuilt cyrius-lsp' "$W/a10.out" && grep -q 'rebuilt ark' "$W/a10.out" && grep -q 'rebuilt cyrius from' "$W/a10.out"; then
    ok "a build/cycc newer than the bins rebuilds them (the compiler is a dependency)"
else bad "axis 10 (rc=$rc): $(grep -E 'rebuilt' "$W/a10.out" | tr '\n' ' ')"; fi

# ── axes 11-14 (6.6.20, RS-02 review): a cross-bin nothing rebuilt is refused, never copied ─
X="$W/cross"; mkdir -p "$X/build" "$X/scripts" "$X/src" "$X/lib"
printf 'fn probe_lib(): i64 { return 1; }\n' > "$X/lib/probe.cyr"
cp "$ROOT/scripts/install.sh" "$X/scripts/"
cp "$CC" "$X/build/cycc"; chmod +x "$X/build/cycc"
printf '9.9.9\n' > "$X/VERSION"
printf 'var x = 1;\n' > "$X/src/main_win.cyr"
printf '[release]\nbins = ["cycc"]\ncross_bins = ["cycc_win"]\nscripts = []\n' > "$X/cyrius.cyml"
( cd "$X" && git init -q )
HX="$W/homeX"; SX="$HX/versions/9.9.9/bin"
_xrefresh() {  # _xrefresh <tag> → rc echoed
    rc=0
    ( cd "$X" && HOME="$W/userhome" CYRIUS_HOME="$HX" CYRIUS_REFRESH_RELEASED=1 sh scripts/install.sh --refresh-only \
        > "$W/$1.out" 2> "$W/$1.err" ) || rc=$?
    echo "$rc"
}
rc=$(_xrefresh a11)
CYRIUS_TARGET_WIN=1 "$X/build/cycc" < "$X/src/main_win.cyr" > "$W/fresh.cycc_win" 2>/dev/null || true
if [ "$rc" -eq 0 ] && grep -q 'rebuilt cycc_win' "$W/a11.out" && [ -s "$W/fresh.cycc_win" ] \
   && cmp -s "$SX/cycc_win" "$W/fresh.cycc_win"; then
    ok "cross_bins cycc_win: rebuilt from src/main_win.cyr, installed == a fresh PE compile"
else bad "axis 11 (rc=$rc): $(head -2 "$W/a11.err" | tr '\n' ' ') / installed: $(ls "$SX" 2>/dev/null | tr '\n' ' ')"; fi
cp "$SX/cycc_win" "$W/slot.cycc_win" 2>/dev/null || printf 'none\n' > "$W/slot.cycc_win"
printf 'fn broken( {\n' > "$X/src/main_win.cyr"
rc=$(_xrefresh a12)
if [ "$rc" -ne 0 ] && grep -q 'cycc_win' "$W/a12.err" && grep -q 'refusing' "$W/a12.err" \
   && [ ! -e "$X/build/cycc_win" ] && cmp -s "$SX/cycc_win" "$W/slot.cycc_win"; then
    ok "a src/main_win.cyr that does not compile: refused by name (rc=$rc), build/cycc_win removed, the slot keeps its cycc_win"
else bad "axis 12 (rc=$rc): $(grep -h -m2 -E 'cycc_win|refus' "$W/a12.out" "$W/a12.err" | tr '\n' ' ') / build/cycc_win: $([ -e "$X/build/cycc_win" ] && echo present || echo absent)"; fi
rm -f "$X/src/main_win.cyr"
printf '#!/bin/sh\necho stale-cycc_win\n' > "$X/build/cycc_win"; chmod +x "$X/build/cycc_win"
rc=$(_xrefresh a13)
if [ "$rc" -ne 0 ] && grep -q 'src/main_win.cyr' "$W/a13.err" && grep -q 'refusing' "$W/a13.err" \
   && cmp -s "$SX/cycc_win" "$W/slot.cycc_win"; then
    ok "no src/main_win.cyr, a stale build/cycc_win planted: refused naming the source (rc=$rc), the slot untouched"
else bad "axis 13 (rc=$rc): $(head -2 "$W/a13.err" | tr '\n' ' ') / slot cycc_win: $(head -c 40 "$SX/cycc_win" 2>/dev/null | tr -c '[:print:]' '.')"; fi
printf '[release]\nbins = ["cycc"]\ncross_bins = ["cycc_mystery"]\nscripts = []\n' > "$X/cyrius.cyml"
printf '#!/bin/sh\necho stale-mystery\n' > "$X/build/cycc_mystery"; chmod +x "$X/build/cycc_mystery"
rc=$(_xrefresh a14)
if [ "$rc" -ne 0 ] && grep -q 'cycc_mystery' "$W/a14.err" && grep -q 'no rebuild rule' "$W/a14.err" \
   && [ ! -e "$SX/cycc_mystery" ]; then
    ok "a cross_bins entry with no rebuild rule: refused by name (rc=$rc), the planted build/cycc_mystery never installed"
else bad "axis 14 (rc=$rc): $(head -2 "$W/a14.err" | tr '\n' ' ') / installed: $(ls "$SX" 2>/dev/null | tr '\n' ' ')"; fi

# ── axis 15 (6.8.2): every cross-bin of the real manifest has its rule in each of the four files ──
N="$W/census"; HN="$W/homeN"; SN="$HN/versions/9.9.9/bin"; XP="$W/expect"
mkdir -p "$N/lib" "$N/build" "$N/scripts" "$N/src" "$N/bootstrap" "$XP" "$W/stub" "$W/tmp15" "$W/cwd15"
cp "$ROOT/scripts/install.sh" "$ROOT/scripts/verify-store.sh" "$N/scripts/"
cp "$ROOT/bootstrap/asm" "$N/bootstrap/"
cp "$CC" "$N/build/cycc"; chmod +x "$N/build/cycc"
printf '9.9.9\n' > "$N/VERSION"
printf '/build/*\n!/build/cycc\n!/build/cycc-native-aarch64\n' > "$N/.gitignore"
printf 'fn probe_lib(): i64 { return 1; }\n' > "$N/lib/probe.cyr"
printf ':\n' > "$N/bootstrap/bootstrap.sh"                 # build/cycc is tracked, as in the real tree
printf 'tracked-native-compiler\n' > "$N/build/cycc-native-aarch64"; chmod +x "$N/build/cycc-native-aarch64"
XLINE=$(grep '^cross_bins = \[' "$ROOT/cyrius.cyml" || true)
printf '[package]\nname = "mini"\nversion = "9.9.9"\n\n[release]\nbins = ["cycc"]\n%s\nscripts = []\n' "$XLINE" > "$N/cyrius.cyml"
XBINS=$(printf '%s\n' "$XLINE" | grep -o '"[^"]*"' | tr -d '"' || true)
k=20
for f in "$ROOT"/src/main*.cyr; do k=$((k+1)); printf 'syscall(60, %d);\n' "$k" > "$N/src/$(basename "$f")"; done
printf 'syscall(60, 0);\n' > "$N/src/main.cyr"            # install.sh runs what it compiles this to
nx=0
for b in $XBINS; do
    [ "$b" = cycc-native-aarch64 ] && { cp "$N/build/$b" "$XP/$b"; continue; }
    nx=$((nx+1))
    # release.yml's line: cat src/<fork>.cyr | [NAME=value] ./build/cycc > ./build/<bin> && chmod ...
    rl=$(sed -n "s#^ *cat \(src/[a-z0-9_]*\.cyr\) | \(.*\)\./build/cycc > \./build/$b\( .*\)\{0,1\}\$#\1 \2#p" "$ROOT/.github/workflows/release.yml")
    # shellcheck disable=SC2086  # the source and the NAME=value words
    set -- $rl
    if [ $# -lt 1 ]; then bad "axis 15: .github/workflows/release.yml has no line that builds $b"; continue; fi
    src=$1; shift
    ( cd "$N" && env "$@" ./build/cycc < "$src" > "$XP/$b" 2> "$W/xp.err" ) && [ -s "$XP/$b" ] \
        || bad "axis 15: release.yml's line for $b does not build: $(head -1 "$W/xp.err")"
done
[ "$nx" -ge 4 ] || { echo "FAIL: $G: axis 15 read $nx cross-bins from cyrius.cyml; the reader is blind"; exit 1; }
[ "$(for b in $XBINS; do cksum < "$XP/$b" 2>/dev/null || true; done | sort -u | wc -l)" -eq "$((nx+1))" ] \
    || bad "axis 15: two cross-bins have the same bytes in release.yml's recipes, so the rows below cannot tell them apart"
( cd "$N" && git init -q && git config user.email t@t && git config user.name t && git add -A && git commit -qm 9.9.9 && git tag 9.9.9 )
_holds() {  # _holds <who> <slot bin/> <output> — the slot has every cross-bin, each the release's bytes
    wrong=""
    for b in $XBINS; do cmp -s "$XP/$b" "$2/$b" || wrong="$wrong $b $([ -e "$2/$b" ] && echo 'has other bytes,' || echo 'is missing,')"; done
    if [ "$rc" -eq 0 ] && [ -z "$wrong" ]; then ok "$1: all $((nx+1)) cross-bins of cyrius.cyml installed, each as release.yml builds it"
    else bad "axis 15: $1 (rc=$rc):$wrong $(sed 's/\x1b\[[0-9;]*m//g' "$3" | grep -m1 -E 'no rebuild rule|no source mapping|failed' || tail -1 "$3")"; fi
}
rc=0
( cd "$N" && HOME="$W/userhome" CYRIUS_HOME="$HN" sh scripts/install.sh --refresh-only ) > "$W/a15.out" 2>&1 || rc=$?
_holds "scripts/install.sh --refresh-only" "$SN" "$W/a15.out"

# the source install: no archive to fetch, and a git whose clone is the mini repo (build/ as committed)
printf '#!/bin/sh\necho "$*" >> "%s"\nexit 22\n' "$W/curl.log" > "$W/stub/curl"
cat > "$W/stub/git" <<EOF
#!/bin/sh
[ "\$1" = clone ] || exit 1
for _a in "\$@"; do _d=\$_a; done
exec "$(command -v git)" clone -q "$N" "\$_d"
EOF
chmod +x "$W/stub/curl" "$W/stub/git"
rc=0
( cd "$W/cwd15" && env -i HOME="$W/userhome" CYRIUS_HOME="$W/homeS" PATH="$W/stub:/usr/bin:/bin" TMPDIR="$W/tmp15" \
    CYRIUS_VERSION=9.9.9 sh "$N/scripts/install.sh" ) > "$W/a15s.out" 2>&1 || rc=$?
grep -q 'bootstrapped from source' "$W/a15s.out" || bad "axis 15: the run never reached the source install (rc=$rc)"
_holds "scripts/install.sh's source install" "$W/homeS/versions/9.9.9/bin" "$W/a15s.out"

# --restore: the refreshed slot with every cross-bin replaced by something else
mkdir -p "$SN"
for b in $XBINS; do printf 'not %s\n' "$b" > "$SN/$b"; done
rc=0
( cd "$N" && CYRIUS_HOME="$HN" sh scripts/verify-store.sh --restore 9.9.9 ) > "$W/a15v.out" 2>&1 || rc=$?
_holds "scripts/verify-store.sh --restore" "$SN" "$W/a15v.out"

# ── axis 16 (6.8.4): a restore that failed does not stamp the slot ──
printf 'fn broken( {\n' > "$N/src/main_cx.cyr"
( cd "$N" && git commit -qam "a cx compiler that does not compile" && git tag -f 9.9.9 > /dev/null )
printf 'an old one\n' > "$SN/cycc_cx"; printf 'deadbeef dirty\ntree-matches-tag: no\n' > "$HN/versions/9.9.9/SOURCE_COMMIT"
rc=0; ( cd "$N" && CYRIUS_HOME="$HN" sh scripts/verify-store.sh --restore 9.9.9 ) > "$W/a16.out" 2>&1 || rc=$?
rc2=0; ( cd "$N" && CYRIUS_HOME="$HN" sh scripts/verify-store.sh ) > "$W/a16r.out" 2>&1 || rc2=$?
if [ "$rc" -eq 1 ] && grep -q 'FAIL: could not rebuild cycc_cx' "$W/a16.out" && grep -q 'NOT stamped' "$W/a16.out" \
   && [ "$(head -1 "$HN/versions/9.9.9/SOURCE_COMMIT")" = "deadbeef dirty" ] && [ "$rc2" -eq 1 ] && grep -q 'inputs DRIFTED' "$W/a16r.out"; then
    ok "a --restore that cannot rebuild a cross-bin does not stamp the slot as the tag's, and the report after it is BAD"
else bad "axis 16 (rc=$rc, report rc=$rc2): $(grep -E 'FAIL|stamped' "$W/a16.out" | tr '\n' '|') $(tail -1 "$W/a16r.out")"; fi

# ── axes 17 to 19 (6.8.4): what --restore stamps is the tag's, every program of it ──
Q="$W/repoQ"; HQ="$W/homeQ"; SQ="$HQ/versions/9.9.9"
mkdir -p "$Q/lib" "$Q/build" "$Q/scripts" "$Q/src" "$Q/bootstrap" "$Q/cbt" "$Q/programs"
cp "$ROOT/scripts/install.sh" "$ROOT/scripts/verify-store.sh" "$ROOT/scripts/cyriusly" "$Q/scripts/"
cp "$ROOT/bootstrap/asm" "$ROOT/bootstrap/asm.cyr" "$ROOT/bootstrap/cybs.cyr" "$Q/bootstrap/"
cp "$CC" "$Q/build/cycc"; chmod +x "$Q/build/cycc"
printf '9.9.9\n' > "$Q/VERSION"; printf '/build/*\n!/build/cycc\n' > "$Q/.gitignore"
printf 'fn probe_lib(): i64 { return 1; }\n' > "$Q/lib/probe.cyr"
printf 'syscall(60, 7);\n' > "$Q/programs/tool.cyr"; printf 'syscall(60, 8);\n' > "$Q/src/main_cx.cyr"
printf 'fn dead(a): i64 { return a * 3; }\nfn used(): i64 { return 9; }\nsyscall(60, used());\n' > "$Q/cbt/cyrius.cyr"
mkdir -p "$Q/scripts/shims" "$Q/programs/cyrius-init-templates"
echo 'echo say' > "$Q/scripts/shims/say.sh"; echo 'echo not this one' > "$Q/scripts/say.sh"
echo '# a template' > "$Q/programs/cyrius-init-templates/readme"; echo 'int main(void) { return 0; }' > "$Q/programs/dlopen-helper.c"
printf '[release]\nbins = ["cycc", "cybs", "cyrius", "tool"]\ncross_bins = ["cycc_cx"]\nscripts = ["say.sh"]\n' > "$Q/cyrius.cyml"
( cd "$Q" && git init -q && git config user.email t@t && git config user.name t && git add -A && git commit -qm 9.9.9 && git tag 9.9.9 )
rc=$(_refresh "$Q" "$HQ" a17); cp "$Q/programs/dlopen-helper.c" "$SQ/bin/"   # --refresh-only copies it where there is a C compiler
rm -rf "$W/slotQ"; cp -R "$SQ" "$W/slotQ"
( cd "$Q" && ./build/cycc < cbt/cyrius.cyr > "$W/cli.plain" 2> /dev/null )
[ "$rc" -eq 0 ] && [ -s "$W/cli.plain" ] && ! cmp -s "$W/cli.plain" "$W/slotQ/bin/cyrius" \
    || bad "axis 17: the slot to compare with (rc=$rc), or its CLI is the plain build, so the row below cannot see CYRIUS_DCE: $(tail -1 "$W/a17.err")"
# slotq: the slot as --refresh-only filled it, with another commit in its stamp
slotq() { chmod -R u+w "$SQ" 2> /dev/null; rm -rf "$SQ"; cp -R "$W/slotQ" "$SQ"; printf 'deadbeef dirty\ntree-matches-tag: no\n' > "$SQ/SOURCE_COMMIT"; }
# restq <tree> <log> [NAME=value]: --restore, and the report after it, from <tree>; RC and RC2
restq() {
    _rt=$1; _rl=$2; shift 2; RC=0; RC2=0
    ( cd "$_rt" && env "$@" CYRIUS_HOME="$HQ" sh scripts/verify-store.sh --restore 9.9.9 ) > "$_rl" 2>&1 || RC=$?
    ( cd "$_rt" && env "$@" CYRIUS_HOME="$HQ" sh scripts/verify-store.sh ) > "$_rl.report" 2>&1 || RC2=$?
}
# unstamped <log>: the restore failed and says so, the stamp is as it was, and the report after it is BAD
unstamped() { [ "$RC" -eq 1 ] && [ "$RC2" -eq 1 ] && grep -q 'NOT stamped' "$1" && ! grep -q '^  stamped' "$1" && [ "$(head -1 "$SQ/SOURCE_COMMIT")" = "deadbeef dirty" ]; }
_said() { echo "rc=$RC, report rc=$RC2: $(grep -E 'FAIL|skip|restored|rebuilt|stamped' "$1" | tr '\n' '|')"; }

slotq; for b in cybs cyrius tool cycc_cx; do echo bogus > "$SQ/bin/$b"; done
restq "$Q" "$W/a17r.out"; wrong=""
for b in cycc cybs cyrius tool cycc_cx; do cmp -s "$W/slotQ/bin/$b" "$SQ/bin/$b" && [ -x "$SQ/bin/$b" ] || wrong="$wrong $b"; done
if [ "$RC" -eq 0 ] && [ -z "$wrong" ] && [ "$(head -1 "$SQ/SOURCE_COMMIT")" = "$(git -C "$Q" rev-list -n1 9.9.9)" ] && [ "$RC2" -eq 0 ]; then
    ok "verify-store --restore: the CLI, a tool, cybs and a cross-bin are the ones --refresh-only installs, and the slot is stamped"
else bad "axis 17: not what --refresh-only installs:${wrong:- none}; $(_said "$W/a17r.out")"; fi

Q2="$W/repoQ2"; git clone -q "$Q" "$Q2"
( cd "$Q2" && git rm -q programs/tool.cyr && git -c user.email=t@t -c user.name=t commit -qm "no source for tool" && git tag -f 9.9.9 > /dev/null )
slotq; echo bogus > "$SQ/bin/tool"; restq "$Q2" "$W/a18.out"
if unstamped "$W/a18.out" && grep -q 'skip bin/tool (.*no programs/tool\.cyr at the tag)' "$W/a18.out"; then ok "a tool with no source at the tag is named, and the slot not stamped"
else bad "axis 18: a tool with no source at the tag: $(_said "$W/a18.out")"; fi
Q3="$W/repoQ3"; git clone -q "$Q" "$Q3"; printf '\376\377' | dd of="$Q3/bootstrap/asm" bs=1 seek=18 conv=notrunc 2> /dev/null
( cd "$Q3" && git -c user.email=t@t -c user.name=t commit -qam "a seed for no machine" && git tag -f 9.9.9 > /dev/null )
slotq; echo bogus > "$SQ/bin/cybs"; restq "$Q3" "$W/a18c.out" PATH="$W/ustub:$PATH"
if unstamped "$W/a18c.out" && grep -q 'skip bin/cybs' "$W/a18c.out"; then ok "a cybs that cannot be rebuilt here is named, and the slot not stamped"
else bad "axis 18: cybs where the seed does not start: $(_said "$W/a18c.out")"; fi

if [ "$(id -u)" = 0 ]; then
    echo "  SKIP: axis 19: uid 0 writes into a directory of mode 555"; skipped=1
else
    # unwritable <what> <mode> <path in the slot> <what the restore must say>...
    unwritable() {
        _uw=$1; chmod "$2" "$SQ/$3"; shift 3; restq "$Q" "$W/a19.out"; chmod -R u+w "$SQ"; _un=""
        for _ut in "$@"; do grep -qF "  FAIL: could not $_ut" "$W/a19.out" || _un="$_un [$_ut]"; done
        if unstamped "$W/a19.out" && [ -z "$_un" ] && ! grep -qE '^  (restored|rebuilt|removed) ' "$W/a19.out"; then ok "$_uw that cannot be written: named, nothing said to be restored, the slot not stamped"
        else bad "axis 19: $_uw: not said:${_un:- none}; $(_said "$W/a19.out")"; fi
    }
    slotq; for b in cybs tool cycc cycc_cx; do echo bogus > "$SQ/bin/$b"; done
    unwritable "bin/" 555 bin "write bin/cybs" "write bin/tool" "write bin/cycc" "write bin/cycc_cx"
    slotq; echo '# drift' >> "$SQ/lib/probe.cyr"; echo '# stray' > "$SQ/lib/stray.cyr"
    unwritable "lib/" 555 lib "write lib/probe.cyr" "remove lib/stray.cyr"
    slotq; echo '# drift' >> "$SQ/scripts/cyriusly"; unwritable "scripts/" 555 scripts "write scripts/cyriusly"
    slotq; unwritable "SOURCE_COMMIT" 444 SOURCE_COMMIT "write SOURCE_COMMIT"
fi

slotq; set -- bin/say.sh programs/cyrius-init-templates/readme bin/dlopen-helper.c
for f in "$@"; do echo bogus > "$SQ/$f"; done
rc=0; ( cd "$Q" && CYRIUS_HOME="$HQ" sh scripts/verify-store.sh ) > "$W/a20.out" 2>&1 || rc=$?
restq "$Q" "$W/a20r.out"; wrong=""
for f in "$@"; do grep -q "DIFFERS   $f (tracked at the tag as" "$W/a20.out" && cmp -s "$W/slotQ/$f" "$SQ/$f" || wrong="$wrong $f"; done
if [ "$rc" -eq 1 ] && [ "$RC" -eq 0 ] && [ "$RC2" -eq 0 ] && [ -z "$wrong" ] && [ -x "$SQ/bin/say.sh" ]; then ok "a script, a template and dlopen-helper.c that are not the tag's: BAD, each named, and --restore puts them back"
else bad "axis 20 (report rc=$rc): not named, or not the tag's after --restore:${wrong:- none}; $(_said "$W/a20r.out")"; fi

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "${skipped:-0}" -eq 0 ] || { echo "SKIP: $G: axis 19 could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; }
