#!/bin/sh
# cli_fork_failure_named.sh — 6.6.20 (CBTB-03). When the `cyrius` CLI cannot fork (a process
# limit — `ulimit -u`, a cgroup pids.max — or memory) every verb says so BY NAME, exits
# non-zero, and leaves nothing behind; and no spawner decodes a wait status nobody wrote.
#
# THE DEFECT. `sys_fork` answers -errno when it fails, and the spawners went straight on to
# `sys_waitpid(-errno, ...)` — wait4 on a process GROUP, which fails and writes nothing — and
# decoded the unwritten status slot (cyrius does not zero locals). The stack decided the
# verdict. Measured at 6.6.19 under `ulimit -u 1`:
#   cyrius build src/main.cyr out  -> "OK (0 bytes)", exit 0, and the write-probe's EMPTY temp
#                                     renamed over a working 4456-byte `out` (which then "ran"
#                                     as an empty shell script, exit 0)
#   cyrius fmt --check bad.cyr     -> exit 184 / 110, no message
#   cyrius run / test              -> "the compiler did not exit normally" (a wrong reason)
# Only run_binary_timed (6.6.10) had a `pid < 0` arm. The same unwritten slot is decoded when
# the WAIT fails (an inherited SIGCHLD=SIG_IGN makes wait4 answer ECHILD), so every site now
# zeroes the slot and decodes it only when wait4 answered the child's pid.
#
# AXES
#   0  the detector (axis 4) is proved on synthetic shapes first.
#   1  precondition: a fork really fails under `ulimit -u 1` here (a tiny probe program). Not
#      enforced (root / CAP_SYS_RESOURCE) = SKIP by name — the rows below would test nothing.
#   2  ⭐ every forking verb under `ulimit -u 1`: non-zero, "fork failed" named, and no damage —
#      build keeps the old binary byte-for-byte and leaves no temp (not even the CLI's private
#      temp dir's contents); --target=js keeps the old .js; the cx compiler / cxvm JIT builds,
#      --target=cx, `run x.cyx`, fmt, run, capacity, self, `hooks install` (sys_system), and
#      distlib's per-target sidecar verify (refused for that reason, not "does not compile").
#   3  the LSP's two diagnostics spawns (raw cycc outside a project, the `cyrius` wrapper inside
#      one) log the fork failure instead of publishing silently empty diagnostics. (6.7.13: a
#      loose file goes to the wrapper too when the CLI is found — `cyrius check` from the server's
#      working directory — so the raw-cycc spawn is driven from a home holding cycc alone. 6.7.16:
#      a project's file first reads its configuration through `cyrius build --print-config`, a
#      third spawn, named the same way.) 6.8.2: the same spawns with a checker that is no program: the fork works, the
#      exec does not, and an empty list was published for a file nobody compiled.
#   4  derived: every `sys_fork()` in cbt/ and programs/cyrius-lsp.cyr is checked for failure in
#      its fn (or handed back to the caller), and no `sys_waitpid` result is thrown away. A
#      `_cbt_fork_tracked(fwd)` call (6.7.13: the tracked fork, cbt/sigclean.cyr) is a site too.
#   5  control: without the limit, the same build succeeds (the rows are about the limit).
#   6  ⭐ an inherited SIGCHLD ignore (`trap '' CHLD; exec cyrius ...` — under it the kernel reaps
#      every child and wait4 answers ECHILD): the CLI resets SIGCHLD at start-up, so a good
#      build succeeds and a failing one fails on the COMPILER's verdict, old binary kept. Then
#      the backstop, in a scratch CLI built with that reset deleted: the unreadable status is
#      named ("wait failed"), the old binary is kept and no temp is left — never decoded as
#      "exited 0" (6.6.19: `OK (0 bytes)`, exit 0, an empty file over a working binary).
#   7  6.8.2: the fork worked and the EXEC failed: `cyrius run` / `test` of a program this host cannot start (here a
#      compiler that writes no program; a temp directory mounted noexec, a PE with no wine) says `could not start
#      <path> (error N)`, rc 127, and so do `run x.cyx` for its cxvm and a tool verb for its tool. Each exited 127 with
#      nothing printed.
#   7b 6.8.2: and the COMPILER, one that is no program or has no execute bit: every verb that starts one names it and
#      quotes no status for it. build and run said `compiler exit 127` and pointed at diagnostics that were not there,
#      capacity `no stats output from compiler`, self and soak `exited 127`. The pinned toolchain the CLI re-execs too.
#   7c 6.8.2: derived: every `sys_execve(` in cbt/ hands its result to `_exec_failed` or names it, except the system's
#      own /bin/sh, /usr/bin/env and /usr/bin/codesign.
#
# MUTATION (programs/dev/mutate.cyr runs these): compile()'s failed fork not named, then not checked; a
# status read though the wait failed; SIGCHLD left ignored; the LSP's failed spawn not logged.
# mutant: fork_unnamed cbt/build.cyr compile "_cbt_fork_failed(\"the compiler\", pid);" => "" -> "build: the fork failure is not named"
# mutant: fork_unchecked cbt/build.cyr compile "    if (pid < 0) {\n" => "    if (pid == 0 - 9999) {\n" -> "axis 4: a fork whose failure nobody checks"
# mutant: unwritten_status cbt/build.cyr _cbt_wait_status "if (w == pid) { return load32(&st); }" => "if (w != 0) { return load32(&st); }" -> "axis 6 backstop (src/main.cyr): exited 0"
# mutant: sigchld_kept cbt/build.cyr _cbt_children_waitable "signal_default(SIGCHLD);" => "" -> "axis 6: a good build failed with SIGCHLD ignored"
# mutant: exec_silent cbt/build.cyr _exec_say "    _err(str_data(str_builder_build(sb)));\n" => "" -> "axis 7: run"
# mutant: build_cc_unnamed cbt/build.cyr compile "    if (_exec_named() == 1) { status = 0 - 1; }\n" => "" -> "axis 7b: build:"
# mutant: js_cc_unnamed cbt/build.cyr _emit_js "    if (_exec_named() == 1) { status = 0 - 1; }   # it never ran: no status of its own\n" => "" -> "axis 7b: build --target=js:"
# mutant: cx_cc_unnamed cbt/build.cyr compile "    if (_exec_named() == 1) { status = 0 - 1; }\n" => "" -> "axis 7b: build --target=cx:"
# mutant: jit_cc_unnamed cbt/build.cyr _cx_jit_build "    if (_exec_named() == 1) { status = 0 - 1; }\n" => "" -> "axis 7b: build --target=cx (the cycc_cx JIT build):"
# mutant: capacity_cc_unnamed cbt/commands/capacity.cyr cmd_capacity "    if (_exec_named() == 1) { _cbt_scratch_drop(tmperr); return 1; }" => "" -> "axis 7b: capacity:"
# mutant: self_cc_unnamed cbt/pulsar.cyr _pulsar_raw_compile "    if (_exec_named() == 1) { _cbt_scratch_drop(tmp); _raw_last_how = 7; return 1; }\n" => "" -> "axis 7b: self:"
# mutant: pinned_unnamed cbt/cyrius.cyr _try_redirect_to_pinned "    _exec_say(0 - rrc);" => "" -> "axis 7b: the pinned toolchain:"
# mutant: site_unhanded cbt/commands/capacity.cyr cmd_capacity "_exec_failed(sys_execve(cc, &cc_argv, _cc_child_envp(inj, strip)));" => "sys_execve(cc, &cc_argv, _cc_child_envp(inj, strip));" -> "axis 7c"
# mutant: lsp_silent programs/cyrius-lsp.cyr _lsp_fork_failed "log_msg(str_data(str_builder_build(sb)));" => "" -> "axis 3: the raw-cycc diagnostics spawn did not log"
# mutant: lsp_exec_silent programs/cyrius-lsp.cyr _lsp_reap "    log_msg(str_data(str_builder_build(sb)));\n" => "" -> "axis 3: a checker that is no program is not logged"
# CHANGELOG [6.7.22]
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=cli_fork_failure_named
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $G: no compiler at $CC"; exit 77; }
[ "$(uname -s)" = Linux ] || { echo "SKIP: $G: driven on Linux (ulimit -u + /proc)"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
ulimit -c 0 2>/dev/null
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }

# ── axis 0 + 4 — the detector, then the sources ─────────────────────────────────────────
cat > "$W/sites.awk" <<'AWK'
function flush(   i, v, ok) {
    for (i = 1; i <= nf; i++) {
        v = fv[i]
        ok = (body ~ ("[^A-Za-z0-9_]" v "[ \t]*[<>]=?[ \t]*0") || body ~ ("return[ \t]+" v "[ \t]*;"))
        printf "%s fn=%s pid=%s %s\n", fl[i], fname, v, (ok ? "checked" : "UNCHECKED")
    }
    nf = 0; body = ""
}
FNR == 1 { flush(); fname = "" }
/^fn [A-Za-z_]/ { flush(); fname = $2; sub(/\(.*/, "", fname) }
{ code = $0; gsub(/"[^"]*"/, "", code); sub(/#.*/, "", code); body = body "\n " code }
code ~ /=[ \t]*(sys_fork\(\)|_cbt_fork_tracked\()/ {
    m = code; sub(/^[ \t]*(var[ \t]+)?/, "", m); sub(/[ \t]*=.*/, "", m)
    nf++; fv[nf] = m; fl[nf] = FILENAME ":" FNR
}
code ~ /^[ \t]*sys_waitpid\(/ { printf "%s:%d fn=%s BARE-WAIT\n", FILENAME, FNR, fname }
END { flush() }
AWK
cat > "$W/self.cyr" <<'EOF'
fn unchecked(): i64 {
    var pid = sys_fork();
    if (pid == 0) { sys_exit(0); }
    var st[8];
    sys_waitpid(pid, &st, 0);
    return 0;
}
fn checked_lt(): i64 {
    var pid = sys_fork();
    if (pid < 0) { return 1; }
    return 0;
}
fn checked_gt(): i64 {
    var gpid = sys_fork();
    if (gpid > 0) { var w = sys_waitpid(gpid, 0, 0); }
    return 0;
}
fn handed_back(): i64 {
    var pid = sys_fork();
    return pid;
}
fn tracked_unchecked(): i64 {
    var tpid = _cbt_fork_tracked(0);
    if (tpid == 0) { sys_exit(0); }
    return 0;
}
fn prose_only(): i64 {
    # sys_fork() in a comment, and sys_waitpid( too
    var s = "var pid = sys_fork();";
    return 0;
}
EOF
awk -f "$W/sites.awk" "$W/self.cyr" > "$W/self.out"
x=$FAIL
[ "$(grep -c 'fn=' "$W/self.out")" = 6 ] || fail "axis 0: the detector should report 5 forks + 1 bare wait: $(tr '\n' '|' < "$W/self.out")"
grep -q 'fn=unchecked pid=pid UNCHECKED' "$W/self.out" || fail "axis 0: the unchecked fork was not flagged"
grep -q 'fn=tracked_unchecked pid=tpid UNCHECKED' "$W/self.out" || fail "axis 0: an unchecked _cbt_fork_tracked() was not flagged"
grep -q 'fn=unchecked BARE-WAIT' "$W/self.out" || fail "axis 0: the discarded wait was not flagged"
grep -q 'fn=checked_lt pid=pid checked' "$W/self.out" || fail "axis 0: a pid < 0 arm was not recognised"
grep -q 'fn=checked_gt pid=gpid checked' "$W/self.out" || fail "axis 0: a gpid > 0 guard was not recognised"
grep -q 'fn=handed_back pid=pid checked' "$W/self.out" || fail "axis 0: a pid handed back to the caller was not recognised"
grep -q 'fn=prose_only' "$W/self.out" && fail "axis 0: prose / a string literal was counted as a site"
[ "$FAIL" = "$x" ] && echo "  ok axis 0: the detector flags an unchecked fork and a discarded wait, and clears the three checked shapes"

x=$FAIL
awk -f "$W/sites.awk" $(find cbt -name '*.cyr' | LC_ALL=C sort) programs/cyrius-lsp.cyr > "$W/sites"
NS=$(grep -c ' pid=' "$W/sites" || true)
# A floor, not an equality: a new site is welcome, it just has to be checked. 17 at 6.6.20
# (build.cyr 9, deps.cyr 3, commands.cyr 2, pulsar.cyr 1, cyrius-lsp.cyr 2) — 18 until
# _ensure_cc_cx and _ensure_cxvm shared one fork in _cx_jit_build (6.6.20 sec-symlink).
[ "$NS" -ge 17 ] || fail "axis 4: only $NS fork sites found — the detector has stopped seeing them"
grep 'UNCHECKED' "$W/sites" | sed 's/^/      /' > "$W/bad" || true
[ -s "$W/bad" ] && { fail "axis 4: a fork whose failure nobody checks:"; cat "$W/bad"; }
grep 'BARE-WAIT' "$W/sites" | sed 's/^/      /' > "$W/bad" || true
[ -s "$W/bad" ] && { fail "axis 4: a sys_waitpid whose result is thrown away (its status slot may be unwritten):"; cat "$W/bad"; }
[ "$FAIL" = "$x" ] && echo "  ok axis 4: all $NS fork sites in cbt/ + cyrius-lsp check the fork, and no wait result is discarded"

# ── axis 1 — does a fork fail under the limit here? ─────────────────────────────────────
# RLIMIT_NPROC is `ulimit -u` in bash and `ulimit -p` in dash; it counts every process the user
# already has, so a limit of 1 fails any fork. The subshell takes the limit and then `exec`s the
# program without forking again; the limit dies with it, never reaching this script.
lim() { ( ulimit -u 1 2>/dev/null || ulimit -p 1 2>/dev/null || exit 3; exec "$@" ); }
cat > "$W/probe.cyr" <<'EOF'
include "lib/syscalls.cyr"
var pid = sys_fork();
if (pid == 0) { sys_exit(0); }
if (pid < 0) { sys_exit(0); }
var st[8];
sys_waitpid(pid, &st, 0);
sys_exit(1);
EOF
"$CC" < "$W/probe.cyr" > "$W/probe" 2> "$W/probe.err" && chmod +x "$W/probe" \
    || { echo "FAIL: $G: the fork probe does not build"; tail -3 "$W/probe.err"; exit 1; }
if ! lim "$W/probe"; then
    [ "$FAIL" = 0 ] || exit 1
    echo "SKIP: $G: a fork still succeeds under 'ulimit -u 1' here (root, or CAP_SYS_RESOURCE) — the verb rows cannot run (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "  ok axis 1: a fork fails under 'ulimit -u 1' on this host"

# ── setup — the CLI and LSP from this tree, a throwaway home and project ────────────────
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/b.err" && chmod +x "$W/cyrius" \
    || { echo "FAIL: $G: cbt/cyrius.cyr does not build"; tail -3 "$W/b.err"; exit 1; }
"$CC" < programs/cyrius-lsp.cyr > "$W/cyrius-lsp" 2> "$W/l.err" && chmod +x "$W/cyrius-lsp" \
    || { echo "FAIL: $G: programs/cyrius-lsp.cyr does not build"; tail -3 "$W/l.err"; exit 1; }
H="$W/home"; mkdir -p "$H/bin" "$W/p/src" "$W/x/src" "$W/t"
ln -s "$CC" "$H/bin/cycc"
printf '#!/bin/sh\nexit 0\n' > "$W/stubtool"; chmod +x "$W/stubtool"
cp "$W/stubtool" "$H/bin/cyrfmt"       # fmt's tool: present, so the verb gets as far as the spawn
printf 'fn main(): i64 { return 42; }\nvar r = main();\nsyscall(60, r);\n' > "$W/p/src/main.cyr"
printf 'fn  x( ) :i64{return 1;}\n' > "$W/p/bad.cyr"
printf 'let x: number = 1;\n' > "$W/p/t.ts"
printf 'stale js\n' > "$W/p/old.js"
# SIGCHLD ignored, as an exec'd program inherits it (bash and dash both pass `trap ''` on).
ign() { ( trap '' CHLD; exec "$@" ); }
# cyrius ($CLI, default the tree's) with an empty private TMPDIR per run; $1 = "lim" (under
# ulimit -u 1), "ign" (SIGCHLD ignored) or "free"
cy() {
    mode=$1; shift
    rm -rf "$W/t"; mkdir -p "$W/t"
    RC=0
    case $mode in
        lim) pre=lim ;;
        ign) pre=ign ;;
        *)   pre= ;;
    esac
    ( cd "$WD" && $pre env -i HOME="$H" PATH=/usr/bin:/bin TMPDIR="$W/t" CYRIUS_HOME="$H" CYRIUS_RESOLVED=1 \
        "${CLI:-$W/cyrius}" "$@" ) > "$W/out" 2>&1 || RC=$?
}
# named <row>: non-zero, and the fork failure named
named() {
    [ "$RC" -ne 0 ] || fail "$1: exited 0 under a process limit: $(head -2 "$W/out" | tr '\n' ' ')"
    grep -q 'fork failed' "$W/out" || fail "$1: the fork failure is not named: $(head -3 "$W/out" | tr '\n' ' ')"
}
left() { find "$W/t" -type f | sed "s|$W/t/||" | tr '\n' ' '; }

# ── axis 5 — control: no limit, the build works ─────────────────────────────────────────
WD="$W/p"
cy free build src/main.cyr out
[ "$RC" = 0 ] && [ -s "$W/p/out" ] || { echo "FAIL: $G: control: the unlimited build failed (rc $RC): $(head -3 "$W/out")"; exit 1; }
cp "$W/p/out" "$W/good"
echo "  ok axis 5: control — without the limit the same build succeeds ($(wc -c < "$W/good" | tr -d ' ') B)"

# ── axis 2 — every forking verb under the limit ─────────────────────────────────────────
x=$FAIL
cy lim build src/main.cyr out; named "build"
cmp -s "$W/p/out" "$W/good" || fail "build: the existing binary was replaced ($(wc -c < "$W/p/out" | tr -d ' ') B, was $(wc -c < "$W/good" | tr -d ' ') B)"
ls "$W/p" | grep -q '\.tmp\.' && fail "build: a temp output was left next to it: $(ls "$W/p" | grep '\.tmp\.' | tr '\n' ' ')"
[ -z "$(left)" ] || fail "build: files left in the CLI's private temp dir: $(left)"
cy lim build --target=js t.ts old.js; named "build --target=js"
[ "$(cat "$W/p/old.js")" = "stale js" ] || fail "build --target=js: the existing .js was replaced"
cy lim fmt --check bad.cyr; named "fmt --check (run_tool_vec)"
cy lim run src/main.cyr; named "run"
cy lim capacity src/main.cyr; named "capacity"
[ -z "$(left)" ] || fail "capacity: files left in the CLI's private temp dir: $(left)"
[ "$FAIL" = "$x" ] && echo "  ok axis 2a: build (old binary kept, no temp left), --target=js (old .js kept), fmt, run, capacity — each names the fork failure and exits non-zero"

x=$FAIL
# The cx toolchain, JIT-built (no cycc_cx / cxvm installed, sources present) and installed.
WD="$W/x"; printf '# placeholder\n' > "$W/x/src/main_cx.cyr"; mkdir -p "$W/x/programs"; printf '# placeholder\n' > "$W/x/programs/cxvm.cyr"
cp "$W/p/src/main.cyr" "$W/x/m.cyr"; printf 'not bytecode\n' > "$W/x/m.cyx"
cy lim build --target=cx m.cyr m.cyx; named "build --target=cx (the cycc_cx JIT build)"
cy lim run m.cyx; named "run x.cyx (the cxvm JIT build)"
cp "$W/stubtool" "$H/bin/cycc_cx"; cp "$W/stubtool" "$H/bin/cxvm"
cy lim build --target=cx m.cyr m.cyx; named "build --target=cx (cycc_cx installed)"
[ "$(cat "$W/x/m.cyx")" = "not bytecode" ] || fail "build --target=cx: the existing .cyx was replaced"
cy lim run m.cyx; named "run x.cyx (cxvm installed)"
rm -f "$H/bin/cycc_cx" "$H/bin/cxvm"
[ "$FAIL" = "$x" ] && echo "  ok axis 2b: the cx compiler and cxvm builds, --target=cx (old .cyx kept) and run .cyx — each names the fork failure"

x=$FAIL
WD="$W/x"; printf 'placeholder\n' > "$W/x/src/main.cyr"
cy lim self; named "self (_pulsar_raw_compile)"
mkdir -p "$W/x/.git/hooks" "$W/x/scripts/hooks"; printf '#!/bin/sh\n' > "$W/x/scripts/hooks/pre-commit"
cy lim hooks install; named "hooks install (sys_system)"
[ -f "$W/x/.git/hooks/pre-commit" ] && fail "hooks install: a hook was installed by a shell that never ran"
grep -q 'installed build-artifact pre-commit hook' "$W/out" && fail "hooks install: reported success"
[ "$FAIL" = "$x" ] && echo "  ok axis 2c: self and hooks install name the fork failure (no verdict, no hook)"

x=$FAIL
# distlib: a project with no [deps] (so nothing is hashed or vendored first, which would fork
# earlier) reaches the concurrent per-target compiles. Its own home: the stdlib snapshot the
# verify needs, and a stub for each cross compiler (it is checked for, never run — no fork succeeds).
DH="$W/dlhome"; mkdir -p "$DH/bin" "$DH/versions/$(cat VERSION)" "$W/dl/src"
ln -s "$CC" "$DH/bin/cycc"; cp "$W/stubtool" "$DH/bin/cycc_aarch64"; cp "$W/stubtool" "$DH/bin/cycc_riscv64"
cp -R lib "$DH/versions/$(cat VERSION)/lib"
printf '[package]\nname = "dlp"\nversion = "0.1.0"\ncyrius = "%s"\n\n[lib]\nmodules = ["src/lib.cyr"]\n' "$(cat VERSION)" > "$W/dl/cyrius.cyml"
printf 'fn dlp_one(): i64 { return 1; }\n' > "$W/dl/src/lib.cyr"
WD="$W/dl"; H0=$H; H=$DH
cy lim distlib; named "distlib (the sidecar verify's per-target compiles)"
H=$H0
grep -q 'sidecar verify: the compile for x86_64-linux never started' "$W/out" \
    || fail "distlib: the refusal does not give the fork as its reason: $(grep 'sidecar' "$W/out" | tail -1)"
grep -q 'does not compile' "$W/out" && fail "distlib: a compile that never started was reported as one that does not compile"
ls "$W/dl/dist" 2>/dev/null | grep -q '\.deps$' && fail "distlib: a sidecar was written for a verify that never ran"
[ "$FAIL" = "$x" ] && echo "  ok axis 2d: distlib's sidecar verify names each target's fork failure and refuses for that reason (no sidecar)"

# ── axis 3 — the LSP's diagnostics spawns ───────────────────────────────────────────────
x=$FAIL
LH="$W/lhome"; mkdir -p "$LH/.cyrius/bin" "$W/lone" "$W/proj" "$W/lhome2/.cyrius/bin"
cp "$W/stubtool" "$LH/.cyrius/bin/cycc"; cp "$W/stubtool" "$LH/.cyrius/bin/cyrius"
cp "$W/stubtool" "$W/lhome2/.cyrius/bin/cycc"   # cycc alone: the loose file takes the raw spawn
mkdir -p "$W/lsp2" && cp "$W/cyrius-lsp" "$W/lsp2/cyrius-lsp"   # no `cyrius` beside it either
printf 'var a = 1;\n' > "$W/lone/a.cyr"
printf '[package]\nname = "q"\n' > "$W/proj/cyrius.cyml"; printf 'var b = 1;\n' > "$W/proj/b.cyr"
msg() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c)" "$1"; }
{ msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
  msg '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file://'"$W/lone/a.cyr"'","languageId":"cyrius","version":1,"text":""}}}'
  msg '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file://'"$W/proj/b.cyr"'","languageId":"cyrius","version":1,"text":""}}}'
  msg '{"jsonrpc":"2.0","id":2,"method":"shutdown"}'; } > "$W/lsp.in"
( cd "$W/lone" && lim env -i HOME="$LH" PATH=/usr/bin:/bin "$W/cyrius-lsp" ) \
    < "$W/lsp.in" > "$W/lsp.out" 2> "$W/lsp.err" || true
( cd "$W/lone" && lim env -i HOME="$W/lhome2" PATH=/usr/bin:/bin "$W/lsp2/cyrius-lsp" ) \
    < "$W/lsp.in" > "$W/lsp2.out" 2> "$W/lsp2.err" || true
grep -q "could not start $W/lhome2/.cyrius/bin/cycc: fork failed" "$W/lsp2.err" \
    || fail "axis 3: the raw-cycc diagnostics spawn did not log its fork failure: $(grep -v '^\[cyrius-lsp\] /' "$W/lsp2.err" | tail -3 | tr '\n' ' ')"
# 6.7.16: a project's file spawns the CLI twice — `cyrius build --print-config` (its unit's
# configuration, issues/archived/2026-10-19-cyrius-lsp-compiles-an-include-fragment-alone.md) and the check — so
# three failures are named: those two, and the loose file's check
[ "$(grep -c "could not start $LH/.cyrius/bin/cyrius: fork failed" "$W/lsp.err")" = 3 ] \
    || fail "axis 3: the wrapper spawns (a project file's configuration read and check, a loose file's check) did not each log a fork failure: $(grep -c "could not start" "$W/lsp.err") logged"
grep -q '"id":2,' "$W/lsp.out" && grep -q '"id":2,' "$W/lsp2.out" \
    || fail "axis 3: the server did not answer shutdown after the failed spawns"
# 6.8.2: no limit, and a checker that is no program
mkdir -p "$W/lhome3/.cyrius/bin" "$W/lhome4/.cyrius/bin"
for t in lhome3/.cyrius/bin/cyrius lhome3/.cyrius/bin/cycc lhome4/.cyrius/bin/cycc; do printf 'no program\n' > "$W/$t"; chmod +x "$W/$t"; done
( cd "$W/lone" && env -i HOME="$W/lhome3" PATH=/usr/bin:/bin "$W/cyrius-lsp" ) < "$W/lsp.in" > "$W/lsp3.out" 2> "$W/lsp3.err" || true
( cd "$W/lone" && env -i HOME="$W/lhome4" PATH=/usr/bin:/bin "$W/lsp2/cyrius-lsp" ) < "$W/lsp.in" > "$W/lsp4.out" 2> "$W/lsp4.err" || true
NL3=$(grep -c "could not start $W/lhome3/.cyrius/bin/cyrius: not a program" "$W/lsp3.err" || true)
NL4=$(grep -c "could not start $W/lhome4/.cyrius/bin/cycc: not a program" "$W/lsp4.err" || true)
[ "$NL3" = 3 ] && [ "$NL4" -ge 1 ] \
    || fail "axis 3: a checker that is no program is not logged: the wrapper $NL3 time(s) (want 3), the raw cycc $NL4 (want 1 or more)"
grep -q '"id":2,' "$W/lsp3.out" && grep -q '"id":2,' "$W/lsp4.out" || fail "axis 3: the server did not answer shutdown after a checker that did not start"
[ "$FAIL" = "$x" ] && echo "  ok axis 3: both LSP diagnostics spawns log a fork that failed and a checker that did not start, and the server goes on"

# ── axis 6 — an inherited SIGCHLD ignore ────────────────────────────────────────────────
x=$FAIL
# Precondition: the exec'd program really starts with SIGCHLD (17, bit 16) ignored here.
sigign=$(ign grep '^SigIgn:' /proc/self/status | awk '{ print $2 }')
case $sigign in
    *[13579bdfBDF]????) ;;
    *) echo "FAIL: $G: axis 6: 'trap '' CHLD; exec' did not leave SIGCHLD ignored here (SigIgn $sigign) — the rows would test nothing"; exit 1 ;;
esac
WD="$W/p"
printf 'fn main(): i64 { return nope; }\nvar r = main();\n' > "$W/p/src/bad.cyr"
cp "$W/good" "$W/p/out"
cy ign build src/bad.cyr out
[ "$RC" -ne 0 ] || fail "axis 6: a failing compile exited 0 with SIGCHLD ignored: $(head -2 "$W/out" | tr '\n' ' ')"
grep -q "undefined variable 'nope'" "$W/out" && grep -q 'FAILED (compiler exit 1)' "$W/out" \
    || fail "axis 6: a failing compile was not judged on the compiler's own verdict: $(head -4 "$W/out" | tr '\n' ' ')"
cmp -s "$W/p/out" "$W/good" || fail "axis 6: a failing compile replaced the existing binary"
[ -z "$(left)" ] || fail "axis 6: files left in the CLI's private temp dir: $(left)"
rm -f "$W/p/out"
cy ign build src/main.cyr out
[ "$RC" = 0 ] && cmp -s "$W/p/out" "$W/good" \
    || fail "axis 6: a good build failed with SIGCHLD ignored (rc $RC) — the CLI did not make its children waitable: $(head -2 "$W/out" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok axis 6a: SIGCHLD ignored — the CLI resets it, so a good build succeeds and a failing one fails on the compiler's verdict (old binary kept)"

x=$FAIL
# The backstop: the same CLI with its start-up reset deleted, so wait4 really answers ECHILD.
sed '/^[ \t]*_cbt_children_waitable();/d' cbt/cyrius.cyr > "$W/noreset.cyr"
nd=$(( $(wc -l < cbt/cyrius.cyr) - $(wc -l < "$W/noreset.cyr") ))
[ "$nd" = 1 ] || fail "axis 6: expected to delete the one start-up _cbt_children_waitable() call in cbt/cyrius.cyr, deleted $nd"
"$CC" < "$W/noreset.cyr" > "$W/cyrius-noreset" 2> "$W/n.err" && chmod +x "$W/cyrius-noreset" \
    || { echo "FAIL: $G: the scratch CLI without the reset does not build"; tail -3 "$W/n.err"; exit 1; }
for src in src/bad.cyr src/main.cyr; do
    cp "$W/good" "$W/p/out"
    CLI="$W/cyrius-noreset" cy ign build "$src" out
    [ "$RC" -ne 0 ] || fail "axis 6 backstop ($src): exited 0 with no readable exit status: $(head -2 "$W/out" | tr '\n' ' ')"
    grep -q 'could not read the exit status of the compiler: wait failed (error 10)' "$W/out" \
        || fail "axis 6 backstop ($src): the unreadable status is not named: $(head -3 "$W/out" | tr '\n' ' ')"
    cmp -s "$W/p/out" "$W/good" || fail "axis 6 backstop ($src): the existing binary was replaced ($(wc -c < "$W/p/out" | tr -d ' ') B)"
    [ -z "$(left)" ] || fail "axis 6 backstop ($src): files left in the CLI's private temp dir: $(left)"
done
[ "$FAIL" = "$x" ] && echo "  ok axis 6b: backstop — without the reset, an unreadable exit status is named, the old binary kept and no temp left (never decoded as 'exited 0')"

# ── axis 7 — a program that will not start ──────────────────────────────────────────────
x=$FAIL
EH="$W/ehome"; mkdir -p "$EH/bin"
printf '#!/bin/sh\ncat > /dev/null\necho "no program"\n' > "$EH/bin/cycc"; chmod +x "$EH/bin/cycc"
printf 'syscall(60, 0);\n' > "$W/p/t.tcyr"
WD="$W/p"; H0=$H; H=$EH
cy free run src/main.cyr
[ "$RC" = 127 ] && grep -q "^error: could not start $W/t/.*/run (error 8)\$" "$W/out" \
    || fail "axis 7: run of a file that is no program: rc $RC (want 127), not named: $(head -2 "$W/out" | tr '\n' ' ')"
cy free test t.tcyr
[ "$RC" -ne 0 ] && grep -q "^error: could not start $W/t/.*/test_bin (error 8)\$" "$W/out" \
    || fail "axis 7: test of a file that is no program: rc $RC, not named: $(head -2 "$W/out" | tr '\n' ' ')"
for t in cxvm cyrfmt; do printf 'no program\n' > "$EH/bin/$t"; chmod +x "$EH/bin/$t"; done
printf 'not bytecode\n' > "$W/p/m.cyx"
cy free run m.cyx
[ "$RC" = 127 ] && grep -qxF "error: could not start $EH/bin/cxvm (error 8)" "$W/out" \
    || fail "axis 7: run x.cyx with a cxvm that is no program: rc $RC (want 127), not named: $(head -2 "$W/out" | tr '\n' ' ')"
cy free fmt --check bad.cyr
[ "$RC" = 127 ] && grep -qxF "error: could not start $EH/bin/cyrfmt (error 8)" "$W/out" \
    || fail "axis 7: fmt with a cyrfmt that is no program: rc $RC (want 127), not named: $(head -2 "$W/out" | tr '\n' ' ')"
H=$H0
[ "$FAIL" = "$x" ] && echo "  ok axis 7: a program, a cxvm and a tool that will not start are each named, with the error (rc 127)"

# 7b: the compiler. nostart <row> <file> <errno> <the other lines, joined by |>: rc 1, the file named, and no other word
x=$FAIL
nostart() {
    _rest=$({ grep -vxF "error: could not start $2 (error $3)" "$W/out" || true; } | sed 's/ *$//' | tr '\n' '|')
    if [ "$RC" != 1 ] || ! grep -qxF "error: could not start $2 (error $3)" "$W/out" || [ "$_rest" != "$4" ]; then
        fail "axis 7b: $1: rc $RC (want 1), or not named, or more said than '$4': $(head -4 "$W/out" | tr '\n' '|')"
    fi
    [ -z "$(left)" ] || fail "axis 7b: $1: files left in the CLI's private temp dir: $(left)"
}
NH="$W/nhome"; mkdir -p "$NH/bin"; H=$NH
for t in cycc cycc_cx; do printf 'no program\n' > "$NH/bin/$t"; chmod +x "$NH/bin/$t"; done
printf 'no program\n' > "$NH/bin/cycc_riscv64"          # there, without its execute bit
WD="$W/p"; cp "$W/good" "$W/p/out"
cy free build t.tcyr out; nostart build "$NH/bin/cycc" 8 'compile t.tcyr -> out [x86_64]|FAILED|'
cy free build --riscv64 t.tcyr out; nostart 'build --riscv64' "$NH/bin/cycc_riscv64" 13 'compile t.tcyr -> out [riscv64]|FAILED|'
cmp -s "$W/p/out" "$W/good" || fail "axis 7b: build: the existing binary was replaced"
cy free run t.tcyr; nostart run "$NH/bin/cycc" 8 ''
cy free check t.tcyr; nostart check "$NH/bin/cycc" 8 ''
cy free test t.tcyr; nostart 'test' "$NH/bin/cycc" 8 '  FAIL: t.tcyr (not compiled; see the error above)|'
cy free capacity --riscv64 t.tcyr; nostart capacity "$NH/bin/cycc_riscv64" 13 ''
cy free build --target=js t.ts old.js; nostart 'build --target=js' "$NH/bin/cycc" 8 'emit-js t.ts -> old.js [js]|FAIL|'
cy free build --target=cx t.tcyr m.cyx; nostart 'build --target=cx' "$NH/bin/cycc_cx" 8 'emit-cx t.tcyr -> m.cyx [cx]|FAIL|'
WD="$W/x"; rm -f "$NH/bin/cycc_cx"
cy free build --target=cx m.cyr m.cyx
nostart 'build --target=cx (the cycc_cx JIT build)' "$NH/bin/cycc" 8 'error: failed to build the cx compiler (cycc_cx) from src/main_cx.cyr|'
cy free self
nostart self "$NH/bin/cycc" 8 "=== Self-Hosting Check ===|error: self-host step 1 ($NH/bin/cycc, compiling src/main.cyr) could not be started (named above)|"
# the toolchain a project pins, which the CLI re-execs
mkdir -p "$NH/versions/9.9.9/bin" "$W/pin"; printf 'no program\n' > "$NH/versions/9.9.9/bin/cyrius"; chmod +x "$NH/versions/9.9.9/bin/cyrius"
printf '[package]\nname = "pinned"\nversion = "0.1.0"\ncyrius = "9.9.9"\n' > "$W/pin/cyrius.cyml"; cp "$W/p/t.tcyr" "$W/pin/a.cyr"
rm -rf "$W/t"; mkdir -p "$W/t"; RC=0
( cd "$W/pin" && env -i HOME="$NH" PATH=/usr/bin:/bin TMPDIR="$W/t" CYRIUS_HOME="$NH" "$W/cyrius" build a.cyr o ) > "$W/out" 2>&1 || RC=$?
nostart 'the pinned toolchain' "$NH/versions/9.9.9/bin/cyrius" 8 ''
H=$H0
[ "$FAIL" = "$x" ] && echo "  ok axis 7b: a compiler that will not start is named by build, run, check, test, capacity, --target=js, --target=cx, the cx JIT build and self, and so is a pinned toolchain; no exit status is quoted for it"

# 7c: every exec in cbt/, whole-line comments aside
x=$FAIL
grep -n 'sys_execve(' $(find cbt -name '*.cyr' | LC_ALL=C sort) | grep -v '^[^:]*:[0-9]*:[ \t]*#' > "$W/execs"
NX=$(grep -c . "$W/execs" || true)
[ "$NX" -ge 16 ] || fail "axis 7c: only $NX execs found in cbt/ (16 at 6.8.2) — the census has stopped seeing them"
grep -vE '_exec_failed\(sys_execve\(|sys_execve\("(/bin/sh|/usr/bin/env|/usr/bin/codesign)"|var (rrc|_se_rc) = sys_execve\(' "$W/execs" > "$W/bad" || true
[ -s "$W/bad" ] && { fail "axis 7c: an exec whose failure nobody names:"; sed 's/^/      /' "$W/bad"; }
[ "$FAIL" = "$x" ] && echo "  ok axis 7c: all $NX execs in cbt/ hand a failure on to be named"

[ "$FAIL" = 0 ] || exit 1
echo "PASS: $G (a failed fork is named by every forking verb and the LSP, nothing is replaced or left behind, and no wait status is decoded unwritten — an inherited SIGCHLD ignore included; a program, a tool or a compiler that will not start is named)"
