#!/bin/sh
# deps_cache_concurrent_resolve.sh — 6.8.0 (kana's filing, 2026-12-20). The git-dep cache
# `<home>/deps/<name>/<key>` is ONE for every project on the machine, and two resolves of one dep at
# once used to clone into it in place: the loser's `git clone` failed on the winner's half-made
# directory, or its tamper check met a clone with no `.git` yet and refused it as TAMPERED (kana's
# CI: 3 lanes of 9 on a cold cache). A clone is now built in a private `.<key>.tmp-<n>` beside the
# entry, held with a flock while it runs, and renamed into place whole; the untagged entry, the one
# `cyrius update` replaces, is read under a shared lock its swap takes exclusive.
#
# AXES (file:// origins, a throwaway CYRIUS_HOME, no network):
#   R1  6 `cyrius deps` at once from 6 copies of a project on a COLD cache, 10 rounds — a tagged dep,
#       a tag holding `/`, an untagged dep: every resolve exits 0 and vendors its tag's bytes, and
#       every entry is the tag's commit with a clean tree (RED before: the race)
#   R2  a damaged COMPLETE entry is still refused, by all 6 at once, in today's words: a tracked file
#       edited (R2a), its .git removed (R2b); the entry is not replaced (green before: regression)
#   R3a no `.tmp-` directory is left after the clean runs
#   R3b a stale private directory (no lock: a killed resolve's) holding OTHER bytes is removed by the
#       next resolve and never vendored
#   R3c a resolve that is cloning holds its private directory: a second resolve of the dep succeeds
#       beside it and leaves it alone
#   R3d that resolve killed (its process group, SIGKILL) leaves its directory; the next resolve
#       removes it and succeeds
#   R4  a warm cache re-verified by 6 at once (green before: regression)
#   R5  `cyrius update` re-fetching the untagged dep while 3 resolves read it, 5 updates, its origin
#       moved before each: no reader refuses it and no update waits past 60 s (RED before: the update
#       removed the entry and cloned in place; the swap's first cut without a turnstile let readers
#       starve the update for minutes) — a stress row: what it catches, it catches by chance
#   R6  a resolve paused inside its verify of the untagged entry while `cyrius update` re-fetches it:
#       the update waits, the reader exits 0 on the tree it began with, the update then lands (RED
#       before; and with the swap's renames but no reader lock: the reader compared half of each tree)
#   R7  a resolve that starts while that update waits for the entry waits behind the update (the
#       turnstile: flock grants a shared lock past a waiting exclusive one), then vendors its bytes
#   R8  (wine; named SKIP without it — cass runs it on hardware) the PE CLI's `update` refuses an
#       untagged re-fetch by name, as before, and keeps the entry put in place by hand (RED before:
#       it removed the entry first — no git on PE, so nothing could put it back)
#   R9  (a user + mount namespace; named SKIP without one) `cyrius update` whose old untagged entry
#       cannot be renamed aside (a mount on it: EBUSY; an overlayfs lower layer gives EXDEV) fails by
#       name, rc 1, keeps the entry and vendors nothing (RED before: read as "another resolve won",
#       the update vendored the OLD checkout and exited 0)
#   R10 (x86-64 + gdb; named SKIP without) a resolve of the dep at a tag sweeps while `cyrius update`
#       holds the old untagged entry aside (gdb stops the update at its rename-in and makes it fail):
#       the sweep leaves the old entry and the swap puts it back whole (RED before: unlocked, the
#       sweep removed it and the restore found nothing — the entry lost)
#   R11 (not as root; named SKIP there) a cold resolve under umask 0477 — its private clone
#       directory made, but mode 0300: not openable — fails naming the open's errno 13 and leaves
#       nothing beside the entry (RED before: 64 directories left, which no sweep can open either,
#       and errno 17)
#
# MUTANTS (programs/dev/mutate.cyr replays each; measured 2026-12-20, each red on its row):
# mutant: clone_in_place cbt/deps/named.cyr _process_named_deps "store64(&gargv + gai * 8, priv);" => "store64(&gargv + gai * 8, clone_dir);" -> "R1 6 resolves at once on a cold cache"
# mutant: already_there_is_error cbt/deps/names.cyr _dep_cache_install "if (is_dir(str_from(final)) == 1) { r = 0; }" => "if (is_dir(str_from(final)) == 7) { r = 0; }" -> "R1 6 resolves at once on a cold cache"
# mutant: sweep_dropped cbt/deps/names.cyr _dep_cache_sweep "if (_dep_priv_named(nm) == 1) {" => "if (_dep_priv_named(nm) == 7) {" -> "R3b a stale private directory"
# mutant: sweep_ignores_lock cbt/deps/names.cyr _dep_priv_sweep_one "if (xflock(fd, LOCK_EX | LOCK_NB) == 0) {" => "if (1 == 1) {" -> "R3c a resolve that is cloning"
# mutant: reader_unlocked cbt/deps/named.cyr _process_named_deps "if (dep_tag == 0) { entlk = _dep_entry_lock(clone_dir); }" => "if (dep_tag == 7) { entlk = _dep_entry_lock(clone_dir); }" -> "R6 cyrius update while a resolve is inside its verify"
# mutant: swap_not_exclusive cbt/deps/names.cyr _dep_entry_swap_begin "    xflock(_dep_entry_fd, LOCK_EX);" => "    xflock(_dep_entry_fd, LOCK_SH);" -> "R6 cyrius update while a resolve is inside its verify"
# mutant: turnstile_dropped cbt/deps/names.cyr _dep_entry_swap_begin "if (_dep_turn_fd >= 0) { xflock(_dep_turn_fd, LOCK_EX); }" => "if (_dep_turn_fd >= 7777) { xflock(_dep_turn_fd, LOCK_EX); }" -> "R7 a resolve that starts while the update waits"
# mutant: aside_failure_swallowed cbt/deps/names.cyr _dep_cache_install "if (ra != 0 - 2 && is_dir(str_from(final)) == 1) {" => "if (ra == 7777 && is_dir(str_from(final)) == 1) {" -> "R9 an update whose old entry cannot be renamed aside"
# mutant: aside_unlocked cbt/deps/names.cyr _dep_cache_install "if (afd >= 0) { xflock(afd, LOCK_EX); }" => "if (afd >= 7777) { xflock(afd, LOCK_EX); }" -> "R10 a sweep while the update holds the old entry aside"
# mutant: unopenable_priv_left cbt/deps/names.cyr _dep_priv_make "if (fd < 0 && fd != 0 - 2) {" => "if (fd < 0 && fd == 7777) {" -> "R11 a private clone directory the umask leaves unopenable"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=deps_cache_concurrent_resolve
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
command -v git > /dev/null 2>&1 || { echo "SKIP: $G: git not found"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
SLOWPID=""
. "$ROOT/tests/gates/gate.inc"
WP="$W/wp"
trap '[ -n "$SLOWPID" ] && kill -KILL -- "-$SLOWPID" 2>/dev/null; _wine_down "$WP"; chmod -R u+rwX "$W" 2>/dev/null; rm -rf "$W"' EXIT
unset CYRIUS_LOCAL CYRIUS_LOCKED CYRIUS_LIB_OVERLAY
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/cli.err" && [ -s "$W/cyrius" ] \
  || { echo "FAIL: $G: cbt/cyrius.cyr does not build:"; tail -3 "$W/cli.err" | sed 's/^/      /'; exit 1; }
V=$(tr -d '[:space:]' < VERSION)
H="$W/home"
mkdir -p "$H/versions/$V/bin" "$H/deps" && cp -r lib "$H/versions/$V/lib" \
  && cp "$W/cyrius" "$H/versions/$V/bin/cyrius" && cp "$CC" "$H/versions/$V/bin/cycc" \
  && chmod +x "$H/versions/$V/bin/cyrius" "$H/versions/$V/bin/cycc" && printf '%s\n' "$V" > "$H/current" \
  || { echo "FAIL: $G: cannot stage the throwaway home"; exit 1; }
CY="$H/versions/$V/bin/cyrius"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_ALLOW_PROTOCOL=file
printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$W/gitconfig"
# The origins: tg (tag 1.0.0), sl (tag rel/1.0 — the entry nests), fl (untagged, ~600 files: the
# update's window), each with a module whose bytes name the origin.
mkdir -p "$W/o/tg/dist" "$W/o/sl/dist" "$W/o/fl/dist" "$W/o/fl/pad"
i=0; while [ $i -lt 120 ]; do printf 'fn tg_v%d(): i64 { return %d; }\n' $i $i >> "$W/o/tg/dist/tg.cyr"; i=$((i+1)); done
printf 'fn sl_v(): i64 { return 7; }\n' > "$W/o/sl/dist/sl.cyr"
printf 'fn fl_v(): i64 { return 1; }\n' > "$W/o/fl/dist/fl.cyr"
i=0; while [ $i -lt 600 ]; do printf 'p%d\n' $i > "$W/o/fl/pad/p$i.txt"; i=$((i+1)); done
( cd "$W/o/tg" && git init -q . && git add -A && git commit -qm one && git tag 1.0.0 ) \
 && ( cd "$W/o/sl" && git init -q . && git add -A && git commit -qm one && git tag rel/1.0 ) \
 && ( cd "$W/o/fl" && git init -q . && git add -A && git commit -qm one ) || { echo "FAIL: $G: origins"; exit 1; }
TGC=$(git -C "$W/o/tg" rev-parse '1.0.0^{commit}'); SLC=$(git -C "$W/o/sl" rev-parse 'rel/1.0^{commit}'); FLC=$(git -C "$W/o/fl" rev-parse HEAD)
N=6
mkproj() {   # mkproj <dir>: a project declaring the three deps
    mkdir -p "$1"
    cat > "$1/cyrius.cyml" <<EOF
[package]
name = "p"
version = "0.1.0"
cyrius = "$V"

[deps.tg]
git = "file://$W/o/tg"
tag = "1.0.0"
modules = ["dist/tg.cyr"]

[deps.sl]
git = "file://$W/o/sl"
tag = "rel/1.0"
modules = ["dist/sl.cyr"]

[deps.fl]
git = "file://$W/o/fl"
modules = ["dist/fl.cyr"]
EOF
}
j=0; while [ $j -lt $N ]; do mkproj "$W/p$j"; j=$((j+1)); done
mkproj "$W/q"
cy() { d=$1; shift; ( cd "$d" && HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 exec "$CY" "$@" ); }
# allat <tag> <verb...>: the verb in every p<j> at once; rc in $W/<tag>.rc<j>, output in $W/<tag>.out<j>
allat() {
    t=$1; shift
    j=0; pids=""
    while [ $j -lt $N ]; do
        ( rc=0; cy "$W/p$j" "$@" > "$W/$t.out$j" 2>&1 || rc=$?; echo "$rc" > "$W/$t.rc$j" ) &
        pids="$pids $!"
        j=$((j+1))
    done
    for p in $pids; do wait "$p" || true; done
}
# allrc <tag>: "rc rc rc ..." of the last allat <tag>
allrc() { j=0; s=""; while [ $j -lt $N ]; do s="$s$(cat "$W/$1.rc$j" 2>/dev/null || echo X) "; j=$((j+1)); done; printf '%s' "$s"; }
tmpleft() { find "$H/deps" -name '.*.tmp-*' 2>/dev/null; }
entry_ok() {   # entry_ok <entry> <commit>: HEAD is the commit, the tree is clean (computed from the origin)
    [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" = "$2" ] && [ -z "$(git -C "$1" --no-optional-locks status --porcelain 2>&1)" ]
}
# ── R1 + R3a ──
r1bad=""; r3abad=""
round=0
while [ $round -lt 10 ]; do
    rm -rf "$H/deps"; mkdir -p "$H/deps"
    j=0; while [ $j -lt $N ]; do rm -rf "$W/p$j/lib" "$W/p$j/cyrius.lock"; j=$((j+1)); done
    allat r1 deps
    j=0
    while [ $j -lt $N ]; do
        if [ "$(cat "$W/r1.rc$j")" != 0 ] || ! cmp -s "$W/p$j/lib/tg.cyr" "$W/o/tg/dist/tg.cyr" \
           || ! cmp -s "$W/p$j/lib/sl.cyr" "$W/o/sl/dist/sl.cyr" || ! cmp -s "$W/p$j/lib/fl.cyr" "$W/o/fl/dist/fl.cyr"; then
            [ -n "$r1bad" ] || r1bad="round $round p$j rc=$(cat "$W/r1.rc$j"): $(grep -m2 'error' "$W/r1.out$j" | tr '\n' ' ')"
        fi
        j=$((j+1))
    done
    entry_ok "$H/deps/tg/1.0.0" "$TGC" && entry_ok "$H/deps/sl/rel/1.0" "$SLC" && entry_ok "$H/deps/fl/.untagged" "$FLC" \
        || { [ -n "$r1bad" ] || r1bad="round $round: an entry is not its tag's clean checkout"; }
    [ -z "$(tmpleft)" ] || { [ -n "$r3abad" ] || r3abad="round $round: $(tmpleft | head -2 | tr '\n' ' ')"; }
    round=$((round+1))
done
[ -z "$r1bad" ] && ok "R1 6 resolves at once on a cold cache, 10 rounds: every one exits 0 and vendors its tag's bytes; every entry is its tag's clean checkout" \
    || bad "R1 6 resolves at once on a cold cache: $r1bad"
# ── R4 (the cache is warm from R1's last round) ──
allat r4 deps
[ "$(allrc r4)" = "0 0 0 0 0 0 " ] && ok "R4 a warm cache re-verified by 6 at once (rc $(allrc r4))" \
    || bad "R4 a warm cache re-verified by 6 at once: rc $(allrc r4): $(grep -h -m1 error "$W"/r4.out* | head -1)"
# ── R2 ──
TGE="$H/deps/tg/1.0.0"
printf 'fn planted(): i64 { return 66; }\n' >> "$TGE/dist/tg.cyr"
allat r2a deps
n=0; j=0; while [ $j -lt $N ]; do
    [ "$(cat "$W/r2a.rc$j")" != 0 ] && grep -qF "error: cached checkout for dep 'tg' tag '1.0.0' does not match its source — refusing tampered cache: a tracked file's content, mode or type differs from the tag." "$W/r2a.out$j" && n=$((n+1))
    j=$((j+1))
done
[ $n -eq $N ] && grep -q planted "$TGE/dist/tg.cyr" && ok "R2a an edited COMPLETE entry is refused by all 6 at once in today's words, and is not replaced" \
    || bad "R2a an edited complete entry: $n of $N refused (rc $(allrc r2a)): $(grep -h -m1 error "$W"/r2a.out* | head -1)"
rm -rf "$TGE/.git"
allat r2b deps
n=0; j=0; while [ $j -lt $N ]; do
    [ "$(cat "$W/r2b.rc$j")" != 0 ] && grep -qF "error: cached checkout for dep 'tg' tag '1.0.0' does not match its source — refusing tampered cache: its .git is missing, is not a real directory, or git cannot read it." "$W/r2b.out$j" && n=$((n+1))
    j=$((j+1))
done
[ $n -eq $N ] && [ ! -e "$TGE/.git" ] && ok "R2b an entry with its .git removed is refused by all 6 at once in today's words, and is not replaced" \
    || bad "R2b an entry with no .git: $n of $N refused (rc $(allrc r2b)): $(grep -h -m1 error "$W"/r2b.out* | head -1)"
[ -z "$(tmpleft)" ] && ok "R3a no .tmp- directory left after the clean and the refused runs" || bad "R3a ${r3abad:-$(tmpleft | head -2 | tr '\n' ' ')}"
# ── R3b ──
rm -rf "$H/deps/tg"; mkdir -p "$H/deps/tg"
STALE="$H/deps/tg/.1.0.0.tmp-424242"
git clone -q --depth 1 -b 1.0.0 "file://$W/o/tg" "$STALE" 2> /dev/null && printf 'fn stale(): i64 { return 9; }\n' > "$STALE/dist/tg.cyr" \
    || bad "R3b setup: cannot stage the stale directory"
rm -rf "$W/q/lib" "$W/q/cyrius.lock"
rc=0; cy "$W/q" deps > "$W/r3b.out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ] && cmp -s "$W/q/lib/tg.cyr" "$W/o/tg/dist/tg.cyr" && [ ! -e "$STALE" ] && entry_ok "$TGE" "$TGC"; then
    ok "R3b a stale private directory (no lock) holding other bytes is removed by the next resolve and never vendored"
else bad "R3b a stale private directory: rc=$rc stale-left=$([ -e "$STALE" ] && echo yes || echo no) $(grep -m1 error "$W/r3b.out")"; fi
# A git on PATH that holds a clone (SLOW_GIT: R3c), marks a finished one (MARK_CLONE: R6), or holds an
# untagged entry's verify (PAUSE_GIT=<who>, while $W/pause exists, marking $W/paused.<who>: R6 / R7)
# where the test can see it; otherwise it is the real git.
REALGIT=$(command -v git)
mkdir -p "$W/slow"
cat > "$W/slow/git" <<EOF
#!/bin/sh
case " \$* " in
    *" clone "*)
        [ -n "\$SLOW_GIT" ] && { : > "$W/slow.mark"; sleep 60; }
        [ -n "\$MARK_CLONE" ] && { "$REALGIT" "\$@"; r=\$?; : > "$W/cloned"; exit \$r; } ;;
    *" diff-files "*) case "\$GIT_WORK_TREE" in *.untagged)
        [ -n "\$PAUSE_GIT" ] && [ -e "$W/pause" ] && { : > "$W/paused.\$PAUSE_GIT"; while [ -e "$W/pause" ]; do sleep 0.05; done; } ;; esac ;;
esac
exec "$REALGIT" "\$@"
EOF
chmod +x "$W/slow/git"
# ── R3c / R3d: a resolve held mid-clone by a git that sleeps on `clone` ──
if command -v setsid > /dev/null 2>&1; then
    rm -rf "$H/deps/tg" "$W/p0/lib" "$W/p0/cyrius.lock" "$W/q/lib" "$W/q/cyrius.lock"
    # setsid: a process group of its own (the CLI, the git it runs, git's sleep), its leader's pid
    # written by the leader itself — the group is what the kill below takes.
    ( cd "$W/p0" && exec env PATH="$W/slow:$PATH" SLOW_GIT=1 HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 \
        CYRIUS_NO_WARN_PIN_DRIFT=1 setsid sh -c 'echo $$ > "$1"; shift; exec "$@"' sh "$W/slow.pid" "$CY" deps > "$W/slow.out" 2>&1 ) &
    spid=$!
    k=0; while [ ! -e "$W/slow.mark" ] && [ $k -lt 300 ]; do sleep 0.1; k=$((k+1)); done
    SLOWPID=$(cat "$W/slow.pid" 2> /dev/null || true)
    LIVE=$(find "$H/deps/tg" -maxdepth 1 -name '.1.0.0.tmp-*' 2> /dev/null || true)
    rc=0; cy "$W/q" deps > "$W/r3c.out" 2>&1 || rc=$?
    if [ -n "$LIVE" ] && [ "$rc" -eq 0 ] && [ -d "$LIVE" ] && cmp -s "$W/q/lib/tg.cyr" "$W/o/tg/dist/tg.cyr"; then
        ok "R3c a resolve that is cloning holds its private directory: a second resolve succeeds beside it and leaves it alone"
    else bad "R3c a resolve that is cloning: live=[${LIVE:-none appeared}] rc=$rc still-there=$([ -n "$LIVE" ] && [ -d "$LIVE" ] && echo yes || echo no) $(grep -m1 error "$W/r3c.out")"; fi
    [ -n "$SLOWPID" ] && kill -KILL -- "-$SLOWPID" 2> /dev/null || true
    wait "$spid" 2> /dev/null || true; SLOWPID=""
    left=no; [ -n "$LIVE" ] && [ -d "$LIVE" ] && left=yes
    rm -rf "$W/q/lib" "$W/q/cyrius.lock"
    rc=0; cy "$W/q" deps > "$W/r3d.out" 2>&1 || rc=$?
    if [ "$left" = yes ] && [ "$rc" -eq 0 ] && [ -z "$(tmpleft)" ] && cmp -s "$W/q/lib/tg.cyr" "$W/o/tg/dist/tg.cyr"; then
        ok "R3d that resolve killed (SIGKILL, its process group) leaves its directory; the next resolve removes it and succeeds"
    else bad "R3d a killed resolve: left-behind=$left rc=$rc tmp-left=[$(tmpleft | head -1)] $(grep -m1 error "$W/r3d.out")"; fi
else
    bad "R3c/R3d cannot run: setsid (util-linux) not found — the killed-resolve rows need a process group of their own"
fi
# ── R5 ──
rm -rf "$H/deps/fl"
rc=0; cy "$W/p0" deps > "$W/r5s.out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || bad "R5 setup: rc=$rc $(grep -m1 error "$W/r5s.out")"
rm -f "$W/r5.done"
# Each update first moves the origin (every pad file and the module rewritten), so a reader that
# straddled a swap would see two different trees.
( k=0; while [ $k -lt 5 ]; do
      i=0; while [ $i -lt 600 ]; do printf 'p%d r%d\n' $i $k > "$W/o/fl/pad/p$i.txt"; i=$((i+1)); done
      printf 'fn fl_v(): i64 { return %d; }\n' $((k + 2)) > "$W/o/fl/dist/fl.cyr"
      git -C "$W/o/fl" commit -qam "r$k" || true
      rc=0; ( cd "$W/p0" && HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 exec timeout 60 "$CY" update ) > "$W/r5u.out$k" 2>&1 || rc=$?
      echo "$rc" > "$W/r5u.rc$k"
      k=$((k+1))
  done; : > "$W/r5.done" ) &
upid=$!
rpids=""
j=1
while [ $j -le 3 ]; do
    ( k=0; while [ ! -e "$W/r5.done" ] && [ $k -lt 3000 ]; do
          rc=0; cy "$W/p$j" deps > "$W/r5r.$j.$k" 2>&1 || rc=$?
          [ "$rc" -eq 0 ] && rm -f "$W/r5r.$j.$k" || echo "$rc" > "$W/r5r.$j.$k.rc"
          k=$((k+1))
      done; echo "$k" > "$W/r5r.$j.n" ) &
    rpids="$rpids $!"
    j=$((j+1))
done
wait "$upid"
for p in $rpids; do wait "$p" || true; done
ufail=""; k=0; while [ $k -lt 5 ]; do r=$(cat "$W/r5u.rc$k" 2> /dev/null || echo missing); [ "$r" = 0 ] || ufail="$ufail update#$k rc=$r($( [ "$r" = 124 ] && echo 'waited past 60 s' || grep -m1 error "$W/r5u.out$k"))"; k=$((k+1)); done
reads=$(( $(cat "$W/r5r.1.n" 2> /dev/null || echo 0) + $(cat "$W/r5r.2.n" 2> /dev/null || echo 0) + $(cat "$W/r5r.3.n" 2> /dev/null || echo 0) ))
rfail=$(find "$W" -maxdepth 1 -name 'r5r.*.rc' | wc -l | tr -d ' ')
grep -q 're-fetching' "$W/r5u.out0" || ufail="$ufail (update#0 never re-fetched)"
if [ -z "$ufail" ] && [ "$rfail" -eq 0 ] && [ "$reads" -gt 0 ]; then
    ok "R5 cyrius update re-fetching the untagged dep 5 times (its origin moved each time) while 3 resolves read it: $reads reads, none refused, no update starved"
else
    first=$(find "$W" -maxdepth 1 -name 'r5r.*.rc' | sed -n 1p); first=${first%.rc}
    bad "R5 cyrius update while 3 resolves read the entry: $rfail of $reads reads failed$ufail${first:+: $(grep -m1 error "$first")}"
fi
[ -z "$(tmpleft)" ] || bad "R5 a .tmp- directory left: $(tmpleft | head -1)"
# ── R6 / R7: the swap waits for the reader inside the entry, and a later reader waits behind it ──
# Reader A pauses inside its verify of the untagged entry (between building its index from HEAD and
# comparing the tree); `cyrius update` re-fetches the entry meanwhile (the origin moved); once its
# clone is done, reader B starts. A and the update must both exit 0 (R6: the update waited for A,
# which finished on the tree it began with); B must not enter the entry while the update waits
# (R7: the turnstile) and must vendor the update's bytes.
rdr() {   # rdr <who> <project>: a resolve whose verify of the untagged entry pauses while $W/pause exists
    rc=0
    ( cd "$2" && exec env PATH="$W/slow:$PATH" PAUSE_GIT="$1" HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 \
        CYRIUS_NO_WARN_PIN_DRIFT=1 "$CY" deps ) > "$W/r6$1.out" 2>&1 || rc=$?
    echo "$rc" > "$W/r6$1.rc"
}
: > "$W/pause"
rdr A "$W/p1" &
apid=$!
k=0; while [ ! -e "$W/paused.A" ] && [ $k -lt 300 ]; do sleep 0.1; k=$((k+1)); done
pa=no; [ -e "$W/paused.A" ] && pa=yes
printf 'fn fl_v(): i64 { return 99; }\n' > "$W/o/fl/dist/fl.cyr"
git -C "$W/o/fl" commit -qam r6
( cd "$W/p0" && exec env PATH="$W/slow:$PATH" MARK_CLONE=1 HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 \
    CYRIUS_NO_WARN_PIN_DRIFT=1 timeout 60 "$CY" update ) > "$W/r6u.out" 2>&1 &
upid=$!
k=0; while [ ! -e "$W/cloned" ] && kill -0 "$upid" 2> /dev/null && [ $k -lt 300 ]; do sleep 0.1; k=$((k+1)); done
# The update now takes the turnstile and waits for A's lock (one that does not wait swaps the entry
# under A and is done within this).
k=0; while kill -0 "$upid" 2> /dev/null && [ $k -lt 10 ]; do sleep 0.1; k=$((k+1)); done
rdr B "$W/p2" &
bpid=$!
k=0; while [ ! -e "$W/paused.B" ] && [ $k -lt 30 ]; do sleep 0.1; k=$((k+1)); done
pb=no; [ -e "$W/paused.B" ] && pb=yes
rm -f "$W/pause"
wait "$apid"; wait "$bpid"; rc=0; wait "$upid" || rc=$?
FL2=$(git -C "$W/o/fl" rev-parse HEAD)
if [ "$pa" = yes ] && [ "$(cat "$W/r6A.rc")" = 0 ] && [ "$rc" -eq 0 ] && grep -q 're-fetching' "$W/r6u.out" \
   && entry_ok "$H/deps/fl/.untagged" "$FL2" && grep -q 'return 99;' "$W/p0/lib/fl.cyr"; then
    ok "R6 the swap waits for a resolve paused inside its verify of the untagged entry: the reader exits 0 on the tree it began with, then the update re-fetches"
else
    bad "R6 cyrius update while a resolve is inside its verify: paused=$pa reader rc=$(cat "$W/r6A.rc" 2> /dev/null) update rc=$rc: $(grep -h -m1 error "$W/r6A.out" "$W/r6u.out" | head -1)"
fi
if [ "$pb" = no ] && [ "$(cat "$W/r6B.rc")" = 0 ] && grep -q 'return 99;' "$W/p2/lib/fl.cyr"; then
    ok "R7 a resolve that starts while the update waits for the entry waits behind it, then vendors the update's bytes"
else
    bad "R7 a resolve that starts while the update waits: entered before the update=$pb rc=$(cat "$W/r6B.rc" 2> /dev/null) vendored=[$(cat "$W/p2/lib/fl.cyr" 2> /dev/null)] $(grep -m1 error "$W/r6B.out")"
fi
# ── R8: the PE CLI under wine — `cyrius update` keeps a pre-populated untagged entry ──
# Windows has no fork, so no git: an untagged dep there lives in a cache entry put in place by hand,
# and `update` refuses its re-fetch by name. The entry stays (RED before: the update removed it first).
if command -v wine > /dev/null 2>&1; then
    WHM="$W/whome"; mkdir -p "$WHM" "$W/pe" "$H/deps/fl/.untagged/dist"
    printf 'fn fl_v(): i64 { return 5; }\n' > "$H/deps/fl/.untagged/dist/fl.cyr"
    printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps.fl]\ngit = "file://%s/o/fl"\nmodules = ["dist/fl.cyr"]\n' "$V" "$W" > "$W/pe/cyrius.cyml"
    "$CC" < src/main_win.cyr > "$W/cc_win" 2> /dev/null && chmod +x "$W/cc_win" \
      && "$W/cc_win" < cbt/cyrius.cyr > "$W/cyrius.exe" 2> "$W/pe.err" && [ -s "$W/cyrius.exe" ] \
      || bad "R8 setup: the PE CLI does not cross-build: $(grep -m1 error "$W/pe.err")"
    HW=$(WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all winepath -w "$H" 2> /dev/null || true)
    rc=0; ( cd "$W/pe" && exec env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' CYRIUS_HOME="$HW" CYRIUS_RESOLVED=1 \
        CYRIUS_NO_WARN_PIN_DRIFT=1 timeout 300 wine "$W/cyrius.exe" update ) > "$W/r8.out" 2>&1 || rc=$?
    tr -d '\r' < "$W/r8.out" > "$W/r8.txt"
    if [ "$rc" -eq 1 ] && grep -qF "error: dep 'fl' needs a git clone, which cyrius cannot run on this platform" "$W/r8.txt" \
       && [ -f "$H/deps/fl/.untagged/dist/fl.cyr" ]; then
        ok "R8 wine: cyrius.exe update refuses the untagged re-fetch by name (rc 1) and keeps the entry put in place by hand"
    else bad "R8 wine: rc=$rc entry-kept=$([ -f "$H/deps/fl/.untagged/dist/fl.cyr" ] && echo yes || echo no) $(grep -m1 error "$W/r8.txt")"; fi
else
    echo "  SKIP: R8 — wine not found; the PE leg runs where wine is installed, and on cass"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
# ── R9: `cyrius update` whose old untagged entry cannot be renamed aside ──
# A mount on the entry (a bind mount here; an overlayfs lower layer gives EXDEV the same way) makes
# its rename fail. Under the swap's exclusive lock nothing else can have put an entry there, so the
# update must fail by name and keep the old one — RED before: the failure was read as "another
# resolve won", the fresh clone dropped, the OLD checkout vendored and the update exited 0.
if unshare --user --map-root-user --mount true 2> /dev/null; then
    rm -rf "$H/deps/fl" "$W/p0/lib" "$W/p0/cyrius.lock"
    rc=0; cy "$W/p0" deps > "$W/r9s.out" 2>&1 || rc=$?
    OLDC=$(git -C "$H/deps/fl/.untagged" rev-parse HEAD 2> /dev/null || true)
    cp "$W/p0/lib/fl.cyr" "$W/r9.old" 2> /dev/null || true
    printf 'fn fl_v(): i64 { return 9; }\n' > "$W/o/fl/dist/fl.cyr"
    git -C "$W/o/fl" commit -qam r9
    rm -rf "$W/p0/lib" "$W/p0/cyrius.lock"
    if [ "$rc" -eq 0 ] && [ -n "$OLDC" ] && [ -s "$W/r9.old" ]; then
        rc=0; ( cd "$W/p0" && exec env HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 \
            unshare --user --map-root-user --mount sh -c 'mount --bind "$1" "$1" || exit 98; shift; exec "$@"' \
            sh "$H/deps/fl/.untagged" timeout 60 "$CY" update ) > "$W/r9.out" 2>&1 || rc=$?
        oldv=no; cmp -s "$W/p0/lib/fl.cyr" "$W/r9.old" && oldv=yes
        if [ "$rc" -eq 1 ] && grep -qF "error: cannot move the fresh clone of dep 'fl' into the cache: $H/deps/fl/.untagged (errno " "$W/r9.out" \
           && [ "$oldv" = no ] && entry_ok "$H/deps/fl/.untagged" "$OLDC" && [ -z "$(tmpleft)" ]; then
            ok "R9 an update whose old untagged entry cannot be renamed aside (a mount on it) fails by name, rc 1, keeps the entry, vendors nothing"
        else
            bad "R9 an update whose old entry cannot be renamed aside: rc=$rc old-bytes-vendored=$oldv entry-kept=$(entry_ok "$H/deps/fl/.untagged" "$OLDC" && echo yes || echo no) tmp-left=[$(tmpleft | head -1)] $(grep -m1 -e error -e re-fetching "$W/r9.out")"
        fi
    else
        bad "R9 setup: rc=$rc entry=${OLDC:-none} $(grep -m1 error "$W/r9s.out")"
    fi
else
    echo "  SKIP: R9 — unshare --user --map-root-user --mount is not permitted here (unprivileged user namespaces off); the row needs a mount on the entry"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi
# ── R10: a sweep while the swap holds the old entry aside ──
# gdb stops `cyrius update` at its rename of the new clone into place (the old entry already renamed
# aside, under a private `.untagged.tmp-<n>` name) and makes that rename fail, so the swap must put
# the old entry back. Meanwhile a resolve of the same dep at a tag sweeps `<deps>/fl/`. The swap
# holds the old entry locked, so the sweep leaves it and it is restored whole — RED before: unheld,
# the sweep removed it and the update's restore found nothing (the entry lost; met mid-removal, a
# half-removed entry put back).
gdbok=""
command -v gdb > /dev/null 2>&1 && gdbok=$(gdb -batch -nx -ex 'set startup-with-shell off' -ex 'set disable-randomization off' \
    -ex run -ex 'print $_streq("a", "a")' --args /bin/true 2>&1 || true)
if [ "$(uname -m)" != x86_64 ]; then
    echo "  SKIP: R10 — the row stops the CLI at x86-64's rename syscall (82); this host is $(uname -m)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif ! command -v gdb > /dev/null 2>&1; then
    echo "  SKIP: R10 — gdb not found; the row needs it to stop the update between its two renames"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif case "$gdbok" in *"exited normally"*"= 1"*) false ;; *) true ;; esac; then
    echo "  SKIP: R10 — gdb cannot run a program under ptrace here, or has no \$_streq; the row needs both"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    rm -rf "$H/deps/fl" "$W/p0/lib" "$W/p0/cyrius.lock" "$W/r10.paused" "$W/r10.go"
    rc=0; cy "$W/p0" deps > "$W/r10s.out" 2>&1 || rc=$?
    OLDC=$(git -C "$H/deps/fl/.untagged" rev-parse HEAD 2> /dev/null || true)
    printf 'fn fl_v(): i64 { return 10; }\n' > "$W/o/fl/dist/fl.cyr"
    git -C "$W/o/fl" commit -qam r10 && git -C "$W/o/fl" tag t10
    mkdir -p "$W/s10"
    printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps.fl]\ngit = "file://%s/o/fl"\ntag = "t10"\nmodules = ["dist/fl.cyr"]\n' "$V" "$W" > "$W/s10/cyrius.cyml"
    FIN="$H/deps/fl/.untagged"
    cat > "$W/r10.gdb" <<EOF
set pagination off
set confirm off
set print inferior-events off
set startup-with-shell off
set disable-randomization off
set \$hit = 0
catch syscall 82
condition 1 \$_streq((char *) \$rsi, "$FIN")
commands 1
silent
if \$hit == 0
set \$hit = 1
shell : > "$W/r10.paused"; k=0; while [ ! -e "$W/r10.go" ] && [ \$k -lt 600 ]; do sleep 0.1; k=\$((k+1)); done
set \$rdi = 0
end
continue
end
run
quit \$_exitcode
EOF
    if [ "$rc" -eq 0 ] && [ -n "$OLDC" ]; then
        rm -rf "$W/p0/lib" "$W/p0/cyrius.lock"
        ( cd "$W/p0" && exec env HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 \
            timeout 120 gdb -batch -nx -x "$W/r10.gdb" --args "$CY" update ) > "$W/r10u.out" 2>&1 &
        upid=$!
        k=0; while [ ! -e "$W/r10.paused" ] && kill -0 "$upid" 2> /dev/null && [ $k -lt 600 ]; do sleep 0.1; k=$((k+1)); done
        pz=no; [ -e "$W/r10.paused" ] && pz=yes
        aside=$(find "$H/deps/fl" -maxdepth 1 -name '.untagged.tmp-*' 2> /dev/null | wc -l | tr -d ' ')
        src=0; cy "$W/s10" deps > "$W/r10w.out" 2>&1 || src=$?
        : > "$W/r10.go"
        urc=0; wait "$upid" || urc=$?
        if [ "$pz" = yes ] && [ "$aside" -eq 2 ] && [ "$src" -eq 0 ] && [ "$urc" -eq 1 ] \
           && grep -qF "error: cannot move the fresh clone of dep 'fl' into the cache: $FIN (errno 14)" "$W/r10u.out" \
           && entry_ok "$FIN" "$OLDC" && [ -z "$(tmpleft)" ]; then
            ok "R10 a resolve sweeping while the update holds the old untagged entry aside leaves it, and the failed swap puts it back whole"
        else
            bad "R10 a sweep while the update holds the old entry aside: paused=$pz private-dirs-then=$aside sweeper rc=$src update rc=$urc entry-restored=$(entry_ok "$FIN" "$OLDC" && echo yes || echo no) tmp-left=[$(tmpleft | head -1)] $(grep -h -m1 error "$W/r10u.out" "$W/r10w.out" | head -1)"
        fi
    else
        bad "R10 setup: rc=$rc entry=${OLDC:-none} $(grep -m1 error "$W/r10s.out")"
    fi
fi
# ── R11: a private directory made but not openable (umask 0477: mode 0300) ──
# RED before: each of 64 tries left its directory beside the entry (unopenable, so no sweep removes
# it either) and the error named errno 17 (EEXIST), not the open's EACCES.
if [ "$(id -u)" = 0 ]; then
    echo "  SKIP: R11 — running as root, which opens a mode-0300 directory anyway; the row needs an unprivileged user"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    rm -rf "$H/deps/tg"; mkdir -p "$H/deps/tg" "$W/u11"
    printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps.tg]\ngit = "file://%s/o/tg"\ntag = "1.0.0"\nmodules = ["dist/tg.cyr"]\n' "$V" "$W" > "$W/u11/cyrius.cyml"
    rc=0; ( umask 0477 && cy "$W/u11" deps ) > "$W/r11.out" 2>&1 || rc=$?
    chmod -R u+rwX "$W/u11" "$H/deps/tg" 2> /dev/null || true
    left=$(ls -A "$H/deps/tg" | wc -l | tr -d ' ')
    if [ "$rc" -eq 1 ] && grep -qF "error: cannot create a private clone directory beside $H/deps/tg/1.0.0 for dep 'tg' (errno 13)" "$W/r11.out" \
       && [ "$left" -eq 0 ]; then
        ok "R11 a private clone directory the umask leaves unopenable is removed and its EACCES named (rc 1, nothing left beside the entry)"
    else
        bad "R11 a private clone directory the umask leaves unopenable: rc=$rc left-beside-the-entry=$left $(grep -m1 error "$W/r11.out")"
    fi
fi

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
exit 0
