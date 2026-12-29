#!/bin/sh
# Gate: the v6.5.7 syscall-wrapper pass — sys_chdir, signal_default, the io.cyr x*
# family, and sys_fchownat — behave on the host AND compile on every target.
#
# WHY A CROSS-TARGET COMPILE AXIS IS THE POINT. Every wrapper here exists because the
# per-target peers DIVERGE, and the divergence is invisible on the host:
#   - agnos wrappers are LENGTH-CARRYING (`sys_mkdir(path, pathlen)`, no mode; symlink /
#     readlink / link are 4/4/4 args where POSIX is 2/3/2), so a consumer reaching for
#     `sys_*` directly is correct on Linux and silently wrong on agnos — the surplus
#     argument binds to garbage. That is the whole reason the x* forms exist.
#   - Windows and agnos peers are STANDALONE: they do NOT include
#     syscalls_linux_common.cyr, so a wrapper added only there is missing on two targets,
#     and so are the AT_* constants its arguments need.
#   - macOS-arm64 resolves the AARCH64 peer, not a macOS one.
# A host-only test passes while any of those is broken. `cyrius build` on each target is
# the cheapest thing that does not.
#
# ⛔ AXIS 5: A NUMBER IS MINTED WHEN ITS KERNEL ARM EXISTS — not before, not after. On agnos
# an unknown `num` falls THROUGH the dispatch chain and the caller reads the fall-through value
# as data, so a minted-but-unimplemented constant is strictly WORSE than an absent one — and a
# host build of the same consumer looks healthy either way, so nothing off-target catches it.
# Both #96 (fork, agnos 1.56.55 — its arm is in the ring-3 entry stub) and #97 (chan_op, agnos
# 1.56.40) have arms and are minted; the axis pins that they STAY minted along with the rest of
# the band. (This header read "#96/#97 reserved, the kernel arms do not exist yet; fails if
# someone mints them early" until 6.6.10, two cuts after axis 5 itself was inverted at v6.5.37.
# CHANGELOG [6.6.10])
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: syscall_wrapper_pass: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: syscall_wrapper_pass: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# v6.6.6: every probe path is under $D — they were FIXED names under /tmp (cyx_gate_probe,
# cyx_gate_file), which two concurrent check.sh runs shared. Probes spell the dir @D@ and
# mkprobe instantiates it. CHANGELOG [6.6.6]
# 6.6.17: a PRIVATE wine prefix, and wine's own HOME / XDG_CACHE_HOME, under $D for the
# cycc.exe row below — never the user's ~/.wine or ~/.cache. The EXIT teardown stops THIS
# prefix's wineserver and removes its server dir, which `wineserver -k` leaves behind.
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/syscall_rows.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

PRE='include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/io.cyr"'

mkprobe() { printf '%s\n%s\n' "$PRE" "$1" | sed "s|@D@|$D|g" > "$D/p.cyr"; }
runhost() {
    "$CC" < "$D/p.cyr" > "$D/p.bin" 2>/dev/null
    chmod +x "$D/p.bin" 2>/dev/null
    timeout 30 "$D/p.bin" >/dev/null 2>&1
    echo $?
}

# _row SRC DST: how many rows aarch64 takes from the shared table for it. _rowat SRC DST: its place in the chain.
sysx_rows aarch64 > "$D/rows" 2>&1 || { cat "$D/rows"; exit 1; }
_row() { awk -v s="$1" -v d="$2" '$1 == s && $2 == d { n++ } END { print n + 0 }' "$D/rows"; }
_rowat() { awk -v s="$1" -v d="$2" '$1 == s && $2 == d { print NR; exit }' "$D/rows"; }

# ── AXIS 1: sys_chdir. It was CALLED at lib/regression.cyr:658 and DEFINED NOWHERE, so
# that cyrius-deps-shipped stdlib file could not compile for any consumer reaching
# regression_exec_in_dir3.
echo "axis 1 — sys_chdir works, and lib/regression.cyr resolves it:"
mkprobe 'fn main(): i64 {
    alloc_init();
    if (sys_chdir("/tmp") != 0) { return 3; }
    return 42;
}
var r = main();
sys_exit_group(r);'
check "sys_chdir(/tmp)" 42 "$(runhost)"
n_def=$(grep -lE '^fn sys_chdir' lib/syscalls_linux_common.cyr lib/syscalls_windows.cyr \
    lib/syscalls_x86_64_agnos.cyr 2>/dev/null | wc -l | tr -d ' ')
check "defined on all 3 peer families" 3 "$n_def"
# ⚠ chdir is the SECOND occupant of the ≥1000 private-alias band, and it got there the same
# way fchownat did: native 49 is eaten by the x86-compat bind(49→200) shim (so a
# native-numbered call ran bind(path,…) → -EBADF) and the x86 number 80 is this peer's own
# SYS_FSTAT. The host cannot see any of this — the constant reads fine and compiles on every
# target, and only the BACKEND rewrite makes it wrong. Assert every lockstep site.
check "aarch64 peer uses the chdir alias" 1 \
    "$(grep -c '^    SYS_CHDIR = 1049;' lib/syscalls_aarch64_linux.cyr)"
check "aarch64-Linux ESYSXLAT arm 1049→49" 1 \
    "$(_row 1049 49)"
# v6.5.48: the Mach-O rows are COMPUTED now (`_esx_arm(S, src, dst)`), so match the call rather
# than three literal words. The Linux rows are rows of the shared table (tests/gates/syscall_rows.inc).
check "macho ESYSXLAT arm 1049→12" 1 \
    "$(grep -c '_esx_arm(S, 1049, 12);' src/backend/aarch64/emit.cyr)"
# v6.5.48: `_macho_arm_routes` no longer whitelists numbers by hand — it REPLAYS ESYSXLAT in
# query mode, so a row's presence above IS its registration. Assert the derivation instead; a
# hand-mirrored list here was the v6.0.65 / v6.5.16 drift defect twice over.
check "_macho_arm_routes derives (1049 needs no hand entry)" 1 \
    "$(awk '/^fn _macho_arm_routes/{f=1} f&&/ESYSXLAT\(0\)/{print 1; exit} f&&/^}/{print 0; exit}' src/backend/aarch64/emit.cyr)"
# macOS-x86 resolves the shared linux_common peer, so it needs its own Darwin row — an
# untranslated 80 reaches Darwin unclassed and SIGSYSes, exactly as 231 did at v6.5.6.
check "EMACHO_SYSXLAT maps chdir 80→Darwin 12" 1 \
    "$(grep -c '_msx(S, 80, 0x200000C);' src/backend/x86/emit.cyr)"
ln_bind=$(_rowat 49 200)
ln_cd=$(_rowat 1049 49)
if [ -n "$ln_bind" ] && [ -n "$ln_cd" ] && [ "$ln_cd" -gt "$ln_bind" ]; then ord2=after; else ord2=BEFORE; fi
check "chdir arm sits after bind 49→200 (else re-caught)" after "$ord2"

# ── AXIS 1b (6.7.20): sys_fchdir and sys_dup. Neither existed outside agnos, and on aarch64 no
# number reached fchdir (issues/archived/2026-11-03-stdlib-has-no-sys-fchdir.md): native 50 is the listen
# compat row's source and x86 81 is native sync, so fchdir is the band's next occupant (1050), with
# chdir's three lockstep sites plus EMACHO_SYSXLAT's 81 → 13. The host run enters a directory by
# fd and reads the move back through getcwd; tests/tcyr/crossos/syscall_alias_band_and_ioctl.tcyr
# runs the same on every host.
echo "axis 1b — sys_fchdir enters a directory by fd, sys_dup duplicates, every lockstep site:"
mkprobe 'fn main(): i64 {
    alloc_init();
    xmkdir_p("@D@/cyx_fchdir", 493);
    var fd = sys_open("@D@/cyx_fchdir", O_RDONLY | O_DIRECTORY, 0);
    if (fd < 0) { return 3; }
    var want[1024];
    var cwd[1024];
    if (sys_chdir("@D@/cyx_fchdir") != 0) { return 9; }
    if (syscall(SYS_GETCWD, &want, 1024) <= 0) { return 10; }   # canonical, whatever TMPDIR is
    if (sys_chdir("/") != 0) { return 11; }
    if (sys_fchdir(fd) != 0) { return 4; }
    if (syscall(SYS_GETCWD, &cwd, 1024) <= 0) { return 5; }
    if (streq(&cwd, &want) != 1) { return 6; }
    if (sys_fchdir(1) != 0 - 20) { if (sys_fchdir(1) != 0 - 9) { return 7; } }
    var d = sys_dup(fd);
    if (d < 0 || d == fd) { return 8; }
    sys_close(d);
    sys_close(fd);
    return 42;
}
var r = main();
sys_exit_group(r);'
check "sys_fchdir(dirfd) moves the cwd there, sys_dup gives a new fd" 42 "$(runhost)"
n_fcd=$(grep -lE '^fn sys_fchdir' lib/syscalls_linux_common.cyr lib/syscalls_windows.cyr \
    lib/syscalls_x86_64_agnos.cyr 2>/dev/null | wc -l | tr -d ' ')
check "sys_fchdir defined on all 3 peer families" 3 "$n_fcd"
n_dup=$(grep -lE '^fn sys_dup\(' lib/syscalls_linux_common.cyr lib/syscalls_windows.cyr \
    lib/syscalls_x86_64_agnos.cyr 2>/dev/null | wc -l | tr -d ' ')
check "sys_dup defined on all 3 peer families" 3 "$n_dup"
check "aarch64 peer uses the fchdir alias" 1 \
    "$(grep -c '^    SYS_FCHDIR = 1050;' lib/syscalls_aarch64_linux.cyr)"
check "x86 Linux and macOS peers spell fchdir 81" 2 \
    "$(cat lib/syscalls_x86_64_linux.cyr lib/syscalls_macos.cyr | grep -c '^    SYS_FCHDIR = 81;')"
check "aarch64-Linux ESYSXLAT arm 1050→50" 1 \
    "$(_row 1050 50)"
check "macho ESYSXLAT arm 1050→13" 1 "$(grep -c '_esx_arm(S, 1050, 13);' src/backend/aarch64/emit.cyr)"
check "EMACHO_SYSXLAT maps fchdir 81→Darwin 13" 1 "$(grep -c '_msx(S, 81, 0x200000D);' src/backend/x86/emit.cyr)"
ln_lis=$(_rowat 50 201)
ln_fcd=$(_rowat 1050 50)
if [ -n "$ln_lis" ] && [ -n "$ln_fcd" ] && [ "$ln_fcd" -gt "$ln_lis" ]; then ord3=after; else ord3=BEFORE; fi
check "fchdir arm sits after listen 50→201 (else re-caught)" after "$ord3"

# ── AXIS 2: signal_default — the counterpart signal_ignore never had. SIG_IGN is
# INHERITED across execve (a handler is not), so without this a process that ignores a
# signal hands the ignore to every child it execs, permanently.
echo "axis 2 — signal_default round-trips against signal_ignore:"
mkprobe 'fn main(): i64 {
    alloc_init();
    if (signal_ignore(SIGPIPE) != 0) { return 3; }
    if (signal_default(SIGPIPE) != 0) { return 4; }
    return 42;
}
var r = main();
sys_exit_group(r);'
check "ignore then default" 42 "$(runhost)"

# ── AXIS 3: the x* family. xmkdir_p must build a nested tree AND be idempotent (an
# existing directory is success, which is what makes it callable unconditionally).
echo "axis 3 — x* family: nested mkdir_p, idempotence, symlink round-trip:"
mkprobe 'fn main(): i64 {
    alloc_init();
    if (xmkdir_p("@D@/cyx_gate_probe/a/b/c", 493) != 0) { return 3; }
    if (_xdir_exists("@D@/cyx_gate_probe/a/b/c") != 1) { return 4; }
    if (xmkdir_p("@D@/cyx_gate_probe/a/b/c", 493) != 0) { return 5; }
    if (xsymlink("@D@/cyx_gate_probe/a", "@D@/cyx_gate_probe/lnk") != 0) { return 6; }
    var rb[256];
    if (xreadlink("@D@/cyx_gate_probe/lnk", &rb, 256) <= 0) { return 7; }
    xunlink("@D@/cyx_gate_probe/lnk");
    return 42;
}
var r = main();
sys_exit_group(r);'
check "xmkdir_p + xsymlink + xreadlink" 42 "$(runhost)"

# ── AXIS 4: sys_fchownat with AT_FDCWD + AT_SYMLINK_NOFOLLOW == lchown semantics, which is
# why it is the ONE wrapped primitive of the chown family. uid/gid of -1 means "leave
# unchanged", so this is a no-op on a file we own.
echo "axis 4 — sys_fchownat gives lchown semantics via AT_FDCWD:"
: > "$D/cyx_gate_file" || { echo "FAIL: cannot create $D/cyx_gate_file"; exit 1; }
mkprobe 'fn main(): i64 {
    alloc_init();
    var rc = sys_fchownat(AT_FDCWD, "@D@/cyx_gate_file", 0 - 1, 0 - 1, AT_SYMLINK_NOFOLLOW);
    if (rc != 0) { return 3; }
    return 42;
}
var r = main();
sys_exit_group(r);'
check "fchownat(AT_FDCWD, …, -1, -1, NOFOLLOW)" 42 "$(runhost)"
# v6.5.7: the aarch64 arm goes through the PRIVATE ALIAS 1054 (native 54 is owned by the
# setsockopt shim, load-bearing for 51 ecosystem repos; the x86 number 260 is this peer's own
# native SYS_WAIT4). An alias is only correct if THREE sites move in lockstep, and a missing
# one is a stale-x16 garbage call that no host test can see — so assert all three, plus the
# ordering rule that makes the Linux arm work at all.
check "aarch64 peer uses the alias" 1 \
    "$(grep -c '^    SYS_FCHOWNAT = 1054;' lib/syscalls_aarch64_linux.cyr)"
check "aarch64-Linux ESYSXLAT arm 1054→54" 1 \
    "$(_row 1054 54)"
check "macho ESYSXLAT arm 1054→468 (macOS-arm64 resolves this peer)" 1 \
    "$(grep -c '_esx_arm(S, 1054, 468);' src/backend/aarch64/emit.cyr)"
check "_macho_arm_routes derives (1054 needs no hand entry)" 1 \
    "$(awk '/^fn _macho_arm_routes/{f=1} f&&/ESYSXLAT\(0\)/{print 1; exit} f&&/^}/{print 0; exit}' src/backend/aarch64/emit.cyr)"
# ⚠ ORDERING. The Linux arm emits x8=54 and the setsockopt entry compares against 54, so an
# arm placed ABOVE it is re-caught and every fchownat is issued as setsockopt — silently, on
# hardware this suite does not run on. Assert it comes after.
ln_sock=$(_rowat 54 208)
ln_own=$(_rowat 1054 54)
if [ -n "$ln_sock" ] && [ -n "$ln_own" ] && [ "$ln_own" -gt "$ln_sock" ]; then ord=after; else ord=BEFORE; fi
check "Linux arm sits after setsockopt 54→208 (else re-caught)" after "$ord"

# ── AXIS 4b: STRUCTURAL, and it exists because axis 6 provably CANNOT catch this.
# The agnos divergence is SEMANTIC, not arity: `sys_mkdir(path, mode)` and agnos's
# `sys_mkdir(path, pathlen)` are both 2-arg, so passing a mode where a length is expected
# compiles clean on agnos and is simply wrong at runtime — mutation-verified, the
# cross-compile axis stayed green against exactly that edit. Nothing short of running on
# agnos catches it behaviourally, so assert the SHAPE: every agnos arm of a
# length-carrying wrapper must compute a strlen (`= strlen(...)`, or the hand-rolled
# `while (load8(... ) != 0)` lib/io.cyr spelled it as until the 6.7.18 lib review) before the
# call. Same class as the trap xrmdir was added for at v6.5.2.
echo "axis 4b — each x* agnos arm computes a length (arity matches, so nothing else can see this):"
for fn in xmkdir xsymlink xreadlink xlink; do
    body=$(awk "/^fn $fn\(/,/^}/" lib/io.cyr)
    agnos=$(printf '%s\n' "$body" | awk '/#ifdef CYRIUS_TARGET_AGNOS/,/#endif/')
    n_len=$(printf '%s\n' "$agnos" | grep -cE 'while \(load8\(|= strlen\(' || true)
    want=1
    if [ "$fn" = "xsymlink" ] || [ "$fn" = "xlink" ]; then want=2; fi
    check "$fn agnos arm computes $want length(s)" "$want" "$n_len"
done

# ── AXIS 4c: the DARWIN divergences, every one of which was found by RUNNING
# tests/tcyr/crossos/syscall_wrappers.tcyr (then vr01_syscall_wrappers.tcyr) on ecb/ach and
# none of which the host suite can see. A
# missing Mach-O route does not fail — it SIGSYSes the process (128+12), and a Linux-valued
# AT_* flag does not fail either, it just returns EINVAL forever.
echo "axis 4c — Darwin routes + AT_* flags (found-by-ports class; host-invisible):"
check "AT_* flags are per-target (Darwin 0x20/0x40/0x80)" 1 \
    "$(awk '/ifdef CYRIUS_TARGET_MACOS/,/endif/' lib/syscalls_linux_common.cyr | grep -c 'AT_SYMLINK_NOFOLLOW = 32;')"
check "macOS-x86 stat offsets match syscall 188 (legacy struct, not stat64)" 1 \
    "$(awk '/^enum Stat/,/^}/' lib/syscalls_macos.cyr | grep -c 'STAT_MODE = 8;')"
# unlinkat must be a PURE renumber: the old arg-shift to unlink(10) dropped the dirfd and
# the flag, so every rmdir on macOS-arm64 ran unlink(AT_FDCWD) and returned -1.
# ⚠ v6.6.5: the SOURCE is 263, not 35. The aarch64 peer moved SYS_UNLINKAT to the x86 number
# because native 35 is now the x86-compat nanosleep row on the ELF side; both ESYSXLAT arms
# moved with it. Assert the OLD source is gone too — a leftover 35→472 row would silently
# steal raw x86 nanosleep back on macOS-arm64, which is what EMACHO_NANOSLEEP_ARM now handles.
check "macho unlinkat 263→472 is a pure renumber (no arg-shift to unlink)" 1 \
    "$(grep -c '_esx_arm(S, 263, 472);' src/backend/aarch64/emit.cyr)"
check "the old macho unlinkat source 35 is gone (it is nanosleep now)" 0 \
    "$(grep -c '_esx_arm(S, 35, 472);' src/backend/aarch64/emit.cyr)"
check "raw x86 nanosleep is rerouted on arm64-macOS (EMACHO_NANOSLEEP_ARM)" 1 \
    "$(grep -c 'EMACHO_NANOSLEEP_ARM(S);' src/backend/aarch64/emit.cyr)"
# ⚠ THE QUERY ARM IS NOT OPTIONAL. `_macho_arm_routes` answers parse_expr's "is n routed?"
# by REPLAYING ESYSXLAT with `_esx_qon = 1` and S = 0. Every row helper returns early in that
# mode; a helper that emits raw EW() words without the guard would WRITE INTO BUFFER 0 during
# the replay, and 35 would also report unrouted. Assert both halves.
check "EMACHO_NANOSLEEP_ARM honours query mode (it emits raw words)" 1 \
    "$(awk '/^fn EMACHO_NANOSLEEP_ARM\(/,/^\}/' src/backend/aarch64/emit.cyr | grep -c '_esx_qon == 1')"
check "…and reports itself as the route for 35" 1 \
    "$(awk '/^fn EMACHO_NANOSLEEP_ARM\(/,/^\}/' src/backend/aarch64/emit.cyr | grep -c '_esx_q == 35')"
check "macho symlinkat 36→474" 1 \
    "$(grep -c '_esx_arm(S, 36, 474);' src/backend/aarch64/emit.cyr)"
check "macho readlinkat 78→473" 1 \
    "$(grep -c '_esx_arm(S, 78, 473);' src/backend/aarch64/emit.cyr)"
check "EMACHO_SYSXLAT maps link 86→9 (an unmapped number SIGSYSes)" 1 \
    "$(grep -c '_msx(S, 86, 0x2000009);' src/backend/x86/emit.cyr)"
# Every number the x86-macOS peer can emit for the x* family must have a Darwin row.
for n in 83 84 86 87 88 89 80 260; do
    check "EMACHO_SYSXLAT covers $n" 1 "$(grep -c "_msx(S, $n," src/backend/x86/emit.cyr)"
done

# ── AXIS 5: a number is minted WHEN ITS KERNEL ARM EXISTS — not before, not after.
# The rule cuts both ways and the gate must too: on agnos an unknown `num` falls THROUGH
# the dispatch chain and the caller reads the fall-through value as DATA, so minting early
# is worse than not minting; but leaving a shipped arm unminted strands the feature.
echo "axis 5 — agnos numbers track their kernel arms, and a4 is passed where the arm reads it:"
# #97 chan_op — kernel arm shipped in agnos 1.56.40, so the constant and its five op
# wrappers must be present.
check "SYS_CHAN_OP = 97 minted" 1 \
    "$(grep -c 'SYS_CHAN_OP          = 97;' lib/syscalls_x86_64_agnos.cyr || true)"
for op in caps mint send recv close; do
    check "sys_chan_$op wrapper present" 1 \
        "$(grep -c "^fn sys_chan_$op(" lib/syscalls_x86_64_agnos.cyr || true)"
done
# ⛔ The prefix guard. `chan_send`/`chan_recv`/`chan_close`/`chan_new` are the in-process
# MPSC thread channel in lib/thread.cyr, and cyrius resolves duplicate fns
# last-definition-wins — so a bare `chan_send` in the agnos peer would silently REPLACE
# the thread channel's, on agnos only, for any consumer including both files.
n_bare=$(grep -cE '^fn chan_(send|recv|close|new)\(' lib/syscalls_x86_64_agnos.cyr || true)
check "no bare chan_* in the agnos peer (would shadow thread.cyr)" 0 "$n_bare"
# v6.5.9: CH_ENDOW landed in the kernel AFTER 6.5.8 minted the band, so the peer had no name
# for an op the caps mask already advertised (0x1F -> 0x3F). Endowment is what makes the
# band's authority model usable at all — an inherited fd is inert by construction, so without
# it a child can hold no channel.
check "CH_ENDOW = 0x05 minted" 1 \
    "$(grep -c 'CH_ENDOW  = 0x05;' lib/syscalls_x86_64_agnos.cyr || true)"
check "sys_chan_endow wrapper present" 1 \
    "$(grep -c '^fn sys_chan_endow(' lib/syscalls_x86_64_agnos.cyr || true)"
# ⚠ ENDOW is the ONE op in the band that returns an FD rather than 0 — the kernel cannot
# announce the number itself (the child's env is baked into its init stack before placement),
# so the parent does. A doc comment claiming "-> 0" here would propagate the kernel's own
# stale enum comment (syscall.cyr:4588) over what its ARM actually does (`return tfd`, :7898).
check "sys_chan_endow documents the fd return, not 0" 1 \
    "$(grep -c 'The return is an FD, not a' lib/syscalls_x86_64_agnos.cyr || true)"
check "the enum row says fd, not 0" 1 \
    "$(grep -c 'CH_ENDOW  = 0x05;   # (fd) → the fd index the CHILD will hold' lib/syscalls_x86_64_agnos.cyr || true)"
# 6.7.22: the window-size pair (agnos 1.57.17). A typo in either op number is another op of the
# same call, so the values are pinned here and the registers in agnos_peer_fake_kernel.sh axis 18.
check "CH_WINSZ_SET = 0x06 and CH_WINSZ_GET = 0x07 minted" 2 \
    "$(grep -cE '^    CH_WINSZ_(SET = 0x06|GET = 0x07);' lib/syscalls_x86_64_agnos.cyr || true)"
# #43 has accepted an env blob in a3/a4 since agnos 1.44.19; the 2-arg wrapper reached two of
# four. ⛔ The kernel treats a garbage a3/a4 as fallback-to-default-env, NEVER an error, so a
# mis-shaped call degrades silently — which is the argument for a named wrapper.
check "sys_spawn_path_env (4-arg) present" 1 \
    "$(grep -c '^fn sys_spawn_path_env(path, len, env, envlen)' lib/syscalls_x86_64_agnos.cyr || true)"
check "the 2-arg sys_spawn_path is KEPT (existing callers)" 1 \
    "$(grep -c '^fn sys_spawn_path(path, len)' lib/syscalls_x86_64_agnos.cyr || true)"
# ⛔ #96 fork — INVERTED AT v6.5.37, AND THE REASON IS THE INTERESTING PART.
# This asserted the constant must NOT exist, on the premise "fork has no kernel arm
# (re-checked at 1.56.42: `grep -c 'num == 96' agnos/kernel/core/syscall.cyr` -> 0)".
# That grep was looking in the wrong file. agnos DOES implement fork — in the ring-3 ENTRY
# STUB, `kernel/arch/x86_64/syscall_hw.cyr`: `if (sc_num == 96) { return sys_fork(user_rsp); }`
# — because the child's resume context comes from `pcpu_sc_entry_regs`, which is valid only
# on a path reached from the entry stub. A `ksyscall(96)` from in-kernel code would fork a
# child resuming at whatever ring-3 code last made a syscall, so it refuses a kernel-CR3
# caller outright.
#
# ⭐ BOTH PROJECTS' GATES SHARED THE BLIND SPOT. agnos's own ABI doc records it: the row
# "did not exist until 1.56.55 and its absence was not caught, because
# scripts/check/syscall-abi-check.sh scans only kernel/core/syscall.cyr for the kernel number
# set — so kernel, doc and cyrius all agreed by MUTUAL ABSENCE." agnos fixed its side with
# `ENTRY_STUB_ONLY = {44: "sched_yield", 96: "fork"}`; this is the cyrius side of the same
# correction. Verified against agnos 1.56.57 before inverting, not taken from the filing.
#
# The two-directional rule is unchanged — mint what the kernel has, refuse what it does not.
# What changed is the evidence for which side #96 is on.
n_96=$(grep -cE 'SYS_FORK[[:space:]]*=[[:space:]]*96;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_FORK = 96 present (agnos 1.56.55 minted it in the entry stub)" 1 "$n_96"
n_96w=$(grep -c '^fn sys_fork(): i64' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_fork() wrapper present" 1 "$n_96w"
n_102=$(grep -cE 'SYS_LSTAT[[:space:]]*=[[:space:]]*102;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_LSTAT = 102 present (agnos 1.56.53)" 1 "$n_102"
n_102w=$(grep -c '^fn sys_lstat(path, pathlen, statbuf)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_lstat(path, pathlen, statbuf) wrapper present" 1 "$n_102w"
n_103=$(grep -cE 'SYS_STATFS[[:space:]]*=[[:space:]]*103;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_STATFS = 103 present (agnos 1.56.56/.57)" 1 "$n_103"
n_103w=$(grep -c '^fn sys_statfs(path, pathlen, buf)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_statfs(path, pathlen, buf) wrapper present" 1 "$n_103w"
# #98 ptrscan — agnos 1.56.42 DID mint it (kernel/core/syscall.cyr:8776), so the peer must
# carry it. The two halves of this axis are deliberate opposites: mint what the kernel has,
# refuse what it does not. A number tracking neither direction is how a consumer ends up
# hard-coding one.
n_98=$(grep -cE 'SYS_PTRSCAN[[:space:]]*=[[:space:]]*98;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_PTRSCAN = 98 present (agnos 1.56.42 minted it)" 1 "$n_98"
n_98w=$(grep -c '^fn sys_ptrscan(buf, max)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_ptrscan(buf, max) wrapper present" 1 "$n_98w"

# #99 proclist — agnos 1.56.47 minted it (kernel/core/syscall.cyr, `if (num == 99)`), the
# first process-enumeration primitive the OS has ever had. Before it there was no procfs
# and nothing in the ring-3 surface that could answer "what is running?", so a system
# monitor was impossible on AGNOS. Same two-directional rule as every axis-5 row: mint what
# the kernel has, and the constant must exist so consumers never hard-code the number.
n_99=$(grep -cE 'SYS_PROCLIST[[:space:]]*=[[:space:]]*99;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_PROCLIST = 99 present (agnos 1.56.47 minted it)" 1 "$n_99"
n_99w=$(grep -c '^fn sys_proclist(buf, max)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_proclist(buf, max) wrapper present" 1 "$n_99w"

# #100 icmp_echo_ex — agnos 1.56.48 minted it as a SEPARATE NUMBER rather than giving
# #55 a second argument, and that is the row this gate really protects. Measured on
# cyrius 6.5.35: the compiler pops only as many registers as a call site passes, so an
# unused syscall argument register carries stale data, not zero. Widening #55 would have
# handed every already-shipped one-argument caller a garbage timeout. So the gate asserts
# BOTH that the new wrapper exists AND that sys_icmp_echo still takes exactly one
# argument — a future "tidy-up" that merges them would silently reintroduce the hazard.
n_100=$(grep -cE 'SYS_ICMP_ECHO_EX[[:space:]]*=[[:space:]]*100;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_ICMP_ECHO_EX = 100 present (agnos 1.56.48 minted it)" 1 "$n_100"
n_100w=$(grep -c '^fn sys_icmp_echo_ex(dst_ip, timeout_ms)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_icmp_echo_ex(dst_ip, timeout_ms) wrapper present" 1 "$n_100w"
n_55w=$(grep -c '^fn sys_icmp_echo(dst_ip)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_icmp_echo KEEPS arity 1 (widening it is not ABI-compatible)" 1 "$n_55w"

# #101 readdir_at — agnos 1.56.50 minted it as a SEPARATE NUMBER rather than giving #81 a
# 4th argument, for the same measured reason as #100 — and with a sharper edge: #55's extra
# argument would have been a garbage TIMEOUT, whereas #81's would be a garbage POINTER the
# kernel WRITES THROUGH. So the gate asserts both that the new wrapper exists and that
# sys_readdir still takes exactly three arguments; a future "tidy-up" merging them would
# hand every already-shipped three-argument caller a wild write target.
n_101=$(grep -cE 'SYS_READDIR_AT[[:space:]]*=[[:space:]]*101;' lib/syscalls_x86_64_agnos.cyr || true)
check "SYS_READDIR_AT = 101 present (agnos 1.56.50 minted it)" 1 "$n_101"
n_101w=$(grep -c '^fn sys_readdir_at(path, buf, max, cursor)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_readdir_at(path, buf, max, cursor) wrapper present" 1 "$n_101w"
n_81w=$(grep -c '^fn sys_readdir(path, buf, max)' lib/syscalls_x86_64_agnos.cyr || true)
check "sys_readdir KEEPS arity 3 (widening it hands the kernel a garbage pointer)" 1 "$n_81w"

# net_config#61 fields 4..7 — ICMP counters (agnos 1.56.48). Named readers exist so a
# consumer never writes a bare field number, the same reason sys_net_ip/_gateway exist
# for fields 0..3.
n_cnt=0
for w in sys_net_icmp_tx sys_net_icmp_rx sys_net_icmp_replies_sent sys_net_icmp_timeouts; do
    n_cnt=$(( n_cnt + $(grep -c "^fn ${w}(): i64" lib/syscalls_x86_64_agnos.cyr || true) ))
done
check "all four sys_net_icmp_* counter readers present (net_config 4..7)" 4 "$n_cnt"

# v6.6.7 — agnos 1.57.8/1.57.9: read#5 and write#1 read a4 = r10 as O_NONBLOCK (0 = block).
# The kernel reads it UNCONDITIONALLY, so a wrapper passing three arguments delivered a stale
# r10 and blocked or not by call history. The wrappers now pass it explicitly (the compiler
# also zeroes r10 at every short agnos site — tests/gates/platform/agnos_syscall_a4_defined.sh
# — so these rows pin the documented intent, not the only line of defence).
aw() { awk "/^fn $1\\(/,/^}/" lib/syscalls_x86_64_agnos.cyr | sed 's/#.*//'; }
check "sys_read's file arm passes a4 = 0 (blocking)" 1 \
    "$(aw sys_read | grep -c 'syscall(SYS_READ, fd, buf, count, 0)' || true)"
check "sys_write's file arm passes a4 = 0 (blocking)" 1 \
    "$(aw sys_write | grep -c 'syscall(SYS_WRITE, fd, buf, count, 0)' || true)"
check "sys_read_nb passes a4 = 1 (O_NONBLOCK)" 1 \
    "$(aw sys_read_nb | grep -c 'syscall(SYS_READ, fd, buf, count, 1)' || true)"
check "sys_write_nb passes a4 = 1 (O_NONBLOCK)" 1 \
    "$(aw sys_write_nb | grep -c 'syscall(SYS_WRITE, fd, buf, count, 1)' || true)"
check "sys_snd_write passes a4 = 0 (#66 bit 0 = NB)" 1 \
    "$(aw sys_snd_write | grep -c 'syscall(SYS_SND_WRITE, slot, buf, frames, 0)' || true)"
check "sys_execwait passes env (0, 0) (#37 a3/a4)" 1 \
    "$(aw sys_execwait | grep -c 'syscall(SYS_EXECWAIT, path, pathlen, 0, 0)' || true)"
# #108 sched_yield_to — agnos 1.57.9 minted it; agnos's own ABI gate
# (scripts/check/syscall-abi-check.sh) compares the NAME too, so the spelling is load-bearing.
check "SYS_SCHED_YIELD_TO = 108 present (agnos 1.57.9)" 1 \
    "$(grep -cE 'SYS_SCHED_YIELD_TO[[:space:]]*=[[:space:]]*108;' lib/syscalls_x86_64_agnos.cyr || true)"
check "sys_sched_yield_to(pid) wrapper present" 1 \
    "$(grep -c '^fn sys_sched_yield_to(pid): i64' lib/syscalls_x86_64_agnos.cyr || true)"
# #106 sock_peer / #107 spawn_limits — agnos 1.57.7. Same load-bearing spelling (agnos's gate
# compares `name[4:].lower()` against its contract). Behaviour is pinned by
# tests/gates/platform/agnos_peer_fake_kernel.sh axis 3.
check "SYS_SOCK_PEER = 106 present (agnos 1.57.7)" 1 \
    "$(grep -cE 'SYS_SOCK_PEER[[:space:]]*=[[:space:]]*106;' lib/syscalls_x86_64_agnos.cyr || true)"
check "SYS_SPAWN_LIMITS = 107 present (agnos 1.57.7)" 1 \
    "$(grep -cE 'SYS_SPAWN_LIMITS[[:space:]]*=[[:space:]]*107;' lib/syscalls_x86_64_agnos.cyr || true)"
# #112 chdir / #113 getcwd / #114 power_source / #115 fsync — agnos 1.57.18 (6.7.22). Behaviour is
# pinned by tests/gates/platform/agnos_peer_fake_kernel.sh axes 17, 19 and 21.
for nn in CHDIR:112 GETCWD:113 POWER_SOURCE:114 FSYNC:115; do
    check "SYS_${nn%:*} = ${nn#*:} present (agnos 1.57.18)" 1 \
        "$(grep -cE "^    SYS_${nn%:*} = ${nn#*:};" lib/syscalls_x86_64_agnos.cyr || true)"
done
# #116 boot_kernel — agnos 1.57.20 (6.7.23). Behaviour: agnos_peer_fake_kernel.sh axis 25.
check "SYS_BOOT_KERNEL = 116 present (agnos 1.57.20)" 1 \
    "$(grep -cE '^    SYS_BOOT_KERNEL = 116;' lib/syscalls_x86_64_agnos.cyr || true)"
check "sys_boot_kernel(op, fd) wrapper present" 1 \
    "$(grep -c '^fn sys_boot_kernel(op, fd): i64' lib/syscalls_x86_64_agnos.cyr || true)"
# CYRIUS-2026-0008 (v6.6.7): a LOOPBACK listen class lives in a per-slot table, so sys_close must clear
# it with the port — a recycled slot must not inherit a stale class (the v6.2.22 recycled-slot
# rule the port already follows). The class derivation itself is RUN by
# tests/gates/platform/agnos_peer_fake_kernel.sh axis 4.
check "sys_close clears the listen class and bind address of a recycled slot" 2 \
    "$(aw sys_close | grep -cE 'store64\(&_agnos_listen_(cls|ip) \+ slot \* 8, 0\)' || true)"


# ── AXIS 5b (6.7.20): the MountApi words are ONE table. lib/syscalls_linux_common.cyr owns it and
# the two standalone peers (Windows, agnos) carry copies so portable source compiles there; a copy
# that drifts compiles everywhere and passes a different flag word on one target only. The body of
# each `enum MountApi`, comments stripped, must be byte-identical, with all twelve names present.
echo "axis 5b — the MountApi and RenameFlag enums are identical on the three peer families:"
mapi() { awk '/^enum MountApi \{/{f=1; next} f&&/^\}/{exit} f' "$1" | sed 's/#.*//; s/[[:space:]]*$//' | grep -v '^$'; }
rfl() { grep '^enum RenameFlag ' "$1" || true; }   # sys_renameat2's flags (6.8.7), one line in each peer
check "linux_common's RenameFlag has Linux's three values" "enum RenameFlag { RENAME_NOREPLACE = 1; RENAME_EXCHANGE = 2; RENAME_WHITEOUT = 4; }" "$(rfl lib/syscalls_linux_common.cyr)"
mapi lib/syscalls_linux_common.cyr > "$D/mapi_lc"
check "linux_common's MountApi names all twelve words" 12 "$(grep -cE '^    [A-Z_]+ = [0-9]+;$' "$D/mapi_lc" | tr -d ' ')"
for pf in lib/syscalls_windows.cyr lib/syscalls_x86_64_agnos.cyr; do
    mapi "$pf" > "$D/mapi_p"
    if cmp -s "$D/mapi_lc" "$D/mapi_p"; then same=yes; else same=no; fi
    check "$pf's MountApi equals linux_common's" yes "$same"
    check "$pf's RenameFlag equals linux_common's" "$(rfl lib/syscalls_linux_common.cyr)" "$(rfl "$pf")"
done

# ── AXIS 6: cross-target. This is the axis a host-only test cannot replace.
echo "axis 6 — every wrapper compiles on every target the peers claim:"
cat > "$D/x.cyr" <<'EOF'
fn main(): i64 {
    alloc_init();
    sys_chdir("/tmp");
    signal_default(SIGPIPE);
    xmkdir("cyx_gate_probe2", 493);          # compile-only (axis 6 never runs this)
    xmkdir_p("cyx_gate_probe2/x", 493);
    xsymlink("/a", "/b");
    var rb[64];
    xreadlink("/a", &rb, 64);
    xlink("/a", "/b");
    sys_fchownat(AT_FDCWD, "/a", 0 - 1, 0 - 1, AT_SYMLINK_NOFOLLOW);
    # v6.6.5 — the send side, the truncate pair, memfd and the two scheduler primitives.
    # Same reason as everything above: the peers DIVERGE here in three directions at once.
    # Windows and agnos are standalone and need their own stubs (agnos deliberately gets NO
    # SYS_* constant, because Linux 44/46/76/77 are live agnos calls — #44 sched_yield,
    # #46 time_unix, #47 sock_connect, #76 blk_open, #77 blk_read); macOS resolves the
    # aarch64 peer on arm64 and the macos peer on x86, and has no memfd/nanosleep/sched_yield
    # syscall at all, so those three arms compose or decline in the body. A missing stub is a
    # HARD compile error for any PE or agnos consumer that names the wrapper, and nothing on
    # the host sees it.
    var ts6[16]; store64(&ts6, 0); store64(&ts6 + 8, 1000);
    sys_nanosleep(&ts6, 0);
    sys_sched_yield();
    sys_memfd_create("p", 1);
    sys_ftruncate(1, 0);
    sys_truncate("/a", 0);
    sys_sendmsg(1, 0, 0);
    sys_sendto(1, 0, 0, 0, 0, 0);
    # 6.7.20 — the statfs inode / fragment names and statfs_frsize: every peer names them
    # (Windows and agnos are standalone), so `df -i`-shaped source compiles on every target.
    var sfb[STATFS_BUFSZ];
    statfs_frsize(&sfb);
    store64(&sfb + STATFS_FILES, load64(&sfb + STATFS_FFREE));
    # 6.7.20 — the fd-based mount API and its MountApi words: a decline on macOS, PE and agnos,
    # so portable source names them on every target.
    sys_open_tree(AT_FDCWD, "/", OPEN_TREE_CLONE | OPEN_TREE_CLOEXEC);
    sys_move_mount(0 - 1, "", AT_FDCWD, "/", MOVE_MOUNT_F_EMPTY_PATH);
    sys_fsopen("tmpfs", FSOPEN_CLOEXEC);
    sys_fsconfig(0 - 1, FSCONFIG_SET_STRING, "size", "1m", 0);
    sys_fsconfig(0 - 1, FSCONFIG_CMD_CREATE, FSCONFIG_SET_FLAG, 0, 0);
    sys_fsmount(0 - 1, FSMOUNT_CLOEXEC, MOUNT_ATTR_RDONLY | MOUNT_ATTR_NOSUID | MOUNT_ATTR_NODEV | MOUNT_ATTR_NOEXEC);
    # 6.7.20 — fchdir and dup: shared on Linux / macOS, a -38 decline on PE (both) and agnos (fchdir).
    sys_fchdir(3);
    sys_dup(1);
    # 6.7.22 — the leaf's monotonic clock, and the at-family's last three: -38 on PE and agnos, a -78
    # decline for fchmodat2 on macOS. sys_getcwd is a -38 decline on PE.
    sys_clock_monotonic_ns();
    sys_symlinkat("/a", AT_FDCWD, "/b");
    sys_readlinkat(AT_FDCWD, "/b", &rb, 64);
    sys_fchmodat2(AT_FDCWD, "/b", 420, AT_SYMLINK_NOFOLLOW);
    # 6.8.7 — rename with flags, a -38 decline on PE and agnos, and umask, 0 there.
    sys_umask(63);
    sys_renameat2(AT_FDCWD, "/a", AT_FDCWD, "/b", RENAME_NOREPLACE | RENAME_EXCHANGE | RENAME_WHITEOUT);
    #ifndef CYRIUS_TARGET_AGNOS
    sys_getcwd(&rb, 64);
    #endif
    return 0;
}
var r = main();
sys_exit_group(r);
EOF
printf '%s\n' "$PRE" > "$D/xt.cyr"; cat "$D/x.cyr" >> "$D/xt.cyr"
tgt() {
    rc=0
    # shellcheck disable=SC2086
    env $2 "$1" < "$D/xt.cyr" > "$D/o.bin" 2>/dev/null || rc=$?
    if [ "$rc" = "0" ] && [ -s "$D/o.bin" ]; then echo yes; else echo no; fi
}
# ⛔ 6.6.17 — EVERY COMPILE ROW RUNS OR SAYS WHY NOT. The aarch64 and Windows rows read the
# gitignored build/cycc_aarch64 / build/cycc_win and were skipped, SILENTLY, when those were
# absent (a fresh worktree) — and ran a stale binary when they were old. Both compilers are now
# built from this tree into $D. build/cycc_win is a PE32+ file that only ran at all because the
# box's binfmt_misc hands MZ files to wine — in the SHARED ~/.wine, with the real HOME; it now
# runs under an explicit private wine (`_wine_down` above). Every row goes through `trow`, a
# missing wine is a NAMED skip (exit 77), and the closing floor fails a row that did neither.
# CHANGELOG [6.6.17]
NTROW=7; TROWS=0; TSKIPS=0
trow() { check "$1" yes "$2"; TROWS=$((TROWS + 1)); }
tskip() { echo "  SKIP: $1 — $2"; TSKIPS=$((TSKIPS + 1)); }
trow "x86-64 Linux" "$(tgt "$CC" CYRIUS_X=0)"
trow "macOS x86 (Mach-O)" "$(tgt "$CC" CYRIUS_MACHO=1)"
trow "agnos" "$(tgt "$CC" CYRIUS_TARGET_AGNOS=1)"
trow "Windows PE (in-tree emitter)" "$(tgt "$CC" CYRIUS_TARGET_WIN=1)"
# v6.6.5 — the Mach-O build must also be SILENT. An unrouted number does not fail the
# compile; it prints "syscall N not routed" and then SIGSYS-kills the process at runtime, so
# a compile-only axis passes over exactly the failure this file exists to prevent. A bare
# `include "lib/syscalls.cyr"` printed 18 such warnings before this release.
env CYRIUS_MACHO=1 "$CC" < "$D/xt.cyr" > "$D/m.bin" 2>"$D/m.err" || true
check "macOS x86 build is free of 'not routed' warnings" 0 "$(grep -c 'not routed' "$D/m.err" | tr -d ' ')"
# And the aarch64 fork must be free of raw-syscall warnings for the same reason.
# ⚠ BUILT FROM SOURCE HERE, not taken from build/cycc_aarch64. That artifact is gitignored
# and rebuilt on demand by CI/install, so in a working tree it is routinely STALE — a stale
# one carries the previous release's syscall_xlat table and reports three confident warnings
# about a peer constant this tree already moved. Measured while adding this axis.
"$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2>/dev/null
chmod +x "$D/cc_a64" 2>/dev/null
if [ -s "$D/cc_a64" ]; then
    "$D/cc_a64" < "$D/xt.cyr" > "$D/a.bin" 2>"$D/a.err" || true
    check "aarch64 build is free of raw-syscall warnings" 0 "$(grep -c 'raw syscall' "$D/a.err" | tr -d ' ')"
    check "the aarch64 build produced a binary (an empty one emits 0 warnings too)" yes "$( [ -s "$D/a.bin" ] && echo yes || echo no )"
else
    check "the aarch64 cross compiler built" yes no
fi
if [ -s "$D/cc_a64" ]; then
    trow "aarch64 (cross compiler built from src/main_aarch64.cyr)" "$(tgt "$D/cc_a64" CYRIUS_X=0)"
else
    trow "aarch64 (cross compiler built from src/main_aarch64.cyr)" no
fi
# The shipped PE compiler (install.sh's recipe: main_win.cyr through build/cycc with
# CYRIUS_TARGET_WIN=1 -> PE32+), run under a private wine.
CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$D/cycc_win.exe" 2>/dev/null || true
if [ ! -s "$D/cycc_win.exe" ]; then
    trow "Windows PE (cycc.exe built from src/main_win.cyr)" no
elif ! command -v wine > /dev/null 2>&1; then
    tskip "Windows PE (cycc.exe under wine)" "wine not installed (the cass hardware leg covers it)"
else
    export WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
    wrc=0
    timeout 300 wine "$D/cycc_win.exe" < "$D/xt.cyr" > "$D/w.bin" 2>/dev/null || wrc=$?
    trow "Windows PE (cycc.exe built from src/main_win.cyr, under wine)" "$( [ "$wrc" = 0 ] && [ -s "$D/w.bin" ] && echo yes || echo no)"
fi
# cx (6.7.20): src/main_cx.cyr predefines CYRIUS_TARGET_CX and lib/syscalls.cyr has resolved it to
# the x86_64 peer since 6.6.6 (CHANGELOG [6.6.6], bite 7b), so the probe compiles there — a wrapper a
# cx build cannot name is a hard compile error for every cx consumer. Until 6.7.20 this row was
# absent, under a note that cx predefined no macro and lib/io.cyr had never compiled for it (both
# stale since 6.6.6).
# Mutation: lib/syscalls.cyr's CYRIUS_TARGET_CX arm deleted -> this row RED, every other row green.
"$CC" < src/main_cx.cyr > "$D/cc_cx" 2>/dev/null || true
chmod +x "$D/cc_cx" 2>/dev/null
if [ -s "$D/cc_cx" ]; then
    trow "cx (cycc_cx built from src/main_cx.cyr)" "$(tgt "$D/cc_cx" CYRIUS_X=0)"
else
    trow "cx (cycc_cx built from src/main_cx.cyr)" no
fi
check "every cross-compile row ran or is a NAMED skip (none dropped silently)" "$NTROW" "$((TROWS + TSKIPS))"

echo ""
if [ "$fails" = "0" ]; then
    if [ "$TSKIPS" -gt 0 ]; then echo "SKIP: syscall-wrapper-pass — $TSKIPS cross-compile row(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
    echo "PASS: syscall-wrapper-pass — chdir/fchdir/dup/signal_default/x*/fchownat behave and cross-compile"
    exit 0
fi
echo "FAIL: syscall-wrapper-pass — $fails assertion(s) failed"
exit 1
