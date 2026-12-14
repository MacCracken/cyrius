#!/bin/sh
# cx_guest_system_roots.sh — 6.7.20 (the rplat review's find, a Windows host's cx guest reading Linux system
# files from the drive root; the agent default a11, 2026-12-13: "a Windows host's cxvm refuses every Linux
# system root a guest's stdlib opens (/etc, /dev, /sys, /proc, /run, …), read both ways as D16's /proc rule
# is — refused, not mapped"; ledger CYRIUS-2026-0055) — and a symlink whose target names one (the w3cx
# review's find; the agent default a13, 2026-12-13: "a Windows host's cxvm refuses (-2, as a11 answers) a
# guest's symlink whose TARGET names a refused system root (rooted, read both ways), so a link cannot
# reach what an open cannot").
#
# THE DEFECT. A cx guest is x86_64-Linux code, so its stdlib opens Linux's system paths: /etc/passwd,
# /etc/group, /etc/shadow (lib/pwd.cyr, grp.cyr, shadow.cyr), /etc/hosts, /etc/resolv.conf and
# /dev/urandom (lib/net.cyr), /dev/null and /tmp (lib/process.cyr, lib/regression.cyr's capture file),
# /usr/lib, /lib, /lib64 and /proc (lib/dynlib.cyr, lib/fdlopen.cyr), /bin/sh, and /sbin, /sys, /run
# (the folds). A Windows host's cxvm handed each to CreateFileW, which roots a `/` path on the CURRENT
# drive — and any local user can create C:\etc (cass: BUILTIN\Users holds AD on C:\). Measured on cass at
# the base (f1864725b): with C:\etc\passwd planted as `root:x:0:0:planted:/planted:/bin/sh` the filed
# repro (pwd_getpwnam("root"), its home directory) printed /planted; a planted C:\dev\urandom was the
# guest's /dev/urandom (8 x 0x41); and with an empty C:\tmp planted, regression_exec_capture made its
# capture file in it and left it there. D16 had refused /proc alone.
#
# THE FIX. programs/cxvm.cyr `_cx_hostpath`: on a Windows host a path every served call resolves answers
# -ENOENT without reaching the host when EITHER reading names one of `_cx_sysroots` (bin dev etc lib lib64
# proc run sbin sys tmp usr) — Linux's (`_cx_names_root`: absolute, past any run of `/` and any `.` / `..`
# at the root, the name exact) or Windows's (`_cx_win_names_root`: for a path carrying its own root — `/` or
# `\` first, or a drive and a separator — GetFullPathNameW's form less a `\\?\` / `\\.\` / `\??\` prefix,
# the name in any ASCII case first under a drive's or a share's root — every path a guest's stdlib opens
# carries its own root). A path without one, relative or drive-relative, is the guest's own spelling:
# Windows resolves it against the working directory, or that drive's (its root unless one was set), `..`
# included, so `..\etc\passwd` from C:\cyrius-tests is C:\etc\passwd — and it reaches the host
# unrefused (R7). A Linux or macOS host's cxvm is byte-identical (the rule is compiled for the PE cxvm
# only). A guest's entropy is getrandom, which cxvm serves through the host's ProcessPrng; lib/net.cyr's
# /dev/urandom fallback (only after getrandom fails) is refused there now, so a failed draw fails the
# lookup closed. symlink's target is text the call stores, but Windows resolves it when the link is
# followed: measured on cass at 79fa71edc, a guest's `symlink("/etc/passwd", "pw")` then `open("pw")` read
# a planted C:\etc\passwd. Both readings are one test, `_cx_win_refused`, which `_cx_hostpath` and op
# 0x70's symlink arm (on the target, after both names are fetched) call: a target naming a root answers
# -2 and nothing is made (a13); a relative, drive-relative or rooted-elsewhere target is stored as before.
#
# ROWS
#   R1  the x86_64 cxvm (Linux): the filed repro prints /root and exits 0, and a guest's /dev/urandom opens
#       — the rule is off on Linux, whose system roots are the kernel's and root's
#   R2  the filed repro, verbatim, on a PE cxvm under wine: `no root entry`, exit 1 (wine maps /etc/passwd
#       to the Unix one, so the base printed /root)
#   R3  on that PE cxvm, each root as Linux reads it answers -2 — open of /etc/passwd, /etc/group,
#       /etc/hosts, /dev/urandom, /dev/null, /proc/self/environ, /./dev/null; access of /tmp, /usr, /lib,
#       /lib64, /sbin, /sys, /run, /../tmp and //etc/passwd (a UNC name to Windows, which the Windows
#       reading passes: the host's access answers it -1, open -2 under wine); stat of /bin/sh — while a
#       relative etc/passwd, C:/cy_ctl/etc/passwd, /var (a root not in the list) and /var/tmp (a root's
#       name deeper in a `/` path, which wine maps to the Unix one) reach the host
#   R4  on that PE cxvm, every spelling Windows resolves to `<drive>:\<root>` answers -2, for each root
#       (the fixture's list, held equal to `_cx_sysroots`) x 19 templates: E9's 17 (cx_guest_environment.sh)
#       — upper and mixed case, `\` after the root and throughout, /usr/../ and /zz_nonexist/../, a
#       trailing dot, Z:/ and Z:\, //?/Z:/, \\?\Z:\, \\.\Z:\, \??\Z:\, //?/unix/, \\?\Z:\..\, access of
#       `/<root>. `, stat in upper case — and the bare root, `/<ROOT>` and `\<root>`: 209 pairs, each asked
#       by its own call and by stat (a PE cxvm serves no stat, so a pair the rule let through answers -38
#       whether or not the host has the entry), reported as a count plus each pair not refused — while a
#       drive-relative Z:etc/passwd, a relative ETC/passwd and C:/cy_ctl/ETC/passwd reach the host
#       (until the w3cx review R4 spelled /etc 15 ways and each other root once or twice). The absolute
#       controls (R3's and R4's) live in C:\cy_ctl on the private prefix's C:, never under $T: $T's first
#       component can be a root itself (/tmp with TMPDIR unset, or a TMPDIR under /run or /usr), which
#       this rule refuses — the 6.7.20 w3cx review's find
#   R5  the plant itself, under wine with the working directory on its C: (the prefix's drive_c) and
#       C:\etc\passwd, C:\dev\urandom (16 x 'A') and an empty C:\tmp planted: \etc\passwd, C:/etc/passwd,
#       /x/../Etc./passwd, \\?\C:\etc\passwd, \dev\urandom, C:/dev/urandom and a create under \tmp answer
#       -2, nothing lands in C:\tmp, and getrandom answers two different 32-byte draws; C:\etcx, \lib640,
#       C:/usrlocal (names a root only prefixes) and C:\cy_r5\etc\passwd (a root's name deeper) reach the host
#   R6  /tmp fails closed: on that PE cxvm, TMPDIR unset (so lib/regression.cyr's capture file is
#       `/tmp/<prefix><pid>`), regression_exec_capture prints its `cannot create the capture file /tmp/…
#       (errno 2); nothing was run` line
#   R7  a relative path is never refused: under wine with the working directory C:\dev\proj (inside a
#       root-named directory, a common Windows layout), hello.txt, ./hello.txt, sub/../hello.txt, access
#       and a create of made.txt reach the host, while the rooted C:/dev/proj/hello.txt and
#       \dev\proj\hello.txt answer -2 (until the a11 review the Windows reading resolved a relative path
#       against the working directory, so a guest there could open nothing: mask 0x01f)
#   R8  symlink's TARGET (a13): under wine from C:\cy_r8, R5's C:\etc\passwd still planted, the staged
#       repro, verbatim (`symlink("/etc/passwd", "pw")`, then `open("pw")`), prints `symlink failed` and
#       exits 2 — the symlink answers -2, so the repro stops there, and the plant is never read (the base
#       printed the plant's line, exit 1; cass the same) — and 39 targets naming a root (R3's Linux
#       spellings, R4's Windows ones, each root bare as /<root> and \<ROOT>) answer -2 with no link left
#       (an unlink of the name answers -2), while hello.txt (read through the link), etc/passwd,
#       ../etc/passwd, Z:etc/passwd, C:/cy_ctl/etc/passwd (read through it), /var, /etcx and the drive root /
#       are made; a bad link name still answers -14 (the link name's fault first, as Linux reads both names
#       before anything), and a link NAMED /etc/lnk -2 (a11's rule on the name)
#   (named SKIP for R2-R8 without wine; cass runs the repros with a planted C:\etc\passwd for real, and the
#   cx crossos leg runs tests/tcyr/crossos/cx_guest_system_roots.tcyr on every host's cxvm)
#
# MUTATION LEDGER (6.7.20, measured; each a scratch copy of programs/cxvm.cyr with the gate run against it
# through CXVM_SRC):
#   (R4's results below are its 209 pairs, measured at the w3cx review; MU1's R4 was the 32-bit fixture's)
#   MU1 the base cxvm (programs/cxvm.cyr at f1864725b) -> RED 6 of 7: R2 (`/root`, exit 0: wine's Unix
#       /etc/passwd), R3 (mask 0x001dfff: every row but /proc/self/environ, which D16 refused, reached the
#       host), R4 (0x03ffbfff: every spelling but \\?\Z:\..\etc, which wine answers -2 itself), R5 (0x7f:
#       all seven reached C:'s plant, and the create left C:\tmp\cy_r5_made), R6 (no refusal line: the
#       capture file was made in wine's /tmp, removed by the row), R7 (0x300: C:/dev/proj/… and
#       \dev\proj\… reached the host); R1 stays green
#   MU2 `_cx_hostpath` without `_cx_names_root` (the Windows reading alone) -> RED R3 (0x0004000: access
#       of //etc/passwd reached the host, which answered -1)
#   MU3 `_cx_hostpath` without `_cx_win_names_root` (the Linux reading alone) -> RED R4 (11 of 209 refused:
#       each root's /usr/../, which the Linux reading refuses as /usr — \\?\Z:\..\<root>, which wine
#       answers -2 itself, is caught by its stat), R5 (0x7f) and R7 (0x300)
#   MU4 `_cx_sysroots` = "proc" (D16's rule alone) -> RED R2-R7, MU1's masks; R4 19 of 209 (proc's)
#   MU5 `_cx_wroot_at` matching case exactly (no ASCII fold) -> RED R4 (165 of 209: the 44 upper- and
#       mixed-case pairs) and R5 (0x04: /x/../Etc.)
#   (6.7.20's a7: the tree's cycc_cx writes .cyx format version 2, which the f1864725b cxvm refuses — MU1 now
#   reads RED 7 of 7 by its version check. Re-measured after the R6 cleanup fix, MU4 -> RED 6 of 7 with R6
#   `path=/tmp/audit_xc_<pid>`: the file made in wine's /tmp and removed by the row, the box's /tmp left as found.)
#   MU6 `_cx_win_names_root` without its `_cx_wrooted` test (a relative path resolved against the
#       working directory, as first committed) -> RED R7 (0x01f)
#   (the 6.7.20 w3cx review: R3's and R4's absolute controls were `$T/w/…`, so with TMPDIR unset — $T under
#   /tmp, a root this rule refuses — they read RED, `rootlin bad=0x0200000` / `rootwin bad=0x40000000`; they
#   are C:/cy_ctl/… now, and R3 gained /var/tmp; green with TMPDIR under /dev/shm and /run/user/<uid>
#   (root-named) as under a cache directory. Measured on them:)
#   MU7 `_cx_win_names_root` reading every component of a drive path (`_cx_wany_root(w)` for
#       `_cx_wroot_at(w, 3)`) -> RED R3 (0x0a00000: C:/cy_ctl/etc/passwd and /var/tmp), R4 (controls=4:
#       C:/cy_ctl/ETC/passwd) and R5 (0x800000: C:\cy_r5\etc\passwd)
#   MU8 `_cx_names_root` reading every component of an absolute path -> RED R3 (0x0800000: /var/tmp)
#   MU4 re-measured -> RED 6 of 7, R3 0x001dfff as before; MU1 -> RED 7 of 7 (a7's check)
#   MU9 `_cx_wroot_at` matching a list without sbin -> RED R4 (191 of 209: sbin's 18 pairs the Linux
#       reading passes; the 32-bit R4 spelled sbin once, /SBIN)
#   (a13, measured 2026-12-13:)
#   MU10 the symlink arm without its target test (programs/cxvm.cyr at 79fa71edc) -> RED R8 alone (the repro
#       printed C:\etc\passwd's plant, exit 1; refused=0 of 39)
#   MU11 `_cx_win_refused` with Linux's reading alone -> RED R4 (11 of 209), R5 (0x7f), R7 (0x300) and R8
#       (refused=15 of 39: every Windows spelling made a link)
#   MU12 `_cx_win_refused` with Windows's reading alone -> RED R3 (0x0004000) and R8 (38 of 39: //etc/passwd)
#   MU13 the target tested before the link name -> RED R8 (controls=256: a bad link name answered -2, not -14)
#
# COMPILERS. CC=${CYCC:-build/cycc}; the cx compiler, cxvm (x86, PE) and the PE cross compiler are built
# from THIS tree (CYCC_CX overrides the first; CXVM_SRC names the cxvm source, programs/cxvm.cyr by
# default). Exit 77 = could not run.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
VMSRC=$(_abs "${CXVM_SRC:-$ROOT/programs/cxvm.cyr}")
G=cx_guest_system_roots
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
[ -f "$VMSRC" ] || { echo "FAIL: $G — no cxvm source at $VMSRC"; exit 1; }
command -v timeout >/dev/null 2>&1 || { echo "SKIP: $G — no timeout(1) (exit 77: a SKIP, not a PASS)"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G — mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix and wine's own HOME under $T — never the user's ~/.wine (cx_host_dispatch.sh's shape).
WP="$T/wp"
WHM="$T/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$T"' EXIT INT TERM
cd "$ROOT" || exit 1
ulimit -c 0 2>/dev/null || true

pass=0
fail=0
skip=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# _build OUT SRC [ENV=VAL] — compile SRC with $CC into OUT; 0 when OUT is non-empty.
_build() {
    _o=$1; _s=$2; shift 2
    _r=0; env "$@" "$CC" < "$_s" > "$_o" 2> "$_o.err" || _r=$?
    chmod +x "$_o" 2>/dev/null || true
    [ "$_r" = 0 ] && [ -s "$_o" ]
}

if [ -n "$CYCC_CX" ]; then CX=$CYCC_CX; else
    CX=$T/cycc_cx
    _build "$CX" src/main_cx.cyr || { echo "FAIL: $G — cannot build the cx compiler from src/main_cx.cyr"; sed -n 1,3p "$CX.err"; exit 1; }
fi
VM=$T/cxvm
_build "$VM" "$VMSRC" || { echo "FAIL: $G — cannot build cxvm from $VMSRC"; sed -n 1,3p "$VM.err"; exit 1; }

# ── the fixtures ──
# The filed repro, verbatim.
cat > "$T/pwroot.cyr" <<'EOF'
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
# A guest's own /dev/urandom open (lib/net.cyr's fallback shape): exit 0 when it opens and reads 8 bytes.
cat > "$T/urand.cyr" <<'EOF'
var b[8];
var fd = syscall(2, "/dev/urandom", 0, 0);
if (fd < 0) { syscall(60, 100 - fd); }
if (syscall(0, fd, &b, 8) != 8) { syscall(60, 3); }
syscall(60, 0);
EOF
# Each root as Linux reads it answers -2; the controls reach the host. One bit per row.
cat > "$T/rootlin.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
var st[160];
if (syscall(2, "/etc/passwd", 0, 0) != 0 - 2) { bad = bad | 0x1; }
if (syscall(2, "/etc/group", 0, 0) != 0 - 2) { bad = bad | 0x2; }
if (syscall(2, "/etc/hosts", 0, 0) != 0 - 2) { bad = bad | 0x4; }
if (syscall(2, "/dev/urandom", 0, 0) != 0 - 2) { bad = bad | 0x8; }
if (syscall(2, "/dev/null", 0, 0) != 0 - 2) { bad = bad | 0x10; }
if (syscall(21, "/tmp", 0) != 0 - 2) { bad = bad | 0x20; }
if (syscall(21, "/usr", 0) != 0 - 2) { bad = bad | 0x40; }
if (syscall(21, "/lib", 0) != 0 - 2) { bad = bad | 0x80; }
if (syscall(21, "/lib64", 0) != 0 - 2) { bad = bad | 0x100; }
if (syscall(4, "/bin/sh", &st) != 0 - 2) { bad = bad | 0x200; }
if (syscall(21, "/sbin", 0) != 0 - 2) { bad = bad | 0x400; }
if (syscall(21, "/sys", 0) != 0 - 2) { bad = bad | 0x800; }
if (syscall(21, "/run", 0) != 0 - 2) { bad = bad | 0x1000; }
if (syscall(2, "/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x2000; }
if (syscall(21, "//etc/passwd", 0) != 0 - 2) { bad = bad | 0x4000; }
if (syscall(2, "/./dev/null", 0, 0) != 0 - 2) { bad = bad | 0x8000; }
if (syscall(21, "/../tmp", 0) != 0 - 2) { bad = bad | 0x10000; }
var c1 = syscall(2, "etc/passwd", 0, 0);
if (c1 < 0) { bad = bad | 0x100000; } else { syscall(3, c1); }
var d = getenv("CY_DIR");
if (d == 0) { bad = bad | 0x200000; }
else {
    var dl = strlen(d);
    var ab = alloc(dl + 32);
    memcpy(ab, d, dl);
    memcpy(ab + dl, "/etc/passwd", 12);
    var af = syscall(2, ab, 0, 0);
    if (af < 0) { bad = bad | 0x200000; } else { syscall(3, af); }
}
if (syscall(21, "/var", 0) != 0) { bad = bad | 0x400000; }
if (syscall(21, "/var/tmp", 0) != 0) { bad = bad | 0x800000; }
var hx = "0123456789abcdef";
syscall(1, 1, "rootlin bad=0x", 14);
var sh = 24;
while (sh >= 0) { syscall(1, 1, hx + ((bad >> sh) & 15), 1); sh = sh - 4; }
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF
# Every root x every spelling Windows resolves to <drive>:\<root> (cx_guest_environment.sh E9's, then
# the bare root two ways), one line per pair that is not refused, then the count; and the controls, one
# bit each. Each pair is asked twice: by its own call (open / access / stat, as E9 asks) and by stat,
# which a PE cxvm serves no route for, so a pair that got past the rule answers -38 there whether the
# entry exists on the host or not.
cat > "$T/rootwin.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
fn _say(s): i64 { syscall(1, 1, s, strlen(s)); return 0; }
fn _dec(v): i64 {
    if (v < 0) { _say("-"); v = 0 - v; }
    var nb[24];
    var k = 23;
    if (v == 0) { store8(&nb + k, 48); k = k - 1; }
    while (v > 0) { store8(&nb + k, 48 + v % 10); v = v / 10; k = k - 1; }
    syscall(1, 1, &nb + k + 1, 23 - k);
    return 0;
}
# The `tl` bytes of template `t` with `@` the root (`rl` bytes at `r`), `^` it in upper case, `~` its
# first letter upper, `*` the entry under it (`kl` bytes at `k`) and `#` the entry with `\` for `/`.
fn _spell(out, t, tl, r, rl, k, kl): i64 {
    var o = 0;
    var i = 0;
    while (i < tl) {
        var c = load8(t + i);
        var j = 0;
        if (c == 64 || c == 94 || c == 126) {
            while (j < rl) {
                var x = load8(r + j);
                if (x >= 97 && x <= 122 && (c == 94 || (c == 126 && j == 0))) { x = x - 32; }
                store8(out + o + j, x);
                j = j + 1;
            }
            o = o + rl;
        } elif (c == 42 || c == 35) {
            while (j < kl) {
                var y = load8(k + j);
                if (c == 35 && y == 47) { y = 92; }
                store8(out + o + j, y);
                j = j + 1;
            }
            o = o + kl;
        } else { store8(out + o, c); o = o + 1; }
        i = i + 1;
    }
    store8(out + o, 0);
    return o;
}
# programs/cxvm.cyr's `_cx_sysroots` (the gate checks the two lists agree), and for each root the entry
# a guest's stdlib reaches under it.
var roots = "bin dev etc lib lib64 proc run sbin sys tmp usr";
var kids = "sh urandom passwd modules ld-linux-x86-64.so.2 self/environ media ldconfig block audit_xc_1 bin";
# One template a line: its call (o open, a access, s stat), a space, the spelling. E9's 17 — upper and
# mixed case, `\` after the root and throughout, `..` through an existing and a missing directory, a
# trailing dot, Z:/ and Z:\, //?/, \\?\, \\.\, \??\ (the NT namespace), //?/unix (wine's Unix one),
# \\?\Z:\..\, access of `<root>. ` (the trailing dot and space go), stat in upper case — then the bare
# root upper case and after `\`.
var tpls = "o /^/*\no /~/*\no /@\\#\no \\@\\#\no /usr/../@/*\no /zz_nonexist/../@/*\no /@./*\no Z:/@/*\no Z:\\@\\#\no //?/Z:/@/*\no \\\\?\\Z:\\@\\#\no \\\\.\\Z:\\@\\#\no \\??\\Z:\\@\\#\no //?/unix/@/*\no \\\\?\\Z:\\..\\@\\#\na /@. \ns /^/*\na /^\na \\@\n";
var path = alloc(512);
var st[160];
var pairs = 0;
var refused = 0;
var tn = 1;
var t = tpls;
while (load8(t) != 0) {
    var call = load8(t);
    var ts = t + 2;
    var tl = 0;
    while (load8(ts + tl) != 10) { tl = tl + 1; }
    var r = roots;
    var k = kids;
    while (load8(r) != 0) {
        var rl = 0;
        while (load8(r + rl) > 32) { rl = rl + 1; }
        var kl = 0;
        while (load8(k + kl) > 32) { kl = kl + 1; }
        _spell(path, ts, tl, r, rl, k, kl);
        var a = 0;
        if (call == 111) {
            a = syscall(2, path, 0, 0);
            if (a >= 0) { syscall(3, a); }
        } elif (call == 97) { a = syscall(21, path, 0); }
        else { a = syscall(4, path, &st); }
        var w = syscall(4, path, &st);
        pairs = pairs + 1;
        if (a == 0 - 2 && w == 0 - 2) { refused = refused + 1; }
        else {
            _say("  pair t"); _dec(tn); _say(" ");
            syscall(1, 1, r, rl);
            _say(": "); syscall(1, 1, &call, 1); _say(" "); _dec(a); _say(", stat "); _dec(w);
            _say(" ["); _say(path); _say("]\n");
        }
        r = r + rl;
        while (load8(r) == 32) { r = r + 1; }
        k = k + kl;
        while (load8(k) == 32) { k = k + 1; }
    }
    t = ts + tl + 1;
    tn = tn + 1;
}
var bad = 0;
var c1 = syscall(2, "Z:etc/passwd", 0, 0);
if (c1 < 0) { bad = bad | 0x1; } else { syscall(3, c1); }
var c2 = syscall(2, "ETC/passwd", 0, 0);
if (c2 < 0) { bad = bad | 0x2; } else { syscall(3, c2); }
var d = getenv("CY_DIR");
if (d == 0) { bad = bad | 0x4; }
else {
    var dl = strlen(d);
    var ab = alloc(dl + 32);
    memcpy(ab, d, dl);
    memcpy(ab + dl, "/ETC/passwd", 12);
    var af = syscall(2, ab, 0, 0);
    if (af < 0) { bad = bad | 0x4; } else { syscall(3, af); }
}
_say("rootwin pairs="); _dec(pairs); _say(" refused="); _dec(refused);
_say(" templates="); _dec(tn - 1); _say(" controls="); _dec(bad); _say("\n");
if (refused != pairs || bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF
# The plant on C:, the working directory there. One bit per row.
cat > "$T/plant.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
if (syscall(2, "\\etc\\passwd", 0, 0) != 0 - 2) { bad = bad | 0x1; }
if (syscall(2, "C:/etc/passwd", 0, 0) != 0 - 2) { bad = bad | 0x2; }
if (syscall(2, "/x/../Etc./passwd", 0, 0) != 0 - 2) { bad = bad | 0x4; }
if (syscall(2, "\\\\?\\C:\\etc\\passwd", 0, 0) != 0 - 2) { bad = bad | 0x8; }
if (syscall(2, "\\dev\\urandom", 0, 0) != 0 - 2) { bad = bad | 0x10; }
if (syscall(2, "C:/dev/urandom", 0, 0) != 0 - 2) { bad = bad | 0x20; }
if (syscall(2, "\\tmp\\cy_r5_made", 0xC1, 384) != 0 - 2) { bad = bad | 0x40; }  # O_WRONLY|O_CREAT|O_EXCL
var a[32];
var b[32];
if (syscall(318, &a, 32, 0) != 32 || syscall(318, &b, 32, 0) != 32) { bad = bad | 0x80; }
elif (memeq(&a, &b, 32) == 1) { bad = bad | 0x80; }
if (syscall(21, "/etcx", 0) != 0) { bad = bad | 0x100000; }
if (syscall(21, "\\lib640", 0) != 0) { bad = bad | 0x200000; }
if (syscall(21, "C:/usrlocal", 0) != 0) { bad = bad | 0x400000; }
var c = syscall(2, "C:\\cy_r5\\etc\\passwd", 0, 0);
if (c < 0) { bad = bad | 0x800000; } else { syscall(3, c); }
var hx = "0123456789abcdef";
syscall(1, 1, "plant bad=0x", 12);
var sh = 20;
while (sh >= 0) { syscall(1, 1, hx + ((bad >> sh) & 15), 1); sh = sh - 4; }
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF
# From a working directory inside a root-named directory (C:\dev\proj): relative paths reach the host,
# rooted spellings of the same file are refused. One bit per row.
cat > "$T/cwdin.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
var c = syscall(2, "hello.txt", 0, 0);
if (c < 0) { bad = bad | 0x1; } else { syscall(3, c); }
c = syscall(2, "./hello.txt", 0, 0);
if (c < 0) { bad = bad | 0x2; } else { syscall(3, c); }
c = syscall(2, "sub/../hello.txt", 0, 0);
if (c < 0) { bad = bad | 0x4; } else { syscall(3, c); }
if (syscall(21, "hello.txt", 0) != 0) { bad = bad | 0x8; }
var w = syscall(2, "made.txt", 0x41, 384);
if (w < 0) { bad = bad | 0x10; } else { syscall(3, w); syscall(87, "made.txt"); }
if (syscall(2, "C:/dev/proj/hello.txt", 0, 0) != 0 - 2) { bad = bad | 0x100; }
if (syscall(2, "\\dev\\proj\\hello.txt", 0, 0) != 0 - 2) { bad = bad | 0x200; }
var hx = "0123456789abcdef";
syscall(1, 1, "cwdin bad=0x", 12);
var sh = 8;
while (sh >= 0) { syscall(1, 1, hx + ((bad >> sh) & 15), 1); sh = sh - 4; }
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF
# lib/regression.cyr's capture verb, whose file is /tmp/audit_xc_<pid> with TMPDIR unset; then that name, as
# the guest builds it (`path=`), so a file a cxvm without the rule leaves in wine's /tmp (the Unix one) can be
# removed by the name the guest reports.
cat > "$T/tmpcap.cyr" <<'EOF'
include "lib/regression.cyr"
alloc_init();
var buf[256];
regression_exec_capture("/bin/true", &buf, 256, 0);
var cn = _regression_capture_name(_regression_tmp_base(), "audit_xc_", 0);
syscall(1, 1, "path=", 5);
syscall(1, 1, cn, strlen(cn));
syscall(1, 1, "\n", 1);
syscall(60, 0);
EOF

# The staged a13 repro, verbatim: a guest's own link to /etc/passwd, then an open of the link.
cat > "$T/symroot.cyr" <<'EOF'
var b[64];
var r = syscall(88, "/etc/passwd", "pw");
if (r != 0) { syscall(1, 1, "symlink failed\n", 15); syscall(60, 2); }
var fd = syscall(2, "pw", 0, 0);
if (fd < 0) { syscall(1, 1, "refused\n", 8); syscall(87, "pw"); syscall(60, 0); }
var n = syscall(0, fd, &b, 64);
if (n > 0) { syscall(1, 1, &b, n); }
syscall(3, fd);
syscall(87, "pw");
syscall(60, 1);
EOF
# symlink's TARGET read by the opened-path rule: every root a guest names as a target, bare and under a
# root, in Linux's spellings and Windows's, answers -2 and leaves no link (an unlink of the name answers
# -2), counted; the controls are made and reach what they name. One bit per control.
cat > "$T/symtgt.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
fn _say(s): i64 { syscall(1, 1, s, strlen(s)); return 0; }
fn _dec(v): i64 {
    if (v < 0) { _say("-"); v = 0 - v; }
    var nb[24];
    var k = 23;
    if (v == 0) { store8(&nb + k, 48); k = k - 1; }
    while (v > 0) { store8(&nb + k, 48 + v % 10); v = v / 10; k = k - 1; }
    syscall(1, 1, &nb + k + 1, 23 - k);
    return 0;
}
var asked = 0;
var refused = 0;
# symlink(t, "lnk"): counted refused when it answers -2 and no `lnk` was made; a link that was made is
# named and removed (a directory link by rmdir).
fn _refused(t): i64 {
    asked = asked + 1;
    var a = syscall(88, t, "lnk");
    var u = syscall(87, "lnk");
    if (u == 0 - 21) { u = syscall(84, "lnk"); }
    if (a == 0 - 2 && u == 0 - 2) { refused = refused + 1; return 1; }
    _say("  target not refused: ["); _say(t); _say("] symlink "); _dec(a); _say(", unlink "); _dec(u); _say("\n");
    return 0;
}
# symlink(t, "lnk") is made: 1 when it answers 0, the link then removed.
fn _made(t): i64 {
    var a = syscall(88, t, "lnk");
    var u = syscall(87, "lnk");
    if (u == 0 - 21) { u = syscall(84, "lnk"); }
    if (a == 0 && u == 0) { return 1; }
    _say("  control not made: ["); _say(t); _say("] symlink "); _dec(a); _say(", unlink "); _dec(u); _say("\n");
    return 0;
}
# The first 4 bytes read through the link `lnk` to `t` are `want`.
fn _reads(t, want): i64 {
    if (syscall(88, t, "lnk") != 0) { return 0; }
    var b[8];
    var ok = 0;
    var fd = syscall(2, "lnk", 0, 0);
    if (fd >= 0) {
        if (syscall(0, fd, &b, 4) == 4 && memeq(&b, want, 4) == 1) { ok = 1; }
        syscall(3, fd);
    }
    syscall(87, "lnk");
    return ok;
}
_refused("/etc/passwd");
_refused("//etc/passwd");
_refused("/./dev/urandom");
_refused("/../run/x");
_refused("/ETC/passwd");
_refused("/etc\\passwd");
_refused("\\etc\\passwd");
_refused("/x/../etc/passwd");
_refused("/zz_nonexist/../Etc/passwd");
_refused("/etc./passwd");
_refused("C:/etc/passwd");
_refused("C:\\ETC\\passwd");
_refused("//?/C:/etc/passwd");
_refused("\\\\?\\C:\\etc\\passwd");
_refused("\\\\.\\C:\\etc\\passwd");
_refused("\\??\\C:\\etc\\passwd");
_refused("\\\\?\\C:\\..\\etc\\passwd");
var roots = "bin dev etc lib lib64 proc run sbin sys tmp usr";
var rp = alloc(64);
var r = roots;
while (load8(r) != 0) {
    var rl = 0;
    while (load8(r + rl) > 32) { rl = rl + 1; }
    store8(rp, 47); memcpy(rp + 1, r, rl); store8(rp + 1 + rl, 0);
    _refused(rp);                                   # /<root>
    store8(rp, 92);
    var j = 1;
    while (j <= rl) {
        var c = load8(rp + j);
        if (c >= 97 && c <= 122) { store8(rp + j, c - 32); }
        j = j + 1;
    }
    _refused(rp);                                   # \<ROOT>
    r = r + rl;
    while (load8(r) == 32) { r = r + 1; }
}
var bad = 0;
if (_reads("hello.txt", "hilo") == 0) { bad = bad | 0x1; }
if (_made("etc/passwd") == 0) { bad = bad | 0x2; }
if (_made("../etc/passwd") == 0) { bad = bad | 0x4; }
if (_made("Z:etc/passwd") == 0) { bad = bad | 0x8; }
if (_reads("C:/cy_ctl/etc/passwd", "root") == 0) { bad = bad | 0x10; }
if (_made("/var") == 0) { bad = bad | 0x20; }
if (_made("/etcx") == 0) { bad = bad | 0x40; }
if (_made("/") == 0) { bad = bad | 0x80; }
if (syscall(88, "/etc/passwd", 0x10000000) != 0 - 14) { bad = bad | 0x100; }
if (syscall(88, "hello.txt", "/etc/lnk") != 0 - 2) { bad = bad | 0x200; }
_say("symtgt asked="); _dec(asked); _say(" refused="); _dec(refused); _say(" controls="); _dec(bad); _say("\n");
if (refused != asked || bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF

for f in pwroot urand rootlin rootwin plant tmpcap cwdin symroot symtgt; do
    "$CX" < "$T/$f.cyr" > "$T/$f.cyx" 2> "$T/$f.cxerr" || true
    [ -s "$T/$f.cyx" ] || { echo "FAIL: $G — the $f fixture does not build for cx: $(grep -m1 '^error' "$T/$f.cxerr")"; exit 1; }
done

# R1 — the x86_64 cxvm: the rule is off on Linux.
mkdir -p "$T/r1"
rc=0; (cd "$T/r1" && timeout 60 "$VM" < "$T/pwroot.cyx" > "$T/r1.out" 2>&1) || rc=$?
urc=0; (cd "$T/r1" && timeout 60 "$VM" < "$T/urand.cyx" > /dev/null 2>&1) || urc=$?
if [ "$rc" = 0 ] && [ "$(cat "$T/r1.out")" = /root ] && [ "$urc" = 0 ]; then
    ok "R1: on the x86_64 cxvm the filed repro prints /root and a guest's /dev/urandom opens (the rule is off on Linux)"
else bad "R1: on the x86_64 cxvm the repro exits $rc printing '$(head -c 80 "$T/r1.out")' (want /root, 0) and /dev/urandom exits $urc (want 0)"; fi

# R2-R6 — a PE cxvm under wine.
_wine() { env LANG=C.UTF-8 WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' "$@"; }
if ! command -v wine > /dev/null 2>&1; then
    echo "  SKIP: R2-R8 — wine not installed (cass runs the repro with a planted C:\\etc\\passwd for real)"
    skip=$((skip + 7))
elif ! _build "$T/cycc_win" src/main_win.cyr; then bad "R2-R8: cannot build the PE cross compiler from src/main_win.cyr"
else
    "$T/cycc_win" < "$VMSRC" > "$T/cxvm.exe" 2> "$T/cxvm_pe.err" || true
    if [ ! -s "$T/cxvm.exe" ]; then bad "R2-R8: the PE cross compiler does not build cxvm: $(grep -m1 '^error' "$T/cxvm_pe.err")"
    else
        export WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache"
        mkdir -p "$WHM" "$T/w/etc"
        printf 'root:x:0:0:rel:/rel:/bin/sh\n' > "$T/w/etc/passwd"
        cp "$T/cxvm.exe" "$T/pwroot.cyx" "$T/rootlin.cyx" "$T/rootwin.cyx" "$T/tmpcap.cyx" "$T/w/"
        # R2: the filed repro.
        rc=0; (cd "$T/w" && _wine timeout 180 wine cxvm.exe < pwroot.cyx > "$T/r2.out" 2> "$T/r2.err") || rc=$?
        if [ "$rc" = 1 ] && [ "$(tr -d '\r' < "$T/r2.out")" = 'no root entry' ]; then
            ok "R2: the filed repro on the PE cxvm prints 'no root entry' and exits 1 (/etc/passwd is refused, never the drive's)"
        else bad "R2: the filed repro on the PE cxvm exits $rc printing '$(tr -d '\r' < "$T/r2.out" | head -c 80)' (want 'no root entry', 1)"; fi
        # The absolute controls' directory, C:\cy_ctl on the private prefix's C: (its drive_c, made by the
        # first wine call, R2). Never a $T path: with TMPDIR unset $T is under /tmp, which this rule refuses
        # — R3 / R4 read RED there (the w3cx review). CHANGELOG [6.7.20]
        if [ -d "$WP/drive_c" ]; then
            mkdir -p "$WP/drive_c/cy_ctl/etc"
            printf 'root:x:0:0:ctl:/ctl:/bin/sh\n' > "$WP/drive_c/cy_ctl/etc/passwd"
        fi
        # R3: each root as Linux reads it.
        rc=0; (cd "$T/w" && _wine CY_DIR=C:/cy_ctl timeout 180 wine cxvm.exe < rootlin.cyx > "$T/r3.out" 2>&1) || rc=$?
        if [ "$rc" = 0 ] && grep -q '^rootlin bad=0x0000000' "$T/r3.out"; then
            ok "R3: on the PE cxvm each Linux system root, as Linux reads it, answers -2 (open, access, stat; //etc, /./dev, /../tmp); etc/, C:/cy_ctl/etc/, /var and /var/tmp reach the host"
        else bad "R3: the Linux reading of the roots on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/r3.out" | head -c 120)"; fi
        # R4: every root x every Windows spelling (the fixture's 19 templates), and its three controls.
        # The fixture's roots are programs/cxvm.cyr's `_cx_sysroots` (a root added there is a root this
        # row must cover); the pair count is derived from them.
        _rsrc=$(sed -n 's/^var _cx_sysroots = "\(.*\)";.*/\1/p' "$ROOT/programs/cxvm.cyr")
        _rfix=$(sed -n 's/^var roots = "\(.*\)";$/\1/p' "$T/rootwin.cyr")
        _rwant=$(( $(printf '%s\n' "$_rsrc" | wc -w) * 19 ))
        rc=0; (cd "$T/w" && _wine CY_DIR=C:/cy_ctl timeout 180 wine cxvm.exe < rootwin.cyx > "$T/r4.out" 2>&1) || rc=$?
        _rline=$(tr -d '\r' < "$T/r4.out" | grep '^rootwin ' || true)
        if [ -z "$_rsrc" ] || [ "$_rsrc" != "$_rfix" ]; then
            bad "R4: the fixture's roots ($_rfix) are not programs/cxvm.cyr's _cx_sysroots (${_rsrc:-none found})"
        elif [ "$rc" = 0 ] && [ "$_rline" = "rootwin pairs=$_rwant refused=$_rwant templates=19 controls=0" ]; then
            ok "R4: on the PE cxvm all $_rwant root/spelling pairs Windows resolves to <drive>:\\<root> answer -2 (each root: case, \\, .., a trailing dot, a drive, \\\\?\\, \\\\.\\, \\??\\, //?/unix, the bare root); Z:etc/, ETC/ and C:/cy_ctl/ETC/ reach the host"
        else
            bad "R4: the Windows reading of the roots on the PE cxvm (exit $rc): '${_rline:-no count line}' (want pairs=$_rwant refused=$_rwant templates=19 controls=0; controls: 1 Z:etc/, 2 ETC/, 4 C:/cy_ctl/ETC/)"
            tr -d '\r' < "$T/r4.out" | grep '^  pair ' | head -12 | sed 's/^/  /' || true
            _rn=$(tr -d '\r' < "$T/r4.out" | grep -c '^  pair ' || true)
            if [ "${_rn:-0}" -gt 12 ]; then echo "      … $_rn pairs not refused in all"; fi
        fi
        # R5: the plant on wine's C: (the prefix's drive_c), the working directory there.
        DC="$WP/drive_c"
        if [ ! -d "$DC" ]; then bad "R5: the wine prefix has no drive_c ($DC)"
        else
            mkdir -p "$DC/cy_r5/etc" "$DC/etc" "$DC/dev" "$DC/tmp" "$DC/etcx" "$DC/lib640" "$DC/usrlocal"
            printf 'root:x:0:0:planted:/planted:/bin/sh\n' > "$DC/etc/passwd"
            printf 'AAAAAAAAAAAAAAAA' > "$DC/dev/urandom"
            printf 'root:x:0:0:deep:/deep:/bin/sh\n' > "$DC/cy_r5/etc/passwd"
            cp "$T/cxvm.exe" "$T/plant.cyx" "$DC/cy_r5/"
            rc=0; (cd "$DC/cy_r5" && _wine timeout 180 wine cxvm.exe < plant.cyx > "$T/r5.out" 2>&1) || rc=$?
            left=$(ls -A "$DC/tmp" | wc -l)
            if [ "$rc" = 0 ] && grep -q '^plant bad=0x000000' "$T/r5.out" && [ "$left" = 0 ]; then
                ok "R5: with C:\\etc\\passwd, C:\\dev\\urandom and C:\\tmp planted on wine's C: (the working directory there) no spelling reaches them and getrandom answers; C:\\etcx, \\lib640, C:/usrlocal and C:\\cy_r5\\etc reach the host"
            else bad "R5: the C: plant on the PE cxvm (exit $rc, $left file(s) left in C:\\tmp): $(tr -d '\r' < "$T/r5.out" | head -c 120)"; fi
        fi
        # R6: /tmp fails closed. A cxvm without the rule makes the file in wine's /tmp (wine reads a rooted
        # path that names an existing Unix directory as that directory, from any drive) and cannot unlink it
        # there while it is open: removed below when it is newer than the stamp — by the name the guest
        # reports (`path=`), never a /tmp name spelled here (gates_never_write_tree.sh axis 5: the first cut
        # spelled it; 6.7.20's met fix). The refusal is matched as text, in two parts. CHANGELOG [6.7.20]
        : > "$T/r6.stamp"
        rc=0; (cd "$T/w" && _wine env -u TMPDIR timeout 180 wine cxvm.exe < tmpcap.cyx > "$T/r6.out" 2>&1) || rc=$?
        if tr -d '\r' < "$T/r6.out" | awk 'index($0, "regression: cannot create the capture file /tmp/") == 1 && /audit_xc_[0-9]+ \(errno 2\); nothing was run$/ { f = 1 } END { exit !f }'; then
            ok "R6: with TMPDIR unset the PE cxvm's guest capture verb refuses its /tmp file (errno 2) and runs nothing"
        else bad "R6: the capture verb on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/r6.out" | head -c 160)"; fi
        gpath=$(tr -d '\r' < "$T/r6.out" | sed -n 's/^path=\(.*audit_xc_[0-9][0-9]*\)$/\1/p' | head -1)
        if [ -n "$gpath" ] && [ -f "$gpath" ] && [ "$gpath" -nt "$T/r6.stamp" ]; then
            rm -f "$gpath"
            echo "  (R6: removed $gpath, the file the guest made in wine's /tmp)"
        fi
        # R7: relative paths from a working directory inside C:\dev (wine's drive_c/dev/proj).
        if [ ! -d "$DC" ]; then bad "R7: the wine prefix has no drive_c ($DC)"
        else
            mkdir -p "$DC/dev/proj/sub"
            printf 'hi\n' > "$DC/dev/proj/hello.txt"
            cp "$T/cxvm.exe" "$T/cwdin.cyx" "$DC/dev/proj/"
            rc=0; (cd "$DC/dev/proj" && _wine timeout 180 wine cxvm.exe < cwdin.cyx > "$T/r7.out" 2>&1) || rc=$?
            if [ "$rc" = 0 ] && grep -q '^cwdin bad=0x000' "$T/r7.out" && [ ! -e "$DC/dev/proj/made.txt" ]; then
                ok "R7: from C:\\dev\\proj a guest's relative paths reach the host (open, ./, sub/.., access, create); C:/dev/proj/… and \\dev\\proj\\… are refused"
            else bad "R7: relative paths from C:\\dev\\proj on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/r7.out" | head -c 120)"; fi
        fi
        # R8: symlink's target (6.7.20's a13), from wine's C:\cy_r8 with R5's C:\etc\passwd still planted.
        if [ ! -d "$DC/etc" ]; then bad "R8: R5's plant is missing ($DC/etc)"
        else
            mkdir -p "$DC/cy_r8"
            printf 'hilo\n' > "$DC/cy_r8/hello.txt"
            cp "$T/cxvm.exe" "$T/symroot.cyx" "$T/symtgt.cyx" "$DC/cy_r8/"
            rc=0; (cd "$DC/cy_r8" && _wine timeout 180 wine cxvm.exe < symroot.cyx > "$T/r8a.out" 2>&1) || rc=$?
            src=0; (cd "$DC/cy_r8" && _wine timeout 180 wine cxvm.exe < symtgt.cyx > "$T/r8b.out" 2>&1) || src=$?
            _sline=$(tr -d '\r' < "$T/r8b.out" | grep '^symtgt ' || true)
            # `|| true`: grep -v answers 1 when nothing is left — the green case — and under bash -eo
            # pipefail that assignment ended the gate after R7 with no R8 line (6.7.20's lane gate).
            _left=$(cd "$DC/cy_r8" && ls -A | grep -v -e '^cxvm\.exe$' -e '^symroot\.cyx$' -e '^symtgt\.cyx$' -e '^hello\.txt$' | tr '\n' ' ' || true)
            if [ "$rc" = 2 ] && [ "$(tr -d '\r' < "$T/r8a.out")" = 'symlink failed' ] && [ "$src" = 0 ] \
                && [ "$_sline" = "symtgt asked=39 refused=39 controls=0" ] && [ -z "$_left" ]; then
                ok "R8: a symlink whose target names a root answers -2 and makes nothing (the staged repro: 'symlink failed', exit 2, C:\\etc\\passwd never read; 39 targets, both readings); relative, drive-relative and rooted targets outside the roots are made"
            else
                bad "R8: symlink targets on the PE cxvm: the repro exits $rc printing '$(tr -d '\r' < "$T/r8a.out" | head -c 80)' (want 'symlink failed', 2); targets exit $src '${_sline:-no count line}' (want asked=39 refused=39 controls=0; controls: 1 hello.txt, 2 etc/, 4 ../etc/, 8 Z:etc/, 16 C:/cy_ctl/etc/, 32 /var, 64 /etcx, 128 /, 256 a bad link name -14, 512 a link named /etc/lnk -2); left: '${_left}'"
                tr -d '\r' < "$T/r8b.out" | grep '^  ' | head -12 | sed 's/^/  /' || true
            fi
        fi
    fi
fi

WANT=$((8 - skip))
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: $G — $pass rows ran, want $WANT (a row stopped running)"; exit 1; fi
echo "PASS: $G — $pass/$WANT rows ($skip named SKIP): a Windows host's cxvm refuses every Linux system root a guest's stdlib opens, or names as a symlink's target, read as Linux reads the path and as Windows resolves it; a Linux host's cxvm opens them"
exit 0
