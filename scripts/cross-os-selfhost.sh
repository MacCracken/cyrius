#!/bin/sh
# Cross-OS self-host gate — run cycc's REAL self-host on real hardware for
# ONE target host and exit 0 iff it self-hosts BYTE-IDENTICAL. FAIL-LOUD:
# a compile failure or a non-identical fixpoint exits 1; a host that is
# genuinely unreachable exits 3 (UNREACHABLE — distinct so the gate can say
# "couldn't verify" vs "verified broken"; BOTH block a release — "not
# available" is never an excuse, that placebo IS the rot). There is NO skip.
#
# Invoked per host by `cyrius audit` (_cross_os_selfhost, cbt/commands/audit.cyr)
# via _co_run_sh so ssh/scp inherit the real environment (HOME +
# SSH_AUTH_SOCK). Also runnable standalone: `sh scripts/cross-os-selfhost.sh <host>`.
#
# ROBUSTNESS: `.local` (mDNS) lookups transiently fail (EAI_AGAIN) under load
# — e.g. after the long ecb operations, the later hosts' lookups failed and
# produced a FALSE "broken" verdict in the v6.0.45 bring-up. So we resolve the
# alias's HostName to an IP ONCE (with retries) and PIN every ssh/scp to that
# IP via -o HostName, so one flaky lookup mid-run cannot flip the verdict.
#
# Hosts (wired in ~/.ssh/config):
#   ecb          macOS arm64 (Apple Silicon)  — self-hosts; ad-hoc codesign REQUIRED (AMFI)
#   ach          macOS x86_64 (Intel)         — self-hosts; NO codesign (Intel runs
#                                                unsigned; `codesign -s -` rejects this
#                                                Mach-O AND mutates it with an
#                                                LC_CODE_SIGNATURE load command — which is
#                                                what produced the false v6.0.44
#                                                "x86-macOS doesn't self-host" retraction)
#   pi           Linux aarch64 (real ARM)      — NATIVE self-host (NOT the cross-compiler;
#                                                release.yml's "QEMU-only codegen diff"
#                                                excuse hid a real bug on real silicon)
#   rv           Linux riscv64 (Orange Pi RV2) — native self-host, since 6.8.1; the whole corpus since 6.8.2; since 6.8.4
#                                                it installs the release archive and works with it (GitHub has no such machine)
#   cass         Windows x86_64 (PE32+)        — self-host via cmd.exe (the default ssh
#                                                shell is PowerShell, which lacks `<`)
#   ecb-install  macOS arm64 packaging gate    — real install.sh -> cyrius build -> exit 42
# See CHANGELOG [6.0.45].
set -e
# 6.7.9 — the self-host it runs rebuilds cycc and the cx compiler from src/ here: an inherited
# CYRIUS_BOUNDS / CYRIUS_POISON would self-host a bounds-checked / poison-mode compiler
# (gate row E4, tests/gates/frontend/bounds_mode_checked.sh). CHANGELOG [6.7.9]
# 6.7.10 — CYRIUS_COVERAGE too: an inherited execution-coverage mode would instrument (or, with no
# CYRIUS_COVERAGE_FILE, refuse) every compile below. CHANGELOG [6.7.10]
# 6.7.20 — CYRIUS_DCE and CYRIUS_PIE too, the two other compile() modes that change what cycc
# emits: an inherited one built a compacted / position-independent compiler. CHANGELOG [6.7.20]
# 6.8.8 — CYRIUS_RELEASE too: an inherited 0 builds src/main.cyr plain, over its `#release`. CHANGELOG [6.8.8]
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE

HOST="${1:?usage: cross-os-selfhost.sh <ecb|ach|pi|rv|cass|ecb-install> [tcyr-subdir]}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
[ -x build/cycc ] || { echo "ERROR: build/cycc missing (run bootstrap first)"; exit 1; }

# ── v6.6.6: PER-RUN STAGING, LOCAL **AND** REMOTE ────────────────────────────
# WHY: this script used ~40 FIXED staging names — /tmp/_co_* on the build host, ~/_cyaud
# on the POSIX targets and a fixed _cyaud under C:\cyrius-tests on cass. Two runs at once
# therefore overwrote each other's cross-compilers and each other's remote checkouts, and the
# pre-run `rm -rf ~/_cyaud` could delete a LIVE run's tree mid-compile. That is the whole
# reason CLAUDE.md once said "run cross-os-selfhost.sh ONE host at a time" — a documented
# workaround standing in for a fix. The names below are private to this run on BOTH
# sides, so a second run (another worktree, a CI matrix on one runner, the four hosts in
# parallel) cannot collide. CHANGELOG [6.6.6]
CO_TMP=$(mktemp -d "${TMPDIR:-/tmp}/cyrius-co.XXXXXX") && [ -d "$CO_TMP" ] || {
  echo "ERROR: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# Alphanumeric + underscore only: this lands in a Windows directory name and in an
# unquoted cmd.exe argument.
RUNID="$$_$(basename "$CO_TMP" | sed 's/.*\.//' | tr -cd 'A-Za-z0-9')"
RD="_cyaud_$RUNID"                 # POSIX targets: ~/$RD
WRD="C:\\cyrius-tests\\$RD"        # cass, cmd.exe form
WRDS="/cyrius-tests/$RD"           # cass, scp form
WLT="_lt_$RUNID.exe"               # cass lib-test binary — per-run so the reap below
                                   # cannot kill another run's child by image name.
WLO="_lto_$RUNID.txt"              # cass lib-test stdout / stderr captures (6.6.11) — inside
WLE="_lte_$RUNID.txt"              # $WRD, so a green run's cleanup takes them with it.

# Local scratch always goes; the remote staging dir goes only on a GREEN run, because
# every failure message here points at files inside it (cass's _cl*.txt, the r1/r2 pair).
# The cass reap targets THIS run's image name only: a `timeout`-ed ssh kills the local
# end and leaves the remote test running, and that child holds a lock on the directory.
_co_cleanup() {
  _corc=$?
  rm -rf "$CO_TMP"
  if [ -n "${SSHO:-}" ]; then
    if [ "$HOST" = cass ]; then
      ssh $SSHO cass "cmd /c \"taskkill /F /IM $WLT\"" >/dev/null 2>&1 || true
    fi
    if [ "$_corc" = 0 ]; then
      case "$HOST" in
        cass)        ssh $SSHO cass "cmd /c \"rmdir /s /q $WRD\"" >/dev/null 2>&1 || true ;;
        ecb-install) ssh $SSHO ecb  "rm -rf ~/$RD"                >/dev/null 2>&1 || true ;;
        ecb|ach|pi|rv) ssh $SSHO "$HOST" "rm -rf ~/$RD"             >/dev/null 2>&1 || true ;;
      esac
    else
      echo "  (remote staging kept for inspection on $HOST: $RD — delete it when done)"
    fi
  fi
  exit "$_corc"
}
trap _co_cleanup EXIT

# v6.6.6 (review fix on the per-run staging above): unique names removed the COLLISION and
# introduced an ACCUMULATION. A RED run deliberately KEEPS its remote staging dir so the paths
# in the failure messages still exist — and with a per-run name, every failed run leaves a new
# one that nothing ever reclaims, where the old fixed name self-limited the host to a single
# stale tree. Each tree holds the extracted src+lib+tests bundle and two ~1.5 MB compilers,
# and pi has the small disk.
#
# ⚠ REAPED BY AGE, NEVER BY COUNT. "keep the newest N" is precisely the shape that can delete
# a LIVE run's tree — the defect the per-run names just fixed (the old pre-run
# `rm -rf ~/_cyaud` could delete a running build mid-compile), reintroduced with extra steps
# as soon as two runs go in parallel, which is the whole point of this change. A cross-OS leg
# takes minutes, so a staging dir untouched for two hours is finished by definition, and the
# newest failure is kept for as long as anyone is likely to look at it.
# Best-effort in every arm: a reap that fails must never fail the gate.
_co_reap_stale() {
  case "$1" in
    cass)
      ssh $SSHO cass "Get-ChildItem -Path 'C:\\cyrius-tests' -Directory -Filter '_cyaud_*' | Where-Object { \$_.LastWriteTime -lt (Get-Date).AddHours(-2) } | Remove-Item -Recurse -Force" >/dev/null 2>&1 || true
      ;;
    *)
      # -maxdepth/-mmin/`-exec … +` are POSIX-find and present on macOS's BSD find too;
      # `exit 0` because find returns non-zero if a directory vanishes under it (another
      # run's own cleanup), which is not this script's problem.
      ssh $SSHO "$1" 'find "$HOME" -maxdepth 1 -type d -name "_cyaud_*" -mmin +120 -exec rm -rf {} + 2>/dev/null; exit 0' >/dev/null 2>&1 || true
      ;;
  esac
}

# Cross-OS LIB-TEST (v6.0.75; a STANDING release gate since v6.3.43 — release-gate.sh step 4
# passes "crossos"; since 6.7.12 the hosts in CO_FULL_HOSTS below run the whole corpus). Arg 2
# (or $CYRIUS_CROSS_OS_LIBTEST) is a SUBDIRECTORY of tests/tcyr
# (v6.5.11; it was a filename prefix, `vr01_`): AFTER the cycc self-host passes on this host,
# every `tests/tcyr/<subdir>/**.tcyr` is compiled by the freshly-built NATIVE host cycc and run
# on the real hardware — catching stdlib breakage (a syscall the target does not translate, an
# ABI/byte-order bug) that no Linux run can see. tests/tcyr/crossos/ is the curated cross-host
# subset (cass's PE leg included); CYRIUS_CROSS_OS_FULL=1 runs the whole corpus. It bundles from
# THIS repo + scp's, so it does NOT depend on the host having a current checkout. Fail-loud: a
# lib-test failure, a missing subdir, or a remote that ran a different count exits 1.
LIBTEST="${2:-${CYRIUS_CROSS_OS_LIBTEST:-}}"
# 6.7.12: CYRIUS_CROSS_OS_FULL=1 alone runs the lib-test too. It used to need an arg 2 as well,
# so `CYRIUS_CROSS_OS_FULL=1 sh scripts/cross-os-selfhost.sh cass` — the documented command —
# self-hosted and ran no test at all (the bundle carried no tests/tcyr). CHANGELOG [6.7.12]
if [ -z "$LIBTEST" ] && [ "${CYRIUS_CROSS_OS_FULL:-0}" = "1" ]; then LIBTEST="crossos"; fi
# 6.7.12 — THE FULL CORPUS BY DEFAULT ON THE HOSTS THAT PASS IT (D8, the user, 2026-10-15: "ecb /
# ach / pi full corpus now, cass when its triage reaches zero"). When a lib-test runs and
# CYRIUS_CROSS_OS_FULL is UNSET, a host on this list runs every tests/tcyr .tcyr instead of the
# subset arg 2 names. The policy lives HERE, not in scripts/release-gate.sh, so release-gate step 4
# and `cyrius audit --internal=platform-check` (the same `cross-os-selfhost.sh <host> crossos` call,
# tests/gates/toolchain/audit_platform_check_matches_release_gate.sh) cannot disagree. A host joins
# when its full run is at zero failures — a known failure here turns every release gate red.
# CYRIUS_CROSS_OS_FULL=0 forces the subset. Measured (issues/2026-10-12-cass-full-corpus-failures-
# untriaged.md): at 7f57e532 (589 tcyr) pi 589/589, ecb and ach 585/589, cass 563/589; after the
# 6.7.12 windows lane's triage (590 tcyr) pi 590/590, ecb and ach 589/590 — platform/pwd_grp.tcyr,
# lib/pwd.cyr + lib/grp.cyr parsing Darwin's uid -2 as 0, fixed in the same release, so ecb and ach
# are on the list — and cass 589/590 — stdlib/result_stdlib.tcyr, two filed PE defects (open is -1
# for every failure; a failed ReadFile reads as EOF). CHANGELOG [6.7.12]
# 6.7.14 — CASS JOINS: those two are fixed (the PE read / write / open / seek reroutes answer
# -errno through GetLastError), and cass ran the whole corpus at zero failures — 627 / 627 on the
# platform lane's tree, CYRIUS_CROSS_OS_FULL=1. All four hosts run the full corpus now.
# CHANGELOG [6.7.14]
# 6.8.2 — RV JOINS: its compiler has every emitter, so it compiles the whole corpus. In 6.8.1 it ran the files that
# compiled, a list derived here with a floor of its own. CHANGELOG [6.8.2]
CO_FULL_HOSTS="ecb ach pi cass rv"
if [ -n "$LIBTEST" ] && [ -z "${CYRIUS_CROSS_OS_FULL+x}" ]; then
  case " $CO_FULL_HOSTS " in
    *" $HOST "*) CYRIUS_CROSS_OS_FULL=1 ;;
  esac
fi

# The ssh-config alias for this job (ecb-install reuses the ecb host).
ALIAS="$HOST"
case "$HOST" in ecb-install) ALIAS=ecb ;; esac

# Resolve ALIAS's HostName -> IP, retrying transient mDNS failures. Exit 3
# (UNREACHABLE) if it never resolves. Then pin all ssh/scp to that IP.
HN=$(ssh -G "$ALIAS" 2>/dev/null | awk '/^hostname /{print $2; exit}')
[ -n "$HN" ] || HN="$ALIAS"
IP=""
i=0
while [ "$i" -lt 6 ]; do
  # Prefer IPv4: mDNS returns IPv6 (incl. the UNUSABLE fe80:: link-local,
  # which fails plain ssh with "Invalid argument") in nondeterministic order
  # via `getent hosts` — that flaked the cass leg of the v6.0.47 run. Fall
  # back to `getent hosts` only if the host has no IPv4.
  IP=$(getent ahostsv4 "$HN" 2>/dev/null | awk '{print $1; exit}')
  [ -n "$IP" ] || IP=$(getent hosts "$HN" 2>/dev/null | awk '{print $1; exit}')
  [ -n "$IP" ] && break
  i=$((i + 1)); sleep 2
done
[ -n "$IP" ] || { echo "UNREACHABLE: $ALIAS ($HN did not resolve after retries)"; exit 3; }
# Connect to the pinned IP but verify the host key under the configured
# hostname (known_hosts is keyed by $HN, not the IP) — without HostKeyAlias
# the IP-pin fails BatchMode with "Host key verification failed".
# RemoteCommand=none + RequestTTY=no override any per-host `RemoteCommand`/
# `RequestTTY force` directive in ~/.ssh/config (e.g. an ecb test setup that
# cd's into a working dir + execs a login shell) — those conflict with the
# gate passing its own command and fail with "Cannot execute command-line
# and remote command" (exit 255). The gate cd's to its own _cyaud dir anyway.
SSHO="-o ConnectTimeout=20 -o BatchMode=yes -o HostName=$IP -o HostKeyAlias=$HN -o RemoteCommand=none -o RequestTTY=no"

# Linux-side seed + source bundle (shared by the self-host cases; harmless for
# ecb-install, which builds its own tarball). Built from clean source so what
# we verify is what we ship.
cat src/main.cyr | ./build/cycc > "$CO_TMP"/_co_l && chmod +x "$CO_TMP"/_co_l
# cx Release C (v6.4.20): a portable-.cyx fixture, built once with the LOCAL
# cx bytecode compiler (cycc_cx), shipped to every host. Each self-host leg
# rebuilds cxvm with the just-self-hosted NATIVE cycc and runs this .cyx —
# proving cxvm's per-host guest-syscall translation actually works (exit 42 IFF
# the guest write() returned its byte count, i.e. the 0x70 syscall path fired).
# A green cxvm-that-halts is the placebo CLAUDE.md warns about, so the fixture
# EXERCISES real work, not just a halt. programs/cxvm.cyr rides the bundle
# (its includes lib/string.cyr + lib/alloc.cyr are already in `lib`).
# v6.4.32: upgraded to also exercise the cx SIMD path — local-array frame
# addressing (ELOAD_LOCAL_ADDR + the EFLLOAD/EFLSTORE regalloc unification),
# f64v_add (per-lane fadd), and f64v_sqrt (the new cxvm fsqrt opcode 0x68).
# A green leg now means the cx SIMD emitters + frame fix run on that host's
# native cxvm, not just that a write halts. (Text output length 10, not 9.)
cat src/main_cx.cyr | ./build/cycc > "$CO_TMP"/_co_ccx && chmod +x "$CO_TMP"/_co_ccx
printf 'fn main(): i64 { var A[24]; var B[16]; var R[16]; store64(&A + 0, f64_from(10)); store64(&A + 8, f64_from(20)); store64(&B + 0, f64_from(3)); store64(&B + 8, f64_from(4)); f64v_add(&R, &A, &B, 2); if (f64_to(load64(&R + 0)) != 13) { return 1; } if (f64_to(load64(&R + 8)) != 24) { return 2; } store64(&A + 0, f64_from(9)); store64(&A + 8, f64_from(16)); f64v_sqrt(&R, &A, 2); if (f64_to(load64(&R + 0)) != 3) { return 3; } if (f64_to(load64(&R + 8)) != 4) { return 4; } var w = syscall(1, 1, "cx-simd-ok\\n", 10); if (w == 10) { return 42; } return 5; }\nvar e = main();\nsyscall(60, e);\n' > "$CO_TMP"/_co_cx.cyr
cat "$CO_TMP"/_co_cx.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cx.cyx
# 6.6.11 B08 (J5a): the cx THREAD fixture — lib/thread.cyr on each host's native cxvm must exit
# 255 (one bit per check; the probe is tests/gates/toolchain/stdlib_modules_self_sufficient.sh's
# axis-7 probe). Until 6.7.14 cxvm passed an unknown guest syscall to the HOST kernel, so a
# SYS_FUTEX that thread.cyr's `#ifndef CYRIUS_TARGET_CX` guards let through was EFAULT on Linux
# (invisible) and SIGSYS on Darwin (measured with the guards removed: ecb and ach exit 140); since
# 6.7.14's D55 cxvm answers it -38 on every host without reaching the kernel. The local gate holds
# it with an instrumented cxvm; this fixture runs the thread module on each host's own cxvm — and
# with it the D55 dispatch. CHANGELOG [6.6.11] [6.7.14]
cat > "$CO_TMP"/_co_cxt.cyr <<'CXT'
include "lib/thread.cyr";
var _t7_cell = 0;
fn _t7_body(arg): i64 { _t7_cell = arg; return 0; }
fn main(): i64 {
    alloc_init();
    var s = 0;
    var m = mutex_new();
    mutex_lock(m);
    mutex_unlock(m);
    if (m != 0) { s = s + 1; }
    # _threads_active stays 0: the failure returns BEFORE the Linux spawn path arms the heap
    # lock (lib/atomic.cyr) or asks cxvm for an mmap — it does not merely fail by accident there.
    if (thread_create(&_t7_body, 9) == 0 && _t7_cell == 0 && _threads_active == 0) { s = s + 2; }
    if (thread_create_detached(&_t7_body, 9) == 0 && _t7_cell == 0 && _threads_active == 0) { s = s + 4; }
    if (THREADS_CONCURRENT == 0) { s = s + 8; }
    var ch = chan_new(2);
    if (chan_try_send(ch, 5) == 0 && chan_send(ch, 6) == 0 && chan_try_send(ch, 7) == 0 - 2) { s = s + 16; }
    if (chan_try_recv(ch) == 5 && chan_recv(ch) == 6) { s = s + 32; }
    chan_close(ch);
    if (chan_try_send(ch, 1) == 0 - 1 && chan_recv(ch) == 0) { s = s + 64; }
    if (gettid() == 1) { s = s + 128; }
    return s;
}
var r = main();
syscall(60, r);
CXT
cat "$CO_TMP"/_co_cxt.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cxt.cyx
# 6.7.15 — the cx HOST-DISPATCH fixture (tests/fixtures/cx_host_dispatch.cyr, which
# tests/gates/codegen/cx_host_dispatch.sh runs locally): raw x86-Linux getpid / getppid / close /
# kill / dup / lseek / sched_yield / fork / exit_group, open's flags, fcntl's status flags and the
# path calls (mkdir / stat — the struct cxvm refills at the x86-Linux offsets from Darwin's — /
# symlink / readlink / rename / unlink / rmdir; the path calls answered -38 until 6.7.15) and dup2's
# self-dup (dup2(1, 1) answered -22 on pi's cxvm until 6.7.15: the host's sys_dup2 issued dup3) and a
# failure's errno (6.7.16: ecb's and ach's cxvm answered Darwin's ELOOP -62 / ENOTEMPTY -66 for -40 / -39,
# so the fixture exited 13 there; cxvm maps a Darwin errno back now) and F_GETFL's O_LARGEFILE (6.7.16's
# D29: pi's, ecb's and ach's cxvm dropped it, exit 10) and a /dev listing with small buffers (6.7.16:
# ecb's cxvm repeated devfs entries — 953 names for 635 with 200 bytes — exit 17). Each
# host's own cxvm must exit 77 — every row with x86_64 Linux's answer — and cass's 78, the PE routes'
# answers (-38 where the PE peer has only a stub). Until 6.7.15 cxvm handed the guest's number to the
# host compiler's renumbering: on pi a guest lseek ran getxattr and fork ran close (the parent took
# the child branch), on ecb kill ran lseek and getppid / dup / lseek / exit_group died of SIGSYS.
# CHANGELOG [6.7.15] [6.7.16]
cat tests/fixtures/cx_host_dispatch.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cxh.cyx
# 6.7.16 — kill's signal on a Mac's cxvm (issues/archived/2026-10-18-cxvm-macos-kill-signal-numbers-unmapped.md,
# the filed repro verbatim): the guest's kill(getpid(), 10) is x86_64 Linux's SIGUSR1, and cxvm on ecb /
# ach must deliver Darwin's SIGUSR1 (30): status 158. Until 6.7.16 the number went as it was and 10 is
# Darwin's SIGBUS ("Bus error: 10", status 138). CHANGELOG [6.7.16]
cat > "$CO_TMP"/_co_cxs.cyr <<'CXS'
# kill(getpid(), 10): x86_64 Linux's SIGUSR1 (default action: terminate).
var p = syscall(39);
syscall(62, p, 10);
syscall(60, 0);
CXS
# 6.7.16 — the cx CROSSOS leg (issues/archived/2026-10-18-cx-crossos-rows-on-a-windows-host-miss-tmp-and-eacces.md,
# issues/archived/2026-10-18-cx-audit-walk-fifo-getdents-mknodat-refused.md): four crossos files, built once with
# the local cycc_cx, run on each host's own cxvm, each from its own empty directory, and must exit 0
# printing `<N> passed, 0 failed`, N their cx assertion count less the rows they name as not run.
# Only a Windows host's cxvm names any (6.7.16's D28: a row whose call has no route there prints
# `not run: this host has no <call> route`): open_flags_per_target 3 and atomic_write_temp_exclusive 1
# (readlink, is_symlink's rows), audit_walk_fifo 6 (getdents64, fork, mknodat). No runner ran these
# files on a host's cxvm before (cx_crossos_rows_run.sh runs them on the x86_64 Linux one, and
# wine's Z:\tmp hid the /tmp class): until 6.7.16 cass's cxvm read 9 / 10, 6 / 44 and 2 / 22
# passed, and audit_walk_fifo read 2 / 8 on every POSIX host's. CHANGELOG [6.7.16]
# 6.7.20 (D16, issues/archived/2026-12-12-cx-guest-has-no-environment-on-macos-and-windows-hosts.md): the two
# environment files run on every host's cxvm too — a guest sees cxvm's own environment, so its getenv
# and env_block answer there (until 6.7.20 ecb's, ach's and cass's cxvm served none: getenv_environment
# read 1 / 3 and env_block_matches_getenv 0 / 3 there) — and path_which_rules (CO_CXP) on the POSIX
# hosts' cxvm, its live path_which("sh") among them. On cass's cxvm it is named as not run, with the
# reason: a guest's path_which keeps Linux's PATH rules on a Windows host and answers 0 there (6.7.20's
# a6 — the host's PATH holds `;`-separated drive paths, no `/`-absolute entry, and cxvm serves no stat,
# the hit test, nor any exec), and the file's fixtures live under /tmp, which a Windows host's cxvm
# refuses (a11). tests/gates/codegen/cx_guest_environment.sh E11 holds a6's rows (wine). Every run sets
# CYRIUS_TEST_ENV=1, as check.sh's suite runner does: a Windows host's variable is `Path`, which getenv
# finds as Windows looks a name up but the block holds under that name. CHANGELOG [6.7.20]
# 6.7.20 (a11, CYRIUS-2026-0055): cx_guest_system_roots runs on every host's cxvm — a Windows host's
# refuses each Linux system root a guest's stdlib opens (cass's base cxvm read a planted C:\etc\passwd
# as the guest's passwd), a POSIX host's reaches its own, and getrandom answers on all four.
# 6.7.20 (a7, issues/archived/2026-12-07-zero-initialised-globals-are-written-into-the-file.md): globals_zero_memory_only
# runs on every host's cxvm — a .cyx (format version 2) carries its zero globals' size, not their bytes, and each
# host's cxvm reserves that tail and reads it zero (the file was 1,242,644 B, 125,820 B now).
# 6.7.21 (D3's review): async_relay_moves_back_only_files runs on the POSIX hosts' cxvm (CO_CXP) — a guest
# has no fstat, so async_relay_once's move-back refuses a source whose SEEK_END lies before its position,
# and Darwin's character devices answer 0 there: ecb's and ach's cxvm moved /dev/zero and /dev/urandom
# "back" (the helper answered 1, the relay's tail lost) until 6.7.21. A Windows host has no /dev, so
# cass's cxvm names the file as not run.
# 6.7.22 (a16): sys_clock_monotonic runs on every host's cxvm — its clocks are the host's: the CPU-time
# clocks (2, 3) are cxvm's CPU time on pi and ecb, and -22 on ach and cass, which have no route to one and
# name those two rows as not run; an id Linux has no clock for is -22 on all four. Until
# 6.7.22 every host's cxvm answered its uptime for all of them.
# 6.7.22 (a12): atomic_write_flush_answer runs on every host's cxvm — on cass a guest must read a refused
# flush (NUL's) as -22; it was -1, a failure, and its file_write_atomic would have kept the old file.
CO_CXW="pe_open_failure_errno open_flags_per_target atomic_write_temp_exclusive audit_walk_fifo getenv_environment env_block_matches_getenv cx_guest_system_roots atomic_write_flush_answer globals_zero_memory_only sys_clock_monotonic"
CO_CXP="path_which_rules async_relay_moves_back_only_files"
for _f in $CO_CXW $CO_CXP; do cat tests/tcyr/crossos/$_f.tcyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_cxw_$_f.cyx; done
# 6.8.2: a guest's command line and its stdin, on every host's cxvm: `cxvm _co_cxa.cyx one "two words"` with `ab` on
# stdin exits 43. 1 a wrong count, 2 a wrong argument, 3 argv(argc()) not 0, 4 stdin is not the caller's. Through 6.8.1
# cxvm read the program itself from stdin and gave a guest no arguments.
cat > "$CO_TMP"/_co_cxa.cyr <<'CXA'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
fn main(): i64 {
    args_init();
    if (argc() != 3) { return 1; }
    if (streq(argv(1), "one") == 0 || streq(argv(2), "two words") == 0) { return 2; }
    if (argv(3) != 0) { return 3; }
    var b[8];
    if (sys_read(0, &b, 2) != 2 || load8(&b) != 97 || load8(&b + 1) != 98) { return 4; }
    return 43;
}
var r = main();
syscall(60, r);
CXA
cat "$CO_TMP"/_co_cxa.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cxa.cyx
# _co_cxa_judge HOST RC
_co_cxa_judge() {
  [ "$2" = 43 ] && { echo "  cx crossos: $1 a guest gets its arguments and its caller's stdin"; return 0; }
  echo "SELFHOST_FAIL: $1 — cxvm _co_cxa.cyx one \"two words\" exited $2 (want 43; 1 argc, 2 argv, 3 argv past the last, 4 stdin). NOT SELFHOST_OK."
  exit 1
}
# _co_n_cx FILE [skip] — the assertion lines a cx build of FILE compiles (`#ifdef` / `#ifndef
# CYRIUS_TARGET_<X>` nest, `#else` flips the innermost; cx_crossos_rows_run.sh's n_tgt). An
# `assert_skip(` line is not an assertion (6.7.21): with a second argument `skip`, the count is of
# those lines instead.
_co_n_cx() {
  awk -v t=CYRIUS_TARGET_CX -v want="${2:-real}" '
      /^[[:space:]]*#ifdef[[:space:]]/  { d++; on[d] = ($2 == t); next }
      /^[[:space:]]*#ifndef[[:space:]]/ { d++; on[d] = ($2 != t); next }
      /^[[:space:]]*#else/  { on[d] = !on[d]; next }
      /^[[:space:]]*#endif/ { d--; next }
      /^[[:space:]]*assert(_[a-z]+)?\(/ {
          sk = ($0 ~ /^[[:space:]]*assert_skip\(/)
          if ((want == "skip") != sk) next
          a = 1; for (i = 1; i <= d; i++) if (!on[i]) a = 0; if (a) n++ }
      END { print n + 0 }' "$1"
}
# _co_cxw_notrun HOST FILE — the rows FILE names as not run on HOST's cxvm (6.7.16's D28).
_co_cxw_notrun() {
  case "$1:$2" in
    cass:open_flags_per_target) echo 3 ;;
    cass:atomic_write_temp_exclusive) echo 1 ;;
    cass:audit_walk_fifo) echo 6 ;;
    ach:sys_clock_monotonic|cass:sys_clock_monotonic) echo 2 ;;
    *) echo 0 ;;
  esac
}
# _co_cxw_judge HOST FILES — each file's run (fetched to $CO_TMP/_cxw_HOST/) exited 0, named exactly the
# not-run rows HOST expects, and printed `<N> passed, 0 failed (<N> total)` — or, for a file whose cx
# build compiles K `assert_skip(` rows (6.7.21), `<N> passed, 0 failed, <K> skipped (<N+K> total)`.
_co_cxw_judge() {
  _cb=0
  for _f in $2; do
    _o="$CO_TMP/_cxw_$1/_cxw_$_f.out"
    _rc=$(tr -d '\r ' < "$CO_TMP/_cxw_$1/_cxw_$_f.rc" 2>/dev/null || true)
    _all=$(_co_n_cx tests/tcyr/crossos/$_f.tcyr)
    _sk=$(_co_n_cx tests/tcyr/crossos/$_f.tcyr skip)
    _nr=$(tr -d '\r' < "$_o" 2>/dev/null | grep -c '^  not run: this host has no [a-z0-9_]* route: ' || true)
    _wnr=$(_co_cxw_notrun "$1" "$_f")
    _sum=$(tr -d '\r' < "$_o" 2>/dev/null | tail -1 || true)
    _n=$((_all - _wnr))
    _want="$_n passed, 0 failed ($_n total)"
    [ "$_sk" = 0 ] || _want="$_n passed, 0 failed, $_sk skipped ($((_n + _sk)) total)"
    if [ "$_rc" = 0 ] && [ "$_nr" = "$_wnr" ] && [ "$_sum" = "$_want" ]; then
      echo "  cx crossos: $1 $_f — $_sum, $_nr not run"
    else
      echo "  cx crossos FAIL: $1 $_f — exit '$_rc', '$_sum', $_nr not run (want '$_want', $_wnr not run)"
      tr -d '\r' < "$_o" 2>/dev/null | grep -E 'FAIL|not run' | head -6 | sed 's/^/      /' || true
      _cb=1
    fi
  done
  [ "$_cb" = 0 ] || { echo "SELFHOST_FAIL: $1 — the cx crossos leg FAILED (the crossos files on its cxvm). NOT SELFHOST_OK."; exit 1; }
}
# _co_cxw_posix HOST — on ecb / ach / pi / rv, with the cxvm the leg built in ~/$RD.
_co_cxw_posix() {
  for _f in $CO_CXW $CO_CXP; do scp -q $SSHO "$CO_TMP"/_cxw_$_f.cyx "$1:~/$RD/"; done
  ssh $SSHO "$1" "cd ~/$RD && for f in $CO_CXW $CO_CXP; do rm -rf _cxw_\$f && mkdir _cxw_\$f && (cd _cxw_\$f && _r=0; CYRIUS_TEST_ENV=1 ../cxvm < ../_cxw_\$f.cyx > ../_cxw_\$f.out 2>&1 || _r=\$?; echo \$_r > ../_cxw_\$f.rc); done" || true
  mkdir -p "$CO_TMP/_cxw_$1"
  for _f in $CO_CXW $CO_CXP; do scp -q $SSHO "$1:~/$RD/_cxw_$_f.out" "$1:~/$RD/_cxw_$_f.rc" "$CO_TMP/_cxw_$1/" || true; done
  _co_cxw_judge "$1" "$CO_CXW $CO_CXP"
  scp -q $SSHO "$CO_TMP"/_co_cxa.cyx "$1:~/$RD/"
  _car=0; ssh $SSHO "$1" "cd ~/$RD && printf ab | ./cxvm _co_cxa.cyx one 'two words'" || _car=$?
  _co_cxa_judge "$1" "$_car"
}
# _co_cxw_cass — on cass, with the cxvm.exe the leg built under C:\cyrius-tests\$RD (cmd /v reads the
# exit code; `2> err &`, never `2>nul &`, which corrupts the redirect).
_co_cxw_cass() {
  for _f in $CO_CXW; do scp -q $SSHO "$CO_TMP"/_cxw_$_f.cyx "cass:$WRDS"/_cxw_$_f.cyx; done
  for _f in $CO_CXW; do
    ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && mkdir _cxw_'"$_f"' && cd _cxw_'"$_f"' && set CYRIUS_TEST_ENV=1&& ..\cxvm.exe < ..\_cxw_'"$_f"'.cyx > ..\_cxw_'"$_f"'.out 2> ..\_cxw_'"$_f"'.err & (echo !errorlevel!)> ..\_cxw_'"$_f"'.rc"' || true
  done
  mkdir -p "$CO_TMP/_cxw_cass"
  for _f in $CO_CXW; do scp -q $SSHO "cass:$WRDS/_cxw_$_f.out" "cass:$WRDS/_cxw_$_f.rc" "$CO_TMP/_cxw_cass/" || true; done
  _co_cxw_judge cass "$CO_CXW"
  # a .bat: cass's ssh shell is PowerShell, which cuts a line at an inner quote and answers 1 for any exit code but 0
  printf ab > "$CO_TMP"/_co_cxa.in
  printf '@echo off\r\ncd /d C:\\cyrius-tests\\%s\r\ncxvm.exe _co_cxa.cyx one "two words" < _co_cxa.in\r\n(echo %%errorlevel%%)> _co_cxa.rc\r\n' "$RD" > "$CO_TMP"/_co_cxa.bat
  rm -f "$CO_TMP"/_co_cxa.rc
  scp -q $SSHO "$CO_TMP"/_co_cxa.cyx "$CO_TMP"/_co_cxa.in "$CO_TMP"/_co_cxa.bat "cass:$WRDS/"
  ssh $SSHO cass 'cmd /c C:\cyrius-tests\'"$RD"'\_co_cxa.bat' || true
  scp -q $SSHO "cass:$WRDS/_co_cxa.rc" "$CO_TMP/" || true
  _car=$(tr -d '\r ' < "$CO_TMP"/_co_cxa.rc 2>/dev/null || echo none)
  _co_cxa_judge cass "$_car"
  for _f in $CO_CXP; do
    echo "  cx crossos: cass $_f — not run: CO_CXP's rows need a POSIX host — path_which_rules: a guest's path_which keeps Linux's PATH rules on a Windows host and answers 0 there (6.7.20's a6: no /-absolute PATH entry, no stat route), and its fixtures' /tmp is refused there (a11); async_relay_moves_back_only_files: /dev/zero and /dev/urandom, which a Windows host has not"
  done
}
cat "$CO_TMP"/_co_cxs.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cxs.cyx
# tests/win: v6.0.71 callptr→real-Win64 regression (cass leg). tests/tcyr +
# lib/assert.cyr only ride along when the lib-test fallback is triggered.
#
# ⛔ v6.5.11: THIS TAR IS PART OF THE CORPUS CONTRACT. It shipped tests/tcyr but not the
# inputs some of those tests read, so four tests could not pass off-host no matter how
# healthy the platform was — and they were being counted as PLATFORM failures:
#   programs/vidya.cyr  ← include'd by tcyr/compiler/large_input.tcyr,
#                          tcyr/compiler/large_source.tcyr,
#                          tcyr/frontend/preprocessor_past_cap.tcyr
#   tests/fixtures/     ← tcyr/frontend/include_quote_comment.tcyr
#   tests/data/         ← tcyr/text/unicode_normconf.tcyr
# That is 4 of the 23 CYRIUS_CROSS_OS_FULL=1 failures on ecb: a PACKAGING bug, not a
# portability gap. If you add a corpus test that reads a file, its input belongs here —
# a missing input is indistinguishable from a broken port in the failure list.
if [ -n "$LIBTEST" ]; then
  tar czf "$CO_TMP"/_co.tgz src lib cbt cyrius.cyml tests/win tests/tcyr tests/fixtures tests/data VERSION programs/cxvm.cyr programs/vidya.cyr programs/cyrius-lsp.cyr programs/cyriusly.cyr
else
  tar czf "$CO_TMP"/_co.tgz src lib cbt cyrius.cyml tests/win VERSION programs/cxvm.cyr programs/cyrius-lsp.cyr programs/cyriusly.cyr
fi

# ── 6.7.10 (P5-B): EXECUTION COVERAGE ON THE HARDWARE ─────────────────────────────────────────
# `cyrius coverage --exec` builds every .tcyr and every exec program with CYRIUS_COVERAGE=1, runs
# each, and reads the dump the program appends when it exits. Linux runs it locally, and so does the
# Windows arm under wine (tests/gates/toolchain/coverage_exec_cli.sh). Only these legs RUN what the
# hardware alone has:
#   - the Darwin open flags (0x209) and arm64 Mach-O's 2->5 / 1->4 / 3->6 rows;
#   - the `_cov_tail` line in the two Mach-O forks, which do not run on Linux;
#   - real-ARM aarch64;
#   - Windows' CreateFileW with FILE_APPEND_DATA on NTFS.
# Each leg runs the host's NATIVE CLI and native cycc from a staged home (bin/ + lib/; the fixture's
# [deps] stdlib resolves from that lib/). It uses two copies of tests/fixtures/coverage_exec, with
# its t.tcyr.in renamed t.tcyr:
#   X1  `coverage --exec=programs/ok_test.cyr -v` -> rc 0 and `Functions executed: 5/7 (71%)`, with
#       sh_d and `shapes` the only misses. sh_c counts only through t.tcyr, which leaves by falling
#       off its top level (the fork's `_cov_tail`). ok_test leaves by `syscall(SYS_EXIT, …)` inside
#       a fn (the exit hook).
#   X2  `[coverage] exec` alone, no flag -> rc 1, `FAIL: programs/bad_test.cyr (exit 1)` named, the
#       report still printed.
# The per-run temp dir must be empty afterwards.
# pi runs X2 over `programs/*_test.cyr`. asm_test.cyr's `svc #0` exit_group(94) is an aarch64-LINUX
# exit, so there it must read "exited 0 but left no coverage record". ecb, ach and cass name
# ok_test and bad_test only. asm_test's asm carries Linux syscall numbers: on arm64 macOS the call
# number is whatever x16 holds, on x86_64 macOS 231 has no syscall class, and on Windows `syscall`
# is NT system call 0xE7 with whatever the argument registers hold. None of that is run on the
# hardware.
# A miss fails the leg by name (SELFHOST_FAIL: <host> — coverage --exec). CHANGELOG [6.7.10]

# _co_cov_stage <exec list> — $CO_TMP/_co_cov.tgz: _cov1/ (the fixture) and _cov2/ (the fixture with
# `[coverage] exec = <exec list>` appended).
_co_cov_stage() {
  rm -rf "$CO_TMP/_cov1" "$CO_TMP/_cov2" "$CO_TMP/_co_cov.tgz"
  for _cd in _cov1 _cov2; do
    cp -R tests/fixtures/coverage_exec "$CO_TMP/$_cd" \
      && mv "$CO_TMP/$_cd/tests/tcyr/t.tcyr.in" "$CO_TMP/$_cd/tests/tcyr/t.tcyr" || return 1
  done
  printf '\n[coverage]\nexec = %s\n' "$1" >> "$CO_TMP/_cov2/cyrius.cyml" \
    && (cd "$CO_TMP" && tar czf _co_cov.tgz _cov1 _cov2)
}

# _co_cov_posix <host> <cli> <cc> [<cc's other name>…] — X1 and X2 on ecb / ach / pi. The home is
# ~/$RD/_covh: bin/cyrius (<cli>), bin/cycc (<cc>, plus a copy under each other name; arm64 macOS's
# CLI asks for cycc_aarch64) and lib/. TMPDIR is a fresh ~/$RD/_covt. Each run is its own ssh, so
# a wrong exit code never hides the output: _COV_RC1 / _COV_RC2 hold the two exit codes,
# _COV_LEFT what the temp dir still holds, and the outputs come back to $CO_TMP for
# _co_cov_check. Fails only when the staging fails.
_co_cov_posix() {
  _ch=$1; _ccli=$2; _ccc=$3; shift 3
  _cextra=""
  for _cn in "$@"; do _cextra="$_cextra && cp $_ccc _covh/bin/$_cn"; done
  _crun='D=$(cd .. && pwd) && TMPDIR="$D/_covt" CYRIUS_HOME="$D/_covh" CYRIUS_RESOLVED=1 "$D/_covh/bin/cyrius" coverage'
  scp -q $SSHO "$CO_TMP"/_co_cov.tgz "$_ch:~/$RD/" \
    && ssh $SSHO "$_ch" "cd ~/$RD && rm -rf _covh _covt _cov1 _cov2 && mkdir -p _covh/bin _covt && cp $_ccli _covh/bin/cyrius && cp $_ccc _covh/bin/cycc$_cextra && cp -R lib _covh/lib && tar xzf _co_cov.tgz" \
    || { echo "  coverage: the home or the fixture could not be staged on $_ch"; return 1; }
  _COV_RC1=0; ssh $SSHO "$_ch" "cd ~/$RD/_cov1 && $_crun"' --exec=programs/ok_test.cyr -v > ../_cov1.out 2> ../_cov1.err' || _COV_RC1=$?
  _COV_RC2=0; ssh $SSHO "$_ch" "cd ~/$RD/_cov2 && $_crun"' > ../_cov2.out 2> ../_cov2.err' || _COV_RC2=$?
  _COV_LEFT=$(ssh $SSHO "$_ch" "cd ~/$RD && ls -A _covt") || _COV_LEFT="(the temp dir could not be listed)"
  rm -f "$CO_TMP"/_cov1.out "$CO_TMP"/_cov1.err "$CO_TMP"/_cov2.out "$CO_TMP"/_cov2.err
  scp -q $SSHO "$_ch:~/$RD/_cov1.out" "$_ch:~/$RD/_cov1.err" "$_ch:~/$RD/_cov2.out" "$_ch:~/$RD/_cov2.err" "$CO_TMP/" 2>/dev/null || true
  return 0
}

# _co_js <host> <cli> <cc> [<cc's other name>…] — `cyrius build --target=js` with no target
# selector, on ecb / ach / pi (6.7.16). The home is ~/$RD/_jsh: bin/cyrius (<cli>) and bin/cycc
# (<cc>, plus a copy under each other name — arm64 macOS's CLI runs cycc_aarch64). On arm64 macOS
# the js arm refused the filed repro ("runs this host's cycc, not the compiler another target
# selector chose", rc 1): its predicate was `current_cc() == _cc`, and the default compiler there
# is cycc_aarch64 (issues/archived/2026-10-19-macos-arm64-cli-refuses-target-js-with-no-selector.md).
#   J1  the filed repro verbatim (`const x: number = 1;` / `console.log(x);` -> out.js): rc 0 and
#       the 29 bytes `const x = 1;\nconsole.log(x);\n`.
#   J2  `--aarch64 --target=js`: rc 1, 6.7.12's D20 line, no output written.
#   J3  (6.8.2) `run --target=cx`: exit 21, from cxvm. The home has neither cycc_cx nor cxvm, and _jsw shows this tree's
#       src/, programs/ and lib/, so the CLI builds both there first. On arm64 macOS it did not sign them, and the system
#       killed each.
#   J4  (6.8.2) `run --target=js`: rc 1, by name; through 6.8.1 it ran a program of this host.
# tests/gates/toolchain/emit_js_per_host_fork.sh axis 6 evaluates the predicate per host.
# Names each miss; 0 when both rows hold. CHANGELOG [6.7.16]
_co_js() {
  _jh=$1; _jcli=$2; _jcc=$3; shift 3
  _jextra=""
  for _jn in "$@"; do _jextra="$_jextra && cp $_jcc _jsh/bin/$_jn"; done
  ssh $SSHO "$_jh" "cd ~/$RD && rm -rf _jsh _jsw && mkdir -p _jsh/bin _jsw && cp $_jcli _jsh/bin/cyrius && cp $_jcc _jsh/bin/cycc$_jextra" \
    || { echo "  js: the home could not be staged on $_jh"; return 1; }
  _jrun='D=$(cd .. && pwd) && CYRIUS_HOME="$D/_jsh" CYRIUS_RESOLVED=1 "$D/_jsh/bin/cyrius" build'
  _JRC1=0; ssh $SSHO "$_jh" "cd ~/$RD/_jsw && printf 'const x: number = 1;\nconsole.log(x);\n' > x.ts && $_jrun"' --target=js x.ts out.js > ../_js1.out 2>&1' || _JRC1=$?
  _JRC2=0; ssh $SSHO "$_jh" "cd ~/$RD/_jsw && $_jrun"' --aarch64 --target=js x.ts out2.js > ../_js2.out 2>&1' || _JRC2=$?
  _JGOT=$(ssh $SSHO "$_jh" "cd ~/$RD/_jsw && printf 'const x = 1;\nconsole.log(x);\n' > want.js && if cmp -s out.js want.js; then printf SAME; else printf DIFF; fi; [ -e out2.js ] && printf OUT2; true") || _JGOT="(could not read)"
  _JD20=$(ssh $SSHO "$_jh" "cd ~/$RD && grep -cxF 'error: --aarch64 and --target=js select two emit targets; pass one' _js2.out || true") || _JD20=0
  _jbad=0
  [ "$_JRC1" = 0 ] || { echo "  js J1 ($_jh): the filed repro exited $_JRC1 (want 0): $(ssh $SSHO "$_jh" "head -3 ~/$RD/_js1.out" 2>/dev/null | tr '\n' ' ')"; _jbad=1; }
  case "$_JGOT" in
    SAME*) ;;
    *) echo "  js J1 ($_jh): out.js is not the 29 bytes 'const x = 1;\\nconsole.log(x);\\n' ($_JGOT; ~/$RD/_jsw/out.js)"; _jbad=1 ;;
  esac
  [ "$_JRC2" = 1 ] || { echo "  js J2 ($_jh): --aarch64 --target=js exited $_JRC2 (want 1)"; _jbad=1; }
  [ "$_JD20" = 1 ] || { echo "  js J2 ($_jh): no D20 line ('--aarch64 and --target=js select two emit targets; pass one')"; _jbad=1; }
  case "$_JGOT" in *OUT2*) echo "  js J2 ($_jh): out2.js was written"; _jbad=1 ;; esac
  _jcli2='D=$(cd .. && pwd) && CYRIUS_HOME="$D/_jsh" CYRIUS_RESOLVED=1 "$D/_jsh/bin/cyrius"'
  _JRC3=0; ssh $SSHO "$_jh" "cd ~/$RD/_jsw && ln -s ../src ../programs ../lib . && printf '#ifdef CYRIUS_TARGET_CX\nsyscall(60, 21);\n#endif\nsyscall(60, 20);\n' > t.cyr && $_jcli2"' run --target=cx t.cyr > ../_js3.out 2>&1' || _JRC3=$?
  _JRC4=0; ssh $SSHO "$_jh" "cd ~/$RD/_jsw && $_jcli2"' run --target=js t.cyr > ../_js4.out 2>&1' || _JRC4=$?
  _JN4=$(ssh $SSHO "$_jh" "cd ~/$RD && grep -c '^error: run: cyrius has nothing that runs what --target=js builds' _js4.out || true") || _JN4=0
  [ "$_JRC3" = 21 ] || { echo "  js J3 ($_jh): run --target=cx exited $_JRC3 (want 21; 20 is a program of the host): $(ssh $SSHO "$_jh" "grep error ~/$RD/_js3.out | head -3" 2>/dev/null | tr '\n' ' ')"; _jbad=1; }
  { [ "$_JRC4" = 1 ] && [ "$_JN4" = 1 ]; } || { echo "  js J4 ($_jh): run --target=js exited $_JRC4 (want 1, by name)"; _jbad=1; }
  [ "$_jbad" = 0 ] && echo "  js on $_jh: J1 the filed repro rc 0, out.js the 29 bytes; J2 --aarch64 --target=js rc 1 by D20's line, nothing written; J3 run --target=cx 21, with cycc_cx and cxvm built there; J4 run --target=js refused"
  return "$_jbad"
}

# 6.8.5: a program outside a project finds the installed library, on every host. Through 6.8.4 the macOS and Windows
# compilers read no store slot, and the README's first program stopped with `cannot open include file: lib/string.cyr`.
# The home is this leg's own, ~/$RD/_olh/.cyrius (bin/ and versions/<VERSION>/lib), never the machine's ~/.cyrius, and
# the directory the program is run from is empty:
#   O1  `cyrius run` of it with HOME alone: its line, rc 0
#   O2  the same with CYRIUS_HOME alone
#   O3  a CYRIUS_HOME that names nothing beside the good HOME: rc 1, the file named; never HOME's copy
# _co_outside <host> <cli> <cc> [<cc's other name>...]: ecb, ach, pi and rv. Names each miss.
# tests/gates/toolchain/include_fallback_every_host.sh holds the rest of the rule (Windows under wine). CHANGELOG [6.8.5]
CO_OLV=$(sed -n 's/^var _VERSION_TOOLCHAIN *= *"\(.*\)";.*/\1/p' src/version_str.cyr)
printf 'include "lib/string.cyr"\n\nfn main() {\n    println("Hello from Cyrius");\n    return 0;\n}\n' > "$CO_TMP"/_olp.cyr
_co_outside() {
  _oh=$1; _ocli=$2; _occ=$3; shift 3
  _oextra=""
  for _on in "$@"; do _oextra="$_oextra && cp $_occ _olh/.cyrius/bin/$_on"; done
  scp -q $SSHO "$CO_TMP"/_olp.cyr "$_oh:~/$RD/" \
    && ssh $SSHO "$_oh" "cd ~/$RD && rm -rf _olh _ole && mkdir -p _olh/.cyrius/bin _olh/.cyrius/versions/$CO_OLV _ole && cp $_ocli _olh/.cyrius/bin/cyrius && cp $_occ _olh/.cyrius/bin/cycc$_oextra && cp -R lib _olh/.cyrius/versions/$CO_OLV/lib" \
    || { echo "  outside a project: the home could not be staged on $_oh"; return 1; }
  _orun='D=$(cd .. && pwd) && env -i PATH=/usr/bin:/bin'
  _ORC1=0; _OUT1=$(ssh $SSHO "$_oh" "cd ~/$RD/_ole && $_orun"' HOME="$D/_olh" "$D/_olh/.cyrius/bin/cyrius" run ../_olp.cyr 2> ../_ol1.err') || _ORC1=$?
  _ORC2=0; _OUT2=$(ssh $SSHO "$_oh" "cd ~/$RD/_ole && $_orun"' CYRIUS_HOME="$D/_olh/.cyrius" "$D/_olh/.cyrius/bin/cyrius" run ../_olp.cyr 2> ../_ol2.err') || _ORC2=$?
  _ORC3=0; _OUT3=$(ssh $SSHO "$_oh" "cd ~/$RD/_ole && $_orun"' HOME="$D/_olh" CYRIUS_HOME="$D/_olnone" "$D/_olh/.cyrius/bin/cycc" < ../_olp.cyr 2>&1 > /dev/null') || _ORC3=$?
  _OLEFT=$(ssh $SSHO "$_oh" "ls -A ~/$RD/_ole") || _OLEFT="(could not be listed)"
  _obad=0
  [ "$_ORC1 $_OUT1" = "0 Hello from Cyrius" ] || { echo "  outside a project O1 ($_oh): HOME alone: rc $_ORC1, '$_OUT1' (want 0, 'Hello from Cyrius'; ~/$RD/_ol1.err)"; _obad=1; }
  [ "$_ORC2 $_OUT2" = "0 Hello from Cyrius" ] || { echo "  outside a project O2 ($_oh): CYRIUS_HOME alone: rc $_ORC2, '$_OUT2' (want 0, 'Hello from Cyrius'; ~/$RD/_ol2.err)"; _obad=1; }
  case "$_ORC3 $_OUT3" in
    "1 "*"cannot open include file: lib/string.cyr"*) ;;
    *) echo "  outside a project O3 ($_oh): a CYRIUS_HOME that names nothing: rc $_ORC3, '$_OUT3' (want 1 and 'cannot open include file: lib/string.cyr')"; _obad=1 ;;
  esac
  [ -z "$_OLEFT" ] || { echo "  outside a project ($_oh): the directory is not empty any more: $_OLEFT"; _obad=1; }
  [ "$_obad" = 0 ] && echo "  outside a project on $_oh: the installed library is found by HOME and by CYRIUS_HOME; a wrong CYRIUS_HOME fails and names the file"
  return "$_obad"
}
# _co_outside_cass <the home with bin\cyrius.exe and bin\cycc.exe>: O1 (USERPROFILE for HOME), O2, O3, and O4: a
# USERPROFILE with a space and letters outside ASCII. A .bat, for cass's ssh shell is PowerShell; `chcp 65001`, so that
# cmd reads the name as the UTF-8 it is written in.
_co_outside_cass() {
  {
    printf '@echo off\r\nchcp 65001 > nul\r\nset R=C:\\cyrius-tests\\%s\r\nset V=%s\r\n' "$RD" "$CO_OLV"
    printf 'set U=%%R%%\\_olh Ж ä\r\nset HOME=\r\nset TEMP=%%R%%\\wtmp\r\nset TMP=%%R%%\\wtmp\r\n'
    printf 'mkdir "%%U%%\\.cyrius\\bin" & mkdir "%%U%%\\.cyrius\\versions\\%%V%%" & mkdir %%R%%\\_ole\r\n'
    printf 'copy /y %%R%%\\%s\\bin\\cyrius.exe "%%U%%\\.cyrius\\bin" > nul\r\ncopy /y %%R%%\\%s\\bin\\cycc.exe "%%U%%\\.cyrius\\bin" > nul\r\n' "$1" "$1"
    printf 'xcopy /e /i /q /y %%R%%\\lib "%%U%%\\.cyrius\\versions\\%%V%%\\lib" > nul\r\nxcopy /e /i /q /y "%%U%%" %%R%%\\_olh > nul\r\n'
    printf 'cd /d %%R%%\\_ole\r\n'
    printf 'set CYRIUS_HOME=\r\nset USERPROFILE=%%R%%\\_olh\r\n%%R%%\\_olh\\.cyrius\\bin\\cyrius.exe run ..\\_olp.cyr > ..\\_ol1.out 2> ..\\_ol1.err\r\n(echo %%errorlevel%%)> ..\\_ol1.rc\r\n'
    printf 'set CYRIUS_HOME=%%R%%\\_olh\\.cyrius\r\nset USERPROFILE=%%R%%\\_olnone\r\n%%R%%\\_olh\\.cyrius\\bin\\cyrius.exe run ..\\_olp.cyr > ..\\_ol2.out 2> ..\\_ol2.err\r\n(echo %%errorlevel%%)> ..\\_ol2.rc\r\n'
    printf 'set CYRIUS_HOME=%%R%%\\_olnone\r\nset USERPROFILE=%%R%%\\_olh\r\n%%R%%\\_olh\\.cyrius\\bin\\cycc.exe < ..\\_olp.cyr 2> ..\\_ol3.out > nul\r\n(echo %%errorlevel%%)> ..\\_ol3.rc\r\n'
    printf 'set CYRIUS_HOME=\r\nset USERPROFILE=%%U%%\r\n"%%U%%\\.cyrius\\bin\\cyrius.exe" run ..\\_olp.cyr > ..\\_ol4.out 2> ..\\_ol4.err\r\n(echo %%errorlevel%%)> ..\\_ol4.rc\r\n'
    printf 'dir /b /a > ..\\_ol5.out\r\n'
  } > "$CO_TMP"/_ol.bat
  scp -q $SSHO "$CO_TMP"/_olp.cyr "$CO_TMP"/_ol.bat "cass:$WRDS/" || { echo "  outside a project: could not be staged on cass"; return 1; }
  ssh $SSHO cass 'cmd /c C:\cyrius-tests\'"$RD"'\_ol.bat' > /dev/null 2>&1 || true
  rm -f "$CO_TMP"/_ol[1-5].*
  for _of in _ol1.out _ol1.rc _ol2.out _ol2.rc _ol3.out _ol3.rc _ol4.out _ol4.rc _ol5.out; do scp -q $SSHO "cass:$WRDS/$_of" "$CO_TMP/" 2> /dev/null || true; done
  _ogot() { printf '%s %s' "$(tr -d '\r ' < "$CO_TMP/_ol$1.rc" 2> /dev/null || echo none)" "$(tr -d '\r' < "$CO_TMP/_ol$1.out" 2> /dev/null || true)"; }
  _obad=0
  for _on in 1 2 4; do
    [ "$(_ogot $_on)" = "0 Hello from Cyrius" ] || { echo "  outside a project O$_on (cass): '$(_ogot $_on)' (want '0 Hello from Cyrius'; $WRD\\_ol$_on.err)"; _obad=1; }
  done
  case "$(_ogot 3)" in
    "1 "*"cannot open include file: lib/string.cyr"*) ;;
    *) echo "  outside a project O3 (cass): a CYRIUS_HOME that names nothing: '$(_ogot 3)' (want 1 and 'cannot open include file: lib/string.cyr')"; _obad=1 ;;
  esac
  { [ -e "$CO_TMP/_ol5.out" ] && [ ! -s "$CO_TMP/_ol5.out" ]; } || { echo "  outside a project (cass): the directory is not empty any more, or was not listed: $(head -3 "$CO_TMP/_ol5.out" 2> /dev/null | tr -d '\r' | tr '\n' ' ')"; _obad=1; }
  [ "$_obad" = 0 ] && echo "  outside a project on cass: the installed library is found by USERPROFILE (a name outside ASCII too) and by CYRIUS_HOME; a wrong CYRIUS_HOME fails and names the file"
  return "$_obad"
}

# _co_cov_check <host> <X2's `Corpus runs:` tail> [<a second X2 FAIL line, as a prefix>] — grades
# the X1 / X2 runs that _co_cov_posix or the cass leg made: their exit codes (_COV_RC1 must be 0,
# _COV_RC2 1), the temp dir left empty (_COV_LEFT), and their output, pulled back to $CO_TMP (CRs
# dropped for cass). It names each miss and, on any miss, shows the outputs.
_co_cov_check() {
  _cbad=0
  for _cf in _cov1.out _cov1.err _cov2.out _cov2.err; do
    if [ -f "$CO_TMP/$_cf" ]; then tr -d '\r' < "$CO_TMP/$_cf" > "$CO_TMP/$_cf.u"
    else echo "  coverage: $1 left no $_cf"; : > "$CO_TMP/$_cf.u"; _cbad=1; fi
  done
  [ "$_COV_RC1" = 0 ] || { echo "  coverage X1: exit $_COV_RC1 (want 0)"; _cbad=1; }
  [ "$_COV_RC2" = 1 ] || { echo "  coverage X2: exit $_COV_RC2 (want 1)"; _cbad=1; }
  [ -z "$_COV_LEFT" ] || { echo "  coverage: the runs left temp files behind: $(printf '%s' "$_COV_LEFT" | tr '\n' ' ')"; _cbad=1; }
  grep -qxF '  Functions executed: 5/7 (71%)  [execution coverage — entered at least once by a corpus run]' "$CO_TMP/_cov1.out.u" \
    || { echo "  coverage X1: no 'Functions executed: 5/7 (71%)' (sh_a sh_b sh_inl sh_gen from ok_test, sh_c from t.tcyr)"; _cbad=1; }
  grep -qxF '  Corpus runs: 2 (1 .tcyr, 1 program(s)), 0 failed' "$CO_TMP/_cov1.out.u" \
    || { echo "  coverage X1: no 'Corpus runs: 2 (1 .tcyr, 1 program(s)), 0 failed'"; _cbad=1; }
  _cun=$(sed -n '/^-- Unexecuted (/,$p' "$CO_TMP/_cov1.out.u" | grep '^  src/' | tr '\n' ';')
  [ "$_cun" = '  src/shapes.cyr: sh_d;  src/shapes.cyr: shapes;' ] \
    || { echo "  coverage X1: -v must list exactly sh_d and shapes as unexecuted, got '$_cun'"; _cbad=1; }
  grep -qxF '  FAIL: programs/bad_test.cyr (exit 1)' "$CO_TMP/_cov2.err.u" \
    || { echo "  coverage X2: bad_test.cyr's exit 1 is not named ('  FAIL: programs/bad_test.cyr (exit 1)')"; _cbad=1; }
  if [ -n "${3:-}" ]; then
    grep -qF "$3" "$CO_TMP/_cov2.err.u" || { echo "  coverage X2: no '$3'"; _cbad=1; }
  fi
  grep -qxF "  Corpus runs: $2" "$CO_TMP/_cov2.out.u" && grep -q '^  Functions executed: 5/7 (71%)' "$CO_TMP/_cov2.out.u" \
    || { echo "  coverage X2: the report was not printed in full (want 'Corpus runs: $2' and 5/7 executed)"; _cbad=1; }
  grep -q '^error: coverage --exec: [0-9]* of [0-9]* corpus run(s) failed' "$CO_TMP/_cov2.err.u" \
    || { echo "  coverage X2: no closing error naming the failed runs"; _cbad=1; }
  if [ "$_cbad" != 0 ]; then
    echo "  -- X1 ($1) --"; grep -E '^  (FAIL|Functions|Corpus|exec:)|^error' "$CO_TMP/_cov1.out.u" "$CO_TMP/_cov1.err.u" | sed 's/^[^:]*://; s/^/      /' | head -12
    echo "  -- X2 ($1) --"; grep -E '^  (FAIL|Functions|Corpus|exec:)|^error' "$CO_TMP/_cov2.out.u" "$CO_TMP/_cov2.err.u" | sed 's/^[^:]*://; s/^/      /' | head -12
  else
    echo "  coverage --exec on $1: X1 5/7 executed (rc 0); X2 rc 1, bad_test's exit 1 named, Corpus runs: $2"
  fi
  return "$_cbad"
}

# _co_cass_defender — on a failed cass coverage step, what Windows Defender holds against this run's
# directory. The instrumented runs build unsigned PE binaries under wcov (covx_bin.exe, test_bin.exe),
# and Defender's ML engine quarantines such files: that reads as a 0-byte file or "cannot execute",
# which looks like a compiler bug and is not one (CLAUDE.md, cass). Best-effort and diagnostic only —
# it prints, and never changes the verdict. CHANGELOG [6.7.10]
_co_cass_defender() {
  echo "  coverage: Windows Defender's threats naming $RD (Get-MpThreat; none listed = nothing of this run's held):"
  { ssh $SSHO cass "Get-MpThreat | Where-Object { (\$_.Resources -join ' ') -like '*$RD*' } | Select-Object -Property ThreatName,Resources | Format-List" 2>&1 \
      | tr -d '\r' | sed '/^ *$/d; s/^/      /' | head -20; } || true
  return 0
}

# ── 6.7.16: cyrius-lsp ON THE MAC HARDWARE ───────────────────────────────────────────────────────
# The server read HOME, CYRIUS_HOME and its children's environment from /proc/self/environ and its
# own path from /proc/self/exe, and macOS has no /proc: under an editor's launcher it logged `cycc
# not found — diagnostics disabled` and published an empty list for a file with an error
# (issues/archived/2026-10-19-cyrius-lsp-absent-from-macos-and-reads-proc.md). It reads them through the
# stdlib now (getenv; lib/io.cyr's env_block; argv(0) + fcntl(F_GETPATH) on macOS). Each Mac leg
# builds the server with the host's own native cycc (ad-hoc signed on ecb, which kills an unsigned
# binary) and drives it over JSON-RPC — initialize, didOpen of _lspp/e.cyr (a one-line syntax error,
# in a project with its own cyrius.cyml), shutdown, exit — under `env -i` with PATH=/usr/bin:/bin,
# which lacks every throwaway bin directory:
#   L1  HOME = a throwaway whose .cyrius/bin holds the host's cycc and native CLI (no ~/.cyrius is
#       read: ach has none). The server is run from outside that bin/: it must answer initialize,
#       log `found cycc: <HOME>/.cyrius/bin/cycc`, and publish exactly one error diagnostic on
#       e.cyr, `unexpected ';'`.
#   L2  no HOME at all; the server is that bin/'s cyrius-lsp, run by its absolute path: it finds the
#       same cycc as its own sibling (argv(0) + F_GETPATH) and publishes the same diagnostic.
#   L3  HOME = a throwaway whose .cyrius/bin/cyrius is a stub that reports its own HOME and PATH as
#       an `error:` line: the published message must carry the server's HOME and PATH, so the
#       wrapper child got the server's environment (it ran with none on macOS).
#   L4  L1's HOME, a project _lspf whose entry src/main.cyr includes a.cyr, b.cyr and d.cyr, d.cyr
#       with an error: opening the clean fragment b.cyr publishes on it ONE Information note,
#       exactly `checked as part of src/main.cyr, which has 1 error in another file` — a host unit
#       names no target selector. On x86_64 macOS the host target is also a selectable one, and the
#       note read `(CYRIUS_MACHO=1)` (the tools lane's review, 6.7.16; that mutant -> L4 RED on ach).
# A miss fails the leg by name (LSP_FAIL: <host>), with the server's log. Mutations (measured
# 6.7.16, each leg run from a scratch copy of the tree): the 6.7.15 programs/cyrius-lsp.cyr (the
# /proc reads) -> L1, L2 and L3 RED on ecb and on ach, every log `cycc not found — diagnostics
# disabled`; `_lsp_envp` answering 0 -> L3 alone RED on ecb (the stub saw no HOME). CHANGELOG [6.7.16]

# _co_lsp_msg <json> — one Content-Length-framed message.
_co_lsp_msg() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c | tr -d ' ')" "$1"; }

# _co_lsp <host> <compile command> <cc> <cli> [<cc's other name>…] — stage, build and run L1-L4 on
# <host> (from ~/$RD, where <cc> and <cli> already are), pulling the outputs back to $CO_TMP. Fails
# only when the staging or the build fails; _co_lsp_check grades.
_co_lsp() {
  _lh=$1; _lcmd=$2; _lcc=$3; _lcli=$4; shift 4
  _lx=""
  for _ln in "$@"; do _lx="$_lx && cp $_lcc _lsph/.cyrius/bin/$_ln"; done
  _lsg=""
  [ "$_lh" = ecb ] && _lsg=" && codesign -s - -f _lsp"
  _LRP=$(ssh $SSHO "$_lh" "cd ~/$RD && pwd") && [ -n "$_LRP" ] || { echo "  lsp: ~/$RD on $_lh could not be resolved"; return 1; }
  rm -rf "$CO_TMP/_lspst" && mkdir -p "$CO_TMP/_lspst/_lspp" || return 1
  printf '[package]\nname = "lspleg"\nversion = "0.1.0"\n' > "$CO_TMP/_lspst/_lspp/cyrius.cyml"
  printf 'fn f(): i64 {\n    return 1 +;\n}\nvar r = f();\n' > "$CO_TMP/_lspst/_lspp/e.cyr"
  printf '#!/bin/sh\necho "error:e.cyr:1:1: stub-env HOME=[$HOME] PATH=[$PATH]" >&2\nexit 1\n' > "$CO_TMP/_lspst/_lspstub"
  mkdir -p "$CO_TMP/_lspst/_lspf/src" || return 1
  printf '[package]\nname = "lspfrag"\nversion = "0.1.0"\n\n[build]\nentry = "src/main.cyr"\n' > "$CO_TMP/_lspst/_lspf/cyrius.cyml"
  printf 'include "src/a.cyr"\ninclude "src/b.cyr"\ninclude "src/d.cyr"\nsyscall(60, total_b());\n' > "$CO_TMP/_lspst/_lspf/src/main.cyr"
  printf 'var shared_x = 40;\nfn helper_a(): i64 { return 2; }\n' > "$CO_TMP/_lspst/_lspf/src/a.cyr"
  printf 'fn total_b(): i64 { return shared_x + helper_a(); }\n' > "$CO_TMP/_lspst/_lspf/src/b.cyr"
  printf 'var d1 = 1;\nvar bad = nope_d + 1;\n' > "$CO_TMP/_lspst/_lspf/src/d.cyr"
  { _co_lsp_msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}'
    _co_lsp_msg "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didOpen\",\"params\":{\"textDocument\":{\"uri\":\"file://$_LRP/_lspf/src/b.cyr\",\"languageId\":\"cyrius\",\"version\":1,\"text\":\"\"}}}"
    _co_lsp_msg '{"jsonrpc":"2.0","id":2,"method":"shutdown"}'
    _co_lsp_msg '{"jsonrpc":"2.0","method":"exit"}'; } > "$CO_TMP/_lspst/_lsp4.req"
  { _co_lsp_msg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}'
    _co_lsp_msg "{\"jsonrpc\":\"2.0\",\"method\":\"textDocument/didOpen\",\"params\":{\"textDocument\":{\"uri\":\"file://$_LRP/_lspp/e.cyr\",\"languageId\":\"cyrius\",\"version\":1,\"text\":\"\"}}}"
    _co_lsp_msg '{"jsonrpc":"2.0","id":2,"method":"shutdown"}'
    _co_lsp_msg '{"jsonrpc":"2.0","method":"exit"}'; } > "$CO_TMP/_lspst/_lsp.req"
  (cd "$CO_TMP/_lspst" && tar czf ../_co_lsp.tgz _lspp _lspf _lspstub _lsp.req _lsp4.req) || return 1
  scp -q $SSHO "$CO_TMP/_co_lsp.tgz" "$_lh:~/$RD/" \
    && ssh $SSHO "$_lh" "cd ~/$RD && rm -rf _lspp _lspf _lsph _lsph2 && tar xzf _co_lsp.tgz && cat programs/cyrius-lsp.cyr | $_lcmd > _lsp 2> _lsp.berr && test -s _lsp && chmod +x _lsp _lspstub$_lsg \
      && mkdir -p _lsph/.cyrius/bin _lsph2/.cyrius/bin && cp $_lcc _lsph/.cyrius/bin/cycc$_lx && cp $_lcli _lsph/.cyrius/bin/cyrius && cp _lsp _lsph/.cyrius/bin/cyrius-lsp \
      && cp $_lcc _lsph2/.cyrius/bin/cycc && cp _lspstub _lsph2/.cyrius/bin/cyrius" \
    || { echo "  lsp: programs/cyrius-lsp.cyr did not build on $_lh, or the homes could not be staged (~/$RD/_lsp.berr)"; return 1; }
  ssh $SSHO "$_lh" "cd ~/$RD/_lspp && env -i HOME=$_LRP/_lsph PATH=/usr/bin:/bin $_LRP/_lsp < ../_lsp.req > ../_lsp1.out 2> ../_lsp1.log" || true
  ssh $SSHO "$_lh" "cd ~/$RD/_lspp && env -i PATH=/usr/bin:/bin $_LRP/_lsph/.cyrius/bin/cyrius-lsp < ../_lsp.req > ../_lsp2.out 2> ../_lsp2.log" || true
  ssh $SSHO "$_lh" "cd ~/$RD/_lspp && env -i HOME=$_LRP/_lsph2 PATH=/usr/bin:/bin $_LRP/_lsp < ../_lsp.req > ../_lsp3.out 2> ../_lsp3.log" || true
  ssh $SSHO "$_lh" "cd ~/$RD/_lspf && env -i HOME=$_LRP/_lsph PATH=/usr/bin:/bin $_LRP/_lsp < ../_lsp4.req > ../_lsp4.out 2> ../_lsp4.log" || true
  for _lf in _lsp1.out _lsp1.log _lsp2.out _lsp2.log _lsp3.out _lsp3.log _lsp4.out _lsp4.log; do rm -f "$CO_TMP/$_lf"; done
  scp -q $SSHO "$_lh:~/$RD/_lsp1.out" "$_lh:~/$RD/_lsp1.log" "$_lh:~/$RD/_lsp2.out" "$_lh:~/$RD/_lsp2.log" "$_lh:~/$RD/_lsp3.out" "$_lh:~/$RD/_lsp3.log" \
    "$_lh:~/$RD/_lsp4.out" "$_lh:~/$RD/_lsp4.log" "$CO_TMP/" 2>/dev/null || true
  return 0
}

# _co_lsp_check <host> — grades L1-L4 from $CO_TMP (the paths are $_LRP's), naming each miss and,
# on any miss, printing the server's logs.
_co_lsp_check() {
  _lbad=0
  _lu="\"uri\":\"file://$_LRP/_lspp/e.cyr\",\"diagnostics\":"
  for _li in 1 2; do
    _lo="$CO_TMP/_lsp$_li.out"; _ll="$CO_TMP/_lsp$_li.log"
    [ -f "$_lo" ] && [ -f "$_ll" ] || { echo "  lsp L$_li: $1 left no _lsp$_li.out / .log"; _lbad=1; continue; }
    _lp=$(tr '\r' '\n' < "$_lo" | grep -F "$_lu" || true)
    grep -q '"capabilities"' "$_lo" || { echo "  lsp L$_li: the server did not answer initialize"; _lbad=1; }
    grep -qxF "[cyrius-lsp] found cycc: $_LRP/_lsph/.cyrius/bin/cycc" "$_ll" || { echo "  lsp L$_li: the log does not say 'found cycc: $_LRP/_lsph/.cyrius/bin/cycc'"; _lbad=1; }
    [ "$(printf '%s' "$_lp" | grep -o '"severity":1' | wc -l | tr -d ' ')" = 1 ] && printf '%s' "$_lp" | grep -qF '"message":"unexpected '"';'"'"' \
      || { echo "  lsp L$_li: e.cyr was not published with exactly one error, \`unexpected ';'\` (got: $(printf '%s' "$_lp" | cut -c1-200))"; _lbad=1; }
  done
  _lp=$(tr '\r' '\n' < "$CO_TMP/_lsp3.out" 2>/dev/null | grep -F "$_lu" || true)
  printf '%s' "$_lp" | grep -qF "stub-env HOME=[$_LRP/_lsph2] PATH=[/usr/bin:/bin]" \
    || { echo "  lsp L3: the wrapper child did not get the server's HOME and PATH (got: $(printf '%s' "$_lp" | cut -c1-200))"; _lbad=1; }
  _lp=$(tr '\r' '\n' < "$CO_TMP/_lsp4.out" 2>/dev/null | grep -F "\"uri\":\"file://$_LRP/_lspf/src/b.cyr\",\"diagnostics\":" | tail -1 || true)
  [ "$(printf '%s' "$_lp" | grep -o '"severity":[0-9]' | tr '\n' ' ')" = '"severity":3 ' ] \
    && printf '%s' "$_lp" | grep -qF '"message":"checked as part of src/main.cyr, which has 1 error in another file"' \
    || { echo "  lsp L4: the clean fragment b.cyr did not get exactly the host unit's note, no selector (got: $(printf '%s' "$_lp" | cut -c1-240))"; _lbad=1; }
  if [ "$_lbad" != 0 ]; then
    for _li in 1 2 3 4; do echo "  -- L$_li log ($1) --"; sed 's/^/      /' "$CO_TMP/_lsp$_li.log" 2>/dev/null | head -8; done
  else
    echo "  cyrius-lsp on $1: L1 (HOME) and L2 (its own path, no HOME) found cycc and published e.cyr's error; L3's wrapper child saw the server's HOME and PATH; L4's fragment note names its unit, no selector"
  fi
  return "$_lbad"
}

# ── 6.7.16: THE COMPILED cyriusly HANDS ITS CHILDREN ITS ENVIRONMENT (ecb, ach) ─────────────────
# The macOS tarballs ship the COMPILED version manager as bin/cyriusly since 6.7.16 (the shell
# script before). Its install / update / setup / cmdtools reach their children through
# lib/process.cyr's _read_environ_envp, which read /proc/self/environ — macOS has none, so every
# child ran with an EMPTY environment (`cyriusly install <v>` would run install.sh with no HOME and
# no CYRIUS_HOME, aimed at /.cyrius). It builds the envp from lib/io.cyr's env_block now. Each Mac
# leg builds programs/cyriusly.cyr with the host's own cycc and runs `cyriusly cmdtools list` under
# `env -i CYRIUS_HOME=<abs> HOME=<abs> PATH=/usr/bin:/bin` against a throwaway install whose active
# version's twin (versions/9.9.9/scripts/cyriusly) prints what it received:
#   C1  the twin saw exactly that HOME and that CYRIUS_HOME (and the verb's two arguments).
# A miss fails the leg by name (CYLY_FAIL: <host>). Mutation (measured 6.7.16, the tools lane's
# review): the /proc reader -> C1 RED on ecb and ach, "twin saw HOME=[] CYRIUS_HOME=[]".
# CHANGELOG [6.7.16]
_co_cyly() {
  _ch=$1; _ccmd=$2
  _csg=""
  [ "$_ch" = ecb ] && _csg=" && codesign -s - -f _cyly"
  _CRP=$(ssh $SSHO "$_ch" "cd ~/$RD && pwd") && [ -n "$_CRP" ] || { echo "  cyriusly: ~/$RD on $_ch could not be resolved"; return 1; }
  rm -rf "$CO_TMP/_cylyst" && mkdir -p "$CO_TMP/_cylyst/_cylyh/ch/versions/9.9.9/scripts" "$CO_TMP/_cylyst/_cylyh/hh" || return 1
  printf '9.9.9\n' > "$CO_TMP/_cylyst/_cylyh/ch/current"
  printf '#!/bin/sh\necho "twin saw HOME=[$HOME] CYRIUS_HOME=[$CYRIUS_HOME] args=[$*]"\n' > "$CO_TMP/_cylyst/_cylyh/ch/versions/9.9.9/scripts/cyriusly"
  (cd "$CO_TMP/_cylyst" && tar czf ../_co_cyly.tgz _cylyh) || return 1
  scp -q $SSHO "$CO_TMP/_co_cyly.tgz" "$_ch:~/$RD/" \
    && ssh $SSHO "$_ch" "cd ~/$RD && rm -rf _cylyh && tar xzf _co_cyly.tgz && cat programs/cyriusly.cyr | $_ccmd > _cyly 2> _cyly.berr && test -s _cyly && chmod +x _cyly$_csg" \
    || { echo "  cyriusly: programs/cyriusly.cyr did not build on $_ch, or its home could not be staged (~/$RD/_cyly.berr)"; return 1; }
  _cgot=$(ssh $SSHO "$_ch" "cd ~/$RD && env -i CYRIUS_HOME=$_CRP/_cylyh/ch HOME=$_CRP/_cylyh/hh PATH=/usr/bin:/bin ./_cyly cmdtools list 2>&1" || true)
  _cwant="twin saw HOME=[$_CRP/_cylyh/hh] CYRIUS_HOME=[$_CRP/_cylyh/ch] args=[cmdtools list]"
  if printf '%s\n' "$_cgot" | grep -qxF "$_cwant"; then
    echo "  cyriusly on $_ch: C1 the compiled cyriusly's cmdtools child saw its HOME and CYRIUS_HOME"
    return 0
  fi
  echo "  cyriusly C1 ($_ch): the twin did not get the parent's HOME and CYRIUS_HOME (want: $_cwant; got: $(printf '%s' "$_cgot" | head -3 | cut -c1-240))"
  return 1
}

# _co_relink_probe <out.cyr> — a probe of programs/cyriusly.cyr's `_relink_atomic` (with
# `_cy_remove_link`, extracted from the source — the real text, not a copy): ra\bin is a REAL
# directory holding a file, so pointing it at ra\tgt fails, and the probe exits 0 only when the
# switch failed AND no `bin.cyrtmp.*` temp link is left in ra\ (1+ = links left, 10+ = the switch
# "succeeded", 90-94 = the staging failed). First it proves the host can make and remove such a
# link (95 = sys_symlink failed: no symlink privilege / Developer Mode off; 96 = `_cy_remove_link`
# left it): `_relink_atomic` returns a failed symlink before any temp exists, so without the
# proof an unprivileged host passed the row with the cleanup never run (6.7.16 review).
# For the cass leg. CHANGELOG [6.7.16]
_co_relink_probe() {
  {
    printf 'include "lib/syscalls.cyr"\ninclude "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/fmt.cyr"\n'
    printf 'include "lib/vec.cyr"\ninclude "lib/str.cyr"\ninclude "lib/io.cyr"\ninclude "lib/fs.cyr"\n'
    awk '/^fn _cy_remove_link\(/,/^}/' programs/cyriusly.cyr
    awk '/^fn _relink_atomic\(/,/^}/' programs/cyriusly.cyr
    cat <<'EOF'
fn main(): i64 {
    alloc_init();
    if (xmkdir("ra", 493) != 0) { return 90; }
    if (xmkdir("ra/tgt", 493) != 0) { return 91; }
    if (xmkdir("ra/bin", 493) != 0) { return 92; }
    var fd = xopen("ra/bin/f", O_WRONLY | O_CREAT | O_TRUNC);
    if (fd < 0) { return 93; }
    sys_close(fd);
    if (sys_symlink("tgt", "ra/probe") < 0) { return 95; }
    _cy_remove_link("ra/probe");
    var pents = vec_new();
    if (dir_list_checked(str_from("ra"), pents) < 0) { return 94; }
    var pi = 0;
    while (pi < vec_len(pents)) {
        var pe = vec_get(pents, pi);
        if (str_len(pe) == 5) {
            if (memeq(str_data(pe), "probe", 5) == 1) { return 96; }
        }
        pi = pi + 1;
    }
    var r = _relink_atomic("ra/bin", "tgt");
    var ents = vec_new();
    if (dir_list_checked(str_from("ra"), ents) < 0) { return 94; }
    var left = 0;
    var i = 0;
    while (i < vec_len(ents)) {
        var e = vec_get(ents, i);
        if (str_len(e) > 11) {
            if (memeq(str_data(e), "bin.cyrtmp.", 11) == 1) { left = left + 1; }
        }
        i = i + 1;
    }
    if (r >= 0) { left = left + 10; }
    return left;
}
var r = main();
syscall(60, r);
EOF
  } > "$1"
}

# _co_corpus_floor <count> — a whole-corpus leg selected at least line 1 of tests/tcyr/CORPUS_FLOOR (6.8.2). The host's
# count is compared with this one, so a `find` that goes blind here and there alike would otherwise read as a small
# LIBTEST_OK. Every other reader of the corpus had the floor; rv had one of its own in 6.8.1.
_co_corpus_floor() {
  _cfl=$(sed -n 1p tests/tcyr/CORPUS_FLOOR 2>/dev/null) || _cfl=""
  case "$_cfl" in ''|*[!0-9]*) echo "LIBTEST_FAIL: line 1 of tests/tcyr/CORPUS_FLOOR is '$_cfl', not a number"; return 1 ;; esac
  [ "$1" -ge "$_cfl" ] || { echo "LIBTEST_FAIL: $1 .tcyr under tests/tcyr, under the floor of $_cfl"; return 1; }
}

case "$HOST" in
  ecb)
    cat src/main_aarch64.cyr       | "$CO_TMP"/_co_l                   > "$CO_TMP"/_co_x  && chmod +x "$CO_TMP"/_co_x
    cat src/main_aarch64_macho.cyr | CYRIUS_MACHO_ARM=1 "$CO_TMP"/_co_x > "$CO_TMP"/_co_m
    _co_reap_stale ecb
    ssh $SSHO ecb "rm -rf ~/$RD && mkdir ~/$RD"
    scp -q $SSHO "$CO_TMP"/_co.tgz "$CO_TMP"/_co_m "$CO_TMP"/_co_cx.cyx "$CO_TMP"/_co_cx.cyr "$CO_TMP"/_co_cxt.cyx "$CO_TMP"/_co_cxh.cyx "$CO_TMP"/_co_cxs.cyx "ecb:~/$RD/"
    # Self-host twice + cmp, then the v6.0.37 exit-code-propagation guard
    # (fn main(){return 42;} must exit 42 — catches the rot-class where
    # main() is never called and the program exits with argc). Then cx C:
    # build a NATIVE Mach-O cxvm with the just-self-hosted r1r and run the
    # portable .cyx I/O fixture — proves EMACHO_SYSXLAT translates the guest's
    # runtime syscall number (must exit 42; guest write() must return 9).
    ssh $SSHO ecb "cd ~/$RD && "'tar xzf _co.tgz && chmod +x _co_m && codesign -s - -f _co_m \
      && cat src/main_aarch64_macho.cyr | CYRIUS_MACHO_ARM=1 ./_co_m > r1 \
      && cp r1 r1r && chmod +x r1r && codesign -s - -f r1r \
      && cat src/main_aarch64_macho.cyr | CYRIUS_MACHO_ARM=1 ./r1r > r2 \
      && cmp r1 r2 \
      && printf "fn main() { return 42; }" > _ec.cyr \
      && cat _ec.cyr | CYRIUS_MACHO_ARM=1 ./r1r > _ec && chmod +x _ec && codesign -s - -f _ec \
      && (_rc=0; ./_ec || _rc=$?; [ $_rc -eq 42 ]) \
      && cat programs/cxvm.cyr | CYRIUS_MACHO_ARM=1 ./r1r > cxvm && chmod +x cxvm && codesign -s - -f cxvm \
      && (_cxrc=0; ./cxvm < _co_cx.cyx > /dev/null || _cxrc=$?; [ $_cxrc -eq 42 ]) \
      && (_ctrc=0; ./cxvm < _co_cxt.cyx > /dev/null || _ctrc=$?; [ $_ctrc -eq 255 ]) \
      && (_chrc=0; ./cxvm < _co_cxh.cyx > /dev/null || _chrc=$?; [ $_chrc -eq 77 ]) \
      && (_csrc=0; ./cxvm < _co_cxs.cyx > /dev/null 2>&1 || _csrc=$?; [ $_csrc -eq 158 ]) \
      && cat src/main_cx.cyr | ./r1r > cycc_cx && chmod +x cycc_cx && codesign -s - -f cycc_cx \
      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx \
      && (_nrc=0; ./cxvm < _nat.cyx > /dev/null || _nrc=$?; [ $_nrc -eq 42 ])'
    # 6.7.16 — the cx crossos leg on this host's cxvm (see CO_CXW above).
    _co_cxw_posix ecb
    # v6.4.22 cx: the NATIVE macho cycc_cx (r1r, which hardcodes CYRIUS_TARGET_MACOS)
    # compiles a .cyr → .cyx that the native cxvm runs to exit 42. Guards the
    # main_cx.cyr per-target arena (mmap on macho, not brk — the fault this fixed).
    # 6.6.11 (J6) — a CLI child sees the user's environment. `load_environ` opened
    # /proc/self/environ unconditionally, so on macOS `_envp` was EMPTY and every child the CLI
    # execs (cycc, git, test binaries) ran with no PATH/HOME/TMPDIR/CYRIUS_*; only execvp's
    # default /usr/bin:/bin hid it. The NATIVE CLI builds under `env -i` with CYRIUS_STRICT_PIN=1
    # inherited (no --strict-pin) a project pinned 0.0.1: the cycc child must SEE the variable and
    # refuse the drift (rc != 0, the CYRIUS_STRICT_PIN error, nothing written); with an empty envp
    # it would build at rc 0. 6.7.12: this probe ran `deps` with a fake `sha256sum` first on PATH,
    # but the CLI hashes cyrius.lock in process since 6.7.12 (no hasher child) — the stale probe
    # failed every run; the pin drift check reaches the macOS compilers in the same release (D5).
    # The CLI is built with CYRIUS_DCE=1 here and on ach, pi and rv, as it ships there. CHANGELOG [6.8.4] [6.8.6]
    ssh $SSHO ecb "cd ~/$RD && "'cat cbt/cyrius.cyr | CYRIUS_DCE=1 CYRIUS_MACHO_ARM=1 ./r1r > cyrius_native && chmod +x cyrius_native && codesign -s - -f cyrius_native \
      && D=$PWD && mkdir -p _envb _envh _envp && cp cyrius_native _envb/cyrius && cp r1r _envb/cycc && cp r1r _envb/cycc_aarch64 \
      && printf "[package]\nname = \"envp\"\nversion = \"0.1.0\"\ncyrius = \"0.0.1\"\n" > _envp/cyrius.cyml && printf "var x = 42;\n" > _envp/m.cyr \
      && (cd _envp && _erc=0; env -i PATH=/usr/bin:/bin HOME="$HOME" CYRIUS_HOME="$D/_envh" CYRIUS_RESOLVED=1 CYRIUS_STRICT_PIN=1 "$D/_envb/cyrius" build m.cyr o > "$D/_env.log" 2>&1 || _erc=$?; [ $_erc -ne 0 ]) \
      && grep -q "toolchain drift (CYRIUS_STRICT_PIN)" _env.log && test ! -s _envp/o' \
      || { echo "ENV_FAIL: ecb — a CLI child did not inherit the environment (the cycc child never saw CYRIUS_STRICT_PIN=1; ~/$RD/_env.log)"; exit 1; }
    # 6.7.20 — `cyrius capacity` here: every driver prints the CYRIUS_STATS=1 meter
    # (`_capacity_warnings`, src/common/util.cyr) — the Mach-O compilers printed none, so capacity said
    # "no stats output from compiler" — and the CLI execs the compiler by its path, so a home with a
    # space in it (`/Users/Jane Doe`) works (its `/bin/sh -c "CYRIUS_STATS=1 <cc>"` split it), and
    # a CYRIUS_TEST_TIMEOUT behind a 40 KB variable is honoured (one environment reader).
    # CHANGELOG [6.7.20]
    ssh $SSHO ecb "cd ~/$RD && "'D=$PWD && mkdir -p "_cap h/bin" && cp _envb/cyrius _envb/cycc _envb/cycc_aarch64 "_cap h/bin/" \
      && (cd _envp && HOME="$D/_envh" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 "$D/_cap h/bin/cyrius" capacity m.cyr > "$D/_cap.log" 2>&1) \
      && grep -q "^cyrius stats:" _cap.log && grep -q "^  code_size: .* / 67108864\$" _cap.log \
      && printf "syscall(7, 0, 0, 3000);\nsyscall(60, 0);\n" > _envp/_slp.tcyr && P=$(head -c 40000 /dev/zero | tr "\\0" x) \
      && (cd _envp && _trc=0; env -i PATH=/usr/bin:/bin HOME="$D/_envh" PADV="$P" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=1 "$D/_cap h/bin/cyrius" test _slp.tcyr > "$D/_tmo.log" 2>&1 || _trc=$?; [ $_trc -ne 0 ]) \
      && grep -q "timed out after 1s" _tmo.log' \
      || { echo "CAP_FAIL: ecb — cyrius capacity over a spaced home printed no meter (~/$RD/_cap.log), or a CYRIUS_TEST_TIMEOUT=1 behind 40 KB was ignored (~/$RD/_tmo.log)"; exit 1; }
    # 6.7.14 — `--win` from the macOS CLI is refused by name: neither Mach-O compiler read
    # CYRIUS_TARGET_WIN then, so it wrote a Mach-O named `.exe` at rc 0 (rc 1 now, the named error, no
    # output). win_cli_refuses_foreign_targets.sh S6 / S6m read the text from the binary; only this
    # host runs it. CHANGELOG [6.7.14]
    ssh $SSHO ecb "cd ~/$RD && "'D=$PWD && mkdir -p _winp && printf "var x = 7;\n" > _winp/hello.cyr \
      && (cd _winp && _wrc=0; HOME="$D/_envh" CYRIUS_HOME="$D/_envh" CYRIUS_RESOLVED=1 "$D/_envb/cyrius" build --win hello.cyr w.exe > "$D/_win.log" 2>&1 || _wrc=$?; [ $_wrc -eq 1 ]) \
      && grep -qxF "error: --win is not available from the macOS CLI: cycc emits Mach-O only (build PE images on x86_64 Linux or Windows)" _win.log \
      && test ! -e _winp/w.exe' \
      || { echo "WIN_FAIL: ecb — cyrius build --win was not refused by name, or wrote w.exe (~/$RD/_win.log)"; exit 1; }
    # 6.7.21 (a43) — the x86-only output-format knobs (CYRIUS_TARGET_WIN / _EFI: a PE, CYRIUS_MACHO: an x86_64
    # Mach-O, CYRIUS_TARGET_AGNOS), which this compiler's cross twin `CYRIUS_MACHO_ARM=1 cycc_aarch64` refuses (no
    # emitter for them on the aarch64 backend), are refused here too, before the compile: rc 1, no output, stderr
    # exactly one line naming the first knob set (EFI over WIN, then MACHO, then AGNOS) and this compiler. Through
    # 6.7.20 both wrote the plain arm64 Mach-O, rc 0. Its own selector beside one changes nothing; `=0` names no
    # format: the plain image; under a knob `--emit-js` and `--version` still answer (the TS modes and the argv
    # scan run before the refusal). fork_flag_parity.sh's a64fmt rows hold the source and the twin; only this
    # host runs the compiler. CHANGELOG [6.7.21]
    ssh $SSHO ecb "cd ~/$RD && "'_fk() { _f=0; env "$@" ./r1r < _ec.cyr > _fk.out 2> _fk.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _fk.out ] && [ "$(cat _fk.err)" = "error: $K requires the x86_64 backend; this is the arm64 macOS cycc (arm64 Mach-O only). Use cycc on x86_64 Linux." ]; } \
      && K=CYRIUS_TARGET_WIN=1 && _fk CYRIUS_TARGET_WIN=1 && _fk CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 && _fk CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1 \
      && K=CYRIUS_TARGET_EFI=1 && _fk CYRIUS_TARGET_EFI=1 && _fk CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
      && K=CYRIUS_MACHO=1 && _fk CYRIUS_MACHO=1 && _fk CYRIUS_MACHO_ARM=1 CYRIUS_MACHO=1 && _fk CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1 \
      && K=CYRIUS_TARGET_AGNOS=1 && _fk CYRIUS_TARGET_AGNOS=1 \
      && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" \
      && (_f=0; CYRIUS_FAE=1 ./r1r < _ec.cyr > _fk.out 2> _fk.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _fk.out ] && [ "$(cat _fk.err)" = "$W" ]) \
      && printf "let x: number = 1;\n" > _fk.ts \
      && CYRIUS_TARGET_WIN=1 ./r1r --emit-js _fk.ts > _fkj 2> _fk.err && grep -qx "let x = 1;" _fkj \
      && CYRIUS_TARGET_WIN=1 ./r1r --version > _fkv 2> _fk.err && grep -q "^cycc" _fkv \
      && CYRIUS_MACHO_ARM=1 ./r1r < _ec.cyr > _fk0 2> /dev/null && [ -s _fk0 ] \
      && env CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_EFI=0 CYRIUS_MACHO=0 CYRIUS_TARGET_AGNOS=0 ./r1r < _ec.cyr > _fk1 2> /dev/null && cmp -s _fk0 _fk1' \
      || { echo "FMT_FAIL: ecb — an x86-only format knob was not refused before the compile by the arm64 macOS compiler (rc 1, no output, only its line), or under CYRIUS_TARGET_WIN=1 its --emit-js / --version did not answer, or the knobs at =0 changed its image (~/$RD/_fk.err, _fk.out, _fkj, _fkv, _fk0, _fk1)"; exit 1; }
    # 6.7.21 (a44) — the native cycc_cx (built above from src/main_cx.cyr) reads the output knobs from its own
    # environment and argv and refuses each before the compile: rc 1, no .cyx, stderr exactly one line — a PE /
    # Mach-O / agnos knob a43's line naming ./build/cycc_cx, CYRIUS_MACHO_ARM=1 cycc's, CYRIUS_PIE=1 and --pie the
    # PIE line, CYRIUS_KERNEL=1 a `kernel;` source's. Through 6.7.20 it wrote the plain .cyx, rc 0. The knobs at
    # `=0` name nothing: _nat.cyx byte for byte. fork_flag_parity.sh's cxfmt rows hold the rest. CHANGELOG [6.7.21]
    ssh $SSHO ecb "cd ~/$RD && "'_ck() { _f=0; env "$@" ./cycc_cx $A < _co_cx.cyr > _ck.out 2> _ck.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _ck.out ] && [ "$(cat _ck.err)" = "$W" ]; } \
      && X=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx." && P=" select two emit targets (PIE names an ELF output, and a .cyx is none); set one" && A= \
      && W="error: CYRIUS_TARGET_WIN=1$X" && _ck CYRIUS_TARGET_WIN=1 && W="error: CYRIUS_TARGET_EFI=1$X" && _ck CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
      && W="error: CYRIUS_MACHO=1$X" && _ck CYRIUS_MACHO=1 && W="error: CYRIUS_TARGET_AGNOS=1$X" && _ck CYRIUS_TARGET_AGNOS=1 \
      && W="error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx." && _ck CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 \
      && W="error: the cx bytecode output and CYRIUS_PIE=1$P" && _ck CYRIUS_PIE=1 \
      && W="error: the cx bytecode output and --pie$P" && A=--pie && _ck && A= \
      && W="error: \`kernel;\` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)" && _ck CYRIUS_KERNEL=1 \
      && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" && _ck CYRIUS_FAE=1 \
      && env CYRIUS_TARGET_WIN=0 CYRIUS_MACHO_ARM=0 CYRIUS_PIE=0 CYRIUS_KERNEL=0 ./cycc_cx < _co_cx.cyr > _ck0 2> /dev/null && cmp -s _ck0 _nat.cyx' \
      || { echo "CXK_FAIL: ecb — the native cycc_cx did not refuse an output knob before the compile (rc 1, no .cyx, only its line), or the knobs at =0 changed its .cyx (~/$RD/_ck.err, _ck.out, _ck0)"; exit 1; }
    # 6.6.20 — the macOS argv scan honours --syntax-only (_ARGV_FLAG_ONE bit 8). `cyrius lint`
    # passes it on every POSIX host; this driver never read it, so lint refused a file whose only
    # fault was a name defined in another file. Only this host can run the arm64 scan.
    ssh $SSHO ecb "cd ~/$RD && "'printf "fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n" > _so.cyr \
      && CYRIUS_MACHO_ARM=1 ./r1r --syntax-only < _so.cyr > /dev/null 2> _so.err \
      && ! CYRIUS_MACHO_ARM=1 ./r1r < _so.cyr > /dev/null 2>> _so.err' \
      || { echo "SYNTAX_FAIL: ecb — cycc --syntax-only refused a file whose only fault is an unresolved name, or plain cycc accepted it (~/$RD/_so.err)"; exit 1; }
    # 6.7.15 (D38) — the TypeScript front end on this host's compiler: --parse-ts exits 0 on a clean
    # .ts and 1 on a bad one, and `--emit-js <file>` writes x86_64 Linux's bytes. Until 6.7.15 every
    # compiler but x86_64 Linux's skipped the flags and compiled the TypeScript as cyrius.
    ssh $SSHO ecb "cd ~/$RD && "'printf "let x: number = 1;\n" > _ts.ts && printf "let x: number = ;\n" > _tsb.ts && printf "let x = 1;\n" > _ts.want \
      && CYRIUS_MACHO_ARM=1 ./r1r --parse-ts < _ts.ts > /dev/null 2> _ts.err \
      && (_t=0; CYRIUS_MACHO_ARM=1 ./r1r --parse-ts < _tsb.ts > /dev/null 2>> _ts.err || _t=$?; [ $_t -eq 1 ]) \
      && CYRIUS_MACHO_ARM=1 ./r1r --emit-js _ts.ts > _ts.js 2>> _ts.err && cmp -s _ts.js _ts.want' \
      || { echo "TS_FAIL: ecb — cycc --parse-ts / --emit-js did not run the TypeScript front end (~/$RD/_ts.err, _ts.js)"; exit 1; }
    # 6.6.20 — the macOS arm of _read_env REFUSES a value over 255 bytes by name (it cut it to 255
    # and handed it back, so a long CYRIUS_SYMS path wrote the symbol dump over its prefix).
    ssh $SSHO ecb "cd ~/$RD && "'L="$PWD/$(printf %0270d 0 | tr 0 s)" && P=$(printf %s "$L" | cut -c1-255) && echo keep > "$P" \
      && CYRIUS_MACHO_ARM=1 CYRIUS_SYMS="$L" ./r1r < _ec.cyr > /dev/null 2> _el.err \
      && grep -q "ignoring CYRIUS_SYMS: its value is longer than 255 bytes" _el.err && [ "$(cat "$P")" = keep ] && [ ! -e "$L" ]' \
      || { echo "ENVLONG_FAIL: ecb — a 270-byte CYRIUS_SYMS was not refused by name, or its 255-byte prefix was written (~/$RD/_el.err)"; exit 1; }
    # 6.7.10 (P5-B) — execution coverage on arm64 macOS: the native CLI with r1r (main_aarch64_macho)
    # as cycc and cycc_aarch64 (see _co_cov_stage). The CLI signs every binary it runs.
    _co_cov_stage '["programs/ok_test.cyr", "programs/bad_test.cyr"]' \
      && _co_cov_posix ecb cyrius_native r1r cycc_aarch64 \
      && _co_cov_check ecb '3 (1 .tcyr, 2 program(s)), 1 failed' \
      || { echo "SELFHOST_FAIL: ecb — coverage --exec (X1: rc 0 and 5/7 executed; X2: rc 1, bad_test's exit 1 named; the temp dir left empty) FAILED (~/$RD/_cov1.*, _cov2.*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — `cyrius build --target=js` with no selector on arm64 macOS (see _co_js): the native
    # CLI with r1r as cycc and as cycc_aarch64, the one this CLI runs.
    _co_js ecb cyrius_native r1r cycc_aarch64 \
      || { echo "JS_FAIL: ecb — cyrius build --target=js with no selector did not emit (J1), or --aarch64 --target=js was not refused by D20's line (J2) (~/$RD/_js*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.8.5: the README's program outside a project, against a home of this leg's own (see _co_outside).
    _co_outside ecb cyrius_native r1r cycc_aarch64 \
      || { echo "OUTSIDE_FAIL: ecb — a program outside a project did not find the installed library (~/$RD/_ol*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — cyrius-lsp on arm64 macOS (see _co_lsp): built by r1r; its home holds the native CLI
    # and r1r as cycc and cycc_aarch64 (the arm64 CLI asks for the latter).
    _co_lsp ecb "CYRIUS_MACHO_ARM=1 ./r1r" r1r cyrius_native cycc_aarch64 \
      && _co_lsp_check ecb \
      || { echo "LSP_FAIL: ecb — cyrius-lsp did not find cycc / publish the file's error / forward its environment under a launcher's minimal env (~/$RD/_lsp*.log, _lsp*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — the compiled cyriusly (the arm64 tarball's bin/cyriusly) hands its children its
    # environment (see _co_cyly); built by r1r, ad-hoc signed.
    _co_cyly ecb "CYRIUS_MACHO_ARM=1 ./r1r" \
      || { echo "CYLY_FAIL: ecb — the compiled cyriusly's cmdtools child did not get its HOME / CYRIUS_HOME (~/$RD/_cyly*). NOT SELFHOST_OK."; exit 1; }
    ;;
  ach)
    # x86 ELF cycc told to emit Mach-O builds the x86 Mach-O cycc (its driver
    # hardcodes _TARGET_MACHO=1, so no env flag is needed to RUN it).
    cat src/main_x86_macho.cyr | CYRIUS_MACHO=1 "$CO_TMP"/_co_l > "$CO_TMP"/_co_mx
    _co_reap_stale ach
    ssh $SSHO ach "rm -rf ~/$RD && mkdir ~/$RD"
    scp -q $SSHO "$CO_TMP"/_co.tgz "$CO_TMP"/_co_mx "$CO_TMP"/_co_cx.cyx "$CO_TMP"/_co_cx.cyr "$CO_TMP"/_co_cxt.cyx "$CO_TMP"/_co_cxh.cyx "$CO_TMP"/_co_cxs.cyx "ach:~/$RD/"
    # NO codesign (see header — unsigned x86_64 Mach-O runs on Intel 13.7.8).
    # Self-host twice + cmp, then the v6.0.37 exit-code-propagation guard
    # (fn main(){return 42;} must exit 42 — catches the rot-class where main()
    # is never called and the program exits with argc), mirroring the ecb leg.
    # Without the guard a byte-identical-but-broken cycc could self-host green.
    # Then the same cx legs as ecb / pi / cass: a NATIVE x86 Mach-O cxvm runs the portable
    # .cyx I/O fixture (exit 42 — the guest's write() went through EMACHO_SYSXLAT's x86 rows)
    # and the thread fixture (255), and the native cycc_cx (src/main_cx.cyr — the x86-macOS
    # tarball ships it) compiles _co_cx.cyr to a .cyx the same cxvm runs to 42. Until 6.6.20
    # this leg ran the thread fixture only — the one-host-missed shape. CHANGELOG [6.6.20]
    ssh $SSHO ach "cd ~/$RD && "'tar xzf _co.tgz && chmod +x _co_mx \
      && cat src/main_x86_macho.cyr | ./_co_mx > r1 && chmod +x r1 \
      && cat src/main_x86_macho.cyr | ./r1 > r2 \
      && cmp r1 r2 \
      && printf "fn main() { return 42; }" > _ec.cyr \
      && cat _ec.cyr | ./r1 > _ec && chmod +x _ec \
      && (_rc=0; ./_ec || _rc=$?; [ $_rc -eq 42 ]) \
      && cat programs/cxvm.cyr | ./r1 > cxvm && chmod +x cxvm \
      && (_cxrc=0; ./cxvm < _co_cx.cyx > /dev/null || _cxrc=$?; [ $_cxrc -eq 42 ]) \
      && (_ctrc=0; ./cxvm < _co_cxt.cyx > /dev/null || _ctrc=$?; [ $_ctrc -eq 255 ]) \
      && (_chrc=0; ./cxvm < _co_cxh.cyx > /dev/null || _chrc=$?; [ $_chrc -eq 77 ]) \
      && (_csrc=0; ./cxvm < _co_cxs.cyx > /dev/null 2>&1 || _csrc=$?; [ $_csrc -eq 158 ]) \
      && cat src/main_cx.cyr | ./r1 > cycc_cx && chmod +x cycc_cx \
      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx \
      && (_nrc=0; ./cxvm < _nat.cyx > /dev/null || _nrc=$?; [ $_nrc -eq 42 ])'
    # 6.7.16 — the cx crossos leg on this host's cxvm (see CO_CXW above).
    _co_cxw_posix ach
    # 6.6.11 B08: the cx thread fixture (see its build above) — this leg had no cxvm at all.
    # Here, as on ecb, a futex lib/thread.cyr let through on cx killed cxvm with SIGSYS (140) until
    # 6.7.14's D55 (cxvm now answers it -38).
    # 6.6.11 (J6), as on ecb — a CLI child sees the user's environment. `load_environ` opened
    # /proc/self/environ unconditionally, so on macOS `_envp` was EMPTY and every child the CLI
    # execs (cycc, git, test binaries) ran with no PATH/HOME/TMPDIR/CYRIUS_*; only execvp's
    # default /usr/bin:/bin hid it. As on ecb (6.7.12): the cycc child must see an inherited
    # CYRIUS_STRICT_PIN=1 and refuse a project pinned 0.0.1 (the old fake-`sha256sum` probe had no
    # hasher child left to run it). The CLI is built with CYRIUS_DCE=1, as it ships here. CHANGELOG [6.8.6]
    ssh $SSHO ach "cd ~/$RD && "'cat cbt/cyrius.cyr | CYRIUS_DCE=1 ./r1 > cyrius_native && chmod +x cyrius_native \
      && D=$PWD && mkdir -p _envb _envh _envp && cp cyrius_native _envb/cyrius && cp r1 _envb/cycc \
      && printf "[package]\nname = \"envp\"\nversion = \"0.1.0\"\ncyrius = \"0.0.1\"\n" > _envp/cyrius.cyml && printf "var x = 42;\n" > _envp/m.cyr \
      && (cd _envp && _erc=0; env -i PATH=/usr/bin:/bin HOME="$HOME" CYRIUS_HOME="$D/_envh" CYRIUS_RESOLVED=1 CYRIUS_STRICT_PIN=1 "$D/_envb/cyrius" build m.cyr o > "$D/_env.log" 2>&1 || _erc=$?; [ $_erc -ne 0 ]) \
      && grep -q "toolchain drift (CYRIUS_STRICT_PIN)" _env.log && test ! -s _envp/o' \
      || { echo "ENV_FAIL: ach — a CLI child did not inherit the environment (the cycc child never saw CYRIUS_STRICT_PIN=1; ~/$RD/_env.log)"; exit 1; }
    # 6.7.20 — `cyrius capacity` and the padded CYRIUS_TEST_TIMEOUT, as on ecb.
    ssh $SSHO ach "cd ~/$RD && "'D=$PWD && mkdir -p "_cap h/bin" && cp _envb/cyrius _envb/cycc "_cap h/bin/" \
      && (cd _envp && HOME="$D/_envh" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 "$D/_cap h/bin/cyrius" capacity m.cyr > "$D/_cap.log" 2>&1) \
      && grep -q "^cyrius stats:" _cap.log && grep -q "^  code_size: .* / 67108864\$" _cap.log \
      && printf "syscall(7, 0, 0, 3000);\nsyscall(60, 0);\n" > _envp/_slp.tcyr && P=$(head -c 40000 /dev/zero | tr "\\0" x) \
      && (cd _envp && _trc=0; env -i PATH=/usr/bin:/bin HOME="$D/_envh" PADV="$P" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=1 "$D/_cap h/bin/cyrius" test _slp.tcyr > "$D/_tmo.log" 2>&1 || _trc=$?; [ $_trc -ne 0 ]) \
      && grep -q "timed out after 1s" _tmo.log' \
      || { echo "CAP_FAIL: ach — cyrius capacity over a spaced home printed no meter (~/$RD/_cap.log), or a CYRIUS_TEST_TIMEOUT=1 behind 40 KB was ignored (~/$RD/_tmo.log)"; exit 1; }
    # 6.7.14 — `--win` from the macOS CLI is refused by name: neither Mach-O compiler read
    # CYRIUS_TARGET_WIN then, so it wrote a Mach-O named `.exe` at rc 0 (rc 1 now, the named error, no
    # output). win_cli_refuses_foreign_targets.sh S6 / S6m read the text from the binary; only this
    # host runs it. CHANGELOG [6.7.14]
    ssh $SSHO ach "cd ~/$RD && "'D=$PWD && mkdir -p _winp && printf "var x = 7;\n" > _winp/hello.cyr \
      && (cd _winp && _wrc=0; HOME="$D/_envh" CYRIUS_HOME="$D/_envh" CYRIUS_RESOLVED=1 "$D/_envb/cyrius" build --win hello.cyr w.exe > "$D/_win.log" 2>&1 || _wrc=$?; [ $_wrc -eq 1 ]) \
      && grep -qxF "error: --win is not available from the macOS CLI: cycc emits Mach-O only (build PE images on x86_64 Linux or Windows)" _win.log \
      && test ! -e _winp/w.exe' \
      || { echo "WIN_FAIL: ach — cyrius build --win was not refused by name, or wrote w.exe (~/$RD/_win.log)"; exit 1; }
    # 6.7.21 (a42) — the output-format knobs this compiler's cross twin `CYRIUS_MACHO=1 cycc` refuses are
    # refused here too, before the compile: rc 1, no output, stderr exactly one line — a PE or agnos format
    # beside its own (named "the x86_64 Mach-O output", never a CYRIUS_MACHO=1 nobody set), and
    # CYRIUS_MACHO_ARM=1 with this compiler's "requires the aarch64 backend" line. It wrote its plain Mach-O,
    # rc 0. CYRIUS_TARGET_WIN=0 names no format: the plain image. fork_flag_parity.sh's machofmt row holds
    # the source; only this host runs it. CHANGELOG [6.7.21]
    ssh $SSHO ach "cd ~/$RD && "'_fk() { _f=0; env "$@" ./r1 < _ec.cyr > _fk.out 2> _fk.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _fk.out ] && [ "$(cat _fk.err)" = "$W" ]; } \
      && W="error: the x86_64 Mach-O output and CYRIUS_TARGET_WIN=1 select two emit targets; set one" && _fk CYRIUS_TARGET_WIN=1 \
      && W="error: the x86_64 Mach-O output and CYRIUS_TARGET_EFI=1 select two emit targets; set one" && _fk CYRIUS_TARGET_EFI=1 && _fk CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
      && W="error: the x86_64 Mach-O output and CYRIUS_TARGET_AGNOS=1 select two emit targets; set one" && _fk CYRIUS_TARGET_AGNOS=1 \
      && W="error: the x86_64 Mach-O output, CYRIUS_TARGET_WIN=1 and CYRIUS_TARGET_AGNOS=1 select three emit targets; set one" && _fk CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_AGNOS=1 \
      && W="error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend; this is the x86_64 macOS cycc (x86_64 Mach-O only). Use cycc on an Apple Silicon Mac, or cycc_aarch64 on Linux." \
      && _fk CYRIUS_MACHO_ARM=1 && _fk CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 \
      && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" && _fk CYRIUS_FAE=1 \
      && ./r1 < _ec.cyr > _fk0 2> /dev/null && CYRIUS_TARGET_WIN=0 ./r1 < _ec.cyr > _fk1 2> /dev/null && cmp -s _fk0 _fk1' \
      || { echo "FMT_FAIL: ach — a format knob CYRIUS_MACHO=1 cycc refuses was not refused before the compile by the native compiler (rc 1, no output, only the line), or CYRIUS_TARGET_WIN=0 changed its image (~/$RD/_fk.err, _fk.out)"; exit 1; }
    # 6.7.21 (a44) — the native cycc_cx (built above from src/main_cx.cyr) reads the output knobs from its own
    # environment and argv and refuses each before the compile: rc 1, no .cyx, stderr exactly one line — a PE /
    # Mach-O / agnos knob a43's line naming ./build/cycc_cx, CYRIUS_MACHO_ARM=1 cycc's, CYRIUS_PIE=1 and --pie the
    # PIE line, CYRIUS_KERNEL=1 a `kernel;` source's. Through 6.7.20 it wrote the plain .cyx, rc 0. The knobs at
    # `=0` name nothing: _nat.cyx byte for byte. fork_flag_parity.sh's cxfmt rows hold the rest. CHANGELOG [6.7.21]
    ssh $SSHO ach "cd ~/$RD && "'_ck() { _f=0; env "$@" ./cycc_cx $A < _co_cx.cyr > _ck.out 2> _ck.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _ck.out ] && [ "$(cat _ck.err)" = "$W" ]; } \
      && X=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx." && P=" select two emit targets (PIE names an ELF output, and a .cyx is none); set one" && A= \
      && W="error: CYRIUS_TARGET_WIN=1$X" && _ck CYRIUS_TARGET_WIN=1 && W="error: CYRIUS_TARGET_EFI=1$X" && _ck CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
      && W="error: CYRIUS_MACHO=1$X" && _ck CYRIUS_MACHO=1 && W="error: CYRIUS_TARGET_AGNOS=1$X" && _ck CYRIUS_TARGET_AGNOS=1 \
      && W="error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx." && _ck CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 \
      && W="error: the cx bytecode output and CYRIUS_PIE=1$P" && _ck CYRIUS_PIE=1 \
      && W="error: the cx bytecode output and --pie$P" && A=--pie && _ck && A= \
      && W="error: \`kernel;\` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)" && _ck CYRIUS_KERNEL=1 \
      && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" && _ck CYRIUS_FAE=1 \
      && env CYRIUS_TARGET_WIN=0 CYRIUS_MACHO_ARM=0 CYRIUS_PIE=0 CYRIUS_KERNEL=0 ./cycc_cx < _co_cx.cyr > _ck0 2> /dev/null && cmp -s _ck0 _nat.cyx' \
      || { echo "CXK_FAIL: ach — the native cycc_cx did not refuse an output knob before the compile (rc 1, no .cyx, only its line), or the knobs at =0 changed its .cyx (~/$RD/_ck.err, _ck.out, _ck0)"; exit 1; }
    # 6.7.21 (the knobs3 review) — a kernel-mode program runs its deferred gvar inits after the program, as its twin
    # `CYRIUS_MACHO=1 cycc` runs them, so the Mach-O kernel refusal follows the same late-initializer warning: rc 1,
    # no output, stderr byte for byte the twin's (computed here; it must hold the warning and the refusal, or the
    # row is vacuous). The native compiler ran the inits first and printed the refusal alone. fork_flag_parity.sh's
    # kmorder row holds the source; only this host runs it. CHANGELOG [6.7.21]
    printf 'fn f(): i64 { return 3; }\nvar ec = f();\n' > "$CO_TMP"/_km.cyr
    _kmrc=0; CYRIUS_MACHO=1 CYRIUS_KERNEL=1 "$CO_TMP"/_co_l < "$CO_TMP"/_km.cyr > "$CO_TMP"/_km.tout 2> "$CO_TMP"/_km.want || _kmrc=$?
    { [ $_kmrc -eq 1 ] && [ ! -s "$CO_TMP"/_km.tout ] \
      && [ "$(grep -c "^warning:.*in a kernel build the initializer of 'ec' runs after the top-level program" "$CO_TMP"/_km.want)" -eq 1 ] \
      && [ "$(grep -c '^error: `kernel;` is not supported for x86_64 Mach-O output' "$CO_TMP"/_km.want)" -eq 1 ]; } \
      || { echo "KMO_FAIL: ach — the twin CYRIUS_MACHO=1 CYRIUS_KERNEL=1 cycc no longer warns of 'ec' and refuses the Mach-O kernel, rc 1 ($CO_TMP/_km.want): the row would be vacuous"; exit 1; }
    scp -q $SSHO "$CO_TMP"/_km.cyr "$CO_TMP"/_km.want "ach:~/$RD/"
    ssh $SSHO ach "cd ~/$RD && "'_f=0; CYRIUS_KERNEL=1 ./r1 < _km.cyr > _km.out 2> _km.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _km.out ] && cmp -s _km.err _km.want' \
      || { echo "KMO_FAIL: ach — CYRIUS_KERNEL=1 on a computed initializer did not give the twin's answer: rc 1, no output, its late-initializer warning, then the refusal (~/$RD/_km.err vs _km.want)"; exit 1; }
    # 6.6.20 — --syntax-only through the x86-macOS argv scan, as on ecb.
    ssh $SSHO ach "cd ~/$RD && "'printf "fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n" > _so.cyr \
      && ./r1 --syntax-only < _so.cyr > /dev/null 2> _so.err \
      && ! ./r1 < _so.cyr > /dev/null 2>> _so.err' \
      || { echo "SYNTAX_FAIL: ach — cycc --syntax-only refused a file whose only fault is an unresolved name, or plain cycc accepted it (~/$RD/_so.err)"; exit 1; }
    # 6.7.15 (D38) — the TypeScript front end on this host's compiler: --parse-ts exits 0 on a clean
    # .ts and 1 on a bad one, and `--emit-js <file>` writes x86_64 Linux's bytes. Until 6.7.15 every
    # compiler but x86_64 Linux's skipped the flags and compiled the TypeScript as cyrius.
    ssh $SSHO ach "cd ~/$RD && "'printf "let x: number = 1;\n" > _ts.ts && printf "let x: number = ;\n" > _tsb.ts && printf "let x = 1;\n" > _ts.want \
      && ./r1 --parse-ts < _ts.ts > /dev/null 2> _ts.err \
      && (_t=0; ./r1 --parse-ts < _tsb.ts > /dev/null 2>> _ts.err || _t=$?; [ $_t -eq 1 ]) \
      && ./r1 --emit-js _ts.ts > _ts.js 2>> _ts.err && cmp -s _ts.js _ts.want' \
      || { echo "TS_FAIL: ach — cycc --parse-ts / --emit-js did not run the TypeScript front end (~/$RD/_ts.err, _ts.js)"; exit 1; }
    ssh $SSHO ach "cd ~/$RD && "'L="$PWD/$(printf %0270d 0 | tr 0 s)" && P=$(printf %s "$L" | cut -c1-255) && echo keep > "$P" \
      && CYRIUS_SYMS="$L" ./r1 < _ec.cyr > /dev/null 2> _el.err \
      && grep -q "ignoring CYRIUS_SYMS: its value is longer than 255 bytes" _el.err && [ "$(cat "$P")" = keep ] && [ ! -e "$L" ]' \
      || { echo "ENVLONG_FAIL: ach — a 270-byte CYRIUS_SYMS was not refused by name, or its 255-byte prefix was written (~/$RD/_el.err)"; exit 1; }
    # 6.7.10 (P5-B) — execution coverage on x86_64 macOS: the native CLI with r1 (main_x86_macho) as
    # cycc (see _co_cov_stage).
    _co_cov_stage '["programs/ok_test.cyr", "programs/bad_test.cyr"]' \
      && _co_cov_posix ach cyrius_native r1 \
      && _co_cov_check ach '3 (1 .tcyr, 2 program(s)), 1 failed' \
      || { echo "SELFHOST_FAIL: ach — coverage --exec (X1: rc 0 and 5/7 executed; X2: rc 1, bad_test's exit 1 named; the temp dir left empty) FAILED (~/$RD/_cov1.*, _cov2.*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — `cyrius build --target=js` with no selector on x86_64 macOS (see _co_js).
    _co_js ach cyrius_native r1 \
      || { echo "JS_FAIL: ach — cyrius build --target=js with no selector did not emit (J1), or --aarch64 --target=js was not refused by D20's line (J2) (~/$RD/_js*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.8.5: the README's program outside a project, against a home of this leg's own (see _co_outside).
    _co_outside ach cyrius_native r1 \
      || { echo "OUTSIDE_FAIL: ach — a program outside a project did not find the installed library (~/$RD/_ol*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — cyrius-lsp on x86_64 macOS (see _co_lsp): built by r1, unsigned (as every binary here);
    # ach has no ~/.cyrius, so the throwaway home is the only one.
    _co_lsp ach "./r1" r1 cyrius_native \
      && _co_lsp_check ach \
      || { echo "LSP_FAIL: ach — cyrius-lsp did not find cycc / publish the file's error / forward its environment under a launcher's minimal env (~/$RD/_lsp*.log, _lsp*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — the compiled cyriusly (the x86_64 tarball's bin/cyriusly) hands its children its
    # environment (see _co_cyly); built by r1.
    _co_cyly ach "./r1" \
      || { echo "CYLY_FAIL: ach — the compiled cyriusly's cmdtools child did not get its HOME / CYRIUS_HOME (~/$RD/_cyly*). NOT SELFHOST_OK."; exit 1; }
    ;;
  pi)
    # x86 ELF -> aarch64-emitting cross-compiler -> NATIVE aarch64 cycc.
    #
    # ⭐ v6.6.3 — this leg self-hosted src/main_aarch64.cyr ONLY: the CROSS source, an
    # x86-hosted compiler that happens to also build on ARM. The fork ARM users actually
    # install is src/main_aarch64_native.cyr (build/cycc-native-aarch64, and since 6.8.5 the
    # release archive's bin/cycc), and it was never built or self-hosted here.
    # That is the SAME SHAPE as the macOS rot this whole script
    # exists to prevent — a green cross-OS check that runs a compiler, just not the one that
    # ships. CI's aarch64-native job fixed precisely this at v6.0.68; the local gate was never
    # updated, so at 6.6.3 the full release gate passed GREEN on all four hosts while
    # #inline-before-a-declaration failed to compile on the native ARM fork. n1/n2 below close
    # it: the shipped native source must self-host byte-identical on real ARM hardware too.
    cat src/main_aarch64.cyr | "$CO_TMP"/_co_l  > "$CO_TMP"/_co_x   && chmod +x "$CO_TMP"/_co_x
    cat src/main_aarch64.cyr | "$CO_TMP"/_co_x  > "$CO_TMP"/_co_a64 && chmod +x "$CO_TMP"/_co_a64
    # The archive's bin/cycc, built as release.yml's aarch64 job builds it. CHANGELOG [6.8.5]
    cat src/main_aarch64_native.cyr | "$CO_TMP"/_co_x > "$CO_TMP"/_co_nat && chmod +x "$CO_TMP"/_co_nat
    _co_reap_stale pi
    ssh $SSHO pi "rm -rf ~/$RD && mkdir ~/$RD"
    scp -q $SSHO "$CO_TMP"/_co.tgz "$CO_TMP"/_co_a64 "$CO_TMP"/_co_nat "$CO_TMP"/_co_cx.cyx "$CO_TMP"/_co_cx.cyr "$CO_TMP"/_co_cxt.cyx "$CO_TMP"/_co_cxh.cyx "pi:~/$RD/"
    # Self-host twice + cmp, then cx C: build a NATIVE aarch64 cxvm with r1 and
    # run the portable .cyx I/O fixture — proves ESYSXLAT translates the guest's
    # runtime syscall number (incl. open→openat AT_FDCWD shift). Must exit 42.
    ssh $SSHO pi "cd ~/$RD && "'tar xzf _co.tgz && chmod +x _co_a64 \
      && cat src/main_aarch64.cyr | ./_co_a64 > r1 && chmod +x r1 \
      && cat src/main_aarch64.cyr | ./r1 > r2 \
      && cmp r1 r2 \
      && cat src/main_aarch64_native.cyr | ./_co_a64 > n1 && chmod +x n1 \
      && cat src/main_aarch64_native.cyr | ./n1 > n2 \
      && cmp n1 n2 \
      && cat programs/cxvm.cyr | ./r1 > cxvm && chmod +x cxvm \
      && (_cxrc=0; ./cxvm < _co_cx.cyx > /dev/null || _cxrc=$?; [ $_cxrc -eq 42 ]) \
      && (_ctrc=0; ./cxvm < _co_cxt.cyx > /dev/null || _ctrc=$?; [ $_ctrc -eq 255 ]) \
      && (_chrc=0; ./cxvm < _co_cxh.cyx > /dev/null || _chrc=$?; [ $_chrc -eq 77 ]) \
      && cat src/main_cx.cyr | ./r1 > cycc_cx && chmod +x cycc_cx \
      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx \
      && (_nrc=0; ./cxvm < _nat.cyx > /dev/null || _nrc=$?; [ $_nrc -eq 42 ]) \
      && cat cbt/cyrius.cyr | CYRIUS_DCE=1 ./n1 > cyrius_native 2> _cli.err && chmod +x cyrius_native \
      && ! grep -q "raw syscall" _cli.err \
      && printf "fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n" > _hello.cyr \
      && mkdir -p build && cp n1 build/cycc && CYRIUS_HOME=$PWD/_home CYRIUS_RESOLVED=1 ./cyrius_native run _hello.cyr > _run.out 2>&1'
    # 6.8.5 — `cyrius self` on the ARM hardware, as on rv. Then in a checkout as it comes, whose build/cycc is an x86_64
    # program (its first 20 bytes stand for it): the verb refuses and prints the command that builds this machine's own.
    # That command writes the bytes of the installed bin/cycc. Through 6.8.4 the archive held src/main_aarch64.cyr's
    # compiler, and the command wrote another one. CHANGELOG [6.8.5]
    ssh $SSHO pi "cd ~/$RD && "'CYRIUS_HOME=$PWD/_home CYRIUS_RESOLVED=1 ./cyrius_native self > _self.out 2>&1 \
      && grep -qxF "  PASS: cycc==cycc byte-identical" _self.out \
      && mkdir -p _own/bin && mv _co_nat _own/bin/cycc && mv build/cycc _n1 \
      && printf "\177ELF\2\1\1\0\0\0\0\0\0\0\0\0\2\0\076\0" > build/cycc \
      && (_s=0; CYRIUS_HOME=$PWD/_own CYRIUS_RESOLVED=1 ./cyrius_native self > _own.out 2>&1 || _s=$?; [ $_s -eq 1 ]) \
      && mv _n1 build/cycc && grep "/_own/bin/cycc\" < src/main_[a-z0-9_]*\.cyr > cycc\.new\$" _own.out > _own.sh \
      && sh _own.sh && cmp cycc.new _own/bin/cycc' \
      || { echo "SELF_FAIL: pi — cyrius self did not pass, or the command it prints does not write the installed bin/cycc (~/$RD/_self.out, _own.out, _own.sh, cycc.new). NOT SELFHOST_OK."; exit 1; }
    # 6.7.20 — `cyrius capacity` and the padded CYRIUS_TEST_TIMEOUT on the ARM hardware, as on ecb:
    # the aarch64 compilers printed no CYRIUS_STATS=1 meter either.
    ssh $SSHO pi "cd ~/$RD && "'D=$PWD && mkdir -p "_cap h/bin" _capp && cp n1 "_cap h/bin/cycc" && cp n1 "_cap h/bin/cycc_aarch64" \
      && cp cyrius_native "_cap h/bin/cyrius" && printf "[package]\nname = \"capp\"\nversion = \"0.1.0\"\n" > _capp/cyrius.cyml \
      && printf "var x = 42;\n" > _capp/m.cyr && printf "syscall(7, 0, 0, 3000);\nsyscall(60, 0);\n" > _capp/_slp.tcyr \
      && (cd _capp && HOME="$D/_home" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 "$D/_cap h/bin/cyrius" capacity m.cyr > "$D/_cap.log" 2>&1) \
      && grep -q "^cyrius stats:" _cap.log && grep -q "^  code_size: .* / 67108864\$" _cap.log && P=$(head -c 40000 /dev/zero | tr "\\0" x) \
      && (cd _capp && _trc=0; env -i PATH=/usr/bin:/bin HOME="$D/_home" PADV="$P" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=1 "$D/_cap h/bin/cyrius" test _slp.tcyr > "$D/_tmo.log" 2>&1 || _trc=$?; [ $_trc -ne 0 ]) \
      && grep -q "timed out after 1s" _tmo.log' \
      || { echo "CAP_FAIL: pi — cyrius capacity over a spaced home printed no meter (~/$RD/_cap.log), or a CYRIUS_TEST_TIMEOUT=1 behind 40 KB was ignored (~/$RD/_tmo.log)"; exit 1; }
    # 6.7.16 — the cx crossos leg on this host's cxvm (see CO_CXW above).
    _co_cxw_posix pi
    # v6.4.22 cx: native aarch64-Linux cycc_cx (brk arena — aarch64-Linux has brk)
    # compiles a .cyr → .cyx the native cxvm runs to 42. (macho/PE were the broken
    # arenas; pi confirms the per-target #ifdef keeps the Linux path working.)
    # ⭐ v6.6.4 — the CLI itself, BUILT AND RUN on the ARM hardware. This leg had never
    # touched cbt/: cbt/build.cyr's raw `syscall(110)` (x86 getppid = aarch64 timer_settime)
    # made every `cyrius run/test/bench` child exit 1 before execve on native aarch64 from
    # 6.5.19 to 6.6.3 (59 releases), and from 6.5.51 on the aarch64 build of the CLI printed
    # a raw-syscall warning for that line — nothing here built it, so nothing saw it. The native fork
    # (n1) compiles cbt/cyrius.cyr with ZERO raw-syscall warnings and `cyrius run` of a
    # hello must exit 0 (the tar now carries cbt/).
    # 6.6.20 — the native fork's flags on the hardware: --syntax-only (lint's pre-pass) on both
    # ARM compilers, --pie and CYRIUS_PIE=1 give an ET_DYN that runs to 42 (the native fork read
    # neither and wrote ET_EXEC), CYRIUS_MACHO_ARM=1 is refused by name with no output (it
    # wrote 0 bytes, rc 0 — the native fork has no Mach-O emitter), and CYRIUS_KERNEL=1 gives
    # the same kernel image (entry 0x40000078) as the aarch64 compiler r1 (it wrote a userland ELF).
    ssh $SSHO pi "cd ~/$RD && "'printf "fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n" > _so.cyr \
      && ./n1 --syntax-only < _so.cyr > /dev/null 2> _so.err && ! ./n1 < _so.cyr > /dev/null 2>> _so.err \
      && ./r1 --syntax-only < _so.cyr > /dev/null 2>> _so.err \
      && printf "fn main(): i64 { return 42; }\n" > _pm.cyr \
      && ./n1 --pie < _pm.cyr > _pie1 && CYRIUS_PIE=1 ./n1 < _pm.cyr > _pie2 \
      && [ "$(od -An -j16 -N2 -tx1 _pie1 | tr -d " \n")" = 0300 ] && [ "$(od -An -j16 -N2 -tx1 _pie2 | tr -d " \n")" = 0300 ] \
      && chmod +x _pie1 _pie2 && (_p=0; ./_pie1 || _p=$?; [ $_p -eq 42 ]) && (_p=0; ./_pie2 || _p=$?; [ $_p -eq 42 ]) \
      && (_m=0; CYRIUS_MACHO_ARM=1 ./n1 < _pm.cyr > _mo 2> _mo.err || _m=$?; [ $_m -eq 1 ] && [ ! -s _mo ] && grep -q CYRIUS_MACHO_ARM _mo.err) \
      && printf "var x = 1;\n" > _k.cyr && CYRIUS_KERNEL=1 ./n1 < _k.cyr > _k1 && CYRIUS_KERNEL=1 ./r1 < _k.cyr > _k2 \
      && cmp -s _k1 _k2 && [ "$(od -An -j24 -N8 -tx8 _k1 | tr -d " \n")" = 0000000040000078 ]' \
      || { echo "FLAG_FAIL: pi — the native compiler mishandled --syntax-only / --pie / CYRIUS_PIE / CYRIUS_MACHO_ARM / CYRIUS_KERNEL (~/$RD/_so.err, _pie1, _pie2, _mo.err, _k1)"; exit 1; }
    # 6.7.21 (a43) — the x86-only output-format knobs (CYRIUS_TARGET_WIN / _EFI: a PE, CYRIUS_MACHO: an x86_64
    # Mach-O, CYRIUS_TARGET_AGNOS) on both ARM compilers: refused before the compile, rc 1, no output, stderr
    # exactly one line naming the first knob set (EFI over WIN, then MACHO, then AGNOS) and the compiler — the
    # native one (n1) itself, r1 (main_aarch64.cyr) cycc_aarch64's line; n1 refuses CYRIUS_MACHO_ARM=1 first, as
    # cycc does. Through 6.7.20 each wrote its plain aarch64 ELF, rc 0. The four at `=0` name no format: the plain
    # image. fork_flag_parity.sh's a64fmt rows (qemu) hold the same; this is the hardware. CHANGELOG [6.7.21]
    ssh $SSHO pi "cd ~/$RD && "'printf "fn main(): i64 { return 42; }\n" > _fm.cyr \
      && _fk() { _c=$1; shift; _f=0; env "$@" $_c < _fm.cyr > _fk.out 2> _fk.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _fk.out ] && [ "$(cat _fk.err)" = "$W" ]; } \
      && for c in ./n1 ./r1; do \
           if [ $c = ./n1 ]; then T=" requires the x86_64 backend; this is the native aarch64-Linux cycc (aarch64 ELF only). Use cycc on x86_64 Linux."; \
           else T=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_aarch64."; fi; \
           W="error: CYRIUS_TARGET_WIN=1$T" && _fk $c CYRIUS_TARGET_WIN=1 && _fk $c CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_WIN=1 \
           && W="error: CYRIUS_TARGET_EFI=1$T" && _fk $c CYRIUS_TARGET_EFI=1 && _fk $c CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
           && W="error: CYRIUS_MACHO=1$T" && _fk $c CYRIUS_MACHO=1 && _fk $c CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1 \
           && W="error: CYRIUS_TARGET_AGNOS=1$T" && _fk $c CYRIUS_TARGET_AGNOS=1 \
           && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" && _fk $c CYRIUS_FAE=1 \
           && $c < _fm.cyr > _fk0 2> /dev/null && [ -s _fk0 ] \
           && env CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_EFI=0 CYRIUS_MACHO=0 CYRIUS_TARGET_AGNOS=0 $c < _fm.cyr > _fk1 2> /dev/null && cmp -s _fk0 _fk1 || exit 1; \
         done \
      && W="error: CYRIUS_MACHO_ARM=1: this native aarch64-Linux cycc has no Mach-O emitter (use cycc on an Apple Silicon Mac, or cycc_aarch64 on x86_64 Linux)" \
      && _fk ./n1 CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1' \
      || { echo "FMT_FAIL: pi — an x86-only format knob was not refused before the compile by the native compiler n1 or by r1 (rc 1, no output, only its line), or the knobs at =0 changed the image (~/$RD/_fk.err, _fk.out, _fk0, _fk1)"; exit 1; }
    # 6.7.21 (a44) — the native cycc_cx (built above from src/main_cx.cyr) reads the output knobs from its own
    # environment and argv and refuses each before the compile: rc 1, no .cyx, stderr exactly one line — a PE /
    # Mach-O / agnos knob a43's line naming ./build/cycc_cx, CYRIUS_MACHO_ARM=1 cycc's, CYRIUS_PIE=1 and --pie the
    # PIE line, CYRIUS_KERNEL=1 a `kernel;` source's. Through 6.7.20 it wrote the plain .cyx, rc 0. The knobs at
    # `=0` name nothing: _nat.cyx byte for byte. fork_flag_parity.sh's cxfmt rows hold the rest. CHANGELOG [6.7.21]
    ssh $SSHO pi "cd ~/$RD && "'_ck() { _f=0; env "$@" ./cycc_cx $A < _co_cx.cyr > _ck.out 2> _ck.err || _f=$?; [ $_f -eq 1 ] && [ ! -s _ck.out ] && [ "$(cat _ck.err)" = "$W" ]; } \
      && X=" requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx." && P=" select two emit targets (PIE names an ELF output, and a .cyx is none); set one" && A= \
      && W="error: CYRIUS_TARGET_WIN=1$X" && _ck CYRIUS_TARGET_WIN=1 && W="error: CYRIUS_TARGET_EFI=1$X" && _ck CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 \
      && W="error: CYRIUS_MACHO=1$X" && _ck CYRIUS_MACHO=1 && W="error: CYRIUS_TARGET_AGNOS=1$X" && _ck CYRIUS_TARGET_AGNOS=1 \
      && W="error: CYRIUS_MACHO_ARM=1 requires the aarch64 backend. Use ./build/cycc_aarch64, not ./build/cycc_cx." && _ck CYRIUS_MACHO_ARM=1 CYRIUS_TARGET_WIN=1 \
      && W="error: the cx bytecode output and CYRIUS_PIE=1$P" && _ck CYRIUS_PIE=1 \
      && W="error: the cx bytecode output and --pie$P" && A=--pie && _ck && A= \
      && W="error: \`kernel;\` is not supported by the cx bytecode backend (a .cyx is a cxvm program; there is no kernel image or shared object to emit)" && _ck CYRIUS_KERNEL=1 \
      && Q=$(printf "\047") && W="error: CYRIUS_FAE=1 writes agnos${Q}s own format: it needs CYRIUS_TARGET_AGNOS=1" && _ck CYRIUS_FAE=1 \
      && env CYRIUS_TARGET_WIN=0 CYRIUS_MACHO_ARM=0 CYRIUS_PIE=0 CYRIUS_KERNEL=0 ./cycc_cx < _co_cx.cyr > _ck0 2> /dev/null && cmp -s _ck0 _nat.cyx' \
      || { echo "CXK_FAIL: pi — the native cycc_cx did not refuse an output knob before the compile (rc 1, no .cyx, only its line), or the knobs at =0 changed its .cyx (~/$RD/_ck.err, _ck.out, _ck0)"; exit 1; }
    # 6.7.15 (D38) — the TypeScript front end on both ARM compilers (n1, the native fork; r1,
    # main_aarch64.cyr): --parse-ts exits 0 on a clean .ts and 1 on a bad one, and `--emit-js
    # <file>` writes x86_64 Linux's bytes. Until 6.7.15 every compiler but x86_64 Linux's skipped
    # the flags and compiled the TypeScript as cyrius (the aarch64 tarball's ts_test_runner
    # reported every file failed).
    ssh $SSHO pi "cd ~/$RD && "'printf "let x: number = 1;\n" > _ts.ts && printf "let x: number = ;\n" > _tsb.ts && printf "let x = 1;\n" > _ts.want \
      && ./n1 --parse-ts < _ts.ts > /dev/null 2> _ts.err && ./r1 --parse-ts < _ts.ts > /dev/null 2>> _ts.err \
      && (_t=0; ./n1 --parse-ts < _tsb.ts > /dev/null 2>> _ts.err || _t=$?; [ $_t -eq 1 ]) \
      && (_t=0; ./r1 --parse-ts < _tsb.ts > /dev/null 2>> _ts.err || _t=$?; [ $_t -eq 1 ]) \
      && ./n1 --emit-js _ts.ts > _ts.js 2>> _ts.err && cmp -s _ts.js _ts.want \
      && ./r1 --emit-js _ts.ts > _ts2.js 2>> _ts.err && cmp -s _ts2.js _ts.want' \
      || { echo "TS_FAIL: pi — cycc --parse-ts / --emit-js did not run the TypeScript front end (~/$RD/_ts.err, _ts.js, _ts2.js)"; exit 1; }
    # 6.7.10 (P5-B) — execution coverage on real ARM: the native CLI with n1 (main_aarch64_native, the
    # fork ARM users install) as cycc. X2 runs programs/*_test.cyr, so asm_test.cyr's aarch64-Linux
    # exit_group must be named as leaving no record (see _co_cov_stage).
    _co_cov_stage '["programs/*_test.cyr"]' \
      && _co_cov_posix pi cyrius_native n1 \
      && _co_cov_check pi '4 (1 .tcyr, 3 program(s)), 2 failed' '  FAIL: programs/asm_test.cyr (exited 0 but left no coverage record' \
      || { echo "SELFHOST_FAIL: pi — coverage --exec (X1: rc 0 and 5/7 executed; X2: rc 1, bad_test's exit 1 and asm_test's missing record named; the temp dir left empty) FAILED (~/$RD/_cov1.*, _cov2.*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — `cyrius build --target=js` with no selector on aarch64 Linux (see _co_js): the native
    # CLI with n1 (the native fork ARM users install) as cycc.
    _co_js pi cyrius_native n1 \
      || { echo "JS_FAIL: pi — cyrius build --target=js with no selector did not emit (J1), or --aarch64 --target=js was not refused by D20's line (J2) (~/$RD/_js*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.8.5: the README's program outside a project, against a home of this leg's own (see _co_outside).
    _co_outside pi cyrius_native n1 \
      || { echo "OUTSIDE_FAIL: pi — a program outside a project did not find the installed library (~/$RD/_ol*). NOT SELFHOST_OK."; exit 1; }
    ;;
  rv)
    # 6.8.1 — Linux riscv64 (an Orange Pi RV2; the user's D2). ONE driver, src/main_riscv64.cyr, is the compiler on the
    # x86_64 host and on the board, so the three generations are one file: r0 (built here by the x86_64-hosted compiler)
    # writes r1 on the board, r1 writes r2, and all three are the same bytes. docs/adr/008-riscv64-target.md
    # `cyrius self` is the check a user has: 6.8.1's CLI took a riscv64 host for x86_64 and failed it (6.8.2).
    cat src/main_riscv64.cyr | "$CO_TMP"/_co_l > "$CO_TMP"/_co_rx && chmod +x "$CO_TMP"/_co_rx
    cat src/main_riscv64.cyr | "$CO_TMP"/_co_rx > "$CO_TMP"/_co_r0 && chmod +x "$CO_TMP"/_co_r0
    _co_reap_stale rv
    ssh $SSHO rv "rm -rf ~/${RD:?} && mkdir ~/${RD:?}"
    scp -q $SSHO "$CO_TMP"/_co.tgz "$CO_TMP"/_co_r0 "$CO_TMP"/_co_cx.cyx "$CO_TMP"/_co_cx.cyr "$CO_TMP"/_co_cxt.cyx "$CO_TMP"/_co_cxh.cyx "rv:~/$RD/"
    ssh $SSHO rv "cd ~/$RD && "'tar xzf _co.tgz && chmod +x _co_r0 \
      && cat src/main_riscv64.cyr | ./_co_r0 > r1 && chmod +x r1 \
      && cat src/main_riscv64.cyr | ./r1 > r2 \
      && cmp _co_r0 r1 && cmp r1 r2 \
      && cat programs/cxvm.cyr | ./r1 > cxvm && chmod +x cxvm \
      && (_cxrc=0; ./cxvm < _co_cx.cyx > /dev/null || _cxrc=$?; [ $_cxrc -eq 42 ]) \
      && (_ctrc=0; ./cxvm < _co_cxt.cyx > /dev/null || _ctrc=$?; [ $_ctrc -eq 255 ]) \
      && (_chrc=0; ./cxvm < _co_cxh.cyx > /dev/null || _chrc=$?; [ $_chrc -eq 77 ]) \
      && cat src/main_cx.cyr | ./r1 > cycc_cx && chmod +x cycc_cx \
      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx && cmp _nat.cyx _co_cx.cyx \
      && (_nrc=0; ./cxvm < _nat.cyx > /dev/null || _nrc=$?; [ $_nrc -eq 42 ]) \
      && cat cbt/cyrius.cyr | CYRIUS_DCE=1 ./r1 > cyrius_native 2> _cli.err && chmod +x cyrius_native \
      && ! grep -q "raw syscall" _cli.err \
      && printf "fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n" > _hello.cyr \
      && mkdir -p build && cp r1 build/cycc && CYRIUS_HOME=$PWD/_home CYRIUS_RESOLVED=1 ./cyrius_native run _hello.cyr > _run.out 2>&1 \
      && CYRIUS_HOME=$PWD/_home CYRIUS_RESOLVED=1 ./cyrius_native self > _self.out 2>&1 && grep -qxF "  PASS: cycc==cycc byte-identical" _self.out' \
      || { echo "SELFHOST_FAIL: rv — r0 == r1 == r2, the native cxvm (_co_cx 42, _co_cxt 255, _co_cxh 77), the native cycc_cx's .cyx, or the native CLI's run or self (_run.out, _self.out) FAILED (~/$RD). NOT SELFHOST_OK."; exit 1; }
    # The cx crossos leg on this host's cxvm (see CO_CXW above), as on pi.
    _co_cxw_posix rv
    # `cyrius capacity` over a spaced home and the padded CYRIUS_TEST_TIMEOUT, as on pi.
    ssh $SSHO rv "cd ~/$RD && "'D=$PWD && mkdir -p "_cap h/bin" _capp && cp r1 "_cap h/bin/cycc" \
      && cp cyrius_native "_cap h/bin/cyrius" && printf "[package]\nname = \"capp\"\nversion = \"0.1.0\"\n" > _capp/cyrius.cyml \
      && printf "var x = 42;\n" > _capp/m.cyr && printf "syscall(7, 0, 0, 3000);\nsyscall(60, 0);\n" > _capp/_slp.tcyr \
      && (cd _capp && HOME="$D/_home" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 "$D/_cap h/bin/cyrius" capacity m.cyr > "$D/_cap.log" 2>&1) \
      && grep -q "^cyrius stats:" _cap.log && grep -q "^  code_size: .* / 67108864\$" _cap.log && P=$(head -c 40000 /dev/zero | tr "\\0" x) \
      && (cd _capp && _trc=0; env -i PATH=/usr/bin:/bin HOME="$D/_home" PADV="$P" CYRIUS_HOME="$D/_cap h" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=1 "$D/_cap h/bin/cyrius" test _slp.tcyr > "$D/_tmo.log" 2>&1 || _trc=$?; [ $_trc -ne 0 ]) \
      && grep -q "timed out after 1s" _tmo.log' \
      || { echo "CAP_FAIL: rv — cyrius capacity over a spaced home printed no meter (~/$RD/_cap.log), or a CYRIUS_TEST_TIMEOUT=1 behind 40 KB was ignored (~/$RD/_tmo.log)"; exit 1; }
    # The flags: --syntax-only, --pie and CYRIUS_PIE=1 (an ET_DYN that runs), W^X off, every knob that names another
    # image format refused before the compile (rc 1, no output, one line naming it), and CYRIUS_KERNEL=1, which this
    # compiler takes since 6.8.4: a riscv64 ELF entered at 0x80200000, the bytes that `kernel;` gives. CHANGELOG [6.8.4]
    ssh $SSHO rv "cd ~/$RD && "'printf "fn f(): i64 { return not_declared_anywhere; }\nvar r = f();\n" > _so.cyr \
      && ./r1 --syntax-only < _so.cyr > /dev/null 2> _so.err && ! ./r1 < _so.cyr > /dev/null 2>> _so.err \
      && printf "fn main(): i64 { return 42; }\n" > _pm.cyr \
      && ./r1 --pie < _pm.cyr > _pie1 && CYRIUS_PIE=1 ./r1 < _pm.cyr > _pie2 && CYRIUS_WX=0 ./r1 < _pm.cyr > _wx0 \
      && [ "$(od -An -j16 -N2 -tx1 _pie1 | tr -d " \n")" = 0300 ] && cmp -s _pie1 _pie2 \
      && chmod +x _pie1 _wx0 && (_p=0; ./_pie1 || _p=$?; [ $_p -eq 42 ]) && (_p=0; ./_wx0 || _p=$?; [ $_p -eq 42 ]) \
      && for k in CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_TARGET_AGNOS CYRIUS_FAE; do \
           _f=0; env $k=1 ./r1 < _pm.cyr > _fk.out 2> _fk.err || _f=$?; \
           [ $_f -eq 1 ] && [ ! -s _fk.out ] && [ "$(grep -c "" _fk.err)" = 1 ] && grep -q "^error: $k=1 " _fk.err || exit 1; \
         done \
      && { echo "kernel;"; cat _pm.cyr; } > _k.cyr && CYRIUS_KERNEL=1 ./r1 < _pm.cyr > _k1 2> _k.err && ./r1 < _k.cyr > _k2 2>> _k.err \
      && cmp -s _k1 _k2 && [ "$(od -An -j16 -N16 -tx1 _k1 | tr -d " \n")" = 0200f300010000000000208000000000 ]' \
      || { echo "FLAG_FAIL: rv — the native compiler mishandled --syntax-only / --pie / CYRIUS_PIE / CYRIUS_WX=0 / CYRIUS_KERNEL, or did not refuse another format's knob by name (~/$RD/_so.err, _pie1, _pie2, _wx0, _fk.err, _k1, _k2, _k.err)"; exit 1; }
    ssh $SSHO rv "cd ~/$RD && "'printf "let x: number = 1;\n" > _ts.ts && printf "let x: number = ;\n" > _tsb.ts && printf "let x = 1;\n" > _ts.want \
      && ./r1 --parse-ts < _ts.ts > /dev/null 2> _ts.err \
      && (_t=0; ./r1 --parse-ts < _tsb.ts > /dev/null 2>> _ts.err || _t=$?; [ $_t -eq 1 ]) \
      && ./r1 --emit-js _ts.ts > _ts.js 2>> _ts.err && cmp -s _ts.js _ts.want' \
      || { echo "TS_FAIL: rv — cycc --parse-ts / --emit-js did not run the TypeScript front end (~/$RD/_ts.err, _ts.js)"; exit 1; }
    _co_cov_stage '["programs/*_test.cyr"]' \
      && _co_cov_posix rv cyrius_native r1 \
      && _co_cov_check rv '4 (1 .tcyr, 3 program(s)), 2 failed' '  FAIL: programs/asm_test.cyr (exited 0 but left no coverage record' \
      || { echo "SELFHOST_FAIL: rv — coverage --exec (X1: rc 0 and 5/7 executed; X2: rc 1, bad_test's exit 1 and asm_test's missing record named; the temp dir left empty) FAILED (~/$RD/_cov1.*, _cov2.*). NOT SELFHOST_OK."; exit 1; }
    _co_js rv cyrius_native r1 \
      || { echo "JS_FAIL: rv — cyrius build --target=js with no selector did not emit (J1), or --aarch64 --target=js was not refused by D20's line (J2) (~/$RD/_js*.out). NOT SELFHOST_OK."; exit 1; }
    # 6.8.5: the README's program outside a project, against a home of this leg's own (see _co_outside).
    _co_outside rv cyrius_native r1 \
      || { echo "OUTSIDE_FAIL: rv — a program outside a project did not find the installed library (~/$RD/_ol*). NOT SELFHOST_OK."; exit 1; }
    # 6.8.4 — the release archive, installed here as a user installs it. GitHub has no riscv64 machine, so this leg is where a
    # broken package stops a tag. The archive comes from the release job's own builder. install.sh runs with a HOME of its own,
    # and the archive's .sha256 must be there: without one it installs a local archive unchecked. Then what a user does next,
    # each step named when it fails. The signature is made here, by this tree's cyrsign with a key of this run. CHANGELOG [6.8.4]
    V=$(tr -d '[:space:]' < VERSION); TB="cyrius-$V-riscv64-linux.tar.gz"; _id="$CO_TMP/_co_dist"
    sh scripts/build-linux-riscv64-tarball.sh "$_id" > "$CO_TMP"/_co_dist.out 2>&1 \
      || { tail -3 "$CO_TMP"/_co_dist.out; echo "INSTALL_FAIL: rv — scripts/build-linux-riscv64-tarball.sh failed. NOT SELFHOST_OK."; exit 1; }
    cat programs/cyrsign.cyr | "$CO_TMP"/_co_l > "$CO_TMP"/_co_sign 2> /dev/null && chmod +x "$CO_TMP"/_co_sign \
      && "$CO_TMP"/_co_sign keygen > "$_id/key" && sed -n 's/^pub *//p' "$_id/key" > "$_id/t.pub" \
      && CYRIUS_RELEASE_SK=$(sed -n 's/^seed *//p' "$_id/key") "$CO_TMP"/_co_sign sign "$_id/$TB.sha256" > /dev/null \
      || { echo "INSTALL_FAIL: rv — the archive's .sha256 could not be signed here. NOT SELFHOST_OK."; exit 1; }
    cat > "$_id/_co_inst.sh" <<'INST'
# sh _co_inst.sh <version> <archive>, in the directory that holds the archive
V=$1; TB=$2; D=$(pwd)
no() { echo "  install on rv: $1$([ -z "${2:-}" ] || echo ": $(grep . "$D/$2" | tail -1 | cut -c1-200)") ($D)"; exit 1; }
export HOME="$D/h" CYRIUS_HOME="$D/ih" PATH="$D/ih/bin:$PATH"
mkdir "$HOME" || no "its HOME could not be made"
[ -f "$TB.sha256" ] || no "the archive came without its .sha256"
CYRIUS_VERSION=$V CYRIUS_INSTALL_TARBALL="$D/$TB" sh install.sh > inst.out 2>&1 || no "install.sh failed" inst.out
grep -q "checksum verified" inst.out || no "install.sh did not check the archive against its .sha256" inst.out
cyrius version > ver.out 2>&1; [ "$(cat ver.out)" = "cyrius $V" ] || no "cyrius version is not cyrius $V" ver.out
cmp ih/bin/cycc ../_co_r0 > cmp.out 2>&1 || no "bin/cycc is not the compiler that this leg proved" cmp.out
cyrsign verify "$TB.sha256" "$TB.sha256.sig" t.pub > sig.out 2>&1 || no "cyrsign refuses a signature made on x86_64" sig.out
if cyrsign verify install.sh "$TB.sha256.sig" t.pub > sig2.out 2>&1; then no "cyrsign takes a signature for another file" sig2.out; fi
sh funcgate-posix.sh "$D/ih/bin/cyrius" "$D/flow" "$D/ih" > flow.out 2>&1 && grep -q "^FUNCGATE_OK" flow.out || no "the consumer flow (funcgate-posix.sh)" flow.out
cyrius init small > init.out 2>&1 && cd small || no "cyrius init" init.out
cyrius test > ../test.out 2>&1 && grep -q "^[1-9][0-9]* passed, 0 failed" ../test.out || no "cyrius test in a new project" test.out
cyrius build --target=cx src/main.cyr a.cyx > ../cx.out 2>&1 || no "cyrius build --target=cx" cx.out
cyrius run a.cyx > ../run.out 2>&1 && grep -qx "hello from small" ../run.out || no "cyrius run a.cyx" run.out
echo "  the release archive on rv: install.sh checks and installs it; bin/cycc is r0; init, deps, build, test, a .cyx and cyrsign work"
INST
    ssh $SSHO rv "mkdir ~/$RD/inst"
    scp -q $SSHO scripts/install.sh scripts/funcgate-posix.sh "$_id/_co_inst.sh" "$_id/t.pub" "$_id/$TB" "$_id/$TB.sha256" "$_id/$TB.sha256.sig" "rv:~/$RD/inst/"
    ssh $SSHO rv "cd ~/$RD/inst && sh _co_inst.sh $V $TB" \
      || { echo "INSTALL_FAIL: rv — the release archive did not install on the board, or what it installed does not work (~/$RD/inst). NOT SELFHOST_OK."; exit 1; }
    ;;
  cass)
    # x86 ELF -> PE-emitting cross-compiler (cycc_win) -> native PE cycc.exe.
    cat src/main_win.cyr | "$CO_TMP"/_co_l > "$CO_TMP"/_co_w && chmod +x "$CO_TMP"/_co_w
    cat src/main_win.cyr | "$CO_TMP"/_co_w > "$CO_TMP"/_co_exe
    printf 'fn main() { return 42; }' > "$CO_TMP"/_co_ec.cyr
    # v6.4.14 — run under C:\cyrius-tests, the dir cass has a standing Windows
    # Defender exclusion for. The old %USERPROFILE%\_cyaud was NOT excluded, so
    # Defender's ML classifier (Bearfoos.A!ml) could QUARANTINE a freshly-built
    # cycc.exe mid-run → 0-byte output → a FALSE self-host FAIL on a perfectly
    # good compiler. Writing to the excluded root makes the verdict trustworthy.
    # ⛔ ORPHAN REAPING — this leg must be re-runnable without a human. A test that hangs
    # on Windows is killed by the per-test `timeout`, but that only kills the LOCAL ssh:
    # the remote lib-test binary keeps running and holds a file lock on its directory.
    # Measured once: one orphaned `_lt.exe` (PID 3336) blocked the whole leg until it was
    # killed by hand. v6.6.6 moved the reap to the EXIT trap and made it name THIS run's
    # image ($WLT) — the old `taskkill /F /IM _lt.exe` at setup killed any concurrent
    # run's child, which is the same collision this bite is removing. Our directory is
    # per-run, so a previous run's orphan can no longer block setup either.
    _co_reap_stale cass
    ssh $SSHO cass 'cmd /c "mkdir C:\cyrius-tests\'"$RD"'"'
    scp -q $SSHO "$CO_TMP"/_co.tgz "cass:$WRDS"/_co.tgz
    scp -q $SSHO "$CO_TMP"/_co_exe "cass:$WRDS"/cycc.exe
    scp -q $SSHO "$CO_TMP"/_co_ec.cyr "cass:$WRDS"/_ec.cyr
    scp -q $SSHO "$CO_TMP"/_co_cx.cyx "cass:$WRDS"/_co_cx.cyx
    scp -q $SSHO "$CO_TMP"/_co_cx.cyr "cass:$WRDS"/_co_cx.cyr
    scp -q $SSHO "$CO_TMP"/_co_cxt.cyx "cass:$WRDS"/_co_cxt.cyx
    scp -q $SSHO "$CO_TMP"/_co_cxh.cyx "cass:$WRDS"/_co_cxh.cyx
    # cmd.exe for `<` redirection. The &&-chain stops at the first failure and
    # cmd /c returns that command's exit code, which ssh propagates back, so a
    # broken cycc.exe (emits 0 code today) fails the gate for the right reason.
    # Then the v6.0.54 exit-code guard (the WIN analog of the ecb leg's v6.0.37
    # guard): a `fn main(){return 42;}` program compiled by the NATIVE cycc.exe
    # must exit 42. The byte-identity `fc /b` above does NOT catch the rot-class
    # where main_win.cyr's DCE stubs `fn main` / never auto-calls it (the bug
    # fixed in v6.0.54). `cmd /v` is REQUIRED — bare `%errorlevel%` expands at
    # parse time and falsely reads 0 (feedback_windows_errorlevel_test_wrapper).
    # v6.4.14 — the cass leg is the ONE host that splits its checks across
    # MULTIPLE ssh invocations joined by LOCAL `&&`. That is a set -e FALSE-PASS
    # trap: POSIX `set -e` IGNORES a failure of any command in an AND-OR list
    # OTHER THAN THE LAST. So if the FIRST ssh (the self-host `fc /b c2.exe
    # c3.exe`) FAILS, the chain short-circuits, set -e does NOT fire, and the
    # script falls straight through to `echo SELFHOST_OK` below — reporting a
    # GREEN verdict on a BROKEN Windows self-host. (ecb/ach/pi are safe: each is
    # a SINGLE ssh whose remote `&&`-chain exit ssh propagates, so a nonzero ssh
    # is a standalone command that set -e catches.) A broken cass PE self-host
    # slipped past as SELFHOST_OK exactly this way. Wrap the whole chain in an
    # explicit `if` so ANY leg's failure is a hard, visible exit 1 — never masked.
    if ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && tar xzf _co.tgz && cycc.exe < src\main_win.cyr > c2.exe && c2.exe < src\main_win.cyr > c3.exe && fc /b c2.exe c3.exe"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < _ec.cyr > _ec.exe && _ec.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < tests\win\callptr_real_win64.cyr > cpr.exe && cpr.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < tests\win\nanosleep_pe.cyr > nsp.exe && nsp.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < tests\win\var_syscall_arity_pe.cyr > vsa.exe && vsa.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < tests\win\dir_list_pe.cyr > dlp.exe && dlp.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < tests\win\async_iocp_pe.cyr > aip.exe && aip.exe & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < programs\cxvm.cyr > cxvm.exe && cxvm.exe < _co_cx.cyx > nul & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && cxvm.exe < _co_cxt.cyx > nul & if !errorlevel! NEQ 255 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && cxvm.exe < _co_cxh.cyx > nul & if !errorlevel! NEQ 78 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe < src\main_cx.cyr > cycc_cx.exe && cycc_cx.exe < _co_cx.cyr > nat.cyx && cxvm.exe < nat.cyx > nul & if !errorlevel! NEQ 42 (exit 1) else (exit 0)"'; then
      :   # all cass legs passed (self-host fixpoint + the 5 exit-42 guards + cx-C portable-.cyx I/O + the 6.6.11 cx thread fixture + the 6.7.15 cx host-dispatch fixture + v6.4.22 native cycc_cx compile→run round-trip)
    else
      echo "SELFHOST_FAIL: cass — Windows self-host fixpoint (fc /b c2.exe c3.exe) or an exit-code guard FAILED (rc=$?). NOT SELFHOST_OK."
      exit 1
    fi
    # 6.7.21 (a44) — the native cycc_cx.exe (built above by c2.exe) refuses an output knob from its own environment:
    # rc 1, no .cyx, exactly a43's line naming ./build/cycc_cx; CYRIUS_TARGET_WIN=0 names nothing (nat.cyx's .cyx
    # byte for byte). Through 6.7.20 it wrote the plain .cyx, rc 0. CHANGELOG [6.7.21]
    if ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_TARGET_WIN=1&& cycc_cx.exe < _co_cx.cyr > _ck.out 2> _ck.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)"' \
       && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_TARGET_WIN=0&& cycc_cx.exe < _co_cx.cyr > _ck0 2> _ck0.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)"' \
       && scp -q $SSHO "cass:$WRDS/_ck.out" "cass:$WRDS/_ck.err" "cass:$WRDS/_ck0" "cass:$WRDS/nat.cyx" "$CO_TMP/" \
       && [ ! -s "$CO_TMP/_ck.out" ] && [ "$(tr -d '\r' < "$CO_TMP/_ck.err")" = "error: CYRIUS_TARGET_WIN=1 requires the x86_64 backend. Use ./build/cycc, not ./build/cycc_cx." ] \
       && cmp -s "$CO_TMP/_ck0" "$CO_TMP/nat.cyx"; then
      :
    else
      echo "CXK_FAIL: cass — the native cycc_cx.exe did not refuse CYRIUS_TARGET_WIN=1 (rc 1, no .cyx, only its line), or CYRIUS_TARGET_WIN=0 changed its .cyx (C:\cyrius-tests\\$RD\_ck.err, _ck.out, _ck0)"
      exit 1
    fi
    # 6.7.16 — the cx crossos leg on cass's cxvm.exe (see CO_CXW above): the rows with no Windows
    # route are named as not run (6.7.16's D28).
    _co_cxw_cass
    # 6.7.15 (D38) — the TypeScript front end on cycc.exe (c2.exe): --parse-ts exits 0 on a clean
    # .ts and 1 on a bad one, and `--emit-js <file>` writes x86_64 Linux's bytes. Until 6.7.15 every
    # compiler but x86_64 Linux's skipped the flags and compiled the TypeScript as cyrius.
    printf 'let x: number = 1;\n' > "$CO_TMP"/_co_ts.ts
    printf 'let x: number = ;\n' > "$CO_TMP"/_co_tsb.ts
    printf 'let x = 1;\n' > "$CO_TMP"/_co_ts.want
    scp -q $SSHO "$CO_TMP"/_co_ts.ts "cass:$WRDS"/_ts.ts
    scp -q $SSHO "$CO_TMP"/_co_tsb.ts "cass:$WRDS"/_tsb.ts
    scp -q $SSHO "$CO_TMP"/_co_ts.want "cass:$WRDS"/_ts.want
    if ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe --parse-ts < _ts.ts > nul 2> _ts.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe --parse-ts < _tsb.ts > nul 2>> _ts.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)"' \
      && ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && c2.exe --emit-js _ts.ts > _ts.js 2>> _ts.err && fc /b _ts.js _ts.want > nul"'; then
      :
    else
      echo "TS_FAIL: cass — cycc.exe --parse-ts / --emit-js did not run the TypeScript front end (C:\cyrius-tests\$RD\_ts.err, _ts.js)"
      exit 1
    fi
    # v6.6.5 (bite 8, round-3 review) — THE WINDOWS CLI SPAWN, ON THE HARDWARE. Until
    # 6.6.5 every `cyrius` verb that starts another process (lint/fmt/doc/vet/deny/
    # api-surface spawn a tool; run/test/tests/bench/fuzz run the program) went through
    # sys_fork/sys_waitpid, which are -38 stubs on PE — so on a Windows install NONE of
    # them ever worked, and nothing here ran the CLI at all (the legs above run cycc.exe
    # and programs it builds). tests/tcyr/crossos/tool_spawn_roundtrip.tcyr does not
    # cover it: it spawns through the same lib pair but never builds cyrius.exe.
    # The layout is the SHIPPED one, the CLI with CYRIUS_DCE=1 as its archive has it — only
    # `*.exe` names (the .exe arm of _tool_path),
    # cycc.exe present (so lint's syntax pre-pass needs the private temp dir, which used
    # to be a literal "/tmp" + a raw getpid that is unrouted on PE). TEMP is pointed at
    # the Defender-excluded root: the compiled `run.exe` lands under %TEMP%, and a
    # freshly-built unsigned PE outside the exclusion is exactly what Bearfoos.A!ml
    # quarantines (CLAUDE.md, cass gotchas). Expected: the filed repro 2/2, plain lint
    # 0, and `run argc a b c` == 4 (argv[0] + 3). `set X=v&&` has NO space before && —
    # cmd keeps a trailing space in the value otherwise.
    cat cbt/cyrius.cyr       | CYRIUS_DCE=1 "$CO_TMP"/_co_w > "$CO_TMP"/_co_cli.exe
    cat programs/cyrlint.cyr | "$CO_TMP"/_co_w > "$CO_TMP"/_co_lint.exe
    printf '# a deferred item with no tracking pointer\nfn f(): i64 { return 0; }\n' > "$CO_TMP"/_co_ld.cyr
    # v6.6.5 (bite 9) — the WRAPPED form, with CRLF line ends: cyrlint.exe must join the two
    # comment lines into one paragraph with CR counted as whitespace (a Windows checkout's
    # line ends), or `later bite` is never seen and this exits 0. Linux proves the logic
    # (tests/gates/toolchain/cyrlint_cross_line.sh axis 3); this proves the shipped PE build.
    printf '# The immediate-offset form is a later\r\n# bite.\r\nfn f(): i64 { return 0; }\r\n' > "$CO_TMP"/_co_split.cyr
    printf 'include "lib/args.cyr"\nfn main(): i64 { args_init(); return argc(); }\nvar r = main();\nsyscall(60, r);\n' > "$CO_TMP"/_co_argc.cyr
    ssh $SSHO cass 'cmd /c "mkdir C:\cyrius-tests\'"$RD"'\wh\bin & mkdir C:\cyrius-tests\'"$RD"'\wtmp"'
    scp -q $SSHO "$CO_TMP"/_co_cli.exe "cass:$WRDS"/wh/bin/cyrius.exe
    scp -q $SSHO "$CO_TMP"/_co_lint.exe "cass:$WRDS"/wh/bin/cyrlint.exe
    scp -q $SSHO "$CO_TMP"/_co_exe "cass:$WRDS"/wh/bin/cycc.exe
    # 6.8.2: --target=cx, with the cycc_cx.exe and cxvm.exe this leg built: 21 from cxvm.exe, 20 is a program of the host
    printf '#ifdef CYRIUS_TARGET_CX\nsyscall(60, 21);\n#endif\nsyscall(60, 20);\n' > "$CO_TMP"/_co_tgt.cyr
    ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && copy cycc_cx.exe wh\bin > nul && copy cxvm.exe wh\bin > nul"'
    scp -q $SSHO "$CO_TMP"/_co_ld.cyr "$CO_TMP"/_co_argc.cyr "$CO_TMP"/_co_split.cyr "$CO_TMP"/_co_tgt.cyr "cass:$WRDS"/
    _CLI='cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_HOME=C:\cyrius-tests\'"$RD"'\wh&& set TEMP=C:\cyrius-tests\'"$RD"'\wtmp&& set TMP=C:\cyrius-tests\'"$RD"'\wtmp&& wh\bin\cyrius.exe'
    if ssh $SSHO cass "cmd /v /c \"$_CLI lint _co_ld.cyr --strict-deferrals > _cl1.txt 2> _cl1e.txt & if !errorlevel! NEQ 2 (exit 1) else (exit 0)\"" \
      && ssh $SSHO cass "cmd /v /c \"$_CLI lint --strict-deferrals _co_ld.cyr > _cl2.txt 2> _cl2e.txt & if !errorlevel! NEQ 2 (exit 1) else (exit 0)\"" \
      && ssh $SSHO cass "cmd /v /c \"$_CLI lint _co_ld.cyr > _cl3.txt 2> _cl3e.txt & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" \
      && ssh $SSHO cass "cmd /v /c \"$_CLI lint _co_split.cyr --strict-deferrals > _cl5.txt 2> _cl5e.txt & if !errorlevel! NEQ 2 (exit 1) else (exit 0)\"" \
      && ssh $SSHO cass "cmd /v /c \"$_CLI run _co_argc.cyr a b c > _cl4.txt 2> _cl4e.txt & if !errorlevel! NEQ 4 (exit 1) else (exit 0)\"" \
      && ssh $SSHO cass "cmd /v /c \"$_CLI run --target=cx _co_tgt.cyr > _cl6.txt 2> _cl6e.txt & if !errorlevel! NEQ 21 (exit 1) else (exit 0)\""; then
      :   # the CLI spawns its tools and its programs on real Windows
    else
      echo "SELFHOST_FAIL: cass — the Windows CLI spawn FAILED (lint --strict-deferrals must be 2 in both positions, plain lint 0, the CRLF-wrapped deferral 2, run argc a b c 4, run --target=cx 21). Remote output: $WRD\\_cl*.txt. NOT SELFHOST_OK."
      exit 1
    fi
    # 6.8.5: the README's program outside a project, against a home of this leg's own (see _co_outside_cass).
    _co_outside_cass wh \
      || { _co_cass_defender; echo "OUTSIDE_FAIL: cass — a program outside a project did not find the installed library ($WRD\\_ol*). NOT SELFHOST_OK."; exit 1; }
    # 6.7.16 — `cyrius sign-efi` reaches the cyrsign-efi.exe beside cyrius.exe (the Windows tarball
    # ships it): rc 0 and its usage. The CLI exec'd the helper in place — `sys_execve` is a -38 stub
    # on PE — and said "helper not found (Linux-only …)", rc 127. With the helper removed, rc 127
    # naming cyrsign-efi.exe and programs/cyrsign-efi.cyr. The exit codes are graded on cass with
    # `if !errorlevel!`; the outputs come back here to be read (no cmd.exe quoting meets them).
    # tests/gates/platform/win_cli_sign_efi_spawns.sh is the wine twin. CHANGELOG [6.7.16]
    cat programs/cyrsign-efi.cyr | "$CO_TMP"/_co_w > "$CO_TMP"/_co_se.exe 2>/dev/null
    _SE1=0; _SE2=0
    scp -q $SSHO "$CO_TMP"/_co_se.exe "cass:$WRDS"/wh/bin/cyrsign-efi.exe \
      || { echo "SELFHOST_FAIL: cass — sign-efi: cyrsign-efi.exe could not be staged. NOT SELFHOST_OK."; exit 1; }
    ssh $SSHO cass "cmd /v /c \"$_CLI sign-efi --help > _se1.txt 2> _se1e.txt & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _SE1=1
    ssh $SSHO cass "cmd /c \"del C:\\cyrius-tests\\$RD\\wh\\bin\\cyrsign-efi.exe\"" || _SE2=1
    ssh $SSHO cass "cmd /v /c \"$_CLI sign-efi --help > _se2.txt 2> _se2e.txt & if !errorlevel! NEQ 127 (exit 1) else (exit 0)\"" || _SE2=1
    rm -f "$CO_TMP"/_se1.txt "$CO_TMP"/_se2e.txt
    scp -q $SSHO "cass:$WRDS/_se1.txt" "cass:$WRDS/_se2e.txt" "$CO_TMP/" 2>/dev/null || true
    if [ "$_SE1" = 0 ] && [ "$_SE2" = 0 ] \
      && tr -d '\r' < "$CO_TMP"/_se1.txt 2>/dev/null | grep -qF 'Usage: cyrsign-efi <pe-in> <key.der> <cert.der> <pe-out>' \
      && tr -d '\r' < "$CO_TMP"/_se2e.txt 2>/dev/null | grep -qE 'sign-efi: the cyrsign-efi helper is not installed at .*cyrsign-efi\.exe \(build it with `cyrius build programs/cyrsign-efi\.cyr'; then
      echo "  sign-efi on cass: cyrius.exe ran cyrsign-efi.exe (rc 0, its usage); without it, rc 127 naming cyrsign-efi.exe"
    else
      _co_cass_defender
      echo "SELFHOST_FAIL: cass — cyrius.exe sign-efi did not reach the cyrsign-efi.exe beside it (want rc 0 and its usage; without it rc 127 naming cyrsign-efi.exe). Remote output: $WRD\\_se*.txt. NOT SELFHOST_OK."
      exit 1
    fi
    # 6.7.16 (6.7.16's D84) — the Windows tarball's cyriusly.exe refuses its POSIX verbs by name.
    # install / update / setup / uninstall / cmdtools / use --global run /bin/sh, curl and rm, or
    # re-point bin\ and lib\ as links where install.ps1 makes copies: here `install 6.7.15` printed
    # "Installing Cyrius 6.7.15..." and exited -1, `uninstall` "rm -rf failed", and `use 6.7.14
    # --global` failed and left a bin.cyrtmp.<pid>.<n> link. Each now exits 1 with `cyriusly: <verb>
    # is not available on Windows: …` and nothing on stdout; the store (install.ps1's layout: bin\ a
    # real directory) is left as it was; list and version give rc 0. The outputs come back here to be
    # read. tests/gates/platform/win_cyriusly_posix_verbs_refused.sh is the wine twin. CHANGELOG [6.7.16]
    cat programs/cyriusly.cyr | "$CO_TMP"/_co_w > "$CO_TMP"/_co_cyly.exe 2>/dev/null
    rm -rf "$CO_TMP"/_cyh "$CO_TMP"/_co_cyh.tgz && mkdir -p "$CO_TMP"/_cyh/cyh/versions/6.7.14/bin "$CO_TMP"/_cyh/cyh/versions/6.7.15/bin "$CO_TMP"/_cyh/cyh/bin \
      && printf '6.7.15' > "$CO_TMP"/_cyh/cyh/current && printf 'x' > "$CO_TMP"/_cyh/cyh/bin/cycc.exe \
      && mkdir -p "$CO_TMP"/_cyh/up/.cyrius/versions/6.7.13 && printf '6.7.13' > "$CO_TMP"/_cyh/up/.cyrius/current \
      && (cd "$CO_TMP"/_cyh && tar czf ../_co_cyh.tgz cyh up) \
      && scp -q $SSHO "$CO_TMP"/_co_cyly.exe "cass:$WRDS"/cyriusly.exe \
      && scp -q $SSHO "$CO_TMP"/_co_cyh.tgz "cass:$WRDS"/_co_cyh.tgz \
      && ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && tar xzf _co_cyh.tgz"' \
      || { echo "SELFHOST_FAIL: cass — cyriusly.exe or its home could not be staged. NOT SELFHOST_OK."; exit 1; }
    _CYL='cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_HOME=C:\cyrius-tests\'"$RD"'\cyh&& cyriusly.exe'
    _cybad=""; _cyn=0; _cyget=""
    for _cv in "install 6.7.15" "update" "setup" "uninstall 6.7.14" "cmdtools list" "use 6.7.14 --global" "use --global"; do
      _cyn=$((_cyn + 1))
      ssh $SSHO cass "cmd /v /c \"$_CYL $_cv > _cyr$_cyn.out 2> _cyr$_cyn.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)\"" \
        || _cybad="$_cybad [$_cv: rc not 1]"
      _cyget="$_cyget cass:$WRDS/_cyr$_cyn.out cass:$WRDS/_cyr$_cyn.err"
    done
    ssh $SSHO cass "cmd /v /c \"$_CYL list > _cyk1.out 2> _cyk1.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _cybad="$_cybad [list: rc not 0]"
    ssh $SSHO cass "cmd /v /c \"$_CYL version > _cyk2.out 2> _cyk2.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _cybad="$_cybad [version: rc not 0]"
    # The home with no CYRIUS_HOME is %USERPROFILE%\.cyrius (HOME unset, as on a plain console —
    # sshd sets it here), and `which` names bin\cycc.exe. CHANGELOG [6.7.16]
    _CYU='cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_HOME=&& set HOME=&& set USERPROFILE=C:\cyrius-tests\'"$RD"'\up&& cyriusly.exe'
    ssh $SSHO cass "cmd /v /c \"$_CYU version > _cyk3.out 2> _cyk3.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _cybad="$_cybad [version with no CYRIUS_HOME: rc not 0]"
    # With no CYRIUS_HOME, USERPROFILE or HOME there is no home: refused by name, rc 1 — the POSIX
    # default /root/.cyrius is C:\root\.cyrius here, which any local user can create (measured on
    # cass: a planted C:\root\.cyrius\current read as `cyriusly 9.9.9-planted`). CHANGELOG [6.7.20]
    _CYN='cd /d C:\cyrius-tests\'"$RD"' && set CYRIUS_HOME=&& set HOME=&& set USERPROFILE=&& cyriusly.exe'
    ssh $SSHO cass "cmd /v /c \"$_CYN version > _cyk7.out 2> _cyk7.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)\"" || _cybad="$_cybad [version with no home at all: rc not 1]"
    ssh $SSHO cass "cmd /v /c \"$_CYL which > _cyk4.out 2> _cyk4.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _cybad="$_cybad [which: rc not 0]"
    # The hints of the verbs D84 keeps name install.ps1, never a verb Windows refuses or a plain
    # `use` (a project pin): uninstall of the ACTIVE version (G2) and `use <v>` outside a project
    # (K9, run in up\, which has no cyrius.cyml). CHANGELOG [6.7.16]
    ssh $SSHO cass "cmd /v /c \"$_CYL uninstall 6.7.15 > _cyk5.out 2> _cyk5.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)\"" || _cybad="$_cybad [uninstall of the active version: rc not 1]"
    ssh $SSHO cass "cmd /v /c \"cd /d C:\\cyrius-tests\\$RD\\up && set CYRIUS_HOME=C:\\cyrius-tests\\$RD\\cyh&& ..\\cyriusly.exe use 6.7.14 > ..\\_cyk6.out 2> ..\\_cyk6.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)\"" || _cybad="$_cybad [use 6.7.14 outside a project: rc not 1]"
    ssh $SSHO cass "cmd /c \"cd /d C:\\cyrius-tests\\$RD && dir /s /b /a cyh > _cyls.txt\"" || _cybad="$_cybad [the store could not be listed]"
    mkdir -p "$CO_TMP"/_cyout && rm -f "$CO_TMP"/_cyout/*
    scp -q $SSHO $_cyget "cass:$WRDS/_cyk1.out" "cass:$WRDS/_cyk2.out" "cass:$WRDS/_cyk3.out" "cass:$WRDS/_cyk4.out" "cass:$WRDS/_cyk5.err" "cass:$WRDS/_cyk6.err" "cass:$WRDS/_cyk7.out" "cass:$WRDS/_cyk7.err" "cass:$WRDS/_cyls.txt" "$CO_TMP"/_cyout/ 2>/dev/null || true
    _cyn=0
    for _cvb in install update setup uninstall cmdtools "use --global" "use --global"; do
      _cyn=$((_cyn + 1))
      [ -f "$CO_TMP/_cyout/_cyr$_cyn.out" ] && [ ! -s "$CO_TMP/_cyout/_cyr$_cyn.out" ] || _cybad="$_cybad [$_cvb: wrote to stdout]"
      tr -d '\r' < "$CO_TMP/_cyout/_cyr$_cyn.err" 2>/dev/null | grep -qF "cyriusly: $_cvb is not available on Windows: " || _cybad="$_cybad [$_cvb: not refused by name]"
    done
    tr -d '\r' < "$CO_TMP"/_cyout/_cyk1.out 2>/dev/null | grep -qx '  \* 6.7.15 (active)' || _cybad="$_cybad [list: no '* 6.7.15 (active)']"
    tr -d '\r' < "$CO_TMP"/_cyout/_cyk2.out 2>/dev/null | grep -qx 'cyriusly 6.7.15' || _cybad="$_cybad [version: no 'cyriusly 6.7.15']"
    tr -d '\r' < "$CO_TMP"/_cyout/_cyk3.out 2>/dev/null | grep -qx 'cyriusly 6.7.13' || _cybad="$_cybad [no CYRIUS_HOME: not %USERPROFILE%\\.cyrius]"
    tr -d '\r' < "$CO_TMP"/_cyout/_cyk4.out 2>/dev/null | grep -q '\\cyh\\bin\\cycc\.exe$' || _cybad="$_cybad [which: not <home>\\bin\\cycc.exe]"
    { [ -f "$CO_TMP"/_cyout/_cyk7.out ] && [ ! -s "$CO_TMP"/_cyout/_cyk7.out ] \
      && tr -d '\r' < "$CO_TMP"/_cyout/_cyk7.err 2>/dev/null | grep -qF 'cyriusly: none of CYRIUS_HOME, USERPROFILE or HOME is set'; } \
      || _cybad="$_cybad [no home at all: not refused by name, or wrote to stdout]"
    tr -d '\r' < "$CO_TMP"/_cyout/_cyr7.err 2>/dev/null | grep -qF 'install.ps1 -Tarball cyrius-<version>-x86_64-windows.tar.gz' || _cybad="$_cybad [use --global with no version: no install.ps1 line]"
    { tr -d '\r' < "$CO_TMP"/_cyout/_cyk5.err 2>/dev/null | grep -qF 'install.ps1 -Tarball cyrius-<other>-x86_64-windows.tar.gz' \
      && ! grep -qF 'cyriusly use' "$CO_TMP"/_cyout/_cyk5.err; } || _cybad="$_cybad [uninstall of the active version: not 'switch first with install.ps1']"
    { tr -d '\r' < "$CO_TMP"/_cyout/_cyk6.err 2>/dev/null | grep -qF 'install.ps1 -Tarball cyrius-6.7.14-x86_64-windows.tar.gz' \
      && ! grep -qF -- '--global' "$CO_TMP"/_cyout/_cyk6.err; } || _cybad="$_cybad [use 6.7.14 outside a project: not install.ps1, or names --global]"
    if ! [ -s "$CO_TMP"/_cyout/_cyls.txt ] || grep -q 'cyrtmp' "$CO_TMP"/_cyout/_cyls.txt \
      || ! tr -d '\r' < "$CO_TMP"/_cyout/_cyls.txt | grep -q '\\versions\\6\.7\.14$'; then
      _cybad="$_cybad [the store changed: a *.cyrtmp* left, or versions\\6.7.14 removed]"
    fi
    if [ -n "$_cybad" ]; then
      _co_cass_defender
      echo "SELFHOST_FAIL: cass — cyriusly.exe (6.7.16's D84):$_cybad. Remote output: $WRD\\_cyr*.*, _cyk*.*, _cyls.txt. NOT SELFHOST_OK."
      exit 1
    fi
    echo "  cyriusly on cass: install / update / setup / uninstall / cmdtools / use --global (with and without a version) refused by name (rc 1, the store as it was); list and version rc 0; the home %USERPROFILE%\\.cyrius with no CYRIUS_HOME, and with no home at all a refusal by name; which names bin\\cycc.exe; the active-uninstall and no-project hints name install.ps1"
    # 6.7.16 — `_relink_atomic` removes its temp link when the switch fails. A link to a directory is
    # a directory entry on Windows that DeleteFileW refuses, so a failed `use --global` left
    # bin.cyrtmp.<pid>.<n> (a SYMLINKD) here while saying "nothing was changed". No verb reaches it
    # on Windows since D84 refused `use --global`; the probe calls the fn itself (_co_relink_probe).
    # wine cannot run this row: its rename of a link over a directory succeeds. CHANGELOG [6.7.16]
    _co_relink_probe "$CO_TMP"/_co_ra.cyr && cat "$CO_TMP"/_co_ra.cyr | "$CO_TMP"/_co_w > "$CO_TMP"/_co_ra.exe 2>/dev/null \
      && ssh $SSHO cass 'cmd /c "mkdir C:\cyrius-tests\'"$RD"'\_ra"' \
      && scp -q $SSHO "$CO_TMP"/_co_ra.exe "cass:$WRDS"/_ra/ra.exe \
      || { echo "SELFHOST_FAIL: cass — the _relink_atomic probe could not be built or staged. NOT SELFHOST_OK."; exit 1; }
    # The probe's exit code comes back as text (RARC=<n>): 95 / 96 mean the row could not run.
    _rarc=$(ssh $SSHO cass 'cmd /v /c "cd /d C:\cyrius-tests\'"$RD"'\_ra && ra.exe & echo RARC=!errorlevel!"' 2>/dev/null | tr -d '\r' | sed -n 's/^RARC=//p') || _rarc=""
    case "$_rarc" in
      0) echo "  relink on cass: a failed switch (bin\\ a real directory) leaves no bin.cyrtmp link (links proved makeable and removable first)" ;;
      95|96) echo "SELFHOST_FAIL: cass — symlinks cannot be made on cass: the row could not run (probe rc $_rarc: 95 sys_symlink failed — no symlink privilege / Developer Mode; 96 _cy_remove_link left the probe link). NOT SELFHOST_OK."
        exit 1 ;;
      *) echo "SELFHOST_FAIL: cass — _relink_atomic left its bin.cyrtmp temp link after a failed switch, or the switch did not fail (probe rc '${_rarc}'; dir /a $WRD\\_ra\\ra). NOT SELFHOST_OK."
        exit 1 ;;
    esac
    # v6.0.71 callptr→real-Win64-callee regression: the NATIVE cycc.exe compiles
    # a program that callptr's real kernel32 entries (lstrlenA/GetModuleHandleA/
    # MulDiv — real SSE-prologue Win64 callees) and must exit 42. Pre-fix this
    # returned a corrupted 5 / AV'd. Guards the ECALLPTR_PE force-align. (The
    # full DXGI/COM demonstrator + AddRef/Release residual is tracked separately
    # — needs windbg on cass; see 2026-06-05-windows-com-vtable issue.)
    # v6.1.17 PE nanosleep(35) routing: the NATIVE cycc.exe compiles a program
    # that calls syscall(35,&ts,0) both literally and via a var-number, and
    # measures elapsed wall time with GetTickCount64 (228) to prove the Sleep
    # actually fired (must exit 42). Guards the ENANOSLEEP_PE emitter +
    # EPE_SYSCALL_DYNAMIC argc==3 candidate (the v6.1.16 dispatch's nanosleep gap).
    # v6.1.17 var-syscall-arity regression: a var-number syscall of an
    # UNROUTABLE arity (arity-5 getdents64) must emit a stack-balanced -38, NOT
    # hard-error the build (the 6.1.16 PE-tarball blocker) — must exit 42.
    # v6.1.18 dir-listing regression: dir_list/is_dir now route to
    # FindFirstFileW/FindNextFileW/FindClose/GetFileAttributesW (lib/fs_win.cyr);
    # dir_list_pe.cyr enumerates tests\win + checks is_dir on a dir/file/missing
    # path on real Windows — must exit 42.
    # v6.4.44 IOCP async: the NATIVE cycc.exe compiles async_iocp_pe.cyr and drives
    # the Windows IOCP reactor end-to-end — async_interval + async_with_timeout +
    # async_spawn_process/run_process + async_join_all/async_select — folding to
    # exit 42. First permanent Windows async coverage (R1/R2 were ad-hoc); also
    # guards the v6.4.44 PE reroute 16-align fix (CloseHandle in the process resume
    # faulted 0xC0000005 on a misaligned stack; WINE could not reproduce it).
    # v6.4.20 cx Release C: the NATIVE cycc.exe builds a PE cxvm from
    # programs\cxvm.cyr and runs the portable .cyx I/O fixture (a guest write()).
    # Before C, cxvm issued the guest syscall with a FIXED argc-6 shape that hit
    # NO EPE_SYSCALL_DYNAMIC arity bucket → every guest write/read/open/exit
    # returned -ENOSYS (cass exit=-38, no output). The arity-correct dispatch
    # (write/read/open/lseek→argc4, close/exit→argc2) makes the PE buckets route
    # to EWRITE_PE/etc. Must exit 42 (guest write must return its 9-byte count).
    #
    # 6.7.10 (P5-B) — execution coverage on Windows (see _co_cov_stage). It uses the wh\bin pair the
    # CLI spawn rows above use: cyrius.exe (main_win) and cycc.exe. wh\lib is the stdlib the
    # fixture's [deps] resolves from. TEMP is a fresh wcov under the Defender-excluded root, where the
    # instrumented binaries and their dumps land. After the runs, `rmdir wcov` (it refuses a
    # non-empty directory) is the no-leftovers row. The exit codes are graded here with the proven
    # `if !errorlevel!` form (PowerShell, cass's ssh shell, hands back 0 or 1, never the code itself),
    # and the outputs are read back, so no cmd.exe / PowerShell quoting meets the em dash or the
    # brackets of the expected lines.
    _CV='set CYRIUS_HOME=C:\cyrius-tests\'"$RD"'\wh&& set TEMP=C:\cyrius-tests\'"$RD"'\wcov&& set TMP=C:\cyrius-tests\'"$RD"'\wcov&& set CYRIUS_RESOLVED=1&& C:\cyrius-tests\'"$RD"'\wh\bin\cyrius.exe coverage'
    _co_cov_stage '["programs/ok_test.cyr", "programs/bad_test.cyr"]' \
      && scp -q $SSHO "$CO_TMP"/_co_cov.tgz "cass:$WRDS"/_co_cov.tgz \
      && ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && tar xzf _co_cov.tgz && xcopy lib wh\lib /E /I /Q /Y > nul && mkdir wcov"' \
      || { echo "SELFHOST_FAIL: cass — coverage --exec: the home or the fixture could not be staged. NOT SELFHOST_OK."; exit 1; }
    _COV_RC1=0; _COV_RC2=1; _COV_LEFT=""
    ssh $SSHO cass "cmd /v /c \"cd /d C:\\cyrius-tests\\$RD\\_cov1 && $_CV --exec=programs/ok_test.cyr -v > ..\\_cov1.out 2> ..\\_cov1.err & if !errorlevel! NEQ 0 (exit 1) else (exit 0)\"" || _COV_RC1="non-zero"
    ssh $SSHO cass "cmd /v /c \"cd /d C:\\cyrius-tests\\$RD\\_cov2 && $_CV > ..\\_cov2.out 2> ..\\_cov2.err & if !errorlevel! NEQ 1 (exit 1) else (exit 0)\"" || _COV_RC2="other than 1"
    ssh $SSHO cass 'cmd /c "cd /d C:\cyrius-tests\'"$RD"' && rmdir wcov"' || _COV_LEFT="(wcov is not empty)"
    rm -f "$CO_TMP"/_cov1.out "$CO_TMP"/_cov1.err "$CO_TMP"/_cov2.out "$CO_TMP"/_cov2.err
    scp -q $SSHO "cass:$WRDS/_cov1.out" "cass:$WRDS/_cov1.err" "cass:$WRDS/_cov2.out" "cass:$WRDS/_cov2.err" "$CO_TMP/" 2>/dev/null || true
    # A miss also prints what Defender holds against this run (_co_cass_defender, Get-MpThreat), so a
    # quarantined instrumented binary reads as one, not as a compiler bug.
    _co_cov_check cass '3 (1 .tcyr, 2 program(s)), 1 failed' \
      || { _co_cass_defender; echo "SELFHOST_FAIL: cass — coverage --exec (X1: rc 0 and 5/7 executed; X2: rc 1, bad_test's exit 1 named; wcov left empty) FAILED. Remote output: $WRD\\_cov1.*, _cov2.*. NOT SELFHOST_OK."; exit 1; }
    ;;
  ecb-install)
    # Packaging-rot guard (v6.0.38): build the real tarball via the same
    # script the release uses, run the REAL install.sh on ecb under a
    # sandboxed CYRIUS_HOME, then `cyrius build` fn-main-42 and assert exit 42.
    sh scripts/build-macos-arm64-tarball.sh "$CO_TMP"/_co_dist >/dev/null 2>&1
    V=$(tr -d '[:space:]' < VERSION)
    printf 'fn main() { return 42; }' > "$CO_TMP"/_co_t.cyr
    # v6.6.6: everything this leg drops on ecb lives in the per-run ~/$RD (it used fixed
    # ~/_coih, ~/_cofg, ~/_co_t.out and fixed names straight in $HOME, so two runs
    # installed over each other's sandboxed CYRIUS_HOME).
    _co_reap_stale ecb
    ssh $SSHO ecb "rm -rf ~/$RD && mkdir ~/$RD"
    # v6.6.6: the .sha256 sidecar ships too. install.sh's explicit-local-tarball arm only
    # verifies the hash IF a sidecar sits beside the tarball, so staging the tarball alone
    # SILENTLY SKIPPED the checksum leg of the install this gate exists to exercise — the
    # same omission that left the cass gate outright RED, where install.ps1 is fail-closed.
    # A packaging-rot guard that skips the integrity check is not running the real install.
    # CHANGELOG [6.6.6]
    scp -q $SSHO scripts/install.sh scripts/funcgate-posix.sh "$CO_TMP"/_co_t.cyr "$CO_TMP/_co_dist/cyrius-$V-aarch64-macos.tar.gz" "$CO_TMP/_co_dist/cyrius-$V-aarch64-macos.tar.gz.sha256" "ecb:~/$RD/"
    # 6.8.4: the sidecar must be there, as in the pillars of cbt/commands/audit.cyr; a failure says what failed; and the
    # installer gets a HOME of its own (h/), for it adds a PATH line to the shell profiles it finds in $HOME: the real ones.
    ssh $SSHO ecb "D=\$HOME/$RD; [ -f \$D/cyrius-$V-aarch64-macos.tar.gz.sha256 ] && mkdir \$D/h && HOME=\$D/h CYRIUS_VERSION=$V CYRIUS_HOME=\$D/ih CYRIUS_INSTALL_TARBALL=\$D/cyrius-$V-aarch64-macos.tar.gz sh \$D/install.sh > \$D/_inst.out 2>&1 && CYRIUS_HOME=\$D/ih \$D/ih/bin/cyrius build \$D/_co_t.cyr \$D/t.out > \$D/_build.out 2>&1 && (r=0; \$D/t.out || r=\$?; [ \$r -eq 42 ])" \
      || { echo "INSTALL_FAIL: ecb — the archive came without its .sha256, install.sh failed (~/$RD/_inst.out), or the installed cyrius did not build a program that exits 42 (~/$RD/_build.out). NOT SELFHOST_OK."; exit 1; }
    # v6.0.63 FUNCTIONAL gate — the REAL consumer flow (init -> lib sync -> deps
    # -> build a vec-grown fib that allocates -> run/assert -> hash). Self-host +
    # the single-file build above BOTH pass while is_dir/dir_list are broken
    # (neither walks a directory) — the blind spot that let arm64-macOS lib sync
    # rot green for 10+ releases (known + papered-over since v6.0.40, deps.cyr's
    # own comment). This step FAILS RED on the broken state — that's the truth.
    # Honest known-broken bypass: FUNCGATE_ALLOW_KNOWN_BROKEN=1 downgrades a
    # tracked-broken host to exit 4 (visible RED, not blocking Linux, NEVER green).
    # Issue: 2026-06-04-shipped-broken-functionality-found-by-consumers.md.
    _frc=0
    ssh $SSHO ecb "sh \$HOME/$RD/funcgate-posix.sh \$HOME/$RD/ih/bin/cyrius \$HOME/$RD/fg \$HOME/$RD/ih" || _frc=$?
    if [ "$_frc" -ne 0 ]; then
      echo "FUNCGATE_FAIL: ecb arm64 macOS real-flow broken (rc=$_frc) — see 2026-06-04-shipped-broken-functionality-found-by-consumers.md"
      if [ "${FUNCGATE_ALLOW_KNOWN_BROKEN:-0}" = "1" ]; then
        echo "FUNCGATE_KNOWN_BROKEN: ecb (tracked) — NOT blocking, NOT claiming green"; exit 4
      fi
      exit 1
    fi
    ;;
  *)
    echo "ERROR: unknown host '$HOST' (expected ecb|ach|pi|rv|cass|ecb-install)"; exit 2
    ;;
esac

echo "SELFHOST_OK: $HOST"

# ---- LIB-TEST phase (v6.0.75; release-gate step 4 since v6.3.43) ---------------
# After self-host, compile + run every tests/tcyr/<subdir>/**.tcyr with the NATIVE
# host cycc just built (ecb=r1r codesigned / ach,pi=r1 / cass=c2.exe), on real
# hardware. The selection is made LOCALLY (no host-side globbing, esp. cmd.exe) and
# the remote's ran-count is checked against it. Fail-loud. ecb-install has no native
# cycc → skipped.
if [ -n "$LIBTEST" ]; then
  case "$HOST" in
    ecb|ach|pi|rv|cass) ;;
    *) echo "  lib-test: $HOST is not a lib-test host — skipped"; LIBTEST="" ;;
  esac
fi
if [ -n "$LIBTEST" ]; then
  # v6.5.11: RECURSIVE — the corpus lives in topical subfolders under tests/tcyr.
  CORPUS_TOTAL=$(find tests/tcyr -name '*.tcyr' | wc -l | tr -d ' ')
  # v6.5.8: CYRIUS_CROSS_OS_FULL=1 runs the WHOLE tcyr corpus instead of the subset — by
  # default on the hosts in CO_FULL_HOSTS (6.7.12, D8; see where it is set). Wall time at
  # 7f57e532 (589 tcyr): pi ~19 min, ecb ~4, ach ~6 (one batched ssh each), cass ~20 (a per-test
  # ssh). CHANGELOG [6.7.12]
  if [ "${CYRIUS_CROSS_OS_FULL:-0}" = "1" ]; then LIBTEST=""; fi
  # v6.5.11: LIBTEST is a SUBDIRECTORY under tests/tcyr (it was the filename prefix
  # "vr01_"). A missing directory is a hard error here; a prefix that matches nothing
  # is indistinguishable from a prefix that matched a shrinking set, which is how a
  # partial move would have reported "12 of 12 (0 NOT run)" — a self-consistent lie.
  if [ -n "$LIBTEST" ]; then
    [ -d "tests/tcyr/$LIBTEST" ] || { echo "LIBTEST_FAIL: no such directory tests/tcyr/$LIBTEST"; exit 1; }
    TESTS=$(find "tests/tcyr/$LIBTEST" -name '*.tcyr' | sort)
  else
    TESTS=$(find tests/tcyr -name '*.tcyr' | sort)
  fi
  [ -n "$TESTS" ] || { echo "LIBTEST_FAIL: no tests/tcyr matched '${LIBTEST}'"; exit 1; }
  SEL_N=$(echo "$TESTS" | wc -l | tr -d ' ')
  echo "── lib-test on $HOST (native cycc, real hardware) ──"
  # ⛔ v6.5.8: SAY WHAT IS AND IS NOT COVERED. This used to print a bare "LIBTEST_OK:
  # <host>" with no numerator, denominator or the word "subset", so a gate running 32 of
  # 255 tcyr read as authoritative — and 6.5.7 proved the blind region holds real,
  # multi-release-shipped defects (xrmdir was broken on macOS-arm64 for five releases).
  # No silent caps: if the selection narrows the corpus, the number dropped is printed.
  if [ -z "$LIBTEST" ]; then
    _co_corpus_floor "$SEL_N" || exit 1
    echo "  corpus: ALL $SEL_N of $CORPUS_TOTAL tcyr (CYRIUS_CROSS_OS_FULL=1)"
  else
    echo "  corpus: $SEL_N of $CORPUS_TOTAL tcyr selected by subdir 'tests/tcyr/${LIBTEST}' ($((CORPUS_TOTAL - SEL_N)) NOT run on $HOST — set CYRIUS_CROSS_OS_FULL=1 for the whole corpus)"
  fi

  # The corpus is compiled as `cyrius test` compiles it there: without its dead code. CYRIUS_DCE=1 is for the compiler
  # alone, so no test finds it in its environment. The self-host above is without it. CHANGELOG [6.8.6]
  case "$HOST" in
    ecb) LT_CC='CYRIUS_DCE=1 CYRIUS_MACHO_ARM=1 ./r1r'; LT_SIGN=1 ;;
    ach) LT_CC='CYRIUS_DCE=1 ./r1';                     LT_SIGN=0 ;;
    pi|rv) LT_CC='CYRIUS_DCE=1 ./r1';                   LT_SIGN=0 ;;
    *)   LT_CC='';                         LT_SIGN=0 ;;
  esac
  # The runner's seconds for one test: they only catch a hang. rv has twice as many (6.8.2): its slowest test,
  # text/unicode_normalize_fast_path.tcyr, runs 59 s on the idle board, and 90 would leave a busy one little.
  LT_SECS=90
  if [ "$HOST" = rv ]; then LT_SECS=180; fi

  if [ -n "$LT_CC" ]; then
    # ── ONE ssh for the whole corpus (v6.5.8). The loop it replaces opened a fresh
    # connection PER TEST: ~1.8 s of handshake on cass, ~0.9 s on pi, with zero test
    # value. Batching is what pays for widening the corpus — the tests were never the
    # cost driver, the connections were. The runner is scp'd rather than inlined because
    # nesting a remote for-loop inside ssh quoting is exactly the class of bug the cass
    # notes in CLAUDE.md warn about.
    scp -q $SSHO scripts/cross-os-libtest-runner.sh "$HOST:~/$RD/_lt_run.sh" || {
      echo "LIBTEST_FAIL: could not ship the runner to $HOST"; exit 1; }
    LT_OUT=$(ssh $SSHO "$HOST" "cd ~/$RD && CYRIUS_LIBTEST_TIMEOUT=$LT_SECS sh _lt_run.sh '$LT_CC' '$LT_SIGN' '$LIBTEST' . '$HOST'" 2>&1) || true
    ssh $SSHO "$HOST" "rm -f ~/$RD/_lt_run.sh" >/dev/null 2>&1 || true
    LT_SUM=$(printf '%s\n' "$LT_OUT" | grep '__LIBTEST_SUMMARY__' | tail -1)
    if [ -z "$LT_SUM" ]; then
      printf '%s\n' "$LT_OUT" | tail -8
      echo "LIBTEST_FAIL: $HOST produced no summary (runner did not complete)"
      exit 1
    fi
    LT_PASS=$(echo "$LT_SUM" | awk '{print $2}')
    LT_FAIL=$(echo "$LT_SUM" | awk '{print $3}')
    # 6.7.21: the third field is the files graded SKIP (every row an assert_skip: no real assertion
    # on this host) — never a pass. A summary without it is a runner that predates the rule: refused.
    LT_SKIP=$(echo "$LT_SUM" | awk '{print $4}')
    case "$LT_SKIP" in
      ''|*[!0-9]*) printf '%s\n' "$LT_OUT" | tail -8
                   echo "LIBTEST_FAIL: $HOST's summary carries no skip count ('$LT_SUM') — the runner cannot tell a skip from a pass"; exit 1 ;;
    esac
    echo "  ran $LT_PASS passed, $LT_FAIL failed, $LT_SKIP skipped on $HOST"
    # Each file's real-assertion count, for release-gate.sh's union (--union-verdict).
    printf '%s\n' "$LT_OUT" | grep -E "^TCYR_REAL $HOST [^ ]+ [0-9]+\$" || true
    # ⛔ v6.5.11: THE REMOTE MUST HAVE RUN WHAT WE SELECTED. Nothing used to compare the
    # locally-computed SEL_N against the remote's pass+fail, so a corpus of 260 and a
    # corpus of 0 were indistinguishable to this gate: the runner re-globs on the far
    # side, an unmatched glob yields "__LIBTEST_SUMMARY__ 0 0", LT_FAIL=0 skips the
    # failure branch, and the next line printed "LIBTEST_OK: <host> (0 tests)" — GREEN,
    # having run nothing. That is precisely the macOS-rot shape this whole gate exists
    # to prevent, and it was reachable before any file moved.
    LT_RAN=$((LT_PASS + LT_FAIL + LT_SKIP))
    if [ "$LT_RAN" -ne "$SEL_N" ]; then
      printf '%s\n' "$LT_OUT" | tail -8
      echo "  LIBTEST_FAIL: $HOST ran $LT_RAN test(s) but $SEL_N were selected — the remote saw a different corpus (stale checkout, or a selector that matches here and not there)"
      exit 1
    fi
    if [ "$LT_FAIL" != "0" ]; then
      printf '%s\n' "$LT_OUT" | sed -n 's/^__LIBTEST_SAID__ /    /p'
      printf '%s\n' "$LT_OUT" | grep '^__LIBTEST_FAILED__' | sed 's/__LIBTEST_FAILED__/  failing:/'
      echo "  LIBTEST_FAIL: $LT_FAIL test(s) on $HOST"
      exit 1
    fi
    if [ "$LT_SKIP" != "0" ]; then
      printf '%s\n' "$LT_OUT" | grep '__LIBTEST_SKIPPED__' | sed 's/__LIBTEST_SKIPPED__/  SKIP (no real assertion on this host):/'
    fi
    echo "LIBTEST_OK: $HOST ($LT_PASS tests of $CORPUS_TOTAL corpus, $LT_SKIP skipped: no real assertion on this host)"
  else
    # cass keeps the per-test loop DELIBERATELY. Its remote shell is cmd.exe, where
    # `prog & echo %errorlevel%` reports 0 at parse time and a redirect inside a
    # backgrounded compound corrupts the output — the quoting rules that make a batched
    # remote loop safe on POSIX do not transfer, and this leg is the one that most needs
    # to stay trustworthy. See the cass notes in CLAUDE.md.
    # v6.5.10: ACCUMULATE like the POSIX hosts instead of exiting on the first failure.
    # ⚠ This leg was the only one that stopped at failure #1, so a full-corpus run on cass
    # could never produce a count — it reported "5 passed" and quit, which is not a
    # measurement. The per-test ssh stays (the cmd.exe quoting is the hazard, not the loop);
    # only the bookkeeping changed.
    # ⛔ EVERY REMOTE CALL IS TIMEOUT-WRAPPED. `ConnectTimeout` covers only connection
    # SETUP, not how long the remote command runs — so a test that blocks on Windows hung
    # this leg FOREVER. Measured: `tls_native_freestanding.tcyr` held one ssh for 33
    # minutes with no output before it was killed by hand. It stayed invisible because the
    # old loop was fail-fast and quit at an earlier failure without ever reaching it.
    # A timeout also has to COUNT as a failure, not abort the sweep — a hang is a result.
    #
    # ⛔ 6.6.11 — THE STDOUT IS CAPTURED AND THE SUMMARY IS READ BACK. This leg graded on the
    # exit code ALONE, so a test that printed `23 passed, 1 failed` and exited 0 (the main-twice
    # shape crossos/derive_accessor_widths.tcyr shipped in), one that died before its summary
    # and exited 0, and one that printed `0 passed, 0 failed` all scored PASS on Windows —
    # MEASURED on real cass at 6.6.11: four staged fixtures of those shapes, all rc 0 through
    # the old command. The binary's stdout goes to a per-run file and, ONLY when it exited 0,
    # is `type`d back over the same ssh (no extra round-trip). The redirect is to FILES on both
    # streams (`> $WLO 2> $WLE`): `2>nul` inside a compound corrupts the redirect on cmd.exe
    # (CLAUDE.md, cass gotchas), and the `if !errorlevel!` form is the one proven here — `&
    # echo %errorlevel%` expands at parse time. Nothing stale can be typed: the file is only
    # read on the branch where this run's binary just wrote it. The rule is the one every .tcyr
    # reader applies (programs/checks/selfhost.cyr `_tcyr_grade`): when the SOURCE calls
    # assert_summary(, the LAST `N passed, M failed` line must exist with N >= 1 and M == 0,
    # and the exit code must be 0. CHANGELOG [6.6.11]
    # 6.7.21: a clean exit whose LAST summary reads `0 passed, 0 failed, K skipped` (K >= 1: every
    # row an assert_skip) is a SKIP — named, counted apart, never a pass; each file's real-assertion
    # count goes out as `TCYR_REAL cass <relpath> <N>` for release-gate.sh's union. The rule is
    # cross-os-libtest-runner.sh's (its 6.7.21 note), in `_co_tcyr_grade`. CHANGELOG [6.7.21]
    # _co_tcyr_grade SRC RC OUT — the verdict over a run's exit status RC and its stdout OUT. Sets
    # _g_skip (1 for the SKIP above), _g_why (the failure, "" for none; a nonzero RC is the caller's)
    # and _g_np (the summary's real passes, "" without one). A function so
    # tests/gates/toolchain/crossos_runner_rejects_a_silent_binary.sh runs it over fixtures.
    _co_tcyr_grade() {
      _g_why=""; _g_skip=0; _g_np=""
      [ "$2" = "0" ] || return 0
      _g_sl=$(printf '%s\n' "$3" | tr -d '\r' | grep -E '^[0-9]+ passed, [0-9]+ failed' | tail -1) || _g_sl=""
      _g_np=$(printf '%s\n' "$_g_sl" | sed -n 's/^\([0-9][0-9]*\) passed,.*/\1/p')
      _g_nf=$(printf '%s\n' "$_g_sl" | sed -n 's/^[0-9][0-9]* passed, \([0-9][0-9]*\) failed.*/\1/p')
      _g_nk=$(printf '%s\n' "$_g_sl" | sed -n 's/^[0-9][0-9]* passed, [0-9][0-9]* failed, \([0-9][0-9]*\) skipped.*/\1/p')
      if [ "$_g_np" = "0" ] && [ "$_g_nf" = "0" ] && [ -n "$_g_nk" ] && [ "$_g_nk" -gt 0 ]; then _g_skip=1; return 0; fi
      if grep -q 'assert_summary(' "$1" 2>/dev/null; then
        if [ -z "$_g_np" ] || [ -z "$_g_nf" ]; then _g_why="(exit 0 but NO assert summary — it ran nothing)"
        elif [ "$_g_np" -lt 1 ]; then _g_why="(assert summary reports $_g_np assertions)"
        elif [ "$_g_nf" -ne 0 ]; then _g_why="(exit 0 but the assert summary reports $_g_nf failed)"
        fi
      fi
      return 0
    }
    # What a failing run said: its stdout and stderr stay in $WLO / $WLE only until the next test
    # overwrites them, and the leg printed the test's name alone (6.8.0's gate: net_resolve_deadline
    # failed once, no row named, and 9 runs by hand passed). Keep both as _fail_<test>.out / .err in
    # the staging, which a red leg keeps, and print their FAIL / took lines. Nothing at all printed
    # means the run said nothing such: its compile may have failed (c2.exe's errors are not kept).
    # CHANGELOG [6.8.0]
    _co_cass_said() {   # $1 = the test's basename, $2 = its path under tests/tcyr
      _cs=$(timeout 30 ssh $SSHO cass "cmd /c \"cd /d C:\\cyrius-tests\\$RD && copy /y $WLO _fail_$1.out >nul & copy /y $WLE _fail_$1.err >nul & type $WLE & type $WLO\"" 2>/dev/null | tr -d '\r' | grep -E 'FAIL|took|panic|error' | head -8) || _cs=""
      if [ -n "$_cs" ]; then printf '%s\n' "$_cs" | sed "s|^|    $2: |"
      else echo "    $2: no FAIL line in its output (kept as _fail_$1.out / .err on cass)"; fi
      return 0
    }
    cass_p=0; cass_f=0; cass_t=0; cass_s=0; cass_bad=""; cass_skipped=""; cass_n=0
    for t in $TESTS; do
      base=$(basename "$t")
      rel=${t#tests/tcyr/}
      wt=$(echo "$t" | tr '/' '\\')
      cass_n=$((cass_n + 1))
      rc=0
      # 180 s: the limit only catches a hang. 6.8.0's gate timed out a test at 90 s whose own output
      # was whole (typed_pointer_slot_width.tcyr: 49 passed, 0 failed) — the round trip (the compile,
      # Defender's look at a new unsigned exe, the run, ssh) ran past it on a loaded cass. CHANGELOG [6.8.0]
      # CYRIUS_DCE=1 for the compiler alone, as on the other hosts: `set` lasts for the whole line, so it is taken back
      # before the test starts. No space before `&&`: it would be part of the value. CHANGELOG [6.8.6]
      cass_out=$(timeout 180 ssh $SSHO cass "cmd /v /c \"cd /d C:\\cyrius-tests\\$RD && set CYRIUS_DCE=1&& c2.exe < $wt > $WLT && set CYRIUS_DCE=&& $WLT > $WLO 2> $WLE & if !errorlevel! NEQ 0 (exit 1) else (type $WLO & exit 0)\"" 2>/dev/null) || rc=$?
      # A timeout kills the local ssh only: the test keeps running on cass and holds $WLT and $WLO,
      # so every later test's compile and output failed and read "ran nothing" (6.8.0's gate: one
      # hang, 578 more). Reap it before the next test, as _co_cleanup does at the end. CHANGELOG [6.8.0]
      if [ "$rc" = "124" ]; then
        ssh $SSHO cass "cmd /c \"taskkill /F /IM $WLT\"" >/dev/null 2>&1 || true
      fi
      _co_tcyr_grade "$t" "$rc" "$cass_out"
      why=$_g_why
      echo "TCYR_REAL cass $rel ${_g_np:-0}"
      if [ "$rc" = "0" ] && [ "$_g_skip" = "1" ]; then
        cass_s=$((cass_s + 1)); cass_skipped="$cass_skipped $rel"
      elif [ "$rc" = "0" ] && [ -z "$why" ]; then
        cass_p=$((cass_p + 1))
      elif [ "$rc" = "124" ]; then
        cass_t=$((cass_t + 1)); cass_f=$((cass_f + 1)); cass_bad="$cass_bad ${base}(HANG)"
        _co_cass_said "$base" "$rel"
      else
        cass_f=$((cass_f + 1)); cass_bad="$cass_bad ${base}${why}"
        _co_cass_said "$base" "$rel"
      fi
      # Progress: 260 sequential SSH round-trips is minutes of silence otherwise, and
      # silence is exactly what made the hang look like normal slowness.
      if [ $((cass_n % 25)) = "0" ]; then
        echo "  ... $cass_n/$SEL_N (pass $cass_p, fail $cass_f, skip $cass_s)"
      fi
    done
    [ "$cass_t" != "0" ] && echo "  ⚠ $cass_t test(s) TIMED OUT at 180s (counted as failures)"
    echo "  ran $cass_p passed, $cass_f failed, $cass_s skipped on cass"
    if [ "$cass_f" != "0" ]; then
      echo "  failing:$cass_bad"
      echo "  LIBTEST_FAIL: $cass_f test(s) on cass"
      exit 1
    fi
    [ "$cass_s" != "0" ] && echo "  SKIP (no real assertion on this host):$cass_skipped"
    echo "LIBTEST_OK: cass ($cass_p tests, $cass_s skipped: no real assertion on this host)"
  fi
fi
