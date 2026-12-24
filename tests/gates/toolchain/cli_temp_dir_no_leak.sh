#!/bin/sh
# tests/gates/toolchain/cli_temp_dir_no_leak.sh — v6.6.6
#
# The `cyrius` CLI must not leave its PRIVATE TEMP DIRECTORY behind on any exit path.
#
# THE DEFECT. `_cbt_tmpdir()` (cbt/build.cyr) creates `<base>/cyrius-<pid>` on first
# use — added at v6.4.81 to close CYRIUS-2026-0005/CYRIUS-2026-0006, which were about the SHARED `/tmp`
# namespace, not about lifetime — and from that release to 6.6.5 NOTHING ever removed
# it. Every `cyrius run` / `lint` / `test` / `lsp` / `deps` left one empty directory in
# `/tmp` for good. Measured on the maintainer's box at 6.6.5: 5,005 `/tmp/cyrius-<pid>`
# directories, 398 of the 400 newest of them EMPTY. Each one is 4 KB of inode and a
# name in a directory every other tool on the box has to scan.
#
# THE FIX (CHANGELOG [6.6.6]). `_cbt_tmpdir_cleanup()` rmdirs it, called from the CLI's
# single normal exit at the bottom of cbt/cyrius.cyr and from `_cbt_exit` on the
# parent-side `sys_exit` paths that can run after a temp dir exists.
#
# ⭐ WHY AXIS 1 IS LOAD-BEARING. Most of this gate asserts "no directory was left", and
# a verb that never creates one satisfies that trivially — a gate made only of deltas
# would pass just as happily against a CLI whose temp dir was never built. Axis 1 proves
# each verb genuinely calls `_cbt_tmpdir()`, by a completely different observable from
# the leak count: it OCCUPIES all 16 candidate names for the CLI's own pid, which forces
# the documented fail-closed refusal ("16 candidates were taken"). A verb that never
# asks for a temp dir cannot produce that message.
#
# ⭐ AND AXIS 0 PROVES THE COUNTER. A counting method that can never see a directory
# makes every delta 0. Axis 0 plants one under a name no CLI process can take and
# requires the counter to report it.
#
# ⭐ AXIS 4 PINS THE SHAPE OF THE FIX: rmdir, never a recursive sweep. `cyrius lsp` with
# no CYRIUS_HOME prints this path and tells the user to copy the binary out of it, and a
# SIGKILLed `cyrius test` leaves its `test_bin` for a post-mortem (that is exactly what
# the 2 non-empty directories in the sample above were). A cleanup that deleted them
# would be data loss, so a file planted in the live directory must SURVIVE.
#
# ⚠ THIS GATE IS POSIX-ONLY BY CONSTRUCTION (it counts `/tmp/cyrius-*`). Windows IS
# covered — 6.6.6 wired the `RemoveDirectoryW` reroute `xrmdir` was missing on PE — but
# the rows that prove it need wine and the cross-built PE CLI, so they live in
# `tests/gates/platform/cbt_fork_sites_have_pe_arm.sh` axis 4 (a `%TEMP%` delta over the
# verbs it already runs, plus a direct five-behaviour `xrmdir` probe as the premise).
#
# MUTATION PROOF (run at 6.6.6, in a scratch tree — RED then GREEN):
#   * delete `_cbt_tmpdir_cleanup();` from the bottom of cbt/cyrius.cyr and rebuild the
#     CLI -> axis 2 RED for every temp-creating verb (1 directory left each) and axis 3
#     RED on both error paths; axes 0, 1 and 4 stay GREEN.
#   * turn one routed `_cbt_exit(1)` (cbt/deps.cyr) back into a bare `sys_exit(1)` and
#     rebuild -> axis 5 RED, naming the file and line; axes 0-4 stay GREEN (nothing
#     drives that path, which is the point of the axis).
#   * replace the `xrmdir(d)` body of `_cbt_tmpdir_cleanup` with a recursive sweep
#     (unlink every entry, then rmdir) -> axis 4 RED (the planted file is gone); axes 2
#     and 3 stay green, which is the point: axis 4 is the only one that sees it.
#   * real tree, unmutated -> all axes GREEN.
#   * (6.7.10) `_dep_wt_run` keeping its stderr capture for the process's life again (the pre-fix
#     `_dep_wt_err` CLI) -> axis 6 RED on all three git rows (1 directory left each, holding wt_err);
#     its anti-vacuous rows stay GREEN (the queries ran).
#   * (6.7.11, axis 7) compile() keeping `cpp_<pid>` on a failed compile -> 4 RED (axis 3's compile
#     error, 7's check on a compile error and on an undefined fn, the compiler killed); distlib's
#     collect keeping `dlverifyerr<t>` -> 1 RED (7's distlib row); `_cbt_tmpbase` ignoring
#     $TMPDIR -> 5 RED (axis 1's squeeze, axis 4, and 7's three kill rows); `cc_err` dropped from
#     check.sh's scratch vocabulary -> 1 RED (7's last row: the kill leaves a name the reaper keeps).
#   * (6.7.12, axis 7's kill rows; each mutant replaces build/cyrius) no `_cbt_sig_install()` in
#     main, or the 6.7.11 CLI -> 19 RED (every kill row's dir and compiler, build's k7out.tmp, the
#     planted dir's leftover names, the nohup row's TERM, the distlib kill); `_cbt_sig_stop` not
#     stopping children -> 8 RED (each run's compiler still running, the distlib dir and compilers);
#     distlib's children tracked as exec'd tools (SIGKILLed, not forwarded) -> 2 RED (the distlib
#     dir, its six compilers); an inherited SIG_IGN overridden -> 1 RED (the nohup row).
#   * (6.7.13) capacity's `cap_err` / compiler and `_dep_wt_run`'s `wt_err` / git child untracked
#     again (the 6.7.13-open CLI) -> 4 RED (capacity's dir and compiler, the --local git row's dir
#     and git); their anti-vacuous rows stay GREEN. `_dep_wt_run`'s stdout capture untracked again
#     (that commit's CLI) -> 2 RED (the rev-parse and ls-remote rows' dirs, holding wt_out / ls_remote).
#   * (6.7.13, D39) the 6.7.12 `_cbt_sig_exit` (exit(128+N) after the cleanup, no re-raise) -> 1 RED
#     (the cyrius parent row: st[1] 0, an exit); every `$?` row stays GREEN (143 either way), which is
#     why that row reads the wait status through a parent that can tell the two apart.
#     The distlib mirror's slot never set (`_cbt_sig_tree_set` dropped from `_distlib_mirror_make`), or
#     the round's entry.cyr untracked -> 1 RED each (the distlib kill row's dist/.dlverify-<pid>).
#   * (6.7.14) the gate run under `nohup` before the k7hup launcher -> 3 RED (check and build SIGHUP
#     read $? 0, build's k7out.tmp.<pid> left: the CLI kept the inherited ignore and compiled on);
#     with it, GREEN under nohup and from a plain shell. k7hup without its `signal_default(1)` ->
#     1 RED from a plain shell (the launcher row: rc 0, not 129) and 4 under nohup (that row + the 3).
#   * (6.7.14, axis 7's deps git rows) the 6.7.14-open CLI -> 10 RED (the fsck / rev-parse rows' dirs,
#     the stand-in git running, no TERM recorded; the clone stand-in running, no TERM; the real
#     clone running and its partial cache dir left). `_git_run` forking with fwd 0 -> 3 RED (no
#     TERM at fsck / rev-parse / ls-files); the clone with fwd 0 -> 2 RED (no TERM, the partial clone
#     left); `_git_run`'s outf untracked -> 1 RED (rev-parse's git_rev_out); `git_err` untracked ->
#     3 RED; the verify's index / lock / outf untracked -> 1 RED (ls-files' dep_verify_index).
#   * (6.7.14, axis 7's scratch-resolve rows) the CLI before `_dep_scr_*` -> 4 RED (--locked's dir,
#     the dry pass's dir, the mid-copy dir, the planted-file row's 16 leftovers); the sibling temp
#     not named before `_aw_open` -> 1 RED (the mid-copy row's .cyrtmp); the dry pass not recorded
#     -> 1 RED; every mkdir-p prefix recorded, not only the root and below -> the temp base itself
#     removed (RED, and every later run then fails to start under it).
#   * (6.7.15, axis 7's planted-temp row) the CLI before the held record (6.7.14's predicted name)
#     -> 1 RED (19 of the 20 planted files left: the kill unlinked the predicted one).
#   * (6.7.16, axis 7's renamed-temp row) the clear dropped from `_dep_aw_finish` (6.7.15's kept
#     record) -> 1 RED (624 of 640 planted files left: one per copy, at the temp name it renamed).
#   * (6.7.15, axis 7's TERM-ignoring git row; each mutant replaces build/cyrius) the 6.7.14 CLI
#     (git tracked fwd 1: a wait without limit) -> 1 RED (the CLI exits 59,952 ms after the SIGTERM,
#     when the stand-in's sleep 60 ends); fwd 2 SIGKILLed at once (no signal sent) -> 6 RED (no TERM
#     recorded at fsck / rev-parse / ls-files / clone, the ignoring stand-in "given" 14 ms, the real
#     clone's partial directory left); the grace without its WNOHANG poll (always the whole 2 s) ->
#     1 RED (the cooperating clone row: 2,025 ms).
#
# 6.7.22, axis 3's lsp row (programs/dev/mutate.cyr runs this one): the build removed only once the install is good.
# mutant: lsp_left cbt/cyrius.cyr main "            sys_unlink(lsp_out);\n            if (lcr == 1) {\n                _err(\"failed to install cyrius-lsp\");\n                return 1;\n            }\n" => "            if (lcr == 1) {\n                _err(\"failed to install cyrius-lsp\");\n                return 1;\n            }\n            sys_unlink(lsp_out);\n" -> "a REFUSED lsp install leaves 0 temp dirs"
#
# 6.8.0, axis 7's real-clone row (kana's filing): a dep clone is built in a private directory beside its
# cache entry; git empties it on the forwarded SIGTERM and the handler removes the directory.
# mutant: clone_dir_left cbt/sigclean.cyr _cbt_sig_fire "    if (_cbt_sig_cdir != 0 && _cbt_sig_cdir_owner == me) { xrmdir(_cbt_sig_cdir); }\n" => "" -> "and removed its partial clone from the dep cache"
#
# AXIS 7 (6.7.11) — every compile FAILURE with the CLI alive leaves nothing (a compile error and
# an undefined fn under `cyrius check`, a build renamed onto a directory, a distlib verify refused
# mid-round, the compiler killed by a signal). Measured before writing it: every one of those
# failure paths already unlinked its scratch (6.5.19 / 6.6.6 / 6.6.20); the leftovers on this box
# were all kills mid-compile. Since 6.7.12 a CLI stopped by SIGTERM / SIGINT / SIGHUP mid-compile
# (check, build, a distlib verify) stops its compiler, leaves no dir under the absolute $TMPDIR and
# ends with a shell `$?` of 128+N — since 6.7.13 by dying of the signal after that cleanup (D39), as
# it did before the handler, so a cyrius parent reads a signal death; the in-flight names (what a
# SIGKILL still leaves) are ones check.sh's reaper removes (`_chk_cli_scratch`, read out of
# scripts/check.sh).
#
# UNDER `bash -eo pipefail` (GitHub's `run:` shell; CHANGELOG [6.7.16]). Every cleanup `kill` /
# `wait` of a process that may already be gone, and every `$(… | head -1)` that can run before its
# directory exists, carries `|| true`: under `-e` a failing one ended the gate with no verdict (a
# stand-in the CLI already stopped: ESRCH; a killed FIFO holder's `wait`: 143; `ls` of a dir not
# made yet: pipefail). gates_verdict_under_pipefail.sh runs this gate so; check.sh runs it under sh.
set -u
# The CLI's temp base, derived exactly as cbt/build.cyr::_cbt_tmpbase derives it (6.6.9 bite
# 9): an ABSOLUTE $TMPDIR with trailing slashes dropped, else /tmp. A fixed /tmp here would
# count nothing under a set TMPDIR and read GREEN over directories it never looked at.
case "${TMPDIR:-}" in /*) CTB=$(printf '%s' "$TMPDIR" | sed 's:/*$::'); [ -n "$CTB" ] || CTB=/ ;; *) CTB=/tmp ;; esac
export CTB
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

for b in "$ROOT/build/cyrius" "$CC"; do
    if [ ! -x "$b" ]; then
        echo "FAIL: cli-temp-dir-no-leak — $b not built"
        exit 1
    fi
done

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cli_temp_dir_no_leak: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# Hermetic toolchain — the compiler under test, not whatever is installed. The CLI runs from
# that home's bin/: it prefers the cycc BESIDE it (find_tools, cbt/core.cyr), so out of
# build/ it would compile with build/cycc whatever $CYCC says.
mkdir -p "$T/home/bin"
cp "$CC" "$T/home/bin/cycc"
cp "$ROOT/build/cyrius" "$T/home/bin/cyrius"
chmod +x "$T/home/bin/cycc" "$T/home/bin/cyrius"
CYRIUS="$T/home/bin/cyrius"
CYRIUS_HOME="$T/home"
export CYRIUS_HOME

# ── The fixture. Every source lives in `src/`, a SUBDIRECTORY, because that is what
# makes `compile()` materialise a preprocessed temp (`_source_incdir != 0` => the
# `#@incdir` marker has to be written) — with a flat source and no deps to prepend,
# `_materialize_source` returns its argument unchanged and `cyrius build` never asks for
# a temp directory at all. The sibling include makes that fact observable, and axis 1
# then measures it rather than assuming it.
mkdir -p "$T/proj/src" "$T/proj/build"
printf '[project]\nname = "tmpdirleak"\nversion = "0.0.1"\n'  > "$T/proj/cyrius.cyml"
printf 'fn helper_val(): i64 { return 0; }\n'                  > "$T/proj/src/helper.cyr"
printf 'include "helper.cyr"\nfn main(): i64 { return helper_val(); }\nvar r = main();\n' > "$T/proj/src/ok.cyr"
printf 'include "helper.cyr"\nfn main(): i64 { return helper_val(); }\nvar r = main();\n' > "$T/proj/src/ok.tcyr"
printf 'include "helper.cyr"\nfn main(): i64 { return @@@; }\n' > "$T/proj/src/bad.cyr"

# ── The counter. The temp dir is `/tmp/cyrius-<pid>` with up to 15 `-N` retries
# under the base below ($CTB — an absolute $TMPDIR since 6.6.9, else /tmp; cbt/build.cyr::_cbt_tmpdir), so it
# is addressed by the CLI's OWN pid. `run_cli` records that pid in a file and `exec`s,
# which keeps it. Counting by pid rather than by "directories that appeared" is what
# makes this safe to run beside another check.sh on the same box.
run_cli() { _pf=$1; shift; timeout 300 sh -c 'echo $$ > "$0"; exec "$@"' "$_pf" "$CYRIUS" "$@"; }
# dirs_for <pidfile> -> how many of that process's temp directories still exist
dirs_for() {
    _p=$(cat "$1" 2>/dev/null || true)
    [ -n "$_p" ] || { echo "no-pid"; return; }
    n=0
    for d in "$CTB/cyrius-$_p" "$CTB/cyrius-$_p"-*; do
        [ -d "$d" ] && n=$((n + 1))
    done
    echo "$n"
}
# Belt and braces: whatever this gate's own runs leave, it removes.
sweep_for() { _p=$(cat "$1" 2>/dev/null || true); [ -n "$_p" ] && rm -rf "$CTB/cyrius-$_p" "$CTB/cyrius-$_p"-* 2>/dev/null; return 0; }

# ── AXIS 0 — ⭐ ANTI-VACUOUS: the counting method can see a directory at all.
echo "axis 0 — ⭐ ANTI-VACUOUS: the counter sees a planted temp directory:"
echo "gateprobe-$$" > "$T/p0"
mkdir -p "$CTB/cyrius-gateprobe-$$"
check "a planted temp dir is counted" 1 "$(dirs_for "$T/p0")"
rmdir "$CTB/cyrius-gateprobe-$$" 2>/dev/null
check "…and 0 once it is gone" 0 "$(dirs_for "$T/p0")"

# ── AXIS 1 — ⭐ PREMISE: these verbs really do create a private temp directory.
# Occupy all 16 candidate names for the CLI's pid before it starts. A verb that calls
# `_cbt_tmpdir()` must then fail closed with its documented message; a verb that never
# calls it runs to completion and is reported as NOT temp-creating.
echo "axis 1 — ⭐ PREMISE: the verbs under test allocate a temp dir (16-candidate squeeze):"
occupy_run() {
    _pf=$1; _out=$2; shift 2
    timeout 300 sh -c '
        echo $$ > "$0"
        for s in "" -1 -2 -3 -4 -5 -6 -7 -8 -9 -10 -11 -12 -13 -14 -15; do
            mkdir -p "$CTB/cyrius-$$$s" || exit 90
        done
        shift
        exec "$@"' "$_pf" x "$@" > "$_out" 2>&1
}
creators=0
for v in "run src/ok.cyr" "lint src/ok.cyr" "test src/ok.tcyr" "build src/ok.cyr build/out.bin"; do
    vn=$(echo "$v" | cut -d' ' -f1)
    # shellcheck disable=SC2086
    ( cd "$T/proj" && occupy_run "$T/p1-$vn" "$T/o1-$vn" "$CYRIUS" $v ) || true
    if grep -q '16 candidates were taken' "$T/o1-$vn" 2>/dev/null; then
        echo "  ok: '$vn' allocates a private temp dir (fails closed when squeezed)"
        creators=$((creators + 1))
        echo "$vn" >> "$T/creators"
    else
        echo "  ok: '$vn' does NOT allocate a private temp dir (not counted)"
    fi
    sweep_for "$T/p1-$vn"
done
# Derived floor: the count comes from the squeeze above, the expectation from a
# DIFFERENT source — how many of these four verbs reach a `_cbt_tmpfile`/`_cbt_tmpexe`
# call in cbt/. All four do (`cmd_run`/`cmd_lint`/`cmd_test`/`compile`'s materialise),
# so anything less than 4 means the premise stopped holding and the deltas below stopped
# meaning anything.
check "all four probe verbs are temp-dir creators" 4 "$creators"

# ── AXIS 2 — the SUCCESS paths leave nothing behind.
echo "axis 2 — successful verbs leave no temp directory:"
for v in "run src/ok.cyr" "lint src/ok.cyr" "test src/ok.tcyr" "build src/ok.cyr build/out.bin" "fmt --check src/ok.cyr" "check src/ok.cyr" "version"; do
    vn=$(echo "$v" | tr ' /.-' '____')
    # shellcheck disable=SC2086
    ( cd "$T/proj" && run_cli "$T/p2-$vn" $v > "$T/o2-$vn" 2>&1 ) || true
    check "'$v' leaves 0 temp dirs" 0 "$(dirs_for "$T/p2-$vn")"
    sweep_for "$T/p2-$vn"
done

# ── AXIS 3 — the ERROR paths leave nothing behind either. This is the half the
# 6.5.19 sibling gate (build_temp_no_leak.sh) had to be written for: a cleanup that
# only runs on success is not a cleanup.
echo "axis 3 — error paths leave no temp directory:"
# ⚠ 6.6.10: this row used to check only that the output was non-empty — and `@@@` was
# silently dropped by the lexer (the dropped-at-sign lexer bug), so `build src/bad.cyr` printed `OK (4448 bytes)`
# at rc 0 and this "COMPILE ERROR" row passed on a SUCCESSFUL build. It now requires the
# build to FAIL, with the compiler's own diagnostic. CHANGELOG [6.6.10]
rc3a=0
( cd "$T/proj" && run_cli "$T/p3a" build src/bad.cyr build/out2.bin > "$T/o3a" 2>&1 ) || rc3a=$?
check "a COMPILE ERROR fails the build (rc != 0)" "yes" "$([ "$rc3a" != 0 ] && echo yes || echo no)"
check "…and is reported by the compiler" "yes" "$(grep -q 'unexpected character (0x40)' "$T/o3a" && echo yes || echo no)"
check "…and leaves 0 temp dirs" 0 "$(dirs_for "$T/p3a")"
sweep_for "$T/p3a"
( cd "$T/proj" && run_cli "$T/p3b" run src/missing_source.cyr > "$T/o3b" 2>&1 ) || true
check "a MISSING SOURCE leaves 0 temp dirs" 0 "$(dirs_for "$T/p3b")"
sweep_for "$T/p3b"
( cd "$T/proj" && run_cli "$T/p3c" build src/ok.cyr build/nope/deeper/out > "$T/o3c" 2>&1 ) || true
check "an UNWRITABLE OUTPUT leaves 0 temp dirs" 0 "$(dirs_for "$T/p3c")"
sweep_for "$T/p3c"
# 6.7.22: `cyrius lsp` returned on a refused install before it removed its build. The home's
# bin/cyrius-lsp is a directory here, so the copy onto it fails.
mkdir -p "$T/lspsrc/programs" "$T/lsphome/bin/cyrius-lsp"
printf '[package]\nname = "lspsrc"\nversion = "0.0.1"\n' > "$T/lspsrc/cyrius.cyml"
printf 'fn main(): i64 { return 0; }\nvar r = main();\n' > "$T/lspsrc/programs/cyrius-lsp.cyr"
rc3d=0
( cd "$T/lspsrc" && CYRIUS_HOME="$T/lsphome" && run_cli "$T/p3d" lsp > "$T/o3d" 2>&1 ) || rc3d=$?
check "a REFUSED lsp install fails, named (premise)" "1 yes" "$rc3d $(grep -q 'failed to install cyrius-lsp' "$T/o3d" && echo yes || echo no)"
check "a REFUSED lsp install leaves 0 temp dirs" 0 "$(dirs_for "$T/p3d")"
sweep_for "$T/p3d"

# ── AXIS 4 — ⭐ CONTRACT: rmdir, never a recursive sweep. A file planted in the LIVE
# temp directory must still be there afterwards, and the directory with it.
echo "axis 4 — ⭐ CONTRACT: a non-empty temp directory is NOT removed:"
printf 'include "helper.cyr"\nfn main(): i64 { var i = helper_val(); while (i < 600000000) { i = i + 1; } return 0; }\nvar r = main();\n' > "$T/proj/src/slow.cyr"
( cd "$T/proj" && run_cli "$T/p4" run src/slow.cyr > "$T/o4" 2>&1 ) &
bg=$!
planted=""
w=0
while [ "$w" -lt 600 ]; do
    p=$(cat "$T/p4" 2>/dev/null || true)
    if [ -n "$p" ]; then
        for d in "$CTB/cyrius-$p" "$CTB/cyrius-$p"-*; do
            if [ -d "$d" ]; then planted="$d"; break; fi
        done
    fi
    [ -n "$planted" ] && break
    w=$((w + 1))
    sleep 0.05
done
if [ -z "$planted" ]; then
    echo "  FAIL: axis 4 — the live temp directory never appeared (cannot pose the axis)"
    fails=$((fails + 1))
    wait "$bg" 2>/dev/null || true
else
    : > "$planted/gate_keepme"
    wait "$bg" 2>/dev/null || true
    check "the planted file survives" "yes" "$([ -f "$planted/gate_keepme" ] && echo yes || echo no)"
    check "…and so does its directory" "yes" "$([ -d "$planted" ] && echo yes || echo no)"
    rm -rf "$planted"
fi
sweep_for "$T/p4"

# ── AXIS 5 — ⭐ EVERY PARENT-SIDE EXIT IS ROUTED. Axes 2 and 3 can only watch the exits
# that EXIST today; this one is about the next one somebody writes. Every `sys_exit(` in
# cbt/ must be either inside a FORKED CHILD (a different process — the parent's temp dir
# is not its to remove) or inside `_cbt_tmpdir` / `_cbt_exit` themselves, or the kill
# handler's `_cbt_sig_exit` (6.7.12), which removes the dir itself — only in the process that
# created it, so a forked child's handler never removes its parent's. A new
# parent-side `sys_exit` anywhere else is a new leak, and it is invisible to a
# leave-nothing-behind delta because nothing drives that path yet.
#
# ⚠ THIS AXIS IS ALSO THE HONEST VERSION OF A CLAIM 6.6.6 OVERSTATED. `_cbt_exit`'s
# comment said it covered "the four parent-side sys_exit paths that can run after a temp
# directory exists"; three of those four are in `_try_redirect_to_pinned`, which main()
# calls BEFORE anything allocates a temp dir, and the fourth is reached from `cyrius
# deps`, which allocates none of its own. They are defensive, not load-bearing — so the
# thing worth gating is not those four sites but the RULE they follow.
echo "axis 5 — ⭐ every sys_exit() in cbt/ is child-side or routed through _cbt_exit:"
cat > "$T/exits.awk" <<'AWK'
# A `sys_exit` is CHILD-side when it sits inside an `if (<v> == 0) { ... }` whose <v> was
# assigned from `sys_fork()` earlier in the same fn — derived from the source, never a
# name list (the fork variable is `pid`, `pid2`, `gpid`, `cpid`, ... across cbt/). Since 6.7.13 a
# tracked fork is `_cbt_fork_tracked(fwd)` (cbt/sigclean.cyr), which answers as sys_fork() does.
/^fn [A-Za-z_]/ { fname = $2; sub(/\(.*/, "", fname); depth = 0; child = -1; delete forkv }
{
    line = $0
    gsub(/"[^"]*"/, "", line)
    if (line !~ /^[ \t]*#(ifdef|ifndef|endif|else|elif)/) { sub(/#.*/, "", line) }
    if (match(line, /var[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*(sys_fork\(\)|_cbt_fork_tracked\()/)) {
        v = substr(line, RSTART, RLENGTH)
        sub(/^var[ \t]+/, "", v); sub(/[ \t]*=.*/, "", v)
        forkv[v] = 1
    }
    ischild = 0
    if (match(line, /if[ \t]*\([ \t]*[A-Za-z_][A-Za-z0-9_]*[ \t]*==[ \t]*0[ \t]*\)/)) {
        w = substr(line, RSTART, RLENGTH)
        sub(/^if[ \t]*\([ \t]*/, "", w); sub(/[ \t]*==.*/, "", w)
        if (w in forkv) { ischild = 1 }
    }
    if (line ~ /sys_exit\(/) {
        st = "PARENT"
        if (child >= 0) { st = "child" }
        printf "%s:%d fn=%s %s\n", FILENAME, FNR, fname, st
    }
    nop = gsub(/\{/, "{", line)
    ncl = gsub(/\}/, "}", line)
    if (ischild == 1 && child < 0) { child = depth }
    depth = depth + nop - ncl
    if (child >= 0 && depth <= child) { child = -1 }
}
AWK
awk -f "$T/exits.awk" $(find cbt -name '*.cyr' | LC_ALL=C sort) > "$T/exits"
NEX=$(grep -c 'fn=' "$T/exits" || true)
NCH=$(grep -c ' child$' "$T/exits" || true)
check "the scan found cbt/'s sys_exit sites (floor 26, found $NEX)" yes \
    "$([ "$NEX" -ge 26 ] && echo yes || echo no)"
check "  …most of them child-side (floor 21, found $NCH)" yes \
    "$([ "$NCH" -ge 21 ] && echo yes || echo no)"
grep ' PARENT$' "$T/exits" | grep -Ev 'fn=(_cbt_tmpdir|_cbt_exit|_cbt_sig_exit) ' > "$T/stray" || true
if [ -s "$T/stray" ]; then
    echo "  parent-side sys_exit() outside _cbt_tmpdir/_cbt_exit/_cbt_sig_exit — each one leaks the temp dir:"
    sed 's/^/    /' "$T/stray"
fi
check "no parent-side sys_exit bypasses _cbt_exit" 0 "$(wc -l < "$T/stray" | tr -d ' ')"
# The detector's own control: three shapes in one file, one of each verdict.
mkdir -p "$T/ax5"
cat > "$T/ax5/probe.cyr" <<'EOF'
fn forked(): i64 {
    var gpid = sys_fork();
    if (gpid == 0) {
        if (1 == 0) { sys_exit(126); }
        sys_exit(127);
    }
    return 0;
}
fn after_the_child(): i64 {
    var pid = sys_fork();
    if (pid == 0) {
        sys_exit(127);
    }
    sys_exit(1);
    return 0;
}
fn no_fork_at_all(): i64 {
    sys_exit(3);
    return 0;
}
fn tracked_fork(): i64 {
    var tpid = _cbt_fork_tracked(0);
    if (tpid == 0) {
        sys_exit(127);
    }
    return 0;
}
EOF
awk -f "$T/exits.awk" "$T/ax5/probe.cyr" > "$T/ax5/out"
check "  ⭐ ANTI-VACUOUS: a child-side exit is cleared (a _cbt_fork_tracked child too, 6.7.13)" 4 "$(grep -c ' child$' "$T/ax5/out" || true)"
check "  ⭐ ANTI-VACUOUS: an exit AFTER the child block is flagged" 1 \
    "$(grep -c 'fn=after_the_child PARENT' "$T/ax5/out" || true)"
check "  ⭐ ANTI-VACUOUS: a fork-free exit is flagged" 1 \
    "$(grep -c 'fn=no_fork_at_all PARENT' "$T/ax5/out" || true)"

# ── AXIS 6 — THE GIT QUERIES (6.7.10). `_dep_wt_run` (cbt/deps/local.cyr) captured git's stderr in
# `<tmp>/wt_err` and kept it for the process's life, so the rmdir at exit failed and every local-mode
# resolve (the checkout's state line, `check-ignore`) and `cyrius update`'s newer-tags listing left its
# temp dir behind holding it — 17 of them after one check.sh run. Anti-vacuous: each row must show it
# ran the git query — the `local:` line naming the checkout's state; `update` naming the newest tag,
# then quoting git's own error once the origin is gone (the quote now comes from `_dep_wt_why`).
echo "axis 6 — the git queries (a --local build, update) leave no temp directory:"
if ! command -v git > /dev/null 2>&1; then
    echo "  SKIP (named): axis 6 — git is not installed; the git-query rows did not run"
else
    G6="$T/g6"
    mkdir -p "$G6/o/sib/dist" "$G6/ws"
    # a versioned throwaway home: `cyrius update` finds its stdlib only at versions/<v>/lib
    V6=$(tr -d '[:space:]' < "$ROOT/VERSION")
    H6="$G6/home"
    mkdir -p "$H6/versions/$V6/bin" "$H6/deps" && cp "$CC" "$H6/versions/$V6/bin/cycc" \
        && cp -r "$ROOT/lib" "$H6/versions/$V6/lib" && printf '%s\n' "$V6" > "$H6/current"
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$G6/gitconfig" GIT_ALLOW_PROTOCOL=file
    printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$G6/gitconfig"
    printf 'fn sib_v(): i64 { return 1; }\n' > "$G6/o/sib/dist/sib.cyr"
    ( cd "$G6/o/sib" && git init -q . && git add -A && git commit -qm v1 && git tag v1.0.0 ) > /dev/null 2>&1
    git clone -q "$G6/o/sib" "$G6/ws/sib" > /dev/null 2>&1
    printf 'fn sib_v(): i64 { return 2; }\n' > "$G6/ws/sib/dist/sib.cyr"
    P6="$G6/ws/app"
    mkdir -p "$P6/src"
    printf '[package]\nname = "app"\nversion = "0.1.0"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/app"\n\n[deps]\nstdlib = ["syscalls"]\n\n[deps.sib]\ngit = "file://%s/o/sib"\ntag = "v1.0.0"\npath = "../sib"\nmodules = ["dist/sib.cyr"]\n' "$G6" > "$P6/cyrius.cyml"
    printf 'build/\n' > "$P6/.gitignore"
    printf 'fn main(): i64 { return sib_v(); }\nvar r = main();\nsyscall(SYS_EXIT, r);\n' > "$P6/src/main.cyr"
    ( cd "$P6" && export HOME="$G6/nohome" CYRIUS_HOME="$H6" CYRIUS_RESOLVED=1 && run_cli "$T/p6a" build --local > "$T/o6a" 2>&1 ) || true
    check "a --local build ran its git queries (the checkout's state line)" yes \
        "$(grep -q '^local: sib <- ../sib @[0-9a-f]*, at v1.0.0, dirty' "$T/o6a" && echo yes || echo no)"
    check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p6a")"
    sweep_for "$T/p6a"
    ( cd "$P6" && export HOME="$G6/nohome" CYRIUS_HOME="$H6" CYRIUS_RESOLVED=1 && run_cli "$T/p6b" update > "$T/o6b" 2>&1 ) || true
    check "update listed the origin's tags through git" yes \
        "$(grep -q 'sib: v1.0.0 pinned; it is the newest version tag' "$T/o6b" && echo yes || echo no)"
    check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p6b")"
    sweep_for "$T/p6b"
    mv "$G6/o/sib" "$G6/o/gone"
    ( cd "$P6" && export HOME="$G6/nohome" CYRIUS_HOME="$H6" CYRIUS_RESOLVED=1 && run_cli "$T/p6c" update > "$T/o6c" 2>&1 ) || true
    check "update on a gone origin quotes git's own error" yes \
        "$(grep -q "sib: v1.0.0 pinned; the remote's tags could not be listed (fatal: " "$T/o6c" && echo yes || echo no)"
    check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p6c")"
    sweep_for "$T/p6c"
fi

# ── AXIS 7 — COMPILE FAILURES leave no scratch (6.7.11), and a caught KILL leaves no dir (6.7.12).
# A dead pid's dir is removed by check.sh only when every entry is compile scratch (the reaper,
# scripts/check.sh `_chk_cli_scratch`, user decision 2026-10-13). So: every way a compile FAILS
# with the CLI still alive unlinks its `cpp_<pid>`, `cc_err` and `<out>.tmp.<pid>` (the dir is then
# empty and goes at exit); a CLI stopped by SIGTERM / SIGINT / SIGHUP mid-compile unlinks them in
# its handler and removes the dir; and what a SIGKILL leaves is exactly names the reaper's
# vocabulary accepts, under an ABSOLUTE $TMPDIR (trailing slash dropped), never /tmp.
echo "axis 7 — compile failures leave no scratch; a SIGTERM / SIGINT / SIGHUP mid-compile leaves no dir under \$TMPDIR:"
printf 'include "helper.cyr"\nfn main(): i64 { return nope_undefined_fn(); }\nvar r = main();\n' > "$T/proj/src/undef.cyr"
mkdir -p "$T/proj/outdir"
rc7=0; ( cd "$T/proj" && run_cli "$T/p7a" check src/bad.cyr > "$T/o7a" 2>&1 ) || rc7=$?
check "check on a compile error fails" yes "$([ "$rc7" != 0 ] && echo yes || echo no)"
check "  …and leaves 0 temp dirs (no cpp_ / cc_err / check_<pid>.tmp)" 0 "$(dirs_for "$T/p7a")"
sweep_for "$T/p7a"
rc7=0; ( cd "$T/proj" && run_cli "$T/p7b" check src/undef.cyr > "$T/o7b" 2>&1 ) || rc7=$?
check "check on an undefined fn fails, naming it" yes "$([ "$rc7" != 0 ] && grep -q nope_undefined_fn "$T/o7b" && echo yes || echo no)"
check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p7b")"
sweep_for "$T/p7b"
rc7=0; ( cd "$T/proj" && run_cli "$T/p7c" build src/ok.cyr outdir > "$T/o7c" 2>&1 ) || rc7=$?
check "build onto an existing DIRECTORY fails (the rename)" yes "$([ "$rc7" != 0 ] && echo yes || echo no)"
check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p7c")"
check "  …and no outdir.tmp.<pid> beside it" 0 "$(ls -d "$T/proj"/outdir.tmp.* 2>/dev/null | wc -l | tr -d ' ')"
sweep_for "$T/p7c"
# A distlib verify that REFUSES mid-round (two stdlib leaves declare the name every target
# lacks): its six per-target children wrote dlverifyerr<t> / dlverifyout<t> and cpp_<child pid>.
D7="$T/d7"
mkdir -p "$D7/bin" "$D7/home/versions/$(tr -d '[:space:]' < "$ROOT/VERSION")" "$D7/p/src"
V7=$(tr -d '[:space:]' < "$ROOT/VERSION")
cp "$CYRIUS" "$D7/bin/cyrius" && cp "$CC" "$D7/bin/cycc" && chmod +x "$D7/bin/cyrius" "$D7/bin/cycc"
if ( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$D7/bin/cycc_aarch64" 2>/dev/null ) && chmod +x "$D7/bin/cycc_aarch64"; then
    cp -R "$ROOT/lib" "$D7/home/versions/$V7/lib"
    printf 'fn d7tie(): i64 { return 1; }\n' > "$D7/home/versions/$V7/lib/d7_one.cyr"
    printf 'fn d7tie(): i64 { return 2; }\n' > "$D7/home/versions/$V7/lib/d7_two.cyr"
    printf '[package]\nname = "d7"\nversion = "0.1.0"\ncyrius = "%s"\n\n[lib]\nmodules = ["src/lib.cyr"]\n' "$V7" > "$D7/p/cyrius.cyml"
    printf 'fn d7_a(): i64 { return d7tie(); }\n' > "$D7/p/src/lib.cyr"
    rc7=0; ( cd "$D7/p" && CYRIUS_HOME="$D7/home" CYRIUS_RESOLVED=1 timeout 300 sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7e" "$D7/bin/cyrius" distlib > "$T/o7e" 2>&1 ) || rc7=$?
    check "a distlib verify refused mid-round (a tie) fails" yes "$([ "$rc7" != 0 ] && grep -q "more than one stdlib leaf could own it" "$T/o7e" && echo yes || echo no)"
    check "  …and leaves 0 temp dirs (no dlverify* / cpp_)" 0 "$(dirs_for "$T/p7e")"
    check "  …and no dist/.dlverify-<pid> mirror" 0 "$(ls -d "$D7/p/dist"/.dlverify-* 2>/dev/null | wc -l | tr -d ' ')"
    sweep_for "$T/p7e"
else
    # 6.7.21 (test-suite pass B): the tree's compiler failing to build cycc_aarch64 is a FAIL; it was a
    # named SKIP that did not even count. CHANGELOG [6.7.21]
    echo "  FAIL: axis 7 distlib row — the tree's cycc did not build cycc_aarch64 from src/main_aarch64.cyr"
    fails=$((fails + 1))
fi
# Stand-in compilers beside a private copy of the CLI (the CLI runs the cycc beside it).
mkdir -p "$T/k1" "$T/k2"
cp "$CYRIUS" "$T/k1/cyrius" && cp "$CYRIUS" "$T/k2/cyrius" && chmod +x "$T/k1/cyrius" "$T/k2/cyrius"
printf '#!/bin/sh\ncat > /dev/null\necho partial\nkill -9 $$\n' > "$T/k1/cycc"
printf '#!/bin/sh\necho $$ > "%s/k2.cc"\ncat > /dev/null\necho partial\nexec sleep 60\n' "$T" > "$T/k2/cycc"
chmod +x "$T/k1/cycc" "$T/k2/cycc"
rc7=0; ( cd "$T/proj" && timeout 120 sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7d" "$T/k1/cyrius" check src/ok.cyr > "$T/o7d" 2>&1 ) || rc7=$?
check "the COMPILER killed by a signal fails the check" yes "$([ "$rc7" != 0 ] && echo yes || echo no)"
check "  …and leaves 0 temp dirs" 0 "$(dirs_for "$T/p7d")"
sweep_for "$T/p7d"
# ── The KILL shape (6.7.12). A CLI stopped by SIGTERM / SIGINT / SIGHUP while its compiler runs
# stops that compiler, unlinks the compile's in-flight names (`cpp_<pid>`, `cc_err`, the check's
# `check_<pid>[.tmp.<pid>]`, build's `<out>.tmp.<pid>` beside the output), removes its private dir
# and ends 128+N in the shell's `$?` (cbt/sigclean.cyr `_cbt_sig_fire`; since 6.7.13 a death by the
# signal itself after the cleanup, D39). Until 6.7.12 no handler existed: the dir kept
# all three names until check.sh's reaper found the dead pid. SIGKILL cannot be caught, so the
# in-flight names must still be ones the reaper removes. Every run sits under an ABSOLUTE
# $TMPDIR with a trailing slash (`_cbt_tmpbase`), never /tmp. The k2 stand-in records its pid
# and sleeps, so the compile is still running when the signal lands.
TB="$T/tbase"
mkdir -p "$TB"
# A `&` job starts with SIGINT IGNORED, and the CLI keeps an ignore it inherits (nohup's
# contract), so the INT runs put INT back to default with env(1) — Ctrl-C at a terminal reaches
# a foreground CLI that has it at default. Named SKIP (exit 77) where env has no such flag.
K7_INT=yes
env --default-signal=INT true > /dev/null 2>&1 || K7_INT=no
K7_SKIPS=0
# SIGHUP likewise (6.7.14): a gate started with HUP ignored (`nohup sh scripts/check.sh`) hands that
# ignore to every child, the CLI keeps it (the nohup row below), and the HUP rows' kill never
# reached a handler — the CLI compiled on and exited 0, three rows RED with no defect behind them.
# A POSIX sh cannot reset an ignore it inherited at entry, so the HUP rows then run the CLI through
# k7hup, a launcher compiled here with the tree's cycc: it puts SIGHUP back to SIG_DFL and execs its
# arguments (same pid, the environment kept). The disposition is SigIgn bit 0 of /proc/self/status
# (an unreadable one takes the launcher, a no-op at SIG_DFL); a launcher that does not build is a
# FAIL (6.7.21), and the HUP rows that needed it are named as not run. Its own rows below run on
# every invocation, nohup or not.
# (issues/archived/2026-10-15-cli-temp-dir-gate-sighup-rows-red-under-nohup.md)
K7_HUPIGN=$(sed -n 's/^SigIgn:[[:space:]]*//p' /proc/self/status 2>/dev/null || true)
case "$K7_HUPIGN" in
    "") K7_HUP=unknown ;;
    *[13579bdfBDF]) K7_HUP=ignored ;;
    *) K7_HUP=default ;;
esac
cat > "$T/k7hup.cyr" <<'K7HUP'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
# A whole /proc file into a fresh NUL-terminated buffer (into `out`); its length, or -1.
fn k7_slurp(path, out): i64 {
    var fd = sys_open(path, 0, 0);
    if (fd < 0) { return 0 - 1; }
    var cap = 1048576;
    var buf = alloc(cap);
    if (buf == 0) { sys_close(fd); return 0 - 1; }
    var n = 0;
    var r = 1;
    while (r > 0 && n < cap - 1) {
        r = sys_read(fd, buf + n, cap - 1 - n);
        if (r > 0) { n = n + r; }
    }
    sys_close(fd);
    if (r < 0) { return 0 - 1; }
    store8(buf + n, 0);
    store64(out, buf);
    return n;
}
# A NUL-joined block as a NULL-terminated pointer array.
fn k7_split(buf, n): i64 {
    var c = 0;
    var i = 0;
    while (i < n) { if (load8(buf + i) == 0) { c = c + 1; } i = i + 1; }
    var a = alloc((c + 1) * 8);
    if (a == 0) { return 0; }
    var k = 0;
    var s = 0;
    i = 0;
    while (i < n) {
        if (load8(buf + i) == 0) { store64(a + k * 8, buf + s); k = k + 1; s = i + 1; }
        i = i + 1;
    }
    store64(a + k * 8, 0);
    return a;
}
fn k7_launch(): i64 {
    alloc_init();
    var cb = 0;
    var eb = 0;
    var cn = k7_slurp("/proc/self/cmdline", &cb);
    if (cn <= 0) { return 126; }
    var en = k7_slurp("/proc/self/environ", &eb);
    if (en < 0) { return 126; }
    var av = k7_split(cb, cn);
    var ev = k7_split(eb, en);
    if (av == 0 || ev == 0) { return 126; }
    if (load64(av + 8) == 0) { return 126; }
    if (signal_default(1) != 0) { return 126; }
    sys_execve(load64(av + 8), av + 8, ev);
    return 127;
}
var r = k7_launch();
syscall(SYS_EXIT, r);
K7HUP
K7_HUPL=""
if ( cd "$ROOT" && "$CC" < "$T/k7hup.cyr" > "$T/k7hup" 2> "$T/k7hup.err" ) && chmod +x "$T/k7hup"; then
    # ⭐ PREMISE: an ignore set before an exec survives it (what nohup hands the gate's children) —
    # a shell that SIGHUPs itself lives on. ⭐ The launcher resets it: the same shell under k7hup dies.
    k7r=0; { ( trap '' HUP; /bin/sh -c 'kill -HUP $$; exit 0' ); } 2>/dev/null || k7r=$?
    check "SIGHUP ignored before an exec stays ignored after it: sh -c 'kill -HUP \$\$' lives (rc 0, the inherited ignore)" 0 "$k7r"
    k7r=0; { ( trap '' HUP; "$T/k7hup" /bin/sh -c 'kill -HUP $$; exit 0' ); } 2>/dev/null || k7r=$?
    check "  …and under the HUP launcher the same shell dies of the signal (rc 129: SIGHUP back at SIG_DFL)" 129 "$k7r"
    [ "$K7_HUP" = default ] || K7_HUPL="$T/k7hup"
else
    # 6.7.21 (test-suite pass B): the tree's compiler failing to build the launcher is a FAIL, not a SKIP.
    echo "  FAIL: axis 7 HUP launcher rows — k7hup did not build with the tree's cycc:"
    sed 's/^/    /' "$T/k7hup.err" | head -5
    fails=$((fails + 1))
fi
echo "  (SIGHUP in this shell: $K7_HUP${K7_HUPL:+ — the HUP rows run the CLI through k7hup})"
# kill_run <tag> <SIG> <verb> [args...] — run the k2 CLI in the background, wait for its compiler,
# record the live dir's names in $T/k7-<tag>.live (and plant $T/k7-<tag>.plant's name in it when
# that file exists), deliver SIG to the CLI, wait. Leaves the CLI's pid in $T/p7-<tag>, its exit
# status in $T/k7-<tag>.rc, and "gone" / "running" for the compiler in $T/k7-<tag>.cc.
kill_run() {
    _kt=$1; _ks=$2; shift 2
    rm -f "$T/k2.cc" "$T/p7-$_kt" "$T/k7-$_kt.rc" "$T/k7-$_kt.live" "$T/k7-$_kt.cc"
    _ke=""
    [ "$_ks" = INT ] && _ke="env --default-signal=INT"
    [ "$_ks" = HUP ] && _ke="$K7_HUPL"
    # (the subshell outlives the CLI it runs, so a signal death is reported to its /dev/null)
    # shellcheck disable=SC2086
    ( _kr=0; cd "$T/proj" && TMPDIR="$TB/" sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-$_kt" $_ke "$T/k2/cyrius" "$@" > "$T/o7-$_kt" 2>&1 || _kr=$?
      echo "$_kr" > "$T/k7-$_kt.rc" ) 2>/dev/null &
    _kb=$!
    _kw=0
    while [ ! -s "$T/k2.cc" ] && [ "$_kw" -lt 600 ]; do sleep 0.05; _kw=$((_kw + 1)); done
    _kp=$(cat "$T/p7-$_kt" 2>/dev/null || true)
    _kd=""
    for _d in "$TB/cyrius-$_kp" "$TB/cyrius-$_kp"-*; do [ -d "$_d" ] && _kd="$_d"; done
    [ -n "$_kd" ] && ls -A "$_kd" > "$T/k7-$_kt.live"
    [ -n "$_kd" ] && [ -f "$T/k7-$_kt.plant" ] && : > "$_kd/gate_keepme"
    [ -n "$_kp" ] && kill "-$_ks" "$_kp" 2>/dev/null || true
    { wait "$_kb"; } 2>/dev/null || true
    _kc=$(cat "$T/k2.cc" 2>/dev/null || true)
    if [ -n "$_kc" ] && kill -0 "$_kc" 2>/dev/null; then
        echo running > "$T/k7-$_kt.cc"; kill -KILL "$_kc" 2>/dev/null || true
    else
        echo gone > "$T/k7-$_kt.cc"
    fi
}
# the dirs of tag's pid under $TB / under /tmp
k7_dirs() { _p=$(cat "$T/p7-$1" 2>/dev/null || echo none); n=0; for d in "$2/cyrius-$_p" "$2/cyrius-$_p"-*; do [ -d "$d" ] && n=$((n + 1)); done; echo "$n"; }
# the reaper's own matcher, read out of scripts/check.sh (never a copy of it)
sed -n '/^_CHK_CLI_SCRATCH=/,/^_chk_reap_scratch_dir() {/p' "$ROOT/scripts/check.sh" | sed '$d' > "$T/scratch.sh"
# shellcheck disable=SC1090
. "$T/scratch.sh"
for k7v in check build; do
    for k7s in TERM INT HUP; do
        case $k7s in TERM) k7n=15 ;; INT) k7n=2 ;; HUP) k7n=1 ;; esac
        if [ "$k7s" = INT ] && [ "$K7_INT" = no ]; then
            echo "  SKIP (named): axis 7 $k7v SIGINT row — env(1) has no --default-signal on this host"
            K7_SKIPS=$((K7_SKIPS + 1)); continue
        fi
        if [ "$k7s" = HUP ] && [ "$K7_HUP" != default ] && [ -z "$K7_HUPL" ]; then
            # Reached only when k7hup did not build: that is the HUP launcher's FAIL above, so this
            # row is not run, and never a SKIP (6.7.21, test-suite pass B). CHANGELOG [6.7.21]
            echo "  not run: axis 7 $k7v SIGHUP row — SIGHUP is ignored in this shell (nohup?) or unreadable ($K7_HUP), and k7hup did not build (its FAIL is above)"
            continue
        fi
        k7t="$k7v$k7s"
        if [ "$k7v" = check ]; then kill_run "$k7t" "$k7s" check src/ok.cyr
        else rm -f "$T/proj/build/k7out"*; kill_run "$k7t" "$k7s" build src/ok.cyr build/k7out; fi
        nlive=$(wc -l < "$T/k7-$k7t.live" 2>/dev/null | tr -d ' ')
        check "$k7v SIG$k7s mid-compile — the live dir is under the absolute \$TMPDIR, holding the compile's names (anti-vacuous: ${nlive:-0})" yes \
            "$([ "${nlive:-0}" -ge 2 ] && echo yes || echo no)"
        nbad=0; bad=""
        while IFS= read -r f; do
            _chk_cli_scratch "$f" || { nbad=$((nbad + 1)); bad="$bad $f"; }
        done < "$T/k7-$k7t.live"
        check "  …each one a name check.sh's reaper removes (what a SIGKILL leaves:$(tr '\n' ' ' < "$T/k7-$k7t.live" | sed 's/ $//; s/^/ /'))" 0 "$nbad"
        check "  …the shell reads \$? = 128+$k7n" "$((128 + k7n))" "$(cat "$T/k7-$k7t.rc" 2>/dev/null || echo none)"
        check "  …its private dir is gone" 0 "$(k7_dirs "$k7t" "$TB")"
        check "  …nothing of that pid under /tmp" 0 "$(k7_dirs "$k7t" /tmp)"
        check "  …the compiler it was running is stopped" gone "$(cat "$T/k7-$k7t.cc")"
        if [ "$k7v" = build ]; then
            check "  …and no k7out.tmp.<pid> beside the output" 0 "$(ls "$T/proj/build" | grep -c '^k7out' || true)"
        fi
        for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    done
done
# 6.7.13 (D39 — the user, 2026-10-15): after its cleanup the CLI dies by the signal, as it did
# before the 6.7.12 handler (which exited 128+N). A shell's `$?` reads 128+N either way (the rows
# above); a cyrius parent reading the wait status through lib/process.cyr's exec_capture_status
# tells them apart: st[1] = 1 on a signal death (st[0] = 128+N), 0 on an exit. The parent runs
# `/bin/sh k7.sh`, a script ending `exec cyrius check` (exec_capture_status passes an empty
# environment, so the script exports what kill_run's runs inherit), so its child IS the CLI. The
# script is written through a heredoc: check_sh_targeted_path_cleans_up.sh's census skips heredoc
# bodies, and a one-line `… && exec` string in this trap-installing gate reads as a top-level exec.
cat > "$T/k7.sh" <<K7
cd '$T/proj' && echo \$\$ > '$T/p7-par' && export TMPDIR='$TB/' CYRIUS_HOME='$CYRIUS_HOME' HOME='${HOME:-/nonexistent}' PATH='$PATH' && exec '$T/k2/cyrius' check src/ok.cyr
K7
{
    printf '%s\n' 'include "lib/syscalls.cyr"' 'include "lib/alloc.cyr"' 'include "lib/string.cyr"' 'include "lib/vec.cyr"' \
        'include "lib/fmt.cyr"' 'include "lib/process.cyr"' 'fn main(): i64 {' '    alloc_init();' '    var args = vec_new();' \
        '    vec_push(args, "/bin/sh");'
    printf '    vec_push(args, "%s");\n' "$T/k7.sh"
    printf '%s\n' '    var buf = alloc(4096);' '    var st: i64[2];' '    exec_capture_status(args, buf, 4096, &st);' \
        '    var o[48];' '    var n = fmt_int_buf(load64(&st), &o);' '    store8(&o + n, 32);' \
        '    n = n + 1 + fmt_int_buf(load64(&st + 8), &o + n + 1);' '    store8(&o + n, 10);' '    sys_write(1, &o, n + 1);' \
        '    return 0;' '}' 'var r = main();' 'syscall(60, r);'
} > "$T/sigpar.cyr"
rm -f "$T/k2.cc" "$T/p7-par" "$T/k7-par.st"
if ( cd "$ROOT" && "$CC" < "$T/sigpar.cyr" > "$T/sigpar" 2> "$T/sigpar.err" ) && chmod +x "$T/sigpar"; then
    "$T/sigpar" > "$T/k7-par.st" 2> /dev/null &
    k7b=$!
    w=0
    while [ ! -s "$T/k2.cc" ] && [ "$w" -lt 600 ]; do sleep 0.05; w=$((w + 1)); done
    k7p=$(cat "$T/p7-par" 2>/dev/null || true)
    k7m=0
    for _d in "$TB/cyrius-$k7p" "$TB/cyrius-$k7p"-*; do [ -n "$k7p" ] && [ -d "$_d" ] && k7m=$(ls -A "$_d" | wc -l | tr -d ' '); done
    [ -n "$k7p" ] && kill -TERM "$k7p" 2>/dev/null || true
    { wait "$k7b"; } 2>/dev/null || true
    check "check SIGTERM under a cyrius parent — the CLI was mid-compile (anti-vacuous: $k7m names in its dir)" yes \
        "$([ -n "$k7p" ] && [ "$k7m" -ge 1 ] && echo yes || echo no)"
    check "  …exec_capture_status reads a signal death: st[0] 143, st[1] 1 (6.7.12: 143 0, an exit)" "143 1" "$(cat "$T/k7-par.st" 2>/dev/null || echo none)"
    check "  …after the cleanup: its private dir is gone" 0 "$(k7_dirs par "$TB")"
    k7c=$(cat "$T/k2.cc" 2>/dev/null || true)
    check "  …and the compiler it was running is stopped" no "$([ -n "$k7c" ] && kill -0 "$k7c" 2>/dev/null && echo yes || echo no)"
    [ -n "$k7c" ] && kill -KILL "$k7c" 2>/dev/null || true
else
    check "the cyrius parent (exec_capture_status) compiles" 0 1; sed 's/^/    /' "$T/sigpar.err" | head -5
fi
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# `cyrius capacity` forks its own compiler (CYRIUS_STATS=1, stderr into `cap_err`) outside
# compile(): until 6.7.13 neither was tracked, so a SIGTERM left `cap_err` (and the dir) behind and
# the compiler running (issues/archived/2026-10-15-capacity-killed-leaves-cap-err-and-its-compiler-running.md).
kill_run cap TERM capacity src/ok.cyr
check "capacity SIGTERM mid-compile — the live dir holds cap_err and the materialized source (anti-vacuous)" yes \
    "$(grep -qx cap_err "$T/k7-cap.live" 2>/dev/null && grep -q '^cpp_' "$T/k7-cap.live" && echo yes || echo no)"
check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-cap.rc" 2>/dev/null || echo none)"
check "  …its private dir is gone (no cap_err left)" 0 "$(k7_dirs cap "$TB")"
check "  …the compiler it was running is stopped" gone "$(cat "$T/k7-cap.cc")"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# A local-mode resolve's git queries (`_dep_wt_run`, cbt/deps/local.cyr) capture git's stderr in `wt_err`,
# which the child creates: a SIGTERM while git runs left it (and the dir) and git running until
# 6.7.13. A stand-in `git` first on PATH (`_dep_wt_run` execs `env … git`) records its pid and
# sleeps on `check-ignore` (no stdout capture: wt_err is the query's only scratch); every other
# query runs the real git. Runs on axis 6's fixture; named SKIP without git.
if [ -n "${P6:-}" ] && [ -d "$P6" ] && command -v git > /dev/null 2>&1; then
    G7GIT=$(command -v git)
    mkdir -p "$T/g7bin"
    # g7_run <tag> <git subcommand to sleep on> <verb...>: the verb in the background, stopped by
    # SIGTERM once the stand-in sleeps; leaves the live names in $T/k7-<tag>.live, the exit status
    # in $T/k7-<tag>.rc and "gone" / "running" for the stand-in git in $T/k7-<tag>.cc.
    g7_run() {
        _gt=$1; _gs=$2; shift 2
        printf '#!/bin/sh\nfor a in "$@"; do\n  if [ "$a" = "%s" ]; then\n    echo $$ > "%s/g7.cc"\n    exec sleep 60\n  fi\ndone\nexec "%s" "$@"\n' "$_gs" "$T" "$G7GIT" > "$T/g7bin/git"
        chmod +x "$T/g7bin/git"
        rm -f "$T/g7.cc" "$T/p7-$_gt" "$T/k7-$_gt.rc" "$T/k7-$_gt.live" "$T/k7-$_gt.cc"
        ( _kr=0; cd "$P6" && HOME="$G6/nohome" CYRIUS_HOME="$H6" CYRIUS_RESOLVED=1 PATH="$T/g7bin:$PATH" TMPDIR="$TB/" \
            sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-$_gt" "$CYRIUS" "$@" > "$T/o7-$_gt" 2>&1 || _kr=$?
          echo "$_kr" > "$T/k7-$_gt.rc" ) 2>/dev/null &
        _gb=$!
        _gw=0
        while [ ! -s "$T/g7.cc" ] && [ "$_gw" -lt 600 ]; do sleep 0.05; _gw=$((_gw + 1)); done
        _gp=$(cat "$T/p7-$_gt" 2>/dev/null || true)
        ls -A "$TB/cyrius-$_gp" > "$T/k7-$_gt.live" 2>/dev/null || : > "$T/k7-$_gt.live"
        [ -n "$_gp" ] && kill -TERM "$_gp" 2>/dev/null || true
        { wait "$_gb"; } 2>/dev/null || true
        _gc=$(cat "$T/g7.cc" 2>/dev/null || true)
        if [ -n "$_gc" ] && kill -0 "$_gc" 2>/dev/null; then
            echo running > "$T/k7-$_gt.cc"; kill -KILL "$_gc" 2>/dev/null || true
        else
            echo gone > "$T/k7-$_gt.cc"
        fi
    }
    g7_run gci check-ignore build --local
    check "a --local build SIGTERM'd in its check-ignore query — git's stderr capture is in flight (anti-vacuous)" yes \
        "$(grep -qx wt_err "$T/k7-gci.live" 2>/dev/null && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-gci.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no wt_err left)" 0 "$(k7_dirs gci "$TB")"
    check "  …the git it was running is stopped" gone "$(cat "$T/k7-gci.cc")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    # A query with a stdout capture: the parent creates it (`wt_out` for the checkout's state line,
    # `ls_remote` for update's tag listing) and the caller unlinks it once read — a SIGTERM while
    # git ran left it, and the dir, until 6.7.13.
    g7_run grp rev-parse build --local
    check "a --local build SIGTERM'd in its rev-parse query — the stdout capture is in flight (anti-vacuous)" yes \
        "$(grep -qx wt_out "$T/k7-grp.live" 2>/dev/null && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-grp.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no wt_out / wt_err left)" 0 "$(k7_dirs grp "$TB")"
    check "  …the git it was running is stopped" gone "$(cat "$T/k7-grp.cc")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    g7_run gls ls-remote update
    check "update SIGTERM'd in its ls-remote query — the tag listing's capture is in flight (anti-vacuous)" yes \
        "$(grep -qx ls_remote "$T/k7-gls.live" 2>/dev/null && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-gls.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no ls_remote / wt_err left)" 0 "$(k7_dirs gls "$TB")"
    check "  …the git it was running is stopped" gone "$(cat "$T/k7-gls.cc")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
else
    echo "  SKIP (named): axis 7 --local git kill row — git is not installed (axis 6's fixture did not run)"
    K7_SKIPS=$((K7_SKIPS + 1))
fi
# A resolve's own git children (6.7.14): `_git_run` (cbt/deps/git_cache.cyr — the cached checkout's verify:
# rev-parse, config, fsck, read-tree, …) and the clone fork. Until 6.7.14 neither git nor its
# captures (`git_err`, `git_rev_out`, `dep_verify_out`) were tracked: a SIGTERM'd `cyrius deps` left
# the captures (and the dir) and git running, and a clone went on to create the dep cache after
# the CLI died. git is now a child the handler sends the signal, so git runs its own cleanup — a
# clone removes its partial directory — and gives a grace to exit on it (fwd 2, 6.7.15): one still
# running after `_cbt_sig_grace_ms` (2 s) is SIGKILLed, where 6.7.14 (fwd 1) waited for as long as
# a git that ignores the signal ran. The stand-in `git` first on PATH records its pid, sleeps on
# one subcommand ($G8_SUB) and records the signal it gets: TERM when forwarded, nothing when
# SIGKILLed; with $G8_IGN set it ignores SIGTERM. Every other call runs the real git and records
# its pid in g8.pt.
# (issues/archived/2026-10-15-git-run-and-clone-children-untracked-by-the-kill-handler.md,
# issues/archived/2026-10-16-kill-handler-waits-unbounded-for-a-forwarded-git.md)
G8="$T/g8"
if command -v git > /dev/null 2>&1; then
    G8GIT=$(command -v git)
    mkdir -p "$G8/o/sib/dist" "$G8/p" "$G8/bin" "$G8/home/deps"
    printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$G8/gitconfig"
    # the real-git clone row: the origin's url is rewritten to an ext:: helper that never answers
    cp "$G8/gitconfig" "$G8/gitconfig.ext"
    printf '[url "ext::%s/bin/slowup"]\n\tinsteadOf = file://%s/o/sib\n' "$G8" "$G8" >> "$G8/gitconfig.ext"
    printf '#!/bin/sh\necho $$ > "%s/g8.up"\nexec sleep 60\n' "$T" > "$G8/bin/slowup"
    cat > "$G8/bin/git" <<G8STAND
#!/bin/sh
for a in "\$@"; do
  if [ -n "\${G8_SUB:-}" ] && [ "\$a" = "\$G8_SUB" ]; then
    echo \$\$ > "$T/g8.cc"
    if [ -n "\${G8_IGN:-}" ]; then trap '' TERM
    else trap 'echo TERM > "$T/g8.sig"; kill \$s 2>/dev/null; exit 143' TERM; fi
    sleep 60 &
    s=\$!
    echo \$s > "$T/g8.sl"
    wait \$s
    exit 0
  fi
done
echo \$\$ > "$T/g8.pt"
exec "$G8GIT" "\$@"
G8STAND
    chmod +x "$G8/bin/git" "$G8/bin/slowup"
    printf 'fn sib_v(): i64 { return 1; }\n' > "$G8/o/sib/dist/sib.cyr"
    ( cd "$G8/o/sib" && export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$G8/gitconfig" && git init -q . && git add -A \
        && git commit -qm v1 && git tag v1.0.0 ) > /dev/null 2>&1
    printf '[package]\nname = "app"\nversion = "0.1.0"\n\n[deps.sib]\ngit = "file://%s/o/sib"\ntag = "v1.0.0"\nmodules = ["dist/sib.cyr"]\n' "$G8" > "$G8/p/cyrius.cyml"
    # g8_cli <tag> <sub> <gitconfig> <allowed protocols> <verb...>: the CLI in the background on
    # $G8/p; its pid in $T/p7-<tag>, its exit status in $T/k7-<tag>.rc once it ends.
    g8_cli() {
        _gt=$1; _gs=$2; _gc=$3; _ga=$4; shift 4
        ( _kr=0; cd "$G8/p" && G8_SUB="$_gs" G8_IGN="${G8_IGN:-}" HOME="$G8/nohome" CYRIUS_HOME="$G8/home" CYRIUS_RESOLVED=1 \
            GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$_gc" GIT_ALLOW_PROTOCOL="$_ga" PATH="$G8/bin:$PATH" TMPDIR="$TB/" \
            sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-$_gt" "$CYRIUS" "$@" > "$T/o7-$_gt" 2>&1 || _kr=$?
          echo "$_kr" > "$T/k7-$_gt.rc" ) 2>/dev/null &
        _gb=$!
    }
    # g8_run <tag> <git subcommand to sleep on> <verb...>: SIGTERM once the stand-in sleeps; the live
    # names in $T/k7-<tag>.live, "gone" / "running" for the stand-in in $T/k7-<tag>.cc, the signal it
    # recorded ("none" when it got none it could see) in $T/k7-<tag>.sig, the ms from the SIGTERM to
    # the CLI's exit in $T/k7-<tag>.ms.
    g8_run() {
        _g8t=$1; _g8s=$2; shift 2
        rm -f "$T/g8.cc" "$T/g8.sig" "$T/g8.sl" "$T/p7-$_g8t" "$T/k7-$_g8t.rc" "$T/k7-$_g8t.live" "$T/k7-$_g8t.cc"
        g8_cli "$_g8t" "$_g8s" "$G8/gitconfig" file "$@"
        _gw=0
        while [ ! -s "$T/g8.sl" ] && [ "$_gw" -lt 600 ]; do sleep 0.05; _gw=$((_gw + 1)); done
        _gp=$(cat "$T/p7-$_g8t" 2>/dev/null || true)
        ls -A "$TB/cyrius-$_gp" > "$T/k7-$_g8t.live" 2>/dev/null || : > "$T/k7-$_g8t.live"
        _gt0=$(date +%s%N)
        [ -n "$_gp" ] && kill -TERM "$_gp" 2>/dev/null || true
        { wait "$_gb"; } 2>/dev/null || true
        _gt1=$(date +%s%N)
        ( echo $(( (_gt1 - _gt0) / 1000000 )) ) > "$T/k7-$_g8t.ms" 2>/dev/null || echo none > "$T/k7-$_g8t.ms"
        _gc=$(cat "$T/g8.cc" 2>/dev/null || true)
        if [ -n "$_gc" ] && kill -0 "$_gc" 2>/dev/null; then
            echo running > "$T/k7-$_g8t.cc"; kill -KILL "$_gc" 2>/dev/null || true
        else
            echo gone > "$T/k7-$_g8t.cc"
        fi
        _gl=$(cat "$T/g8.sl" 2>/dev/null || true)
        [ -n "$_gl" ] && kill -KILL "$_gl" 2>/dev/null || true
        cat "$T/g8.sig" > "$T/k7-$_g8t.sig" 2>/dev/null || echo none > "$T/k7-$_g8t.sig"
    }
    # the dep cache, cloned and verified once by the real git (the fsck / rev-parse rows reuse it)
    g8_cli g8w "" "$G8/gitconfig" file deps
    { wait "$_gb"; } 2>/dev/null || true
    check "a git dep resolves through the stand-in (the real git; anti-vacuous: rc 0, its cache cloned)" "0 yes" \
        "$(cat "$T/k7-g8w.rc" 2>/dev/null || echo none) $([ -d "$G8/home/deps/sib/v1.0.0/.git" ] && echo yes || echo no)"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    g8_run g8f fsck deps
    check "deps SIGTERM'd in the cached checkout's fsck — its captures are in flight (anti-vacuous: dep_verify_out, git_err)" yes \
        "$(grep -qx dep_verify_out "$T/k7-g8f.live" 2>/dev/null && grep -qx git_err "$T/k7-g8f.live" && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8f.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no dep_verify_out / git_err left)" 0 "$(k7_dirs g8f "$TB")"
    check "  …the git it was running is stopped" gone "$(cat "$T/k7-g8f.cc")"
    check "  …by the SIGTERM forwarded to it (a SIGKILL leaves it none)" TERM "$(cat "$T/k7-g8f.sig")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    g8_run g8r rev-parse deps
    check "deps SIGTERM'd in its rev-parse of the cached HEAD — the capture is in flight (anti-vacuous: git_rev_out, git_err)" yes \
        "$(grep -qx git_rev_out "$T/k7-g8r.live" 2>/dev/null && grep -qx git_err "$T/k7-g8r.live" && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8r.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no git_rev_out / git_err left)" 0 "$(k7_dirs g8r "$TB")"
    check "  …the git it was running is stopped" gone "$(cat "$T/k7-g8r.cc")"
    check "  …by the SIGTERM forwarded to it" TERM "$(cat "$T/k7-g8r.sig")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    # later in the verify, git has written the private index (GIT_INDEX_FILE) the CLI named for it
    g8_run g8l ls-files deps
    check "deps SIGTERM'd in the verify's ls-files — the private index is in flight (anti-vacuous: dep_verify_index)" yes \
        "$(grep -qx dep_verify_index "$T/k7-g8l.live" 2>/dev/null && grep -qx dep_verify_out "$T/k7-g8l.live" && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8l.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no dep_verify_index left)" 0 "$(k7_dirs g8l "$TB")"
    check "  …the git it was running is stopped, by the forwarded SIGTERM" "gone TERM" "$(cat "$T/k7-g8l.cc") $(cat "$T/k7-g8l.sig")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    rm -rf "$G8/home/deps/sib"
    g8_run g8c clone deps
    check "deps SIGTERM'd in its git clone — the clone ran (anti-vacuous: the stand-in slept on it)" yes \
        "$([ -s "$T/g8.cc" ] && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8c.rc" 2>/dev/null || echo none)"
    check "  …no private dir is left" 0 "$(k7_dirs g8c "$TB")"
    check "  …the git clone is stopped" gone "$(cat "$T/k7-g8c.cc")"
    check "  …by the SIGTERM forwarded to it (git clone's own cleanup runs on it)" TERM "$(cat "$T/k7-g8c.sig")"
    check "  …which it exits on: the CLI ends without waiting out the grace (under 1.5 s)" yes \
        "$(k7m=$(cat "$T/k7-g8c.ms" 2>/dev/null); [ "${k7m:-x}" -eq "${k7m:-x}" ] 2>/dev/null && [ "$k7m" -lt 1500 ] && echo yes || echo "no (${k7m:-none} ms)")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    # 6.7.15: a git that IGNORES the forwarded SIGTERM (a wrapper first on PATH; real git dies on it)
    # is SIGKILLed once the grace is up; 6.7.14 waited for as long as it ran (its sleep 60).
    rm -rf "$G8/home/deps/sib"
    G8_IGN=1
    g8_run g8i clone deps
    G8_IGN=
    check "deps SIGTERM'd in a git clone that IGNORES SIGTERM — the clone ran (anti-vacuous: the stand-in slept on it)" yes \
        "$([ -s "$T/g8.cc" ] && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8i.rc" 2>/dev/null || echo none)"
    k7m=$(cat "$T/k7-g8i.ms" 2>/dev/null || echo none)
    check "  …the stand-in did ignore it: the CLI gave it the grace first (at least 1.5 s)" yes \
        "$([ "$k7m" -eq "$k7m" ] 2>/dev/null && [ "$k7m" -ge 1500 ] && echo yes || echo "no ($k7m ms)")"
    check "  …and then no longer: the CLI exits under 4 s after the SIGTERM" yes \
        "$([ "$k7m" -eq "$k7m" ] 2>/dev/null && [ "$k7m" -lt 4000 ] && echo yes || echo "no ($k7m ms)")"
    check "  …the git stand-in is gone (SIGKILLed after the grace)" gone "$(cat "$T/k7-g8i.cc")"
    check "  …no private dir is left" 0 "$(k7_dirs g8i "$TB")"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
    # the REAL git clone: the origin rewritten to an ext:: helper that never answers, so git has
    # begun the clone and waits; forwarded the SIGTERM, git empties it and the CLI removes the rest.
    # Since 6.8.0 the clone is built in a private `.v1.0.0.tmp-<n>` beside the entry (kana's filing).
    rm -rf "$G8/home/deps/sib"
    rm -f "$T/g8.up" "$T/g8.pt" "$T/p7-g8x" "$T/k7-g8x.rc"
    g8_cli g8x "" "$G8/gitconfig.ext" file:ext deps
    w=0
    while { [ ! -s "$T/g8.up" ] || [ -z "$(find "$G8/home/deps/sib" -maxdepth 2 -path '*/.v1.0.0.tmp-*/.git' 2>/dev/null)" ]; } && [ "$w" -lt 600 ]; do sleep 0.05; w=$((w + 1)); done
    check "deps SIGTERM'd while the real git clone waits on its remote — the partial clone exists (anti-vacuous)" yes \
        "$([ -s "$T/g8.up" ] && [ -n "$(find "$G8/home/deps/sib" -maxdepth 2 -path '*/.v1.0.0.tmp-*/.git' 2>/dev/null)" ] && echo yes || echo no)"
    k7p=$(cat "$T/p7-g8x" 2>/dev/null || true)
    [ -n "$k7p" ] && kill -TERM "$k7p" 2>/dev/null || true
    { wait "$_gb"; } 2>/dev/null || true
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g8x.rc" 2>/dev/null || echo none)"
    k7c=$(cat "$T/g8.pt" 2>/dev/null || true)
    w=0
    while [ -n "$k7c" ] && kill -0 "$k7c" 2>/dev/null && [ "$w" -lt 100 ]; do sleep 0.05; w=$((w + 1)); done
    check "  …the git clone is stopped" no "$([ -n "$k7c" ] && kill -0 "$k7c" 2>/dev/null && echo yes || echo no)"
    check "  …and removed its partial clone from the dep cache (a SIGKILLed or orphaned clone leaves it)" no \
        "$([ -e "$G8/home/deps/sib/v1.0.0" ] || [ -n "$(find "$G8/home/deps/sib" -maxdepth 1 -name '.v1.0.0.tmp-*' 2>/dev/null)" ] && echo yes || echo no)"
    [ -n "$k7c" ] && kill -KILL "$k7c" 2>/dev/null || true
    k7u=$(cat "$T/g8.up" 2>/dev/null || true)
    [ -n "$k7u" ] && kill -KILL "$k7u" 2>/dev/null || true
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
else
    echo "  SKIP (named): axis 7 deps git-children rows — git is not installed"
    K7_SKIPS=$((K7_SKIPS + 1))
fi
# A scratch resolve killed mid-way (6.7.14): `deps --locked` resolves into <tmp>/locked-deps and, at a
# moved pin, `deps` first dry-runs into <tmp>/pin-move-deps; a SIGTERM there left the whole scratch
# (16 files for this two-leaf project) and so the dir. The resolver now records each directory and
# file of the scratch before it exists (cbt/deps/vendor.cyr `_dep_scr_*`), in the handler's scratch-tree
# slot. The stand-in git (no real git needed) records its pid and sleeps in the named dep's clone,
# after Phase 1 has copied the stdlib leaves into the scratch.
# (issues/archived/2026-10-15-deps-scratch-resolve-left-in-temp-dir-on-kill.md)
G9="$T/g9"
mkdir -p "$G9/bin" "$G9/p/lib" "$G9/home/versions/6.6.6" "$G9/home/versions/6.6.7"
printf '#!/bin/sh\necho $$ > "%s/g9.cc"\nexec sleep 60\n' "$T" > "$G9/bin/git"
chmod +x "$G9/bin/git"
cp -R "$ROOT/lib" "$G9/home/versions/6.6.6/lib"
cp -R "$ROOT/lib" "$G9/home/versions/6.6.7/lib"
echo '# 6.6.7' >> "$G9/home/versions/6.6.7/lib/string.cyr"   # a second snapshot whose string.cyr differs
echo 6.6.6 > "$G9/home/current"
cp "$ROOT/lib/string.cyr" "$G9/p/lib/"
# g9_run <tag> <pin> <lock text after its first line> <until: "clone" | a file pattern> <verb...>:
# the CLI on $G9/p in the background; once the stand-in git sleeps (or, for a pattern, once a file
# matching it is in flight) the scratch's names are listed in $T/k7-<tag>.live (paths under the
# CLI's dir), the CLI is SIGTERM'd and waited for.
g9_run() {
    _g9t=$1; _g9p=$2; _g9l=$3; _g9u=$4; shift 4
    printf '[package]\nname = "r"\nversion = "0.0.1"\ncyrius = "%s"\n\n[deps]\nstdlib = ["syscalls", "string"]\n\n[deps.foo]\ngit = "https://example.invalid/foo"\ntag = "1.0.0"\nmodules = ["dist/foo.cyr"]\n' "$_g9p" > "$G9/p/cyrius.cyml"
    printf 'x\n%s' "$_g9l" > "$G9/p/cyrius.lock"
    cp "$G9/p/cyrius.lock" "$T/g9.lock0"
    rm -f "$T/g9.cc" "$T/p7-$_g9t" "$T/k7-$_g9t.rc" "$T/k7-$_g9t.live" "$T/k7-$_g9t.cc"
    ( _kr=0; cd "$G9/p" && PATH="$G9/bin:$PATH" HOME="$G9/nohome" CYRIUS_HOME="$G9/home" CYRIUS_RESOLVED=1 \
        CYRIUS_NO_WARN_PIN_DRIFT=1 TMPDIR="$TB/" sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-$_g9t" "$CYRIUS" "$@" > "$T/o7-$_g9t" 2>&1 || _kr=$?
      echo "$_kr" > "$T/k7-$_g9t.rc" ) 2>/dev/null &
    _g9b=$!
    _gw=0
    while [ "$_gw" -lt 600 ]; do
        _g9q=$(cat "$T/p7-$_g9t" 2>/dev/null || true)
        if [ "$_g9u" = clone ]; then [ -s "$T/g9.cc" ] && break
        elif [ -n "$_g9q" ] && find "$TB/cyrius-$_g9q" -name "$_g9u" 2>/dev/null | grep -q .; then break; fi
        sleep 0.05; _gw=$((_gw + 1))
    done
    _g9q=$(cat "$T/p7-$_g9t" 2>/dev/null || true)
    ( cd "$TB/cyrius-$_g9q" 2>/dev/null && find . -mindepth 1 ) > "$T/k7-$_g9t.live" 2>/dev/null || : > "$T/k7-$_g9t.live"
    if [ "${G9_PLANT:-0}" = 1 ] && [ -d "$TB/cyrius-$_g9q/locked-deps/lib" ]; then : > "$TB/cyrius-$_g9q/locked-deps/lib/gate_keepme"; fi
    if [ "${G9_PLANT:-0}" = 40 ] && [ -d "$TB/cyrius-$_g9q/locked-deps/lib" ]; then g9_plant40 "$TB/cyrius-$_g9q/locked-deps/lib" "$_g9q"; fi
    [ -n "$_g9q" ] && kill -TERM "$_g9q" 2>/dev/null || true
    { wait "$_g9b"; } 2>/dev/null || true
    _g9c=$(cat "$T/g9.cc" 2>/dev/null || true)
    if [ -n "$_g9c" ] && kill -0 "$_g9c" 2>/dev/null; then
        echo running > "$T/k7-$_g9t.cc"; kill -KILL "$_g9c" 2>/dev/null || true
    else
        echo gone > "$T/k7-$_g9t.cc"
    fi
}
# g9_plant40 <scratch lib/> <cli pid>: another same-user process puts a file at
# `<file>.cyrtmp.<pid>.<n>`, n = 1..40, beside each renamed copy (the filed shape); the copies, the
# temps in flight and the planted names land in $T/g9p40.{copies,temps,names}.
g9_plant40() {
    ls "$1" 2>/dev/null | grep -vc 'cyrtmp' > "$T/g9p40.copies" || true
    ls "$1" 2>/dev/null | grep -c 'cyrtmp' > "$T/g9p40.temps" || true
    : > "$T/g9p40.names"
    for _pf in $(ls "$1" 2>/dev/null); do
        _pn=1
        while [ "$_pn" -le 40 ]; do
            echo mine > "$1/$_pf.cyrtmp.$2.$_pn"; echo "$_pf.cyrtmp.$2.$_pn" >> "$T/g9p40.names"; _pn=$((_pn + 1))
        done
    done
    :
}
# the project's own lib/ and cyrius.lock, as the run found them
g9_same() { cmp -s "$ROOT/lib/string.cyr" "$G9/p/lib/string.cyr" && cmp -s "$T/g9.lock0" "$G9/p/cyrius.lock" && echo yes || echo no; }
g9_run g9l 6.6.6 "" clone deps --locked
nl9=$(grep -c '^\./locked-deps/lib/.*\.cyr$' "$T/k7-g9l.live" 2>/dev/null || true)
check "deps --locked SIGTERM'd mid-resolve — its scratch resolve is in flight (anti-vacuous: ${nl9:-0} leaves under <tmp>/locked-deps/lib)" yes \
    "$([ "${nl9:-0}" -ge 5 ] && echo yes || echo no)"
check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g9l.rc" 2>/dev/null || echo none)"
check "  …its private dir is gone (no locked-deps/ left)" 0 "$(k7_dirs g9l "$TB")"
check "  …and nothing above the scratch was removed (the temp base, empty now, stays)" yes "$([ -d "$TB" ] && echo yes || echo no)"
check "  …the project's lib/ and cyrius.lock are untouched" yes "$(g9_same)"
check "  …the git clone it was running is stopped" gone "$(cat "$T/k7-g9l.cc")"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
g9_run g9m 6.6.7 "$(printf 'cyrius\t6.6.6')" clone deps
nl9=$(grep -c '^\./pin-move-deps/lib/.*\.cyr$' "$T/k7-g9m.live" 2>/dev/null || true)
check "deps at a moved pin SIGTERM'd in its dry pass — the scratch is in flight (anti-vacuous: ${nl9:-0} leaves under <tmp>/pin-move-deps/lib)" yes \
    "$([ "${nl9:-0}" -ge 5 ] && echo yes || echo no)"
check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g9m.rc" 2>/dev/null || echo none)"
check "  …its private dir is gone (no pin-move-deps/ left)" 0 "$(k7_dirs g9m "$TB")"
check "  …the project's lib/ and cyrius.lock are untouched" yes "$(g9_same)"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# Mid-COPY: the snapshot's string.cyr is a FIFO the gate writes one line into and holds open, so the
# resolver sits in its read with `_aw_open`'s sibling temp (`string.cyr.cyrtmp.<pid>.<n>`) created
# and the destination not yet renamed into place. Held READ-WRITE: the resolver opens it three
# times (file_exists, _file_size, the copy), and a write-only holder could write while none of
# those was open and die of SIGPIPE.
S9="$G9/home/versions/6.6.6/lib/string.cyr"
mv "$S9" "$S9.real"
if mkfifo "$S9" 2>/dev/null; then
    ( exec 7<> "$S9"; printf 'fn g9_s(): i64 { return 1; }\n' >&7; exec sleep 60 ) 2>/dev/null &
    k9w=$!
    g9_run g9t 6.6.6 "" 'string.cyr.cyrtmp.*' deps --locked
    check "deps --locked SIGTERM'd mid-copy — the copy's sibling temp is in flight (anti-vacuous)" yes \
        "$(grep -q '^\./locked-deps/lib/string\.cyr\.cyrtmp\.' "$T/k7-g9t.live" 2>/dev/null && echo yes || echo no)"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g9t.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no .cyrtmp left)" 0 "$(k7_dirs g9t "$TB")"
    kill "$k9w" 2>/dev/null || true; { wait "$k9w"; } 2>/dev/null || true
    rm -f "$S9"
else
    echo "  SKIP (named): axis 7 deps --locked mid-copy row — mkfifo failed on this host"
    K7_SKIPS=$((K7_SKIPS + 1))
fi
mv "$S9.real" "$S9"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# A file planted at a temp name a copy will try is skipped by `_aw_open`'s exclusive create, and
# since 6.7.15 never recorded, so the kill leaves it: 6.7.14 recorded the PREDICTED next name before
# the open, and when a planted file sat there the kill unlinked it
# (issues/archived/2026-10-16-scratch-resolve-records-a-predicted-temp-name-it-did-not-create.md). The
# snapshot's syscalls.cyr is a FIFO the copy blocks in; with its temp in flight the gate plants
# twenty `string.cyr.cyrtmp.<pid>.<n>` past that temp's counter, releases the FIFO (the real
# content, then EOF) and SIGTERMs the CLI once the stand-in git sleeps in the clone.
SY9="$G9/home/versions/6.6.6/lib/syscalls.cyr"
mv "$SY9" "$SY9.real"
if mkfifo "$SY9" 2>/dev/null; then
    ( exec 7<> "$SY9"; exec sleep 60 ) 2>/dev/null &
    k9h=$!
    printf '[package]\nname = "r"\nversion = "0.0.1"\ncyrius = "6.6.6"\n\n[deps]\nstdlib = ["syscalls", "string"]\n\n[deps.foo]\ngit = "https://example.invalid/foo"\ntag = "1.0.0"\nmodules = ["dist/foo.cyr"]\n' > "$G9/p/cyrius.cyml"
    printf 'x\n' > "$G9/p/cyrius.lock"
    rm -f "$T/g9.cc" "$T/p7-g9p" "$T/k7-g9p.rc"
    ( _kr=0; cd "$G9/p" && PATH="$G9/bin:$PATH" HOME="$G9/nohome" CYRIUS_HOME="$G9/home" CYRIUS_RESOLVED=1 \
        CYRIUS_NO_WARN_PIN_DRIFT=1 TMPDIR="$TB/" sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-g9p" "$CYRIUS" deps --locked > "$T/o7-g9p" 2>&1 || _kr=$?
      echo "$_kr" > "$T/k7-g9p.rc" ) 2>/dev/null &
    _g9b=$!
    _gw=0; k9p=; k9l=; k9k=
    while [ "$_gw" -lt 600 ]; do
        k9p=$(cat "$T/p7-g9p" 2>/dev/null || true); k9l="$TB/cyrius-$k9p/locked-deps/lib"
        k9k=$(ls "$k9l" 2>/dev/null | sed -n 's/^syscalls\.cyr\.cyrtmp\.[0-9]*\.\([0-9]*\)$/\1/p' | head -1 || true)
        [ -n "$k9p" ] && [ -n "$k9k" ] && break
        sleep 0.05; _gw=$((_gw + 1))
    done
    j=1
    while [ -n "$k9k" ] && [ "$j" -le 20 ]; do echo mine > "$k9l/string.cyr.cyrtmp.$k9p.$((k9k + j))"; j=$((j + 1)); done
    k9n0=$(ls "$k9l" 2>/dev/null | grep -c '^string\.cyr\.cyrtmp\.' || true)
    exec 8> "$SY9"; rm -f "$SY9"; mv "$SY9.real" "$SY9"; cat "$SY9" >&8; exec 8>&-
    kill "$k9h" 2>/dev/null || true; { wait "$k9h"; } 2>/dev/null || true
    _gw=0
    while [ ! -s "$T/g9.cc" ] && [ "$_gw" -lt 600 ]; do sleep 0.05; _gw=$((_gw + 1)); done
    k9s=$([ -f "$k9l/string.cyr" ] && echo yes || echo no)
    [ -n "$k9p" ] && kill -TERM "$k9p" 2>/dev/null || true
    { wait "$_g9b"; } 2>/dev/null || true
    _g9c=$(cat "$T/g9.cc" 2>/dev/null || true); [ -n "$_g9c" ] && kill -KILL "$_g9c" 2>/dev/null || true
    check "deps --locked with twenty files planted at string.cyr's next temp names — the copy beside them ran (anti-vacuous: syscalls.cyr's temp in flight, the plants, string.cyr copied)" "20 yes" \
        "${k9n0:-0} $k9s"
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g9p.rc" 2>/dev/null || echo none)"
    check "  …all twenty planted files survive the kill (6.7.14 unlinked the one it had predicted)" 20 \
        "$(ls "$k9l" 2>/dev/null | grep -c '^string\.cyr\.cyrtmp\.' || true)"
    check "  …and nothing of the resolve's own is left beside them under locked-deps/lib/" 0 \
        "$(ls "$k9l" 2>/dev/null | grep -vc '^string\.cyr\.cyrtmp\.' || true)"
else
    echo "  SKIP (named): axis 7 deps --locked planted-temp row — mkfifo failed on this host"
    K7_SKIPS=$((K7_SKIPS + 1))
fi
[ -p "$SY9" ] && rm -f "$SY9"
[ -e "$SY9.real" ] && mv "$SY9.real" "$SY9"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# A copy's temp name is free once it is renamed into place, so a kill must not unlink what another
# same-user process puts there later: since 6.7.16 `_dep_copy_file` clears the temp's record when
# `_aw_commit` / `_aw_abort` returns, under the same HUP / INT / TERM hold (cbt/deps/vendor.cyr
# `_dep_aw_finish`); 6.7.15 kept the record, and the kill unlinked one planted file per copy
# (issues/archived/2026-10-18-scratch-resolve-keeps-a-renamed-temp-recorded.md). Once the stand-in git sleeps
# in the clone, the gate plants forty `<file>.cyrtmp.<pid>.<n>` beside each copy and SIGTERMs.
G9_PLANT=40
g9_run g9r 6.6.6 "" clone deps --locked
G9_PLANT=0
K9R="$TB/cyrius-$(cat "$T/p7-g9r" 2>/dev/null || echo none)/locked-deps/lib"
k9rc=$(cat "$T/g9p40.copies" 2>/dev/null || echo 0)
k9rn=$(wc -l < "$T/g9p40.names" 2>/dev/null | tr -d ' ' || true)
check "deps --locked SIGTERM'd with forty files planted at the temp names beside each renamed copy (anti-vacuous: the copies, no temp in flight, 40 planted per copy)" "yes 0 yes" \
    "$([ "${k9rc:-0}" -ge 5 ] && echo yes || echo no) $(cat "$T/g9p40.temps" 2>/dev/null || echo none) $([ "${k9rn:-0}" -eq $((${k9rc:-0} * 40)) ] && echo yes || echo no)"
check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-g9r.rc" 2>/dev/null || echo none)"
k9rk=0
while read -r f; do [ -f "$K9R/$f" ] && k9rk=$((k9rk + 1)); done < "$T/g9p40.names"
check "  …every planted file survives the kill (6.7.15 unlinked the one at each copy's own temp name)" "${k9rn:-none}" "$k9rk"
check "  …and nothing of the resolve's own is left beside them under locked-deps/lib/" 0 \
    "$(ls "$K9R" 2>/dev/null | grep -vc 'cyrtmp' || true)"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# rmdir only (axis 4's contract): a foreign file in the scratch's lib/ survives, with its directories,
# and is the only file left.
G9_PLANT=1
g9_run g9k 6.6.6 "" clone deps --locked
G9_PLANT=0
K9D="$TB/cyrius-$(cat "$T/p7-g9k" 2>/dev/null || echo none)"
check "deps --locked SIGTERM'd with a foreign file in its scratch lib/: the file survives, with its directories" yes \
    "$([ -f "$K9D/locked-deps/lib/gate_keepme" ] && echo yes || echo no)"
check "  …and it is the only file left (the scratch's own are unlinked)" gate_keepme \
    "$( (cd "$K9D" 2>/dev/null && find . -type f) | sed 's|.*/||' | tr '\n' ' ' | sed 's/ $//')"
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# rmdir, never a sweep (axis 4's contract, on the kill path): a file in the live dir that is not
# the compile's survives, and so does the dir; the compile's own names are gone.
: > "$T/k7-plant.plant"
kill_run plant TERM check src/ok.cyr
K7P=""
for d in "$TB/cyrius-$(cat "$T/p7-plant" 2>/dev/null)"*; do [ -d "$d" ] && K7P="$d"; done
check "SIGTERM with a foreign file in the live dir: the file survives, and its dir" yes \
    "$([ -n "$K7P" ] && [ -f "$K7P/gate_keepme" ] && echo yes || echo no)"
check "  …and it is the only name left (the compile's are unlinked)" gate_keepme "$(ls -A "$K7P" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"
[ -n "$K7P" ] && rm -rf "$K7P"
# An ignore inherited at start stays (nohup): SIGHUP ignored -> the CLI keeps compiling; the
# SIGTERM that follows still cleans up.
rm -f "$T/k2.cc" "$T/p7-nohup"
( cd "$T/proj" && trap '' HUP; TMPDIR="$TB/" sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-nohup" "$T/k2/cyrius" check src/ok.cyr > "$T/o7-nohup" 2>&1 ) 2>/dev/null &
k7b=$!
w=0
while [ ! -s "$T/k2.cc" ] && [ "$w" -lt 600 ]; do sleep 0.05; w=$((w + 1)); done
k7p=$(cat "$T/p7-nohup" 2>/dev/null || true)
[ -n "$k7p" ] && kill -HUP "$k7p" 2>/dev/null || true
sleep 0.5
check "SIGHUP ignored at start stays ignored: the CLI is still compiling after a SIGHUP" yes \
    "$([ -n "$k7p" ] && kill -0 "$k7p" 2>/dev/null && echo yes || echo no)"
[ -n "$k7p" ] && kill -TERM "$k7p" 2>/dev/null || true
{ wait "$k7b"; } 2>/dev/null || true
check "  …and the SIGTERM after it still leaves no dir" 0 "$(k7_dirs nohup "$TB")"
k7c=$(cat "$T/k2.cc" 2>/dev/null || true)
[ -n "$k7c" ] && kill -KILL "$k7c" 2>/dev/null || true
for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
# A distlib verify SIGTERM'd mid-round: the signal is FORWARDED to its forked per-target
# children, whose own handlers stop their compilers and unlink their `cpp_<pid>` /
# `dlverifyout<t>.tmp.<pid>`; the parent then unlinks `dlverifyerr<t>`. Stand-in compilers for
# every target (cycc and cycc_aarch64) sleep; each records its pid.
D7K="$T/d7k"
if [ -d "$D7/home/versions/$V7/lib" ]; then
    mkdir -p "$D7K/bin" "$D7K/p/src"
    cp "$CYRIUS" "$D7K/bin/cyrius"
    printf '#!/bin/sh\necho $$ >> "%s/d7k.cc"\ncat > /dev/null\necho partial\nexec sleep 60\n' "$T" > "$D7K/bin/cycc"
    cp "$D7K/bin/cycc" "$D7K/bin/cycc_aarch64"
    chmod +x "$D7K/bin/cyrius" "$D7K/bin/cycc" "$D7K/bin/cycc_aarch64"
    printf '[package]\nname = "d7k"\nversion = "0.1.0"\ncyrius = "%s"\n\n[lib]\nmodules = ["src/lib.cyr"]\n' "$V7" > "$D7K/p/cyrius.cyml"
    printf 'fn d7k_a(): i64 { return 1; }\n' > "$D7K/p/src/lib.cyr"
    rm -f "$T/d7k.cc" "$T/p7-dl"
    ( _kr=0; cd "$D7K/p" && CYRIUS_HOME="$D7/home" CYRIUS_RESOLVED=1 TMPDIR="$TB/" sh -c 'echo $$ > "$0"; exec "$@"' "$T/p7-dl" "$D7K/bin/cyrius" distlib > "$T/o7-dl" 2>&1 || _kr=$?
      echo "$_kr" > "$T/k7-dl.rc" ) 2>/dev/null &
    k7b=$!
    w=0
    while [ "$(wc -l 2>/dev/null < "$T/d7k.cc" || echo 0)" -lt 6 ] && [ "$w" -lt 600 ]; do sleep 0.05; w=$((w + 1)); done
    k7p=$(cat "$T/p7-dl" 2>/dev/null || true)
    nlive=$(ls -A "$TB/cyrius-$k7p" 2>/dev/null | wc -l | tr -d ' ')
    check "distlib SIGTERM mid-round — the verify's six compiles are running, their scratch in flight (anti-vacuous: $nlive names)" yes \
        "$([ "$(wc -l 2>/dev/null < "$T/d7k.cc" || echo 0)" -ge 6 ] && [ "$nlive" -ge 12 ] && echo yes || echo no)"
    nmir=$(find "$D7K/p/dist" -path '*/.dlverify-*' -type f 2>/dev/null | wc -l | tr -d ' ')
    check "  …its stdlib mirror is in the project's dist/, entry.cyr beside it (anti-vacuous: $nmir files)" yes \
        "$([ "$nmir" -ge 20 ] && [ -f "$D7K/p/dist/.dlverify-$k7p/entry.cyr" ] && echo yes || echo no)"
    [ -n "$k7p" ] && kill -TERM "$k7p" 2>/dev/null || true
    { wait "$k7b"; } 2>/dev/null || true
    check "  …the shell reads \$? = 143" 143 "$(cat "$T/k7-dl.rc" 2>/dev/null || echo none)"
    check "  …its private dir is gone (no cpp_ / dlverify* left by the parent or a child)" 0 "$(k7_dirs dl "$TB")"
    # 6.7.13: the mirror is a scratch TREE the handler removes (cbt/sigclean.cyr `_cbt_sig_tree_set`);
    # until then a kill left all of it (issues/archived/2026-10-15-distlib-verify-killed-leaves-its-stdlib-mirror-in-dist.md).
    check "  …and no dist/.dlverify-<pid> mirror is left in the project" 0 "$(ls -d "$D7K/p/dist"/.dlverify-* 2>/dev/null | wc -l | tr -d ' ')"
    nrun=0
    for c in $(cat "$T/d7k.cc" 2>/dev/null); do kill -0 "$c" 2>/dev/null && { nrun=$((nrun + 1)); kill -KILL "$c" 2>/dev/null || true; }; done
    check "  …every target's compiler is stopped" 0 "$nrun"
    for d in "$TB"/cyrius-*; do [ -d "$d" ] && rm -rf "$d"; done
else
    # The snapshot is staged by axis 7's distlib row above, which FAILs when the tree's cycc does not
    # build cycc_aarch64: this row is not run for that cause, and never a SKIP (6.7.21, test-suite
    # pass B). With no FAIL above, the missing snapshot is one. CHANGELOG [6.7.21]
    echo "  not run: axis 7 distlib kill row — the distlib row above did not stage its snapshot (its FAIL is above)"
    [ "$fails" -gt 0 ] || { echo "  FAIL: axis 7 distlib kill row — no snapshot at $D7/home/versions/$V7/lib, and no row above failed"; fails=$((fails + 1)); }
fi

echo ""
if [ "$fails" = "0" ]; then
    if [ "$K7_SKIPS" -gt 0 ]; then
        echo "SKIP: cli-temp-dir-no-leak — $K7_SKIPS axis 7 row(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"
        exit 77
    fi
    echo "PASS: cli-temp-dir-no-leak — no CLI exit path leaves its private temp directory behind"
    exit 0
fi
echo "FAIL: cli-temp-dir-no-leak — $fails assertion(s) failed"
exit 1
