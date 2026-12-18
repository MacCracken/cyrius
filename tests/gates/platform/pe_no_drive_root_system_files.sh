#!/bin/sh
# tests/gates/platform/pe_no_drive_root_system_files.sh — 6.7.20 (a12, CYRIUS-2026-0056)
#
# A NATIVE PE build never opens a Linux system file. On Windows a `/`-rooted path is rooted on the
# CURRENT drive — "/etc/passwd" is C:\etc\passwd — and any local user may create C:\etc
# (BUILTIN\Users holds AD / WD on C:\). Until 6.7.20 lib/pwd.cyr `_pwd_load`, lib/grp.cyr
# `_grp_load` and lib/shadow.cyr `_shadow_load` read /etc/passwd, /etc/group and /etc/shadow on
# every target: measured on cass (the w3cx lane, 2026-12-13), a planted C:\etc\passwd made the filed
# repro's pwd_getpwnam("root") print the plant's home `/planted`, exit 0. Each loader now has a
# CYRIUS_TARGET_WIN arm that answers "no database" without opening anything — what a missing file
# answers on Linux: every lookup -1 (PwdLoadFailed / GrpLoadFailed / ShadowLoadFailed). lib/net.cyr's
# Windows resolver is the precedent (it never opens /etc/hosts or /etc/resolv.conf, 6.6.11).
#
# ⚠ WINE CANNOT SHOW THE PLANT: it maps a rooted path that exists on the Unix side to it, so there the
# base read the dev box's own /etc/passwd (`/root`) — which is the same defect, a PE program reading a
# file that is not Windows'. The planted C:\etc run is graded on real cass (the CHANGELOG records it);
# tests/tcyr/crossos/pwd_grp_shadow_windows_no_database.tcyr runs on cass in the release gate.
#
# ROWS
#   R1 (always) emit-level: a PE build of a probe calling every pwd / grp / shadow lookup carries none
#      of the strings /etc/passwd, /etc/group, /etc/shadow (the Linux arm is compiled out on PE); the
#      x86 Linux build of the same probe carries all three (the control: the search can see them).
#   R2 (wine) the filed repro, verbatim, built for PE: `no root entry`, exit 1.
#   R3 (wine) every lookup in a PE build answers -1 (pwd_getpwnam / pwd_getpwuid / grp_getgrnam /
#      grp_getgrgid / grp_getgrouplist / shadow_getspnam).
#   R4 (always) x86 Linux is unchanged: the repro prints root's home from the host's /etc/passwd, 0.
#   R5 (always) emit-level, the sweep: lib/dynlib.cyr `dynlib_read_auxv` (since 6.7.21 lib/syscalls.cyr's
#      `_auxv_copy`, which `auxv_get` shares) — a PE build carries no /proc/self/auxv (the x86 Linux
#      build does: its no-landing fallback). It read C:\proc\self\auxv: page size, AT_RANDOM /
#      AT_SYSINFO_EHDR pointers out of a file another user may plant.
#   R6 (wine) dynlib_read_auxv answers -1 in a PE build (the open-failed answer; wine's own auxv, 368 B,
#      before), and -3 for a NULL buffer still.
#   R7 (wine, its file trace) the RUNTIME row: a PE probe calling every swept fn — the account lookups,
#      dynlib_read_auxv, and lib/regression.cyr's regression_pipe_to_bin_capture / regression_exec_in_dir3
#      with no capture file (which opened /dev/null, C:\dev\null on Windows, for writing before their
#      fork answered -38) — hands Windows no `/`-rooted path under WINEDEBUG=trace+file,trace+process
#      (an open, a listing, a stat, a mkdir or a program start). The control: the probe's own relative
#      file is in the trace (a wine built without traces is a named SKIP, never a pass); the answers are
#      `4 -1 -1 -1 -1 -1 -1 -1`.
#      R7f (6.7.22) the same for the yukti and mabda folds' entry points: the mount, block-device, udev,
#      GPU, audio, partition and optical queries, the mount / unmount / eject calls, the four that start
#      /usr/bin/udevadm, and the DRM node opens, two native contexts included. yukti 2.5.1 refuses /proc,
#      /sys, /run and /dev at RUN time (a caller's own root is still read), so the strings stay in the
#      image and only the trace can grade it: never grep the .exe for them. CHANGELOG [6.7.22]
#   R8 (wine) the CLI's sweep: cbt/build.cyr `run_script` ran `run_tool("/bin/sh", …)` — file_exists +
#      CreateProcessW of the drive-relative C:\bin\sh — for `cyrius audit --internal` and `cyrius repl`.
#      Measured on cass: a planted C:\bin\sh (a PE with no extension) RAN as the victim (exit 7, its
#      output). The PE CLI, from a directory holding scripts/cyrius, scripts/check.sh and
#      scripts/cyrius-repl.sh, answers both verbs exactly `error: tool not found: /bin/sh`, exit 1 — a
#      clean Windows host's answer — and starts nothing (under wine the base printed `failed to spawn
#      tool: /bin/sh` after wine had started the Linux /bin/sh, which ran the script).
#
# MUTATION LEDGER (2026-12-13, wine 11.23; each measured, the tree restored after):
#   MU1 the base lib (79fa71edc's lib/pwd.cyr, grp.cyr, shadow.cyr) -> RED R1 (all three strings in the
#       PE build), R2 (`/root`, exit 0), R3 (`1 1 1 1 1 -1`): 1 passed, 3 failed.
#   MU2 lib/pwd.cyr's base alone -> RED R1 (/etc/passwd), R2 (`/root`), R3 (`1 1 -1 -1 -1 -1`).
#   MU3 lib/grp.cyr's base alone -> RED R1 (/etc/group), R3 (`-1 -1 1 1 1 -1`).
#   MU4 lib/shadow.cyr's base alone -> RED R1 (/etc/shadow); R3 cannot see it (wine's /etc/shadow is
#       root-only, -1 either way), which is why R1 is emit-level.
#   MU5 lib/dynlib.cyr's base (no Windows arm in dynlib_read_auxv) -> RED R5 (/proc/self/auxv in the PE
#       build), R6 (`368 -3`). Re-measured 2026-12-14 on its 6.7.21 home: lib/syscalls.cyr `_auxv_copy`
#       with its Windows arm and guard removed -> RED R5, R6 (`368 -3`), R7 (L"/proc/self/auxv").
#   MU6 lib/regression.cyr's base (the two parent-side /dev/null opens) -> RED R7 (2 x CreateFileW
#       L"/dev/null"); MU1 and MU5 are RED in R7 too (L"/etc/passwd" … L"/proc/self/auxv").
#   MU7 cbt/build.cyr's base run_script -> RED R8 (both verbs: `error: failed to spawn tool: /bin/sh`,
#       the script run by wine's Linux /bin/sh).
#
#   MU8 (2026-12-18) the 6.7.21 folds -> RED R7f, each alone: lib/yukti.cyr 2.5.0 (reads of /proc, /sys
#       and /dev, a start of /usr/bin/udevadm), lib/mabda.cyr 4.5.3 (/dev/dri/renderD128, card0 ..).
#       Re-runnable: YUKTI_LIB=<file> / MABDA_LIB=<file> grades another copy of the fold.
#
# CC = ${CYCC:-build/cycc}; CYRIUS_TARGET_WIN=1 makes it emit PE. Exit 77 = could not run.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=pe_no_drive_root_system_files
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
command -v timeout > /dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and wine's own HOME under $D — never the user's ~/.wine.
WP="$D/wp"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k > /dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w > /dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2> /dev/null || true

pass=0
fail=0
skip=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

wrun() {  # wrun DIR EXE — run EXE under wine from DIR, its stdout on ours
    ( cd "$1" && LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
        WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$2" )
}

# The staged repro (6.7.20's a12, CYRIUS-2026-0056 — a staged find, never filed as an issue), verbatim.
cat > "$D/pwroot.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/pwd.cyr"
alloc_init();
var rec[64];
var sb[4096];
if (pwd_getpwnam("root", &rec, &sb, 4096) != 1) { syscall(SYS_WRITE, 1, "no root entry\n", 14); syscall(SYS_EXIT, 1); }
var d = pwd_dir(&rec);
syscall(SYS_WRITE, 1, d, strlen(d));
syscall(SYS_WRITE, 1, "\n", 1);
syscall(SYS_EXIT, 0);
EOF

# Every lookup's answer, space-separated.
cat > "$D/acct.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"
include "lib/pwd.cyr"
include "lib/grp.cyr"
include "lib/shadow.cyr"
alloc_init();
var rec[64];
var sb[4096];
var gids: i64[16];
fn _put(v): i64 { fmt_int(v); syscall(SYS_WRITE, 1, " ", 1); return 0; }
_put(pwd_getpwnam("root", &rec, &sb, 4096));
_put(pwd_getpwuid(0, &rec, &sb, 4096));
_put(grp_getgrnam("root", &rec, &sb, 4096));
_put(grp_getgrgid(0, &rec, &sb, 4096));
_put(grp_getgrouplist("root", 0, &gids, 16));
_put(shadow_getspnam("root", &rec, &sb, 4096));
syscall(SYS_WRITE, 1, "\n", 1);
syscall(SYS_EXIT, 0);
EOF

# dynlib_read_auxv's answer into a 4 KiB buffer, then for a NULL buffer.
cat > "$D/auxv.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"
include "lib/dynlib.cyr"
alloc_init();
var ab[4096];
fmt_int(dynlib_read_auxv(&ab, 4096));
syscall(SYS_WRITE, 1, " ", 1);
fmt_int(dynlib_read_auxv(0, 4096));
syscall(SYS_WRITE, 1, "\n", 1);
syscall(SYS_EXIT, 0);
EOF

# Every swept fn once (R7): a control read of its own relative file first.
cat > "$D/sweep.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/fmt.cyr"
include "lib/pwd.cyr"
include "lib/grp.cyr"
include "lib/shadow.cyr"
include "lib/dynlib.cyr"
include "lib/regression.cyr"
alloc_init();
var rec[64];
var sb[4096];
var gids: i64[16];
var ab[4096];
var envp[8];
store64(&envp, 0);
fn _put(v): i64 { fmt_int(v); syscall(SYS_WRITE, 1, " ", 1); return 0; }
_put(file_read_all("sweep_ctl.txt", &ab, 64));
_put(pwd_getpwnam("root", &rec, &sb, 4096));
_put(grp_getgrgid(0, &rec, &sb, 4096));
_put(grp_getgrouplist("root", 0, &gids, 16));
_put(shadow_getspnam("root", &rec, &sb, 4096));
_put(dynlib_read_auxv(&ab, 4096));
_put(regression_pipe_to_bin_capture("sweep_bin.exe", "sweep_ctl.txt", 0, &envp));
_put(regression_exec_in_dir3(".", "sweep_bin.exe", 0, 0, 0, 0, &envp));
syscall(SYS_WRITE, 1, "\n", 1);
syscall(SYS_EXIT, 0);
EOF

# R7f: the yukti and mabda folds' entry points. `_no` is 1 for an Err, 0 for an Ok.
cat > "$D/folds.cyr" << 'EOF'
include "lib/yukti.cyr"
include "lib/mabda.cyr"
include "lib/fmt.cyr"
alloc_init();
fl_init();
var ctl[64];
var ver[64];
fn _put(v): i64 { fmt_int(v); syscall(SYS_WRITE, 1, " ", 1); return 0; }
fn _no(tag, payload): i64 { if (is_ok(tag)) { return 0; } return 1; }
_put(file_read_all("sweep_ctl.txt", &ctl, 64));
_put(find_mount_point("/dev/sda1"));
_put(find_mount_point("proc"));
_put(is_mounted("proc"));
_put(read_procfs_text("/proc/self/mountinfo", PROC_READ_CAP));
_put(vec_len(network_list_mounted()));
var et, ev = enumerate_devices(str_from("/sys"));
_put(_no(et, ev));
_put(vec_len(enumerate_block_devices(str_from("/sys"))));
_put(dh_scheduler(query_device_health(str_from("sda"))));
_put(query_permissions("/dev/null"));
_put(vec_len(enumerate_gpus()));
_put(gpu_count());
_put(yukti_audio_count());
var pt, pv = read_partition_table("/dev/null");
_put(_no(pt, pv));
var dt, dv = drive_status("/dev/null");
_put(_no(dt, dv));
var tt, tv = read_toc("/dev/null");
_put(_no(tt, tv));
_put(is_dvd_video("/run/media/disc"));
var st, sv = storage_mount("/dev/sda1", 0);
_put(_no(st, sv));
var ut, uv = storage_unmount("/run/media/sda1");
_put(_no(ut, uv));
var jt, jv = storage_eject("/dev/sda");
_put(_no(jt, jv));
syscall(SYS_WRITE, 1, "| ", 2);
_put(vec_len(list_devices(0)));
var qt, qv = query_device("/sys/block/sda");
_put(_no(qt, qv));
var rt, rv = reload_rules();
_put(_no(rt, rv));
var gt, gv = trigger_device("/sys/block/sda");
_put(_no(gt, gv));
syscall(SYS_WRITE, 1, "| ", 2);
_put(native_open_render_node());
_put(native_probe_device(&ver));
var which = 77;
_put(native_nv_open_card_node(&which));
_put(which);
var ct, cv = gpu_context_new_native();
_put(_no(ct, cv));
var nt, nv = gpu_context_new_native_nvidia();
_put(_no(nt, nv));
syscall(SYS_WRITE, 1, "\n", 1);
syscall(SYS_EXIT, 0);
EOF
# The tree the fold probe compiles against: the repo's, or a copy with another yukti / mabda (MU8).
FT="$ROOT"
if [ -n "${YUKTI_LIB:-}${MABDA_LIB:-}" ]; then
    FT="$D/foldtree"
    { mkdir -p "$FT" && cp -R "$ROOT/lib" "$FT/lib"; } || { echo "FAIL: $G — could not copy lib/ for YUKTI_LIB / MABDA_LIB"; exit 1; }
    if [ -n "${YUKTI_LIB:-}" ]; then cp "$YUKTI_LIB" "$FT/lib/yukti.cyr" || exit 1; fi
    if [ -n "${MABDA_LIB:-}" ]; then cp "$MABDA_LIB" "$FT/lib/mabda.cyr" || exit 1; fi
fi

# _build OUT SRC [ENV=VAL] — compile SRC with $CC into OUT; 0 when OUT is non-empty.
_build() {
    _o=$1; _s=$2; shift 2
    env "$@" "$CC" < "$_s" > "$_o" 2> "$_o.err" || true
    [ -s "$_o" ]
}

# R1 — emit-level.
if ! _build "$D/acct.exe" "$D/acct.cyr" CYRIUS_TARGET_WIN=1; then
    bad "R1: the account probe does not build for PE: $(grep -m1 '^error' "$D/acct.exe.err")"
elif ! _build "$D/acct" "$D/acct.cyr"; then
    bad "R1: the account probe does not build for x86 Linux: $(grep -m1 '^error' "$D/acct.err")"
else
    inpe=""
    inelf=""
    for s in /etc/passwd /etc/group /etc/shadow; do
        if LC_ALL=C grep -a -q -F "$s" "$D/acct.exe"; then inpe="$inpe $s"; fi
        if LC_ALL=C grep -a -q -F "$s" "$D/acct"; then inelf="$inelf $s"; fi
    done
    if [ "$inelf" != " /etc/passwd /etc/group /etc/shadow" ]; then
        bad "R1 (control): the x86 Linux build carries only '$inelf' of /etc/passwd /etc/group /etc/shadow — the search cannot be trusted"
    elif [ -n "$inpe" ]; then
        bad "R1: the PE build still carries$inpe — a Linux system path a Windows program would open on the current drive"
    else ok "R1: the PE build carries no /etc/passwd, /etc/group or /etc/shadow (the x86 Linux build carries all three)"; fi
fi

# R4 — x86 Linux unchanged (before wine, so it runs where wine is absent).
if ! _build "$D/pwroot" "$D/pwroot.cyr"; then bad "R4: the repro does not build for x86 Linux: $(grep -m1 '^error' "$D/pwroot.err")"
else
    chmod +x "$D/pwroot"
    want=$(awk -F: '$1 == "root" { print $6; exit }' /etc/passwd)
    rc=0; got=$("$D/pwroot") || rc=$?
    if [ -z "$want" ]; then
        echo "  SKIP: R4 — this host's /etc/passwd has no root record"; skip=$((skip + 1))
    elif [ "$rc" = 0 ] && [ "$got" = "$want" ]; then ok "R4: on x86 Linux the repro prints root's home from /etc/passwd ($want), exit 0"
    else bad "R4: on x86 Linux the repro exits $rc printing '$got' (want '$want', 0)"; fi
fi

# R5 — emit-level, dynlib_read_auxv.
if ! _build "$D/auxv.exe" "$D/auxv.cyr" CYRIUS_TARGET_WIN=1; then
    bad "R5: the auxv probe does not build for PE: $(grep -m1 '^error' "$D/auxv.exe.err")"
elif ! _build "$D/auxv" "$D/auxv.cyr"; then
    bad "R5: the auxv probe does not build for x86 Linux: $(grep -m1 '^error' "$D/auxv.err")"
elif ! LC_ALL=C grep -a -q -F /proc/self/auxv "$D/auxv"; then
    bad "R5 (control): the x86 Linux build carries no /proc/self/auxv — the search cannot be trusted"
elif LC_ALL=C grep -a -q -F /proc/self/auxv "$D/auxv.exe"; then
    bad "R5: the PE build still carries /proc/self/auxv — dynlib_read_auxv opens the drive-relative \\proc\\self\\auxv there"
else ok "R5: the PE build of dynlib_read_auxv carries no /proc/self/auxv (the x86 Linux build does)"; fi

# R2, R3, R6 — wine.
if ! command -v wine > /dev/null 2>&1; then
    echo "  SKIP: R2-R3, R6-R8 — wine not installed (cass runs pwd_grp_shadow_windows_no_database.tcyr and fdlopen_dynlib_decline.tcyr for real)"
    skip=$((skip + 6))
else
    mkdir -p "$WHM" "$D/w"
    if ! _build "$D/w/pwroot.exe" "$D/pwroot.cyr" CYRIUS_TARGET_WIN=1; then
        bad "R2: the repro does not build for PE: $(grep -m1 '^error' "$D/w/pwroot.exe.err")"
    else
        rc=0; wrun "$D/w" pwroot.exe > "$D/r2.out" 2> "$D/r2.err" || rc=$?
        if [ "$rc" = 1 ] && [ "$(tr -d '\r' < "$D/r2.out")" = 'no root entry' ]; then
            ok "R2: the filed repro built for PE prints 'no root entry' and exits 1 under wine (no /etc/passwd is read)"
        else bad "R2: the filed repro built for PE exits $rc printing '$(tr -d '\r' < "$D/r2.out" | head -c 80)' under wine (want 'no root entry', 1)"; fi
    fi
    if [ -s "$D/acct.exe" ]; then
        cp "$D/acct.exe" "$D/w/acct.exe"
        rc=0; wrun "$D/w" acct.exe > "$D/r3.out" 2> "$D/r3.err" || rc=$?
        got=$(tr -d '\r' < "$D/r3.out")
        if [ "$rc" = 0 ] && [ "$got" = '-1 -1 -1 -1 -1 -1 ' ]; then
            ok "R3: under wine every pwd / grp / shadow lookup in a PE build answers -1"
        else bad "R3: under wine the PE lookups answer '$got' (exit $rc; want six -1s: pwnam pwuid grnam grgid grouplist spnam)"; fi
    else bad "R3: no PE account probe (R1 did not build it)"; fi
    if [ -s "$D/auxv.exe" ]; then
        cp "$D/auxv.exe" "$D/w/auxv.exe"
        rc=0; wrun "$D/w" auxv.exe > "$D/r6.out" 2> "$D/r6.err" || rc=$?
        got=$(tr -d '\r' < "$D/r6.out")
        if [ "$rc" = 0 ] && [ "$got" = '-1 -3' ]; then
            ok "R6: under wine dynlib_read_auxv answers -1 in a PE build (and -3 for a NULL buffer)"
        else bad "R6: under wine dynlib_read_auxv answers '$got' (exit $rc; want '-1 -3' — a count is a file read)"; fi
    else bad "R6: no PE auxv probe (R5 did not build it)"; fi
    # R7, R7f — the runtime rows: wine's file and process traces see every path the probe hands Windows.
    # r7 ROW EXE WHAT WANT — run EXE (its control file is sweep_ctl.txt), grade the trace, then WANT.
    r7() {
        rc=0
        ( cd "$D/w" && LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" \
            WINEDEBUG=trace+file,trace+process WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' \
            timeout 300 wine "$2" ) > "$D/$1.out" 2> "$D/$1.trace" || rc=$?
        got=$(tr -d '\r' < "$D/$1.out")
        # Trace lines only: wine prints its own prefix as L"/..." in others.
        rooted=$(grep -aE ':trace:(file|process):.*L"/' "$D/$1.trace" | grep -aoE 'L"/[^"]*"' | sort -u | tr '\n' ' ' || true)
        if ! grep -aq 'CreateFileW L"sweep_ctl.txt"' "$D/$1.trace"; then
            echo "  SKIP: $1 — wine's file trace shows no CreateFileW of the probe's own file (a wine built without traces?)"
            skip=$((skip + 1))
        elif [ -n "$rooted" ]; then
            bad "$1: under wine's file and process traces the PE probe of $3 named $(printf '%s' "$rooted" | wc -w | tr -d ' ') /-rooted path(s), C:\\... on Windows: $(printf '%s' "$rooted" | cut -c1-400)"
        elif [ "$rc" != 0 ] || [ "$got" != "$4" ]; then
            bad "$1: the PE probe of $3 exits $rc answering '$got' (want '$4')"
        else ok "$1: under wine's file and process traces a PE probe calling $3 names no /-rooted path (its own file: seen)"; fi
    }
    printf 'ctl\n' > "$D/w/sweep_ctl.txt"
    if ! _build "$D/w/sweep.exe" "$D/sweep.cyr" CYRIUS_TARGET_WIN=1; then
        bad "R7: the sweep probe does not build for PE: $(grep -m1 '^error' "$D/w/sweep.exe.err")"
    else r7 R7 sweep.exe "every swept fn" '4 -1 -1 -1 -1 -1 -1 -1 '; fi
    cd "$FT" || exit 1
    if ! _build "$D/w/folds.exe" "$D/folds.cyr" CYRIUS_TARGET_WIN=1; then
        bad "R7f: the yukti / mabda probe does not build for PE: $(grep -m1 '^error' "$D/w/folds.exe.err")"
    else r7 R7f folds.exe "the yukti and mabda entry points" \
        '4 0 0 0 0 0 1 0 0 0 0 0 0 1 1 1 0 1 1 1 | 0 1 1 1 | -2 -2 -2 77 1 1 '; fi
    cd "$ROOT" || exit 1
    # R8 — the CLI's run_script: `audit --internal` and `repl` start no /bin/sh.
    mkdir -p "$D/cli/scripts"
    if ! _build "$D/cli/cyrius.exe" "$ROOT/cbt/cyrius.cyr" CYRIUS_TARGET_WIN=1; then
        bad "R8: cbt/cyrius.cyr does not build for PE: $(grep -m1 '^error' "$D/cli/cyrius.exe.err")"
    else
        : > "$D/cli/scripts/cyrius"
        for sc in check.sh cyrius-repl.sh; do printf ': > sh_ran\necho SH-RAN\nexit 5\n' > "$D/cli/scripts/$sc"; done
        r8=""
        for verb in audit repl; do
            if [ "$verb" = audit ]; then set -- audit --internal; else set -- repl; fi
            rc=0
            ( cd "$D/cli" && LANG=C.UTF-8 WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine cyrius.exe "$@" ) \
                > "$D/r8.$verb.out" 2>&1 || rc=$?
            got=$(tr -d '\r' < "$D/r8.$verb.out")
            if [ "$rc" != 1 ] || [ "$got" != 'error: tool not found: /bin/sh' ]; then
                r8="$r8 [$*: exit $rc, '$(printf '%s' "$got" | tr '\n' '|' | head -c 100)']"
            fi
        done
        if [ -e "$D/cli/sh_ran" ]; then r8="$r8 [a script ran: sh_ran exists]"; fi
        if [ -z "$r8" ]; then
            ok "R8: the PE CLI's audit --internal and repl answer 'error: tool not found: /bin/sh', exit 1, and start nothing"
        else bad "R8: the PE CLI's run_script (want 'error: tool not found: /bin/sh', exit 1):$r8"; fi
    fi
fi

echo "$G: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ] || exit 1
exit 0
